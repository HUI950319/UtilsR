# =============================================================================
# fmt_raster.R -- Rasterize plot panels to shrink PDF output
# =============================================================================
#
# Architecture (4 layers):
#
#   L1  fmt_raster(plot, method, dpi, width, height, ...)   -- public API
#         |   method = "ggrastr" (default) | "ragg" | "image"
#         +-- L2  .fmt_raster_ggrastr()   re-wrap layers through ggrastr
#         |     +-- L3  .opaque_raster_layer()   ggrastr layer drawn opaque
#         +-- L2  .fmt_raster_ragg()      render panel grobs through ragg
#         |     +-- L3  .resolve_panel_size()     physical panel dimensions
#         |     +-- L3  .rasterize_panel_grob()   grob -> raster grob
#         |           +-- L4  .is_text_grob()     keep text grobs vector
#         +-- L2  .fmt_raster_image()     whole plot, text included -> raster
# =============================================================================

#' Rasterize Plot Panels
#'
#' Rasterize geometric layers (points, lines, polygons) in ggplot panels to
#' reduce PDF/SVG file size, while keeping text, axes, and legends as vectors.
#' The `"image"` method instead renders the whole plot, text included, into
#' one image for fast on-screen redrawing.
#'
#' Three backends are available:
#' \describe{
#'   \item{\code{"ggrastr"}}{Wraps the plot's point and tile layers (as
#'     \code{geom_point()}, \code{geom_jitter()} and \code{geom_tile()} draw)
#'     with \code{ggrastr::rasterise()}, which rasterizes them at render
#'     time, as ggrastr does by default. Other layers, such as lines, bars,
#'     polygons, text and custom annotations, and theme elements remain
#'     vectors: they are few objects, which as an image only make a PDF
#'     larger. The raster is redrawn on every render, so on screen it can be
#'     slower than the vector plot. Each raster is drawn after an empty
#'     opaque polygon, so that \code{pdf()} does not paint it with the
#'     transparency of the grob before it; a repeated call rasterizes a
#'     layer once, at the latest \code{dpi}.}
#'   \item{\code{"ragg"}}{Captures panel geometry in memory via
#'     \code{ragg::agg_capture()} and inserts it as a \code{rasterGrob}.
#'     Text/label grobs inside the panel are automatically detected and kept
#'     as vectors. Uses the specified panel dimensions or the current device's
#'     grid layout when dimensions are \code{NULL}, then fixes the panel size.}
#'   \item{\code{"image"}}{Draws the whole plot once via
#'     \code{ragg::agg_capture()} and returns it as a single
#'     \code{rasterGrob}. Text is rasterized too, so the result redraws quickly
#'     (for example on every resize of the RStudio Plots pane) even when the
#'     plot is dominated by text, such as a forest-plot table, which the other
#'     backends keep as vectors. Use it for on-screen previews, not for
#'     publication export.}
#' }
#'
#' @param plot A ggplot, patchwork, or list containing either type. For
#'   \code{method = "image"}, also a grob, a recorded base plot
#'   (\code{grDevices::recordPlot()}) or any object its print method draws,
#'   such as a forestplot; only a plain list holds several plots.
#' @param method Rasterization backend: \code{"ggrastr"} (default, simple
#'   layer-level), \code{"ragg"} (panel-level, also fixes panel size), or
#'   \code{"image"} (the whole plot as one raster).
#' @param dpi Positive finite numeric scalar. Rasterization resolution in dots
#'   per inch. Default 300.
#' @param width,height Panel width and height for \code{method = "ragg"}.
#'   Positive finite numeric scalar, or one value per panel in depth-first
#'   gtable order (column-major for grid facets). Panels sharing layout cells
#'   must have consistent dimensions, and nested plots must fit their layout.
#'   Ignored when \code{method = "ggrastr"}. If \code{NULL} (default), panel
#'   dimensions are resolved from the current device's grid layout. With no
#'   open device, the width and height from \code{grDevices::pdf.options()}
#'   are used as the available plot size. For \code{method = "image"}, a
#'   single positive value each giving the size of the whole image; a
#'   \code{NULL} dimension takes the open device's size (or
#'   \code{pdf.options()}).
#' @param units Units for \code{width}/\code{height}: \code{"in"} (default),
#'   \code{"cm"}, or \code{"mm"}.
#' @param dev Character. Graphics device for \code{ggrastr::rasterise()}.
#'   Default \code{"ragg"} (high-quality anti-aliasing). Only used when
#'   \code{method = "ggrastr"}.
#' @param bg Character. Background colour for panel rendering.
#'   Default \code{"transparent"}. Used when \code{method} is \code{"ragg"}
#'   or \code{"image"}.
#'
#' @return The \code{"ggrastr"} backend preserves the input type. The
#'   \code{"ragg"} backend returns a patchwork-wrapped gtable with a
#'   \code{size} attribute: a list with \code{width}, \code{height}, and
#'   \code{units} describing the complete fixed plot dimensions. The
#'   \code{"image"} backend returns a patchwork-wrapped \code{rasterGrob}
#'   without plot margins, with the same \code{size} attribute for the
#'   rendered image. For list inputs, returns a corresponding list and
#'   preserves its names.
#'
#' @details
#' The \code{"ragg"} backend renders geometry immediately. Apply data,
#' scale, theme, and layer changes before calling this function. For export,
#' use the dimensions in the returned \code{size} attribute to retain the
#' fixed layout. The \code{"ggrastr"} backend rasterizes when the plot is
#' drawn and continues to use the output device's layout.
#'
#' Panels with clipping disabled are kept as vectors, with a warning, to
#' preserve geometry drawn outside the panel. They do not receive the file-size
#' benefit of rasterization.
#'
#' \subsection{How \code{"ragg"} preserves text}{
#' The function inspects each grob child inside a panel. Children whose own
#' name or class identifies text/labels, or whose descendants contain text,
#' are kept as vectors, as are the panel's background grid and border. Mixed
#' text/geometry trees are retained together to preserve their internal
#' layout. Custom panel gTree subclasses remain vector to preserve their
#' drawing methods. Panels with grid masks stay vector to preserve per-child
#' alpha. An ordinary viewport alone does not prevent rasterization. Empty grobs are
#' dropped. Other children (points, lines, polygons, raster, etc.) are
#' captured in contiguous runs and inserted as \code{rasterGrob} objects,
#' each after an empty opaque polygon so that \code{pdf()} does not draw it
#' with the transparency of the grob before it. Vector text and rasterized
#' geometry retain their original draw order, including text covered by a
#' later geometric layer.
#' }
#'
#' @seealso [grob_as()], [ggrastr::rasterise()]
#'
#' @md
#' @examplesIf requireNamespace("ggrastr", quietly = TRUE) && requireNamespace("ragg", quietly = TRUE)
#' library(ggplot2)
#'
#' set.seed(42)
#' df <- data.frame(x = rnorm(5000), y = rnorm(5000))
#' p <- ggplot(df, aes(x, y)) + geom_point(alpha = 0.3) + ggtitle("Demo")
#'
#' # ggrastr backend (simple)
#' p_ggrastr <- fmt_raster(p, dpi = 150)
#' p_ggrastr
#'
#' # ragg backend (panel-level, also fixes panel size)
#' p_ragg <- fmt_raster(p, method = "ragg", width = 4, height = 3)
#' p_ragg
#'
#' # image backend (whole plot, text included, for fast on-screen redraws)
#' p_image <- fmt_raster(p, method = "image", dpi = 72, width = 4, height = 3)
#' p_image
#'
#' \donttest{
#' # Works with patchwork
#' library(patchwork)
#' p2 <- ggplot(df, aes(x)) + geom_histogram(bins = 30)
#' p_nested <- fmt_raster((p | p2) / p, method = "ragg", dpi = 150)
#' p_nested
#' }
#'
#' @export
#' @family plot formatting
fmt_raster <- function(
    plot,
    method  = c("ggrastr", "ragg", "image"),
    dpi     = 300,
    width   = NULL,
    height  = NULL,
    units   = c("in", "cm", "mm"),
    dev     = "ragg",
    bg      = "transparent"
) {
  method <- match.arg(method)
  units  <- match.arg(units)
  if (!is.numeric(dpi) || is.object(dpi) || !is.null(dim(dpi)) ||
      length(dpi) != 1L || !is.finite(dpi) || dpi <= 0) {
    cli::cli_abort("{.arg dpi} must be a positive finite numeric scalar.")
  }

  if (method %in% c("ragg", "image")) {
    for (arg in c("width", "height")) {
      value <- if (arg == "width") width else height
      if (inherits(value, "unit")) {
        cli::cli_abort(c(
          "{.arg {arg}} must contain positive finite numeric values.",
          i = "Specify the measurement unit with {.arg units}."
        ))
      }
      if (!is.null(value) && (!is.numeric(value) || is.object(value) || !is.null(dim(value)) ||
                              length(value) == 0L ||
                              any(!is.finite(value)) || any(value <= 0))) {
        cli::cli_abort("{.arg {arg}} must be a vector of positive finite numeric values.")
      }
      if (method == "image" && length(value) > 1L) {
        cli::cli_abort("{.arg {arg}} must be a single value for {.code method = \"image\"}.")
      }
    }
    if (length(bg) != 1L || !is.null(dim(bg)) ||
        !(is.character(bg) || (is.numeric(bg) && !is.object(bg)) || identical(bg, NA)) ||
        !tryCatch({ grDevices::col2rgb(bg, alpha = TRUE); TRUE },
                    error = function(e) FALSE, warning = function(w) FALSE)) {
      cli::cli_abort("{.arg bg} must be one valid R colour or NA.")
    }
  }

  if (is.list(plot) && !is.object(plot) && !is.null(dim(plot))) {
    cli::cli_abort("Plot lists must be one-dimensional.")
  }
  if (method == "ggrastr") {
    return(.fmt_raster_ggrastr(plot, dpi = dpi, dev = dev))
  }
  if (method == "image") {
    return(.fmt_raster_image(plot, dpi = dpi, width = width, height = height,
                             units = units, bg = bg))
  }

  # method == "ragg"
  .fmt_raster_ragg(plot, dpi = dpi, width = width, height = height,
                   units = units, bg = bg)
}


