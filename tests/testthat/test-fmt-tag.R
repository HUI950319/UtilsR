find_grobs <- function(g, cls) {
  kids <- if (inherits(g, "gtable")) g$grobs else if (inherits(g, "gTree")) g$children
  c(if (inherits(g, cls)) list(g),
    unlist(lapply(kids, find_grobs, cls = cls), recursive = FALSE))
}

test_that("tag colours and font faces reject dimensional storage", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  expect_error(fmt_tag(p, color = matrix("red")), "color")
  expect_error(fmt_tag(p, fontface = matrix("bold")), "fontface")
  expect_error(fmt_tag(p, fontface = structure(2, class = "encoded_number")), "fontface")
})

test_that("tag numeric and label settings retain vector contracts", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  for (arg in c("size", "label.size")) for (bad in list(matrix(1), structure(1, class = "encoded_number"))) {
    args <- list(plot = p)
    args[[arg]] <- bad
    expect_error(do.call("fmt_tag", args), arg)
  }
  expect_error(fmt_tag(p, labels = matrix("A")), "labels")
  expect_error(fmt_tag(p, label_position = structure(c(0.2, 0.8), class = "encoded_number")),
    "label_position")
})

test_that("inside tags draw one label with four-sided padding", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, disp)) + ggplot2::geom_point()
  original <- ggplot2::ggplot_build(p)
  res <- fmt_tag(p, labels = "A", fill = "red", alpha = 0.25)
  built <- ggplot2::ggplot_build(res)

  expect_equal(nrow(built$data[[2]]), 1L)
  expect_equal(built$data[[2]]$label, "A")
  expect_equal(built$data[[2]]$alpha, 0.25)
  expect_identical(built$data[[1]], original$data[[1]])
  expect_identical(built$layout$panel_params[[1]]$x.range,
                   original$layout$panel_params[[1]]$x.range)
  expect_identical(built$layout$panel_params[[1]]$y.range,
                   original$layout$panel_params[[1]]$y.range)
  tags <- Filter(function(g) identical(g$label, "A"),
                 find_grobs(ggplot2::ggplotGrob(res), "text"))
  expect_length(tags, 1L)
})

test_that("outside tags are drawn in a box honouring label.size / label.r", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, disp)) + ggplot2::geom_point()
  res <- fmt_tag(p, labels = "A", label_position = "tl-out",
                 label.size = 2, label.r = grid::unit(0.5, "lines"))

  expect_s3_class(res, "patchwork")
  boxes <- find_grobs(patchwork::patchworkGrob(res), "roundrect")
  expect_length(boxes, 1L)
  expect_equal(boxes[[1]]$gp$lwd, 2 * ggplot2::.pt)
  expect_equal(boxes[[1]]$r, grid::unit(0.5, "lines"))
  expect_null(res$labels$tag)
})

test_that("outside boxes are inset by half the border so it is not clipped", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, disp)) + ggplot2::geom_point()
  res <- fmt_tag(p, label_position = "tl-out", label.size = 2)

  trees <- Filter(
    function(g) any(vapply(g$children, inherits, logical(1), "roundrect")),
    find_grobs(patchwork::patchworkGrob(res), "gTree")
  )
  expect_length(trees, 1L)
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  vp <- trees[[1]]$vp
  expect_equal(grid::convertX(vp$x, "mm", valueOnly = TRUE), 1)
  expect_equal(
    grid::convertY(grid::unit(1, "npc") - vp$y, "mm", valueOnly = TRUE), 1
  )
})

test_that("outside tags keep the patchwork layout", {
  p1 <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, disp)) + ggplot2::geom_point()
  p2 <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, qsec)) + ggplot2::geom_point()
  pw <- patchwork::wrap_plots(p1, p2, ncol = 1)
  res <- fmt_tag(pw, label_position = "br_out")

  expect_s3_class(res, "patchwork")
  expect_length(find_grobs(patchwork::patchworkGrob(res), "roundrect"), 2L)
})

test_that("tags follow nested leaf plots and skip layout placeholders", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, disp)) + ggplot2::geom_point()
  nested <- ((p | p) / (p | p)) + patchwork::plot_annotation(title = "Overall")
  spaced <- patchwork::wrap_plots(p, patchwork::plot_spacer(),
                                  patchwork::guide_area(), p, ncol = 2)
  inset <- p + patchwork::inset_element(p, left = 0.6, bottom = 0.6,
                                        right = 1, top = 1)
  inputs <- list(nested = nested, spaced = spaced, inset = inset | p)
  for (pos in c("tl", "tl-out")) {
    for (nm in names(inputs)) {
      input <- inputs[[nm]]
      res <- fmt_tag(input, label_position = pos)
      tags <- unlist(lapply(find_grobs(patchwork::patchworkGrob(res), "text"),
                            function(g) g$label[g$label %in% LETTERS]))
      expect_equal(unname(tags), if (nm == "nested") LETTERS[1:4] else LETTERS[1:2])
      expect_identical(res$patches$layout, input$patches$layout)
      expect_identical(res$patches$annotation, input$patches$annotation)
    }
  }
  empty <- patchwork::wrap_plots(patchwork::plot_spacer(), patchwork::guide_area())
  expect_identical(fmt_tag(empty), empty)
  expect_identical(fmt_tag(list()), list())
  named <- list(first = p, empty = patchwork::plot_spacer(), last = p)
  res <- fmt_tag(named)
  expect_identical(names(res), names(named))
  expect_identical(res[[2]], named[[2]])
  expect_equal(res[[3]]$layers[[2]]$data$label, "B")
})

