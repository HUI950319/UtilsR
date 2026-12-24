# Saving of plt_cat() and plt_con(): the page each plot is laid out for.

cat_test_plot <- function(...) {
  p <- NULL
  invisible(utils::capture.output(p <- suppressMessages(plt_cat(...))))
  p
}

# Installed RegR versions report saving through either stdout or cli messages.
cat_test_output <- function(code) {
  messages <- character()
  output <- utils::capture.output(messages <- testthat::capture_messages(code))
  c(output, messages)
}

cat_test_text <- function(grob) {
  c(if (inherits(grob, "text")) as.character(grob$label),
    unlist(lapply(grob$grobs, cat_test_text), use.names = FALSE),
    unlist(lapply(grob$children, cat_test_text), use.names = FALSE))
}

cat_test_time_collisions <- function() {
  instant <- as.POSIXct(0.1 + c(0, .Machine$double.eps),
                        origin = "1970-01-01", tz = "UTC")
  clock <- as.POSIXct(c("2020-11-01 05:30:00", "2020-11-01 06:30:00"), tz = "UTC")
  attr(clock, "tzone") <- "America/New_York"
  list(Date = as.Date(c(0.1, 0.2), origin = "2020-01-01"),
       POSIXct = instant, POSIXlt = as.POSIXlt(instant),
       clock_ct = clock, clock_lt = as.POSIXlt(clock),
       difftime = as.difftime(c(1e15, 1e15 + 1), units = "secs"))
}

cat_test_lubridate_collisions <- function() {
  starts <- as.POSIXct(c(0.1, 0.2), origin = "1970-01-01", tz = "UTC")
  list(Duration = lubridate::dseconds(c(1e15, 1e15 + 1)),
       Period = lubridate::seconds(1 + c(0, .Machine$double.eps)),
       calendar = lubridate::period(month = c(1e15, 1e15 + 1)),
       Interval = lubridate::interval(starts, starts + 3600),
       length = lubridate::interval(starts[1], starts[1] + 1 + c(0, .Machine$double.eps)))
}

test_that("continuous plot controls validate selectors and panel counts", {
  d <- data.frame(value = 1:6, g = rep(c("L", "R"), each = 3))
  for (arg in c("group.by", "split.by", "bg.by")) {
    args <- list(data = d, stat.by = "value", group.by = "g", type = "box",
      base_size = quote(stop("theme evaluated")))
    args[[arg]] <- matrix("g")
    expect_error(do.call("plt_con", args), arg)
  }
  for (arg in c("facet_nrow", "facet_ncol"))
    for (bad in list(0, -1, 1.5, Inf, NA_real_, matrix(1),
                     structure(1, class = "encoded_count"), 2^31)) {
      args <- list(data = d, stat.by = "value", type = "box", base_size = quote(stop("theme evaluated")))
      args[[arg]] <- bad
      expect_error(do.call("plt_con", args), arg)
    }
})

test_that("categorical plot controls reject dimensional and encoded settings", {
  d <- data.frame(a = rep(c("a", "b"), 3), g = rep(c("L", "R"), each = 3))
  for (arg in c("group.by", "split.by", "bg.by", "label", "flip", "NA_stat",
                "keep_empty", "force", "facet_byrow", "facet_nrow", "facet_ncol")) {
    value <- if (arg %in% c("group.by", "split.by", "bg.by")) "g" else
      if (arg %in% c("facet_nrow", "facet_ncol")) 1 else TRUE
    args <- list(data = d, stat.by = "a", group.by = "g", base_size = quote(stop("theme evaluated")))
    args[[arg]] <- matrix(value)
    expect_error(do.call("plt_cat", args), arg)
  }
  for (arg in c("facet_nrow", "facet_ncol")) for (bad in list(structure(1, class = "encoded_count"), 2^31)) {
    args <- list(data = d, stat.by = "a", base_size = quote(stop("theme evaluated")))
    args[[arg]] <- bad
    expect_error(do.call("plt_cat", args), arg)
  }
})

test_that("plt_cat keeps colliding base time categories distinct", {
  for (values in cat_test_time_collisions()) {
    d <- data.frame(row = seq_len(4))
    d[["A"]] <- values[c(1, 2, 1, NA)]
    p <- cat_test_plot(d, "A", stat = "count", NA_stat = TRUE)
    expect_equal(p$data$n, c(2L, 1L, 1L))
    expect_length(unique(as.character(p$data$stat_var)), 3L)
    expect_equal(sum(ggplot2::ggplot_build(p)$data[[1]]$fill == "grey80"), 1L)
    q <- cat_test_plot(d, "A", stat = "count")
    expect_equal(q$data$n, c(2L, 1L))
  }
})

test_that("plt_cat keeps colliding lubridate categories distinct", {
  skip_if_not_installed("lubridate")
  for (values in cat_test_lubridate_collisions()) {
    d <- data.frame(row = seq_len(4))
    d[["A"]] <- values[c(1, 2, 1, NA)]
    p <- cat_test_plot(d, "A", stat = "count", NA_stat = TRUE)
    expect_equal(p$data$n, c(2L, 1L, 1L))
    expect_length(unique(as.character(p$data$stat_var)), 3L)
    expect_equal(sum(ggplot2::ggplot_build(p)$data[[1]]$fill == "grey80"), 1L)
    q <- cat_test_plot(d, "A", stat = "count")
    expect_equal(q$data$n, c(2L, 1L))
  }
})

test_that("plt_cat separates colliding time groups, splits and backgrounds", {
  for (values in cat_test_time_collisions()) {
    d <- data.frame(A = "a", group = c("one", "two", "one"))
    d[["time"]] <- values[c(1, 2, 1)]
    grouped <- cat_test_plot(d, "A", "time", stat = "count")
    expect_equal(grouped$data$n, c(2L, 1L))
    split <- cat_test_plot(d, "A", split.by = "time", stat = "count")
    expect_length(split, 2L)
    expect_equal(vapply(seq_len(length(split)), function(i) sum(split[[i]]$data$n), 0), c(2, 1))
    background <- cat_test_plot(d, "A", "group", bg.by = "time", position = "dodge")
    expect_length(unique(background$layers[[1]]$data$bg), 2L)
    expect_equal(as.character(ggplot2::ggplot_build(background)$data[[1]]$fill),
                 c("grey85", "transparent"))
  }
})

test_that("plt_cat resolves colliding base time membership exactly", {
  skip_if_not_installed("ggupset")
  withr::local_options(lifecycle_verbosity = "quiet")
  for (values in cat_test_time_collisions()) {
    d <- data.frame(B = c(TRUE, FALSE, FALSE))
    d[["A"]] <- values[c(1, 2, 1)]
    p <- cat_test_plot(d, c("A", "B"), type = "upset",
                      stat_level = list(A = values[2], B = TRUE))
    expect_equal(p$data$intersection, list("B", "A"))
    expect_equal(ggplot2::ggplot_build(p)$data[[1]]$count, c(1, 1))
  }
})

test_that("plt_cat resolves colliding lubridate membership exactly", {
  skip_if_not_installed("lubridate")
  skip_if_not_installed("ggupset")
  withr::local_options(lifecycle_verbosity = "quiet")
  for (values in cat_test_lubridate_collisions()) {
    d <- data.frame(B = c(TRUE, FALSE, FALSE))
    d[["A"]] <- values[c(1, 2, 1)]
    p <- cat_test_plot(d, c("A", "B"), type = "upset",
                      stat_level = list(A = values[2], B = TRUE))
    expect_equal(p$data$intersection, list("B", "A"))
    expect_equal(ggplot2::ggplot_build(p)$data[[1]]$count, c(1, 1))
  }
})

test_that("plt_cat preserves other time labels and named colours after disambiguation", {
  d <- data.frame(A = as.Date(c(0.1, 0.2, 2, 0.1, NA), origin = "2020-01-01"))
  p <- cat_test_plot(d, "A", stat = "count", NA_stat = TRUE)
  labels <- as.character(p$data$stat_var)
  expect_equal(p$data$n, c(2L, 1L, 1L, 1L))
  expect_equal(labels[3], "2020-01-03")
  expect_true(all(startsWith(labels[1:2], "2020-01-01")))
  palette <- stats::setNames(c("red", "blue", "green"), labels[1:3])
  q <- cat_test_plot(d[5:1, , drop = FALSE], "A", stat = "count", NA_stat = TRUE,
                    palette = palette)
  fills <- stats::setNames(as.character(ggplot2::ggplot_build(q)$data[[1]]$fill),
                           as.character(q$data$stat_var))
  expect_equal(unname(fills[labels]), c("red", "blue", "green", "grey80"))
})

test_that("plt_cat matches colliding difftime membership across units", {
  skip_if_not_installed("ggupset")
  withr::local_options(lifecycle_verbosity = "quiet")
  d <- data.frame(A = as.difftime(c(1e15, 1e15 + 1, 1e15), units = "secs"),
                  B = c(TRUE, FALSE, FALSE))
  positive <- as.difftime((1e15 + 1) / 60, units = "mins")
  p <- cat_test_plot(d, c("A", "B"), type = "upset",
                    stat_level = list(A = positive, B = TRUE))
  expect_equal(p$data$intersection, list("B", "A"))
})

test_that("plt_cat Venn keeps exact membership for colliding time labels", {
  skip_if_not_installed("ggVennDiagram")
  withr::local_pdf(NULL)
  values <- cat_test_time_collisions()$Date
  d <- data.frame(A = values[c(1, 2, 1)], B = c(TRUE, FALSE, FALSE))
  p <- cat_test_plot(d, c("A", "B"), type = "venn",
                    stat_level = list(A = values[2], B = TRUE))
  regions <- unique(p$layers[[1]]$data[c("id", "count")])
  expect_equal(sort(regions$count), c(0, 1, 1))
  expect_s3_class(ggplot2::ggplotGrob(p), "gtable")
})

test_that("plt_cat resolves exact membership for AsIs dates and elapsed times", {
  skip_if_not_installed("ggupset")
  withr::local_options(lifecycle_verbosity = "quiet")
  dates <- as.Date("2026-11-05") + c(0, 0.25, 1)
  delays <- as.difftime(c(1, 2, 3), units = "hours")
  inputs <- list(list(dates, dates[2]), list(delays, as.difftime(120, units = "mins")))
  for (input in inputs) {
    d <- data.frame(A = I(input[[1]]), B = c(FALSE, FALSE, TRUE))
    p <- cat_test_plot(d, c("A", "B"), type = "upset",
                      stat_level = list(A = input[[2]], B = TRUE))
    expect_equal(p$data$intersection, list("A", "B"))
  }
})

test_that("plt_cat treats signed-zero time values as one category", {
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
    data$group <- values[c(1, 1, 2, 2)]
    invisible(capture.output(p <- suppressMessages(plt_cat(data, "group", stat = "count"))))
    expect_identical(p$data$n, 4L)
    expect_length(levels(p$data$stat_var), 1L)
  }
})

test_that("plt_cat preserves time values and their original missingness", {
  skip_if_not_installed("lubridate")
  dates <- as.POSIXct(c("2020-01-01", "2020-01-02", NA), tz = "UTC")
  inputs <- list(dates, as.POSIXlt(dates), lubridate::dseconds(c(1, 2, NA)),
                 lubridate::seconds(c(1, 2, NA)),
                 lubridate::interval(dates, dates + c(3600, 7200, NA)))
  for (x in inputs) {
    d <- data.frame(group = c("one", "two", "three"))
    d[["category"]] <- x
    p <- cat_test_plot(d, "category", stat = "count")
    expect_equal(sum(p$data$n), 2L)
    expect_equal(as.character(p$data$stat_var), as.character(x[!is.na(x)]))
    q <- cat_test_plot(d, "category", stat = "count", NA_stat = TRUE)
    expect_equal(q$data$n, rep(1L, 3))
    expect_equal(sum(ggplot2::ggplot_build(q)$data[[1]]$fill == "grey80"), 1L)
  }
  d <- data.frame(category = c("A", "A", "B"), time = dates)
  p <- cat_test_plot(d, "category", split.by = "time", stat = "count", NA_stat = TRUE)
  expect_length(p, 3L)
  expect_equal(sum(vapply(seq_len(length(p)), function(i) sum(p[[i]]$data$n), 0)), 3)
})

test_that("plt_cat resolves positive membership before splitting", {
  skip_if_not_installed("ggupset")
  d <- data.frame(A = c(FALSE, FALSE, TRUE, TRUE), B = TRUE,
                  site = c("negative", "negative", "positive", "positive"))
  whole <- suppressWarnings(cat_test_plot(d, c("A", "B"), type = "upset"))
  split <- cat_test_plot(d, c("A", "B"), type = "upset", split.by = "site")
  expect_equal(split[[1]]$data$intersection, whole$data$intersection[1:2])
  expect_equal(split[[1]]$data$intersection, list("B", "B"))
  expect_equal(split[[2]]$data$intersection, whole$data$intersection[3:4])
  explicit <- cat_test_plot(d, c("A", "B"), type = "upset", split.by = "site",
                           stat_level = list(A = FALSE, B = TRUE))
  expect_equal(explicit[[1]]$data$intersection, rep(list(c("A", "B")), 2))
  expect_equal(explicit[[2]]$data$intersection, list("B", "B"))
})

test_that("plt_cat chord records drawable output on a file device", {
  skip_if_not_installed("circlize")
  skip_if_not_installed("ragg")
  skip_if_not_installed("RegR")
  withr::local_pdf(NULL, width = 7, height = 7)
  device <- grDevices::dev.cur()
  output <- withr::local_tempfile(fileext = ".pdf")
  p <- cat_test_plot(data.frame(A = c("a", "b", "a"), B = c("x", "y", "y")),
                     c("A", "B"), type = "chord", save = list(filename = output))
  expect_s3_class(p, "recordedplot")
  expect_identical(grDevices::dev.cur(), device)
  expect_true(file.exists(output))
  pixels <- local({
    capture <- ragg::agg_capture(width = 300, height = 300, units = "px")
    on.exit(grDevices::dev.off())
    grDevices::replayPlot(p)
    capture()
  })
  expect_gt(length(unique(as.vector(pixels))), 1L)
})

test_that("plt_cat upset handles one observation and singleton facets", {
  skip_if_not_installed("ggupset")
  d <- data.frame(A = TRUE, B = TRUE)
  p <- suppressWarnings(cat_test_plot(d, c("A", "B"), type = "upset", stat_level = TRUE))
  expect_equal(p$data$intersection, list(c("A", "B")))
  expect_equal(sum(ggplot2::ggplot_build(p)$data[[1]]$count), 1)
  d <- data.frame(A = c(TRUE, FALSE), B = TRUE, site = c("one", "two"))
  p <- cat_test_plot(d, c("A", "B"), type = "upset", split.by = "site", stat_level = TRUE)
  expect_equal(p[[1]]$data$intersection, list(c("A", "B")))
  expect_equal(p[[2]]$data$intersection, list("B"))
  expect_equal(vapply(seq_len(length(p)), function(i) {
    sum(ggplot2::ggplot_build(p[[i]])$data[[1]]$count)
  }, 0), c(1, 1))
})

test_that("plt_cat upset applies alpha without changing intersection counts", {
  skip_if_not_installed("ggupset")
  d <- data.frame(A = c(TRUE, FALSE, TRUE, FALSE), B = TRUE,
                  site = rep(c("one", "two"), each = 2))
  for (alpha in c(0, 0.35, 1)) {
    p <- cat_test_plot(d, c("A", "B"), type = "upset", alpha = alpha)
    bars <- ggplot2::ggplot_build(p)$data[[1]]
    expect_equal(bars$alpha, rep(alpha, 2))
    expect_equal(bars$count, c(2, 2))
  }
  p <- cat_test_plot(d, c("A", "B"), type = "upset", alpha = 0.35, split.by = "site")
  for (i in seq_len(length(p))) {
    bars <- ggplot2::ggplot_build(p[[i]])$data[[1]]
    expect_equal(bars$alpha, rep(0.35, 2))
    expect_equal(bars$count, c(1, 1))
  }
})

test_that("plt_cat excludes unused selectors before checking and filtering", {
  skip_if_not_installed("circlize")
  original <- getFromNamespace(".plt_cat_chord", "UtilsR")
  received <- NULL
  local_mocked_bindings(.plt_cat_chord = function(data, stat.by, ...) {
    received <<- list(n = nrow(data), columns = stat.by)
    original(data, stat.by, ...)
  }, .package = "UtilsR")
  d <- data.frame(A = c("a", "b", "a"), B = c("x", "x", "y"), extra = c("z", NA, "z"))
  expect_warning(p <- cat_test_plot(d, c("A", "B", "extra"), type = "chord"), "first 2")
  expect_s3_class(p, "recordedplot")
  expect_equal(received, list(n = 3L, columns = c("A", "B")))
  d <- data.frame(A = rep(c("a", "b"), 51), extra = seq_len(102))
  expect_warning(p <- cat_test_plot(d, c("A", "extra"), stat = "count"), "first element")
  expect_equal(sum(p$data$n), 102L)
  expect_warning(p <- cat_test_plot(d, c("A", "absent"), stat = "count"), "first element")
  expect_equal(sum(p$data$n), 102L)
})

test_that("plt_cat chord drops unused levels before constructing frequencies", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(A = factor(c("a1", "a2"), levels = paste0("a", seq_len(50000))),
                  B = factor(c("b1", "b2"), levels = paste0("b", seq_len(50000))))
  captured <- NULL
  original <- circlize::chordDiagram
  local_mocked_bindings(chordDiagram = function(x, ...) {
    captured <<- x
    original(x, ...)
  }, .package = "circlize")
  p <- cat_test_plot(d, c("A", "B"), type = "chord", palette = "red")
  expect_s3_class(p, "recordedplot")
  expect_equal(dim(captured), c(2L, 2L))
  expect_equal(unname(captured), diag(2))
})

test_that("plt_cat chord rejects impossible observed frequency grids early", {
  skip_if_not_installed("circlize")
  d <- data.frame(A = factor(seq_len(50000)), B = factor(seq_len(50000)))
  expect_error(cat_test_plot(d, c("A", "B"), type = "chord", force = TRUE,
                            palette = "red"), "chord frequency table.*2\\^31")
})

test_that("plt_cat chord preserves blank categories alongside space categories", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(A = c("", "a", " ", ""), B = c("b", "c", "b", ""))
  palette <- stats::setNames(c("red", "blue", "green", "orange", "purple"),
                             c("", "a", " ", "b", "c"))
  captured <- NULL
  original <- circlize::chordDiagram
  local_mocked_bindings(chordDiagram = function(x, grid.col, ...) {
    captured <<- list(counts = x, colors = grid.col)
    original(x, grid.col = grid.col, ...)
  }, .package = "circlize")
  p <- cat_test_plot(d, c("A", "B"), type = "chord", palette = palette)
  expect_s3_class(p, "recordedplot")
  blank <- setdiff(names(captured$colors), names(palette))
  expect_length(blank, 1L)
  expect_match(blank, "^ +$")
  expect_identical(unname(captured$colors[blank]), "red")
  expect_identical(captured$colors[names(palette)[-1]], palette[-1])
  expected <- table(factor(d$A, levels = unique(d$A)),
                    factor(d$B, levels = unique(d$B)))
  expect_equal(unname(captured$counts), unname(unclass(expected)))
  expect_null(grDevices::replayPlot(p))
})

test_that("plt_cat chord matches sector colours by name with unused levels", {
  skip_if_not_installed("circlize")
  d <- data.frame(A = factor(c("a", "b", "a"), levels = c("a", "unused", "b")),
                  B = c("x", "y", "x"))
  captured <- NULL
  original <- circlize::chordDiagram
  local_mocked_bindings(chordDiagram = function(x, grid.col, ...) {
    captured <<- grid.col
    original(x, grid.col = grid.col, ...)
  }, .package = "circlize")
  palette <- c(y = "orange", b = "blue", a = "red", x = "green")
  p <- cat_test_plot(d, c("A", "B"), type = "chord", palette = palette)
  expect_s3_class(p, "recordedplot")
  expect_identical(captured[names(palette)], palette)
  q <- cat_test_plot(d, c("A", "B"), type = "chord", palette = c("red", "blue", "green", "orange"))
  expect_identical(captured[c("a", "b", "x", "y")],
                   c(a = "red", b = "blue", x = "green", y = "orange"))
})

test_that("plt_cat area rejects layouts without two displayed group positions", {
  d <- data.frame(category = c("A", "B", "A"), group = "one")
  expect_error(cat_test_plot(d, "category", type = "area"), "group.by.*two displayed")
  expect_error(cat_test_plot(d, "category", "group", type = "area"), "group.by.*two displayed")
  d$group <- factor(d$group, levels = c("one", "two"))
  p <- cat_test_plot(d, "category", "group", type = "area", keep_empty = TRUE)
  expect_gt(nrow(ggplot2::ggplot_build(p)$data[[1]]), 0L)
  d <- data.frame(category = rep(c("A", "B"), 2),
                  group = rep(c("one", "two"), each = 2), site = rep(c("x", "y"), each = 2))
  expect_error(cat_test_plot(d, "category", "group", type = "area", split.by = "site"),
               "group.by.*two displayed")
})

test_that("plt_cat serialized plots do not retain unrelated input columns", {
  make_plot <- function(extra, split) {
    set.seed(12)
    d <- data.frame(category = rep(c("A", "B"), 1000),
                    group = rep(c("one", "two"), each = 1000),
                    site = rep(c("x", "y"), each = 1000))
    if (extra) for (i in seq_len(25)) d[[paste0("unused", i)]] <- stats::rnorm(nrow(d))
    p <- NULL
    invisible(utils::capture.output(p <- suppressMessages(UtilsR::plt_cat(
      d, "category", "group", split.by = if (split) "site" else NULL))))
    p
  }
  environment(make_plot) <- globalenv()
  files <- c(withr::local_tempfile(), withr::local_tempfile())
  for (split in c(FALSE, TRUE)) {
    small <- make_plot(FALSE, split)
    large <- make_plot(TRUE, split)
    if (split) {
      for (i in seq_len(length(small))) {
        expect_equal(ggplot2::ggplot_build(small[[i]])$data,
                     ggplot2::ggplot_build(large[[i]])$data)
      }
    } else {
      expect_equal(ggplot2::ggplot_build(small)$data, ggplot2::ggplot_build(large)$data)
    }
    saveRDS(small, files[1], compress = FALSE)
    saveRDS(large, files[2], compress = FALSE)
    expect_lt(diff(file.info(files)$size), 32768)
  }
})

test_that("plt_cat area and trend retain zero frequencies for interpolation", {
  d <- data.frame(category = factor(c("A", "A", "A", "A", "B", "B", "B")),
                  group = factor(c("G1", "G1", "G3", "G3", "G1", "G2", "G3")))
  for (type in c("area", "trend")) {
    p <- cat_test_plot(d, "category", "group", type = type, label = TRUE)
    b <- ggplot2::ggplot_build(p)
    expect_lte(max(b$data[[1]]$ymax), 100 + 1e-8)
    expect_equal(p$data$n[p$data$stat_var == "A" & p$data$group_var == "G2"], 0L)
    expect_false("0.0%" %in% b$data[[length(b$data)]]$label)
  }
})

cat_con_data <- function() {
  set.seed(7)
  data.frame(
    stage = factor(sample(c("I", "II", "III", "IV"), 120, TRUE)),
    sex = factor(sample(c("Female", "Male"), 120, TRUE)),
    site = factor(sample(c("A", "B", "C"), 120, TRUE)),
    age = stats::rnorm(120, 60, 10),
    bmi = stats::rnorm(120, 25, 4)
  )
}

test_that("plt_cat area endpoint labels stay inside the rendered panel", {
  d <- data.frame(category = factor(c("A", "A", "A", "A", "B", "B", "B")),
                  group = factor(c("G1", "G1", "G3", "G3", "G1", "G2", "G3")))
  withr::local_pdf(NULL, width = 4, height = 4)
  grid::pushViewport(grid::viewport(width = grid::unit(3, "inches"),
                                    height = grid::unit(3, "inches")))
  withr::defer(grid::popViewport())
  for (position in c("stack", "dodge")) {
    p <- cat_test_plot(d, "category", "group", type = "area",
                      position = position, label = TRUE)
    g <- ggplot2::ggplotGrob(p)
    panel <- g$grobs[[which(g$layout$name == "panel")]]
    tree <- panel$children[[which(vapply(panel$children, inherits, logical(1), "textrepeltree"))]]
    labels <- grid::makeContent(tree)$children
    labels <- labels[grepl("^textrepelgrob", names(labels))]
    expect_gt(length(labels), 0L)
    bounds <- vapply(labels, function(x) {
      c(grid::convertX(grid::grobX(x, "west"), "npc", valueOnly = TRUE),
        grid::convertX(grid::grobX(x, "east"), "npc", valueOnly = TRUE))
    }, numeric(2))
    expect_gte(min(bounds[1, ]), 0)
    expect_lte(max(bounds[2, ]), 1)
  }
})