# ============================================================================
# Backend 1: ggrastr -- layer-level rasterization
# ============================================================================

#' @noRd
.fmt_raster_ggrastr <- function(plot, dpi, dev) {
  rasterizer_ready <- FALSE
  raster_one <- function(p) {
    # Points and tiles, as ggrastr's own default: lines, bars and polygons are
    # few objects, and as images they only make a PDF larger.
    layers <- p$layers
    targets <- which(vapply(layers, function(layer) {
      inherits(layer$geom, c("GeomPoint", "GeomTile"))
    }, logical(1)))
    if (!length(targets)) return(p)
    if (identical(p$coordinates$clip, "off")) {
      cli::cli_warn("Plots with clipping disabled are kept as vectors to preserve geometry outside the panel.")
      return(p)
    }
    if (!rasterizer_ready) {
      if (!is.character(dev) || !is.null(dim(dev)) || length(dev) != 1L || is.na(dev))
        cli::cli_abort("{.arg dev} must be a single graphics device name.")
      if (!requireNamespace("ggrastr", quietly = TRUE)) {
        cli::cli_abort("Package {.pkg ggrastr} is required for {.code method = \"ggrastr\"}.")
      }
      rasterizer_ready <<- TRUE
    }
    layers[targets] <- lapply(layers[targets], .opaque_raster_layer,
                               dpi = dpi, dev = dev)
    p$layers <- layers
    p
  }

  if (inherits(plot, "patchwork")) return(.map_plot_leaves(plot, raster_one))
  if (inherits(plot, "gg")) return(raster_one(plot))
  info <- .to_plot_list(plot)
  updated <- lapply(info$plots, .map_plot_leaves, fun = raster_one)
  if (identical(updated, info$plots)) return(plot)
  .from_plot_list(updated, info$is_patchwork, info$is_single,
                  pw_orig = info$pw_orig)
}


