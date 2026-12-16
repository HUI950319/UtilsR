legend_test_plot <- function(continuous = FALSE) {
  d <- data.frame(x = 1:6, y = c(2, 4, 3, 5, 4, 6),
                  group = factor(rep(c("a", "b", "c"), 2)), value = 1:6)
  mapping <- if (continuous) ggplot2::aes(x, y, colour = value) else
    ggplot2::aes(x, y, colour = group)
  ggplot2::ggplot(d, mapping) + ggplot2::geom_point()
}

legend_test_labels <- function(g) {
  labels <- if (inherits(g, "text")) as.character(g$label) else character()
  children <- if (inherits(g, "gtable")) g$grobs else g$children
  c(labels, unlist(lapply(children, legend_test_labels), use.names = FALSE))
}

test_that("legend titles cover default scales and layer mappings", {
  p <- legend_test_plot()
  changed <- fmt_legend(p, title = "New group")
  labels <- legend_test_labels(ggplot2::ggplotGrob(changed))
  expect_true("New group" %in% labels)
  expect_false("group" %in% labels)
  expect_true("group" %in% legend_test_labels(ggplot2::ggplotGrob(p)))
  expect_identical(ggplot2::ggplot_build(p)$data,
                   ggplot2::ggplot_build(changed)$data)
  layer_plot <- ggplot2::ggplot(p$data, ggplot2::aes(x, y)) +
    ggplot2::geom_point(ggplot2::aes(shape = group))
  expect_true("Layer group" %in% legend_test_labels(
    ggplot2::ggplotGrob(fmt_legend(layer_plot, title = "Layer group"))))
})

test_that("legend title updates leave shared scales and guides unchanged", {
  guide <- ggplot2::guide_legend(title = "Guide title", reverse = TRUE)
  sc <- ggplot2::scale_colour_discrete(name = "Scale title", guide = guide)
  original <- legend_test_plot() + sc
  sibling <- legend_test_plot() + sc
  changed <- fmt_legend(original, title = "Replacement")
  expect_identical(sc$name, "Scale title")
  expect_identical(original$scales$scales[[1]]$name, "Scale title")
  expect_identical(sibling$scales$scales[[1]]$name, "Scale title")
  expect_identical(guide$params$title, "Guide title")
  expect_true(changed$scales$scales[[1]]$guide$params$reverse)
  expect_true("Replacement" %in% legend_test_labels(ggplot2::ggplotGrob(changed)))
  expect_true("Guide title" %in% legend_test_labels(ggplot2::ggplotGrob(original)))
  explicit <- original + ggplot2::guides(colour = guide)
  output <- fmt_legend(explicit, title = "Explicit guide")
  expect_true("Explicit guide" %in% legend_test_labels(ggplot2::ggplotGrob(output)))
  expect_identical(explicit$guides$guides$colour$params$title, "Guide title")
})

test_that("legend titles recycle across editable nested plots", {
  p <- legend_test_plot()
  nested <- (p | patchwork::plot_spacer()) / (p | p)
  output <- fmt_legend(nested, title = c("First", "Second"))
  leaves <- .to_plot_list(output, recurse = TRUE)$plots
  expect_identical(vapply(leaves, function(x) x$labels$colour, character(1)),
                   c("First", "Second", "First"))
  expect_identical(output$patches$layout, nested$patches$layout)
  named <- fmt_legend(list(left = p, right = p), title = c("Left", "Right"))
  expect_identical(names(named), c("left", "right"))
  expect_true("Left" %in% legend_test_labels(ggplot2::ggplotGrob(named$left)))
})

test_that("legend formatting retains continuous and binned guide types", {
  controls <- list(list(scale = 0.8), list(ncol = 2),
                   list(legend_theme = ggplot2::theme(legend.title = ggplot2::element_blank())))
  for (p in list(legend_test_plot(TRUE), legend_test_plot(TRUE) +
                 ggplot2::scale_colour_steps())) {
    before <- ggplot2::ggplot_build(p)$plot$guides$guides[[1]]
    for (args in controls) {
      changed <- do.call(fmt_legend, c(list(plot = p), args))
      after <- ggplot2::ggplot_build(changed)$plot$guides$guides[[1]]
      expect_identical(class(after), class(before))
      expect_no_error(ggplot2::ggplotGrob(changed))
    }
  }
})

test_that("legend dimensions preserve discrete guides and disabled guides", {
  for (continuous in c(FALSE, TRUE)) {
    p <- legend_test_plot(continuous)
    before <- ggplot2::ggplot_build(p)$plot$guides$guides[[1]]
    changed <- fmt_legend(p, scale_width = 1.5, scale_height = 0.5)
    expect_warning(g <- ggplot2::ggplotGrob(changed), NA)
    expect_true(any(grepl("^guide-box", g$layout$name) &
                      vapply(g$grobs, inherits, logical(1), "gtable")))
    expect_identical(class(ggplot2::ggplot_build(changed)$plot$guides$guides[[1]]),
                     class(before))
    hidden_scale <- if (continuous) ggplot2::scale_colour_continuous(guide = "none") else
      ggplot2::scale_colour_discrete(guide = "none")
    for (hidden in list(p + ggplot2::guides(colour = "none"), p + hidden_scale)) {
      output <- fmt_legend(hidden, scale = 0.8, ncol = 2)
      expect_length(ggplot2::ggplot_build(output)$plot$guides$guides, 0L)
    }
  }
})

test_that("guide formatting defers data callbacks and retains later guide edits", {
  calls <- 0L
  p <- ggplot2::ggplot(mapping = ggplot2::aes(x, y, colour = value)) +
    ggplot2::geom_point(data = function(x) {
      calls <<- calls + 1L
      data.frame(x = 1:4, y = 4:1, value = 1:4)
    })
  set.seed(14)
  rng <- .Random.seed
  result <- fmt_legend(p, scale = 0.8, ncol = 2)
  expect_identical(calls, 0L)
  expect_identical(.Random.seed, rng)
  expect_s3_class(ggplot2::ggplot_build(result)$plot$guides$guides[[1]], "GuideColourbar")
  expect_identical(calls, 1L)
  hidden <- result + ggplot2::guides(colour = "none")
  expect_length(ggplot2::ggplot_build(hidden)$plot$guides$guides, 0L)
})

test_that("legend glyph scaling supports old and current guide callbacks", {
  output <- fmt_legend(legend_test_plot(), scale = 0.8)
  callback <- output$guides$.fmt_legend_process_keys[[1L]]
  for (method in list(function(self, params, layers, data = NULL) params,
                      function(self, params, layers, data = NULL, theme = NULL) params)) {
    native <- ggplot2::ggproto(NULL, ggplot2::GuideLegend, process_layers = method)
    self <- ggplot2::ggproto(NULL, native, .fmt_legend_source = native,
                            .fmt_legend_scale = 0.8)
    params <- list(decor = list(list(data = data.frame(size = 4))))
    expect_equal(callback(self, params, list())$decor[[1L]]$data$size, 3.2)
  }
})

legend_test_box_size <- function(p) {
  g <- ggplot2::ggplotGrob(p)
  index <- which(grepl("^guide-box", g$layout$name) &
                   vapply(g$grobs, inherits, logical(1), "gtable"))[1]
  box <- g$grobs[[index]]
  c(width = grid::convertWidth(sum(box$widths), "mm", valueOnly = TRUE),
    height = grid::convertHeight(sum(box$heights), "mm", valueOnly = TRUE))
}

test_that("later native legend layout edits override earlier formatting", {
  p <- legend_test_plot()
  earlier <- ggplot2::guide_legend(ncol = 1, reverse = TRUE)
  input <- p + ggplot2::guides(colour = earlier)
  changed <- fmt_legend(input, ncol = 2)
  expect_equal(ggplot2::ggplot_build(changed)$plot$guides$params[[1L]]$ncol, 2)
  expect_equal(earlier$params$ncol, 1)
  for (replacement in list(ggplot2::guide_legend(ncol = 3),
                           ggplot2::guide_legend(nrow = 1), ggplot2::guide_legend())) {
    for (input in list(p, p + ggplot2::guides(colour = earlier),
                       p + ggplot2::scale_colour_discrete(guide = earlier))) {
      formatted <- fmt_legend(input, ncol = 2, nrow = 2) +
        ggplot2::guides(colour = replacement)
      params <- ggplot2::ggplot_build(formatted)$plot$guides$params[[1L]]
      expect_identical(params$ncol, replacement$params$ncol)
      expect_identical(params$nrow, replacement$params$nrow)
      expect_equal(legend_test_box_size(formatted),
                   legend_test_box_size(input + ggplot2::guides(colour = replacement)))
    }
  }
  changed <- fmt_legend(p, ncol = 2, scale = 0.5) +
    ggplot2::scale_colour_discrete(guide = ggplot2::guide_legend(ncol = 3))
  expect_equal(ggplot2::ggplot_build(changed)$plot$guides$params[[1L]]$ncol, 3)
})

test_that("legend formatting leaves explicit axis guides untouched", {
  axis <- ggplot2::guide_axis(angle = 45,
    theme = ggplot2::theme(axis.text.x = ggplot2::element_text(size = 10)))
  p <- legend_test_plot() + ggplot2::guides(x = axis, y = ggplot2::guide_axis())
  axes <- function(p) {
    g <- ggplot2::ggplotGrob(p)
    lapply(g$grobs[grepl("^axis-", g$layout$name)], legend_test_labels)
  }
  before <- axes(p)
  for (args in list(list(legend.position = "right"), list(legend.position = "none"),
                   list(legend.direction = "horizontal"), list(scale = 0.8),
                   list(scale_width = 1.2, scale_height = 0.7))) {
    expect_no_error(output <- do.call(fmt_legend, c(list(plot = p), args)))
    expect_identical(output$guides$guides$x, p$guides$guides$x)
    expect_identical(output$guides$guides$y, p$guides$guides$y)
    expect_warning(after <- axes(output), NA)
    expect_identical(after, before)
  }
})

test_that("legend scaling retains units and scale one preserves rendered size", {
  for (unit in list(grid::unit(4, "mm"), grid::unit(0.4, "cm"),
                    grid::unit(10, "pt"), grid::unit(0.8, "lines"),
                    grid::unit(3, "mm") + grid::unit(1, "pt"))) {
    p <- legend_test_plot() + ggplot2::theme(legend.key.size = unit,
      legend.box.spacing = grid::unit(8, "mm"),
      legend.spacing = grid::unit(7, "pt"))
    output <- fmt_legend(p, scale = 1)
    expect_equal(grid::convertWidth(output$theme$legend.key.size, "mm", valueOnly = TRUE),
                 grid::convertWidth(unit, "mm", valueOnly = TRUE))
    expect_equal(grid::convertWidth(output$theme$legend.box.spacing, "mm", valueOnly = TRUE), 8)
    expect_equal(legend_test_box_size(output), legend_test_box_size(p))
  }
})

test_that("independent legend dimensions multiply existing and global sizes", {
  p <- legend_test_plot() + ggplot2::theme(legend.key.width = grid::unit(4, "mm"),
    legend.key.height = grid::unit(8, "mm"))
  for (args in list(list(scale_width = 1, scale_height = 1),
                    list(scale_width = 2, scale_height = 0.5),
                    list(scale = 0.5, scale_width = 2, scale_height = 0.5))) {
    output <- do.call(fmt_legend, c(list(plot = p), args))
    factor <- if (is.null(args$scale)) 1 else args$scale
    expect_equal(grid::convertWidth(output$theme$legend.key.width, "mm", valueOnly = TRUE),
                 4 * factor * args$scale_width)
    expect_equal(grid::convertHeight(output$theme$legend.key.height, "mm", valueOnly = TRUE),
                 8 * factor * args$scale_height)
    expect_no_error(ggplot2::ggplotGrob(output))
  }
})

