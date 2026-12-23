# =============================================================================
# plt_con.R -- Unified continuous variable plot
# =============================================================================
#
# Architecture (2 layers):
#
#   L1  plt_con(data, stat.by, group.by, split.by, bg.by, ...)
#         |                                         -- public API
#         +-- L2  .plt_con_single()    one feature, one panel
#         +-- L2  .plt_con_stacked()   several features faceted vertically
#         |                            (stack = TRUE, length(stat.by) > 1)
#         +-- L2  .resolve_y_limit()   numeric or quantile string -> limits
#                                      (also called by both builders)
#         +-- L2  .con_dot_bins()      numeric bin centres, including constants
#         +-- L2  .con_dot_breaks()    feature-wide breaks shared by split panels
#         +-- L2  .con_dot_counts()    counts including observed missing groups
#         +-- L2  .con_dot_scales()    pooled count scales across plot leaves
#         +-- L2  .con_pairwise_test()  adapt supported two-sample tests
#         +-- L2  .con_comparisons()   valid pairs and cached test results
#         +-- L2  .con_cached_test()   reuse results for unchanged test inputs
#         +-- L2  .con_signif_mapping()  omit invalid repeated test labels
#         +-- L2  .con_comparison_layer()  ggpubr layer with a cached test
#         +-- L2  .con_global_layer()  skip degenerate global annotations
#         +-- L2  .con_stat_layer()   group statistical layers by displayed x
#         +-- L2  .con_coord()        adapt automatic bounds to added y scales
#         +-- L2  .con_shared_range() shared transformed ranges and annotation room
#         +-- L2  .con_facet_scales()  per-feature zoom without filtering stats
#         +-- L2  .con_bar_range()     full mean +/- SD range and zero baseline
#         +-- L2  .con_base_plot()     small plot and mapping environment
#         +-- L2  .con_dot_mapping()   shared mapping without analysis data
#         +-- L2  .con_component()     isolated layer/guide construction
# =============================================================================

