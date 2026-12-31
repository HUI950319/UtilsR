# =============================================================================
# fct_cat.R -- Unified factor utility: fct_cat()
# =============================================================================
#
# Architecture (2 layers):
#
#   L1  fct_cat(x, ..., reverse, ref_idx, groups, new_labels, binary_ref)
#         |                                         -- public API
#         +-- L2  .as_factor()          coerce any vector -> factor
#         +-- L2  .register_integer64() register serialized integer64 methods
#         +-- L2  .recode_factor()      rename / reorder / group levels
#         |     +-- L3  .check_integer_index()   validate / normalize indices
#         +-- L2  .do_binary()          collapse to a two-level factor
#               +-- .recode_factor()
#         +-- L2  .relevel_factor()     preserve metadata and missing codes
#               +-- .factor_attributes() clear stale level attributes
# =============================================================================

#' Unified Factor Manipulation
#'
#' One function for all single-vector factor operations. Auto-detects the
#' action from arguments. For combining multiple columns into one factor,
#' see [fct_to_combine()]. For grouping levels by integer indices with
#' auto-named groups (e.g. `g1/3`), see [fct_to_group()].
#'
#' @param x A factor or character vector.
#' @param ... For recode: named args (new = old). For reorder: level names
#'   or integer indices in desired order (unnamed). Must be ALL named or ALL
#'   unnamed. Each recode group may use character levels or finite,
#'   non-missing integer indices. Unknown levels are errors. Cannot be
#'   combined with another active mode. Unnamed reorder arguments must all
#'   use character levels or all use numeric indices; they cannot mix the two.
#' @param reverse A single non-missing logical. Reverse all levels?
#'   Default \code{FALSE}.
#' @param ref_idx The reference levels, as one or more finite, non-missing
#'   integer indices or as level names (\code{ref_idx = "No"}). They form
#'   one group, named by joining them with \code{"_"}; the other levels
#'   collapse to \code{"Oth"}. An unknown name is an error. The reference
#'   label must differ from \code{"Oth"} when other levels remain. A single
#'   \code{0} is the same as \code{NULL}: nothing collapses.
#' @param groups Named list of integer index vectors for custom grouping,
#'   e.g. \code{list(early = 1:2, late = 3:4)}. Names must be non-empty,
#'   and indices must be finite and non-missing.
#' @param new_labels Character vector to rename levels (same length as levels).
#'   Other atomic vectors are coerced to character for compatibility;
#'   lists and other non-atomic objects are not accepted. Length is checked
#'   again after conversion. Duplicate and missing labels retain base
#'   merging and removal semantics.
#' @param binary_ref Deprecated former name of \code{ref_idx}, still accepted
#'   with a warning. Giving both is an error.
#'
#' @return A factor preserving names, class and other attributes. Reordering
#'   preserves all levels, including an explicit \code{NA} level. Recoding
#'   drops unused levels but preserves an explicit \code{NA} level when used.
#'   Matrix-valued contrasts are cleared when output levels differ from input
#'   levels; contrast function names are retained. The \code{scores} attribute
#'   from \code{stats::reorder()} is cleared when levels or their mapping change.
#'
#' @details Numeric indices are converted to native integers after their
#'   values and bounds have been checked, including classed numeric vectors.
#'   Integer64 values require \pkg{bit64}; its methods are loaded when needed,
#'   including for objects restored from serialized files.
#'
#' @examples
#' x <- factor(letters[1:6])
#'
#' # Recode (named ...)
#' fct_cat(x, AB = c("a","b"), CD = c("c","d"))
#' fct_cat(x, g1 = 1:3, g2 = 4:6)
#'
#' # Reorder (unnamed ...): by level name or by integer index
#' fct_cat(factor(letters[1:4]), "c", "b")
#' fct_cat(factor(letters[1:4]), 3, 2)
#'
#' # Reverse
#' fct_cat(factor(letters[1:4]), reverse = TRUE)
#'
#' # Binary: by index or by level name
#' fct_cat(factor(c("I","II","III","IV")), ref_idx = 1)
#' fct_cat(factor(c("I","II","III","IV")), ref_idx = c("I", "II"))
#'
#' # Group
#' fct_cat(factor(c("I","II","III","IV")), groups = list(early = 1:2, late = 3:4))
#'
#' # Relabel
#' fct_cat(factor(c("I","II","III","IV")), new_labels = c("One","Two","Three","Four"))
#'
#' # For combining multiple columns into one factor, use [fct_to_combine()]:
#' \dontrun{
#' df %>% mutate(grp = fct_to_combine(sex, age))
#' fct_to_combine(df$sex, df$age)
#' }
#'
#' @export
#' @family factor tools
fct_cat <- function(x, ...,
                    reverse = FALSE,
                    ref_idx = NULL,
                    groups = NULL,
                    new_labels = NULL,
                    binary_ref = NULL) {

  if (!is.logical(reverse) || !is.null(dim(reverse)) || length(reverse) != 1L || is.na(reverse)) {
    cli::cli_abort("{.arg reverse} must be a single non-missing logical value.")
  }

  # `binary_ref`, the former name of `ref_idx`, still works with a warning.
  if (!is.null(binary_ref)) {
    if (!is.null(ref_idx)) {
      cli::cli_abort("Give {.arg ref_idx} only; {.arg binary_ref} is its former name.")
    }
    cli::cli_warn("{.arg binary_ref} of {.fn fct_cat} is deprecated; use {.arg ref_idx}.")
    ref_idx <- binary_ref
  }
  # A single 0 is the same as NULL (no binary collapse), not an active mode.
  if (!is.null(dim(ref_idx)))
    cli::cli_abort("{.arg ref_idx} must be a vector without dimensions.")
  .register_integer64(ref_idx)
  if (is.numeric(ref_idx) && length(ref_idx) == 1L && !is.na(ref_idx) &&
      ref_idx == 0) {
    ref_idx <- NULL
  }

  # --- Mutual exclusivity check ---
  n_modes <- sum(!is.null(ref_idx), !is.null(groups),
                 !is.null(new_labels), reverse, ...length() > 0L)
  if (n_modes > 1) {
    cli::cli_abort("Only one mode at a time: {.arg ...}, {.arg ref_idx}, {.arg groups}, {.arg new_labels}, or {.arg reverse}.")
  }

  if (!is.null(groups) &&
      (!is.list(groups) || !is.null(dim(groups)) || is.null(names(groups)) ||
       anyNA(names(groups)) || !all(nzchar(names(groups))))) {
    cli::cli_abort("{.arg groups} must be a named list with non-empty names, e.g. {.code list(early = 1:2, late = 3:4)}.")
  }
  x <- .as_factor(x)

  # 1. binary -- reference levels by index or by name
  if (!is.null(ref_idx)) {
    if (is.character(ref_idx)) {
      pos <- match(ref_idx, levels(x))
      if (anyNA(pos)) {
        cli::cli_abort("{.arg ref_idx} level{?s} not found: {.val {ref_idx[is.na(pos)]}}.")
      }
      ref_idx <- pos
    } else {
      ref_idx <- .check_integer_index(ref_idx, "ref_idx", nlevels(x))
    }
    return(.do_binary(x, ref_idx))
  }

  # 2. groups
  if (!is.null(groups)) {
    n_levels <- nlevels(x)
    indices <- NULL
    if ((length(groups) >= 1024L || (length(groups) >= 8L && !is.object(groups))) &&
        all(vapply(groups, function(i) {
      (is.integer(i) || is.double(i)) && is.null(attributes(i))
    }, logical(1L)))) {
      codes <- unlist(groups, use.names = FALSE)
      if (length(codes) && isTRUE(min(codes) >= 1L && max(codes) <= n_levels)) {
        if (is.integer(codes)) {
          indices <- codes
        } else {
          checked <- as.integer(codes)
          if (all(codes == checked)) indices <- checked
        }
      }
    }
    if (is.null(indices)) {
      for (i in seq_along(groups)) {
        groups[[i]] <- .check_integer_index(groups[[i]], paste0("groups$", names(groups)[i]), n_levels)
      }
    }
    return(.recode_factor(x, groups, checked_indices = TRUE, indices = indices))
  }

  # 3. new_labels
  if (!is.null(new_labels)) {
    if (!is.atomic(new_labels) || !is.null(dim(new_labels))) {
      cli::cli_abort("{.arg new_labels} must be an atomic vector of labels, not a list or another non-atomic object.")
    }
    old_levels <- levels(x)
    n_lvl <- length(old_levels)
    if (length(new_labels) != n_lvl) {
      cli::cli_abort("{.arg new_labels} must have length {n_lvl} (same as number of levels), got {length(new_labels)}.")
    }
    .register_integer64(new_labels)
    if (!is.character(new_labels) || !is.null(attributes(new_labels))) {
      new_labels <- as.character(new_labels)
    }
    if (!is.character(new_labels) || length(new_labels) != n_lvl) {
      cli::cli_abort("After conversion to character, {.arg new_labels} must be a character vector of length {n_lvl}.")
    }
    complete <- !anyNA(new_labels)
    if (complete && identical(old_levels, new_labels)) return(x)
    distinct <- complete && (n_lvl < 2L || (new_labels[[1L]] != new_labels[[n_lvl]] &&
        (n_lvl == 2L ||
         (n_lvl >= 128L && isFALSE(is.unsorted(new_labels, strictly = TRUE))) ||
         !anyDuplicated(new_labels))))
    if (!distinct) levels(x) <- new_labels
    attributes(x) <- .factor_attributes(x, if (distinct) new_labels else levels(x), old_levels)
    return(x)
  }

  # 4. reverse
  if (reverse) {
    old_levels <- levels(x)
    if (length(old_levels) < 2L) return(x)
    new_levels <- rev(old_levels)
    if ((identical(class(x), "factor") || identical(class(x), c("ordered", "factor"))) &&
        !anyDuplicated(old_levels)) {
      k <- length(old_levels)
      out <- if (k < .Machine$integer.max) (k + 1L) - as.integer(x) else k - as.integer(x) + 1L
      attributes(out) <- .factor_attributes(x, new_levels, old_levels)
      return(out)
    }
    return(.relevel_factor(x, new_levels))
  }

  # 5. ... — named = recode, unnamed = reorder
  if (!...length()) return(x)
  dots <- list(...)
  if (if (length(dots) == 1L) !is.null(dim(dots[[1L]])) else
      any(vapply(dots, function(value) !is.null(dim(value)), logical(1))))
    cli::cli_abort("Factor dot arguments must be vectors without dimensions.")

  nms <- names(dots)
  has_names <- if (!is.null(nms)) nzchar(nms)
  if (!is.null(nms) && any(has_names) && !all(has_names)) {
    cli::cli_abort("{.arg ...} must be ALL named (recode) or ALL unnamed (reorder). Mixed named/unnamed args are not allowed.")
  }

  if (!is.null(nms) && all(has_names)) {
    return(.recode_factor(x, dots))
  } else {
    cur <- levels(x)
    is_character <- if (length(dots) == 1L) is.character(dots[[1L]]) else
      vapply(dots, is.character, logical(1L))
    if (any(is_character) && !all(is_character)) {
      cli::cli_abort("Reorder arguments cannot mix character levels with numeric or other index types.")
    }
    if (all(is_character)) {
      new_order <- if (length(dots) == 1L && is.null(attributes(dots[[1L]]))) {
        dots[[1L]]
      } else unname(c(...))
      if (!length(new_order) && !is.object(new_order) && is.null(names(cur))) return(x)
      if (length(new_order) && !is.object(new_order) && length(new_order) <= length(cur) && is.null(names(cur)) &&
          identical(new_order[[1L]], cur[[1L]]) &&
        identical(new_order, if (length(new_order) == length(cur)) cur else cur[seq_along(new_order)]) &&
        (length(new_order) == 1L || !anyDuplicated(new_order))) return(x)
      indices <- match(new_order, cur)
      if (anyNA(indices)) {
        bad <- unique(new_order[is.na(indices)])
        cli::cli_abort("Level{?s} not found: {.val {bad}}.")
      }
    } else {
      indices <- if (length(dots) >= 8L && all(vapply(dots, function(value) {
        (is.integer(value) || is.double(value)) && is.null(attributes(value))
      }, logical(1L)))) {
        tryCatch(.check_integer_index(unlist(dots, use.names = FALSE),
                                      "reorder index", length(cur)), error = function(e) NULL)
      }
      if (length(dots) == 1L && (is.null(attributes(dots[[1L]])) || !is.object(dots[[1L]]))) {
        indices <- .check_integer_index(dots[[1L]], "reorder index", length(cur))
      } else if (is.null(indices)) {
        indices <- lapply(dots, .check_integer_index,
                          arg_name = "reorder index", n_levels = length(cur))
        indices <- unlist(indices, use.names = FALSE)
      }
      if (!length(indices) || (indices[[1L]] == 1L && (length(indices) == 1L || identical(indices, seq_along(indices))))) return(x)
      descending <- length(indices) >= 128L &&
        indices[[1L]] - indices[[length(indices)]] >= length(indices) - 1L &&
        isFALSE(is.unsorted(-indices, strictly = TRUE))
      ascending <- !descending && length(indices) >= 128L &&
      indices[[length(indices)]] - indices[[1L]] >= length(indices) - 1L &&
      isFALSE(is.unsorted(indices, strictly = TRUE))
      if (length(indices) > 1L && !descending && !ascending &&
          (if (length(indices) == 2L) indices[[1L]] == indices[[2L]] else anyDuplicated(indices))) {
        cli::cli_abort("Reorder levels must not be duplicated.")
      }
      if (length(indices) == length(cur)) return(.relevel_factor(x, cur[indices], indices))
      remaining <- rep.int(TRUE, length(cur))
      remaining[indices] <- FALSE
      permutation <- c(indices, which(remaining))
      return(.relevel_factor(x, cur[permutation], permutation))
    }
    if (length(indices) > 1L && anyDuplicated(if (!is.object(new_order) && is.character(new_order)) indices else new_order)) {
      cli::cli_abort("Reorder levels must not be duplicated.")
    }
    if (length(indices) == length(cur)) return(.relevel_factor(x, new_order, indices))
    remaining <- rep.int(TRUE, length(cur))
    remaining[indices] <- FALSE
    other <- if (length(cur) <= length(x)) which(remaining) else remaining
    permutation <- if (is.integer(other)) c(indices, other)
    return(.relevel_factor(x, c(new_order, unname(cur[other])), permutation))
  }
}