test_that("inside and outside tags accept one, two or four padding units", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, disp)) + ggplot2::geom_point()
  for (n in c(1L, 2L, 4L)) {
    for (pos in c("tl", "tl-out")) {
      res <- fmt_tag(p, label_position = pos,
                     label.padding = grid::unit(rep(0.3, n), "lines"))
      gt <- if (inherits(res, "patchwork")) patchwork::patchworkGrob(res)
            else ggplot2::ggplotGrob(res)
      tags <- Filter(function(g) identical(g$label, "A"), find_grobs(gt, "text"))
      expect_length(tags, 1L)
    }
  }
})

test_that("outside padding preserves each physical side and zero borders", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, disp)) + ggplot2::geom_point()
  res <- fmt_tag(p, label_position = "tl-out", label.size = 0,
                 label.padding = grid::unit(c(1, 2, 3, 10), "mm"))
  gt <- patchwork::patchworkGrob(res)
  trees <- Filter(function(g) any(vapply(g$children, inherits, logical(1), "roundrect")),
                   find_grobs(gt, "gTree"))
  tree <- trees[[1]]
  text <- find_grobs(tree, "text")[[1]]
  grid::pushViewport(tree$vp)
  width <- grid::convertWidth(grid::unit(1, "npc"), "mm", valueOnly = TRUE)
  height <- grid::convertHeight(grid::unit(1, "npc"), "mm", valueOnly = TRUE)
  tw <- grid::convertWidth(grid::grobWidth(text), "mm", valueOnly = TRUE)
  th <- grid::convertHeight(grid::grobHeight(text), "mm", valueOnly = TRUE)
  x <- grid::convertX(text$x, "mm", valueOnly = TRUE)
  y <- grid::convertY(text$y, "mm", valueOnly = TRUE)
  grid::popViewport()
  expect_equal(c(height - y - th / 2, width - x - tw / 2, y - th / 2, x - tw / 2),
               c(1, 2, 3, 10))
  expect_true(is.na(find_grobs(tree, "roundrect")[[1]]$gp$col))
})

test_that("repeated tags replace their own labels across placement modes", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, disp)) + ggplot2::geom_point() +
    ggplot2::annotate("text", x = 20, y = 200, label = "USER")
  for (from in c("tl", "tl-out")) {
    for (to in c("br", "br-out")) {
      res <- fmt_tag(fmt_tag(p, labels = "A", label_position = from),
                     labels = "B", label_position = to)
      gt <- if (inherits(res, "patchwork")) patchwork::patchworkGrob(res)
            else ggplot2::ggplotGrob(res)
      texts <- unlist(lapply(find_grobs(gt, "text"), function(g) g$label))
      expect_equal(sum(texts == "A"), 0L)
      expect_equal(sum(texts == "B"), 1L)
      expect_equal(sum(texts == "USER"), 1L)
    }
  }
  res <- p
  for (i in 1:4) res <- fmt_tag(res, labels = "B", label_position = "tl-out")
  expect_length(find_grobs(patchwork::patchworkGrob(res), "roundrect"), 1L)
  expect_length(res, 2L)
})

test_that("tag replacement preserves annotations, styles and user insets", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, disp)) + ggplot2::geom_point()
  user <- ggplot2::ggplot() + ggplot2::annotate("text", x = 0, y = 0, label = "USER")
  input <- p + patchwork::inset_element(user, 0.6, 0.6, 1, 1)
  input <- (input | p) + patchwork::plot_annotation(title = "Overall")
  res <- fmt_tag(input, label_position = "tl-out") &
    ggplot2::theme(panel.background = ggplot2::element_rect(fill = "pink"))
  res <- fmt_tag(res, labels = c("C", "D"), label_position = "br-out")
  gt <- patchwork::patchworkGrob(res)
  texts <- unlist(lapply(find_grobs(gt, "text"), function(g) g$label))
  expect_equal(sum(texts == "USER"), 1L)
  expect_equal(sum(texts == "C"), 1L)
  expect_equal(sum(texts == "D"), 1L)
  expect_equal(sum(texts %in% c("A", "B")), 0L)
  expect_identical(res$patches$layout, input$patches$layout)
  expect_identical(res$patches$annotation$title, "Overall")
  fills <- vapply(find_grobs(gt, "rect"), function(g) {
    if (is.null(g$gp$fill)) "" else as.character(g$gp$fill)[1]
  }, character(1))
  expect_true("pink" %in% fills)
})

test_that("fmt_plot explicit tags take precedence over automatic tagging", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, disp)) + ggplot2::geom_point()
  for (pos in c("tl", "tl-out")) {
    expect_warning(res <- fmt_plot(p | p, fmt_tag_list = list(label_position = pos),
                                   tag_levels = "A"), "tag_levels")
    texts <- unlist(lapply(find_grobs(patchwork::patchworkGrob(res), "text"),
                            function(g) g$label))
    expect_equal(sum(texts == "A"), 1L)
    expect_equal(sum(texts == "B"), 1L)
  }
})

