con_data <- function() {
  data.frame(
    x = c(1:6, 10:15), z = c(101:106, 110:115),
    g = factor(rep(c("A", "B"), each = 6)),
    batch = factor(rep(c("S1", "S2"), 6))
  )
}

con_plot <- function(data, stat.by = "x", group.by = "g", ...) {
  suppressMessages(plt_con(data, stat.by, group.by, combine = FALSE, ...))[[1L]]
}

con_time_categories <- function() {
  times <- as.POSIXct("2026-11-01 05:30:00", tz = "UTC") + c(3600, 0)
  attr(times, "tzone") <- "America/New_York"
  list(
    Date = as.Date("2026-01-01") + c(0.5, 0),
    POSIXct = times,
    POSIXlt = as.POSIXlt(times),
    difftime = as.difftime(c(1 + 1e-15, 1), units = "secs")
  )
}

test_that("con inputs exclude SPSS user missing values from each numeric feature", {
  skip_if_not_installed("haven")
  d <- data.frame(x = haven::labelled_spss(c(1, 99, 2), na_values = 99), g = "A")
  p <- con_plot(d, type = "bar")
  expect_equal(p$data$value, c(1, 2))
  expect_equal(ggplot2::ggplot_build(p)$data[[2L]]$y, 1.5)
  d$z <- haven::labelled_spss(c(3, 98, 4), na_range = c(97, 99))
  q <- con_plot(d, c("x", "z"), type = "bar", stack = TRUE)
  expect_equal(q$data$value, c(1, 2, 3, 4))
  expect_equal(ggplot2::ggplot_build(q)$data[[2L]]$y, c(1.5, 3.5))
})

test_that("con inputs recognize SPSS missing grouping and splitting codes", {
  skip_if_not_installed("haven")
  d <- data.frame(x = 1:4, g = haven::labelled_spss(c(1, 99, 1, 2), na_values = 99))
  p <- con_plot(d, type = "bar")
  expect_false("99" %in% levels(p$data$group.by))
  expect_equal(sum(is.na(p$data$group.by)), 1L)
  d$batch <- haven::labelled_spss(c(1, 99, 1, 2), na_values = 99)
  out <- suppressMessages(plt_con(d, "x", "g", split.by = "batch", type = "bar"))
  expect_length(out, 2L)
})

test_that("con time categories retain observed groups and their first appearance order", {
  for (kind in c("POSIXct", "POSIXlt")) {
    d <- con_data()
    times <- as.POSIXct("2026-01-01", tz = "UTC") + rep(c(1, 0), each = 6)
    d$g <- if (kind == "POSIXlt") as.POSIXlt(times) else times
    for (stack in c(FALSE, TRUE)) {
      p <- con_plot(d, c("x", "z"), type = "box", stack = stack)
      expect_identical(levels(p$data$group.by), unique(as.character(times)))
      expect_equal(sum(is.na(p$data$group.by)), 0L)
      expect_equal(nrow(ggplot2::ggplot_build(p)$data[[2L]]), if (stack) 4L else 2L)
    }
  }
})

test_that("con time splitting and background categories retain valid observations", {
  d <- con_data()
  d$batch <- as.POSIXct("2026-01-01", tz = "UTC") + rep(c(1, 0), each = 6)
  out <- suppressMessages(plt_con(d, "x", "g", type = "box", split.by = "batch", combine = FALSE))
  expect_named(out, unique(as.character(d$batch)))
  expect_equal(unname(vapply(out, function(p) nrow(p$data), integer(1))), rep(6L, 2L))
  d$g <- factor(rep(c("A", "B", "C"), each = 4))
  d$region <- as.POSIXct("2026-01-01", tz = "UTC") + rep(c(0, 0, 1), each = 4)
  expect_no_warning(p <- con_plot(d, type = "box", bg.by = "region"))
  expect_true(inherits(p$layers[[1L]]$geom, "GeomRect"))
  bands <- ggplot2::ggplot_build(p)$data[[1L]]
  expect_equal(nrow(bands), 3L)
  expect_length(unique(bands$fill), 2L)
  d$g <- as.POSIXct("2026-01-01", tz = "UTC") + c(rep(0, 5), NA, rep(1, 6))
  p <- con_plot(d, type = "bar")
  expect_equal(sum(is.na(p$data$group.by)), 1L)
  expect_equal(nrow(ggplot2::ggplot_build(p)$data[[2L]]), 3L)
})

test_that("con time categories preserve identities when displayed labels collide", {
  for (values in con_time_categories()) {
    expect_length(unique(as.character(values)), 1L)
    d <- con_data()
    d$g <- rep(values, each = 6)
    for (stack in c(FALSE, TRUE)) {
      p <- con_plot(d, c("x", "z"), type = "box", stack = stack)
      expect_identical(sub(" \\[[^]]*\\]$", "", levels(p$data$group.by)), as.character(values))
      expect_identical(as.integer(p$data$group.by), rep(rep(1:2, each = 6), if (stack) 2L else 1L))
      expect_equal(nrow(ggplot2::ggplot_build(p)$data[[2L]]), if (stack) 4L else 2L)
    }
  }
})

test_that("con time splits and backgrounds preserve distinct category membership", {
  for (values in con_time_categories()) {
    d <- con_data()
    d$g <- rep(values, each = 6)
    labels <- levels(con_plot(d, type = "box")$data$group.by)
    d$g <- con_data()$g
    d$batch <- rep(values, each = 6)
    out <- suppressMessages(plt_con(d, "x", "g", type = "box", split.by = "batch", combine = FALSE))
    expect_named(out, labels)
    expect_equal(unname(lapply(out, function(p) p$data$value)), list(1:6, 10:15))
    expect_equal(unname(vapply(out, function(p) nrow(ggplot2::ggplot_build(p)$data[[2L]]), integer(1))), c(1L, 1L))
    d$g <- factor(rep(c("A", "B", "C"), each = 4))
    d$region <- rep(values, c(8, 4))
    p <- con_plot(d, type = "box", bg.by = "region", bg_palette = stats::setNames(c("red", "blue"), labels))
    expect_identical(as.character(ggplot2::ggplot_build(p)$data[[1L]]$fill), c("red", "red", "blue"))
  }
})

test_that("con time categories retain missing observations and dot counts", {
  indices <- c(rep(1L, 5), NA_integer_, rep(2L, 6))
  for (values in con_time_categories()) {
    d <- con_data()
    d$g <- values[indices]
    p <- con_plot(d, c("x", "z"), type = "dot", stack = TRUE)
    expect_identical(is.na(p$data$group.by), rep(is.na(indices), 2L))
    expect_identical(sub(" \\[[^]]*\\]$", "", levels(p$data$group.by)), as.character(values))
    points <- ggplot2::ggplot_build(p)$data[[1L]]
    expect_equal(sum(p$layers[[1L]]$data$n), 24L)
    expect_equal(sort(unique(as.numeric(points$x))), c(1, 2, 3))
  }
})

test_that("con time spans preserve S4 labels and distinct stored categories", {
  skip_if_not_installed("lubridate")
  origin <- as.POSIXct("2026-01-01", tz = "UTC")
  cases <- list(
    lubridate::dseconds(c(1 + 1e-15, 1)),
    lubridate::seconds(c(1 + 1e-15, 1)),
    c(lubridate::period(month = 1), lubridate::days(30)),
    lubridate::interval(origin, origin + c(1 + 1e-5, 1)),
    lubridate::interval(origin + c(1, 0), origin + c(11, 10))
  )
  for (values in cases) {
    d <- con_data()
    d$g <- rep(values, each = 6)
    p <- con_plot(d, type = "box")
    labels <- levels(p$data$group.by)
    expect_identical(sub(" \\[[^]]*\\]$", "", labels), as.character(values))
    expect_identical(as.integer(p$data$group.by), rep(1:2, each = 6))
    expect_equal(nrow(ggplot2::ggplot_build(p)$data[[2L]]), 2L)
    d$batch <- d$g
    out <- suppressMessages(plt_con(d, "x", "g", type = "box", split.by = "batch", combine = FALSE))
    expect_named(out, labels)
    expect_equal(unname(vapply(out, function(p) nrow(p$data), integer(1))), c(6L, 6L))
  }
})

test_that("con time grouping keeps signed-zero instants together", {
  inputs <- list(
    Date = structure(c(-0, 0), class = "Date"),
    POSIXct = structure(c(-0, 0), class = c("POSIXct", "POSIXt"), tzone = "UTC"),
    difftime = structure(c(-0, 0), class = "difftime", units = "secs")
  )
  if (requireNamespace("lubridate", quietly = TRUE)) {
    inputs$Duration <- lubridate::dseconds(c(-0, 0))
  }
  for (values in inputs) {
    data <- data.frame(value = 1:4)
    data$g <- values[c(1, 1, 2, 2)]
    invisible(capture.output(p <- con_plot(data, stat.by = "value", type = "box")))
    expect_length(levels(p$data$group.by), 1L)
    expect_identical(as.integer(p$data$group.by), rep(1L, 4))
  }
})

test_that("con numeric categories preserve distinctions beyond ordinary label precision", {
  d <- con_data()
  values <- c(1, 1 + 1e-15)
  labels <- sprintf("%.17g", values)
  d$g <- rep(values, each = 6)
  for (stack in c(FALSE, TRUE)) {
    p <- con_plot(d, c("x", "z"), type = "box", stack = stack,
                  comparisons = list(c(1L, 2L)), palette = stats::setNames(c("red", "blue"), labels))
    expect_identical(levels(p$data$group.by), labels)
    expect_equal(as.integer(table(p$data$group.by)), rep(if (stack) 12L else 6L, 2L))
    b <- ggplot2::ggplot_build(p)$data
    expect_equal(nrow(b[[1L]]), if (stack) 4L else 2L)
    expect_equal(unique(tail(b, 1L)[[1L]]$annotation), "**")
  }
})

test_that("con numeric splitting and background categories avoid formatted label collisions", {
  d <- con_data()
  values <- c(1, 1 + 1e-15)
  labels <- sprintf("%.17g", values)
  d$batch <- rep(values, each = 6)
  out <- suppressMessages(plt_con(d, "x", "g", type = "box", split.by = "batch", combine = FALSE))
  expect_named(out, labels)
  expect_equal(unname(vapply(out, function(p) nrow(p$data), integer(1))), rep(6L, 2L))
  d$g <- factor(rep(c("A", "B", "C"), each = 4))
  d$region <- rep(values, c(8, 4))
  p <- con_plot(d, type = "box", bg.by = "region", bg_palette = stats::setNames(c("red", "blue"), labels))
  expect_equal(as.character(ggplot2::ggplot_build(p)$data[[1L]]$fill), c("red", "red", "blue"))
})

test_that("con ordinary numeric and pre-existing factor labels retain their contracts", {
  d <- con_data()
  for (groups in list(rep(c(2, 1), each = 6), rep(c(1.25, 2.5), each = 6),
                     factor(rep(c("B", "A"), each = 6), levels = c("B", "unused", "A")))) {
    d$g <- groups
    p <- con_plot(d, type = "box")
    expect_identical(p$data$group.by, if (is.factor(groups)) groups else factor(groups, levels = unique(groups)))
  }
})

test_that("con inputs reject unsupported numeric storage and matrix columns", {
  skip_if_not_installed("bit64")
  d <- data.frame(x = bit64::as.integer64(c("9007199254740993", NA, "9007199254740994")), g = "A")
  expect_error(con_plot(d, type = "bar"), "integer64")
  d$x <- matrix(1:6, nrow = 3L)
  expect_error(con_plot(d, type = "box"), "one-dimensional")
  if (requireNamespace("lubridate", quietly = TRUE)) {
    d$x <- lubridate::seconds(1:3)
    expect_error(con_plot(d), "time-span")
  }
})

test_that("con inputs reject ambiguous columns and overlapping roles", {
  d <- data.frame(x = 1:3, z = 11:13, g = "A")
  names(d)[1:2] <- c("x", "x")
  expect_error(con_plot(d), "unique")
  d <- data.frame(x = rep(1:2, each = 3))
  expect_error(con_plot(d, group.by = "x"), "different|overlap")
  expect_error(con_plot(con_data(), group.by = c("g", "batch")), "group.by")
  expect_error(con_plot(con_data(), stat.by = NA_character_), "stat.by")
})

test_that("con inputs preserve a numeric variable named like the dummy group", {
  d <- data.frame(.all_groups = c(1, 2, 3))
  original <- d
  p <- con_plot(d, ".all_groups", group.by = NULL, type = "bar")
  expect_equal(p$data$value, 1:3)
  expect_equal(ggplot2::ggplot_build(p)$data[[2L]]$y, 2)
  expect_identical(d, original)
})

test_that("con bins draw constant dot data without losing counts", {
  d <- data.frame(x = rep(2, 6), z = rep(2, 6), g = "A")
  for (stack in c(FALSE, TRUE)) {
    p <- con_plot(d, if (stack) c("x", "z") else "x", type = "dot", stack = stack)
    b <- ggplot2::ggplot_build(p)$data[[1L]]
    expect_equal(b$y, if (stack) c(2, 2) else 2)
    expect_equal(sum(p$layers[[1L]]$data$n), if (stack) 12L else 6L)
  }
})

test_that("con bins use numeric boundaries at large and tiny scales", {
  for (offset in c(0, 1e15)) {
    d <- data.frame(x = offset + 1:10, z = offset + 21:30, g = "A")
    for (stack in c(FALSE, TRUE)) {
      p <- con_plot(d, if (stack) c("x", "z") else "x", type = "dot", stack = stack)
      bins <- p$layers[[1L]]$data
      expect_true(all(bins$bins >= min(p$data$value)))
      expect_true(all(bins$bins <= max(p$data$value)))
      expect_equal(sum(bins$n), nrow(d) * if (stack) 2L else 1L)
    }
  }
  d <- data.frame(x = (1:10) * 1e-10, g = "A")
  p <- con_plot(d, type = "dot")
  expected_breaks <- seq(min(d$x), max(d$x), length.out = 15)
  ids <- cut(d$x, expected_breaks, include.lowest = TRUE, labels = FALSE)
  mids <- expected_breaks[-15L] + diff(expected_breaks) / 2
  expect_equal(sort(p$layers[[1L]]$data$bins), sort(unique(mids[ids])))
})

test_that("con dot bins are independent of unrelated feature scales in stacked plots", {
  d <- data.frame(x = 1:8, z = 1e6 + 1:8, g = rep(c("A", "B"), 4))
  separate <- suppressMessages(plt_con(d, c("x", "z"), "g", type = "dot", combine = FALSE))
  for (flip in c(FALSE, TRUE)) {
    p <- con_plot(d, c("x", "z"), type = "dot", stack = TRUE, flip = flip)
    at <- p$layers[[1L]]$data
    for (feature in c("x", "z")) {
      expected <- separate[[feature]]$layers[[1L]]$data
      actual <- at[at$feature == feature, c("group.by", "bins", "n")]
      expect_equal(actual$bins, expected$bins)
      expect_equal(actual$n, expected$n)
      expect_equal(as.character(actual$group.by), as.character(expected$group.by))
    }
  }
})

test_that("con split dot plots share feature-wide bins and keep automatic centres visible", {
  d <- data.frame(x = c(1, 2, 3, 1, 100, 200), g = "A", batch = rep(c("S1", "S2"), each = 3))
  original <- d
  out <- suppressMessages(plt_con(d, "x", "g", type = "dot", split.by = "batch", combine = FALSE))
  global <- con_plot(d, type = "dot")$layers[[1L]]$data
  first <- out[[1L]]$layers[[1L]]$data
  second <- out[[2L]]$layers[[1L]]$data
  expect_equal(first$bins[1L], second$bins[1L])
  expected <- stats::aggregate(n ~ bins, global, sum)
  actual <- stats::aggregate(n ~ bins, rbind(first, second), sum)
  expect_equal(actual, expected)
  for (p in out) {
    b <- ggplot2::ggplot_build(p)
    expect_equal(sum(p$layers[[1L]]$data$n), nrow(p$data))
    expect_true(all(b$data[[1L]]$y > b$layout$panel_params[[1L]]$y.range[1L]))
    expect_true(all(b$data[[1L]]$y < b$layout$panel_params[[1L]]$y.range[2L]))
  }
  expect_identical(d, original)
})

test_that("con common split bins remain independent across features and layouts", {
  to_list <- getFromNamespace(".to_plot_list", "UtilsR")
  d <- data.frame(x = c(1, 2, 3, 1, 100, 200), z = 5, g = "A", batch = rep(c("S1", "S2"), each = 3))
  global <- con_plot(d, c("x", "z"), type = "dot", stack = TRUE, fill.by = "feature")$layers[[1L]]$data
  expected <- stats::aggregate(n ~ fill.by + bins, global, sum)
  for (stack in c(FALSE, TRUE)) {
    out <- suppressMessages(plt_con(d, c("x", "z"), "g", type = "dot", split.by = "batch",
      stack = stack, same.y.lims = TRUE, fill.by = "feature", combine = FALSE))
    frames <- lapply(out, function(p) lapply(to_list(p, recurse = TRUE)$plots, function(leaf) leaf$layers[[1L]]$data))
    actual <- stats::aggregate(n ~ fill.by + bins, do.call(rbind, unlist(frames, recursive = FALSE)), sum)
    expect_equal(actual, expected)
    expect_equal(unique(actual$bins[as.character(actual$fill.by) == "z"]), 5)
    for (p in out) {
      leaves <- to_list(p, recurse = TRUE)$plots
      ranges <- lapply(leaves, function(leaf) {
        b <- ggplot2::ggplot_build(suppressMessages(leaf + ggplot2::scale_y_log10()))
        expect_true(all(b$data[[1L]]$y <= b$layout$panel_params[[1L]]$y.range[2L]))
        b$layout$panel_params[[1L]]$y.range
      })
      if (!stack) expect_equal(ranges[[1L]], ranges[[2L]])
    }
  }
})

test_that("con common dot bins preserve raw overlays and explicit quantile zooms", {
  d <- data.frame(x = c(1, 2, 3, 1, 100, 200), g = "A", batch = rep(c("S1", "S2"), each = 3))
  out <- suppressMessages(plt_con(d, "x", "g", type = "dot", split.by = "batch", add_point = TRUE,
                                y.min = "q0", y.max = "q100", combine = FALSE))
  p <- out[[1L]]
  expect_equal(p$coordinates$limits$y, c(1, 3), ignore_attr = TRUE)
  expect_equal(ggplot2::ggplot_build(p)$data[[2L]]$y, c(1, 2, 3))
  expect_equal(sum(p$layers[[1L]]$data$n), 3L)
  expect_identical(p$data$value, d$x[1:3])
})

test_that("con dot counts include observed missing grouping strata", {
  d <- data.frame(x = 1:4, z = 11:14, g = c("A", NA, "B", NA))
  for (stack in c(FALSE, TRUE)) for (fill in c("group", "feature")) {
    p <- con_plot(d, c("x", "z"), type = "dot", stack = stack, fill.by = fill)
    counts <- p$layers[[1L]]$data
    expect_equal(sum(counts$n), if (stack) 8L else 4L)
    expect_equal(sum(counts$n[is.na(counts$group.by)]), if (stack) 4L else 2L)
    expect_length(unique(ggplot2::ggplot_build(p)$data[[1L]]$x), 3L)
  }
  d$g <- NA_character_
  p <- con_plot(d, type = "dot")
  expect_equal(sum(p$layers[[1L]]$data$n), 4L)
})

test_that("con dot feature plots use the same pooled quantity scale as stacked panels", {
  d <- data.frame(x = rep(1, 20), z = c(2, 2, rep(NA_real_, 18)), g = "A")
  out <- suppressMessages(plt_con(d, c("x", "z"), "g", type = "dot", combine = FALSE))
  sizes <- vapply(out, function(p) ggplot2::ggplot_build(p)$data[[1L]]$size, numeric(1))
  p <- con_plot(d, c("x", "z"), type = "dot", stack = TRUE)
  expect_equal(unname(sizes), ggplot2::ggplot_build(p)$data[[1L]]$size)
  expect_gt(sizes[1L], sizes[2L])
  expect_equal(out[[1L]]$scales$get_scales("size")$limits, c(2L, 20L))
  expect_equal(out[[2L]]$scales$get_scales("size")$limits, c(2L, 20L))
})

test_that("con split dot quantity scales agree across nested feature plots", {
  to_list <- getFromNamespace(".to_plot_list", "UtilsR")
  d <- data.frame(x = rep(1, 22), z = rep(2, 22), g = "A", batch = rep(c("S1", "S2"), c(2, 20)))
  d$z[2] <- NA_real_
  out <- suppressMessages(plt_con(d, c("x", "z"), "g", type = "dot", split.by = "batch", combine = FALSE))
  leaves <- unlist(lapply(out, function(p) to_list(p, recurse = TRUE)$plots), recursive = FALSE)
  for (p in leaves) {
    expect_equal(p$scales$get_scales("size")$limits, c(1L, 20L))
    count <- p$layers[[1L]]$data$n
    expect_equal(ggplot2::ggplot_build(p)$data[[1L]]$size, 6 * sqrt(count / 20))
  }
  expect_true(all(vapply(out, function(p) length(attr(p, "plot_size")) == 2L, logical(1))))
  p <- suppressMessages(plt_con(d, c("x", "z"), "g", type = "dot", split.by = "batch"))
  leaves <- to_list(p, recurse = TRUE)$plots
  expect_length(leaves, 4L)
  expect_true(all(vapply(leaves, function(p) identical(p$scales$get_scales("size")$limits, c(1L, 20L)), logical(1))))
})

test_that("con standalone dot scales retain native limits and count data", {
  d <- data.frame(x = c(1, 1, 1, 2), g = "A")
  p <- con_plot(d, type = "dot")
  expect_null(p$scales$get_scales("size")$limits)
  expect_equal(sum(p$layers[[1L]]$data$n), nrow(d))
  expect_equal(max(ggplot2::ggplot_build(p)$data[[1L]]$size), 6)
})

test_that("con dot counts retain keyed order and ordered factor levels", {
  d <- data.frame(x = c(2, 1, 1, 2, 2, 2, 1),
    g = ordered(c("B", "A", NA, "B", "A", NA, "A"), levels = c("A", "B", "unused")))
  for (fill in c("group", "feature")) {
    p <- con_plot(d, type = "dot", fill.by = fill)
    counts <- p$layers[[1L]]$data
    expect_identical(names(counts), c("group.by", "fill.by", "bins", "n"))
    expect_identical(as.character(counts$group.by), c("B", "A", NA, "A", NA))
    expect_identical(counts$n, c(2L, 1L, 1L, 2L, 1L))
    expect_identical(levels(counts$group.by), levels(d$g))
    expect_s3_class(counts$group.by, "ordered")
    expect_equal(sum(counts$n), nrow(d))
  }
})

test_that("con stacked comparisons test each feature separately", {
  d <- con_data()
  d$z <- c(1:6, (1:6) + 1.5)
  p <- con_plot(d, c("x", "z"), type = "box", stack = TRUE,
               comparisons = list(c("A", "B")), multiplegroup_comparisons = TRUE)
  kinds <- vapply(p$layers, function(l) class(l$geom)[1L], character(1))
  expect_true("GeomSignif" %in% kinds)
  expect_true("GeomText" %in% kinds)
  b <- ggplot2::ggplot_build(p)$data
  bracket <- b[[which(kinds == "GeomSignif")]]
  global <- b[[which(kinds == "GeomText")]]
  expect_equal(as.character(tapply(bracket$annotation, bracket$PANEL, unique)), c("**", "ns"))
  expect_equal(as.character(global$label), c("**", "ns"))
})

test_that("con stacked statistical groups are independent of the fill variable", {
  d <- con_data()
  d$z <- c(1:6, (1:6) + 1.5)
  for (type in c("box", "bar")) for (flip in c(FALSE, TRUE)) {
    results <- lapply(c("group", "feature"), function(fill) {
      p <- con_plot(d, c("x", "z"), type = type, stack = TRUE, flip = flip,
        fill.by = fill, comparisons = list(c("A", "B")), multiplegroup_comparisons = TRUE)
      kinds <- vapply(p$layers, function(l) class(l$geom)[1L], "")
      b <- ggplot2::ggplot_build(p)$data
      list(bracket = do.call(rbind, b[kinds == "GeomSignif"]),
           global = do.call(rbind, b[kinds == "GeomText"]))
    })
    expect_equal(results[[2L]]$bracket[, c("PANEL", "annotation", "x", "xend", "y", "yend")],
                 results[[1L]]$bracket[, c("PANEL", "annotation", "x", "xend", "y", "yend")])
    expect_equal(results[[2L]]$global[, c("PANEL", "p", "label", "x", "y")],
                 results[[1L]]$global[, c("PANEL", "p", "label", "x", "y")])
  }
})

test_that("con statistical groups follow displayed positions with unused and missing levels", {
  d <- con_data()
  d$g <- factor(d$g, levels = c("unused", "A", "gap", "B"))
  d <- rbind(d, transform(d[1:3, ], g = NA, x = x + 2, z = z + 2))
  p <- con_plot(d, c("x", "z"), type = "box", stack = TRUE, fill.by = "feature",
               comparisons = list(c("B", "A")), multiplegroup_comparisons = TRUE)
  b <- ggplot2::ggplot_build(p)$data
  kinds <- vapply(p$layers, function(l) class(l$geom)[1L], "")
  bracket <- b[[which(kinds == "GeomSignif")]]
  global <- b[[which(kinds == "GeomText")]]
  expect_equal(as.integer(table(bracket$PANEL)), c(3L, 3L))
  expect_equal(sort(unique(c(bracket$x, bracket$xend))), c(2, 4))
  expect_equal(as.integer(global$PANEL), 1:2)
  expect_true(all(is.finite(global$p)))
})

test_that("con unavailable comparisons preserve valid tests in each feature", {
  d <- data.frame(x = 1:18, z = 51:68, g = factor(rep(c("A", "B", "C"), each = 6)))
  d$z[d$g == "C"] <- NA_real_
  pairs <- list(c("A", "B"), c("A", "C"))
  for (stack in c(FALSE, TRUE)) {
    expect_warning(out <- suppressMessages(plt_con(d, c("x", "z"), "g", type = "box",
                       comparisons = pairs, stack = stack, combine = FALSE)), "Skipping.*z")
    p <- out[[if (stack) 1L else 2L]]
    expect_no_warning(b <- ggplot2::ggplot_build(p))
    kinds <- vapply(p$layers, function(l) class(l$geom)[[1L]], "")
    brackets <- do.call(rbind, b$data[which(kinds == "GeomSignif")])
    if (stack) {
      expect_equal(as.integer(table(brackets$PANEL)), c(6L, 3L))
    } else {
      expect_equal(nrow(brackets), 3L)
    }
  }
})

test_that("con reference groups generate pairwise tests unless explicit pairs are supplied", {
  d <- data.frame(x = 1:18, z = 21:38, g = factor(rep(c("A", "B", "C"), each = 6)))
  for (stack in c(FALSE, TRUE)) {
    p <- con_plot(d, c("x", "z"), type = "box", stack = stack, ref_group = "B")
    q <- con_plot(d, c("x", "z"), type = "box", stack = stack,
                 comparisons = list(c("B", "A"), c("B", "C")))
    expect_equal(ggplot2::ggplot_build(p)$data, ggplot2::ggplot_build(q)$data)
  }
  p <- con_plot(d, type = "box", ref_group = "B", comparisons = list(c("A", "C")))
  q <- con_plot(d, type = "box", comparisons = list(c("A", "C")))
  expect_equal(ggplot2::ggplot_build(p)$data, ggplot2::ggplot_build(q)$data)
  expect_error(con_plot(d, type = "box", ref_group = "absent"), "ref_group")
})

test_that("con failed pairwise tests preserve successful comparisons per feature", {
  d <- data.frame(x = 1:18, z = 51:68, g = factor(rep(c("A", "B", "C"), each = 6)))
  d$x[14:18] <- NA_real_
  pairs <- list(c("A", "B"), c("A", "C"))
  for (stack in c(FALSE, TRUE)) for (label in c("p.signif", "p.format")) {
    expect_warning(out <- suppressMessages(plt_con(d, c("x", "z"), "g", type = "box",
      comparisons = pairs, pairwise_method = "t.test", sig_label = label,
      stack = stack, combine = FALSE)), "Skipping.*comparison.*x")
    p <- out[[1L]]
    expect_no_warning(b <- ggplot2::ggplot_build(p))
    kinds <- vapply(p$layers, function(l) class(l$geom)[[1L]], "")
    brackets <- do.call(rbind, b$data[which(kinds == "GeomSignif")])
    expect_equal(as.integer(table(brackets$PANEL)), if (stack) c(3L, 6L) else 3L)
    q <- con_plot(d, type = "box", comparisons = pairs[1L], pairwise_method = "t.test", sig_label = label)
    expected <- tail(ggplot2::ggplot_build(q)$data, 1L)[[1L]]$annotation
    expect_identical(brackets$annotation[brackets$PANEL == 1L], expected)
  }
})

test_that("con nonfinite pairwise p values are skipped without losing valid tests", {
  d <- data.frame(x = c(rep(1, 6), 2:7, rep(1, 6)), z = 11:28,
                   g = factor(rep(c("A", "B", "C"), each = 6)))
  pairs <- list(c("A", "B"), c("A", "C"))
  for (stack in c(FALSE, TRUE)) for (label in c("p.signif", "p.format")) {
    expect_warning(out <- suppressMessages(plt_con(d, c("x", "z"), "g", type = "box",
      comparisons = pairs, sig_label = label, stack = stack, combine = FALSE)), "Skipping.*finite.*p-value")
    p <- out[[1L]]
    b <- suppressWarnings(ggplot2::ggplot_build(p))
    kinds <- vapply(p$layers, function(l) class(l$geom)[[1L]], "")
    brackets <- do.call(rbind, b$data[which(kinds == "GeomSignif")])
    expect_equal(nrow(brackets), if (stack) 9L else 3L)
    q <- con_plot(d, type = "box", comparisons = pairs[1L], sig_label = label)
    expected <- suppressWarnings(tail(ggplot2::ggplot_build(q)$data, 1L)[[1L]]$annotation)
    expect_identical(brackets$annotation[brackets$PANEL == 1L], expected)
  }
})

