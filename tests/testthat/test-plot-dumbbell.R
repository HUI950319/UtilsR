dumbbell_plot <- function(data, ...) {
  withr::local_options(lifecycle_verbosity = "quiet")
  result <- NULL
  invisible(capture.output(result <- PlotDumbbell(data, ...)))
  result
}

test_that("dumbbell endpoint labels require scalar inputs before data evaluation", {
  for (arg in c("label_x", "label_xend"))
    for (bad in list(character(), c("a", "b"), matrix("a"))) {
      args <- c(list(data = quote(stop("data evaluated"))), stats::setNames(list(bad), arg))
      expect_error(do.call("PlotDumbbell", args), arg)
    }
  d <- data.frame(start = 1:3, end = 2:4, category = letters[1:3])
  p <- dumbbell_plot(d, label_x = 1, label_xend = 2)
  expect_identical(unname(p$scales$get_scales("colour")$labels), c("1", "2"))
})

test_that("dumbbell dimensions validate active layers and leave hidden styles lazy", {
  for (arg in c("seg_size", "point_size", "delta_size", "zero_line_width", "mean_line_width", "dot_guide_size"))
    for (bad in list(-1, Inf, matrix(1), structure(1, class = "encoded"))) {
      args <- list(data = quote(stop("data evaluated")), show_delta = TRUE,
                   show_mean_lines = TRUE, dot_guide = TRUE)
      args[[arg]] <- bad
      expect_error(do.call("PlotDumbbell", args), arg)
    }
  d <- data.frame(start = 1:3, end = 2:4, category = letters[1:3])
  p <- dumbbell_plot(d, show_zero_line = FALSE, delta_size = stop("unused"),
    zero_line_width = stop("unused"), mean_line_width = stop("unused"), dot_guide_size = stop("unused"))
  expect_s3_class(ggplot2::ggplotGrob(p), "gtable")
})

test_that("dumbbell display switches fail before data and keep inactive insets lazy", {
  for (arg in c("sort_descending", "show_delta", "show_zero_line", "show_mean_lines", "dot_guide"))
    for (bad in list(NA, 1, c(TRUE, FALSE), matrix(TRUE))) {
      args <- list(data = quote(stop("data evaluated")))
      args[[arg]] <- bad
      expect_error(do.call("PlotDumbbell", args), arg)
    }
  d <- data.frame(start = 1:3, end = 2:4, category = letters[1:3])
  expect_no_warning(dumbbell_plot(d, inset_paired_line = stop("unused inset"),
    inset_jitter = stop("unused inset")))
})

test_that("dumbbell plots reject ambiguous input names before drawing", {
  d <- data.frame(start = 1:3, end = 2:4, category = letters[1:3], start = 10:12, check.names = FALSE)
  expect_error(PlotDumbbell(d, theme_use = function() stop("theme evaluated")), "unique.*column names")
})

test_that("PlotDumbbell accepts numeric legend coordinates", {
  d <- data.frame(start = 1:3, end = 2:4, category = letters[1:3])
  expect_no_warning(p <- dumbbell_plot(d, legend_pos = c(0.2, 0.8)))
  expect_equal(p$theme$legend.position.inside %||% p$theme$legend.position, c(0.2, 0.8))
  expect_equal(p$theme$legend.justification, c(0, 1))
  for (bad in list(NULL, NA_character_, c("left", "right"), 1, c(NA, 1), matrix(c(0, 1))))
    expect_error(PlotDumbbell(stop("data evaluated"), legend_pos = bad), "legend_pos")
})

test_that("PlotDumbbell diagnoses selectors and non-vector endpoints before drawing", {
  for (arg in c("x_col", "xend_col", "y_col")) {
    for (bad in list(NULL, character(), c("start", "end"), NA_character_,
                     matrix("start"), 1)) {
      args <- list(data = quote(stop("data evaluated")))
      args[arg] <- list(bad)
      expect_error(do.call(PlotDumbbell, args), arg)
    }
  }
  for (col in c("start", "end")) {
    for (bad in list(1:3 + 1i, matrix(1:3, 3), as.list(1:3))) {
      data <- data.frame(start = 1:3, end = 2:4, category = letters[1:3])
      data[[col]] <- bad
      expect_no_warning(expect_error(dumbbell_plot(data), col))
    }
  }
})

test_that("PlotDumbbell retains integer differences beyond the integer range", {
  data <- data.frame(start = as.integer(c(2e9, -1.8e9, 0, 10)),
                      end = as.integer(c(-2e9, 1.8e9, 3, 11)), category = letters[1:4])
  original <- data
  expect_no_warning(plot <- dumbbell_plot(data, sort_by = "delta", show_delta = TRUE))
  expect_identical(as.character(plot$data$category), c("a", "d", "c", "b"))
  expect_equal(plot$data$.delta, c(-4e9, 1, 3, 3.6e9))
  expect_equal(ggplot2::ggplot_build(plot)$data[[5]]$label, c(-4e9, 1, 3, 3.6e9))
  expect_identical(plot$data$start, data$start[c(1, 4, 3, 2)])
  expect_identical(plot$data$end, data$end[c(1, 4, 3, 2)])
  for (descending in c(FALSE, TRUE)) {
    plot <- dumbbell_plot(data, sort_by = "delta", sort_descending = descending, top_n = 2)
    want <- if (descending) c("d", "a") else c("c", "b")
    expect_identical(as.character(plot$data$category), want)
  }
  boundary <- data.frame(start = c(0L, -1L, 0L, 1L),
                          end = as.integer(c(2147483647, 2147483647, -2147483647, -2147483647)),
                          category = letters[1:4])
  expect_no_warning(plot <- dumbbell_plot(boundary, sort_by = "none", show_delta = TRUE))
  expect_equal(plot$data$.delta, c(2147483647, 2147483648, -2147483647, -2147483648))
  expect_identical(data, original)
})

test_that("PlotDumbbell preserves ordinary integer and classed differences", {
  data <- data.frame(start = 1:4, end = c(4L, 6L, 8L, 9L), category = letters[1:4])
  plot <- dumbbell_plot(data, sort_by = "none", show_delta = TRUE)
  expect_identical(plot$data$.delta, c(3L, 4L, 5L, 5L))
  for (kind in c("Date", "difftime")) {
    classed <- data
    if (kind == "Date") {
      classed$start <- as.Date("2026-01-01") + data$start
      classed$end <- as.Date("2026-01-01") + data$end
    } else {
      classed$start <- as.difftime(data$start, units = "hours")
      classed$end <- as.difftime(data$end, units = "hours")
    }
    original <- classed
    plot <- dumbbell_plot(classed, sort_by = "none", show_delta = TRUE,
                           show_zero_line = FALSE)
    expect_s3_class(plot$data$.delta, "difftime")
    expect_equal(as.double(plot$data$.delta), c(3, 4, 5, 5))
    expect_identical(attr(plot$data$.delta, "units"), if (kind == "Date") "days" else "hours")
    expect_identical(plot$data$start, classed$start)
    expect_identical(plot$data$end, classed$end)
    expect_identical(classed, original)
  }
})

test_that("PlotDumbbell paired t-test and bracket avoid integer overflow", {
  data <- data.frame(start = as.integer(c(2e9, -1.8e9, 0, 10)),
                      end = as.integer(c(-2e9, 1.8e9, 3, 11)), category = letters[1:4])
  inset <- NULL
  original <- get(".build_dumbbell_inset", asNamespace("UtilsR"))
  testthat::local_mocked_bindings(.build_dumbbell_inset = function(...) {
    inset <<- original(...)
    inset
  }, .package = "UtilsR")
  expect_no_warning(dumbbell_plot(data, inset_plot = "auto", inset_test = "t.test",
                                  inset_jitter = FALSE))
  built <- ggplot2::ggplot_build(inset)
  expect_equal(built$data[[3]]$y, 2.2e9)
  expect_equal(built$data[[4]]$y, 2.36e9)
  expect_identical(built$data[[4]]$label, "p = 0.953")
  expect_type(inset$data$.value, "integer")
})

test_that("PlotDumbbell paired Wilcoxon and bracket avoid integer overflow", {
  data <- data.frame(start = as.integer(c(2e9, -1.8e9, 0, 10)),
                      end = as.integer(c(-2e9, 1.8e9, 3, 11)), category = letters[1:4])
  inset <- NULL
  original <- get(".build_dumbbell_inset", asNamespace("UtilsR"))
  testthat::local_mocked_bindings(.build_dumbbell_inset = function(...) {
    inset <<- original(...)
    inset
  }, .package = "UtilsR")
  expect_no_warning(dumbbell_plot(data, inset_plot = "auto", inset_test = "wilcox",
                                  inset_jitter = FALSE))
  built <- ggplot2::ggplot_build(inset)
  expect_equal(built$data[[3]]$y, 2.2e9)
  expect_equal(built$data[[4]]$y, 2.36e9)
  expect_identical(built$data[[4]]$label, "p = 0.875")
  expect_type(inset$data$.value, "integer")
})

test_that("PlotDumbbell keeps endpoints distinct when their display labels match", {
  data <- data.frame(start = 1:4, end = c(4, 6, 8, 9), category = letters[1:4])
  plot <- dumbbell_plot(data, label_x = "Value", label_xend = "Value")
  built <- ggplot2::ggplot_build(plot)
  expect_identical(built$data[[2]]$colour, rep("#00468BFF", 4))
  expect_identical(built$data[[3]]$colour, rep("#ED0000FF", 4))
  expect_identical(as.character(built$plot$scales$get_scales("colour")$get_labels()),
                   c("Value", "Value"))
  inset <- NULL
  original <- get(".build_dumbbell_inset", asNamespace("UtilsR"))
  testthat::local_mocked_bindings(.build_dumbbell_inset = function(...) {
    inset <<- original(...)
    inset
  }, .package = "UtilsR")
  dumbbell_plot(data, label_x = "Value", label_xend = "Value",
                 inset_plot = "auto", inset_test = "t.test")
  expect_equal(length(unique(inset$data$.group)), 2L)
  inset_built <- ggplot2::ggplot_build(inset)
  expect_identical(as.character(inset_built$layout$panel_params[[1]]$x$get_labels()),
                   c("Value", "Value"))
  expect_equal(unname(split(inset_built$data[[2]]$y, inset_built$data[[2]]$group)),
               lapply(1:4, function(i) c(data$start[i], data$end[i])))
  expect_identical(inset_built$data[[5]]$label,
                   sprintf("p = %.3f", stats::t.test(data$start, data$end, paired = TRUE)$p.value))
})

test_that("PlotDumbbell automatic inset works without jitter points", {
  data <- data.frame(start = 1:4, end = c(4, 6, 8, 9), category = letters[1:4])
  for (inset_type in c("boxplot", "violin")) {
    expect_no_warning(dumbbell_plot(data, inset_plot = "auto", inset_type = inset_type,
                                    inset_test = "none", inset_jitter = FALSE))
  }
})

test_that("PlotDumbbell validates inset types only for automatic insets", {
  data <- data.frame(start = 1:4, end = c(4, 6, 8, 9), category = letters[1:4])
  for (inset_type in list("typo", "box", NA_character_, character(),
                         c("boxplot", "violin"), TRUE)) {
    expect_error(dumbbell_plot(data, inset_plot = "auto", inset_type = inset_type,
                               inset_test = "none"), "inset_type.*boxplot.*violin")
  }
  expect_no_warning(dumbbell_plot(data, inset_type = "unused"))
  custom <- ggplot2::ggplot(data, ggplot2::aes(start, end)) + ggplot2::geom_point()
  expect_no_warning(dumbbell_plot(data, inset_plot = custom, inset_type = "unused"))
})

test_that("PlotDumbbell labels and guide origins ignore unrelated input columns", {
  data <- data.frame(
    start = 1:4, end = c(4, 6, 8, 9), category = letters[1:4],
    label_x = "metadata", label_xend = "other_metadata", x_min = 91:94
  )
  original <- data
  expect_no_warning(plot <- dumbbell_plot(data, dot_guide = TRUE,
                                          label_x = "Before", label_xend = "After"))
  expect_no_warning(built <- ggplot2::ggplot_build(plot))
  expect_equal(built$data[[1]]$x, rep(1, 4))
  expect_identical(built$data[[3]]$colour, rep("#00468BFF", 4))
  expect_identical(built$data[[4]]$colour, rep("#ED0000FF", 4))
  expect_identical(data, original)
})

test_that("PlotDumbbell accepts selected columns named after aesthetic constants", {
  data <- data.frame(start = 1:4, end = c(4, 6, 8, 9), category = letters[1:4])
  reference <- ggplot2::ggplot_build(dumbbell_plot(
    data, dot_guide = TRUE, label_x = "Before", label_xend = "After"
  ))$data
  for (role in names(data)) {
    for (field in c("label_x", "label_xend", "x_min")) {
      renamed <- data
      columns <- stats::setNames(names(data), names(data))
      columns[[role]] <- field
      names(renamed) <- unname(columns)
      original <- renamed
      plot <- dumbbell_plot(renamed, x_col = columns[["start"]],
                             xend_col = columns[["end"]], y_col = columns[["category"]],
                             dot_guide = TRUE, label_x = "Before", label_xend = "After")
      expect_equal(ggplot2::ggplot_build(plot)$data, reference)
      expect_identical(renamed, original)
    }
  }
})

