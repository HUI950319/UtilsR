# =============================================================================
# lv.R -- Variable inspection S3 generic and methods
# =============================================================================
#
# Architecture (S3 generic, 2 layers):
#
#   L1  lv(data, ...)                               -- public generic
#         |   a missing `data`, or a selection of its columns, re-calls lv()
#         |   on the default global data
#         +-- L2  lv.data.frame()   frequency / unique / NA / special-value
#         |                         summaries, grouped and cross-tabulated
#         +-- L2  lv.default()      single vector -> one-column data.frame,
#         |                         then lv.data.frame()
#         +-- L2  lv.Seurat()       @meta.data -> lv.data.frame()
#
#   L3  .lv_default_data()   locate the default data.frame in the caller
#       .lv_dataset_hint()  name global datasets when no default is found
#       .lv_cli_text()      escape braces in text passed to cli messages
#       .lv_resolve_vars()  resolve column names and caller-supplied strings
#       .lv_print_report() emit native report tables while knitting
# =============================================================================

#' @title Variable Inspection Generic Function
#'
#' @description
#' Inspect variables in a data.frame or Seurat object, including frequency
#' counts, unique values, missing values and special values (e.g. "unknown",
#' "blank", "n/a"). Supports grouped summaries and multi-variable
#' cross-tabulation. Special-value matching uses Unicode-aware whole-word
#' markers and normalizes whitespace, including Unicode whitespace-only blanks.
#' Values recognized by \code{is.na()}, including SPSS user-missing codes,
#' are excluded from special-value counts. SPSS user-missing codes also count
#' as missing in numeric summaries, grouping and cross-tabulation, without
#' changing the input object.
#' Methods for serialized haven-labelled and integer64 columns are loaded
#' before inspection; integer64 columns require the optional \pkg{bit64} package.
#'
#' @param data A data object: data.frame or Seurat object. An atomic vector
#'   or matrix is inspected as a data frame of its columns. If omitted,
#'   \code{lv()} falls back to a global object named \code{data}, otherwise
#'   \code{data_all} (the first that is a data.frame / Seurat object).
#'   A first argument that is not a dataset selects variables of that default
#'   data when it is a bare column name, a character vector of column names,
#'   or an expression that cannot be evaluated, e.g. \code{lv(Sex)}; column
#'   names take precedence over caller objects of the same name.
#'   Empty data frames are returned unchanged with a message and no report.
#' @param ... Variable selection using \code{dplyr::select} syntax, including
#'   renamed selections. With no selection, all variables are inspected;
#'   an explicit empty selection returns the input without a report.
#' @param pattern Optional single regex pattern for matching variable names.
#'   Overrides \code{...} with a warning, without evaluating those selections.
#' @param group Optional grouping variable. Supports NSE (bare name) or
#'   character string. For Seurat objects, set to \code{TRUE} to use current
#'   Ident.
#'   Bare column names take precedence over caller objects;
#'   character names can also be supplied through variables or expressions.
#'   Missing group values form their own last group, labelled as missing, and
#'   are included in the overall column. Their label receives a numeric suffix
#'   when it conflicts with an existing category or unused factor level.
#'   A group with more than 100 distinct values (factor levels) is an error.
#' @param count Optional variable(s) for cross-tabulation. Accepts a single
#'   variable name (NSE or string), multiple variable names via
#'   \code{c(var1, var2)} (NSE) or character vector
#'   \code{c("var1", "var2")}. Selections in \code{...}, \code{pattern} and
#'   \code{group} are ignored in this mode, with a warning. Two variables
#'   give one table whose cells show the count and the row percentage, with
#'   a Total row of column counts and shares; it is skipped, with a message,
#'   when either variable has more than 100 categories.
#'   Existing dplyr groups are ignored for this table. Generated frequency,
#'   percentage, and total column names receive numeric suffixes when needed
#'   to preserve input columns and category labels.
#'   Empty category labels are displayed as \code{(blank)} in wide tables.
#'   Names must be non-missing and distinct; invalid controls are errors.
#' @param cat_args Optional named list of extra arguments forwarded to
#'   \code{\link[RegR:get_gt_cat]{RegR::get_gt_cat()}} for an additional
#'   publication-ready categorical-summary table (with survival-outcome
#'   columns DSS/OS/status etc. auto-included). When non-empty, the
#'   internal call is essentially
#'   \code{do.call(RegR::get_gt_cat, c(list(data = data), cat_args))}.
#'   Typical contents: \code{list(cat_var = "Sex", com_var = c("Age","TNM"))}.
#'   The \code{data} argument is always taken from the \code{lv()}
#'   first argument; any \code{data} entry inside \code{cat_args} is
#'   overridden with a warning. Default \code{list()} = no extra call.
#'   Requires \pkg{RegR} (declared in Suggests).
#'
#' @return Invisibly returns the input data.
#'
#' @details In R Markdown or Quarto, use a code chunk with
#'   \code{results = "asis"} (and optionally \code{message = FALSE}). Reports
#'   are emitted through \code{knitr::knit_print()} in the document's native
#'   format, with dependencies retained. Console frequency listings are omitted
#'   while knitting, and each default summary table is included only once.
#'   Outside interactive sessions, such as \code{Rscript} or a background job,
#'   the HTML tables are not printed, as they would print as HTML source; a
#'   message says so.
#'
#'   Character or factor columns with more than 100 categories, such as
#'   identifiers, and list columns are reported in the variable summary but
#'   left out of the frequency and grouped tables, with a message. Time spans
#'   (\code{difftime}) are summarized as numbers in their own units.
#'   An explicit \code{NA} factor level is displayed as \code{<NA>}, with a
#'   suffix if needed, and remains distinct from missing factor values.
#'   Variable-summary rows are tinted by type: character, numeric or
#'   integer, and factor (including ordered) variables.
#'
#'   Suggested numeric filters retain double precision, including truncated
#'   value lists. Labelled numeric columns are matched by their underlying
#'   numbers. Date-time filters match exact instants and retain their time zone,
#'   including for \code{POSIXlt} columns. Standard deviations in the console
#'   listing and default summary table use rescaling when intermediate
#'   calculations overflow or underflow.
#'
#' @examples
#' \dontrun{
#' # data.frame basic usage
#' lv(mtcars)
#' lv(mtcars, mpg, cyl, hp)
#' lv(mtcars, pattern = "mpg")
#'
#' # Grouped view (supports NSE)
#' lv(mtcars, mpg, hp, wt, group = cyl)
#' lv(mtcars, mpg, hp, wt, group = "cyl")
#'
#' # Cross-tabulation
#' lv(mtcars, count = cyl)
#' lv(mtcars, count = c(cyl, gear))
#' lv(mtcars, count = c("cyl", "gear"))
#'
#' # cat_args: append a publication-ready table via RegR::get_gt_cat
#' # (requires RegR package; survival outcome cols DSS/OS/status auto-included)
#' library(dplyr)
#' df <- mtcars |>
#'   mutate(cyl_f = factor(cyl), am_f = factor(am, labels = c("auto","manual")))
#'
#' # 1) Default (empty list) -- no extra get_gt_cat call (backward-compatible)
#' lv(df, mpg, hp, cyl_f, am_f, cat_args = list())
#'
#' # 2) Minimal: cat_var only -- groups by 'am_f', auto-adds outcome cols if any
#' lv(df, mpg, hp, cyl_f, am_f,
#'    cat_args = list(cat_var = "am_f"))
#'
#' # 3) With explicit com_var (rows of the gt table)
#' lv(df, mpg, hp, cyl_f, am_f,
#'    cat_args = list(cat_var = "am_f", com_var = c("mpg", "hp", "cyl_f")))
#'
#' # 4) Stratified summary (separate table per strata level)
#' lv(df, mpg, hp,
#'    cat_args = list(strata_var = "cyl_f", cat_var = "am_f",
#'                    com_var = c("mpg", "hp")))
#'
#' # 5) Combine with group mode -- lv prints grouped summary,
#' #    then get_gt_cat prints the publication table
#' lv(df, mpg, hp, group = cyl_f,
#'    cat_args = list(cat_var = "am_f", com_var = c("mpg", "hp")))
#'
#' # Seurat object
#' lv(seurat_obj)
#' lv(seurat_obj, group = TRUE)
#' lv(seurat_obj, count = c(seurat_clusters, Phase))
#' }
#'
#' @export
#' @family inspect
lv <- function(data, ...) {
  # (a) No first argument at all -> default global data, inspect all variables.
  #     Re-call with `data` supplied (reassigning a missing arg before
  #     UseMethod does NOT propagate the new value to the method).
  #     Resolved first, so a missing default reports its own error rather
  #     than surfacing as an unevaluable first argument below.
  if (missing(data)) {
    default <- .lv_default_data()
    return(lv(default, ...))
  }

  # (b) First argument evaluates to a dataset -> normal S3 dispatch.
  value <- tryCatch(data, error = function(e) e)
  failed <- inherits(value, "error")
  if (!failed && (is.data.frame(value) || inherits(value, "Seurat"))) {
    return(UseMethod("lv"))
  }

  # (c) A vector or matrix is inspected itself (lv.default), unless it names
  #     columns of the default global data: as for `group`, column names win,
  #     so a bare column name or a character vector of column names is a
  #     selection, like an expression that cannot be evaluated (`lv(Sex)`).
  first_expr <- substitute(data)
  default <- tryCatch(.lv_default_data(), error = function(e) NULL)
  columns <- if (inherits(default, "Seurat")) names(default@meta.data) else names(default)
  selects <- failed || !is.atomic(value) ||
    (is.symbol(first_expr) && as.character(first_expr) %in% columns) ||
    (is.character(value) && length(value) > 0L && all(value %in% columns))
  if (!selects) return(UseMethod("lv"))
  if (is.null(default)) {
    if (failed) {
      cli::cli_abort(c("Cannot evaluate the first argument of {.fn lv}.",
                       "x" = .lv_cli_text(conditionMessage(value)),
                       "i" = "No global {.code data} or {.code data_all} to select it from.",
                       .lv_dataset_hint()))
    }
    .lv_default_data()
  }

  # Re-invoke on the default data with that expression (and any further ...
  # args) forwarded UNEVALUATED as the tidyselect selection.
  dots_expr  <- as.list(substitute(list(...)))[-1L]
  env <- new.env(parent = parent.frame())
  env[[".__lv_data__"]] <- default
  eval(as.call(c(list(quote(lv), as.name(".__lv_data__"), first_expr), dots_expr)),
       envir = env)
}

