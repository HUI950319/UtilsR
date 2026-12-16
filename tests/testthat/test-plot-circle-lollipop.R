test_that("circular group orders reject non-vector level containers", {
  for (bad in list(matrix(c("A", "B")), list("A", "B")))
    expect_error(PlotCircleLollipop(stop("data evaluated"), group_levels = bad), "group_levels")
  testthat::local_mocked_bindings(circos.initialize = function(...) stop("drawing started"), .package = "circlize")
  d <- data.frame(group = rep(c("A", "B"), each = 2), name = letters[1:4], value = 1:4)
  expect_error(PlotCircleLollipop(d, group_levels = c("B", "A", "unused"), show_labels = FALSE), "drawing started")
})

test_that("circular optional colour selectors validate before reading data", {
  for (bad in list(NA_character_, character(), c("a", "b"), matrix("colour")))
    expect_error(PlotCircleLollipop(stop("data evaluated"), color_col = bad), "color_col")
  testthat::local_mocked_bindings(circos.initialize = function(...) stop("drawing started"), .package = "circlize")
  d <- data.frame(group = rep(c("A", "B"), each = 2), name = letters[1:4], value = 1:4, colour = "red")
  expect_error(PlotCircleLollipop(d, color_col = "colour", show_labels = FALSE), "drawing started")
  expect_error(PlotCircleLollipop(d, color_col = "absent", show_labels = FALSE), "drawing started")
})

test_that("circular sector gaps are checked before output devices are opened", {
  d <- data.frame(group = rep(c("A", "B", "C"), each = 2), name = letters[1:6], value = 1:6)
  before <- grDevices::dev.cur()
  file <- withr::local_tempfile(fileext = ".pdf")
  for (gap in list(c(360, 2), c(20, 170), c(1e308, 1e308))) {
    expect_error(PlotCircleLollipop(d, gap_after = gap[1], gap_between = gap[2],
      show_labels = FALSE, show_links = FALSE, filename = file), "gap")
    expect_identical(file.exists(file), FALSE)
    expect_identical(grDevices::dev.cur(), before)
  }
})

test_that("circular top counts reject dimensional and encoded storage before drawing", {
  testthat::local_mocked_bindings(circos.initialize = function(...) stop("drawing started"),
                                  .package = "circlize")
  d <- data.frame(group = rep(c("A", "B"), each = 2), name = letters[1:4], value = 1:4)
  for (bad in list(matrix(1), structure(1, class = "encoded")))
    expect_error(PlotCircleLollipop(d, top_n = bad, show_labels = FALSE), "top_n")
})

test_that("circular geometry controls fail before graphics initialization", {
  for (arg in c("track_height", "gap_after", "gap_between", "start_degree", "point_cex",
                "line_lwd", "sector_cex", "link_lwd", "link_h", "label_cex", "label_height")) {
    args <- list(data = quote(stop("data evaluated")))
    args[[arg]] <- Inf
    expect_error(do.call("PlotCircleLollipop", args), arg)
  }
})

test_that("circular plots validate selectors and ambiguous input names", {
  for (arg in c("group_col", "name_col", "value_col"))
    for (bad in list(NULL, NA_character_, c("a", "b"), matrix("a"))) {
      args <- list(data = quote(stop("data evaluated")))
      args[arg] <- list(bad)
      expect_error(do.call("PlotCircleLollipop", args), arg)
    }
  d <- data.frame(group = c("A", "B"), name = c("x", "y"), value = 1:2,
    value = 3:4, check.names = FALSE)
  expect_error(PlotCircleLollipop(d), "unique.*column names")
})

test_that("circular switches are validated before accessing data or graphics", {
  for (arg in c("show_links", "show_labels", "show_yaxis"))
    for (bad in list(NA, 1, c(TRUE, FALSE), matrix(TRUE))) {
      args <- list(data = quote(stop("data evaluated")))
      args[[arg]] <- bad
      expect_error(do.call("PlotCircleLollipop", args), arg)
    }
})

test_that("circular scores reject lossy storage and unplottable ranges before drawing", {
  skip_if_not_installed("circlize")
  data <- data.frame(group = rep(c("A", "B"), each = 3), name = letters[1:6])
  before <- grDevices::dev.cur()
  for (values in list(complex(real = 1:6, imaginary = 1),
                      I(matrix(1:12, 6)), c(1:5, Inf),
                      rep(NA_real_, 6), rep(NaN, 6))) {
    data[["value"]] <- values
    expect_error(PlotCircleLollipop(data, show_labels = FALSE,
                                    show_links = FALSE, show_yaxis = FALSE),
                 "value")
    expect_identical(grDevices::dev.cur(), before)
  }
})

test_that("circular scaling retains entirely missing groups without range warnings", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  data <- data.frame(group = rep(c("A", "B"), each = 3), name = letters[1:6],
                     value = c(.2, .4, .6, NA_real_, NA_real_, NA_real_))
  for (mode in c("none", "group", "top_n")) {
    expect_no_warning(PlotCircleLollipop(data, value_scale = mode,
      show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE))
  }
})

test_that("PlotCircleLollipop keeps extreme scaled heights finite in every mode", {
  skip_if_not_installed("circlize")
  grDevices::pdf(NULL)
  device <- grDevices::dev.cur()
  withr::defer(grDevices::dev.off(device))
  observed <- numeric()
  original <- circlize::circos.points
  testthat::local_mocked_bindings(circos.points = function(x, y, ...) {
    observed <<- c(observed, y)
    original(x, y, ...)
  }, .package = "circlize")
  data <- data.frame(group = c(rep("A", 3), rep("B", 4)), name = letters[1:7],
                     value = c(rep(c(-1e308, 0, 1e308), 2), NA_real_))
  before <- data
  for (mode in c("none", "group", "top_n")) {
    observed <- numeric()
    PlotCircleLollipop(data, value_scale = mode, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)
    low <- if (mode == "none") .05 else 0
    expect_equal(observed, c(rep(c(low, .5, 1), 2), NA_real_))
  }
  for (mode in c("group", "top_n")) {
    observed <- numeric()
    PlotCircleLollipop(data[1:6, ], top_n = 2, value_scale = mode,
      show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)
    expect_equal(observed, rep(c(1, if (mode == "group") .5 else 0), 2))
  }
  expect_identical(data, before)
})

test_that("PlotCircleLollipop omits unused sectors while preserving observed order", {
  skip_if_not_installed("circlize")
  grDevices::pdf(NULL)
  device <- grDevices::dev.cur()
  withr::defer(grDevices::dev.off(device))
  observed <- character()
  original <- circlize::circos.points
  testthat::local_mocked_bindings(circos.points = function(x, y, ...) {
    observed <<- c(observed, circlize::CELL_META$sector.index)
    original(x, y, ...)
  }, .package = "circlize")
  data <- data.frame(group = factor(rep(c("A", "B"), each = 2), levels = c("B", "unused", "A")),
                     name = letters[1:4], value = c(.2, .4, .6, .8))
  before <- data
  PlotCircleLollipop(data, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)
  expect_identical(observed, c("B", "B", "A", "A"))
  observed <- character()
  PlotCircleLollipop(data, group_levels = c("A", "unused", "B"), show_labels = FALSE,
    show_links = FALSE, show_yaxis = FALSE)
  expect_identical(observed, c("A", "A", "B", "B"))
  expect_identical(data, before)
})

test_that("PlotCircleLollipop diagnoses missing groups before opening a device", {
  data <- data.frame(group = c("A", NA_character_, "B"), name = letters[1:3], value = c(.2, .4, .6))
  before <- grDevices::dev.cur()
  expect_error(PlotCircleLollipop(data), "Group labels.*missing")
  data$group <- c("A", "A", "B")
  expect_error(PlotCircleLollipop(data, group_levels = "A"), "Group labels.*excluded")
  expect_error(PlotCircleLollipop(data[FALSE, ]), "No observations")
  expect_identical(grDevices::dev.cur(), before)
})

test_that("PlotCircleLollipop draws constant global ranges at a finite height", {
  skip_if_not_installed("circlize")
  grDevices::pdf(NULL)
  device <- grDevices::dev.cur()
  withr::defer(grDevices::dev.off(device))
  withr::defer(circlize::circos.clear())
  observed <- numeric()
  original <- circlize::circos.points
  testthat::local_mocked_bindings(circos.points = function(x, y, ...) {
    observed <<- c(observed, y)
    original(x, y, ...)
  }, .package = "circlize")
  for (values in list(rep(5, 4), rep(-1, 4), rep(.3, 4), c(5, 5, NA, 5))) {
    data <- data.frame(group = rep(c("A", "B"), each = 2), name = letters[1:4], value = values)
    before <- data
    observed <- numeric()
    invisible(capture.output(PlotCircleLollipop(data, show_labels = FALSE, show_links = FALSE,
                                                show_yaxis = FALSE)))
    expected <- if (all(values == .3, na.rm = TRUE)) values else replace(rep(.05, 4), is.na(values), NA_real_)
    expect_equal(observed, expected)
    expect_identical(data, before)
  }
})

test_that("PlotCircleLollipop restores caller graphics state after drawing and saving", {
  skip_if_not_installed("circlize")
  pdf <- withr::local_tempfile(fileext = ".pdf")
  png <- withr::local_tempfile(fileext = ".png")
  initial_devices <- grDevices::dev.list()
  initial_current <- grDevices::dev.cur()
  withr::defer({
    for (device in setdiff(grDevices::dev.list(), initial_devices)) grDevices::dev.off(device)
    if (initial_current %in% grDevices::dev.list()) grDevices::dev.set(initial_current)
    circlize::circos.clear()
  })
  grDevices::pdf(NULL)
  caller <- grDevices::dev.cur()
  grDevices::pdf(NULL)
  grDevices::dev.set(caller)
  graphics::par(mar = c(2, 3, 4, 5))
  devices <- grDevices::dev.list()
  margins <- graphics::par("mar")
  data <- data.frame(group = rep(c("A", "B"), each = 2), name = letters[1:4], value = c(.2, .4, .6, .8))
  for (file in list(NULL, pdf, png)) {
    invisible(capture.output(suppressMessages(PlotCircleLollipop(data, show_labels = FALSE, show_links = FALSE,
      show_yaxis = FALSE, filename = file, width = 4, height = 4, dpi = 72))))
    expect_identical(grDevices::dev.list(), devices)
    expect_identical(grDevices::dev.cur(), caller)
    expect_identical(graphics::par("mar"), margins)
    expect_length(circlize::get.all.sector.index(), 0L)
    if (!is.null(file)) expect_gt(file.info(file)$size, 0)
  }
})

test_that("PlotCircleLollipop closes only its own device when saving fails", {
  skip_if_not_installed("circlize")
  file <- withr::local_tempfile(fileext = ".pdf")
  initial_devices <- grDevices::dev.list()
  initial_current <- grDevices::dev.cur()
  withr::defer({
    for (device in setdiff(grDevices::dev.list(), initial_devices)) grDevices::dev.off(device)
    if (initial_current %in% grDevices::dev.list()) grDevices::dev.set(initial_current)
    circlize::circos.clear()
  })
  grDevices::pdf(NULL)
  caller <- grDevices::dev.cur()
  grDevices::pdf(NULL)
  grDevices::dev.set(caller)
  graphics::par(mar = c(2, 3, 4, 5))
  devices <- grDevices::dev.list()
  margins <- graphics::par("mar")
  data <- data.frame(group = rep(c("A", "B"), each = 2), name = letters[1:4], value = c(.2, .4, .6, .8))
  expect_error(PlotCircleLollipop(data, filename = file, unique_color = "not-a-colour",
    show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE), "colou?r")
  expect_identical(grDevices::dev.list(), devices)
  expect_identical(grDevices::dev.cur(), caller)
  expect_identical(graphics::par("mar"), margins)
  expect_length(circlize::get.all.sector.index(), 0L)
})

test_that("PlotCircleLollipop ranks and scales factor scores by their labels", {
  skip_if_not_installed("circlize")
  grDevices::pdf(NULL)
  device <- grDevices::dev.cur()
  withr::defer(grDevices::dev.off(device))
  observed <- numeric()
  observed_colors <- character()
  original <- circlize::circos.points
  testthat::local_mocked_bindings(circos.points = function(x, y, col, ...) {
    observed <<- c(observed, y)
    observed_colors <<- c(observed_colors, col)
    original(x, y, col = col, ...)
  }, .package = "circlize")
  for (ordered in c(FALSE, TRUE)) {
    data <- data.frame(
      group = rep(c("A", "B"), each = 3), name = letters[1:6],
      value = factor(c("0.1", "0.4", "0.9", "0.2", "0.8", "0.6"),
                     levels = c("0.9", "0.1", "0.8", "0.6", "0.4", "0.2", "unused"),
                     ordered = ordered),
      color = c("red", "blue", "green", "black", "purple", "orange")
    )
    before <- data
    observed <- numeric()
    PlotCircleLollipop(data, color_col = "color", show_labels = FALSE,
                       show_links = FALSE, show_yaxis = FALSE)
    expect_equal(observed, c(.1, .4, .9, .2, .8, .6))
    expected <- list(none = c(.9, .4, .8, .6), group = c(1, .375, 1, 2 / 3),
                     top_n = c(1, 0, 1, 0))
    for (mode in names(expected)) {
      observed <- numeric()
      observed_colors <- character()
      PlotCircleLollipop(data, top_n = 2, value_scale = mode, color_col = "color",
                         show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)
      expect_equal(observed, expected[[mode]])
      expect_identical(observed_colors, c("green", "blue", "purple", "orange"))
    }
    expect_identical(data, before)
  }
})

