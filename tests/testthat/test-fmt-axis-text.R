axis_text_plot <- function() {
  ggplot2::ggplot(data.frame(category = factor(c("Alpha", "Beta", "Gamma")),
                              value = c(2, 4, 6)),
                   ggplot2::aes(category, value)) + ggplot2::geom_point() +
    ggplot2::scale_y_continuous(breaks = c(2, 4, 6),
                                labels = c("Low", "Mid", "High")) +
    ggplot2::theme_classic() + ggplot2::labs(x = NULL, y = NULL)
}

axis_text_grobs <- function(g) {
  result <- if (inherits(g, "text")) {
    data.frame(label = as.character(g$label),
               angle = rep_len(g$rot, length(g$label)),
               hjust = rep_len(g$hjust, length(g$label)),
               vjust = rep_len(g$vjust, length(g$label)),
               size = rep_len(g$gp$fontsize, length(g$label)),
               colour = rep_len(g$gp$col, length(g$label)))
  } else NULL
  children <- if (inherits(g, "gtable")) g$grobs else g$children
  do.call(rbind, c(list(result), lapply(children, axis_text_grobs)))
}

axis_text_labels <- function(p, labels = c("Alpha", "Beta", "Gamma")) {
  grob <- if (inherits(p, "patchwork")) {
    patchwork::patchworkGrob(p)
  } else ggplot2::ggplotGrob(p)
  result <- axis_text_grobs(grob)
  result[result$label %in% labels, , drop = FALSE]
}

test_that("axis text justification works without supplying a rotation", {
  p <- axis_text_plot()
  for (size in list(NULL, 15)) {
    q <- fmt_axisText(p, x_hjust = 0.2, x_vjust = 0.3,
                        y_hjust = 0.8, y_vjust = 0.9, size = size)
    x <- axis_text_labels(q)
    y <- axis_text_labels(q, c("Low", "Mid", "High"))
    expect_equal(x$hjust, rep(0.2, 3))
    expect_equal(x$vjust, rep(0.3, 3))
    expect_equal(y$hjust, rep(0.8, 3))
    expect_equal(y$vjust, rep(0.9, 3))
    expect_equal(c(x$angle, y$angle), rep(0, 6))
  }
  p <- p + ggplot2::theme(axis.text.x = ggplot2::element_text(angle = 30))
  expect_equal(axis_text_labels(fmt_axisText(p, x_hjust = 0.4))$angle, rep(30, 3))
})

test_that("axis text formatting visits nested data plots and retains containers", {
  p <- axis_text_plot()
  nested <- (p | p) / (p | p)
  annotated <- nested + patchwork::plot_annotation(title = "Keep", tag_levels = "A")
  freed <- patchwork::free(annotated, side = "l")
  for (input in list(annotated, freed, list(A = p | p, B = p | p))) {
    output <- fmt_axisText(input, x = 45)
    leaves <- .to_plot_list(output, recurse = TRUE)$plots
    expect_equal(vapply(leaves, function(z) axis_text_labels(z)$angle[1], numeric(1)),
                   rep(45, 4))
    plots <- if (is.list(output) && !inherits(output, "gg")) output else list(output)
    expect_equal(unlist(lapply(plots, function(z) axis_text_labels(z)$angle),
                          use.names = FALSE),
                   rep(45, 12))
    if (inherits(input, "patchwork")) {
      expect_identical(output$patches$layout, input$patches$layout)
      expect_identical(output$patches$annotation, input$patches$annotation)
      expect_identical(attr(output, "patchwork_free_settings"),
                         attr(input, "patchwork_free_settings"))
    } else expect_identical(names(output), names(input))
  }
})

test_that("axis text formatting preserves insets, spacers and frozen graphics", {
  p <- axis_text_plot()
  inset <- p + patchwork::inset_element(p, 0.6, 0.6, 1, 1)
  expect_equal(axis_text_labels(fmt_axisText(inset, x = 45))$angle,
                 c(rep(45, 3), rep(0, 3)))
  for (fixed in list(patchwork::plot_spacer(), patchwork::guide_area(),
                      patchwork::wrap_elements(full = p))) {
    input <- list(plot = p, fixed = fixed)
    output <- fmt_axisText(input, x = 45)
    expect_identical(output$fixed, fixed)
    expect_equal(axis_text_labels(output$plot)$angle, rep(45, 3))
  }
})