test_that("con pairwise Kruskal and ANOVA use two samples in initial and repeated tests", {
  d <- con_data()
  for (method in c("kruskal.test", "anova")) {
    expected <- if (method == "kruskal.test") stats::kruskal.test(x ~ g, d)$p.value else
      summary(stats::aov(x ~ g, d))[[1L]][["Pr(>F)"]][1L]
    p <- suppressWarnings(con_plot(d, type = "box", comparisons = list(c("A", "B")),
      pairwise_method = method, sig_label = "p.format"))
    labels <- tail(ggplot2::ggplot_build(p)$data, 1L)[[1L]]$annotation
    expect_equal(as.numeric(unique(labels)), signif(expected, 2L), tolerance = 1e-10)
    callback <- tail(p$layers, 1L)[[1L]]$stat_params[["test"]]
    expect_type(callback, "closure")
    if (!is.function(callback)) next
    expect_equal(callback(d$x[d$g == "A"], d$x[d$g == "B"], paired = FALSE)$p.value, expected)
    d_log <- d
    d_log$x <- log10(d_log$x)
    expected_log <- if (method == "kruskal.test") stats::kruskal.test(x ~ g, d_log)$p.value else
      summary(stats::aov(x ~ g, d_log))[[1L]][["Pr(>F)"]][1L]
    expect_equal(callback(d_log$x[d_log$g == "A"], d_log$x[d_log$g == "B"], paired = FALSE)$p.value,
                 expected_log)
  }
})

test_that("con pairwise ANOVA skips constant samples instead of showing a spurious p value", {
  d <- con_data()
  d$x <- 1
  expect_warning(p <- con_plot(d, type = "box", comparisons = list(c("A", "B")),
    pairwise_method = "anova"), "constant")
  expect_length(p$layers[vapply(p$layers, function(l) inherits(l$geom, "GeomSignif"), logical(1))], 0L)
})

test_that("con pairwise results are reused while changed plot data are retested", {
  original <- getFromNamespace("t.test.default", "stats")
  calls <- 0L
  local_mocked_bindings(t.test.default = function(...) {
    calls <<- calls + 1L
    original(...)
  }, .package = "stats")
  d <- con_data()
  for (stack in c(FALSE, TRUE)) {
    calls <- 0L
    p <- con_plot(d, if (stack) c("x", "z") else "x", type = "box", stack = stack,
                 comparisons = list(c("A", "B")), pairwise_method = "t.test")
    expected <- if (stack) 2L else 1L
    expect_equal(calls, expected)
    invisible(ggplot2::ggplotGrob(p))
    invisible(ggplot2::ggplotGrob(p))
    expect_equal(calls, expected)
    invisible(suppressMessages(ggplot2::ggplotGrob(p + ggplot2::scale_y_log10())))
    expect_equal(calls, 2L * expected)
  }
})

test_that("con changed plot data skip a failed pair without losing valid comparisons", {
  d <- data.frame(x = c(1:6, 10:15, 20:25), z = 51:68,
                  g = factor(rep(c("A", "B", "C"), each = 6)))
  pairs <- list(c("A", "B"), c("A", "C"))
  for (stack in c(FALSE, TRUE)) for (label in c("p.signif", "p.format")) {
    features <- if (stack) c("x", "z") else "x"
    p <- con_plot(d, features, type = "box", stack = stack, comparisons = pairs,
                  pairwise_method = "t.test", sig_label = label)
    q <- p
    at <- q$data$group.by != "B"
    if (stack) at <- at & q$data$feature == "x"
    q$data$value[at] <- 1
    expect_warning(b <- ggplot2::ggplot_build(q), "Skipping pairwise comparison")
    actual <- do.call(rbind, b$data[vapply(q$layers, function(l) inherits(l$geom, "GeomSignif"), logical(1))])
    changed <- d
    changed$x[changed$g != "B"] <- 1
    expect_warning(fresh <- con_plot(changed, features, type = "box", stack = stack,
      comparisons = pairs, pairwise_method = "t.test", sig_label = label), "Skipping comparison")
    built <- ggplot2::ggplot_build(fresh)
    expected <- do.call(rbind, built$data[vapply(fresh$layers, function(l) inherits(l$geom, "GeomSignif"), logical(1))])
    expect_equal(nrow(actual), if (stack) 9L else 3L)
    keys <- c("PANEL", "annotation", "x", "xend")
    expect_equal(lapply(actual[keys], as.character), lapply(expected[keys], as.character))
    expect_identical(p$data$value, if (stack) c(d$x, d$z) else d$x)
  }
})

test_that("con changed plot data omit nonfinite pair results instead of labeling them nonsignificant", {
  d <- data.frame(x = c(1:6, 10:15, 20:25), g = factor(rep(c("A", "B", "C"), each = 6)))
  for (method in c("wilcox.test", "kruskal.test")) for (label in c("p.signif", "p.format")) {
    p <- con_plot(d, type = "box", comparisons = list(c("A", "B"), c("A", "C")),
                  pairwise_method = method, sig_label = label)
    p$data$value[p$data$group.by != "B"] <- 1
    warnings <- character()
    b <- withCallingHandlers(ggplot2::ggplot_build(p), warning = function(w) {
      warnings <<- c(warnings, conditionMessage(w))
      invokeRestart("muffleWarning")
    })
    bracket <- tail(b$data, 1L)[[1L]]
    expect_match(paste(warnings, collapse = "\n"), "Skipping pairwise comparison.*finite.*p-value")
    expect_equal(nrow(bracket), 3L)
    expect_equal(sort(unique(c(bracket$x, bracket$xend))), c(1, 2))
    expect_false(anyNA(bracket$annotation))
    expect_false(any(bracket$annotation %in% c("NS.", "ns", "NA", "NaN")))
    expect_s3_class(suppressWarnings(ggplot2::ggplotGrob(p)), "gtable")
  }
})

test_that("con pairwise labels retain native formatting at significance and precision boundaries", {
  p_value <- 0
  local_mocked_bindings(t.test.default = function(...) list(p.value = p_value), .package = "stats")
  d <- con_data()
  for (value in c(.Machine$double.eps / 2, 0.0001, 0.05, 1)) for (label in c("p.signif", "p.format")) {
    p_value <- value
    p <- con_plot(d, type = "box", comparisons = list(c("A", "B")),
                  pairwise_method = "t.test", sig_label = label)
    native <- ggplot2::ggplot(d, ggplot2::aes(g, x)) +
      ggpubr::stat_compare_means(comparisons = list(c("A", "B")), method = "t.test", label = label)
    actual <- tail(ggplot2::ggplot_build(p)$data, 1L)[[1L]]$annotation
    expect_identical(actual, ggplot2::ggplot_build(native)$data[[1L]]$annotation)
  }
})

test_that("con wholly invalid repeated comparisons leave a drawable plot without labels", {
  p <- con_plot(con_data(), type = "box", comparisons = list(c("A", "B")),
                pairwise_method = "kruskal.test")
  p$data$value[] <- 1
  expect_warning(b <- ggplot2::ggplot_build(p), "Skipping pairwise comparison.*finite.*p-value")
  expect_equal(nrow(tail(b$data, 1L)[[1L]]), 0L)
  expect_warning(g <- ggplot2::ggplotGrob(p), "Skipping pairwise comparison.*finite.*p-value")
  expect_s3_class(g, "gtable")
})

test_that("con reused pairwise results retain test warnings on each draw", {
  d <- data.frame(x = c(1, 1, 2, 2, 3, 3, 4, 4), g = rep(c("A", "B"), each = 4))
  p <- con_plot(d, type = "box", comparisons = list(c("A", "B")))
  expect_warning(ggplot2::ggplot_build(p), "cannot compute exact p-value with ties")
  expect_warning(ggplot2::ggplot_build(p), "cannot compute exact p-value with ties")
})

test_that("con cached comparisons share equal feature values without sharing plot changes", {
  original <- getFromNamespace("t.test.default", "stats")
  calls <- 0L
  local_mocked_bindings(t.test.default = function(...) {
    calls <<- calls + 1L
    original(...)
  }, .package = "stats")
  d <- con_data()
  d$z <- d$x
  p <- con_plot(d, c("x", "z"), type = "box", stack = TRUE,
    comparisons = list(c("A", "B"), c("B", "A")), pairwise_method = "t.test")
  expect_equal(calls, 4L)
  invisible(ggplot2::ggplotGrob(p))
  expect_equal(calls, 4L)
  q <- p
  q$data$value[q$data$feature == "x"] <- log10(q$data$value[q$data$feature == "x"])
  invisible(ggplot2::ggplotGrob(q))
  expect_equal(calls, 6L)
  invisible(ggplot2::ggplotGrob(p))
  expect_equal(calls, 6L)
  expect_equal(p$data$value, rep(d$x, 2L))
})

test_that("con global test labels fit inside normal and flipped panels", {
  for (stack in c(FALSE, TRUE)) for (flip in c(FALSE, TRUE)) {
    p <- con_plot(con_data(), c("x", "z"), type = "box", stack = stack, flip = flip,
                 multiplegroup_comparisons = TRUE, sig_label = "p.format")
    g <- ggplot2::ggplotGrob(p)
    for (i in grep("^panel", g$layout$name)) {
      labels <- Filter(function(child) inherits(child, "text") && any(grepl("^p = ", child$label)),
                       g$grobs[[i]]$children)
      expect_length(labels, 1L)
      for (label in labels) {
        width <- grid::convertWidth(grid::grobWidth(label), "in", valueOnly = TRUE) / 3.5
        expect_lte(as.numeric(label$x) + (1 - label$hjust) * width, 1)
        expect_gte(as.numeric(label$x) - label$hjust * width, 0)
      }
    }
  }
})

test_that("con degenerate global tests skip only invalid feature annotations", {
  d <- con_data()
  d$x <- 1
  for (method in c("anova", "kruskal.test")) for (stack in c(FALSE, TRUE)) {
    p <- con_plot(d, if (stack) c("x", "z") else "x", type = "box", stack = stack,
                  multiplegroup_comparisons = TRUE, multiple_method = method)
    warnings <- character()
    b <- withCallingHandlers(ggplot2::ggplot_build(p), warning = function(w) {
      warnings <<- c(warnings, conditionMessage(w))
      invokeRestart("muffleWarning")
    })
    expect_match(paste(warnings, collapse = "\n"), "Skipping global comparison.*x")
    labels <- tail(b$data, 1L)[[1L]]
    expect_equal(nrow(labels), if (stack) 1L else 0L)
    if (stack) {
      expected <- ggpubr::compare_means(z ~ g, data = d, method = method)$p
      expect_equal(labels$p, expected)
      expect_equal(as.integer(labels$PANEL), 2L)
    }
  }
  d <- data.frame(x = 1:3, g = c("A", "B", "C"))
  p <- con_plot(d, type = "box", multiplegroup_comparisons = TRUE, multiple_method = "anova")
  warnings <- character()
  b <- withCallingHandlers(ggplot2::ggplot_build(p), warning = function(w) {
    warnings <<- c(warnings, conditionMessage(w))
    invokeRestart("muffleWarning")
  })
  expect_match(paste(warnings, collapse = "\n"), "Skipping global comparison.*x")
  expect_equal(nrow(tail(b$data, 1L)[[1L]]), 0L)
})

test_that("con comparison axes reserve automatic space and retain explicit zoom bounds", {
  d <- data.frame(x = 1:18, z = 51:68, g = factor(rep(c("A", "B", "C"), each = 6)))
  pairs <- list(c("A", "B"), c("A", "C"), c("B", "C"))
  for (flip in c(FALSE, TRUE)) {
    p <- con_plot(d, c("x", "z"), type = "box", stack = TRUE, flip = flip,
                 same.y.lims = TRUE, comparisons = pairs)
    b <- ggplot2::ggplot_build(p)
    axis <- if (flip) "x.range" else "y.range"
    kinds <- vapply(p$layers, function(l) class(l$geom)[[1L]], "")
    brackets <- do.call(rbind, b$data[which(kinds == "GeomSignif")])
    limits <- lapply(b$layout$panel_params, `[[`, axis)
    expect_equal(limits[[1L]], limits[[2L]])
    expect_gt(limits[[1L]][2L], max(c(brackets$y, brackets$yend)))
    for (stack in c(FALSE, TRUE)) {
      q <- con_plot(d, c("x", "z"), type = "box", stack = stack, flip = flip,
                   y.min = 0, y.max = 120, comparisons = pairs, multiplegroup_comparisons = TRUE)
      expect_equal(q$coordinates$limits$y, c(0, 120))
    }
  }
  d$z[d$g == "C"] <- NA_real_
  expect_warning(out <- suppressMessages(plt_con(d, c("x", "z"), "g", type = "box",
                   same.y.lims = TRUE, comparisons = pairs, combine = FALSE)), "Skipping.*z")
  expect_equal(out[[1L]]$coordinates$limits$y, out[[2L]]$coordinates$limits$y)
})

test_that("con added log scales keep single comparison annotations inside the panel", {
  d <- con_data()
  for (flip in c(FALSE, TRUE)) {
    p <- con_plot(d, type = "box", comparisons = list(c("A", "B")),
      multiplegroup_comparisons = TRUE, flip = flip)
    q <- suppressMessages(p + ggplot2::scale_y_log10())
    b <- ggplot2::ggplot_build(q)
    bounds <- b$layout$panel_params[[1L]][[if (flip) "x.range" else "y.range"]]
    bracket <- b$data[[which(vapply(q$layers, function(l) inherits(l$geom, "GeomSignif"), logical(1)))]]
    global <- tail(b$data, 1L)[[1L]]
    expect_equal(nrow(bracket), 3L)
    expect_gt(min(bracket$y), max(log10(d$x)))
    expect_gt(global$y, max(bracket$y))
    expect_gt(bounds[2L], global$y)
    expect_lt(bounds[2L], 2)
    expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
    expect_identical(p$data$value, d$x)
  }
})

test_that("con added log scales use transformed bar summaries for automatic annotations", {
  d <- data.frame(x = c(1, 100, 2, 200), z = c(10, 1000, 20, 2000),
                  g = factor(rep(c("A", "B"), each = 2)))
  for (stack in c(FALSE, TRUE)) {
    p <- con_plot(d, if (stack) c("x", "z") else "x", type = "bar", stack = stack,
      fill.by = "feature", comparisons = list(c("A", "B")), multiplegroup_comparisons = TRUE)
    q <- suppressMessages(p + ggplot2::scale_y_log10())
    expect_warning(b <- ggplot2::ggplot_build(q),
                   "(log-10 transformation introduced|Transformation introduced) infinite values")
    kinds <- vapply(q$layers, function(l) class(l$geom)[1L], "")
    brackets <- do.call(rbind, b$data[kinds == "GeomSignif"])
    global <- do.call(rbind, b$data[kinds == "GeomText"])
    bars <- b$data[[which(kinds == "GeomCol")]]
    errors <- b$data[[which(kinds == "GeomErrorbar")]]
    expect_equal(nrow(brackets), if (stack) 6L else 3L)
    expect_equal(bars$y[1:2], c(1, log10(2) + 1))
    for (i in seq_along(b$layout$panel_params)) {
      bracket <- brackets[as.integer(brackets$PANEL) == i, ]
      label <- global$y[as.integer(global$PANEL) == i]
      bounds <- b$layout$panel_params[[i]]$y.range
      expect_gt(min(bracket$y), max(errors$ymax[as.integer(errors$PANEL) == i]))
      expect_gt(label, max(bracket$y))
      expect_gt(bounds[2L], label)
      expect_lt(bounds[2L], 6)
      expect_true(all(is.finite(bounds)))
    }
    expect_warning(g <- ggplot2::ggplotGrob(q),
                   "(log-10 transformation introduced|Transformation introduced) infinite values")
    expect_s3_class(g, "gtable")
  }
})

test_that("con transformed separate plots retain shared limits and annotation space", {
  d <- con_data()
  for (type in c("box", "bar")) for (flip in c(FALSE, TRUE)) {
    out <- suppressMessages(plt_con(d, c("x", "z"), "g", type = type, flip = flip,
      same.y.lims = TRUE, comparisons = list(c("A", "B")), multiplegroup_comparisons = TRUE,
      combine = FALSE))
    built <- lapply(out, function(p) {
      q <- suppressMessages(p + ggplot2::scale_y_log10())
      if (type == "bar") {
        expect_warning(b <- ggplot2::ggplot_build(q),
                       "(log-10 transformation introduced|Transformation introduced) infinite values")
      } else b <- ggplot2::ggplot_build(q)
      b
    })
    axis <- if (flip) "x.range" else "y.range"
    expect_equal(built[[1L]]$layout$panel_params[[1L]][[axis]], built[[2L]]$layout$panel_params[[1L]][[axis]])
    for (b in built) {
      annotations <- tail(b$data, 2L)
      expect_gt(b$layout$panel_params[[1L]][[axis]][2L], max(annotations[[1L]]$y, annotations[[2L]]$y))
    }
  }
})

test_that("con transformed shared axes follow native ranges and preserve explicit partial bounds", {
  d <- con_data()
  for (scale in list(ggplot2::scale_y_sqrt(), ggplot2::scale_y_reverse())) {
    out <- suppressMessages(plt_con(d, c("x", "z"), "g", type = "box", same.y.lims = TRUE, combine = FALSE))
    ranges <- lapply(out, function(p) ggplot2::ggplot_build(suppressMessages(p + scale))$layout$panel_params[[1L]]$y.range)
    native <- ggplot2::ggplot(data.frame(value = c(d$x, d$z)), ggplot2::aes(x = 1, y = value)) +
      ggplot2::geom_point() + scale
    expect_equal(unname(ranges[[1L]]), unname(ggplot2::ggplot_build(native)$layout$panel_params[[1L]]$y.range))
    expect_equal(ranges[[1L]], ranges[[2L]])
  }
  out <- suppressMessages(plt_con(d, c("x", "z"), "g", type = "box", same.y.lims = TRUE,
                                  y.min = 1, combine = FALSE))
  built <- lapply(out, function(p) ggplot2::ggplot_build(suppressMessages(p + ggplot2::scale_y_log10())))
  expect_equal(built[[1L]]$layout$panel_params[[1L]]$y.range, built[[2L]]$layout$panel_params[[1L]]$y.range)
  expect_equal(out[[1L]]$coordinates$limits$y[1L], 1)
  out <- suppressMessages(plt_con(d, c("x", "z"), "g", type = "box", same.y.lims = TRUE,
                                  y.min = 1, y.max = 100, combine = FALSE))
  built <- lapply(out, function(p) ggplot2::ggplot_build(suppressMessages(p + ggplot2::scale_y_reverse())))
  for (b in built) expect_equal(sort(unname(b$layout$panel_params[[1L]]$y.range)), c(-104.95, 3.95))
})

test_that("con shared range reuse is independent of sibling transformations", {
  d <- con_data()
  out <- suppressMessages(plt_con(d, c("x", "z"), "g", type = "bar", same.y.lims = TRUE, combine = FALSE))
  p <- suppressMessages(out[[1L]] + ggplot2::scale_y_log10())
  q <- suppressMessages(out[[2L]] + ggplot2::scale_y_sqrt())
  first <- suppressWarnings(ggplot2::ggplot_build(p))
  invisible(ggplot2::ggplot_build(q))
  second <- suppressWarnings(ggplot2::ggplot_build(p))
  expect_equal(first$layout$panel_params[[1L]]$y.range, second$layout$panel_params[[1L]]$y.range)
  expect_equal(first$data, second$data)
  expect_equal(ggplot2::ggplot_build(out[[1L]])$data[[2L]]$y, c(3.5, 12.5))
  expect_identical(out[[1L]]$data$value, d$x)
})

test_that("con shared transformed bar limits contain every feature SD interval", {
  d <- data.frame(x = c(1, 100, 2, 200), z = c(10, 1000, 20, 2000),
                  g = rep(c("A", "B"), each = 2))
  out <- suppressMessages(plt_con(d, c("x", "z"), "g", type = "bar", same.y.lims = TRUE,
    comparisons = list(c("A", "B")), combine = FALSE))
  ranges <- lapply(out, function(p) {
    q <- suppressMessages(p + ggplot2::scale_y_log10())
    expect_warning(b <- ggplot2::ggplot_build(q),
                   "(log-10 transformation introduced|Transformation introduced) infinite values")
    bracket <- tail(b$data, 1L)[[1L]]
    expect_gt(min(bracket$y), max(b$data[[3L]]$ymax))
    expect_gt(b$layout$panel_params[[1L]]$y.range[2L], max(bracket$y))
    b$layout$panel_params[[1L]]$y.range
  })
  expect_equal(ranges[[1L]], ranges[[2L]])
})

test_that("con transformed comparison axes retain explicit raw zoom bounds", {
  for (stack in c(FALSE, TRUE)) {
    p <- con_plot(con_data(), c("x", "z"), type = "bar", stack = stack,
      comparisons = list(c("A", "B")), y.min = 1, y.max = 1000)
    q <- suppressMessages(p + ggplot2::scale_y_log10())
    expect_warning(b <- ggplot2::ggplot_build(q),
                   "(log-10 transformation introduced|Transformation introduced) infinite values")
    expect_equal(q$coordinates$limits$y, c(1, 1000))
    for (panel in b$layout$panel_params) expect_equal(panel$y.range, c(-0.15, 3.15))
  }
})

test_that("con transformed annotation positions support multiple pairs and other continuous scales", {
  d <- data.frame(x = 1:18, g = factor(rep(c("A", "B", "C"), each = 6)))
  for (scale in list(ggplot2::scale_y_sqrt(), ggplot2::scale_y_reverse())) {
    p <- con_plot(d, type = "box", comparisons = list(c("A", "B"), c("A", "C")),
                  multiplegroup_comparisons = TRUE)
    q <- suppressMessages(p + scale)
    b <- ggplot2::ggplot_build(q)
    bracket <- b$data[[which(vapply(q$layers, function(l) inherits(l$geom, "GeomSignif"), logical(1)))]]
    global <- tail(b$data, 1L)[[1L]]
    expect_equal(nrow(bracket), 6L)
    expect_gt(min(bracket$y), max(scale$transform(d$x)))
    expect_gt(global$y, max(bracket$y))
    expect_gt(b$layout$panel_params[[1L]]$y.range[2L], global$y)
  }
})

test_that("con transformed shared flipped bar axes retain automatic room and a fixed lower bound", {
  p <- con_plot(con_data(), c("x", "z"), type = "bar", stack = TRUE, flip = TRUE,
    same.y.lims = TRUE, y.min = 1, comparisons = list(c("A", "B")),
    multiplegroup_comparisons = TRUE)
  q <- suppressMessages(p + ggplot2::scale_y_log10())
  expect_warning(b <- ggplot2::ggplot_build(q),
                 "(log-10 transformation introduced|Transformation introduced) infinite values")
  bounds <- lapply(b$layout$panel_params, `[[`, "x.range")
  expect_equal(bounds[[1L]], bounds[[2L]])
  expect_true(all(is.finite(bounds[[1L]])))
  expect_gt(bounds[[1L]][2L], max(tail(b$data, 2L)[[1L]]$y, tail(b$data, 1L)[[1L]]$y))
  expect_lt(bounds[[1L]][2L], 4)
  expect_equal(q$coordinates$limits$y[1L], 1)
})

test_that("con independent axes reserve space for effective comparisons only", {
  d <- con_data()
  pairs <- list(c("A", "absent"), c("B", "absent"))
  for (flip in c(FALSE, TRUE)) {
    none <- con_plot(d, type = "box", flip = flip)
    expect_warning(p <- con_plot(d, type = "box", flip = flip, comparisons = pairs), "Skipping")
    expect_equal(p$coordinates$limits$y, none$coordinates$limits$y)
    valid <- con_plot(d, type = "box", flip = flip, comparisons = list(c("A", "B")))
    expect_warning(mixed <- con_plot(d, type = "box", flip = flip,
      comparisons = c(list(c("A", "B")), pairs)), "Skipping")
    expect_equal(mixed$coordinates$limits$y, valid$coordinates$limits$y)
    expect_warning(explicit <- con_plot(d, type = "box", flip = flip, y.max = 20,
      comparisons = pairs), "Skipping")
    expect_equal(explicit$coordinates$limits$y, c(min(d$x), 20))
  }
})

test_that("con stacked dot plots retain requested raw point overlays", {
  d <- con_data()
  p <- con_plot(d, c("x", "z"), type = "dot", stack = TRUE, add_point = TRUE)
  expect_length(p$layers, 2L)
  b <- ggplot2::ggplot_build(p)$data
  expect_equal(nrow(b[[2L]]), 2L * nrow(d))
})

test_that("con stacked points inherit a dodge aesthetic under either fill mode", {
  for (stack in c(FALSE, TRUE)) for (fill in c("group", "feature")) {
    p <- con_plot(con_data(), c("x", "z"), type = "box", stack = stack,
                 fill.by = fill, add_point = TRUE)
    b <- ggplot2::ggplot_build(p)$data
    points <- b[[length(b)]]
    expect_equal(nrow(points), if (stack) 24L else 12L)
    expect_true(all(points$x > 0.5 & points$x < 2.5))
  }
})

test_that("con scales honor shared and independent stacked axes in both orientations", {
  for (flip in c(FALSE, TRUE)) {
    p <- con_plot(con_data(), c("x", "z"), type = "box", stack = TRUE, flip = flip)
    b <- ggplot2::ggplot_build(p)
    axis <- if (flip) "x.range" else "y.range"
    independent <- lapply(b$layout$panel_params, `[[`, axis)
    expect_lt(independent[[1L]][2L], independent[[2L]][1L])
    q <- con_plot(con_data(), c("x", "z"), type = "box", stack = TRUE,
                  same.y.lims = TRUE, flip = flip)
    shared <- lapply(ggplot2::ggplot_build(q)$layout$panel_params, `[[`, axis)
    expect_equal(shared[[1L]], shared[[2L]])
    expect_true(shared[[1L]][1L] <= 1 && shared[[1L]][2L] >= 115)
    explicit <- con_plot(con_data(), c("x", "z"), type = "box", stack = TRUE,
                         y.min = 0, y.max = 200, flip = flip)
    limits <- lapply(ggplot2::ggplot_build(explicit)$layout$panel_params, `[[`, axis)
    expect_equal(limits[[1L]], limits[[2L]])
    expect_true(limits[[1L]][1L] <= 0 && limits[[1L]][2L] >= 200)
  }
})

test_that("con independent vertical facets leave room for boundary tick labels", {
  for (size in c(14, 20)) {
    p <- con_plot(con_data(), c("x", "z"), type = "box", stack = TRUE, base_size = size)
    grob <- ggplot2::ggplotGrob(p)
    panels <- grob$layout[grepl("^panel-", grob$layout$name), , drop = FALSE]
    panels <- panels[order(panels$t), , drop = FALSE]
    gap <- sum(grob$heights[seq.int(panels$b[1L] + 1L, panels$t[2L] - 1L)])
    text <- grid::textGrob("-500", gp = grid::gpar(fontsize = size, fontface = "bold"))
    expect_gte(grid::convertHeight(gap, "pt", valueOnly = TRUE),
               grid::convertHeight(grid::grobHeight(text), "pt", valueOnly = TRUE))
  }
  p <- con_plot(con_data(), c("x", "z"), type = "box", stack = TRUE, same.y.lims = TRUE)
  grob <- ggplot2::ggplotGrob(p)
  panels <- grob$layout[grepl("^panel-", grob$layout$name), , drop = FALSE]
  panels <- panels[order(panels$t), , drop = FALSE]
  gap <- sum(grob$heights[seq.int(panels$b[1L] + 1L, panels$t[2L] - 1L)])
  expect_equal(grid::convertHeight(gap, "pt", valueOnly = TRUE), 0)
})

test_that("con split panels retain group colours when local ordering changes", {
  d <- con_data()
  d$x <- c(1, 10, 2, 11, 3, 12, 13, 4, 14, 5, 15, 6)
  out <- suppressMessages(plt_con(d, "x", "g", split.by = "batch", type = "bar",
                                  sort = TRUE, palette = c("red", "blue")))
  maps <- lapply(seq_len(length(out)), function(i) {
    p <- out[[i]]
    scale <- ggplot2::ggplot_build(p)$plot$scales$get_scales("fill")
    scale$map(c("A", "B"))
  })
  expect_identical(maps[[1L]], maps[[2L]])
  expect_setequal(maps[[1L]], c("red", "blue"))
})

test_that("con split palettes retain explicit missing factor levels", {
  d <- data.frame(x = 1:12, z = 21:32,
                  g = factor(rep(c("A", NA), 6), exclude = NULL),
                  batch = rep(c("S1", "S2"), each = 6))
  for (stack in c(FALSE, TRUE)) for (type in c("box", "bar", "dot")) {
    baseline <- con_plot(d, c("x", "z"), type = type, stack = stack)
    expected <- ggplot2::ggplot_build(baseline)$plot$scales$get_scales("fill")$map(c("A", NA))
    out <- suppressMessages(plt_con(d, c("x", "z"), "g", split.by = "batch",
                                    type = type, stack = stack, combine = FALSE))
    expect_named(out, c("S1", "S2"))
    for (p in out) {
      expect_equal(nrow(p$data), if (stack) 12L else 6L)
      expect_equal(sum(is.na(as.character(p$data$group.by))), if (stack) 6L else 3L)
      b <- ggplot2::ggplot_build(p)
      expect_equal(b$plot$scales$get_scales("fill")$map(c("A", NA)), expected)
    }
  }
  d$g <- factor(rep(NA_character_, 12), exclude = NULL)
  out <- suppressMessages(plt_con(d, "x", "g", split.by = "batch", type = "bar", combine = FALSE))
  expect_equal(vapply(out, function(p) nrow(p$data), 1L), c(S1 = 6L, S2 = 6L))
  expect_equal(ggplot2::ggplot_build(out[[1L]])$data[[2L]]$y, 3.5)
})