test_that("PlotCircleLollipop rejects fractional top_n before creating output", {
  skip_if_not_installed("circlize")
  data <- data.frame(group = rep(c("A", "B"), each = 3),
                     name = letters[1:6], value = seq(.1, .6, by = .1))
  devices <- grDevices::dev.list()
  for (n in c(.5, 1.5, 2.999, -1)) {
    file <- withr::local_tempfile(fileext = ".pdf")
    error <- tryCatch(
      suppressMessages(PlotCircleLollipop(data, top_n = n, filename = file,
        show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)),
      error = identity
    )
    expect_s3_class(error, "error")
    if (inherits(error, "error")) {
      expect_match(conditionMessage(error), "top_n.*non-negative integer")
    }
    expect_identical(file.exists(file), FALSE)
    expect_identical(grDevices::dev.list(), devices)
  }
})

test_that("PlotCircleLollipop rejects nonnumeric score labels before creating output", {
  skip_if_not_installed("circlize")
  devices <- grDevices::dev.list()
  for (scores in list(c("0.2", "high", "0.6", "0.8"),
                     factor(c("0.2", "high", "0.6", "0.8")))) {
    data <- data.frame(group = rep(c("A", "B"), each = 2),
                       name = letters[1:4], score = scores)
    before <- data
    file <- withr::local_tempfile(fileext = ".pdf")
    warnings <- character()
    error <- withCallingHandlers(
      tryCatch(
        suppressMessages(PlotCircleLollipop(data, value_col = "score", filename = file,
          show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)),
        error = identity
      ),
      warning = function(w) {
        warnings <<- c(warnings, conditionMessage(w))
        invokeRestart("muffleWarning")
      }
    )
    expect_s3_class(error, "error")
    if (inherits(error, "error")) {
      expect_match(conditionMessage(error), "score.*numeric")
    }
    expect_length(warnings, 0L)
    expect_identical(file.exists(file), FALSE)
    expect_identical(grDevices::dev.list(), devices)
    expect_identical(data, before)
  }
})

test_that("PlotCircleLollipop preserves missing scores and ranks numeric text numerically", {
  skip_if_not_installed("circlize")
  grDevices::pdf(NULL)
  device <- grDevices::dev.cur()
  withr::defer(grDevices::dev.off(device))
  observed <- numeric()
  original <- circlize::circos.points
  testthat::local_mocked_bindings(circos.points = function(x, y, ...) {
    observed <<- c(observed, y)
    original(x, y, ...)
  }, .package = "circlize")
  scores <- c(NA, "2", "6", "10", NA, "3", "7", "11")
  for (values in list(scores, factor(scores))) {
    data <- data.frame(group = rep(c("A", "B"), each = 4),
                       name = letters[1:8], value = values)
    before <- data
    observed <- numeric()
    PlotCircleLollipop(data, value_scale = "group", show_labels = FALSE,
                       show_links = FALSE, show_yaxis = FALSE)
    expect_equal(observed, c(NA, 0, .5, 1, NA, 0, .5, 1))
    expected <- list(none = c(.8, .05, 1, .2), group = c(1, .5, 1, .5),
                     top_n = c(1, 0, 1, 0))
    for (mode in names(expected)) {
      observed <- numeric()
      PlotCircleLollipop(data, top_n = 2, value_scale = mode, show_labels = FALSE,
                         show_links = FALSE, show_yaxis = FALSE)
      expect_equal(observed, expected[[mode]])
    }
    expect_identical(data, before)
  }
})

test_that("PlotCircleLollipop validates top_n scalar type and integer range", {
  skip_if_not_installed("circlize")
  data <- data.frame(group = rep(c("A", "B"), each = 2),
                     name = letters[1:4], value = c(.2, .4, .6, .8))
  devices <- grDevices::dev.list()
  invalid <- list(numeric(), c(1, 2), NA_real_, NaN, Inf, -Inf,
                  .Machine$integer.max + 1, "2", TRUE, factor("2"), 1 + 1i)
  for (n in invalid) {
    file <- withr::local_tempfile(fileext = ".pdf")
    error <- tryCatch(
      PlotCircleLollipop(data, top_n = n, filename = file),
      error = identity
    )
    expect_s3_class(error, "error")
    if (inherits(error, "error")) {
      expect_match(conditionMessage(error), "top_n.*non-negative integer")
    }
    expect_identical(file.exists(file), FALSE)
    expect_identical(grDevices::dev.list(), devices)
  }
})

test_that("PlotCircleLollipop preserves valid whole-number and NULL top_n behavior", {
  skip_if_not_installed("circlize")
  grDevices::pdf(NULL)
  device <- grDevices::dev.cur()
  withr::defer(grDevices::dev.off(device))
  observed <- numeric()
  original <- circlize::circos.points
  testthat::local_mocked_bindings(circos.points = function(x, y, ...) {
    observed <<- c(observed, y)
    original(x, y, ...)
  }, .package = "circlize")
  data <- data.frame(group = rep(c("A", "B"), each = 2),
                     name = letters[1:4], value = c(.2, .4, .6, .8))
  counts <- list(NULL, 1L, 1, 2, 10, .Machine$integer.max)
  expected <- list(c(.2, .4, .6, .8), c(.4, .8), c(.4, .8),
                   c(.4, .2, .8, .6), c(.4, .2, .8, .6), c(.4, .2, .8, .6))
  for (i in seq_along(counts)) {
    observed <- numeric()
    PlotCircleLollipop(data, top_n = counts[[i]], show_labels = FALSE,
                       show_links = FALSE, show_yaxis = FALSE)
    expect_equal(observed, expected[[i]])
  }
  error <- tryCatch(PlotCircleLollipop(data, top_n = 0), error = identity)
  expect_s3_class(error, "error")
  expect_match(conditionMessage(error), "No observations")
})

test_that("PlotCircleLollipop preserves labels when one column supplies groups and scores", {
  skip_if_not_installed("circlize")
  grDevices::pdf(NULL)
  device <- grDevices::dev.cur()
  withr::defer(grDevices::dev.off(device))
  observed <- numeric()
  sectors <- character()
  original <- circlize::circos.points
  testthat::local_mocked_bindings(circos.points = function(x, y, ...) {
    observed <<- c(observed, y)
    sectors <<- c(sectors, circlize::CELL_META$sector.index)
    original(x, y, ...)
  }, .package = "circlize")
  scores <- c("0.20", "0.20", "0.80", "0.80")
  for (values in list(scores, factor(scores, levels = c("0.80", "0.20")))) {
    data <- data.frame(score = values, name = letters[1:4])
    before <- data
    observed <- numeric()
    sectors <- character()
    error <- tryCatch(
      PlotCircleLollipop(data, group_col = "score", value_col = "score", top_n = 1,
        group_levels = c("0.20", "0.80"), show_labels = FALSE, show_links = FALSE,
        show_yaxis = FALSE),
      error = identity
    )
    expect_null(error)
    expect_equal(observed, c(.2, .8))
    expect_identical(sectors, c("0.20", "0.80"))
    expect_identical(data, before)
  }
})

test_that("PlotCircleLollipop keeps close numeric groups separate while scaling", {
  skip_if_not_installed("circlize")
  grDevices::pdf(NULL)
  device <- grDevices::dev.cur()
  withr::defer(grDevices::dev.off(device))
  observed <- numeric()
  sectors <- character()
  original <- circlize::circos.points
  testthat::local_mocked_bindings(circos.points = function(x, y, ...) {
    observed <<- c(observed, y)
    sectors <<- c(sectors, circlize::CELL_META$sector.index)
    original(x, y, ...)
  }, .package = "circlize")
  groups <- c(1, 1 + 1e-15)
  data <- data.frame(group = rep(groups, each = 3), name = letters[1:6],
                     value = c(0, 5, 10, 100, 150, 200))
  before <- data
  for (mode in c("group", "top_n")) {
    observed <- numeric()
    sectors <- character()
    PlotCircleLollipop(data, value_scale = mode, show_labels = FALSE,
                       show_links = FALSE, show_yaxis = FALSE)
    expect_equal(observed, rep(c(0, .5, 1), 2))
    expect_identical(as.numeric(unique(sectors)), groups)
    observed <- numeric()
    sectors <- character()
    PlotCircleLollipop(data, top_n = 2, value_scale = mode, show_labels = FALSE,
                       show_links = FALSE, show_yaxis = FALSE)
    expect_equal(observed, rep(c(1, if (mode == "group") .5 else 0), 2))
    expect_identical(as.numeric(unique(sectors)), groups)
    expect_identical(as.numeric(sectors), rep(groups, each = 2))
  }
  expect_identical(data, before)
})

test_that("PlotCircleLollipop retains other group labels and ranked row colours", {
  skip_if_not_installed("circlize")
  grDevices::pdf(NULL)
  device <- grDevices::dev.cur()
  withr::defer(grDevices::dev.off(device))
  observed <- numeric()
  sectors <- character()
  colors <- character()
  positions <- numeric()
  original <- circlize::circos.points
  testthat::local_mocked_bindings(circos.points = function(x, y, col, ...) {
    observed <<- c(observed, y)
    sectors <<- c(sectors, circlize::CELL_META$sector.index)
    colors <<- c(colors, col)
    positions <<- c(positions, x)
    original(x, y, col = col, ...)
  }, .package = "circlize")
  groups <- c(1, 1 + 1e-15, 2)
  data <- data.frame(group = rep(groups, each = 3), name = letters[1:9],
                     value = c(.1, .4, .9, .2, .8, .6, .3, .7, .5),
                     color = c("red", "blue", "green", "black", "purple", "orange",
                               "pink", "gold", "cyan"))
  before <- data
  expected <- list(none = c(.9, .4, .8, .6, .7, .5),
                   group = c(1, .375, 1, 2 / 3, 1, .5),
                   top_n = rep(c(1, 0), 3))
  for (mode in names(expected)) {
    observed <- numeric()
    sectors <- character()
    colors <- character()
    positions <- numeric()
    PlotCircleLollipop(data, top_n = 2, value_scale = mode, color_col = "color",
                       show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)
    expect_equal(observed, expected[[mode]])
    expect_identical(as.numeric(sectors), rep(groups, each = 2))
    expect_identical(tail(sectors, 2), c("2", "2"))
    expect_identical(colors, c("green", "blue", "purple", "orange", "gold", "cyan"))
    expect_equal(positions, rep(c(.25, .75), 3))
  }
  labels <- unique(sectors)
  observed <- numeric()
  sectors <- character()
  PlotCircleLollipop(data, top_n = 2, value_scale = "group",
                     group_levels = c(rev(labels), "unused"), show_labels = FALSE,
                     show_links = FALSE, show_yaxis = FALSE)
  expect_identical(sectors, rep(rev(labels), each = 2))
  expect_equal(observed, c(1, .5, 1, 2 / 3, 1, .375))
  expect_identical(data, before)
})

test_that("PlotCircleLollipop links and colours shared features across close groups", {
  skip_if_not_installed("circlize")
  grDevices::pdf(NULL)
  device <- grDevices::dev.cur()
  withr::defer(grDevices::dev.off(device))
  sectors <- character()
  colors <- character()
  linked <- character()
  original_points <- circlize::circos.points
  original_link <- circlize::circos.link
  testthat::local_mocked_bindings(
    circos.points = function(x, y, col, ...) {
      sectors <<- c(sectors, circlize::CELL_META$sector.index)
      colors <<- c(colors, col)
      original_points(x, y, col = col, ...)
    },
    circos.link = function(sector.index1, point1, sector.index2, point2, ...) {
      linked <<- c(linked, sector.index1, sector.index2)
      original_link(sector.index1, point1, sector.index2, point2, ...)
    },
    .package = "circlize"
  )
  groups <- c(1, 1 + 1e-15)
  data <- data.frame(group = rep(groups, each = 2),
                     name = c("shared", "A-only", "shared", "B-only"),
                     value = c(.2, .4, .6, .8))
  before <- data
  PlotCircleLollipop(data, value_scale = "group", show_yaxis = FALSE)
  expect_identical(as.numeric(sectors), rep(groups, each = 2))
  expect_identical(colors, rep(c("#4682B4", "#FF7F50"), 2))
  expect_identical(linked, unique(sectors))
  expect_length(circlize::get.all.sector.index(), 0L)
  expect_identical(data, before)
})

test_that("circular sharing distinguishes nearby numeric feature identifiers", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  links <- 0L
  colours <- character()
  original_link <- circlize::circos.link
  original_points <- circlize::circos.points
  testthat::local_mocked_bindings(circos.link = function(...) {
    links <<- links + 1L
    original_link(...)
  }, circos.points = function(x, y, col, ...) {
    colours <<- c(colours, col)
    original_points(x, y, col = col, ...)
  }, .package = "circlize")
  d <- data.frame(group = c("A", "B"), name = c(1, 1 + .Machine$double.eps), value = c(.2, .8))
  PlotCircleLollipop(d, show_labels = FALSE, show_yaxis = FALSE)
  expect_identical(links, 0L)
  expect_identical(colours, rep("#FF7F50", 2L))
})

test_that("circular plots decode cold integer64 groups and scores", {
  skip_if_not_installed("bit64")
  skip_if_not_installed("circlize")
  scratch <- withr::local_tempdir()
  input <- file.path(scratch, "input.rds")
  script <- file.path(scratch, "verify.R")
  groups <- data.frame(group = bit64::as.integer64(c(-1, -1, -2, -2)), name = c("a", "b", "a", "c"), value = 1:4)
  scores <- data.frame(group = rep(c("A", "B"), each = 2), name = c("a", "b", "a", "c"), value = bit64::as.integer64(-1:-4))
  for (d in list(groups, scores)) {
    labels <- unique(as.character(d$group))
    saveRDS(list(fn = PlotCircleLollipop, data = d, labels = labels, libs = .libPaths()), input)
    writeLines(c(sprintf("payload <- readRDS(%s)", deparse(input)),
      '.libPaths(payload[["libs"]])',
      'stopifnot(!("bit64" %in% loadedNamespaces()))',
      'testthat::local_mocked_bindings(circos.initialize = function(factors, ...) {stopifnot(identical(levels(factors), payload[["labels"]])); stop("REACHED_DRAW")}, .package = "circlize")',
      'error <- tryCatch(payload[["fn"]](payload[["data"]]), error = conditionMessage)',
      'stopifnot(identical(error, "REACHED_DRAW"))',
      'cat("COLD_CIRCLE_OK\n")'), script)
    output <- suppressWarnings(system2(file.path(R.home('bin'), 'Rscript'), c('--vanilla', shQuote(script)), stdout = TRUE, stderr = TRUE))
    expect_null(attr(output, 'status'), info = paste(output, collapse = '\n'))
    expect_true('COLD_CIRCLE_OK' %in% output)
  }
})

