# fmt_frame() (2026-12-08): a panel clips its frame to the inner half, so a
# strip framed alike stacked two inner halves into an edge twice as wide as
# the outer ones, and ticks of the frame's nominal width came out twice as wide
# as the frame looks (MLR, RegR and causalR strip plots, 300 dpi audit). Strips
# now lose the side against the panel, and ticks take the width the frame shows.

skip_if_frame_unsupported <- function() {
  skip_if(utils::packageVersion("ggplot2") < "4.0.0", "fmt_frame() needs ggplot2 4.0")
  skip_if_not_installed("S7")
}

frame_data <- function() {
  data.frame(x = rep(1:10, 4), y = sin(1:40), g = rep(c("A", "B"), each = 20),
             h = rep(c("u", "v"), 20))
}

frame_find <- function(x, keep) {
  if (keep(x)) return(x)
  for (k in c(if (inherits(x, "gtable")) x$grobs, x$children)) {
    hit <- frame_find(k, keep)
    if (!is.null(hit)) return(hit)
  }
  NULL
}

frame_find_all <- function(x, keep, acc = list()) {
  if (keep(x)) acc[[length(acc) + 1L]] <- x
  for (k in c(if (inherits(x, "gtable")) x$grobs, x$children)) acc <- frame_find_all(k, keep, acc)
  acc
}

# The bordered sides of every strip in `prefix` cells, the drawn width of the
# first, and the fill of each strip's background.
frame_strips <- function(g, prefix = "strip-t") {
  idx <- which(startsWith(g$layout$name, prefix))
  idx <- idx[!vapply(idx, function(i) inherits(g$grobs[[i]], "zeroGrob"), logical(1))]
  segs <- lapply(idx, function(i) frame_find(g$grobs[[i]], function(x) {
    inherits(x, "segments") && startsWith(x$name %||% "", "sides_")
  }))
  fills <- vapply(idx, function(i) {
    tree <- frame_find(g$grobs[[i]], function(x) inherits(x, "gTree") &&
                         any(vapply(x$children, function(k) startsWith(k$name %||% "", "sides_"),
                                    logical(1))))
    as.character(tree$children[[1]]$gp$fill)
  }, "")
  # ggplot2's own strips clip inside their gtable, ggh4x's in the layout cell.
  clipped <- vapply(idx, function(i) {
    inner <- frame_find_all(g$grobs[[i]], function(x) inherits(x, "gtable"))
    identical(g$layout$clip[i], "on") ||
      any(unlist(lapply(inner, function(t) t$layout$clip)) == "on")
  }, logical(1))
  list(sides = vapply(segs, function(s) sub("^sides_", "", s$name), ""),
       lwd = segs[[1]]$gp$lwd, fill = fills, clipped = clipped)
}

frame_border <- function(g) {
  i <- which(startsWith(g$layout$name, "panel"))[1]
  frame_find(g$grobs[[i]], function(x) inherits(x, "rect") &&
               grepl("panel.border", x$name %||% ""))
}

frame_ticks <- function(g, side = "axis-b") {
  i <- which(startsWith(g$layout$name, side))
  i <- i[!vapply(i, function(k) inherits(g$grobs[[k]], "zeroGrob"), logical(1))][1]
  frame_find(g$grobs[[i]], function(x) inherits(x, "polyline"))
}