test_that("con empty string categories retain colours in split and background plots", {
  for (role in c("group", "background")) for (split in c(FALSE, TRUE)) for (named in c(FALSE, TRUE)) {
    d <- con_data()
    d$region <- ifelse(d$g == "A", "North", "South")
    if (role == "group") d$g <- factor(ifelse(d$g == "A", "", "B")) else d$region[d$region == "North"] <- ""
    original <- d
    palette <- if (named) stats::setNames(c("red", "blue"), levels(d$g)) else NULL
    background <- if (named) stats::setNames(c("grey85", "transparent"), unique(d$region)) else NULL
    out <- suppressMessages(plt_con(d, "x", "g", type = "box", bg.by = "region",
      split.by = if (split) "batch" else NULL, palette = palette, bg_palette = background, combine = FALSE))
    for (p in out) {
      expect_equal(nrow(p$data), if (split) 6L else 12L)
      b <- ggplot2::ggplot_build(p)
      expect_identical(unname(b$plot$scales$get_scales("fill")$map(levels(d$g))),
                       if (named) c("red", "blue") else as.character(pal_lancet)[1:2])
      expect_identical(unname(p$layers[[1L]]$data$fill), c("grey85", "transparent"))
    }
    expect_identical(d, original)
  }
})

test_that("con group sorting uses finite observations without losing unranked groups", {
  d <- data.frame(x = c(1, Inf, Inf, 2, 3, 4), z = 11:16, g = rep(c("A", "B"), each = 3))
  p <- con_plot(d, type = "box", sort = TRUE)
  expect_identical(levels(p$data$group.by), c("B", "A"))
  p <- con_plot(d, type = "box", sort = "increasing")
  expect_identical(levels(p$data$group.by), c("A", "B"))
  d$x[1:3] <- Inf
  p <- con_plot(d, c("x", "z"), type = "box", stack = TRUE, sort = TRUE)
  expect_identical(levels(p$data$group.by), c("B", "A"))
  expect_equal(sum(p$data$feature == "z" & p$data$group.by == "A"), 3L)
})

test_that("con axis limit validation rejects malformed or non-scalar bounds early", {
  d <- con_data()
  invalid <- list("95", "q-1", "q1.5", "q101", "x", NA_real_, Inf,
                  numeric(), c(1, 2), matrix(1, 1, 1), TRUE)
  for (arg in c("y.min", "y.max")) for (value in invalid) {
    args <- list(data = d, type = "box")
    args[[arg]] <- value
    expect_error(do.call(con_plot, args), arg)
  }
  p <- con_plot(d, type = "box", y.min = "q0", y.max = "q100")
  expect_equal(unname(p$coordinates$limits$y), range(d$x))
})

test_that("con logical switches and sorting reject ambiguous inputs", {
  flags <- c("add_box", "add_point", "add_trend", "multiplegroup_comparisons", "same.y.lims",
              "stack", "flip", "combine", "force")
  for (arg in flags) for (value in list(NA, c(TRUE, FALSE), 1L, "TRUE", logical(), matrix(TRUE, 1, 1))) {
    args <- list(data = con_data(), stat.by = "x", group.by = "g", type = "box")
    args[[arg]] <- value
    expect_error(do.call(plt_con, args), arg)
  }
  for (value in list("ascending", "", NA, c("increasing", "decreasing"), 1L, NULL, matrix("increasing", 1, 1))) {
    expect_error(con_plot(con_data(), type = "box", sort = value), "sort")
  }
  for (value in list(FALSE, TRUE, "increasing", "decreasing")) {
    p <- con_plot(con_data(), type = "box", sort = value)
    expect_identical(levels(p$data$group.by),
      if (isFALSE(value) || identical(value, "increasing")) c("A", "B") else c("B", "A"))
  }
})

test_that("con split combine FALSE returns named plots and rejects saving a list", {
  d <- con_data()
  out <- suppressMessages(plt_con(d, "x", "g", split.by = "batch", type = "box", combine = FALSE))
  expect_type(out, "list")
  expect_false(inherits(out, "patchwork"))
  expect_named(out, c("S1", "S2"))
  expect_true(all(vapply(out, inherits, logical(1), "ggplot")))
  expect_error(plt_con(d, "x", "g", split.by = "batch", combine = FALSE,
                       save = list(filename = tempfile(fileext = ".pdf"))), "combine = FALSE")
})

test_that("con split figures show overall titles once and retain panel titles", {
  text_labels <- function(grob) {
    c(if (inherits(grob, "text")) as.character(grob$label),
      unlist(lapply(grob$grobs, text_labels), use.names = FALSE),
      unlist(lapply(grob$children, text_labels), use.names = FALSE))
  }
  for (features in list("x", c("x", "z"))) {
    p <- suppressMessages(plt_con(con_data(), features, "g", split.by = "batch", type = "box",
      title = "Overall title", subtitle = "Overall subtitle"))
    labels <- text_labels(patchwork::patchworkGrob(p))
    expect_equal(sum(labels == "Overall title"), 1L)
    expect_equal(sum(labels == "Overall subtitle"), 1L)
    expect_true(all(c("S1", "S2") %in% labels))
  }
  out <- suppressMessages(plt_con(con_data(), "x", "g", split.by = "batch", type = "box",
    subtitle = "Panel subtitle", combine = FALSE))
  expect_equal(vapply(out, function(p) p$labels$title, ""), c(S1 = "S1", S2 = "S2"))
  expect_equal(vapply(out, function(p) p$labels$subtitle, ""),
               c(S1 = "Panel subtitle", S2 = "Panel subtitle"))
})

test_that("con missing split labels remain distinct from literal level names", {
  d <- data.frame(x = 1:18, g = rep(c("A", "B"), 9),
    batch = factor(rep(c("<NA>", "<NA>.1", NA), each = 6), exclude = NULL))
  for (missing_first in c(FALSE, TRUE)) {
    if (missing_first) d$batch <- factor(d$batch, levels = c(NA, "<NA>", "<NA>.1"), exclude = NULL)
    out <- suppressMessages(plt_con(d, "x", "g", split.by = "batch", type = "box", combine = FALSE))
    expect_setequal(names(out), c("<NA>", "<NA>.1", "<NA>.2"))
    expect_identical(anyDuplicated(names(out)), 0L)
    expect_equal(out[["<NA>"]]$data$value, 1:6)
    expect_equal(out[["<NA>.1"]]$data$value, 7:12)
    expect_equal(out[["<NA>.2"]]$data$value, 13:18)
    labels <- vapply(out, function(p) {
      if (exists("get_labs", envir = asNamespace("ggplot2"), inherits = FALSE)) {
        ggplot2::get_labs(p)$title
      } else p$labels$title
    }, "")
    expect_identical(unname(labels), names(out))
  }
})

test_that("con empty inputs fail clearly while usable features remain available", {
  d <- con_data()
  expect_error(con_plot(d[FALSE, ], type = "box"), "at least one observation")
  expect_error(con_plot(d[FALSE, ], group.by = NULL), "at least one observation")
  d$x <- NA_real_
  expect_warning(out <- suppressMessages(plt_con(d, c("x", "z"), "g", type = "box",
                                                 combine = FALSE)), "No finite values.*x")
  expect_named(out, "z")
  expect_s3_class(out[[1L]], "ggplot")
  expect_error(con_plot(d, type = "box"), "No finite values remain")
  d$z <- Inf
  expect_error(con_plot(d, c("x", "z"), stack = TRUE), "No finite values remain")
})

test_that("con empty split levels are omitted without losing populated panels", {
  d <- con_data()
  d$batch <- factor(d$batch, levels = c("S1", "S2", "unused"))
  out <- suppressMessages(plt_con(d, "x", "g", split.by = "batch", type = "box", combine = FALSE))
  expect_named(out, c("S1", "S2"))
  d$x[d$batch == "S1"] <- NA_real_
  expect_warning(out <- suppressMessages(plt_con(d, "x", "g", split.by = "batch", type = "box",
                                                 combine = FALSE)), "S1.*no finite|no finite.*S1")
  expect_named(out, "S2")
})

test_that("con errorbar limits contain full SD intervals and the zero baseline", {
  for (sign in c(1, -1)) for (stack in c(FALSE, TRUE)) for (shared in c(FALSE, TRUE)) {
    d <- data.frame(x = sign * c(1, 100), z = sign * c(2, 200), g = "A")
    p <- con_plot(d, if (stack) c("x", "z") else "x", type = "bar", stack = stack,
                 same.y.lims = shared)
    b <- ggplot2::ggplot_build(p)
    intervals <- b$data[[3L]]
    for (i in seq_along(b$layout$panel_params)) {
      at <- intervals[as.integer(intervals$PANEL) == i, ]
      limits <- b$layout$panel_params[[i]]$y.range
      expect_lte(limits[1L], min(c(0, at$ymin), na.rm = TRUE))
      expect_gte(limits[2L], max(c(0, at$ymax), na.rm = TRUE))
    }
  }
})

test_that("con errorbar explicit zoom limits retain their requested bounds", {
  d <- data.frame(x = c(1, 100), z = c(2, 200), g = "A")
  for (stack in c(FALSE, TRUE)) {
    p <- con_plot(d, if (stack) c("x", "z") else "x", type = "bar", stack = stack,
                 y.min = 10, y.max = 80)
    expect_equal(p$coordinates$limits$y, c(10, 80))
  }
})

test_that("con stacked bar comparisons clear the full SD intervals", {
  d <- data.frame(x = c(1, 100, 2, 200), z = c(10, 1000, 20, 2000),
                  g = rep(c("A", "B"), each = 2))
  for (flip in c(FALSE, TRUE)) for (shared in c(FALSE, TRUE)) {
    p <- con_plot(d, c("x", "z"), type = "bar", stack = TRUE, flip = flip,
                  same.y.lims = shared, comparisons = list(c("A", "B")),
                  multiplegroup_comparisons = TRUE)
    b <- ggplot2::ggplot_build(p)$data
    kinds <- vapply(p$layers, function(l) class(l$geom)[[1L]], "")
    errors <- b[[which(kinds == "GeomErrorbar")]]
    brackets <- do.call(rbind, b[which(kinds == "GeomSignif")])
    labels <- do.call(rbind, b[which(kinds == "GeomText")])
    for (panel in 1:2) {
      upper <- max(errors$ymax[as.integer(errors$PANEL) == panel])
      height <- max(brackets$y[as.integer(brackets$PANEL) == panel])
      expect_gt(height, upper)
      expect_gt(labels$y[as.integer(labels$PANEL) == panel], height)
    }
  }
})

test_that("con shared bar quantile limits use the original observations", {
  d <- data.frame(x = c(1, 2, 3, 100), z = c(4, 5, 6, 200), g = "A")
  expected <- unname(stats::quantile(c(d$x, d$z), c(0.05, 0.95)))
  for (stack in c(FALSE, TRUE)) for (flip in c(FALSE, TRUE)) {
    p <- con_plot(d, c("x", "z"), type = "bar", stack = stack, flip = flip,
                 same.y.lims = TRUE, y.min = "q5", y.max = "q95")
    expect_equal(unname(p$coordinates$limits$y), expected)
  }
})

test_that("con independent stacked quantile zoom uses each feature without filtering statistics", {
  d <- data.frame(x = 1:20, z = 100 + 1:20, g = rep(c("A", "B"), each = 10))
  for (flip in c(FALSE, TRUE)) {
    separate <- suppressMessages(plt_con(d, c("x", "z"), "g", type = "box", flip = flip,
                     y.min = "q5", y.max = "q95", add_point = TRUE, combine = FALSE))
    p <- con_plot(d, c("x", "z"), type = "box", stack = TRUE, flip = flip,
                 y.min = "q5", y.max = "q95", add_point = TRUE)
    baseline <- con_plot(d, c("x", "z"), type = "box", stack = TRUE, flip = flip, add_point = TRUE)
    b <- ggplot2::ggplot_build(p)
    axis <- if (flip) "x.range" else "y.range"
    for (i in 1:2) {
      expect_equal(unname(b$layout$panel_params[[i]][[axis]]),
                   unname(ggplot2::ggplot_build(separate[[i]])$layout$panel_params[[1L]][[axis]]))
    }
    expect_equal(b$data[[1L]][c("lower", "middle", "upper", "ymin", "ymax")],
                 ggplot2::ggplot_build(baseline)$data[[1L]][c("lower", "middle", "upper", "ymin", "ymax")])
    expect_equal(sort(b$data[[3L]]$y), sort(c(d$x, d$z)))
    bar <- con_plot(d, c("x", "z"), type = "bar", stack = TRUE, flip = flip, y.max = "q95")
    expected_bar <- con_plot(d, c("x", "z"), type = "bar", stack = TRUE, flip = flip)
    expect_equal(ggplot2::ggplot_build(bar)$data[[2L]]$y,
                 ggplot2::ggplot_build(expected_bar)$data[[2L]]$y)
  }
})

test_that("con stacked quantile zoom inherits added y transformations and keeps full-data statistics", {
  d <- con_data()
  for (flip in c(FALSE, TRUE)) {
    p <- con_plot(d, c("x", "z"), type = "box", stack = TRUE, flip = flip,
                  y.min = "q10", y.max = "q90")
    q <- suppressMessages(p + ggplot2::scale_y_log10())
    baseline <- suppressMessages(con_plot(d, c("x", "z"), type = "box", stack = TRUE,
                                          flip = flip) + ggplot2::scale_y_log10())
    separate <- suppressMessages(plt_con(d, c("x", "z"), "g", type = "box", flip = flip,
                                         y.min = "q10", y.max = "q90", combine = FALSE))
    b <- ggplot2::ggplot_build(q)
    axis <- if (flip) "x.range" else "y.range"
    for (i in 1:2) {
      reference <- ggplot2::ggplot_build(suppressMessages(separate[[i]] + ggplot2::scale_y_log10()))
      expect_equal(unname(b$layout$panel_params[[i]][[axis]]), unname(reference$layout$panel_params[[1L]][[axis]]))
      expect_identical(b$layout$panel_scales_y[[i]]$get_transformation()$name, "log-10")
      medians <- b$data[[2L]]$y[as.integer(b$data[[2L]]$PANEL) == i]
      expect_true(all(medians > b$layout$panel_params[[i]][[axis]][1L]))
      expect_true(all(medians < b$layout$panel_params[[i]][[axis]][2L]))
    }
    keys <- c("lower", "middle", "upper", "ymin", "ymax")
    expect_equal(b$data[[1L]][keys], ggplot2::ggplot_build(baseline)$data[[1L]][keys])
    expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
    expect_identical(ggplot2::ggplot_build(p)$layout$panel_scales_y[[1L]]$get_transformation()$name, "identity")
  }
})

test_that("con stacked quantile bar statistics respect added sqrt scales and fixed partial bounds", {
  d <- data.frame(x = c(1, 4, 9, 100), z = c(4, 16, 36, 400), g = rep(c("A", "B"), each = 2))
  p <- con_plot(d, c("x", "z"), type = "bar", stack = TRUE, y.min = 1, y.max = "q90")
  q <- suppressMessages(p + ggplot2::scale_y_sqrt())
  baseline <- suppressMessages(con_plot(d, c("x", "z"), type = "bar", stack = TRUE) +
                                 ggplot2::scale_y_sqrt())
  b <- ggplot2::ggplot_build(q)
  expect_equal(b$data[[2L]]$y, c(1.5, 6.5, 3, 13))
  expect_equal(b$data[[2L]]$y, ggplot2::ggplot_build(baseline)$data[[2L]]$y)
  for (i in 1:2) {
    expected <- sqrt(c(1, unname(stats::quantile(d[[c("x", "z")[i]]], 0.9))))
    expect_equal(unname(b$layout$panel_scales_y[[i]]$get_limits()), expected)
  }
})

test_that("con singleton violin groups retain raw points and summary overlays", {
  d <- data.frame(x = c(1:4, 10), g = c(rep("A", 4), "B"))
  expect_warning(p <- con_plot(d, type = "violin", add_point = TRUE, add_trend = TRUE),
                 "violin|density")
  expect_equal(nrow(p$data), 5L)
  expect_setequal(as.character(p$data$group.by), c("A", "B"))
  b <- ggplot2::ggplot_build(p)$data
  expect_equal(nrow(b[[2L]]), 5L)
  expect_equal(nrow(b[[3L]]), 2L)
  expect_equal(sort(b[[4L]]$y), c(2.5, 10))
})

test_that("con backgrounds align to displayed groups in single and stacked plots", {
  d <- data.frame(x = 1:9, z = 11:19,
                  g = factor(rep(c("A", "B", "C"), each = 3), levels = c("A", "unused", "B", "C")),
                  region = rep(c("R1", "R2", "R3"), each = 3))
  for (stack in c(FALSE, TRUE)) for (flip in c(FALSE, TRUE)) for (type in c("box", "dot")) {
    p <- con_plot(d, c("x", "z"), type = type, stack = stack, flip = flip,
                 bg.by = "region", bg_palette = c("red", "blue", "green"))
    kinds <- vapply(p$layers, function(l) class(l$geom)[[1L]], "")
    expect_true("GeomRect" %in% kinds)
    if (!"GeomRect" %in% kinds) next
    rects <- ggplot2::ggplot_build(p)$data[[which(kinds == "GeomRect")]]
    at <- rects$xmin <= 3 & rects$xmax >= 3
    expect_equal(as.character(rects$fill[at]), rep("blue", if (stack) 2L else 1L))
  }
})

test_that("con background categories keep their colours across sorted split panels", {
  d <- data.frame(x = c(1:3, 11:13, 11:13, 1:3), z = 101:112,
    g = factor(rep(c("A", "B", "A", "B"), each = 3)),
    batch = rep(c("S1", "S2"), each = 6),
    region = rep(c("North", "South", "North", "South"), each = 3))
  palettes <- list(c(South = "blue", North = "red"), c("red", "blue"), NULL)
  for (stack in c(FALSE, TRUE)) for (i in seq_along(palettes)) {
    out <- suppressMessages(plt_con(d, c("x", "z"), "g", split.by = "batch",
      type = "box", sort = TRUE, stack = stack, bg.by = "region",
      bg_palette = palettes[[i]], combine = FALSE))
    expected <- if (i == 3L) c("grey85", "transparent") else c("red", "blue")
    for (p in out) {
      bands <- p$layers[[1L]]$data
      expect_identical(unname(bands$fill[match(c("North", "South"), bands$bg)]), expected)
      expect_setequal(as.character(ggplot2::ggplot_build(p)$data[[1L]]$fill), expected)
    }
  }
})

test_that("con background bands retain observed missing groups at their displayed positions", {
  for (explicit in c(FALSE, TRUE)) for (stack in c(FALSE, TRUE)) for (flip in c(FALSE, TRUE)) {
    d <- data.frame(x = 1:18, z = 101:118, g = rep(c("A", "B", NA), each = 6),
                    region = rep(c("North", "South", "Unknown"), each = 6))
    if (explicit) d$g <- factor(d$g, levels = c(NA, "B", "A"), exclude = NULL)
    p <- con_plot(d, c("x", "z"), type = "box", stack = stack, flip = flip,
      bg.by = "region", bg_palette = c(North = "red", South = "blue", Unknown = "green"))
    b <- ggplot2::ggplot_build(p)
    position <- which(is.na(b$layout$panel_scales_x[[1L]]$get_limits()))
    expect_length(position, 1L)
    rects <- b$data[[1L]]
    expect_identical(as.character(rects$fill[rects$xmin <= position & rects$xmax >= position]),
                     rep("green", if (stack) 2L else 1L))
    expect_equal(nrow(p$data), if (stack) 36L else 18L)
  }
  d$category <- rep(c("Yes", "No"), 9)
  invisible(utils::capture.output(q <- suppressMessages(plt_cat(d, "category", "g", NA_stat = TRUE,
    position = "dodge", bg.by = "region", bg_palette = c(North = "red", South = "blue", Unknown = "green")))))
  bands <- q$layers[[1L]]$data
  expect_identical(unname(bands$fill[bands$bg == "Unknown"]), "green")
  d$x[is.na(as.character(d$g))] <- NA_real_
  p <- con_plot(d, type = "box", bg.by = "region")
  expect_equal(nrow(p$layers[[1L]]$data), 2L)
  expect_length(ggplot2::ggplot_build(p)$layout$panel_scales_x[[1L]]$get_limits(), 2L)
})

test_that("con shared background helper matches named colours in categorical plots", {
  d <- data.frame(category = rep(c("Yes", "No"), 6),
    g = factor(rep(c("A", "B"), each = 6), levels = c("B", "A")),
    region = rep(c("North", "South"), each = 6))
  invisible(utils::capture.output(p <- suppressMessages(plt_cat(d, "category", "g",
    position = "dodge", bg.by = "region", bg_palette = c(North = "red", South = "blue")))))
  bands <- p$layers[[1L]]$data
  expect_identical(unname(bands$fill[match(c("North", "South"), bands$bg)]), c("red", "blue"))
  expect_setequal(as.character(ggplot2::ggplot_build(p)$data[[1L]]$fill), c("red", "blue"))
  expect_error(con_plot(transform(d, x = 1:12), type = "box", bg.by = "region",
                       bg_palette = c(North = "red")), "bg_palette")
})

test_that("con background categories follow later discrete-axis reordering", {
  d <- con_data()
  d$region <- ifelse(d$g == "A", "North", "South")
  d$g <- factor(d$g, levels = c("A", "unused", "B"))
  for (stack in c(FALSE, TRUE)) for (flip in c(FALSE, TRUE)) {
    p <- con_plot(d, c("x", "z"), type = "box", stack = stack, flip = flip,
      bg.by = "region", bg_palette = c(North = "red", South = "blue"))
    q <- suppressMessages(p + ggplot2::scale_x_discrete(limits = c("B", "unused", "A")))
    b <- ggplot2::ggplot_build(q)
    bands <- b$data[[1L]]
    at <- match("A", b$layout$panel_scales_x[[1L]]$get_limits())
    expect_equal(as.character(bands$fill[bands$xmin <= at & bands$xmax >= at]),
                 rep("red", if (stack) 2L else 1L))
    expect_equal(ggplot2::ggplot_build(p)$layout$panel_scales_x[[1L]]$get_limits(),
                 c("A", "unused", "B"))
    invisible(ggplot2::ggplotGrob(q))
  }
  d$category <- rep(c("Yes", "No"), 6)
  invisible(utils::capture.output(p <- suppressMessages(plt_cat(d, "category", "g",
    position = "dodge", bg.by = "region", bg_palette = c(North = "red", South = "blue")))))
  b <- ggplot2::ggplot_build(suppressMessages(p + ggplot2::scale_x_discrete(limits = c("B", "A"))))
  bands <- b$data[[1L]]
  expect_equal(as.character(bands$fill[bands$xmin <= 2 & bands$xmax >= 2]), "red")
  for (flip in c(FALSE, TRUE)) {
    p <- suppressMessages(plt_cat(d, "category", "g", type = "trend", position = "dodge",
      bg.by = "region", flip = flip))
    native <- suppressMessages(plt_cat(d, "category", "g", type = "trend", position = "dodge",
      flip = flip))
    expect_identical(ggplot2::ggplot_build(p)$data[-1L], ggplot2::ggplot_build(native)$data)
    invisible(ggplot2::ggplotGrob(p))
  }
})

test_that("con legend titles describe the mapped variable and survive background layers", {
  text_labels <- function(grob) {
    c(if (inherits(grob, "text")) as.character(grob$label) else character(),
      unlist(lapply(grob$grobs, text_labels), use.names = FALSE),
      unlist(lapply(grob$children, text_labels), use.names = FALSE))
  }
  labels <- function(p) {
    g <- ggplot2::ggplotGrob(p)
    unlist(lapply(g$grobs[grep("guide-box", g$layout$name)], text_labels), use.names = FALSE)
  }
  d <- con_data()
  d$Treatment <- d$g
  d$region <- ifelse(d$g == "A", "North", "South")
  for (stack in c(FALSE, TRUE)) for (background in c(FALSE, TRUE)) for (fill in c("group", "feature")) {
    p <- con_plot(d, c("x", "z"), group.by = "Treatment", type = "box", stack = stack,
      fill.by = fill, bg.by = if (background) "region" else NULL)
    if (stack) p <- p + ggplot2::theme(legend.title = ggplot2::element_text())
    expect_true((if (fill == "group") "Treatment" else "Feature") %in% labels(p))
    expect_false("I(fill)" %in% labels(p))
  }
  p <- con_plot(d, group.by = NULL, type = "box")
  expect_null(p$labels$fill)
  expect_true("Custom" %in% labels(p + ggplot2::labs(fill = "Custom")))
})

test_that("con jitter defaults preserve numeric values and the random state", {
  expect_identical(formals(plt_con)$jitter.height, 0)
  d <- con_data()
  d$x <- d$x * 1e-10
  d$z <- d$z * 1e-10
  for (stack in c(FALSE, TRUE)) {
    set.seed(73)
    before <- .Random.seed
    p <- con_plot(d, c("x", "z"), type = "box", stack = stack, add_point = TRUE)
    b <- ggplot2::ggplot_build(p)$data
    points <- b[[length(b)]]
    expect_equal(sort(points$y), sort(if (stack) c(d$x, d$z) else d$x))
    expect_identical(before, .Random.seed)
    expect_identical(points$x, ggplot2::ggplot_build(p)$data[[length(b)]]$x)
  }
})

test_that("con dispatch builds only the requested stacked plot", {
  original <- getFromNamespace(".plt_con_single", "UtilsR")
  separate_calls <- 0L
  local_mocked_bindings(.plt_con_single = function(...) {
    separate_calls <<- separate_calls + 1L
    original(...)
  }, .package = "UtilsR")
  p <- con_plot(con_data(), c("x", "z"), type = "box", stack = TRUE)
  expect_equal(nrow(p$data), 24L)
  expect_equal(length(ggplot2::ggplot_build(p)$layout$panel_params), 2L)
  expect_equal(separate_calls, 0L)
})

test_that("con split figures measure the final canvas once and retain list sizes", {
  skip_if_not_installed("RegR")
  original <- getFromNamespace(".save_sized", "UtilsR")
  measured <- 0L
  local_mocked_bindings(.save_sized = function(...) {
    measured <<- measured + 1L
    original(...)
  }, .package = "UtilsR")
  d <- con_data()
  p <- suppressMessages(plt_con(d, c("x", "z"), "g", split.by = "batch", type = "box"))
  expect_equal(measured, 1L)
  expect_length(attr(p, "plot_size"), 2L)
  measured <- 0L
  out <- suppressMessages(plt_con(d, c("x", "z"), "g", split.by = "batch",
                                  type = "box", combine = FALSE))
  expect_equal(measured, 2L)
  expect_named(out, c("S1", "S2"))
  expect_true(all(vapply(out, function(child) length(attr(child, "plot_size")) == 2L, logical(1))))
})

test_that("con memory does not retain unused input through plot environments", {
  skip_if_not_installed("lobstr")
  make <- function(extra, mode) {
    set.seed(20261030)
    d <- data.frame(x = rnorm(40), z = rnorm(40), g = rep(c("A", "B"), each = 20))
    if (extra) d$unused <- I(matrix(rnorm(40L * 5000L), nrow = 40L))
    suppressMessages(UtilsR::plt_con(d, if (mode == "stack") c("x", "z") else "x", "g",
                                   type = if (mode == "dot") "dot" else "box",
                                   stack = mode == "stack", add_point = TRUE, add_trend = mode == "box",
                                   combine = FALSE))[[1L]]
  }
  environment(make) <- globalenv()
  for (mode in c("box", "dot", "stack")) {
    invisible(make(FALSE, mode))
    small <- make(FALSE, mode)
    extra <- make(TRUE, mode)
    expect_lt(as.numeric(lobstr::obj_size(extra)) - as.numeric(lobstr::obj_size(small)), 100000)
    a <- withr::local_tempfile(fileext = ".rds")
    b <- withr::local_tempfile(fileext = ".rds")
    saveRDS(small, a)
    saveRDS(extra, b)
    expect_lt(file.info(b)$size - file.info(a)$size, 100000)
    expect_equal(ggplot2::ggplot_build(small)$data, ggplot2::ggplot_build(extra)$data)
  }
})

test_that("con single plot size is independent of sibling feature plots", {
  skip_if_not_installed("lobstr")
  make <- function(extra, type, background) {
    set.seed(215)
    d <- data.frame(x = rnorm(120), g = factor(rep(c("A", "B"), 60)), bg = rep(c("R1", "R2"), 60))
    features <- "x"
    if (extra) {
      for (i in 1:2) d[[paste0("z", i)]] <- rnorm(120)
      features <- c(features, paste0("z", 1:2))
    }
    suppressMessages(UtilsR::plt_con(d, features, "g", type = type,
      bg.by = if (background) "bg" else NULL, add_point = TRUE,
      add_box = type == "violin", add_trend = type == "bar", combine = FALSE,
      comparisons = if (type == "dot") NULL else list(c("A", "B"))))[[1L]]
  }
  environment(make) <- globalenv()
  for (type in c("violin", "box", "bar", "dot")) for (background in c(FALSE, TRUE)) {
    invisible(make(FALSE, type, background))
    a <- make(FALSE, type, background)
    b <- make(TRUE, type, background)
    expect_lt(as.numeric(lobstr::obj_size(b)) - as.numeric(lobstr::obj_size(a)), 100000)
    first <- withr::local_tempfile(fileext = ".rds")
    second <- withr::local_tempfile(fileext = ".rds")
    saveRDS(a, first)
    saveRDS(b, second)
    expect_lt(file.info(second)$size - file.info(first)$size, 100000)
    reference <- if (type == "dot") suppressMessages(a + ggplot2::scale_size_area(
      name = "Count", max_size = 6, n.breaks = 4, limits = b$scales$get_scales("size")$limits)) else a
    reference_data <- ggplot2::ggplot_build(reference)$data
    actual_data <- ggplot2::ggplot_build(b)$data
    if (type == "dot") {
      expect_identical(lapply(reference_data, function(d) sort(names(d))),
                       lapply(actual_data, function(d) sort(names(d))))
      reference_data <- Map(function(ref, actual) ref[names(actual)], reference_data, actual_data)
    }
    expect_identical(reference_data, actual_data)
  }
})

