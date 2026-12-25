oc_data <- function() {
  testthat::skip_if_not_installed("ToyData")
  ToyData::oc
}

oc_missing_levels <- function(decreasing = TRUE) {
  data <- oc_data()
  missing_rate <- colMeans(is.na(data))
  names(sort(missing_rate[missing_rate > 0], decreasing = decreasing))
}

oc_missing_rates <- function() {
  data <- oc_data()
  missing_rate <- colMeans(is.na(data))
  missing_rate[missing_rate > 0]
}

render_plot <- function(plot) {
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)

  if (inherits(plot, "patchwork")) {
    patchwork::patchworkGrob(plot)
  } else {
    ggplot2::ggplotGrob(plot)
  }
}

test_that("plt_na returns the standard combined plot by default", {
  name_map <- c(CYFRA21 = "CYFRA21 mapped", CA242 = "CA242 mapped")
  plot <- plt_na(
    oc_data(),
    name.map = name_map
  )

  expect_s3_class(plot, "patchwork")
  expect_s3_class(plot, "ggplot")
  expect_length(plot, 2)
  expect_equal(as.numeric(plot[[1]]$theme$plot.margin)[2], 2)
  expect_equal(as.numeric(plot[[2]]$theme$plot.margin)[4], 2)
  expected_levels <- oc_missing_levels()
  expected_levels[match(names(name_map), expected_levels)] <- name_map
  expect_setequal(levels(plot[[1]]$data$label), expected_levels)
  expect_equal(
    unique(ggplot2::ggplot_build(plot[[1]])$layout$layout$.strip_label.),
    "Distribution of Missing Values"
  )
  expect_equal(
    unique(ggplot2::ggplot_build(plot[[2]])$layout$layout$.strip_label.),
    "Percentage of Missing Values"
  )
  expect_silent(render_plot(plot))
})

test_that("plt_na returns the reversed combined plot", {
  plot <- plt_na(oc_data(), output = "both_reverse")

  expect_s3_class(plot, "patchwork")
  expect_length(plot, 2)
  expect_equal(as.numeric(plot[[1]]$theme$plot.margin)[2], 2)
  expect_equal(as.numeric(plot[[2]]$theme$plot.margin)[4], 2)
  expect_equal(plot[[1]]$scales$get_scales("y")$limits, c(-100, 0))
  expect_false(inherits(plot[[1]]$theme$axis.text.y, "element_blank"))
  expect_true(inherits(plot[[2]]$theme$axis.text.y, "element_blank"))
  expect_equal(
    unique(ggplot2::ggplot_build(plot[[1]])$layout$layout$.strip_label.),
    "Percentage of Missing Values"
  )
  expect_equal(
    unique(ggplot2::ggplot_build(plot[[2]])$layout$layout$.strip_label.),
    "Distribution of Missing Values"
  )
  expect_silent(render_plot(plot))
})

test_that("plt_na places combined legends at the top", {
  regular <- plt_na(oc_data(), output = "both")
  reversed <- plt_na(oc_data(), output = "both_reverse")

  expect_identical(regular[[2]]$theme$legend.position, "top")
  expect_identical(reversed[[1]]$theme$legend.position, "top")
})

test_that("plt_na returns one missingness matrix", {
  plot <- plt_na(oc_data(), output = "matrix")

  expect_s3_class(plot, "ggplot")
  expect_setequal(levels(plot$data$label), names(oc_missing_rates()))
  expect_silent(render_plot(plot))
})

test_that("plt_na returns one percentage plot", {
  plot <- plt_na(oc_data(), output = "percentage")

  expect_s3_class(plot, "ggplot")
  expect_equal(plot$scales$get_scales("y")$limits, c(0, 100))
  expect_equal(plot$scales$get_scales("y")$expand, c(0, 0))
  expect_silent(render_plot(plot))
})

test_that("plt_na keeps the Present bar with floating-point percentages", {
  plot <- plt_na(
    data.frame(lab = c(rep(1, 365), rep(NA_real_, 10))),
    output = "percentage"
  )
  bars <- ggplot2::ggplot_build(plot)$data[[1]]

  expect_true(all(is.finite(bars$ymax)))
})

test_that("plt_na orders variables by missing rate", {
  descending <- plt_na(oc_data(), output = "percentage", sort = "desc")
  ascending <- plt_na(oc_data(), output = "matrix", sort = "asc")
  missing_rate <- oc_missing_rates()

  expect_equal(
    unname(missing_rate[levels(descending$data$label)]),
    sort(unname(missing_rate), decreasing = TRUE)
  )
  expect_equal(
    unname(missing_rate[levels(ascending$data$label)]),
    sort(unname(missing_rate), decreasing = FALSE)
  )
})

test_that("plt_na renders a variable with all values missing", {
  plot <- plt_na(
    data.frame(complete = 1:4, all_missing = rep(NA_real_, 4)),
    output = "percentage"
  )

  expect_silent(render_plot(plot))
})

test_that("plt_na applies the missing-value palette", {
  plot <- plt_na(
    oc_data(),
    output = "matrix",
    miss_palette = c("#111111", "#222222", "#333333")
  )
  fills <- unique(ggplot2::ggplot_build(plot)$data[[1]]$fill)

  expect_setequal(fills, c("#111111", "#222222"))
})

test_that("plt_na diagnoses invalid palettes before scanning data", {
  for (bad in list(c("red", "blue", "bad-colour"), matrix(c("red", "blue", "black")),
                   character(), 1:3)) {
    expect_error(plt_na(stop("data evaluated"), miss_palette = bad), "miss_palette")
  }
  data <- data.frame(a = c(NA_real_, 1))
  expect_no_warning(suppressMessages(plt_na(data, output = "percentage",
                                            miss_palette = c(NA, "blue", "black", "ignored-invalid-colour"))))
})

test_that("plt_na rejects an unsupported output", {
  expect_snapshot(error = TRUE, plt_na(oc_data(), output = "unsupported"))
})

test_that("plt_na warns and returns NULL when no values are missing", {
  expect_snapshot(
    result <- plt_na(data.frame(x = 1:3, y = letters[1:3]))
  )
  expect_null(result)
})

test_that("plt_na saves at a page that grows with its variables", {
  skip_if_not_installed("RegR")
  withr::local_pdf(withr::local_tempfile(fileext = ".pdf"))
  expect_identical(tail(names(formals(plt_na)), 1), "save")
  make <- function(k) {
    set.seed(1)
    out <- as.data.frame(matrix(stats::rnorm(40 * k), ncol = k))
    for (j in seq_len(k)) out[sample.int(40, j), j] <- NA
    out
  }
  f <- withr::local_tempfile(fileext = ".pdf")
  for (output in c("both", "matrix", "percentage")) {
    out <- cli::cli_fmt(p <- plt_na(make(4), output = output,
                                    save = list(filename = f)))
    expect_saved_at_plot_size(out, p)
  }
  utils::capture.output(short <- plt_na(make(4)))
  utils::capture.output(tall <- plt_na(make(16)))
  expect_gt(attr(tall, "plot_size")[[2]], attr(short, "plot_size")[[2]])
})

test_that("plt_na preserves original missing masks across column types", {
  skip_if_not_installed("haven")
  columns <- list(
    spss = haven::labelled_spss(c(1, 99, NA_real_), na_values = 99),
    spss_range = haven::labelled_spss(c(1, 98, 99), na_range = c(98, 99)),
    explicit_na = structure(c(1L, 2L, NA_integer_),
                            levels = c("A", NA_character_), class = "factor"),
    list = I(list(1, NA_real_, 3)),
    complex = c(1 + 0i, complex(real = NA, imaginary = 1), 3 + 0i),
    logical = c(TRUE, NA, FALSE),
    time = as.POSIXlt(c("2026-01-01", NA, "2026-01-03"), tz = "UTC"),
    span = as.difftime(c(1, NA, 3), units = "days")
  )
  for (column in columns) {
    data <- data.frame(helper = 1:3)
    data[["value"]] <- column
    original <- data
    percentage <- suppressMessages(plt_na(data, output = "percentage"))
    missing <- percentage$data[percentage$data$isna, ]
    expect_equal(missing$num, sum(is.na(column)))
    expect_equal(missing$pct, mean(is.na(column)) * 100)
    matrix <- suppressMessages(plt_na(data, output = "matrix"))
    expect_identical(matrix$data$isna, is.na(column))
    expect_identical(data, original)
  }
})

test_that("plt_na restores serialized integer64 missing methods", {
  skip_if_not_installed("bit64")
  data <- data.frame(helper = 1:3)
  data[["value"]] <- bit64::as.integer64(c("9007199254740993", NA, "9007199254740994"))
  fixture <- withr::local_tempfile(fileext = ".rds")
  script <- withr::local_tempfile(fileext = ".R")
  saveRDS(data, fixture)
  quote_r <- function(x) paste(deparse(x), collapse = "\n")
  writeLines(c(
    "options(device = function(...) grDevices::pdf(NULL, ...))",
    paste0(".libPaths(", quote_r(.libPaths()), ")"),
    paste0("pkgload::load_all(", quote_r(getNamespaceInfo(asNamespace("UtilsR"), "path")),
           ", quiet = TRUE, export_all = FALSE, helpers = FALSE)"),
    paste0("data <- readRDS(", quote_r(fixture), ")"),
    "p <- suppressMessages(UtilsR::plt_na(data, output = 'percentage'))",
    "stopifnot(identical(as.character(p$data$name[p$data$isna]), 'value'))",
    "stopifnot(identical(p$data$num[p$data$isna], 1L))"
  ), script)
  output <- system2(file.path(R.home("bin"), "Rscript"),
                    c("--vanilla", shQuote(script)), stdout = TRUE, stderr = TRUE)
  expect_null(attr(output, "status"), info = paste(output, collapse = "\n"))
})

