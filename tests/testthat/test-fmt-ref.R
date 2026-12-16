test_that("active reference styles validate before plot traversal", {
  for (arg in c("linetype", "linewidth", "color", "alpha")) {
    args <- c(list(plot = quote(stop("plot evaluated")), x = 1), stats::setNames(list(matrix(1)), arg))
    expect_error(do.call("fmt_ref", args), arg)
  }
  expect_error(fmt_ref(stop("plot evaluated"), x = 1, color = "invalid-colour"), "color")
})

test_that("reference positions reject geom intercept argument names", {
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 3:1), ggplot2::aes(x, y)) +
    ggplot2::geom_point()

  expect_error(fmt_ref(p, xintercept = 2), "xintercept")
  expect_error(fmt_ref(p, yintercept = 2), "yintercept")
  expect_error(fmt_ref(p, x = 2, xintercept = 3), "Use.*x")
  expect_error(fmt_plot(p, fmt_ref_list = list(yintercept = 2)), "yintercept")
})

test_that("colour arguments direct callers to the supported color parameter", {
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 3:1), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  for (args in list(list(x = 2, colour = "red"),
                    list(x = 2, color = "blue", colour = "red"),
                    list(colour = "red"), list(x = 2, colour = NULL))) {
    expect_error(do.call(fmt_ref, c(list(plot = p), args)), "Use.*color.*colour")
  }
  expect_error(fmt_plot(p, fmt_ref_list = list(x = 2, colour = "red")), "Use.*color")
  expect_no_warning(result <- fmt_ref(p, x = 2, color = "red"))
  expect_equal(as.character(ggplot2::ggplot_build(result)$data[[2]]$colour), "red")
})

test_that("reference positions add vertical and horizontal lines", {
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 3:1), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  result <- fmt_ref(p, x = 2, y = 1)
  data <- ggplot2::ggplot_build(result)$data

  expect_equal(data[[2]]$xintercept, 2)
  expect_equal(data[[3]]$yintercept, 1)
  expect_equal(data[[1]], ggplot2::ggplot_build(p)$data[[1]])
  expect_length(p$layers, 1L)
})

test_that("active references reject empty or non-vector styles early", {
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 3:1), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  styles <- list(linetype = "solid", linewidth = 0.5, color = "red", alpha = 0.8)
  for (name in names(styles)) {
    value <- styles[[name]]
    for (invalid in list(NULL, value[FALSE], as.list(value), matrix(value))) {
      args <- c(list(plot = p, x = 2), stats::setNames(list(invalid), name))
      expect_error(do.call(fmt_ref, args), paste0(name, ".*non-empty vector"))
    }
    args <- c(list(plot = p, y = 2, lineend = "round"),
              stats::setNames(list(NULL), name))
    expect_error(do.call(fmt_ref, args), paste0(name, ".*non-empty vector"))
  }
})

test_that("unused and native missing styles retain their existing meaning", {
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 3:1), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  expect_identical(fmt_ref(p, color = character(), alpha = NULL), p)
  expect_identical(fmt_ref(p, x = numeric(), y = NULL, linetype = list()), p)
  expect_no_error(result <- fmt_ref(p, x = c(1, 2), color = c(NA, "red"),
                                     linetype = c(0, 2), linewidth = c(0, 0.5),
                                     alpha = c(NA, 0.8)))
  expect_no_warning(ggplot2::ggplotGrob(result))
  expect_equal(as.numeric(ggplot2::ggplot_build(result)$data[[2]]$linetype), c(0, 2))
})

