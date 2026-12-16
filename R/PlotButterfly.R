# =============================================================================
# PlotButterfly.R -- Butterfly (back-to-back / tornado) chart
# =============================================================================

#' Butterfly Chart (Back-to-Back Symmetric Plot)
#'
#' Create a butterfly chart (also known as a tornado or back-to-back chart)
#' with three modes:
#' \itemize{
#'   \item \code{"bar"}: stacked horizontal bar chart (e.g. Risk vs Protective
#'     counts across two groups).
#'   \item \code{"bar_dodge"}: side-by-side (dodged) horizontal bar chart.
#'     Each \code{fill.by} level is drawn as a separate bar instead of stacked.
#'   \item \code{"violin"}: mirrored violin plots comparing continuous
#'     distributions between two conditions.
#' }
#' Plain numeric categories in bar mode use extra label precision when their
#' usual character representations coincide. Use the displayed labels for
#' custom category orders and named palettes.
#'
#' @param data Data frame in long format (bar mode). Must contain columns
#'   specified by \code{stat.by}, \code{fill.by}, \code{value.by}, and
#'   \code{group.by}.
#' @param type Chart type: \code{"bar"} (default, stacked),
#'   \code{"bar_dodge"} (side-by-side), or \code{"violin"}.
#' @param stat.by Character. Column name for the y-axis category labels
#'   (bar mode). Default \code{NULL}.
#' @param fill.by Character. Column name for the stacked fill variable
#'   (bar mode, e.g. "Risk" / "Protective"). Default \code{NULL}.
#' @param value.by Character. Column name for the numeric value
#'   (bar mode). Default \code{NULL}.
#' @param group.by Character. Column name that defines the left vs right
#'   panels (bar mode; must have exactly 2 levels). Default \code{NULL}.
#' @param data.left Data frame in wide format (violin mode). Each column is
#'   a variable, each row is an observation.
#' @param data.right Data frame in wide format (violin mode). Same structure
#'   as \code{data.left}.
#' @param left.title Character. Title for the left panel. Default
#'   \code{NULL} (auto-detected from \code{group.by} levels or
#'   \code{"Left"}).
#' @param right.title Character. Title for the right panel. Default
#'   \code{NULL} (auto-detected from \code{group.by} levels or
#'   \code{"Right"}).
#' @param levels Display order for y-axis categories. One of:
#'   \itemize{
#'     \item \code{NULL} (default): original data order.
#'     \item \code{"up"}: sort by mean value ascending (smallest at bottom).
#'     \item \code{"down"}: sort by mean value descending (largest at bottom).
#'     \item A character vector: explicit custom order.
#'   }
#' @param palette Colour palette. One of:
#'   \itemize{
#'     \item \code{NULL} (default): uses \code{pal_lancet}.
#'     \item A single string matching a name in \code{palette_list}: uses
#'       \code{pal_get()}.
#'     \item A character vector of colours: used directly.
#'   }
#'   In bar mode, colours map to \code{fill.by} levels.
#'   In violin mode, colours map to each variable.
#'   Named vectors match categories by name in both panels. Duplicate names
#'   are rejected. Missing categories use the grey fill and trigger one warning.
#'   Supplied palettes must be non-empty and contain valid colours. Unnamed
#'   vectors follow category order and are recycled when needed.
#' @param alpha Numeric 0--1. Fill transparency. Default 0.85.
#' @param bar.width Numeric. Bar width (bar mode). Default 0.7.
#' @param bar.border Character. Bar border colour. Default \code{"black"}.
#' @param alpha.by Character. Column name for mapping bar fill transparency
#'   (bar mode only). When provided, the alpha of each bar is scaled by
#'   this column's values (e.g. cell type percentage), producing darker
#'   bars for higher values. Overrides the fixed \code{alpha}. Default
#'   \code{NULL} (uniform alpha).
#' @param alpha.range Numeric vector of length 2. The output alpha range
#'   for \code{alpha.by} mapping. Default \code{c(0.3, 1)}.
#' @param minmax Logical. If \code{TRUE}, apply min-max scaling (0--1)
#'   to the \code{value.by} column within each combination of
#'   \code{group.by} and \code{fill.by} (bar mode only). Useful when
#'   comparing methods that produce values on different scales.
#'   Default \code{FALSE}.
#'   Non-constant groups use their observed range without a fixed epsilon;
#'   constant groups map to zero.
#' @param add_box Logical. Overlay boxplot on violins (violin mode)?
#'   Default \code{TRUE}.
#' @param box.width Numeric. Box overlay width. Default 0.15.
#' @param add_point Logical. Overlay jittered points on violins?
#'   Default \code{FALSE}.
#' @param pt.size Numeric. Jitter point size. Default 0.8.
#' @param pt.alpha Numeric. Jitter point transparency. Default 0.5.
#' @param ref.line Numeric. Reference line x-position (violin mode).
#'   Default \code{NULL} (none).
#' @param ref.color Character. Reference line colour. Default
#'   \code{"#bf1a2c"}.
#' @param text.colors Character vector. Per-variable y-axis label colours
#'   (violin mode). Default \code{NULL} (all black).
#' @param left.title.color Character. Left panel title colour.
#'   Default \code{"#f04625"}.
#' @param right.title.color Character. Right panel title colour.
#'   Default \code{"#00a8ee"}.
#' @param title Character. Overall plot title. Default \code{NULL}.
#' @param xlab Character. X-axis label. Default \code{NULL} (auto).
#' @param base_size Numeric. Base font size. Default 14.
#' @param legend.position Legend position. Accepts standard ggplot2 values
#'   (\code{"bottom"}, \code{"right"}, \code{"none"}) or a numeric vector
#'   \code{c(x, y)} for inside-plot placement. Default \code{"bottom"}.
#' @param legend_theme A ggplot2 theme object for styling the legend box,
#'   e.g. \code{theme_legend1()}. When provided, legend formatting is
#'   applied via \code{\link{fmt_legend}}. Default \code{NULL}.
#' @param width Numeric. Output width in inches when saving. Default 12.
#' @param height Numeric. Output height in inches when saving. Default 8.
#' @param filename Character. File path to save the plot. Default
#'   \code{NULL} (no saving).
#'
#' @return A \code{patchwork} object.
#'
#' @examples
#' # --- Bar mode (stacked) ---
#' set.seed(42)
#' bar_df <- data.frame(
#'   celltype = rep(c("T cell", "B cell", "NK cell", "Macrophage"),
#'                  each = 2, times = 2),
#'   response = rep(c("Risk", "Protective"), times = 8),
#'   count    = sample(1:15, 16, replace = TRUE),
#'   group    = rep(c("PHPT", "SHPT"), each = 8)
#' )
#' PlotButterfly(bar_df, stat.by = "celltype", fill.by = "response",
#'               value.by = "count", group.by = "group")
#'
#' # --- Bar mode sorted by mean value (ascending) ---
#' PlotButterfly(bar_df, stat.by = "celltype", fill.by = "response",
#'               value.by = "count", group.by = "group", levels = "up")
#'
#' # --- Bar dodge mode (side-by-side) ---
#' PlotButterfly(bar_df, type = "bar_dodge", stat.by = "celltype",
#'               fill.by = "response", value.by = "count",
#'               group.by = "group",
#'               palette = c("#E74C3C", "#3498DB"))
#'
#' # --- Violin mode ---
#' set.seed(123)
#' dl <- data.frame(A = rnorm(40, 0.7, 0.2), B = rnorm(40, 0.3, 0.1))
#' dr <- data.frame(A = rnorm(40, 0.3, 0.15), B = rnorm(40, 0.7, 0.2))
#' PlotButterfly(type = "violin", data.left = dl, data.right = dr,
#'               left.title = "Condition A", right.title = "Condition B")
#'
#' # Violin with reference line and custom colours
#' PlotButterfly(type = "violin", data.left = dl, data.right = dr,
#'               left.title = "Group A", right.title = "Group B",
#'               palette = c("#66a686", "#5292c4"),
#'               ref.line = 0.25, add_point = TRUE)
#'
#' @importFrom ggplot2 ggplot aes geom_col geom_violin geom_boxplot
#'   geom_jitter geom_vline scale_fill_manual scale_x_continuous
#'   scale_y_discrete labs theme element_text element_blank element_line
#'   margin unit
#' @importFrom patchwork plot_annotation
#' @export
#' @family plot
PlotButterfly <- function(
    data        = NULL,
    type        = c("bar", "bar_dodge", "violin"),
    # ---- bar-mode columns ----
    stat.by     = NULL,
    fill.by     = NULL,
    value.by    = NULL,
    group.by    = NULL,
    # ---- violin-mode data ----
    data.left   = NULL,
    data.right  = NULL,
    left.title  = NULL,
    right.title = NULL,
    # ---- shared aesthetics ----
    levels      = NULL,
    palette     = NULL,
    alpha       = 0.85,
    # ---- bar options ----
    alpha.by    = NULL,
    alpha.range = c(0.3, 1),
    minmax      = FALSE,
    bar.width   = 0.7,
    bar.border  = "black",
    # ---- violin overlays ----
    add_box     = TRUE,
    box.width   = 0.15,
    add_point   = FALSE,
    pt.size     = 0.8,
    pt.alpha    = 0.5,
    ref.line    = NULL,
    ref.color   = "#bf1a2c",
    text.colors = NULL,
    left.title.color  = "#f04625",
    right.title.color = "#00a8ee",
    # ---- labels & theme ----
    title       = NULL,
    xlab        = NULL,
    base_size   = 14,
    legend.position = "bottom",
    legend_theme    = NULL,
    # ---- output ----
    width       = 12,
    height      = 8,
    filename    = NULL
) {
  if (!is.null(filename)) .check_plot_filename(filename)

  type <- match.arg(type)
  for (arg in c("minmax", "add_box", "add_point")) {
    value <- get(arg)
    if (!is.logical(value) || !is.null(dim(value)) || length(value) != 1L || is.na(value))
      cli::cli_abort("{.arg {arg}} must be TRUE or FALSE.")
  }

  # ---- Resolve palette helper ----
  .resolve_fill <- function(categories) {
    palette_names <- names(palette)
    if (is.null(palette_names) || !length(palette)) {
      return(list(values = stats::setNames(.resolve_color(palette, n = length(categories)), categories), limits = NULL))
    }
    if (anyNA(palette_names) || (any(!nzchar(palette_names)) && !"" %in% categories)) {
      cli::cli_abort("Named {.arg palette} must use non-missing category names.")
    }
    if (anyDuplicated(palette_names)) {
      duplicates <- unique(palette_names[duplicated(palette_names)])
      cli::cli_abort("Named {.arg palette} has duplicate names: {.val {duplicates}}.")
    }
    cols <- .resolve_color_values(palette, "palette")
    missing <- setdiff(categories, palette_names)
    if (length(missing)) {
      cli::cli_warn("Named {.arg palette} is missing colours for {.val {missing}}. These categories use grey.")
    }
    # An explicit empty scale domain maps unmatched groups to grey without
    # repeating ggplot2's no-shared-level warning during scale training.
    limits <- if (!length(categories) ||
      (length(missing) && !any(categories %in% palette_names))) character() else NULL
    list(values = cols, limits = limits)
  }

  # ========================================================================
  # Bar mode
  # ========================================================================
  if (type %in% c("bar", "bar_dodge")) {
    if (is.null(data)) cli::cli_abort("{.arg data} is required for bar mode.")
    if (!is.data.frame(data)) cli::cli_abort("{.arg data} must be a data.frame.")
    if (anyNA(names(data)) || any(!nzchar(names(data))) || anyDuplicated(names(data)))
      cli::cli_abort("{.arg data} must have unique, non-missing, non-empty column names.")
    for (arg in c("stat.by", "fill.by", "value.by", "group.by")) {
      col <- get(arg)
      if (!is.character(col) || !is.null(dim(col)) || length(col) != 1L ||
          is.na(col) || !nzchar(col))
        cli::cli_abort("{.arg {arg}} must be a single non-missing column name for bar mode.")
      if (!col %in% names(data))
        cli::cli_abort("Column {.val {col}} not found in {.arg data}.")
    }

    values <- data[[value.by]]
    .register_integer64(values)
    if (is.complex(values) || is.list(values) || !is.null(dim(values)))
      cli::cli_abort("Column {.val {value.by}} must contain a real vector.")
    alpha_title <- alpha.by
    pronouns <- intersect(c(".data", ".env"), c(stat.by, fill.by, group.by, value.by, alpha.by))
    for (column in pronouns) {
      alias <- utils::tail(make.unique(c(names(data), ".butterfly_data")), 1L)
      data[[alias]] <- data[[column]]
      if (identical(stat.by, column)) stat.by <- alias
      if (identical(fill.by, column)) fill.by <- alias
      if (identical(group.by, column)) group.by <- alias
      if (identical(value.by, column)) {
        if (is.null(xlab)) xlab <- value.by
        value.by <- alias
      }
      if (identical(alpha.by, column)) alpha.by <- alias
    }
    category_cols <- unique(c(stat.by, fill.by, group.by))
    if (value.by %in% category_cols) {
      if (is.null(xlab)) xlab <- value.by
      score_col <- utils::tail(make.unique(c(names(data), ".score")), 1L)
      data[[score_col]] <- values
      if (identical(alpha.by, value.by)) alpha.by <- score_col
      value.by <- score_col
    }
    if (!is.null(alpha.by) && alpha.by %in% category_cols) {
      alpha_col <- utils::tail(make.unique(c(names(data), ".alpha")), 1L)
      data[[alpha_col]] <- data[[alpha.by]]
      alpha.by <- alpha_col
    }
    for (col in category_cols) {
      labels <- .butterfly_category_labels(data[[col]])
      data[[col]] <- if (inherits(labels, "Period")) as.character(labels) else labels
    }
    if (inherits(values, "haven_labelled")) {
      data[[value.by]] <- vctrs::vec_data(.scatter_axis_values(values))
    }

    observed_labels <- function(x) {
      if (identical(class(x), "factor") || identical(class(x), c("ordered", "factor"))) {
        if (length(x) >= 1024L) {
          codes <- unclass(x)
          if (nlevels(x) == 2L && isTRUE(min(codes) == 1L && max(codes) == 2L)) {
            first <- codes[[1L]]
            return(levels(x)[c(first, 3L - first)])
          }
          if (isFALSE(is.unsorted(codes, strictly = TRUE))) {
            return(unique(levels(x)[codes]))
          }
        }
        return(unique(levels(x)[unique(as.integer(x))]))
      }
      if (length(x) >= 1024L && is.logical(x) && !is.object(x) && !anyNA(x)) {
        first <- x[[1L]]
        mixed <- first != x[[length(x)]] || if (first) !all(x) else any(x)
        return(as.character(if (mixed) c(first, !first) else first))
      }
      unique(as.character(x))
    }
    groups <- observed_labels(data[[group.by]])
    if (anyNA(groups)) cli::cli_abort("{.arg group.by} must not contain missing group values.")
    if (length(groups) != 2L)
      cli::cli_abort("{.arg group.by} must have exactly 2 levels, got {length(groups)}.")

    # Min-max scaling per group.by x fill.by
    if (isTRUE(minmax)) {
      group_factor <- as.factor(data[[group.by]])
      strata <- group_factor
      if (!identical(group.by, fill.by)) {
        fill_factor <- as.factor(data[[fill.by]])
        if (nlevels(fill_factor) != 1L || anyNA(fill_factor)) {
          if (as.double(nlevels(group_factor)) * nlevels(fill_factor) <= .Machine$integer.max) {
            strata <- as.integer(group_factor) + (as.integer(fill_factor) - 1L) * nlevels(group_factor)
          } else {
            strata <- interaction(as.integer(group_factor), as.integer(fill_factor), drop = TRUE)
          }
        }
      }
      codes <- if (is.factor(strata)) as.integer(strata) else strata
      n <- length(codes)
      decreasing <- n >= 1024L && isTRUE(codes[[1L]] > codes[[n]]) &&
        isFALSE(is.unsorted(-codes[seq.int(1L, n, length.out = 32L)]))
      sizes <- if (n >= 1024L && "vec_run_sizes" %in% getNamespaceExports("vctrs") &&
                   (isFALSE(is.unsorted(codes)) || (decreasing && isFALSE(is.unsorted(-codes))))) {
        getExportedValue("vctrs", "vec_run_sizes")(codes)
      }
      rows <- if (length(sizes) && length(sizes) <= n / 4L) {
        end <- cumsum(sizes)
        groups_at <- Map(seq.int, end - sizes + 1L, end)
        if (decreasing) rev(groups_at) else groups_at
      } else split(seq_len(nrow(data)), strata, drop = TRUE)
      scores <- data[[value.by]]
      scaled <- lapply(rows, function(index) {
        values <- scores[index]
        native <- !is.object(values) && is.numeric(values)
        rng <- if (native) {
          lower <- min(Inf, values, na.rm = TRUE)
          upper <- max(-Inf, values, na.rm = TRUE)
          if (lower == Inf && upper == -Inf) return(rep.int(NA_real_, length(values)))
          c(lower, upper)
        } else {
          if (all(is.na(values))) return(rep.int(NA_real_, length(values)))
          range(values, na.rm = TRUE)
        }
        if (rng[1] == rng[2]) {
          return(if (native && !anyNA(values)) rep.int(0, length(values)) else
            ifelse(is.na(values), NA_real_, 0))
        }
        if (inherits(rng, "integer64")) {
          shift <- .dumbbell_integer64_difference(values, rng[1L])
          span <- .dumbbell_integer64_difference(rng[2L], rng[1L])
          return(suppressWarnings(as.double(shift) / as.double(span)))
        }
        span <- rng[2] - rng[1]
        if (is.finite(span)) return((values - rng[1]) / span)
        scale <- max(abs(rng))
        (values / scale - rng[1] / scale) / (rng[2] / scale - rng[1] / scale)
      })
      ord <- unlist(rows, use.names = FALSE)
      if (length(ord) != nrow(data) || !identical(class(data), "data.frame") || is.unsorted(ord)) {
        data <- data[ord, , drop = FALSE]
      }
      data[[value.by]] <- do.call(c, unname(scaled))
      rownames(data) <- NULL
    }

    # Complete missing stat.by x fill.by x group.by combinations with 0
    all_stats  <- observed_labels(data[[stat.by]])
    all_fills  <- if (identical(fill.by, stat.by)) all_stats else observed_labels(data[[fill.by]])
    grid_keys <- unique(c(stat.by, fill.by, group.by))
    grid_values <- list(all_stats, all_fills, groups)[match(grid_keys, c(stat.by, fill.by, group.by))]
    if (prod(lengths(grid_values)) > .Machine$integer.max)
      cli::cli_abort("The butterfly grid exceeds the R row limit. Reduce the number of categories or fill levels.")
    full_grid <- do.call(expand.grid, c(grid_values,
      list(KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)))
    colnames(full_grid) <- grid_keys
    data <- merge(full_grid, data, by = grid_keys,
                  all.x = TRUE)
    if (anyNA(data[[value.by]])) data[[value.by]][is.na(data[[value.by]])] <- 0

    # Factor levels: support "up" / "down" auto-sort by mean value
    if (is.character(levels) && length(levels) == 1L && levels %in% c("up", "down")) {
      ct_order <- stats::aggregate(
        data[[value.by]], by = list(.cat = data[[stat.by]]),
        FUN = .mean_plot_values, na.rm = TRUE
      )
      ct_order <- ct_order[order(ct_order$x, decreasing = (levels == "down")), ]
      data[[stat.by]] <- factor(data[[stat.by]], levels = ct_order$.cat)
    } else if (!is.null(levels)) {
      data[[stat.by]] <- factor(data[[stat.by]], levels = levels)
    } else if (!is.factor(data[[stat.by]])) {
      data[[stat.by]] <- factor(data[[stat.by]], levels = unique(data[[stat.by]]))
    }
    if (!is.factor(data[[fill.by]])) {
      data[[fill.by]] <- factor(data[[fill.by]], levels = unique(data[[fill.by]]))
    }

    fill_args <- .resolve_fill(base::levels(data[[fill.by]]))
    if (is.null(xlab)) xlab <- value.by

    # Titles from group levels
    if (is.null(left.title))  left.title  <- groups[1]
    if (is.null(right.title)) right.title <- groups[2]

    # -- Shared theme for bar mode --
    bar_theme <- theme_my(base_size = base_size, border = FALSE,
                          legend.position = "none") +
      ggplot2::theme(
        axis.ticks.length = unit(2, "mm"),
        axis.ticks  = element_line(color = "black", linewidth = 0.8),
        axis.line   = element_line(color = "black", linewidth = 0.8),
        axis.title  = element_blank(),
        plot.subtitle = element_text(hjust = 0.5, size = base_size + 2,
                                     face = "bold")
      )

    # Bar position: stack vs dodge
    bar_pos <- if (type == "bar_dodge") {
      ggplot2::position_dodge(width = bar.width)
    } else {
      "stack"
    }

    # Right panel (positive direction)
    df_right <- data[data[[group.by]] == groups[2], ]
    p_right <- ggplot(df_right,
                      aes(x = .data[[value.by]], y = .data[[stat.by]]))

    if (!is.null(alpha.by)) {
      p_right <- p_right +
        geom_col(aes(fill = .data[[fill.by]], alpha = .data[[alpha.by]]),
                 position = bar_pos,
                 color = bar.border, width = bar.width) +
        ggplot2::scale_alpha_continuous(range = alpha.range, guide = "none")
    } else {
      p_right <- p_right +
        geom_col(aes(fill = .data[[fill.by]]),
                 position = bar_pos,
                 color = bar.border, width = bar.width, alpha = alpha)
    }
    p_right <- p_right +
      ggplot2::scale_x_continuous(expand = c(0, 0), position = "top") +
      scale_fill_manual(values = fill_args$values, limits = fill_args$limits) +
      labs(subtitle = right.title) +
      bar_theme +
      ggplot2::theme(
        axis.text.y = element_text(size = base_size, hjust = 0.5,
                                    color = "black"),
        plot.margin = margin(r = 10)
      )

    # Left panel (negative direction)
    df_left <- data[data[[group.by]] == groups[1], ]
    p_left <- ggplot(df_left,
                     aes(x = -.data[[value.by]], y = .data[[stat.by]]))

    if (!is.null(alpha.by)) {
      p_left <- p_left +
        geom_col(aes(fill = .data[[fill.by]], alpha = .data[[alpha.by]]),
                 position = bar_pos,
                 color = bar.border, width = bar.width) +
        ggplot2::scale_alpha_continuous(range = alpha.range,
                                        guide = ggplot2::guide_legend(title = alpha_title))
    } else {
      p_left <- p_left +
        geom_col(aes(fill = .data[[fill.by]]),
                 position = bar_pos,
                 color = bar.border, width = bar.width, alpha = alpha)
    }
    p_left <- p_left +
      scale_x_continuous(labels = function(x) format(abs(x)),
                         expand = c(0, 0), position = "top") +
      scale_y_discrete(position = "right") +
      scale_fill_manual(values = fill_args$values, limits = fill_args$limits) +
      labs(subtitle = left.title) +
      bar_theme +
      ggplot2::theme(
        axis.text.y   = element_blank(),
        legend.position = legend.position,
        legend.title  = if (is.null(alpha.by)) element_blank()
                        else element_text(size = base_size - 2, face = "bold"),
        legend.text   = element_text(size = base_size - 2, color = "black"),
        legend.key.size = unit(0.5, "cm"),
        plot.margin   = margin(l = 10)
      )

    # Apply fmt_legend styling if legend_theme is provided
    if (!is.null(legend_theme)) {
      p_left <- fmt_legend(p_left,
                           legend.position = legend.position,
                           legend_theme    = legend_theme)
      # Restore alpha legend title (theme_legend1 blanks all titles)
      if (!is.null(alpha.by)) {
        p_left <- p_left + ggplot2::theme(
          legend.title = element_text(size = base_size - 2, face = "bold"))
      }
    }

    combined <- p_left + p_right +
      plot_annotation(
        title   = title,
        caption = xlab,
        theme   = ggplot2::theme(
          plot.title   = element_text(hjust = 0.5, size = base_size + 2,
                                      face = "bold"),
          plot.caption = element_text(hjust = 0.5, size = base_size + 2)
        )
      )

  # ========================================================================
  # Violin mode
  # ========================================================================
  } else {
    if (is.null(data.left) || is.null(data.right))
      cli::cli_abort("Violin mode requires both {.arg data.left} and {.arg data.right}.")

    # Pivot by temporary names when a category is the empty string.
    pivot_scores <- function(wide) {
      labelled <- vapply(wide, inherits, logical(1), "haven_labelled")
      wide[labelled] <- lapply(wide[labelled], function(value) {
        vctrs::vec_data(.scatter_axis_values(value))
      })
      labels <- names(wide)
      blank <- which(!is.na(labels) & labels == "")
      if (length(blank)) {
        keys <- tail(make.unique(c(labels, rep(".blank", length(blank)))), length(blank))
        names(wide)[blank] <- keys
      }
      plain <- nrow(wide) >= 1024L && ncol(wide) > 0L &&
        all(vapply(wide, function(column) {
          (is.integer(column) || is.double(column)) && is.null(attributes(column))
        }, logical(1L)))
      long <- if (plain) {
        columns <- unname(as.list(wide))
        values <- if (length(columns) == 1L) columns[[1L]] else if (
          all(vapply(columns[-1L], rlang::is_reference, logical(1L), y = columns[[1L]]))
        ) {
          rep(columns[[1L]], each = length(columns))
        } else {
          do.call(rbind, columns)
        }
        dim(values) <- NULL
        tibble::tibble(Variable = rep.int(names(wide), nrow(wide)), Value = values)
      } else tidyr::pivot_longer(wide, cols = tidyr::everything(),
                                 names_to = "Variable", values_to = "Value")
      if (length(blank)) long$Variable[long$Variable %in% keys] <- ""
      long
    }
    long_left <- pivot_scores(data.left)
    long_right <- pivot_scores(data.right)

    # Variable order: support "up" / "down" auto-sort by mean value
    if (is.character(levels) && length(levels) == 1L && levels %in% c("up", "down")) {
      native_values <- !is.object(long_left$Value) && !is.object(long_right$Value) &&
        is.numeric(long_left$Value) && is.numeric(long_right$Value)
      all_long <- if (native_values) {
        data.frame(Variable = c(long_left$Variable, long_right$Variable),
                   Value = c(long_left$Value, long_right$Value))
      } else {
        rbind(
          data.frame(Variable = long_left$Variable,  Value = long_left$Value),
          data.frame(Variable = long_right$Variable, Value = long_right$Value)
        )
      }
      mean_vals <- stats::aggregate(Value ~ Variable, data = all_long,
                                    FUN = .mean_plot_values, na.rm = TRUE)
      mean_vals <- mean_vals[order(mean_vals$Value,
                                   decreasing = (levels == "down")), ]
      var_order <- as.character(mean_vals$Variable)
    } else if (!is.null(levels)) {
      var_order <- levels
    } else {
      var_order <- colnames(data.left)
    }
    long_left$Variable  <- factor(long_left$Variable,  levels = var_order)
    long_right$Variable <- factor(long_right$Variable, levels = var_order)

    nvar <- length(var_order)
    fill_args <- .resolve_fill(var_order)

    # Per-variable y-axis label colours
    if (is.null(text.colors)) text.colors <- "black"
    if (length(text.colors) != 1L && length(text.colors) < nvar) {
      text.colors <- rep_len(text.colors, nvar)
    }
    if (length(text.colors) > 1L && length(unique(text.colors)) == 1L) {
      text.colors <- text.colors[1L]
    }

    # Titles
    if (is.null(left.title))  left.title  <- "Left"
    if (is.null(right.title)) right.title <- "Right"
    if (is.null(xlab)) xlab <- "Score"

    # -- Shared theme for violin mode --
    violin_theme <- theme_my(base_size = base_size, border = FALSE,
                             legend.position = "none") +
      ggplot2::theme(
        axis.ticks.length = unit(2, "mm"),
        plot.title = element_text(hjust = 0.5, size = base_size + 2,
                                   face = "bold")
      )

    # -- Helper: build one side --
    .build_violin <- function(long_df, negate = FALSE, show_y = TRUE,
                              panel_title, title_color) {
      val_expr <- if (negate) aes(y = Variable, x = -Value) else
                              aes(y = Variable, x = Value)

      p <- ggplot(long_df, aes(y = Variable, fill = Variable)) +
        geom_violin(aes(x = if (negate) -Value else Value),
                    trim = FALSE, alpha = alpha)

      if (add_box) {
        p <- p + geom_boxplot(
          aes(x = if (negate) -Value else Value),
          width = box.width, fill = "white", outliers = FALSE
        )
      }
      if (add_point) {
        p <- p + geom_jitter(
          aes(x = if (negate) -Value else Value),
          size = pt.size, width = 0, height = 0.1, alpha = pt.alpha
        )
      }

      if (!is.null(ref.line)) {
        ref_x <- if (negate) -ref.line else ref.line
        p <- p + geom_vline(xintercept = ref_x, linetype = "dashed",
                            color = ref.color, linewidth = 0.8)
      }

      # Axis adjustments
      if (negate) {
        p <- p +
          scale_x_continuous(expand = c(0, 0), position = "top",
                             labels = function(x) format(abs(x), nsmall = 1)) +
          scale_y_discrete(position = "right")
      } else {
        p <- p +
          scale_x_continuous(expand = c(0, 0), position = "top")
      }

      p <- p +
        scale_fill_manual(values = fill_args$values, limits = fill_args$limits) +
        labs(title = panel_title, x = if (!negate) xlab else NULL) +
        violin_theme +
        ggplot2::theme(
          plot.title = element_text(color = title_color),
          axis.text.x = element_text(size = base_size, color = "black")
        )

      if (show_y) {
        p <- p + ggplot2::theme(
          axis.text.y = element_text(size = base_size, hjust = 0.5,
                                      colour = text.colors),
          axis.title.y = element_blank()
        )
      } else {
        p <- p + ggplot2::theme(
          axis.text.y = element_blank(),
          axis.title  = element_blank()
        )
      }
      p
    }

    p_right_v <- .build_violin(long_right, negate = FALSE, show_y = TRUE,
                               panel_title = right.title,
                               title_color = right.title.color)
    p_left_v  <- .build_violin(long_left, negate = TRUE, show_y = FALSE,
                               panel_title = left.title,
                               title_color = left.title.color)

    combined <- p_left_v + p_right_v
    if (!is.null(title)) {
      combined <- combined +
        plot_annotation(title = title,
                        theme = ggplot2::theme(
                          plot.title = element_text(hjust = 0.5,
                                                     size = base_size + 2,
                                                     face = "bold")
                        ))
    }
  }

  # ---- Save or return ----
  if (!is.null(filename)) {
    # measured before writing, which creates the file
    existed <- file.exists(filename)
    ggplot2::ggsave(filename, combined,
                    width = width, height = height, dpi = 300, bg = "white")
    .cat_saved("PlotButterfly: the plot has been saved to", filename,
               sprintf("%sx%s in", format(width), format(height)), existed,
               toupper(tools::file_ext(filename)))
  }

  combined
}

