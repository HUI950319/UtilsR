test_that("fmt_text without requested edits retains exact nested containers", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  nested <- list(a = patchwork::wrap_plots(p, p + p), b = patchwork::plot_spacer())
  expect_identical(fmt_text(nested), nested)
  expect_error(fmt_text(nested, axis_titles = "invalid"), "axis_titles")
  expect_error(fmt_text(list(p, 1)), "ggplot")
})

test_that("fmt_text() collects identical axis titles of a patchwork by default", {
  skip_if_not_installed("patchwork")
  d <- data.frame(x = 1:3, y = c(2, 1, 3))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  pw <- patchwork::wrap_plots(p, p, p, p, ncol = 2)

  out <- fmt_text(pw, xlab = "Days", ylab = "Survival")
  expect_identical(out$patches$layout$axis_titles, "collect")
  expect_identical(out$patches$plots[[1]]$labels$y, "Survival")

  # Partial collection and opting out
  out_y <- fmt_text(pw, ylab = "Survival", axis_titles = "collect_y")
  expect_identical(out_y$patches$layout$axis_titles, "collect_y")
  kept <- patchwork::wrap_plots(p, p, ncol = 2) +
    patchwork::plot_layout(axis_titles = "keep")
  expect_identical(
    fmt_text(kept, ylab = "Survival", axis_titles = NULL)$patches$layout$axis_titles,
    "keep"
  )
})

test_that("fmt_text() axis_titles leaves single plots and lists unchanged", {
  d <- data.frame(x = 1:3, y = c(2, 1, 3))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()

  single <- fmt_text(p, ylab = "Survival")
  expect_s3_class(single, "ggplot")
  expect_false(inherits(single, "patchwork"))
  expect_identical(single$labels$y, "Survival")

  lst <- fmt_text(list(p, p), ylab = c("A", "B"))
  expect_type(lst, "list")
  expect_identical(lst[[2]]$labels$y, "B")
})

text_test_count <- function(x, label) {
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off())
  g <- if (inherits(x, "patchwork")) patchwork::patchworkGrob(x) else ggplot2::ggplotGrob(x)
  count <- 0L
  walk <- function(grob) {
    if (inherits(grob, "text") && identical(as.character(grob$label), label)) count <<- count + 1L
    for (child in c(grob$grobs, grob$children)) walk(child)
  }
  walk(g)
  count
}

test_that("fmt_text() formats nested data plots and skips spacers and inset tags", {
  skip_if_not_installed("patchwork")
  d <- data.frame(x = 1:3, y = c(2, 1, 3))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  leaf_titles <- function(x) {
    titles <- character()
    invisible(.map_plot_leaves(x, function(leaf) {
      titles <<- c(titles, leaf$labels$title %||% NA_character_)
      leaf
    }))
    titles
  }

  nested <- fmt_text((p | p) / p, title = c("A", "B", "C"), title_size = 20)
  expect_identical(leaf_titles(nested), c("A", "B", "C"))
  expect_identical(nested[[1]][[1]]$theme$plot.title$size, 20)

  spaced <- fmt_text(p + patchwork::plot_spacer() + p, title = c("A", "B"))
  expect_null(spaced[[2]]$labels$title)
  expect_identical(leaf_titles(spaced), c("A", "B"))

  # Outside fmt_tag() labels are insets: the title goes to the data plot once.
  tagged <- fmt_text(fmt_tag(p, "Z", label_position = "tl-out"), title = "Main")
  expect_identical(text_test_count(tagged, "Main"), 1L)
  listed <- fmt_text(fmt_tag(list(p, p), label_position = "tl-out"),
                     title = c("One", "Two"))
  expect_identical(c(text_test_count(listed[[1]], "One"),
                     text_test_count(listed[[2]], "Two")), c(1L, 1L))
})