test_that("automatic tags continue beyond Z and custom labels still recycle", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, disp)) + ggplot2::geom_point()
  res <- fmt_tag(rep(list(p), 53L))
  tags <- vapply(res[c(1, 26, 27, 52, 53)], function(x) {
    x$layers[[2]]$data$label
  }, character(1))
  expect_equal(tags, c("A", "Z", "AA", "AZ", "BA"))
  expect_warning(custom <- fmt_tag(rep(list(p), 3L), labels = c("X", "Y")),
                   "recycled")
  expect_equal(vapply(custom, function(x) x$layers[[2]]$data$label, character(1)),
               c("X", "Y", "X"))
})

test_that("tag arguments fail early with the responsible argument", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, disp)) + ggplot2::geom_point()
  invalid <- list(
    labels = list(character(), "", "  ", NA_character_, 1),
    label_position = list(c(NA_real_, 0.5), c(Inf, 0.5), c(-0.1, 1), c(0, 1.1),
                            0.5, "unknown", character(), matrix("tl"),
                            matrix(c(0, 1), nrow = 1), grid::unit(c(0, 1), "npc")),
    size = list(numeric(), 0, -1, Inf, NA_real_, "large"),
    color = list(character(), "not-a-colour", list("black")),
    fontface = list("unknown", NA_character_, 0),
    label.size = list(numeric(), -1, Inf, NA_real_, c(1, 2)),
    label.padding = list(1, grid::unit(rep(1, 3), "mm"), grid::unit(-1, "mm"),
                           grid::unit(NA_real_, "mm")),
    label.r = list(1, grid::unit(-1, "mm"), grid::unit(c(1, 2), "mm"),
                     grid::unit(Inf, "mm"))
  )
  for (nm in names(invalid)) {
    for (value in invalid[[nm]]) {
      args <- c(list(plot = p), setNames(list(value), nm))
      expect_error(do.call(fmt_tag, args), nm)
    }
  }
  res <- fmt_tag(list(p, p), size = c(12, 20), color = c("red", "blue"),
                 label_position = c(0, 1), label.size = 0,
                 label.padding = grid::unit(0, "mm"), label.r = grid::unit(0, "mm"))
  expect_equal(vapply(res, function(x) x$layers[[2]]$aes_params$size, numeric(1)),
               c(12, 20))
  expect_equal(vapply(res, function(x) x$layers[[2]]$aes_params$colour, character(1)),
               c("red", "blue"))
})

test_that("facet tags retain panel data and the documented label count", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, disp)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(ggplot2::vars(cyl), scales = "free")
  before <- ggplot2::ggplot_build(p)
  inside <- fmt_tag(p)
  after <- ggplot2::ggplot_build(inside)
  expect_identical(after$data[[1]], before$data[[1]])
  expect_identical(after$layout$layout, before$layout$layout)
  expect_equal(nrow(after$data[[2]]), 3L)
  tags <- Filter(function(g) identical(g$label, "A"),
                 find_grobs(ggplot2::ggplotGrob(inside), "text"))
  expect_length(tags, 3L)
  outside <- fmt_tag(p, label_position = "tl-out")
  tags <- Filter(function(g) identical(g$label, "A"),
                 find_grobs(patchwork::patchworkGrob(outside), "text"))
  expect_length(tags, 1L)
})

test_that("tag construction preserves RNG and defers data evaluation", {
  calls <- 0L
  p <- ggplot2::ggplot() + ggplot2::geom_point(
    data = function(data) { calls <<- calls + 1L; mtcars },
    mapping = ggplot2::aes(mpg, disp))
  set.seed(514)
  rng <- .Random.seed
  original_layer <- p$layers[[1]]
  inside <- fmt_tag(p)
  outside <- fmt_tag(p, label_position = "tl-out")
  expect_identical(.Random.seed, rng)
  expect_length(p$layers, 1L)
  expect_identical(p$layers[[1]], original_layer)
  expect_equal(calls, 0L)
  invisible(ggplot2::ggplot_build(inside))
  expect_equal(calls, 1L)
  invisible(patchwork::patchworkGrob(outside))
  expect_equal(calls, 2L)
})

test_that("outside tags compose with reference, legend, axis and strip formatting", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, disp, colour = factor(cyl))) +
    ggplot2::geom_point()
  input <- (p | p) + patchwork::plot_annotation(title = "Keep")
  res <- fmt_plot(input, fmt_tag_list = list(label_position = "tl-out"),
                  fmt_ref_list = list(x = 20),
                  fmt_legend_list = list(legend.position = "none"))
  grob <- patchwork::patchworkGrob(res)
  refs <- Filter(function(g) identical(as.character(g$gp$lty), "dashed"), find_grobs(grob, "segments"))
  texts <- unlist(lapply(find_grobs(grob, "text"), function(g) as.character(g$label)))
  expect_length(refs, 2L)
  expect_equal(sum(texts == "factor(cyl)"), 0L)
  expect_equal(sum(texts == "Keep"), 1L)
  expect_identical(res$patches$layout, input$patches$layout)

  hidden <- fmt_axis(res, x.axis = c(1, 2), y.axis = c(1, 2))
  texts <- unlist(lapply(find_grobs(patchwork::patchworkGrob(hidden), "text"),
                         function(g) as.character(g$label)))
  expect_equal(sum(texts %in% c("mpg", "disp")), 0L)
  stripped <- fmt_strip(res, label = c("First", "Second"))
  texts <- unlist(lapply(find_grobs(patchwork::patchworkGrob(stripped), "text"),
                         function(g) as.character(g$label)))
  expect_equal(sum(texts == "First"), 1L)
  expect_equal(sum(texts == "Second"), 1L)
  expect_equal(sum(texts %in% c("A", "B")), 2L)

  nested <- fmt_tag((p | patchwork::plot_spacer()) / (p | p), label_position = "tl-out")
  nested <- fmt_ref(nested, y = 300)
  refs <- Filter(function(g) identical(as.character(g$gp$lty), "dashed"),
                  find_grobs(patchwork::patchworkGrob(nested), "segments"))
  expect_length(refs, 3L)
  expect_length(p$layers, 1L)
})