test_that("dumbbell top counts reject arrays and encoded numbers before themes", {
  d <- data.frame(start = 1:3, end = 2:4, category = letters[1:3])
  for (bad in list(matrix(1), structure(1, class = "encoded")))
    expect_error(PlotDumbbell(d, top_n = bad, theme_use = function() stop("theme evaluated")), "top_n")
})

test_that("PlotDumbbell rejects invalid top_n values", {
  data <- data.frame(start = 1:4, end = 2:5, category = letters[1:4])
  invalid <- list(
    0.5, 1.5, -0.5, 6.5, 1 + .Machine$double.eps,
    NA, NA_real_, NaN, Inf, -Inf, numeric(), c(1, 2),
    "2", TRUE, list(2), factor("2"), 2 + 0i
  )
  for (top_n in invalid) {
    expect_error(dumbbell_plot(data, top_n = top_n),
                 "top_n.*single finite integer")
  }
})

test_that("PlotDumbbell accepts integer-valued top_n and uncapped inputs", {
  data <- data.frame(start = 1:4, end = 2:5, category = letters[1:4])
  original <- data
  for (top_n in list(2L, 2)) {
    plot <- dumbbell_plot(data, sort_by = "none", top_n = top_n)
    expect_identical(as.character(plot$data$category), c("c", "d"))
  }
  plot <- dumbbell_plot(data, sort_by = "none", top_n = 1L)
  expect_identical(as.character(plot$data$category), "d")
  for (top_n in list(NULL, 0, -2L, 4L, .Machine$integer.max + 1)) {
    plot <- dumbbell_plot(data, sort_by = "none", top_n = top_n)
    expect_identical(as.character(plot$data$category), letters[1:4])
  }
  expect_identical(data, original)
})

test_that("PlotDumbbell keeps the last top_n rows in each sort order", {
  data <- data.frame(
    start = c(3, 1, 5, 2, 4), end = c(8, 6, 7, 6, 5),
    category = letters[1:5]
  )
  expected <- list(
    end = list(c("d", "c", "a"), c("b", "d", "e")),
    start = list(c("a", "e", "c"), c("a", "d", "b")),
    delta = list(c("d", "a", "b"), c("d", "c", "e")),
    none = list(c("c", "d", "e"), c("c", "d", "e"))
  )
  for (sort_by in names(expected)) {
    for (descending in c(FALSE, TRUE)) {
      plot <- dumbbell_plot(data, sort_by = sort_by,
                             sort_descending = descending, top_n = 3)
      want <- expected[[sort_by]][[if (descending) 2L else 1L]]
      expect_identical(as.character(plot$data$category), want)
      expect_identical(levels(plot$data$category), want)
    }
  }
})

test_that("capped numeric sorting retains the last stable ties in both orders", {
  withr::local_seed(421L)
  n <- 10000L
  d <- data.frame(
    category = sprintf("row-%05d", seq_len(n)),
    start = sample.int(128L, n, replace = TRUE) / 8,
    end = sample.int(128L, n, replace = TRUE) / 8
  )
  d$start[1:40] <- 20
  d$end[1:40] <- -1
  d$start[(n - 39L):n] <- 0
  d$end[(n - 39L):n] <- 32
  d$end[c(1L, n)] <- c(-2, 33)

  fn <- PlotDumbbell
  environment(fn) <- list2env(list(
    print = function(x, ...) invisible(x),
    order = function(..., decreasing = FALSE) {
      if (length(..1) == n) stop("sorted all dumbbell rows for a capped plot")
      base::order(..., decreasing = decreasing)
    }
  ), parent = environment(fn))
  for (decreasing in c(FALSE, TRUE)) {
    for (sort_by in c("end", "delta")) {
      values <- if (sort_by == "end") d$end else d$end - d$start
      rows <- utils::tail(order(values, decreasing = decreasing), 20L)
      plot <- fn(d, sort_by = sort_by, sort_descending = decreasing, top_n = 20)
      expect_identical(as.character(plot$data$category), d$category[rows])
    }
  }
})

test_that("PlotDumbbell isolates generated delta fields from input columns", {
  data <- data.frame(start = c(1, 2, 3), end = c(4, 6, 8), category = letters[1:3])
  reference <- ggplot2::ggplot_build(dumbbell_plot(data, show_delta = TRUE))$data
  for (role in names(data)) {
    for (field in c(".delta", ".delta_label", ".delta_x")) {
      renamed <- data
      columns <- stats::setNames(names(data), names(data))
      columns[[role]] <- field
      names(renamed) <- unname(columns)
      original <- renamed
      plot <- dumbbell_plot(renamed, x_col = columns[["start"]],
                             xend_col = columns[["end"]], y_col = columns[["category"]],
                             show_delta = TRUE)
      expect_equal(ggplot2::ggplot_build(plot)$data, reference)
      expect_identical(renamed, original)
    }
  }
  data$.delta <- c(10, 20, 30)
  plot <- dumbbell_plot(data)
  expect_identical(plot$data$.delta, data$.delta)
})

test_that("PlotDumbbell inset keeps row pairs when category labels repeat", {
  inset <- NULL
  original <- get(".build_dumbbell_inset", asNamespace("UtilsR"))
  testthat::local_mocked_bindings(.build_dumbbell_inset = function(...) {
    inset <<- original(...)
    inset
  }, .package = "UtilsR")
  data <- data.frame(start = 1:4, end = c(2, 4, 5, 7), category = c("A", "A", "B", "B"))
  before <- data
  dumbbell_plot(data, inset_plot = "auto", inset_test = "none")
  lines <- ggplot2::ggplot_build(inset)$data[[2]]
  expect_equal(length(unique(lines$group)), 4L)
  expect_equal(unname(split(lines$y, lines$group)), lapply(1:4, function(i) c(data$start[i], data$end[i])))
  expect_identical(data, before)
  data$category <- letters[1:4]
  dumbbell_plot(data, inset_plot = "auto", inset_test = "none")
  control <- ggplot2::ggplot_build(inset)$data[[2]]
  expect_equal(control[c("group", "x", "y")], lines[c("group", "x", "y")])
})

test_that("PlotDumbbell validates theme specifications", {
  data <- data.frame(start = 1:4, end = c(2, 3, 3, 5), category = letters[1:4])
  expect_error(dumbbell_plot(data, theme_use = "theme_mimimal"), "Theme 'theme_mimimal' not found")
  expect_error(dumbbell_plot(data, theme_use = function() ggplot2::geom_point()),
               "must return a ggplot2 theme")
  expect_error(dumbbell_plot(data, inset_plot = "auto", inset_test = "none",
                              inset_theme_use = "theme_mimimal"), "Theme 'theme_mimimal' not found")
  named <- dumbbell_plot(data, theme_use = "theme_minimal")
  expect_equal(named$theme, dumbbell_plot(data, theme_use = ggplot2::theme_minimal())$theme)
  expect_equal(dumbbell_plot(data, theme_use = NULL)$theme,
               dumbbell_plot(data, theme_use = ggplot2::theme_classic())$theme)
})

test_that("PlotDumbbell reuses the resolved main theme in automatic insets", {
  data <- data.frame(start = 1:4, end = c(2, 3, 3, 5), category = letters[1:4])
  inset <- NULL
  original <- get(".build_dumbbell_inset", asNamespace("UtilsR"))
  testthat::local_mocked_bindings(.build_dumbbell_inset = function(...) {
    inset <<- original(...)
    inset
  }, .package = "UtilsR")
  calls <- 0L
  factory <- function() {
    calls <<- calls + 1L
    ggplot2::theme_bw(base_size = 16 + calls)
  }
  plot <- dumbbell_plot(data, theme_use = factory, inset_plot = "auto", inset_test = "none")
  expect_identical(calls, 1L)
  expect_equal(plot[[1L]]$theme$text$size, 17)
  expect_equal(inset$theme$text$size, 17)

  calls <- 0L
  inset_calls <- 0L
  inset_factory <- function() {
    inset_calls <<- inset_calls + 1L
    ggplot2::theme_bw(base_size = 23)
  }
  plot <- dumbbell_plot(data, theme_use = factory, inset_plot = "auto", inset_test = "none",
                        inset_theme_use = inset_factory)
  expect_identical(c(calls, inset_calls), c(1L, 1L))
  expect_equal(plot[[1L]]$theme$text$size, 17)
  expect_equal(inset$theme$text$size, 23)
})

test_that("dumbbell category columns retain vector boundaries", {
  d <- data.frame(start = 1:2, end = 3:4)
  d[["category"]] <- I(matrix(c("a", "b"), ncol = 1L))
  expect_error(PlotDumbbell(d), "category.*vector")
  d[["category"]] <- c("a", "b")
  expect_s3_class(PlotDumbbell(d, legend_pos = "none"), "ggplot")
})

test_that("dumbbell numeric categories retain exact identity", {
  d <- data.frame(start = c(1, 3), end = c(2, 4), category = c(1, 1 + .Machine$double.eps))
  p <- PlotDumbbell(d, sort_by = "none", legend_pos = "none")
  expect_identical(as.integer(p$data$category), 1:2)
  expect_identical(levels(p$data$category), sprintf("%.17g", d$category))
  expect_equal(as.numeric(ggplot2::ggplot_build(p)$data[[1L]]$y), 1:2)
  d$category <- c(1, 2)
  expect_identical(levels(PlotDumbbell(d, legend_pos = "none")$data$category), c("1", "2"))
})

test_that("dumbbell endpoints normalize SPSS missing codes before arithmetic", {
  skip_if_not_installed("haven")
  d <- data.frame(category = letters[1:5], start = c(1, 99, 3, 4, 97), end = c(2, 6, 99, 8, 9))
  d$start <- haven::labelled_spss(d$start, na_values = 97, na_range = c(98, 100))
  d$end <- haven::labelled_spss(d$end, na_values = 99)
  before <- serialize(d, NULL)
  control <- haven::zap_missing(d)
  control$start <- vctrs::vec_data(control$start)
  control$end <- vctrs::vec_data(control$end)
  draw <- PlotDumbbell
  e <- new.env(parent = environment(draw))
  e$print <- function(x, ...) invisible(x)
  environment(draw) <- e
  for (sort in c("none", "delta", "start", "end")) {
    p <- draw(d, sort_by = sort, show_mean_lines = TRUE, show_delta = TRUE, legend_pos = "none")
    q <- draw(control, sort_by = sort, show_mean_lines = TRUE, show_delta = TRUE, legend_pos = "none")
    expect_identical(p$data$category, q$data$category)
    expect_equal(as.numeric(p$data$start), as.numeric(q$data$start))
    expect_equal(as.numeric(p$data$end), as.numeric(q$data$end))
    expect_equal(as.numeric(p$data$.delta), as.numeric(q$data$.delta))
    expect_equal(ggplot2::ggplot_build(p)$data, ggplot2::ggplot_build(q)$data)
  }
  expect_identical(serialize(d, NULL), before)
})

test_that("dumbbell inset paired t tests preserve extreme scale p values", {
  inset <- NULL
  original <- .build_dumbbell_inset
  local_mocked_bindings(.build_dumbbell_inset = function(...) {
    inset <<- original(...)
    inset
  })
  x <- 1:8
  y <- c(2, 4, 3, 5, 7, 6, 9, 8)
  expected <- sprintf("p = %.3f", stats::t.test(x, y, paired = TRUE)$p.value)
  for (unit in c(1, 1e200, 1e-200)) {
    d <- data.frame(start = x * unit, end = y * unit, category = letters[1:8])
    expect_no_warning(p <- dumbbell_plot(d, inset_plot = "auto", inset_test = "t.test",
      legend_pos = "none", inset_jitter = FALSE, sort_by = "none"))
    text <- Filter(function(layer) "label" %in% names(layer), ggplot2::ggplot_build(inset)$data)
    expect_identical(unlist(lapply(text, `[[`, "label"), use.names = FALSE), expected)
    expect_identical(p[[1L]]$data$start, d$start)
    expect_identical(p[[1L]]$data$end, d$end)
  }
})

test_that("dumbbell inset tests accept typed time endpoints", {
  inset <- NULL
  original <- .build_dumbbell_inset
  local_mocked_bindings(.build_dumbbell_inset = function(...) {
    inset <<- original(...)
    inset
  }, .package = "UtilsR")
  x <- c(1, 3, 2, 5, 8, 6)
  y <- c(2, 5, 3, 6, 9, 8)
  converters <- list(function(z) as.Date(z, origin = "2020-01-01"),
    function(z) as.POSIXct(z, origin = "2020-01-01", tz = "UTC"),
    function(z) as.POSIXlt(z, origin = "2020-01-01", tz = "UTC"),
    function(z) as.difftime(z, units = "mins"))
  for (convert in converters) {
    d <- data.frame(start = convert(x), end = convert(y), category = letters[1:6])
    before <- serialize(d, NULL)
    for (method in c("t.test", "wilcox")) {
      pval <- suppressWarnings(if (method == "t.test") stats::t.test(x, y, paired = TRUE)$p.value else
        stats::wilcox.test(x, y, paired = TRUE)$p.value)
      expected <- if (pval < .001) sprintf("p = %.1e", pval) else sprintf("p = %.3f", pval)
      suppressWarnings(dumbbell_plot(d, inset_plot = "auto", inset_test = method,
        legend_pos = "none", inset_jitter = FALSE, sort_by = "none"))
      text <- Filter(function(layer) "label" %in% names(layer), ggplot2::ggplot_build(inset)$data)
      expect_identical(unlist(lapply(text, `[[`, "label"), use.names = FALSE), expected)
      expect_true(inherits(inset$data$.value, class(d$start)[1L]))
    }
    expect_identical(serialize(d, NULL), before)
  }
})