test_that("axis text formatting overrides styled sides and secondary axes", {
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = c(2, 4, 6)),
                         ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::scale_x_continuous(breaks = 1:3,
      labels = c("Alpha", "Beta", "Gamma"),
      sec.axis = ggplot2::dup_axis(labels = c("AlphaS", "BetaS", "GammaS"))) +
    ggplot2::scale_y_continuous(breaks = c(2, 4, 6),
      labels = c("Low", "Mid", "High"),
      sec.axis = ggplot2::dup_axis(labels = c("LowS", "MidS", "HighS"))) +
    ggplot2::theme_classic()
  names <- c("axis.text.x.bottom", "axis.text.x.top",
               "axis.text.y.left", "axis.text.y.right")
  element <- ggplot2::element_text(angle = 0, size = 9, colour = "red",
                                    margin = ggplot2::margin(3, 4, 5, 6))
  p <- p + do.call(ggplot2::theme, stats::setNames(rep(list(element), 4), names))
  q <- fmt_axisText(p, x = 45, y = -30, color = "blue", size = 16)
  x <- axis_text_labels(q, c("Alpha", "Beta", "Gamma", "AlphaS", "BetaS", "GammaS"))
  y <- axis_text_labels(q, c("Low", "Mid", "High", "LowS", "MidS", "HighS"))
  expect_equal(x$angle, rep(45, 6))
  expect_equal(y$angle, rep(-30, 6))
  expect_equal(c(x$colour, y$colour), rep("blue", 12))
  expect_equal(c(x$size, y$size), rep(16, 12))
  expect_identical(q$theme$axis.text.x.bottom$margin, element$margin)
  hidden <- fmt_axis(p, x.axis = TRUE)
  expect_equal(nrow(axis_text_labels(fmt_axisText(hidden, x = 45))), 0L)
})

test_that("axis text formatting overrides explicit radial styles", {
  skip_if_not(exists("coord_radial", asNamespace("ggplot2")))
  element <- ggplot2::element_text(angle = 0, colour = "red", size = 9)
  for (theta in c("x", "y")) {
    p <- axis_text_plot() + ggplot2::coord_radial(theta = theta) +
      ggplot2::theme(axis.text.theta = element, axis.text.r = element)
    q <- fmt_axisText(p, x = 45, y = -30, color = "blue", size = 16)
    angular <- if (theta == "x") c("Alpha", "Beta", "Gamma") else c("Low", "Mid", "High")
    radial <- if (theta == "x") c("Low", "Mid", "High") else c("Alpha", "Beta", "Gamma")
    x <- axis_text_labels(q, angular)
    y <- axis_text_labels(q, radial)
    expect_equal(x$angle, rep(45, 3))
    expect_equal(y$angle, rep(-30, 3))
    expect_equal(c(x$colour, y$colour), rep("blue", 6))
    expect_equal(c(x$size, y$size), rep(16, 6))
  }
})

test_that("axis text formatting respects guide locations and retains their settings", {
  p <- axis_text_plot()
  guide <- ggplot2::guide_axis(angle = 90, n.dodge = 2, cap = "both",
    minor.ticks = TRUE, theme = ggplot2::theme(
      axis.text.x.bottom = ggplot2::element_text(angle = 0, colour = "red", size = 9),
      axis.text.y.left = ggplot2::element_text(angle = 0, colour = "red", size = 9)))
  original <- guide$params
  inputs <- list(p + ggplot2::guides(x = guide, y = guide),
    p + ggplot2::scale_x_discrete(guide = guide) +
      ggplot2::scale_y_continuous(breaks = c(2, 4, 6),
        labels = c("Low", "Mid", "High"), guide = guide))
  for (input in inputs) {
    q <- fmt_axisText(input, x = 45, y = -30, color = "blue", size = 16)
    x <- axis_text_labels(q)
    y <- axis_text_labels(q, c("Low", "Mid", "High"))
    expect_equal(x$angle, rep(45, 3))
    expect_equal(y$angle, rep(-30, 3))
    expect_equal(c(x$colour, y$colour), rep("blue", 6))
    expect_equal(c(x$size, y$size), rep(16, 6))
    result <- if (length(q$guides$guides)) q$guides$guides$x else q$scales$get_scales("x")$guide
    expect_identical(result$params[c("n.dodge", "cap", "minor.ticks")],
                       original[c("n.dodge", "cap", "minor.ticks")])
    expect_identical(guide$params, original)
  }
  for (input in inputs) {
    q <- fmt_axisText(input + ggplot2::coord_flip(), x = 45, y = -30)
    expect_equal(axis_text_labels(q)$angle, rep(-30, 3))
    expect_equal(axis_text_labels(q, c("Low", "Mid", "High"))$angle, rep(45, 3))
  }
})