test_that("fmt_frame leaves one line where a strip meets its panel", {
  skip_if_frame_unsupported()
  p <- ggplot2::ggplot(frame_data(), ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(~g) + theme_my()
  q <- fmt_frame(p)
  g <- ggplot2::ggplotGrob(q)
  border <- frame_border(g)
  st <- frame_strips(g)
  expect_identical(st$sides, c("tlr", "tlr"))
  expect_equal(st$lwd, border$gp$lwd)
  expect_identical(st$clipped, c(TRUE, TRUE))
  # The frame keeps its width; the ticks take the half it shows.
  expect_equal(border$gp$lwd, frame_border(ggplot2::ggplotGrob(p))$gp$lwd)
  for (side in c("axis-b", "axis-l")) {
    tk <- frame_ticks(g, side)
    expect_equal(tk$gp$lwd, border$gp$lwd / 2)
    expect_identical(tk$gp$lineend, "butt")
    expect_identical(tk$gp$col, border$gp$col)
  }
  # A second pass changes nothing.
  g2 <- ggplot2::ggplotGrob(fmt_frame(q))
  expect_identical(frame_strips(g2)$sides, st$sides)
  expect_equal(frame_strips(g2)$lwd, st$lwd)
  expect_equal(frame_ticks(g2)$gp$lwd, frame_ticks(g)$gp$lwd)
})

test_that("fmt_frame drops the strip side that faces the panel", {
  skip_if_frame_unsupported()
  base <- ggplot2::ggplot(frame_data(), ggplot2::aes(x, y)) + ggplot2::geom_point() + theme_my()
  g <- ggplot2::ggplotGrob(fmt_frame(base + ggplot2::facet_grid(h ~ g)))
  expect_identical(unique(frame_strips(g, "strip-t")$sides), "tlr")
  # Sides are named in the order t, l, b, r.
  expect_identical(unique(frame_strips(g, "strip-r")$sides), "tbr")
  g <- ggplot2::ggplotGrob(fmt_frame(base + ggplot2::facet_wrap(~g, strip.position = "bottom")))
  expect_identical(unique(frame_strips(g, "strip-b")$sides), "lbr")
  g <- ggplot2::ggplotGrob(fmt_frame(base + ggplot2::facet_grid(h ~ g, switch = "y")))
  expect_identical(unique(frame_strips(g, "strip-l")$sides), "tlb")
})

test_that("fmt_frame keeps the fills of ggh4x and fmt_strip() strips", {
  skip_if_frame_unsupported()
  base <- ggplot2::ggplot(frame_data(), ggplot2::aes(x, y)) + ggplot2::geom_point() + theme_my()
  themed <- base + ggh4x::facet_wrap2(~g, strip = ggh4x::strip_themed(
    background_x = ggh4x::elem_list_rect(fill = c("red", "blue"))))
  st <- frame_strips(ggplot2::ggplotGrob(fmt_frame(themed)))
  expect_identical(st$sides, c("tlr", "tlr"))
  expect_identical(st$fill, c("red", "blue"))

  nested <- base + ggh4x::facet_nested(~ g + h, strip = ggh4x::strip_nested(
    background_x = ggh4x::elem_list_rect(fill = c("grey70", "grey90"))))
  st <- frame_strips(ggplot2::ggplotGrob(fmt_frame(nested)))
  expect_true(all(st$sides == "tlr"))
  expect_setequal(unique(st$fill), c("grey70", "grey90"))

  labelled <- fmt_strip(base, label = "Label", label_fill = "grey90")
  st <- frame_strips(ggplot2::ggplotGrob(fmt_frame(labelled)))
  expect_identical(st$sides, "tlr")
  expect_identical(st$fill, "grey90")
})

test_that("fmt_strip() after fmt_frame() keeps working, and a second pass restores the sides", {
  skip_if_frame_unsupported()
  base <- ggplot2::ggplot(frame_data(), ggplot2::aes(x, y)) + ggplot2::geom_point() + theme_my()
  # A faceted plot: fmt_strip() sets the fill through the theme, which keeps the sides.
  faceted <- fmt_strip(fmt_frame(base + ggplot2::facet_wrap(~g)), label = c("a", "b"),
                       label_fill = "grey90")
  st <- frame_strips(ggplot2::ggplotGrob(faceted))
  expect_identical(st$sides, c("tlr", "tlr"))
  expect_identical(st$fill, c("grey90", "grey90"))
  # An unfaceted plot gets ggh4x backgrounds, full boxes until framed again.
  late <- fmt_strip(fmt_frame(base), label = "L", label_fill = "grey90")
  expect_no_error(ggplot2::ggplotGrob(late))
  st <- frame_strips(ggplot2::ggplotGrob(fmt_frame(late)))
  expect_identical(st$sides, "tlr")
  expect_identical(st$fill, "grey90")
})

test_that("fmt_frame draws an unclipped panel's frame whole, with its strips", {
  skip_if_frame_unsupported()
  p <- ggplot2::ggplot(frame_data(), ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(~g) + theme_my() + ggplot2::coord_cartesian(clip = "off")
  # Unclipped, the frame already shows its whole width; it keeps it.
  nominal <- frame_border(ggplot2::ggplotGrob(p))$gp$lwd
  g <- ggplot2::ggplotGrob(fmt_frame(p))
  border <- frame_border(g)
  expect_equal(border$gp$lwd, nominal)
  expect_identical(border$gp$linejoin, "mitre")
  i <- which(startsWith(g$layout$name, "strip-t"))
  inner <- frame_find_all(g$grobs[[i[1]]], function(x) inherits(x, "gtable"))
  expect_false(any(c(g$layout$clip[i], unlist(lapply(inner, function(t) t$layout$clip))) == "on"))
  rects <- frame_find_all(g$grobs[[i[1]]], function(x) inherits(x, "rect") &&
                            !is.null(x$gp$col) && !all(is.na(x$gp$col)))
  expect_equal(rects[[1]]$gp$lwd, border$gp$lwd)
  expect_identical(rects[[1]]$gp$linejoin, "mitre")
  expect_equal(frame_ticks(g)$gp$lwd, border$gp$lwd)
})

test_that("fmt_frame leaves frameless plots and blank ticks alone", {
  skip_if_frame_unsupported()
  p <- ggplot2::ggplot(frame_data(), ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(~g)
  minimal <- p + ggplot2::theme_minimal()
  expect_identical(fmt_frame(minimal), minimal)
  blank <- p + theme_my() + ggplot2::theme(axis.ticks = ggplot2::element_blank())
  expect_null(frame_ticks(ggplot2::ggplotGrob(fmt_frame(blank))))
})

test_that("fmt_frame formats every plot of a patchwork", {
  skip_if_frame_unsupported()
  skip_if_not_installed("patchwork")
  p <- ggplot2::ggplot(frame_data(), ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(~g) + theme_my()
  pw <- fmt_frame(patchwork::wrap_plots(p, p))
  expect_s3_class(pw, "patchwork")
  for (i in 1:2) {
    expect_identical(unique(frame_strips(ggplot2::ggplotGrob(pw[[i]]))$sides), "tlr")
  }
})

test_that("a rendered strip edge is as wide as the outer frame", {
  skip_if_frame_unsupported()
  skip_if_not_installed("ragg")
  skip_if_not_installed("png")
  p <- ggplot2::ggplot(frame_data(), ggplot2::aes(x, y)) +
    ggplot2::facet_wrap(~g) + theme_my()
  f <- tempfile(fileext = ".png")
  ragg::agg_png(f, width = 6, height = 4, units = "in", res = 300)
  print(fmt_frame(p))
  grDevices::dev.off()
  img <- png::readPNG(f)
  black <- img[, , 1] < 0.3 & img[, , 2] < 0.3 & img[, , 3] < 0.3
  r <- rle(rowSums(black) > 0.25 * ncol(img))
  widths <- r$lengths[r$values]
  # From the top: the strip's top, the strip-panel edge, ..., the panel bottom.
  expect_gte(length(widths), 3L)
  expect_lte(diff(range(widths[c(1L, 2L, length(widths))])), 1)
})

test_that("Reframing a moved native strip redraws its attached side", {
  skip_if_frame_unsupported()
  p <- ggplot2::ggplot(frame_data(), ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(~g) + theme_my()
  top <- fmt_frame(p)
  moved <- fmt_frame(top + ggplot2::facet_wrap(~g, strip.position = "bottom"))
  expect_identical(unique(frame_strips(ggplot2::ggplotGrob(moved), "strip-b")$sides), "lbr")
  expect_identical(unique(frame_strips(ggplot2::ggplotGrob(top))$sides), "tlr")
})

test_that("Facet grid strip sides follow per axis placement", {
  skip_if_frame_unsupported()
  p <- ggplot2::ggplot(frame_data(), ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_grid(h ~ g, switch = "x") + theme_my() +
    ggplot2::theme(strip.placement.x = "outside", strip.placement.y = "inside")
  g <- ggplot2::ggplotGrob(fmt_frame(p))
  expect_identical(unique(frame_strips(g, "strip-b")$sides), "tlbr")
  expect_identical(unique(frame_strips(g, "strip-r")$sides), "tbr")
})

test_that("Invisible panel borders do not replace visible ticks and strips", {
  skip_if_frame_unsupported()
  p <- ggplot2::ggplot(frame_data(), ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(~g) + theme_my()
  for (border in list(ggplot2::element_rect(colour = "transparent", fill = NA),
                      ggplot2::element_rect(colour = "#ff000000", fill = NA),
                      ggplot2::element_rect(colour = "red", fill = NA, linetype = "blank"))) {
    original <- p + ggplot2::theme(panel.border = border)
    expect_identical(fmt_frame(original), original)
  }
  visible <- p + ggplot2::theme(panel.border = ggplot2::element_rect(colour = "#ff000001", fill = NA))
  expect_false(identical(fmt_frame(visible), visible))
})

test_that("Framed minor ticks share the shown border width", {
  skip_if_frame_unsupported()
  p <- ggplot2::ggplot(frame_data(), ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::scale_x_continuous(guide = ggplot2::guide_axis(minor.ticks = TRUE)) + theme_my() +
    ggplot2::theme(panel.border = ggplot2::element_rect(colour = "navy", fill = NA, linewidth = 0.8),
                   axis.minor.ticks.x.bottom = ggplot2::element_line(colour = "red", linewidth = 2),
                   axis.minor.ticks.y.left = ggplot2::element_blank())
  framed <- fmt_frame(p)
  th <- ggplot2::theme_get() + framed$theme
  minor <- ggplot2::calc_element("axis.minor.ticks.x.bottom", th)
  expect_equal(minor$linewidth, 0.4)
  expect_identical(minor$colour, "navy")
  expect_s3_class(ggplot2::calc_element("axis.minor.ticks.y.left", th), "element_blank")
  expect_no_error(ggplot2::ggplotGrob(framed))
})

test_that("Framed ggh4x strips use the clipping of their panel", {
  skip_if_frame_unsupported()
  skip_if_not_installed("ggh4x")
  base <- ggplot2::ggplot(frame_data(), ggplot2::aes(x, y)) + ggplot2::geom_point() + theme_my()
  vanilla <- base + ggh4x::facet_wrap2(~g, strip = ggh4x::strip_vanilla(clip = "off"))
  clipped <- fmt_frame(vanilla)
  expect_identical(clipped$facet$strip$params$clip, "on")
  expect_true(all(frame_strips(ggplot2::ggplotGrob(clipped))$clipped))
  themed <- base + ggplot2::coord_cartesian(clip = "off") + ggh4x::facet_wrap2(
    ~g, strip = ggh4x::strip_themed(clip = "on", background_x = list(ggplot2::element_rect(fill = "pink")))
  )
  framed <- fmt_frame(themed)
  expect_identical(framed$facet$strip$params$clip, "off")
  g <- ggplot2::ggplotGrob(framed)
  i <- which(startsWith(g$layout$name, "strip-t"))[[1L]]
  inner <- frame_find_all(g$grobs[[i]], function(x) inherits(x, "gtable"))
  expect_false(any(vapply(inner, function(x) any(x$layout$clip == "on"), logical(1L))))
  expect_identical(themed$facet$strip$params$clip, "on")
})

test_that("Reframing an unclipped panel replaces its old partial strip rectangle", {
  skip_if_frame_unsupported()
  base <- ggplot2::ggplot(frame_data(), ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(~g) + theme_my()
  prior <- fmt_frame(base)
  framed <- fmt_frame(prior + ggplot2::coord_cartesian(clip = "off"))
  g <- ggplot2::ggplotGrob(framed)
  i <- which(startsWith(g$layout$name, "strip-t"))[[1L]]
  side <- frame_find(g$grobs[[i]], function(x) inherits(x, "segments") && startsWith(x$name, "sides_"))
  expect_null(side)
  rects <- frame_find_all(g$grobs[[i]], function(x) {
    inherits(x, "rect") && !is.null(x$gp$col) && !all(is.na(x$gp$col))
  })
  expect_equal(rects[[1L]]$gp$lwd, frame_border(g)$gp$lwd)
  expect_identical(unique(frame_strips(ggplot2::ggplotGrob(prior))$sides), "tlr")
})

test_that("Framing a partial global theme finds its inherited border width", {
  skip_if_frame_unsupported()
  old <- ggplot2::theme_set(ggplot2::theme(
    panel.border = ggplot2::element_rect(fill = NA, colour = "navy"),
    axis.ticks = ggplot2::element_line(colour = "red", linewidth = 2)
  ))
  withr::defer(ggplot2::theme_set(old))
  p <- ggplot2::ggplot(frame_data(), ggplot2::aes(x, y)) + ggplot2::geom_point()
  original <- ggplot2::ggplotGrob(p)
  framed <- ggplot2::ggplotGrob(fmt_frame(p))
  expect_equal(frame_border(framed)$gp$lwd, frame_border(original)$gp$lwd)
  expect_equal(frame_ticks(framed)$gp$lwd, frame_border(original)$gp$lwd / 2)
  expect_identical(frame_ticks(framed)$gp$col, "navy")
})

test_that("Visible radial ticks use the framed line width and colour", {
  skip_if_frame_unsupported()
  p <- ggplot2::ggplot(frame_data(), ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::coord_radial(clip = "on") +
    ggplot2::guides(theta = ggplot2::guide_axis_theta(), r = ggplot2::guide_axis()) + theme_my() +
    ggplot2::theme(panel.border = ggplot2::element_rect(colour = "navy", fill = NA, linewidth = 0.8),
      axis.ticks.theta = ggplot2::element_line(colour = "magenta", linewidth = 4),
      axis.ticks.r = ggplot2::element_line(colour = "cyan", linewidth = 6))
  framed <- fmt_frame(p)
  th <- ggplot2::theme_get() + framed$theme
  for (field in c("axis.ticks.theta", "axis.ticks.r")) {
    tick <- ggplot2::calc_element(field, th)
    expect_equal(tick$linewidth, 0.4)
    expect_identical(tick$colour, "navy")
  }
  expect_no_error(ggplot2::ggplotGrob(framed))
})

test_that("Fill only frame strips need no side parsing", {
  skip_if_frame_unsupported()
  el <- .frame_state$sides(sides = "tlr", fill = "pink", colour = "black")
  fn <- .frame_sides_grob
  environment(fn) <- list2env(list(strsplit = function(...) stop("parsed fill only frame sides")),
                              parent = environment(fn))
  got <- fn(el, colour = NA_character_)
  expect_length(got$children, 1L)
  expect_identical(got$children[[1L]]$gp$fill, "pink")
  expect_identical(got$children[[1L]]$gp$col, NA)
})

test_that("Unclipped ggh4x grids do not clip their outer strip cells", {
  skip_if_frame_unsupported()
  skip_if_not_installed("ggh4x")
  base <- ggplot2::ggplot(frame_data(), ggplot2::aes(x, y)) + ggplot2::geom_point() + theme_my()
  facets <- list(ggh4x::facet_grid2(h ~ g, strip = ggh4x::strip_vanilla(clip = "off")),
                 ggh4x::facet_nested(h ~ g, strip = ggh4x::strip_nested(clip = "off")))
  for (facet in facets) {
    original <- base + facet + ggplot2::coord_cartesian(clip = "off")
    framed <- fmt_frame(original)
    g <- ggplot2::ggplotGrob(framed)
    rows <- startsWith(g$layout$name, "strip-")
    expect_true(any(rows))
    expect_true(all(g$layout$clip[rows] == "off"))
    clipped <- fmt_frame(framed + ggplot2::coord_cartesian(clip = "on"))
    g <- ggplot2::ggplotGrob(clipped)
    expect_true(all(g$layout$clip[startsWith(g$layout$name, "strip-")] == "on"))
  }
})

test_that("Guide local tick themes keep visibility and adopt the shown frame", {
  skip_if_frame_unsupported()
  base <- ggplot2::ggplot(frame_data(), ggplot2::aes(x, y)) + ggplot2::geom_point() + theme_my() +
    ggplot2::theme(panel.border = ggplot2::element_rect(fill = NA, colour = "navy", linewidth = 0.8))
  for (tick in list(ggplot2::element_blank(), ggplot2::element_line(colour = "red", linewidth = 3))) {
    guide <- ggplot2::guide_axis(theme = ggplot2::theme(axis.ticks = tick))
    plots <- list(base + ggplot2::guides(x = guide),
                  base + ggplot2::scale_x_continuous(guide = guide),
                  base + ggplot2::scale_x_continuous(sec.axis = ggplot2::dup_axis(guide = guide)))
    for (i in seq_along(plots)) {
      side <- if (i == 3L) "axis-t" else "axis-b"
      g <- ggplot2::ggplotGrob(fmt_frame(plots[[i]]))
      rendered <- frame_ticks(g, side)
      if (inherits(tick, "element_blank")) {
        expect_null(rendered)
      } else {
        expect_equal(rendered$gp$lwd, frame_border(g)$gp$lwd / 2)
        expect_identical(rendered$gp$col, "navy")
      }
    }
  }
})

test_that("Frame border segments reuse native scalar rectangle geometry", {
  skip_if(is.null(.frame_state$sides))
  rect <- .frame_state$sides(sides = "tlbr", fill = NA, colour = "red", linewidth = 1)
  local_mocked_bindings(unit.c = function(...) stop("concatenated native frame units"),
                        .package = "grid")
  grob <- .frame_sides_grob(rect, x = 0.5, y = 0.6, width = 0.4, height = 0.2)
  segments <- grob$children[[2L]]
  expect_equal(as.numeric(segments$x0), c(0.3, 0.3, 0.3, 0.7))
  expect_equal(as.numeric(segments$y0), c(0.7, 0.5, 0.5, 0.5))
  expect_equal(as.numeric(segments$x1), c(0.7, 0.3, 0.7, 0.7))
  expect_equal(as.numeric(segments$y1), c(0.7, 0.7, 0.5, 0.7))
})

test_that("Framed plot lists reuse completed themes without sharing coordinate clipping", {
  skip_if(is.null(.frame_state$sides), "current ggplot2 frame elements are unavailable")
  theme <- ggplot2::theme(panel.border = ggplot2::element_rect(fill = NA, colour = "red", linewidth = 1))
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point() + theme
  q <- p + ggplot2::coord_cartesian(clip = "off")
  expected <- lapply(list(p, q), fmt_frame)
  complete <- ggplot2::complete_theme
  calls <- 0L
  local_mocked_bindings(complete_theme = function(...) {
    calls <<- calls + 1L
    complete(...)
  }, .package = "ggplot2")
  out <- fmt_frame(list(p, q))
  expect_identical(calls, 1L)
  expect_identical(lapply(out, function(x) x$theme), lapply(expected, function(x) x$theme))
  expect_identical(lapply(out, function(x) x$coordinates$clip), list("on", "off"))
})

test_that("A shared themed axis guide is framed once for both positions", {
  guide <- ggplot2::guide_axis(theme = ggplot2::theme(axis.ticks = ggplot2::element_line(linetype = 2)))
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point() +
    ggplot2::guides(x = guide, y = guide)
  f <- .frame_guide_ticks
  calls <- 0L
  tick_styles <- .frame_tick_styles
  environment(f) <- list2env(list(.frame_tick_styles = function(...) {
    calls <<- calls + 1L
    if (calls > 1L) stop("resolved the themed axis ticks twice")
    tick_styles(...)
  }), parent = environment(f))
  result <- f(p, ggplot2::theme_bw(), c("axis.ticks.x.bottom", "axis.ticks.y.left"), "red", .6)
  expect_identical(calls, 1L)
  expect_identical(result$guides$guides$x$params$theme, result$guides$guides$y$params$theme)
  expect_identical(p$guides$guides$x$params$theme, guide$params$theme)
})

test_that("An empty frame side selection retains its fill", {
  element <- list(sides = character(), fill = "skyblue", colour = "black")
  output <- .frame_sides_grob(element)
  expect_length(output$children, 1L)
  expect_s3_class(output$children[[1L]], "rect")
  expect_identical(output$children[[1L]]$gp$fill, "skyblue")
})

test_that("Framed custom strip backgrounds share their axis placement", {
  fills <- c("pink", "blue", "green", "red", "purple", "white")
  strip <- ggh4x::strip_themed(background_x = lapply(fills, ggplot2::element_rect))
  p <- ggplot2::ggplot(frame_data(), ggplot2::aes(x, y)) +
    ggplot2::geom_point() + theme_my() + ggh4x::facet_wrap2(~g, strip = strip)
  calc <- ggplot2::calc_element
  placements <- 0L
  local_mocked_bindings(calc_element = function(element, ...) {
    if (identical(element, "strip.placement")) placements <<- placements + 1L
    calc(element, ...)
  }, .package = "ggplot2")
  framed <- fmt_frame(p)
  backgrounds <- framed$facet$strip$given_elements$background_x
  expect_identical(vapply(backgrounds, function(x) x$fill, character(1L)), fills)
  expect_lte(placements, 3L)
})

test_that("Frame side coordinates convert each unit once", {
  f <- .frame_sides_grob
  calls <- 0L
  environment(f) <- list2env(list(as.numeric = function(x, ...) {
    if (grid::is.unit(x)) calls <<- calls + 1L
    base::as.numeric(x, ...)
  }), parent = environment(f))
  g <- f(list(sides = "tlbr", colour = "black"), x = 0.4, y = 0.3, width = 0.4, height = 0.2)
  sides <- g$children[[2L]]
  expect_equal(as.numeric(sides$x0), c(0.2, 0.2, 0.2, 0.6))
  expect_equal(as.numeric(sides$y0), c(0.4, 0.2, 0.2, 0.2))
  expect_identical(calls, 4L)
})

test_that("Framed themed strips share placement with their theme fallback", {
  p <- ggplot2::ggplot(iris, ggplot2::aes(Sepal.Length, Sepal.Width)) + ggplot2::geom_point() +
    ggh4x::facet_wrap2(~Species, strip = ggh4x::strip_themed(background_x = list(ggplot2::element_rect(fill = "red")))) +
    ggplot2::theme_bw() + ggplot2::theme(strip.placement = "outside")
  native <- ggplot2::calc_element
  visits <- 0L
  local_mocked_bindings(calc_element = function(element, ...) {
    if (identical(element, "strip.placement")) visits <<- visits + 1L
    native(element, ...)
  }, .package = "ggplot2")
  q <- .frame_leaf(p)
  expect_identical(visits, 1L)
  expect_identical(q$facet$strip$given_elements$background_x[[1L]]$fill, "red")
})

test_that("Distinct axis guides share calculated ticks from the same theme", {
  guide_theme <- ggplot2::theme(axis.ticks = ggplot2::element_line(linetype = 2))
  bottom <- ggplot2::guide_axis(theme = guide_theme)
  left <- ggplot2::guide_axis(theme = guide_theme, angle = 10)
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point() +
    ggplot2::guides(x = bottom, y = left)
  f <- .frame_guide_ticks
  calls <- 0L
  original <- .frame_tick_styles
  environment(f) <- list2env(list(.frame_tick_styles = function(...) {
    calls <<- calls + 1L
    original(...)
  }), parent = environment(f))
  out <- f(p, ggplot2::theme_bw(), c("axis.ticks.x.bottom", "axis.ticks.y.left"), "red", .6)
  expect_identical(out[["guides"]][["guides"]][["x"]][["params"]][["theme"]],
                   out[["guides"]][["guides"]][["y"]][["params"]][["theme"]])
  expect_identical(out[["guides"]][["guides"]][["y"]][["params"]][["angle"]], 10)
  expect_identical(p[["guides"]][["guides"]][["x"]][["params"]][["theme"]], guide_theme)
  expect_identical(calls, 1L)
})

test_that("Native frame segments keep the established side positions directly", {
  f <- .frame_sides_grob
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(sides))) stop("looked up an already ordered frame side")
    base::match(x, table, ...)
  }), parent = environment(f))
  spec <- list(sides = "rrbtz", colour = "black", fill = "white")
  native <- f(spec, x = .3, y = .4, width = .5, height = .6)[["children"]][[2L]]
  expected <- .frame_sides_grob(spec, x = .3, y = .4, width = .5, height = .6)[["children"]][[2L]]
  expect_identical(native[["name"]], "sides_tbr")
  expect_identical(native[c("x0", "y0", "x1", "y1")], expected[c("x0", "y0", "x1", "y1")])
})

test_that("Framed guides read their original parameters once", {

  guide <- ggplot2::guide_axis(theme = ggplot2::theme(axis.ticks = ggplot2::element_line(linetype = 2)),
                               angle = 8)
  parameters <- guide$params
  reads <- 0L
  observed <- ggplot2::ggproto(NULL, guide)
  makeActiveBinding("params", function() { reads <<- reads + 1L; parameters }, observed)
  p <- ggplot2::ggplot() + ggplot2::guides(x = observed)
  reads <- 0L
  out <- .frame_guide_ticks(p, ggplot2::theme_bw(), "axis.ticks.x.bottom", "darkred", .5)
  expect_identical(reads, 1L)
  expect_identical(out$guides$guides$x$params$angle, parameters$angle)
  expect_identical(out$guides$guides$x$params$theme$axis.ticks.x.bottom$colour, "darkred")

})

test_that("Transparent frame colors reuse the existing missing flags", {

  colors <- rep(c("transparent", NA_character_, "#AABBCC00"), 400L)
  p <- ggplot2::ggplot() + ggplot2::theme(panel.border = ggplot2::element_rect(colour = colors))
  f <- .frame_leaf
  scans <- 0L
  environment(f) <- list2env(list(is.na = function(x) {
    if (length(x) == length(colors)) scans <<- scans + 1L
    base::is.na(x)
  }), parent = environment(f))
  expect_identical(f(p), p)
  expect_identical(scans, 1L)

})

test_that("Wrapped ggh4x strip sides share one placement lookup", {

  p <- ggplot2::ggplot(iris, ggplot2::aes(Sepal.Length, Sepal.Width)) + ggplot2::geom_point() +
    ggh4x::facet_wrap2(~Species, strip = ggh4x::strip_themed(background_x = list(ggplot2::element_rect(fill = "red")))) +
    ggplot2::theme_bw() + ggplot2::theme(strip.placement = "outside")
  native <- ggplot2::calc_element
  reads <- 0L
  local_mocked_bindings(calc_element = function(element, ...) {
    if (identical(element, "strip.placement")) reads <<- reads + 1L
    native(element, ...)
  }, .package = "ggplot2")
  out <- .frame_leaf(p)
  expect_identical(reads, 1L)
  expect_identical(out$facet$strip$given_elements$background_x[[1L]]$fill, "red")

})

test_that("Identical themed strip backgrounds share a framed rectangle", {
  skip_if_not_installed("ggh4x")
  d <- data.frame(x = 1:4, group = rep(c("A", "B"), each = 2L))
  el <- ggplot2::element_rect(fill = "gold")
  p <- ggplot2::ggplot(d, ggplot2::aes(x, x)) + ggplot2::geom_point() +
    ggh4x::facet_wrap2(ggplot2::vars(group),
      strip = ggh4x::strip_themed(background_x = rep(list(el), 8L))) +
    ggplot2::coord_cartesian(clip = "off") +
    ggplot2::theme(panel.border = ggplot2::element_rect(colour = "black"))
  run <- function() .frame_leaf(p)$facet$strip$given_elements$background_x
  expected <- run()
  rect <- ggplot2::element_rect
  calls <- 0L
  local_mocked_bindings(element_rect = function(fill = NULL, ...) {
    if (identical(fill, "gold")) calls <<- calls + 1L
    rect(fill = fill, ...)
  }, .package = "ggplot2")
  expect_identical(run(), expected)
  expect_identical(calls, 1L)
})