test_that("dumbbell duration coordinates share the start unit", {
  for (end_unit in c("secs", "hours")) {
    d <- data.frame(start = as.difftime(1:3, units = "mins"),
      end = as.difftime(2:4, units = "mins"), category = letters[1:3])
    units(d$end) <- end_unit
    before <- serialize(d, NULL)
    expected_delta <- d$end - d$start
    p <- suppressMessages(dumbbell_plot(d, sort_by = "none", legend_pos = "none",
      show_zero_line = FALSE, show_mean_lines = TRUE, dot_guide = TRUE))
    built <- suppressMessages(ggplot2::ggplot_build(p))$data
    expect_equal(built[[2L]]$x, as.numeric(1:3))
    expect_equal(built[[2L]]$xend, as.numeric(2:4))
    means <- unlist(lapply(Filter(function(layer) "xintercept" %in% names(layer), built),
                           `[[`, "xintercept"), use.names = FALSE)
    expect_equal(means, c(2, 3))
    expect_identical(p$data$.delta, expected_delta)
    expect_identical(attr(p$data$end, "units"), "mins")
    expect_identical(serialize(d, NULL), before)
  }
})

test_that("dumbbell factor endpoint colours retain their labels", {
  d <- data.frame(start = 1:3, end = 2:4, category = letters[1:3])
  red <- factor("red", levels = c("blue", "red"))
  inset <- NULL
  original <- .build_dumbbell_inset
  local_mocked_bindings(.build_dumbbell_inset = function(...) {
    inset <<- original(...)
    inset
  }, .package = "UtilsR")
  for (auto in c(FALSE, TRUE)) {
    p <- dumbbell_plot(d, color_x = red, color_xend = "blue", legend_pos = "none",
      inset_plot = if (auto) "auto" else NULL, inset_test = "none")
    main <- if (auto) p[[1L]] else p
    layers <- ggplot2::ggplot_build(main)$data
    expect_identical(layers[[2L]]$colour, rep("red", 3))
    expect_identical(layers[[3L]]$colour, rep("blue", 3))
    if (auto) expect_identical(unname(inset$scales$get_scales("fill")$palette(2)), c("red", "blue"))
  }
})

test_that("dumbbell insets retain undefined Wilcoxon results", {
  d <- data.frame(start = 1:6, end = 1:6, category = letters[1:6])
  before <- d
  inset <- NULL
  original <- .build_dumbbell_inset
  local_mocked_bindings(.build_dumbbell_inset = function(...) {
    inset <<- original(...)
    inset
  }, .package = "UtilsR")
  expect_warning(native <- stats::wilcox.test(d$start, d$end, paired = TRUE), "zeroes")
  expect_true(is.nan(native$p.value))
  expect_warning(p <- dumbbell_plot(d, inset_plot = "auto", inset_test = "wilcox",
    legend_pos = "none", inset_jitter = FALSE), "zeroes")
  text <- Filter(function(layer) "label" %in% names(layer), ggplot2::ggplot_build(inset)$data)
  expect_identical(unlist(lapply(text, `[[`, "label"), use.names = FALSE), "p = NaN")
  expect_s3_class(p, "patchwork")
  expect_identical(d, before)
})

test_that("dumbbell inset annotations avoid intermediate range overflow", {
  inset <- NULL
  original <- .build_dumbbell_inset
  local_mocked_bindings(.build_dumbbell_inset = function(...) {
    inset <<- original(...)
    inset
  }, .package = "UtilsR")
  for (unit in c(1, 1e308)) {
    d <- data.frame(start = c(-1, -.7, .7, 1) * unit,
      end = c(-.9, -.5, .6, .9) * unit, category = letters[1:4])
    before <- d
    suppressWarnings(dumbbell_plot(d, inset_plot = "auto", inset_test = "wilcox",
      legend_pos = "none", inset_jitter = FALSE, inset_paired_line = FALSE))
    built <- ggplot2::ggplot_build(inset)$data
    bracket <- Filter(function(layer) "xend" %in% names(layer), built)[[1L]]
    label <- Filter(function(layer) "label" %in% names(layer), built)[[1L]]
    expect_true(all(is.finite(c(bracket$y, bracket$yend, label$y))))
    expect_equal(bracket$y / unit, 1.1)
    expect_equal(bracket$yend / unit, 1.1)
    expect_equal(label$y / unit, 1.18)
    expect_s3_class(ggplot2::ggplotGrob(inset), "gtable")
    expect_identical(d, before)
  }
})

test_that("dumbbell factor endpoint labels retain displayed text", {
  d <- data.frame(start = c(1, 3, 2, 5), end = c(2, 5, 3, 6), category = letters[1:4])
  inset <- NULL
  original <- .build_dumbbell_inset
  local_mocked_bindings(.build_dumbbell_inset = function(...) {
    inset <<- original(...)
    inset
  }, .package = "UtilsR")
  for (label in c("label_x", "label_xend")) {
    args <- list(data = d, label_x = "Before", label_xend = "After", legend_pos = "none",
      inset_plot = "auto", inset_test = "none", inset_jitter = FALSE)
    args[[label]] <- factor(args[[label]], levels = c("unused", args[[label]]))
    p <- do.call(dumbbell_plot, args)
    expect_identical(unname(p[[1L]]$scales$get_scales("colour")$labels), c("Before", "After"))
    actual <- ggplot2::ggplot_build(inset)$layout$panel_params[[1L]]$x$get_labels()
    expect_identical(as.character(actual), c("Before", "After"))
  }
  direct <- original(d, "start", "end", factor("Before", levels = c("unused", "Before")),
    "After", "red", "blue", "boxplot", "none", FALSE, FALSE, ggplot2::theme_classic())
  expect_identical(as.character(ggplot2::ggplot_build(direct)$layout$panel_params[[1L]]$x$get_labels()),
                   c("Before", "After"))
})

test_that("dumbbell category axes distinguish explicit factor missing levels", {
  d <- data.frame(start = 1:4, end = 2:5,
    category = structure(c(2L, NA_integer_, 1L, 3L),
      levels = c("ordinary", NA_character_, "<NA>"), class = "factor"))
  before <- d
  p <- dumbbell_plot(d, sort_by = "none", legend_pos = "none")
  expect_identical(as.character(p$data$category), c("<NA>.1", NA, "ordinary", "<NA>"))
  segment <- ggplot2::ggplot_build(p)$data[[1L]]
  expect_length(unique(segment$y), 4L)
  expect_identical(d, before)
})

test_that("dumbbell category roles preserve endpoint values", {
  d <- data.frame(start = c(3, 1, 2), end = c(4, 2, 5), .category = "occupied")
  for (role in c("start", "end")) {
    control <- d
    control$category <- as.character(d[[role]])
    expected <- ggplot2::ggplot_build(PlotDumbbell(control, sort_by = "none",
      show_delta = TRUE, show_mean_lines = TRUE, legend_pos = "none"))$data
    actual <- ggplot2::ggplot_build(PlotDumbbell(d, y_col = role, sort_by = "none",
      show_delta = TRUE, show_mean_lines = TRUE, legend_pos = "none"))$data
    expect_equal(actual, expected)
  }
})

test_that("dumbbell zero lines use date and datetime coordinates", {
  for (origin in list(as.Date("2026-01-01"), as.POSIXct("2026-01-01", tz = "UTC"))) {
    d <- data.frame(start = origin + 1:3, end = origin + 3:5, category = letters[1:3])
    p <- PlotDumbbell(d, show_delta = TRUE, show_mean_lines = TRUE, legend_pos = "none")
    expect_no_warning(built <- ggplot2::ggplot_build(p))
    expect_identical(as.numeric(built$data[[4L]]$xintercept), 0)
    expect_equal(as.numeric(built$data[[1L]]$x), as.numeric(d$start))
  }
})

test_that("dumbbell endpoints restore cold integer64 arithmetic", {
  skip_if_not_installed("bit64")
  scratch <- withr::local_tempdir()
  input <- file.path(scratch, "input.rds")
  script <- file.path(scratch, "verify.R")
  d <- data.frame(start = bit64::as.integer64(1:3), end = bit64::as.integer64(3:5),
    category = letters[1:3])
  path <- getNamespaceInfo(asNamespace("UtilsR"), "path")
  saveRDS(list(data = d, libs = .libPaths(), path = path), input)
  writeLines(c(sprintf("payload <- readRDS(%s)", deparse(input)),
    '.libPaths(payload[["libs"]])',
    'path <- payload[["path"]]',
    'if (file.exists(file.path(path, "Meta", "package.rds"))) {',
    '  library("UtilsR", lib.loc = dirname(path))',
    '} else {',
    '  pkgload::load_all(path, quiet = TRUE)',
    '}',
    'stopifnot(!("bit64" %in% loadedNamespaces()))',
    'p <- UtilsR::PlotDumbbell(payload[["data"]], sort_by = "none", legend_pos = "none")',
    'stopifnot("bit64" %in% loadedNamespaces(), identical(as.character(p[["data"]][[".delta"]]), rep("2", 3)))',
    'built <- ggplot2::ggplot_build(p)[["data"]][[1L]]',
    'stopifnot(all(built[["x"]] == 1:3), all(built[["xend"]] == 3:5))',
    'cat("COLD_DUMBBELL_OK\n")'), script)
  output <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"),
    c("--vanilla", shQuote(script)), stdout = TRUE, stderr = TRUE))
  expect_null(attr(output, "status"), info = paste(output, collapse = "\n"))
  expect_true("COLD_DUMBBELL_OK" %in% output)
})

test_that("dumbbell integer64 differences survive arithmetic overflow", {
  skip_if_not_installed("bit64")
  fn <- PlotDumbbell
  env <- new.env(parent = environment(fn))
  env$print <- function(x, ...) invisible(x)
  environment(fn) <- env
  d <- data.frame(start = bit64::as.integer64(c("9223372036854775807", "-9223372036854775807", "1", NA)),
    end = bit64::as.integer64(c("-9223372036854775807", "9223372036854775807", "4", "0")),
    category = letters[1:4])
  expect_no_warning(p <- fn(d, sort_by = "none", show_delta = TRUE, legend_pos = "none"))
  expect_identical(p$data$.delta, c(-2^64, 2^64, 3, NA_real_))
  expect_identical(p$data$start, d$start)
  regular <- fn(d[3:4, ], sort_by = "none", legend_pos = "none")
  expect_identical(regular$data$.delta, bit64::as.integer64(c("3", NA)))
})

test_that("integer64 dumbbell mean lines preserve fractions and cancellation", {
  skip_if_not_installed("bit64")
  fn <- PlotDumbbell
  env <- new.env(parent = environment(fn))
  env$print <- function(x, ...) invisible(x)
  environment(fn) <- env
  d <- data.frame(start = bit64::as.integer64(c("9223372036854775807", "-9223372036854775806")),
    end = bit64::as.integer64(c("2", "3")), category = c("a", "b"))
  p <- fn(d, sort_by = "none", show_zero_line = FALSE,
    show_mean_lines = TRUE, legend_pos = "none")
  expect_identical(p$layers[[4L]]$data$xintercept, 0.5)
  expect_identical(p$layers[[5L]]$data$xintercept, 2.5)
  expect_identical(p$data$start, d$start)
})

test_that("automatic dumbbell insets test exact integer64 paired differences", {
  skip_if_not_installed("bit64")
  offsets <- bit64::as.integer64(c("0", "9007199254740992"))
  differences <- c(1, 2, 3, 7, -5)
  expected <- stats::t.test(differences, numeric(length(differences)), paired = TRUE)$p.value
  for (i in seq_along(offsets)) {
    d <- data.frame(start = offsets[i] + bit64::as.integer64(1:5))
    d$end <- d$start + bit64::as.integer64(differences)
    expect_no_warning(inset <- .build_dumbbell_inset(d, "start", "end",
      "Start", "End", "blue", "red", "boxplot", "t.test", FALSE, FALSE,
      ggplot2::theme_classic()))
    label <- ggplot2::ggplot_build(inset)$data[[3L]]$label
    expect_identical(label, sprintf("p = %.3f", expected))
    expect_type(inset$data$.value, "double")
  }
})

test_that("dumbbell Date and datetime endpoints share one scale", {
  date <- as.Date("2026-01-01") + 1:4
  seconds <- c(30, 60, 90, 120)
  when <- as.POSIXct(date) + seconds
  d <- data.frame(date = date, instant = when)
  for (start in c("date", "instant")) {
    end <- setdiff(names(d), start)
    expect_no_warning(p <- PlotDumbbell(d, x_col = start, xend_col = end, y_col = "date",
      sort_by = "none", show_delta = TRUE, show_mean_lines = TRUE, legend_pos = "none"))
    expect_equal(as.numeric(p$data$.delta, units = "secs"), if (start == "date") seconds else -seconds)
    coords <- ggplot2::ggplot_build(p)$data[[1L]]
    expect_equal(coords$x, if (start == "date") as.numeric(as.POSIXct(date)) else as.numeric(when))
    expect_identical(p$data$date, date)
  }
})

