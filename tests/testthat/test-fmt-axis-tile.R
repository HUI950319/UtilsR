axis_tile_plot <- function() {
  ggplot2::ggplot(data.frame(category = factor(c("A", "B", "C")),
                              value = c(2, 5, 3)),
                   ggplot2::aes(category, value)) + ggplot2::geom_col()
}

axis_tile_colors <- c(A = "#E64B35", B = "#4DBBD5", C = "#00A087")

axis_tile_text <- function(g) {
  result <- if (inherits(g, "text")) {
    data.frame(label = as.character(g$label),
               colour = rep_len(if (is.null(g$gp$col)) NA_character_ else g$gp$col, length(g$label)),
               hjust = rep_len(if (is.null(g$hjust)) NA_real_ else g$hjust, length(g$label)),
               vjust = rep_len(if (is.null(g$vjust)) NA_real_ else g$vjust, length(g$label)),
               angle = rep_len(if (is.null(g$rot)) NA_real_ else g$rot, length(g$label)),
               size = rep_len(if (is.null(g$gp$fontsize)) NA_real_ else g$gp$fontsize, length(g$label)))
  } else NULL
  children <- if (inherits(g, "gtable")) g$grobs else g$children
  result <- do.call(rbind, c(list(result), lapply(children, axis_tile_text)))
  rownames(result) <- NULL
  result
}

axis_tile_rects <- function(g) {
  result <- if (inherits(g, "rect") &&
      any(g$gp$fill %in% c(axis_tile_colors, "grey70", "#B3B3B3"))) {
    data.frame(fill = grDevices::rgb(t(grDevices::col2rgb(g$gp$fill)), maxColorValue = 255),
               x = as.numeric(g$x), y = as.numeric(g$y),
               width = as.numeric(g$width), height = as.numeric(g$height))
  } else NULL
  children <- if (inherits(g, "gtable")) g$grobs else g$children
  do.call(rbind, c(list(result), lapply(children, axis_tile_rects)))
}

test_that("axis tile colours and font faces reject array and encoded storage", {
  p <- axis_tile_plot()
  colors <- axis_tile_colors
  dim(colors) <- c(3L, 1L)
  names(colors) <- names(axis_tile_colors)
  expect_error(fmt_axisTile(p, colors), "colors")
  expect_error(fmt_axisTile(p, axis_tile_colors, tile_border = matrix("red")), "tile_border")
  expect_error(fmt_axisTile(p, axis_tile_colors, text_color = matrix("red")), "text_color")
  expect_error(fmt_axisTile(p, axis_tile_colors, text_face = structure(2, class = "encoded")), "text_face")
  expect_s3_class(ggplot2::ggplotGrob(fmt_axisTile(p, axis_tile_colors,
    text_face = 2, tile_border = NA_character_)), "gtable")
})

test_that("axis tile scalar styles reject dimensional storage before plots", {
  for (arg in c("tile_height", "tile_width", "tile_border_width", "text_size", "text_angle")) {
    args <- list(plot = quote(stop("plot evaluated")), colors = axis_tile_colors)
    args[[arg]] <- matrix(1)
    expect_error(do.call("fmt_axisTile", args), arg)
  }
  expect_error(fmt_axisTile(stop("plot evaluated"), colors = axis_tile_colors,
    show_text = matrix(TRUE)), "show_text")
  expect_error(fmt_axisTile(stop("plot evaluated"), colors = axis_tile_colors,
    text_face = matrix("bold")), "text_face")
  expect_s3_class(ggplot2::ggplotGrob(fmt_axisTile(axis_tile_plot(), colors = axis_tile_colors)), "gtable")
})

test_that("axis tiles validate color keys and scalar styling arguments", {
  p <- axis_tile_plot()
  bad_colors <- list(character(), unname(axis_tile_colors),
                       c(A = "red", A = "blue"), stats::setNames("red", ""),
                       stats::setNames("red", NA_character_), c(A = "not-a-color"),
                       c(A = 1))
  for (colors in bad_colors) expect_error(fmt_axisTile(p, colors), "colors")
  for (arg in c("tile_height", "tile_width", "text_size")) {
    for (value in list(0, -1, NA_real_, Inf, c(1, 2), "1", TRUE)) {
      expect_error(do.call(fmt_axisTile, c(list(p, axis_tile_colors),
                                          stats::setNames(list(value), arg))), arg)
    }
  }
  for (value in list(-1, NA_real_, Inf, c(1, 2))) {
    expect_error(fmt_axisTile(p, axis_tile_colors, tile_border_width = value),
                   "tile_border_width")
  }
  expect_error(fmt_axisTile(p, axis_tile_colors, show_text = NA), "show_text")
  expect_error(fmt_axisTile(p, axis_tile_colors, show_text = 1), "show_text")
  expect_error(fmt_axisTile(p, axis_tile_colors, text_angle = Inf), "text_angle")
  expect_error(fmt_axisTile(p, axis_tile_colors, text_face = "heavy"), "text_face")
  expect_error(fmt_axisTile(p, axis_tile_colors, text_color = "not-a-color"), "text_color")
  expect_error(fmt_axisTile(p, axis_tile_colors, tile_border = "not-a-color"), "tile_border")
})

test_that("missing axis colors use documented fallbacks and text visibility", {
  p <- axis_tile_plot()
  tile <- fmt_axisTile(p, axis_tile_colors["A"])
  expect_equal(axis_tile_rects(ggplot2::ggplotGrob(tile))$fill,
                 c(axis_tile_colors[["A"]], "#B3B3B3", "#B3B3B3"))
  text <- suppressWarnings(fmt_axisTile(p, axis_tile_colors["A"], mode = "text",
                                         text_color = "purple"))
  labels <- axis_tile_text(ggplot2::ggplotGrob(text))
  expect_equal(labels$colour[match(c("A", "B", "C"), labels$label)],
                 c(axis_tile_colors[["A"]], "purple", "purple"))
  hidden <- fmt_axisTile(p, axis_tile_colors, mode = "text", show_text = FALSE)
  expect_false(any(axis_tile_text(ggplot2::ggplotGrob(hidden))$label %in% c("A", "B", "C")))
})

test_that("axis colors follow trained scale order, breaks and display labels", {
  p <- axis_tile_plot() + ggplot2::scale_x_discrete(
    limits = c("C", "B", "A"), breaks = c("C", "A"), labels = c("Gamma", "Alpha"))
  tile <- fmt_axisTile(p, axis_tile_colors)
  g <- ggplot2::ggplotGrob(tile)
  expect_equal(axis_tile_rects(g)$fill, unname(axis_tile_colors[c("C", "B", "A")]))
  expect_true(all(c("Gamma", "Alpha") %in% axis_tile_text(g)$label))
  expect_false(any(axis_tile_text(g)$label %in% c("A", "B", "C")))
  text <- fmt_axisTile(p, axis_tile_colors, mode = "text")
  labels <- axis_tile_text(ggplot2::ggplotGrob(text))
  expect_equal(labels$colour[match(c("Gamma", "Alpha"), labels$label)],
                 unname(axis_tile_colors[c("C", "A")]))
})