test_that("legend scaling uses each subplot and the newly applied theme", {
  p <- legend_test_plot()
  plots <- list(p + ggplot2::theme(legend.text = ggplot2::element_text(size = 10),
                                  legend.key.width = grid::unit(4, "mm")),
                p + ggplot2::theme(legend.text = ggplot2::element_text(size = 20),
                                  legend.key.width = grid::unit(8, "mm")))
  for (input in list(plots, plots[[1]] | plots[[2]])) {
    output <- fmt_legend(input, scale = 0.5)
    leaves <- .to_plot_list(output, recurse = TRUE)$plots
    expect_equal(vapply(leaves, function(x) x$theme$legend.text$size, numeric(1)), c(5, 10))
    expect_equal(vapply(leaves, function(x) grid::convertWidth(
      x$theme$legend.key.width, "mm", valueOnly = TRUE), numeric(1)), c(2, 4))
  }
  output <- fmt_legend(p, legend_theme = ggplot2::theme(
    legend.text = ggplot2::element_text(size = 20, colour = "red")), scale = 0.5)
  expect_equal(output$theme$legend.text$size, 10)
  expect_identical(output$theme$legend.text$colour, "red")
  collected <- fmt_legend(plots[[1]] | plots[[2]], collect = TRUE, scale = 0.5,
                          legend_theme = ggplot2::theme(legend.text = ggplot2::element_text(size = 20)))
  expect_equal(vapply(.to_plot_list(collected, recurse = TRUE)$plots,
                      function(x) x$theme$legend.text$size, numeric(1)), c(10, 10))
  expect_no_error(patchwork::patchworkGrob(collected))
})

test_that("legend scaling retains blank text and title elements", {
  p <- legend_test_plot() + ggplot2::theme(legend.title = ggplot2::element_blank())
  output <- fmt_legend(p, scale = 0.5)
  expect_s3_class(output$theme$legend.title, "element_blank")
  expect_false("group" %in% legend_test_labels(ggplot2::ggplotGrob(output)))
  blank <- fmt_legend(legend_test_plot(), scale = 0.5, legend_theme = ggplot2::theme(
    legend.title = ggplot2::element_blank(), legend.text = ggplot2::element_blank()))
  expect_s3_class(blank$theme$legend.text, "element_blank")
  expect_false(any(c("group", "a", "b", "c") %in% legend_test_labels(ggplot2::ggplotGrob(blank))))
})

test_that("reused scaled guides compose glyph factors without recursive callbacks", {
  p <- legend_test_plot()
  guide <- ggplot2::ggplot_build(fmt_legend(p, scale = 0.5, ncol = 2))$plot$guides$guides[[1]]
  for (input in list(p + ggplot2::guides(colour = guide),
                    p + ggplot2::scale_colour_discrete(guide = guide))) {
    output <- fmt_legend(input, scale = 0.5, ncol = 3)
    built <- ggplot2::ggplot_build(output)
    expect_equal(built$plot$guides$params[[1]]$decor[[1]]$data$size, rep(0.375, 3))
    expect_equal(built$plot$guides$params[[1]]$ncol, 3)
    expect_no_error(ggplot2::ggplotGrob(output))
    expect_identical(built$data, ggplot2::ggplot_build(input)$data)
    expect_equal(ggplot2::ggplot_build(input)$plot$guides$params[[1]]$decor[[1]]$data$size,
                 rep(0.75, 3))
  }
  expect_equal(guide$.fmt_legend_scale, 0.5)
  built_plot <- ggplot2::ggplot_build(fmt_legend(p, scale = 0.5, ncol = 2))$plot
  repeated <- fmt_legend(built_plot, scale = 0.5, ncol = 3)
  expect_equal(ggplot2::ggplot_build(repeated)$plot$guides$params[[1]]$decor[[1]]$data$size,
               rep(0.375, 3))
})

test_that("legend controls merge guide settings and scale displayed key sizes", {
  p <- legend_test_plot()
  guide <- ggplot2::guide_legend(order = 3, reverse = TRUE,
    override.aes = list(alpha = 0.3, shape = 17, size = 5))
  input <- p + ggplot2::guides(colour = guide)
  output <- fmt_legend(input, scale = 0.5, ncol = 2)
  built <- ggplot2::ggplot_build(output)
  params <- built$plot$guides$params[[1]]
  expect_identical(params$order, 3L)
  expect_true(params$reverse)
  expect_equal(params$ncol, 2)
  expect_equal(params$decor[[1]]$data$size, rep(2.5, 3))
  expect_equal(params$decor[[1]]$data$alpha, rep(0.3, 3))
  expect_equal(params$decor[[1]]$data$shape, rep(17, 3))
  expect_identical(guide$params$override.aes, list(alpha = 0.3, shape = 17, size = 5))
  repeated <- fmt_legend(output, scale = 0.5)
  expect_equal(ggplot2::ggplot_build(repeated)$plot$guides$params[[1]]$decor[[1]]$data$size,
               rep(1.25, 3))
  sized <- p + ggplot2::aes(size = value)
  before <- ggplot2::ggplot_build(sized)$plot$guides$params
  after <- ggplot2::ggplot_build(fmt_legend(sized, scale = 0.5, ncol = 2))$plot$guides$params
  for (i in seq_along(before)) {
    expect_equal(after[[i]]$decor[[1]]$data$size, before[[i]]$decor[[1]]$data$size * 0.5)
  }
  expect_identical(ggplot2::ggplot_build(input)$data, built$data)
})

test_that("legend formatting overrides and scales local guide themes safely", {
  p <- legend_test_plot()
  guide <- ggplot2::guide_legend(direction = "vertical", position = "right",
    theme = ggplot2::theme(legend.text = ggplot2::element_text(size = 25, colour = "red"),
                          legend.key.width = grid::unit(8, "mm"),
                          legend.key.height = grid::unit(4, "mm")))
  for (input in list(p + ggplot2::guides(colour = guide),
                    p + ggplot2::scale_colour_discrete(guide = guide))) {
    output <- fmt_legend(input, legend.position = "bottom", legend.direction = "horizontal",
                          legend.text = ggplot2::element_text(size = 8),
                          scale = 0.5, scale_width = 0.5)
    built <- ggplot2::ggplot_build(output)
    params <- built$plot$guides$guides[[1]]$params
    expect_equal(params$theme$legend.text$size, 4)
    expect_identical(params$theme$legend.text$colour, "red")
    expect_equal(grid::convertWidth(params$theme$legend.key.width, "mm", valueOnly = TRUE), 2)
    expect_equal(grid::convertHeight(params$theme$legend.key.height, "mm", valueOnly = TRUE), 2)
    expect_identical(params$direction, "horizontal")
    expect_identical(params$position, "bottom")
    expect_no_error(ggplot2::ggplotGrob(output))
  }
  expect_equal(guide$params$theme$legend.text$size, 25)
  hidden <- fmt_legend(p + ggplot2::guides(colour = guide), legend.position = "none")
  expect_false(any(c("group", "a", "b", "c") %in%
                     legend_test_labels(ggplot2::ggplotGrob(hidden))))
})

test_that("independent dimensions retain inherited local key sizes", {
  key_size <- function(p) {
    g <- ggplot2::ggplotGrob(p)
    boxes <- Filter(function(x) inherits(x, "gtable"),
                    g$grobs[grepl("^guide-box", g$layout$name)])
    guide <- boxes[[1]]$grobs[[which(boxes[[1]]$layout$name == "guides")[1]]]
    cell <- guide$layout[which(grepl("^key-|^bar$", guide$layout$name))[1], ]
    c(width = grid::convertWidth(sum(guide$widths[cell$l:cell$r]), "mm", TRUE),
      height = grid::convertHeight(sum(guide$heights[cell$t:cell$b]), "mm", TRUE))
  }
  for (continuous in c(FALSE, TRUE)) for (direction in c("horizontal", "vertical")) {
    maker <- if (continuous) ggplot2::guide_colourbar else ggplot2::guide_legend
    guide <- maker(direction = direction,
      theme = ggplot2::theme(legend.key.size = grid::unit(10, "mm")))
    p <- legend_test_plot(continuous)
    for (input in list(p + ggplot2::guides(colour = guide), p +
                      (if (continuous) ggplot2::scale_colour_continuous(guide = guide) else
                       ggplot2::scale_colour_discrete(guide = guide)))) {
      for (relative in c(FALSE, TRUE)) {
        base <- if (relative) input + ggplot2::theme(legend.key.width = ggplot2::rel(2),
          legend.key.height = ggplot2::rel(3)) else input
        before <- key_size(base)
        for (dimension in c("width", "height")) for (factor in c(1, 0.5)) {
          args <- list(plot = base, scale = factor)
          args[[paste0("scale_", dimension)]] <- 2
          output <- do.call(fmt_legend, args)
          expected <- before * factor
          expected[dimension] <- expected[dimension] * 2
          expect_equal(key_size(output), expected)
        }
      }
    }
    adaptive <- p + ggplot2::guides(colour = maker(position = "bottom",
      theme = ggplot2::theme(legend.key.size = grid::unit(10, "mm"))))
    scaled <- fmt_legend(adaptive, scale = 0.5, scale_width = 2)
    moved <- fmt_legend(scaled, legend.position = "right")
    expected <- fmt_legend(adaptive, legend.position = "right", scale = 0.5, scale_width = 2)
    expect_equal(key_size(moved), key_size(expected))
    expect_identical(ggplot2::ggplot_build(moved)$data, ggplot2::ggplot_build(adaptive)$data)
  }
})

test_that("continuous guide local dimensions and hidden titles retain their semantics", {
  guide <- ggplot2::guide_colourbar(theme = ggplot2::theme(
    legend.key.width = grid::unit(8, "mm"), legend.key.height = grid::unit(20, "mm"),
    legend.title = ggplot2::element_blank()))
  p <- legend_test_plot(TRUE) + ggplot2::guides(colour = guide)
  unchanged <- fmt_legend(p, scale = 1)
  expect_equal(legend_test_box_size(unchanged), legend_test_box_size(p))
  output <- fmt_legend(p, scale = 0.5, scale_height = 2)
  params <- ggplot2::ggplot_build(output)$plot$guides$guides[[1]]$params
  expect_equal(grid::convertWidth(params$theme$legend.key.width, "mm", valueOnly = TRUE), 4)
  expect_equal(grid::convertHeight(params$theme$legend.key.height, "mm", valueOnly = TRUE), 20)
  expect_s3_class(params$theme$legend.title, "element_blank")
  expect_no_error(ggplot2::ggplotGrob(output))
})

test_that("legend inputs fail clearly before changing any input objects", {
  p <- legend_test_plot() + ggplot2::scale_colour_discrete(name = "Original")
  bad <- list(legend.position = list(NA_character_, "bad", c("top", "bottom"),
                                   c(NA_real_, 0.2), c(-0.1, 0.2), c(0, Inf), 0.5),
              legend.direction = list(NA_character_, c("vertical", "horizontal"), "bad"),
              legend_theme = list(list(legend.text = "bad"), "bad"),
              collect = list(NA, c(TRUE, FALSE), 1), title = list(character(), NA_character_, 1),
              scale = list(0, -1, NA_real_, Inf, c(1, 2), "bad"),
              scale_width = list(0, -1, NA_real_, Inf, c(1, 2), "bad"),
              scale_height = list(0, -1, NA_real_, Inf, c(1, 2), "bad"),
              ncol = list(0, -1, NA_real_, Inf, 1.5, c(1, 2), "bad"),
              nrow = list(0, -1, NA_real_, Inf, 1.5, c(1, 2), "bad"))
  for (name in names(bad)) {
    for (value in bad[[name]]) {
      args <- list(plot = p, title = "Replacement")
      args[name] <- list(value)
      expect_error(do.call(fmt_legend, args), name)
      expect_identical(p$scales$scales[[1]]$name, "Original")
    }
  }
  expect_no_error(fmt_legend(p, title = ""))
})