# Fallback data source for `lv()` called without `data`: a global `data`, else
# a global `data_all` -- whichever exists first and is a data.frame / Seurat.
#' @keywords internal
#' @noRd
.lv_default_data <- function() {
  ge <- globalenv()
  is_dataset <- function(x) is.data.frame(x) || inherits(x, "Seurat")
  for (nm in c("data", "data_all")) {
    if (exists(nm, envir = ge, inherits = FALSE)) {
      obj <- tryCatch(get(nm, envir = ge, inherits = FALSE), error = function(e) NULL)
      if (is_dataset(obj)) return(obj)
    }
  }
  cli::cli_abort(c(
    "{.fn lv}: {.arg data} not supplied and no global {.code data} or {.code data_all} (data.frame / Seurat) found in the global environment.",
    .lv_dataset_hint()
  ), call = NULL)
}

# Hint naming the datasets in the global environment that could be passed.
#' @keywords internal
#' @noRd
.lv_dataset_hint <- function() {
  ge <- globalenv()
  candidates <- ls(ge)
  deferred <- rlang::env_binding_are_active(ge, candidates) |
    rlang::env_binding_are_lazy(ge, candidates)
  found <- character()
  for (nm in candidates[!deferred]) {
    obj <- tryCatch(get(nm, envir = ge, inherits = FALSE), error = function(e) NULL)
    if (is.data.frame(obj) || inherits(obj, "Seurat")) found <- c(found, nm)
    if (length(found) == 6L) break
  }
  if (!length(found)) return(character())
  # Formatted here: the caller's cli_abort() interpolates in its own frame.
  shown <- head(found, 5)
  more <- if (length(found) > 5) ", ..." else ""
  hint <- cli::format_inline(
    "Global datasets: {.val {shown}}{more}; pass one as {.code lv(<name>, ...)}."
  )
  c("i" = .lv_cli_text(hint))
}

# Literal text for a cli message: cli_abort() interpolates every element, so
# braces from object names or other messages are doubled.
#' @keywords internal
#' @noRd
.lv_cli_text <- function(x) {
  gsub("}", "}}", gsub("{", "{{", x, fixed = TRUE), fixed = TRUE)
}

#' @noRd
.lv_resolve_vars <- function(quo, data_names, arg, multiple = FALSE, ident = FALSE) {
  if (rlang::quo_is_null(quo)) return(NULL)
  expr <- rlang::quo_get_expr(quo)
  value <- if (is.character(expr) && !is.object(expr)) {
    expr
  } else {
    # A mask of names keeps bare columns ahead of caller variables.
    mask <- stats::setNames(as.list(data_names), data_names)
    tryCatch(rlang::eval_tidy(quo, data = mask), error = function(e) {
      cli::cli_abort(c("Cannot resolve {.arg {arg}}.", "x" = conditionMessage(e)))
    })
  }
  if (is.null(value)) return(NULL)
  if (ident && isTRUE(value)) return(".ident")
  valid <- is.character(value) && is.null(dim(value)) && length(value) > 0L &&
    !anyNA(value) && all(nzchar(value)) && !anyDuplicated(value)
  if (!valid || (!multiple && length(value) != 1L)) {
    what <- if (multiple) "one or more distinct column names" else "one column name"
    cli::cli_abort("{.arg {arg}} must be NULL or {what}.")
  }
  missing <- setdiff(value, data_names)
  if (length(missing)) {
    cli::cli_abort("Columns {.val {missing}} in {.arg {arg}} not found in data.")
  }
  unname(value)
}

#' @noRd
.lv_print_report <- function(x) {
  if (isTRUE(getOption("knitr.in.progress")) &&
      requireNamespace("knitr", quietly = TRUE)) {
    rendered <- knitr::knit_print(x)
    meta <- attr(rendered, "knit_meta")
    if (length(meta)) knitr::knit_meta_add(meta)
    cat(as.character(rendered), "\n\n", sep = "")
  } else if (rlang::is_interactive()) {
    print(x)
  } else {
    # Without a viewer an HTML table prints as its source, some 500 lines per
    # table in an Rscript log.
    cli::cli_inform(c("i" = paste(
      "{.fn lv}: HTML table not shown outside interactive sessions;",
      "run the call interactively or knit it to see the table."
    )))
    return(invisible(NULL))
  }
  invisible(x)
}

#' @rdname lv
#' @export
lv.default <- function(data, ..., pattern = NULL, group = NULL, count = NULL,
                       cat_args = list()) {
  input <- as.data.frame(data)
  count_vars <- .lv_resolve_vars(rlang::enquo(count), names(input), "count",
                                  multiple = TRUE)
  group_var <- if (is.null(count_vars)) {
    .lv_resolve_vars(rlang::enquo(group), names(input), "group")
  } else rlang::enquo(group)
  pattern_arg <- if (is.null(count_vars)) quote(pattern) else
    rlang::quo_get_expr(rlang::enquo(pattern))
  rlang::inject(lv.data.frame(input, ..., pattern = !!pattern_arg,
                             group = !!group_var, count = !!count_vars,
                             cat_args = cat_args))
  invisible(data)
}

