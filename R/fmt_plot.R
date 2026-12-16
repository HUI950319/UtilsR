# =============================================================================
# fmt_plot.R -- ggplot / patchwork post-formatting family
# =============================================================================
#
# Architecture (2 layers). Every formatter takes a plot and returns the same
# container type, so they compose freely in a pipe.
#
#   L1  fmt_plot(plot, fmt_axis_list, fmt_tag_list, fmt_legend_list,
#         |       fmt_ref_list, plot.margin, tag_levels, axis_titles)
#         |                                         -- master orchestrator
#         +-- rlang::exec(fmt_axis,   !!!fmt_axis_list)
#         +-- rlang::exec(fmt_tag,    !!!fmt_tag_list)
#         +-- rlang::exec(fmt_legend, !!!fmt_legend_list)
#         +-- rlang::exec(fmt_ref,    !!!fmt_ref_list)
#
#   L1  standalone formatters (public, usable without fmt_plot)
#         axes     fmt_axis / fmt_axisText / fmt_axisTile / fmt_scale /
#                  fmt_expand
#         labels   fmt_tag / fmt_text / fmt_strip / fmt_strip2
#         panel    fmt_panel / fmt_bg / fmt_plot_base
#         legend   fmt_legend
#         layers   fmt_ref / fmt_com / fmt_his / fmt_boxplot
#
#   L2  internals
#         .resolve_tag_position()      tag keyword -> panel coordinates
#         .axis_tile_guide()           style trained discrete axis guides
#         .axis_tile_facet()           attach panel-relative color strips
#
# The container helpers (.to_plot_list / .from_plot_list /
# fmt_flatten) live in fmt_plot_utils.R, which is why every formatter
# accepts a ggplot, a patchwork or a plain list of plots.
#
#   fmt_com: L1 validate arguments / recurse ordinary leaves
#              L2 fmt_com_one -> resolve statistical data and mappings
#                 L3 panel stat -> transform positions / preserve grouping
#                    L4 select_pairs / run_test -> adapt comparison methods
# =============================================================================

# ---- fmt_axis ----

#' Hide axis elements for specific plots
#'
#' Selectively hide axis text, ticks, and titles for plots in a multi-plot
#' layout. Useful for removing redundant axes when plots share the same scale.
#'
#' @param plot A ggplot, patchwork, or list of ggplot objects. Editable plots are
#'   numbered recursively in their input order. Spacers, guide areas, inset
#'   overlays and fixed wrapped graphics do not consume indices. Format the
#'   original ggplot before using
#'   \code{\link[patchwork:wrap_elements]{patchwork::wrap_elements()}} to hide its axes.
#' @param x.axis Logical scalar or integer vector. `FALSE` (default) keeps the
#'   current x-axes; it does not restore previously hidden elements. `TRUE` hides
#'   the x-axis of a single plot, or all but the last editable plot in a container.
#'   An integer vector specifies
#'   which plot indices should have their x-axis hidden. Indices must be finite
#'   positive integers within the editable plot count; duplicates are applied once.
#'   `NULL` and an empty integer vector keep the current axes.
#' @param y.axis Logical scalar or integer vector. `FALSE` (default) keeps the
#'   current y-axes. `TRUE` hides the y-axis of a single plot, or all but the first
#'   editable plot in a container. An integer vector specifies
#'   which plot indices should have their y-axis hidden. Index validation and
#'   empty selections follow `x.axis`.
#' @param plot_dims Integer vector of length 1 or 2 giving `c(nrow, ncol)` of
#'   the layout. When provided, automatically determines which axes to hide:
#'   x-axes are hidden for all rows except the last, y-axes for all columns
#'   except the first. Patchwork positions follow the existing layout, including
#'   column-major filling, empty cells, nested grids and spanning design areas;
#'   `plot_dims` does not rearrange the plots, and a patchwork without nested
#'   patchworks warns when its layout differs. Insets do not occupy grid cells.
#'   Lists retain cells occupied by spacers, guide areas and fixed graphics,
#'   and nested containers retain their own layout. Dimensions must be finite
#'   positive integers with enough cells for the editable plots in a patchwork,
#'   or for the top-level grid entries in a list.
#'   A single value specifies the number of rows; columns are inferred. Empty
#'   trailing rows do not remove the x-axes of the last occupied row.
#'   When provided, layout-based selection overrides both `x.axis` and `y.axis`,
#'   including one-row and one-column layouts. Manual selectors are still validated.
#'
#' @details Hiding applies to axis text, major/minor ticks and titles on both
#'   sides, including secondary axes and guide-local themes. Guide settings
#'   unrelated to hiding are retained, and input guide objects are not modified.
#'   For \code{\link[ggplot2:coord_radial]{ggplot2::coord_radial()}}, `x.axis`
#'   controls the angular (theta) axis and `y.axis` the radius (r) axis, following
#'   ggplot2 theme inheritance regardless of the variable mapped to theta.
#'   Axis lines, data, scales, coordinates and
#'   facet structure are retained. The function does not verify or synchronize
#'   scales between plots; use automatic selection only for axes that can be
#'   meaningfully shared. For an assembled patchwork,
#'   \code{patchwork::plot_layout(axes = "collect")} removes only identical
#'   axes. Selections operate on whole plots, including all facets.
#'
#' @return Same type as input (ggplot, patchwork, or list), with list names,
#'   patchwork layout and annotations retained. Empty selections return the input.
#'
#' @examples
#' library(ggplot2)
#' data <- data.frame(x = rep(1:5, 2), y = c(1, 3, 2, 4, 3, 2, 4, 3, 5, 4),
#'                    group = rep(c("A", "B"), each = 5))
#' p1 <- ggplot(data, aes(x, y, colour = group)) + geom_point()
#' p2 <- ggplot(data, aes(x, y, colour = group)) + geom_line()
#'
#' # Hide the x-axis of a single plot
#' fmt_axis(p1, x.axis = TRUE)
#'
#' # Hide x-axis on first plot
#' fmt_axis(list(p1, p2), x.axis = 1)
#'
#' # Keep only the bottom row's x-axis in a two-row layout
#' fmt_axis(list(p1, p2), plot_dims = c(2, 1))
#'
#' # Follow the actual column-major patchwork layout
#' combined <- patchwork::wrap_plots(p1, p2, p1, p2, nrow = 2, byrow = FALSE)
#' fmt_axis(combined, plot_dims = c(2, 2))
#'
#' @export
#' @family plot formatting
fmt_axis <- function(plot, x.axis = FALSE, y.axis = FALSE, plot_dims = NULL) {
  for (arg in c("x.axis", "y.axis")) {
    value <- get(arg)
    if (is.logical(value) && !is.null(dim(value)))
      cli::cli_abort("{.arg {arg}} must be a scalar logical or a vector of plot indices.")
  }
  empty_axis <- function(x) {
    is.null(x) || isFALSE(x) ||
      (typeof(x) %in% c("integer", "double") && !is.object(x) && !length(x))
  }
  valid_dims <- function(x, lengths) {
    typeof(x) %in% c("integer", "double") && !is.object(x) && is.null(dim(x)) &&
      length(x) %in% lengths && !anyNA(x) && all(is.finite(x)) &&
      all(x > 0 & x == floor(x) & x <= .Machine$integer.max)
  }
  if (!is.null(plot_dims) && !valid_dims(plot_dims, 1:2)) {
    cli::cli_abort("{.arg plot_dims} must contain one or two finite positive integers.")
  }
  no_axes <- is.null(plot_dims) && empty_axis(x.axis) && empty_axis(y.axis)
  info <- .to_plot_list(plot, recurse = !no_axes)
  plots <- info$plots
  n <- length(plots)
  cell_count <- n
  if (!is.null(plot_dims) && !info$is_patchwork && !info$is_single) {
    cell_count <- sum(vapply(plot, function(p) {
      !.is_layout_inset(p)
    }, logical(1)))
  }
  if (!is.null(plot_dims) && length(plot_dims) == 2L && prod(plot_dims) < cell_count) {
    cli::cli_abort("{.arg plot_dims} has too few cells for the plots.")
  }
  check_axis <- function(x, arg) {
    if (is.null(x) || isTRUE(x) || isFALSE(x)) return(invisible(NULL))
    native <- typeof(x) %in% c("integer", "double") && !is.object(x) && is.null(dim(x))
    upper <- if (native && length(x)) max(x)
    if (!native || (length(upper) &&
        (!is.finite(upper) || min(x) < 1 || (!is.integer(x) && any(x != floor(x)))))) {
      cli::cli_abort("{.arg {arg}} must be TRUE, FALSE, NULL or finite positive integer plot indices.")
    }
    if (length(upper) && upper > n) {
      cli::cli_abort("{.arg {arg}} indices exceed the number of editable plots ({n}).")
    }
  }
  check_axis(x.axis, "x.axis")
  check_axis(y.axis, "y.axis")
  if (n == 0L || no_axes) return(plot)

  # When plot_dims is provided, compute which axes to hide

  if (!is.null(plot_dims)) {
    if (length(plot_dims) == 1L) {
      nr <- plot_dims[1]
      nc <- ceiling(cell_count / nr)
    } else {
      nr <- plot_dims[1]
      nc <- plot_dims[2]
    }

    # Read cell positions without drawing the plots. Insets do not occupy cells.
    positions <- list()
    top_dims <- NULL
    top_nested <- FALSE
    collect_positions <- function(children, lay, bounds = c(0, 0, 1, 1)) {
      insets <- vapply(children, .is_layout_inset, logical(1))
      if (any(insets)) children <- children[!insets]
      count <- length(children)
      if (!count) return(invisible(NULL))
      areas <- lay$design
      if (is.null(areas)) {
        rows <- lay$nrow
        cols <- lay$ncol
        if ((!is.null(rows) && !valid_dims(rows, 1L)) ||
            (!is.null(cols) && !valid_dims(cols, 1L))) {
          cli::cli_abort("Patchwork layout dimensions must be finite positive integers.")
        }
        if (is.null(cols) && length(lay$widths) > 1L) cols <- length(lay$widths)
        if (is.null(rows) && length(lay$heights) > 1L) rows <- length(lay$heights)
        if (is.null(rows) && is.null(cols)) {
          dims <- grDevices::n2mfrow(count)
          rows <- dims[2L]
          cols <- dims[1L]
        } else if (is.null(rows)) {
          rows <- ceiling(count / cols)
        } else if (is.null(cols)) {
          cols <- ceiling(count / rows)
        }
        if (rows * cols < count) {
          cli::cli_abort("The patchwork layout has too few cells for its plots.")
        }
        index <- seq_len(count) - 1L
        byrow <- is.null(lay$byrow) || isTRUE(lay$byrow)
        row <- if (byrow) index %/% cols + 1L else index %% rows + 1L
        col <- if (byrow) index %% cols + 1L else index %/% rows + 1L
        areas <- list(t = row, l = col, b = row, r = col)
      } else {
        areas <- data.frame(t = areas$t, l = areas$l, b = areas$b, r = areas$r)
        if (nrow(areas) < count) {
          cli::cli_abort("The patchwork design has too few areas for its plots.")
        }
        rows <- max(areas$b)
        cols <- max(areas$r)
      }
      if (is.null(top_dims)) {
        top_dims <<- c(rows, cols)
        top_nested <<- any(vapply(children, inherits, logical(1), "patchwork"))
      }
      height <- bounds[3L] - bounds[1L]
      width <- bounds[4L] - bounds[2L]
      top <- bounds[1L] + (areas$t - 1) / rows * height
      left <- bounds[2L] + (areas$l - 1) / cols * width
      bottom <- bounds[1L] + areas$b / rows * height
      right <- bounds[2L] + areas$r / cols * width
      for (i in seq_len(count)) {
        cell <- c(top[i], left[i], bottom[i], right[i])
        p <- children[[i]]
        if (inherits(p, "patchwork")) {
          collect_positions(.patchwork_children(p), p$patches$layout, cell)
        } else if (!inherits(p, c("spacer", "guide_area", "wrapped_patch"))) {
          positions[[length(positions) + 1L]] <<- cell
        }
      }
    }
    if (info$is_patchwork) {
      collect_positions(.patchwork_children(plot), plot$patches$layout)
      # Nested grids lay out their own leaves, so only a flat grid is compared.
      if (!top_nested && !is.null(top_dims) &&
          any(plot_dims != top_dims[seq_along(plot_dims)])) {
        cli::cli_warn(c(
          "{.arg plot_dims} = {paste(plot_dims, collapse = ' x ')} differs from the patchwork layout ({top_dims[1]} x {top_dims[2]}).",
          i = "The patchwork layout decides which axes are hidden."))
      }
    } else {
      collect_positions(if (info$is_single) list(plot) else plot,
                        list(nrow = nr, ncol = nc))
    }
    if (length(positions) != n) {
      cli::cli_abort("Automatic axis placement cannot map this container's inset plots.")
    }
    positions <- do.call(rbind, positions)
    tolerance <- 16 * .Machine$double.eps
    bottom <- positions[, 3L]
    left <- positions[, 2L]
    x.axis <- which(bottom < max(bottom) - tolerance)
    y.axis <- which(left > min(left) + tolerance)
  }

  # Resolve indices to hide
  resolve_idx <- function(axis_arg, default_true) {
    if (isFALSE(axis_arg) || is.null(axis_arg)) return(integer(0))
    if (isTRUE(axis_arg)) return(default_true)
    as.integer(axis_arg)
  }

  idx_x <- resolve_idx(x.axis, if (n > 1L) seq_len(n - 1L) else 1L)
  idx_y <- resolve_idx(y.axis, if (n > 1L) 2L:n else 1L)
  if (!length(idx_x) && !length(idx_y)) return(plot)

  element_names <- names(ggplot2::get_element_tree())
  hide_theme <- function(axis) {
    sides <- if (axis == "x") c("bottom", "top") else c("left", "right")
    radial_axis <- if (axis == "x") "theta" else "r"
    elements <- paste0("axis.", c("text", "ticks", "title"), ".", axis)
    blank_names <- c(elements, as.vector(outer(
      c(elements, paste0("axis.minor.ticks.", axis)), sides, paste, sep = "."
    )), paste0("axis.", c("text", "ticks", "minor.ticks"), ".", radial_axis))
    length_names <- c(paste0("axis.ticks.length.", axis),
                      paste0("axis.ticks.length.", axis, ".", sides),
                      paste0("axis.minor.ticks.length.", axis, ".", sides),
                      paste0("axis.", c("ticks.length", "minor.ticks.length"),
                             ".", radial_axis))
    args <- c(
      stats::setNames(rep(list(ggplot2::element_blank()), length(blank_names)),
                      blank_names),
      stats::setNames(rep(list(grid::unit(0, "pt")), length(length_names)),
                      length_names)
    )
    # Keep compatibility with ggplot2 versions without minor-tick elements.
    args <- args[names(args) %in% element_names]
    do.call(ggplot2::theme, args)
  }
  hide_x_theme <- if (length(idx_x)) hide_theme("x") else NULL
  hide_y_theme <- if (length(idx_y)) hide_theme("y") else NULL
  hide_x <- hide_y <- logical(n)
  hide_x[idx_x] <- TRUE
  hide_y[idx_y] <- TRUE
  hide_both_theme <- if (length(idx_x) && length(idx_y) && any(hide_x & hide_y)) {
    hide_x_theme + hide_y_theme
  }
  previous_guide <- previous_theme <- hidden_guide <- NULL
  hide_guide_theme <- function(guide, axis_theme) {
    if (!inherits(guide, "Guide") || is.null(guide$params$theme)) return(guide)
    if (rlang::is_reference(guide, previous_guide) &&
        rlang::is_reference(axis_theme, previous_theme)) return(hidden_guide)
    params <- guide$params
    updated <- params$theme + axis_theme
    previous_guide <<- guide
    previous_theme <<- axis_theme
    hidden_guide <<- if (identical(updated, params$theme)) guide else {
      params$theme <- updated
      do.call(ggplot2::ggproto, list(NULL, guide, params = params), envir = baseenv())
    }
    hidden_guide
  }
  for (i in which(hide_x | hide_y)) {
    axis_theme <- if (hide_x[i] && hide_y[i]) hide_both_theme else
      if (hide_x[i]) hide_x_theme else hide_y_theme
    p <- plots[[i]] + axis_theme
    axes <- c(if (hide_x[i]) "x", if (hide_y[i]) "y")
    radial <- inherits(p$coordinates, "CoordRadial")
    guide_axes <- if (radial) {
      c(if (hide_x[i]) "theta", if (hide_y[i]) "r")
    } else axes
    scale_axes <- if (radial) {
      c(if (hide_x[i]) p$coordinates$theta, if (hide_y[i]) p$coordinates$r)
    } else if (inherits(p$coordinates, "CoordFlip")) {
      unname(c(x = "y", y = "x")[axes])
    } else axes
    guide_names <- c(guide_axes, paste0(guide_axes, ".sec"))
    if (inherits(p$guides, "Guides")) {
      guides <- p$guides$guides
      selected <- intersect(names(guides), guide_names)
      guides[selected] <- lapply(guides[selected], hide_guide_theme, axis_theme = axis_theme)
      if (!identical(guides, p$guides$guides)) {
        # Supply the prototype by value before replacing the plot's container.
        p$guides <- do.call(ggplot2::ggproto, list(NULL, p$guides, guides = guides), envir = baseenv())
      }
    }
    scales <- lapply(p$scales$scales, function(scale) {
      if (!any(scale_axes %in% scale$aesthetics)) return(scale)
      guide <- hide_guide_theme(scale$guide, axis_theme)
      secondary <- scale$secondary.axis
      secondary_guide <- if (!is.null(secondary)) {
        hide_guide_theme(secondary$guide, axis_theme)
      } else NULL
      if (identical(guide, scale$guide) &&
          identical(secondary_guide, if (!is.null(secondary)) secondary$guide else NULL)) {
        return(scale)
      }
      if (!is.null(secondary) && !identical(secondary_guide, secondary$guide)) {
        secondary <- do.call(ggplot2::ggproto,
                             list(NULL, secondary, guide = secondary_guide), envir = baseenv())
      }
      do.call(ggplot2::ggproto, list(NULL, scale, guide = guide, secondary.axis = secondary),
              envir = baseenv())
    })
    if (!identical(scales, p$scales$scales)) {
      p$scales <- do.call(ggplot2::ggproto, list(NULL, p$scales, scales = scales), envir = baseenv())
    }
    plots[[i]] <- p
  }

  .from_plot_list(plots, info$is_patchwork, info$is_single, pw_orig = info$pw_orig,
                  recurse = TRUE)
}

# ---- fmt_tag helpers ----

# Resolve label_position to a list(x, y, outside).
# Accepts numeric length-2 NPC pair OR keyword strings:
#   "tl"/"tr"/"bl"/"br"            -> inside corners
#   "tl-out"/"tr-out"/...          -> outside corners (underscore aliases ok)
.resolve_tag_position <- function(label_position) {
  map <- list(
    "tl"     = list(x = 0.02, y = 0.98, outside = FALSE),
    "tr"     = list(x = 0.98, y = 0.98, outside = FALSE),
    "bl"     = list(x = 0.02, y = 0.02, outside = FALSE),
    "br"     = list(x = 0.98, y = 0.02, outside = FALSE),
    "tl-out" = list(x = 0,    y = 1,    outside = TRUE),
    "tr-out" = list(x = 1,    y = 1,    outside = TRUE),
    "bl-out" = list(x = 0,    y = 0,    outside = TRUE),
    "br-out" = list(x = 1,    y = 0,    outside = TRUE)
  )

  if (is.character(label_position) && is.null(dim(label_position)) &&
      length(label_position) == 1L) {
    key <- gsub("_", "-", tolower(label_position))
    if (key %in% names(map)) return(map[[key]])
    cli::cli_abort(c(
      "Unknown {.arg label_position} keyword {.val {label_position}}.",
      i = "Valid keywords: {.val {names(map)}}."
    ))
  }

  if (is.numeric(label_position) && is.null(dim(label_position)) &&
      !is.object(label_position) && length(label_position) == 2L &&
      all(is.finite(label_position)) && all(label_position >= 0 & label_position <= 1)) {
    return(list(x = label_position[1], y = label_position[2], outside = FALSE))
  }

  cli::cli_abort(c(
    "{.arg label_position} must be a finite numeric length-2 NPC pair in [0, 1] or a keyword string.",
    i = "Valid keywords: {.val {names(map)}}."
  ))
}

# ---- fmt_tag ----

#' Add panel labels to plots
#'
#' Add boxed labels to data plots using [ggpp::geom_label_npc()] inside panels
#' or [patchwork::inset_element()] at the corners of whole plots. Nested plots
#' are labelled in leaf order; spacers, guide areas and insets are skipped.
#' Fixed graphics created by [patchwork::wrap_elements()] are skipped with a
#' warning, without consuming labels.
#'
#' @param plot A ggplot, patchwork, or list of these objects.
#' @param labels Non-empty character vector without missing or blank labels.
#'   If `NULL` (default), uses A through Z, then AA, AB and so on. Short vectors
#'   are recycled with a warning; excess labels are ignored.
#' @param label_position Placement of the label. Accepts either:
#'   \itemize{
#'     \item Finite numeric length-2 vector `c(x, y)` in NPC, both values in
#'       `[0, 1]` — drawn inside the panel (default `c(0.02, 0.98)`).
#'     \item Keyword for inside corners: `"tl"`, `"tr"`, `"bl"`, `"br"`.
#'     \item Keyword for outside corners (a boxed label at the corner of the
#'       whole plot, drawn as a
#'       full-plot [patchwork::inset_element()]):
#'       `"tl-out"`, `"tr-out"`, `"bl-out"`, `"br-out"`. Underscore
#'       variants (`"tl_out"` etc.) are also accepted. The label is drawn
#'       over the plot and reserves no space, so it can cover a title or axis
#'       title at that corner (e.g. with `plot.title.position = "plot"`);
#'       widen `plot.margin` on that side or use an inside position then.
#'   }
#'   Both placements use a box styled by `label.size`,
#'   `label.padding` and `label.r`; `...` only applies to inside placements.
#'   Inside positions refer to the displayed panel, including flipped and
#'   non-linear coordinates.
#'   Invalid positions raise an error.
#' @param size Positive finite numeric label sizes in points, recycled over
#'   data plots. Default 18.
#' @param color R colour specifications for text and borders, recycled over
#'   data plots. Numeric palette colours are supported; `NA` is transparent.
#'   Default `"black"`.
#' @param fontface One font face: `"plain"`, `"bold"`, `"italic"`,
#'   `"bold.italic"`, `"symbol"`, or the corresponding number from 1 to 5.
#'   Default `"bold"`.
#' @param label.size One finite non-negative border width in mm. Zero removes
#'   the border. Default 1.
#' @param label.padding Padding around the label text, a [grid::unit()]
#'   vector with finite non-negative values and length 1, 2 or 4. Values are
#'   recycled to top, right, bottom, left; two values set top/bottom and
#'   right/left respectively. Asymmetric padding is honoured in both modes.
#'   Default `unit(c(0.2, 0.3, 0.2, 0.3), "lines")`.
#' @param label.r One finite non-negative [grid::unit()] corner radius.
#'   Default `unit(0.2, "lines")`.
#' @param ... Additional inside-label arguments passed to
#'   [ggpp::geom_label_npc()], such as `fill`, `alpha`, `family` or `parse`.
#'   Ignored when an `-out` keyword is used. Labels otherwise use the font
#'   family of each plot's `plot.tag` theme element, which follows the
#'   theme's base family.
#'
#' @details Repeated calls replace only labels created by `fmt_tag()`, preserving
#'   user annotations and insets. Inside labels repeat the same plot label in
#'   each native facet; outside labels appear once per data plot. Containers
#'   without data plots are returned unchanged without validating styling.
#'   Axis, legend, reference-line and strip formatters operate on the data plots
#'   without counting outside-label insets.
#'   Compound padding and radius units are checked in both dimensions at the
#'   label font sizes on a 7 by 7 inch reference viewport. Simple units retain
#'   their usual relative semantics without opening a device.
#'   Existing patchwork automatic tag levels are preserved with a conflict
#'   warning, since these labels belong to the input rather than `fmt_tag()`.
#'
#' @return Same type as input. With an `-out` keyword each ggplot carries
#'   the label as a patchwork inset, so a single ggplot comes back as a
#'   (single-plot) patchwork. Replacing an outside tag with an inside tag removes
#'   a container created solely for the old tag.
#'
#' @examples
#' library(ggplot2)
#' library(patchwork)
#' d <- data.frame(x = 1:5, y = c(2, 4, 3, 5, 6), z = c(5, 3, 4, 2, 1))
#' p1 <- ggplot(d, aes(x, y)) + geom_point()
#' p2 <- ggplot(d, aes(x, z)) + geom_point()
#'
#' # Auto-label A, B (inside panel, top-left)
#' fmt_tag(list(p1, p2))
#'
#' # Custom labels
#' fmt_tag(list(p1, p2), labels = c("i", "ii"))
#'
#' # Inside, top-right corner via keyword
#' fmt_tag(list(p1, p2), label_position = "tr")
#'
#' # Outside the panel, top-left corner of the entire plot
#' fmt_tag(list(p1, p2), label_position = "tl-out")
#'
#' # Label nested data plots while skipping the spacer
#' nested <- (p1 | plot_spacer()) / (p2 | p1)
#' fmt_tag(nested)
#'
#' # Replace an outside tag with an inside tag
#' outside <- fmt_tag(p1, "A", label_position = "tl-out",
#'                    label.padding = grid::unit(0.3, "lines"))
#' fmt_tag(outside, "B", label_position = "br")
#'
#' @export
#' @family plot formatting
fmt_tag <- function(plot,
                    labels = NULL,
                    label_position = c(0.02, 0.98),
                    size = 18,
                    color = "black",
                    fontface = "bold",
                    label.size = 1,
                    label.padding = grid::unit(c(0.2, 0.3, 0.2, 0.3), "lines"),
                    label.r = grid::unit(0.2, "lines"),
                    ...) {
  wrapped <- FALSE
  automatic <- FALSE
  clear_tags <- function(p) {
    if (.is_layout_inset(p)) return(p)
    if (inherits(p, "patchwork")) {
      if (length(p$patches$annotation$tag_levels)) automatic <<- TRUE
      free_settings <- attr(p, "patchwork_free_settings")
      children <- if (length(p) >= 16L) .patchwork_children(p) else
        lapply(seq_along(p), function(j) p[[j]])
      keep <- !vapply(children, function(child) {
        !inherits(child, "patchwork") && inherits(child, "inset_patch") &&
          isTRUE(attr(child, ".fmt_tag_generated"))
      }, logical(1))
      if (all(keep)) {
        for (j in seq_along(p)) {
          updated <- clear_tags(children[[j]])
          if (!identical(updated, children[[j]])) p[[j]] <- updated
        }
        if (!is.null(free_settings)) {
          attr(p, "patchwork_free_settings") <- free_settings
          class(p) <- unique(c("free_plot", class(p)))
        }
        return(p)
      }
      children <- lapply(children[keep], clear_tags)
      if (length(children) == 1L && all(lengths(p$patches$layout) == 0L) &&
          all(lengths(p$patches$annotation) == 0L) &&
          is.null(free_settings)) return(children[[1]])
      restored <- patchwork::wrap_plots(children)
      restored$patches$layout <- p$patches$layout
      restored$patches$annotation <- p$patches$annotation
      if (!is.null(free_settings)) {
        attr(restored, "patchwork_free_settings") <- free_settings
        class(restored) <- unique(c("free_plot", class(restored)))
      }
      return(restored)
    }
    if (inherits(p, "gg")) {
      if (inherits(p, c("spacer", "guide_area", "inset_patch"))) return(p)
      if (inherits(p, "wrapped_patch")) wrapped <<- TRUE
      generated <- vapply(p$layers, function(layer) isTRUE(attr(layer, ".fmt_tag_generated")),
                           logical(1))
      if (any(generated)) p$layers <- p$layers[!generated]
      return(p)
    }
    if (is.list(p)) {
      if (!is.null(dim(p))) cli::cli_abort("Plot lists must be one-dimensional.")
      return(lapply(p, clear_tags))
    }
    p
  }
  plot <- clear_tags(plot)
  if (wrapped) cli::cli_warn("Wrapped plots are skipped; only editable data plots receive tags.")
  info <- .to_plot_list(plot)
  map_leaves <- .map_plot_leaves
  special <- c("patchwork", "spacer", "guide_area", "inset_patch", "wrapped_patch", "free_plot")
  direct <- !any(vapply(info$plots, inherits, logical(1L), special))
  plots <- if (direct) info$plots else {
    leaves <- list()
    for (p in info$plots) {
      invisible(map_leaves(p, function(leaf) {
        leaves[[length(leaves) + 1L]] <<- leaf
        leaf
      }, read_only = TRUE))
    }
    leaves
  }
  n <- length(plots)
  if (n == 0L) return(plot)
  if (automatic) {
    cli::cli_warn("Existing patchwork tag levels are preserved; automatic labels may overlap the new fmt_tag() labels.")
  }

  if (is.null(labels)) {
    labels <- .fmt_tag_labels(n)
  } else if (!is.character(labels) || !is.null(dim(labels)) || length(labels) == 0L ||
             anyNA(labels) || any(!grepl("[^\\h\\v]", labels, perl = TRUE))) {
    cli::cli_abort("{.arg labels} must be a non-empty character vector without missing or blank labels.")
  }
  for (nm in c("size", "label.size")) {
    value <- get(nm)
    if (!is.numeric(value) || is.object(value) || !is.null(dim(value)) ||
        length(value) == 0L || any(!is.finite(value)) ||
        (nm == "size" && any(value <= 0)) ||
        (nm == "label.size" && (length(value) != 1L || any(value < 0)))) {
      requirement <- if (nm == "size") "a non-empty vector of finite positive numbers"
                     else "one finite non-negative number"
      cli::cli_abort("{.arg {nm}} must be {requirement}.")
    }
  }
  if (!(is.character(color) || is.numeric(color) || (is.logical(color) && all(is.na(color)))) ||
      length(color) == 0L || !is.null(dim(color)) || (is.numeric(color) && is.object(color)) ||
      (is.numeric(color) && any(!is.finite(color) & !is.na(color)))) {
    cli::cli_abort("{.arg color} must contain valid R colour specifications.")
  }
  missing_color <- anyNA(color)
  palette <- if (!missing_color && is.character(color) && !is.object(color) &&
                 length(color) >= 1024L && .pal_use_unique(color)) unique(color) else color
  rgba <- tryCatch(grDevices::col2rgb(palette, alpha = TRUE), error = function(e) {
    cli::cli_abort("{.arg color} must contain valid R colour specifications.", parent = e)
  })
  if (missing_color) {
    missing <- is.na(color)
    color <- if (is.numeric(color)) {
      grDevices::rgb(rgba[1, ], rgba[2, ], rgba[3, ], rgba[4, ], maxColorValue = 255)
    } else as.character(color)
    color[missing] <- "transparent"
  }
  if (!(length(fontface) == 1L && is.null(dim(fontface)) && !is.object(fontface) &&
        ((is.character(fontface) && fontface %in% c("plain", "bold", "italic", "bold.italic", "symbol")) ||
         (is.numeric(fontface) && fontface %in% 1:5)))) {
    cli::cli_abort("{.arg fontface} must be one valid font face name or number from 1 to 5.")
  }
  unit_device <- NULL
  previous_device <- grDevices::dev.cur()
  on.exit({
    if (!is.null(unit_device) && unit_device %in% grDevices::dev.list()) {
      grDevices::dev.off(unit_device)
      if (previous_device %in% grDevices::dev.list()) grDevices::dev.set(previous_device)
    }
  }, add = TRUE)
  font_sizes <- NULL
  unit_values <- function(value) {
    physical <- c("inches", "cm", "mm", "points", "picas", "bigpts",
                  "dida", "cicero", "scaledpts")
    if (inherits(value, "simpleUnit") || all(grid::unitType(value) %in% physical)) {
      return(as.numeric(value))
    }
    if (is.null(unit_device)) {
      grDevices::pdf(NULL, width = 7, height = 7)
      unit_device <<- grDevices::dev.cur()
    }
    if (is.null(font_sizes)) font_sizes <<- unique(size)
    unlist(lapply(font_sizes, function(font_size) {
      grid::pushViewport(grid::viewport(gp = grid::gpar(fontsize = font_size)))
      on.exit(grid::popViewport())
      c(grid::convertWidth(value, "mm", valueOnly = TRUE),
        grid::convertHeight(value, "mm", valueOnly = TRUE))
    }))
  }
  for (nm in c("label.padding", "label.r")) {
    value <- get(nm)
    allowed_lengths <- if (nm == "label.padding") c(1L, 2L, 4L) else 1L
    values <- if (grid::is.unit(value) && length(value) %in% allowed_lengths) {
      tryCatch(unit_values(value), error = function(e) NA_real_)
    } else NA_real_
    if (any(!is.finite(values)) || any(values < 0)) {
      cli::cli_abort("{.arg {nm}} must be a finite non-negative grid unit of length {.or {allowed_lengths}}.")
    }
  }
  label.padding <- rep(label.padding, length.out = 4L)

  if (length(labels) < n) {
    labels <- rep_len(labels, n)
    cli::cli_warn("Labels recycled to match number of plots.")
  }

  pos <- .resolve_tag_position(label_position)
  outside <- pos$outside
  recycle <- function(x) if (length(x) == n && is.null(attributes(x))) x else rep_len(x, n)
  npcx <- recycle(pos$x)
  npcy <- recycle(pos$y)
  size <- recycle(size)
  color <- recycle(color)
  # ggpp labels and plain grobs need the inherited plot theme family.
  base_theme <- ggplot2::theme_get()
  last_tag_theme <- last_tag_family <- NULL
  tag_themes <- list()
  tag_families <- character()
  family <- if (!outside && "family" %in% ...names()) rep("", n) else vapply(plots, function(p) {
    if (!is.null(last_tag_family) && identical(p$theme, last_tag_theme)) return(last_tag_family)
    for (j in seq_along(tag_themes)) {
      if (identical(p$theme, tag_themes[[j]])) {
        last_tag_theme <<- p$theme
        last_tag_family <<- tag_families[[j]]
        return(last_tag_family)
      }
    }
    value <- ggplot2::calc_element("plot.tag", base_theme + p$theme)$family
    last_tag_theme <<- p$theme
    last_tag_family <<- if (is.character(value) && length(value) == 1L && !is.na(value)) value else ""
    if (n >= 8L && length(tag_themes) < 8L) {
      tag_themes[length(tag_themes) + 1L] <<- list(p$theme)
      tag_families[length(tag_families) + 1L] <<- last_tag_family
    }
    last_tag_family
  }, character(1))

  if (outside) {
    half <- grid::unit(label.size / 2, "mm")
    pad_x <- (label.padding[4L] - label.padding[2L]) / 2
    pad_y <- (label.padding[3L] - label.padding[1L]) / 2
    border_width <- label.size * ggplot2::.pt
  }
  previous_facets <- facet_columns <- NULL
  dynamic_facets <- FALSE
  for (i in seq_len(n)) {
    if (outside) {
      # Boxed label drawn OUTSIDE the panel, in the plot's margin region:
      # a full-plot patchwork inset (align_to = "full", NPC relative to the
      # whole plot) holding a label box anchored at the corner. The inset's
      # plot.background is blanked so it does not paint over the plot.
      # The box is pulled in by half its border width, otherwise the outer
      # half of the stroke falls outside the plot and is clipped.
      left <- npcx[i] < 0.5
      top <- npcy[i] > 0.5
      txt <- grid::textGrob(
        labels[i],
        gp = grid::gpar(fontsize = size[i], fontface = fontface, col = color[i],
                        fontfamily = family[i])
      )
      txt$x <- grid::unit(0.5, "npc") + pad_x
      txt$y <- grid::unit(0.5, "npc") + pad_y
      box <- grid::grobTree(
        grid::roundrectGrob(
          r = label.r,
          gp = grid::gpar(col = if (label.size == 0) NA else color[i], fill = "white",
                          lwd = border_width)
        ),
        txt,
        vp = grid::viewport(
          x = grid::unit(npcx[i], "npc") + if (left) half else -half,
          y = grid::unit(npcy[i], "npc") + if (top) -half else half,
          width = grid::grobWidth(txt) + label.padding[2] + label.padding[4],
          height = grid::grobHeight(txt) + label.padding[1] + label.padding[3],
          just = c(if (left) 0 else 1, if (top) 1 else 0),
          gp = grid::gpar(fontsize = size[i])
        )
      )
      inset <- patchwork::inset_element(
        patchwork::wrap_elements(full = box) +
          ggplot2::theme(plot.background = ggplot2::element_blank()),
        left = 0, bottom = 0, right = 1, top = 1,
        align_to = "full", clip = FALSE, on_top = TRUE, ignore_tag = TRUE
      )
      attr(inset, ".fmt_tag_generated") <- TRUE
      tagged <- plots[[i]] + inset
      # Keep the inset as a child: an inset-class container suppresses automatic
      # tags on its data plot when ignore_tag is TRUE.
      holder <- patchwork::wrap_plots(list()) + patchwork::plot_layout()
      holder$patches <- tagged$patches
      holder$patches$plots <- lapply(seq_along(tagged), function(j) tagged[[j]])
      plots[[i]] <- holder
    } else {
      facet <- plots[[i]]$facet$params
      facets <- c(facet$facets, facet$rows, facet$cols)
      uses_lookup <- function(expr) {
        if (rlang::is_missing(expr) || !is.call(expr)) return(FALSE)
        if (isTRUE(rlang::call_name(expr) %in% c("get", "get0"))) return(TRUE)
        any(vapply(as.list(expr)[-1L], uses_lookup, logical(1)))
      }
      if (!identical(facets, previous_facets)) {
        dynamic_facets <- any(vapply(facets, function(facet) {
          uses_lookup(rlang::get_expr(facet))
        }, logical(1L)))
        facet_columns <- if (!dynamic_facets) .plot_facet_columns(plots[[i]])
        previous_facets <- facets
      }
      plots[[i]] <- plots[[i]] + .fmt_tag_layer(
        npcx[i], npcy[i], labels[i], size = size[i], fontface = fontface,
        color = color[i], theme_family = family[i], label.size = label.size,
        label.padding = label.padding, label.r = label.r,
        facet_columns = facet_columns, dynamic_facets = dynamic_facets, ...
      )
    }
  }

  i <- 0L
  restored <- if (direct) plots else lapply(info$plots, map_leaves, fun = function(p) {
    i <<- i + 1L
    plots[[i]]
  })
  .from_plot_list(restored, info$is_patchwork, info$is_single, pw_orig = info$pw_orig)
}

# Bijective base-26 labels, extended a digit at a time across longer labels.
.fmt_tag_labels <- function(n) {
  if (n <= 26L) return(LETTERS[seq_len(n)])
  count <- n - 26L
  prefixes <- .fmt_tag_labels(ceiling(count / 26L))
  c(LETTERS, paste0(rep(prefixes, each = 26L, length.out = count),
                    rep_len(LETTERS, count)))
}

# The boxed in-panel label of fmt_tag(). It is built here rather than in
# fmt_tag(): the layer's mapping, its ggproto() geom and draw_panel() keep the
# frame they are made in, and fmt_tag()'s frame holds every plot it tags, so
# each tagged plot carried all of them (8 MB a panel for four 1e5-point
# plots, 2026-10-26). The arguments are evaluated first, so that no promise
# keeps fmt_tag()'s frame either. `theme_family` is the plot theme's font,
# used unless `...` names a `family` of its own.
.fmt_tag_layer <- function(npcx, npcy, label, size, fontface, color,
                           theme_family, label.size, label.padding, label.r,
                           ..., facet_columns = character(), dynamic_facets = FALSE) {
  list(npcx, npcy, label, size, fontface, color, theme_family, label.size,
       label.padding, label.r, facet_columns, dynamic_facets, ...)
  tag_data <- data.frame(npcx = npcx, npcy = npcy, label = label)
  columns <- names(tag_data)
  collide <- columns %in% facet_columns
  if (any(collide)) {
    columns[collide] <- tail(make.unique(c(facet_columns, columns,
      paste0(".fmt_tag_", columns[collide]))), sum(collide))
    names(tag_data) <- columns
  }
  layer <- ggpp::geom_label_npc(
    data = tag_data,
    mapping = ggplot2::aes(npcx = .data[[columns[1L]]], npcy = .data[[columns[2L]]],
                           label = .data[[columns[3L]]]),
    inherit.aes = FALSE,
    show.legend = FALSE,
    size = size,
    fontface = fontface,
    color = color,
    size.unit = "pt",
    label.size = label.size,
    label.padding = label.padding,
    label.r = label.r,
    ...
  )
  if (dynamic_facets) {
    # Supply the annotation only after the original layers train the facets.
    layer$data <- data.frame(row.names = 1L)
    layer$compute_aesthetics <- function(self, data, plot) data
    layer$compute_statistic <- eval(quote(function(self, data, layout) {
      data.frame(tag_data, PANEL = layout$layout$PANEL, group = -1L)
    }), list2env(list(tag_data = tag_data), parent = baseenv()))
  }
  # NPC belongs to the displayed panel, not the data coordinate system.
  layer$geom <- ggplot2::ggproto(NULL, ggpp::GeomLabelNpc,
    draw_panel = function(data, panel_params, coord, parse = FALSE, na.rm = FALSE,
                          label.padding = grid::unit(0.25, "lines"),
                          label.r = grid::unit(0.15, "lines"), label.size = 0.25,
                          size.unit = "mm") {
      panel_coord <- ggplot2::ggproto(NULL, coord,
        backtransform_range = function(panel_params) list(x = c(0, 1), y = c(0, 1)),
        transform = function(data, panel_params) data
      )
      ggpp::GeomLabelNpc$draw_panel(data, panel_params, panel_coord,
        parse = parse, na.rm = na.rm, label.padding = label.padding,
        label.r = label.r, label.size = label.size, size.unit = size.unit)
    }
  )
  if (!"family" %in% ...names()) layer$aes_params$family <- theme_family
  attr(layer, ".fmt_tag_generated") <- TRUE
  layer
}

# ---- fmt_legend helpers ----

# Legend aesthetics formatted by fmt_legend() and fmt_text(), including the
# aesthetics renamed by ggnewscale for multiple scales.
.is_legend_aes <- function(aesthetics) {
  renamed <- grep("_ggnewscale_", aesthetics, fixed = TRUE)
  if (length(renamed)) {
    aesthetics[renamed] <- sub("_ggnewscale_[0-9]+$", "", aesthetics[renamed])
  }
  aesthetics %in% c("colour", "color", "fill", "shape", "size", "linewidth", "alpha", "linetype", "stroke")
}

# Title every legend of one plot through labs(), scale names and explicit
# guides, keeping guide types and their other settings. Only mapped legend
# aesthetics are labelled, so ggplot2 reports no unknown labels.
# Stat defaults contribute scales only through calculated or staged mappings.
.stat_calculated_aes <- function(stat, defaults = stat$default_aes) {
  calculated <- function(value) {
    expr <- rlang::get_expr(value)
    if (rlang::is_missing(expr)) return(FALSE)
    if (is.symbol(expr)) return(grepl("^\\.\\..+\\.\\.$", as.character(expr)))
    if (!is.call(expr)) return(FALSE)
    if (any(rlang::call_name(expr) %in% c("after_stat", "stat", "stage"))) return(TRUE)
    for (arg in as.list(expr)[-1L]) {
      if (calculated(arg)) return(TRUE)
    }
    FALSE
  }
  if (!length(defaults)) return(defaults[logical()])
  defaults[vapply(defaults, calculated, logical(1))]
}

# Resolve inherited, local and calculated mappings before testing legend use.
.legend_layer_mapping <- function(layer, plot_mapping, defaults = .stat_calculated_aes(layer$stat)) {
  mapping <- layer$mapping
  if (isTRUE(layer$inherit.aes) && length(plot_mapping)) {
    mapping <- if (!length(mapping)) plot_mapping else
      c(plot_mapping[setdiff(names(plot_mapping), names(mapping))], mapping)
  }
  supplemental <- if (length(defaults)) setdiff(names(defaults), names(mapping))
  mapping <- if (length(supplemental)) {
    c(mapping, defaults[supplemental])
  } else if (length(mapping) && is.list(mapping) && all(names(attributes(mapping)) %in% "names")) {
    mapping
  } else c(mapping)
  fixed <- names(layer$aes_params)
  if (length(fixed) || length(mapping) != length(names(mapping)) || anyDuplicated(names(mapping))) {
    mapping <- mapping[setdiff(names(mapping), fixed)]
  }
  if (!length(mapping)) return(mapping)
  disabled <- vapply(mapping, function(value) is.null(rlang::get_expr(value)), logical(1))
  if (any(disabled)) mapping[!disabled] else mapping
}

.set_legend_title <- function(p, label) {
  rename_guide <- function(guide) {
    if (!inherits(guide, "Guide") || inherits(guide, "GuideNone")) return(guide)
    params <- guide$params
    if ("title" %in% names(params) && identical(params$title, label)) return(guide)
    params["title"] <- list(label)
    do.call(ggplot2::ggproto, list(NULL, guide, params = params), envir = baseenv())
  }
  previous_defaults <- calculated <- NULL
  mapped <- unique(c(if (!length(p$layers)) names(p$mapping), unlist(lapply(p$layers, function(layer) {
    stat <- layer$stat
    defaults <- stat$default_aes
    if (!rlang::is_reference(defaults, previous_defaults)) {
      calculated <<- .stat_calculated_aes(stat, defaults)
      previous_defaults <<- defaults
    }
    names(.legend_layer_mapping(layer, p$mapping, defaults = calculated))
  }), use.names = FALSE), unlist(lapply(p$scales$scales, function(sc) {
    sc$aesthetics
  }), use.names = FALSE)))
  mapped <- mapped[.is_legend_aes(mapped)]
  existing <- p$labels
  if (length(mapped) && (!all(mapped %in% names(existing)) ||
      !all(vapply(existing[mapped], identical, logical(1), y = label)))) {
    p <- p + do.call(ggplot2::labs, stats::setNames(
      rep(list(label), length(mapped)), mapped
    ), quote = TRUE)
  }
  scales <- lapply(p$scales$scales, function(sc) {
    if (!any(.is_legend_aes(sc$aesthetics))) return(sc)
    guide <- rename_guide(sc$guide)
    if (identical(sc$name, label) && identical(sc$guide, guide)) return(sc)
    do.call(ggplot2::ggproto, list(NULL, sc, name = label,
      guide = guide), quote = TRUE, envir = baseenv())
  })
  if (!identical(scales, p$scales$scales)) {
    p$scales <- do.call(ggplot2::ggproto, list(NULL, p$scales, scales = scales),
                        envir = baseenv())
  }
  if (inherits(p$guides, "Guides")) {
    guides <- p$guides$guides
    selected <- names(guides)[.is_legend_aes(names(guides))]
    guides[selected] <- lapply(guides[selected], rename_guide)
    if (!identical(guides, p$guides$guides)) {
      p$guides <- do.call(ggplot2::ggproto, list(NULL, p$guides, guides = guides),
                          envir = baseenv())
    }
  }
  p
}

# ---- fmt_legend ----

#' Format legend position and style
#'
#' Adjust legend position, direction, layout, scaling, and optionally
#' collect legends across a multi-plot patchwork.
#'
#' @param plot A ggplot, patchwork, or list of ggplot objects.
#' @param legend.position Legend position. Accepts:
#'   \itemize{
#'     \item Character: `"top"`, `"bottom"`, `"left"`, `"right"`, `"none"`, `"inside"`.
#'     \item Shorthand corner codes: `"br"`, `"bl"`, `"tr"`, `"tl"` (inside
#'       plot corners).
#'     \item Numeric vector of length 2: `c(x, y)` coordinates (0-1) for
#'       inside-plot positioning. The legend side nearest each coordinate is
#'       placed at it; a coordinate of exactly 0.5 centres the legend.
#'   }
#'   Default `NULL` (no change).
#' @param legend.direction `"horizontal"` or `"vertical"`. Default `NULL`.
#' @param legend_theme A ggplot2 theme object for legend styling, e.g.,
#'   [theme_legend1()]. Applied after position/direction settings so it can
#'   override them. Existing guide-local styling is merged with the requested
#'   legend styling. Default `NULL` (no extra styling).
#' @param collect Logical. If `TRUE` and input is a patchwork, collect guides
#'   at its top level, including a single data plot with a guide area.
#'   Identical rendered guides are deduplicated; different guides remain separate.
#'   Collection is skipped with a warning when its scope contains visible inside legends;
#'   their guides are kept in each subplot instead of being dropped by patchwork.
#'   Nested \code{keep} layouts and disabled guides do not block outer collection.
#'   List inputs retain their list type and produce a warning when collection is
#'   requested. Default `FALSE`.
#' @param title Character vector of legend titles, one per subplot. Recycled
#'   to match the number of subplots. Automatically detects which aesthetics
#'   (colour, fill, shape, etc.) are mapped and renames their legend titles.
#'   Also covers aesthetics renamed by \pkg{ggnewscale} for multiple scales.
#'   An empty string removes the titles without leaving space.
#'   Default `NULL` (no change).
#' @param scale One finite positive number. Proportionally scale the legend.
#'   \code{0.8} = shrink to 80\%, \code{1.2} = enlarge to 120\%.
#'   Adjusts key size, text size, title size, point size, and spacing
#'   together, including explicit \code{legend.key.spacing.x/y}.
#'   Also scales \code{legend.margin}, \code{legend.box.margin} and margins
#'   set on or inherited by \code{legend.text} and \code{legend.title}.
#'   Each subplot uses its own theme after applying new legend styling.
#'   Blank text and title elements remain blank, and grid units are retained.
#'   Default \code{NULL} (no scaling).
#' @param scale_width One finite positive number. Scale legend key width independently.
#'   Multiplies the overall factor when `scale` is supplied.
#'   Default \code{NULL} (no change).
#' @param scale_height One finite positive number. Scale legend key height independently.
#'   Multiplies the overall factor when `scale` is supplied.
#'   Default \code{NULL} (no change).
#' @param ncol One finite positive integer giving the columns in the legend layout (passed to
#'   [ggplot2::guide_legend()]).
#' @param nrow One finite positive integer giving the rows in the legend layout (passed to
#'   [ggplot2::guide_legend()]).
#' @param ... Additional arguments passed to [ggplot2::theme()], e.g.,
#'   `legend.text`, `legend.key.size`, `legend.background`. A
#'   `legend.justification` or `legend.justification.inside` given here
#'   replaces the justification derived from `legend.position`.
#'
#' @return Same type as input.
#'
#' @details Existing guide types, order, reversal and aesthetic overrides are
#'   retained. Layout controls apply to symbol legends; continuous colour bars
#'   and colour steps retain their native guide type. Disabled guides stay hidden.
#'   Explicit axis guides remain unchanged.
#'   Later explicit guide definitions replace earlier layout controls.
#'   Local guide dimensions use the guide's own position and direction.
#'   Independent dimensions retain inheritance from local key sizes.
#'   Automatic dimensions and margins continue to adapt after position changes.
#'   Reused scaled guides compose their glyph factors without recursive callbacks.
#'   Hiding via \code{legend.position = "none"} retains explicit guide settings,
#'   so a later position change can show them again; disabled guides stay disabled.
#'   Formatting does not modify caller-owned scales or guides and does not build
#'   the plot or evaluate layer data callbacks.
#'   Guide and scale clones do not retain the formatter's input or working plots.
#'   Repeated unchanged layouts reuse the guide container, and layout updates
#'   retain a stable parent while preserving current guide settings.
#'   Collection checks include fixed aesthetics with explicit scale limits when
#'   layers force their legend display through \code{show.legend = TRUE}.
#'   Mappings using \code{I()} without explicit scale limits do not block
#'   guide collection.
#'
#'   Nested patchwork layouts, annotations, list names and free settings are
#'   retained. Spacers, guide areas, wrapped graphics and inset overlays are
#'   preserved. Position, style and spacing changes also apply to annotations of
#'   existing collected-guide layouts at each nesting level.
#'   Calls with no formatting controls or only neutral size factors return the
#'   original object unchanged
#'   after checking the input container.
#'   Parameter validation also applies to containers without editable data plots.
#'
#' @examples
#' library(ggplot2)
#' p <- ggplot(iris, aes(Sepal.Length, Sepal.Width, color = Species)) + geom_point()
#'
#' fmt_legend(p, legend.position = "bottom", legend.direction = "horizontal")
#' fmt_legend(p, legend.position = "none")
#' fmt_legend(p, legend.position = "br")
#' fmt_legend(p, legend.position = c(0.9, 0.2))
#' fmt_legend(p, legend.position = "br", legend_theme = theme_legend1())
#'
#' # Scale legend to 80% of current size
#' fmt_legend(p, scale = 0.8)
#'
#' # Scale width and height independently
#' fmt_legend(p, scale_width = 1.5, scale_height = 0.5)
#'
#' @export
#' @family plot formatting
fmt_legend <- function(plot,
                       legend.position = NULL,
                       legend.direction = NULL,
                       legend_theme = NULL,
                       collect = FALSE,
                       title = NULL,
                       scale = NULL,
                       scale_width = NULL,
                       scale_height = NULL,
                       ncol = NULL,
                       nrow = NULL,
                       ...) {
  for (nm in c("scale", "scale_width", "scale_height", "ncol", "nrow")) {
    value <- get(nm)
    if (!is.null(value) && (is.object(value) || !is.null(dim(value))))
      cli::cli_abort("{.arg {nm}} must be a plain numeric scalar or NULL.")
  }
  for (nm in c("scale", "scale_width", "scale_height")) {
    value <- get(nm)
    if (is.numeric(value) && !is.complex(value) && length(value) == 1L &&
        is.finite(value) && value == 1) assign(nm, NULL)
  }
  if (is.null(legend.position) && is.null(legend.direction) && is.null(legend_theme) &&
      identical(collect, FALSE) && is.null(title) && is.null(scale) &&
      is.null(scale_width) && is.null(scale_height) && is.null(ncol) &&
      is.null(nrow) && ...length() == 0L) {
    invisible(.to_plot_list(plot))
    return(plot)
  }
  if (!is.null(legend.position)) {
    if (!is.null(dim(legend.position)) || is.object(legend.position))
      cli::cli_abort("{.arg legend.position} must be a plain position string or coordinate pair.")
    valid <- (is.character(legend.position) && length(legend.position) == 1L &&
      !is.na(legend.position) && legend.position %in%
        c("top", "bottom", "left", "right", "none", "inside", "br", "bl", "tr", "tl")) ||
      (is.numeric(legend.position) && !is.complex(legend.position) &&
       length(legend.position) == 2L && all(is.finite(legend.position)) &&
       all(legend.position >= 0 & legend.position <= 1))
    if (!valid) cli::cli_abort("{.arg legend.position} must be one supported position or two finite coordinates in [0, 1].")
  }
  if (!is.null(legend.direction) &&
      !(is.character(legend.direction) && is.null(dim(legend.direction)) && length(legend.direction) == 1L &&
        !is.na(legend.direction) && legend.direction %in% c("horizontal", "vertical"))) {
    cli::cli_abort("{.arg legend.direction} must be 'horizontal' or 'vertical'.")
  }
  if (!is.null(legend_theme) && !inherits(legend_theme, "theme")) {
    cli::cli_abort("{.arg legend_theme} must be a ggplot2 theme object or NULL.")
  }
  if (!is.logical(collect) || !is.null(dim(collect)) || length(collect) != 1L || is.na(collect)) {
    cli::cli_abort("{.arg collect} must be TRUE or FALSE.")
  }
  if (!is.null(title) && (!is.character(title) || !is.null(dim(title)) || !length(title) || anyNA(title))) {
    cli::cli_abort("{.arg title} must be a non-empty character vector without missing values.")
  }
  for (nm in c("scale", "scale_width", "scale_height", "ncol", "nrow")) {
    value <- get(nm)
    if (is.null(value)) next
    valid <- is.numeric(value) && !is.complex(value) && length(value) == 1L &&
      is.finite(value) && value > 0
    integer <- nm %in% c("ncol", "nrow")
    if (valid && integer) valid <- value == floor(value) && value <= .Machine$integer.max
    if (!valid) {
      requirement <- if (integer) "one finite positive integer" else "one finite positive number"
      cli::cli_abort("{.arg {nm}} must be {requirement} or NULL.")
    }
  }
  info <- .to_plot_list(plot, recurse = TRUE)
  plots <- info$plots
  n <- length(plots)
  if (collect && !info$is_patchwork && !info$is_single) {
    cli::cli_warn("{.arg collect} requires a patchwork input; the formatted list retains its list type.")
  }
  if (n == 0L) return(plot)

  is_legend_aes <- .is_legend_aes
  # ---- Rename legend titles per subplot ----
  if (!is.null(title)) {
    title <- rep_len(title, n)
    # ggplot2 leaves no space only for a NULL title.
    for (i in seq_len(n)) {
      plots[[i]] <- .set_legend_title(plots[[i]], if (identical(title[i], "")) NULL else title[i])
    }
  }

  # ---- Resolve corner shorthand to numeric coordinates ----
  corner_map <- list(
    br = c(0.95, 0.05), bl = c(0.05, 0.05),
    tr = c(0.95, 0.95), tl = c(0.05, 0.95)
  )
  if (is.character(legend.position) && legend.position %in% names(corner_map)) {
    legend.position <- corner_map[[legend.position]]
  }

  # ---- Build justification ----
  legend.justification <- NULL
  if (is.numeric(legend.position) && length(legend.position) == 2) {
    # 0 below the centre, 1 above it, 0.5 at it.
    legend.justification <- 0.5 + sign(legend.position - 0.5) / 2
  } else if (is.character(legend.position)) {
    legend.justification <- switch(legend.position,
      "top"    = c(0.5, 0),
      "bottom" = c(0.5, 1),
      "left"   = c(1, 0.5),
      "right"  = c(0, 0.5),
      NULL
    )
  }

  # ---- Build theme ----
  theme_args <- list(...)
  if (is.numeric(legend.position)) {
    theme_args$legend.position <- "inside"
    theme_args$legend.position.inside <- legend.position
    # The inside justification inherits legend.justification in ggplot2.
    theme_args$legend.justification.inside <- theme_args$legend.justification.inside %||%
      theme_args$legend.justification %||% legend.justification
  } else if (!is.null(legend.position)) {
    theme_args$legend.position <- legend.position
  }
  if (!is.null(legend.direction))
    theme_args$legend.direction <- legend.direction
  if (!is.null(legend.justification) && !is.numeric(legend.position))
    theme_args$legend.justification <- theme_args$legend.justification %||% legend.justification

  leg_theme <- do.call(ggplot2::theme, theme_args)

  # Append legend_theme without replacing the existing guide type.
  if (!is.null(legend_theme) && inherits(legend_theme, "theme")) {
    leg_theme <- leg_theme + legend_theme
  }

  guide_args <- list()
  if (!is.null(ncol)) guide_args$ncol <- ncol
  if (!is.null(nrow)) guide_args$nrow <- nrow

  # ---- Style and scale each subplot from its effective theme ----
  get_unit <- function(theme, element) {
    el <- ggplot2::calc_element(element, theme)
    if (grid::is.unit(el)) el else grid::unit(1.2, "lines")
  }
  scaling <- !is.null(scale)
  resizing <- scaling || !is.null(scale_width) || !is.null(scale_height)
  delayedAssign("base_theme", ggplot2::theme_get())
  factor <- if (scaling) scale else 1
  is_position <- function(position, value) identical(unname(position), value)
  style_guide <- function(guide, th) {
    if (!inherits(guide, "Guide") || inherits(guide, "GuideNone")) return(guide)
    params <- guide$params
    if (length(guide_args) && inherits(guide, "GuideLegend") &&
        !inherits(guide, "GuideColourbar")) params[names(guide_args)] <- guide_args
    if (!is.null(leg_theme$legend.position)) {
      params$position <- if (is_position(leg_theme$legend.position, "none")) NULL else
        leg_theme$legend.position
    }
    if (!is.null(leg_theme$legend.direction)) params$direction <- leg_theme$legend.direction
    if (!is.null(params$theme)) {
      local <- params$theme + leg_theme
      params$theme <- local
      if (scaling || !is.null(scale_width) || !is.null(scale_height)) {
        effective <- th + local
        args <- list()
        if (scaling) {
          for (nm in c("legend.text", "legend.title")) {
            el <- ggplot2::calc_element(nm, effective)
            if (inherits(el, "element_text") && !is.null(el$size)) {
              styled <- local[[nm]]
              if (!inherits(styled, "element_text")) styled <- ggplot2::element_text()
              source_size <- effective[[nm]]$size
              styled$size <- if (is.null(source_size)) ggplot2::rel(factor) else
                if (inherits(source_size, "rel")) source_size * factor else el$size * factor
              if (!is.null(styled$margin) || any(as.numeric(el$margin) != 0, na.rm = TRUE)) {
                styled$margin <- el$margin * factor
              }
              args[[nm]] <- styled
            }
          }
          for (nm in c("legend.key.size", "legend.key.width", "legend.key.height",
                       "legend.key.spacing", "legend.key.spacing.x", "legend.key.spacing.y",
                       "legend.margin")) {
            if (nm %in% c("legend.key.width", "legend.key.height") &&
                inherits(local[[nm]], "rel")) next
            if (!is.null(local[[nm]])) args[[nm]] <- get_unit(effective, nm) * factor
          }
        }
        if (!is.null(scale_width) && !is.null(local$legend.key.width)) {
          args$legend.key.width <- if (inherits(local$legend.key.width, "rel")) {
            local$legend.key.width * scale_width
          } else get_unit(effective, "legend.key.width") * factor * scale_width
        }
        if (!is.null(scale_height) && !is.null(local$legend.key.height)) {
          args$legend.key.height <- if (inherits(local$legend.key.height, "rel")) {
            local$legend.key.height * scale_height
          } else get_unit(effective, "legend.key.height") * factor * scale_height
        }
        if (length(args)) params$theme <- local + do.call(ggplot2::theme, args)
      }
    }
    if (identical(params, guide$params)) return(guide)
    do.call(ggplot2::ggproto, list(NULL, guide, params = params), envir = baseenv())
  }
  size_elements <- if (scaling) {
    units <- c("legend.key.size", "legend.key.width", "legend.key.height",
               "legend.key.spacing", "legend.key.spacing.x", "legend.key.spacing.y",
               "legend.spacing", "legend.spacing.x", "legend.spacing.y",
               "legend.box.spacing", "legend.margin", "legend.box.margin")
    intersect(units, names(ggplot2::get_element_tree()))
  }
  last_legend_theme <- last_scaled_theme <- NULL
  scaled_theme <- function(th) {
    if (identical(th, last_legend_theme)) return(last_scaled_theme)
    scale_args <- list()
    if (scaling) {
      for (element in c("legend.text", "legend.title")) {
        el <- ggplot2::calc_element(element, th)
        if (inherits(el, "element_text") && !is.null(el$size)) {
          styled <- th[[element]]
          if (!inherits(styled, "element_text")) styled <- ggplot2::element_text()
          source_size <- th[[element]]$size
          styled$size <- if (is.null(source_size)) ggplot2::rel(factor) else
            if (inherits(source_size, "rel")) source_size * factor else el$size * factor
          if (!is.null(styled$margin) || any(as.numeric(el$margin) != 0, na.rm = TRUE)) {
            styled$margin <- el$margin * factor
          }
          scale_args[[element]] <- styled
        }
      }
      for (element in size_elements) {
        if (element %in% c("legend.key.width", "legend.key.height") &&
            inherits(th[[element]], "rel")) next
        if (!is.null(th[[element]])) scale_args[[element]] <- get_unit(th, element) * factor
      }
    }
    if (!is.null(scale_width)) {
      width <- th$legend.key.width %||% ggplot2::rel(1)
      scale_args$legend.key.width <- if (inherits(width, "rel")) width * scale_width else
        get_unit(th, "legend.key.width") * factor * scale_width
    }
    if (!is.null(scale_height)) {
      height <- th$legend.key.height %||% ggplot2::rel(1)
      scale_args$legend.key.height <- if (inherits(height, "rel")) height * scale_height else
        get_unit(th, "legend.key.height") * factor * scale_height
    }
    last_legend_theme <<- th
    last_scaled_theme <<- if (length(scale_args)) do.call(ggplot2::theme, scale_args)
    last_scaled_theme
  }
  theme_requested <- length(leg_theme) || isTRUE(attr(leg_theme, "complete"))
  style_requested <- theme_requested || length(guide_args) || resizing
  if (style_requested) for (i in seq_len(n)) {
    p <- plots[[i]]
    if (theme_requested) p <- p + leg_theme
    th <- if (resizing) base_theme + p$theme
    if (inherits(p$guides, "Guides")) {
      guides <- p$guides$guides
      selected <- names(guides)[is_legend_aes(names(guides))]
      if (length(selected)) guides[selected] <- lapply(guides[selected], style_guide, th = th)
      if (!identical(guides, p$guides$guides)) {
        p$guides <- do.call(ggplot2::ggproto, list(NULL, p$guides, guides = guides),
                            envir = baseenv())
      }
    }
    scales <- lapply(p$scales$scales, function(sc) {
      if (!any(is_legend_aes(sc$aesthetics))) return(sc)
      guide <- style_guide(sc$guide, th)
      if (identical(guide, sc$guide)) return(sc)
      do.call(ggplot2::ggproto, list(NULL, sc, guide = guide), envir = baseenv())
    })
    if (!identical(scales, p$scales$scales)) {
      p$scales <- do.call(ggplot2::ggproto, list(NULL, p$scales, scales = scales),
                          envir = baseenv())
    }
    scaled <- if (resizing) scaled_theme(th)
    if (!is.null(scaled)) p <- p + scaled
    plots[[i]] <- p
  }

  # ---- Resolve default guide layout and glyph scaling during building ----
  if (length(guide_args) || scaling) {
    process_keys <- function(self, params, layers, data = NULL, theme = NULL) {
      native <- ggplot2::ggproto_parent(self$.fmt_legend_source, self)$process_layers
      args <- list(params, layers, data)
      if (any(c("theme", "...") %in% names(formals(environment(native)$f)))) args$theme <- theme
      params <- do.call(native, args)
      for (i in seq_along(params$decor)) {
        for (nm in c("size", "linewidth", "stroke")) {
          value <- params$decor[[i]]$data[[nm]]
          if (is.numeric(value)) params$decor[[i]]$data[[nm]] <- value * self$.fmt_legend_scale
        }
      }
      params
    }
    environment(process_keys) <- baseenv()
    # Resolve default guides during normal building, without evaluating data here.
    setup_guides <- function(self, scales, aesthetics = NULL,
                              default = self$missing, missing = self$missing) {
      resolved <- ggplot2::ggproto_parent(self$.fmt_legend_parent, self)$setup(
        scales, aesthetics, default, missing
      )
      explicit <- c(self$guides, lapply(scales, function(sc) sc$guide))
      guides <- lapply(seq_along(resolved$guides), function(j) {
        guide <- resolved$guides[[j]]
        if (!inherits(guide, "GuideLegend") ||
            inherits(guide, c("GuideColourbar", "GuideNone"))) return(guide)
        params <- guide$params
        updates <- self$.fmt_legend_args
        aesthetic <- if (length(aesthetics) >= j) aesthetics[[j]]
        source <- if (!is.null(aesthetic)) self$guides[[aesthetic]]
        later_alias <- is.character(source) &&
          !identical(source, updates$layout_aliases[[aesthetic]])
        if (!later_alias && !any(vapply(explicit, identical, logical(1), y = guide))) {
          params[names(updates$layout)] <- updates$layout
        }
        if (!is.null(updates$scale)) {
          source <- guide
          glyph_scale <- updates$scale
          while (!is.null(source$.fmt_legend_source)) {
            glyph_scale <- glyph_scale * source$.fmt_legend_scale
            source <- source$.fmt_legend_source
          }
          return(do.call(ggplot2::ggproto, list(NULL, guide, params = params,
            .fmt_legend_source = source, .fmt_legend_scale = glyph_scale,
            process_layers = self$.fmt_legend_process_keys[[1L]]), envir = baseenv()))
        }
        do.call(ggplot2::ggproto, list(NULL, guide, params = params), envir = baseenv())
      })
      do.call(ggplot2::ggproto, list(NULL, resolved, guides = guides,
        params = lapply(guides, function(g) g$params)), envir = baseenv())
    }
    # Stored methods retain guide settings only, rather than the formatter's plots.
    environment(setup_guides) <- baseenv()
    for (i in seq_len(n)) {
      guides <- plots[[i]]$guides
      parent <- guides$.fmt_legend_parent %||% guides
      updates <- utils::modifyList(guides$.fmt_legend_args %||% list(),
                                   list(layout = guide_args))
      if (scaling) updates$scale <- (updates$scale %||% 1) * factor
      if (length(guide_args)) updates$layout_aliases <- Filter(is.character, guides$guides)
      if (identical(updates, guides$.fmt_legend_args)) next
      updated <- do.call(ggplot2::ggproto, list(NULL, parent,
        .fmt_legend_parent = parent, .fmt_legend_args = updates,
        .fmt_legend_process_keys = list(process_keys), setup = setup_guides),
        envir = baseenv())
      current <- guides
      while (!is.null(current) && !identical(current, parent)) {
        rlang::env_coalesce(updated, current)
        current <- if (is.function(current$super)) current$super()
      }
      plots[[i]]$guides <- updated
    }
  }

  # ---- Collect legends mode for patchwork ----
  output <- .from_plot_list(plots, info$is_patchwork, info$is_single,
                            pw_orig = info$pw_orig, recurse = TRUE)
  if (collect && info$is_patchwork && !identical(output$patches$layout$guides, "collect")) {
    output <- output + patchwork::plot_layout(guides = "collect")
  }
  collection_skipped <- FALSE
  is_inside <- function(position) {
    is_position(position, "inside") || (is.numeric(position) && length(position) == 2L)
  }
  unscaled_mapping <- function(expr, env) {
    if (is.null(expr)) return(TRUE)
    stage_name <- if (is.call(expr)) rlang::call_name(expr) else NULL
    if (any(stage_name %in% c("after_scale", "from_theme"))) return(TRUE)
    if (identical(stage_name, "stage")) {
      stages <- as.list(match.call(ggplot2::stage, expr))[-1L]
      return(unscaled_mapping(stages$start, env) && unscaled_mapping(stages$after_stat, env))
    }
    if (any(stage_name %in% c("after_stat", "stat")) && length(expr) == 2L) {
      return(unscaled_mapping(expr[[2L]], env))
    }
    if (rlang::is_call(expr, "I", ns = "base")) return(TRUE)
    if (!rlang::is_call(expr, "I", ns = "")) return(FALSE)
    while (!identical(env, emptyenv())) {
      if (exists("I", envir = env, inherits = FALSE)) {
        if (bindingIsActive("I", env) || rlang::env_binding_are_lazy(env, "I")[[1L]]) return(FALSE)
        binding <- get("I", envir = env, inherits = FALSE)
        if (is.function(binding)) return(identical(binding, base::I))
      }
      env <- parent.env(env)
    }
    FALSE
  }
  has_inside_legend <- function(p, annotation_inside = FALSE) {
    if (.is_layout_inset(p)) return(FALSE)
    if (inherits(p, "patchwork")) {
      annotation_position <- (base_theme + p$patches$annotation$theme)$legend.position
      if (is_position(annotation_position, "none")) return(FALSE)
      annotation_inside <- annotation_inside || is_inside(annotation_position)
      for (child in .patchwork_children(p)) {
        if (inherits(child, "patchwork") &&
            identical(child$patches$layout$guides, "keep")) next
        if (has_inside_legend(child, annotation_inside)) return(TRUE)
      }
      return(FALSE)
    }
    if (inherits(p, c("spacer", "guide_area", "wrapped_patch"))) return(FALSE)
    plot_position <- (base_theme + p$theme)$legend.position
    if (is_position(plot_position, "none")) return(FALSE)
    if (!annotation_inside && !is_inside(plot_position)) {
      explicit <- c(p$guides$guides, lapply(p$scales$scales, function(sc) sc$guide))
      if (!any(vapply(explicit, function(guide) {
        inherits(guide, "Guide") && is_inside(guide$params$position)
      }, logical(1L)))) return(FALSE)
    }
    fixed <- unique(unlist(lapply(p$scales$scales, function(sc) {
      if (!is.null(sc$limits)) sc$aesthetics else character()
    })))
    mapped <- lapply(p$layers, function(layer) {
      if (identical(layer$show.legend, FALSE)) return(NULL)
      layer_mapping <- .legend_layer_mapping(layer, p$mapping)
      mapping <- layer_mapping[is_legend_aes(names(layer_mapping))]
      asis <- vapply(mapping, function(value) {
        unscaled_mapping(rlang::get_expr(value), rlang::get_env(value, default = baseenv()))
      }, logical(1))
      aesthetics <- names(mapping)[!asis | names(mapping) %in% fixed]
      forced <- if (isTRUE(layer$show.legend)) names(layer$geom$default_aes) else
        names(layer$show.legend)[which(layer$show.legend %in% TRUE)]
      aesthetics <- union(aesthetics, intersect(forced, fixed))
      hidden <- names(layer$show.legend)[!is.na(layer$show.legend) & !layer$show.legend]
      aesthetics <- setdiff(aesthetics, hidden)
      geom_aes <- c(layer$geom$required_aes, names(layer$geom$default_aes))
      if (isTRUE(layer$geom$rename_size) && !"linewidth" %in% aesthetics) {
        geom_aes <- c(geom_aes, "size")
      }
      drawn <- if (isTRUE(layer$show.legend)) aesthetics else
        intersect(aesthetics, c(geom_aes, forced))
      layer_data <- if (inherits(layer$data, "waiver")) p$data else layer$data
      empty_points <- is.data.frame(layer_data) && nrow(layer_data) == 0L &&
        identical(class(layer$geom), class(ggplot2::GeomPoint)) &&
        identical(environment(layer$geom$setup_data)[["f"]],
                  environment(ggplot2::GeomPoint$setup_data)[["f"]]) &&
        identical(class(layer$stat), class(ggplot2::StatIdentity)) &&
        identical(environment(layer$stat$setup_data)[["f"]],
                  environment(ggplot2::StatIdentity$setup_data)[["f"]]) &&
        identical(environment(layer$stat$compute_layer)[["f"]],
                  environment(ggplot2::StatIdentity$compute_layer)[["f"]]) &&
        .plot_source_columns_only(layer_mapping, names(layer_data))
      list(mapped = aesthetics, drawn = drawn, empty = empty_points)
    })
    candidates <- unique(unlist(lapply(mapped, "[[", "mapped")))
    drawn <- unique(unlist(lapply(mapped, "[[", "drawn")))
    nonempty <- unique(unlist(lapply(mapped, function(layer) if (isFALSE(layer$empty)) layer$mapped)))
    for (aes in candidates[is_legend_aes(candidates)]) {
      scales <- p$scales$scales
      active_scale <- NULL
      for (j in rev(seq_along(scales))) {
        scale <- scales[[j]]
        if (aes %in% scale$aesthetics) {
          active_scale <- scale
          break
        }
      }
      guide <- p$guides$guides[[aes]]
      if (is.null(guide) || inherits(guide, "waiver")) guide <- active_scale$guide
      if (identical(guide, "none") || identical(guide, FALSE) || inherits(guide, "GuideNone")) next
      standard <- is.null(guide) || inherits(guide, "waiver") || identical(guide, "legend") ||
        identical(class(guide), class(ggplot2::GuideLegend))
      if (is.null(active_scale) && (standard || identical(guide, "colourbar")) &&
          !aes %in% nonempty) next
      if (standard && !aes %in% drawn) next
      if (standard && inherits(active_scale, "ScaleDiscrete")) {
        breaks <- active_scale$breaks
        if (is.atomic(breaks) && !inherits(breaks, "waiver") && !length(breaks)) next
        limits <- active_scale$limits
        if (is.vector(breaks, mode = "character") && is.vector(limits, mode = "character") &&
            !any(breaks %in% limits) &&
            identical(environment(active_scale$get_limits)[["f"]],
                      environment(ggplot2::ScaleDiscrete$get_limits)[["f"]]) &&
            identical(environment(active_scale$get_breaks)[["f"]],
                      environment(ggplot2::ScaleDiscrete$get_breaks)[["f"]])) next
      }
      native_colourbar <- identical(guide, "colourbar") || identical(guide, "colorbar") ||
        (identical(class(guide), class(ggplot2::GuideColourbar)) &&
         identical(environment(guide$extract_key)[["f"]],
                   environment(ggplot2::GuideColourbar$extract_key)[["f"]]))
      if ((standard || native_colourbar) && !is.null(guide) && !inherits(guide, "waiver") &&
          inherits(active_scale, "ScaleContinuous") && identical(active_scale$trans$name, "identity") &&
          identical(active_scale$trans$transform, scales::transform_identity()$transform) &&
          identical(environment(active_scale$get_transformation)[["f"]],
                    environment(ggplot2::ScaleContinuous$get_transformation)[["f"]])) {
        breaks <- active_scale$breaks
        limits <- active_scale$limits
        if (is.vector(breaks, mode = "numeric") && is.vector(limits, mode = "numeric") &&
            length(limits) == 2L && all(is.finite(limits)) && limits[[1L]] < limits[[2L]] &&
            !scales::zero_range(limits) && all(is.finite(breaks)) &&
            all(breaks < limits[[1L]] | breaks > limits[[2L]]) &&
            identical(environment(active_scale$get_limits)[["f"]],
                      environment(ggplot2::ScaleContinuous$get_limits)[["f"]]) &&
            identical(environment(active_scale$get_breaks)[["f"]],
                      environment(ggplot2::ScaleContinuous$get_breaks)[["f"]])) next
      }
      position <- if (inherits(guide, "Guide")) guide$params$position else NULL
      position <- position %||% plot_position
      if (annotation_inside || is_inside(position)) return(TRUE)
    }
    FALSE
  }
  sync_collection_theme <- function(p) {
    if (.is_layout_inset(p)) return(p)
    if (inherits(p, "patchwork")) {
      free_settings <- attr(p, "patchwork_free_settings")
      children <- .patchwork_children(p)
      for (i in seq_along(children)) {
        child <- children[[i]]
        if (inherits(child, "patchwork")) p[[i]] <- sync_collection_theme(child)
      }
      if (identical(p$patches$layout$guides, "collect")) {
        if (length(leg_theme)) p <- p + patchwork::plot_annotation(theme = leg_theme)
        th <- base_theme + p$patches$annotation$theme
        args <- list()
        if (scaling) {
          for (nm in c("legend.spacing", "legend.spacing.x", "legend.spacing.y",
                       "legend.box.spacing", "legend.box.margin")) {
            if (!is.null(th[[nm]])) args[[nm]] <- get_unit(th, nm) * factor
          }
        }
        # Older ggplot2 guide boxes have no default justification for "none".
        if (is_position(th$legend.position, "none") && is.null(th$legend.box.just)) {
          args$legend.box.just <- c("left", "top")
        }
        if (length(args)) p <- p + patchwork::plot_annotation(theme = do.call(ggplot2::theme, args))
        if (has_inside_legend(p)) {
          p <- p + patchwork::plot_layout(guides = "keep")
          collection_skipped <<- TRUE
        }
      }
      if (!is.null(free_settings)) {
        attr(p, "patchwork_free_settings") <- free_settings
        class(p) <- unique(c("free_plot", class(p)))
      }
    } else if (is.list(p) && !inherits(p, "gg")) {
      p <- lapply(p, sync_collection_theme)
    }
    p
  }
  output <- sync_collection_theme(output)
  if (collection_skipped) {
    cli::cli_warn("Guide collection is skipped for layouts containing inside legends; guides use 'keep' to remain visible in each subplot.")
  }
  output
}

# ---- fmt_ref ----

#' Add reference lines to plots
#'
#' Add vertical and/or horizontal reference lines to one or more plots. Styles
#' are recycled separately for each direction. Multiple lines share a layer
#' unless geom arguments or facet-variable conflicts require per-line layers.
#'
#' @param plot A ggplot, patchwork, or list of ggplot objects.
#' @param x Vector of x-intercept values compatible with the plot's x scale,
#'   including numeric values, dates or discrete category labels. \code{NULL}
#'   or an empty vector adds no vertical lines.
#' @param y Vector of y-intercept values compatible with the plot's y scale.
#'   \code{NULL} or an empty vector adds no horizontal lines.
#' @param linetype Line type. Default `"dashed"`.
#' @param linewidth Line width. Default `0.5`.
#' @param color Line color(s). Recycled to match the number of intercepts.
#'   Factors use their labels; numeric values retain their palette indices.
#'   Default `"gray50"`.
#' @param alpha Line transparency. Default `0.8`.
#' @param ... Additional arguments passed to
#'   \code{\link[ggplot2:geom_vline]{geom_vline()}} or
#'   \code{\link[ggplot2:geom_hline]{geom_hline()}}. Supply positions with
#'   \code{x} and \code{y}; \code{xintercept} and \code{yintercept} are rejected.
#'   Use \code{color} for line colors; \code{colour} is rejected to prevent
#'   conflicting color settings. Scalar \code{na.rm} and \code{lineend} values
#'   retain batching; other geom arguments use native per-line layers.
#'
#' @details When positions are supplied, \code{linetype}, \code{linewidth},
#'   \code{color} and \code{alpha} must be non-empty vectors. Missing style
#'   values retain their native ggplot2 meaning.
#'
#' @return Same type as input.
#'
#' @examples
#' library(ggplot2)
#' p <- ggplot(iris, aes(Sepal.Length, Sepal.Width)) + geom_point()
#' fmt_ref(p, x = 5.5, y = 3.0)
#' fmt_ref(p, x = c(5, 6), color = c("red", "blue"))
#'
#' @export
#' @family plot formatting
fmt_ref <- function(plot,
                    x = NULL,
                    y = NULL,
                    linetype = "dashed",
                    linewidth = 0.5,
                    color = "gray50",
                    alpha = 0.8,
                    ...) {
  dots <- rlang::list2(...)
  intercept_args <- intersect(c("xintercept", "yintercept"), names(dots))
  if (length(intercept_args)) {
    cli::cli_abort("Use {.arg x} and {.arg y} instead of {.arg {intercept_args}}.")
  }
  if ("colour" %in% names(dots)) {
    cli::cli_abort("Use {.arg color} instead of {.arg colour}.")
  }
  for (axis in c("x", "y")) {
    value <- if (axis == "x") x else y
    if (is.null(value)) next
    if (!is.null(dim(value)) || is.expression(value) ||
        !(is.atomic(value) || inherits(value, "POSIXlt")))
      cli::cli_abort("{.arg {axis}} must contain one-dimensional reference positions.")
    .register_integer64(value)
  }
  if (!length(x) && !length(y)) {
    .to_plot_list(plot)
    return(plot)
  }
  batch_dots <- !length(dots) ||
    (length(names(dots)) == length(dots) && !anyDuplicated(names(dots)) &&
      all(names(dots) %in% c("na.rm", "lineend")) &&
      all(lengths(dots) == 1L) && all(vapply(dots, is.atomic, logical(1))))
  if (length(x) || length(y)) {
    styles <- list(linetype = linetype, linewidth = linewidth, color = color, alpha = alpha)
    for (name in names(styles)) {
      value <- styles[[name]]
      if (!is.atomic(value) || !length(value) || !is.null(dim(value))) {
        cli::cli_abort("{.arg {name}} must be a non-empty vector.")
      }
    }
    if (is.factor(color)) color <- as.character(color)
    colors_to_check <- if (is.character(color) && length(color) > 1024L &&
                             .pal_use_unique(color)) {
      first <- color[[1L]]
      if (!is.object(color) && !is.na(first) && Encoding(first) != "bytes" &&
          identical(first, color[[length(color)]]) &&
          isTRUE(all(color == first))) first else unique(color)
    } else if (is.integer(color) && !is.object(color) && length(color) > 1024L &&
               .pal_use_unique(color)) unique(color) else color
    checked_hex <- is.character(colors_to_check) && !is.object(colors_to_check) &&
      length(colors_to_check) > 1024L &&
      all(grepl("^#[0-9A-Fa-f]", colors_to_check[c(1L, length(colors_to_check))], useBytes = TRUE)) &&
      .pal_are_colors(colors_to_check)
    if (!checked_hex && !tryCatch({ grDevices::col2rgb(colors_to_check, alpha = TRUE); TRUE },
                  error = function(e) FALSE, warning = function(w) FALSE))
      cli::cli_abort("{.arg color} must contain valid R colours.")
  }
  info <- .to_plot_list(plot, recurse = TRUE)
  plots <- info$plots

  line_styles <- function(values) {
    n <- length(values)
    if (!n) return(NULL)
    recycle <- function(x) if (length(x) == n && is.null(attributes(x))) x else rep_len(x, n)
    list(colour = recycle(color), linetype = recycle(linetype),
         linewidth = recycle(linewidth), alpha = recycle(alpha))
  }
  x_styles <- line_styles(x)
  y_styles <- if (length(y) == length(x)) x_styles else line_styles(y)

  reference_args <- list()
  shared_positions <- batch_dots && length(x) && identical(x, y, num.eq = FALSE)
  .ref_layers <- function(values, axis, styles, native = FALSE) {
    if (!length(values)) return(list())
    geom <- if (axis == "x") ggplot2::geom_vline else ggplot2::geom_hline
    if (!batch_dots || native) {
      intercept <- paste0(axis, "intercept")
      return(lapply(seq_along(values), function(j) {
        args <- c(stats::setNames(list(values[j]), intercept),
                  lapply(styles, function(style) style[j]), dots)
        do.call(geom, args, envir = baseenv())
      }))
    }
    cacheable <- !is.object(values) || identical(class(values), "Date") ||
      identical(class(values), c("POSIXct", "POSIXt")) || identical(class(values), "difftime")
    if (cacheable && !is.null(reference_args[[axis]])) {
      return(list(do.call(geom, reference_args[[axis]], envir = baseenv())))
    }
    other_axis <- if (axis == "x") "y" else "x"
    data <- if (shared_positions && cacheable) reference_args[[other_axis]]$data
    if (is.null(data)) {
      if (is.null(attributes(values))) {
        fields <- c(list(.fmt_ref_intercept = values, .fmt_ref_group = seq_along(values)),
                    stats::setNames(styles, paste0(".fmt_ref_", names(styles))))
        data <- vctrs::new_data_frame(fields, n = length(values))
      } else {
        data <- data.frame(.fmt_ref_intercept = values, .fmt_ref_group = seq_along(values))
        for (name in names(styles)) data[[paste0(".fmt_ref_", name)]] <- styles[[name]]
      }
    }
    mapping <- ggplot2::aes(
      colour = I(.data[[".fmt_ref_colour"]]),
      linetype = I(.data[[".fmt_ref_linetype"]]),
      linewidth = I(.data[[".fmt_ref_linewidth"]]),
      alpha = I(.data[[".fmt_ref_alpha"]]), group = .data[[".fmt_ref_group"]]
    )
    mapping[[paste0(axis, "intercept")]] <- rlang::new_quosure(
      quote(.data[[".fmt_ref_intercept"]]), env = rlang::base_env()
    )
    for (aesthetic in names(mapping)) {
      mapping[[aesthetic]] <- rlang::quo_set_env(mapping[[aesthetic]], rlang::base_env())
    }
    args <- c(list(data = data, mapping = mapping, show.legend = FALSE), dots)
    if (cacheable) reference_args[[axis]] <<- args
    list(do.call(geom, args, envir = baseenv()))
  }

  dynamic_facet <- function(expr) {
    if (rlang::is_missing(expr) || !is.call(expr)) return(FALSE)
    lookup <- rlang::call_name(expr)
    if (isTRUE(lookup %in% c("exists", "get", "get0", "mget")) &&
        (length(expr) < 2L || !is.character(expr[[2L]]))) return(TRUE)
    if (identical(lookup, "[[") && length(expr) == 3L &&
        identical(expr[[2L]], quote(.data)) && !is.character(expr[[3L]])) return(TRUE)
    for (arg in as.list(expr)[-1L]) {
      if (dynamic_facet(arg)) return(TRUE)
    }
    FALSE
  }
  previous_facets <- NULL
  previous_native <- FALSE
  for (i in seq_along(plots)) {
    native <- !batch_dots
    if (!native) {
      facets <- c(plots[[i]]$facet$params$facets, plots[[i]]$facet$params$rows,
                  plots[[i]]$facet$params$cols)
      if (identical(facets, previous_facets)) {
        native <- previous_native
      } else if (length(facets)) {
        # Native layers cannot supply our helper columns as spurious facet values.
        native <- any(grepl(".fmt_ref_", names(facets), fixed = TRUE))
        if (!native) {
          for (facet in facets) {
            expr <- rlang::get_expr(facet)
            native <- dynamic_facet(expr)
            if (!native) {
              label <- if (is.symbol(expr) && !rlang::is_missing(expr)) as.character(expr) else deparse(expr)
              native <- any(grepl(".fmt_ref_", label, fixed = TRUE))
            }
            if (native) break
          }
        }
      }
      previous_facets <- facets
      previous_native <- native
    }
    plot_layers <- if (native) {
      c(.ref_layers(x, "x", x_styles, native = TRUE), .ref_layers(y, "y", y_styles, native = TRUE))
    } else c(.ref_layers(x, "x", x_styles), .ref_layers(y, "y", y_styles))
    plots[[i]] <- plots[[i]] + plot_layers
  }

  .from_plot_list(plots, info$is_patchwork, info$is_single, pw_orig = info$pw_orig,
                  recurse = TRUE)
}

# ---- fmt_plot ----

#' Master plot formatting function
#'
#' Convenience wrapper that chains [fmt_axis()], [fmt_tag()], [fmt_legend()],
#' and [fmt_ref()] in sequence. Each sub-formatter is applied only when its
#' corresponding `*_list` argument is non-NULL.
#'
#' @param plot A ggplot, patchwork, or list of ggplot objects.
#' @param fmt_axis_list Named list of arguments for [fmt_axis()]. Set to `NULL`
#'   (default) to skip.
#' @param fmt_tag_list Named list of arguments for [fmt_tag()]. Set to `NULL`
#'   to skip.
#' @param fmt_legend_list Named list of arguments for [fmt_legend()]. Set to
#'   `NULL` to skip.
#' @param fmt_ref_list Named list of arguments for [fmt_ref()]. Set to `NULL`
#'   to skip.
#' @param plot.margin Numeric vector of length 1 or 4, or a [ggplot2::margin()]
#'   object. Applied to every plot via `&`, including each plot of a list.
#' @param tag_levels Character string for patchwork tag levels (e.g. `"A"`,
#'   `"a"`, `"1"`). Only used when input is a patchwork object. Ignored with a
#'   warning when `fmt_tag_list` supplies explicit labels.
#'   Automatic tag levels already present in `plot` are preserved, with a
#'   conflict warning from [fmt_tag()].
#' @param axis_titles Passed to [patchwork::plot_layout()] `axis_titles`
#'   argument. Only used when input is a patchwork object.
#'
#' @return Same type as input.
#'
#' @examples
#' library(ggplot2)
#' library(patchwork)
#' d <- data.frame(x = 1:6, y = c(2, 4, 3, 5, 6, 4),
#'                 group = rep(c("a", "b"), each = 3))
#' p1 <- ggplot(d, aes(x, y, colour = group)) + geom_point()
#' p2 <- ggplot(d, aes(y, x, colour = group)) + geom_point()
#'
#' # Single plot with reference line and legend
#' single <- fmt_plot(p1, fmt_ref_list = list(x = 3),
#'                    fmt_legend_list = list(legend.position = "bottom"))
#' single
#'
#' # Multi-plot with tags and merged legend
#' combined <- fmt_plot(p1 | p2, fmt_tag_list = list(),
#'                      fmt_legend_list = list(collect = TRUE))
#' combined
#'
#' @md
#' @export
#' @family plot formatting
fmt_plot <- function(plot,
                     fmt_axis_list = NULL,
                     fmt_tag_list = NULL,
                     fmt_legend_list = NULL,
                     fmt_ref_list = NULL,
                     plot.margin = NULL,
                     tag_levels = NULL,
                     axis_titles = NULL) {
  for (arg in c("fmt_axis_list", "fmt_tag_list", "fmt_legend_list", "fmt_ref_list")) {
    value <- get(arg)
    if (is.null(value)) next
    nms <- names(value)
    if (!is.list(value) || !is.null(dim(value)) ||
        (length(value) && (is.null(nms) || anyNA(nms) || any(!nzchar(nms)) ||
                           anyDuplicated(nms) || "plot" %in% nms)))
      cli::cli_abort("{.arg {arg}} must be a list with unique argument names other than {.arg plot}.")
  }
  if (!is.null(plot.margin) && !inherits(plot.margin, "margin") &&
      (!is.numeric(plot.margin) || is.object(plot.margin) || !is.null(dim(plot.margin)) ||
       !length(plot.margin) %in% c(1L, 4L) || any(!is.finite(plot.margin))))
    cli::cli_abort("{.arg plot.margin} must be a margin object or one or four finite numeric values.")

  if (!is.null(fmt_tag_list) && !is.null(tag_levels)) {
    cli::cli_warn("{.arg tag_levels} is ignored when {.arg fmt_tag_list} supplies explicit tags.")
    tag_levels <- NULL
  }

  # Apply axis formatting

  if (!is.null(fmt_axis_list)) {
    plot <- rlang::exec(fmt_axis, plot = plot, !!!fmt_axis_list)
  }

  # Apply tag labels

  if (!is.null(fmt_tag_list)) {
    plot <- rlang::exec(fmt_tag, plot = plot, !!!fmt_tag_list)
  }

  # Apply legend formatting

  if (!is.null(fmt_legend_list)) {
    plot <- rlang::exec(fmt_legend, plot = plot, !!!fmt_legend_list)
  }

  # Apply reference lines

  if (!is.null(fmt_ref_list)) {
    plot <- rlang::exec(fmt_ref, plot = plot, !!!fmt_ref_list)
  }

  # Apply plot margin

  if (!is.null(plot.margin)) {
    if (inherits(plot.margin, "margin")) {
      margin_obj <- plot.margin
    } else if (is.numeric(plot.margin)) {
      if (length(plot.margin) == 1L) {
        margin_obj <- ggplot2::margin(
          plot.margin, plot.margin, plot.margin, plot.margin
        )
      } else if (length(plot.margin) == 4L) {
        margin_obj <- ggplot2::margin(
          plot.margin[1], plot.margin[2], plot.margin[3], plot.margin[4]
        )
      } else {
        cli::cli_abort(
          "{.arg plot.margin} must be length 1 or 4, not {length(plot.margin)}."
        )
      }
    } else {
      cli::cli_abort("{.arg plot.margin} must be numeric or a margin object.")
    }
    plot <- .broadcast_plot(plot, ggplot2::theme(plot.margin = margin_obj))
  }

  # Apply patchwork tag_levels

  if (!is.null(tag_levels) && inherits(plot, "patchwork")) {
    plot <- plot + patchwork::plot_annotation(tag_levels = tag_levels)
  }

  # Apply patchwork axis_titles

  if (!is.null(axis_titles) && inherits(plot, "patchwork")) {
    plot <- plot + patchwork::plot_layout(axis_titles = axis_titles)
  }

  plot
}

# ---- fmt_plot_base ----

#' Broadcast theme / labs / scales onto every panel
#'
#' Apply a theme, axis labels and axis-scale settings to **every** panel of
#' a patchwork in one call: the theme and labels with patchwork's \code{&}
#' operator, the scale settings with [fmt_scale()]. This is the
#' packaged form of the legacy FeatureAnalysis helper \code{.fmt_plot.base()}:
#' a list-driven wrapper that is handy when assembling multi-panel figures.
#'
#' Each argument is applied only when non-\code{NULL}, so a bare
#' \code{fmt_plot_base(p)} returns \code{p} unchanged.
#'
#' @param plot A ggplot, patchwork, or list of these. Each plot of a list is
#'   formatted on its own.
#' @param ggtheme Theme to broadcast. Polymorphic (resolved internally): a
#'   \code{ggplot2::theme} object, a theme **function** (e.g. \code{theme_my}),
#'   or a function-name **string** (e.g. \code{"theme_km"}). \code{NULL}
#'   (default) leaves the theme untouched.
#' @param labs_list Named list passed to \code{ggplot2::labs()}, e.g.
#'   \code{list(x = "ETE", y = "SHAP value")}. \code{NULL} = no change.
#' @param scale_y_list Named list of y-axis scale arguments, applied to every
#'   panel with [fmt_scale()]: each panel keeps its scale type (continuous,
#'   discrete, date, ...), and an existing scale keeps the settings the list
#'   does not name, such as a log transformation. E.g.
#'   \code{list(limits = c(0, 1), breaks = seq(0, 1, 0.2))}. \code{NULL} = no change.
#' @param scale_x_list Like \code{scale_y_list}, for the x axis.
#'
#' @return Same type as input, with the requested settings added to every
#'   plot.
#'
#' @examples
#' library(ggplot2); library(patchwork)
#' p <- (ggplot(mtcars, aes(wt, mpg)) + geom_point()) +
#'      (ggplot(mtcars, aes(hp, mpg)) + geom_point())
#'
#' # theme object / labs / y-scale broadcast to both panels
#' fmt_plot_base(p,
#'               ggtheme      = theme_my(base_size = 12),
#'               labs_list    = list(y = "Miles per gallon"),
#'               scale_y_list = list(limits = c(10, 35)))
#'
#' # ggtheme also accepts a function or a string
#' \dontrun{
#' fmt_plot_base(p, ggtheme = theme_km)     # function
#' fmt_plot_base(p, ggtheme = "theme_km")   # string
#' }
#'
#' @md
#' @export
#' @family plot formatting
#' @seealso [fmt_plot()]
fmt_plot_base <- function(plot, ggtheme = NULL, labs_list = NULL,
                          scale_y_list = NULL, scale_x_list = NULL) {
  for (arg in c("labs_list", "scale_y_list", "scale_x_list")) {
    value <- get(arg)
    if (is.null(value)) next
    nms <- names(value)
    if (!is.list(value) || !is.null(dim(value)) ||
        (length(value) && (is.null(nms) || anyNA(nms) || any(!nzchar(nms)) || anyDuplicated(nms))))
      cli::cli_abort("{.arg {arg}} must be a list with unique, non-empty argument names.")
  }
  if (!is.null(ggtheme))      plot <- .broadcast_plot(plot, .resolve_theme(ggtheme))
  if (length(labs_list))     plot <- .broadcast_plot(plot, do.call(ggplot2::labs, labs_list, quote = TRUE))
  if (!is.null(scale_y_list) || !is.null(scale_x_list))
    plot <- fmt_scale(plot, x = scale_x_list, y = scale_y_list)
  plot
}

# fmt_plot2.R
# Additional plot formatting functions: strip, comparison, background,
# histogram, scale, expand, boxplot overlay.

# ---- fmt_strip ----

# Strip and facet children for fmt_strip() and fmt_strip2(). ggproto() keeps
# the environment it is called from to re-read the parent by name, and closures
# keep theirs; building them here keeps returned plots from retaining the
# formatter's frame and every input plot. Never reassign `parent`.
.fmt_strip_child <- function(parent, ...) {
  # Force the members with base R first: ggproto() reads them through
  # rlang::list2(), which leaves each promise holding the caller's frame.
  list(...)
  ggplot2::ggproto(NULL, parent, ...)
}

# Older ggh4x reads title-grob dimension fields when measuring strip text.
.fmt_strip_rich_dimensions <- function(strip) {
  if (is.null(strip) || isTRUE(strip$.fmt_strip_rich_dimensions) ||
      getNamespaceVersion("ggh4x") >= "0.3.0") return(strip)
  draw <- environment(strip$draw_labels)$f
  if (!is.function(draw)) return(strip)
  env <- new.env(parent = environment(draw))
  env$element_grob <- function(...) {
    grob <- ggplot2::element_grob(...)
    if (inherits(grob, "richtext_grob")) {
      if (is.null(grob$widths)) grob$widths <- grid::grobWidth(grob)
      if (is.null(grob$heights)) grob$heights <- grid::grobHeight(grob)
    }
    grob
  }
  environment(env$element_grob) <- baseenv()
  environment(draw) <- env
  .fmt_strip_child(strip, draw_labels = draw, .fmt_strip_rich_dimensions = TRUE)
}

# Padding between a strip label and the edges of its band.
.strip_pad <- 2

# Strip labels are centred on their text box, not on the inked glyphs, so a
# label with a descender ("Dependence plot") rides low in its band while one
# without ("Classical") rides high. Measured at 600 dpi on 16 pt bold labels,
# the same in both strip directions: 1.44 pt low with a descender, 0.18 pt high
# without. The device metrics available while a plot is built are rounded to
# whole points, too coarse for that correction, so the descending glyphs are
# recognised from the label and the shift is a fraction of the font size.
.strip_optical_shift <- function(label, size = 11) {
  if (!is.character(label) || !length(label)) return(0)
  size * if (any(grepl("[gjpqy,;@_()]", label))) 0.090 else -0.011
}

# Padding of a strip label, shifted by `shift` towards the top of its glyphs:
# up for an x strip, and right for the rotated label of a y strip. The two
# paddings always add up to `2 * pad`, so the band keeps its thickness.
.strip_text_margin <- function(shift = 0, axis = "x", pad = .strip_pad) {
  if (identical(axis, "y"))
    ggplot2::margin(t = 0, r = pad - shift, b = 0, l = pad + shift, unit = "pt")
  else
    ggplot2::margin(t = pad - shift, r = 0, b = pad + shift, l = 0, unit = "pt")
}

# Font size a plot gives its strip labels, since the shift is measured in points.
.strip_text_size <- function(plot, side = "strip.text.x.top", element) {
  size <- tryCatch({
    if (missing(element)) element <- ggplot2::calc_element(side, ggplot2::theme_get() + plot$theme)
    element$size
  }, error = function(e) NULL)
  if (!inherits(size, "rel") && is.numeric(size) && length(size) == 1L &&
      is.finite(size)) size else 11
}

# ggh4x themed / nested strip with its text and fills cleared.
.fmt_strip_blank_given <- function(parent) {
  given <- parent$given_elements
  given[c("text_x", "text_y", "background_x", "background_y")] <- list(NULL)
  ggplot2::ggproto(
    NULL, parent,
    given_elements = given,
    # strip_nested() warns on the NULL sizes of blank multi-layer strips
    assemble_strip = function(self, ...) {
      suppressWarnings(
        ggplot2::ggproto_parent(parent, self)$assemble_strip(...)
      )
    }
  )
}

# Labeller giving the levels of `variable` the `replacement` labels; other facet
# variables keep the `original` labeller.
.fmt_strip_labeller <- function(original, variable, replacement) {
  # Unevaluated arguments would keep the caller's frame through their promises.
  force(original)
  force(variable)
  force(replacement)
  labeller <- function(values) {
    variables <- names(values)
    position <- if (identical(variable, variables)) 1L else match(variable, variables)
    if (is.na(position)) return(original(values))
    out <- NULL
    kept <- NULL
    if (is.null(names(replacement)) && length(replacement) == 1L) {
      mapped <- rep_len(replacement, length(values[[variable]]))
    } else if (is.null(names(replacement))) {
      # Use facet order, which may differ from first appearance in the data.
      labels <- values[[variable]]
      levels <- if (!is.object(labels) && isFALSE(is.unsorted(labels, strictly = TRUE))) labels else unique(labels)
      if (length(replacement) != length(levels)) {
        cli::cli_warn(c(
          "{.fn fmt_strip} got {length(replacement)} labels for {length(levels)} \\
           level{?s} of {.field {variable}}; recycling them.",
          i = "Give one label, one per level, or name the labels by level."
        ))
      }
      mapped <- rep_len(replacement, length(levels))
      if (length(levels) != length(values[[variable]])) mapped <- mapped[match(values[[variable]], levels)]
    } else {
      keys <- as.character(values[[variable]])
      n <- length(keys)
      repeated <- n >= 1024L && identical(keys[[1L]], keys[[n]]) &&
        isTRUE(all(keys == keys[[1L]]))
      sizes <- NULL
      if (repeated) {
        keys <- keys[1L]
      } else if (n >= 1024L && "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
        probe <- seq.int(1L, n - 1L, length.out = 32L)
        if (sum(keys[probe] == keys[probe + 1L], na.rm = TRUE) >= 24L) {
          runs <- getExportedValue("vctrs", "vec_run_sizes")(keys)
          if (length(runs) < n / 4L) {
            heads <- keys[cumsum(runs) - runs + 1L]
            if (!any(Encoding(heads) == "bytes")) {
              keys <- heads
              sizes <- runs
            }
          }
        }
      }
      mapped <- if (identical(keys, names(replacement)) && !anyDuplicated(keys)) {
        unname(replacement)
      } else {
        unmatched <- setdiff(names(replacement), keys)
        if (length(unmatched)) {
          cli::cli_warn("{.arg label} names {.val {unmatched}} match no level of {.field {variable}}.")
        }
        unname(replacement[keys])
      }
      if (repeated) mapped <- rep.int(mapped, n)
      if (length(sizes)) mapped <- rep.int(mapped, sizes)
      if (anyNA(mapped)) {
        kept <- is.na(mapped)
        if (length(values) > 1L) out <- original(values)
        current <- if (length(out) > 1L) {
          out[[position]]
        } else {
          single <- values[variable]
          for (nm in c("type", "facet")) attr(single, nm) <- attr(values, nm)
          original(single)[[1L]]
        }
        if (is.expression(current)) mapped <- as.expression(mapped)
        if (is.list(current)) mapped <- as.list(mapped)
        mapped[kept] <- current[kept]
      }
    }
    if (length(values) == 1L) return(stats::setNames(list(mapped), variable))
    if (is.null(out)) out <- original(values)
    if (length(out) > 1L) {
      out[[position]] <- mapped
      return(out)
    }
    # Combined labels stay on one line. Keep the facet context when
    # asking the original labeller to format the remaining variables.
    others <- values[setdiff(names(values), variable)]
    for (nm in c("type", "facet")) attr(others, nm) <- attr(values, nm)
    remaining <- original(others)[[1L]]
    original_combined <- out[[1L]]
    out[[1L]] <- if (is.expression(remaining) || is.list(remaining) ||
                        is.expression(mapped) || is.list(mapped)) {
      Map(function(text, value) {
        if (is.expression(text) && length(text) == 1L) text <- text[[1L]]
        if (is.expression(value) && length(value) == 1L) value <- value[[1L]]
        as.expression(list(substitute(paste(text, ", ", value),
                                      list(text = text, value = value))))
      }, as.list(mapped), as.list(remaining))
    } else {
      paste(mapped, remaining, sep = ", ")
    }
    if (length(kept)) out[[1L]][kept] <- original_combined[kept]
    out
  }
  class(labeller) <- c("function", "labeller")
  attr(labeller, ".fmt_strip_original_labeller") <- original
  labeller
}

# Header facet for fmt_strip2(). A native facet it replaces must have a single
# panel, which is checked when the layout is built.
.fmt_strip2_protect_facet <- function(original, replacement) {
  if (!is.null(original$.fmt_strip2_original_facet)) {
    original <- original$.fmt_strip2_original_facet
  }
  replacement$shrink <- original$shrink
  if (inherits(original, "FacetNull") || isTRUE(original$.fmt_strip_generated)) {
    return(replacement)
  }
  native_scales <- !is.null(original$new_x_scales) || !is.null(original$new_y_scales)
  guarded <- ggplot2::ggproto(NULL, replacement,
    compute_layout = function(self, data, params) {
      native_params <- original$params
      native_params$plot_env <- params$plot_env
      native_params <- original$setup_params(data, native_params)
      native_data <- original$setup_data(data, native_params)
      native_layout <- original$compute_layout(native_data, native_params)
      if (nrow(native_layout) != 1L) {
        cli::cli_abort(
          "`fmt_strip2()` cannot replace a native facet with multiple panels."
        )
      }
      layout <- ggplot2::ggproto_parent(replacement, self)$compute_layout(data, params)
      if (native_scales) attr(layout, ".fmt_strip2_native_layout") <- native_layout
      layout
    }
  )
  if (native_scales) {
    guarded$init_scales <- function(layout, x_scale = NULL, y_scale = NULL, params) {
      original$init_scales(attr(layout, ".fmt_strip2_native_layout", exact = TRUE),
                           x_scale, y_scale, original$params)
    }
    guarded$train_scales <- original$train_scales
    guarded$finish_data <- original$finish_data
  }
  guarded$.fmt_strip2_original_facet <- original
  guarded
}

#' Add facet strip labels to a plot
#'
#' Add a top strip to an unfaceted plot or update the labels and style of an
#' existing facet. Facet variables, layout, scales, statistics and plot/layer
#' data are preserved. Strip text is horizontally and vertically centered.
#' Set \code{strip = FALSE} to hide strips without building the plot.
#'
#' @param plot A ggplot, patchwork, or list of these. Nested patchworks retain
#'   their layout; spacers and guide areas are skipped.
#'   Panels made with [patchwork::wrap_elements()] are rejected; format the
#'   original ggplot before wrapping it.
#' @param label A non-empty character vector without missing values, or `NULL`.
#'   For one faceted plot, labels are recycled across the displayed levels of
#'   its first facet variable: the first wrap variable, or the first grid column
#'   variable (row variable when there are no columns). Other variables retain
#'   their labeller, including row/column labellers and single-line formatting.
#'   Named labels are matched to those levels by name; levels without a name
#'   keep their label, and names matching no level give a warning. Unnamed
#'   labels follow the panel order, with a warning unless one label or one per
#'   level is given.
#'   For multiple plots, labels are recycled across leaf plots
#'   in their existing order, and names are ignored. `NULL` keeps the labels of faceted plots, so only
#'   the strip style changes, and labels unfaceted plots `Figure1`, `Figure2`,
#'   etc. by their position among the leaf plots; `""` gives a blank label.
#' @param label_color Text colour(s). Default \code{"black"} uses bold text.
#'   `NULL` inherits the existing text colour and face. Valid R colour names,
#'   hexadecimal colours, numeric palette indices and `NA` are accepted.
#'   Colours are recycled across leaf plots; one faceted plot uses the first.
#' @param label_fill Background fill colour(s), recycled across leaf plots.
#'   One faceted plot uses the first fill. `NULL` inherits the current theme or
#'   ggh4x strip background; use `NA` or `"transparent"` for a transparent fill.
#'   The strip border keeps its colour from the theme, and is not drawn when the
#'   theme has no strip background, as in `theme_minimal()`.
#'   Accepts the same colour specifications as `label_color`.
#' @param strip Logical. \code{TRUE} (default) adds the strip labels.
#'   \code{FALSE} shows no strip at all and ignores \code{label},
#'   \code{label_color} and \code{label_fill}: strips already on the plot,
#'   from an earlier \code{fmt_strip()} / \code{\link{fmt_strip2}()} call or
#'   from its own facets, are removed. Synthetic facets created by this function
#'   are dropped; native facets keep their panels with strips hidden through the
#'   theme. Complete themes such as \code{theme_bw()} can reveal native strips;
#'   reapply this formatter to hide them again.
#'   A later `strip = TRUE` call restores the hidden strip settings and applies
#'   its new labels and colours. Layer data functions and statistics are not
#'   evaluated by this formatter.
#'
#' @return Same type as input.
#'
#' @examples
#' library(ggplot2)
#' d <- data.frame(
#'   x = rep(seq_len(5), 3), y = sin(seq_len(15) / 3),
#'   group = rep(c("A", "B", "C"), each = 5)
#' )
#' p <- ggplot(d, aes(x, y)) + geom_point()
#' fmt_strip(p, label = "Example", label_color = "white", label_fill = "steelblue")
#'
#' # Rename facet levels without changing panel membership
#' p_facet <- p + facet_wrap(vars(group))
#' fmt_strip(p_facet, label = c("First", "Second", "Third"), label_fill = NA)
#'
#' # Hide strips and restore them later
#' hidden <- fmt_strip(p_facet, strip = FALSE)
#' fmt_strip(hidden, label = c("First", "Second", "Third"))
#'
#' # Nested layouts skip spacers when assigning labels
#' library(patchwork)
#' fmt_strip((p | plot_spacer() | p) / p, label = c("A", "B", "C"))
#'
#' @md
#' @export
#' @family plot formatting
fmt_strip <- function(plot, label = NULL, label_color = "black", label_fill = NULL,
                      strip = TRUE) {
  if (!is.logical(strip) || !is.null(dim(strip)) || length(strip) != 1L || is.na(strip)) {
    cli::cli_abort("{.arg strip} must be a single TRUE or FALSE.")
  }
  info <- .to_plot_list(plot)
  map_leaves <- .map_plot_leaves
  reject_wrapped <- function(p) {
    cli::cli_abort("Strip formatting cannot modify panels created by {.fn patchwork::wrap_elements}. Format the original ggplot before wrapping it.")
  }
  plots <- list()
  for (p in info$plots) {
    invisible(map_leaves(p, function(leaf) {
      plots[[length(plots) + 1L]] <<- leaf
      leaf
    }, wrapped = reject_wrapped, read_only = TRUE))
  }
  restore <- function(plots) {
    i <- 0L
    restored <- lapply(info$plots, map_leaves, fun = function(p) {
      i <<- i + 1L
      plots[[i]]
    })
    .from_plot_list(restored, info$is_patchwork, info$is_single, pw_orig = info$pw_orig)
  }
  n <- length(plots)
  hidden_elements <- c("strip.text.x.top", "strip.text.x.bottom",
                       "strip.text.y.left", "strip.text.y.right",
                       "strip.background.x", "strip.background.y")

  if (!strip) {
    if (all(vapply(plots, function(p) inherits(p$facet, "FacetNull"), logical(1)))) return(plot)
    # Only remove synthetic facets owned by this function. Native facets keep
    # their structure without evaluating data or statistics. Blank leaf elements,
    # since a user-set `strip.text.x` ignores a blank parent. ggh4x themed / nested
    # strips carry text and fill elements that beat the theme, so those are
    # cleared on ggproto children, leaving the input plot as is.
    plots <- lapply(plots, function(p) {
      if (inherits(p$facet, "FacetNull")) return(p)
      if (!is.null(p$facet$.fmt_strip_hidden)) {
        if (all(vapply(hidden_elements, function(nm) {
          inherits(p$theme[[nm]], "element_blank")
        }, logical(1)))) return(p)
        blank <- ggplot2::element_blank()
        return(p + do.call(ggplot2::theme,
          stats::setNames(rep(list(blank), length(hidden_elements)), hidden_elements)))
      }
      if (isTRUE(p$facet$.fmt_strip_generated)) {
        facet <- ggplot2::facet_null()
        if (inherits(p$facet, "AxisTileFacet")) facet <- .axis_tile_facet(facet)
        return(p + facet)
      }

      facet <- p$facet
      old_strip <- facet$strip
      hidden <- list(
        theme = stats::setNames(lapply(hidden_elements, function(nm) p$theme[[nm]]),
                                hidden_elements),
        strip = old_strip
      )
      new_strip <- if (is.null(old_strip$given_elements)) old_strip else
        .fmt_strip_blank_given(old_strip)
      p <- p + .fmt_strip_child(facet, strip = new_strip, .fmt_strip_hidden = hidden)
      blank <- ggplot2::element_blank()
      p + ggplot2::theme(
        strip.text.x.top = blank, strip.text.x.bottom = blank,
        strip.text.y.left = blank, strip.text.y.right = blank,
        strip.background.x = blank, strip.background.y = blank
      )
    })
    return(restore(plots))
  }

  if (!is.null(label) && (!is.character(label) || !is.null(dim(label)) || length(label) == 0L || anyNA(label))) {
    cli::cli_abort("{.arg label} must be NULL or a non-empty character vector without missing values.")
  }
  if (!is.null(names(label)) &&
      (anyNA(names(label)) || any(!nzchar(names(label))) || anyDuplicated(names(label)))) {
    cli::cli_abort("{.arg label} names must be non-empty and unique.")
  }
  colours <- list(label_color = label_color, label_fill = label_fill)
  for (arg in names(colours)) {
    value <- colours[[arg]]
    if (is.null(value)) next
    if (length(value) == 0L || !is.null(dim(value)) ||
        !(is.character(value) || is.numeric(value) || (is.logical(value) && all(is.na(value)))) ||
        (is.numeric(value) && any(!is.finite(value) & !is.na(value)))) {
      cli::cli_abort("{.arg {arg}} must be NULL or a non-empty vector of valid R colours.")
    }
    rgba <- tryCatch(grDevices::col2rgb(value, alpha = TRUE), error = function(e) {
      cli::cli_abort("{.arg {arg}} must contain valid R colours.", parent = e)
    })
    if (anyNA(value)) {
      missing <- is.na(value)
      value <- if (is.numeric(value)) {
        grDevices::rgb(rgba[1, ], rgba[2, ], rgba[3, ], rgba[4, ], maxColorValue = 255)
      } else {
        as.character(value)
      }
      value[missing] <- "transparent"
      colours[[arg]] <- value
    }
  }
  label_color <- colours$label_color
  label_fill <- colours$label_fill

  relabel <- !is.null(label)
  if (!relabel) label <- paste0("Figure", seq_len(n))
  if (n > 1L) label <- rep_len(label, n)
  if (!is.null(label_color)) label_color <- rep_len(label_color, n)
  if (!is.null(label_fill))  label_fill  <- rep_len(label_fill, n)

  centered_strip_text <- function(colour, face = "bold", axis = "x", shift = 0) {
    ggplot2::element_text(
      colour = colour,
      face = face,
      hjust = 0.5,
      vjust = 0.5,
      margin = .strip_text_margin(shift, axis)
    )
  }

  # A fill on a theme without strip backgrounds would otherwise take its border
  # from an unrelated parent element. ggh4x reads NA as "inherit", so the
  # border is made transparent instead.
  delayedAssign("base_theme", ggplot2::theme_get())
  previous_border_theme <- NULL
  border_theme <- NULL
  transparent_border <- list()
  border_colour <- function(p, field = "strip.background") {
    if (is.null(border_theme) || !identical(previous_border_theme, p$theme)) {
      previous_border_theme <<- p$theme
      border_theme <<- base_theme + p$theme
      transparent_border <<- list()
    }
    if (is.null(transparent_border[[field]])) {
      background <- ggplot2::calc_element(field, border_theme)
      transparent_border[[field]] <<- inherits(background, "element_blank")
    }
    if (transparent_border[[field]]) "transparent" else NULL
  }

  create_strip <- function(fill, border, text) {
    background <- if (!is.null(fill)) ggh4x::elem_list_rect(fill = fill, colour = border)
    ggh4x::strip_themed(background_x = background, text_x = text)
  }

  # Helper: check if a plot already has a non-trivial facet
  .has_facet <- function(p) {
    fc <- p$facet
    !is.null(fc) && !inherits(fc, "FacetNull")
  }

  for (i in seq_len(n)) {
    hidden <- plots[[i]]$facet$.fmt_strip_hidden
    if (!is.null(hidden)) {
      for (nm in names(hidden$theme)) {
        if (inherits(plots[[i]]$theme[[nm]], "element_blank")) {
          plots[[i]]$theme[[nm]] <- hidden$theme[[nm]]
        }
      }
      plots[[i]] <- plots[[i]] +
        .fmt_strip_child(plots[[i]]$facet, strip = hidden$strip, .fmt_strip_hidden = NULL)
    }
    if (.has_facet(plots[[i]])) {
      # Facet quosure names are the columns passed to the labeller, including
      # named expressions and .data pronouns. Leave the expressions untouched.
      old_facet <- plots[[i]]$facet
      facet_vars <- c(names(old_facet$params$facets),
                      names(old_facet$params$cols), names(old_facet$params$rows))

      if (relabel && length(facet_vars) > 0) {
        fvar <- facet_vars[1]
        # Keep every facet variable and setting.
        params <- old_facet$params
        original <- attr(params$labeller, ".fmt_strip_original_labeller")
        if (is.null(original)) original <- params$labeller
        params$labeller <- .fmt_strip_labeller(original, fvar,
                                               if (n == 1L) label else label[i])
        plots[[i]] <- plots[[i]] + .fmt_strip_child(old_facet, params = params)
      }

      # Apply strip style via theme
      strip_theme <- list()
      lc_val <- if (is.null(label_color)) NULL else label_color[i]
      strip_face <- if (is.null(lc_val)) NULL else "bold"
      # Without `label` the facet keeps labels this function never sees.
      strip_shift <- if (relabel && length(facet_vars) > 0)
        .strip_optical_shift(if (n == 1L) label else label[i],
                             .strip_text_size(plots[[i]])) else 0
      text_element <- centered_strip_text(lc_val, face = strip_face, shift = strip_shift)
      text_element_y <- centered_strip_text(lc_val, face = strip_face, axis = "y",
                                            shift = strip_shift)
      slots <- c("strip.text", "strip.text.x", "strip.text.y", hidden_elements[1:4])
      rich_text <- function(element) {
        inherits(element, "element_text") && !identical(class(element), class(text_element))
      }
      local_theme <- plots[[i]]$theme
      given_text <- plots[[i]]$facet$strip$given_elements
      inherit_rich <- any(vapply(slots, function(nm) {
        rich_text(local_theme[[nm]] %||% base_theme[[nm]])
      }, logical(1))) || any(vapply(c(given_text$text_x, given_text$text_y), rich_text, logical(1)))
      if (inherit_rich) active <- base_theme + local_theme
      for (nm in slots) {
        target <- if (grepl("^strip\\.text\\.y", nm)) text_element_y else text_element
        element <- if (inherit_rich) ggplot2::calc_element(nm, active) else NULL
        if (rich_text(element)) {
          for (field in c("colour", "face", "hjust", "vjust", "margin")) {
            if (!is.null(target[[field]])) element[[field]] <- target[[field]]
          }
          strip_theme[[nm]] <- element
        } else strip_theme[[nm]] <- target
      }
      if (!is.null(label_fill)) {
        for (nm in c("strip.background", "strip.background.x", "strip.background.y")) {
          strip_theme[[nm]] <- ggplot2::element_rect(fill = label_fill[i],
                                                    colour = border_colour(plots[[i]], nm))
        }
      }
      plots[[i]] <- plots[[i]] + do.call(ggplot2::theme, strip_theme)

      # ggh4x elements override the theme; merge only the requested properties.
      if (!is.null(plots[[i]]$facet$strip$given_elements)) {
        plots[[i]] <- plots[[i]] + local({
          facet <- plots[[i]]$facet
          old_strip <- facet$strip
          given <- old_strip$given_elements
          for (nm in c("text_x", "text_y")) {
            target <- if (nm == "text_y") text_element_y else text_element
            if (!is.null(given[[nm]])) {
              given[[nm]] <- lapply(given[[nm]], function(el) {
                if (!rich_text(el)) return(ggplot2::merge_element(target, el))
                for (field in c("colour", "face", "hjust", "vjust", "margin")) {
                  if (!is.null(target[[field]])) el[[field]] <- target[[field]]
                }
                el
              })
            }
          }
          if (!is.null(label_fill)) {
            for (nm in c("background_x", "background_y")) {
              if (!is.null(given[[nm]])) {
                field <- paste0("strip.", sub("_", ".", nm, fixed = TRUE))
                given[[nm]] <- lapply(given[[nm]], function(el) {
                  target <- if (inherits(el, "element_rect") && !is.null(el$colour)) {
                    ggplot2::element_rect(fill = label_fill[i])
                  } else strip_theme[[field]]
                  ggplot2::merge_element(target, el)
                })
              }
            }
          }
          .fmt_strip_child(facet, strip = .fmt_strip_child(old_strip, given_elements = given))
        })
      }
      if (inherit_rich) {
        facet <- plots[[i]]$facet
        strip <- .fmt_strip_rich_dimensions(facet$strip)
        if (!identical(strip, facet$strip)) plots[[i]] <- plots[[i]] + .fmt_strip_child(facet, strip = strip)
      }

    } else {
      # A constant facet expression leaves plot/layer data and mappings intact.
      fill <- if (!is.null(label_fill)) label_fill[[i]]
      border <- if (!is.null(fill)) border_colour(plots[[i]], "strip.background.x")
      colour <- if (!is.null(label_color)) label_color[[i]]
      side <- "strip.text.x.top"
      inherited <- ggplot2::calc_element(side, base_theme + plots[[i]]$theme)
      shift <- .strip_optical_shift(label[[i]], .strip_text_size(element = inherited))
      text <- centered_strip_text(colour, face = if (is.null(colour)) NULL else "bold",
                                  shift = shift)
      rich <- inherits(inherited, "element_text") && !identical(class(inherited), class(text))
      if (rich) {
        for (field in c("colour", "face", "hjust", "vjust", "margin")) {
          if (!is.null(text[[field]])) inherited[[field]] <- text[[field]]
        }
        plots[[i]]$theme[[side]] <- inherited
      }
      cur_strip <- create_strip(fill, border, if (!rich) list(text))
      if (rich) cur_strip <- .fmt_strip_rich_dimensions(cur_strip)
      facet_formula <- ggplot2::vars(.strip_label. = !!label[i])
      facet <- ggh4x::facet_wrap2(facet_formula, strip = cur_strip)
      facet$.fmt_strip_generated <- TRUE
      if (inherits(plots[[i]]$facet, "AxisTileFacet")) facet <- .axis_tile_facet(facet)
      plots[[i]] <- plots[[i]] + facet
    }
  }

  restore(plots)
}

# ---- fmt_strip2 ----

#' Add facet-grid-style strips to a patchwork grid (top headers + side labels)
#'
#' For an assembled patchwork laid out as an `nrow x ncol` grid, add
#' shared strips: column-header strips only on the **top row**
#' and row-label strips on the **right-most occupied panel** of each row
#' (rotated). The headers describe crossed dimensions, such as plot type across
#' columns and a stratifier down rows.
#'
#' Typical use: a `get_vpd(EXP.obj, c(stratifier, exposure))` result flattened
#' via [fmt_flatten()] into a `4 x 2` grid (rows = stratifier levels,
#' columns = Variable / Partial dependence plot) -- `fmt_strip2()` then labels
#' the two columns on top and the four rows on the right.
#'
#' In RegR, \code{\link[RegR:get_rcs_all]{RegR::get_rcs_all()}} uses this
#' helper for its shared-strip 2 x 2 composites when `strip_style = "grid"`.
#' Existing facets retain their panels when no new header is assigned. A plot
#' receiving a header must have one panel; native facets with multiple panels
#' are rejected during plot building, before statistics are computed.
#' Single-panel facets retain their `shrink` setting and corresponding scale ranges.
#' New headers restore strip settings hidden by [fmt_strip()] and override
#' blank strip elements while retaining existing text sizes and angles.
#' Text settings supplied by ggh4x themed strips are inherited as well.
#'
#' @param plot A ggplot, patchwork, or list of ggplot panels filling an
#'   `nrow x ncol` grid. Row-wise and column-wise filling are supported;
#'   aligned nested rectangular grids retain their layout and annotations.
#'   Spacers and guide areas are skipped while retaining their positions.
#'   Insets retain their placement without consuming grid cells.
#'   Panels made with [patchwork::wrap_elements()] are rejected; format the
#'   original ggplot before wrapping it.
#'   Custom `design` and non-aligned nested layouts are rejected.
#' @param top_label Non-empty character vector of column-header labels without
#'   missing values, recycled to `ncol`. Placed on the top-row panels only.
#'   `NULL` gives no top strips; `""` gives a blank label.
#' @param right_label Non-empty character vector of row labels without missing
#'   values, recycled to `nrow`.
#'   Placed on the right-most occupied panel of each row (rotated 90 degrees).
#'   `NULL` gives no right strips; `""` gives a blank label.
#' @param ncol Single positive integer giving the number of columns in the grid.
#'   If `NULL`, inferred from the patchwork layout, including dimensions implied
#'   by its widths/heights and aligned nested grids. Lists use patchwork's default
#'   grid dimensions. An explicit value must agree with a labelled patchwork's
#'   existing grid.
#' @param top_fill,right_fill Background fill colour(s) for the top / right
#'   strips (recycled to `ncol` / `nrow`). `NULL` = light grey when
#'   `top_right_fill = NULL`. Accepts R colour names, hexadecimal colours,
#'   numeric palette indices and `NA`; `NA` gives a transparent fill.
#' @param label_color Strip text colour. Default `"auto"` uses black or white
#'   text on each strip, whichever contrasts more with its fill, and black on
#'   transparent fills. Accepts the same R colour specifications as
#'   `top_fill`; `NULL` inherits the text colour from the theme or existing
#'   ggh4x strip.
#' @param top_right_fill Character vector of one or two `colorspace` sequential
#'   HCL palette names used to generate the top and right fills. The first
#'   palette is used for top strips and the second for right strips; a single
#'   palette is reused for both directions. Defaults to
#'   `c("Grays", "Greens")`. Explicit `top_fill` and `right_fill` values take
#'   precedence. Palette lookup is skipped for unused header directions.
#'
#' @details
#' When both label arguments are `NULL`, existing strips are hidden through
#' [fmt_strip()] without evaluating layer data or statistics. Styling and palette
#' arguments are ignored in that case.
#'
#' @return Same type as input: ggplot, patchwork, or list. Input plot and layer
#'   data, mappings and nested container metadata are preserved.
#'
#' @examples
#' library(ggplot2)
#' library(patchwork)
#' d <- data.frame(x = seq_len(6), y = c(2, 4, 3, 6, 5, 8))
#' points <- ggplot(d, aes(x, y)) + geom_point()
#' trend <- ggplot(d, aes(x, y)) + geom_line()
#' grid <- wrap_plots(points, trend, points, trend, ncol = 2)
#' labelled <- fmt_strip2(
#'   grid, top_label = c("Points", "Trend"), right_label = c("Row 1", "Row 2")
#' )
#' labelled
#' \dontshow{print(labelled)}
#'
#' # Aligned nested grids retain their layout; NA gives transparent headers
#' nested <- (points | trend) / (points | trend)
#' transparent <- fmt_strip2(
#'   nested, top_label = c("Points", "Trend"), right_label = c("Row 1", "Row 2"),
#'   ncol = 2, top_fill = NA, right_fill = NA
#' )
#' transparent
#' \dontshow{print(transparent)}
#'
#' @md
#' @export
#' @family plot formatting
#' @seealso [fmt_strip()] for per-plot strip labels;
#'   \code{\link[RegR:get_rcs_all]{RegR::get_rcs_all()}} for the higher-level
#'   RCS composite that uses this helper with `strip_style = "grid"`.
fmt_strip2 <- function(plot,
                       top_label   = NULL,
                       right_label = NULL,
                       ncol        = NULL,
                       top_fill    = NULL,
                       right_fill  = NULL,
                       label_color = "auto",
                       top_right_fill = c("Grays", "Greens")) {

  check_dimension <- function(value, arg) {
    if (!is.null(value) && (length(value) != 1L || !is.numeric(value) ||
        is.object(value) || !is.null(dim(value)) ||
        is.na(value) || !is.finite(value) || value <= 0 ||
        value > .Machine$integer.max || value != floor(value))) {
      cli::cli_abort("{.arg {arg}} must be a single positive integer or NULL.")
    }
  }
  check_dimension(ncol, "ncol")
  labels <- list(top_label = top_label, right_label = right_label)
  for (arg in names(labels)) {
    value <- labels[[arg]]
    if (!is.null(value) && (!is.character(value) || !is.null(dim(value)) ||
        !length(value) || anyNA(value))) {
      cli::cli_abort("{.arg {arg}} must be NULL or a non-empty character vector without missing values.")
    }
  }
  if (is.null(top_label) && is.null(right_label)) return(fmt_strip(plot, strip = FALSE))
  if (!is.null(top_right_fill) &&
      (!is.character(top_right_fill) || !is.null(dim(top_right_fill)) ||
       !length(top_right_fill) || length(top_right_fill) > 2L ||
       anyNA(top_right_fill) || any(!nzchar(top_right_fill))))
    cli::cli_abort("`top_right_fill` must contain one or two non-empty palette names.")
  colours <- list(
    top_fill = if (!is.null(top_label)) top_fill,
    right_fill = if (!is.null(right_label)) right_fill,
    label_color = if (!identical(label_color, "auto")) label_color
  )
  for (arg in names(colours)) {
    value <- colours[[arg]]
    if (is.null(value)) next
    if (!length(value) || !is.null(dim(value)) || (is.numeric(value) && is.object(value)) ||
        !(is.character(value) || is.numeric(value) || (is.logical(value) && all(is.na(value)))) ||
        (is.numeric(value) && any(!is.finite(value) & !is.na(value)))) {
      cli::cli_abort("{.arg {arg}} must be NULL or a non-empty vector of valid R colours.")
    }
    rgba <- tryCatch(grDevices::col2rgb(value, alpha = TRUE), error = function(e) {
      cli::cli_abort("{.arg {arg}} must contain valid R colours.", parent = e)
    })
    if (anyNA(value)) {
      missing <- is.na(value)
      value <- if (is.numeric(value)) {
        grDevices::rgb(rgba[1, ], rgba[2, ], rgba[3, ], rgba[4, ], maxColorValue = 255)
      } else {
        as.character(value)
      }
      value[missing] <- "transparent"
      colours[[arg]] <- value
    }
  }
  if (!is.null(top_label)) top_fill <- colours$top_fill
  if (!is.null(right_label)) right_fill <- colours$right_fill
  if (!identical(label_color, "auto")) label_color <- colours$label_color
  info  <- .to_plot_list(plot)

  # Each nested grid contributes its dimensions without rebuilding the container.
  collect_grid <- function(children, lay = NULL) {
    cell_indices <- which(vapply(children, function(p) {
      !.is_layout_inset(p)
    }, logical(1)))
    n <- length(cell_indices)
    if (!n) return(list(nrow = 0L, ncol = 0L, entries = list()))
    if (!is.null(lay$design)) {
      cli::cli_abort("`fmt_strip2()` requires a regular grid without a custom `design`.")
    }
    nr <- lay$nrow
    nc <- lay$ncol
    check_dimension(nr, "layout nrow")
    check_dimension(nc, "layout ncol")
    if (is.null(nc) && length(lay$widths) > 1L) nc <- length(lay$widths)
    if (is.null(nr) && length(lay$heights) > 1L) nr <- length(lay$heights)
    if (is.null(nr) && is.null(nc)) {
      dims <- grDevices::n2mfrow(n)
      nr <- dims[2]
      nc <- dims[1]
    } else if (is.null(nc)) {
      nc <- ceiling(n / nr)
    } else if (is.null(nr)) {
      nr <- ceiling(n / nc)
    }
    if (nr * nc < n) cli::cli_abort("The patchwork layout has too few cells for its plots.")
    indices <- seq_len(n) - 1L
    byrow <- is.null(lay$byrow) || isTRUE(lay$byrow)
    rows <- if (byrow) indices %/% nc + 1L else indices %% nr + 1L
    cols <- if (byrow) indices %% nc + 1L else indices %/% nr + 1L
    special <- c("patchwork", "wrapped_patch", "spacer", "guide_area", "inset_patch")
    if (n == length(children) &&
        !any(vapply(children, inherits, logical(1L), special))) {
      entries <- Map(function(p, row, col) list(plot = p, row = row, col = col),
                     children, as.integer(rows), as.integer(cols))
      return(list(nrow = as.integer(nr), ncol = as.integer(nc), entries = unname(entries)))
    }
    grids <- lapply(seq_len(n), function(i) {
      child_index <- cell_indices[i]
      p <- children[[child_index]]
      if (inherits(p, "patchwork")) {
        return(collect_grid(.patchwork_children(p), p$patches$layout))
      }
      if (inherits(p, "wrapped_patch")) {
        cli::cli_abort("Strip formatting cannot modify panels created by {.fn patchwork::wrap_elements}. Format the original ggplot before wrapping it.")
      }
      entries <- if (inherits(p, c("spacer", "guide_area"))) list() else
        list(list(plot = p, row = 1L, col = 1L))
      list(nrow = 1L, ncol = 1L, entries = entries)
    })
    row_sizes <- rep.int(1L, nr)
    col_sizes <- rep.int(1L, nc)
    for (i in seq_len(n)) {
      child <- grids[[i]]
      if (child$nrow > row_sizes[rows[i]]) row_sizes[rows[i]] <- child$nrow
      if (child$ncol > col_sizes[cols[i]]) col_sizes[cols[i]] <- child$ncol
    }
    row_offsets <- c(0L, cumsum(row_sizes))
    col_offsets <- c(0L, cumsum(col_sizes))
    entries <- list()
    for (i in seq_len(n)) {
      child <- grids[[i]]
      if (!length(child$entries)) next
      if (child$nrow != row_sizes[rows[i]] || child$ncol != col_sizes[cols[i]]) {
        cli::cli_abort("Nested patchworks must form aligned rectangular grids.")
      }
      row_offset <- row_offsets[rows[i]]
      col_offset <- col_offsets[cols[i]]
      for (entry in child$entries) {
        entry$row <- entry$row + row_offset
        entry$col <- entry$col + col_offset
        entries[[length(entries) + 1L]] <- entry
      }
    }
    list(nrow = sum(row_sizes), ncol = sum(col_sizes), entries = entries)
  }
  lay <- if (info$is_patchwork) info$pw_orig$patches$layout else list(ncol = ncol)
  grid <- collect_grid(info$plots, lay)
  if (info$is_patchwork && !is.null(ncol) && ncol != grid$ncol) {
    cli::cli_abort("`ncol` must agree with the patchwork's existing layout ({grid$ncol}).")
  }
  if (!length(grid$entries)) return(plot)
  ncol <- grid$ncol
  nrow <- grid$nrow
  plots <- lapply(grid$entries, function(entry) entry$plot)
  n <- length(plots)
  grid_rows <- vapply(grid$entries, function(entry) entry$row, integer(1))
  grid_cols <- vapply(grid$entries, function(entry) entry$col, integer(1))
  rightmost <- if (!is.null(right_label)) grid_cols == stats::ave(grid_cols, grid_rows, FUN = max)
  standard_text_class <- class(ggplot2::element_text())

  if (!is.null(top_right_fill)) {
    top_right_fill <- rep_len(top_right_fill, 2L)
    last_strip_palette <- last_strip_ramp <- NULL
    make_hcl_fill <- function(palette, n) {
      ramp <- if (identical(palette, last_strip_palette)) last_strip_ramp else
        tryCatch(colorspace::sequential_hcl(n = 100L, palette = palette),
        error = function(e) {
          cli::cli_abort("Invalid palette {.val {palette}} in {.arg top_right_fill}.", parent = e)
        }
      )
      last_strip_palette <<- palette
      last_strip_ramp <<- ramp
      start_idx <- if (n == 2L) 40L else 30L
      rev(grDevices::colorRampPalette(ramp[start_idx:80])(n))
    }

    generate_top <- !is.null(top_label) && any(grid_rows == 1L) && is.null(top_fill)
    generate_right <- !is.null(right_label) && is.null(right_fill)
    if (generate_top) {
      top_fill <- make_hcl_fill(top_right_fill[1], ncol)
    }
    if (generate_right) {
      right_fill <- if (generate_top && top_right_fill[1] == top_right_fill[2] && ncol == nrow) {
        top_fill
      } else {
        make_hcl_fill(top_right_fill[2], nrow)
      }
    }
  }

  # ---- recycle labels / fills ----
  if (!is.null(top_label) && (length(top_label) != ncol || !is.null(attributes(top_label)))) {
    top_label <- rep_len(top_label, ncol)
  }
  if (!is.null(right_label) && (length(right_label) != nrow || !is.null(attributes(right_label)))) {
    right_label <- rep_len(right_label, nrow)
  }
  if (!is.null(top_fill) && (length(top_fill) != ncol || !is.null(attributes(top_fill)))) {
    top_fill <- rep_len(top_fill, ncol)
  }
  if (!is.null(right_fill) && (length(right_fill) != nrow || !is.null(attributes(right_fill)))) {
    right_fill <- rep_len(right_fill, nrow)
  }

  base_theme <- ggplot2::theme_get()
  base_strip_theme <- base_theme[grepl("^strip\\.", names(base_theme))]
  last_fill <- last_text_colour <- NULL
  for (i in seq_len(n)) {
    grid_row <- grid_rows[i]
    grid_col <- grid_cols[i]
    need_top   <- isTRUE(grid_row == 1L)    && !is.null(top_label)
    need_right <- !is.null(right_label) && rightmost[i]
    # Hide native strips without changing their panel membership or statistics.
    if (!need_top && !need_right) {
      plots[[i]] <- fmt_strip(plots[[i]], strip = FALSE)
      next
    }

    p <- plots[[i]]
    original_facet <- p$facet
    hidden <- original_facet$.fmt_strip_hidden
    if (!is.null(hidden)) {
      for (nm in names(hidden$theme)) {
        if (inherits(p$theme[[nm]], "element_blank")) p$theme[[nm]] <- hidden$theme[[nm]]
      }
    }
    visible_elements <- c(
      if (need_top) c("strip.text.x.top", "strip.text.x.bottom", "strip.background.x"),
      if (need_right) c("strip.text.y.left", "strip.text.y.right", "strip.background.y")
    )
    strip_theme <- c(base_strip_theme, p$theme[grepl("^strip\\.", names(p$theme))])
    if (any(vapply(strip_theme, inherits, logical(1), "element_blank"))) {
      plot_theme <- base_theme + p$theme
      for (nm in visible_elements) {
        if (inherits(ggplot2::calc_element(nm, plot_theme), "element_blank")) {
          element <- ggplot2::calc_element(nm, base_theme)
          if (inherits(element, "element_blank")) {
            element <- ggplot2::calc_element(nm, ggplot2::theme_gray())
          }
          element$inherit.blank <- FALSE
          p$theme[[nm]] <- element
        }
      }
    }

    given_text <- if (!is.null(hidden)) hidden$strip$given_elements else
      original_facet$strip$given_elements
    # WCAG contrast: white text when it contrasts more with the fill than black.
    text_colour <- function(fill) {
      if (!identical(label_color, "auto")) return(label_color)
      if (identical(fill, last_fill)) return(last_text_colour)
      rgba <- grDevices::col2rgb(fill, alpha = TRUE)[, 1L] / 255
      colour <- if (rgba[[4L]] == 0) {
        "black"
      } else {
        linear <- ifelse(rgba[1:3] <= 0.03928, rgba[1:3] / 12.92,
                         ((rgba[1:3] + 0.055) / 1.055)^2.4)
        luminance <- sum(c(0.2126, 0.7152, 0.0722) * linear)
        if (1.05 / (luminance + 0.05) > (luminance + 0.05) / 0.05) "white" else "black"
      }
      last_fill <<- fill
      last_text_colour <<- colour
      colour
    }
    text_theme <- base_theme + p$theme
    rich_header <- FALSE
    header_text <- function(axis, fill) {
      colour <- text_colour(fill)
      inherited <- given_text[[axis]]
      side <- if (axis == "text_x") "strip.text.x.top" else "strip.text.y.right"
      resolved <- ggplot2::calc_element(side, text_theme)
      # The headers carry labels of their own, so they are padded here rather
      # than keeping the padding the panel's own strip was given.
      header_margin <- .strip_text_margin(
        .strip_optical_shift(if (axis == "text_x") top_label[grid_col] else right_label[grid_row],
                             .strip_text_size(element = resolved)),
        if (axis == "text_x") "x" else "y"
      )
      if (!length(inherited) && inherits(resolved, "element_text") &&
          !identical(class(resolved), standard_text_class)) {
        if (!is.null(colour)) resolved$colour <- colour
        resolved$face <- "bold"
        resolved$margin <- header_margin
        p$theme[[side]] <<- resolved
        rich_header <<- TRUE
        return(NULL)
      }
      elements <- ggh4x::elem_list_text(colour = colour, face = "bold",
                                        margin = list(header_margin))
      if (length(inherited) && !inherits(inherited[[1L]], "element_blank")) {
        elements <- lapply(elements, function(element) {
          ggplot2::merge_element(element, inherited[[1L]])
        })
      }
      elements
    }
    top_bg   <- if (!is.null(top_fill))   top_fill[grid_col]  else "grey85"
    right_bg <- if (!is.null(right_fill)) right_fill[grid_row] else "grey85"
    text_x <- if (need_top) header_text("text_x", top_bg)
    text_y <- if (need_right) header_text("text_y", right_bg)

    if (need_top && need_right) {
      # facet_grid2: cols -> top strip, rows -> right strip
      p <- p + ggh4x::facet_grid2(
        rows = ggplot2::vars(.right. = !!right_label[grid_row]),
        cols = ggplot2::vars(.top. = !!top_label[grid_col]),
        strip = ggh4x::strip_themed(
          background_x = ggh4x::elem_list_rect(fill = top_bg),
          background_y = ggh4x::elem_list_rect(fill = right_bg),
          text_x = text_x,
          text_y = text_y
        )
      )
    } else if (need_top) {
      p <- p + ggh4x::facet_wrap2(
        ggplot2::vars(.top. = !!top_label[grid_col]), strip.position = "top",
        strip = ggh4x::strip_themed(
          background_x = ggh4x::elem_list_rect(fill = top_bg),
          text_x = text_x
        )
      )
    } else { # need_right only
      p <- p + ggh4x::facet_wrap2(
        ggplot2::vars(.right. = !!right_label[grid_row]), strip.position = "right",
        strip = ggh4x::strip_themed(
          background_y = ggh4x::elem_list_rect(fill = right_bg),
          text_y = text_y
        )
      )
    }
    facet <- p$facet
    if (rich_header) {
      strip <- .fmt_strip_rich_dimensions(facet$strip)
      if (!identical(strip, facet$strip)) facet <- .fmt_strip_child(facet, strip = strip)
    }
    facet <- .fmt_strip2_protect_facet(original_facet, facet)
    facet$.fmt_strip_generated <- is.null(facet$.fmt_strip2_original_facet)
    p$facet <- if (inherits(original_facet, "AxisTileFacet")) .axis_tile_facet(facet) else facet
    plots[[i]] <- p
  }

  .from_plot_list(plots, info$is_patchwork, info$is_single, pw_orig = plot, recurse = TRUE)
}

# ---- fmt_panel ----

#' Format panel appearance
#'
#' Control panel grid lines, border, and background in one call.
#' Inspired by Seurat's \code{NoGrid()} but with fine-grained control
#' over each panel element.
#'
#' @param plot A ggplot, patchwork, or nested list of these objects.
#' @param grid Which grid lines to display.
#'   \itemize{
#'     \item \code{"none"} — remove all grid lines (default).
#'     \item \code{"major"} — show only major grid lines.
#'     \item \code{"minor"} — show only minor grid lines.
#'     \item \code{"both"} — show both major and minor grid lines.
#'     \item \code{"x"} — show only vertical (x-axis) major grid lines.
#'     \item \code{"y"} — show only horizontal (y-axis) major grid lines.
#'     \item \code{"keep"} — leave the grid lines unchanged, to change only
#'       the border or background.
#'   }
#'   The grid style arguments apply to the lines a mode shows; they are
#'   ignored with \code{"none"} and \code{"keep"}.
#' @param grid_color A single color string, or \code{NA} for transparent grid
#'   lines. Default \code{NULL} (inherit from the current theme).
#' @param grid_linewidth A single finite, non-negative absolute width in
#'   millimetres. Relative widths created by \code{ggplot2::rel()} are not accepted.
#'   Line width of retained grid lines.
#'   Default \code{NULL} (inherit from current theme).
#' @param grid_linetype A single named line type (e.g. \code{"solid"},
#'   \code{"dashed"}, \code{"dotted"}), an integer from 0 to 6, or a pattern of
#'   2, 4, 6 or 8 hexadecimal digits without zeroes (e.g. \code{"22"}).
#'   Default \code{NULL} (inherit from current theme).
#' @param border A single non-missing logical value or color string.
#'   \itemize{
#'     \item \code{TRUE} — draw a black rectangle border around the panel.
#'     \item \code{FALSE} — remove the panel border.
#'     \item A color string (e.g. \code{"grey50"}) — draw border in that color.
#'     \item \code{NULL} (default) — no change.
#'   }
#' @param border_linewidth A single finite, non-negative absolute width in
#'   millimetres. Relative widths created by \code{ggplot2::rel()} are not accepted.
#'   Border line width, used only when \code{border} is \code{TRUE} or a color string.
#'   Default 0.5.
#' @param bg A single panel background color string, or \code{NA} for a
#'   transparent background. \code{NULL} (default) leaves the background unchanged.
#' @param ... Additional arguments passed to
#'   \code{\link[ggplot2:theme]{ggplot2::theme()}}, applied after panel settings.
#'
#' @details
#' Grid modes control visibility even when the original theme hides grid lines.
#' Retained grids keep available inherited styling. When enabling a blank grid
#' element, blank entries in its inheritance chain are replaced with entries from
#' the current global theme, falling back to \code{ggplot2::theme_gray()} when
#' those entries are also blank. Styles overwritten by earlier formatting cannot
#' be recovered. Restored grids continue to inherit parent grid-theme changes,
#' including blank parent grids unless an available style explicitly disables
#' blank inheritance.
#' Grid lines still require corresponding scale breaks.
#'
#' Grids restored past a blank root \code{line} element, such as in
#' \code{theme_void()}, are drawn in \code{"grey85"} unless a grid element
#' supplies its own colour, instead of taking the colour of the root line.
#'
#' Without \code{grid_color}, a displayed grid line whose colour matches the
#' known opaque panel background, such as \code{theme_gray()}'s white grid with
#' \code{bg = "white"}, becomes \code{"grey70"} (or \code{"grey30"} on a
#' \code{"grey70"} background). This applies to restored grids and to grid
#' colours from the plot theme alike; grid colours given in \code{...} are kept.
#' Transparent panel fills are composited over a known opaque plot background
#' for this check. If the resulting background is still transparent or unknown,
#' its grid color is unchanged.
#'
#' Ordinary plot leaves are formatted recursively. Layouts, annotations and list
#' names are retained. Spacers, guide areas, frozen \code{wrap_elements()} cells
#' and inset overlays are returned unchanged; format their plots before wrapping
#' or adding them as insets.
#' Repeated plot themes reuse grid settings within each list or patchwork call.
#'
#' Extra theme arguments follow normal ggplot2 theme inheritance. To override
#' a grid mode through \code{...}, set the corresponding axis-specific elements,
#' such as \code{panel.grid.major.x}. The \code{bg} argument changes only the
#' panel background; use \code{plot.background} in \code{...} for the full plot.
#'
#' @return Same type as input.
#'
#' @examples
#' library(ggplot2)
#' d <- data.frame(x = 1:20, y = sin((1:20) / 3) + (1:20) / 10,
#'                 group = rep(c("A", "B"), each = 10))
#' p <- ggplot(d, aes(x, y, color = group)) +
#'   geom_point()
#'
#' # Remove all grid lines (most common usage, like Seurat::NoGrid())
#' fmt_panel(p)
#'
#' # Keep only major grid lines
#' fmt_panel(p, grid = "major")
#'
#' # Keep only horizontal (y-axis) grid lines
#' fmt_panel(p, grid = "y")
#'
#' # Add border + white background + no grid
#' fmt_panel(p, grid = "none", border = TRUE, bg = "white")
#'
#' # Custom border color
#' fmt_panel(p, border = "grey40", border_linewidth = 1)
#'
#' # Dashed grey grid lines
#' fmt_panel(p, grid = "major", grid_color = "grey80",
#'           grid_linewidth = 0.3, grid_linetype = "dashed")
#'
#' # Dotted y-axis grid only
#' fmt_panel(p, grid = "y", grid_linetype = "dotted", grid_color = "grey70")
#'
#' @export
#' @family plot formatting
fmt_panel <- function(plot,
                      grid = c("none", "major", "minor", "both", "x", "y", "keep"),
                      grid_color = NULL,
                      grid_linewidth = NULL,
                      grid_linetype = NULL,
                      border = NULL,
                      border_linewidth = 0.5,
                      bg = NULL,
                      ...) {
  grid <- match.arg(grid)
  if (!is.null(border) &&
      (!(is.logical(border) || is.character(border)) || !is.null(dim(border)) || length(border) != 1L || anyNA(border))) {
    cli::cli_abort("{.arg border} must be NULL, TRUE, FALSE, or a single colour string.")
  }
  colours <- list(grid_color = grid_color, bg = bg,
                  border = if (is.character(border)) border else NULL)
  previous_colour <- NULL
  for (nm in names(colours)) {
    value <- colours[[nm]]
    if (is.null(value) || identical(value, previous_colour)) next
    if (length(value) != 1L || !is.null(dim(value)) ||
        !(is.character(value) || (is.logical(value) && is.na(value))) ||
        !tryCatch({ grDevices::col2rgb(value); TRUE }, error = function(e) FALSE)) {
      cli::cli_abort("{.arg {nm}} must be a single valid colour string or NA.")
    }
    previous_colour <- value
  }
  widths <- list(grid_linewidth = grid_linewidth, border_linewidth = border_linewidth)
  for (nm in names(widths)) {
    value <- widths[[nm]]
    if (is.null(value) && nm == "grid_linewidth") next
    if (!is.numeric(value) || is.object(value) || !is.null(dim(value)) || length(value) != 1L ||
        !is.finite(value) || value < 0) {
      cli::cli_abort("{.arg {nm}} must be a finite, non-negative absolute width in millimetres.")
    }
  }
  if (!is.null(grid_linetype)) {
    valid <- length(grid_linetype) == 1L && !is.object(grid_linetype) &&
      is.null(dim(grid_linetype)) && !anyNA(grid_linetype) &&
      ((is.numeric(grid_linetype) && !is.complex(grid_linetype) && grid_linetype %in% 0:6) ||
       (is.character(grid_linetype) &&
        (grid_linetype %in% c("blank", "solid", "dashed", "dotted", "dotdash", "longdash", "twodash") ||
         grepl("^([1-9A-Fa-f]{2}){1,4}$", grid_linetype))))
    if (!valid) {
      cli::cli_abort("{.arg grid_linetype} must be a named line type, an integer from 0 to 6, or an even hexadecimal pattern without zeroes.")
    }
  }
  # ---- Assemble panel settings once ----
  enabled <- switch(grid,
    "none" = character(),
    "major" = c("panel.grid.major.x", "panel.grid.major.y"),
    "minor" = c("panel.grid.minor.x", "panel.grid.minor.y"),
    "both" = c("panel.grid.major.x", "panel.grid.major.y",
                "panel.grid.minor.x", "panel.grid.minor.y"),
    "x" = "panel.grid.major.x", "y" = "panel.grid.major.y",
    "keep" = character()
  )
  grid_elements <- c("panel.grid.major.x", "panel.grid.major.y",
                      "panel.grid.minor.x", "panel.grid.minor.y")
  hidden_groups <- switch(grid,
    "none" = c("panel.grid.major", "panel.grid.minor"),
    "major" = "panel.grid.minor", "minor" = "panel.grid.major",
    "both" = character(), "x" = "panel.grid.minor", "y" = "panel.grid.minor",
    "keep" = character())
  hidden <- if (grid == "keep") character() else
    c(hidden_groups, setdiff(grid_elements, enabled))
  blank <- if (length(hidden) || isFALSE(border)) ggplot2::element_blank()
  theme_args <- stats::setNames(rep(list(blank), length(hidden)), hidden)
  line_args <- if (length(enabled)) {
    Filter(Negate(is.null), list(colour = grid_color, linewidth = grid_linewidth, linetype = grid_linetype))
  }
  if (length(enabled) && length(line_args)) {
    visible_groups <- switch(grid,
      "major" = "panel.grid.major", "minor" = "panel.grid.minor",
      "both" = c("panel.grid.major", "panel.grid.minor"), character())
    styled <- c(visible_groups, enabled)
    theme_args[styled] <- rep(list(do.call(ggplot2::element_line, line_args)), length(styled))
  }

  if (!is.null(border)) {
    theme_args$panel.border <- if (isFALSE(border)) blank else
      ggplot2::element_rect(colour = if (isTRUE(border)) "black" else border,
                            fill = NA, linewidth = border_linewidth)
  }
  if (!is.null(bg)) {
    theme_args$panel.background <- ggplot2::element_rect(fill = bg, colour = NA)
  }
  extra_args <- list(...)
  panel_theme <- if (grid != "keep" || length(theme_args) || length(extra_args))
    do.call(ggplot2::theme, theme_args)
  if (length(extra_args)) panel_theme <- panel_theme + do.call(ggplot2::theme, extra_args)

  # ---- Apply to plots ----
  base_theme <- if (length(enabled)) ggplot2::theme_get() else NULL
  fallback_theme <- NULL
  cache_enabled <- length(enabled) &&
    (inherits(plot, "patchwork") || (is.list(plot) && !inherits(plot, "gg")))
  cache_themes <- list()
  cache_panels <- list()
  recent_cache <- NULL
  cache_misses <- 0L
  last_theme <- NULL
  last_panel <- NULL
  format_panel <- function(p) {
    if (!inherits(p, "ggplot")) {
      cli::cli_abort("Input must be a ggplot, patchwork, or nested list of ggplots.")
    }
    if (grid == "keep" && !length(theme_args) && !length(extra_args)) return(p)
    if (!length(enabled)) return(p + panel_theme)
    plot_theme <- p$theme
    if (!is.null(last_panel) && identical(plot_theme, last_theme)) {
      cache_misses <<- 0L
      return(p + last_panel)
    }
    if (cache_enabled) {
      if (!is.null(recent_cache) && identical(plot_theme, cache_themes[[recent_cache]])) {
        cache_misses <<- 0L
        return(p + cache_panels[[recent_cache]])
      }
      for (j in seq_along(cache_themes)) {
        if (identical(plot_theme, cache_themes[[j]])) {
          recent_cache <<- j
          cache_misses <<- 0L
          return(p + cache_panels[[j]])
        }
      }
    }
    current_theme <- panel_theme
    if (length(enabled)) {
      effective <- base_theme + plot_theme
      restored <- list()
      for (nm in enabled) {
        if (!inherits(ggplot2::calc_element(nm, effective), "element_blank")) next
        inherited <- effective
        for (field in c(nm, sub("\\.[xy]$", "", nm), "panel.grid", "line")) {
          if (inherits(inherited[[field]], "element_blank")) {
            value <- base_theme[[field]]
            if (inherits(value, "element_blank")) {
              if (is.null(fallback_theme)) fallback_theme <<- ggplot2::theme_gray()
              value <- fallback_theme[[field]]
            }
            inherited[[field]] <- value
            if (field != "line") {
              restored[[field]] <- value %||% ggplot2::element_line(inherit.blank = TRUE)
            }
          }
        }
        if (inherits(effective$line, "element_blank")) {
          grid_line <- ggplot2::calc_element("panel.grid", inherited)
          # Without a grid colour of their own, restored grids would take the
          # ink colour of the root line.
          if (is.null(inherited$panel.grid$colour)) {
            grid_line <- ggplot2::merge_element(ggplot2::element_line(colour = "grey85"),
                                                grid_line)
          }
          restored$panel.grid <- ggplot2::merge_element(
            ggplot2::element_line(inherit.blank = FALSE), grid_line)
        }
      }
      if (length(restored)) current_theme <- do.call(ggplot2::theme, restored) + panel_theme
      if (is.null(grid_color) &&
          !any(vapply(extra_args[c("panel.grid", "line")], function(el) {
            inherits(el, "element_line") && !is.null(el$colour)
          }, logical(1)))) {
        colour_elements <- Filter(function(nm) {
          value <- restored[[nm]]
          (inherits(effective[[nm]], "element_blank") ||
           (nm == "panel.grid" && inherits(effective$line, "element_blank") &&
            is.null(effective[[nm]]$colour))) &&
            (nm == "panel.grid" ||
             (inherits(value, "element_line") && !is.null(value$colour)))
        }, names(restored))
        styled_theme <- effective + current_theme
        background <- ggplot2::calc_element("panel.background", styled_theme)
        if (!inherits(background, "element_rect") || is.null(background$fill)) {
          background <- ggplot2::calc_element("plot.background", styled_theme)
        }
        scalar_colour <- function(value) {
          length(value) == 1L && (is.character(value) || anyNA(value) ||
            (is.numeric(value) && !is.object(value) && is.finite(value) && value >= 0))
        }
        if (inherits(background, "element_rect") && scalar_colour(background$fill)) {
          background_rgba <- grDevices::col2rgb(background$fill, alpha = TRUE)
          if (background_rgba[4L] < 255L) {
            outside <- ggplot2::calc_element("plot.background", styled_theme)
            if (inherits(outside, "element_rect") && scalar_colour(outside$fill)) {
              outside_rgba <- grDevices::col2rgb(outside$fill, alpha = TRUE)
              if (outside_rgba[4L] == 255L) {
                alpha <- background_rgba[4L] / 255
                background_rgba[1:3] <- round(background_rgba[1:3] * alpha +
                                              outside_rgba[1:3] * (1 - alpha))
                background_rgba[4L] <- 255L
              }
            }
          }
          # Correct restored entries where they are restored, so later parent
          # changes still reach them; then any displayed grid still drawn in the
          # background colour, on its own element.
          for (elements in list(colour_elements, enabled)) {
            contrast_args <- list()
            for (nm in elements) {
              explicit <- extra_args[unique(c(nm, sub("\\.[xy]$", "", nm)))]
              if (any(vapply(explicit, function(el) {
                inherits(el, "element_line") && !is.null(el$colour)
              }, logical(1)))) next
              line <- ggplot2::calc_element(nm, styled_theme)
              if (!inherits(line, "element_line") || !scalar_colour(line$colour)) next
              rgba <- grDevices::col2rgb(line$colour, alpha = TRUE)
              if (rgba[4L] == 255L && all(rgba == background_rgba)) {
                colour <- if (all(background_rgba[1:3] == grDevices::col2rgb("grey70"))) "grey30" else "grey70"
                contrast_args[[nm]] <- ggplot2::element_line(colour = colour)
              }
            }
            if (length(contrast_args)) {
              current_theme <- current_theme + do.call(ggplot2::theme, contrast_args)
              styled_theme <- effective + current_theme
            }
          }
        }
      }
    }
    if (cache_enabled) {
      if (length(cache_themes) < 4L) {
        cache_themes[length(cache_themes) + 1L] <<- list(plot_theme)
        cache_panels[[length(cache_panels) + 1L]] <<- current_theme
        recent_cache <<- length(cache_themes)
      } else {
        last_theme <<- plot_theme
        last_panel <<- current_theme
        cache_misses <<- cache_misses + 1L
        if (cache_misses >= 4L) cache_enabled <<- FALSE
      }
    } else if (!is.null(last_panel)) {
      last_theme <<- plot_theme
      last_panel <<- current_theme
    }
    p + current_theme
  }
  .map_plot_leaves(plot, format_panel)
}

# ---- fmt_text ----

#' Format plot labels and their text style
#'
#' Set and style plot text elements (title, subtitle, caption, axis titles,
#' legend title) in one call. Supports per-plot labels when input is a
#' patchwork or list (pass a vector to \code{xlab}, \code{ylab}, etc.).
#'
#' @param plot A ggplot, patchwork, or list of ggplot objects. Data plots are
#'   formatted recursively in leaf order, so per-plot vectors map to them in
#'   that order. Spacers, guide areas, inset overlays (including outside
#'   \code{\link{fmt_tag}()} labels) and fixed wrapped graphics are skipped
#'   and do not consume per-plot values.
#' @param xlab X-axis title. \code{NULL} = no change, \code{""} = remove.
#'   A vector sets different labels per plot.
#' @param ylab Y-axis title. \code{NULL} = no change, \code{""} = remove.
#'   A vector sets different labels per plot.
#' @param title Plot title. \code{NULL} = no change, \code{""} = remove.
#'   A vector sets different titles per plot.
#' @param subtitle Plot subtitle. \code{NULL} = no change, \code{""} = remove.
#'   A vector sets different subtitles per plot.
#' @param caption Plot caption. \code{NULL} = no change, \code{""} = remove.
#'   A vector sets different captions per plot.
#' @param legend_title Legend title, applied to every mapped colour, fill,
#'   shape, size, linewidth, alpha and linetype legend (including
#'   \pkg{ggnewscale} scales) as \code{\link{fmt_legend}(title = )} does:
#'   guide types and settings such as colour bars, \code{ncol} or
#'   \code{reverse} are kept. \code{NULL} = no change, \code{""} = remove.
#'   A vector sets different titles per plot.
#' @param title_size Numeric. Title font size. Default \code{NULL}.
#' @param title_face Character. Title font face. Default \code{NULL}.
#' @param title_color Character. Title color. Default \code{NULL}.
#' @param title_hjust Numeric. Title horizontal justification. Default \code{NULL}.
#' @param subtitle_size Numeric. Subtitle font size. Default \code{NULL}.
#' @param subtitle_face Character. Subtitle font face. Default \code{NULL}.
#' @param subtitle_color Character. Subtitle color. Default \code{NULL}.
#' @param caption_size Numeric. Caption font size. Default \code{NULL}.
#' @param caption_face Character. Caption font face. Default \code{NULL}.
#' @param caption_color Character. Caption color. Default \code{NULL}.
#' @param axis_title_size Numeric. Font size for both axis titles. Default \code{NULL}.
#' @param axis_title_face Character. Font face for both axis titles. Default \code{NULL}.
#' @param axis_title_color Character. Color for both axis titles. Default \code{NULL}.
#' @param axis_titles Passed to \code{\link[patchwork]{plot_layout}()} \code{axis_titles}
#'   when input is a patchwork and \code{xlab} or \code{ylab} is supplied.
#'   Default \code{"collect"} merges identical
#'   adjacent axis titles into one; \code{"collect_x"} / \code{"collect_y"}
#'   merge one axis only, \code{"keep"} keeps every title, and \code{NULL}
#'   leaves the layout setting unchanged. Ignored for a single ggplot or list,
#'   and when no axis title is set, so restyling text keeps the layout.
#' @param ... Additional arguments passed to [ggplot2::labs()].
#'
#' @details Text styles are added to each plot's current elements. Rich text
#'   elements, such as \code{ggtext::element_markdown()} set in the plot or
#'   global theme, keep their class and other settings. Axis title styles also
#'   replace the same field on axis title sides that set it themselves, such
#'   as an explicit \code{axis.title.x} size; blank sides stay blank.
#'
#' @return Same type as input.
#'
#' @examples
#' library(ggplot2)
#' p <- ggplot(iris, aes(Sepal.Length, Sepal.Width, color = Species)) + geom_point()
#'
#' # Set labels
#' fmt_text(p, title = "Iris", xlab = "Length", ylab = "Width")
#'
#' # Per-plot labels (patchwork)
#' fmt_text(p + p, ylab = c("Width 1", "Width 2"))
#'
#' # Shared labels on a patchwork are merged into one title by default
#' fmt_text(p + p, ylab = "Width")
#' fmt_text(p + p, ylab = "Width", axis_titles = "keep")
#'
#' @export
#' @family plot formatting
fmt_text <- function(plot,
                     xlab = NULL,
                     ylab = NULL,
                     title = NULL,
                     subtitle = NULL,
                     caption = NULL,
                     legend_title = NULL,
                     title_size = NULL,
                     title_face = NULL,
                     title_color = NULL,
                     title_hjust = NULL,
                     subtitle_size = NULL,
                     subtitle_face = NULL,
                     subtitle_color = NULL,
                     caption_size = NULL,
                     caption_face = NULL,
                     caption_color = NULL,
                     axis_title_size = NULL,
                     axis_title_face = NULL,
                     axis_title_color = NULL,
                     axis_titles = "collect",
                     ...) {

  for (arg in c("title_size", "subtitle_size", "caption_size", "axis_title_size", "title_hjust")) {
    value <- get(arg)
    if (!is.null(value) && (!is.numeric(value) || !is.null(dim(value)) || length(value) != 1L ||
        !is.finite(value) || (arg != "title_hjust" && value < 0) ||
        (is.object(value) && (arg == "title_hjust" || !inherits(value, "rel")))))
      cli::cli_abort("{.arg {arg}} must be NULL or a finite scalar in its allowed range.")
  }
  previous_colour <- NULL
  for (arg in c("title_face", "title_color", "subtitle_face", "subtitle_color",
                "caption_face", "caption_color", "axis_title_face", "axis_title_color")) {
    value <- get(arg)
    if (is.null(value)) next
    if (!is.atomic(value) || !length(value) || !is.null(dim(value)))
      cli::cli_abort("{.arg {arg}} must be NULL or a non-empty vector.")
    if (endsWith(arg, "_color")) {
      if (!identical(value, previous_colour) &&
          !tryCatch({ grDevices::col2rgb(value); TRUE },
                    error = function(e) FALSE, warning = function(w) FALSE)) {
        cli::cli_abort("{.arg {arg}} must contain valid R colours.")
      }
      previous_colour <- value
      if (is.factor(value)) assign(arg, as.character(value))
    }
  }
  unchanged <- list(xlab, ylab, title, subtitle, caption, legend_title,
                    title_size, title_face, title_color, title_hjust,
                    subtitle_size, subtitle_face, subtitle_color,
                    caption_size, caption_face, caption_color,
                    axis_title_size, axis_title_face, axis_title_color)
  no_changes <- ...length() == 0L && all(vapply(unchanged, is.null, logical(1)))
  info <- .to_plot_list(plot, recurse = !no_changes)
  if (!is.null(axis_titles)) {
    axis_titles <- rlang::arg_match0(axis_titles, c("keep", "collect", "collect_x", "collect_y"))
  }
  if (no_changes) return(plot)
  n <- length(info$plots)

  # ---- Vectorize label params (recycle to n plots) ----
  vec_or_null <- function(x) {
    if (is.null(x)) return(NULL)
    if (is.call(x) || is.symbol(x)) return(rep(list(x), n))
    values <- if (length(x) == n && is.null(attributes(x))) x else rep_len(x, n)
    if (is.expression(values)) {
      return(lapply(seq_along(values), function(i) values[i]))
    }
    as.list(values)
  }
  xlab_vec     <- vec_or_null(xlab)
  ylab_vec     <- vec_or_null(ylab)
  title_vec    <- vec_or_null(title)
  subtitle_vec <- vec_or_null(subtitle)
  caption_vec  <- vec_or_null(caption)
  legend_vec   <- vec_or_null(legend_title)

  # ---- Build text style fields ----
  style_fields <- function(size, face, color, hjust = NULL) {
    fields <- list(size = size, face = face, colour = color, hjust = hjust)
    fields[!vapply(fields, is.null, logical(1))]
  }
  styles <- list(
    plot.title    = style_fields(title_size, title_face, title_color, title_hjust),
    plot.subtitle = style_fields(subtitle_size, subtitle_face, subtitle_color),
    plot.caption  = style_fields(caption_size, caption_face, caption_color),
    axis.title    = style_fields(axis_title_size, axis_title_face, axis_title_color)
  )
  styles <- styles[lengths(styles) > 0L]
  # A rich text element (e.g. ggtext::element_markdown()) cannot be merged with
  # a plain element_text(), so it is styled in place to keep its class.
  plain_class <- if (length(styles)) class(ggplot2::element_text())
  global_theme <- if (length(styles)) ggplot2::theme_get()
  axis_title_sides <- if (length(styles$axis.title)) intersect(
    c("axis.title.x", "axis.title.x.top", "axis.title.x.bottom",
      "axis.title.y", "axis.title.y.left", "axis.title.y.right"),
    names(ggplot2::get_element_tree())
  )
  last_text_theme <- last_text_style <- NULL
  plain_styles <- list()
  style_theme_for <- function(p) {
    if (!is.null(last_text_style) && identical(p$theme, last_text_theme)) return(last_text_style)
    theme <- global_theme + p$theme
    args <- lapply(names(styles), function(name) {
      element <- theme[[name]]
      if (!inherits(element, "element_text") || identical(class(element), plain_class)) {
        if (is.null(plain_styles[[name]])) {
          plain_styles[[name]] <<- do.call(ggplot2::element_text, styles[[name]])
        }
        return(plain_styles[[name]])
      }
      for (field in names(styles[[name]])) element[[field]] <- styles[[name]][[field]]
      element
    })
    names(args) <- names(styles)
    # A side that sets a field itself would mask the axis.title style.
    fields <- styles$axis.title
    if (length(fields)) for (side in axis_title_sides) {
      element <- theme[[side]]
      if (!inherits(element, "element_text")) next
      explicit <- names(fields)[!vapply(names(fields), function(field) {
        is.null(element[[field]])
      }, logical(1))]
      if (!length(explicit)) next
      for (field in explicit) {
        element[[field]] <- if (field == "size" && inherits(fields$size, "rel"))
          ggplot2::rel(1) else fields[[field]]
      }
      args[[side]] <- element
    }
    last_text_theme <<- p$theme
    last_text_style <<- do.call(ggplot2::theme, args)
    last_text_style
  }

  # ---- Extra labs via ... ----
  extra_labs <- list(...)
  extra_layer <- if (length(extra_labs) > 0L) {
    do.call(ggplot2::labs, extra_labs, quote = TRUE)
  } else {
    NULL
  }

  # ---- Apply per plot ----
  last_labels <- last_label_layer <- NULL
  for (i in seq_len(n)) {
    p <- info$plots[[i]]
    labs_i <- list()
    if (!is.null(xlab_vec[[i]]))     labs_i$x        <- xlab_vec[[i]]
    if (!is.null(ylab_vec[[i]]))     labs_i$y        <- ylab_vec[[i]]
    if (!is.null(title_vec[[i]]))    labs_i$title    <- title_vec[[i]]
    if (!is.null(subtitle_vec[[i]])) labs_i$subtitle <- subtitle_vec[[i]]
    if (!is.null(caption_vec[[i]]))  labs_i$caption  <- caption_vec[[i]]
    if (length(labs_i) > 0L) {
      # ggplot2 leaves no space only for NULL labels; "" keeps an empty row.
      labs_i[vapply(labs_i, identical, logical(1), "")] <- list(NULL)
      current <- p$labels
      matching <- all(names(labs_i) %in% names(current)) &&
        all(vapply(names(labs_i), function(key) identical(labs_i[[key]], current[[key]]), logical(1L)))
      if (!matching ||
          !all(class(p) %in% c("gg", "ggplot", "ggplot2::gg", "ggplot2::ggplot", "S7_object"))) {
        if (!identical(labs_i, last_labels)) {
          last_labels <- labs_i
          last_label_layer <- do.call(ggplot2::labs, labs_i, quote = TRUE)
        }
        p <- p + last_label_layer
      }
    }
    if (!is.null(extra_layer))  p <- p + extra_layer
    if (length(styles))         p <- p + style_theme_for(p)
    legend_i <- legend_vec[[i]]
    if (is.character(legend_i) && identical(legend_i, "")) {
      p <- .set_legend_title(p, NULL)
    } else if (!is.null(legend_i)) {
      p <- .set_legend_title(p, legend_i)
    }
    info$plots[[i]] <- p
  }

  out <- .from_plot_list(info$plots, info$is_patchwork, info$is_single,
                         pw_orig = info$pw_orig, recurse = TRUE)
  if (!is.null(axis_titles) && inherits(out, "patchwork") &&
      (!is.null(xlab) || !is.null(ylab))) {
    out <- out + patchwork::plot_layout(axis_titles = axis_titles)
  }
  out
}

# ---- fmt_axisText ----

#' Format axis text rotation and style
#'
#' Rotate and style axis tick labels for X and/or Y axes. Inspired by
#' Seurat's \code{RotatedAxis()} but with independent control over both
#' axes, rotation angle, and text appearance.
#'
#' @param plot A ggplot, patchwork, or list of ggplot objects.
#' @param x Finite numeric scalar. Rotation angle (degrees) for X-axis text.
#'   Common values: \code{45} (diagonal), \code{90} (vertical).
#'   Default \code{NULL} (no change).
#' @param y Finite numeric scalar. Rotation angle (degrees) for Y-axis text.
#'   Default \code{NULL} (no change).
#' @param x_hjust Finite numeric scalar. Horizontal justification for X-axis text.
#'   Can be set without supplying `x`.
#'   Default \code{NULL}: automatic alignment follows the bottom or top axis side
#'   when `x` is supplied; otherwise the existing alignment is retained.
#' @param x_vjust Finite numeric scalar. Vertical justification for X-axis text.
#'   Can be set without supplying `x`.
#'   Default \code{NULL}: automatic alignment follows the bottom or top axis side
#'   when `x` is supplied; otherwise the existing alignment is retained.
#' @param y_hjust Finite numeric scalar. Horizontal justification for Y-axis text.
#'   Can be set without supplying `y`.
#'   Default \code{NULL}: automatic alignment follows the left or right axis side
#'   when `y` is supplied; otherwise the existing alignment is retained.
#' @param y_vjust Finite numeric scalar. Vertical justification for Y-axis text.
#'   Can be set without supplying `y`.
#'   Default \code{NULL}: automatic alignment follows the left or right axis side
#'   when `y` is supplied; otherwise the existing alignment is retained.
#' @param size Non-negative finite numeric scalar. Text size in points for both
#'   axes, or [ggplot2::rel()] relative to the parent axis text size.
#'   Default \code{NULL} (no change).
#' @param color One valid R color or numeric palette index for both axes.
#'   `NA` makes text transparent. Default \code{NULL} (no change).
#' @param face Character. Font face (\code{"plain"}, \code{"bold"},
#'   \code{"italic"}, \code{"oblique"}, \code{"bold.italic"}). Default \code{NULL}
#'   (no change).
#' @param ... Additional arguments passed to [ggplot2::theme()], applied after
#'   the generated formatting. Explicit axis text fields in these arguments
#'   take precedence; side-specific fields take precedence over their parent.
#'
#' @details Data plots are edited recursively within nested patchworks and lists.
#'   Layouts, annotations, list names and freed alignment are retained. Spacers,
#'   guide areas, fixed wrapped graphics and inset overlays are not edited.
#'   Styling also updates explicitly styled axis sides and radial text elements.
#'   Explicitly blank side elements are retained.
#'   Guide-local themes and rotation settings are updated without modifying the
#'   original guides or their other settings. With justification alone, an
#'   existing guide rotation is retained.
#'   Guide formatting retains text classes inherited from the plot theme.
#'   Existing text element classes, including rich text elements, are retained.
#'   Text inherited from the global theme is retained unless a complete plot
#'   theme overrides it.
#'   Automatic Cartesian alignment follows each rendered axis side and treats
#'   full turns periodically. Explicit justification takes precedence.
#'   Justification values may lie outside the usual 0--1 interval.
#'   When every formatting argument is `NULL` and `...` is empty, the validated
#'   input object is returned unchanged without evaluating plot data.
#'
#' @return Same type as input.
#'
#' @examples
#' library(ggplot2)
#' dat <- data.frame(
#'   category = factor(rep(c("Alpha", "Beta", "Gamma"), each = 3)),
#'   value = c(2, 3, 4, 4, 5, 6, 1, 2, 3)
#' )
#' p <- ggplot(dat, aes(category, value)) + geom_boxplot()
#'
#' # Rotate X-axis 45 degrees (like Seurat::RotatedAxis())
#' fmt_axisText(p, x = 45)
#'
#' # Rotate X-axis 90 degrees (vertical)
#' fmt_axisText(p, x = 90)
#'
#' # Rotate both axes
#' fmt_axisText(p, x = 45, y = -30)
#'
#' # With custom size and bold
#' fmt_axisText(p, x = 45, size = 10, face = "bold")
#'
#' # Adjust justification while retaining the existing angle
#' fmt_axisText(p, x_hjust = 0.2)
#'
#' # Preserve a nested layout and named list
#' nested <- patchwork::wrap_plots(p, p, nrow = 1)
#' fmt_axisText(list(main = nested, detail = p), x = 45)
#'
#' @md
#' @export
#' @family plot formatting
fmt_axisText <- function(plot,
                     x = NULL,
                     y = NULL,
                     x_hjust = NULL,
                     x_vjust = NULL,
                     y_hjust = NULL,
                     y_vjust = NULL,
                     size = NULL,
                     color = NULL,
                     face = NULL,
                     ...) {

  values <- list(x = x, y = y, x_hjust = x_hjust, x_vjust = x_vjust,
                   y_hjust = y_hjust, y_vjust = y_vjust, size = size)
  dots <- list(...)
  if (all(vapply(values, is.null, logical(1))) && is.null(color) &&
      is.null(face) && !length(dots)) {
    .to_plot_list(plot)
    return(plot)
  }
  for (name in names(values)) {
    value <- values[[name]]
    if (!is.null(value) && (!is.numeric(value) || length(value) != 1L ||
        (is.object(value) && !(name == "size" && inherits(value, "rel"))) ||
        !is.null(dim(value)) || !is.finite(value))) {
      stop(sprintf("`%s` must be NULL or a finite numeric scalar.", name), call. = FALSE)
    }
  }
  if (!is.null(size) && size < 0) {
    stop("`size` must be non-negative.", call. = FALSE)
  }
  if (!is.null(color) && (!(is.character(color) || is.numeric(color) ||
      identical(color, NA)) || length(color) != 1L || !is.null(dim(color)) ||
      (is.numeric(color) && !is.na(color) && !is.finite(color)) ||
      !tryCatch({ grDevices::col2rgb(color); TRUE }, error = function(e) FALSE,
                  warning = function(w) FALSE))) {
    stop("`color` must be NULL or one valid R color, palette index or NA.", call. = FALSE)
  }
  if (!is.null(face) && (!is.character(face) || length(face) != 1L ||
      !is.null(dim(face)) || is.na(face) ||
      !face %in% c("plain", "bold", "italic", "oblique", "bold.italic"))) {
    stop("`face` must be NULL or one of plain, bold, italic, oblique or bold.italic.",
         call. = FALSE)
  }

  # ---- Auto-compute hjust/vjust for rotated text ----
  auto_just <- function(angle, hjust, vjust, side = "bottom") {
    if (is.null(angle) || (!is.null(hjust) && !is.null(vjust))) {
      return(list(hjust = hjust, vjust = vjust))
    }
    radians <- (angle %% 360) * pi / 180
    sine <- sin(radians)
    cosine <- cos(radians)
    sine <- if (abs(sine) < 1e-12) 0 else sign(sine)
    cosine <- if (abs(cosine) < 1e-12) 0 else sign(cosine)
    defaults <- switch(side,
      bottom = c(0.5 + 0.5 * sine, 0.5 + 0.5 * cosine),
      top = c(0.5 - 0.5 * sine, 0.5 - 0.5 * cosine),
      left = c(0.5 + 0.5 * cosine, 0.5 - 0.5 * sine),
      right = c(0.5 - 0.5 * cosine, 0.5 + 0.5 * sine))
    if (is.null(hjust)) hjust <- defaults[1L]
    if (is.null(vjust)) vjust <- defaults[2L]
    list(hjust = hjust, vjust = vjust)
  }

  # ---- Build X-axis text theme ----
  x_args <- list()
  if (!is.null(x) || !is.null(x_hjust) || !is.null(x_vjust) ||
      !is.null(size) || !is.null(color) || !is.null(face)) {
    x_just <- auto_just(x, x_hjust, x_vjust, "bottom")
    if (!is.null(x))     x_args$angle <- x
    if (!is.null(x_just$hjust)) x_args$hjust <- x_just$hjust
    if (!is.null(x_just$vjust)) x_args$vjust <- x_just$vjust
    if (!is.null(size))  x_args$size  <- size
    if (!is.null(color)) x_args$colour <- color
    if (!is.null(face))  x_args$face  <- face
  }

  # ---- Build Y-axis text theme ----
  y_args <- list()
  if (!is.null(y) || !is.null(y_hjust) || !is.null(y_vjust) ||
      !is.null(size) || !is.null(color) || !is.null(face)) {
    y_just <- auto_just(y, y_hjust, y_vjust, "left")
    if (!is.null(y))     y_args$angle <- y
    if (!is.null(y_just$hjust)) y_args$hjust <- y_just$hjust
    if (!is.null(y_just$vjust)) y_args$vjust <- y_just$vjust
    if (!is.null(size))  y_args$size  <- size
    if (!is.null(color)) y_args$colour <- color
    if (!is.null(face))  y_args$face  <- face
  }

  # ---- Combine + extra ... ----
  extra <- if (length(dots)) do.call(ggplot2::theme, dots) else NULL
  axes <- c(if (length(x_args)) "x", if (length(y_args)) "y")
  element_names <- if (length(axes)) names(ggplot2::get_element_tree())
  targets <- stats::setNames(lapply(axes, function(axis) {
    sides <- if (axis == "x") c("bottom", "top") else c("left", "right")
    parent <- paste0("axis.text.", axis)
    side_elements <- paste0(parent, ".", sides)
    elements <- c(parent, side_elements,
                  paste0("axis.text.", if (axis == "x") "theta" else "r"))
    physical_side <- stats::setNames(c(sides[1L], sides, sides[1L]), elements)
    list(parent = parent, elements = intersect(elements, element_names),
         side_elements = side_elements, physical_side = physical_side)
  }), axes)
  axis_justification <- function(axis, angle) {
    target <- targets[[axis]]
    sides <- unique(unname(target$physical_side[target$elements]))
    stats::setNames(lapply(sides, function(side) {
      auto_just(angle, if (axis == "x") x_hjust else y_hjust,
                if (axis == "x") x_vjust else y_vjust, side)
    }), sides)
  }
  default_justification <- stats::setNames(lapply(axes, function(axis) {
    axis_justification(axis, if (axis == "x") x_args$angle else y_args$angle)
  }), axes)
  text_theme_for <- function(theme, axes = c("x", "y"), guide_angle = NULL) {
    if (!is.null(extra)) theme <- theme + extra
    args <- list()
    for (axis in axes) {
      fields <- if (axis == "x") x_args else y_args
      if (!length(fields)) next
      if (!is.null(guide_angle)) fields$angle <- guide_angle
      target <- targets[[axis]]
      parent <- target$parent
      side_elements <- target$side_elements
      justification <- if (is.null(guide_angle)) default_justification[[axis]] else
        axis_justification(axis, guide_angle)
      for (name in target$elements) {
        element <- theme[[name]]
        side <- target$physical_side[[name]]
        if (is.null(element) && name != parent &&
            (is.null(fields$angle) || !(name %in% side_elements) ||
             inherits(theme[[parent]], "element_blank"))) next
        if (inherits(element, "element_blank")) {
          args[[name]] <- element
          next
        }
        if (is.null(element)) {
          if (inherits(ggplot2::calc_element(name, theme), "element_blank")) next
          inherited <- theme[[parent]]
          element <- if (inherits(inherited, "element_text")) inherited else ggplot2::element_text()
          if (inherits(element$size, "rel")) element$size <- ggplot2::rel(1)
        }
        element_fields <- fields
        if (inherits(fields$size, "rel") && name != parent) {
          element_fields$size <- ggplot2::rel(1)
        }
        just <- justification[[side]]
        if (!is.null(just$hjust)) element_fields$hjust <- just$hjust
        if (!is.null(just$vjust)) element_fields$vjust <- just$vjust
        if (name != parent && inherits(extra[[parent]], "element_text")) {
          for (field in names(element_fields)) {
            value <- extra[[parent]][[field]]
            if (!is.null(value)) {
              element_fields[[field]] <- if (field == "size" && inherits(value, "rel"))
                ggplot2::rel(1) else value
            }
          }
        }
        for (field in names(element_fields)) element[[field]] <- element_fields[[field]]
        args[[name]] <- element
      }
    }
    output <- do.call(ggplot2::theme, args)
    if (is.null(extra)) output else output + extra
  }
  format_guide <- function(guide, axis, plot_theme) {
    if (!inherits(guide, "GuideAxis")) return(guide)
    fields <- if (axis == "x") x_args else y_args
    params <- guide$params
    reset_angle <- any(c("angle", "hjust", "vjust") %in% names(fields)) &&
      !is.null(params$angle) && !inherits(params$angle, "waiver")
    if (is.null(params$theme) && !reset_angle) return(guide)
    angle <- if (reset_angle && is.null(fields$angle)) params$angle else NULL
    theme <- if (is.null(params$theme)) ggplot2::theme() else params$theme
    params$theme <- theme + text_theme_for(plot_theme + theme,
                                           axes = axis, guide_angle = angle)
    if (reset_angle) params$angle <- NULL
    if (identical(params, guide$params)) return(guide)
    do.call(ggplot2::ggproto, list(NULL, guide, params = params), envir = baseenv())
  }

  # ---- Apply to plots ----
  info <- .to_plot_list(plot, recurse = TRUE)
  global_theme <- if (length(axes)) ggplot2::theme_get()
  previous_theme <- text_theme <- NULL
  info$plots <- lapply(info$plots, function(p) {
    if (!length(axes)) return(p + extra)
    if (is.null(text_theme) || !identical(previous_theme, p$theme)) {
      previous_theme <<- p$theme
      text_theme <<- text_theme_for(global_theme + p$theme)
    }
    p <- p + text_theme
    radial <- inherits(p$coordinates, "CoordRadial")
    guide_axes <- if (radial) c(x = "theta", y = "r")[axes] else
      stats::setNames(axes, axes)
    if (inherits(p$guides, "Guides")) {
      guides <- p$guides$guides
      for (axis in axes) {
        for (name in intersect(c(guide_axes[[axis]], paste0(guide_axes[[axis]], ".sec")),
                                names(guides))) {
          guides[[name]] <- format_guide(guides[[name]], axis, p$theme)
        }
      }
      if (!identical(guides, p$guides$guides)) {
        p$guides <- do.call(ggplot2::ggproto, list(NULL, p$guides, guides = guides),
                            envir = baseenv())
      }
    }
    scale_axes <- if (radial) c(x = p$coordinates$theta, y = p$coordinates$r)[axes] else
      if (inherits(p$coordinates, "CoordFlip")) c(x = "y", y = "x")[axes] else guide_axes
    scales <- lapply(p$scales$scales, function(scale) {
      selected <- axes[scale_axes %in% scale$aesthetics]
      if (!length(selected)) return(scale)
      axis <- selected[1L]
      guide <- format_guide(scale$guide, axis, p$theme)
      secondary <- scale$secondary.axis
      secondary_guide <- if (!is.null(secondary))
        format_guide(secondary$guide, axis, p$theme) else NULL
      if (identical(guide, scale$guide) &&
          identical(secondary_guide, if (!is.null(secondary)) secondary$guide else NULL)) {
        return(scale)
      }
      if (!is.null(secondary) && !identical(secondary_guide, secondary$guide)) {
        secondary <- do.call(ggplot2::ggproto, list(NULL, secondary, guide = secondary_guide),
                             envir = baseenv())
      }
      do.call(ggplot2::ggproto, list(NULL, scale, guide = guide, secondary.axis = secondary),
              envir = baseenv())
    })
    if (length(scales) && !identical(scales, p$scales$scales)) {
      p$scales <- do.call(ggplot2::ggproto, list(NULL, p$scales, scales = scales),
                          envir = baseenv())
    }
    p
  })
  .from_plot_list(info$plots, info$is_patchwork, info$is_single, pw_orig = info$pw_orig,
                  recurse = TRUE)
}

# ---- fmt_axisTile ----

#' Color discrete axis tiles or text labels
#'
#' Insert colored tiles at the discrete axis or color its text labels.
#' Colors are matched to trained scale values, independently of displayed
#' labels. Scale order, selected breaks, dropped levels and missing categories
#' are respected. Data and statistics are evaluated only when the plot is built.
#' Two modes are available:
#' \itemize{
#'   \item \code{"tile"} (default) — draw a colored strip between the
#'     axis line and labels using the axis guide. Axis titles are retained.
#'   \item \code{"text"} — color individual axis labels without vectorized
#'     theme elements or a background tile.
#' }
#'
#' Only Cartesian coordinates, including \code{coord_flip()}, are supported.
#' Continuous axes and disabled axis guides retain their displayed appearance.
#' Other guide kinds are left unchanged; coloring adapts \code{GuideAxis} objects
#' and the default \code{"axis"} guide.
#' Tile positions follow each panel's trained scale and expansion, including
#' free facets. Existing guide settings, axis titles and scale labels are retained.
#' With panel sizes fixed through \code{theme(panel.widths, panel.heights)}, the
#' strip keeps its fraction of the fixed panel size.
#' Rich-text axis elements retain their class, markup and layout properties.
#' In patchworks, color strips are collected together with matching axis guides.
#' Editable leaves in nested patchworks and named lists are formatted while
#' layouts, annotations, fixed graphics and inset overlays are preserved.
#' Repeated calls update the formatting and can switch between modes.
#' Subsequent calls to \code{\link[=fmt_axis]{fmt_axis()}} or
#' \code{\link[=fmt_axisText]{fmt_axisText()}} can hide or restyle the guides.
#'
#' @param plot A ggplot, patchwork, or list of ggplot objects.
#' @param colors Named character vector of colors, where names match the
#'   discrete axis levels (e.g. \code{c(setosa = "red", virginica = "blue")}).
#'   Required; names must be unique and non-empty. Missing colors use
#'   \code{"grey70"} in tile mode and \code{text_color}, or the plot's axis
#'   text colour when it is \code{NULL}, in text mode. Drawing
#'   the plot warns once when no name matches the axis values, except on an
#'   axis with free facet scales, where a panel may show none of them.
#' @param mode \code{"tile"} (default) or \code{"text"}.
#' @param axis Physical axis to apply to: \code{"x"} (horizontal, default) or
#'   \code{"y"} (vertical), including after \code{coord_flip()}.
#' @param tile_height Positive finite numeric. Relative height of the tile strip when
#'   \code{axis = "x"}, as a fraction of the main panel height. Default 0.06.
#' @param tile_width Positive finite numeric. Relative width of the tile strip when
#'   \code{axis = "y"}, as a fraction of the main panel width. Default 0.06.
#' @param tile_border Color of tile borders. Default \code{"white"}.
#' @param tile_border_width Non-negative finite line width of tile borders. Default 0.2.
#' @param text_size Positive finite size of the axis text labels in points.
#'   Default \code{NULL} keeps the plot's axis text size.
#' @param text_face Font face name or number from 1 to 5. Default \code{NULL}
#'   keeps the plot's font face.
#' @param text_angle Rotation angle of the axis text labels; justification
#'   follows the axis side. Default \code{NULL} keeps the existing angle,
#'   including one set by \code{guide_axis(angle = )}.
#' @param text_color Color of tile-mode labels and of text-mode labels without
#'   a matching color. Default \code{NULL} keeps the plot's axis text colour.
#' @param show_text Logical. Show text labels below/beside tiles?
#'   Default \code{TRUE}. Set \code{FALSE} to hide labels in either mode.
#'
#' @return Same type as input (ggplot, patchwork, or list) in both modes, with
#'   layouts, annotations and list names retained. Empty-data and disabled-guide
#'   plots are unchanged.
#'
#' @examples
#' library(ggplot2)
#' dat <- data.frame(
#'   category = factor(rep(c("A", "B", "C"), each = 4)),
#'   value = c(2, 3, 4, 5, 4, 5, 7, 8, 1, 2, 3, 4)
#' )
#' cols <- c(A = "#E64B35", B = "#4DBBD5", C = "#00A087")
#' p <- ggplot(dat, aes(category, value)) + geom_boxplot()
#'
#' # Tile mode: color strip between the axis and its labels
#' fmt_axisTile(p, colors = cols)
#'
#' # Rotate the labels; justification follows the axis side
#' fmt_axisTile(p, colors = cols, text_angle = 45)
#'
#' # Tile mode: no text labels, color-only strip
#' fmt_axisTile(p, colors = cols, show_text = FALSE)
#'
#' # Text mode: colored axis labels (no tiles)
#' fmt_axisTile(p, colors = cols, mode = "text")
#'
#' # Y-axis tiles
#' p2 <- ggplot(dat, aes(value, category)) + geom_boxplot()
#' fmt_axisTile(p2, colors = cols, axis = "y")
#'
#' # Match colors to scale values rather than their display labels
#' p3 <- p + scale_x_discrete(limits = c("C", "B", "A"),
#'                          labels = c(C = "Gamma", B = "Beta", A = "Alpha"))
#' fmt_axisTile(p3, colors = cols)
#'
#' # Select the physical vertical axis after flipping
#' fmt_axisTile(p + coord_flip(), colors = cols, axis = "y")
#'
#' @export
#' @family plot formatting
fmt_axisTile <- function(plot,
                         colors,
                         mode = c("tile", "text"),
                         axis = c("x", "y"),
                         tile_height = 0.06,
                         tile_width = 0.06,
                         tile_border = "white",
                         tile_border_width = 0.2,
                         text_size = NULL,
                         text_face = NULL,
                         text_angle = NULL,
                         text_color = NULL,
                         show_text = TRUE) {

  if (!requireNamespace("patchwork", quietly = TRUE))
    cli::cli_abort("Package {.pkg patchwork} is required for fmt_axisTile().")

  mode <- match.arg(mode)
  axis <- match.arg(axis)

  if (!is.character(colors) || !is.null(dim(colors)) || !length(colors) || is.null(names(colors)) ||
      anyNA(names(colors)) || any(!nzchar(trimws(names(colors)))) ||
      anyDuplicated(names(colors))) {
    cli::cli_abort("{.arg colors} must be a non-empty character vector with unique, non-empty names.")
  }
  colour_args <- list(colors = colors, tile_border = tile_border, text_color = text_color)
  for (arg in names(colour_args)) {
    value <- colour_args[[arg]]
    if (arg == "text_color" && is.null(value)) next
    if (arg != "colors" && (!is.null(dim(value)) || length(value) != 1L ||
        !(is.character(value) || identical(value, NA)))) {
      cli::cli_abort("{.arg {arg}} must be one valid R colour or NA.")
    }
    if (arg == "colors" && length(value) > 1024L && !is.object(value) &&
        ._pr_shared_encoding(value) && .pal_use_unique(value)) {
      value <- unique(value)
    }
    tryCatch(grDevices::col2rgb(value, alpha = TRUE), error = function(e) {
      cli::cli_abort("{.arg {arg}} must contain valid R colours.", parent = e)
    })
  }
  numeric_args <- list(tile_height = tile_height, tile_width = tile_width,
                       tile_border_width = tile_border_width, text_size = text_size,
                       text_angle = text_angle)
  for (arg in names(numeric_args)) {
    value <- numeric_args[[arg]]
    if (arg %in% c("text_size", "text_angle") && is.null(value)) next
    positive <- arg %in% c("tile_height", "tile_width", "text_size")
    if (length(value) != 1L || !is.numeric(value) || is.complex(value) ||
        is.object(value) || !is.null(dim(value)) || !is.finite(value) ||
        (arg != "text_angle" && if (positive) value <= 0 else value < 0)) {
      cli::cli_abort("{.arg {arg}} must be one finite numeric value{if (positive) ' greater than zero' else if (arg != 'text_angle') ' at least zero' else ''}.")
    }
  }
  if (length(show_text) != 1L || !is.logical(show_text) || !is.null(dim(show_text)) || is.na(show_text)) {
    cli::cli_abort("{.arg show_text} must be TRUE or FALSE.")
  }
  if (!is.null(text_face) && (length(text_face) != 1L || !is.null(dim(text_face)) || is.na(text_face) ||
      !(is.character(text_face) && text_face %in% c("plain", "bold", "italic", "bold.italic", "symbol") ||
        is.numeric(text_face) && !is.object(text_face) && !is.complex(text_face) && text_face %in% 1:5))) {
    cli::cli_abort("{.arg text_face} must be one valid font face name or number from 1 to 5.")
  }

  info <- .to_plot_list(plot, recurse = TRUE)
  base_theme <- NULL
  last_plot_theme <- last_guide_theme <- baseline <- NULL
  baseline_fields <- c("axis.text", "axis.ticks", "axis.text.x", "axis.text.y",
    "axis.ticks.x", "axis.ticks.y", paste0("axis.text.", c("x.top", "x.bottom", "y.left", "y.right")),
    paste0("axis.ticks.", c("x.top", "x.bottom", "y.left", "y.right")))
  format_one <- function(p) {
    if (!inherits(p$coordinates, "CoordCartesian")) {
      cli::cli_abort("fmt_axisTile() supports Cartesian coordinates only, including coord_flip().")
    }
    if (is.data.frame(p$data) && nrow(p$data) == 0L) {
      empty <- if (!length(p$layers)) .plot_source_columns_only(p$mapping, names(p$data)) else
        all(vapply(p$layers, function(layer) {
          layer_data <- layer$data
          if (is.null(layer_data) || inherits(layer_data, "waiver")) layer_data <- p$data
          is.data.frame(layer_data) && nrow(layer_data) == 0L &&
            .plot_source_columns_only(.legend_layer_mapping(layer, p$mapping), names(layer_data))
        }, logical(1L)))
      if (empty) return(p)
    }
    original <- p$guides$guides[[axis]]
    scale_axis <- if (inherits(p$coordinates, "CoordFlip")) {
      if (axis == "x") "y" else "x"
    } else axis
    scale <- p$scales$get_scales(scale_axis)
    if (is.null(original) && !is.null(scale)) {
      original <- scale$guide
      if (is.null(original)) return(p)
    }
    if (!inherits(original, "GuideAxis")) {
      if (is.null(original) || inherits(original, "waiver") || identical(unname(original), "axis")) {
        original <- ggplot2::guide_axis()
      } else return(p)
    }
    if (is.null(base_theme)) base_theme <<- ggplot2::theme_get()
    plot_theme <- p$theme
    guide_theme <- original$params$theme
    if (is.null(baseline) || !identical(plot_theme, last_plot_theme) ||
        !identical(guide_theme, last_guide_theme)) {
      baseline <<- as.list(base_theme + plot_theme + guide_theme)[baseline_fields]
      last_plot_theme <<- plot_theme
      last_guide_theme <<- guide_theme
    }
    settings <- list(
      colors = colors, mode = mode, tile_height = tile_height, tile_width = tile_width,
      tile_border = tile_border, tile_border_width = tile_border_width,
      text_size = text_size, text_face = text_face, text_angle = text_angle,
      text_color = text_color, show_text = show_text,
      theme = baseline, axis = axis,
      # A free-scale panel may hold none of the colored values.
      check_names = !isTRUE(p$facet$params$free[[scale_axis]])
    )
    replacing <- inherits(original, "AxisTileGuide")
    if (replacing) {
      if (identical(settings, original$params$axis_tile) &&
          (mode == "text" || inherits(p$facet, "AxisTileFacet"))) return(p)
      parent <- original$axis_tile_parent
      params <- original$params
      params$axis_tile <- NULL
      original <- if (identical(params, parent$params)) parent else
        do.call(ggplot2::ggproto, list(NULL, parent, params = params), envir = baseenv())
    }
    guide <- .axis_tile_guide(original, settings)
    guides <- p$guides
    parent <- if (replacing && is.function(guides$super)) guides$super() else NULL
    if (!is.null(parent) && identical(class(guides), class(parent)) &&
        identical(setdiff(ls(guides, all.names = TRUE, sorted = FALSE), "super"), "guides")) {
      configured <- guides$guides
      configured[[axis]] <- guide
      p$guides <- do.call(ggplot2::ggproto, list(NULL, parent, guides = configured), envir = baseenv())
    } else p <- p + do.call(ggplot2::guides, stats::setNames(list(guide), axis))
    facet <- p$facet
    if (inherits(facet, "AxisTileFacet")) facet <- facet$axis_tile_parent
    needs_tile_facet <- mode == "tile"
    if (!needs_tile_facet) {
      for (candidate in p$guides$guides) {
        if (inherits(candidate, "AxisTileGuide") &&
            identical(candidate$params$axis_tile$mode, "tile")) {
          needs_tile_facet <- TRUE
          break
        }
      }
    }
    if (needs_tile_facet) facet <- .axis_tile_facet(facet)
    p$facet <- facet
    p
  }
  info$plots <- lapply(info$plots, format_one)
  .from_plot_list(info$plots, info$is_patchwork, info$is_single,
                  pw_orig = info$pw_orig, recurse = TRUE)
}

#' Adapt an axis guide to color trained discrete categories
#' @noRd
.axis_tile_guide <- function(parent, settings) {
  params <- parent$params
  params$axis_tile <- settings
  warned <- FALSE
  ggplot2::ggproto("AxisTileGuide", parent,
    axis_tile_parent = parent,
    params = params,
    hashables = c(parent$hashables, rlang::exprs(axis_tile)),
    extract_key = function(scale, aesthetic, ...) {
      key <- parent$extract_key(scale, aesthetic, ...)
      if ((settings$mode == "text" && !settings$check_names) || !scale$is_discrete()) return(key)
      values <- scale$get_limits()
      if (!warned && settings$check_names && length(values)) {
        labels <- if (is.character(values) && !is.object(values)) values else as.character(values)
        if (!any(names(settings$colors) %in% labels)) {
          warned <<- TRUE
          cli::cli_warn(c("No names in {.arg colors} match the {settings$axis}-axis values.",
                          i = "Axis values: {.val {labels}}."))
        }
      }
      if (settings$mode == "text" || !length(values)) return(key)
      positions <- scale$map(values)
      full <- data.frame(.value = values, .fmt_lower = positions - 0.5,
                           .fmt_upper = positions + 0.5)
      full[[aesthetic]] <- positions
      if (is.null(key)) {
        full$.label <- NA_character_
        full$.fmt_label <- FALSE
        full$.fmt_break_at <- NA_integer_
      } else {
        aligned <- is.character(values) && is.character(key$.value) && !is.object(key$.value) &&
          identical(values, as.vector(key$.value)) &&
          (isFALSE(is.unsorted(values, strictly = TRUE)) || !anyDuplicated(values))
        index <- if (aligned) seq_along(values) else match(values, key$.value)
        full$.label <- if (aligned) key$.label else key$.label[index]
        full$.fmt_label <- if (aligned) TRUE else !is.na(index)
        full$.fmt_break_at <- index
      }
      full
    },
    extract_decor = function(scale, aesthetic, position, key, ...) {
      if (!is.null(key$.fmt_label) && !all(key$.fmt_label)) {
        key <- key[key$.fmt_label, , drop = FALSE]
      }
      parent$extract_decor(scale = scale, aesthetic = aesthetic, position = position, key = key, ...)
    },
    extract_params = function(scale, params, ...) {
      params <- parent$extract_params(scale, params, ...)
      params$fmt_discrete <- scale$is_discrete()
      params
    },
    transform = function(params, coord, panel_params) {
      original <- params
      tiled <- isTRUE(params$fmt_discrete) && settings$mode == "tile"
      fields <- c(".fmt_lower", ".fmt_upper")
      axis <- params$aesthetic
      flipped <- inherits(coord, "CoordFlip")
      coord_class <- if (flipped) ggplot2::CoordFlip else ggplot2::CoordCartesian
      batched <- tiled && length(axis) == 1L && axis %in% c("x", "y") &&
        length(params$position) == 1L && params$position %in% c("left", "right", "top", "bottom") &&
        !is.null(params$key) && nrow(params$key) > 0L && all(fields %in% names(params$key)) &&
        !any(c("xmin", "xmax", "ymin", "ymax") %in% names(params$key)) &&
        identical(environment(parent$transform)[["f"]], environment(ggplot2::GuideAxis$transform)[["f"]]) &&
        identical(environment(coord$transform)[["f"]], environment(coord_class$transform)[["f"]])
      if (batched) params$key[paste0(axis, c("min", "max"))] <- params$key[fields]
      params <- parent$transform(params, coord, panel_params)
      if (!isTRUE(params$fmt_discrete) || settings$mode != "tile") return(params)
      display_axis <- if (params$position %in% c("left", "right")) "y" else "x"
      if (batched) {
        mapped_axis <- if (flipped) if (axis == "x") "y" else "x" else axis
        columns <- paste0(mapped_axis, c("min", "max"))
        params$key[fields] <- if (display_axis == mapped_axis) params$key[columns] else
          rep(list(params$key[[display_axis]]), 2L)
        params$key[columns] <- NULL
        return(params)
      }
      for (field in fields) {
        bounds <- original
        bounds$key[[original$aesthetic]] <- original$key[[field]]
        bounds <- parent$transform(bounds, coord, panel_params)
        params$key[[field]] <- bounds$key[[display_axis]]
      }
      params
    },
    draw = function(self, theme, position = NULL, direction = NULL, params = self$params) {
      if (!isTRUE(params$fmt_discrete)) {
        return(parent$draw(theme, position, direction, params))
      }
      ggplot2::ggproto_parent(parent, self)$draw(theme, position, direction, params)
    },
    override_elements = function(params, elements, theme) {
      if (!is.null(settings$text_angle)) params$angle <- settings$text_angle
      elements <- parent$override_elements(params, elements, theme)
      active <- theme
      baseline <- settings$theme
      if (!is.null(params$theme)) active <- active + params$theme
      axis <- if (params$vertical) "y" else "x"
      if (settings$mode == "tile" && inherits(elements$ticks, "element_blank")) {
        tick_names <- c("axis.ticks", paste0("axis.ticks.", axis),
                          paste0("axis.ticks.", axis, ".", params$position))
        elements$fmt_hide_tiles <- any(vapply(tick_names, function(name) {
          !identical(active[[name]], baseline[[name]])
        }, logical(1)))
      }
      if (settings$show_text) {
        text <- elements$text
        if (!inherits(text, "element_text")) text <- ggplot2::element_text()
        # NULL settings keep the plot's own axis text style.
        styles <- c(colour = "text_color", size = "text_size", face = "text_face",
                    angle = "text_angle")
        for (field in names(styles)) {
          value <- settings[[styles[[field]]]]
          if (!is.null(value)) text[[field]] <- value
        }
        text$inherit.blank <- FALSE
        text_names <- c("axis.text", paste0("axis.text.", axis),
                          paste0("axis.text.", axis, ".", params$position))
        blank_changed <- FALSE
        for (name in text_names) {
          updated <- active[[name]]
          previous <- baseline[[name]]
          if (identical(updated, previous)) next
          if (inherits(updated, "element_blank")) blank_changed <- TRUE
          if (!inherits(updated, "element_text")) next
          for (field in c("colour", "size", "face", "angle", "hjust", "vjust")) {
            value <- updated[[field]]
            old <- if (inherits(previous, "element_text")) previous[[field]] else NULL
            if (!is.null(value) && !identical(value, old)) {
              if (field == "size" && inherits(value, "rel")) value <- elements$text$size
              text[[field]] <- value
              if (field == "colour") elements$fmt_colour_override <- TRUE
            }
          }
        }
        inherited <- elements$text
        if (blank_changed && inherits(inherited, "element_blank")) {
          text <- inherited
        } else if (inherits(inherited, "element_blank")) {
          inherited <- ggplot2::calc_element("axis.text", ggplot2::theme_gray())
        }
        elements$text <- ggplot2::merge_element(text, inherited)
      } else elements$text <- ggplot2::element_blank()
      if (settings$mode == "tile") {
        no_ticks <- grid::unit(0, "cm")
        elements$major_length <- no_ticks
        elements$minor_length <- no_ticks
      }
      elements
    },
    build_ticks = function(key, elements, params, ...) {
      if (settings$mode != "tile") return(parent$build_ticks(key, elements, params, ...))
      if (isTRUE(elements$fmt_hide_tiles)) return(grid::nullGrob())
      lower <- key$.fmt_lower
      upper <- key$.fmt_upper
      ordered <- length(lower) >= 128L && isTRUE(all(lower <= upper))
      low <- pmax(0, if (ordered) lower else pmin(lower, upper))
      high <- pmin(1, if (ordered) upper else pmax(lower, upper))
      keep <- is.finite(low) & is.finite(high) & high > low
      if (!any(keep)) return(grid::nullGrob())
      values <- key$.value
      if (!all(keep)) {
        low <- low[keep]
        high <- high[keep]
        values <- values[keep]
      }
      fill <- if (identical(values, names(settings$colors))) unname(settings$colors) else
        unname(settings$colors[if (is.character(values)) values else as.character(values)])
      if (anyNA(fill)) fill[is.na(fill)] <- "grey70"
      position <- (low + high) / 2
      width <- high - low
      tile <- grid::rectGrob(
        x = if (params$vertical) 0.5 else position,
        y = if (params$vertical) position else 0.5,
        width = if (params$vertical) 1 else width,
        height = if (params$vertical) width else 1,
        default.units = "npc", name = "axis-color-tiles",
        gp = grid::gpar(fill = fill, col = settings$tile_border,
                        lwd = settings$tile_border_width * 72.27 / 25.4)
      )
      attr(tile, "axis_tile") <- list(vertical = params$vertical, position = params$position,
        fraction = if (params$vertical) settings$tile_width else settings$tile_height)
      tile
    },
    build_labels = function(key, elements, params) {
      if (settings$mode == "tile") {
        break_at <- key$.fmt_break_at
        if (is.null(break_at)) {
          label_rows <- key$.fmt_label
          if (is.null(label_rows) || !isTRUE(all(label_rows))) {
            key <- key[label_rows, , drop = FALSE]
          }
        } else if (anyNA(break_at) || is.unsorted(break_at)) {
          key <- key[order(break_at, na.last = NA), , drop = FALSE]
        }
      }
      labels <- parent$build_labels(key, elements, params)
      if (settings$mode != "text" || !settings$show_text || !nrow(key) ||
          !inherits(elements$text, "element_text") ||
          isTRUE(elements$fmt_colour_override)) return(labels)
      fill <- unname(settings$colors[as.character(key$.value)])
      if (anyNA(fill)) fill[is.na(fill)] <- settings$text_color %||% elements$text$colour
      index_at <- function(positions) {
        index <- match(positions, key[[params$aes]])
        for (i in which(is.na(index))) {
          index[i] <- which.min(abs(key[[params$aes]] - positions[i]))
        }
        index
      }
      color_labels <- function(g, index = NULL) {
        if (inherits(g, "richtext_grob")) {
          for (i in seq_along(g$children)) {
            child <- g$children[[i]]
            position <- as.numeric(if (params$vertical) child$y else child$x)
            g$children[[i]] <- color_labels(child, index_at(position))
          }
          return(g)
        }
        if (inherits(g, "text")) {
          if (is.null(index)) index <- index_at(as.numeric(if (params$vertical) g$y else g$x))
          g$gp$col <- fill[index]
        }
        for (i in seq_along(g$children)) g$children[[i]] <- color_labels(g$children[[i]], index)
        g
      }
      lapply(labels, color_labels)
    }
  )
}

#' Attach axis-guide tiles using the panel's relative dimensions
#' @noRd
.axis_tile_facet <- function(parent) {
  ggplot2::ggproto("AxisTileFacet", parent,
    axis_tile_parent = parent,
    draw_panels = function(...) {
      table <- parent$draw_panels(...)
      strips <- list()
      for (i in grep("^axis-[bltr]", table$layout$name)) {
        tile <- NULL
        remove_tile <- function(g) {
          if (identical(g$name, "axis-color-tiles")) {
            tile <<- g
            return(grid::nullGrob())
          }
          if (inherits(g, "gtable")) {
            g$grobs <- lapply(g$grobs, remove_tile)
          } else {
            for (j in seq_along(g$children)) g$children[[j]] <- remove_tile(g$children[[j]])
          }
          g
        }
        axis <- remove_tile(table$grobs[[i]])
        if (is.null(tile)) next
        settings <- attr(tile, "axis_tile")
        lines <- which(vapply(axis$children, inherits, logical(1), "polyline"))
        strip <- if (length(lines)) {
          do.call(grid::grobTree, c(list(tile), as.list(axis$children[lines])))
        } else tile
        for (j in lines) axis$children[[j]] <- grid::nullGrob()
        slot <- paste0("axis-tile-slot-", i, "-", axis$name)
        handle <- grid::grob(children = grid::gList(strip), name = slot, cl = "axis_tile_strip")
        axis <- grid::addGrob(axis, handle)
        table$grobs[[i]] <- axis
        proxy <- ggplot2::zeroGrob()
        proxy$vp <- grid::viewport(name = slot)
        strips[[length(strips) + 1L]] <- list(index = i, grob = proxy, settings = settings)
      }
      panels <- grep("^panel", table$layout$name)
      for (vertical in c(FALSE, TRUE)) {
        selected <- which(vapply(strips, function(s) identical(s$settings$vertical, vertical), logical(1)))
        if (!length(selected)) next
        positions <- vapply(strips[selected], function(s) {
          cell <- table$layout[s$index, ]
          if (vertical) {
            if (s$settings$position == "left") cell$r else cell$l - 1L
          } else if (s$settings$position == "top") cell$b else cell$t - 1L
        }, numeric(1))
        for (position in sort(unique(positions), decreasing = TRUE)) {
          group <- selected[positions == position]
          first <- strips[[group[1L]]]
          cell <- table$layout[first$index, ]
          candidates <- if (vertical) {
            panels[table$layout$t[panels] <= cell$t & table$layout$b[panels] >= cell$b]
          } else panels[table$layout$l[panels] <= cell$l & table$layout$r[panels] >= cell$r]
          distances <- if (vertical) abs(table$layout$l[candidates] - cell$l) else
            abs(table$layout$t[candidates] - cell$t)
          panel <- candidates[which.min(distances)]
          size <- first$settings$fraction * if (vertical) {
            table$widths[table$layout$l[panel]]
          } else table$heights[table$layout$t[panel]]
          table <- if (vertical) gtable::gtable_add_cols(table, size, pos = position) else
            gtable::gtable_add_rows(table, size, pos = position)
          for (j in group) {
            strip <- strips[[j]]
            cell <- table$layout[strip$index, ]
            table <- gtable::gtable_add_grob(table, strip$grob,
              t = if (vertical) cell$t else position + 1L,
              b = if (vertical) cell$b else position + 1L,
              l = if (vertical) position + 1L else cell$l,
              r = if (vertical) position + 1L else cell$r,
              # Include strips in the panel extent so patchwork retains null units.
              clip = "off", z = -Inf,
              name = paste0("panel-axis-tile-", substr(strip$settings$position, 1, 1)))
          }
        }
      }
      table
    },
    # Pinned panel sizes (theme panel.widths / panel.heights, ggplot2 4.0)
    # are applied to every "panel" cell: the tiles leave that set, and once
    # the panels are absolute each tile keeps its fraction of the nearest one.
    set_panel_size = function(table, theme) {
      tiles <- grep("^panel-axis-tile-", table$layout$name)
      if (!length(tiles)) return(parent$set_panel_size(table, theme))
      names <- table$layout$name[tiles]
      before <- list(widths = table$widths, heights = table$heights)
      table$layout$name[tiles] <- sub("^panel-", "", names)
      table <- parent$set_panel_size(table, theme)
      table$layout$name[tiles] <- names
      panels <- setdiff(grep("^panel", table$layout$name), tiles)
      for (i in tiles) {
        cell <- table$layout[i, ]
        vertical <- grepl("-[lr]$", cell$name)
        candidates <- if (vertical) {
          panels[table$layout$t[panels] <= cell$b & table$layout$b[panels] >= cell$t]
        } else panels[table$layout$l[panels] <= cell$r & table$layout$r[panels] >= cell$l]
        if (!length(candidates)) next
        at <- if (vertical) table$layout$l[candidates] else table$layout$t[candidates]
        panel <- at[which.min(abs(at - if (vertical) cell$l else cell$t))]
        side <- if (vertical) "widths" else "heights"
        slot <- if (vertical) cell$l else cell$t
        if (grid::unitType(table[[side]][panel]) == "null" ||
            grid::unitType(before[[side]][slot]) != "null") next
        table[[side]][slot] <- as.numeric(before[[side]][slot]) /
          as.numeric(before[[side]][panel]) * table[[side]][panel]
      }
      table
    }
  )
}

#' Draw a collected axis strip in its panel-relative viewport
#' @noRd
#' @importFrom grid drawDetails
#' @export
drawDetails.axis_tile_strip <- function(x, recording) {
  saved <- grid::current.vpPath()
  on.exit(grid::seekViewport(saved, recording = FALSE))
  parts <- strsplit(as.character(saved), "::", fixed = TRUE)[[1L]]
  axis <- utils::tail(grep("^axis-[bltr]([.-]|$)", parts), 1L)
  if (length(axis) && axis > 1L) {
    grid::upViewport(length(parts) - axis + 1L, recording = FALSE)
    grid::downViewport(x$name, strict = FALSE, recording = FALSE)
  } else {
    grid::seekViewport(x$name, recording = FALSE)
  }
  grid::grid.draw(x$children[[1]], recording = FALSE)
}

# ---- fmt_com ----

#' Add pairwise statistical comparisons
#'
#' Uses \code{ggpubr::geom_pwc} to overlay significance brackets.
#' Comparisons follow displayed x-axis order and use observed groups in each
#' panel. Custom groups without observations are rejected; pairs absent from
#' an individual facet panel are skipped.
#'
#' @param plot A ggplot, nested patchwork, or list of ggplots/patchworks.
#'   Layouts, annotations and list names are retained. Spacers, guide areas,
#'   insets and frozen wrapped graphics are left unchanged.
#' @param com_method Comparison method: \code{"con"} (consecutive), \code{"all"}
#'   (all pairs), or a non-empty list of length-2 category-value vectors.
#'   Pairs must contain distinct observed values; reversed duplicate pairs
#'   are rejected. Values select categories rather than numeric axis indices.
#' @param label.y Numeric bracket positions in original y-data units, before
#'   scale transformation. A scalar sets the first bracket; a vector sets
#'   individual positions in comparison-family order. Custom vectors follow
#'   \code{com_method} order within each mapped subset; automatic vectors follow
#'   displayed global pairs, appending extra sparse-panel pairs. Numeric references
#'   on free x scales instead follow unique panel pairs in panel order within
#'   each mapped subset. Filtering a panel retains the matching entries.
#'   Default \code{NULL} uses automatic positions.
#' @param label.y.prop Numeric proportion (0-1) of each panel's transformed
#'   y-axis data range for the first bracket. E.g., \code{0.9} is 90\% along
#'   the displayed range, including log scales and free-y facets. Ignored when
#'   \code{label.y} is provided. Explicit positions have no default nudge;
#'   \code{bracket.nudge.y} in \code{...} adds an optional offset.
#' @param label A ggpubr result column or glue template, such as
#'   \code{"p.signif"}, \code{"p.adj.signif"}, \code{"p.adj.format"}, or
#'   \code{"\{p.format\}\{p.signif\}"}. The default displays raw P-value stars;
#'   select an adjusted label to display multiplicity-adjusted results.
#' @param tip.length Fraction of panel height for tips: a scalar, one value per
#'   comparison, or two values per comparison in left/right order. Default \code{0.025}.
#' @param step.increase Vertical step as a fraction of panel height: a scalar
#'   or one value per comparison. Default \code{0.05}. Not added to explicit position vectors.
#' @param size Line width of the brackets. Default \code{0.8}.
#' @param ... Named arguments passed to \code{ggpubr::geom_pwc}, overriding
#'   formatting defaults. \code{method.args} may contain test options such as
#'   \code{paired} or \code{alternative}; select pairs with \code{com_method},
#'   not \code{method.args$comparisons}. Paired tests retain original observation
#'   order and jointly omit incomplete pairs. Original group sizes must match
#'   for order-based pairing. Supply \code{method.args = list(paired = TRUE,
#'   id = "subject")} to match a data column independently within each pair;
#'   IDs must be non-missing and unique within each comparison group/subset.
#'   One-sided custom pairs test the first group against the second. Reference
#'   comparisons test the reference against the other group; automatic pairs
#'   use the original mapped group order for direction, independently of axis
#'   display order.
#'   By default, inherited trajectory grouping is ignored and x groups are
#'   compared. Set \code{group.by = "x.var"} to compare mapped groups within
#'   each x value, or \code{group.by = "legend.var"} to compare x values within
#'   each mapped group. An explicit \code{mapping = aes(group = ...)} also
#'   enables grouped comparisons. \code{com_method} selects the corresponding
#'   comparison variable, with consecutive pairs resolved within each subset.
#'   When \code{ref.group} is supplied, it selects reference comparisons instead
#'   of automatic consecutive/all pairs; it cannot be combined with a custom
#'   \code{com_method} list. Names and displayed ranks are accepted. Numeric ranks
#'   must select an observed group in at least one panel; empty or out-of-range
#'   ranks are rejected before drawing. X-axis ranks are panel-local with free
#'   x scales. \code{ref.group = "all"} compares each group against the pooled
#'   observations.
#'   Dunn, Tukey and Games-Howell methods compute their full comparison family
#'   before display filtering, retaining that family's adjustment. Methods
#'   returning only adjusted P values use adjusted significance stars.
#'
#' @details A categorical x axis and numeric y outcome are required. Statistical
#' data and mapping can be supplied explicitly through \code{...}; otherwise a
#' complete plot-level source is used, then an unambiguous layer-level source.
#' Multiple different layer sources require explicit \code{data} and
#' \code{mapping}. Statistical data must be a data frame; callbacks and
#' after-stat mappings are not supported. SPSS user-missing codes in mapped
#' variables are treated as \code{NA} before transformations of data columns or
#' environment vectors. Missing comparison/subset groups are omitted, including
#' ordinary \code{NA} groups; rows with missing outcomes retain their positions
#' for paired-test alignment. Original facet values are preserved. Missing
#' panel-specific pairs are skipped.
#' The backend evaluates tests on the layer data during plot building;
#' scale transformations and scale limits affect the observations it receives.
#'
#' @return Same type as input.
#'
#' @examples
#' library(ggplot2)
#' p <- ggplot(iris, aes(Species, Sepal.Length)) + geom_boxplot()
#'
#' # Consecutive comparisons (default)
#' fmt_com(p)
#'
#' # All pairwise comparisons
#' fmt_com(p, com_method = "all")
#'
#' # Custom comparisons
#' fmt_com(p, com_method = list(c("setosa", "virginica"), c("setosa", "versicolor")))
#'
#' # Show p-value instead of stars
#' fmt_com(p, label = "p.format")
#'
#' # Show both p-value and stars
#' fmt_com(p, label = "{p.format}{p.signif}")
#'
#' # Display adjusted significance stars
#' fmt_com(p, label = "p.adj.signif", p.adjust.method = "bonferroni")
#'
#' # Adjust bracket y-position (absolute y-axis value, not proportion)
#' fmt_com(p, label.y = 8)
#' fmt_com(p + scale_y_log10(), label.y = 8)
#'
#' @export
#' @family plot formatting
fmt_com <- function(plot,
                    com_method = "con",
                    label.y = NULL,
                    label.y.prop = NULL,
                    label = c("p.signif", "{p.format}{p.signif}", "p.format"),
                    tip.length = 0.025,
                    step.increase = 0.05,
                    size = 0.8,
                    ...) {
  if (missing(label)) label <- label[1L]
  if (!is.character(label) || !is.null(dim(label)) || length(label) != 1L || is.na(label) || !nzchar(label))
    cli::cli_abort("label must be a single non-empty result column or template.")
  dots <- list(...)
  if (length(dots) && (is.null(names(dots)) || any(!nzchar(names(dots))) ||
                       anyDuplicated(names(dots))))
    cli::cli_abort("Arguments in ... must have unique, non-empty names.")
  if (!is.null(dots$method.args) && (!is.list(dots$method.args) ||
      is.object(dots$method.args) || !is.null(dim(dots$method.args)) ||
      (length(dots$method.args) && (is.null(names(dots$method.args)) ||
       anyNA(names(dots$method.args)) || any(!nzchar(names(dots$method.args))) ||
       anyDuplicated(names(dots$method.args))))))
    cli::cli_abort("method.args must be a list with unique, non-empty option names.")
  if (!is.null(dots$method.args$comparisons))
    cli::cli_abort("Select comparisons with com_method, not method.args$comparisons.")
  flags <- list(paired = dots$method.args$paired, inherit.aes = dots$inherit.aes)
  for (arg in names(flags)) {
    value <- flags[[arg]]
    if (!is.null(value) && (!is.logical(value) || !is.null(dim(value)) ||
        length(value) != 1L || is.na(value)))
      cli::cli_abort("{.arg {arg}} must be TRUE or FALSE.")
  }
  paired <- isTRUE(dots$method.args$paired) || identical(dots$method, "sign_test")
  pair_id <- dots$method.args$id
  if (!is.null(pair_id) && (!paired || !is.character(pair_id) || !is.null(dim(pair_id)) || length(pair_id) != 1L ||
      is.na(pair_id) || !nzchar(pair_id)))
    cli::cli_abort("method.args$id must name a subject column for a paired test.")
  ref_group <- if (is.null(dots$ref.group)) dots$method.args$ref.group else dots$ref.group
  if (!is.null(dots$ref.group) && !is.null(dots$method.args$ref.group) &&
      !identical(dots$ref.group, dots$method.args$ref.group))
    cli::cli_abort("Set ref.group only once, in ... or method.args.")
  if (!is.null(ref_group)) {
    valid_ref <- length(ref_group) == 1L && is.null(dim(ref_group)) && !anyNA(ref_group) &&
      (is.character(ref_group) ||
       (is.numeric(ref_group) && !is.object(ref_group) && is.finite(ref_group) &&
        ref_group >= 1 && ref_group == floor(ref_group)))
    if (!valid_ref) cli::cli_abort("ref.group must be a group name, a positive integer rank, or 'all'.")
    if (is.list(com_method)) cli::cli_abort("Use ref.group or a custom com_method list, not both.")
    dots$ref.group <- ref_group
    dots$method.args$ref.group <- NULL
  }
  ref_all <- !is.null(ref_group) && ref_group %in% c("all", ".all.")
  if ("y.position" %in% names(dots))
    cli::cli_abort("Set bracket positions with label.y, not y.position.")
  if (!is.null(dots$mapping) && !inherits(dots$mapping, "uneval"))
    cli::cli_abort("mapping must be created with ggplot2::aes().")
  if (!is.null(dots$group.by) && (!is.character(dots$group.by) || !is.null(dim(dots$group.by)) ||
      length(dots$group.by) != 1L || is.na(dots$group.by) ||
      !dots$group.by %in% c("x.var", "legend.var")))
    cli::cli_abort("group.by must be 'x.var' or 'legend.var'.")

  check_numeric <- function(value, name, lower = -Inf, upper = Inf, scalar = FALSE) {
    if (!is.null(value) && (!is.numeric(value) || is.object(value) ||
        !is.null(dim(value)) || !length(value) || (scalar && length(value) != 1L) ||
        any(!is.finite(value)) || any(value < lower | value > upper)))
      cli::cli_abort("{name} must contain finite numeric values in [{lower}, {upper}]{if (scalar) ' with length one' else ''}.")
  }
  check_numeric(label.y, "label.y")
  check_numeric(label.y.prop, "label.y.prop", 0, 1, TRUE)
  check_numeric(tip.length, "tip.length", 0, 1)
  check_numeric(step.increase, "step.increase", 0)
  check_numeric(size, "size", 0, scalar = TRUE)
  check_numeric(dots$bracket.nudge.y, "bracket.nudge.y")
  if (is.list(com_method) && (!length(com_method) ||
      !all(vapply(com_method, function(pair) {
        (is.character(pair) || is.numeric(pair)) && !is.complex(pair) &&
          is.null(dim(pair)) && length(pair) == 2L && !anyNA(pair) &&
          all(nzchar(as.character(pair))) && length(unique(pair)) == 2L
      }, logical(1))) || anyDuplicated(lapply(com_method, function(pair) sort(as.character(pair))))))
    cli::cli_abort("com_method must contain distinct, non-missing pairs without duplicates.")

  merge_mapping <- function(base, replacement) {
    for (name in names(replacement)) base[[name]] <- replacement[[name]]
    base
  }

  get_comparisons <- function(values, n, cm, compare_group) {
    x_data <- if (compare_group) values$group else values$x
    if (is.null(x_data)) cli::cli_abort("Cannot resolve x variable from plot mapping.")
    axis_data <- values$x
    if (!is.factor(axis_data) && !is.character(axis_data) && !is.logical(axis_data))
      cli::cli_abort("The x comparison axis must be categorical; use factor() for numeric categories.")
    y_data <- values$y
    if (!is.numeric(y_data) || is.complex(y_data) || !.has_finite_plot_values(y_data))
      cli::cli_abort("The y comparison variable must contain finite numeric observations.")
    if (!length(x_data) %in% c(1L, n) || !length(y_data) %in% c(1L, n))
      cli::cli_abort("Comparison mappings must have length one or match the statistical data rows.")
    native_factor <- is.null(dim(x_data)) &&
      (identical(class(x_data), "factor") || identical(class(x_data), c("ordered", "factor")))
    if (length(x_data) != n || (!native_factor && !is.null(attributes(x_data)))) {
      x_data <- rep(x_data, length.out = n)
    }
    if (length(y_data) != n || !is.null(attributes(y_data))) y_data <- rep(y_data, length.out = n)
    ordinary_factor <- identical(class(x_data), "factor") ||
      identical(class(x_data), c("ordered", "factor"))
    keys <- if (ordinary_factor) as.integer(x_data) else x_data
    complete_x <- !is.object(keys) && !anyNA(keys)
    complete_y <- length(y_data) && !is.object(y_data) &&
      is.finite(min(y_data)) && is.finite(max(y_data))
    if (!complete_x || !complete_y) {
      available <- if (complete_x) is.finite(y_data) else if (complete_y) !is.na(x_data) else
        !is.na(x_data) & is.finite(y_data)
      keys <- if (ordinary_factor) keys[available] else x_data[available]
    }
    observed <- if (ordinary_factor) {
      labels <- levels(x_data)
      pair <- length(keys) >= 1024L && length(labels) == 2L &&
        (isTRUE(keys[[1L]] != keys[[length(keys)]]) ||
         isTRUE(min(keys) == 1L && max(keys) == 2L))
      labels[if (pair) c(keys[[1L]], 3L - keys[[1L]]) else unique(keys)]
    } else unique(as.character(keys))
    if (length(observed) < 2L)
      cli::cli_abort("Comparisons require at least two observed groups with finite outcomes.")
    if (is.character(ref_group) && !ref_all && !ref_group %in% observed)
      cli::cli_abort("The ref.group has no observed comparison values.")

    if (is.list(cm)) {
      all_grps <- unique(unlist(cm))
      if (!all(all_grps %in% observed))
        cli::cli_abort("Some groups in com_method have no observed comparison values.")
      return(lapply(cm, as.character))
    }
    if (!is.character(cm) || length(cm) != 1L || !cm %in% c("con", "all"))
      cli::cli_abort("com_method must be 'con', 'all', or a list.")
    cm
  }

  grouped <- !is.null(dots$group.by) || !is.null(dots$mapping$group)
  comparison_group <- function(mapping) {
    dots$mapping$group %||% mapping$group %||% mapping$fill %||% mapping$colour
  }
  fmt_com_one <- function(p) {
    source_data <- if (is.null(dots$data)) p$data else dots$data
    if (!is.null(dots$data) && !is.data.frame(dots$data))
      cli::cli_abort("Statistical data must be an explicit data.frame; data callbacks are not supported.")
    source_mapping <- if (isFALSE(dots$inherit.aes)) ggplot2::aes() else p$mapping
    source_mapping <- merge_mapping(source_mapping, dots$mapping)
    absent_column <- function(mapping, data) {
      expr <- rlang::get_expr(mapping)
      if (is.symbol(expr)) {
        name <- as.character(expr)
        return(!name %in% names(data) &&
          !exists(name, envir = rlang::get_env(mapping, default = emptyenv()), inherits = TRUE))
      }
      if (!is.call(expr) || length(expr) != 3L || !identical(expr[[2L]], quote(.data)))
        return(FALSE)
      name <- if (identical(expr[[1L]], quote(`$`)) && is.symbol(expr[[3L]])) {
        as.character(expr[[3L]])
      } else if (identical(expr[[1L]], quote(`[[`)) && rlang::is_string(expr[[3L]])) expr[[3L]]
      length(name) && !name %in% names(data)
    }
    missing_axis <- function(mapping, data) {
      absent_column(mapping$x, data) || absent_column(mapping$y, data)
    }
    use_layer_data <- is.null(dots$data) && is.data.frame(source_data) &&
      (nrow(source_data) == 0L || missing_axis(source_mapping, source_data))
    if (is.null(source_mapping$x) || is.null(source_mapping$y) ||
        !is.data.frame(source_data) || use_layer_data) {
      first <- NULL
      for (existing in p$layers) {
        fixed_axes <- intersect(c("x", "y"), names(existing$aes_params))
        if (any(vapply(fixed_axes, function(axis) is.null(dots$mapping[[axis]]), logical(1)))) next
        mapping <- if (isTRUE(existing$inherit.aes)) p$mapping else ggplot2::aes()
        mapping <- merge_mapping(merge_mapping(mapping, existing$mapping), dots$mapping)
        data <- if (!is.null(dots$data)) dots$data else existing$data
        if (is.null(data) || inherits(data, "waiver")) data <- p$data
        if (is.null(mapping$x) || is.null(mapping$y) || !is.data.frame(data) ||
            (use_layer_data && (nrow(data) == 0L || missing_axis(mapping, data)))) next
        if (is.null(first)) {
          first <- list(data = data, mapping = mapping)
          first_group <- if (grouped) comparison_group(mapping)
        } else if (!identical(data, first$data) ||
                   !identical(mapping$x, first$mapping$x) ||
                   !identical(mapping$y, first$mapping$y) ||
                   (grouped && !identical(comparison_group(mapping), first_group))) {
          cli::cli_abort("Statistical layer sources are ambiguous; supply data and mapping explicitly.")
        }
      }
      if (is.null(first))
        cli::cli_abort("Supply a data.frame and resolvable x/y mapping for statistical comparisons.")
      source_data <- first$data
      source_mapping <- first$mapping
    }
    group_quo <- if (grouped) comparison_group(source_mapping)
    if (grouped && is.null(group_quo))
      cli::cli_abort("Grouped comparisons require a group, fill or colour mapping.")
    spss_columns <- vapply(source_data, inherits, logical(1), "haven_labelled_spss")
    zap_spss <- function(value) {
      if (!inherits(value, "haven_labelled_spss")) return(value)
      if (!requireNamespace("haven", quietly = TRUE))
        cli::cli_abort("Interpreting SPSS user-missing values requires package {.pkg haven}.")
      haven::zap_missing(value)
    }
    mapped_data <- source_data
    for (column in names(mapped_data)[spss_columns])
      mapped_data[[column]] <- zap_spss(mapped_data[[column]])
    spss_env <- FALSE
    clean_binding <- function(name, env) {
      if (!exists(name, envir = parent.env(env), inherits = TRUE)) return(invisible(NULL))
      value <- get(name, envir = parent.env(env), inherits = TRUE)
      if (inherits(value, "haven_labelled_spss")) {
        value <- zap_spss(value)
      } else if (is.data.frame(value)) {
        columns <- vapply(value, inherits, logical(1), "haven_labelled_spss")
        if (!any(columns)) return(invisible(NULL))
        for (column in names(value)[columns]) value[[column]] <- zap_spss(value[[column]])
      } else return(invisible(NULL))
      env[[name]] <- value
      spss_env <<- TRUE
    }
    clean_expr <- function(expr, env) {
      if (rlang::is_quosure(expr)) return(clean_quosure(expr))
      if (inherits(expr, "haven_labelled_spss")) {
        spss_env <<- TRUE
        return(zap_spss(expr))
      }
      if (rlang::is_symbol(expr)) {
        name <- rlang::as_string(expr)
        if (!name %in% c(".data", ".env", names(mapped_data))) clean_binding(name, env)
        return(expr)
      }
      if (!is.call(expr)) return(expr)
      if (rlang::is_call(expr, c("$", "@"))) {
        if (rlang::is_symbol(expr[[2L]], ".env")) {
          clean_binding(rlang::as_string(expr[[3L]]), env)
        } else expr[[2L]] <- clean_expr(expr[[2L]], env)
        return(expr)
      }
      if (rlang::is_call(expr, "[[") && rlang::is_symbol(expr[[2L]], ".env")) {
        name <- rlang::eval_tidy(expr[[3L]], data = mapped_data, env = parent.env(env))
        if (rlang::is_string(name)) clean_binding(name, env)
        return(expr)
      }
      if (is.call(expr[[1L]])) expr[[1L]] <- clean_expr(expr[[1L]], env)
      for (i in seq_along(expr)[-1L]) {
        if (!rlang::is_missing(expr[[i]])) expr[[i]] <- clean_expr(expr[[i]], env)
      }
      expr
    }
    clean_quosure <- function(quo) {
      if (!rlang::is_quosure(quo)) return(quo)
      expr <- rlang::get_expr(quo)
      if (is.symbol(expr) && as.character(expr) %in% names(mapped_data)) return(quo)
      env <- rlang::child_env(rlang::get_env(quo))
      rlang::new_quosure(clean_expr(expr, env), env)
    }
    stat_mapping <- list(x = source_mapping$x, y = source_mapping$y)
    if (grouped) stat_mapping$group <- group_quo
    mapped_values <- lapply(stat_mapping, function(quo) {
      tryCatch(rlang::eval_tidy(clean_quosure(quo), data = mapped_data),
        error = function(e) cli::cli_abort("Cannot resolve the comparison mapping.", parent = e))
    })
    missing_groups <- anyNA(mapped_values$x) || (grouped && anyNA(mapped_values$group))
    if (any(spss_columns) || spss_env || missing_groups ||
        any(vapply(mapped_values, inherits, logical(1), "haven_labelled_spss"))) {
      for (name in names(mapped_values)) {
        value <- zap_spss(mapped_values[[name]])
        if (!length(value) %in% c(1L, nrow(source_data)))
          cli::cli_abort("Comparison mappings must have length one or match the statistical data rows.")
        # Preserve raw facet columns while mapping normalized statistical values.
        column <- utils::tail(make.unique(c(names(source_data), paste0(".fmt_com_", name))), 1L)
        mapped_values[[name]] <- rep(value, length.out = nrow(source_data))
        source_data[[column]] <- mapped_values[[name]]
        quo <- rlang::new_quosure(rlang::sym(column), rlang::base_env())
        if (name == "group") group_quo <- quo else source_mapping[[name]] <- quo
      }
      keep <- !is.na(mapped_values$x)
      if (grouped) keep <- keep & !is.na(mapped_values$group)
      if (any(!keep)) {
        source_data <- source_data[keep, , drop = FALSE]
        mapped_values <- lapply(mapped_values, function(value) value[keep])
      }
    }
    compare_group <- grouped && !identical(dots$group.by, "legend.var")
    comparisons <- get_comparisons(mapped_values, nrow(source_data), com_method, compare_group)
    group_labels <- if (grouped) levels(.cat_axis_factor(mapped_values$group)) else NULL
    if (is.numeric(ref_group)) {
      if (compare_group) {
        reference <- group_labels[ref_group]
        outcomes <- mapped_values$y
        observed <- as.character(rep(mapped_values$group, length.out = nrow(source_data))[
          is.finite(rep(outcomes, length.out = nrow(source_data)))])
        valid_rank <- !is.na(reference) && reference %in% observed
      } else {
        reference_mapping <- ggplot2::aes()
        reference_mapping$x <- source_mapping$x
        reference_mapping$y <- source_mapping$y
        if (grouped) reference_mapping$group <- group_quo
        reference_plot <- p + ggplot2::geom_blank(
          data = source_data, mapping = reference_mapping, inherit.aes = FALSE, na.rm = TRUE)
        reference_build <- ggplot2::ggplot_build(reference_plot)
        reference_data <- reference_build$data[[length(reference_build$data)]]
        valid_rank <- any(!is.na(reference_data$x) & is.finite(reference_data$y) &
                            reference_data$x == ref_group)
      }
      if (!valid_rank)
        cli::cli_abort("ref.group rank must select an observed comparison group in at least one panel.")
    }
    comparison_order <- if (compare_group) group_labels else
      levels(.cat_axis_factor(mapped_values$x))
    if (!is.null(label.y)) {
      y_scale <- p$scales$get_scales("y")
      if (!is.null(y_scale) && any(!is.finite(suppressWarnings(y_scale$transform(label.y)))))
        cli::cli_abort("label.y must lie within the y transformation's domain.")
    }
    layout_controls <- list(y = label.y, step = step.increase, tip = tip.length, nudge = dots$bracket.nudge.y)
    vector_layout <- any(lengths(layout_controls) > 1L)
    facets <- if (paired || vector_layout) c(p$facet$params$facets, p$facet$params$rows, p$facet$params$cols)
    facet_values <- NULL
    if (length(facets)) {
      mask <- .facet_layer_mask(source_data, .facet_possible_columns(p, facets))
      facet_values <- Filter(Negate(is.null), lapply(facets, function(facet) {
        expr <- rlang::get_expr(facet)
        if (is.symbol(expr)) return(source_data[[as.character(expr)]])
        tryCatch(rlang::eval_tidy(facet, data = mask),
                 utilsr_missing_facet_column = function(e) NULL)
      }))
    }
    layout_keys <- character()
    pair_key <- function(a, b, context = "") {
      values <- c(context, sort(c(a, b)))
      paste0(nchar(values), ":", values, collapse = "")
    }
    if (vector_layout) {
      n <- nrow(source_data)
      full_length <- function(value) {
        if (length(value) == n && is.null(attributes(value))) value else rep(value, length.out = n)
      }
      axis_values <- full_length(mapped_values$x)
      group_values <- if (grouped) full_length(mapped_values$group)
      finite <- is.finite(full_length(mapped_values$y))
      axis_scale <- p$scales$get_scales("x")
      axis_scale <- if (is.null(axis_scale)) ggplot2::scale_x_discrete() else axis_scale$clone()
      axis_scale$train(axis_values)
      axis_order <- as.character(axis_scale$get_limits())
      panel_reference <- is.numeric(ref_group) && !compare_group && isTRUE(p$facet$params$free$x)
      if (is.numeric(ref_group) && !compare_group && !panel_reference)
        axis_order <- as.character(reference_build$layout$panel_scales_x[[1L]]$get_limits())
      layout_order <- if (compare_group) group_labels else axis_order
      context <- if (grouped) as.character(if (compare_group) axis_values else group_values)
      contexts <- if (!grouped) "" else if (compare_group) axis_order else group_labels
      values <- as.character(if (compare_group) group_values else axis_values)
      add_pairs <- function(value, subset, declared = FALSE, pair_order = layout_order) {
        available <- pair_order[!is.na(pair_order) & pair_order %in% value]
        reference <- if (is.numeric(ref_group)) pair_order[ref_group] else ref_group
        pairs <- if (ref_all) {
          lapply(available, function(value) c(value, value))
        } else if (!is.null(reference)) {
          if (!declared && !reference %in% available) return(invisible(NULL))
          lapply(setdiff(available, reference), function(value) c(reference, value))
        } else if (is.list(comparisons)) {
          if (declared) comparisons else Filter(function(pair) all(pair %in% available), comparisons)
        } else if (length(available) < 2L) list() else
          if (comparisons == "con") Map(c, utils::head(available, -1L), utils::tail(available, -1L)) else
          utils::combn(available, 2L, simplify = FALSE)
        keys <- vapply(pairs, function(pair) pair_key(pair[1L], pair[2L], subset), character(1))
        layout_keys <<- unique(c(layout_keys, keys))
      }
      if (panel_reference) {
        # Numeric ranks select reference categories within each trained panel.
        panel_layout <- reference_build$layout$layout
        valid_rows <- which(!is.na(reference_data$x) & is.finite(reference_data$y))
        panel_rows <- split(valid_rows, reference_data$PANEL[valid_rows])
        x_scales <- reference_build$layout$panel_scales_x
        pair_orders <- vector("list", length(x_scales))
        group_ids <- if (grouped) match(contexts, group_labels)
        for (j in seq_along(contexts)) {
          for (i in seq_len(nrow(panel_layout))) {
            rows <- panel_rows[[as.character(panel_layout$PANEL[i])]]
            if (grouped) rows <- rows[reference_data$group[rows] == group_ids[[j]]]
            if (!length(rows)) next
            scale_id <- panel_layout$SCALE_X[[i]]
            pair_order <- pair_orders[[scale_id]]
            if (is.null(pair_order)) {
              pair_order <- as.character(x_scales[[scale_id]]$get_limits())
              pair_orders[[scale_id]] <- pair_order
            }
            add_pairs(pair_order[as.integer(reference_data$x[rows])], contexts[[j]], pair_order = pair_order)
          }
        }
      } else {
        panels <- if (length(facet_values)) do.call(interaction,
          c(lapply(facet_values, function(value) factor(vctrs::vec_group_id(rep(value, length.out = n)), exclude = NULL)), list(drop = TRUE)))
        context_rows <- if (grouped) {
          context_id <- match(context, contexts)
          observed <- which(finite & !is.na(context) & !is.na(context_id))
          split(observed, structure(context_id[observed],
            levels = as.character(seq_along(contexts)), class = "factor"))
        } else list(which(finite))
        for (i in seq_along(contexts)) {
          rows <- context_rows[[i]]
          if (!length(rows)) next
          subset <- contexts[[i]]
          add_pairs(values[rows], subset, declared = is.list(comparisons))
          if (!is.null(panels)) {
            for (panel in unique(panels[rows])) add_pairs(values[rows[panels[rows] == panel]], subset)
          }
        }
      }
      count <- length(layout_keys)
      for (name in c("y", "step", "nudge")) {
        if (length(layout_controls[[name]]) > 1L && length(layout_controls[[name]]) != count)
          cli::cli_abort("{switch(name, y = 'label.y', step = 'step.increase', nudge = 'bracket.nudge.y')} must have length one or {count}, the comparison-family size.")
      }
      if (!length(tip.length) %in% c(1L, count, 2L * count))
        cli::cli_abort("tip.length must have length one, {count}, or {2L * count}.")
    }
    if (paired) {
      if (ref_all) cli::cli_abort("Paired tests cannot use a pooled ref.group; select two groups.")
      comparison_values <- rep(if (compare_group) mapped_values$group else mapped_values$x,
                               length.out = nrow(source_data))
      strata <- facet_values
      if (grouped) strata <- c(strata, list(if (compare_group) mapped_values$x else mapped_values$group))
      strata_key <- if (length(strata)) do.call(interaction,
        c(lapply(strata, function(value) {
          if (!is.null(attributes(value)) || length(value) != nrow(source_data))
            value <- rep(value, length.out = nrow(source_data))
          factor(vctrs::vec_group_id(value), exclude = NULL)
        }),
          list(drop = TRUE))) else factor(rep(1L, nrow(source_data)))
      if (is.null(pair_id)) {
        counts <- split(as.character(comparison_values), strata_key)
        unequal <- vapply(counts, function(values) {
          n <- table(values)
          if (is.list(comparisons)) return(any(vapply(comparisons, function(pair) {
            sizes <- n[match(pair, names(n))]
            all(!is.na(sizes) & sizes > 0L) && sizes[1L] != sizes[2L]
          }, logical(1))))
          observed <- n[n > 0L]
          length(observed) > 1L && min(observed) != max(observed)
        }, logical(1))
        if (any(unequal)) cli::cli_abort("Paired groups have unequal original sizes; supply method.args$id.")
        comparison_codes <- as.integer(factor(comparison_values))
        stratum_codes <- as.integer(strata_key)
        ids <- if (anyNA(comparison_codes) || anyNA(stratum_codes)) {
          stats::ave(seq_len(nrow(source_data)), interaction(factor(comparison_values), strata_key, drop = TRUE), FUN = seq_along)
        } else {
          locations <- vctrs::vec_group_loc(vctrs::new_data_frame(list(
            comparison = comparison_codes, stratum = stratum_codes)))$loc
          result <- integer(nrow(source_data))
          result[unlist(locations, use.names = FALSE)] <- sequence(lengths(locations))
          result
        }
      } else {
        if (!pair_id %in% names(source_data)) cli::cli_abort("method.args$id column is absent from statistical data.")
        ids <- source_data[[pair_id]]
        if (!is.null(dim(ids))) cli::cli_abort("method.args$id must identify a one-dimensional column.")
        if (inherits(ids, "integer64") && !requireNamespace("bit64", quietly = TRUE))
          cli::cli_abort("Interpreting integer64 paired IDs requires package {.pkg bit64}.")
        missing_id <- anyNA(ids)
        ids <- if (!is.object(ids) && is.atomic(ids) && is.null(dim(ids))) {
          as.integer(vctrs::vec_group_id(ids))
        } else match(ids, unique(ids))
        if (missing_id || vctrs::vec_duplicate_any(data.frame(stratum = strata_key, comparison = comparison_values, id = ids)))
          cli::cli_abort("method.args$id must be non-missing and unique within each comparison group/subset.")
      }
      occupied <- c(names(source_data), .plot_facet_columns(p))
      prefix <- ".fmt_com_pair_id"
      id_column <- utils::tail(make.unique(c(occupied, prefix)), 1L)
      facet_envs <- lapply(facets, rlang::get_env, default = emptyenv())
      binding_exists <- function(name) {
        any(vapply(facet_envs, function(env) rlang::env_has(env, name, inherit = TRUE), logical(1)))
      }
      while (binding_exists(id_column)) {
        occupied <- c(occupied, id_column)
        id_column <- utils::tail(make.unique(c(occupied, prefix)), 1L)
      }
      source_data[[id_column]] <- as.numeric(ids)
      source_mapping$.fmt_com_id <- rlang::new_quosure(rlang::sym(id_column), rlang::base_env())
    }
    source_mapping$group <- if (grouped) group_quo else NULL
    geom_args <- list(
        data = source_data,
        mapping = source_mapping,
        method.args = list(),
        symnum.args = list(
          cutpoints = c(0, 0.001, 0.01, 0.05, Inf),
          symbols = c("***", "**", "*", "ns")
        ),
        label = label,
        size = size,
        step.increase = step.increase,
        tip.length = tip.length,
        y.position = label.y,
        fontface = "bold"
      )
    geom_args <- utils::modifyList(geom_args,
      dots[setdiff(names(dots), c("mapping", "data"))], keep.null = TRUE)
    method_name <- if (is.character(geom_args$method))
      gsub(".", "_", geom_args$method, fixed = TRUE) else ""
    full_family <- method_name %in% c("dunn_test", "tukey_hsd", "games_howell_test", "games_howell")
    if (full_family && ref_all)
      cli::cli_abort("This full-family method does not support ref.group = 'all'.")
    if (full_family && paired)
      cli::cli_abort("This full-family method does not support paired comparisons.")
    if (method_name %in% c("tukey_hsd", "games_howell_test", "games_howell")) {
      geom_args$label <- gsub("p.signif", "p.adj.signif", geom_args$label, fixed = TRUE)
    }
    stat_mapping <- geom_args$mapping
    geom_args$mapping <- NULL
    layer <- do.call(ggpubr::geom_pwc, geom_args, envir = baseenv())
    layer$mapping <- stat_mapping
    native_stat <- layer$stat
    environment(pair_key) <- baseenv()
    stat_env <- list2env(list(native_stat = native_stat, grouped = grouped,
      compare_group = compare_group, comparisons = comparisons, group_labels = group_labels,
      comparison_order = comparison_order, ref_group = ref_group, ref_all = ref_all,
      paired = paired, full_family = full_family, method_name = method_name, label.y.prop = label.y.prop,
      dots = list(bracket.nudge.y = dots$bracket.nudge.y), vector_layout = vector_layout,
      layout_keys = layout_keys, pair_key = pair_key, step.increase = step.increase,
      tip.length = tip.length), parent = environment(fmt_com))
    layer$stat <- eval(quote(ggplot2::ggproto(NULL, native_stat,
      optional_aes = unique(c(native_stat$optional_aes, ".fmt_com_id")),
      parameters = function(extra = FALSE) native_stat$parameters(extra),
      compute_panel = function(data, scales, ...) {
        args <- list(...)
        layout_factor <- 1
        y_range <- scales$y$range$range
        if (length(y_range) == 2L && all(is.finite(y_range)) && !is.finite(diff(y_range))) {
          layout_factor <- max(abs(y_range))
          original_y <- scales$y
          normal_y <- original_y$clone()
          normal_y$range$range <- y_range / layout_factor
          normal_y$transform <- function(x) original_y$transform(x) / layout_factor
          scales$y <- normal_y
        }
        if (!is.null(args$y.position)) {
          args$y.position <- scales$y$transform(args$y.position)
        } else if (!is.null(label.y.prop)) {
          y_range <- scales$y$range$range
          args$y.position <- y_range[1] + label.y.prop * diff(y_range)
        }
        if (!is.null(args$y.position) && is.null(dots$bracket.nudge.y)) {
          args$bracket.nudge.y <- 0
        }
        layout_y <- args$y.position
        layout_nudge <- args$bracket.nudge.y
        if (vector_layout) {
          args$y.position <- 0
          args$step.increase <- args$bracket.nudge.y <- 0
          args$tip.length <- c(0, 0)
        }
        limits <- as.character(scales$x$get_limits())
        ref_lookup <- if (compare_group) group_labels else limits
        ref_id <- if (is.null(ref_group) || ref_all) NULL else
          if (is.numeric(ref_group)) as.integer(ref_group) else match(ref_group, ref_lookup)
        if (!is.null(ref_id)) args$ref.group <- ref_id
        available_groups <- function(values, lookup) {
          if (length(values) >= 1024L &&
              (identical(class(values), "factor") || identical(class(values), c("ordered", "factor")))) {
            values <- unique(values)
          }
          codes <- sort(unique(as.numeric(as.character(values))))
          codes[codes %in% which(!is.na(lookup))]
        }
        select_pairs <- function(available, lookup) {
          if (length(available) < 2L) return(list())
          pairs <- if (ref_all) {
            lapply(available, function(value) c(value, value))
          } else if (!is.null(ref_id)) {
            if (!ref_id %in% available) return(list())
            lapply(setdiff(available, ref_id), function(value) c(ref_id, value))
          } else if (is.list(comparisons)) {
            lapply(comparisons, function(pair) match(pair, lookup))
          } else if (comparisons == "con") {
            Map(c, utils::head(available, -1L), utils::tail(available, -1L))
          } else utils::combn(available, 2L, simplify = FALSE)
          Filter(function(pair) all(pair %in% available), pairs)
        }
        keys <- if (!grouped) rep("all", nrow(data)) else
          as.character(if (compare_group) data$x else data$group)
        values <- if (compare_group) data$group else data$x
        lookup <- if (compare_group) group_labels else limits
        eligible <- vapply(split(values, keys), function(value) {
          available <- available_groups(value, lookup)
          if (length(available) < 2L) return(FALSE)
          if (!is.null(ref_id)) return(ref_id %in% available)
          if (ref_all || !is.list(comparisons)) return(TRUE)
          any(vapply(comparisons, function(pair) all(match(pair, lookup) %in% available), logical(1)))
        }, logical(1))
        data <- data[keys %in% names(eligible)[eligible], , drop = FALSE]
        if (!nrow(data)) return(data.frame())
        positions <- sort(unique(as.numeric(data$x)))
        native_method <- args$method
        args$method <- function(data, formula, ...) {
          test_args <- list(...)
          test_details <- NULL
          test_classes <- NULL
          call_method <- function(d, controls) {
            call_args <- c(list(data = d, formula = formula), controls)
            if (!identical(method_name, "t_test")) return(do.call(native_method, call_args))
            outcome <- all.vars(formula)[1L]
            y <- d[[outcome]]
            bounds <- c(min(Inf, y, na.rm = TRUE), max(-Inf, y, na.rm = TRUE))
            magnitude <- max(abs(bounds))
            if (!is.finite(magnitude) || magnitude == 0) return(do.call(native_method, call_args))
            span <- bounds[[2L]] - bounds[[1L]]
            center <- if (is.finite(span) && span > 0 && magnitude / span > 1 / sqrt(.Machine$double.eps)) {
              bounds[[1L]] / 2 + bounds[[2L]] / 2
            } else 0
            unit <- if (magnitude >= sqrt(sqrt(.Machine$double.xmin)) &&
                        magnitude <= sqrt(sqrt(.Machine$double.xmax))) 1 else magnitude
            if (center == 0 && unit == 1) return(do.call(native_method, call_args))
            call_args$data[[outcome]] <- (y - center) / unit
            if (!is.null(controls$mu)) call_args$mu <- controls$mu / unit
            result <- do.call(native_method, call_args)
            for (column in intersect(c("estimate", "estimate1", "estimate2", "conf.low", "conf.high"), names(result))) {
              result[[column]] <- result[[column]] * unit
              if (column %in% c("estimate1", "estimate2")) result[[column]] <- result[[column]] + center
            }
            details <- attr(result, "args")
            if (length(details)) {
              details$data <- d
              details$mu <- controls$mu
              attr(result, "args") <- details
            }
            result
          }
          run_test <- function(d, context = "") {
            variable <- all.vars(formula)[2L]
            lookup <- if (variable == "group") group_labels else limits
            d[[variable]] <- droplevels(factor(d[[variable]]))
            pairs <- select_pairs(available_groups(d[[variable]], lookup), lookup)
            empty <- function() data.frame(group1 = character(), group2 = character(),
              p = numeric(), p.adj = numeric(), n1 = integer(), n2 = integer(), .y. = character())
            if (!length(pairs)) return(empty())
            directional <- !is.null(test_args$alternative) &&
              match.arg(test_args$alternative, c("two.sided", "less", "greater")) != "two.sided"
            if (directional && is.null(ref_group) && !is.list(comparisons))
              pairs <- lapply(pairs, function(pair) pair[order(match(lookup[pair], comparison_order))])
            if (!full_family && !ref_all) test_args$comparisons <- lapply(pairs, as.character)
            if (full_family) test_args$ref.group <- NULL
            constant_error <- function(error) {
              text <- gettext("data are essentially constant", domain = "R-stats")
              grepl(text, conditionMessage(error), fixed = TRUE)
            }
            individual_pairs <- function() {
              pair_args <- test_args
              pair_args$id <- pair_args$comparisons <- NULL
              values <- as.character(d[[variable]])
              parts <- lapply(pairs, function(pair) {
                pair <- as.character(pair)
                rows <- which(values %in% pair)
                part <- d[rows, , drop = FALSE]
                if (paired) {
                  labels <- values[rows]
                  ids <- lapply(pair, function(group) part$.fmt_com_id[labels == group])
                  common <- intersect(ids[[1L]], ids[[2L]])
                  minimum_pairs <- if (identical(method_name, "t_test")) 2L else 1L
                  if (length(common) < minimum_pairs) return(NULL)
                  part <- part[part$.fmt_com_id %in% common, , drop = FALSE]
                  part <- part[order(part[[variable]], part$.fmt_com_id), , drop = FALSE]
                }
                part[[variable]] <- if (directional) factor(as.character(part[[variable]]), levels = pair) else
                  droplevels(part[[variable]])
                if (identical(method_name, "t_test")) {
                  tryCatch(call_method(part, pair_args), error = function(e) {
                    if (constant_error(e)) return(NULL)
                    stop(e)
                  })
                } else call_method(part, pair_args)
              })
              parts <- Filter(Negate(is.null), parts)
              if (!length(parts)) return(NULL)
              details <- attr(parts[[1L]], "args")
              details$data <- d
              details$formula <- formula
              result <- rstatix::adjust_pvalue(dplyr::bind_rows(parts), method = test_args$p.adjust.method)
              attr(result, "args") <- details
              result
            }
            if (paired || (directional && !full_family && !ref_all)) {
              result <- individual_pairs()
            } else if (identical(method_name, "t_test") && !ref_all) {
              result <- tryCatch(call_method(d, test_args), error = function(e) {
                if (!constant_error(e)) stop(e)
                individual_pairs()
              })
            } else result <- call_method(d, test_args)
            if (is.null(result)) return(empty())
            if (full_family) {
              selected <- vapply(pairs, function(pair) paste(sort(as.character(pair)), collapse = ":"), character(1))
              keys <- mapply(function(a, b) paste(sort(c(as.character(a), as.character(b))), collapse = ":"),
                             result$group1, result$group2, USE.NAMES = FALSE)
              result <- result[keys %in% selected, , drop = FALSE]
            }
            if (!"p.adj" %in% names(result) && "p" %in% names(result))
              result <- rstatix::adjust_pvalue(result, method = test_args$p.adjust.method)
            if (vector_layout && nrow(result)) {
              first <- as.character(result$group1)
              first[first %in% c("all", ".all.")] <- as.character(result$group2[first %in% c("all", ".all.")])
              keys <- mapply(function(a, b) pair_key(lookup[as.integer(a)], lookup[as.integer(b)], context),
                             first, as.character(result$group2), USE.NAMES = FALSE)
              result$.fmt_com_layout <- match(keys, layout_keys)
              if (anyNA(result$.fmt_com_layout)) cli::cli_abort("Layout vectors cannot resolve this comparison; supply explicit com_method pairs.")
            }
            test_details <<- attr(result, "args")
            test_classes <<- class(result)
            result
          }
          if (dplyr::is_grouped_df(data)) {
            result <- dplyr::ungroup(dplyr::group_modify(data, function(.x, .y) {
              context <- if (compare_group) limits[as.numeric(as.character(.y$x))] else group_labels[as.numeric(as.character(.y$group))]
              result <- run_test(.x, context)
              if ("x" %in% names(.y)) {
                result$.fmt_com_x <- rep(as.numeric(as.character(.y$x)), nrow(result))
              }
              result
            }))
            test_details$data <- data
            test_details$formula <- formula
            attr(result, "args") <- test_details
            class(result) <- unique(c(test_classes, class(result)))
          } else result <- run_test(data)
          if (!nrow(result)) {
            rlang::abort("No statistical comparisons in this panel.", class = "utilsr_empty_comparison_result")
          }
          result
        }
        if (!grouped) data$group <- data$x
        result <- tryCatch(
          do.call(native_stat$compute_panel, c(list(data = data, scales = scales), args)),
          utilsr_empty_comparison_result = function(e) data.frame())
        if (nrow(result)) {
          if (vector_layout) {
            index <- result$.fmt_com_layout
            pick <- function(value) if (length(value) == 1L) rep(value, nrow(result)) else value[index]
            y_range <- diff(scales$y$range$range)
            y <- if (is.null(layout_y)) rep(scales$y$range$range[2L], nrow(result)) else pick(layout_y)
            y <- y + y_range * pick(layout_nudge)
            if (length(layout_y) <= 1L) y <- y + y_range * pick(step.increase) * (result$bracket.group - 1L)
            tips <- if (length(tip.length) == 2L * length(layout_keys)) {
              list(left = tip.length[2L * index - 1L], right = tip.length[2L * index])
            } else list(left = pick(tip.length), right = pick(tip.length))
            n <- nrow(result) / 3L
            result$y <- y - y_range * tips$left * rep(c(TRUE, FALSE, FALSE), each = n)
            result$yend <- y - y_range * tips$right * rep(c(FALSE, FALSE, TRUE), each = n)
            result$.fmt_com_layout <- NULL
          }
          if (layout_factor != 1) {
            result$y <- result$y * layout_factor
            result$yend <- result$yend * layout_factor
          }
          # Native brackets use dense positions; restore retained scale holes.
          left <- if (compare_group) result$.fmt_com_x else as.numeric(result$group1)
          right <- if (compare_group) result$.fmt_com_x else as.numeric(result$group2)
          if (!is.null(ref_id) && !ref_all && isTRUE(args$remove.bracket)) left <- right
          left_shift <- left - match(left, positions)
          right_shift <- right - match(right, positions)
          n <- nrow(result) / 3L
          result$x <- result$x + ifelse(rep(c(TRUE, TRUE, FALSE), each = n), left_shift, right_shift)
          result$xend <- result$xend + ifelse(rep(c(TRUE, FALSE, FALSE), each = n), left_shift, right_shift)
          result$xmin <- result$xmin + left_shift
          result$xmax <- result$xmax + right_shift
          result$.fmt_com_x <- NULL
        }
        result
      }
    )), stat_env)
    p + layer
  }

  info <- .to_plot_list(plot, recurse = TRUE)
  info$plots <- lapply(info$plots, fmt_com_one)
  .from_plot_list(info$plots, info$is_patchwork, info$is_single,
                  pw_orig = info$pw_orig, recurse = TRUE)
}

# ---- fmt_bg ----

#' Add coloured background stripes
#'
#' Inserts shaded rectangles behind the data layer, one per level of the
#' categorical axis variable, including in faceted and combined plots.
#'
#' @param plot A ggplot, patchwork, or list of ggplots.
#' @param palette Palette name passed to \code{plotthis::palette_this}.
#'   Requires \pkg{plotthis} only when palette colours are needed. \code{NULL}
#'   retains the default rainbow colours.
#' @param palcolor Manual colour vector (overrides palette). Named vectors match
#'   category values, with unmatched categories using the palette. Unnamed
#'   vectors are interpolated to the number of levels.
#'   Named colours covering all displayed categories, after scale limits are
#'   applied, do not require \pkg{plotthis}.
#' @param alpha A finite numeric value from 0 to 1 giving the opacity of the
#'   background rectangles. Zero returns the input unchanged.
#' @param bg_axis Which axis holds the categorical variable: \code{"x"} or
#'   \code{"y"}.
#'
#' @details Factor, character and logical axes, categorical mapping expressions
#'   and layer data supplied as data frames, functions or formulas are supported.
#'   The first applicable categorical layer mapping is used; numeric annotation
#'   positions are skipped. Explicit discrete position scales also support
#'   numeric mapped or fixed positions. Continuous axes are skipped with a warning.
#'   Mapping expressions, including [ggplot2::after_stat()], and data callbacks
#'   are evaluated only by ggplot during rendering. For these mappings,
#'   categorical-axis checks and palette resolution are deferred until drawing.
#'
#'   Stripes follow the trained scale order, including unused categories and
#'   the local categories of free-scale facets. Category colours are shared
#'   across panels, including categories contributed by later layers. Missing
#'   categories use
#'   \code{"grey80"}, including panels containing only missing categories when
#'   other panels have non-missing categories. Facet expressions, marginal
#'   panels, flipped and polar
#'   coordinates, radial bands and log-scaled continuous axes are supported.
#'   Backgrounds retain the plot's panel ranges, fill scales and legends, and
#'   stay clipped to the panel even when foreground clipping is disabled.
#'
#'   Nested data plots are formatted recursively. Patchwork layouts,
#'   annotations and list names are retained; spacers, guide areas, inset
#'   overlays and fixed wrapped graphics are left unchanged. Format the
#'   original ggplot before wrapping it with [patchwork::wrap_elements()].
#'   Repeated calls replace this function's background layer while retaining
#'   all other layers, so transparency does not accumulate. Background drawing
#'   closures retain only their colour and axis settings, keeping serialized
#'   plots bounded across repeated calls.
#'   Direct column mappings with empty or entirely missing categories are
#'   returned unchanged; deferred mappings with no categories draw no background.
#'
#' @return Same type as input.
#'
#' @examples
#' library(ggplot2)
#' set.seed(123)
#' dat <- data.frame(category = factor(rep(c("A", "B", "C"), each = 8)),
#'                   value = rnorm(24))
#' p <- ggplot(dat, aes(category, value)) + geom_boxplot()
#' fmt_bg(p, alpha = 0.2)
#' fmt_bg(p + scale_x_discrete(limits = c("C", "B", "A")),
#'        palcolor = c(A = "#E64B35", B = "#4DBBD5", C = "#00A087"))
#'
#' @export
#' @md
#' @family plot formatting
fmt_bg <- function(plot,
                   palette = NULL,
                   palcolor = NULL,
                   alpha = 0.3,
                   bg_axis = c("x", "y")) {
  bg_axis <- match.arg(bg_axis)

  if (!is.numeric(alpha) || is.object(alpha) || !is.null(dim(alpha)) || length(alpha) != 1L ||
      !is.finite(alpha) || alpha < 0 || alpha > 1) {
    cli::cli_abort("{.arg alpha} must be a finite number between 0 and 1.")
  }

  if (!is.null(palcolor)) {
    if (!is.character(palcolor) || !is.null(dim(palcolor)) || !length(palcolor) || anyNA(palcolor)) {
      cli::cli_abort("{.arg palcolor} must be a non-empty character colour vector.")
    }
    color_names <- names(palcolor)
    if (!is.null(color_names) &&
        (anyNA(color_names) || any(!nzchar(color_names)) || anyDuplicated(color_names))) {
      cli::cli_abort("{.arg palcolor} names must be non-empty and unique.")
    }
    tryCatch(grDevices::col2rgb(palcolor), error = function(e) {
      cli::cli_abort("{.arg palcolor} contains an invalid colour.", parent = e)
    })
  }

  if (alpha == 0) {
    invisible(.to_plot_list(plot))
    return(plot)
  }

  resolve_bg_colors <- function(lvs) {
    if (!is.null(palcolor)) {
      if (is.null(names(palcolor))) {
        cols <- if (length(palcolor) == length(lvs)) palcolor else
          grDevices::colorRampPalette(palcolor)(length(lvs))
        return(stats::setNames(cols, lvs))
      }
      palette_index <- match(lvs, names(palcolor))
      if (!anyNA(palette_index)) return(palcolor[palette_index])
    }
    if (is.null(palette)) {
      cols <- stats::setNames(grDevices::rainbow(length(lvs), alpha = 0.3), lvs)
    } else {
      if (!requireNamespace("plotthis", quietly = TRUE)) {
        cli::cli_abort("Package {.pkg plotthis} is required for {.arg palette}.")
      }
      cols <- plotthis::palette_this(lvs, palette = palette)
    }
    if (!is.null(palcolor)) {
      matched <- which(!is.na(palette_index))
      cols[matched] <- palcolor[palette_index[matched]]
    }
    cols
  }
  environment(resolve_bg_colors) <- list2env(list(palette = palette, palcolor = palcolor),
                                             parent = environment(fmt_bg))

  # Unified background layer builder for both x and y axes
  build_bg_layer <- function(lvs, alpha, bg_axis, bg_color) {
    # Keep lazy arguments from retaining the caller's plot in ggproto closures.
    force(lvs)
    force(alpha)
    force(bg_axis)

    force(bg_color)

    bg_data <- data.frame(row.names = 1L)

    bg_geom <- ggplot2::ggproto("GeomBgStripes", ggplot2::GeomRect,
      required_aes = character(),
      setup_data = function(data, params) data,
      draw_layer = function(self, data, params, layout, coord) {
        scale_ids <- layout$layout[[if (bg_axis == "x") "SCALE_X" else "SCALE_Y"]]
        distinct <- unique(scale_ids)
        panel_scales <- if (bg_axis == "x") layout$panel_scales_x else layout$panel_scales_y
        scales <- panel_scales[distinct]
        discrete <- vapply(scales, function(scale) scale$is_discrete(), logical(1))
        trained <- lapply(scales[discrete], function(scale) scale$get_limits())
        if (!any(discrete)) {
          cli::cli_warn("The {bg_axis}-axis must be categorical; skipping background.")
        }
        trained_limits <- if (length(trained) == 1L) as.character(trained[[1L]]) else
          unlist(lapply(trained, as.character), use.names = FALSE)
        shown <- unique(if (anyNA(trained_limits)) trained_limits[!is.na(trained_limits)] else trained_limits)
        colors <- if (identical(shown, names(palcolor))) {
          palcolor
        } else if (!is.null(names(palcolor)) && all(shown %in% names(palcolor))) {
          palcolor[shown]
        } else if (!is.null(bg_color) && all(shown %in% lvs)) {
          bg_color
        } else {
          resolve_bg_colors(unique(c(lvs[!is.na(lvs)], shown)))
        }
        geometry <- vector("list", length(scales))
        geometry[discrete] <- Map(function(scale, values) {
          if (!length(shown) || !length(values)) return(NULL)
          positions <- as.numeric(scale$map(values))
          if (length(positions) < 1024L || !is.finite(min(positions)) || !is.finite(max(positions))) {
            keep <- is.finite(positions)
            if (!any(keep)) return(NULL)
            if (!all(keep)) {
              positions <- positions[keep]
              values <- values[keep]
            }
          }
          if (is.unsorted(positions)) {
            index <- order(positions)
            positions <- positions[index]
            values <- values[index]
          }
          fills <- if (identical(values, names(colors))) unname(colors) else
            unname(colors[match(values, names(colors))])
          if (anyNA(values)) fills[is.na(values)] <- "grey80"
          before <- positions[-length(positions)]
          after <- positions[-1L]
          edges <- (before + after) / 2
          if (length(edges) && (!is.finite(edges[1L]) || !is.finite(edges[length(edges)]))) {
            unstable <- which(!is.finite(edges))
            edges[unstable] <- before[unstable] / 2 + after[unstable] / 2
          }
          list(fill = fills, edges = edges)
        }, scales[discrete], trained)
        params$bg_panels <- if (length(distinct) == length(scale_ids)) geometry else
          if (length(distinct) == 1L) rep.int(geometry, length(scale_ids)) else
            geometry[match(scale_ids, distinct)]
        ggplot2::ggproto_parent(ggplot2::GeomRect, self)$draw_layer(data, params, layout, coord)
      },
      draw_panel = function(data, panel_params, coord, bg_panels, na.rm = FALSE) {
        geometry <- bg_panels[[as.integer(data$PANEL[1L])]]
        if (is.null(geometry)) return(ggplot2::zeroGrob())
        rectangles <- data[rep(1L, length(geometry$fill)), , drop = FALSE]
        rectangles$xmin <- -Inf
        rectangles$xmax <- Inf
        rectangles$ymin <- -Inf
        rectangles$ymax <- Inf
        rectangles[[paste0(bg_axis, "min")]] <- c(-Inf, geometry$edges)
        rectangles[[paste0(bg_axis, "max")]] <- c(geometry$edges, Inf)
        rectangles$fill <- geometry$fill
        grob <- ggplot2::GeomRect$draw_panel(rectangles, panel_params, coord)
        grob$vp <- grid::viewport(clip = "on")
        grob$name <- "fmt-bg-stripes"
        grob
      })
    bg_layer <- ggplot2::geom_rect(
      data = bg_data,
      ggplot2::aes(),
      fill = NA, alpha = alpha, inherit.aes = FALSE, show.legend = FALSE
    )
    bg_layer$geom <- bg_geom
    bg_layer$compute_statistic <- eval(quote(function(self, data, layout) {
      # A column-free placeholder is empty for facet mapping. Add the
      # background rows after the layout has been trained on the real layers.
      if (!nrow(data)) data <- data.frame(PANEL = layout$layout$PANEL, group = -1L)
      ggplot2::ggproto_parent(parent_layer, self)$compute_statistic(data, layout)
    }), list2env(list(parent_layer = bg_layer$super()), parent = environment(fmt_bg)))
    bg_layer
  }
  environment(build_bg_layer) <- list2env(list(resolve_bg_colors = resolve_bg_colors,
                                              palcolor = palcolor),
                                          parent = environment(fmt_bg))

  previous_levels <- previous_colours <- NULL
  fmt_bg_one <- function(p) {
    mapping_var <- p$mapping[[bg_axis]]
    axis_values <- NULL
    has_layer_mapping <- FALSE
    has_observations <- FALSE
    deferred <- FALSE
    layers <- p$layers
    if (!length(layers)) layers <- list(list(mapping = p$mapping, data = p$data, inherit.aes = FALSE))
    for (layer in layers) {
      if (bg_axis %in% names(layer$aes_params)) next
      layer_mapping <- layer$mapping[[bg_axis]]
      if (!bg_axis %in% names(layer$mapping) && isTRUE(layer$inherit.aes)) {
        layer_mapping <- mapping_var
      }
      if (is.null(layer_mapping)) next
      has_layer_mapping <- TRUE
      expression <- rlang::get_expr(layer_mapping)
      column <- if (is.symbol(expression)) as.character(expression)
      layer_data <- layer$data
      if (is.function(layer_data) || inherits(layer_data, "formula") ||
          (is.language(expression) && is.null(column))) {
        deferred <- TRUE
        break
      }
      if (!is.data.frame(layer_data)) layer_data <- p$data
      if (!is.null(column) && (!is.data.frame(layer_data) || !column %in% names(layer_data))) {
        deferred <- TRUE
        break
      }
      values <- if (is.null(column)) expression else layer_data[[column]]
      if (is.factor(values) || is.character(values) || is.logical(values)) {
        axis_values <- values
        ordinary <- !is.object(values) || identical(class(values), "factor") ||
          identical(class(values), c("ordered", "factor"))
        has_observations <- length(values) > 0L &&
          ((ordinary && (!is.na(values[1L]) || !anyNA(values))) || any(!is.na(values)))
        if (has_observations) break
      }
    }
    axis_scale <- p$scales$get_scales(bg_axis)
    has_discrete_scale <- !is.null(axis_scale) && axis_scale$is_discrete()
    if (has_discrete_scale && (is.null(axis_values) ||
        (!has_observations && !is.null(axis_scale$limits)))) deferred <- TRUE
    if (!has_layer_mapping && !has_discrete_scale) {
      cli::cli_warn("No {bg_axis}-axis mapping found; skipping background.")
      return(p)
    }
    if (!deferred && !is.factor(axis_values) && !is.character(axis_values) && !is.logical(axis_values)) {
      cli::cli_warn("The {bg_axis}-axis must be categorical; skipping background.")
      return(p)
    }
    if (!deferred && !has_observations) return(p)
    lvs <- if (identical(class(axis_values), "factor") ||
               identical(class(axis_values), c("ordered", "factor"))) {
      labels <- levels(axis_values)
      observed <- .factor_tally(axis_values)$codes
      if (length(observed) == length(labels)) labels else labels[observed]
    } else if (is.factor(axis_values)) {
      levels(droplevels(axis_values))
    } else if (is.character(axis_values) && !is.object(axis_values) && is.null(dim(axis_values))) {
      n <- length(axis_values)
      first <- if (n >= 1024L) axis_values[[1L]]
      if (length(first) && identical(first, axis_values[[n]]) &&
          grepl("^[ -~]*$", first, useBytes = TRUE) && isTRUE(all(axis_values == first))) {
        first
      } else if (n >= 1024L && isFALSE(is.unsorted(axis_values, strictly = TRUE))) {
        unname(axis_values)
      } else sort(unique(axis_values), na.last = NA)
    } else if (is.logical(axis_values) && !is.object(axis_values) &&
               length(axis_values) >= 1024L && !anyNA(axis_values)) {
      first <- axis_values[[1L]]
      both <- first != axis_values[[length(axis_values)]] ||
        if (first) !all(axis_values) else any(axis_values)
      if (both) c("FALSE", "TRUE") else as.character(first)
    } else {
      levels(factor(if (is.object(axis_values)) axis_values else unique(axis_values)))
    }
    if (!identical(lvs, previous_levels)) {
      previous_colours <<- if (length(lvs) &&
                             (is.null(names(palcolor)) || all(lvs %in% names(palcolor)))) {
        resolve_bg_colors(lvs)
      } else NULL
      previous_levels <<- lvs
    }
    bg_layer <- build_bg_layer(lvs, alpha, bg_axis, previous_colours)
    if (!length(p$layers)) p <- p + ggplot2::geom_blank()
    p$layers <- c(list(bg_layer), Filter(function(layer) {
      !inherits(layer$geom, "GeomBgStripes")
    }, p$layers))
    p
  }

  info <- .to_plot_list(plot, recurse = TRUE)
  info$plots <- lapply(info$plots, fmt_bg_one)
  .from_plot_list(info$plots, info$is_patchwork, info$is_single,
                  pw_orig = info$pw_orig, recurse = TRUE)
}

# ---- fmt_his ----

#' @export
#' @noRd
#' @method ggplot_build ggplot_his
#' @importFrom ggplot2 ggplot_build
ggplot_build.ggplot_his <- function(plot, ...) {
  indices <- which(vapply(plot$layers, inherits, logical(1), "LayerHis"))
  if (length(indices)) {
    layers <- plot$layers[indices]
    if (!inherits(plot$coordinates, "CoordCartesian"))
      cli::cli_abort("Distribution overlays require Cartesian coordinates.")
    specs <- plot$facet$his_specs %||% list()
    for (layer in layers) specs[[layer$his_id]] <- layer$his_spec
    plot$facet <- layers[[1L]]$his_wrap(plot$facet, specs)
    plot$facet$his_layers <- indices
    plot$facet$his_coord <- plot$coordinates
  } else if (inherits(plot$facet, "FacetHis")) {
    plot$facet <- plot$facet$his_parent
  }
  NextMethod()
}

#' Add marginal histogram or density overlay
#'
#' Overlays a rescaled histogram or density curve on the existing plot,
#' using the x-axis variable (or a user-supplied variable).
#'
#' @param plot A ggplot, patchwork, or list of ggplots.
#' @param type \code{"histogram"} (or \code{"h"}) or \code{"density"}
#'   (or \code{"d"}).
#' @param height_ratio Finite number from 0 to 1 giving the fraction of each
#'   visible panel's y-axis range used for the overlay height. Default: 0.3.
#' @param data Optional data frame, layer data function or formula. If
#'   \code{NULL}, uses the plot data or the first applicable layer's data.
#'   Layer fallback requires an x mapping when \code{con_var} is \code{NULL};
#'   otherwise, it skips data frames missing the requested column.
#'   With standard ggplot2 facets, missing facet columns repeat samples across
#'   applicable panels; new facet values can add panels, as for other layers.
#' @param con_var Optional single column name overriding the x mapping.
#'   If \code{NULL}, retains the plot's x-mapping expression, falling back
#'   to the first applicable layer mapping.
#' @param ... Named overlay controls. Unknown, unnamed or duplicate arguments
#'   are rejected. \code{NULL} retains the default for each control.
#'   \describe{
#'     \item{\code{binwidth}}{Positive finite bin width or a function, as in
#'       \code{ggplot2::geom_histogram()}. Default: 3. Histogram only;
#'       measured after the x-scale transformation and any binned position mapping.}
#'     \item{\code{adjust}}{Positive finite density bandwidth multiplier.
#'       Default: 3. Density only.}
#'     \item{\code{his_color}}{Single colour or \code{NA}. Default: \code{"gray85"}.}
#'     \item{\code{his_alpha}}{Finite opacity from 0 to 1. Default: 0.5.}
#'     \item{\code{y_rescale}}{Two finite values giving the baseline and peak
#'       in original y-data units. Default: the panel bottom and
#'       \code{height_ratio} above it in transformed display coordinates.}
#'     \item{\code{ylim}}{Two y-coordinate limits in original data units.
#'       \code{NA} endpoints remain automatic. Default: original limits;
#'       original coordinate type, expansion, clipping and aspect ratio are retained.}
#'   }
#'
#' @details Counts and densities are scaled from statistical zero, preserving
#'   their relative heights. The fill starts at the requested baseline.
#'   Each facet is scaled independently; distribution layers do not retrain
#'   the original position scales or inherit grouping, weights or legends.
#'   With automatic x limits, density grids span the original scale range and
#'   the distribution samples. Explicit x-scale limits retain the original
#'   panel's resolved endpoints, including function, formula and \code{NA} limits.
#'   Binned x position scales follow ggplot2's mapping before and after statistics.
#'   Cartesian coordinates, including flipped and fixed-ratio coordinates,
#'   are supported. Other coordinate systems are rejected, including when
#'   added after formatting. The default baseline follows the display bottom under
#'   coordinate reversal; explicit \code{y_rescale} retains its endpoint order.
#'   Nested patchwork layouts and annotations are preserved;
#'   spacers, wrapped grobs and inset overlays are skipped. Repeated calls add
#'   additional distribution layers. Distribution layers are drawn under the
#'   plot's own layers, a later one above the earlier ones, so curves,
#'   bands and points passing through the overlay keep their colour.
#'   Mapping expressions and data callbacks are evaluated during the normal
#'   plot build; formatting does not build or refit the original plot.
#'   Final \code{after_scale()} x mappings are retained.
#'   Each distribution layer evaluates its x mapping once per build. Continuous
#'   x values are transformed once using their panel's final x scale; unscaled
#'   \code{I()} mappings bypass transformation and limit censoring, as in ggplot2. Facets
#'   and individual facet position scales can be added after formatting.
#'   Without an explicit x scale, unscaled histograms use ggplot2's native
#'   statistical path where supported by the installed ggplot2 version.
#'   Time-difference (\code{difftime}) samples retain their stored units under
#'   an ordinary continuous x scale, following ggplot2's numeric position mapping.
#'   Density panels with fewer than two finite samples retain ggplot2's warning
#'   and are omitted; empty distribution layers leave the original plot intact.
#'
#' @return Same type as input.
#'
#' @examples
#' library(ggplot2)
#' set.seed(1)
#' d <- data.frame(x = rnorm(100), y = rnorm(100))
#' p <- ggplot(d, aes(x, y)) + geom_point()
#' fmt_his(p, type = "histogram", height_ratio = 0.3, binwidth = 0.5)
#' fmt_his(p, type = "density", height_ratio = 0.2, adjust = 1)
#' d$panel <- rep(c("A", "B"), each = 50)
#' p <- ggplot(d, aes(x, y)) + geom_point()
#' fmt_his(p, type = "density", adjust = 1) + facet_wrap(~panel, scales = "free")
#'
#' @export
#' @family plot formatting
fmt_his <- function(plot,
                    type = c("histogram", "density", "h", "d"),
                    height_ratio = 0.3,
                    data = NULL,
                    con_var = NULL,
                    ...) {
  type <- match.arg(type)
  if (startsWith(type, "h")) type <- "histogram"
  if (startsWith(type, "d")) type <- "density"

  dots <- list(...)
  allowed <- c("binwidth", "adjust", "his_color", "his_alpha", "y_rescale", "ylim")
  if (length(dots) && (is.null(names(dots)) || anyNA(names(dots)) || any(!nzchar(names(dots)))))
    cli::cli_abort("Arguments in {.arg ...} must be named.")
  if (anyDuplicated(names(dots))) cli::cli_abort("Arguments in {.arg ...} must have unique names.")
  unknown <- setdiff(names(dots), allowed)
  if (length(unknown)) cli::cli_abort("Unknown overlay argument: {.arg {unknown}}.")
  binwidth  <- dots$binwidth  %||% 3

  adjust    <- dots$adjust    %||% 3
  his_color <- dots$his_color %||% "gray85"
  his_alpha <- dots$his_alpha %||% 0.5
  y_rescale <- dots$y_rescale
  ylim      <- dots$ylim

  scalar <- function(x) is.numeric(x) && !is.object(x) && is.null(dim(x)) &&
    length(x) == 1L && is.finite(x)
  if (!scalar(height_ratio) || height_ratio < 0 || height_ratio > 1)
    cli::cli_abort("{.arg height_ratio} must be a finite number from 0 to 1.")
  if (type == "histogram" && !is.function(binwidth) && (!scalar(binwidth) || binwidth <= 0))
    cli::cli_abort("{.arg binwidth} must be a positive finite number or a function.")
  if (type == "density" && (!scalar(adjust) || adjust <= 0))
    cli::cli_abort("{.arg adjust} must be a positive finite number.")
  if (!scalar(his_alpha) || his_alpha < 0 || his_alpha > 1)
    cli::cli_abort("{.arg his_alpha} must be a finite number from 0 to 1.")
  if (!is.null(dim(his_color)) || length(his_color) != 1L ||
      (!is.character(his_color) && !is.na(his_color)))
    cli::cli_abort("{.arg his_color} must be a single colour or NA.")
  tryCatch(grDevices::col2rgb(his_color), error = function(e) {
    cli::cli_abort("Invalid {.arg his_color}.", parent = e)
  })
  if (!is.null(y_rescale) && (!is.numeric(y_rescale) || is.object(y_rescale) ||
      !is.null(dim(y_rescale)) || length(y_rescale) != 2L || any(!is.finite(y_rescale))))
    cli::cli_abort("{.arg y_rescale} must contain two finite numbers.")
  if (!is.null(ylim) && (!is.numeric(ylim) || is.object(ylim) || !is.null(dim(ylim)) ||
      length(ylim) != 2L || any(is.infinite(ylim)) || any(is.nan(ylim))))
    cli::cli_abort("{.arg ylim} must contain two finite numbers or NA endpoints.")
  if (!is.null(con_var) && (!is.character(con_var) || !is.null(dim(con_var)) ||
      length(con_var) != 1L || is.na(con_var) || !nzchar(con_var)))
    cli::cli_abort("{.arg con_var} must be a single non-empty column name.")
  if (!is.null(data) && !is.data.frame(data) && !is.function(data) && !inherits(data, "formula"))
    cli::cli_abort("{.arg data} must be a data frame, function, formula or NULL.")

  setup_his <- function(self, data, params) {
    parent <- if (inherits(self, "GeomDensity")) ggplot2::GeomDensity else ggplot2::GeomBar
    data <- parent$setup_data(data, params)
    data$ymin <- data$y
    data$ymax <- data$y
    for (name in intersect(c("x", "xmin", "xmax"), names(data))) {
      data[[paste0(".fmt_his_", name)]] <- data[[name]]
    }
    data
  }
  environment(setup_his) <- environment(fmt_his)

  wrap_facet <- function(parent_facet, specs) {
    if (exists("his_parent", envir = parent_facet, inherits = FALSE)) parent_facet <- parent_facet$his_parent
    facet_env <- list2env(list(parent_facet = parent_facet), parent = environment(fmt_his))
    facet <- eval(quote(ggplot2::ggproto("FacetHis", parent_facet,
        his_parent = parent_facet,
        train_scales = function(self, x_scales, y_scales, layout, data, params) {
          overlay <- self$his_layers
          if (length(overlay)) data <- data[-overlay]
          ggplot2::ggproto_parent(parent_facet, self)$train_scales(x_scales, y_scales, layout, data, params)
        },
        setup_panel_params = function(self, panel_params, coord) {
          panel_params <- ggplot2::ggproto_parent(parent_facet, self)$setup_panel_params(panel_params, coord)
          axis <- if (inherits(coord, "CoordFlip")) "x.range" else "y.range"
          self$his_y_ranges <- lapply(panel_params, `[[`, axis)
          panel_params
        },
        finish_data = function(self, data, layout, x_scales, y_scales, params) {
          interpolate <- function(bounds, fraction) {
            span <- diff(bounds)
            if (is.finite(span)) return(bounds[[1L]] + span * fraction)
            (1 - fraction) * bounds[[1L]] + fraction * bounds[[2L]]
          }
          layer <- attr(data, "fmt_his_layer", exact = TRUE)
          attr(data, "fmt_his_layer") <- NULL
          data <- ggplot2::ggproto_parent(parent_facet, self)$finish_data(data, layout, x_scales, y_scales, params)
          if (inherits(layer, "LayerHis") && nrow(data)) {
            coordinates <- c(x = ".fmt_his_x", xmin = ".fmt_his_xmin", xmax = ".fmt_his_xmax")
            for (name in names(coordinates)[coordinates %in% names(data)]) {
              saved <- coordinates[[name]]
              data[[name]] <- data[[saved]]
              data[[saved]] <- NULL
            }
            spec <- self$his_specs[[layer$his_id]]
            panel <- as.integer(data$PANEL)
            repeated_panel <- length(panel) > 32L && isTRUE(panel[[1L]] == panel[[length(panel)]] &&
              min(panel) == max(panel))
            panels <- if (repeated_panel) panel[1L] else if (length(panel) > 32L &&
              isFALSE(is.unsorted(panel, strictly = TRUE))) panel else unique(panel)
            single_panel <- length(panels) == 1L
            one_row_per_panel <- !single_panel && length(panels) == length(panel)
            panel_rows <- if (!single_panel && !one_row_per_panel) {
              codes <- if (identical(panels, seq_along(panels))) panel else match(panel, panels)
              if (length(codes) >= 1024L && "vec_run_sizes" %in% getNamespaceExports("vctrs") &&
                  isFALSE(is.unsorted(codes))) {
                sizes <- getExportedValue("vctrs", "vec_run_sizes")(codes)
                ends <- cumsum(sizes)
                Map(seq.int, ends - sizes + 1L, ends)
              } else {
                panel_codes <- structure(codes, levels = as.character(panels), class = "factor")
                split(seq_len(nrow(data)), panel_codes)
              }
            }
            layout_ids <- as.integer(layout$PANEL)
            indices <- if (identical(panels, layout_ids)) seq_along(panels) else match(panels, layout_ids)
            bins <- data[[if (spec$type == "histogram") "count" else "density"]]
            coord <- self$his_coord
            relative_range <- is.null(spec$y_rescale)
            if (relative_range) {
              axis <- if (inherits(coord, "CoordFlip")) "x" else "y"
              range_key <- paste0(axis, ".range")
              reversed <- grepl(axis, coord$reverse %||% "none", fixed = TRUE)
            } else {
              fixed_ranges <- vector("list", length(y_scales))
            }
            for (i in seq_along(indices)) {
              rows <- if (!single_panel) {
                if (one_row_per_panel) i else panel_rows[[i]]
              }
              index <- indices[i]
              bounds <- if (relative_range) {
                range <- self$his_y_ranges[[index]]
                if (is.null(range)) {
                  pp <- coord$setup_panel_params(x_scales[[layout$SCALE_X[[index]]]],
                                                 y_scales[[layout$SCALE_Y[[index]]]],
                                                 coord$setup_params(list()))
                  range <- pp[[range_key]]
                }
                if (reversed) range <- rev(range)
                c(range[[1L]], interpolate(range, spec$height_ratio))
              } else {
                scale_id <- layout$SCALE_Y[[index]]
                if (is.null(fixed_ranges[[scale_id]])) {
                  fixed_ranges[[scale_id]] <- y_scales[[scale_id]]$transform(spec$y_rescale)
                }
                fixed_ranges[[scale_id]]
              }
              if (any(!is.finite(bounds))) cli::cli_abort("{.arg y_rescale} must be finite on the plot's y scale.")
              values <- if (single_panel) bins else bins[rows]
              peak <- max(values)
              flat <- FALSE
              if (!is.finite(peak)) {
                finite <- is.finite(values)
                if (!any(finite)) next
                peak <- max(values[finite])
              } else if (peak > 0 && values[[1L]] == peak && values[[length(values)]] == peak) {
                flat <- isTRUE(min(values) == peak)
              }
              height <- if (peak <= 0) 0 else if (flat) 1 else values / peak
              plotted_y <- interpolate(bounds, height)
              if (single_panel) {
                data$y <- plotted_y
                data$ymin[] <- bounds[[1L]]
                data$ymax <- plotted_y
              } else {
                data$y[rows] <- plotted_y
                data$ymin[rows] <- bounds[[1L]]
                data$ymax[rows] <- plotted_y
              }
            }
          }
          data
        }
      )), facet_env)
    facet$his_specs <- specs
    facet
  }
  environment(wrap_facet) <- environment(fmt_his)

  fmt_his_one <- function(p) {
    # Resolve data and variable
    d <- data %||% p$data
    pronoun_column <- if (!is.null(con_var) && con_var %in% c(".data", ".env")) con_var
    x_mapping <- if (is.null(con_var)) p$mapping$x else {
      column <- if (!is.null(pronoun_column)) ".fmt_his_x" else con_var
      rlang::new_quosure(rlang::expr(.data[[!!column]]), rlang::base_env())
    }
    lacks_x <- function(input, mapping) {
      if (!is.data.frame(input)) return(FALSE)
      if (!is.null(con_var)) return(!con_var %in% names(input))
      if (is.null(mapping)) return(FALSE)
      expr <- rlang::get_expr(mapping)
      if (is.symbol(expr)) {
        name <- as.character(expr)
        return(!name %in% names(input) &&
          !exists(name, envir = rlang::get_env(mapping, default = emptyenv()), inherits = TRUE))
      }
      if (is.call(expr) && length(expr) == 3L && identical(expr[[2L]], quote(.data))) {
        name <- if (identical(expr[[1L]], quote(`$`)) && is.symbol(expr[[3L]])) {
          as.character(expr[[3L]])
        } else if (identical(expr[[1L]], quote(`[[`)) && rlang::is_string(expr[[3L]])) {
          expr[[3L]]
        }
        return(length(name) > 0L && !name %in% names(input))
      }
      FALSE
    }
    missing_column <- is.null(data) && lacks_x(d, x_mapping)
    empty_parent <- is.null(data) && is.data.frame(d) && !nrow(d)
    if (is.null(x_mapping) || is.null(d) || inherits(d, "waiver") || missing_column || empty_parent) {
      layers <- p$layers
      guides <- vapply(layers, function(layer) {
        inherits(layer, "LayerHis") || inherits(layer$geom, c("GeomBlank", "GeomText", "GeomLabel"))
      }, logical(1))
      for (layer in c(layers[!guides], layers[guides])) {
        candidate <- layer$mapping$x %||% if (isTRUE(layer$inherit.aes)) p$mapping$x
        layer_data <- data %||% if (is.null(layer$data) || inherits(layer$data, "waiver")) p$data else layer$data
        if (is.data.frame(layer_data) &&
            ((empty_parent && !nrow(layer_data)) || lacks_x(layer_data, candidate))) next
        if ((is.data.frame(layer_data) || is.function(layer_data) || inherits(layer_data, "formula")) &&
            (!is.null(con_var) || !is.null(candidate))) {
          d <- layer_data
          if (is.null(con_var)) x_mapping <- candidate
          break
        }
      }
    }
    if (is.null(d) || inherits(d, "waiver")) cli::cli_abort("No data found in plot and `data` is NULL.")
    if (is.null(x_mapping)) cli::cli_abort("No x mapping found and `con_var` is NULL.")
    if (!is.null(con_var) && is.data.frame(d) && !con_var %in% names(d))
      cli::cli_abort("Variable '{con_var}' not found in data.")
    if (inherits(d, "ggproto_method")) {
      d <- eval(quote(function(data) callback(data)),
                list2env(list(callback = d), parent = baseenv()))
    }

    old_coord <- p$coordinates
    if (!inherits(old_coord, "CoordCartesian")) {
      cli::cli_abort("Distribution overlays require Cartesian coordinates.")
    }

    # Resolve overlay heights only after the original scales finish training.
    layer_mapping <- eval(quote(ggplot2::aes(y = ggplot2::after_stat(NA_real_))), baseenv())
    layer_mapping[["x"]] <- x_mapping
    new_coord <- old_coord
    if (!is.null(ylim)) {
      limits <- old_coord$limits
      limits$y <- ylim
      coord_env <- list2env(list(parent_coord = old_coord, limits = limits), parent = environment(fmt_his))
      new_coord <- eval(quote(ggplot2::ggproto(NULL, parent_coord, limits = limits)), coord_env)
    }
    specs <- p$facet$his_specs %||% list()
    for (layer in p$layers) {
      if (inherits(layer, "LayerHis")) specs[[layer$his_id]] <- layer$his_spec
    }
    id <- length(specs) + 1L
    specs[[id]] <- list(type = type, height_ratio = height_ratio, y_rescale = y_rescale)
    p$coordinates <- new_coord
    if (!length(p$layers)) p <- p + ggplot2::geom_blank()

    if (type == "histogram") {
      p <- p +
        ggplot2::geom_histogram(
          data = d,
          mapping = layer_mapping,
          fill = his_color, color = his_color,
          binwidth = binwidth, alpha = his_alpha,
          position = "identity", inherit.aes = FALSE, show.legend = FALSE
        )
    } else {
      p <- p +
        ggplot2::geom_density(
          data = d,
          mapping = layer_mapping,
          fill = his_color,
          color = ggplot2::alpha(his_color, his_alpha),
          alpha = his_alpha, adjust = adjust, inherit.aes = FALSE, show.legend = FALSE
        )
    }
    layer <- p$layers[[length(p$layers)]]
    class(layer) <- unique(c("LayerHis", class(layer)))
    layer$his_id <- id
    layer$his_spec <- specs[[id]]
    layer$his_wrap <- wrap_facet
    layer_env <- list2env(list(parent_layer = layer$super(), pronoun_column = pronoun_column),
                          parent = environment(fmt_his))
    layer$setup_layer <- eval(quote(function(self, data, plot) {
      plot$facet$his_coord <- plot$coordinates
      ggplot2::ggproto_parent(parent_layer, self)$setup_layer(data, plot)
    }), layer_env)
    layer$compute_aesthetics <- eval(quote(function(self, data, plot) {
      if (!is.null(pronoun_column)) data[[".fmt_his_x"]] <- data[[pronoun_column]]
      data <- ggplot2::ggproto_parent(parent_layer, self)$compute_aesthetics(data, plot)
      if (inherits(data$x, c("integer64", "haven_labelled_spss"))) {
        data$x <- .scatter_axis_values(data$x)
      }
      data$.fmt_his_input <- data$x
      # Continuous samples are transformed once, using their final panel scale.
      if (!inherits(plot$scales$get_scales("x"), "ScaleDiscrete")) data$x <- NULL
      data
    }), layer_env)
    layer$finish_statistics <- eval(quote(function(self, data) {
      data <- ggplot2::ggproto_parent(parent_layer, self)$finish_statistics(data)
      attr(data, "fmt_his_layer") <- self
      data
    }), layer_env)
    geom_env <- list2env(list(parent_geom = layer$geom, setup_his = setup_his), parent = environment(fmt_his))
    layer$geom <- eval(quote(ggplot2::ggproto(NULL, parent_geom, setup_data = setup_his,
      optional_aes = c(parent_geom$optional_aes, ".fmt_his_input"),
      use_defaults = function(self, data, ...) {
        # Restore statistical positions before native after-scale mappings.
        positions <- intersect(c("x", "xmin", "xmax"), names(data))
        # Binned panels already carry the native post-stat positions.
        binned <- !is.na(data$.fmt_his_binned) & data$.fmt_his_binned
        restore <- if (any(binned)) which(!binned)
        for (name in positions) {
          saved <- paste0(".fmt_his_", name)
          if (saved %in% names(data)) {
            if (is.null(restore)) data[[name]] <- data[[saved]]
            else if (length(restore)) data[[name]][restore] <- data[[saved]][restore]
          }
        }
        if (".fmt_his_binned" %in% names(data)) data$.fmt_his_binned <- NULL
        data <- ggplot2::ggproto_parent(parent_geom, self)$use_defaults(data, ...)
        for (name in positions) {
          saved <- paste0(".fmt_his_", name)
          if (saved %in% names(data)) data[[saved]] <- data[[name]]
        }
        data
      }
    )), geom_env)
    stat_env <- list2env(list(parent_stat = layer$stat), parent = environment(fmt_his))
    layer$stat <- eval(quote(ggplot2::ggproto(NULL, parent_stat,
      setup_params = function(data, params) {
        if (is.null(data$x)) data$x <- data$.fmt_his_input
        parent_stat$setup_params(data, params)
      },
      setup_data = function(data, params) {
        data$x <- data$.fmt_his_input
        parent_stat$setup_data(data, params)
      },
      compute_panel = function(data, scales, ...) {
        if (!nrow(data)) return(data.frame())
        unscaled <- inherits(data$.fmt_his_input, "AsIs")
        data$x <- if (unscaled) data$.fmt_his_input else scales$x$transform(data$.fmt_his_input)
        if (inherits(data$x, "difftime")) data$x <- as.numeric(data$x)
        data$.fmt_his_input <- NULL
        binned <- inherits(scales$x, "ScaleBinnedPosition")
        if (!unscaled) {
          if (binned) data$x <- scales$x$map(data$x)
          else if (!is.null(scales$x$limits)) data$x <- scales$x$oob(data$x, scales$x$get_limits())
        }
        values <- data$x
        bounds <- if (!is.object(values) && length(values) &&
                      typeof(values) %in% c("integer", "double")) c(min(values), max(values))
        known_bounds <- length(bounds) && all(is.finite(bounds))
        if (!known_bounds) {
          finite <- is.finite(values)
          if (!all(finite)) data <- data[finite, , drop = FALSE]
        }
        if (!nrow(data)) return(data.frame())
        if (is.null(scales$x)) return(parent_stat$compute_panel(data, scales, ...))
        x_scale <- scales$x$clone()
        if (binned || !is.null(scales$x$limits)) {
          x_scale$limits <- scales$x$get_limits()
        } else if (inherits(parent_stat, "StatDensity")) {
          x_scale$range$train(scales$x$range$range)
        }
        range_train <- x_scale$range$train
        endpoint_training <- known_bounds && !binned && length(values) >= 1024L &&
          identical(class(x_scale$range), c("ContinuousRange", "Range", "R6")) &&
          identical(body(range_train), body(scales::ContinuousRange$public_methods$train)) &&
          identical(parent.env(environment(range_train)), asNamespace("scales"))
        range_train(if (endpoint_training) bounds else data$x)
        data <- parent_stat$compute_panel(data, list(x = x_scale, y = scales$y), ...)
        if (binned) data$.fmt_his_binned <- rep(TRUE, nrow(data))
        data
      }
    )), stat_env)
    # Under the plot's own layers, above earlier overlays (author, 2026-12-09,
    # paper-pac MTC distant metastasis paper 9, Figure 3B: an RCS curve
    # running through the bars was drawn pale under them).
    n <- length(p$layers)
    below <- vapply(p$layers[-n], inherits, logical(1), "LayerHis")
    p$layers <- append(p$layers[-n], p$layers[n], after = match(FALSE, below, nomatch = n) - 1L)
    class(p) <- unique(c("ggplot_his", class(p)))
    p
  }

  info <- .to_plot_list(plot, recurse = TRUE)
  info$plots <- lapply(info$plots, fmt_his_one)
  .from_plot_list(info$plots, info$is_patchwork, info$is_single,
                  pw_orig = info$pw_orig, recurse = TRUE)
}

# ---- fmt_scale ----

# fmt_scale() -> recursive leaves -> .update_position_scale()
# Deferred axes -> ScalesList defaults -> .apply_deferred_scale_settings()
.update_position_scale <- function(scale, args, axis, fn_name, fields_only = FALSE,
                                    arg_calls = NULL) {
  if (inherits(scale, "ScaleBinnedPosition")) fn_name <- paste0("scale_", axis, "_binned")
  arg_names <- names(args)
  if (!is.null(scale) && is.null(arg_calls) && identical(arg_names, "name") &&
      (is.null(args$name) || (is.character(args$name) && is.null(attributes(args$name)) &&
                             length(args$name) == 1L))) {
    if (fields_only) return(args)
    scale$name <- args$name
    return(scale)
  }
  fn <- getExportedValue("ggplot2", fn_name)
  arg_calls <- arg_calls[arg_names]
  constructor_args <- names(formals(fn))
  allowed <- setdiff(constructor_args, "...")
  if ("..." %in% constructor_args) {
    forwarded <- if (grepl("_discrete$", fn_name)) ggplot2::discrete_scale else ggplot2::continuous_scale
    allowed <- union(allowed, setdiff(names(formals(forwarded)), "..."))
  }
  matched <- pmatch(arg_names, allowed, duplicates.ok = TRUE)
  if (anyNA(matched))
    cli::cli_abort("Unknown or ambiguous {axis}-axis scale argument: {.arg {arg_names[is.na(matched)]}}.")
  arg_names <- allowed[matched]
  arg_names[arg_names == "trans"] <- "transform"
  names(args) <- arg_names
  repeated <- anyDuplicated(arg_names) > 0L
  if (repeated &&
      (is.null(arg_calls) || anyDuplicated(paste(arg_names, arg_calls, sep = "\r"))))
    cli::cli_abort("{.arg {axis}} argument names must remain unique after matching.")
  if (!is.null(arg_calls)) {
    # Match against the actual scale before merging aliases from different calls.
    latest <- order(arg_calls)
    if (repeated) latest <- latest[!duplicated(arg_names[latest], fromLast = TRUE)]
    if (fn_name %in% paste0("scale_", axis, c("_date", "_datetime", "_time"))) {
      for (field in c("breaks", "labels", "minor_breaks")) {
        pair <- latest[arg_names[latest] %in% c(field, paste0("date_", field))]
        # Within one call, let ggplot2 resolve both arguments as usual.
        if (length(pair) == 2L && arg_calls[pair[1L]] != arg_calls[pair[2L]]) {
          latest <- latest[latest != pair[1L]]
        }
      }
    }
    args <- args[latest]
    arg_names <- names(args)
  }
  construct <- function(args) {
    tryCatch({
      new <- do.call(fn, args, quote = TRUE)
      limits <- new$limits
      if (inherits(new, c("ScaleContinuous", "ScaleBinnedPosition")) &&
          is.numeric(limits) && length(limits) == 2L && !anyNA(limits) && limits[1L] > limits[2L])
        new$limits <- rev(limits)
      new
    }, error = function(e) {
      cli::cli_abort("Cannot update the {axis}-axis scale.", parent = e)
    })
  }
  if (is.null(scale)) return(construct(args))
  if (identical(arg_names, "name") &&
      (is.null(args$name) || (is.character(args$name) && is.null(attributes(args$name)) &&
                             length(args$name) == 1L))) {
    if (fields_only) return(args)
    scale$name <- args$name
    return(scale)
  }
  arg_fields <- list(transform = "trans",
                     sec.axis = "secondary.axis", date_breaks = "breaks",
                     date_labels = "labels", date_minor_breaks = "minor_breaks",
                     timezone = c("timezone", "trans"),
                     continuous.limits = "continuous_limits")
  new_trans <- "transform" %in% arg_names
  if (fn_name %in% paste0("scale_", axis, c("_continuous", "_binned")) && !new_trans)
    args$transform <- scale$trans
  remap_limits <- new_trans && !"limits" %in% arg_names && is.numeric(scale$limits)
  if (remap_limits) args$limits <- scale$trans$inverse(scale$limits)
  new <- construct(args)
  if (remap_limits && length(scale$limits) == 2L && anyNA(scale$limits)) {
    if (.position_scale_decreasing(scale$trans, args$limits) !=
        .position_scale_decreasing(new$trans, args$limits)) new$limits <- rev(new$limits)
  }
  fields <- if (length(arg_names) == 1L) {
    c(if (remap_limits) "limits", arg_fields[[arg_names]] %||% arg_names)
  } else {
    unique(c(if (remap_limits) "limits", unlist(lapply(arg_names, function(a) {
      arg_fields[[a]] %||% a
    }), use.names = FALSE)))
  }
  values <- lapply(stats::setNames(fields, fields), function(field) {
    value <- new[[field]]
    if (inherits(value, "ggproto_method")) environment(value)$f else value
  })
  if (fields_only) return(values)
  for (f in fields) scale[[f]] <- values[[f]]
  scale
}

.apply_deferred_scale_settings <- function(self, method, ...) {
  axes <- union(names(self$.fmt_scale_args), names(self$.fmt_expand))
  missing <- axes[vapply(axes, function(axis) is.null(self$get_scales(axis)), logical(1))]
  parent <- ggplot2::ggproto_parent(self$.fmt_scale_parent %||% self$.fmt_expand_parent, self)
  if (method == "add_defaults") parent$add_defaults(...) else parent$add_missing(...)
  for (axis in missing) {
    scale <- self$get_scales(axis)
    if (!is.null(scale)) {
      expansion <- self$.fmt_expand[[axis]]
      scale_last <- isTRUE(self$.fmt_scale_last[[axis]])
      if (scale_last && !is.null(expansion)) scale$expand <- expansion
      args <- self$.fmt_scale_args[[axis]]
      if (length(args))
        .update_position_scale(scale, args, axis,
                               .detect_scale_type(list(scales = self), axis),
                               arg_calls = self$.fmt_scale_calls[[axis]])
      if (!scale_last && !is.null(expansion)) scale$expand <- expansion
    }
  }
  invisible(NULL)
}

.add_fmt_scale_defaults <- function(self, data, env) {
  .apply_deferred_scale_settings(self, "add_defaults", data, env)
}

.add_fmt_scale_missing <- function(self, aesthetics, env) {
  .apply_deferred_scale_settings(self, "add_missing", aesthetics, env)
}

.has_layer_data_function <- function(layers) {
  for (layer in layers) if (is.function(layer$data)) return(TRUE)
  FALSE
}

#' Set axis scales
#'
#' Automatically detects discrete / continuous / date-time scale type from
#' existing scales or effective layer mappings and data, and applies
#' user-supplied arguments via \code{do.call}.
#'
#' When the axis already has a position scale, only the supplied settings are
#' updated: its limits, breaks, labels, transformation, expansion, guide and
#' secondary axis are kept unless named in the list. Continuous limits are
#' interpreted on the existing transformation; when only \code{transform} is
#' supplied, existing limits are re-expressed on the new one. Without an
#' existing scale, a new scale of the detected type is added.
#' Partially automatic limits retain the same observations when changing
#' between increasing and decreasing transformations.
#'
#' A kept secondary axis is copied, so drawing the result does not change the
#' input plot. ggplot2 fills derived secondary-axis settings, such as the
#' breaks of \code{dup_axis()}, when a plot is first drawn; to make the
#' secondary axis of an already drawn plot follow new breaks or labels,
#' supply \code{sec.axis} again.
#'
#' Existing binned position scales accept their own controls, including
#' \code{right}, \code{nice.breaks} and \code{show.limits}. Nested patchworks
#' are updated recursively without changing their layout or annotations.
#'
#' Function and formula layer data are resolved during normal plot building;
#' formatting does not execute the data function. Function-call mappings and
#' active or lazy mapping bindings are also evaluated during normal building,
#' preserving their evaluation order and random-number state. Mapping errors
#' are reported during building with their original cause. Scale settings are
#' then applied to the actual scale type. A scale added explicitly afterward takes
#' precedence over deferred settings. Repeated calls reuse unchanged scales
#' and retain custom scale classes and clone behavior when settings change.
#' When combined with \code{fmt_expand()}, deferred settings are retained;
#' the most recent explicit expansion setting takes precedence.
#' Axes computed by statistics, including statistic default mappings, use
#' their native scale type before formatting settings are applied.
#'
#' Scale construction errors keep their original cause and identify the axis.
#' Limits are scale limits and can remove out-of-range observations; use
#' \code{ggplot2::coord_cartesian()} when only a visual zoom is needed.
#'
#' @param plot A ggplot, patchwork, or list of ggplots.
#' @param x Named list of arguments accepted by the selected ggplot2 x-axis
#'   scale function. Names must be unique, non-empty and non-missing;
#'   unambiguous partial names are matched to full argument names.
#'   Across repeated calls, the most recent value of a matched argument wins;
#'   \code{trans} and \code{transform} refer to the same setting.
#'   For example, \code{list(limits = c(4, 8), breaks = seq(4, 8, 1))}.
#'   \code{NULL} or \code{list()} leaves the axis unchanged. Explicit
#'   \code{NULL} child values are passed to the scale constructor.
#' @param y Like \code{x}, for the y-axis scale function.
#'
#' @return Same type as input.
#'
#' @examples
#' library(ggplot2)
#' p <- ggplot(iris, aes(Sepal.Length, Sepal.Width)) + geom_point()
#' fmt_scale(p, x = list(limits = c(4, 8), breaks = seq(4, 8, 1)))
#' fmt_scale(p, y = list(labels = scales::label_percent()))
#'
#' # Existing breaks and limits are kept when only labels change
#' p2 <- p + scale_x_continuous(limits = c(4, 8), breaks = 4:8)
#' fmt_scale(p2, x = list(labels = function(x) paste0(x, " cm")))
#'
#' @export
#' @family plot formatting
fmt_scale <- function(plot, x = NULL, y = NULL) {
  for (axis in c("x", "y")) {
    args <- if (axis == "x") x else y
    if (is.null(args)) next
    if (!is.list(args) || is.object(args) || !is.null(dim(args)))
      cli::cli_abort("{.arg {axis}} must be NULL or a named list.")
    if (!length(args)) next
    arg_names <- names(args)
    if (is.null(arg_names) || anyNA(arg_names) || any(arg_names == "") || anyDuplicated(arg_names))
      cli::cli_abort("{.arg {axis}} must be a list with unique, non-empty names.")
  }
  if (!length(x) && !length(y)) {
    invisible(.to_plot_list(plot))
    return(plot)
  }
  fmt_scale_one <- function(p) {
    scales_cloned <- FALSE
    defer_scale <- NULL
    for (axis in c("x", "y")) {
      args <- if (axis == "x") x else y
      if (is.null(args) || !length(args)) next
      scale <- p$scales$get_scales(axis)
      if (is.null(scale) && is.null(defer_scale)) {
        defer_scale <- .has_layer_data_function(p$layers)
      }
      pending_scale <- length(p$scales$.fmt_scale_args[[axis]]) ||
        !is.null(p$scales$.fmt_expand[[axis]])
      fn_name <- if (is.null(scale) && !defer_scale && !pending_scale)
        .detect_scale_type(p, axis, defer = TRUE) else NULL
      if (is.null(scale) && (defer_scale || is.null(fn_name))) {
        previous <- p$scales$.fmt_scale_args[[axis]] %||% list()
        pending <- utils::modifyList(previous, args, keep.null = TRUE)
        calls <- p$scales$.fmt_scale_calls[[axis]] %||%
          stats::setNames(rep.int(0L, length(previous)), names(previous))
        arg_names <- names(args)
        latest_call <- if (length(calls)) max(calls) else 0L
        sets_expansion <- any(startsWith("expand", arg_names))
        if (identical(pending, previous) &&
            all(calls[arg_names] == latest_call) &&
            (!sets_expansion || isTRUE(p$scales$.fmt_scale_last[[axis]]))) next
        calls[arg_names] <- latest_call + 1L
        if (!scales_cloned) {
          p$scales <- .clone_plot_scales(p$scales)
          scales_cloned <- TRUE
        }
        if (is.null(p$scales$.fmt_scale_parent))
          p$scales$.fmt_scale_parent <- p$scales$.fmt_expand_parent %||%
            .scale_inference_parent(p$scales)
        p$scales$.fmt_scale_args[[axis]] <- pending
        p$scales$.fmt_scale_calls[[axis]] <- calls[names(pending)]
        if (sets_expansion) p$scales$.fmt_scale_last[[axis]] <- TRUE
        p$scales$add_defaults <- .add_fmt_scale_defaults
        p$scales$add_missing <- .add_fmt_scale_missing
      } else if (!is.null(scale)) {
        fields <- .update_position_scale(scale, args, axis, .detect_scale_type(p, axis),
                                          fields_only = TRUE)
        # Callable ggproto members are wrapped on direct access.
        same <- vapply(names(fields), function(field) {
          original <- scale[[field]]
          if (inherits(original, "ggproto_method")) original <- environment(original)$f
          identical(original, fields[[field]])
        }, logical(1))
        changed <- names(fields)[!same]
        if (!length(changed)) next
        if (!scales_cloned) {
          p$scales <- .clone_plot_scales(p$scales)
          scales_cloned <- TRUE
        }
        scale <- p$scales$get_scales(axis)
        for (f in changed) scale[[f]] <- fields[[f]]
      } else {
        p <- p + .update_position_scale(NULL, args, axis, fn_name)
      }
    }
    p
  }

  info <- .to_plot_list(plot, recurse = TRUE)
  updated <- lapply(info$plots, fmt_scale_one)
  if (inherits(plot, "gg") && identical(updated, info$plots)) return(plot)
  .from_plot_list(updated, info$is_patchwork, info$is_single,
                  pw_orig = info$pw_orig, recurse = TRUE)
}

# ---- fmt_expand ----

#' Set axis expansion
#'
#' Applies \code{ggplot2::expansion()} to one or both axes, automatically
#' detecting the correct scale type. Existing position scales retain their
#' transformation, limits, breaks, labels, guides and secondary axes.
#' New scales are inferred from effective layer mappings and their data,
#' including variables captured in the mapping environment.
#' Function and formula layer data are resolved during normal plot building,
#' without executing the data function during formatting.
#' Function-call mappings are also deferred to plot building, preserving
#' random-number state and avoiding extra mapping calls. Their errors are
#' reported at build time with the original cause.
#' Active and lazy bindings in mapping environments are resolved during building.
#' Nested patchworks are updated recursively without changing their layout.
#' Ordinary mapping evaluation errors retain their original cause. Computed
#' statistic mappings retain ggplot2's native scale inference at build time.
#' Repeated calls with unchanged expansion reuse existing position scales.
#' When combined with \code{fmt_scale()}, deferred settings are retained;
#' the most recent explicit expansion setting takes precedence.
#' A coordinate system with \code{expand = FALSE} ignores scale expansion,
#' so such plots give a warning.
#'
#' @param plot A ggplot, patchwork, or list of ggplots.
#' @param mult Finite numeric expansion factor of length one or two. A scalar
#'   applies to both ends; two values specify lower and upper expansion.
#' @param add Finite numeric additive expansion of length one or two, with the
#'   same lower/upper convention as \code{mult}.
#'   Units are days for dates, seconds for date-times and times, and transformed
#'   scale units for other axes.
#' @param axis A character scalar, \code{"x"} or \code{"y"}, or
#'   \code{NULL} for both axes.
#'
#' @return Same type as input.
#'
#' @examples
#' library(ggplot2)
#' p <- ggplot(iris, aes(Sepal.Length, Sepal.Width)) + geom_point()
#' fmt_expand(p, mult = 0.05)
#' fmt_expand(p, add = c(0.5, 0), axis = "x")
#'
#' @export
#' @family plot formatting
fmt_expand <- function(plot, mult = 0, add = c(0, 0), axis = NULL) {
  if (!is.null(axis) && (!is.character(axis) || !is.null(dim(axis)) || length(axis) != 1L ||
      is.na(axis) || !axis %in% c("x", "y")))
    cli::cli_abort("`axis` must be 'x', 'y', or NULL.")

  for (arg in c("mult", "add")) {
    value <- get(arg)
    if (!is.numeric(value) || is.object(value) || !is.null(dim(value)))
      cli::cli_abort("{.arg {arg}} must be a plain numeric vector.")
  }
  expansion_setting <- ggplot2::expansion(add = add, mult = mult)
  if (any(!is.finite(expansion_setting)))
    cli::cli_abort("`mult` and `add` must contain only finite values.")

  axes <- if (is.null(axis)) c("x", "y") else axis
  coord_ignores <- FALSE
  fmt_expand_one <- function(p) {
    expand <- p$coordinates$expand
    if (is.numeric(expand) && all(expand %in% c(0, 1))) expand <- as.logical(expand)
    if (!coord_ignores && is.logical(expand) && length(expand) && !anyNA(expand)) {
      if (is.null(names(expand))) {
        sides <- rep_len(expand, 4L)
      } else {
        sides <- rep(TRUE, 4L)
        position <- match(names(expand), c("top", "right", "bottom", "left"))
        sides[position[!is.na(position)]] <- expand[!is.na(position)]
      }
      if (inherits(p$coordinates, "CoordFlip")) sides <- sides[c(2L, 1L, 4L, 3L)]
      disabled <- c(x = !any(sides[c(2L, 4L)]), y = !any(sides[c(1L, 3L)]))
      coord_ignores <<- any(disabled[axes])
    }
    scales_cloned <- FALSE
    defer_scale <- NULL
    for (ax in axes) {
      scale <- p$scales$get_scales(ax)
      if (is.null(scale) && is.null(defer_scale)) {
        defer_scale <- .has_layer_data_function(p$layers)
      }
      pending_scale <- length(p$scales$.fmt_scale_args[[ax]]) ||
        !is.null(p$scales$.fmt_expand[[ax]])
      fn_name <- if (is.null(scale) && !defer_scale && !pending_scale)
        .detect_scale_type(p, ax, defer = TRUE) else NULL
      if (!is.null(scale)) {
        if (identical(scale$expand, expansion_setting)) next
        if (!scales_cloned) {
          p$scales <- .clone_plot_scales(p$scales)
          scales_cloned <- TRUE
          scale <- p$scales$get_scales(ax)
        }
        scale$expand <- expansion_setting
      } else if (defer_scale || is.null(fn_name)) {
        if (identical(p$scales$.fmt_expand[[ax]], expansion_setting) &&
            !isTRUE(p$scales$.fmt_scale_last[[ax]])) next
        if (!scales_cloned) {
          p$scales <- .clone_plot_scales(p$scales)
          scales_cloned <- TRUE
        }
        if (is.null(p$scales$.fmt_expand_parent))
          p$scales$.fmt_expand_parent <- p$scales$.fmt_scale_parent %||%
            .scale_inference_parent(p$scales)
        p$scales$.fmt_expand[[ax]] <- expansion_setting
        p$scales$.fmt_scale_last[[ax]] <- FALSE
        p$scales$add_defaults <- .add_expansion_defaults
        p$scales$add_missing <- .add_expansion_missing
      } else {
        fn <- getExportedValue("ggplot2", fn_name)
        p <- p + fn(expand = expansion_setting)
      }
    }
    p
  }

  info <- .to_plot_list(plot, recurse = TRUE)
  updated <- lapply(info$plots, fmt_expand_one)
  if (coord_ignores) {
    cli::cli_warn(c("A coordinate system with {.code expand = FALSE} ignores scale expansion.",
                    i = "Remove that setting for {.fn fmt_expand} to take effect."))
  }
  if (inherits(plot, "gg") && identical(updated, info$plots)) return(plot)
  .from_plot_list(updated, info$is_patchwork, info$is_single,
                  pw_orig = info$pw_orig, recurse = TRUE)
}

# ---- fmt_boxplot ----

# Keep returned layers outside the source-resolution environment.
.fmt_boxplot_layer <- function(args) {
  force(args)
  if (inherits(args[["position"]], "Position")) {
    args$position <- .clone_plot_position(args[["position"]])
  }
  params <- lapply(names(args), function(nm) call("[[", quote(args), nm))
  names(params) <- names(args)
  call <- rlang::call2("geom_boxplot", !!!params, .ns = "ggplot2")
  call_env <- list2env(list(args = args), parent = baseenv())
  rm(args)
  layer <- eval(call, call_env)
  # Native construction has materialized all layer arguments.
  rm(list = "args", envir = call_env)
  layer
}

#' Overlay a boxplot layer
#'
#' Adds \code{geom_boxplot} on top of existing layers (e.g. violin, jitter).
#' Outliers are suppressed by default.
#'
#' @param plot A ggplot, patchwork, or list of ggplots.
#' @param boxplot.args Named list with unique, non-empty names, or \code{NULL},
#'   of arguments passed to
#'   \code{ggplot2::geom_boxplot}. Defaults include \code{width = 0.3},
#'   \code{alpha = 0.2}, \code{na.rm = TRUE} and \code{outlier.shape = NA}.
#'   Defaults apply only to omitted arguments. Explicit values, including
#'   \code{NULL}, retain native ggplot2 behaviour and validation.
#'   A supplied \code{mapping} must be created by \code{ggplot2::aes()}.
#'   Supplied position objects and their inherited settings are copied
#'   separately for each plot leaf.
#'   Names are matched exactly. Unrecognized arguments follow the native
#'   validation and warnings of \code{ggplot2::geom_boxplot()}.
#' @param inherit.aes A single \code{TRUE} or \code{FALSE}: whether to inherit
#'   aesthetics from the parent plot. Takes precedence over the same argument
#'   inside \code{boxplot.args}.
#'
#' @details With \code{inherit.aes = FALSE}, explicit \code{data} and
#'   \code{mapping} in \code{boxplot.args} are retained. Missing data and
#'   position mappings follow sources used by existing layers. Parent settings
#'   are tried first when a non-blank eligible layer inherits its data and position
#'   mappings unchanged; otherwise eligible layers are tried before the parent.
#'   Explicit data do not change this mapping-source order.
#'   Empty automatic data frames are skipped; explicit empty data are retained.
#'   Mappings without a data frame follow native build-time evaluation, allowing
#'   position vectors defined in the mapping environment.
#'   The first source with a position mapping is used, including single-axis
#'   sources; later two-axis layers do not take priority. Only x and y
#'   mappings are copied automatically; other mappings must be supplied explicitly.
#'   Automatic positions omit computed-statistic and after-scale mappings.
#'   Staged source mappings use their raw-data expression, including stages
#'   nested inside other expressions. Explicit boxplot mappings retain all
#'   evaluation stages.
#'   Explicit \code{x = NULL} or \code{y = NULL} mappings remain cleared.
#'   Scalar fixed x or y positions in source layers are also supplied as constant
#'   mappings before computing statistics. Explicit boxplot position arguments
#'   and mappings take precedence; fixed position vectors are not copied.
#'   Automatic layer lookup skips text, label, segment, curve and reference-line
#'   geoms. Supply explicit data and mappings to use such sources.
#'   Blank layers are tried after other eligible layers and remain available as
#'   fallback sources. Point annotations share the same geom as sample points;
#'   supply explicit data and mappings when their source order is ambiguous.
#'   For \code{stat = "identity"} or \code{ggplot2::StatIdentity}, an explicit
#'   mapping is passed unchanged, without adding raw-data position mappings.
#'   Without an explicit mapping, the first source whose mappings and explicit
#'   fixed summary arguments provide a complete vertical or
#'   horizontal summary is used. Its group mapping is retained when present.
#'   Notch boundaries and relative widths are also copied when
#'   \code{notch = TRUE} and \code{varwidth = TRUE}, respectively.
#'   Source outlier mappings are copied when \code{outlier.shape} is supplied
#'   explicitly, unless \code{outliers = FALSE} disables them.
#'   An unresolved source raises an error without restoring aesthetic inheritance.
#'   Data functions and formulas are evaluated only during normal plot building.
#'   Nested patchworks are traversed recursively while preserving layouts,
#'   annotations and plot-list names. Spacers, guide areas, wrapped grobs and
#'   inset overlays are skipped.
#'
#' @return Same type as input.
#'
#' @examples
#' library(ggplot2)
#' p <- ggplot(iris, aes(Species, Sepal.Length)) + geom_violin()
#' fmt_boxplot(p)
#' fmt_boxplot(p, boxplot.args = list(width = 0.2, alpha = 0.5))
#'
#' @export
#' @family plot formatting
fmt_boxplot <- function(plot,
                        boxplot.args = list(),
                        inherit.aes = TRUE) {
  if (!is.logical(inherit.aes) || !is.null(dim(inherit.aes)) || length(inherit.aes) != 1L || is.na(inherit.aes)) {
    cli::cli_abort("{.arg inherit.aes} must be a single TRUE or FALSE.")
  }
  boxplot.args <- boxplot.args %||% list()
  arg_names <- names(boxplot.args)
  if (!is.list(boxplot.args) || is.object(boxplot.args) || !is.null(dim(boxplot.args)) ||
      length(boxplot.args) > 0L && (is.null(arg_names) || anyNA(arg_names) ||
        any(!nzchar(trimws(arg_names))) || anyDuplicated(arg_names) != 0L)) {
    cli::cli_abort(paste("{.arg boxplot.args} must be NULL or a named list",
                        "with unique, non-empty names."))
  }
  mapping <- boxplot.args[["mapping"]]
  if (!is.null(mapping) && !inherits(mapping, c("uneval", "ggplot2::mapping"))) {
    cli::cli_abort("{.arg boxplot.args$mapping} must be created by {.fn ggplot2::aes}.")
  }

  # Set sensible defaults
  defaults <- list(width = 0.3, alpha = 0.2, na.rm = TRUE)
  for (nm in names(defaults)) {
    if (!(nm %in% arg_names)) boxplot.args[[nm]] <- defaults[[nm]]
  }
  if (!("outlier.shape" %in% names(boxplot.args))) boxplot.args$outlier.shape <- NA
  boxplot.args$inherit.aes <- inherit.aes
  stat <- boxplot.args[["stat"]]
  orientation <- boxplot.args[["orientation"]]
  if (is.character(orientation)) orientation <- unname(orientation)
  identity_stat <- (is.character(stat) && identical(unname(stat), "identity")) ||
    inherits(stat, "StatIdentity")
  keep_mapping <- identity_stat && !is.null(mapping)
  x_given <- !is.null(mapping[["x"]]) || !is.null(boxplot.args[["x"]])
  y_given <- !is.null(mapping[["y"]]) || !is.null(boxplot.args[["y"]])
  resolve_source <- !inherit.aes && (is.null(boxplot.args[["data"]]) ||
    inherits(boxplot.args[["data"]], "waiver") ||
    !(keep_mapping || (x_given && y_given)))
  positions <- c("x", "y")
  if (identity_stat) {
    positions <- c(positions, "ymin", "lower", "middle", "upper", "ymax",
                   "xmin", "xlower", "xmiddle", "xupper", "xmax", "group")
    if (isTRUE(boxplot.args[["notch"]])) {
      positions <- c(positions, "notchlower", "notchupper")
    }
    if (isTRUE(boxplot.args[["varwidth"]])) positions <- c(positions, "relvarwidth")
    if ("outlier.shape" %in% arg_names && !identical(boxplot.args[["outliers"]], FALSE)) {
      positions <- c(positions, "outliers")
    }
  }

  is_late <- function(expr) {
    if (rlang::is_missing(expr)) return(FALSE)
    if (is.symbol(expr)) return(grepl("^\\.\\..+\\.\\.$", as.character(expr)))
    if (!is.call(expr)) return(FALSE)
    if (any(rlang::call_name(expr) %in%
        c("after_stat", "stat", "after_scale", "stage", "from_theme"))) return(TRUE)
    for (part in as.list(expr)[-1L]) if (is_late(part)) return(TRUE)
    FALSE
  }
  raw_start <- function(expr) {
    if (rlang::is_missing(expr)) return(rlang::missing_arg())
    if (!is.call(expr)) return(expr)
    if (identical(rlang::call_name(expr), "stage")) {
      start <- match.call(ggplot2::stage, expr)[["start"]]
      if (!is.null(start)) return(raw_start(start))
      return(expr)
    }
    parts <- as.list(expr)
    parts[-1L] <- lapply(parts[-1L], raw_start)
    as.call(parts)
  }

  fmt_boxplot_one <- function(p) {
    if (!inherits(p, "ggplot")) {
      cli::cli_abort("Input must be a ggplot, patchwork, or list of ggplots.")
    }
    args <- boxplot.args
    if (resolve_source && inherits(args[["data"]], "waiver")) args["data"] <- list(NULL)
    if (resolve_source) {
      resolved <- NULL
      requested_columns <- character()
      layers <- Filter(function(layer) !inherits(layer$geom, c("GeomText", "GeomLabel",
        "GeomSegment", "GeomCurve", "GeomAbline", "GeomHline", "GeomVline")), p$layers)
      requested_axes <- intersect(positions, names(mapping))
      if (is.null(args[["data"]]) && length(requested_axes)) {
        for (axis in requested_axes) {
          expr <- rlang::get_expr(mapping[[axis]])
          column <- if (is.symbol(expr)) {
            name <- as.character(expr)
            if (name %in% names(p$data) || any(vapply(layers, function(layer) {
              is.data.frame(layer$data) && name %in% names(layer$data)
            }, logical(1L)))) name
          } else if (is.call(expr) && length(expr) == 3L && identical(expr[[2L]], quote(.data))) {
            if (identical(expr[[1L]], quote(`[[`)) && is.character(expr[[3L]])) expr[[3L]] else
              if (identical(expr[[1L]], quote(`$`)) && is.symbol(expr[[3L]])) as.character(expr[[3L]])
          }
          requested_columns <- c(requested_columns, column)
        }
      }
      blank <- vapply(layers, function(layer) inherits(layer$geom, "GeomBlank"), logical(1))
      parent_used <- !length(layers) || any(vapply(layers[!blank], function(layer) {
        (is.null(layer$data) || inherits(layer$data, "waiver")) &&
          isTRUE(layer$inherit.aes) &&
          !any(positions %in% c(names(layer$mapping), names(layer$aes_params)))
      }, logical(1)))
      layers <- c(layers[!blank], layers[blank])
      sources <- if (parent_used) {
        c(list(NULL), layers)
      } else c(layers, list(NULL))
      for (layer in sources) {
        pd <- p$data
        pm <- if (is.null(layer) || isTRUE(layer$inherit.aes)) {
          p$mapping
        } else ggplot2::aes()
        if (!is.null(layer)) {
          layer_data <- layer$data
          if (!is.null(layer_data) && !inherits(layer_data, "waiver")) pd <- layer_data
          layer_mapping <- layer$mapping
          mapping_names <- names(layer_mapping)
          fixed_values <- layer$aes_params
          for (axis in positions) {
            if (axis %in% mapping_names) pm[[axis]] <- layer_mapping[[axis]]
            fixed <- fixed_values[[axis]]
            if (!(axis %in% arg_names) && is.atomic(fixed) && length(fixed) == 1L) {
              pm[[axis]] <- fixed
            }
          }
        }
        pd <- args[["data"]] %||% pd
        if (is.function(pd)) pd <- unclass(pd)
        if (is.null(pd) || inherits(pd, "waiver")) pd <- NULL
        if (is.null(args[["data"]]) && is.data.frame(pd) &&
            (nrow(pd) == 0L || !all(requested_columns %in% names(pd)))) next
        mapping <- args[["mapping"]] %||% ggplot2::aes()
        if (!keep_mapping) {
          for (axis in positions) {
            if (axis %in% names(mapping)) next
            candidate <- pm[[axis]]
            expr <- rlang::get_expr(candidate)
            raw <- raw_start(expr)
            if (!identical(raw, expr)) {
              expr <- raw
              candidate <- rlang::new_quosure(expr,
                rlang::get_env(candidate, default = baseenv()))
            }
            if (!is_late(expr)) mapping[[axis]] <- candidate
          }
        }
        if (identity_stat && !keep_mapping) {
          available <- c(names(mapping)[!vapply(mapping, is.null, logical(1))],
                         names(args)[!vapply(args, is.null, logical(1))])
          vertical <- !identical(orientation, "y") &&
            all(c("x", "ymin", "lower", "middle", "upper", "ymax") %in% available)
          horizontal <- !identical(orientation, "x") &&
            all(c("y", "xmin", "xlower", "xmiddle", "xupper", "xmax") %in% available)
          if (!vertical && !horizontal) next
        }
        if (keep_mapping || !is.null(mapping[["x"]]) || !is.null(mapping[["y"]])) {
          resolved <- list(data = pd, mapping = mapping)
          break
        }
      }
      if (is.null(resolved)) {
        cli::cli_abort(c("Cannot resolve boxplot data and position mappings.",
                        "i" = "Supply {.arg boxplot.args} with data and mapping."))
      }
      args$data <- resolved$data
      args$mapping <- resolved$mapping
    } else if (!inherit.aes && is.function(args[["data"]])) {
      args$data <- unclass(args[["data"]])
    }
    p + .fmt_boxplot_layer(args)
  }

  if (is.list(plot) && !inherits(plot, "gg")) .to_plot_list(plot)
  .map_plot_leaves(plot, fmt_boxplot_one)
}
