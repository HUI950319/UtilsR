# =============================================================================
# PlotScatter3.R -- Paired scatter plot with rotated histogram inset
# =============================================================================

#' Paired Scatter Plot with Rotated Histogram Inset
#'
#' Create a paired scatter plot with a rotated (-45 degree) difference histogram
#' inset in the upper-right corner. Suitable for Control vs Treatment paired
#' comparisons. Inspired by Cell journal figure style.
#'
#' For single-group scatter with marginal boxplots, see
#' \code{\link{PlotScatter1}()}.
#' For dual-group scatter with marginal boxplots, see
#' \code{\link{PlotScatter2}()}.
#'
#' Integer measurements are promoted to double precision before calculating
#' differences and paired tests. The histogram shows \code{y - x}; its median
#' uses all non-missing differences. Nonzero medians that would round to zero
#' are displayed in scientific notation. Explicit axis limits trim displayed data
#' without changing the paired test or median. ggplot2 can warn when limits
#' exclude observations or the median annotation.
#' Numeric coordinates and statistics are preserved when \code{group} also
#' names an axis column. A column named \code{.data} is supported in any role.
#'
#' @param data A data.frame containing x (control), y (treatment), and group columns.
#' @param x Column name for control values (X axis). Default \code{"Control"}.
#' @param y Column name for treatment values (Y axis). Default \code{"Treat"}.
#' @param group Column name for significance grouping (must have 2 levels).
#'   Default \code{"group"}.
#' @param group_levels Character vector of length 2: \code{c(insignificant,
#'   significant)}. \code{NULL} auto-detects from data.
#' @param highlight_color Colour for the significant group. Default
#'   \code{"#f71d53"}.
#' @param insig_border Border colour for insignificant points. Default
#'   \code{NULL} (same as \code{highlight_color}).
#' @param point_shape Point shape code. Default 21 (filled circle).
#' @param point_size Point size. Default 3.
#' @param point_stroke Point border width. Default 0.8.
#' @param xlab X axis label. Default \code{"Control"}.
#' @param ylab Y axis label. Default \code{"Treat"}.
#' @param axis_limits Two distinct finite values for the scatter axis range. Default
#'   \code{NULL} (auto: symmetric range from data).
#' @param axis_breaks Numeric vector for axis tick positions. Default
#'   \code{NULL} (auto via \code{pretty()}).
#' @param show_refline Whether to show reference lines (x=0, y=0, y=x).
#'   Default \code{TRUE}.
#' @param test_method Paired test method: \code{"wilcox"}, \code{"t.test"}, or
#'   \code{"none"}. Uses finite within-pair differences. Default \code{"wilcox"}.
#' @param p_digits Number of digits for p-value. Default 2.
#' @param p_size Text size for p-value label. Default 4.
#' @param p_x,p_y Single finite coordinates for p-value label. Default \code{NULL} (auto).
#' @param cor_method Correlation of finite pairs: \code{"pearson"}, \code{"spearman"}, \code{"kendall"}, or
#'   \code{"none"}. Default \code{"pearson"}.
#' @param cor_size Text size for correlation label. Default 4.
#' @param cor_x,cor_y Single finite coordinates for correlation label. Default \code{NULL}
#'   (auto).
#' @param hist_bins Number of equally spaced histogram bins across
#'   \code{hist_x_limits}. Default 30.
#' @param hist_x_limits Histogram X axis range. Default \code{NULL} uses a
#'   symmetric range based on finite paired differences, expanded by 20\%.
#'   All-zero differences receive a non-zero range. Explicit limits must
#'   be two finite, strictly increasing values.
#' @param hist_x_breaks Histogram X axis ticks. Default \code{NULL} (auto).
#' @param hist_border Histogram bar border colour. Default \code{NULL} (auto).
#' @param median_label_size Text size for median label. Default 5.
#' @param median_line_yend Height of median vertical line. Default \code{NULL}
#'   (auto).
#' @param inset_left,inset_bottom,inset_right,inset_top Inset boundaries
#'   (patchwork coordinates). Default 0.6, 0.6, 1.1, 1.1.
#' @param inset_angle Rotation angle for inset. Default -45.
#' @param inset_vp_width,inset_vp_height Viewport size for inset. Default
#'   0.85, 0.75.
#' @param theme_use Theme object, zero-argument theme function, or theme name.
#'   Unknown names produce an error. Default
#'   \code{theme_my(border = FALSE, panel.grid = element_blank())}; explicit
#'   \code{NULL} uses \code{ggplot2::theme_classic()}.
#' @param plot_margin Numeric vector of length 4 (top, right, bottom, left)
#'   for main plot margin. Default \code{c(80, 60, 5, 5)}.
#' @param filename Output file path. Default \code{NULL} (no save).
#' @param width Output width in inches. Default 6.
#' @param height Output height in inches. Default 6.5.
#' @param dpi Output resolution. Default 300.
#' @param bg Output background colour. Default \code{"white"}.
#'
#' @return A patchwork object (combined plot).
#'
#' @examples
#' library(ggplot2)
#'
#' # Simulated paired data (Control vs Treatment)
#' set.seed(42)
#' n <- 80
#' ctrl <- rnorm(n, mean = 0, sd = 1)
#' treat <- ctrl + rnorm(n, mean = 0.3, sd = 0.5)
#' sig <- abs(treat - ctrl) > 0.5
#' df <- data.frame(
#'   Control = ctrl,
#'   Treat   = treat,
#'   group   = ifelse(sig, "Significant", "NS")
#' )
#'
#' # Basic usage (auto axis, wilcoxon test, pearson correlation)
#' PlotScatter3(df)
#'
#' # Custom highlight colour and t-test
#' PlotScatter3(df, highlight_color = "#2a5acb", test_method = "t.test")
#'
#' # Spearman correlation, no reference lines
#' PlotScatter3(df, cor_method = "spearman", show_refline = FALSE)
#'
#' @family scatter plots
#' @export
PlotScatter3 <- function(
    data,
    x               = "Control",       # control column name (X axis)
    y               = "Treat",         # treatment column name (Y axis)
    group           = "group",         # grouping column (2 levels)
    group_levels    = NULL,            # c(insignificant, significant)
    highlight_color = "#f71d53",       # colour for significant group
    insig_border    = NULL,            # border colour for insignificant points
    point_shape     = 21,              # point shape (21 = filled circle)
    point_size      = 3,               # point size
    point_stroke    = 0.8,             # point border width
    xlab            = "Control",       # X axis label
    ylab            = "Treat",         # Y axis label
    axis_limits     = NULL,            # X/Y axis range (NULL = auto)
    axis_breaks     = NULL,            # X/Y axis ticks (NULL = auto)
    show_refline    = TRUE,            # show reference lines (x=0, y=0, y=x)
    test_method     = "wilcox",        # paired test: "wilcox"/"t.test"/"none"
    p_digits        = 2,               # p-value digits
    p_size          = 4,               # p-value text size
    p_x             = NULL,            # p-value label X position (NULL = auto)
    p_y             = NULL,            # p-value label Y position (NULL = auto)
    cor_method      = "pearson",       # correlation: "pearson"/"spearman"/"none"
    cor_size        = 4,               # correlation text size
    cor_x           = NULL,            # correlation label X position
    cor_y           = NULL,            # correlation label Y position
    hist_bins       = 30,              # histogram bin count
    hist_x_limits   = NULL,            # histogram X range (NULL = auto)
    hist_x_breaks   = NULL,            # histogram X ticks (NULL = auto)
    hist_border     = NULL,            # histogram bar border colour
    median_label_size = 5,             # median label text size
    median_line_yend  = NULL,          # median line height (NULL = auto)
    inset_left      = 0.6,             # inset left boundary
    inset_bottom    = 0.6,             # inset bottom boundary
    inset_right     = 1.1,             # inset right boundary
    inset_top       = 1.1,             # inset top boundary
    inset_angle     = -45,             # inset rotation angle
    inset_vp_width  = 0.85,            # inset viewport width
    inset_vp_height = 0.75,            # inset viewport height
    theme_use       = theme_my(border = FALSE, panel.grid = ggplot2::element_blank()),
    plot_margin     = c(80, 60, 5, 5), # main plot margin (top, right, bottom, left)
    filename        = NULL,            # output file path (NULL = no save)
    width           = 6,               # output width (inches)
    height          = 6.5,             # output height (inches)
    dpi             = 300,             # output resolution
    bg              = "white"          # output background colour
) {
  if (!is.null(filename)) .check_plot_filename(filename)

  # ---- Validate inputs ----
  if (is.factor(test_method) && is.null(dim(test_method))) {
    test_method <- as.character(test_method)
  }
  if (!is.character(test_method) || !is.null(dim(test_method)) ||
      length(test_method) != 1L || !test_method %in% c("wilcox", "t.test", "none"))
    stop("'test_method' must be 'wilcox', 't.test', or 'none'.", call. = FALSE)
  if (test_method != "none" &&
      (!is.numeric(p_digits) || is.object(p_digits) || !is.null(dim(p_digits)) ||
       length(p_digits) != 1L || !is.finite(p_digits) || p_digits != trunc(p_digits) ||
       p_digits < 1 || p_digits > 22)) {
    stop("'p_digits' must be a single integer between 1 and 22.", call. = FALSE)
  }
  if (!is.character(cor_method) || !is.null(dim(cor_method)) ||
      length(cor_method) != 1L || is.na(cor_method))
    stop("'cor_method' must be a single correlation method or 'none'.", call. = FALSE)
  if (cor_method != "none")
    cor_method <- match.arg(cor_method, c("pearson", "kendall", "spearman"))
  for (arg in c(if (test_method != "none") c("p_x", "p_y"),
                if (cor_method != "none") c("cor_x", "cor_y"))) {
    value <- get(arg)
    if (!is.null(value) && (!is.numeric(value) || is.object(value) ||
        !is.null(dim(value)) || length(value) != 1L || !is.finite(value))) {
      stop("'", arg, "' must be a single finite number or NULL.", call. = FALSE)
    }
  }
  for (arg in c("x", "y", "group")) {
    value <- get(arg)
    if (!is.character(value) || !is.null(dim(value)) || length(value) != 1L ||
        is.na(value) || !nzchar(value))
      stop("'", arg, "' must be a single non-missing column name.", call. = FALSE)
  }
  if (!is.logical(show_refline) || !is.null(dim(show_refline)) ||
      length(show_refline) != 1L || is.na(show_refline))
    stop("'show_refline' must be TRUE or FALSE.", call. = FALSE)
  for (arg in c("point_size", "point_stroke", "median_label_size", "inset_angle",
                "inset_vp_width", "inset_vp_height", if (test_method != "none") "p_size",
                if (cor_method != "none") "cor_size")) {
    value <- get(arg)
    positive <- arg %in% c("inset_vp_width", "inset_vp_height")
    if (!is.numeric(value) || is.object(value) || !is.null(dim(value)) || length(value) != 1L ||
        !is.finite(value) || (arg != "inset_angle" && (value < 0 || (positive && value == 0))))
      stop("'", arg, "' must be a finite scalar in its allowed range.", call. = FALSE)
  }
  if (!is.numeric(hist_bins) || is.object(hist_bins) || !is.null(dim(hist_bins)) ||
      length(hist_bins) != 1L || !is.finite(hist_bins) || hist_bins < 1 ||
      hist_bins != trunc(hist_bins) || hist_bins > .Machine$integer.max)
    stop("'hist_bins' must be a single positive integer.", call. = FALSE)
  if (!is.null(axis_limits) &&
      (!is.numeric(axis_limits) || is.object(axis_limits) || !is.null(dim(axis_limits)) ||
       length(axis_limits) != 2L || any(!is.finite(axis_limits)) ||
       axis_limits[1L] == axis_limits[2L])) {
    stop("'axis_limits' must contain two distinct finite numbers.", call. = FALSE)
  }
  if (!is.null(hist_x_limits) &&
      (!is.numeric(hist_x_limits) || is.object(hist_x_limits) || !is.null(dim(hist_x_limits)) ||
       length(hist_x_limits) != 2L || any(!is.finite(hist_x_limits)) ||
       hist_x_limits[1L] >= hist_x_limits[2L])) {
    stop("'hist_x_limits' must contain two finite, strictly increasing numbers.",
         call. = FALSE)
  }
  data <- as.data.frame(data)
  if (anyNA(names(data)) || any(!nzchar(names(data))) || anyDuplicated(names(data)))
    stop("'data' must have unique, non-missing, non-empty column names.", call. = FALSE)
  for (col in c(x, y, group)) {
    if (!col %in% colnames(data)) {
      stop("Column '", col, "' not found in data.", call. = FALSE)
    }
  }
  for (col in if (x == y) x else c(x, y)) {
    value <- data[[col]]
    if (is.complex(value) || is.list(value) || !is.null(dim(value)))
      stop("Column '", col, "' must contain a real vector.", call. = FALSE)
    if (inherits(value, "haven_labelled_spss")) {
      data[[col]] <- .scatter_axis_values(value)
    }
  }

  # The .data column name is reserved by the ggplot2 data mask.
  if (".data" %in% c(x, y, group)) {
    data_col <- .plot_column_alias(names(data), ".scatter3_data")
    data[[data_col]] <- data[[".data"]]
    if (x == ".data") x <- data_col
    if (y == ".data") y <- data_col
    if (group == ".data") group <- data_col
  }
  # Factor grouping separately when it shares a column with either axis.
  if (group %in% c(x, y)) {
    group_col <- .plot_column_alias(names(data), ".scatter3_group")
    data[[group_col]] <- data[[group]]
    group <- group_col
  }

  raw_x <- data[[x]]
  raw_y <- data[[y]]
  encoded_pairs <- inherits(raw_x, "integer64") || inherits(raw_y, "integer64")
  for (col in if (x == y) x else c(x, y)) {
    if (inherits(data[[col]], "integer64")) data[[col]] <- .scatter_axis_values(data[[col]])
  }
  for (value in list(data[[group]], group_levels)) {
    if (inherits(value, "integer64") && !requireNamespace("bit64", quietly = TRUE))
      stop("Package 'bit64' is required for integer64 grouping columns.", call. = FALSE)
  }
  group_values <- data[[group]]
  if (is.factor(group_values) && anyNA(levels(group_values))) {
    ordinary <- identical(class(group_values), "factor") ||
      identical(class(group_values), c("ordered", "factor"))
    if (ordinary) {
      codes <- as.integer(group_values)
      codes[which(codes == match(NA_character_, levels(group_values)))] <- NA_integer_
      attributes(codes) <- attributes(group_values)
      group_values <- data[[group]] <- codes
    }
  }
  if (is.null(group_levels)) {
    if (inherits(group_values, "haven_labelled_spss")) group_values <- .scatter_axis_values(group_values)
    ordinary <- identical(class(group_values), "factor") ||
      identical(class(group_values), c("ordered", "factor"))
    bounds <- if (is.integer(group_values) && !is.object(group_values) && length(group_values) >= 1024L) {
      c(min(Inf, group_values, na.rm = TRUE), max(-Inf, group_values, na.rm = TRUE))
    }
    date_group <- identical(class(group_values), "Date") ||
      identical(class(group_values), c("POSIXct", "POSIXt"))
    numeric_groups <- if (date_group) unclass(group_values) else group_values
    span <- if (length(bounds) && all(is.finite(bounds))) diff(bounds) else 0
    two_codes <- span == 1 || (span > 1 && span <= 128L &&
      sum(tabulate(group_values - as.integer(bounds[[1L]]) + 1L, nbins = span + 1L) > 0L) == 2L)
    if (two_codes) {
      first <- group_values[[1L]]
      if (is.na(first)) first <- group_values[match(FALSE, is.na(group_values))]
      group_levels <- c(first, as.integer(sum(bounds) - first))
    } else if ((date_group || (is.double(group_values) && !is.object(group_values))) &&
               length(numeric_groups) >= 1024L &&
               "vec_run_sizes" %in% getNamespaceExports("vctrs") &&
               (isFALSE(is.unsorted(numeric_groups)) ||
                (isTRUE(numeric_groups[[1L]] > numeric_groups[[length(numeric_groups)]]) &&
                 isFALSE(is.unsorted(-numeric_groups[seq.int(1L, length(numeric_groups),
                                                             length.out = 32L)])) &&
                 isFALSE(is.unsorted(-numeric_groups))))) {
      sizes <- getExportedValue("vctrs", "vec_run_sizes")(numeric_groups)
      if (length(sizes) == 2L) group_levels <- group_values[c(1L, length(group_values))]
    } else if (is.logical(group_values) && !is.object(group_values) && length(group_values) >= 1024L) {
      first <- group_values[[1L]]
      if (is.na(first)) first <- group_values[match(FALSE, is.na(group_values))]
      if (!is.na(first)) {
        both <- isTRUE(first != group_values[[length(group_values)]]) ||
          if (first) !all(group_values, na.rm = TRUE) else any(group_values, na.rm = TRUE)
        group_levels <- if (both) c(first, !first) else first
      }
    } else if (ordinary && length(group_values) >= 1024L && nlevels(group_values) == 2L) {
      codes <- unclass(group_values)
      first <- codes[[1L]]
      both <- isTRUE(first != codes[[length(codes)]]) ||
        min(2L, codes, na.rm = TRUE) < max(1L, codes, na.rm = TRUE)
      if (both) {
        if (is.na(first)) first <- codes[match(FALSE, is.na(codes))]
        group_levels <- structure(c(first, 3L - first),
                                  levels = levels(group_values), class = class(group_values))
      }
    } else {
      observed <- if (!is.object(group_values) && !anyNA(group_values)) group_values else
        group_values[!is.na(group_values)]
      group_levels <- vctrs::vec_unique(observed)
    }
    if (length(group_levels) != 2) {
      stop("group must have exactly 2 levels (insignificant and significant).",
           call. = FALSE)
    }
  }
  if (!is.atomic(group_levels) || is.complex(group_levels) ||
      !is.null(dim(group_levels)) || length(group_levels) != 2L ||
      anyNA(group_levels) ||
      (is.factor(group_levels) && anyNA(levels(group_levels)) &&
       anyNA(as.character(group_levels))) ||
      (if (inherits(group_levels, "Period")) vctrs::vec_duplicate_any(group_levels) else
        anyDuplicated(group_levels) > 0L))
    stop("'group_levels' must contain two distinct, non-missing values.", call. = FALSE)
  data[[group]] <- .scatter_group_factor(data[[group]], levels = group_levels)
  group_levels <- levels(data[[group]])

  # Colour scheme
  if (is.factor(highlight_color)) highlight_color <- as.character(highlight_color)
  if (is.factor(insig_border)) insig_border <- as.character(insig_border)
  if (is.factor(hist_border)) hist_border <- as.character(hist_border)
  if (is.null(insig_border)) insig_border <- highlight_color
  fill_vals   <- stats::setNames(c("#FFFFFF10", highlight_color), group_levels)
  border_vals <- stats::setNames(c(insig_border, highlight_color), group_levels)

  # ---- Auto-calculate axis_limits and axis_breaks from data ----
  if (is.null(axis_limits)) {
    first <- data[[x]]
    second <- if (x != y) data[[y]]
    if (!is.object(first) && rlang::is_reference(first, second)) second <- NULL
    data_range <- if (!is.object(first) && !is.object(second)) {
      c(min(first, second), max(first, second))
    }
    if (is.null(data_range) || any(!is.finite(data_range))) {
      data_range <- if (is.null(second)) suppressWarnings(range(first, finite = TRUE)) else
        suppressWarnings(range(first, second, finite = TRUE))
    }
    if (any(!is.finite(data_range)))
      stop("Automatic axis limits require finite coordinates.", call. = FALSE)
    axis_limits <- c(floor(data_range[1]), ceiling(data_range[2]))
    # Ensure symmetric if data spans both sides of zero
    if (axis_limits[1] < 0 && axis_limits[2] > 0) {
      abs_max <- max(abs(axis_limits))
      axis_limits <- c(-abs_max, abs_max)
    }
  }
  if (is.null(axis_breaks)) {
    axis_breaks <- pretty(axis_limits, n = 5)
  }

  # ---- Auto-calculate annotation positions ----
  axis_span <- axis_limits[[2L]] - axis_limits[[1L]]
  annotation_at <- function(anchor, offset) {
    if (is.finite(axis_span)) return(axis_limits[anchor] + axis_span * offset)
    fraction <- if (anchor == 1L) offset else 1 + offset
    (1 - fraction) * axis_limits[1] + fraction * axis_limits[2]
  }
  # ---- Difference statistics ----
  integer_axes <- !is.object(raw_x) && !is.object(raw_y) && is.integer(raw_x) && is.integer(raw_y)
  shared_integer <- integer_axes && length(raw_x) >= 1024L && rlang::is_reference(raw_x, raw_y)
  integer_range <- if (!shared_integer && integer_axes && length(raw_x) >= 1024L) {
    max(-Inf, raw_x, raw_y, na.rm = TRUE) - min(Inf, raw_x, raw_y, na.rm = TRUE)
  }
  integer_diffs <- length(integer_range) && integer_range <= .Machine$integer.max
  if ((!shared_integer && !integer_diffs) || test_method != "none" || cor_method != "none") {
    x_values <- as.double(data[[x]])
    y_values <- if (x == y || (!is.object(data[[x]]) &&
                              rlang::is_reference(data[[x]], data[[y]]))) x_values else
      as.double(data[[y]])
  }
  shared_missing <- if (shared_integer && anyNA(raw_x)) which(is.na(raw_x))
  diff_values <- if (shared_integer) {
    difference <- numeric(length(raw_x))
    if (length(shared_missing)) difference[shared_missing] <- NA_real_
    difference
  } else if (integer_diffs) {
    as.double(raw_y - raw_x)
  } else if (encoded_pairs) {
    original_x <- if (inherits(raw_x, "integer64")) raw_x else x_values
    original_y <- if (inherits(raw_y, "integer64")) raw_y else y_values
    suppressWarnings(as.double(.dumbbell_integer64_difference(original_y, original_x)))
  } else {
    y_values - x_values
  }
  # A paired statistic uses the same finite differences as the inset bins.
  incomplete_diffs <- if (shared_integer) length(shared_missing) > 0L else anyNA(diff_values)
  diff_bounds <- if (shared_integer && length(shared_missing) < length(diff_values)) {
    c(0, 0)
  } else if (length(diff_values)) suppressWarnings(c(
    min(diff_values, na.rm = incomplete_diffs), max(diff_values, na.rm = incomplete_diffs)
  ))
  finite_bounds <- length(diff_bounds) && all(is.finite(diff_bounds))
  if (!finite_bounds) {
    diff_values[is.infinite(diff_values)] <- NA_real_
    diff_bounds <- suppressWarnings(range(diff_values, finite = TRUE))
    finite_bounds <- all(is.finite(diff_bounds))
    incomplete_diffs <- anyNA(diff_values)
  }
  median_diff <- if (finite_bounds && diff_bounds[1L] == diff_bounds[2L]) {
    diff_bounds[1L]
  } else if (finite_bounds && length(diff_values) >= 1024L &&
             !incomplete_diffs &&
             (!is.unsorted(diff_values) ||
              (diff_values[[1L]] > diff_values[[length(diff_values)]] &&
               !is.unsorted(-diff_values[seq.int(1L, length(diff_values), length.out = 32L)]) &&
               !is.unsorted(-diff_values)))) {
    n <- length(diff_values)
    middle <- (n + 1) %/% 2
    if (n %% 2L) diff_values[middle] else mean(diff_values[c(middle, middle + 1)])
  } else if (finite_bounds && !incomplete_diffs && length(diff_values) >= 4096L &&
             diff(diff_bounds) <= 255L &&
             ((is.integer(data[[x]]) && is.integer(data[[y]])) ||
              ((diff_bounds[[1L]] > 0 || diff_bounds[[2L]] < 0) &&
               all(diff_values == trunc(diff_values))))) {
    lower <- diff_bounds[[1L]]
    bins <- if (lower == 1) as.integer(diff_values) else as.integer(diff_values - lower + 1)
    counts <- cumsum(tabulate(bins, nbins = diff(diff_bounds) + 1))
    positions <- floor((length(diff_values) + c(1, 2)) / 2)
    mean(lower + findInterval(positions - 1, counts))
  } else stats::median(diff_values, na.rm = incomplete_diffs)

  # ---- Paired test ----
  p_label <- NULL
  if (test_method != "none") {
    if (is.null(p_x)) p_x <- annotation_at(1L, 0.05)
    if (is.null(p_y)) p_y <- annotation_at(2L, -0.02)
    test_fn <- switch(test_method,
      "wilcox" = stats::wilcox.test,
      "t.test" = .con_pairwise_test("t.test")
    )
    p_value <- if (!finite_bounds) {
      NA_real_
    } else if (encoded_pairs || incomplete_diffs) {
      complete_diffs <- if (incomplete_diffs) diff_values[!is.na(diff_values)] else diff_values
      .paired_plot_p_value(test_fn, numeric(length(complete_diffs)), complete_diffs, test_method)
    } else {
      .paired_plot_p_value(test_fn, x_values, y_values, test_method)
    }
    p_label <- paste0("p = ", format.pval(p_value, digits = p_digits))
  }

  # ---- Main scatter plot ----
  if (grDevices::dev.cur() == 1L) {
    grDevices::pdf(NULL)
    device <- grDevices::dev.cur()
    on.exit({
      if (device %in% grDevices::dev.list()) grDevices::dev.off(device)
    }, add = TRUE)
  }
  p1 <- ggplot2::ggplot(data, ggplot2::aes(
    x     = .data[[x]],
    y     = .data[[y]],
    fill  = .data[[group]],
    color = .data[[group]]
  )) +
    ggplot2::geom_point(
      shape = point_shape, size = point_size, stroke = point_stroke
    ) +
    ggplot2::scale_fill_manual(values = fill_vals) +
    ggplot2::scale_color_manual(values = border_vals)

  if (show_refline) {
    ref <- list(linetype = "dashed", color = "black", linewidth = 0.75, na.rm = TRUE)
    p1 <- p1 +
      do.call(ggplot2::geom_vline, c(list(xintercept = 0), ref)) +
      do.call(ggplot2::geom_hline, c(list(yintercept = 0), ref)) +
      do.call(ggplot2::geom_abline, c(list(slope = 1, intercept = 0), ref))
  }

  if (!is.null(p_label)) {
    p1 <- p1 +
      ggplot2::annotate("text", x = p_x, y = p_y, label = p_label,
                        size = p_size, hjust = 0, vjust = 1.2)
  }

  # ---- Correlation ----
  if (cor_method != "none") {
    correlation_x <- if (inherits(raw_x, "integer64")) raw_x else x_values
    correlation_y <- if (inherits(raw_y, "integer64")) raw_y else y_values
    cor_res <- .scatter_cor_test(correlation_x, correlation_y, method = cor_method)
    r_val <- round(cor_res$estimate, 3)
    r_prefix <- switch(cor_method, spearman = "rho", kendall = "tau", "r")
    cor_p <- cor_res$p.value
    cor_p_fmt <- if (is.na(cor_p)) "p = NA" else
      if (cor_p < 0.001) "p < 0.001" else paste0("p = ", signif(cor_p, 2))
    cor_label <- paste0(r_prefix, " = ", r_val, ", ", cor_p_fmt)

    if (is.null(cor_x)) cor_x <- annotation_at(2L, -0.05)
    if (is.null(cor_y)) cor_y <- annotation_at(1L, 0.08)

    p1 <- p1 +
      ggplot2::annotate("text", x = cor_x, y = cor_y, label = cor_label,
                        size = cor_size, hjust = 1, vjust = 0,
                        fontface = "italic")
  }

  p1 <- p1 +
    ggplot2::scale_x_continuous(limits = axis_limits, breaks = axis_breaks) +
    ggplot2::scale_y_continuous(limits = axis_limits, breaks = axis_breaks) +
    ggplot2::labs(x = xlab, y = ylab) +
    .resolve_theme(theme_use %||% ggplot2::theme_classic) +
    ggplot2::theme(
      legend.position = "none",
      plot.margin     = ggplot2::margin(
        t = plot_margin[1], r = plot_margin[2],
        b = plot_margin[3], l = plot_margin[4]
      )
    ) +
    ggplot2::coord_cartesian(clip = "off")

  # ---- Histogram ----
  if (is.null(hist_x_limits)) {
    if (!finite_bounds) stop("No finite paired differences to plot.", call. = FALSE)
    hist_extent <- max(abs(diff_bounds))
    if (hist_extent == 0) hist_extent <- 1
    hist_extent <- min(hist_extent, .Machine$double.xmax / 1.2)
    hist_x_limits <- c(-hist_extent, hist_extent) * 1.2
  }
  hist_scale <- max(abs(hist_x_limits))
  if (!is.finite(hist_scale) || hist_scale == 0 || hist_scale >= .Machine$double.xmin) hist_scale <- 1
  if (is.null(hist_x_breaks)) {
    hist_x_breaks <- unique(pretty(hist_x_limits / hist_scale, n = 4) * hist_scale)
    hist_x_breaks <- hist_x_breaks[hist_x_breaks != 0]
  }
  hist_bin_breaks <- seq(hist_x_limits[1L] / hist_scale, hist_x_limits[2L] / hist_scale,
                         length.out = hist_bins + 1) * hist_scale
  if (is.unsorted(hist_bin_breaks, strictly = TRUE)) hist_bin_breaks <- unique(hist_bin_breaks)

  if (is.null(median_line_yend) && length(hist_bin_breaks) > 1L) {
    lower <- hist_bin_breaks[1L]
    upper <- hist_bin_breaks[[length(hist_bin_breaks)]]
    inside <- finite_bounds && diff_bounds[1L] >= lower && diff_bounds[2L] <= upper
    outside <- finite_bounds && (diff_bounds[2L] < lower || diff_bounds[1L] > upper)
    single_bin <- length(hist_bin_breaks) == 2L ||
      (finite_bounds && diff_bounds[1L] == diff_bounds[2L])
    if (outside) {
      median_line_yend <- 1
    } else if (single_bin) {
      peak <- if (!inside) {
        sum(diff_values >= lower & diff_values <= upper, na.rm = TRUE)
      } else if (shared_integer || !incomplete_diffs) {
        length(diff_values) - length(shared_missing)
      } else sum(!is.na(diff_values))
      median_line_yend <- max(peak * 0.8, 1)
    } else {
      visible <- if (inside && !incomplete_diffs) {
        diff_values
      } else if (inside) {
        diff_values[!is.na(diff_values)]
      } else {
        diff_values[which(diff_values >= lower & diff_values <= upper)]
      }
      median_line_yend <- 1
      if (length(visible)) {
        hdata <- if (hist_scale == 1) graphics::hist(visible, breaks = hist_bin_breaks, plot = FALSE) else
          graphics::hist(visible / hist_scale, breaks = hist_bin_breaks / hist_scale, plot = FALSE)
        median_line_yend <- max(max(hdata$counts) * 0.8, 1)
      }
    }
  }

  if (is.null(median_line_yend)) median_line_yend <- 1
  median_label <- round(median_diff, 2L)
  if (is.finite(median_diff) && median_diff != 0 && median_label == 0) {
    median_label <- format(signif(median_diff, 2L), scientific = TRUE, trim = TRUE)
  }
  df_stats <- data.frame(median_diff = median_diff, median_label = median_label)

  if (is.null(hist_border)) {
    hist_color_vals <- stats::setNames(c("grey50", highlight_color), group_levels)
  } else {
    hist_color_vals <- stats::setNames(rep(hist_border, 2), group_levels)
  }

  p2 <- ggplot2::ggplot(data, ggplot2::aes(
    x     = .env$diff_values,
    fill  = .data[[group]],
    color = .data[[group]]
  )) +
    ggplot2::geom_histogram(
      breaks = hist_bin_breaks, position = "identity", linewidth = 1
    ) +
    ggplot2::scale_fill_manual(values = fill_vals) +
    ggplot2::scale_color_manual(values = hist_color_vals) +
    ggplot2::geom_segment(
      data = df_stats, inherit.aes = FALSE,
      ggplot2::aes(x = median_diff, xend = median_diff, y = 0, yend = median_line_yend),
      linetype = "solid", linewidth = 1, color = "black"
    ) +
    ggplot2::geom_text(
      data = df_stats, inherit.aes = FALSE,
      ggplot2::aes(x = median_diff, y = median_line_yend,
                   label = median_label),
      size = median_label_size, vjust = -0.5
    ) +
    ggplot2::scale_x_continuous(
      limits = hist_x_limits, breaks = hist_x_breaks, expand = c(0, 0)
    ) +
    ggplot2::scale_y_continuous(expand = c(0, 0)) +
    ggplot2::theme_classic() +
    ggplot2::theme(
      legend.position = "none",
      axis.text       = ggplot2::element_text(size = 16),
      axis.title      = ggplot2::element_blank(),
      plot.margin     = ggplot2::margin(t = 30, r = 0, b = 0, l = 0)
    ) +
    ggplot2::coord_cartesian(clip = "off")

  # ---- Rotate and combine ----
  p2_grob <- ggplot2::ggplotGrob(p2)
  # Grid cannot clip grobs inside a rotated viewport.
  p2_grob$layout$clip <- "off"
  p2_rotated <- grid::grobTree(
    p2_grob,
    vp = grid::viewport(
      width = inset_vp_width, height = inset_vp_height, angle = inset_angle
    )
  )

  # Use patchwork & to apply transparent background to ALL layers
  final_plot <- p1 + patchwork::inset_element(
    p2_rotated,
    left   = inset_left,
    bottom = inset_bottom,
    right  = inset_right,
    top    = inset_top,
    align_to = "plot"
  ) &
    ggplot2::theme(plot.background = ggplot2::element_blank())

  # ---- Save or return ----
  if (!is.null(filename)) {
    # measured before writing, which creates the file
    existed <- file.exists(filename)
    suppressWarnings(
      ggplot2::ggsave(
        filename, final_plot,
        height = height, width = width, dpi = dpi, bg = bg
      )
    )
    .cat_saved("PlotScatter3: the plot has been saved to", filename,
               sprintf("%sx%s in", format(width), format(height)), existed,
               toupper(tools::file_ext(filename)))
  }

  final_plot
}