test_that("axis tiles support expression and layer mappings without eager evaluation", {
  colors <- stats::setNames(c("red", "blue", "green"), c("4", "6", "8"))
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(factor(cyl), mpg)) + ggplot2::geom_boxplot()
  for (mode in c("tile", "text")) {
    q <- fmt_axisTile(p, colors, mode = mode)
    expect_no_error(ggplot2::ggplotGrob(q))
  }
  p <- ggplot2::ggplot() + ggplot2::geom_col(
    data = axis_tile_plot()$data, ggplot2::aes(.data[["category"]], value))
  q <- fmt_axisTile(p, axis_tile_colors)
  expect_equal(nrow(axis_tile_rects(ggplot2::ggplotGrob(q))), 3L)
  calls <- 0L
  p <- ggplot2::ggplot(data.frame(category = c("A", "B"), value = 1:2),
                       ggplot2::aes(category, value)) + ggplot2::geom_point(
    data = function(d) { calls <<- calls + 1L; d })
  set.seed(42)
  seed <- .Random.seed
  q <- fmt_axisTile(p, axis_tile_colors)
  expect_equal(calls, 0L)
  expect_identical(.Random.seed, seed)
  ggplot2::ggplotGrob(q)
  expect_equal(calls, 1L)
})

test_that("axis tiles follow dropped and missing categories", {
  p <- axis_tile_plot()
  p$data <- p$data[c(1, 3), ]
  q <- fmt_axisTile(p, axis_tile_colors)
  expect_equal(axis_tile_rects(ggplot2::ggplotGrob(q))$fill,
                 unname(axis_tile_colors[c("A", "C")]))
  p$data$category[2] <- NA
  q <- fmt_axisTile(p, axis_tile_colors)
  expect_equal(axis_tile_rects(ggplot2::ggplotGrob(q))$fill,
                 c(axis_tile_colors[["A"]], "#B3B3B3"))
})

test_that("empty discrete data does not create a tile strip", {
  p <- ggplot2::ggplot(data.frame(category = character(), value = numeric()),
                       ggplot2::aes(category, value)) + ggplot2::geom_col()
  expect_identical(fmt_axisTile(p, axis_tile_colors), p)
})

test_that("axis tiles visit nested leaves and retain layouts and fixed entries", {
  p <- axis_tile_plot()
  inset <- p + patchwork::inset_element(p, 0.6, 0.6, 1, 1)
  fixed <- patchwork::wrap_elements(full = grid::textGrob("FIXED"))
  pw <- patchwork::free((p | patchwork::plot_spacer()) / (inset | fixed), side = "l") +
    patchwork::plot_annotation(title = "KEEP_TITLE", caption = "KEEP_CAPTION")
  for (mode in c("tile", "text")) {
    q <- fmt_axisTile(pw, axis_tile_colors, mode = mode)
    expect_identical(q$patches$layout, pw$patches$layout)
    expect_identical(q$patches$annotation, pw$patches$annotation)
    expect_identical(attr(q, "patchwork_free_settings"), attr(pw, "patchwork_free_settings"))
    leaves <- .to_plot_list(q, recurse = TRUE)$plots
    expect_true(all(vapply(leaves, function(z) inherits(z$guides$guides$x, "AxisTileGuide"), logical(1))))
    expect_true(all(c("KEEP_TITLE", "KEEP_CAPTION", "FIXED") %in%
      axis_tile_text(patchwork::patchworkGrob(q))$label))
  }
})

test_that("repeated axis formatting updates guides without nesting or duplicate tiles", {
  p <- axis_tile_plot()
  inputs <- list(p, list(first = p, second = p | p))
  for (input in inputs) {
    first <- fmt_axisTile(input, axis_tile_colors)
    second <- fmt_axisTile(first, axis_tile_colors)
    tree <- function(z) {
      if (inherits(z, "patchwork")) return(lapply(seq_along(z), function(i) tree(z[[i]])))
      if (is.list(z) && !inherits(z, "gg")) return(lapply(z, tree))
      "plot"
    }
    expect_identical(tree(second), tree(first))
    expect_identical(names(second), names(first))
    leaves <- .to_plot_list(second, recurse = TRUE)$plots
    expect_true(all(vapply(leaves, function(z) nrow(axis_tile_rects(ggplot2::ggplotGrob(z))) == 3L,
                           logical(1))))
    text <- fmt_axisTile(second, axis_tile_colors, mode = "text")
    expect_true(all(vapply(.to_plot_list(text, recurse = TRUE)$plots,
      function(z) is.null(axis_tile_rects(ggplot2::ggplotGrob(z))), logical(1))))
  }
})

test_that("axis tiles respect physical sides and preserve existing guide controls", {
  p <- axis_tile_plot()
  right <- ggplot2::ggplot(p$data, ggplot2::aes(value, category)) +
    ggplot2::geom_col(orientation = "y") + ggplot2::scale_y_discrete(position = "right")
  cases <- list(
    list(p + ggplot2::coord_flip(), "y", "axis-l"),
    list(p + ggplot2::scale_x_discrete(position = "top"), "x", "axis-t"),
    list(right, "y", "axis-r")
  )
  for (case in cases) {
    angle <- if (case[[2]] == "x") 45 else 0
    q <- fmt_axisTile(case[[1]], axis_tile_colors, axis = case[[2]], text_angle = angle)
    g <- ggplot2::ggplotGrob(q)
    rects <- axis_tile_rects(g$grobs[[match(case[[3]], g$layout$name)]])
    expect_equal(rects$fill, unname(axis_tile_colors))
    labels <- axis_tile_text(g$grobs[[match(case[[3]], g$layout$name)]])
    reference <- case[[1]] + do.call(ggplot2::guides, stats::setNames(
      list(ggplot2::guide_axis(angle = angle)), case[[2]]))
    reference <- ggplot2::ggplotGrob(reference)
    expected <- axis_tile_text(reference$grobs[[match(case[[3]], reference$layout$name)]])
    expect_equal(labels$hjust, expected$hjust)
    expect_equal(labels$vjust, expected$vjust)
  }
  original <- ggplot2::guide_axis(n.dodge = 2, check.overlap = TRUE,
    theme = ggplot2::theme(axis.text = ggplot2::element_text(family = "mono")))
  params <- original$params
  p <- p + ggplot2::scale_x_discrete(guide = original) + ggplot2::coord_flip()
  q <- fmt_axisTile(p, axis_tile_colors, axis = "y")
  expect_equal(q$guides$guides$y$params$n.dodge, 2)
  expect_identical(q$guides$guides$y$params$check.overlap, TRUE)
  expect_identical(original$params, params)
  expect_no_error(ggplot2::ggplotGrob(q))
})

test_that("axis tiles leave disabled and continuous axes visually unchanged", {
  p <- axis_tile_plot() + ggplot2::scale_x_discrete(guide = "none")
  for (mode in c("tile", "text")) {
    q <- fmt_axisTile(p, axis_tile_colors, mode = mode)
    expect_true(identical(q, p))
  }
  p <- ggplot2::ggplot(data.frame(x = 1:4, y = 4:1), ggplot2::aes(x, y)) +
    ggplot2::geom_point() + ggplot2::labs(x = "CONTINUOUS")
  before <- axis_tile_text(ggplot2::ggplotGrob(p))
  for (mode in c("tile", "text")) {
    q <- fmt_axisTile(p, axis_tile_colors, mode = mode)
    leaf <- if (inherits(q, "patchwork")) q[[1]] else q
    expect_equal(axis_tile_text(ggplot2::ggplotGrob(leaf)), before)
    expect_equal(ggplot2::ggplot_build(leaf)$data, ggplot2::ggplot_build(p)$data)
  }
})

