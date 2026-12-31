# =============================================================================
# fct_to_combine.R -- Combine several vectors / columns into one factor
# =============================================================================
#
# Architecture (S3 generic, 2 layers):
#
#   L1  fct_to_combine(...)                         -- public generic
#         |   pure-dots generic dispatching on named data.frame x or first input,
#         |   so do.call() / rlang::exec() over a named list still works
#         +-- L2  fct_to_combine.data.frame()   combine selected columns
#         +-- L2  fct_to_combine.default()      combine bare vectors
# =============================================================================

#' Combine Multiple Vectors / Columns into a Single Factor (generic)
#'
#' S3 generic that pastes several vectors cell-wise into one factor. Levels are
#' the unique combinations sorted by each input's factor-level order (preserving
#' meaningful orderings such as TNM stages or graded categories), not
#' alphabetic. Dispatches on an explicitly named data.frame \code{x}, or
#' otherwise on the first argument:
#' \itemize{
#'   \item \strong{vectors} -- \code{fct_to_combine(v1, v2, ...)} returns the
#'     combined factor directly (also resolves a single character vector of
#'     column names inside a \pkg{dplyr} data mask).
#'   \item \strong{data.frame} -- \code{fct_to_combine(data, vars, var_name)}
#'     combines the named columns, appends the result as a new column, and
#'     returns the whole data frame (pipe-friendly).
#' }
#'
#' Conceptually similar to \code{forcats::fct_cross()} and
#' \code{base::interaction()}, but with a default separator (\code{" & "}) tuned
#' for clinical / epidemiological group labels. For regrouping levels of a
#' single factor (the dual operation), see \code{\link{fct_to_group}()}.
#'
#' A row is missing if any input is missing according to its \code{is.na()}
#' method, including \code{NaN} and SPSS user-missing values and ranges.
#' The literal string \code{"NA"} remains an ordinary category.
#' Non-factor inputs are sorted by value, with exact 64-bit integer ordering
#' for \code{integer64} vectors from \pkg{bit64}. They are grouped by their
#' original values before conversion to text, so numeric formatting cannot
#' silently merge distinct combinations.
#' If distinct combinations produce the same label, the function errors;
#' choose a different \code{sep} or relabel the inputs to disambiguate them.
#' For numeric formatting collisions, format the values explicitly with enough
#' precision before combining, for example using \code{sprintf("\%.17g", x)}.
#'
#' Inside grouped or rowwise \code{dplyr::mutate()}, combinations are computed
#' separately for each group. When dplyr combines the results, their level
#' order may differ from whole-data ordering and change the first level used
#' as a model reference. To use one level order across the data, use the
#' data.frame method on the whole data frame; its grouping is retained.
#' Replacing a rowwise grouping column also updates its grouping keys.
#'
#' @param x First input. A factor / character / vector (vector method), OR a
#'   data.frame (data.frame method). A \pkg{data.table} input is copied before
#'   writing the result; keys and indices affected by replacement are cleared.
#' @param ... (vector method) One-dimensional atomic vectors of equal length
#'   to combine. Raw vectors must be converted explicitly before use.
#'   \pkg{lubridate} Duration and Period vectors must be converted explicitly
#'   to values in the intended time unit before combining.
#'   Must be empty for the data.frame method. A
#'   single character vector of column names (length >= 2) is resolved through
#'   \code{dplyr::pick(all_of(.))} when called inside a data-masking verb,
#'   enabling \code{mutate(g = fct_to_combine(c("sex", "age")))}.
#'   This shortcut always interprets a character vector of length >= 2 as
#'   column names; use \code{factor(x)} to combine a single character vector
#'   of values. Grouping columns are unavailable to \code{pick()}; pass such
#'   columns directly as vectors or use the data.frame method.
#'   Repeated, missing and empty column names are rejected. Names attached to
#'   a column-name vector are ignored.
#'   Vector names do not affect combinations. The name \code{sep} is reserved
#'   for the separator; combine a column named \code{sep} with the data.frame
#'   method, or remove column-list names before \code{do.call()}.
#' @param vars (data.frame method) One-dimensional character vector of >= 2
#'   column names to combine. Names must be unique, non-missing and non-empty, and identify
#'   unambiguous columns in the data frame.
#' @param var_name (data.frame method) Name of the new column. Default
#'   \code{NULL} = \code{paste(vars, collapse = "_")}. Otherwise a single
#'   non-missing, non-empty string. An existing column of this name is replaced.
#'   A name matching multiple existing columns is rejected.
#' @param sep A single non-missing string separating cell values. Default
#'   \code{" & "}; an empty string is allowed.
#'
#' @return A factor (vector method) of length \code{length(..1)}; or the input
#'   data frame with the combined column appended (data.frame method).
#'
#' @examples
#' df <- data.frame(
#'   sex = factor(rep(c("F", "M"), each = 3)),
#'   age = factor(rep(c("young", "mid", "old"), 2),
#'                levels = c("young", "mid", "old"))
#' )
#'
#' # ---- vector method ----
#' fct_to_combine(df$sex, df$age)
#' fct_to_combine(df$sex, df$age, sep = "_")
#'
#' # ---- data.frame method (appends a column, pipe-friendly) ----
#' fct_to_combine(df, c("sex", "age"))                       # new col "sex_age"
#' fct_to_combine(df, c("sex", "age"), var_name = "group")   # new col "group"
#'
#' # Inside mutate (vector method, most natural usage)
#' \donttest{
#' library(dplyr)
#' df %>% mutate(grp = fct_to_combine(sex, age))
#' df %>% mutate(grp = fct_to_combine(c("sex", "age")))
#' # pipe with the data.frame method
#' df |> fct_to_combine(c("sex", "age"), var_name = "group")
#' # One level order across the whole data, while retaining dplyr groups
#' df %>% group_by(age) %>%
#'   fct_to_combine(c("sex", "age"), var_name = "group")
#' }
#'
#' @export
#' @family factor tools
#' @seealso \code{\link{fct_to_group}()}, \code{\link{fct_cat}()},
#'   \code{\link{fct_label}()}
fct_to_combine <- function(...) {
  # Pure-`...` generic so that `do.call(fct_to_combine, df[vars])` and
  # `rlang::exec(fct_to_combine, !!!df[vars])` (which spread a *named* list of
  # column vectors) still work -- a named first formal `x` would be left
  # unbound by such calls. Named data-frame x may follow the method controls.
  dots <- list(...)
  obj  <- if (length(dots) >= 1L) dots[[1L]] else NULL
  if (is.data.frame(dots[["x"]])) obj <- dots[["x"]]
  UseMethod("fct_to_combine", obj)
}

