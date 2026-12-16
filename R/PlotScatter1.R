# =============================================================================
# PlotScatter1.R -- Grouped scatter plot with marginal boxplots
# =============================================================================

#' Grouped Scatter Plot with Marginal Boxplots
#'
#' Single-group scatter plot with top and right marginal boxplots (with jitter)
#' and optional annotation panel (PERMANOVA / correlation). Suitable for
#' PCoA/NMDS ordination or gene correlation visualisation.
#'
#' For dual-group scatter with separate marginal panels, see
#' \code{\link{PlotScatter2}()}.
#' For paired scatter with rotated histogram inset, see
#' \code{\link{PlotScatter3}()}.
#'
#' @param data A data.frame.
#' @param x Column name for the X axis.
#' @param y Column name for the Y axis.
#' @param group Column name for the grouping variable. May also be \code{x} or
#'   \code{y}; grouping uses a separate factor without changing axis values.
#' @param group_levels Group order. NULL preserves existing factor levels or
#'   uses data order for other grouping variables.
#' @param colors Colour vector for groups. NULL = auto palette (up to 12 groups).
#'   Above 12 groups, supply both \code{colors} and \code{shapes}.
#' @param shapes Shape vector for groups. NULL = auto (up to 12 groups).
#' @param point_size Point size. Default 4.
#' @param point_alpha Point transparency. Default 0.8.
#' @param show_ellipse Whether to draw group ellipses. Default TRUE.
#' @param ellipse_level Ellipse confidence level. Default 0.95.
#' @param show_refline Whether to show x=0, y=0 reference lines. Default TRUE.
#' @param show_regression Whether to show a regression line. Default FALSE.
#' @param reg_method Regression method: "lm" or "loess". Default "lm".
#' @param show_cor Whether to display correlation coefficient. Default FALSE.
#' @param cor_method Correlation of finite pairs: "pearson", "spearman", or "kendall". Default "pearson".
#' @param annot_text Custom annotation text (e.g. PERMANOVA result). NULL = none.
#' @param annot_size Annotation text size. Default 4.
#' @param xlim Custom X axis limits, e.g. \code{c(0, 1)}. NULL = auto (with
#'   default 5\% expansion). When set, expansion is suppressed (\code{expand = FALSE}).
#' @param ylim Custom Y axis limits, e.g. \code{c(0, 1)}. NULL = auto.
#' @param xlab X axis label. NULL = column name.
#' @param ylab Y axis label. NULL = column name.
#' @param title Plot title. Default NULL.
#' @param marginal_type Marginal plot type: "boxplot", "violin", or "violin_box".
#' @param violin_scale Scale method for violin geom: \code{"width"} (default,
#'   normalises max-width so both marginals look visually consistent),
#'   \code{"area"}, or \code{"count"}.
#' @param box_jitter Whether to add jitter points in marginal plots. Default TRUE.
#' @param layout_ratio Size ratio c(marginal, main). Default c(1, 4).
#' @param legend_pos Legend position. Default c(0.85, 0.15).
#' @param legend_theme Legend theme object (e.g. \code{theme_legend1()}). Default NULL.
#' @param theme_use A theme object, theme name, or zero-argument function
#'   returning a theme for the main scatter panel. \code{NULL} keeps the
#'   built-in styling.
#' @param raster Logical. Rasterise scatter points to reduce file size.
#'   \code{FALSE} = vector (default). \code{TRUE} = raster.
#' @param raster_method Character. Rasterisation backend when \code{raster = TRUE}:
#'   \code{"scattermore"} (default, fast, requires \pkg{scattermore}) or
#'   \code{"ggrastr"} (faithful colours, requires \pkg{ggrastr}).
#' @param raster.dpi Integer. Raster resolution in pixels (for scattermore) or
#'   DPI (for ggrastr). Default \code{512}.
#' @param filename Output file path. NULL = no save.
#' @param width Output width in inches. Default 10.
#' @param height Output height in inches. Default 8.
#' @param dpi Output resolution. Default 300.
#'
#' @return A patchwork object (combined plot).
#'
#' @examples
#' library(ggplot2)
#'
#' # Simulated PCoA data
#' set.seed(42)
#' df <- data.frame(
#'   PC1   = c(rnorm(30, -1), rnorm(30, 1)),
#'   PC2   = c(rnorm(30, 0.5), rnorm(30, -0.5)),
#'   Group = rep(c("Control", "Treatment"), each = 30)
#' )
#'
#' # Basic usage
#' PlotScatter1(df, x = "PC1", y = "PC2", group = "Group")
#'
#' # With correlation and violin marginals
#' PlotScatter1(df, x = "PC1", y = "PC2", group = "Group",
#'              show_cor = TRUE, marginal_type = "violin")
#'
#' # Custom annotation (e.g. PERMANOVA)
#' PlotScatter1(df, x = "PC1", y = "PC2", group = "Group",
#'              annot_text = "PERMANOVA\nR2 = 0.15, p = 0.001")
#'
#' @family scatter plots
#' @export
PlotScatter1 <- function(
    data,
    x,
    y,
    group,
    group_levels = NULL,       # group order
    colors = NULL,             # colour per group
    shapes = NULL,             # shape per group
    point_size = 4,            # point size
    point_alpha = 0.8,         # point transparency
    show_ellipse = TRUE,       # group ellipse
    ellipse_level = 0.95,      # ellipse confidence level
    show_refline = TRUE,       # x=0, y=0 reference lines
    show_regression = FALSE,   # regression line
    reg_method = "lm",         # regression method
    show_cor = FALSE,          # show correlation
    cor_method = "pearson",    # correlation method
    annot_text = NULL,         # custom annotation text
    annot_size = 4,            # annotation text size
    xlim = NULL,               # custom x axis limits c(min, max); NULL = auto
    ylim = NULL,               # custom y axis limits c(min, max); NULL = auto
    xlab = NULL,               # x axis label
    ylab = NULL,               # y axis label
    title = NULL,              # plot title
    marginal_type = c("boxplot", "violin", "violin_box"), # marginal type
    violin_scale = "width",    # geom_violin scale: "width" | "area" | "count"
    box_jitter = TRUE,         # jitter in marginal plots
    layout_ratio = c(1, 4),    # marginal:main ratio
    legend_pos = c(0.85, 0.15),# legend position
    legend_theme = NULL,       # legend theme
    theme_use = NULL,          # main scatter theme
    raster        = FALSE,                          # rasterise scatter points
    raster_method = c("scattermore", "ggrastr"),    # rasterisation backend
    raster.dpi    = 512,                            # pixels (scattermore) or DPI (ggrastr)
    filename = NULL,           # output file path
    width = 10,                # output width
    height = 8,                # output height
    dpi = 300                  # output resolution
) {
  if (!is.null(filename)) .check_plot_filename(filename)

  # ---- Check dependencies ----
  for (pkg in c("ggplot2", "patchwork")) {
    if (!requireNamespace(pkg, quietly = TRUE))
      stop(sprintf("Package '%s' is required.", pkg))
  }

  marginal_type <- match.arg(marginal_type)
  raster_method <- match.arg(raster_method)

  # ---- Validate columns ----
  for (arg in c("x", "y", "group")) {
    value <- get(arg)
    if (!is.character(value) || !is.null(dim(value)) || length(value) != 1L ||
        is.na(value) || !nzchar(value))
      stop("'", arg, "' must be a single non-missing column name.", call. = FALSE)
  }
  for (arg in c("show_ellipse", "show_refline", "show_regression", "show_cor",
                "box_jitter", "raster")) {
    value <- get(arg)
    if (!is.logical(value) || !is.null(dim(value)) || length(value) != 1L || is.na(value))
      stop("'", arg, "' must be TRUE or FALSE.", call. = FALSE)
  }
  for (arg in c("point_size", "point_alpha", if (show_ellipse) "ellipse_level")) {
    value <- get(arg)
    if (!is.numeric(value) || is.object(value) || !is.null(dim(value)) || length(value) != 1L ||
        !is.finite(value) || value < 0 || (arg == "point_alpha" && value > 1) ||
        (arg == "ellipse_level" && (value <= 0 || value >= 1)))
      stop("'", arg, "' must be a finite scalar in its allowed range.", call. = FALSE)
  }
  if (!is.numeric(layout_ratio) || is.object(layout_ratio) || !is.null(dim(layout_ratio)) ||
      length(layout_ratio) != 2L || any(!is.finite(layout_ratio)) || any(layout_ratio <= 0))
    stop("'layout_ratio' must contain two finite positive numbers.", call. = FALSE)
  if (raster && (!is.numeric(raster.dpi) || is.object(raster.dpi) ||
      !is.null(dim(raster.dpi)) || length(raster.dpi) != 1L || !is.finite(raster.dpi) ||
      raster.dpi <= 0 || (raster_method == "scattermore" &&
        (raster.dpi != trunc(raster.dpi) || raster.dpi > .Machine$integer.max))))
    stop("'raster.dpi' must be positive and finite, with whole pixels for scattermore.", call. = FALSE)
  if (!is.null(group_levels) && (!is.null(dim(group_levels)) ||
      (!is.atomic(group_levels) && !inherits(group_levels, "POSIXlt"))))
    stop("'group_levels' must be a one-dimensional vector.", call. = FALSE)
  if (!is.data.frame(data)) stop("'data' must be a data.frame.", call. = FALSE)
  if (anyNA(names(data)) || any(!nzchar(names(data))) || anyDuplicated(names(data)))
    stop("'data' must have unique, non-missing, non-empty column names.", call. = FALSE)
  for (col in c(x, y, group)) {
    if (!col %in% colnames(data)) stop(sprintf("Column '%s' not found in data.", col))
  }
  for (col in if (x == y) x else c(x, y)) {
    value <- data[[col]]
    if (is.complex(value) || is.list(value) || !is.null(dim(value)))
      stop("Column '", col, "' must contain a real vector.", call. = FALSE)
    if (inherits(value, "haven_labelled_spss")) {
      data[[col]] <- .scatter_axis_values(value)
    }
  }

  # Preserve public labels before assigning private plotting columns.
  if (is.null(xlab)) xlab <- x
  if (is.null(ylab)) ylab <- y

  df <- data
  raw_x <- df[[x]]
  raw_y <- df[[y]]
  group_col <- group
  # The .data column name is reserved by the ggplot2 data mask.
  if (".data" %in% c(x, y, group)) {
    data_col <- .plot_column_alias(names(df), ".scatter1_data")
    df[[data_col]] <- df[[".data"]]
    if (x == ".data") x <- data_col
    if (y == ".data") y <- data_col
    if (group_col == ".data") group_col <- data_col
  }
  # Factor grouping separately when it shares a column with either axis.
  if (group_col %in% c(x, y)) {
    group_col <- .plot_column_alias(names(df), ".scatter1_group")
    df[[group_col]] <- df[[group]]
  }
  for (col in if (x == y) x else c(x, y)) {
    if (inherits(df[[col]], "integer64")) df[[col]] <- .scatter_axis_values(df[[col]])
  }
  for (value in list(df[[group_col]], group_levels)) {
    if (inherits(value, "integer64") && !requireNamespace("bit64", quietly = TRUE))
      stop("Package 'bit64' is required for integer64 grouping columns.", call. = FALSE)
  }
  if (!is.null(group_levels)) {
    df[[group_col]] <- .scatter_group_factor(df[[group_col]], levels = group_levels)
  } else if (!is.factor(df[[group_col]])) {
    df[[group_col]] <- .scatter_group_factor(df[[group_col]])
  }

  grp_lvls <- levels(df[[group_col]])
  n_grp <- length(grp_lvls)

  for (arg in c("colors", "shapes")) {
    value <- get(arg)
    if (is.null(value)) next
    if (!is.atomic(value) || !is.null(dim(value)) || !length(value))
      stop("'", arg, "' must be a non-empty vector.", call. = FALSE)
    if (arg == "colors") tryCatch(grDevices::col2rgb(value, alpha = TRUE), error = function(e) {
      stop("'colors' must contain valid R colours.", call. = FALSE)
    })
  }
  if (n_grp > 12L && (is.null(colors) || is.null(shapes))) {
    needed <- c(if (is.null(colors)) "colors", if (is.null(shapes)) "shapes")
    stop(sprintf("More than 12 groups require explicit %s mappings.",
                 paste(needed, collapse = " and ")), call. = FALSE)
  }

  # ---- Default colours ----
  if (is.null(colors)) {
    default_cols <- c("#B2182B", "#E69F00", "#56B4E9", "#009E73",
                      "#F0E442", "#0072B2", "#D55E00", "#CC79A7",
                      "#CC6666", "#9999CC", "#66CC99", "#ADD1E5")
    colors <- default_cols[seq_len(n_grp)]
  }
  if (length(colors) < n_grp) colors <- rep_len(colors, n_grp)

  # ---- Default shapes ----
  if (is.null(shapes)) {
    shapes <- c(16, 17, 15, 18, 8, 7, 9, 10, 11, 12, 13, 14)[seq_len(n_grp)]
  }
  if (length(shapes) < n_grp) shapes <- rep_len(shapes, n_grp)

  # ---- Point layer helper: vector / scattermore / ggrastr ----
  .pt_layer <- function(size_val, alpha_val) {
    if (isTRUE(raster)) {
      if (raster_method == "scattermore") {
        if (!requireNamespace("scattermore", quietly = TRUE))
          stop("Package 'scattermore' is required for raster_method = 'scattermore'.",
               call. = FALSE)
        return(scattermore::geom_scattermore(
          pointsize = ceiling(size_val), alpha = alpha_val,
          pixels = c(raster.dpi, raster.dpi), key_glyph = ggplot2::draw_key_point
        ))
      } else {
        if (!requireNamespace("ggrastr", quietly = TRUE))
          stop("Package 'ggrastr' is required for raster_method = 'ggrastr'.",
               call. = FALSE)
        return(ggrastr::geom_point_rast(size = size_val, alpha = alpha_val,
                                        raster.dpi = raster.dpi))
      }
    }
    ggplot2::geom_point(size = size_val, alpha = alpha_val)
  }

  # ---- Main scatter plot ----
  p_main <- ggplot2::ggplot(df, ggplot2::aes(
    x = .data[[x]], y = .data[[y]],
    colour = .data[[group_col]], shape = .data[[group_col]]
  )) +
    .pt_layer(point_size, point_alpha) +
    ggplot2::scale_colour_manual(values = colors) +
    ggplot2::scale_shape_manual(values = shapes) +
    ggplot2::labs(x = xlab, y = ylab, title = title, colour = group, shape = group)

  # Panel and legend theme
  panel_theme <- list(
    panel.background = ggplot2::element_rect(fill = "white", colour = "black"),
    panel.grid = ggplot2::element_blank(),
    axis.title = ggplot2::element_text(size = 14, color = "black"),
    axis.text = ggplot2::element_text(size = 12, colour = "black"),
    axis.ticks = ggplot2::element_line(color = "black"),
    legend.title = ggplot2::element_blank(),
    legend.text = ggplot2::element_text(size = 12),
    legend.key = ggplot2::element_blank(),
    legend.background = ggplot2::element_rect(colour = "grey70", linewidth = 0.3)
  )
  p_main <- p_main + do.call(ggplot2::theme, panel_theme)
  if (!is.null(theme_use)) p_main <- p_main + .resolve_theme(theme_use)
  legend <- if (is.numeric(legend_pos) && length(legend_pos) == 2L) {
    ggplot2::theme(legend.position = "inside", legend.position.inside = legend_pos)
  } else {
    ggplot2::theme(legend.position = legend_pos)
  }
  p_main <- p_main + legend

  # Custom legend theme
  if (!is.null(legend_theme) && inherits(legend_theme, "theme")) {
    p_main <- p_main + legend_theme
  }

  p_main <- p_main +
    ggplot2::guides(
      colour = ggplot2::guide_legend(override.aes = list(size = 4))
    )

  # Reference lines
  if (show_refline) {
    x_zero <- .scatter_margin_limits(0, df[[x]])
    y_zero <- if (x == y || rlang::is_reference(df[[x]], df[[y]])) x_zero else
      .scatter_margin_limits(0, df[[y]])
    p_main <- p_main +
      ggplot2::geom_vline(xintercept = x_zero, linetype = "dotted", colour = "grey50") +
      ggplot2::geom_hline(yintercept = y_zero, linetype = "dotted", colour = "grey50")
  }

  # Group ellipses
  if (show_ellipse) {
    p_main <- p_main +
      .scatter_ellipse(
        ggplot2::aes(colour = .data[[group_col]]),
        level = ellipse_level, show.legend = FALSE
      )
  }

  # Regression line
  if (show_regression) {
    p_main <- p_main +
      ggplot2::geom_smooth(
        mapping = ggplot2::aes(x = .data[[x]], y = .data[[y]]),
        method = reg_method, formula = y ~ x,
        colour = "red", linetype = "dashed", se = FALSE,
        inherit.aes = FALSE
      )
  }

  # Correlation annotation — only assigned to annot_text (rendered in p_annot)
  if (show_cor && is.null(annot_text)) {
    annot_text <- .scatter_cor_label(raw_x, raw_y, cor_method)
  }

  # ---- Helper: add marginal geom ----
  # violin_scale: passed to geom_violin(scale=); "width" normalises max-width
  # across groups so that both marginal panels look visually consistent
  # regardless of how concentrated or spread the data distribution is.
  .add_marginal_geom <- function(p, mtype, jitter, vscale = violin_scale) {
    if (mtype == "violin") {
      p <- p +
        ggplot2::geom_violin(show.legend = FALSE, alpha = 0.7,
                              trim = FALSE, linewidth = 0.4, scale = vscale)
    } else if (mtype == "violin_box") {
      p <- p +
        ggplot2::geom_violin(show.legend = FALSE, alpha = 0.5,
                              trim = FALSE, linewidth = 0.4, scale = vscale) +
        ggplot2::geom_boxplot(show.legend = FALSE, width = 0.15,
                               outlier.shape = NA, alpha = 0.8)
    } else {
      p <- p +
        ggplot2::geom_boxplot(show.legend = FALSE, outlier.shape = NA) +
        ggplot2::stat_boxplot(geom = "errorbar", width = 0.15, linewidth = 0.4)
    }
    if (jitter) {
      p <- p +
        ggplot2::geom_jitter(width = 0.15, size = 1, alpha = 0.5,
                              show.legend = FALSE)
    }
    p
  }

  # ---- p_main: show x-axis (bottom) and y-axis (left) ----------------------
  # Axis scale values live on the main scatter; marginals show distributions only.
  # plot.margin = 0 so gtable can equalise margins precisely.
  p_main <- p_main +
    ggplot2::theme(
      axis.text.x  = ggplot2::element_text(size = 11, colour = "black"),
      axis.ticks.x = ggplot2::element_line(colour = "black"),
      axis.text.y  = ggplot2::element_text(size = 11, colour = "black"),
      axis.ticks.y = ggplot2::element_line(colour = "black"),
      plot.margin  = ggplot2::margin(0, 0, 0, 0)
    )

  # Custom axis limits: coord_cartesian clips the view without removing data.
  # expand = FALSE removes the default 5% padding when limits are explicitly set.
  if (!is.null(xlim) || !is.null(ylim)) {
    p_main <- p_main +
      ggplot2::coord_cartesian(xlim = xlim, ylim = ylim, expand = FALSE)
  }

  # Use the trained scatter range for ordinary numeric marginal axes. In
  # particular, violin density tails and single-axis zoom must not stretch
  # the marginal independently. Reuse the build when constructing the grob.
  main_built <- ggplot2::ggplot_build(p_main)
  main_panel <- main_built$layout$panel_params[[1L]]
  same_axis <- function(value, range) {
    ((!is.object(value) && is.numeric(value)) || inherits(value, c("Date", "POSIXt", "hms"))) &&
      length(range) == 2L && all(is.finite(range))
  }
  shared_x <- same_axis(df[[x]], main_panel$x.range)
  shared_y <- same_axis(df[[y]], main_panel$y.range)

  # ---- Top marginal (x variable by group, coord_flip) ----------------------
  # After coord_flip: horizontal = X variable (hidden, shown on p_main bottom)
  #                   vertical   = group names (kept on left)
  p_top <- ggplot2::ggplot(
    df, ggplot2::aes(x = .data[[group_col]], y = .data[[x]],
                     fill = .data[[group_col]])
  )
  p_top <- .add_marginal_geom(p_top, marginal_type, box_jitter)
  # coord_flip: original y-axis = x variable values; ylim sets its limits.
  # expand = FALSE when xlim is provided so the range matches p_main exactly.
  p_top <- p_top +
    ggplot2::scale_fill_manual(values = colors) +
    (if (shared_x)
       ggplot2::coord_flip(ylim = .scatter_margin_limits(main_panel$x.range, df[[x]]), expand = is.null(xlim))
     else if (!is.null(xlim))
       ggplot2::coord_flip(ylim = xlim, expand = FALSE)
     else
       ggplot2::coord_flip()) +
    ggplot2::theme_bw() +
    ggplot2::theme(
      panel.grid   = ggplot2::element_blank(),
      axis.title   = ggplot2::element_blank(),
      axis.line    = ggplot2::element_line(colour = "black"),
      # horizontal axis (after flip) = X variable values → hide (shown on p_main)
      axis.text.x  = ggplot2::element_blank(),
      axis.ticks.x = ggplot2::element_blank(),
      # vertical axis (after flip) = group names → keep
      axis.text.y  = ggplot2::element_text(colour = "black", size = 11),
      axis.ticks.y = ggplot2::element_line(colour = "black"),
      plot.margin  = ggplot2::margin(0, 0, 0, 0)
    )

  if (shared_x) p_top <- p_top + .scatter_margin_scale(df[[x]], "y", expand = c(0, 0))

  # ---- Right marginal (y variable by group) --------------------------------
  # Y scale values are on p_main left; only group names remain at bottom.
  p_right <- ggplot2::ggplot(
    df, ggplot2::aes(x = .data[[group_col]], y = .data[[y]],
                     fill = .data[[group_col]])
  )
  p_right <- .add_marginal_geom(p_right, marginal_type, box_jitter)
  # coord_cartesian on the right marginal: ylim aligns its y-extent with p_main.
  # expand = FALSE when ylim is provided so the range matches p_main exactly.
  p_right <- p_right +
    ggplot2::scale_fill_manual(values = colors) +
    (if (shared_y)
       ggplot2::coord_cartesian(ylim = .scatter_margin_limits(main_panel$y.range, df[[y]]), expand = is.null(ylim))
     else if (!is.null(ylim))
       ggplot2::coord_cartesian(ylim = ylim, expand = FALSE)
     else
       ggplot2::coord_cartesian()) +
    ggplot2::theme_bw() +
    ggplot2::theme(
      panel.grid   = ggplot2::element_blank(),
      axis.title   = ggplot2::element_blank(),
      axis.line    = ggplot2::element_line(colour = "black"),
      # y-axis = Y variable values → hide (shown on p_main)
      axis.text.y  = ggplot2::element_blank(),
      axis.ticks.y = ggplot2::element_blank(),
      # x-axis = group names → keep (angled)
      axis.text.x  = ggplot2::element_text(
        colour = "black", size = 11, angle = 45, vjust = 1, hjust = 1
      ),
      axis.ticks.x = ggplot2::element_line(colour = "black"),
      plot.margin  = ggplot2::margin(0, 0, 0, 0)
    )

  if (shared_y) p_right <- p_right + .scatter_margin_scale(df[[y]], "y", expand = c(0, 0))

  # ---- Top-right annotation panel ------------------------------------------
  p_annot <- ggplot2::ggplot() + ggplot2::theme_void() +
    ggplot2::theme(plot.margin = ggplot2::margin(0, 0, 0, 0))

  if (!is.null(annot_text)) {
    p_annot <- p_annot +
      ggplot2::annotate(
        "text", x = 0.5, y = 0.5, label = annot_text,
        size = annot_size, hjust = 0.5, vjust = 0.5
      ) +
      ggplot2::xlim(0, 1) + ggplot2::ylim(0, 1)
  }

  # ---- Gapless assembly via gtable -----------------------------------------
  # cowplot::align_plots equalises panels by PADDING, which produces a visible
  # gap between the main scatter and the marginals.  Instead we directly
  # manipulate the underlying gtable column/row widths so that:
  #   • g_top$widths  == g_main$widths   → x-axes align pixel-perfectly
  #   • g_main$heights == g_right$heights → y-axes align pixel-perfectly
  # gtable_cbind / gtable_rbind then stacks them with ZERO extra spacing.

  M <- layout_ratio[2]
  S <- layout_ratio[1]

  # --- 1. Convert ggplot objects to gtable grobs ---
  g_top   <- ggplot2::ggplotGrob(p_top)
  g_annot <- ggplot2::ggplotGrob(p_annot)
  g_main  <- ggplot2::ggplot_gtable(main_built)
  g_right <- ggplot2::ggplotGrob(p_right)

  # --- 2. Locate the panel cell (same row/col index for all ggplot2 grobs) ---
  main_layout <- g_main$layout
  panel_at <- match("panel", main_layout$name)
  pc <- main_layout$l[panel_at]
  pr <- main_layout$t[panel_at]

  # --- 3. Impose layout_ratio via null units on the panel cell ---
  # Left column (p_top / p_main)  → panel width  = M null
  # Right column (p_annot / p_right) → panel width = S null
  # Top row (p_top / p_annot)     → panel height = S null
  # Bottom row (p_main / p_right) → panel height = M null
  main_unit <- grid::unit(M, "null")
  marginal_unit <- grid::unit(S, "null")
  g_main$widths[pc]  <- main_unit
  g_top$widths[pc]   <- main_unit
  g_right$widths[pc] <- marginal_unit
  g_annot$widths[pc] <- marginal_unit

  g_main$heights[pr]  <- main_unit
  g_right$heights[pr] <- main_unit
  g_top$heights[pr]   <- marginal_unit
  g_annot$heights[pr] <- marginal_unit

  # --- 4. Equalise non-panel margins within each column / row ---
  # Left column: g_top and g_main must share identical widths so their panels
  # sit at the same horizontal position (x-axis alignment).
  eq_w_L <- grid::unit.pmax(g_top$widths,   g_main$widths)
  g_top$widths  <- eq_w_L
  g_main$widths <- eq_w_L

  # Right column: g_annot and g_right must share identical widths.
  eq_w_R <- grid::unit.pmax(g_annot$widths, g_right$widths)
  g_annot$widths <- eq_w_R
  g_right$widths <- eq_w_R

  # --- 5. Assemble with zero gaps ---
  # gtable_cbind: concatenates widths, pmax-equalises heights → rows align
  # gtable_rbind: concatenates heights, pmax-equalises widths → cols align
  top_row  <- cbind(g_top,  g_annot)   # dispatches to cbind.gtable
  bot_row  <- cbind(g_main, g_right)
  combined <- rbind(top_row, bot_row)   # dispatches to rbind.gtable

  # Wrap in a patchwork-compatible object so ggsave() works normally
  p_combined <- patchwork::wrap_elements(full = combined)

  # ---- Save or return ----
  if (!is.null(filename)) {
    # measured before writing, which creates the file
    existed <- file.exists(filename)
    ggplot2::ggsave(filename, p_combined,
                    width = width, height = height, dpi = dpi, bg = "white")
    .cat_saved("PlotScatter1: the plot has been saved to", filename,
               sprintf("%sx%s in", format(width), format(height)), existed,
               toupper(tools::file_ext(filename)))
  }

  p_combined
}