test_that("axis tiles use non-empty layer data and reject unsupported coordinates", {
  p <- ggplot2::ggplot(data.frame(category = character(), value = numeric())) +
    ggplot2::geom_col(data = axis_tile_plot()$data, ggplot2::aes(category, value))
  q <- fmt_axisTile(p, axis_tile_colors)
  expect_equal(axis_tile_rects(ggplot2::ggplotGrob(q))$fill, unname(axis_tile_colors))
  for (mode in c("tile", "text")) {
    for (coord in list(ggplot2::coord_polar(), ggplot2::coord_radial())) {
      expect_error(fmt_axisTile(axis_tile_plot() + coord, axis_tile_colors, mode = mode),
                     "Cartesian")
    }
  }
})

test_that("axis tile positions follow each facet's trained expansion and statistics", {
  dat <- data.frame(category = factor(c("A", "B", "A", "C")),
                       group = c("one", "one", "two", "two"))
  p <- ggplot2::ggplot(dat, ggplot2::aes(category)) + ggplot2::geom_bar() +
    ggplot2::facet_wrap(~group, scales = "free_x") +
    ggplot2::scale_x_discrete(expand = ggplot2::expansion(add = 2)) +
    ggplot2::labs(x = "CATEGORY_TITLE")
  q <- fmt_axisTile(p, axis_tile_colors)
  build <- ggplot2::ggplot_build(q)
  expect_equal(build$data, ggplot2::ggplot_build(p)$data)
  g <- ggplot2::ggplotGrob(q)
  indices <- grep("^axis-b", g$layout$name)
  indices <- indices[order(g$layout$l[indices])]
  for (i in seq_along(indices)) {
    rects <- axis_tile_rects(g$grobs[[indices[i]]])
    scale <- build$layout$panel_params[[i]]$x
    positions <- scale$break_positions()
    span <- diff(scale$continuous_range)
    low <- pmax(0, positions - 0.5 / span)
    high <- pmin(1, positions + 0.5 / span)
    expect_equal(rects$x, (low + high) / 2)
    expect_equal(rects$width, high - low)
    expect_equal(rects$fill, unname(axis_tile_colors[scale$get_limits()]))
  }
  expect_true("CATEGORY_TITLE" %in% axis_tile_text(g)$label)
})

test_that("axis tile thickness retains panel proportions and independent axis modes", {
  p <- axis_tile_plot()
  q <- fmt_axisTile(p, axis_tile_colors, tile_height = 0.12)
  g <- ggplot2::ggplotGrob(q)
  strip <- g$layout$t[match("panel-axis-tile-b", g$layout$name)]
  panel <- g$layout$t[match("panel", g$layout$name)]
  expect_equal(as.numeric(g$heights[strip]) / as.numeric(g$heights[panel]), 0.12)
  expect_equal(grid::unitType(g$heights[strip]), "null")
  p$data$second <- factor(c("D", "E", "F"))
  p <- ggplot2::ggplot(p$data, ggplot2::aes(category, second)) + ggplot2::geom_point()
  colors_y <- stats::setNames(axis_tile_colors, c("D", "E", "F"))
  both <- fmt_axisTile(fmt_axisTile(p, axis_tile_colors), colors_y, axis = "y")
  expect_equal(nrow(axis_tile_rects(ggplot2::ggplotGrob(both))), 6L)
  mixed <- fmt_axisTile(both, colors_y, axis = "y", mode = "text")
  expect_equal(nrow(axis_tile_rects(ggplot2::ggplotGrob(mixed))), 3L)
  text <- fmt_axisTile(mixed, axis_tile_colors, mode = "text")
  expect_null(axis_tile_rects(ggplot2::ggplotGrob(text)))
})

test_that("axis tiles follow pinned panel sizes in inches", {
  skip_if(utils::packageVersion("ggplot2") < "4.0.0")
  inches <- function(u, f = grid::convertHeight) f(u, "in", valueOnly = TRUE)
  pin <- ggplot2::theme(panel.widths = grid::unit(3, "in"),
                        panel.heights = grid::unit(2, "in"))
  g <- ggplot2::ggplotGrob(
    fmt_axisTile(axis_tile_plot() + pin, axis_tile_colors, tile_height = 0.1))
  strip <- g$layout$t[match("panel-axis-tile-b", g$layout$name)]
  panel <- g$layout$t[match("panel", g$layout$name)]
  expect_equal(inches(g$heights[panel]), 2)
  expect_equal(inches(g$heights[strip]), 0.2)

  p <- ggplot2::ggplot(data.frame(category = factor(c("A", "B", "C")),
                                  value = c(2, 5, 3)),
                       ggplot2::aes(value, category)) + ggplot2::geom_col()
  g <- ggplot2::ggplotGrob(
    fmt_axisTile(p + pin, axis_tile_colors, axis = "y", tile_width = 0.1))
  strip <- g$layout$l[match("panel-axis-tile-l", g$layout$name)]
  panel <- g$layout$l[match("panel", g$layout$name)]
  expect_equal(inches(g$widths[panel], grid::convertWidth), 3)
  expect_equal(inches(g$widths[strip], grid::convertWidth), 0.3)

  # One total height shared by two facet rows: the tile follows the panel
  # it sits under, and the panels and the gap between them fill the total.
  d <- data.frame(category = factor(rep(c("A", "B", "C"), 2)),
                  value = 1:6, f = rep(c("u", "v"), each = 3))
  p <- ggplot2::ggplot(d, ggplot2::aes(category, value)) + ggplot2::geom_col() +
    ggplot2::facet_grid(f ~ .) +
    ggplot2::theme(panel.heights = grid::unit(4, "in"))
  g <- ggplot2::ggplotGrob(fmt_axisTile(p, axis_tile_colors, tile_height = 0.1))
  rows <- range(g$layout$t[grepl("^panel-[0-9]", g$layout$name)])
  strip <- g$layout$t[match("panel-axis-tile-b", g$layout$name)]
  expect_equal(sum(inches(g$heights[seq(rows[1], rows[2])])), 4)
  expect_equal(inches(g$heights[strip]), 0.1 * inches(g$heights[rows[2]]))
})

test_that("later axis formatters can hide and restyle colored guides", {
  for (mode in c("tile", "text")) {
    q <- fmt_axisTile(axis_tile_plot(), axis_tile_colors, mode = mode)
    hidden <- fmt_axis(q, x.axis = TRUE)
    g <- if (inherits(hidden, "patchwork")) patchwork::patchworkGrob(hidden) else ggplot2::ggplotGrob(hidden)
    expect_false(any(axis_tile_text(g)$label %in% c("A", "B", "C")))
    expect_null(axis_tile_rects(g))
    rotated <- fmt_axisText(q, x = 90, color = "black")
    g <- if (inherits(rotated, "patchwork")) patchwork::patchworkGrob(rotated) else ggplot2::ggplotGrob(rotated)
    labels <- axis_tile_text(g)
    index <- match(c("A", "B", "C"), labels$label)
    expect_equal(labels$angle[index], rep(90, 3))
    expect_equal(labels$colour[index], rep("black", 3))
  }
})

