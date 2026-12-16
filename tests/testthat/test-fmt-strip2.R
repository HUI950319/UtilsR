.fmt_strip_text <- function(plot, type = "text") {
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  gt <- ggplot2::ggplotGrob(plot)
  text_nodes <- function(g) {
    if (inherits(g, type)) return(list(g))
    children <- if (inherits(g, "gtable")) g$grobs else as.list(g$children)
    unlist(lapply(children, text_nodes), recursive = FALSE)
  }
  strips <- gt$grobs[grepl("^strip", gt$layout$name)]
  unname(unlist(lapply(strips, text_nodes), recursive = FALSE))
}

test_that("grid strip palette selectors reject arrays before plot traversal", {
  for (bad in list(matrix("Grays"), matrix(c("Grays", "Greens"))))
    expect_error(fmt_strip2(stop("plot evaluated"), top_label = "A", top_right_fill = bad), "top_right_fill")
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  expect_s3_class(ggplot2::ggplotGrob(fmt_strip2(p, top_label = "A", top_right_fill = "Grays")), "gtable")
})

test_that("strip formatting rejects dimensional labels and switches", {
  expect_error(fmt_strip(stop("plot evaluated"), strip = matrix(TRUE)), "strip")
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  expect_error(fmt_strip(p, label = matrix("A")), "label")
  expect_error(fmt_strip(p, label_color = matrix("red")), "label_color")
  expect_error(fmt_strip(p, label_fill = matrix("red")), "label_fill")
})

test_that("fmt_strip centers strip text", {
  testthat::skip_if_not_installed("ggh4x")

  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) +
    ggplot2::geom_point()
  out <- fmt_strip(p, label = "Centered", label_fill = "grey90")
  strip_text <- out$facet$strip$given_elements$text_x[[1]]

  expect_equal(strip_text[["hjust"]], 0.5)
  expect_equal(strip_text[["vjust"]], 0.5)
  # "Centered" has no descender, so its padding leans down around 2 pt
  strip_margin <- as.numeric(strip_text[["margin"]])[c(1, 3)]
  expect_equal(sum(strip_margin), 2 * .strip_pad)
  expect_gt(strip_margin[1], strip_margin[2])

  p_facet <- p + ggplot2::facet_wrap(ggplot2::vars(cyl))
  out_facet <- fmt_strip(p_facet, label = "Centered")

  expect_equal(out_facet$theme$strip.text[["hjust"]], 0.5)
  expect_equal(out_facet$theme$strip.text[["vjust"]], 0.5)
  facet_margin <- as.numeric(out_facet$theme$strip.text[["margin"]])[c(1, 3)]
  expect_equal(sum(facet_margin), 2 * .strip_pad)
  expect_gt(facet_margin[1], facet_margin[2])
})

test_that("fmt_strip maps label vectors within a single faceted plot", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) +
    ggplot2::geom_point()
  labels <- function(p) vapply(.fmt_strip_text(p), `[[`, character(1), "label")
  wrapped <- p + ggplot2::facet_wrap(ggplot2::vars(cyl))
  expect_identical(labels(fmt_strip(wrapped, c("Four", "Six", "Eight"))),
                   c("Four", "Six", "Eight"))
  expect_warning(recycled <- labels(fmt_strip(wrapped, c("A", "B"))), "2 labels for 3")
  expect_identical(recycled, c("A", "B", "A"))
  expect_identical(labels(fmt_strip(wrapped, "All")), rep("All", 3))
  expect_identical(labels(fmt_strip(wrapped)), c("4", "6", "8"))
  styled <- fmt_strip(wrapped, label_fill = "steelblue")
  expect_identical(labels(styled), c("4", "6", "8"))
  expect_identical(vapply(.fmt_strip_text(styled, "rect"), function(x) x$gp$fill,
                          character(1)), rep("steelblue", 3))
  mixed <- fmt_strip(list(wrapped, p))
  expect_identical(c(labels(mixed[[1]]), labels(mixed[[2]])), c("4", "6", "8", "Figure2"))

  plots <- list(left = p, right = p, last = p)
  out <- fmt_strip(plots, c("A", "B"))
  expect_identical(names(out), names(plots))
  expect_identical(unname(vapply(out, labels, character(1))), c("A", "B", "A"))
})

test_that("fmt_strip matches named labels to the levels of the first facet", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) + ggplot2::geom_point()
  labels <- function(p) vapply(.fmt_strip_text(p), `[[`, character(1), "label")
  wrapped <- p + ggplot2::facet_wrap(ggplot2::vars(cyl))
  expect_identical(labels(fmt_strip(wrapped, c(`8` = "Eight", `4` = "Four", `6` = "Six"))),
                   c("Four", "Six", "Eight"))
  expect_identical(labels(fmt_strip(wrapped, c(`6` = "Six"))), c("4", "Six", "8"))
  expect_warning(partial <- labels(fmt_strip(wrapped, c(`6` = "Six", `5` = "Five"))),
                 "match no level")
  expect_identical(partial, c("4", "Six", "8"))
  expect_no_warning(labels(fmt_strip(wrapped, "All")))
  expect_no_warning(labels(fmt_strip(wrapped, c("A", "B", "C"))))
  expect_warning(labels(fmt_strip(wrapped, c("A", "B", "C", "D"))), "4 labels for 3")

  gridded <- p + ggplot2::facet_grid(am ~ cyl, labeller = ggplot2::label_both)
  expect_setequal(labels(fmt_strip(gridded, c(`6` = "Six"))),
                  c("cyl: 4", "Six", "cyl: 8", "am: 0", "am: 1"))
  factor_levels <- p + ggplot2::facet_wrap(ggplot2::vars(gear = factor(gear)))
  expect_identical(labels(fmt_strip(factor_levels, c(`5` = "Five", `3` = "Three"))),
                   c("Three", "4", "Five"))
  for (bad in list(c(a = "A", "B"), c(a = "A", a = "B"))) {
    expect_error(fmt_strip(wrapped, bad), "names must be non-empty and unique")
  }
})

test_that("fmt_strip handles facet expressions and repeated relabelling", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) +
    ggplot2::geom_point()
  labels <- function(p) vapply(.fmt_strip_text(p), `[[`, character(1), "label")
  facets <- list(
    ggplot2::facet_wrap(ggplot2::vars(factor(cyl))),
    ggplot2::facet_wrap(ggplot2::vars(Cylinders = factor(cyl))),
    ggplot2::facet_grid(cols = ggplot2::vars(.data[["cyl"]]))
  )
  for (facet in facets) {
    out <- fmt_strip(p + facet, c("A", "B", "C"))
    expect_identical(labels(out), c("A", "B", "C"))
    out <- fmt_strip(out, c("D", "E", "F"))
    expect_identical(labels(out), c("D", "E", "F"))
  }

  layered <- ggplot2::ggplot() +
    ggplot2::geom_point(data = function(data) mtcars, ggplot2::aes(mpg, wt)) +
    ggplot2::facet_wrap(ggplot2::vars(cyl))
  expect_identical(labels(fmt_strip(layered, c("A", "B", "C"))), c("A", "B", "C"))

  gridded <- p + ggplot2::facet_grid(am ~ cyl, labeller = ggplot2::label_both)
  out <- fmt_strip(gridded, c("A", "B", "C"))
  expect_setequal(labels(out), c("A", "B", "C", "am: 0", "am: 1"))
  expect_identical(gridded$facet$params$labeller, ggplot2::label_both)
})

test_that("fmt_strip preserves custom labellers and single-line formatting", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) + ggplot2::geom_point()
  labels <- function(p) vapply(.fmt_strip_text(p), `[[`, character(1), "label")
  margins <- p + ggplot2::facet_grid(am ~ cyl,
    labeller = ggplot2::labeller(.rows = ggplot2::label_both,
                               .cols = ggplot2::label_value))
  expect_identical(labels(fmt_strip(margins, c("A", "B", "C"))),
                   c("A", "B", "C", "am: 0", "am: 1"))
  mapped <- p + ggplot2::facet_grid(am ~ cyl,
    labeller = ggplot2::labeller(am = c(`0` = "Auto", `1` = "Manual")))
  expect_identical(labels(fmt_strip(mapped, c("A", "B", "C"))),
                   c("A", "B", "C", "Auto", "Manual"))

  d <- expand.grid(a = c("a", "b"), b = c("x", "y"))
  d$x <- seq_len(nrow(d))
  single <- ggplot2::ggplot(d, ggplot2::aes(x, x)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(ggplot2::vars(a, b), nrow = 1,
      labeller = ggplot2::labeller(.default = ggplot2::label_both, .multi_line = FALSE))
  changed <- fmt_strip(single, c("A", "B"))
  expect_identical(labels(changed), c("A, b: x", "A, b: y", "B, b: x", "B, b: y"))
  expect_identical(labels(fmt_strip(changed, c("C", "D"))),
                   c("C, b: x", "C, b: y", "D, b: x", "D, b: y"))
  expect_identical(labels(single), c("a: a, b: x", "a: a, b: y", "a: b, b: x", "a: b, b: y"))

  parsed <- single + ggplot2::facet_wrap(ggplot2::vars(a, b), nrow = 1,
                                        labeller = ggplot2::label_parsed)
  before <- .fmt_strip_text(parsed)
  after <- .fmt_strip_text(fmt_strip(parsed, c("A", "B")))
  expect_identical(lapply(after[c(2, 4, 6, 8)], `[[`, "label"),
                   lapply(before[c(2, 4, 6, 8)], `[[`, "label"))
  combined_labeller <- structure(function(labels) {
    ggplot2::label_parsed(labels, multi_line = FALSE)
  }, class = "labeller")
  combined <- single + ggplot2::facet_wrap(ggplot2::vars(a, b), nrow = 1,
                                          labeller = combined_labeller)
  texts <- .fmt_strip_text(fmt_strip(combined, c("A", "B")))
  expect_length(texts, 4L)
  expect_true(all(vapply(texts, function(x) is.language(x$label), logical(1))))
  expect_equal(ggplot2::ggplot_build(changed)$data, ggplot2::ggplot_build(single)$data)
})