test_that("plt_cat measures only the final split canvas", {
  skip_if_not_installed("RegR")
  original <- getFromNamespace(".save_sized", "UtilsR")
  calls <- 0L
  local_mocked_bindings(.save_sized = function(...) {
    calls <<- calls + 1L
    original(...)
  }, .package = "UtilsR")
  d <- data.frame(category = rep(c("A", "B"), 3), site = rep(c("x", "y", "z"), each = 2))
  p <- cat_test_plot(d, "category", split.by = "site")
  expect_equal(calls, 1L)
  expect_s3_class(p, "patchwork")
  expect_length(attr(p, "plot_size"), 2L)
  expect_equal(sum(vapply(seq_len(length(p)), function(i) sum(p[[i]]$data$n), 0)), 6)
})

test_that("plt_cat set plots honour labels titles and theme controls", {
  d <- data.frame(A = c(TRUE, TRUE, FALSE), B = c(TRUE, FALSE, TRUE))
  for (type in c("upset", "venn", "sankey")) {
    skip_if_not_installed(switch(type, upset = "ggupset", venn = "ggVennDiagram", sankey = "ggsankey"))
    p <- suppressWarnings(cat_test_plot(d, c("A", "B"), type = type, label = FALSE,
                      base_size = 20, legend.position = "none", xlab = "X", ylab = "Y"))
    labs <- if (exists("get_labs", asNamespace("ggplot2"))) ggplot2::get_labs(p) else p$labels
    expect_equal(labs$x, "X")
    expect_equal(labs$y, "Y")
    expect_equal(p$theme$text$size, 20)
    expect_equal(p$theme$legend.position, "none")
    if (type == "upset") {
      expect_false(any(vapply(p$layers, function(l) inherits(l$geom, "GeomTextRepel"), logical(1))))
      q <- cat_test_plot(d, c("A", "B"), type = type, label = TRUE, label.size = 5, label.fg = "brown")
      layer <- ggplot2::ggplot_build(q)$data[[2]]
      expect_equal(unique(layer$colour), "brown")
      expect_equal(unique(layer$size), 5)
    }
    if (type == "venn") {
      labels <- unlist(lapply(ggplot2::ggplot_build(p)$data, function(x) x$label))
      expect_false(any(grepl("[0-9]", labels)))
    }
  }
})

test_that("plt_cat rejects malformed selectors empty input and unused arguments", {
  d <- data.frame(A = c(TRUE, FALSE), B = c(FALSE, TRUE))
  expect_error(plt_cat(d, "A", linewidth = 5), "unused|must be empty")
  expect_error(plt_cat(d, "A", group.by = c("A", "B")), "group.by.*single")
  expect_error(plt_cat(d, c("A", "A"), type = "upset"), "unique")
  expect_error(plt_cat(d[FALSE, ], "A"), "observation")
  expect_error(plt_cat(data.frame(A = c(NA, NA)), "A"), "observation")
  expect_error(plt_cat(d, c("A", "B"), split.by = "A", type = "chord"), "split.by.*chord")
  expect_error(plt_cat(d, "A", NA_stat = NA), "NA_stat")
  bad <- data.frame(A = I(list(1, 2)))
  expect_error(plt_cat(bad, "A"), "one-dimensional")
})

test_that("plt_cat checks explicit positive level mappings", {
  skip_if_not_installed("ggupset")
  d <- data.frame(A = c(TRUE, FALSE), B = c(FALSE, TRUE))
  expect_error(plt_cat(d, c("A", "B"), type = "upset", stat_level = list(A = TRUE)), "stat_level.*B")
  expect_error(plt_cat(d, c("A", "B"), type = "upset", stat_level = c(TRUE, FALSE, TRUE)), "stat_level")
})

test_that("plt_cat dodge labels follow bar widths and overlay values", {
  d <- data.frame(category = c("A", "A", "B", "A", "A", "A", "B", "C"),
                  group = rep(c("G1", "G2"), c(3, 5)))
  for (type in c("bar", "rose", "trend", "ring")) {
    p <- cat_test_plot(d, "category", "group", type = type, stat = "count",
                      position = "dodge", label = TRUE)
    b <- ggplot2::ggplot_build(p)
    bar <- which(vapply(p$layers, function(l) inherits(l$geom, "GeomCol"), logical(1)))
    labs <- b$data[[length(b$data)]]
    expect_equal(as.numeric(labs$x), as.numeric(b$data[[bar]]$x))
    expect_equal(labs$y, b$data[[bar]]$ymax)
  }
  p <- cat_test_plot(d, "category", "group", type = "area", stat = "count",
                    position = "dodge", label = TRUE)
  b <- ggplot2::ggplot_build(p)
  expect_equal(b$data[[length(b$data)]]$y, p$data$value)
})

test_that("plt_cat counts columns with non syntactic names directly", {
  for (name in c("Tumor stage", "a+b", "x`y", ".")) {
    d <- setNames(data.frame(category = c("I", "II", "I", "III"),
                             group = c("a", "a", "b", "b")), c(name, "Group name"))
    p <- cat_test_plot(d, name, "Group name")
    expect_equal(p$data$n, rep(1L, 4))
    expect_equal(p$data$value, rep(50, 4))
    expect_equal(names(p$data), c("stat_var", "group_var", "n", "value", "label_text"))
    expect_s3_class(p$data, "tbl_df")
    q <- cat_test_plot(d, name, stat = "count")
    expect_equal(q$data$n, c(2L, 1L, 1L))
  }
})

test_that("plt_cat keeps unused category and group levels when requested", {
  d <- data.frame(category = factor(c("A", "B", "A"), levels = c("A", "B", "C")),
                  group = factor(c("G1", "G2", "G1"), levels = c("G1", "G2", "G3")))
  for (type in c("bar", "dot", "area", "trend")) {
    p <- cat_test_plot(d, "category", "group", type = type, stat = "count", keep_empty = TRUE)
    b <- ggplot2::ggplot_build(p)
    expect_equal(nrow(p$data), 9L)
    expect_equal(b$layout$panel_params[[1]]$x$get_labels(), c("G1", "G2", "G3"))
    expect_equal(b$plot$scales$get_scales("fill")$get_limits(), c("A", "B", "C"))
    expect_equal(sum(p$data$n), 3L)
  }
  q <- cat_test_plot(d, "category", "group", keep_empty = FALSE)
  expect_equal(ggplot2::ggplot_build(q)$layout$panel_params[[1]]$x$get_labels(), c("G1", "G2"))
})

test_that("plt_cat ignores set grouping during filtering and cardinality checks", {
  skip_if_not_installed("ggupset")
  d <- data.frame(A = c(TRUE, TRUE, FALSE), B = c(TRUE, FALSE, TRUE),
                  group = c(NA, "G", "G"))
  p <- suppressWarnings(cat_test_plot(d, c("A", "B"), type = "upset"))
  expect_warning(q <- cat_test_plot(d, c("A", "B"), "group", type = "upset"), "ignored")
  expect_equal(nrow(q$data), nrow(p$data))
  many <- data.frame(A = rep(TRUE, 101), B = rep(FALSE, 101), group = seq_len(101))
  expect_warning(q <- cat_test_plot(many, c("A", "B"), "group", type = "upset"), "ignored")
  expect_equal(nrow(q$data), 101L)
})

test_that("plt_cat includes missing split groups and preserves missing colours", {
  d <- data.frame(category = c("A", NA, "A", NA),
                  site = factor(c("one", "one", NA, NA), exclude = NULL))
  p <- cat_test_plot(d, "category", split.by = "site", stat = "count",
                    NA_stat = TRUE, NA_color = "grey80", palette = "red")
  expect_length(p, 2L)
  expect_equal(sum(vapply(seq_len(length(p)), function(i) sum(p[[i]]$data$n), 0)), 4)
  for (i in seq_len(length(p))) {
    expect_equal(sum(ggplot2::ggplot_build(p[[i]])$data[[1]]$fill == "grey80"), 1L)
  }
})

test_that("plt_cat distinguishes literal NA labels from missing observations", {
  d <- data.frame(category = factor(c("NA", "A", NA)))
  p <- cat_test_plot(d, "category", NA_stat = TRUE, stat = "count",
                    palette = c(A = "red", `NA` = "blue"), NA_color = "grey80")
  b <- ggplot2::ggplot_build(p)
  expect_equal(p$data$n, rep(1L, 3))
  expect_equal(length(unique(as.character(p$data$stat_var))), 3L)
  expect_equal(b$data[[1]]$fill[p$data$stat_var == "NA"], "blue")
  expect_equal(sum(b$data[[1]]$fill == "grey80"), 1L)
})

test_that("plt_cat handles explicit missing factor levels", {
  d <- data.frame(category = factor(c("A", NA), exclude = NULL))
  p <- cat_test_plot(d, "category", stat = "count")
  expect_equal(sum(p$data$n), 1L)
  q <- cat_test_plot(d, "category", stat = "count", NA_stat = TRUE)
  expect_equal(sum(q$data$n), 2L)
  expect_equal(sort(ggplot2::ggplot_build(q)$data[[1]]$fill), sort(c(pal_lancet[1], "grey80")))
})

test_that("plt_cat respects SPSS user missing values before factor conversion", {
  skip_if_not_installed("haven")
  d <- data.frame(category = haven::labelled_spss(c(1, 99, 1), na_values = 99))
  p <- cat_test_plot(d, "category", stat = "count")
  expect_equal(as.character(p$data$stat_var), "1")
  expect_equal(p$data$n, 2L)
  q <- cat_test_plot(d, "category", stat = "count", NA_stat = TRUE)
  expect_equal(sort(q$data$n), c(1L, 2L))
  expect_false("99" %in% as.character(q$data$stat_var))
})

test_that("plt_cat pie and ring use shared radii and stable angular totals", {
  d <- data.frame(category = factor(c("A", "A", "B")))
  for (type in c("pie", "ring")) {
    builds <- lapply(c(FALSE, TRUE), function(label) {
      p <- cat_test_plot(d, "category", type = type, stat = "count", label = label)
      expect_warning(g <- ggplot2::ggplotGrob(p), NA)
      b <- ggplot2::ggplot_build(p)
      expect_length(unique(b$data[[1]]$x), 1L)
      expect_equal(sort(b$data[[1]]$ymax - b$data[[1]]$ymin), c(1, 2))
      expect_equal(b$layout$panel_params[[1]]$theta.range, c(0, 3))
      expect_false(anyNA(b$plot$scales$get_scales("fill")$get_limits()))
      b
    })
    expect_equal(builds[[1]]$data[[1]], builds[[2]]$data[[1]])
    labels <- builds[[2]]$data[[2]]
    expect_equal(as.numeric(labels$x), as.numeric(builds[[2]]$data[[1]]$x))
    expect_equal(labels$y, (builds[[2]]$data[[1]]$ymin + builds[[2]]$data[[1]]$ymax) / 2)
  }
})

test_that("plt_cat background helper preserves displayed group order", {
  d <- data.frame(category = factor(rep(c("Yes", "No", "Yes"), 3)),
                  group = factor(rep(c("C", "B", "A"), each = 3), levels = c("C", "B", "A")),
                  region = rep(c("R3", "R2", "R1"), each = 3))
  d$group <- factor(d$group, levels = c("left", "C", "unused", "B", "A", "right"))
  for (keep in c(FALSE, TRUE)) {
    p <- suppressMessages(plt_cat(d, "category", "group", position = "dodge", bg.by = "region",
                                  bg_palette = c("red", "blue", "green"), keep_empty = keep))
    b <- ggplot2::ggplot_build(p)
    kinds <- vapply(p$layers, function(l) class(l$geom)[[1L]], "")
    rects <- b$data[[which(kinds == "GeomRect")]]
    position <- match("B", b$layout$panel_params[[1L]]$x$get_labels())
    expect_equal(as.character(rects$fill[rects$xmin <= position & rects$xmax >= position]), "blue")
    expect_equal(b$layout$panel_params[[1L]]$x$get_labels(),
                 if (keep) c("left", "C", "unused", "B", "A", "right") else c("C", "B", "A"))
    if (keep) {
      expect_false(any(rects$xmin <= 1 & rects$xmax >= 1))
      expect_false(any(rects$xmin <= 6 & rects$xmax >= 6))
    }
  }
})

test_that("plt_cat saves at its page size and reports a split figure once", {
  skip_if_not_installed("RegR")
  withr::local_pdf(withr::local_tempfile(fileext = ".pdf"))
  expect_identical(tail(names(formals(plt_cat)), 1), "save")
  d <- cat_con_data()
  f <- withr::local_tempfile(fileext = ".pdf")
  for (type in c("bar", "pie")) {
    out <- cat_test_output(p <- plt_cat(
      d, stat.by = "stage", group.by = "sex", type = type, save = list(filename = f)))
    expect_saved_at_plot_size(out, p)
  }
  out <- cat_test_output(p <- plt_cat(
    d, stat.by = "stage", group.by = "sex", split.by = "site",
    save = list(filename = f)))
  expect_equal(sum(grepl("laid out for", out)), 1L)
  expect_saved_at_plot_size(out, p)
  utils::capture.output(one <- suppressMessages(plt_cat(d, stat.by = "stage",
                                                        group.by = "sex")))
  expect_gt(attr(p, "plot_size")[[1]], attr(one, "plot_size")[[1]])
})

test_that("plt_con saves at its page size and refuses a list of plots", {
  skip_if_not_installed("RegR")
  withr::local_pdf(withr::local_tempfile(fileext = ".pdf"))
  expect_identical(tail(names(formals(plt_con)), 1), "save")
  d <- cat_con_data()
  f <- withr::local_tempfile(fileext = ".pdf")
  out <- cli::cli_fmt(p <- suppressMessages(suppressWarnings(plt_con(
    d, stat.by = "age", group.by = "stage", save = list(filename = f)))))
  expect_saved_at_plot_size(out, p)
  out <- cli::cli_fmt(p <- suppressMessages(suppressWarnings(plt_con(
    d, stat.by = c("age", "bmi"), group.by = "stage", split.by = "sex",
    save = list(filename = f)))))
  expect_equal(sum(grepl("laid out for", out)), 1L)
  expect_saved_at_plot_size(out, p)
  expect_error(suppressMessages(suppressWarnings(plt_con(
    d, stat.by = c("age", "bmi"), group.by = "stage", combine = FALSE,
    save = list(filename = f)))), "list of plots")
})

test_that("plt_cat trend dodge keeps areas within the category positions", {
  d <- data.frame(category = c("A", "B", "A", "B"),
                  group = c("G1", "G1", "G2", "G2"),
                  region = c("North", "North", "South", "South"))
  for (flip in c(FALSE, TRUE)) {
    p <- cat_test_plot(d, "category", "group", type = "trend", stat = "count",
                      position = "dodge", label = TRUE, flip = flip)
    b <- ggplot2::ggplot_build(p)
    expect_true(all(b$data[[1]]$x >= 0.69 & b$data[[1]]$x <= 2.31))
    expect_equal(range(b$data[[1]]$ymax), c(0, 1))
    expect_equal(as.numeric(b$data[[2]]$x), as.numeric(b$data[[3]]$x))
    q <- cat_test_plot(d, "category", "group", type = "trend", stat = "count",
                      position = "dodge", label = TRUE, flip = flip, bg.by = "region")
    expect_equal(ggplot2::ggplot_build(q)$data[-1], b$data)
  }
  stacked <- cat_test_plot(d, "category", "group", type = "trend", stat = "count")
  expect_equal(max(ggplot2::ggplot_build(stacked)$data[[1]]$ymax), 2)
})

test_that("plt_cat split figures show overall titles once", {
  d <- data.frame(category = c("A", "B", "A", "B"),
                  site = c("one", "one", "two", "two"))
  p <- cat_test_plot(d, "category", split.by = "site", title = "Overall title",
                    subtitle = "Overall subtitle", base_size = 20)
  labels <- cat_test_text(patchwork::patchworkGrob(p))
  expect_equal(sum(labels == "Overall title"), 1L)
  expect_equal(sum(labels == "Overall subtitle"), 1L)
  expect_true(all(c("one", "two") %in% labels))
  expect_equal(p$patches$annotation$theme$text$size, 20)
  single <- cat_test_plot(d, "category", title = "Single title", subtitle = "Single subtitle")
  labels <- cat_test_text(ggplot2::ggplotGrob(single))
  expect_true(all(c("Single title", "Single subtitle") %in% labels))
})

test_that("plt_cat split figures collect partially overlapping fill legends", {
  d <- data.frame(category = factor(c("A", "B", "A", "C"),
                                   levels = c("C", "B", "A", "unused")),
                  site = c("one", "one", "two", "two"))
  for (type in c("bar", "pie", "ring", "trend", "dot")) {
    p <- cat_test_plot(d, "category", split.by = "site", type = type,
                      palette = c(C = "red", B = "blue", A = "green"))
    g <- patchwork::patchworkGrob(p)
    guide <- g$grobs[[which(g$layout$name == "guide-box")]]
    labels <- cat_test_text(guide)
    expect_equal(labels[labels %in% c("A", "B", "C", "unused")], c("C", "B", "A"))
    expect_equal(nrow(p[[1]]$data), 2L)
    expect_equal(as.character(p[[1]]$data$stat_var), c("B", "A"))
    expect_equal(ggplot2::ggplot_build(p[[2]])$plot$scales$get_scales("fill")$map(c("C", "A")),
                 c("red", "green"))
  }
})

test_that("plt_cat rejects Venn inputs beyond seven sets clearly", {
  d <- as.data.frame(setNames(rep(list(c(TRUE, FALSE, TRUE)), 8), LETTERS[1:8]))
  expect_error(plt_cat(d, names(d), type = "venn"), "seven.*upset")
  skip_if_not_installed("ggVennDiagram")
  p <- suppressMessages(cat_test_plot(d, names(d)[1:7], type = "venn"))
  expect_s3_class(p, "ggplot")
  expect_s3_class(ggplot2::ggplotGrob(p), "gtable")
})

test_that("plt_cat Sankey stages accept backend reserved column names", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(first = c("a", "b", "a"), second = c("x", "y", "x"))
  baseline <- suppressWarnings(cat_test_plot(d, names(d), type = "sankey"))
  expected <- ggplot2::ggplot_build(baseline)$data
  # Stage labels differ by design; compare next-stage positions numerically.
  for (i in seq_along(expected)) {
    if (is.factor(expected[[i]]$next_x)) expected[[i]]$next_x <- as.numeric(expected[[i]]$next_x)
  }
  for (stage_names in list(c("..r", "second"), c("node", "value"), c(".stage1", "Tumor stage"))) {
    names(d) <- stage_names
    original <- d
    p <- suppressWarnings(cat_test_plot(d, names(d), type = "sankey"))
    b <- ggplot2::ggplot_build(p)
    for (i in seq_along(b$data)) {
      if (is.factor(b$data[[i]]$next_x)) b$data[[i]]$next_x <- as.numeric(b$data[[i]]$next_x)
    }
    expect_equal(b$data, expected)
    expect_equal(b$layout$panel_params[[1]]$x$get_labels(), stage_names)
    expect_identical(d, original)
  }
})

test_that("plt_cat named palettes map empty string categories", {
  d <- data.frame(category = c("", "A", "", NA), site = c("one", "one", "two", "two"))
  colors <- setNames(c("red", "blue"), c("", "A"))
  p <- cat_test_plot(d, "category", stat = "count", palette = colors, NA_stat = TRUE)
  b <- ggplot2::ggplot_build(p)
  expect_equal(b$data[[1]]$fill[as.character(p$data$stat_var) == ""], "red")
  expect_equal(b$data[[1]]$fill[as.character(p$data$stat_var) == "A"], "blue")
  expect_equal(sum(p$data$n), 4L)
  expect_equal(sum(b$data[[1]]$fill == "grey80"), 1L)
  q <- cat_test_plot(d, "category", split.by = "site", palette = colors, NA_stat = TRUE)
  expect_equal(ggplot2::ggplot_build(q[[2]])$data[[1]]$fill, c("red", "grey80"))
  expect_error(plt_cat(d, "category", palette = setNames(c("red", "blue"), c("", ""))), "unique")
})

test_that("plt_cat validates split layout dimensions before plotting", {
  d <- data.frame(category = c("A", "B", "A"), site = c("one", "two", "three"))
  for (arg in c("facet_nrow", "facet_ncol")) {
    for (value in list(0, -1, 1.5, NA_real_, Inf, TRUE, "2", c(1, 2), matrix(1))) {
      args <- list(data = d, stat.by = "category", split.by = "site")
      args[[arg]] <- value
      expect_error(do.call(plt_cat, args), paste0(arg, ".*positive integer"))
    }
  }
  expect_error(plt_cat(d, "category", split.by = "site", facet_nrow = 1, facet_ncol = 2),
               "facet_nrow.*facet_ncol.*panels")
  p <- cat_test_plot(d, "category", split.by = "site", facet_nrow = 1, facet_ncol = 3)
  expect_length(p, 3L)
  expect_s3_class(patchwork::patchworkGrob(p), "gtable")
})

test_that("plt_cat excludes ignored background columns before validation", {
  skip_if_not_installed("ggupset")
  d <- data.frame(A = c(TRUE, FALSE, TRUE), B = c(TRUE, TRUE, FALSE),
                  group = c("one", "two", "one"))
  for (args in list(list(stat.by = "A", position = "dodge"),
                   list(stat.by = "A", group.by = "group"),
                   list(stat.by = "A", group.by = "group", type = "pie"),
                   list(stat.by = c("A", "B"), type = "upset"))) {
    baseline <- do.call(cat_test_plot, c(list(data = d), args))
    expect_warning(p <- do.call(cat_test_plot, c(list(data = d, bg.by = "absent"), args)),
                   "bg.by.*[Ii]gnored")
    expect_equal(ggplot2::ggplot_build(p)$data, ggplot2::ggplot_build(baseline)$data)
  }
  expect_error(plt_cat(d, "A", "group", position = "dodge", bg.by = "absent"), "absent.*not found")
})

test_that("plt_cat Sankey compresses repeated paths without changing flows", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(A = factor(c("a", "b", "a", "a", NA), levels = c("b", "a", "unused")),
                  B = c("x", "y", "x", "x", "x"), C = c("u", "v", "u", "u", "v"))
  for (keep_na in c(FALSE, TRUE)) {
    p <- suppressWarnings(cat_test_plot(d, names(d), type = "sankey", NA_stat = keep_na))
    expect_equal(nrow(p$data), if (keep_na) 9L else 6L)
    expect_equal(sum(p$data$value[p$data$x == "A"]), if (keep_na) 5 else 4)
    expect_equal(sort(p$data$value[p$data$x == "A"]), if (keep_na) c(1, 1, 3) else c(1, 3))
    expanded <- p
    expanded$data <- p$data[rep(seq_len(nrow(p$data)), p$data$value), , drop = FALSE]
    expanded$data$value <- 1L
    expect_equal(ggplot2::ggplot_build(p)$data, ggplot2::ggplot_build(expanded)$data)
  }
})

test_that("plt_cat warns when UpSet hides intersections beyond twenty", {
  skip_if_not_installed("ggupset")
  withr::local_options(lifecycle_verbosity = "quiet")
  d <- expand.grid(A = c(FALSE, TRUE), B = c(FALSE, TRUE), C = c(FALSE, TRUE),
                   D = c(FALSE, TRUE), E = c(FALSE, TRUE))[-1, ]
  expect_warning(p <- cat_test_plot(d, names(d), type = "upset", stat_level = TRUE,
                                   label = TRUE), "20.*31")
  expect_warning(b <- ggplot2::ggplot_build(p), NA)
  expect_equal(nrow(b$data[[1]]), 20L)
  expect_equal(sum(b$data[[1]]$count), 20L)
  expect_equal(nrow(b$data[[2]]), 20L)
  expect_warning(q <- cat_test_plot(d[1:4, ], names(d), type = "upset", stat_level = TRUE), NA)
  expect_equal(sum(ggplot2::ggplot_build(q)$data[[1]]$count), 4L)
})

test_that("plt_cat retains empty UpSet facets with a visible placeholder", {
  skip_if_not_installed("ggupset")
  withr::local_options(lifecycle_verbosity = "quiet")
  d <- data.frame(A = c(TRUE, FALSE), B = c(TRUE, FALSE), site = c("positive", "negative"))
  p <- cat_test_plot(d, c("A", "B"), split.by = "site", type = "upset", title = "All sites")
  expect_length(p, 2L)
  expect_equal(sum(ggplot2::ggplot_build(p[[1]])$data[[1]]$count), 1L)
  empty <- ggplot2::ggplot_build(p[[2]])$data[[1]]
  expect_equal(empty$label, "\u65e0\u5339\u914d\u6210\u5458")
  expect_equal(nrow(p[[2]]$data), 0L)
  labels <- cat_test_text(patchwork::patchworkGrob(p))
  expect_true(all(c("All sites", "positive", "negative") %in% labels))
  expect_error(plt_cat(d[2, ], c("A", "B"), type = "upset", stat_level = TRUE), "No rows match")
})

