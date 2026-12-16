his_test_plot <- function(ylim = c(0, 10)) {
  d <- data.frame(x = rep(1:3, c(10, 20, 30)), y = 5)
  ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::coord_cartesian(xlim = c(0.5, 3.5), ylim = ylim, expand = FALSE)
}

# fmt_his() draws its overlays under the plot's own layers (2026-12-09).
# The assertions below read the built layers in the order they were added,
# the plot's own first, so his_build() puts the overlays back last; the
# drawing order itself is tested with ggplot2::ggplot_build() directly.
his_last <- function(built) {
  his <- vapply(built$plot$layers, inherits, logical(1), "LayerHis")
  if (any(his)) built$data <- c(built$data[!his], built$data[his])
  built
}
his_build <- function(plot) his_last(ggplot2::ggplot_build(plot))
his_layer_data <- function(plot, i = 1L) his_build(plot)$data[[i]]

his_test_build <- function(plot, ...) {
  his_build(suppressMessages(fmt_his(plot, ...)))
}

test_that("distribution overlays are drawn under the plot's own layers", {
  # paper-pac MTC distant metastasis paper 9, Figure 3B (author,
  # 2026-12-09): an RCS curve running through the bars was drawn pale under
  # a half-transparent histogram
  d <- data.frame(x = rep(1:3, c(10, 20, 30)), y = c(1:60) / 10)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) +
    ggplot2::geom_ribbon(ggplot2::aes(ymin = y - 1, ymax = y + 1), alpha = 0.2) +
    ggplot2::geom_line()
  q <- suppressMessages(fmt_his(p, binwidth = 1, his_alpha = 0.4))
  is_his <- unname(vapply(q$layers, inherits, logical(1), "LayerHis"))
  expect_identical(is_his, c(TRUE, FALSE, FALSE))
  expect_identical(q$layers[-1L], p$layers)
  built <- ggplot2::ggplot_build(q)
  expect_equal(built$data[[1L]]$count, c(10, 20, 30))
  expect_identical(built$data[-1L], ggplot2::ggplot_build(p)$data)
  # the panel draws the bars first
  panel <- ggplot2::ggplotGrob(q)
  panel <- panel$grobs[[which(panel$layout$name == "panel")]]
  first <- function(pattern) which(grepl(pattern, names(panel$children)))[1L]
  expect_lt(first("^geom_rect"), first("^geom_ribbon"))
  expect_lt(first("^geom_ribbon"), first("^GRID.polyline|^geom_line"))
  # a later overlay lies above the earlier ones, still under the plot
  r <- suppressMessages(fmt_his(q, type = "density", adjust = 1))
  is_his <- unname(vapply(r$layers, inherits, logical(1), "LayerHis"))
  expect_identical(is_his, c(TRUE, TRUE, FALSE, FALSE))
  expect_identical(r$layers[[1L]], q$layers[[1L]])
  expect_s3_class(r$layers[[2L]]$geom, "GeomDensity")
  # a layer added afterwards is drawn on top, as in ggplot2
  s <- q + ggplot2::geom_point()
  expect_s3_class(s$layers[[4L]]$geom, "GeomPoint")
})

test_that("distribution overlays reject dimensional colours and selectors", {
  p <- his_test_plot()
  expect_error(fmt_his(p, his_color = matrix("red")), "his_color")
  expect_error(fmt_his(p, con_var = matrix("x")), "con_var")
  built <- his_test_build(p, his_color = "red", con_var = "x", binwidth = 1)
  expect_identical(built$data[[2]]$fill, rep("red", 3))
  expect_equal(built$data[[2]]$count, c(10, 20, 30))
})

test_that("histogram overlays preserve nonzero and equal bin frequencies", {
  p <- his_test_plot()
  bars <- his_test_build(p, binwidth = 1)$data[[2L]]
  expect_equal(bars$count, c(10, 20, 30))
  expect_equal(bars$y, c(1, 2, 3))
  p$data <- data.frame(x = rep(1:3, each = 10), y = 5)
  bars <- his_test_build(p, binwidth = 1)$data[[2L]]
  expect_equal(bars$y, rep(3, 3))
})

test_that("density overlays preserve density ratios", {
  curve <- his_test_build(his_test_plot(), type = "d", adjust = 1)$data[[2L]]
  expect_equal(curve$y, 3 * curve$density / max(curve$density))
  expect_gt(min(curve$y), 0)
})

test_that("distribution fills start at their requested baseline", {
  for (bounds in list(c(-5, 5), c(5, 15))) {
    for (type in c("h", "d")) {
      layer <- his_test_build(his_test_plot(bounds), type = type, binwidth = 1)$data[[2L]]
      expect_equal(layer$ymin, rep(bounds[[1L]], nrow(layer)))
      expect_equal(max(layer$ymax), bounds[[1L]] + 3)
      expect_true(all(layer$ymax > layer$ymin))
    }
  }
  layer <- his_test_build(his_test_plot(), binwidth = 1, y_rescale = c(2, 6))$data[[2L]]
  expect_equal(layer$ymin, rep(2, 3))
  expect_equal(layer$ymax, c(10 / 3, 14 / 3, 6))
  for (type in c("h", "d")) {
    q <- suppressMessages(fmt_his(his_test_plot(c(-5, 5)), type = type, binwidth = 1))
    expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
  }
})

test_that("overlays preserve transformed axes and original coordinates", {
  d <- data.frame(x = 10^seq(0, 3, length.out = 60), y = 10^seq(1, 3, length.out = 60))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  plots <- list(p + ggplot2::scale_x_log10(), p + ggplot2::scale_y_log10(),
                p + ggplot2::scale_y_reverse(), p + ggplot2::coord_flip(clip = "off"),
                p + ggplot2::coord_fixed(ratio = 2))
  for (plot in plots) {
    before <- his_build(plot)
    for (type in c("h", "d")) {
      q <- suppressMessages(fmt_his(plot, type = type))
      after <- his_build(q)
      expect_equal(after$layout$panel_params[[1L]]$x.range, before$layout$panel_params[[1L]]$x.range)
      expect_equal(after$layout$panel_params[[1L]]$y.range, before$layout$panel_params[[1L]]$y.range)
      expect_identical(after$data[[1L]], before$data[[1L]])
      expect_identical(class(q$coordinates), class(plot$coordinates))
      expect_identical(q$coordinates$ratio, plot$coordinates$ratio)
      expect_identical(q$coordinates$clip, plot$coordinates$clip)
      native_y <- if (inherits(plot$coordinates, "CoordFlip"))
        before$layout$panel_params[[1L]]$x.range else before$layout$panel_params[[1L]]$y.range
      overlay <- after$data[[2L]]
      expect_equal(min(overlay$ymin), native_y[[1L]])
      expect_equal(max(overlay$ymax), native_y[[1L]] + diff(native_y) * 0.3)
      expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
    }
  }
})

test_that("each facet keeps its own ranges and overlay height", {
  d <- data.frame(x = c(rep(1:3, c(1, 2, 3)), rep(101:103, c(3, 2, 1))),
                  y = c(rep(c(1, 2, 3), c(1, 2, 3)), rep(c(101, 102, 103), c(3, 2, 1))),
                  panel = rep(c("A", "B"), each = 6))
  for (scales in c("fixed", "free_x", "free_y", "free")) {
    p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
      ggplot2::facet_wrap(~panel, scales = scales)
    before <- his_build(p)
    for (type in c("h", "d")) {
      q <- suppressMessages(fmt_his(p, type = type, binwidth = 1))
      after <- his_build(q)
      expect_identical(after$data[[1L]], before$data[[1L]])
      for (i in seq_along(before$layout$panel_params)) {
        pp <- before$layout$panel_params[[i]]
        expect_equal(after$layout$panel_params[[i]]$x.range, pp$x.range)
        expect_equal(after$layout$panel_params[[i]]$y.range, pp$y.range)
        overlay <- after$data[[2L]][as.integer(after$data[[2L]]$PANEL) == i, ]
        expect_equal(unique(overlay$ymin), pp$y.range[[1L]])
        expect_equal(max(overlay$ymax), pp$y.range[[1L]] + diff(pp$y.range) * 0.3)
      }
      expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
    }
    expect_s3_class(p$facet, "FacetWrap")
    expect_false(inherits(p$facet, "FacetHis"))
  }
})