test_that("dumbbell inset methods select names independently of factor order", {
  data <- data.frame(start = 1:6, end = 1:6 + c(1, 2, 3, 4, 5, 7))
  build <- function(method, type = "boxplot") {
    .build_dumbbell_inset(data, "start", "end", "Start", "End", "blue", "red",
                          type, method, FALSE, FALSE, ggplot2::theme_minimal())
  }
  label <- function(p) ggplot2::layer_data(p, length(p$layers))$label
  choices <- c("wilcox", "t.test")
  for (method in choices) {
    expect_identical(label(build(factor(method, levels = choices))), label(build(method)))
  }
  for (bad in list(NULL, 2L, c("wilcox", "none"), NA_character_, matrix("t.test"))) {
    expect_error(build(bad), "inset_test")
  }
  expect_error(build("none", matrix("boxplot")), "inset_type")
  expect_length(build(factor("none"))$layers, 1L)
})

test_that("mixed integer64 dumbbells preserve fractional and large paired differences", {
  skip_if_not_installed("bit64")
  data <- data.frame(start = bit64::as.integer64(c("9007199254740993", "1", "2", "6")),
                     end = c(2^53, 1.5, 2.25, 8.5), category = letters[1:4])
  inset <- NULL
  build <- .build_dumbbell_inset
  testthat::local_mocked_bindings(.build_dumbbell_inset = function(...) {
    inset <<- build(...)
    inset
  }, .package = "UtilsR")
  expected <- c(-1, .5, .25, 2.5)
  label <- sprintf("p = %.3f", stats::t.test(expected, numeric(4), paired = TRUE)$p.value)
  for (start in c("start", "end")) {
    end <- if (start == "start") "end" else "start"
    sign <- if (start == "start") 1 else -1
    expect_no_warning(plot <- dumbbell_plot(data, x_col = start, xend_col = end,
      sort_by = "none", dot_guide = TRUE, show_delta = TRUE, show_mean_lines = TRUE,
      inset_plot = "auto", inset_paired_line = FALSE, inset_jitter = FALSE, legend_pos = "none"))
    main <- plot[[1L]]
    expect_equal(main$data$.delta, sign * expected)
    expect_identical(main$data$start, data$start)
    delta_layer <- Filter(function(layer) ".delta_x" %in% names(layer$data), main$layers)
    expect_length(delta_layer, 1L)
    expect_equal(delta_layer[[1L]]$data$.delta_x, pmax(suppressWarnings(as.double(data$start)), data$end))
    expect_identical(ggplot2::layer_data(inset, length(inset$layers))$label, label)
  }
})

test_that("dumbbell endpoint positions ignore incompatible value labels", {
  skip_if_not_installed("haven")
  d <- data.frame(start = haven::labelled(1:3, c(low = 1)),
    end = haven::labelled(2:4, c(medium = 2)), category = letters[1:3])
  reference <- data.frame(start = 1:3, end = 2:4, category = letters[1:3])
  actual <- dumbbell_plot(d, show_delta = TRUE, dot_guide = TRUE)
  expected <- dumbbell_plot(reference, show_delta = TRUE, dot_guide = TRUE)
  a <- suppressWarnings(ggplot2::ggplot_build(actual)$data)
  b <- ggplot2::ggplot_build(expected)$data
  expect_equal(as.double(a[[1L]]$xend), as.double(b[[1L]]$xend))
  expect_equal(as.double(tail(a, 1L)[[1L]]$x), as.double(tail(b, 1L)[[1L]]$x))
  expect_identical(actual$data$start, d$start)
})

test_that("dumbbell insets keep a label for an undefined paired t test", {
  d <- data.frame(start = 1:3, end = 2:4, category = letters[1:3])
  inset <- NULL
  original <- .build_dumbbell_inset
  local_mocked_bindings(.build_dumbbell_inset = function(...) {
    inset <<- original(...)
    inset
  })
  for (top in c(1L, 3L)) {
    expect_no_error(dumbbell_plot(d, top_n = top, inset_plot = "auto", inset_test = "t.test",
                                  inset_jitter = FALSE, legend_pos = "none"))
    text <- Filter(function(layer) "label" %in% names(layer), ggplot2::ggplot_build(inset)$data)
    expect_identical(unlist(lapply(text, `[[`, "label"), use.names = FALSE), "p = NA")
  }
})

test_that("dumbbell categories keep calendar periods with identical seconds slots", {
  skip_if_not_installed("lubridate")
  months <- lubridate::period(months = c(1L, 3L, 2L))
  d <- tibble::tibble(category = months, start = 1:3, end = 2:4)
  p <- suppressWarnings(dumbbell_plot(d, sort_by = "none", legend_pos = "none"))
  expect_identical(levels(p$data$category), as.character(months))
  expect_identical(as.character(p$data$category), as.character(months))
})

test_that("dumbbell top rows avoid reordering the complete frame", {
  d <- data.frame(start = c(4, 2, 7, 1, 5, 3), end = c(6, 3, 8, 4, 7, 5),
                  category = letters[1:6], payload = rep("unused", 6L))
  fn <- PlotDumbbell
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, i, ...) {
    if (is.data.frame(x) && !missing(i) && "payload" %in% names(x) &&
        length(i) == nrow(d)) stop("reordered the full frame")
    call <- sys.call()
    call[[1L]] <- quote(base::`[`)
    eval(call, parent.frame())
  }
  environment(fn) <- env
  for (sort in c("end", "start", "delta", "none")) {
    expected <- dumbbell_plot(d, top_n = 2, sort_by = sort, legend_pos = "none")$data
    invisible(capture.output(result <- fn(d, top_n = 2, sort_by = sort, legend_pos = "none")))
    expect_identical(result$data, expected)
  }
})

test_that("dumbbell insets preserve distinct labelled endpoint dictionaries", {
  skip_if_not_installed("haven")
  d <- data.frame(start = haven::labelled(1:3, c(low = 1)),
    end = haven::labelled(2:4, c(medium = 2)), category = letters[1:3])
  original <- .build_dumbbell_inset
  inset <- NULL
  local_mocked_bindings(.build_dumbbell_inset = function(...) {
    inset <<- original(...)
    inset
  })
  p <- dumbbell_plot(d, inset_plot = "auto", inset_test = "none",
                      inset_jitter = FALSE, legend_pos = "none")
  expect_identical(inset$data$.value, c(1:3, 2:4))
  expect_identical(p[[1L]]$data$start, d$start)
  expect_identical(p[[1L]]$data$end, d$end)
})

test_that("labelled mixed dumbbell endpoints retain integer64 differences", {
  skip_if_not_installed("bit64")
  skip_if_not_installed("haven")
  d <- data.frame(start = bit64::as.integer64(c("9007199254740993", "1", "2")),
    end = haven::labelled(c(2^53, 1.5, 2.25), c(anchor = 2^53)), category = letters[1:3])
  for (start in c("start", "end")) {
    end <- setdiff(c("start", "end"), start)
    p <- dumbbell_plot(d, x_col = start, xend_col = end, sort_by = "none",
      show_delta = TRUE, show_mean_lines = FALSE, legend_pos = "none")
    sign <- if (start == "start") 1 else -1
    expect_equal(p$data$.delta, sign * c(-1, .5, .25))
    expect_identical(p$data$end, d$end)
    expect_identical(p$data$start, d$start)
  }
})

test_that("ordinary numeric dumbbell insets assemble paired values directly", {
  d <- data.frame(start = c(1L, 2L, NA, 4L), end = c(1.5, 3, 4.5, NA))
  fn <- .build_dumbbell_inset
  env <- new.env(parent = environment(fn))
  env$rbind <- function(...) stop("bound numeric inset frames")
  environment(fn) <- env
  p <- fn(d, "start", "end", "Value", "Value", "red", "blue",
    "boxplot", "none", FALSE, FALSE, ggplot2::theme_void())
  expect_identical(p$data, data.frame(.id = rep(1:4, 2L),
    .group = factor(rep(c("Value", "Value.1"), each = 4L), levels = c("Value", "Value.1")),
    .value = c(d$start, d$end)))
})

test_that("dumbbell coordinate legends use native inside positioning", {
  d <- data.frame(start = 1:3, end = 2:4, category = letters[1:3])
  native <- ggplot2::theme
  testthat::local_mocked_bindings(theme = function(...) {
    args <- list(...)
    if (is.numeric(args[["legend.position"]])) stop("deprecated coordinates")
    native(...)
  }, .package = "ggplot2")
  for (pos in list("tr", c(.25, .75))) {
    p <- dumbbell_plot(d, legend_pos = pos)
    expected <- if (is.character(pos)) c(.85, .85) else pos
    expect_identical(p$theme$legend.position, "inside")
    expect_identical(p$theme$legend.position.inside, expected)
    expect_identical(p$theme$legend.justification, as.numeric(expected > .5))
  }
})

test_that("empty classed dumbbell insets preserve zero-row endpoint data", {
  for (x in list(as.Date(character()), as.POSIXct(character(), tz = "UTC"),
                 as.difftime(numeric(), units = "hours"))) {
    p <- .build_dumbbell_inset(data.frame(a = x, b = x), "a", "b",
      "Start", "End", "red", "blue", "boxplot", "none",
      paired_line = FALSE, jitter = FALSE, theme_obj = ggplot2::theme_void())
    expect_identical(nrow(p$data), 0L)
    expect_identical(class(p$data$.value), class(x))
    expect_length(levels(p$data$.group), 2L)
  }
})

test_that("unsorted dumbbell tails avoid a full row index", {
  d <- data.frame(start = 1:200, end = 2:201, category = letters[rep(1:25, 8)])
  fn <- PlotDumbbell
  env <- new.env(parent = environment(fn))
  env$seq_len <- function(length.out) {
    if (length.out == nrow(d)) stop("allocated every dumbbell row index")
    base::seq_len(length.out)
  }
  environment(fn) <- env
  invisible(capture.output(actual <- fn(d, top_n = 3, sort_by = "none", legend_pos = "none")))
  expect_identical(actual$data, dumbbell_plot(d, top_n = 3, sort_by = "none", legend_pos = "none")$data)
})

test_that("bounded integer dumbbell deltas do not widen endpoint vectors", {
  d <- data.frame(start = 1:120, end = 11:130, category = paste0("row", 1:120))
  expected <- suppressMessages(dumbbell_plot(d, legend_pos = "none"))
  fn <- PlotDumbbell
  env <- new.env(parent = environment(fn))
  env$as.double <- function(x, ...) {
    if (length(x) == nrow(d)) stop("widened every integer endpoint")
    base::as.double(x, ...)
  }
  environment(fn) <- env
  invisible(capture.output(actual <- fn(d, legend_pos = "none")))
  expect_identical(actual$data, expected$data)
  d$start[1L] <- -.Machine$integer.max
  d$end[1L] <- .Machine$integer.max
  d <- d[1:2, , drop = FALSE]
  invisible(capture.output(wide <- PlotDumbbell(d, sort_by = "none", legend_pos = "none")))
  expect_equal(wide$data$.delta[1L], 2 * as.double(.Machine$integer.max))
})

test_that("integer64 differences recycle scalar endpoints during precision recovery", {
  skip_if_not_installed("bit64")
  values <- bit64::as.integer64(c("9007199254740993", "9007199254740995"))
  expected <- .dumbbell_integer64_difference(values, rep(.5, 2L))
  expect_identical(.dumbbell_integer64_difference(values, .5), expected)
  extreme <- bit64::as.integer64(c("-9223372036854775807", "9223372036854775807"))
  expected <- .dumbbell_integer64_difference(extreme, rep(extreme[1L], 2L))
  expect_identical(.dumbbell_integer64_difference(extreme, extreme[1L]), expected)
  expect_identical(.dumbbell_integer64_difference(extreme[1L], extreme), -expected)
})

test_that("integer64 mean counts avoid negating the missingness vector", {
  skip_if_not_installed("bit64")
  values <- bit64::as.integer64(c("9007199254740993", "-9007199254740992", "2"))
  fn <- .mean_plot_values
  env <- new.env(parent = environment(fn))
  env[["!"]] <- function(x) {
    if (length(x) == length(values)) stop("negated the whole integer64 missingness vector")
    base::'!'(x)
  }
  environment(fn) <- env
  expect_identical(fn(values), .mean_plot_values(values))
  expect_equal(fn(c(values, bit64::NA_integer64_)), 1)
})

test_that("dumbbell guides reuse separate endpoint vectors", {
  d <- data.frame(group = letters[1:17], before = as.double(2:18), after = 6:22)
  args <- list(data = d, x_col = "before", xend_col = "after", y_col = "group",
    sort_by = "none", dot_guide = TRUE)
  expected <- suppressMessages(do.call(PlotDumbbell, args))
  fn <- PlotDumbbell
  env <- new.env(parent = environment(fn))
  env$c <- function(...) {
    parts <- list(...)
    if (length(parts) == 2L && identical(parts[[1L]], d$before) &&
        identical(parts[[2L]], d$after)) stop("joined full guide endpoints")
    base::c(...)
  }
  environment(fn) <- env
  actual <- suppressMessages(do.call(fn, args))
  expect_identical(suppressWarnings(ggplot2::ggplot_build(actual)$data[[1L]]),
    suppressWarnings(ggplot2::ggplot_build(expected)$data[[1L]]))
})

