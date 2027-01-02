# =============================================================================
# na.R -- Data quality analysis for missing and special values
# =============================================================================

#' Comprehensive Data Quality Analysis
#'
#' Analyze missing values and special values (e.g. "unknown", "blank", "n/a")
#' for each variable. Returns a styled \code{gt} table with conditional
#' formatting based on severity.
#'
#' @param data A data.frame with unique, non-empty column names. Selected
#'   columns must be one-dimensional. Grouped inputs are inspected across all
#'   rows.
#' @param ... Variable selection using \code{dplyr::select} syntax. Omit to
#'   inspect all columns. Renaming changes only the displayed variable names.
#' @param pattern \code{NULL} or a single non-missing character string used
#'   as a regex pattern for matching variable names. Takes precedence over
#'   \code{...}, with a warning when both are supplied; an invalid regular
#'   expression is an error. An empty string matches all columns. An
#'   unmatched pattern or selection inspects no columns and returns
#'   \code{NULL} with an informational message.
#' @param special \code{NULL} (default) for the built-in special-value markers,
#'   or a character vector of regular expressions that replaces them. Patterns
#'   are matched independently and case-insensitively, with a Unicode-aware
#'   \code{\\b}, anywhere in each whitespace-normalized value; anchor them with
#'   \code{^...$} or \code{\\b} as needed. A value matching multiple patterns
#'   counts once. \code{character(0)} counts no special values, and empty strings
#'   count only when a pattern matches them.
#' @param show_all A single non-missing logical. If \code{FALSE} (default),
#'   only variables with issues are shown.
#'
#' @return A \code{gt} table, returned visibly so that it prints in the console,
#'   renders in R Markdown, Quarto and pkgdown, and can be saved with
#'   \code{gt::gtsave()}. \code{NULL}, invisibly, when no table is produced:
#'   no selected columns, no rows, or no issues with \code{show_all = FALSE}.
#'
#' @details Inputs with zero rows or zero columns return \code{NULL} invisibly
#'   with an informational message and no table.
#'   Special-value counts apply to character and factor columns. Matching is
#'   case-insensitive and runs after collapsing whitespace, including Unicode
#'   spaces. The built-in markers are the whole words unknown(s), blank(s), n/a,
#'   na, missing, unspecified, not available, not applicable, not stated, not
#'   reported and null, values made only of ?, - or . characters, and empty or
#'   whitespace-only strings. A marker anywhere in a value counts it, so a
#'   category such as "Unknown primary site" counts as special; supply
#'   \code{special} to change the markers. Each value is counted once. Values
#'   recognized by \code{is.na()}, including SPSS user-missing codes, count only
#'   as missing values.
#'   Inspection loads methods for serialized haven-labelled and integer64
#'   columns before counting missing values. Integer64 columns require the
#'   optional \pkg{bit64} package.
#'   Dataset-size calculations use double precision, and counts are formatted
#'   as whole numbers without a 32-bit integer limit.
#'   Severity colors use unrounded percentages. Missing-value shading is
#'   yellow above 0\%, orange above 20\% and red above 50\%, and also tints
#'   the variable and type cells. Special-value shading deepens from light
#'   to dark blue above 0\%, 10\% and 30\%. A source note under the table
#'   repeats these thresholds. Percentages are rounded only
#'   for display, to one decimal place in cells and two in the summary.
#'   Positive percentages below these display resolutions appear as
#'   \code{<0.1\%} in cells and \code{<0.01\%} in the summary; zeros retain
#'   their usual numeric format.
#'   The subtitle counts variables containing issues; the summary counts
#'   individual missing and special values across the selected columns.
#'   Both summary percentages use every selected cell as the denominator,
#'   including columns that cannot hold special values.
#'
#' @examples
#' \donttest{
#' # Analyze all variables
#' check_na(airquality)
#'
#' # Select specific columns
#' check_na(airquality, Ozone, Solar.R)
#'
#' # Show all variables including those without issues
#' check_na(airquality, show_all = TRUE)
#' }
#'
#' @export
#' @family inspect
check_na <- function(data, ..., pattern = NULL, special = NULL,
                     show_all = FALSE) {

  if (!is.data.frame(data)) {
    cli::cli_abort("{.arg data} must be a data.frame, not {.cls {class(data)}}.")
  }
  if (!is.logical(show_all) || !is.null(dim(show_all)) || length(show_all) != 1L || is.na(show_all)) {
    cli::cli_abort("{.arg show_all} must be a single non-missing logical.")
  }
  if (!is.null(pattern) &&
      (!is.character(pattern) || !is.null(dim(pattern)) || length(pattern) != 1L || is.na(pattern))) {
    cli::cli_abort("{.arg pattern} must be NULL or a single non-missing character string.")
  }
  if (!is.null(special) && (!is.character(special) || !is.null(dim(special)) || anyNA(special))) {
    cli::cli_abort("{.arg special} must be NULL or a character vector without missing values.")
  }
  if (length(special) > 1L && anyDuplicated(special)) special <- unique(special)
  invalid <- if (length(special)) special[vapply(special, function(p) inherits(tryCatch(
    suppressWarnings(grepl(p, "", perl = TRUE)), error = function(e) e), "error"),
    logical(1))]
  if (length(invalid) > 0L) {
    cli::cli_abort(c("{.arg special} must hold valid regular expressions.",
                     "x" = "Invalid patterns: {.val {invalid}}."))
  }
  if (anyNA(names(data)) || !all(nzchar(names(data))) ||
      anyDuplicated(names(data)) > 0L) {
    cli::cli_abort("{.arg data} must have unique, non-empty column names.")
  }

  # Variable selection
  if (!is.null(pattern)) {
    if (...length() > 0L) {
      cli::cli_warn("{.arg pattern} takes precedence; the selection in {.arg ...} is ignored.")
    }
    matched <- tryCatch(suppressWarnings(grep(pattern, names(data))),
                        error = function(e) e)
    if (inherits(matched, "error")) {
      cli::cli_abort(c("{.arg pattern} must be a valid regular expression.",
                       "x" = "{conditionMessage(matched)}"))
    }
    native_frame <- identical(class(data), "data.frame") ||
      identical(class(data), c("tbl_df", "tbl", "data.frame")) ||
      identical(class(data), c("data.table", "data.frame"))
    if (!native_frame || length(matched) != ncol(data)) {
      # Use positional selection for data.table without evaluating j in the data.
      data <- if (inherits(data, "data.table")) {
        data[, matched, with = FALSE, drop = FALSE]
      } else {
        data[, matched, drop = FALSE]
      }
    }
  } else if (...length() > 0L) {
    data <- dplyr::select(dplyr::ungroup(data), ...)
  }
  if (ncol(data) == 0L) {
    pr_note("No variables selected for data quality analysis.")
    return(invisible(NULL))
  }
  unsupported <- vapply(data, function(x) !is.null(dim(x)), logical(1))
  if (any(unsupported)) {
    cli::cli_abort(c(
      "Selected columns must be one-dimensional.",
      "x" = "Unsupported columns: {.val {names(data)[unsupported]}}."
    ))
  }

  n_total <- nrow(data)
  if (n_total == 0L) {
    pr_note("No observations available for data quality analysis.")
    return(invisible(NULL))
  }

  ordinary_factor <- function(x) {
    is.factor(x) &&
      (identical(class(x), "factor") || identical(class(x), c("ordered", "factor")))
  }
  cacheable_column <- function(x) {
    (length(x) >= 1024L || (!skip_special && (is.character(x) || is.factor(x)))) &&
      ((!is.object(x) && is.atomic(x)) || ordinary_factor(x) ||
      identical(class(x), "Date") || identical(class(x), c("POSIXct", "POSIXt")) ||
      identical(class(x), "difftime") || identical(class(x), c("hms", "difftime")))
  }
  skip_special <- !is.null(special) && !length(special)
  if (skip_special) {
    previous <- NULL
    previous_count <- 0L
    missing_count <- vapply(data, function(x) {
      if (!is.null(previous) && rlang::is_reference(x, previous)) return(previous_count)
      cacheable <- cacheable_column(x)
      count <- .count_missing_values(x)
      if (cacheable) {
        previous <<- x
        previous_count <<- count
      }
      count
    }, numeric(1L), USE.NAMES = FALSE)
    special_count <- 0
  } else {
    previous_levels <- previous_hits <- NULL
    cache_dictionary <- ncol(data) >= 8L
    count_column <- function(x) {
      if (!ordinary_factor(x)) {
        missing <- .count_missing_values(x)
        markers <- if ((!is.factor(x) && !is.character(x)) ||
                       (!is.object(x) && missing == length(x))) 0 else
          .count_special_values(x, special)
        return(c(missing, markers))
      }
      lvls <- levels(x)
      if (!length(lvls)) return(c(length(x), 0))
      check_dictionary <- length(x) >= 4096L && length(lvls) <= 64L &&
        all(validEnc(lvls)) && !any(Encoding(lvls) == "bytes")
      tally <- if (!check_dictionary) .factor_tally(x)
      markers <- if (check_dictionary || (cache_dictionary && length(tally$codes) == length(lvls))) {
        if (!identical(previous_levels, lvls)) {
          previous_levels <<- lvls
          previous_hits <<- .is_special_value(lvls, special)
        }
        if (check_dictionary && !any(previous_hits)) return(c(.count_missing_values(x), 0))
        if (check_dictionary && all(previous_hits)) {
          missing <- .count_missing_values(x)
          return(c(missing, length(x) - missing))
        }
        if (is.null(tally)) tally <- .factor_tally(x)
        hit <- if (length(tally$codes) == length(lvls)) previous_hits else previous_hits[tally$codes]
        if (all(hit)) {
          total <- sum(tally$counts)
          return(c(length(x) - total, total))
        }
        if (any(hit)) sum(tally$counts[hit]) else 0
      } else .count_special_values(x, special, tally = tally)
      c(length(x) - sum(tally$counts), markers)
    }
    previous <- previous_counts <- NULL
    counts <- vapply(data, function(x) {
      if (!is.null(previous) && rlang::is_reference(x, previous)) return(previous_counts)
      cacheable <- cacheable_column(x)
      result <- count_column(x)
      if (cacheable) {
        previous <<- x
        previous_counts <<- result
      }
      result
    }, numeric(2L), USE.NAMES = FALSE)
    missing_count <- counts[1L, ]
    special_count <- counts[2L, ]
  }
  same_special <- skip_special || (special_count[[1L]] == special_count[[length(special_count)]] &&
                                     min(special_count) == special_count[[1L]] &&
                                     max(special_count) == special_count[[1L]])
  rows <- if (show_all) {
    same <- same_special && missing_count[[1L]] == missing_count[[length(missing_count)]] &&
      min(missing_count) == missing_count[[1L]] && max(missing_count) == missing_count[[1L]]
    descending <- !same &&
      missing_count[[1L]] >= missing_count[[length(missing_count)]] &&
      isFALSE(is.unsorted(-missing_count, strictly = !same_special))
    if (same || descending) seq_along(missing_count) else if (same_special)
      order(missing_count, decreasing = TRUE) else
      order(missing_count, special_count, decreasing = TRUE)
  } else {
    selected <- if (!same_special) which(missing_count + special_count > 0) else
      if (special_count[[1L]] > 0) seq_along(missing_count) else which(missing_count > 0)
    if (length(selected) < 2L) selected else {
      counts <- if (length(selected) == length(missing_count)) missing_count else missing_count[selected]
      shown_special <- if (!same_special) {
        if (length(selected) == length(special_count)) special_count else special_count[selected]
      }
      tied_special <- same_special || (length(selected) >= 32L &&
        length(selected) < length(special_count) && min(shown_special) == max(shown_special))
      if (tied_special && counts[[1L]] == counts[[length(counts)]] &&
          min(counts) == counts[[1L]] && max(counts) == counts[[1L]]) {
        selected
      } else if (counts[[1L]] >= counts[[length(counts)]] &&
          isFALSE(is.unsorted(-counts, strictly = !tied_special))) {
        selected
      } else {
        ranked <- if (tied_special) order(counts, decreasing = TRUE) else
          order(counts, shown_special, decreasing = TRUE)
        if (length(selected) == length(missing_count)) ranked else selected[ranked]
      }
    }
  }
  if (!length(rows)) {
    pr_head("check_na", "no missing or special values found", bg = "green")
    return(invisible(NULL))
  }
  in_order <- identical(rows, seq_along(missing_count))
  if (!in_order) {
    missing_count <- missing_count[rows]
    if (!skip_special) special_count <- special_count[rows]
  }
  res_na <- data.frame(
    variable = if (in_order) names(data) else names(data)[rows],
    missing_count = missing_count,
    missing_percentage = if (missing_count[[1L]] == 0) missing_count else
      (missing_count / n_total) * 100,
    special_count = special_count,
    special_percentage = if (same_special && special_count[[1L]] == 0) special_count else
      (special_count / n_total) * 100,
    data_type = vapply(rows, function(i) class(data[[i]])[1L], character(1)),
    stringsAsFactors = FALSE,
    row.names = NULL
  )

  format_pct <- function(x, digits) {
    fmt <- paste0("%.", digits, "f%%")
    cutoff <- 10^(-digits)
    upper <- if (length(x) == 1L) x else max(x)
    lower <- if (length(x) == 1L) upper else min(x)
    if (length(x) > 1L && upper == lower) {
      text <- if (upper > 0 && upper < cutoff) paste0("<", sprintf(fmt, cutoff)) else
        sprintf(fmt, upper)
      return(rep.int(text, length(x)))
    }
    text <- sprintf(fmt, x)
    if (upper > 0 && lower < cutoff)
      text[x > 0 & x < cutoff] <- paste0("<", sprintf(fmt, cutoff))
    text
  }
  total_missing_vars <- if (missing_count[[1L]] == 0) {
    0L
  } else if (missing_count[[length(missing_count)]] > 0) {
    length(missing_count)
  } else sum(res_na$missing_count > 0)
  total_special_vars <- if (same_special) {
    if (special_count[[1L]] > 0) length(special_count) else 0L
  } else sum(res_na$special_count > 0)
  count_label <- function(count, pct, nonzero) {
    if (!nonzero) return(sprintf("%.0f (%s)", 0, format_pct(0, 1L)))
    if (length(count) >= 32L && count[[1L]] == count[[length(count)]] &&
        min(count) == max(count)) {
      count <- count[[1L]]
      pct <- pct[[1L]]
    }
    sprintf("%.0f (%s)", count, format_pct(pct, 1L))
  }

  display <- data.frame(
    variable = res_na$variable,
    missing_combined = count_label(missing_count, res_na$missing_percentage, total_missing_vars),
    special_combined = count_label(special_count, res_na$special_percentage, total_special_vars),
    data_type = res_na$data_type,
    stringsAsFactors = FALSE
  )
  gt_table <- gt::gt(display) %>%
    gt::tab_header(
      title = gt::md("**Missing & Special Value Analysis**"),
      subtitle = gt::md(sprintf(
        paste0("Dataset: *%.0f* observations, *%.0f* variables, ",
               "*%.0f* variables with missing values, ",
               "*%.0f* variables with special values"),
        n_total, ncol(data), total_missing_vars, total_special_vars
      ))
    ) %>%
    gt::cols_label(
      variable = gt::md("**Variable**"),
      missing_combined = gt::md("**Missing**"),
      special_combined = gt::md("**Unknown/Blank/N/A**"),
      data_type = gt::md("**Data Type**")
    ) %>%
    gt::tab_style(
      style = gt::cell_text(weight = "bold"),
      locations = gt::cells_column_labels()
    ) %>%
    gt::tab_style(
      style = gt::cell_text(align = "center"),
      locations = gt::cells_body(
        columns = c("missing_combined", "special_combined")
      )
    ) %>%
    gt::tab_options(
      column_labels.background.color = "#E8F4FD",
      table.font.size = gt::px(12),
      heading.background.color = "#F0F8FF"
    )

  shading_rows <- function(percent, limits) {
    if (!length(percent)) return(list())
    bands <- findInterval(percent, c(0, limits), left.open = TRUE)
    rows <- which(bands > 0L)
    if (length(rows) < length(bands)) bands <- bands[rows]
    if (length(rows) == 1L || (length(rows) > 1L && min(bands) == max(bands))) {
      out <- vector("list", 3L)
      out[[4L - bands[[1L]]]] <- rows
      return(out)
    }
    groups <- structure(4L - bands, levels = c("high", "medium", "low"), class = "factor")
    split(rows, groups)
  }

  fill_cells <- function(table, rows, columns, color) {
    gt::tab_style(table,
      style = gt::cell_fill(color = color),
      locations = gt::cells_body(columns = dplyr::all_of(columns), rows = rows)
    )
  }
  missing_rows <- if (total_missing_vars) shading_rows(res_na$missing_percentage, c(20, 50)) else list()
  missing_fills <- c("#ffebee", "#fff3e0", "#fef9e7")
  count_fills <- c("#ffcdd2", "#ffcc80", "#fff176")
  for (i in if (total_missing_vars) which(lengths(missing_rows) > 0L)) {
    rows <- missing_rows[[i]]
    gt_table <- fill_cells(gt_table, rows, c("variable", "data_type"), missing_fills[i])
    gt_table <- fill_cells(gt_table, rows, "missing_combined", count_fills[i])
  }
  special_rows <- if (total_special_vars) shading_rows(res_na$special_percentage, c(10, 30)) else list()
  special_fills <- c("#90caf9", "#bbdefb", "#e3f2fd")
  for (i in if (total_special_vars) which(lengths(special_rows) > 0L)) {
    gt_table <- fill_cells(gt_table, special_rows[[i]], "special_combined", special_fills[i])
  }

  total_missing <- if (total_missing_vars) sum(res_na$missing_count) else 0
  total_special <- if (total_special_vars) sum(res_na$special_count) else 0
  n_points <- as.double(n_total) * ncol(data)
  overall_missing_pct <- (total_missing / n_points) * 100
  overall_special_pct <- (total_special / n_points) * 100

  gt_table <- gt_table %>%
    gt::tab_source_note(
      source_note = gt::md(sprintf(
        "**Summary:** %.0f missing values (%s), %.0f special values (%s) out of %.0f total data points",
        total_missing, format_pct(overall_missing_pct, 2L),
        total_special, format_pct(overall_special_pct, 2L),
        n_points
      ))
    ) %>%
    gt::tab_source_note(
      source_note = gt::md(paste0(
        "**Shading:** missing values >0-20% yellow, >20-50% orange, >50% red; ",
        "special values >0-10%, >10-30%, >30% light to dark blue"
      ))
    )

  pr_head("check_na", if (show_all) {
    sprintf("showing all %.0f variables", nrow(res_na))
  } else {
    sprintf("%.0f variables with data quality issues", nrow(res_na))
  })

  gt_table
}


