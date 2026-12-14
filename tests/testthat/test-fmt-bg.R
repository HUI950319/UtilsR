bg_plot <- function() {
  ggplot2::ggplot(data.frame(category = factor(c("A", "B", "C")),
                              value = c(2, 5, 3)),
                   ggplot2::aes(category, value)) + ggplot2::geom_point()
}

bg_colors <- c(A = "#E64B35", B = "#4DBBD5", C = "#00A087")

bg_rects <- function(g) {
  result <- if (inherits(g, "rect") && grepl("geom_rect|fmt-bg-stripes", g$name)) {
    data.frame(fill = unname(grDevices::rgb(t(grDevices::col2rgb(g$gp$fill)), maxColorValue = 255)),
               x = as.numeric(g$x), y = as.numeric(g$y),
               width = as.numeric(g$width), height = as.numeric(g$height))
  } else NULL
  children <- if (inherits(g, "gtable")) g$grobs else g$children
  do.call(rbind, c(list(result), lapply(children, bg_rects)))
}

bg_fills <- function(plot) {
  bg_rects(ggplot2::ggplotGrob(plot))$fill
}

bg_grobs <- function(g) {
  if (identical(g$name, "fmt-bg-stripes")) return(list(g))
  children <- if (inherits(g, "gtable")) g$grobs else g$children
  unlist(lapply(children, bg_grobs), recursive = FALSE)
}

test_that("manual background colors override palettes without an optional dependency", {
  p <- bg_plot()
  expect_equal(bg_fills(fmt_bg(p, palcolor = bg_colors)), unname(bg_colors))
  expect_equal(bg_fills(fmt_bg(p, palcolor = unname(bg_colors))), unname(bg_colors))
  expect_equal(bg_fills(fmt_bg(p, palette = "invalid", palcolor = bg_colors)),
                 unname(bg_colors))
  expect_equal(bg_fills(fmt_bg(p, palcolor = "purple")), rep("#A020F0", 3))
  expect_length(p$layers, 1L)
})

test_that("background stripes follow trained order and panel-specific categories", {
  p <- bg_plot()
  q <- fmt_bg(p + ggplot2::scale_x_discrete(limits = c("C", "B", "A")), palcolor = bg_colors)
  expect_equal(bg_fills(q), unname(bg_colors[c("C", "B", "A")]))
  subset <- p
  subset$data <- subset$data[c(1, 3), ]
  expect_equal(bg_fills(fmt_bg(subset + ggplot2::scale_x_discrete(drop = FALSE),
                                palcolor = bg_colors)), unname(bg_colors))
  subset$data$category[2] <- NA
  expect_equal(bg_fills(fmt_bg(subset, palcolor = bg_colors)), c(bg_colors[["A"]], "#CCCCCC"))
  d <- data.frame(category = factor(c("A", "B", "B", "C"), levels = c("A", "B", "C")),
                   value = 1:4, group = c("P1", "P1", "P2", "P2"))
  for (axis in c("x", "y")) {
    p <- if (axis == "x") ggplot2::ggplot(d, ggplot2::aes(category, value)) else
      ggplot2::ggplot(d, ggplot2::aes(value, category))
    p <- p + ggplot2::geom_point() + ggplot2::facet_wrap(~group, scales = paste0("free_", axis))
    q <- fmt_bg(p, palcolor = bg_colors, bg_axis = axis)
    expect_equal(bg_fills(q), unname(bg_colors[c("A", "B", "B", "C")]))
    old <- ggplot2::ggplot_build(p)
    new <- ggplot2::ggplot_build(q)
    expect_identical(new$data[-1], old$data)
    expect_equal(lapply(new$layout$panel_params, function(z) z[[paste0(axis, ".range")]]),
                   lapply(old$layout$panel_params, function(z) z[[paste0(axis, ".range")]]))
  }
  p <- bg_plot() + ggplot2::coord_flip()
  rects <- bg_rects(ggplot2::ggplotGrob(fmt_bg(p, palcolor = bg_colors)))
  expect_equal(rects$fill, unname(bg_colors))
  expect_equal(rects$width, rep(1, 3))
  expect_equal(length(unique(rects$y)), 3L)
})

test_that("background palette errors remain visible and defaults are retained", {
  p <- bg_plot()
  default <- unname(grDevices::rainbow(3))
  expect_equal(bg_fills(fmt_bg(p)), default)
  expect_equal(bg_fills(fmt_bg(p, palcolor = c(A = "black"))),
                 c("#000000", default[-1]))
  if (requireNamespace("plotthis", quietly = TRUE)) {
    expect_error(fmt_bg(p, palette = "invalid"), "palette|Palette")
    expected <- plotthis::palette_this(c("A", "B", "C"), palette = "Paired")
    expect_equal(bg_fills(fmt_bg(p, palette = "Paired")), unname(expected))
  }
  for (colors in list(character(), 1, NA_character_, "invalid-color",
                      c(A = "red", A = "blue"), stats::setNames("red", ""))) {
    expect_error(fmt_bg(p, palcolor = colors), "palcolor")
  }
})

test_that("backgrounds support categorical expressions and layer data", {
  p <- bg_plot()
  character_plot <- p
  character_plot$data$category <- as.character(character_plot$data$category)
  expect_equal(bg_fills(fmt_bg(character_plot, palcolor = bg_colors)), unname(bg_colors))
  logical_plot <- ggplot2::ggplot(data.frame(category = c(TRUE, FALSE), value = 1:2),
                                  ggplot2::aes(category, value)) + ggplot2::geom_point()
  expect_equal(length(bg_fills(fmt_bg(logical_plot))), 2L)
  expression_plot <- ggplot2::ggplot(mtcars, ggplot2::aes(factor(cyl), mpg)) +
    ggplot2::geom_boxplot()
  expect_length(bg_fills(fmt_bg(expression_plot)), 3L)
  pronoun_plot <- ggplot2::ggplot(p$data, ggplot2::aes(.data[["category"]], value)) +
    ggplot2::geom_point()
  expect_equal(bg_fills(fmt_bg(pronoun_plot, palcolor = bg_colors)), unname(bg_colors))
  for (layer_plot in list(
    ggplot2::ggplot(p$data) + ggplot2::geom_point(ggplot2::aes(category, value)),
    ggplot2::ggplot(mapping = ggplot2::aes(category, value)) + ggplot2::geom_point(data = p$data),
    ggplot2::ggplot() + ggplot2::geom_point(data = p$data, ggplot2::aes(category, value)))) {
    before <- ggplot2::ggplot_build(layer_plot)$data
    q <- fmt_bg(layer_plot, palcolor = bg_colors)
    expect_equal(bg_fills(q), unname(bg_colors))
    expect_identical(ggplot2::ggplot_build(q)$data[-1], before)
    expect_length(layer_plot$layers, 1L)
  }
  continuous <- ggplot2::ggplot(mtcars, ggplot2::aes(cyl, mpg)) + ggplot2::geom_point()
  expect_warning(q <- fmt_bg(continuous), "categorical")
  expect_identical(q, continuous)
})