# ============================================================================
# Backend 2: ragg -- panel-level rasterization (thisplot-style)
# ============================================================================

#' @noRd
.fmt_raster_ragg <- function(plot, dpi, width, height, units, bg) {
  if (!requireNamespace("ragg", quietly = TRUE)) {
    cli::cli_abort("Package {.pkg ragg} is required for {.code method = \"ragg\"}.")
  }
  if (is.list(plot) && !grid::is.grob(plot) && !inherits(plot, c("gg", "gtable"))) {
    plots <- .to_plot_list(plot)$plots
    return(lapply(plots, function(p) {
      .fmt_raster_ragg(p, dpi = dpi, width = width, height = height,
                       units = units, bg = bg)
    }))
  }

  if (!inherits(plot, c("ggplot", "patchwork", "gtable"))) {
    cli::cli_abort(c("Panel rasterization requires a ggplot, patchwork, or gtable.",
                    i = "Use {.code method = \"image\"} for a standalone grob."))
  }
  panel_indices <- function(gt) {
    indices <- grep("^panel(-[0-9]+)*$", gt$layout$name)
    if (!length(indices)) return(indices)
    if (length(indices) == 1L) {
      if (inherits(gt$grobs[[indices]], c("zeroGrob", "null"))) return(integer())
      return(indices)
    }
    indices[!vapply(gt$grobs[indices], inherits, logical(1), c("zeroGrob", "null"))]
  }
  plan_panels <- function(gt) {
    indices <- panel_indices(gt)
    nested <- which(vapply(gt$grobs, inherits, logical(1), "gtable"))
    children <- list()
    if (length(nested)) {
      previous <- previous_plan <- NULL
      children <- lapply(gt$grobs[nested], function(child) {
        if (rlang::is_reference(child, previous)) return(previous_plan)
        previous <<- child
        previous_plan <<- plan_panels(child)
        previous_plan
      })
      counts <- vapply(children, `[[`, integer(1), "count")
      keep <- counts > 0L
      if (!all(keep)) {
        nested <- nested[keep]
        children <- children[keep]
        counts <- counts[keep]
      }
    }
    if (!length(nested)) {
      return(list(indices = indices, nested = nested, children = children,
        positions = seq_along(indices), offsets = integer(), count = length(indices)))
    }
    # A table entry can be both a panel and a parent. Visit the panel first.
    if (length(nested) == 1L) {
      after <- indices > nested
      return(list(indices = indices, nested = nested, children = children,
        positions = seq_along(indices) + counts * after,
        offsets = length(indices) - sum(after), count = length(indices) + counts))
    }
    if (length(gt$grobs) > 16L * (length(indices) + length(nested))) {
      preceding <- c(0L, cumsum(counts))
      return(list(indices = indices, nested = nested, children = children,
        positions = seq_along(indices) + preceding[findInterval(indices - 1L, nested) + 1L],
        offsets = preceding[seq_along(nested)] + findInterval(nested, indices),
        count = length(indices) + preceding[length(preceding)]))
    }
    sizes <- integer(length(gt$grobs))
    sizes[nested] <- counts
    sizes[indices] <- sizes[indices] + 1L
    preceding <- cumsum(c(0L, sizes))
    list(indices = indices, nested = nested, children = children,
         positions = preceding[indices] + 1L,
         offsets = preceding[nested] + as.integer(nested %in% indices),
         count = preceding[length(preceding)])
  }
  check_dimensions <- function(panel_total) {
    for (arg in c("width", "height")) {
      value <- if (arg == "width") width else height
      if (!is.null(value) && !length(value) %in% c(1L, panel_total)) {
        cli::cli_abort("Length of {.arg {arg}} must be 1 or {panel_total} (number of panels).")
      }
    }
  }
  direct <- inherits(plot, "gtable") && !inherits(plot, "patchwork")
  plan <- if (direct) plan_panels(plot)
  if (direct) {
    check_dimensions(plan$count)
    if (!plan$count) {
      cli::cli_warn("No panels detected. Returning plot as-is.")
      return(plot)
    }
  }
  target_unit <- if (units == "in") "inches" else units
  native_unit <- function(x) {
    inherits(x, "simpleUnit") && length(x) > 0L && grid::unitType(x[1L]) == target_unit
  }
  fixed_table <- direct && !length(plan$nested) && native_unit(plot$widths) && native_unit(plot$heights) &&
    all(vapply(plot$grobs[plan$indices], function(g) is.null(g$vp), logical(1L)))
  if (!fixed_table) {
    original_device <- grDevices::dev.cur()
    device_size <- if (original_device == 1L) {
      unlist(grDevices::pdf.options()[c("width", "height")], use.names = FALSE)
    } else {
      grDevices::dev.size("in")
    }
    # Measure on a private device to preserve the caller's viewport.
    .agg_capture(width = ceiling(device_size[1] * 72),
                 height = ceiling(device_size[2] * 72), units = "px",
                 res = 72, background = "transparent")
    measurement_device <- grDevices::dev.cur()
    on.exit({
      if (measurement_device %in% grDevices::dev.list()) {
        grDevices::dev.off(measurement_device)
      }
      if (original_device %in% grDevices::dev.list()) grDevices::dev.set(original_device)
    }, add = TRUE)
    grid::pushViewport(grid::viewport(width = grid::unit(device_size[1], "in"),
                                      height = grid::unit(device_size[2], "in")))
  }

  # Convert to gtable
  gtable <- if (inherits(plot, "patchwork")) {
    patchwork::patchworkGrob(plot)
  } else {
    grob_as(plot)
  }
  if (!inherits(gtable, "gtable")) {
    cli::cli_abort("Cannot convert input to a gtable.")
  }

  unclipped_panels <- FALSE
  if (!direct) {
    plan <- plan_panels(gtable)
    check_dimensions(plan$count)
    if (!plan$count) {
      cli::cli_warn("No panels detected. Returning plot as-is.")
      return(plot)
    }
  }
  physical_units <- c("inches", "cm", "mm", "points", "picas", "bigpts", "dida", "cicero", "scaledpts")
  full_cell <- grid::unit(1, "npc")
  raster_table <- function(gtable, plan, offset = 0L) {
    if (!fixed_table) {
      grid::pushViewport(grid::viewport(layout = grid::grid.layout(
        nrow = length(gtable$heights), ncol = length(gtable$widths),
        widths = gtable$widths, heights = gtable$heights, respect = gtable$respect
      )))
      on.exit(grid::popViewport(), add = TRUE)
    }
    # Freeze every cell so nested tables contribute to the complete plot size.
    cell_sizes <- list()
    for (dim in c("width", "height")) {
      key <- paste0(dim, "s")
      spec <- gtable[[key]]
      convert_fn <- if (dim == "width") grid::convertWidth else grid::convertHeight
      simple <- inherits(spec, "simpleUnit") && length(spec) > 0L
      stored_units <- grid::unitType(if (simple) spec[1L] else spec)
      fixed <- stored_units %in% physical_units
      sizes <- if (simple && stored_units == target_unit) {
        as.numeric(spec)
      } else if (all(fixed)) {
        convert_fn(spec, units, valueOnly = TRUE)
      } else {
        values <- numeric(length(spec))
        # Physical cells do not depend on the layout viewport, even when
        # other cells on the same axis use relative or grob-based units.
        if (any(fixed)) values[fixed] <- convert_fn(spec[fixed], units, valueOnly = TRUE)
        cells <- if (simple) seq_along(spec) else which(!fixed)
        values[cells] <- vapply(cells, function(cell) {
          vp <- if (dim == "width") grid::viewport(layout.pos.col = cell) else
            grid::viewport(layout.pos.row = cell)
          grid::pushViewport(vp)
          on.exit(grid::popViewport(), add = TRUE)
          convert_fn(full_cell, units, valueOnly = TRUE)
        }, numeric(1))
        values
      }
      cell_sizes[[dim]] <- sizes
      unchanged <- simple && stored_units == target_unit &&
        identical(class(spec), c("simpleUnit", "unit", "unit_v2")) &&
        all(names(attributes(spec)) %in% c("unit", "class"))
      if (!unchanged) gtable[[key]] <- grid::unit(sizes, units)
    }
    nested <- plan$nested
    layout <- gtable$layout
    for (i in seq_along(nested)) {
      idx <- nested[i]
      grid::pushViewport(grid::viewport(layout.pos.row = layout$t[idx]:layout$b[idx],
                                        layout.pos.col = layout$l[idx]:layout$r[idx]))
      gtable$grobs[[idx]] <- raster_table(gtable$grobs[[idx]], plan$children[[i]],
                                         offset + plan$offsets[i])
      grid::popViewport()
    }

    indices <- plan$indices
    if (length(indices)) {
      positions <- offset + plan$positions
      widths <- if (length(width) > 1L) width[positions] else width
      heights <- if (length(height) > 1L) height[positions] else height
      panel_w <- .resolve_panel_size(gtable, indices, "width", widths, units,
                                     cell_sizes = cell_sizes[["width"]])
      panel_h <- .resolve_panel_size(gtable, indices, "height", heights, units,
                                     cell_sizes = cell_sizes[["height"]])

      # Shared columns/rows must have one consistent physical dimension.
      for (dim in c("width", "height")) {
        requested <- if (dim == "width") widths else heights
        if (is.null(requested)) next
        values <- if (dim == "width") panel_w else panel_h
        key <- paste0(dim, "s")
        from <- layout[[if (dim == "width") "l" else "t"]][indices]
        to <- layout[[if (dim == "width") "r" else "b"]][indices]
        uniform_request <- length(requested) == 1L ||
          isTRUE(requested[[1L]] == requested[[length(requested)]] && min(requested) == max(requested))
        if (identical(from, to)) {
          if (uniform_request) {
            cells <- unique(from)
            gtable[[key]][cells] <- grid::unit(rep.int(requested[1L], length(cells)), units)
            next
          }
          if (!anyDuplicated(from)) {
            gtable[[key]][from] <- grid::unit(values, units)
          } else {
            # Compare successive requests in each cell's original order.
            by_cell <- order(from, method = "radix")
            cells <- from[by_cell]
            cell_values <- values[by_cell]
            shared <- cells[-1L] == cells[-length(cells)]
            if (any(abs(diff(cell_values)[shared]) > 1e-8)) {
              cli::cli_abort("{.arg {dim}} values for panels sharing layout cells must agree.")
            }
            last <- !duplicated(cells, fromLast = TRUE)
            gtable[[key]][cells[last]] <- grid::unit(cell_values[last], units)
          }
          next
        }
        if (uniform_request && length(from) >= 8L &&
            isTRUE(from[[1L]] == from[[length(from)]] && to[[1L]] == to[[length(to)]] &&
                   min(from) == max(from) && min(to) == max(to))) {
          cells <- seq.int(from[[1L]], to[[1L]])
          gtable[[key]][cells] <- grid::unit(rep.int(requested[[1L]] / length(cells), length(cells)), units)
          next
        }
        assigned <- rep(NA_real_, length(gtable[[key]]))
        for (i in seq_along(indices)) {
          idx <- indices[i]
          cells <- if (dim == "width") gtable$layout$l[idx]:gtable$layout$r[idx] else
            gtable$layout$t[idx]:gtable$layout$b[idx]
          value <- values[i] / length(cells)
          previous <- assigned[cells]
          if (any(!is.na(previous) & abs(previous - value) > 1e-8)) {
            cli::cli_abort("{.arg {dim}} values for panels sharing layout cells must agree.")
          }
          assigned[cells] <- value
        }
        cells <- which(!is.na(assigned))
        gtable[[paste0(dim, "s")]][cells] <- grid::unit(assigned[cells], units)
      }
    }

    for (idx in nested) {
      child <- gtable$grobs[[idx]]
      available_w <- sum(as.numeric(gtable$widths[layout$l[idx]:layout$r[idx]]))
      available_h <- sum(as.numeric(gtable$heights[layout$t[idx]:layout$b[idx]]))
      if (sum(as.numeric(child$widths)) > available_w + 1e-8 ||
          sum(as.numeric(child$heights)) > available_h + 1e-8) {
        cli::cli_abort("Panel dimensions are incompatible with the nested layout; use NULL or consistent per-panel dimensions.")
      }
    }
    for (i in seq_along(indices)) {
      idx <- indices[i]
      panel <- gtable$grobs[[idx]]
      clip_on <- if (identical(class(panel$vp), "viewport") && !identical(panel$vp$clip, FALSE)) {
        isTRUE(panel$vp$clip) || inherits(panel$vp$clip, "GridClipPath")
      } else {
        identical(gtable$layout$clip[idx], "on")
      }
      if (clip_on) {
        gtable$grobs[[idx]] <- .rasterize_panel_grob(
          panel, w = panel_w[i], h = panel_h[i], dpi = dpi,
          units = units, bg = bg
        )
      } else {
        unclipped_panels <<- TRUE
      }
    }
    gtable
  }
  gtable <- raster_table(gtable, plan)
  if (unclipped_panels) {
    cli::cli_warn("Panels with clipping disabled are kept as vectors to preserve geometry outside the panel.")
  }
  # Wrap and return
  p <- patchwork::wrap_plots(gtable)
  plot_w <- sum(as.numeric(gtable$widths))
  plot_h <- sum(as.numeric(gtable$heights))
  attr(p, "size") <- list(width = plot_w, height = plot_h, units = units)
  p
}