test_that("continuous bar error bars retain extreme finite numeric scales", {
  control <- c(1.5 - stats::sd(c(1, 2)), 1.5 + stats::sd(c(1, 2)))
  for (unit in c(1, 1e-160, 1e-200, 1e200)) {
    d <- data.frame(x = c(1, 2) * unit, g = "A")
    p <- suppressMessages(plt_con(d, "x", "g", type = "bar", combine = FALSE))[[1L]]
    built <- ggplot2::ggplot_build(p)
    index <- which(vapply(p$layers, function(layer) inherits(layer$geom, "GeomErrorbar"), logical(1)))
    expect_length(index, 1L)
    bounds <- unlist(built$data[[index]][c("ymin", "ymax")], use.names = FALSE) / unit
    expect_equal(bounds, control, tolerance = 1e-12)
    expect_gte(max(built$layout$panel_params[[1L]]$y.range) / unit, control[[2L]])
  }
})

test_that("continuous groups retain complex and AsIs identities", {
  groups <- list(complex(real = 1, imaginary = c(1, 1 + .Machine$double.eps)),
                 I(c(1, 1 + .Machine$double.eps)))
  for (group in groups) {
    d <- data.frame(x = 1:6, g = group[rep(1:2, each = 3)])
    original <- d
    p <- suppressMessages(plt_con(d, "x", "g", type = "box", combine = FALSE))[[1L]]
    expect_length(levels(p$data$g), 2L)
    expect_equal(as.integer(table(p$data$g)), c(3L, 3L))
    expect_equal(sort(ggplot2::layer_data(p)$middle), c(2, 5))
    expect_identical(d, original)
  }
})

test_that("continuous t tests retain p values at extreme finite scales", {
  x <- 1:3
  y <- 3:5
  reference <- stats::t.test(x, y)$p.value
  for (unit in c(1, 1e-200, 1e200)) {
    d <- data.frame(x = c(x, y) * unit, g = rep(c("A", "B"), each = 3))
    expect_no_warning(p <- suppressMessages(plt_con(d, "x", "g", type = "box", combine = FALSE,
      comparisons = list(c("A", "B")), pairwise_method = "t.test"))[[1L]])
    index <- which(vapply(p$layers, function(layer) inherits(layer$geom, "GeomSignif"), logical(1)))
    expect_length(index, 1L)
    if (length(index) != 1L) next
    callback <- p$layers[[index]]$stat_params$test
    expect_equal(callback(x * unit, y * unit, paired = FALSE)$p.value, reference)
    expect_equal(callback(x * unit, y * unit, mu = unit)$p.value, stats::t.test(x, y, mu = 1)$p.value)
    expect_identical(unique(ggplot2::layer_data(p, index)$annotation), "ns")
  }
})

test_that("continuous ANOVA comparisons preserve p values across finite scales", {
  x <- c(1:3, 3:5, 6:8)
  g <- rep(c("A", "B", "C"), each = 3)
  expected <- summary(stats::aov(x ~ g))[[1L]][["Pr(>F)"]][1L]
  pair <- .con_pairwise_test("anova")(x[1:3], x[4:6])$p.value
  for (unit in c(1, 1e-160, 1e-200, 1e200)) {
    expect_equal(.con_pairwise_test("anova")(x[1:3] * unit, x[4:6] * unit)$p.value, pair)
    d <- data.frame(x = x * unit, g = g)
    p <- suppressMessages(plt_con(d, "x", "g", type = "box", combine = FALSE,
      multiplegroup_comparisons = TRUE, multiple_method = "anova"))[[1L]]
    expect_no_warning(built <- ggplot2::ggplot_build(p))
    global <- tail(built$data, 1L)[[1L]]
    expect_equal(global$p, expected)
    expect_equal(global$y / unit, max(x))
  }
})

test_that("continuous comparisons index samples without scanning groups per pair", {
  groups <- factor(rep(c("A", "B", "C"), 5L), levels = c("C", "B", "A", "unused"))
  values <- c(1, 4, 8, 3, 5, 7, 2, 6, 9, 4, 3, 9, 5, 8, 6)
  comparisons <- list(c("A", "B"), c(1L, 2L), c("B", "A"))
  fn <- .con_comparisons
  env <- new.env(parent = environment(fn))
  scans <- 0L
  env[["=="]] <- function(x, y) {
    if (is.factor(x) && length(x) == length(groups)) scans <<- scans + 1L
    base::`==`(x, y)
  }
  environment(fn) <- env
  kept <- fn(comparisons, groups, "value", values, "t.test")
  cache <- attr(kept, ".con_test_cache")
  expect_identical(scans, 0L)
  expect_identical(cache[[1L]]$x$value, values[groups == "A"])
  expect_identical(cache[[2L]]$x$value, values[groups == "C"])
  expect_equal(cache[[3L]]$p.value, stats::t.test(values[groups == "B"], values[groups == "A"])$p.value)
})

test_that("paired tests preserve exact differences at extreme offsets", {
  test <- .con_pairwise_test("t.test")
  for (power in c(-700, 900)) {
    centre <- 1.5 * 2^power
    step <- 2^(power - 52)
    x <- centre + c(3, 5, 8, 9, 20) * step
    y <- centre + c(2, 3, 4, 7, 18) * step
    difference <- (x - y) / step
    for (mu in c(0, 1)) {
      reference <- stats::t.test(difference, numeric(length(x)), paired = TRUE, mu = mu,
        alternative = "greater")
      actual <- test(c(NA_real_, x), c(centre, y), paired = TRUE, mu = mu * step,
        alternative = "greater")
      expect_equal(actual$p.value, reference$p.value, tolerance = 1e-14)
      expect_equal(actual$statistic, reference$statistic, tolerance = 1e-14)
    }
  }
})

test_that("continuous ANOVA preserves variation around extreme offsets", {
  x <- c(2, 5, 8, 11, 20)
  y <- c(12, 14, 15, 16, 21)
  test <- .con_pairwise_test("anova")
  expected <- test(x, y)$p.value
  for (power in c(-700, 900)) {
    offset <- 1.5 * 2^power
    step <- 2^(power - 52)
    actual <- test(offset + x * step, offset + y * step)$p.value
    expect_equal(actual, expected, tolerance = 1e-13)
  }
})

test_that("unpaired tests retain finite differences around extreme offsets", {
  test <- .con_pairwise_test("t.test")
  x <- c(2, 5, 8, 11, 20)
  y <- c(12, 14, 15, 16, 21)
  for (power in c(-700, 900)) {
    offset <- 1.5 * 2^power
    step <- 2^(power - 52)
    for (equal in c(FALSE, TRUE)) {
      expected <- stats::t.test(x, y, var.equal = equal, mu = 1)$p.value
      actual <- test(offset + x * step, offset + y * step,
        var.equal = equal, mu = step)$p.value
      expect_equal(actual, expected, tolerance = 1e-13)
    }
  }
})

test_that("continuous dot bin midpoints retain subnormal endpoints", {
  step <- .Machine$double.xmin * .Machine$double.eps
  expect_identical(.con_dot_bins(step * c(1, 2), step * c(1, 2)) / step, c(2, 2))
  expect_identical(.con_dot_bins(step * c(-2, -1), step * c(-2, -1)) / step, c(-2, -2))
  expect_equal(.con_dot_bins(c(1.5e308, 1.7e308), c(1.5e308, 1.7e308)), rep(1.6e308, 2L))
})

test_that("continuous dot counts do not retain group member rows", {
  data <- data.frame(group = factor(c("B", "B", "A", "B", "A"), levels = c("A", "B", "C")),
                     value = c(2, 1, 1, 2, 2))
  reference <- .con_dot_counts(data, c("group", "value"))
  testthat::local_mocked_bindings(vec_group_loc = function(...) stop("allocated all dot member rows"),
                                .package = "vctrs")
  actual <- .con_dot_counts(data, c("group", "value"))
  expect_identical(actual, reference)
  expect_equal(sum(actual$n), nrow(data))
  expect_identical(levels(actual$group), levels(data$group))
})

test_that("continuous t tests inspect only finite magnitude bounds", {
  x <- seq(.01, 4, length.out = 2000)
  y <- seq(.02, 4.1, length.out = 2000)
  fn <- .con_pairwise_test("t.test")
  environment(fn) <- list2env(list(abs = function(x) {
    if (length(x) > 100L) stop("copied every test value for its magnitude")
    base::abs(x)
  }), parent = environment(fn))
  for (paired in c(FALSE, TRUE)) {
    expect_equal(fn(x, y, paired = paired)$p.value, stats::t.test(x, y, paired = paired)$p.value)
    expect_equal(fn(x * 1e200, y * 1e200, paired = paired)$p.value,
                 .con_pairwise_test("t.test")(x * 1e200, y * 1e200, paired = paired)$p.value)
  }
})

test_that("single violin retains a missing group singleton as a point", {
  d <- data.frame(group = factor(c("A", "A", "B", "B", NA)), value = c(1, 2, 4, 5, 9))
  expect_warning(p <- suppressMessages(plt_con(d, "value", "group", type = "violin",
    add_point = TRUE)), "Omitted violin density")
  layer <- Filter(function(x) inherits(x$geom, "GeomViolin"), p$layers)[[1L]]
  expect_equal(layer$data$value, d$value[1:4])
  expect_identical(nrow(p$data), 5L)
  expect_no_warning(ggplot2::ggplot_build(p))
})

test_that("stacked violin densities require two finite feature observations", {
  d <- data.frame(g = rep(c("A", "B"), each = 3L),
    left = c(1, 2, 3, 5, NA, NA), right = c(8, NA, NA, 4, 5, 6))
  expect_warning(p <- suppressMessages(plt_con(d, c("left", "right"), "g", type = "violin",
    stack = TRUE, add_point = TRUE)), "Omitted violin density")
  layer <- Filter(function(x) inherits(x$geom, "GeomViolin"), p$layers)[[1L]]
  expect_equal(layer$data$value, c(1, 2, 3, 4, 5, 6))
  expect_identical(nrow(p$data), 8L)
  expect_no_warning(ggplot2::ggplot_build(p))
})

test_that("continuous split panels reuse rows for observed factor codes", {
  d <- data.frame(x = c(1, 2, 3, 4, 5, 6), g = rep(c("A", "B"), 3L),
    site = factor(c("", "B", "B", "", NA, NA), levels = c("B", "", NA), exclude = NULL))
  fn <- plt_con
  env <- new.env(parent = environment(fn))
  env[["=="]] <- function(x, y) {
    if (identical(x, as.integer(d$site)) && length(y) == 1L) stop("rescanned continuous split codes")
    base::`==`(x, y)
  }
  environment(fn) <- env
  plots <- suppressMessages(fn(d, "x", "g", split.by = "site", combine = FALSE, type = "box"))
  expect_identical(names(plots), c("B", "", "<NA>"))
  expect_equal(lapply(plots, function(p) p$data$value), list(B = c(2, 3), c(1, 4), c(5, 6)) |>
    stats::setNames(names(plots)))
})

test_that("continuous dot ordering uses only representative rows", {
  d <- data.frame(g = ordered(rep(c("B", "A", "B", NA), 50L), levels = c("A", "B", "unused")),
    x = rep(c(1L, 1L, 2L, 3L), 50L))
  fn <- .con_dot_counts
  env <- new.env(parent = environment(fn))
  env$match <- function(x, table, ...) {
    if (length(x) == nrow(d)) stop("matched all original rows")
    base::match(x, table, ...)
  }
  environment(fn) <- env
  result <- fn(d, c("g", "x"))
  expect_identical(result$g, d$g[1:4])
  expect_identical(result$x, c(1L, 1L, 2L, 3L))
  expect_identical(result$n, rep(50L, 4L))
})

test_that("shared continuous limits retain finite interior values on log scales", {
  d <- data.frame(a = c(-1, 1, 5, 10), b = c(2, 10, 100, 200), g = rep(c("A", "B"), each = 2L))
  plots <- suppressMessages(plt_con(d, c("a", "b"), "g", type = "box", same.y.lims = TRUE,
    combine = FALSE))
  build <- function(p) withCallingHandlers(ggplot2::ggplot_build(p + ggplot2::scale_y_log10()),
    warning = function(w) {
      if (grepl("NaNs produced|log-10 transformation|Removed 1 row", conditionMessage(w))) {
        invokeRestart("muffleWarning")
      }
    })
  ranges <- lapply(plots, function(p) build(p)$layout$panel_params[[1L]]$y.range)
  expect_identical(ranges[[1L]], ranges[[2L]])
  expect_true(ranges[[1L]][1L] <= 0)
  expect_true(ranges[[1L]][2L] >= log10(200))
})

test_that("stacked quantile bounds swap sides on reversed scales", {
  d <- data.frame(x = 1:10, z = seq(100, 190, by = 10), g = rep(c("A", "B"), each = 5L))
  for (flip in c(FALSE, TRUE)) {
    for (bound in list(list(y.max = "q90"), list(y.min = "q10"))) {
      p <- do.call(con_plot, c(list(d, c("x", "z"), type = "box", stack = TRUE, flip = flip), bound))
      a <- ggplot2::ggplot_build(p)$layout$panel_params
      b <- ggplot2::ggplot_build(suppressMessages(p + ggplot2::scale_y_reverse()))$layout$panel_params
      axis <- if (flip) "x.range" else "y.range"
      for (i in seq_along(a)) expect_equal(b[[i]][[axis]], -rev(a[[i]][[axis]]))
    }
  }
})

test_that("independent continuous zooms reverse along with their data", {
  d <- data.frame(x = 1:10, z = seq(100, 190, by = 10), g = rep(c("A", "B"), each = 5L))
  for (flip in c(FALSE, TRUE)) {
    for (bound in list(list(y.max = "q90"), list(y.min = "q10"))) {
      p <- do.call(con_plot, c(list(d, "x", type = "box", stack = FALSE, flip = flip), bound))
      a <- ggplot2::ggplot_build(p)$layout$panel_params
      b <- ggplot2::ggplot_build(suppressMessages(p + ggplot2::scale_y_reverse()))$layout$panel_params
      axis <- if (flip) "x.range" else "y.range"
      for (i in seq_along(a)) expect_equal(b[[i]][[axis]], -rev(a[[i]][[axis]]))
    }
  }
})

test_that("stacked continuous long data bind only finite rows", {
  d <- data.frame(x = c(1L, NA, 5L, 8L), z = c(Inf, 1.5, 3, NA),
                  g = factor(c("b", "a", "b", "a"), levels = c("b", "a")))
  fn <- .plt_con_stacked
  env <- new.env(parent = environment(fn))
  env$do.call <- function(what, args, ...) {
    if (identical(what, base::rbind) && length(args) &&
        all(c("value", "feature") %in% names(args[[1L]])) &&
        sum(vapply(args, nrow, integer(1L))) > 5L) stop("bound discarded rows")
    base::do.call(what, args, ...)
  }
  environment(fn) <- env
  local_mocked_bindings(.plt_con_stacked = fn, .package = "UtilsR")
  p <- con_plot(d, c("x", "z"), group.by = "g", stack = TRUE, type = "box")
  expect_identical(p$data$value, c(1, 5, 8, 1.5, 3))
  expect_identical(rownames(p$data), c("1", "3", "4", "6", "7"))
  expect_identical(levels(p$data$feature), c("x", "z"))
  expect_identical(levels(p$data$group.by), c("b", "a"))
})

test_that("continuous quantile zooms follow a composed decreasing scale", {
  d <- data.frame(x = 1:10, z = seq(100, 190, by = 10), g = rep(c("A", "B"), each = 5L))
  trans <- scales::transform_compose("log10", "reverse")
  for (stack in c(FALSE, TRUE)) for (flip in c(FALSE, TRUE)) {
    p <- con_plot(d, if (stack) c("x", "z") else "x", type = "box", stack = stack, flip = flip,
                  y.max = "q90")
    b <- ggplot2::ggplot_build(suppressMessages(p + ggplot2::scale_y_continuous(
      trans = trans, expand = c(0, 0))))
    axis <- if (flip) "x.range" else "y.range"
    for (i in seq_along(b$layout$panel_params)) {
      x <- d[[c("x", "z")[i]]]
      expected <- -log10(c(unname(stats::quantile(x, .9)), min(x)))
      expect_equal(unname(b$layout$panel_params[[i]][[axis]]), expected)
    }
  }
})

test_that("continuous plots keep extreme shared limits without comparisons", {
  d <- data.frame(x = c(-1e308, -5e307, 5e307, 1e308), z = 1:4,
    g = rep(c("A", "B"), each = 2L))
  plots <- suppressMessages(plt_con(d, c("x", "z"), "g", type = "box",
    same.y.lims = TRUE, combine = FALSE))
  for (p in plots) expect_equal(unname(p$coordinates$limits$y / 1e308), c(-1, 1))
})

test_that("shared transformed ranges retain extreme bounds with zero comparisons", {
  values <- c(-1e308, -5e307, 5e307, 1e308, 1:4)
  scale <- ggplot2::scale_y_reverse()
  result <- .con_shared_range(values, NULL, 0L, FALSE)(scale)
  expect_equal(result$data / 1e308, c(-1, 1))
  expect_equal(result$limits / 1e308, c(-1, 1))
})

test_that("stacked bar comparisons reuse existing feature frames", {
  skip_if_not_installed("ggpubr")
  d <- con_data()
  fn <- .plt_con_stacked
  env <- new.env(parent = environment(fn))
  splits <- 0L
  env$split <- function(x, f, ...) {
    if (is.data.frame(x) && "feature" %in% names(x)) {
      splits <<- splits + 1L
      if (splits > 1L) stop("split the feature frame again")
    }
    base::split(x, f, ...)
  }
  environment(fn) <- env
  testthat::local_mocked_bindings(.plt_con_stacked = fn, .package = "UtilsR")
  p <- con_plot(d, c("x", "z"), type = "bar", stack = TRUE, comparisons = list(c("A", "B")))
  layers <- ggplot2::ggplot_build(p)$data
  expect_identical(splits, 1L)
  expect_true(any(vapply(layers, function(x) "annotation" %in% names(x), logical(1))))
})

test_that("stacked comparison preflight uses feature row indices", {
  skip_if_not_installed("ggpubr")
  d <- con_data()
  fn <- .plt_con_stacked
  env <- new.env(parent = environment(fn))
  env[["=="]] <- function(x, y) {
    if (is.factor(x) && length(x) == nrow(d) * 2L && identical(levels(x), c("z", "x"))) {
      stop("scanned all features per comparison")
    }
    base::`==`(x, y)
  }
  environment(fn) <- env
  testthat::local_mocked_bindings(.plt_con_stacked = fn, .package = "UtilsR")
  p <- con_plot(d, c("z", "x"), type = "box", stack = TRUE, comparisons = list(c("A", "B")))
  b <- ggplot2::ggplot_build(p)
  expect_identical(as.character(b$layout$layout$feature), c("z", "x"))
  layers <- Filter(function(x) "annotation" %in% names(x), b$data)
  expect_setequal(as.integer(layers[[1L]]$PANEL), c(1L, 2L))
})

test_that("comparison cache indexes repeated references before comparing values", {
  values <- lapply(1:10, function(i) as.double(seq_len(200L) + i))
  references <- lapply(values, function(x) list2env(list(value = x), parent = emptyenv()))
  cache <- lapply(seq_len(40L), function(i) {
    list(x = references[[(i - 1L) %% 10L + 1L]], y = references[[10L]],
      p.value = .2, warnings = character())
  })
  fn <- .con_cached_test
  env <- new.env(parent = environment(fn))
  checks <- 0L
  env$identical <- function(x, y, ...) {
    if (is.double(x) && length(x) == 200L) {
      checks <<- checks + 1L
      if (checks > 50L) stop("compared shared values again")
    }
    base::identical(x, y, ...)
  }
  environment(fn) <- env
  cache[[41L]] <- list(x = list2env(list(value = values[[1L]])), y = references[[10L]],
    p.value = .3, warnings = character())
  run <- fn(function(x, y, ...) list(p.value = .9), list(), cache)
  expect_identical(run(values[[1L]], values[[10L]])$p.value, .3)
  expect_identical(run(values[[2L]], values[[10L]])$p.value, .2)
  expect_identical(run(values[[1L]] + .1, values[[10L]])$p.value, .9)
})

test_that("continuous median ordering reuses the grouping factor", {
  d <- con_data()
  d$g <- factor(d$g, levels = c("B", "A", "unused"), ordered = TRUE)
  d$x[1L] <- NA_real_
  native <- stats::aggregate
  testthat::local_mocked_bindings(aggregate = function(x, by, ...) {
    if (length(by) == 1L && is.factor(by[[1L]])) stop("rebuilt the grouping table")
    native(x, by, ...)
  }, .package = "stats")
  for (direction in c("increasing", "decreasing")) {
    p <- con_plot(d, sort = direction, type = "box")
    expected <- if (direction == "increasing") c("A", "B") else c("B", "A")
    expect_identical(levels(p$data$group.by), expected)
  }
})

test_that("continuous bar ranges split ordinary factor codes directly", {
  x <- c(1, 4, 7, 8, NA, 10, 19, 3, 9)
  g <- factor(c("B", "A", NA, "A", "B", NA, "B", "A", NA),
    levels = c("B", "unused", "A"), ordered = TRUE)
  fn <- .con_bar_range
  env <- new.env(parent = environment(fn))
  env$match <- function(x, ...) {
    if (identical(x, g)) stop("rebuilt numeric group IDs")
    base::match(x, ...)
  }
  environment(fn) <- env
  expect_identical(fn(x, g), .con_bar_range(x, as.character(g)))
})

test_that("continuous comparison preflight matches factor levels before observations", {
  skip_if_not_installed("ggpubr")
  groups <- ordered(rep(c("B", "A", NA, "C"), 100L), levels = c("C", "unused", "B", "A"))
  values <- seq_along(groups)
  pairs <- list(c("A", "B"), c(1L, 3L), c("B", "unused"))
  fn <- .con_comparisons
  env <- new.env(parent = environment(fn))
  env$as.character <- function(x, ...) {
    if (is.factor(x) && length(x) > 100L) stop("decoded all comparison groups")
    base::as.character(x, ...)
  }
  environment(fn) <- env
  expect_warning(out <- fn(pairs, groups, "x", values, "t.test"), "unavailable groups")
  cache <- attr(out, ".con_test_cache")
  attr(out, ".con_test_cache") <- NULL
  expect_identical(out, pairs[1:2])
  expect_equal(cache[[1L]]$p.value, stats::t.test(values[which(groups == "A")],
    values[which(groups == "B")])$p.value)
  expect_identical(cache[[2L]]$x$value, as.double(values[which(groups == "C")]))
})

test_that("continuous comparisons reserve finite room across extreme shared ranges", {
  skip_if_not_installed("ggpubr")
  d <- data.frame(x = c(-1e308, -7e307, -4e307, 4e307, 7e307, 1e308),
                  z = seq_len(6L), g = rep(c("A", "B"), each = 3L))
  for (pairs in list(NULL, list(c("A", "B")))) {
    p <- suppressMessages(plt_con(d, c("x", "z"), "g", type = "box", flip = FALSE,
      same.y.lims = TRUE, comparisons = pairs, multiplegroup_comparisons = TRUE,
      combine = FALSE))
    upper <- if (is.null(pairs)) 1.2 else 1.53
    for (plot in p) expect_equal(unname(plot$coordinates$limits$y / 1e308), c(-1, upper))
    reverse <- ggplot2::scale_y_reverse(expand = c(0, 0))
    shared <- .con_shared_range(d$x, NULL, length(pairs), TRUE)(reverse)
    expect_equal(shared$limits / 1e308, c(-1, upper))

    built <- ggplot2::ggplot_build(suppressMessages(p[[2L]] + reverse))
    global <- Filter(function(x) "p" %in% names(x), built$data)
    expect_length(global, 1L)
    expect_equal(global[[1L]]$y / 1e308, if (is.null(pairs)) 1 else 1.3)
    expect_equal(global[[1L]]$p, stats::kruskal.test(-d$z ~ d$g)$p.value)
  }
  beyond <- c(-.Machine$double.xmax, .Machine$double.xmax)
  limits <- .con_shared_range(beyond, NULL, 2L, TRUE)(ggplot2::scale_y_continuous())$limits
  expect_identical(limits, beyond)
})

test_that("reference comparisons reuse observed factor tallies", {
  skip_if_not_installed("ggpubr")
  d <- data.frame(x = seq_len(300L), g = ordered(rep(c("", "B", "C"), each = 100L),
    levels = c("unused", "C", "", "B")))
  draw <- function(fn) suppressMessages(fn(d, "x", "g", type = "box", ref_group = "B", flip = FALSE))
  expected <- draw(plt_con)
  fn <- plt_con
  env <- new.env(parent = environment(fn))
  env$as.character <- function(x, ...) {
    if (identical(substitute(x), quote(data[[group.by]])))
      stop("decoded all groups while preparing reference comparisons")
    base::as.character(x, ...)
  }
  environment(fn) <- env
  actual <- draw(fn)
  expect_identical(actual$data, expected$data)
  expect_identical(tail(actual$layers, 1L)[[1L]]$stat_params$comparisons, list(c("B", "C"), c("B", "")))
  expect_identical(ggplot2::ggplot_build(actual)$data, ggplot2::ggplot_build(expected)$data)
})

test_that("stacked continuous observations keep precomputed feature codes", {
  d <- data.frame(z = c(NA, 2:12), x = c(1:11, Inf), g = rep(c("b", "a"), 6L))
  draw <- function() suppressMessages(plt_con(d, c("z", "x"), "g", type = "box",
    stack = TRUE, flip = FALSE))
  expected <- draw()
  fn <- .plt_con_stacked
  env <- new.env(parent = environment(fn))
  env$factor <- function(x, ...) {
    if (identical(substitute(x), quote(dat_long[["feature"]])))
      stop("refactored all feature labels after stacking")
    base::factor(x, ...)
  }
  environment(fn) <- env
  local_mocked_bindings(.plt_con_stacked = fn, .package = "UtilsR")
  actual <- draw()
  expect_identical(actual$data, expected$data)
  expect_identical(levels(actual$data$feature), c("z", "x"))
})

test_that("continuous dot bins reuse prevalidated sorted cut points", {
  x <- c(0, 1, 2, 3, 4, NA_real_)
  breaks <- c(0, 1, 2, 4)
  expected <- .con_dot_bins(x, breaks)
  fn <- .con_dot_bins
  env <- new.env(parent = environment(fn))
  env$cut <- function(...) stop("sorted prevalidated continuous dot breaks")
  environment(fn) <- env
  expect_identical(fn(x, breaks), expected)
  expect_identical(fn(x, breaks), c(.5, .5, 1.5, 3, 3, NA_real_))
})

test_that("continuous plot frames retain ordinary grouping factor codes", {
  d <- data.frame(a = c(1, 2, NA, 4, 5, 6), b = c(2, NA, 4, 5, 6, 7),
                  g = factor(c("B", "", NA, "B", "", "B"), levels = c("B", "", "unused")))
  draw <- function(stack) suppressMessages(plt_con(d, c("a", "b"), "g", type = "box",
    stack = stack, combine = stack, flip = FALSE))
  expected <- list(draw(FALSE), draw(TRUE))
  with_check <- function(fn) {
    env <- new.env(parent = environment(fn))
    env$factor <- function(x, ...) {
      if (is.factor(x) && identical(class(x), "factor") &&
          identical(levels(x), c("B", "", "unused")) && length(x) >= nrow(d))
        stop("rebuilt a continuous plot grouping factor")
      base::factor(x, ...)
    }
    environment(fn) <- env
    fn
  }
  contrasts <- matrix(c(-1, 0, 1), ncol = 1L)
  attr(d$g, "contrasts") <- contrasts
  decorated <- suppressMessages(plt_con(d, "a", "g", type = "box", flip = FALSE))
  expect_null(attr(decorated$data$group.by, "contrasts"))
  expect_identical(attr(d$g, "contrasts"), contrasts)
  attr(d$g, "contrasts") <- NULL

  local_mocked_bindings(.plt_con_single = with_check(.plt_con_single),
    .plt_con_stacked = with_check(.plt_con_stacked), .package = "UtilsR")
  actual <- list(draw(FALSE), draw(TRUE))
  expect_identical(lapply(actual[[1L]], function(p) p$data), lapply(expected[[1L]], function(p) p$data))
  expect_identical(actual[[2L]]$data, expected[[2L]]$data)
})

test_that("shared dot count limits pool layer ranges without copying counts", {
  d <- data.frame(a = rep(1:15, 20), b = rep(1:20, 15), g = rep(c("A", "B"), each = 150))
  plots <- suppressMessages(plt_con(d, c("a", "b"), "g", type = "dot", combine = FALSE))
  fn <- .con_dot_scales
  env <- new.env(parent = environment(fn))
  env$unlist <- function(x, ...) {
    if (any(lengths(x) > 4L)) stop("copied the complete dot count vectors")
    base::unlist(x, ...)
  }
  environment(fn) <- env
  extract <- function(ps) lapply(ps, function(p) p$scales$get_scales("size")$limits)
  expect_identical(extract(fn(plots)), extract(.con_dot_scales(plots)))
})

test_that("dot tallies coerce only the observed group rows", {
  d <- tibble::tibble(g = rep(c("b", "a", NA), 80L), x = rep(c(2L, 1L, 1L), 80L))
  fn <- .con_dot_counts
  env <- new.env(parent = environment(fn))
  env$as.data.frame <- function(x, ...) {
    if (nrow(x) > 3L) stop("coerced the complete dot input")
    base::as.data.frame(x, ...)
  }
  environment(fn) <- env
  expect_identical(fn(d, c("g", "x")), .con_dot_counts(d, c("g", "x")))
})

test_that("continuous mean and SD skip masks for ordinary observations", {
  x <- seq(-10, 15, length.out = 300L)
  fn <- .con_mean_sd
  env <- new.env(parent = environment(fn))
  env$is.na <- function(x) { if (length(x) > 1L) stop("allocated an unnecessary observation mask"); base::is.na(x) }
  env$is.finite <- function(x) { if (length(x) > 1L) stop("allocated an unnecessary observation mask"); base::is.finite(x) }
  environment(fn) <- env
  expect_identical(fn(x), .con_mean_sd(x))
  extreme <- c(-1e308, -1e308, 1e308, NA_real_, 1e308)
  expect_true(all(is.finite(unlist(.con_mean_sd(extreme)))))
})