test_that("external samples are counted without retraining the original axes", {
  p <- his_test_plot()
  before <- his_build(p)
  d <- data.frame(x = rep(100:102, c(10, 20, 30)))
  after <- his_test_build(p, data = d, con_var = "x", binwidth = 1)
  expect_equal(sum(after$data[[2L]]$count), 60)
  expect_equal(after$layout$panel_params[[1L]]$x.range, c(0.5, 3.5))
  expect_equal(after$layout$panel_params[[1L]]$y.range, c(0, 10))
  expect_identical(after$data[[1L]], before$data[[1L]])
})

test_that("distribution overlays do not inherit grouping or weights", {
  d <- rbind(transform(his_test_plot()$data, g = "A", weight = 10),
             transform(his_test_plot()$data, g = "B", weight = 20))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, group = g, colour = g, weight = weight)) +
    ggplot2::geom_point() + ggplot2::coord_cartesian(ylim = c(0, 10), expand = FALSE)
  for (type in c("h", "d")) {
    overlay <- his_test_build(p, type = type, binwidth = 1)$data[[2L]]
    expect_length(unique(overlay$group), 1L)
    expect_equal(max(overlay$ymax), 3)
    if (type == "h") expect_equal(sum(overlay$count), 120)
    else expect_equal(unique(overlay$n), 120)
    external <- his_test_build(p, type = type, data = d["x"], con_var = "x", binwidth = 1)
    expect_identical(external$data[[1L]], his_build(p)$data[[1L]])
    expect_length(unique(external$data[[2L]]$group), 1L)
  }
})

test_that("nested patchworks format every leaf while retaining layout", {
  p <- his_test_plot()
  pw <- ((p / p) | p) + patchwork::plot_annotation(title = "Combined")
  q <- suppressMessages(fmt_his(pw, binwidth = 1))
  expect_length(q[[1L]][[1L]]$layers, 2L)
  expect_length(q[[1L]][[2L]]$layers, 2L)
  expect_length(q[[2L]]$layers, 2L)
  expect_identical(q$patches$layout, pw$patches$layout)
  expect_identical(q$patches$annotation, pw$patches$annotation)
  expect_identical(q[[1L]]$patches$layout, pw[[1L]]$patches$layout)
  expect_s3_class(patchwork::patchworkGrob(q), "gtable")
  expect_length(p$layers, 1L)
})

test_that("patchwork placeholders and named plot lists retain their structure", {
  p <- his_test_plot()
  for (placeholder in list(patchwork::plot_spacer(),
                           patchwork::wrap_elements(grid::textGrob("Note")))) {
    q <- suppressMessages(fmt_his(p | placeholder, binwidth = 1))
    expect_length(q[[1L]]$layers, 2L)
    expect_identical(class(q[[2L]]), class(placeholder))
    expect_s3_class(patchwork::patchworkGrob(q), "gtable")
  }
  q <- suppressMessages(fmt_his(list(first = p, second = p), binwidth = 1))
  expect_identical(names(q), c("first", "second"))
  expect_equal(vapply(q, function(x) length(x$layers), integer(1)), c(first = 2L, second = 2L))
})

test_that("distribution mappings support data pronouns and expressions", {
  d <- his_test_plot()$data
  for (mapping in list(ggplot2::aes(.data[["x"]], y), ggplot2::aes(.data$x, y))) {
    p <- ggplot2::ggplot(d, mapping) + ggplot2::geom_point()
    bars <- his_test_build(p, binwidth = 1)$data[[2L]]
    expect_equal(bars$count, c(10, 20, 30))
    expect_equal(bars$x, 1:3)
  }
  d$x <- exp(d$x - 1)
  p <- ggplot2::ggplot(d, ggplot2::aes(log(x), y)) + ggplot2::geom_point()
  bars <- his_test_build(p, binwidth = 1)$data[[2L]]
  expect_equal(bars$x, 0:2)
  expect_equal(bars$count, c(10, 20, 30))
  offset <- 5
  p <- ggplot2::ggplot(d, ggplot2::aes(log(x) + .env$offset, y)) + ggplot2::geom_point()
  bars <- his_test_build(p, binwidth = 1)$data[[2L]]
  expect_equal(bars$x, 5:7)
  expect_equal(bars$count, c(10, 20, 30))
})

test_that("distribution data and mappings fall back to applicable layers", {
  d <- his_test_plot()$data
  plots <- list(
    ggplot2::ggplot(d) + ggplot2::geom_point(ggplot2::aes(x, y)),
    ggplot2::ggplot(mapping = ggplot2::aes(x, y)) + ggplot2::geom_point(data = d),
    ggplot2::ggplot() + ggplot2::geom_point(data = d, ggplot2::aes(x, y)))
  for (p in plots) {
    before <- his_build(p)$data[[1L]]
    after <- his_test_build(p, binwidth = 1)
    expect_equal(after$data[[2L]]$count, c(10, 20, 30))
    expect_identical(after$data[[1L]], before)
    expect_length(p$layers, 1L)
  }
})

test_that("layer data fallback skips annotations and missing requested columns", {
  d <- his_test_plot()$data
  x <- 2
  plots <- list(
    ggplot2::ggplot() + ggplot2::geom_hline(yintercept = 0) +
      ggplot2::geom_point(data = d, ggplot2::aes(x, y)),
    ggplot2::ggplot(mapping = ggplot2::aes(x, y)) +
      ggplot2::geom_hline(yintercept = 0) + ggplot2::geom_point(data = d))
  for (p in plots) {
    before <- his_build(p)
    for (con_var in list(NULL, "x")) {
      for (type in c("h", "d")) {
        after <- his_test_build(p, type = type, con_var = con_var, binwidth = 1)
        overlay <- after$data[[3L]]
        if (type == "h") expect_equal(overlay$count, c(10, 20, 30))
        else expect_equal(unique(overlay$n), 60)
        expect_identical(after$data[1:2], before$data)
      }
    }
    expect_length(p$layers, 2L)
  }
  p <- ggplot2::ggplot() + ggplot2::geom_point(data = d, ggplot2::aes(x, y)) +
    ggplot2::geom_point(data = transform(d, z = x), ggplot2::aes(z, y))
  expect_equal(his_test_build(p, con_var = "z", binwidth = 1)$data[[3L]]$count,
               c(10, 20, 30))
})

test_that("annotation fallback keeps function and formula data lazy", {
  d <- his_test_plot()$data
  for (formula in c(FALSE, TRUE)) {
    calls <- 0L
    callback <- if (formula) ~{ calls <<- calls + 1L; d } else
      function(data) { calls <<- calls + 1L; d }
    p <- ggplot2::ggplot(mapping = ggplot2::aes(x, y)) +
      ggplot2::geom_hline(yintercept = 0) + ggplot2::geom_point(data = callback)
    q <- fmt_his(p, binwidth = 1)
    expect_equal(calls, 0L)
    built <- his_build(q)
    expect_equal(calls, 2L)
    expect_equal(built$data[[3L]]$count, c(10, 20, 30))
  }
})

test_that("overlay controls reject encoded and dimensional numeric storage", {
  for (arg in c("height_ratio", "binwidth", "adjust", "his_alpha")) {
    for (bad in list(matrix(.3), structure(.3, class = "integer64"))) {
      args <- list(plot = quote(stop("plot evaluated")),
                   type = if (arg == "adjust") "density" else "histogram")
      args[arg] <- list(bad)
      expect_error(do.call(fmt_his, args), arg)
    }
  }
  for (arg in c("y_rescale", "ylim")) {
    for (bad in list(matrix(c(0, 1)), structure(c(0, 1), class = "integer64"))) {
      args <- list(plot = quote(stop("plot evaluated")))
      args[arg] <- list(bad)
      expect_error(do.call(fmt_his, args), arg)
    }
  }
})

test_that("overlay controls reject unknown names and invalid numeric values", {
  p <- his_test_plot()
  expect_error(fmt_his(p, binwdith = 1), "binwdith")
  expect_error(fmt_his(p, binwidth = 1, binwidth = 2), "unique")
  expect_error(fmt_his(p, type = "h", height_ratio = 0.3, data = NULL, con_var = NULL, 1), "named")
  for (value in list(-0.1, 1.1, NA_real_, Inf, c(0.2, 0.3), "0.3", NULL))
    expect_error(fmt_his(p, height_ratio = value), "height_ratio")
  for (value in list(0, -1, NA_real_, Inf, c(1, 2), "1")) {
    expect_error(fmt_his(p, binwidth = value), "binwidth")
    expect_error(fmt_his(p, type = "d", adjust = value), "adjust")
  }
  for (value in list(-0.1, 1.1, NA_real_, Inf, c(0.2, 0.3), "0.5"))
    expect_error(fmt_his(p, his_alpha = value), "his_alpha")
  for (value in list("invalid-colour", c("red", "blue")))
    expect_error(fmt_his(p, his_color = value), "his_color")
  for (value in list(1, c(1, 2, 3), c(NA_real_, 2), c(1, Inf), "1"))
    expect_error(fmt_his(p, y_rescale = value), "y_rescale")
  for (value in list(1, c(1, 2, 3), c(1, Inf), "1"))
    expect_error(fmt_his(p, ylim = value), "ylim")
  for (value in list("", NA_character_, c("x", "y"), 1))
    expect_error(fmt_his(p, con_var = value), "con_var")
  expect_error(fmt_his(p, data = list(x = 1:3)), "data")
})