test_that("other guide kinds retain their original plots", {
  p <- ggplot2::ggplot(data.frame(x = 10^(0:3), y = 1:4), ggplot2::aes(x, y)) +
    ggplot2::geom_point() + ggplot2::scale_x_log10(guide = "axis_logticks")
  for (mode in c("tile", "text")) {
    expect_true(identical(fmt_axisTile(p, axis_tile_colors, mode = mode), p))
  }
})

test_that("many text labels retain their category colors", {
  values <- paste0("L", seq_len(120))
  colors <- stats::setNames(rep(axis_tile_colors, length.out = 120), values)
  p <- ggplot2::ggplot(data.frame(category = factor(values, levels = values), value = seq_len(120)),
    ggplot2::aes(category, value)) + ggplot2::geom_point()
  labels <- axis_tile_text(ggplot2::ggplotGrob(fmt_axisTile(p, colors, mode = "text")))
  expect_equal(labels$colour[match(values, labels$label)], unname(colors))
})

test_that("later relative text sizes are resolved once", {
  p <- axis_tile_plot()
  expected <- axis_tile_text(ggplot2::ggplotGrob(fmt_axisText(p, size = ggplot2::rel(1.2))))
  expected <- expected$size[match(c("A", "B", "C"), expected$label)]
  for (mode in c("tile", "text")) {
    q <- fmt_axisText(fmt_axisTile(p, axis_tile_colors, mode = mode), size = ggplot2::rel(1.2))
    labels <- axis_tile_text(if (inherits(q, "patchwork")) patchwork::patchworkGrob(q) else ggplot2::ggplotGrob(q))
    expect_equal(labels$size[match(c("A", "B", "C"), labels$label)], expected)
  }
})

test_that("rich axis labels retain markup and category colors", {
  skip_if_not_installed("ggtext")
  p <- axis_tile_plot() + ggplot2::scale_x_discrete(
    labels = c(A = "<b>A</b>", B = "<i>B</i>", C = "C")) +
    ggplot2::theme(axis.text.x = ggtext::element_markdown(angle = 0, family = "mono"))
  rich_labels <- function(g) {
    children <- if (inherits(g, "gtable")) g$grobs else g$children
    c(if (inherits(g, "richtext_grob")) list(g), unlist(lapply(children, rich_labels), recursive = FALSE))
  }
  for (axis in c("x", "y")) for (mode in c("tile", "text")) {
    input <- if (axis == "x") p else {
      ggplot2::ggplot(p$data, ggplot2::aes(value, category)) +
        ggplot2::geom_col(orientation = "y") +
        ggplot2::scale_y_discrete(labels = c(A = "<b>A</b>", B = "<i>B</i>", C = "C")) +
        ggplot2::theme(axis.text.y = ggtext::element_markdown(angle = 0, family = "mono"))
    }
    q <- fmt_axisTile(input, axis_tile_colors, mode = mode, axis = axis, text_angle = 0,
                      text_color = "black")
    g <- if (inherits(q, "patchwork")) patchwork::patchworkGrob(q) else ggplot2::ggplotGrob(q)
    rich <- rich_labels(g)
    expect_length(rich, 1L)
    expect_identical(rich[[1]]$gp$fontfamily, "mono")
    labels <- axis_tile_text(g)
    index <- match(c("A", "B", "C"), labels$label)
    expect_false(anyNA(index))
    expect_equal(labels$colour[index], if (mode == "text") unname(axis_tile_colors) else rep("black", 3))
  }
})

test_that("axis tile bounds retain decoration required by native guides", {
  native <- ggplot2::guide_axis()
  guide <- ggplot2::ggproto(NULL, native,
    transform = function(params, coord, panel_params) {
      if (is.null(params$decor)) stop("Axis decoration is required")
      native$transform(params, coord, panel_params)
    })
  p <- axis_tile_plot() + ggplot2::guides(x = guide)
  q <- fmt_axisTile(p, axis_tile_colors)
  expect_no_error(ggplot2::ggplotGrob(q))
})

test_that("collected axes retain one color strip per retained guide", {
  withr::local_pdf(file = NULL)
  p <- axis_tile_plot()
  q <- fmt_axisTile((p / p) + patchwork::plot_layout(axes = "collect_x"), axis_tile_colors)
  g <- patchwork::patchworkGrob(q)
  expect_equal(nrow(axis_tile_rects(g)), 3L)
  expect_equal(sum(axis_tile_text(g)$label %in% c("A", "B", "C")), 3L)
  expect_no_error(grid::grid.draw(g))
  vertical <- ggplot2::ggplot(p$data, ggplot2::aes(value, category)) +
    ggplot2::geom_col(orientation = "y")
  q <- fmt_axisTile((vertical | vertical) + patchwork::plot_layout(axes = "collect_y"),
                    axis_tile_colors, axis = "y")
  expect_equal(nrow(axis_tile_rects(patchwork::patchworkGrob(q))), 3L)
  hidden <- fmt_axisTile((p / p) + patchwork::plot_layout(axes = "collect_x"),
                         axis_tile_colors, show_text = FALSE)
  expect_equal(nrow(axis_tile_rects(patchwork::patchworkGrob(hidden))), 3L)
  a <- fmt_axisTile(p, axis_tile_colors)
  b <- fmt_axisTile(p, axis_tile_colors[c("C", "B", "A")] |> stats::setNames(c("A", "B", "C")))
  different <- (a / b) + patchwork::plot_layout(axes = "collect_x")
  expect_equal(nrow(axis_tile_rects(patchwork::patchworkGrob(different))), 6L)
  expect_equal(sum(axis_tile_text(patchwork::patchworkGrob(different))$label %in% c("A", "B", "C")), 6L)
  for (side in c("top", "bottom")) {
    input <- (p + ggplot2::scale_x_discrete(position = side)) /
      (p + ggplot2::scale_x_discrete(position = side))
    q <- fmt_axisTile(input + patchwork::plot_layout(axes = "collect_x"), axis_tile_colors)
    expect_equal(nrow(axis_tile_rects(patchwork::patchworkGrob(q))), 3L)
  }
})