test_that("backgrounds render expression facets and marginal panels without changing fill scales", {
  p <- bg_plot()
  p$data$group <- c("P1", "P1", "P2")
  for (facet in list(ggplot2::facet_wrap(ggplot2::vars(paste0("group_", group))),
                     ggplot2::facet_grid(. ~ group, margins = TRUE),
                     ggplot2::facet_grid(ggplot2::vars(row = substr(group, 2, 2)),
                                           ggplot2::vars(group)))) {
    z <- p + facet + ggplot2::aes(fill = category) +
      ggplot2::scale_fill_manual(values = bg_colors)
    before <- ggplot2::ggplot_build(z)
    q <- fmt_bg(z, palcolor = bg_colors)
    expect_equal(length(bg_fills(q)), 3L * nrow(before$layout$layout))
    after <- ggplot2::ggplot_build(q)
    expect_identical(after$data[-1], before$data)
    expect_identical(after$layout$layout, before$layout$layout)
    expect_identical(q$scales$scales[[1]], z$scales$scales[[1]])
    expect_identical(after$plot$scales$get_scales("fill")$get_limits(),
                       before$plot$scales$get_scales("fill")$get_limits())
  }
})

test_that("backgrounds span log-scaled panels without transforming infinite bounds", {
  for (axis in c("x", "y")) {
    p <- if (axis == "x") bg_plot() + ggplot2::scale_y_log10() else
      ggplot2::ggplot(bg_plot()$data, ggplot2::aes(value, category)) +
        ggplot2::geom_point() + ggplot2::scale_x_log10()
    q <- fmt_bg(p, palcolor = bg_colors, bg_axis = axis)
    expect_silent(g <- ggplot2::ggplotGrob(q))
    rects <- bg_rects(g)
    expect_equal(rects$fill, unname(bg_colors))
    expect_equal(rects[[if (axis == "x") "height" else "width"]], rep(1, 3))
    expect_identical(ggplot2::ggplot_build(q)$data[-1], ggplot2::ggplot_build(p)$data)
  }
})

test_that("backgrounds visit nested data plots while preserving container metadata", {
  p <- bg_plot()
  pw <- (p | p) / (p | p) + patchwork::plot_annotation(title = "Keep", tag_levels = "A")
  q <- fmt_bg(pw, palcolor = bg_colors)
  expect_equal(nrow(bg_rects(patchwork::patchworkGrob(q))), 12L)
  expect_identical(q$patches$layout, pw$patches$layout)
  expect_identical(q$patches$annotation, pw$patches$annotation)
  expect_equal(vapply(.to_plot_list(pw, recurse = TRUE)$plots, function(z) length(z$layers), integer(1)),
                 rep(1L, 4))
  plots <- list(top = p | p, bottom = p | p)
  q <- fmt_bg(plots, palcolor = bg_colors)
  expect_identical(names(q), names(plots))
  expect_equal(vapply(.to_plot_list(q, recurse = TRUE)$plots, function(z) length(z$layers), integer(1)),
                 rep(2L, 4))
  fixed <- patchwork::wrap_elements(full = p)
  pw <- patchwork::free((p | p) / (patchwork::plot_spacer() | fixed))
  expect_silent(q <- fmt_bg(pw, palcolor = bg_colors))
  expect_equal(nrow(bg_rects(patchwork::patchworkGrob(q))), 6L)
  expect_identical(attr(q, "patchwork_free_settings"), attr(pw, "patchwork_free_settings"))
  expect_identical(fmt_bg(fixed, palcolor = bg_colors), fixed)
  inset <- p + patchwork::inset_element(p, 0.1, 0.1, 0.5, 0.5)
  q <- fmt_bg(inset, palcolor = bg_colors)
  expect_equal(nrow(bg_rects(patchwork::patchworkGrob(q))), 3L)
  expect_identical(q[[length(q)]], inset[[length(inset)]])
})

test_that("repeated background formatting replaces only its own layer", {
  p <- bg_plot() + ggplot2::geom_rect(
    data = data.frame(xmin = 0.5, xmax = 1.5, ymin = 1, ymax = 2),
    ggplot2::aes(xmin = xmin, xmax = xmax, ymin = ymin, ymax = ymax),
    fill = "black", inherit.aes = FALSE)
  once <- fmt_bg(p, palcolor = bg_colors)
  twice <- fmt_bg(once, palcolor = bg_colors)
  expect_length(twice$layers, length(once$layers))
  expect_identical(twice$layers[-1], p$layers)
  expect_length(once$layers, 3L)
  changed <- fmt_bg(once, palcolor = c(A = "purple", B = "purple", C = "purple"), alpha = 0.6)
  expect_length(changed$layers, 3L)
  expect_equal(bg_fills(changed)[1:3], rep("#A020F0", 3))
  expect_equal(changed$layers[[1]]$aes_params$alpha, 0.6)
  expect_equal(once$layers[[1]]$aes_params$alpha, 0.3)
  nested <- (bg_plot() | bg_plot()) / (bg_plot() | bg_plot())
  twice <- fmt_bg(fmt_bg(nested, palcolor = bg_colors), palcolor = bg_colors)
  expect_equal(vapply(.to_plot_list(twice, recurse = TRUE)$plots, function(z) length(z$layers), integer(1)),
                 rep(2L, 4))
})

test_that("repeated background formatting retains rendered opacity", {
  skip_if_not_installed("ragg")
  capture <- function(p) {
    grab <- ragg::agg_capture(width = 360, height = 240, units = "px", res = 72)
    on.exit(grDevices::dev.off())
    print(p)
    grab(native = TRUE)
  }
  once <- fmt_bg(bg_plot(), palcolor = bg_colors)
  twice <- fmt_bg(once, palcolor = bg_colors)
  expect_equal(sum(capture(twice) != capture(once)), 0L)
})

test_that("background opacity rejects encoded and dimensional scalars", {
  for (bad in list(matrix(.5), structure(.5, class = "integer64"))) {
    expect_error(fmt_bg(stop("plot evaluated"), alpha = bad), "alpha")
  }
})