test_that("circular scores exclude SPSS user missing codes before ranking", {
  skip_if_not_installed("haven")
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  observed <- numeric()
  original <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, ...) {
    observed <<- c(observed, y)
    original(x, y, ...)
  }, .package = "circlize")
  d <- data.frame(group = rep(c("A", "B"), each = 4), name = letters[1:8])
  d$value <- haven::labelled_spss(c(99, 2, 4, 6, 97, 3, 5, 7),
                                 na_values = 97, na_range = c(98, 100))
  before <- serialize(d, NULL)
  control <- haven::zap_missing(d)
  for (mode in c("none", "group", "top_n")) for (top in list(NULL, 2)) {
    observed <- numeric()
    expect_no_warning(PlotCircleLollipop(control, value_scale = mode, top_n = top,
      show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE))
    expected <- observed
    observed <- numeric()
    expect_no_warning(PlotCircleLollipop(d, value_scale = mode, top_n = top,
      show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE))
    expect_identical(observed, expected)
  }
  expect_identical(serialize(d, NULL), before)
})

test_that("circular factor point colours retain their labels", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = c("A", "A", "B", "B"), name = c("shared", "a", "shared", "b"),
    value = c(.2, .4, .6, .8))
  colours <- character()
  original <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, ...) {
    colours <<- c(colours, list(...)$col)
    original(x, y, ...)
  }, .package = "circlize")
  PlotCircleLollipop(d, common_color = factor("red", levels = c("blue", "red")),
    unique_color = "blue", show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)
  expect_identical(colours, c("red", "blue", "red", "blue"))
})

test_that("circular shared feature links connect distinct groups only", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = c("A", "A", "B"), name = rep("shared", 3), value = c(.2, .4, .8))
  before <- d
  links <- list()
  original <- circlize::circos.link
  local_mocked_bindings(circos.link = function(sector.index1, point1, sector.index2, point2, ...) {
    links[[length(links) + 1L]] <<- c(sector.index1, sector.index2)
    original(sector.index1, point1, sector.index2, point2, ...)
  }, .package = "circlize")
  PlotCircleLollipop(d, show_labels = FALSE, show_yaxis = FALSE)
  expect_identical(links, rep(list(c("A", "B")), 2))
  expect_identical(d, before)
  links <- list()
  PlotCircleLollipop(d, show_links = FALSE, show_labels = FALSE, show_yaxis = FALSE)
  expect_identical(links, list())
  links <- list()
  PlotCircleLollipop(d[c(1, 3), ], show_labels = FALSE, show_yaxis = FALSE)
  expect_identical(links, list(c("A", "B")))
})

test_that("constant circular groups preserve missing score positions", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  original <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, ...) {
    observed <<- c(observed, y)
    original(x, y, ...)
  }, .package = "circlize")
  for (value in c(-2, .2, 2)) {
    d <- data.frame(group = "A", name = letters[1:3], value = c(value, NA, value))
    before <- d
    for (mode in c("none", "group", "top_n")) {
      observed <- numeric()
      PlotCircleLollipop(d, value_scale = mode, show_labels = FALSE,
        show_links = FALSE, show_yaxis = FALSE)
      expect_identical(is.na(observed), is.na(d$value))
      expected <- if (mode != "none") 0 else if (value < 0 || value > 1) .05 else value
      expect_equal(observed[!is.na(observed)], rep(expected, 2))
    }
    expect_identical(d, before)
  }
})

test_that("circular integer64 scores retain narrow ranks and scaling domains", {
  skip_if_not_installed("bit64")
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  original_points <- circlize::circos.points
  original_initialize <- circlize::circos.initialize
  local_mocked_bindings(circos.points = function(x, y, ...) {
    observed <<- c(observed, y)
    original_points(x, y, ...)
  }, circos.initialize = function(...) {
    displayed <<- get("df", parent.frame(), inherits = TRUE)
    original_initialize(...)
  }, .package = "circlize")
  d <- data.frame(group = "A", name = c("low", "mid", "high", "missing"),
    value = bit64::as.integer64(c("9007199254740992", "9007199254740993", "9007199254740994", NA)))
  before <- serialize(d, NULL)
  for (mode in c("none", "group", "top_n")) {
    observed <- numeric()
    PlotCircleLollipop(d, value_scale = mode, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)
    expect_equal(observed, c(if (mode == "none") .05 else 0, .5, 1, NA_real_))
    expect_identical(class(displayed), if (mode == "top_n") "data.frame" else c("tbl_df", "tbl", "data.frame"))
    observed <- numeric()
    PlotCircleLollipop(d, top_n = 2, value_scale = mode, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)
    expect_identical(displayed$name, c("high", "mid"))
    expect_equal(observed, switch(mode, none = c(1, .05), group = c(1, .5), top_n = c(1, 0)))
  }
  observed <- numeric()
  PlotCircleLollipop(d[1:2, ], top_n = 1, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)
  expect_identical(displayed$name, "mid")
  expect_identical(serialize(d, NULL), before)
  both <- rbind(d, d)
  both$group <- rep(c("A", "B"), each = 4)
  both$value[5:8] <- c(-rev(d$value[1:3]), bit64::as.integer64(NA))
  both <- rbind(both, data.frame(group = "C", name = "missing_only", value = bit64::as.integer64(NA)))
  before_both <- serialize(both, NULL)
  for (mode in c("group", "top_n")) {
    observed <- numeric()
    PlotCircleLollipop(both, value_scale = mode, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)
    expect_equal(observed, c(rep(c(0, .5, 1, NA_real_), 2), NA_real_))
  }
  expect_identical(serialize(both, NULL), before_both)
  d$value[c(1, 3)] <- d$value[2]
  before_constant <- serialize(d, NULL)
  for (mode in c("none", "group", "top_n")) {
    observed <- numeric()
    PlotCircleLollipop(d, value_scale = mode, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)
    expect_identical(is.na(observed), is.na(d$value))
    expect_equal(observed[!is.na(observed)], rep(if (mode == "none") .05 else 0, 3))
  }
  expect_identical(serialize(d, NULL), before_constant)
})

test_that("circular integer64 scaling avoids signed range overflow", {
  skip_if_not_installed("bit64")
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  original <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, ...) {
    observed <<- c(observed, y)
    original(x, y, ...)
  }, .package = "circlize")
  ranges <- list(c("-9223372036854775807", "9223372036854775807"),
    c("-1", "9223372036854775806"), c("-1", "9223372036854775807"))
  for (bounds in ranges) {
    lo <- bit64::as.integer64(bounds[1L])
    hi <- bit64::as.integer64(bounds[2L])
    d <- data.frame(group = "A", name = letters[1:4],
      value = c(lo, lo + bit64::as.integer64(1), hi, bit64::as.integer64(NA)))
    before <- serialize(d, NULL)
    expected_step <- suppressWarnings(.5 / (as.numeric(hi) / 2 - as.numeric(lo) / 2))
    for (mode in c("none", "group", "top_n")) {
      observed <- numeric()
      expect_no_warning(PlotCircleLollipop(d, value_scale = mode,
        show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE))
      expect_identical(is.na(observed), c(FALSE, FALSE, FALSE, TRUE))
      if (mode != "none") {
        expect_gt(observed[2L], 0)
        expect_equal(observed[2L] / expected_step, 1, tolerance = 1e-14)
      } else expect_equal(observed[2L], .05)
      expect_equal(observed[c(1, 3)], c(if (mode == "none") .05 else 0, 1))
    }
    expect_identical(serialize(d, NULL), before)
  }
})

test_that("circular top counts preserve input sector order", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  initialize <- circlize::circos.initialize
  sectors <- NULL
  local_mocked_bindings(circos.initialize = function(factors, ...) {
    sectors <<- levels(factors)
    initialize(factors, ...)
  }, .package = "circlize")
  data <- data.frame(group = rep(c("B", "A"), each = 3), name = letters[1:6], value = 1:6)
  for (n in list(NULL, 1L, 2L)) {
    PlotCircleLollipop(data, top_n = n, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)
    expect_identical(sectors, c("B", "A"))
  }
  PlotCircleLollipop(data, top_n = 1L, group_levels = c("A", "B"),
    show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)
  expect_identical(sectors, c("A", "B"))
})

test_that("missing circular names do not create shared features", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  original_points <- circlize::circos.points
  original_link <- circlize::circos.link
  local_mocked_bindings(circos.points = function(x, y, col, ...) {
    colours <<- c(colours, col)
    original_points(x, y, col = col, ...)
  }, circos.link = function(...) {
    links <<- links + 1L
    original_link(...)
  }, .package = "circlize")
  d <- data.frame(group = rep(c("A", "B"), each = 2),
    name = c(NA, "real", NA, "real"), value = c(.2, .4, .6, .8))
  for (draw_links in c(FALSE, TRUE)) {
    colours <- character()
    links <- 0L
    PlotCircleLollipop(d, common_color = "blue", unique_color = "orange",
      show_labels = FALSE, show_links = draw_links, show_yaxis = FALSE)
    expect_identical(colours, rep(c("orange", "blue"), 2))
    expect_identical(links, as.integer(draw_links))
  }
})

test_that("circular feature sharing is computed once for colours and links", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = c("A", "A", "B", "B"), name = c("shared", "a", "shared", "b"),
    value = c(.2, .4, .6, .8), col = "black")
  fn <- PlotCircleLollipop
  checks <- 0L
  environment(fn) <- list2env(list(duplicated = function(x, ...) {
    if (identical(substitute(x), quote(keys))) checks <<- checks + 1L
    base::duplicated(x, ...)
  }), parent = environment(fn))
  fn(d, show_labels = FALSE, show_links = TRUE, show_yaxis = FALSE)
  expect_equal(checks, 1L)
  checks <- 0L
  fn(d, color_col = "col", show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)
  expect_equal(checks, 0L)
})

test_that("close labelled feature names do not share circular arcs", {
  skip_if_not_installed("circlize")
  skip_if_not_installed("haven")
  withr::local_pdf(NULL)
  links <- 0L
  original <- circlize::circos.link
  local_mocked_bindings(circos.link = function(...) {
    links <<- links + 1L
    original(...)
  }, .package = "circlize")
  d <- data.frame(group = rep(c("A", "B"), 2), value = c(.2, .4, .6, .8))
  draw <- function() PlotCircleLollipop(d, show_labels = FALSE, show_yaxis = FALSE)
  d$name <- haven::labelled(c(1, 1 + .Machine$double.eps, 2, 3), label = "Feature")
  before <- d
  draw()
  expect_identical(links, 0L)
  expect_identical(d, before)
  d$name <- haven::labelled(c(1, 1, 2, 3), label = "Feature")
  draw()
  expect_identical(links, 1L)
})

test_that("circular top counts parse character scores once", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  fn <- PlotCircleLollipop
  e <- new.env(parent = environment(fn))
  seen <- 0L
  e$as.numeric <- function(x, ...) {
    if (is.character(x) && length(x) && all(grepl("^0[.][0-9]+$", x))) seen <<- seen + length(x)
    base::as.numeric(x, ...)
  }
  environment(fn) <- e
  values <- c(.4, .2, .1, .9, .6, .3)
  d <- data.frame(group = rep(c("B", "A"), each = 3), name = letters[1:6],
    value = as.character(values))
  observed <- numeric()
  original <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, ...) {
    observed <<- c(observed, y)
    original(x, y, ...)
  }, .package = "circlize")
  fn(d, top_n = 2L, show_labels = FALSE, show_yaxis = FALSE, show_links = FALSE)
  expect_identical(seen, nrow(d))
  expect_equal(sort(observed), c(.2, .4, .6, .9))
})

test_that("circular arcs reuse indexed shared feature rows", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  ids <- paste0("feature", seq_len(24L))
  d <- data.frame(group = rep(c("A", "B"), each = length(ids)),
    name = rep(ids, 2L), value = rep(seq_along(ids) / length(ids), 2L))
  fn <- PlotCircleLollipop
  env <- new.env(parent = environment(fn))
  full_scans <- 0L
  env[["=="]] <- function(x, y) {
    if (is.character(x) && length(x) == nrow(d) && length(y) == 1L) {
      full_scans <<- full_scans + 1L
    }
    base::`==`(x, y)
  }
  environment(fn) <- env
  links <- list()
  local_mocked_bindings(circos.link = function(sector.index1, point1, sector.index2, point2, ...) {
    links[[length(links) + 1L]] <<- list(sector.index1, point1, sector.index2, point2)
    invisible(NULL)
  }, .package = "circlize")
  fn(d, show_labels = FALSE, show_yaxis = FALSE)
  expect_identical(full_scans, 0L)
  expect_length(links, length(ids))
  expect_true(all(vapply(links, function(x) x[[1L]] == "A" &&
    x[[3L]] == "B" && x[[2L]] == x[[4L]], logical(1))))
})