# Keep exact typed categories separate from their potentially rounded labels.
.scatter_margin_scale <- function(column, axis, ...) {
  type <- if (inherits(column, "Date")) "date" else
    if (inherits(column, "POSIXt")) "datetime" else
      if (inherits(column, "hms")) "time" else "continuous"
  getExportedValue("ggplot2", paste0("scale_", axis, "_", type))(...)
}

.scatter_margin_limits <- function(bounds, values) {
  if (inherits(values, "Date")) return(structure(bounds, class = "Date"))
  if (inherits(values, "POSIXt")) {
    source <- if (identical(class(values), c("POSIXlt", "POSIXt")) &&
                  length(values) > 1L) values[1L] else values
    tz <- attr(as.POSIXct(source), "tzone")
    return(structure(bounds, class = c("POSIXct", "POSIXt"), tzone = tz))
  }
  if (inherits(values, "hms")) return(scales::transform_hms()$inverse(bounds))
  bounds
}

.scatter_group_factor <- function(value, levels = vctrs::vec_unique(value)) {
  if (missing(levels) && is.logical(value) && !is.object(value) &&
      is.null(dim(value)) && length(value) >= 1024L) {
    first <- value[[1L]]
    if (isTRUE(first != value[[length(value)]])) {
      labels <- c(first, !first)
      codes <- if (first) 2L - value else 1L + value
    } else if (is.na(first) && is.na(value[[length(value)]]) &&
               min(Inf, value, na.rm = TRUE) == Inf) {
      labels <- logical()
      codes <- rep.int(NA_integer_, length(value))
    } else if (anyNA(value)) {
      true_at <- if (isTRUE(first)) 1L else match(TRUE, value, nomatch = 0L)
      false_at <- if (isFALSE(first)) 1L else match(FALSE, value, nomatch = 0L)
      first <- true_at > 0L && (false_at == 0L || true_at < false_at)
      labels <- if (true_at && false_at) c(first, !first) else
        if (true_at || false_at) first else logical()
      codes <- if (first) 2L - value else 1L + value
    } else {
      first <- value[[1L]]
      mixed <- if (first) !all(value) else any(value)
      labels <- if (mixed) c(first, !first) else first
      codes <- if (!mixed) rep.int(1L, length(value)) else
        if (first) 2L - value else 1L + value
    }
    names(codes) <- names(value)
    return(structure(codes, levels = as.character(labels), class = "factor"))
  }
  if (is.factor(value)) {
    current_levels <- base::levels(value)
    ordinary <- identical(class(value), "factor") || identical(class(value), c("ordered", "factor"))
    if (missing(levels) && ordinary && length(current_levels) == 1L &&
        !is.na(current_levels) && length(value) >= 1024L) {
      codes <- as.integer(value)
      if (is.na(codes[[1L]]) && is.na(codes[[length(codes)]]) &&
          max(0L, codes, na.rm = TRUE) == 0L) current_levels <- character()
      names(codes) <- names(value)
      return(structure(codes, levels = current_levels, class = class(value)))
    }
    if (missing(levels) && ordinary &&
        (length(current_levels) > length(value) || length(value) >= 1024L)) {
      raw_codes <- as.integer(value)
      n <- length(raw_codes)
      if (n >= 1024L) {
        decreasing <- isTRUE(raw_codes[[1L]] > raw_codes[[n]]) &&
          isFALSE(is.unsorted(-raw_codes[seq.int(1L, n, length.out = 32L)]))
        sorted_codes <- if (decreasing) -raw_codes else raw_codes
        distinct <- isFALSE(is.unsorted(sorted_codes, strictly = TRUE))
        sizes <- if (!distinct && isFALSE(is.unsorted(sorted_codes)) &&
                     "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
          getExportedValue("vctrs", "vec_run_sizes")(raw_codes)
        }
        if (distinct || length(sizes)) {
          dictionary_order <- distinct && n == length(current_levels) &&
            raw_codes[[1L]] == 1L && raw_codes[[n]] == n
          labels <- if (dictionary_order) current_levels else
            current_levels[if (distinct) raw_codes else raw_codes[cumsum(sizes)]]
          if (!anyNA(labels) && !anyDuplicated(labels)) {
            codes <- if (distinct) seq_along(raw_codes) else rep.int(seq_along(sizes), sizes)
            return(structure(codes, names = names(value), levels = labels, class = class(value)))
          }
        }
      }
      observed <- unique(raw_codes)
      missing_codes <- anyNA(observed)
      if (missing_codes) observed <- observed[!is.na(observed)]
      observed_labels <- current_levels[observed]
      if (!anyNA(observed_labels) && !anyDuplicated(observed_labels)) {
        codes <- if (!missing_codes && length(observed) == 1L) rep.int(1L, length(raw_codes)) else
          match(raw_codes, observed)
        names(codes) <- names(value)
        return(structure(codes, levels = observed_labels, class = class(value)))
      }
    }
    labels <- as.character(levels)
    if (anyNA(labels)) labels <- labels[!is.na(labels)]
    if (ordinary && !anyNA(current_levels) &&
        !anyDuplicated(labels)) {
      codes <- if (identical(current_levels, labels)) as.integer(value) else
        match(current_levels, labels)[as.integer(value)]
      names(codes) <- names(value)
      return(structure(codes, levels = labels, class = class(value)))
    }
    return(factor(value, levels = levels))
  }
  if (missing(levels) && !is.object(value) && is.null(dim(value)) &&
      (typeof(value) %in% c("character", "integer", "logical") ||
        (is.double(value) && !anyNA(value)))) {
    n <- length(value)
    first <- if (n >= 1024L) value[[1L]]
    uniform <- length(first) && identical(first, value[[n]]) &&
      if (is.numeric(value)) isTRUE(min(value) == max(value)) else
        is.character(value) && grepl("^[ -~]*$", first, useBytes = TRUE) && isTRUE(all(value == first))
    if (uniform) {
      label <- if (is.numeric(value)) .butterfly_category_labels(first) else first
      return(structure(rep.int(1L, n), names = names(value),
                       levels = as.character(label), class = "factor"))
    }
    ordered_keys <- is.integer(value) || (is.character(value) && n >= 1024L)
    if (ordered_keys && isFALSE(is.unsorted(value, strictly = TRUE))) {
      return(structure(seq_along(value), names = names(value),
                       levels = as.character(value), class = "factor"))
    }
    decreasing <- is.integer(value) && n >= 1024L && isTRUE(first > value[[n]]) &&
      isFALSE(is.unsorted(-value[seq.int(1L, n, length.out = 32L)]))
    ordered_value <- if (decreasing) -value else value
    if (decreasing && isFALSE(is.unsorted(ordered_value, strictly = TRUE))) {
      return(structure(seq_along(value), names = names(value),
                       levels = as.character(value), class = "factor"))
    }
    sizes <- if (n >= 1024L && "vec_run_sizes" %in% getNamespaceExports("vctrs") &&
                 ((is.integer(value) && isFALSE(is.unsorted(ordered_value))) ||
                  (is.character(value) &&
                   length(unique(value[seq.int(1L, n, length.out = 32L)])) <= 16L))) {
      getExportedValue("vctrs", "vec_run_sizes")(value)
    }
    keys <- if (length(sizes) && length(sizes) <= n / 4) value[cumsum(sizes) - sizes + 1L]
    if (length(keys) && !vctrs::vec_duplicate_any(keys)) {
      codes <- rep.int(seq_along(sizes), sizes)
      values <- keys
    } else {
      ids <- vctrs::vec_group_id(value)
      codes <- as.integer(ids)
      n_groups <- attr(ids, "n")
      values <- if (n_groups == length(value)) value else
        if (n_groups == 1L) value[1L] else
          if (is.double(value)) unique(value, nmax = n_groups) else value[!duplicated(ids, nmax = n_groups)]
    }
    if (is.double(values)) values <- .butterfly_category_labels(values)
    if (anyNA(values)) {
      keep <- !is.na(values)
      index <- cumsum(keep)
      index[!keep] <- NA_integer_
      codes <- index[codes]
      values <- values[keep]
    }
    names(codes) <- names(value)
    return(structure(codes, levels = as.character(values), class = "factor"))
  }
  if (!is.object(value) && !is.object(levels) &&
      typeof(value) %in% c("character", "integer", "logical") &&
      identical(typeof(value), typeof(levels))) {
    if (anyNA(levels) || anyDuplicated(levels)) return(factor(value, levels = levels))
    codes <- if (is.logical(value) && length(levels) == 2L && length(value) >= 1024L) {
      if (levels[[1L]]) 2L - value else 1L + value
    } else match(value, levels)
    names(codes) <- names(value)
    return(structure(codes, levels = as.character(levels), class = "factor"))
  }
  if (is.integer(value) && !is.object(value) && is.double(levels) && !is.object(levels) &&
      !anyNA(levels) && all(levels >= -.Machine$integer.max & levels <= .Machine$integer.max) &&
      all(levels == trunc(levels)) && !anyDuplicated(levels)) {
    codes <- match(value, as.integer(levels))
    names(codes) <- names(value)
    return(structure(codes, levels = as.character(levels), class = "factor"))
  }
  if (!is.object(value) && !is.object(levels) && is.numeric(value) && is.numeric(levels) &&
      !is.complex(value) && !is.complex(levels)) {
    default_levels <- missing(levels)
    if (!default_levels && is.double(value) && length(value) >= 1024L &&
        is.null(dim(value)) && length(levels) == 2L && all(is.finite(levels)) &&
        !anyDuplicated(levels)) {
      codes <- match(value, levels)
      if (!anyNA(codes)) {
        labels <- as.character(.butterfly_category_labels(levels))
        if (!anyDuplicated(labels) && !anyNA(labels)) {
          names(codes) <- names(value)
          return(structure(codes, levels = labels, class = "factor"))
        }
      }
    }
    observed <- if (default_levels) NULL else unique(value)
    combined <- c(observed, levels)
    labels <- as.character(.butterfly_category_labels(combined))
    absent <- is.na(combined)
    if (any(absent)) labels[absent] <- as.character(combined[absent])
    level_labels <- if (default_levels) labels else labels[length(observed) + seq_along(levels)]
    if (!anyDuplicated(level_labels)) {
      codes <- match(value, levels)
      if (anyNA(level_labels)) {
        kept <- !is.na(level_labels)
        codes <- match(codes, which(kept))
        level_labels <- level_labels[kept]
      }
      names(codes) <- names(value)
      return(structure(codes, levels = level_labels, class = "factor"))
    }
  }
  if (identical(class(value), "Date") && identical(class(levels), "Date") &&
      is.null(dim(value)) && length(value) >= 1024L && length(levels) == 2L &&
      all(is.finite(unclass(levels))) && !anyDuplicated(levels)) {
    codes <- match(unclass(value), unclass(levels))
    if (!anyNA(codes)) {
      labels <- as.character(.butterfly_category_labels(levels))
      if (!anyNA(labels) && !anyDuplicated(labels)) {
        names(codes) <- names(value)
        return(structure(codes, levels = labels, class = "factor"))
      }
    }
  }
  if (inherits(value, "haven_labelled_spss")) value <- .scatter_axis_values(value)
  if (inherits(levels, "haven_labelled_spss")) levels <- .scatter_axis_values(levels)
  if (identical(class(value), "integer64") && identical(class(levels), "integer64") &&
      !anyDuplicated(levels)) {
    keys <- if (anyNA(levels)) levels[!is.na(levels)] else levels
    codes <- vctrs::vec_match(value, keys, na_equal = FALSE)
    names(codes) <- names(value)
    return(structure(codes, levels = unname(as.character(keys)), class = "factor"))
  }
  if (inherits(value, "integer64") && is.numeric(levels) && !is.object(levels) && !is.complex(levels)) {
    valid <- is.finite(levels) & levels == trunc(levels) & levels > -2^63 & levels < 2^63
    keys <- bit64::as.integer64(replace(levels, !valid, NA_real_))
    labels <- as.character(levels)
    labels[valid] <- as.character(keys[valid])
    observed <- labels[vctrs::vec_match(value, keys, na_equal = FALSE)]
    names(observed) <- names(value)
    return(factor(observed, levels = labels))
  }
  combined <- if (is.character(levels)) value else tryCatch(
    vctrs::vec_c(value, levels), error = function(e) NULL)
  if (is.null(combined)) return(factor(value, levels = levels))
  label_values <- if (inherits(combined, "haven_labelled")) vctrs::vec_data(combined) else combined
  labels <- as.character(.butterfly_category_labels(label_values))
  missing_values <- is.na(combined)
  if (any(missing_values)) labels[missing_values] <- as.character(combined)[missing_values]
  level_labels <- if (is.character(levels)) levels else labels[length(value) + seq_along(levels)]
  labels <- labels[seq_along(value)]
  if (identical(labels, as.character(value)) && identical(level_labels, as.character(levels))) {
    return(factor(value, levels = levels))
  }
  names(labels) <- names(value)
  factor(labels, levels = level_labels)
}