test_that("plt_na keeps missing id columns in every matrix layout", {
  data <- data.frame(id = c(1, NA, 3), marker = c(NA, 2, 3))
  for (output in c("matrix", "both", "both_reverse")) {
    plot <- suppressMessages(plt_na(data, output = output))
    matrix <- if (output == "matrix") plot else plot[[if (output == "both") 1L else 2L]]
    expect_setequal(unique(matrix$data$name), names(data))
    expect_equal(nrow(matrix$data), 6L)
    expect_identical(matrix$data$isna[matrix$data$name == "id"], c(FALSE, TRUE, FALSE))
  }
  plot <- suppressMessages(plt_na(data["id"], output = "matrix"))
  expect_identical(plot$data$isna, c(FALSE, TRUE, FALSE))
})

test_that("plt_na labels an all-missing legend as Missing in every layout", {
  for (output in c("matrix", "percentage", "both", "both_reverse")) {
    plot <- suppressMessages(plt_na(data.frame(value = rep(NA_real_, 3)), output = output))
    panels <- if (inherits(plot, "patchwork")) lapply(seq_along(plot), function(i) plot[[i]]) else list(plot)
    for (panel in panels) {
      built <- ggplot2::ggplot_build(panel)
      scale <- built$plot$scales$get_scales("fill")
      expect_identical(as.character(scale$get_labels()), "Missing")
      expect_identical(unique(built$data[[1L]]$fill), unname(as.character(pal_lancet[2L])))
    }
  }
})

test_that("plt_na accepts named missing-value palettes", {
  data <- data.frame(value = c(1, NA, 3))
  palette <- c(present = "blue", missing = "red", reference = "black")
  for (output in c("matrix", "percentage")) {
    expect_no_warning(plot <- suppressMessages(plt_na(data, output = output, miss_palette = palette)))
    built <- ggplot2::ggplot_build(plot)
    expect_setequal(unique(built$data[[1L]]$fill), c("blue", "red"))
    if (output == "percentage") expect_identical(built$data[[2L]]$colour, "black")
  }
})

test_that("plt_na keeps variables distinct when displayed labels coincide", {
  data <- data.frame(a = c(1, NA, 3), b = c(NA, NA, 3))
  for (map in list(c(a = "Marker", b = "Marker"), c(a = "b"))) {
    expect_no_error(plot <- suppressMessages(plt_na(data, name.map = map)))
    for (panel in lapply(seq_along(plot), function(i) plot[[i]])) {
      expect_equal(nlevels(panel$data$label), 2L)
      expect_setequal(unique(panel$data$name), names(data))
      scale <- ggplot2::ggplot_build(panel)$plot$scales$get_scales("x")
      expect_identical(as.character(scale$get_labels()), rep(unname(map[[1L]]), 2L))
    }
    summary <- plot[[2L]]$data
    expect_equal(summary$pct[summary$isna & summary$name == "a"], 100 / 3)
    expect_equal(summary$pct[summary$isna & summary$name == "b"], 200 / 3)
  }
})

test_that("plt_na preserves nonzero and incomplete percentage labels", {
  for (i in seq_along(counts <- c(1L, 99999L, 100000L))) {
    data <- data.frame(value = rep(1, 100000L))
    data$value[seq_len(counts[[i]])] <- NA_real_
    plot <- suppressMessages(plt_na(data, output = "percentage"))
    built <- ggplot2::ggplot_build(plot)
    expect_identical(as.character(built$data[[3L]]$label), c("<0.01%", ">99.99%", "100%")[[i]])
    expect_equal(plot$data$pct[plot$data$isna], counts[[i]] / 1000)
  }
})

test_that("plt_na rejects ambiguous names and multidimensional columns clearly", {
  data <- data.frame(helper = c(1, 2, NA))
  data[["packed"]] <- matrix(1:6, nrow = 3)
  expect_error(plt_na(data), "one-dimensional.*packed")
  data[["packed"]] <- array(1:12, dim = c(3, 2, 2))
  expect_error(plt_na(data), "one-dimensional.*packed")
  data <- data.frame(a = c(1, NA, 3), b = c(NA, 2, 3))
  names(data) <- c("x", "x")
  expect_error(plt_na(data), "unique.*column names")
  names(data) <- c("", "x")
  expect_error(plt_na(data), "non-empty.*column names")
  names(data) <- c(NA_character_, "x")
  expect_error(plt_na(data), "non-missing.*column names")
  data <- data.frame(x = c(1, NA, 3))
  expect_error(plt_na(data, name.map = c(x = "A", x = "B")), "name.map.*unique")
  expect_error(plt_na(data, name.map = stats::setNames("A", "")), "name.map.*non-empty")
  expect_error(plt_na(data, name.map = stats::setNames("A", NA_character_)), "name.map.*non-missing")
})

test_that("plt_na percentage summaries avoid cell-sized allocations", {
  skip_if_not(capabilities("profmem"))
  data <- as.data.frame(matrix(1, nrow = 10000L, ncol = 20L))
  data[1L, ] <- NA_real_
  suppressMessages(plt_na(data[1:3, ], output = "percentage"))
  profile <- withr::local_tempfile()
  threshold <- nrow(data) * ncol(data) * 2
  utils::Rprofmem(profile, threshold = threshold)
  withr::defer(utils::Rprofmem(NULL))
  plot <- suppressMessages(plt_na(data, output = "percentage"))
  utils::Rprofmem(NULL)
  sizes <- suppressWarnings(as.numeric(sub(" .*", "", readLines(profile))))
  expect_length(sizes[!is.na(sizes) & sizes > threshold], 0L)
  expect_equal(nrow(plot$data), 40L)
  expect_equal(plot$data$num[plot$data$isna], rep(1L, 20L))
})

test_that("plt_na returned plots do not retain unused input payloads", {
  withr::local_seed(1)
  make <- function(n = 20L, extra = FALSE, output = "percentage") {
    data <- data.frame(value = rep(c(NA_real_, 1:19), length.out = n))
    if (extra) attr(data, "unused_payload") <- stats::runif(50000L)
    suppressMessages(UtilsR::plt_na(data, output = output))
  }
  environment(make) <- globalenv()
  bytes <- function(plot) {
    path <- withr::local_tempfile(fileext = ".rds")
    saveRDS(plot, path, compress = FALSE)
    file.info(path)$size
  }
  for (output in c("percentage", "matrix", "both", "both_reverse")) {
    small <- make(output = output)
    payload <- make(extra = TRUE, output = output)
    expect_lt(abs(bytes(payload) - bytes(small)), 20000)
  }
  expect_lt(abs(bytes(make(20000L)) - bytes(make(20L))), 20000)
})

test_that("plt_na percentage labels fit inside their panel at both endpoints", {
  withr::defer(grid::upViewport(0))
  for (output in c("percentage", "both_reverse")) {
    n <- if (output == "percentage") 100000L else 400L
    data <- data.frame(tiny = c(NA, rep(1, n - 1L)),
                       high = c(1, rep(NA_real_, n - 1L)), full = rep(NA_real_, n))
    plot <- suppressMessages(plt_na(data, output = output))
    if (output == "both_reverse") plot <- plot[[1L]]
    grob <- ggplot2::ggplotGrob(plot)
    panel <- grob$grobs[[which(grepl("^panel", grob$layout$name))[[1L]]]]
    labels <- panel$children[[grep("geom_label", names(panel$children))[[1L]]]]
    grid::pushViewport(grid::viewport(width = grid::unit(3.5, "in"), height = grid::unit(3, "in")))
    for (label in labels$children) {
      label <- grid::forceGrob(label)
      anchor <- grid::convertX(label$vp$x, "npc", valueOnly = TRUE)
      grid::pushViewport(label$vp)
      left <- grid::convertX(grid::grobX(label$children$box, 180), "in", valueOnly = TRUE)
      right <- grid::convertX(grid::grobX(label$children$box, 0), "in", valueOnly = TRUE)
      grid::popViewport()
      expect_gte(anchor + left / 3.5, 0)
      expect_lte(anchor + right / 3.5, 1)
    }
    grid::popViewport()
  }
})

test_that("missingness plots skip masks for complete plain columns", {
  fn <- plt_na
  e <- new.env(parent = environment(fn))
  examined <- 0L
  e$is.na <- function(x) {
    if (length(x) == 2000L) examined <<- examined + length(x)
    base::is.na(x)
  }
  e$.plt_na_plot <- function(...) list(...)
  environment(fn) <- e
  d <- as.data.frame(stats::setNames(rep(list(seq_len(2000L)), 10), paste0("v", 1:10)))
  d$partial <- replace(seq_len(2000L), 2L, NA_integer_)
  before <- d
  result <- fn(d, output = "percentage")
  expect_identical(examined, nrow(d))
  expect_null(result$missing_data)
  expect_identical(result$missing_vars, "partial")
  expect_equal(result$missing_summary$num, c(1999, 1))
  examined <- 0L
  matrix <- fn(d, output = "matrix")
  expect_identical(examined, nrow(d))
  expect_identical(matrix$missing_data$partial, is.na(d$partial))
  expect_null(matrix$missing_summary)
  both <- fn(d, output = "both")
  expect_identical(both$missing_summary, result$missing_summary)
  expect_identical(both$missing_data, matrix$missing_data)
  expect_identical(d, before)
})