# ---- Internal: recode ----
.recode_factor <- function(x, newlevels, checked_indices = FALSE, tally = NULL,
                           indices = NULL, group_sizes = NULL) {
  if (length(newlevels) == 0) return(x)

  lvls <- levels(x)
  if (!checked_indices && length(newlevels) == 1L && is.numeric(newlevels[[1L]])) {
    indices <- .check_integer_index(newlevels[[1L]], "recode index", length(lvls))
    checked_indices <- TRUE
  }
  if (!checked_indices) {
    literal_flags <- if (length(newlevels) == 1L) {
      is.character(newlevels[[1L]]) && !is.object(newlevels[[1L]])
    } else vapply(newlevels, function(i) is.character(i) && !is.object(i), logical(1L))
  }
  if (!checked_indices && length(newlevels) >= 8L && !any(literal_flags) &&
      all(vapply(newlevels, function(i) {
        (is.integer(i) || is.double(i)) && is.null(attributes(i))
      }, logical(1L)))) {
    indices <- tryCatch(.check_integer_index(unlist(newlevels, use.names = FALSE),
      "recode index", length(lvls)), error = function(e) NULL)
    checked_indices <- !is.null(indices)
  }
  if (checked_indices) {
    pos <- indices %||% if (length(newlevels) == 1L && is.null(attributes(newlevels[[1L]]))) {
      newlevels[[1L]]
    } else unlist(newlevels, use.names = FALSE)
  } else if (all(literal_flags)) {
    # Match all character labels at once rather than hashing the same
    # factor level dictionary separately for every recode group.
    selected <- if (length(newlevels) == 1L && is.null(attributes(newlevels[[1L]]))) {
      newlevels[[1L]]
    } else unlist(newlevels, use.names = FALSE)
    pos <- match(selected, lvls)
    if (anyNA(pos)) {
      bad <- unique(selected[is.na(pos)])
      cli::cli_abort("Level{?s} not found: {.val {bad}}.")
    }
  } else {
    matches <- vector("list", length(newlevels))
    if (length(lvls) >= 128L) {
      literal <- which(literal_flags)
      if (length(literal) > 1L) {
        labels <- newlevels[literal]
        sizes <- lengths(labels)
        literal_positions <- match(unlist(labels, use.names = FALSE), lvls)
        ends <- cumsum(sizes)
        matches[literal] <- Map(function(n, end) {
          if (n) literal_positions[seq.int(end - n + 1L, end)] else integer()
        }, sizes, ends)
      }
    }
    positions <- lapply(seq_along(newlevels), function(at) {
      if (!is.null(matches[[at]])) return(matches[[at]])
      i <- newlevels[[at]]
      if (is.numeric(i) || is.complex(i)) {
        return(.check_integer_index(i, "recode index", length(lvls)))
      }
      if (!is.character(i)) {
        cli::cli_abort("Recode values must be character levels or integer indices.")
      }
      match(i, lvls)
    })
    pos <- unlist(positions, use.names = FALSE)
    if (anyNA(pos)) {
      bad <- unique(unlist(Map(function(i, at) i[is.na(at)], newlevels, positions), use.names = FALSE))
      cli::cli_abort("Level{?s} not found: {.val {bad}}.")
    }
   }
  ascending <- length(pos) >= 128L && pos[[length(pos)]] - pos[[1L]] >= length(pos) - 1L &&
    isFALSE(is.unsorted(pos, strictly = TRUE))
  descending <- !ascending && length(pos) >= 128L &&
    pos[[1L]] - pos[[length(pos)]] >= length(pos) - 1L && isFALSE(is.unsorted(-pos, strictly = TRUE))
  if (length(pos) > 1L && !ascending && !descending &&
      (if (length(pos) == 2L) pos[[1L]] == pos[[2L]] else anyDuplicated(pos))) {
    cli::cli_abort("New levels contain non-unique values: {.val {lvls[pos[duplicated(pos)]]}}.")
  }

  sizes <- group_sizes %||% if (length(newlevels) == 1L && !is.object(newlevels)) {
    length(pos)
  } else lengths(newlevels)
  mapped <- if (length(sizes) && sizes[[1L]] == 1L &&
      (length(sizes) == 1L || (min(sizes) == 1L && max(sizes) == 1L))) {
    names(newlevels)
  } else rep(names(newlevels), sizes)
  if (length(lvls) > length(x)) {
    if (is.null(tally)) tally <- .factor_tally(x)
    observed <- tally$codes
    if (!length(observed)) {
      out <- tally$row_codes
      attributes(out) <- .factor_attributes(x, character(),
        drop_scores = !identical(unname(lvls[pos]), mapped))
      return(out)
    }
    groups <- if (length(pos) == length(lvls) && (ascending || identical(pos, seq_along(lvls)))) {
      observed
    } else if (identical(observed, pos)) seq_along(pos) else match(observed, pos)
    if (rlang::is_reference(groups, observed) || !anyNA(groups)) {
      target <- if (length(groups) == length(mapped) && identical(groups, seq_along(mapped))) {
        mapped
      } else mapped[groups]
      new_levels <- if (length(mapped) > length(sizes) && min(sizes) > 0L) {
        unique(names(newlevels))
      } else unique(mapped)
    } else {
      recoded <- !is.na(groups)
      target <- lvls[observed]
      if (any(recoded)) {
        target[recoded] <- mapped[groups[recoded]]
        remaining <- target[!recoded]
      } else remaining <- target
      new_levels <- unique(c(mapped, unname(remaining)))
    }
    if (identical(new_levels, target)) {
      target_id <- seq_along(target)
    } else if (length(target) == 1L && is.null(attributes(target)) && is.null(attributes(new_levels))) {
      new_levels <- new_levels[match(target, new_levels)]
      target_id <- 1L
    } else {
      new_levels <- new_levels[new_levels %in% target]
      target_id <- if (identical(target, new_levels)) seq_along(target) else match(target, new_levels)
    }
    out <- if (identical(target_id, observed)) {
      tally$row_codes
    } else if (length(x) == 1L) {
      target_id
    } else if (length(observed) == 1L) {
      codes <- rep.int(target_id, length(x))
      if (tally$counts[[1L]] < length(x)) codes[is.na(tally$row_codes)] <- NA_integer_
      codes
    } else if (identical(tally$row_codes, observed)) {
      target_id
    } else if (length(observed) > 1L &&
               observed[[length(observed)]] - observed[[1L]] + 1L == length(observed)) {
      offset <- observed[[1L]] - 1L
      target_id[if (offset) tally$row_codes - offset else tally$row_codes]
    } else target_id[match(tally$row_codes, observed)]
    attributes(out) <- .factor_attributes(x, new_levels,
      drop_scores = !identical(unname(lvls[pos]), mapped))
    return(out)
  }
  target <- if (length(pos) == length(lvls) && is.null(attributes(lvls)) &&
                (ascending || identical(pos, seq_along(lvls)))) {
    mapped
  } else {
    target <- lvls
    target[pos] <- mapped
    target
  }
  new_levels <- if (length(pos) == length(lvls)) {
    if (length(sizes) == 1L && length(mapped)) {
      names(newlevels)
    } else if (length(mapped) > length(sizes)) {
      unique(if (min(sizes) > 0L) names(newlevels) else names(newlevels)[sizes > 0L])
    } else unique(mapped)
  } else {
    grouped <- if (length(mapped) > length(sizes)) names(newlevels)[sizes > 0L] else mapped
    remaining <- if (length(pos) && pos[[1L]] == 1L &&
                     (ascending && pos[[length(pos)]] == length(pos) || identical(pos, seq_along(pos)))) {
      lvls[seq.int(length(pos) + 1L, length(lvls))]
    } else {
      seen <- rep(FALSE, length(lvls))
      seen[pos] <- TRUE
      lvls[!seen]
    }
    unique(c(grouped, unname(remaining)))
  }
  if (length(x) >= 1024L && length(pos) == length(lvls) && length(new_levels) == 1L &&
      (identical(class(x), "factor") || identical(class(x), c("ordered", "factor")))) {
    codes <- unclass(x)
    n <- length(codes)
    if (is.na(codes[[1L]]) && is.na(codes[[n]]) && is.na(codes[[n %/% 2L]]) &&
        max(-Inf, codes, na.rm = TRUE) == -Inf) {
      new_levels <- character()
      out <- codes
    } else {
      out <- rep.int(1L, n)
      if (is.na(codes[[1L]]) || is.na(codes[[n]]) || anyNA(codes)) out[is.na(codes)] <- NA_integer_
    }
    attributes(out) <- .factor_attributes(x, new_levels, drop_scores = !identical(target, lvls))
    return(out)
  }
  observed <- .factor_tally(x)$codes
  if (!length(observed) && identical(class(x), "factor")) {
    attributes(x) <- .factor_attributes(x, character(), drop_scores = !identical(target, lvls))
    return(x)
  }
  same_order <- identical(target, new_levels)
  if (length(observed) == length(lvls) && same_order) {
    if (identical(target, lvls)) return(x)
    if (identical(class(x), "factor") || identical(class(x), c("ordered", "factor"))) {
      attributes(x) <- .factor_attributes(x, new_levels, old_levels = lvls)
      return(x)
    }
  }
  target_id <- if (same_order) seq_along(target) else match(target, new_levels)
  if (length(observed) != length(lvls)) {
    if (same_order) {
      new_levels <- new_levels[observed]
      target_id <- integer(length(target))
      target_id[observed] <- seq_along(observed)
    } else {
      used <- logical(length(new_levels))
      used[target_id[observed]] <- TRUE
      if (!all(used)) {
        target_id <- cumsum(used)[target_id]
        new_levels <- new_levels[used]
      }
    }
  }
  out <- target_id[x]
  attributes(out) <- .factor_attributes(x, new_levels,
                                         drop_scores = !identical(target, lvls))
  out
}