#' Unified Continuous Variable Plot
#'
#' A single entry point for continuous/numeric variable plotting with
#' violin, box, bar (mean +/- SD), and dot plot types. Supports statistical
#' comparisons via \pkg{ggpubr}, overlay layers (boxplot, jitter points,
#' trend lines), and the same split/group/bg patterns as
#' \code{\link{plt_cat}}.
#'
#' @param data A data frame with at least one observation.
#' @param stat.by Character vector. Column name(s) of numeric variables to
#'   plot. SPSS user-missing values are excluded. Matrix/array columns,
#'   integer64 and date/time-span storage must be converted explicitly first.
#'   Features without finite observations are skipped; an entirely empty
#'   selection is an error.
#' @param group.by Character. Column name for the x-axis grouping variable.
#'   Default \code{NULL} (all data in one group). Observed missing and
#'   empty-string groups are retained, including in dot-plot counts.
#'   Date/time and time-span grouping, splitting, and background categories
#'   retain their observed labels and first-appearance order. Distinct stored
#'   time values with identical display labels receive precise storage keys
#'   in brackets.
#'   Distinct numeric categories use extra label precision when needed.
#' @param split.by Character. Optional splitting variable. Splits data,
#'   creates one plot per level, and combines with \pkg{patchwork}.
#'   An explicit missing factor level is labelled \code{"<NA>"}, with a unique
#'   suffix when needed to preserve existing literal level names.
#' @param bg.by Character. Column name for background colour bands.
#'   Must be a superset of \code{group.by}. Default \code{NULL}. Bands follow
#'   their categories when the returned plot's discrete axis is reordered.
#' @param type Plot type: \code{"violin"} (default), \code{"box"},
#'   \code{"bar"}, or \code{"dot"}. Bar annotations clear the SD intervals.
#'   Dot plots in one call share their count-size scale across feature and
#'   split panels, including nested combined plots.
#'   Split panels use feature-wide bin boundaries; different features retain
#'   independent bins.
#' @param fill.by What variable to map to fill colour:
#'   \code{"group"} (default) colours by group.by levels;
#'   \code{"feature"} colours by stat.by name.
#'   Statistical comparisons always use \code{group.by} within each feature.
#'   The legend title uses \code{group.by} or \code{"Feature"}; ungrouped
#'   group-filled plots omit the title. The theme controls title visibility.
#' @param palette Colour palette. One of:
#'   \itemize{
#'     \item \code{NULL} (default): uses \code{pal_lancet}.
#'     \item A single string matching a name in \code{palette_list}: uses
#'       \code{pal_get()}.
#'     \item A character vector of colours: used directly.
#'       A named vector is matched to group or feature names.
#'   }
#' @param alpha Numeric 0--1. Fill transparency. Default 0.8.
#' @param add_box Logical. Overlay boxplot on violin? Default \code{FALSE}.
#' @param box_color Character. Box overlay colour. Default \code{"black"}.
#' @param box_width Numeric. Box overlay width. Default 0.1.
#' @param add_point Logical. Overlay jittered points? Default \code{FALSE}.
#' @param pt.color Character. Point colour. Default \code{"grey30"}.
#' @param pt.size Numeric. Point size. Default \code{NULL} (auto).
#' @param pt.alpha Numeric. Point transparency. Default 1.
#' @param jitter.width Numeric. Jitter width. Default 0.4.
#' @param jitter.height Numeric. Jitter height. Default 0 (values unchanged).
#' @param add_trend Logical. Overlay trend line connecting medians/means?
#'   Default \code{FALSE}.
#' @param trend_color Character. Trend line colour. Default \code{"black"}.
#' @param trend_linewidth Numeric. Trend line width. Default 1.
#' @param trend_ptsize Numeric. Trend point size. Default 2.
#' @param comparisons A list of length-2 character vectors for pairwise tests.
#'   Default \code{NULL}. Pairs with unavailable groups are skipped per feature
#'   with a warning. Tests that fail or return a non-finite P-value are also
#'   skipped individually; other requested comparisons remain available.
#'   Results are reused on repeated draws when the test inputs are unchanged.
#'   Changed inputs are retested; failed or non-finite results are skipped
#'   independently on repeated draws as well.
#' @param ref_group Character. Reference group for comparisons.
#'   Default \code{NULL}. When \code{comparisons} is \code{NULL}, compare
#'   this observed group with every other observed group. Explicit comparison
#'   pairs take precedence.
#' @param pairwise_method Character. Pairwise test method.
#'   Default \code{"wilcox.test"}; also supports \code{"t.test"},
#'   \code{"kruskal.test"}, and \code{"anova"} with two-sample inputs.
#' @param multiplegroup_comparisons Logical. Add global comparison?
#'   Default \code{FALSE}. Constant features and failed tests or non-finite
#'   P-values are skipped individually with a warning.
#' @param multiple_method Character. Global test method.
#'   Default \code{"kruskal.test"}.
#' @param sig_label Label type: \code{"p.signif"} or \code{"p.format"}.
#' @param sig_labelsize Numeric. Label text size. Default 3.5.
#' @param same.y.lims Logical. Use same y limits across features?
#'   Default \code{FALSE}, including stacked and flipped panels. Explicit
#'   \code{y.min}/\code{y.max} bounds apply to every feature.
#'   Shared automatic ranges remain shared when a continuous y-scale
#'   transformation is added, including transformed bar SD intervals.
#' @param y.min Numeric or character scalar. Minimum y-axis limit.
#'   A finite number or \code{"qN"} for integer N from 0 to 100.
#'   Character \code{"qN"} uses the Nth percentile. Default \code{NULL};
#'   automatic bar limits include the full SD intervals and zero baseline.
#'   Automatic dot limits include bin centres and observed values.
#'   Quantiles use each feature separately when axes are independent, and
#'   pooled observations when \code{same.y.lims = TRUE}.
#' @param y.max Numeric or character scalar. Maximum y-axis limit.
#'   A finite number or \code{"qN"} for integer N from 0 to 100.
#'   Character \code{"qN"} uses the Nth percentile. Default \code{NULL}.
#'   Automatic limits leave room for comparisons; explicit bounds are preserved.
#'   Independent axes reserve space only for valid pairwise comparisons.
#'   Added continuous y-scale transformations update automatic bounds and
#'   annotation positions using the transformed observations and summaries.
#'   Independent stacked quantile bounds inherit added scale transformations
#'   without filtering observations before statistics are calculated.
#' @param y.nbreaks Integer. Number of y-axis breaks. Default 5.
#' @param sort Logical or character. Sort groups by the median of finite observations?
#'   \code{TRUE} or \code{"decreasing"} for descending,
#'   \code{"increasing"} for ascending. Default \code{FALSE}.
#' @param stack Logical. Stack features vertically using facet?
#'   Default \code{FALSE}. Independent vertical panels reserve space between
#'   their axis labels.
#' @param flip Logical. Flip coordinates? Default \code{FALSE}.
#' @param title Character. Plot title. Default \code{NULL}. For a combined split
#'   figure, appears once above the panels; split labels remain panel titles.
#' @param subtitle Character. Plot subtitle. Default \code{NULL}. Appears once
#'   on a combined split figure, or on each panel when \code{combine = FALSE}.
#' @param xlab Character. X-axis label. Default \code{NULL}.
#' @param ylab Character. Y-axis label. Default \code{NULL}.
#' @param legend.position Legend position. Default \code{"right"}.
#' @param legend.direction Legend direction. Default \code{"vertical"}.
#' @param aspect.ratio Numeric. Panel aspect ratio. Default \code{NULL}.
#' @param base_size Numeric. Base font size for \code{theme_my()}.
#'   Default 14.
#' @param bg_palette Character vector. Background band colours.
#'   Default \code{NULL}. Named colours are matched to background categories.
#'   Split panels share the same category-to-colour mapping.
#' @param bg_alpha Numeric. Background band transparency. Default 0.15.
#' @param facet_nrow Integer. Rows when combining panels.
#'   Default \code{NULL}.
#' @param facet_ncol Integer. Columns when combining panels.
#'   Default \code{NULL}.
#' @param combine Logical. \code{TRUE} returns single patchwork,
#'   \code{FALSE} returns list. Default \code{TRUE}.
#' @param force Logical. Override >100 level safety? Default \code{FALSE}.
#' @param seed Integer. Random seed for jitter. Default 11.
#'
#' @param save \code{NULL}, an empty list (default), or a named list forwarded
#'   to \code{RegR::save_plt()} for PDF output: \code{filename} and optionally
#'   \code{width} and \code{height}. A \code{width} or \code{height} left out
#'   defaults to the page the plot is laid out for -- a 4 x 4 in panel, or
#'   3.5 x 3.5 in per panel of several, beside the measured axis text, strips
#'   and legend -- which every call prints with the matching \code{save} line; a
#'   named list (\code{combine = FALSE}) has no single plot to save. Saving, and
#'   the size note, need the \pkg{RegR} package.
#'
#' @details Logical switches require one non-missing \code{TRUE} or \code{FALSE}.
#'   The \code{sort} argument also accepts \code{"increasing"} or
#'   \code{"decreasing"}; other values are rejected.
#'
#' @return A ggplot/patchwork object (if \code{combine = TRUE}) carrying that
#'   page size as \code{attr(p, "plot_size")}, \code{c(width, height)} in
#'   inches, or a named list of ggplots.
#'
#' @examples
#' set.seed(1)
#' grp <- factor(sample(c("A", "B", "C"), 200, TRUE))
#' df <- data.frame(
#'   value1 = rnorm(200),
#'   value2 = rnorm(200, mean = 2),
#'   group  = grp,
#'   batch  = factor(sample(c("B1", "B2"), 200, TRUE)),
#'   region = factor(ifelse(grp == "C", "R2", "R1"))
#' )
#'
#' # Basic violin plot
#' plt_con(df, "value1", "group")
#'
#' \donttest{
#' # ===== Basic types =====
#' plt_con(df, "value1", "group", type = "box")
#' plt_con(df, "value1", "group", type = "bar")
#' plt_con(df, "value1", "group", type = "dot")
#'
#' # ===== Overlays =====
#' plt_con(df, "value1", "group", add_box = TRUE)
#' plt_con(df, "value1", "group", type = "box", add_point = TRUE)
#' plt_con(df, "value1", "group", type = "bar", add_trend = TRUE)
#' plt_con(df, "value1", "group", add_point = TRUE, add_box = TRUE)
#'
#' # ===== Multiple features =====
#' plt_con(df, c("value1", "value2"), "group")
#' plt_con(df, c("value1", "value2"), "group", stack = TRUE)
#' plt_con(df, c("value1", "value2"), "group", fill.by = "feature")
#'
#' # ===== Statistical comparisons =====
#' plt_con(df, "value1", "group",
#'         comparisons = list(c("A", "B"), c("A", "C")))
#' plt_con(df, "value1", "group",
#'         multiplegroup_comparisons = TRUE, sig_label = "p.format")
#'
#' # ===== Layout =====
#' plt_con(df, "value1", "group", flip = TRUE)
#' plt_con(df, "value1", "group", split.by = "batch")
#' plt_con(df, "value1", "group", bg.by = "region")
#' plt_con(df, "value1", "group", sort = TRUE)
#'
#' # ===== Y-axis control =====
#' plt_con(df, c("value1", "value2"), "group",
#'         same.y.lims = TRUE, y.max = 4)
#' }
#'
#' @export
#' @family plot
plt_con <- function(data,
                    stat.by,
                    group.by = NULL,
                    split.by = NULL,
                    bg.by = NULL,
                    type = c("violin", "box", "bar", "dot"),
                    fill.by = c("group", "feature"),
                    palette = NULL,
                    alpha = 0.8,
                    add_box = FALSE,
                    box_color = "black",
                    box_width = 0.1,
                    add_point = FALSE,
                    pt.color = "grey30",
                    pt.size = NULL,
                    pt.alpha = 1,
                    jitter.width = 0.4,
                    jitter.height = 0,
                    add_trend = FALSE,
                    trend_color = "black",
                    trend_linewidth = 1,
                    trend_ptsize = 2,
                    comparisons = NULL,
                    ref_group = NULL,
                    pairwise_method = "wilcox.test",
                    multiplegroup_comparisons = FALSE,
                    multiple_method = "kruskal.test",
                    sig_label = c("p.signif", "p.format"),
                    sig_labelsize = 3.5,
                    same.y.lims = FALSE,
                    y.min = NULL,
                    y.max = NULL,
                    y.nbreaks = 5,
                    sort = FALSE,
                    stack = FALSE,
                    flip = FALSE,
                    title = NULL,
                    subtitle = NULL,
                    xlab = NULL,
                    ylab = NULL,
                    legend.position = "right",
                    legend.direction = "vertical",
                    aspect.ratio = NULL,
                    base_size = 14,
                    bg_palette = NULL,
                    bg_alpha = 0.15,
                    facet_nrow = NULL,
                    facet_ncol = NULL,
                    combine = TRUE,
                    force = FALSE,
                    seed = 11,
                    save = list()) {
  finish <- function(p) {
    .save_sized(p, save, function(n_col, n_row) {
      if (n_col * n_row > 1) c(3.5, 3.5) else c(4, 4)
    }, lead = "plot laid out for",
    filename = "Figure X. Continuous distribution.pdf")
  }

  # --- Input validation -------------------------------------------------------
  if (!is.data.frame(data)) {
    cli::cli_abort("{.arg data} must be a data frame, not {.cls {class(data)}}.")
  }
  if (!nrow(data)) cli::cli_abort("{.arg data} must contain at least one observation.")

  type     <- match.arg(type)
  fill.by  <- match.arg(fill.by)
  sig_label <- match.arg(sig_label)
  dot_breaks <- if (type == "dot") attr(data, ".con_dot_breaks", exact = TRUE) else NULL

  for (arg in c("add_box", "add_point", "add_trend", "multiplegroup_comparisons",
                "same.y.lims", "stack", "flip", "combine", "force")) {
    value <- get(arg)
    if (!is.logical(value) || length(value) != 1L || !is.null(dim(value)) || is.na(value)) {
      cli::cli_abort("{.arg {arg}} must be TRUE or FALSE.")
    }
  }
  valid_sort <- (is.logical(sort) || is.character(sort)) && length(sort) == 1L &&
    is.null(dim(sort)) && !anyNA(sort) &&
    (is.logical(sort) || sort %in% c("increasing", "decreasing"))
  if (!valid_sort) cli::cli_abort('{.arg sort} must be TRUE, FALSE, "increasing", or "decreasing".')

  for (arg in c("y.min", "y.max")) {
    value <- get(arg)
    if (is.null(value)) next
    valid <- length(value) == 1L && is.null(dim(value)) && !anyNA(value)
    if (valid) {
      valid <- if (is.numeric(value) && !is.complex(value) &&
        !inherits(value, c("integer64", "Date", "POSIXt", "difftime", "Duration", "Period", "Interval"))) {
        is.finite(value)
      } else if (is.character(value)) {
        grepl("^q[0-9]+$", value) && as.numeric(sub("^q", "", value)) <= 100
      } else FALSE
    }
    if (!isTRUE(valid)) {
      cli::cli_abort('{.arg {arg}} must be NULL, one finite number, or a quantile string "qN" with integer N from 0 to 100.')
    }
  }

  if (anyNA(names(data)) || any(!nzchar(names(data))) || anyDuplicated(names(data))) {
    cli::cli_abort("{.arg data} must have unique, non-empty column names.")
  }
  if (!is.character(stat.by) || !is.null(dim(stat.by)) || !length(stat.by) ||
      anyNA(stat.by) || any(!nzchar(stat.by))) {
    cli::cli_abort("{.arg stat.by} must be a non-empty character vector without missing names.")
  }
  stat.by <- unname(unique(stat.by))
  for (arg in c("group.by", "split.by", "bg.by")) {
    value <- get(arg)
    if (!is.null(value) && (!is.character(value) || !is.null(dim(value)) || length(value) != 1L ||
                           is.na(value) || !nzchar(value))) {
      cli::cli_abort("{.arg {arg}} must be NULL or one non-empty column name.")
    }
  }
  for (arg in c("facet_nrow", "facet_ncol")) {
    value <- get(arg)
    if (!is.null(value) && (!is.numeric(value) || is.object(value) ||
        !is.null(dim(value)) || length(value) != 1L || !is.finite(value) ||
        value < 1 || value > .Machine$integer.max || value != floor(value)))
      cli::cli_abort("{.arg {arg}} must be NULL or a single supported positive integer.")
  }
  grouping_cols <- unique(c(group.by, split.by, bg.by))
  if (length(intersect(stat.by, grouping_cols))) {
    cli::cli_abort("Numeric features and grouping/splitting/background columns must be different; their roles cannot overlap.")
  }

  selected_cols <- unique(c(stat.by, grouping_cols))
  missing_cols <- selected_cols[!selected_cols %in% names(data)]
  if (length(missing_cols) > 0) {
    cli::cli_abort("Column{?s} not found in {.arg data}: {.val {missing_cols}}")
  }

  for (col in unique(c(stat.by, grouping_cols))) {
    if (col %in% names(data) && !is.null(dim(data[[col]]))) {
      cli::cli_abort("Column {.val {col}} must be one-dimensional, not a matrix or array.")
    }
  }
  data <- as.data.frame(data[, selected_cols, drop = FALSE])
  for (col in stat.by) {
    value <- data[[col]]
    if (inherits(value, c("integer64", "Date", "POSIXt", "difftime",
                          "Duration", "Period", "Interval"))) {
      cli::cli_abort("Column {.val {col}} uses unsupported integer64, date/time, or time-span storage; convert it explicitly first.")
    }
    if (!is.numeric(value)) cli::cli_abort("Column {.val {col}} must be numeric.")
    if (inherits(value, "haven_labelled")) {
      loadNamespace("labelled")
      missing_value <- is.na(value)
      value <- as.numeric(value)
      value[missing_value] <- NA_real_
      data[[col]] <- value
    }
  }
  finite_features <- vapply(data[stat.by], .has_finite_plot_values, logical(1))
  if (!any(finite_features)) cli::cli_abort("No finite values remain in the selected features.")
  if (!all(finite_features)) {
    cli::cli_warn("No finite values for {.val {stat.by[!finite_features]}}. Skipping.")
    stat.by <- stat.by[finite_features]
  }

  # --- group.by handling ------------------------------------------------------
  dummy_group <- FALSE
  if (is.null(group.by)) {
    group.by <- ".all_groups"
    while (group.by %in% names(data)) group.by <- paste0(group.by, ".")
    data[[group.by]] <- factor("All")
    xlab <- xlab %||% ""
    dummy_group <- TRUE
  }
  if (!group.by %in% names(data)) {
    cli::cli_abort("Column {.val {group.by}} not found in {.arg data}.")
  }

  # --- split.by / bg.by validation -------------------------------------------
  if (!is.null(split.by) && !split.by %in% names(data)) {
    cli::cli_abort("Column {.val {split.by}} not found in {.arg data}.")
  }
  if (!is.null(bg.by)) {
    if (!bg.by %in% names(data)) {
      cli::cli_abort("Column {.val {bg.by}} not found in {.arg data}.")
    }
    if (dummy_group) {
      cli::cli_warn("{.arg bg.by} requires {.arg group.by}. Ignored.")
      bg.by <- NULL
    }
  }

  # --- Ensure factors ---------------------------------------------------------
  for (col in unique(c(group.by, split.by, bg.by))) {
    if (!is.null(col) && col %in% names(data) && !is.factor(data[[col]])) {
      value <- data[[col]]
      value_levels <- NULL
      if (inherits(value, "haven_labelled")) {
        loadNamespace("labelled")
        missing_value <- is.na(value)
        value <- as.vector(value)
        value[missing_value] <- NA
      }
      if (inherits(value, "integer64") && !requireNamespace("bit64", quietly = TRUE)) {
        cli::cli_abort("Grouping integer64 columns requires the {.pkg bit64} package.")
      }
      if (inherits(value, c("Date", "POSIXt", "difftime", "Duration", "Period", "Interval"))) {
        if (inherits(value, c("Duration", "Period", "Interval")) &&
            !requireNamespace("lubridate", quietly = TRUE)) {
          cli::cli_abort("Grouping time-span columns requires the {.pkg lubridate} package.")
        }
        missing_value <- is.na(value)
        time_key <- .cat_time_key(value)
        distinct <- unique(time_key[!missing_value])
        first <- match(distinct, time_key)
        native_time <- identical(class(value), "Date") ||
          identical(class(value), c("POSIXct", "POSIXt")) ||
          identical(class(value), c("POSIXlt", "POSIXt"))
        labels <- if (native_time && length(value) >= 1024L && length(first) < length(value) / 2L) {
          as.character(value[first])
        } else as.character(value)[first]
        collision <- duplicated(labels) | duplicated(labels, fromLast = TRUE)
        if (any(collision)) {
          labels[collision] <- paste0(labels[collision], " [", distinct[collision], "]")
        }
        # Match time identities before formatting, including S4 components.
        value <- labels[match(time_key, distinct)]
        value[missing_value] <- NA_character_
      }
      if ((is.double(value) || is.complex(value)) &&
          (!is.object(value) || identical(class(value), "AsIs"))) {
        value <- unclass(value)
        distinct <- unique(value)
        labels <- as.character(distinct)
        collision <- duplicated(labels) | duplicated(labels, fromLast = TRUE)
        if (any(collision)) {
          labels[collision] <- if (is.complex(distinct)) {
            sprintf("%.17g%+.17gi", Re(distinct[collision]), Im(distinct[collision]))
          } else sprintf("%.17g", distinct[collision])
          value <- labels[match(value, distinct)]
        } else {
          value_levels <- distinct
        }
      }
      data[[col]] <- factor(value, levels = value_levels %||% unique(value))
    }
  }

  # --- Safety check for high-cardinality columns ------------------------------
  if (!force) {
    check_cols <- unique(c(group.by, split.by))
    high_card <- vapply(check_cols, function(col) {
      nlevels(data[[col]])
    }, integer(1))
    high_card <- high_card[high_card > 100]
    if (length(high_card) > 0) {
      cli::cli_abort(c(
        "Column{?s} with > 100 levels: {.val {names(high_card)}}.",
        "i" = "Set {.arg force = TRUE} to override."
      ))
    }
  }

  # --- Warnings for invalid combos -------------------------------------------
  if (type == "box" && isTRUE(add_box)) {
    cli::cli_inform("{.arg add_box} ignored when {.arg type} is {.val box}.")
    add_box <- FALSE
  }
  if (type == "dot") {
    if (isTRUE(add_box) || isTRUE(add_trend)) {
      cli::cli_warn(
        "{.arg add_box}/{.arg add_trend} ignored for {.val dot} type."
      )
      add_box <- FALSE
      add_trend <- FALSE
    }
    if (!is.null(comparisons) || !is.null(ref_group) || isTRUE(multiplegroup_comparisons)) {
      cli::cli_warn(
        "Statistical comparisons are not supported for {.val dot} type. Ignored."
      )
      comparisons <- NULL
      ref_group <- NULL
      multiplegroup_comparisons <- FALSE
    }
  }

  if (!is.null(ref_group) && is.null(comparisons)) {
    groups <- data[[group.by]]
    group_levels <- levels(groups)
    observed_groups <- if (identical(class(groups), "factor") ||
                           identical(class(groups), c("ordered", "factor"))) {
      group_levels[.factor_tally(groups)$codes]
    } else group_levels[group_levels %in% as.character(groups)]
    observed_groups <- observed_groups[!is.na(observed_groups)]
    if (!is.character(ref_group) || length(ref_group) != 1L || is.na(ref_group) ||
        !ref_group %in% observed_groups) {
      cli::cli_abort("{.arg ref_group} must name one observed group.")
    }
    comparisons <- lapply(setdiff(observed_groups, ref_group), function(other) c(ref_group, other))
  }

  if (type == "dot" && is.null(dot_breaks)) {
    dot_breaks <- stats::setNames(lapply(stat.by, function(f) {
      values <- data[[f]]
      if (!is.object(values) && !is.complex(values)) {
        bounds <- .con_finite_bounds(values)
        return(.con_dot_breaks(bounds))
      }
      .con_dot_breaks(values[is.finite(values)])
    }), stat.by)
  }

  # --- Handle split.by via recursion ------------------------------------------
  if (!is.null(split.by)) {
    if (!isTRUE(combine) && length(save)) {
      cli::cli_abort("{.code combine = FALSE} returns a list of plots; {.arg save} needs one plot.")
    }
    split_color_levels <- if (fill.by == "group") levels(data[[group.by]]) else stat.by
    if (is.null(names(palette))) {
      palette <- stats::setNames(.resolve_color(palette, n = length(split_color_levels)),
                                  split_color_levels)
      palette <- palette[!is.na(names(palette))]
    }
    if (!is.null(bg.by) && is.null(names(bg_palette))) {
      bg_levels <- unique(as.character(data[[bg.by]])[order(as.integer(data[[group.by]]))])
      bg_levels <- bg_levels[!is.na(bg_levels)]
      bg_palette <- .resolve_bg_palette(bg_palette, bg_levels)
    }
    split_codes <- as.integer(data[[split.by]])
    single_panel <- length(split_codes) && !anyNA(split_codes) &&
      min(split_codes) == max(split_codes)
    panel_rows <- if (!single_panel) split(seq_along(split_codes), split_codes, drop = TRUE)
    split_indices <- if (single_panel) split_codes[1L] else as.integer(names(panel_rows))
    split_levels <- levels(data[[split.by]])[split_indices]
    missing_level <- is.na(split_levels)
    if (any(missing_level)) {
      split_levels[missing_level] <- utils::tail(make.unique(c(split_levels[!missing_level], "<NA>")), 1L)
    }
    plot_list <- stats::setNames(lapply(seq_along(split_indices), function(i) {
      lv <- split_levels[i]
      sub_data <- if (single_panel) data else data[panel_rows[[i]], , drop = FALSE]
      if (type == "dot") attr(sub_data, ".con_dot_breaks") <- dot_breaks
      if (!any(vapply(sub_data[stat.by], .has_finite_plot_values, logical(1)))) {
        cli::cli_warn("Split {.val {lv}} has no finite values. Skipping.")
        return(NULL)
      }
      # each panel is reported as part of the split figure, not on its own
      cli::cli_fmt(sub <- plt_con(
        data = sub_data, stat.by = stat.by,
        group.by = if (dummy_group) NULL else group.by,
        split.by = NULL, bg.by = bg.by,
        type = type, fill.by = fill.by,
        palette = palette, alpha = alpha,
        add_box = add_box, box_color = box_color, box_width = box_width,
        add_point = add_point, pt.color = pt.color, pt.size = pt.size,
        pt.alpha = pt.alpha, jitter.width = jitter.width,
        jitter.height = jitter.height,
        add_trend = add_trend, trend_color = trend_color,
        trend_linewidth = trend_linewidth, trend_ptsize = trend_ptsize,
        comparisons = comparisons, ref_group = ref_group,
        pairwise_method = pairwise_method,
        multiplegroup_comparisons = multiplegroup_comparisons,
        multiple_method = multiple_method,
        sig_label = sig_label, sig_labelsize = sig_labelsize,
        same.y.lims = same.y.lims, y.min = y.min, y.max = y.max,
        y.nbreaks = y.nbreaks,
        sort = sort, stack = stack, flip = flip,
        title = lv, subtitle = if (isTRUE(combine)) NULL else subtitle,
        xlab = xlab, ylab = ylab,
        legend.position = legend.position,
        legend.direction = legend.direction,
        aspect.ratio = aspect.ratio, base_size = base_size,
        bg_palette = bg_palette, bg_alpha = bg_alpha,
        facet_nrow = NULL, facet_ncol = NULL, combine = FALSE,
        force = force, seed = seed
      ))
      sub <- if (length(sub) == 1L) sub[[1L]] else {
        patchwork::wrap_plots(sub) + patchwork::plot_layout(guides = "collect")
      }
      sub
    }), split_levels)
    plot_list <- Filter(Negate(is.null), plot_list)
    if (!length(plot_list)) cli::cli_abort("No finite values remain in the split panels.")
    if (type == "dot") plot_list <- .con_dot_scales(plot_list)
    if (!isTRUE(combine)) {
      return(lapply(plot_list, function(sub) {
        cli::cli_fmt(sub <- finish(sub))
        sub
      }))
    }
    p <- patchwork::wrap_plots(plot_list, nrow = facet_nrow, ncol = facet_ncol) +
      patchwork::plot_layout(guides = "collect")
    if (!is.null(title) || !is.null(subtitle)) {
      p <- p + patchwork::plot_annotation(title = title, subtitle = subtitle,
        theme = theme_my(base_size = base_size))
    }
    return(finish(p))
  }

  # --- Auto pt.size -----------------------------------------------------------
  if (is.null(pt.size)) {
    pt.size <- min(3000 / nrow(data), 0.5)
  }

  # --- Sort group levels by median -------------------------------------------
  if (!isFALSE(sort) && !dummy_group) {
    groups <- data[[group.by]]
    one_group <- identical(class(groups), "factor") && nlevels(groups) == 1L &&
      all(names(attributes(groups)) %in% c("levels", "class", "names")) && !anyNA(groups)
    if (!one_group) {
      sort_values <- data[[stat.by[1L]]]
      if (!is.integer(sort_values) || is.object(sort_values) || anyNA(sort_values)) {
        omit <- !is.finite(sort_values)
        if (any(omit)) sort_values[omit] <- NA_real_
      }
      medians <- vapply(split(sort_values, groups, drop = TRUE),
                        stats::median, numeric(1), na.rm = TRUE)
      decreasing <- !(is.character(sort) && sort == "increasing")
      sorted_levels <- names(medians)[order(medians, decreasing = decreasing)]
      data[[group.by]] <- factor(groups, levels = sorted_levels)
    }
  }

  # --- Resolve colours --------------------------------------------------------
  if (fill.by == "group") {
    color_levels <- levels(data[[group.by]])
  } else {
    color_levels <- stat.by
  }
  if (!is.null(names(palette))) {
    named_levels <- color_levels[!is.na(color_levels)]
    if (!is.null(dim(palette))) cli::cli_abort("Named {.arg palette} must be one-dimensional.")
    if (!is.character(palette) || anyNA(names(palette)) ||
        any(!nzchar(names(palette)) & !names(palette) %in% named_levels) || anyDuplicated(names(palette)) ||
        !all(named_levels %in% names(palette))) {
      cli::cli_abort("Named {.arg palette} must contain each group or feature with unique names matching their labels.")
    }
    colors <- .resolve_color_values(palette[match(named_levels, names(palette))], "palette")
  } else {
    colors <- stats::setNames(.resolve_color(palette, n = length(color_levels)), color_levels)
  }

  # --- Global y limits (same.y.lims) -----------------------------------------
  global_y_min <- NULL
  global_y_max <- NULL
  shared_range <- NULL
  explicit_limits <- is.numeric(y.min) && is.numeric(y.max)
  if (isTRUE(same.y.lims) && !explicit_limits && !(isTRUE(stack) && length(stat.by) > 1L)) {
    finite_rows <- lapply(stat.by, function(s) {
      v <- data[[s]]
      if (!is.object(v) && length(v) && is.finite(min(v)) && is.finite(max(v))) return(NULL)
      keep <- is.finite(v)
      if (all(keep)) NULL else keep
    })
    finite_values <- lapply(seq_along(stat.by), function(i) {
      v <- data[[stat.by[i]]]
      keep <- finite_rows[[i]]
      if (is.null(keep)) v else v[keep]
    })
    all_values <- unlist(finite_values)
    auto_values <- if (type == "bar") unlist(lapply(seq_along(stat.by), function(i) {
      keep <- finite_rows[[i]]
      groups <- data[[group.by]]
      .con_bar_range(finite_values[[i]], if (is.null(keep)) groups else groups[keep])
    })) else if (type == "dot") unlist(lapply(seq_along(stat.by), function(i) {
      v <- finite_values[[i]]
      c(v, .con_dot_bins(v, dot_breaks[[stat.by[i]]]))
    })) else all_values
    if (is.character(y.min) && is.character(y.max)) {
      limit_quantiles <- .con_quantile_limits(all_values, c(y.min, y.max))
      global_y_min <- limit_quantiles[1L]
      global_y_max <- limit_quantiles[2L]
    } else {
      global_y_max <- .resolve_y_limit(y.max, if (is.null(y.max)) auto_values else all_values, side = "max")
      global_y_min <- .resolve_y_limit(y.min, if (is.null(y.min)) auto_values else all_values, side = "min")
    }
    if (is.null(y.min) || is.null(y.max)) {
      shared_values <- auto_values
      shared_groups <- NULL
      if (type == "bar") {
        shared_values <- all_values
        groups <- data[[group.by]]
        ids <- if ((identical(class(groups), "factor") ||
                    identical(class(groups), c("ordered", "factor"))) &&
                   !anyNA(levels(groups))) {
          vctrs::vec_group_id(groups)
        } else match(groups, unique(groups))
        stride <- attr(ids, "n") %||% max(ids)
        shared_groups <- unlist(lapply(seq_along(stat.by), function(i) {
          keep <- finite_rows[[i]]
          codes <- if (is.null(keep)) as.integer(ids) else ids[keep]
          if (i == 1L) codes else (i - 1L) * stride + codes
        }), use.names = FALSE)
      }
      shared_range <- .con_shared_range(shared_values, shared_groups, length(comparisons),
                                        multiplegroup_comparisons)
    }
  }

  # --- Build one plot per feature --------------------------------------------
  fill_title <- if (fill.by == "feature") "Feature" else if (dummy_group) NULL else group.by
  plist <- if (isTRUE(stack) && length(stat.by) > 1L) list() else stats::setNames(lapply(stat.by, function(f) {
    .plt_con_single(
      data = data, feature = f, group.by = group.by, bg.by = bg.by,
      type = type, fill.by = fill.by, colors = colors, alpha = alpha, dot_breaks = dot_breaks,
      add_box = add_box, box_color = box_color, box_width = box_width,
      add_point = add_point, pt.color = pt.color, pt.size = pt.size,
      pt.alpha = pt.alpha, jitter.width = jitter.width,
      jitter.height = jitter.height,
      add_trend = add_trend, trend_color = trend_color,
      trend_linewidth = trend_linewidth, trend_ptsize = trend_ptsize,
      comparisons = comparisons, ref_group = ref_group,
      pairwise_method = pairwise_method,
      multiplegroup_comparisons = multiplegroup_comparisons,
      multiple_method = multiple_method,
      sig_label = sig_label, sig_labelsize = sig_labelsize,
      y.min = global_y_min %||% y.min, y.max = global_y_max %||% y.max,
      auto_y_min = is.null(y.min), auto_y_max = is.null(y.max), shared_range = shared_range,
      y.nbreaks = y.nbreaks, flip = flip,
      comparison_count = if (isTRUE(same.y.lims)) length(comparisons) else NULL,
      title = title, subtitle = subtitle,
      xlab = xlab %||% (if (dummy_group) "" else group.by),
      ylab = ylab %||% f,
      fill_title = fill_title,
      legend.position = legend.position,
      legend.direction = legend.direction,
      aspect.ratio = aspect.ratio, base_size = base_size,
      bg_palette = bg_palette, bg_alpha = bg_alpha,
      seed = seed
    )
  }), stat.by)

  # --- Stack mode: facet_grid(feature ~ .) -----------------------------------
  if (isTRUE(stack) && length(stat.by) > 1) {
    plist <- list(.plt_con_stacked(
      data = data, stat.by = stat.by, group.by = group.by, bg.by = bg.by,
      type = type, fill.by = fill.by, colors = colors, alpha = alpha, dot_breaks = dot_breaks,
      add_box = add_box, box_color = box_color, box_width = box_width,
      add_point = add_point, pt.color = pt.color, pt.size = pt.size,
      pt.alpha = pt.alpha, jitter.width = jitter.width,
      jitter.height = jitter.height,
      add_trend = add_trend, trend_color = trend_color,
      trend_linewidth = trend_linewidth, trend_ptsize = trend_ptsize,
      comparisons = comparisons, ref_group = ref_group,
      pairwise_method = pairwise_method,
      multiplegroup_comparisons = multiplegroup_comparisons,
      multiple_method = multiple_method, sig_label = sig_label,
      sig_labelsize = sig_labelsize,
      y.min = global_y_min %||% y.min, y.max = global_y_max %||% y.max,
      y.nbreaks = y.nbreaks, same.y.lims = same.y.lims, flip = flip,
      title = title, subtitle = subtitle,
      xlab = xlab %||% (if (dummy_group) "" else group.by),
      ylab = ylab %||% "Value",
      fill_title = fill_title,
      legend.position = legend.position,
      legend.direction = legend.direction,
      aspect.ratio = aspect.ratio, base_size = base_size,
      bg_palette = bg_palette, bg_alpha = bg_alpha,
      seed = seed
    ))
  }

  # --- Combine ----------------------------------------------------------------
  if (type == "dot") plist <- .con_dot_scales(plist)
  if (isTRUE(combine)) {
    if (length(plist) == 1) {
      return(finish(plist[[1]]))
    }
    return(finish(
      patchwork::wrap_plots(plist, nrow = facet_nrow, ncol = facet_ncol) +
        patchwork::plot_layout(guides = "collect")
    ))
  }
  if (length(save)) {
    cli::cli_abort(paste("{.code combine = FALSE} returns a list of plots;",
                         "{.arg save} needs one plot."))
  }

  plist
}