test_that("inside legend coordinates use the current theme interface", {
  p <- legend_test_plot()
  for (position in list("br", "bl", "tr", "tl", c(0, 1), c(0.5, 0.5))) {
    expect_warning(output <- fmt_legend(p, legend.position = position), NA)
    expect_identical(output$theme$legend.position, "inside")
    expect_length(output$theme$legend.position.inside, 2L)
    expect_length(output$theme$legend.justification.inside, 2L)
    expect_no_error(ggplot2::ggplotGrob(output))
  }
})

test_that("legend collection preserves list returns and supports a guide area", {
  p <- legend_test_plot()
  expect_warning(output <- fmt_legend(list(left = p, right = p), collect = TRUE), "patchwork")
  expect_identical(names(output), c("left", "right"))
  expect_type(output, "list")
  expect_false(inherits(output, "patchwork"))
  input <- p | patchwork::guide_area()
  collected <- fmt_legend(input, collect = TRUE)
  expect_identical(collected$patches$layout$guides, "collect")
  expect_no_error(patchwork::patchworkGrob(collected))
  same <- fmt_legend(p | p, collect = TRUE)
  different <- fmt_legend(p | (p + ggplot2::labs(colour = "Other")), collect = TRUE)
  count <- function(x) {
    g <- patchwork::patchworkGrob(x)
    box <- g$grobs[[which(g$layout$name == "guide-box")]]
    sum(box$layout$name == "guides")
  }
  expect_identical(count(same), 1L)
  expect_identical(count(different), 2L)
})

test_that("legend styling updates existing nested collection themes and retains layouts", {
  p <- legend_test_plot()
  child <- (p | p) + patchwork::plot_layout(guides = "collect") +
    patchwork::plot_annotation(theme = ggplot2::theme(legend.position = "right"))
  input <- (child / p) + patchwork::plot_layout(guides = "keep") +
    patchwork::plot_annotation(title = "Keep title", tag_levels = "A")
  output <- fmt_legend(input, legend.position = "bottom")
  expect_identical(output$patches$layout, input$patches$layout)
  expect_identical(output$patches$annotation$title, "Keep title")
  expect_identical(output$patches$annotation$tag_levels, "A")
  expect_identical(output[[1]]$patches$annotation$theme$legend.position, "bottom")
  expect_no_error(patchwork::patchworkGrob(output))
  named <- fmt_legend(list(nested = child, single = p), legend.position = "bottom")
  expect_identical(names(named), c("nested", "single"))
  expect_identical(named$nested$patches$annotation$theme$legend.position, "bottom")
  hidden <- fmt_legend(child, legend.position = "none")
  expect_false(any(c("group", "a", "b", "c") %in%
                     legend_test_labels(patchwork::patchworkGrob(hidden))))
  freed <- patchwork::free(input, side = "l")
  result <- fmt_legend(freed, collect = TRUE, legend.position = "bottom")
  expect_identical(attr(result, "patchwork_free_settings"), attr(freed, "patchwork_free_settings"))
  expect_no_error(patchwork::patchworkGrob(result))
})

test_that("legend calls without formatting retain exact objects and validate containers", {
  p <- legend_test_plot()
  nested <- ((p | patchwork::guide_area()) / (p | patchwork::plot_spacer())) +
    patchwork::plot_layout(guides = "collect") +
    patchwork::plot_annotation(title = "Keep title", tag_levels = "A")
  for (input in list(p, nested, patchwork::free(nested, side = "l"),
                     list(left = p, nested = nested), list())) {
    expect_true(identical(fmt_legend(input), input))
    expect_true(identical(fmt_legend(input, legend.position = NULL, scale = NULL,
                                    collect = FALSE), input))
  }
  expect_error(fmt_legend(1), "Input")
  expect_error(fmt_legend(list(good = p, bad = "bad")), "ggplot")
})

test_that("neutral legend factors retain exact objects without accumulating clones", {
  p <- legend_test_plot()
  local <- p + ggplot2::guides(colour = ggplot2::guide_legend(position = "bottom",
    theme = ggplot2::theme(legend.text = ggplot2::element_text(size = 12))))
  for (input in list(p, local, list(left = p, right = local), p | local)) {
    for (args in list(list(scale = 1), list(scale_width = 1L), list(scale_height = 1),
                     list(scale = 1L, scale_width = 1, scale_height = 1), list(scale = c(one = 1)))) {
      expect_identical(do.call(fmt_legend, c(list(plot = input), args)), input)
    }
  }
  output <- local
  before <- length(serialize(output, NULL))
  for (i in seq_len(50L)) output <- fmt_legend(output, scale = 1, scale_width = 1, scale_height = 1)
  expect_identical(output, local)
  expect_identical(length(serialize(output, NULL)), before)
  expect_equal(legend_test_box_size(output), legend_test_box_size(local))
  styled <- fmt_legend(p, scale = 1, scale_width = 1, title = "Changed", ncol = 2)
  expect_equal(ggplot2::ggplot_build(styled)$plot$guides$params[[1L]]$ncol, 2)
  expect_equal(sum(legend_test_labels(ggplot2::ggplotGrob(styled)) == "Changed"), 1L)
  expect_error(fmt_legend(1, scale = 1), "Input")
  expect_error(fmt_legend(p, scale = 1, ncol = 0), "ncol")
  expect_error(fmt_legend(p, scale = TRUE), "scale")
})

test_that("local guide scaling follows its own position", {
  for (continuous in c(FALSE, TRUE)) {
    for (position in c("top", "bottom", "left", "right")) {
      guide <- if (continuous) ggplot2::guide_colourbar(position = position,
        theme = ggplot2::theme()) else ggplot2::guide_legend(position = position,
        theme = ggplot2::theme())
      input <- legend_test_plot(continuous) + ggplot2::guides(colour = guide)
      output <- fmt_legend(input, scale = 1)
      expect_equal(legend_test_box_size(output), legend_test_box_size(input))
      expect_identical(ggplot2::ggplot_build(output)$plot$guides$guides[[1]]$params$position,
                       position)
    }
  }
  guide <- ggplot2::guide_colourbar(position = "bottom", direction = "vertical",
                                   theme = ggplot2::theme())
  input <- legend_test_plot(TRUE) + ggplot2::guides(colour = guide)
  expect_equal(legend_test_box_size(fmt_legend(input, scale = 1)),
               legend_test_box_size(input))
})

test_that("scaled local guides adapt automatic dimensions after position changes", {
  for (continuous in c(FALSE, TRUE)) {
    guide <- if (continuous) ggplot2::guide_colourbar else ggplot2::guide_legend
    input <- legend_test_plot(continuous) + ggplot2::guides(
      colour = guide(position = "bottom", theme = ggplot2::theme()))
    for (factor in c(1, 0.5, 1.5)) {
      after <- fmt_legend(fmt_legend(input, scale = factor), legend.position = "right")
      expected <- fmt_legend(input, legend.position = "right", scale = factor)
      expect_equal(legend_test_box_size(after), legend_test_box_size(expected))
      expect_identical(ggplot2::ggplot_build(after)$data, ggplot2::ggplot_build(input)$data)
      restored <- fmt_legend(after, legend.position = "bottom")
      expect_equal(legend_test_box_size(restored),
                   legend_test_box_size(fmt_legend(input, scale = factor)))
    }
    fixed <- legend_test_plot(continuous) + ggplot2::guides(colour = guide(
      position = "bottom", theme = ggplot2::theme(legend.key.width = grid::unit(8, "mm"),
        legend.key.height = grid::unit(4, "mm"), legend.text = ggplot2::element_text(size = 12))))
    after <- fmt_legend(fmt_legend(fixed, scale = 0.5), legend.position = "right")
    expect_equal(legend_test_box_size(after),
                 legend_test_box_size(fmt_legend(fixed, scale = 0.5, legend.position = "right")))
  }
})

test_that("inside legends survive requested and existing collection", {
  p <- legend_test_plot()
  for (position in list("br", "inside", c(0.9, 0.1))) {
    expect_warning(output <- fmt_legend(p | p, collect = TRUE,
                                         legend.position = position), "inside.*keep")
    expect_identical(output$patches$layout$guides, "keep")
    expect_equal(sum(legend_test_labels(patchwork::patchworkGrob(output)) == "group"), 2)
  }
  expect_warning(output <- fmt_legend(p | p, collect = TRUE,
    legend_theme = ggplot2::theme(legend.position = "inside")), "inside.*keep")
  expect_equal(sum(legend_test_labels(patchwork::patchworkGrob(output)) == "group"), 2)
  inside <- p + ggplot2::theme(legend.position = "inside")
  expect_warning(mixed <- fmt_legend(inside | p, collect = TRUE), "inside.*keep")
  expect_equal(sum(legend_test_labels(patchwork::patchworkGrob(mixed)) == "group"), 2)
  local <- p + ggplot2::guides(colour = ggplot2::guide_legend(position = "inside"))
  expect_warning(output <- fmt_legend(local | p, collect = TRUE), "inside.*keep")
  expect_equal(sum(legend_test_labels(patchwork::patchworkGrob(output)) == "group"), 2)
  child <- (p | p) + patchwork::plot_layout(guides = "collect")
  nested <- (child / p) + patchwork::plot_layout(guides = "collect") +
    patchwork::plot_annotation(title = "Keep title", tag_levels = "A")
  expect_warning(output <- fmt_legend(nested, legend.position = "br"), "inside.*keep")
  expect_identical(output$patches$layout$guides, "keep")
  expect_identical(output[[1]]$patches$layout$guides, "keep")
  expect_identical(output$patches$annotation$title, "Keep title")
  expect_identical(output$patches$annotation$tag_levels, "A")
  expect_equal(sum(legend_test_labels(patchwork::patchworkGrob(output)) == "group"), 3)
  expect_identical(nested$patches$layout$guides, "collect")
})

test_that("fixed aesthetic legends retain inside positions during collection", {
  p <- legend_test_plot()
  for (show in list(TRUE, c(colour = TRUE))) {
    fixed <- ggplot2::ggplot(p$data, ggplot2::aes(x, y)) +
      ggplot2::geom_point(colour = "red", show.legend = show) +
      ggplot2::scale_colour_manual(values = c(A = "red", B = "blue"), limits = c("A", "B")) +
      ggplot2::theme(legend.position = "inside", legend.position.inside = c(0.8, 0.8))
    for (input in list(fixed | fixed,
                      (fixed | fixed) + patchwork::plot_layout(guides = "collect"))) {
      expect_warning(output <- fmt_legend(input, collect = TRUE), "collection is skipped")
      expect_identical(output$patches$layout$guides, "keep")
      g <- patchwork::patchworkGrob(output)
      inside <- grepl("^guide-box-inside", g$layout$name) &
        vapply(g$grobs, inherits, logical(1), "gtable")
      expect_equal(sum(inside), 2)
      expect_equal(sum(legend_test_labels(g) == "A"), 2)
      expect_identical(ggplot2::ggplot_build(output[[1]])$data,
                       ggplot2::ggplot_build(fixed)$data)
    }
    hidden <- fixed + ggplot2::guides(colour = "none")
    expect_warning(output <- fmt_legend(hidden | hidden, collect = TRUE), NA)
    expect_identical(output$patches$layout$guides, "collect")
  }
  untrained <- ggplot2::ggplot(p$data, ggplot2::aes(x, y)) +
    ggplot2::geom_point(colour = "red", show.legend = TRUE) +
    ggplot2::scale_colour_discrete() + ggplot2::theme(legend.position = "inside")
  expect_warning(output <- fmt_legend(untrained | untrained, collect = TRUE), NA)
  expect_identical(output$patches$layout$guides, "collect")
  calls <- 0L
  deferred <- ggplot2::ggplot(p$data, ggplot2::aes(x, y)) +
    ggplot2::geom_point(colour = "red", show.legend = TRUE,
      data = function(data) { calls <<- calls + 1L; data }) +
    ggplot2::scale_colour_manual(values = c(A = "red", B = "blue"),
      limits = function(x) { calls <<- calls + 1L; c("A", "B") }) +
    ggplot2::theme(legend.position = "inside")
  expect_warning(fmt_legend(deferred | deferred, collect = TRUE), "collection is skipped")
  expect_identical(calls, 0L)
})