test_that("nullable defaults and mode-specific controls remain compatible", {
  p <- his_test_plot()
  for (type in c("h", "d")) {
    default <- his_test_build(p, type = type)$data[[2L]]
    nullable <- his_test_build(p, type = type, binwidth = NULL, adjust = NULL,
                              his_color = NULL, his_alpha = NULL, y_rescale = NULL, ylim = NULL)$data[[2L]]
    expect_identical(nullable, default)
  }
  expect_equal(sum(his_test_build(p, binwidth = function(x) 1)$data[[2L]]$count), 60)
  expect_equal(his_test_build(p, type = "h", adjust = 0, binwidth = 1)$data[[2L]]$count, c(10, 20, 30))
  expect_equal(his_test_build(p, type = "d", binwidth = 0)$data[[2L]]$n, rep(60, 512))
  q <- suppressMessages(fmt_his(p, binwidth = 1, ylim = c(NA, 12)))
  expect_equal(his_build(q)$layout$panel_params[[1L]]$y.range[[2L]], 12)
})

test_that("formatting defers original statistics until one display build", {
  calls <- 0L
  summarize <- function(y) { calls <<- calls + 1L; mean(y) }
  p <- ggplot2::ggplot(his_test_plot()$data, ggplot2::aes(x = 1, y = y)) +
    ggplot2::stat_summary(fun = summarize, geom = "point")
  q <- suppressMessages(fmt_his(p, con_var = "x", binwidth = 1))
  expect_equal(calls, 0L)
  expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
  expect_equal(calls, 1L)
  expect_length(p$layers, 1L)
})

test_that("function and formula data remain lazy during formatting", {
  d <- his_test_plot()$data
  for (formula in c(FALSE, TRUE)) {
    calls <- 0L
    callback <- if (formula) ~{ calls <<- calls + 1L; d } else
      function(data) { calls <<- calls + 1L; d }
    p <- ggplot2::ggplot() + ggplot2::geom_point(data = callback, ggplot2::aes(x, y))
    q <- suppressMessages(fmt_his(p, binwidth = 1))
    expect_equal(calls, 0L)
    built <- his_build(q)
    expect_equal(calls, 2L)
    expect_equal(built$data[[2L]]$count, c(10, 20, 30))
  }
})

test_that("overlay heights follow later scale and coordinate changes", {
  q <- suppressMessages(fmt_his(his_test_plot(), binwidth = 1))
  q <- suppressMessages(q + ggplot2::coord_cartesian(ylim = c(-5, 15), expand = FALSE))
  bars <- his_build(q)$data[[2L]]
  expect_equal(bars$ymin, rep(-5, 3))
  expect_equal(bars$ymax, c(-3, -1, 1))
  q <- fmt_his(his_test_plot(), binwidth = 1) + ggplot2::scale_y_reverse()
  bars <- his_build(q)$data[[2L]]
  # Older ggplot2 retains decreasing coordinate ranges under a reverse scale.
  reference <- his_build(his_test_plot() + ggplot2::scale_y_reverse())
  range <- reference$layout$panel_params[[1L]]$y.range
  expect_equal(bars$ymin, rep(range[[1L]], 3))
  expect_equal(bars$ymax, range[[1L]] + diff(range) * c(0.1, 0.2, 0.3))
})

test_that("repeated calls retain independent overlay settings", {
  p <- his_test_plot()
  q <- suppressMessages(fmt_his(p, type = "h", binwidth = 1, height_ratio = 0.2))
  q <- suppressMessages(fmt_his(q, type = "d", height_ratio = 0.5))
  built <- his_build(q)
  expect_length(q$layers, 3L)
  expect_equal(max(built$data[[2L]]$ymax), 2)
  expect_equal(max(built$data[[3L]]$ymax), 5)
  expect_equal(built$layout$panel_params[[1L]]$y.range, c(0, 10))
  expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
  expect_length(p$layers, 1L)
})

test_that("sparse and empty distribution panels preserve the original plot", {
  p <- his_test_plot()
  before <- his_build(p)
  for (type in c("h", "d")) {
    for (x in list(numeric(), rep(NA_real_, 3), 1)) {
      warnings <- character()
      q <- fmt_his(p, type = type, data = data.frame(x = x), binwidth = 1)
      built <- withCallingHandlers(his_build(q), warning = function(w) {
        warnings <<- c(warnings, conditionMessage(w))
        invokeRestart("muffleWarning")
      })
      expect_false(any(grepl("Computation failed", warnings, fixed = TRUE)))
      expect_identical(built$data[[1L]], before$data[[1L]])
      expect_equal(built$layout$panel_params[[1L]]$y.range, c(0, 10))
      expect_s3_class(suppressWarnings(ggplot2::ggplotGrob(q)), "gtable")
    }
  }
  d <- data.frame(x = c(1, 2, 3, 1), y = c(1, 2, 3, 5),
                  panel = c("A", "A", "A", "B"))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(~panel, scales = "free")
  built <- suppressWarnings(his_test_build(p, type = "d", adjust = 1))
  curve <- built$data[[2L]]
  expect_true(any(is.finite(curve$y[as.integer(curve$PANEL) == 1L])))
  expect_false(any(is.finite(curve$y[as.integer(curve$PANEL) == 2L])))
  expect_identical(built$data[[1L]], his_build(p)$data[[1L]])
})

test_that("distribution layers survive facets added after formatting", {
  d <- data.frame(x = c(rep(1:3, c(1, 2, 3)), rep(101:103, c(3, 2, 1))),
                  y = c(rep(1:3, c(1, 2, 3)), rep(101:103, c(3, 2, 1))),
                  panel = rep(c("A", "B"), each = 6))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  for (type in c("h", "d")) {
    for (scales in c("fixed", "free")) {
      facet <- ggplot2::facet_wrap(~panel, scales = scales)
      before <- his_test_build(p + facet, type = type, binwidth = 1)
      q <- fmt_his(p, type = type, binwidth = 1) + facet
      after <- his_build(q)
      expect_identical(after$data[[1L]], before$data[[1L]])
      expect_equal(after$data[[2L]], before$data[[2L]])
      expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
    }
  }
  q <- fmt_his(p, type = "h", height_ratio = 0.2, binwidth = 1) +
    ggplot2::facet_grid(. ~ panel)
  q <- fmt_his(q, type = "d", height_ratio = 0.5)
  built <- his_build(q)
  range <- built$layout$panel_params[[1L]]$y.range
  expect_equal(max(built$data[[2L]]$ymax), range[[1L]] + diff(range) * 0.2)
  expect_equal(max(built$data[[3L]]$ymax), range[[1L]] + diff(range) * 0.5)
  expect_false(inherits(p$facet, "FacetHis"))
  expect_length(p$layers, 1L)
})

test_that("coordinate reversal keeps the default baseline at the display bottom", {
  skip_if_not("reverse" %in% names(formals(ggplot2::coord_cartesian)))
  p <- his_test_plot()
  for (type in c("h", "d")) {
    for (reverse in c("x", "y", "xy")) {
      coord <- ggplot2::coord_cartesian(ylim = c(0, 10), expand = FALSE,
                                        reverse = reverse)
      before <- suppressMessages(his_build(p + coord))
      q <- suppressMessages(fmt_his(p, type = type, binwidth = 1) + coord)
      built <- his_build(q)
      curve <- built$data[[2L]]
      view <- q$coordinates$transform(
        data.frame(x = curve$x, y = curve$ymin), built$layout$panel_params[[1L]])
      top <- q$coordinates$transform(
        data.frame(x = curve$x, y = curve$ymax), built$layout$panel_params[[1L]])
      expect_equal(view$y, rep(0, nrow(curve)))
      expect_equal(max(top$y), 0.3)
      expect_identical(built$data[[1L]], before$data[[1L]])
      expect_identical(built$layout$panel_params[[1L]]$y.range,
                       before$layout$panel_params[[1L]]$y.range)
      expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
    }
  }
})