# Register supported serialized-vector methods before generic NA checks.
# Native numeric time vectors share missingness with their storage.
.native_time_na <- function(x, count = FALSE, mask = FALSE) {
  cls <- class(x)
  if (identical(cls, "Date") || identical(cls, "difftime") ||
      identical(cls, c("POSIXct", "POSIXt")) || identical(cls, c("hms", "difftime"))) {
    raw <- unclass(x)
    if (mask) return(is.na(raw))
    return(if (count) .count_missing_values(raw) else anyNA(raw))
  }
  NULL
}

# Shared by check_na() and lv(), including their special-value counts.
.count_missing_values <- function(x) {
  if (!is.object(x) && !isS4(x)) {
    if (is.expression(x)) x <- as.list(x)
    n <- length(x)
    if (n >= 1024L && is.character(x) &&
        (anyNA(x[[n]]) || anyNA(x[[n %/% 2L]]))) return(sum(is.na(x)))
    check_ends <- n >= 1024L && (is.logical(x) || is.numeric(x)) && is.null(dim(x))
    probe <- if (check_ends) {
      if (is.null(names(x))) x[c(1L, n %/% 2L, n)] else c(x[[1L]], x[[n %/% 2L]], x[[n]])
    }
    sampled_missing <- check_ends && anyNA(probe)
    if (!sampled_missing && !anyNA(x)) return(0L)
    if (sampled_missing && all(is.na(probe)) &&
        min(Inf, x, na.rm = TRUE) == Inf &&
        (is.integer(x) || is.logical(x) || max(-Inf, x, na.rm = TRUE) == -Inf)) return(n)
    return(sum(is.na(x)))
  }
  if (inherits(x, "haven_labelled")) loadNamespace("labelled")
  if (inherits(x, "integer64") && !requireNamespace("bit64", quietly = TRUE)) {
    cli::cli_abort("Inspecting integer64 columns requires the {.pkg bit64} package.")
  }
  if (is.expression(x)) x <- as.list(x)
  ordinary_factor <- identical(class(x), "factor") || identical(class(x), c("ordered", "factor"))
  if (ordinary_factor) {
    if (!nlevels(x)) return(length(x))
    return(.count_missing_values(unclass(x)))
  }
  time_count <- .native_time_na(x, count = TRUE)
  if (!is.null(time_count)) return(time_count)
  sum(is.na(x))
}