# Keep numeric category identities before character-based matching or pivoting.
.butterfly_category_labels <- function(value) {
  if (is.integer(value) && !is.object(value) && is.null(dim(value))) return(value)
  if (length(value) >= 1024L && is.null(dim(value)) &&
      (identical(class(value), "Date") || identical(class(value), c("POSIXct", "POSIXt")))) {
    raw_time <- unclass(value)
    if (isTRUE(min(raw_time) == max(raw_time))) return(value)
    decreasing <- isTRUE(raw_time[[1L]] > raw_time[[length(raw_time)]]) &&
      isFALSE(is.unsorted(-raw_time[seq.int(1L, length(raw_time), length.out = 32L)]))
    ordered_time <- if (decreasing) -raw_time else raw_time
    unique_time <- isFALSE(is.unsorted(ordered_time, strictly = TRUE))
    sizes <- if (!unique_time && isFALSE(is.unsorted(ordered_time)) &&
                 "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
      getExportedValue("vctrs", "vec_run_sizes")(raw_time)
    }
    if (unique_time || length(sizes)) {
      times <- if (unique_time) value else value[cumsum(sizes) - sizes + 1L]
      labels <- as.character(times)
      if (!anyDuplicated(labels)) return(value)
      collision <- duplicated(labels) | duplicated(labels, fromLast = TRUE)
      labels[collision] <- paste0(labels[collision], " [", .cat_time_key(times[collision]), "]")
      return(if (unique_time) labels else rep.int(labels, sizes))
    }
  }
  .register_integer64(value)
  key <- if (is.object(value)) .cat_time_key(value)
  if (!is.null(key)) {
    ordered <- if (length(key) >= 1024L &&
                   (identical(class(value), "Date") || identical(class(value), c("POSIXct", "POSIXt")))) {
      values <- unclass(value)
      isFALSE(is.unsorted(
        if (isTRUE(values[[1L]] > values[[length(values)]])) -values else values, strictly = TRUE
      ))
    } else FALSE
    distinct <- if (ordered) key else unique(key)
    ordinary_time <- identical(class(value), "Date") ||
      identical(class(value), c("POSIXct", "POSIXt")) ||
      identical(class(value), c("POSIXlt", "POSIXt")) ||
      identical(class(value), "difftime") || class(value)[1L] %in% c("Duration", "Period", "Interval")
    if (ordinary_time && length(distinct) <= 1L) return(value)
    unique_rows <- !is.object(key) && is.null(dim(key)) && length(distinct) == length(key)
    labels <- if (unique_rows) as.character(value) else {
      at <- match(distinct, key)
      if (ordinary_time) as.character(value[at]) else as.character(value)[at]
    }
    if (!anyDuplicated(labels)) return(value)
    collision <- duplicated(labels) | duplicated(labels, fromLast = TRUE)
    labels[collision] <- paste0(labels[collision], " [", distinct[collision], "]")
    return(if (unique_rows) labels else labels[match(key, distinct)])
  }
  if (!(is.integer(value) || is.double(value) || is.complex(value)) ||
      (is.object(value) && !identical(class(value), "AsIs") &&
       !inherits(value, "haven_labelled"))) return(value)
  raw <- unclass(value)
  plain_real <- !is.object(value) && !is.complex(raw) && is.null(dim(raw))
  n <- length(raw)
  if (plain_real && n >= 1024L &&
      isTRUE(raw[[1L]] == raw[[n]] && min(raw) == max(raw))) return(value)
  descending <- plain_real && n >= 1024L && isTRUE(raw[[1L]] > raw[[n]]) &&
    isFALSE(is.unsorted(-raw[seq.int(1L, n, length.out = 32L)], strictly = TRUE))
  ordered <- plain_real && isFALSE(is.unsorted(if (descending) -raw else raw, strictly = TRUE))
  values <- if (ordered) raw else unique(raw)
  labels <- as.character(values)
  if (!anyDuplicated(labels)) return(value)
  labels <- if (is.complex(values)) {
    sprintf("%.17g%+.17gi", Re(values), Im(values))
  } else sprintf("%.17g", values)
  if (anyNA(values)) labels[is.na(values)] <- NA_character_
  if (is.null(dim(raw)) && length(values) == length(raw)) labels else labels[match(raw, values)]
}