test_that("factor colors use labels and numeric palette colors retain their meaning", {
  skip_if_not_installed("ragg")
  capture_plot <- function(q) {
    capture <- ragg::agg_capture(width = 700, height = 480, res = 100)
    on.exit(grDevices::dev.off(), add = TRUE)
    print(q)
    capture(native = TRUE)
  }
  p <- ggplot2::ggplot(data.frame(x = 1:5, y = 5:1), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  for (colors in list(factor(c("red", "blue", NA), levels = c("blue", "red")),
                      c(2, 4), c("#FF000080", "#0000FF40", NA))) {
    expected_colors <- if (is.factor(colors)) as.character(colors) else colors
    expected <- p
    for (i in seq_len(3L)) {
      color <- rep_len(expected_colors, 3L)[i]
      expected <- expected + ggplot2::geom_vline(xintercept = i + 1, colour = color,
                                                 linetype = "dashed", linewidth = 0.5,
                                                 alpha = 0.8)
    }
    for (extra in list(list(), list(inherit.aes = FALSE))) {
      result <- do.call(fmt_ref, c(list(plot = p, x = 2:4, color = colors), extra))
      expect_true(identical(capture_plot(result), capture_plot(expected)))
    }
  }
})

test_that("returned reference plots do not retain data from peer plots", {
  plots <- local({
    make_plot <- function(n) {
      d <- data.frame(x = seq_len(n), y = sin(seq_len(n)), unused = cos(seq_len(n)))
      ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
    }
    list(small = make_plot(5L), large = make_plot(50000L))
  }, envir = new.env(parent = baseenv()))
  invisible(ggplot2::ggplotGrob(plots$small))
  peer_bytes <- length(serialize(plots$large$data, NULL))
  for (extra in list(list(), list(inherit.aes = FALSE))) {
    small_peer <- do.call(fmt_ref, c(list(plot = list(plots$small, plots$small),
                                         x = c(2, 4), y = 3), extra))[[1]]
    large_peer <- do.call(fmt_ref, c(list(plot = plots, x = c(2, 4), y = 3), extra))[[1]]
    extra_bytes <- length(serialize(large_peer, NULL)) - length(serialize(small_peer, NULL))
    expect_lt(extra_bytes, peer_bytes / 10)
    expect_equal(ggplot2::ggplot_build(large_peer)$data,
                 ggplot2::ggplot_build(small_peer)$data)
  }
})

test_that("multiple references share layers without changing per-line styles", {
  p <- ggplot2::ggplot(data.frame(x = 1:5, y = 5:1), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  result <- fmt_ref(p, x = c(2, 3, 4), y = c(1, 5),
                    color = c("red", "blue"), linetype = c("solid", "dashed"),
                    linewidth = c(0.3, 0.8), alpha = c(0.4, 0.9))
  expect_length(result$layers, 3L)
  data <- ggplot2::ggplot_build(result)$data
  expect_equal(data[[2]]$xintercept, c(2, 3, 4))
  expect_equal(as.character(data[[2]]$colour), c("red", "blue", "red"))
  expect_equal(as.character(data[[2]]$linetype), c("solid", "dashed", "solid"))
  expect_equal(as.numeric(data[[2]]$linewidth), c(0.3, 0.8, 0.3))
  expect_equal(as.numeric(data[[2]]$alpha), c(0.4, 0.9, 0.4))
  expect_equal(data[[3]]$yintercept, c(1, 5))
  expect_equal(as.character(data[[3]]$colour), c("red", "blue"))
  expect_equal(result$scales$scales, p$scales$scales)
})

test_that("reference styles survive facet replication", {
  p <- ggplot2::ggplot(data.frame(x = 1:6, y = 6:1, facet = rep(c("A", "B"), 3)),
                       ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(~facet)
  result <- fmt_ref(p, x = c(2, 4), color = c("red", "blue"))
  expect_length(result$layers, 2L)
  data <- ggplot2::ggplot_build(result)$data[[2]]
  for (panel in unique(data$PANEL)) {
    rows <- data[data$PANEL == panel, ]
    expect_equal(rows$xintercept, c(2, 4))
    expect_equal(as.character(rows$colour), c("red", "blue"))
  }
})

test_that("reference helper columns do not change facet panels", {
  helper_names <- paste0(".fmt_ref_", c("intercept", "group", "colour", "linetype",
                                       "linewidth", "alpha"))
  for (name in helper_names) {
    d <- data.frame(x = 1:6, y = 6:1)
    d[[name]] <- rep(c("A", "B"), 3)
    p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
    for (facet in list(ggplot2::facet_wrap(stats::reformulate(name)),
                       ggplot2::facet_grid(stats::reformulate(name)))) {
      input <- p + facet
      expected <- input + ggplot2::geom_vline(xintercept = 2, colour = "red",
                                               linetype = "dashed", linewidth = 0.5,
                                               alpha = 0.8) +
        ggplot2::geom_vline(xintercept = 4, colour = "blue", linetype = "dashed",
                            linewidth = 0.5, alpha = 0.8)
      expect_no_warning(result <- ggplot2::ggplot_build(
        fmt_ref(input, x = c(2, 4), color = c("red", "blue"))))
      native <- ggplot2::ggplot_build(expected)
      expect_equal(result$layout$layout, native$layout$layout, info = name)
      expect_equal(result$data, native$data, info = name)
    }
  }
  calls <- 0L
  p <- ggplot2::ggplot(mapping = ggplot2::aes(x, y)) +
    ggplot2::geom_point(data = function(d) {
      calls <<- calls + 1L
      data.frame(x = 1:4, y = 4:1, .fmt_ref_group = c("A", "B", "A", "B"))
    }) + ggplot2::facet_wrap(ggplot2::vars(tolower(.data[[".fmt_ref_group"]])))
  result <- fmt_ref(list(single = p, nested = p | p), x = c(2, 3))
  expect_equal(calls, 0L)
  for (q in .to_plot_list(result, recurse = TRUE)$plots) {
    expect_no_warning(built <- ggplot2::ggplot_build(q))
    expect_equal(nrow(built$layout$layout), 2L)
  }
})

test_that("safe extra geom arguments retain batched native rendering", {
  skip_if_not_installed("ragg")
  capture_plot <- function(q) {
    capture <- ragg::agg_capture(width = 700, height = 480, res = 100)
    on.exit(grDevices::dev.off(), add = TRUE)
    print(q)
    capture(native = TRUE)
  }
  p <- ggplot2::ggplot(data.frame(x = 1:6, y = 6:1, facet = rep(c("A", "B"), 3)),
                       ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(~facet)
  for (extra in list(list(na.rm = FALSE), list(na.rm = TRUE), list(lineend = "round"),
                     list(na.rm = TRUE, lineend = "square"))) {
    result <- do.call(fmt_ref, c(list(plot = p, x = c(2, 4), color = c("red", "blue"),
                                     linewidth = c(0.5, 1.5)), extra))
    expected <- p
    for (i in seq_len(2L)) {
      expected <- expected + do.call(ggplot2::geom_vline,
        c(list(xintercept = c(2, 4)[i], colour = c("red", "blue")[i],
               linetype = "dashed", linewidth = c(0.5, 1.5)[i], alpha = 0.8), extra))
    }
    expect_length(result$layers, 2L)
    data <- ggplot2::ggplot_build(result)$data[[2]]
    for (panel in unique(data$PANEL)) {
      rows <- data[data$PANEL == panel, ]
      expect_equal(rows$xintercept, c(2, 4))
      expect_equal(as.character(rows$colour), c("red", "blue"))
      expect_equal(as.numeric(rows$linewidth), c(0.5, 1.5))
    }
    expect_true(identical(capture_plot(result), capture_plot(expected)))
  }
  expect_warning(ggplot2::ggplotGrob(fmt_ref(p, x = c(2, NA), na.rm = FALSE)),
                 "Removed 2 rows")
  expect_no_warning(ggplot2::ggplotGrob(fmt_ref(p, x = c(2, NA), na.rm = TRUE)))
})

test_that("other geom arguments retain native per-line forwarding", {
  p <- ggplot2::ggplot(data.frame(x = 1:5, y = 5:1), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  for (extra in list(list(inherit.aes = FALSE), list(show.legend = TRUE),
                     list(lineend = c("round", "butt")))) {
    result <- do.call(fmt_ref, c(list(plot = p, x = c(2, 4)), extra))
    expected <- p
    for (x in c(2, 4)) {
      expected <- expected + do.call(ggplot2::geom_vline,
        c(list(xintercept = x, colour = "gray50", linetype = "dashed",
               linewidth = 0.5, alpha = 0.8), extra))
    }
    expect_length(result$layers, 3L)
    expect_equal(ggplot2::ggplot_build(result)$data,
                 ggplot2::ggplot_build(expected)$data)
  }
  expect_error(do.call(fmt_ref, c(list(plot = p, x = c(2, 4)),
                                list(na.rm = FALSE, na.rm = TRUE))),
               "matched by multiple actual arguments")
})

test_that("batched references render like native lines across plot layouts", {
  skip_if_not_installed("ragg")
  capture_plot <- function(q) {
    capture <- ragg::agg_capture(width = 700, height = 480, res = 100)
    on.exit(grDevices::dev.off(), add = TRUE)
    print(q)
    capture(native = TRUE)
  }
  add_native <- function(q, x) {
    for (i in seq_along(x)) {
      q <- q + ggplot2::geom_vline(xintercept = x[i], colour = c("red", "blue", "red")[i],
                                   linetype = c("solid", "dashed", "solid")[i],
                                   linewidth = c(0.3, 0.8, 0.3)[i], alpha = c(0.4, 0.9, 0.4)[i])
    }
    q + ggplot2::geom_hline(yintercept = 3, colour = "red", linetype = "solid",
                             linewidth = 0.3, alpha = 0.4)
  }
  d <- data.frame(x = 1:6, y = 6:1, facet = rep(c("A", "B"), 3))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = facet)) + ggplot2::geom_point()
  fixtures <- list(single = p, facet = p + ggplot2::facet_wrap(~facet),
                   flipped = p + ggplot2::coord_flip(), duplicate = p,
                   continuous = ggplot2::ggplot(d, ggplot2::aes(x, y, colour = x)) +
                     ggplot2::geom_point(),
                   nested = (p | patchwork::plot_spacer()) / (p | p))
  for (name in names(fixtures)) {
    x <- if (name == "duplicate") c(3, 3, 3) else c(2, 3, 4)
    expected <- if (name == "nested") {
      (add_native(p, x) | patchwork::plot_spacer()) / (add_native(p, x) | add_native(p, x))
    } else add_native(fixtures[[name]], x)
    result <- fmt_ref(fixtures[[name]], x = x, y = 3, color = c("red", "blue"),
                      linetype = c("solid", "dashed"), linewidth = c(0.3, 0.8),
                      alpha = c(0.4, 0.9))
    expect_identical(capture_plot(result), capture_plot(expected), info = name)
  }
})

test_that("reference positions follow date datetime and discrete scales", {
  dates <- as.Date("2026-01-01") + 0:3
  times <- as.POSIXct("2026-01-01 12:00:00", tz = "UTC") + (0:3) * 3600
  categories <- factor(c("B", "A", "C", "B"), levels = c("C", "B", "A"))
  for (x in list(dates, times, categories, as.character(categories))) {
    p <- ggplot2::ggplot(data.frame(x = x, y = 1:4), ggplot2::aes(x, y)) +
      ggplot2::geom_point()
    values <- x[c(2, 3)]
    result <- ggplot2::ggplot_build(fmt_ref(p, x = values))
    expected <- ggplot2::ggplot_build(p + ggplot2::geom_vline(xintercept = values))
    expect_equal(result$data[[2]]$xintercept, expected$data[[2]]$xintercept)
    expect_equal(result$data[[1]], expected$data[[1]])
    expect_equal(result$layout$panel_params[[1]]$x.range,
                 expected$layout$panel_params[[1]]$x.range)
  }
})

test_that("reference positions follow transformed axes and coordinate limits", {
  p <- ggplot2::ggplot(data.frame(x = 1:6, y = 6:1), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  fixtures <- list(p + ggplot2::scale_x_log10() + ggplot2::scale_y_reverse(),
                   p + ggplot2::scale_y_log10() + ggplot2::coord_cartesian(xlim = c(2, 4)))
  for (input in fixtures) {
    result <- ggplot2::ggplot_build(fmt_ref(input, x = c(2, 5), y = c(2, 4)))
    expected <- ggplot2::ggplot_build(input + ggplot2::geom_vline(xintercept = c(2, 5)) +
                                       ggplot2::geom_hline(yintercept = c(2, 4)))
    expect_equal(result$data[[2]]$xintercept, expected$data[[2]]$xintercept)
    expect_equal(result$data[[3]]$yintercept, expected$data[[3]]$yintercept)
    expect_equal(result$layout$panel_params[[1]]$x.range,
                 expected$layout$panel_params[[1]]$x.range)
    expect_equal(result$layout$panel_params[[1]]$y.range,
                 expected$layout$panel_params[[1]]$y.range)
  }
})

test_that("infinite and missing positions retain native handling", {
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 3:1), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  result <- fmt_ref(p, x = c(-Inf, Inf, NA_real_))
  expect_equal(ggplot2::ggplot_build(result)$data[[2]]$xintercept, c(-Inf, Inf, NA_real_))
  expect_no_warning(ggplot2::ggplotGrob(fmt_ref(p, x = c(-Inf, Inf), y = c(-Inf, Inf))))
  expect_no_warning(ggplot2::ggplotGrob(fmt_ref(p, x = c(NA_real_, 2), na.rm = TRUE)))
})

test_that("nested containers retain names annotations placeholders and caller objects", {
  input <- local({
    d <- data.frame(x = 1:4, y = 4:1)
    p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
    nested <- ((p | patchwork::plot_spacer()) / (p | p)) +
      patchwork::plot_annotation(title = "Keep", caption = "Caption", tag_levels = "A")
    list(first = p, nested = nested, spacer = patchwork::plot_spacer(),
         guide = patchwork::guide_area(),
         wrapped = patchwork::wrap_elements(grid::textGrob("Wrapped")))
  }, envir = new.env(parent = baseenv()))
  nested <- input$nested
  # Warm native drawing-method caches before comparing serialized plot objects.
  invisible(patchwork::patchworkGrob(nested))
  before <- serialize(input, NULL)
  result <- fmt_ref(input, x = c(2, 3), y = 2)
  expect_identical(names(result), names(input))
  expect_identical(result$nested$patches$layout, nested$patches$layout)
  expect_identical(result$nested$patches$annotation, nested$patches$annotation)
  for (name in c("spacer", "guide", "wrapped")) expect_identical(result[[name]], input[[name]])
  plots <- .to_plot_list(result, recurse = TRUE)$plots
  expect_length(plots, 4L)
  expect_equal(vapply(plots, function(q) length(q$layers), integer(1)), rep(3L, 4L))
  expect_no_error(patchwork::patchworkGrob(result$nested))
  expect_true(identical(serialize(input, NULL), before))
})

test_that("inset overlays and freed patchwork alignment are preserved", {
  p <- ggplot2::ggplot(data.frame(x = 1:4, y = 4:1), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  overlay <- (p | p) & ggplot2::labs(title = "Inset")
  input <- (p | p) + patchwork::inset_element(overlay, 0.6, 0.6, 1, 1)
  inputs <- list(input, patchwork::free(input, side = "l"))
  for (original in inputs) {
    result <- fmt_ref(original, x = 2)
    expect_length(.to_plot_list(result, recurse = TRUE)$plots, 2L)
    expect_identical(result$patches$layout, original$patches$layout)
    expect_identical(attr(result, "patchwork_free_settings"),
                     attr(original, "patchwork_free_settings"))
    expect_no_error(patchwork::patchworkGrob(result))
  }
})

test_that("reference construction preserves RNG and defers layer data callbacks", {
  calls <- 0L
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 3:1), ggplot2::aes(x, y)) +
    ggplot2::geom_point(data = function(d) {
      calls <<- calls + 1L
      d
    })
  set.seed(42)
  seed <- .Random.seed
  nested <- (p | patchwork::plot_spacer()) / (p | p)
  for (input in list(p, nested, list(A = p, B = p), list())) {
    expect_identical(fmt_ref(input), input)
    expect_identical(fmt_ref(input, x = numeric(), y = numeric()), input)
  }
  result <- fmt_ref(p, x = c(1, 2), y = 2)
  expect_equal(calls, 0L)
  expect_identical(.Random.seed, seed)
  expect_error(fmt_ref(1), "ggplot")
  expect_error(fmt_ref(list(p, "invalid")), "ggplot")
  expect_no_error(ggplot2::ggplot_build(result))
  expect_equal(calls, 1L)
})

test_that("new reference layers can be edited independently across subplots", {
  p <- ggplot2::ggplot(data.frame(x = 1:4, y = 4:1), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  for (input in list(list(first = p, second = p), (p | patchwork::plot_spacer()) / p)) {
    for (extra in list(list(), list(inherit.aes = FALSE))) {
      result <- do.call(fmt_ref, c(list(plot = input, x = c(2, 3), y = c(2, 3),
                                       color = c("blue", "black")), extra))
      leaves <- .to_plot_list(result, recurse = TRUE)$plots
      first <- leaves[[1]]
      second <- leaves[[2]]
      before <- ggplot2::ggplot_build(second)$data
      for (i in seq.int(2L, length(first$layers))) {
        second_data <- second$layers[[i]]$data
        second_styles <- second$layers[[i]]$aes_params
        first$layers[[i]]$data[[1L]][1L] <- 99
        first$layers[[i]]$aes_params$colour <- "purple"
        expect_equal(second$layers[[i]]$data, second_data)
        expect_equal(second$layers[[i]]$aes_params, second_styles)
      }
      expect_equal(ggplot2::ggplot_build(second)$data, before)
      expect_length(p$layers, 1L)
    }
  }
})

test_that("repeated reference calls append lines without changing earlier plots", {
  p <- ggplot2::ggplot(data.frame(x = 1:4, y = 4:1), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  first <- fmt_ref(p, x = c(1, 3), color = "red")
  result <- fmt_ref(first, y = c(2, 4), color = "blue")
  data <- ggplot2::ggplot_build(result)$data
  expect_length(p$layers, 1L)
  expect_length(first$layers, 2L)
  expect_length(result$layers, 3L)
  expect_equal(data[[2]]$xintercept, c(1, 3))
  expect_equal(data[[3]]$yintercept, c(2, 4))
  expect_equal(as.character(data[[2]]$colour), rep("red", 2))
  expect_equal(as.character(data[[3]]$colour), rep("blue", 2))
})

test_that("reference positions reject multidimensional and nested inputs before plot work", {
  for (arg in c("x", "y")) {
    for (bad in list(matrix(1:4, 2), array(1, c(1, 1, 1)), list(1, 2), expression(1, 2))) {
      args <- list(plot = quote(stop("plot evaluated")))
      args[arg] <- list(bad)
      expect_error(do.call(fmt_ref, args), arg)
    }
  }
})

test_that("reference lines decode serialized integer64 positions", {
  skip_if_not_installed("bit64")
  scratch <- withr::local_tempdir()
  input <- file.path(scratch, "input.rds")
  script <- file.path(scratch, "verify.R")
  path <- getNamespaceInfo(asNamespace("UtilsR"), "path")
  saveRDS(list(path = path, libs = .libPaths(), x = bit64::as.integer64(c(2L, 5L)),
    y = bit64::as.integer64(c(3L, 6L))), input)
  writeLines(c(sprintf("payload <- readRDS(%s)", deparse(input)),
    '.libPaths(payload[["libs"]])',
    'path <- payload[["path"]]',
    'if (file.exists(file.path(path, "Meta", "package.rds"))) {',
    '  library("UtilsR", lib.loc = dirname(path))',
    '} else {',
    '  pkgload::load_all(path, quiet = TRUE)',
    '}',
    'stopifnot(!("bit64" %in% loadedNamespaces()))',
    'p <- ggplot2::ggplot(data.frame(x = 1:8, y = 1:8), ggplot2::aes(x, y)) + ggplot2::geom_point()',
    'built <- ggplot2::ggplot_build(UtilsR::fmt_ref(p, x = payload[["x"]], y = payload[["y"]]))[["data"]]',
    'stopifnot("bit64" %in% loadedNamespaces())',
    'stopifnot(identical(as.numeric(built[[2L]][["xintercept"]]), c(2, 5)),',
    '          identical(as.numeric(built[[3L]][["yintercept"]]), c(3, 6)))',
    'cat("COLD_REFERENCE_OK\n")'), script)
  output <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"),
    c("--vanilla", shQuote(script)), stdout = TRUE, stderr = TRUE))
  expect_null(attr(output, "status"), info = paste(output, collapse = "\n"))
  expect_true("COLD_REFERENCE_OK" %in% output)
})

test_that("empty references avoid visiting nested plot leaves", {
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 3:1), ggplot2::aes(x, y)) + ggplot2::geom_point()
  combined <- patchwork::wrap_plots(p, patchwork::wrap_plots(p, p), patchwork::plot_spacer())
  local_mocked_bindings(.map_plot_leaves = function(...) stop("visited a reference leaf"), .package = "UtilsR")
  expect_identical(fmt_ref(combined, x = numeric(), y = NULL), combined)
  expect_error(fmt_ref(list(combined, 1)), "All elements")
  expect_error(fmt_ref(combined, xintercept = 1), "instead of")
})