test_that("inside tags stay in panel NPC under coordinate transformations", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, disp)) + ggplot2::geom_point()
  plots <- list(p, p + ggplot2::coord_flip(), p + ggplot2::coord_polar(),
                p + ggplot2::scale_x_reverse(), p + ggplot2::scale_x_log10(),
                p + ggplot2::coord_flip() + ggplot2::facet_wrap(ggplot2::vars(cyl), scales = "free"))
  positions <- list(tl = c(0.02, 0.98), br = c(0.98, 0.02))
  for (q in plots) {
    before <- ggplot2::ggplot_build(q)
    for (pos in names(positions)) {
      res <- fmt_tag(q, label_position = pos)
      expect_identical(ggplot2::ggplot_build(res)$data[[1]], before$data[[1]])
      trees <- Filter(function(g) any(vapply(g$children, inherits, logical(1), "roundrect")),
                       find_grobs(ggplot2::ggplotGrob(res), "gTree"))
      expect_length(trees, nrow(before$layout$layout))
      for (g in trees) {
        expect_equal(as.numeric(g$vp$x), positions[[pos]][1])
        expect_equal(as.numeric(g$vp$y), positions[[pos]][2])
      }
    }
  }
})

test_that("retagging preserves freed patchwork alignment and rendered panel widths", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, disp)) + ggplot2::geom_point()
  tagged <- patchwork::free(fmt_tag(p, label_position = "tl-out"), side = "l")
  long <- p + ggplot2::scale_y_continuous(labels = function(x) paste("Long axis label", x))
  input <- long / tagged
  settings <- function(p) {
    own <- if (inherits(p, "patchwork")) attr(p, "patchwork_free_settings") else NULL
    kids <- if (inherits(p, "patchwork")) lapply(seq_along(p), function(i) settings(p[[i]])) else list()
    c(if (!is.null(own)) list(own), unlist(kids, recursive = FALSE))
  }
  for (pos in c("tl", "tl-out")) {
    res <- fmt_tag(input, label_position = pos)
    expect_equal(settings(res), settings(input))
    before <- patchwork::patchworkGrob(input)
    after <- patchwork::patchworkGrob(res)
    expect_equal(before$widths, after$widths)
    texts <- unlist(lapply(find_grobs(after, "text"), function(g) as.character(g$label)))
    expect_equal(sum(texts %in% c("A", "B")), 2L)
  }
})

test_that("fixed wrapped graphics are skipped with a warning and continuous numbering", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, disp)) + ggplot2::geom_point()
  fixed <- patchwork::wrap_elements(full = p)
  input <- fixed | p
  for (pos in c("tl", "tl-out")) {
    expect_warning(res <- fmt_tag(input, label_position = pos), "Wrapped plots are skipped")
    texts <- unlist(lapply(find_grobs(patchwork::patchworkGrob(res), "text"),
                           function(g) as.character(g$label)))
    expect_equal(sum(texts == "A"), 1L)
    expect_equal(sum(texts == "B"), 0L)
    expect_true(identical(res[[1]], input[[1]]))
    expect_warning(empty <- fmt_tag(fixed, label_position = pos), "Wrapped plots are skipped")
    expect_identical(empty, fixed)
  }
})

test_that("compound tag units are checked as lengths and preserve graphics devices", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, disp)) + ggplot2::geom_point()
  invalid <- list(grid::unit(1, "mm") - grid::unit(1, "cm"),
                   grid::unit(Inf, "mm") + grid::unit(1, "cm"),
                   grid::unit(NA_real_, "mm") + grid::unit(1, "cm"))
  devices <- grDevices::dev.list()
  device <- grDevices::dev.cur()
  for (arg in c("label.padding", "label.r")) {
    for (u in invalid) {
      expect_error(do.call(fmt_tag, c(list(plot = p), stats::setNames(list(u), arg))), arg)
      expect_identical(grDevices::dev.list(), devices)
      expect_identical(grDevices::dev.cur(), device)
    }
  }
  valid <- grid::unit(1, "cm") - grid::unit(1, "mm")
  for (pos in c("tl", "tl-out")) {
    res <- fmt_tag(p, label_position = pos, label.padding = valid, label.r = valid / 10)
    g <- if (inherits(res, "patchwork")) patchwork::patchworkGrob(res) else ggplot2::ggplotGrob(res)
    expect_no_error(grid::grid.draw(g))
    expect_length(find_grobs(g, "roundrect"), 1L)
  }
  expect_identical(grDevices::dev.list(), devices)
  expect_identical(grDevices::dev.cur(), device)
})