#' @rdname lv
#' @export
lv.data.frame <- function(data, ..., pattern = NULL, group = NULL, count = NULL,
                          cat_args = list()) {

  count_vars <- .lv_resolve_vars(rlang::enquo(count), names(data), "count",
                                  multiple = TRUE)
  group_quo <- rlang::enquo(group)
  group_var <- if (is.null(count_vars)) .lv_resolve_vars(group_quo, names(data), "group") else NULL
  knitting <- isTRUE(getOption("knitr.in.progress")) &&
    requireNamespace("knitr", quietly = TRUE)

  # ==========================================================================
  # Internal helper functions
  # ==========================================================================

  # Counts with thousands separators; shares with one decimal, as check_na()
  # writes them, and "<0.1%" for a share that would round to zero.
  .fmt_int <- function(x) {
    format(x, big.mark = ",", decimal.mark = ".", scientific = FALSE, trim = TRUE)
  }
  .fmt_pct <- function(x) {
    n <- length(x)
    repeated <- n > 1L && isTRUE(x[[1L]] == x[[n]]) && !anyNA(x) && min(x) == max(x)
    if (repeated) x <- x[1L]
    text <- sprintf("%.1f%%", x)
    if (repeated) {
      if (x > 0 && x < 0.1) text <- "<0.1%"
    } else text[!is.na(x) & x > 0 & x < 0.1] <- "<0.1%"
    if (repeated) rep.int(text, n) else text
  }
  # "n (share of `of`)", and a plain "0" for none
  .fmt_n_pct <- function(n, of) {
    if (length(n) && isTRUE(min(n) > 0L)) {
      return(paste0(.fmt_int(n), " (", .fmt_pct(n / of * 100), ")"))
    }
    empty <- n == 0L
    text <- ifelse(empty, "0", NA_character_)
    rows <- which(!empty)
    if (length(rows)) {
      counts <- n[rows]
      denominator <- if (length(of) == 1L) of else of[rows]
      text[rows] <- paste0(.fmt_int(counts), " (", .fmt_pct(counts / denominator * 100), ")")
    }
    text
  }

  # Center narrow integer64 ranges before converting their differences to
  # doubles, so histogram bins and SD retain values beyond double precision.
  .spread_values <- function(x, values = if (is.double(x) && is.null(attributes(x))) x else
                                 suppressWarnings(as.numeric(x))) {
    if (inherits(x, "integer64")) {
      lower <- min(Inf, values, na.rm = TRUE)
      if (is.finite(lower) && max(-Inf, values, na.rm = TRUE) - lower <= 2^53) {
        values <- suppressWarnings(as.numeric(x - min(x, na.rm = TRUE)))
      }
    }
    values
  }

  # tbl_summary() resolves statistic functions in the formula's environment,
  # so its table and the console listing share this overflow-safe SD.
  sd <- function(x, na.rm = FALSE) {
    x <- .spread_values(x)
    if (na.rm) x <- x[!is.na(x)]
    spread <- stats::sd(x)
    if (length(x) > 1L &&
        (!is.finite(spread) || (spread > 0 && spread < sqrt(.Machine$double.xmin)) ||
         (spread == 0 && any(x != x[1L])))) {
      bounds <- c(min(x), max(x))
      if (all(is.finite(bounds))) {
        center <- bounds[1L] / 2 + bounds[2L] / 2
        scale <- max(abs(bounds - center))
        if (scale > 0) spread <- stats::sd((x - center) / scale) * scale
      }
    }
    spread
  }

  # Observed values; a factor keeps its level order without unused levels.
  .get_levels <- function(x, complete = FALSE, missing_n = NULL) {
    if (!is.null(missing_n) && missing_n == length(x) && is.character(x) &&
        !is.object(x) && is.null(dim(x))) return(character())
    if (is.expression(x)) x <- as.list(x)
    if (is.factor(x)) {
      levels(x)[.factor_tally(x)$codes]
    } else if (is.logical(x) && !is.object(x) && is.null(dim(x)) && length(x) >= 1024L) {
      if (isTRUE(x[[1L]] != x[[length(x)]])) return(c(FALSE, TRUE))
      present <- if (complete) length(x) else length(x) - (missing_n %||% .count_missing_values(x))
      true <- sum(x, na.rm = TRUE)
      c(FALSE, TRUE)[c(present - true, true) > 0L]
    } else {
      # sorted as the count listing sorts them (C locale), not as they occur
      if (complete && !is.object(x) && is.numeric(x) && is.null(dim(x))) {
        n <- length(x)
        if ((n < 2L || isTRUE(x[[1L]] < x[[n]])) && isFALSE(is.unsorted(x, strictly = TRUE))) return(unname(x))
        if (n >= 1024L && isTRUE(x[[1L]] > x[[n]]) &&
            isFALSE(is.unsorted(-x[seq.int(1L, n, length.out = 32L)], strictly = TRUE)) &&
            isFALSE(is.unsorted(-x, strictly = TRUE))) return(unname(rev(x)))
      if (n >= 1024L && isFALSE(is.unsorted(x)) &&
          "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
        sizes <- getExportedValue("vctrs", "vec_run_sizes")(x)
        return(unname(x[cumsum(sizes) - sizes + 1L]))
      }
      }
      uniform_text <- complete && is.character(x) && !is.object(x) && is.null(dim(x)) &&
        length(x) >= 1024L && !identical(Encoding(x[[1L]]), "bytes") &&
        identical(x[[1L]], x[[length(x)]]) && isTRUE(all(x == x[[1L]]))
      if (uniform_text) return(x[[1L]])
      if (complete && is.character(x) && !is.object(x) && is.null(dim(x)) &&
          length(x) >= 1024L) {
        at <- seq.int(1L, length(x) - 1L, length.out = 32L)
        probe <- x[at]
        few <- unique(probe)
        if (length(few) <= 16L && !any(Encoding(few) == "bytes") &&
            sum(probe == x[at + 1L]) >= 24L &&
            "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
          sizes <- getExportedValue("vctrs", "vec_run_sizes")(x)
          keys <- unname(x[cumsum(sizes) - sizes + 1L])
          if (length(keys) <= 64L && !any(Encoding(keys) == "bytes") && !anyDuplicated(keys)) {
            return(sort(keys, method = "radix"))
          }
        }
      }
      calendar <- identical(class(x), "Date") ||
        identical(class(x), c("POSIXct", "POSIXt")) || identical(class(x), "difftime")
      if (complete && length(x) >= 1024L && calendar && is.null(dim(x))) {
        days <- unclass(x)
        if (isTRUE(days[[1L]] == days[[length(days)]] && min(days) == max(days))) {
          return(unname(x[1L]))
        }
        decreasing <- isTRUE(days[[1L]] > days[[length(days)]]) &&
          isFALSE(is.unsorted(-days[seq.int(1L, length(days), length.out = 32L)]))
        ordered_days <- if (decreasing) -days else days
        if (isFALSE(is.unsorted(ordered_days, strictly = TRUE))) {
          return(unname(if (decreasing) rev(x) else x))
        }
        if (isFALSE(is.unsorted(ordered_days)) && "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
          sizes <- getExportedValue("vctrs", "vec_run_sizes")(days)
          first <- cumsum(sizes) - sizes + 1L
          return(unname(x[if (decreasing) rev(first) else first]))
        }
      }
      values <- if (complete) unique(x) else if (is.character(x) && !is.object(x) && is.null(dim(x))) {
        distinct <- unique(x)
        if (anyNA(distinct)) distinct[!is.na(distinct)] else distinct
      } else unique(x[!is.na(x)])
      tryCatch(sort(values, method = "radix"), error = function(e) values)
    }
  }

  # One variable's row of the variable summary.
  .lv_one <- function(data, var) {
    col_data <- data[[var]]
    var_class <- class(col_data)[1]
    ordinary_factor <- identical(class(col_data), "factor") ||
      identical(class(col_data), c("ordered", "factor"))
    tally <- if (ordinary_factor) .factor_tally(col_data) else NULL
    if (!knitting && length(tally$counts) <= 256L && length(tally$counts)) {
      console_tallies[[var]] <<- tally[c("codes", "counts")]
    }
    n_unique <- NULL
    if (ordinary_factor) {
      n_na <- length(col_data) - sum(tally$counts)
      lvls <- levels(col_data)
      unique_values <- if (length(tally$codes) == length(lvls)) lvls else lvls[tally$codes]
    } else {
      n_na <- .count_missing_values(col_data)
      if (!is.object(col_data) && is.null(dim(col_data)) &&
          typeof(col_data) %in% c("integer", "double") && length(col_data) >= 8192L) {
        n <- length(col_data)
        decreasing <- !n_na && col_data[[1L]] > col_data[[n]] &&
          isFALSE(is.unsorted(-col_data[seq.int(1L, n, length.out = 32L)]))
        ordered_values <- if (decreasing) -col_data else col_data
        if (n_na == n) {
          n_unique <- 0L
          unique_values <- if (is.integer(col_data)) integer() else numeric()
        } else if (!n_na && isTRUE(col_data[[1L]] == col_data[[n]] && min(col_data) == max(col_data))) {
          n_unique <- 1L
          unique_values <- col_data[[1L]]
        } else if (!n_na && isFALSE(is.unsorted(ordered_values, strictly = TRUE))) {
          n_unique <- n
          at <- if (decreasing) seq.int(n, by = -1L, length.out = 8L) else seq_len(8L)
          unique_values <- unname(col_data[at])
        } else if (!n_na && isFALSE(is.unsorted(ordered_values))) {
          if ("vec_run_sizes" %in% getNamespaceExports("vctrs")) {
            sizes <- getExportedValue("vctrs", "vec_run_sizes")(col_data)
            n_unique <- length(sizes)
            preview <- if (n_unique > 10L) 8L else n_unique
            starts <- if (decreasing) n + 1 - cumsum(rev(utils::tail(sizes, preview))) else
              c(1L, cumsum(utils::head(sizes, preview - 1L)) + 1L)
          } else {
            starts <- c(1L, which(col_data[-1L] != col_data[-n]) + 1L)
            n_unique <- length(starts)
            if (decreasing) starts <- rev(starts)
            starts <- utils::head(starts, if (n_unique > 10L) 8L else n_unique)
          }
          unique_values <- unname(col_data[starts])
        } else {
          distinct <- unique(col_data)
          if (n_na) distinct <- distinct[!is.na(distinct)]
          n_unique <- length(distinct)
          unique_values <- if (n_unique > 10L) {
            preview <- seq_len(8L)
            sort(distinct, partial = preview)[preview]
          } else sort(distinct, method = "radix")
        }
      } else {
        unique_values <- .get_levels(col_data, complete = n_na == 0L, missing_n = n_na)
      }
    }
    n_unique <- n_unique %||% length(unique_values)
    distinct <- if (is.character(col_data) && !is.object(col_data) && is.null(dim(col_data))) {
      if (n_na) c(unique_values, NA_character_) else unique_values
    }
    summary <- tibble::tibble(
      vars = var,
      class = var_class,
      n_unique = n_unique,
      n_na = n_na,
      n_special = .count_special_values(col_data, tally = tally, distinct = distinct),
      unique = noquote("")
    )
    if (is.expression(col_data)) return(summary)

    display_values <- if (n_unique > 10 && length(unique_values) > 8L) head(unique_values, 8) else unique_values

    # Numeric literals retain the stored double values, including labelled
    # numbers; dates and integer64 values match through text.
    explicit_na <- is.factor(col_data) && anyNA(display_values)
    matching_values <- if (explicit_na) display_values[!is.na(display_values)] else display_values
    date_time <- inherits(col_data, "POSIXt")
    numeric_time <- inherits(col_data, c("Date", "difftime")) &&
      anyDuplicated(as.character(unique_values)) > 0L
    instants <- if (date_time) as.POSIXct(matching_values) else NULL
    values <- if (date_time) {
      as.list(as.numeric(instants))
    } else if (is.logical(matching_values) || is.complex(matching_values)) {
      as.list(matching_values)
    } else if (numeric_time || (is.numeric(matching_values) &&
               (!is.object(matching_values) || inherits(matching_values, "haven_labelled")))) {
      as.list(as.numeric(matching_values))
    } else {
      as.list(as.character(matching_values))
    }
    values_expr <- as.call(c(list(quote(c)), values))
    filter_var <- as.name(var)
    # match() otherwise compares labelled vectors through rounded text.
    if (numeric_time || (is.numeric(display_values) && inherits(display_values, "haven_labelled"))) {
      filter_var <- as.call(list(quote(as.numeric), filter_var))
    }
    if (date_time) {
      seconds_expr <- if (length(values)) values_expr else quote(numeric())
      values_expr <- substitute(structure(SECONDS, class = c("POSIXct", "POSIXt"),
                                          tzone = TZ),
                                list(SECONDS = seconds_expr, TZ = attr(instants, "tzone")))
      filter_var <- as.call(list(quote(as.POSIXct), filter_var))
    }
    filter_expr <- if (explicit_na) {
      substitute(get_flt(VAR %in% VALUES | (!is.na(VAR) & is.na(as.character(VAR)))),
                 list(VAR = filter_var, VALUES = values_expr))
    } else {
      substitute(get_flt(VAR %in% VALUES),
                 list(VAR = filter_var, VALUES = values_expr))
    }
    .get_flt_formula <- paste(
      deparse(filter_expr, width.cutoff = 500L,
              control = c("keepNA", "keepInteger", "niceNames",
                          "showAttributes", "digits17")),
      collapse = " "
    )
    # A comment marks truncation, so the code still runs as written.
    if (n_unique > 10) {
      .get_flt_formula <- sprintf("%s  # +%d more", .get_flt_formula, n_unique - 8L)
    }
    summary$unique <- noquote(.get_flt_formula)
    summary
  }

  # Shade the shares of rare categories, one hue darkening as they shrink;
  # missing rows and summary statistics are not categories.
  # Values with their counts and shares of all rows, sorted as the summary
  # sorts them; beyond 15 values the rest are summed in one row, as
  # summarytools' "[k others]", and missing values come last.
  .distinct_labels <- function(x, labels = as.character(x), unique_values = FALSE) {
    if (unique_values && !anyDuplicated(labels)) return(labels)
    if (!(is.numeric(x) || is.complex(x) ||
          inherits(x, c("Date", "POSIXt", "difftime", "Duration", "Period", "Interval")))) return(labels)
    if (!unique_values && !anyDuplicated(labels)) return(labels)
    if (!is.object(x) && !anyNA(x)) {
      index <- vctrs::vec_group_id(x)
      n_keys <- attr(index, "n")
      first <- if (n_keys < length(x)) {
        if (n_keys == 1L) 1L else !duplicated(index, nmax = n_keys)
      }
      values <- if (is.null(first)) x else x[first]
      distinct <- if (is.null(first)) labels else labels[first]
      observed <- TRUE
    } else {
      observed <- !is.na(x)
      values <- vctrs::vec_unique(x[observed])
      index <- vctrs::vec_match(x, values)
      distinct <- labels[match(seq_along(values), index)]
    }
    if (!anyDuplicated(distinct)) return(labels)
    collision <- duplicated(distinct) | duplicated(distinct, fromLast = TRUE)
    if (any(collision)) {
      key <- .cat_time_key(values)
      precise <- if (!is.null(key)) paste0(distinct, " [", key, "]") else
        as.character(.butterfly_category_labels(values))
      distinct[collision] <- precise[collision]
      distinct <- make.unique(distinct)
      labels[observed] <- distinct[index[observed]]
    }
    labels
  }

  .lv_frequencies <- function(x, var, known_missing = NULL, tally = NULL) {
    x <- .label_na_level(x)
    time_codes <- if (is.null(dim(x)) && length(x) >= 1024L &&
                      !isTRUE(getOption("dplyr.legacy_locale")) &&
                      (identical(class(x), "Date") || identical(class(x), c("POSIXct", "POSIXt")) ||
                       identical(class(x), "difftime")) &&
                      "vec_run_sizes" %in% getNamespaceExports("vctrs")) unclass(x)
    decreasing_time <- length(time_codes) > 0L && isTRUE(time_codes[[1L]] > time_codes[[length(x)]]) &&
      isFALSE(is.unsorted(-time_codes[seq.int(1L, length(x), length.out = 32L)]))
    time_runs <- if (length(time_codes) &&
                     isFALSE(is.unsorted(if (decreasing_time) -time_codes else time_codes))) {
      getExportedValue("vctrs", "vec_run_sizes")(time_codes)
    }
    ordinary_factor <- identical(class(x), "factor") || identical(class(x), c("ordered", "factor"))
    if (ordinary_factor) {
      tally <- tally %||% .factor_tally(x)
      valid <- levels(x)
      if (length(tally$codes) != length(valid)) valid <- valid[tally$codes]
      n <- tally$counts
      missing_n <- length(x) - sum(n)
    } else if (is.logical(x) && !is.object(x) && is.null(dim(x))) {
      missing_n <- known_missing %||% .count_missing_values(x)
      true <- sum(x, na.rm = TRUE)
      counts <- c(length(x) - missing_n - true, true)
      observed <- counts > 0L
      if (all(observed)) {
        valid <- c(FALSE, TRUE)
        n <- counts
      } else {
        valid <- c(FALSE, TRUE)[observed]
        n <- counts[observed]
      }
    } else if (!is.object(x) && is.null(dim(x)) &&
               typeof(x) %in% c("character", "integer", "double") &&
               !isTRUE(getOption("dplyr.legacy_locale"))) {
      decreasing <- is.numeric(x) && length(x) >= 1024L && isTRUE(x[[1L]] > x[[length(x)]]) &&
        isFALSE(is.unsorted(-x[seq.int(1L, length(x), length.out = 32L)]))
      ordered <- if (decreasing) -x else x
      if (is.numeric(x) && length(x) == 1L && anyNA(x)) {
        valid <- x[FALSE]
        n <- integer()
      } else if (is.numeric(x) && isFALSE(is.unsorted(x, strictly = TRUE))) {
        valid <- x
        n <- rep.int(1L, length(x))
      } else if (is.numeric(x) && length(x) >= 1024L &&
                 isTRUE(x[[1L]] == x[[length(x)]]) && isTRUE(min(x) == max(x))) {
        valid <- x[1L]
        n <- length(x)
      } else if (is.numeric(x) && length(x) >= 1024L && isFALSE(is.unsorted(ordered)) &&
                 "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
        n <- getExportedValue("vctrs", "vec_run_sizes")(x)
        valid <- x[cumsum(n) - n + 1L]
        if (decreasing) {
          valid <- rev(valid)
          n <- rev(n)
        }
      } else if (is.numeric(x)) {
        low <- if (is.integer(x) && length(x) >= 1024L) min(Inf, x, na.rm = TRUE)
        high <- if (length(low) && is.finite(low)) max(x, na.rm = TRUE)
        if (length(high) && high - low < 2048L) {
          low <- as.integer(low)
          bins <- if (low == 1L) x else if (low > -.Machine$integer.max) {
            x - (low - 1L)
          } else x - low + 1L
          counts <- tabulate(bins, high - low + 1L)
          if (min(counts) > 0L) {
            valid <- seq.int(low, high)
            n <- counts
          } else {
            used <- which(counts > 0L)
            valid <- if (low == 1L) used else as.integer(low - 1 + used)
            n <- counts[used]
          }
        } else {
          ids <- vctrs::vec_group_id(x)
          distinct <- attr(ids, "n")
          unique_rows <- distinct == length(x)
          values <- if (unique_rows) x else if (distinct == 1L) x[1L] else
            x[!duplicated(ids, nmax = distinct)]
          observed <- if (anyNA(values) || is.unsorted(values))
            order(values, na.last = NA, method = "radix")
          valid <- if (is.null(observed)) values else values[observed]
          n <- if (unique_rows) rep.int(1L, length(valid)) else {
            counts <- tabulate(ids, distinct)
            if (is.null(observed)) counts else counts[observed]
          }
        }
      } else {
        complete <- if (is.null(known_missing)) !anyNA(x) else known_missing == 0L
        valid <- .get_levels(x, complete = complete, missing_n = known_missing)
      n <- if (!length(valid)) integer() else if (length(valid) == length(x)) rep.int(1L, length(valid)) else
          if (length(valid) == 1L && (complete || !is.null(known_missing))) {
            length(x) - (known_missing %||% 0L)
          } else tabulate(match(x, valid), length(valid))
      }
      missing_n <- known_missing %||% (length(x) - sum(n))
    } else if (length(time_runs)) {
      n <- time_runs
      valid <- x[cumsum(n) - n + 1L]
      if (decreasing_time) {
        valid <- rev(valid)
        n <- rev(n)
      }
      missing_n <- 0L
    } else {
      tab <- dplyr::count(tibble::tibble(value = x), .data$value)
      missing <- is.na(tab$value)
      valid <- tab$value[!missing]
      n <- tab$n[!missing]
      missing_n <- sum(tab$n[missing])
    }
    # Keep the full blank-label check when the preview contains a blank.
    if ((ordinary_factor || (is.character(valid) && !is.object(valid))) &&
        length(n) > 15L && all(nzchar(valid[1:14]))) {
      valid <- valid[1:14]
    }
    # spans with their units, unpadded; date-times keep the time at midnight,
    # which as.character() drops ("2020-01-01" beside "2020-01-01 01:00:00")
    labels <- as.character(.label_blank(
      if (inherits(valid, "difftime")) format(valid, trim = TRUE)
      else if (inherits(valid, c("POSIXct", "POSIXlt"))) format(valid)
      else valid
    ))
    labels <- .distinct_labels(valid, labels, unique_values = TRUE)
    if (length(n) > 15L) {
      labels <- c(labels[1:14], sprintf("(%s others)", .fmt_int(length(n) - 14L)))
      shown <- n[1:14]
      n <- c(shown, length(x) - missing_n - sum(shown))
    }
    cum <- .fmt_pct(cumsum(n) / length(x) * 100)
    if (missing_n > 0L) {
      labels <- c(labels, NA)
      n <- c(n, missing_n)
      cum <- c(cum, "")
    }
    stats::setNames(
      data.frame(labels, .fmt_int(n), .fmt_pct(n / length(x) * 100), cum),
      make.unique(c(var, "n", "pct", "cum"), sep = "_")
    )
  }

  # One variable at the console: a heading with its counts, its frequency
  # table, and the suggested filter as a plain line that copies as code
  # (print() would prefix "[1] "). Knitted reports leave the listing out.
  .lv_listing <- function(data, var, stats) {
    col_data <- data[[var]]
    n_all <- length(col_data)
    word <- if (is.factor(col_data)) "level" else "value"
    facts <- c(sprintf("%s (%s)", var, stats$class),
               sprintf("%s %s%s", .fmt_int(stats$n_unique), word,
                       if (stats$n_unique == 1L) "" else "s"),
               if (stats$n_na > 0) paste("NA", .fmt_n_pct(stats$n_na, n_all)),
               if (stats$n_special > 0) paste("special", .fmt_n_pct(stats$n_special, n_all)))
    pr_section(paste(facts, collapse = " \u00b7 "))
    if (is.expression(col_data)) {
      pr_note("An expression column: its values are not tabulated.")
      return(invisible(NULL))
    }
    if (is.list(col_data) && !inherits(col_data, "POSIXlt")) {
      pr_note("A list column: its values are not tabulated.")
    } else if (is.numeric(col_data) && !is.factor(col_data) && stats$n_unique > 10L) {
      # A measurement, not a code: its distribution, as skimr gives it, rather
      # than counts of its first values (ages 0, 1, 2, ...). Classed numbers
      # (integer64, labelled) as plain doubles.
      observed <- if (!is.object(col_data) && stats$n_na == 0L) col_data else col_data[!is.na(col_data)]
      values <- if (stats$n_na == 0L && is.double(col_data) && is.null(attributes(col_data))) {
        col_data
      } else suppressWarnings(as.numeric(observed))
      bounds <- c(min(values), max(values))
      complete <- all(is.finite(bounds))
      x <- if (complete) values else values[is.finite(values)]
      shape <- x
      if (inherits(col_data, "integer64")) {
        shape <- .spread_values(observed, values)
        shape <- shape[is.finite(shape)]
      }
      spread <- sd(shape)
      if (!complete || inherits(col_data, "integer64")) bounds <- range(shape)
      span <- bounds[2L] - bounds[1L]
      if (is.finite(span) && span > 0 && span < .Machine$double.xmin) {
        shape <- (shape - bounds[1L]) / span
        bounds <- range(shape)
      }
      bins <- tabulate(findInterval(shape, seq(bounds[1L], bounds[2L], length.out = 13L),
                                    rightmost.closed = TRUE), nbins = 12L)
      # three significant digits, as pr_spark() gives the mean and SD
      grouping_mark <- if (identical(getOption("OutDec"), ",")) "" else ","
      num <- function(v) {
        vapply(v, format, character(1), digits = 3, big.mark = grouping_mark, trim = TRUE)
      }
      probs <- c(0, 0.25, 0.5, 0.75, 1)
      ordered <- complete && length(x) >= 8192L && is.integer(col_data) && !is.object(col_data)
      decreasing <- ordered && x[[1L]] > x[[length(x)]] &&
        isFALSE(is.unsorted(-x[seq.int(1L, length(x), length.out = 32L)]))
      quantiles <- if (ordered && isFALSE(is.unsorted(if (decreasing) -observed else observed))) {
        n <- length(x)
        .ordered_type_seven(n, probs, function(i) x[if (decreasing) n + 1 - i else i])
      } else if (ordered && span <= 255L) {
        low <- as.integer(bounds[[1L]])
        codes <- if (low == 1L) observed else if (low > -.Machine$integer.max) {
          observed - (low - 1L)
        } else observed - low + 1L
        totals <- cumsum(tabulate(codes, nbins = span + 1L))
        .ordered_type_seven(length(x), probs, function(i) low + findInterval(i - 1, totals))
      } else stats::quantile(x, probs, names = FALSE)
      q <- num(quantiles)
      pr_kv(list(
        Distribution = format(cli::spark_bar(bins / max(bins))),
        Range = paste(q[[1]], "to", q[[5]]),
        `Median [Q1, Q3]` = sprintf("%s [%s, %s]", q[[3]], q[[2]], q[[4]]),
        `Mean (SD)` = sprintf("%s (%s)",
                               num(if (inherits(col_data, "integer64")) .mean_plot_values(col_data) else mean(x)),
                               num(spread))
      ))
    } else {
      pr_table(.lv_frequencies(col_data, var, known_missing = stats$n_na,
                               tally = console_tallies[[var]]), n = NULL,
               align = c("left", "right", "right", "right"))
    }
    # On a light grey ground, like inline code (user's choice, 2026-10-26):
    # the console copies it as plain text, and without colour it prints plain.
    code <- cli::make_ansi_style("grey90", bg = TRUE)
    ._pr_out(code(cli::col_black(as.character(stats$unique))))
  }

  .gt_highlight_low_percentage <- function(gt_tbl,
                                           color_lt10 = "#FFE0B2",
                                           color_lt5 = "#FFB74D",
                                           color_lt1 = "#FB8C00") {
    if (!inherits(gt_tbl, "gt_tbl") || is.null(gt_tbl$`_data`)) return(gt_tbl)

    df_data <- as.data.frame(gt_tbl$`_data`)
    col_names <- names(df_data)
    level_rows <- if (is.null(df_data$row_type)) TRUE else df_data$row_type %in% "level"

    for (j in seq_along(df_data)) {
      col_values <- df_data[[j]]
      if (is.character(col_values) || is.factor(col_values)) {
        col_chr <- as.character(col_values)
        percent_rows <- grep("%", col_chr, fixed = TRUE)
        if (length(percent_rows)) {
          # Plain numeric cells in a percentage column also receive shading.
          candidates <- if (isTRUE(level_rows)) seq_along(col_chr) else which(level_rows)
          text <- col_chr[candidates]
          at <- if (isTRUE(level_rows)) percent_rows else match(percent_rows, candidates, nomatch = 0L)
          at <- at[at > 0L]
          pct <- text[at]
          parenthesized <- grepl("\\([0-9.]+%\\)", pct)
          if (all(parenthesized)) {
            pct <- sub(".*\\(([0-9.]+)%\\).*", "\\1", pct)
          } else {
            pct[parenthesized] <- sub(".*\\(([0-9.]+)%\\).*", "\\1", pct[parenthesized])
            pct[!parenthesized] <- sub(".*?([0-9.]+)%.*", "\\1", pct[!parenthesized])
          }
          text[at] <- pct
          perc_num <- suppressWarnings(as.numeric(text))
          rows_lt1 <- candidates[which(perc_num < 1)]
          rows_lt5 <- candidates[which(perc_num >= 1 & perc_num < 5)]
          rows_lt10 <- candidates[which(perc_num >= 5 & perc_num < 10)]

          if (length(rows_lt1) > 0) {
            gt_tbl <- gt_tbl %>%
              gt::tab_style(
                style = gt::cell_fill(color = color_lt1),
                locations = gt::cells_body(columns = dplyr::all_of(col_names[j]),
                                           rows = rows_lt1)
              )
          }
          if (length(rows_lt5) > 0) {
            gt_tbl <- gt_tbl %>%
              gt::tab_style(
                style = gt::cell_fill(color = color_lt5),
                locations = gt::cells_body(columns = dplyr::all_of(col_names[j]),
                                           rows = rows_lt5)
              )
          }
          if (length(rows_lt10) > 0) {
            gt_tbl <- gt_tbl %>%
              gt::tab_style(
                style = gt::cell_fill(color = color_lt10),
                locations = gt::cells_body(columns = dplyr::all_of(col_names[j]),
                                           rows = rows_lt10)
              )
          }
        }
      }
    }
    gt_tbl
  }

  # Highlight missing rows and the category levels that the n_special counts
  # treat as special; variable labels and statistics are left plain.
  .gt_highlight_special_values <- function(gt_tbl,
                                           color_missing = "#FFCDD2",
                                           color_special = "#BBDEFB") {
    if (!inherits(gt_tbl, "gt_tbl") || is.null(gt_tbl$`_data`)) return(gt_tbl)

    body <- gt_tbl$`_data`
    rows_missing <- which(body$row_type == "missing")
    level_rows <- which(body$row_type == "level")
    rows_special <- level_rows[which(.is_special_value(as.character(body$label[level_rows])))]
    if (length(rows_special)) {
      variables <- body$variable[rows_special]
      labels <- body$label[rows_special]
      keep <- NULL
      for (var in unique(variables)) {
        original <- analysis_data[[var]]
        if (is.factor(original) && anyNA(levels(original))) {
          if (is.null(keep)) keep <- rep.int(TRUE, length(rows_special))
          label <- levels(.label_na_level(original))[is.na(levels(original))]
          keep[variables == var & labels %in% label] <- FALSE
        }
      }
      if (!is.null(keep)) rows_special <- rows_special[keep]
    }

    if (length(rows_missing) > 0) {
      gt_tbl <- gt_tbl %>%
        gt::tab_style(
          style = gt::cell_fill(color = color_missing),
          locations = gt::cells_body(columns = "label", rows = rows_missing)
        )
    }
    if (length(rows_special) > 0) {
      gt_tbl <- gt_tbl %>%
        gt::tab_style(
          style = gt::cell_fill(color = color_special),
          locations = gt::cells_body(columns = "label", rows = rows_special)
        )
    }
    gt_tbl
  }

  # Name the shades a table uses, in words: knitted Word and PDF documents
  # keep plain source notes only.
  .gt_shading_legend <- function(gt_tbl) {
    used <- unlist(lapply(gt_tbl[["_styles"]]$styles,
                          function(s) s[["cell_fill"]][["color"]]))
    shares <- c("#FB8C00" = "below 1% dark orange", "#FFB74D" = "1-5% orange",
                "#FFE0B2" = "5-10% light orange")
    labels <- c("#FFCDD2" = "missing rows red",
                "#BBDEFB" = "Unknown/Blank/N/A values blue")
    parts <- c(if (any(names(shares) %in% used)) {
                 paste("shares", paste(shares[names(shares) %in% used], collapse = ", "))
               },
               if (any(names(labels) %in% used)) {
                 paste(labels[names(labels) %in% used], collapse = ", ")
               })
    if (!length(parts)) return(gt_tbl)
    gt::tab_source_note(gt_tbl, paste0("Shading: ", paste(parts, collapse = "; "), "."))
  }

  # Normalize user-missing codes before statistical methods or factor
  # conversion can treat their stored values as observations.
  .spss_missing_to_na <- function(x) {
    if (inherits(x, "haven_labelled_spss")) labelled::user_na_to_na(x) else x
  }

  # Give an explicit NA level a display label without merging missing values.
  .label_na_level <- function(x, missing_as_level = FALSE) {
    if (!is.factor(x) || !anyNA(levels(x))) return(x)
    old <- levels(x)
    label <- if (!"<NA>" %in% old) "<NA>" else
      tail(make.unique(c(old[!is.na(old)], "<NA>"), sep = "_"), 1L)
    old[is.na(old)] <- label
    attr(x, "levels") <- old
    if (missing_as_level && anyNA(x)) {
      missing <- tail(make.unique(c(old, "\u7f3a\u5931"), sep = "_"), 1L)
      attr(x, "levels") <- c(old, missing)
      x[is.na(x)] <- missing
    }
    x
  }

  # gtsummary cannot format an entirely missing character, date or date-time column
  # (and rejects a level-less factor); a missing logical reports the same
  # missing count. Time spans are summarized as numbers in their own units.
  .tbl_input <- function(df) {
    df[] <- lapply(df, function(x) {
      x <- .label_na_level(.spss_missing_to_na(x))
      time_na <- if (is.object(x)) .native_time_na(x)
      if ((is.character(x) || is.complex(x) || inherits(x, c("Date", "POSIXt")) ||
           (is.factor(x) && nlevels(x) == 0L)) &&
          !isFALSE(time_na) && (is.object(x) || anyNA(x)) && all(is.na(x))) {
        return(rep(NA, length(x)))
      }
      if (inherits(x, "difftime")) x <- as.numeric(x)
      if (inherits(x, "POSIXlt")) x <- as.POSIXct(x)
      if (is.complex(x)) x <- factor(.distinct_labels(x), levels = .distinct_labels(.get_levels(x)))
      .label_blank(x)
    })
    df
  }

  # Empty categories display as "(blank)", as in the wide count table,
  # unless that label is itself a value and the two would merge.
  .label_blank <- function(x) {
    if (is.factor(x)) {
      # Reassigning levels would also drop an NA level, so only touch "".
      labels <- levels(x)
      blank <- match("", labels, nomatch = 0L)
      if (blank && !"(blank)" %in% labels) {
        ordinary <- identical(class(x), "factor") || identical(class(x), c("ordered", "factor"))
        if (ordinary && is.null(attributes(labels)) && !anyNA(labels) && !anyDuplicated(labels)) {
          labels[blank] <- "(blank)"
          attr(x, "levels") <- labels
        } else {
          levels(x)[labels %in% ""] <- "(blank)"
        }
      }
    } else if (is.character(x)) {
      blank <- if (!is.object(x)) which(x == "") else which(x %in% "")
      if (length(blank) && !"(blank)" %in% x) x[blank] <- "(blank)"
    }
    x
  }

  # A character or factor column with more than 100 categories (an
  # identifier, free text) adds a table row per value, and tbl_summary() and
  # gt then take minutes; such columns, like list columns that gtsummary
  # cannot tabulate, stay in the variable summary only.
  .tbl_vars <- function(vars, n_unique = NULL) {
    selected <- analysis_data[vars]
    many <- vapply(seq_along(vars), function(i) {
      x <- selected[[i]]
      if (is.factor(x)) return(nlevels(x) > 100L)
      if (!is.character(x) && !is.complex(x)) return(FALSE)
      if (!is.object(x) && !is.null(n_unique)) return(n_unique[i] > 100L)
      if (is.character(x) && !is.object(x) && length(x) > 1024L) {
        prefix <- x[seq_len(101L)]
        if (!anyNA(prefix) && !anyDuplicated(prefix)) return(TRUE)
      }
      length(unique(x[!is.na(x)])) > 100L
    }, logical(1))
    # POSIXlt is stored as a list but summarized as a date-time.
    unsupported <- vapply(selected, function(x) {
      if (is.expression(x)) 2L else if (is.list(x) && !inherits(x, "POSIXlt")) 1L else 0L
    }, integer(1))
    lists <- unsupported == 1L
    if (any(many)) {
      cli::cli_inform(c("i" = paste(
        "{.var {vars[many]}} ha{?s/ve} more than 100 categories and",
        "{?is/are} left out of the summary table."
      )))
    }
    if (any(lists)) {
      cli::cli_inform(c("i" = paste(
        "{.var {vars[lists]}} {?is a list column/are list columns} and",
        "{?is/are} left out of the summary table."
      )))
    }
    expressions <- unsupported == 2L
    if (any(expressions)) {
      cli::cli_inform("Expression columns {.var {vars[expressions]}} are left out of the summary table.")
    }
    vars[!many & !lists & !expressions]
  }

  # Optional RegR::get_gt_cat hook (called once at end of each mode)
  .run_cat_args <- function() {
    if (length(cat_args) == 0L) return(invisible(NULL))
    if (!requireNamespace("RegR", quietly = TRUE)) {
      cli::cli_warn(c(
        "{.arg cat_args} provided but {.pkg RegR} is not installed.",
        "i" = "Install RegR to enable the categorical summary table:",
        "*" = "{.code remotes::install_github(\"HUI950319/RegR\")}"
      ))
      return(invisible(NULL))
    }
    if ("data" %in% names(cat_args)) {
      cli::cli_warn("{.arg data} inside {.arg cat_args} is ignored; using {.code lv()}'s data argument.")
      cat_args$data <- NULL
    }
    if (knitting) cli::cli_h1(cli::col_cyan("Categorical summary (RegR::get_gt_cat)"))
    else pr_section("Categorical summary (RegR::get_gt_cat)")
    tryCatch(
      do.call(RegR::get_gt_cat, c(list(data = data), cat_args)),
      error = function(e) {
        cli::cli_warn(c(
          "{.fn RegR::get_gt_cat} failed: {conditionMessage(e)}",
          "i" = "Continuing with {.code lv()} output."
        ))
      }
    )
    invisible(NULL)
  }

  # ==========================================================================
  # Main logic
  # ==========================================================================

  # Variable selection
  analysis_data <- dplyr::ungroup(data)
  selections <- rlang::enquos(...)
  n_selections <- length(selections)
  if (is.null(count_vars) && !is.null(pattern)) {
    if (!is.character(pattern) || !is.null(dim(pattern)) ||
        length(pattern) != 1L || is.na(pattern)) {
      cli::cli_abort("{.arg pattern} must be NULL or a single regular expression.")
    }
    matched <- tryCatch(
      grepl(pattern, names(data), ignore.case = TRUE),
      error = function(e) cli::cli_abort("{.arg pattern} must be a valid regular expression."),
      warning = function(w) cli::cli_abort("{.arg pattern} must be a valid regular expression.")
    )
    if (n_selections) {
      cli::cli_warn("{.arg pattern} overrides selections in {.code ...}; they were not evaluated.")
    }
    if (!all(matched)) analysis_data <- analysis_data[, matched, drop = FALSE]
  } else if (is.null(count_vars) && n_selections) {
    # A caller's vector of names or positions, `lv(data, vars)`, is wrapped in
    # all_of(): tidyselect 1.1.0 deprecated bare external vectors. Column
    # names still win over caller objects of the same name.
    wrap_external <- function(expr, env) {
      if (is.symbol(expr)) {
        name <- as.character(expr)
        if (!nzchar(name) || name %in% names(analysis_data)) return(expr)
        value <- tryCatch(eval(expr, env), error = function(e) NULL)
        if (is.character(value) || is.numeric(value)) {
          expr <- as.call(list(quote(dplyr::all_of), value))
        }
      } else if (is.call(expr) && is.symbol(expr[[1L]]) &&
                 as.character(expr[[1L]]) %in% c("c", "-", "!", "(", "&", "|")) {
        expr[-1L] <- lapply(as.list(expr)[-1L], wrap_external, env = env)
      }
      expr
    }
    selections <- lapply(selections, function(quo) {
      rlang::quo_set_expr(quo, wrap_external(rlang::quo_get_expr(quo),
                                             rlang::quo_get_env(quo)))
    })
    analysis_data <- dplyr::select(analysis_data, !!!selections)
  }
  vars <- names(analysis_data)
  if (!nrow(data) || !ncol(data)) {
    cli::cli_inform("Input has no rows or columns; returning input without a report.")
    return(invisible(data))
  }
  if (!length(vars) && is.null(count_vars)) {
    cli::cli_inform("No variables selected; returning input without a report.")
    return(invisible(data))
  }

  # ==========================================================================
  # Count mode
  # ==========================================================================
  if (!is.null(count_vars)) {
    if (n_selections || !rlang::quo_is_null(rlang::enquo(pattern)) ||
        !rlang::quo_is_null(group_quo)) {
      cli::cli_warn(paste(
        "{.arg count} tabulates only its own variables; selections in",
        "{.code ...}, {.arg pattern} and {.arg group} were ignored."
      ))
    }
    count_title <- paste(count_vars, collapse = " \u00d7 ")
    # Headings and facts print to stdout at the console, with the tables they
    # head, so capture.output() and Rscript logs keep them and
    # suppressMessages() leaves them; while knitting they stay cli messages,
    # so knitted reports are as they were (57ad289 kept them for that).
    if (knitting) {
      cli::cli_h1(cli::col_cyan(glue::glue("Cross-tabulation: {count_title}")))
      cli::cli_alert_info("Variables: {.val {paste(count_vars, collapse = ', ')}}")
    } else {
      pr_section(paste("Cross-tabulation:", count_title))
      pr_kv(list(Variables = toString(count_vars)))
    }

    # Keep generated fields separate from the variables being inspected.
    count_names <- tail(make.unique(c(count_vars, "n", "pct"), sep = "_"), 2L)
    n_name <- count_names[1L]
    pct_name <- count_names[2L]
    count_data <- dplyr::select(dplyr::ungroup(data), dplyr::all_of(count_vars))
    count_data[count_vars] <- lapply(count_data[count_vars], function(x) {
      .label_na_level(.spss_missing_to_na(x), missing_as_level = TRUE)
    })
    compact <- .factor_cell_counts(count_data, count_vars, n_name)
    count_base <- if (is.null(compact)) {
      dplyr::count(count_data, dplyr::across(dplyr::all_of(count_vars)), name = n_name)
    } else tibble::as_tibble(compact)
    for (var in count_vars) {
      value <- count_base[[var]]
      if (is.integer(value) && !is.object(value)) next
      original_labels <- as.character(value)
      labels <- .distinct_labels(value, labels = original_labels)
      if (!identical(labels, original_labels)) {
        count_base[[var]] <- factor(labels, levels = .distinct_labels(.get_levels(value)))
      }
    }

    # A two-way table gets one column per category of the second variable and
    # one row per category of the first; beyond 100 it is unreadable and
    # slow (5,000 columns took 18 s), so only the long list is shown.
    two_way <- length(count_vars) == 2
    if (two_way) {
      n_cat <- vapply(count_vars, function(v) {
        values <- count_base[[v]]
        ordinary <- identical(class(values), "factor") || identical(class(values), c("ordered", "factor"))
        if (ordinary && (nlevels(values) < 100L ||
            (nlevels(values) == 100L && !anyNA(unclass(values))))) return(nlevels(values))
        if (ordinary && !anyNA(levels(values))) {
          tally <- .factor_tally(values)
          return(length(tally$codes) + as.integer(sum(tally$counts) < length(values)))
        }
        if (!is.object(values) && (is.character(values) || is.integer(values)) &&
            length(values) > 101L && !anyDuplicated(values[seq_len(101L)])) return(101L)
        dplyr::n_distinct(values)
      }, integer(1))
      if (any(n_cat > 100L)) {
        cli::cli_inform(c("i" = paste(
          "{.var {count_vars[n_cat > 100L]}} ha{?s/ve} more than 100",
          "categories; the two-way table is skipped."
        )))
        two_way <- FALSE
      }
    }

    if (!two_way) {
      cross_count <- count_base %>%
        dplyr::mutate(
          "{pct_name}" := .fmt_pct(.data[[n_name]] / sum(.data[[n_name]]) * 100)
        )
      cross_count[count_vars] <- lapply(cross_count[count_vars], .label_blank)
      if (knitting) {
        .lv_print_report(gt::fmt_integer(gt::gt(cross_count),
                                         columns = dplyr::all_of(n_name)))
      } else {
        shown <- cross_count
        shown[[n_name]] <- .fmt_int(shown[[n_name]])
        pr_table(shown, n = NULL,
                 align = c(rep("left", length(count_vars)), "right", "right"))
      }
    } else {
      # One table, as janitor's adorn_totals() + adorn_percentages("row") +
      # adorn_ns() lay it out: each cell gives its count and its share of the
      # row, the Total row each column's count and its share of all rows.
      # pivot_wider() prints a missing key as "NA", which can also be a value.
      wide_data <- count_base
      key <- wide_data[[count_vars[2L]]]
      if (anyNA(key) && "NA" %in% as.character(key)) {
        observed <- unique(as.character(key[!is.na(key)]))
        missing_key <- tail(make.unique(c(observed, "<NA>"), sep = "_"), 1L)
        if (is.factor(key)) levels(key) <- c(levels(key), missing_key)
        key[is.na(key)] <- missing_key
        wide_data[[count_vars[2L]]] <- key
      }
      cross_wide <- if (!is.null(compact)) {
        row_factor <- wide_data[[count_vars[1L]]]
        row_codes <- as.integer(row_factor)
        col_codes <- as.integer(key)
        rows <- unique(row_codes)
        cols <- .factor_tally(key)$codes
        cells <- matrix(0L, length(rows), length(cols))
        i <- if (identical(rows, seq_along(rows))) row_codes else match(row_codes, rows)
        j <- if (identical(cols, seq_along(cols))) col_codes else match(col_codes, cols)
        cells[cbind(i, j)] <- wide_data[[n_name]]
        columns <- lapply(seq_along(cols), function(i) cells[, i])
        vctrs::new_data_frame(stats::setNames(
          c(list(row_factor[match(rows, row_codes)]), columns),
          c(count_vars[1L], paste0(".lv_", levels(key)[cols]))
        ))
      } else {
        wide_data %>%
          tidyr::pivot_wider(
            names_from = dplyr::all_of(count_vars[2]),
            values_from = dplyr::all_of(n_name),
            values_fill = 0,
            names_prefix = ".lv_",
            names_repair = "minimal",
            names_sort = TRUE
          )
      }
      names(cross_wide)[-1L] <- substring(names(cross_wide)[-1L], 5L)
      names(cross_wide)[names(cross_wide) == ""] <- "(blank)"
      names(cross_wide) <- make.unique(names(cross_wide), sep = "_")
      total_name <- tail(make.unique(c(names(cross_wide), "Total"), sep = "_"), 1L)
      categories <- names(cross_wide)[-1L]

      counts <- as.matrix(cross_wide[categories])
      row_n <- rowSums(counts)
      col_n <- colSums(counts)
      total_n <- sum(counts)
      cross_tab <- tibble::tibble(.rows = nrow(cross_wide) + 1L)
      cross_tab[[count_vars[1]]] <- c(as.character(.label_blank(cross_wide[[1L]])),
                                      "Total")
      for (j in seq_along(categories)) {
        # a one-row matrix names the cell it drops to
        cross_tab[[categories[j]]] <- unname(c(.fmt_n_pct(counts[, j], row_n),
                                               .fmt_n_pct(col_n[[j]], total_n)))
      }
      cross_tab[[total_name]] <- unname(.fmt_int(c(row_n, total_n)))
      layout <- "Cells give n (row %); the Total row gives each column's n (share of all rows)."

      if (!knitting) {
        pr_table(cross_tab, n = NULL,
                 align = c("left", rep("right", ncol(cross_tab) - 1L)))
        pr_note(layout)
      }

      last <- nrow(cross_tab)
      .lv_print_report(cross_tab %>%
        gt::gt(rowname_col = count_vars[1]) %>%
        gt::tab_header(
          title = gt::md(glue::glue("**{count_vars[1]} \u00d7 {count_vars[2]}**")),
          subtitle = gt::md(glue::glue("Cross-tabulation (n = {.fmt_int(nrow(data))})"))
        ) %>%
        gt::tab_stubhead(label = gt::md(glue::glue("**{count_vars[1]}**"))) %>%
        # an id of its own: a category may share the variable's name
        gt::tab_spanner(label = count_vars[2], columns = dplyr::all_of(categories),
                        id = ".lv_columns") %>%
        gt::cols_align(align = "right", columns = dplyr::all_of(c(categories, total_name))) %>%
        gt::tab_style(
          style = gt::cell_text(weight = "bold"),
          locations = list(gt::cells_body(rows = last), gt::cells_stub(rows = last),
                           gt::cells_body(columns = dplyr::all_of(total_name)))
        ) %>%
        gt::tab_source_note(layout) %>%
        gtExtras::gt_theme_excel() %>%
        gt::tab_options(
          column_labels.background.color = "#E8F4FD",
          heading.background.color = "#F0F8FF",
          stub.background.color = "#F5F5F5"
        ))
    }

    if (knitting) cli::cli_rule()
    .run_cat_args()
    return(invisible(data))
  }

  # ==========================================================================
  # Grouped mode
  # ==========================================================================
  original_theme <- gtsummary::get_gtsummary_theme()
  restore_theme <- function() {
    gtsummary::reset_gtsummary_theme()
    suppressMessages(gtsummary::set_gtsummary_theme(original_theme))
  }
  on.exit(restore_theme(), add = TRUE)
  # gtsummary announces each theme it sets; the caller asked for no theme
  suppressMessages(gtsummary::theme_gtsummary_compact())

  if (!is.null(group_var)) {
    # One table column per group (every factor level): an identifier as the
    # group took over a minute for 5,000 values.
    if (inherits(data[[group_var]], "integer64") && !requireNamespace("bit64", quietly = TRUE))
      cli::cli_abort("Inspecting integer64 groups requires the {.pkg bit64} package.")
    by_values <- .label_na_level(.spss_missing_to_na(data[[group_var]]))
    ordered_groups <- FALSE
    distinct <- if (!is.object(by_values)) {
      ordered_groups <- if (is.numeric(by_values) && length(by_values) >= 1024L) {
        if (isTRUE(by_values[[1L]] > by_values[[length(by_values)]])) {
          sample <- by_values[seq.int(1L, length(by_values), length.out = 32L)]
          isFALSE(is.unsorted(-sample, strictly = TRUE)) &&
            isFALSE(is.unsorted(-by_values, strictly = TRUE))
        } else isFALSE(is.unsorted(by_values, strictly = TRUE))
      } else FALSE
      if (ordered_groups) by_values else unique(by_values)
    }
    n_by <- if (is.factor(by_values)) nlevels(by_values) else
      if (ordered_groups) length(by_values) else if (!is.null(distinct)) sum(!is.na(distinct)) else
        length(unique(by_values[!is.na(by_values)]))
    if (n_by > 100L) {
      cli::cli_abort(c(
        "{.arg group} column {.var {group_var}} has {n_by} distinct values; grouped summaries take at most 100.",
        "i" = "Use {.arg count} for its frequencies, or group a binned version."
      ))
    }
    if (group_var %in% vars &&
        !identical(analysis_data[[group_var]], data[[group_var]])) {
      cli::cli_abort("A selected column name conflicts with {.arg group}; use another alias.")
    }
    vars <- .tbl_vars(setdiff(vars, group_var))
    if (length(vars) == 0) {
      cli::cli_inform("No variables to summarize apart from the group; returning input.")
      return(invisible(data))
    }

    ordinary_group <- identical(class(by_values), "factor") ||
      identical(class(by_values), c("ordered", "factor"))
    n_groups <- if (ordinary_group && length(by_values) >= 1024L) {
      tally <- .factor_tally(by_values)
      length(tally$codes) + as.integer(sum(tally$counts) < length(by_values))
    } else length(distinct %||% unique(by_values))
    if (knitting) {
      cli::cli_h1(cli::col_magenta(glue::glue("Variable Summary by {group_var}")))
      cli::cli_alert_info("Groups: {.val {n_groups}}")
    } else {
      pr_section(paste("Variable Summary by", group_var))
      pr_kv(list(Groups = n_groups))
    }

    grouped_data <- .tbl_input(tibble::as_tibble(analysis_data[, vars, drop = FALSE]))
    # Missing group values form their own last group, so the groups match the
    # count above and the overall column covers every row; tbl_summary()
    # would otherwise drop those rows.
    by <- by_values
    original_labels <- as.character(by)
    labels <- .distinct_labels(by, labels = original_labels)
    if (!identical(labels, original_labels) ||
        inherits(by, c("Date", "POSIXt", "difftime", "Duration", "Period", "Interval"))) {
      by <- factor(labels, levels = .distinct_labels(.get_levels(by)))
    }
    if (anyNA(by)) {
      by <- as.factor(by)
      missing_labels <- c("\u7f3a\u5931",
                          paste0("\u7f3a\u5931", "_", seq_len(nlevels(by))))
      missing_label <- missing_labels[!missing_labels %in% levels(by)][1L]
      levels(by) <- c(levels(by), missing_label)
      by[is.na(by)] <- missing_label
    }
    grouped_data[[group_var]] <- .label_blank(by)
    res_grouped <-
      grouped_data[, c(group_var, vars), drop = FALSE] %>%
      gtsummary::tbl_summary(
        by = dplyr::all_of(group_var),
        type = list(
          gtsummary::all_continuous() ~ "continuous2",
          gtsummary::all_categorical() ~ "categorical"
        ),
        statistic = list(
          gtsummary::all_continuous() ~ c("{median} [{p25}, {p75}]"),
          gtsummary::all_categorical() ~ "{n} ({p}%)"
        ),
        missing_text = "\u7f3a\u5931",
        missing_stat = "{N_miss} ({p_miss}%)"
      ) %>%
      gtsummary::bold_labels() %>%
      gtsummary::add_overall() %>%
      # the table names its grouping, as the default summary names its data
      gtsummary::modify_caption(sprintf(
        "**Variable summary by %s** (n = %s)", group_var,
        .fmt_int(nrow(data))
      ))

    .lv_print_report(res_grouped)

    restore_theme()
    .run_cat_args()
    return(invisible(data))
  }

  # ==========================================================================
  # Default mode (no group, no count)
  # ==========================================================================

  console_tallies <- list()
  result <- purrr::map_dfr(vars, ~ .lv_one(analysis_data, .x))
  if (!knitting) {
    # The data set first, as skimr's Data Summary opens its report: size,
    # variable types and the variables that need a look.
    types <- sort(table(result$class), decreasing = TRUE)
    with_na <- result$vars[result$n_na > 0]
    with_special <- result$vars[result$n_special > 0]
    pr_head("lv", sprintf("%s rows", .fmt_int(nrow(data))),
            sprintf("%d variable%s", length(vars), if (length(vars) == 1L) "" else "s"))
    pr_kv(list(
      Types = paste(as.integer(types), names(types), collapse = ", "),
      `Missing values` = if (length(with_na)) with_na else "none",
      `Unknown/Blank/N/A` = if (length(with_special)) with_special else "none"
    ))
    cat("\n")
    for (i in seq_along(vars)) {
      if (i > 1L) cat("\n")
      .lv_listing(analysis_data, vars[[i]], result[i, ])
    }
  }

  table_vars <- .tbl_vars(vars, result$n_unique)
  table_data <- if (length(table_vars)) {
    .tbl_input(tibble::as_tibble(analysis_data[, table_vars, drop = FALSE]))
  }
  res_count <- if (length(table_vars)) {
    label_rows <- match(table_vars, result$vars)
    table_data %>%
    labelled::set_variable_labels(
      .labels = setNames(
        paste0(
          table_vars, " (",
          result$class[label_rows], ", ",
          as.integer(result$n_unique[label_rows]),
          ")"
        ),
        table_vars
      )
    ) %>%
    gtsummary::tbl_summary(
      type = list(
        gtsummary::all_continuous() ~ "continuous2",
        gtsummary::all_categorical() ~ "categorical"
      ),
      statistic = list(
        gtsummary::all_continuous() ~ c("{min}, {max}",
                                        "{median} [{p25}, {p75}]",
                                        "{mean} ({sd})"),
        gtsummary::all_categorical() ~ "{n} ({p}%)"
      ),
      missing_text = "\u7f3a\u5931",
      missing_stat = "{N_miss} ({p_miss}%)"
    ) %>%
    gtsummary::bold_labels() %>%
    gtsummary::modify_header(label = "**Vars**", stat_0 = "**Summary**")
  }

  if (!knitting) {
    # set off from the last variable's listing, as the listings are
    cat("\n")
    # One line per variable, rather than the summary table as a tibble, whose
    # cells carried its markdown (`**Vars**`, `__Age__`) and NA headers.
    if (length(table_vars)) {
      pr_section(sprintf("Variable distributions (%d variables)", length(table_vars)))
      pr_spark(table_data)
    }

    pr_section(sprintf("Variable summary (%d variables)", length(vars)))
    pr_table(data.frame(vars = result$vars, class = result$class,
                        n_unique = result$n_unique,
                        n_na = .fmt_n_pct(result$n_na, nrow(data)),
                        n_special = .fmt_n_pct(result$n_special, nrow(data))),
             n = NULL, align = c("left", "left", "right", "right", "right"))
  }

  res_summary <-
    gt::gt(result) %>%
    gt::tab_header(
      title = gt::md("**Variable Summary**"),
      subtitle = gt::md(sprintf(
        "Dataset: *%s* observations, *%d* variables; *%d* with missing values, *%d* with Unknown/Blank/N/A",
        .fmt_int(nrow(data)),
        nrow(result),
        sum(result$n_na > 0, na.rm = TRUE),
        sum(result$n_special > 0, na.rm = TRUE)
      ))
    ) %>%
    gtExtras::gt_theme_excel() %>%
    gt::tab_style(
      style = gt::cell_text(weight = "bold"),
      locations = gt::cells_column_labels()
    ) %>%
    gt::cols_align(align = "center", columns = c("n_unique", "n_na", "n_special")) %>%
    # Tint whole rows by variable type: character, numeric and factor.
    gt::tab_style(
      style = gt::cell_fill(color = "#FDF0E6"),
      locations = gt::cells_body(rows = class == "character")
    ) %>%
    gt::tab_style(
      style = gt::cell_fill(color = "#E9F2FB"),
      locations = gt::cells_body(rows = class %in% c("numeric", "integer"))
    ) %>%
    gt::tab_style(
      style = gt::cell_fill(color = "#EAF5E4"),
      locations = gt::cells_body(rows = class %in% c("factor", "ordered"))
    ) %>%
    gt::tab_options(
      column_labels.background.color = "#E8F4FD",
      heading.background.color = "#F0F8FF",
      heading.align = "center"
    )

  # Counts with their share of the rows, shaded as in the count table where
  # they need a look; the suggested call on one line in monospace, as the
  # console prints it whole. The data keep the numbers and the full calls.
  count_text <- function(x) .fmt_n_pct(x, nrow(data))
  shorten <- function(x) {
    x <- as.character(x)
    long <- nchar(x) > 70L
    x[long] <- paste0(substr(x[long], 1L, 69L), "\u2026")
    x
  }
  html_text <- function(x) {
    gsub(">", "&gt;", gsub("<", "&lt;", gsub("&", "&amp;", x, fixed = TRUE),
                           fixed = TRUE), fixed = TRUE)
  }
  res_summary <- res_summary %>%
    gt::fmt(columns = c("n_na", "n_special"),
            fns = list(latex = function(x) gt::escape_latex(count_text(x)),
                       default = count_text)) %>%
    gt::fmt(columns = "unique",
            fns = list(html = function(x) html_text(shorten(x)),
                       latex = function(x) gt::escape_latex(shorten(x)),
                       default = shorten)) %>%
    gt::cols_align(align = "left", columns = "unique") %>%
    gt::tab_style(style = gt::cell_text(font = "monospace", size = "small"),
                  locations = gt::cells_body(columns = "unique"))
  has_na <- result$n_na > 0
  has_special <- result$n_special > 0
  if (any(has_na)) {
    res_summary <- gt::tab_style(res_summary, gt::cell_fill(color = "#FFCDD2"),
                                 gt::cells_body(columns = "n_na", rows = has_na))
  }
  if (any(has_special)) {
    res_summary <- gt::tab_style(res_summary, gt::cell_fill(color = "#BBDEFB"),
                                 gt::cells_body(columns = "n_special", rows = has_special))
  }
  typed <- c("character beige" = any(result$class == "character"),
             "numeric light blue" = any(result$class %in% c("numeric", "integer")),
             "factor green" = any(result$class %in% c("factor", "ordered")))
  shaded <- c("missing red" = any(has_na), "Unknown/Blank/N/A blue" = any(has_special))
  notes <- c(if (any(typed)) paste("rows tinted by type:", paste(names(typed)[typed], collapse = ", ")),
             if (any(shaded)) paste("counts shaded:", paste(names(shaded)[shaded], collapse = ", ")))
  if (length(notes)) {
    res_summary <- gt::tab_source_note(res_summary, paste0("Shading: ", paste(notes, collapse = "; "), "."))
  }

  # The console shows both HTML tables once, in one group, after the text.
  styled_count <- if (!is.null(res_count)) {
    gtsummary::as_gt(res_count) %>%
      .gt_highlight_low_percentage() %>%
      .gt_highlight_special_values() %>%
      gt::tab_options(column_labels.background.color = "#E8F4FD") %>%
      .gt_shading_legend()
  }
  if (knitting) {
    .lv_print_report(res_summary)
    if (!is.null(styled_count)) .lv_print_report(styled_count)
  } else if (is.null(styled_count)) {
    .lv_print_report(res_summary)
  } else {
    .lv_print_report(gt::gt_group(res_summary, styled_count))
  }

  restore_theme()
  .run_cat_args()
  return(invisible(data))
}