test_that("AsIs mappings without trained scales do not block collection", {
  p <- legend_test_plot()
  no_guide <- list(
    ggplot2::ggplot(p$data, ggplot2::aes(x, y, colour = I("red"))) + ggplot2::geom_point(),
    ggplot2::ggplot(p$data, ggplot2::aes(x, y, colour = base::I("red"))) + ggplot2::geom_point(),
    ggplot2::ggplot(p$data, ggplot2::aes(x, y, colour = group)) +
      ggplot2::geom_point(ggplot2::aes(colour = I("red"))))
  for (input in no_guide) {
    input <- input + ggplot2::theme(legend.position = "inside")
    expect_false("group" %in% legend_test_labels(ggplot2::ggplotGrob(input)))
    expect_warning(output <- fmt_legend(input | p | p, collect = TRUE), NA)
    expect_identical(output$patches$layout$guides, "collect")
    g <- patchwork::patchworkGrob(output)
    expect_equal(sum(legend_test_labels(g) == "group"), 1)
    expect_identical(ggplot2::ggplot_build(output[[1]])$data, ggplot2::ggplot_build(input)$data)
  }
  visible <- no_guide[[1]] + ggplot2::scale_colour_manual(
    values = c(A = "red", B = "blue"), limits = c("A", "B")) +
    ggplot2::theme(legend.position = "inside")
  expect_warning(output <- fmt_legend(visible | p, collect = TRUE), "collection is skipped")
  expect_identical(output$patches$layout$guides, "keep")
  overridden <- no_guide[[1]] + ggplot2::geom_point(ggplot2::aes(colour = group)) +
    ggplot2::theme(legend.position = "inside")
  expect_warning(output <- fmt_legend(overridden | p, collect = TRUE), "collection is skipped")
  expect_identical(output$patches$layout$guides, "keep")
  custom <- local({
    I <- function(x) x
    ggplot2::ggplot(p$data, ggplot2::aes(x, y, colour = I(group))) +
      ggplot2::geom_point() + ggplot2::theme(legend.position = "inside")
  })
  expect_warning(output <- fmt_legend(custom | p, collect = TRUE), "collection is skipped")
  expect_identical(output$patches$layout$guides, "keep")
})

test_that("legend collection only checks visible guides in its own scope", {
  p <- legend_test_plot()
  inside <- p + ggplot2::theme(legend.position = "inside")
  kept <- (inside | inside) + patchwork::plot_layout(guides = "keep")
  scoped <- (kept / (p | p)) + patchwork::plot_layout(guides = "collect")
  outside <- inside + ggplot2::guides(colour = ggplot2::guide_legend(position = "right"))
  scale_outside <- inside + ggplot2::scale_colour_discrete(
    guide = ggplot2::guide_legend(position = "right"))
  hidden <- list(inside + ggplot2::guides(colour = "none"),
                 inside + ggplot2::guides(colour = ggplot2::guide_none()),
                 inside + ggplot2::scale_colour_discrete(guide = "none"))
  no_keys <- ggplot2::ggplot(p$data, p$mapping) + ggplot2::geom_point(show.legend = FALSE) +
    ggplot2::theme(legend.position = "inside")
  inputs <- c(list(scoped, outside | outside, scale_outside | scale_outside,
                   no_keys | p | p,
                   (p + ggplot2::guides(fill = ggplot2::guide_legend(position = "inside"))) | p),
              lapply(hidden, function(x) x | p | p))
  for (input in inputs) {
    native <- input + patchwork::plot_layout(guides = "collect")
    expect_warning(output <- fmt_legend(input, collect = TRUE), NA)
    expect_identical(output$patches$layout$guides, "collect")
    expect_equal(sum(legend_test_labels(patchwork::patchworkGrob(output)) == "group"),
                 sum(legend_test_labels(patchwork::patchworkGrob(native)) == "group"))
  }
  expect_identical(fmt_legend(scoped, collect = TRUE)[[1L]]$patches$layout$guides, "keep")
})

test_that("collected legend spacing scales at each collection level", {
  p <- legend_test_plot()
  input <- (p | (p + ggplot2::labs(colour = "Other"))) +
    patchwork::plot_layout(guides = "collect") + patchwork::plot_annotation(
      theme = ggplot2::theme(legend.box = "horizontal", legend.spacing.x = grid::unit(20, "mm"),
                            legend.box.spacing = grid::unit(8, "mm")))
  widths <- function(p) {
    g <- patchwork::patchworkGrob(p)
    box <- g$grobs[[which(g$layout$name == "guide-box")]]
    grid::convertWidth(box$widths, "mm", valueOnly = TRUE)
  }
  output <- fmt_legend(input, scale = 0.5)
  expect_equal(widths(input)[4L], 20)
  expect_equal(widths(output)[4L], 10)
  expect_equal(grid::convertWidth(output$patches$annotation$theme$legend.box.spacing,
                                  "mm", valueOnly = TRUE), 4)
  expect_equal(widths(fmt_legend(output, scale = 0.5))[4L], 5)
  expect_equal(widths(fmt_legend(input, scale = 1)), widths(input))
  nested <- (input / (p | p)) + patchwork::plot_layout(guides = "collect") +
    patchwork::plot_annotation(theme = ggplot2::theme(legend.spacing.y = grid::unit(30, "mm")))
  output <- fmt_legend(nested, scale = 0.5)
  expect_equal(grid::convertHeight(output$patches$annotation$theme$legend.spacing.y,
                                   "mm", valueOnly = TRUE), 15)
  expect_equal(grid::convertWidth(output[[1L]]$patches$annotation$theme$legend.spacing.x,
                                  "mm", valueOnly = TRUE), 10)
})

test_that("legend scaling includes explicit box and text margins", {
  p <- legend_test_plot()
  styling <- ggplot2::theme(legend.margin = ggplot2::margin(10, 10, 10, 10, unit = "mm"),
    legend.box.margin = ggplot2::margin(5, 5, 5, 5, unit = "mm"),
    legend.text = ggplot2::element_text(margin = ggplot2::margin(1, 2, 3, 4, unit = "mm")),
    legend.title = ggplot2::element_text(margin = ggplot2::margin(4, 3, 2, 1, unit = "mm")))
  input <- p + styling
  output <- fmt_legend(input, scale = 0.5)
  for (nm in c("legend.margin", "legend.box.margin")) {
    expect_equal(grid::convertUnit(output$theme[[nm]], "mm", valueOnly = TRUE),
                 grid::convertUnit(styling[[nm]], "mm", valueOnly = TRUE) * 0.5)
  }
  for (nm in c("legend.text", "legend.title")) {
    expect_equal(grid::convertUnit(output$theme[[nm]]$margin, "mm", valueOnly = TRUE),
                 grid::convertUnit(styling[[nm]]$margin, "mm", valueOnly = TRUE) * 0.5)
  }
  local <- p + ggplot2::guides(colour = ggplot2::guide_legend(theme = styling))
  params <- ggplot2::ggplot_build(fmt_legend(local, scale = 0.5))$plot$guides$guides[[1L]]$params
  expect_equal(grid::convertUnit(params$theme$legend.margin, "mm", valueOnly = TRUE), rep(5, 4))
  expect_equal(grid::convertUnit(params$theme$legend.text$margin, "mm", valueOnly = TRUE),
               c(0.5, 1, 1.5, 2))
  expect_no_error(ggplot2::ggplotGrob(fmt_legend(local, scale = 0.5)))
  expected <- fmt_legend(p, scale = 0.5) + ggplot2::theme(
    legend.margin = styling$legend.margin * 0.5, legend.box.margin = styling$legend.box.margin * 0.5,
    legend.text = ggplot2::element_text(margin = styling$legend.text$margin * 0.5),
    legend.title = ggplot2::element_text(margin = styling$legend.title$margin * 0.5))
  expect_equal(legend_test_box_size(output), legend_test_box_size(expected))
  expect_equal(legend_test_box_size(fmt_legend(input, scale = 1)), legend_test_box_size(input))
  expect_equal(grid::convertUnit(fmt_legend(input, scale_width = 2)$theme$legend.margin,
                                 "mm", valueOnly = TRUE), rep(10, 4))
  collected <- (p | p) + patchwork::plot_layout(guides = "collect") +
    patchwork::plot_annotation(theme = styling)
  changed <- fmt_legend(collected, scale = 0.5)
  expect_equal(grid::convertUnit(changed$patches$annotation$theme$legend.box.margin,
                                 "mm", valueOnly = TRUE), rep(2.5, 4))
  expect_no_error(patchwork::patchworkGrob(changed))
  expect_equal(grid::convertUnit(styling$legend.margin, "mm", valueOnly = TRUE), rep(10, 4))
})

test_that("legend scaling includes inherited text margins without changing other text", {
  for (local in c(FALSE, TRUE)) for (direction in c("horizontal", "vertical")) {
    styling <- ggplot2::theme(text = ggplot2::element_text(size = 20,
      margin = ggplot2::margin(5, 5, 5, 5, unit = "mm")))
    p <- legend_test_plot()
    input <- if (local) p + ggplot2::guides(colour = ggplot2::guide_legend(
      direction = direction, theme = styling)) else p + styling +
        ggplot2::guides(colour = ggplot2::guide_legend(direction = direction))
    effective <- function(p) {
      th <- ggplot2::theme_get() + p$theme
      if (local) th <- th + p$guides$guides$colour$params$theme
      th
    }
    output <- fmt_legend(input, scale = 0.5)
    repeated <- fmt_legend(output, scale = 0.5)
    for (nm in c("legend.text", "legend.title")) {
      before <- ggplot2::calc_element(nm, effective(input))
      after <- ggplot2::calc_element(nm, effective(output))
      again <- ggplot2::calc_element(nm, effective(repeated))
      expect_equal(grid::convertUnit(after$margin, "mm", valueOnly = TRUE), rep(2.5, 4))
      expect_equal(grid::convertUnit(again$margin, "mm", valueOnly = TRUE), rep(1.25, 4))
      expect_equal(after$size, before$size * 0.5)
      expect_equal(grid::convertUnit(before$margin, "mm", valueOnly = TRUE), rep(5, 4))
    }
    margin_theme <- ggplot2::theme(
      legend.text = ggplot2::element_text(margin = ggplot2::margin(2.5, 2.5, 2.5, 2.5, unit = "mm")),
      legend.title = ggplot2::element_text(margin = ggplot2::margin(2.5, 2.5, 2.5, 2.5, unit = "mm")))
    if (local) {
      guide <- output$guides$guides$colour
      params <- guide$params
      params$theme <- params$theme + margin_theme
      expected <- output + ggplot2::guides(colour = ggplot2::ggproto(NULL, guide,
        params = params, envir = baseenv()))
    } else expected <- output + margin_theme
    expect_equal(legend_test_box_size(output), legend_test_box_size(expected))
    expect_identical(ggplot2::calc_element("axis.text.x", ggplot2::theme_get() + output$theme),
                     ggplot2::calc_element("axis.text.x", ggplot2::theme_get() + input$theme))
    expect_identical(ggplot2::ggplot_build(output)$data, ggplot2::ggplot_build(input)$data)
  }
})