test_that("plt_cat UpSet preserves set names containing its backend separator", {
  skip_if_not_installed("ggupset")
  withr::local_options(lifecycle_verbosity = "quiet")
  d <- data.frame(A = c(TRUE, FALSE, FALSE), B = c(TRUE, FALSE, FALSE),
                  C = c(FALSE, TRUE, TRUE))
  names(d)[3] <- "A-__-__-_-B"
  p <- cat_test_plot(d, names(d), type = "upset", stat_level = TRUE, label = TRUE)
  b <- ggplot2::ggplot_build(p)
  expect_equal(sort(b$data[[1]]$count), c(1, 2))
  expect_equal(sum(b$data[[1]]$count), 3)
  expect_true(all(names(d) %in% cat_test_text(ggplot2::ggplotGrob(p))))
  many <- expand.grid(A = c(FALSE, TRUE), B = c(FALSE, TRUE), C = c(FALSE, TRUE),
                      D = c(FALSE, TRUE), E = c(FALSE, TRUE))[-1, ]
  names(many)[3] <- names(d)[3]
  expect_warning(q <- cat_test_plot(many, names(many), type = "upset", stat_level = TRUE), "20.*31")
  expect_equal(ggplot2::ggplot_build(q)$data[[1]]$count, rep(1, 20))
})

test_that("plt_cat keeps distinct numeric values when their short labels coincide", {
  for (x in list(c(1e15, 1e15 + 1), c(1, 1 + .Machine$double.eps))) {
    d <- data.frame(A = c(x, NA))
    p <- cat_test_plot(d, "A", stat = "count", NA_stat = TRUE)
    expect_equal(p$data$n, rep(1L, 3))
    labels <- as.character(p$data$stat_var)[1:2]
    expect_identical(as.numeric(labels), x)
    expect_length(unique(labels), 2L)
    q <- cat_test_plot(data.frame(A = "x", g = x), "A", "g", stat = "count")
    expect_equal(q$data$n, c(1L, 1L))
  }
  p <- cat_test_plot(data.frame(A = c(1.2, 3.4)), "A")
  expect_equal(as.character(p$data$stat_var), c("1.2", "3.4"))
})

test_that("plt_cat keeps precise classed numeric and complex categories distinct", {
  skip_if_not_installed("haven")
  x <- c(1e15, 1e15 + 1, NA_real_)
  inputs <- list(I(x), haven::labelled(x),
                 haven::labelled_spss(c(x[1:2], 99), na_values = 99),
                 c(1 + 1i, (1 + .Machine$double.eps) + 1i, NA_complex_))
  for (values in inputs) {
    d <- data.frame(row = seq_along(values))
    d[["A"]] <- values
    p <- cat_test_plot(d, "A", stat = "count", NA_stat = TRUE)
    expect_equal(p$data$n, rep(1L, 3))
    expect_length(unique(as.character(p$data$stat_var)), 3L)
    q <- cat_test_plot(d, "A", stat = "count")
    expect_equal(q$data$n, c(1L, 1L))
  }
})

test_that("plt_cat resolves precise classed and complex positive values", {
  skip_if_not_installed("haven")
  skip_if_not_installed("ggupset")
  withr::local_options(lifecycle_verbosity = "quiet")
  x <- c(1e15, 1e15 + 1, 1e15)
  inputs <- list(I(x), haven::labelled(x), haven::labelled_spss(x, na_values = 99),
                 c(1 + 1i, (1 + .Machine$double.eps) + 1i, 1 + 1i))
  for (values in inputs) {
    d <- data.frame(B = c(TRUE, FALSE, FALSE))
    d[["A"]] <- values
    p <- cat_test_plot(d, c("A", "B"), type = "upset",
                      stat_level = list(A = values[2], B = TRUE))
    expect_equal(p$data$intersection, list("B", "A"))
    expect_equal(ggplot2::ggplot_build(p)$data[[1]]$count, c(1, 1))
  }
})

test_that("plt_cat resolves numeric membership against precise category labels", {
  skip_if_not_installed("ggupset")
  withr::local_options(lifecycle_verbosity = "quiet")
  d <- data.frame(A = c(1e15, 1e15 + 1, 1e15), B = c(TRUE, FALSE, FALSE))
  p <- cat_test_plot(d, c("A", "B"), type = "upset",
                    stat_level = list(A = 1e15 + 1, B = TRUE))
  expect_equal(p$data$intersection, list("B", "A"))
  expect_equal(ggplot2::ggplot_build(p)$data[[1]]$count, c(1, 1))
  if (requireNamespace("bit64", quietly = TRUE)) {
    d <- data.frame(A = bit64::as.integer64(c("9007199254740993", "9007199254740994")),
                    B = bit64::as.integer64(c("9007199254740994", "9007199254740993")))
    p <- cat_test_plot(d, c("A", "B"), type = "upset",
                      stat_level = bit64::as.integer64("9007199254740993"))
    expect_equal(p$data$intersection, list("A", "B"))
  }
})

test_that("plt_cat matches mixed integer64 selectors without lossy conversion", {
  skip_if_not_installed("ggupset")
  skip_if_not_installed("bit64")
  withr::local_options(lifecycle_verbosity = "quiet")
  ids <- bit64::as.integer64(c("1000000000000000", "1000000000000001", "1000000000000001"))
  draw <- function(a, target) {
    d <- data.frame(A = a, B = c(FALSE, TRUE, FALSE))
    cat_test_plot(d, c("A", "B"), type = "upset",
                  stat_level = list(A = target, B = TRUE))
  }
  expect_equal(draw(ids, 1e15)$data$intersection, list("A", "B"))
  expect_equal(draw(c(1e15, 2, 2), ids[1])$data$intersection, list("A", "B"))
  expect_error(draw(ids, 1.9), "stat_level.*integer64.*loss")
  expect_error(draw(c(2^53, 2, 2), bit64::as.integer64("9007199254740993")),
               "stat_level.*integer64.*loss")
})

test_that("plt_cat does not match a rounded numeric label as an exact value", {
  skip_if_not_installed("ggupset")
  withr::local_options(lifecycle_verbosity = "quiet")
  near_one <- 1 + .Machine$double.eps
  d <- data.frame(A = c(near_one, 2, 2), B = c(FALSE, TRUE, FALSE))
  p <- cat_test_plot(d, c("A", "B"), type = "upset",
                    stat_level = list(A = 1, B = TRUE))
  expect_equal(p$data$intersection, list("B"))
  q <- cat_test_plot(d, c("A", "B"), type = "upset",
                    stat_level = list(A = near_one, B = TRUE))
  expect_equal(q$data$intersection, list("A", "B"))

  d <- data.frame(A = c(2, near_one, near_one), B = c(FALSE, FALSE, TRUE))
  p <- cat_test_plot(d, c("A", "B"), type = "upset")
  expect_equal(p$data$intersection, list("A", "B"))
})

test_that("plt_cat matches exact timestamps across time zones without label collisions", {
  skip_if_not_installed("ggupset")
  withr::local_options(lifecycle_verbosity = "quiet")
  start <- as.POSIXct("2026-11-05 12:00:00", tz = "UTC")
  local_time <- as.POSIXct("2026-11-05 20:00:00", tz = "Asia/Shanghai")
  d <- data.frame(A = start + 0:2, B = c(FALSE, TRUE, FALSE))
  p <- cat_test_plot(d, c("A", "B"), type = "upset",
                    stat_level = list(A = local_time, B = TRUE))
  expect_equal(p$data$intersection, list("A", "B"))
})

test_that("plt_cat does not switch binary sets to observed negatives", {
  skip_if_not_installed("ggupset")
  withr::local_options(lifecycle_verbosity = "quiet")
  for (negative in list(rep(FALSE, 3), factor(rep("No", 3), levels = c("No", "Yes")))) {
    d <- data.frame(A = negative, B = c(FALSE, TRUE, FALSE))
    p <- cat_test_plot(d, c("A", "B"), type = "upset")
    expect_equal(p$data$intersection, list("B"))
  }
  d <- data.frame(A = rep(FALSE, 3), B = c(FALSE, TRUE, FALSE))
  p <- cat_test_plot(d, c("A", "B"), type = "upset",
                     stat_level = list(A = FALSE, B = TRUE))
  expect_equal(p$data$intersection, list("A", c("A", "B"), "A"))
})

test_that("plt_cat UpSet excludes all-missing columns from automatic membership", {
  skip_if_not_installed("ggupset")
  withr::local_options(lifecycle_verbosity = "quiet")
  d <- data.frame(A = rep(NA_character_, 3), B = c(FALSE, TRUE, FALSE))
  p <- cat_test_plot(d, c("A", "B"), type = "upset", NA_stat = TRUE)
  expect_equal(p$data$intersection, list("B"))
  q <- cat_test_plot(d, c("A", "B"), type = "upset", NA_stat = TRUE,
                    stat_level = list(A = "NA", B = TRUE))
  expect_equal(q$data$intersection, list("A", c("A", "B"), "A"))
})

test_that("plt_cat Venn keeps all-missing columns empty under automatic membership", {
  skip_if_not_installed("ggVennDiagram")
  d <- data.frame(A = rep(NA_real_, 3), B = c(FALSE, TRUE, FALSE))
  p <- cat_test_plot(d, c("A", "B"), type = "venn", NA_stat = TRUE)
  regions <- unique(p$layers[[1]]$data[c("id", "count")])
  expect_equal(sort(regions$count), c(0, 0, 1))
})

test_that("plt_cat split backgrounds keep one category colour mapping", {
  d <- data.frame(category = rep(c("A", "B"), 4),
                  group = rep(c("G1", "G2", "G2", "G3"), each = 2),
                  region = rep(c("North", "South", "South", "East"), each = 2),
                  site = rep(c("one", "two"), each = 4))
  for (type in c("bar", "trend", "dot")) for (colors in list(NULL, c("red", "blue", "green"))) {
    p <- cat_test_plot(d, "category", "group", split.by = "site", position = "dodge",
                      type = type, bg.by = "region", bg_palette = colors)
    backgrounds <- lapply(seq_len(length(p)), function(i) p[[i]]$layers[[1]]$data)
    south <- vapply(backgrounds, function(x) x$fill[x$bg == "South"], "")
    expect_equal(south[1], south[2])
    b <- lapply(seq_len(length(p)), function(i) ggplot2::ggplot_build(p[[i]]))
    expect_equal(as.character(b[[1]]$data[[1]]$fill[2]), as.character(b[[2]]$data[[1]]$fill[1]))
  }
})

test_that("plt_cat split dot sizes use a shared quantity scale", {
  d <- data.frame(category = rep(c("A", "B", "A", "B"), c(1, 2, 10, 20)),
                  site = rep(c("one", "two"), c(3, 30)))
  p <- cat_test_plot(d, "category", split.by = "site", type = "dot", stat = "count")
  b <- lapply(seq_len(length(p)), function(i) ggplot2::ggplot_build(p[[i]]))
  expect_equal(b[[1]]$plot$scales$get_scales("size")$get_limits(), c(1, 20))
  expect_equal(b[[2]]$plot$scales$get_scales("size")$get_limits(), c(1, 20))
  expect_equal(b[[2]]$data[[1]]$size / b[[1]]$data[[1]]$size, rep(sqrt(10), 2))
  expect_equal(p[[1]]$data$n, c(1L, 2L))
  expect_equal(p[[2]]$data$n, c(10L, 20L))
  g <- patchwork::patchworkGrob(p)
  guide <- cat_test_text(g$grobs[[which(g$layout$name == "guide-box")]])
  expect_equal(sum(guide %in% c("20", "20.0")), 1L)
  scale <- p[[1]]$scales$get_scales("size")
  scale$limits <- c(0, 100)
  expect_equal(p[[2]]$scales$get_scales("size")$limits, c(1, 20))
})

test_that("plt_cat split Venn fills use a shared quantity scale", {
  skip_if_not_installed("ggVennDiagram")
  d <- data.frame(A = TRUE, B = TRUE, site = rep(c("one", "two"), c(1, 10)))
  p <- suppressMessages(cat_test_plot(d, c("A", "B"), split.by = "site", type = "venn",
                                     stat_level = TRUE, label = TRUE))
  b <- lapply(seq_len(length(p)), function(i) ggplot2::ggplot_build(p[[i]]))
  for (panel in b) expect_equal(panel$plot$scales$get_scales("fill")$get_limits(), c(0, 10))
  expect_false(identical(unique(b[[1]]$data[[1]]$fill), unique(b[[2]]$data[[1]]$fill)))
  expect_equal(vapply(seq_len(length(p)), function(i) max(p[[i]]$layers[[1]]$data$count), 0), c(1, 10))
  g <- patchwork::patchworkGrob(p)
  guide <- cat_test_text(g$grobs[[which(g$layout$name == "guide-box")]])
  expect_equal(sum(guide == "count"), 1L)
})

test_that("plt_cat Venn omits undefined percentages for empty memberships", {
  skip_if_not_installed("ggVennDiagram")
  labels <- function(p) {
    unique(unlist(lapply(ggplot2::ggplot_build(p)$data, function(layer) {
      as.character(layer$label)
    }), use.names = FALSE))
  }
  d <- data.frame(A = c(FALSE, FALSE), B = c(FALSE, FALSE))
  p <- cat_test_plot(d, c("A", "B"), type = "venn", stat_level = TRUE, label = TRUE)
  expect_setequal(labels(p), c("A", "B", "0"))
  expect_s3_class(ggplot2::ggplotGrob(p), "gtable")
  hidden <- cat_test_plot(d, c("A", "B"), type = "venn", stat_level = TRUE)
  expect_setequal(labels(hidden), c("A", "B"))
  d <- data.frame(A = c(TRUE, FALSE), B = c(TRUE, FALSE),
                  site = c("positive", "negative"))
  split <- cat_test_plot(d, c("A", "B"), split.by = "site", type = "venn",
                        stat_level = TRUE, label = TRUE)
  expect_setequal(labels(split[[2]]), c("A", "B", "0"))
  positive <- labels(split[[1]])
  expect_equal(positive[grepl("100%", positive, fixed = TRUE)], "1\n(100%)")
})

test_that("plt_cat Venn honours region alpha and label background controls", {
  skip_if_not_installed("ggVennDiagram")
  d <- data.frame(A = c(TRUE, TRUE, FALSE), B = c(FALSE, TRUE, TRUE))
  p <- suppressMessages(cat_test_plot(d, c("A", "B"), type = "venn", label = TRUE,
                                     alpha = 0.25, label.bg = "yellow", label.bg.r = 0.7))
  b <- ggplot2::ggplot_build(p)
  label <- which(vapply(p$layers, function(layer) inherits(layer$geom, "GeomLabel"), FALSE))
  expect_equal(unique(b$data[[1]]$alpha), 0.25)
  expect_equal(unique(b$data[[label]]$fill), "yellow")
  expect_equal(as.numeric(p$layers[[label]]$geom_params$label.r), 0.7)
  q <- suppressMessages(cat_test_plot(d, c("A", "B"), type = "venn", label = TRUE,
                                     alpha = 1, label.bg = "white", label.bg.r = 0.1))
  expect_equal(unique(ggplot2::ggplot_build(q)$data[[1]]$alpha), 1)
  expect_equal(p$layers[[1]]$data$count, q$layers[[1]]$data$count)
  if (requireNamespace("ragg", quietly = TRUE)) {
    capture <- function(p) {
      get <- ragg::agg_capture(width = 350, height = 300, units = "px")
      on.exit(grDevices::dev.off())
      print(p)
      get()
    }
    expect_false(identical(capture(p), capture(q)))
  }
})

test_that("plt_cat matches named positive vectors by column name", {
  skip_if_not_installed("ggupset")
  withr::local_options(lifecycle_verbosity = "quiet")
  d <- data.frame(A = c("Yes", "No", "Yes"), B = c("No", "No", "Yes"))
  p <- cat_test_plot(d, c("A", "B"), type = "upset", stat_level = c(A = "Yes", B = "No"))
  q <- cat_test_plot(d, c("A", "B"), type = "upset", stat_level = c(B = "No", A = "Yes"))
  expect_equal(q$data$intersection, p$data$intersection)
  positional <- cat_test_plot(d, c("A", "B"), type = "upset", stat_level = c("Yes", "No"))
  expect_equal(positional$data$intersection, p$data$intersection)
  expect_error(plt_cat(d, c("A", "B"), type = "upset", stat_level = c(A = "Yes")), "missing.*B")
  expect_error(plt_cat(d, c("A", "B"), type = "upset", stat_level = c(A = "Yes", A = "No")), "unique")
  expect_error(plt_cat(d, c("A", "B"), type = "upset", stat_level = list(A = "Yes", B = "No", typo = "Yes")), "unknown.*typo")
  d <- data.frame(A = c(1e15, 1e15 + 1, 1e15), B = c(1, 0, 0))
  p <- cat_test_plot(d, c("A", "B"), type = "upset", stat_level = c(B = 1, A = 1e15 + 1))
  expect_equal(p$data$intersection, list("B", "A"))
})

test_that("plt_cat checks retained levels and impossible frequency grids early", {
  d <- data.frame(A = factor(c("a1", "a2"), levels = paste0("a", seq_len(101))),
                  g = factor(c("g1", "g2")))
  expect_error(plt_cat(d, "A", "g", keep_empty = TRUE, palette = "red"), "100 levels")
  p <- cat_test_plot(d, "A", "g", stat = "count", keep_empty = FALSE, palette = "red")
  expect_equal(sum(p$data$n), 2L)
  q <- cat_test_plot(d, "A", "g", stat = "count", keep_empty = TRUE, force = TRUE, palette = "red")
  expect_equal(nrow(q$data), 202L)
  expect_equal(sum(q$data$n), 2L)
  huge <- data.frame(A = factor(c("a1", "a2"), levels = paste0("a", seq_len(50000))),
                     g = factor(c("g1", "g2"), levels = paste0("g", seq_len(50000))))
  expect_error(plt_cat(huge, "A", "g", keep_empty = TRUE, force = TRUE, palette = "red"),
               "frequency table.*2\\^31")
})

test_that("cold integer64 categories respect the cardinality guard", {
  skip_if_not_installed("bit64")
  scratch <- withr::local_tempdir()
  functions <- file.path(scratch, "functions.R")
  input <- file.path(scratch, "input.rds")
  script <- file.path(scratch, "verify.R")
  dump(c("plt_cat", ".register_integer64", ".cat_time_key"), functions, envir = environment(plt_cat))
  saveRDS(data.frame(x = bit64::as.integer64(-seq_len(101))), input)
  writeLines(c(sprintf("source(%s)", deparse(functions)),
    sprintf("d <- readRDS(%s)", deparse(input)),
    "stopifnot(!('bit64' %in% loadedNamespaces()))",
    "error <- tryCatch(plt_cat(d, 'x', palette = stop('PALETTE_EVALUATED')), error = conditionMessage)",
    "stopifnot(grepl('100 levels', error, fixed = TRUE))",
    "cat('COLD_LIMIT_OK\n')"), script)
  output <- suppressWarnings(system2(file.path(R.home('bin'), 'Rscript'), c('--vanilla', shQuote(script)), stdout = TRUE, stderr = TRUE))
  expect_null(attr(output, 'status'), info = paste(output, collapse = '\n'))
  expect_identical(tail(output, 1L), 'COLD_LIMIT_OK')
})

test_that("categorical plots combine missing checks before subsetting", {
  d <- data.frame(a = factor(c("A", NA, "B", "A", "B", "A")),
    b = factor(c("X", "X", NA, "Y", "Y", "X"), exclude = NULL),
    g = rep(c("G1", "G2"), 3L))
  fn <- plt_cat
  env <- new.env(parent = environment(fn))
  subsets <- 0L
  env[["["]] <- function(x, ...) {
    result <- base::`[`(x, ...)
    if (is.data.frame(x) && is.data.frame(result) && all(c("a", "b") %in% names(x)) &&
        nrow(result) < nrow(x)) subsets <<- subsets + 1L
    result
  }
  environment(fn) <- env
  actual <- fn(d, stat.by = "a", group.by = "b", NA_stat = FALSE)
  keep <- !is.na(as.character(d$a)) & !is.na(as.character(d$b))
  reference <- plt_cat(d[keep, ], stat.by = "a", group.by = "b", NA_stat = FALSE)
  expect_identical(subsets, 1L)
  expect_equal(actual$data, reference$data)
})

test_that("categorical UpSet retains a source named intersection", {
  skip_if_not_installed("ggupset")
  withr::local_options(lifecycle_verbosity = "quiet")
  d <- data.frame(intersection = c(TRUE, FALSE, TRUE), B = c(TRUE, TRUE, FALSE))
  p <- cat_test_plot(d, names(d), type = "upset")
  expect_identical(as.character(p$data$intersection), c("TRUE", "FALSE", "TRUE"))
  lists <- Filter(is.list, as.list(p$data))
  expect_length(lists, 1L)
  expect_identical(lists[[1L]], list(c("intersection", "B"), "B", "intersection"))
  expect_equal(sum(ggplot2::layer_data(p)$count), nrow(d))
})

test_that("categorical UpSet reuses repeated membership patterns", {
  skip_if_not_installed("ggupset")
  withr::local_options(lifecycle_verbosity = "quiet")
  d <- data.frame(A = rep(c(TRUE, FALSE, FALSE, TRUE), 20L),
    B = rep(c(FALSE, TRUE, FALSE, TRUE), 20L))
  fn <- .plt_cat_upset
  env <- new.env(parent = environment(fn))
  env$apply <- function(...) stop("rebuilt every membership row")
  environment(fn) <- env
  local_mocked_bindings(.plt_cat_upset = fn, .package = "UtilsR")
  p <- cat_test_plot(d, names(d), type = "upset")
  expect_identical(p$data$intersection, rep(list("A", "B", c("A", "B")), 20L))
  expect_equal(sum(ggplot2::layer_data(p)$count), 60)
})

test_that("categorical limits count SPSS missing values as one display group", {
  skip_if_not_installed("haven")
  d <- data.frame(s = haven::labelled_spss(c(1, 2, 101:201), na_range = c(101, 201)))
  p <- cat_test_plot(d, "s", stat = "count")
  expect_equal(p$data$n, c(1L, 1L))
  with_missing <- cat_test_plot(d, "s", stat = "count", NA_stat = TRUE)
  expect_equal(sort(with_missing$data$n), c(1L, 1L, 101L))
})

test_that("categorical limits count distinct period components", {
  skip_if_not_installed("lubridate")
  d <- data.frame(s = lubridate::period(months = seq_len(101L)))
  expect_error(plt_cat(d, "s", palette = "steelblue"), "100 levels")
  small <- cat_test_plot(d[c(2L, 1L, 2L), , drop = FALSE], "s", stat = "count")
  expect_equal(sort(small$data$n), c(1L, 2L))
})

test_that("sparse categorical counts avoid building an empty grid", {
  d <- data.frame(s = ordered(c("b", "", "b", "c"), levels = c("c", "b", "a", "")),
    g = factor(c("z", "z", "z", "y"), levels = c("z", "unused", "y")))
  fn <- .prepare_cat_data
  env <- new.env(parent = environment(fn))
  env$table <- function(...) stop("built the full categorical grid")
  environment(fn) <- env
  for (stat in c("count", "percent")) {
    original <- .prepare_cat_data(d, "s", "g", stat, keep_empty = TRUE)
    expected <- original[original$n > 0L, , drop = FALSE]
    expect_identical(fn(d, "s", "g", stat), expected)
  }
})

test_that("categorical missingness checks use ordinary factor codes", {
  d <- data.frame(s = ordered(rep(c("a", NA, "b"), 20L)))
  fn <- plt_cat
  env <- new.env(parent = environment(fn))
  env$as.character <- function(x, ...) {
    if (identical(x, d$s)) stop("converted every factor row")
    base::as.character(x, ...)
  }
  environment(fn) <- env
  invisible(utils::capture.output(p <- suppressMessages(fn(d, "s", stat = "count"))))
  expect_identical(p$data$n, c(20L, 20L))
})