test_that("fmt_text() legend_title keeps guide types and settings", {
  d <- data.frame(x = 1:4, y = c(2, 1, 3, 4), g = c("a", "b", "a", "b"), z = 1:4)
  built_guides <- function(p) ggplot2::ggplot_build(p)$plot$guides

  continuous <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = z)) + ggplot2::geom_point()
  expect_silent(guides <- built_guides(fmt_text(continuous, legend_title = "Z")))
  expect_s3_class(guides$guides[[1]], "GuideColourbar")
  expect_identical(guides$params[[1]]$title, "Z")

  styled <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = g)) + ggplot2::geom_point() +
    ggplot2::guides(colour = ggplot2::guide_legend(ncol = 2, reverse = TRUE))
  params <- built_guides(fmt_text(styled, legend_title = "G"))$params[[1]]
  expect_identical(params[c("title", "ncol", "reverse")],
                   list(title = "G", ncol = 2, reverse = TRUE))
  params <- built_guides(fmt_text(fmt_legend(styled, nrow = 1), legend_title = "G"))$params[[1]]
  expect_identical(params$nrow, 1)

  width <- ggplot2::ggplot(d, ggplot2::aes(x, y, linewidth = z)) + ggplot2::geom_line()
  expect_identical(built_guides(fmt_text(width, legend_title = "W"))$params[[1]]$title, "W")

  per_plot <- fmt_text(list(styled, styled), legend_title = c("", "Second"))
  expect_identical(text_test_count(per_plot[[1]], "g"), 0L)
  expect_identical(built_guides(per_plot[[2]])$params[[1]]$title, "Second")
})

test_that("fmt_text() styles rich text elements in place", {
  skip_if_not_installed("ggtext")
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  d <- data.frame(x = 1:3, y = c(2, 1, 3))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::labs(title = "**Bold** title")

  rich <- p + ggplot2::theme(plot.title = ggtext::element_markdown(colour = "red"))
  out <- fmt_text(rich, title_size = 20)
  expect_s3_class(out$theme$plot.title, "element_markdown")
  expect_identical(out$theme$plot.title$size, 20)
  expect_identical(out$theme$plot.title$colour, "red")
  expect_no_error(ggplot2::ggplotGrob(out))

  old <- ggplot2::theme_set(ggplot2::theme_grey() +
                              ggplot2::theme(axis.title = ggtext::element_markdown()))
  on.exit(ggplot2::theme_set(old), add = TRUE)
  out <- fmt_text(p, axis_title_size = 14)
  expect_s3_class(out$theme$axis.title, "element_markdown")
  expect_no_error(ggplot2::ggplotGrob(out))
})

test_that("fmt_text() axis title styles reach sides that set them", {
  d <- data.frame(x = 1:3, y = c(2, 1, 3))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::theme(axis.title.x = ggplot2::element_text(size = 8, colour = "grey40"),
                   axis.title.y.right = ggplot2::element_blank())
  out <- fmt_text(p, axis_title_size = 20, axis_title_face = "bold")
  th <- ggplot2::theme_get() + out$theme
  x <- ggplot2::calc_element("axis.title.x.bottom", th)
  expect_identical(list(x$size, x$face, x$colour), list(20, "bold", "grey40"))
  y <- ggplot2::calc_element("axis.title.y.left", th)
  expect_identical(list(y$size, y$face), list(20, "bold"))
  expect_s3_class(out$theme$axis.title.y.right, "element_blank")
})

test_that("fmt_text() removes labels given as empty strings", {
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  d <- data.frame(x = 1:3, y = c(2, 1, 3))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::labs(title = "Title", subtitle = "Sub", caption = "Cap", x = "X", y = "Y")
  g <- ggplot2::ggplotGrob(fmt_text(p, title = "", subtitle = "", caption = "",
                                    xlab = "", ylab = ""))
  size <- function(name, along = c("height", "width")) {
    if (match.arg(along) == "height") {
      grid::convertHeight(g$heights[g$layout$t[g$layout$name == name]], "mm", valueOnly = TRUE)
    } else {
      grid::convertWidth(g$widths[g$layout$l[g$layout$name == name]], "mm", valueOnly = TRUE)
    }
  }
  expect_equal(vapply(c("title", "subtitle", "caption", "xlab-b"), size, numeric(1)),
               c(title = 0, subtitle = 0, caption = 0, `xlab-b` = 0))
  expect_equal(size("ylab-l", "width"), 0)
})