test_that("background opacity is validated and zero opacity skips evaluation", {
  p <- bg_plot()
  for (alpha in list(NULL, numeric(), c(0.2, 0.3), NA_real_, NaN, Inf,
                     -0.1, 1.1, TRUE, "0.3", 0.3 + 0i)) {
    expect_error(fmt_bg(p, alpha = alpha), "alpha")
  }
  expect_equal(fmt_bg(p, alpha = 1L)$layers[[1]]$aes_params$alpha, 1L)
  lazy <- ggplot2::ggplot(p$data, ggplot2::aes(stop("mapping evaluated"), value)) +
    ggplot2::geom_point()
  expect_identical(fmt_bg(lazy, alpha = 0), lazy)
  nested <- (p | p) / (p | p) + patchwork::plot_annotation(title = "Keep")
  expect_identical(fmt_bg(nested, alpha = 0), nested)
  expect_identical(fmt_bg(list(first = p, second = p), alpha = 0),
                     list(first = p, second = p))
  once <- fmt_bg(p, palcolor = bg_colors)
  expect_identical(fmt_bg(once, alpha = 0), once)
  expect_error(fmt_bg("invalid", alpha = 0), "Input")
  expect_error(fmt_bg(p, alpha = 0, palcolor = "invalid-color"), "palcolor")
})

test_that("backgrounds skip empty and all-missing categories", {
  for (categories in list(factor(character(), levels = c("A", "B")), character(),
                           factor(c(NA, NA), levels = c("A", "B")),
                           c(NA_character_, NA_character_), c(NA, NA))) {
    p <- ggplot2::ggplot(data.frame(category = categories, value = seq_along(categories)),
                           ggplot2::aes(category, value)) + ggplot2::geom_point()
    expect_identical(fmt_bg(p), p)
  }
  expect_identical(fmt_bg(list()), list())
})

test_that("backgrounds render polar sectors and radial bands", {
  for (axis in c("x", "y")) {
    p <- if (axis == "x") bg_plot() else
      ggplot2::ggplot(bg_plot()$data, ggplot2::aes(value, category)) + ggplot2::geom_point()
    for (theta in c("x", "y")) {
      for (coord in list(ggplot2::coord_polar(theta = theta),
                         ggplot2::coord_radial(theta = theta, inner.radius = 0.15))) {
        z <- p + coord
        q <- fmt_bg(z, palcolor = bg_colors, bg_axis = axis)
        expect_silent(g <- ggplot2::ggplotGrob(q))
        grob <- bg_grobs(g)[[1]]
        expect_equal(unname(grDevices::rgb(t(grDevices::col2rgb(grob$gp$fill)), maxColorValue = 255)),
                       unname(bg_colors))
        expect_identical(ggplot2::ggplot_build(q)$data[-1], ggplot2::ggplot_build(z)$data)
      }
    }
  }
})

test_that("backgrounds use function and formula layer data", {
  d <- bg_plot()$data
  mapped_colors <- stats::setNames(bg_colors, paste0("G", names(bg_colors)))
  for (axis in c("x", "y")) {
    mapping <- if (axis == "x") ggplot2::aes(category2, value) else
      ggplot2::aes(value, category2)
    for (data in list(
      function(x) transform(x, category2 = factor(paste0("G", category))),
      ~transform(.x, category2 = factor(paste0("G", category))))) {
      p <- ggplot2::ggplot(d) + ggplot2::geom_point(data = data, mapping = mapping)
      q <- fmt_bg(p, palcolor = mapped_colors, bg_axis = axis)
      expect_equal(bg_fills(q), unname(mapped_colors))
      expect_identical(ggplot2::ggplot_build(q)$data[-1], ggplot2::ggplot_build(p)$data)
    }
    p <- ggplot2::ggplot() + ggplot2::geom_point(
      data = function(x) transform(d, category2 = factor(paste0("G", category))), mapping = mapping)
    expect_equal(bg_fills(fmt_bg(p, palcolor = mapped_colors, bg_axis = axis)),
                   unname(mapped_colors))
  }
})

test_that("numeric annotations do not hide categorical background mappings", {
  for (axis in c("x", "y")) {
    p <- if (axis == "x") bg_plot() else
      ggplot2::ggplot(bg_plot()$data, ggplot2::aes(value, category)) + ggplot2::geom_point()
    p$layers <- c(list(ggplot2::annotate("text", x = 1, y = 1, label = "note")), p$layers)
    p <- p + if (axis == "x") ggplot2::scale_x_discrete() else ggplot2::scale_y_discrete()
    expect_silent(q <- fmt_bg(p, palcolor = bg_colors, bg_axis = axis))
    expect_equal(bg_fills(q), unname(bg_colors))
    expect_identical(ggplot2::ggplot_build(q)$data[-1], ggplot2::ggplot_build(p)$data)
  }
})

test_that("backgrounds use categorical values produced by statistics", {
  d <- data.frame(category = rep(c("A", "B", "C"), 1:3))
  p <- ggplot2::ggplot(d, ggplot2::aes(category, ggplot2::after_stat(factor(count)))) +
    ggplot2::geom_point(stat = "count")
  colors <- stats::setNames(bg_colors, 1:3)
  expect_silent(q <- fmt_bg(p, palcolor = colors, bg_axis = "y"))
  expect_equal(bg_fills(q), unname(colors))
  expect_identical(ggplot2::ggplot_build(q)$data[-1], ggplot2::ggplot_build(p)$data)
})

test_that("background formatting does not execute random mapping expressions", {
  d <- data.frame(category = factor(rep(c("A", "B", "C"), 20)), value = seq_len(60))
  for (axis in c("x", "y")) {
    mapping <- if (axis == "x") ggplot2::aes(sample(category), value) else
      ggplot2::aes(value, sample(category))
    p <- ggplot2::ggplot(d, mapping) + ggplot2::geom_point()
    set.seed(123)
    seed <- .Random.seed
    q <- fmt_bg(p, palcolor = bg_colors, bg_axis = axis)
    expect_identical(.Random.seed, seed)
    after <- ggplot2::ggplot_build(q)
    set.seed(123)
    before <- ggplot2::ggplot_build(p)
    expect_identical(after$data[-1], before$data)
  }
})

test_that("background formatting leaves mapping and data callbacks to ggplot", {
  d <- bg_plot()$data
  calls <- 0L
  categories <- function(x) {
    calls <<- calls + 1L
    x
  }
  p <- ggplot2::ggplot(d, ggplot2::aes(categories(category), value)) + ggplot2::geom_point()
  q <- fmt_bg(p, palcolor = bg_colors)
  expect_equal(calls, 0L)
  expect_equal(bg_fills(q), unname(bg_colors))
  expect_equal(calls, 1L)
  calls <- 0L
  p <- ggplot2::ggplot(d, ggplot2::aes(category, value)) + ggplot2::geom_point(
    data = function(x) {
      calls <<- calls + 1L
      x
    })
  q <- fmt_bg(p, palcolor = bg_colors)
  expect_equal(calls, 0L)
  expect_equal(bg_fills(q), unname(bg_colors))
  expect_equal(calls, 1L)
})