# ============================================================================
# Backend 3: image -- the whole plot, text included, as one raster
# ============================================================================

#' @noRd
.fmt_raster_image <- function(plot, dpi, width, height, units, bg) {
  if (!requireNamespace("ragg", quietly = TRUE)) {
    cli::cli_abort("Package {.pkg ragg} is required for {.code method = \"image\"}.")
  }
  if (inherits(plot, "gList")) plot <- grob_as(plot)
  shared <- FALSE
  # Only a plain list holds several plots; a classed list such as a forestplot
  # is one figure that its print method draws.
  if (is.list(plot) && !is.object(plot)) {
    validate <- function(x) {
      if (is.list(x) && !is.object(x)) {
        if (!is.null(dim(x))) cli::cli_abort("Plot lists must be one-dimensional.")
        if (any(vapply(x, is.null, logical(1)))) {
          cli::cli_abort("All elements in the list must be plots.")
        }
        return(sum(vapply(x, validate, numeric(1L))))
      }
      if (!is.object(x)) cli::cli_abort("Image rasterization requires a drawable plot object.")
      if (.is_native_raster_leaf(x)) 1 else NA_real_
    }
    shared <- isTRUE(validate(plot) > 1) &&
      !length(getHook("before.grid.newpage")) && !length(getHook("grid.newpage"))
    if (!shared) {
      draw <- function(x) {
        if (is.list(x) && !is.object(x)) return(lapply(x, draw))
        .fmt_raster_image(x, dpi = dpi, width = width, height = height, units = units, bg = bg)
      }
      return(draw(plot))
    }
  }
  if (!shared && !is.object(plot)) cli::cli_abort("Image rasterization requires a drawable plot object.")

  # A missing dimension takes the open device's size (pdf.options() without
  # one), converted from inches to `units`.
  original_device <- grDevices::dev.cur()
  per_inch <- c("in" = 1, "cm" = 2.54, "mm" = 25.4)[[units]]
  if (is.null(width) || is.null(height)) {
    device_size <- if (original_device == 1L) {
      unlist(grDevices::pdf.options()[c("width", "height")], use.names = FALSE)
    } else {
      grDevices::dev.size("in")
    }
    if (is.null(width))  width  <- device_size[1] * per_inch
    if (is.null(height)) height <- device_size[2] * per_inch
  }

  .check_raster_pixels(c(width, height) / per_inch * dpi, "Image")

  capture <- .agg_capture(width = width, height = height, units = units,
                          res = dpi, background = bg)
  capture_device <- grDevices::dev.cur()
  on.exit({
    if (capture_device %in% grDevices::dev.list()) {
      grDevices::dev.off(capture_device)
    }
    if (original_device %in% grDevices::dev.list()) {
      grDevices::dev.set(original_device)
    }
  }, add = TRUE)
  draw <- function(x) {
    if (shared && is.list(x) && !is.object(x)) return(lapply(x, draw))
    if (shared) grid::grid.newpage()
    if (inherits(x, "grob")) {
      grid::grid.draw(x)
    } else if (inherits(x, "recordedplot")) {
      grDevices::replayPlot(x)
    } else {
      print(x)
    }
    image <- capture(native = TRUE)
    if (shared && !is.null(attr(image, "page", exact = TRUE))) attr(image, "page") <- 1L

    # No margins: shown at its own size, the image is drawn pixel for pixel.
    p <- patchwork::wrap_plots(.opaque_raster(image, interpolate = TRUE)) &
      ggplot2::theme(plot.margin = ggplot2::margin())
    attr(p, "size") <- list(width = width, height = height, units = units)
    p
  }
  draw(plot)
}