test_that("categorical Sankey paths reshape their weights without backend grouping", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(A = c("a", "b", "a", "a"), B = c("x", "y", "x", "x"),
                  C = c("u", "v", "u", "u"))
  expected <- cat_test_plot(d, names(d), type = "sankey")$data
  local_mocked_bindings(make_long = function(...) stop("re-expanded weighted paths"),
                        .package = "ggsankey")
  result <- cat_test_plot(d, names(d), type = "sankey")$data
  expect_identical(result, expected)
  expect_identical(result$next_node, c("x", "u", NA, "y", "v", NA))
  expect_identical(result$value, c(3L, 3L, 3L, 1L, 1L, 1L))
})

test_that("categorical panels avoid scanning the split column for each plot", {
  d <- data.frame(value = c("a", "b", "b", "a", "b"), panel = factor(
    c("P2", "P1", "", "P2", NA), levels = c("P2", "", "P1", "unused")))
  expected <- cat_test_plot(d, "value", split.by = "panel", NA_stat = TRUE, save = NULL)
  fn <- plt_cat
  env <- new.env(parent = environment(fn))
  env[["=="]] <- function(x, y) {
    if (identical(substitute(x), quote(data[[split.by]]))) stop("rescanned the split column")
    base::`==`(x, y)
  }
  environment(fn) <- env
  result <- suppressMessages(fn(d, "value", split.by = "panel", NA_stat = TRUE, save = NULL))
  expect_length(result, length(expected))
  for (i in seq_along(expected)) {
    expect_identical(result[[i]]$data, expected[[i]]$data)
    expect_identical(result[[i]]$labels$title, expected[[i]]$labels$title)
  }
})

test_that("categorical set palettes use observed factor codes", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = ordered(c("", "b", "", "b"), levels = c("unused", "b", "")),
                  b = factor(c("x", "y", "x", "x"), levels = c("y", "x", "absent")))
  expected <- cat_test_plot(d, names(d), type = "sankey", save = NULL)
  fn <- plt_cat
  env <- new.env(parent = environment(fn))
  env$factor <- function(x, ...) {
    if (identical(substitute(x), quote(data[[s]]))) stop("rebuilt factor columns for the palette")
    base::factor(x, ...)
  }
  environment(fn) <- env
  result <- suppressMessages(fn(d, names(d), type = "sankey", save = NULL))
  expect_identical(result$data, expected$data)
  expect_identical(result$scales$get_scales("fill")$palette(4L),
                   expected$scales$get_scales("fill")$palette(4L))
})

test_that("categorical plots project selected data.table columns without a full copy", {
  skip_if_not_installed("data.table")
  d <- data.frame(value = c("A", "B", "B", "A"), group = c("g1", "g1", "g2", "g2"))
  table <- data.table::as.data.table(d)
  table$payload <- lapply(seq_len(nrow(table)), function(i) raw(10000L))
  before <- data.table::copy(table)
  fn <- plt_cat
  env <- new.env(parent = environment(fn))
  env$as.data.frame <- function(x, ...) {
    if (inherits(x, "data.table") && "payload" %in% names(x)) stop("copied unused data.table columns")
    base::as.data.frame(x, ...)
  }
  environment(fn) <- env
  result <- suppressMessages(fn(table, "value", "group", save = NULL))
  expected <- cat_test_plot(d, "value", "group", save = NULL)
  expect_identical(result$data, expected$data)
  expect_identical(table, before)
})

test_that("categorical set membership reads factor levels rather than every label", {
  d <- data.frame(A = factor(c("", "one", NA, "")), B = ordered(c("x", "x", "y", "y")))
  levels <- list(A = "", B = "x")
  fn <- .build_set_list
  env <- new.env(parent = environment(fn))
  env$as.character <- function(x, ...) {
    if (is.factor(x) && length(x) == nrow(d)) stop("converted all factor observations")
    base::as.character(x, ...)
  }
  environment(fn) <- env
  expect_identical(fn(d, names(d), levels), list(A = c(1L, 4L), B = c(1L, 2L)))
})

test_that("UpSet separator fallback encodes each visible combination once", {
  skip_if_not_installed("ggupset")
  withr::local_options(lifecycle_verbosity = "quiet")
  d <- data.frame(A = rep(c(TRUE, FALSE, TRUE), c(100L, 120L, 120L)),
                  B = rep(c(FALSE, TRUE, TRUE), c(100L, 120L, 120L)))
  names(d)[2L] <- "B-__-__-_-old"
  expected <- cat_test_plot(d, names(d), type = "upset", stat_level = TRUE, save = NULL)
  fn <- .plt_cat_upset
  env <- new.env(parent = environment(fn))
  env$vapply <- function(X, FUN, FUN.VALUE, ...) {
    if (is.list(X) && length(X) == nrow(d)) stop("formatted repeated intersection rows")
    base::vapply(X, FUN, FUN.VALUE, ...)
  }
  environment(fn) <- env
  local_mocked_bindings(.plt_cat_upset = fn, .package = "UtilsR")
  result <- cat_test_plot(d, names(d), type = "upset", stat_level = TRUE, save = NULL)
  expect_identical(result$scales$get_scales("x")$limits, expected$scales$get_scales("x")$limits)
  expect_equal(ggplot2::layer_data(result)$count, ggplot2::layer_data(expected)$count)
})

test_that("categorical cardinality checks only observed or displayed values", {
  labels <- sprintf("level-%03d", seq_len(100L))
  for (x in list(c(labels, NA), c(seq_len(100L), NA_real_, NaN),
                 factor(c(labels, NA), levels = c(labels, NA), exclude = NULL))) {
    d <- data.frame(value = x)
    result <- cat_test_plot(d, "value", NA_stat = FALSE, palette = "hcl_Blues", save = NULL)
    expect_identical(nrow(result$data), 100L)
    expect_error(cat_test_plot(d, "value", NA_stat = TRUE, save = NULL), "100 levels")
  }
})

test_that("dense categorical counts tabulate existing factor codes", {
  d <- data.frame(s = ordered(c("c", "", "c", "b", NA), levels = c("", "c", "a", "b")),
    g = factor(c("Z", "Z", "Z", "X", "X"), levels = c("Z", "Y", "X")))
  native <- table(d$s, d$g)
  fn <- .prepare_cat_data
  env <- new.env(parent = environment(fn))
  env$table <- function(...) stop("rebuilt a table from category labels")
  environment(fn) <- env
  for (mode in c("count", "percent")) {
    out <- fn(d, "s", "g", mode, NA_stat = FALSE, keep_empty = TRUE)
    expect_identical(out$n, as.integer(native))
    expect_identical(levels(out$stat_var), levels(d$s))
    expect_identical(levels(out$group_var), levels(d$g))
    if (mode == "percent") expect_equal(out$value, c(1/3, 2/3, 0, 0, rep(0, 7L), 1) * 100)
  }
})

test_that("categorical trend and area labels reuse plotted coordinates", {
  d <- data.frame(
    category = rep(c("", "present"), 4L),
    group = factor(rep(c("later", "earlier", NA, "later"), each = 2L),
                   levels = c("later", "unused", "earlier"), ordered = TRUE)
  )
  fn <- .add_cat_labels
  env <- new.env(parent = environment(fn))
  env$factor <- function(...) stop("rebuilt categorical label coordinates")
  environment(fn) <- env
  local_mocked_bindings(.add_cat_labels = fn, .package = "UtilsR")
  for (type in c("trend", "area")) for (keep_empty in c(FALSE, TRUE)) {
    p <- cat_test_plot(d, "category", "group", type = type, stat = "count",
                      NA_stat = TRUE, keep_empty = keep_empty, label = TRUE)
    labels <- p$layers[[length(p$layers)]]$data
    expect_true(length(p$data$x_num) > 0L)
    expect_identical(labels$x_num, p$data$x_num)
    expect_length(labels$label_text, nrow(p$data))
  }
})

test_that("categorical Sankey axes relabel stage codes directly", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(first = c("one", "one", "two", NA),
                  next_x = c("red", "red", "blue", "blue"),
                  last = c("yes", "yes", "no", "yes"))
  vars <- c("last", "next_x", "first")
  expected <- cat_test_plot(d, vars, type = "sankey", NA_stat = TRUE)
  fn <- .plt_cat_sankey
  env <- new.env(parent = environment(fn))
  env$factor <- function(x, levels, ...) {
    if (!missing(levels) && all(startsWith(levels, ".stage")))
      stop("matched categorical Sankey stages again")
    if (missing(levels)) base::factor(x, ...) else base::factor(x, levels = levels, ...)
  }
  environment(fn) <- env
  local_mocked_bindings(.plt_cat_sankey = fn, .package = "UtilsR")
  actual <- cat_test_plot(d, vars, type = "sankey", NA_stat = TRUE)
  expect_identical(actual$data, expected$data)
  expect_identical(levels(actual$data$x), vars)
  expect_identical(is.na(actual$data$next_x), as.character(actual$data$x) == "first")
})

test_that("background group checks use row-aligned assignments", {
  d <- data.frame(group = rep(c("B", NA, "A", "extra"), 100L),
                  bg = rep(c("blue", "grey", "red", "other"), 100L))
  args <- list(group.by = "group", bg.by = "bg", bg_alpha = 0.1,
               axis_levels = c("A", "unused", "B", NA_character_), continuous = TRUE)
  expected <- do.call(.build_bg_layer, c(list(data = d), args))
  fn <- .build_bg_layer
  env <- new.env(parent = environment(fn))
  env$split <- function(...) stop("split all background observations")
  environment(fn) <- env
  draw <- function(data) do.call(fn, c(list(data = data), args))
  expect_identical(draw(d)$data, expected$data)
  d$bg[7L] <- NA_character_
  expect_warning(result <- draw(d), "strict superset")
  expect_null(result)
  d$bg[7L] <- "different"
  expect_warning(result <- draw(d), "strict superset")
  expect_null(result)
})

test_that("categorical continuous renderers encode x at most once", {
  d <- data.frame(category = rep(c("", "present"), 3L),
    group = ordered(rep(c("late", "early", NA), each = 2L),
                    levels = c("late", "unused", "early")))
  for (type in c("trend", "area")) {
    draw <- function() cat_test_plot(d, "category", "group", type = type,
      stat = "count", NA_stat = TRUE, keep_empty = TRUE, label = TRUE)
    expected <- draw()
    name <- paste0(".plt_cat_", type)
    fn <- get(name, envir = asNamespace("UtilsR"))
    env <- new.env(parent = environment(fn))
    calls <- 0L
    env$factor <- function(x, ...) {
      calls <<- calls + 1L
      if (calls > 1L) stop("encoded the continuous categorical axis twice")
      base::factor(x, ...)
    }
    environment(fn) <- env
    do.call(local_mocked_bindings, c(stats::setNames(list(fn), name),
      list(.package = "UtilsR", .env = environment())))
    actual <- draw()
    expect_lte(calls, 1L)
    expect_identical(actual$data, expected$data)
    expect_identical(ggplot2::ggplot_build(actual)$data, ggplot2::ggplot_build(expected)$data)
  }
})

test_that("complete categorical factors bypass missing label conversion", {
  d <- data.frame(a = ordered(rep(c("", "b"), 30L), levels = c("unused", "b", "")),
                  b = factor(rep(c("one", "two", "one"), 20L)))
  expected <- cat_test_plot(d, "a", "b", NA_stat = TRUE, keep_empty = TRUE)
  fn <- plt_cat
  env <- new.env(parent = environment(fn))
  env$as.character <- function(x, ...) {
    if (identical(substitute(x), quote(data[[col]])) && is.factor(x))
      stop("decoded a complete factor to check missing labels")
    base::as.character(x, ...)
  }
  environment(fn) <- env
  actual <- suppressMessages(fn(d, "a", "b", NA_stat = TRUE, keep_empty = TRUE))
  expect_identical(actual$data, expected$data)
})

test_that("univariate categorical counts use factor tallies", {
  d <- data.frame(x = factor(rep(c("x", "y", NA, ""), 100L), levels = c("unused", "", "y", "x")))
  fn <- .prepare_cat_data
  expected <- lapply(c(FALSE, TRUE), function(keep) fn(d, "x", NULL, "count", keep_empty = keep))
  env <- new.env(parent = environment(fn))
  env$table <- function(...) stop("built an intermediate table for univariate categorical counts")
  environment(fn) <- env
  expect_identical(lapply(c(FALSE, TRUE), function(keep) fn(d, "x", NULL, "count", keep_empty = keep)),
                   expected)
})

test_that("sparse categorical plot factors reuse observed cell codes", {
  d <- data.frame(s = ordered(rep(c("A", "B", "A"), 40L), levels = c("B", "", "A")),
                  g = factor(rep(c("Q", "P", ""), 40L), levels = c("", "P", "Q", "R")))
  fn <- .prepare_cat_data
  env <- new.env(parent = environment(fn))
  env$factor <- function(x, ...) {
    if (is.character(x) && length(x) == 3L) stop("re-encoded occupied categorical cells")
    base::factor(x, ...)
  }
  environment(fn) <- env
  for (mode in c("count", "percent")) {
    expect_identical(fn(d, "s", "g", mode), .prepare_cat_data(d, "s", "g", mode))
  }
})

test_that("categorical missing label generation waits for missing rows", {
  d <- data.frame(s = factor(c("a", "a", "NA", "b"), levels = c("a", "NA", "<NA>", "b")),
                  g = factor(c("N", "M", "N", "M"), levels = c("M", "N")))
  fn <- plt_cat
  env <- new.env(parent = environment(fn))
  env$make.unique <- function(names, ...) {
    if ("<NA>" %in% names && anyDuplicated(names)) stop("built a missing label for complete categories")
    base::make.unique(names, ...)
  }
  environment(fn) <- env
  draw <- function(f, d) suppressMessages(f(d, "s", "g", NA_stat = TRUE, keep_empty = TRUE))
  expect_identical(draw(fn, d)$data, draw(plt_cat, d)$data)
  d$s[1L] <- NA
  actual <- draw(plt_cat, d)
  expect_true("<NA>.1" %in% levels(actual$data$stat_var))
})

test_that("categorical panel splits reuse observed factor positions", {
  d <- data.frame(s = c("a", "b", "b", "a"),
                  site = factor(c("second", "", "", "second"), levels = c("", "unused", "second")))
  draw <- function(fn) suppressMessages(fn(d, "s", split.by = "site", stat = "count"))
  expected <- draw(plt_cat)
  fn <- plt_cat
  env <- new.env(parent = environment(fn))
  env$factor <- function(x, ...) {
    if (identical(substitute(x), quote(data[[split.by]]))) stop("re-encoded split panel factors")
    base::factor(x, ...)
  }
  environment(fn) <- env
  actual <- draw(fn)
  expect_length(actual, 2L)
  for (i in seq_along(expected)) {
    expect_identical(actual[[i]]$data, expected[[i]]$data)
    expect_identical(actual[[i]]$labels$title, expected[[i]]$labels$title)
  }
})

test_that("trend areas offset existing doubled coordinates directly", {
  d <- data.frame(group_var = factor(rep(c("a", "b", "c"), each = 2L)),
    stat_var = factor(rep(c("A", "B"), 3L)), value = 1:6)
  cols <- c(A = "red", B = "blue")
  native <- .plt_cat_trend(d, cols)
  fn <- .plt_cat_trend
  env <- new.env(parent = environment(fn))
  env$seq <- function(...) stop("allocated separate trend offsets")
  environment(fn) <- env
  actual <- fn(d, cols)
  expect_identical(actual$layers[[1L]]$data, native$layers[[1L]]$data)
  expect_equal(actual$layers[[1L]]$data$x_num,
    rep(rep(1:3, each = 2L), each = 2L) + c(-.3, .3))
})

test_that("group backgrounds use factor codes with known axis levels", {
  values <- factor(rep(c("z", "a", NA), 60L), levels = c("unused", "a", "z"))
  d <- data.frame(g = values, bg = rep(c("blue group", "red group", "missing group"), 60L))
  axes <- c("z", NA_character_, "a")
  expected <- .build_bg_layer(d, "g", "bg", .2, axis_levels = axes, continuous = TRUE)
  fn <- .build_bg_layer
  env <- new.env(parent = environment(fn))
  env$as.character <- function(x, ...) {
    if (identical(x, values)) stop("decoded every background group label")
    base::as.character(x, ...)
  }
  environment(fn) <- env
  actual <- fn(d, "g", "bg", .2, axis_levels = axes, continuous = TRUE)
  expect_identical(actual$data, expected$data)
})

test_that("univariate sparse categories count without dense empty bins", {
  d <- data.frame(s = factor(c("a", "c", NA, "a"), levels = c("a", "c", paste0("unused", 1:20000))))
  expected <- lapply(c("count", "percent"), function(stat) .prepare_cat_data(d, "s", NULL, stat))
  fn <- .prepare_cat_data
  env <- new.env(parent = environment(fn))
  env$tabulate <- function(bin, nbins) {
    if (nbins > nrow(d)) stop("allocated categorical bins for unused levels")
    base::tabulate(bin, nbins)
  }
  environment(fn) <- env
  actual <- lapply(c("count", "percent"), function(stat) fn(d, "s", NULL, stat))
  expect_identical(actual, expected)
})

test_that("categorical safety checks avoid dense unused factor bins", {
  d <- data.frame(s = factor(c("a", "b", "a", "b"),
    levels = c("a", "b", paste0("unused", seq_len(25000L)))))
  expected <- cat_test_plot(d, "s", label = FALSE)
  fn <- plt_cat
  env <- new.env(parent = environment(fn))
  env$tabulate <- function(bin, nbins) {
    if (nbins > nrow(d)) stop("allocated unused levels for a cardinality check")
    base::tabulate(bin, nbins)
  }
  environment(fn) <- env
  actual <- suppressMessages(fn(d, "s", label = FALSE))
  expect_identical(actual$data, expected$data)
})

test_that("categorical plots convert only their required tibble columns", {
  d <- tibble::tibble(s = c("a", "b", "a", "c"), unused = letters[1:4])
  expected <- cat_test_plot(d, "s", label = FALSE)
  fn <- plt_cat
  env <- new.env(parent = environment(fn))
  env$as.data.frame <- function(x, ...) {
    if ("unused" %in% names(x)) stop("converted unrelated categorical columns")
    base::as.data.frame(x, ...)
  }
  environment(fn) <- env
  actual <- suppressMessages(fn(d, "s", label = FALSE))
  expect_identical(actual$data, expected$data)
})

test_that("complete categorical factors avoid missingness row masks", {
  d <- data.frame(s = factor(rep(c("a", "b"), 200L)), g = factor(rep(c("x", "y"), each = 200L)))
  expected <- cat_test_plot(d, "s", "g", label = FALSE)$data
  fn <- plt_cat
  env <- new.env(parent = environment(fn))
  env$is.na <- function(x) {
    if (is.factor(x) && length(x) == nrow(d)) stop("allocated categorical factor row masks")
    base::is.na(x)
  }
  environment(fn) <- env
  expect_identical(suppressMessages(fn(d, "s", "g", label = FALSE))$data, expected)
})

test_that("categorical numeric positions reuse ordinary factor codes", {
  d <- data.frame(group_var = ordered(rep(c("C", "A"), each = 2L), levels = c("unused", "A", "B", "C")),
    stat_var = factor(rep(c("one", "two"), 2L)), value = 1:4)
  cols <- c(one = "red", two = "blue")
  original <- lapply(list(.plt_cat_trend, .plt_cat_area), function(fn) fn(d, cols)$data)
  clone <- function(fn) {
    env <- new.env(parent = environment(fn))
    env$factor <- function(x, ...) {
      if (is.factor(x) && identical(x, d$group_var)) stop("rebuilt categorical axis labels")
      base::factor(x, ...)
    }
    environment(fn) <- env
    fn
  }
  actual <- lapply(list(clone(.plt_cat_trend), clone(.plt_cat_area)), function(fn) fn(d, cols)$data)
  expect_identical(actual, original)
})

test_that("compound time keys format only distinct repeated tuples", {
  x <- lubridate::period(month = rep(c(1, 2, 4, NA_real_), 600))
  expected <- .cat_time_key(x)
  fn <- .cat_time_key
  environment(fn) <- list2env(list(sprintf = function(fmt, ...) {
    if (any(lengths(list(...)) > 8L)) stop("repeated time formatting")
    base::sprintf(fmt, ...)
  }), parent = environment(fn))
  expect_identical(fn(x), expected)
  start <- as.POSIXct("2020-01-01", tz = "UTC") + rep(0:3, 600)
  interval <- lubridate::interval(start, start + rep(c(10, 20, 30, 40), 600))
  expect_identical(fn(interval), .cat_time_key(interval))
  expect_identical(fn(x[1:4]), expected[1:4])
})

test_that("categorical Sankey stages reuse numeric factor codes", {
  d <- data.frame(a = factor(c("A", "B", "A"), levels = c("A", "B", "unused")),
    b = ordered(c("B", "A", "B"), levels = c("A", "B", "unused")))
  cols <- c(A = "red", B = "blue")
  expected <- .plt_cat_sankey(d, c("a", "b"), cols)
  fn <- .plt_cat_sankey
  environment(fn) <- list2env(list(factor = function(x, ...) {
    if (is.factor(x)) stop("factor stage text expansion")
    base::factor(x, ...)
  }), parent = environment(fn))
  result <- fn(d, c("a", "b"), cols)
  expect_identical(result$data, expected$data)
  expect_identical(ggplot2::ggplot_build(result)$data, ggplot2::ggplot_build(expected)$data)
})

test_that("sparse factor set membership scans only observed labels", {
  x <- factor(c("A", "B", NA, "A"), levels = c("A", "B", paste0("unused", 1:5000)))
  fn <- .cat_set_members
  environment(fn) <- list2env(list("%in%" = function(x, table) {
    if (length(x) > 4L) stop("unused membership dictionary")
    base::"%in%"(x, table)
  }), parent = environment(fn))
  expect_identical(fn(x, "A"), c(TRUE, FALSE, FALSE, TRUE))
  x <- addNA(x)
  expect_identical(fn(x, c("A", NA)), .cat_set_members(x, c("A", NA)))
})

test_that("complete ordinary set members skip missingness masks", {
  x <- stats::setNames(rep(c("A", "B"), 30), paste0("r", 1:60))
  fn <- .cat_set_members
  environment(fn) <- list2env(list(is.na = function(value) {
    if (identical(value, x)) stop("complete membership missingness rescan")
    base::is.na(value)
  }), parent = environment(fn))
  expected <- x == "A"
  expect_identical(fn(x, "A"), expected)
  missing <- c("A", NA_character_, "B")
  expect_identical(fn(missing, "A"), c(TRUE, FALSE, FALSE))
})

test_that("sparse grouped tallies exclude missing rows without a full grid", {
  unused <- paste0("unused", seq_len(48000L))
  d <- data.frame(s = factor(c("a", "a", "b", NA, "b"), levels = c("a", "b", unused)),
    g = factor(c("x", "x", "y", "x", NA), levels = c("x", "y", unused)))
  out <- .prepare_cat_data(d, "s", "g", "count", NA_stat = FALSE, keep_empty = FALSE)
  expect_identical(out$n, c(2L, 1L))
  expect_identical(rownames(out), c("1", "48004"))
  expect_identical(as.character(out$stat_var), c("a", "b"))
  expect_identical(as.character(out$group_var), c("x", "y"))
  pct <- .prepare_cat_data(d, "s", "g", "percent", NA_stat = FALSE, keep_empty = FALSE)
  expect_equal(pct$value, c(100, 100))
})

test_that("numeric categorical labels format only distinct observations", {
  d <- data.frame(s = rep(c(1, 1 + 2^-50, 2, NA_real_), 320), g = rep(c("B", "A"), 640))
  expected <- suppressMessages(plt_cat(d, "s", group.by = "g", NA_stat = TRUE, stat = "count"))
  fn <- plt_cat
  environment(fn) <- list2env(list(as.character = function(x, ...) {
    if (is.double(x) && length(x) > 1000L) stop("expanded numeric category text")
    base::as.character(x, ...)
  }), parent = environment(fn))
  actual <- suppressMessages(fn(d, "s", group.by = "g", NA_stat = TRUE, stat = "count"))
  expect_identical(actual$data, expected$data)
})

