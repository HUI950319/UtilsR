test_that("boxplot controls reject dimensional flags and option lists", {
  expect_error(fmt_boxplot(stop("plot evaluated"), inherit.aes = matrix(TRUE)), "inherit.aes")
  args <- structure(list(0.2), dim = c(1L, 1L), names = "width")
  expect_error(fmt_boxplot(stop("plot evaluated"), boxplot.args = args), "boxplot.args")
})

test_that("default boxplots match native layers without changing the caller", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  q <- fmt_boxplot(p)
  native <- p + ggplot2::geom_boxplot(width = 0.3, alpha = 0.2,
                                     na.rm = TRUE, outlier.shape = NA)
  expect_identical(ggplot2::ggplot_build(q)$data,
                   ggplot2::ggplot_build(native)$data)
  expect_length(p$layers, 1L)
  expect_identical(p$data, d)
  expect_identical(names(p$mapping), c("x", "y"))
  expect_identical(names(formals(fmt_boxplot)),
                   c("plot", "boxplot.args", "inherit.aes"))
})

test_that("independent boxplots retain explicit data and complete mappings", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  external <- data.frame(a = rep(c("c", "d"), each = 4), b = 21:28)
  args <- list(data = external, mapping = ggplot2::aes(a, b, fill = a))
  q <- fmt_boxplot(p, boxplot.args = args, inherit.aes = FALSE)
  native <- p + ggplot2::geom_boxplot(data = external,
    mapping = ggplot2::aes(a, b, fill = a), inherit.aes = FALSE,
    width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
  expect_identical(q$layers[[2L]]$data, external)
  expect_identical(q$layers[[2L]]$inherit.aes, FALSE)
  expect_equal(ggplot2::ggplot_build(q)$data[[2L]]$middle, c(22.5, 26.5))
  expect_identical(ggplot2::ggplot_build(q)$data,
                   ggplot2::ggplot_build(native)$data)
  expect_identical(args$data, external)
  expect_length(p$layers, 1L)
})

test_that("independent boxplots fill only missing position mappings", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = x)) +
    ggplot2::geom_point()
  shift <- 100
  q <- fmt_boxplot(p, list(mapping = ggplot2::aes(y = y + shift, group = x)),
                   inherit.aes = FALSE)
  expect_setequal(names(q$layers[[2L]]$mapping), c("x", "y", "group"))
  expect_equal(ggplot2::ggplot_build(q)$data[[2L]]$middle, c(105.5, 115.5))
})

test_that("explicit boxplot callbacks stay deferred until plot building", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  calls <- 0L
  callback <- function(data) {
    calls <<- calls + 1L
    transform(data, y = y + 100)
  }
  q <- fmt_boxplot(p, list(data = callback), inherit.aes = FALSE)
  expect_identical(calls, 0L)
  expect_equal(ggplot2::ggplot_build(q)$data[[2L]]$middle, c(105.5, 115.5))
  expect_identical(calls, 1L)
  q <- fmt_boxplot(p, list(data = ~ transform(.x, y = y + 100)),
                   inherit.aes = FALSE)
  expect_equal(ggplot2::ggplot_build(q)$data[[2L]]$middle, c(105.5, 115.5))
})

test_that("independent boxplots resolve data and mappings from existing layers", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  p <- ggplot2::ggplot() + ggplot2::geom_point(data = d, ggplot2::aes(x, y))
  q <- fmt_boxplot(p, inherit.aes = FALSE)
  expect_identical(q$layers[[2L]]$inherit.aes, FALSE)
  expect_equal(ggplot2::ggplot_build(q)$data[[2L]]$middle, c(5.5, 15.5))
  expect_identical(q$layers[[2L]]$data, d)
  expect_length(p$layers, 1L)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, colour = x)) +
    ggplot2::geom_point(ggplot2::aes(y = y))
  q <- fmt_boxplot(p, inherit.aes = FALSE)
  expect_setequal(names(q$layers[[2L]]$mapping), c("x", "y"))
  expect_equal(ggplot2::ggplot_build(q)$data[[2L]]$middle, c(5.5, 15.5))
  expect_null(p$mapping$y)
})

test_that("independent layers never restore unrelated parent aesthetics", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, colour = x)) +
    ggplot2::geom_point(ggplot2::aes(y = y))
  external <- data.frame(a = rep(c("c", "d"), each = 4), b = 21:28)
  q <- fmt_boxplot(p, list(data = external, mapping = ggplot2::aes(a, b)),
                   inherit.aes = FALSE)
  expect_identical(q$layers[[2L]]$inherit.aes, FALSE)
  expect_equal(ggplot2::ggplot_build(q)$data[[2L]]$middle, c(22.5, 26.5))
})

test_that("layer data callbacks remain deferred and keep mapping environments", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  calls <- 0L
  shift <- 100
  p <- ggplot2::ggplot(d, ggplot2::aes(x, colour = x)) +
    ggplot2::geom_point(ggplot2::aes(y = y + shift), data = function(data) {
      calls <<- calls + 1L
      data
    })
  q <- fmt_boxplot(p, inherit.aes = FALSE)
  expect_identical(calls, 0L)
  expect_equal(ggplot2::ggplot_build(q)$data[[2L]]$middle, c(105.5, 115.5))
  expect_identical(calls, 2L)
})

test_that("single-axis boxplots stay independent and missing sources fail clearly", {
  d <- data.frame(y = 1:12)
  p <- ggplot2::ggplot(d, ggplot2::aes(y = y)) + ggplot2::geom_blank()
  q <- fmt_boxplot(p, inherit.aes = FALSE)
  expect_identical(q$layers[[2L]]$inherit.aes, FALSE)
  expect_equal(ggplot2::ggplot_build(q)$data[[2L]]$middle, 6.5)
  expect_error(fmt_boxplot(ggplot2::ggplot(), inherit.aes = FALSE),
               "Cannot resolve boxplot data and position mappings")
})

test_that("nested patchworks format every leaf and retain layout and annotations", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  pw <- ((p / p) | p) + patchwork::plot_annotation(title = "Three plots")
  q <- fmt_boxplot(pw)
  expect_length(q[[1L]][[1L]]$layers, 2L)
  expect_length(q[[1L]][[2L]]$layers, 2L)
  expect_length(q[[2L]]$layers, 2L)
  expect_identical(q$patches$layout, pw$patches$layout)
  expect_identical(q$patches$annotation, pw$patches$annotation)
  expect_identical(q[[1L]]$patches$layout, pw[[1L]]$patches$layout)
  expect_s3_class(patchwork::patchworkGrob(q), "gtable")
  expect_length(pw[[1L]][[1L]]$layers, 1L)
  expect_length(p$layers, 1L)
})

test_that("patchwork placeholders and overlays retain their original layers", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  for (placeholder in list(patchwork::plot_spacer(), patchwork::guide_area(),
                           patchwork::wrap_elements(grid::textGrob("Note")))) {
    for (inherit in c(TRUE, FALSE)) {
      q <- fmt_boxplot(p | placeholder, inherit.aes = inherit)
      expect_length(q[[1L]]$layers, 2L)
      expect_length(q[[2L]]$layers, 0L)
      expect_identical(class(q[[2L]]), class(placeholder))
    }
  }
  pw <- p + patchwork::inset_element(p, left = 0.6, bottom = 0.6,
                                    right = 1, top = 1)
  q <- fmt_boxplot(pw)
  expect_length(q[[1L]]$layers, 2L)
  expect_identical(q[[2L]]$layers, pw[[2L]]$layers)
  expect_s3_class(patchwork::patchworkGrob(q), "gtable")
})

test_that("named plot lists retain their names and format all nested plot leaves", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  plots <- list(single = p, combined = p / p)
  q <- fmt_boxplot(plots)
  expect_identical(names(q), names(plots))
  expect_length(q$single$layers, 2L)
  expect_length(q$combined[[1L]]$layers, 2L)
  expect_length(q$combined[[2L]]$layers, 2L)
  expect_length(plots$combined[[1L]]$layers, 1L)
})

test_that("explicit outlier shapes render like native layers", {
  d <- data.frame(x = "a", y = c(1:9, 100))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_blank()
  point_shapes <- function(g) {
    shapes <- if (inherits(g, "points")) g$pch else NULL
    children <- if (inherits(g, "gtable")) g$grobs else g$children
    c(shapes, unlist(lapply(children, point_shapes), use.names = FALSE))
  }
  for (shape in list(16, 1, NA, NULL)) {
    q <- fmt_boxplot(p, list(outlier.shape = shape))
    native <- p + ggplot2::geom_boxplot(width = 0.3, alpha = 0.2,
      na.rm = TRUE, outlier.shape = shape)
    expect_identical(ggplot2::ggplot_build(q)$data,
                     ggplot2::ggplot_build(native)$data)
    expect_identical(point_shapes(ggplot2::ggplotGrob(q)),
                     point_shapes(ggplot2::ggplotGrob(native)))
  }
  expect_identical(is.na(point_shapes(ggplot2::ggplotGrob(fmt_boxplot(p)))), TRUE)
  q <- fmt_boxplot(fmt_boxplot(p, list(outlier.shape = 16)),
                   list(outlier.shape = 1))
  expect_equal(point_shapes(ggplot2::ggplotGrob(q)), c(16, 1))
})