test_that("circular arcs skip individual comparisons for same sector pairs", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = c(rep("A", 40L), "B", "C"), name = "shared",
    value = seq_len(42L) / 42)
  fn <- PlotCircleLollipop
  env <- new.env(parent = environment(fn))
  comparisons <- 0L
  env[["=="]] <- function(x, y) {
    if (is.factor(x) && is.factor(y) && length(x) == 1L) comparisons <<- comparisons + 1L
    base::`==`(x, y)
  }
  environment(fn) <- env
  links <- character()
  local_mocked_bindings(circos.link = function(sector.index1, point1, sector.index2, point2, ...) {
    links <<- c(links, paste0(sector.index1, sector.index2))
    invisible(NULL)
  }, .package = "circlize")
  fn(d, show_labels = FALSE, show_yaxis = FALSE)
  expect_identical(comparisons, 0L)
  expect_identical(links, c(rep(c("AB", "AC"), 40L), "BC"))
})

test_that("circular label frames are built only for visible labels", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = rep(c("A", "B"), each = 3L), name = letters[1:6], value = 1:6)
  fn <- PlotCircleLollipop
  env <- new.env(parent = environment(fn))
  labels <- 0L
  env$data.frame <- function(...) {
    if (all(c("chr", "start", "end", "label") %in% names(list(...)))) labels <<- labels + 1L
    base::data.frame(...)
  }
  environment(fn) <- env
  fn(d, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)
  expect_identical(labels, 0L)
  fn(d, show_labels = TRUE, show_links = FALSE, show_yaxis = FALSE)
  expect_identical(labels, 1L)
})

test_that("circular group orders match close typed identities", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  keys <- c(1, 1 + .Machine$double.eps)
  data <- data.frame(group = rep(keys, each = 2L), name = letters[1:4], value = c(.2, .4, .6, .8))
  sector_order <- NULL
  initialize <- circlize::circos.initialize
  testthat::local_mocked_bindings(circos.initialize = function(factors, ...) {
    sector_order <<- levels(factors)
    initialize(factors, ...)
  }, .package = "circlize")
  PlotCircleLollipop(data, show_labels = FALSE, show_links = FALSE)
  expected <- rev(sector_order)
  expect_no_warning(PlotCircleLollipop(data, group_levels = rev(keys),
                                       show_labels = FALSE, show_links = FALSE))
  expect_identical(sector_order, expected)
  expect_no_warning(PlotCircleLollipop(data, group_levels = expected,
                                       show_labels = FALSE, show_links = FALSE))
  expect_identical(sector_order, expected)
})

test_that("circular sectors draw blank labels with safe working identifiers", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  data <- data.frame(group = rep(c("", ".circle_group"), each = 2L),
                     name = c("shared", "A", "shared", "B"), value = c(.2, .4, .6, .8))
  texts <- character()
  positions <- numeric()
  links <- character()
  text <- circlize::circos.text
  points <- circlize::circos.points
  link <- circlize::circos.link
  testthat::local_mocked_bindings(
    circos.text = function(x, y, labels, ..., facing = "inside") {
      if (identical(facing, "bending.inside")) texts <<- c(texts, labels)
      text(x, y, labels, ..., facing = facing)
    },
    circos.points = function(x, y, ...) {
      positions <<- c(positions, y)
      points(x, y, ...)
    },
    circos.link = function(sector.index1, point1, sector.index2, point2, ...) {
      links <<- c(links, sector.index1, sector.index2)
      link(sector.index1, point1, sector.index2, point2, ...)
    },
    .package = "circlize"
  )
  expect_no_warning(PlotCircleLollipop(data, value_scale = "group", show_yaxis = FALSE,
    show_labels = FALSE, show_links = TRUE, group_levels = c(".circle_group", "")))
  expect_identical(texts, c(".circle_group", ""))
  expect_equal(sort(positions), c(0, 0, 1, 1))
  expect_setequal(links, c(".circle_group", ".circle_group.1"))
})

test_that("circular explicit integer64 group order works in a fresh session", {
  skip_if_not_installed("bit64")
  skip_if_not_installed("circlize")
  scratch <- withr::local_tempdir()
  input <- file.path(scratch, "input.rds")
  script <- file.path(scratch, "verify.R")
  d <- data.frame(group = rep(c("1", "2"), each = 2L), name = letters[1:4], value = 1:4)
  saveRDS(list(fn = PlotCircleLollipop, data = d, levels = bit64::as.integer64(c(2, 1)),
    libs = .libPaths()), input)
  writeLines(c(sprintf("payload <- readRDS(%s)", deparse(input)),
    '.libPaths(payload[["libs"]])',
    'stopifnot(!("bit64" %in% loadedNamespaces()))',
    'testthat::local_mocked_bindings(circos.initialize = function(factors, ...) {stopifnot(identical(levels(factors), c("2", "1"))); stop("REACHED_DRAW")}, .package = "circlize")',
    'error <- tryCatch(payload[["fn"]](payload[["data"]], group_levels = payload[["levels"]]), error = conditionMessage)',
    'if (!identical(error, "REACHED_DRAW")) stop(error)',
    'cat("COLD_CIRCLE_LEVELS_OK\\n")'), script)
  output <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"),
    c("--vanilla", shQuote(script)), stdout = TRUE, stderr = TRUE))
  expect_true("COLD_CIRCLE_LEVELS_OK" %in% output, info = paste(output, collapse = "\n"))
})

test_that("circular durations preserve group membership through ranking and scaling", {
  skip_if_not_installed("lubridate")
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  durations <- lubridate::dseconds(rep(1:2, each = 3L))
  d <- tibble::tibble(group = durations, name = letters[1:6],
    value = c(0, .25, 1, 0, .5, 1))
  reference <- d
  reference$group <- as.character(durations)
  positions <- numeric()
  original <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, ...) {
    positions <<- c(positions, y)
    original(x, y, ...)
  }, .package = "circlize")
  draw <- function(data, groups, top_n) {
    positions <<- numeric()
    PlotCircleLollipop(data, group_levels = groups, value_scale = "group", top_n = top_n,
      show_labels = FALSE, show_yaxis = FALSE, show_links = FALSE)
    positions
  }
  order <- lubridate::dseconds(2:1)
  for (top_n in list(NULL, 2L)) {
    expect_identical(draw(d, order, top_n), draw(reference, as.character(order), top_n))
  }
})

test_that("circular rankings leave unused columns unsliced", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  rlang::local_bindings(`[.circle_unused_column` = function(...) stop("unused column was sliced"),
    .env = .GlobalEnv)
  d <- data.frame(group = rep(c("A", "B"), each = 2L), name = letters[1:4],
    value = c(.2, .4, .1, .8), colour = c("red", "blue", "green", "black"))
  d$unused <- structure(seq_len(nrow(d)), class = "circle_unused_column")
  observed <- character()
  original <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, col, ...) {
    observed <<- c(observed, col)
    original(x, y, col = col, ...)
  }, .package = "circlize")
  PlotCircleLollipop(d, top_n = 1L, color_col = "colour",
    show_labels = FALSE, show_yaxis = FALSE, show_links = FALSE)
  expect_identical(observed, c("blue", "black"))
})

test_that("circular sector drawing avoids full group scans", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = rep(LETTERS[1:5], each = 3L), name = letters[1:15],
    value = seq_len(15L) / 15, colour = "black")
  fn <- PlotCircleLollipop
  env <- new.env(parent = environment(fn))
  scans <- 0L
  env$as.integer <- function(x, ...) {
    if (is.factor(x) && length(x) == nrow(d)) scans <<- scans + 1L
    base::as.integer(x, ...)
  }
  environment(fn) <- env
  observed <- numeric()
  original <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, ...) {
    observed <<- c(observed, y)
    original(x, y, ...)
  }, .package = "circlize")
  fn(d, color_col = "colour", show_labels = FALSE, show_yaxis = FALSE, show_links = FALSE)
  expect_identical(scans, 0L)
  expect_identical(observed, d$value)
})

test_that("circular sharing counts distinct feature-sector pairs", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = rep(c("A", "B"), each = 3L),
    name = c("solo", "solo", "shared", "shared", NA, "other"),
    value = seq_len(6L) / 6)
  calls <- 0L
  count <- dplyr::n_distinct
  local_mocked_bindings(n_distinct = function(...) {
    calls <<- calls + 1L
    count(...)
  }, .package = "dplyr")
  colours <- character()
  links <- 0L
  points <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, col, ...) {
    colours <<- c(colours, col)
    points(x, y, col = col, ...)
  }, circos.link = function(...) { links <<- links + 1L }, .package = "circlize")
  PlotCircleLollipop(d, unique_color = "red", common_color = "blue",
    show_labels = FALSE, show_yaxis = FALSE)
  expect_identical(calls, 0L)
  expect_identical(colours, c("red", "red", "blue", "blue", "red", "red"))
  expect_identical(links, 1L)
})

test_that("circular displayed score scaling reuses sector rows", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = rep(c("B", "A"), each = 3L), name = letters[1:6],
    value = c(1, 3, 5, 2, 3, 6))
  regroups <- 0L
  fn <- PlotCircleLollipop
  env <- new.env(parent = environment(fn))
  env$as.data.frame <- function(x, ...) {
    if ("x_pos" %in% names(x)) regroups <<- regroups + 1L
    base::as.data.frame(x, ...)
  }
  environment(fn) <- env
  observed <- numeric()
  original_points <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, ...) {
    observed <<- c(observed, y)
    original_points(x, y, ...)
  }, .package = "circlize")
  fn(d, value_scale = "top_n", color_col = "colour",
    show_labels = FALSE, show_yaxis = FALSE, show_links = FALSE)
  expect_identical(regroups, 0L)
  expect_identical(observed, c(0, .5, 1, 0, .25, 1))
})

test_that("circular positions reuse precomputed sector rows", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = c("B", "A", "B", "A", "B"), name = letters[1:5],
    value = seq_len(5L) / 5, colour = "black")
  local_mocked_bindings(group_by = function(...) stop("regrouped circular positions"), .package = "dplyr")
  observed <- numeric()
  original <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, ...) {
    observed <<- c(observed, x)
    original(x, y, ...)
  }, .package = "circlize")
  PlotCircleLollipop(d, color_col = "colour", show_labels = FALSE,
    show_yaxis = FALSE, show_links = FALSE)
  expect_identical(observed, c(1/6, .5, 5/6, .25, .75))
})

test_that("circular plots draw when all feature labels are missing", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = rep(c("A", "B"), each = 2L), name = NA_character_,
    value = c(.2, .4, .6, .8))
  observed <- numeric()
  original <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, ...) {
    observed <<- c(observed, y)
    original(x, y, ...)
  }, .package = "circlize")
  expect_no_error(PlotCircleLollipop(d, show_yaxis = FALSE))
  expect_identical(observed, d$value)
})

test_that("crowded circular label intervals stay within their sector", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = "A", name = paste0("feature", seq_len(501L)),
    value = seq(0, 1, length.out = 501L))
  intervals <- NULL
  original <- circlize::circos.genomicLabels
  local_mocked_bindings(circos.genomicLabels = function(bed, ...) {
    intervals <<- bed
    original(bed, ...)
  }, .package = "circlize")
  invisible(capture.output(PlotCircleLollipop(d, label_cex = .3,
    show_yaxis = FALSE, show_links = FALSE), type = "message"))
  expect_true(all(intervals$start >= 0 & intervals$end <= 1))
  expect_equal((intervals$start + intervals$end) / 2, (seq_len(501L) - .5) / 501L)
})

test_that("intentional circular axis offsets are quiet", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = rep(c("A", "B"), each = 2L),
    name = letters[1:4], value = c(.2, .3, .4, .5))
  states <- logical()
  original <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, ...) {
    states <<- c(states, circlize::circos.par("points.overflow.warning"))
    original(x, y, ...)
  }, .package = "circlize")
  diagnostics <- capture.output(PlotCircleLollipop(d, show_labels = FALSE, show_links = FALSE),
    type = "message")
  expect_false(any(grepl("out of plotting region|out of the sector", diagnostics)))
  expect_identical(states, rep(TRUE, nrow(d)))
})

test_that("circular full group bounds reuse the original rows", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = rep(c("", "B"), each = 3L), name = letters[1:6],
    value = c(0, .2, 1, 1, 1.5, 3))
  fn <- PlotCircleLollipop
  env <- new.env(parent = environment(fn))
  env$tapply <- function(...) stop("split original scores twice")
  environment(fn) <- env
  observed <- numeric()
  original <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, ...) {
    observed <<- c(observed, y)
    original(x, y, ...)
  }, .package = "circlize")
  fn(d, group_levels = c("B", ""), value_scale = "group", top_n = 2L,
    show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)
  expect_identical(observed, c(1, .25, 1, .2))
})

test_that("circular top rows avoid copying unselected data.table columns", {
  skip_if_not_installed("data.table")
  d <- data.frame(group = rep(c("A", "B"), each = 3L), name = letters[1:6], value = 1:6)
  x <- data.table::as.data.table(d)
  x$unused <- lapply(seq_len(nrow(x)), function(i) raw(3000L))
  fn <- PlotCircleLollipop
  env <- new.env(parent = environment(fn))
  env$as.data.frame <- function(x, ...) {
    if (inherits(x, "data.table") && "unused" %in% names(x)) stop("copied unused circular plot columns")
    base::as.data.frame(x, ...)
  }
  environment(fn) <- env
  local_mocked_bindings(circos.initialize = function(...) stop("drawing started"), .package = "circlize")
  expect_error(fn(x, top_n = 2, show_labels = FALSE), "drawing started")
})

test_that("circular lollipop PDF export draws one page", {
  d <- data.frame(group = c("A", "B", "B"), name = letters[1:3], value = 1:3)
  path <- withr::local_tempfile(fileext = ".pdf")
  invisible(capture.output(PlotCircleLollipop(d, show_labels = FALSE, show_links = FALSE,
                                               filename = path)))
  bytes <- readBin(path, "raw", n = file.info(path)$size)
  expect_length(grepRaw("/Type /Page[[:space:]/]", bytes, all = TRUE), 1L)
})