# Count the values of a factor / character vector that mark a missing or
# unknown entry ("Unknown", "N/A", "Blanks", an empty string, ...); used by
# check_na() and lv(). A built-in marker must match a whole word, so
# "Regional" or "Canada" do not count through "na", and a value holding
# several markers counts once. Patterns are matched on the distinct values
# only and weighted by their counts after normalizing whitespace;
# whitespace-only values are blank. `special`, a character vector of regular
# expressions, replaces the built-in markers. Values recognized by is.na() are
# missing, not special.
.count_special_values <- function(x, special = NULL, tally = NULL, distinct = NULL) {
  if (!is.factor(x) && !is.character(x)) return(0L)
  if (!is.null(special) && length(special) == 0L) return(0)
  if (is.factor(x)) {
    tally <- tally %||% .factor_tally(x)
    if (!length(tally$codes)) return(0)
    u <- levels(x)
    if (length(tally$codes) != length(u)) u <- u[tally$codes]
    n <- tally$counts
  } else {
    # unique() may discard a character subclass before its is.na() is called.
    if (is.object(x)) {
      missing <- is.na(x)
      if (any(missing)) {
        x <- x[!missing]
        distinct <- NULL
      }
    }
    u <- distinct
    if (is.null(u)) {
      n <- length(x)
      first <- if (n >= 1024L && !is.object(x)) x[[1L]]
      if (length(first) && is.na(first) && is.na(x[[n]]) && is.na(x[[n %/% 2L]]) &&
          all(is.na(x))) return(0)
      if (length(first) && !is.na(first) && Encoding(first) != "bytes" &&
          identical(first, x[[n]]) && identical(first, x[[n %/% 2L]]) &&
          isTRUE(all(x == first))) {
        return(if (.is_special_value(first, special)) n + 0 else 0)
      }
      if (n >= 1024L && !is.object(x) && is.null(dim(x))) {
        at <- seq.int(1L, n - 1L, length.out = 32L)
        if (sum(x[at] == x[at + 1L], na.rm = TRUE) >= 24L &&
            "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
          sizes <- getExportedValue("vctrs", "vec_run_sizes")(x)
          if (length(sizes) < n / 4L) {
            keys <- x[cumsum(sizes)]
            hit <- .is_special_value(keys, special)
            if (length(hit) == 2L) return(sum(sizes * hit) + 0)
            if (!any(hit)) return(0)
            if (all(hit)) return(n + 0)
            return(sum(sizes[hit]) + 0)
          }
        }
      }
      u <- if (n <= 1L && !is.object(x) && is.null(dim(x))) x else unique(x)
    }
    hit <- .is_special_value(u, special)
    n_markers <- sum(hit)
    if (!n_markers) return(0)
    if (n_markers == length(u)) return(length(x) + 0)
    if (!is.object(x) && length(x) == length(u)) return(n_markers + 0)
    if (n_markers == length(u) - 1L && !is.object(x) && is.null(dim(x)) &&
        is.na(u[!hit])) return(length(x) - .count_missing_values(x) + 0)
    if (n_markers > 1L && n_markers == length(u) - 1L && !is.object(x) &&
        is.null(dim(x)) && !anyNA(u)) return(sum(x != u[!hit], na.rm = TRUE) + 0)
    markers <- u[hit]
    if (!is.object(x) && n_markers == 1L) return(sum(x == markers, na.rm = TRUE) + 0)
    return(sum(x %in% markers) + 0)
  }
  hit <- .is_special_value(u, special)
  if (!any(hit)) return(0)
  # Factor subclasses can declare missingness beyond absent integer codes.
  if (!identical(class(x), "factor") && !identical(class(x), c("ordered", "factor"))) {
    missing <- is.na(x)
    if (any(missing)) return(sum(tally$row_codes[!missing] %in% tally$codes[hit]) + 0)
  }
  if (length(hit) == 1L) return(n[[1L]] + 0)
  if (length(hit) == 2L && hit[[1L]] != hit[[2L]]) return(n[[if (hit[[1L]]) 1L else 2L]] + 0)
  sum(if (all(hit)) n else n[hit]) + 0
}