test_that("individual facet transforms are applied once to distribution layers", {
  skip_if_not_installed("ggh4x")
  d <- data.frame(x = rep(c(1, 2, 3, 10, 100, 1000), each = 10),
                  y = rep(c(2, 4, 6, 10, 100, 1000), each = 10),
                  panel = rep(c("A", "B"), each = 30))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  facet <- ggplot2::facet_wrap(~panel, scales = "free")
  scales <- ggh4x::facetted_pos_scales(
    x = list(NULL, ggplot2::scale_x_log10()),
    y = list(NULL, ggplot2::scale_y_log10()))
  reference <- his_build(p + facet + scales)
  for (type in c("h", "d")) {
    plots <- list(
      fmt_his(p + facet + scales, type = type, binwidth = 1),
      fmt_his(p + facet, type = type, binwidth = 1) + scales,
      fmt_his(p, type = type, binwidth = 1) + facet + scales)
    for (q in plots) {
      built <- his_build(q)
      expect_identical(built$data[[1L]], reference$data[[1L]])
      curve <- built$data[[2L]][as.integer(built$data[[2L]]$PANEL) == 2L, ]
      expect_equal(range(curve$x), c(1, 3))
      expect_equal(unique(curve$ymin), 0.9)
      expect_equal(max(curve$ymax), 0.9 + 2.2 * 0.3)
      expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
    }
    q <- fmt_his(p + facet + scales, type = type, binwidth = 1,
                 y_rescale = c(10, 100))
    curve <- his_build(q)$data[[2L]]
    curve <- curve[as.integer(curve$PANEL) == 2L, ]
    expect_equal(unique(curve$ymin), 1)
    expect_equal(max(curve$ymax), 2)
  }
})

test_that("each distribution layer evaluates its x mapping once per build", {
  for (type in c("h", "d")) {
    calls <- 0L
    map_x <- function(x) {
      calls <<- calls + 1L
      if (calls == 3L) x + 100 else x
    }
    p <- his_test_plot()
    p$mapping <- ggplot2::aes(map_x(x), y)
    q <- fmt_his(p, type = type, binwidth = 1)
    expect_equal(calls, 0L)
    built <- his_build(q)
    expect_equal(calls, 2L)
    expect_equal(range(built$data[[2L]]$x), c(1, 3))
    expect_equal(range(built$data[[1L]]$x), c(1, 3))
  }
})

test_that("internal distribution markers do not alter unrelated mapped fields", {
  p <- his_test_plot()
  p$mapping <- ggplot2::aes(x, y, .fmt_his = 1, .fmt_his_input = 999,
                            .fmt_his_x = 42, .fmt_his_binned = TRUE)
  before <- his_build(p)
  for (type in c("h", "d")) {
    q <- fmt_his(p, type = type, binwidth = 1)
    built <- his_build(q)
    expect_identical(built$data[[1L]], before$data[[1L]])
    expect_equal(built$layout$panel_params[[1L]]$x.range,
                 before$layout$panel_params[[1L]]$x.range)
    expect_equal(built$layout$panel_params[[1L]]$y.range,
                 before$layout$panel_params[[1L]]$y.range)
    expect_equal(range(built$data[[2L]]$x), c(1, 3))
    expect_equal(max(built$data[[2L]]$ymax), 3)
    expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
  }
})

test_that("distribution builds reject non-Cartesian coordinates added later", {
  p <- his_test_plot()
  transformed <- if ("coord_transform" %in% getNamespaceExports("ggplot2"))
    ggplot2::coord_transform(y = "log10") else
      suppressWarnings(ggplot2::coord_trans(y = "log10"))
  for (type in c("h", "d")) {
    q <- fmt_his(p, type = type, binwidth = 1)
    for (coord in list(ggplot2::coord_polar(), transformed)) {
      invalid <- suppressMessages(q + coord)
      expect_error(his_build(invalid),
                   "Distribution overlays require Cartesian coordinates.", fixed = TRUE)
      expect_error(ggplot2::ggplotGrob(invalid),
                   "Distribution overlays require Cartesian coordinates.", fixed = TRUE)
    }
    nested <- suppressMessages((q / (q + ggplot2::coord_polar())) | p)
    expect_error(patchwork::patchworkGrob(nested),
                 "Distribution overlays require Cartesian coordinates.", fixed = TRUE)
    q$layers <- q$layers[!vapply(q$layers, inherits, logical(1), "LayerHis")]
    expect_s3_class(ggplot2::ggplotGrob(suppressMessages(q + ggplot2::coord_polar())), "gtable")
  }
  expect_length(p$layers, 1L)
  expect_s3_class(p$coordinates, "CoordCartesian")
})

test_that("distribution scales transform x samples once per layer", {
  for (type in c("h", "d")) {
    for (external in c(FALSE, TRUE)) {
      p <- his_test_plot()
      samples <- if (external) data.frame(x = rep(c(10, 100, 1000), each = 20)) else NULL
      raw <- if (external) samples$x else p$data$x
      calls <- 0L
      transform_x <- function(x) {
        if (identical(x, raw)) calls <<- calls + 1L
        log10(x)
      }
      trans <- scales::new_transform("counted_log10", transform_x, function(x) 10^x)
      reference <- his_test_build(p + ggplot2::scale_x_log10(), type = type,
                                  data = samples, binwidth = 0.25, adjust = 1)
      q <- fmt_his(p + ggplot2::scale_x_continuous(transform = trans),
                   type = type, data = samples, binwidth = 0.25, adjust = 1)
      expect_equal(calls, 0L)
      built <- his_build(q)
      expect_equal(calls, if (external) 1L else 2L)
      expect_equal(built$data[[1L]], reference$data[[1L]])
      expect_equal(built$data[[2L]], reference$data[[2L]])
    }
  }
})

test_that("unscaled x mappings retain native distribution statistics", {
  p <- his_test_plot()
  p$mapping <- ggplot2::aes(I(x), y)
  reversed <- p
  reversed$mapping <- ggplot2::aes(I(-x), y)
  plots <- list(
    p + ggplot2::scale_x_continuous(limits = c(0, 4)),
    p + ggplot2::scale_x_log10(limits = c(10^(-0.5), 10^3.5)),
    reversed + ggplot2::scale_x_reverse(limits = c(4, 0)))
  for (plot in plots) {
    original <- his_build(plot)
    for (type in c("h", "d")) {
      native <- if (type == "h") ggplot2::geom_histogram(
        ggplot2::aes(y = ggplot2::after_stat(count)), binwidth = 1,
        position = "identity") else ggplot2::geom_density(
          ggplot2::aes(y = ggplot2::after_stat(density)), adjust = 1)
      reference <- his_build(plot + native)$data[[2L]]
      built <- his_test_build(plot, type = type, binwidth = 1, adjust = 1)
      actual <- built$data[[2L]]
      if (type == "h") {
        expect_equal(sum(actual$count), 60)
        fields <- c("x", "count")
      } else {
        expect_equal(unique(actual$n), 60)
        fields <- c("x", "density", "n")
      }
      expect_equal(actual[fields], reference[fields])
      expect_identical(built$data[[1L]], original$data[[1L]])
      expect_equal(built$layout$panel_params[[1L]]$x.range,
                   original$layout$panel_params[[1L]]$x.range)
    }
  }
})

test_that("external densities retain the original statistical domain", {
  p <- his_test_plot()
  samples <- data.frame(x = rep(2:3, c(10, 20)))
  limits <- list(NULL, function(x) range(x) + c(-1, 1),
                 ~range(.x) + c(-1, 1), c(NA, 4))
  for (limit in limits) {
    plot <- p + ggplot2::scale_x_continuous(limits = limit)
    before <- his_build(plot)
    reference <- his_build(plot + ggplot2::geom_density(
      data = samples, ggplot2::aes(x, ggplot2::after_stat(density)),
      inherit.aes = FALSE, adjust = 1))$data[[2L]]
    built <- his_test_build(plot, type = "d", data = samples, adjust = 1)
    fields <- c("x", "density", "n")
    expect_equal(built$data[[2L]][fields], reference[fields])
    expect_identical(built$data[[1L]], before$data[[1L]])
    expect_equal(built$layout$panel_params[[1L]]$x.range,
                 before$layout$panel_params[[1L]]$x.range)
  }
  samples <- data.frame(x = rep(100:102, c(10, 20, 30)))
  built <- his_test_build(p, type = "d", data = samples, adjust = 1)
  expect_equal(range(built$data[[2L]]$x), c(1, 102))
  expect_equal(unique(built$data[[2L]]$n), 60)
  expect_equal(built$layout$panel_params[[1L]]$x.range, c(0.5, 3.5))
})