# Only native leaves without viewports or expressions evaluated as grid units
# can safely share the independent drawing pages of a single device.
.is_native_raster_leaf <- function(g) {
  cls <- class(g)
  if (length(cls) != 3L || !identical(cls[-1L], c("grob", "gDesc")) ||
      !cls[[1L]] %in% c("rect", "circle", "polygon", "lines", "polyline",
                       "segments", "points", "text", "rastergrob") ||
      !is.null(g$vp) || is.object(g$gp$fill)) return(FALSE)
  for (value in g) {
    if (inherits(value, "unit") && !inherits(value, "simpleUnit")) return(FALSE)
  }
  TRUE
}


# --- Resolve panel size: user-specified or from current gtable ---
#' @noRd
.resolve_panel_size <- function(gtable, panel_index, dim, user_val, units,
                                cell_sizes = NULL) {
  n <- length(panel_index)

  if (!is.null(user_val)) {
    if (length(user_val) == 1) return(rep(user_val, n))
    if (length(user_val) == n) return(user_val)
    cli::cli_abort(
      "Length of {.arg {dim}} must be 1 or {n} (number of panels), not {length(user_val)}."
    )
  }

  layout <- gtable[["layout"]]
  if (!is.null(cell_sizes)) {
    # Each cell was measured in the parent layout, including aspect constraints.
    from <- layout[[if (dim == "width") "l" else "t"]]
    to <- layout[[if (dim == "width") "r" else "b"]]
    if (n != nrow(layout) || !identical(panel_index, seq_len(n))) {
      from <- from[panel_index]
      to <- to[panel_index]
    }
    uniform <- n >= 8L && isTRUE(from[[1L]] == from[[n]] && to[[1L]] == to[[n]] &&
      min(from) == max(from) && (identical(from, to) || min(to) == max(to)))
    if (uniform) {
      size <- if (from[1L] == to[1L]) cell_sizes[from[1L]] else sum(cell_sizes[from[1L]:to[1L]])
      sizes <- rep(size, n)
    } else {
      spanning <- if (!identical(from, to)) which(from != to)
      all_spanning <- n > 0L && length(spanning) == n
      sizes <- if (!all_spanning) cell_sizes[from]
    }
    if (!uniform && length(spanning)) {
      span_ids <- if (length(spanning) >= 8L) {
        first_cells <- if (length(spanning) == length(from)) from else from[spanning]
        n_starts <- length(first_cells)
        distinct_starts <- (first_cells[[1L]] < first_cells[[n_starts]] &&
          isFALSE(is.unsorted(first_cells, strictly = TRUE))) ||
          (isTRUE(first_cells[[1L]] > first_cells[[n_starts]]) &&
           (n_starts < 1024L ||
            isFALSE(is.unsorted(-first_cells[seq.int(1L, n_starts, length.out = 32L)], strictly = TRUE))) &&
           isFALSE(is.unsorted(-first_cells, strictly = TRUE)))
        if (!distinct_starts) {
          last_cells <- if (all_spanning) to else to[spanning]
          edge <- length(first_cells)
          if (first_cells[[1L]] == first_cells[[edge]] && min(first_cells) == max(first_cells)) {
            if (!isFALSE(is.unsorted(last_cells, strictly = TRUE))) vctrs::vec_group_id(last_cells)
          } else if (last_cells[[1L]] == last_cells[[edge]] && min(last_cells) == max(last_cells)) {
            vctrs::vec_group_id(first_cells)
          } else vctrs::vec_group_id(vctrs::new_data_frame(list(from = first_cells, to = last_cells)))
        }
      }
      same_spans <- !is.null(span_ids) && attr(span_ids, "n") < length(spanning)
      distinct <- if (!same_spans) spanning else if (attr(span_ids, "n") == 1L) spanning[1L] else
        spanning[!duplicated(span_ids, nmax = attr(span_ids, "n"))]
      bounds <- if (length(distinct) >= 32L) c(min(cell_sizes), max(cell_sizes))
      uniform_cells <- length(bounds) && isTRUE(is.finite(bounds[[1L]]) && bounds[[1L]] == bounds[[2L]])
      max_total <- if (length(bounds)) as.double(bounds[[2L]]) * length(cell_sizes)
      integral_cells <- !uniform_cells && length(bounds) &&
        bounds[[1L]] >= 0 && is.finite(bounds[[2L]]) && max_total <= 2^53 &&
        ((is.integer(cell_sizes) && !is.object(cell_sizes)) || all(cell_sizes == trunc(cell_sizes)))
      if (uniform_cells || integral_cells) {
        use_all <- all_spanning && !same_spans
        left <- if (use_all) from else from[distinct]
        right <- if (use_all) to else to[distinct]
      }
      totals <- if (uniform_cells) {
        as.double(cell_sizes[[1L]]) * (right - left + 1L)
      } else if (integral_cells) {
        cells <- if (is.integer(cell_sizes) && !is.object(cell_sizes) &&
                     max_total <= .Machine$integer.max) cell_sizes else as.double(cell_sizes)
        prefix <- c(0, cumsum(cells))
        prefix[right + 1L] - prefix[left]
      } else vapply(distinct, function(i) {
        sum(cell_sizes[from[i]:to[i]])
      }, numeric(1L))
      measured <- if (same_spans) totals[span_ids] else totals
      if (all_spanning) {
        sizes <- measured
        cell_names <- names(cell_sizes)
        if (!is.null(cell_names)) names(sizes) <- cell_names[from]
      } else sizes[spanning] <- measured
    }
  } else {
    grid::pushViewport(grid::viewport(layout = grid::grid.layout(
      nrow = length(gtable$heights), ncol = length(gtable$widths),
      widths = gtable$widths, heights = gtable$heights, respect = gtable$respect
    )))
    on.exit(grid::popViewport(), add = TRUE)
    convert_fn <- if (dim == "width") grid::convertWidth else grid::convertHeight
    full_cell <- grid::unit(1, "npc")
    measure <- function(idx) {
      grid::pushViewport(grid::viewport(layout.pos.row = layout$t[idx]:layout$b[idx],
                                        layout.pos.col = layout$l[idx]:layout$r[idx]))
      on.exit(grid::popViewport(), add = TRUE)
      convert_fn(full_cell, units, valueOnly = TRUE)
    }
    first <- layout[[if (dim == "width") "l" else "t"]]
    last <- layout[[if (dim == "width") "r" else "b"]]
    if (n != nrow(layout) || !identical(panel_index, seq_len(n))) {
      first <- first[panel_index]
      last <- last[panel_index]
    }
    uniform <- n >= 8L && isTRUE(first[[1L]] == first[[n]] && last[[1L]] == last[[n]] &&
      min(first) == max(first) && min(last) == max(last))
    if (uniform) {
      sizes <- stats::setNames(rep.int(measure(panel_index[[1L]]), n), names(panel_index))
    } else {
      distinct <- n >= 16L && (isFALSE(is.unsorted(first, strictly = TRUE)) ||
        (isTRUE(first[[1L]] > first[[n]]) &&
         isFALSE(is.unsorted(-first[seq.int(1L, n, length.out = 16L)], strictly = TRUE)) &&
         isFALSE(is.unsorted(-first, strictly = TRUE))))
      ids <- if (n >= 16L && !distinct) {
        key <- if (identical(first, last) || (last[[1L]] == last[[n]] && min(last) == max(last))) first else
          if (first[[1L]] == first[[n]] && min(first) == max(first)) last else
            vctrs::new_data_frame(list(first = first, last = last))
        vctrs::vec_group_id(key)
      }
      if (is.null(ids) || attr(ids, "n") == n) {
        sizes <- vapply(panel_index, measure, numeric(1L))
      } else {
        at <- which(!duplicated(ids, nmax = attr(ids, "n")))
        measured <- vapply(panel_index[at], measure, numeric(1L))
        sizes <- stats::setNames(measured[ids], names(panel_index))
      }
    }
  }
  if (length(sizes) && (!is.finite(max(sizes)) || min(sizes) <= 0)) {
    cli::cli_abort("Cannot resolve a positive panel {.arg {dim}}; supply it explicitly.")
  }
  sizes
}