test_that("missingness name maps validate before reading data", {
  for (map in list("unnamed", c(a = "first", a = "second"),
                   structure("label", names = NA_character_))) {
    expect_error(plt_na(stop("data inspected"), name.map = map), "name.map")
  }
  plot <- suppressMessages(plt_na(data.frame(a = c(NA, 2)), name.map = c(a = NA_character_),
                                 output = "percentage"))
  expect_identical(as.character(plot$data$label), rep("a", 2L))
})

test_that("missingness matrices reuse masks in original row order", {
  testthat::local_mocked_bindings(pivot_longer = function(...) stop("pivoted existing masks"),
                                .package = "tidyr")
  data <- data.frame(z = c(NA, 1, NA), a = c(0, NA, 1), complete = 1:3)
  plot <- suppressMessages(plt_na(data, output = "matrix", name.map = c(z = "Z", a = "A")))
  expect_identical(plot$data$id, rep(1:3, each = 2L))
  expect_identical(plot$data$name, rep(c("z", "a"), 3L))
  expect_identical(plot$data$value, c(TRUE, FALSE, FALSE, TRUE, TRUE, FALSE))
  expect_identical(plot$data$isna, plot$data$value)
  expect_identical(as.character(plot$data$label), rep(c("Z", "A"), 3L))
  expect_identical(levels(plot$data$label), c("Z", "A"))
})

test_that("missingness plots scan data table columns without copying the frame", {
  skip_if_not_installed("data.table")
  d <- data.frame(a = c(1, NA, 3, NA), b = c("a", NA, "c", "d"), c = 1:4)
  dt <- data.table::as.data.table(d)
  before <- data.table::copy(dt)
  fn <- plt_na
  env <- new.env(parent = environment(fn))
  env$as.data.frame <- function(x, ...) {
    if (inherits(x, "data.table")) stop("copied the input data table")
    base::as.data.frame(x, ...)
  }
  environment(fn) <- env
  for (output in c("matrix", "percentage")) {
    a <- suppressMessages(fn(dt, output = output))
    b <- suppressMessages(plt_na(d, output = output))
    expect_identical(a$data, b$data)
  }
  expect_identical(dt, before)
})

test_that("missingness matrix reshaping keeps the row-major logical vector without a copy", {
  fn <- .plt_na_plot
  env <- new.env(parent = environment(fn))
  env$as.vector <- function(x, ...) {
    if (is.matrix(x) && is.logical(x)) stop("copied the complete missingness mask")
    base::as.vector(x, ...)
  }
  environment(fn) <- env
  d <- data.frame(a = c(1, NA, 3), b = c(NA, 5, 6), c = c(NA, 9, NA))
  reference <- suppressMessages(plt_na(d, output = "matrix"))
  testthat::local_mocked_bindings(.plt_na_plot = fn, .package = "UtilsR")
  out <- suppressMessages(plt_na(d, output = "matrix"))
  expect_identical(out$data, reference$data)
  expect_identical(out$data$isna, c(FALSE, TRUE, TRUE, TRUE, FALSE, FALSE, FALSE, FALSE, TRUE))
})

test_that("missingness panel order comes directly from missing counts", {
  d <- data.frame(z = c(1, NA, 1, NA), a = c(NA, 1, 1, NA),
                  b = rep(NA_real_, 4L), c = c(1, 1, NA, 1))
  aliases <- c(a = "Alias", z = "Alias", b = "Empty")
  draw <- function(sort) suppressMessages(plt_na(d, name.map = aliases, output = "percentage", sort = sort))
  expected <- lapply(c("asc", "desc"), draw)
  pull <- dplyr::pull
  local_mocked_bindings(pull = function(.data, var, ...) {
    if (identical(substitute(var), "label") && all(c("isna", "pct", "name") %in% names(.data)))
      stop("filtered the summary again to order missingness panels")
    pull(.data, {{ var }}, ...)
  }, .package = "dplyr")
  for (i in 1:2) {
    actual <- draw(c("asc", "desc")[i])
    expect_identical(actual$data, expected[[i]]$data)
    expect_identical(ggplot2::ggplot_build(actual)$data, ggplot2::ggplot_build(expected[[i]])$data)
  }
})

test_that("complete factor columns skip allocating missingness masks", {
  d <- data.frame(full = ordered(rep(c("", NA), 50L), levels = c("", "unused", NA),
                    exclude = NULL), missing = rep(c(1, NA), 50L))
  draw <- function(fn) suppressMessages(fn(d, output = "matrix"))
  expected <- draw(plt_na)
  fn <- plt_na
  env <- new.env(parent = environment(fn))
  env$is.na <- function(x) {
    if (is.factor(x) && length(x) == nrow(d))
      stop("allocated a mask for a complete missingness factor")
    base::is.na(x)
  }
  environment(fn) <- env
  expect_identical(draw(fn)$data, expected$data)
})

test_that("missingness aliases are mapped only for unique plotted variables", {
  d <- data.frame(a = c(1, NA, 3), b = c(NA, 5, 6), c = c(1, 2, 3))
  draw <- function() suppressMessages(plt_na(d, name.map = c(a = "Alias", b = "Alias"),
                                            output = "percentage"))
  expected <- draw()
  mutate <- dplyr::mutate
  local_mocked_bindings(mutate = function(.data, ...) {
    if (identical(names(.data), c("name", "isna", "num", "total", "pct")))
      stop("mapped the same missingness alias twice")
    mutate(.data, ...)
  }, .package = "dplyr")
  out <- draw()
  expect_identical(out$data, expected$data)
  expect_identical(ggplot2::ggplot_build(out)$data, ggplot2::ggplot_build(expected)$data)
})

test_that("missingness plots inspect tibble columns without coercing the frame", {
  d <- tibble::tibble(a = c(1, NA, 3, NA), b = c("a", NA, "c", "d"))
  expected <- lapply(c("matrix", "percentage"), function(output) plt_na(d, output = output)$data)
  fn <- plt_na
  env <- new.env(parent = environment(fn))
  env$as.data.frame <- function(x, ...) {
    if (identical(x, d)) stop("copied the input tibble")
    base::as.data.frame(x, ...)
  }
  environment(fn) <- env
  actual <- lapply(c("matrix", "percentage"), function(output) fn(d, output = output)$data)
  expect_identical(actual, expected)
})

test_that("missingness retains only positive cells before making its summary", {
  local_mocked_bindings(.plt_na_plot = function(...) list(...))
  d <- data.frame(a = c(NA, 1, 2), b = c(2, NA, 1), c = c(NA, NA, NA))
  expected <- plt_na(d)
  original <- dplyr::filter
  local_mocked_bindings(filter = function(.data, ...) {
    if (all(c("isna", "num", "total") %in% names(.data))) {
      stop("filtered completed missingness summary")
    }
    original(.data, ...)
  }, .package = "dplyr")
  expect_identical(plt_na(d), expected)
})

test_that("missingness summaries encode positions without recoding displayed names", {
  local_mocked_bindings(.plt_na_plot = function(...) list(...))
  d <- data.frame(a = c(NA, 1, NA), b = c(1, NA, 1), c = c(NA, NA, NA))
  args <- list(data = d, sort = "desc", name.map = c(a = "shared", b = "shared"))
  expected <- do.call(plt_na, args)
  fn <- plt_na
  env <- new.env(parent = environment(fn))
  env$factor <- function(x, ...) {
    if (length(x) == 5L) stop("recoded row-wise missingness labels")
    base::factor(x, ...)
  }
  environment(fn) <- env
  expect_identical(do.call(fn, args), expected)
})

test_that("percentage labels select their existing missing rows directly", {
  d <- data.frame(a = c(NA, 1, 2, 3), b = c(2, NA, 1, NA))
  p <- plt_na(d, output = "percentage")
  expected <- ggplot2::ggplot_build(p)$data[[3L]]
  original <- dplyr::filter
  local_mocked_bindings(filter = function(.data, ...) {
    if (all(c("isna", "label", "pct") %in% names(.data)))
      stop("filtered the missingness summary during plot build")
    original(.data, ...)
  }, .package = "dplyr")
  built <- ggplot2::ggplot_build(plt_na(d, output = "percentage"))
  expect_identical(built$data[[3L]], expected)
})

test_that("missingness matrices reuse their logical column masks", {
  d <- data.frame(a = c(NA, 1, 2, 3), b = c("b", NA, NA, "b"), c = 1:4)
  fn <- .plt_na_plot
  env <- new.env(parent = environment(fn))
  env$lapply <- function(X, FUN, ...) {
    if (identical(substitute(FUN), quote(as.logical))) stop("recoerced missingness masks")
    base::lapply(X, FUN, ...)
  }
  environment(fn) <- env
  expected <- suppressMessages(plt_na(d, output = "matrix"))
  local_mocked_bindings(.plt_na_plot = fn)
  actual <- suppressMessages(plt_na(d, output = "matrix"))
  expect_identical(actual$data, expected$data)
  expect_identical(actual$data$isna, expected$data$isna)
})