test_that("categorical plot factor drops use observed codes", {
  d <- data.frame(s = ordered(c("c", "a", "c"), levels = c("a", "unused", "c")),
    g = factor(c("B", "A", "B"), levels = c("A", "unused", "B")))
  expected <- plt_cat(d, "s", group.by = "g", stat = "count")
  fn <- plt_cat
  environment(fn) <- list2env(list(droplevels = function(x, ...) {
    if (is.factor(x)) stop("text-based categorical level drop")
    base::droplevels(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(d, "s", group.by = "g", stat = "count")$data, expected$data)
})

test_that("categorical level drops honor factor subclass methods", {
  seen <- 0L
  rlang::local_bindings(droplevels.utilsr_drop_levels = function(x, ...) {
    seen <<- seen + 1L
    NextMethod()
  }, .env = globalenv())
  x <- structure(factor(c("b", "a", "a"), levels = c("a", "unused", "b")),
    class = c("utilsr_drop_levels", "factor"))
  p <- plt_cat(data.frame(x = x), "x", stat = "count")
  expect_identical(seen, 1L)
  expect_identical(levels(p$data$stat_var), c("a", "b"))
})

test_that("missing categories use integer codes in ordinary factors", {
  d <- data.frame(s = structure(c(1L, 2L, 3L, NA_integer_, 2L), levels = c("NA", NA, "c"),
    class = c("ordered", "factor")), g = factor(c("A", "B", "A", "B", "A")))
  expected <- plt_cat(d, "s", group.by = "g", NA_stat = TRUE, stat = "count")
  fn <- plt_cat
  environment(fn) <- list2env(list(as.character = function(x, ...) {
    if (is.factor(x) && anyNA(levels(x))) stop("decoded missing categorical factor rows")
    base::as.character(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(d, "s", group.by = "g", NA_stat = TRUE, stat = "count")$data, expected$data)
})

test_that("categorical omission recognizes coded missing values without decoding", {
  group <- structure(c(1L, 2L, NA_integer_, 3L, 1L),
    levels = c("a", NA_character_, "b", "unused"), class = "factor")
  d <- data.frame(group = group)
  expected <- suppressMessages(plt_cat(d, "group", NA_stat = FALSE))
  fn <- plt_cat
  env <- new.env(parent = environment(fn))
  env$as.character <- function(x, ...) {
    if (identical(x, group)) stop("decoded missing category codes")
    base::as.character(x, ...)
  }
  environment(fn) <- env
  actual <- suppressMessages(fn(d, "group", NA_stat = FALSE))
  expect_identical(actual$data, expected$data)
})

test_that("categorical set palettes skip unused sparse factor bins", {
  skip_if_not_installed("ggupset")
  withr::local_options(lifecycle_verbosity = "quiet")
  d <- data.frame(a = factor(c("yes", "no", "yes"), levels = c("yes", "no", paste0("a", 1:1500))),
    b = factor(c("no", "yes", "yes"), levels = c("no", "yes", paste0("b", 1:1500))))
  args <- list(data = d, stat.by = c("a", "b"), type = "upset", stat_level = "yes")
  expected <- suppressMessages(do.call(plt_cat, args))
  fn <- plt_cat
  env <- new.env(parent = environment(fn))
  env$tabulate <- function(bin, nbins, ...) {
    if (nbins > 1500L) stop("counted unused set palette levels")
    base::tabulate(bin, nbins, ...)
  }
  environment(fn) <- env
  expect_identical(suppressMessages(do.call(fn, args))$data, expected$data)
})

test_that("ordinary chord frequencies use the prepared factor positions", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(a = ordered(c("A", "B", "A", "A"), levels = c("B", "unused", "A")),
    b = factor(c("z", "y", "z", "y"), levels = c("z", "absent", "y")))
  output <- NULL
  local_mocked_bindings(chordDiagram = function(x, ...) output <<- x, .package = "circlize")
  cols <- c(A = "red", B = "blue", z = "grey", y = "green")
  invisible(.plt_cat_chord(d, names(d), cols))
  expected <- output
  fn <- .plt_cat_chord
  env <- new.env(parent = environment(fn))
  env$table <- function(...) stop("rebuilt ordinary chord frequency factors")
  environment(fn) <- env
  invisible(fn(d, names(d), cols))
  expect_identical(output, expected)
})

test_that("categorical factor drops preserve named observations", {
  value <- stats::setNames(ordered(c("b", "a", NA), levels = c("b", "a")), letters[1:3])
  fn <- .cat_axis_factor
  env <- new.env(parent = environment(fn))
  env$match <- function(...) stop("matched every observed factor code")
  environment(fn) <- env
  expect_identical(fn(value), droplevels(value))
  sparse <- stats::setNames(factor(c("b", "a", NA), levels = c("b", "unused", "a")), letters[1:3])
  expect_identical(.cat_axis_factor(sparse), droplevels(sparse))
})

test_that("factor set membership handles missing codes in the lookup", {
  fn <- .cat_set_members
  env <- new.env(parent = environment(fn))
  env$is.na <- function(x) {
    if (is.factor(x)) stop("scanned all factor rows for missingness")
    base::is.na(x)
  }
  environment(fn) <- env
  for (extra in list(character(), paste0("unused", seq_len(300L)))) {
    x <- structure(c(a = 2L, b = NA_integer_, c = 3L, d = 1L),
      levels = c("A", NA_character_, "B", extra), class = "factor")
    expect_identical(fn(x, c(NA_character_, "B")), c(a = TRUE, b = FALSE, c = TRUE, d = FALSE))
    expect_identical(fn(x, "A"), c(a = FALSE, b = FALSE, c = FALSE, d = TRUE))
  }
})

test_that("rose arcs use the declared group positions in one frame", {
  skip_if_not_installed("geomtextpath")
  values <- c("b", "", "a")
  groups <- factor(rep(values, each = 2L), levels = c(values, "unused"))
  d <- data.frame(stat_var = factor(rep(c("X", "Y"), 3L)),
    group_var = groups, value = c(2, 3, 1, 4, 5, 4))
  cols <- c(X = "red", Y = "blue")
  fn <- .plt_cat_rose
  env <- new.env(parent = environment(fn))
  env$do.call <- function(what, args, ...) {
    if (identical(what, rbind)) stop("bound individual rose paths")
    base::do.call(what, args, ...)
  }
  environment(fn) <- env
  for (position in c("stack", "dodge")) {
    expected <- .plt_cat_rose(d, cols, position = position)$layers[[2L]]$data
    actual <- fn(d, cols, position = position)$layers[[2L]]$data
    expect_identical(actual, expected)
  }
})

test_that("scalar time keys format only repeated distinct values", {
  fn <- .cat_time_key
  env <- new.env(parent = environment(fn))
  env$sprintf <- function(fmt, x, ...) {
    if (identical(fmt, "%.17g") && length(x) > 1000L)
      stop("formatted every repeated scalar time value")
    base::sprintf(fmt, x, ...)
  }
  environment(fn) <- env
  for (x in list(as.Date("2026-04-01") + rep(c(0L, 1L, NA_integer_), 400L),
                 as.difftime(rep(c(-0, 1 / 3, NA), 400L), units = "hours"))) {
    expect_identical(fn(x), .cat_time_key(x))
  }
})

test_that("set defaults reuse observed labels before sorting the fallback", {
  d <- data.frame(set = rep(c("z", "a", NA_character_), 200L))
  fn <- .resolve_stat_level
  env <- new.env(parent = environment(fn))
  scanned <- 0L
  env$unique <- function(x, ...) {
    if (identical(x, d$set)) {
      scanned <<- scanned + 1L
      if (scanned > 1L) stop("collected observed labels again")
    }
    base::unique(x, ...)
  }
  environment(fn) <- env
  expect_identical(suppressMessages(fn(d, "set", NULL)), list(set = "a"))
  expect_identical(scanned, 1L)
})

test_that("dodged rose label radii reuse complete group observations", {
  skip_if_not_installed("geomtextpath")
  d <- data.frame(group_var = factor(rep(c("a", "b", "c"), each = 8L)),
    stat_var = factor(rep(letters[1:8], 3L)), value = seq_len(24L))
  colours <- rep("red", 8L)
  local_mocked_bindings(aggregate = function(...) {
    stop("aggregated a dodged rose radius by group")
  }, .package = "stats")
  p <- .plt_cat_rose(d, colours, position = "dodge")
  expect_identical(unique(p$layers[[2L]]$data$y), 24 * 1.15)
})

test_that("category background bands keep their resolved level positions", {
  d <- data.frame(group = factor(c("b", "a", NA, "b", "a", NA)), bg = rep(c("X", "Y", "Z"), 2L))
  fn <- .build_bg_layer
  env <- new.env(parent = environment(fn))
  env$factor <- function(x, ...) {
    if (identical(substitute(x), quote(group_levels))) stop("rematched background band labels")
    base::factor(x, ...)
  }
  environment(fn) <- env
  limits <- c("b", "unused", NA, "a")
  args <- list(d, "group", "bg", .4, c("red", "blue", "grey"), axis_levels = limits)
  actual <- do.call(fn, args)$data
  expect_identical(actual, do.call(.build_bg_layer, args)$data)
  expect_identical(as.integer(actual$x), c(1L, 3L, 4L))
  expect_identical(levels(actual$x), limits)
})

test_that("categorical UpSet membership codes preserve observed set combinations", {
  skip_if_not_installed("ggupset")
  d <- data.frame(A = rep(c(TRUE, FALSE, TRUE, FALSE), 30L),
    B = rep(c(FALSE, TRUE, TRUE, FALSE), 30L), C = rep(c(TRUE, FALSE), 60L))
  vars <- names(d)
  selectors <- setNames(rep(list("TRUE"), length(vars)), vars)
  fn <- .plt_cat_upset
  env <- new.env(parent = environment(fn))
  env$as.data.frame <- function(x, ...) {
    if (is.matrix(x) && ncol(x) == 3L) stop("constructed full membership columns for UpSet grouping")
    base::as.data.frame(x, ...)
  }
  environment(fn) <- env
  draw <- function(f, d, vars, selectors) f(d, vars, "red", stat_level = selectors)$data
  expect_identical(draw(fn, d, vars, selectors), draw(.plt_cat_upset, d, vars, selectors))
  for (i in seq_len(30L)) d[[paste0("extra", i)]] <- FALSE
  wide <- draw(fn, d, names(d), setNames(rep(list("TRUE"), ncol(d)), names(d)))
  expect_identical(wide$intersection, draw(fn, d, vars, selectors)$intersection)
})

test_that("sparse category percentages sum denominators from existing codes", {
  d <- data.frame(item = factor(rep(c("m", "n", "m", "n", "n"), 200L)),
    group = factor(rep(c("\u03b1", "\u03b1", "\u03b2", "\u03b2", "\u03b2"), 200L),
      levels = c(paste0("unused", seq_len(1500L)), "\u03b2", "\u03b1")))
  fn <- .prepare_cat_data
  env <- new.env(parent = environment(fn))
  env$ave <- function(...) stop("regrouped sparse categorical denominators")
  environment(fn) <- env
  result <- fn(d, "item", "group", "percent")
  expect_identical(result, .prepare_cat_data(d, "item", "group", "percent"))
  expect_identical(result$n, c(200L, 400L, 200L, 200L))
  expect_equal(result$value, c(100/3, 200/3, 50, 50))
  empty <- fn(d[0L, ], "item", "group", "percent")
  expect_equal(nrow(empty), 0L)
  expect_type(empty$value, "logical")
})

test_that("area value labels align at the numeric endpoints without distinct keys", {
  d <- data.frame(stat_var = factor(rep(c("I", "II"), 3L)),
    group_var = factor(rep(c("a", "b", "c"), each = 2L)), value = 1:6, label_text = as.character(1:6))
  p <- .plt_cat_area(d, c("red", "blue"))
  fn <- .add_cat_labels
  env <- new.env(parent = environment(fn))
  env$unique <- function(...) stop("collected distinct area label positions")
  environment(fn) <- env
  out <- fn(p, d, stat = "count", type = "area")
  expect_identical(tail(out$layers, 1L)[[1L]]$data$label_hjust, rep(c(0, .5, 1), each = 2L))
})

test_that("unsplit category panels keep their already prepared levels", {
  d <- data.frame(a = factor(c("one", "two", "one", "two"), levels = c("two", "unused", "one")),
    g = factor(c("left", "left", "right", "right")), split = c("x", "y", "x", "y"))
  fn <- .plt_cat_single
  env <- new.env(parent = environment(fn))
  env$droplevels <- function(...) stop("dropped categorical levels after preparing the single panel")
  environment(fn) <- env
  draw <- function() suppressMessages(plt_cat(d, "a", group.by = "g", stat = "count", label = FALSE))
  expected <- draw()
  local_mocked_bindings(.plt_cat_single = fn)
  expect_identical(draw()$data, expected$data)
  panels <- suppressMessages(plt_cat(d, "a", group.by = "g", split.by = "split", label = FALSE))
  expect_s3_class(panels, "patchwork")
})

test_that("background band checks avoid converting each factor observation to text", {
  d <- data.frame(grp = factor(rep(letters[1:3], each = 5L)),
    bg = ordered(rep(c("n", "m", "n"), each = 5L), levels = c("m", "n", "unused")))
  fn <- .build_bg_layer
  environment(fn) <- list2env(list(as.character = function(x, ...) {
    if (identical(x, d[["bg"]])) stop("decoded all categorical background observations")
    base::as.character(x, ...)
  }), parent = environment(fn))
  for (continuous in c(TRUE, FALSE)) {
    actual <- fn(d, "grp", "bg", .2, axis_levels = c("c", "b", "a"), continuous = continuous)
    expected <- .build_bg_layer(d, "grp", "bg", .2, axis_levels = c("c", "b", "a"), continuous = continuous)
    expect_identical(actual[["data"]], expected[["data"]])
  }
  d[["bg"]][1L] <- NA
  expect_warning(actual <- fn(d, "grp", "bg", .2), "Background disabled")
  expect_null(actual)
})

test_that("one-way categorical summaries drop unused counts before making a frame", {
  d <- data.frame(cat = factor(c("c", "a", "a", NA, "d"), levels = letters[1:5]))
  fn <- .prepare_cat_data
  environment(fn) <- list2env(list(data.frame = function(stat_var, n, ...) {
    if (any(n == 0L)) stop("built categorical rows for unused counts")
    base::data.frame(stat_var = stat_var, n = n, ...)
  }), parent = environment(fn))
  for (stat in c("count", "percent")) {
    expect_identical(fn(d, "cat", NULL, stat), .prepare_cat_data(d, "cat", NULL, stat))
    expect_identical(fn(d[0L, , drop = FALSE], "cat", NULL, stat), .prepare_cat_data(d[0L, , drop = FALSE], "cat", NULL, stat))
  }
})

test_that("dense categorical axes compact unused levels by code", {
  x <- ordered(rep(c("b", NA, "d", "b"), 20L), levels = letters[1:5])
  names(x) <- paste0("r", seq_along(x))
  fn <- .cat_axis_factor
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (length(x) > 20L) stop("matched each dense categorical axis observation")
    base::match(x, table, ...)
  }), parent = environment(fn))
  expect_identical(fn(x), droplevels(x))
  expect_identical(fn(x[1:3]), droplevels(x[1:3]))
})

test_that("complete chord tables preserve their matrix axis names directly", {
  skip_if_not_installed("circlize")
  d <- data.frame(a = factor(c("a", "b", "a")), b = factor(c("c", "c", "d")))
  fn <- .plt_cat_chord
  environment(fn) <- list2env(list("colnames<-" = function(x, value) {
    if (identical(colnames(x), value)) stop("reassigned complete chord matrix column names")
    base::"colnames<-"(x, value)
  }), parent = environment(fn))
  seen <- NULL
  local_mocked_bindings(chordDiagram = function(x, ...) { seen <<- x }, .package = "circlize")
  grDevices::pdf(NULL)
  withr::defer(grDevices::dev.off())
  fn(d, names(d), c(a = "red", b = "blue", c = "green", d = "grey"))
  expect_identical(rownames(seen), c("a", "b"))
  expect_identical(colnames(seen), c("c", "d"))
  expect_equal(unname(seen), matrix(c(1L, 1L, 1L, 0L), 2L))
})

test_that("unique sparse category pairs retain their codes without recounting", {
  d <- data.frame(s = factor(c("c", "a", "c", "b"), levels = c("b", "a", "c", "unused")),
                  g = factor(c("B", "A", "A", "B"), levels = c("A", "B", "unused")))
  fn <- .prepare_cat_data
  environment(fn) <- list2env(list(tabulate = function(bin, nbins, ...) {
    if (length(bin) == 4L && identical(attr(bin, "n"), 4L)) stop("recounted unique sparse category keys")
    base::tabulate(bin, nbins, ...)
  }), parent = environment(fn))
  for (stat in c("count", "percent")) {
    expect_identical(fn(d, "s", "g", stat), .prepare_cat_data(d, "s", "g", stat))
    repeated <- rbind(d, d[1L, ])
    expect_identical(fn(repeated, "s", "g", stat), .prepare_cat_data(repeated, "s", "g", stat))
  }
})

test_that("stacked integer rose labels pool counts without formula aggregation", {
  skip_if_not_installed("geomtextpath")
  d <- data.frame(stat_var = factor(rep(c("one", "two"), 3L)),
                  group_var = ordered(rep(c("Zulu", "Alpha", "Beta"), each = 2L)),
                  value = c(1L, 4L, 3L, 9L, 2L, 8L))
  colours <- c("red", "blue")
  expected <- .plt_cat_rose(d, colours)$layers[[2L]]$data
  local_mocked_bindings(aggregate = function(...) stop("aggregated integer stacked rose radii"),
                        .package = "stats")
  expect_identical(.plt_cat_rose(d, colours)$layers[[2L]]$data, expected)
})

test_that("complete categorical axes retain ordinary factor storage", {
  x <- setNames(ordered(rep(c("b", "a", "c"), 12L)), seq_len(36L))
  check_copy <- TRUE
  f <- .cat_axis_factor
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (check_copy && identical(substitute(x), quote(labels)) && identical(i, seq_along(x)))
      stop("rebuilt the level vector of a complete categorical axis")
    base::"["(x, i, ...)
  }), parent = environment(f))
  expect_identical(f(x), .cat_axis_factor(x))
  expect_identical(f(x[as.character(x) != "a"]), .cat_axis_factor(x[as.character(x) != "a"]))
  check_copy <- FALSE
  attr(x, "label") <- "stage"
  expect_identical(f(x), .cat_axis_factor(x))
})

test_that("single category per subgroup skips sparse denominator construction", {
  d <- data.frame(x = factor(rep(c("a", "b", "c"), c(20, 8, 15))),
    g = factor(rep(c("first", "second", "last"), c(20, 8, 15)),
      levels = c("first", "unused", "second", "last")))
  fn <- .prepare_cat_data
  environment(fn) <- list2env(list(rowsum = function(...) stop("summed singleton categorical groups")),
    parent = environment(fn))
  out <- fn(d, "x", "g", "percent")
  expect_identical(out, .prepare_cat_data(d, "x", "g", "percent"))
  expect_identical(out$value, rep(100, 3L))
})

test_that("dense categorical percentages sum contiguous support columns", {
  d <- data.frame(x = factor(c("a", "a", "c", "b", NA), levels = c("a", "b", "c", "d")),
    g = factor(c("b", "b", "b", "a", "a"), levels = c("b", "a", "unused")))
  fn <- .prepare_cat_data
  environment(fn) <- list2env(list(ave = function(...) stop("split dense categorical counts for totals")),
    parent = environment(fn))
  expected <- .prepare_cat_data(d, "x", "g", "percent", keep_empty = TRUE)
  expect_identical(fn(d, "x", "g", "percent", keep_empty = TRUE), expected)
  expect_identical(expected$value[9:12], rep(0, 4L))
})

test_that("sorted sparse categorical cells retain their counted order", {
  d <- data.frame(x = factor(c("a", "a", "b", "c", "d")), g = factor(c(1L, 1L, 1L, 2L, 2L)))
  fn <- .prepare_cat_data
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (!missing(i) && identical(substitute(i), quote(order_at)) && !is.unsorted(i))
      stop("reindexed already ordered categorical cells")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(fn))
  for (rows in list(seq_len(5L), rev(seq_len(5L)))) {
    ref <- d[rows, , drop = FALSE]
    expect_identical(fn(ref, "x", "g", "count"), .prepare_cat_data(ref, "x", "g", "count"))
  }
})

test_that("sparse categorical masks inspect only incomplete code columns", {
  d <- data.frame(x = factor(c("A", NA, "B", "A", NA)),
    g = factor(c("a", "a", "b", "b", "c")))
  fn <- .prepare_cat_data
  environment(fn) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(group_code)) && !anyNA(x))
      stop("scanned complete categorical codes for missing entries")
    base::is.na(x)
  }), parent = environment(fn))
  expect_identical(fn(d, "x", "g", "count"), .prepare_cat_data(d, "x", "g", "count"))
  d$g[1L] <- NA
  expect_identical(fn(d, "x", "g", "percent"), .prepare_cat_data(d, "x", "g", "percent"))
})

test_that("sparse categorical set membership retains nonmissing level codes", {
  x <- factor(c("l5", "l8", "l5", "l1"), levels = paste0("l", 1:200))
  fn <- .cat_set_members
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(observed)) && is.logical(i) && all(i))
      stop("filtered a complete sparse set level dictionary")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(fn))
  expect_identical(fn(x, c("l8", "l1")), c(FALSE, TRUE, FALSE, TRUE))
  expect_identical(fn(x[c(1:4, NA_integer_)], "l5"), c(TRUE, FALSE, TRUE, FALSE, FALSE))
})

test_that("sparse categorical pairs use exact single row grid keys", {
  d <- data.frame(a = factor(c("v100", "v2", "v2", NA, "v100", "v100"),
                           levels = paste0("v", seq_len(100L))),
                  b = factor(c("u4", "u2", "u2", "u2", "u3", NA),
                           levels = paste0("u", seq_len(90L))))
  expected <- .prepare_cat_data(d, "a", "b", "count", FALSE, FALSE)
  original <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x) {
    if (is.data.frame(x) && identical(names(x), c("stat_code", "group_code")))
      stop("hashed two columns for a sparse category grid")
    original(x)
  }, .package = "vctrs")
  got <- .prepare_cat_data(d, "a", "b", "count", FALSE, FALSE)
  expect_identical(got, expected)
  expect_identical(got$n, c(2L, 1L, 1L))
  expect_identical(rownames(got), c("102", "300", "400"))
})

test_that("singleton categorical group labels use one percentage formatting call", {
  k <- 24L
  d <- data.frame(category = factor(rep("A", k)), group = factor(seq_len(k)))
  fn <- .prepare_cat_data
  environment(fn) <- list2env(list(sprintf = function(fmt, ...) {
    if (identical(fmt, "%.1f%%") && length(list(...)[[1L]]) == k)
      stop("formatted every singleton categorical percentage")
    base::sprintf(fmt, ...)
  }), parent = environment(fn))
  actual <- fn(d, "category", "group", "percent", FALSE, FALSE)
  expect_identical(actual$value, rep.int(100, k))
  expect_identical(actual$label_text, rep.int(sprintf("%.1f%%", 100), k))
  expect_identical(actual, .prepare_cat_data(d, "category", "group", "percent", FALSE, FALSE))
})

test_that("background axes reuse an already aligned factor dictionary", {
  d <- data.frame(g = factor(rep(c("a", "b"), each = 6L)), bg = rep(c("left", "right"), each = 6L))
  fn <- .build_bg_layer
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(levels(groups))) && identical(x, table))
      stop("rematched an already aligned background group dictionary")
    base::match(x, table, ...)
  }), parent = environment(fn))
  run <- function(f, levels) f(d, "g", "bg", .2, axis_levels = levels)$data
  expect_identical(run(fn, c("a", "b")), run(.build_bg_layer, c("a", "b")))
  expect_identical(run(fn, c("b", "a")), run(.build_bg_layer, c("b", "a")))
})

test_that("complete axis factor labels skip gathering their dictionary", {
  x <- ordered(c(a = "B", b = "A", c = "B"), levels = c("B", "A"))
  attr(x, "label") <- "axis notes"
  fn <- .cat_axis_factor
  environment(fn) <- list2env(list(`[` = function(x, i, ...) {
    if (identical(substitute(x), quote(labels)) && length(i) == length(x))
      stop("gathered every category while removing extra axis factor metadata")
    base::`[`(x, i, ...)
  }), parent = environment(fn))
  expect_identical(fn(x), .cat_axis_factor(x))
  expect_identical(fn(x[1L]), .cat_axis_factor(x[1L]))
  expect_null(attr(fn(x), "label"))
})

test_that("sparse categorical cells stay integer in bounded grids", {
  d <- data.frame(item = factor(c(1L, 1L, 100L, 100L), levels = seq_len(100L)),
                  group = factor(c(5L, 5L, 1L, 8L), levels = seq_len(100L)))
  id <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x) {
    expect_type(x, "integer")
    id(x)
  }, .package = "vctrs")
  a <- .prepare_cat_data(d, "item", "group", "count")
  expect_identical(rownames(a), c("100", "401", "800"))
  expect_identical(a$n, c(1L, 2L, 1L))
})