# --- Core: rasterize a single panel grob, preserving text ---
#' @noRd
.rasterize_panel_grob <- function(g, w, h, dpi, units, bg) {
  background <- !is.na(bg) && bg != "transparent"
  if (inherits(g, "gTree") && !identical(class(g), c("gTree", "grob", "gDesc"))) {
    # A custom draw or makeContent method may supply geometry independently of children.
    if (!background) return(g)
    backdrop <- grid::rectGrob(gp = grid::gpar(fill = bg, col = NA))
    return(grid::grobTree(backdrop, g))
  }
  if (!inherits(g, "gTree")) {
    if (!background && .is_text_grob(g, g$name)) return(g)
    g <- grid::grobTree(g)
  }
  child_names <- names(g$children)
  native_order <- identical(g$childrenOrder, child_names) && !anyDuplicated(child_names)
  ordered <- if (native_order) seq_along(child_names) else match(g$childrenOrder, child_names)
  # Empty grobs draw nothing: they neither become nor split a raster run.
  children <- if (native_order) g$children else g$children[ordered]
  vp <- g$vp
  inherited_clip <- FALSE
  if (identical(class(vp), "viewport") && (!isTRUE(vp$clip) || !isTRUE(vp$angle == 0))) {
    bounds <- list(vp$x, vp$y, vp$width, vp$height)
    fills_cell <- isTRUE(vp$angle == 0) && all(vapply(bounds, function(u) {
      inherits(u, "simpleUnit") && length(u) == 1L && identical(grid::unitType(u), "npc")
    }, logical(1L))) && identical(vapply(bounds, as.numeric, numeric(1L)), c(vp$valid.just, 1, 1))
    inherited_clip <- !fills_cell
  }
  viewport_reference <- function(v) {
    inherits(v, "vpPath") || (inherits(v, c("vpStack", "vpList", "vpTree")) &&
      any(vapply(unclass(v), viewport_reference, logical(1L))))
  }
  child_reference <- function(children) {
    for (child in children) {
      if (viewport_reference(child$vp)) return(TRUE)
      if (!inherits(child, "gTree")) next
      if (viewport_reference(child$childrenvp)) return(TRUE)
      descendants <- if (inherits(child, "gtable")) child$grobs else child$children
      if (child_reference(descendants)) return(TRUE)
    }
    FALSE
  }
  complex_viewport <- inherits(vp, c("vpStack", "vpList", "vpTree", "vpPath"))
  masked <- inherits(vp, "viewport") && inherits(vp$mask, "GridMask")
  if (inherited_clip || complex_viewport || masked || inherits(vp$clip, "GridClipPath") ||
      viewport_reference(g$childrenvp) ||
      child_reference(children)) {
    # A retained text grob can establish a viewport that a later child uses.
    if (!background) return(g)
    backdrop <- grid::rectGrob(gp = grid::gpar(fill = bg, col = NA))
    return(grid::setChildren(g, do.call(grid::gList, c(list(backdrop), unclass(children)))))
  }
  visible <- !vapply(children, inherits, logical(1), c("zeroGrob", "null"))
  all_visible <- all(visible)
  if (!all_visible) ordered <- ordered[visible]
  vector_children <- grepl("^(grill|panel\\.border)",
                           if (native_order && all_visible) child_names else child_names[ordered])
  other <- which(!vector_children)
  if (length(other)) {
    vector_children[other] <- vapply(ordered[other], function(i) {
      .is_text_grob(g$children[[i]], child_names[i])
    }, logical(1))
  }
  vector_only <- native_order && (all_visible || !background) && all(vector_children)
  if (!background && vector_only) return(g)
  # A panel background belongs below every run, including vector text.
  backdrop <- if (background) grid::rectGrob(gp = grid::gpar(fill = bg, col = NA))
  if (vector_only) {
    children <- do.call(grid::gList, c(list(backdrop), unclass(children)))
    return(grid::setChildren(g, children))
  }
  output <- vector("list", length(ordered) + background)
  used <- as.integer(background)
  if (background) output[[1L]] <- backdrop
  checked_size <- FALSE
  panel_viewport <- g$vp
  has_viewport <- inherits(panel_viewport, "viewport")
  geometry <- which(!vector_children)
  shared <- length(geometry) > 1L && geometry[[length(geometry)]] - geometry[[1L]] >= length(geometry) &&
    identical(class(g), c("gTree", "grob", "gDesc")) && is.null(g$vp) && is.null(g$childrenvp) &&
    !length(getHook("before.grid.newpage")) && !length(getHook("grid.newpage")) &&
    all(vapply(g$children[ordered[geometry]], .is_native_raster_leaf, logical(1L)))
  panel_capture <- NULL
  raster_device <- NULL
  close_capture <- function(device, previous) {
    if (device %in% grDevices::dev.list()) grDevices::dev.off(device)
    if (previous %in% grDevices::dev.list()) grDevices::dev.set(previous)
  }
  if (shared) {
    previous_device <- grDevices::dev.cur()
    on.exit(if (!is.null(raster_device)) close_capture(raster_device, previous_device), add = TRUE)
  }
  capture_run <- function(indices) {
    if (!checked_size) {
      if (has_viewport) {
        local_size <- local({
          grid::pushViewport(grid::viewport(width = grid::unit(w, units), height = grid::unit(h, units)))
          on.exit(grid::popViewport())
          grid::pushViewport(panel_viewport)
          on.exit(grid::popViewport(), add = TRUE)
          full_cell <- grid::unit(1, "npc")
          c(grid::convertWidth(full_cell, units, valueOnly = TRUE),
            grid::convertHeight(full_cell, units, valueOnly = TRUE))
        })
        w <<- local_size[1L]
        h <<- local_size[2L]
      }
      inches <- switch(units, "in" = 1, "cm" = 1 / 2.54, "mm" = 1 / 25.4)
      .check_raster_pixels(c(w, h) * inches * dpi, "Panel")
      checked_size <<- TRUE
    }
    g_geom <- g
    if (!is.null(indices)) {
      g_geom$children <- g$children[indices]
      g_geom$childrenOrder <- names(g_geom$children)
    }
    if (has_viewport) {
      # Placement is applied by the returned gTree when the raster is drawn.
      g_geom$vp <- grid::viewport(gp = panel_viewport$gp, xscale = panel_viewport$xscale,
                                  yscale = panel_viewport$yscale, layout = panel_viewport$layout)
    } else if (is.null(g_geom$vp)) {
      g_geom$vp <- grid::viewport()
    }
    if (is.null(panel_capture)) {
      previous <- grDevices::dev.cur()
      capture <- .agg_capture(width = w, height = h, background = "transparent",
                              res = dpi, units = units)
      device <- grDevices::dev.cur()
      if (shared) {
        panel_capture <<- capture
        raster_device <<- device
      } else {
        on.exit(close_capture(device, previous), add = TRUE)
      }
    } else {
      capture <- panel_capture
      grid::grid.newpage()
    }
    grid::grid.draw(g_geom)
    pixels <- capture(native = TRUE)
    if (shared && !is.null(attr(pixels, "page", exact = TRUE))) attr(pixels, "page") <- 1L
    if (!shared) grDevices::dev.off(device)
    .opaque_raster(pixels)
  }

  # Capture contiguous geometry runs without moving them across vector text;
  # the background grid and the border stay vector too.
  start <- 1L
  for (i in which(vector_children)) {
    if (i > start) {
      used <- used + 1L
      output[[used]] <- capture_run(ordered[seq.int(start, i - 1L)])
    }
    used <- used + 1L
    output[[used]] <- g$children[[ordered[i]]]
    start <- i + 1L
  }
  if (start <= length(ordered)) {
    used <- used + 1L
    all_geometry <- start == 1L && native_order && all_visible
    output[[used]] <- capture_run(if (!all_geometry) ordered[seq.int(start, length(ordered))])
  }
  if (used < length(output)) output <- output[seq_len(used)]
  g <- grid::setChildren(g, do.call(grid::gList, output))
  g
}