test_that("boxplot argument lists have unique nonempty names", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  invalid <- list(1, "width", data.frame(width = 0.2), ggplot2::aes(x, y),
                  list(0.2), setNames(list(0.2), " "),
                  setNames(list(0.2), NA_character_), list(width = 0.2, width = 0.8))
  for (args in invalid) {
    expect_error(fmt_boxplot(p, args), "must be NULL or a named list")
  }
  expect_identical(ggplot2::ggplot_build(fmt_boxplot(p, NULL))$data,
                   ggplot2::ggplot_build(fmt_boxplot(p))$data)
})

test_that("boxplot inheritance flags and explicit mappings are checked at entry", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  for (inherit in list(NULL, NA, c(TRUE, FALSE), 0, 1, "TRUE", list(TRUE))) {
    expect_error(fmt_boxplot(p, inherit.aes = inherit), "single TRUE or FALSE")
  }
  for (inherit in c(TRUE, FALSE)) {
    expect_error(fmt_boxplot(p, list(mapping = list(x = quote(x), y = quote(y))),
                             inherit.aes = inherit), "boxplot.args\\$mapping")
  }
  q <- fmt_boxplot(p, list(inherit.aes = FALSE), inherit.aes = TRUE)
  expect_identical(q$layers[[2L]]$inherit.aes, TRUE)
})

test_that("non-plot gg components fail with a clear input error", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  for (invalid in list(ggplot2::theme_bw(), ggplot2::aes(x, y),
                       list(p, ggplot2::theme_bw()))) {
    expect_error(fmt_boxplot(invalid), "Input must be a ggplot|All elements in the list must be ggplot")
  }
  expect_identical(fmt_boxplot(list()), list())
})

test_that("explicit NULL position mappings remain cleared in both orientations", {
  d <- data.frame(group = rep(c("a", "b"), each = 10), value = 1:20)
  cases <- list(
    list(plot = ggplot2::ggplot(d, ggplot2::aes(group, value)) +
           ggplot2::geom_point(), mapping = ggplot2::aes(x = NULL, y = value)),
    list(plot = ggplot2::ggplot(d, ggplot2::aes(value, group)) +
           ggplot2::geom_point(), mapping = ggplot2::aes(x = value, y = NULL)))
  for (case in cases) {
    native <- case$plot + ggplot2::geom_boxplot(mapping = case$mapping,
      inherit.aes = FALSE, width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
    expected <- ggplot2::ggplot_build(native)$data
    q <- fmt_boxplot(case$plot, list(mapping = case$mapping), inherit.aes = FALSE)
    expect_identical(q$layers[[2L]]$mapping, case$mapping)
    expect_identical(ggplot2::ggplot_build(q)$data, expected)
    expect_equal(nrow(ggplot2::ggplot_build(q)$data[[2L]]), 1L)
  }
})

test_that("cleared source-layer axes do not reappear in independent overlays", {
  d <- data.frame(group = rep(c("a", "b"), each = 10), value = 1:20)
  p <- ggplot2::ggplot(mapping = ggplot2::aes(group, value)) +
    ggplot2::geom_boxplot(data = d, mapping = ggplot2::aes(x = NULL))
  q <- fmt_boxplot(p, inherit.aes = FALSE)
  expect_null(q$layers[[2L]]$mapping$x)
  expect_equal(ggplot2::ggplot_build(q)$data[[2L]]$middle, 10.5)
  expect_identical(rlang::get_expr(p$mapping$x), quote(group))
})

test_that("annotation layers are not selected as automatic boxplot samples", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  annotations <- list(
    ggplot2::annotate("text", x = "a", y = 100, label = "Note"),
    ggplot2::annotate("label", x = "a", y = 100, label = "Note"),
    ggplot2::annotate("segment", x = "a", y = 100, xend = "b", yend = 100),
    ggplot2::annotate("curve", x = "a", y = 100, xend = "b", yend = 100))
  for (annotation in annotations) {
    p <- ggplot2::ggplot() + annotation +
      ggplot2::geom_point(data = d, ggplot2::aes(x, y))
    q <- fmt_boxplot(p, inherit.aes = FALSE)
    native <- p + ggplot2::geom_boxplot(data = d, ggplot2::aes(x, y),
      inherit.aes = FALSE, width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
    expect_identical(ggplot2::ggplot_build(q)$data,
                     ggplot2::ggplot_build(native)$data)
    expect_equal(ggplot2::ggplot_build(q)$data[[3L]]$middle, c(5.5, 15.5))
  }
})

test_that("annotations do not replace valid single-axis boxplot sources", {
  d <- data.frame(y = 1:20)
  p <- ggplot2::ggplot(d, ggplot2::aes(y = y)) + ggplot2::geom_boxplot()
  for (annotation in list(
    ggplot2::annotate("text", x = 1, y = 100, label = "Note"),
    ggplot2::annotate("label", x = 1, y = 100, label = "Note"),
    ggplot2::annotate("segment", x = 1, y = 100, xend = 2, yend = 100),
    ggplot2::annotate("curve", x = 1, y = 100, xend = 2, yend = 100))) {
    q <- fmt_boxplot(p + annotation, inherit.aes = FALSE)
    expect_equal(ggplot2::ggplot_build(q)$data[[3L]]$middle, 10.5)
    expect_null(q$layers[[3L]]$mapping$x)
  }
})

test_that("explicit data and mappings work on annotation-only plots", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  p <- ggplot2::ggplot() + ggplot2::annotate("text", x = "a", y = 100, label = "Note")
  q <- fmt_boxplot(p, list(data = d, mapping = ggplot2::aes(x, y)),
                   inherit.aes = FALSE)
  expect_identical(q$layers[[2L]]$data, d)
  expect_equal(ggplot2::ggplot_build(q)$data[[2L]]$middle, c(5.5, 15.5))
})

test_that("unused incompatible parent data do not block valid sample layers", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  shift <- 100
  mappings <- list(ggplot2::aes(x, y),
                   ggplot2::aes(x, .data[["y"]] + .env$shift))
  for (mapping in mappings) {
    p <- ggplot2::ggplot(data.frame(x = "a"), mapping) +
      ggplot2::geom_point(data = d)
    q <- fmt_boxplot(p, inherit.aes = FALSE)
    native <- p + ggplot2::geom_boxplot(data = d, mapping = mapping,
      inherit.aes = FALSE, width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
    expect_equal(nrow(ggplot2::ggplot_build(p)$data[[1L]]), 20L)
    expect_identical(q$layers[[2L]]$data, d)
    expect_identical(ggplot2::ggplot_build(q)$data,
                     ggplot2::ggplot_build(native)$data)
  }
})

test_that("empty automatic data are skipped but explicit empty data are retained", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  p <- ggplot2::ggplot(d[FALSE, ], ggplot2::aes(x, y)) +
    ggplot2::geom_blank() + ggplot2::geom_point(data = d)
  q <- fmt_boxplot(p, inherit.aes = FALSE)
  expect_equal(ggplot2::ggplot_build(q)$data[[3L]]$middle, c(5.5, 15.5))
  q <- fmt_boxplot(p, list(data = d[FALSE, ]), inherit.aes = FALSE)
  expect_identical(q$layers[[3L]]$data, d[FALSE, ])
  expect_equal(nrow(ggplot2::ggplot_build(q)$data[[3L]]), 0L)
})

test_that("source resolution follows the data and position mappings actually used", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  selected <- subset(d, y > 10)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point(data = selected)
  q <- fmt_boxplot(p, inherit.aes = FALSE)
  expect_identical(q$layers[[2L]]$data, selected)
  expect_equal(ggplot2::ggplot_build(q)$data[[2L]]$middle, 15.5)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) +
    ggplot2::geom_point(ggplot2::aes(y = y + 100))
  q <- fmt_boxplot(p, inherit.aes = FALSE)
  expect_equal(ggplot2::ggplot_build(q)$data[[2L]]$middle, c(105.5, 115.5))
  expect_identical(rlang::get_expr(p$mapping$y), quote(y))
})