test_that("median group sorting retains complete integer columns", {
  d <- data.frame(x = rep(c(10L, 9L, 2L, 1L), 100L), g = rep(c("H", "H", "L", "L"), 100L))
  expected <- con_plot(d, type = "box", sort = TRUE)
  fn <- plt_con
  env <- new.env(parent = environment(fn))
  env$split <- function(x, ...) {
    if (identical(as.double(x), as.double(d$x)) && !is.integer(x)) stop("copied the complete sort column")
    base::split(x, ...)
  }
  environment(fn) <- env
  actual <- suppressMessages(fn(d, "x", "g", type = "box", sort = TRUE))
  expect_identical(levels(actual$data$group.by), levels(expected$data$group.by))
  expect_identical(levels(actual$data$group.by), c("H", "L"))
})

test_that("complete continuous plot frames skip the finite row subset", {
  d <- data.frame(x = rep(1:10, 30), g = rep(c("A", "B"), 150L))
  expected <- suppressMessages(plt_con(d, "x", "g", type = "box"))$data
  fn <- .plt_con_single
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, i, ...) {
    if (is.data.frame(x) && identical(names(x)[1L], "value") &&
        !missing(i) && is.logical(i) && length(i) == nrow(d) && all(i)) stop("copied every finite continuous row")
    eval(as.call(c(list(quote(base::'[')), as.list(sys.call())[-1L])), parent.frame())
  }
  environment(fn) <- env
  local_mocked_bindings(.plt_con_single = fn)
  actual <- suppressMessages(plt_con(d, "x", "g", type = "box"))$data
  expect_identical(actual, expected)
})

test_that("stacked complete continuous features skip all-row index construction", {
  d <- data.frame(x = 1:120, z = seq(1, 3, length.out = 120), g = rep(c("A", "B"), 60L))
  expected <- suppressMessages(plt_con(d, c("x", "z"), "g", type = "box", stack = TRUE))$data
  fn <- .plt_con_stacked
  env <- new.env(parent = environment(fn))
  env$which <- function(x, ...) {
    if (is.logical(x) && length(x) == nrow(d) && all(x)) stop("allocated every finite stacked row")
    base::which(x, ...)
  }
  environment(fn) <- env
  local_mocked_bindings(.plt_con_stacked = fn)
  actual <- suppressMessages(plt_con(d, c("x", "z"), "g", type = "box", stack = TRUE))$data
  expect_identical(actual, expected)
})

test_that("continuous comparisons count only observed sparse group levels", {
  g <- factor(rep(c("A", "B"), each = 4), levels = c("A", "B", paste0("unused", 1:5000)))
  y <- c(1, 2, 3, 4, 3, 4, 6, 8)
  fn <- .con_comparisons
  environment(fn) <- list2env(list(tabulate = function(bin, nbins, ...) {
    if (nbins > length(g)) stop("unused group tally")
    base::tabulate(bin, nbins, ...)
  }), parent = environment(fn))
  result <- fn(list(c("A", "B")), g, "feature", y, "t.test")
  cache <- attr(result, ".con_test_cache")
  expect_equal(cache[[1L]]$p.value, stats::t.test(y[1:4], y[5:8])$p.value)
  expect_identical(unname(result[[1L]]), c("A", "B"))
})

test_that("shared continuous ranges reuse complete transformed values", {
  values <- c(1, 2, 4, 8)
  fn <- .con_shared_range
  environment(fn) <- list2env(list("[" = function(x, ...) {
    if (identical(x, values) && is.logical(list(...)[[1L]])) stop("complete transformed slice")
    base::"["(x, ...)
  }), parent = environment(fn))
  shared <- fn(values, NULL, 0L, FALSE)
  scale <- ggplot2::scale_y_continuous()
  expect_identical(shared(scale), list(data = c(1, 8), limits = c(1, 8)))
  missing <- .con_shared_range(c(1, NA_real_, 4), NULL, 0L, FALSE)
  expect_identical(missing(scale), list(data = c(1, 4), limits = c(1, 4)))
})

test_that("reference comparisons skip tallies for unused factor groups", {
  d <- data.frame(group = factor(rep(c("B", "A"), each = 5L),
    levels = c("A", "B", paste0("unused", seq_len(1000L)))),
    y = c(1, 2, 3, 4, 5, 3, 5, 6, 7, 8))
  args <- list(data = d, stat.by = "y", group.by = "group", ref_group = "A", force = TRUE, palette = "lancet", pairwise_method = "t.test")
  expected <- suppressMessages(do.call(plt_con, args))
  fn <- plt_con
  env <- new.env(parent = environment(fn))
  env$tabulate <- function(bin, nbins, ...) {
    if (nbins > 1000L) stop("tallied all declared reference group levels")
    base::tabulate(bin, nbins, ...)
  }
  environment(fn) <- env
  actual <- suppressMessages(do.call(fn, args))
  expect_identical(actual$data, expected$data)
})

test_that("continuous unique dot bins do not count or decode row keys again", {
  n <- 120L
  d <- data.frame(group = ordered(rep(c("B", "A"), each = n / 2L)),
    value = seq_len(n))
  expected <- .con_dot_counts(d, names(d))
  fn <- .con_dot_counts
  env <- new.env(parent = environment(fn))
  env$tabulate <- function(bin, nbins, ...) {
    if (length(bin) == n && nbins == n) stop("counted unique dot bins again")
    base::tabulate(bin, nbins, ...)
  }
  environment(fn) <- env
  expect_identical(fn(d, names(d)), expected)
  d2 <- rbind(d[1:3, ], d[2:4, ])
  expect_identical(fn(d2, names(d2)), .con_dot_counts(d2, names(d2)))
})

test_that("ungrouped continuous ranges need no finite row mask", {
  x <- c(-Inf, NA, 2, 4, 6, Inf)
  scale <- ggplot2::scale_y_continuous()
  expected <- .con_shared_range(x, NULL, 0L, FALSE)(scale)
  fn <- .con_shared_range
  env <- new.env(parent = environment(fn))
  env$is.finite <- function(value) {
    if (identical(value, x)) stop("created an ungrouped finite row mask")
    base::is.finite(value)
  }
  environment(fn) <- env
  expect_identical(fn(x, NULL, 0L, FALSE)(scale), expected)
})

test_that("continuous bar limits combine data endpoints without joining raw values", {
  values <- c(-Inf, NA, seq_len(200L), Inf)
  groups <- factor(rep(c("B", "A"), length.out = length(values)))
  expected <- suppressWarnings(.con_bar_range(values, groups))
  fn <- .con_bar_range
  env <- new.env(parent = environment(fn))
  env$c <- function(...) {
    if (any(vapply(list(...), identical, logical(1), y = values)))
      stop("joined all raw bar values to interval bounds")
    base::c(...)
  }
  environment(fn) <- env
  expect_identical(suppressWarnings(fn(values, groups)), expected)
  expect_identical(fn(numeric(), factor(character())), c(0, 0))
})

test_that("continuous ANOVA bounds use the original plain outcome", {
  fn <- .con_anova_values
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, i, ...) {
    if (is.numeric(x) && length(x) == 6L && is.logical(i))
      stop("copied ordinary finite ANOVA outcomes")
    base::"["(x, i, ...)
  }
  environment(fn) <- env
  for (x in list(c(0, 1, 2, Inf, 4, NA_real_), c(-1e307, 0, 2e307, Inf, NaN, 4e307),
                 rep(NA_real_, 6L))) {
    expect_identical(fn(x), .con_anova_values(x))
  }
})

test_that("numeric comparison pair positions are translated once", {
  g <- factor(rep(c("c", "a", "b"), each = 8L), levels = c("b", "a", "c", "unused"))
  y <- c(seq_len(8L), 3:10, 2:9)
  comparisons <- list(c(2L, 1L), c(3L, 1L))
  fn <- .con_comparisons
  env <- new.env(parent = environment(fn))
  reads <- 0L
  env$levels <- function(x) {
    if (identical(x, g)) {
      reads <<- reads + 1L
      if (reads > 1L) stop("decoded a comparison pair twice")
    }
    base::levels(x)
  }
  environment(fn) <- env
  out <- fn(comparisons, g, "y", y, "t.test")
  expect_equal(unname(lapply(out, identity)), comparisons)
  expect_length(attr(out, ".con_test_cache"), 2L)
})

test_that("global comparison panel bounds avoid copying distinct outcomes", {
  d <- data.frame(x = c(1:12, 3:14), g = rep(c("A", "B"), each = 12L))
  fn <- .con_global_layer
  env <- new.env(parent = environment(fn))
  env$unique <- function(x, ...) {
    if (identical(substitute(x), quote(data$y[is.finite(data$y)])))
      stop("hashed all finite panel outcomes")
    base::unique(x, ...)
  }
  environment(fn) <- env
  draw <- function() {
    p <- suppressMessages(plt_con(d, "x", "g", type = "box", combine = FALSE,
      multiplegroup_comparisons = TRUE, multiple_method = "anova"))[[1L]]
    tail(ggplot2::ggplot_build(p)$data, 1L)[[1L]]$p
  }
  expected <- draw()
  local_mocked_bindings(.con_global_layer = fn)
  expect_identical(draw(), expected)
  expect_equal(expected, summary(stats::aov(x ~ g, d))[[1L]][["Pr(>F)"]][1L])
})

test_that("dot summaries reuse first-observation order codes for plain groups", {
  d <- data.frame(group = factor(rep(c("z", "a", "m"), 50L)),
    bin = rep(c(NA_real_, 0, 2, -1, 4), 30L))
  fn <- .con_dot_counts
  env <- new.env(parent = environment(fn))
  env$unique <- function(x, ...) stop("looked up unique dot ordering keys twice")
  environment(fn) <- env
  expect_identical(fn(d, c("group", "bin")), .con_dot_counts(d, c("group", "bin")))
})

test_that("complete significance bracket annotations keep their computed rows", {
  fn <- .con_stat_layer
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, i, ...) {
    if (identical(substitute(x), quote(result)) && is.data.frame(x) &&
        "annotation" %in% names(x) && is.logical(i) && all(i)) {
      stop("copied complete significance annotations")
    }
    base::"["(x, i, ...)
  }
  environment(fn) <- env
  draw <- function() {
    d <- data.frame(x = c(1:10, 11:20), g = rep(c("A", "B"), each = 10L))
    p <- suppressMessages(plt_con(d, "x", "g", type = "box", combine = FALSE,
      comparisons = list(c("A", "B"))))[[1L]]
    ggplot2::ggplot_build(p)$data
  }
  expected <- draw()
  local_mocked_bindings(.con_stat_layer = fn)
  expect_identical(draw(), expected)
})

test_that("bar interval ranges reuse complete factor partition codes", {
  y <- seq(-4, 4, length.out = 240L)
  grp <- ordered(rep(c("b", "a"), 120L), levels = c("a", "unused", "b"))
  fn <- .con_bar_range
  env <- new.env(parent = environment(fn))
  env$split <- function(x, f, drop = FALSE, ...) {
    if (is.factor(f) && !anyNA(f) && !anyNA(levels(f)) && drop) stop("re-encoded the complete bar range factor")
    base::split(x, f, drop = drop, ...)
  }
  environment(fn) <- env
  expect_identical(fn(y, grp), .con_bar_range(y, grp))
  grp[1L] <- NA
  expect_identical(fn(y, grp), .con_bar_range(y, grp))
})

test_that("matching continuous dot size scales are not cloned again", {
  frame <- data.frame(x = 1:4, y = 1:4, n = c(1L, 3L, 4L, 6L))
  make <- function(limits) ggplot2::ggplot() +
    ggplot2::geom_point(ggplot2::aes(x, y, size = n), data = frame) +
    ggplot2::scale_size_continuous(limits = limits)
  left <- make(c(1L, 6L))
  left$scales$clone <- function(...) stop("cloned an already shared dot size scale")
  right <- make(c(2L, 4L))
  result <- .con_dot_scales(list(left, right))
  expect_identical(result[[1L]], left)
  expect_identical(result[[2L]]$scales$get_scales("size")$limits, c(1L, 6L))
  expect_identical(right$scales$get_scales("size")$limits, c(2L, 4L))
})

test_that("complete paired tests do not slice both observation vectors", {
  fn <- .con_pairwise_test
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(i), quote(complete)) && all(i))
      stop("sliced known complete observations for paired test bounds")
    base::"["(x, i, ...)
  }), parent = environment(fn))
  x <- c(20, 3, 10, 5)
  y <- c(10, 6, 9, 2)
  compare <- fn("t.test")
  expect_identical(compare(x, y, paired = TRUE), .con_pairwise_test("t.test")(x, y, paired = TRUE))
  x[1L] <- NA
  expect_identical(compare(x, y, paired = TRUE), .con_pairwise_test("t.test")(x, y, paired = TRUE))
})

test_that("stacked numeric features check their bounds before allocating row masks", {
  d <- data.frame(x = c(3L, 1L, 8L, 4L), z = c(NA, Inf, 91, 92), g = c("B", "A", "B", "A"))
  fn <- .plt_con_stacked
  environment(fn) <- list2env(list(is.finite = function(x) {
    if (identical(x, d[["x"]])) stop("allocated a row mask for a complete stacked feature")
    base::is.finite(x)
  }), parent = environment(fn))
  local_mocked_bindings(.plt_con_stacked = fn, .package = "UtilsR")
  out <- con_plot(d, c("x", "z"), group.by = "g", type = "box", stack = TRUE)
  expect_identical(out[["data"]][["value"]], c(3, 1, 8, 4, 91, 92))
  expect_identical(rownames(out[["data"]]), c("1", "2", "3", "4", "7", "8"))
})

test_that("complete stacked plots avoid intermediate frames for each feature", {
  d <- data.frame(x = 1:12, y = 13:24, z = seq(.25, 3, by = .25),
    g = factor(rep(c("L", "R", NA), 4L), levels = c("R", "L", "unused")))
  draw <- function() con_plot(d, c("z", "x", "y"), "g", type = "box", stack = TRUE)
  expected <- draw()[["data"]]
  fn <- .plt_con_stacked
  environment(fn) <- list2env(list(do.call = function(what, args, ...) {
    if (identical(what, base::rbind) && length(args) == 3L && "feature" %in% names(args[[1L]]))
      stop("bound complete stacked features as separate frames")
    base::do.call(what, args, ...)
  }), parent = environment(fn))
  local_mocked_bindings(.plt_con_stacked = fn, .package = "UtilsR")
  expect_identical(draw()[["data"]], expected)
})

test_that("continuous dot count order keeps already sorted group rows", {
  d <- data.frame(x = factor(rep(c("a", "a", "b", "b"), 2L)),
    v = rep(c(1, 3), each = 4L), row.names = paste0("n", 1:8))
  fn <- .con_dot_counts
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (!missing(i) && is.data.frame(x) &&
        identical(deparse(substitute(i)), "do.call(order, rev(order_keys))") &&
        identical(i, seq_len(nrow(x))))
      stop("copied a dot count table already in key order")
    if (missing(i)) return(base::"["(x, , ...))
    base::"["(x, i, ...)
  }), parent = environment(fn))
  for (rows in list(1:8, c(1:2, 5:6, 3:4, 7:8))) {
    expect_identical(fn(d[rows, ], c("x", "v")), .con_dot_counts(d[rows, ], c("x", "v")))
  }
})

test_that("bar intervals keep a split list with no empty partitions", {
  x <- c(2, 6, 4, 2, 6, 4)
  g <- ordered(rep(c("b", "a"), each = 3L))
  fn <- .con_bar_range
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (is.list(x) && is.logical(i) && all(i)) stop("sliced a list of wholly observed groups")
    base::"["(x, i, ...)
  }), parent = environment(fn))
  expect_identical(fn(x, g), c(0, 6))
  levels(g) <- c("a", "b", "unused")
  expect_identical(fn(x, g), c(0, 6))
})

test_that("constant continuous intervals avoid constructing a value-by-value difference mask", {
  x <- rep(4, 40L)
  fn <- .con_mean_sd
  environment(fn) <- list2env(list("!=" = function(e1, e2) {
    if (identical(e1, x)) stop("allocated the zero variance comparison mask")
    base::"!="(e1, e2)
  }), parent = environment(fn))
  expect_identical(fn(x), data.frame(y = 4, ymin = 4, ymax = 4))
  tiny <- c(0, 3e-200, 6e-200)
  expected <- data.frame(y = 3e-200, ymin = 0, ymax = 6e-200)
  expect_equal(fn(tiny) / 1e-200, expected / 1e-200)
})

test_that("shared continuous y limits reuse complete feature rows", {
  values <- c(1.1, 4.2, 2.3, 6.4, 3.2, 7.7)
  d <- data.frame(first = values, second = c(6, 7, 8, NA, 9, 10),
                  grp = rep(c("A", "B"), each = 3L))
  args <- list(data = d, stat.by = c("first", "second"), group.by = "grp",
               same.y.lims = TRUE, type = "bar")
  fn <- plt_con
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(x, values) && is.logical(i)) stop("sliced a complete shared feature")
    base::"["(x, i, ...)
  }), parent = environment(fn))
  out <- suppressMessages(do.call(fn, args))
  expected <- suppressMessages(do.call(plt_con, args))
  expect_identical(ggplot2::layer_data(out[[1L]]), ggplot2::layer_data(expected[[1L]]))
  expect_identical(ggplot2::layer_data(out[[2L]]), ggplot2::layer_data(expected[[2L]]))
})

test_that("continuous ANOVA and shared ranges reuse scalar extrema", {
  target <- c(1, 4, 2, 8)
  shared <- .con_shared_range
  anova <- .con_anova_values
  env <- list2env(list(range = function(x, ...) {
    if (identical(x, target)) stop("recomputed the finite range of complete values")
    base::range(x, ...)
  }), parent = environment(anova))
  if (exists(".con_finite_bounds", envir = environment(anova), inherits = FALSE)) {
    finite_bounds <- get(".con_finite_bounds", envir = environment(anova))
    environment(finite_bounds) <- env
    env$.con_finite_bounds <- finite_bounds
    expect_identical(finite_bounds(c(1, Inf, NA_real_, 4, NaN, 8)), c(1, 8))
    expect_identical(suppressWarnings(finite_bounds(numeric())), c(Inf, -Inf))
  }
  environment(anova) <- environment(shared) <- env
  expect_identical(anova(target), target)
  scale <- ggplot2::scale_y_continuous()
  expect_identical(shared(target, NULL, 0L, FALSE)(scale)$data, c(1, 8))
})

test_that("pairwise t tests find complete sample bounds without range dispatch", {
  x <- c(1, 3, 8, 12)
  y <- c(2, 6, 7, 15)
  fn <- .con_pairwise_test
  environment(fn) <- list2env(list(range = function(x, y, ...) {
    if (missing(y)) return(base::range(x, ...))
    if (length(x) == 4L && length(y) == 4L && all(is.finite(c(x, y)))) {
      stop("dispatched range for two complete samples")
    }
    base::range(x, y, ...)
  }), parent = environment(fn))
  pair <- fn("t.test")
  reference <- .con_pairwise_test("t.test")
  expect_identical(pair(x, y), reference(x, y))
  expect_identical(pair(x * 1e200, y * 1e200, paired = TRUE),
                   reference(x * 1e200, y * 1e200, paired = TRUE))
  x[1L] <- NA_real_
  expect_identical(pair(x, y, paired = TRUE), reference(x, y, paired = TRUE))
})

test_that("bar ranges use scalar bounds for complete outcomes", {
  x <- c(2, 6, 4, 2, 6, 4)
  group <- factor(rep(c("b", "a"), each = 3L))
  fn <- .con_bar_range
  env <- list2env(list(range = function(values, ...) {
    if (identical(values, x)) stop("recomputed the finite range of complete bar outcomes")
    base::range(values, ...)
  }), parent = environment(fn))
  finite_bounds <- .con_finite_bounds
  environment(finite_bounds) <- env
  env$.con_finite_bounds <- finite_bounds
  environment(fn) <- env
  expect_identical(fn(x, group), c(0, 6))
  expect_identical(fn(replace(x, 1L, NA_real_), group),
                   .con_bar_range(replace(x, 1L, NA_real_), group))
})

test_that("sparse continuous comparison data uses the existing level tally", {
  g <- factor(rep(c("A", "B", "C"), each = 5L),
    levels = c("C", "B", "A", paste0("unused", 1:2000)))
  x <- c(1:5, 3:7, 4:8)
  f <- .con_comparisons
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(group_levels)) && length(x) > length(g))
      stop("matched every unused comparison group level")
    base::match(x, table, ...)
  }), parent = environment(f))
  pairs <- list(c("A", "B"), c("A", "C"))
  draw <- function(fn) {
    out <- fn(pairs, g, "outcome", x, "t.test")
    list(pairs = unname(as.list(out)), p = lapply(attr(out, ".con_test_cache"), function(e) e$p.value))
  }
  result <- draw(f)
  expect_identical(result$p, draw(.con_comparisons)$p)
  expect_equal(result$p[[1L]], stats::t.test(x[1:5], x[6:10])$p.value)
})

test_that("complete pairwise ANOVA outcomes skip the distinct-value scan", {
  gen <- .con_pairwise_test
  environment(gen) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(dat[["value"]]))) stop("collected distinct pairwise ANOVA outcomes")
    base::unique(x, ...)
  }), parent = environment(gen))
  f <- gen("anova")
  expect_identical(f(c(1, 3, 4), c(2, 5, 9)), .con_pairwise_test("anova")(c(1, 3, 4), c(2, 5, 9)))
  expect_error(f(rep(2, 4), rep(2, 4)), "constant")
  expect_identical(f(c(1e200, 2e200, 4e200), c(5e200, 7e200, 8e200)),
                   .con_pairwise_test("anova")(c(1e200, 2e200, 4e200), c(5e200, 7e200, 8e200)))
})

test_that("plain complete comparison groups skip missing row selection", {
  g <- rep(c("A", "B"), each = 6L)
  y <- c(1:6, 4:9)
  f <- .con_comparisons
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(groups)) && is.logical(i) && length(i) == length(g) && all(i))
      stop("sliced a complete continuous comparison group")
    base::"["(x, i, ...)
  }), parent = environment(f))
  draw <- function(fn) attr(fn(list(c("A", "B")), g, "score", y, "t.test"), ".con_test_cache")[[1L]]$p.value
  expect_identical(draw(f), draw(.con_comparisons))
  g[2L] <- NA_character_
  expect_identical(draw(f), draw(.con_comparisons))
})

test_that("single key continuous dot counts keep their counted order", {
  groups <- data.frame(x = c("b", "a", "b", NA, NA, "c"))
  fn <- .con_dot_counts
  environment(fn) <- list2env(list(do.call = function(what, args, ...) {
    if (identical(what, order)) stop("regrouped a single dot count key")
    base::do.call(what, args, ...)
  }), parent = environment(fn))
  expect_identical(fn(groups, "x"), .con_dot_counts(groups, "x"))
  expect_identical(fn(groups[FALSE, , drop = FALSE], "x"), .con_dot_counts(groups[FALSE, , drop = FALSE], "x"))
})

test_that("pooled continuous bar groups use an existing grouping code", {
  d <- data.frame(g = factor(rep(c("a", "b"), each = 6L)), x = 1:12, y = 21:32)
  fn <- plt_con
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(data[[group.by]])) &&
        identical(substitute(table), quote(unique(data[[group.by]]))))
      stop("rematched group levels while pooling bar ranges")
    base::match(x, table, ...)
  }), parent = environment(fn))
  run <- function(f) f(d, stat.by = c("x", "y"), group.by = "g", type = "bar",
    same.y.lims = TRUE, combine = FALSE)
  expect_identical(lapply(run(fn), function(p) p$data),
    lapply(run(plt_con), function(p) p$data))
})

test_that("extreme continuous spreads rescale from scalar extrema", {
  x <- c(-1e155, -5e154, 1e155, 3e154)
  fn <- .con_mean_sd
  environment(fn) <- list2env(list(abs = function(x) {
    if (identical(substitute(x), quote(shifted))) stop("allocated absolute values for extreme continuous spreads")
    base::abs(x)
  }), parent = environment(fn))
  expect_identical(fn(x), .con_mean_sd(x))
  expect_identical(fn(c(-1e-177, 2e-177, 3e-177)), .con_mean_sd(c(-1e-177, 2e-177, 3e-177)))
})

test_that("continuous bounds handle missing gaps without filtering all values", {
  x <- c(NA_real_, 1.1, 4.3, NaN, 2.2, 8.6)
  fn <- .con_finite_bounds
  environment(fn) <- list2env(list(range = function(value, ...) {
    if (identical(value, x)) stop("filtered a continuous range with missing values and no infinities")
    base::range(value, ...)
  }), parent = environment(fn))
  expect_identical(fn(x), c(1.1, 8.6))
  expect_identical(fn(c(x, Inf, -Inf)), c(1.1, 8.6))
  expect_identical(suppressWarnings(fn(rep(NA_real_, 4L))), c(Inf, -Inf))
})

test_that("ordinary continuous bar groups skip rematching their partition keys", {
  values <- c(0, 2, 1, 4, 8, 12, 11, 12)
  fn <- .con_bar_range
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(groups))) stop("rematched ordinary continuous group labels")
    base::match(x, table, ...)
  }), parent = environment(fn))
  for (g in list(rep(c("b", "a", NA, "a"), 2), rep(c(0, 1, NA_real_, NaN), 2),
                 rep(c(FALSE, TRUE, FALSE, NA), 2))) {
    expect_identical(fn(values, g), .con_bar_range(values, g))
  }
})

test_that("shared bar ranges avoid finiteness flags for full transformed columns", {
  x <- seq(1.5, 8, length.out = 15L)
  groups <- rep(letters[1:3], each = 5L)
  fn <- .con_shared_range
  environment(fn) <- list2env(list(is.finite = function(value) {
    if (identical(value, x)) stop("allocated finiteness flags for a full transformed bar range")
    base::is.finite(value)
  }), parent = environment(fn))
  run <- function(f, values) f(values, groups, 0L, FALSE)(ggplot2::scale_y_continuous())
  expect_identical(run(fn, x), run(.con_shared_range, x))
  x2 <- replace(x, 7L, Inf)
  expect_identical(run(fn, x2), run(.con_shared_range, x2))
})

test_that("ordinary continuous panel limits skip unchanged coordinate cloning", {
  d <- data.frame(x = seq_len(8L), y = c(2, 8, 3, 6, 4, 7, 9, 11))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  draw <- function(p, coord) ggplot2::ggplot_build(p + coord)$layout$panel_params[[1L]][c("x.range", "y.range")]
  ref <- draw(p, ggplot2::coord_cartesian(ylim = c(1, 12)))
  coord <- .con_coord(FALSE, limits = c(1, 12), automatic = c(FALSE, FALSE))
  original <- ggplot2::ggproto
  local_mocked_bindings(ggproto = function(.Class = NULL, .inherit = NULL, ...) {
    settings <- list(...)
    if (inherits(.inherit, "CoordCartesian") && identical(names(settings), "limits"))
      stop("cloned an unchanged coordinate for continuous panel setup")
    original(.Class, .inherit, ...)
  }, .package = "ggplot2")
  expect_identical(draw(p, coord), ref)
})

test_that("one dimensional dot counts reuse the vector keys", {
  d <- data.frame(bin = c(9, 1, 9, 2, 1))
  group <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x) {
    if (is.data.frame(x) && identical(names(x), "bin")) stop("hashed a frame for one dot-count key")
    group(x)
  }, .package = "vctrs")
  expect_identical(.con_dot_counts(d, "bin"), data.frame(bin = c(9, 1, 2), n = c(2L, 2L, 1L)))
})

test_that("single ordinary factor bar range avoids splitting observations", {
  y <- c(1, 40, 60, 90, 120)
  g <- ordered(rep("one", length(y)))
  fn <- .con_bar_range
  environment(fn) <- list2env(list(split = function(x, f, ...) {
    if (identical(f, g)) stop("split a single continuous bar group")
    base::split(x, f, ...)
  }), parent = environment(fn))
  bounds <- range(c(0, y, mean(y) + c(-1, 1) * stats::sd(y)))
  expect_identical(fn(y, g), bounds)
  expect_identical(fn(y, replace(g, 2L, NA)), .con_bar_range(y, replace(g, 2L, NA)))
})

test_that("complete pairwise comparisons retain their existing list", {
  f <- .con_comparisons
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(test_cache)) && is.logical(i) && all(i))
      stop("sliced the fully usable comparison cache")
    base::"["(x, i, ...)
  }), parent = environment(f))
  g <- factor(rep(letters[1:3], each = 7))
  y <- c(1:7, 3:9, 4:10)
  pairs <- list(c("a", "b"), c("b", "c"))
  v <- f(pairs, g, "response", y, "t.test")
  cache <- attr(v, ".con_test_cache")
  expect_length(cache, 2L)
  expect_equal(cache[[1L]]$p.value, stats::t.test(y[g == "a"], y[g == "b"])$p.value)
  expect_warning(part <- f(c(pairs, list(c("a", "absent"))), g, "response", y, "t.test"),
                 "unavailable groups")
  expect_length(attr(part, ".con_test_cache"), 2L)
})

test_that("stacked violins reuse rows when all strata are estimable", {
  d <- data.frame(x = 1:14, y = 21:34, g = rep(c("left", "right"), 7L))
  f <- .plt_con_stacked
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (is.data.frame(x) && identical(substitute(x), quote(dat_long)) &&
        identical(substitute(i), quote(keep)) && all(i))
      stop("copied all complete stacked violin rows")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  local_mocked_bindings(.plt_con_stacked = f, .package = "UtilsR")
  p <- con_plot(d, c("x", "y"), "g", type = "violin", stack = TRUE)
  expect_equal(nrow(p$layers[[1L]]$data), nrow(d) * 2L)
})