# Count observed factor codes in level order, including a coded NA level.
.factor_tally <- function(x) {
  k <- nlevels(x)
  row_codes <- as.integer(x)
  if (!k || !length(row_codes)) return(list(codes = integer(), counts = integer(), row_codes = row_codes))
  if (k == 1L) {
    n <- length(row_codes)
    count <- if (n == 1L) as.integer(!is.na(row_codes[[1L]])) else if (is.na(row_codes[[1L]]) || is.na(row_codes[[n]]) || (n >= 1024L && is.na(row_codes[[n %/% 2L]])) ||
                 anyNA(row_codes)) {
      tabulate(row_codes, nbins = 1L)
    } else length(row_codes)
    return(list(codes = if (count) 1L else integer(),
                counts = if (count) count else integer(), row_codes = row_codes))
  }
  if (k > length(x)) {
    if (length(row_codes) && length(row_codes) < 1024L && is.na(row_codes[[1L]]) &&
        is.na(row_codes[[length(row_codes)]]) && max(0L, row_codes, na.rm = TRUE) == 0L) {
      return(list(codes = integer(), counts = integer(), row_codes = row_codes))
    }
    n <- length(row_codes)
    if (n == 1L || (isTRUE(row_codes[[1L]] < row_codes[[n]]) &&
                    isFALSE(is.unsorted(row_codes, strictly = TRUE)))) {
      return(list(codes = row_codes, counts = rep.int(1L, n), row_codes = row_codes))
    }
    if (n == 2L && (is.na(row_codes[[1L]]) || is.na(row_codes[[2L]]))) {
      code <- if (is.na(row_codes[[1L]])) row_codes[[2L]] else row_codes[[1L]]
      return(list(codes = code, counts = 1L, row_codes = row_codes))
    }
    if (n == 2L && isTRUE(row_codes[[1L]] > row_codes[[2L]])) {
      return(list(codes = row_codes[2:1], counts = c(1L, 1L), row_codes = row_codes))
    }
    decreasing <- n >= 64L && isTRUE(row_codes[[1L]] > row_codes[[n]]) &&
      isFALSE(is.unsorted(-row_codes[seq.int(1L, n, length.out = 32L)]))
    ordered_codes <- if (decreasing) -row_codes else row_codes
    if (decreasing && isFALSE(is.unsorted(ordered_codes, strictly = TRUE))) {
      codes <- if (row_codes[[1L]] - row_codes[[n]] + 1L == n) {
        seq.int(row_codes[[n]], row_codes[[1L]])
      } else rev(row_codes)
      return(list(codes = codes, counts = rep.int(1L, n), row_codes = row_codes))
    }
    if (n < 1024L) {
      first <- row_codes[[1L]]
      if (isTRUE(first == row_codes[[n]] && all(row_codes == first))) {
        return(list(codes = first, counts = n, row_codes = row_codes))
      }
      distinct <- unique(row_codes)
      if (length(distinct) == 2L && anyNA(distinct)) {
        code <- if (is.na(distinct[[1L]])) distinct[[2L]] else distinct[[1L]]
        count <- if (code <= max(1L, n %/% 4L)) tabulate(row_codes, nbins = code)[[code]] else
          sum(row_codes == code, na.rm = TRUE)
        return(list(codes = code, counts = count, row_codes = row_codes))
      }
      observed <- if (length(distinct) == 2L) {
        if (distinct[[1L]] < distinct[[2L]]) distinct else distinct[2:1]
      } else if (isFALSE(is.unsorted(distinct))) distinct else sort.int(distinct, na.last = NA)
      counts <- if (length(distinct) == n) {
        rep.int(1L, length(observed))
      } else if (length(distinct) == 2L) {
        low <- observed[[1L]]
        lower <- if (low <= max(1L, n %/% 4L)) tabulate(row_codes, nbins = low)[[low]] else
          sum(row_codes == low)
        c(lower, n - lower)
      } else if (length(observed) && observed[[length(observed)]] <= n / 4L) {
        bins <- tabulate(row_codes, nbins = observed[[length(observed)]])
        if (length(bins) == length(observed)) bins else bins[observed]
      } else tabulate(match(row_codes, observed), nbins = length(observed))
      return(list(codes = observed, counts = counts, row_codes = row_codes))
    }
    last <- if (isTRUE(row_codes[[n]] == k) || isTRUE(row_codes[[1L]] == k)) k else
      max(0L, row_codes, na.rm = TRUE)
    if (!last) return(list(codes = integer(), counts = integer(), row_codes = row_codes))
    first <- if (isTRUE(row_codes[[1L]] == 1L) || isTRUE(row_codes[[n]] == 1L)) 1L else
      min(last, row_codes, na.rm = TRUE)
    span <- last - first + 1L
    if (span == 1L) {
      count <- length(row_codes)
      if (is.na(row_codes[[n]]) || is.na(row_codes[[1L]]) ||
          is.na(row_codes[[n %/% 2L]]) || anyNA(row_codes)) {
        count <- if (first <= min(4096L, n / 4L)) tabulate(row_codes, nbins = first)[[first]] else
          count - sum(is.na(row_codes))
      }
      return(list(codes = first, counts = count, row_codes = row_codes))
    }
    if (span <= 4096L && span <= length(row_codes) / 4L) {
      counts <- if (first == 1L) {
        tabulate(row_codes, nbins = span)
      } else if (last <= 4096L && last <= n / 4L) {
        tabulate(row_codes, nbins = last)[seq.int(first, last)]
      } else tabulate(row_codes - (first - 1L), nbins = span)
      if (span == 2L || min(counts) > 0L) {
        return(list(codes = seq.int(first, last), counts = counts, row_codes = row_codes))
      }
      used <- which(counts > 0L)
      codes <- if (first == 1L) used else first - 1L + used
      return(list(codes = codes, counts = counts[used], row_codes = row_codes))
    }
    if (isTRUE(row_codes[[1L]] != row_codes[[n]]) && isFALSE(is.unsorted(ordered_codes)) &&
        "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
      counts <- getExportedValue("vctrs", "vec_run_sizes")(row_codes)
      observed <- row_codes[cumsum(counts)]
      if (decreasing) {
        observed <- rev(observed)
        counts <- rev(counts)
      }
      return(list(codes = observed, counts = counts, row_codes = row_codes))
    }
    ids <- vctrs::vec_group_id(row_codes)
    n_observed <- attr(ids, "n")
    if (n_observed == 1L) {
      code <- row_codes[1L]
      return(list(codes = if (is.na(code)) integer() else code,
                  counts = if (is.na(code)) integer() else length(row_codes), row_codes = row_codes))
    }
    unique_rows <- n_observed == length(row_codes)
    observed <- if (unique_rows) row_codes else if (n_observed == 2L) {
      second <- if (!identical(row_codes[[1L]], row_codes[[n]])) n else
        if (ids[[2L]] == 2L) 2L else match(2L, ids)
      row_codes[c(1L, second)]
    } else if (ids[[n_observed]] == n_observed) {
      row_codes[seq_len(n_observed)]
    } else unique(row_codes, nmax = n_observed)
    if (isFALSE(is.unsorted(observed))) {
      counts <- if (unique_rows) rep.int(1L, length(observed)) else
        tabulate(ids, nbins = length(observed))
      return(list(codes = observed, counts = counts, row_codes = row_codes))
    }
    order_at <- if (n_observed == 2L) 2:1 else order(observed, na.last = NA)
    counts <- if (unique_rows) rep.int(1L, length(order_at)) else
      tabulate(ids, nbins = length(observed))[order_at]
    return(list(codes = observed[order_at], counts = counts, row_codes = row_codes))
  }
  if (k && k == length(row_codes) && isTRUE(row_codes[1L] == 1L && row_codes[k] == k) &&
      isFALSE(is.unsorted(row_codes, strictly = TRUE))) {
    return(list(codes = row_codes, counts = rep.int(1L, k), row_codes = row_codes))
  }
  n <- length(row_codes)
  if (n >= 1024L && k == n && isTRUE(row_codes[[1L]] == k && row_codes[[n]] == 1L) &&
      isFALSE(is.unsorted(-row_codes[seq.int(1L, n, length.out = 32L)], strictly = TRUE)) &&
      isFALSE(is.unsorted(-row_codes, strictly = TRUE))) {
    return(list(codes = seq_len(k), counts = rep.int(1L, k), row_codes = row_codes))
  }
  if (n >= 1024L) {
    first <- row_codes[[1L]]
    if (is.na(first) && is.na(row_codes[[n]]) && is.na(row_codes[[n %/% 2L]]) &&
        max(0L, row_codes, na.rm = TRUE) == 0L) {
      return(list(codes = integer(), counts = integer(), row_codes = row_codes))
    }
    if (isTRUE(first == row_codes[[n]] && first == row_codes[[n %/% 2L]] &&
               first >= 1L && first <= k &&
               min(row_codes) == first && max(row_codes) == first)) {
      return(list(codes = first, counts = n, row_codes = row_codes))
    }
  }
  if (k >= 8192L && n >= 1024L) {
    probe <- seq.int(1L, n - 1L, length.out = 32L)
    sampled <- row_codes[probe]
    repeated <- sum(sampled == row_codes[probe + 1L], na.rm = TRUE) >= 24L
    decreasing <- repeated && isTRUE(row_codes[[1L]] > row_codes[[n]]) &&
      isFALSE(is.unsorted(-sampled))
    if (repeated && isFALSE(is.unsorted(if (decreasing) -row_codes else row_codes)) &&
        "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
      sizes <- getExportedValue("vctrs", "vec_run_sizes")(row_codes)
      if (decreasing) {
        sizes <- rev(sizes)
        observed <- row_codes[n + 1 - cumsum(sizes)]
      } else observed <- row_codes[cumsum(sizes)]
      return(list(codes = observed, counts = sizes, row_codes = row_codes))
    }
  }
  compact_tally <- function(first, last) {
    counts <- tabulate(row_codes - (first - 1L), nbins = last - first + 1L)
    if (counts[[length(counts)]] > 0L && min(counts) > 0L) {
      return(list(codes = seq.int(first, last), counts = counts, row_codes = row_codes))
    }
    used <- which(counts > 0L)
    list(codes = first - 1L + used, counts = counts[used], row_codes = row_codes)
  }
  first_high <- NULL
  if (k >= 8192L && isTRUE(row_codes[[1L]] >= k / 2L && row_codes[[n]] >= k / 2L)) {
    first_high <- first <- min(k, row_codes, na.rm = TRUE)
    if (first >= k - 4095L) return(compact_tally(first, k))
  }
  if (k >= 8192L && isTRUE(row_codes[[1L]] >= k / 4L && row_codes[[n]] >= k / 4L)) {
    last <- max(0L, row_codes, na.rm = TRUE)
    first <- first_high %||% min(last, row_codes, na.rm = TRUE)
    if (last - first < 4096L && last - first + 1L <= k / 8L) {
      return(compact_tally(first, last))
    }
  }
  if (k > 4096L && (is.na(row_codes[[1L]]) || row_codes[[1L]] < k / 4L ||
                    (isTRUE(row_codes[[n]] < k / 4L) && !isTRUE(row_codes[[1L]] == k)))) {
    if (!isTRUE(row_codes[[n]] == k)) k <- min(k, max(0L, row_codes, na.rm = TRUE))
    if (!k) return(list(codes = integer(), counts = integer(), row_codes = row_codes))
    if (k > 4096L && n >= 1024L && !isTRUE(row_codes[[1L]] < k - 4095L)) {
      probe <- row_codes[seq.int(1L, n, length.out = 32L)]
      lo <- min(k, probe, na.rm = TRUE)
      if (lo >= k - 4095L) {
        first <- min(lo, row_codes, na.rm = TRUE)
        if (first >= k - 4095L) return(compact_tally(first, k))
      }
    }
  }
  counts <- tabulate(row_codes, nbins = k)
  if (counts[[1L]] > 0L && counts[[k]] > 0L && (k <= 2L || min(counts) > 0L)) {
    return(list(codes = seq_len(k), counts = counts, row_codes = row_codes))
  }
  if (k == 2L) {
    code <- if (counts[[1L]]) 1L else if (counts[[2L]]) 2L else integer()
    return(list(codes = code, counts = counts[code], row_codes = row_codes))
  }
  observed <- which(counts > 0L)
  list(codes = observed, counts = counts[observed], row_codes = row_codes)
}