test_that("automatic layer callbacks are selected without eager evaluation", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  calls <- 0L
  p <- ggplot2::ggplot(data.frame(x = "a"), ggplot2::aes(x, y)) +
    ggplot2::geom_point(data = function(data) {
      calls <<- calls + 1L
      d
    })
  q <- fmt_boxplot(p, inherit.aes = FALSE)
  expect_identical(calls, 0L)
  expect_equal(ggplot2::ggplot_build(q)$data[[2L]]$middle, c(5.5, 15.5))
  expect_identical(calls, 2L)
})

test_that("identity boxplot statistics retain complete summary mappings", {
  d <- data.frame(group = rep(c("a", "b"), each = 10), value = 1:20)
  summaries <- data.frame(group = c("a", "b"), low = c(1, 11),
    q1 = c(3, 13), mid = c(5.5, 15.5), q3 = c(8, 18), high = c(10, 20))
  cases <- list(
    list(plot = ggplot2::ggplot(d, ggplot2::aes(group, value)) +
           ggplot2::geom_point(), orientation = "x",
         mapping = ggplot2::aes(x = group, ymin = low, lower = q1,
                               middle = mid, upper = q3, ymax = high)),
    list(plot = ggplot2::ggplot(d, ggplot2::aes(value, group)) +
           ggplot2::geom_point(), orientation = "y",
         mapping = ggplot2::aes(y = group, xmin = low, xlower = q1,
                               xmiddle = mid, xupper = q3, xmax = high)))
  for (case in cases) {
    for (stat in list("identity", ggplot2::StatIdentity)) {
      args <- list(data = summaries, mapping = case$mapping, stat = stat,
                   orientation = case$orientation)
      q <- fmt_boxplot(case$plot, args, inherit.aes = FALSE)
      native <- case$plot + do.call(ggplot2::geom_boxplot,
        c(args, list(inherit.aes = FALSE, width = 0.3, alpha = 0.2,
                     na.rm = TRUE, outlier.shape = NA)))
      expect_identical(q$layers[[2L]]$mapping, case$mapping)
      expect_identical(ggplot2::ggplot_build(q)$data,
                       ggplot2::ggplot_build(native)$data)
    }
  }
})

test_that("identity boxplot data callbacks remain deferred", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  summaries <- data.frame(x = c("a", "b"), low = c(1, 11),
    q1 = c(3, 13), mid = c(5.5, 15.5), q3 = c(8, 18), high = c(10, 20))
  mapping <- ggplot2::aes(x = x, ymin = low, lower = q1,
                          middle = mid, upper = q3, ymax = high)
  calls <- 0L
  q <- fmt_boxplot(p, list(stat = "identity", mapping = mapping,
    data = function(data) { calls <<- calls + 1L; summaries }), inherit.aes = FALSE)
  expect_identical(calls, 0L)
  expect_equal(ggplot2::ggplot_build(q)$data[[2L]]$middle, summaries$mid)
  expect_identical(calls, 1L)
  q <- fmt_boxplot(p, list(stat = "identity", mapping = mapping,
                           data = ~ summaries), inherit.aes = FALSE)
  expect_equal(ggplot2::ggplot_build(q)$data[[2L]]$middle, summaries$mid)
})

test_that("unknown argument names do not partially match boxplot controls", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  cases <- list(
    list(args = list(dataset = transform(d, y = y + 100)), expected = list()),
    list(args = list(mapping_extra = ggplot2::aes(x, y + 100)), expected = list()),
    list(args = list(mapping_extra = 1), expected = list()),
    list(args = list(mapping = ggplot2::aes(y = y + 100), stat_extra = "identity"),
         expected = list(mapping = ggplot2::aes(y = y + 100))))
  for (case in cases) {
    reference <- fmt_boxplot(p, case$expected, inherit.aes = FALSE)
    expect_warning(q <- fmt_boxplot(p, case$args, inherit.aes = FALSE),
                   "Ignoring unknown parameters")
    expect_identical(q$layers[[2L]]$data, reference$layers[[2L]]$data)
    expect_identical(ggplot2::ggplot_build(q)$data,
                     ggplot2::ggplot_build(reference)$data)
  }
})

test_that("unknown data callbacks are never used as layer data", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  calls <- 0L
  expect_warning(q <- fmt_boxplot(p, list(dataset = function(data) {
    calls <<- calls + 1L
    transform(data, y = y + 100)
  }), inherit.aes = FALSE), "Ignoring unknown parameters")
  expect_equal(ggplot2::ggplot_build(q)$data[[2L]]$middle, c(5.5, 15.5))
  expect_identical(calls, 0L)
})

test_that("native statistical and layer arguments remain available", {
  d <- data.frame(x = "a", y = c(1:9, 20))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  q <- fmt_boxplot(p, list(coef = 1, position = "identity", show.legend = FALSE),
                   inherit.aes = FALSE)
  native <- p + ggplot2::geom_boxplot(mapping = ggplot2::aes(x, y), data = d,
    coef = 1, position = "identity", show.legend = FALSE, inherit.aes = FALSE,
    width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
  expect_identical(ggplot2::ggplot_build(q)$data,
                   ggplot2::ggplot_build(native)$data)
})

test_that("explicit data do not restore unused parent position mappings", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  samples <- data.frame(a = d$x, b = d$y + 100)
  for (external in list(transform(samples, x = a, y = b + 100), samples)) {
    p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) +
      ggplot2::geom_point(data = external, ggplot2::aes(a, b))
    for (mapping in list(NULL, ggplot2::aes(y = b + 10))) {
      q <- fmt_boxplot(p, list(data = external, mapping = mapping),
                       inherit.aes = FALSE)
      expected_mapping <- if (is.null(mapping)) ggplot2::aes(a, b) else {
        ggplot2::aes(x = a, y = b + 10)
      }
      native <- p + ggplot2::geom_boxplot(data = external,
        mapping = expected_mapping, inherit.aes = FALSE,
        width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
      expect_identical(q$layers[[2L]]$data, external)
      expect_identical(ggplot2::ggplot_build(q)$data,
                       ggplot2::ggplot_build(native)$data)
    }
    expect_length(p$layers, 1L)
  }
})