test_that("complete integer64 differences need no overflow mask", {
  skip_if_not_installed("bit64")
  x <- bit64::as.integer64(c("9007199254740993", "9007199254740995", "9007199254740994"))
  y <- bit64::as.integer64("9007199254740992")
  fn <- .dumbbell_integer64_difference
  env <- new.env(parent = environment(fn))
  env$is.na <- function(x) {
    if (identical(substitute(x), quote(difference))) stop("allocated a complete integer64 difference mask")
    base::is.na(x)
  }
  environment(fn) <- env
  expect_identical(fn(x, y), bit64::as.integer64(c(1L, 3L, 2L)))
})

test_that("dumbbell factor axes reuse their category codes in sorted row order", {
  d <- data.frame(start = 6:1, end = c(8, 9, 7, 6, 6, 2),
    category = ordered(c("B", "A", "B", NA, "A", "B"), levels = c("A", "unused", "B")))
  fn <- PlotDumbbell
  env <- new.env(parent = environment(fn))
  env$factor <- function(x, ...) {
    if (identical(substitute(x), quote(categories)) && is.factor(x))
      stop("converted full dumbbell factor categories")
    base::factor(x, ...)
  }
  environment(fn) <- env
  draw <- function(f) {
    p <- NULL
    invisible(capture.output(p <- suppressMessages(f(d))))
    p$data$category
  }
  expect_identical(draw(fn), draw(PlotDumbbell))
  expect_true(is.ordered(draw(fn)))
})

test_that("ordinary integer endpoints do not need a double representability scan", {
  skip_if_not_installed("bit64")
  x <- bit64::as.integer64(c("9007199254740993", "0", "-9007199254740993", "7"))
  y <- c(1L, NA_integer_, -1L, 6L)
  fn <- .dumbbell_integer64_difference
  environment(fn) <- list2env(list(trunc = function(x, ...) {
    if (is.integer(x)) stop("checked fractional parts of integer endpoints")
    base::trunc(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(x, y), bit64::as.integer64(c("9007199254740992", NA, "-9007199254740992", "1")))
  expect_identical(fn(y, x), -.dumbbell_integer64_difference(x, y))
})

test_that("dumbbell inset annotations use the upper numeric range endpoint", {
  d <- data.frame(a = c(1L, 8L, 3L, 7L), b = c(2L, 5L, 12L, 11L))
  draw <- function(f) f(d, "a", "b", "before", "after", "blue", "red", "boxplot",
    "t.test", FALSE, FALSE, ggplot2::theme_classic())
  fn <- .build_dumbbell_inset
  environment(fn) <- list2env(list(max = function(..., na.rm = FALSE) {
    x <- list(...)
    if (length(x) == 1L && length(x[[1L]]) == 8L)
      stop("scanned the inset values for a second endpoint maximum")
    base::max(..., na.rm = na.rm)
  }), parent = environment(fn))
  expect_identical(ggplot2::ggplot_build(draw(fn))$data,
                   ggplot2::ggplot_build(draw(.build_dumbbell_inset))$data)
})

test_that("sorted dumbbell endpoints keep identity-ranked rows without subsetting", {
  d <- data.frame(start = 1:8, end = c(2L, 3L, 4L, 7L, 7L, 9L, 12L, NA_integer_),
    category = letters[1:8], row.names = paste0("r", 1:8))
  fn <- PlotDumbbell
  environment(fn) <- list2env(list(print = function(x, ...) invisible(x),
    "[" = function(x, i, ...) {
      if (!missing(i) && is.data.frame(x) && identical(substitute(i), quote(ord)) &&
          identical(i, seq_len(nrow(x)))) stop("recopied all identity-ranked dumbbell rows")
      if (missing(i)) return(base::"["(x, , ...))
      base::"["(x, i, ...)
    }), parent = environment(fn))
  all_rows <- fn(d, sort_by = "end", sort_descending = FALSE, legend_pos = "none")
  expect_identical(rownames(all_rows[["data"]]), rownames(d))
  top <- fn(d, sort_by = "end", sort_descending = FALSE, top_n = 2L, legend_pos = "none")
  expect_identical(rownames(top[["data"]]), tail(rownames(d), 2L))
})

test_that("integer64 means keeping missing values reuse the complete sample length", {
  skip_if_not_installed("bit64")
  fn <- .mean_plot_values
  environment(fn) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(value)) && inherits(x, "integer64")) stop("recounted already checked integer64 missing values")
    base::is.na(x)
  }), parent = environment(fn))
  x <- bit64::as.integer64(c("9007199254740993", "-9007199254740992"))
  expect_identical(fn(x, na.rm = FALSE), .5)
  expect_identical(fn(c(x, bit64::NA_integer64_), na.rm = FALSE), NA_real_)
  expect_identical(fn(x[0L], na.rm = FALSE), NaN)
})

test_that("integer64 plotting means keep complete counts without an NA mask", {
  skip_if_not_installed("bit64")
  x <- bit64::as.integer64(c("9007199254740993", "-9007199254740992", "5"))
  f <- .mean_plot_values
  environment(f) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(value)) && !anyNA(x))
      stop("allocated a complete integer64 mean missing mask")
    base::is.na(x)
  }), parent = environment(f))
  expect_identical(f(x), 2)
  x[3L] <- NA
  expect_identical(f(x), .5)
  expect_identical(f(x, na.rm = FALSE), NA_real_)
})

test_that("dumbbell factor axes keep codes when the level order is already correct", {
  d <- data.frame(start = 1:6, end = 3:8,
                  category = ordered(c("A", "B", "C", "A", "B", NA)))
  fn <- PlotDumbbell
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(codes)) && identical(substitute(table), quote(observed)) &&
        identical(table, 1:3)) stop("rematched dumbbell factor codes already in order")
    base::match(x, table, ...)
  }), parent = environment(fn))
  draw <- function(f) {
    p <- NULL
    invisible(capture.output(p <- suppressMessages(f(d, sort_by = "none"))))
    p$data
  }
  expect_identical(draw(fn), draw(PlotDumbbell))
  d$category <- ordered(d$category, levels = c("C", "B", "A", "unused"))
  expect_identical(draw(fn), draw(PlotDumbbell))
})

test_that("dumbbell integer endpoints check scalar combined bounds", {
  d <- data.frame(start = 1:4, end = c(8L, 4L, 3L, 9L), category = letters[1:4])
  fn <- PlotDumbbell
  environment(fn) <- list2env(list(range = function(...) {
    args <- as.list(substitute(list(...)))[-1L]
    if (identical(args, list(quote(start_values), quote(end_values), na.rm = TRUE)))
      stop("combined complete integer endpoint columns")
    base::range(...)
  }), parent = environment(fn))
  draw <- function(f) {
    p <- NULL
    invisible(capture.output(p <- suppressMessages(f(d, sort_by = "none"))))
    p$data
  }
  expect_identical(draw(fn), draw(PlotDumbbell))
  d$start[1L] <- 2100000000L
  d$end[1L] <- -2100000000L
  d$end[2L] <- NA_integer_
  expect_identical(suppressWarnings(draw(fn)), suppressWarnings(draw(PlotDumbbell)))
})

test_that("integer64 difference recovery visits only missing results", {
  skip_if_not_installed("bit64")
  x <- bit64::as.integer64(c("9223372036854775807", NA, rep("10", 80L)))
  y <- bit64::as.integer64(c("-9223372036854775807", "4", rep("1", 80L)))
  fn <- .dumbbell_integer64_difference
  environment(fn) <- list2env(list(is.na = function(x) {
    if ((identical(substitute(x), quote(x)) || identical(substitute(x), quote(y))) &&
        length(x) == 82L) stop("scanned entire endpoints for missing differences")
    base::is.na(x)
  }), parent = environment(fn))
  expect_identical(fn(x, y), .dumbbell_integer64_difference(x, y))
  x[1L] <- y[1L]
  expect_identical(fn(x, y), .dumbbell_integer64_difference(x, y))
})

test_that("dumbbell factor axis reuses its observed level dictionary", {
  d <- data.frame(g = ordered(c("a", "b", "c")), x = c(1, 3, 5), y = c(2, 3, 7))
  fn <- PlotDumbbell
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(levels(categories))) &&
        identical(substitute(i), quote(observed))) stop("gathered an already ordered dumbbell factor dictionary")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(fn))
  run <- function(f) f(d, "x", "y", "g", sort_by = "none")$data
  expect_identical(run(fn), run(PlotDumbbell))
})

test_that("integer64 mean returns before decomposing all missing values", {
  skip_if_not_installed("bit64")
  fn <- .mean_plot_values
  environment(fn) <- list2env(list(`%/%` = function(...) {
    stop("decomposed all-missing integer64 values into limbs")
  }), parent = environment(fn))
  expect_identical(fn(bit64::as.integer64(rep(NA_character_, 32L))), NaN)
  expect_identical(fn(bit64::integer64()), NaN)
  expect_identical(fn(bit64::as.integer64(NA_character_), na.rm = FALSE), NA_real_)
  expect_identical(.mean_plot_values(bit64::as.integer64(c(1L, 2L, NA_integer_))), 1.5)
})

