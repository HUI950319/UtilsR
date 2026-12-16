# =============================================================================
# fmt_frame.R -- One line width for panel frames, strips and axis ticks
# =============================================================================
#
#   fmt_frame()             every ggplot leaf of a plot, patchwork or list
#   .frame_leaf()           one ggplot: frame width read from panel.border;
#                           strips lose the side against the panel; ticks
#                           take the width the frame shows
#   .onLoad_frame()         builds the element class below (ggplot2 >= 4.0)
#   .frame_sides_grob()     element_grob() method of that class: the fill and
#                           only the chosen sides of the border
# =============================================================================

# Holds the element class built on load; empty under ggplot2 < 4.0.
.frame_state <- new.env(parent = emptyenv())

# An S7 subclass of ggplot2::element_rect that borders only the sides named in
# `sides` ("t", "l", "b", "r"). ggh4x accepts it as a per-strip background, and
# ggplot2 merges it with plain rectangles, which ggh4x::element_part_rect()
# (an S3 element) cannot do under ggplot2 4.0.
.onLoad_frame <- function() {
  if (utils::packageVersion("ggplot2") < "4.0.0" ||
      !requireNamespace("S7", quietly = TRUE)) return(invisible())
  .frame_state$sides <- S7::new_class(
    "element_rect_sides", parent = ggplot2::element_rect, package = "UtilsR",
    properties = list(sides = S7::class_character),
    constructor = function(sides = "tlbr", fill = NULL, colour = NULL,
                           linewidth = NULL, linetype = NULL, linejoin = NULL,
                           inherit.blank = FALSE) {
      S7::new_object(
        ggplot2::element_rect(fill = fill, colour = colour, linewidth = linewidth,
                              linetype = linetype, linejoin = linejoin,
                              inherit.blank = inherit.blank),
        sides = sides
      )
    }
  )
  registerS3method("element_grob", "UtilsR::element_rect_sides",
                   .frame_sides_grob, envir = asNamespace("ggplot2"))
  # A plain rectangle set over it (fmt_strip()'s fill) keeps the sides;
  # ggplot2 refuses to merge elements of different classes otherwise.
  merge <- ggplot2::merge_element
  S7::method(merge, list(ggplot2::element_rect, .frame_state$sides)) <- .frame_merge
  invisible()
}

.frame_merge <- function(new, old, ...) {
  props <- c("fill", "colour", "linewidth", "linetype", "linejoin")
  args <- lapply(stats::setNames(props, props),
                 function(p) S7::prop(new, p) %||% S7::prop(old, p))
  sides <- if (inherits(new, "UtilsR::element_rect_sides")) new$sides else old$sides
  do.call(.frame_state$sides, c(list(sides = sides,
                                     inherit.blank = S7::prop(new, "inherit.blank")),
                                args))
}