# --- ggrastr layer whose rasters pdf() draws opaque ---
#' @noRd
.opaque_raster_layer <- function(layer, dpi, dev) {
  # Built here, not in the caller, so the returned layer does not carry the
  # whole input plot in its environment. A layer rasterized by an earlier
  # call is rasterized again from its source, not on top of its raster.
  source <- layer$fmt_raster_source %||% layer
  rasterised <- ggrastr::rasterise(source, dpi = dpi, dev = dev)
  ggplot2::ggproto(NULL, rasterised, fmt_raster_source = source,
    draw_geom = function(self, data, layout) {
      grobs <- ggplot2::ggproto_parent(rasterised, self)$draw_geom(data, layout)
      lapply(grobs, function(g) if (inherits(g, "zeroGrob")) g else .opaque_grob(g))
    })
}


# --- Raster that pdf() draws opaque ---
#' @noRd
.opaque_raster <- function(image, ...) .opaque_grob(grid::rasterGrob(image, ...))

#' @noRd
.opaque_grob <- function(grob) {
  # pdf() paints a raster with the fill alpha of the grob drawn before it
  # (VPetukhov/ggrastr#39); an empty opaque polygon resets that alpha first.
  grid::grobTree(
    grid::polygonGrob(c(0, 0, 0), c(0, 0, 0),
                      gp = grid::gpar(fill = "white", col = NA)),
    grob
  )
}