# Keep a singular covariance in one group from discarding the other paths.
.scatter_ellipse <- function(mapping, ...) {
  layer <- ggplot2::stat_ellipse(mapping, ...)
  layer$stat <- ggplot2::ggproto(NULL, ggplot2::StatEllipse,
    compute_group = function(data, scales, type = "t", level = .95,
                             segments = 51, na.rm = FALSE) {
      tryCatch(
        ggplot2::StatEllipse$compute_group(data, scales, type = type, level = level,
                                           segments = segments, na.rm = na.rm),
        error = function(error) {
          cli::cli_warn("Could not compute an ellipse for one scatter group.", parent = error)
          data.frame()
        }
      )
    })
  layer
}

# Normalize encoded values before numeric scatter operations.
.scatter_axis_values <- function(x) {
  if (inherits(x, "integer64")) {
    .register_integer64(x)
    return(as.double(x))
  }
  if (!inherits(x, "haven_labelled_spss")) return(x)
  if (!requireNamespace("haven", quietly = TRUE))
    stop("Interpreting SPSS user-missing axes requires package 'haven'.", call. = FALSE)
  vctrs::vec_data(haven::zap_missing(x))
}

.scatter_cor_test <- function(x, y, method) {
  pearson <- identical(method, "pearson")
  x64 <- inherits(x, "integer64")
  y64 <- inherits(y, "integer64")
  shared_integer64 <- x64 && y64 && identical(class(x), "integer64") &&
    is.null(dim(x)) && rlang::is_reference(x, y)
  if (pearson && (x64 || y64) && length(x) == length(y) &&
      is.null(dim(x)) && is.null(dim(y)) &&
      (x64 || (!is.object(x) && is.numeric(x))) &&
      (y64 || (!is.object(y) && is.numeric(y)))) {
    if (x64) .register_integer64(x)
    if (y64 && !shared_integer64) .register_integer64(y)
    # Unpaired outliers must not determine whether integer64 coordinates fit
    # within an exact double range after translation.
    has_gap <- function(value, encoded) {
      if (encoded || is.integer(value)) return(anyNA(value))
      !is.finite(min(0, value)) || !is.finite(max(0, value))
    }
    if (shared_integer64) {
      if (length(x) && is.na(min(x))) x <- y <- x[!is.na(x)]
    } else {
      gap_x <- has_gap(x, x64)
      gap_y <- has_gap(y, y64)
      if (gap_x || gap_y) {
        keep <- (if (!gap_x) TRUE else if (x64) !is.na(x) else is.finite(x)) &
          (if (!gap_y) TRUE else if (y64) !is.na(y) else is.finite(y))
        x <- x[keep]
        y <- y[keep]
      }
    }
  }
  rank_axis <- function(value) {
    if (!inherits(value, "integer64")) {
      if (inherits(value, c("Date", "POSIXt", "difftime"))) return(as.numeric(value))
      return(.scatter_axis_values(value))
    }
    .register_integer64(value)
    if (!pearson) return(vctrs::vec_rank(value, ties = "min", incomplete = "na"))
    if (length(value) && (shared_integer64 || !anyNA(value) || any(!is.na(value)))) {
      bounds <- range(value, na.rm = TRUE)
      span <- suppressWarnings(as.double(bounds[2L] - bounds[1L]))
      if (is.finite(span) && span <= 2^53) return(as.double(value - bounds[1L]))
    }
    suppressWarnings(as.double(value))
  }
  same_axes <- shared_integer64 || (x64 && y64 && identical(x, y, num.eq = FALSE)) ||
    (rlang::is_reference(x, y) && (identical(class(x), "Date") ||
      identical(class(x), c("POSIXct", "POSIXt")) || identical(class(x), "difftime") ||
      identical(class(x), c("hms", "difftime"))))
  x <- rank_axis(x)
  y <- if (same_axes) x else rank_axis(y)
  shared <- !is.object(x) && is.atomic(x) && is.null(dim(x)) && rlang::is_reference(x, y)
  complete <- if (is.object(x) || is.object(y) || !is.null(dim(x)) || !is.null(dim(y)) ||
                  length(x) != length(y) || !is.atomic(x) || !is.atomic(y)) {
    stats::complete.cases(x, y)
  } else {
    missing_x <- anyNA(x)
    missing_y <- if (shared) missing_x else anyNA(y)
    if (shared) {
      if (missing_x) !is.na(x)
    } else if (missing_x && missing_y) stats::complete.cases(x, y) else
      if (missing_x) !is.na(x) else if (missing_y) !is.na(y)
  }
  n_complete <- if (is.null(complete)) length(x) else sum(complete)
  if (n_complete < if (pearson) 3L else 2L) {
    return(list(estimate = NA_real_, p.value = NA_real_))
  }
  if (!is.null(complete) && n_complete < length(complete)) {
    x <- x[complete]
    y <- if (shared) x else y[complete]
  }
  # Paired ranks must not treat an infinite, non-measurement coordinate as
  # the largest/smallest observed value. Avoid row-sized masks when all
  # coordinates are finite.
  plain_bounds <- function(value) {
    if (length(value) && !is.object(value) && is.numeric(value) && !is.complex(value)) {
      c(min(value), max(value))
    }
  }
  x_bounds <- if (pearson) plain_bounds(x)
  y_bounds <- if (shared) x_bounds else if (pearson) plain_bounds(y)
  has_infinite <- function(value, bounds) {
    if (!is.null(bounds)) return(any(is.infinite(bounds)))
    is.double(value) && length(value) &&
      (is.infinite(min(value)) || is.infinite(max(value)))
  }
  infinite_x <- has_infinite(x, x_bounds)
  infinite_y <- if (shared) infinite_x else has_infinite(y, y_bounds)
  if (infinite_x || infinite_y) {
    finite <- if (shared) {
      !is.infinite(x)
    } else if (infinite_x && infinite_y) {
      !is.infinite(x) & !is.infinite(y)
    } else if (infinite_x) {
      !is.infinite(x)
    } else {
      !is.infinite(y)
    }
    if (sum(finite) < if (pearson) 3L else 2L) {
      return(list(estimate = NA_real_, p.value = NA_real_))
    }
    x <- x[finite]
    y <- if (shared) x else y[finite]
    x_bounds <- y_bounds <- NULL
  }
  if (pearson) {
    normalize <- function(value, bounds) {
      if (!length(value)) return(value)
      if (!is.object(value)) {
        if (is.null(bounds)) bounds <- c(min(value), max(value))
        if (!all(is.finite(bounds))) return(value)
      } else {
        if (!all(is.finite(value))) return(value)
        bounds <- range(value)
      }
      center <- bounds[1L] / 2 + bounds[2L] / 2
      scale <- max(abs(bounds - center))
      if (scale > 0 && (scale < sqrt(.Machine$double.xmin) ||
                        scale > sqrt(.Machine$double.xmax))) {
        (value - center) / scale
      } else if (scale > 0 && max(abs(bounds)) / scale > 1 / sqrt(.Machine$double.eps)) {
        value - center
      } else value
    }
    x <- normalize(x, x_bounds)
    y <- if (shared) x else normalize(y, y_bounds)
  }
  stats::cor.test(x, y, method = method)
}

# Format the two marginal-scatter annotations with the native method name.
.scatter_cor_label <- function(x, y, method) {
  if (!is.character(method) || !is.null(dim(method)) || length(method) != 1L || is.na(method))
    stop("'cor_method' must be a single correlation method name.", call. = FALSE)
  method <- match.arg(method, c("pearson", "kendall", "spearman"))
  result <- .scatter_cor_test(x, y, method = method)
  coefficient <- switch(method, spearman = "rho", kendall = "tau", "r")
  sprintf("%s:\n%s = %.3f\np = %s", tools::toTitleCase(method), coefficient, result$estimate,
          format(result$p.value, digits = 3, scientific = TRUE))
}