test_that("fmt_strip adds labels without changing plot or layer data", {
  d <- data.frame(x = 1:3, y = 3:1, .strip_label. = c("red", "green", "blue"))
  plots <- list(
    ggplot2::ggplot(d, ggplot2::aes(x, y, colour = .strip_label.)) +
      ggplot2::geom_point(),
    ggplot2::ggplot() + ggplot2::geom_point(data = d, ggplot2::aes(x, y)),
    ggplot2::ggplot(d[FALSE, ], ggplot2::aes(x, y)) + ggplot2::geom_point(),
    ggplot2::ggplot() + ggplot2::annotate("text", x = 1, y = 1, label = "Note")
  )
  for (p in plots) {
    out <- fmt_strip(p, "Heading")
    expect_identical(out$data, p$data)
    expect_identical(lapply(out$layers, function(x) x$data),
                     lapply(p$layers, function(x) x$data))
    expect_equal(ggplot2::ggplot_build(out)$data, ggplot2::ggplot_build(p)$data)
    expect_identical(vapply(.fmt_strip_text(out), `[[`, character(1), "label"),
                     "Heading")
    expect_identical(vapply(.fmt_strip_text(fmt_strip(out, "Again")),
                            `[[`, character(1), "label"), "Again")
  }
})

test_that("fmt_strip labels nested patchworks without counting placeholders", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) + ggplot2::geom_point()
  labels <- function(p) vapply(.fmt_strip_text(p), `[[`, character(1), "label")
  nested <- ((p | p) / p) + patchwork::plot_annotation(title = "Overall")
  out <- fmt_strip(nested, c("A", "B", "C"))
  expect_identical(c(labels(out[[1]][[1]]), labels(out[[1]][[2]]), labels(out[[2]])),
                   c("A", "B", "C"))
  expect_equal(out$patches$layout, nested$patches$layout)
  expect_equal(out$patches$annotation, nested$patches$annotation)
  expect_equal(out[[1]]$patches$layout, nested[[1]]$patches$layout)
  expect_length(.fmt_strip_text(nested[[1]][[1]]), 0L)
  expect_s3_class(patchwork::patchworkGrob(out), "gtable")

  spaced <- patchwork::wrap_plots(p, patchwork::plot_spacer(),
                                  patchwork::guide_area(), p, ncol = 2)
  out <- fmt_strip(spaced, c("A", "B"))
  expect_identical(c(labels(out[[1]]), labels(out[[4]])), c("A", "B"))
  expect_identical(out[[2]], spaced[[2]])
  expect_identical(out[[3]], spaced[[3]])
  expect_s3_class(patchwork::patchworkGrob(out), "gtable")

  out <- fmt_strip(list(group = nested, last = p))
  expect_identical(names(out), c("group", "last"))
  expect_identical(c(labels(out$group[[1]][[1]]), labels(out$group[[1]][[2]]),
                     labels(out$group[[2]]), labels(out$last)), paste0("Figure", 1:4))
})

test_that("fmt_strip restores hidden strips and respects explicit style controls", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) + ggplot2::geom_point() +
    ggplot2::theme(strip.text = ggplot2::element_text(colour = "red", face = "italic"))
  colour <- function(p) vapply(.fmt_strip_text(p), function(x) x$gp$col, character(1))
  wrapped <- p + ggplot2::facet_wrap(ggplot2::vars(cyl))
  expect_identical(colour(fmt_strip(p, "X", label_color = NULL)), "red")
  expect_identical(colour(fmt_strip(wrapped, "X", label_color = NULL)), rep("red", 3))

  specific <- wrapped + ggplot2::theme(
    strip.text.x.top = ggplot2::element_text(colour = "red", size = 17, angle = 15)
  )
  texts <- .fmt_strip_text(fmt_strip(specific, "X", label_color = "blue"))
  expect_identical(vapply(texts, function(x) x$gp$col, character(1)), rep("blue", 3))
  expect_equal(vapply(texts, function(x) x$gp$fontsize, numeric(1)), rep(17, 3))
  expect_equal(vapply(texts, function(x) x$rot, numeric(1)), rep(15, 3))

  themed <- p + ggh4x::facet_wrap2(
    ggplot2::vars(cyl),
    strip = ggh4x::strip_themed(
      text_x = ggh4x::elem_list_text(colour = "purple", size = 17),
      background_x = ggh4x::elem_list_rect(fill = "pink")
    )
  )
  expect_identical(colour(fmt_strip(themed, "X", label_color = "blue")), rep("blue", 3))
  filled <- fmt_strip(themed, "X", label_fill = "cyan")
  expect_identical(vapply(.fmt_strip_text(filled, "rect"), function(x) x$gp$fill,
                          character(1)), rep("cyan", 3))
  for (faceted in list(specific, themed)) {
    hidden <- fmt_strip(faceted, strip = FALSE)
    expect_length(.fmt_strip_text(hidden), 0L)
    expect_true(identical(fmt_strip(hidden, strip = FALSE), hidden))
    shown <- fmt_strip(hidden + ggplot2::labs(title = "Keep"), "Back", label_color = NULL)
    expect_identical(colour(shown), colour(faceted))
    expect_identical(vapply(.fmt_strip_text(shown), `[[`, character(1), "label"), rep("Back", 3))
    expect_identical(shown$labels$title, "Keep")
    expect_equal(ggplot2::ggplot_build(shown)$layout$layout,
                 ggplot2::ggplot_build(faceted)$layout$layout)
    expect_length(.fmt_strip_text(faceted), 3L)
  }
})

test_that("fmt_strip keeps the theme's strip border with an explicit fill", {
  testthat::skip_if_not_installed("ggh4x")
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) + ggplot2::geom_point()
  border <- function(p) unique(vapply(.fmt_strip_text(p, "rect"), function(x) {
    if (is.null(x$gp$col)) "NULL" else format(x$gp$col)
  }, character(1)))
  for (theme in list(ggplot2::theme_gray(), ggplot2::theme_bw(), ggplot2::theme_classic())) {
    themed <- p + theme
    faceted <- themed + ggplot2::facet_wrap(ggplot2::vars(am))
    filled <- fmt_strip(faceted, c("A", "B"), label_fill = "pink")
    expect_identical(border(filled), border(faceted))
    expect_identical(border(fmt_strip(themed, "X", label_fill = "pink")), border(faceted))
    expect_identical(unique(vapply(.fmt_strip_text(filled, "rect"), function(x) x$gp$fill,
                                   character(1))), "pink")
  }
  minimal <- p + ggplot2::theme_minimal()
  faceted <- fmt_strip(minimal + ggplot2::facet_wrap(ggplot2::vars(am)), c("A", "B"),
                       label_fill = "pink")
  expect_identical(border(faceted), "transparent")
  expect_identical(border(fmt_strip(minimal, "X", label_fill = "pink")), "transparent")
})

test_that("fmt_strip inherits font face when an explicit fill is supplied", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) + ggplot2::geom_point() +
    ggplot2::theme(strip.text = ggplot2::element_text(face = "italic", colour = "red"),
                   strip.text.x.top = ggplot2::element_text(size = 14, angle = 15))
  for (input in list(p, p + ggplot2::facet_wrap(ggplot2::vars(g = "One")))) {
    for (fill in list("pink", NA)) {
      text <- .fmt_strip_text(fmt_strip(input, "Heading", label_color = NULL,
                                        label_fill = fill))[[1]]
      expect_identical(unname(text$gp$font), 3L)
      expect_identical(text$gp$col, "red")
      expect_equal(text$gp$fontsize, 14)
      expect_equal(text$rot, 15)
    }
  }
  out <- fmt_strip(p | p, c("A", "B"), label_color = NULL, label_fill = "pink")
  expect_identical(vapply(seq_along(out), function(i) {
    unname(.fmt_strip_text(out[[i]])[[1]]$gp$font)
  }, integer(1)), c(3L, 3L))
  explicit <- .fmt_strip_text(fmt_strip(p, "Heading", label_color = "blue",
                                        label_fill = "pink"))[[1]]
  expect_identical(unname(explicit$gp$font), 2L)
  expect_identical(explicit$gp$col, "blue")
})

test_that("fmt_strip reapplies hiding after intervening theme changes", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) + ggplot2::geom_point()
  facets <- list(ggplot2::facet_wrap(ggplot2::vars(cyl)),
    ggh4x::facet_wrap2(ggplot2::vars(cyl), strip = ggh4x::strip_themed(
      text_x = ggh4x::elem_list_text(colour = "purple", size = 17),
      background_x = ggh4x::elem_list_rect(fill = "pink"))))
  for (facet in facets) {
    native <- p + facet
    hidden <- fmt_strip(native, strip = FALSE)
    for (theme in list(ggplot2::theme_bw(),
                      ggplot2::theme(strip.text.x.top = ggplot2::element_text(size = 22)))) {
      changed <- hidden + theme
      again <- fmt_strip(changed, strip = FALSE)
      expect_length(.fmt_strip_text(again), 0L)
      expect_identical(again$facet$.fmt_strip_hidden, hidden$facet$.fmt_strip_hidden)
      expect_identical(fmt_strip(again, strip = FALSE), again)
      expect_length(.fmt_strip_text(fmt_strip2(changed)), 0L)
      shown <- fmt_strip(again, "Back", label_color = NULL)
      expect_identical(vapply(.fmt_strip_text(shown), `[[`, character(1), "label"),
                       rep("Back", 3))
      expect_equal(ggplot2::ggplot_build(again)$data, ggplot2::ggplot_build(native)$data)
    }
  }
})

test_that("fmt_strip hides strips without executing data functions or statistics", {
  calls <- 0L
  data_calls <- 0L
  stat <- ggplot2::ggproto("StatStripTest", ggplot2::Stat,
    required_aes = c("x", "y"),
    compute_group = function(data, scales) {
      calls <<- calls + 1L
      data$y <- data$y + stats::runif(1)
      data
    }
  )
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) +
    ggplot2::layer(stat = stat, geom = "point", position = "identity",
                   data = function(data) { data_calls <<- data_calls + 1L; data }) +
    ggplot2::facet_wrap(ggplot2::vars(cyl))
  set.seed(19)
  seed <- .Random.seed
  out <- fmt_strip(p, strip = FALSE)
  expect_identical(calls, 0L)
  expect_identical(data_calls, 0L)
  expect_identical(.Random.seed, seed)
  invisible(ggplot2::ggplotGrob(out))
  expect_identical(calls, 3L)
  expect_identical(data_calls, 1L)

  native <- ggplot2::ggplot(subset(mtcars, cyl == 4), ggplot2::aes(mpg, wt)) +
    ggplot2::geom_point() + ggplot2::facet_wrap(ggplot2::vars(cyl))
  hidden <- fmt_strip(native, strip = FALSE)
  expect_s3_class(hidden$facet, "FacetWrap")
  expect_length(.fmt_strip_text(hidden), 0L)
  hidden$data <- mtcars
  expect_equal(nrow(ggplot2::ggplot_build(hidden)$layout$layout), 3L)
  expect_length(.fmt_strip_text(hidden), 0L)
})