test_that("extreme paired tests reuse finite difference limits", {
  f <- .con_pairwise_test
  environment(f) <- list2env(list(is.finite = function(x) {
    if (identical(substitute(x), quote(difference)) && !is.object(x))
      stop("built finite flags for extreme paired differences")
    base::is.finite(x)
  }), parent = environment(f))
  x <- c(9, 8, 7, 9, 8) * 1e200
  y <- c(4, 5, 3, 4, 5) * 1e200
  expected <- stats::t.test((x - y) / 1e200, rep(0, 5L), paired = TRUE)
  actual <- f("t.test")(x, y, paired = TRUE)
  expect_equal(actual$p.value, expected$p.value)
})

test_that("matching dot size limits skip the plot restoration", {
  d <- data.frame(x = 1:3, y = 4:6, n = 2:4)
  p <- ggplot2::ggplot() + ggplot2::geom_point(ggplot2::aes(x, y, size = n), data = d) +
    ggplot2::scale_size_area(limits = c(2L, 4L))
  plots <- list(left = p, right = p)
  f <- .con_dot_scales
  environment(f) <- list2env(list(.from_plot_list = function(...) stop("restored already harmonized dot plots")),
                             parent = environment(f))
  expect_identical(f(plots), plots)
})

test_that("continuous dot counts take one representative for one key", {
  fn <- .con_dot_counts
  environment(fn) <- list2env(list(duplicated = function(x, ...) {
    if (identical(substitute(x), quote(ids)) && attr(x, "n") == 1L)
      stop("built duplicate flags for one dot bin")
    base::duplicated(x, ...)
  }), parent = environment(fn))
  d <- data.frame(bin = rep(12, 3000L))
  expect_identical(fn(d, "bin"), data.frame(bin = 12, n = 3000L))
  expect_identical(fn(rbind(d, data.frame(bin = -1)), "bin"), data.frame(bin = c(12, -1), n = c(3000L, 1L)))
})

test_that("large comparison P-values skip cutoff-vector selection", {
  fn <- .con_signif_mapping
  environment(fn) <- list2env(list(">" = function(e1, e2) {
    if (identical(substitute(e1), quote(mapping)) && e2 >= max(e1, na.rm = TRUE)) stop("unnecessary > in .con_signif_mapping")
    base::`>`(e1, e2)
  }), parent = environment(fn))
  label <- fn(c("*" = .05, "***" = .001, "**" = .01))
  expect_identical(label(.05), "NS.")
  expect_identical(label(.04), "*")
  expect_identical(label(.001), "**")
  expect_identical(label(NA_real_), NA_character_)
})

test_that("one populated continuous dot cell skips a multi-key permutation", {
  fn <- .con_dot_counts
  environment(fn) <- list2env(list("lapply" = function(X, FUN, ...) {
    if (identical(substitute(X), quote(counts[by])) && nrow(X) == 1L) stop("unnecessary lapply in .con_dot_counts")
    base::lapply(X, FUN, ...)
  }), parent = environment(fn))
  d <- data.frame(g = rep("high", 9L), bin = rep(1, 9L))
  expect_identical(fn(d, names(d)), data.frame(g = "high", bin = 1, n = 9L))
  d$g[1L] <- "low"
  expect_identical(fn(d, names(d)), .con_dot_counts(d, names(d)))
})

test_that("free continuous facet scales resolve all feature names together", {
  fn <- .con_facet_scales
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (length(x) == 1L && identical(substitute(table), quote(layout$SCALE_Y)))
      stop("looked up a single facet scale against the whole layout")
    base::match(x, table, ...)
  }), parent = environment(fn))
  d <- data.frame(x = rep(1:3, 2L), y = 1:6, feature = rep(c("A", "B"), each = 3L))
  layout <- ggplot2::facet_wrap(ggplot2::vars(feature), scales = "free_y")
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  limits <- list(A = c(0, 5), B = c(0, 10))
  build <- ggplot2::ggplot_build(p + fn(layout, limits))
  expect_identical(lapply(build$layout$panel_scales_y, function(scale) scale$limits), limits |> unname())
})

test_that("one ordinary continuous-bar group skips splitting", {
  fn <- .con_bar_range
  environment(fn) <- list2env(list("split" = function(x, f, ...) {
    if (length(x) > 1L && length(unique(f)) == 1L) stop("unnecessary split in .con_bar_range")
    base::split(x, f, ...)
  }), parent = environment(fn))
  x <- rep(c(1, 3, 2, 4), 100L)
  expect_identical(fn(x, rep("one", length(x))), .con_bar_range(x, rep("one", length(x))))
  expect_identical(fn(x, rep(NA_character_, length(x))), .con_bar_range(x, rep(NA_character_, length(x))))
  expect_identical(fn(x, rep(c("a", "b"), length.out = length(x))),
                   .con_bar_range(x, rep(c("a", "b"), length.out = length(x))))
})

test_that("ordinary text groups supply their existing labels to pairwise validation", {
  fn <- .con_comparisons
  environment(fn) <- list2env(list("as.character" = function(x, ...) {
    if (identical(substitute(x), quote(groups)) && is.character(x)) stop("unnecessary as.character in .con_comparisons")
    base::as.character(x, ...)
  }), parent = environment(fn))
  groups <- rep(c("a", "b"), each = 6L)
  x <- c(1:6, 8:13)
  out <- fn(list(c("a", "b")), groups, "value", x, "t.test")
  expect_identical(out[[1L]], c("a", "b"))
  expect_length(out, 1L)
})

test_that("continuous Welch comparisons recover from nonfinite degrees of freedom", {
  x <- c(1, 2, 4)
  y <- c(3, 5, 8)
  ref <- stats::t.test(x, y, mu = -0.5, alternative = "less")
  test <- .con_pairwise_test("t.test")
  for (scale in c(1e-100, 1e-81, 1e100)) {
    got <- test(x * scale, y * scale, mu = -0.5 * scale, alternative = "less")
    expect_true(is.finite(got$p.value))
    expect_equal(got[c("p.value", "parameter", "statistic")], ref[c("p.value", "parameter", "statistic")])
    expect_equal(got$estimate / scale, ref$estimate)
    expect_equal(got$conf.int / scale, ref$conf.int)
  }
  d <- data.frame(g = rep(c("a", "b"), each = 3L), value = c(x, y) * 1e100)
  p <- plt_con(d, stat.by = "value", group.by = "g", type = "box",
    comparisons = list(c("a", "b")), pairwise_method = "t.test")
  layers <- ggplot2::ggplot_build(p)$data
  expect_true(any(vapply(layers, function(layer) "annotation" %in% names(layer) && nrow(layer) > 0L, logical(1))))
})

test_that("unnamed significance cutoffs have no labels to evaluate", {
  fn <- .con_signif_mapping
  environment(fn) <- list2env(list("which.min" = function(x) {
    if (is.null(names(x))) stop("unexpected which.min in .con_signif_mapping")
    base::which.min(x)
  }), parent = environment(fn))
  cuts <- c(0.05, 0.01, NA_real_)
  labels <- fn(cuts)
  expect_identical(vapply(c(0.003, 0.05, NA, Inf), labels, ""), c("NS.", "NS.", NA, NA))
  names(cuts) <- c("*", "**", "?")
  expect_identical(vapply(c(0.003, 0.01, 0.05), fn(cuts), ""), c("**", "*", "NS."))
})

test_that("paired integer comparisons promote differences beyond the integer range", {
  x <- c(2000000000L, 1800000000L, 1700000000L, NA_integer_)
  y <- -c(1900000000L, 1700000000L, 1400000000L, 100L)
  pair <- .con_pairwise_test("t.test")
  expect_no_warning(actual <- pair(x, y, paired = TRUE))
  expected <- stats::t.test(as.double(x), as.double(y), paired = TRUE)
  expect_equal(actual[c("p.value", "statistic", "estimate")],
               expected[c("p.value", "statistic", "estimate")])
  expect_equal(pair(1:4, c(1L, 3L, 6L, 8L), paired = TRUE)$p.value,
               pair(as.double(1:4), c(1, 3, 6, 8), paired = TRUE)$p.value)
})

test_that("cached continuous tests use the number of unique sample references", {
  fn <- .con_cached_test
  environment(fn) <- list2env(list("duplicated" = function(x, ..., nmax = NA_integer_) {
    if (identical(substitute(x), quote(reference_ids)) && length(x) > 50L && !identical(nmax, attr(x, "n"))) stop("unexpected duplicated in .con_cached_test")
    base::duplicated(x, ..., nmax = nmax)
  }), parent = environment(fn))
  sample <- function(x) list2env(list(value = x), parent = emptyenv())
  x <- sample(c(1, 2, 3)); y <- sample(c(2, 4, 6)); z <- sample(c(2, 3, 5))
  cache <- rep(list(list(x = x, y = y, p.value = .02, warnings = character()),
                    list(x = x, y = z, p.value = .5, warnings = character())), 80L)
  calc <- fn(stats::wilcox.test, list(), cache)
  expect_identical(calc(x$value, y$value)$p.value, .02)
  expect_identical(calc(x$value, z$value)$p.value, .5)
})

test_that("ordinary continuous quantile limits keep NA removal conditional", {
  quantile <- stats::quantile
  d <- data.frame(g = rep(c("a", "b"), each = 20L), x = 1:40, y = seq(2, 80, by = 2))
  want <- quantile(c(d$x, d$y), c(.1, .9))
  local_mocked_bindings(quantile = function(x, ..., na.rm = FALSE) {
    if (!is.object(x) && !anyNA(x) && na.rm && ...length() && identical(...elt(1), c(.1, .9)))
      stop("filtered complete continuous quantile data")
    quantile(x, ..., na.rm = na.rm)
  }, .package = "stats")
  p <- plt_con(d, stat.by = c("x", "y"), group.by = "g", type = "box",
    stack = TRUE, y.min = "q10", y.max = "q90", same.y.lims = TRUE)
  expect_equal(unname(p$coordinates$limits$y), unname(want))
  expect_equal(.resolve_y_limit("q50", c(1, 2, NA), "max"), c("50%" = 1.5))
})

test_that("complete single continuous features bypass an observation mask", {
  fn <- .plt_con_single
  environment(fn) <- list2env(list("is.finite" = function(x) {
    if (identical(substitute(x), quote(dat[["value"]])) && length(x) > 100L && all(base::is.finite(x))) stop("unexpected is.finite in .plt_con_single")
    base::is.finite(x)
  }), parent = environment(fn))
  local_mocked_bindings(.plt_con_single = fn, .package = "UtilsR")
  d <- data.frame(x = seq_len(120L), g = rep(c("a", "b"), each = 60L))
  p <- plt_con(d, "x", "g", type = "box")
  expect_identical(sort(p$data$value), seq_len(120L))
  d$x[1L] <- NA_integer_
  q <- suppressMessages(plt_con(d, "x", "g", type = "box"))
  expect_equal(sort(q$data$value), 2:120)
})

test_that("extreme spread calculations use finite extrema instead of checking every row", {
  fn <- .con_mean_sd
  environment(fn) <- list2env(list("is.finite" = function(x) {
    if (identical(substitute(x), quote(x)) && length(x) >= 100L && all(base::is.finite(x))) stop("unexpected is.finite in .con_mean_sd")
    base::is.finite(x)
  }), parent = environment(fn))
  x <- rep(c(-9e250, 2e250, 6e250), 80L)
  expect_equal(fn(x), .con_mean_sd(x))
  expect_equal(fn(x * 0), .con_mean_sd(x * 0))
  expect_equal(suppressWarnings(fn(c(x, Inf))), suppressWarnings(.con_mean_sd(c(x, Inf))))
})

test_that("ordinary constant bar samples reuse their zero spread", {
  fn <- .con_mean_sd
  environment(fn) <- list2env(list("min" = function(..., na.rm = FALSE) {
    value <- list(...)[[1L]]
    if (identical(value, seq_len(900L))) stop("scanned the range for a nonconstant sample")
    base::min(..., na.rm = na.rm)
  }), parent = environment(fn))
  x <- rep(16, 900L)
  sd <- stats::sd
  local_mocked_bindings(sd = function(x, ...) {
    if (length(x) == 900L && all(x == 16)) stop("computed spread for a constant continuous sample")
    sd(x, ...)
  }, .package = "stats")
  expect_identical(fn(x), data.frame(y = 16, ymin = 16, ymax = 16))
  expect_equal(fn(seq_len(900L)), .con_mean_sd(seq_len(900L)))
  expect_equal(fn(c(1, 3, 5)), data.frame(y = 3, ymin = 1, ymax = 5))
  expect_identical(fn(3)$ymax, NaN)
})

test_that("continuous bar ranges avoid constructing a frame per interval", {
  fn <- .con_mean_sd
  environment(fn) <- list2env(list(data.frame = function(...) stop("constructed an interval frame")),
                              parent = environment(fn))
  local_mocked_bindings(.con_mean_sd = fn, .package = "UtilsR")
  x <- c(1, 3, 7, 7, 12)
  g <- factor(c("a", "a", "b", "b", "c"), levels = c("b", "a", "c", "unused"))
  expect_equal(.con_bar_range(x, g), c(0, 12))
  expect_equal(.con_bar_range(c(-9, 3), factor(rep("a", 2))), c(-3 - sqrt(72), 3 + (sqrt(72) - 6)))
})

test_that("singleton continuous bar strata do not split values for empty SD intervals", {
  fn <- .con_bar_range
  environment(fn) <- list2env(list(split = function(...) {
    stop("split values into singleton bar intervals")
  }), parent = environment(fn))
  groups <- factor(c("a", NA, "c", "d", "e"), levels = c(letters[1:6], "unused"))
  expect_identical(fn(c(-4, 2, NA, 9, Inf), groups), c(-4, 9))
  expect_identical(fn(c(NA_real_, Inf), factor(c("a", "b"))), c(0, 0))
})

test_that("continuous dot bins use contiguous nonempty feature blocks", {
  d <- data.frame(a = c(NA, 1, 1, 3, 4), b = c(Inf, 10, 20, 20, NA),
                  group = factor(c("g", "h", "h", "g", "g")))
  fn <- .plt_con_stacked
  environment(fn) <- list2env(list(split = function(x, f, ...) {
    if (identical(substitute(x), quote(seq_along(bins)))) stop("split dot row addresses")
    base::split(x, f, ...)
  }), parent = environment(fn))
  plt <- plt_con
  environment(plt) <- list2env(list(.plt_con_stacked = fn), parent = environment(plt))
  ref <- suppressMessages(plt_con(d, c("a", "b"), "group", type = "dot", stack = TRUE))
  out <- suppressMessages(plt(d, c("a", "b"), "group", type = "dot", stack = TRUE))
  expect_identical(out$data, ref$data)
  expect_identical(out$layers[[1L]]$data, ref$layers[[1L]]$data)
})

test_that("Rescale small paired differences hidden by large equal values", {
  test <- getFromNamespace(".con_pairwise_test", "UtilsR")("t.test")
  x <- c(1, 1e-200, 2e-200, 4e-200, NA)
  y <- c(1, 0, 0, 0, 1)
  observed <- test(x, y, paired = TRUE, alternative = "greater", mu = 5e-201)
  reference <- stats::t.test(c(0, 1, 2, 4), mu = 0.5, alternative = "greater")
  expect_equal(observed$p.value, reference$p.value)
  expect_equal(unname(observed$estimate / 1e-200), unname(reference$estimate))
  expect_equal(observed$stderr / 1e-200, reference$stderr)
  expect_error(test(x, y, paired = TRUE, mu = numeric()), "mu")
})

test_that("Retry pooled tests before sum of squares overflows", {
  test <- getFromNamespace(".con_pairwise_test", "UtilsR")("t.test")
  x <- c(-1, -.9, .1, .9, 1)
  y <- c(-.9, -.8, .3, .8, .9)
  reference <- stats::t.test(x, y, var.equal = TRUE, mu = 0.1)
  observed <- test(x * 1e154, y * 1e154, var.equal = TRUE, mu = 1e153)
  expect_equal(observed$p.value, reference$p.value)
  expect_equal(as.numeric(observed$conf.int / 1e154), as.numeric(reference$conf.int))
})

test_that("Split ordinary grouped comparison values directly", {
  groups <- factor(rep(c("z", NA, "a", "b"), 15L), levels = c("a", "unused", "z", "b"))
  values <- setNames(seq_along(groups), paste0("row", seq_along(groups)))
  pairs <- list(c("b", "a"), c("z", "b"))
  fn <- .con_comparisons
  environment(fn) <- list2env(list(split = function(x, ...) {
    if (identical(substitute(x), quote(seq_along(groups)))) stop("allocated pairwise row indices")
    base::split(x, ...)
  }), parent = environment(fn))
  run <- function(f) vapply(attr(f(pairs, groups, "value", values, "t.test"),
    ".con_test_cache"), function(x) x$p.value, numeric(1L))
  expect_identical(run(fn), run(.con_comparisons))
})

test_that("Keep only the range for entirely singleton continuous bar groups", {
  x <- c(30, -50, NA, 4, Inf)
  groups <- c(5L, 3L, 1L, 4L, 2L)
  range <- .con_bar_range
  environment(range) <- list2env(list(.con_mean_sd = function(...) {
    stop("estimated spread for singleton groups")
  }), parent = environment(range))
  expect_identical(range(x, groups), c(-50, 30))
})

test_that("Use the observed value for constant continuous summaries", {
  f <- .con_mean_sd
  environment(f) <- list2env(list(mean = function(x, ...) {
    if (length(x) == 2500L && min(x) == max(x)) stop("computed the mean of a constant sample")
    base::mean(x, ...)
  }), parent = environment(f))
  expect_identical(f(rep.int(18L, 2500L)), data.frame(y = 18, ymin = 18, ymax = 18))
  expect_identical(f(rep.int(-0, 2500L)), .con_mean_sd(rep.int(-0, 2500L)))
  expect_identical(f(c(3, Inf, 3)), suppressWarnings(.con_mean_sd(c(3, Inf, 3))))
})

test_that("Reuse the two references in a single cached pairwise test", {
  x <- list2env(list(value = c(1, 2, 3)), parent = emptyenv())
  y <- list2env(list(value = c(2, 4, 7)), parent = emptyenv())
  fallback <- function(...) stop("cache missed the supplied pair")
  local_mocked_bindings(vec_group_id = function(...) stop("hashed the single cached pair"),
                         .package = "vctrs")
  for (other in list(y, x)) {
    cache <- list(list(x = x, y = other, p.value = 0.125, warnings = character()))
    test <- .con_cached_test(fallback, list(), cache)
    expect_identical(test(x$value, other$value)$p.value, 0.125)
  }
})

test_that("Group continuous dot counts without complete constant factor keys", {
  d <- data.frame(g = factor(rep("all", 120L)), f = ordered(rep("feature", 120L)),
                  bin = rep(c(2, 1, 3), 40L))
  before <- .con_dot_counts(d, names(d))
  original <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && nrow(x) == 120L && ncol(x) == 3L)
      stop("hashed constant factors in each continuous dot row")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(.con_dot_counts(d, names(d)), before)
  expect_identical(before$n, rep.int(40L, 3L))
})

test_that("Skip collecting shared continuous values when both limits are explicit", {
  d <- data.frame(g = rep(c("a", "b"), each = 20L), x = 1:40, y = 41:80)
  f <- plt_con
  environment(f) <- list2env(list(unlist = function(x, ...) {
    if (identical(substitute(x), quote(finite_values)))
      stop("collected the range despite having two explicit limits")
    base::unlist(x, ...)
  }), parent = environment(f))
  run <- function(fun) suppressMessages(fun(d, stat.by = c("x", "y"), group.by = "g",
    type = "box", same.y.lims = TRUE, y.min = 0, y.max = 85, combine = FALSE))
  actual <- run(f)
  expected <- run(plt_con)
  expect_identical(lapply(actual, function(p) p$coordinates$limits),
                   lapply(expected, function(p) p$coordinates$limits))
})

test_that("Compute the two requested continuous quantile limits together", {
  d <- data.frame(g = rep(c("a", "b"), each = 20L), x = 1:40, y = 41:80)
  run <- function(shared) {
    p <- suppressMessages(plt_con(d, stat.by = c("x", "y"), group.by = "g", type = "box",
      y.min = "q10", y.max = "q90", same.y.lims = shared, combine = FALSE))
    lapply(p, function(plot) plot$coordinates$limits)
  }
  expected <- lapply(c(FALSE, TRUE), run)
  quantile <- stats::quantile
  local_mocked_bindings(quantile = function(x, probs, ...) {
    if (length(probs) == 1L && length(x) >= 40L)
      stop("computed only one of two requested continuous quantiles")
    quantile(x, probs, ...)
  }, .package = "stats")
  expect_identical(lapply(c(FALSE, TRUE), run), expected)
})

test_that("Continuous boundary quantiles use numeric extrema", {
  values <- rep(c(4, -1, 4.7, .7), 3100L)
  testthat::local_mocked_bindings(
    quantile = function(...) stop("sorted for endpoint-only quantiles"), .package = "stats")
  expect_identical(.con_quantile_limits(values, c("q100", "q0", "q0")),
                   c("100%" = 4.7, "0%" = -1, "0%" = -1))
})

test_that("Constant continuous-dot strata reuse the row count", {
  data <- data.frame(a = factor(rep.int("A", 4096L)),
                     b = ordered(rep.int("B", 4096L)), row.names = paste0("row", seq_len(4096L)))
  testthat::local_mocked_bindings(
    vec_group_id = function(...) stop("hashed rows in a single dot stratum"), .package = "vctrs")
  counts <- .con_dot_counts(data, c("a", "b"))
  expect_identical(counts, data.frame(a = factor("A"), b = ordered("B"), n = 4096L))
})

test_that("Unpaired plot tests retain variation around a large offset", {
  test <- .con_pairwise_test("t.test")
  offset <- 2^52
  x <- c(0, 1, 2, 2, 1)
  y <- c(1, 2, 3, 4, 3)
  for (pooled in c(FALSE, TRUE)) {
    reference <- stats::t.test(x, y, var.equal = pooled, mu = .2)
    actual <- test(offset + x, offset + y, var.equal = pooled, mu = .2)
    expect_equal(actual$p.value, reference$p.value, tolerance = 1e-12)
    expect_equal(actual$conf.int, reference$conf.int, tolerance = 1e-12)
    expect_identical(actual$estimate, reference$estimate + offset)
  }
})

test_that("Stable continuous error bars reuse measured extrema", {
  summarize <- .con_mean_sd
  environment(summarize) <- list2env(list(min = function(x, ...) {
    if (identical(substitute(x), quote(shifted))) stop("rescanned shifted continuous deviations")
    base::min(x, ...)
  }), parent = environment(summarize))
  scaled <- seq_len(2048L) / 2048
  expected <- stats::sd(scaled)
  for (magnitude in c(1e-200, 1e200)) {
    result <- summarize(scaled * magnitude)
    expect_equal((result$ymax - result$ymin) / (2 * magnitude), expected)
  }
})

test_that("Sorted singleton numeric bar groups use the data range", {
  testthat::local_mocked_bindings(vec_group_id = function(...) stop("hashed singleton continuous bar groups"),
                                 .package = "vctrs")
  expect_identical(.con_bar_range(c(-2, 6, NA_real_, Inf), 1:4), c(-2, 6))
  expect_identical(.con_bar_range(rev(1:2200) / 100, 1:2200), c(0, 22))
})

test_that("With one varying dot key, the count order needs no extra pass", {
  d <- data.frame(group = factor("A"), ybin = rep(c(3, 1, 2, 3), 1500L))
  f <- .con_dot_counts
  environment(f) <- list2env(list(order = function(...) stop("sorted one varying dot key again")),
                             parent = environment(f))
  expect_identical(f(d, names(d)), .con_dot_counts(d, names(d)))
  expect_identical(f(d, names(d))$ybin, c(3, 1, 2))
  expect_identical(f(d, names(d))$n, c(3000L, 1500L, 1500L))
  g <- ordered(c(NA, "ordinary", NA, "later"), levels = c("ordinary", "later", NA), exclude = NULL)
  is.na(g)[3L] <- TRUE
  coded <- data.frame(group = factor("A"), g = g)
  expect_identical(as.integer(.con_dot_counts(coded, names(coded))$g),
                   c(3L, NA_integer_, 1L, 2L))
})

test_that("Constant numeric dot bins reuse their known common count", {
  d <- data.frame(group = factor("A"), ybin = rep.int(3.5, 2000L))
  original <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.numeric(x) && length(x) == nrow(d)) stop("hashed constant numeric dot bins")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(.con_dot_counts(d, names(d)), data.frame(group = factor("A"), ybin = 3.5, n = 2000L))
})

test_that("Extreme t tests preserve the units of every reported quantity", {
  x <- c(1, 1.1, 1.4, 1.45, 1.5)
  y <- c(1.3, 1.2, 1.65, 1.7, 1.9)
  test <- .con_pairwise_test("t.test")
  for (paired in c(FALSE, TRUE)) {
    expected <- stats::t.test(x, y, paired = paired, mu = 0.04)
    for (unit in c(1e-205, 1e202)) {
      actual <- test(x * unit, y * unit, paired = paired, mu = 0.04 * unit)
      expect_equal(actual$p.value, expected$p.value)
      expect_equal(actual$estimate / unit, expected$estimate)
      expect_equal(actual$stderr / unit, expected$stderr)
      expect_equal(actual$null.value / unit, expected$null.value)
      expect_equal(actual$conf.int / unit, expected$conf.int)
    }
  }
})

test_that("Unused factor levels do not turn a fixed dot-count key into a grouping frame", {
  d <- data.frame(group = ordered("used", levels = c("before", "used", "after")),
                  bin = rep(c(0.1, .3, .2), 900L))
  expected <- .con_dot_counts(d, names(d))
  group <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && identical(names(x), names(d))) stop("grouped full fixed factor dot keys")
    group(x, ...)
  }, .package = "vctrs")
  expect_identical(.con_dot_counts(d, names(d)), expected)
})

test_that("Ordered singleton text groups can use the range without encoding keys", {
  v <- seq(-5, 7, length.out = 1800L)
  g <- sprintf("patient%04d", seq_along(v))
  original <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(x, g)) stop("encoded ordered singleton bar labels")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(.con_bar_range(v, g), c(-5, 7))
})

test_that("One observed error-bar group ignores its unused declared levels", {
  v <- rep(c(1, 2, 8, 5), 600L)
  g <- ordered(rep("used", length(v)), levels = c("lower", "used", "higher"))
  f <- .con_bar_range
  environment(f) <- list2env(list(split = function(...) stop("split one observed bar group")),
                             parent = environment(f))
  expect_identical(f(v, g), .con_bar_range(v, g))
  expect_equal(f(v, g)[2L], max(v, mean(v) + stats::sd(v)))
})

test_that("Partially observed stacked features keep their flattened original row IDs", {
  d <- data.frame(x = c(1L, NA_integer_, 3:16), y = cos(1:16), z = (1:16) / 3,
                  g = factor(rep(c("A", "B"), 8L), c("B", "unused", "A")))
  d$z[5L] <- Inf
  draw <- function() con_plot(d, c("x", "y", "z"), "g", type = "box", stack = TRUE)$data
  want <- draw()
  fn <- .plt_con_stacked
  environment(fn) <- list2env(list(do.call = function(what, args, ...) {
    if (identical(what, base::rbind) && length(args) == 3L && "feature" %in% names(args[[1L]]))
      stop("bound partially observed feature frames")
    base::do.call(what, args, ...)
  }), parent = environment(fn))
  local_mocked_bindings(.plt_con_stacked = fn, .package = "UtilsR")
  expect_identical(draw(), want)
  expect_absent <- setdiff(as.character(seq_len(48L)), row.names(want))
  expect_identical(expect_absent, c("2", "37"))
})

test_that("Ordered stacked group columns retain their data and scale order", {
  d <- data.frame(x = 1:14, y = seq(4, 17) / 2,
                  g = ordered(rep(c("last", "first"), 7L), c("first", "unused", "last")))
  run <- function() con_plot(d, c("x", "y"), "g", type = "box", stack = TRUE)$data
  want <- run()
  fn <- .plt_con_stacked
  environment(fn) <- list2env(list(do.call = function(what, args, ...) {
    if (identical(what, base::rbind) && length(args) == 2L && "feature" %in% names(args[[1L]]))
      stop("bound ordinary ordered feature frames")
    base::do.call(what, args, ...)
  }), parent = environment(fn))
  local_mocked_bindings(.plt_con_stacked = fn, .package = "UtilsR")
  expect_identical(run(), want)
})

test_that("Repeated native time categories format their complete dictionary once", {
  times <- as.POSIXct("2024-01-01", tz = "UTC") + c(0, .125, 1, NA_real_)
  f <- plt_con
  environment(f) <- list2env(list(as.character = function(x, ...) {
    if (identical(substitute(x), quote(value)) && inherits(x, c("Date", "POSIXt")) &&
        length(x) >= 1024L) stop("formatted every repeated native time group")
    base::as.character(x, ...)
  }), parent = environment(f))
  run <- function(fn, d) suppressMessages(fn(d, "x", "g", type = "box", combine = FALSE))[[1L]]$data
  for (g in list(times, as.POSIXlt(times), as.Date("2024-01-01") + c(0, .5, 1, NA))) {
    d <- data.frame(x = seq_len(1200L))
    d$g <- rep(g, 300L)
    want <- run(plt_con, d)
    expect_identical(run(f, d), want)
    expect_identical(nlevels(want$group.by), 3L)
  }
})

test_that("A numeric grouping dictionary is reused when labels do not collide", {
  d <- data.frame(x = seq_len(1200L), g = rep(c(8.25, -7.5, NA_real_, 0.125), 300L))
  f <- plt_con
  reads <- 0L
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(value)) && length(x) >= 1024L) {
      reads <<- reads + 1L
      if (reads > 1L) stop("rebuilt the checked numeric category dictionary")
    }
    base::unique(x, ...)
  }), parent = environment(f))
  run <- function(fn) suppressMessages(fn(d, "x", "g", type = "box", combine = FALSE))[[1L]]$data
  expect_identical(run(f), run(plt_con))
  expect_identical(reads, 1L)
})