# ============================================================================
# Internal helpers
# ============================================================================

#' Resolve y-axis limit (numeric or quantile string)
#' @noRd
.resolve_y_limit <- function(val, values, side = c("min", "max")) {
  side <- match.arg(side)
  if (is.null(val)) {
    if (side == "max") max(values, na.rm = TRUE) else min(values, na.rm = TRUE)
  } else if (is.character(val)) {
    .con_quantile_limits(values, val)
  } else {
    val
  }
}

.con_quantile_limits <- function(values, limits) {
  probs <- as.numeric(sub("^q(\\d+)$", "\\1", limits)) / 100
  remove_missing <- is.object(values) || (length(values) && is.numeric(values) &&
    (is.na(values[[1L]]) || is.na(values[[length(values)]]))) || anyNA(values)
  if (!remove_missing && length(values) && is.numeric(values) && !is.complex(values) &&
      length(probs) && all(probs %in% c(0, 1))) {
    limits <- if (all(probs == 0)) rep.int(min(values), length(probs)) else if (all(probs == 1)) {
      rep.int(max(values), length(probs))
    } else c(min(values), max(values))[probs + 1L]
    if (is.integer(values) || all(limits != 0)) {
      return(stats::setNames(as.double(limits), paste0(probs * 100, "%")))
    }
  }
  if (remove_missing && !is.object(values) && is.numeric(values) && length(values) >= 1024L &&
      length(probs) && all(probs %in% c(0, 1))) {
    lower <- if (any(probs == 0)) min(Inf, values, na.rm = TRUE)
    upper <- if (any(probs == 1)) max(-Inf, values, na.rm = TRUE)
    limits <- if (is.null(lower)) rep.int(upper, length(probs)) else if (is.null(upper)) {
      rep.int(lower, length(probs))
    } else c(lower, upper)[probs + 1L]
    if (all(is.finite(limits)) && (is.integer(values) || all(limits != 0))) {
      return(stats::setNames(limits, paste0(probs * 100, "%")))
    }
  }
  if (!remove_missing && is.numeric(values) && !is.complex(values) && length(values) >= 1024L &&
      (is.integer(values) || values[[1L]] != 0) &&
      isTRUE(values[[1L]] == values[[length(values)]] && min(values) == max(values))) {
    values <- values[[1L]]
  }
  n <- length(values)
  if (!remove_missing && is.numeric(values) && !is.complex(values) && n >= 1024L) {
    decreasing <- values[[1L]] > values[[n]]
    ordered <- if (decreasing) {
      probe <- values[seq.int(1L, n, length.out = 32L)]
      isFALSE(is.unsorted(-probe)) && isFALSE(is.unsorted(-values))
    } else isFALSE(is.unsorted(values))
    if (ordered) {
      low <- values[[if (decreasing) n else 1L]]
      high <- values[[if (decreasing) 1L else n]]
      # Partial sorting can select a different sign among repeated double zeros.
      has_signed_zero <- is.double(values) && low <= 0 && high >= 0 && if (decreasing) {
        0 %in% values
      } else {
        at <- findInterval(0, values)
        at > 1L && values[[at]] == 0 && values[[at - 1L]] == 0
      }
      if (!has_signed_zero) {
        bounds <- .ordered_type_seven(n, probs, function(i) values[if (decreasing) n + 1 - i else i])
        return(stats::setNames(as.double(bounds), paste0(probs * 100, "%")))
      }
    }
  }
  if (!is.object(values) && n >= 4096L &&
      (is.integer(values) || is.double(values))) {
    low <- min(Inf, values, na.rm = remove_missing)
    high <- max(-Inf, values, na.rm = remove_missing)
    bins <- as.double(high) - low + 1
    if (is.finite(low) && bins <= 4096L && bins < n / 8L) {
      integers <- if (is.integer(values)) values else if (
        (low > 0 || high < 0) && low >= -.Machine$integer.max && high <= .Machine$integer.max &&
        low == trunc(low) && high == trunc(high)
      ) {
        probe <- values[seq.int(1L, n, length.out = 32L)]
        if (all(probe == trunc(probe), na.rm = TRUE)) {
          converted <- as.integer(values)
          if (all(values == converted, na.rm = TRUE)) converted
        }
      }
      if (!is.null(integers)) {
        codes <- if (low == 1L) integers else if (low > -.Machine$integer.max) {
          integers - (as.integer(low) - 1L)
        } else integers - as.integer(low) + 1L
        totals <- cumsum(tabulate(codes, nbins = bins))
        observed <- totals[[length(totals)]]
        bounds <- .ordered_type_seven(observed, probs, function(i) low + findInterval(i - 1, totals))
        return(stats::setNames(bounds, paste0(probs * 100, "%")))
      }
    }
  }
  stats::quantile(values, probs, na.rm = remove_missing)
}

.has_finite_plot_values <- function(values) {
  n <- length(values)
  native <- !is.object(values) && n > 0L
  if (native && (is.finite(values[[1L]]) || is.finite(values[[n]]))) return(TRUE)
  if (native && n >= 1024L && (is.integer(values) || is.logical(values))) {
    return(min(Inf, values, na.rm = TRUE) < Inf)
  }
  any(is.finite(values))
}

.con_dot_breaks <- function(values) {
  limits <- if (length(values) && !is.object(values) && is.numeric(values)) {
    c(min(values), max(values))
  } else range(values)
  if (limits[1L] == limits[2L]) return(limits[1L])
  points <- seq(limits[1L], limits[2L], length.out = 15L)
  if (isFALSE(is.unsorted(points, strictly = TRUE))) points else unique(points)
}