test_that("colors whose names match no axis value warn once per formatted plot", {
  grob <- function(q) {
    if (inherits(q, "patchwork")) patchwork::patchworkGrob(q) else ggplot2::ggplotGrob(q)
  }
  p <- axis_tile_plot()
  for (mode in c("tile", "text")) {
    q <- fmt_axisTile(p, c(a = "red", b = "blue"), mode = mode)
    expect_warning(grob(q), "match the x-axis values")
    expect_no_warning(grob(q))
  }
  flipped <- fmt_axisTile(p + ggplot2::coord_flip(), c(a = "red"), axis = "y")
  expect_warning(grob(flipped), "match the y-axis values")
  expect_no_warning(grob(fmt_axisTile(p, axis_tile_colors["A"])))
  # A panel of a free scale may show none of the colored values.
  d <- data.frame(category = c("A", "B", "D", "E"), value = 1:4,
                  panel = rep(c("p1", "p2"), each = 2))
  facetted <- ggplot2::ggplot(d, ggplot2::aes(category, value)) + ggplot2::geom_col()
  expect_no_warning(grob(fmt_axisTile(
    facetted + ggplot2::facet_wrap(~panel, scales = "free_x"), axis_tile_colors)))
  expect_no_warning(grob(fmt_axisTile(
    facetted + ggplot2::facet_wrap(~panel), axis_tile_colors)))
})

test_that("text styling defaults keep the plot's axis text style", {
  grob <- function(q) {
    if (inherits(q, "patchwork")) patchwork::patchworkGrob(q) else ggplot2::ggplotGrob(q)
  }
  label_style <- function(g) {
    labels <- axis_tile_text(g)
    labels[match(c("A", "B", "C"), labels$label), ]
  }
  fonts <- function(g) {
    own <- if (inherits(g, "text") && any(g$label %in% c("A", "B", "C"))) g$gp$font
    children <- if (inherits(g, "gtable")) g$grobs else g$children
    c(own, unlist(lapply(children, fonts), use.names = FALSE))
  }
  styles <- c("text_size", "text_face", "text_angle", "text_color")
  expect_identical(as.list(formals(fmt_axisTile))[styles],
                   stats::setNames(vector("list", 4L), styles))
  styled <- axis_tile_plot() + ggplot2::theme(axis.text.x = ggplot2::element_text(
    size = 14, colour = "blue", face = "bold"))
  native_grob <- ggplot2::ggplotGrob(styled)
  native <- label_style(native_grob)
  for (mode in c("tile", "text")) {
    g <- grob(fmt_axisTile(styled, axis_tile_colors, mode = mode))
    labels <- label_style(g)
    for (field in c("size", "angle", "hjust", "vjust")) {
      expect_equal(labels[[field]], native[[field]])
    }
    expect_equal(labels$colour,
                 if (mode == "text") unname(axis_tile_colors) else native$colour)
    expect_equal(unique(fonts(g)), unique(fonts(native_grob)))
  }
  partial <- label_style(grob(fmt_axisTile(styled, axis_tile_colors["A"], mode = "text")))
  expect_equal(partial$colour, c(axis_tile_colors[["A"]], "blue", "blue"))
  explicit <- grob(fmt_axisTile(styled, axis_tile_colors, text_size = 9, text_face = "plain",
                                text_angle = 45, text_color = "purple"))
  labels <- label_style(explicit)
  expect_equal(labels$size, rep(9, 3))
  expect_equal(labels$angle, rep(45, 3))
  expect_equal(c(labels$hjust[1], labels$vjust[1]), c(1, 1))
  expect_equal(labels$colour, rep("purple", 3))
  expect_equal(unique(fonts(explicit)), 1L)
})

test_that("tile mode returns the input container type", {
  p <- axis_tile_plot()
  q <- fmt_axisTile(p, axis_tile_colors)
  expect_s3_class(q, "ggplot")
  expect_false(inherits(q, "patchwork"))
  expect_equal(nrow(axis_tile_rects(ggplot2::ggplotGrob(q))), 3L)
  listed <- fmt_axisTile(list(a = p, b = p | p), axis_tile_colors)
  expect_named(listed, c("a", "b"))
  expect_false(inherits(listed$a, "patchwork"))
  expect_s3_class(listed$b, "patchwork")
  # Formatted plots still combine with their own strips.
  expect_equal(nrow(axis_tile_rects(patchwork::patchworkGrob(q | q))), 6L)
})

test_that("axis tiles render when zoom clips every category", {
  d <- data.frame(x = letters[1:3], y = 1:3)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  colors <- c(a = "red", b = "blue", c = "green")
  for (flip in c(FALSE, TRUE)) {
    view <- if (flip) ggplot2::coord_flip(xlim = c(10, 11)) else ggplot2::coord_cartesian(xlim = c(10, 11))
    plot <- fmt_axisTile(p + view, colors = colors, axis = if (flip) "y" else "x")
    expect_s3_class(ggplot2::ggplotGrob(plot), "gtable")
  }
})

test_that("axis tile panels share one global theme lookup", {
  p <- axis_tile_plot()
  original <- ggplot2::theme_get
  calls <- 0L
  local_mocked_bindings(theme_get = function() {
    calls <<- calls + 1L
    original()
  }, .package = "ggplot2")
  q <- fmt_axisTile(list(p, p), colors = axis_tile_colors)
  expect_identical(calls, 1L)
  expect_true(all(vapply(q, function(plot) inherits(plot$guides$guides$x, "AxisTileGuide"), logical(1L))))
})

test_that("repeated axis tile settings keep one guide prototype", {
  p <- axis_tile_plot()
  first <- fmt_axisTile(p, axis_tile_colors)
  repeated <- fmt_axisTile(first, axis_tile_colors)
  expect_true(identical(repeated$guides$guides$x, first$guides$guides$x))
  expect_identical(repeated$facet, first$facet)
  changed <- fmt_axisTile(repeated, rev(axis_tile_colors))
  direct <- fmt_axisTile(p, rev(axis_tile_colors))
  rects <- function(p) {
    out <- axis_tile_rects(ggplot2::ggplotGrob(p))
    rownames(out) <- NULL
    out
  }
  expect_identical(rects(changed), rects(direct))
})

test_that("axis tiles survive adding and hiding synthetic strips", {
  skip_if_not_installed("ggh4x")
  p <- axis_tile_plot()
  tiled <- fmt_axisTile(p, axis_tile_colors)
  for (output in list(fmt_strip(tiled, label = "Header"),
                      fmt_strip2(tiled, top_label = "Header", top_right_fill = NULL))) {
    expect_s3_class(output$facet, "AxisTileFacet")
    expect_equal(nrow(axis_tile_rects(ggplot2::ggplotGrob(output))), 3L)
    hidden <- fmt_strip(output, strip = FALSE)
    expect_equal(nrow(axis_tile_rects(ggplot2::ggplotGrob(hidden))), 3L)
  }
})

test_that("axis tile guides omit unrelated baseline theme elements", {
  p <- ggplot2::ggplot(data.frame(g = c("A", "B"), y = 1:2), ggplot2::aes(g, y)) +
    ggplot2::geom_point() + ggplot2::theme(plot.title = ggplot2::element_text(colour = "navy"))
  gt <- ggplot2::guide_axis(
    theme = ggplot2::theme(axis.text.x = ggplot2::element_text(colour = "purple")))
  p <- p + ggplot2::guides(x = gt)
  q <- fmt_axisTile(p, c(A = "red", B = "blue"))
  baseline <- q$guides$guides$x$params$axis_tile$theme
  expect_null(baseline$plot.title)
  expect_identical(baseline$axis.text.x$colour, "purple")
  expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
})