test_that("deferred mappings retain continuous-axis warnings and palette errors", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(as.numeric(cyl), mpg)) + ggplot2::geom_point()
  expect_silent(q <- fmt_bg(p))
  expect_warning(fills <- bg_fills(q), "categorical")
  expect_null(fills)
  expect_identical(ggplot2::ggplot_build(q)$data[-1], ggplot2::ggplot_build(p)$data)
  if (requireNamespace("plotthis", quietly = TRUE)) {
    p <- ggplot2::ggplot(mtcars, ggplot2::aes(factor(cyl), mpg)) + ggplot2::geom_point()
    expect_error(bg_fills(fmt_bg(p, palette = "invalid")), "palette|Palette")
  }
})

test_that("background category colors are shared across layers and free facets", {
  d <- data.frame(category = factor(rep(c("A", "C"), 2), levels = c("A", "B", "C")),
                   value = 1:4, group = rep(c("P1", "P2"), each = 2))
  extra <- data.frame(category = factor("B", levels = levels(d$category)),
                       value = 5, group = "P2")
  colors <- stats::setNames(unname(bg_colors), c("A", "C", "B"))
  for (axis in c("x", "y")) {
    for (deferred in c(FALSE, TRUE)) {
      mapping <- if (axis == "x") {
        if (deferred) ggplot2::aes(factor(category), value) else ggplot2::aes(category, value)
      } else {
        if (deferred) ggplot2::aes(value, factor(category)) else ggplot2::aes(value, category)
      }
      p <- ggplot2::ggplot(d, mapping) + ggplot2::geom_point() +
        ggplot2::geom_point(data = extra) +
        ggplot2::facet_wrap(~group, scales = paste0("free_", axis))
      before <- ggplot2::ggplot_build(p)
      categories <- unlist(lapply(seq_len(nrow(before$layout$layout)), function(i) {
        before$layout$get_scales(i)[[axis]]$get_limits()
      }), use.names = FALSE)
      q <- fmt_bg(p, palcolor = unname(bg_colors), bg_axis = axis)
      expect_equal(bg_fills(q), unname(colors[categories]))
      expect_equal(bg_fills(fmt_bg(p, palcolor = bg_colors, bg_axis = axis)),
                     unname(bg_colors[categories]))
      defaults <- stats::setNames(grDevices::rainbow(3), names(colors))
      expect_equal(bg_fills(fmt_bg(p, bg_axis = axis)), unname(defaults[categories]))
      if (requireNamespace("plotthis", quietly = TRUE)) {
        palette_colors <- plotthis::palette_this(names(colors), palette = "Paired")
        expect_equal(bg_fills(fmt_bg(p, palette = "Paired", bg_axis = axis)),
                       unname(palette_colors[categories]))
      }
      after <- ggplot2::ggplot_build(q)
      expect_identical(after$data[-1], before$data)
      expect_equal(lapply(after$layout$panel_params, function(z) z[[paste0(axis, ".range")]]),
                     lapply(before$layout$panel_params, function(z) z[[paste0(axis, ".range")]]))
    }
  }
})

test_that("repeated backgrounds retain a bounded serializable object", {
  once <- fmt_bg(bg_plot(), palcolor = bg_colors)
  repeated <- once
  for (i in seq_len(9)) repeated <- fmt_bg(repeated, palcolor = bg_colors)
  first_size <- length(serialize(once, NULL))
  repeated_bytes <- serialize(repeated, NULL)
  expect_lte(length(repeated_bytes), first_size * 1.05)
  restored <- unserialize(repeated_bytes)
  expect_length(restored$layers, 2L)
  expect_equal(bg_fills(restored), unname(bg_colors))
  expect_identical(ggplot2::ggplot_build(restored)$data[-1], ggplot2::ggplot_build(bg_plot())$data)
})

test_that("all-missing facet panels retain their missing-category background", {
  d <- data.frame(category = factor(c("A", "B", NA, NA)), value = 1:4,
                   group = rep(c("P1", "P2"), each = 2))
  for (axis in c("x", "y")) {
    for (deferred in c(FALSE, TRUE)) {
      mapping <- if (axis == "x") {
        if (deferred) ggplot2::aes(factor(category), value) else ggplot2::aes(category, value)
      } else {
        if (deferred) ggplot2::aes(value, factor(category)) else ggplot2::aes(value, category)
      }
      p <- ggplot2::ggplot(d, mapping) + ggplot2::geom_point() +
        ggplot2::facet_wrap(~group, scales = paste0("free_", axis))
      q <- fmt_bg(p, palcolor = bg_colors, bg_axis = axis)
      expect_equal(bg_fills(q), c(unname(bg_colors[c("A", "B")]), "#CCCCCC"))
      expect_identical(ggplot2::ggplot_build(q)$data[-1], ggplot2::ggplot_build(p)$data)
    }
  }
  empty <- ggplot2::ggplot(data.frame(category = c(NA_character_, NA_character_), value = 1:2),
                            ggplot2::aes(factor(category), value)) + ggplot2::geom_point()
  expect_null(bg_fills(fmt_bg(empty)))
  changed <- fmt_bg(bg_plot(), palcolor = bg_colors)
  changed$data$category <- factor(c(NA, NA, NA))
  expect_null(bg_fills(fmt_bg(changed, palcolor = bg_colors)))
})

test_that("complete manual colors cover the displayed scale categories", {
  for (axis in c("x", "y")) {
    for (deferred in c(FALSE, TRUE)) {
      mapping <- if (axis == "x") {
        if (deferred) ggplot2::aes(factor(category), value) else ggplot2::aes(category, value)
      } else {
        if (deferred) ggplot2::aes(value, factor(category)) else ggplot2::aes(value, category)
      }
      p <- ggplot2::ggplot(bg_plot()$data, mapping) + ggplot2::geom_point(na.rm = TRUE)
      scale_axis <- if (axis == "x") ggplot2::scale_x_discrete else ggplot2::scale_y_discrete
      for (limits in list(c("A", "C"), c("D", "A"), function(x) c("C", "A"))) {
        shown <- if (is.function(limits)) limits(c("A", "B", "C")) else limits
        colors <- c(bg_colors, D = "#A020F0")[shown]
        original <- p + scale_axis(limits = limits)
        q <- fmt_bg(original, palette = "invalid", palcolor = colors, bg_axis = axis)
        expect_equal(bg_fills(q), unname(colors))
        expect_identical(ggplot2::ggplot_build(q)$data[-1], ggplot2::ggplot_build(original)$data)
      }
    }
    if (requireNamespace("plotthis", quietly = TRUE)) {
      q <- fmt_bg(p + scale_axis(limits = c("A", "D")), palette = "invalid",
                    palcolor = c(A = "red"), bg_axis = axis)
      expect_error(bg_fills(q), "palette|Palette")
    }
  }
})