test_that("strip formatters reject frozen wrapped panels explicitly", {
  calls <- 0L
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) + ggplot2::geom_point(
    data = function(data) { calls <<- calls + 1L; data })
  wrapped <- patchwork::wrap_elements(full = grid::textGrob("Wrapped"))
  inputs <- list(wrapped, p | wrapped, list(first = p, last = wrapped),
                 (p | p) / (p | wrapped))
  for (input in inputs) {
    expect_error(fmt_strip(input, "Heading"), "wrap_elements")
    expect_error(fmt_strip(input, strip = FALSE), "wrap_elements")
    expect_error(fmt_strip2(input, "Top", "Right"), "wrap_elements")
    expect_error(fmt_strip2(input), "wrap_elements")
  }
  expect_identical(calls, 0L)
  inset <- p + patchwork::inset_element(wrapped, .5, .5, 1, 1)
  out <- fmt_strip(inset, "Heading")
  expect_identical(out[[2]], inset[[2]])
  expect_identical(.fmt_strip_text(out[[1]])[[1]]$label, "Heading")
  before_wrapping <- fmt_strip(p, "Before wrapping")
  expect_identical(.fmt_strip_text(before_wrapping)[[1]]$label, "Before wrapping")
  expect_s3_class(patchwork::patchworkGrob(patchwork::wrap_plots(
                    patchwork::wrap_elements(full = before_wrapping))),
                  "gtable")
})

test_that("fmt_strip validates labels and colours before rendering", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) + ggplot2::geom_point()
  for (bad in list(character(), NA_character_, 1, list("A"))) {
    expect_error(fmt_strip(p, label = bad), "label")
  }
  for (arg in c("label_color", "label_fill")) {
    for (bad in list(character(), list("red"), "not-a-colour", Inf)) {
      expect_error(do.call(fmt_strip, c(list(plot = p), stats::setNames(list(bad), arg))), arg)
    }
  }
  expect_true(identical(fmt_strip(p, strip = FALSE, label = character(),
                                 label_fill = "not-a-colour"), p))
  expect_identical(fmt_strip(list()), list())
  expect_s3_class(ggplot2::ggplotGrob(fmt_strip(p, "", label_color = 1)), "gtable")
  transparent <- fmt_strip(p, "A", label_fill = NA)
  expect_true(all(vapply(.fmt_strip_text(transparent, "rect"),
                         function(x) grDevices::col2rgb(x$gp$fill, alpha = TRUE)[4, ] == 0,
                         logical(1))))
  inherited <- fmt_strip(p + ggplot2::theme(strip.background = ggplot2::element_rect(fill = "pink")))
  expect_identical(vapply(.fmt_strip_text(inherited, "rect"), function(x) x$gp$fill,
                          character(1)), "pink")
})

test_that("fmt_strip preserves facet structure and computed statistics", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(1, mpg)) +
    ggplot2::stat_summary(fun = mean, geom = "point")
  facets <- list(
    ggplot2::facet_grid(am ~ cyl, scales = "free", space = "free",
                        switch = "both", margins = TRUE, shrink = FALSE),
    ggplot2::facet_wrap(ggplot2::vars(am, cyl), scales = "free_y",
                        strip.position = "bottom", dir = "v", shrink = FALSE),
    ggh4x::facet_nested(~ am + cyl)
  )
  inputs <- lapply(facets, function(facet) p + facet)
  outputs <- fmt_strip(inputs, label = "Changed")
  for (i in seq_along(inputs)) {
    before <- ggplot2::ggplot_build(inputs[[i]])
    after <- ggplot2::ggplot_build(outputs[[i]])
    expect_equal(after$layout$layout, before$layout$layout)
    expect_equal(after$data, before$data)
    expect_identical(class(outputs[[i]]$facet), class(inputs[[i]]$facet))
    params <- setdiff(names(inputs[[i]]$facet$params), "labeller")
    expect_equal(outputs[[i]]$facet$params[params], inputs[[i]]$facet$params[params])
    expect_identical(outputs[[i]]$facet$shrink, inputs[[i]]$facet$shrink)
    expect_s3_class(ggplot2::ggplotGrob(outputs[[i]]), "gtable")
  }

  d <- transform(mtcars, cyl = factor(cyl, levels = c(4, 6, 8, 10)))
  original <- ggplot2::ggplot(d, ggplot2::aes(mpg, wt)) +
    ggplot2::geom_point() + ggplot2::facet_wrap(ggplot2::vars(cyl), drop = FALSE)
  changed <- fmt_strip(original, "Changed")
  expect_equal(ggplot2::ggplot_build(changed)$layout$layout,
               ggplot2::ggplot_build(original)$layout$layout)
  expect_identical(original$facet$params$labeller, ggplot2::label_value)
})

test_that("fmt_strip(strip = FALSE) removes every strip", {
  testthat::skip_if_not_installed("ggh4x")

  drawn_strips <- function(plot) {
    grDevices::pdf(NULL)
    on.exit(grDevices::dev.off(), add = TRUE)
    g <- ggplot2::ggplotGrob(plot)
    strips <- g$grobs[grepl("^strip", g$layout$name)]
    sum(!vapply(strips, inherits, logical(1), "zeroGrob"))
  }
  n_panels <- function(plot) nrow(ggplot2::ggplot_build(plot)$layout$layout)

  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) +
    ggplot2::geom_point()
  expect_identical(fmt_strip(p, strip = FALSE), p)

  # A single-panel strip goes with its facet, so a later theme cannot revive it
  labelled <- fmt_strip(p, label = "A", label_fill = "grey90")
  out <- fmt_strip(labelled, strip = FALSE)
  expect_s3_class(out$facet, "FacetNull")
  expect_equal(drawn_strips(out + ggplot2::theme_bw()), 0)

  # Multi-panel facets keep their panels, both for ggh4x strips that carry
  # their own fills and for strip text set on a leaf theme element
  nested <- p + ggh4x::facet_nested(
    ~ cyl + am,
    strip = ggh4x::strip_nested(
      background_x = ggh4x::elem_list_rect(fill = c("pink", "cyan"))
    )
  )
  gridded <- p + ggplot2::facet_grid(ggplot2::vars(am), ggplot2::vars(cyl)) +
    ggplot2::theme(strip.text.x = ggplot2::element_text(face = "bold"))
  wrapped <- p + ggplot2::facet_wrap(ggplot2::vars(cyl))
  for (faceted in list(nested, gridded, wrapped)) {
    out <- fmt_strip(faceted, strip = FALSE)
    expect_equal(n_panels(out), n_panels(faceted))
    expect_no_warning(n_drawn <- drawn_strips(out))
    expect_equal(n_drawn, 0)
  }
  expect_gt(drawn_strips(nested), 0)

  # Nested patchworks are cleared all the way down
  out <- fmt_strip((labelled | nested) / gridded, strip = FALSE)
  expect_equal(
    c(drawn_strips(out[[1]][[1]]), drawn_strips(out[[1]][[2]]),
      drawn_strips(out[[2]])),
    c(0, 0, 0)
  )

  expect_error(fmt_strip(p, strip = NA), "strip")
})

test_that("theme_my centers facet strips with symmetric margins", {
  theme <- theme_my(base_size = 12)
  strip_x <- ggplot2::calc_element("strip.text.x.top", theme)
  strip_y <- ggplot2::calc_element("strip.text.y.right", theme)

  expect_equal(strip_x$hjust, 0.5)
  expect_equal(strip_x$vjust, 0.5)
  expect_equal(as.numeric(strip_x$margin)[c(1, 3)], c(4, 4))

  expect_equal(strip_y$hjust, 0.5)
  expect_equal(strip_y$vjust, 0.5)
  expect_equal(as.numeric(strip_y$margin)[c(2, 4)], c(4, 4))
})


test_that("fmt_strip pads rotated strips across the band", {
  band <- function(plot, name, dim) {
    grDevices::pdf(NULL)
    on.exit(grDevices::dev.off(), add = TRUE)
    gt <- ggplot2::ggplotGrob(plot)
    idx <- grep(name, gt$layout$name)
    pos <- if (dim == "h") unique(gt$layout$t[idx]) else unique(gt$layout$l[idx])
    sizes <- if (dim == "h") gt$heights[pos] else gt$widths[pos]
    sum(as.numeric(grid::convertUnit(sizes, "pt")))
  }

  d <- data.frame(x = 1:3, y = 1:3)
  base <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    theme_my(base_size = 16)
  # Relabelling an already faceted panel takes the branch that writes the strip
  # text element into the theme, the way the composite plot builders do.
  panel <- fmt_strip(fmt_strip(base, label = "Dependence plot"), label = "Group A")

  # "Group A" has a descender, so its 2 pt padding leans towards the glyph tops
  strip_y <- ggplot2::calc_element("strip.text.y.right",
                                   ggplot2::theme_get() + panel$theme)
  expect_equal(as.numeric(grid::convertUnit(strip_y$margin, "pt"))[c(2, 4)],
               c(0.56, 3.44), tolerance = 1e-6)

  grid <- patchwork::wrap_plots(list(panel, panel, panel, panel), nrow = 2)
  headed <- fmt_strip2(grid, top_label = c("Left", "Right"),
                       right_label = c("Top row", "Bottom row"))

  expect_equal(band(headed[[4]], "^strip-r", "w"),
               band(headed[[1]], "^strip-t", "h"))
})


test_that("strip headers shift their labels to centre the inked glyphs", {
  d <- data.frame(x = 1:3, y = 1:3)
  base <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    theme_my(base_size = 16)
  grid <- patchwork::wrap_plots(list(base, base, base, base), nrow = 2)
  headed <- fmt_strip2(grid, top_label = c("Classical", "Age group"),
                       right_label = c("Tumor size", "Dependence plot"))
  element_margin <- function(plot, field) {
    element <- plot$facet$strip$given_elements[[field]][[1L]]
    as.numeric(grid::convertUnit(element$margin, "pt"))
  }

  # Top headers: "Age group" descends, so it moves up; "Classical" moves down.
  expect_equal(element_margin(headed[[1]], "text_x")[c(1, 3)],
               c(2.176, 1.824), tolerance = 1e-6)
  expect_equal(element_margin(headed[[2]], "text_x")[c(1, 3)],
               c(0.56, 3.44), tolerance = 1e-6)

  # Right headers are rotated, so the same shift runs left to right.
  expect_equal(element_margin(headed[[2]], "text_y")[c(2, 4)],
               c(2.176, 1.824), tolerance = 1e-6)
  expect_equal(element_margin(headed[[4]], "text_y")[c(2, 4)],
               c(0.56, 3.44), tolerance = 1e-6)
})