test_that("reference styles recycle once per axis across leaves", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  color <- c("red", "blue")
  plots <- rep(list(p), 4L)
  expected <- fmt_ref(plots, x = 1:3, y = 1:2, color = color)
  seen <- integer()
  fn <- fmt_ref
  env <- new.env(parent = environment(fn))
  env$rep_len <- function(x, length.out) {
    if (identical(x, color)) {
      seen <<- c(seen, length.out)
      if (length(seen) > 2L) stop("repeatedly recycled reference line colours")
    }
    base::rep_len(x, length.out)
  }
  environment(fn) <- env
  actual <- fn(plots, x = 1:3, y = 1:2, color = color)
  expect_equal(lapply(actual, function(q) ggplot2::ggplot_build(q)$data),
    lapply(expected, function(q) ggplot2::ggplot_build(q)$data))
  expect_identical(seen, 3L)
})

test_that("reference line leaves reuse inputs without sharing stateful layers", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  expected <- ggplot2::ggplot_build(fmt_ref(p, x = 1:4))$data
  calls <- 0L
  original <- ggplot2::aes
  local_mocked_bindings(aes = function(...) { calls <<- calls + 1L; original(...) },
    .package = "ggplot2")
  result <- fmt_ref(rep(list(p), 16), x = 1:4)
  expect_equal(calls, 1L)
  expect_false(identical(result[[1L]]$layers[[2L]], result[[2L]]$layers[[2L]]))
  expect_identical(ggplot2::ggplot_build(result[[1L]])$data, expected)
  class_calls <- 0L
  key <- "as.data.frame.UtilsRRefProbe"
  registry <- get(".__S3MethodsTable__.", envir = baseenv())
  previous <- get0(key, envir = registry, inherits = FALSE)
  withr::defer({
    if (is.null(previous)) rm(list = key, envir = registry)
    else assign(key, previous, envir = registry)
  }, envir = environment())
  registerS3method("as.data.frame", "UtilsRRefProbe", function(x, ...) {
    class_calls <<- class_calls + 1L
    as.data.frame(unclass(x) + class_calls, ...)
  }, envir = baseenv())
  classed <- fmt_ref(list(p, p), x = structure(c(1, 2), class = "UtilsRRefProbe"))
  expect_identical(class_calls, 2L)
  expect_identical(classed[[1L]]$layers[[2L]]$data[[".fmt_ref_intercept"]], c(2, 3))
  expect_identical(classed[[2L]]$layers[[2L]]$data[[".fmt_ref_intercept"]], c(3, 4))
})