test_that("explicit discrete axes support numeric mapped and fixed positions", {
  d <- data.frame(position = 1:3, value = c(2, 5, 3))
  for (axis in c("x", "y")) {
    for (fixed in c(FALSE, TRUE)) {
      p <- if (axis == "x") {
        if (fixed) ggplot2::ggplot(d, ggplot2::aes(y = value)) + ggplot2::geom_point(x = 1:3) else
          ggplot2::ggplot(d, ggplot2::aes(position, value)) + ggplot2::geom_point()
      } else {
        if (fixed) ggplot2::ggplot(d, ggplot2::aes(x = value)) + ggplot2::geom_point(y = 1:3) else
          ggplot2::ggplot(d, ggplot2::aes(value, position)) + ggplot2::geom_point()
      }
      scale_axis <- if (axis == "x") ggplot2::scale_x_discrete else ggplot2::scale_y_discrete
      p <- p + scale_axis(limits = names(bg_colors))
      for (original in list(p, p + ggplot2::coord_flip())) {
        expect_silent(q <- fmt_bg(original, palcolor = bg_colors, bg_axis = axis))
        expect_equal(bg_fills(q), unname(bg_colors))
        before <- ggplot2::ggplot_build(original)
        after <- ggplot2::ggplot_build(q)
        expect_identical(after$data[-1], before$data)
        expect_equal(lapply(after$layout$panel_params, function(z) list(z$x.range, z$y.range)),
                       lapply(before$layout$panel_params, function(z) list(z$x.range, z$y.range)))
      }
    }
  }
})

test_that("backgrounds stay inside panels while foreground clipping remains off", {
  for (axis in c("x", "y")) {
    p <- if (axis == "x") {
      bg_plot() + ggplot2::annotate("point", x = 1.72, y = 3, size = 3) +
        ggplot2::coord_cartesian(xlim = c(1.75, 2.25), ylim = c(1, 6),
                                  expand = FALSE, clip = "off")
    } else {
      ggplot2::ggplot(bg_plot()$data, ggplot2::aes(value, category)) +
        ggplot2::geom_point() + ggplot2::annotate("point", x = 3, y = 1.72, size = 3) +
        ggplot2::coord_cartesian(xlim = c(1, 6), ylim = c(1.75, 2.25),
                                  expand = FALSE, clip = "off")
    }
    q <- fmt_bg(p, palcolor = bg_colors, bg_axis = axis)
    expect_identical(q$coordinates$clip, "off")
    expect_identical(ggplot2::ggplot_build(q)$data[-1], ggplot2::ggplot_build(p)$data)
    if (requireNamespace("ragg", quietly = TRUE)) {
      render <- function(plot) {
        capture <- ragg::agg_capture(width = 400, height = 300, res = 72, background = "white")
        on.exit(grDevices::dev.off())
        print(plot + ggplot2::theme_void() +
                ggplot2::theme(plot.margin = ggplot2::margin(30, 30, 30, 30)))
        capture()
      }
      original <- render(p)
      formatted <- render(q)
      outside <- row(original) <= 25 | row(original) > 275 |
        col(original) <= 25 | col(original) > 375
      expect_true(any(original[outside] != "white"))
      expect_equal(sum(formatted[outside] != original[outside]), 0L)
    }
  }
})

test_that("background colours reject arrays before inspecting plots", {
  expect_error(fmt_bg(stop("plot evaluated"), palcolor = matrix("red")), "palcolor")
  p <- ggplot2::ggplot(data.frame(x = c("A", "B"), y = 1:2), ggplot2::aes(x, y)) + ggplot2::geom_point()
  expect_s3_class(ggplot2::ggplotGrob(fmt_bg(p, palcolor = c(A = "red", B = "blue"))), "gtable")
})