test_that("Trained discrete axis coordinates preserve bar ranges without a second dictionary", {
  d <- data.frame(g = rep(c("A", "B"), each = 3L), val = c(1.7, .4, 2.1, 7.5, 3.1, 10))
  p <- ggplot2::ggplot(d, ggplot2::aes(g, val)) + ggplot2::geom_point()
  groups <- ggplot2::ggplot_build(p)$data[[1L]]$x
  want <- range(c(0, d$val, mean(d$val[4:6]) + c(-1, 1) * stats::sd(d$val[4:6])))
  f <- .con_bar_range
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(groups)) && inherits(x, "mapped_discrete"))
      stop("rematched trained discrete bar coordinates")
    base::unique(x, ...)
  }), parent = environment(f))
  expect_equal(f(d$val, groups), want)
  expect_identical(f(d$val, groups), .con_bar_range(d$val, groups))
})

test_that("Strictly ordered numeric dot-count keys use unit counts directly", {
  n <- 1200L
  d <- data.frame(g = factor(rep("A", n)), ybin = seq_len(n) / 20)
  want <- d
  want$n <- rep.int(1L, n)
  local_mocked_bindings(vec_group_id = function(...) stop("hashed unique ordered dot counts"),
                        .package = "vctrs")
  expect_identical(.con_dot_counts(d["ybin"], "ybin"), want[c("ybin", "n")])
  expect_identical(.con_dot_counts(d, names(d)), want)
})

test_that("Constancy of a native numeric bar group avoids grouping all rows", {
  x <- rep(c(-10, -1, 16, NA_real_, Inf), 240L)
  g <- rep.int(42, length(x))
  want <- .con_bar_range(x, g)
  local_mocked_bindings(vec_group_id = function(...) stop("hashed a constant numeric bar group"),
                        .package = "vctrs")
  expect_identical(.con_bar_range(x, g), want)
})

test_that("One complete dot interval uses one centre without binning rows", {
  x <- seq(-.5, 1, length.out = 1400L)
  f <- .con_dot_bins
  environment(f) <- list2env(list(.bincode = function(...) stop("binned observations in one dot interval")),
                             parent = environment(f))
  expect_identical(f(x, c(-.5, 1)), rep.int(.25, length(x)))
  fallback <- c(x, NA_real_, 2)
  expect_identical(.con_dot_bins(fallback, c(-.5, 1)), c(rep.int(.25, length(x)), NA_real_, NA_real_))
})

test_that("Constant continuous groups preserve the quantile labels without sorting rows", {
  v <- rep.int(-3.25, 1400L)
  probs <- c("q25", "q75", "q8")
  want <- stats::quantile(v, c(.25, .75, .08))
  signed_zero <- rep(c(-0, 0), length.out = length(v))
  expect_true(identical(.con_quantile_limits(signed_zero, probs),
                        stats::quantile(signed_zero, c(.25, .75, .08)), num.eq = FALSE))
  original <- stats::quantile
  local_mocked_bindings(quantile = function(x, ...) {
    if (length(x) == length(v)) stop("passed constant values through full quantiles")
    original(x, ...)
  }, .package = "stats")
  expect_identical(.con_quantile_limits(v, probs), want)
})

test_that("Validated comparison lists can be reused completely", {
  g <- factor(rep(c("a", "b", "c"), each = 12L))
  y <- seq_len(length(g)) / 2
  pairs <- list(c("a", "b"), c("b", "c"))
  f <- .con_comparisons
  environment(f) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(keep)) && all(x)) stop("reselected all valid comparisons")
    base::which(x, ...)
  }), parent = environment(f))
  run <- function(fn) attr(fn(pairs, g, "y", y, "t.test"), ".con_test_cache")
  values <- function(fn) vapply(run(fn), function(x) x$p.value, numeric(1L))
  expect_identical(values(f), values(.con_comparisons))
})

test_that("One-sided facet quantiles follow reciprocal axes", {
  d <- data.frame(x = 1:10, z = seq(10, 100, 10), g = rep(c("A", "B"), each = 5L))
  for (flip in c(FALSE, TRUE)) {
    p <- plt_con(d, c("x", "z"), "g", type = "box", stack = TRUE,
                 flip = flip, combine = FALSE, y.min = "q10")[[1L]]
    q <- suppressMessages(p + ggplot2::scale_y_continuous(
      transform = "reciprocal", expand = c(0, 0)))
    panels <- ggplot2::ggplot_build(q)$layout$panel_params
    axis <- if (flip) "x.range" else "y.range"
    for (i in 1:2) {
      x <- d[[c("x", "z")[i]]]
      expect_equal(panels[[i]][[axis]], c(1 / max(x), 1 / unname(stats::quantile(x, .1))))
    }
  }
})

test_that("A long constant numeric dot key is counted without group identifiers", {
  d <- data.frame(value = rep.int(2.5, 1800L), row.names = paste0("r", 1:1800))
  count <- vctrs::vec_group_id
  testthat::local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.double(x) && length(x) == 1800L) stop("grouped a constant numeric dot key")
    count(x, ...)
  }, .package = "vctrs")
  expect_identical(.con_dot_counts(d, "value"), data.frame(value = 2.5, n = 1800L))
})

test_that("One uniform text bar group retains the continuous range", {
  x <- rep(c(-5, 2, 16, NA_real_), 360L)
  g <- rep.int("same group", length(x))
  expected <- .con_bar_range(x, g)
  ids <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.character(x) && length(x) == length(g)) stop("grouped a uniform bar label")
    ids(x, ...)
  }, .package = "vctrs")
  expect_identical(.con_bar_range(x, g), expected)
})

test_that("Distinct decreasing dot positions keep their original group order", {
  n <- 1500L
  d <- data.frame(group = ordered(rep.int("A", n)), bin = seq(n, 1L) / 8)
  expected <- d
  expected$n <- rep.int(1L, n)
  local_mocked_bindings(vec_group_id = function(...) stop("hashed decreasing distinct dots"),
                        .package = "vctrs")
  expect_identical(.con_dot_counts(d, names(d)), expected)
})

test_that("Ordered continuous zoom limits retain exact type-seven quantiles", {
  values <- sort(rep(c(-11.75, seq(-.1, 23, length.out = 680L), 27), each = 2L))
  limits <- c("q10", "q19", "q50", "q77", "q91")
  expected <- stats::quantile(values, c(.1, .19, .5, .77, .91))
  actual <- stats::quantile
  local_mocked_bindings(quantile = function(x, ...) {
    if (length(x) == length(values)) stop("partially sorted an ordered continuous quantile column")
    actual(x, ...)
  }, .package = "stats")
  expect_identical(.con_quantile_limits(values, limits), expected)
})

test_that("Logical dot groups keep observed order and complete row counts", {
  n <- 1500L
  d <- data.frame(g = rep(c(TRUE, TRUE, FALSE), n / 3L))
  expected <- .con_dot_counts(d, "g")
  id <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.logical(x) && length(x) == n) stop("grouped complete logical dot rows")
    id(x, ...)
  }, .package = "vctrs")
  expect_identical(.con_dot_counts(d, "g"), expected)
  expect_identical(expected, data.frame(g = c(TRUE, FALSE), n = c(1000L, 500L)))
  d$g[] <- FALSE
  expect_identical(.con_dot_counts(d, "g"), data.frame(g = FALSE, n = n))
})

test_that("Continuous comparison caches skip samples of different lengths", {
  samples <- lapply(20:60, function(n) as.double(seq_len(n)))
  refs <- lapply(samples, function(x) list2env(list(value = x), parent = emptyenv()))
  cache <- lapply(seq_along(refs)[-1L], function(i) {
    list(x = refs[[i]], y = refs[[1L]], p.value = i / 100, warnings = character())
  })
  f <- .con_cached_test
  environment(f) <- list2env(list(identical = function(x, y, ...) {
    if (is.double(x) && is.double(y) && length(x) != length(y))
      stop("compared cached samples with unequal lengths")
    base::identical(x, y, ...)
  }), parent = environment(f))
  fallback <- function(...) list(p.value = .95)
  test <- f(fallback, list(), cache)
  expect_identical(test(samples[[20L]], samples[[1L]])$p.value, .2)
  expect_identical(test(samples[[20L]] + 1, samples[[1L]])$p.value, .95)
})

test_that("Decreasing repeated dot keys retain observed order and exact counts", {
  d <- data.frame(v = rep(c(12.5, .75, -1, -3.25), c(400L, 515L, 650L, 400L)))
  expected <- data.frame(v = c(12.5, .75, -1, -3.25), n = c(400L, 515L, 650L, 400L))
  groups <- structure(list(cbind(rep(1:3, each = 530L), rep(2:4, each = 530L))),
                       names = "g", row.names = seq_len(1590L), class = "data.frame")
  result <- .con_dot_counts(groups, "g")
  expect_identical(result$n, rep(530L, 3L))
  expect_identical(unname(result$g), unname(groups$g[c(1L, 531L, 1061L), , drop = FALSE]))
  local_mocked_bindings(vec_group_id = function(...) stop("hashed decreasing dot strata"),
                        .package = "vctrs")
  expect_identical(.con_dot_counts(d, "v"), expected)
})

test_that("Consecutive text dot strata retain missing labels and first positions", {
  d <- data.frame(g = factor("A"), text = rep(c("z", NA, "", "\u00e9"), c(604L, 300L, 340L, 1291L)))
  expected <- d[c(1L, 605L, 905L, 1245L), ]
  expected$n <- c(604L, 300L, 340L, 1291L)
  rownames(expected) <- NULL
  local_mocked_bindings(vec_group_id = function(...) stop("hashed consecutive text dot strata"),
                        .package = "vctrs")
  expect_identical(.con_dot_counts(d, names(d)), expected)
})

test_that("Large continuous comparison caches locate candidate sample lengths directly", {
  samples <- lapply(20:60, function(n) as.double(seq_len(n)))
  refs <- lapply(samples, function(x) list2env(list(value = x), parent = emptyenv()))
  cache <- lapply(seq_along(refs)[-1L], function(i) {
    list(x = refs[[i]], y = refs[[1L]], p.value = i / 100, warnings = character())
  })
  callback <- .con_cached_test(function(...) list(p.value = .96), list(), cache)
  scope <- environment(callback)
  scope[["which"]] <- function(...) stop("scanned all cached sample lengths")
  expect_identical(callback(samples[[20L]], samples[[1L]])$p.value, .2)
  expect_identical(callback(samples[[20L]] + 1, samples[[1L]])$p.value, .96)
  expect_identical(callback(numeric(), samples[[1L]])$p.value, .96)
})

test_that("Missing double endpoint quantiles use finite observed extrema", {
  x <- rep(c(2.3, NA_real_, -8.55, 9.6, 3.1), 320L)
  want <- stats::quantile(x, c(1, 0, 1), na.rm = TRUE)
  stats_quant <- stats::quantile
  local_mocked_bindings(quantile = function(x, ...) {
    if (is.double(x) && length(x) > 1024L) stop("sorted the double quantile endpoints")
    stats_quant(x, ...)
  }, .package = "stats")
  expect_identical(.con_quantile_limits(x, c("q100", "q0", "q100")), want)
})

test_that("Bounded integer continuous quantiles ignore missing observations", {
  values <- rep(c(-12L, NA_integer_, -41L, -1L, 14L, -2L, NA_integer_), 800L)
  limits <- c("q0", "q12", "q33", "q70", "q95", "q100")
  expected <- stats::quantile(values, c(0, .12, .33, .7, .95, 1), na.rm = TRUE)
  local_mocked_bindings(quantile = function(...) stop("sorted all bounded missing integer quantiles"),
                        .package = "stats")
  expect_identical(.con_quantile_limits(values, limits), expected)
})

test_that("Continuous dots bin repeated runs without scanning every interval lookup", {
  x <- rep(c(-2, -.7, 0, 1.5, NA, 3), c(420L, 449L, 194L, 370L, 69L, 876L))
  breaks <- c(-2, -1, 0, 1.5, 2, 3)
  fn <- .con_dot_bins
  environment(fn) <- list2env(list(.bincode = function(x, ...) {
    if (length(x) >= 1024L) stop("binned all repeated continuous dot values")
    base::.bincode(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(x, breaks), .con_dot_bins(x, breaks))
  expect_identical(unique(fn(x, breaks)), c(-1.5, -.5, .75, NA, 2.5)[c(1, 2, 3, 4, 5)])
})

test_that("Continuous bar ranges retain ordered groups with missing scores", {
  g <- rep(c(20L, 4L, -9L), c(625L, 609L, 411L))
  x <- rep(c(.7, -18.6, 3, NA, 41), length.out = length(g))
  want <- .con_bar_range(x, g)
  local_mocked_bindings(vec_group_id = function(...) stop("hashed ordered bar interval groups"),
                        .package = "vctrs")
  expect_identical(.con_bar_range(x, g), want)
})

test_that("Ordered dot time strata preserve first observation order and classes", {
  raw <- rep(c(651.5, 17.25, -2), c(600L, 480L, 380L))
  vals <- list(as.Date(rev(raw), origin = "1970-01-01"),
               as.difftime(raw, units = "hours"),
               structure(raw, class = c("POSIXct", "POSIXt"), tzone = "Asia/Tokyo"))
  run <- function(x) .con_dot_counts(data.frame(value = x), "value")
  want <- lapply(vals, run)
  group <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (inherits(x, c("Date", "POSIXct", "difftime")) && length(x) == length(raw))
      stop("hashed all ordered continuous dot strata")
    group(x, ...)
  }, .package = "vctrs")
  expect_identical(lapply(vals, run), want)
})

test_that("Fixed text and logical columns need no per-row grouping for continuous dots", {
  n <- 1650L
  d <- data.frame(group = "same", active = TRUE, value = rep(c(-3.5, 7, -2), each = 550L))
  draw <- function() .con_dot_counts(d, names(d))
  expected <- draw()
  group <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && nrow(x) == n) stop("hashed the fixed dot keys on every row")
    group(x, ...)
  }, .package = "vctrs")
  expect_identical(draw(), expected)
})

test_that("Complete compact factor dot keys retain counted panel ordering", {
  d <- data.frame(left = factor(rep(c("z", "a", "b", "z", "a"), 360L),
                                levels = c("a", "unused", "z", "b")),
                  right = ordered(rep(c("lo", "high", "mid"), 600L), levels = c("lo", "mid", "high")))
  draw <- function() .con_dot_counts(d, names(d))
  want <- draw()
  group <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && nrow(x) == nrow(d)) stop("hashed every paired factor dot key")
    group(x, ...)
  }, .package = "vctrs")
  expect_identical(draw(), want)
})

test_that("ANOVA probabilities are invariant to large common offsets", {
  a <- c(0, .25, .50, .625)
  b <- c(.75, 1, 1.25, 1.50)
  test <- .con_pairwise_test("anova")
  for (offset in c(1e15, -1e15, 1e16)) {
    x <- offset + a
    y <- offset + b
    expected <- test(x - offset, y - offset)$p.value
    expect_equal(test(x, y)$p.value, expected, tolerance = 1e-12)
  }
})

test_that("Endpoint quantiles preserve the native sign of tied zero values", {
  for (x in list(c(0, -0), c(-0, 0), c(0, -0, 1), c(-1, 0, -0))) {
    expected <- stats::quantile(x, c(0, 1))
    got <- .con_quantile_limits(x, c("q0", "q100"))
    expect_true(identical(got, expected, num.eq = FALSE))
  }
})

test_that("Stacked ordered continuous limits avoid sorting the original values", {
  d <- data.frame(a = seq_len(1120L), b = 8000 + seq_len(1120L),
                  g = factor(rep(c("A", "B"), each = 560L)))
  draw <- function(same) {
    p <- plt_con(d, c("a", "b"), "g", type = "box", stack = TRUE, same.y.lims = same,
                 y.min = "q25", y.max = "q75")
    lapply(ggplot2::ggplot_build(p)$layout$panel_params, `[[`, "y.range")
  }
  want <- lapply(c(FALSE, TRUE), draw)
  q <- stats::quantile
  local_mocked_bindings(quantile = function(x, probs, ...) {
    if (length(x) >= nrow(d) && identical(as.numeric(probs), c(.25, .75)))
      stop("sorted the whole stacked quantile input")
    q(x, probs, ...)
  }, .package = "stats")
  expect_identical(lapply(c(FALSE, TRUE), draw), want)
})

test_that("Ordered factor bar intervals include the same values without a full split", {
  group <- ordered(rep(c("B", "A", "Z"), c(400L, 550L, 350L)),
                   levels = c("Z", "unused", "A", "B"))
  vals <- sin(seq_along(group)) * 4
  vals[seq.int(10L, length(vals), by = 19L)] <- NA_real_
  f <- .con_bar_range
  environment(f) <- list2env(list(split = function(x, f, ...) {
    if (identical(substitute(x), quote(values))) stop("split all ordered factor bar observations")
    base::split(x, f, ...)
  }), parent = environment(f))
  expect_identical(f(vals, group), .con_bar_range(vals, group))
})

test_that("Contiguous factor dot strata retain first occurrence and original levels", {
  d <- data.frame(group = ordered(rep(c("C", "A", "B"), c(510L, 600L, 350L)),
                                   levels = c("A", "unused", "B", "C")))
  draw <- function() .con_dot_counts(d, "group")
  want <- draw()
  original <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(x, d$group)) stop("hashed the entire consecutive dot factor")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(draw(), want)
})

test_that("Logical bar strata keep exact observed means and interval limits", {
  groups <- rep(c(TRUE, FALSE, FALSE), 500L)
  values <- cos(seq_along(groups)) * 2 + 10
  values[100L] <- NA_real_
  draw <- function(g) .con_bar_range(values, g)
  want <- lapply(list(groups, rep(TRUE, length(groups))), draw)
  codes <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.logical(x) && length(x) == length(groups)) stop("hashed a complete logical bar group")
    codes(x, ...)
  }, .package = "vctrs")
  expect_identical(lapply(list(groups, rep(TRUE, length(groups))), draw), want)
})

test_that("Distinct ordered calendar dot strata need no run vector", {
  skip_if_not("vec_run_sizes" %in% getNamespaceExports("vctrs"))
  data <- list(
    data.frame(day = as.Date(seq_len(1800L), origin = "2000-01-01")),
    data.frame(day = as.POSIXct(rev(seq_len(1800L)), origin = "2000-01-01", tz = "UTC"))
  )
  expected <- lapply(data, .con_dot_counts, by = "day")
  sizes <- getExportedValue("vctrs", "vec_run_sizes")
  local_mocked_bindings(vec_run_sizes = function(x, ...) {
    if (length(x) == 1800L) stop("allocated runs for distinct calendar dot strata")
    sizes(x, ...)
  }, .package = "vctrs")
  expect_identical(lapply(data, .con_dot_counts, by = "day"), expected)
})

test_that("Constant calendar dot columns do not join the stratum dictionary", {
  n <- 1500L
  d <- data.frame(day = rep(as.Date("2020-01-01"), n),
                  region = rep(c("west", "east", "south"), 500L))
  expected <- .con_dot_counts(d, c("day", "region"))
  lookup <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && nrow(x) == n && "day" %in% names(x)) stop("hashed a constant calendar dot column")
    lookup(x, ...)
  }, .package = "vctrs")
  expect_identical(.con_dot_counts(d, c("day", "region")), expected)
})

test_that("Missing logical dot strata keep their first observed order", {
  data <- list(data.frame(value = rep(c(NA, TRUE, FALSE, FALSE), 400L)),
               data.frame(value = rep(NA, 1600L)),
               data.frame(value = rep(c(FALSE, NA, FALSE), 500L)))
  expected <- lapply(data, .con_dot_counts, by = "value")
  lookup <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.logical(x) && length(x) >= 1024L && anyNA(x)) stop("hashed a missing logical dot stratum")
    lookup(x, ...)
  }, .package = "vctrs")
  expect_identical(lapply(data, .con_dot_counts, by = "value"), expected)
})

test_that("Missing logical bar groups avoid a general dictionary", {
  group <- rep(c(NA, TRUE, FALSE, TRUE, NA), 360L)
  value <- sin(seq_along(group)) + 5
  value[8L] <- NA_real_
  test <- function(groups) .con_bar_range(value, groups)
  inputs <- list(group, rep(NA, length(group)), replace(group, group %in% TRUE, NA))
  expected <- lapply(inputs, test)
  lookup <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.logical(x) && length(x) == length(group) && anyNA(x)) stop("hashed incomplete logical bar groups")
    lookup(x, ...)
  }, .package = "vctrs")
  expect_identical(lapply(inputs, test), expected)
})

test_that("Three complete factor dot keys preserve counts and panel order", {
  keys <- data.frame(x = factor(c("b", "a", "a", "b")),
                     z = ordered(c("q", "p", "q", "p")), g = factor(c("u", "v", "u", "u")))
  d <- keys[rep(seq_len(nrow(keys)), times = c(600L, 450L, 200L, 100L)), ]
  expected <- .con_dot_counts(d, names(d))
  native <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && nrow(x) == nrow(d)) stop("hashed three full factor dot keys")
    native(x, ...)
  }, .package = "vctrs")
  expect_identical(.con_dot_counts(d, names(d)), expected)
  expect_identical(sort(expected$n), c(100L, 200L, 450L, 600L))
})

test_that("Factor and logical dot-count keys retain the original group order", {
  d <- data.frame(x = factor(rep(c("c", "b", "b", "a"), 500L)),
                  valid = rep(c(TRUE, FALSE, TRUE, FALSE), 500L))
  expected <- .con_dot_counts(d, names(d))
  native <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && nrow(x) == nrow(d)) stop("hashed the full logical and factor dots")
    native(x, ...)
  }, .package = "vctrs")
  expect_identical(.con_dot_counts(d, names(d)), expected)
})

test_that("Equivalent large comparison samples look up the cached group once", {
  x <- as.double(seq_len(1600L))
  ref <- list2env(list(value = x), parent = emptyenv())
  cache <- list(list(x = ref, y = ref, p.value = 1, warnings = "cached"))
  callback <- .con_cached_test(function(...) list(p.value = 0.25), list(), cache)
  env <- environment(callback)
  native <- env$find_group
  calls <- 0L
  env$find_group <- function(value) {
    calls <<- calls + 1L
    native(value)
  }
  expect_warning(result <- callback(x, x), "cached")
  expect_identical(result$p.value, 1)
  expect_identical(calls, 1L)
  expect_identical(callback(x, x + 1)$p.value, 0.25)
})

test_that("Native singleton mean-and-SD summaries preserve their centre and bounds", {
  f <- .con_mean_sd
  environment(f) <- list2env(list(mean = function(x, ...) {
    if (length(x) == 1L && !is.object(x)) stop("averaged a singleton continuous observation")
    base::mean(x, ...)
  }), parent = environment(f))
  for (x in list(1L, -0, 5.4, Inf, -Inf, c(named = 8))) {
    expected <- .con_mean_sd(x)
    expect_true(identical(f(x), expected, num.eq = FALSE))
    expect_true(identical(f(x, bounds_only = TRUE), c(expected$ymin, expected$ymax), num.eq = FALSE))
  }
})

test_that("Ordered continuous comparison samples keep their native cached values", {
  skip_if_not_installed("ggpubr")
  groups <- factor(rep(c("A", "B", "C"), each = 1500L))
  values <- seq_along(groups) %% 150L + rep(c(0, 2, 5), each = 1500L)
  pairs <- list(c("A", "B"), c("A", "C"))
  f <- .con_comparisons
  environment(f) <- list2env(list(split = function(x, f, ...) {
    if (identical(substitute(f), quote(group_ids))) stop("split the ordered continuous comparison samples")
    base::split(x, f, ...)
  }), parent = environment(f))
  cached <- attr(f(pairs, groups, "feature", values, "t.test"), ".con_test_cache")
  for (i in seq_along(pairs)) {
    a <- values[groups == pairs[[i]][1L]]
    b <- values[groups == pairs[[i]][2L]]
    expect_identical(cached[[i]]$x$value, as.double(a))
    expect_identical(cached[[i]]$y$value, as.double(b))
    expect_equal(cached[[i]]$p.value, stats::t.test(a, b)$p.value)
  }
})

test_that("Repeated dot count key references keep both columns without regrouping them", {
  n <- 1600L
  keys <- factor(rep(c("b", "a", NA, "c"), n / 4L))
  d <- vctrs::new_data_frame(list(a = keys, b = keys))
  reference <- .con_dot_counts(d, c("a", "b"))
  f <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && identical(names(x), c("a", "b")))
      stop("grouped two references to the same dot key")
    f(x, ...)
  }, .package = "vctrs")
  tally <- .con_dot_counts(d, c("a", "b"))
  expect_identical(tally, reference)
})

test_that("Continuous limits reuse their existing transformation inverse", {
  scale <- ggplot2::scale_y_log10()
  resolved <- scale$get_transformation()
  calls <- 0L
  scale$get_transformation <- function(self) {
    direct <- any(vapply(sys.calls(), function(call) {
      is.call(call) && identical(call[[1L]], quote(scale_y$get_transformation))
    }, logical(1L)))
    if (direct) calls <<- calls + 1L
    if (calls > 1L) stop("resolved the same continuous coordinate transform again")
    resolved
  }
  shared <- function(scale) list(data = c(0, 1), limits = c(0, 1))
  coord <- .con_coord(FALSE, c(1, 10), c(FALSE, TRUE), shared)
  x <- ggplot2::scale_x_continuous()
  x$train(1:2)
  scale$train(log10(1:10))
  params <- coord$setup_panel_params(x, scale)
  expect_true(all(is.finite(params$y.range)))
  expect_identical(calls, 1L)
})

test_that("Sequential free-y scales use their existing feature positions", {
  base <- ggplot2::ggproto(NULL, ggplot2::FacetWrap,
    init_scales = function(layout, x_scale, y_scale, params) {
      list(y = lapply(seq_len(nrow(layout)), function(i) y_scale$clone()))
    })
  fn <- .con_facet_scales
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(table), quote(layout$SCALE_Y)))
      stop("matched sequential continuous facet positions")
    base::match(x, table, ...)
  }), parent = environment(fn))
  layout <- data.frame(SCALE_Y = 1:3, feature = factor(c("a", "b", "c")))
  ranges <- list(a = c(0, 1), b = c(2, 4), c = c(0, 8))
  scales <- fn(base, ranges)$init_scales(layout, NULL, ggplot2::scale_y_continuous(), list())$y
  expect_identical(lapply(scales, function(scale) scale$limits), unname(ranges))
})

test_that("Ordered singleton bar groups need no duplicate search", {
  groups <- structure(seq_len(1500L), levels = paste0("s", seq_len(1500L)), class = "factor")
  values <- seq_len(1500L) / 8
  fn <- .con_bar_range
  environment(fn) <- list2env(list(anyDuplicated = function(x, ...) {
    if (identical(substitute(x), quote(groups))) stop("hashed ordered singleton bar groups")
    base::anyDuplicated(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(values, groups), .con_bar_range(values, groups))
  expect_identical(fn(values, groups), c(0, max(values)))
})

test_that("Compact whole-number double zooms use exact counted quantiles", {
  x <- rep(c(1, 3, 7, 2, NA_real_, 4, 8, 7), 700L)
  bounds <- c("q15", "q51", "q82")
  quantile <- stats::quantile
  local_mocked_bindings(quantile = function(x, ...) {
    if (is.double(x) && length(x) == 5600L && all(x == trunc(x), na.rm = TRUE))
      stop("sorted every compact whole double")
    quantile(x, ...)
  }, .package = "stats")
  expect_identical(.con_quantile_limits(x, bounds),
                   quantile(x, c(.15, .51, .82), na.rm = TRUE))
  expect_identical(.con_quantile_limits(-x, bounds),
                   quantile(-x, c(.15, .51, .82), na.rm = TRUE))
  x[4L] <- 1.625
  expect_identical(.con_quantile_limits(x, bounds),
                   quantile(x, c(.15, .51, .82), na.rm = TRUE))
})

test_that("Ordered continuous dot values use the same right-closed bin intervals", {
  x <- rep(seq.int(-2000L, 2000L), each = 4L)
  breaks <- c(-2000, -1500, -2, 0, 2, 1500, 2000)
  expected <- .con_dot_bins(x, breaks)
  fn <- .con_dot_bins
  environment(fn) <- list2env(list(.bincode = function(x, ...) {
    if (length(x) >= 1000L) stop("binned every sorted dot value")
    base::.bincode(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(x, breaks), expected)
  base_reply <- fn(x[1:30], c(-2000, -1994, -1990))
  expect_identical(base_reply, .con_dot_bins(x[1:30], c(-2000, -1994, -1990)))
})

test_that("Large repeated comparison lists use one lookup for test group positions", {
  skip_if_not_installed("ggpubr")
  groups <- factor(rep(c("B", "A", "C"), each = 6L))
  value <- rep(1:6, 3L) + rep(c(0L, 3L, 10L), each = 6L)
  pairs <- rep(list(c("A", "B"), c("C", "A"), c("B", "C")), 16L)
  fn <- .con_comparisons
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(pair))) stop("looked up cached comparison positions separately")
    base::match(x, table, ...)
  }), parent = environment(fn))
  out <- fn(pairs, groups, "value", value, "t.test")
  cache <- attr(out, ".con_test_cache")
  expect_identical(unname(lapply(cache, function(entry) as.integer(entry$x$value))),
                   lapply(pairs, function(pair) value[groups == pair[[1L]]]))
  expect_identical(out, structure(pairs, .con_test_cache = cache))
  expect_equal(length(cache), 48L)
})

test_that("Dense continuous comparison caches use indexed tests and preserve duplicate order", {
  groups <- lapply(1:6, function(i) list2env(list(value = rep.int(as.double(i), i)),
                                            parent = emptyenv()))
  entry <- function(x, y, p, warnings = character()) {
    list(x = groups[[x]], y = groups[[y]], p.value = p, warnings = warnings)
  }
  grid <- expand.grid(x = 1:6, y = 1:6)
  cache <- Map(entry, grid$x, grid$y, seq_len(nrow(grid)) / 100)
  cache <- c(cache, list(entry(2L, 3L, .79, "cached warning")))
  fallback <- function(x, y, ...) list(p.value = .95)
  test <- .con_cached_test(fallback, list(), cache)
  expect_type(environment(test)$index, "list")
  expect_identical(test(groups[[6]]$value, groups[[1]]$value)$p.value, .06)
  expect_warning(out <- test(groups[[2]]$value, groups[[3]]$value), "cached warning")
  expect_identical(out$p.value, .79)
  expect_identical(test(groups[[1]]$value, groups[[2]]$value, extra = TRUE)$p.value, .95)
})

test_that("Ordered distinct character dot keys retain every observation without grouping", {
  d <- data.frame(key = sprintf("key%05d", seq_len(1600L)))
  original <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (length(x) == 1600L || (is.data.frame(x) && nrow(x) == 1600L))
      stop("grouped the complete unique character dot keys")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(.con_dot_counts(d, "key"), transform(d, n = 1L))
})

test_that("Constant continuous bar ranges retain the baseline without partitioning values", {
  g <- rep(c("b", "a", NA_character_), 530L)
  f <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (length(x) == length(g)) stop("partitioned a constant continuous bar range")
    f(x, ...)
  }, .package = "vctrs")
  for (val in c(-4, 3.25, 0)) {
    values <- rep.int(val, length(g))
    expect_identical(.con_bar_range(values, g), range(c(0, val)))
  }
})