# Pack observed combinations of complete ordinary factor columns.
.factor_cell_counts <- function(data, vars, count_name) {
  n <- nrow(data)
  if (n < 4096L) return(NULL)
  columns <- if (identical(class(data), "data.frame") && identical(vars, names(data))) data else data[vars]
  if (length(columns) > 1L && nlevels(columns[[1L]]) > min(4096L, n / 4L)) return(NULL)
  sizes <- if (length(columns) == 1L) nlevels(columns[[1L]]) else
    vapply(columns, nlevels, integer(1L))
  smallest <- min(Inf, sizes)
  if (!smallest) return(NULL)
  largest <- if (length(sizes) == 1L) smallest else max(0L, sizes)
  if (largest > min(4096L, n / 4L)) return(NULL)
  key <- seq_along(columns)
  varying <- integer()
  slots <- 1
  candidates <- if (smallest > 1L) key else if (largest < 2L) integer() else which(sizes > 1L)
  for (j in candidates) {
    same <- if (!length(varying)) 0L else if (length(varying) > 1L &&
      rlang::is_reference(columns[[varying[[length(varying)]]]], columns[[j]])) {
      length(varying)
    } else if (rlang::is_reference(columns[[varying[[1L]]]], columns[[j]])) {
      1L
    } else if (length(varying) <= 2L) {
      0L
    } else {
      found <- 0L
      for (i in seq.int(2L, length(varying) - 1L)) {
        if (rlang::is_reference(columns[[varying[[i]]]], columns[[j]])) {
          found <- i
          break
        }
      }
      found
    }
    if (same) {
      key[[j]] <- varying[[same]]
    } else {
      slots <- slots * sizes[[j]]
      if (slots > 4096L || slots > n / 4L) return(NULL)
      varying <- if (length(varying)) c(varying, j) else j
    }
  }
  previous <- NULL
  aliases <- if (length(varying) == length(candidates)) integer() else
    which(key != if (smallest > 1L) candidates else seq_along(key))
  for (j in seq_along(columns)) {
    if (key[[j]] != j) next
    x <- columns[[j]]
    if (rlang::is_reference(x, previous)) next
    if (!(identical(class(x), "factor") || identical(class(x), c("ordered", "factor"))) ||
        !all(names(attributes(x)) %in% c("levels", "class")) ||
        anyNA(levels(x)) || anyNA(unclass(x))) return(NULL)
    previous <- x
  }
  if (length(varying)) {
    cells <- columns[[varying[[1L]]]]
    if (length(varying) > 1L) {
      second <- varying[[2L]]
      cells <- (as.integer(cells) - 1L) * sizes[[second]] + as.integer(columns[[second]])
      if (length(varying) > 2L) {
        for (j in varying[-(1:2)]) cells <- (cells - 1L) * sizes[[j]] + as.integer(columns[[j]])
      }
    }
    counts <- tabulate(cells, nbins = slots)
  } else counts <- n
  complete <- !length(varying) || (counts[[1L]] > 0L && counts[[length(counts)]] > 0L &&
                                     min(counts) > 0L)
  kept <- if (complete) seq_along(counts) else which(counts > 0L)
  grid <- complete && length(varying) > 1L
  stride <- 1L
  id <- if (!grid && length(varying) > 1L) kept - 1L else kept
  decoded <- vector("list", length(vars))
  constant <- if (!length(varying)) 1L else if (length(varying) + length(aliases) < length(vars))
    if (length(id) == 1L) 1L else rep.int(1L, length(id))
  for (j in if (length(vars)) seq.int(length(vars), 1L) else integer()) {
    if (key[[j]] != j) next
    size <- sizes[[j]]
    leading <- length(varying) && j == varying[[1L]]
    codes <- if (size == 1L) constant else if (length(varying) == 1L) kept else
      if (grid && stride == 1L) rep_len(seq_len(size), length(kept)) else
        if (grid) rep(seq_len(size), each = stride, length.out = length(kept)) else
        if (leading) id + 1L else id %% size + 1L
    decoded[[j]] <- structure(codes, levels = levels(columns[[j]]), class = class(columns[[j]]))
    if (size > 1L && !leading) {
      if (grid) stride <- stride * size else id <- id %/% size
    }
  }
  for (j in aliases) decoded[[j]] <- decoded[[key[[j]]]]
  stats::setNames(c(decoded, list(if (complete) counts else counts[kept])), c(vars, count_name))
}