test_that("background stripes share trained scales across fixed facets", {
  d <- data.frame(category = rep(LETTERS[1:3], 4L), value = 1:12, panel = rep(1:4, each = 3L))
  p <- ggplot2::ggplot(d, ggplot2::aes(category, value)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(ggplot2::vars(panel))
  q <- fmt_bg(p, palcolor = bg_colors)
  expected <- bg_rects(ggplot2::ggplotGrob(q))
  b <- ggplot2::ggplot_build(q)
  getter <- b$layout$get_scales
  calls <- 0L
  b$layout$get_scales <- function(i) {
    calls <<- calls + 1L
    if (calls > 1L) stop("looked up a fixed axis scale twice")
    getter(i)
  }
  expect_equal(bg_rects(ggplot2::ggplot_gtable(b)), expected)
  expect_identical(calls, 0L)
})

test_that("background stripes map a shared fixed scale once", {
  d <- data.frame(category = rep(LETTERS[1:3], 4L), value = 1:12, panel = rep(1:4, each = 3L))
  p <- ggplot2::ggplot(d, ggplot2::aes(category, value)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(ggplot2::vars(panel))
  q <- fmt_bg(p, palcolor = bg_colors)
  expected <- bg_rects(ggplot2::ggplotGrob(q))
  b <- ggplot2::ggplot_build(q)
  scale <- b$layout$panel_scales_x[[1L]]
  native_map <- scale$map
  maps <- 0L
  scale$map <- function(x, ...) {
    if (identical(x, LETTERS[1:3])) {
      maps <<- maps + 1L
      if (maps > 1L) stop("remapped a shared scale")
    }
    native_map(x, ...)
  }
  layer <- b$plot$layers[[1L]]
  grobs <- layer$geom$draw_layer(b$data[[1L]], layer$computed_geom_params, b$layout, b$layout$coord)
  expect_identical(maps, 1L)
  actual <- do.call(rbind, lapply(grobs, bg_rects))
  rownames(actual) <- rownames(expected) <- NULL
  expect_equal(actual, expected)
})

test_that("background stripes follow reordered discrete scale positions", {
  d <- data.frame(g = factor(LETTERS[1:3]), y = 1:3)
  p <- ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_point()
  colors <- c(A = "red", B = "green", C = "blue")
  scale <- ggplot2::scale_x_discrete()
  scale$map <- function(self, x, limits = self$get_limits()) {
    pos <- ggplot2::ggproto_parent(ggplot2::ScaleDiscretePosition, self)$map(x, limits)
    if (is.character(x) || is.factor(x)) 4 - as.numeric(pos) else pos
  }
  p <- p + scale
  out <- fmt_bg(p, palcolor = colors, alpha = 1)
  gt <- ggplot2::ggplotGrob(out)
  find <- function(g) {
    if (identical(g$name, "fmt-bg-stripes")) return(list(g))
    kids <- if (inherits(g, "gtable")) g$grobs else as.list(g$children)
    unlist(lapply(kids, find), recursive = FALSE)
  }
  stripe <- find(gt)[[1L]]
  expect_true(all(as.numeric(stripe$width) > 0))
  expect_identical(toupper(stripe$gp$fill), c("#0000FF", "#00FF00", "#FF0000"))
})

test_that("background stripe placeholders cannot create new facet levels", {
  d <- data.frame(x = rep(c("A", "B"), 2L), y = 1:4, .bg = rep(c("first", "second"), each = 2L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_grid(rows = ggplot2::vars(.bg))
  base <- ggplot2::ggplot_build(p)
  expect_no_warning(built <- ggplot2::ggplot_build(fmt_bg(p)))
  expect_identical(built$layout$layout, base$layout$layout)
  expect_identical(built$data[[2L]], base$data[[1L]])
})

test_that("background stripe colours use factor limit labels", {
  d <- data.frame(g = LETTERS[1:3], y = 1:3)
  p <- ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_point()
  cols <- c(B = "blue", C = "red", A = "green")
  draw <- function(limits) bg_rects(suppressWarnings(ggplot2::ggplotGrob(
    fmt_bg(p + ggplot2::scale_x_discrete(limits = limits), palcolor = cols, alpha = 1))))
  expect_equal(draw(factor(c("C", "A"), levels = LETTERS[1:3])), draw(c("C", "A")))
})

test_that("background stripe midpoints preserve extreme finite discrete positions", {
  if ("continuous.limits" %in% names(formals(ggplot2::scale_x_discrete))) {
    d <- data.frame(x = factor(c("a", "b", "c")), y = 1:3)
    p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
      ggplot2::scale_x_discrete(palette = function(n) c(5e307, 1.2e308, 1.7e308),
        continuous.limits = c(0, 1.7e308), expand = ggplot2::expansion(0, 0))
    result <- fmt_bg(p, palcolor = c(a = "red", b = "green", c = "blue"))
    widths <- bg_rects(ggplot2::ggplotGrob(result))$width
    expect_equal(widths, c(0.5, 0.352941176470588, 0.147058823529412))
  } else {
    expect_length(bg_fills(fmt_bg(bg_plot(), palcolor = bg_colors)), 3L)
  }
})

test_that("finite background stripe positions keep their complete vectors", {
  fn <- fmt_bg
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, i, ...) {
    if (identical(substitute(i), quote(keep)) && length(x) > 5L &&
        is.logical(i) && all(i)) stop("copied complete trained stripe positions")
    base::"["(x, i, ...)
  }
  environment(fn) <- env
  env$fmt_bg <- fn
  d <- data.frame(g = rep(letters[1:15], 4L), y = 1:60)
  p <- ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_point()
  actual <- ggplot2::ggplotGrob(fn(p))
  expected <- ggplot2::ggplotGrob(fmt_bg(p))
  expect_identical(actual$layout, expected$layout)
  expect_length(actual$grobs, length(expected$grobs))
})

test_that("background category level discovery avoids refactoring rows", {
  fn <- fmt_bg
  vals <- rep(c("C", "A", "B", NA), 50L)
  inputs <- list(vals, ordered(vals, levels = c("B", "A", "C", "unused")),
    rep(c(TRUE, FALSE, NA), 80L), addNA(factor(vals)))
  env <- list2env(list(factor = function(x, ...) {
    if (length(x) > 10L) stop("rebuilt full background category factors")
    base::factor(x, ...)
  }, droplevels = function(x, ...) {
    if (length(x) > 10L) stop("rebuilt full background category factors")
    base::droplevels(x, ...)
  }), parent = environment(fn))
  environment(fn) <- env
  env$fmt_bg <- fn
  for (x in inputs) {
    p <- ggplot2::ggplot(data.frame(x = x, y = seq_along(x)), ggplot2::aes(x, y)) +
      ggplot2::geom_point()
    expect_identical(bg_fills(fn(p)), bg_fills(fmt_bg(p)))
  }
})

test_that("background recognition skips masks for complete ordinary categories", {
  fn <- fmt_bg
  env <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(values)) && length(x) == 180L && !anyNA(x))
      stop("allocated a mask for complete background categories")
    base::is.na(x)
  }), parent = environment(fn))
  environment(fn) <- env
  for (values in list(rep(c("C", "A", "B"), 60L), factor(rep(c("C", "A", "B"), 60L)))) {
    p <- ggplot2::ggplot(data.frame(g = values, y = seq_along(values)), ggplot2::aes(g, y)) +
      ggplot2::geom_point()
    expect_identical(bg_fills(fn(p)), bg_fills(fmt_bg(p)))
  }
})

test_that("explicit discrete limits supply background stripes on missing categories", {
  p <- ggplot2::ggplot(data.frame(g = c(NA_character_, NA_character_), y = 1:2),
    ggplot2::aes(g, y)) + ggplot2::geom_point(na.rm = TRUE) +
    ggplot2::scale_x_discrete(limits = c("B", "A"), na.translate = FALSE, guide = "none")
  expect_identical(bg_fills(fmt_bg(p, palcolor = bg_colors)), unname(bg_colors[c("B", "A")]))
})

test_that("complete trained background values skip missing colour replacement", {
  p <- bg_plot()
  fn <- fmt_bg
  env <- list2env(list("[<-" = function(x, i, ..., value) {
    if (identical(value, "grey80") && is.logical(i) && !any(i))
      stop("replaced absent background missing categories")
    base::"[<-"(x, i, ..., value = value)
  }), parent = environment(fn))
  environment(fn) <- env
  env$fmt_bg <- fn
  expect_identical(bg_fills(fn(p, palcolor = bg_colors)), unname(bg_colors))
})

test_that("background placeholders stay invisible to dynamic facet columns", {
  d <- data.frame(g = c("A", "B", "A", "B"), y = 1:4, .bg = rep(c("L", "R"), each = 2L))
  facet_name <- ".bg"
  p <- ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(ggplot2::vars(get(facet_name)))
  q <- fmt_bg(p, palcolor = bg_colors)
  expect_identical(ggplot2::ggplot_build(q)$layout$layout, ggplot2::ggplot_build(p)$layout$layout)
  expect_equal(length(bg_grobs(ggplot2::ggplotGrob(q))), 2L)
})

test_that("free background stripes use trained scale indices directly", {
  fn <- fmt_bg
  environment(fn) <- list2env(list("match" = function(x, table, ...) {
    if (identical(substitute(x), quote(distinct)) && identical(substitute(table), quote(scale_ids))) stop("unexpected match in fmt_bg")
    base::match(x, table, ...)
  }), parent = environment(fn))
  environment(fn)$fmt_bg <- fn
  d <- data.frame(category = c("A", "B", "A", "C", "B", "C"), value = 1:6,
    row = rep(c("p", "q"), each = 3L), column = rep(c("r", "s", "s"), 2L))
  for (axis in c("x", "y")) {
    mapping <- if (axis == "x") ggplot2::aes(category, value) else ggplot2::aes(value, category)
    p <- ggplot2::ggplot(d, mapping) + ggplot2::geom_point() +
      ggplot2::facet_grid(ggplot2::vars(row), ggplot2::vars(column), scales = paste0("free_", axis))
    stripes <- function(f) bg_rects(ggplot2::ggplotGrob(f(p, bg_axis = axis, palcolor = bg_colors)))
    expect_identical(stripes(fn), stripes(fmt_bg))
    expect_equal(nrow(stripes(fn)), if (axis == "x") 10L else 8L)
  }
})