test_that("axis text formatting handles secondary guide angles and justification alone", {
  guide <- ggplot2::guide_axis(angle = 90)
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = c(2, 4, 6)),
                         ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::scale_x_continuous(breaks = 1:3,
      labels = c("Alpha", "Beta", "Gamma"),
      sec.axis = ggplot2::dup_axis(labels = c("AlphaS", "BetaS", "GammaS"), guide = guide)) +
    ggplot2::theme_classic()
  q <- fmt_axisText(p, x = 45)
  expect_equal(axis_text_labels(q, c("Alpha", "Beta", "Gamma", "AlphaS", "BetaS", "GammaS"))$angle,
                 rep(45, 6))
  p <- axis_text_plot() + ggplot2::guides(x = guide)
  labels <- axis_text_labels(fmt_axisText(p, x_hjust = 0.2))
  expect_equal(labels$angle, rep(90, 3))
  expect_equal(labels$hjust, rep(0.2, 3))
  expect_equal(axis_text_labels(fmt_axisText(p, color = "blue"))$angle, rep(90, 3))
})

test_that("axis text formatting updates radial guide themes for either mapping", {
  skip_if_not(exists("coord_radial", asNamespace("ggplot2")))
  theme <- ggplot2::theme(
    axis.text.theta = ggplot2::element_text(angle = 0, colour = "red"),
    axis.text.r = ggplot2::element_text(angle = 0, colour = "red"))
  for (theta in c("x", "y")) {
    p <- axis_text_plot() + ggplot2::coord_radial(theta = theta) +
      ggplot2::guides(theta = ggplot2::guide_axis_theta(theme = theme),
                       r = ggplot2::guide_axis(theme = theme))
    q <- fmt_axisText(p, x = 45, y = -30, color = "blue")
    angular <- if (theta == "x") c("Alpha", "Beta", "Gamma") else c("Low", "Mid", "High")
    radial <- if (theta == "x") c("Low", "Mid", "High") else c("Alpha", "Beta", "Gamma")
    expect_equal(axis_text_labels(q, angular)$angle, rep(45, 3))
    expect_equal(axis_text_labels(q, radial)$angle, rep(-30, 3))
    expect_equal(axis_text_labels(q, c(angular, radial))$colour, rep("blue", 6))
  }
})

test_that("axis text formatting retains rich text elements and hidden parents", {
  skip_if_not_installed("ggtext")
  p <- axis_text_plot() + ggplot2::scale_x_discrete(
    labels = function(x) paste0("<b>", x, "</b>"))
  element <- ggtext::element_markdown(size = 10, padding = ggplot2::margin(1, 2, 3, 4),
                                       lineheight = 1.4)
  for (name in c("axis.text.x", "axis.text.x.bottom")) {
    input <- p + do.call(ggplot2::theme, stats::setNames(list(element), name))
    expect_no_error(ggplot2::ggplotGrob(input))
    output <- fmt_axisText(input, x = 45, size = 16, color = "blue")
    expect_s3_class(output$theme[[name]], "element_markdown")
    expect_identical(output$theme[[name]]$padding, element$padding)
    expect_equal(output$theme[[name]]$lineheight, 1.4)
    expect_s3_class(ggplot2::calc_element("axis.text.x.bottom", output$theme),
                      "element_markdown")
    expect_no_error(ggplot2::ggplotGrob(output))
    expect_identical(input$theme[[name]]$angle, element$angle)
  }
  theme <- ggplot2::theme(axis.text.x = element)
  input <- p + ggplot2::guides(x = ggplot2::guide_axis(theme = theme))
  output <- fmt_axisText(input, x = 45)
  expect_s3_class(output$guides$guides$x$params$theme$axis.text.x, "element_markdown")
  expect_no_error(ggplot2::ggplotGrob(output))
  for (name in c("axis.text.x", "axis.text.x.bottom")) {
    input <- axis_text_plot() + do.call(ggplot2::theme,
      stats::setNames(list(ggplot2::element_blank()), name))
    expect_equal(nrow(axis_text_labels(fmt_axisText(input, x = 45, size = 16))), 0L)
  }
  input <- axis_text_plot() + ggplot2::theme(
    axis.text.x = ggplot2::element_text(size = ggplot2::rel(0.8)))
  expect_equal(axis_text_labels(fmt_axisText(input, x = 45))$size,
                 axis_text_labels(input)$size)
})