test_that("missing tag colours are transparent and infinite palette indices fail early", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, disp)) + ggplot2::geom_point()
  for (col in list(Inf, -Inf, TRUE, FALSE)) expect_error(fmt_tag(p, color = col), "color")
  for (pos in c("tl", "tl-out")) {
    for (col in list(NA, NA_character_, NA_real_)) {
      expect_no_warning(res <- fmt_tag(p, label_position = pos, color = col))
      g <- if (inherits(res, "patchwork")) patchwork::patchworkGrob(res) else ggplot2::ggplotGrob(res)
      boxes <- find_grobs(g, "roundrect")
      expect_length(boxes, 1L)
      expect_equal(unname(grDevices::col2rgb(boxes[[1]]$gp$col, alpha = TRUE)[4, 1]), 0)
    }
    res <- fmt_tag(list(p, p), label_position = pos, color = c(2, NA_real_))
    colours <- vapply(res, function(q) {
      g <- if (inherits(q, "patchwork")) patchwork::patchworkGrob(q) else ggplot2::ggplotGrob(q)
      grDevices::col2rgb(find_grobs(g, "roundrect")[[1]]$gp$col, alpha = TRUE)[4, 1]
    }, numeric(1))
    expect_equal(colours, c(255, 0))
  }
})

test_that("existing automatic tag levels are preserved with a conflict warning", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, disp)) + ggplot2::geom_point()
  input <- (p | p) + patchwork::plot_annotation(tag_levels = "A", title = "Keep")
  for (pos in c("tl", "tl-out")) {
    expect_warning(res <- fmt_tag(input, labels = c("X", "Y"), label_position = pos),
                     "Existing patchwork tag levels are preserved")
    expect_identical(res$patches$annotation, input$patches$annotation)
    texts <- unlist(lapply(find_grobs(patchwork::patchworkGrob(res), "text"),
                           function(g) as.character(g$label)))
    expect_equal(table(factor(texts, levels = c("A", "B", "X", "Y"))),
                   table(factor(c("A", "B", "X", "Y"), levels = c("A", "B", "X", "Y"))))
    expect_warning(repeated <- fmt_plot(res, fmt_tag_list = list(labels = c("U", "V"),
                      label_position = pos)), "Existing patchwork tag levels are preserved")
    texts <- unlist(lapply(find_grobs(patchwork::patchworkGrob(repeated), "text"),
                           function(g) as.character(g$label)))
    expect_equal(sum(texts %in% c("X", "Y")), 0L)
    expect_equal(sum(texts %in% c("A", "B", "U", "V")), 4L)
  }
  manual <- p + ggplot2::labs(tag = "Manual")
  expect_no_warning(res <- fmt_tag(manual))
  expect_identical(res$labels$tag, "Manual")
})

test_that("tags use the font family of the plot theme", {
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, disp)) + ggplot2::geom_point() +
    ggplot2::theme_bw(base_family = "serif")
  inside <- fmt_tag(p, labels = "A")
  expect_identical(ggplot2::layer_data(inside, 2L)$family, "serif")
  expect_identical(ggplot2::layer_data(fmt_tag(p, labels = "A", family = "mono"), 2L)$family,
                   "mono")
  outside <- fmt_tag(p, labels = "A", label_position = "tl-out")
  tags <- Filter(function(g) identical(g$label, "A"),
                 find_grobs(patchwork::patchworkGrob(outside), "text"))
  expect_length(tags, 1L)
  expect_identical(tags[[1]]$gp$fontfamily, "serif")
  plain <- fmt_tag(ggplot2::ggplot(mtcars, ggplot2::aes(mpg, disp)) + ggplot2::geom_point())
  expect_identical(ggplot2::layer_data(plain, 2L)$family, "")
})

test_that("a tagged plot does not carry the other plots fmt_tag() tagged", {
  skip_if_not_installed("lobstr")
  # The label layer was built in fmt_tag()'s frame, which holds every plot it
  # tags, and its mapping and geom kept that frame, so each tagged plot
  # carried all the others. Every panel here has data of its own (1.6 MB).
  make <- function(i) {
    d <- data.frame(x = seq_len(1e5) + i, y = stats::runif(1e5))
    ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  }
  environment(make) <- globalenv()
  plots <- lapply(1:4, make)
  size <- function(x) as.numeric(lobstr::obj_size(x)) / 1024^2
  # The data of the other three panels (4.8 MB) stay out of the first; a
  # label's own ggproto classes (about 4 MB) are shared by every panel.
  for (position in c("tl", "tl-out")) {
    tagged <- fmt_tag(patchwork::wrap_plots(plots), label_position = position)
    expect_gt(size(tagged) - size(tagged[[1]]), 3)
  }
})

test_that("plot tags resolve the global font theme once per container", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  plain <- list(p + ggplot2::theme(text = ggplot2::element_text(family = "serif")),
    p + ggplot2::theme(plot.tag = ggplot2::element_text(family = "mono")))
  original <- ggplot2::theme_get
  calls <- 0L
  testthat::local_mocked_bindings(theme_get = function() {
    calls <<- calls + 1L
    if (calls > 1L) stop("read the global tag theme again")
    original()
  }, .package = "ggplot2")
  out <- fmt_tag(plain, labels = c("A", "B"))
  expect_identical(calls, 1L)
  expect_identical(vapply(out, function(x) x$layers[[2L]]$aes_params$family, ""),
    c("serif", "mono"))
})

test_that("tagging rejects shaped plot lists before clearing tags", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  expect_error(fmt_tag(array(list(p, p), dim = c(1L, 2L))), "one-dimensional", fixed = TRUE)
  out <- fmt_tag(list(first = p, second = p))
  expect_named(out, c("first", "second"))
  expect_s3_class(ggplot2::ggplotGrob(out[[2L]]), "gtable")
})