test_that("integer64 means convert only the limb totals on ordinary vectors", {
  skip_if_not_installed("bit64")
  x <- bit64::as.integer64(rep(c("9223372036854775807", "-9223372036854775807", "5", "1", NA), 36L))
  fn <- .mean_plot_values
  environment(fn) <- list2env(list(as.double = function(x, ...) {
    if (inherits(x, "integer64") && length(x) > 1L)
      stop("converted a complete integer64 mean limb to double")
    base::as.double(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(x), .mean_plot_values(x))
  expect_identical(fn(x), 1.5)
  expect_identical(fn(x, na.rm = FALSE), NA_real_)
})

test_that("complete integral double endpoints avoid mixed range flags", {
  skip_if_not_installed("bit64")
  x <- bit64::as.integer64(c("9007199254740993", "9007199254740995", "4"))
  y <- c(9007199254740992, 9007199254740994, 3)
  f <- .dumbbell_integer64_difference
  environment(f) <- list2env(list(abs = function(x) {
    if (identical(x, y)) stop("built absolute flags for complete integral endpoints")
    base::abs(x)
  }), parent = environment(f))
  expect_identical(f(x, y), bit64::as.integer64(rep(1, 3)))
  expect_identical(f(x, c(NA_real_, y[2:3])), bit64::as.integer64(c(NA, 1, 1)))
})

test_that("single ordinary integer64 means use one direct conversion", {
  fn <- .mean_plot_values
  environment(fn) <- list2env(list("%/%" = function(e1, e2) {
    if (inherits(e1, "integer64") && length(e1) == 1L) stop("unnecessary %/% in .mean_plot_values")
    base::`%/%`(e1, e2)
  }), parent = environment(fn))
  x <- bit64::as.integer64("9007199254740993")
  expect_identical(fn(x), 9007199254740992)
  expect_identical(fn(-x), -9007199254740992)
  expect_identical(fn(c(x, NA)), .mean_plot_values(c(x, NA)))
  expect_identical(fn(bit64::NA_integer64_), NaN)
})

test_that("wide integer endpoints use scalar checks for representable deltas", {
  fn <- PlotDumbbell
  environment(fn) <- list2env(list("abs" = function(x) {
    if (identical(substitute(x), quote(delta_values))) stop("unexpected abs in PlotDumbbell")
    base::abs(x)
  }), parent = environment(fn))
  d <- data.frame(g = c("a", "b", "c"), x = c(2000000000L, -2000000000L, NA_integer_),
    y = c(1999999998L, -2000000001L, 3L))
  delta <- function(f, d) suppressWarnings(f(d, "x", "y", "g", sort_by = "none"))$data$.delta
  expect_identical(delta(fn, d), c(-2L, -1L, NA_integer_))
  d$y[1L] <- -1900000000L
  expect_equal(delta(fn, d), c(-3900000000, -1, NA_real_))
})

test_that("dumbbell guides reach the observed endpoint of incomplete pairs", {
  d <- data.frame(start = c(1, NA, 4, NA), end = c(3, 2, NA, NA),
                  category = letters[1:4])
  p <- suppressWarnings(dumbbell_plot(d, sort_by = "none", dot_guide = TRUE,
                                     show_delta = TRUE))
  guides <- ggplot2::layer_data(p, 1L)
  expect_identical(as.numeric(guides$xend), c(3, 2, 4, NA_real_))
  expect_identical(p$data$.delta, c(2, NA_real_, NA_real_, NA_real_))
})

test_that("dumbbells reject endpoint quantities with incomparable units", {
  d <- data.frame(category = letters[1:3], amount = 1:3,
                  date = as.Date("2026-01-01") + 1:3,
                  span = as.difftime(1:3, units = "hours"))
  for (pair in list(c("amount", "date"), c("date", "amount"), c("amount", "span"),
                    c("span", "amount"), c("date", "span"), c("span", "date"))) {
    expect_error(PlotDumbbell(d, x_col = pair[1L], xend_col = pair[2L]),
                 "Both dumbbell endpoints must use comparable units", fixed = TRUE)
  }
})

test_that("dumbbell inset brackets use only finite endpoint coordinates", {
  build <- function(d) .build_dumbbell_inset(d, "start", "end", "Start", "End",
    "blue", "red", "boxplot", "t.test", FALSE, FALSE, ggplot2::theme_classic())
  empty <- data.frame(start = rep(NA_real_, 3L), end = rep(NA_real_, 3L))
  expect_no_warning(p <- build(empty))
  expect_length(p$layers, 1L)
  d <- data.frame(start = c(1, 3, 4, Inf), end = c(2, 3, 7, -Inf))
  p <- build(d)
  expect_length(p$layers, 3L)
  expect_equal(p$layers[[2L]]$data$y, 7 + (7 - 1) * 0.05)
})

test_that("Retain unit precision in the cancellation of long integer64 means", {
  skip_if_not_installed("bit64")
  n <- 2^21
  pair <- bit64::as.integer64(c("4294967295", "-4294967296"))
  value <- c(rep(pair, n), bit64::as.integer64(n + 1))
  expected <- 1 / (2 * n + 1)
  expect_identical(.mean_plot_values(value), expected)
  expect_identical(.mean_plot_values(-value), -expected)
})

test_that("Keep preordered ascending dumbbell rows with a row cap", {
  fn <- PlotDumbbell
  environment(fn) <- list2env(list(order = function(..., decreasing = FALSE) {
    if (identical(substitute(list(...)), quote(list(sort_vals))))
      stop("ordered an already ascending dumbbell endpoint")
    base::order(..., decreasing = decreasing)
  }), parent = environment(fn))
  d <- data.frame(category = letters[1:6], start = 1:6, end = c(2, 2, 3, 4, 6, 6))
  actual <- fn(d, sort_by = "end", sort_descending = FALSE, top_n = 3L)
  expect_identical(as.character(actual$data$category), letters[4:6])
})

test_that("Reuse an already descending ordinary endpoint order", {
  d <- data.frame(category = sprintf("item%04d", 1:2000),
    start = seq_len(2000L), end = rep(seq(1000, 1), each = 2L))
  f <- PlotDumbbell
  environment(f) <- list2env(list(order = function(..., decreasing = FALSE) {
    if (identical(substitute(list(...)), quote(list(sort_vals))))
      stop("ordered an existing descending dumbbell endpoint")
    base::order(..., decreasing = decreasing)
  }), parent = environment(f))
  actual <- f(d, sort_by = "end", sort_descending = TRUE, top_n = 7L)
  expect_identical(as.character(actual$data$category), tail(d$category, 7L))
})

test_that("Integer64 plotting means sum small measurements directly", {
  skip_if_not_installed("bit64")
  average <- .mean_plot_values
  environment(average) <- list2env(list("%/%" = function(e1, e2) {
    if (length(e1) > 32L) stop("decomposed small integer64 means into limb vectors")
    base::`%/%`(e1, e2)
  }), parent = environment(average))
  raw <- rep(c(-2000000L, 2000002L, NA_integer_, 5L), 2500L)
  expect_identical(average(bit64::as.integer64(raw)), mean(raw, na.rm = TRUE))
  expect_identical(average(bit64::as.integer64(raw), na.rm = FALSE), NA_real_)
})

test_that("One-row dumbbell selection skips sorting while preserving ties", {
  n <- 4096L
  d <- data.frame(start = seq_len(n), end = rep(c(3, 6, 4), length.out = n),
                  category = paste0("i", seq_len(n)))
  f <- PlotDumbbell
  environment(f) <- list2env(list(order = function(x, ...) {
    if (length(x) == n) stop("sorted all endpoints for one dumbbell")
    base::order(x, ...)
  }), parent = environment(f))
  for (desc in c(FALSE, TRUE)) {
    at <- utils::tail(order(d$end, decreasing = desc), 1L)
    out <- f(d, sort_descending = desc, top_n = 1L)
    expect_identical(as.character(out$data$category), d$category[at])
  }
})

test_that("Plain integer64 inset endpoints concatenate without binding frames", {
  skip_if_not_installed("bit64")
  raw <- bit64::as.integer64(c("9007199254740997", "9007199254740999", NA_character_))
  d <- data.frame(x = rep(raw, 600L), y = rep(raw + 2L, 600L))
  fn <- .build_dumbbell_inset
  environment(fn) <- list2env(list(rbind = function(...) stop("bound integer64 inset coordinate frames")),
                             parent = environment(fn))
  show <- function(f) f(d, "x", "y", "start", "end", "red", "blue", "boxplot",
                        "none", TRUE, FALSE, ggplot2::theme_void())$data
  expect_identical(show(fn), show(.build_dumbbell_inset))
  expect_equal(nrow(show(fn)), 2L * nrow(d))
})

test_that("Paired integer64 insets reuse the main plot differences", {
  skip_if_not_installed("bit64")
  start <- bit64::as.integer64("2305843") + bit64::as.integer64(0:5)
  end <- start + bit64::as.integer64(c(1L, -1L, 2L, 4L, 0L, 3L))
  d <- data.frame(x = start, y = end, name = letters[1:6])
  difference <- .dumbbell_integer64_difference
  calls <- 0L
  f <- function(a, b) {
    calls <<- calls + 1L
    if (calls > 1L) stop("recomputed exact integer64 inset differences")
    difference(a, b)
  }
  local_mocked_bindings(.dumbbell_integer64_difference = f,
                        .save_sized = function(p, ...) p, .package = "UtilsR")
  expect_no_error(PlotDumbbell(d, x_col = "x", xend_col = "y", y_col = "name",
                              inset_plot = "auto", inset_test = "t.test"))
  expect_identical(calls, 1L)
})

test_that("Paired date inset data retains the native endpoint classes", {
  date <- as.Date("2024-01-01") + 1:8
  stamp <- as.POSIXct(date, tz = "UTC")
  intervals <- as.difftime(1:8, units = "days")
  f <- .build_dumbbell_inset
  environment(f) <- list2env(list(rbind = function(...) stop("bound separate native date endpoint frames")),
                             parent = environment(f))
  run <- function(fn, start, end) fn(data.frame(start, end), "start", "end", "a", "b",
    "red", "blue", "boxplot", "none", FALSE, FALSE, ggplot2::theme_minimal())$data
  for (start in list(date, stamp, intervals)) {
    end <- rev(start)
    expect_identical(run(f, start, end), run(.build_dumbbell_inset, start, end))
  }
})

test_that("Single dumbbell selection preserves integer64 ties in both directions", {
  skip_if_not_installed("bit64")
  n <- 3072L
  end <- rep(bit64::as.integer64(c("9007199254740992", "9007199254740993", "9007199254740994")), n / 3L)
  d <- data.frame(start = end - 1L, end = end, category = as.character(seq_len(n)))
  fn <- PlotDumbbell
  environment(fn) <- list2env(list(order = function(x, ...) {
    if (inherits(x, "integer64") && length(x) == n) stop("sorted all exact dumbbell endpoints")
    base::order(x, ...)
  }), parent = environment(fn))
  for (desc in c(FALSE, TRUE)) {
    expected <- suppressWarnings(PlotDumbbell(d, sort_descending = desc, top_n = 1L))$data
    actual <- suppressWarnings(fn(d, sort_descending = desc, top_n = 1L))$data
    expect_identical(actual, expected)
    want <- if (desc) n - 2L else n
    expect_identical(as.character(actual$category), d$category[want])
  }
})

test_that("One native-time dumbbell row preserves the last tied endpoint", {
  n <- 1080L
  v <- rep(c(3, 7, 4), n / 3L)
  f <- PlotDumbbell
  environment(f) <- list2env(list(order = function(x, ...) {
    if (inherits(x, c("Date", "POSIXct", "difftime")) && length(x) == n)
      stop("sorted all native time endpoints for one dumbbell")
    base::order(x, ...)
  }), parent = environment(f))
  for (end in list(as.Date("2024-01-01") + v,
                   as.POSIXct("2024-01-01", tz = "UTC") + v,
                   as.difftime(v, units = "hours"))) {
    start <- if (inherits(end, "difftime")) end - as.difftime(1, units = "hours") else end - 1
    d <- data.frame(category = paste0("row", seq_len(n)), start, end)
    for (desc in c(FALSE, TRUE)) {
      draw <- function(fn) fn(d, top_n = 1L, sort_descending = desc)$data
      expect_identical(draw(f), draw(PlotDumbbell))
    }
  }
})

test_that("Shared dumbbell endpoints draw both existing mean guides", {
  d <- data.frame(endpoint = 1:12, category = letters[1:12])
  f <- PlotDumbbell
  calls <- 0L
  environment(f) <- list2env(list(.mean_plot_values = function(x, ...) {
    calls <<- calls + 1L
    if (calls > 1L) stop("recomputed the same dumbbell endpoint mean")
    .mean_plot_values(x, ...)
  }), parent = environment(f))
  draw <- function(fn) fn(d, x_col = "endpoint", xend_col = "endpoint", show_mean = TRUE)
  lines <- function(p) lapply(Filter(function(l) inherits(l$geom, "GeomVline"), p$layers),
                            function(l) l$data)
  expect_identical(lines(draw(f)), lines(draw(PlotDumbbell)))
  expect_identical(calls, 1L)
})

test_that("Ordered sparse dumbbell factors keep their existing row and category order", {
  n <- 1100L
  category <- structure(seq.int(2L, 2L * n, by = 2L), levels = sprintf("c%04d", seq_len(2L * n)),
                        class = c("ordered", "factor"))
  d <- data.frame(category = category, start = seq_len(n) / 3, end = seq_len(n) / 2)
  f <- PlotDumbbell
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(codes)) && length(x) == n)
      stop("deduplicated already distinct sparse dumbbell categories")
    base::unique(x, ...)
  }), parent = environment(f))
  run <- function(fn) suppressMessages(fn(d, sort_by = "none", legend_pos = "none"))$data
  expect_identical(run(f), run(PlotDumbbell))
  expect_identical(levels(run(f)$category), as.character(category))
})

test_that("Capped reverse-ordered dumbbells read only requested row positions", {
  d <- data.frame(start = seq_len(1600L), end = seq_len(1600L) + 0.25,
                  category = paste0("c", seq_len(1600L)))
  f <- PlotDumbbell
  environment(f) <- list2env(list(order = function(..., decreasing = FALSE) {
    args <- as.list(substitute(list(...)))[-1L]
    if (length(args) && identical(args[[1L]], quote(sort_vals))) stop("sorted reverse numeric endpoints")
    base::order(..., decreasing = decreasing)
  }), parent = environment(f))
  for (desc in c(TRUE, FALSE)) {
    fixture <- if (desc) d else d[nrow(d):1L, , drop = FALSE]
    draw <- function(fn) fn(fixture, sort_by = "end", sort_descending = desc, top_n = 3L,
                            legend_pos = "none")$data
    expect_identical(draw(f), draw(PlotDumbbell))
  }
})

test_that("Long sparse dumbbell factors keep just their observed category", {
  n <- 1400L
  d <- data.frame(start = seq_len(n), end = seq_len(n) + 0.5,
                  category = ordered(rep.int("Shown", n), c("Unused", "Shown")))
  f <- PlotDumbbell
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(codes)) && length(x) == n && length(table) == 1L)
      stop("matched a uniform dumbbell category")
    base::match(x, table, ...)
  }), parent = environment(f))
  run <- function(fn) suppressWarnings(fn(d, sort_by = "none", legend_pos = "none"))$data
  expect_identical(run(f), run(PlotDumbbell))
  expect_identical(levels(run(f)$category), "Shown")
})

test_that("Identical numeric endpoint selectors reuse the delta label position", {
  d <- data.frame(t = c(-3, 2, 7), category = letters[1:3])
  f <- PlotDumbbell
  environment(f) <- list2env(list(.dumbbell_endpoint_max = function(...) {
    stop("compared identical dumbbell endpoint coordinates")
  }), parent = environment(f))
  draw <- function(fn) {
    p <- fn(d, x_col = "t", xend_col = "t", sort_by = "none", show_delta = TRUE, legend_pos = "none")
    labels <- Filter(function(layer) inherits(layer$geom, "GeomText"), p$layers)
    labels[[1L]]$data
  }
  expect_identical(draw(f), draw(PlotDumbbell))
})

test_that("One numeric dumbbell finds its last tied extreme in the nearby tail", {
  n <- 1536L
  d <- data.frame(category = paste0("row", seq_len(n)), start = rep.int(0, n),
                  end = rep(c(1, 5, 2), length.out = n))
  f <- PlotDumbbell
  environment(f) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(sort_vals == extreme))) stop("made a full dumbbell tie mask")
    base::which(x, ...)
  }), parent = environment(f))
  for (descending in c(FALSE, TRUE)) {
    selected <- f(d, top_n = 1L, sort_descending = descending)$data
    expect_identical(as.character(selected$category), d$category[n - if (descending) 2L else 1L])
  }
})