test_that("circular lollipop groups reject SPSS user-missing codes", {
  skip_if_not_installed("haven")
  d <- data.frame(group = haven::labelled_spss(c(1, 99, 2), na_values = 99),
                  name = letters[1:3], value = 1:3)
  local_mocked_bindings(circos.initialize = function(...) stop("drawing started"), .package = "circlize")
  expect_error(PlotCircleLollipop(d, show_labels = FALSE), "Group labels must not be missing")
  expect_error(PlotCircleLollipop(d[c(1L, 3L), ], show_labels = FALSE), "drawing started")
})

test_that("circle integer64 scales assign the numeric value column once", {
  skip_if_not_installed("bit64")
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = rep(letters[1:4], each = 4L), name = paste0("item-", seq_len(16L)),
    value = bit64::as.integer64("9007199254740992") + bit64::as.integer64(rep(1:4, 4L)))
  fn <- PlotCircleLollipop
  env <- new.env(parent = environment(fn))
  writes <- 0L
  env[["$<-"]] <- function(x, name, value) {
    column <- as.character(substitute(name))
    if (is.data.frame(x) && identical(column, "value")) {
      writes <<- writes + 1L
      if (writes > 1L) stop("assigned the numeric value twice")
    }
    do.call(base::`$<-`, list(x, column, value))
  }
  environment(fn) <- env
  observed <- numeric()
  original <- circlize::circos.points
  testthat::local_mocked_bindings(circos.points = function(x, y, ...) {
    observed <<- c(observed, y)
    original(x, y, ...)
  }, .package = "circlize")
  for (mode in c("group", "top_n")) {
    writes <- 0L
    observed <- numeric()
    draw <- function(f) f(d, value_scale = mode, top_n = 3L, show_labels = FALSE,
      show_links = FALSE, show_yaxis = FALSE)
    draw(PlotCircleLollipop)
    expected <- observed
    observed <- numeric()
    draw(fn)
    expect_identical(observed, expected)
    expect_identical(writes, 1L)
  }
})

test_that("circular sector scaling computes both bounds together", {
  skip_if_not_installed("circlize")
  d <- data.frame(group = rep(c("A", "B"), each = 4L),
    name = rep(letters[1:4], 2L), value = c(2, 4, NA, 9, 1, 3, 6, 10))
  fn <- PlotCircleLollipop
  env <- new.env(parent = environment(fn))
  env$min <- function(..., na.rm = FALSE) {
    x <- list(...)
    input <- as.list(substitute(list(...)))[-1L]
    if (na.rm && length(x) == 1L && length(x[[1L]]) > 1L &&
        !identical(input[[1L]], quote(numeric_values)))
      stop("scanned circular sector values for a single endpoint")
    base::min(..., na.rm = na.rm)
  }
  environment(fn) <- env
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  for (mode in c("group", "top_n")) {
    expect_no_error(fn(d, group_col = "group", value_scale = mode, top_n = 3L,
      show_labels = FALSE, show_yaxis = FALSE, show_links = FALSE))
  }
})

test_that("circular top row counts validate before reading observations", {
  for (bad in list(NA, -1, .5, matrix(1), 2^31)) {
    expect_error(PlotCircleLollipop(stop("observations evaluated"), top_n = bad), "top_n")
  }
})

test_that("ordinary circle scores skip conversion failure masks", {
  values <- c(1, 2, NA_real_, 4)
  d <- data.frame(group = rep(c("A", "B"), each = 2), name = letters[1:4], value = values)
  fn <- PlotCircleLollipop
  environment(fn) <- list2env(list(is.na = function(x) {
    if (identical(x, values)) stop("numeric score missing rescan")
    base::is.na(x)
  }), parent = environment(fn))
  local_mocked_bindings(circos.initialize = function(...) stop("drawing reached"),
    .package = "circlize")
  expect_error(fn(d, show_labels = FALSE), "drawing reached")
})

test_that("circle top rankings convert only selected tibble columns", {
  d <- tibble::tibble(group = rep(c("A", "B"), each = 3), name = letters[1:6],
    value = c(1L, 3L, 2L, 8L, 5L, 4L), unrelated = letters[7:12])
  fn <- PlotCircleLollipop
  environment(fn) <- list2env(list(as.data.frame = function(x, ...) {
    if (inherits(x, "tbl_df") && "unrelated" %in% names(x))
      stop("irrelevant circle columns converted")
    base::as.data.frame(x, ...)
  }), parent = environment(fn))
  local_mocked_bindings(circos.initialize = function(...) stop("drawing reached"), .package = "circlize")
  expect_error(fn(d, top_n = 2, show_labels = FALSE), "drawing reached")
})

test_that("circular group scaling avoids expanding original labels", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = rep(c("", "B"), each = 3L), name = letters[1:6],
    value = c(0, .2, 1, 1, 1.5, 3))
  fn <- PlotCircleLollipop
  env <- new.env(parent = environment(fn))
  env$split <- function(x, f, ...) {
    if (is.character(f) && length(f) == nrow(d)) stop("expanded original group labels")
    base::split(x, f, ...)
  }
  environment(fn) <- env
  observed <- numeric()
  original <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, ...) {
    observed <<- c(observed, y)
    original(x, y, ...)
  }, .package = "circlize")
  fn(d, group_levels = c("B", ""), value_scale = "group", top_n = 2L,
    show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)
  expect_identical(observed, c(1, .25, 1, .2))
})

test_that("circular links keep complete feature codes without slicing", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = rep(c("B", "A"), each = 3L),
    name = rep(c("one", "two", "three"), 2L), value = rep(c(1, .6, .4), 2L))
  fn <- PlotCircleLollipop
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, i, ...) {
    if (is.atomic(x) && !missing(i) && is.logical(i) &&
        length(x) == nrow(d) && length(i) == nrow(d) && all(i)) {
      stop("copied complete feature codes")
    }
    base::"["(x, i, ...)
  }
  environment(fn) <- env
  expect_error(fn(d, show_labels = FALSE, show_links = TRUE, show_yaxis = FALSE), NA)
})

test_that("complete circular scores do not build an all-missing mask", {
  skip_if_not_installed("circlize")
  d <- data.frame(group = rep(c("A", "B"), each = 3L), name = letters[1:6],
    value = c(4, 2, 0, 6, 3, 2))
  fn <- PlotCircleLollipop
  env <- new.env(parent = environment(fn))
  env$all <- function(..., na.rm = FALSE) {
    if (identical(substitute(list(...)), quote(list(is.na(x))))) stop("scanned all scores for missingness")
    base::all(..., na.rm = na.rm)
  }
  environment(fn) <- env
  seen <- numeric()
  original <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, ...) {
    seen <<- c(seen, y)
    original(x, y, ...)
  }, .package = "circlize")
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  fn(d, value_scale = "group", show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)
  expect_identical(seen, c(1, .5, 0, 1, .25, 0))
})

test_that("ordinary circular groups use one sector encoding", {
  skip_if_not_installed("circlize")
  d <- data.frame(group = rep(c("right", "left"), 12L), name = letters[1:24],
    value = seq(.1, .9, length.out = 24L))
  original <- vctrs::vec_match
  local_mocked_bindings(vec_match = function(needles, haystack, ...) {
    if (identical(needles, d$group)) stop("looked up the plain circular group codes twice")
    original(needles, haystack, ...)
  }, .package = "vctrs")
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  expect_no_error(PlotCircleLollipop(d, value_scale = "group",
    show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE))
})

test_that("circular stems and points reuse sector row positions", {
  skip_if_not_installed("circlize")
  d <- data.frame(group = rep(c("b", "a"), each = 4L),
    name = letters[1:8], value = seq(.1, .8, by = .1))
  fn <- PlotCircleLollipop
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, i, ...) {
    if (identical(substitute(i), quote(sector_rows[[sector_id]])) && is.data.frame(x))
      stop("copied an entire circle lollipop sector frame")
    base::"["(x, i, ...)
  }
  environment(fn) <- env
  points <- numeric()
  original <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, ...) {
    points <<- c(points, y)
    original(x, y, ...)
  }, .package = "circlize")
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  fn(d, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)
  expect_equal(sort(points), d$value)
})

test_that("default circular groups use encoded sectors through top selection", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = rep(c("right", "", "left"), 3L),
    name = letters[1:9], value = c(3, 7, 1, 9, 8, 2, 6, 2, 4))
  fn <- PlotCircleLollipop
  environment(fn) <- list2env(list(factor = function(x, levels, ...) {
    if (identical(deparse(substitute(x)), "df$group") && identical(levels, c("right", "", "left")))
      stop("recreated circular group factors from displayed row labels")
    base::factor(x, levels = levels, ...)
  }), parent = environment(fn))
  seen <- numeric()
  original <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, ...) {
    seen <<- c(seen, y)
    original(x, y, ...)
  }, .package = "circlize")
  draw <- function(f) f(d, top_n = 2L, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)
  draw(fn)
  optimized <- seen
  seen <- numeric()
  draw(PlotCircleLollipop)
  expect_identical(optimized, seen)
  expect_length(optimized, 6L)
})

test_that("circular sectors drop unused levels through their factor codes", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = ordered(rep(c("B", "A"), 6L), levels = c("B", "unused", "A")),
    name = letters[1:12], value = seq(.2, .8, length.out = 12L))
  fn <- PlotCircleLollipop
  environment(fn) <- list2env(list(droplevels = function(x, ...) {
    if (is.factor(x) && "unused" %in% levels(x))
      stop("re-encoded circular factor names to drop unused groups")
    base::droplevels(x, ...)
  }), parent = environment(fn))
  expect_no_error(fn(d, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE))
})

test_that("distinct circular group labels skip duplicate masks", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = rep(c("A", "B"), each = 3L), name = letters[1:6],
                  value = c(.0, .2, 1, 1, 1.5, 3))
  observed <- numeric()
  original <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, ...) {
    observed <<- c(observed, y)
    original(x, y, ...)
  }, .package = "circlize")
  draw <- function(f, ...) {
    observed <<- numeric()
    f(d, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE, ...)
    observed
  }
  f <- PlotCircleLollipop
  environment(f) <- list2env(list(duplicated = function(x, ...) {
    if (identical(substitute(x), quote(group_labels)))
      stop("allocated duplicate masks for distinct circular labels")
    base::duplicated(x, ...)
  }), parent = environment(f))
  expect_identical(draw(f), draw(PlotCircleLollipop))
})

test_that("circular complete scores use scalar group extrema", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = rep(c("A", "B"), each = 3L), name = letters[1:6],
                  value = c(.0, .2, 1, 1, 1.5, 3))
  observed <- numeric()
  original <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, ...) {
    observed <<- c(observed, y)
    original(x, y, ...)
  }, .package = "circlize")
  draw <- function(f, ...) {
    observed <<- numeric()
    f(d, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE, ...)
    observed
  }
  f <- PlotCircleLollipop
  environment(f) <- list2env(list(range = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("rebuilt a range for complete circular scores")
    base::range(x, ...)
  }), parent = environment(f))
  expect_identical(draw(f, value_scale = "group"), c(0, .2, 1, 0, .25, 1))
  expect_identical(draw(f, value_scale = "top_n"), draw(PlotCircleLollipop, value_scale = "top_n"))
})

test_that("circular numeric scores check infinity with scalar extrema", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = rep(c("A", "B"), each = 3L), name = letters[1:6],
                  value = c(.0, .2, 1, 1, 1.5, 3))
  observed <- numeric()
  original <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, ...) {
    observed <<- c(observed, y)
    original(x, y, ...)
  }, .package = "circlize")
  draw <- function(f, ...) {
    observed <<- numeric()
    f(d, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE, ...)
    observed
  }
  f <- PlotCircleLollipop
  environment(f) <- list2env(list(is.infinite = function(x) {
    if (identical(substitute(x), quote(numeric_values))) stop("allocated a mask for circular infinite scores")
    base::is.infinite(x)
  }), parent = environment(f))
  expect_identical(draw(f), draw(PlotCircleLollipop))
  d$value[2L] <- -Inf
  expect_error(draw(f), "finite scores or missing values")
  d$value[] <- NA_real_
  expect_error(draw(f), "at least one finite score")
})

test_that("circular distinct ordinary groups avoid duplicate masks", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = c("z", "a", "q", "d"), name = letters[1:4], value = c(1, 6, 3, 7))
  fn <- PlotCircleLollipop
  environment(fn) <- list2env(list(duplicated = function(x, ...) {
    if (identical(substitute(x), quote(group_ids))) stop("built a duplicate mask for distinct circular groups")
    base::duplicated(x, ...)
  }), parent = environment(fn))
  run <- function(f) suppressMessages(f(d, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE))
  expect_identical(run(fn), run(PlotCircleLollipop))
})

test_that("circular scores and groups are reused when no top count is active", {
  skip_if_not_installed("circlize")
  d <- data.frame(group = rep(c("A", "B"), each = 10L), name = letters[1:20],
                  value = seq(0.1, 0.9, length.out = 20L))
  fn <- PlotCircleLollipop
  environment(fn) <- list2env(list(`[` = function(x, i, ...) {
    if (identical(substitute(i), quote(selected)) && length(i) == nrow(d) &&
        as.character(substitute(x))[1L] %in% c("group_ids", "numeric_values"))
      stop("gathered all circular plot rows through a selected index")
    call <- sys.call()
    call[[1L]] <- base::`[`
    eval(call, parent.frame())
  }), parent = environment(fn))
  local_mocked_bindings(circos.initialize = function(...) stop("circular layout reached"), .package = "circlize")
  expect_error(fn(d, show_labels = FALSE, show_links = FALSE), "circular layout reached")
  expect_error(fn(d, top_n = 4L, show_labels = FALSE, show_links = FALSE), "circular layout reached")
})