.con_dot_bins <- function(values, breaks = .con_dot_breaks(values)) {
  if (length(breaks) == 1L) return(rep.int(breaks[[1L]], length(values)))
  one_bin <- length(breaks) == 2L && !is.object(breaks) && is.numeric(breaks) &&
    !is.complex(breaks) && is.numeric(values) && !is.complex(values) &&
    !is.object(values) && length(values) >= 1024L &&
    isTRUE(values[[1L]] >= breaks[[1L]] && values[[1L]] <= breaks[[2L]] &&
      values[[length(values)]] >= breaks[[1L]] && values[[length(values)]] <= breaks[[2L]] &&
      min(values) >= breaks[[1L]] && max(values) <= breaks[[2L]])
  n <- length(values)
  ordered_candidate <- !one_bin && n >= 8192L && !is.object(values) && is.numeric(values) &&
    !is.complex(values) && !is.object(breaks) && is.numeric(breaks) &&
    length(breaks) >= 3L && length(breaks) <= n / 64L &&
    isFALSE(is.unsorted(breaks, strictly = TRUE))
  descending <- ordered_candidate && isTRUE(values[[1L]] > values[[n]] &&
    values[[n]] >= breaks[[1L]] && values[[1L]] <= breaks[[length(breaks)]]) &&
    isFALSE(is.unsorted(-values[seq.int(1L, n, length.out = 32L)]))
  ordered_values <- if (descending) rev(values) else values
  ordered <- ordered_candidate &&
    isTRUE(ordered_values[[1L]] <= ordered_values[[n]] &&
      ordered_values[[1L]] >= breaks[[1L]] && ordered_values[[n]] <= breaks[[length(breaks)]]) &&
    isFALSE(is.unsorted(ordered_values))
  run_sizes <- NULL
  if (!one_bin && !ordered) {
    sizes <- if (n >= 1024L && !is.object(values) && is.numeric(values)) {
      probe <- seq.int(1L, n - 1L, length.out = 32L)
      if (sum(values[probe] == values[probe + 1L], na.rm = TRUE) >= 24L &&
          "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
        getExportedValue("vctrs", "vec_run_sizes")(values)
      }
    }
    ids <- if (length(sizes) && length(sizes) < n / 4L) {
      run_sizes <- sizes
      keys <- values[cumsum(sizes)]
      .bincode(keys, breaks, right = TRUE, include.lowest = TRUE)
    } else .bincode(values, breaks, right = TRUE, include.lowest = TRUE)
  }
  lower <- breaks[-length(breaks)]
  upper <- breaks[-1L]
  midpoints <- lower / 2 + upper / 2
  tiny <- which(abs(lower) < 2 * .Machine$double.xmin &
                abs(upper) < 2 * .Machine$double.xmin)
  if (length(tiny)) midpoints[tiny] <- (lower[tiny] + upper[tiny]) / 2
  if (one_bin) return(rep.int(midpoints, n))
  if (ordered) {
    cutpoints <- breaks[seq.int(2L, length(breaks) - 1L)]
    ends <- findInterval(cutpoints, ordered_values)
    sizes <- diff(c(0L, ends, n))
    return(if (descending) rep.int(rev(midpoints), rev(sizes)) else rep.int(midpoints, sizes))
  }
  positions <- midpoints[ids]
  if (length(run_sizes)) rep.int(positions, run_sizes) else positions
}

.con_dot_counts <- function(data, by) {
  groups <- data[by]
  keys <- groups
  if (length(by) > 1L) {
    constant <- vapply(groups, function(x) {
      if (identical(class(x), "factor") || identical(class(x), c("ordered", "factor"))) {
        codes <- unclass(x)
        if (nlevels(x) == 1L) !anyNA(codes) else length(codes) >= 1024L &&
          isTRUE(codes[[1L]] == codes[[length(codes)]] && min(codes) == max(codes))
      } else {
        n <- length(x)
        if (n < 1024L || !is.null(dim(x))) return(FALSE)
        if (is.object(x)) {
          cls <- class(x)
          if (!(identical(cls, "Date") || identical(cls, c("POSIXct", "POSIXt")) ||
                identical(cls, "difftime"))) return(FALSE)
          x <- unclass(x)
        }
        first <- x[[1L]]
        if (is.numeric(x)) {
          isTRUE(first == x[[n]] && min(x) == max(x))
        } else {
          (is.character(x) || is.logical(x)) && !is.na(first) && identical(first, x[[n]]) &&
            (!is.character(x) || Encoding(first) != "bytes") && isTRUE(all(x == first))
        }
      }
    }, logical(1L))
    if (all(constant) && nrow(groups)) {
      counts <- as.data.frame(groups[1L, , drop = FALSE])
      counts$n <- nrow(groups)
      rownames(counts) <- NULL
      return(counts)
    }
    if (any(constant) && !all(constant)) keys <- groups[!constant]
    if (length(keys) > 1L && nrow(groups) >= 1024L &&
        all(vapply(keys[-1L], rlang::is_reference, logical(1L), y = keys[[1L]])) &&
        (!is.object(keys[[1L]]) ||
         ((identical(class(keys[[1L]]), "factor") ||
           identical(class(keys[[1L]]), c("ordered", "factor"))) && !anyNA(levels(keys[[1L]]))))) {
      keys <- keys[1L]
    }
  }
  only_key <- if (length(keys) == 1L) keys[[1L]]
  large_key <- length(only_key) >= 1024L && !is.object(only_key) && is.null(dim(only_key))
  if (large_key) {
    first <- only_key[[1L]]
    uniform <- (is.numeric(only_key) &&
      isTRUE(first == only_key[[length(only_key)]] && min(only_key) == max(only_key))) ||
      (is.character(only_key) && !identical(Encoding(first), "bytes") &&
       identical(first, only_key[[length(only_key)]]) && isTRUE(all(only_key == first)))
    if (uniform) {
      counts <- as.data.frame(groups[1L, , drop = FALSE])
      counts$n <- length(only_key)
      rownames(counts) <- NULL
      return(counts)
    }
  }
  cls <- class(only_key)
  time_key <- length(only_key) >= 1024L && is.null(dim(only_key)) &&
    (identical(cls, "Date") || identical(cls, c("POSIXct", "POSIXt")) || identical(cls, "difftime"))
  if (time_key) {
    raw <- unclass(only_key)
    n <- length(raw)
    decreasing <- isTRUE(raw[[1L]] > raw[[n]]) &&
      isFALSE(is.unsorted(-raw[seq.int(1L, n, length.out = 32L)]))
    ordered <- if (decreasing) -raw else raw
    if (isFALSE(is.unsorted(ordered, strictly = TRUE))) {
      counts <- as.data.frame(groups)
      counts$n <- rep.int(1L, n)
      rownames(counts) <- NULL
      return(counts)
    }
    if (isFALSE(is.unsorted(ordered)) && "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
      sizes <- getExportedValue("vctrs", "vec_run_sizes")(raw)
      counts <- as.data.frame(groups[cumsum(sizes) - sizes + 1L, , drop = FALSE])
      counts$n <- sizes
      rownames(counts) <- NULL
      return(counts)
    }
  }
  if (large_key && is.numeric(only_key)) {
    decreasing <- isTRUE(first > only_key[[length(only_key)]]) &&
      isFALSE(is.unsorted(-only_key[seq.int(1L, length(only_key), length.out = 32L)]))
    ordered_key <- if (decreasing) -only_key else only_key
    if (isFALSE(is.unsorted(ordered_key, strictly = TRUE))) {
      counts <- as.data.frame(groups)
      counts$n <- rep.int(1L, nrow(counts))
      rownames(counts) <- NULL
      return(counts)
    }
    if (isFALSE(is.unsorted(ordered_key)) &&
        "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
      sizes <- getExportedValue("vctrs", "vec_run_sizes")(only_key)
      first <- cumsum(sizes) - sizes + 1L
      counts <- as.data.frame(groups[first, , drop = FALSE])
      counts$n <- sizes
      rownames(counts) <- NULL
      return(counts)
    }
  }
  if (large_key && is.character(only_key) &&
      isFALSE(is.unsorted(only_key, strictly = TRUE))) {
    counts <- as.data.frame(groups)
    counts$n <- rep.int(1L, nrow(counts))
    rownames(counts) <- NULL
    return(counts)
  }
  if (large_key && is.character(only_key)) {
    probe <- only_key[seq.int(1L, length(only_key), length.out = 32L)]
    if (length(unique(probe)) <= 16L && "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
      sizes <- getExportedValue("vctrs", "vec_run_sizes")(only_key)
      first <- if (length(sizes) <= length(only_key) / 4) cumsum(sizes) - sizes + 1L
      if (length(first) && !vctrs::vec_duplicate_any(only_key[first])) {
        counts <- as.data.frame(groups[first, , drop = FALSE])
        counts$n <- sizes
        rownames(counts) <- NULL
        return(counts)
      }
    }
  }
  ordinary_factor <- identical(class(only_key), "factor") ||
    identical(class(only_key), c("ordered", "factor"))
  complete_levels <- ordinary_factor && !anyNA(levels(only_key))
  if (complete_levels && length(only_key) >= 1024L && nlevels(only_key) == 1L &&
      !anyNA(unclass(only_key))) {
    counts <- as.data.frame(groups[1L, , drop = FALSE])
    counts$n <- length(only_key)
    rownames(counts) <- NULL
    return(counts)
  }
  if (complete_levels && length(only_key) >= 1024L) {
    codes <- unclass(only_key)
    if (isFALSE(is.unsorted(codes, strictly = TRUE))) {
      counts <- as.data.frame(groups)
      counts$n <- rep.int(1L, nrow(counts))
      rownames(counts) <- NULL
      return(counts)
    }
  }
  if (complete_levels && length(only_key) >= 1024L) {
    at <- seq.int(1L, length(codes) - 1L, length.out = 32L)
    if (sum(codes[at] == codes[at + 1L], na.rm = TRUE) >= 24L &&
        "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
      sizes <- getExportedValue("vctrs", "vec_run_sizes")(codes)
      first <- if (length(sizes) < length(codes) / 4L) cumsum(sizes) - sizes + 1L
      observed <- if (length(first)) codes[first]
      if (length(observed) && !anyNA(observed) && !anyDuplicated(observed)) {
        counts <- as.data.frame(groups[first, , drop = FALSE])
        counts$n <- sizes
        rownames(counts) <- NULL
        return(counts)
      }
    }
  }
  if (length(only_key) >= 1024L && is.logical(only_key) && !is.object(only_key) &&
      is.null(dim(only_key))) {
    n <- length(only_key)
    n_true <- sum(only_key)
    if (is.na(n_true)) {
      n_true <- sum(only_key, na.rm = TRUE)
      n_missing <- sum(is.na(only_key))
      if (n_missing == n) {
        counts <- as.data.frame(groups[1L, , drop = FALSE])
        counts$n <- n
        rownames(counts) <- NULL
        return(counts)
      }
      tally <- c(n - n_true - n_missing, n_true, n_missing)
      keys <- c(FALSE, TRUE, NA)[tally > 0L]
      at <- match(keys, only_key[seq_len(32L)])
      missing <- is.na(at)
      if (any(missing)) at[missing] <- match(keys[missing], only_key)
      tally <- tally[tally > 0L]
      rows <- at
      if (is.unsorted(at)) {
        order_at <- order(at)
        rows <- at[order_at]
        tally <- tally[order_at]
      }
    } else {
      first <- only_key[[1L]]
      n_false <- n - n_true
      tally <- if (first) c(n_true, n_false) else c(n_false, n_true)
      rows <- if (tally[[2L]]) c(1L, match(!first, only_key)) else 1L
      if (length(rows) == 1L) tally <- tally[1L]
    }
    counts <- as.data.frame(groups[rows, , drop = FALSE])
    counts$n <- tally
    rownames(counts) <- NULL
    return(counts)
  }
  packed <- if (length(keys) >= 2L && nrow(keys) >= 1024L &&
                all(vapply(keys, function(value) {
                  (identical(class(value), "factor") || identical(class(value), c("ordered", "factor")) ||
                    (is.logical(value) && !is.object(value) && is.null(dim(value)))) && !anyNA(unclass(value))
                }, logical(1)))) {
    sizes <- vapply(keys, function(value) if (is.logical(value)) 2L else nlevels(value), integer(1L))
    slots <- prod(as.double(sizes))
    if (slots <= .Machine$integer.max) {
      codes_for <- function(value) if (is.logical(value)) value + 1L else as.integer(value)
      cell <- codes_for(keys[[length(keys)]])
      for (j in seq.int(length(keys) - 1L, 1L))
        cell <- codes_for(keys[[j]]) + sizes[[j]] * (cell - 1L)
      cell
    }
  }
  if (!is.null(packed) && slots <= 4096L && slots <= length(packed) / 4L) {
    first <- !duplicated(packed, nmax = slots)
    counts <- as.data.frame(groups[first, , drop = FALSE])
    counts$n <- tabulate(packed, nbins = slots)[packed[first]]
  } else {
    ids <- vctrs::vec_group_id(if (length(keys) == 1L) only_key else packed %||% keys)
    n_keys <- attr(ids, "n")
    if (n_keys == length(ids)) {
      counts <- as.data.frame(groups)
      counts$n <- rep.int(1L, n_keys)
    } else {
      first <- if (n_keys == 1L) 1L else !duplicated(ids, nmax = n_keys)
      counts <- as.data.frame(groups[first, , drop = FALSE])
      counts$n <- if (n_keys == 1L) length(ids) else tabulate(ids, n_keys)
    }
  }
  ordinary_key <- (!is.object(only_key) &&
    (is.numeric(only_key) || is.character(only_key) || is.logical(only_key))) ||
    complete_levels
  if (length(by) < 2L || nrow(counts) < 2L || (length(only_key) && ordinary_key)) {
    rownames(counts) <- NULL
    return(counts)
  }
  order_keys <- lapply(counts[names(keys)], function(x) {
    if ((identical(class(x), "factor") || identical(class(x), c("ordered", "factor"))) &&
        !anyNA(levels(x))) x <- as.integer(x)
    if (!is.object(x) && (is.numeric(x) || is.character(x) || is.logical(x))) {
      return(vctrs::vec_group_id(x))
    }
    match(x, unique(x))
  })
  order_at <- do.call(order, rev(order_keys))
  if (is.unsorted(order_at)) counts <- counts[order_at, , drop = FALSE]
  rownames(counts) <- NULL
  counts
}

.con_dot_scales <- function(plots) {
  info <- .to_plot_list(plots, recurse = TRUE)
  if (length(info$plots) < 2L) return(plots)
  limits <- NULL
  for (p in info$plots) {
    for (layer in p$layers) {
      if (!inherits(layer$geom, "GeomPoint")) next
      data <- layer$data
      if (!is.data.frame(data)) next
      n <- data[["n"]]
      if (length(n)) limits <- range(limits, min(n), max(n))
    }
  }
  if (is.null(limits)) return(plots)
  changed <- lapply(info$plots, function(p) {
    scale <- p$scales$get_scales("size")
    if (is.null(scale) || identical(scale$limits, limits)) return(p)
    p$scales <- p$scales$clone()
    size_scale <- p$scales$get_scales("size")
    size_scale$limits <- limits
    p
  })
  if (identical(changed, info$plots)) return(plots)
  .from_plot_list(changed, info$is_patchwork, info$is_single, info$pw_orig, recurse = TRUE)
}

.con_finite_bounds <- function(x) {
  if (length(x)) {
    remove <- !is.object(x) && is.numeric(x) && !is.complex(x) &&
      length(x) >= 1024L && (is.na(x[[1L]]) || is.na(x[[length(x)]]))
    bounds <- if (remove) suppressWarnings(c(min(x, na.rm = TRUE), max(x, na.rm = TRUE))) else
      c(min(x), max(x))
    if (all(is.finite(bounds))) return(bounds)
    if (!remove && !is.object(x) && anyNA(bounds)) {
      bounds <- suppressWarnings(c(min(x, na.rm = TRUE), max(x, na.rm = TRUE)))
      if (all(is.finite(bounds))) return(bounds)
    }
  }
  range(x, finite = TRUE)
}