test_that("complete missing-plot label maps skip fallback row copies", {
  d <- data.frame(a = c(1, NA, 3), b = c(NA, 2, NA), c = 1:3)
  fn <- plt_na
  env <- new.env(parent = environment(fn))
  env[["[<-"]] <- function(x, i, ..., value) {
    if (identical(substitute(i), quote(is.na(mapped))) && !any(i))
      stop("copied an empty label fallback")
    base::"[<-"(x, i, ..., value = value)
  }
  environment(fn) <- env
  for (map in list(c(a = "Alpha", b = "Beta"), c(a = "Alpha"))) {
    expected <- suppressMessages(plt_na(d, name.map = map, output = "percentage"))
    actual <- suppressMessages(fn(d, name.map = map, output = "percentage"))
    expect_identical(actual$data, expected$data)
    expect_identical(actual$scales$get_scales("y")$labels, expected$scales$get_scales("y")$labels)
  }
})

test_that("missingness summary labels use earlier column ordering positions", {
  d <- data.frame(z = c(NA, 1, 2), a = c(NA, NA, 3), empty = rep(NA_real_, 3L), complete = 1:3)
  fn <- plt_na
  env <- new.env(parent = environment(fn))
  env$match <- function(x, table, ...) {
    if (identical(substitute(table), quote(ordered_names))) stop("searched the same missing-plot label names again")
    base::match(x, table, ...)
  }
  environment(fn) <- env
  for (order in c("asc", "desc")) {
    draw <- function(f) suppressMessages(f(d, name.map = c(z = "A", a = "A"),
      output = "percentage", sort = order))
    expect_identical(draw(fn)$data, draw(plt_na)$data)
  }
})

test_that("missingness matrices collect observed column totals directly", {
  d <- data.frame(x = c(NA, 1, Inf), y = c("a", "b", NA), z = rep(NA_integer_, 3L),
    complete = 1:3)
  fn <- plt_na
  environment(fn) <- list2env(list(lapply = function(X, FUN, ...) {
    if (identical(substitute(X), quote(missing_data)) && identical(FUN, sum))
      stop("allocated a list of column missing totals")
    base::lapply(X, FUN, ...)
  }), parent = environment(fn))
  actual <- suppressMessages(fn(d, output = "matrix"))
  expected <- suppressMessages(plt_na(d, output = "matrix"))
  expect_identical(actual[["data"]], expected[["data"]])
  expect_equal(sum(actual[["data"]][["value"]]), 5)
})

test_that("missing percentage plots collect column counts without a result list", {
  d <- data.frame(u = c(NA, 2, 3), v = c("a", NA, "c"), stable = 1:3)
  fn <- plt_na
  environment(fn) <- list2env(list(lapply = function(X, FUN, ...) {
    if (identical(substitute(X), quote(df))) stop("allocated the percentage count result list")
    base::lapply(X, FUN, ...)
  }), parent = environment(fn))
  draw <- function(f) suppressMessages(f(d, output = "percentage"))
  expect_identical(draw(fn)$data, draw(plt_na)$data)
})

test_that("noncolliding missing labels keep their original keys", {
  d <- data.frame(a = c(NA, 2, 3, NA), b = c(1, NA, 3, 4))
  fn <- plt_na
  environment(fn) <- list2env(list(make.unique = function(names, ...) {
    if (!anyDuplicated(names)) stop("disambiguated distinct missingness labels")
    base::make.unique(names, ...)
  }), parent = environment(fn))
  draw <- function(f, keys) suppressMessages(f(d, name.map = keys, output = "percentage"))$data
  expect_identical(draw(fn, c(a = "x", b = "y")), draw(plt_na, c(a = "x", b = "y")))
  expect_identical(draw(fn, c(a = "same", b = "same")), draw(plt_na, c(a = "same", b = "same")))
})

test_that("missingness plots select names before slicing counts", {
  d <- data.frame(a = c(1, NA, 1), b = c(NA, 1, NA), complete = 1:3)
  fn <- plt_na
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(missing_counts)) && is.logical(i))
      stop("copied missingness counts just to get column names")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(fn))
  expect_identical(fn(d, output = "percentage")$data, plt_na(d, output = "percentage")$data)
})

test_that("missingness summary row codes compute source positions only once", {
  d <- data.frame(a = c(1, NA, NA), b = c(NA, 1, 3), c = c(NA_real_, NA_real_, NA_real_))
  n <- 0L
  fn <- plt_na
  environment(fn) <- list2env(list("%/%" = function(e1, e2) {
    if (identical(substitute(e1), quote((included + 1))) ||
        identical(substitute(e1), quote(included + 1))) {
      n <<- n + 1L
      if (n > 1L) stop("recomputed missingness column positions")
    }
    base::"%/%"(e1, e2)
  }), parent = environment(fn))
  expect_identical(fn(d, output = "percentage")$data, plt_na(d, output = "percentage")$data)
})

test_that("partly observed columns keep complete missingness summary pairs", {
  d <- data.frame(a = c(1, 2, NA, 3), b = c(NA, 1, NA, 3), ignored = 1:4)
  fn <- plt_na
  environment(fn) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(numbers > 0)) && all(x))
      stop("filtered already populated missingness summary rows")
    base::which(x, ...)
  }), parent = environment(fn))
  run <- function(f, value) f(value, output = "percentage")$data
  expect_identical(run(fn, d), run(plt_na, d))
  expect_identical(run(fn, d)$isna, rep(c(FALSE, TRUE), 2L))
  d$c <- NA
  expect_identical(run(fn, d), run(plt_na, d))
})

test_that("matrix output skips percentages", {
  d <- data.frame(b = c(NA, 1, 2), a = c(1, NA, NA))
  original <- tibble::tibble
  local_mocked_bindings(tibble = function(...) {
    values <- list(...)
    if ("pct" %in% names(values)) stop("built percentages for a matrix-only plot")
    do.call(original, values)
  }, .package = "tibble")
  p <- plt_na(d, output = "matrix")
  expect_identical(p$data$value, c(TRUE, FALSE, FALSE, TRUE, FALSE, TRUE))
  expect_identical(levels(p$data$label), c("a", "b"))
})

test_that("incomplete ordinary columns use their existing missing classification", {
  d <- data.frame(b = c(2, NA, 3, 4), a = factor(c("X", "Y", NA, "X")))
  fn <- plt_na
  environment(fn) <- list2env(list(any = function(..., na.rm = FALSE) {
    if (identical(as.list(substitute(list(...)))[-1L], alist(mask)))
      stop("rescanned a known incomplete column mask")
    base::any(..., na.rm = na.rm)
  }), parent = environment(fn))
  p <- fn(d, output = "matrix")
  expect_identical(p$data$value, c(FALSE, FALSE, TRUE, FALSE, FALSE, TRUE, FALSE, FALSE))
})

test_that("one variable missingness matrices use the column mask", {
  f <- .plt_na_plot
  environment(f) <- list2env(list(do.call = function(what, args, ...) {
    if (identical(what, base::rbind) && length(args) == 1L) stop("reshaped a single missing column")
    base::do.call(what, args, ...)
  }), parent = environment(f))
  local_mocked_bindings(.plt_na_plot = f, .package = "UtilsR")
  p <- plt_na(data.frame(g = c("a", NA, "b", NA)), output = "matrix")
  expect_identical(p$data$value, c(FALSE, TRUE, FALSE, TRUE))
  expect_identical(p$data$id, 1:4)
})

test_that("complete missingness name maps skip a fallback mask", {
  fn <- plt_na
  environment(fn) <- list2env(list("is.na" = function(x) {
    if (identical(substitute(x), quote(mapped)) && !anyNA(x)) stop("unnecessary is.na in plt_na")
    base::is.na(x)
  }), parent = environment(fn))
  d <- data.frame(a = c(1, NA, 3), b = c(1, NA, NA))
  result <- fn(d, name.map = c(a = "First", b = "Second"), output = "matrix")
  expect_setequal(levels(result$data$label), c("First", "Second"))
  expect_setequal(levels(fn(d, name.map = c(a = "First"), output = "matrix")$data$label), c("First", "b"))
})

test_that("single missingness variables do not compute a sorting permutation", {
  fn <- plt_na
  environment(fn) <- list2env(list("sort" = function(x, ...) {
    if (identical(substitute(x), quote(missing_vars)) && length(x) == 1L) stop("unnecessary sort in plt_na")
    base::sort(x, ...)
  }), parent = environment(fn))
  d <- data.frame(z = c(NA, 1, 2), a = c(1, 4, 8))
  p <- fn(d, output = "percentage")
  expect_identical(levels(p$data$label), "z")
  expect_equal(p$data$num, c(2, 1))
  d$a[2L] <- NA
  expect_identical(levels(fn(d, output = "percentage")$data$label), c("a", "z"))
})

test_that("fully missing columns need only their missing bars", {
  fn <- plt_na
  environment(fn) <- list2env(list("rbind" = function(...) {
    if (identical(substitute(list(...))[[2L]], quote(n_rows - counts)) && all(list(...)[[1L]] == 0)) stop("unexpected rbind in plt_na")
    base::rbind(...)
  }), parent = environment(fn))
  d <- data.frame(z = rep(NA_real_, 50L), a = rep(NA_character_, 50L), b = 1:50)
  got <- fn(d, output = "percentage")
  expect_identical(got$data, plt_na(d, output = "percentage")$data)
  expect_identical(got$data$isna, c(TRUE, TRUE))
  expect_identical(got$data$pct, c(100, 100))
  d$z[2L] <- 0
  expect_identical(fn(d, output = "percentage")$data, plt_na(d, output = "percentage")$data)
})