test_that("reference lines preserve dynamically selected facet levels", {
  facet_name <- ".fmt_ref_colour"
  d <- data.frame(x = 1:6, y = 6:1)
  d[[facet_name]] <- rep(c("first", "second"), each = 3L)
  layouts <- list(ggplot2::facet_wrap(ggplot2::vars(get(facet_name))),
                  ggplot2::facet_wrap(ggplot2::vars(.data[[facet_name]])))
  for (layout in layouts) {
    plot <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() + layout
    out <- fmt_ref(plot, x = c(2, 4), color = c("red", "blue"))
    built <- ggplot2::ggplot_build(out)
    expect_identical(built$layout$layout, ggplot2::ggplot_build(plot)$layout$layout)
    expect_setequal(unlist(lapply(built$data[-1L], function(layer) layer$xintercept)), c(2, 4))
  }
})

test_that("ordinary Date reference lines share batch data across subplots", {
  d <- data.frame(date = as.Date("2020-01-01") + 0:6, score = 7:1)
  pos <- d$date[c(2L, 4L, 6L)]
  charts <- lapply(1:3, function(i) ggplot2::ggplot(d, ggplot2::aes(date, score)) +
                    ggplot2::geom_point())
  f <- fmt_ref
  calls <- 0L
  environment(f) <- list2env(list(data.frame = function(...) {
    data <- base::data.frame(...)
    if (".fmt_ref_intercept" %in% names(data) && inherits(data$.fmt_ref_intercept, "Date")) {
      calls <<- calls + 1L
      if (calls > 1L) stop("rebuilt ordinary Date reference line data for a sibling plot")
    }
    data
  }), parent = environment(f))
  out <- f(charts, x = pos, color = c("red", "blue"))
  want <- fmt_ref(charts, x = pos, color = c("red", "blue"))
  draw <- function(p) ggplot2::layer_data(p, 2L)
  expect_identical(lapply(out, draw), lapply(want, draw))
  expect_false(identical(out[[1L]]$layers[[2L]], out[[2L]]$layers[[2L]]))
})