.con_anova_values <- function(x) {
  if (!is.object(x)) {
    bounds <- suppressWarnings(.con_finite_bounds(x))
    if (!all(is.finite(bounds))) return(x)
  } else {
    finite <- is.finite(x)
    if (!any(finite)) return(x)
    bounds <- range(x[finite])
  }
  unit <- max(abs(bounds))
  if (unit > 0) {
    origin <- bounds[1L] / 2 + bounds[2L] / 2
    spread <- max(abs(bounds - origin))
    if (unit < sqrt(.Machine$double.xmin) || unit > sqrt(.Machine$double.xmax)) {
      if (spread > 0) return((x - origin) / spread)
      return(x / unit)
    }
    if (!is.object(x) && spread > 0 && unit / spread > 1 / sqrt(.Machine$double.eps)) {
      return(x - origin)
    }
  }
  x
}

.con_pairwise_test <- function(test) {
  if (identical(test, "t.test")) {
    return(function(x, y, ...) {
      args <- list(...)
      paired <- isTRUE(args$paired)
      native <- !is.object(x) && !is.object(y)
      shared <- native && rlang::is_reference(x, y)
      complete <- if (paired && (!native || length(x) != length(y) ||
        anyNA(x) || (!shared && anyNA(y)))) stats::complete.cases(x, y)
      bounds <- NULL
      if (is.null(complete) && native && (length(x) || length(y))) {
        bounds <- if (shared) c(min(x), max(x)) else c(min(x, y), max(x, y))
      }
      if (is.null(bounds) || !all(is.finite(bounds))) {
        bounds <- suppressWarnings(if (is.null(complete)) range(x, y, finite = TRUE) else
          range(x[complete], y[complete], finite = TRUE))
      }
      if (paired && is.integer(x) && is.integer(y) && !is.object(x) && !is.object(y) &&
          all(is.finite(bounds)) && bounds[2L] - as.double(bounds[1L]) > .Machine$integer.max) {
        x <- as.double(x)
        y <- as.double(y)
      }
      unit <- if (all(is.finite(bounds))) max(abs(bounds)) else 0
      offset <- 0
      test_scale <- 1
      if (unit > 0 && (unit < sqrt(.Machine$double.xmin) ||
                       unit > sqrt(.Machine$double.xmax))) {
        if (paired) {
          difference <- if (is.null(complete)) x - y else x[complete] - y[complete]
          limits <- if (length(difference) && !is.object(difference)) {
            c(min(difference), max(difference))
          } else if (length(difference) && all(is.finite(difference))) range(difference)
          difference_unit <- if (length(limits) && all(is.finite(limits))) max(abs(limits)) else 0
          if (difference_unit > 0) {
            unit <- difference_unit
            x <- difference
            y <- numeric(length(difference))
          }
        } else {
          origin <- bounds[1L] / 2 + bounds[2L] / 2
          spread <- max(abs(bounds - origin))
          if (spread > 0) {
            unit <- spread
            offset <- origin
            x <- x - origin
            y <- y - origin
          }
        }
        x <- x / unit
        y <- y / unit
        test_scale <- unit
        if (!is.null(args$mu)) args$mu <- args$mu / unit
      } else if (!paired && unit > 0 && !is.object(x) && !is.object(y)) {
        center <- bounds[1L] / 2 + bounds[2L] / 2
        span <- max(abs(bounds - center))
        if (span > 0 && unit / span > 1 / sqrt(.Machine$double.eps)) {
          offset <- center
          x <- x - offset
          y <- y - offset
          unit <- span
        }
      }
      test_args <- c(list(x = x, y = y), args)
      plain_pairs <- paired && !is.object(x) && !is.object(y) &&
        is.numeric(x) && is.numeric(y) && !is.complex(x) && !is.complex(y) &&
        length(x) == length(y) && length(x) > 1L
      result <- if (plain_pairs) tryCatch(do.call(stats::t.test, test_args), error = identity) else
        do.call(stats::t.test, test_args)
      if (plain_pairs && (inherits(result, "error") || isTRUE(result$stderr == 0))) {
        difference <- if (is.null(complete)) as.double(x) - y else
          as.double(x[complete]) - y[complete]
        if (length(difference) > 1L && !anyNA(difference)) {
          difference_unit <- max(abs(min(difference)), abs(max(difference)))
          null <- args$mu %||% 0
          if (is.finite(difference_unit) && difference_unit > 0 &&
              difference_unit < sqrt(.Machine$double.xmin) && is.numeric(null) &&
              length(null) == 1L && is.finite(null / difference_unit)) {
            test_args$x <- difference / difference_unit
            test_args$y <- numeric(length(difference))
            test_args$mu <- null / difference_unit
            scaled <- do.call(stats::t.test, test_args)
            restored_unit <- difference_unit * test_scale
            for (name in c("estimate", "null.value", "stderr"))
              scaled[[name]] <- scaled[[name]] * restored_unit
            scaled$conf.int[] <- scaled$conf.int * restored_unit
            return(scaled)
          }
        }
      }
      if (inherits(result, "error")) stop(result)
      df <- result$parameter
      invalid_variance <- if (isTRUE(args$var.equal)) !is.finite(result$stderr) else
        is.numeric(df) && length(df) == 1L && !is.finite(df)
      if (!paired && test_scale == 1 && unit > 0 && invalid_variance && !is.object(x) && !is.object(y)) {
        retry_args <- args
        if (!is.null(args$mu)) retry_args$mu <- args$mu / unit
        scaled <- do.call(stats::t.test, c(list(x = x / unit, y = y / unit), retry_args))
        for (name in c("estimate", "null.value", "stderr")) scaled[[name]] <- scaled[[name]] * unit
        scaled$conf.int[] <- scaled$conf.int * unit
        if (offset != 0) scaled$estimate[] <- scaled$estimate + offset
        scaled$data.name <- result$data.name
        return(scaled)
      }
      if (test_scale != 1) {
        for (name in c("estimate", "null.value", "stderr"))
          result[[name]] <- result[[name]] * test_scale
        result$conf.int[] <- result$conf.int * test_scale
      }
      if (offset != 0) result$estimate[] <- result$estimate + offset
      result
    })
  }
  if (!identical(test, "kruskal.test") && !identical(test, "anova")) return(match.fun(test))
  force(test)
  function(x, y, paired = FALSE, ...) {
    if (isTRUE(paired)) stop("Paired comparisons are not supported by this test.", call. = FALSE)
    if (test == "kruskal.test") return(stats::kruskal.test(list(x, y), ...))
    values <- c(x, y)
    constant <- if (!is.object(values) && is.numeric(values) && length(values)) {
      if (isTRUE(values[[1L]] != values[[length(values)]])) FALSE else
        if (!anyNA(values)) min(values) == max(values) else length(unique(values)) < 2L
    } else length(unique(values)) < 2L
    if (constant) stop("Data are constant.", call. = FALSE)
    dat <- data.frame(value = values, group = factor(rep(c("x", "y"), c(length(x), length(y)))))
    dat[["value"]] <- .con_anova_values(dat[["value"]])
    fit <- stats::aov(value ~ group, data = dat, ...)
    list(p.value = summary(fit)[[1L]][["Pr(>F)"]][1L])
  }
}

.con_comparisons <- function(comparisons, groups, feature, values, method) {
  if (!length(comparisons)) return(comparisons)
  ordinary_factor <- identical(class(groups), "factor") ||
    identical(class(groups), c("ordered", "factor"))
  group_levels <- levels(groups)
  tally <- if (ordinary_factor) {
    n <- length(groups)
    codes <- if (n >= 1024L && length(group_levels) == 2L && !anyNA(group_levels)) as.integer(groups)
    if (length(codes) && isTRUE(codes[[1L]] != codes[[n]])) {
      list(codes = 1:2, row_codes = codes)
    } else .factor_tally(groups)
  }
  available <- if (ordinary_factor) {
    group_levels[tally$codes]
  } else if (!is.object(groups) && !anyNA(groups)) {
    unique(if (is.character(groups) && is.null(dim(groups))) groups else as.character(groups))
  } else unique(as.character(groups[!is.na(groups)]))
  pairs <- lapply(comparisons, function(pair) if (is.numeric(pair)) group_levels[pair] else pair)
  plain_pairs <- length(pairs) >= 16L && all(lengths(pairs) == 2L) &&
    all(vapply(pairs, is.vector, logical(1L), mode = "character"))
  pair_values <- if (plain_pairs) unlist(pairs, use.names = FALSE)
  keep <- if (plain_pairs) {
    found <- matrix(match(pair_values, available, nomatch = 0L, incomparables = NA_character_), nrow = 2L)
    found[1L, ] != 0L & found[2L, ] != 0L
  } else vapply(pairs, function(pair) {
    length(pair) == 2L && !anyNA(pair) && all(pair %in% available)
  }, logical(1))
  all_available <- all(keep)
  available_indices <- if (all_available) seq_along(keep) else which(keep)
  skipped <- length(keep) - length(available_indices)
  if (skipped) {
    cli::cli_warn("Skipping {skipped} comparison{?s} with unavailable groups for {.val {feature}}.")
  }
  test_cache <- vector("list", length(comparisons))
  if (length(available_indices)) {
    test_params <- ggpubr::stat_compare_means(
      comparisons = if (all_available) comparisons else comparisons[available_indices],
      method = method)$stat_params
    test <- .con_pairwise_test(test_params[["test"]])
    available_pairs <- if (all_available) pairs else pairs[available_indices]
    if (!plain_pairs || !all_available) pair_values <- unlist(available_pairs, use.names = FALSE)
    used_groups <- unique(pair_values)
    pair_ids <- if (length(available_pairs) >= 16L &&
        (plain_pairs || all(vapply(available_pairs, is.vector, logical(1L), mode = "character")))) {
      matrix(match(pair_values, used_groups), nrow = 2L)
    }
    group_ids <- if (!ordinary_factor) {
      match(groups, used_groups)
    } else if (length(group_levels) <= length(groups)) {
      if (identical(group_levels, used_groups)) tally$row_codes else
        match(group_levels, used_groups)[tally$row_codes]
    } else {
      observed_ids <- match(tally$row_codes, tally$codes)
      if (identical(available, used_groups)) observed_ids else
        match(available, used_groups)[observed_ids]
    }
    can_use_runs <- !is.object(values) && is.null(dim(values)) && length(group_ids) >= 4096L &&
      length(used_groups) < length(group_ids) / 4L &&
      "vec_run_sizes" %in% getNamespaceExports("vctrs")
    descending <- can_use_runs && isTRUE(group_ids[[1L]] > group_ids[[length(group_ids)]]) &&
      isFALSE(is.unsorted(-group_ids[seq.int(1L, length(group_ids), length.out = 32L)]))
    group_data <- if (can_use_runs && isFALSE(is.unsorted(if (descending) -group_ids else group_ids))) {
      sizes <- getExportedValue("vctrs", "vec_run_sizes")(group_ids)
      ends <- cumsum(sizes)
      samples <- Map(function(a, b) values[seq.int(a, b)], ends - sizes + 1L, ends)
      samples <- stats::setNames(samples, as.character(group_ids[ends]))
      if (descending) rev(samples) else samples
    } else if (!is.object(values) && is.null(dim(values))) {
      split(values, group_ids)
    } else {
      locations <- split(seq_along(groups), group_ids)
      lapply(locations, function(rows) values[rows])
    }
    # Shared group environments avoid serializing the same vector for every pair.
    cache_data <- lapply(group_data, function(x) list2env(list(
      value = if (is.object(x)) x else as.double(unname(x))
    ), parent = emptyenv()))
    for (j in seq_along(available_indices)) {
      i <- available_indices[[j]]
      pair <- pairs[[i]]
      at <- if (is.null(pair_ids)) match(pair, used_groups) else pair_ids[, j]
      x <- group_data[[at[1L]]]
      y <- group_data[[at[2L]]]
      test_warnings <- character()
      result <- tryCatch(withCallingHandlers(do.call(test, c(
        list(quote(x), quote(y)), test_params[["test.args"]]), envir = environment()),
        warning = function(w) {
          test_warnings <<- c(test_warnings, conditionMessage(w))
          invokeRestart("muffleWarning")
        }), error = identity)
      if (inherits(result, "error")) {
        keep[i] <- FALSE
        cli::cli_warn("Skipping comparison {.val {pair}} for {.val {feature}}: {conditionMessage(result)}")
      } else {
        p_value <- result[["p.value"]]
        if (!is.numeric(p_value) || is.complex(p_value) || length(p_value) != 1L ||
            !is.finite(p_value) || p_value < 0 || p_value > 1) {
          keep[i] <- FALSE
          cli::cli_warn("Skipping comparison {.val {pair}} for {.val {feature}}: the test did not return a finite p-value between 0 and 1.")
        } else {
          test_cache[[i]] <- list(x = cache_data[[at[1L]]], y = cache_data[[at[2L]]],
                                   p.value = p_value, warnings = test_warnings)
        }
      }
    }
  }
  if (!all(keep)) {
    comparisons <- comparisons[keep]
    test_cache <- test_cache[keep]
  }
  attr(comparisons, ".con_test_cache") <- test_cache
  comparisons
}

.con_cached_test <- function(test, test.args, cache) {
  test <- match.fun(test)
  force(test.args)
  force(cache)
  groups <- list()
  group_sizes <- integer()
  by_length <- NULL
  find_group <- function(value) {
    candidates <- if (is.null(by_length)) which(group_sizes == length(value)) else
      get0(as.character(length(value)), envir = by_length, inherits = FALSE)
    for (i in candidates) {
      if (identical(value, groups[[i]][["value"]])) return(i)
    }
    NA_integer_
  }
  references <- if (length(cache) == 1L) unname(cache[[1L]][c("x", "y")]) else
    unlist(lapply(cache, function(entry) entry[c("x", "y")]), recursive = FALSE, use.names = FALSE)
  reference_ids <- if (length(references) == 2L) {
    if (identical(references[[1L]], references[[2L]])) c(1L, 1L) else 1:2
  } else vctrs::vec_group_id(references)
  n_refs <- attr(reference_ids, "n") %||% max(0L, reference_ids)
  group_ids <- integer(n_refs)
  first <- if (n_refs == length(reference_ids)) seq_along(reference_ids) else
    if (n_refs == 1L) 1L else which(!duplicated(reference_ids, nmax = n_refs))
  for (i in first) {
    group <- references[[i]]
    at <- find_group(group[["value"]])
    if (is.na(at)) {
      groups[[length(groups) + 1L]] <- group
      at <- length(groups)
      group_sizes[at] <- length(group[["value"]])
    }
    group_ids[reference_ids[i]] <- at
  }
  ids <- matrix(group_ids[reference_ids], nrow = 2L)
  n_groups <- length(groups)
  dense_index <- length(cache) >= 16L && n_groups <= 64L && n_groups^2 <= 4 * length(cache)
  if (dense_index) {
    keys <- ids[1L, ] + (ids[2L, ] - 1L) * n_groups
    index <- vector("list", n_groups^2)
    for (i in seq_along(cache)) index[[keys[[i]]]] <- cache[[i]][c("p.value", "warnings")]
  } else {
    keys <- paste(ids[1L, ], ids[2L, ], sep = ":")
    index <- new.env(hash = TRUE, parent = emptyenv())
    for (i in seq_along(cache)) {
      assign(keys[i], cache[[i]][c("p.value", "warnings")], envir = index)
    }
  }
  if (length(group_sizes) >= 16L && any(group_sizes != group_sizes[[1L]])) {
    by_length <- list2env(split(seq_along(group_sizes), group_sizes), hash = TRUE, parent = emptyenv())
  }
  # Keep compiled loop bindings and construction data outside the returned test.
  env <- list2env(list(test = test, test.args = test.args, groups = groups, group_sizes = group_sizes,
                       by_length = by_length, index = index, n_groups = n_groups,
                       dense_index = dense_index), parent = baseenv())
  environment(find_group) <- env
  env[["find_group"]] <- find_group
  callback <- function(x, y, ...) {
    args <- list(...)
    if (identical(args, test.args)) {
      key_x <- if (is.object(x)) x else as.double(unname(x))
      id_x <- find_group(key_x)
      id_y <- if (is.na(id_x)) {
        NA_integer_
      } else if (length(x) >= 1024L && length(x) == length(y) && identical(x, y)) {
        id_x
      } else {
        key_y <- if (is.object(y)) y else as.double(unname(y))
        find_group(key_y)
      }
      if (!is.na(id_x) && !is.na(id_y)) {
        entry <- if (dense_index) {
          index[[id_x + (id_y - 1L) * n_groups]]
        } else get0(paste(id_x, id_y, sep = ":"), envir = index, inherits = FALSE)
        if (!is.null(entry)) {
          for (message in entry[["warnings"]]) warning(message, call. = FALSE)
          return(list(p.value = entry[["p.value"]]))
        }
      }
    }
    result <- tryCatch(do.call(test, c(list(quote(x), quote(y)), args), envir = environment()),
                       error = identity)
    if (inherits(result, "error")) {
      warning("Skipping pairwise comparison: ", conditionMessage(result), call. = FALSE)
      return(list(p.value = NA_real_))
    }
    p <- result[["p.value"]]
    if (!is.numeric(p) || is.complex(p) || length(p) != 1L || !is.finite(p) || p < 0 || p > 1) {
      warning("Skipping pairwise comparison: the test did not return a finite p-value between 0 and 1.", call. = FALSE)
      return(list(p.value = NA_real_))
    }
    result
  }
  environment(callback) <- env
  callback
}