test_that("one observed categorical group uses a shared count sum", {
  d <- data.frame(a = factor(c("x", "y", "x", "z")),
    b = factor(rep("one", 4L), levels = c("unused", "one")))
  f <- .prepare_cat_data
  environment(f) <- list2env(list(rowsum = function(...) stop("looked up a single categorical total")),
                             parent = environment(f))
  counts <- f(d, "a", "b", "percent")
  expect_equal(counts$value, c(50, 25, 25))
  expect_identical(counts$label_text, c("50.0%", "25.0%", "25.0%"))
})

test_that("complete dense categorical totals skip zero denominator flags", {
  d <- data.frame(a = factor(rep(c("A", "B"), each = 4L)),
                  b = factor(rep(c("a", "b"), 4L)))
  f <- .prepare_cat_data
  environment(f) <- list2env(list(ifelse = function(test, yes, no) {
    if (identical(substitute(test), quote(total > 0)) && all(test))
      stop("masked complete dense categorical denominators")
    base::ifelse(test, yes, no)
  }), parent = environment(f))
  expect_identical(f(d, "a", "b", "percent", keep_empty = TRUE)$value, rep(50, 4L))
  d$b <- factor(d$b, levels = c("a", "b", "empty"))
  expect_identical(f(d, "a", "b", "percent", keep_empty = TRUE)$value, c(rep(50, 4L), 0, 0))
})

test_that("complete background groups reuse consistency comparisons", {
  d <- data.frame(g = factor(rep(c("a", "b"), each = 3L)), bg = rep(c("left", "right"), each = 3L))
  f <- .build_bg_layer
  environment(f) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(group_codes)) && !anyNA(x))
      stop("flagged missing groups on a complete axis")
    base::is.na(x)
  }), parent = environment(f))
  expect_identical(f(d, "g", "bg", .35)$data, .build_bg_layer(d, "g", "bg", .35)$data)
  expect_identical(f(d, "g", "bg", .35, axis_levels = "a")$data,
                   .build_bg_layer(d, "g", "bg", .35, axis_levels = "a")$data)
})

test_that("a single complete sparse factor level uses a constant membership result", {
  fn <- .cat_set_members
  environment(fn) <- list2env(list("match" = function(x, table, ...) {
    if (identical(substitute(x), quote(codes)) && !anyNA(x) && length(table) == 1L) stop("unnecessary match in .cat_set_members")
    base::match(x, table, ...)
  }), parent = environment(fn))
  vals <- stats::setNames(factor(rep("keep", 4L), c("keep", paste0("u", 1:100))), letters[1:4])
  expect_identical(fn(vals, "keep"), setNames(rep(TRUE, 4L), letters[1:4]))
  expect_identical(fn(vals, "drop"), setNames(rep(FALSE, 4L), letters[1:4]))
  vals[2L] <- NA
  expect_identical(fn(vals, "keep"), setNames(c(TRUE, FALSE, TRUE, TRUE), letters[1:4]))
})

test_that("a single populated category pair uses one representative row", {
  fn <- .prepare_cat_data
  environment(fn) <- list2env(list("duplicated" = function(x, ...) {
    if (identical(substitute(x), quote(ids)) && attr(x, "n") == 1L) stop("unnecessary duplicated in .prepare_cat_data")
    base::duplicated(x, ...)
  }), parent = environment(fn))
  d <- data.frame(a = factor(rep("yes", 1500L), c("no", "yes")),
    b = factor(rep("left", 1500L), c("left", "right")))
  out <- fn(d, "a", "b", "count")
  expect_equal(out$n, 1500)
  expect_identical(as.character(out$stat_var), "yes")
  expect_identical(fn(d, "a", "b", "percent")$value, 100)
})

test_that("already sorted count groups identify single cells without hashing", {
  fn <- .prepare_cat_data
  environment(fn) <- list2env(list("anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(j))) stop("unnecessary anyDuplicated in .prepare_cat_data")
    base::anyDuplicated(x, ...)
  }), parent = environment(fn))
  d <- data.frame(a = factor(c("A", "B", "C")), b = factor(c("left", "middle", "right")))
  expect_identical(fn(d, "a", "b", "percent")$value, rep(100, 3L))
  d$b <- factor(c("left", "left", "right"))
  expect_identical(fn(d, "a", "b", "percent")$value, c(50, 50, 100))
})

test_that("complete categorical palettes skip missing-colour lookups", {
  fn <- plt_cat
  environment(fn) <- list2env(list("%in%" = function(x, table) {
    if (identical(substitute(table), quote(missing_levels)) && !length(table)) stop("unnecessary %in% in plt_cat")
    base::"%in%"(x, table)
  }), parent = environment(fn))
  d <- data.frame(status = factor(c("A", "A", "B")))
  draw <- function(f, d) suppressMessages(f(d, "status", type = "bar"))
  expect_identical(draw(fn, d)$data, draw(plt_cat, d)$data)
  d$status[1L] <- NA
  expect_identical(draw(fn, d)$data, draw(plt_cat, d)$data)
})

test_that("complete background axes reuse their levels without a missing mask", {
  fn <- .build_bg_layer
  environment(fn) <- list2env(list("is.na" = function(x) {
    if (identical(substitute(x), quote(axis_levels)) && !anyNA(x)) stop("unnecessary is.na in .build_bg_layer")
    base::is.na(x)
  }), parent = environment(fn))
  d <- data.frame(g = c("a", "b", "b"), bg = c("shade", "clear", "clear"))
  layer <- fn(d, "g", "bg", .2)
  expect_identical(layer$data, .build_bg_layer(d, "g", "bg", .2)$data)
  expect_equal(nrow(layer$data), 2)
})

test_that("one fully observed sparse axis level fills its remapped code", {
  fn <- .cat_axis_factor
  environment(fn) <- list2env(list("match" = function(x, table, ...) {
    if (identical(substitute(x), quote(tally$row_codes)) && length(table) == 1L && !anyNA(x)) stop("unexpected match in .cat_axis_factor")
    base::match(x, table, ...)
  }), parent = environment(fn))
  x <- setNames(ordered(rep("b", 6L), levels = c(paste0("u", 1:100), "b")), letters[1:6])
  expect_identical(fn(x), setNames(ordered(rep("b", 6L)), names(x)))
  x[2L] <- NA
  expect_identical(fn(x), .cat_axis_factor(x))
})

test_that("single-sided chord tables count existing row codes", {
  fn <- .plt_cat_chord
  environment(fn) <- list2env(list("*" = function(e1, e2) {
    if (identical(substitute(e2), quote(n_from)) && e2 == 1L) stop("unexpected * in .plt_cat_chord")
    base::"*"(e1, e2)
  }), parent = environment(fn))
  withr::local_pdf(NULL)
  d <- data.frame(a = factor("one"), b = factor(c("right", "left", "right")))
  seen <- NULL
  local_mocked_bindings(chordDiagram = function(x, ...) seen <<- x, .package = "circlize")
  fn(d, names(d), c(one = "black", right = "red", left = "blue"))
  expect_identical(as.integer(seen), c(1L, 2L))
  expect_identical(rownames(seen), "one")
  expect_identical(colnames(seen), c("left", "right"))
})

test_that("compound time keys use bounded representative lookup", {
  fn <- .cat_time_key
  environment(fn) <- list2env(list("match" = function(x, table, ...) {
    if (identical(substitute(x), quote(seq_len(count))) && identical(substitute(table), quote(groups))) stop("unexpected match in .cat_time_key")
    base::match(x, table, ...)
  }), parent = environment(fn))
  skip_if_not_installed("lubridate")
  period <- lubridate::period(month = rep(c(1, 2, 3), 600L), day = rep(c(2, 1, 3), 600L))
  expect_identical(fn(period), .cat_time_key(period[1:3])[rep(1:3, 600L)])
  expect_identical(fn(rep(period[1L], 1200L)), rep(.cat_time_key(period[1L]), 1200L))
})

test_that("packed categorical UpSet keys reuse their observed group count", {
  fn <- .plt_cat_upset
  environment(fn) <- list2env(list("unique" = function(x, ...) {
    if (identical(substitute(x), quote(codes)) && length(x) > 100L) stop("unexpected unique in .plt_cat_upset")
    base::unique(x, ...)
  }), parent = environment(fn))
  skip_if_not_installed("ggupset")
  d <- data.frame(A = rep(c(TRUE, FALSE, TRUE, FALSE), 100L),
    B = rep(c(FALSE, TRUE, TRUE, FALSE), 100L))
  draw <- function(f, data) f(data, names(data), "red", stat_level = "TRUE")$data
  expect_identical(draw(fn, d), draw(.plt_cat_upset, d))
  d$A <- d$B <- TRUE
  expect_identical(draw(fn, d), draw(.plt_cat_upset, d))
})

test_that("wide categorical UpSet keys bound their representative search", {
  fn <- .plt_cat_upset
  environment(fn) <- list2env(list("duplicated" = function(x, ..., nmax = NA_integer_) {
    if (identical(substitute(x), quote(groups)) && length(x) > 100L && !identical(nmax, attr(x, "n"))) stop("unexpected duplicated in .plt_cat_upset")
    base::duplicated(x, ..., nmax = nmax)
  }), parent = environment(fn))
  skip_if_not_installed("ggupset")
  d <- data.frame(A = rep(c(TRUE, FALSE, TRUE, FALSE), 70L),
    B = rep(c(FALSE, TRUE, TRUE, FALSE), 70L))
  for (i in 3:33) d[[paste0("other", i)]] <- FALSE
  draw <- function(f, data) f(data, names(data), "red", stat_level = "TRUE")$data
  expect_identical(draw(fn, d), draw(.plt_cat_upset, d))
  d$A <- d$B <- TRUE
  expect_identical(draw(fn, d), draw(.plt_cat_upset, d))
})

test_that("constant factor backgrounds skip validating every outcome row", {
  fn <- .build_bg_layer
  environment(fn) <- list2env(list("match" = function(x, table, ...) {
    if (identical(substitute(table), quote(group_codes)) && isTRUE(getOption("utilsr.test.background_uniform"))) stop("unexpected match in .build_bg_layer")
    base::match(x, table, ...)
  }), parent = environment(fn))
  d <- data.frame(g = factor(rep(c("a", NA, "b"), 80L)), bg = factor(rep("cohort", 240L)))
  draw <- function(f) f(d, "g", "bg", .5, c(cohort = "red"), axis_levels = c("a", "b", NA))$data
  withr::local_options(utilsr.test.background_uniform = TRUE)
  expect_identical(draw(fn), draw(.build_bg_layer))
  withr::local_options(utilsr.test.background_uniform = FALSE)
  d$bg[1L] <- NA
  expect_warning(fn(d, "g", "bg", .5, c(cohort = "red"), axis_levels = c("a", "b", NA)), "Background disabled")
})

test_that("sparse category row IDs use a scalar integer range guard", {
  fn <- .prepare_cat_data
  environment(fn) <- list2env(list("<=" = function(e1, e2) {
    if (identical(substitute(e1), quote(row_id)) && length(e1) > 1L) stop("unexpected <= in .prepare_cat_data")
    base::"<="(e1, e2)
  }), parent = environment(fn))
  dictionary <- paste0("v", seq_len(50000L))
  d <- data.frame(a = structure(c(1L, 2L, 3L, 4L), levels = dictionary, class = "factor"),
    b = structure(c(2L, 50000L, 1L, 50000L), levels = dictionary, class = "factor"))
  expect_identical(fn(d, "a", "b", "count"), .prepare_cat_data(d, "a", "b", "count"))
  d$b <- d$a
  expect_identical(fn(d, "a", "b", "count"), .prepare_cat_data(d, "a", "b", "count"))
})

test_that("factor set membership with no matching level skips row mapping", {
  fn <- .cat_set_members
  environment(fn) <- list2env(list("match" = function(x, table, ...) {
    if (identical(substitute(x), quote(codes)) && identical(substitute(table), quote(observed)) && length(x) == 120L && isTRUE(getOption("utilsr.test.absent_set"))) stop("unexpected match in .cat_set_members")
    base::match(x, table, ...)
  }), parent = environment(fn))
  x <- factor(rep(c("red", NA, "blue"), 40L), levels = c("red", "blue", paste0("unused", 1:500)))
  names(x) <- paste0("g", seq_along(x))
  withr::local_options(utilsr.test.absent_set = TRUE)
  expect_identical(fn(x, "nonexistent"), stats::setNames(rep.int(FALSE, 120L), names(x)))
  withr::local_options(utilsr.test.absent_set = FALSE)
  expect_identical(fn(x, "red"), .cat_set_members(x, "red"))
  expect_identical(fn(droplevels(x), "nonexistent"), .cat_set_members(droplevels(x), "nonexistent"))
})

test_that("categorical pair grouping reuses row codes on singleton axes", {
  original <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x) {
    if (is.call(substitute(x)) && identical(substitute(x)[[1L]], quote(`+`)))
      stop("packed codes for a categorical table with one possible row or column")
    original(x)
  }, .package = "vctrs")
  d <- data.frame(a = factor(c("C", "A", "C", NA), levels = c("C", "B", "A")),
                  g = factor(rep("x", 4L)))
  out <- .prepare_cat_data(d, "a", "g", "percent")
  expect_identical(as.character(out$stat_var), c("C", "A"))
  expect_equal(out$value, c(2/3, 1/3) * 100)
  transposed <- .prepare_cat_data(d, "g", "a", "count")
  expect_identical(as.character(transposed$group_var), c("C", "A"))
  expect_identical(transposed$n, c(2L, 1L))
})

test_that("plain character category levels preserve encounter order without recoercion", {
  d <- data.frame(x = c("z", NA, "", "a", "a"), g = c("first", "first", "first", "last", "last"))
  fn <- plt_cat
  environment(fn) <- list2env(list(as.character = function(x, ...) {
    if (identical(substitute(x), quote(x)) && is.character(x) && length(x) == 5L)
      stop("reconverted a plain character group column")
    base::as.character(x, ...)
  }), parent = environment(fn))
  out <- suppressMessages(fn(d, "x", "g", NA_stat = TRUE, force = TRUE))
  expected <- suppressMessages(plt_cat(d, "x", "g", NA_stat = TRUE, force = TRUE))
  expect_identical(out$data, expected$data)
  expect_identical(levels(out$data$stat_var)[1:3], c("z", "", "a"))
})

test_that("Compare native sparse factor codes for singleton set selections", {
  x <- factor(rep(c("red", NA, "blue", "yellow"), 80L),
              levels = c("red", "blue", "yellow", paste0("k", 1:1000)))
  names(x) <- paste0("row", seq_along(x))
  fn <- .cat_set_members
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(table), quote(observed)))
      stop("mapped every sparse factor code through its dictionary")
    base::match(x, table, ...)
  }), parent = environment(fn))
  expect_identical(fn(x, "blue"), setNames(as.character(x) %in% "blue", names(x)))
  expect_identical(fn(x, c("blue", "yellow")), .cat_set_members(x, c("blue", "yellow")))
})

test_that("Tabulate complete singleton categorical axes with native codes", {
  f <- .prepare_cat_data
  environment(f) <- list2env(list("+" = function(e1, e2) {
    if (identical(substitute(e1), quote(as.integer(a)))) stop("packed a complete singleton table axis")
    base::`+`(e1, e2)
  }), parent = environment(f))
  d <- data.frame(a = factor(rep("only", 6L)), b = factor(rep(c("a", "b"), 3L)))
  args <- list(data = d, stat.by = "a", group.by = "b", stat = "count", keep_empty = TRUE)
  expect_identical(do.call(f, args), do.call(.prepare_cat_data, args))
  expect_identical(do.call(f, args)$n, c(3L, 3L))
  d$a[1L] <- NA
  expect_identical(.prepare_cat_data(d, "a", "b", "count", keep_empty = TRUE)$n, c(2L, 3L))
})

test_that("Sum stacked rose shares directly in their factor groups", {
  skip_if_not_installed("geomtextpath")
  data <- data.frame(stat_var = factor(rep(c("x", "y"), 2L)),
    group_var = factor(rep(c("A", "B"), each = 2L)), value = c(12.5, 87.5, 25, 75))
  f <- .plt_cat_rose
  local_mocked_bindings(aggregate = function(...) stop("aggregated ordinary percentage rose radii"),
    .package = "stats")
  plot <- f(data, c(x = "red", y = "blue"))
  expect_equal(unique(plot$layers[[2L]]$data$y), 115)
})

test_that("Reuse the only background colour across all observed categories", {
  d <- data.frame(g = factor(letters[1:7]), bg = factor("one"))
  f <- .build_bg_layer
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(bg_data[["bg"]])))
      stop("looked up a single background colour for every group")
    base::match(x, table, ...)
  }), parent = environment(f))
  reference <- .build_bg_layer(d, "g", "bg", 0.3, bg_palette = c(one = "blanchedalmond"))
  observed <- f(d, "g", "bg", 0.3, bg_palette = c(one = "blanchedalmond"))
  expect_identical(observed$data, reference$data)
})

test_that("Reuse a fixed group code for large single-strip backgrounds", {
  d <- data.frame(g = factor(rep("shown", 1600L), levels = c("unused", "shown")),
                  bg = factor("background"))
  fn <- .build_bg_layer
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(group_codes))) stop("deduplicated the only observed background group")
    base::unique(x, ...)
  }), parent = environment(fn))
  run <- function(f) f(d, "g", "bg", .25, axis_levels = levels(d$g))$data
  expect_identical(run(fn), run(.build_bg_layer))
})

test_that("Compare one character set selection without dictionary matching", {
  x <- setNames(rep(c("red", "b\u00e9", NA_character_, ""), 400L), paste0("row", seq_len(1600L)))
  f <- .cat_set_members
  environment(f) <- list2env(list("%in%" = function(x, table) {
    if (identical(substitute(x), quote(members))) stop("hashed a singleton text selection")
    base::`%in%`(x, table)
  }), parent = environment(f))
  expect_identical(f(x, "b\u00e9"), .cat_set_members(x, "b\u00e9"))
  expect_identical(f(x, ""), .cat_set_members(x, ""))
})

test_that("Keep already ordered sparse singleton-axis categorical counts", {
  d <- data.frame(stat = factor(rep("one", 30L)),
    g = factor(rep(letters[1:3], each = 10L), levels = letters))
  f <- .prepare_cat_data
  environment(f) <- list2env(list(order = function(...) {
    if (identical(substitute(list(...)), quote(list(group_code)))) stop("ordered sorted sparse frequency codes")
    base::order(...)
  }), parent = environment(f))
  draw <- function(fn, data) fn(data, "stat", "g", "count", keep_empty = FALSE)
  expect_identical(draw(f, d), draw(.prepare_cat_data, d))
  expect_identical(draw(.prepare_cat_data, d[30:1, ])$n, rep.int(10L, 3L))
})

test_that("Ungrouped categorical counts reuse observed factor tallies", {
  f <- .prepare_cat_data
  environment(f) <- list2env(list(tabulate = function(...) stop("retabulated a complete constant category")),
    parent = environment(f))
  data <- data.frame(g = ordered(rep.int("seen", 4096L), levels = c("empty", "seen", "other")))
  a <- f(data, "g", NULL, stat = "count", keep_empty = FALSE)
  expect_identical(a$n, 4096L)
  expect_identical(as.character(a$stat_var), "seen")
  expect_identical(row.names(a), "2")
  expect_identical(.prepare_cat_data(data, "g", NULL, "count", keep_empty = TRUE)$n,
                   c(0L, 4096L, 0L))
})

test_that("Complete one-cell categorical grids need no bins", {
  f <- .prepare_cat_data
  environment(f) <- list2env(list(tabulate = function(...) stop("tabulated a known one-cell grid")),
    parent = environment(f))
  d <- data.frame(g = factor(rep.int("A", 2048L)), h = ordered(rep.int("B", 2048L)))
  count <- f(d, "g", "h", "count", keep_empty = TRUE)
  proportion <- f(d, "g", "h", "percent", keep_empty = TRUE)
  expect_identical(count$n, 2048L)
  expect_identical(proportion$value, 100)
  d$h[1L] <- NA
  expect_identical(.prepare_cat_data(d, "g", "h", "count", keep_empty = TRUE)$n, 2047L)
})

test_that("Full factor selections distinguish coded and absent missing values", {
  v <- ordered(rep(c("first", "other", NA), 800L),
               levels = c("first", "other", NA), exclude = NULL)
  is.na(v)[[3L]] <- TRUE
  names(v) <- paste0("row", seq_along(v))
  f <- .cat_set_members
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(member))) stop("indexed an entirely selected factor dictionary")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  expect_identical(f(v, levels(v)), .cat_set_members(v, levels(v)))
  expect_identical(unname(f(v, levels(v))), !is.na(as.integer(v)))
})

test_that("One chord link uses the known row count", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  d <- data.frame(left = factor(rep.int("A", 2048L)), right = factor("B"))
  f <- .plt_cat_chord
  environment(f) <- list2env(list(tabulate = function(bin, nbins, ...) {
    if (identical(substitute(bin), quote(cells))) stop("tabulated a single chord cell")
    base::tabulate(bin, nbins, ...)
  }), parent = environment(f))
  seen <- NULL
  local_mocked_bindings(chordDiagram = function(x, ...) seen <<- x, .package = "circlize")
  f(d, names(d), c(A = "black", B = "green"))
  expect_identical(seen, matrix(2048L, 1L, 1L, dimnames = list(from = "A", to = "B")))
})

test_that("Bounded large categorical grids preserve counts and factor ordering", {
  d <- data.frame(a = ordered(rep(c("c", "a", "b", "a"), 1500L), levels = c("a", "b", "unused", "c")),
                  b = factor(rep(c("right", "left"), 3000L), levels = c("left", "right", "empty")))
  ref <- .prepare_cat_data
  run <- function(f, stat) f(d, "a", "b", stat = stat)
  expected <- lapply(c("count", "percent"), function(stat) run(ref, stat))
  old <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.integer(x) && length(x) >= 4096L) stop("hashed all rows of a bounded categorical grid")
    old(x, ...)
  }, .package = "vctrs")
  expect_identical(lapply(c("count", "percent"), function(stat) run(ref, stat)), expected)
})

test_that("Packed distinct categorical cells retain the original counts without hashing", {
  d <- data.frame(a = factor(rep(seq_len(152L), 2L), levels = seq_len(500L)),
                  b = factor(rep(c("A", "B"), each = 152L), levels = c("A", "unused", "B")))
  fn <- .prepare_cat_data
  expected <- fn(d, "a", "b", stat = "count")
  group <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (length(x) == nrow(d) && is.integer(x) && !is.unsorted(x, strictly = TRUE))
      stop("hashed ordered categorical cells")
    group(x, ...)
  }, .package = "vctrs")
  expect_identical(fn(d, "a", "b", stat = "count"), expected)
  expect_identical(expected$n, rep.int(1L, nrow(d)))
})

test_that("Packed distinct categorical cells already determine grouped order", {
  n <- 192L
  x <- factor(seq_len(96L), levels = 1:110)
  d <- data.frame(x = rep(x, 2L), g = factor(rep(c("A", "B"), each = length(x))))
  f <- .prepare_cat_data
  environment(f) <- list2env(list(order = function(...) {
    args <- as.list(substitute(list(...)))[-1L]
    if (identical(args[[1L]], quote(group_code))) stop("sorted already ordered packed category cells")
    base::order(...)
  }), parent = environment(f))
  expect_identical(f(d, "x", "g", "count"), .prepare_cat_data(d, "x", "g", "count"))
  expect_identical(f(d, "x", "g", "percent"), .prepare_cat_data(d, "x", "g", "percent"))
})

test_that("A single observed categorical axis level preserves missing names and class", {
  lvls <- paste0("level", seq_len(2600L))
  x <- ordered(rep(c("level1200", NA_character_), 600L), levels = lvls)
  names(x) <- paste0("row", seq_along(x))
  f <- .cat_axis_factor
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(table), quote(observed))) stop("matched all categorical axis codes to one level")
    base::match(x, table, ...)
  }), parent = environment(f))
  expect_identical(f(x), .cat_axis_factor(x))
  expect_identical(levels(f(x)), "level1200")
  expect_identical(names(f(x)), names(x))
})

test_that("One-axis dense categorical counts use the varying factor codes", {
  n <- 5000L
  full <- factor(rep(letters[1:8], length.out = n))
  fixed <- factor(rep.int("single", n))
  f <- .prepare_cat_data
  environment(f) <- list2env(list("+" = function(e1, e2) {
    if (identical(substitute(e1), quote(stat_code)) && length(e1) == n)
      stop("packed a dense categorical grid with one varying axis")
    base::"+"(e1, e2)
  }), parent = environment(f))
  inputs <- list(data.frame(x = full, g = fixed), data.frame(x = fixed, g = full))
  for (d in inputs) {
    expect_identical(f(d, "x", "g", "count"), .prepare_cat_data(d, "x", "g", "count"))
    expect_identical(f(d, "x", "g", "percent"), .prepare_cat_data(d, "x", "g", "percent"))
  }
})