test_that("circular score spans retain partly and wholly missing groups", {
  skip_if_not_installed("circlize")
  d <- data.frame(group = rep(c("A", "B"), each = 4L), name = letters[1:8],
                  value = c(1, NA_real_, 5, 9, rep(NA_real_, 4L)))
  fn <- PlotCircleLollipop
  environment(fn) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(x)) && length(x) == 4L)
      stop("scanned missing flags for a circular score range")
    base::is.na(x)
  }), parent = environment(fn))
  local_mocked_bindings(circos.initialize = function(...) stop("circular layout reached"), .package = "circlize")
  expect_error(fn(d, value_scale = "group", show_labels = FALSE), "circular layout reached")
  expect_error(fn(d, value_scale = "top_n", show_labels = FALSE, top_n = 2L), "circular layout reached")
})

test_that("unfiltered circular scales reuse their displayed groups", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = rep(c("b", "a"), 3L), name = letters[1:6], value = c(1, 2, 3, 5, 9, 6))
  f <- PlotCircleLollipop
  environment(f) <- list2env(list(split = function(x, f, ...) {
    if (identical(substitute(f), quote(original_group))) stop("resplit unfiltered circular groups")
    base::split(x, f, ...)
  }), parent = environment(f))
  points <- numeric()
  draw <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, ...) {
    points <<- c(points, y)
    draw(x, y, ...)
  }, .package = "circlize")
  f(d, value_scale = "group", show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)
  expect_equal(points, c(0, .25, 1, 0, .75, 1))
})

test_that("one circular sector skips membership comparisons", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = "A", name = c("a", "a", "b", "b"), value = c(.2, .3, .4, .5))
  f <- PlotCircleLollipop
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(df$name))) stop("looked up shared features inside one sector")
    base::unique(x, ...)
  }), parent = environment(f))
  colors <- character()
  draw <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, col, ...) {
    colors <<- c(colors, col)
    draw(x, y, col = col, ...)
  }, .package = "circlize")
  f(d, show_labels = FALSE, show_links = TRUE, show_yaxis = FALSE, unique_color = "navy")
  expect_length(colors, 4L)
  expect_true(all(colors == "navy"))
})

test_that("circular top selection skips grouping for one sector", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = "single", name = letters[1:4], value = c(.4, .7, .7, .3))
  group_by <- dplyr::group_by
  local_mocked_bindings(group_by = function(.data, ...) {
    if (identical(names(.data), c("group", "score", "row_id"))) stop("grouped one circular sector")
    group_by(.data, ...)
  }, .package = "dplyr")
  seen <- numeric()
  draw <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, ...) {
    seen <<- c(seen, y)
    draw(x, y, ...)
  }, .package = "circlize")
  PlotCircleLollipop(d, top_n = 3L, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)
  expect_identical(seen, c(.7, .7, .4))
})

test_that("circular feature memberships use exact packed sector keys", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = rep(c("left", "right"), each = 4L),
    name = c("shared", "shared", "private-left", NA, "shared", "private-right", "private-right", NA),
    value = seq(.1, .8, by = .1))
  orig <- vctrs::vec_unique
  local_mocked_bindings(vec_unique = function(x, ...) {
    if (is.data.frame(x) && identical(names(x), c("feature", "sector")))
      stop("built full circular feature-sector rows")
    orig(x, ...)
  }, .package = "vctrs")
  actual <- character()
  draw <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, col, ...) {
    actual <<- c(actual, col)
    draw(x, y, col = col, ...)
  }, .package = "circlize")
  PlotCircleLollipop(d, show_labels = FALSE, show_yaxis = FALSE, show_links = FALSE,
                     common_color = "red", unique_color = "black")
  expect_identical(actual, c("red", "red", "black", "black", "red", "black", "black", "black"))
})

test_that("circular row splitting follows angular gap validation", {
  fn <- PlotCircleLollipop
  environment(fn) <- list2env(list(split = function(...) stop("grouped rows before validating gaps")),
    parent = environment(fn))
  d <- data.frame(group = rep(c("A", "B", "C"), each = 3L),
    name = letters[1:9], value = seq_len(9L))
  expect_error(fn(d, gap_after = 140, gap_between = 120), "positive angular span")
})

test_that("a repeated circular group reads the first key without scanning duplicates", {
  withr::local_pdf(NULL)
  d <- data.frame(group = "solo", name = c("one", "two", "three"), value = 1:3)
  fn <- PlotCircleLollipop
  environment(fn) <- list2env(list(duplicated = function(x, ...) {
    if (identical(substitute(x), quote(group_ids))) stop("masked every repeated circular group")
    base::duplicated(x, ...)
  }), parent = environment(fn))
  expect_no_error(fn(d, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE))
  d$group <- NA_character_
  expect_error(fn(d, show_labels = FALSE), "must not be missing")
})

test_that("one sector draws the same points without splitting rows", {
  withr::local_pdf(NULL)
  d <- data.frame(group = "solo", name = letters[1:4], value = c(3, 1, 2, 4))
  fn <- PlotCircleLollipop
  environment(fn) <- list2env(list(split = function(x, f, ...) {
    if (identical(substitute(f), quote(df$group))) stop("split one circular sector before drawing")
    base::split(x, f, ...)
  }), parent = environment(fn))
  drawn <- list()
  points <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, ...) {
    drawn[[length(drawn) + 1L]] <<- list(x = x, y = y)
    points(x, y, ...)
  }, .package = "circlize")
  run <- function(f, mode) {
    drawn <<- list()
    f(d, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE, value_scale = mode)
    drawn
  }
  expect_identical(run(fn, "none"), run(PlotCircleLollipop, "none"))
  expect_identical(run(fn, "group"), run(PlotCircleLollipop, "group"))
})

test_that("circular collision labels reuse requested-level match positions", {
  withr::local_pdf(NULL)
  fn <- PlotCircleLollipop
  matches <- 0L
  environment(fn) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(ids))) matches <<- matches + 1L
    base::is.na(x)
  }), parent = environment(fn))
  d <- data.frame(group = rep(c(1, 1 + .Machine$double.eps), each = 3L),
    value = seq(.1, .6, by = .1), name = letters[1:6])
  expect_no_error(fn(d, group_levels = unique(d$group), show_labels = FALSE, show_yaxis = FALSE, show_links = FALSE))
  expect_identical(matches, 1L)
})

test_that("complete integer64 score ranges skip all-missing checks on rows", {
  fn <- PlotCircleLollipop
  environment(fn) <- list2env(list("is.na" = function(x) {
    if (identical(substitute(x), quote(reference)) && inherits(x, "integer64") && !anyNA(x)) stop("unexpected is.na in PlotCircleLollipop")
    base::is.na(x)
  }), parent = environment(fn))
  skip_if_not_installed("bit64")
  values <- bit64::as.integer64(c("9007199254740993", "9007199254740994", "9007199254740995"))
  d <- data.frame(group = rep("A", 3L), term = c("x", "y", "z"), score = values)
  withr::local_pdf(NULL)
  values <- numeric()
  local_mocked_bindings(circos.points = function(x, y, ...) values <<- c(values, y),
    .package = "circlize")
  run <- function(f) {
    values <<- numeric()
    f(d, group_col = "group", name_col = "term", value_col = "score",
      value_scale = "group", show_labels = FALSE,
      show_links = FALSE, show_yaxis = FALSE)
    values
  }
  expect_identical(run(fn), run(PlotCircleLollipop))
  expect_equal(sort(run(fn)), c(0, .5, 1))
})

test_that("single circular rank group keeps all reference rows for scaling", {
  fn <- PlotCircleLollipop
  environment(fn) <- list2env(list("split" = function(x, ...) {
    if (identical(substitute(x), quote(seq_along(group_ids))) && length(x) > 100L) stop("unexpected split in PlotCircleLollipop")
    base::split(x, ...)
  }), parent = environment(fn))
  d <- data.frame(group = "A", term = paste0("g", 1:140), score = 1:140)
  withr::local_pdf(NULL)
  values <- numeric()
  local_mocked_bindings(circos.points = function(x, y, ...) values <<- c(values, y),
    .package = "circlize")
  run <- function(f) {
    values <<- numeric()
    f(d, group_col = "group", name_col = "term", value_col = "score",
      value_scale = "group", top_n = 5L, show_labels = FALSE,
      show_links = FALSE, show_yaxis = FALSE)
    values
  }
  expect_identical(run(fn), run(PlotCircleLollipop))
  expect_equal(sort(run(fn)), (135:139) / 139)
})

test_that("circular scores require an explicit conversion from time units", {
  skip_if_not_installed("circlize")
  d <- data.frame(group = c("A", "A"), name = c("x", "y"))
  for (score in list(as.Date("2000-01-01") + 0:1,
                     as.POSIXct("2000-01-01", tz = "UTC") + 0:1,
                     as.difftime(c(1, 2), units = "hours"))) {
    d$value <- score
    expect_error(PlotCircleLollipop(d), "value.*convert time values explicitly")
  }
})

test_that("circular links read shared row positions without copying feature frames", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = c("A", "A", "B", "B", "B"),
                  name = c("x", "y", "x", "y", "x"), value = seq_len(5) / 5)
  fn <- PlotCircleLollipop
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, ...) {
    if (identical(substitute(x), quote(common_genes)))
      stop("copied per-feature frame")
    base::`[`(x, ...)
  }
  environment(fn) <- env
  links <- list()
  local_mocked_bindings(circos.link = function(sector.index1, point1, sector.index2, point2, ...) {
    links[[length(links) + 1L]] <<- list(sector.index1, point1, sector.index2, point2)
    invisible(NULL)
  }, .package = "circlize")
  fn(d, show_labels = FALSE, show_yaxis = FALSE)
  expect_identical(links, list(list("A", .25, "B", .5 / 3),
                               list("A", .25, "B", 2.5 / 3),
                               list("A", .75, "B", .5)))
})

test_that("circle rejects matrix-valued group, feature and color fields", {
  d <- data.frame(group = c("A", "B"), name = c("a", "b"), value = c(0.2, 0.7),
                  paint = c("red", "blue"))
  for (col in c("group", "name", "paint")) {
    invalid <- d
    invalid[[col]] <- I(cbind(d[[col]], d[[col]]))
    expect_error(PlotCircleLollipop(invalid, color_col = "paint"),
                 paste0("Column '", col, "' must contain one-dimensional values."), fixed = TRUE)
  }
})

test_that("Select the first maximum of one circular ranking sector", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = "A", name = c("missing", "low", "first", "also"),
                  value = c(NA, 0.25, 0.75, 0.75))
  labels <- character()
  local_mocked_bindings(circos.text = function(x, y, labels, ...) {
    captured <<- c(captured, labels)
  }, .package = "circlize")
  captured <- character()
  local_mocked_bindings(slice_max = function(...) stop("ranked all circular scores"),
                        .package = "dplyr")
  PlotCircleLollipop(d, top_n = 1L, show_yaxis = FALSE, show_links = FALSE)
  expect_true("first" %in% captured)
  expect_false("also" %in% captured)
})

test_that("Reuse the complete reference score vector of one circular sector", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  f <- PlotCircleLollipop
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(numeric_values)) && !missing(i) && length(x) == length(i))
      stop("sliced all original circular scores")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(group = "a", name = paste0("g", 1:50), value = seq_len(50L))
  seen <- numeric()
  local_mocked_bindings(circos.points = function(x, y, ...) seen <<- c(seen, y), .package = "circlize")
  f(d, value_scale = "group", top_n = 3L, show_labels = FALSE, show_yaxis = FALSE, show_links = FALSE)
  expect_equal(sort(seen), (47:49) / 49)
})

test_that("Use one direct sector code for a large constant simple group", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = rep("one", 1800L), name = paste0("g", 1:1800), value = 1:1800)
  original <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(group_input))) stop("hashed a uniform circle sector")
    original(x, ...)
  }, .package = "vctrs")
  expect_no_error(PlotCircleLollipop(d, top_n = 1L, show_labels = FALSE, show_yaxis = FALSE,
                                   show_links = FALSE))
})

test_that("Already-ranked circular sectors keep their leading scores", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  n <- 8500L
  d <- data.frame(group = "A", name = paste0("v", seq_len(n)),
                  value = rev(seq_len(n)) / n)
  seen <- numeric()
  dots <- circlize::circos.points
  testthat::local_mocked_bindings(circos.points = function(x, y, ...) {
    seen <<- c(seen, y)
    dots(x, y, ...)
  }, .package = "circlize")
  testthat::local_mocked_bindings(slice_max = function(...) {
    stop("reranked an already sorted circular sector")
  }, .package = "dplyr")
  PlotCircleLollipop(d, top_n = 5L, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)
  expect_identical(seen, d$value[1:5])
})

test_that("Unique circular features never build membership counts", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = rep(c("A", "B"), each = 40L),
                  name = c(paste0("feature", 1:79), NA_character_),
                  value = seq_len(80L) / 81)
  f <- PlotCircleLollipop
  environment(f) <- list2env(list(tabulate = function(bin, nbins, ...) {
    if (identical(substitute(bin), quote(members))) stop("counted globally unique circular features")
    base::tabulate(bin, nbins, ...)
  }), parent = environment(f))
  testthat::local_mocked_bindings(circos.link = function(...) stop("drew a spurious shared link"),
                                 .package = "circlize")
  expect_no_error(f(d, show_labels = FALSE, show_links = TRUE, show_yaxis = FALSE))
})

test_that("Cross-sector memberships use integer keys without changing links", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = rep(c("A", "B"), each = 3L),
                  name = c("same", "same", "exclusive", "same", "other", NA_character_),
                  value = 1:6 / 7)
  f <- PlotCircleLollipop
  environment(f) <- list2env(list(duplicated = function(x, ...) {
    if (identical(substitute(x), quote(keys)) && !is.integer(x))
      stop("packed small membership keys as doubles")
    base::duplicated(x, ...)
  }), parent = environment(f))
  hits <- 0L
  local_mocked_bindings(circos.link = function(...) hits <<- hits + 1L, .package = "circlize")
  run <- function(draw) {
    hits <<- 0L
    draw(d, show_labels = FALSE, show_links = TRUE, show_yaxis = FALSE)
    hits
  }
  expect_identical(run(f), run(PlotCircleLollipop))
  expect_gt(hits, 0L)
})