test_that("axis guides retain rich text inherited from the plot theme", {
  skip_if_not_installed("ggtext")
  element <- ggtext::element_markdown(size = ggplot2::rel(0.8),
    padding = ggplot2::margin(1, 2, 3, 4), lineheight = 1.4)
  for (name in c("axis.text.x", "axis.text.x.bottom")) {
    p <- axis_text_plot() + do.call(ggplot2::theme,
      stats::setNames(list(element), name))
    for (guide in list(ggplot2::guide_axis(angle = 90),
      ggplot2::guide_axis(theme = ggplot2::theme(
        axis.ticks = ggplot2::element_line(colour = "red"))))) {
      original <- guide$params
      numeric_angle <- is.numeric(original$angle)
      input <- p + ggplot2::guides(x = guide)
      original_text <- input$theme[[name]]
      expect_no_error(ggplot2::ggplotGrob(input))
      output <- if (!numeric_angle) fmt_axisText(input, x = 45) else
        fmt_axisText(input, x_hjust = 0.2)
      formatted <- output$guides$guides$x$params
      text <- ggplot2::calc_element("axis.text.x.bottom",
        output$theme + formatted$theme)
      expect_s3_class(text, "element_markdown")
      expect_identical(text$padding, element$padding)
      expect_equal(text$lineheight, 1.4)
      expect_equal(text$angle, if (!numeric_angle) 45 else 90)
      if (numeric_angle) {
        expect_equal(text$hjust, 0.2)
        expect_null(formatted$angle)
      } else {
        expect_identical(formatted$theme$axis.ticks, original$theme$axis.ticks)
      }
      expect_equal(axis_text_labels(output)$size, axis_text_labels(input)$size)
      expect_identical(guide$params, original)
      expect_identical(input$theme[[name]], original_text)
    }
    input <- p + ggplot2::scale_x_discrete(guide = ggplot2::guide_axis(angle = 90))
    output <- fmt_axisText(input, x_hjust = 0.2)
    expect_equal(axis_text_labels(output)$size, axis_text_labels(input)$size)
  }
})

test_that("axis text formatting retains rich text from the global theme", {
  skip_if_not_installed("ggtext")
  old_theme <- ggplot2::theme_get()
  withr::defer(ggplot2::theme_set(old_theme))
  element <- ggtext::element_markdown(size = ggplot2::rel(0.8),
    padding = ggplot2::margin(1, 2, 3, 4), lineheight = 1.4)
  for (name in c("axis.text.x", "axis.text.x.bottom")) {
    global <- ggplot2::theme_classic() + do.call(ggplot2::theme,
      stats::setNames(list(element), name))
    ggplot2::theme_set(global)
    input <- axis_text_plot()
    input$theme <- ggplot2::theme()
    original <- input$theme
    expect_no_error(ggplot2::ggplotGrob(input))
    output <- fmt_axisText(input, x = 45)
    text <- ggplot2::calc_element("axis.text.x.bottom", global + output$theme)
    expect_s3_class(text, "element_markdown")
    expect_equal(text$angle, 45)
    expect_identical(text$padding, element$padding)
    expect_equal(text$lineheight, 1.4)
    expect_equal(axis_text_labels(output)$size, axis_text_labels(input)$size)
    expect_equal(axis_text_labels(fmt_axisText(output, x = 90))$size,
      axis_text_labels(input)$size)
    guided <- input + ggplot2::guides(x = ggplot2::guide_axis(angle = 90))
    expect_equal(axis_text_labels(fmt_axisText(guided, x_hjust = 0.2))$size,
      axis_text_labels(input)$size)
    expect_identical(input$theme, original)
    expect_identical(ggplot2::theme_get(), global)
    complete <- axis_text_plot()
    formatted <- fmt_axisText(complete, x = 45)
    expect_false(inherits(ggplot2::calc_element("axis.text.x.bottom",
      global + formatted$theme), "element_markdown"))
    expect_equal(axis_text_labels(formatted)$size, axis_text_labels(complete)$size)
  }
  ggplot2::theme_set(ggplot2::theme_classic() +
    ggplot2::theme(axis.text.x = ggplot2::element_blank()))
  expect_equal(nrow(axis_text_labels(fmt_axisText(input, x = 45))), 0L)
})