test_that("Integer64 dumbbell scalar recycling preserves exact and overflowing results", {
  skip_if_not_installed("bit64")
  x <- bit64::as.integer64("9007199254740994")
  y <- bit64::as.integer64("9007199254740000") + bit64::as.integer64(seq_len(1530L))
  f <- .dumbbell_integer64_difference
  environment(f) <- list2env(list(rep_len = function(x, length.out) {
    if (inherits(x, "integer64") && length.out > 1000L) stop("expanded a scalar before native integer64 subtraction")
    base::rep_len(x, length.out)
  }), parent = environment(f))
  expect_identical(f(x, y), .dumbbell_integer64_difference(x, y))
  expect_identical(f(y, x), .dumbbell_integer64_difference(y, x))
  expect_equal(as.numeric(f(x, c(1.25, 9007199254740992))), c(suppressWarnings(as.double(x)) - 1.25, 2))
  large <- bit64::as.integer64(c("9223372036854775807", "6"))
  expect_equal(f(large, bit64::as.integer64(-2)), c(2^63, 8))
})

test_that("Descending sparse dumbbell factors reuse their distinct row positions", {
  n <- 1550L
  codes <- seq.int(2L * n, 2L, by = -2L)
  labels <- sprintf("c%04d", seq_len(2L * n))
  d <- data.frame(category = structure(codes, levels = labels, class = c("ordered", "factor")),
                  start = seq_len(n) / 4, end = seq_len(n) / 3)
  f <- PlotDumbbell
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(codes)) && length(x) == n)
      stop("deduplicated strictly decreasing dumbbell categories")
    base::unique(x, ...)
  }), parent = environment(f))
  axis <- suppressMessages(f(d, sort_by = "none", legend_pos = "none"))$data[["category"]]
  expect_identical(axis, structure(seq_len(n), levels = labels[codes], class = c("ordered", "factor")))
})

test_that("Descending constant dumbbell scores retain stable tail selection", {
  n <- 1800L
  d <- data.frame(start = seq_len(n), end = 2000, category = paste0("c", seq_len(n)))
  f <- PlotDumbbell
  environment(f) <- list2env(list(order = function(...) {
    args <- as.list(substitute(list(...)))[-1L]
    if (length(args) && identical(args[[1L]], quote(sort_vals))) stop("sorted tied dumbbell endpoints")
    base::order(...)
  }), parent = environment(f))
  run <- function(fn) fn(d, sort_by = "end", top_n = 4L, sort_descending = TRUE,
                         legend_pos = "none")$data
  expect_identical(run(f), run(PlotDumbbell))
  expect_identical(as.character(run(f)$category), utils::tail(d$category, 4L))
})

test_that("Constant observed integer64 values keep their exact mean beside missing entries", {
  skip_if_not_installed("bit64")
  x <- bit64::as.integer64(rep(c(NA_integer_, 293L, 293L, 293L), 1500L))
  f <- .mean_plot_values
  environment(f) <- list2env(list(sum = function(x, ...) {
    if (inherits(x, "integer64") && length(x) >= 1024L) stop("summed repeated integer64 observations")
    base::sum(x, ...)
  }), parent = environment(f))
  expect_identical(f(x), 293)
  expect_identical(f(x, na.rm = FALSE), NA_real_)
  x[5L] <- bit64::as.integer64(42)
  expect_identical(.mean_plot_values(x), mean(as.double(x), na.rm = TRUE))
})

test_that("Integer64 scalar differences preserve overflow and missing positions without expansion", {
  skip_if_not_installed("bit64")
  x <- bit64::as.integer64(c("9223372036854775807", NA, rep("3", 1600L)))
  y <- bit64::as.integer64(-2)
  expected <- list(.dumbbell_integer64_difference(x, y), .dumbbell_integer64_difference(y, x))
  f <- .dumbbell_integer64_difference
  environment(f) <- list2env(list(rep_len = function(x, length.out) {
    if (inherits(x, "integer64")) stop("expanded an integer64 scalar during overflow recovery")
    base::rep_len(x, length.out)
  }), parent = environment(f))
  expect_identical(list(f(x, y), f(y, x)), expected)
  expect_identical(f(x, y)[1:3], c(2^63, NA_real_, 5))
  expect_identical(f(x[-1L], y), bit64::as.integer64(c(NA, rep(5L, 1600L))))
})

test_that("Repeated ordered dumbbell axis categories keep their display order", {
  n <- 1500L
  d <- data.frame(start = seq_len(n) / n, end = seq_len(n) / n + .35,
                  category = ordered(rep(c("c", "b", "a"), each = n / 3L),
                                     levels = c("unused", "a", "b", "c")))
  f <- PlotDumbbell
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(codes)) && length(x) == n)
      stop("hashed consecutive repeated dumbbell categories")
    base::unique(x, ...)
  }), parent = environment(f))
  run <- function(fn) fn(d, sort_by = "none", legend_pos = "none")$data
  expect_identical(run(f), run(PlotDumbbell))
  expect_identical(levels(run(f)$category), c("c", "b", "a"))
})

test_that("Dumbbell opposite ordered ties retain the stable final rows", {
  ends <- rep(c(1, 2, 3, Inf), c(13L, 500L, 340L, 1200L))
  d <- data.frame(category = paste0("c", seq_along(ends)), start = 0, end = ends)
  fn <- PlotDumbbell
  environment(fn) <- list2env(list(order = function(...) {
    args <- as.list(substitute(list(...)))[-1L]
    if (length(args) && identical(args[[1L]], quote(sort_vals))) stop("sorted opposite ordered dumbbell ties")
    base::order(...)
  }), parent = environment(fn))
  d <- d[is.finite(d$end), ]
  d <- rbind(d, transform(d[rep(nrow(d), 404L), ], end = 4, category = paste0("last", seq_len(404L))))
  for (dec in c(TRUE, FALSE)) {
    input <- if (dec) d else d[rev(seq_len(nrow(d))), ]
    expected <- tail(order(input$end, decreasing = dec), 21L)
    p <- fn(input, sort_by = "end", top_n = 21L, sort_descending = dec, legend_pos = "none")
    expect_identical(as.character(p$data[["category"]]), input$category[expected])
  }
})

test_that("Sorted calendar dumbbells keep their selected endpoints directly", {
  n <- 1200L
  input <- list(as.Date("2025-01-01") + rep(seq_len(n / 2L), each = 2L),
                as.POSIXct("2024-01-01", tz = "Australia/Perth") + seq_len(n) * 60)
  f <- PlotDumbbell
  environment(f) <- list2env(list(order = function(...) {
    args <- as.list(substitute(list(...)))[-1L]
    if (length(args) && identical(args[[1L]], quote(sort_vals)))
      stop("ordered already sorted calendar endpoints")
    base::order(...)
  }), parent = environment(f))
  run <- function(fn, x) fn(data.frame(label = paste0("label", seq_len(n)), start = x, end = x + 1),
                            "start", "end", "label", sort_by = "end", sort_descending = FALSE,
                            top_n = 8L)$data
  for (x in input) expect_identical(run(f, x), run(PlotDumbbell, x))
})

test_that("Dumbbell hms end points align with ordinary starting duration units", {
  skip_if_not_installed("hms")
  d <- data.frame(x = as.difftime(c(1, 2, 4), units = "mins"),
                  end = hms::hms(seconds = c(120, 180, 180)),
                  label = letters[1:3])
  p <- PlotDumbbell(d, x_col = "x", xend_col = "end", y_col = "label", sort_by = "none")
  segment <- ggplot2::ggplot_build(p)$data[[1L]]
  expect_equal(as.numeric(segment$x), c(1, 2, 4))
  expect_equal(as.numeric(segment$xend), c(2, 3, 3))
  expect_identical(p$data$end, d$end)
})

test_that("Finite overflowing dumbbell differences retain their true ranking", {
  d <- data.frame(label = c("largest", "next", "negative", "true-infinite", "missing", "second-negative"),
                  start = c(-1.7e308, -1.4e308, 1.7e308, 0, NA, 1.25e308),
                  end = c(1.5e308, 1.6e308, -1.5e308, Inf, 1, -1.55e308))
  draw <- PlotDumbbell
  environment(draw) <- list2env(list(print = invisible), parent = environment(draw))
  reference <- d$end / 2 - d$start / 2
  for (desc in c(FALSE, TRUE)) {
    expected <- order(reference, decreasing = desc)
    for (cap in c(2L, 4L, 6L)) {
      p <- draw(d, "start", "end", "label", sort_by = "delta",
                        sort_descending = desc, top_n = cap, show_delta = FALSE, dot_guide = FALSE)
      expect_identical(as.character(p$data$label), d$label[tail(expected, cap)])
    }
  }
})

test_that("Wide integer64 corrections respect recycled endpoint rows", {
  skip_if_not_installed("bit64")
  make <- bit64::as.integer64
  for (pair in list(
    list(x = make(c("9007199254740993", "9007199254740995")),
         y = c(0.5, 1.5, 6.25, 4.5)),
    list(x = make(c("9223372036854775807", "9223372036854775805")),
         y = make(c("-3", "-4", "-5", "-6"))),
    list(x = make(c("9223372036854775807", "9223372036854775805",
                    "9223372036854775806", "9223372036854775705")),
         y = make(c("-3", "-4")))
  )) {
    n <- max(lengths(pair))
    want <- .dumbbell_integer64_difference(rep(pair$x, length.out = n), rep(pair$y, length.out = n))
    expect_true(identical(.dumbbell_integer64_difference(pair$x, pair$y), want, num.eq = FALSE))
  }
})

test_that("Overflowing integer64 dumbbell differences keep exact rank and ties", {
  skip_if_not_installed("bit64")
  make <- bit64::as.integer64
  d <- data.frame(
    label = c("below limit", "limit", "largest", "above limit", "tied largest"),
    start = make(c("0", "0", "-2", "-2", "-3")),
    end = make(c("9223372036854775806", "9223372036854775807", "9223372036854775807",
                 "9223372036854775806", "9223372036854775806"))
  )
  draw <- PlotDumbbell
  environment(draw) <- list2env(list(print = invisible), parent = environment(draw))
  ascending <- c(1L, 2L, 4L, 3L, 5L)
  descending <- c(3L, 5L, 4L, 2L, 1L)
  for (reverse in c(FALSE, TRUE)) {
    ordered <- if (reverse) descending else ascending
    for (cap in c(2L, 5L)) {
      p <- draw(d, "start", "end", "label", sort_by = "delta", sort_descending = reverse, top_n = cap)
      expect_identical(as.character(p$data$label), d$label[tail(ordered, cap)])
    }
  }
})

test_that("Mixed integer64 dumbbell deltas rank beyond double precision", {
  skip_if_not_installed("bit64")
  d <- data.frame(label = c("larger", "smaller"), a = c(-1L, -1L),
                  b = bit64::as.integer64(c("9223372036854775807", "9223372036854775806")))
  p <- suppressWarnings(PlotDumbbell(d, "a", "b", "label", sort_by = "delta", top_n = 1L))
  expect_identical(as.character(p$data$label), "larger")
  reversed <- suppressWarnings(PlotDumbbell(d, "b", "a", "label", sort_by = "delta",
                                             sort_descending = TRUE, top_n = 1L))
  expect_identical(as.character(reversed$data$label), "larger")
})

test_that("Dumbbells with the same finite endpoint reuse exact zero differences", {
  d <- data.frame(x = seq_len(1200L), label = paste0("row", seq_len(1200L)))
  expected <- PlotDumbbell(d, "x", "x", "label")
  f <- PlotDumbbell
  environment(f) <- list2env(list("-" = function(e1, e2) {
    if (identical(substitute(e1), quote(end_values)) && identical(substitute(e2), quote(start_values)))
      stop("subtracted a complete dumbbell endpoint from itself")
    if (missing(e2)) base::`-`(e1) else base::`-`(e1, e2)
  }), parent = environment(f))
  actual <- f(d, "x", "x", "label")
  expect_identical(actual$data, expected$data)
  expect_identical(actual$data$.delta, integer(nrow(d)))
})

test_that("Fully finite dumbbell inset endpoints need no paired row mask", {
  data <- data.frame(a = seq_len(64L), b = seq_len(64L) + rep(c(2, 3), 32L))
  f <- .build_dumbbell_inset
  environment(f) <- list2env(list(is.finite = function(x) {
    if (identical(substitute(x), quote(test_x)) && length(x) == nrow(data))
      stop("masked finite dumbbell test pairs")
    base::is.finite(x)
  }), parent = environment(f))
  draw <- function(fn) fn(data, "a", "b", "Start", "End", "red", "blue",
                          "boxplot", "t.test", FALSE, FALSE, ggplot2::theme_test())
  expect_identical(ggplot2::ggplot_build(draw(f))$data,
                   ggplot2::ggplot_build(draw(.build_dumbbell_inset))$data)
})

test_that("Decreasing calendar dumbbell endpoints keep stable incoming order", {
  time <- as.Date("2025-01-01") + rep(600:1, each = 2L)
  data <- data.frame(start = time - 2, end = time, category = paste0("row", seq_along(time)))
  expected <- PlotDumbbell(data, sort_descending = TRUE, show_zero_line = FALSE,
                           legend_pos = "none")$data
  f <- PlotDumbbell
  environment(f) <- list2env(list(order = function(...) {
    if (identical(substitute(list(...))[[2L]], quote(sort_vals))) stop("sorted descending calendar endpoints")
    base::order(...)
  }), parent = environment(f))
  actual <- f(data, sort_descending = TRUE, show_zero_line = FALSE, legend_pos = "none")$data
  expect_identical(actual, expected)
})