.frame_sides_grob <- function(element, x = 0.5, y = 0.5, width = 1, height = 1,
                              fill = NULL, colour = NULL, linewidth = NULL,
                              linetype = NULL, linejoin = NULL, ..., size = NULL) {
  npc <- function(v) if (grid::is.unit(v)) v else grid::unit(v, "npc")
  x <- npc(x)
  y <- npc(y)
  width <- npc(width)
  height <- npc(height)
  bg <- grid::rectGrob(x, y, width, height,
                       gp = grid::gpar(fill = fill %||% element$fill, col = NA))
  col <- colour %||% element$colour
  if (is.null(col) || all(is.na(col)) || !length(element$sides)) {
    return(grid::grobTree(bg, name = "frame_sides"))
  }
  sides <- c("t", "l", "b", "r")
  selected <- sides %in% strsplit(element$sides, "", fixed = TRUE)[[1L]]
  if (!any(selected)) return(grid::grobTree(bg, name = "frame_sides"))
  sides <- sides[selected]
  coordinates <- list(x, y, width, height)
  scalar_npc <- all(vapply(coordinates, function(value) {
    inherits(value, "simpleUnit") && length(value) == 1L &&
      identical(grid::unitType(value), "npc")
  }, logical(1)))
  if (scalar_npc) {
    cx <- as.numeric(x)
    cy <- as.numeric(y)
    half_width <- as.numeric(width) * 0.5
    half_height <- as.numeric(height) * 0.5
    l <- cx - half_width
    r <- cx + half_width
    b <- cy - half_height
    t <- cy + half_height
    ends <- list(c(l, l, l, r), c(t, b, b, b), c(r, l, r, r), c(t, t, b, t))
    end <- function(k) grid::unit(ends[[k]][selected], "npc")
  } else {
    l <- x - width * 0.5
    r <- x + width * 0.5
    b <- y - height * 0.5
    t <- y + height * 0.5
    ends <- list(t = list(l, t, r, t), l = list(l, b, l, t),
                 b = list(l, b, r, b), r = list(r, b, r, t))[sides]
    end <- function(k) do.call(grid::unit.c, lapply(ends, `[[`, k))
  }
  # Square ends close the corners of an unclipped strip; a clipped strip cuts
  # them off with the outer half of every side.
  border <- grid::segmentsGrob(
    x0 = end(1), y0 = end(2), x1 = end(3), y1 = end(4),
    name = paste0("sides_", paste(sides, collapse = "")),
    gp = grid::gpar(col = col,
                    lwd = (linewidth %||% element$linewidth %||% 0.5) * ggplot2::.pt,
                    lty = linetype %||% element$linetype %||% 1, lineend = "square")
  )
  grid::grobTree(bg, border, name = "frame_sides")
}

#' Draw panel frames, strips and axis ticks with one line width
#'
#' Gives every panel frame, strip border and axis tick of a plot the width the
#' panel frame shows. A panel clips its frame to the inner half, so a strip
#' framed alike stacks two inner halves where it meets the panel, an edge twice
#' as wide as the outer ones, and ticks of the frame's nominal width come out
#' twice as wide as the frame looks.
#'
#' Each ggplot leaf is changed as follows, and left as it is when its theme
#' draws no \code{panel.border}:
#' \itemize{
#'   \item Strips lose the side against their panel, so the panel's own edge
#'     is the one line there; the other sides take the frame's width and
#'     colour. Strips stay clipped, as the panel does. Fills, including the
#'     per-strip fills of \pkg{ggh4x} themed and nested strips, are kept. With
#'     \code{strip.placement = "outside"} strips keep all four sides.
#'   \item Axis ticks take the width the frame shows, its colour and butt
#'     ends, so they stop at the frame. Blank ticks stay blank.
#'   \item A panel drawn with \code{coord_cartesian(clip = "off")} shows its
#'     frame whole: frame and strips are then drawn at that width with square
#'     corners, unclipped, and their shared edges coincide.
#' }
#'
#' Call it last, after \code{\link{fmt_strip}()}: a strip that function adds
#' afterwards to an unfaceted plot brings its own full box, which a second
#' \code{fmt_frame()} turns back into the frame's sides.
#'
#' Needs ggplot2 4.0 or later; with an older ggplot2 the plot is returned
#' unchanged.
#'
#' @param plot A ggplot, patchwork, or list of these.
#' @return Same type as input.
#'
#' @examples
#' library(ggplot2)
#' d <- data.frame(x = rep(1:10, 2), y = rnorm(20), g = rep(c("A", "B"), each = 10))
#' p <- ggplot(d, aes(x, y)) + geom_point() + facet_wrap(~g) + theme_my()
#' fmt_frame(p)
#'
#' @export
#' @family plot formatting
fmt_frame <- function(plot) {
  if (is.null(.frame_state$sides)) return(plot)
  local_theme <- global_theme <- completed <- NULL
  .map_plot_leaves(plot, function(p) {
    if (!inherits(p, "ggplot")) return(p)
    current <- ggplot2::theme_get()
    if (is.null(completed) || !identical(p$theme, local_theme) ||
        !identical(current, global_theme)) {
      local_theme <<- p$theme
      global_theme <<- current
      completed <<- ggplot2::complete_theme(local_theme)
    }
    .frame_leaf(p, completed)
  })
}