test_that("single-column missingness matrices retain their compact observation sequence", {
  f <- .plt_na_plot
  environment(f) <- list2env(list(rep = function(x, ...) {
    if (identical(substitute(x), quote(seq_len(n)))) stop("expanded single-column row IDs")
    base::rep(x, ...)
  }), parent = environment(f))
  local_mocked_bindings(.plt_na_plot = f, .package = "UtilsR")
  d <- data.frame(a = rep(c(NA, 1), 1000L), b = 1)
  p <- plt_na(d, output = "matrix")
  expect_identical(p$data$id, seq_len(nrow(d)))
  expect_identical(p$data$isna, is.na(d$a))
})

test_that("Reuse a single missing value for a fully missing matrix", {
  d <- data.frame(x = rep(NA_real_, 20L), y = rep(NA_character_, 20L), z = rep(NA_integer_, 20L))
  native <- .plt_na_plot
  environment(native) <- list2env(list(rbind = function(...) {
    stop("bound complete missingness masks column by column")
  }), parent = environment(native))
  reference <- suppressMessages(plt_na(d, output = "matrix"))$data
  local_mocked_bindings(.plt_na_plot = native)
  actual <- suppressMessages(plt_na(d, output = "matrix"))$data
  expect_identical(actual, reference)
  expect_identical(actual$value, rep.int(TRUE, 60L))
})

test_that("Level-less missing plot factors share one mask", {
  f <- plt_na
  environment(f) <- list2env(list(is.na = function(x) {
    if (is.factor(x) && !nlevels(x)) stop("computed another level-less missingness mask")
    base::is.na(x)
  }), parent = environment(f))
  d <- data.frame(a = factor(rep(NA_character_, 64L)), b = factor(rep(NA_character_, 64L)),
                  c = rep(c(NA_character_, "actual"), 32L))
  p <- suppressMessages(f(d, output = "matrix"))
  expect_equal(sum(p$data$isna), 160L)
  expect_equal(nrow(p$data), 192L)
})

test_that("Factor columns with only true missing codes reuse the shared mask", {
  d <- data.frame(a = factor(rep.int(NA_character_, 1800L), levels = c("a", "b")),
                  b = ordered(rep.int(NA_character_, 1800L), levels = c("x", NA), exclude = NULL))
  is.na(d$b) <- seq_len(nrow(d))
  f <- plt_na
  environment(f) <- list2env(list(is.na = function(x) {
    if (is.factor(x) && length(x) >= 1024L) stop("built another fully missing factor mask")
    base::is.na(x)
  }), parent = environment(f))
  suppressMessages(expect_identical(f(d, output = "percentage")$data,
                                   plt_na(d, output = "percentage")$data))
  d$a[2L] <- "a"
  expect_equal(plt_na(d, output = "percentage")$data$num, c(1L, 1799L, 1800L))
})

test_that("Complete native time columns are skipped by missingness plots and counts", {
  n <- 1600L
  d <- data.frame(day = as.Date("2026-01-01") + seq_len(n),
                  clock = as.POSIXct("2026-01-01", tz = "UTC") + seq_len(n),
                  duration = as.difftime(seq_len(n), units = "secs"),
                  outcome = rep(c(1, NA_real_), n / 2L))
  guard <- function(f) {
    environment(f) <- list2env(list(is.na = function(x) {
      if (inherits(x, c("Date", "POSIXct", "difftime")) && length(x) == n && !anyNA(x))
        stop("built missingness flags for a complete native time column")
      base::is.na(x)
    }), parent = environment(f))
    f
  }
  want <- suppressMessages(plt_na(d, output = "percentage"))$data
  expect_identical(suppressMessages(guard(plt_na)(d, output = "percentage"))$data, want)
  count <- guard(.count_missing_values)
  expect_identical(vapply(d[1:3], count, integer(1), USE.NAMES = FALSE), rep.int(0L, 3L))
  d$day[1L] <- NA
  expect_identical(count(d$day), 1L)
})

test_that("Repeated partial missingness uses one mask in the matrix", {
  n <- 1250L
  mask <- rep(c(FALSE, TRUE), n / 2L)
  keys <- LETTERS[1:6]
  masks <- vctrs::new_data_frame(stats::setNames(rep(list(mask), 6L), keys), n = n)
  fn <- .plt_na_plot
  environment(fn) <- list2env(list(rbind = function(...) stop("bound identical missingness masks")),
                             parent = environment(fn))
  run <- function(f) f(masks, NULL, keys, keys, stats::setNames(keys, keys),
    stats::setNames(keys, keys), c("red", "green", "blue"), "matrix", NULL)$data
  expect_identical(run(fn), run(.plt_na_plot))
  expect_identical(run(fn)$isna, rep(mask, each = length(keys)))
})

test_that("Aligned missing-matrix levels retain the original column identities", {
  keys <- sprintf("field%03d", seq_len(36L))
  mask <- c(TRUE, FALSE, FALSE, TRUE)
  masks <- vctrs::new_data_frame(stats::setNames(rep(list(mask), length(keys)), keys), n = length(mask))
  f <- .plt_na_plot
  environment(f) <- list2env(list(factor = function(x, levels, ...) {
    if (identical(x, keys) && identical(levels, keys)) stop("matched missing-matrix labels already in order")
    base::factor(x, levels = levels, ...)
  }), parent = environment(f))
  draw <- function(fn) suppressMessages(fn(masks, NULL, keys, keys, stats::setNames(keys, keys),
    stats::setNames(keys, keys), c("red", "green", "blue"), "matrix", NULL))$data
  expect_identical(draw(f), draw(.plt_na_plot))
})

test_that("Previously ordered missingness counts keep tie order in both directions", {
  counts <- rep(seq_len(20L), each = 2L)
  d <- as.data.frame(stats::setNames(lapply(counts, function(k) c(rep(NA_integer_, k), seq_len(22L - k))),
                                    sprintf("g%03d", seq_along(counts))))
  f <- plt_na
  environment(f) <- list2env(list(order = function(x, ...) {
    if (identical(substitute(x), quote(counts))) stop("sorted an already ordered missingness summary")
    base::order(x, ...)
  }), parent = environment(f))
  run <- function(fn, x, direction) fn(x, output = "percentage", sort = direction)$data
  expect_identical(run(f, d, "asc"), run(plt_na, d, "asc"))
  rev_counts <- d[rev(seq_along(d))]
  names(rev_counts) <- names(d)
  expect_identical(run(f, rev_counts, "desc"), run(plt_na, rev_counts, "desc"))
})

test_that("An aligned missingness label map retains replacements and fallback names", {
  d <- data.frame(first = c(NA, NA, 1), second = c(1, NA, 2))
  labels <- c(first = "First", second = NA_character_)
  f <- plt_na
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(name.map)) && identical(i, names(labels)))
      stop("rematched the aligned missingness labels")
    call <- sys.call()
    call[[1L]] <- base::`[`
    eval(call, parent.frame())
  }), parent = environment(f))
  run <- function(fn) suppressMessages(fn(d, name.map = labels, output = "matrix"))
  expect_identical(run(f)$data, run(plt_na)$data)
  expect_setequal(levels(run(f)$data$label), c("First", "second"))
})

test_that("Already ordered missingness variables do not copy their entire name index", {
  d <- as.data.frame(stats::setNames(rep(list(c(NA_real_, 3, 7)), 60L), sprintf("p%03d", 1:60)))
  f <- plt_na
  environment(f) <- list2env(stats::setNames(list(function(x, ...) {
    index <- as.list(substitute(list(...)))[-1L]
    if (identical(substitute(x), quote(names(counts))) && identical(index, list(quote(ordering))))
      stop("gathered names in existing missingness order")
    base::`[`(x, ...)
  }), "["), parent = environment(f))
  run <- function(fn) suppressMessages(fn(d, output = "percentage"))$data
  expect_identical(run(f), run(plt_na))
})

test_that("Fully missing numeric and logical columns share the retained matrix mask", {
  n <- 1600L
  d <- data.frame(a = rep.int(NA_real_, n), b = rep.int(NA, n),
                  c = factor(rep.int(NA_character_, n)), mixed = rep(c(NA, 1), n / 2))
  f <- plt_na
  environment(f) <- list2env(list(.plt_na_plot = function(missing_data, ...) missing_data),
                             parent = environment(f))
  masks <- f(d, output = "matrix")
  expect_identical(unname(as.list(masks)), unname(lapply(d, is.na)))
  expect_length(unique(vapply(masks[c("a", "b", "c")], rlang::obj_address, "")), 1L)
  expect_false(identical(rlang::obj_address(masks$a), rlang::obj_address(masks$mixed)))
})

test_that("Percentage-only missingness can count wholly missing numeric columns without masks", {
  n <- 1600L
  d <- data.frame(x = rep.int(NA_real_, n), y = rep(c(NA_real_, -Inf), n / 2L))
  f <- plt_na
  environment(f) <- list2env(list(is.na = function(x) {
    if (is.numeric(x) && length(x) == n && all(base::is.na(x))) stop("built a missingness percentage mask")
    base::is.na(x)
  }), parent = environment(f))
  run <- function(fn) suppressMessages(fn(d, output = "percentage"))$data
  expect_identical(run(f), run(plt_na))
  expect_equal(sum(run(f)$num[run(f)$isna]), 2400)
})