.con_signif_mapping <- function(mapping) {
  force(mapping)
  upper <- if (is.numeric(mapping) && !is.object(mapping)) {
    if (is.null(names(mapping))) -Inf else max(-Inf, mapping, na.rm = TRUE)
  }
  ordered <- if (is.numeric(mapping) && !is.object(mapping) && is.null(dim(mapping)) &&
                 !is.null(names(mapping)) && length(mapping) >= 16L) {
    sort(mapping, method = "radix", na.last = NA)
  }
  function(p) {
    if (!is.finite(p)) return(NA_character_)
    if (is.numeric(mapping)) {
      if (!is.null(upper) && p >= upper) return("NS.")
      if (!is.null(ordered)) return(names(ordered)[[which.max(ordered > p)]])
      label <- names(which.min(mapping[which(mapping > p)]))
      return(if (is.null(label)) "NS." else label)
    }
    if (is.function(mapping)) return(mapping(p))
    if (p < .Machine$double.eps) sprintf("p < %.2e", .Machine$double.eps) else
      as.character(sprintf("%.2g", p))
  }
}

.con_annotation_y <- function(lower, upper, fraction, count = 1L, anchor = upper) {
  if (fraction == 0) return(anchor)
  y <- anchor + (upper - lower) * fraction * count
  if (is.infinite(y) && is.finite(lower) && is.finite(upper) && is.finite(anchor)) {
    # Halve the coordinates before subtracting opposite-sign endpoints.
    y <- 2 * (anchor / 2 + (upper / 2 - lower / 2) * fraction * count)
    if (y == Inf) y <- .Machine$double.xmax
  }
  y
}

.con_stat_layer <- function(stat, annotation) {
  force(stat)
  force(annotation)
  ggplot2::ggproto(NULL, stat,
    parameters = function(extra = FALSE) stat$parameters(extra),
    setup_data = function(data, params) {
      data <- stat$setup_data(data, params)
      data[["group"]] <- as.numeric(data[["x"]])
      data
    },
    compute_panel = function(data, scales, ...) {
      params <- list(...)
      if (!identical(scales$y$get_transformation()$name, "identity")) {
        key <- if (inherits(stat, "StatSignif")) "y_position" else "label.y"
        if (annotation[["auto"]]) {
          shared <- annotation[["shared"]]
          bounds <- if (!is.null(shared)) shared(scales$y)[["data"]] else
            if (annotation[["type"]] == "bar") .con_bar_range(data$y, data$x) else
              range(data$y, finite = TRUE)
          offset <- annotation[["offset"]]
          if (length(offset) > 1L) offset <- offset[as.integer(data$PANEL[1L])]
          y <- .con_annotation_y(bounds[1L], bounds[2L], offset)
          panel_range <- scales$y$range$range
          if (length(panel_range) == 2L) {
            y <- max(y, .con_annotation_y(panel_range[1L], panel_range[2L], offset,
                                         anchor = bounds[2L]))
          }
          params[[key]] <- y
          if (key == "y_position") params[[key]] <- rep(params[[key]], length(params[["comparisons"]]))
        } else if (!is.null(params[[key]])) {
          params[[key]] <- scales$y$transform(params[[key]])
        }
      }
      result <- do.call(stat$compute_panel, c(list(data = data, scales = scales), params))
      if (inherits(stat, "StatSignif") && anyNA(result[["annotation"]])) {
        result <- result[!is.na(result[["annotation"]]), , drop = FALSE]
      }
      result
    }
  )
}

.con_comparison_layer <- function(comparisons, .annotation, ...) {
  cache <- attr(comparisons, ".con_test_cache", exact = TRUE)
  attr(comparisons, ".con_test_cache") <- NULL
  layer <- .con_component(ggpubr::stat_compare_means, comparisons = comparisons, ...)
  layer$stat_params[["test"]] <- .con_cached_test(
    .con_pairwise_test(layer$stat_params[["test"]]), layer$stat_params[["test.args"]], cache)
  layer$stat_params[["map_signif_level"]] <- .con_signif_mapping(layer$stat_params[["map_signif_level"]])
  layer$stat <- .con_stat_layer(layer$stat, .annotation)
  layer
}

.con_global_layer <- function(features, .annotation, ...) {
  force(features)
  layer <- .con_component(ggpubr::stat_compare_means, ...)
  native <- layer$stat
  stable <- ggplot2::ggproto(NULL, native,
    parameters = function(extra = FALSE) native$parameters(extra),
    compute_panel = function(data, scales, ...) {
      params <- list(...)
      if (identical(params[["method"]], "anova")) data$y <- .con_anova_values(data$y)
      do.call(native$compute_panel, c(list(data = data, scales = scales), params))
    })
  original <- .con_stat_layer(stable, .annotation)
  layer$stat <- ggplot2::ggproto(NULL, original,
    parameters = function(extra = FALSE) original$parameters(extra),
    compute_panel = function(data, scales, ...) {
      feature <- features[if (length(features) > 1L) as.integer(data$PANEL[1L]) else 1L]
      bounds <- suppressWarnings(range(data$y, finite = TRUE))
      if (bounds[1L] >= bounds[2L]) {
        cli::cli_warn("Skipping global comparison for {.val {feature}}: the feature is constant.")
        return(data.frame())
      }
      result <- tryCatch(original$compute_panel(data, scales, ...), error = identity)
      if (inherits(result, "error")) {
        cli::cli_warn("Skipping global comparison for {.val {feature}}: {conditionMessage(result)}")
        return(data.frame())
      }
      p <- result[["p"]]
      valid <- if (is.numeric(p) && !is.complex(p) && length(p) == nrow(result)) {
        is.finite(p) & p >= 0 & p <= 1
      } else rep(FALSE, nrow(result))
      if (!all(valid)) {
        cli::cli_warn("Skipping global comparison for {.val {feature}}: the test did not return a finite p-value between 0 and 1.")
      }
      result[valid, , drop = FALSE]
    }
  )
  layer
}

.con_facet_scales <- function(facet, limits) {
  force(facet)
  force(limits)
  ggplot2::ggproto(NULL, facet,
    init_scales = function(layout, x_scale = NULL, y_scale = NULL, params) {
      result <- facet$init_scales(layout, x_scale, y_scale, params)
      if (!length(result$y)) return(result)
      transformation <- y_scale$get_transformation()
      at <- seq_along(result$y)
      features <- if (identical(layout$SCALE_Y, at)) as.character(layout$feature) else
        as.character(layout$feature[match(at, layout$SCALE_Y)])
      for (i in seq_along(result$y)) {
        scale <- result$y[[i]]
        raw_bounds <- limits[[features[[i]]]]
        bounds <- scale$transform(raw_bounds)
        if (.position_scale_decreasing(transformation, raw_bounds)) bounds <- rev(bounds)
        scale$limits <- bounds
        scale$oob <- scales::oob_keep
      }
      result
    }
  )
}

.con_shared_range <- function(values, groups, comparisons, global) {
  force(values)
  force(groups)
  force(comparisons)
  force(global)
  previous <- cached <- NULL
  function(scale) {
    transformation <- scale$get_transformation()
    if (identical(transformation, previous)) return(cached)
    transformed <- scale$transform(values)
    bounds <- if (is.null(groups) && !is.object(transformed)) {
      .con_finite_bounds(transformed)
    } else {
      complete <- !is.object(transformed) && length(transformed) &&
        is.finite(min(transformed)) && is.finite(max(transformed))
      if (!complete) {
        keep <- is.finite(transformed)
        complete <- all(keep)
      }
      observed <- if (complete) transformed else transformed[keep]
      if (is.null(groups)) range(observed) else
        .con_bar_range(observed, if (complete) groups else groups[keep])
    }
    limits <- bounds
    if (comparisons > 0L) {
      limits[2L] <- .con_annotation_y(limits[1L], limits[2L], 0.15, comparisons)
    }
    if (isTRUE(global)) limits[2L] <- .con_annotation_y(limits[1L], limits[2L], 0.1)
    cached <<- list(data = bounds, limits = limits)
    previous <<- transformation
    cached
  }
}

.con_coord <- function(flip, limits, automatic, shared = NULL) {
  force(automatic)
  force(shared)
  coord <- if (isTRUE(flip)) ggplot2::coord_flip(ylim = limits) else
    ggplot2::coord_cartesian(ylim = limits)
  ggplot2::ggproto(NULL, coord,
    setup_panel_params = function(self, scale_x, scale_y, ...) {
      bounds <- self$limits
      transformation <- scale_y$get_transformation()
      if (!is.null(bounds[["y"]]) && !identical(transformation$name, "identity")) {
        if (is.null(shared)) {
          bounds[["y"]][automatic] <- NA_real_
          if (.position_scale_decreasing(transformation, bounds[["y"]])) bounds[["y"]] <- rev(bounds[["y"]])
        } else {
          inverse <- transformation$inverse(shared(scale_y)[["limits"]])
          bounds[["y"]][automatic] <- sort(inverse)[automatic]
          if (inverse[1L] > inverse[2L]) bounds[["y"]] <- rev(bounds[["y"]])
        }
      }
      if (identical(bounds, coord$limits)) return(coord$setup_panel_params(scale_x, scale_y, ...))
      adjusted <- ggplot2::ggproto(NULL, coord, limits = bounds)
      adjusted$setup_panel_params(scale_x, scale_y, ...)
    }
  )
}

.con_mean_sd <- function(x, mult = 1, bounds_only = FALSE) {
  if (is.object(x) || anyNA(x)) x <- x[!is.na(x)]
  n <- length(x)
  plain <- !is.object(x)
  bounds <- if ((n == 2L || n > 32L) && plain && is.finite(x[[1L]]) && x[[1L]] == x[[n]]) {
    if (n == 2L) rep.int(x[[1L]], 2L) else c(min(x), max(x))
  }
  constant <- length(bounds) && bounds[1L] == bounds[2L]
  centre <- if (constant) {
    if (bounds[1L] == 0) 0 else as.double(bounds[1L])
  } else if (plain && n == 1L && !is.complex(x)) {
    as.double(x[[1L]]) + 0
  } else mean(x)
  spread <- if (constant) 0 else if (n > 1L) stats::sd(x) else NaN
  if (!constant && plain && isTRUE(spread == 0) && is.null(bounds)) {
    bounds <- c(min(x), max(x))
  }
  if (!constant && n > 1L && (!is.finite(spread) ||
      (spread == 0 && (if (plain) bounds[1L] != bounds[2L] else any(x != x[1L]))) ||
      (spread > 0 && spread < sqrt(.Machine$double.xmin)))) {
    if (is.null(bounds) && (plain || all(is.finite(x)))) bounds <- c(min(x), max(x))
    if (length(bounds) && all(is.finite(bounds))) {
      midpoint <- bounds[1L] / 2 + bounds[2L] / 2
      shifted <- x - midpoint
      scale <- if (plain) max(abs(bounds - midpoint)) else if (is.object(shifted)) {
        max(abs(shifted))
      } else max(abs(c(min(shifted), max(shifted))))
      if (scale > 0) spread <- stats::sd(shifted / scale) * scale
    }
  }
  ymin <- centre - mult * spread
  ymax <- centre + mult * spread
  if (bounds_only) return(c(ymin, ymax))
  data.frame(y = centre, ymin = ymin, ymax = ymax)
}