.frame_leaf <- function(p, th = ggplot2::complete_theme(p$theme)) {
  if (!inherits(p, "ggplot")) return(p)
  border <- ggplot2::calc_element("panel.border", th)
  if (!inherits(border, "ggplot2::element_rect") || is.null(border$linewidth)) return(p)
  colour <- border$colour
  if (is.null(colour)) return(p)
  missing <- is.na(colour)
  if (all(missing)) return(p)
  transparent <- is.character(colour) &&
    all(missing | grepl("^(transparent|#[[:xdigit:]]{6}00)$", colour, ignore.case = TRUE))
  if (transparent || isTRUE(border$linetype %in% c(0, "blank"))) return(p)
  clipped <- !identical(p$coordinates$clip, "off")
  shown <- if (clipped) border$linewidth / 2 else border$linewidth

  params <- p$facet$params
  x_pos <- if (identical(params$strip.position, "bottom") ||
               isTRUE(params$switch %in% c("x", "both"))) "b" else "t"
  y_pos <- if (identical(params$strip.position, "left") ||
               isTRUE(params$switch %in% c("y", "both"))) "l" else "r"
  grid_strips <- inherits(p$facet, "FacetGrid")
  wrap_outside <- NULL
  side_of <- function(pos) {
    outside <- if (grid_strips) {
      axis <- if (pos %in% c("t", "b")) "x" else "y"
      identical(ggplot2::calc_element(paste0("strip.placement.", axis), th), "outside")
    } else {
      if (is.null(wrap_outside)) {
        wrap_outside <<- identical(ggplot2::calc_element("strip.placement", th), "outside")
      }
      wrap_outside
    }
    if (outside) "tlbr" else
      c(t = "tlr", b = "blr", l = "tlb", r = "trb")[[pos]]
  }
  previous_side <- previous_fill <- framed_rect <- NULL
  strip_rect <- function(side, fill) {
    if (identical(side, previous_side) && identical(fill, previous_fill)) return(framed_rect)
    framed_rect <<- if (clipped) {
      .frame_state$sides(sides = side, fill = fill, colour = colour,
                         linewidth = border$linewidth, linetype = border$linetype)
    } else {
      ggplot2::element_rect(fill = fill, colour = colour, linewidth = shown,
                            linetype = border$linetype, linejoin = "mitre")
    }
    previous_side <<- side
    previous_fill <<- fill
    framed_rect
  }

  new <- list(
    panel.border = ggplot2::element_rect(
      fill = NA, colour = colour, linetype = border$linetype,
      linewidth = if (clipped) border$linewidth else shown,
      linejoin = if (clipped) border$linejoin else "mitre"
    ),
    strip.clip = if (clipped) "on" else "off"
  )
  strip_sides <- list()
  for (axis in c("x", "y")) {
    name <- paste0("strip.background.", axis)
    el <- ggplot2::calc_element(name, th)
    if (inherits(el, "ggplot2::element_rect")) {
      strip_sides[[axis]] <- side_of(if (axis == "x") x_pos else y_pos)
      new[[name]] <- strip_rect(strip_sides[[axis]], el$fill)
    }
  }
  sides <- c("x.bottom", "x.top", "y.left", "y.right")
  if (inherits(p$coordinates, "CoordRadial")) sides <- c(sides, "theta", "r")
  tick_names <- c(paste0("axis.ticks.", sides), paste0("axis.minor.ticks.", sides))
  new <- c(new, .frame_tick_styles(th, tick_names, colour, shown))
  p <- .frame_guide_ticks(p, th, tick_names, colour, shown)
  style <- do.call(ggplot2::theme, new)
  if (clipped) {
    p <- p + style
  } else {
    p$theme <- ggplot2::`%+replace%`(p$theme %||% ggplot2::theme(), style)
  }

  # ggh4x themed and nested strips carry their own backgrounds, which override
  # the theme: give each the same treatment, keeping its fill.
  strip <- p$facet$strip
  given <- strip$given_elements
  has_backgrounds <- length(given$background_x) || length(given$background_y)
  if (has_backgrounds) {
    redo <- function(elements, side) {
      lapply(elements, function(el) {
        if (!inherits(el, "ggplot2::element_rect")) return(el)
        strip_rect(side, el$fill)
      })
    }
    given$background_x <- redo(given$background_x, strip_sides$x %||% side_of(x_pos))
    given$background_y <- redo(given$background_y, strip_sides$y %||% side_of(y_pos))
  }
  params <- strip$params
  strip_clip <- new$strip.clip
  unclip_grid <- !clipped && inherits(p$facet, "FacetGrid") &&
    is.function(strip$incorporate_grid) && !isTRUE(strip$.frame_unclip_grid)
  if (has_backgrounds || unclip_grid || (!is.null(params$clip) && !identical(params$clip, strip_clip))) {
    params$clip <- strip_clip
    framed_strip <- .fmt_strip_child(strip, params = params, given_elements = given)
    if (unclip_grid) framed_strip <- .frame_strip_grid_unclipped(framed_strip)
    p <- p + .fmt_strip_child(p$facet, strip = framed_strip)
  }
  p
}