# ---- Internal: binary ----
.do_binary <- function(x, ref_idx) {
  if (length(ref_idx) == 0L) {
    cli::cli_abort("{.arg ref_idx} must contain at least one reference index.")
  }
  n_lvl <- nlevels(x)
  lvls <- levels(x)

  ref_name <- if (length(ref_idx) == 1L && is.character(lvls) && !is.object(lvls) &&
                 !is.na(lvls[[ref_idx]])) lvls[[ref_idx]] else
    paste(lvls[ref_idx], collapse = "_")
  if (identical(ref_name, "Oth") && n_lvl > 1L && length(unique(ref_idx)) < n_lvl) {
    cli::cli_abort("The reference label conflicts with {.val Oth}, the label for other levels.")
  }
  ordinary <- identical(class(x), "factor") || identical(class(x), c("ordered", "factor"))
  if (ordinary && n_lvl <= length(x) &&
      (length(ref_idx) == 1L || (length(ref_idx) == 2L && ref_idx[[1L]] != ref_idx[[2L]]) ||
       (length(ref_idx) >= 128L &&
      ref_idx[[length(ref_idx)]] > ref_idx[[1L]] && isFALSE(is.unsorted(ref_idx, strictly = TRUE))) ||
       (length(ref_idx) >= 128L && ref_idx[[1L]] - ref_idx[[length(ref_idx)]] >= length(ref_idx) - 1L &&
        isFALSE(is.unsorted(-ref_idx, strictly = TRUE))) || !anyDuplicated(ref_idx))) {
    if (n_lvl == 1L) {
      codes <- unclass(x)
      if (identical(lvls, ref_name) &&
          (!is.na(codes[[1L]]) || !is.na(codes[[length(codes)]]) ||
           !is.na(codes[[(length(codes) + 1) %/% 2L]]) ||
           max(0L, codes, na.rm = TRUE) == 1L)) return(x)
      if (!anyNA(codes)) {
        attributes(x) <- .factor_attributes(x, ref_name, old_levels = lvls)
        return(x)
      }
    }
    if (n_lvl > 1L && length(ref_idx) == n_lvl) {
      codes <- unclass(x)
      n <- length(codes)
      all_missing <- is.na(codes[[1L]]) && is.na(codes[[n]]) && is.na(codes[[n %/% 2L]]) &&
        max(0L, codes, na.rm = TRUE) == 0L
      if (all_missing) {
        out <- codes
        labels <- character()
      } else {
        out <- rep.int(1L, n)
        labels <- ref_name
        if (is.na(codes[[1L]]) || is.na(codes[[n]]) || anyNA(codes)) out[is.na(codes)] <- NA_integer_
      }
      attributes(out) <- .factor_attributes(x, labels, drop_scores = TRUE)
      return(out)
    }
    # A binary split needs only a two-code lookup, not a full label recode.
    if (n_lvl == 2L && length(ref_idx) == 1L && ref_idx[[1L]] == 1L) {
      level_codes <- 1:2
      out <- as.integer(x)
    } else if (n_lvl == 2L && length(ref_idx) == 1L) {
      level_codes <- 2:1
      out <- level_codes[x]
    } else {
      level_codes <- rep.int(2L, n_lvl)
      level_codes[ref_idx] <- 1L
      out <- level_codes[x]
    }
    both <- length(out) > 1L &&
      (isTRUE(out[[1L]] != out[[length(out)]]) || isTRUE(out[[1L]] != out[[length(out) %/% 2L]]) ||
       isTRUE(out[[1L]] != out[[2L]]) ||
       isTRUE(out[[length(out)]] != out[[length(out) - 1L]]))
    labels <- c(ref_name, "Oth")
    if (both && n_lvl == 2L && ref_idx[[1L]] == 1L && identical(labels, lvls)) return(x)
    present <- if (!both) tabulate(out, nbins = 2L) > 0L
    if (!both && !present[1L] && present[2L]) out <- out - 1L
    attributes(out) <- .factor_attributes(x, if (both || all(present)) labels else labels[present],
      drop_scores = n_lvl > 2L || !identical(if (n_lvl == 2L && ref_idx[[1L]] == 1L) labels else labels[level_codes], lvls))
    return(out)
  }
  tally <- if (n_lvl > length(x)) .factor_tally(x)
  candidate_codes <- if (is.null(tally)) seq_len(n_lvl) else tally$codes
  other <- if (!length(candidate_codes)) integer() else if (length(ref_idx) == 1L) {
    candidate_codes[candidate_codes != ref_idx]
  } else setdiff(candidate_codes, ref_idx)
  g <- stats::setNames(
    list(ref_idx, other),
    c(ref_name, "Oth")
  )
  .recode_factor(x, g, checked_indices = TRUE, tally = tally)
}