.con_bar_range <- function(values, groups) {
  ordinary_factor <- identical(class(groups), "factor") ||
    identical(class(groups), c("ordered", "factor"))
  if (!is.object(values) && is.numeric(values) && !is.complex(values) && length(values) >= 1024L &&
      is.finite(values[[1L]]) && isTRUE(values[[1L]] == values[[length(values)]] &&
                                        min(values) == max(values))) {
    return(range(c(0, values[[1L]])))
  }
  # A one-observation group has no SD interval; the observed values suffice.
  plain_levels <- ordinary_factor && !anyNA(levels(groups))
  if (!is.object(values) && plain_levels && nlevels(groups) >= length(groups) &&
      ((length(groups) >= 1024L && {
        codes <- unclass(groups)
        isFALSE(is.unsorted(codes, strictly = TRUE)) ||
          (isTRUE(codes[[1L]] > codes[[length(codes)]]) &&
           isFALSE(is.unsorted(-codes, strictly = TRUE)))
      }) || !anyDuplicated(groups))) {
    return(range(c(0, suppressWarnings(.con_finite_bounds(values))), finite = TRUE))
  }
  if (identical(class(groups), c("mapped_discrete", "numeric"))) groups <- unclass(groups)
  ordered_keys <- is.numeric(groups) || (is.character(groups) && length(groups) >= 1024L)
  if (!is.object(values) && !is.object(groups) && ordered_keys &&
      (isFALSE(is.unsorted(groups, strictly = TRUE)) ||
       (is.numeric(groups) && length(groups) >= 1024L &&
        isTRUE(groups[[1L]] > groups[[length(groups)]]) &&
        isFALSE(is.unsorted(-groups, strictly = TRUE))))) {
    return(range(c(0, suppressWarnings(.con_finite_bounds(values))), finite = TRUE))
  }
  partitions <- if (plain_levels) {
    missing <- anyNA(groups)
    codes <- if (!missing && length(groups) >= 1024L) unclass(groups)
    one_group <- !missing && (nlevels(groups) == 1L ||
      (length(codes) && codes[[1L]] == codes[[length(codes)]] && min(codes) == max(codes)))
    if (one_group) {
      list(values)
    } else if (length(codes) && "vec_run_sizes" %in% getNamespaceExports("vctrs") &&
               (isFALSE(is.unsorted(codes)) ||
                (isTRUE(codes[[1L]] > codes[[length(codes)]]) &&
                 isFALSE(is.unsorted(-codes[seq.int(1L, length(codes), length.out = 32L)])) &&
                 isFALSE(is.unsorted(-codes))))) {
      sizes <- getExportedValue("vctrs", "vec_run_sizes")(codes)
      end <- cumsum(sizes)
      Map(function(first, last) values[seq.int(first, last)], end - sizes + 1L, end)
    } else if (!missing && nlevels(groups) <= length(groups)) {
      by_group <- split(values, groups)
      observed <- lengths(by_group) > 0L
      if (all(observed)) by_group else by_group[observed]
    } else split(values, if (missing) addNA(groups) else groups, drop = TRUE)
  } else if (is.logical(groups) && !is.object(groups) && is.null(dim(groups)) && length(groups) >= 1024L) {
    if (anyNA(groups)) {
      split(values, match(groups, c(FALSE, TRUE, NA)))
    } else if (groups[[1L]] == groups[[length(groups)]] && (if (groups[[1L]]) all(groups) else !any(groups))) {
      list(values)
    } else list(values[groups], values[!groups])
  } else if (!is.object(groups) && is.numeric(groups) && length(groups) >= 1024L &&
             isTRUE(groups[[1L]] == groups[[length(groups)]] && min(groups) == max(groups))) {
    list(values)
  } else if (!is.object(values) && !is.object(groups) && is.numeric(groups) &&
             length(groups) >= 1024L && .pal_use_unique(groups) &&
             "vec_run_sizes" %in% getNamespaceExports("vctrs") &&
             (isFALSE(is.unsorted(groups)) ||
              (isTRUE(groups[[1L]] > groups[[length(groups)]]) && isFALSE(is.unsorted(-groups))))) {
    sizes <- getExportedValue("vctrs", "vec_run_sizes")(groups)
    end <- cumsum(sizes)
    Map(function(first, last) values[seq.int(first, last)], end - sizes + 1L, end)
  } else if (!is.object(groups) && is.character(groups) && length(groups) >= 1024L &&
             identical(groups[[1L]], groups[[length(groups)]]) &&
             grepl("^[ -~]*$", groups[[1L]], useBytes = TRUE) &&
             isTRUE(all(groups == groups[[1L]]))) {
    list(values)
  } else if (!is.object(groups) && typeof(groups) %in% c("character", "logical", "integer", "double")) {
    ids <- vctrs::vec_group_id(groups)
    n_keys <- attr(ids, "n")
    if (n_keys == length(ids) && !is.object(values)) {
      return(range(c(0, suppressWarnings(.con_finite_bounds(values))), finite = TRUE))
    }
    if (n_keys == 1L) list(values) else split(values, as.integer(ids))
  } else {
    split(values, match(groups, unique(groups)))
  }
  if (!is.object(values)) {
    multiple <- lengths(partitions) > 1L
    if (!any(multiple)) {
      return(range(c(0, suppressWarnings(.con_finite_bounds(values))), finite = TRUE))
    }
    if (!all(multiple)) partitions <- partitions[multiple]
  }
  intervals <- vapply(partitions, .con_mean_sd, numeric(2),
                      bounds_only = TRUE, USE.NAMES = FALSE)
  observed_range <- if (!is.object(values)) suppressWarnings(.con_finite_bounds(values)) else values
  range(c(0, observed_range, intervals), finite = TRUE)
}

.con_base_plot <- function(data) {
  force(data)
  ggplot2::ggplot(data, ggplot2::aes(
    x = .data[["group.by"]], y = .data[["value"]], fill = .data[["fill.by"]]
  ))
}

.con_dot_mapping <- function() {
  ggplot2::aes(x = .data[["group.by"]], y = .data[["bins"]],
               fill = .data[["fill.by"]], size = .data[["n"]])
}

.con_component <- function(.constructor, ...) {
  force(.constructor)
  params <- list(...)
  args <- lapply(seq_along(params), function(i) call("[[", quote(params), i))
  names(args) <- names(params)
  # Layers keep their constructor's call environment; give it only these values.
  eval(as.call(c(list(quote(.constructor)), args)),
       list2env(list(.constructor = .constructor, params = params), parent = baseenv()))
}


#' Build a single feature plot
#' @noRd
.plt_con_single <- function(data, feature, group.by, bg.by,
                             type, fill.by, colors, alpha, dot_breaks,
                             add_box, box_color, box_width,
                             add_point, pt.color, pt.size, pt.alpha,
                             jitter.width, jitter.height,
                             add_trend, trend_color, trend_linewidth,
                             trend_ptsize,
                             comparisons, ref_group, pairwise_method,
                             multiplegroup_comparisons, multiple_method,
                             sig_label, sig_labelsize, comparison_count,
                              y.min, y.max, auto_y_min, auto_y_max, shared_range, y.nbreaks, flip,
                             title, subtitle, xlab, ylab, fill_title,
                             legend.position, legend.direction,
                             aspect.ratio, base_size,
                             bg_palette, bg_alpha, seed) {

  dat <- data.frame(
    value    = data[[feature]],
    group.by = data[[group.by]],
    stringsAsFactors = FALSE
  )
  group_levels <- levels(data[[group.by]])
  group_attrs <- names(attributes(dat[["group.by"]]))
  if (!identical(class(dat[["group.by"]]), "factor") || anyNA(group_levels) ||
      any(!group_attrs %in% c("levels", "class", "names"))) {
    dat[["group.by"]] <- factor(dat[["group.by"]], levels = group_levels)
  }

  if (fill.by == "group") {
    dat[["fill.by"]] <- dat[["group.by"]]
  } else {
    dat[["fill.by"]] <- factor(feature, levels = names(colors))
  }

  # Remove nonfinite values only when the outcome needs filtering.
  outcome <- dat[["value"]]
  if (is.object(outcome) || (length(outcome) && (!is.finite(min(outcome)) || !is.finite(max(outcome))))) {
    finite <- is.finite(outcome)
    if (!all(finite)) dat <- dat[finite, , drop = FALSE]
  }
  if (nrow(dat) == 0) {
    cli::cli_warn("No finite values for {.val {feature}}. Skipping.")
    return(NULL)
  }

  # --- Y limits ---------------------------------------------------------------
  values <- dat[["value"]]
  if (type == "dot") dat[["bins"]] <- .con_dot_bins(values, dot_breaks[[feature]])
  auto_values <- if (type == "bar") .con_bar_range(values, dat[["group.by"]]) else
    if (type == "dot") c(values, dat[["bins"]]) else values
  if (is.character(y.min) && is.character(y.max)) {
    limit_quantiles <- .con_quantile_limits(values, c(y.min, y.max))
    y_min_use <- limit_quantiles[1L]
    y_max_use <- limit_quantiles[2L]
  } else {
    y_max_use <- .resolve_y_limit(y.max, if (is.null(y.max)) auto_values else values, "max")
    y_min_use <- .resolve_y_limit(y.min, if (is.null(y.min)) auto_values else values, "min")
  }

  # --- Base ggplot ------------------------------------------------------------
  p <- .con_base_plot(dat)

  # --- Background bands -------------------------------------------------------
  if (!is.null(bg.by) && type != "dot") {
    bg_layer <- .con_component(.build_bg_layer, data[, unique(c(group.by, bg.by)), drop = FALSE],
                               group.by, bg.by, bg_alpha, bg_palette,
                               axis_levels = c(levels(dat[["group.by"]]), if (anyNA(dat[["group.by"]])) NA_character_))
    if (!is.null(bg_layer)) {
      p <- p + bg_layer
    }
  }

  # --- Type-specific geom -----------------------------------------------------
  if (type == "violin") {
    # Density needs two observations; other layers keep every finite row.
    violin_data <- dat
    groups <- dat[["group.by"]]
    small_groups <- if (nrow(dat) < 2L || nlevels(groups) != 1L || anyNA(groups)) {
      grp_counts <- table(groups, useNA = "ifany")
      names(grp_counts[grp_counts > 0 & grp_counts < 2])
    }
    if (length(small_groups) > 0) {
      cli::cli_warn(
        "Omitted violin density for {length(small_groups)} group{?s} with < 2 obs: {.val {small_groups}}"
      )
      violin_data <- dat[!dat[["group.by"]] %in% small_groups, , drop = FALSE]
    }
    if (nrow(violin_data)) {
      p <- p + .con_component(ggplot2::geom_violin,
        data = violin_data, scale = "width", trim = TRUE, alpha = alpha,
        position = .con_component(ggplot2::position_dodge)
      )
    }
  } else if (type == "box") {
    p <- p +
      .con_component(ggplot2::geom_boxplot,
        position = .con_component(ggplot2::position_dodge, width = 0.9),
        color = "black", width = 0.8, alpha = alpha,
        outlier.shape = NA
      ) +
      .con_component(ggplot2::stat_summary,
        fun = stats::median, geom = "point",
        position = .con_component(ggplot2::position_dodge, width = 0.9),
        color = "black", fill = "white", size = 1.5, shape = 21
      )
  } else if (type == "bar") {
    p <- p +
      .con_component(ggplot2::geom_hline, yintercept = 0, linetype = 2) +
      .con_component(ggplot2::stat_summary,
        fun = mean, geom = "col",
        position = .con_component(ggplot2::position_dodge, width = 0.9),
        width = 0.8, color = "black", alpha = alpha
      ) +
      .con_component(ggplot2::stat_summary,
        fun.data = .con_mean_sd, fun.args = list(mult = 1),
        geom = "errorbar",
        position = .con_component(ggplot2::position_dodge, width = 0.9),
        width = 0.2, color = "black"
      )
  } else if (type == "dot") {
    # Pre-aggregate counts to avoid stat_sum issues
    dot_df <- .con_dot_counts(dat, c("group.by", "fill.by", "bins"))

    p <- .con_base_plot(dat) +
      .con_component(ggplot2::geom_point,
        data = dot_df,
        .con_dot_mapping(),
        shape = 21, alpha = alpha, inherit.aes = FALSE,
        position = .con_component(ggplot2::position_dodge, width = 0.9)
      ) +
      ggplot2::scale_size_area(name = "Count", max_size = 6, n.breaks = 4) +
      .con_component(ggplot2::guides,
        size = .con_component(ggplot2::guide_legend,
          override.aes = list(fill = "grey30", shape = 21), order = 2
        )
      )
    if (!is.null(bg.by)) {
      bg_layer <- .con_component(.build_bg_layer, data[, unique(c(group.by, bg.by)), drop = FALSE],
                                 group.by, bg.by, bg_alpha, bg_palette,
                                 axis_levels = c(levels(dat[["group.by"]]), if (anyNA(dat[["group.by"]])) NA_character_))
      if (!is.null(bg_layer)) {
        p$layers <- c(list(bg_layer), p$layers)
      }
    }
  }

  # --- Overlay: add_box -------------------------------------------------------
  if (isTRUE(add_box) && type != "box") {
    p <- p +
      .con_component(ggplot2::geom_boxplot,
        position = .con_component(ggplot2::position_dodge, width = 0.9),
        color = box_color, fill = box_color,
        width = box_width, outlier.shape = NA, show.legend = FALSE
      ) +
      .con_component(ggplot2::stat_summary,
        fun = stats::median, geom = "point",
        position = .con_component(ggplot2::position_dodge, width = 0.9),
        color = "black", fill = "white", size = 1.5, shape = 21
      )
  }

  # --- Overlay: add_point -----------------------------------------------------
  if (isTRUE(add_point)) {
    p <- p + .con_component(ggplot2::geom_point,
      inherit.aes = TRUE,
      color = pt.color, size = pt.size, alpha = pt.alpha,
      position = .con_component(ggplot2::position_jitterdodge,
        jitter.width = jitter.width, jitter.height = jitter.height,
        dodge.width = 0.9, seed = seed
      ),
      show.legend = FALSE
    )
  }

  # --- Overlay: add_trend -----------------------------------------------------
  if (isTRUE(add_trend) && type %in% c("violin", "box", "bar")) {
    trend_fun <- if (type == "bar") mean else stats::median
    p <- p +
      .con_component(ggplot2::stat_summary,
        fun = trend_fun, geom = "line",
        group = 1,
        color = trend_color, linewidth = trend_linewidth
      ) +
      .con_component(ggplot2::stat_summary,
        fun = trend_fun, geom = "point",
        group = 1,
        color = "black", fill = "white", size = trend_ptsize, shape = 21
      )
  }

  # --- Statistical comparisons ------------------------------------------------
  comparisons <- .con_comparisons(comparisons, dat[["group.by"]], feature, values, pairwise_method)
  comparison_count <- comparison_count %||% length(comparisons)
  annotation_y_max <- y_max_use
  if (length(comparisons)) {
    p <- p + .con_comparison_layer(
      comparisons = comparisons,
      .annotation = list(type = type, auto = auto_y_max, offset = 0, shared = shared_range),
      ref.group = ref_group,
      method = pairwise_method,
      label = sig_label,
      label.y = annotation_y_max,
      size = sig_labelsize,
      step.increase = 0.1,
      tip.length = 0.03,
      vjust = 0
    )
  }
  if (comparison_count > 0L) {
    annotation_y_max <- .con_annotation_y(y_min_use, annotation_y_max, 0.15, comparison_count)
  }

  if (isTRUE(multiplegroup_comparisons)) {
    p <- p + .con_component(.con_global_layer, features = feature,
      .annotation = list(type = type, auto = auto_y_max, offset = 0.15 * comparison_count,
                         shared = shared_range),
      method = multiple_method,
      label = sig_label,
      label.y = annotation_y_max,
      size = sig_labelsize,
      vjust = 1.2, hjust = if (isTRUE(flip)) 1 else 0
    )
    annotation_y_max <- .con_annotation_y(y_min_use, annotation_y_max, 0.1)
  }
  if (isTRUE(auto_y_max)) y_max_use <- annotation_y_max

  # --- Coordinates & scales ---------------------------------------------------
  p <- p + .con_coord(flip, c(y_min_use, y_max_use), c(auto_y_min, auto_y_max), shared_range)

  p <- p + ggplot2::scale_y_continuous(n.breaks = y.nbreaks)

  # --- Fill scale -------------------------------------------------------------
  p <- p +
    ggplot2::scale_fill_manual(values = colors, drop = FALSE) +
    .con_component(ggplot2::guides,
      fill = .con_component(ggplot2::guide_legend,
        title.hjust = 0, order = 1,
        override.aes = list(alpha = 1)
      )
    )

  # --- X axis -----------------------------------------------------------------
  p <- p + ggplot2::scale_x_discrete(drop = FALSE)

  # --- Theme ------------------------------------------------------------------
  p <- p +
    theme_my(base_size = base_size) +
    ggplot2::theme(
      legend.position  = legend.position,
      legend.direction = legend.direction,
      aspect.ratio     = aspect.ratio,
      panel.grid.major.y = ggplot2::element_line(
        color = "grey", linetype = 2, linewidth = 0.3
      )
    )

  # --- Labs -------------------------------------------------------------------
  p <- p + ggplot2::labs(
    title = title, subtitle = subtitle, x = xlab, y = ylab, fill = fill_title
  )

  p
}