test_that("changed axis tiles keep the guide prototype depth fixed", {
  p <- ggplot2::ggplot(data.frame(g = c("A", "B"), y = 1:2), ggplot2::aes(g, y)) +
    ggplot2::geom_point()
  depth <- function(guides) {
    n <- 1L
    while (is.function(guides$super) && !is.null(guides$super())) {
      guides <- guides$super()
      n <- n + 1L
    }
    n
  }
  q <- fmt_axisTile(p, c(A = "red", B = "blue"), tile_height = .7)
  initial_depth <- depth(q$guides)
  for (height in c(.5, .8, .6)) {
    out <- fmt_axisTile(q, c(A = "blue", B = "red"), tile_height = height)
    expect_identical(depth(out$guides), initial_depth)
    expect_identical(out$guides$guides$x$params$axis_tile$tile_height, height)
    q <- out
  }
  expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
})

test_that("complete axis tiles reuse their unfiltered bounds and labels", {
  fn <- .axis_tile_guide
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, i, ...) {
    if (is.atomic(x) && !missing(i) && is.logical(i) &&
        length(x) == 200L && length(i) == 200L && all(i)) stop("copied complete axis tile bounds")
    base::"["(x, i, ...)
  }
  environment(fn) <- env
  settings <- list(mode = "tile", colors = c(A = "red", B = "blue"),
    tile_border = "white", tile_border_width = .2, tile_width = .05, tile_height = .05)
  parent <- ggplot2::ggproto(NULL, ggplot2::GuideAxis)
  key <- data.frame(.fmt_lower = seq(0, .995, by = .005),
    .fmt_upper = seq(.005, 1, by = .005), .value = rep(c("A", "B"), 100L))
  draw <- function(guide, key) guide$build_ticks(key, list(), list(vertical = FALSE, position = "bottom"))
  for (k in list(key, transform(key, .fmt_upper = replace(.fmt_upper, 1L, 0)))) {
    actual <- draw(fn(parent, settings), k)
    expected <- draw(.axis_tile_guide(parent, settings), k)
    expect_identical(actual$x, expected$x)
    expect_identical(actual$width, expected$width)
    expect_identical(actual$gp, expected$gp)
  }
})

test_that("axis coverage checks use trained plain character labels", {
  parent <- ggplot2::ggproto(NULL, ggplot2::GuideAxis)
  fn <- .axis_tile_guide
  env <- new.env(parent = environment(fn))
  env$as.character <- function(x, ...) {
    if (is.character(x) && length(x) > 1L) stop("converted complete plain axis labels again")
    base::as.character(x, ...)
  }
  environment(fn) <- env
  scale <- ggplot2::scale_x_discrete()
  scale$train(letters[1:15])
  settings <- list(mode = "tile", colors = stats::setNames(rep("red", 15L), letters[1:15]),
    check_names = TRUE, axis = "x")
  expect_identical(fn(parent, settings)$extract_key(scale, "x"),
    .axis_tile_guide(parent, settings)$extract_key(scale, "x"))
  settings$colors <- c(unobserved = "red")
  expect_warning(fn(parent, settings)$extract_key(scale, "x"), "match no|No names")
})

test_that("axis tile replacement does not force other guide bindings", {
  p <- ggplot2::ggplot(data.frame(x = c("A", "B"), y = 1:2), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  original <- fmt_axisTile(p, c(A = "red", B = "blue"))
  guide <- original$guides
  delayedAssign("unrelated", stop("forced unrelated axis guide binding"), assign.env = guide)
  edited <- fmt_axisTile(original, c(A = "red", B = "green"))
  expect_identical(edited$guides$guides$x$params$axis_tile$colors, c(A = "red", B = "green"))
  expect_identical(original$guides$guides$x$params$axis_tile$colors, c(A = "red", B = "blue"))
  expect_no_error(ggplot2::ggplotGrob(edited))
})

test_that("axis tiles accept named standard guide values", {
  p <- axis_tile_plot()
  reference <- fmt_axisTile(p + ggplot2::scale_x_discrete(guide = "axis"), axis_tile_colors)
  named <- fmt_axisTile(p + ggplot2::scale_x_discrete(guide = c(config = "axis")), axis_tile_colors)
  expect_s3_class(named$guides$guides$x, "AxisTileGuide")
  actual <- axis_tile_rects(ggplot2::ggplotGrob(named))
  expected <- axis_tile_rects(ggplot2::ggplotGrob(reference))
  rownames(expected) <- NULL
  if (!is.null(actual)) rownames(actual) <- NULL
  expect_identical(actual, expected)
})

test_that("axis tiles preserve native axis caps at selected breaks", {
  p <- ggplot2::ggplot(data.frame(g = LETTERS[1:4], y = 1:4), ggplot2::aes(g, y)) +
    ggplot2::geom_col() + ggplot2::scale_x_discrete(breaks = c("B", "C"), guide = ggplot2::guide_axis(cap = "both"))
  q <- fmt_axisTile(p, c(A = "red", B = "blue", C = "green", D = "purple"))
  scale <- ggplot2::ggplot_build(p)$layout$panel_scales_x[[1L]]
  train <- function(guide) {
    params <- guide$params
    params$position <- "bottom"
    guide$train(params = params, scale = scale, aesthetic = "x")
  }
  native <- train(p$scales$get_scales("x")$guide)
  tiled <- train(q$guides$guides$x)
  expect_identical(tiled$decor, native$decor)
  expect_equal(nrow(tiled$key), 4L)
  expect_equal(as.numeric(tiled$decor$x), c(2, 3))
})

test_that("axis tile labels reach the native guide in explicit break order", {
  seen <- new.env(parent = emptyenv())
  guide <- ggplot2::guide_axis(n.dodge = 2L)
  guide$build_labels <- function(key, elements, params) {
    seen$order <- as.character(key$.value)
    ggplot2::GuideAxis$build_labels(key, elements, params)
  }
  breaks <- c("D", "B", "A", "C")
  p <- ggplot2::ggplot(data.frame(g = LETTERS[1:4], y = 1:4), ggplot2::aes(g, y)) +
    ggplot2::geom_col() + ggplot2::scale_x_discrete(breaks = breaks, guide = guide)
  invisible(ggplot2::ggplotGrob(p))
  expect_identical(seen$order, breaks)
  q <- fmt_axisTile(p, c(A = "red", B = "blue", C = "green", D = "purple"))
  invisible(ggplot2::ggplotGrob(q))
  expect_identical(seen$order, breaks)
})

test_that("complete axis tile colors skip empty fallback assignments", {
  fn <- .axis_tile_guide
  environment(fn) <- list2env(list("[<-" = function(x, i, ..., value) {
    if (identical(value, "grey70") && is.logical(i) && !any(i)) stop("assigned unused fallback axis colors")
    base::"[<-"(x, i, ..., value = value)
  }), parent = environment(fn))
  local_mocked_bindings(.axis_tile_guide = fn)
  expect_true(nrow(axis_tile_rects(ggplot2::ggplotGrob(fmt_axisTile(axis_tile_plot(), axis_tile_colors)))) > 0L)
})

test_that("tile axes with no breaks skip empty label lookups", {
  f <- .axis_tile_guide
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(x, c("a", "b")) && is.null(table)) stop("matched an axis without break labels")
    base::match(x, table, ...)
  }), parent = environment(f))
  parent <- ggplot2::ggproto(NULL, ggplot2::GuideAxis, extract_key = function(...) NULL)
  scale <- ggplot2::scale_x_discrete(limits = c("a", "b"), breaks = NULL)
  guide <- f(parent, list(mode = "tile", check_names = FALSE))
  key <- guide$extract_key(scale, "x")
  expect_identical(key$.value, c("a", "b"))
  expect_identical(key$.fmt_label, c(FALSE, FALSE))
  expect_identical(key$.fmt_break_at, rep(NA_integer_, 2L))
})