test_that("fmt_strip2 protects native facet panels and statistics", {
  d <- data.frame(x = 1, y = c(0, 2, 100, 102), g = rep(c("A", "B"), each = 2))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) +
    ggplot2::stat_summary(fun = mean, geom = "point") +
    ggplot2::facet_wrap(ggplot2::vars(g))
  before <- ggplot2::ggplot_build(p)
  hidden <- fmt_strip2(p)
  after <- ggplot2::ggplot_build(hidden)
  expect_equal(after$layout$layout, before$layout$layout)
  expect_equal(after$data, before$data)
  expect_length(.fmt_strip_text(hidden), 0L)
  expect_error(ggplot2::ggplot_build(fmt_strip2(p, "Top", "Right", ncol = 1)),
               "multiple panels")

  calls <- 0L
  stat <- ggplot2::ggproto("StatStrip2Test", ggplot2::Stat,
    required_aes = c("x", "y"),
    compute_group = function(data, scales) { calls <<- calls + 1L; data }
  )
  p$layers <- list(ggplot2::layer(stat = stat, geom = "point", position = "identity"))
  out <- fmt_strip2(p, "Top", ncol = 1)
  expect_identical(calls, 0L)
  expect_error(ggplot2::ggplot_build(out), "multiple panels")
  expect_identical(calls, 0L)

  single <- p
  single$data <- d[d$g == "A", ]
  expect_s3_class(ggplot2::ggplotGrob(fmt_strip2(single, "Top", ncol = 1)), "gtable")
  repeated <- fmt_strip2(fmt_strip2(single, "First", ncol = 1), "Again", ncol = 1)
  repeated$data <- d
  expect_error(ggplot2::ggplot_build(repeated), "multiple panels")
  labelled <- fmt_strip(single + ggplot2::facet_null(), "Old")
  expect_identical(vapply(.fmt_strip_text(fmt_strip2(labelled, "New", ncol = 1)),
                          `[[`, character(1), "label"), "New")
})

test_that("fmt_strip2 preserves shrink and single-panel scale ranges", {
  d <- data.frame(x = 1, y = c(0, 100), g = "One")
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) +
    ggplot2::stat_summary(fun = mean, geom = "point")
  facets <- list(
    ggplot2::facet_wrap(ggplot2::vars(g), shrink = FALSE),
    ggplot2::facet_grid(cols = ggplot2::vars(g), shrink = FALSE),
    ggh4x::facet_wrap2(ggplot2::vars(g), shrink = FALSE)
  )
  for (facet in facets) {
    native <- p + facet
    before <- ggplot2::ggplot_build(native)
    for (args in list(list(top_label = "Top"), list(right_label = "Right"),
                      list(top_label = "Top", right_label = "Right"))) {
      out <- do.call(fmt_strip2, c(list(plot = native), args))
      after <- ggplot2::ggplot_build(out)
      expect_identical(out$facet$shrink, FALSE)
      expect_equal(after$layout$panel_params[[1]]$y.range,
                   before$layout$panel_params[[1]]$y.range)
      expect_equal(after$data, before$data)
      expect_identical(fmt_strip2(out, "Again")$facet$shrink, FALSE)
    }
  }
})

test_that("fmt_strip2 adds headers without changing plot or layer data", {
  d <- data.frame(x = 1:3, y = 3:1, .top. = 11:13, .right. = c("A", "B", "C"))
  plots <- list(
    ggplot2::ggplot(d, ggplot2::aes(x, .top., colour = .right.)) + ggplot2::geom_point(),
    ggplot2::ggplot() + ggplot2::geom_point(data = d, ggplot2::aes(x, y)),
    ggplot2::ggplot(d[FALSE, ], ggplot2::aes(x, y)) + ggplot2::geom_point(),
    ggplot2::ggplot(d[FALSE, ], ggplot2::aes(x, y)) + ggplot2::geom_point(data = d),
    ggplot2::ggplot() + ggplot2::annotate("text", x = 1, y = 1, label = "Note"),
    ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point(data = d)
  )
  for (p in plots) {
    out <- fmt_strip2(p, "Top", "Right", ncol = 1)
    expect_identical(out$data, p$data)
    expect_identical(lapply(out$layers, function(x) x$data),
                     lapply(p$layers, function(x) x$data))
    expect_equal(ggplot2::ggplot_build(out)$data, ggplot2::ggplot_build(p)$data)
    expect_identical(vapply(.fmt_strip_text(out), `[[`, character(1), "label"),
                     c("Top", "Right"))
  }
  calls <- 0L
  p <- ggplot2::ggplot() + ggplot2::geom_point(
    data = function(data) { calls <<- calls + 1L; d }, ggplot2::aes(x, y)
  )
  out <- fmt_strip2(p, "Top", "Right", ncol = 1)
  expect_identical(calls, 0L)
  expect_identical(vapply(.fmt_strip_text(out), `[[`, character(1), "label"),
                   c("Top", "Right"))
  expect_identical(calls, 1L)
})

test_that("fmt_strip2 follows actual grid dimensions and filling order", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) + ggplot2::geom_point()
  labels <- function(p) vapply(.fmt_strip_text(p), `[[`, character(1), "label")
  three <- patchwork::wrap_plots(rep(list(p), 3))
  out <- fmt_strip2(three, c("T1", "T2", "T3"), "R1")
  expect_identical(lapply(seq_along(out), function(i) labels(out[[i]])),
                   list("T1", "T2", c("T3", "R1")))
  expect_equal(out$patches$layout, three$patches$layout)
  expect_s3_class(patchwork::patchworkGrob(out), "gtable")

  by_col <- patchwork::wrap_plots(rep(list(p), 4), ncol = 2, byrow = FALSE)
  out <- fmt_strip2(by_col, c("T1", "T2"), c("R1", "R2"))
  expect_identical(lapply(seq_along(out), function(i) labels(out[[i]])),
                   list("T1", character(), c("T2", "R1"), "R2"))
  expect_equal(out$patches$layout, by_col$patches$layout)

  sized <- three + patchwork::plot_layout(widths = c(1, 2))
  out <- fmt_strip2(sized, c("T1", "T2"), c("R1", "R2"))
  expect_identical(lapply(seq_along(out), function(i) labels(out[[i]])),
                   list("T1", c("T2", "R1"), "R2"))

  incomplete <- patchwork::wrap_plots(rep(list(p), 5), ncol = 2)
  out <- fmt_strip2(incomplete, c("T1", "T2"), c("R1", "R2", "R3"))
  expect_identical(labels(out[[5]]), "R3")
  expect_s3_class(patchwork::patchworkGrob(out), "gtable")
  one_col <- patchwork::wrap_plots(rep(list(p), 4), ncol = 1)
  expect_error(fmt_strip2(one_col, "Top", "Right", ncol = 2), "existing layout")
  designed <- patchwork::wrap_plots(rep(list(p), 4), design = "AB\nCD")
  expect_error(fmt_strip2(designed, "Top", "Right"), "design")
})

test_that("fmt_strip2 labels aligned nested grids and keeps placeholders", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) + ggplot2::geom_point()
  labels <- function(p) vapply(.fmt_strip_text(p), `[[`, character(1), "label")
  nested <- ((p | p) / (p | p)) + patchwork::plot_annotation(title = "Overall")
  out <- fmt_strip2(nested, c("T1", "T2"), c("R1", "R2"), ncol = 2)
  expect_identical(list(labels(out[[1]][[1]]), labels(out[[1]][[2]]),
                        labels(out[[2]][[1]]), labels(out[[2]][[2]])),
                   list("T1", c("T2", "R1"), character(), "R2"))
  expect_equal(out$patches$layout, nested$patches$layout)
  expect_equal(out$patches$annotation, nested$patches$annotation)
  expect_equal(out[[1]]$patches$layout, nested[[1]]$patches$layout)
  expect_s3_class(patchwork::patchworkGrob(out), "gtable")

  spaced <- patchwork::wrap_plots(p, patchwork::plot_spacer(),
                                  patchwork::guide_area(), p, ncol = 2)
  out <- fmt_strip2(spaced, c("T1", "T2"), c("R1", "R2"))
  expect_identical(out[[2]], spaced[[2]])
  expect_identical(out[[3]], spaced[[3]])
  expect_identical(labels(out[[1]]), c("T1", "R1"))
  expect_identical(labels(out[[4]]), "R2")
  expect_s3_class(patchwork::patchworkGrob(out), "gtable")
  empty <- patchwork::wrap_plots(patchwork::plot_spacer(), patchwork::guide_area())
  expect_identical(fmt_strip2(empty, "Top", "Right"), empty)
  named <- list(first = p, empty = patchwork::plot_spacer(), last = p)
  expect_identical(names(fmt_strip2(named, "Top", "Right", ncol = 2)), names(named))
  expect_error(fmt_strip2(p | (p / p), "Top", "Right"), "aligned")
})

test_that("fmt_strip2 keeps inset plots outside the grid cell count", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) + ggplot2::geom_point()
  labels <- function(p) vapply(.fmt_strip_text(p), `[[`, character(1), "label")
  for (content in list(p, p | p)) {
    inset <- p + patchwork::inset_element(content, .5, .5, 1, 1)
    out <- fmt_strip2(inset, "Top", "Right", ncol = 1)
    expect_identical(labels(out[[1]]), c("Top", "Right"))
    expect_identical(out[[2]], inset[[2]])
    expect_equal(out$patches$layout, inset$patches$layout)
    expect_s3_class(patchwork::patchworkGrob(out), "gtable")
  }
  nested <- patchwork::wrap_plots(inset, inset, ncol = 2)
  out <- fmt_strip2(nested, c("T1", "T2"), "Row", ncol = 2)
  expect_identical(labels(out[[1]][[1]]), "T1")
  expect_identical(labels(out[[2]][[1]]), c("T2", "Row"))
  expect_identical(out[[1]][[2]], nested[[1]][[2]])
  expect_identical(out[[2]][[2]], nested[[2]][[2]])
  expect_s3_class(patchwork::patchworkGrob(out), "gtable")

  tagged <- fmt_tag(p | p, label_position = "tl-out")
  out <- fmt_strip2(tagged, c("T1", "T2"), "Row", ncol = 2)
  expect_identical(out[[1]][[2]], tagged[[1]][[2]])
  expect_identical(out[[2]][[2]], tagged[[2]][[2]])
  expect_s3_class(patchwork::patchworkGrob(out), "gtable")
})