test_that("Narrow missingness matrices reuse identical partial masks", {
  n <- 1200L
  mask <- rep(c(FALSE, TRUE), n / 2L)
  f <- .plt_na_plot
  environment(f) <- list2env(list(rbind = function(...) stop("bound duplicate narrow missingness columns")),
    parent = environment(f))
  for (count in 2:3) {
    keys <- LETTERS[seq_len(count)]
    d <- vctrs::new_data_frame(stats::setNames(rep(list(mask), count), keys), n = n)
    run <- function(fn) fn(d, NULL, keys, keys, stats::setNames(keys, keys),
      stats::setNames(keys, keys), c("red", "green", "blue"), "matrix", NULL)$data
    expect_identical(run(f), run(.plt_na_plot))
    expect_identical(run(f)$isna, rep(mask, each = count))
  }
})

test_that("Missing time percentages need no classed time masks", {
  n <- 1500L
  day <- structure(rep(c(NA_real_, NaN), n / 2L), class = "Date")
  elapsed <- structure(c(rep(NA_real_, n - 1L), 4), class = "difftime", units = "hours")
  d <- data.frame(day = day, elapsed = elapsed)
  f <- plt_na
  environment(f) <- list2env(list(is.na = function(x) {
    if (inherits(x, c("Date", "difftime"))) stop("created a time percentage missingness mask")
    base::is.na(x)
  }), parent = environment(f))
  out <- f(d, output = "percentage")$data
  expect_identical(out, plt_na(d, output = "percentage")$data)
  expect_equal(sort(out$pct[out$isna]), c((n - 1) / n * 100, 100))
})

test_that("Known missing matrix masks need no additional full numeric mask", {
  n <- 1400L
  d <- data.frame(first = factor(rep(NA_character_, n)), double = rep(NaN, n),
                  integer = rep(NA_integer_, n), observed = rep(c(NA_real_, -Inf), n / 2L))
  f <- plt_na
  environment(f) <- list2env(list(.plt_na_plot = function(missing_data, ...) missing_data,
    is.na = function(x) {
      if (is.numeric(x) && length(x) == n && all(base::is.na(x)))
        stop("allocated a second fully missing matrix mask")
      base::is.na(x)
    }), parent = environment(f))
  expect_identical(as.list(f(d, output = "matrix")), lapply(d, is.na))
})

test_that("Native missingness matrix masks use stored calendar and factor codes", {
  d <- data.frame(clock = hms::hms(seconds = c(11, NA, 39, 40)),
                  f = structure(c(1L, 2L, NA_integer_, 1L), levels = c("real", NA_character_),
                                class = "factor"))
  f <- plt_na
  environment(f) <- list2env(list(is.na = function(x) {
    if (inherits(x, c("factor", "hms")) && length(x) == nrow(d))
      stop("dispatched the native missingness matrix masks")
    base::is.na(x)
  }), parent = environment(f))
  draw <- function(fn) fn(d, output = "matrix", save = NULL)$data
  expect_identical(draw(f), draw(plt_na))
})

test_that("Calendar columns reuse an existing all missing matrix mask", {
  n <- 1360L
  d <- data.frame(a = factor(rep(NA_character_, n)),
                  date = structure(rep(NA_real_, n), class = "Date"),
                  clock = structure(rep(NA_real_, n), class = c("POSIXct", "POSIXt"), tzone = "UTC"))
  f <- plt_na
  environment(f) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(unclass(x))) && is.double(x) && length(x) == n)
      stop("allocated a second all-missing calendar mask")
    base::is.na(x)
  }), parent = environment(f))
  draw <- function(fn) fn(d, output = "matrix")$data
  expect_identical(draw(f), draw(plt_na))
})

test_that("Unmapped missingness labels keep the validated column names", {
  d <- setNames(as.data.frame(matrix(rep(c(1, NA, 2, 3), 450L), nrow = 4L)),
                paste0("variable", seq_len(450L)))
  f <- plt_na
  environment(f) <- list2env(list(anyDuplicated = function(x, ...) {
    if (identical(substitute(x), quote(display_labels))) stop("rechecked validated missingness labels")
    base::anyDuplicated(x, ...)
  }), parent = environment(f))
  expect_identical(f(d, output = "percentage")$data, plt_na(d, output = "percentage")$data)
})

test_that("Native percentage missing counts inspect each time class once", {
  n <- 1600L
  d <- data.frame(day = as.Date(rep(c(1, NA), n / 2L), origin = "2020-01-01"),
    time = as.difftime(rep(c(1, 2, NA, 3), n / 4L), units = "mins"))
  draw <- function() suppressMessages(plt_na(d, output = "percentage"))$data
  expected <- draw()
  count <- 0L
  check <- .native_time_na
  local_mocked_bindings(.native_time_na = function(x, ...) {
    if (inherits(x, c("Date", "difftime"))) count <<- count + 1L
    check(x, ...)
  }, .package = "UtilsR")
  expect_identical(draw(), expected)
  expect_identical(count, 2L)
})

test_that("Missingness plots extract ordinary factor codes once", {
  n <- 1400L
  fct <- structure(rep(c(NA_integer_, 2L, 1L, NA_integer_), n / 4L),
    levels = c("observed", NA_character_), class = "factor")
  d <- data.frame(status = fct)
  run <- function(f, output) suppressMessages(f(d, output = output))$data
  for (mode in c("matrix", "percentage")) {
    f <- plt_na
    times <- 0L
    environment(f) <- list2env(list(unclass = function(x) {
      if (is.factor(x) && length(x) == n) times <<- times + 1L
      base::unclass(x)
    }), parent = environment(f))
    expect_identical(run(f, mode), run(plt_na, mode))
    expect_identical(times, 1L)
  }
})

test_that("Time percentage plots do not repeat their raw missingness scan", {
  n <- 1024L
  data <- data.frame(time = as.POSIXct("2025-01-01", tz = "UTC") +
                                rep(c(0, NA_real_, 2, 3), n / 4L))
  original <- .native_time_na
  counted <- logical()
  local_mocked_bindings(.native_time_na = function(x, count = FALSE) {
    if (inherits(x, "POSIXct")) counted <<- c(counted, count)
    args <- list(x)
    if ("count" %in% names(formals(original))) args$count <- count
    do.call(original, args)
  }, .package = "UtilsR")
  plot <- suppressMessages(plt_na(data, output = "percentage"))
  expect_identical(counted, TRUE)
  expect_identical(plot$data$num, c(768L, 256L))
})

test_that("Aliased missing-data columns retain their separate labels with one row scan", {
  x <- rep(c(1L, NA_integer_, 3L, NA_integer_), 400L)
  d <- vctrs::new_data_frame(list(a = x, b = x))
  run <- function(fun, output) suppressMessages(fun(d, output = output))$data
  before <- lapply(c("matrix", "percentage"), function(output) run(plt_na, output))
  calls <- 0L
  f <- plt_na
  environment(f) <- list2env(list(is.na = function(x) {
    if (length(x) == nrow(d) && identical(x, d$a)) calls <<- calls + 1L
    base::is.na(x)
  }), parent = environment(f))
  for (i in 1:2) {
    calls <- 0L
    expect_identical(run(f, c("matrix", "percentage")[[i]]), before[[i]])
    expect_identical(calls, 1L)
  }
})

test_that("Shared factor columns reuse the missing scan and preserve separate labels", {
  x <- ordered(rep(c("low", NA, "high"), 450L))
  d <- vctrs::new_data_frame(list(one = x, two = x))
  f <- plt_na
  scans <- 0L
  environment(f) <- list2env(list(unclass = function(x) {
    if (is.factor(x) && length(x) == 1350L) {
      scans <<- scans + 1L
      if (scans > 1L) stop("rescanned a shared factor column")
    }
    base::unclass(x)
  }), parent = environment(f))
  reference <- suppressMessages(plt_na(d, output = "percentage"))
  result <- suppressMessages(f(d, output = "percentage"))
  expect_identical(result$data, reference$data)
  expect_identical(levels(result$data$label), names(d))
})

test_that("Missingness plots count a shared logical mask once", {
  x <- rep(c(1, NA_real_, 3), 440L)
  d <- vctrs::new_data_frame(list(left = x, right = x))
  f <- plt_na
  counted <- 0L
  environment(f) <- list2env(list(sum = function(..., na.rm = FALSE) {
    args <- list(...)
    if (length(args) == 1L && is.logical(args[[1L]]) && length(args[[1L]]) == nrow(d)) {
      counted <<- counted + 1L
      if (counted > 1L) stop("counted the same missingness mask twice")
    }
    base::sum(..., na.rm = na.rm)
  }), parent = environment(f))
  layers <- function(p) ggplot2::ggplot_build(p)$data
  expect_identical(layers(f(d, output = "matrix")), layers(plt_na(d, output = "matrix")))
  expect_identical(counted, 1L)
})