test_that("unchanged legend layouts reuse containers and changed defaults stay bounded", {
  p <- legend_test_plot()
  for (input in list(p, p + ggplot2::guides(colour = ggplot2::guide_legend(reverse = TRUE)))) {
    output <- fmt_legend(input, ncol = 2)
    first <- output
    bytes <- length(serialize(output, NULL))
    for (i in seq_len(100L)) output <- fmt_legend(output, ncol = 2)
    expect_true(identical(output$guides, first$guides))
    expect_equal(length(serialize(output, NULL)), bytes)
    restored <- unserialize(serialize(output, NULL))
    expect_equal(legend_test_box_size(restored), legend_test_box_size(first))
    expect_identical(ggplot2::ggplot_build(restored)$data, ggplot2::ggplot_build(input)$data)
  }
  output <- fmt_legend(p, ncol = 2)
  parent <- output$guides$.fmt_legend_parent
  bytes <- length(serialize(output, NULL))
  for (i in seq_len(20L)) {
    output <- fmt_legend(output, ncol = if (i %% 2L) 3 else 2)
    expect_identical(output$guides$.fmt_legend_parent, parent)
  }
  expect_equal(length(serialize(output, NULL)), bytes)
  edited <- output + ggplot2::guides(colour = ggplot2::guide_legend(
    ncol = 3, reverse = TRUE, override.aes = list(size = 4)))
  scaled <- fmt_legend(edited, scale = 0.5)
  params <- ggplot2::ggplot_build(scaled)$plot$guides$params[[1]]
  expect_equal(params$ncol, 3)
  expect_true(params$reverse)
  expect_equal(params$decor[[1]]$data$size, rep(2, 3))
  expect_no_error(ggplot2::ggplotGrob(scaled))
})

test_that("guide clones do not retain formatter plots or grow with repeated calls", {
  p <- legend_test_plot()
  for (args in list(list(scale = 1), list(ncol = 2), list(title = "New group"),
                    list(legend.position = "bottom"))) {
    input <- do.call(fmt_legend, c(list(plot = p), args))
    first_size <- length(serialize(input, NULL))
    for (i in seq_len(5L)) input <- do.call(fmt_legend, c(list(plot = input), args))
    expect_lt(length(serialize(input, NULL)), first_size * 1.25)
    restored <- unserialize(serialize(input, NULL))
    expect_no_error(ggplot2::ggplotGrob(restored))
    expect_equal(legend_test_box_size(restored), legend_test_box_size(input))
    expect_identical(ggplot2::ggplot_build(restored)$data, ggplot2::ggplot_build(p)$data)
  }
  output <- fmt_legend(p, scale = 0.8)
  retained <- get("env", envir = environment(get("super", envir = output$guides,
                                                inherits = FALSE)), inherits = FALSE)
  expect_false(any(c("plots", "output", "info") %in% ls(retained)))
  expect_false(identical(get("plot", envir = retained, inherits = FALSE), p))
})

test_that("position hiding is reversible without enabling disabled guides", {
  for (continuous in c(FALSE, TRUE)) {
    guide <- if (continuous) ggplot2::guide_colourbar(position = "right", reverse = TRUE,
      order = 2, title = "Original", theme = ggplot2::theme()) else
      ggplot2::guide_legend(position = "right", reverse = TRUE, order = 2,
        title = "Original", override.aes = list(shape = 17), theme = ggplot2::theme())
    sc <- if (continuous) ggplot2::scale_colour_continuous(guide = guide) else
      ggplot2::scale_colour_discrete(guide = guide)
    for (input in list(legend_test_plot(continuous) + ggplot2::guides(colour = guide),
                      legend_test_plot(continuous) + sc)) {
      hidden <- fmt_legend(input, legend.position = "none")
      expect_false("Original" %in% legend_test_labels(ggplot2::ggplotGrob(hidden)))
      hidden <- fmt_legend(hidden, title = "Restored")
      expect_false("Restored" %in% legend_test_labels(ggplot2::ggplotGrob(hidden)))
      restored <- fmt_legend(hidden, legend.position = "right")
      expect_true("Restored" %in% legend_test_labels(ggplot2::ggplotGrob(restored)))
      params <- ggplot2::ggplot_build(restored)$plot$guides$guides[[1]]$params
      expect_true(params$reverse)
      expect_equal(params$order, 2)
      expect_identical(guide$params$title, "Original")
      expect_identical(guide$params$position, "right")
    }
    for (disabled in list(legend_test_plot(continuous) + ggplot2::guides(colour = "none"),
                           legend_test_plot(continuous) + ggplot2::guides(
                             colour = ggplot2::guide_none()))) {
      restored <- fmt_legend(fmt_legend(disabled, legend.position = "none"),
                             legend.position = "right")
      expect_length(ggplot2::ggplot_build(restored)$plot$guides$guides, 0L)
    }
  }
})

test_that("global and local key spacing scale equally in the rendered legend", {
  p <- legend_test_plot()
  spacing <- ggplot2::theme(legend.key.spacing.x = grid::unit(10, "mm"),
                             legend.key.spacing.y = grid::unit(10, "mm"))
  for (position in c("right", "bottom")) {
    global <- p + ggplot2::theme(legend.position = position) + spacing
    local <- p + ggplot2::guides(colour = ggplot2::guide_legend(position = position,
                                                              theme = spacing))
    expect_equal(legend_test_box_size(fmt_legend(global, scale = 1)),
                 legend_test_box_size(global))
    for (input in list(global, local)) {
      output <- fmt_legend(input, scale = 0.5)
      g <- ggplot2::ggplotGrob(output)
      box <- g$grobs[[which(grepl("^guide-box", g$layout$name) &
                              vapply(g$grobs, inherits, logical(1), "gtable"))[1L]]]
      guide <- box$grobs[[which(box$layout$name == "guides")[1L]]]
      gaps <- if (position == "right") grid::convertHeight(guide$heights, "mm", TRUE) else
        grid::convertWidth(guide$widths, "mm", TRUE)
      expect_true(any(abs(gaps - 5) < 1e-8))
      expect_false(any(abs(gaps - 10) < 1e-8))
    }
    expect_equal(legend_test_box_size(fmt_legend(global, scale = 0.5)),
                 legend_test_box_size(fmt_legend(local, scale = 0.5)))
  }
})

test_that("multiple ggnewscale legends receive titles and styling", {
  skip_if_not_installed("ggnewscale")
  p <- legend_test_plot()
  colour <- p + ggplot2::scale_colour_discrete(name = "First",
    guide = ggplot2::guide_legend(title = "First guide", reverse = TRUE, order = 2)) +
    ggnewscale::new_scale_colour() + ggplot2::geom_point(ggplot2::aes(colour = value),
                                                       shape = 17) +
    ggplot2::scale_colour_gradient(name = "Second")
  fill <- ggplot2::ggplot(p$data, ggplot2::aes(x, y, fill = group)) +
    ggplot2::geom_point(shape = 21) + ggplot2::scale_fill_discrete(name = "First",
      guide = ggplot2::guide_legend(title = "First guide", reverse = TRUE, order = 2)) +
    ggnewscale::new_scale_fill() + ggplot2::geom_point(ggplot2::aes(fill = value),
                                                     shape = 22) +
    ggplot2::scale_fill_gradient(name = "Second")
  for (input in list(colour, fill)) {
    output <- fmt_legend(input, title = "Unified", scale = 0.8, ncol = 2)
    labels <- legend_test_labels(ggplot2::ggplotGrob(output))
    expect_equal(sum(labels == "Unified"), 2)
    expect_false(any(c("First guide", "Second") %in% labels))
    expect_identical(vapply(output$scales$scales, function(sc) sc$name, character(1)),
                     c("Unified", "Unified"))
    expect_identical(input$scales$scales[[1]]$name, "First")
    expect_true("First guide" %in% legend_test_labels(ggplot2::ggplotGrob(input)))
    expect_identical(ggplot2::ggplot_build(output)$data, ggplot2::ggplot_build(input)$data)
    explicit <- output$scales$scales[[1]]$guide$params
    expect_true(explicit$reverse)
    expect_equal(explicit$order, 2)
    expect_identical(explicit$title, "Unified")
    expect_warning(hidden <- fmt_legend(input, legend.position = "none"), NA)
    expect_false(any(c("First guide", "Second") %in%
                       legend_test_labels(ggplot2::ggplotGrob(hidden))))
  }
  third <- colour + ggnewscale::new_scale_colour() +
    ggplot2::geom_point(ggplot2::aes(colour = group), shape = 15) +
    ggplot2::scale_colour_discrete(name = "Third")
  output <- fmt_legend(third, title = "Unified")
  expect_equal(sum(legend_test_labels(ggplot2::ggplotGrob(output)) == "Unified"), 3)
  explicit <- p + ggplot2::guides(colour = ggplot2::guide_legend(title = "Explicit")) +
    ggnewscale::new_scale_colour() + ggplot2::geom_point(ggplot2::aes(colour = value))
  output <- fmt_legend(explicit, title = "Unified")
  expect_equal(sum(legend_test_labels(ggplot2::ggplotGrob(output)) == "Unified"), 2)
  expect_identical(explicit$guides$guides$colour_ggnewscale_1$params$title, "Explicit")
  expect_identical(output$guides$guides$colour_ggnewscale_1$params$title, "Unified")
})

test_that("containers without editable plots still validate legend controls", {
  inputs <- list(list(), patchwork::plot_spacer(), patchwork::guide_area(),
                 patchwork::wrap_elements(legend_test_plot()),
                 patchwork::plot_spacer() | patchwork::guide_area())
  invalid <- list(legend.position = "bad", legend.direction = "bad",
                  legend_theme = list(), collect = NA, title = NA_character_,
                  scale = -1, scale_width = 0, scale_height = Inf, ncol = 1.5, nrow = 0)
  for (input in inputs) {
    for (name in names(invalid)) {
      expect_error(do.call(fmt_legend, c(list(plot = input), invalid[name])), name)
    }
    expect_identical(fmt_legend(input), input)
    expect_identical(fmt_legend(input, legend.position = "inside", scale = 1,
                                title = "", ncol = 1), input)
  }
  expect_warning(output <- fmt_legend(list(), collect = TRUE), "patchwork")
  expect_identical(output, list())
})

test_that("fmt_legend() title = '' removes the title without leaving space", {
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  p <- legend_test_plot()
  expect_equal(legend_test_box_size(fmt_legend(p, title = "")),
               legend_test_box_size(p + ggplot2::labs(colour = NULL)))
  expect_equal(legend_test_box_size(fmt_legend(legend_test_plot(TRUE), title = "")),
               legend_test_box_size(legend_test_plot(TRUE) + ggplot2::labs(colour = NULL)))
})

test_that("fmt_legend() centres an inside legend on a 0.5 coordinate", {
  p <- legend_test_plot()
  expect_identical(fmt_legend(p, legend.position = c(0.5, 0.95))$theme$legend.justification.inside,
                   c(0.5, 1))
  expect_identical(fmt_legend(p, legend.position = c(0.2, 0.5))$theme$legend.justification.inside,
                   c(0, 0.5))
  expect_identical(fmt_legend(p, legend.position = "br")$theme$legend.justification.inside,
                   c(1, 0))
})

test_that("fmt_legend() keeps a justification passed through ...", {
  p <- legend_test_plot()
  out <- fmt_legend(p, legend.position = "top", legend.justification = "left")
  expect_identical(out$theme$legend.justification, "left")
  out <- fmt_legend(p, legend.position = c(0.9, 0.1), legend.justification = c(0.5, 0.5))
  expect_identical(out$theme$legend.justification.inside, c(0.5, 0.5))
  out <- fmt_legend(p, legend.position = "br", legend.justification.inside = c(1, 1))
  expect_identical(out$theme$legend.justification.inside, c(1, 1))
})