test_that("fmt_text() changes axis_titles only when an axis title is set", {
  skip_if_not_installed("patchwork")
  d <- data.frame(x = 1:3, y = c(2, 1, 3))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  pw <- patchwork::wrap_plots(p, p)
  styled <- fmt_text(pw, title = "T", title_size = 14)
  expect_identical(styled$patches$layout$axis_titles, pw$patches$layout$axis_titles)
  kept <- pw + patchwork::plot_layout(axis_titles = "keep")
  expect_identical(fmt_text(kept, caption = "C")$patches$layout$axis_titles, "keep")
  expect_identical(fmt_text(pw, ylab = "Y")$patches$layout$axis_titles, "collect")
  expect_error(fmt_text(pw, title_size = 14, axis_titles = "colect"), "axis_titles")
})

test_that("plot text styles diagnose invalid sizes before inspecting plots", {
  for (arg in c("title_size", "subtitle_size", "caption_size", "axis_title_size", "title_hjust"))
    for (bad in list(NA_real_, Inf, matrix(1), structure(1, class = "encoded_number"))) {
      args <- list(plot = quote(stop("plot evaluated")))
      args[[arg]] <- bad
      expect_error(do.call("fmt_text", args), arg)
    }
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  expect_s3_class(ggplot2::ggplotGrob(fmt_text(p, title = "Title", title_size = ggplot2::rel(1.2))), "gtable")
})

test_that("shared text options reject table and array containers", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  expect_error(UtilsR:::.apply_fmt_text(p, data.frame(title = "Title")), "fmt_text")
  config <- structure(list("Title"), dim = c(1L, 1L), names = "title")
  expect_error(UtilsR:::.apply_fmt_text(p, config), "fmt_text")
  expect_identical(UtilsR:::.apply_fmt_text(p, list(title = "Title"))$labels$title, "Title")
})

test_that("text styles reject arrays and invalid colours before evaluating plots", {
  for (prefix in c("title", "subtitle", "caption", "axis_title")) {
    for (field in c("face", "color")) {
      arg <- paste0(prefix, "_", field)
      value <- if (field == "face") "bold" else "red"
      args <- c(list(plot = quote(stop("plot evaluated"))), stats::setNames(list(matrix(value)), arg))
      expect_error(do.call("fmt_text", args), arg)
    }
    arg <- paste0(prefix, "_color")
    args <- c(list(plot = quote(stop("plot evaluated"))), stats::setNames(list("invalid-colour"), arg))
    expect_error(do.call("fmt_text", args), arg)
  }
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  q <- fmt_text(p, title = "Title", title_face = 2, title_color = 1, title_size = ggplot2::rel(.9))
  expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
})

test_that("plot text factor colours draw their labels", {
  p <- ggplot2::ggplot(data.frame(x = 1:2), ggplot2::aes(x, x)) + ggplot2::geom_point()
  color <- factor("red", levels = c("blue", "red"))
  fields <- c(title_color = "plot.title", subtitle_color = "plot.subtitle", caption_color = "plot.caption", axis_title_color = "axis.title")
  for (arg in names(fields)) {
    plot <- do.call(fmt_text, c(list(plot = p), stats::setNames(list(color), arg)))
    expect_identical(plot$theme[[fields[[arg]]]]$colour, "red")
  }
  expect_identical(fmt_text(p, title_color = 1)$theme$plot.title$colour, 1)
  skip_if_not_installed("ragg")
  draw <- function(color) {
    capture <- ragg::agg_capture(width = 180, height = 100, units = "px", background = "white")
    on.exit(grDevices::dev.off())
    grid::grid.draw(ggplot2::ggplotGrob(fmt_text(p, title = "Header", title_color = color)))
    capture()
  }
  expect_equal(sum(draw(color) != draw("red")), 0L)
})

test_that("plot text broadcasts expressions as plotmath labels", {
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 2:4), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  titles <- expression(alpha^2, beta + gamma)
  plots <- fmt_text(list(p, p), title = titles, xlab = expression(sqrt(theta)))
  label <- function(plot, name) {
    gt <- ggplot2::ggplotGrob(plot)
    gt$grobs[[match(name, gt$layout$name)]]$children[[1L]]$label
  }
  for (i in seq_along(plots)) {
    expected <- p + ggplot2::labs(title = titles[i], x = expression(sqrt(theta)))
    expect_identical(label(plots[[i]], "title"), label(expected, "title"))
    expect_identical(label(plots[[i]], "xlab-b"), label(expected, "xlab-b"))
  }
})