.frame_tick_styles <- function(theme, fields, colour, width, keep_blank = FALSE) {
  args <- list()
  for (name in fields) {
    el <- ggplot2::calc_element(name, theme)
    if (inherits(el, "ggplot2::element_line")) {
      args[[name]] <- ggplot2::element_line(colour = colour, linewidth = width,
                                            linetype = el$linetype, lineend = "butt")
    } else if (keep_blank && inherits(el, "element_blank")) args[[name]] <- el
  }
  args
}

.frame_guide_ticks <- function(p, theme, fields, colour, width) {
  previous <- framed <- NULL
  previous_theme <- framed_theme <- NULL
  format_guide <- function(guide) {
    if (!inherits(guide, "Guide")) return(guide)
    if (rlang::is_reference(guide, previous)) return(framed)
    params <- guide$params
    original_theme <- params$theme
    if (is.null(original_theme)) return(guide)
    if (!identical(original_theme, previous_theme)) {
      styles <- .frame_tick_styles(theme + original_theme, fields, colour, width, keep_blank = TRUE)
      style <- do.call(ggplot2::theme, styles)
      previous_theme <<- original_theme
      framed_theme <<- ggplot2::`%+replace%`(original_theme, style)
    }
    params$theme <- framed_theme
    previous <<- guide
    framed <<- if (identical(framed_theme, original_theme)) guide else .fmt_strip_child(guide, params = params)
    framed
  }
  guides <- p$guides
  if (inherits(guides, "Guides")) {
    names <- intersect(names(guides$guides), c("x", "x.sec", "y", "y.sec", "theta", "theta.sec", "r", "r.sec"))
    updated <- guides$guides
    updated[names] <- lapply(updated[names], format_guide)
    if (!identical(updated, guides$guides)) p$guides <- .fmt_strip_child(guides, guides = updated)
  }
  scales <- p$scales
  updated <- lapply(scales$scales, function(scale) {
    if (!any(c("x", "y") %in% scale$aesthetics)) return(scale)
    guide <- format_guide(scale$guide)
    secondary <- scale$secondary.axis
    secondary_guide <- format_guide(secondary$guide)
    if (!identical(secondary_guide, secondary$guide)) {
      secondary <- .fmt_strip_child(secondary, guide = secondary_guide)
    }
    if (identical(guide, scale$guide) && identical(secondary, scale$secondary.axis)) return(scale)
    .fmt_strip_child(scale, guide = guide, secondary.axis = secondary)
  })
  if (!identical(updated, scales$scales)) p$scales <- .fmt_strip_child(scales, scales = updated)
  p
}

.frame_strip_grid_unclipped <- function(parent) {
  .fmt_strip_child(parent, .frame_unclip_grid = TRUE,
    incorporate_grid = function(self, ...) {
      table <- ggplot2::ggproto_parent(parent, self)$incorporate_grid(...)
      if (identical(self$params$clip, "off")) {
        table$layout$clip[startsWith(table$layout$name, "strip-")] <- "off"
      }
      table
    })
}