# --- In-memory ragg device that leaves the random stream alone ---
#' @noRd
.check_raster_pixels <- function(pixels, kind) {
  if (any(!is.finite(pixels) | pixels > .Machine$integer.max)) {
    cli::cli_abort("{kind} dimensions and {.arg dpi} must fit the integer pixel range.")
  }
  if (any(pixels < 1)) {
    cli::cli_abort("{kind} dimensions and {.arg dpi} must produce at least one pixel per dimension.")
  }
}

.agg_capture <- function(...) {
  capture <- ragg::agg_capture
  # Native ragg before 1.5.1 and wrapped devices can consume random numbers.
  if (getNamespaceVersion("ragg") >= "1.5.1" &&
      identical(environment(capture), asNamespace("ragg"))) return(capture(...))
  seed <- get0(".Random.seed", envir = globalenv(), inherits = FALSE)
  on.exit(if (is.null(seed)) {
    if (exists(".Random.seed", envir = globalenv(), inherits = FALSE)) {
      rm(".Random.seed", envir = globalenv())
    }
  } else {
    assign(".Random.seed", seed, envir = globalenv())
  })
  capture(...)
}


# --- Detect whether a panel child is a text/label grob ---
#' @noRd
.is_text_grob <- function(child, child_nm) {
  if (inherits(child, c("zeroGrob", "null"))) return(FALSE)
  if (inherits(child, "text")) return(TRUE)
  if (any(grepl("text|label", c(child_nm, class(child)), ignore.case = TRUE))) {
    return(TRUE)
  }
  children <- if (inherits(child, "gtable")) child$grobs else
    if (inherits(child, "gTree")) child$children
  for (g in children) {
    if (.is_text_grob(g, g$name)) return(TRUE)
  }
  FALSE
}
