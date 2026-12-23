# =============================================================================
# plt_alluvial.R -- Faceted alluvial distribution plot
# =============================================================================

#' Plot a Faceted Alluvial Distribution
#'
#' Draw an alluvial plot for the distribution of `group` across the categories
#' of `cat_var`. Transparent strata create visible gaps between groups, and an
#' optional facet is normalized independently.
#'
#' @param data A data frame. Selected columns must be one-dimensional; matrix,
#'   array, and data-frame columns are not supported.
#' @param cat_var A single column name defining the horizontal categories.
#' @param group A single column name defining strata, flows, and fill colours.
#' @param facet An optional single column name used with
#'   [ggplot2::facet_wrap()].
#' @param y_type Display within-category percentages or raw counts.
#' @param color A registered UtilsR palette name, a single colour, or a colour
#'   vector. Named vectors match observed group names and must cover every
#'   observed group; extra names are ignored. A blank name is allowed for an
#'   observed empty string group. Unnamed vectors match group order.
#' @param flow_args A named list controlling the alluvial flows:
#'   \describe{
#'     \item{\code{alpha}}{Numeric scalar in \eqn{[0, 1]}. Opacity of the flow
#'       ribbons; `0` is fully transparent and `1` is fully opaque. Default
#'       `0.4`.}
#'     \item{\code{curve_type}}{Character scalar selecting the ribbon curve.
#'       Supported values are `"linear"`, `"cubic"`, `"quintic"`, `"sine"`,
#'       `"arctangent"`, `"sigmoid"`, and `"xspline"`. Default `"linear"`.}
#'   }
#' @param stratum_args A named list controlling stratum bars and gaps:
#'   \describe{
#'     \item{\code{width}}{Numeric scalar in \eqn{(0, 1]}. Horizontal width of
#'       stratum bars and their flow endpoints relative to adjacent x-axis
#'       positions. Default `0.5`.}
#'     \item{\code{color}}{Character scalar giving the stratum border colour.
#'       Default `"gray50"`.}
#'     \item{\code{linewidth}}{Non-negative numeric scalar giving the stratum
#'       border line width. Default `0.3`.}
#'     \item{\code{gap}}{Non-negative numeric scalar controlling the transparent
#'       space inserted between adjacent groups. In percent mode it is the
#'       fraction of total panel height used by each gap; the total gap must be
#'       less than `1`. In count mode it is multiplied by the largest category
#'       total in each facet. Default `0.01`.}
#'   }
#' @param label_args A named list controlling labels:
#'   \describe{
#'     \item{\code{style}}{Character scalar selecting label content:
#'       `"count_percent"` gives `name (count, percent)`,
#'       `"count_percent_wrap"` puts `name` on the first line and
#'       `count (percent)` on the second, `"count"` gives
#'       `name (count)`, `"percent"` gives `name percent`, `"name"` gives the
#'       group name, and `"none"` hides labels. Counts use a comma as
#'       thousands separator. Default `"count_percent"`.}
#'     \item{\code{min_pct}}{Numeric scalar in \eqn{[0, 1]}. Labels are shown
#'       only for groups at or above this within-`facet` by `cat_var`
#'       proportion. Default `0`.}
#'     \item{\code{size}}{Positive numeric scalar giving the ggplot2 text size.
#'       Default `3`.}
#'     \item{\code{color}}{Character scalar giving the label text colour.
#'       Default `"black"`.}
#'     \item{\code{box}}{Logical scalar. `TRUE` uses boxed labels and `FALSE`
#'       uses plain text. Default `TRUE`.}
#'     \item{\code{fill}}{Character scalar giving the boxed-label background
#'       colour; used only when `box = TRUE`. Default `"white"`.}
#'     \item{\code{alpha}}{Numeric scalar in \eqn{[0, 1]} controlling label
#'       opacity. Default `1`.}
#'     \item{\code{pct_accuracy}}{Positive number giving the rounding accuracy
#'       of label percentages, as in `scales::percent()`: `0.1` keeps one
#'       decimal place and `1` gives whole percentages. Default `0.1`.}
#'   }
#' @param facet_args A named list controlling [ggplot2::facet_wrap()]:
#'   \describe{
#'     \item{\code{nrow}}{`NULL` or a positive integer giving the number of
#'       facet rows. Default `NULL`.}
#'     \item{\code{ncol}}{`NULL` or a positive integer giving the number of
#'       facet columns. Default `NULL`.}
#'     \item{\code{scales}}{Character scalar controlling scale sharing:
#'       `"fixed"`, `"free"`, `"free_x"`, or `"free_y"`. Default `"fixed"`.}
#'   }
#' @param legend_args A named list controlling the fill legend:
#'   \describe{
#'     \item{\code{ncol}}{Positive integer giving the number of legend columns.
#'       Default `1`.}
#'     \item{\code{position}}{Character scalar giving the legend position:
#'       `"right"`, `"left"`, `"top"`, `"bottom"`, or `"none"`. Default
#'       `"right"`.}
#'   }
#' @param fmt_text `NULL`, an empty list, or a named list of [fmt_text()]
#'   arguments, such as `title` or `legend_title`, applied to the finished
#'   plot before `save`, so the saved page carries the new text and is sized
#'   for it. The axis titles are hidden, so `xlab` and `ylab` have no visible
#'   effect.
#' @param theme_use A ggplot2 theme specification resolved internally by
#'   `.resolve_theme()`.
#' @param save `NULL`, an empty list, or a named list forwarded to
#'   `RegR::save_plt()`. Allowed fields are `filename`, `width`, and `height`.
#'   A `width` or `height` left out defaults to the page the plot is laid out
#'   for -- 1.6 in per `cat_var` level (at least 4 in) and 0.45 in per `group`
#'   level (at least 4 in) per facet, beside the measured axis text and
#'   legend -- which every call prints with the matching `save` line. Saving,
#'   and the size note, need the \pkg{RegR} package.
#'
#' @details With `y_type = "percent"`, real strata are normalized within each
#' `facet` by `cat_var` combination before the requested gap space is inserted.
#' With `y_type = "count"`, gaps are scaled by the largest category total in
#' each facet. Rows with missing values in required columns are removed with an
#' informational message. Explicit NA factor levels and SPSS user-defined
#' missing values are also treated as missing.
#' Distinct non-factor values are kept separate when their character labels
#' coincide: labels use higher precision and, if needed, numeric suffixes.
#'
#' @return A ggplot object carrying its page size as `attr(p, "plot_size")`,
#'   `c(width, height)` in inches. A non-empty `save` also writes the same
#'   plot to PDF.
#'
#' @examples
#' if (requireNamespace("ggalluvial", quietly = TRUE)) {
#'   set.seed(1)
#'   alluvial_example <- data.frame(
#'     stage = sample(c("I", "II", "III"), 120, TRUE),
#'     response = sample(c("CR", "PR", "SD"), 120, TRUE),
#'     cohort = sample(c("Training", "Validation"), 120, TRUE)
#'   )
#'
#'   plt_alluvial(alluvial_example, "stage", "response")
#'   plt_alluvial(
#'     alluvial_example,
#'     "stage",
#'     "response",
#'     facet = "cohort",
#'     label_args = list(style = "percent", min_pct = 0.05)
#'   )
#'
#'   p4 <- plt_alluvial(
#'     alluvial_example,
#'     "stage",
#'     "response",
#'     facet = "cohort",
#'     color = c("#2E86AB", "#F6AE2D", "#D1495B"),
#'     flow_args = list(alpha = 0.55, curve_type = "sigmoid"),
#'     stratum_args = list(width = 0.42, gap = 0.015),
#'     legend_args = list(position = "bottom", ncol = 3)
#'   )
#'   print(p4)
#' }
#'
#' @md
#' @export
plt_alluvial <- function(
  data,
  cat_var,
  group,
  facet = NULL,
  y_type = c("percent", "count"),
  color = pal_lancet,
  flow_args = list(alpha = 0.4, curve_type = "linear"),
  stratum_args = list(
    width = 0.5,
    color = "gray50",
    linewidth = 0.3,
    gap = 0.01
  ),
  label_args = list(
    style = "count_percent",
    min_pct = 0,
    size = 3,
    color = "black",
    box = TRUE,
    fill = "white",
    alpha = 1,
    pct_accuracy = 0.1
  ),
  facet_args = list(nrow = NULL, ncol = NULL, scales = "fixed"),
  legend_args = list(ncol = 1, position = "right"),
  fmt_text = list(),
  theme_use = theme_alluvia(15),
  save = list()
) {
  if (!requireNamespace("ggalluvial", quietly = TRUE)) {
    cli::cli_abort(
      "Package {.pkg ggalluvial} is required for {.fn plt_alluvial}."
    )
  }
  if (!is.data.frame(data)) {
    cli::cli_abort("{.arg data} must be a data frame.")
  }
  if (anyNA(names(data)) || any(!nzchar(names(data))) || anyDuplicated(names(data))) {
    cli::cli_abort("{.arg data} must have unique, non-missing, non-empty column names.")
  }

  check_column <- function(value, arg) {
    if (
      !is.character(value) ||
        !is.null(dim(value)) ||
        length(value) != 1L ||
        is.na(value) ||
        !nzchar(value)
    ) {
      cli::cli_abort("{.arg {arg}} must be one non-empty column name.")
    }
    if (!value %in% names(data)) {
      cli::cli_abort(
        "Column {.val {value}} supplied to {.arg {arg}} was not found."
      )
    }
    if (!is.null(dim(data[[value]]))) {
      cli::cli_abort("{.arg {arg}} must select a one-dimensional column.")
    }
  }

  check_column(cat_var, "cat_var")
  check_column(group, "group")
  if (!is.null(facet)) {
    check_column(facet, "facet")
  }
  required <- c(cat_var, group, facet)
  if (anyDuplicated(required)) {
    cli::cli_abort(
      "{.arg cat_var}, {.arg group}, and {.arg facet} must name different columns."
    )
  }
  data <- if (inherits(data, "data.table")) {
    vctrs::new_data_frame(stats::setNames(lapply(required, function(nm) data[[nm]]), required),
                          n = nrow(data))
  } else if (identical(class(data), c("tbl_df", "tbl", "data.frame"))) {
    as.data.frame(data[required])
  } else {
    as.data.frame(data)[required]
  }

  flow_args <- .merge_args(
    flow_args,
    list(alpha = 0.4, curve_type = "linear"),
    "flow_args"
  )
  stratum_args <- .merge_args(
    stratum_args,
    list(width = 0.5, color = "gray50", linewidth = 0.3, gap = 0.01),
    "stratum_args"
  )
  label_args <- .merge_args(
    label_args,
    list(
      style = "count_percent",
      min_pct = 0,
      size = 3,
      color = "black",
      box = TRUE,
      fill = "white",
      alpha = 1,
      pct_accuracy = 0.1
    ),
    "label_args"
  )
  facet_args <- .merge_args(
    facet_args,
    list(nrow = NULL, ncol = NULL, scales = "fixed"),
    "facet_args"
  )
  legend_args <- .merge_args(
    legend_args,
    list(ncol = 1, position = "right"),
    "legend_args"
  )

  is_number <- function(value, lower = -Inf, upper = Inf, lower_open = FALSE) {
    if (
      !is.numeric(value) ||
        is.object(value) || !is.null(dim(value)) ||
        length(value) != 1L ||
        is.na(value) ||
        !is.finite(value)
    ) {
      return(FALSE)
    }
    lower_ok <- if (lower_open) value > lower else value >= lower
    lower_ok && value <= upper
  }
  is_integer <- function(value) {
    is_number(value, lower = 1, upper = .Machine$integer.max) &&
      value == trunc(value)
  }

  if (!is_number(flow_args$alpha, lower = 0, upper = 1)) {
    cli::cli_abort("{.arg flow_args$alpha} must be between 0 and 1.")
  }
  curve_types <- c(
    "linear",
    "cubic",
    "quintic",
    "sine",
    "arctangent",
    "sigmoid",
    "xspline"
  )
  if (
    !is.character(flow_args$curve_type) ||
      !is.null(dim(flow_args$curve_type)) ||
      length(flow_args$curve_type) != 1L ||
      !flow_args$curve_type %in% curve_types
  ) {
    cli::cli_abort(
      "{.arg flow_args$curve_type} must be one of {.val {curve_types}}."
    )
  }
  if (!is_number(stratum_args$width, lower = 0, upper = 1, lower_open = TRUE)) {
    cli::cli_abort(
      "{.arg stratum_args$width} must be greater than 0 and at most 1."
    )
  }
  if (
    !is.character(stratum_args$color) ||
      !is.null(dim(stratum_args$color)) ||
      length(stratum_args$color) != 1L ||
      is.na(stratum_args$color)
  ) {
    cli::cli_abort("{.arg stratum_args$color} must be one colour string.")
  }
  if (!is_number(stratum_args$linewidth, lower = 0)) {
    cli::cli_abort(
      "{.arg stratum_args$linewidth} must be a non-negative number."
    )
  }
  if (!is_number(stratum_args$gap, lower = 0)) {
    cli::cli_abort("{.arg stratum_args$gap} must be a non-negative number.")
  }

  label_styles <- c(
    "count_percent", "count_percent_wrap", "count", "percent", "name", "none"
  )
  if (
    !is.character(label_args$style) ||
      !is.null(dim(label_args$style)) ||
      length(label_args$style) != 1L ||
      !label_args$style %in% label_styles
  ) {
    cli::cli_abort(
      "{.arg label_args$style} must be one of {.val {label_styles}}."
    )
  }
  if (!is_number(label_args$min_pct, lower = 0, upper = 1)) {
    cli::cli_abort("{.arg label_args$min_pct} must be between 0 and 1.")
  }
  if (!is_number(label_args$size, lower = 0, lower_open = TRUE)) {
    cli::cli_abort("{.arg label_args$size} must be greater than 0.")
  }
  if (
    !is.character(label_args$color) ||
      !is.null(dim(label_args$color)) ||
      length(label_args$color) != 1L ||
      is.na(label_args$color)
  ) {
    cli::cli_abort("{.arg label_args$color} must be one colour string.")
  }
  if (
    !is.logical(label_args$box) ||
      !is.null(dim(label_args$box)) ||
      length(label_args$box) != 1L ||
      is.na(label_args$box)
  ) {
    cli::cli_abort("{.arg label_args$box} must be `TRUE` or `FALSE`.")
  }
  if (
    !is.character(label_args$fill) ||
      !is.null(dim(label_args$fill)) ||
      length(label_args$fill) != 1L ||
      is.na(label_args$fill)
  ) {
    cli::cli_abort("{.arg label_args$fill} must be one colour string.")
  }
  if (!is_number(label_args$alpha, lower = 0, upper = 1)) {
    cli::cli_abort("{.arg label_args$alpha} must be between 0 and 1.")
  }
  if (!is_number(label_args$pct_accuracy, lower = 0, lower_open = TRUE)) {
    cli::cli_abort("{.arg label_args$pct_accuracy} must be greater than 0.")
  }

  if (!is.null(facet_args$nrow) && !is_integer(facet_args$nrow)) {
    cli::cli_abort(
      "{.arg facet_args$nrow} must be `NULL` or a positive integer."
    )
  }
  if (!is.null(facet_args$ncol) && !is_integer(facet_args$ncol)) {
    cli::cli_abort(
      "{.arg facet_args$ncol} must be `NULL` or a positive integer."
    )
  }
  facet_scales <- c("fixed", "free", "free_x", "free_y")
  if (
    !is.character(facet_args$scales) ||
      !is.null(dim(facet_args$scales)) ||
      length(facet_args$scales) != 1L ||
      !facet_args$scales %in% facet_scales
  ) {
    cli::cli_abort(
      "{.arg facet_args$scales} must be one of {.val {facet_scales}}."
    )
  }
  if (!is_integer(legend_args$ncol)) {
    cli::cli_abort("{.arg legend_args$ncol} must be a positive integer.")
  }
  legend_positions <- c("right", "left", "top", "bottom", "none")
  if (
    !is.character(legend_args$position) ||
      !is.null(dim(legend_args$position)) ||
      length(legend_args$position) != 1L ||
      !legend_args$position %in% legend_positions
  ) {
    cli::cli_abort(
      "{.arg legend_args$position} must be one of {.val {legend_positions}}."
    )
  }

  y_type <- match.arg(y_type)
  keep <- previous <- NULL
  for (column in required) {
    value <- data[[column]]
    reusable <- length(value) >= 1024L && ((!is.object(value) && is.atomic(value)) ||
      identical(class(value), "factor") || identical(class(value), c("ordered", "factor")) ||
      identical(class(value), "Date") || identical(class(value), c("POSIXct", "POSIXt")))
    if (reusable) {
      if (rlang::is_reference(value, previous)) next
      previous <- value
    }
    .register_integer64(value)
    ordinary_factor <- identical(class(value), "factor") ||
      identical(class(value), c("ordered", "factor"))
    if (ordinary_factor) {
      if (anyNA(levels(value))) {
        missing_code <- match(NA_character_, levels(value))
        valid <- !as.integer(value) %in% c(NA_integer_, missing_code)
      } else if (anyNA(unclass(value))) {
        valid <- !is.na(value)
      } else next
    } else if (is.object(value)) {
      sizes <- .alluvial_calendar_runs(value)
      if (length(sizes)) {
        keys <- value[cumsum(sizes)]
        good <- !is.na(keys) & !is.na(as.character(keys))
        if (all(good)) next
        valid <- rep.int(good, sizes)
      } else {
        valid <- !is.na(value) & !is.na(as.character(value))
      }
    } else if (anyNA(value)) {
      valid <- !is.na(value)
    } else next
    keep <- if (is.null(keep)) valid else keep & valid
  }
  removed <- if (is.null(keep)) 0L else length(keep) - sum(keep)
  if (removed > 0L) {
    cli::cli_inform(c(
      "i" = "Removed {removed} row{?s} with missing values in required columns."
    ))
    data <- data[keep, , drop = FALSE]
  }
  if (nrow(data) == 0L) {
    cli::cli_abort("No complete rows remain in the required columns.")
  }

  observed_factor <- function(value) {
    if (identical(class(value), "factor") || identical(class(value), c("ordered", "factor"))) {
      codes <- as.integer(value)
      value_levels <- levels(value)
      if (length(value_levels) == 1L) {
        return(structure(codes, levels = value_levels, class = class(value)))
      }
      if (length(codes) >= 1024L && codes[[1L]] == codes[[length(codes)]] &&
          min(codes) == max(codes)) {
        return(structure(rep.int(1L, length(codes)),
                         levels = value_levels[codes[[1L]]], class = class(value)))
      }
      if (length(value_levels) > length(codes)) {
        ordered <- length(codes) >= 128L && isFALSE(is.unsorted(codes, strictly = TRUE))
        reverse_order <- !ordered && length(codes) >= 1024L &&
          codes[[1L]] > codes[[length(codes)]] &&
          isFALSE(is.unsorted(-codes[seq.int(1L, length(codes), length.out = 32L)]))
        order_key <- if (reverse_order) -codes else codes
        decreasing <- reverse_order && isFALSE(is.unsorted(order_key, strictly = TRUE))
        sizes <- if (!ordered && !decreasing && length(codes) >= 1024L &&
                     "vec_run_sizes" %in% getNamespaceExports("vctrs") &&
                     isFALSE(is.unsorted(order_key))) {
          getExportedValue("vctrs", "vec_run_sizes")(codes)
        }
        if (length(sizes)) {
          observed <- codes[cumsum(sizes)]
          if (observed[[1L]] > observed[[length(observed)]]) {
            observed <- rev(observed)
            positions <- seq.int(length(sizes), 1L)
          } else positions <- seq_along(sizes)
          return(structure(rep.int(positions, sizes), levels = value_levels[observed],
                           class = class(value)))
        }
        observed <- if (ordered) codes else if (decreasing) rev(codes) else sort(unique(codes))
        mapped <- if (ordered) seq_along(codes) else if (decreasing) seq.int(length(codes), 1L) else
          if (length(observed) == 1L) rep.int(1L, length(codes)) else match(codes, observed)
        return(structure(mapped, levels = value_levels[observed], class = class(value)))
      }
      counts <- tabulate(codes, length(value_levels))
      if (min(counts) > 0L) return(structure(codes, levels = value_levels, class = class(value)))
      observed <- counts > 0L
      new_codes <- cumsum(observed)
      return(structure(new_codes[codes], levels = value_levels[observed], class = class(value)))
    }
    if (is.character(value) && is.null(attributes(value)) && length(value) >= 1024L) {
      return(.scatter_group_factor(value))
    }
    if (!is.object(value) && typeof(value) %in% c("character", "integer", "double", "logical")) {
      n <- length(value)
      if (is.logical(value) && n >= 1024L && !anyNA(value)) {
        first <- value[[1L]]
        mixed <- first != value[[n]] || if (first) !all(value) else any(value)
        codes <- if (!mixed) rep.int(1L, n) else if (first) 2L - value else 1L + value
        keys <- if (mixed) c(first, !first) else first
        return(structure(codes, levels = as.character(keys), class = "factor"))
      }
      if (is.numeric(value) && n >= 1024L &&
          isTRUE(value[[1L]] == value[[n]] && min(value) == max(value))) {
        return(structure(rep.int(1L, n), levels = as.character(value[[1L]]), class = "factor"))
      }
      ordered_keys <- is.numeric(value) || (is.character(value) && n >= 1024L)
      descending <- is.numeric(value) && n >= 1024L && isTRUE(value[[1L]] > value[[n]]) &&
        isFALSE(is.unsorted(-value[seq.int(1L, n, length.out = 32L)]))
      order_key <- if (descending) -value else value
      if (ordered_keys && isFALSE(is.unsorted(order_key, strictly = TRUE))) {
        codes <- seq_along(value)
        keys <- value
      } else if (is.numeric(value) && n >= 1024L && .pal_use_unique(value) &&
                 "vec_run_sizes" %in% getNamespaceExports("vctrs") &&
                 isFALSE(is.unsorted(order_key))) {
        sizes <- getExportedValue("vctrs", "vec_run_sizes")(value)
        codes <- rep.int(seq_along(sizes), sizes)
        keys <- value[if (is.integer(value)) cumsum(sizes) else cumsum(sizes) - sizes + 1L]
      } else {
        codes <- vctrs::vec_group_id(value)
        n_levels <- attr(codes, "n")
        keys <- if (n_levels == length(value)) value else if (n_levels == 1L) value[1L] else
          value[!duplicated(codes, nmax = n_levels)]
      }
      value_levels <- as.character(keys)
      if (!is.integer(value) && anyDuplicated(value_levels))
        value_levels <- make.unique(format(keys, digits = 17, trim = TRUE))
      return(structure(as.integer(codes), levels = unname(value_levels), class = "factor"))
    }
    n <- length(value)
    calendar <- identical(class(value), "Date") || identical(class(value), c("POSIXct", "POSIXt"))
    if (calendar && n >= 1024L) {
      raw <- unclass(value)
      decreasing <- isTRUE(raw[[1L]] > raw[[n]]) &&
        isFALSE(is.unsorted(-raw[seq.int(1L, n, length.out = 32L)]))
      ordered <- if (decreasing) -raw else raw
      if (isFALSE(is.unsorted(ordered, strictly = TRUE))) {
        keys <- as.character(value)
        if (!anyNA(keys) && !anyDuplicated(keys)) {
          return(structure(seq_len(n), levels = keys, class = "factor"))
        }
      } else if (isFALSE(is.unsorted(ordered)) && "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
        sizes <- getExportedValue("vctrs", "vec_run_sizes")(raw)
        keys <- as.character(value[cumsum(sizes)])
        if (!anyNA(keys) && !anyDuplicated(keys)) {
          return(structure(rep.int(seq_along(sizes), sizes), levels = keys, class = "factor"))
        }
      }
    }
    value_chr <- as.character(value)
    if (is.factor(value)) {
      value_levels <- levels(value)
      value_levels <- value_levels[value_levels %in% value_chr]
    } else {
      values <- vctrs::vec_unique(value)
      value_levels <- as.character(values)
      if (anyDuplicated(value_levels)) {
        value_levels <- make.unique(format(values, digits = 17, trim = TRUE))
        value_chr <- value_levels[vctrs::vec_match(value, values)]
      }
    }
    factor(value_chr, levels = value_levels, ordered = is.ordered(value))
  }

  previous <- previous_factor <- NULL
  role_factor <- function(name) {
    value <- data[[name]]
    native <- (!is.object(value) && is.atomic(value)) ||
      identical(class(value), "factor") || identical(class(value), c("ordered", "factor")) ||
      identical(class(value), "Date") || identical(class(value), c("POSIXct", "POSIXt"))
    reusable <- length(value) >= 1024L && native
    if (reusable && rlang::is_reference(value, previous)) return(previous_factor)
    result <- observed_factor(value)
    if (reusable) {
      previous <<- value
      previous_factor <<- result
    }
    result
  }
  facet_used <- !is.null(facet)
  plot_input <- data.frame(
    .facet = if (facet_used) role_factor(facet) else factor("All"),
    .cat_var = role_factor(cat_var),
    .group = role_factor(group)
  )
  cat_levels <- levels(plot_input$.cat_var)
  group_levels <- levels(plot_input$.group)
  facet_levels <- levels(plot_input$.facet)

  n_groups <- length(group_levels)
  total_gap <- stratum_args$gap * max(n_groups - 1L, 0L)
  if (y_type == "percent" && total_gap >= 1) {
    cli::cli_abort(
      "The total {.arg stratum_args$gap} space must be less than 1 in percent mode."
    )
  }

  # Count only observed facet/category pairs, keeping zero-count group strata.
  pair_columns <- c(".facet", ".cat_var")
  pair_ends <- NULL
  multiple_facets <- length(facet_levels) > 1L
  one_category <- multiple_facets && length(cat_levels) == 1L
  shared_pairs <- multiple_facets && nrow(plot_input) >= 1024L &&
    rlang::is_reference(plot_input$.facet, plot_input$.cat_var)
  pair_id <- if (one_category) {
    as.integer(plot_input$.facet)
  } else if (!multiple_facets || shared_pairs) {
    as.integer(plot_input$.cat_var)
  } else if (as.double(length(cat_levels)) * length(facet_levels) <= .Machine$integer.max) {
    codes <- as.integer(plot_input$.cat_var) + (as.integer(plot_input$.facet) - 1L) * length(cat_levels)
    if (length(codes) >= 128L && isFALSE(is.unsorted(codes, strictly = TRUE))) {
      structure(seq_along(codes), n = length(codes))
    } else if (length(codes) >= 1024L &&
               (isFALSE(is.unsorted(codes)) ||
                (isTRUE(codes[[1L]] > codes[[length(codes)]]) &&
                 isFALSE(is.unsorted(-codes[seq.int(1L, length(codes), length.out = 32L)])) &&
                 isFALSE(is.unsorted(-codes))))) {
      sizes <- if ("vec_run_sizes" %in% getNamespaceExports("vctrs")) {
        getExportedValue("vctrs", "vec_run_sizes")(codes)
      } else diff(c(0L, which(diff(codes) != 0L), length(codes)))
      if (length(sizes) < length(codes)) pair_ends <- cumsum(sizes)
      structure(rep.int(seq_along(sizes), sizes), n = length(sizes))
    } else vctrs::vec_group_id(codes)
  } else {
    vctrs::vec_group_id(plot_input[pair_columns])
  }
  n_pairs <- if (one_category) length(facet_levels) else
    if (multiple_facets && !shared_pairs) attr(pair_id, "n") else length(cat_levels)
  n_strata <- as.double(n_pairs) * n_groups
  n_gaps <- if (stratum_args$gap > 0) max(0L, n_groups - 1L) else 0L
  if (n_strata + as.double(n_pairs) * n_gaps >= 2^31) {
    cli::cli_abort("The alluvial stratum grid must contain fewer than 2^31 cells. Reduce the number of categories or groups.")
  }
  unique_pairs <- n_pairs == length(pair_id)
  if (one_category) {
    facet_codes <- seq_len(n_pairs)
    category_codes <- rep.int(1L, n_pairs)
  } else if (shared_pairs) {
    facet_codes <- category_codes <- seq_len(n_pairs)
  } else if (multiple_facets) {
    pairs <- if (unique_pairs) plot_input[pair_columns] else if (length(pair_ends)) {
      plot_input[pair_ends, pair_columns]
    } else plot_input[!duplicated(pair_id, nmax = n_pairs), pair_columns]
    facet_codes <- as.integer(pairs$.facet)
    category_codes <- as.integer(pairs$.cat_var)
    pair_order <- if (!isFALSE(is.unsorted(category_codes, strictly = TRUE))) {
      order(category_codes, facet_codes)
    }
    if (length(pair_order) && is.unsorted(pair_order)) {
      facet_codes <- facet_codes[pair_order]
      category_codes <- category_codes[pair_order]
      pair_rank <- integer(length(pair_order))
      pair_rank[pair_order] <- seq_along(pair_order)
      pair_id <- pair_rank[pair_id]
    }
  } else {
    facet_codes <- rep.int(1L, n_pairs)
    category_codes <- seq_len(n_pairs)
  }
  count_id <- if (n_groups == 1L) pair_id else if (n_pairs == 1L) {
    plot_input$.group
  } else pair_id + (as.integer(plot_input$.group) - 1L) * as.integer(n_pairs)
  stratum_counts <- if (n_strata == 1L) nrow(plot_input) else
    if (unique_pairs && n_groups == 1L) rep.int(1L, n_pairs) else if (unique_pairs) {
      counts <- integer(n_strata)
      counts[count_id] <- 1L
      counts
    } else tabulate(count_id, n_pairs * n_groups)
  pair_totals <- if (n_groups == 1L) stratum_counts else if (unique_pairs) {
    rep.int(1L, n_strata)
  } else if (n_pairs == 1L) {
    rep.int(nrow(plot_input), n_groups)
  } else if (n_strata <= nrow(plot_input) / 8L) {
    totals <- .rowSums(stratum_counts, n_pairs, n_groups)
    rep.int(as.integer(totals), n_groups)
  } else rep.int(tabulate(pair_id, n_pairs), n_groups)
  stat <- data.frame(
    .facet = structure(if (n_groups == 1L) facet_codes else rep.int(facet_codes, n_groups),
                       levels = facet_levels, class = "factor"),
    .cat_var = structure(if (n_groups == 1L) category_codes else rep.int(category_codes, n_groups),
                         levels = cat_levels, class = "factor"),
    .group = structure(if (n_pairs == 1L) seq_len(n_groups) else rep(seq_len(n_groups), each = n_pairs),
                       levels = group_levels, class = "factor"),
    count = stratum_counts,
    group_total = pair_totals
  )
  stat$percent <- if (n_groups == 1L) rep.int(1, n_pairs) else stat$count / stat$group_total
  stat$.is_gap <- FALSE

  stat$.y <- if (y_type == "percent") {
    if (total_gap == 0) stat$percent else stat$percent * (1 - total_gap)
  } else {
    stat$count
  }

  stat$.label <- NA_character_
  show_label <- if (label_args$style != "none") {
    if (n_groups == 1L) seq_len(nrow(stat)) else if (label_args$min_pct == 0) {
      which(stat$count > 0)
    } else if (nrow(stat) < 32L || max(stat$percent) >= label_args$min_pct) {
      which(stat$percent >= label_args$min_pct)
    }
  }
  if (length(show_label)) {
    style <- label_args$style
    all_labels <- length(show_label) == nrow(stat)
    group_name <- if (n_groups == 1L) group_levels[1L] else if (all_labels) {
      rep(group_levels, each = n_pairs)
    } else as.character(stat$.group[show_label])
    format_labels <- function(values, formatter, accuracy) {
      if (length(values) > 1024L && isTRUE(values[[1L]] == values[[length(values)]] &&
          min(values) == max(values))) {
        return(formatter(values[[1L]], accuracy = accuracy))
      }
      if (length(values) > 1024L && .pal_use_unique(values)) {
        sizes <- if (isFALSE(is.unsorted(values)) &&
                     "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
          getExportedValue("vctrs", "vec_run_sizes")(values)
        }
        if (length(sizes) && length(sizes) < length(values) / 2L) {
          return(rep.int(formatter(values[cumsum(sizes)], accuracy = accuracy), sizes))
        }
        distinct <- unique(values)
        if (length(distinct) < length(values) / 2L) {
          return(formatter(distinct, accuracy = accuracy)[match(values, distinct)])
        }
      }
      formatter(values, accuracy = accuracy)
    }
    if (style %in% c("count_percent", "count_percent_wrap", "count")) {
      count <- if (all_labels) stat$count else stat$count[show_label]
      count_text <- format_labels(count, scales::comma, 1)
    }
    if (style %in% c("count_percent", "count_percent_wrap", "percent")) {
      proportion <- if (all_labels) stat$percent else stat$percent[show_label]
      pct_text <- if (n_groups == 1L) scales::percent(1, accuracy = label_args$pct_accuracy) else
        format_labels(proportion, scales::percent, label_args$pct_accuracy)
    }
    stat$.label[show_label] <- switch(
      style,
      count_percent = sprintf("%s (%s, %s)", group_name, count_text, pct_text),
      count_percent_wrap = sprintf(
        "%s\n%s (%s)", group_name, count_text, pct_text
      ),
      count = sprintf("%s (%s)", group_name, count_text),
      percent = sprintf("%s %s", group_name, pct_text),
      name = group_name,
      none = NA_character_
    )
  }

  all_group_levels <- group_levels
  gap_names <- character()
  if (stratum_args$gap > 0 && length(group_levels) > 1L) {
    gap_names <- utils::tail(make.unique(c(
      group_levels, paste0(".gap_", seq_len(length(group_levels) - 1L))
    )), length(group_levels) - 1L)
    # The first group contains one row for every observed facet/category pair.
    observed <- stat[seq_len(n_pairs), c(".facet", ".cat_var", "group_total"), drop = FALSE]
    gap_height <- stratum_args$gap
    if (y_type == "count") {
      if (one_category) {
        gap_height <- gap_height * observed$group_total
      } else if (multiple_facets) {
        max_total <- tapply(observed$group_total, observed$.facet, max)
        gap_height <- gap_height * unname(max_total[as.integer(observed$.facet)])
      } else {
        gap_height <- gap_height * max(observed$group_total)
      }
    }
    n_gaps <- length(gap_names)
    all_group_levels <- character(length(group_levels) + n_gaps)
    group_codes <- seq.int(1L, length(all_group_levels), by = 2L)
    gap_codes <- seq.int(2L, length(all_group_levels), by = 2L)
    all_group_levels[group_codes] <- group_levels
    all_group_levels[gap_codes] <- gap_names
    stat$.group <- structure(rep(group_codes, each = n_pairs),
                             levels = all_group_levels, class = "factor")
    gap_rows <- data.frame(
      .facet = if (n_gaps == 1L) observed$.facet else rep.int(observed$.facet, n_gaps),
      .cat_var = if (n_gaps == 1L) observed$.cat_var else rep.int(observed$.cat_var, n_gaps),
      .group = structure(rep(gap_codes, each = n_pairs), levels = all_group_levels,
                         class = "factor"),
      count = 0,
      group_total = if (n_gaps == 1L) observed$group_total else rep.int(observed$group_total, n_gaps),
      percent = 0,
      .is_gap = TRUE,
      .y = rep_len(gap_height, n_pairs * n_gaps),
      .label = NA_character_
    )
    stat <- rbind(stat, gap_rows)
  }

  real_colors <- if (!is.null(names(color))) {
    if (!is.null(dim(color))) cli::cli_abort("Named {.arg color} must be one-dimensional.")
    color_names <- names(color)
    if (anyNA(color_names) || anyDuplicated(color_names) ||
        (any(!nzchar(color_names)) && !"" %in% group_levels)) {
      cli::cli_abort("Named {.arg color} must have unique, non-empty names, except for an observed empty group.")
    }
    idx <- match(group_levels, color_names)
    if (anyNA(idx)) {
      cli::cli_abort("Named {.arg color} must cover every observed group.")
    }
    .resolve_color_values(color[idx], "color")
  } else {
    stats::setNames(.resolve_color(color, n = length(group_levels)), group_levels)
  }
  gap_colors <- stats::setNames(
    rep("transparent", length(gap_names)),
    gap_names
  )

  plot <- ggplot2::ggplot(
    stat,
    ggplot2::aes(
      x = .data$.cat_var,
      y = .data$.y,
      alluvium = .data$.group,
      stratum = .data$.group,
      fill = .data$.group
    )
  ) +
    ggalluvial::geom_alluvium(
      alpha = flow_args$alpha,
      width = stratum_args$width,
      curve_type = flow_args$curve_type
    ) +
    ggalluvial::geom_stratum(
      width = stratum_args$width,
      color = stratum_args$color,
      linewidth = stratum_args$linewidth
    )

  if (facet_used) {
    plot <- plot +
      ggplot2::facet_wrap(
        stats::as.formula("~ .facet"),
        nrow = facet_args$nrow,
        ncol = facet_args$ncol,
        scales = facet_args$scales
      )
  }

  if (length(show_label) && any(!is.na(stat$.label))) {
    # Non-missing inputs keep gap strata in the stat; hide their labels afterward.
    label_mapping <- ggplot2::aes(label = stage(
      start = ifelse(is.na(.data$.label), "", paste0("1", .data$.label)),
      after_stat = ifelse(
        nzchar(.data$label), substring(.data$label, 2L), NA_character_
      )
    ))
    if (label_args$box) {
      plot <- plot + ggalluvial::stat_stratum(
        geom = "label", mapping = label_mapping,
        size = label_args$size, color = label_args$color,
        fill = label_args$fill, alpha = label_args$alpha,
        na.rm = TRUE, show.legend = FALSE
      )
    } else {
      plot <- plot + ggalluvial::stat_stratum(
        geom = "text", mapping = label_mapping,
        size = label_args$size, color = label_args$color,
        alpha = label_args$alpha, na.rm = TRUE, show.legend = FALSE
      )
    }
  }

  thm <- .resolve_theme(theme_use)
  plot <- plot +
    ggplot2::scale_fill_manual(
      values = c(real_colors, gap_colors),
      breaks = group_levels
    ) +
    ggplot2::labs(x = cat_var, y = NULL, fill = group) +
    ggplot2::guides(
      fill = ggplot2::guide_legend(ncol = as.integer(legend_args$ncol))
    ) +
    thm +
    (if (missing(theme_use) || is.null(theme_use) || !"axis.text" %in% names(thm))
      ggplot2::theme(axis.text = ggplot2::element_text(colour = "black"))) +
    ggplot2::theme(
      legend.position = legend_args$position,
      legend.title = ggplot2::element_blank(),
      axis.title = ggplot2::element_blank(),
      axis.ticks.y = ggplot2::element_blank(),
      axis.line.y = ggplot2::element_blank()
    )
  if (y_type == "percent") {
    plot <- plot + ggplot2::scale_y_continuous(labels = scales::label_percent())
  }

  if (!is.null(save)) {
    if (!is.list(save)) {
      cli::cli_abort("{.arg save} must be `NULL` or a named list.")
    }
    if (length(save) > 0L) {
      save_names <- names(save)
      if (
        is.null(save_names) ||
          any(is.na(save_names)) ||
          any(!nzchar(save_names))
      ) {
        cli::cli_abort(
          "Every element of {.arg save} must have a non-empty name."
        )
      }
      if (anyDuplicated(save_names)) {
        cli::cli_abort("{.arg save} must not contain duplicate names.")
      }
      unknown_save <- setdiff(save_names, c("filename", "width", "height"))
      if (length(unknown_save) > 0L) {
        cli::cli_abort(
          "{.arg save} has unknown field{?s}: {.val {unknown_save}}."
        )
      }
    }
  }

  plot <- .apply_fmt_text(plot, fmt_text)
  .save_sized(
    plot, save,
    c(max(4, 1.6 * length(cat_levels)),
      max(4, 0.45 * length(group_levels))),
    lead = "alluvial plot laid out for",
    filename = "Figure X. Alluvial plot.pdf"
  )
}

.alluvial_calendar_runs <- function(value) {
  calendar <- identical(class(value), "Date") || identical(class(value), c("POSIXct", "POSIXt"))
  n <- length(value)
  if (!calendar || n < 1024L) return(NULL)
  raw <- unclass(value)
  probe <- seq.int(1L, n - 1L, length.out = 32L)
  if (sum(raw[probe] == raw[probe + 1L], na.rm = TRUE) >= 24L &&
      "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
    runs <- getExportedValue("vctrs", "vec_run_sizes")(raw)
    if (length(runs) < n / 4L) runs
  }
}