test_that("tile axes share baseline theme field names across edited plots", {
  fn <- fmt_axisTile
  calls <- 0L
  environment(fn) <- list2env(list(paste0 = function(..., collapse = NULL, recycle0 = FALSE) {
    if (identical(substitute(list(...)), quote(list("axis.text.", c("x.top", "x.bottom", "y.left", "y.right")))))
      calls <<- calls + 1L
    base::paste0(..., collapse = collapse, recycle0 = recycle0)
  }), parent = environment(fn))
  d <- data.frame(x = c("a", "b"), y = c(1, 2))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_col()
  result <- fn(list(p, p, p), colors = c(a = "red", b = "blue"))
  expect_true(all(vapply(result, function(q) inherits(q$guides$guides$x, "AxisTileGuide"), logical(1))))
  expect_identical(calls, 1L)
})

test_that("axis tile plot batches merge only changed plot and guide themes", {
  a <- axis_tile_plot()
  b <- a + ggplot2::theme(axis.text.x = ggplot2::element_text(size = 15))
  c <- b + ggplot2::guides(x = ggplot2::guide_axis(
    theme = ggplot2::theme(axis.text.x = ggplot2::element_text(size = 20))))
  fn <- fmt_axisTile
  merges <- 0L
  environment(fn) <- list2env(list(as.list = function(x, ...) {
    if (inherits(x, "theme")) merges <<- merges + 1L
    base::as.list(x, ...)
  }), parent = environment(fn))
  plots <- list(a, a, b, b, c, c)
  out <- fn(plots, axis_tile_colors)
  expect_equal(merges, 3L)
  axis_theme <- function(p) p$guides$guides$x$params$axis_tile$theme
  expect_identical(lapply(out, axis_theme),
    lapply(lapply(plots, fmt_axisTile, colors = axis_tile_colors), axis_theme))
  expect_equal(axis_theme(out[[3L]])$axis.text.x$size, 15)
  expect_equal(axis_theme(out[[5L]])$axis.text.x$size, 20)
})

test_that("Axis tiles respect a disabled scale guide and an explicit guide override", {
  p <- axis_tile_plot() + ggplot2::scale_x_discrete(guide = NULL)
  colors <- c(A = "red", B = "blue", C = "green")
  bottom <- function(p) {
    g <- ggplot2::ggplotGrob(p)
    g$grobs[[match("axis-b", g$layout$name)]]
  }
  expect_s3_class(bottom(p), "zeroGrob")
  expect_s3_class(bottom(fmt_axisTile(p, colors)), "zeroGrob")
  override <- p + ggplot2::guides(x = ggplot2::guide_axis())
  expect_s3_class(bottom(fmt_axisTile(override, colors)), "absoluteGrob")
})

test_that("Complete ordered axis tile guides reuse trained labels directly", {
  f <- .axis_tile_guide
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(values)) && identical(x, as.vector(table)))
      stop("matched aligned axis tile breaks")
    base::match(x, table, ...)
  }), parent = environment(f))
  parent <- ggplot2::ggproto(NULL, ggplot2::GuideAxis)
  values <- sprintf("category%03d", seq_len(128L))
  scale <- ggplot2::scale_x_discrete()
  scale$train(values)
  settings <- list(mode = "tile", check_names = FALSE)
  run <- function(fn) fn(parent, settings)$extract_key(scale, "x")
  expect_identical(run(f), run(.axis_tile_guide))
  expect_identical(run(f)$.fmt_break_at, seq_along(values))
})

test_that("Axis text formatting skips limits when colours need no name check", {
  scale <- ggplot2::scale_x_discrete()
  scale$train(letters[1:4])
  parent <- ggplot2::guide_axis()
  calls <- 0L
  limits <- scale$get_limits
  scale$get_limits <- function(...) {
    calls <<- calls + 1L
    limits(...)
  }
  expected <- parent$extract_key(scale, "x")
  native_calls <- calls
  calls <- 0L
  guide <- .axis_tile_guide(parent, list(mode = "text", check_names = FALSE))
  expect_identical(guide$extract_key(scale, "x"), expected)
  expect_identical(calls, native_calls, info = "queried limits after constructing the text key")
})

test_that("Reordered unique axis tiles reuse their existing key positions", {
  limits <- c("z", "m", "a")
  scale <- ggplot2::scale_x_discrete(limits = limits)
  scale$train(limits)
  parent <- ggplot2::guide_axis()
  settings <- list(mode = "tile", check_names = FALSE)
  want <- .axis_tile_guide(parent, settings)$extract_key(scale, "x")
  f <- .axis_tile_guide
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(values)) && identical(substitute(table), quote(key$.value)))
      stop("matched unique reordered axis tile keys again")
    base::match(x, table, ...)
  }), parent = environment(f))
  expect_identical(f(parent, settings)$extract_key(scale, "x"), want)
  expect_identical(want$.label, limits)
})

test_that("Native axis tiles transform decorative ticks only once", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(factor(cyl), mpg)) +
    ggplot2::geom_point() + ggplot2::scale_x_discrete()
  col <- stats::setNames(c("red", "green", "blue"), c("4", "6", "8"))
  counts <- 0L
  munch <- getFromNamespace("coord_munch", "ggplot2")
  testthat::local_mocked_bindings(coord_munch = function(...) {
    counts <<- counts + 1L
    munch(...)
  }, .package = "ggplot2")
  for (flip in c(FALSE, TRUE)) {
    native <- if (flip) p + ggplot2::coord_flip() else p
    counts <- 0L
    base <- ggplot2::ggplotGrob(native)
    expected <- counts
    counts <- 0L
    tile <- ggplot2::ggplotGrob(fmt_axisTile(native, col, mode = "tile", axis = "x"))
    ordinary <- tile$layout$name[!startsWith(tile$layout$name, "panel-axis-tile")]
    expect_identical(ordinary, base$layout$name)
    expect_identical(counts, expected, info = "retransformed axis decorations for tile boundaries")
  }
})