test_that("legend controls reject encoded scalars before inspecting plots", {
  for (arg in c("scale", "scale_width", "scale_height", "ncol", "nrow")) {
    for (bad in list(matrix(1), structure(2, class = "integer64"))) {
      args <- list(plot = quote(stop("plot evaluated")))
      args[arg] <- list(bad)
      expect_error(do.call(fmt_legend, args), arg)
    }
  }
  expect_error(fmt_legend(stop("plot evaluated"), collect = NA), "collect")
  expect_error(fmt_legend(stop("plot evaluated"), legend.position = "invalid"), "legend.position")
})

test_that("legend controls reject shaped switches and positions before plots", {
  for (arg in c("collect", "legend.position", "legend.direction")) {
    args <- list(plot = quote(stop("plot evaluated")))
    args[[arg]] <- matrix(switch(arg, collect = TRUE, legend.position = "right", legend.direction = "horizontal"))
    expect_error(do.call("fmt_legend", args), arg)
  }
  expect_error(fmt_legend(stop("plot evaluated"), title = matrix("Title")), "title")
})

test_that("legend formatting reads the base theme once across panels", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg, colour = factor(cyl))) + ggplot2::geom_point()
  reference <- fmt_legend(list(p, p), legend.position = "bottom", scale = 1.2)
  getter <- ggplot2::theme_get
  calls <- 0L
  local_mocked_bindings(theme_get = function() {
    calls <<- calls + 1L
    getter()
  }, .package = "ggplot2")
  result <- fmt_legend(list(p, p), legend.position = "bottom", scale = 1.2)
  expect_identical(calls, 1L)
  expect_equal(lapply(result, function(q) q$theme), lapply(reference, function(q) q$theme))
})

test_that("repeated legend titling keeps matching scales and guides", {
  d <- data.frame(x = 1:4, y = 4:1, group = rep(c("one", "two"), 2L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = group)) + ggplot2::geom_point() +
    ggplot2::scale_colour_discrete(name = "Original", guide = ggplot2::guide_legend(title = "Original"))
  for (title in list("Label", NULL)) {
    a <- .set_legend_title(p, title)
    b <- .set_legend_title(a, title)
    expect_identical(a$scales$get_scales("colour")$guide, b$scales$get_scales("colour")$guide)
    expect_identical(a$scales$get_scales("colour")$guide$params$title, title)
    expect_s3_class(ggplot2::ggplotGrob(b), "gtable")
  }
  expect_identical(p$scales$get_scales("colour")$guide$params$title, "Original")
})

test_that("hidden inside legends do not prevent collection", {
  d <- data.frame(x = 1:4, y = 4:1, group = rep(c("one", "two"), 2L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = group)) + ggplot2::geom_point() +
    ggplot2::guides(colour = ggplot2::guide_legend(position = "inside"))
  leaf <- p + ggplot2::theme(legend.position = "none")
  hidden <- patchwork::plot_annotation(theme = ggplot2::theme(legend.position = "none"))
  for (pw in list(patchwork::wrap_plots(leaf, leaf), patchwork::wrap_plots(p, p) + hidden)) {
    expect_no_warning(q <- fmt_legend(pw, collect = TRUE))
    expect_identical(q$patches$layout$guides, "collect")
    g <- patchwork::patchworkGrob(q)
    expect_s3_class(g, "gtable")
    expect_false("guide-box" %in% g$layout$name)
  }
  explicit <- patchwork::wrap_plots(p, p) + patchwork::plot_annotation(
    theme = ggplot2::theme(legend.position = "none", legend.box.just = "center"))
  q <- fmt_legend(explicit, collect = TRUE)
  expect_identical(q$patches$annotation$theme$legend.box.just, "center")
})

test_that("overridden mappings do not block patchwork legend collection", {
  d <- data.frame(x = 1:4, y = 4:1, group = rep(c("one", "two"), 2L))
  base <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = group))
  outside <- base + ggplot2::geom_point()
  for (layer in list(ggplot2::geom_point(colour = "black"),
                    ggplot2::geom_point(ggplot2::aes(colour = NULL)))) {
    inside <- base + layer + ggplot2::theme(legend.position = "inside")
    pw <- patchwork::wrap_plots(inside, outside, outside)
    expect_no_warning(q <- fmt_legend(pw, collect = TRUE))
    expect_identical(q$patches$layout$guides, "collect")
    expect_s3_class(patchwork::patchworkGrob(q), "gtable")
  }
})

test_that("parent legend key spacing scales with directional overrides", {
  p <- legend_test_plot()
  gap <- ggplot2::theme(legend.key.spacing = grid::unit(20, "mm"),
                         legend.key.spacing.x = grid::unit(8, "mm"),
                         legend.key.spacing.y = NULL)
  global <- p + gap
  local <- p + ggplot2::guides(colour = ggplot2::guide_legend(theme = gap))
  out_global <- fmt_legend(global, scale = .5)
  out_local <- fmt_legend(local, scale = .5)
  for (scaled in list(out_global$theme, out_local$guides$guides$colour$params$theme)) {
    expect_equal(grid::convertWidth(scaled$legend.key.spacing, "mm", TRUE), 10)
    expect_equal(grid::convertWidth(scaled$legend.key.spacing.x, "mm", TRUE), 4)
  }
  expect_equal(grid::convertWidth(global$theme$legend.key.spacing, "mm", TRUE), 20)
  expect_equal(grid::convertWidth(local$guides$guides$colour$params$theme$legend.key.spacing,
                                  "mm", TRUE), 20)
  expect_s3_class(ggplot2::ggplotGrob(out_global), "gtable")
  expect_s3_class(ggplot2::ggplotGrob(out_local), "gtable")
})

test_that("unused geometry aesthetics do not prevent guide collection", {
  d <- data.frame(x = 1:3, y = 1:3, g = factor(letters[1:3]))
  outside <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = g)) + ggplot2::geom_point()
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, shape = g, group = 1)) +
    ggplot2::geom_line() + ggplot2::theme(legend.position = "inside")
  canvas <- p | outside | outside
  expect_no_warning(formatted <- fmt_legend(canvas, collect = TRUE))
  expect_identical(formatted$patches$layout$guides, "collect")
  forced <- (p + ggplot2::geom_line(show.legend = TRUE)) | outside
  expect_warning(keep <- fmt_legend(forced, collect = TRUE), "Guide collection is skipped")
  expect_identical(keep$patches$layout$guides, "keep")
})

test_that("legend collection does not force deferred identity bindings", {
  p <- legend_test_plot()
  for (active in c(TRUE, FALSE)) {
    hits <- 0L
    e <- new.env(parent = globalenv())
    if (active) makeActiveBinding("I", function() { hits <<- hits + 1L; base::I }, e) else
      delayedAssign("I", { hits <<- hits + 1L; base::I }, assign.env = e)
    mapping <- ggplot2::aes(colour = I(group))
    mapping[["colour"]] <- rlang::quo_set_env(mapping[["colour"]], e)
    inside <- ggplot2::ggplot(p$data, ggplot2::aes(x, y)) +
      ggplot2::geom_point(mapping) + ggplot2::theme(legend.position = "inside")
    result <- suppressWarnings(fmt_legend(inside | p, collect = TRUE))
    expect_equal(hits, 0L)
    expect_s3_class(result, "patchwork")
  }
})

test_that("guide local key ratios continue to inherit resized parents", {
  p <- legend_test_plot()
  th <- ggplot2::theme(legend.key.size = grid::unit(10, "mm"),
    legend.key.width = ggplot2::rel(2), legend.key.height = ggplot2::rel(2))
  local <- p + ggplot2::guides(colour = ggplot2::guide_legend(theme = th))
  global <- p + th
  resize <- function(p) fmt_legend(fmt_legend(p, scale_width = 2, scale_height = 3),
    legend_theme = ggplot2::theme(legend.key.size = grid::unit(20, "mm")))
  sizes <- function(z) {
    g <- ggplot2::ggplotGrob(z)
    b <- g$grobs[[match("guide-box-right", g$layout$name)]]
    guide <- b$grobs[[match("guides", b$layout$name)]]
    c(grid::convertWidth(guide$widths[2], "mm", TRUE),
      grid::convertHeight(guide$heights[3], "mm", TRUE))
  }
  expect_equal(sizes(resize(local)), sizes(resize(global)))
  expect_equal(sizes(resize(local)), c(80, 120))
})

test_that("inside legend collection includes default stat aesthetics", {
  d <- data.frame(x = c(1, 1, 2, 2, 3), y = c(1, 2, 1, 2, 3))
  inside <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_bin_2d(bins = 2) +
    ggplot2::theme(legend.position = "inside")
  expect_warning(result <- fmt_legend(inside | legend_test_plot(), collect = TRUE), "inside")
  expect_identical(result$patches$layout$guides, "keep")
  density <- ggplot2::ggplot(d, ggplot2::aes(x)) + ggplot2::geom_density() +
    ggplot2::theme(legend.position = "inside")
  expect_no_warning(result <- fmt_legend(density | legend_test_plot(), collect = TRUE))
  expect_identical(result$patches$layout$guides, "collect")
})

test_that("late only mappings do not block outside legend collection", {
  for (mapping in list(ggplot2::aes(colour = after_scale("red")),
    ggplot2::aes(colour = stage(after_scale = "red")),
    ggplot2::aes(colour = from_theme(accent)))) {
    inside <- ggplot2::ggplot(data.frame(x = 1:3, y = 1:3), ggplot2::aes(x, y)) +
      ggplot2::geom_point(mapping) + ggplot2::theme(legend.position = "inside")
    expect_no_warning(result <- fmt_legend(inside | legend_test_plot(), collect = TRUE))
    expect_identical(result$patches$layout$guides, "collect")
  }
})

test_that("legend title formatting covers calculated stat defaults", {
  d <- data.frame(x = c(1, 1, 2, 2, 3), y = c(1, 2, 1, 2, 3))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_bin_2d(bins = 2)
  for (result in list(fmt_text(p, legend_title = "Samples"), fmt_legend(p, title = "Samples"))) {
    expect_identical(result$labels[["fill"]], "Samples")
    expect_true("Samples" %in% legend_test_labels(ggplot2::ggplotGrob(result)))
  }
  density <- ggplot2::ggplot(d, ggplot2::aes(x)) + ggplot2::geom_density()
  expect_identical(fmt_legend(density, title = "Samples")$labels[["fill"]], density$labels[["fill"]])
})

test_that("relative legend fonts continue to inherit later parent sizes", {
  th <- ggplot2::theme(legend.text = ggplot2::element_text(size = ggplot2::rel(0.8)),
    legend.title = ggplot2::element_text(size = ggplot2::rel(1.2)))
  p <- legend_test_plot()
  plots <- list(p + th, p + ggplot2::guides(colour = ggplot2::guide_legend(theme = th)))
  for (original in plots) {
    result <- fmt_legend(original, scale = 2) + ggplot2::theme(text = ggplot2::element_text(size = 20))
    effective <- ggplot2::theme_get() + result$theme
    local <- result$guides$guides$colour$params$theme
    if (!is.null(local)) effective <- effective + local
    expect_equal(ggplot2::calc_element("legend.text", effective)$size, 32)
    expect_equal(ggplot2::calc_element("legend.title", effective)$size, 48)
  }
})

test_that("legend layout does not read unrelated guide bindings", {
  p <- legend_test_plot()
  control <- ggplot2::ggplot_build(fmt_legend(p, ncol = 2))$plot$guides$params
  guides <- p$guides
  delayedAssign("unrelated", stop("forced unrelated guide container binding"), assign.env = guides)
  n <- 0L
  makeActiveBinding("active_marker", function() {
    n <<- n + 1L
    "ok"
  }, guides)
  out <- fmt_legend(p, ncol = 2)
  repeated <- fmt_legend(out, ncol = 3)
  expect_identical(repeated$guides$.fmt_legend_parent, guides)
  expect_identical(n, 0L)
  params <- ggplot2::ggplot_build(out)$plot$guides$params
  expect_identical(lapply(params, function(x) x$ncol), lapply(control, function(x) x$ncol))
  expect_identical(repeated$guides$active_marker, "ok")
  expect_identical(n, 1L)
})