test_that("axis text automatic justification follows each Cartesian axis side", {
  for (side in c("bottom", "top", "left", "right")) {
    axis <- if (side %in% c("bottom", "top")) "x" else "y"
    p <- if (axis == "x") axis_text_plot() + ggplot2::scale_x_discrete(position = side) else
      suppressMessages(axis_text_plot() + ggplot2::scale_y_continuous(position = side,
        breaks = c(2, 4, 6), labels = c("Low", "Mid", "High")))
    label <- if (axis == "x") "Alpha" else "Low"
    for (angle in c(-90, -45, 0, 45, 90)) {
      q <- do.call(fmt_axisText, c(list(p), stats::setNames(list(angle), axis)))
      reference <- p + do.call(ggplot2::guides,
        stats::setNames(list(ggplot2::guide_axis(angle = angle)), axis))
      actual <- axis_text_labels(q, label)
      expected <- axis_text_labels(reference, label)
      expect_equal(c(actual$hjust, actual$vjust), c(expected$hjust, expected$vjust),
                     info = paste(side, angle))
    }
    q <- do.call(fmt_axisText, c(list(p), stats::setNames(list(45, 0.2, 0.3),
      c(axis, paste0(axis, "_hjust"), paste0(axis, "_vjust")))))
    labels <- axis_text_labels(q, label)
    expect_equal(c(labels$hjust, labels$vjust), c(0.2, 0.3))
  }
})

test_that("axis text automatic justification treats full turns periodically", {
  p <- axis_text_plot()
  for (angles in list(c(0, 360), c(-90, 270), c(45, 405), c(-45, -405))) {
    labels <- lapply(angles, function(a) axis_text_labels(fmt_axisText(p, x = a), "Alpha"))
    expect_equal(c(labels[[1]]$hjust, labels[[1]]$vjust),
                   c(labels[[2]]$hjust, labels[[2]]$vjust))
  }
})

test_that("axis text formatting reports invalid parameter names before rendering", {
  p <- axis_text_plot()
  for (name in c("x", "y", "x_hjust", "x_vjust", "y_hjust", "y_vjust", "size")) {
    for (value in list(numeric(), c(1, 2), NA_real_, NaN, Inf, "45", TRUE)) {
      expect_error(do.call(fmt_axisText, c(list(p), stats::setNames(list(value), name))),
                     paste0("`", name, "`"), info = name)
    }
  }
  expect_error(fmt_axisText(p, size = -1), "`size`")
  for (value in list(character(), c("red", "blue"), "not-a-colour", list("red"), Inf)) {
    expect_error(fmt_axisText(p, color = value), "`color`")
  }
  for (value in list(character(), c("plain", "bold"), "unknown", NA_character_, 5)) {
    expect_error(fmt_axisText(p, face = value), "`face`")
  }
})

test_that("axis text formatting retains valid boundary and relative values", {
  p <- axis_text_plot()
  q <- fmt_axisText(p, x = 405, x_hjust = -0.2, x_vjust = 1.2,
                      size = 0, color = "transparent", face = "oblique")
  expect_no_error(ggplot2::ggplotGrob(q))
  expect_equal(axis_text_labels(q, "Alpha")$hjust, -0.2)
  expect_equal(axis_text_labels(q, "Alpha")$vjust, 1.2)
  expect_equal(axis_text_labels(q, "Alpha")$size, 0)
  for (color in list(NA_character_, NA, 2)) {
    expect_no_error(ggplot2::ggplotGrob(fmt_axisText(p, color = color)))
  }
  expect_equal(axis_text_labels(fmt_axisText(p, x = 45, size = ggplot2::rel(0.8)))$size,
                 axis_text_labels(fmt_axisText(p, size = ggplot2::rel(0.8)))$size)
})

test_that("axis text empty calls return the exact input without evaluating data", {
  p <- axis_text_plot() + ggplot2::geom_point(data = function(data) {
    stop("data must remain unevaluated")
  })
  nested <- (p | p) / (p | patchwork::plot_spacer())
  inputs <- list(p, nested, list(left = nested, right = p), list())
  for (input in inputs) {
    expect_true(identical(fmt_axisText(input), input))
    expect_true(identical(fmt_axisText(input, x = NULL, size = NULL), input))
  }
  expect_error(fmt_axisText(1), "Input must be")
  expect_error(fmt_axisText(list(p, 1)), "All elements")
})