test_that("histogram limits retain the original resolved endpoints", {
  p <- his_test_plot()
  samples <- data.frame(x = rep(2:3, c(10, 20)))
  for (limit in list(function(x) range(x) + c(-1, 1),
                     ~range(.x) + c(-1, 1), c(NA, 4))) {
    plot <- p + ggplot2::scale_x_continuous(limits = limit)
    reference <- his_build(plot + ggplot2::geom_histogram(
      data = samples, ggplot2::aes(x, ggplot2::after_stat(count)),
      inherit.aes = FALSE, binwidth = 1, position = "identity"))$data[[2L]]
    actual <- his_test_build(plot, data = samples, binwidth = 1)$data[[2L]]
    expect_equal(actual[c("x", "count")], reference[c("x", "count")])
  }
})

test_that("external density domains follow each panel's position scale", {
  d <- rbind(transform(his_test_plot()$data, panel = "A"),
             transform(his_test_plot()$data, x = x + 100, panel = "B"))
  samples <- d[d$x %in% c(2, 3, 102, 103), c("x", "panel")]
  for (scales in c("fixed", "free_x")) {
    p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
      ggplot2::facet_wrap(~panel, scales = scales)
    before <- his_build(p)
    reference <- his_build(p + ggplot2::geom_density(
      data = samples, ggplot2::aes(x, ggplot2::after_stat(density)),
      inherit.aes = FALSE, adjust = 1))$data[[2L]]
    built <- his_test_build(p, type = "d", data = samples, adjust = 1)
    fields <- c("x", "density", "n", "PANEL")
    expect_equal(built$data[[2L]][fields], reference[fields])
    expect_identical(built$data[[1L]], before$data[[1L]])
    for (i in seq_along(before$layout$panel_params))
      expect_equal(built$layout$panel_params[[i]]$x.range,
                   before$layout$panel_params[[i]]$x.range)
  }
})

test_that("time-difference samples retain native units and statistics", {
  for (units in c("hours", "secs")) {
    d <- his_test_plot()$data
    d$x <- as.difftime(d$x, units = units)
    p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
    before <- suppressMessages(his_build(p))
    for (type in c("h", "d")) {
      native <- if (type == "h") ggplot2::geom_histogram(
        ggplot2::aes(y = ggplot2::after_stat(count)), binwidth = 1,
        position = "identity") else ggplot2::geom_density(adjust = 1)
      reference <- suppressMessages(his_build(p + native))$data[[2L]]
      built <- suppressMessages(his_test_build(p, type = type, binwidth = 1, adjust = 1))
      fields <- if (type == "h") c("x", "count") else c("x", "density", "n")
      expect_equal(built$data[[2L]][fields], reference[fields])
      expect_identical(built$data[[1L]], before$data[[1L]])
      expect_equal(built$layout$panel_params[[1L]]$x.range,
                   before$layout$panel_params[[1L]]$x.range)
    }
    expect_identical(units(d$x), units)
  }
})

test_that("distribution layers preserve native after-scale x mappings", {
  for (type in c("h", "d")) {
    calls <- 0L
    modify_x <- function(x) { calls <<- calls + 1L; x * 2 }
    p <- his_test_plot()
    p$mapping <- ggplot2::aes(ggplot2::stage(start = x,
      after_scale = modify_x(x)), y)
    native <- if (type == "h") ggplot2::geom_histogram(
      ggplot2::aes(y = ggplot2::after_stat(count)), binwidth = 1,
      position = "identity") else ggplot2::geom_density(adjust = 1)
    reference <- his_build(p + native)
    native_calls <- calls
    calls <- 0L
    q <- fmt_his(p, type = type, binwidth = 1, adjust = 1)
    expect_equal(calls, 0L)
    built <- his_build(q)
    expect_equal(calls, native_calls)
    fields <- if (type == "h") c("x", "xmin", "xmax", "count") else
      c("x", "density", "n")
    expect_equal(built$data[[2L]][fields], reference$data[[2L]][fields])
    expect_identical(built$data[[1L]], reference$data[[1L]])
    expect_equal(built$layout$panel_params[[1L]]$x.range,
                 his_build(p)$layout$panel_params[[1L]]$x.range)
  }
})

test_that("unscaled histograms work without an explicit x scale", {
  d <- his_test_plot()$data
  d$x <- d$x / 4
  p <- ggplot2::ggplot(d, ggplot2::aes(I(x), y)) + ggplot2::geom_point() +
    ggplot2::coord_cartesian(xlim = c(0, 1), ylim = c(0, 10), expand = FALSE)
  reference <- suppressWarnings(his_build(p + ggplot2::geom_histogram(
    ggplot2::aes(y = ggplot2::after_stat(count)), binwidth = 0.25,
    position = "identity")))$data[[2L]]
  skip_if(!nrow(reference), "Native ggplot2 does not support this unscaled histogram.")
  before <- his_build(p)
  q <- fmt_his(p, binwidth = 0.25)
  built <- his_build(q)
  expect_equal(built$data[[2L]][c("x", "count")], reference[c("x", "count")])
  expect_equal(sum(built$data[[2L]]$count), 60)
  expect_identical(built$data[[1L]], before$data[[1L]])
  expect_equal(built$layout$panel_params[[1L]]$x.range,
               before$layout$panel_params[[1L]]$x.range)
  expect_null(p$scales$get_scales("x"))
  expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
})