test_that("native reference line arguments bypass facet expression discovery", {
  d <- data.frame(x = 1:6, y = 2:7, panel = rep(c("A", "B"), each = 3L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(ggplot2::vars(panel))
  fn <- fmt_ref
  environment(fn) <- list2env(list(deparse = function(expr, ...) {
    if (identical(expr, quote(panel))) stop("deparsed irrelevant facet expressions for native reference lines")
    base::deparse(expr, ...)
  }), parent = environment(fn))
  draw <- function(f) ggplot2::ggplot_build(f(p, x = c(2, 4), show.legend = FALSE))$data
  expect_identical(draw(fn), draw(fmt_ref))
})

test_that("matching horizontal and vertical reference sizes share recycled styles", {
  p <- ggplot2::ggplot(iris, ggplot2::aes(Sepal.Length, Sepal.Width)) + ggplot2::geom_point()
  reads <- 0L
  fn <- fmt_ref
  environment(fn) <- list2env(list(rep_len = function(x, length.out) {
    if (identical(x, c("red", "blue"))) {
      reads <<- reads + 1L
      if (reads > 1L) stop("recycled identical reference styles on both axes")
    }
    base::rep_len(x, length.out)
  }), parent = environment(fn))
  draw <- function(f) ggplot2::ggplot_build(f(p, x = 1:3, y = 2:4, color = c("red", "blue")))$data
  expect_identical(draw(fn), draw(fmt_ref))
  expect_identical(reads, 1L)
})

test_that("reference layers recognize empty additional controls immediately", {
  fn <- fmt_ref
  environment(fn) <- list2env(list("lengths" = function(x, ...) {
    if (identical(substitute(x), quote(dots)) && !length(x)) stop("unnecessary lengths in fmt_ref")
    base::lengths(x, ...)
  }), parent = environment(fn))
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  out <- ggplot2::ggplot_build(fn(p, x = c(2, 4)))$data
  expect_equal(out[[2L]]$xintercept, c(2, 4))
  out <- ggplot2::ggplot_build(fn(p, x = c(2, 4), na.rm = TRUE))$data
  expect_equal(out[[2L]]$xintercept, c(2, 4))
})

test_that("dynamic reference facets do not deparse expressions after detection", {
  fn <- fmt_ref
  environment(fn) <- list2env(list("deparse" = function(expr, ...) {
    if (is.call(expr) && identical(expr[[1L]], quote(get))) stop("unnecessary deparse in fmt_ref")
    base::deparse(expr, ...)
  }), parent = environment(fn))
  field <- "g"
  d <- data.frame(x = 1:6, y = 6:1, g = rep(c("a", "b"), 3L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(ggplot2::vars(get(field)))
  result <- fn(p, x = c(1, 2))
  expect_length(result$layers, 3L)
  expect_setequal(ggplot2::ggplot_build(result)$layout$layout[["get(field)"]], c("a", "b"))
})

test_that("reference layer styles reuse vectors with the target size", {
  fn <- fmt_ref
  environment(fn) <- list2env(list("rep_len" = function(x, length.out) {
    if (length(x) > 1L && length(x) == length.out && is.null(attributes(x))) stop("unnecessary rep_len in fmt_ref")
    base::rep_len(x, length.out)
  }), parent = environment(fn))
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg))
  result <- fn(p, x = c(2, 4, 6), color = c("red", "black", "green"), linewidth = c(.2, .3, .5))
  built <- ggplot2::ggplot_build(result)$data[[1L]]
  expect_identical(as.character(built$colour), c("red", "black", "green"))
  expect_equal(as.double(built$linewidth), c(.2, .3, .5))
})

test_that("Reference line colours validate each repeated token once", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  colors <- rep(c("red", "#4499BB80"), 1500L)
  expected <- fmt_ref(p, x = seq_along(colors), color = colors)
  rgb <- grDevices::col2rgb
  testthat::local_mocked_bindings(col2rgb = function(col, ...) {
    if (length(col) > 1024L) stop("decoded repeated line colours during validation")
    rgb(col, ...)
  }, .package = "grDevices")
  actual <- fmt_ref(p, x = seq_along(colors), color = colors)
  expect_identical(actual$layers[[2L]]$data, expected$layers[[2L]]$data)
  colors[23L] <- "invalid token"
  expect_error(fmt_ref(stop("plot forced"), x = seq_along(colors), color = colors), "valid R colours")
})

test_that("Native date-time references retain coordinates across sibling plots", {
  d <- data.frame(time = as.POSIXct("2026-01-01", tz = "UTC") + 1:7 * 3600, y = 7:1)
  p <- ggplot2::ggplot(d, ggplot2::aes(time, y)) + ggplot2::geom_point()
  charts <- list(p, p, p)
  f <- fmt_ref
  reads <- 0L
  environment(f) <- list2env(list(data.frame = function(...) {
    data <- base::data.frame(...)
    if (inherits(data[[".fmt_ref_intercept"]], "POSIXct")) {
      reads <<- reads + 1L
      if (reads > 1L) stop("rebuilt the same native date-time lines")
    }
    data
  }), parent = environment(f))
  ref <- d$time[c(3L, 5L)]
  actual <- f(charts, x = ref)
  expected <- fmt_ref(charts, x = ref)
  layer <- function(p) ggplot2::layer_data(p, 2L)
  expect_identical(lapply(actual, layer), lapply(expected, layer))
  expect_identical(reads, 1L)
})

test_that("Dynamic reference facets stop inspecting expression siblings", {
  input <- data.frame(x = 1:6, y = 2:7, group = rep(c("A", "B"), each = 3L))
  key <- "group"
  p <- ggplot2::ggplot(input, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(ggplot2::vars(paste(get(key), group)))
  f <- fmt_ref
  environment(f) <- list2env(list(vapply = function(X, FUN, FUN.VALUE, ...) {
    if (identical(substitute(FUN), quote(dynamic_facet))) stop("visited remaining dynamic facet expression siblings")
    base::vapply(X, FUN, FUN.VALUE, ...)
  }), parent = environment(f))
  q <- f(p, x = c(1, 3))
  expect_length(q$layers, 3L)
  expect_identical(unname(vapply(q$layers[-1L], function(x) x$data$xintercept, numeric(1))), c(1, 3))
})

test_that("Simple reference facets keep native behavior for reserved symbolic columns", {
  d <- data.frame(x = 1:8, y = 1:8, g = rep(c("A", "B"), each = 4L))
  d[[".fmt_ref_intercept"]] <- d$g
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  f <- fmt_ref
  environment(f) <- list2env(list(deparse = function(expr, ...) {
    if (is.symbol(expr)) stop("deparsed a simple reference facet name")
    base::deparse(expr, ...)
  }), parent = environment(f))
  for (facets in list(ggplot2::vars(g), ggplot2::vars(title = .fmt_ref_intercept))) {
    q <- p + ggplot2::facet_wrap(facets)
    expect_identical(ggplot2::ggplot_build(f(q, x = c(1, 4)))$data,
                     ggplot2::ggplot_build(fmt_ref(q, x = c(1, 4)))$data)
  }
})

test_that("Uniform reference lines only need one validated colour value", {
  n <- 1250L
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) + ggplot2::geom_point()
  f <- fmt_ref
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(color)) && length(x) == n)
      stop("deduplicated every uniform reference-line colour")
    base::unique(x, ...)
  }), parent = environment(f))
  draw <- function(fn, color) ggplot2::layer_data(fn(p, x = seq_len(n) / 40, color = color), 2L)
  expect_identical(draw(f, rep.int("#451953", n)), draw(fmt_ref, rep.int("#451953", n)))
  expect_error(draw(f, rep.int("invalid-colour", n)), "valid R colours")
})