test_that("Top one circular integer64 item keeps the exact greatest score and first tie", {
  skip_if_not_installed("circlize")
  skip_if_not_installed("bit64")
  withr::local_pdf(NULL)
  score <- bit64::as.integer64("9007199254740992") + bit64::as.integer64(c(1, 3, 3, 2))
  d <- data.frame(group = "a", name = c("less", "first maximum", "second maximum", "other"),
                  value = score)
  seen <- character()
  local_mocked_bindings(circos.text = function(x, y, labels, ...) {
    seen <<- c(seen, labels)
  }, .package = "circlize")
  local_mocked_bindings(slice_max = function(...) stop("ranked every circular integer64 score"),
                        .package = "dplyr")
  expect_no_error(PlotCircleLollipop(d, top_n = 1L, show_links = FALSE, show_labels = TRUE,
                                   show_yaxis = FALSE))
  expect_identical(intersect(seen, d$name), "first maximum")
})

test_that("Circular ranking uses native sector codes in the requested factor order", {
  withr::local_pdf(NULL)
  d <- data.frame(group = ordered(rep(c("second", "first"), each = 5L),
    c("first", "unused", "second")), name = letters[1:10], value = c(3, 8, 7, 1, 5, 9, 6, 10, 4, 2))
  fn <- PlotCircleLollipop
  environment(fn) <- list2env(list(factor = function(x, ...) {
    if (identical(substitute(x), quote(df$group))) stop("rebuilt circular sectors from factor labels")
    base::factor(x, ...)
  }), parent = environment(fn))
  original <- circlize::circos.points
  drawn <- list()
  local_mocked_bindings(circos.points = function(x, y, ...) {
    drawn[[length(drawn) + 1L]] <<- list(x = x, y = y)
    original(x, y, ...)
  }, .package = "circlize")
  run <- function(f) {
    drawn <<- list()
    f(d, top_n = 2L, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)
    drawn
  }
  expect_identical(run(fn), run(PlotCircleLollipop))
})

test_that("Same-sign circular integer64 sectors need no overflow-limit conversion", {
  skip_if_not_installed("bit64")
  withr::local_pdf(NULL)
  values <- bit64::as.integer64(c("9007199254740992", "9007199254740993", "9007199254740995",
                                   "-9007199254740999", "-9007199254740997", "-9007199254740995"))
  d <- data.frame(group = rep(c("positive", "negative"), each = 3L), name = letters[1:6], value = values)
  convert <- bit64::as.integer64
  local_mocked_bindings(as.integer64 = function(x, ...) {
    if (identical(x, "9223372036854775807")) stop("decoded the integer64 overflow cap without a mixed sign")
    convert(x, ...)
  }, .package = "bit64")
  expect_no_error(PlotCircleLollipop(d, value_scale = "group", show_labels = FALSE,
                                    show_links = FALSE, show_yaxis = FALSE))
})

test_that("One complete circular sector reuses displayed values in both scaling modes", {
  withr::local_pdf(NULL)
  d <- data.frame(group = "same", name = letters[1:6], value = c(1, 9, 4, 5, 6, 2))
  f <- PlotCircleLollipop
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (!missing(i) && identical(substitute(x), quote(df$value)) &&
        identical(substitute(i), quote(rows)) && length(i) == length(x))
      stop("sliced the complete circular score vector")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  original <- circlize::circos.points
  drawn <- numeric()
  local_mocked_bindings(circos.points = function(x, y, ...) {
    drawn <<- c(drawn, y)
    original(x, y, ...)
  }, .package = "circlize")
  run <- function(fn, scale) {
    drawn <<- numeric()
    fn(d, value_scale = scale, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)
    drawn
  }
  for (scale in c("group", "top_n")) expect_identical(run(f, scale), run(PlotCircleLollipop, scale))
})

test_that("Ascending circular scores give the same top observations without ranking a table", {
  skip_if_not_installed("circlize")
  n <- 8200L
  d <- data.frame(group = "A", name = paste0("obs", seq_len(n)), value = seq_len(n) / 10)
  withr::local_pdf(NULL)
  drawn <- list()
  original <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, ...) {
    drawn[[length(drawn) + 1L]] <<- cbind(x, y)
    original(x, y, ...)
  }, .package = "circlize")
  draw <- function(x) PlotCircleLollipop(x, top_n = 4L, value_scale = "top_n",
    show_labels = FALSE, show_yaxis = FALSE, show_links = FALSE)
  draw(d[n:1L, , drop = FALSE])
  want <- drawn
  drawn <- list()
  local_mocked_bindings(slice_max = function(...) stop("ranked an already ascending circular sector"),
                        .package = "dplyr")
  draw(d)
  expect_identical(drawn, want)
  expect_length(drawn, 4L)
})

test_that("Tied scores keep the first requested circular entries", {
  skip_if_not_installed("circlize")
  d <- data.frame(group = "A", name = sprintf("row%05d", 1:9000), value = 3.5)
  withr::local_pdf(NULL)
  seen <- character()
  local_mocked_bindings(circos.text = function(x, y, labels, ...) {
    seen <<- c(seen, labels)
  }, .package = "circlize")
  local_mocked_bindings(slice_max = function(...) stop("ranked tied circular scores"), .package = "dplyr")
  PlotCircleLollipop(d, top_n = 4L, show_labels = TRUE, show_links = FALSE, show_yaxis = FALSE)
  expect_identical(intersect(seen, d$name), d$name[1:4])
})

test_that("One feature present in every circular sector keeps its shared colour", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  n <- 1040L
  d <- data.frame(group = rep(c("first", "second"), each = n / 2L),
                  name = "shared feature", value = seq_len(n) / n)
  count <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(df$name))) stop("grouped copies of one circular feature")
    count(x, ...)
  }, .package = "vctrs")
  colors <- character()
  local_mocked_bindings(circos.points = function(x, y, col, ...) {
    colors <<- c(colors, col)
  }, circos.lines = function(...) NULL, .package = "circlize")
  PlotCircleLollipop(d, show_labels = FALSE, show_links = FALSE,
                     show_yaxis = FALSE, common_color = "firebrick")
  expect_identical(colors, rep.int("firebrick", n))
})

test_that("Ordered distinct circular names retain the unique feature colour", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  n <- 1050L
  d <- data.frame(group = rep(c("A", "B"), each = n / 2L),
                  name = sprintf("feature%05d", seq_len(n)), value = seq_len(n) / n)
  ids <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(df$name))) stop("grouped ordered distinct circular features")
    ids(x, ...)
  }, .package = "vctrs")
  colors <- character()
  local_mocked_bindings(circos.points = function(x, y, col, ...) {
    colors <<- c(colors, col)
  }, circos.lines = function(...) NULL, .package = "circlize")
  PlotCircleLollipop(d, show_labels = FALSE, show_links = FALSE,
                     show_yaxis = FALSE, unique_color = "blue")
  expect_identical(colors, rep.int("blue", n))
})

test_that("Numeric circular sector runs preserve display order", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  n <- 1200L
  d <- data.frame(group = rep(c(9, 2, -3), each = n / 3L),
                  name = paste0("feature", seq_len(n)), value = seq_len(n) / n)
  sectors <- character()
  initialize <- circlize::circos.initialize
  testthat::local_mocked_bindings(circos.initialize = function(factors, ...) {
    sectors <<- levels(factors)
    initialize(factors, ...)
  }, .package = "circlize")
  ids <- vctrs::vec_group_id
  testthat::local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(group_input))) stop("hashed consecutive numeric circular sectors")
    ids(x, ...)
  }, .package = "vctrs")
  PlotCircleLollipop(d, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE,
                     top_n = 3L)
  expect_identical(sectors, c("9", "2", "-3"))
})

test_that("Complete repeated circular features retain their shared colours", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  f <- PlotCircleLollipop
  environment(f) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(df$name))) stop("allocated a complete circle feature mask")
    base::is.na(x)
  }), parent = environment(f))
  colors <- character()
  testthat::local_mocked_bindings(circos.points = function(x, y, col, ...) {
    colors <<- c(colors, col)
  }, circos.lines = function(...) NULL, .package = "circlize")
  d <- data.frame(group = c("left", "left", "left", "right", "right", "right"),
                  name = c("shared", "left", "left", "shared", "right", "new"),
                  value = seq_len(6L) / 7)
  draw <- function(fn) fn(d, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE,
                          common_color = "firebrick", unique_color = "steelblue")
  draw(PlotCircleLollipop)
  want <- colors
  colors <- character()
  draw(f)
  expect_identical(colors, want)
  expect_identical(sum(colors == "firebrick"), 2L)
})

test_that("Repeated ascending circular scores keep stable top feature names", {
  v <- rep(c(0.1, .2, .5, .7), c(2500L, 2100L, 5000L, 12L))
  d <- data.frame(group = "one", name = paste0("c", seq_along(v)), value = v)
  withr::local_pdf(NULL)
  drawn <- list()
  draw_text <- circlize::circos.text
  local_mocked_bindings(circos.text = function(x, y, labels, ...) {
    drawn[[length(drawn) + 1L]] <<- labels
    draw_text(x, y, labels, ...)
  }, .package = "circlize")
  run <- function() PlotCircleLollipop(d, top_n = 20L, show_yaxis = FALSE, show_links = FALSE)
  run()
  expected <- drawn
  drawn <- list()
  local_mocked_bindings(slice_max = function(...) stop("ranked the full circular tied score table"),
                        .package = "dplyr")
  run()
  expect_identical(drawn, expected)
  expect_setequal(unlist(drawn)[startsWith(unlist(drawn), "c")],
                  d$name[head(order(v, decreasing = TRUE), 20L)])
})

test_that("Complete logical circular sector rows preserve appearance order", {
  g <- rep(c(TRUE, FALSE, TRUE), 435L)
  d <- data.frame(group = g, name = paste0("id", seq_along(g)), value = seq_along(g))
  withr::local_pdf(NULL)
  drawn <- list()
  points <- circlize::circos.points
  local_mocked_bindings(circos.points = function(x, y, ...) {
    drawn[[length(drawn) + 1L]] <<- cbind(x, y)
    points(x, y, ...)
  }, .package = "circlize")
  run <- function() PlotCircleLollipop(d, top_n = 4L, show_labels = FALSE, show_yaxis = FALSE,
                                      show_links = FALSE)
  run()
  expected <- drawn
  drawn <- list()
  group_ids <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(group_input)) && length(x) == nrow(d))
      stop("hashed complete logical circular sectors")
    group_ids(x, ...)
  }, .package = "vctrs")
  run()
  expect_length(drawn, 8L)
  expect_identical(drawn, expected)
})

test_that("Circular panels keep the original sector codes without matching all rows", {
  skip_if_not_installed("circlize")
  n <- 1100L
  d <- data.frame(group = ordered(rep(c("B", "A"), each = n / 2L),
                                  levels = c("A", "unused", "B")),
                  name = paste0("g", seq_len(n)), value = seq_len(n) / n)
  tmp <- tempfile(fileext = ".pdf")
  grDevices::pdf(tmp)
  on.exit({ grDevices::dev.off(); unlink(tmp) }, add = TRUE)
  run <- function() PlotCircleLollipop(d, value_scale = "group", show_labels = FALSE,
                                       show_yaxis = FALSE, show_links = FALSE)
  locate <- vctrs::vec_match
  local_mocked_bindings(vec_match = function(needles, haystack, ...) {
    if (identical(needles, d$group)) stop("matched every existing circular sector code")
    locate(needles, haystack, ...)
  }, .package = "vctrs")
  expect_no_error(run())
})

test_that("Contiguous circular sectors do not split the complete row vector", {
  skip_if_not_installed("circlize")
  n <- 1200L
  d <- data.frame(group = factor(rep(c("A", "B", "C"), each = 400L)),
                  name = sprintf("f%04d", seq_len(n)), value = seq_len(n) / n)
  f <- PlotCircleLollipop
  environment(f) <- list2env(list(split = function(x, f, ...) {
    if (identical(substitute(x), quote(seq_len(nrow(df)))))
      stop("split every row in contiguous circular sectors")
    base::split(x, f, ...)
  }), parent = environment(f))
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  expect_no_error(f(d, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE))
})

test_that("Circular text sectors encode consecutive values without hashing every row", {
  skip_if_not_installed("circlize")
  d <- data.frame(group = rep(c("second", "first", "last"), each = 400L),
                  name = paste0("feature", 1:1200), value = seq_len(1200L) / 1200)
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  group <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(x, d$group)) stop("hashed every contiguous circular text sector")
    group(x, ...)
  }, .package = "vctrs")
  expect_no_error(PlotCircleLollipop(d, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE))
})

test_that("Unscaled circular plots retain the validated data range", {
  skip_if_not_installed("circlize")
  n <- 150L
  d <- data.frame(group = rep(c("A", "B"), each = n / 2L), name = paste0("j", 1:n),
                  value = replace(seq(-.3, 1.4, length.out = n), c(6L, 10L), NA_real_))
  f <- PlotCircleLollipop
  environment(f) <- list2env(list(range = function(..., na.rm = FALSE, finite = FALSE) {
    args <- as.list(substitute(list(...)))[-1L]
    if (length(args) && identical(args[[1L]], quote(df$value)))
      stop("recomputed already validated circular score bounds")
    base::range(..., na.rm = na.rm, finite = finite)
  }), parent = environment(f))
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  draw <- function(fn) fn(d, value_scale = "none", show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE)
  expect_no_error(suppressWarnings(draw(f)))
})