test_that("binned position scales retain native statistics and mapped geometry", {
  d <- his_test_plot()$data
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  unscaled <- p
  unscaled$mapping <- ggplot2::aes(I(x), y)
  logged <- ggplot2::ggplot(transform(d, x = 10^x), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  plots <- list(p + ggplot2::scale_x_binned(n.breaks = 3),
    logged + ggplot2::scale_x_binned(n.breaks = 3, transform = "log10"),
    unscaled + ggplot2::scale_x_binned(n.breaks = 3, limits = c(1, 3)))
  for (plot in plots) {
    before <- his_build(plot)
    for (type in c("h", "d")) {
      native <- if (type == "h") ggplot2::geom_histogram(
        ggplot2::aes(y = ggplot2::after_stat(count)), binwidth = 1,
        position = "identity") else ggplot2::geom_density(adjust = 1)
      reference <- his_build(plot + native)$data[[2L]]
      built <- his_test_build(plot, type = type, binwidth = 1, adjust = 1)
      fields <- if (type == "h") c("x", "xmin", "xmax", "count") else
        c("x", "density", "n")
      expect_equal(built$data[[2L]][fields], reference[fields])
      expect_identical(built$data[[1L]], before$data[[1L]])
      expect_equal(built$layout$panel_params[[1L]]$x.range,
                   before$layout$panel_params[[1L]]$x.range)
      expect_false(".fmt_his_binned" %in% names(built$data[[2L]]))
    }
  }
})

test_that("individual facets can mix binned and continuous position scales", {
  skip_if_not_installed("ggh4x")
  d <- rbind(transform(his_test_plot()$data, panel = "A"),
             transform(his_test_plot()$data, panel = "B"))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(~panel, scales = "free_x") +
    ggh4x::facetted_pos_scales(x = list(ggplot2::scale_x_continuous(),
      ggplot2::scale_x_binned(n.breaks = 3)))
  before <- his_build(p)
  for (type in c("h", "d")) {
    native <- if (type == "h") ggplot2::geom_histogram(
      ggplot2::aes(y = ggplot2::after_stat(count)), binwidth = 1,
      position = "identity") else ggplot2::geom_density(adjust = 1)
    reference <- his_build(p + native)$data[[2L]]
    built <- his_test_build(p, type = type, binwidth = 1, adjust = 1)
    fields <- c("x", "PANEL", if (type == "h") "count" else "density")
    expect_equal(built$data[[2L]][fields], reference[fields])
    expect_identical(built$data[[1L]], before$data[[1L]])
    expect_false(".fmt_his_binned" %in% names(built$data[[2L]]))
  }
})

test_that("histogram overlays retain native discrete-x validation", {
  for (x in list(factor(rep(1:3, each = 20)), rep(c("A", "B", "C"), each = 20),
                 rep(c(TRUE, FALSE), each = 30))) {
    p <- his_test_plot()
    p$data$x <- x
    expect_error(his_build(fmt_his(p, binwidth = 1)), "requires a continuous")
  }
})

test_that("distribution overlays interpolate extreme finite ranges", {
  d <- data.frame(x = rep(1:3, c(2L, 3L, 4L)), y = 1:9)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  explicit <- his_build(fmt_his(p, type = "h", binwidth = 1, y_rescale = c(-1e308, 1e308)))$data[[2L]]
  expect_equal(explicit$y / 1e308, c(0, .5, 1))
  p <- p + ggplot2::coord_cartesian(ylim = c(-1e308, 1e308), expand = FALSE)
  automatic <- his_build(fmt_his(p, type = "h", binwidth = 1))$data[[2L]]
  expect_equal(automatic$y / 1e308, c(-.7, -.55, -.4))
  expect_equal(automatic$ymin / 1e308, rep(-1, 3L))
})

test_that("distribution overlays find explicit variables in their source layer", {
  parent <- data.frame(x = 1:5, y = 1:5)
  layer <- data.frame(score = c(1, 2, 4, 5), y = 1:4)
  plot <- ggplot2::ggplot(parent, ggplot2::aes(x, y)) +
    ggplot2::geom_point(data = layer, ggplot2::aes(x = score))
  result <- his_build(fmt_his(plot, con_var = "score", binwidth = 1))$data[[2L]]
  reference <- his_build(fmt_his(plot, data = layer, con_var = "score",
                                           binwidth = 1))$data[[2L]]
  expect_identical(result[c("x", "count")], reference[c("x", "count")])
  expect_error(fmt_his(plot, data = parent, con_var = "score"), "not found")
})

test_that("distribution overlays decode integer64 samples before counting", {
  skip_if_not_installed("bit64")
  plot <- ggplot2::ggplot(data.frame(x = 1:5, y = 1:5), ggplot2::aes(x, y)) + ggplot2::geom_point()
  values <- c(1, 2, 4, 5)
  expected <- his_build(fmt_his(plot, data = data.frame(score = values),
                                          con_var = "score", binwidth = 1))$data[[2L]]
  result <- his_build(fmt_his(plot, data = data.frame(score = bit64::as.integer64(values)),
                                        con_var = "score", binwidth = 1))$data[[2L]]
  expect_identical(result[c("x", "count")], expected[c("x", "count")])
  density <- his_build(fmt_his(plot, data = data.frame(score = bit64::as.integer64(values)),
                                         con_var = "score", type = "density"))$data[[2L]]
  expect_true(any(density$density > 0))
})

test_that("distribution overlays map a literal data-pronoun column", {
  plot <- ggplot2::ggplot(data.frame(x = 1:5, y = 1:5), ggplot2::aes(x, y)) + ggplot2::geom_point()
  values <- data.frame(.data = c(1, 2, 4, 5))
  expected <- his_build(fmt_his(plot, data = setNames(values, "score"),
                                          con_var = "score", binwidth = 1))$data[[2L]]
  result <- his_build(fmt_his(plot, data = values, con_var = ".data",
                                        binwidth = 1))$data[[2L]]
  expect_identical(result[c("x", "count", "y")], expected[c("x", "count", "y")])
  deferred <- his_build(fmt_his(plot, data = function(...) values, con_var = ".data",
                                          binwidth = 1))$data[[2L]]
  expect_identical(deferred[c("x", "count")], expected[c("x", "count")])
})

test_that("distribution overlays map a literal environment-pronoun column", {
  plot <- ggplot2::ggplot(data.frame(x = 1:5, y = 1:5), ggplot2::aes(x, y)) + ggplot2::geom_point()
  values <- data.frame(.env = c(1, 2, 4, 5), .fmt_his_x = 11:14)
  expected <- his_layer_data(fmt_his(plot, data = setNames(values, c("score", "other")),
    con_var = "score", binwidth = 1), 2L)
  for (input in list(values, function(...) values)) {
    result <- his_layer_data(fmt_his(plot, data = input, con_var = ".env", binwidth = 1), 2L)
    expect_identical(result[c("x", "count")], expected[c("x", "count")])
  }
})

test_that("distribution overlays prefer sample layers over guides", {
  samples <- data.frame(x = rep(1:3, each = 4L), y = 1:12)
  guide <- data.frame(x = c(1, 3), y = c(1, 12))
  annotations <- list(
    ggplot2::geom_blank(ggplot2::aes(x, y), data = guide),
    ggplot2::geom_text(ggplot2::aes(x, y), data = guide, label = "guide")
  )
  for (annotation in annotations) {
    scaffold <- ggplot2::ggplot() + annotation
    p <- scaffold + ggplot2::geom_point(ggplot2::aes(x, y), data = samples)
    result <- his_layer_data(fmt_his(p, binwidth = 1), 3L)
    expected <- his_layer_data(fmt_his(p, data = samples, con_var = "x", binwidth = 1), 3L)
    expect_identical(result[c("x", "count")], expected[c("x", "count")])
    expect_equal(sum(his_layer_data(fmt_his(scaffold, binwidth = 1), 2L)$count), nrow(guide))
  }
})

test_that("distribution overlays exclude SPSS user-missing samples", {
  skip_if_not_installed("haven")
  p <- ggplot2::ggplot(data.frame(x = 1:5, y = 1:5), ggplot2::aes(x, y)) + ggplot2::geom_point()
  values <- haven::labelled_spss(c(1, 2, 4, 5, 97, 98, 99), na_values = 99,
    na_range = c(97, 98), label = "Score")
  stat <- function(samples, type) {
    his_layer_data(fmt_his(p, data = data.frame(score = samples),
      con_var = "score", type = type, binwidth = 1), 2L)
  }
  for (type in c("histogram", "density")) {
    columns <- if (type == "histogram") c("x", "count") else c("x", "density")
    expect_warning(observed <- stat(values, type), "Removed 3 rows")
    expect_identical(observed[columns], stat(c(1, 2, 4, 5), type)[columns])
  }
})

test_that("distribution overlays use nonempty layer data after empty plot data", {
  d <- data.frame(x = 1:6, y = 6:1, actual = 10:15)
  p <- ggplot2::ggplot(d[FALSE, ], ggplot2::aes(x, y)) +
    ggplot2::geom_point(ggplot2::aes(x = actual), data = d)
  reference <- ggplot2::ggplot(d, ggplot2::aes(actual, y)) + ggplot2::geom_point()
  draw <- function(plot, ...) his_layer_data(fmt_his(plot, binwidth = 1, ...), 2L)
  expect_identical(draw(p)$count, draw(reference)$count)
  expect_identical(draw(p)$x, draw(reference)$x)
  expect_equal(nrow(draw(p, data = d[FALSE, ], con_var = "x")), 0L)
})

test_that("distribution overlay panel indices are read once", {
  d <- data.frame(x = rep(1:10, 12L), y = 1:120, site = rep(letters[1:12], each = 10L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(~site, scales = "free")
  q <- fmt_his(p, binwidth = 1)
  expected <- his_build(q)$data[[2L]]
  fn <- fmt_his
  env <- new.env(parent = environment(fn))
  environment(fn) <- env
  env$fmt_his <- fn
  reads <- 0L
  env$as.integer <- function(x, ...) {
    if (is.factor(x) && length(x) == nrow(expected)) {
      reads <<- reads + 1L
      if (reads > 1L) stop("repeatedly decoded distribution panel indices")
    }
    base::as.integer(x, ...)
  }
  actual <- his_build(fn(p, binwidth = 1))$data[[2L]]
  expect_identical(reads, 1L)
  expect_identical(actual, expected)
})

test_that("complete histogram overlay inputs avoid all row copies", {
  p <- his_test_plot()
  expected <- his_test_build(p, con_var = "x", binwidth = 1)$data
  fn <- fmt_his
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (!missing(i) && is.data.frame(x) && identical(substitute(x), quote(data)) &&
        "x" %in% names(x) && is.logical(i) && length(i) == nrow(x) && all(i))
      stop("complete histogram frame copy")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(fn))
  local_mocked_bindings(fmt_his = fn)
  expect_identical(his_test_build(p, con_var = "x", binwidth = 1)$data, expected)
})

test_that("histogram overlay peaks reuse complete count vectors", {
  p <- his_test_plot()
  expected <- his_test_build(p, con_var = "x", binwidth = 1)$data
  fn <- fmt_his
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (!missing(i) && is.numeric(x) && identical(substitute(x), quote(values)) &&
        is.logical(i) && length(i) == length(x) && all(i))
      stop("complete histogram peak slice")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(fn))
  local_mocked_bindings(fmt_his = fn)
  expect_identical(his_test_build(p, con_var = "x", binwidth = 1)$data, expected)
})

test_that("distribution overlays reuse contiguous facet row codes", {
  d <- data.frame(x = seq(0, 10, length.out = 100L), g = rep(c("b", "a"), each = 50L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x)) +
    ggplot2::geom_histogram(bins = 20L) + ggplot2::facet_wrap(~g, scales = "free_x")
  fn <- fmt_his
  env <- new.env(parent = environment(fn))
  env$split <- function(x, f, ...) {
    if (identical(substitute(f), quote(match(panel, panels)))) stop("regrouped histogram panel codes")
    base::split(x, f, ...)
  }
  environment(fn) <- env
  env$fmt_his <- fn
  expected <- his_build(fmt_his(p, binwidth = .2))$data
  expect_identical(his_build(fn(p, binwidth = .2))$data, expected)
})

test_that("histogram layer fallback keeps its effective x mapping", {
  d <- data.frame(actual = 1:10, y = 10:1)
  p <- ggplot2::ggplot(mapping = ggplot2::aes(x, y)) +
    ggplot2::geom_point(ggplot2::aes(x = actual), data = d)
  ref <- ggplot2::ggplot(d, ggplot2::aes(actual, y)) + ggplot2::geom_point()
  overlay <- function(p, ...) his_layer_data(fmt_his(p, binwidth = 1, ...), 2L)
  expect_identical(overlay(p)$count, overlay(ref)$count)
  expect_identical(overlay(p)$x, overlay(ref)$x)
  expect_identical(overlay(p, con_var = "actual")$x, overlay(ref)$x)
})

test_that("removing built distribution layers restores facet training", {
  d <- data.frame(x = 1:6, y = 6:1)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  q <- his_build(fmt_his(p, binwidth = 1))$plot
  q$layers <- Filter(function(layer) !inherits(layer, "LayerHis"), q$layers)
  added <- ggplot2::geom_point(data = data.frame(x = 100, y = 100))
  actual <- his_build(q + added)
  expected <- his_build(p + added)
  expect_identical(actual$layout$panel_params[[1L]]$x.range,
                   expected$layout$panel_params[[1L]]$x.range)
  expect_identical(actual$data[[2L]]$x, expected$data[[2L]]$x)
  expect_identical(actual$data[[2L]]$y, expected$data[[2L]]$y)
})

test_that("overlay height adjustment uses contiguous panel positions directly", {
  d <- data.frame(x = rep(1:10, 4L), y = 1:40, g = rep(letters[1:4], each = 10L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() + ggplot2::facet_wrap(~g)
  fn <- fmt_his
  env <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(panel)) && identical(substitute(table), quote(panels)))
      stop("rematched contiguous overlay panel positions")
    base::match(x, table, ...)
  }), parent = environment(fn))
  environment(fn) <- env
  env$fmt_his <- fn
  expect_identical(his_layer_data(fn(p, binwidth = 1), 2L),
    his_layer_data(fmt_his(p, binwidth = 1), 2L))
})