test_that("Uniform native time values retain exact keys without a dictionary", {
  fn <- .cat_time_key
  environment(fn) <- list2env(list(.pal_use_unique = function(x, ...) {
    if (isTRUE(min(x) == max(x))) stop("sampled identical native time keys")
    .pal_use_unique(x, ...)
  }), parent = environment(fn))
  zero <- structure(rep(c(-0, 0), 601L), class = "Date")
  epoch <- structure(rep(1722222222.125, 1202L), class = c("POSIXct", "POSIXt"), tzone = "UTC")
  elapsed <- as.difftime(rep(1.25, 1202L), units = "mins")
  expect_identical(fn(zero), rep.int("0", length(zero)))
  expect_identical(fn(epoch), .cat_time_key(epoch))
  expect_identical(fn(elapsed, "secs"), rep.int("75", length(elapsed)))
  epoch[100L] <- NA
  expect_identical(fn(epoch), .cat_time_key(epoch))
})

test_that("Identical categorical UpSet membership bits require no row dictionary", {
  skip_if_not_installed("ggupset")
  d <- data.frame(a = rep.int(TRUE, 1240L), b = rep.int(FALSE, 1240L))
  draw <- function() .plt_cat_upset(d, names(d), c("steelblue", "navy"), "TRUE")$data
  want <- draw()
  orig <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(codes)) && length(x) == nrow(d))
      stop("hashed an identical UpSet intersection")
    orig(x, ...)
  }, .package = "vctrs")
  expect_identical(draw(), want)
  expect_identical(draw()$intersection[[1L]], "a")
})

test_that("Percentages reuse contiguous grouped count totals across unobserved levels", {
  d <- expand.grid(stat = factor(seq_len(140L)),
                   grp = factor(seq.int(2L, 24L, by = 2L), levels = 1:25))
  d <- d[rep(seq_len(nrow(d)), 1L + seq_len(nrow(d)) %% 3L), , drop = FALSE]
  f <- .prepare_cat_data
  environment(f) <- list2env(list(rowsum = function(...) stop("hashed grouped categorical totals")),
                             parent = environment(f))
  run <- function(fn) fn(d, "stat", "grp", stat = "percent", keep_empty = FALSE)
  expect_identical(run(f), run(.prepare_cat_data))
})

test_that("Known small factor dictionaries need no high-cardinality row scan", {
  d <- data.frame(x = factor(rep(c("A", "B", NA), 400L), levels = c("B", "unused", "A")))
  f <- plt_cat
  environment(f) <- list2env(list(.factor_tally = function(x) {
    if (identical(substitute(x), quote(x))) stop("tallied a factor with a known small level bound")
    UtilsR:::.factor_tally(x)
  }), parent = environment(f))
  run <- function(fn) fn(d, stat.by = "x", type = "bar", NA_stat = TRUE)$data
  expect_identical(run(f), run(plt_cat))
  wide <- data.frame(x = factor(seq_len(101L)))
  expect_error(plt_cat(wide, stat.by = "x", type = "bar", keep_empty = FALSE), "> 100")
})

test_that("Uniform compound times can be formatted without sampling tuple groups", {
  skip_if_not_installed("lubridate")
  p <- lubridate::period(month = rep.int(2L, 1400L), day = 3L)
  start <- lubridate::ymd("2020-02-03", quiet = TRUE)
  i <- lubridate::interval(rep.int(start, 1400L), rep.int(start + 3, 1400L))
  expected <- list(.cat_time_key(p), .cat_time_key(i))
  original <- vctrs::vec_unique_count
  local_mocked_bindings(vec_unique_count = function(x, ...) {
    if (is.data.frame(x) && nrow(x) == 128L && ncol(x) >= 2L)
      stop("sampled a uniform compound time tuple")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(list(.cat_time_key(p), .cat_time_key(i)), expected)
})

test_that("Empty categorical membership avoids allocating a list for every row", {
  skip_if_not_installed("ggupset")
  d <- data.frame(a = rep.int(FALSE, 1200L), b = rep.int(FALSE, 1200L), intersection = 1:1200)
  f <- .plt_cat_upset
  environment(f) <- list2env(stats::setNames(list(function(x, ...) {
    index <- as.list(substitute(list(...)))[-1L]
    if (identical(substitute(x), quote(combinations)) && identical(index, list(quote(groups))))
      stop("allocated row-level lists for an empty UpSet")
    base::`[`(x, ...)
  }), "["), parent = environment(f))
  run <- function(fn) fn(d, c("a", "b"), c("red", "blue"), "TRUE", allow_empty = TRUE)$data
  expect_identical(run(f), run(.plt_cat_upset))
  expect_equal(nrow(run(f)), 0L)
})

test_that("Ordered sparse categorical axes reuse ascending row positions", {
  dictionary <- paste0("item", 1:3600)
  x <- ordered(dictionary[seq.int(2L, 2700L, by = 2L)], levels = dictionary)
  names(x) <- paste0("p", seq_along(x))
  observed <- .cat_axis_factor(x)
  encode <- .cat_axis_factor
  environment(encode) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(table), quote(observed))) stop("rematched ordered categorical axis levels")
    base::match(x, table, ...)
  }), parent = environment(encode))
  expect_identical(encode(x), observed)
  expect_identical(as.integer(observed), seq_along(x))
})

test_that("Exact ascending times need no repeated-key probe", {
  days <- as.Date("2025-01-01") + seq_len(1500L)
  elapsed <- as.difftime(seq(1, 10, length.out = 1500L), units = "mins")
  f <- .cat_time_key
  environment(f) <- list2env(list(.pal_use_unique = function(x) {
    stop("sampled unique ordered time values")
  }), parent = environment(f))
  expect_identical(f(days), sprintf("%.17g", as.numeric(days)))
  expect_identical(f(elapsed, "secs"), sprintf("%.17g", as.numeric(elapsed, units = "secs")))
})

test_that("Ascending sparse set rows preserve named membership and explicit NA levels", {
  levels <- sprintf("v%05d", seq_len(4200L))
  levels[200L] <- NA_character_
  codes <- seq.int(2L, 2800L, by = 2L)
  x <- structure(codes, levels = levels, class = "factor", names = paste0("id", seq_along(codes)))
  selected <- levels[c(2L, 200L, 804L)]
  f <- .cat_set_members
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(codes)) && length(x) >= 1024L) stop("hashed sorted categorical memberships")
    base::unique(x, ...)
  }), parent = environment(f))
  expect_identical(f(x, selected), .cat_set_members(x, selected))
  expect_identical(which(unname(f(x, selected))), c(1L, 100L, 402L))
})

test_that("Identical categorical shares keep their text without row formatting", {
  d <- expand.grid(x = factor(c("positive", "negative")),
                   g = factor(sprintf("g%04d", 1:185L)))
  f <- .prepare_cat_data
  environment(f) <- list2env(list(sprintf = function(fmt, ...) {
    if (identical(fmt, "%.1f%%") && length(list(...)[[1L]]) == nrow(d))
      stop("formatted every identical categorical share")
    base::sprintf(fmt, ...)
  }), parent = environment(f))
  expected <- .prepare_cat_data(d, "x", "g", "percent")
  expect_identical(f(d, "x", "g", "percent"), expected)
  expect_true(all(expected$label_text == "50.0%"))
})

test_that("Ordered interval starts determine exact compound time keys without sampling", {
  skip_if_not_installed("lubridate")
  start <- as.POSIXct("2024-01-01", tz = "UTC") + seq_len(1550L) * 10
  x <- lubridate::interval(start, start + 2)
  f <- .cat_time_key
  environment(f) <- list2env(list(lapply = function(X, FUN, ...) {
    if (identical(substitute(X), quote(parts)) && identical(substitute(list(...)), quote(list(sample))))
      stop("sampled compound keys with unique starts")
    base::lapply(X, FUN, ...)
  }), parent = environment(f))
  expected <- paste(sprintf("%.17g", as.numeric(start)), "2", sep = "/")
  expect_identical(f(x), expected)
  expect_identical(anyDuplicated(expected), 0L)
})

test_that("Decreasing continuous plot samples preserve type-seven quantiles", {
  limits <- c("q0", "q13", "q37", "q50", "q80", "q100")
  p <- c(0, .13, .37, .5, .8, 1)
  x <- rep(seq(16, -43, length.out = 600L), each = 3L)
  z <- c(rep(2, 400L), rep(c(0, -0), 700L), rep(-2, 400L))
  quantile <- stats::quantile
  expected <- quantile(x, p)
  expected_zero <- quantile(z, p)
  testthat::local_mocked_bindings(quantile = function(x, ...) {
    if (length(x) == 1800L) stop("partially sorted decreasing plot quantiles")
    quantile(x, ...)
  }, .package = "stats")
  expect_true(identical(.con_quantile_limits(x, limits), expected, num.eq = FALSE))
  expect_true(identical(.con_quantile_limits(z, limits), expected_zero, num.eq = FALSE))
})

test_that("Sparse decreasing categorical axes retain their ordered factor positions", {
  n <- 1160L
  rows <- seq.int(2L * n, 2L, by = -2L)
  labels <- paste0("level", seq_len(3L * n))
  x <- structure(rows, levels = labels, class = c("ordered", "factor"))
  names(x) <- paste0("r", seq_len(n))
  f <- .cat_axis_factor
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(tally$row_codes)))
      stop("remapped a decreasing distinct category axis")
    base::match(x, table, ...)
  }), parent = environment(f))
  expect_identical(f(x), droplevels(x))
})

test_that("Compact unsorted integer plot limits keep base quantile results", {
  x <- rep(c(-2147483647L, -2147483640L, -2147483643L), c(1500L, 1501L, 1502L))
  x <- x[rep(seq_len(1500L), each = 3L) + rep(c(0L, 1500L, 3001L), 1500L)]
  quantile <- stats::quantile
  prob <- c(0, .11, .33, .34, .55, .67, 1)
  wanted <- quantile(x, prob)
  testthat::local_mocked_bindings(quantile = function(x, ...) {
    if (length(x) >= 4096L) stop("partially sorted compact integer plot observations")
    quantile(x, ...)
  }, .package = "stats")
  expect_identical(.con_quantile_limits(x, paste0("q", prob * 100)), wanted)
})

test_that("Grouped categorical percentages use consecutive group sizes", {
  d <- expand.grid(x = factor(seq_len(17L)), g = factor(seq_len(70L)))
  d <- d[rep(seq_len(nrow(d)), 1L + seq_len(nrow(d)) %% 3L), ]
  f <- .prepare_cat_data
  environment(f) <- list2env(list(diff = function(x, ...) {
    if ("vec_run_sizes" %in% getNamespaceExports("vctrs") && identical(substitute(x), quote(j)))
      stop("differenced every categorical group code")
    base::diff(x, ...)
  }), parent = environment(f))
  run <- function(fn) fn(d, "x", "g", "percent", keep_empty = FALSE)
  expect_identical(run(f), run(.prepare_cat_data))
  expect_equal(unname(rowsum(run(f)$value, run(f)$group_var)[, 1]), rep(100, nlevels(d$g)))
})

test_that("Decreasing sparse categorical sets retain exact member rows", {
  n <- 1250L
  raw <- seq.int(2L * n, 2L, by = -2L)
  labels <- sprintf("id%04d", seq_len(3L * n))
  x <- structure(raw, levels = labels, class = c("ordered", "factor"))
  names(x) <- paste0("r", seq_len(n))
  f <- .cat_set_members
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(codes))) stop("deduplicated decreasing set factor keys")
    base::unique(x, ...)
  }), parent = environment(f))
  keep <- labels[seq.int(2L, 1200L, 20L)]
  expect_identical(f(x, keep), stats::setNames(labels[raw] %in% keep, names(x)))
})

test_that("Sparse categorical axes use an offset for consecutive observed levels", {
  x <- structure(rep(c(2203L, 2201L, NA_integer_, 2202L), 300L),
    levels = paste0("l", seq_len(4000L)), class = c("ordered", "factor"))
  names(x) <- paste0("r", seq_along(x))
  f <- .cat_axis_factor
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(tally$row_codes))) stop("matched consecutive observed axis levels")
    base::match(x, table, ...)
  }), parent = environment(f))
  expect_identical(f(x), droplevels(x))
})

test_that("Sorted repeated dot keys retain their consecutive counts", {
  d <- data.frame(y = rep(c(-1.25, 0, 2.25), c(330L, 500L, 460L)), group = factor("G"))
  run <- function() .con_dot_counts(d, c("y", "group"))
  want <- run()
  group <- vctrs::vec_group_id
  testthat::local_mocked_bindings(vec_group_id = function(x, ...) {
    if ("vec_run_sizes" %in% getNamespaceExports("vctrs") && is.numeric(x) && length(x) == nrow(d))
      stop("hashed all sorted dot count rows")
    group(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), want)
  expect_identical(run()$n, c(330L, 500L, 460L))
})

test_that("Uniform continuous dot labels retain a single count", {
  d <- data.frame(text = rep("Cohort A", 1536L), panel = factor("Study"))
  original <- vctrs::vec_group_id
  testthat::local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.character(x) && length(x) == nrow(d) && !anyNA(x) && all(x == "Cohort A"))
      stop("hashed a uniform character dot key")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(.con_dot_counts(d, "text"), data.frame(text = "Cohort A", n = 1536L))
  expect_identical(.con_dot_counts(d, c("text", "panel")),
                   data.frame(text = "Cohort A", panel = factor("Study"), n = 1536L))
  d$text[107L] <- NA_character_
  expect_identical(.con_dot_counts(d, "text")$n, c(1535L, 1L))
})

test_that("Ungrouped factor percentages reuse labels across repeated counts", {
  labels <- paste0("level", seq_len(1450L))
  d <- data.frame(x = factor(rep(labels[1:1200], rep(c(2L, 5L), 600L)), levels = labels))
  f <- .prepare_cat_data
  environment(f) <- list2env(list(sprintf = function(fmt, ...) {
    if (fmt == "%.1f%%" && length(list(...)[[1L]]) >= 1024L)
      stop("formatted every ungrouped factor percentage")
    base::sprintf(fmt, ...)
  }), parent = environment(f))
  for (data in list(d, d[FALSE, , drop = FALSE])) {
    expected <- .prepare_cat_data(data, "x", NULL, "percent", keep_empty = TRUE)
    expect_identical(f(data, "x", NULL, "percent", keep_empty = TRUE), expected)
  }
})

test_that("One observed rose stack preserves its label arc height", {
  skip_if_not_installed("geomtextpath")
  n <- 1600L
  d <- data.frame(stat_var = factor(rep(c("a", "b"), n / 2L)),
                  group_var = factor(rep("used", n), levels = c("used", "empty")),
                  value = rep(c(2L, 7L), n / 2L))
  f <- .plt_cat_rose
  environment(f) <- list2env(list(rowsum = function(...) {
    stop("grouped values for a single rose stack")
  }), parent = environment(f))
  draw <- function(fn) fn(d, c(a = "red", b = "blue"), position = "stack")$layers[[2L]]$data
  expected <- draw(.plt_cat_rose)
  expect_identical(draw(f), expected)
  expect_true(all(expected$y == sum(d$value) * 1.15))
  d$value <- rep.int(NA_integer_, n)
  expect_no_warning(empty <- draw(f))
  expect_identical(empty, draw(.plt_cat_rose))
})

test_that("Repeated grouped percentages keep all original rounding and labels", {
  groups <- paste0("g", seq_len(800L))
  group <- factor(rep(groups, each = 4L), levels = groups)
  category <- factor(rep(c("a", "b", "b", "b", "a", "a", "b", "b"), 400L))
  d <- data.frame(x = category, g = group)
  f <- .prepare_cat_data
  environment(f) <- list2env(list(sprintf = function(fmt, ...) {
    if (fmt == "%.1f%%" && length(list(...)[[1L]]) >= 1024L)
      stop("formatted repeated grouped category shares row by row")
    base::sprintf(fmt, ...)
  }), parent = environment(f))
  data <- f(d, "x", "g", "percent")
  expect_identical(data, .prepare_cat_data(d, "x", "g", "percent"))
  expect_setequal(unique(data$label_text), c("25.0%", "50.0%", "75.0%"))
})

test_that("Descending singleton continuous bar groups retain finite display bounds", {
  n <- 1450L
  key <- seq.int(n, 1L)
  values <- seq(-12, 25, length.out = n)
  values[24:26] <- c(NA, -Inf, Inf)
  wanted <- .con_bar_range(values, key)
  id <- vctrs::vec_group_id
  testthat::local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(groups))) stop("hashed descending singleton bar keys")
    id(x, ...)
  }, .package = "vctrs")
  expect_identical(.con_bar_range(values, key), wanted)
  expect_identical(wanted, c(-12, 25))
})

test_that("Integer endpoint quantiles preserve storage and named limits with missing rows", {
  values <- rep(c(100L, NA_integer_, 7L, -15L, 18L), 300L)
  q <- stats::quantile
  want <- q(values, probs = c(1, 0, 1), na.rm = TRUE)
  testthat::local_mocked_bindings(quantile = function(x, ...) {
    if (identical(x, values)) stop("sorted partially missing integer endpoint quantiles")
    q(x, ...)
  }, .package = "stats")
  expect_identical(.con_quantile_limits(values, c("q100", "q0", "q100")), want)
  expect_identical(.con_quantile_limits(rep(NA_integer_, 1500L), c("q100", "q0")),
                   q(rep(NA_integer_, 1500L), c(1, 0), na.rm = TRUE))
})

test_that("Two complete categorical Sankey stages count their bounded path cells", {
  d <- data.frame(a = ordered(c("q", "p", "p", "p"), levels = c("q", "p", "unused")),
                  b = factor(c("b", "c", "b", "c"), levels = c("c", "b")))
  cols <- c(q = "red", p = "blue", b = "grey", c = "black")
  expected <- .plt_cat_sankey(d, names(d), cols)$data
  expected$value <- expected$value * 310L
  d <- d[rep(seq_len(nrow(d)), 310L), , drop = FALSE]
  local_mocked_bindings(count = function(...) stop("grouped every two-stage categorical path"),
                        .package = "dplyr")
  expect_identical(.plt_cat_sankey(d, names(d), cols)$data, expected)
})

test_that("Repeated sparse categorical cells preserve factor order and denominators", {
  lx <- paste0("x", seq_len(90L))
  lg <- paste0("g", seq_len(90L))
  a <- rep(c(1L, 2L, 3L, 1L, 7L, 8L), c(680L, 401L, 287L, 390L, 210L, 420L))
  g <- rep(c(2L, 59L), c(1368L, 1020L))
  d <- data.frame(x = structure(a, levels = lx, class = "factor"),
                  g = structure(g, levels = lg, class = "factor"))
  expected <- lapply(c("count", "percent"), function(s) .prepare_cat_data(d, "x", "g", s))
  fn <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(cells)) && length(x) == nrow(d))
      stop("hashed each repeated sparse categorical pair")
    fn(x, ...)
  }, .package = "vctrs")
  expect_identical(lapply(c("count", "percent"), function(s) .prepare_cat_data(d, "x", "g", s)), expected)
})

test_that("Consecutive exact time keys do not need an observation lookup", {
  codes <- rep(c(921.125, -0, -11.125, 921.125), c(740L, 480L, 690L, 375L))
  x <- structure(codes, class = c("POSIXct", "POSIXt"), tzone = "UTC")
  f <- .cat_time_key
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(value)) && length(x) == length(codes))
      stop("matched each exact time key")
    base::match(x, table, ...)
  }), parent = environment(f))
  expect_identical(f(x), sprintf("%.17g", codes + 0))
})

test_that("Descending grouped categorical cells count and order their observed runs", {
  levels <- sprintf("v%04d", seq_len(1100L))
  d <- data.frame(a = factor(rep(levels[c(1002L, 675L, 21L)], 500L), levels = levels),
                  b = factor(rep(c("x", "y", "z"), 500L), levels = c("x", "y", "z")))
  d <- d[order(d$b, d$a, decreasing = TRUE), , drop = FALSE]
  draw <- function() .prepare_cat_data(d, "a", "b", stat = "percent")
  expected <- draw()
  group <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(cells)) && length(x) == nrow(d))
      stop("hashed every descending categorical cell")
    group(x, ...)
  }, .package = "vctrs")
  expect_identical(draw(), expected)
})

test_that("An all missing categorical axis drops its unused level dictionary", {
  n <- 1400L
  x <- structure(rep(NA_integer_, n), levels = paste0("unused", seq_len(3000L)),
                 class = c("ordered", "factor"))
  names(x) <- paste0("row", seq_len(n))
  expect_identical(.cat_axis_factor(x), factor(x))
  expect_identical(.cat_axis_factor(x[0L]), factor(x[0L]))
})

test_that("Uniform factor set membership only examines the observed level", {
  d <- factor(rep("b", 4000L), levels = c("a", "b", NA), exclude = NULL)
  names(d) <- paste0("row", seq_along(d))
  native <- base::`%in%`
  f <- .cat_set_members
  environment(f) <- list2env(list(`%in%` = function(x, table) {
    if (identical(substitute(x), quote(levels(values)))) stop("matched unused factor set levels")
    native(x, table)
  }), parent = environment(f))
  expect_identical(f(d, "b"), setNames(rep(TRUE, length(d)), names(d)))
  expect_identical(f(d, "a"), setNames(rep(FALSE, length(d)), names(d)))
})

test_that("Uniform character backgrounds reuse one label for every group", {
  d <- data.frame(group = factor(rep(c("a", "b"), 800L)), bg = "shared")
  f <- .build_bg_layer
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(table), quote(group_codes))) stop("looked up every uniform background key")
    base::match(x, table, ...)
  }), parent = environment(f))
  run <- function(fn) fn(d, "group", "bg", 0.2, axis_levels = c("a", "b"))$data
  expect_identical(run(f), run(.build_bg_layer))
})

test_that("Descending unique category cells reuse row order for counts and percentages", {
  i <- rev(seq_len(1100L))
  d <- data.frame(a = factor((i - 1L) %% 37L + 1L, levels = seq_len(150L)),
                  b = factor((i - 1L) %/% 37L + 1L, levels = seq_len(70L)))
  expected <- lapply(c("count", "percent"), function(stat) .prepare_cat_data(d, "a", "b", stat))
  f <- .prepare_cat_data
  environment(f) <- list2env(list(getExportedValue = function(ns, name) {
    native <- base::getExportedValue(ns, name)
    if (!identical(ns, "vctrs") || !identical(name, "vec_run_sizes")) return(native)
    function(x, ...) {
      if (identical(substitute(x), quote(cells))) stop("constructed runs for descending unique category cells")
      native(x, ...)
    }
  }), parent = environment(f))
  expect_identical(lapply(c("count", "percent"), function(stat) f(d, "a", "b", stat)),
                   expected)
})

test_that("A complete selected factor set uses an all-member vector", {
  value <- factor(rep(c("b", "a"), 700L))
  fn <- .cat_set_members
  environment(fn) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(codes)) && !anyNA(x))
      stop("built a missing mask for a complete factor set")
    base::is.na(x)
  }), parent = environment(fn))
  expect_identical(fn(value, c("a", "b")), rep(TRUE, length(value)))
  value[[2L]] <- NA
  expect_identical(fn(value, c("a", "b")), .cat_set_members(value, c("a", "b")))
})

test_that("Identical chord axes calculate only the shared diagonal frequencies", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  years <- factor(rep(c("2010", "2011", "2012"), 500L))
  data <- vctrs::new_data_frame(list(a = years, b = years))
  plotted <- NULL
  local_mocked_bindings(chordDiagram = function(x, ...) plotted <<- x, .package = "circlize")
  f <- .plt_cat_chord
  environment(f) <- list2env(list(tabulate = function(bin, nbins, ...) {
    if (identical(substitute(bin), quote(cells))) stop("packed a full diagonal chord grid")
    base::tabulate(bin, nbins, ...)
  }), parent = environment(f))
  palette <- stats::setNames(c("red", "green", "blue"), levels(years))
  f(data, c("a", "b"), palette)
  reference <- diag(500L, nrow = 3L)
  dimnames(reference) <- list(from = levels(years), to = levels(years))
  expect_identical(plotted, reference)
})

test_that("Finite categorical background positions need no row subset", {
  f <- environment(.GeomBg$setup_data)$f
  before <- f
  environment(f) <- list2env(list(is.finite = function(x) {
    if (length(x) == 1200L) stop("selected every categorical tile row")
    base::is.finite(x)
  }), parent = environment(f))
  x <- structure(as.double(seq_len(1200L)), class = c("mapped_discrete", "numeric"))
  data <- data.frame(x = x, ymin = 0, ymax = 4)
  expect_identical(f(data, list()), before(data, list()))
  data$x[2:3] <- c(Inf, NA)
  out <- before(data, list())
  expect_identical(nrow(out), 1198L)
})