test_that("fmt_strip2 restores hidden strip themes while retaining text styles", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) + ggplot2::geom_point()
  for (theme in list(
    ggplot2::theme(strip.text = ggplot2::element_blank()),
    ggplot2::theme(strip.text.x.top = ggplot2::element_blank(),
                   strip.text.y.right = ggplot2::element_blank()),
    ggplot2::theme(strip.background = ggplot2::element_blank())
  )) {
    for (args in list(list(top_label = "Top", right_label = "Right"),
                       list(top_label = "Top"), list(right_label = "Right"))) {
      out <- do.call(fmt_strip2, c(list(plot = p + theme, ncol = 1), args))
      expect_identical(vapply(.fmt_strip_text(out), `[[`, character(1), "label"),
                       unname(unlist(args)))
    }
  }
  native <- p + ggplot2::facet_wrap(ggplot2::vars(One = "A")) + ggplot2::theme(
    strip.text.x.top = ggplot2::element_text(size = 17, angle = 15),
    strip.text.y.right = ggplot2::element_text(size = 18, angle = 25)
  )
  hidden <- fmt_strip(native, strip = FALSE)
  out <- fmt_strip2(hidden, "Top", "Right", ncol = 1, label_color = "blue")
  texts <- .fmt_strip_text(out)
  expect_identical(vapply(texts, `[[`, character(1), "label"), c("Top", "Right"))
  expect_equal(vapply(texts, function(x) x$gp$fontsize, numeric(1)), c(17, 18))
  expect_equal(vapply(texts, function(x) x$rot, numeric(1)), c(15, 25))
  expect_identical(vapply(texts, function(x) x$gp$col, character(1)), c("blue", "blue"))
  expect_length(.fmt_strip_text(hidden), 0L)
  again <- fmt_strip2(out, "Again", "Row", ncol = 1)
  expect_identical(vapply(.fmt_strip_text(again), `[[`, character(1), "label"),
                   c("Again", "Row"))
  old_theme <- ggplot2::theme_set(ggplot2::theme_gray() +
                                  ggplot2::theme(strip.text = ggplot2::element_blank()))
  withr::defer(ggplot2::theme_set(old_theme))
  expect_identical(vapply(.fmt_strip_text(fmt_strip2(p, "Top", "Right", ncol = 1)),
                          `[[`, character(1), "label"), c("Top", "Right"))
})

test_that("fmt_strip2 inherits themed strip text settings", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) + ggplot2::geom_point()
  styled <- p + ggh4x::facet_wrap2(ggplot2::vars(g = "One"),
    strip = ggh4x::strip_themed(
      text_x = ggh4x::elem_list_text(colour = "purple", size = 19, angle = 15),
      text_y = ggh4x::elem_list_text(colour = "green", size = 21, angle = 25)))
  for (input in list(styled, fmt_strip(styled, strip = FALSE))) {
    for (args in list(list(top_label = "Top"), list(right_label = "Right"),
                      list(top_label = "Top", right_label = "Right"))) {
      out <- do.call(fmt_strip2, c(list(plot = input, label_color = NULL), args))
      texts <- .fmt_strip_text(out)
      both <- length(args) == 2L
      expected <- if (both) c(19, 21) else if (!is.null(args$top_label)) 19 else 21
      expect_equal(vapply(texts, function(x) x$gp$fontsize, numeric(1)), expected)
      expect_equal(vapply(texts, function(x) x$rot, numeric(1)),
                   if (both) c(15, 25) else if (!is.null(args$top_label)) 15 else 25)
      expect_identical(vapply(texts, function(x) x$gp$col, character(1)),
                       if (both) c("purple", "green") else if (!is.null(args$top_label)) "purple" else "green")
    }
  }
  overridden <- fmt_strip2(styled, "Top", "Right", label_color = "blue")
  texts <- .fmt_strip_text(overridden)
  expect_identical(vapply(texts, function(x) x$gp$col, character(1)), c("blue", "blue"))
  expect_equal(vapply(texts, function(x) x$gp$fontsize, numeric(1)), c(19, 21))
  again <- fmt_strip2(fmt_strip2(styled, "Old", label_color = NULL), "New", label_color = NULL)
  expect_identical(.fmt_strip_text(again)[[1]]$gp$col, "purple")
  synthetic <- fmt_strip(p, "Old", label_color = "purple")
  expect_identical(.fmt_strip_text(fmt_strip2(synthetic, "New", label_color = NULL))[[1]]$gp$col,
                   "purple")
  blank <- p + ggh4x::facet_wrap2(ggplot2::vars(g = "One"),
    strip = ggh4x::strip_themed(text_x = list(ggplot2::element_blank())))
  expect_identical(.fmt_strip_text(fmt_strip2(blank, "Top"))[[1]]$label, "Top")
  expect_equal(.fmt_strip_text(styled)[[1]]$gp$fontsize, 19)
})

test_that("fmt_strip2 validates dimensions labels colours and palettes", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) + ggplot2::geom_point()
  for (bad in list(0, -1, 1.5, NA_real_, Inf, c(1, 2), "2", TRUE)) {
    expect_error(fmt_strip2(p, "Top", "Right", ncol = bad), "ncol")
  }
  for (arg in c("top_label", "right_label")) {
    for (bad in list(character(), NA_character_, 1, list("A"))) {
      expect_error(do.call(fmt_strip2, c(list(plot = p), stats::setNames(list(bad), arg))), arg)
    }
  }
  for (arg in c("top_fill", "right_fill", "label_color")) {
    for (bad in list(character(), list("red"), "not-a-colour", Inf)) {
      expect_error(do.call(fmt_strip2, c(list(plot = p, top_label = "Top",
                                             right_label = "Right"),
                                        stats::setNames(list(bad), arg))), arg)
    }
  }
  for (bad in list(character(), NA_character_, "", 1, c("Grays", "Greens", "Reds"),
                   "not-a-palette")) {
    expect_error(fmt_strip2(p, "Top", "Right", top_right_fill = bad), "top_right_fill")
  }
  invalid <- patchwork::wrap_plots(rep(list(p), 4), nrow = 1, ncol = 1)
  expect_error(fmt_strip2(invalid, "Top", "Right"), "layout")
  expect_identical(fmt_strip2(list()), list())
  expect_s3_class(ggplot2::ggplotGrob(fmt_strip2(p, "", "", label_color = 1)), "gtable")
})

test_that("fmt_strip2 generates only used palettes and supports transparent fills", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) + ggplot2::geom_point() +
    ggplot2::theme(strip.background = ggplot2::element_rect(fill = "pink"))
  transparent <- fmt_strip2(p, "Top", "Right", ncol = 1,
                            top_fill = NA, right_fill = NA, top_right_fill = NULL)
  fills <- vapply(.fmt_strip_text(transparent, "rect"), function(x) x$gp$fill, character(1))
  expect_true(all(grDevices::col2rgb(fills, alpha = TRUE)[4, ] == 0))
  expect_identical(vapply(.fmt_strip_text(fmt_strip2(p, "Top", ncol = 1,
                                                   top_right_fill = NULL), "rect"),
                          function(x) x$gp$fill, character(1)), "grey85")

  calls <- 0L
  original <- colorspace::sequential_hcl
  testthat::local_mocked_bindings(
    sequential_hcl = function(...) { calls <<- calls + 1L; original(...) },
    .package = "colorspace"
  )
  out <- fmt_strip2(p, "Top", ncol = 1, top_right_fill = c("Grays", "unused-palette"))
  expect_identical(calls, 1L)
  expect_s3_class(ggplot2::ggplotGrob(out), "gtable")
  calls <- 0L
  invisible(fmt_strip2(p, right_label = "Right", ncol = 1,
                       top_right_fill = c("unused-palette", "Greens")))
  expect_identical(calls, 1L)
  calls <- 0L
  panels <- patchwork::wrap_plots(rep(list(p), 4), ncol = 2)
  out <- fmt_strip2(panels, c("T1", "T2"), c("R1", "R2"), top_right_fill = "Grays")
  expect_identical(calls, 1L)
  expect_identical(out[[2]]$facet$strip$given_elements$background_x[[1]]@fill,
                   out[[4]]$facet$strip$given_elements$background_y[[1]]@fill)
  calls <- 0L
  invisible(fmt_strip2(panels, "Top", "Right", top_fill = "pink", right_fill = "cyan"))
  expect_identical(calls, 0L)
  ignored <- fmt_strip2(p, top_right_fill = "unused-palette", top_fill = "not-a-colour")
  expect_identical(calls, 0L)
  expect_identical(ignored, p)
})

test_that("fmt_strip2 preserves RNG state and statistic execution counts", {
  calls <- 0L
  data_calls <- 0L
  stat <- ggplot2::ggproto("StatStrip2Random", ggplot2::Stat,
    required_aes = c("x", "y"),
    compute_group = function(data, scales) {
      calls <<- calls + 1L
      data$y <- data$y + stats::runif(1)
      data
    }
  )
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) + ggplot2::layer(
    stat = stat, geom = "point", position = "identity",
    data = function(data) { data_calls <<- data_calls + 1L; data }
  )
  grid <- patchwork::wrap_plots(rep(list(p), 4), ncol = 2)
  set.seed(19)
  seed <- .Random.seed
  out <- fmt_strip2(grid, c("T1", "T2"), c("R1", "R2"))
  expect_identical(.Random.seed, seed)
  expect_identical(calls, 0L)
  expect_identical(data_calls, 0L)
  before <- lapply(seq_along(grid), function(i) ggplot2::ggplot_build(grid[[i]])$data)
  final_seed <- .Random.seed
  calls <- data_calls <- 0L
  assign(".Random.seed", seed, envir = .GlobalEnv)
  after <- lapply(seq_along(out), function(i) ggplot2::ggplot_build(out[[i]])$data)
  expect_identical(calls, 4L)
  expect_identical(data_calls, 4L)
  expect_identical(.Random.seed, final_seed)
  expect_equal(after, before)
  expect_null(p$facet$.fmt_strip_generated)
})