test_that("quoted mathematical labels remain values through plot text adapters", {
  plot <- ggplot2::ggplot(data.frame(x = 1:3, y = 2:4, g = letters[1:3]),
                          ggplot2::aes(x, y, colour = g)) +
    ggplot2::geom_point() + ggplot2::scale_colour_manual(values = c("red", "blue", "black"))
  label <- quote(alpha + beta)
  titles <- list(quote(alpha), label)
  plots <- fmt_text(list(plot, plot), xlab = label, title = titles, colour = label)
  for (i in seq_along(plots)) {
    expect_identical(plots[[i]]$labels$title, titles[[i]])
    expect_identical(plots[[i]]$labels$x, label)
    expect_identical(plots[[i]]$labels$colour, label)
    expect_s3_class(ggplot2::ggplotGrob(plots[[i]]), "gtable")
  }

  adapted <- UtilsR:::.apply_fmt_text(plot, list(title = label, legend_title = label))
  expect_identical(adapted$labels$title, label)
  expect_identical(adapted$scales$get_scales("colour")$name, label)
  expect_s3_class(ggplot2::ggplotGrob(adapted), "gtable")
})

test_that("empty text formatting avoids walking plot leaves", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  layout <- (p | p) / (p | patchwork::plot_spacer())
  local_mocked_bindings(.map_plot_leaves = function(...) stop("visited an unchanged text leaf"),
    .package = "UtilsR")
  expect_identical(fmt_text(layout), layout)
  expect_error(fmt_text(layout, axis_titles = "invalid"), "axis_titles")
  expect_error(fmt_text(list(layout, 1)), "All elements")
})

test_that("label-only formatting does not inspect text themes", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  local_mocked_bindings(theme_get = function() stop("inspected themes for labels alone"),
                        get_element_tree = function() stop("inspected themes for labels alone"),
                        .package = "ggplot2")
  out <- fmt_text(p, title = "New title", xlab = "New axis")
  expect_identical(out$labels$title, "New title")
  expect_identical(out$labels$x, "New axis")
  expect_identical(out$theme, p$theme)
})

test_that("clearing legend text removes guide local titles", {
  p <- ggplot2::ggplot(data.frame(x = 1:4, g = rep(c("one", "two"), 2L)),
                       ggplot2::aes(x, x, colour = g)) + ggplot2::geom_point() +
    ggplot2::guides(colour = ggplot2::guide_legend(title = "Hidden title",
      theme = ggplot2::theme(legend.title = ggplot2::element_text(colour = "red",
        inherit.blank = FALSE))))
  out <- fmt_text(p, legend_title = "")
  expect_equal(text_test_count(out, "Hidden title"), 0L)
  expect_equal(text_test_count(p, "Hidden title"), 1L)
})

test_that("text formatting reuses equal adjacent theme styles", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  expected <- fmt_text(p, title_size = 20, axis_title_color = "red")
  calls <- 0L
  original <- ggplot2::theme
  local_mocked_bindings(theme = function(...) { calls <<- calls + 1L; original(...) },
    .package = "ggplot2")
  result <- fmt_text(rep(list(p), 16), title_size = 20, axis_title_color = "red")
  expect_equal(calls, 1L)
  expect_true(all(vapply(result, function(x) identical(x$theme, expected$theme), logical(1))))
})

test_that("cleared legend text can be restored with its existing styling", {
  p <- ggplot2::ggplot(iris, ggplot2::aes(Sepal.Length, Sepal.Width, colour = Species)) +
    ggplot2::geom_point() +
    ggplot2::theme(legend.title = ggplot2::element_text(colour = "purple", face = "bold"))
  hidden <- fmt_text(p, legend_title = "")
  restored <- fmt_text(hidden, legend_title = "Restored group")
  expect_identical(text_test_count(hidden, "Species"), 0L)
  expect_identical(text_test_count(restored, "Restored group"), 1L)
  expect_identical(restored$theme$legend.title, p$theme$legend.title)
  expect_identical(text_test_count(p, "Species"), 1L)
})