test_that("Equal reference positions reuse the same frame for both axes", {
  p <- ggplot2::ggplot(data.frame(x = 0:5), ggplot2::aes(x, x)) + ggplot2::geom_point()
  values <- seq(1, 4, length.out = 12L)
  draw <- function() ggplot2::ggplot_build(
    fmt_ref(p, x = values, y = values, color = c("red", "blue")))$data
  expected <- draw()
  calls <- 0L
  constructor <- vctrs::new_data_frame
  local_mocked_bindings(new_data_frame = function(x, ...) {
    if (".fmt_ref_intercept" %in% names(x)) calls <<- calls + 1L
    constructor(x, ...)
  }, .package = "vctrs")
  expect_identical(draw(), expected)
  expect_identical(calls, 1L)
})

test_that("Dynamic facet existence checks ignore private reference columns", {
  ref_id <- ".fmt_ref_group"
  d <- data.frame(x = 1:4, y = 1:4)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(ggplot2::vars(flag = if (base::exists(ref_id)) "present" else "absent"))
  native <- ggplot2::ggplot_build(p + ggplot2::geom_vline(xintercept = 2))
  formatted <- ggplot2::ggplot_build(fmt_ref(p, x = 2))
  expect_identical(formatted$layout$layout$flag, native$layout$layout$flag)
  expect_identical(formatted$data[[1L]]$PANEL, native$data[[1L]]$PANEL)
})