test_that("Descending dot bins preserve right-closed breaks and repeated boundaries", {
  values <- rep(seq(4, -4, by = -.001), each = 3L)
  breaks <- seq(-4, 4, by = .5)
  expected <- .con_dot_bins(values, breaks)
  f <- .con_dot_bins
  environment(f) <- list2env(list(.bincode = function(x, ...) {
    if (length(x) > 20000L) stop("looked up each descending dot bin")
    base::.bincode(x, ...)
  }), parent = environment(f))
  expect_identical(f(values, breaks), expected)
  expect_identical(expected[1L], 3.75)
  expect_identical(tail(expected, 1L), -3.75)
})

test_that("Repeated dot bins expand coordinates without expanding intermediate bin IDs", {
  blocks <- c(2.5, 3.1, NA_real_, -1.2)
  sizes <- c(2500L, 3000L, 2200L, 3120L)
  x <- rep.int(blocks, sizes)
  breaks <- seq(-2, 4, by = .5)
  f <- .con_dot_bins
  environment(f) <- list2env(list(rep.int = function(x, times) {
    if (is.integer(x) && identical(times, sizes)) stop("allocated a row-sized vector of dot-bin IDs")
    base::rep.int(x, times)
  }), parent = environment(f))
  expected <- rep.int(.con_dot_bins(blocks, breaks), sizes)
  expect_identical(f(x, breaks), expected)
})

test_that("A complete constant factor needs no run dictionary to count dots", {
  d <- data.frame(g = ordered(rep("group", 1300L)))
  expected <- .con_dot_counts(d, "g")
  f <- vctrs::vec_run_sizes
  local_mocked_bindings(vec_run_sizes = function(x, ...) {
    if (is.integer(x) && length(x) == 1300L) stop("built a run for an entirely known factor")
    f(x, ...)
  }, .package = "vctrs")
  expect_identical(.con_dot_counts(d, "g"), expected)
})

test_that("A finite final plotted value avoids scanning an incomplete whole column", {
  f <- .has_finite_plot_values
  environment(f) <- list2env(list(is.finite = function(x) {
    if (length(x) > 1000L) stop("allocated a full finite mask despite a finite endpoint")
    base::is.finite(x)
  }), parent = environment(f))
  expect_true(f(c(rep(NA_real_, 1200L), .5)))
  expect_true(f(c(1, rep(NA_real_, 1200L))))
  expect_true(f(c(NA_real_, Inf, .5, -Inf)))
  expect_false(f(c(NA_real_, Inf, -Inf, NaN)))
})

test_that("Two observed factor groups need no count sweep to prepare comparisons", {
  skip_if_not_installed("ggpubr")
  groups <- factor(rep(c("B", "A"), each = 610L))
  x <- seq_len(length(groups)) / 8
  f <- .con_comparisons
  environment(f) <- list2env(list(.factor_tally = function(...)
    stop("counted factor comparisons with both groups already observed")), parent = environment(f))
  args <- list(list(c("A", "B")), groups, "feature", x, "t.test")
  actual <- do.call(f, args)
  expected <- do.call(.con_comparisons, args)
  expect_identical(unname(actual[[1L]]), expected[[1L]])
  expect_identical(attr(actual, ".con_test_cache")[[1L]]$p.value,
                   attr(expected, ".con_test_cache")[[1L]]$p.value)
})

test_that("Finite bounds handle visible endpoint gaps without a redundant range pass", {
  f <- .con_finite_bounds
  environment(f) <- list2env(list(
    min = function(x, ..., na.rm = FALSE) {
      if (length(x) >= 1024L && !na.rm) stop("scanned native bounds without removing a known NA")
      base::min(x, ..., na.rm = na.rm)
    },
    max = function(x, ..., na.rm = FALSE) {
      if (length(x) >= 1024L && !na.rm) stop("scanned native bounds without removing a known NA")
      base::max(x, ..., na.rm = na.rm)
    }
  ), parent = environment(f))
  for (xs in list(c(NA_integer_, seq_len(1270L)), c(seq_len(1270L) / 8, NA_real_),
                 c(NA_real_, -Inf, seq_len(1270L), Inf))) {
    expect_identical(f(xs), .con_finite_bounds(xs))
  }
})

test_that("Dot scale alignment preserves collections without counted dot layers", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  no_counts <- list(p, p + ggplot2::geom_line())
  expect_no_warning(out <- .con_dot_scales(no_counts))
  expect_identical(out, no_counts)
  points <- data.frame(x = 1:4, y = 1:4, n = c(10, 20, 30, 40))
  counted <- ggplot2::ggplot(points, ggplot2::aes(x, y)) +
    ggplot2::geom_point(data = points, ggplot2::aes(size = n)) + ggplot2::scale_size()
  mixed <- .con_dot_scales(list(p, counted))
  expect_identical(mixed[[1L]], p)
  expect_identical(mixed[[2L]]$scales$get_scales("size")$limits, c(10, 40))
})

test_that("Complete logical dot groups are counted without a missing scan", {
  n <- 1500L
  d <- data.frame(g = rep(c(TRUE, FALSE, FALSE), n / 3L))
  fn <- .con_dot_counts
  environment(fn) <- list2env(list(anyNA = function(x, ...) {
    if (identical(substitute(x), quote(only_key)) && is.logical(x))
      stop("scanned complete logical groups before counting")
    base::anyNA(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(d, "g"), data.frame(g = c(TRUE, FALSE), n = c(500L, 1000L)))
  d$g[[1L]] <- NA
  expect_identical(fn(d, "g"), data.frame(g = c(NA, FALSE, TRUE), n = c(1L, 1000L, 499L)))
})

test_that("A unique ordered zero retains direct quantile evaluation", {
  x <- seq(-5000, 5000, by = 1)
  x[5001L] <- -0
  limits <- c("q15", "q50", "q82")
  probs <- c(0.15, 0.5, 0.82)
  quantile <- stats::quantile
  local_mocked_bindings(quantile = function(values, ...) {
    if (identical(1 / values, 1 / x)) stop("partially sorted values with one stored zero")
    quantile(values, ...)
  }, .package = "stats")
  actual <- .con_quantile_limits(x, limits)
  expected <- quantile(x, probs)
  expect_identical(actual, expected)
  expect_identical(1 / actual, 1 / expected)
  tied <- c(x[1:5001], 0, x[5002:length(x)])
  expect_identical(1 / .con_quantile_limits(tied, limits), 1 / quantile(tied, probs))
})

test_that("Missing first cached group avoids a second comparison lookup", {
  x <- c(1, 2, 3)
  y <- c(4, 5, 6)
  cache <- list(list(x = list(value = x), y = list(value = y), p.value = 0.1, warnings = character()))
  native <- function(x, y, ...) list(p.value = 0.4)
  fn <- .con_cached_test(native, list(), cache)
  expect_identical(fn(x, y)[["p.value"]], 0.1)
  env <- environment(fn)
  find <- env[["find_group"]]
  calls <- 0L
  env[["find_group"]] <- function(value) {
    calls <<- calls + 1L
    find(value)
  }
  expect_identical(fn(x + 10, y)[["p.value"]], 0.4)
  expect_identical(calls, 1L)
})

test_that("Larger significance mappings reuse sorted thresholds and duplicate order", {
  thresholds <- c(lo = .05, hi = .001, tie = .05, big = .1,
                  stats::setNames(seq(.11, .29, by = .01), letters[1:19]), ignored = NA_real_)
  points <- c(NA, -1, 0, .001, .049, .05, .105, .21, .29, .5, Inf)
  expected <- vapply(points, .con_signif_mapping(thresholds), character(1L))
  fn <- .con_signif_mapping
  environment(fn) <- list2env(list(which.min = function(...) stop("searched the entire significance map")),
                             parent = environment(fn))
  expect_identical(vapply(points, fn(thresholds), character(1L)), expected)
  expect_identical(fn(thresholds)(.049), "lo")
  expect_identical(fn(thresholds)(.05), "big")
})

test_that("Constant dot summary keys do not participate in ordering", {
  d <- data.frame(x = rep(c("b", "a"), each = 1200L),
                  y = rep(c("z", "q"), 1200L),
                  label = "fixed")
  expected <- .con_dot_counts(d, c("x", "label", "y"))
  id <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(x, rep.int("fixed", 4L))) stop("ordered a constant dot summary key")
    id(x, ...)
  }, .package = "vctrs")
  expect_identical(.con_dot_counts(d, c("x", "label", "y")), expected)
  expect_identical(expected$label, rep.int("fixed", 4L))
})

test_that("Equal two-value groups use their known zero spread", {
  native <- stats::sd
  local_mocked_bindings(sd = function(x, ...) {
    if (length(x) == 2L && identical(x[[1L]], x[[2L]])) stop("computed SD on an equal pair")
    native(x, ...)
  }, .package = "stats")
  expect_identical(.con_mean_sd(c(3L, 3L)), data.frame(y = 3, ymin = 3, ymax = 3))
  expect_identical(.con_mean_sd(c(-0, 0), bounds_only = TRUE), c(0, 0))
  expect_equal(.con_mean_sd(c(2, 4), bounds_only = TRUE), 3 + c(-1, 1) * native(c(2, 4)))
})

test_that("Descending comparison samples reuse group runs", {
  n <- 4800L
  groups <- factor(rep(c("right", "left"), each = n / 2L), levels = c("left", "right"))
  values <- (seq_len(n) %% 37L) + as.integer(groups)
  pairs <- list(c("left", "right"))
  fn <- .con_comparisons
  environment(fn) <- list2env(list(split = function(x, f, ...) {
    if (identical(x, values)) stop("split every value in descending comparison groups")
    base::split(x, f, ...)
  }), parent = environment(fn))
  expected <- .con_comparisons(pairs, groups, "measurement", values, "t.test")
  result <- fn(pairs, groups, "measurement", values, "t.test")
  get_cache <- function(x) {
    cache <- attr(x, ".con_test_cache")
    if (!is.null(cache)) lapply(cache, function(entry) {
      list(x = entry$x$value, y = entry$y$value, p.value = entry$p.value)
    })
  }
  expect_identical(result[seq_along(result)], expected[seq_along(expected)])
  expect_identical(get_cache(result), get_cache(expected))
})

test_that("Aliased paired comparisons validate the source range once", {
  values <- seq_len(1600L) / 100
  make_test <- .con_pairwise_test
  environment(make_test) <- list2env(list(min = function(..., na.rm = FALSE) {
    args <- list(...)
    if (length(args) == 2L && all(vapply(args, identical, logical(1L), y = values)))
      stop("ranged the same comparison vector twice")
    base::min(..., na.rm = na.rm)
  }), parent = environment(make_test))
  fn <- make_test("t.test")
  expected <- stats::t.test(values, values, paired = TRUE)
  expect_identical(fn(values, values, paired = TRUE)$statistic, expected$statistic)
  expect_identical(fn(values, values + 0.2, paired = FALSE)$p.value,
                   stats::t.test(values, values + 0.2)$p.value)
})

test_that("Direct integer zoom limits retain base quantile storage", {
  values <- seq_len(10001L)
  probs <- c(0, .25, .5, .75, 1)
  expect_identical(.con_quantile_limits(values, c("q0", "q100")), stats::quantile(values, probs[c(1L, 5L)]))
  expect_identical(.con_quantile_limits(values, c("q0", "q25", "q50", "q75", "q100")),
                   stats::quantile(values, probs))
  expect_identical(.con_quantile_limits(rev(values), c("q0", "q25", "q50", "q75", "q100")),
                   stats::quantile(values, probs))
})

test_that("Integer finite presence checks need no row-sized mask", {
  values <- rep.int(NA_integer_, 1800L)
  fn <- .has_finite_plot_values
  environment(fn) <- list2env(list(is.finite = function(x) {
    if (length(x) > 1024L && is.integer(x)) stop("allocated an integer finite-presence mask")
    base::is.finite(x)
  }), parent = environment(fn))
  expect_false(fn(values))
  values[[907L]] <- -.Machine$integer.max
  expect_true(fn(values))
  expect_false(fn(rep(NA_real_, 1500L)))
  expect_true(fn(c(NA_integer_, 0L, NA_integer_)))
})

test_that("Descending singleton bar groups need no duplicate dictionary", {
  n <- 1400L
  groups <- factor(rev(seq_len(n)), levels = seq_len(n))
  y <- as.double(seq_len(n))
  y[[70L]] <- NA_real_
  fn <- .con_bar_range
  environment(fn) <- list2env(list(anyDuplicated = function(x, ...) {
    if (identical(x, groups)) stop("built a dictionary for reverse singleton bar groups")
    base::anyDuplicated(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(y, groups), c(0, n + 0))
  expect_identical(fn(-y, groups), c(-n + 0, 0))
})

test_that("Many plain comparisons share one observed group lookup", {
  groups <- factor(rep(LETTERS[1:8], each = 6L), levels = LETTERS[1:9])
  values <- rep(c(1, 2, 4, 6, 9, 12), 8L) + as.integer(groups)
  pairs <- utils::combn(LETTERS[1:8], 2L, simplify = FALSE)
  f <- .con_comparisons
  environment(f) <- list2env(list("%in%" = function(x, table) {
    if (identical(substitute(x), quote(pair))) stop("looked up an observed group separately for every pair")
    base::"%in%"(x, table)
  }), parent = environment(f))
  run <- function(fn) {
    out <- fn(pairs, groups, "value", values, "t.test")
    list(pairs = as.list(out), p_values = vapply(attr(out, ".con_test_cache"),
      function(entry) entry[["p.value"]], numeric(1L)))
  }
  expected <- run(.con_comparisons)
  result <- run(f)
  expect_identical(unname(as.vector(result[["pairs"]])), unname(as.vector(expected[["pairs"]])))
  expect_identical(result[["p_values"]], expected[["p_values"]])

  groups_with_na <- factor(c(as.character(groups), rep.int(NA_character_, 6L)),
    levels = c(levels(groups), NA_character_), exclude = NULL)
  extended_scores <- c(values, c(10, 11, 13, 15, 18, 21))
  requested <- c(pairs, list(c("A", NA_character_)))
  expect_warning(out <- f(requested, groups_with_na, "value", extended_scores, "t.test"),
    "Skipping 1 comparison with unavailable groups")
  expect_length(out, length(pairs))
  expect_false(any(vapply(out, anyNA, logical(1L))))
})

test_that("More than two aliased dot grouping fields use one numeric key", {
  x <- rep(c(7L, 4L, 8L), 470L)
  d <- vctrs::new_data_frame(list(a = x, b = x, c = x))
  expected <- .con_dot_counts(d, names(d))
  original <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && nrow(x) == nrow(d) && ncol(x) == 3L)
      stop("hashed three reference-identical dot grouping fields")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(.con_dot_counts(d, names(d)), expected)
  expect_identical(expected[["n"]], rep.int(470L, 3L))
})

test_that("Descending dot runs reuse their ordered native numeric vector", {
  d <- data.frame(code = rep(seq.int(500L, 1L), each = 3L))
  f <- .con_dot_counts
  scans <- 0L
  environment(f) <- list2env(list("-" = function(e1, e2) {
    if (missing(e2) && (identical(substitute(e1), quote(only_key)) ||
                        identical(substitute(e1), quote(as.double(only_key)))))
      scans <<- scans + 1L
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  }), parent = environment(f))
  expect_identical(f(d, "code"), .con_dot_counts(d, "code"))
  expect_identical(scans, 1L)
})

test_that("Varying native dot groups skip redundant missing scans", {

  n <- 2400L
  d <- data.frame(group = factor(rep(c("a", "b"), length.out = n)),
                  bin = rep(1:3, length.out = n))
  f <- .con_dot_counts
  environment(f) <- list2env(list(anyNA = function(x, ...) {
    if (identical(substitute(x), quote(codes)) && length(x) == n)
      stop("scanned missingness before comparing dot factor endpoints")
    base::anyNA(x, ...)
  }), parent = environment(f))
  expect_identical(f(d, names(d)), .con_dot_counts(d, names(d)))

})

test_that("Pairwise ANOVA endpoints can establish nonconstant samples", {

  x <- seq_len(1400L)
  y <- x + 5L
  f <- .con_pairwise_test
  environment(f) <- list2env(list(anyNA = function(x, ...) {
    if (identical(substitute(x), quote(values)) && length(x) == 2800L)
      stop("scanned all ANOVA observations before distinguishing their endpoints")
    base::anyNA(x, ...)
  }), parent = environment(f))
  expect_identical(f("anova")(x, y), .con_pairwise_test("anova")(x, y))

})

test_that("Known logical bar groups need no second completeness scan", {
  group <- rep(c(FALSE, TRUE), 650L)
  values <- seq_along(group) / 7
  f <- .con_bar_range
  environment(f) <- list2env(list(all = function(..., na.rm = FALSE) {
    if (identical(substitute(list(...))[[2L]], quote(groups))) stop("performed redundant work")
    base::all(..., na.rm = na.rm)
  }), parent = environment(f))
  expect_identical(f(values, group), .con_bar_range(values, group))
})

test_that("Outlying endpoints bypass the covered dot interval scan", {
  x <- c(-2, rep(c(0, 1), 610L))
  f <- .con_dot_bins
  environment(f) <- list2env(list("min" = function(z, ...) {
    if (identical(substitute(z), quote(values)) && length(z) == length(x)) stop("performed redundant work")
    base::"min"(z, ...)
  }), parent = environment(f))
  expect_identical(f(x, c(-1, 2)), .con_dot_bins(x, c(-1, 2)))
})

test_that("Ordered distinct factor dot keys keep unit counts without hashing", {
  labels <- sprintf("k%04d", seq_len(1300L))
  d <- data.frame(g = factor(labels, levels = labels))
  expected <- .con_dot_counts(d, "g")
  f <- .con_dot_counts
  original <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.factor(x) && identical(x, d$g)) stop("performed redundant work")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(f(d, "g"), expected)
})

test_that("Single missing-aware endpoint quantiles scan only the requested bound", {
  x <- c(seq_len(1350L), NA_integer_, NA_integer_)
  f <- .con_quantile_limits
  environment(f) <- list2env(list(max = function(...) {
    if (identical(substitute(list(...))[[2L]], quote(-Inf))) stop("performed redundant work")
    base::max(...)
  }), parent = environment(f))
  expect_identical(f(x, "q0"), .con_quantile_limits(x, "q0"))
})

test_that("Singleton bar partitions use their observed value without SD work", {
  groups <- factor(rep(seq_len(1100L), c(2L, rep.int(1L, 1099L))))
  values <- seq_along(groups) / 9
  f <- .con_bar_range
  original <- .con_mean_sd
  environment(f) <- list2env(list(.con_mean_sd = function(x, ...) {
    if (length(x) == 1L) stop("performed redundant work")
    original(x, ...)
  }), parent = environment(f))
  expect_identical(f(values, groups), .con_bar_range(values, groups))
})

test_that("Use a trailing missing observation when selecting quantile cleanup", {
  f <- .con_quantile_limits
  environment(f) <- list2env(list("anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(values))) stop("unnecessary anyNA call")
    base::`anyNA`(x, ...)
  }), parent = environment(f))
  x <- c(seq_len(2048L), NA_integer_)
  expect_identical(f(x, c("q25", "q75")), stats::quantile(x, c(.25, .75), na.rm = TRUE))
})

test_that("Count compact integer zoom values with one shifted index vector", {
  f <- .con_quantile_limits
  environment(f) <- list2env(list("+" = function(x, ...) {
    if (identical(substitute(x), quote(integers - as.integer(low)))) stop("unnecessary + call")
    base::`+`(x, ...)
  }), parent = environment(f))
  x <- rep(c(-6L, 0L, 3L, 1L, 10L), 1200L)
  expect_identical(f(x, c("q25", "q75")), stats::quantile(x, c(.25, .75), na.rm = TRUE))
})

test_that("Sample fractional zoom values before allocating integer codes", {
  f <- .con_quantile_limits
  environment(f) <- list2env(list("as.integer" = function(x, ...) {
    if (identical(substitute(x), quote(values))) stop("unnecessary as.integer call")
    base::`as.integer`(x, ...)
  }), parent = environment(f))
  x <- rep(c(1.25, 5, 1, 2.5), 1200L)
  expect_identical(f(x, c("q25", "q75")), stats::quantile(x, c(.25, .75), na.rm = TRUE))
})

test_that("Check dot run density before querying vector helpers", {
  f <- .con_dot_bins
  environment(f) <- list2env(list("getNamespaceExports" = function(...) stop("unnecessary getNamespaceExports call")), parent = environment(f))
  x <- rep(c(1, 2, 3), 800L)
  b <- c(0, 1, 2, 3)
  expect_identical(f(x, b), .con_dot_bins(x, b))
})

test_that("Classify repeated dot bins from the final value in each run", {
  f <- .con_dot_bins
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(cumsum(sizes)))) stop("unnecessary - call")
    base::`-`(x, ...)
  }), parent = environment(f))
  x <- rep(c(2, NA, 1, 3, 0), each = 300L)
  b <- c(0, 1, 2, 3)
  expect_identical(f(x, b), .con_dot_bins(x, b))
})

test_that("Rule out ascending dot scans when endpoints already decrease", {
  f <- .con_dot_bins
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(ordered_values))) stop("unnecessary is.unsorted call")
    base::`is.unsorted`(x, ...)
  }), parent = environment(f))
  x <- c(7, rep(1:3, 3000L), -2)
  b <- c(0, 1, 2, 3)
  expect_identical(f(x, b), .con_dot_bins(x, b))
})

test_that("Compute dot limits directly for native samples", {
  f <- .con_dot_breaks
  environment(f) <- list2env(list("range" = function(...) stop("unnecessary range call")), parent = environment(f))
  x <- rep(c(9, 3, 1), 500L)
  expect_identical(f(x), seq(1, 9, length.out = 15L))
  expect_identical(f(1:1), 1L)
})

test_that("Avoid an extra factor-level check while partitioning sparse bar groups", {
  scans <- 0L
  f <- .con_bar_range
  environment(f) <- list2env(list("anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(levels(groups)))) {
      scans <<- scans + 1L
      if (scans > 1L) stop("unnecessary duplicate lookup")
    }
    base::anyNA(x, ...)
  }), parent = environment(f))
  g <- factor(rep(1:3, 420L), levels = 1:2000)
  x <- seq_along(g)
  expect_identical(f(x, g), .con_bar_range(x, g))
})

test_that("Use the known truth value to check a single logical bar group", {
  f <- .con_bar_range
  environment(f) <- list2env(list("all" = function(x, ...) {
    if (identical(substitute(x), quote(groups))) stop("unnecessary all call")
    base::`all`(x, ...)
  }), parent = environment(f))
  g <- rep(FALSE, 1200L)
  expect_identical(f(seq_along(g), g), .con_bar_range(seq_along(g), g))
})

test_that("Return the observed bar domain when all groups are singletons", {
  f <- .con_bar_range
  environment(f) <- list2env(list("vapply" = function(x, ...) {
    if (identical(substitute(x), quote(partitions))) stop("unnecessary vapply call")
    base::`vapply`(x, ...)
  }), parent = environment(f))
  g <- factor(c("b", "a", NA), levels = c("b", "a"))
  x <- c(-1, 2, 3)
  expect_identical(f(x, g), c(-1, 3))
})

test_that("Skip dot break hashing when every interval is distinct", {
  f <- .con_dot_breaks
  environment(f) <- list2env(list("unique" = function(...) stop("unnecessary unique call")), parent = environment(f))
  expect_identical(f(0:14), 0:14)
  x <- c(1, 1 + .Machine$double.eps)
  expect_identical(.con_dot_breaks(x), x)
})

test_that("Check repeated dot calendar keys before resolving run support", {
  f <- .con_dot_counts
  environment(f) <- list2env(list("getNamespaceExports" = function(...) stop("unnecessary getNamespaceExports call")), parent = environment(f))
  d <- data.frame(day = as.Date("2025-02-01") + 1:1500)
  expect_identical(f(d, names(d)), .con_dot_counts(d, names(d)))
})

test_that("Test text repetition before requesting dot run sizes", {
  f <- .con_dot_counts
  environment(f) <- list2env(list("getNamespaceExports" = function(...) stop("unnecessary getNamespaceExports call")), parent = environment(f))
  d <- data.frame(id = sprintf("k%05d", 1800:1))
  expect_identical(f(d, names(d)), .con_dot_counts(d, names(d)))
})

test_that("Inspect the dot factor level dictionary once for repeated keys", {
  reads <- 0L
  f <- .con_dot_counts
  environment(f) <- list2env(list("anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(levels(only_key)))) {
      reads <<- reads + 1L
      if (reads > 1L) stop("unnecessary anyNA call")
    }
    base::`anyNA`(x, ...)
  }), parent = environment(f))
  d <- data.frame(x = factor(rep(c("left", "right"), 700L)))
  expect_identical(f(d, names(d)), .con_dot_counts(d, names(d)))
})

test_that("Restrict factor dot run lookups to samples with repeated neighbours", {
  f <- .con_dot_counts
  environment(f) <- list2env(list("getNamespaceExports" = function(...) stop("unnecessary getNamespaceExports call")), parent = environment(f))
  d <- data.frame(x = factor(rep(c("a", "b"), 600L)))
  expect_identical(f(d, names(d)), .con_dot_counts(d, names(d)))
})

test_that("Share sampled dot factor codes across validity and duplication checks", {
  reads <- 0L
  f <- .con_dot_counts
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(codes)) && identical(substitute(i), quote(first))) {
      reads <<- reads + 1L
      if (reads > 1L) stop("unnecessary second subset")
    }
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(x = factor(rep(letters[3:1], each = 500L)))
  expect_identical(f(d, names(d)), .con_dot_counts(d, names(d)))
})

test_that("Handle all missing logical dot groups as one observed key", {
  f <- .con_dot_counts
  environment(f) <- list2env(list("order" = function(x, ...) {
    if (identical(substitute(x), quote(at))) stop("unnecessary order call")
    base::`order`(x, ...)
  }), parent = environment(f))
  d <- data.frame(x = rep(NA, 1400L))
  expect_identical(f(d, "x"), data.frame(x = NA, n = 1400L))
})

test_that("Use a single lookup for early mixed logical dot representatives", {
  f <- .con_dot_counts
  environment(f) <- list2env(list("vapply" = function(x, ...) {
    if (identical(substitute(x), quote(keys))) stop("unnecessary vapply call")
    base::`vapply`(x, ...)
  }, match = function(x, table, ...) {
    if (length(x) == 3L && length(table) > 32L) stop("scanned all rows for early keys")
    base::match(x, table, ...)
  }), parent = environment(f))
  d <- data.frame(x = rep(c(NA, TRUE, FALSE, NA), 400L))
  expect_identical(f(d, "x"), data.frame(x = c(NA, TRUE, FALSE), n = c(800L, 400L, 400L)))
  late <- data.frame(x = rep(c(TRUE, NA, FALSE), c(1200L, 1L, 3L)))
  expect_identical(f(late, "x"), data.frame(x = c(TRUE, NA, FALSE), n = c(1200L, 1L, 3L)))
})

test_that("Avoid reordering logical dot counts already in key order", {
  f <- .con_dot_counts
  environment(f) <- list2env(list("order" = function(x, ...) {
    if (identical(substitute(x), quote(at))) stop("unnecessary order call")
    base::`order`(x, ...)
  }), parent = environment(f))
  d <- data.frame(value = rep(c(FALSE, TRUE, NA), 400L))
  expect_identical(f(d, names(d)), .con_dot_counts(d, names(d)))
})

test_that("Keep complete logical dot tallies without subsetting both counts", {
  f <- .con_dot_counts
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(tally))) stop("unnecessary [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(x = rep(c(TRUE, FALSE), 600L))
  expect_identical(f(d, "x"), data.frame(x = c(TRUE, FALSE), n = c(600L, 600L)))
})

test_that("Walk packed dot grouping columns in descending index order", {
  f <- .con_dot_counts
  environment(f) <- list2env(list("rev" = function(x, ...) {
    if (identical(substitute(x), quote(seq_len(length(keys) - 1L)))) stop("unnecessary rev call")
    base::`rev`(x, ...)
  }), parent = environment(f))
  d <- data.frame(a = factor(rep(1:3, 400)), b = rep(c(FALSE, TRUE), 600))
  expect_identical(f(d, names(d)), .con_dot_counts(d, names(d)))
})

test_that("Return a single dot group size without tabulating repeated identifiers", {
  f <- .con_dot_counts
  environment(f) <- list2env(list("tabulate" = function(x, ...) {
    if (identical(substitute(x), quote(ids))) stop("unnecessary tabulate call")
    base::`tabulate`(x, ...)
  }), parent = environment(f))
  d <- data.frame(x = rep(3L, 20L))
  expect_identical(f(d, "x"), data.frame(x = 3L, n = 20L))
})

test_that("Delay text representative rows until dot runs are compact", {
  f <- .con_dot_counts
  environment(f) <- list2env(list("cumsum" = function(x, ...) {
    if (identical(substitute(x), quote(sizes))) stop("unnecessary cumsum call")
    base::`cumsum`(x, ...)
  }), parent = environment(f))
  d <- data.frame(id = rep(c("red", "blue"), 700L))
  expect_identical(f(d, names(d)), .con_dot_counts(d, names(d)))
})