test_that("axis text additional themes retain precedence and unrelated settings", {
  p <- axis_text_plot()
  margin <- ggplot2::margin(1, 2, 3, 4)
  q <- fmt_axisText(p, x = 45, color = "blue",
    axis.text.x = ggplot2::element_text(angle = 90, colour = "red"),
    plot.margin = margin)
  expect_equal(axis_text_labels(q)$angle, rep(90, 3))
  expect_equal(axis_text_labels(q)$colour, rep("red", 3))
  expect_identical(q$theme$plot.margin, margin)
  q <- fmt_axisText(p, x = 45,
    axis.text.x = ggplot2::element_text(angle = 90),
    axis.text.x.bottom = ggplot2::element_text(angle = 30))
  expect_equal(axis_text_labels(q)$angle, rep(30, 3))
  expect_equal(axis_text_labels(fmt_axisText(p, axis.text.x =
    ggplot2::element_text(angle = 90)))$angle, rep(90, 3))
  q <- fmt_axisText(p, x = 45, size = 16,
    axis.text.x = ggplot2::element_text(size = ggplot2::rel(0.8)))
  reference <- p + ggplot2::theme(axis.text.x = ggplot2::element_text(size = ggplot2::rel(0.8)))
  expect_equal(axis_text_labels(q)$size, axis_text_labels(reference)$size)
})

test_that("axis text additional rich text themes retain their rendered class", {
  skip_if_not_installed("ggtext")
  p <- axis_text_plot() + ggplot2::scale_x_discrete(
    labels = function(x) paste0("<b>", x, "</b>"))
  q <- fmt_axisText(p, x = 45,
    axis.text.x = ggtext::element_markdown(angle = 30))
  expect_s3_class(ggplot2::calc_element("axis.text.x.bottom", q$theme),
                    "element_markdown")
  expect_no_error(ggplot2::ggplotGrob(q))
})

test_that("axis text controls reject encoded numbers while retaining relative sizes", {
  for (arg in c("x", "y", "x_hjust", "x_vjust", "y_hjust", "y_vjust", "size")) {
    args <- list(plot = quote(stop("plot evaluated")))
    args[[arg]] <- structure(1, class = "encoded_number")
    expect_error(do.call("fmt_axisText", args), arg)
  }
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  expect_s3_class(ggplot2::ggplotGrob(fmt_axisText(p, size = ggplot2::rel(1.2))), "gtable")
})

test_that("axis text theme overrides skip guide inspection", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  margins <- ggplot2::margin(5, 6, 7, 8)
  expected <- p + ggplot2::theme(plot.margin = margins)
  local_mocked_bindings(theme_get = function() stop("read the global axis theme"), .package = "ggplot2")
  result <- fmt_axisText(p, plot.margin = margins)
  expect_identical(result$theme, expected$theme)
  expect_identical(result$scales$scales, expected$scales$scales)
})

test_that("repeating axis text formatting reuses guide prototypes", {
  p <- axis_text_plot() + ggplot2::guides(x = ggplot2::guide_axis(
    theme = ggplot2::theme(axis.text.x = ggplot2::element_text(angle = 10))))
  first <- fmt_axisText(p, x = 45)
  next_plot <- fmt_axisText(first, x = 45)
  expect_true(identical(next_plot$guides$guides$x, first$guides$guides$x))
  expect_equal(axis_text_labels(next_plot)$angle, axis_text_labels(first)$angle)
  expect_identical(p$guides$guides$x$params$theme$axis.text.x$angle, 10)
  expect_lt(abs(length(serialize(next_plot, NULL)) - length(serialize(first, NULL))), 50000L)
})

test_that("axis rotation with both justifications skips angle-derived defaults", {
  fn <- fmt_axisText
  environment(fn) <- list2env(list("sin" = function(x) {
    if (isTRUE(all.equal(x, pi/4))) stop("unnecessary sin in fmt_axisText")
    base::sin(x)
  }), parent = environment(fn))
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg))
  result <- fn(p, x = 45, x_hjust = .2, x_vjust = .4)
  expect_equal(result$theme$axis.text.x$angle, 45)
  expect_equal(result$theme$axis.text.x$hjust, .2)
  expect_equal(result$theme$axis.text.x$vjust, .4)
  expect_identical(fn(p, x = 90)$theme, fmt_axisText(p, x = 90)$theme)
})