test_that("fmt_strip2 supports top_right_fill strip palettes", {
  testthat::skip_if_not_installed("ggh4x")

  panels <- lapply(seq_len(4), function(i) {
    ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) +
      ggplot2::geom_point()
  })

  out <- fmt_strip2(
    panels,
    top_label = c("Top 1", "Top 2"),
    right_label = c("Right 1", "Right 2"),
    ncol = 2,
    top_right_fill = c("Reds", "Blues")
  )

  top_fill <- vapply(
    out[[2]]$facet$strip$given_elements$background_x,
    function(x) x@fill,
    character(1)
  )
  right_fill <- vapply(
    out[[2]]$facet$strip$given_elements$background_y,
    function(x) x@fill,
    character(1)
  )

  expect_length(top_fill, 1L)
  expect_length(right_fill, 1L)
  expect_false(identical(top_fill, "grey85"))
  expect_false(identical(right_fill, "grey85"))
})

test_that("fmt_strip2 keeps explicit fills ahead of top_right_fill palettes", {
  testthat::skip_if_not_installed("ggh4x")

  panels <- lapply(seq_len(4), function(i) {
    ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) +
      ggplot2::geom_point()
  })

  out <- fmt_strip2(
    panels,
    top_label = c("Top 1", "Top 2"),
    right_label = c("Right 1", "Right 2"),
    ncol = 2,
    top_fill = "pink",
    right_fill = "cyan",
    top_right_fill = c("Reds", "Blues")
  )

  expect_identical(
    out[[2]]$facet$strip$given_elements$background_x[[1]]@fill,
    "pink"
  )
  expect_identical(
    out[[2]]$facet$strip$given_elements$background_y[[1]]@fill,
    "cyan"
  )
})

test_that("fmt_strip2 picks black or white header text for each fill", {
  testthat::skip_if_not_installed("ggh4x")
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) + ggplot2::geom_point()
  grid <- patchwork::wrap_plots(p, p, p, ncol = 3)
  colours <- function(out) vapply(seq_along(out), function(i) {
    .fmt_strip_text(out[[i]])[[1]]$gp$col
  }, character(1))
  out <- fmt_strip2(grid, top_label = c("A", "B", "C"))
  expect_identical(out[[3]]$facet$strip$given_elements$background_x[[1]]@fill, "#636363")
  expect_identical(colours(out), c("black", "black", "white"))
  dark <- fmt_strip2(grid, top_label = c("A", "B", "C"), top_fill = c("navy", "yellow", NA))
  expect_identical(colours(dark), c("white", "black", "black"))
  rows <- fmt_strip2(patchwork::wrap_plots(p, p, ncol = 1), right_label = c("R1", "R2"),
                     right_fill = c("darkgreen", "palegreen"))
  expect_identical(colours(rows), c("white", "black"))
  fixed <- fmt_strip2(grid, top_label = c("A", "B", "C"), label_color = "black")
  expect_identical(colours(fixed), rep("black", 3))
  expect_identical(formals(fmt_strip2)$label_color, "auto")
  expect_error(fmt_strip2(grid, top_label = "A", label_color = c("auto", "red")), "label_color")
})

test_that("fmt_strip2 uses top_right_fill palettes by default", {
  testthat::skip_if_not_installed("ggh4x")

  panels <- lapply(seq_len(4), function(i) {
    ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) +
      ggplot2::geom_point()
  })

  out <- fmt_strip2(
    panels,
    top_label = c("Top 1", "Top 2"),
    right_label = c("Right 1", "Right 2"),
    ncol = 2
  )

  expect_identical(
    formals(fmt_strip2)$top_right_fill,
    quote(c("Grays", "Greens"))
  )
  expect_false(
    identical(
      out[[2]]$facet$strip$given_elements$background_x[[1]]@fill,
      "grey85"
    )
  )
  expect_false(
    identical(
      out[[2]]$facet$strip$given_elements$background_y[[1]]@fill,
      "grey85"
    )
  )
  expect_identical(
    out[[2]]$facet$strip$given_elements$background_x[[1]]@fill,
    "#7C7C7C"
  )
  expect_identical(
    out[[4]]$facet$strip$given_elements$background_y[[1]]@fill,
    "#58AC56"
  )
})

test_that("repeated strip formatting adds no copies of the plot data", {
  testthat::skip_if_not_installed("ggh4x")
  set.seed(1)
  d <- data.frame(x = stats::rnorm(2e5), y = stats::rnorm(2e5),
                  g = sample(c("a", "b", "c"), 2e5, TRUE))
  bytes <- function(x) length(serialize(x, NULL))
  # Growth between repeated calls: fixed costs such as ggh4x classes and the
  # source references kept by load_all() cancel out, while a retained
  # formatter frame adds at least one copy of the data per call. Each call
  # still nests one small ggproto child (about 0.1-1 MB), independent of data.
  grown <- function(last, first) bytes(last) - bytes(first)
  copy <- bytes(d)
  # Plot and facet environments must not capture the test environment, which
  # would hold the outputs as well.
  make_plot <- function(d, facet) {
    p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
    switch(facet,
      none = p,
      wrap = p + ggplot2::facet_wrap(ggplot2::vars(g)),
      themed = p + ggh4x::facet_wrap2(ggplot2::vars(g), strip = ggh4x::strip_themed(
        background_x = ggh4x::elem_list_rect(fill = "pink"))),
      single = p + ggplot2::facet_wrap(ggplot2::vars(panel = "One"))
    )
  }
  environment(make_plot) <- globalenv()
  for (facet in c("wrap", "themed", "none")) {
    first <- fmt_strip(make_plot(d, facet), c("A", "B", "C"), label_fill = "grey90")
    out <- first
    for (i in 1:2) out <- fmt_strip(out, c("D", "E", "F"), label_fill = "grey80")
    expect_lt(grown(out, first), copy)
    hidden <- fmt_strip(first, strip = FALSE)
    out <- fmt_strip(fmt_strip(hidden, c("A", "B", "C")), strip = FALSE)
    expect_lt(grown(out, hidden), copy)
  }

  grid <- patchwork::wrap_plots(make_plot(d, "single"), make_plot(d, "single"), ncol = 2)
  first <- fmt_strip2(grid, top_label = c("L", "R"), right_label = "Row")
  out <- first
  for (i in 1:2) out <- fmt_strip2(out, top_label = c("L", "R"), right_label = "Row")
  expect_lt(grown(out, first), copy)
})

test_that("strip grid colours reject arrays and encoded indices before plots", {
  for (arg in c("top_fill", "right_fill", "label_color")) {
    args <- list(plot = quote(stop("plot evaluated")), top_label = "Top", right_label = "Right")
    args[[arg]] <- matrix("red")
    expect_error(do.call("fmt_strip2", args), arg)
  }
})

test_that("strip grids reject shaped and encoded dimensions before plots", {
  for (bad in list(matrix(1), structure(1, class = "encoded_count")))
    expect_error(fmt_strip2(stop("plot evaluated"), top_label = "T", ncol = bad), "ncol")
  for (arg in c("top_label", "right_label")) {
    args <- list(plot = quote(stop("plot evaluated")))
    args[[arg]] <- matrix("T")
    expect_error(do.call(fmt_strip2, args), arg)
  }
})

test_that("replacement headers retain original facet specific scales", {
  skip_if_not_installed("ggh4x")
  d <- data.frame(x = 1:4, y = 1:4, g = "all")
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(~g, scales = "free")
  for (formula in c(FALSE, TRUE)) {
    x <- if (formula) list(g == "all" ~ ggplot2::scale_x_log10(limits = c(1, 10))) else
      list(ggplot2::scale_x_log10(limits = c(1, 10)))
    y <- if (formula) list(g == "all" ~ ggplot2::scale_y_reverse(limits = c(10, 0))) else
      list(ggplot2::scale_y_reverse(limits = c(10, 0)))
    native <- p + ggh4x::facetted_pos_scales(x = x, y = y) + ggplot2::coord_flip()
    replacement <- fmt_strip2(native, top_label = "Header", right_label = "Side")
    want <- ggplot2::ggplot_build(native)
    got <- ggplot2::ggplot_build(replacement)
    expect_equal(got$data, want$data)
    for (axis in c("panel_scales_x", "panel_scales_y")) {
      expect_identical(got$layout[[axis]][[1L]]$get_limits(),
                       want$layout[[axis]][[1L]]$get_limits())
    }
    expect_s3_class(ggplot2::ggplotGrob(replacement), "gtable")
  }
})

test_that("facet-free strip removal returns the original layout", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  combined <- (p | patchwork::plot_spacer()) / (p | p)
  combined <- combined + patchwork::plot_annotation(title = "Original")
  local_mocked_bindings(.from_plot_list = function(...) stop("rebuilt the strip layout"), .package = "UtilsR")
  expect_identical(fmt_strip(combined, strip = FALSE), combined)
  expect_identical(fmt_strip(list(first = p, second = combined), strip = FALSE),
    list(first = p, second = combined))
  expect_error(fmt_strip(patchwork::wrap_elements(p), strip = FALSE), "wrap_elements")
})

test_that("patchwork restoration replaces only changed children", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  combined <- patchwork::wrap_plots(p, patchwork::plot_spacer(), p, p, ncol = 2L)
  combined <- combined + patchwork::plot_annotation(title = "Original")
  info <- .to_plot_list(combined)
  plots <- info$plots
  plots[[3L]] <- plots[[3L]] + ggplot2::labs(title = "Changed")
  fn <- .from_plot_list
  env <- new.env(parent = environment(fn))
  replacements <- 0L
  env[["[[<-"]] <- function(x, i, value) {
    if (inherits(x, "patchwork")) replacements <<- replacements + 1L
    base::`[[<-`(x, i, value = value)
  }
  environment(fn) <- env
  result <- fn(plots, info$is_patchwork, info$is_single, pw_orig = info$pw_orig)
  expect_identical(replacements, 1L)
  expect_identical(result[[1L]], combined[[1L]])
  expect_identical(result[[2L]], combined[[2L]])
  expect_identical(result[[3L]]$labels$title, "Changed")
  expect_identical(result$patches$annotation$title, "Original")
})