test_that("Extreme dumbbell ties retain the stable tail without sorting all rows", {
  n <- 5000L
  end <- rep_len(c(1L, 6L, 3L, 1L, 2L, 6L), n)
  d <- data.frame(start = 0L, end = end, category = sprintf("c%d", seq_len(n)))
  f <- PlotDumbbell
  environment(f) <- list2env(list(order = function(..., decreasing = FALSE) {
    if (identical(as.list(substitute(list(...)))[[2L]], quote(sort_vals)))
      stop("sorted the entire dumbbell vector for extreme ties")
    base::order(..., decreasing = decreasing)
  }), parent = environment(f))
  for (desc in c(FALSE, TRUE)) {
    expected <- tail(order(d$end, decreasing = desc), 9L)
    out <- f(d, sort_by = "end", sort_descending = desc, top_n = 9L, legend_pos = "none")
    expect_identical(as.character(out$data$category), d$category[expected])
  }
})

test_that("Opposite calendar order keeps the stable tail at a tied boundary", {
  n <- 2400L
  offset <- rep(1:12, each = n / 12)
  input <- list(as.Date("2025-01-01") + offset,
                as.POSIXct("2025-01-01", tz = "America/New_York") + offset)
  fn <- PlotDumbbell
  environment(fn) <- list2env(list(order = function(...) {
    if (identical(as.list(substitute(list(...)))[[2L]], quote(sort_vals)))
      stop("sorted all opposite calendar dumbbell rows")
    base::order(...)
  }), parent = environment(fn))
  for (value in input) {
    x <- data.frame(a = value - 1, b = value, label = sprintf("row%d", seq_len(n)))
    expected <- tail(order(x$b, decreasing = TRUE), 14L)
    result <- fn(x, "a", "b", "label",
                 sort_by = "end", sort_descending = TRUE, top_n = 14L)
    expect_identical(as.character(result$data$label), x$label[expected])
  }
})

test_that("Shared ordinary endpoints reuse their native vector for extrema", {
  x <- stats::setNames(rep(c(-3L, 0L, 15L, NA_integer_), 350L), seq_len(1400L))
  f <- .dumbbell_endpoint_max
  environment(f) <- list2env(list(pmax = function(...) {
    stop("recomputed maxima of the same endpoint vector")
  }), parent = environment(f))
  expect_identical(f(x, x), pmax(x, x))
  expect_identical(f(x, x, na.rm = TRUE), pmax(x, x, na.rm = TRUE))
})

test_that("A paired integer64 mean checks equal bounds from its exact range", {
  skip_if_not_installed("bit64")
  calculate <- .mean_plot_values
  environment(calculate) <- list2env(list(min = function(...)
    stop("checked the same leading integer64 bound again")), parent = environment(calculate))
  x <- bit64::as.integer64(rep(c(11, 30, 11), 100L))
  big <- bit64::as.integer64(rep("9007199254740997", length(x)))
  for (values in list(x, big, replace(x, 10:22, NA), replace(big, 10:22, NA))) {
    expect_identical(calculate(values), .mean_plot_values(values))
    expect_identical(calculate(values, na.rm = FALSE), .mean_plot_values(values, na.rm = FALSE))
  }
})

test_that("Aliased integer64 inset endpoints share numeric plotting coordinates", {
  skip_if_not_installed("bit64")
  scores <- bit64::as.integer64(rep(c("9007199254740993", NA, "9007199254740997"), 400L))
  d <- vctrs::new_data_frame(list(left = scores, right = scores))
  f <- .build_dumbbell_inset
  casts <- 0L
  environment(f) <- list2env(list(as.double = function(x, ...) {
    if (rlang::is_reference(x, scores)) {
      casts <<- casts + 1L
      if (casts > 1L) stop("converted the same integer64 inset endpoint twice")
    }
    base::as.double(x, ...)
  }), parent = environment(f))
  run <- function(fn) fn(d, "left", "right", "Left", "Right", "grey", "blue",
                         "boxplot", "none", FALSE, FALSE, ggplot2::theme_bw())$data
  expect_identical(run(f), run(.build_dumbbell_inset))
  expect_identical(casts, 1L)
})

test_that("Shared native integer64 endpoints yield exact zero and missing differences", {
  skip_if_not_installed("bit64")
  x <- bit64::as.integer64(rep(c("9223372036854775807", NA, "-9223372036854775807"), 450L))
  f <- .dumbbell_integer64_difference
  environment(f) <- list2env(list(`-` = function(e1, e2) {
    if (!missing(e2) && inherits(e1, "integer64") && rlang::is_reference(e1, e2))
      stop("subtracted two copies of the same 64-bit integer endpoint")
    if (missing(e2)) base::`-`(e1) else base::`-`(e1, e2)
  }), parent = environment(f))
  expect_identical(f(x, x), .dumbbell_integer64_difference(x, x))
  expect_identical(is.na(f(x, x)), is.na(x))
})

test_that("Complete aliased integer64 endpoints need no missing mask", {
  x <- bit64::as.integer64(rep.int("9007199254740993", 1300L))
  f <- .dumbbell_integer64_difference
  environment(f) <- list2env(list(is.na = function(value) {
    if (length(value) >= 1024L && inherits(value, "integer64") && !base::anyNA(value)) stop("allocated a complete endpoint mask")
    base::is.na(value)
  }), parent = environment(f))
  expect_identical(f(x, x), bit64::as.integer64(rep.int(0L, length(x))))
  x[7L] <- bit64::NA_integer64_
  expected <- bit64::as.integer64(rep.int(0L, length(x)))
  expected[7L] <- bit64::NA_integer64_
  expect_identical(f(x, x), expected)
})

test_that("Aliased native dumbbell endpoints use known zero differences", {
  n <- 1220L
  scores <- seq_len(n)
  d <- data.frame(feature = paste0("f", seq_len(n)), first = scores, second = scores)
  fn <- PlotDumbbell
  environment(fn) <- list2env(list("-" = function(e1, e2) {
    if (!missing(e2) && identical(substitute(e1), quote(end_values)) &&
        identical(substitute(e2), quote(start_values))) stop("subtracted the same dumbbell endpoints")
    if (missing(e2)) base::`-`(e1) else base::`-`(e1, e2)
  }), parent = environment(fn))
  p <- fn(d, x_col = "first", xend_col = "second", y_col = "feature", top_n = 8L)
  expected <- PlotDumbbell(d, x_col = "first", xend_col = "second", y_col = "feature", top_n = 8L)
  expect_identical(p$data, expected$data)
})

test_that("Mixed integer64 endpoint conversion uses finite bounds and integer equality", {
  n <- 1330L
  value <- bit64::as.integer64(rep.int("9007199254740999", n))
  other <- rep(c(3, NA_real_, -16), length.out = n)
  f <- .dumbbell_integer64_difference
  environment(f) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(y)) && is.double(x) && !is.object(x))
      stop("masked all missing native endpoints before integer64 conversion")
    base::is.na(x)
  }), parent = environment(f))
  expect_identical(f(value, other), .dumbbell_integer64_difference(value, other))
  other[25L] <- 0.5
  expect_identical(f(value, other), .dumbbell_integer64_difference(value, other))
})

test_that("Numeric dumbbell endpoints do not repeat calendar subtype checks", {
  d <- data.frame(item = letters[1:4], a = c(1, 3, 5, 7), b = c(2, 4, 7, 9))
  f <- PlotDumbbell
  environment(f) <- list2env(list(vapply = function(X, FUN, FUN.VALUE, ...) {
    if (identical(FUN, base::inherits) && length(list(...)) && list(...)[[1L]] %in% c("Date", "POSIXt"))
      stop("checked calendar subtypes of numeric dumbbell endpoints")
    base::vapply(X, FUN, FUN.VALUE, ...)
  }), parent = environment(f))
  expect_identical(suppressMessages(f(d, "a", "b", "item"))$data,
                   suppressMessages(PlotDumbbell(d, "a", "b", "item"))$data)
})

test_that("Equal integer dumbbell endpoints skip overflow ranges", {
  v <- c(-.Machine$integer.max, -2L, 0L, 7L, .Machine$integer.max)
  d <- vctrs::new_data_frame(list(item = paste0("x", seq_along(v)), from = v, to = v))
  f <- PlotDumbbell
  environment(f) <- list2env(list(min = function(..., na.rm = FALSE) {
    if (identical(substitute(list(...))[[2L]], quote(Inf)) && ...length() == 3L)
      stop("checked overflow between identical integer endpoints")
    base::min(..., na.rm = na.rm)
  }), parent = environment(f))
  run <- function(fn) suppressMessages(fn(d, "from", "to", "item", sort_by = "none", show_delta = FALSE))$data
  expect_identical(run(f), run(PlotDumbbell))
})

test_that("Repeated descending dumbbell ranks share the reverse-order coordinates", {
  n <- 1700L
  score <- rep(seq.int(850L, 1L), each = 2L)
  d <- data.frame(item = sprintf("g%04d", seq_len(n)), from = score - 1L, to = score)
  f <- PlotDumbbell
  passes <- 0L
  environment(f) <- list2env(list("-" = function(e1, e2) {
    if (missing(e2) && (identical(substitute(e1), quote(ordered_values)) ||
                        identical(substitute(e1), quote(as.double(ordered_values)))))
      passes <<- passes + 1L
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  }), parent = environment(f))
  run <- function(fn) suppressMessages(fn(d, "from", "to", "item", sort_by = "end",
    sort_descending = FALSE, top_n = 9L))[["data"]]
  expect_identical(run(f), run(PlotDumbbell))
  expect_identical(passes, 1L)
})

test_that("Fractional paired endpoints reject an integer scan at sample size", {

  n <- 1600L
  x <- bit64::as.integer64(rep.int("9007199254740999", n))
  y <- rep(c(2.5, NA, 0.25, 16.5), length.out = n)
  f <- .dumbbell_integer64_difference
  environment(f) <- list2env(list(trunc = function(x, ...) {
    if (identical(substitute(x), quote(y)) && length(x) == n)
      stop("tested integer representability on the full fractional endpoint")
    base::trunc(x, ...)
  }), parent = environment(f))
  expect_identical(f(x, y), .dumbbell_integer64_difference(x, y))

})

test_that("Aliased integer64 endpoints retain their exact maxima directly", {

  x <- bit64::as.integer64(rep(c("9007199254740999", NA, "-9007199254740998"), 410L))
  f <- .dumbbell_endpoint_max
  environment(f) <- list2env(list(pmax = function(...) stop("compared two identical integer64 endpoints")),
                             parent = environment(f))
  expect_identical(f(x, x, na.rm = TRUE), pmax(x, x, na.rm = TRUE))
  expect_identical(f(x, x), pmax(x, x))

})

test_that("Known zero dumbbell deltas keep the stable tail without checking order", {
  n <- 1860L
  score <- as.double(seq_len(n)) / 2
  d <- vctrs::new_data_frame(list(item = paste0("row", seq_len(n)), pre = score, post = score))
  f <- PlotDumbbell
  environment(f) <- list2env(list(is.unsorted = function(x, ...) {
    if (identical(substitute(x), quote(sort_vals)) && length(x) == n)
      stop("checked ordering for known zero dumbbell deltas")
    base::is.unsorted(x, ...)
  }, min = function(x, ...) {
    if (identical(substitute(x), quote(sort_vals)) && length(x) == n)
      stop("checked ordering for known zero dumbbell deltas")
    base::min(x, ...)
  }), parent = environment(f))
  run <- function(fn, direction) suppressMessages(fn(d, "pre", "post", "item",
      sort_by = "delta", sort_descending = direction, top_n = 7L))$data
  for (direction in c(FALSE, TRUE)) {
    out <- run(f, direction)
    expect_identical(out, run(PlotDumbbell, direction))
    expect_identical(as.character(out$item), tail(d$item, 7L))
  }
})

test_that("An isolated opposite dumbbell cutoff needs no interval search", {
  f <- PlotDumbbell
  environment(f) <- list2env(list("findInterval" = function(x, ...) {
    if (identical(substitute(x), quote(boundary))) stop("performed redundant work")
    base::"findInterval"(x, ...)
  }), parent = environment(f))
  n <- 1800L
  scores <- c(1L, 1L, 2L, 2L, seq.int(3L, length.out = n - 4L))
  d <- data.frame(from = scores - 1L, to = scores, item = sprintf("g%04d", seq_len(n)))
  for (decreasing in c(FALSE, TRUE)) {
    if (!decreasing) d$to <- rev(scores)
    at <- tail(order(d$to, decreasing = decreasing), 5L)
    result <- f(d, "from", "to", "item", sort_by = "end",
                sort_descending = decreasing, top_n = 5L)
    expect_identical(as.character(result$data$item), d$item[at])
  }
})

test_that("Unordered dumbbell categories avoid creating a full descending key", {
  n <- 1500L
  ids <- c(n, seq_len(n - 2L) + 1L, 1L)
  category <- structure(ids, levels = sprintf("key-%05d", seq_len(n)), class = "factor")
  d <- data.frame(category = category, start = seq_len(n), end = seq_len(n) + 3)
  f <- PlotDumbbell
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(codes)) && length(x) == n) stop("performed redundant work")
    base::"-"(x, ...)
  }), parent = environment(f))
  data_of <- function(fn) fn(d, sort_by = "none", theme_use = ggplot2::theme_void())$data
  expect_identical(data_of(f), data_of(PlotDumbbell))
})