test_that("Single-item circle sectors share the exact same center", {
  skip_if_not_installed("circlize")
  d <- data.frame(group = paste0("g", 1:8), name = paste0("item", 1:8),
                  value = seq_len(8L) / 10)
  original <- PlotCircleLollipop
  f <- original
  environment(f) <- list2env(list(seq_along = function(along.with) {
    if (identical(substitute(along.with), quote(rows)) && length(along.with) == 1L)
      stop("computed per-sector midpoint")
    base::seq_along(along.with)
  }), parent = environment(original))
  points <- circlize::circos.points
  mid <- numeric()
  local_mocked_bindings(circos.points = function(x, y, ...) {
    if (length(x)) mid <<- c(mid, x)
    points(x, y, ...)
  }, .package = "circlize")
  suppressMessages(f(d, show_labels = FALSE, value_scale = "none"))
  expect_identical(mid, rep(0.5, nrow(d)))
})

test_that("A single circular group scales against the validated full bounds", {
  skip_if_not_installed("circlize")
  d <- data.frame(group = "A", name = paste0("item", 1:8),
                  value = c(1, 9, 2, 3, 5, 7, 6, 4))
  f <- PlotCircleLollipop
  environment(f) <- list2env(list(min = function(..., na.rm = FALSE) {
    if (identical(substitute(list(...))[[2L]], quote(x))) stop("scanned the same circle sector")
    base::min(..., na.rm = na.rm)
  }), parent = environment(f))
  points <- circlize::circos.points
  heights <- numeric()
  local_mocked_bindings(circos.points = function(x, y, ...) {
    if (length(y)) heights <<- c(heights, y)
    points(x, y, ...)
  }, .package = "circlize")
  suppressMessages(f(d, top_n = 2L, show_labels = FALSE, value_scale = "group"))
  expect_equal(sort(heights), c(0.75, 1))
})

test_that("Single-item circular sectors share the zero top scale", {
  skip_if_not_installed("circlize")
  d <- data.frame(group = paste0("g", 1:8), name = letters[1:8], value = seq_len(8L))
  f <- PlotCircleLollipop
  environment(f) <- list2env(list(min = function(..., na.rm = FALSE) {
    if (identical(substitute(list(...))[[2L]], quote(x))) stop("scaled a single circular score individually")
    base::min(..., na.rm = na.rm)
  }), parent = environment(f))
  points <- circlize::circos.points
  scaled <- numeric()
  local_mocked_bindings(circos.points = function(x, y, ...) {
    if (length(y)) scaled <<- c(scaled, y)
    points(x, y, ...)
  }, .package = "circlize")
  suppressMessages(f(d, value_scale = "top_n", show_labels = FALSE))
  expect_identical(scaled, numeric(nrow(d)))
})

test_that("A single scaled circular sector does not index all original rows", {
  skip_if_not_installed("circlize")
  d <- data.frame(group = "A", name = sprintf("row%d", 1:2400), value = 1:2400)
  f <- PlotCircleLollipop
  environment(f) <- list2env(list(seq_along = function(along.with) {
    if (identical(substitute(along.with), quote(group_ids))) stop("indexed every row of the single circular sector")
    base::seq_along(along.with)
  }), parent = environment(f))
  points <- circlize::circos.points
  y_drawn <- numeric()
  local_mocked_bindings(circos.points = function(x, y, ...) {
    if (length(y)) y_drawn <<- c(y_drawn, y)
    points(x, y, ...)
  }, .package = "circlize")
  suppressMessages(f(d, top_n = 2L, value_scale = "group",
                     show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE))
  expect_equal(sort(y_drawn), c(2398 / 2399, 1))
})

test_that("Ordered circular factor sectors choose the first row at a tied maximum", {
  skip_if_not_installed("circlize")
  d <- data.frame(group = factor(rep(c("b", "x", "a"), each = 500L),
                                 levels = c("b", "unused", "x", "a")),
                  name = sprintf("pt%04d", 1:1500),
                  value = rep(c(.75, .5, .75, rep(.2, 497L)), 3L))
  draw <- function() suppressMessages(PlotCircleLollipop(
    d, top_n = 1L, value_scale = "none", show_labels = TRUE, show_yaxis = FALSE, show_links = FALSE
  ))
  polygons <- circlize::circos.genomicLabels
  labels <- character()
  local_mocked_bindings(circos.genomicLabels = function(bed, ...) {
    labels <<- as.character(bed[[4L]])
    polygons(bed, ...)
  }, .package = "circlize")
  local_mocked_bindings(slice_max = function(...) stop("regrouped ordered circular ranking rows"),
                        .package = "dplyr")
  draw()
  expect_identical(labels, d$name[c(1L, 501L, 1001L)])
})

test_that("Tied circular top scores reuse their validated numeric bounds", {
  skip_if_not_installed("circlize")
  n <- 8200L
  d <- data.frame(group = "a", name = paste0("row", seq_len(n)), value = .25)
  f <- PlotCircleLollipop
  calls <- 0L
  environment(f) <- list2env(list(min = function(..., na.rm = FALSE) {
    x <- list(...)
    if (length(x) == 1L && length(x[[1L]]) == n) {
      calls <<- calls + 1L
      if (calls > 1L) stop("rescanned tied circular scores for their minimum")
    }
    base::min(..., na.rm = na.rm)
  }), parent = environment(f))
  expect_no_error(suppressMessages(f(d, top_n = 3L, value_scale = "none",
                                    show_labels = FALSE, show_yaxis = FALSE, show_links = FALSE)))
  expect_identical(calls, 1L)
})

test_that("Reverse ordered circular sectors preserve stable top ties", {
  d <- data.frame(group = factor(rep(c("c", "b", "a"), each = 500L), levels = c("a", "b", "c")),
                  name = sprintf("pt%04d", seq_len(1500L)),
                  value = rep(c(.75, .5, .75, rep(.2, 497L)), 3L))
  draw <- function() suppressMessages(PlotCircleLollipop(
    d, top_n = 1L, show_labels = TRUE, show_yaxis = FALSE, show_links = FALSE
  ))
  original <- circlize::circos.genomicLabels
  labels <- character()
  local_mocked_bindings(circos.genomicLabels = function(bed, ...) {
    labels <<- as.character(bed[[4L]])
    original(bed, ...)
  }, .package = "circlize")
  local_mocked_bindings(slice_max = function(...) stop("regrouped reverse ordered circular sectors"),
                        .package = "dplyr")
  draw()
  expect_identical(labels, d$name[c(1001L, 501L, 1L)])
})

test_that("A constant logical sector avoids allocating an equality vector", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(group = rep(FALSE, 1300L), name = paste0("x", seq_len(1300L)),
                  value = seq_len(1300L) / 1300L)
  f <- PlotCircleLollipop
  environment(f) <- list2env(list("==" = function(e1, e2) {
    if (identical(substitute(e1), quote(group_input)) && length(e1) == nrow(d))
      stop("constructed equality flags for a constant logical sector")
    base::"=="(e1, e2)
  }), parent = environment(f))
  original <- circlize::circos.points
  picked <- numeric()
  local_mocked_bindings(circos.points = function(x, y, ...) {
    picked <<- c(picked, y)
    original(x, y, ...)
  }, .package = "circlize")
  f(d, top_n = 1L, show_labels = FALSE, show_yaxis = FALSE, show_links = FALSE)
  expect_identical(picked, 1)
})

test_that("Large constant feature circles retain their cross-sector links", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  n <- 1024L
  d <- data.frame(group = c(rep("A", n - 1L), "B"),
                  name = rep("shared", n), value = seq_len(n) / n)
  links <- 0L
  local_mocked_bindings(circos.link = function(sector.index1, point1, sector.index2, point2, ...) {
    if (sector.index1 != "A" || sector.index2 != "B") stop("unexpected sector link")
    links <<- links + 1L
    invisible(NULL)
  }, .package = "circlize")
  PlotCircleLollipop(d, show_links = TRUE, show_labels = FALSE, show_yaxis = FALSE)
  expect_identical(links, n - 1L)
})

test_that("Sparse circular links index the sectors of participating rows", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  n <- 1300L
  d <- data.frame(group = rep(c("A", "B"), each = n / 2L),
                  name = paste0("gene", seq_len(n)), value = seq_len(n) / n)
  d[["name"]][c(2L, n - 1L)] <- "shared"
  f <- PlotCircleLollipop
  scans <- 0L
  environment(f) <- list2env(list(as.integer = function(x, ...) {
    if (identical(substitute(x), quote(df$group))) scans <<- scans + 1L
    base::as.integer(x, ...)
  }), parent = environment(f))
  links <- list()
  local_mocked_bindings(circos.link = function(sector.index1, point1, sector.index2, point2, ...) {
    links[[length(links) + 1L]] <<- c(sector.index1, sector.index2)
    invisible(NULL)
  }, .package = "circlize")
  run <- function(fn) fn(d, show_links = TRUE, show_labels = FALSE, show_yaxis = FALSE)
  run(f)
  expect_identical(scans, 2L)
  expect_identical(links, list(c("A", "B")))
  links <- list()
  run(PlotCircleLollipop)
  expect_identical(links, list(c("A", "B")))
})

test_that("Decreasing distinct circular names skip feature grouping", {

  withr::local_pdf(NULL)
  n <- 1100L
  d <- data.frame(group = rep(c("A", "B"), each = n / 2L),
                  name = sprintf("feature%05d", seq.int(n, 1L)), value = seq_len(n) / n)
  ids <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(df$name))) stop("grouped decreasing distinct circular feature names")
    ids(x, ...)
  }, .package = "vctrs")
  colors <- character()
  local_mocked_bindings(circos.points = function(x, y, col, ...) {
    colors <<- c(colors, col)
  }, circos.lines = function(...) NULL, .package = "circlize")
  PlotCircleLollipop(d, show_labels = FALSE, show_links = FALSE,
                     show_yaxis = FALSE, unique_color = "blue")
  expect_identical(colors, rep.int("blue", n))

})

test_that("Native circle groups detect repeated numeric keys without a row mask", {
  n <- 1260L
  d <- data.frame(group = rep(2.5, n), name = sprintf("p%04d", seq_len(n)), value = seq_len(n))
  f <- PlotCircleLollipop
  environment(f) <- list2env(list(all = function(..., na.rm = FALSE) {
    if (identical(substitute(list(...))[[2L]], quote(group_input == first_group)))
      stop("performed redundant work")
    base::all(..., na.rm = na.rm)
  }), parent = environment(f))
  local_mocked_bindings(circos.initialize = function(...) stop("drawing reached"), .package = "circlize")
  expect_error(f(d, top_n = 2, show_labels = FALSE), "drawing reached")
})

test_that("Group score ranges handle missingness during the extrema pass", {
  n <- 1200L
  d <- data.frame(group = rep(c("a", "z"), each = n), name = sprintf("t%04d", seq_len(2L * n)),
                  value = as.double(seq_len(2L * n)))
  d$value[1L] <- NA_real_
  f <- PlotCircleLollipop
  environment(f) <- list2env(list(anyNA = function(x, ...) {
    if (identical(substitute(x), quote(x)) && length(x) == n) stop("performed redundant work")
    base::anyNA(x, ...)
  }), parent = environment(f))
  local_mocked_bindings(circos.initialize = function(...) stop("drawing reached"), .package = "circlize")
  expect_error(f(d, value_scale = "group", show_labels = FALSE), "drawing reached")
})

test_that("A single circle sector uses its unique color directly", {
  f <- PlotCircleLollipop
  environment(f) <- list2env(list("ifelse" = function(x, ...) {
    if (identical(substitute(x), quote(shared))) stop("performed redundant work")
    base::"ifelse"(x, ...)
  }), parent = environment(f))
  d <- data.frame(group = "a", name = paste0("p", 1:16), value = seq_len(16L))
  seen <- character()
  local_mocked_bindings(circos.points = function(x, y, col, ...) {
    seen <<- c(seen, col)
  }, .package = "circlize")
  f(d, show_labels = FALSE, show_links = FALSE, show_yaxis = FALSE, unique_color = "tomato")
  expect_identical(seen, rep.int("tomato", nrow(d)))
})

test_that("Observed edge labels avoid building an entire circle-label mask", {
  f <- PlotCircleLollipop
  environment(f) <- list2env(list("any" = function(x, ...) {
    if (identical(substitute(x), quote(!is.na(df$name)))) stop("performed redundant work")
    base::"any"(x, ...)
  }), parent = environment(f))
  d <- data.frame(group = rep(c("a", "b"), each = 20L), name = sprintf("q%02d", 1:40),
                  value = seq_len(40L) / 40)
  local_mocked_bindings(circos.initialize = function(...) stop("drawing reached"), .package = "circlize")
  expect_error(f(d, show_labels = TRUE), "drawing reached")
})

test_that("Interleaved circular groups reject descending order before allocating codes", {
  n <- 1500L
  d <- data.frame(group = rep(c(4, 8, 2), n %/% 3L),
                  name = sprintf("pt%04d", seq_len(n)), value = seq_len(n))
  f <- PlotCircleLollipop
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(group_input)) && length(x) == n) stop("performed redundant work")
    base::"-"(x, ...)
  }), parent = environment(f))
  local_mocked_bindings(circos.initialize = function(...) stop("drawing reached"), .package = "circlize")
  expect_error(f(d, top_n = 2L, show_labels = FALSE), "drawing reached")
})

test_that("Shuffled circular scores skip a full descending top-score probe", {
  n <- 8500L
  d <- data.frame(group = "sector", name = sprintf("pt%05d", seq_len(n)),
                  value = c(n, seq_len(n - 2L) + 1L, 1L))
  f <- PlotCircleLollipop
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(numeric_values)) && length(x) == n) stop("performed redundant work")
    base::"-"(x, ...)
  }), parent = environment(f))
  local_mocked_bindings(circos.initialize = function(...) stop("drawing reached"), .package = "circlize")
  expect_error(f(d, top_n = 4L, show_labels = FALSE), "drawing reached")
})