test_that("filled strip borders reuse the global theme across plots", {
  skip_if_not_installed("ggh4x")
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(ggplot2::vars(cyl))
  reference <- fmt_strip(list(p, p), label_fill = "pink")
  getter <- ggplot2::theme_get
  calls <- 0L
  local_mocked_bindings(theme_get = function() {
    calls <<- calls + 1L
    getter()
  }, .package = "ggplot2")
  result <- fmt_strip(list(p, p), label_fill = "pink")
  expect_identical(calls, 1L)
  for (i in seq_along(result)) {
    expect_identical(lapply(.fmt_strip_text(result[[i]], "rect"), `[[`, "gp"),
                     lapply(.fmt_strip_text(reference[[i]], "rect"), `[[`, "gp"))
  }
})

test_that("strip grids calculate each axis offset once", {
  skip_if_not_installed("ggh4x")
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  grid <- rep(list(p), 24L)
  args <- list(plot = grid, top_label = "tag", ncol = 1L, top_right_fill = NULL)
  expected <- do.call(fmt_strip2, args)
  fn <- fmt_strip2
  env <- new.env(parent = environment(fn))
  env$sum <- function(..., na.rm = FALSE) {
    args <- list(...)
    if (length(args) == 1L && length(args[[1L]]) %in% 10:23 && all(args[[1L]] == 1L))
      stop("rescanned a prefix of strip rows")
    base::sum(..., na.rm = na.rm)
  }
  environment(fn) <- env
  out <- do.call(fn, args)
  expect_length(out, 24L)
  expect_identical(lapply(out, function(p) p$facet$params), lapply(expected, function(p) p$facet$params))
})

test_that("partially relabelled strips retain other plotmath expressions", {
  d <- data.frame(x = 1:4, y = 4:1, g = rep(c("alpha", "beta^2"), each = 2L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(ggplot2::vars(g), labeller = ggplot2::label_parsed)
  actual <- fmt_strip(p, label = c(alpha = "First"))
  labels <- function(p) lapply(.fmt_strip_text(p), function(g) {
    value <- g$label
    if (is.expression(value)) value[[1L]] else value
  })
  expect_identical(labels(actual), list("First", quote(beta^2)))
  expect_identical(labels(p), list(quote(alpha), quote(beta^2)))
})

test_that("strip restoration works for S3 and S7 theme elements", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point() +
    ggplot2::theme(strip.text = ggplot2::element_blank())
  fn <- fmt_strip2
  env <- new.env(parent = environment(fn))
  env[["@<-"]] <- function(...) stop("used S4 slot assignment for a strip element")
  environment(fn) <- env
  out <- fn(p, top_label = "Title", top_right_fill = NULL)
  expect_identical(.fmt_strip_text(out)[[1L]]$label, "Title")
})

test_that("grid strip restoration writes each changed child once", {
  skip_if_not_installed("ggh4x")
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) + ggplot2::geom_point()
  row <- function() patchwork::wrap_plots(rep(list(p), 4L), nrow = 1L)
  block <- function() patchwork::wrap_plots(list(row(), row()), ncol = 1L)
  input <- patchwork::wrap_plots(list(block(), block()), nrow = 1L)
  root_calls <- 0L
  visit <- .map_plot_leaves
  testthat::local_mocked_bindings(
    .map_plot_leaves = function(plot, fun, wrapped = NULL, read_only = FALSE) {
      if (identical(plot, input)) root_calls <<- root_calls + 1L
      visit(plot, fun, wrapped, read_only = read_only)
    }, .package = "UtilsR")
  out <- fmt_strip2(input, top_label = "Top", right_label = "Right", top_right_fill = NULL)
  expect_identical(root_calls, 1L)
  expect_equal(out$patches$layout, input$patches$layout)
})

test_that("strip formatting retains inherited rich text facet labels", {
  skip_if_not_installed("ggtext")
  skip_if_not_installed("ggh4x")
  d <- data.frame(x = 1:4, y = 4:1, g = "A")
  base <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  facets <- list(ggplot2::facet_wrap(ggplot2::vars(g)),
    ggh4x::facet_wrap2(ggplot2::vars(g), strip = ggh4x::strip_themed(
      background_x = ggh4x::elem_list_rect(fill = "orange"))))
  for (facet in facets) for (field in c("strip.text", "strip.text.x", "strip.text.x.top")) {
    style <- do.call(ggplot2::theme, stats::setNames(list(ggtext::element_markdown()), field))
    q <- fmt_strip(base + facet + style, label = "<b>Rich</b>", label_color = "purple")
    expect_length(.fmt_strip_text(q, "richtext_grob"), 1L)
    expect_s3_class(q$theme$strip.text.x.top, "element_markdown")
    expect_identical(q$theme$strip.text.x.top$colour, "purple")
  }
})

test_that("grid headers retain inherited rich text on both strip sides", {
  skip_if_not_installed("ggtext")
  skip_if_not_installed("ggh4x")
  d <- data.frame(x = 1:4, y = 4:1, g = "A")
  base <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::theme(strip.text.x = ggtext::element_markdown(),
      strip.text.y = ggtext::element_markdown())
  for (facet in list(ggplot2::facet_wrap(ggplot2::vars(g)),
      ggh4x::facet_wrap2(ggplot2::vars(g), strip = ggh4x::strip_themed(
        background_x = ggh4x::elem_list_rect(fill = "orange"))))) {
    p <- base + facet
    q <- fmt_strip2(p, top_label = "<b>Header</b>", right_label = "<i>Side</i>",
      top_right_fill = NULL, label_color = "navy")
    expect_length(.fmt_strip_text(q, "richtext_grob"), 2L)
    expect_identical(q$theme$strip.text.x.top$colour, "navy")
    expect_identical(q$theme$strip.text.y.right$colour, "navy")
  }
})

test_that("themed facet strips retain rich text while recolouring", {
  d <- data.frame(x = 1:4, y = 1:4, g = rep(c("**A**", "**B**"), each = 2))
  strip <- ggh4x::strip_themed(text_x = list(ggplot2::element_text()))
  strip$given_elements$text_x <- list(ggtext::element_markdown(colour = "blue"))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggh4x::facet_wrap2(ggplot2::vars(g), strip = strip)
  result <- fmt_strip(p, label_color = "red")
  element <- result$facet$strip$given_elements$text_x[[1L]]
  expect_s3_class(element, "element_markdown")
  expect_identical(element$colour, "red")
  expect_no_error(ggplot2::ggplotGrob(result))
})

test_that("rectangular strip grids reuse equal HCL mother ramps", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  args <- list(plot = rep(list(p), 6), top_label = letters[1:3], right_label = LETTERS[1:2],
    ncol = 3, top_right_fill = "Blues 3")
  expected <- do.call(fmt_strip2, args)
  calls <- 0L
  original <- colorspace::sequential_hcl
  local_mocked_bindings(sequential_hcl = function(...) {
    calls <<- calls + 1L
    original(...)
  }, .package = "colorspace")
  result <- do.call(fmt_strip2, args)
  expect_equal(calls, 1L)
  for (i in seq_along(result)) expect_identical(result[[i]]$facet$strip$given_elements,
    expected[[i]]$facet$strip$given_elements)
})

test_that("unique facet keys use their positional strip labels directly", {
  fn <- .fmt_strip_labeller
  env <- new.env(parent = environment(fn))
  env$match <- function(x, table, ...) {
    if (identical(x, table)) stop("matched facet keys already in position")
    base::match(x, table, ...)
  }
  environment(fn) <- env
  labels <- c("Third", "First", "Second")
  labeller <- fn(ggplot2::label_value, "f", labels)
  vals <- data.frame(f = c("c", "a", "b"))
  expect_identical(unname(labeller(vals)[[1L]]), labels)
  expect_identical(unname(labeller(vals[c(1, 2, 2, 3), , drop = FALSE])[[1L]]),
    labels[c(1L, 2L, 2L, 3L)])
})

test_that("plain strip replacements reuse their complete label order", {
  fn <- .fmt_strip_labeller
  environment(fn) <- list2env(list("unique" = function(x, ...) {
    if (identical(x, c("a", "b"))) stop("unnecessary unique in .fmt_strip_labeller")
    base::unique(x, ...)
  }), parent = environment(fn))
  lookup <- fn(ggplot2::label_value, "facet", c("A", "B"))
  expect_identical(lookup(data.frame(facet = c("a", "b"))), list(facet = c("A", "B")))
  expect_identical(lookup(data.frame(facet = c("a", "b", "a"))), list(facet = c("A", "B", "A")))
})

test_that("Partial strip labels keep cross-variable text", {
  df <- data.frame(x = 1:2, y = 2:1, a = c("A", "B"), b = c("X", "Y"))
  label <- function(data) list(paste(data[["a"]], data[["b"]], sep = "-"),
                               paste0("tag ", data[["b"]]))
  p <- ggplot2::ggplot(df, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(ggplot2::vars(a, b), labeller = label)
  changed <- fmt_strip(p, label = c(A = "one"))
  expect_identical(changed$facet$params$labeller(df[c("a", "b")]),
                   list(c("one", "B-Y"), c("tag X", "tag Y")))
  expect_s3_class(ggplot2::ggplotGrob(changed), "gtable")
})

test_that("Exact named strip replacements reuse the supplied label sequence", {
  d <- data.frame(f = letters[1:4])
  labels <- c(a = "first", b = NA, c = "third", d = "fourth")
  f <- .fmt_strip_labeller
  environment(f) <- list2env(list(setdiff = function(x, y, ...) {
    if (identical(substitute(x), quote(names(replacement))) && identical(x, y))
      stop("compared already aligned strip label keys")
    base::setdiff(x, y, ...)
  }), parent = environment(f))
  apply_labels <- function(fn) fn(ggplot2::label_value, "f", labels)(d)
  expect_identical(apply_labels(f), apply_labels(.fmt_strip_labeller))
  expect_identical(apply_labels(f)$f, c("first", "b", "third", "fourth"))
})

test_that("Nested strip grid placement avoids repeated child indexing", {
  p <- ggplot2::ggplot(data.frame(x = 1:4), ggplot2::aes(x, x)) + ggplot2::geom_point()
  nested <- (p | p) / (p | p)
  f <- fmt_strip2
  environment(f) <- list2env(list(lapply = function(X, FUN, ...) {
    if (identical(substitute(X), quote(seq_along(p)))) stop("indexed children again for strip layout")
    base::lapply(X, FUN, ...)
  }), parent = environment(f))
  draw <- function(fn) lapply(.to_plot_list(fn(nested, c("L", "R"), c("A", "B"), ncol = 2),
    recurse = TRUE)$plots, function(p) vapply(.fmt_strip_text(p), `[[`, character(1), "label"))
  expect_identical(draw(f), draw(fmt_strip2))
})

test_that("Top-only strip labels need no per-row right edge calculation", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  pw <- patchwork::wrap_plots(p, p, p, p, ncol = 2)
  draw <- function() fmt_strip2(pw, top_label = c("Left", "Right"), ncol = 2)
  want <- patchwork::patchworkGrob(draw())$layout
  ave <- stats::ave
  testthat::local_mocked_bindings(ave = function(x, ...) {
    if (identical(substitute(x), quote(grid_cols))) stop("calculated right edges for top-only strips")
    ave(x, ...)
  }, .package = "stats")
  expect_identical(patchwork::patchworkGrob(draw())$layout, want)
})