test_that("Reference-line plots with identical facets share expression inspection", {
  d <- data.frame(x = 1:6, y = 6:1, g = rep(c("a", "b"), 3L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(ggplot2::vars(identity(g)))
  f <- fmt_ref
  calls <- 0L
  environment(f) <- list2env(list(deparse = function(expr, ...) {
    if (identical(expr, quote(identity(g)))) calls <<- calls + 1L
    base::deparse(expr, ...)
  }), parent = environment(f))
  out <- f(list(p, p, p), x = c(2, 3))
  expect_identical(calls, 1L)
  expect_identical(lapply(out, function(plot) ggplot2::layer_data(plot, 2L)),
                   rep(list(ggplot2::layer_data(fmt_ref(p, x = c(2, 3)), 2L)), 3L))
})

test_that("Reference lines preserve repeated numeric palette indices after validation", {
  d <- data.frame(x = 1:9, y = 9:1)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  colours <- rep(c(1L, 2L, NA_integer_), 520L)
  run <- function() fmt_ref(p, x = seq_along(colours), color = colours)$layers[[2L]]$data
  wanted <- run()
  f <- grDevices::col2rgb
  local_mocked_bindings(col2rgb = function(col, ...) {
    if (is.integer(col) && length(col) == 1560L) stop("validated all repeated numeric reference colours")
    f(col, ...)
  }, .package = "grDevices")
  expect_identical(run(), wanted)
})

test_that("Native reference layers assemble their style fields together", {
  d <- data.frame(v = 1:4)
  p <- ggplot2::ggplot(d, ggplot2::aes(v, v)) + ggplot2::geom_point()
  f <- fmt_ref
  environment(f) <- list2env(list(data.frame = function(...) {
    if (".fmt_ref_intercept" %in% names(as.list(substitute(list(...)))[-1L])) stop("performed redundant work")
    base::data.frame(...)
  }), parent = environment(f))
  run <- function(fn) fn(p, x = seq_len(20L), color = rep(c("red", "blue"), 10L))$layers[[2L]]$data
  expect_identical(run(f), run(fmt_ref))
})

test_that("A long hexadecimal reference palette needs no colour matrix", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x))
  colors <- sprintf("#%06x", seq_len(1150L))
  run <- function() fmt_ref(p, x = seq_along(colors), color = colors)$layers[[1L]]$data
  expected <- run()
  original <- grDevices::col2rgb
  scans <- 0L
  local_mocked_bindings(col2rgb = function(col, ...) {
    if (length(col) == length(colors)) scans <<- scans + 1L
    original(col, ...)
  }, .package = "grDevices")
  expect_identical(run(), expected)
  expect_identical(scans, 0L)
})

test_that("Uniform reference line colours skip repeated palette sampling", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) + ggplot2::geom_point()
  paint <- rep.int("#A8003F78", 1500L)
  f <- fmt_ref
  environment(f) <- list2env(list(.pal_use_unique = function(x) {
    if (identical(x, paint)) stop("performed redundant work")
    .pal_use_unique(x)
  }), parent = environment(f))
  run <- function(fn) fn(p, x = seq_len(1500L), color = paint)$layers[[2L]]$data
  expect_identical(run(f), run(fmt_ref))
})
