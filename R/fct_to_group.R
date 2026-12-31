# =============================================================================
# fct_to_group.R -- Group factor levels by integer indices with auto-naming
# =============================================================================

#' Group Factor Levels by Integer Indices
#'
#' Collapses factor levels into new groups specified by integer indices.
#' Companion to [fct_to_combine()]: where `fct_to_combine()` merges multiple
#' columns row-wise, `fct_to_group()` regroups levels of a single factor.
#'
#' Auto-names unnamed groups as `paste0(name_prefix, paste(idx, collapse = name_sep))`,
#' e.g. `g1/3`, `g2/4`, `g5`. User-supplied list names take precedence.
#'
#' @param x A factor or character vector. Character is auto-coerced via
#'   `factor(x)`.
#' @param g_lis A list of integer index vectors. Each element specifies the
#'   level positions to merge into one new group. Either fully named (user
#'   names used as new level names) or unnamed (auto-named via
#'   `name_prefix` + `name_sep`). Indices must be between 1 and `nlevels(x)`.
#'   Values must be finite and non-missing. Empty groups add no levels.
#'   Integer64 indices require \pkg{bit64}, which is loaded when needed.
#' @param name_prefix Prefix for auto-generated group names. Default `"g"`.
#' @param name_sep Separator for auto-generated group names. Default `"/"`.
#'
#' @return A factor with regrouped levels. Levels not covered by any group
#'   in `g_lis` are kept as-is (matching [fct_cat()]'s behavior).
#'
#' @examples
#' x <- factor(c("I","II","III","IV","V"))
#'
#' # Auto-named groups
#' fct_to_group(x, list(c(1,3), c(2,4), 5))
#' # -> levels: g1/3, g2/4, g5
#'
#' # User-named groups (names take precedence)
#' fct_to_group(x, list(early = 1:2, late = 3:5))
#' # -> levels: early, late
#'
#' # Custom prefix / separator
#' fct_to_group(x, list(c(1,3), c(2,4), 5),
#'              name_prefix = "G", name_sep = "+")
#' # -> levels: G1+3, G2+4, G5
#'
#' # In dplyr::mutate
#' \dontrun{
#' library(dplyr)
#' df %>% mutate(group1 = fct_to_group(group, list(c(1,3), c(2,4), 5)))
#' }
#'
#' @export
#' @family factor tools
fct_to_group <- function(x, g_lis,
                         name_prefix = "g",
                         name_sep    = "/") {

  if (!is.list(g_lis) || !is.null(dim(g_lis)) || length(g_lis) == 0L) {
    cli::cli_abort("{.arg g_lis} must be a non-empty list of integer index vectors.")
  }

  cur_names <- names(g_lis)
  unnamed <- if (is.null(cur_names)) seq_along(g_lis) else {
    supplied <- nzchar(cur_names, keepNA = TRUE)
    if (!isTRUE(all(supplied))) {
      if (any(supplied, na.rm = TRUE)) which(!supplied | is.na(supplied)) else seq_along(g_lis)
    }
  }
  if (length(unnamed)) {
    if (length(unnamed) == length(g_lis)) cur_names <- NULL
    for (arg in c("name_prefix", "name_sep")) {
      value <- get(arg)
      if (!is.character(value) || !is.null(dim(value)) || length(value) != 1L || is.na(value))
        cli::cli_abort("{.arg {arg}} must be a single non-missing string.")
    }
  }
  x <- .as_factor(x)
  plain_indices <- function(idx) (is.integer(idx) || is.double(idx)) && is.null(attributes(idx))
  group_indices <- NULL
  group_size <- sizes <- NULL
  if ((length(g_lis) >= 1024L || (length(g_lis) >= 8L && !is.object(g_lis))) &&
      all(vapply(g_lis, plain_indices, logical(1L)))) {
    sizes <- lengths(g_lis, use.names = FALSE)
    if (length(unnamed) || length(g_lis) >= 1024L) {
      max_size <- max(sizes)
      if (!max_size || (sizes[[1L]] == max_size && sizes[[length(sizes)]] == max_size &&
                         min(sizes) == max_size)) {
        group_size <- sizes[[1L]]
      }
    }
    if (identical(group_size, 1L) && length(g_lis) >= 1024L) {
      group_indices <- .check_integer_index(unlist(g_lis, use.names = FALSE), "g_lis", nlevels(x))
    } else {
      # Preserve the first invalid group's diagnostic on the per-block path.
      group_indices <- tryCatch(
        .check_integer_index(unlist(g_lis, use.names = FALSE), "g_lis", nlevels(x)),
        error = function(e) NULL
      )
    }
  }
  if (is.null(group_indices)) {
    if (length(g_lis) == 1L && !is.object(g_lis)) {
      g_lis[[1L]] <- .check_integer_index(g_lis[[1L]], "g_lis", nlevels(x))
    } else {
      g_lis <- lapply(g_lis, .check_integer_index, arg_name = "g_lis", n_levels = nlevels(x))
    }
  }

  # Auto-name unnamed elements; user names take precedence
  if (length(unnamed) && !is.null(group_indices) && identical(group_size, 0L)) {
    if (is.null(cur_names)) cur_names <- rep.int(paste0(name_prefix, ""), length(unnamed)) else
      cur_names[unnamed] <- paste0(name_prefix, "")
  } else if (length(unnamed) && !is.null(group_indices) && identical(group_size, 1L)) {
    if (length(unnamed) == length(sizes)) {
      cur_names <- paste0(name_prefix, group_indices)
    } else {
      cur_names[unnamed] <- paste0(name_prefix, group_indices[unnamed])
    }
  } else if (is.null(cur_names) && length(group_indices) && max_size == 1L) {
    suffix <- character(length(sizes))
    suffix[sizes == 1L] <- group_indices
    cur_names <- paste0(name_prefix, suffix)
  } else if (length(unnamed) && length(group_indices) && is.null(group_size) &&
             max_size <= 2L) {
    # Read short groups directly from the validated indices and their offsets.
    widths <- if (length(unnamed) == length(sizes)) sizes else sizes[unnamed]
    ends <- cumsum(sizes)
    if (length(unnamed) != length(sizes)) ends <- ends[unnamed]
    single <- widths == 1L
    only_single <- all(single)
    only_pairs <- widths[[1L]] == 2L && min(widths) == 2L
    if (only_single) {
      suffix <- as.character(group_indices[ends])
    } else if (only_pairs) {
      suffix <- paste(group_indices[ends - 1L], group_indices[ends], sep = name_sep)
    } else {
      suffix <- character(length(unnamed))
      if (any(single)) suffix[single] <- group_indices[ends[single]]
    }
    pair <- if (!only_single && !only_pairs && max_size == 2L) which(widths == 2L)
    if (length(pair)) {
      pair_end <- if (length(pair) == length(ends)) ends else ends[pair]
      suffix[pair] <- paste(group_indices[pair_end - 1L], group_indices[pair_end], sep = name_sep)
    }
    if (is.null(cur_names)) cur_names <- paste0(name_prefix, suffix) else
      cur_names[unnamed] <- paste0(name_prefix, suffix)
  } else if (length(unnamed) && !is.null(group_indices) &&
             !is.null(group_size) && group_size > 1L && group_size <= 32L) {
    if (group_size == 2L) {
      ends <- if (is.null(cur_names)) seq.int(2L, by = 2L, length.out = length(sizes)) else
        if (length(group_indices) <= .Machine$integer.max) unnamed * 2L else unnamed * 2
      suffix <- paste(group_indices[ends - 1L], group_indices[ends], sep = name_sep)
    } else {
      offsets <- if (length(group_indices) <= .Machine$integer.max) {
        if (is.null(cur_names)) seq.int(0L, by = group_size, length.out = length(sizes)) else
          (unnamed - 1L) * group_size
      } else (as.double(unnamed) - 1) * group_size
      suffix <- if (group_size == 3L) {
        paste(group_indices[offsets + 1L], group_indices[offsets + 2L],
              group_indices[offsets + 3L], sep = name_sep)
      } else {
        pieces <- lapply(seq_len(group_size), function(i) group_indices[offsets + i])
        do.call(paste, c(pieces, list(sep = name_sep)))
      }
    }
    if (is.null(cur_names)) cur_names <- paste0(name_prefix, suffix) else
      cur_names[unnamed] <- paste0(name_prefix, suffix)
  } else if (length(unnamed)) {
    if (!is.null(group_indices) && (is.object(g_lis) ||
        !all(vapply(g_lis, is.integer, logical(1L))))) {
      ends <- cumsum(sizes)
      selected <- lapply(unnamed, function(i) {
        if (!sizes[[i]]) integer() else group_indices[seq.int(ends[[i]] - sizes[[i]] + 1L, ends[[i]])]
      })
    } else selected <- if (length(unnamed) == length(g_lis) && !is.object(g_lis))
      g_lis else g_lis[unnamed]
    selected_sizes <- if (length(selected) == 1L && !is.object(selected)) length(selected[[1L]]) else
      if (is.null(group_indices)) lengths(selected) else
      if (length(unnamed) == length(sizes)) sizes else sizes[unnamed]
    single <- selected_sizes == 1L
    if (all(single)) {
      suffixes <- if (length(selected) == 1L) selected[[1L]] else unlist(selected, use.names = FALSE)
    } else if (selected_sizes[[1L]] > 1L && min(selected_sizes) > 1L) {
      suffixes <- if (length(selected) == 1L) paste(selected[[1L]], collapse = name_sep) else
        vapply(selected, paste, character(1L), collapse = name_sep, USE.NAMES = FALSE)
    } else {
      suffixes <- character(length(selected))
      if (any(single)) suffixes[single] <- unlist(selected[single], use.names = FALSE)
      multiple <- which(selected_sizes > 1L)
      if (length(multiple)) {
        suffixes[multiple] <- vapply(selected[multiple], paste, character(1L), collapse = name_sep)
      }
    }
    if (is.null(cur_names)) cur_names <- paste0(name_prefix, suffixes) else
      cur_names[unnamed] <- paste0(name_prefix, suffixes)
  }
  if (length(unnamed) || is.object(g_lis)) names(g_lis) <- cur_names

  .recode_factor(x, g_lis, checked_indices = TRUE, indices = group_indices, group_sizes = sizes)
}