test_that("axis side elements share their constructed theme names", {
  fn <- fmt_axisText
  calls <- 0L
  environment(fn) <- list2env(list(paste0 = function(..., collapse = NULL, recycle0 = FALSE) {
    if (identical(substitute(list(...)), quote(list(parent, ".", sides)))) calls <<- calls + 1L
    base::paste0(..., collapse = collapse, recycle0 = recycle0)
  }), parent = environment(fn))
  p <- ggplot2::ggplot()
  expect_identical(fn(p, x = 35, y = 60)$theme, fmt_axisText(p, x = 35, y = 60)$theme)
  expect_identical(calls, 2L)
})

test_that("Axis text styling reuses known sides across top and bottom scales", {
  p <- axis_text_plot()
  top <- p + ggplot2::scale_x_discrete(position = "top")
  f <- fmt_axisText
  environment(f) <- list2env(list(sub = function(pattern, x, ...) {
    if (identical(pattern, ".*\\.")) stop("parsed a known physical axis side")
    base::sub(pattern, x, ...)
  }), parent = environment(f))
  run <- function(fn) lapply(list(p, top), function(z) {
    out <- axis_text_labels(fn(z, x = 43, color = "blue"))
    rownames(out) <- NULL
    out
  })
  expect_identical(run(f), run(fmt_axisText))
})

test_that("Axis text formatting preserves blanks inherited from theme void", {
  p <- ggplot2::ggplot(data.frame(x = 1:4, y = 1:4), ggplot2::aes(x, y)) +
    ggplot2::geom_point() + ggplot2::theme_void()
  count_text <- function(g) {
    if (inherits(g, "text")) return(1L)
    sum(vapply(c(if (inherits(g, "gtable")) g$grobs, g$children), count_text, integer(1L))) + 0L
  }
  axis_text <- function(plot) {
    g <- ggplot2::ggplotGrob(plot)
    sum(vapply(g$grobs[g$layout$name %in% c("axis-b", "axis-l")], count_text, integer(1L)))
  }
  expect_equal(axis_text(p), 0L)
  expect_equal(axis_text(fmt_axisText(p, x = 45, color = "red")), 0L)
  visible <- p + ggplot2::theme(axis.text.x.bottom = ggplot2::element_text())
  expect_gt(axis_text(fmt_axisText(visible, x = 45, color = "red")), 0L)
})

test_that("Identically themed plots reuse their axis text edits", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  q <- p + ggplot2::theme(axis.text.x = ggplot2::element_blank())
  native <- ggplot2::calc_element
  expected <- lapply(list(p, p, q), function(plot) fmt_axisText(plot, x = 60)$theme)
  calls <- 0L
  local_mocked_bindings(calc_element = function(element, theme, ...) {
    if (identical(substitute(element), quote(name))) calls <<- calls + 1L
    native(element, theme, ...)
  }, .package = "ggplot2")
  single <- fmt_axisText(p, x = 60)
  single_calls <- calls
  calls <- 0L
  out <- fmt_axisText(list(p, p), x = 60)
  expect_identical(calls, single_calls)
  expect_identical(lapply(out, function(plot) plot$theme), expected[1:2])
  expect_identical(lapply(fmt_axisText(list(p, p, q), x = 60), function(plot) plot$theme), expected)
})

test_that("Axis text computes a rotated side's alignment once for its theme slots", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  ref <- fmt_axisText(p, x = 45)
  calls <- 0L
  f <- fmt_axisText
  environment(f) <- list2env(list(sin = function(x) {
    calls <<- calls + 1L
    base::sin(x)
  }), parent = environment(f))
  out <- f(p, x = 45)
  expect_identical(calls, 3L)
  expect_identical(out$theme, ref$theme)
})

test_that("Default axis justifications are shared across different plot themes", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  plots <- lapply(seq_len(12L), function(i) p + ggplot2::theme(plot.margin = ggplot2::margin(i)))
  expected <- fmt_axisText(plots, x = 45, y = -15)
  fn <- fmt_axisText
  calls <- 0L
  environment(fn) <- list2env(list(sin = function(x) {
    calls <<- calls + 1L
    base::sin(x)
  }), parent = environment(fn))
  actual <- fn(plots, x = 45, y = -15)
  expect_identical(lapply(actual, function(p) p$theme), lapply(expected, function(p) p$theme))
  expect_identical(calls, 6L)
})