test_that("named legend positions have the same collection rules as plain positions", {
  p <- legend_test_plot()
  inside <- p + ggplot2::theme(legend.position = c(place = "inside"),
                               legend.position.inside = c(0.8, 0.8))
  expect_warning(out <- fmt_legend(inside | p, collect = TRUE), "inside.*keep")
  expect_identical(out$patches$layout$guides, "keep")
  hidden <- inside + ggplot2::theme(legend.position = c(place = "none"))
  expect_no_warning(out <- fmt_legend(hidden | p, collect = TRUE))
  expect_identical(out$patches$layout$guides, "collect")
})

test_that("legend titles ignore disabled layer mappings", {
  p <- ggplot2::ggplot(iris, ggplot2::aes(Sepal.Length, Sepal.Width, colour = Species))
  plots <- list(
    p + ggplot2::geom_point(ggplot2::aes(Sepal.Length, Sepal.Width), inherit.aes = FALSE),
    p + ggplot2::geom_point(colour = "black"),
    p + ggplot2::geom_point(ggplot2::aes(colour = NULL))
  )
  for (value in plots) {
    expect_silent(g <- ggplot2::ggplotGrob(fmt_legend(value, title = "New group")))
    expect_false("New group" %in% legend_test_labels(g))
  }
  mixed <- plots[[2L]] + ggplot2::geom_point()
  expect_true("New group" %in% legend_test_labels(ggplot2::ggplotGrob(fmt_legend(mixed, title = "New group"))))
  awaiting_layer <- fmt_legend(p, title = "New group") + ggplot2::geom_point()
  expect_true("New group" %in% legend_test_labels(ggplot2::ggplotGrob(awaiting_layer)))
})

test_that("subplots with equal themes reuse resolved legend scaling", {
  p <- legend_test_plot() + ggplot2::theme(legend.key.width = grid::unit(3, "mm"))
  q <- p + ggplot2::theme(legend.key.width = grid::unit(8, "mm"))
  original <- ggplot2::calc_element
  calls <- 0L
  local_mocked_bindings(calc_element = function(...) {
    calls <<- calls + 1L
    original(...)
  }, .package = "ggplot2")
  one <- fmt_legend(p, scale = 0.8)
  ordinary <- calls
  other <- fmt_legend(q, scale = 0.8)
  distinct <- calls
  expect_gt(ordinary, 0L)
  calls <- 0L
  many <- fmt_legend(c(rep(list(p), 8L), rep(list(q), 4L)), scale = 0.8)
  expect_true(calls <= distinct, info = "a repeated theme recalculated the scale")
  expect_true(all(vapply(many[1:8], function(z) identical(z$theme, one$theme), logical(1L))))
  expect_true(all(vapply(many[9:12], function(z) identical(z$theme, other$theme), logical(1L))))
})

test_that("outside legend collection does not visit layer aesthetics", {
  p <- legend_test_plot()
  fn <- fmt_legend
  environment(fn) <- list2env(list(.stat_calculated_aes = function(stat) {
    stop("looked up layer aesthetics without a possible inside legend")
  }, .legend_layer_mapping = function(...) {
    stop("looked up layer aesthetics without a possible inside legend")
  }), parent = environment(fn))
  out <- fn((p + ggplot2::guides(colour = ggplot2::guide_legend(position = "bottom"))) | p,
            collect = TRUE)
  expect_identical(out$patches$layout$guides, "collect")
  inside <- p + ggplot2::guides(colour = ggplot2::guide_legend(position = "inside"))
  expect_warning(out <- fmt_legend(inside | p, collect = TRUE), "inside")
  expect_identical(out$patches$layout$guides, "keep")
})

test_that("title-only legend formatting skips the styling pass", {
  p <- legend_test_plot() + ggplot2::guides(colour = ggplot2::guide_legend(reverse = TRUE))
  fn <- fmt_legend
  environment(fn) <- list2env(list(.is_legend_aes = function(x) {
    stop("revisited existing guides for title-only legend formatting")
  }), parent = environment(fn))
  out <- fn(p, title = "Replacement")
  expect_true("Replacement" %in% legend_test_labels(ggplot2::ggplotGrob(out)))
  expect_true(out$guides$guides$colour$params$reverse)
})

test_that("staged AsIs aesthetics do not keep otherwise collectable legends", {
  d <- data.frame(x = seq_len(12L), group = rep(c("a", "b"), 6L))
  simple <- ggplot2::ggplot(d, ggplot2::aes(x, x)) +
    ggplot2::theme(legend.position = "inside", legend.position.inside = c(0.8, 0.8))
  outside <- legend_test_plot()
  wrapped <- list(
    simple + ggplot2::geom_point(ggplot2::aes(colour = ggplot2::after_stat(I("red")))),
    simple + ggplot2::geom_point(ggplot2::aes(colour = ggplot2::stage(start = I("red"))))
  )
  for (p in wrapped) {
    expect_length(ggplot2::ggplot_build(p)$plot$guides$guides, 0L)
    expect_no_warning(out <- fmt_legend(p | outside, collect = TRUE))
    expect_identical(out$patches$layout$guides, "collect")
  }
  trained <- simple + ggplot2::geom_point(ggplot2::aes(
    colour = ggplot2::stage(start = group, after_scale = I("red"))))
  expect_warning(out <- fmt_legend(trained | outside, collect = TRUE), "inside")
  expect_identical(out$patches$layout$guides, "keep")
})

test_that("identical stored legend titles skip building the labs object", {
  p <- legend_test_plot()
  label <- quote(alpha + beta)
  named <- .set_legend_title(p, label)
  cleared <- .set_legend_title(p, NULL)
  expect_true("colour" %in% names(cleared$labels))
  local_mocked_bindings(labs = function(...) stop("rebuilt an unchanged legend label"),
    .package = "ggplot2")
  expect_identical(.set_legend_title(named, label)$labels, named$labels)
  expect_identical(.set_legend_title(cleared, NULL)$labels, cleared$labels)
})

test_that("legend calculation keeps empty default mappings without callbacks", {
  fn <- .stat_calculated_aes
  environment(fn) <- list2env(list("vapply" = function(X, FUN, FUN.VALUE, ...) {
    if (!length(X)) stop("unnecessary vapply in .stat_calculated_aes")
    base::vapply(X, FUN, FUN.VALUE, ...)
  }), parent = environment(fn))
  expect_length(fn(ggplot2::StatIdentity), 0L)
  actual <- fn(ggplot2::StatCount)
  expect_true("y" %in% names(actual))
  expect_identical(actual, .stat_calculated_aes(ggplot2::StatCount))
})

test_that("legend fixed-aesthetic filtering skips empty parameter sets", {
  fn <- .legend_layer_mapping
  environment(fn) <- list2env(list("setdiff" = function(x, y) {
    if (identical(substitute(x), quote(names(mapping))) && !length(y)) stop("unnecessary setdiff in .legend_layer_mapping")
    base::setdiff(x, y)
  }), parent = environment(fn))
  layer <- ggplot2::geom_point(ggplot2::aes(colour = x))
  mapped <- fn(layer, ggplot2::aes(x, y))
  expect_setequal(names(mapped), c("x", "y", "colour"))
  layer$aes_params[["colour"]] <- "red"
  expect_setequal(names(fn(layer, ggplot2::aes(x, y))), c("x", "y"))
})

test_that("explicit empty legend mappings avoid an extra aesthetic subset", {
  fn <- .legend_layer_mapping
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(mapping)) && is.logical(i) && all(i)) stop("unnecessary [ in .legend_layer_mapping")
    base::"["(x, i, ...)
  }), parent = environment(fn))
  layer <- ggplot2::geom_point(ggplot2::aes(colour = x))
  expect_setequal(names(fn(layer, ggplot2::aes(x, y))), c("x", "y", "colour"))
  layer <- ggplot2::geom_point(ggplot2::aes(colour = NULL))
  expect_setequal(names(fn(layer, ggplot2::aes(x, y))), c("x", "y"))
})

test_that("calculated legend aesthetics stop scanning after a computed expression", {
  fn <- .stat_calculated_aes
  environment(fn) <- list2env(list("vapply" = function(X, FUN, FUN.VALUE, ...) {
    if (identical(substitute(X), quote(as.list(expr)[-1L])) && length(X) > 1L) stop("unexpected vapply in .stat_calculated_aes")
    base::vapply(X, FUN, FUN.VALUE, ...)
  }), parent = environment(fn))
  s <- ggplot2::ggproto(NULL, ggplot2::StatIdentity,
    default_aes = ggplot2::aes(colour = paste0(ggplot2::after_stat(x), suffix), alpha = 0.5))
  expect_named(fn(s), "colour")
  expect_identical(rlang::get_expr(fn(s)$colour), quote(paste0(ggplot2::after_stat(x), suffix)))
})

test_that("identity legend stats skip merging an empty default mapping", {
  fn <- .legend_layer_mapping
  environment(fn) <- list2env(list("setdiff" = function(x, y, ...) {
    if (identical(substitute(x), quote(names(defaults))) && !length(x)) stop("unexpected setdiff in .legend_layer_mapping")
    base::setdiff(x, y, ...)
  }), parent = environment(fn))
  mapping <- ggplot2::aes(x = a, colour = b, shape = NULL)
  layer <- ggplot2::geom_point(mapping = ggplot2::aes(y = c))
  got <- fn(layer, mapping)
  expect_identical(got, .legend_layer_mapping(layer, mapping))
  expect_named(got, c("x", "colour", "y"))
})

test_that("Legend layers without overrides reuse inherited mappings", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg, colour = factor(cyl))) + ggplot2::geom_point()
  get_mapping <- .legend_layer_mapping
  environment(get_mapping) <- list2env(list(setdiff = function(x, y) {
    if (identical(x, names(p$mapping)) && is.null(y)) stop("set-differenced inherited aesthetics")
    base::setdiff(x, y)
  }), parent = environment(get_mapping))
  expected <- .legend_layer_mapping(p$layers[[1L]], p$mapping)
  expect_identical(get_mapping(p$layers[[1L]], p$mapping), expected)
  fixed <- p + ggplot2::geom_point(colour = "red")
  expect_false("colour" %in% names(get_mapping(fixed$layers[[2L]], p$mapping)))
})

test_that("An empty inside discrete legend leaves other guides collectable", {
  d <- data.frame(x = 1:4, y = 4:1, g = rep(c("a", "b"), 2L))
  plain <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = g)) + ggplot2::geom_point()
  p <- plain + ggplot2::scale_colour_discrete(breaks = character()) +
    ggplot2::theme(legend.position = "inside")
  pw <- patchwork::wrap_plots(p, plain, plain)
  expect_no_warning(out <- fmt_legend(pw, collect = TRUE))
  expect_identical(out$patches$layout$guides, "collect")
  box <- ggplot2::ggplotGrob(p)
  expect_s3_class(box$grobs[[which(box$layout$name == "guide-box-inside")]], "zeroGrob")
})

test_that("Legend collection reads ordinary patchwork leaves as a list", {
  plot <- legend_test_plot()
  pw <- patchwork::wrap_plots(rep(list(plot), 18L), ncol = 6L)
  f <- fmt_legend
  environment(f) <- list2env(list(seq_along = function(along.with) {
    if (identical(substitute(along.with), quote(p)) && inherits(along.with, "patchwork"))
      stop("repeated scalar indexing for legend collection")
    base::seq_along(along.with)
  }), parent = environment(f))
  out <- f(pw, collect = TRUE)
  expect_identical(out$patches$layout$guides, "collect")
  expect_length(as.list(out), 18L)
})