test_that("Simple column-major strip grids reuse their known cell positions", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  pw <- patchwork::wrap_plots(rep(list(p), 6L), ncol = 2, byrow = FALSE)
  f <- fmt_strip2
  environment(f) <- list2env(list(lapply = function(X, FUN, ...) {
    if (identical(substitute(X), quote(seq_len(n))) && is.function(FUN) &&
        any(grepl("child_index", deparse(body(FUN)), fixed = TRUE)))
      stop("built child grids for ordinary strip cells")
    base::lapply(X, FUN, ...)
  }), parent = environment(f))
  draw <- function(fn) patchwork::patchworkGrob(fn(pw, c("L", "R"), LETTERS[1:3]))$layout
  expect_identical(draw(f), draw(fmt_strip2))
})

test_that("Repeated named facet strip keys retain the same label vector", {
  n <- 1800L
  make <- .fmt_strip_labeller
  environment(make) <- list2env(list(setdiff = function(x, y, ...) {
    if (identical(substitute(y), quote(keys)) && length(y) >= 1024L)
      stop("compared every repeated strip key to replacement names")
    base::setdiff(x, y, ...)
  }), parent = environment(make))
  label <- make(ggplot2::label_value, "key", c(alpha = "Updated"))
  expect_identical(label(data.frame(key = rep("alpha", n))), list(key = rep("Updated", n)))
  expect_warning(actual <- label(data.frame(key = rep("other", n))), "match no level")
  expect_identical(actual, list(key = rep("other", n)))
})

test_that("Strip grid margins reuse the resolved left and right theme elements", {
  skip_if_not_installed("ggh4x")
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point() +
    ggplot2::theme(strip.text.x.top = ggplot2::element_text(size = 16),
                   strip.text.y.right = ggplot2::element_text(size = 18))
  pw <- patchwork::wrap_plots(p, p, ncol = 2L)
  run <- function() fmt_strip2(pw, c("Top A", "Top B"), "right")
  expected <- run()
  size <- .strip_text_size
  n <- 0L
  testthat::local_mocked_bindings(.strip_text_size = function(plot, side, element) {
    if (missing(element)) stop("recalculated a previously resolved strip header size")
    n <<- n + 1L
    size(plot, side, element)
  }, .package = "UtilsR")
  actual <- run()
  expect_identical(n, 3L)
  expect_identical(lapply(as.list(actual), function(p) p$facet$strip$given_elements),
                   lapply(as.list(expected), function(p) p$facet$strip$given_elements))
})

test_that("Small flat strip grids skip nested row and column offsets", {
  p <- ggplot2::ggplot(iris, ggplot2::aes(Sepal.Width, Petal.Width)) + ggplot2::geom_point()
  flat <- patchwork::wrap_plots(p, p, ncol = 2L)
  original <- fmt_strip2
  f <- original
  environment(f) <- list2env(list(cumsum = function(x) {
    if (identical(substitute(x), quote(row_sizes))) stop("built nested strip offsets")
    base::cumsum(x)
  }), parent = environment(f))
  actual <- f(flat, top_label = c("First", "Second"))
  reference <- original(flat, top_label = c("First", "Second"))
  expect_identical(actual$patches$layout, reference$patches$layout)
  expect_identical(actual[[1L]]$labels, reference[[1L]]$labels)
  expect_identical(actual[[2L]]$labels, reference[[2L]]$labels)
})

test_that("Repeated named strip runs match their labels before expansion", {
  n <- 900L
  values <- data.frame(key = rep(c("a", "b", "a", "c"), each = n))
  labels <- c(a = "Alpha", b = "Beta", c = "Gamma")
  f <- .fmt_strip_labeller
  environment(f) <- list2env(list(setdiff = function(x, y, ...) {
    if (identical(substitute(y), quote(keys)) && length(y) >= 1024L)
      stop("looked up every repeated strip key")
    base::setdiff(x, y, ...)
  }), parent = environment(f))
  actual <- f(ggplot2::label_value, "key", labels)(values)
  expect_identical(actual, .fmt_strip_labeller(ggplot2::label_value, "key", labels)(values))
  expect_identical(actual$key, rep(c("Alpha", "Beta", "Alpha", "Gamma"), each = n))
})

test_that("Partial facet strip labels keep the original unselected combined captions", {
  data <- data.frame(a = rep(c("A", "B"), 2), b = rep(c("C", "D"), each = 2))
  attr(data, "facet") <- "grid"
  attr(data, "type") <- "rows"
  base <- ggplot2::labeller(.rows = ggplot2::label_both, .multi_line = FALSE)
  updated <- .fmt_strip_labeller(base, "a", c(A = "New"))
  before <- base(data)[[1L]]
  after <- updated(data)[[1L]]
  expect_identical(after[c(2L, 4L)], before[c(2L, 4L)])
  expect_true(all(startsWith(after[c(1L, 3L)], "New")))
})

test_that("Unfaceted strip fills fetch the active border theme once", {
  skip_if_not_installed("ggh4x")
  p <- ggplot2::ggplot(mtcars[1:4, ], ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  plots <- rep(list(p), 4L)
  style <- function(x) x$facet$strip$given_elements$background_x
  expected <- lapply(fmt_strip(plots, label_fill = "pink"), style)
  getter <- ggplot2::theme_get
  border_lookups <- 0L
  local_mocked_bindings(theme_get = function() {
    if (any(vapply(sys.calls(), function(call) {
      identical(call[[1L]], quote(border_colour))
    }, logical(1L)))) border_lookups <<- border_lookups + 1L
    getter()
  }, .package = "ggplot2")
  result <- fmt_strip(plots, label_fill = "pink")
  expect_identical(border_lookups, 1L)
  expect_identical(lapply(result, style), expected)
})

test_that("A new single-panel strip inherits rich text without replacing its class", {
  skip_if_not_installed("ggh4x")
  skip_if_not_installed("ggtext")
  p <- ggplot2::ggplot(mtcars[1:2, ], ggplot2::aes(wt, mpg)) + ggplot2::geom_point() +
    ggplot2::theme(strip.text.x.top = ggtext::element_markdown(size = 20, colour = "brown"))
  q <- fmt_strip(p, "<b>New strip</b>", label_color = "purple", label_fill = "white")
  expected <- p + ggplot2::facet_wrap(ggplot2::vars(cyl))
  expected <- fmt_strip(expected, "<b>New strip</b>", label_color = "purple", label_fill = "white")
  rich <- function(g) {
    if (inherits(g, "richtext_grob")) return(list(g))
    unlist(lapply(c(g$grobs, as.list(g$children)), rich), recursive = FALSE)
  }
  actual <- rich(ggplot2::ggplotGrob(q))
  expect_length(actual, 1L)
  expect_length(rich(ggplot2::ggplotGrob(expected)), 1L)
  expect_s3_class(q$theme$strip.text.x.top, "element_markdown")
  expect_identical(q$theme$strip.text.x.top$colour, "purple")
})

test_that("Two strip headers use one prepared theme for their text elements", {
  skip_if_not_installed("ggh4x")
  p <- ggplot2::ggplot(mtcars[1:3, ], ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  f <- fmt_strip2
  merges <- 0L
  environment(f) <- list2env(list(`+` = function(e1, e2) {
    if (identical(substitute(e1), quote(base_theme)) &&
        identical(substitute(e2), quote(p$theme))) merges <<- merges + 1L
    base::`+`(e1, e2)
  }), parent = environment(f))
  expected <- fmt_strip2(p, top_label = "Top", right_label = "Right", top_right_fill = NULL)
  result <- f(p, top_label = "Top", right_label = "Right", top_right_fill = NULL)
  expect_identical(result$facet$params$rows, expected$facet$params$rows)
  expect_identical(result$facet$strip$given_elements, expected$facet$strip$given_elements)
  expect_identical(merges, 1L)
})

test_that("Consecutive same-colour headers reuse the contrast result", {
  skip_if_not_installed("ggh4x")
  p <- ggplot2::ggplot(mtcars[1:3, ], ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  plots <- rep(list(p), 6L)
  paint <- "#15456C"
  reference <- fmt_strip2(plots, top_label = "Label", top_fill = paint, top_right_fill = NULL,
                          ncol = 6L, label_color = "auto")
  convert <- grDevices::col2rgb
  renders <- 0L
  local_mocked_bindings(col2rgb = function(col, ...) {
    if (identical(substitute(col), quote(fill)) && identical(col, paint)) renders <<- renders + 1L
    convert(col, ...)
  }, .package = "grDevices")
  result <- fmt_strip2(plots, top_label = "Label", top_fill = paint, top_right_fill = NULL,
                       ncol = 6L, label_color = "auto")
  style <- function(p) p$facet$strip$given_elements$text_x
  expect_identical(lapply(result, style), lapply(reference, style))
  expect_identical(renders, 1L)
})

test_that("Fully supplied strip captions and fills reuse their vectors", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) + ggplot2::geom_point()
  grid <- patchwork::wrap_plots(p, p, p, p, ncol = 2L)
  f <- fmt_strip2
  environment(f) <- list2env(list(rep_len = function(x, length.out) {
    if (length(x) == length.out && is.null(attributes(x)) &&
        deparse(substitute(x)) %in% c("top_label", "right_label", "top_fill", "right_fill")) {
      stop("performed redundant work")
    }
    base::rep_len(x, length.out)
  }), parent = environment(f))
  draw <- function(fn) {
    out <- fn(grid, top_label = c("Left", "Right"), right_label = c("Upper", "Lower"),
              top_fill = c("red", "blue"), right_fill = c("ivory", "wheat"), top_right_fill = NULL)
    vapply(.fmt_strip_text(out), function(label) label$label, character(1L))
  }
  expect_identical(draw(f), draw(fmt_strip2))
})