# Whether each distinct value is a special marker under the rules of
# .count_special_values(); lv() also highlights its table levels with it.
.is_special_value <- function(u, special = NULL) {
  if (!length(u) || (!is.null(special) && !length(special))) return(logical(length(u)))
  if (length(u) >= 1024L && !is.object(u) && is.na(u[[1L]]) &&
      is.na(u[[length(u)]]) && all(is.na(u))) return(logical(length(u)))
  # Normalize only values holding whitespace and match caselessly, so values
  # such as identifiers are not copied, lowercased or trimmed with TRE.
  changed_space <- "^[\\h\\v]|[\\h\\v]\\z|[\\h\\v]{2}|(?! )[\\h\\v]"
  ws <- grep(changed_space, u, perl = TRUE)
  if (length(ws) == length(u) && is.null(attributes(u))) {
    u <- gsub("^ | $", "", gsub("[\\h\\v]+", " ", u, perl = TRUE), perl = TRUE)
  } else if (length(ws)) {
    u[ws] <- gsub("^ | $", "", gsub("[\\h\\v]+", " ", u[ws], perl = TRUE),
                  perl = TRUE)
  }
  if (is.null(special)) {
    grepl(paste0("(*UCP)\\b(unknowns?|blanks?|n/a|na|missing|unspecified|",
                 "not (available|applicable|stated|reported)|null)\\b|^[?.-]*$"),
          u, ignore.case = TRUE, perl = TRUE)
  } else {
    # Keep capture groups, leading directives and comments local to each pattern.
    if (length(special) == 1L) {
      return(grepl(paste0("(*UCP)", special[[1L]]), u, ignore.case = TRUE, perl = TRUE))
    }
    present <- if ((!is.object(u) && (is.na(u[[1L]]) || is.na(u[[length(u)]]))) || anyNA(u)) {
      which(!is.na(u))
    }
    values <- if (is.null(present)) u else u[present]
    if (!length(values)) return(logical(length(u)))
    hit <- grepl(paste0("(*UCP)", special[[1L]]), values, ignore.case = TRUE, perl = TRUE)
    first_hit <- any(hit)
    if (length(special) == 2L && !first_hit) {
      hit <- grepl(paste0("(*UCP)", special[[2L]]), values, ignore.case = TRUE, perl = TRUE)
    } else if (length(special) == 2L && !all(hit)) {
      unmatched <- !hit
      hit[unmatched] <- grepl(paste0("(*UCP)", special[[2L]]), values[unmatched],
                          ignore.case = TRUE, perl = TRUE)
    } else if (!first_hit || !all(hit)) {
      remaining <- if (first_hit) which(!hit) else seq_along(values)
      # Reuse the unmatched strings until a pattern actually removes rows.
      remaining_values <- if (length(remaining) == length(values)) values else values[remaining]
      n_patterns <- length(special)
      for (i in seq.int(2L, n_patterns)) {
        if (!length(remaining)) break
        matched <- grep(paste0("(*UCP)", special[[i]]), remaining_values,
                        ignore.case = TRUE, perl = TRUE)
        if (length(matched)) {
          if (length(matched) == length(remaining)) {
            if (length(remaining) == length(values)) hit[] <- TRUE else
              hit[remaining] <- TRUE
            break
          }
          at <- if (length(remaining) == length(values)) matched else remaining[matched]
          hit[at] <- TRUE
          if (i == n_patterns) break
          remaining <- remaining[-matched]
          remaining_values <- remaining_values[-matched]
        }
      }
    }
    if (is.null(present)) return(hit)
    out <- logical(length(u))
    out[present] <- hit
    out
  }
}