test_that("Native aliased dates reuse their inspection in missingness plots", {
  dates <- as.Date("2026-01-01") + seq_len(1300L)
  dates[c(3L, 6L)] <- NA
  d <- data.frame(first = dates, second = dates, complete = seq_along(dates))
  f <- plt_na
  views <- 0L
  time_na <- .native_time_na
  environment(f) <- list2env(list(.native_time_na = function(x, ...) {
    if (inherits(x, "Date")) views <<- views + 1L
    time_na(x, ...)
  }), parent = environment(f))
  expected <- plt_na(d, output = "percentage")
  actual <- f(d, output = "percentage")
  expect_identical(actual$data, expected$data)
  expect_identical(views, 1L)
  f(d, output = "matrix")
  expect_identical(views, 2L)
})

test_that("Shared missing matrix masks use one sentinel for native integer storage", {
  n <- 1400L
  d <- data.frame(first = factor(rep.int(NA_character_, n)), second = rep.int(NA_integer_, n), third = rep.int(NA, n))
  draw <- plt_na
  environment(draw) <- list2env(list(max = function(...) {
    if (identical(substitute(list(...))[[2L]], quote(-Inf))) stop("read a second native missingness sentinel")
    base::max(...)
  }, .plt_na_plot = function(missing_data, ...) missing_data), parent = environment(draw))
  expect_identical(unname(as.list(draw(d, output = "matrix"))), rep(list(rep.int(TRUE, n)), 3L))
})

test_that("The first all missing native column initializes one retained mask", {
  n <- 1400L
  d <- data.frame(a = rep(NA_integer_, n), b = rep(NaN, n),
    c = rep(c(NA_real_, Inf, -Inf, 1), length.out = n))
  f <- plt_na
  environment(f) <- list2env(list(.plt_na_plot = function(missing_data, ...) missing_data,
    is.na = function(x) {
      if (is.numeric(x) && length(x) == n && all(base::is.na(x)))
        stop("built the first wholly missing native column mask row by row")
      base::is.na(x)
    }), parent = environment(f))
  observed <- f(d, output = "matrix")
  expect_identical(as.list(observed), lapply(d, is.na))
  expect_true(rlang::is_reference(observed[["a"]], observed[["b"]]))
})

test_that("Missingness display sorts the count positions without matching names again", {
  n <- 125L
  labels <- c(paste0("col", rev(seq_len(n - 2L))), "\u00e9", "A")
  values <- lapply(seq_len(n), function(i) c(NA_integer_, if (i %% 2L) i else NA_integer_, i))
  d <- vctrs::new_data_frame(stats::setNames(values, labels))
  f <- plt_na
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(missing_counts)) && is.character(i))
      stop("matched sorted missingness names against the original count dictionary")
    base::"["(x, i, ...)
  }), parent = environment(f))
  for (direction in c("asc", "desc")) {
    expect_identical(f(d, output = "percentage", sort = direction)[["data"]],
                     plt_na(d, output = "percentage", sort = direction)[["data"]])
  }
})

test_that("Selected missingness masks reuse their original column positions", {
  d <- data.frame(none = 1:3, z = c(1, NA, 2), done = 1:3, a = c(NA, NA, 1))
  f <- plt_na
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (!missing(i) && identical(substitute(x), quote(missing_data)) && is.character(i))
      stop("matched missingness mask names after selecting columns")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  run <- function(fn) suppressMessages(fn(d, output = "matrix"))[["data"]]
  expect_identical(run(f), run(plt_na))
})

test_that("Missingness plots know empty factor dictionary masks directly", {

  n <- 1050L
  d <- data.frame(f = factor(rep.int(NA_character_, n)), id = seq_len(n))
  f <- plt_na
  environment(f) <- list2env(list(unclass = function(x) {
    if (is.factor(x) && nlevels(x) == 0L && length(x) == n)
      stop("extracted all codes from a missing factor without levels")
    base::unclass(x)
  }), parent = environment(f))
  draw <- function(fn) suppressMessages(fn(d, output = "matrix"))[["data"]]
  expect_identical(draw(f), draw(plt_na))
  expect_true(all(draw(f)$isna))

})

test_that("Missingness matrix labels reuse the unchanged column order", {

  d <- data.frame(a = c(1, NA, 3), b = c(1, NA, 3), c = c(1, NA, 3))
  f <- .plt_na_plot
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (!missing(i) && identical(substitute(x), quote(variable_keys)) && is.character(i))
      stop("looked up matrix labels already in the source column order")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  main <- plt_na
  environment(main) <- list2env(list(.plt_na_plot = f), parent = environment(main))
  draw <- function(fn) suppressMessages(fn(d, output = "matrix"))[["data"]]
  expect_identical(draw(main), draw(plt_na))

})

test_that("Retained wholly missing masks provide their row count directly", {
  n <- 1560L
  d <- data.frame(left = rep.int(NA_integer_, n),
                  partial = rep(c(NA_real_, 1), n / 2L),
                  right = rep.int(NA_real_, n))
  reference <- plt_na
  environment(reference) <- list2env(list(.plt_na_plot = function(missing_data, missing_summary, ...) {
    list(mask = missing_data, counts = missing_summary)
  }), parent = environment(reference))
  f <- reference
  environment(f) <- list2env(list(sum = function(x, ...) {
    if (identical(substitute(x), quote(mask)) && length(x) == n && all(x))
      stop("counted every row of a wholly missing mask")
    base::sum(x, ...)
  }), parent = environment(reference))
  out <- f(d, output = "both")
  expect_identical(out, reference(d, output = "both"))
  expect_identical(out$counts$num[out$counts$isna], c(n, n %/% 2L, n))
  expect_true(rlang::is_reference(out$mask$left, out$mask$right))
})

test_that("A present last entry excludes a wholly missing plot column", {
  f <- plt_na
  environment(f) <- list2env(list("all" = function(x, ...) {
    if (identical(substitute(x), quote(mask)) && length(x) == 1400L) stop("performed redundant work")
    base::"all"(x, ...)
  }), parent = environment(f))
  local_mocked_bindings(.plt_na_plot = function(missing_data, ...) missing_data)
  x <- c(rep(NA_character_, 1399L), "present")
  out <- f(data.frame(x = x), output = "matrix")
  expect_identical(out[["x"]], is.na(x))
})

test_that("Opposing summary count endpoints avoid a signed order allocation", {
  counts <- rep(seq_len(20L), each = 2L)
  d <- as.data.frame(stats::setNames(lapply(counts, function(k) c(rep(NA_integer_, k), seq_len(22L - k))),
                                    sprintf("v%03d", seq_along(counts))))
  f <- plt_na
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(counts)) && length(x) == ncol(d)) stop("performed redundant work")
    base::"-"(x, ...)
  }), parent = environment(f))
  run <- function(fn) fn(d, output = "percentage", sort = "desc")$data
  expect_identical(run(f), run(plt_na))
})

test_that("Stop empty-factor checks at an observed interior category", {
  f <- plt_na
  environment(f) <- list2env(list("max" = function(x, ...) {
    if (identical(substitute(x), quote(0L))) stop("redundant max call")
    base::`max`(x, ...)
  }), parent = environment(f))
  d <- data.frame(g = factor(c(NA, rep(1L, 1200L), NA)))
  run <- function(fun) {
    environment(fun) <- list2env(list(.plt_na_plot = function(missing_data, missing_summary, ...) {
      list(missing_data, missing_summary, ...)
    }), parent = environment(fun))
    fun(d, output = "matrix")
  }
  expect_identical(run(f), run(plt_na))
})

test_that("Reject a fully missing numerical mask from its midpoint", {
  f <- plt_na
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(Inf))) stop("redundant min call")
    base::`min`(x, ...)
  }), parent = environment(f))
  d <- data.frame(x = c(NA, rep(3, 1200L), NA))
  run <- function(fun) {
    environment(fun) <- list2env(list(.plt_na_plot = function(missing_data, missing_summary, ...) {
      list(missing_data, missing_summary, ...)
    }), parent = environment(fun))
    fun(d, output = "matrix")
  }
  expect_identical(run(f), run(plt_na))
})

test_that("Reuse missing boundary codes when inspecting factor masks", {
  f <- plt_na
  environment(f) <- list2env(list("anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(codes))) stop("redundant anyNA call")
    base::`anyNA`(x, ...)
  }), parent = environment(f))
  d <- data.frame(g = factor(c(rep('a', 2048L), NA)))
  run <- function(fun) {
    environment(fun) <- list2env(list(.plt_na_plot = function(missing_data, missing_summary, ...) {
      list(missing_data, missing_summary, ...)
    }), parent = environment(fun))
    fun(d, output = "matrix")
  }
  expect_identical(run(f), run(plt_na))
})

test_that("Use a missing last native observation to skip a full presence check", {
  f <- plt_na
  environment(f) <- list2env(list("anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant anyNA call")
    base::`anyNA`(x, ...)
  }), parent = environment(f))
  d <- data.frame(x = c(rep("present", 1400L), NA))
  run <- function(fun) {
    environment(fun) <- list2env(list(.plt_na_plot = function(missing_data, missing_summary, ...) {
      list(missing_data, missing_summary, ...)
    }), parent = environment(fun))
    fun(d, output = "matrix")
  }
  expect_identical(run(f), run(plt_na))
})

test_that("Certify missing integer dates with a single bound", {
  f <- plt_na
  environment(f) <- list2env(list("max" = function(x, ...) {
    if (identical(substitute(x), quote(-Inf))) stop("redundant max call")
    base::`max`(x, ...)
  }), parent = environment(f))
  d <- data.frame(blank = rep(NA, 1600L), day = structure(rep(NA_integer_, 1600L), class = "Date"))
  run <- function(fun) {
    environment(fun) <- list2env(list(.plt_na_plot = function(missing_data, missing_summary, ...) {
      list(missing_data, missing_summary, ...)
    }), parent = environment(fun))
    fun(d, output = "matrix")
  }
  expect_identical(run(f), run(plt_na))
})