# ---- Shared helpers ----
.relevel_factor <- function(x, new_levels, permutation = NULL) {
  old_levels <- levels(x)
  if (identical(old_levels, new_levels)) return(x)
  ordinary <- identical(class(x), "factor") || identical(class(x), c("ordered", "factor"))
  if (length(old_levels) > length(x) && ordinary) {
    tally <- .factor_tally(x)
    observed <- tally$codes
    positions <- if (!length(observed)) NULL else if (!is.null(permutation) && !anyDuplicated(old_levels)) {
      match(observed, permutation)
    } else match(old_levels[observed], new_levels)
    out <- if (!length(observed)) {
      tally$row_codes
    } else if (identical(observed, positions)) {
      tally$row_codes
    } else if (length(observed) == 1L && length(x) == 1L) {
      positions
    } else if (length(observed) == 1L) {
      codes <- rep.int(positions, length(x))
      if (tally$counts[[1L]] < length(x)) codes[is.na(tally$row_codes)] <- NA_integer_
      codes
    } else if (identical(tally$row_codes, observed)) {
      positions
    } else if (length(observed) > 1L &&
               observed[[length(observed)]] - observed[[1L]] + 1L == length(observed)) {
      offset <- observed[[1L]] - 1L
      positions[if (offset) tally$row_codes - offset else tally$row_codes]
    } else positions[match(tally$row_codes, observed)]
  } else if (!is.null(permutation) && ordinary && !anyDuplicated(old_levels)) {
    # Reuse the known level positions rather than matching the string dictionary.
    positions <- integer(length(permutation))
    positions[permutation] <- seq_along(permutation)
    out <- positions[x]
  } else {
    out <- match(old_levels, new_levels)[x]
  }
  attributes(out) <- .factor_attributes(x, new_levels, old_levels = old_levels)
  out
}