test_that("tag cleanup does not replace untouched patchwork children", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  pw <- patchwork::wrap_plots(p, p, p) + patchwork::plot_annotation(title = "Kept")
  fn <- fmt_tag
  env <- new.env(parent = environment(fn))
  env[["[[<-"]] <- function(x, i, value) {
    if (inherits(x, "patchwork") && identical(x[[i]], value))
      stop("replaced a patchwork child without tags")
    base::`[[<-`(x, i, value = value)
  }
  environment(fn) <- env
  out <- fn(pw)
  expect_identical(out$patches$annotation$title, "Kept")
  expect_equal(vapply(seq_along(out), function(i) length(out[[i]]$layers), integer(1)), rep(2L, 3L))
})

test_that("tag cleanup preserves user inset patchworks", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  inner <- fmt_tag(patchwork::wrap_plots(p, p), labels = c("Inside1", "Inside2"))
  inset <- patchwork::inset_element(inner, .3, .3, 1, 1)
  input <- p + inset
  expect_no_warning(output <- fmt_tag(input, labels = "Outer"))
  grobs <- find_grobs(patchwork::patchworkGrob(output), "text")
  labels <- unlist(lapply(grobs, function(g) as.character(g$label)), use.names = FALSE)
  expect_identical(sort(labels[labels %in% c("Outer", "Inside1", "Inside2")]),
                   c("Inside1", "Inside2", "Outer"))
})

test_that("in panel tags cannot create facets from label columns", {
  d <- data.frame(x = 1:4, y = 4:1, label = rep(c("High", "Low"), 2L),
                  npcx = rep(c("East", "West"), 2L))
  for (facets in list(ggplot2::vars(label), ggplot2::vars(region = .data[["npcx"]]))) {
    p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
      ggplot2::facet_wrap(facets)
    expected <- ggplot2::ggplot_build(p)
    built <- ggplot2::ggplot_build(fmt_tag(p, labels = "Tag"))
    expect_identical(built$layout$layout, expected$layout$layout)
    expect_identical(built$data[[2L]]$label, rep("Tag", 2L))
  }
})

test_that("tag and background data preserve literal get facet expressions", {
  d <- data.frame(x = rep(c("A", "B"), 2L), y = 1:4, label = rep(c("first", "second"), each = 2L),
    .bg = rep(c("left", "right"), each = 2L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  tagged <- p + ggplot2::facet_wrap(ggplot2::vars(get("label")))
  bg <- p + ggplot2::facet_wrap(ggplot2::vars(base::get(".bg")))
  for (pair in list(list(original = tagged, result = fmt_tag(tagged, "Tag")),
                    list(original = bg, result = fmt_bg(bg)))) {
    expect_identical(ggplot2::ggplot_build(pair$result)$layout$layout,
      ggplot2::ggplot_build(pair$original)$layout$layout)
  }
})

test_that("compound tag units reuse one private validation device", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  value <- sum(grid::unit.c(grid::unit(0.2, "lines"), grid::unit(1, "mm")))
  opens <- 0L
  original <- grDevices::pdf
  local_mocked_bindings(pdf = function(...) { opens <<- opens + 1L; original(...) }, .package = "grDevices")
  before <- grDevices::dev.cur()
  result <- fmt_tag(p, label.padding = value, label.r = value)
  expect_equal(opens, 1L)
  expect_identical(grDevices::dev.cur(), before)
  expect_s3_class(result, "ggplot")
  expect_error(fmt_tag(p, label.padding = -value, label.r = value), "label.padding")
  expect_identical(grDevices::dev.cur(), before)
})

test_that("explicit inside tag families skip unused theme inheritance", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  expected <- ggplot2::ggplot_build(fmt_tag(p, family = "mono"))$data
  original <- ggplot2::calc_element
  local_mocked_bindings(calc_element = function(element, ...) {
    if (identical(element, "plot.tag")) stop("unused tag inheritance")
    original(element, ...)
  }, .package = "ggplot2")
  result <- fmt_tag(p, family = "mono")
  expect_identical(ggplot2::ggplot_build(result)$data, expected)
})

test_that("tag family inheritance reuses adjacent equal plot themes", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  expected <- ggplot2::ggplot_build(fmt_tag(p))$data
  calls <- 0L
  original <- ggplot2::calc_element
  local_mocked_bindings(calc_element = function(element, ...) {
    if (identical(element, "plot.tag")) calls <<- calls + 1L
    original(element, ...)
  }, .package = "ggplot2")
  result <- fmt_tag(rep(list(p), 16))
  expect_equal(calls, 1L)
  expect_identical(ggplot2::ggplot_build(result[[1L]])$data, expected)
})

test_that("in-panel tags keep dynamic facet inputs outside the annotation layer", {
  d <- data.frame(x = 1:6, y = 6:1)
  label <- rep(c("one", "two"), each = 3L)
  second <- rep(c("left", "right"), 3L)
  field <- "label"
  p <- local(ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_grid(ggplot2::vars(a = get(field)), ggplot2::vars(b = get0("second"))))
  expected <- ggplot2::ggplot_build(p)$layout$layout
  result <- ggplot2::ggplot_build(fmt_tag(p, labels = "Tag"))
  expect_identical(result$layout$layout, expected)
  expect_equal(result$data[[2L]]$label, rep("Tag", nrow(expected)))
})