test_that("Legend row or position formatting skips the resize theme merge", {
  plots <- list(legend_test_plot(), legend_test_plot() + ggplot2::theme_classic())
  f <- fmt_legend
  environment(f) <- list2env(list("+" = function(e1, e2) {
    if (identical(substitute(e1), quote(base_theme))) stop("merged a theme with no legend resizing")
    base::"+"(e1, e2)
  }), parent = environment(f))
  run <- function(fn) lapply(fn(plots, legend.position = "bottom", nrow = 2L), function(p) p$theme)
  expect_identical(run(f), run(fmt_legend))
})

test_that("Distinct legend themes share one list of supported size fields", {
  plots <- lapply(c(2, 5, 8), function(size) legend_test_plot() +
                  ggplot2::theme(legend.key.width = grid::unit(size, "mm")))
  f <- fmt_legend
  lookups <- 0L
  environment(f) <- list2env(list(intersect = function(x, y, ...) {
    if (length(x) && identical(x[[1L]], "legend.key.size")) {
      lookups <<- lookups + 1L
      if (lookups > 1L) stop("repeated registered legend size lookup")
    }
    base::intersect(x, y, ...)
  }), parent = environment(f))
  run <- function(fn) lapply(fn(plots, scale = .8), function(p) p$theme)
  expect_identical(run(f), run(fmt_legend))
})

test_that("Empty inside legend breaks outside fixed limits do not block collection", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, disp, colour = factor(cyl))) + ggplot2::geom_point()
  inside <- p + ggplot2::scale_colour_discrete(limits = "4", breaks = "6") +
    ggplot2::theme(legend.position = "inside")
  expect_no_warning(out <- fmt_legend(inside + p, collect = TRUE))
  expect_identical(out$patches$layout$guides, "collect")
  expect_equal(sum(legend_test_labels(patchwork::patchworkGrob(out)) == "factor(cyl)"), 1L)
  custom <- ggplot2::ggproto(NULL, ggplot2::scale_colour_discrete(limits = "4", breaks = "6"),
                            get_limits = function(self) "6")
  custom_inside <- p + custom + ggplot2::theme(legend.position = "inside")
  expect_warning(custom_keep <- fmt_legend(custom_inside + p, collect = TRUE),
                 "Guide collection is skipped")
  expect_identical(custom_keep$patches$layout$guides, "keep")
  drawn <- p + ggplot2::scale_colour_discrete(limits = "4", breaks = "4") +
    ggplot2::theme(legend.position = "inside")
  expect_warning(keep <- fmt_legend(drawn + p, collect = TRUE), "Guide collection is skipped")
  expect_identical(keep$patches$layout$guides, "keep")
})

test_that("Positional stages do not require classification when collecting legends", {
  base <- ggplot2::ggplot(mtcars, ggplot2::aes(ggplot2::stage(start = mpg), wt, colour = factor(cyl))) +
    ggplot2::geom_point()
  inside <- base + ggplot2::theme(legend.position = "inside")
  f <- fmt_legend
  environment(f) <- list2env(list(match.call = function(definition, ...) {
    if (identical(definition, ggplot2::stage)) stop("classified a positional legend stage")
    base::match.call(definition, ...)
  }), parent = environment(f))
  collect <- function(fn) suppressWarnings(fn(inside + base, collect = TRUE))$patches$layout$guides
  expect_identical(collect(f), collect(fmt_legend))
  expect_identical(collect(f), "keep")
})

test_that("Empty continuous inside legends leave other axes collectable", {
  d <- data.frame(x = 1:5, z = seq(0, 1, by = .25))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, x, colour = z)) + ggplot2::geom_point()
  inside <- function(breaks) p + ggplot2::scale_colour_continuous(limits = c(0, 1),
    breaks = breaks, guide = ggplot2::guide_legend(position = "inside"))
  expect_no_warning(out <- fmt_legend(inside(c(2, 3)) + p, collect = TRUE))
  expect_identical(out$patches$layout$guides, "collect")
  expect_equal(sum(legend_test_labels(patchwork::patchworkGrob(out)) == "z"), 1L)
  expect_warning(visible <- fmt_legend(inside(c(.25, .75)) + p, collect = TRUE),
                 "Guide collection is skipped")
  expect_identical(visible$patches$layout$guides, "keep")
})

test_that("Near zero guide ranges preserve their native inside key", {
  p <- ggplot2::ggplot(data.frame(x = 1:5, z = 1), ggplot2::aes(x, x, colour = z)) +
    ggplot2::geom_point()
  inside <- p + ggplot2::scale_colour_continuous(limits = c(1, 1 + 1e-15), breaks = c(2, 3),
    guide = ggplot2::guide_legend(position = "inside"))
  expect_warning(out <- fmt_legend(inside + p, collect = TRUE), "Guide collection is skipped")
  expect_identical(out$patches$layout$guides, "keep", info = "discarded the native near zero inside guide")
})

test_that("An identity named custom transform preserves its inside guide", {
  trans <- scales::new_transform("identity", function(x) x / 10, function(x) x * 10)
  p <- ggplot2::ggplot(data.frame(x = 1:5), ggplot2::aes(x, x, colour = x)) + ggplot2::geom_point()
  inside <- p + ggplot2::scale_colour_continuous(transform = trans, limits = c(0, 10), breaks = c(2, 3),
    guide = ggplot2::guide_legend(position = "inside"))
  expect_warning(out <- fmt_legend(inside + p, collect = TRUE), "Guide collection is skipped")
  expect_identical(out$patches$layout$guides, "keep", info = "misclassified the custom transformed guide")
})

test_that("Mapped stroke guides follow the supplied legend formatting", {
  d <- data.frame(x = 1:6, y = 2:7, s = rep(c(.25, .5, 1), 2L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, stroke = s)) + ggplot2::geom_point(shape = 21) +
    ggplot2::scale_continuous_identity(aesthetics = "stroke", name = "Original",
      breaks = c(.25, .5, 1), guide = ggplot2::guide_legend(position = "inside", nrow = 1))
  q <- fmt_legend(p, title = "Replacement", legend.position = "right", nrow = 3, ncol = 1)
  guide <- ggplot2::ggplot_build(q)$plot$guides$params[[1L]]
  expect_identical(guide$title, "Replacement")
  expect_identical(guide$position, "right")
  expect_equal(guide$nrow, 3)
  expect_equal(guide$ncol, 1)
  expect_identical(p$scales$get_scales("stroke")$guide$params$position, "inside")
})

test_that("Empty native inside colour bars allow guide collection", {
  skip_if_not_installed("patchwork")
  p <- legend_test_plot(continuous = TRUE)
  make_plot <- function(breaks) p + ggplot2::scale_colour_continuous(
    limits = c(1, 6), breaks = breaks, guide = ggplot2::guide_colourbar(position = "inside")
  )
  for (breaks in list(numeric(), 10)) {
    empty <- make_plot(breaks)
    expect_no_warning(out <- fmt_legend(empty + empty, collect = TRUE))
    expect_identical(out$patches$layout$guides, "collect")
  }
  active <- make_plot(3)
  expect_warning(out <- fmt_legend(active + active, collect = TRUE), "inside")
  expect_false(identical(out$patches$layout$guides, "collect"))
})

test_that("Empty native point layers with automatic scales allow inside legend collection", {
  skip_if_not_installed("patchwork")
  p <- legend_test_plot()
  empty <- ggplot2::ggplot(p$data[FALSE, ], p$mapping) +
    ggplot2::geom_point() + ggplot2::theme(legend.position = "inside")
  expect_no_warning(out <- fmt_legend(empty + p, collect = TRUE))
  expect_identical(out$patches$layout$guides, "collect")
  forced <- empty + ggplot2::geom_point(show.legend = TRUE) +
    ggplot2::scale_colour_discrete(limits = c("a", "b", "c"))
  expect_warning(kept <- fmt_legend(forced + p, collect = TRUE), "Guide collection is skipped")
  expect_identical(kept$patches$layout$guides, "keep")
})

test_that("String colour bar guides respect static break availability", {
  skip_if_not_installed("patchwork")
  p <- legend_test_plot(continuous = TRUE) + ggplot2::theme(legend.position = "inside")
  for (guide in c("colourbar", "colorbar")) {
    make <- function(breaks) p + ggplot2::scale_colour_continuous(
      limits = c(1, 6), breaks = breaks, guide = guide
    )
    empty <- make(10)
    expect_no_warning(out <- fmt_legend(empty + empty, collect = TRUE))
    expect_identical(out$patches$layout$guides, "collect")
    active <- make(3)
    expect_warning(kept <- fmt_legend(active + active, collect = TRUE), "inside")
    expect_identical(kept$patches$layout$guides, "keep")
  }
})

test_that("Empty point sources can still train visible mapped legends", {
  skip_if_not_installed("patchwork")
  p <- ggplot2::ggplot(data.frame(), ggplot2::aes(
    x = c(1, 2), y = c(3, 4), colour = c("A", "B")
  )) + ggplot2::geom_point() + ggplot2::theme(legend.position = "inside")
  expect_equal(nrow(ggplot2::layer_data(p)), 2L)
  expect_warning(out <- fmt_legend(p + p, collect = TRUE), "inside")
  expect_identical(out$patches$layout$guides, "keep")
  table <- patchwork::patchworkGrob(out)
  expect_equal(sum(grepl("^guide-box-inside-[12]$", table$layout$name)), 2L)
})

test_that("A late standard legend alias replaces previously applied rows", {
  d <- data.frame(x = rep(c("A", "B", "C"), 2L), y = 1:6)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = x)) + ggplot2::geom_point()
  rows <- function(p) ggplot2::ggplot_build(p)$plot$guides$params[[1L]]$nrow
  manual <- ggplot2::guides(colour = "legend")
  expect_null(rows(fmt_legend(p, nrow = 1) + manual))
  expect_identical(rows(fmt_legend(p + manual, nrow = 1)), 1)
  expect_identical(rows(fmt_legend(fmt_legend(p, nrow = 1) + manual, nrow = 2)), 2)
})

test_that("Repeated layer defaults share legend aesthetic discovery", {

  d <- data.frame(x = c(1, 1, 2), y = c(1, 1, 2))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y))
  for (i in seq_len(12L)) p <- p + ggplot2::geom_count()
  visits <- 0L
  native <- .stat_calculated_aes
  local_mocked_bindings(.stat_calculated_aes = function(...) {
    visits <<- visits + 1L
    native(...)
  })
  out <- .set_legend_title(p, "Counts")
  expect_identical(out$labels$size, "Counts")
  expect_identical(visits, 1L)

})

test_that("Plain legend mapping lists keep their existing entries", {
  layer <- list(mapping = list(color = rlang::quo(x)), inherit.aes = FALSE,
                aes_params = list())
  f <- .legend_layer_mapping
  environment(f) <- list2env(list(c = function(...) {
    if (length(list(...)) == 1L && identical(substitute(list(...))[[2L]], quote(mapping)))
      stop("performed redundant work")
    base::c(...)
  }), parent = environment(f))
  expect_identical(f(layer, NULL, defaults = list()), .legend_layer_mapping(layer, NULL, defaults = list()))
})

test_that("Layer mappings that already override a calculated default avoid combining it", {
  layer <- list(mapping = list(colour = rlang::quo(x)), inherit.aes = FALSE, aes_params = list())
  defaults <- list(colour = rlang::quo(ggplot2::after_stat(count)))
  f <- .legend_layer_mapping
  environment(f) <- list2env(list(c = function(...) {
    args <- as.list(substitute(list(...)))[-1L]
    if (length(args) >= 2L && identical(args[[2L]], quote(defaults[setdiff(names(defaults), names(mapping))])))
      stop("performed redundant work")
    base::c(...)
  }), parent = environment(f))
  expect_identical(f(layer, NULL, defaults), .legend_layer_mapping(layer, NULL, defaults))
})