#' Build stacked (faceted) plot for multiple features
#' @noRd
.plt_con_stacked <- function(data, stat.by, group.by, bg.by,
                              type, fill.by, colors, alpha, dot_breaks,
                              add_box, box_color, box_width,
                              add_point, pt.color, pt.size, pt.alpha,
                              jitter.width, jitter.height,
                              add_trend, trend_color, trend_linewidth,
                              trend_ptsize,
                              comparisons, ref_group, pairwise_method,
                              multiplegroup_comparisons, multiple_method,
                              sig_label, sig_labelsize,
                              y.min, y.max, y.nbreaks, same.y.lims, flip,
                              title, subtitle, xlab, ylab, fill_title,
                              legend.position, legend.direction,
                              aspect.ratio, base_size,
                              bg_palette, bg_alpha, seed) {

  # Reshape only the rows used by the continuous layers.
  n <- nrow(data)
  features <- data[stat.by]
  rows <- lapply(features, function(value) {
    if (!is.object(value) && is.finite(min(value)) && is.finite(max(value))) return(NULL)
    finite <- is.finite(value)
    if (all(finite)) NULL else which(finite)
  })
  selected <- lengths(rows)
  selected[vapply(rows, is.null, logical(1))] <- n
  groups <- data[[group.by]]
  complete <- all(selected == n)
  plain <- (identical(class(groups), "factor") || identical(class(groups), c("ordered", "factor"))) &&
    identical(names(attributes(groups)), c("levels", "class")) &&
    all(vapply(features, function(x) {
      is.null(attributes(x)) && (is.integer(x) || is.double(x))
    }, logical(1)))
  if (plain && (complete || all(selected > 0L))) {
    values <- if (complete) features else Map(function(value, at) {
      if (is.null(at)) value else value[at]
    }, features, rows)
    group_codes <- if (complete) rep(groups, times = length(stat.by)) else {
      raw <- as.integer(groups)
      parts <- lapply(rows, function(at) if (is.null(at)) raw else raw[at])
      structure(unlist(parts, use.names = FALSE), levels = levels(groups), class = class(groups))
    }
    dat_long <- data.frame(
      value = unlist(values, use.names = FALSE),
      group.by = group_codes,
      feature = structure(rep.int(seq_along(stat.by), selected), levels = stat.by, class = "factor")
    )
  } else {
    dat_long <- do.call(rbind, lapply(seq_along(stat.by), function(i) {
      value <- features[[i]]
      group <- groups
      if (selected[i] < n) {
        value <- value[rows[[i]]]
        group <- group[rows[[i]]]
      }
      data.frame(value = value, group.by = group,
                 feature = structure(rep.int(i, length(value)), levels = stat.by, class = "factor"),
                 stringsAsFactors = FALSE)
    }))
  }
  if (!complete) {
    rownames(dat_long) <- unlist(lapply(seq_along(rows), function(i) {
      (i - 1L) * n + (rows[[i]] %||% seq_len(n))
    }))
  }
  group_levels <- levels(data[[group.by]])
  group_attrs <- names(attributes(dat_long[["group.by"]]))
  if (!identical(class(dat_long[["group.by"]]), "factor") ||
      !identical(levels(dat_long[["group.by"]]), group_levels) || anyNA(group_levels) ||
      any(!group_attrs %in% c("levels", "class", "names"))) {
    dat_long[["group.by"]] <- factor(dat_long[["group.by"]], levels = group_levels)
  }

  if (fill.by == "group") {
    dat_long[["fill.by"]] <- dat_long[["group.by"]]
  } else {
    dat_long[["fill.by"]] <- dat_long[["feature"]]
  }

  # Resolve quantile bounds once, for both scales and annotations.
  values <- dat_long[["value"]]
  auto_bounds <- c(is.null(y.min), is.null(y.max))
  axis_limits <- feature_limits <- NULL
  if (!isTRUE(same.y.lims) && (is.character(y.min) || is.character(y.max))) {
    requested <- list(y.min, y.max)
    is_quantile <- vapply(requested, is.character, logical(1L))
    quantiles <- unlist(requested[is_quantile], use.names = FALSE)
    fixed <- vapply(requested, function(bound) {
      if (is.numeric(bound)) bound else NA_real_
    }, numeric(1L))
    feature_limits <- lapply(split(values, dat_long[["feature"]]), function(v) {
      limits <- fixed
      limits[is_quantile] <- .con_quantile_limits(v, quantiles)
      limits
    })
  } else if (isTRUE(same.y.lims) && is.character(y.min) && is.character(y.max)) {
    axis_limits <- .con_quantile_limits(values, c(y.min, y.max))
  } else if (!all(auto_bounds)) {
    axis_limits <- c(if (auto_bounds[1L]) NA_real_ else .resolve_y_limit(y.min, values, "min"),
                     if (auto_bounds[2L]) NA_real_ else .resolve_y_limit(y.max, values, "max"))
  }

  p <- .con_base_plot(dat_long)

  if (!is.null(bg.by)) {
    bg_layer <- .con_component(.build_bg_layer, data[, unique(c(group.by, bg.by)), drop = FALSE],
                               group.by, bg.by, bg_alpha, bg_palette,
                               axis_levels = c(levels(dat_long[["group.by"]]), if (anyNA(dat_long[["group.by"]])) NA_character_))
    if (!is.null(bg_layer)) p <- p + bg_layer
  }

  # --- Type-specific geom ---
  if (type == "violin") {
    groups <- vctrs::vec_group_id(dat_long[c("feature", "group.by")])
    counts <- tabulate(groups, nbins = attr(groups, "n"))
    eligible <- counts >= 2L
    all_eligible <- all(eligible)
    if (!all_eligible) {
      omitted <- sum(!eligible)
      cli::cli_warn("Omitted violin density for {omitted} feature-group combination{?s} with < 2 obs.")
    }
    if (any(eligible)) {
      p <- p + .con_component(ggplot2::geom_violin,
        data = if (all_eligible) dat_long else dat_long[eligible[groups], , drop = FALSE],
        scale = "width", trim = TRUE, alpha = alpha,
        position = .con_component(ggplot2::position_dodge)
      )
    }
  } else if (type == "box") {
    p <- p +
      .con_component(ggplot2::geom_boxplot,
        position = .con_component(ggplot2::position_dodge, width = 0.9),
        color = "black", width = 0.8, alpha = alpha,
        outlier.shape = NA
      ) +
      .con_component(ggplot2::stat_summary,
        fun = stats::median, geom = "point",
        position = .con_component(ggplot2::position_dodge, width = 0.9),
        color = "black", fill = "white", size = 1.5, shape = 21
      )
  } else if (type == "bar") {
    p <- p +
      .con_component(ggplot2::geom_hline, yintercept = 0, linetype = 2) +
      .con_component(ggplot2::stat_summary,
        fun = mean, geom = "col",
        position = .con_component(ggplot2::position_dodge, width = 0.9),
        width = 0.8, color = "black", alpha = alpha
      ) +
      .con_component(ggplot2::stat_summary,
        fun.data = .con_mean_sd, fun.args = list(mult = 1),
        geom = "errorbar",
        position = .con_component(ggplot2::position_dodge, width = 0.9),
        width = 0.2, color = "black"
      )
  } else if (type == "dot") {
    bins <- numeric(nrow(dat_long))
    # Reshaping preserves contiguous feature blocks, including empty blocks.
    end <- cumsum(as.double(selected))
    values <- dat_long[["value"]]
    for (i in which(selected > 0L)) {
      at <- seq.int(end[i] - selected[i] + 1, end[i])
      bins[at] <- .con_dot_bins(values[at], dot_breaks[[stat.by[i]]])
    }
    dat_long[["bins"]] <- bins
    dot_df <- .con_dot_counts(dat_long, c("group.by", "fill.by", "feature", "bins"))
    dot_df[["feature"]] <- factor(dot_df[["feature"]], levels = stat.by)
    p <- p +
      .con_component(ggplot2::geom_point,
        data = dot_df,
        .con_dot_mapping(),
        shape = 21, alpha = alpha, inherit.aes = FALSE,
        position = .con_component(ggplot2::position_dodge, width = 0.9)
      ) +
      ggplot2::scale_size_area(name = "Count", max_size = 6, n.breaks = 4) +
      .con_component(ggplot2::guides,
        size = .con_component(ggplot2::guide_legend,
          override.aes = list(fill = "grey30", shape = 21), order = 2
        )
      )
  }

  # --- Overlays ---
  if (isTRUE(add_box) && type %in% c("violin", "bar")) {
    p <- p +
      .con_component(ggplot2::geom_boxplot,
        position = .con_component(ggplot2::position_dodge, width = 0.9),
        color = box_color, fill = box_color,
        width = box_width, outlier.shape = NA, show.legend = FALSE
      ) +
      .con_component(ggplot2::stat_summary,
        fun = stats::median, geom = "point",
        position = .con_component(ggplot2::position_dodge, width = 0.9),
        color = "black", fill = "white", size = 1.5, shape = 21
      )
  }

  if (isTRUE(add_point)) {
    p <- p + .con_component(ggplot2::geom_point,
      inherit.aes = TRUE,
      color = pt.color, size = pt.size %||% 0.3, alpha = pt.alpha,
      position = .con_component(ggplot2::position_jitterdodge,
        jitter.width = jitter.width, jitter.height = jitter.height,
        dodge.width = 0.9, seed = seed
      ),
      show.legend = FALSE
    )
  }

  if (isTRUE(add_trend) && type %in% c("violin", "box", "bar")) {
    trend_fun <- if (type == "bar") mean else stats::median
    p <- p +
      .con_component(ggplot2::stat_summary,
        fun = trend_fun, geom = "line",
        group = 1,
        color = trend_color, linewidth = trend_linewidth
      ) +
      .con_component(ggplot2::stat_summary,
        fun = trend_fun, geom = "point",
        group = 1,
        color = "black", fill = "white", size = trend_ptsize, shape = 21
      )
  }

  bar_data <- bar_ranges <- NULL
  if (type == "bar" && (length(comparisons) || isTRUE(multiplegroup_comparisons))) {
    bar_data <- split(dat_long, dat_long[["feature"]], drop = TRUE)
    bar_ranges <- vapply(names(bar_data), function(feature) {
      d <- bar_data[[feature]]
      v <- d[["value"]]
      limits <- if (isTRUE(same.y.lims)) axis_limits else feature_limits[[feature]]
      if (!is.null(limits)) {
        if (any(auto_bounds)) {
          limits[auto_bounds] <- .con_bar_range(v, d[["group.by"]])[auto_bounds]
        }
        return(limits)
      }
      bounds <- .con_bar_range(v, d[["group.by"]])
      c(.resolve_y_limit(y.min, if (is.null(y.min)) bounds else v, "min"),
        .resolve_y_limit(y.max, if (is.null(y.max)) bounds else v, "max"))
    }, numeric(2))
    if (isTRUE(same.y.lims)) {
      bar_ranges[1L, ] <- if (auto_bounds[1L]) min(bar_ranges[1L, ]) else axis_limits[1L]
      bar_ranges[2L, ] <- if (auto_bounds[2L]) max(bar_ranges[2L, ]) else axis_limits[2L]
    }
  }
  comparison_counts <- integer(length(stat.by))

  # Facets partition the test data, so each feature is tested independently.
  if (length(comparisons)) {
    feature_rows <- if (is.null(bar_data)) {
      split(seq_len(nrow(dat_long)), dat_long[["feature"]], drop = TRUE)
    }
    comparison_sets <- lapply(stat.by, function(f) {
      if (is.null(bar_data)) {
        at <- feature_rows[[f]]
        groups <- dat_long[["group.by"]][at]
        values <- dat_long[["value"]][at]
      } else {
        groups <- bar_data[[f]][["group.by"]]
        values <- bar_data[[f]][["value"]]
      }
      .con_comparisons(comparisons, groups, f, values, pairwise_method)
    })
    comparison_counts <- lengths(comparison_sets)
    if (type != "bar" && all(vapply(comparison_sets, function(pairs) {
      attr(pairs, ".con_test_cache") <- NULL
      identical(pairs, comparisons)
    }, logical(1)))) {
      cache <- unlist(lapply(comparison_sets, attr, which = ".con_test_cache", exact = TRUE),
                        recursive = FALSE, use.names = FALSE)
      comparison_sets <- comparison_sets[1L]
      attr(comparison_sets[[1L]], ".con_test_cache") <- cache
      comparison_data <- list(NULL)
    } else {
      comparison_data <- bar_data %||% lapply(feature_rows, function(at) {
        dat_long[at, , drop = FALSE]
      })
    }
    for (i in seq_along(comparison_sets)) {
      if (!length(comparison_sets[[i]])) next
      p <- p + .con_comparison_layer(
        data = comparison_data[[i]], comparisons = comparison_sets[[i]], ref.group = ref_group,
        .annotation = list(type = type, auto = is.null(y.max), offset = 0),
        method = pairwise_method, label = sig_label, size = sig_labelsize,
        label.y = if (type == "bar") bar_ranges[2L, i] else NULL,
        step.increase = 0.1, tip.length = 0.03, vjust = 0
      )
    }
  }
  if (isTRUE(multiplegroup_comparisons)) {
    global_data <- if (type == "bar") bar_data else list(NULL)
    for (i in seq_along(global_data)) {
      global_y <- if (type == "bar") {
        .con_annotation_y(bar_ranges[1L, i], bar_ranges[2L, i], 0.15, comparison_counts[i] + 1L)
      } else NULL
      p <- p + .con_component(.con_global_layer,
        features = if (type == "bar") stat.by[i] else stat.by,
        .annotation = list(type = type, auto = is.null(y.max),
          offset = 0.15 * (if (type == "bar") comparison_counts[i] + 1L else comparison_counts)),
        data = global_data[[i]], label.y = global_y,
        method = multiple_method, label = sig_label, size = sig_labelsize,
        vjust = 1.2, hjust = if (isTRUE(flip)) 1 else 0
      )
    }
  }

  # --- Facet by feature ---
  facet_scales <- if (isTRUE(same.y.lims)) "fixed" else if (isTRUE(flip)) "free_x" else "free_y"
  if (length(feature_limits) && isTRUE(flip)) facet_scales <- "free"
  if (isTRUE(flip)) {
    p <- p +
      ggplot2::facet_wrap(stats::as.formula("~feature", env = baseenv()), nrow = 1,
                          scales = facet_scales) +
      .con_coord(TRUE, axis_limits, auto_bounds)
  } else {
    p <- p +
      ggplot2::facet_grid(stats::as.formula("feature ~ .", env = baseenv()),
                          scales = facet_scales) +
      .con_coord(FALSE, axis_limits, auto_bounds)
  }

  # --- Scales ---
  p <- p +
    ggplot2::scale_y_continuous(
      breaks = scales::breaks_pretty(n = y.nbreaks)
    ) +
    ggplot2::scale_fill_manual(values = colors, drop = FALSE) +
    ggplot2::scale_x_discrete(drop = FALSE)
  if (length(feature_limits)) {
    p$facet <- .con_facet_scales(p$facet, feature_limits)
  }

  # --- Theme ---
  p <- p +
    theme_my(base_size = base_size) +
    ggplot2::theme(
      legend.position  = legend.position,
      legend.direction = legend.direction,
      aspect.ratio     = aspect.ratio,
      strip.text.y     = ggplot2::element_text(angle = 0),
      panel.spacing.y = if (!isTRUE(same.y.lims) && !isTRUE(flip)) grid::unit(base_size, "pt") else NULL,
      panel.grid.major.y = ggplot2::element_line(
        color = "grey", linetype = 2, linewidth = 0.3
      )
    )

  p <- p + ggplot2::labs(
    title = title, subtitle = subtitle, x = xlab, y = ylab, fill = fill_title
  )

  p
}