test_that("automatic tags carry across every alphabet boundary", {
  expect_identical(.fmt_tag_labels(0L), character())
  expect_identical(.fmt_tag_labels(26L), LETTERS)
  tags <- .fmt_tag_labels(18279L)
  expect_identical(tags[c(26L, 27L, 52L, 53L, 702L, 703L, 18278L, 18279L)],
                   c("Z", "AA", "AZ", "BA", "ZZ", "AAA", "ZZZ", "AAAA"))
  expect_identical(anyDuplicated(tags), 0L)
})

test_that("Treat columns named get as ordinary static facet variables", {
  d <- data.frame(x = 1:4, y = 1:4, get = rep(c("a", "b"), each = 2L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(ggplot2::vars(get))
  tagged <- fmt_tag(p, labels = "a")
  expect_identical(tagged$layers[[2L]]$data$label, "a")
  expect_identical(as.integer(ggplot2::layer_data(tagged, 2L)$PANEL), 1:2)
})

test_that("Reject plot tags containing only Unicode whitespace", {
  p <- ggplot2::ggplot(data.frame(x = 1, y = 2), ggplot2::aes(x, y)) + ggplot2::geom_point()
  for (text in c("\u00a0", "\u2009", " \u2003\n")) {
    expect_error(fmt_tag(p, labels = text), "missing or blank labels")
  }
  expect_no_error(fmt_tag(p, labels = "\u00a0a"))
})

test_that("Long automatic tags use the alphabet directly", {
  f <- .fmt_tag_labels
  environment(f) <- list2env(list("%%" = function(x, y) {
    if (length(x) == 2400L) stop("allocated a remainder for every tag")
    base::`%%`(x, y)
  }), parent = environment(f))
  expected <- vapply(seq_len(2400L), function(i) {
    letters_at <- character()
    while (i > 0L) {
      i <- i - 1L
      letters_at <- c(LETTERS[i %% 26L + 1L], letters_at)
      i <- i %/% 26L
    }
    paste(letters_at, collapse = "")
  }, character(1L))
  expect_identical(f(2400L), expected)
})

test_that("Automatic tags avoid a final empty continuation scan", {
  f <- .fmt_tag_labels
  environment(f) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(digits >= 26L)) && !any(x))
      stop("scanned completed automatic tag digits")
    base::which(x, ...)
  }), parent = environment(f))
  for (n in c(702L, 703L, 2500L)) expect_identical(f(n), .fmt_tag_labels(n))
  expect_identical(tail(f(703L), 3L), c("ZY", "ZZ", "AAA"))
})

test_that("Two-letter plot tags keep the trailing position of each alphabet block", {
  f <- .fmt_tag_labels
  n <- 701L
  environment(f) <- list2env(list(rep_len = function(x, length.out) {
    if (length.out == n) stop("recycled the entire alphabet before composing plot tags")
    base::rep_len(x, length.out)
  }), parent = environment(f))
  actual <- f(n)
  expect_identical(actual, .fmt_tag_labels(n))
  expect_identical(actual[c(26L, 27L, 52L, 53L, n)], c("Z", "AA", "AZ", "BA", "ZY"))
})

test_that("Mixed physical tag padding validates without a temporary PDF", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  pw <- patchwork::wrap_plots(p, p, p)
  pad <- grid::unit.c(grid::unit(1, "mm"), grid::unit(2, "points"))
  draw <- function(padding) fmt_tag(pw, size = c(11, 12, 13), label.padding = padding)
  want <- patchwork::patchworkGrob(draw(pad))$layout
  pdf <- grDevices::pdf
  validations <- 0L
  testthat::local_mocked_bindings(pdf = function(file, ..., width = 7, height = 7) {
    if (is.null(file) && identical(width, 7) && identical(height, 7)) validations <<- validations + 1L
    pdf(file, ..., width = width, height = height)
  }, .package = "grDevices")
  actual <- draw(pad)
  expect_identical(validations, 0L, info = "opened a temporary PDF to validate physical tag padding")
  expect_identical(patchwork::patchworkGrob(actual)$layout, want)
  expect_error(draw(grid::unit.c(grid::unit(-1, "mm"), grid::unit(2, "points"))), "label.padding")
})

test_that("Wide patchwork tags scan their existing children together", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  pw <- patchwork::wrap_plots(rep(list(p), 16L), ncol = 4L)
  fn <- fmt_tag
  environment(fn) <- list2env(list(lapply = function(X, FUN, ...) {
    if (identical(substitute(X), quote(seq_along(p))) && length(X) == 16L)
      stop("read every patchwork child separately for tags")
    base::lapply(X, FUN, ...)
  }), parent = environment(fn))
  result <- fn(pw, family = "mono")
  expect_identical(length(result), 16L)
  expect_identical(result[[1L]]$layers[[2L]]$data$label, "A")
  expect_identical(result[[16L]]$layers[[2L]]$data$label, "P")
  expect_identical(result$patches$layout$ncol, 4L)
})