.factor_attributes <- function(x, new_levels, old_levels = levels(x),
                                drop_scores = FALSE) {
  at <- attributes(x)
  changed <- !identical(old_levels, new_levels)
  ctr <- at[["contrasts"]]
  if ((is.matrix(ctr) || inherits(ctr, "Matrix")) && changed) {
    at[["contrasts"]] <- NULL
  }
  if (changed || drop_scores) at[["scores"]] <- NULL
  at[["levels"]] <- new_levels
  at
}

.as_factor <- function(x) {
  .register_integer64(x)
  if (is.factor(x)) return(x)
  if (!is.object(x) && length(x) == 1L && anyNA(x)) return(factor(x))
  if (inherits(x, "Period")) {
    labels <- as.character(.butterfly_category_labels(x))
    names(labels) <- names(x)
    return(factor(labels))
  }
  if (inherits(x, c("Date", "POSIXt"))) {
    n <- length(x)
    if (n >= 1024L && is.null(dim(x)) &&
        (identical(class(x), "Date") || identical(class(x), c("POSIXct", "POSIXt")))) {
      raw <- unclass(x)
      if (isTRUE(raw[[1L]] == raw[[n]] && raw[[1L]] == raw[[n %/% 2L]] &&
                 min(raw) == raw[[1L]] && max(raw) == raw[[1L]])) {
        label <- as.character(x[1L])
        if (!is.na(label)) {
          return(structure(rep.int(1L, n), names = names(x), levels = unname(label), class = "factor"))
        }
      }
      decreasing <- isTRUE(raw[[1L]] > raw[[n]]) &&
        isFALSE(is.unsorted(-raw[seq.int(1L, n, length.out = 32L)]))
      ordered <- if (decreasing) -raw else raw
      if (isTRUE(ordered[[1L]] < ordered[[n]]) && isFALSE(is.unsorted(ordered, strictly = TRUE))) {
        labels <- as.character(if (decreasing) rev(x) else x)
        if (!anyNA(labels) && !anyDuplicated(labels)) {
          ids <- if (decreasing) seq.int(n, 1L) else seq_len(n)
          return(structure(ids, names = names(x), levels = labels, class = "factor"))
        }
      } else if (!is.na(ordered[[1L]]) && !is.na(ordered[[n]]) && isFALSE(is.unsorted(ordered)) &&
                 "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
        sizes <- getExportedValue("vctrs", "vec_run_sizes")(raw)
        labels <- as.character(x[cumsum(sizes)])
        if (!anyNA(labels) && !anyDuplicated(labels)) {
          ids <- if (decreasing) seq.int(length(sizes), 1L) else seq_along(sizes)
          if (decreasing) labels <- rev(labels)
          return(structure(rep.int(ids, sizes), names = names(x), levels = labels, class = "factor"))
        }
      } else if (.pal_use_unique(raw)) {
        keys <- unique(raw)
        if (!any(is.nan(keys)) && !any(is.infinite(keys))) {
          keys <- sort.int(keys, na.last = NA)
          labels <- as.character(x[match(keys, raw)])
          if (!anyNA(labels) && !anyDuplicated(labels)) {
            return(structure(match(raw, keys), names = names(x), levels = labels, class = "factor"))
          }
        }
      }
    }
    labels <- .butterfly_category_labels(x)
    if (!identical(labels, x)) {
      names(labels) <- names(x)
      return(factor(labels, levels = unique(labels[order(x, na.last = NA)])))
    }
  }
  if (inherits(x, "haven_labelled")) x <- vctrs::vec_data(.scatter_axis_values(x))
  if (is.double(x) && identical(class(x), "AsIs") && is.null(dim(x))) x <- unclass(x)
  if (is.logical(x) && !is.object(x) && is.null(dim(x))) {
    n <- length(x)
    both <- n > 1L && (isTRUE(x[[1L]] != x[[n]]) ||
      (n >= 1024L && isTRUE(x[[1L]] != x[[n %/% 2L]])))
    has_false <- both || (n >= 1024L && (isFALSE(x[[1L]]) || isFALSE(x[[n]]))) || !all(x, na.rm = TRUE)
    has_true <- both || (n >= 1024L && (isTRUE(x[[1L]]) || isTRUE(x[[n]]))) || any(x, na.rm = TRUE)
    codes <- if (has_false) x + 1L else as.integer(x)
    labels <- if (has_false && has_true) c("FALSE", "TRUE") else if (has_false) "FALSE" else
      if (has_true) "TRUE" else character()
    return(structure(codes, names = names(x), levels = labels, class = "factor"))
  }
  if (is.character(x) && !is.object(x) && is.null(dim(x))) {
    n <- length(x)
    if (n >= 1024L) {
      first <- x[[1L]]
      if (is.na(first) && is.na(x[[n]]) && is.na(x[[n %/% 2L]]) && all(is.na(x))) {
        return(structure(rep.int(NA_integer_, n), names = names(x), levels = character(),
                         class = "factor"))
      }
      if (identical(first, x[[n]]) && identical(first, x[[n %/% 2L]]) &&
          grepl("^[ -~]*$", first, useBytes = TRUE) &&
          isTRUE(all(x == first))) {
        return(structure(rep.int(1L, n), names = names(x), levels = first, class = "factor"))
      }
    }
    if ((n < 1024L || !identical(first, x[[n]])) && isFALSE(is.unsorted(x, strictly = TRUE))) {
      return(structure(seq_along(x), names = names(x), levels = as.character(x),
                       class = "factor"))
    }
    if (n >= 1024L) {
      ascending <- isFALSE(is.unsorted(x))
      reversed <- if (!ascending && !is.na(x[[n]]) && !is.na(first) &&
                      isFALSE(is.unsorted(rev(x[seq.int(1L, n, length.out = 32L)])))) rev(x)
      descending <- length(reversed) && isFALSE(is.unsorted(reversed))
      if (descending && isFALSE(is.unsorted(reversed, strictly = TRUE))) {
        return(structure(seq.int(n, 1L), names = names(x), levels = as.character(reversed),
                         class = "factor"))
      }
      if ((ascending || descending) && "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
        sizes <- getExportedValue("vctrs", "vec_run_sizes")(x)
        if (length(sizes) < n / 4L) {
          labels <- x[cumsum(sizes)]
          if (!is.null(names(labels))) labels <- unname(labels)
          if (!anyDuplicated(labels) && !any(Encoding(labels) == "bytes")) {
            ids <- if (descending) seq.int(length(sizes), 1L) else seq_along(sizes)
            if (descending) labels <- rev(labels)
            return(structure(rep.int(ids, sizes), names = names(x), levels = labels, class = "factor"))
          }
        }
      }
    }
  }
  if (!is.object(x) && is.null(dim(x)) && (is.double(x) || is.integer(x))) {
    n <- length(x)
    first <- if (n >= 1024L) x[[1L]]
    if (length(first) && is.na(first) && is.na(x[[n]]) && is.na(x[[n %/% 2L]]) &&
        min(Inf, x, na.rm = TRUE) == Inf &&
        (is.integer(x) || max(-Inf, x, na.rm = TRUE) == -Inf)) {
      codes <- if (is.integer(x)) as.integer(x) else rep.int(NA_integer_, n)
      return(structure(codes, names = names(x), levels = character(), class = "factor"))
    }
    if (length(first) && isTRUE(first == x[[n]] && first == x[[n %/% 2L]] &&
                                min(x) == first && max(x) == first)) {
      return(structure(rep.int(1L, n), names = names(x), levels = as.character(first),
                       class = "factor"))
    }
    decreasing <- n >= 1024L && isTRUE(x[[1L]] > x[[n]]) &&
      isFALSE(is.unsorted(-x[seq.int(1L, n, length.out = 32L)]))
    ordered_values <- if (decreasing) -x else x
    if ((n < 1024L || isTRUE(ordered_values[[1L]] < ordered_values[[n]])) &&
        isFALSE(is.unsorted(ordered_values, strictly = TRUE))) {
      distinct <- if (decreasing) rev(x) else x
      codes <- if (decreasing) seq.int(n, 1L) else seq_along(x)
    } else if (n >= 1024L && (is.double(x) || isTRUE(abs(as.double(x[[n]]) - x[[1L]]) >= 2048)) &&
               isFALSE(is.unsorted(ordered_values))) {
      sizes <- if ("vec_run_sizes" %in% getNamespaceExports("vctrs")) {
        getExportedValue("vctrs", "vec_run_sizes")(x)
      } else diff(c(0L, which(x[-1L] != x[-n]), n))
      distinct <- x[if (is.integer(x)) cumsum(sizes) else c(1L, 1L + cumsum(sizes[-length(sizes)]))]
      if (decreasing) distinct <- rev(distinct)
      codes <- rep.int(if (decreasing) seq.int(length(sizes), 1L) else seq_along(sizes), sizes)
    } else if (n >= 1024L &&
               !isTRUE(abs(as.double(x[[n]]) - first) >= 2048) &&
               !(is.double(x) && isTRUE(first != trunc(first))) &&
               (lower <- min(.Machine$integer.max, x, na.rm = TRUE)) <=
               (upper <- max(-.Machine$integer.max, x, na.rm = TRUE)) &&
               (span <- as.double(upper) - lower) >= 0 && span < 2048L &&
               (is.integer(x) ||
                (lower >= -.Machine$integer.max && upper <= .Machine$integer.max &&
          lower == trunc(lower) && upper == trunc(upper) &&
          !isTRUE(x[[n %/% 2L]] != trunc(x[[n %/% 2L]])) &&
          !isTRUE(x[[n]] != trunc(x[[n]])) &&
          all(x == (codes_x <- as.integer(x)), na.rm = TRUE)))) {
      if (is.integer(x)) codes_x <- x
      lower <- as.integer(lower)
      bins <- if (lower == 1L) codes_x else if (lower > -.Machine$integer.max) {
        codes_x - (lower - 1L)
      } else codes_x - lower + 1L
      # Both extremes are observed, so a span of one cannot have interior gaps.
      counts <- if (span > 1L) tabulate(bins, nbins = span + 1L)
      if (span <= 1L || min(counts) > 0L) {
        distinct <- seq.int(lower, upper)
        codes <- bins
      } else {
        used <- counts > 0L
        distinct <- lower + (which(used) - 1L)
        codes <- cumsum(used)[bins]
      }
    } else if (.pal_use_unique(x)) {
      ids <- vctrs::vec_group_id(x)
      n_keys <- attr(ids, "n")
      keys <- if (n_keys == n) x else if (n_keys == 1L) x[1L] else
        if (ids[[n_keys]] == n_keys) x[seq_len(n_keys)] else unique(x, nmax = n_keys)
      if (n_keys && isTRUE(keys[[1L]] <= keys[[n_keys]]) &&
          isFALSE(is.unsorted(keys, strictly = TRUE))) {
        distinct <- keys
        codes <- as.integer(ids)
      } else {
        order_at <- if (n_keys == 2L && isTRUE(keys[[1L]] > keys[[2L]])) 2:1 else
          order(keys, na.last = NA)
        positions <- rep.int(NA_integer_, length(keys))
        positions[order_at] <- seq_along(order_at)
        distinct <- keys[order_at]
        codes <- positions[ids]
      }
    } else {
      distinct <- sort(unique(x), na.last = NA)
      codes <- match(x, distinct)
    }
    labels <- as.character(distinct)
    if (is.double(distinct) && length(labels) > 1L &&
        (if (length(labels) == 2L) identical(labels[[1L]], labels[[2L]]) else anyDuplicated(labels))) {
      labels <- sprintf("%.17g", distinct)
    }
    return(structure(codes, names = names(x), levels = labels, class = "factor"))
  }
  factor(x)
}