test_that("valid single-axis sources retain priority over later two-axis layers", {
  d <- data.frame(value = 1:20)
  cases <- list(
    list(mapping = ggplot2::aes(y = value), orientation = "x",
         later = ggplot2::aes(x = 5, y = value + 100)),
    list(mapping = ggplot2::aes(x = value), orientation = "y",
         later = ggplot2::aes(x = value + 100, y = 5)))
  for (case in cases) {
    for (parent in c(TRUE, FALSE)) {
      p <- if (parent) {
        ggplot2::ggplot(d, case$mapping) + ggplot2::geom_boxplot()
      } else {
        ggplot2::ggplot() + ggplot2::geom_boxplot(data = d, mapping = case$mapping)
      }
      p <- p + ggplot2::geom_point(data = d, mapping = case$later)
      q <- fmt_boxplot(p, list(orientation = case$orientation), inherit.aes = FALSE)
      native <- p + ggplot2::geom_boxplot(data = d, mapping = case$mapping,
        orientation = case$orientation, inherit.aes = FALSE,
        width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
      expect_setequal(names(q$layers[[3L]]$mapping), names(case$mapping))
      expect_identical(ggplot2::ggplot_build(q)$data,
                       ggplot2::ggplot_build(native)$data)
      expect_length(p$layers, 2L)
    }
  }
})

test_that("vector position mappings work without an explicit data frame", {
  values <- 1:20
  shift <- 100
  for (mapping in list(ggplot2::aes(x = "a", y = values + shift),
                       ggplot2::aes(x = values + shift, y = "a"))) {
    for (parent in c(TRUE, FALSE)) {
      p <- if (parent) {
        ggplot2::ggplot(mapping = mapping) + ggplot2::geom_point()
      } else {
        ggplot2::ggplot() + ggplot2::geom_point(mapping = mapping)
      }
      q <- fmt_boxplot(p, inherit.aes = FALSE)
      native <- p + ggplot2::geom_boxplot(mapping = mapping, inherit.aes = FALSE,
        width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
      expect_identical(ggplot2::ggplot_build(q)$data,
                       ggplot2::ggplot_build(native)$data)
      expect_identical(q$layers[[2L]]$inherit.aes, FALSE)
      expect_length(p$layers, 1L)
    }
  }
})

test_that("explicit vector mappings remain deferred on an empty plot", {
  values <- 1:20
  calls <- 0L
  mapping <- ggplot2::aes(y = { calls <<- calls + 1L; values })
  p <- ggplot2::ggplot()
  q <- fmt_boxplot(p, list(mapping = mapping), inherit.aes = FALSE)
  expect_identical(calls, 0L)
  native <- p + ggplot2::geom_boxplot(mapping = mapping, inherit.aes = FALSE,
    width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
  expect_identical(ggplot2::ggplot_build(q)$data,
                   ggplot2::ggplot_build(native)$data)
  expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
})

test_that("range-only blank layers are tried after ordinary sample layers", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  cases <- list(
    list(plot = ggplot2::ggplot() +
           ggplot2::geom_blank(data = data.frame(x = "a", y = 100),
                               mapping = ggplot2::aes(x, y)) +
           ggplot2::geom_point(data = d, ggplot2::aes(x, y)),
         mapping = ggplot2::aes(x, y)),
    list(plot = ggplot2::ggplot(d, ggplot2::aes(x, y)) +
           ggplot2::geom_blank() + ggplot2::geom_point(ggplot2::aes(y = y + 100)),
         mapping = ggplot2::aes(x, y + 100)),
    list(plot = ggplot2::ggplot(d, ggplot2::aes(x, y)) +
           ggplot2::geom_point(ggplot2::aes(y = y + 100)) + ggplot2::geom_blank(),
         mapping = ggplot2::aes(x, y + 100)))
  for (case in cases) {
    q <- fmt_boxplot(case$plot, inherit.aes = FALSE)
    native <- case$plot + ggplot2::geom_boxplot(data = d, mapping = case$mapping,
      inherit.aes = FALSE, width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
    expect_identical(q$layers[[3L]]$data, d)
    expect_identical(ggplot2::ggplot_build(q)$data,
                     ggplot2::ggplot_build(native)$data)
    expect_length(case$plot$layers, 2L)
  }
})

test_that("blank-only sources and explicitly selected point samples still work", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  p <- ggplot2::ggplot() + ggplot2::geom_blank(data = d, ggplot2::aes(x, y))
  q <- fmt_boxplot(p, inherit.aes = FALSE)
  expect_equal(ggplot2::ggplot_build(q)$data[[2L]]$middle, c(5.5, 15.5))
  p <- ggplot2::ggplot() + ggplot2::annotate("point", x = "a", y = 100) +
    ggplot2::geom_point(data = d, ggplot2::aes(x, y))
  q <- fmt_boxplot(p, list(data = d, mapping = ggplot2::aes(x, y)),
                   inherit.aes = FALSE)
  native <- p + ggplot2::geom_boxplot(data = d, ggplot2::aes(x, y),
    inherit.aes = FALSE, width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
  expect_identical(ggplot2::ggplot_build(q)$data,
                   ggplot2::ggplot_build(native)$data)
})

test_that("scalar fixed source coordinates align independent boxplots", {
  d <- data.frame(value = 1:20)
  cases <- list(
    list(mapping = ggplot2::aes(y = value), fixed = list(x = 2), orientation = "x",
         expected = ggplot2::aes(x = 2, y = value),
         scale = ggplot2::scale_x_continuous(limits = c(-0.5, 2.5))),
    list(mapping = ggplot2::aes(x = value), fixed = list(y = 2), orientation = "y",
         expected = ggplot2::aes(x = value, y = 2),
         scale = ggplot2::scale_y_continuous(limits = c(-0.5, 2.5))))
  for (case in cases) {
    for (parent in c(TRUE, FALSE)) {
      p <- if (parent) {
        ggplot2::ggplot(d, case$mapping) + do.call(ggplot2::geom_point, case$fixed)
      } else {
        ggplot2::ggplot() + do.call(ggplot2::geom_point,
          c(list(data = d, mapping = case$mapping), case$fixed))
      }
      p <- p + case$scale
      q <- fmt_boxplot(p, list(orientation = case$orientation), inherit.aes = FALSE)
      native <- p + ggplot2::geom_boxplot(data = d, mapping = case$expected,
        orientation = case$orientation, inherit.aes = FALSE,
        width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
      expect_identical(ggplot2::ggplot_build(q)$data,
                       ggplot2::ggplot_build(native)$data)
      expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
      expect_length(p$layers, 1L)
    }
  }
})

test_that("explicit boxplot positions take precedence over source constants", {
  d <- data.frame(value = 1:20)
  p <- ggplot2::ggplot(d, ggplot2::aes(y = value)) + ggplot2::geom_point(x = 2)
  for (mapping in list(ggplot2::aes(x = 4), ggplot2::aes(x = NULL))) {
    q <- fmt_boxplot(p, list(mapping = mapping), inherit.aes = FALSE)
    expected <- mapping
    expected$y <- ggplot2::aes(y = value)$y
    native <- p + ggplot2::geom_boxplot(data = d, mapping = expected,
      inherit.aes = FALSE, width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
    expect_identical(ggplot2::ggplot_build(q)$data,
                     ggplot2::ggplot_build(native)$data)
    expect_identical(q$layers[[2L]]$mapping$x, mapping$x)
  }
  q <- fmt_boxplot(p, list(x = 4), inherit.aes = FALSE)
  native <- p + ggplot2::geom_boxplot(data = d, ggplot2::aes(y = value), x = 4,
    inherit.aes = FALSE, width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
  expect_identical(ggplot2::ggplot_build(q)$data,
                   ggplot2::ggplot_build(native)$data)
  expect_null(q$layers[[2L]]$mapping$x)
})

test_that("source constants keep data callbacks deferred", {
  d <- data.frame(value = 1:20)
  calls <- 0L
  p <- ggplot2::ggplot(d, ggplot2::aes(y = value)) +
    ggplot2::geom_point(x = 2, data = function(data) {
      calls <<- calls + 1L
      subset(data, value > 10)
    })
  q <- fmt_boxplot(p, inherit.aes = FALSE)
  expect_identical(calls, 0L)
  built <- ggplot2::ggplot_build(q)$data[[2L]]
  expect_equal(built$middle, 15.5)
  expect_equal(built$x, 2)
  expect_equal(built$xmin, 1.85)
  expect_identical(calls, 2L)
})

test_that("scalar fixed positions override source mappings without copying vectors", {
  d <- data.frame(value = 1:20)
  p <- ggplot2::ggplot(d, ggplot2::aes(value, value)) + ggplot2::geom_point(x = 2)
  q <- fmt_boxplot(p, inherit.aes = FALSE)
  native <- p + ggplot2::geom_boxplot(data = d, ggplot2::aes(x = 2, y = value),
    inherit.aes = FALSE, width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
  expect_identical(ggplot2::ggplot_build(q)$data,
                   ggplot2::ggplot_build(native)$data)
  p <- ggplot2::ggplot(d, ggplot2::aes(y = value)) +
    ggplot2::geom_point(x = rep(2:3, each = 10))
  q <- fmt_boxplot(p, inherit.aes = FALSE)
  native <- p + ggplot2::geom_boxplot(data = d, ggplot2::aes(y = value),
    inherit.aes = FALSE, width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
  expect_null(q$layers[[2L]]$mapping$x)
  expect_identical(ggplot2::ggplot_build(q)$data,
                   ggplot2::ggplot_build(native)$data)
})

test_that("automatic boxplots use raw positions instead of computed source mappings", {
  d <- data.frame(value = 1:20)
  mappings <- list(ggplot2::aes(value, ggplot2::after_stat(density)),
                   ggplot2::aes(value, 2 * ggplot2::after_stat(density)))
  for (mapping in mappings) {
    p <- ggplot2::ggplot() +
      ggplot2::geom_histogram(data = d, mapping = mapping, bins = 5)
    q <- fmt_boxplot(p, list(orientation = "y"), inherit.aes = FALSE)
    native <- p + ggplot2::geom_boxplot(data = d, ggplot2::aes(x = value),
      inherit.aes = FALSE, orientation = "y", width = 0.3, alpha = 0.2,
      na.rm = TRUE, outlier.shape = NA)
    expect_identical(ggplot2::ggplot_build(q)$data,
                     ggplot2::ggplot_build(native)$data)
    expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
  }
  p <- ggplot2::ggplot(d, ggplot2::aes(value, ggplot2::after_stat(density))) +
    ggplot2::geom_density()
  q <- fmt_boxplot(p, list(orientation = "y"), inherit.aes = FALSE)
  native <- p + ggplot2::geom_boxplot(data = d, ggplot2::aes(x = value),
    inherit.aes = FALSE, orientation = "y", width = 0.3, alpha = 0.2,
    na.rm = TRUE, outlier.shape = NA)
  expect_identical(ggplot2::ggplot_build(q)$data,
                   ggplot2::ggplot_build(native)$data)
})

test_that("automatic staged positions keep their raw expression and environment", {
  d <- data.frame(value = 1:20)
  shift <- 100
  stage <- ggplot2::stage
  p <- ggplot2::ggplot(d) + ggplot2::geom_point(ggplot2::aes(x = 1,
    y = stage(value + shift, after_scale = y + 10)))
  q <- fmt_boxplot(p, inherit.aes = FALSE)
  native <- p + ggplot2::geom_boxplot(data = d, ggplot2::aes(x = 1, y = value + shift),
    inherit.aes = FALSE, width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
  expect_no_warning(ggplot2::ggplot_build(q))
  expect_identical(ggplot2::ggplot_build(q)$data,
                   ggplot2::ggplot_build(native)$data)
  expect_identical(rlang::get_expr(p$layers[[1L]]$mapping$y),
                   quote(stage(value + shift, after_scale = y + 10)))
})

test_that("automatic positions distinguish ordinary column names from stage calls", {
  d <- data.frame(stage = rep(c("a", "b"), each = 10), after_stat = 1:20)
  p <- ggplot2::ggplot(d, ggplot2::aes(stage, after_stat)) + ggplot2::geom_point()
  q <- fmt_boxplot(p, inherit.aes = FALSE)
  native <- p + ggplot2::geom_boxplot(data = d, ggplot2::aes(stage, after_stat),
    inherit.aes = FALSE, width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
  expect_identical(ggplot2::ggplot_build(q)$data,
                   ggplot2::ggplot_build(native)$data)
  stage <- ggplot2::stage
  mapping <- ggplot2::aes(x = stage, y = stage(after_stat, after_stat = middle))
  q <- fmt_boxplot(p, list(mapping = mapping), inherit.aes = FALSE)
  native <- p + ggplot2::geom_boxplot(data = d, mapping = mapping,
    inherit.aes = FALSE, width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
  expect_identical(q$layers[[2L]]$mapping, mapping)
  expect_identical(ggplot2::ggplot_build(q)$data,
                   ggplot2::ggplot_build(native)$data)
})

test_that("explicit NULL controls retain native boxplot behaviour", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  native_empty <- function(expr) {
    withCallingHandlers(expr, warning = function(w) {
      if (grepl("Ignoring empty aesthetic", conditionMessage(w), fixed = TRUE)) {
        invokeRestart("muffleWarning")
      }
    })
  }
  native_build <- function(plot) {
    built <- tryCatch(native_empty(ggplot2::ggplot_build(plot)),
      error = function(e) conditionMessage(e))
    if (is.character(built)) built else built$data
  }
  for (args in list(list(width = NULL), list(alpha = NULL),
                    list(width = NULL, alpha = NULL))) {
    original <- args
    native_args <- list(width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
    native_args[names(args)] <- args
    q <- native_empty(fmt_boxplot(p, args))
    native <- native_empty(p + rlang::exec(ggplot2::geom_boxplot, !!!native_args))
    expect_identical(native_build(q), native_build(native))
    expect_identical(args, original)
  }
  q <- fmt_boxplot(p, list(na.rm = NULL))
  native <- p + ggplot2::geom_boxplot(width = 0.3, alpha = 0.2,
                                     na.rm = NULL, outlier.shape = NA)
  expect_identical(q$layers[[2L]]$geom_params$na.rm,
                   native$layers[[2L]]$geom_params$na.rm)
  expect_identical(native_build(q), native_build(native))
})

test_that("identity boxplots automatically copy complete source summary mappings", {
  d <- data.frame(label = c("a", "b"), low = c(1, 11), q1 = c(3, 13),
                  mid = c(5.5, 15.5), q3 = c(8, 18), high = c(10, 20))
  mappings <- list(
    ggplot2::aes(x = label, ymin = low, lower = q1, middle = mid, upper = q3, ymax = high),
    ggplot2::aes(y = label, xmin = low, xlower = q1, xmiddle = mid, xupper = q3, xmax = high))
  for (mapping in mappings) {
    for (parent in c(TRUE, FALSE)) {
      p <- if (parent) {
        ggplot2::ggplot(d, mapping) + ggplot2::geom_boxplot(stat = "identity")
      } else {
        ggplot2::ggplot() + ggplot2::geom_boxplot(data = d, mapping = mapping,
                                                stat = "identity")
      }
      for (stat in list("identity", ggplot2::StatIdentity)) {
        q <- fmt_boxplot(p, list(stat = stat), inherit.aes = FALSE)
        native <- p + ggplot2::geom_boxplot(data = d, mapping = mapping, stat = stat,
          inherit.aes = FALSE, width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
        expect_identical(ggplot2::ggplot_build(q)$data,
                         ggplot2::ggplot_build(native)$data)
        expect_length(p$layers, 1L)
      }
    }
  }
})

test_that("identity lookup skips raw samples and retains source groups and callbacks", {
  d <- data.frame(position = rep(1:2, each = 10), value = 1:20)
  summaries <- data.frame(position = 1:2, id = c("a", "b"), low = c(1, 11),
    q1 = c(3, 13), mid = c(5.5, 15.5), q3 = c(8, 18), high = c(10, 20))
  mapping <- ggplot2::aes(x = position, group = id, ymin = low, lower = q1,
                          middle = mid, upper = q3, ymax = high)
  calls <- 0L
  callback <- function(data) { calls <<- calls + 1L; summaries }
  p <- ggplot2::ggplot(d, ggplot2::aes(position, value)) + ggplot2::geom_point() +
    ggplot2::geom_boxplot(data = callback, mapping = mapping, stat = "identity",
                          inherit.aes = FALSE)
  q <- fmt_boxplot(p, list(stat = "identity"), inherit.aes = FALSE)
  expect_identical(calls, 0L)
  built <- ggplot2::ggplot_build(q)$data[[3L]]
  expect_equal(built$middle, summaries$mid)
  expect_identical(calls, 2L)
  expect_identical(q$layers[[3L]]$mapping$group, mapping$group)
  expect_length(p$layers, 2L)
  pw <- p | p
  q <- fmt_boxplot(pw, list(stat = "identity"), inherit.aes = FALSE)
  expect_s3_class(patchwork::patchworkGrob(q), "gtable")
})

test_that("identity lookup retains summary overrides used by source layers", {
  d <- data.frame(label = c("a", "b"), low = c(1, 11), q1 = c(3, 13),
                  mid = c(5.5, 15.5), q3 = c(8, 18), high = c(10, 20))
  p <- ggplot2::ggplot(d, ggplot2::aes(x = label, ymin = low, lower = q1,
    middle = mid, upper = q3, ymax = high)) +
    ggplot2::geom_boxplot(ggplot2::aes(middle = mid + 0.1), stat = "identity")
  q <- fmt_boxplot(p, list(stat = "identity"), inherit.aes = FALSE)
  expect_equal(ggplot2::ggplot_build(q)$data[[2L]]$middle, d$mid + 0.1)
  raw <- ggplot2::ggplot(data.frame(value = 1:20), ggplot2::aes(y = value)) +
    ggplot2::geom_point(x = 1)
  expect_error(fmt_boxplot(raw, list(stat = "identity"), inherit.aes = FALSE),
               "Cannot resolve boxplot data and position mappings")
})

test_that("complete explicit mappings keep data callbacks and formulas deferred", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  external <- data.frame(label = d$x, value = d$y + 100)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  calls <- 0L
  callback <- function(data) { calls <<- calls + 1L; external }
  mapping <- ggplot2::aes(label, value)
  q <- fmt_boxplot(p, list(data = callback, mapping = mapping), inherit.aes = FALSE)
  expect_identical(calls, 0L)
  expect_equal(ggplot2::ggplot_build(q)$data[[2L]]$middle, c(105.5, 115.5))
  expect_identical(calls, 1L)
  q <- fmt_boxplot(p, list(data = ~ external, mapping = mapping), inherit.aes = FALSE)
  native <- p + ggplot2::geom_boxplot(data = ~ external, mapping = mapping,
    inherit.aes = FALSE, width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
  expect_identical(ggplot2::ggplot_build(q)$data,
                   ggplot2::ggplot_build(native)$data)
  expect_error(fmt_boxplot(p, list(data = external,
    mapping = ggplot2::aes(x = NULL, y = NULL)), inherit.aes = FALSE),
    "Cannot resolve boxplot data and position mappings")
})

test_that("automatic positions accept anonymous and dynamic function calls", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  transform_value <- function(v) 2 * v
  mappings <- list(
    ggplot2::aes(x, y = (function(v) 2 * v)(y)),
    ggplot2::aes(x, y = .env$transform_value(y)),
    ggplot2::aes(x, y = sqrt(.env$transform_value(y))))
  for (mapping in mappings) {
    p <- ggplot2::ggplot(d, mapping) + ggplot2::geom_point()
    q <- fmt_boxplot(p, inherit.aes = FALSE)
    native <- p + ggplot2::geom_boxplot(data = d, mapping = mapping,
      inherit.aes = FALSE, width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
    expect_identical(ggplot2::ggplot_build(q)$data,
                     ggplot2::ggplot_build(native)$data)
    expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
  }
})

test_that("identity notches retain auxiliary mappings and layer overrides", {
  d <- data.frame(label = c("a", "b"), low = c(1, 11), q1 = c(3, 13),
    mid = c(5.5, 15.5), q3 = c(8, 18), high = c(10, 20), nl = c(4, 14), nu = c(7, 17))
  mappings <- list(
    ggplot2::aes(x = label, ymin = low, lower = q1, middle = mid,
      upper = q3, ymax = high, notchlower = nl, notchupper = nu),
    ggplot2::aes(y = label, xmin = low, xlower = q1, xmiddle = mid,
      xupper = q3, xmax = high, notchlower = nl, notchupper = nu))
  for (mapping in mappings) {
    for (parent in c(TRUE, FALSE)) {
      if (parent) {
        p <- ggplot2::ggplot(d, mapping) + ggplot2::geom_boxplot(stat = "identity")
      } else {
        expect_warning(p <- ggplot2::ggplot() + ggplot2::geom_boxplot(data = d,
          mapping = mapping, stat = "identity"), "Ignoring unknown aesthetics:.*notchlower")
      }
      expect_warning(q <- fmt_boxplot(p, list(stat = "identity", notch = TRUE),
        inherit.aes = FALSE), "Ignoring unknown aesthetics:.*notchlower")
      expect_warning(native <- p + ggplot2::geom_boxplot(data = d, mapping = mapping,
        stat = "identity", notch = TRUE, inherit.aes = FALSE, width = 0.3,
        alpha = 0.2, na.rm = TRUE, outlier.shape = NA),
        "Ignoring unknown aesthetics:.*notchlower")
      expect_identical(ggplot2::ggplot_build(q)$data,
                       ggplot2::ggplot_build(native)$data)
      expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
    }
  }
  expect_warning(p <- ggplot2::ggplot(d, mappings[[1L]]) +
    ggplot2::geom_boxplot(ggplot2::aes(notchlower = nl + 0.2), stat = "identity"),
    "Ignoring unknown aesthetics:.*notchlower")
  expect_warning(q <- fmt_boxplot(p, list(stat = "identity", notch = TRUE),
    inherit.aes = FALSE), "Ignoring unknown aesthetics:.*notchlower")
  expect_equal(ggplot2::ggplot_build(q)$data[[2L]]$notchlower, d$nl + 0.2)
})

test_that("identity variable widths retain the source width ratios", {
  d <- data.frame(label = c("a", "b"), low = c(1, 11), q1 = c(3, 13),
    mid = c(5.5, 15.5), q3 = c(8, 18), high = c(10, 20), rw = c(1, 2))
  mappings <- list(
    ggplot2::aes(x = label, ymin = low, lower = q1, middle = mid,
      upper = q3, ymax = high, relvarwidth = rw),
    ggplot2::aes(y = label, xmin = low, xlower = q1, xmiddle = mid,
      xupper = q3, xmax = high, relvarwidth = rw))
  for (mapping in mappings) {
    p <- ggplot2::ggplot(d, mapping) + ggplot2::geom_boxplot(stat = "identity")
    expect_warning(q <- fmt_boxplot(p, list(stat = "identity", varwidth = TRUE),
      inherit.aes = FALSE), "Ignoring unknown aesthetics:.*relvarwidth")
    expect_warning(native <- p + ggplot2::geom_boxplot(data = d, mapping = mapping,
      stat = "identity", varwidth = TRUE, inherit.aes = FALSE, width = 0.3,
      alpha = 0.2, na.rm = TRUE, outlier.shape = NA),
      "Ignoring unknown aesthetics:.*relvarwidth")
    expect_identical(ggplot2::ggplot_build(q)$data,
                     ggplot2::ggplot_build(native)$data)
    expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
  }
})

test_that("explicit positions are independent of the caller and sibling plots", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  position <- ggplot2::position_dodge2(width = 0.8, preserve = "total")
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) +
    ggplot2::geom_point(position = position)
  q <- fmt_boxplot(list(first = p, second = p), list(position = position))
  native <- p + ggplot2::geom_boxplot(
    position = ggplot2::position_dodge2(width = 0.8, preserve = "total"),
    width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
  expect_identical(ggplot2::ggplot_build(q$first)$data,
                   ggplot2::ggplot_build(native)$data)
  expect_false(identical(q$first$layers[[2L]]$position, position))
  expect_false(identical(q$first$layers[[2L]]$position, q$second$layers[[2L]]$position))
  q$first$layers[[2L]]$position$width <- 0.15
  q$first$layers[[2L]]$position$preserve <- "single"
  expect_identical(position$width, 0.8)
  expect_identical(position$preserve, "total")
  expect_identical(q$second$layers[[2L]]$position$width, 0.8)
  expect_identical(q$second$layers[[2L]]$position$preserve, "total")
  position$width <- 0.9
  expect_identical(q$second$layers[[2L]]$position$width, 0.8)
})

test_that("variable widths cannot mutate a position shared with the source layer", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  position <- ggplot2::position_dodge2(width = 0.8, preserve = "total")
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) +
    ggplot2::geom_point(position = position)
  expect_warning(q <- fmt_boxplot(p, list(position = position, varwidth = TRUE)),
                  "Can't preserve total widths")
  expect_identical(position$preserve, "total")
  expect_identical(p$layers[[1L]]$position$preserve, "total")
  expect_identical(q$layers[[2L]]$position$preserve, "single")
  native <- p + ggplot2::geom_boxplot(varwidth = TRUE,
    position = ggplot2::position_dodge2(width = 0.8, preserve = "single"),
    width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
  expect_identical(ggplot2::ggplot_build(q)$data,
                   ggplot2::ggplot_build(native)$data)
  expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
})

test_that("added boxplot layers do not retain unrelated source data", {
  make_layers <- function(n) {
    d <- data.frame(x = rep(c("a", "b"), length.out = n), y = rep(1:10, length.out = n))
    source_env <- list2env(list(d = d), parent = baseenv())
    p <- eval(quote(ggplot2::ggplot(d, ggplot2::aes(x, y)) +
      ggplot2::geom_point()), source_env)
    external <- data.frame(x = rep(c("a", "b"), each = 5), y = 1:10)
    mapping <- eval(quote(ggplot2::aes(x, y)), baseenv())
    list(
      default = fmt_boxplot(p)$layers[[2L]],
      explicit = fmt_boxplot(p, list(data = external, mapping = mapping),
        inherit.aes = FALSE)$layers[[2L]],
      position = fmt_boxplot(p, list(position = ggplot2::position_dodge2()))$layers[[2L]])
  }
  small <- make_layers(20L)
  large <- make_layers(20000L)
  for (name in names(small)) {
    expect_equal(length(serialize(large[[name]], NULL)),
                  length(serialize(small[[name]], NULL)), info = name)
  }
})

test_that("independent boxplots store symbolic calls and survive serialization", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  q <- fmt_boxplot(p, inherit.aes = FALSE)
  if (!is.null(q$layers[[2L]]$constructor)) {
    expect_false(is.data.frame(q$layers[[2L]]$constructor[["data"]]))
    expect_true(is.language(q$layers[[2L]]$constructor[["data"]]))
  }
  restored <- unserialize(serialize(q, NULL))
  expect_identical(ggplot2::ggplot_build(restored)$data,
                   ggplot2::ggplot_build(q)$data)
  expect_s3_class(ggplot2::ggplotGrob(restored), "gtable")
})

test_that("automatic positions retain raw stages nested inside expressions", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  shift <- 7
  cases <- list(
    list(source = ggplot2::aes(x, y = 1 + ggplot2::stage(y)),
         raw = ggplot2::aes(x, y = 1 + y)),
    list(source = ggplot2::aes(x, y = log(ggplot2::stage(y + shift, after_scale = y + 10))),
         raw = ggplot2::aes(x, y = log(y + shift))),
    list(source = ggplot2::aes(x = 1 + ggplot2::stage(y), y = x),
         raw = ggplot2::aes(x = 1 + y, y = x)),
    list(source = ggplot2::aes(x, y = ggplot2::stage(1 + ggplot2::stage(y))),
         raw = ggplot2::aes(x, y = 1 + y)))
  for (case in cases) {
    p <- ggplot2::ggplot(d, case$source) + ggplot2::geom_point()
    q <- fmt_boxplot(p, inherit.aes = FALSE)
    native <- p + ggplot2::geom_boxplot(data = d, mapping = case$raw,
      inherit.aes = FALSE, width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
    expect_identical(ggplot2::ggplot_build(q)$data,
                     ggplot2::ggplot_build(native)$data)
    expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
    expect_identical(p$mapping, case$source)
  }
  d$value <- matrix(1:40, nrow = 20)
  mapping <- ggplot2::aes(x, y = value[, 1])
  p <- ggplot2::ggplot(d, mapping) + ggplot2::geom_point()
  q <- fmt_boxplot(p, inherit.aes = FALSE)
  native <- p + ggplot2::geom_boxplot(data = d, mapping = mapping,
    inherit.aes = FALSE, width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
  expect_identical(ggplot2::ggplot_build(q)$data,
                   ggplot2::ggplot_build(native)$data)
})

test_that("inherited position settings are snapshots for each boxplot layer", {
  d <- data.frame(x = rep(c("a", "b"), each = 20),
    group = rep(rep(c("one", "two"), each = 10), 2), y = 1:40)
  parent <- ggplot2::position_dodge2(width = 0.8, padding = 0.1, preserve = "total")
  position <- ggplot2::ggproto("PositionBoxplotTest", parent)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, fill = group)) + ggplot2::geom_point()
  q <- fmt_boxplot(list(first = p, second = p), list(position = position))
  native <- p + ggplot2::geom_boxplot(
    position = ggplot2::position_dodge2(width = 0.8, padding = 0.1, preserve = "total"),
    width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
  expected <- ggplot2::ggplot_build(native)$data
  expect_identical(ggplot2::ggplot_build(q$first)$data, expected)
  expect_s3_class(q$first$layers[[2L]]$position, "PositionBoxplotTest")
  position$padding <- 0.8
  parent$width <- 0.15
  expect_identical(q$first$layers[[2L]]$position$padding, 0.1)
  expect_identical(q$second$layers[[2L]]$position$width, 0.8)
  expect_identical(ggplot2::ggplot_build(q$first)$data, expected)
  expect_identical(ggplot2::ggplot_build(q$second)$data, expected)
  q$first$layers[[2L]]$position$padding <- 0.4
  expect_identical(q$second$layers[[2L]]$position$padding, 0.1)
  expect_identical(position$padding, 0.8)
  expect_identical(parent$padding, 0.1)
  expect_s3_class(ggplot2::ggplotGrob(q$second), "gtable")
})

test_that("identity overlays retain outlier mappings when shape is explicit", {
  d <- data.frame(label = c("a", "b"), low = c(1, 11), q1 = c(3, 13),
    mid = c(5.5, 15.5), q3 = c(8, 18), high = c(10, 20))
  d$outside <- list(c(-10, 50), c(0, 35))
  mappings <- list(
    ggplot2::aes(x = label, ymin = low, lower = q1, middle = mid,
      upper = q3, ymax = high, outliers = outside),
    ggplot2::aes(y = label, xmin = low, xlower = q1, xmiddle = mid,
      xupper = q3, xmax = high, outliers = outside))
  for (mapping in mappings) {
    p <- ggplot2::ggplot(d, mapping) +
      ggplot2::geom_boxplot(stat = "identity", outlier.shape = NA)
    expect_no_warning(fmt_boxplot(p, list(stat = "identity"), inherit.aes = FALSE))
    for (shape in list(8, NULL)) {
      expect_warning(q <- fmt_boxplot(p, list(stat = "identity", outlier.shape = shape),
        inherit.aes = FALSE), "Ignoring unknown aesthetics:.*outliers")
      expect_warning(native <- p + ggplot2::geom_boxplot(data = d, mapping = mapping,
        stat = "identity", outlier.shape = shape, inherit.aes = FALSE,
        width = 0.3, alpha = 0.2, na.rm = TRUE), "Ignoring unknown aesthetics:.*outliers")
      expect_identical(ggplot2::ggplot_build(q)$data,
                       ggplot2::ggplot_build(native)$data)
      expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
    }
    expect_no_warning(q <- fmt_boxplot(p,
      list(stat = "identity", outlier.shape = 8, outliers = FALSE), inherit.aes = FALSE))
    expect_null(q$layers[[2L]]$mapping$outliers)
  }
})

test_that("identity overlays combine mapped axes with fixed summary arguments", {
  d <- data.frame(label = c("a", "b"))
  cases <- list(
    list(mapping = ggplot2::aes(x = label),
      fixed = list(ymin = 1, lower = 3, middle = 5, upper = 8, ymax = 10)),
    list(mapping = ggplot2::aes(y = label),
      fixed = list(xmin = 1, xlower = 3, xmiddle = 5, xupper = 8, xmax = 10)))
  for (case in cases) {
    p <- ggplot2::ggplot(d, case$mapping) + ggplot2::geom_blank()
    native <- p + rlang::exec(ggplot2::geom_boxplot, data = d, mapping = case$mapping,
      stat = "identity", !!!case$fixed, inherit.aes = FALSE,
      width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
    expect_s3_class(ggplot2::ggplotGrob(native), "gtable")
    q <- fmt_boxplot(p, c(list(stat = "identity"), case$fixed), inherit.aes = FALSE)
    expect_identical(ggplot2::ggplot_build(q)$data,
                     ggplot2::ggplot_build(native)$data)
    expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
  }
})

test_that("identity overlays combine mapped and fixed summary statistics", {
  d <- data.frame(label = c("a", "b"), low = c(1, 1), q1 = c(2, 4),
    mid = c(5, 6), high = c(10, 10))
  mapping <- ggplot2::aes(x = label, ymin = low, lower = q1, middle = mid, ymax = high)
  p <- ggplot2::ggplot(d, mapping) + ggplot2::geom_blank()
  native <- p + ggplot2::geom_boxplot(data = d, mapping = mapping, stat = "identity",
    upper = 8, inherit.aes = FALSE, width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)
  q <- fmt_boxplot(p, list(stat = "identity", upper = 8), inherit.aes = FALSE)
  expect_identical(ggplot2::ggplot_build(q)$data,
                   ggplot2::ggplot_build(native)$data)
  expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
  expect_error(fmt_boxplot(p, list(stat = "identity", upper = NULL), inherit.aes = FALSE),
               "Cannot resolve boxplot data and position mappings")
})

test_that("independent layers retain no additional input-sized data copy", {
  make_layers <- function(n, explicit) {
    d <- data.frame(x = rep(c("a", "b"), length.out = n),
      y = as.double(rep(1:10, length.out = n)))
    mapping <- eval(quote(ggplot2::aes(x, y)), baseenv())
    input <- list2env(list(d = d, mapping = mapping), parent = baseenv())
    p <- eval(quote(ggplot2::ggplot(d, mapping) + ggplot2::geom_point()), input)
    q <- if (explicit) {
      fmt_boxplot(p, list(data = d, mapping = mapping), inherit.aes = FALSE)
    } else fmt_boxplot(p, inherit.aes = FALSE)
    native <- eval(quote(ggplot2::geom_boxplot(data = d, mapping = mapping,
      inherit.aes = FALSE, width = 0.3, alpha = 0.2, na.rm = TRUE, outlier.shape = NA)), input)
    # Isolate the native baseline from the fixture's input bindings.
    rm(list = ls(input, all.names = TRUE), envir = input)
    list(overlay = q$layers[[2L]], native = native)
  }
  for (explicit in c(FALSE, TRUE)) {
    small <- make_layers(100L, explicit)
    large <- make_layers(6000L, explicit)
    overlay_growth <- length(serialize(large$overlay, NULL)) -
      length(serialize(small$overlay, NULL))
    native_growth <- length(serialize(large$native, NULL)) -
      length(serialize(small$native, NULL))
    expect_lte(overlay_growth, native_growth + 1024L)
  }
})

test_that("serialized boxplot callbacks and formulas retain their environments", {
  d <- data.frame(x = rep(c("a", "b"), each = 10), y = 1:20)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  callback_env <- list2env(list(calls = 0L, shift = 100), parent = baseenv())
  callback <- eval(quote(function(data) {
    calls <<- calls + 1L
    transform(data, y = y + shift)
  }), callback_env)
  q <- fmt_boxplot(p, list(data = callback, mapping = ggplot2::aes(x, y)), inherit.aes = FALSE)
  expect_identical(callback_env$calls, 0L)
  restored <- unserialize(serialize(q, NULL))
  expect_equal(ggplot2::ggplot_build(restored)$data[[2L]]$middle, c(105.5, 115.5))
  expect_identical(callback_env$calls, 0L)
  expect_equal(ggplot2::ggplot_build(q)$data[[2L]]$middle, c(105.5, 115.5))
  expect_identical(callback_env$calls, 1L)
  formula <- eval(quote(~ transform(.x, y = y + shift)), callback_env)
  q <- fmt_boxplot(p, list(data = formula, mapping = ggplot2::aes(x, y)), inherit.aes = FALSE)
  restored <- unserialize(serialize(q, NULL))
  expect_equal(ggplot2::ggplot_build(restored)$data[[2L]]$middle, c(105.5, 115.5))
  expect_s3_class(ggplot2::ggplotGrob(restored), "gtable")
})

test_that("boxplot source resolution retains data under an explicit waiver", {
  data <- data.frame(g = rep(c("A", "B"), each = 4L), y = 1:8)
  p <- ggplot2::ggplot() + ggplot2::geom_point(data = data, ggplot2::aes(g, y))
  expected <- ggplot2::ggplot_build(fmt_boxplot(p, inherit.aes = FALSE))$data[[2L]]
  actual <- ggplot2::ggplot_build(fmt_boxplot(p, inherit.aes = FALSE,
                                            boxplot.args = list(data = ggplot2::waiver())))$data[[2L]]
  expect_identical(actual, expected)
})

test_that("explicit boxplot position columns resolve from parent data", {
  parent <- data.frame(a = rep(letters[1:2], each = 5L), b = 1:10)
  points <- data.frame(g = "other", y = 1:5)
  p <- ggplot2::ggplot(parent) +
    ggplot2::geom_point(ggplot2::aes(g, y), data = points, inherit.aes = FALSE)
  mapping <- ggplot2::aes(.data[["a"]], b)
  reference <- ggplot2::layer_data(p + ggplot2::geom_boxplot(mapping, inherit.aes = FALSE), 2L)
  result <- ggplot2::layer_data(fmt_boxplot(p, boxplot.args = list(mapping = mapping),
    inherit.aes = FALSE), 2L)
  columns <- c("lower", "middle", "upper", "ymin", "ymax")
  expect_identical(result[columns], reference[columns])
})

test_that("formatted positions snapshot hidden inherited fields", {
  base <- ggplot2::ggproto("PositionHiddenBase", ggplot2::PositionIdentity, .inherited = 7L)
  position <- ggplot2::ggproto("PositionHiddenChild", base, .local = 17L)
  d <- data.frame(x = rep(c("a", "b"), each = 5L), y = 1:10)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  boxes <- fmt_boxplot(p, list(position = position))
  points <- fmt_point(p, position = position)
  base$.inherited <- 99L
  position$.local <- 101L
  for (out in list(boxes, points)) {
    pos <- out$layers[[2L]]$position
    expect_identical(pos$.inherited, 7L)
    expect_identical(pos$.local, 17L)
    expect_s3_class(pos, "PositionHiddenChild")
    expect_s3_class(ggplot2::ggplotGrob(out), "gtable")
  }
})

test_that("boxplot source selection checks explicit layer data columns", {
  d1 <- data.frame(g = rep(c("A", "B"), each = 5L), r = 1:10)
  d2 <- data.frame(g = d1$g, measurement = 11:20)
  p <- ggplot2::ggplot() +
    ggplot2::geom_point(ggplot2::aes(g, r), data = d1) +
    ggplot2::geom_point(ggplot2::aes(g, measurement), data = d2)
  for (mapping in list(ggplot2::aes(y = .data$measurement),
                       ggplot2::aes(y = .data[["measurement"]]))) {
    output <- fmt_boxplot(p, list(mapping = mapping), inherit.aes = FALSE)
    expect_identical(output$layers[[3L]]$data, d2)
    expect_equal(ggplot2::layer_data(output, 3L)$middle, c(13, 18))
  }
})

test_that("identity boxplot sources respect orientation when scanning layers", {
  vertical <- data.frame(g = c("A", "B"), lo = 1:2, q1 = 3:4, mid = 5:6,
                         q3 = 7:8, hi = 9:10)
  horizontal <- transform(vertical, g = c("C", "D"), mid = 5:6 + .5)
  p <- ggplot2::ggplot() +
    ggplot2::geom_boxplot(ggplot2::aes(x = g, ymin = lo, lower = q1, middle = mid,
      upper = q3, ymax = hi), data = vertical, stat = "identity", orientation = "x") +
    ggplot2::geom_boxplot(ggplot2::aes(y = g, xmin = lo, xlower = q1, xmiddle = mid,
      xupper = q3, xmax = hi), data = horizontal, stat = "identity", orientation = "y")
  for (orientation in c("x", "y")) {
    output <- fmt_boxplot(p, list(stat = "identity", orientation = orientation),
                         inherit.aes = FALSE)
    data <- if (orientation == "x") vertical else horizontal
    expect_identical(output$layers[[3L]]$data, data)
    built <- ggplot2::layer_data(output, 3L)
    expect_equal(as.numeric(built[[if (orientation == "x") "middle" else "xmiddle"]]), data$mid)
  }
})

test_that("boxplot source lookup accepts named identity and orientation selectors", {
  vertical <- data.frame(g = c("A", "B"), lo = 1:2, q1 = 3:4, mid = 5:6,
                         q3 = 7:8, hi = 9:10)
  horizontal <- transform(vertical, g = c("C", "D"), mid = 5:6 + .5)
  p <- ggplot2::ggplot() +
    ggplot2::geom_boxplot(ggplot2::aes(x = g, ymin = lo, lower = q1, middle = mid,
      upper = q3, ymax = hi), data = vertical, stat = "identity", orientation = "x") +
    ggplot2::geom_boxplot(ggplot2::aes(y = g, xmin = lo, xlower = q1, xmiddle = mid,
      xupper = q3, xmax = hi), data = horizontal, stat = "identity", orientation = "y")
  for (direction in c("x", "y")) {
    out <- fmt_boxplot(p, list(stat = c(source = "identity"), orientation = c(axis = direction)),
                      inherit.aes = FALSE)
    expected <- if (direction == "x") vertical else horizontal
    expect_identical(out$layers[[3L]]$data, expected)
    built <- ggplot2::layer_data(out, 3L)
    median <- if (direction == "x") "middle" else "xmiddle"
    expect_equal(as.numeric(built[[median]]), expected$mid)
  }
})

test_that("bare boxplot column mappings select their data layer", {
  d1 <- data.frame(g = rep(c("A", "B"), each = 5L), r = 1:10)
  d2 <- data.frame(g = d1$g, measurement = 11:20)
  p <- ggplot2::ggplot() +
    ggplot2::geom_point(ggplot2::aes(g, r), data = d1) +
    ggplot2::geom_point(ggplot2::aes(g, measurement), data = d2)
  out <- fmt_boxplot(p, list(mapping = ggplot2::aes(y = measurement)), inherit.aes = FALSE)
  expect_identical(out$layers[[3L]]$data, d2)
  expect_equal(ggplot2::layer_data(out, 3L)$middle, c(13, 18))
  external <- seq(21, 30)
  out <- fmt_boxplot(p, list(mapping = ggplot2::aes(y = external)), inherit.aes = FALSE)
  expect_identical(out$layers[[3L]]$data, d1)
  expect_equal(ggplot2::layer_data(out, 3L)$middle, c(23, 28))
})

test_that("Explicit fixed boxplot axis positions need no source discovery", {
  data <- data.frame(y = c(2, 3, 5, 8, 10, 11))
  p <- ggplot2::ggplot()
  args <- list(mapping = ggplot2::aes(y = y), data = data, x = 1)
  f <- fmt_boxplot
  environment(f) <- list2env(list(Filter = function(f, x) {
    if (identical(substitute(x), quote(p$layers))) stop("searched the plot for explicit box coordinates")
    base::Filter(f, x)
  }), parent = environment(f))
  expected <- fmt_boxplot(p, boxplot.args = args, inherit.aes = FALSE)
  result <- f(p, boxplot.args = args, inherit.aes = FALSE)
  expect_identical(ggplot2::layer_data(result), ggplot2::layer_data(expected))
})

test_that("Boxplot resolution only looks up columns referred to by its mapping", {
  data <- data.frame(x = factor(rep(1:2, each = 4)), y = 1:8)
  extra <- stats::setNames(as.list(rep(0L, 1024)), paste0("col", seq_len(1024)))
  data <- cbind(data, as.data.frame(extra))
  p <- ggplot2::ggplot(data) + ggplot2::geom_point(ggplot2::aes(x, y))
  control <- fmt_boxplot(p, boxplot.args = list(mapping = ggplot2::aes(x)), inherit.aes = FALSE)
  fn <- fmt_boxplot
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (is.character(x) && length(x) > 1024L) stop("combined every boxplot source column")
    base::unique(x, ...)
  }), parent = environment(fn))
  out <- fn(p, boxplot.args = list(mapping = ggplot2::aes(x)), inherit.aes = FALSE)
  expect_identical(ggplot2::layer_data(out, 2), ggplot2::layer_data(control, 2))
})