test_that("Reusing one axis tile grob draws strip tiles in both table cells", {
  skip_if_not_installed("ragg")
  skip_if_not_installed("png")
  d <- data.frame(x = rep(c("a", "b"), each = 3L), y = 1:6)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() + ggplot2::theme_minimal()
  g <- grob_as(fmt_axisTile(p, c(a = "red", b = "red"), show_text = FALSE))
  paired <- gtable::gtable_matrix("paired", matrix(list(g, g), nrow = 1L),
    widths = grid::unit(c(1, 1), "null"), heights = grid::unit(1, "null"))
  path <- tempfile(fileext = ".png")
  withr::defer(unlink(path))
  ragg::agg_png(path, width = 640, height = 300, units = "px", background = "white")
  device <- grDevices::dev.cur()
  tryCatch(grid::grid.draw(paired), finally = grDevices::dev.off(device))
  pixels <- png::readPNG(path)
  red <- pixels[, , 1L] > .9 & pixels[, , 2L] < .15 & pixels[, , 3L] < .15
  expect_gt(sum(red[, 1:320]), 100)
  expect_gt(sum(red[, 321:640]), 100)
  expect_equal(sum(red[, 1:320]), sum(red[, 321:640]), tolerance = .04)
})

test_that("Axis tile palettes validate repeated colours from a compact dictionary", {
  data <- data.frame(x = factor(c("a", "b")), y = 1:2)
  p <- ggplot2::ggplot(data, ggplot2::aes(x, y)) + ggplot2::geom_col()
  colors <- stats::setNames(rep(c("red", "navy"), 750L),
                            c("a", "b", paste0("label", 3:1500)))
  decode <- grDevices::col2rgb
  local_mocked_bindings(col2rgb = function(col, ...) {
    if (length(col) == length(colors)) stop("decoded every repeated axis tile colour")
    decode(col, ...)
  }, .package = "grDevices")
  expect_no_error(fmt_axisTile(p, colors))
  colors[[1000L]] <- "bad-literal"
  expect_error(fmt_axisTile(p, colors), "must contain valid R colours")
})

test_that("Axis tiles see literal mapped data even on an empty source", {
  skip_if_not_installed("patchwork")
  p <- ggplot2::ggplot(data.frame(), ggplot2::aes(x = c("A", "B"), y = c(1, 3))) +
    ggplot2::geom_point()
  expect_equal(nrow(ggplot2::layer_data(p)), 2)
  out <- fmt_axisTile(p, c(A = "red", B = "blue"))
  expect_s3_class(out$guides$guides$x, "AxisTileGuide")
  expect_s3_class(ggplot2::ggplotGrob(out), "gtable")
  blank <- ggplot2::ggplot(data.frame(x = character(), y = numeric()),
                            ggplot2::aes(.data$x, .data[["y"]])) + ggplot2::geom_point()
  expect_identical(fmt_axisTile(blank, c(A = "red")), blank)
})

test_that("A later blank axis text theme is honored by partial tile palettes", {
  d <- data.frame(x = rep(c("A", "B", "C"), 2L), y = 1:6)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  blank <- ggplot2::theme(axis.text.x = ggplot2::element_blank())
  before <- ggplot2::ggplotGrob(p + blank)
  after <- ggplot2::ggplotGrob(fmt_axisTile(p, c(A = "red"), mode = "text") + blank)
  axis <- function(g) g$grobs[[match("axis-b", g$layout$name)]]
  expected <- axis(before)
  actual <- axis(after)
  expect_identical(actual[["childrenOrder"]], expected[["childrenOrder"]])
  native_text <- function(g) if (inherits(g, "text")) g$label else
    unlist(lapply(c(g$grobs, as.list(g$children)), native_text), use.names = FALSE)
  expect_length(native_text(actual), 0L)
  expect_length(native_text(axis(ggplot2::ggplotGrob(fmt_axisTile(p, c(A = "red"), mode = "text")))), 3L)
})

test_that("Tiles in trained palette order reuse their fill values", {
  colours <- c(A = "red", B = "blue", C = "green")
  d <- data.frame(g = c("A", "B", "C"), y = 1:3)
  p <- ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_point()
  f <- fmt_axisTile
  guide <- .axis_tile_guide
  env <- new.env(parent = environment(guide))
  env[["["]] <- function(x, i, ...) {
    if (!missing(i) && identical(x, colours) && identical(i, names(colours)))
      stop("reindexed an aligned tile palette")
    base::`[`(x, i, ...)
  }
  environment(guide) <- env
  environment(f) <- list2env(list(.axis_tile_guide = guide), parent = environment(f))
  out <- ggplot2::ggplotGrob(f(p, colours))
  tiles <- function(g) {
    if (identical(g$name, "axis-color-tiles")) return(g$gp$fill)
    unlist(lapply(c(g$grobs, as.list(g$children)), tiles), use.names = FALSE)
  }
  expect_identical(unique(tiles(out)), unname(colours))
})

test_that("Source-only plot mapping checks stop at the first computed aesthetic", {
  native <- rlang::get_expr
  local_mocked_bindings(get_expr = function(x, ...) {
    if (identical(x, quote(later_mapping))) stop("inspected a mapping after a computed aesthetic")
    native(x, ...)
  }, .package = "rlang")
  expect_false(.plot_source_columns_only(list(x = quote(x + 1), y = quote(later_mapping)), c("x", "y")))
  expect_true(.plot_source_columns_only(list(x = quote(.data$x), y = quote(.data[["y"]]), z = NULL), c("x", "y")))
})

test_that("Aligned tile breaks retain the parent guide label column", {
  keys <- sprintf("g%04d", seq_len(1100L))
  scale <- ggplot2::scale_x_discrete(labels = function(x) paste("group", x))
  scale$train(keys)
  parent <- ggplot2::guide_axis()
  settings <- list(mode = "tile", check_names = FALSE)
  f <- .axis_tile_guide
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (!missing(i) && identical(substitute(x), quote(key$.label)))
      stop("copied an already aligned axis tile label vector")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  result <- f(parent, settings)$extract_key(scale, "x")
  expected <- .axis_tile_guide(parent, settings)$extract_key(scale, "x")
  expect_identical(result, expected)
  expect_identical(result[[".label"]], paste("group", keys))
})

test_that("Ordered axis tiles avoid pairwise boundary comparisons", {

  n <- 1300L
  key <- data.frame(.value = sprintf("g%04d", seq_len(n)), .fmt_lower = (seq_len(n) - 1L) / n,
                    .fmt_upper = seq_len(n) / n)
  colors <- stats::setNames(rep(c("red", "blue"), length.out = n), key$.value)
  info <- list(mode = "tile", check_names = FALSE, colors = colors, tile_border = NA,
               tile_border_width = .3, tile_height = .15)
  f <- .axis_tile_guide
  environment(f) <- list2env(list(pmin = function(..., na.rm = FALSE) {
    expr <- paste(deparse(substitute(list(...))), collapse = " ")
    if (grepl("key$.fmt_lower, key$.fmt_upper", expr, fixed = TRUE))
      stop("computed pairwise bounds for already ordered axis tiles")
    base::pmin(..., na.rm = na.rm)
  }), parent = environment(f))
  draw <- function(fn, key) fn(ggplot2::guide_axis(), info)$build_ticks(key, list(), list(vertical = FALSE))
  wanted <- draw(.axis_tile_guide, key)
  actual <- draw(f, key)
  expect_identical(actual[c("x", "width", "gp")], wanted[c("x", "width", "gp")])
  swapped <- data.frame(.value = key$.value, .fmt_lower = key$.fmt_upper, .fmt_upper = key$.fmt_lower)
  expect_identical(draw(f, swapped)[c("x", "width", "gp")], wanted[c("x", "width", "gp")])

})