#' @rdname lv
#' @param add_reductions Logical. Whether to add reduction coordinates. Default
#'   \code{FALSE}.
#' @param add_cell_stats Logical. Whether to show cell statistics. Default
#'   \code{TRUE}.
#' @export
lv.Seurat <- function(data, ...,
                      pattern = NULL,
                      group = NULL,
                      count = NULL,
                      cat_args = list(),
                      add_reductions = FALSE,
                      add_cell_stats = TRUE) {

  if (!requireNamespace("SeuratObject", quietly = TRUE)) {
    cli::cli_abort(c(
      "x" = "\u9700\u8981\u5b89\u88c5 {.pkg SeuratObject} \u5305\u624d\u80fd\u5904\u7406 Seurat \u5bf9\u8c61",
      "i" = "\u8bf7\u8fd0\u884c: {.code install.packages('SeuratObject')}"
    ))
  }

  meta_data <- data@meta.data
  count_vars <- .lv_resolve_vars(rlang::enquo(count), names(meta_data), "count",
                                  multiple = TRUE)
  group_var <- if (is.null(count_vars)) {
    .lv_resolve_vars(rlang::enquo(group), c(names(meta_data), ".ident"), "group", ident = TRUE)
  } else rlang::enquo(group)
  if (identical(group_var, ".ident")) {
    meta_data[[".ident"]] <- SeuratObject::Idents(data)
  }

  # Print Seurat object basic info: to stdout at the console, as cli
  # messages while knitting (see lv.data.frame())
  knitting <- isTRUE(getOption("knitr.in.progress")) &&
    requireNamespace("knitr", quietly = TRUE)
  n_cells <- ncol(data)
  n_features <- nrow(data)
  assays <- SeuratObject::Assays(data)
  reductions <- SeuratObject::Reductions(data)
  if (knitting) {
    cli::cli_h1(cli::col_magenta("Seurat Object Summary"))
    cli::cli_alert_info("Cells: {.val {n_cells}}")
    cli::cli_alert_info("Features: {.val {n_features}}")
    cli::cli_alert_info("Assays: {.val {paste(assays, collapse = ', ')}}")
    if (length(reductions) > 0) {
      cli::cli_alert_info("Reductions: {.val {paste(reductions, collapse = ', ')}}")
    }
  } else {
    pr_section("Seurat Object Summary")
    pr_kv(list(Cells = n_cells, Features = n_features, Assays = toString(assays),
               Reductions = if (length(reductions)) toString(reductions)))
  }

  if (add_reductions && length(reductions) > 0) {
    cli::cli_alert_info("Adding reduction coordinates to display...")
    for (red in reductions) {
      red_coords <- SeuratObject::Embeddings(data, reduction = red)
      n_dims <- min(2, ncol(red_coords))
      for (i in seq_len(n_dims)) {
        col_name <- paste0(toupper(red), "_", i)
        meta_data[[col_name]] <- red_coords[, i]
      }
    }
  }

  if (add_cell_stats) {
    qc_cols <- c("nCount_RNA", "nFeature_RNA", "percent.mt", "percent.ribo",
                 "nCount_SCT", "nFeature_SCT", "S.Score", "G2M.Score", "Phase")
    available_qc <- intersect(qc_cols, names(meta_data))

    # orig.ident names the sample each cell came from, not a clustering.
    cluster_cols <- setdiff(grep("cluster|seurat_cluster|ident", names(meta_data),
                                 ignore.case = TRUE, value = TRUE), "orig.ident")
    n_clusters <- vapply(cluster_cols, function(cc) length(unique(meta_data[[cc]])),
                         integer(1))
    if (knitting) {
      cli::cli_rule(cli::col_cyan("Cell Statistics"))
      if (length(available_qc) > 0) {
        cli::cli_alert_success(
          "Available QC metrics: {.val {paste(available_qc, collapse = ', ')}}"
        )
      }
      for (cc in cluster_cols) {
        cli::cli_alert_success("{.field {cc}}: {.val {n_clusters[[cc]]}} clusters")
      }
    } else {
      pr_section("Cell Statistics")
      pr_kv(c(list(`Available QC metrics` = if (length(available_qc)) toString(available_qc)),
              as.list(stats::setNames(sprintf("%d clusters", n_clusters), cluster_cols))))
    }
  }

  if (knitting) cli::cli_rule()

  pattern_arg <- if (is.null(count_vars)) quote(pattern) else
    rlang::quo_get_expr(rlang::enquo(pattern))
  rlang::inject(lv.data.frame(meta_data, ..., pattern = !!pattern_arg,
                             group = !!group_var, count = !!count_vars,
                             cat_args = cat_args))

  return(invisible(data))
}