test_that("Alternating plot tag themes reuse exactly two inherited families", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  a <- p + ggplot2::theme(plot.tag = ggplot2::element_text(family = "mono"))
  b <- p + ggplot2::theme(plot.tag = ggplot2::element_text(family = "serif"))
  plots <- rep(list(a, b), 7L)
  calls <- 0L
  calc <- ggplot2::calc_element
  local_mocked_bindings(calc_element = function(element, ...) {
    if (identical(element, "plot.tag")) {
      calls <<- calls + 1L
      if (calls > 2L) stop("resolved an alternating tag family again")
    }
    calc(element, ...)
  }, .package = "ggplot2")
  result <- fmt_tag(plots)
  families <- vapply(result, function(p) p$layers[[2L]]$aes_params$family, character(1))
  expect_identical(families, rep(c("mono", "serif"), 7L))
  expect_identical(calls, 2L)
})

test_that("Extended panel tags reuse short prefixes and preserve their order", {
  n <- 18400L
  expected <- .fmt_tag_labels(n)
  expect_identical(expected[c(1L, 26L, 27L, 702L, 703L, 18278L, 18279L)],
                   c("A", "Z", "AA", "ZZ", "AAA", "ZZZ", "AAAA"))
  f <- .fmt_tag_labels
  made <- 0
  environment(f) <- list2env(list(paste0 = function(x, y) {
    made <<- made + length(x)
    base::paste0(x, y)
  }), parent = environment(f))
  expect_identical(f(n), expected)
  expect_lte(made, n)
})

test_that("Repeated label colours validate their small tag palette once", {
  skip_if_not_installed("ggpp")
  p <- ggplot2::ggplot() + ggplot2::geom_blank()
  native <- grDevices::col2rgb
  cols <- rep(c("#AA6633", "#4477EE"), 600L)
  local_mocked_bindings(col2rgb = function(col, ...) {
    if (identical(col, cols)) stop("decoded all repeated tag colours")
    native(col, ...)
  }, .package = "grDevices")
  q <- fmt_tag(list(p, p), labels = c("A", "B"), color = cols)
  expect_identical(q[[1L]]$layers[[2L]]$aes_params$colour, "#AA6633")
  expect_identical(q[[2L]]$layers[[2L]]$aes_params$colour, "#4477EE")
  cols[[88L]] <- "not-a-colour"
  expect_error(fmt_tag(p, color = cols), "valid R colour")
})

test_that("Tag panels with matching facet mappings reuse the column inspection", {
  d <- data.frame(x = 1:6, y = 1:6, g = rep(c("A", "B"), each = 3L), h = "all")
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  a <- p + ggplot2::facet_wrap(ggplot2::vars(g))
  b <- p + ggplot2::facet_wrap(ggplot2::vars(h))
  fn <- fmt_tag
  calls <- 0L
  environment(fn) <- list2env(list(.plot_facet_columns = function(plot) {
    calls <<- calls + 1L
    .plot_facet_columns(plot)
  }), parent = environment(fn))
  out <- fn(list(a, a, b, b), labels = letters[1:4], label_position = "tl")
  expect_identical(calls, 2L)
  expect_identical(lapply(out, function(p) names(p$facet$params$facets)),
                   list("g", "g", "h", "h"))
})

test_that("Generated tags retain their letters without rescanning for blank labels", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  f <- fmt_tag
  environment(f) <- list2env(list(grepl = function(pattern, x, ...) {
    if (identical(substitute(x), quote(labels))) stop("validated the generated letter tags")
    base::grepl(pattern, x, ...)
  }), parent = environment(f))
  out <- f(rep(list(p), 4L))
  expect_identical(vapply(out, function(p) p$layers[[2L]]$data$label, character(1L)),
                   LETTERS[1:4])
  expect_error(fmt_tag(p, labels = " "), "blank labels")
})

test_that("Direct plot lists keep their original tag traversal order", {

  p <- ggplot2::ggplot()
  plots <- list(first = p, second = p, third = p)
  f <- fmt_tag
  environment(f) <- list2env(list(.map_plot_leaves = function(...) stop("traversed an already flat list for tags")),
                             parent = environment(f))
  result <- f(plots, family = "mono")
  wanted <- fmt_tag(plots, family = "mono")
  labels <- function(x) lapply(seq_along(x), function(i) x[[i]]$layers[[1L]]$data$label)
  expect_identical(labels(result), labels(wanted))
  expect_identical(labels(result), as.list(LETTERS[1:3]))

})

test_that("Static tag facets ignore omitted subscripts", {

  d <- data.frame(x = seq_len(4), y = seq_len(4))
  d$mat <- matrix(c("a", "a", "b", "b"), ncol = 1L)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(ggplot2::vars(slice = factor(mat[, 1L])))
  expect_setequal(.plot_facet_columns(p), c("slice", "mat"))
  out <- fmt_tag(p)
  expect_equal(nrow(ggplot2::ggplot_build(out)$layout$layout), 2L)

})

test_that("Fully specified plot-tag sizes and colors retain their vectors", {
  f <- fmt_tag
  environment(f) <- list2env(list("rep_len" = function(x, ...) {
    if (identical(substitute(x), quote(size)) || identical(substitute(x), quote(color))) stop("performed redundant work")
    base::"rep_len"(x, ...)
  }), parent = environment(f))
  p <- ggplot2::ggplot(mtcars[1:4, ], ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  draw <- function(fn) fn(list(p, p), labels = c("a", "b"), size = c(3, 5),
                         color = c("red", "blue"), label_position = "tl")
  one <- draw(f)
  two <- draw(fmt_tag)
  for (i in 1:2) expect_identical(ggplot2::ggplot_build(one[[i]])$data,
                                 ggplot2::ggplot_build(two[[i]])$data)
})