.register_integer64 <- function(x) {
  if (inherits(x, "integer64") && !requireNamespace("bit64", quietly = TRUE)) {
    cli::cli_abort("Interpreting integer64 values requires the {.pkg bit64} package.")
  }
}

.check_integer_index <- function(x, arg_name, n_levels) {
  if (!is.object(x) && !length(x) && is.null(dim(x)) &&
      (is.integer(x) || is.double(x))) return(integer())
  if (is.integer(x) && !is.object(x) && is.null(dim(x)) && length(x) == 1L &&
      isTRUE(x >= 1L && x <= n_levels)) {
    return(if (is.null(attributes(x))) x else as.integer(x))
  }
  if (is.integer(x) && !is.object(x) && is.null(dim(x)) && length(x) > 1L &&
      isTRUE(min(x) >= 1L && max(x) <= n_levels)) {
    return(if (is.null(attributes(x))) x else as.integer(x))
  }
  if (is.double(x) && !is.object(x) && is.null(dim(x)) && length(x) > 0L) {
    if (length(x) == 1L && isTRUE(x >= 1 && x <= n_levels && x <= .Machine$integer.max &&
                                  x == trunc(x))) return(as.integer(x))
    limits <- c(min(x), max(x))
    if (isTRUE(limits[1L] >= 1 && limits[2L] <= min(n_levels, .Machine$integer.max))) {
      indices <- as.integer(x)
      if (all(x == indices)) return(indices)
    }
  }
  .register_integer64(x)
  if (!is.numeric(x) || is.complex(x) || !is.null(dim(x)) || anyNA(x) ||
      ((!is.integer(x) || is.object(x)) &&
       (any(!is.finite(x)) || any(x != trunc(x))))) {
    cli::cli_abort("{.arg {arg_name}} must contain finite integer values, got: {.val {x}}.")
  }
  if (!length(x)) return(integer())
  if (!is.object(x)) {
    if (min(x) >= 1 && max(x) <= n_levels) return(as.integer(x))
  }
  oob <- x < 1 | x > n_levels
  if (any(oob)) {
    cli::cli_abort("{.arg {arg_name}} must be between 1 and {n_levels}, got: {.val {x[oob]}}.")
  }
  as.integer(x)
}