#' @rdname fct_to_combine
#' @export
fct_to_combine.data.frame <- function(x, vars, var_name = NULL, sep = " & ", ...) {
  rlang::check_dots_empty()
  if (missing(vars) || !is.character(vars) || !is.null(dim(vars)) ||
      length(vars) < 2L) {
    cli::cli_abort(c(
      "{.arg vars} must be a one-dimensional character vector of >= 2 column names.",
      "i" = "e.g. {.code fct_to_combine(df, c(\"sex\", \"age\"))}"
    ))
  }
  if (anyNA(vars) || !all(nzchar(vars)) ||
      (if (length(vars) == 2L && !is.object(vars)) vars[[1L]] == vars[[2L]] else anyDuplicated(vars))) {
    cli::cli_abort("{.arg vars} must contain unique, non-missing, non-empty column names.")
  }
  if (!is.null(names(vars))) vars <- unname(vars)
  if (!is.null(var_name) &&
      (!is.character(var_name) || !is.null(dim(var_name)) || length(var_name) != 1L ||
       is.na(var_name) || !nzchar(var_name))) {
    cli::cli_abort("{.arg var_name} must be NULL or a single non-missing, non-empty string.")
  }
  frame_names <- names(x)
  full_frame <- identical(vars, frame_names)
  direct <- full_frame && identical(class(x), "data.frame")
  positions <- if (!direct) {
    if (full_frame) seq_along(vars) else match(vars, frame_names)
  }
  if (!full_frame && anyNA(positions)) {
    miss <- vars[is.na(positions)]
    cli::cli_abort("Column{?s} {.val {miss}} not found in the data frame.")
  }
  duplicate_names <- !full_frame && anyDuplicated(frame_names) > 0L
  if (duplicate_names && anyDuplicated(frame_names[frame_names %in% vars])) {
    cli::cli_abort("Selected column names must be unique in the data frame.")
  }
  new_var <- if (!is.null(var_name)) var_name else paste(vars, collapse = "_")
  if (duplicate_names && sum(frame_names == new_var, na.rm = TRUE) > 1L) {
    cli::cli_abort("Output column name {.val {new_var}} is ambiguous in the data frame.")
  }
  fields <- if (direct) {
    unname(as.list(x))
  } else lapply(positions, function(j) x[[j]])
  combined <- if (length(fields) == 2L) {
    fct_to_combine.default(fields[[1L]], fields[[2L]], sep = sep)
  } else do.call(fct_to_combine.default, c(fields, list(sep = sep)))
  if (new_var %in% frame_names && identical(x[[new_var]], combined)) return(x)
  if (inherits(x, "data.table")) {
    if (!requireNamespace("data.table", quietly = TRUE)) {
      cli::cli_abort("Combining data.table columns requires the {.pkg data.table} package.")
    }
    x <- data.table::copy(x)
    data.table::set(x, j = new_var, value = combined)
  } else if (inherits(x, "rowwise_df")) {
    x <- dplyr::dplyr_col_modify(x, stats::setNames(list(combined), new_var))
  } else {
    x[[new_var]] <- combined
  }
  x
}