test_that("complete trained stripe labels skip a second missing-value mask", {
  fn <- fmt_bg
  environment(fn) <- list2env(list("is.na" = function(x) {
    if (identical(substitute(x), quote(trained_limits)) && length(x) > 5L && !anyNA(x)) stop("unexpected is.na in fmt_bg")
    base::is.na(x)
  }), parent = environment(fn))
  environment(fn)$fmt_bg <- fn
  d <- data.frame(g = letters[seq_len(12L)], y = seq_len(12L))
  p <- ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_point()
  expect_identical(bg_fills(fn(p)), bg_fills(fmt_bg(p)))
  d$g[1L] <- NA_character_
  p$data <- d
  expect_identical(bg_fills(fn(p)), bg_fills(fmt_bg(p)))
})

test_that("per-panel and shared background scales need no remapping lookup", {
  fn <- fmt_bg
  environment(fn) <- list2env(list("match" = function(x, table, ...) {
    if (identical(substitute(x), quote(scale_ids)) && identical(substitute(table), quote(distinct)) &&
      (length(x) == length(table) || length(table) == 1L)) stop("unexpected match in fmt_bg")
    base::match(x, table, ...)
  }), parent = environment(fn))
  environment(fn)$fmt_bg <- fn
  d <- data.frame(g = rep(c("A", "B", "A", "C"), 3L), y = 1:12, panel = rep(1:6, each = 2L))
  p <- ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_point()
  for (scales in c("fixed", "free_x")) {
    q <- p + ggplot2::facet_wrap(ggplot2::vars(panel), scales = scales)
    draw <- function(f) bg_rects(ggplot2::ggplotGrob(f(q, palcolor = bg_colors)))
    expect_identical(draw(fn), draw(fmt_bg))
  }
})

test_that("Sort ordinary text categories without refactoring a plot axis", {
  d <- data.frame(x = c("c", "b", "", NA, "a", "b"), y = 1:6)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  fn <- fmt_bg
  environment(fn) <- list2env(list(factor = function(x, ...) {
    if (identical(substitute(x), quote(if (is.object(axis_values)) axis_values else unique(axis_values))))
      stop("refactored the character background dictionary")
    base::factor(x, ...)
  }), parent = environment(fn))
  actual <- fn(p)
  expect_identical(ggplot2::layer_data(actual, 2L)$x, ggplot2::layer_data(fmt_bg(p), 2L)$x)
  expect_no_error(ggplot2::ggplot_gtable(ggplot2::ggplot_build(actual)))
})

test_that("Fixed position overrides cannot add untrained stripe colors", {
  d <- data.frame(g = c("A", "B"), v = 1:2)
  extra <- data.frame(g = "ZZ", v = 3)
  other <- ggplot2::geom_point(ggplot2::aes(g, v), data = d)
  p <- ggplot2::ggplot() +
    ggplot2::geom_point(ggplot2::aes(g, v), data = extra, x = 1) + other
  expected <- ggplot2::ggplot() +
    ggplot2::geom_point(ggplot2::aes(y = v), data = extra, x = 1) + other
  draw <- function(plot) bg_fills(fmt_bg(plot, palcolor = c("red", "blue")))
  expect_identical(draw(p), draw(expected))
  expect_identical(draw(expected), c("#FF0000", "#0000FF"))
})

test_that("An explicitly removed inherited axis never supplies stripe colors", {
  observed <- data.frame(g = c("A", "B"), v = 1:2)
  unused <- data.frame(g = "ZZ")
  axis <- ggplot2::geom_point(ggplot2::aes(g, v), data = observed)
  rectangle <- ggplot2::geom_rect(ggplot2::aes(x = NULL, xmin = .4, xmax = .6, ymin = 0, ymax = 1))
  actual <- ggplot2::ggplot(unused, ggplot2::aes(x = g)) + rectangle + axis
  expected <- ggplot2::ggplot(unused) + rectangle + axis
  show <- function(p) bg_fills(fmt_bg(p, palcolor = c("red", "blue")))
  expect_identical(show(actual), show(expected))
  expect_identical(show(expected)[1:2], c("#FF0000", "#0000FF"))
})

test_that("Background stripes can use an aligned color palette directly", {
  fn <- fmt_bg
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(values)) && identical(x, table))
      stop("matched the same ordered background color labels")
    base::match(x, table, ...)
  }), parent = environment(fn))
  environment(fn)$fmt_bg <- fn
  d <- data.frame(x = factor(rep(c("C", "A", "B"), 10L), levels = c("C", "A", "B")),
                  y = seq_len(30L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  colors <- c(C = "#112233AA", A = "red", B = "blue")
  show <- function(f) bg_fills(f(p, palcolor = colors))
  expect_identical(show(fn), show(fmt_bg))
})

test_that("Ordered character background categories need no distinct-level sort", {
  d <- data.frame(x = sprintf("x%05d", 1:1100), y = 1:1100)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  f <- fmt_bg
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(axis_values)) && length(x) >= 1024L)
      stop("deduplicated ordered character background categories")
    base::unique(x, ...)
  }), parent = environment(f))
  run <- function(fn) bg_fills(fn(p, palcolor = c("red", "blue")))
  expect_identical(run(f), run(fmt_bg))
  expect_length(run(f), nrow(d))
})

test_that("Logical background stripe labels retain their native discrete order", {
  d <- data.frame(x = rep(c(TRUE, FALSE, TRUE), 450L), y = seq_len(1350L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  fn <- fmt_bg
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(axis_values)) && is.logical(x))
      stop("deduplicated each logical background value")
    base::unique(x, ...)
  }), parent = environment(fn))
  draw <- function(f) ggplot2::ggplot_build(f(p))$data[[1L]]
  expect_identical(draw(fn), draw(fmt_bg))
})