test_that("Exclude partial character masks from complete-mask reductions", {
  f <- plt_na
  environment(f) <- list2env(list("all" = function(x, ...) {
    if (identical(substitute(x), quote(mask))) stop("redundant all call")
    base::`all`(x, ...)
  }), parent = environment(f))
  d <- data.frame(x = c(NA, rep("alpha", 1500L), NA))
  run <- function(fun) {
    environment(fun) <- list2env(list(.plt_na_plot = function(missing_data, missing_summary, ...) {
      list(missing_data, missing_summary, ...)
    }), parent = environment(fun))
    fun(d, output = "matrix")
  }
  expect_identical(run(f), run(plt_na))
})

test_that("Use the known mask size for short fully missing columns", {
  f <- plt_na
  environment(f) <- list2env(list("sum" = function(x, ...) {
    if (identical(substitute(x), quote(mask))) stop("redundant sum call")
    base::`sum`(x, ...)
  }), parent = environment(f))
  d <- data.frame(x = rep(NA, 6L), y = rep(NA_real_, 6L))
  run <- function(fun) {
    environment(fun) <- list2env(list(.plt_na_plot = function(missing_data, missing_summary, ...) {
      list(missing_data, missing_summary, ...)
    }), parent = environment(fun))
    fun(d, output = "matrix")
  }
  expect_identical(run(f), run(plt_na))
})

test_that("Select all missing variable names without copying them by position", {
  f <- plt_na
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(names(missing_counts))) && !missing(i) && identical(substitute(i), quote(missing_at))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(x = c(NA, 1, NA), y = c(1, NA, 1))
  run <- function(fun) {
    environment(fun) <- list2env(list(.plt_na_plot = function(missing_data, missing_summary, ...) {
      list(missing_data, missing_summary, ...)
    }), parent = environment(fun))
    fun(d, output = "matrix")
  }
  expect_identical(run(f), run(plt_na))
})

test_that("Pass complete missingness mask lists directly to the matrix plot", {
  f <- plt_na
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(missing_data)) && !missing(i) && identical(substitute(i), quote(missing_at))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(x = c(NA, 1, NA), y = c(1, NA, 1))
  run <- function(fun) {
    environment(fun) <- list2env(list(.plt_na_plot = function(missing_data, missing_summary, ...) {
      list(missing_data, missing_summary, ...)
    }), parent = environment(fun))
    fun(d, output = "both")
  }
  expect_identical(run(f), run(plt_na))
})

test_that("Avoid testing an entire time column with a present midpoint for emptiness", {
  f <- plt_na
  environment(f) <- list2env(list("min" = function(x, y, ...) {
    if (identical(substitute(x), quote(Inf)) && identical(substitute(y), quote(raw))) stop("redundant min call")
    if (missing(y)) base::min(x, ...) else base::min(x, y, ...)
  }), parent = environment(f))
  d <- data.frame(blank = rep(NA, 1202L), day = structure(c(NA, rep(12, 1200L), NA), class = "Date"))
  run <- function(fun) {
    environment(fun) <- list2env(list(.plt_na_plot = function(missing_data, missing_summary, ...) {
      list(missing_data, missing_summary, ...)
    }), parent = environment(fun))
    fun(d, output = "matrix")
  }
  expect_identical(run(f), run(plt_na))
})

test_that("Keep original labels when a missingness map has no replacements", {
  f <- plt_na
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(x)) && !missing(i) && identical(substitute(i), quote(missing))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(z = c(1, NA, 1), a = c(NA, 1, NA))
  run <- function(fun) {
    environment(fun) <- list2env(list(.plt_na_plot = function(missing_data, missing_summary, ...) {
      list(missing_data, missing_summary, ...)
    }), parent = environment(fun))
    fun(d, output = "both", name.map = c(other = "OTHER"))
  }
  expect_identical(run(f), run(plt_na))
})

test_that("Reuse single-column missing counts without subsetting", {
  f <- plt_na
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(missing_counts))) stop("redundant [ call")
    base::`[`(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(x = c(1, NA, 2))
  run <- function(fun) {
    environment(fun) <- list2env(list(.plt_na_plot = function(missing_data, missing_summary, ...) {
      list(missing_data, missing_summary, ...)
    }), parent = environment(fun))
    fun(d, output = "percentage")
  }
  expect_identical(run(f), run(plt_na))
})

test_that("Apply the missing name permutation directly to complete selections", {
  f <- plt_na
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(missing_at)) && !missing(i) && identical(substitute(i), quote(order(missing_vars, method = "radix")))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(z = c(1, NA, 1), a = c(NA, 1, NA))
  run <- function(fun) {
    environment(fun) <- list2env(list(.plt_na_plot = function(missing_data, missing_summary, ...) {
      list(missing_data, missing_summary, ...)
    }), parent = environment(fun))
    fun(d, output = "both")
  }
  expect_identical(run(f), run(plt_na))
})

test_that("Read a single missingness count directly as both bounds", {
  f <- plt_na
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(counts))) stop("redundant min call")
    base::`min`(x, ...)
  }), parent = environment(f))
  d <- data.frame(x = c(1, NA, 2), y = 1:3)
  run <- function(fun) {
    environment(fun) <- list2env(list(.plt_na_plot = function(missing_data, missing_summary, ...) {
      list(missing_data, missing_summary, ...)
    }), parent = environment(fun))
    fun(d, output = "percentage")
  }
  expect_identical(run(f), run(plt_na))
})

test_that("Order two missingness bars by a direct comparison", {
  f <- plt_na
  environment(f) <- list2env(list("order" = function(x, ...) {
    if (identical(substitute(x), quote(counts))) stop("redundant order call")
    base::`order`(x, ...)
  }), parent = environment(f))
  d <- data.frame(z = c(1, NA, 1), a = c(NA, 1, NA))
  run <- function(fun) {
    environment(fun) <- list2env(list(.plt_na_plot = function(missing_data, missing_summary, ...) {
      list(missing_data, missing_summary, ...)
    }), parent = environment(fun))
    fun(d, output = "percentage", sort = "asc")
  }
  expect_identical(run(f), run(plt_na))
})

test_that("Skip duplicate label checks for a single missing variable", {
  f <- plt_na
  environment(f) <- list2env(list("anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(display_labels))) stop("redundant anyDuplicated call")
    base::`anyDuplicated`(x, ...)
  }), parent = environment(f))
  d <- data.frame(x = c(1, NA, 2))
  run <- function(fun) {
    environment(fun) <- list2env(list(.plt_na_plot = function(missing_data, missing_summary, ...) {
      list(missing_data, missing_summary, ...)
    }), parent = environment(fun))
    fun(d, output = "both", name.map = c(x = "X"))
  }
  expect_identical(run(f), run(plt_na))
})

test_that("Keep complete missing column names in summary order", {
  f <- plt_na
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(names(counts))) && !missing(i) && identical(substitute(i), quote(columns))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(x = rep(NA, 8L), y = rep(NA_integer_, 8L))
  run <- function(fun) {
    environment(fun) <- list2env(list(.plt_na_plot = function(missing_data, missing_summary, ...) {
      list(missing_data, missing_summary, ...)
    }), parent = environment(fun))
    fun(d, output = "percentage")
  }
  expect_identical(run(f), run(plt_na))
})

test_that("Reuse summary label codes for wholly missing variables", {
  f <- plt_na
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(codes)) && !missing(i) && identical(substitute(i), quote(columns))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(x = rep(NA, 8L), y = rep(NA_integer_, 8L))
  run <- function(fun) {
    environment(fun) <- list2env(list(.plt_na_plot = function(missing_data, missing_summary, ...) {
      list(missing_data, missing_summary, ...)
    }), parent = environment(fun))
    fun(d, output = "both_reverse")
  }
  expect_identical(run(f), run(plt_na))
})

test_that("Use the self-inverse two-bar permutation in missingness summaries", {
  f <- plt_na
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(ordering))) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  }), parent = environment(f))
  d <- data.frame(z = c(1, NA, 1), a = c(NA, 1, NA))
  run <- function(fun) {
    environment(fun) <- list2env(list(.plt_na_plot = function(missing_data, missing_summary, ...) {
      list(missing_data, missing_summary, ...)
    }), parent = environment(fun))
    fun(d, output = "percentage", sort = "asc")
  }
  expect_identical(run(f), run(plt_na))
})

test_that("Assemble equal missingness pairs from a single count", {
  f <- plt_na
  environment(f) <- list2env(list("rbind" = function(x, ...) {
    if (identical(substitute(x), quote(n_rows - counts))) stop("redundant rbind call")
    base::`rbind`(x, ...)
  }), parent = environment(f))
  d <- data.frame(x = c(NA, 2, 3), y = c(0, NA, 1), z = c(0, 1, NA))
  run <- function(fun) {
    environment(fun) <- list2env(list(.plt_na_plot = function(missing_data, missing_summary, ...) {
      list(missing_data, missing_summary, ...)
    }), parent = environment(fun))
    fun(d, output = "percentage")
  }
  expect_identical(run(f), run(plt_na))
})