test_that("omitted text labels are not recycled across plots", {
  p <- ggplot2::ggplot(iris, ggplot2::aes(Sepal.Length, Sepal.Width)) + ggplot2::geom_point()
  fn <- fmt_text
  environment(fn) <- list2env(list(rep = function(x, ...) {
    if (identical(x, list(NULL)) && identical(list(...), list(12L)))
      stop("replicated an omitted plot label")
    base::rep(x, ...)
  }), parent = environment(fn))
  plots <- rep(list(p), 12L)
  result <- fn(plots, title = c("First", "Second"))
  expect_identical(vapply(result, function(p) p$labels$title, character(1L)),
                   rep(c("First", "Second"), 6L))
  expect_true(all(vapply(result, function(g) identical(g$theme, p$theme), logical(1L))))
})

test_that("text formatting reuses matching label layers across successive plots", {
  calls <- 0L
  formatter <- fmt_text
  environment(formatter) <- list2env(list(do.call = function(what, args,
      quote = FALSE, envir = parent.frame()) {
    if (identical(what, ggplot2::labs)) calls <<- calls + 1L
    base::do.call(what, args, quote = quote, envir = envir)
  }), parent = environment(formatter))
  p <- ggplot2::ggplot()
  titles <- c(rep("First", 10L), rep("Second", 10L), rep("", 10L))
  out <- formatter(rep(list(p), length(titles)), title = titles,
                  ylab = quote(log(beta)))
  expect_identical(calls, 3L)
  expect_identical(lapply(out, function(plot) plot$labels$title),
                   c(as.list(titles[1:20]), rep(list(NULL),10L)))
  expect_true(all(vapply(out, function(plot) identical(plot$labels$y, quote(log(beta))), logical(1L))))
})

test_that("Matching explicit text labels need no new label layer", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) +
    ggplot2::geom_point() + ggplot2::labs(title = "Current", x = NULL)
  f <- fmt_text
  environment(f) <- list2env(list(do.call = function(what, args, ...) {
    if (identical(what, ggplot2::labs)) stop("rebuilt matching explicit label layer")
    base::do.call(what, args, ...)
  }), parent = environment(f))
  actual <- f(list(p, p), title = "Current", xlab = "", axis_titles = NULL)
  expect_identical(lapply(actual, function(plot) plot$labels), list(p$labels, p$labels))
  expect_identical(fmt_text(p, title = "New")$labels$title, "New")
})

test_that("Plain text elements are built once across differing plot themes", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  plots <- list(p + ggplot2::theme(plot.title = ggplot2::element_text(family = "sans")),
                p + ggplot2::theme(plot.title = ggplot2::element_text(family = "mono")))
  before <- fmt_text(plots, title_size = 17)
  calls <- 0L
  f <- ggplot2::element_text
  local_mocked_bindings(element_text = function(..., size = NULL) {
    if (identical(size, 17)) calls <<- calls + 1L
    f(..., size = size)
  }, .package = "ggplot2")
  after <- fmt_text(plots, title_size = 17)
  expect_identical(calls, 1L)
  expect_identical(lapply(after, function(x) x$theme), lapply(before, function(x) x$theme))
})

test_that("Equal text colours share colour validation", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg))
  call <- function() fmt_text(p, title_color = "steelblue", subtitle_color = "steelblue",
                              caption_color = "steelblue", axis_title_color = "steelblue")
  expected <- call()
  decode <- grDevices::col2rgb
  calls <- 0L
  local_mocked_bindings(col2rgb = function(col, ...) {
    if (identical(col, "steelblue")) calls <<- calls + 1L
    decode(col, ...)
  }, .package = "grDevices")
  expect_identical(call()$theme, expected$theme)
  expect_identical(calls, 1L)
  expect_error(fmt_text(p, title_color = "steelblue", caption_color = "invalid-colour-example"), "caption_color")
})

test_that("Changed plot labels skip the identical-label class check", {
  p <- ggplot2::ggplot(data.frame(x = 1:4), ggplot2::aes(x, x)) +
    ggplot2::geom_point() + ggplot2::labs(title = "old")
  f <- fmt_text
  environment(f) <- list2env(list(class = function(x) {
    if (identical(substitute(x), quote(p)) && inherits(x, "ggplot"))
      stop("classified a changed plot for the identical-label shortcut")
    base::class(x)
  }), parent = environment(f))
  result <- f(rep(list(p), 15L), title = "new")
  expect_identical(lapply(result, function(x) x[["labels"]]),
                   lapply(fmt_text(rep(list(p), 15L), title = "new"), function(x) x[["labels"]]))
})