test_that("Partial stripe palettes match their named entries once per resolution", {
  data <- data.frame(x = factor(c("a", "b", "c")), y = 1:3)
  plot <- ggplot2::ggplot(data, ggplot2::aes(x, y)) + ggplot2::geom_col()
  f <- fmt_bg
  environment(f) <- list2env(list(`%in%` = function(x, table) {
    if (identical(substitute(x), quote(lvs)) && identical(table, "b") &&
        any(vapply(sys.calls(), function(call) {
          is.call(call) && identical(call[[1L]], quote(resolve_bg_colors))
        }, logical(1)))) stop("looked up partial stripe colors again")
    base::`%in%`(x, table)
  }), parent = environment(f))
  scope <- environment(f)
  scope$fmt_bg <- f
  p <- fmt_bg(plot, palcolor = c(b = "#AA3300"))
  q <- f(plot, palcolor = c(b = "#AA3300"))
  stripes <- function(p) {
    g <- ggplot2::ggplotGrob(p)
    panel <- g$grobs[[match("panel", g$layout$name)]]
    panel$children[["fmt-bg-stripes"]]$gp$fill
  }
  expect_identical(stripes(q), stripes(p))
  expect_length(stripes(q), 3L)
})

test_that("Observed factor stripe palettes retain their full level dictionary", {
  data <- data.frame(x = factor(c("b", "a", "c", "b")), y = 1:4)
  p <- ggplot2::ggplot(data, ggplot2::aes(x, y)) + ggplot2::geom_col()
  f <- fmt_bg
  environment(f) <- list2env(list(`[` = function(x, ...) {
    if (identical(substitute(x), quote(levels(axis_values))))
      stop("copied all background factor labels")
    base::`[`(x, ...)
  }), parent = environment(f))
  a <- f(p)
  b <- fmt_bg(p)
  stripe_data <- function(p) ggplot2::ggplot_build(p)$data[[1L]]
  expect_identical(stripe_data(a), stripe_data(b))
})

test_that("Layer-free categorical backgrounds retain the original trained axes", {
  d <- data.frame(x = factor(c("B", "A", "C")), y = c(10, 20, 40))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y))
  panel <- function(plot) ggplot2::ggplot_build(plot)$layout$panel_params[[1L]]
  out <- fmt_bg(p)
  expect_identical(panel(out)$x$get_limits(), panel(p)$x$get_limits())
  expect_identical(panel(out)$y.range, panel(p)$y.range)
  expect_no_warning(ggplot2::ggplotGrob(out))
})

test_that("Adjacent categorical backgrounds reuse their prepared colours", {
  d <- data.frame(x = factor(c("B", "A", "C")), y = c(1, 3, 2))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  calls <- 0L
  rainbow <- grDevices::rainbow
  local_mocked_bindings(rainbow = function(...) {
    calls <<- calls + 1L
    rainbow(...)
  }, .package = "grDevices")
  out <- fmt_bg(list(p, p))
  expect_identical(calls, 1L)
  expect_s3_class(out[[1L]]$layers[[1L]]$geom, "GeomBgStripes")
  expect_s3_class(out[[2L]]$layers[[1L]]$geom, "GeomBgStripes")
})

test_that("Categorical background scans stop when the first category is available", {
  d <- data.frame(x = factor(rep(c("B", NA, "A"), 700L)), y = seq_len(2100L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  f <- fmt_bg
  environment(f) <- list2env(list(anyNA = function(x, ...) {
    if (is.factor(x) && length(x) == nrow(d)) stop("rescanned an already observed background column")
    base::anyNA(x, ...)
  }), parent = environment(f))
  out <- f(p)
  expect_s3_class(out$layers[[1L]]$geom, "GeomBgStripes")
  expect_identical(ggplot2::layer_data(out, 2L), ggplot2::layer_data(p, 1L))
})

test_that("Aligned named stripe palettes bypass a second index lookup", {
  d <- data.frame(group = factor(c("A", "B", "A")), value = 1:3)
  p <- ggplot2::ggplot(d, ggplot2::aes(group, value)) + ggplot2::geom_point()
  fill <- c(A = "#225577", B = "#AACC99")
  output <- fmt_bg(p, palcolor = fill)
  expected <- ggplot2::ggplotGrob(output)
  geom <- output$layers[[1L]]$geom
  draw <- environment(geom$draw_layer)$f
  environment(draw) <- list2env(list(`[` = function(x, i, ...) {
    if (identical(x, fill) && !missing(i) && identical(i, names(fill)))
      stop("reordered an aligned stripe palette")
    base::`[`(x, i, ...)
  }), parent = environment(draw))
  output$layers[[1L]]$geom <- ggplot2::ggproto(NULL, geom, draw_layer = draw)
  actual <- ggplot2::ggplotGrob(output)
  rect <- function(g) {
    panel <- g$grobs[[match("panel", g$layout$name)]]
    panel$children[["fmt-bg-stripes"]]$gp$fill
  }
  expect_identical(rect(actual), rect(expected))
  expect_length(rect(actual), 2L)
})

test_that("Logical background axes use their distinct observed endpoints", {
  d <- data.frame(x = rep(c(FALSE, TRUE), 650L), y = seq_len(1300L))
  plot <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  f <- fmt_bg
  environment(f) <- list2env(list(sum = function(..., na.rm = FALSE) {
    if (identical(substitute(list(...))[[2L]], quote(axis_values)))
      stop("summed all logical background observations to find both levels")
    base::sum(..., na.rm = na.rm)
  }), parent = environment(f))
  expect_identical(bg_fills(f(plot)), bg_fills(fmt_bg(plot)))
})

test_that("Complete wide background stripes skip their finite-position mask", {
  n <- 1100L
  d <- data.frame(x = sprintf("X%04d", seq_len(n)), y = seq_len(n))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::theme(axis.text.x = ggplot2::element_blank())
  f <- fmt_bg
  environment(f) <- list2env(list(is.finite = function(x) {
    if (identical(substitute(x), quote(positions)) && length(x) == n)
      stop("allocated finite-position flags for complete background stripes")
    base::is.finite(x)
  }), parent = environment(f))
  environment(f)[["fmt_bg"]] <- f
  expect_identical(bg_rects(ggplot2::ggplotGrob(f(p))), bg_rects(ggplot2::ggplotGrob(fmt_bg(p))))
})

test_that("One trained stripe scale uses its limits directly", {

  d <- data.frame(x = factor(sprintf("g%03d", seq_len(160L))), y = seq_len(160L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  output <- fmt_bg(p)
  expected <- ggplot2::ggplotGrob(output)
  geom <- output$layers[[1L]]$geom
  draw <- environment(geom$draw_layer)$f
  environment(draw) <- list2env(list(lapply = function(X, FUN, ...) {
    if (identical(substitute(X), quote(trained))) stop("rebuilt the list for one trained stripe scale")
    base::lapply(X, FUN, ...)
  }), parent = environment(draw))
  output$layers[[1L]]$geom <- ggplot2::ggproto(NULL, geom, draw_layer = draw)
  rect <- function(g) g$grobs[[match("panel", g$layout$name)]]$children[["fmt-bg-stripes"]]$gp$fill
  expect_identical(rect(ggplot2::ggplotGrob(output)), rect(expected))
  expect_length(rect(expected), nrow(d))

})
