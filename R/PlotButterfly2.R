# =============================================================================
# PlotButterfly2.R -- Long-format butterfly plot (violin / box / beeswarm)
# =============================================================================

#' Butterfly Plot from Long-Format Data
#'
#' Create a butterfly (back-to-back) plot from a single long-format data frame.
#' The \code{group.by} column (exactly 2 levels) defines the left/right panels.
#' An optional \code{fill.by} column adds a dodge dimension.
#' Plain numeric categories use extra label precision when their usual
#' character representations coincide. Use the displayed labels for custom
#' category orders and named palettes.
#'
#' Five plot types are available:
#' \itemize{
#'   \item \code{"violin_box"}: violin + boxplot overlay (default).
#'   \item \code{"violin"}: violin only.
#'   \item \code{"box"}: boxplot only.
#'   \item \code{"beeswarm"}: deterministic beeswarm points
#'     (\code{\link[ggbeeswarm]{geom_beeswarm}}).
#'   \item \code{"beeswarm_quasirandom"}: quasi-random beeswarm points
#'     (\code{\link[ggbeeswarm]{geom_quasirandom}}).
#' }
#'
#' @param data Data frame in long format. Each row is one observation.
#' @param stat.by Character. Column for the y-axis categories.
#' @param value.by Character. Column for the continuous x-axis value.
#' @param group.by Character. Column defining the left/right panels
#'   (must have exactly 2 unique levels).
#' @param fill.by Character or \code{NULL}. Column for dodge grouping.
#'   Default \code{NULL}.
#'   Gradient-coloured beeswarm modes share shapes across panels and support
#'   at most four observed, non-missing categories; additional categories error.
#' @param type Chart type: \code{"violin_box"} (default), \code{"violin"},
#'   \code{"box"}, \code{"beeswarm"}, or \code{"beeswarm_quasirandom"}.
#'   Box-only output contains no violin layer, including without \code{fill.by}.
#' @param levels Display order for y-axis categories. One of:
#'   \code{NULL} (default), \code{"up"} (ascending by mean),
#'   \code{"down"} (descending), or a character vector.
#' @param palette Colour palette for \code{fill.by} levels. Default
#'   \code{NULL} uses \code{pal_lancet}.
#'   Category mappings are resolved across both panels; value gradients share
#'   the full selected data range.
#'   Named vectors match categories by name in both panels. Without
#'   \code{fill.by}, non-beeswarm types match names to \code{stat.by} categories.
#'   Unnamed vectors follow the category order and are recycled when needed.
#' @param alpha Numeric 0--1. Fill/point transparency. Default 0.85.
#' @param box.width Numeric. Boxplot width. Default 0.15.
#' @param add_point Logical. Overlay jittered points (violin/box modes)?
#'   Default \code{FALSE}.
#' @param pt.size Numeric. Point size. Default 0.8.
#' @param pt.alpha Numeric. Point alpha. Default 0.5.
#' @param violin.scale Character. How violin widths are scaled:
#'   \code{"width"} (default), \code{"area"}, or \code{"count"}.
#'   Applies with or without \code{fill.by}.
#' @param dodge.width Numeric. Dodge width. Default 0.8.
#' @param color_by Character. Beeswarm colouring mode when
#'   \code{fill.by = NULL}: \code{"fixed"} (default, single colour) or
#'   \code{"logFC"} (gradient by \code{value.by}).
#' @param fixed_color Character. Point colour for \code{color_by = "fixed"}.
#'   Default \code{"#f33131"}.
#' @param gradient_colors Character vector of length 3 (low, mid, high)
#'   for \code{color_by = "logFC"}. Default
#'   \code{c("#2166AC", "white", "#B2182B")}.
#' @param cex Numeric. Beeswarm point spacing (passed to
#'   \code{geom_beeswarm}). Default 0.3.
#' @param ref.line Numeric or \code{NULL}. Reference line. Default
#'   \code{NULL}.
#' @param ref.color Character. Reference line colour. Default
#'   \code{"#bf1a2c"}.
#' @param text.colors Character vector. Per-variable y-axis colours.
#'   Default \code{NULL}.
#' @param left.title,right.title Character. Panel titles. Default
#'   \code{NULL} (auto from \code{group.by} levels).
#' @param left.title.color,right.title.color Character. Title colours.
#'   Default \code{"#f04625"} / \code{"#00a8ee"}.
#' @param title Character. Overall title. Default \code{NULL}.
#' @param xlab Character. X-axis label. Default \code{NULL}.
#' @param base_size Numeric. Base font size. Default 14.
#' @param legend.position Legend position. Default \code{"bottom"}.
#' @param legend_theme A ggplot2 theme object. Default \code{NULL}.
#' @param width,height Numeric. Output size in inches. Default 12 / 8.
#' @param filename Character or \code{NULL}. Save path. Default
#'   \code{NULL}.
#'
#' @return A \code{patchwork} object.
#'   Only columns used for plotting are retained in the returned object.
#'
#' @examples
#' set.seed(1)
#' df <- data.frame(
#'   celltype   = rep(LETTERS[1:5], each = 40, times = 4),
#'   logFC      = rnorm(800),
#'   method     = rep(rep(c("scMMR", "miloR"), each = 200), 2),
#'   comparison = rep(c("PHPT", "SHPT"), each = 400)
#' )
#'
#' # Violin + boxplot (default)
#' PlotButterfly2(df, stat.by = "celltype", value.by = "logFC",
#'                group.by = "method", fill.by = "comparison",
#'                ref.line = 0)
#'
#' # Beeswarm with dodge
#' PlotButterfly2(df, stat.by = "celltype", value.by = "logFC",
#'                group.by = "method", fill.by = "comparison",
#'                type = "beeswarm_quasirandom", ref.line = 0)
#'
#' # Beeswarm with gradient colour
#' PlotButterfly2(df[df$comparison == "PHPT", ],
#'                stat.by = "celltype", value.by = "logFC",
#'                group.by = "method", type = "beeswarm",
#'                color_by = "logFC", ref.line = 0)
#'
#' @seealso \code{\link{PlotButterfly}}
#' @importFrom ggplot2 ggplot aes geom_violin geom_boxplot geom_jitter
#'   geom_vline scale_fill_manual scale_color_manual scale_color_gradient2
#'   scale_x_continuous scale_y_discrete position_dodge labs
#'   element_text element_blank element_line
#' @importFrom patchwork plot_annotation
#' @export
#' @family plot
PlotButterfly2 <- function(
    data,
    stat.by    = NULL,
    value.by   = NULL,
    group.by   = NULL,
    fill.by    = NULL,
    type       = c("violin_box", "violin", "box",
                    "beeswarm", "beeswarm_quasirandom"),
    levels     = NULL,
    palette    = NULL,
    alpha      = 0.85,
    box.width  = 0.15,
    add_point  = FALSE,
    pt.size    = 0.8,
    pt.alpha   = 0.5,
    violin.scale = "width",
    dodge.width = 0.8,
    # ---- beeswarm-specific ----
    color_by   = c("fixed", "logFC"),
    fixed_color = "#f33131",
    gradient_colors = c("#2166AC", "white", "#B2182B"),
    cex        = 0.3,
    # ---- reference line ----
    ref.line   = NULL,
    ref.color  = "#bf1a2c",
    text.colors = NULL,
    left.title  = NULL,
    right.title = NULL,
    left.title.color  = "#f04625",
    right.title.color = "#00a8ee",
    title       = NULL,
    xlab        = NULL,
    base_size   = 14,
    legend.position = "bottom",
    legend_theme    = NULL,
    width       = 12,
    height      = 8,
    filename    = NULL
) {
  if (!is.null(filename)) .check_plot_filename(filename)

  # ---- Validation ----
  type <- match.arg(type)
  color_by <- match.arg(color_by)
  is_beeswarm <- type %in% c("beeswarm", "beeswarm_quasirandom")
  if (!is_beeswarm && (!is.logical(add_point) || !is.null(dim(add_point)) ||
      length(add_point) != 1L || is.na(add_point)))
    cli::cli_abort("{.arg add_point} must be TRUE or FALSE.")
  for (arg in c("alpha", "dodge.width", if (is_beeswarm) "cex",
                if (type %in% c("violin_box", "box")) "box.width",
                if (is_beeswarm || add_point) c("pt.size", "pt.alpha"))) {
    value <- get(arg)
    if (!is.numeric(value) || is.object(value) || !is.null(dim(value)) || length(value) != 1L ||
        !is.finite(value) || value < 0 || (arg %in% c("alpha", "pt.alpha") && value > 1))
      cli::cli_abort("{.arg {arg}} must be a finite scalar in its allowed range.")
  }

  .save_result <- function(plot) {
    if (!is.null(filename)) {
      existed <- file.exists(filename)
      ggplot2::ggsave(filename, plot, width = width, height = height, dpi = 300, bg = "white")
      .cat_saved("PlotButterfly2: the plot has been saved to", filename,
                 sprintf("%sx%s in", format(width), format(height)), existed,
                 toupper(tools::file_ext(filename)))
    }
    plot
  }

  for (arg in c("stat.by", "value.by", "group.by", "fill.by")) {
    val <- get(arg)
    if (arg == "fill.by" && is.null(val)) next
    if (!is.character(val) || !is.null(dim(val)) || length(val) != 1L ||
        is.na(val) || !nzchar(val))
      cli::cli_abort("{.arg {arg}} must be a single non-missing column name.")
    if (!val %in% names(data))
      cli::cli_abort("Column {.val {val}} not found in {.arg data}.")
  }
  if (anyNA(names(data)) || any(!nzchar(names(data))) || anyDuplicated(names(data)))
    cli::cli_abort("{.arg data} must have unique, non-missing, non-empty column names.")
  columns <- unique(c(stat.by, value.by, group.by, fill.by))
  data <- if (inherits(data, "data.table")) {
    vctrs::new_data_frame(stats::setNames(lapply(columns, function(nm) data[[nm]]), columns),
                          n = nrow(data))
  } else if (identical(class(data), c("tbl_df", "tbl", "data.frame"))) {
    as.data.frame(data[columns])
  } else {
    as.data.frame(data)[, columns, drop = FALSE]
  }
  unsupported <- vapply(data, function(value) !is.null(dim(value)), logical(1))
  if (any(unsupported))
    cli::cli_abort("Columns must be one-dimensional: {.val {names(data)[unsupported]}}.")
  if (is.complex(data[[value.by]]) || is.list(data[[value.by]]))
    cli::cli_abort("Column {.val {value.by}} must contain a real vector.")

  if (is_beeswarm && !requireNamespace("ggbeeswarm", quietly = TRUE))
    cli::cli_abort("Package {.pkg ggbeeswarm} is required for beeswarm types.")

  # ---- Filter NA / "Mixed" ----
  .register_integer64(data[[stat.by]])
  .register_integer64(data[[value.by]])
  category <- data[[stat.by]]
  if (identical(class(category), "factor") ||
      identical(class(category), c("ordered", "factor"))) {
    labels <- levels(category)
    rejected <- which(is.na(labels) | labels == "Mixed")
    keep <- if (anyNA(category)) !is.na(category) else TRUE
    if (length(rejected)) keep <- keep & !as.integer(category) %in% rejected
  } else if (is.character(category) && !is.object(category) && is.null(dim(category))) {
    clean <- !anyNA(category) && match("Mixed", category, nomatch = 0L) == 0L
    keep <- if (clean) TRUE else !is.na(category) & category != "Mixed"
  } else {
    categories <- as.character(category)
    keep <- !is.na(category) & !is.na(categories) & categories != "Mixed"
  }
  if (!all(keep)) data <- data[keep, , drop = FALSE]

  value_name <- value.by
  if (".data" %in% names(data)) {
    alias <- utils::tail(make.unique(c(names(data), ".butterfly_data")), 1L)
    data[[alias]] <- data[[".data"]]
    if (stat.by == ".data") stat.by <- alias
    if (value.by == ".data") value.by <- alias
    if (group.by == ".data") group.by <- alias
    if (identical(fill.by, ".data")) fill.by <- alias
  }
  if (value.by %in% c(stat.by, fill.by, group.by)) {
    alias <- utils::tail(make.unique(c(names(data), ".score")), 1L)
    data[[alias]] <- data[[value.by]]
    value.by <- alias
  }
  previous_category <- previous_label <- NULL
  for (col in unique(c(stat.by, fill.by, group.by))) {
    value <- data[[col]]
    reusable <- length(value) >= 1024L &&
      ((!is.object(value) && is.atomic(value)) || identical(class(value), "Date") ||
       identical(class(value), c("POSIXct", "POSIXt")))
    if (reusable && rlang::is_reference(value, previous_category)) {
      data[[col]] <- previous_label
      next
    }
    labels <- .butterfly_category_labels(value)
    data[[col]] <- if (inherits(labels, "Period")) as.character(labels) else labels
    if (reusable) {
      previous_category <- value
      previous_label <- data[[col]]
    }
  }
  if (inherits(data[[value.by]], "haven_labelled")) {
    data[[value.by]] <- vctrs::vec_data(.scatter_axis_values(data[[value.by]]))
  }

  # ---- Two groups ----
  group <- data[[group.by]]
  factor_group <- identical(class(group), "factor") || identical(class(group), c("ordered", "factor"))
  logical_group <- is.logical(group) && !is.object(group) && length(group) >= 1024L &&
    !anyNA(group)
  time_group <- length(group) >= 1024L && (identical(class(group), "Date") ||
    identical(class(group), c("POSIXct", "POSIXt")))
  wing_codes <- if (factor_group) as.integer(group) else if (time_group) unclass(group) else
    if (logical_group) group else as.character(group)
  ordered_time <- if (time_group) {
    n <- length(wing_codes)
    descending <- isTRUE(wing_codes[[1L]] > wing_codes[[n]]) &&
      isFALSE(is.unsorted(-wing_codes[seq.int(1L, n, length.out = 32L)]))
    keys <- if (descending) -wing_codes else wing_codes
    if (isFALSE(is.unsorted(keys))) keys
  }
  observed <- if (logical_group) {
    first <- wing_codes[[1L]]
    both <- first != wing_codes[[length(wing_codes)]] || if (first) !all(wing_codes) else any(wing_codes)
    if (both) c(first, !first) else first
  } else if (factor_group && nlevels(group) == 2L && length(wing_codes) &&
      !anyNA(wing_codes) &&
      (wing_codes[[1L]] != wing_codes[[length(wing_codes)]] ||
       (min(wing_codes) == 1L && max(wing_codes) == 2L))) {
    c(wing_codes[1L], 3L - wing_codes[1L])
  } else if (!is.null(ordered_time)) {
    first <- wing_codes[[1L]]
    n <- length(wing_codes)
    last <- wing_codes[[n]]
    edge <- findInterval(ordered_time[[1L]], ordered_time)
    if (edge == n) first else if (wing_codes[[edge + 1L]] == last) c(first, last) else unique(wing_codes)
  } else unique(wing_codes)
  groups <- if (factor_group) base::levels(group)[observed] else if (time_group) {
    as.character(.scatter_margin_limits(observed, group))
  } else as.character(observed)
  if (anyNA(groups)) cli::cli_abort("{.arg group.by} must not contain missing group values.")
  if (length(groups) != 2L)
    cli::cli_abort("{.arg group.by} must have exactly 2 levels, got {length(groups)}.")

  if (is.null(left.title))  left.title  <- groups[1]
  if (is.null(right.title)) right.title <- groups[2]

  # ==================================================================
  # Path A: fill.by = NULL AND non-beeswarm → delegate to PlotButterfly
  # ==================================================================
  if (is.null(fill.by) && !is_beeswarm) {
    category <- data[[stat.by]]
    adjacent_wings <- !is.null(ordered_time) && edge < length(wing_codes) &&
      wing_codes[[edge + 1L]] == observed[[2L]]
    if (adjacent_wings) {
      left <- seq_len(edge)
      right <- seq.int(edge + 1L, length(wing_codes))
    } else {
      left <- which(wing_codes == observed[1L])
      right <- which(wing_codes == observed[2L])
    }
    simple_factor <- identical(class(category), "factor") ||
      identical(class(category), c("ordered", "factor"))
    one_category <- simple_factor && nlevels(category) == 1L
    if (simple_factor) {
      categories <- levels(category)
      codes <- if (!one_category) as.integer(category)
    } else {
      category <- as.character(category)
      n <- length(category)
      one_category <- n >= 1024L && identical(category[[1L]], category[[n]]) &&
        grepl("^[ -~]*$", category[[1L]], useBytes = TRUE) && isTRUE(all(category == category[[1L]]))
      if (one_category) {
        categories <- category[1L]
      } else {
        ids <- vctrs::vec_group_id(category)
        n_categories <- attr(ids, "n")
        codes <- as.integer(ids)
        categories <- if (n_categories == n) category else
          if (n_categories == 1L) category[1L] else category[!duplicated(codes, nmax = n_categories)]
      }
    }
    common <- if (one_category) 1L else intersect(codes[left], codes[right])
    if (!length(common)) cli::cli_abort("No common {.arg stat.by} categories.")
    .to_wide <- function(index) {
      rows <- if (one_category) list(index) else if (length(common) == 1L && !anyNA(common)) {
        list(index[which(codes[index] == common)])
      } else {
        selected <- structure(match(codes[index], common),
                              levels = as.character(common), class = "factor")
        split(index, selected)
      }
      padding <- seq_len(max(lengths(rows)))
      scores <- data[[value.by]]
      mat <- lapply(rows, function(idx) {
        if (length(idx) < length(padding)) idx <- idx[padding]
        scores[idx]
      })
      names(mat) <- categories[common]
      if (all(vapply(mat, function(x) is.null(attributes(x)), logical(1L)))) {
        return(vctrs::new_data_frame(mat, n = length(padding)))
      }
      out <- as.data.frame(unname(mat))
      names(out) <- names(mat)
      out
    }

    combined <- PlotButterfly(
      type = "violin",
      data.left  = .to_wide(left),
      data.right = .to_wide(right),
      left.title = left.title, right.title = right.title,
      levels = levels, palette = palette, alpha = alpha,
      add_box = (type %in% c("violin_box", "box")), box.width = box.width,
      add_point = add_point, pt.size = pt.size, pt.alpha = pt.alpha,
      ref.line = ref.line, ref.color = ref.color,
      text.colors = text.colors,
      left.title.color = left.title.color,
      right.title.color = right.title.color,
      title = title, xlab = xlab, base_size = base_size,
      legend.position = legend.position, legend_theme = legend_theme,
      width = width, height = height, filename = NULL
    )
    if (type != "box" && identical(violin.scale, "area")) {
      return(.save_result(combined))
    }
    for (i in seq_len(length(combined))) {
      panel <- combined[[i]]
      violin <- which(vapply(panel$layers, function(layer) {
        inherits(layer$geom, "GeomViolin")
      }, logical(1L)))
      if (type == "box") {
        panel$layers <- panel$layers[-violin]
        # Standalone boxes use category fills instead of white overlay fills.
        panel$layers[[1]]$aes_params$fill <- NULL
      } else {
        for (j in violin) {
          panel$layers[[j]] <- ggplot2::geom_violin(
            mapping = panel$layers[[j]]$mapping, trim = FALSE, alpha = alpha, scale = violin.scale)
        }
      }
      combined[[i]] <- panel
    }
    return(.save_result(combined))
  }

  # ==================================================================
  # Path B: fill.by specified OR beeswarm types → build directly
  # ==================================================================

  # Factor fill.by if specified
  if (!is.null(fill.by) && !is.factor(data[[fill.by]])) {
    fill_values <- data[[fill.by]]
    plain_fill <- is.null(attributes(fill_values)) &&
      typeof(fill_values) %in% c("character", "logical", "integer")
    data[[fill.by]] <- if (plain_fill && length(fill_values) >= 1024L) {
      .scatter_group_factor(fill_values)
    } else factor(fill_values, levels = unique(fill_values))
  }

  # ---- Resolve levels (y-axis order) ----
  if (is.character(levels) && length(levels) == 1L &&
      levels %in% c("up", "down")) {
    agg <- stats::aggregate(
      data[[value.by]],
      by = list(.cat = data[[stat.by]]),
      FUN = function(x) .mean_plot_values(abs(x))
    )
    agg <- agg[order(agg$x, decreasing = (levels == "down")), ]
    var_order <- as.character(agg$.cat)
  } else if (!is.null(levels)) {
    var_order <- levels
  } else {
    category <- data[[stat.by]]
    ordinary <- identical(class(category), "factor") || identical(class(category), c("ordered", "factor"))
    var_order <- if (ordinary) unique(levels(category)[unique(as.integer(category))]) else
      unique(as.character(category))
  }
  category <- data[[stat.by]]
  aligned <- (identical(class(category), "factor") || identical(class(category), c("ordered", "factor"))) &&
    identical(base::levels(category), var_order) && !anyNA(var_order) && !anyDuplicated(var_order) &&
    all(names(attributes(category)) %in% c("names", "levels", "class"))
  if (!aligned) data[[stat.by]] <- factor(category, levels = var_order)

  # ---- Resolve palette ----
  has_fill <- !is.null(fill.by)
  if (has_fill) {
    if (!is.null(palette) && (!is.atomic(palette) || !is.null(dim(palette))))
      cli::cli_abort("{.arg palette} must be a one-dimensional vector.")
    palette_names <- names(palette)
    if (!is.null(palette_names) && (anyNA(palette_names) || anyDuplicated(palette_names) ||
        (any(!nzchar(palette_names)) && !"" %in% levels(data[[fill.by]]))))
      cli::cli_abort("Named {.arg palette} must have unique, non-missing category names.")
    n_fill <- nlevels(data[[fill.by]])
    if (is.null(palette)) {
      cols <- as.character(pal_lancet[seq_len(min(n_fill, length(pal_lancet)))])
    } else if (length(palette) == 1L &&
               palette %in% names(getExportedValue("UtilsR", "palette_list"))) {
      cols <- as.character(pal_get(palette, n = n_fill))
    } else {
      cols <- stats::setNames(as.character(palette), names(palette))
    }
    if (is.null(names(cols))) {
      if (length(cols) < n_fill) cols <- rep_len(cols, n_fill)
      cols <- stats::setNames(cols[seq_len(n_fill)], levels(data[[fill.by]]))
    }
    if (!tryCatch({ grDevices::col2rgb(cols, alpha = TRUE); TRUE },
                  error = function(e) FALSE, warning = function(w) FALSE))
      cli::cli_abort("{.arg palette} must contain valid R colours.")
  } else {
    cols <- NULL
  }

  fill_keys <- if (has_fill) {
    value <- data[[fill.by]]
    if (identical(class(value), "factor") || identical(class(value), c("ordered", "factor"))) {
      tally <- .factor_tally(value)
      fill_seen <- levels(value)[tally$codes]
      missing_fill <- sum(tally$counts) < length(value)
    } else {
      fill_seen <- levels(value)[levels(value) %in% as.character(value)]
      missing_fill <- anyNA(value)
    }
    if (missing_fill && !anyNA(fill_seen)) c(fill_seen, NA_character_) else fill_seen
  }

  shape_values <- NULL
  if (has_fill && is_beeswarm && color_by == "logFC") {
    shape_levels <- fill_keys[!is.na(fill_keys)]
    if (length(shape_levels) > 4L)
      cli::cli_abort("Gradient-coloured beeswarm plots support at most 4 observed {.arg fill.by} categories.")
    shape_values <- stats::setNames(c(16, 17, 15, 18)[seq_along(shape_levels)], shape_levels)
  }

  gradient_limits <- NULL
  if (is_beeswarm && color_by == "logFC") {
    gradient_values <- data[[value.by]]
    bounds <- if (!is.object(gradient_values) && length(gradient_values)) c(min(gradient_values), max(gradient_values))
    if (length(bounds) && all(is.finite(bounds))) {
      gradient_limits <- bounds
    } else {
      finite <- is.finite(gradient_values)
      if (!all(finite)) gradient_values <- gradient_values[finite]
      if (length(gradient_values)) gradient_limits <- range(gradient_values)
    }
  }

  # ---- Per-variable y-axis label colours ----
  nvar <- length(var_order)
  if (is.null(text.colors)) text.colors <- "black"
  if (length(text.colors) > 1L && is.character(text.colors) && is.null(attributes(text.colors)) &&
      !is.na(text.colors[[1L]]) && Encoding(text.colors[[1L]]) != "bytes" &&
      identical(text.colors[[1L]], text.colors[[length(text.colors)]]) &&
      isTRUE(all(text.colors == text.colors[[1L]]))) {
    text.colors <- text.colors[1L]
  } else {
    if (length(text.colors) != 1L && length(text.colors) < nvar) {
      text.colors <- rep_len(text.colors, nvar)
    }
    if (length(text.colors) > 1L && length(unique(text.colors)) == 1L) {
      text.colors <- text.colors[1L]
    }
  }

  if (is.null(xlab)) xlab <- value_name

  # ---- Shared theme ----
  side_theme <- theme_my(base_size = base_size, border = FALSE,
                         legend.position = "none") +
    ggplot2::theme(
      axis.ticks.length = ggplot2::unit(2, "mm"),
      plot.title = ggplot2::element_text(
        hjust = 0.5, size = base_size + 2, face = "bold")
    )

  pos_d <- ggplot2::position_dodge(width = dodge.width, preserve = "single")

  # ---- Builder for one side ----
  .build_side <- function(side_data, negate, show_y, panel_title,
                          title_color) {
    # Left panel: use scale_x_reverse (not data negation) to preserve signs

    # Base aesthetics: beeswarm uses color/shape, not fill
    if (has_fill && !is_beeswarm) {
      p <- ggplot2::ggplot(
        side_data,
        ggplot2::aes(x = .data[[value.by]],
                     y = .data[[stat.by]],
                     fill = .data[[fill.by]])
      )
    } else {
      p <- ggplot2::ggplot(
        side_data,
        ggplot2::aes(x = .data[[value.by]],
                     y = .data[[stat.by]])
      )
    }

    legend_key <- if (negate && has_fill) TRUE else NA
    manual_limits <- function(values) {
      if (negate) intersect(fill_keys, c(names(values), NA_character_))
    }

    # ---- Violin layer ----
    if (type %in% c("violin", "violin_box")) {
      p <- p + ggplot2::geom_violin(position = pos_d, trim = FALSE,
                                     alpha = alpha, scale = violin.scale, show.legend = legend_key)
    }

    # ---- Boxplot layer ----
    if (type %in% c("box", "violin_box")) {
      if (type == "box") {
        p <- p + ggplot2::geom_boxplot(
          position = pos_d, width = box.width,
          outliers = FALSE, alpha = alpha, show.legend = legend_key
        )
      } else {
        p <- p + ggplot2::geom_boxplot(
          ggplot2::aes(group = interaction(.data[[stat.by]],
                                            .data[[fill.by]])),
          position = pos_d, width = box.width,
          outliers = FALSE, fill = "white", show.legend = FALSE
        )
      }
    }

    # ---- Beeswarm layer ----
    if (is_beeswarm) {
      bee_args <- list(size = pt.size, alpha = pt.alpha, show.legend = legend_key)

      # geom_beeswarm accepts cex; geom_quasirandom does not
      if (type == "beeswarm") bee_args$cex <- cex

      if (has_fill && color_by == "logFC") {
        # Gradient colour + shape by group + dodge
        bee_args$mapping <- ggplot2::aes(color = .data[[value.by]],
                                          shape = .data[[fill.by]])
        bee_args$dodge.width <- dodge.width
      } else if (has_fill) {
        # Colour by fill.by groups with dodge
        bee_args$mapping  <- ggplot2::aes(color = .data[[fill.by]])
        bee_args$dodge.width <- dodge.width
      } else if (color_by == "logFC") {
        # Gradient by value
        bee_args$mapping <- ggplot2::aes(color = .data[[value.by]])
      } else {
        # Fixed single colour
        bee_args$color <- fixed_color
      }

      geom_fn <- if (type == "beeswarm") {
        ggbeeswarm::geom_beeswarm
      } else {
        ggbeeswarm::geom_quasirandom
      }
      p <- p + do.call(geom_fn, bee_args)
    }

    # ---- Jittered points (violin/box modes only) ----
    if (!is_beeswarm && add_point) {
      p <- p + ggplot2::geom_jitter(
        position = ggplot2::position_jitterdodge(
          jitter.width = 0, dodge.width = dodge.width),
        size = pt.size, alpha = pt.alpha, show.legend = FALSE
      )
    }

    # ---- Reference line ----
    if (!is.null(ref.line)) {
      p <- p + ggplot2::geom_vline(
        xintercept = ref.line, linetype = "dashed",
        color = ref.color, linewidth = 0.8)
    }

    # ---- Axis adjustments ----
    if (negate) {
      p <- p +
        ggplot2::scale_x_reverse(
          expand = c(0, 0), position = "top") +
        ggplot2::scale_y_discrete(position = "right", drop = FALSE)
    } else {
      p <- p +
        ggplot2::scale_x_continuous(expand = c(0, 0), position = "top") +
        ggplot2::scale_y_discrete(drop = FALSE)
    }

    # ---- Colour / fill scales ----
    gradient_midpoint <- if (!is.null(ref.line)) ref.line else 0

    if (has_fill && is_beeswarm && color_by == "logFC") {
      # Gradient colour + shape by group
      p <- p +
        ggplot2::scale_color_gradient2(
          name = xlab,
          low = gradient_colors[1], mid = gradient_colors[2],
          high = gradient_colors[3], midpoint = gradient_midpoint,
          limits = gradient_limits
        ) +
        ggplot2::scale_shape_manual(values = shape_values, limits = manual_limits(shape_values))
    } else if (has_fill) {
      if (is_beeswarm) {
        p <- p + ggplot2::scale_color_manual(values = cols, limits = manual_limits(cols))
      } else {
        p <- p + ggplot2::scale_fill_manual(values = cols, limits = manual_limits(cols))
      }
    } else if (is_beeswarm && color_by == "logFC") {
      p <- p + ggplot2::scale_color_gradient2(
        name = xlab,
        low = gradient_colors[1], mid = gradient_colors[2],
        high = gradient_colors[3], midpoint = gradient_midpoint,
        limits = gradient_limits
      )
    }

    # ---- Theme ----
    p <- p +
      ggplot2::labs(title = panel_title,
                    x = if (!negate) xlab else NULL) +
      side_theme +
      ggplot2::theme(
        plot.title = ggplot2::element_text(color = title_color),
        axis.text.x = ggplot2::element_text(
          size = base_size, color = "black")
      )

    if (show_y) {
      p <- p + ggplot2::theme(
        axis.text.y = ggplot2::element_text(
          size = base_size, hjust = 0.5, colour = text.colors),
        axis.title.y = ggplot2::element_blank()
      )
    } else {
      p <- p + ggplot2::theme(
        axis.text.y = ggplot2::element_blank(),
        axis.title  = ggplot2::element_blank()
      )
    }
    p
  }

  # ---- Build left & right ----
  df_left <- data[wing_codes == observed[1L], , drop = FALSE]
  df_right <- data[wing_codes == observed[2L], , drop = FALSE]

  p_left <- .build_side(df_left,  negate = TRUE,  show_y = FALSE,
                        panel_title = left.title,
                        title_color = left.title.color)
  p_right <- .build_side(df_right, negate = FALSE, show_y = TRUE,
                         panel_title = right.title,
                         title_color = right.title.color)

  # Add legend to left panel
  show_legend <- has_fill || (is_beeswarm && color_by == "logFC")
  if (show_legend) {
    p_left <- p_left + ggplot2::theme(
      legend.position  = legend.position,
      legend.title     = ggplot2::element_blank(),
      legend.text      = ggplot2::element_text(
        size = base_size - 2, color = "black"),
      legend.key.size  = ggplot2::unit(0.5, "cm")
    )
    if (!is.null(legend_theme)) {
      p_left <- fmt_legend(p_left,
                           legend.position = legend.position,
                           legend_theme    = legend_theme)
    }
  }

  combined <- p_left + p_right
  if (!is.null(title)) {
    combined <- combined +
      patchwork::plot_annotation(
        title   = title,
        caption = xlab,
        theme   = ggplot2::theme(
          plot.title = ggplot2::element_text(
            hjust = 0.5, size = base_size + 2, face = "bold"),
          plot.caption = ggplot2::element_text(
            hjust = 0.5, size = base_size + 2))
      )
  }

  .save_result(combined)
}