test_that("Categorical Sankey paths use compact complete counts across three stages", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = factor(rep(c("A", "B"), 2400L)),
                  b = ordered(rep(c("D", "C", "D"), 1600L), levels = c("C", "D")),
                  c = factor(rep(c("G", "H", "I", "J"), 1200L)))
  cols <- stats::setNames(rep("grey50", 8), c("A", "B", "C", "D", "G", "H", "I", "J"))
  before <- .plt_cat_sankey(d, names(d), cols)$data
  count <- dplyr::count
  local_mocked_bindings(count = function(x, ...) {
    if (identical(names(x), paste0(".stage", 1:3))) stop("grouped every complete categorical sankey row")
    count(x, ...)
  }, .package = "dplyr")
  expect_identical(.plt_cat_sankey(d, names(d), cols)$data, before)
})

test_that("Two ordinary axis levels are retained when the boundaries certify both", {
  x <- ordered(rep(c("first", NA, "second"), 500L), levels = c("second", "first"))
  fn <- .cat_axis_factor
  environment(fn) <- list2env(list(.factor_tally = function(...) {
    stop("tallied two axis levels already present at the boundaries")
  }), parent = environment(fn))
  expect_identical(fn(x), x)
})

test_that("Categorical logical sets preserve names and exclude missing values", {
  v <- stats::setNames(rep(c(FALSE, NA, TRUE), 520L), sprintf("r%d", 1:1560))
  choices <- list("TRUE", "FALSE", c("TRUE", "FALSE"), c("NA", "Not a level"))
  expected <- lapply(choices, function(selected) .cat_set_members(v, selected))
  fn <- .cat_set_members
  environment(fn) <- list2env(list(as.character = function(x, ...) {
    if (is.logical(x) && length(x) > 1024L) stop("converted all logical categorical set members to text")
    base::as.character(x, ...)
  }), parent = environment(fn))
  expect_identical(lapply(choices, function(selected) fn(v, selected)), expected)
})

test_that("A constant categorical intersection avoids a repeated row-index vector", {
  skip_if_not_installed("ggupset")
  n <- 1050L
  data <- data.frame(first = rep(TRUE, n), second = rep(FALSE, n))
  fun <- .plt_cat_upset
  environment(fun) <- list2env(list(rep.int = function(x, times) {
    if (identical(x, 1L) && identical(times, n)) stop("allocated indices for one categorical intersection")
    base::rep.int(x, times)
  }), parent = environment(fun))
  reference <- .plt_cat_upset(data, names(data), "red", stat_level = TRUE)
  actual <- fun(data, names(data), "red", stat_level = TRUE)
  expect_identical(actual$data, reference$data)
  expect_identical(ggplot2::layer_data(actual), ggplot2::layer_data(reference))
})

test_that("Categorical intersection data builds list cells only for included rows", {
  skip_if_not_installed("ggupset")
  d <- data.frame(one = rep(c(FALSE, TRUE, FALSE), 420L),
                  two = rep(c(FALSE, FALSE, TRUE), 420L))
  f <- .plt_cat_upset
  environment(f) <- list2env(list(`[` = function(x, i, ...) {
    if (identical(substitute(x), quote(combinations)) &&
        identical(substitute(i), quote(groups)) && length(i) == nrow(d))
      stop("constructed list cells for excluded intersections")
    base::`[`(x, i, ...)
  }), parent = environment(f))
  expected <- .plt_cat_upset(d, names(d), "red", stat_level = TRUE)
  actual <- f(d, names(d), "red", stat_level = TRUE)
  expect_identical(actual$data, expected$data)
  expect_identical(nrow(actual$data), 840L)
})

test_that("Extreme plotted quantiles only scan the requested endpoint", {
  f <- .con_quantile_limits
  environment(f) <- list2env(list(min = function(...) stop("scanned an unused lower quantile")),
                             parent = environment(f))
  x <- rep(c(4L, 1L, 2L), 900L)
  expect_identical(f(x, c("q100", "q100")), .con_quantile_limits(x, c("q100", "q100")))
  environment(f) <- list2env(list(max = function(...) stop("scanned an unused upper quantile")),
                             parent = environment(.con_quantile_limits))
  expect_identical(f(x, "q0"), .con_quantile_limits(x, "q0"))
})

test_that("Ordered category tables count consecutive cells without expanding row IDs", {
  a <- factor(rep(c("a", "b", "a"), c(400L, 500L, 600L)), levels = c("a", "b", paste0("A", 1:100)))
  b <- factor(rep(c("first", "first", "second"), c(400L, 500L, 600L)),
              levels = c("first", "second", paste0("B", 1:100)))
  d <- data.frame(a = a, b = b)
  f <- .prepare_cat_data
  environment(f) <- list2env(list(rep.int = function(x, times) {
    if (identical(x, 1:3) && identical(times, c(400L, 500L, 600L)))
      stop("expanded one category cell ID per observation")
    base::rep.int(x, times)
  }), parent = environment(f))
  for (i in list(seq_len(nrow(d)), rev(seq_len(nrow(d))))) {
    result <- f(d[i, ], "a", "b", "freq")
    expected <- .prepare_cat_data(d[i, ], "a", "b", "freq")
    expect_identical(result, expected)
    expect_identical(result$n, c(400L, 500L, 600L))
  }
})

test_that("Distinct ordered background groups use their existing IDs", {
  n <- 1300L
  groups <- sprintf("g%04d", seq_len(n))
  data <- data.frame(g = factor(groups, levels = groups), bg = "cohort")
  fn <- .build_bg_layer
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (is.integer(x) && length(x) == n) stop("deduplicated ordered background positions")
    base::unique(x, ...)
  }), parent = environment(fn))
  native <- .build_bg_layer(data, "g", "bg", 0.3, axis_levels = groups)
  expect_identical(fn(data, "g", "bg", 0.3, axis_levels = groups)$data, native$data)
  expect_identical(native$data$group, groups)
})

test_that("Categorical axes read observed endpoint codes directly", {
  x <- ordered(rep(c("first", "second"), 650L))
  f <- .cat_axis_factor
  environment(f) <- list2env(list("[" = function(x, ...) {
    if (is.factor(x) && length(x) == 1300L) stop("sliced full axis factors to read scalar codes")
    base::`[`(x, ...)
  }), parent = environment(f))
  expect_identical(f(x), x)
  y <- ordered(c(rep.int("first", 1300L), NA), levels = levels(x))
  expect_identical(f(y), ordered(c(rep.int("first", 1300L), NA)))
})

test_that("Aliased category axes share missing code filtering in frequency tables", {
  n <- 4500L
  value <- ordered(rep(c("b", NA, "a"), n / 3L), levels = c("b", "unused", "a"))
  d <- vctrs::new_data_frame(list(stat = value, group = value))
  fn <- .prepare_cat_data
  encoded <- 0L
  environment(fn) <- list2env(list(as.integer = function(x, ...) {
    if (rlang::is_reference(x, value)) encoded <<- encoded + 1L
    base::as.integer(x, ...)
  }), parent = environment(fn))
  for (statistic in c("freq", "percent")) {
    result <- fn(d, "stat", "group", statistic, NA_stat = FALSE)
    expect_identical(result, .prepare_cat_data(d, "stat", "group", statistic, NA_stat = FALSE))
    expect_identical(as.integer(result[["stat_var"]]), as.integer(result[["group_var"]]))
  }
  expect_identical(encoded, 2L)
})

test_that("Chord axes sharing sparse factors drop unused levels once", {
  skip_if_not_installed("circlize")
  withr::local_pdf(NULL)
  keys <- ordered(rep(c("b", "a"), 650L), levels = c("b", "unused", "a"))
  d <- vctrs::new_data_frame(list(a = keys, b = keys))
  colours <- c(b = "blue", a = "red")
  f <- .plt_cat_chord
  converted <- 0L
  environment(f) <- list2env(list(.cat_axis_factor = function(value) {
    converted <<- converted + 1L
    .cat_axis_factor(value)
  }), parent = environment(f))
  plotted <- NULL
  local_mocked_bindings(chordDiagram = function(x, ...) plotted <<- x, .package = "circlize")
  f(d, names(d), colours)
  actual <- plotted
  .plt_cat_chord(d, names(d), colours)
  expect_identical(actual, plotted)
  expect_identical(converted, 1L)
  expect_identical(unname(actual), diag(650L, nrow = 2L))
})

test_that("Categorical backgrounds reuse native group codes for an aliased fill", {
  value <- ordered(rep(c("g2", "g1", "g3"), 450L), levels = c("g1", "g2", "g3", "unused"))
  d <- vctrs::new_data_frame(list(group = value, fill = value))
  axes <- c("g3", "g1", "g2")
  f <- .build_bg_layer
  reads <- 0L
  environment(f) <- list2env(list(as.integer = function(x, ...) {
    if (rlang::is_reference(x, value)) reads <<- reads + 1L
    base::as.integer(x, ...)
  }), parent = environment(f))
  run <- function(fn) fn(d, "group", "fill", .2, axis_levels = axes)[["data"]]
  expect_identical(run(f), run(.build_bg_layer))
  expect_identical(reads, 1L)
})

test_that("Single character set targets normalize comparison gaps directly", {

  labels <- stats::setNames(rep(c("keep", NA, "", "other"), 770L), rep(letters[1:4], 770L))
  f <- .cat_set_members
  environment(f) <- list2env(list(anyNA = function(x, ...) {
    if (identical(substitute(x), quote(values)) && length(x) == length(labels))
      stop("rescanned character values already compared with the set target")
    base::anyNA(x, ...)
  }), parent = environment(f))
  expect_identical(f(labels, "keep"), stats::setNames(!is.na(labels) & labels == "keep", names(labels)))
  expect_identical(f(labels, "keep"), .cat_set_members(labels, "keep"))

})

test_that("Distinct calendar endpoints skip the constant time-key scan", {

  x <- as.Date("2025-02-03") + seq_len(3600L)
  f <- .cat_time_key
  environment(f) <- list2env(list(min = function(x, ...) {
    if (identical(substitute(x), quote(value)) && length(x) == 3600L)
      stop("scanned calendar extrema before checking different endpoints")
    base::min(x, ...)
  }), parent = environment(f))
  expect_identical(f(x), .cat_time_key(x))

})

test_that("Singleton chord tables use the known observation count", {

  n <- 1450L
  d <- data.frame(from = factor(rep.int("start", n)), to = factor(rep.int("end", n)))
  f <- .plt_cat_chord
  environment(f) <- list2env(list(as.integer = function(x, ...) {
    if (identical(substitute(x), quote(to)) && length(x) == n)
      stop("materialized all codes for a one-cell chord table")
    base::as.integer(x, ...)
  }), parent = environment(f))
  plotted <- NULL
  local_mocked_bindings(chordDiagram = function(x, ...) plotted <<- x, .package = "circlize")
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  f(d, names(d), c(start = "red", end = "blue"))
  expect_identical(plotted, matrix(n, 1L, 1L, dimnames = list(from = "start", to = "end")))

})

test_that("Aliased category-set conditions reuse UpSet members", {

  x <- rep(c(TRUE, FALSE, NA), 630L)
  d <- vctrs::new_data_frame(list(left = x, right = x))
  reads <- 0L
  f <- .plt_cat_upset
  environment(f) <- list2env(list(.cat_set_members = function(...) {
    reads <<- reads + 1L
    .cat_set_members(...)
  }), parent = environment(f))
  draw <- function(fn) fn(d, names(d), "red", stat_level = TRUE)$data
  expect_identical(draw(f), draw(.plt_cat_upset))
  expect_identical(reads, 1L)

})

test_that("Single populated axis levels need no factor tally", {

  label <- ordered(rep.int("one", 1810L), levels = "one")
  names(label) <- rep.int("row", length(label))
  f <- .cat_axis_factor
  environment(f) <- list2env(list(.factor_tally = function(...) stop("tallied an already complete single-level axis")),
                             parent = environment(f))
  expect_identical(f(label), label)
  expect_identical(f(label), .cat_axis_factor(label))

})

test_that("Singleton background groups use their attached values directly", {
  n <- 1200L
  labs <- sprintf("g%04d", seq_len(n))
  d <- data.frame(g = factor(labs, levels = labs), bg = factor(rep(c("L", "R"), n / 2L)))
  f <- .build_bg_layer
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(table), quote(group_codes))) stop("performed redundant work")
    base::match(x, table, ...)
  }), parent = environment(f))
  run <- function(fn) fn(d, "g", "bg", .2, axis_levels = labs)$data
  expect_identical(run(f), run(.build_bg_layer))
})

test_that("Different background code endpoints bypass uniform range scans", {
  n <- 1280L
  d <- data.frame(g = factor(rep(c("a", "b"), each = n / 2L)),
                  bg = factor(rep(c("L", "R"), each = n / 2L)))
  f <- .build_bg_layer
  environment(f) <- list2env(list(min = function(x, ...) {
    if (identical(substitute(x), quote(values))) stop("performed redundant work")
    base::min(x, ...)
  }), parent = environment(f))
  run <- function(fn) fn(d, "g", "bg", .2, axis_levels = c("a", "b"))$data
  expect_identical(run(f), run(.build_bg_layer))
})

test_that("Descending categorical cell runs reuse their signed positions", {
  n <- 1300L
  d <- data.frame(a = factor(rep(seq.int(n %/% 2L, 1L), each = 2L), levels = seq_len(2500L)),
                  b = factor(rep(c("r", "l"), each = n / 2L), levels = c("l", "r", "unused")))
  f <- .prepare_cat_data
  negations <- 0L
  environment(f) <- list2env(list("-" = function(a, b) {
    if (missing(b) && identical(substitute(a), quote(cells))) {
      negations <<- negations + 1L
      if (negations > 1L) stop("performed redundant work")
    }
    if (missing(b)) base::"-"(a) else base::"-"(a, b)
  }), parent = environment(f))
  run <- function(fn) fn(d, "a", "b", "count", keep_empty = FALSE, NA_stat = FALSE)
  expect_identical(run(f), run(.prepare_cat_data))
  expect_identical(negations, 1L)
})

test_that("Nonuniform categorical percentage endpoints need no constant scan", {
  n <- 42L
  labs <- sprintf("g%02d",seq_len(n))
  d <- data.frame(a = factor(c(labs, labs[n]), levels = labs), b = factor("all"))
  f <- .prepare_cat_data
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(df$value))) stop("performed redundant work")
    base::"min"(x, ...)
  }), parent = environment(f))
  run <- function(fn) fn(d, "a", "b", "percent", keep_empty = FALSE, NA_stat = FALSE)
  expect_identical(run(f), run(.prepare_cat_data))
})

test_that("Complete factor membership results reuse their known missing mask", {
  g <- factor(rep(c("a", "b", NA_character_), 410L))
  f <- .cat_set_members
  environment(f) <- list2env(list("anyNA" = function(z, ...) {
    if (identical(substitute(z), quote(found)) && length(z) == length(g)) stop("performed redundant work")
    base::"anyNA"(z, ...)
  }), parent = environment(f))
  expect_identical(f(g, c("a", "b")), .cat_set_members(g, c("a", "b")))
})

test_that("Single-category percentages reuse the two fixed labels", {
  f <- .prepare_cat_data
  environment(f) <- list2env(list("ifelse" = function(x, ...) {
    if (identical(substitute(x), quote(df$n > 0L))) stop("performed redundant work")
    base::"ifelse"(x, ...)
  }), parent = environment(f))
  d <- data.frame(x = factor(rep("chosen", 12L)),
                  g = factor(rep(c("a", "c"), 6L), letters[1:3]))
  out <- f(d, "x", "g", "percent", keep_empty = TRUE, NA_stat = FALSE)
  expect_identical(out$value, c(100, 0, 100))
  expect_identical(out$label_text, c("100.0%", "0.0%", "100.0%"))
  expect_identical(out$n, c(6L, 0L, 6L))
})

test_that("Dense one-dimensional category counts read factor codes directly", {
  f <- .prepare_cat_data
  environment(f) <- list2env(list("as.integer" = function(x, ...) {
    if (identical(substitute(x), quote(a)) || identical(substitute(x), quote(b))) stop("performed redundant work")
    base::"as.integer"(x, ...)
  }), parent = environment(f))
  x <- factor(rep(c("b", "a"), each = 800L), levels = c("a", "b", "unused"))
  fixed <- factor(rep("all", length(x)))
  d <- data.frame(x = x, fixed = fixed)
  for (roles in list(c("x", "fixed"), c("fixed", "x"))) {
    expect_identical(f(d, roles[[1L]], roles[[2L]], "count", keep_empty = TRUE),
                     .prepare_cat_data(d, roles[[1L]], roles[[2L]], "count", keep_empty = TRUE))
  }
})

test_that("Dense category counts convert only the varying specialized factor", {

  f <- .prepare_cat_data
  d <- data.frame(x = factor(rep("seen", 6L)), g = factor(rep(c("left", "right"), 3L)))
  class(d$x) <- c("fixed_category", "factor")
  class(d$g) <- c("chosen_category", "factor")
  environment(f) <- list2env(list(as.integer = function(x, ...) {
    if (inherits(x, "fixed_category")) stop("performed redundant work")
    base::as.integer(x, ...)
  }), parent = environment(f))
  out <- f(d, "x", "g", "count", keep_empty = TRUE)
  expect_identical(out$n, c(3L, 3L))
})

test_that("Categorical backgrounds with no missing axis level leave missing codes alone", {
  f <- .build_bg_layer
  environment(f) <- list2env(list("anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(codes))) stop("performed redundant work")
    base::"anyNA"(x, ...)
  }), parent = environment(f))
  d <- data.frame(g = factor(c("a", "b", NA_character_, "a")), bg = factor(c("left", "right", "right", "left")))
  run <- function(fn) suppressWarnings(fn(d, "g", "bg", 0.2, axis_levels = c("a", "b")))
  expect_identical(run(f)$data, run(.build_bg_layer)$data)
})

test_that("Singleton background groups need no uniform fill range check", {
  f <- .build_bg_layer
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(values)) && length(x) == 1300L) stop("performed redundant work")
    base::"min"(x, ...)
  }), parent = environment(f))
  d <- data.frame(g = factor(seq_len(1300L), levels = seq_len(1300L)), bg = factor("only"))
  out <- f(d, "g", "bg", .2, axis_levels = levels(d$g))
  expect_identical(out$data, .build_bg_layer(d, "g", "bg", .2, axis_levels = levels(d$g))$data)
})

test_that("Build the category keep mask from the sole incomplete group axis", {
  f <- .prepare_cat_data
  environment(f) <- list2env(list("&" = function(x, ...) {
    if (identical(substitute(x), quote(keep))) stop("redundant & call")
    base::`&`(x, ...)
  }), parent = environment(f))
  d <- data.frame(a = factor(c(2, 1, 2)), b = factor(c("A", NA, "B")))
  expect_identical(f(d, "a", "b", "count"), .prepare_cat_data(d, "a", "b", "count"))
})

test_that("Tabulate aliased bounded category axes on their diagonal", {
  f <- .prepare_cat_data
  environment(f) <- list2env(list("tabulate" = function(x, ...) {
    if (identical(substitute(x), quote(cells))) stop("redundant tabulate call")
    base::`tabulate`(x, ...)
  }), parent = environment(f))
  d <- local({
    x <- factor(rep(c("x", "z"), 2500L))
    data.frame(a = x, b = x)
  })
  expect_identical(f(d, "a", "b", "percent"), .prepare_cat_data(d, "a", "b", "percent"))
})

test_that("Retain the count vector for a fully populated categorical grid", {
  f <- .prepare_cat_data
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(all_counts)) && !missing(i) && identical(substitute(i), quote(present))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(a = factor(rep(c("A", "B"), 3000L)),
                  b = factor(rep(c("l", "l", "r", "r"), 1500L)))
  expect_identical(f(d, "a", "b", "count"), .prepare_cat_data(d, "a", "b", "count"))
})

test_that("Decode categorical grid rows and columns from a common offset", {
  f <- .prepare_cat_data
  scans <- 0L
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(present))) {
      scans <<- scans + 1L
      if (scans > 1L) stop("redundant offset calculation")
    }
    base::`-`(x, ...)
  }), parent = environment(f))
  d <- data.frame(a = factor(rep(c("A", "B"), 3000L)),
                  b = factor(rep(c("l", "l", "r", "r"), 1500L)))
  expect_identical(f(d, "a", "b", "percent"), .prepare_cat_data(d, "a", "b", "percent"))
})

test_that("Check endpoint order before scanning for increasing category cells", {
  f <- .prepare_cat_data
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(cells))) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  }), parent = environment(f))
  d <- data.frame(a = factor(rep(600:1, each = 2L)), b = factor(rep(2:1, each = 600L)))
  expect_identical(f(d, "a", "b", "count"), .prepare_cat_data(d, "a", "b", "count"))
})

test_that("Count strictly ordered categorical cells without synthetic identifiers", {
  f <- .prepare_cat_data
  environment(f) <- list2env(list("structure" = function(x, ...) {
    if (identical(substitute(x), quote(seq_along(cells)))) stop("redundant structure call")
    base::`structure`(x, ...)
  }), parent = environment(f))
  d <- data.frame(a = factor(rep(1:600, 2L)), b = factor(rep(1:2, each = 600L)))
  expect_identical(f(d, "a", "b", "percent"), .prepare_cat_data(d, "a", "b", "percent"))
})

test_that("Select cumulative category run endpoints without index arithmetic", {
  f <- .prepare_cat_data
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(cumsum(sizes)))) stop("redundant - call")
    base::`-`(x, ...)
  }), parent = environment(f))
  d <- data.frame(a = factor(rep(600:1, each = 2L)), b = factor(rep(2:1, each = 600L)))
  expect_identical(f(d, "a", "b", "count"), .prepare_cat_data(d, "a", "b", "count"))
})

test_that("Use the known row count for one occupied categorical cell", {
  f <- .prepare_cat_data
  environment(f) <- list2env(list("tabulate" = function(x, ...) {
    if (identical(substitute(x), quote(ids))) stop("redundant tabulate call")
    base::`tabulate`(x, ...)
  }), parent = environment(f))
  d <- data.frame(a = factor(c("a", "a", "a")), b = factor(c("b", "b", "b"), levels = c("a", "b")))
  expect_identical(f(d, "a", "b", "count"), .prepare_cat_data(d, "a", "b", "count"))
})

test_that("Generate reversed categorical positions in descending order", {
  f <- .prepare_cat_data
  environment(f) <- list2env(list("rev" = function(x, ...) {
    if (identical(substitute(x), quote(seq_along(stat_code)))) stop("redundant rev call")
    base::`rev`(x, ...)
  }), parent = environment(f))
  d <- data.frame(a = factor(rep(600:1, each = 2L)), b = factor(rep(2:1, each = 600L)))
  expect_identical(f(d, "a", "b", "count"), .prepare_cat_data(d, "a", "b", "count"))
})

test_that("Reuse known descending order for reversed categorical permutations", {
  f <- .prepare_cat_data
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(order_at))) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  }), parent = environment(f))
  d <- data.frame(a = factor(rep(600:1, each = 2L)), b = factor(rep(2:1, each = 600L)))
  expect_identical(f(d, "a", "b", "percent"), .prepare_cat_data(d, "a", "b", "percent"))
})

test_that("Avoid normalizing missing logical memberships for complete selections", {
  f <- .cat_set_members
  environment(f) <- list2env(list("anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(found))) stop("redundant anyNA call")
    base::`anyNA`(x, ...)
  }), parent = environment(f))
  v <- rep(c(NA, FALSE, TRUE), 400L)
  expect_identical(f(v, c("FALSE", "TRUE")), !is.na(v))
  expect_identical(f(v, "unused"), rep(FALSE, length(v)))
})

test_that("Stop uniform category membership checks at lower interior codes", {
  f <- .cat_set_members
  environment(f) <- list2env(list("max" = function(x, ...) {
    if (identical(substitute(x), quote(codes))) stop("redundant max call")
    base::`max`(x, ...)
  }), parent = environment(f))
  v <- factor(rep(c("b", "a", "b"), 450L))
  expect_identical(f(v, "a"), rep(c(FALSE, TRUE, FALSE), 450L))
})

test_that("Use sparse ordered membership flags without another missing scan", {
  f <- .cat_set_members
  environment(f) <- list2env(list("anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(found))) stop("redundant anyNA call")
    base::`anyNA`(x, ...)
  }), parent = environment(f))
  v <- factor(seq_len(1200L), levels = seq_len(3000L))
  names(v) <- paste0("r", seq_along(v))
  expect_identical(f(v, c("1", "9")), stats::setNames(seq_len(1200L) %in% c(1L, 9L), names(v)))
})