test_that("complete histogram overlays do not allocate finite bin flags", {
  d <- data.frame(x = seq(0, 5, length.out = 32L), y = 1:32)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  fn <- fmt_his
  env <- list2env(list(is.finite = function(x) {
    if (identical(substitute(x), quote(values)) && length(x) > 1L)
      stop("allocated finite flags for complete overlay bins")
    base::is.finite(x)
  }), parent = environment(fn))
  environment(fn) <- env
  env$fmt_his <- fn
  draw <- function(f, type) his_layer_data(f(p, type = type, binwidth = 0.4), 2L)
  for (type in c("histogram", "density")) expect_identical(draw(fn, type), draw(fmt_his, type))
})

test_that("single-panel histogram overlays reuse the full row sequence", {
  d <- data.frame(x = rep(1:8, each = 3L), y = 1:24)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  fn <- fmt_his
  env <- list2env(list(split = function(x, f, ...) {
    if (identical(substitute(f), quote(panel_codes)) && nlevels(f) == 1L)
      stop("split an unfaceted histogram overlay")
    base::split(x, f, ...)
  }), parent = environment(fn))
  environment(fn) <- env
  env$fmt_his <- fn
  draw <- function(f, p) his_layer_data(f(p, binwidth = 1), 2L)
  expect_identical(draw(fn, p), draw(fmt_his, p))
  faceted <- p + ggplot2::facet_wrap(ggplot2::vars(y %% 2L))
  expect_identical(draw(fn, faceted), draw(fmt_his, faceted))
})

test_that("finite overlay panels skip complete input flags", {
  p <- ggplot2::ggplot(data.frame(x = seq(.5, 9.5, by = .5), y = seq_len(19L)),
                       ggplot2::aes(x, y)) + ggplot2::geom_point()
  p <- fmt_his(p, binwidth = 1)
  expected <- his_build(p)$data
  # the overlay is drawn first (2026-12-09)
  layer <- p$layers[[1L]]
  parent <- layer$stat
  f <- environment(parent$compute_panel)$f
  environment(f) <- list2env(list(is.finite = function(x) {
    if (length(x) == nrow(p$data) && all(base::is.finite(x)))
      stop("flagged wholly finite histogram overlay inputs")
    base::is.finite(x)
  }), parent = environment(f))
  p$layers[[1L]]$stat <- ggplot2::ggproto(NULL, parent, compute_panel = f)
  expect_warning(actual <- his_build(p)$data, NA)
  expect_identical(actual, expected)
})

test_that("single-panel distributions rescale the entire bin vector directly", {
  d <- data.frame(x = rep(1:80, each = 3L), y = 1:240)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  fn <- fmt_his
  env <- list2env(list(seq_len = function(length.out) {
    if (identical(substitute(length.out), quote(nrow(data))) &&
        inherits(sys.frame(sys.parent())$layer, "LayerHis") && length.out > 1L)
      stop("built a row selection for the entire overlay")
    base::seq_len(length.out)
  }), parent = environment(fn))
  environment(fn) <- env
  env$fmt_his <- fn
  draw <- function(f, type, range = NULL) {
    his_layer_data(f(p, type = type, binwidth = 1, y_rescale = range), 2L)
  }
  for (type in c("histogram", "density")) {
    expect_identical(draw(fn, type), draw(fmt_his, type))
    expect_identical(draw(fn, type, c(2L, 7L)), draw(fmt_his, type, c(2L, 7L)))
    layer <- draw(fn, type, c(2L, 7L))
    expect_gte(min(layer$y), 2)
    expect_equal(max(layer$y), 7)
    expect_identical(layer$y, layer$ymax)
  }
})

test_that("One-bin histogram facets reuse the position of each bin", {
  d <- data.frame(x = rep(seq(.2, .3, length.out = 10L), 8L),
                  y = rep(1:5, 16L), g = rep(letters[1:8], each = 10L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() + ggplot2::facet_wrap(~g)
  f <- fmt_his
  environment(f) <- list2env(list(split = function(x, f, ...) {
    if (identical(substitute(x), quote(seq_len(nrow(data))))) stop("split singleton histogram facet rows")
    base::split(x, f, ...)
  }), parent = environment(f))
  environment(f)$fmt_his <- f
  run <- function(fn) his_build(suppressMessages(fn(p, binwidth = 2)))$data[[2L]]
  want <- run(fmt_his)
  expect_identical(run(f), want)
  expect_equal(nrow(want), 8L)
})

test_that("Histogram panels aligned to the layout need no matching permutation", {
  d <- data.frame(x = rep(1:4, 7L), y = 1:28, g = rep(letters[1:7], each = 4L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() + ggplot2::facet_wrap(~g)
  f <- fmt_his
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(panels)) && identical(x, table))
      stop("matched histogram panels already in facet order")
    base::match(x, table, ...)
  }), parent = environment(f))
  environment(f)$fmt_his <- f
  run <- function(fn) his_build(suppressMessages(fn(p, binwidth = 1)))$data[[2L]]
  expect_identical(run(f), run(fmt_his))
})