#' @rdname fct_to_combine
#' @export
fct_to_combine.default <- function(..., sep = " & ") {
  if (!is.character(sep) || !is.null(dim(sep)) || length(sep) != 1L || is.na(sep)) {
    cli::cli_abort("{.arg sep} must be a single non-missing string.")
  }
  args <- list(...)
  if (length(args) < 1L) {
    cli::cli_abort("Must supply at least one vector in {.arg ...}.")
  }

  # Single character vector of length >= 2 -> treat as column names and
  # resolve through dplyr::pick(all_of(.)) from the enclosing data mask
  # (mutate / summarise / filter). This enables:
  #   mutate(g = fct_to_combine(c("sex", "age")))
  #   exposure_names <- c("sex","age"); mutate(g = fct_to_combine(exposure_names))
  if (length(args) == 1L && is.character(args[[1L]]) && is.null(dim(args[[1L]])) &&
      length(args[[1L]]) >= 2L) {
    cols <- unname(args[[1L]])
    if (anyNA(cols) || any(!nzchar(cols)) || anyDuplicated(cols)) {
      cli::cli_abort("Column names must be unique, non-missing and non-empty.")
    }
    args <- tryCatch(
      as.list(dplyr::pick(dplyr::all_of(cols))),
      error = function(e) {
        cli::cli_abort(c(
          "Cannot resolve column names {.val {cols}}.",
          "i" = "Call inside {.fn dplyr::mutate} / {.fn dplyr::summarise}, pass column vectors directly via {.code !!!df[cols]}, or use the data.frame method {.code fct_to_combine(df, cols)}.",
          "x" = conditionMessage(e)
        ), call = NULL)
      }
    )
  }

  raw_inputs <- vapply(args, function(v) {
    if (!is.atomic(v) || !is.null(dim(v))) NA else is.raw(v)
  }, logical(1L))
  if (anyNA(raw_inputs)) {
    cli::cli_abort("All inputs must be one-dimensional atomic vectors.")
  }
  if (any(raw_inputs)) {
    cli::cli_abort("Raw vectors are not supported; convert them explicitly before combining.")
  }
  lens <- vapply(args, length, integer(1L))
  if ((length(lens) == 2L && lens[[1L]] != lens[[2L]]) ||
      (length(lens) > 2L && min(lens) != max(lens))) {
    cli::cli_abort(c(
      "All inputs must have the same length.",
      "i" = "Got lengths: {paste(lens, collapse = ', ')}."
    ))
  }

  n <- lens[[1L]]
  n_args <- length(args)
  if (!n && all(vapply(args, function(x) {
    !is.object(x) || identical(class(x), "factor") || identical(class(x), c("ordered", "factor"))
  }, logical(1L)))) {
    return(structure(integer(), levels = character(), class = "factor"))
  }
  if (n_args >= 2L && (n_args <= 4L || (n_args <= 8L && n >= 1024L) ||
      (n_args <= 12L && n >= 4096L)) &&
      all(vapply(args, function(x) is.logical(x) && !is.object(x), logical(1L)))) {
    # Missing flag values propagate through the tuple code.
    shared_flags <- if (n_args == 2L && n < 1024L) rlang::is_reference(args[[1L]], args[[2L]]) else
      n >= 1024L && if (n_args == 2L) identical(args[[1L]], args[[2L]]) else
      all(vapply(args[-1L], rlang::is_reference, logical(1L), y = args[[1L]]))
    if (shared_flags) {
      flags <- args[[1L]]
      both <- isTRUE(flags[[1L]] != flags[[n]]) ||
        (n >= 1024L && isTRUE(flags[[1L]] != flags[[n %/% 2L]]))
      has_false <- both || isFALSE(flags[[1L]]) || isFALSE(flags[[n]]) || !all(flags, na.rm = TRUE)
      has_true <- both || isTRUE(flags[[1L]]) || isTRUE(flags[[n]]) || any(flags, na.rm = TRUE)
      codes <- if (has_false) 1L + flags else as.integer(flags)
      observed <- if (has_false && has_true) c(FALSE, TRUE) else
        if (has_false) FALSE else if (has_true) TRUE else logical()
      labels <- if (n_args == 2L) paste(observed, observed, sep = sep) else
        if (n_args == 3L) paste(observed, observed, observed, sep = sep) else
          do.call(paste, c(rep(list(observed), n_args), list(sep = sep)))
      if (!is.null(names(codes))) codes <- unname(codes)
      return(structure(codes, levels = labels, class = "factor"))
    }
    packed <- 2L * args[[1L]] + args[[2L]]
    if (n_args > 2L) {
      for (i in seq.int(3L, n_args)) packed <- 2L * packed + args[[i]]
    }
    packed <- packed + 1L
    n_bins <- bitwShiftL(1L, length(args))
    present <- tabulate(packed, nbins = n_bins) > 0L
    keys <- if (all(present)) seq.int(0L, n_bins - 1L) else which(present) - 1L
    if (!length(keys)) {
      if (!is.null(names(packed))) packed <- unname(packed)
      return(structure(packed, levels = character(), class = "factor"))
    }
    labels <- if (n_args == 2L) {
      paste(keys >= 2L, bitwAnd(keys, 1L) != 0L, sep = sep)
    } else if (n_args == 3L) {
      paste(keys >= 4L, bitwAnd(keys, 2L) != 0L, bitwAnd(keys, 1L) != 0L, sep = sep)
    } else {
      fields <- lapply(seq.int(n_args - 1L, 0L), function(i) bitwAnd(keys, bitwShiftL(1L, i)) != 0L)
      do.call(paste, c(fields, list(sep = sep)))
    }
    codes <- if (keys[[length(keys)]] == length(keys) - 1L) {
      if (is.null(names(packed))) packed else unname(packed)
    } else cumsum(present)[packed]
    return(structure(codes, levels = labels, class = "factor"))
  }
  if (length(args) == 1L) {
    x <- args[[1L]]
    if (is.character(x) && !is.object(x) && n == 1L) return(factor(unname(x)))
    if (is.logical(x) && !is.object(x)) return(.as_factor(if (is.null(names(x))) x else unname(x)))
    if (is.integer(x) && !is.object(x)) {
      if (is.null(attributes(x))) return(.as_factor(x))
      if (all(names(attributes(x)) %in% "names")) return(.as_factor(unname(x)))
    }
    if (is.numeric(x) && !is.object(x) && n > 1L) {
      ascending <- isTRUE(x[[1L]] < x[[n]]) && isFALSE(is.unsorted(x, strictly = TRUE))
      decreasing <- !ascending && n >= 1024L && isTRUE(x[[1L]] > x[[n]]) &&
        isFALSE(is.unsorted(-x[seq.int(1L, n, length.out = 32L)]))
      ordered <- if (decreasing) -x else x
      descending <- decreasing && isFALSE(is.unsorted(ordered, strictly = TRUE))
      if (ascending || descending) {
        labels <- as.character(if (descending) rev(x) else x)
        codes <- if (descending) seq.int(n, 1L) else seq_along(x)
        if (!anyDuplicated(labels)) return(structure(codes, levels = labels, class = "factor"))
      } else if (n >= 1024L && !is.na(ordered[[1L]]) && !is.na(ordered[[n]]) &&
                 isFALSE(is.unsorted(ordered)) &&
                 "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
        sizes <- getExportedValue("vctrs", "vec_run_sizes")(x)
        keys <- x[cumsum(sizes)]
        labels <- as.character(if (decreasing) rev(keys) else keys)
        if (!anyDuplicated(labels)) {
          ids <- if (decreasing) seq.int(length(sizes), 1L) else seq_along(sizes)
          return(structure(rep.int(ids, sizes), levels = labels, class = "factor"))
        }
      }
    }
    if (identical(class(x), "factor") || identical(class(x), c("ordered", "factor"))) {
      if (!n) return(structure(integer(), levels = character(), class = "factor"))
      n_levels <- nlevels(x)
      if (!n_levels) return(structure(as.integer(x), levels = character(), class = "factor"))
      if (n_levels == 1L) {
        values <- as.integer(x)
        label <- levels(x)
        if (is.na(label)) label <- "NA"
        if (is.na(values[[1L]]) && is.na(values[[n]]) && is.na(values[[(n + 1) %/% 2L]]) &&
            min(2L, values, na.rm = TRUE) != 1L) label <- character()
        return(structure(values, levels = label, class = "factor"))
      }
      tally <- .factor_tally(x)
      observed <- tally$codes
      if (!length(observed)) return(structure(tally$row_codes, levels = character(), class = "factor"))
      all_levels <- levels(x)
      lvls <- if (length(observed) == length(all_levels)) all_levels else all_levels[observed]
      if (is.na(lvls[[1L]]) || is.na(lvls[[length(lvls)]]) || anyNA(lvls)) lvls[is.na(lvls)] <- "NA"
      if (length(lvls) > 1L &&
          (if (length(lvls) == 2L) lvls[[1L]] == lvls[[2L]] else anyDuplicated(lvls))) {
        cli::cli_abort(c(
          "Distinct combinations produce the same label.",
          "i" = "Choose a different {.arg sep} or relabel the inputs."
        ))
      }
      codes <- if (length(observed) == n_levels ||
                   observed[[length(observed)]] == length(observed)) {
        tally$row_codes
      } else if (length(observed) == 1L) {
        codes <- rep.int(1L, n)
        if (tally$counts[[1L]] < n) codes[is.na(tally$row_codes)] <- NA_integer_
        codes
      } else if (length(observed) == n && identical(tally$row_codes, observed)) {
        seq_len(n)
      } else if (length(observed) > 1L &&
                 observed[[length(observed)]] - observed[[1L]] + 1L == length(observed)) {
        tally$row_codes - (observed[[1L]] - 1L)
      } else {
        match(tally$row_codes, observed)
      }
      return(structure(codes, levels = lvls, class = "factor"))
    }
  }
  early_filter <- all(vapply(args, function(x) {
    !is.object(x) || identical(class(x), "factor") || identical(class(x), c("ordered", "factor"))
  }, logical(1L)))
  missing_union <- function(columns, stop_when_complete = FALSE) {
    if (!length(columns)) return(NULL)
    combined <- is.na(columns[[1L]])
    if (length(columns) > 1L) {
      for (j in seq.int(2L, length(columns))) {
        if (stop_when_complete && (rlang::is_reference(columns[[1L]], columns[[j]]) ||
            (j > 2L && rlang::is_reference(columns[[j - 1L]], columns[[j]])))) next
        if (stop_when_complete && !isFALSE(combined[[1L]]) && all(combined)) break
        combined <- combined | is.na(columns[[j]])
      }
    }
    combined
  }
  missing_rows <- if (early_filter) {
    previous <- NULL
    previous_missing <- FALSE
    incomplete <- vapply(args, function(value) {
      reusable <- length(args) > 1L
      if (reusable && rlang::is_reference(value, previous)) return(previous_missing)
      missing <- (reusable && !is.object(value) && !is.expression(value) && is.na(value[[length(value)]])) ||
        anyNA(if (is.object(value)) unclass(value) else value)
      if (reusable) {
        previous <<- value
        previous_missing <<- missing
      }
      missing
    }, logical(1L))
    if (any(incomplete)) {
      if (n_args == 2L && !all(incomplete)) is.na(args[[if (incomplete[[1L]]) 1L else 2L]]) else
        missing_union(if (all(incomplete)) args else args[incomplete], stop_when_complete = TRUE)
    }
  }
  if (length(missing_rows) && !isFALSE(missing_rows[[1L]]) &&
      !isFALSE(missing_rows[[n]]) && all(missing_rows)) {
    return(structure(rep.int(NA_integer_, n), levels = character(), class = "factor"))
  }

  encode_input <- function(v) {
    if (inherits(v, c("Duration", "Period"))) {
      cli::cli_abort("Duration and Period vectors are not supported; convert them explicitly to the intended time unit before combining.")
    }
    # Register class methods even when inputs were restored from an RDS file.
    if (inherits(v, "haven_labelled")) loadNamespace("labelled")
    if (inherits(v, "integer64") && !requireNamespace("bit64", quietly = TRUE)) {
      cli::cli_abort("Combining integer64 vectors requires the {.pkg bit64} package.")
    }
    if (is.factor(v)) {
      return(list(codes = as.integer(v), labels = levels(v)))
    }
    n <- length(v)
    if (is.logical(v) && !is.object(v)) {
      if (n >= 1024L && isTRUE(v[[1L]] == v[[n]] && v[[1L]] == v[[n %/% 2L]]) &&
          (if (v[[1L]]) isTRUE(all(v)) else isFALSE(any(v)))) {
        return(list(codes = rep.int(1L, n), labels = as.character(v[[1L]])))
      }
      return(list(codes = v + 1L, labels = c("FALSE", "TRUE")))
    }
    if (!is.object(v) && (is.integer(v) || is.double(v)) && n > 1024L &&
        isTRUE(v[[1L]] == v[[n]] && v[[1L]] == v[[n %/% 2L]] && min(v) == max(v))) {
      return(list(codes = rep.int(1L, n), labels = as.character(v[[1L]])))
    }
    if (!is.object(v) && (is.integer(v) || is.double(v)) && n > 1024L &&
        !isTRUE(abs(as.double(v[[n]]) - v[[1L]]) >= 4096) &&
        (is.integer(v) || isTRUE(v[[1L]] == trunc(v[[1L]]) && v[[n]] == trunc(v[[n]])))) {
      lower <- min(Inf, v, na.rm = TRUE)
      if (is.finite(lower)) {
        upper <- max(v, na.rm = TRUE)
        compact <- upper - lower < 4096L &&
          lower >= -.Machine$integer.max && upper <= .Machine$integer.max
        if (compact && (is.integer(v) || !isTRUE(v[[n %/% 2L]] != trunc(v[[n %/% 2L]])))) {
          codes <- if (is.integer(v)) v else as.integer(v)
          if (is.integer(v) || all(v == codes, na.rm = TRUE)) {
            lower <- as.integer(lower)
            if (lower != 1L) codes <- if (lower > -.Machine$integer.max) {
              codes - (lower - 1L)
            } else codes - lower + 1L
            return(list(codes = codes, labels = as.character(seq.int(lower, upper))))
          }
        }
      }
    }
    if (is.character(v) && !is.object(v) && (early_filter || !anyNA(v))) {
      if (length(v) >= 1024L) {
        label <- v[[1L]]
        if (identical(label, v[[n]]) && identical(label, v[[n %/% 2L]]) &&
            grepl("^[ -~]*$", label, useBytes = TRUE) &&
            all(v == label)) {
          return(list(codes = rep.int(1L, length(v)), labels = label))
        }
      }
      if ((n < 1024L || !identical(label, v[[n]])) && isFALSE(is.unsorted(v, strictly = TRUE))) {
        return(list(codes = seq_along(v), labels = as.character(v)))
      }
      if (n >= 1024L) {
        sample <- seq.int(1L, n - 1L, length.out = 32L)
        if (sum(v[sample] == v[sample + 1L], na.rm = TRUE) >= 24L &&
            "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
          sizes <- getExportedValue("vctrs", "vec_run_sizes")(v)
          keys <- if (length(sizes) < n / 4L) v[cumsum(sizes)]
          if (length(keys) && (length(keys) == 1L || !identical(keys[[1L]], keys[[length(keys)]])) &&
              !anyDuplicated(keys) && !any(Encoding(keys) == "bytes")) {
            if (is.unsorted(keys)) {
              ordered <- order(keys)
              codes <- integer(length(keys))
              codes[ordered] <- seq_along(ordered)
              keys <- keys[ordered]
            } else codes <- seq_along(sizes)
            return(list(codes = rep.int(codes, sizes), labels = as.character(keys)))
          }
        }
      }
      ids <- vctrs::vec_group_id(v)
      n_keys <- attr(ids, "n")
      values <- if (n_keys == length(v)) v else if (n_keys == 1L) v[1L] else
        if (ids[[n_keys]] == n_keys) v[seq_len(n_keys)] else v[!duplicated(ids, nmax = n_keys)]
      if (!is.unsorted(values)) return(list(codes = as.integer(ids), labels = as.character(values)))
      order_at <- order(values)
      positions <- integer(length(order_at))
      positions[order_at] <- seq_along(order_at)
      return(list(codes = positions[ids], labels = as.character(values[order_at])))
    }
    if (!is.object(v) && (is.integer(v) || is.double(v)) &&
        (n < 1024L || isTRUE(v[[1L]] < v[[n]])) && isFALSE(is.unsorted(v, strictly = TRUE))) {
      return(list(codes = seq_along(v), labels = as.character(v)))
    }
    descending <- !is.object(v) && is.numeric(v) && n >= 1024L &&
      isTRUE(v[[1L]] > v[[n]]) &&
      isFALSE(is.unsorted(-v[seq.int(1L, n, length.out = 32L)]))
    ordered <- if (descending) -v else v
    if (descending && (is.integer(v) || is.double(v)) &&
        isFALSE(is.unsorted(ordered, strictly = TRUE))) {
      return(list(codes = seq.int(n, 1L), labels = as.character(rev(v))))
    }
    if (!is.object(v) && is.numeric(v) && n >= 1024L &&
        isFALSE(is.unsorted(ordered)) && "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
      sizes <- getExportedValue("vctrs", "vec_run_sizes")(v)
      values <- v[cumsum(sizes)]
      if (descending) values <- rev(values)
      positions <- if (descending) seq.int(length(sizes), 1L) else seq_along(sizes)
      return(list(codes = rep.int(positions, sizes), labels = as.character(values)))
    }
    if (n >= 1024L && (identical(class(v), "Date") ||
                       identical(class(v), c("POSIXct", "POSIXt")))) {
      time <- unclass(v)
      decreasing <- isTRUE(time[[1L]] > time[[n]]) &&
        isFALSE(is.unsorted(-time[seq.int(1L, n, length.out = 32L)]))
      ordered_time <- if (decreasing) -time else time
      if (isTRUE(ordered_time[[1L]] < ordered_time[[n]]) &&
          isFALSE(is.unsorted(ordered_time, strictly = TRUE))) {
        ids <- if (decreasing) seq.int(n, 1L) else seq_len(n)
        return(list(codes = ids, labels = as.character(if (decreasing) rev(v) else v)))
      }
      if (isFALSE(is.unsorted(ordered_time)) &&
          "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
        sizes <- getExportedValue("vctrs", "vec_run_sizes")(time)
        keys <- if (length(sizes) == n) v else v[cumsum(sizes)]
        positions <- if (decreasing) seq.int(length(sizes), 1L) else seq_along(sizes)
        if (decreasing) keys <- rev(keys)
        codes <- if (length(sizes) == n) positions else rep.int(positions, sizes)
        return(list(codes = codes, labels = as.character(keys)))
      }
    }
    # Keep value identity separate from potentially rounded display labels.
    # A short dictionary is sufficient only if every row matches a sampled key.
    if (early_filter && is.double(v) && !is.object(v) && n >= 1024L) {
      keys <- unique(v[c(seq_len(128L), n %/% 2L, n)])
      if (length(keys) <= 64L) {
        keys <- keys[order(keys)]
        ids <- vctrs::vec_match(v, keys)
        if (!anyNA(ids)) return(list(codes = ids, labels = as.character(keys)))
      }
    }
    values <- vctrs::vec_unique(v)
    # Base ordering interprets integer64 storage as doubles, including NaN.
    ord <- if (inherits(v, "integer64")) bit64::order(values) else order(values)
    if (is.object(values) || is.unsorted(ord)) values <- values[ord]
    list(codes = vctrs::vec_match(v, values), labels = as.character(values))
  }
  if (!early_filter) {
    inputs <- unname(lapply(args, encode_input))
    incomplete <- vapply(args, function(x) {
      if (!is.object(x)) return(anyNA(x))
      if (identical(class(x), "factor") || identical(class(x), c("ordered", "factor"))) {
        return(anyNA(unclass(x)))
      }
      .native_time_na(x) %||% TRUE
    }, logical(1L))
    missing_rows <- if (sum(incomplete) == 1L) {
      is.na(args[[which(incomplete)]])
    } else if (any(incomplete)) missing_union(if (all(incomplete)) args else args[incomplete])
  }

  complete_rows <- NULL
  if (length(missing_rows) && (early_filter || isTRUE(missing_rows[[n]]) || any(missing_rows))) {
    complete_rows <- which(!missing_rows)
    if (!length(complete_rows)) {
      return(structure(rep.int(NA_integer_, n), levels = character(), class = "factor"))
    }
  }

  if (early_filter) {
    shared_inputs <- length(args) > 1L && (n_args == 2L || n >= 1024L) &&
      if (n_args == 2L) rlang::is_reference(args[[1L]], args[[2L]]) else
        all(vapply(args[-1L], rlang::is_reference, logical(1L), y = args[[1L]]))
    if (shared_inputs) {
      value <- if (is.null(complete_rows)) args[[1L]] else args[[1L]][complete_rows]
      inputs <- rep(list(encode_input(value)), length(args))
    } else {
      previous <- encoded <- first_encoded <- NULL
      inputs <- unname(lapply(args, function(value) {
        if (n >= 1024L && rlang::is_reference(value, previous)) return(encoded)
        if (!is.null(first_encoded) && rlang::is_reference(value, args[[1L]])) return(first_encoded)
        subset <- if (is.null(complete_rows)) value else value[complete_rows]
        result <- encode_input(subset)
        if (n >= 1024L) {
          if (is.null(previous) && n_args > 2L) first_encoded <<- result
          previous <<- value
          encoded <<- result
        }
        result
      }))
    }
  }
  # Group integer codes before building labels; repeated rows need no strings.
  codes <- lapply(inputs, `[[`, "codes")
  if (!early_filter && !is.null(complete_rows)) {
    codes <- lapply(codes, function(v) v[complete_rows])
  }
  group_n <- if (is.null(complete_rows)) n else length(complete_rows)
  packed_wide <- NULL
  if (early_filter && shared_inputs && group_n >= 1024L && length(inputs[[1L]]$labels) > 64L) {
    packed_wide <- codes[[1L]]
  } else if (early_filter && length(codes) >= 2L && length(codes) <= 12L && group_n >= 128L) {
    sizes <- vapply(inputs, function(field) length(field$labels), integer(1L))
    shared <- shared_inputs && sizes[[1L]] > 1L
    space <- if (shared) sizes[[1L]] else prod(sizes)
    if (space > 0 && space <= 4096L) {
      # Lexicographic tuple codes keep small dictionaries bounded, instead
      # of hashing each row as a data frame.
      varying <- if (space == 1L) integer() else if (shared) 1L else
        if (min(sizes) > 1L) seq_along(sizes) else which(sizes > 1L)
      packed <- codes[[if (length(varying)) varying[[1L]] else 1L]]
      if (length(varying) > 1L) {
        for (j in varying[-1L]) packed <- (packed - 1L) * sizes[j] + codes[[j]]
      }
      counts <- if (space == 1L) group_n else tabulate(packed, nbins = space)
      present <- counts > 0L
      key <- if (space == 1L) 0L else if (all(present)) seq.int(0L, length(present) - 1L) else
        which(present) - 1L
      constant <- length(key) == 1L && counts[[key + 1L]] == group_n
      prefix <- length(key) > 0L && key[[length(key)]] == length(key) - 1L
      full_grid <- length(varying) > 1L && length(key) == space
      stride <- 1L
      fields <- vector("list", length(codes))
      if (shared) {
        labels <- inputs[[1L]]$labels
        if (length(key) != space) labels <- labels[key + 1L]
        fields <- rep(list(labels), n_args)
      } else for (j in seq.int(length(codes), 1L)) {
        if (sizes[[j]] == 1L) {
          fields[[j]] <- inputs[[j]]$labels
        } else if (full_grid) {
          fields[[j]] <- rep(inputs[[j]]$labels, each = stride, length.out = space)
          stride <- stride * sizes[[j]]
        } else {
          leading <- j == varying[[1L]]
          if (length(varying) == 1L && length(key) == sizes[[j]]) {
            fields[[j]] <- inputs[[j]]$labels
          } else {
            index <- if (leading) key else key %% sizes[[j]]
            fields[[j]] <- inputs[[j]]$labels[index + 1L]
          }
          if (!leading) key <- key %/% sizes[[j]]
        }
      }
      lvls <- if (n_args == 2L) paste(fields[[1L]], fields[[2L]], sep = sep) else
        do.call(paste, c(fields, list(sep = sep)))
      if (length(lvls) > 1L && anyDuplicated(lvls)) {
        cli::cli_abort(c(
          "Distinct combinations produce the same label.",
          "i" = "Choose a different {.arg sep} or relabel the inputs."
        ))
      }
      result <- if (prefix) {
        if (is.null(names(packed))) packed else unname(packed)
      } else if (constant) rep.int(1L, group_n) else
        cumsum(present)[packed]
      if (!is.null(complete_rows)) {
        full <- rep.int(NA_integer_, n)
        full[complete_rows] <- result
        result <- full
      }
      return(structure(result, levels = lvls, class = "factor"))
    }
    varying <- if (space > 4096L && space <= .Machine$integer.max) which(sizes > 1L)
    if (length(varying) && length(varying) <= 4L) {
      packed_wide <- codes[[varying[[1L]]]]
      if (length(varying) > 1L) {
        for (j in varying[-1L]) {
          packed_wide <- (packed_wide - 1L) * sizes[j] + codes[[j]]
        }
      }
    }
  }
  ascending <- !is.null(packed_wide) && isTRUE(packed_wide[[1L]] < packed_wide[[group_n]]) &&
    isFALSE(is.unsorted(packed_wide, strictly = TRUE))
  reversed <- !ascending && !is.null(packed_wide) && isTRUE(packed_wide[[1L]] > packed_wide[[group_n]]) &&
    isFALSE(is.unsorted(-packed_wide[seq.int(1L, group_n, length.out = 32L)]))
  ordered_codes <- if (reversed) -packed_wide else packed_wide
  descending <- reversed && isTRUE(ordered_codes[[1L]] < ordered_codes[[2L]]) &&
    isFALSE(is.unsorted(ordered_codes, strictly = TRUE))
  ordered_tuples <- ascending || descending
  runs <- if (!ordered_tuples && !is.null(ordered_codes) && group_n >= 1024L &&
              isFALSE(is.unsorted(ordered_codes))) {
    if ("vec_run_sizes" %in% getNamespaceExports("vctrs")) {
      getExportedValue("vctrs", "vec_run_sizes")(packed_wide)
    } else diff(c(0L, which(diff(packed_wide) != 0L), group_n))
  }
  ends <- if (length(runs)) cumsum(runs)
  ids <- if (ordered_tuples) {
    seq_len(group_n)
  } else if (!is.null(ends)) {
    NULL
  } else if (!is.null(packed_wide)) {
    vctrs::vec_group_id(packed_wide)
  } else if (length(codes) == 1L) {
    vctrs::vec_group_id(codes[[1L]])
  } else {
    names(codes) <- paste0("v", seq_along(codes))
    vctrs::vec_group_id(vctrs::new_data_frame(codes, n = group_n))
  }
  keys <- if (ordered_tuples) group_n else if (!is.null(ends)) length(ends) else attr(ids, "n")
  first <- if (!is.null(ends)) {
    ends
  } else if (keys != group_n) {
    if (keys == 1L) 1L else which(!duplicated(ids, nmax = keys))
  }
  ord <- if (descending) seq.int(group_n, 1L) else if (ascending) ids else
    if (reversed && !is.null(ends)) seq.int(keys, 1L) else
    if (!is.null(ends) || keys < 2L) seq_len(keys) else {
    if (is.null(packed_wide)) {
      ordering_codes <- if (is.null(first)) codes else lapply(codes, function(v) v[first])
      if (length(ordering_codes) == 1L) order(ordering_codes[[1L]]) else
        do.call(order, unname(ordering_codes))
    } else {
      distinct <- if (is.null(first)) packed_wide else packed_wide[first]
      if (isFALSE(is.unsorted(distinct))) seq_len(keys) else order(distinct)
    }
  }
  in_order <- !descending && is.null(ends) &&
    (ascending || keys < 2L || isFALSE(is.unsorted(ord)))
  first <- if (is.null(first)) ord else if (in_order || (!is.null(ends) && !reversed)) first else first[ord]
  lvls <- do.call(paste, c(lapply(seq_along(inputs), function(i) {
    labels <- inputs[[i]]$labels
    if (length(labels) == 1L && length(first) && early_filter) return(labels)
    field <- if (in_order && keys == group_n) codes[[i]] else codes[[i]][first]
    labels[field]
  }), list(sep = sep)))
  if (length(lvls) > 1L && anyDuplicated(lvls)) {
    cli::cli_abort(c(
      "Distinct combinations produce the same label.",
      "i" = "Choose a different {.arg sep} or relabel the inputs."
    ))
  }

  if (ordered_tuples) {
    result <- ord
  } else if (length(runs)) {
    result <- rep.int(ord, runs)
  } else if (length(ord) > 1L && !in_order) {
    positions <- integer(length(ord))
    positions[ord] <- seq_along(ord)
    result <- positions[ids]
  } else {
    result <- as.integer(ids)
  }
  if (!is.null(complete_rows)) {
    full <- rep.int(NA_integer_, n)
    full[complete_rows] <- result
    result <- full
  }
  structure(result, levels = lvls, class = "factor")
}