test_that("Uniform nonzero histogram bins use the same overlay coordinate", {
  d <- data.frame(x = rep(1:8, each = 12L), y = seq_len(96L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  f <- fmt_his
  environment(f) <- list2env(list("/" = function(e1, e2) {
    if (identical(substitute(e1), quote(values)) && length(e1) > 1L && min(e1) == max(e1))
      stop("divided each uniform histogram bin")
    base::"/"(e1, e2)
  }), parent = environment(f))
  environment(f)$fmt_his <- f
  draw <- function(fn) his_build(fn(p, binwidth = 1))$data[[2L]]
  expect_identical(draw(f), draw(fmt_his))
  expect_length(unique(draw(f)$y), 1L)
})

test_that("Dense histogram facet rows reuse ordered panel runs", {
  d <- data.frame(x = rep(seq_len(520L), 2L), y = seq_len(1040L),
                  g = rep(c("a", "b"), each = 520L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() + ggplot2::facet_wrap(~g)
  f <- fmt_his
  environment(f) <- list2env(list(split = function(x, f, ...) {
    if (identical(substitute(f), quote(panel_codes)) && length(x) >= 1024L)
      stop("split ordered histogram panels")
    base::split(x, f, ...)
  }), parent = environment(f))
  environment(f)$fmt_his <- f
  build <- function(fn) his_build(fn(p, binwidth = 1))$data[[2L]]
  expect_identical(build(f), build(fmt_his))
})

test_that("Repeated distribution underlays prefer the original point data", {
  original <- data.frame(x = rep(1:3, c(6L, 4L, 2L)), y = seq_len(12L))
  external <- data.frame(x = rep(1:3, c(2L, 4L, 6L)))
  p <- ggplot2::ggplot() + ggplot2::geom_point(ggplot2::aes(x, y), data = original)
  injected <- fmt_his(p, data = external, con_var = "x", binwidth = 1)
  out <- ggplot2::ggplot_build(fmt_his(injected, binwidth = 1))
  expect_equal(out$data[[1L]]$count, c(2, 4, 6))
  expect_equal(out$data[[2L]]$count, c(6, 4, 2))
  expect_identical(out$data[[3L]], ggplot2::ggplot_build(p)$data[[1L]])
})

test_that("Histogram insertion orders its leading underlays without cumulative layer scans", {
  p <- his_test_plot()
  f <- fmt_his
  environment(f) <- list2env(list(cumprod = function(...) stop("allocated cumulative overlay placement")),
                            parent = environment(f))
  actual <- f(f(p, binwidth = 1), binwidth = 2)
  expect_identical(unname(vapply(actual$layers, inherits, logical(1), "LayerHis")), c(TRUE, TRUE, FALSE))
  expect_equal(ggplot2::ggplot_build(actual)$data[[1L]]$count, c(10, 20, 30))
})

test_that("Explicit histogram source mappings use only their own data column", {
  p <- his_test_plot()
  out <- fmt_his(p, con_var = "x", binwidth = 1)
  mapping <- out$layers[[1L]]$mapping$x
  expect_identical(rlang::quo_get_env(mapping), baseenv())
  expect_identical(rlang::quo_get_expr(mapping), quote(.data[["x"]]))
  expect_equal(ggplot2::ggplot_build(out)$data[[1L]]$count, c(10, 20, 30))
})

test_that("Histogram overlays find an inherited x column in a native layer", {
  d <- data.frame(x = 1:6, y = 6:1)
  for (mapping in list(ggplot2::aes(x, y), ggplot2::aes(.data$x, y),
                       ggplot2::aes(.data[["x"]], y))) {
    p <- ggplot2::ggplot(data.frame(y = 8:9), mapping) + ggplot2::geom_point(data = d)
    out <- fmt_his(p, binwidth = 1)
    built <- ggplot2::ggplot_build(out)$data
    expect_equal(sum(built[[1L]]$count), nrow(d))
    expect_equal(built[[2L]]$x, d$x)
  }
  x <- 12:13
  plot <- ggplot2::ggplot(data.frame(y = 1:2), ggplot2::aes(x, y)) + ggplot2::geom_point()
  expect_equal(sum(ggplot2::ggplot_build(fmt_his(plot, binwidth = 1))$data[[1L]]$count), 2)
})

test_that("Layer-free histogram inputs still train both native position scales", {
  data <- data.frame(x = 11:16, y = 108:113)
  p <- ggplot2::ggplot(data, ggplot2::aes(x, y))
  panel_ranges <- function(plot) ggplot2::ggplot_build(plot)$layout$panel_params[[1L]][
    c("x.range", "y.range")
  ]
  out <- fmt_his(p, binwidth = 1)
  expect_identical(panel_ranges(out), panel_ranges(p))
  expect_equal(ggplot2::layer_data(out)$count, rep(1, 6))
})

test_that("Native histogram ranges train on endpoints without changing bin counts", {
  d <- data.frame(x = seq(0, 5, length.out = 1300L), y = seq_len(1300L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  ranges <- function(built) built$layout$panel_params[[1L]][c("x.range", "y.range")]
  before <- ranges(ggplot2::ggplot_build(p))
  lengths <- integer()
  train <- scales::train_continuous
  local_mocked_bindings(train_continuous = function(new, ...) {
    lengths <<- c(lengths, length(new))
    train(new, ...)
  }, .package = "scales")
  built <- ggplot2::ggplot_build(fmt_his(p, binwidth = 1))
  expect_identical(sum(lengths == nrow(d)), 4L)
  expect_identical(ranges(built), before)
  expect_equal(sum(built$data[[1L]]$count), nrow(d))
})

test_that("Histogram overlays transform explicit ranges once per shared y scale", {
  transformed <- 0L
  fixed <- c(13.125, 16.875)
  tr <- scales::new_transform("tracked", transform = function(x) {
    if (identical(x, fixed)) transformed <<- transformed + 1L
    x * 2
  }, inverse = function(x) x / 2)
  d <- data.frame(x = rep(1:8, 3L), y = rep(4:11, 3L), g = rep(letters[1:3], each = 8L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(ggplot2::vars(g)) + ggplot2::scale_y_continuous(transform = tr)
  result <- ggplot2::ggplot_build(fmt_his(p, y_rescale = fixed, binwidth = 2L))
  expect_identical(transformed, 1L)
  overlays <- Filter(function(layer) all(c("count", "ymin", "ymax") %in% names(layer)), result$data)
  expect_length(overlays, 1L)
  hist <- overlays[[1L]]
  expect_equal(range(hist$ymax)[[2L]], 2 * fixed[[2L]])
  expect_equal(unique(hist$ymin), 2 * fixed[[1L]])
})

test_that("Histogram facet endpoints rule out a single panel without scanning all bins", {
  d <- data.frame(x = rep(seq_len(100L), 2L), y = seq_len(200L),
                  facet = rep(c("A", "B"), each = 100L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(~facet)
  f <- fmt_his
  environment(f) <- list2env(list(min = function(..., na.rm = FALSE) {
    if (identical(substitute(list(...))[[2L]], quote(panel)) && length(list(...)[[1L]]) > 32L)
      stop("scanned histogram bins to check a single panel despite differing endpoints")
    base::min(..., na.rm = na.rm)
  }), parent = environment(f))
  environment(f)[["fmt_his"]] <- f
  run <- function(fn) ggplot2::ggplot_build(fn(p, binwidth = 2))[["data"]]
  expect_equal(run(f), run(fmt_his))
})

test_that("Explicit histogram ranges skip reading coordinate bounds", {

  ref <- ggplot2::ggplot_build(fmt_his(his_test_plot(), y_rescale = c(2, 6), binwidth = 1))
  f <- fmt_his
  environment(f) <- list2env(list(grepl = function(pattern, x, ...) {
    if (identical(substitute(pattern), quote(axis))) stop("performed redundant work")
    base::grepl(pattern, x, ...)
  }), parent = environment(f))
  environment(f)$fmt_his <- f
  built <- ggplot2::ggplot_build(f(his_test_plot(), y_rescale = c(2, 6), binwidth = 1))
  expect_identical(built$data, ref$data)
})

test_that("Nonuniform histogram overlays reuse endpoint differences for their heights", {
  d <- data.frame(x = c(rep(1, 3L), rep(2, 6L), rep(3, 2L), 4), y = seq_len(12L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  f <- fmt_his
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(values)) && length(x) >= 4L && exists("peak", envir = parent.frame(), inherits = FALSE)) stop("performed redundant work")
    base::"min"(x, ...)
  }), parent = environment(f))
  environment(f)$fmt_his <- f
  build <- function(fn) ggplot2::ggplot_build(fn(p, binwidth = 1L))$data
  expect_identical(build(f), build(fmt_his))
})
