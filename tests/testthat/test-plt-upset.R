bmi_missing_data <- function() {
  data.frame(
    BMI_1 = c(1, NA, 3, 4, NA, 6),
    BMI_2 = c(NA, 2, NA, 4, NA, 6),
    BMI_3 = c(1, 2, NA, NA, NA, 6),
    other = c(NA, 2, 3, 4, 5, 6)
  )
}

render_upset <- function(plot) {
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  print(plot)
}

test_that("Venn style controls fail before invoking the plotting backend", {
  skip_if_not_installed("ggVennDiagram")
  sets <- list(A = 1:2, B = 2:3)
  testthat::local_mocked_bindings(ggVennDiagram = function(...) stop("plot backend reached"), .package = "ggVennDiagram")
  for (arg in c("label_size", "label_alpha", "edge.size", "set.name.size", "venn.alpha")) {
    for (bad in list(-1, matrix(.5), structure(.5, class = "encoded"))) {
      args <- c(list(data = sets, output = "venn"), stats::setNames(list(bad), arg))
      expect_error(do.call("plt_upset", args), arg, fixed = TRUE)
    }
  }
  expect_error(plt_upset(sets, output = "venn", label = "none", label_size = stop("inactive"),
    label_alpha = stop("inactive")), "plot backend reached")
  expect_s3_class(plt_upset(sets, output = "data", label_size = stop("inactive")), "data.frame")
})

test_that("plt_upset rejects more than sixteen sets before enumerating regions", {
  skip_if_not_installed("ggVennDiagram")
  testthat::local_mocked_bindings(
    process_region_data = function(...) stop("region backend reached"),
    .package = "ggVennDiagram")
  sets <- stats::setNames(rep(list(1:2), 17), paste0("S", 1:17))
  for (output in c("data", "upset", "both", "all")) {
    expect_error(suppressMessages(plt_upset(sets, output = output)), "at most 16 sets")
  }
  frame <- as.data.frame(stats::setNames(rep(list(c("Yes", "No")), 17), names(sets)))
  expect_error(plt_upset(frame, vars = names(frame), output = "data"), "at most 16 sets")
  result <- plt_upset(sets[1:16], output = "data")
  expect_length(levels(result$intersect_group), 2^16)
  expect_identical(as.character(result$intersect_group),
                   rep(paste0("S", 1:16, collapse = "/"), 2))
  expect_error(plt_upset(sets, output = "venn"), "2 to 7 sets")
})

test_that("plt_upset retains unobserved combination levels below the set limit", {
  skip_if_not_installed("ggVennDiagram")
  result <- plt_upset(list(A = 1:2, B = 1:2), output = "data")
  expect_setequal(levels(result$intersect_group), c("A", "B", "A/B", "None"))
  expect_identical(as.character(result$intersect_group), c("A/B", "A/B"))
})

test_that("data-only intersection levels retain count order and colliding labels", {
  skip_if_not_installed("ggVennDiagram")
  data <- data.frame(A = c("Yes", "Yes", "Yes", "No", "No", "No"),
                     B = c("Yes", "Yes", "No", "Yes", "No", "No"),
                     C = c("No", "No", "No", "No", "Yes", "No"))
  result <- plt_upset(data, vars = names(data), output = "data",
                      set.labels = c(A = "None", B = "None", C = "None/None"))
  expect_identical(as.character(result$intersect_group),
                   c("None/None.1", "None/None.1", "None", "None.1", "None/None", "None.2"))
  expect_identical(levels(result$intersect_group),
                   c("None/None.1", "None", "None.1", "None/None", "None/None/None",
                     "None/None/None.1", "None/None/None/None", "None.2"))
  expect_identical(result[names(data)], data)
})

test_that("data-only grouping preserves every observed membership pattern", {
  skip_if_not_installed("ggVennDiagram")
  states <- expand.grid(rep(list(c(FALSE, TRUE)), 8L))
  names(states) <- paste0("S", seq_len(ncol(states)))
  data <- as.data.frame(lapply(states, function(x) ifelse(x, "Yes", "No")))
  result <- plt_upset(data, vars = names(data), output = "data")
  expected <- apply(states, 1L, function(row) {
    if (any(row)) paste(names(states)[row], collapse = "/") else "None"
  })
  expect_identical(as.character(result$intersect_group), unname(expected))
  expect_length(levels(result$intersect_group), 2^8)
  expect_true(all(table(result$intersect_group) == 1L))
  expect_identical(result[names(data)], data)
})

test_that("data-only output rejects saving before region calculations", {
  skip_if_not_installed("ggVennDiagram")
  testthat::local_mocked_bindings(
    process_region_data = function(...) stop("region backend reached"),
    .package = "ggVennDiagram")
  expect_error(plt_upset(list(A = 1:2, B = 2:3), output = "data",
                         save = list(filename = "unused.pdf")), "no plot")
})

test_that("plt_upset plots missing-value membership", {
  skip_if_not_installed("ggVennDiagram")

  plot <- plt_upset(
    bmi_missing_data(),
    vars = c("BMI_1", "BMI_2", "BMI_3"),
    levels = NA,
    output = "upset"
  )

  expect_s3_class(plot, "upset_plot")
  expect_silent(render_upset(plot))
})

test_that("plt_upset assigns the expected missing-value intersections", {
  skip_if_not_installed("ggVennDiagram")

  result <- plt_upset(
    bmi_missing_data(),
    vars = c("BMI_1", "BMI_2", "BMI_3"),
    levels = NA,
    output = "data"
  )

  expect_equal(
    as.character(result$intersect_group),
    c(
      "BMI_2",
      "BMI_1",
      "BMI_2/BMI_3",
      "BMI_3",
      "BMI_1/BMI_2/BMI_3",
      "None"
    )
  )
})

test_that("plt_upset limits missing-value intersections to vars", {
  skip_if_not_installed("ggVennDiagram")

  result <- plt_upset(
    bmi_missing_data(),
    vars = c("BMI_1", "BMI_2"),
    levels = NA,
    output = "data"
  )

  expect_identical(as.character(result$intersect_group[1]), "BMI_2")
  expect_length(
    grep("other", levels(result$intersect_group), fixed = TRUE),
    0L
  )
})

test_that("plt_upset supports missing values across column types", {
  skip_if_not_installed("ggVennDiagram")

  data <- data.frame(
    numeric = c(1, NA, 3, 4),
    character = c("a", "b", NA, "d"),
    factor = factor(c("x", "y", "z", NA))
  )
  original <- data

  result <- plt_upset(
    data,
    vars = names(data),
    levels = NA,
    output = "data"
  )

  expect_equal(
    as.character(result$intersect_group),
    c("None", "numeric", "character", "factor")
  )
  expect_identical(data, original)
})

test_that("plt_upset hides zero intersections and preserves value membership", {
  skip_if_not_installed("ggVennDiagram")

  missing_plot <- plt_upset(
    bmi_missing_data(),
    vars = c("BMI_1", "BMI_2", "BMI_3"),
    levels = NA,
    output = "upset"
  )
  intersections <- unique(missing_plot$plotlist[[2]]$data[c("name", "size")])

  expect_equal(nrow(intersections), 5L)
  expect_gt(min(intersections$size), 0L)

  binary <- data.frame(
    A = c("Yes", "No", "Yes"),
    B = c("No", "Yes", "Yes")
  )
  result <- plt_upset(binary, vars = c("A", "B"), output = "data")

  expect_equal(as.character(result$intersect_group), c("A", "B", "A/B"))
})

test_that("plt_upset saves its plot, the combined one for all, and nothing for data", {
  skip_if_not_installed("ggVennDiagram")
  skip_if_not_installed("RegR")
  capture_save_output <- function(expr) {
    printed <- utils::capture.output(messages <- cli::cli_fmt(force(expr)))
    c(printed, messages)
  }
  withr::local_pdf(withr::local_tempfile(fileext = ".pdf"))
  expect_identical(tail(names(formals(plt_upset)), 1), "save")
  f <- withr::local_tempfile(fileext = ".pdf")
  for (output in c("venn", "upset", "both")) {
    out <- capture_save_output(p <- suppressWarnings(plt_upset(
      bmi_missing_data(), vars = c("BMI_1", "BMI_2", "BMI_3"), levels = NA,
      output = output, save = list(filename = f))))
    expect_saved_at_plot_size(out, p)
  }
  out <- capture_save_output(res <- suppressWarnings(plt_upset(
    bmi_missing_data(), vars = c("BMI_1", "BMI_2", "BMI_3"), levels = NA,
    output = "all", save = list(filename = f))))
  expect_saved_at_plot_size(out, res$combined)
  expect_error(plt_upset(bmi_missing_data(), vars = c("BMI_1", "BMI_2", "BMI_3"),
                         levels = NA, output = "data",
                         save = list(filename = f)), "no plot")
})

test_that("plt_upset recognizes original missing values without coercion", {
  skip_if_not_installed("ggVennDiagram")
  skip_if_not_installed("haven")
  columns <- list(
    numeric = c(1, NA_real_, NaN, 4),
    spss = haven::labelled_spss(c(1, 99, 98, NA), na_values = 99,
                               na_range = c(97, 98)),
    explicit_na = structure(c(1L, 2L, NA_integer_, 1L),
                            levels = c("x", NA_character_), class = "factor"),
    complex = c(1i, NA_complex_, NaN + 1i, 2i),
    time = as.POSIXlt(c("2026-01-01", NA, "2026-01-03", NA), tz = "UTC"),
    span = as.difftime(c(1, NA, 3, NA), units = "days")
  )
  for (column in columns) {
    data <- data.frame(B = rep("No", 4))
    data[["A"]] <- column
    original <- data
    result <- plt_upset(data, c("A", "B"), levels = NA, output = "data")
    expect_identical(as.character(result$intersect_group),
                     ifelse(is.na(column), "A", "None"))
    expect_identical(result$A, column)
    expect_identical(data, original)
  }
  mixed <- data.frame(A = c("Yes", NA, "No"), B = c("No", "Yes", NA))
  result <- plt_upset(mixed, c("A", "B"), levels = c("Yes", NA), output = "data")
  expect_identical(as.character(result$intersect_group), c("A", "A/B", "B"))
})

test_that("plt_upset matches temporal members without rounding their values", {
  skip_if_not_installed("ggVennDiagram")
  skip_if_not_installed("lubridate")
  numbers <- c(1, 1 + .Machine$double.eps, NA_real_)
  instants <- as.POSIXct(numbers, origin = "1970-01-01", tz = "UTC")
  columns <- list(
    Date = structure(numbers, class = "Date"),
    POSIXct = instants,
    POSIXlt = as.POSIXlt(instants),
    difftime = as.difftime(numbers, units = "secs"),
    Duration = lubridate::dseconds(numbers),
    Period = lubridate::seconds(numbers),
    Interval = lubridate::interval(instants, instants + 1)
  )
  for (key in names(columns)) {
    values <- columns[[key]]
    data <- data.frame(B = rep("No", 3))
    data[["A"]] <- values
    original <- data
    selected <- if (key == "POSIXlt") as.POSIXct(values) else values
    for (include_na in c(FALSE, TRUE)) {
      result <- plt_upset(data, c("A", "B"),
                          levels = selected[if (include_na) c(1, 3) else 1],
                          output = "data")
      expect_identical(as.character(result$intersect_group),
                       c("A", "None", if (include_na) "A" else "None"),
                       info = key)
      expect_identical(result$A, values)
      expect_identical(data, original)
    }
  }
})

test_that("plt_upset matches temporal members across time zones and units", {
  skip_if_not_installed("ggVennDiagram")
  instants <- as.POSIXct(c(1, 2, NA), origin = "1970-01-01", tz = "UTC")
  other_zone <- instants[1]
  attr(other_zone, "tzone") <- "America/New_York"
  cases <- list(
    list(values = instants, selected = other_zone),
    list(values = as.POSIXlt(instants), selected = other_zone),
    list(values = instants, selected = as.POSIXlt(other_zone)),
    list(values = as.difftime(c(1, 60, NA), units = "mins"),
         selected = as.difftime(60, units = "secs"))
  )
  for (case in cases) {
    data <- data.frame(B = rep("No", 3))
    data[["A"]] <- case$values
    result <- plt_upset(data, c("A", "B"), levels = case$selected, output = "data")
    expect_identical(as.character(result$intersect_group), c("A", "None", "None"))
    expect_identical(result$A, case$values)
  }
})

test_that("plt_upset plot counts retain exact temporal membership", {
  skip_if_not_installed("ggVennDiagram")
  data <- data.frame(
    A = as.difftime(c(1, 1 + .Machine$double.eps, 1), units = "secs"),
    B = as.difftime(c(1 + .Machine$double.eps, 1, 1), units = "secs")
  )
  result <- suppressMessages(plt_upset(data, c("A", "B"),
                                      levels = as.difftime(1, units = "secs"),
                                      output = "all"))
  expect_identical(as.character(result$data$intersect_group), c("A", "B", "A/B"))
  intersections <- unique(result$upset$plotlist[[2]]$data[c("name", "size")])
  expect_equal(nrow(intersections), 3L)
  expect_equal(sort(intersections$size), rep(1, 3))
  expect_no_warning(render_upset(result$combined))
})

test_that("plt_upset retains calendar components and explicit text membership", {
  skip_if_not_installed("ggVennDiagram")
  skip_if_not_installed("lubridate")
  periods <- lubridate::period(months = c(1, 0, NA), days = c(0, 30, NA))
  data <- data.frame(B = rep("No", 3))
  data[["A"]] <- periods
  result <- plt_upset(data, c("A", "B"), levels = periods[1], output = "data")
  expect_identical(as.character(result$intersect_group), c("A", "None", "None"))
  dates <- structure(c(1, 1 + .Machine$double.eps, NA_real_), class = "Date")
  data[["A"]] <- dates
  result <- plt_upset(data, c("A", "B"), levels = as.character(dates[1]), output = "data")
  expect_identical(as.character(result$intersect_group), c("A", "A", "None"))
})

test_that("plt_upset handles zero and empty temporal membership selections", {
  skip_if_not_installed("ggVennDiagram")
  numbers <- c(-0, 0, .Machine$double.eps, NA_real_)
  columns <- list(
    structure(numbers, class = "Date"),
    as.POSIXct(numbers, origin = "1970-01-01", tz = "UTC"),
    as.difftime(numbers, units = "secs")
  )
  for (values in columns) {
    data <- data.frame(B = rep("No", 4))
    data[["A"]] <- values
    selections <- list(values[1], values[4], values[FALSE])
    expected <- list(c("A", "A", "None", "None"), c("None", "None", "None", "A"),
                     rep("None", 4))
    for (i in seq_along(selections)) {
      result <- plt_upset(data, c("A", "B"), levels = selections[[i]], output = "data")
      expect_identical(as.character(result$intersect_group), expected[[i]])
      expect_identical(result[names(data)], data)
    }
    data <- data[FALSE, , drop = FALSE]
    result <- plt_upset(data, c("A", "B"), levels = values[1], output = "data")
    expect_equal(nrow(result), 0L)
    expect_identical(result[names(data)], data)
  }
})

test_that("plt_upset restores serialized temporal membership methods", {
  skip_if_not_installed("ggVennDiagram")
  skip_if_not_installed("lubridate")
  numbers <- c(1, 1 + .Machine$double.eps, NA_real_)
  instants <- as.POSIXct(numbers, origin = "1970-01-01", tz = "UTC")
  fixture <- withr::local_tempfile(fileext = ".rds")
  script <- withr::local_tempfile(fileext = ".R")
  columns <- list(
    lubridate::dseconds(numbers), lubridate::seconds(numbers),
    lubridate::interval(instants, instants + 1)
  )
  saveRDS(lapply(columns, function(values) {
    list(values = values, selected = values[c(1, 3)])
  }), fixture)
  quote_r <- function(x) paste(deparse(x), collapse = "\n")
  writeLines(c(
    "options(device = function(...) grDevices::pdf(NULL, ...))",
    paste0(".libPaths(", quote_r(.libPaths()), ")"),
    "env <- new.env(parent = globalenv()); env[['%||%']] <- rlang::`%||%`",
    paste0("env[['.native_time_na']] <- ", quote_r(.native_time_na)),
    paste0("sys.source(", quote_r(file.path(getNamespaceInfo(asNamespace("UtilsR"), "path"),
                                          "R/plt_cat.R")), ", envir = env)"),
    paste0("sys.source(", quote_r(file.path(getNamespaceInfo(asNamespace("UtilsR"), "path"),
                                          "R/plt_upset.R")), ", envir = env)"),
    paste0("fixture <- readRDS(", quote_r(fixture), ")"),
    "stopifnot(!'lubridate' %in% loadedNamespaces())",
    "for (case in fixture) {",
    "  data <- data.frame(B = rep('No', 3)); data[['A']] <- case[['values']]",
    "  res <- env[['plt_upset']](data, c('A', 'B'), levels = case[['selected']], output = 'data', colors = 'red')",
    "  stopifnot(identical(as.character(res[['intersect_group']]), c('A', 'None', 'A')))",
    "  stopifnot(identical(res[['A']], case[['values']]))",
    "}"
  ), script)
  output <- system2(file.path(R.home("bin"), "Rscript"),
                    c("--vanilla", shQuote(script)), stdout = TRUE, stderr = TRUE)
  expect_null(attr(output, "status"), info = paste(output, collapse = "\n"))
})

test_that("plt_upset restores serialized set-membership methods", {
  skip_if_not_installed("ggVennDiagram")
  skip_if_not_installed("bit64")
  skip_if_not_installed("haven")
  fixture <- withr::local_tempfile(fileext = ".rds")
  script <- withr::local_tempfile(fileext = ".R")
  saveRDS(list(
    integer64 = bit64::as.integer64(c("9007199254740993", NA, "9007199254740994")),
    spss = haven::labelled_spss(c(1, 99, NA_real_), na_values = 99)
  ), fixture)
  quote_r <- function(x) paste(deparse(x), collapse = "\n")
  writeLines(c(
    "options(device = function(...) grDevices::pdf(NULL, ...))",
    paste0(".libPaths(", quote_r(.libPaths()), ")"),
    "env <- new.env(parent = globalenv()); env[['%>%']] <- dplyr::`%>%`",
    paste0("sys.source(", quote_r(file.path(getNamespaceInfo(asNamespace("UtilsR"), "path"),
                                          "R/plt_upset.R")), ", envir = env)"),
    paste0("fixture <- readRDS(", quote_r(fixture), ")"),
    "stopifnot(!'bit64' %in% loadedNamespaces(), !'haven' %in% loadedNamespaces())",
    "for (key in names(fixture)) {",
    "  data <- data.frame(B = rep('No', 3)); data[['A']] <- fixture[[key]]",
    "  res <- env[['plt_upset']](data, c('A', 'B'), levels = NA, output = 'data', colors = 'red')",
    "  expected <- if (key == 'integer64') c('None', 'A', 'None') else c('None', 'A', 'A')",
    "  stopifnot(identical(as.character(res[['intersect_group']]), expected))",
    "}"
  ), script)
  output <- system2(file.path(R.home("bin"), "Rscript"),
                    c("--vanilla", shQuote(script)), stdout = TRUE, stderr = TRUE)
  expect_null(attr(output, "status"), info = paste(output, collapse = "\n"))
})

test_that("plt_upset preserves input row-index columns and element identities", {
  skip_if_not_installed("ggVennDiagram")
  data <- data.frame(A = c("Yes", "No", "Yes"), B = c("No", "Yes", "Yes"),
                     .row_id = c("keep1", "keep2", "keep3"))
  original <- data
  result <- plt_upset(data, c("A", "B"), output = "data")
  expect_identical(result[names(data)], data)
  expect_identical(data, original)
  result <- plt_upset(list(.element = c("gene1", "gene2"),
                           .element.1 = c("gene2", "gene3")), output = "data")
  expect_identical(result$.element.2, c("gene1", "gene2", "gene3"))
  expect_identical(result$.element, c("Yes", "Yes", "No"))
  expect_identical(result$.element.1, c("No", "Yes", "Yes"))
})

test_that("plt_upset distinguishes colliding set and intersection labels", {
  skip_if_not_installed("ggVennDiagram")
  result <- plt_upset(list(None = "x", B = "y"), output = "data")
  expect_identical(as.character(result$intersect_group), c("None", "B"))
  expect_identical(tail(levels(result$intersect_group), 1L), "None.1")
  result <- plt_upset(list(A = "x", B = "y", "A/B" = "z"), output = "data")
  expect_identical(as.character(result$intersect_group), c("A", "B", "A/B"))
  expect_identical(anyDuplicated(levels(result$intersect_group)), 0L)
  result <- plt_upset(list(A = "x", B = "y"), set.labels = c(A = "same", B = "same"), output = "data")
  expect_identical(as.character(result$intersect_group), c("same", "same.1"))
  plot <- suppressMessages(plt_upset(list(A = "x", B = "y"),
                                    set.labels = c(A = "same", B = "same"), output = "upset"))
  built <- ggplot2::ggplot_build(plot$plotlist[[1]])
  expect_identical(as.character(built$layout$panel_scales_y[[1]]$get_labels()), c("same", "same"))
  venn <- suppressMessages(plt_upset(list(A = "x", B = "y"),
                                    set.labels = c(A = "same", B = "same"), output = "venn"))
  expect_identical(ggplot2::ggplot_build(venn)$data[[3]]$label, c("same", "same"))
  ordinary <- plt_upset(list(B = c("x", "y"), A = c("y", "z")), output = "data")
  expect_identical(as.character(ordinary$intersect_group), c("B", "B/A", "A"))
})

test_that("plt_upset rejects ambiguous names and unsupported column shapes", {
  skip_if_not_installed("ggVennDiagram")
  data <- data.frame(A = c("Yes", "No"), B = c("No", "Yes"))
  expect_error(plt_upset(data, "A", output = "data"), "at least two")
  expect_error(plt_upset(data, c("A", "A"), output = "data"), "unique")
  expect_error(plt_upset(data, c("A", NA_character_), output = "data"), "non-missing")
  expect_error(plt_upset(setNames(list(1, 2), c("A", NA_character_))), "non-missing")
  expect_error(plt_upset(setNames(list(1, 2), c("A", "A"))), "unique")
  expect_error(plt_upset(setNames(list(1, 2), c("A", "\u00a0"))), "non-empty")
  expect_error(plt_upset(list(A = list(1, 2), B = 1:2)), "member vectors")
  expect_error(plt_upset(list(A = as.Date("2020-01-01"), B = as.Date("2020-01-02"))), "member vectors")
  data$A <- matrix("Yes", nrow = 2, ncol = 2)
  expect_error(plt_upset(data, c("A", "B"), output = "data"), "one-dimensional")
  data$A <- list("Yes", c("Yes", "No"))
  expect_error(plt_upset(data, c("A", "B"), output = "data"), "one-dimensional")
  data$A <- c("Yes", "No"); data$intersect_group <- c("keep1", "keep2")
  expect_error(plt_upset(data, c("A", "B"), output = "data"), "already contains.*intersect_group")
})

test_that("plt_upset validates display maps and style values", {
  skip_if_not_installed("ggVennDiagram")
  sets <- list(A = 1:2, B = 2:3)
  for (mapping in list(c("x", "y"), setNames(c("x", "y"), c("A", "A")),
                       c(A = NA_character_), c(A = "\u2003"))) {
    expect_error(plt_upset(sets, output = "data", set.labels = mapping), "set.labels")
  }
  for (palette in list(character(), NA_character_, "not-a-colour")) {
    expect_error(plt_upset(sets, output = "data", colors = palette), "colors")
  }
  for (alpha in list(NA_real_, -0.1, 1.1, c(0.2, 0.5))) {
    expect_error(plt_upset(sets, output = "data", venn.alpha = alpha), "venn.alpha")
  }
  expect_no_error(plt_upset(sets, output = "data", set.labels = character(), colors = c(red = "red")))
  expect_no_error(plt_upset(sets, output = "data", vars = list("ignored"), levels = list("ignored")))
  data <- data.frame(A = c("Yes", "No"), B = c("No", "Yes"))
  expect_error(plt_upset(data, c("A", "B"), levels = list("Yes"), output = "data"), "levels")
})

test_that("plt_upset combined outputs retain Venn and UpSet panels", {
  skip_if_not_installed("ggVennDiagram")
  sets <- list(A = 1:4, B = 3:6, C = c(2, 4, 7))
  for (output in c("both", "all")) {
    expect_no_warning(result <- suppressMessages(plt_upset(sets, output = output)))
    plot <- if (output == "all") result$combined else result
    expect_s3_class(plot, "patchwork")
    expect_no_warning(render_upset(plot))
    expect_gte(length(plot$patches$plots), 1L)
    if (output == "all") {
      expect_s3_class(result$venn, "ggplot")
      expect_s3_class(result$upset, "upset_plot")
      expect_equal(nrow(result$data), 7L)
    }
  }
})

test_that("plt_upset handles the Venn dimension limit explicitly", {
  skip_if_not_installed("ggVennDiagram")
  sets <- setNames(rep(list(1:2), 8), LETTERS[1:8])
  expect_error(plt_upset(sets, output = "venn"), "2 to 7")
  expect_no_warning(plot <- suppressMessages(plt_upset(sets, output = "upset")))
  expect_s3_class(plot, "upset_plot")
  expect_no_warning(render_upset(plot))
  expect_no_warning(result <- suppressMessages(plt_upset(sets, output = "all")))
  expect_null(result$venn)
  expect_s3_class(result$combined, "upset_plot")
  expect_equal(nrow(result$data), 2L)
})

test_that("plt_upset rejects plots without members but retains grouped data", {
  skip_if_not_installed("ggVennDiagram")
  empty <- list(A = character(), B = character())
  for (output in c("venn", "upset", "both", "all")) {
    expect_error(plt_upset(empty, output = output), "No set members")
  }
  expect_equal(nrow(plt_upset(empty, output = "data")), 0L)
  data <- data.frame(A = rep("No", 3), B = rep("No", 3))
  result <- plt_upset(data, c("A", "B"), output = "data")
  expect_identical(as.character(result$intersect_group), rep("None", 3))
})

test_that("plt_upset category fills use set colours and requested alpha", {
  skip_if_not_installed("ggVennDiagram")
  sets <- list(A = 1:4, B = 3:6, C = c(2, 4, 7))
  palette <- c("#FF0000", "#00FF00", "#0000FF")
  for (alpha in c(0.2, 0.8)) {
    plot <- suppressMessages(plt_upset(sets, output = "venn", venn.fill = "category",
                                      colors = palette, venn.alpha = alpha))
    regions <- ggplot2::ggplot_build(plot)$data[[1]]
    expect_setequal(regions$fill, palette)
    expect_identical(unique(regions$alpha), alpha)
    expect_equal(length(unique(regions$group)), 3L)
    expect_no_warning(render_upset(plot))
  }
})

test_that("plt_upset unfilled Venn regions are transparent", {
  skip_if_not_installed("ggVennDiagram")
  plot <- suppressMessages(plt_upset(list(A = 1:3, B = 2:4), output = "venn", venn.fill = "none"))
  fill <- unique(ggplot2::ggplot_build(plot)$data[[1]]$fill)
  expect_true(all(grDevices::col2rgb(fill, alpha = TRUE)[4, ] == 0))
  expect_no_warning(render_upset(plot))
})

test_that("plt_upset applies boundary colours without recolouring set names", {
  skip_if_not_installed("ggVennDiagram")
  for (fill in c("gradient", "category", "none")) {
    for (color in c("#FF0000", "#0000FF")) {
      plot <- suppressMessages(plt_upset(list(A = 1:3, B = 2:4), output = "venn",
                                        venn.fill = fill, edge.color = color, edge.size = 2))
      built <- ggplot2::ggplot_build(plot)$data
      expect_identical(unique(built[[2]]$colour), color)
      expect_identical(unique(built[[2]]$linewidth), 2)
      expect_identical(unique(built[[3]]$colour), "black")
    }
    expect_no_warning(render_upset(plot))
  }
})

test_that("plt_upset constructs only the requested plots", {
  skip_if_not_installed("ggVennDiagram")
  original <- ggVennDiagram::ggVennDiagram
  calls <- character()
  testthat::local_mocked_bindings(ggVennDiagram = function(...) {
    args <- list(...)
    calls <<- c(calls, if (isTRUE(args$force_upset)) "upset" else "venn")
    do.call(original, args)
  }, .package = "ggVennDiagram")
  expected <- list(data = character(), venn = "venn", upset = "upset",
                   both = c("venn", "upset"), all = c("venn", "upset"))
  for (output in names(expected)) {
    calls <- character()
    suppressMessages(plt_upset(list(A = 1:3, B = 2:4), output = output))
    expect_identical(calls, expected[[output]])
  }
})

test_that("plt_upset data groups do not depend on rendering", {
  skip_if_not_installed("ggVennDiagram")
  testthat::local_mocked_bindings(ggVennDiagram = function(...) stop("plot unavailable"),
                                 .package = "ggVennDiagram")
  result <- plt_upset(list(A = c("x", "y"), B = c("y", "z")), output = "data")
  expect_identical(as.character(result$intersect_group), c("A", "A/B", "B"))
})

test_that("plt_upset retains data groups when an UpSet panel fails", {
  skip_if_not_installed("ggVennDiagram")
  original <- ggVennDiagram::ggVennDiagram
  testthat::local_mocked_bindings(ggVennDiagram = function(...) {
    args <- list(...)
    if (isTRUE(args$force_upset)) stop("upset unavailable")
    do.call(original, args)
  }, .package = "ggVennDiagram")
  expect_error(plt_upset(list(A = 1:2, B = 2:3), output = "upset"), "Cannot construct")
  expect_warning(result <- suppressMessages(plt_upset(list(A = 1:2, B = 2:3), output = "all")),
                 "Returning the Venn plot")
  expect_s3_class(result$combined, "ggplot")
  expect_null(result$upset)
  expect_identical(as.character(result$data$intersect_group), c("A", "A/B", "B"))
})

test_that("plt_upset preserves factor member labels in mixed lists", {
  skip_if_not_installed("ggVennDiagram")
  cases <- list(
    list(sets = list(A = factor(c("gene1", "gene2")), B = c("gene2", "gene3")),
         ids = c("gene1", "gene2", "gene3"), groups = c("A", "A/B", "B")),
    list(sets = list(A = factor(c("gene1", "gene2")), B = NULL),
         ids = c("gene1", "gene2"), groups = c("A", "A")),
    list(sets = list(A = factor(c("gene1", "gene2")), B = character()),
         ids = c("gene1", "gene2"), groups = c("A", "A")),
    list(sets = list(A = factor(c("gene1", "gene2")), B = c(1, 2)),
         ids = c("gene1", "gene2", "1", "2"), groups = c("A", "A", "B", "B")),
    list(sets = list(A = c("gene2", "gene3"), B = factor(c("gene1", "gene2"))),
         ids = c("gene2", "gene3", "gene1"), groups = c("A/B", "A", "B"))
  )
  for (case in cases) {
    original <- case$sets
    result <- plt_upset(case$sets, output = "data")
    expect_identical(as.character(result$.element), case$ids)
    expect_identical(as.character(result$intersect_group), case$groups)
    expect_identical(case$sets, original)
  }
  factors <- list(A = factor(c("gene1", "gene2")), B = factor(c("gene2", "gene3")))
  result <- plt_upset(factors, output = "data")
  expect_s3_class(result$.element, "factor")
  expect_identical(as.character(result$.element), c("gene1", "gene2", "gene3"))
  expect_identical(levels(result$.element), levels(unique(unlist(factors))))
})

test_that("plt_upset plot counts retain mixed factor members", {
  skip_if_not_installed("ggVennDiagram")
  sets <- list(A = factor(c("gene1", "gene2")), B = c("gene2", "gene3"))
  plot <- suppressMessages(plt_upset(sets, output = "upset"))
  expect_equal(sort(plot$plotlist[[2]]$data$size), rep(1, 3))
  expect_no_warning(render_upset(plot))
})

test_that("UpSet preserves explicit NA factor member identities", {
  for (class in list("factor", c("ordered", "factor"))) {
    f <- structure(c(1L, NA_integer_), levels = NA_character_, class = class)
    d <- data.frame(B = c(NA_character_, "No"))
    d$A <- f
    actual <- plt_upset(d, c("A", "B"), levels = f[1L], output = "data")
    expect_identical(as.character(actual$intersect_group), c("A", "None"))
    d$B <- "No"
    missing <- plt_upset(d, c("A", "B"), levels = NA, output = "data")
    expect_identical(as.character(missing$intersect_group), c("None", "A"))
    sets <- list(A = f[1L], B = f[2L])
    actual <- plt_upset(sets, output = "data")
    expect_identical(as.character(actual$intersect_group), c("A", "B"))
    expect_identical(is.na(actual$.element), c(FALSE, TRUE))
    expect_identical(class(actual$.element), class(unique(unlist(sets))))
    expect_identical(levels(actual$.element), levels(unique(unlist(sets))))
  }
})

test_that("UpSet data does not require the plotting backend", {
  fn <- plt_upset
  e <- new.env(parent = environment(fn))
  requested <- character()
  e$requireNamespace <- function(package, ...) {
    requested <<- c(requested, package)
    if (package == "ggVennDiagram") FALSE else base::requireNamespace(package, ...)
  }
  environment(fn) <- e
  result <- fn(list(A = c("a", "b"), B = c("b", "c")), output = "data")
  expect_identical(as.character(result$intersect_group), c("A", "A/B", "B"))
  expect_false("ggVennDiagram" %in% requested)
  expect_error(fn(list(A = "a", B = "b"), output = "venn"), "ggVennDiagram")
})

test_that("UpSet labelled membership retains exact numeric values", {
  skip_if_not_installed("haven")
  step <- .Machine$double.eps
  d <- data.frame(a = haven::labelled(c(1, 1 + step), label = "Measure"),
    b = haven::labelled(c(1 + step, 1), label = "Measure"))
  before <- d
  for (value in list(1, haven::labelled(1, label = "Query"))) {
    out <- plt_upset(d, vars = c("a", "b"), levels = value, output = "data")
    expect_identical(as.character(out$intersect_group), c("a", "b"))
  }
  out <- plt_upset(d, vars = c("a", "b"), levels = 1 + step, output = "data")
  expect_identical(as.character(out$intersect_group), c("b", "a"))
  expect_identical(d, before)
})

test_that("UpSet list indicators reuse existing member row indexes", {
  sets <- list(a = c("one", "two", NA_character_), b = c("two", "three"))
  fn <- plt_upset
  env <- new.env(parent = environment(fn))
  scans <- 0L
  env[["%in%"]] <- function(x, table) {
    if (identical(x, c("one", "two", NA_character_, "three"))) scans <<- scans + 1L
    base::`%in%`(x, table)
  }
  environment(fn) <- env
  out <- fn(sets, output = "data")
  expect_lte(scans, length(sets))
  expect_identical(out$a, c("Yes", "Yes", "Yes", "No"))
  expect_identical(out$b, c("No", "Yes", "No", "Yes"))
  expect_identical(as.character(out$intersect_group), c("a", "a/b", "a", "b"))
})

test_that("UpSet integral doubles match integer64 without scientific notation", {
  skip_if_not_installed("bit64")
  big <- bit64::as.integer64(c("1000000000000000000", "1000000000000000001"))
  d <- data.frame(a = big, b = c(1e18, 1e18 + 128))
  for (query in list(1e18, big[1L])) {
    result <- plt_upset(d, c("a", "b"), levels = query, output = "data")
    expect_identical(as.character(result$intersect_group), c("a/b", "None"))
  }
  result <- plt_upset(d, c("a", "b"), levels = c(1.5, Inf, 2^63), output = "data")
  expect_identical(as.character(result$intersect_group), rep("None", 2L))
})

test_that("UpSet data groups keep factor order from integer codes", {
  d <- data.frame(a = c(1, 0, 1, 0, 1, 1), b = c(0, 1, 1, 0, 1, 1))
  fn <- plt_upset
  env <- new.env(parent = environment(fn))
  materialized <- 0L
  env$factor <- function(x, ...) {
    if (is.character(x) && length(x) == nrow(d)) materialized <<- materialized + 1L
    base::factor(x, ...)
  }
  environment(fn) <- env
  out <- fn(d, names(d), levels = 1, output = "data")
  expect_identical(materialized, 0L)
  expect_identical(out$intersect_group, factor(c("a", "b", "a/b", "None", "a/b", "a/b"),
    levels = c("a/b", "a", "b", "None")))
})

test_that("UpSet NULL sets return an empty membership frame", {
  expected <- data.frame(.element = character(), A = logical(), B = logical())
  expected$intersect_group <- factor(character(), levels = c("A", "B", "A/B", "None"))
  expect_identical(plt_upset(list(A = NULL, B = NULL), output = "data"), expected)
  expect_identical(plt_upset(list(A = character(), B = character()), output = "data"), expected)
  expected$.element <- integer()
  expect_identical(plt_upset(list(A = integer(), B = integer()), output = "data"), expected)
})

test_that("UpSet mixed queries reuse one missing mask per column", {
  d <- data.frame(A = rep(c(NA, "hit", "miss", "miss"), 125L),
    B = rep(c("hit", "miss", NA, "miss"), 125L))
  fn <- plt_upset
  env <- new.env(parent = environment(fn))
  examined <- 0L
  env$is.na <- function(x) {
    if (is.character(x) && length(x) == nrow(d)) examined <<- examined + 1L
    base::is.na(x)
  }
  environment(fn) <- env
  mixed <- fn(d, vars = names(d), levels = c(NA, "hit"), output = "data")
  expect_identical(examined, 2L)
  expect_identical(as.character(mixed$intersect_group), rep(c("A/B", "A", "B", "None"), 125L))
  expect_identical(as.character(fn(d, names(d), levels = character(), output = "data")$intersect_group),
    rep("None", nrow(d)))
  expect_identical(as.character(fn(d, names(d), levels = NA, output = "data")$intersect_group),
    rep(c("A", "None", "B", "None"), 125L))
})

test_that("UpSet combination enumeration batches the full set limit", {
  n <- 16L
  original <- utils::combn
  sets <- setNames(lapply(seq_len(n), function(i) c("shared", paste0("id", i))),
                   c("A/B", "\u03b2", sprintf("C%02d", 3:n)))
  expected <- plt_upset(sets, output = "data")
  sizes <- integer()
  testthat::local_mocked_bindings(combn = function(x, m, ..., simplify = TRUE) {
    if (!simplify) stop("enumerated one combination per list element")
    sizes <<- c(sizes, as.integer(m))
    original(x, m, ..., simplify = simplify)
  }, .package = "utils")
  result <- plt_upset(sets, output = "data")
  expect_identical(result, expected)
  expect_identical(sizes, seq.int(2L, n - 1L))
  expect_length(levels(result$intersect_group), 65536L)
})

test_that("empty UpSet peers keep explicit factor-missing identities", {
  values <- structure(c(1L, 2L, NA_integer_), levels = c("A", NA_character_), class = "factor")
  reference <- plt_upset(list(one = values, two = values[FALSE]), output = "data")
  for (empty in list(NULL, character(), integer())) {
    result <- plt_upset(list(one = values, two = empty), output = "data")
    expect_identical(result, reference)
    expect_identical(is.na(result$.element), c(FALSE, FALSE, TRUE))
    expect_equal(nrow(result), 3L)
  }
  ordinary <- plt_upset(list(one = factor("A"), two = character()), output = "data")
  expect_type(ordinary$.element, "character")
})

test_that("UpSet factor codes use direct bit lookups", {
  d <- expand.grid(A = c(FALSE, TRUE), B = c(FALSE, TRUE), C = c(FALSE, TRUE))
  d <- d[c(1:8, 4L, 4L, 8L), ]
  fn <- plt_upset
  env <- new.env(parent = environment(fn))
  env$match <- function(x, table, ...) {
    if (is.integer(x) && length(x) == nrow(d) && all(x >= 0L & x <= 7L)) {
      stop("full membership match")
    }
    base::match(x, table, ...)
  }
  environment(fn) <- env
  result <- fn(d, vars = names(d), levels = TRUE, output = "data")
  expect_identical(as.character(result$intersect_group),
    c("None", "A", "B", "A/B", "C", "A/C", "B/C", "A/B/C", "A/B", "A/B", "A/B/C"))
  expect_identical(levels(result$intersect_group), c("A/B", "A/B/C", "A", "B", "C", "A/C", "B/C", "None"))
})

test_that("UpSet time selectors reuse their encoded levels", {
  skip_if_not_installed("lubridate")
  days <- lubridate::days(c(1L, 3L))
  d <- tibble::tibble(A = days[c(1L, 2L, NA, 1L)], B = days[c(2L, NA, 1L, 2L)],
    C = days[c(NA, 1L, 2L, 2L)])
  fn <- plt_upset
  env <- new.env(parent = environment(fn))
  encodings <- 0L
  env$.cat_time_key <- function(x, ...) {
    if (identical(x, days)) encodings <<- encodings + 1L
    .cat_time_key(x, ...)
  }
  environment(fn) <- env
  result <- fn(d, vars = names(d), levels = days, output = "data")
  expect_identical(encodings, 1L)
  expect_identical(as.character(result$intersect_group), c("A/B", "A/C", "B/C", "A/B/C"))
})

test_that("UpSet plots count observed combinations without building a region table", {
  skip_if_not_installed("ggVennDiagram")
  d <- data.frame(A = c(TRUE, TRUE, TRUE, FALSE, FALSE),
    B = c(TRUE, TRUE, FALSE, TRUE, FALSE), C = c(FALSE, FALSE, TRUE, TRUE, FALSE))
  captured <- NULL
  local_mocked_bindings(ggVennDiagram = function(x, nintersects, ...) {
    captured <<- nintersects
    ggplot2::ggplot()
  }, process_region_data = function(...) stop("enumerated regions for a plot"),
  .package = "ggVennDiagram")
  local_mocked_bindings(.plt_upset_labels = function(p, ...) p, .package = "UtilsR")
  expect_s3_class(suppressMessages(plt_upset(d, vars = names(d), levels = TRUE, output = "upset")), "ggplot")
  expect_identical(captured, 3L)
})

test_that("combined UpSet output reuses its data-only intersection grouping", {
  skip_if_not_installed("ggVennDiagram")
  sets <- stats::setNames(lapply(1:8, function(i) seq_len(i + 1L)), c("None", "A/B", LETTERS[3:8]))
  labels <- c(C = "A/B", D = "None")
  expected <- plt_upset(sets, set.labels = labels, output = "data")
  local_mocked_bindings(ggVennDiagram = function(...) ggplot2::ggplot(),
    process_region_data = function(...) stop("enumerated regions for grouped output"),
    .package = "ggVennDiagram")
  local_mocked_bindings(.plt_upset_labels = function(p, ...) p, .package = "UtilsR")
  result <- suppressMessages(plt_upset(sets, set.labels = labels, output = "all"))
  expect_identical(result$data, expected)
  expect_s3_class(result$upset, "ggplot")
})

test_that("UpSet matches scalar time storage without formatting row keys", {
  time <- as.POSIXct(c(1636263000, 1636266600), origin = "1970-01-01", tz = "America/New_York")
  fn <- plt_upset
  env <- new.env(parent = environment(fn))
  env$.cat_time_key <- function(...) stop("formatted scalar time keys")
  environment(fn) <- env
  d <- data.frame(A = time[c(1L, 2L, NA)], B = time[c(2L, 1L, 1L)])
  expect_identical(as.character(fn(d, vars = names(d), levels = time[1L],
                                  output = "data")$intersect_group), c("A", "B", "B"))
  d <- data.frame(A = as.difftime(c(1, 2, NA), units = "hours"),
                  B = as.difftime(c(60, 30, 60), units = "mins"))
  expect_identical(as.character(fn(d, vars = names(d), levels = as.difftime(3600, units = "secs"),
                                  output = "data")$intersect_group), c("A/B", "None", "B"))
})

test_that("UpSet character selectors match ordinary factor levels once", {
  d <- data.frame(A = factor(rep(c("yes", "no", NA, "NA"), 200L), exclude = NULL),
    B = ordered(rep(c("Yes", "NO", "yes", NA), 200L)))
  is.na(d$A)[7L] <- TRUE
  fn <- plt_upset
  env <- new.env(parent = environment(fn))
  env[["%in%"]] <- function(x, table) {
    if (is.factor(x) && length(x) == nrow(d) && is.character(table)) stop("matched all factor rows")
    base::`%in%`(x, table)
  }
  environment(fn) <- env
  for (query in list(c("Yes", "yes"), c("NA", NA), "no")) {
    expect_identical(fn(d, c("A", "B"), levels = query, output = "data"),
      plt_upset(d, c("A", "B"), levels = query, output = "data"))
  }
})

test_that("UpSet logical membership avoids a character lookup per row", {
  d <- data.frame(A = rep(c(TRUE, FALSE, NA, TRUE), 200L),
    B = rep(c(FALSE, TRUE, FALSE, NA), 200L))
  fn <- plt_upset
  env <- new.env(parent = environment(fn))
  env[["%in%"]] <- function(x, table) {
    if (is.logical(x) && length(x) == nrow(d) && is.character(table)) stop("matched every logical row")
    base::`%in%`(x, table)
  }
  environment(fn) <- env
  for (query in list(c("TRUE", NA), "FALSE", c("TRUE", "FALSE"), "false")) {
    expect_identical(fn(d, c("A", "B"), levels = query, output = "data"),
      plt_upset(d, c("A", "B"), levels = query, output = "data"))
  }
})

test_that("data-only UpSet grouping skips plotting key labels", {
  d <- list(A = c(1L, 3L), B = c(1L, 2L), C = c(3L, 4L))
  labels <- c(A = "same", B = "same", C = "None")
  expected <- plt_upset(d, output = "data", set.labels = labels)
  fn <- plt_upset
  env <- new.env(parent = environment(fn))
  env$rank <- function(...) stop("created plotting keys for data-only UpSet grouping")
  environment(fn) <- env
  expect_identical(fn(d, output = "data", set.labels = labels), expected)
})

test_that("combined UpSet plots reuse observed region counts", {
  skip_if_not_installed("ggVennDiagram")
  d <- data.frame(a = rep(c(TRUE, FALSE), 120L), b = rep(c(TRUE, TRUE, FALSE), 80L))
  fn <- plt_upset
  env <- new.env(parent = environment(fn))
  env$unique <- function(x, ...) {
    if (identical(substitute(x), quote(codes[codes != 0L])))
      stop("rescanned row codes for plotted intersection counts")
    base::unique(x, ...)
  }
  environment(fn) <- env
  expect_identical(plt_upset(d, c("a", "b"), levels = TRUE, output = "data")$intersect_group,
    fn(d, c("a", "b"), levels = TRUE, output = "all")$data$intersect_group)
})

test_that("UpSet complete columns need no missingness mask", {
  d <- data.frame(A = rep(c(1L, 2L), 200L), B = rep(c(3L, 1L), 200L))
  query <- c(1L, NA_integer_)
  expected <- plt_upset(d, c("A", "B"), levels = query, output = "data")
  fn <- plt_upset
  env <- new.env(parent = environment(fn))
  env$is.na <- function(x) {
    if (is.integer(x) && length(x) == nrow(d)) stop("allocated a column missingness mask")
    base::is.na(x)
  }
  environment(fn) <- env
  expect_identical(fn(d, c("A", "B"), levels = query, output = "data"), expected)
})

test_that("UpSet set limits precede member index construction", {
  d <- stats::setNames(rep(list(1:4), 17L), letters[1:17])
  fn <- plt_upset
  env <- new.env(parent = environment(fn))
  env$unlist <- function(...) stop("allocated set membership before checking its size")
  environment(fn) <- env
  expect_error(fn(d, output = "data"), "at most 16")
  expect_error(fn(d[1:8], output = "venn"), "2 to 7")
  expect_error(fn(as.data.frame(d), letters[1:17], output = "upset"), "at most 16")
})

test_that("UpSet homogeneous lists match their member universe once", {
  d <- list(a = c("b", "a", NA, "b"), b = c("a", "c", "b", NA), c = character(), d = NULL)
  expected <- plt_upset(d, output = "data")
  fn <- plt_upset
  env <- new.env(parent = environment(fn))
  env[["%in%"]] <- function(x, table) {
    if (identical(substitute(x), quote(values))) stop("rescanned all set members")
    base::'%in%'(x, table)
  }
  environment(fn) <- env
  expect_identical(fn(d, output = "data"), expected)
  expect_identical(fn(list(a = c(3, NaN, NA, 1), b = c(NaN, 1, 3)), output = "data"),
    plt_upset(list(a = c(3, NaN, NA, 1), b = c(NaN, 1, 3)), output = "data"))
})

test_that("UpSet membership matches only observed sparse factor labels", {
  d <- data.frame(a = factor(c("Yes", "No", "Yes", "No"), levels = c("No", "Yes", paste0("unused", 1:5000))),
    b = c("No", "Yes", "Yes", "No"))
  expected <- plt_upset(d, vars = c("a", "b"), levels = "Yes", output = "data")
  fn <- plt_upset
  environment(fn) <- list2env(list("%in%" = function(x, table) {
    if (is.character(x) && length(x) > nrow(d)) stop("unused UpSet factor dictionary")
    base::"%in%"(x, table)
  }), parent = environment(fn))
  expect_identical(fn(d, vars = c("a", "b"), levels = "Yes", output = "data"), expected)
})

test_that("complete logical UpSet membership skips missingness rescans", {
  d <- data.frame(a = rep(c(TRUE, FALSE), 4), b = rep(c(FALSE, TRUE, TRUE, FALSE), 2))
  expected <- plt_upset(d, vars = c("a", "b"), levels = "TRUE", output = "data")
  fn <- plt_upset
  environment(fn) <- list2env(list(is.na = function(x) {
    if (is.logical(x) && length(x) == nrow(d) && !anyNA(x))
      stop("complete logical membership rescan")
    base::is.na(x)
  }), parent = environment(fn))
  expect_identical(fn(d, vars = c("a", "b"), levels = "TRUE", output = "data"), expected)
})

test_that("categorical UpSet does not subset rows when all intersect", {
  skip_if_not_installed("ggupset")
  d <- data.frame(a = c("yes", "yes", "no"), b = c("no", "yes", "yes"), id = 7:9)
  args <- list(data = d, stat.by = c("a", "b"), cols = character(), stat_level = "yes")
  expected <- do.call(.plt_cat_upset, args)
  fn <- .plt_cat_upset
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, i, ...) {
    if (is.data.frame(x) && !missing(i) && is.logical(i) && all(i)) {
      stop("copied complete UpSet rows")
    }
    base::"["(x, i, ...)
  }
  environment(fn) <- env
  expect_identical(do.call(fn, args)$data, expected$data)
})

test_that("factor UpSet lists share one coded lookup", {
  d <- list(a = factor(c("a", "b", NA, "c"), levels = c("c", "a", "b")),
    b = factor(c("c", "d", "b"), levels = c("d", "c", "b")))
  expected <- plt_upset(d, output = "data")
  fn <- plt_upset
  env <- new.env(parent = environment(fn))
  env$as.integer <- function(x, ...) {
    if (is.factor(x) && length(x) == length(unique(unlist(d)))) {
      n <<- n + 1L
      if (n > 1L) stop("reencoded UpSet membership universe")
    }
    base::as.integer(x, ...)
  }
  n <- 0L
  environment(fn) <- env
  expect_identical(fn(d, output = "data"), expected)
  explicit <- structure(c(1L, 2L, NA), levels = c("x", NA_character_), class = "factor")
  named <- list(a = explicit, b = factor(c("y", NA)), empty = character())
  expect_identical(fn(named, output = "data"), plt_upset(named, output = "data"))
})

test_that("UpSet validation selects columns once for dimensional and class checks", {
  d <- data.frame(a = rep(c(TRUE, FALSE, NA), 60L), b = rep(c(FALSE, TRUE), 90L))
  d$unused <- 1L
  fn <- plt_upset
  env <- new.env(parent = environment(fn))
  selects <- 0L
  env[["["]] <- function(x, i, ...) {
    if (is.data.frame(x) && identical(substitute(i), quote(vars))) {
      selects <<- selects + 1L
      if (selects > 1L) stop("selected UpSet columns again")
    }
    base::"["(x, i, ...)
  }
  environment(fn) <- env
  draw <- function(f) suppressMessages(f(d, vars = c("a", "b"), levels = TRUE, output = "data"))
  expect_identical(draw(fn), draw(plt_upset))
  expect_identical(selects, 1L)
})

test_that("UpSet plot counts distinct intersections before filtering the empty code", {
  skip_if_not_installed("ggVennDiagram")
  skip_if_not_installed("aplot")
  d <- data.frame(a = rep(c(TRUE, TRUE, FALSE, FALSE), 20L),
    b = rep(c(TRUE, FALSE, TRUE, FALSE), 20L))
  fn <- plt_upset
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, i, ...) {
    if (identical(substitute(x), quote(codes)) && identical(substitute(i), quote(codes != 0L)))
      stop("copied every nonzero intersection row")
    base::"["(x, i, ...)
  }
  environment(fn) <- env
  expect_s3_class(suppressMessages(fn(d, c("a", "b"), levels = TRUE, output = "upset")), "upset_plot")
})

test_that("UpSet row codes assign the first set without combining zero bits", {
  fn <- .upset_row_codes
  env <- new.env(parent = environment(fn))
  env$bitwOr <- function(a, b) {
    if (!length(a) || b == 1L) stop("combined initial membership bits with zeros")
    base::bitwOr(a, b)
  }
  environment(fn) <- env
  sets <- list(A = 1:6, empty = integer(), C = c(2L, 9L))
  expect_identical(fn(sets, 10L), c(1L, 5L, rep(1L, 4L), 0L, 0L, 4L, 0L))
  expect_identical(fn(list(integer(), c(1L, 3L)), 3L), c(2L, 0L, 2L))
})

test_that("complete ordinary UpSet selectors avoid an unnecessary mask slice", {
  d <- data.frame(a = rep(c("yes", "no", NA), 24L), b = rep(c("yes", "no"), 36L))
  fn <- plt_upset
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, i, ...) {
    if (identical(substitute(x), quote(levels)) && !missing(i) && is.logical(i) && all(i))
      stop("sliced every complete UpSet selector")
    base::"["(x, i, ...)
  }
  environment(fn) <- env
  draw <- function(f, lev) f(d, c("a", "b"), levels = lev, output = "data")
  expect_identical(draw(fn, c("yes", "true")), draw(plt_upset, c("yes", "true")))
  expect_identical(draw(fn, c("yes", NA)), draw(plt_upset, c("yes", NA)))
})

test_that("UpSet classifies a time selector before scanning the columns", {
  df <- data.frame(a = as.difftime(c(1, 2, NA), units = "mins"),
                   b = as.difftime(c(120, 60, 60), units = "secs"),
                   c = as.difftime(c(2, 3, 1), units = "mins"))
  fn <- plt_upset
  comparisons <- 0L
  environment(fn) <- list2env(list(inherits = function(x, what, ...) {
    if (identical(substitute(x), quote(value_levels)) && identical(what, "difftime")) {
      comparisons <<- comparisons + 1L
      if (comparisons > 1L) stop("reclassified the shared time selector")
    }
    base::inherits(x, what, ...)
  }), parent = environment(fn))
  expect_identical(as.character(fn(df, vars = names(df), levels = df[["a"]][1L],
                                  output = "data")[["intersect_group"]]), c("a", "b", "b/c"))
})

test_that("UpSet sorts bounded intersection counts without negating them", {
  sets <- setNames(lapply(seq_len(16L), function(i) c("shared", as.character(i))),
                   sprintf("S%02d", seq_len(16L)))
  fn <- plt_upset
  environment(fn) <- list2env(list(order = function(x, ...) {
    if (length(x) == 65535L && any(x < 0L)) stop("allocated negated intersection counts")
    base::order(x, ...)
  }), parent = environment(fn))
  out <- fn(sets, output = "data")
  groups <- out[["intersect_group"]]
  expect_identical(length(levels(groups)), 65536L)
  expect_identical(head(levels(groups), 3),
                   c("S01", "S02", "S03"))
  expect_identical(as.character(groups[1L]), paste(names(sets), collapse = "/"))
  expect_identical(tail(levels(groups), 1L), "None")
})

test_that("UpSet uses shared factor codes with explicit missing levels", {
  labels <- c(paste0("level", seq_len(4000L)), NA_character_)
  a <- structure(c(1L, 4001L, 4L, NA_integer_), levels = labels, class = "factor")
  b <- structure(c(4001L, NA_integer_, 4L, 1L), levels = labels, class = c("ordered", "factor"))
  query <- structure(4001L, levels = labels, class = "factor")
  df <- data.frame(a = a, b = b)
  fn <- plt_upset
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (length(x) == 2L * length(labels)) stop("rebuilt a shared factor dictionary")
    base::unique(x, ...)
  }), parent = environment(fn))
  groups <- fn(df, vars = c("a", "b"), levels = query, output = "data")
  expect_identical(as.character(groups[["intersect_group"]]), c("b", "a", "None", "None"))
})

test_that("full UpSet sets combine bits without reindexing every row", {
  fn <- .upset_row_codes
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(codes)) && length(i) == length(x) &&
        identical(i, seq_along(x))) stop("gathered every existing UpSet membership code")
    base::"["(x, i, ...)
  }), parent = environment(fn))
  sets <- list(A = c(1L, 3L), B = 1:4, C = c(2L, 4L))
  expect_identical(fn(sets, 4L), c(3L, 6L, 3L, 6L))
  expect_identical(fn(sets), .upset_row_codes(sets))
})

test_that("integer64 UpSet membership skips range masks for complete integers", {
  skip_if_not_installed("bit64")
  d <- data.frame(a = 1:10, b = bit64::as.integer64(10:1))
  ask <- bit64::as.integer64(c(1L, 5L))
  fn <- plt_upset
  environment(fn) <- list2env(list(trunc = function(x, ...) {
    if (identical(x, d$a) && !anyNA(x)) stop("checked representability for a complete integer vector")
    base::trunc(x, ...)
  }), parent = environment(fn))
  draw <- function(f, q = ask) f(d, c("a", "b"), levels = q, output = "data")
  expect_identical(draw(fn), draw(plt_upset))
  d$a[6L] <- NA_integer_
  expect_identical(draw(fn, c(ask, NA)), draw(plt_upset, c(ask, NA)))
})

test_that("complete UpSet list membership is filled once", {
  d <- list(all_rows = letters[1:8], subset = c("d", "e", "g"))
  f <- plt_upset
  no_calls <- 0L
  environment(f) <- list2env(list(rep.int = function(x, times) {
    if (identical(x, "No") && times == 8L) {
      no_calls <<- no_calls + 1L
      if (no_calls > 1L) stop("initialized a second full UpSet membership column")
    }
    base::rep.int(x, times)
  }), parent = environment(f))
  expect_identical(f(d, output = "data"), plt_upset(d, output = "data"))
  expect_identical(no_calls, 1L)
})

test_that("UpSet bit columns sum without a second combination matrix", {
  d <- data.frame(a = c(1, 0, 1, 0), b = c(0, 1, 1, 0), c = c(1, 1, 1, 0))
  fn <- plt_upset
  environment(fn) <- list2env(list(matrix = function(data, ...) {
    if (identical(substitute(data), quote(bits[indices]))) stop("constructed a second combination matrix")
    base::matrix(data, ...)
  }), parent = environment(fn))
  reference <- plt_upset(d, vars = names(d), levels = 1, output = "data")
  expect_identical(fn(d, vars = names(d), levels = 1, output = "data"), reference)
  expect_identical(as.character(reference$intersect_group), c("a/c", "b/c", "a/b/c", "None"))
})

test_that("full first UpSet set initializes its row codes directly", {
  sets <- list(a = 1:200, b = c(1L, 25L, 81L), c = c(25L, 200L))
  fn <- .upset_row_codes
  environment(fn) <- list2env(list("[<-" = function(x, i, ..., value) {
    if (length(i) == 200L) stop("replaced every row code for the first UpSet set")
    base::"[<-"(x, i, ..., value = value)
  }), parent = environment(fn))
  expect_identical(fn(sets), .upset_row_codes(sets))
  expect_identical(fn(list(a = integer(), b = integer()), 0L), integer())
  sets$a <- c(1L, 2L, 50L)
  expect_identical(fn(sets), .upset_row_codes(sets))
})

test_that("UpSet grouped data skip counting plotted regions", {
  d <- data.frame(x = c(1L, 0L, 1L), y = c(1L, 1L, 0L))
  fn <- plt_upset
  environment(fn) <- list2env(list(sum = function(...) {
    if (any(grepl("counts[-1L]", deparse(substitute(list(...))), fixed = TRUE)))
      stop("counted intersections for unrequested UpSet panels")
    base::sum(...)
  }), parent = environment(fn))
  expect_identical(fn(d, vars = names(d), levels = 1, output = "data"),
                   plt_upset(d, vars = names(d), levels = 1, output = "data"))
})

test_that("empty UpSet regions use their existing combination order", {
  d <- data.frame(A = rep.int(0L, 80L), B = rep.int(0L, 80L))
  fn <- plt_upset
  environment(fn) <- list2env(list(tabulate = function(bin, nbins = max(1L, bin, na.rm = TRUE)) {
    if (identical(substitute(bin), quote(row_keys))) stop("tabulated absent UpSet intersections")
    base::tabulate(bin, nbins)
  }), parent = environment(fn))
  expected <- factor(rep.int("None", 80L), levels = c("A", "B", "A/B", "None"))
  expect_identical(fn(d, vars = names(d), levels = 1L, output = "data")$intersect_group, expected)
  expect_identical(fn(list(A = NULL, B = NULL), output = "data"),
    plt_upset(list(A = NULL, B = NULL), output = "data"))
})

test_that("empty Upset memberships skip row-length comparison flags", {
  fn <- plt_upset
  environment(fn) <- list2env(list(`!=` = function(e1, e2) {
    if (identical(substitute(e1), quote(row_codes))) stop("allocated the empty UpSet membership mask")
    base::`!=`(e1, e2)
  }), parent = environment(fn))
  d <- data.frame(A = rep.int(FALSE, 200L), B = rep.int(FALSE, 200L))
  got <- fn(d, vars = c("A", "B"), output = "data")
  expect_identical(levels(got$intersect_group), c("A", "B", "A/B", "None"))
  expect_identical(as.character(got$intersect_group), rep.int("None", nrow(d)))
  expect_length(fn(d[FALSE, ], vars = c("A", "B"), output = "data")$intersect_group, 0L)
})

test_that("disjoint homogeneous set members keep their contiguous indices", {
  fn <- plt_upset
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(prototype)) && length(x) == length(table)) stop("rematched disjoint UpSet members")
    base::match(x, table, ...)
  }), parent = environment(fn))
  sets <- list(A = c("b", "a", NA), B = c("d", "c"), Empty = character())
  got <- fn(sets, output = "data")
  expect_identical(got$.element, c("b", "a", NA, "d", "c"))
  expect_identical(as.character(got$intersect_group), c("A", "A", "A", "B", "B"))
  overlapping <- list(A = c("b", "a", "b"), B = c("a", "c"))
  expect_identical(fn(overlapping, output = "data"), plt_upset(overlapping, output = "data"))
})

test_that("distinct UpSet member dictionaries skip copying unique values", {
  fn <- plt_upset
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(prototype %||% character())) && length(x) > 1L &&
        !anyDuplicated(x)) stop("rebuilt a dictionary of already unique UpSet members")
    base::unique(x, ...)
  }), parent = environment(fn))
  distinct <- list(A = c(x = "alpha", y = NA_character_), B = c(x = "beta"), Empty = character())
  shared <- list(A = c(1, 2, 4), B = c(2, 3))
  for (sets in list(distinct, shared)) {
    expect_identical(fn(sets, output = "data"), plt_upset(sets, output = "data"))
  }
})

test_that("full UpSet memberships are initialized in one vector", {
  fn <- .upset_row_codes
  environment(fn) <- list2env(list(bitwOr = function(a, b) {
    if (length(a) == 100L) stop("combined another full set across all rows")
    base::bitwOr(a, b)
  }), parent = environment(fn))
  sets <- list(a = 1:100, b = c(5L, 80L), c = 1:100, d = 1:100, e = c(2L, 5L))
  expected <- rep.int(13L, 100L)
  expected[c(2L, 5L, 80L)] <- c(29L, 31L, 15L)
  expect_identical(fn(sets), expected)
  expect_identical(fn(list(integer(), integer()), 0L), integer())
})

test_that("UpSet membership flattening avoids generating named rows", {
  d <- list(a = c(first = "alpha", second = "alpha", third = "beta"),
            b = c(fourth = "gamma", fifth = "beta"))
  fn <- plt_upset
  environment(fn) <- list2env(list(unlist = function(x, recursive = TRUE, use.names = TRUE) {
    if (identical(substitute(x), quote(data)) && use.names)
      stop("generated unused UpSet membership names")
    base::unlist(x, recursive = recursive, use.names = use.names)
  }), parent = environment(fn))
  out <- fn(d, output = "data")
  expect_identical(out$.element, c("alpha", "beta", "gamma"))
  expect_identical(as.character(out$intersect_group), c("a", "a/b", "b"))
})

test_that("sorted membership positions bypass deduplication sorting", {
  d <- list(a = c("a", "a", "b", "c"), b = c("a", "c"), c = c("c", "b", "a"))
  fn <- plt_upset
  environment(fn) <- list2env(list(sort = function(x, ...) {
    if (identical(x, c(1L, 3L))) stop("sorted an already ordered UpSet row subset")
    base::sort(x, ...)
  }), parent = environment(fn))
  out <- fn(d, output = "data")
  expect_identical(out$.element, letters[1:3])
  expect_identical(as.character(out$intersect_group), c("a/b/c", "a/c", "a/b/c"))
})

test_that("different factor set dictionaries only remap query labels", {
  fn <- plt_upset
  environment(fn) <- list2env(list("unique" = function(x, ...) {
    if (identical(substitute(x), quote(c(base::levels(values), base::levels(query))))) stop("unnecessary unique in plt_upset")
    base::unique(x, ...)
  }), parent = environment(fn))
  d <- data.frame(a = factor(c("yes", "no", "yes", NA), c("yes", "no", "unused")),
    b = factor(c("no", "yes", "yes", NA), c("no", "yes")))
  query <- factor(c("yes", "extra"), c("extra", "yes", "not used"))
  result <- fn(d, vars = c("a", "b"), levels = query, output = "data")
  expect_identical(as.character(result$intersect_group), c("a", "b", "a/b", "None"))
  d$a <- addNA(d$a)
  query <- addNA(query)
  query[1L] <- NA
  expect_identical(fn(d, vars = c("a", "b"), levels = query, output = "data"),
                   plt_upset(d, vars = c("a", "b"), levels = query, output = "data"))
})

test_that("set display labels reuse one name lookup", {
  fn <- plt_upset
  environment(fn) <- list2env(list("ifelse" = function(test, yes, no) {
    if (identical(substitute(no), quote(old_names))) stop("unnecessary ifelse in plt_upset")
    base::ifelse(test, yes, no)
  }), parent = environment(fn))
  x <- data.frame(a = c(1, 0, 1, 0), b = c(0, 1, 1, 0))
  run <- function(map) fn(x, vars = c("a", "b"), levels = 1, set.labels = map, output = "data")
  expect_identical(as.character(run(c(b = "Group B"))$intersect_group),
    c("a", "Group B", "a/Group B", "None"))
  expect_identical(as.character(run(c(elsewhere = "Other"))$intersect_group), c("a", "b", "a/b", "None"))
})

test_that("UpSet selections including missing values do not build an intermediate exclusion mask", {
  fn <- plt_upset
  environment(fn) <- list2env(list("&" = function(e1, e2) {
    if (identical(substitute(e1), quote(selected)) && identical(substitute(e2), quote(!missing))) stop("unnecessary & in plt_upset")
    base::`&`(e1, e2)
  }), parent = environment(fn))
  d <- data.frame(a = c("yes", NA, "no"), b = c("no", "yes", NA))
  result <- fn(d, vars = c("a", "b"), levels = c("yes", NA), output = "data")
  expect_identical(as.character(result$intersect_group), c("a", "a/b", "b"))
})

test_that("disjoint ordered numeric sets skip duplicate tracking", {
  fn <- plt_upset
  environment(fn) <- list2env(list("anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(prototype)) && !is.unsorted(x, strictly = TRUE)) stop("unexpected anyDuplicated in plt_upset")
    base::anyDuplicated(x, ...)
  }), parent = environment(fn))
  sets <- list(first = 1:700, second = 701:1400)
  expect_identical(fn(sets, output = "data"), plt_upset(sets, output = "data"))
  sets$second <- c(700L, sets$second)
  result <- fn(sets, output = "data")
  expect_identical(as.character(result$intersect_group[700L]), "first/second")
})

test_that("large UpSet membership codes count combinations with bounded bins", {
  fn <- plt_upset
  environment(fn) <- list2env(list("unique" = function(x, ...) {
    if (identical(substitute(x), quote(codes)) && length(x) > 100L) stop("unexpected unique in plt_upset")
    base::unique(x, ...)
  }), parent = environment(fn))
  skip_if_not_installed("ggVennDiagram")
  frame <- data.frame(A = rep(c(TRUE, FALSE, TRUE), 200L), B = rep(c(FALSE, TRUE, TRUE), 200L))
  captured <- NULL
  local_mocked_bindings(ggVennDiagram = function(x, nintersects, ...) {
    captured <<- nintersects
    ggplot2::ggplot()
  }, .package = "ggVennDiagram")
  local_mocked_bindings(.plt_upset_labels = function(p, ...) p, .package = "UtilsR")
  expect_s3_class(fn(frame, vars = names(frame), levels = TRUE, output = "upset"), "ggplot")
  expect_identical(captured, 3L)
})

test_that("UpSet resolves data.table binary columns by column name", {
  skip_if_not_installed("data.table")
  d <- data.table::data.table(a = c("yes", NA, "no"), b = c(NA, "no", "yes"), vars = 1L)
  before <- data.table::copy(d)
  input <- as.data.frame(d)
  ref <- plt_upset(input, vars = c("b", "a"), levels = c("yes", NA), output = "data")
  fn <- plt_upset
  environment(fn) <- list2env(list(`[` = function(x, i, ...) {
    if (inherits(x, "data.table") && identical(substitute(i), quote(vars)))
      stop("looked up data.table columns with a row subset")
    base::`[`(x, i, ...)
  }), parent = environment(fn))
  out <- fn(d, vars = c("b", "a"), levels = c("yes", NA), output = "data")
  expect_identical(out$intersect_group, ref$intersect_group)
  expect_identical(d, before)
})

test_that("UpSet repeats one observed sparse factor membership without row matching", {
  lev <- c("yes", "no", as.character(1:5000))
  d <- data.frame(a = factor(rep("yes", 600L), levels = lev),
                  b = factor(rep("no", 600L), levels = lev))
  fn <- plt_upset
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(codes)) && identical(substitute(table), quote(observed)))
      stop("matched every row to the single observed factor level")
    base::match(x, table, ...)
  }), parent = environment(fn))
  expect_identical(as.character(fn(d, names(d), levels = "yes", output = "data")$intersect_group),
                   rep("a", 600L))
})

test_that("UpSet counts sparse observed intersections without allocating unused rows", {
  fn <- .upset_observed_intersections
  baseline <- .upset_row_codes
  environment(fn) <- list2env(list(.upset_row_codes = function(sets, n, sizes) {
    expect_identical(sizes, lengths(sets))
    expect_lt(max(unlist(sets)), 10L)
    expect_identical(n, 4L)
    baseline(sets, n = n)
  }), parent = environment(fn))
  sets <- list(A = c(1L, 800000L), B = c(4L, 800000L, 950000L), C = integer())
  expect_identical(fn(sets), 3L)
  expect_identical(.upset_observed_intersections(list(A = 1:3, B = 1:3)), 1L)
})

test_that("Count two nonempty UpSet patterns directly from common members", {
  count <- getFromNamespace(".upset_observed_intersections", "UtilsR")
  environment(count) <- list2env(list(.upset_row_codes = function(...) {
    stop("coded row memberships to count two sets")
  }), parent = environment(count))
  expect_identical(count(list(1:50000, 40000:80000)), 3L)
  expect_identical(count(list(1:50000, 1:50000)), 1L)
  expect_identical(count(list(1:4, integer(), 3:4)), 2L)
  expect_identical(count(list(c(1L, 999999L), integer(), 3:4)), 2L)
})

test_that("Compact overlapping sparse UpSet rows with one identifier pass", {
  sets <- list(A = c(1L, 800000L, 980000L), B = c(80L, 800000L, 980000L, 990000L),
    Empty = integer(), C = c(980000L, 1000000L))
  fn <- .upset_observed_intersections
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(members))) stop("built a separate sparse row dictionary")
    base::unique(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(sets), 5L)
  expect_identical(fn(list(c(1L, 800000L), 960000L, 1000000L)), 3L)
})

test_that("Reuse the full set membership for a data-only UpSet request", {
  d <- data.frame(A = rep("yes", 30L), B = "yes", C = "yes", id = seq_len(30L))
  draw <- function(f) f(d, vars = c("A", "B", "C"), output = "data")
  reference <- draw(plt_upset)
  f <- plt_upset
  environment(f) <- list2env(list(.upset_row_codes = function(...) stop("tabulated fully shared memberships")),
    parent = environment(f))
  actual <- draw(f)
  expect_identical(actual, reference)
  expect_identical(as.character(actual$intersect_group), rep("A/B/C", 30L))
})

test_that("Disjoint ordered UpSet sets avoid hashing members", {
  count <- .upset_observed_intersections
  environment(count) <- list2env(list("%in%" = function(x, table) {
    stop("matched members of disjoint ranges")
  }), parent = environment(count))
  sets <- list(A = 1:4000, Empty = integer(), B = 4001:8000)
  expect_identical(count(sets), 2L)
  expect_identical(count(rev(sets)), 2L)
  expect_identical(.upset_observed_intersections(list(1:4000, 4000:8000)), 3L)
})

test_that("Uniform UpSet data reuse the known combination", {
  d <- data.frame(A = rep.int("yes", 2048L), B = "no", C = "yes")
  f <- plt_upset
  environment(f) <- list2env(list(.upset_row_codes = function(...) {
    stop("built row codes for a known UpSet combination")
  }), parent = environment(f))
  run <- function(fn, data) fn(data, vars = names(data), output = "data")
  ans <- run(f, d)$intersect_group
  expect_identical(ans, run(plt_upset, d)$intersect_group)
  expect_identical(as.character(ans), rep.int("A/C", nrow(d)))
  d[] <- "no"
  expect_identical(as.character(run(f, d)$intersect_group), rep.int("None", nrow(d)))
  expect_identical(run(f, d[FALSE, ]), run(plt_upset, d[FALSE, ]))
})

test_that("Contiguous UpSet memberships avoid matching overlapping rows", {
  count <- .upset_observed_intersections
  environment(count) <- list2env(list("%in%" = function(...) {
    stop("matched overlapping contiguous memberships")
  }), parent = environment(count))
  expect_identical(count(list(1:5000, 4500:8500)), 3L)
  expect_identical(count(list(1:5000, 2500:4999)), 2L)
  expect_identical(count(list(1:5000, 1:5000)), 1L)
  expect_identical(.upset_observed_intersections(list(c(1L, 2L, 1000L), 2:4)), 3L)
})

test_that("Several disjoint UpSet ranges avoid membership coding", {
  count <- .upset_observed_intersections
  environment(count) <- list2env(list(.upset_row_codes = function(...) {
    stop("coded separate UpSet membership ranges")
  }), parent = environment(count))
  sets <- list(C = 50005:60000, Empty = integer(), A = 1:30000, B = 30001:50004)
  expect_identical(count(sets), 3L)
  expect_identical(count(rev(sets)), 3L)
  expect_identical(.upset_observed_intersections(list(1:10, 10:20, 21:30)), 4L)
})

test_that("Overlapping consecutive UpSet memberships count exact boundary patterns", {
  f <- .upset_observed_intersections
  environment(f) <- list2env(list(.upset_row_codes = function(...) {
    stop("coded every row of overlapping UpSet intervals")
  }), parent = environment(f))
  cases <- list(list(11:19000, 300:3101, integer(), 3101:40001),
                list(5:50000, 25:100, 25:100, 101:5000),
                list(1:10, 10:20, 30:40, 35:50))
  for (sets in cases) {
    reference <- .upset_row_codes(sets)
    expect_identical(f(sets), length(unique(reference[reference > 0L])))
  }
})

test_that("Full UpSet memberships need no repeated row identity comparison", {
  n <- 4000L
  sets <- list(A = seq_len(n), B = c(1L, 70L, 810L), C = integer(), D = rev(seq_len(n)))
  f <- .upset_row_codes
  environment(f) <- list2env(list(identical = function(...) stop("compared every row of a full UpSet set")),
                            parent = environment(f))
  expect_identical(f(sets, n = n), .upset_row_codes(sets, n = n))
  expect_equal(f(sets, n = n)[sets$B], rep(11L, 3L))
  expect_equal(f(sets, n = n)[2L], 9L)
})

test_that("Several equal sparse UpSet memberships need no row code vector", {
  f <- .upset_observed_intersections
  environment(f) <- list2env(list(.upset_row_codes = function(...) {
    stop("coded identical sparse UpSet rows")
  }), parent = environment(f))
  rows <- seq.int(1L, 30001L, by = 3L)
  sets <- list(A = rows, B = rows, empty = integer(), C = rows)
  expect_identical(f(sets), 1L)
  differing <- sets
  differing$B[2L] <- 3L
  expect_identical(.upset_observed_intersections(differing), 3L)
})

test_that("Full ordinary factor selectors reuse row missingness in UpSet data", {
  d <- data.frame(a = factor(rep(c("A", "B", NA), 500L)),
                  b = factor(rep(c("B", NA, "A"), 500L)))
  f <- plt_upset
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (!missing(i) && identical(substitute(i), quote(codes)) && is.logical(x))
      stop("looked up selected levels for every factor row")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  run <- function(fn, levels) suppressMessages(fn(d, vars = names(d), levels = levels, output = "data"))
  expect_identical(run(f, c("A", "B")), run(plt_upset, c("A", "B")))
  expect_identical(run(f, c("A", "B", NA)), run(plt_upset, c("A", "B", NA)))
})

test_that("Unequal sparse UpSet sets count overlaps in either input order", {
  large <- seq.int(3L, 60001L, by = 4L)
  small <- c(1L, 3L, 12L, 1011L, 60002L)
  f <- .upset_observed_intersections
  environment(f) <- list2env(list("%in%" = function(x, table) {
    if (identical(substitute(x), quote(left))) stop("built a hash match for unbalanced set memberships")
    base::"%in%"(x, table)
  }), parent = environment(f))
  expect_identical(f(list(A = small, B = large)), 3L)
  expect_identical(f(list(B = large, Empty = integer(), A = small)), 3L)
  expect_identical(f(list(B = c(15L, 19L), A = large)), 2L)
})

test_that("Factor set lists preserve coded missing membership without remapping aligned levels", {
  levels <- c(sprintf("key%04d", seq_len(1400L)), NA_character_)
  a <- ordered(c("key0001", NA, "key1000", "key1250"), levels = levels, exclude = NULL)
  b <- ordered(c(NA, "key0100", "key0010"), levels = levels, exclude = NULL)
  is.na(a)[4L] <- TRUE
  input <- list(A = a, B = b)
  f <- plt_upset
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(base::levels(x))) && identical(x, table))
      stop("rematched the same UpSet factor level dictionary")
    base::match(x, table, ...)
  }), parent = environment(f))
  expect_identical(f(input, output = "data"), plt_upset(input, output = "data"))
})

test_that("Numeric scalar UpSet membership keeps mixed storage and missing rows", {
  d <- data.frame(A = c(1L, 0L, NA_integer_, 1L, 1L),
                  B = c(0, 1, 1, NaN, Inf))
  f <- plt_upset
  environment(f) <- list2env(list("%in%" = function(x, table) {
    if (identical(substitute(x), quote(values)) && identical(substitute(table), quote(query)))
      stop("matched each row to a scalar numeric set level")
    base::"%in%"(x, table)
  }), parent = environment(f))
  for (levels in list(1, c(1, NA_real_))) {
    expect_identical(f(d, vars = c("A", "B"), levels = levels, output = "data"),
                     plt_upset(d, vars = c("A", "B"), levels = levels, output = "data"))
  }
})

test_that("One contiguous UpSet membership counts the sparse rows inside its boundaries", {
  a <- seq.int(2100L, 6080L)
  b <- seq.int(1L, 8001L, by = 3L)
  f <- .upset_observed_intersections
  environment(f) <- list2env(list("%in%" = function(x, table) {
    if (identical(substitute(x), quote(left))) stop("matched overlapping members against a contiguous interval")
    base::"%in%"(x, table)
  }), parent = environment(f))
  expect_identical(f(list(a, b)), 3L)
  expect_identical(f(list(b, a)), 3L)
  expect_identical(f(list(a, b[b > 2200L & b < 5800L])), 2L)
})

test_that("Identical partial UpSet memberships add both bits in one pass", {
  n <- 3000L
  members <- seq.int(3L, n, by = 3L)
  sets <- list(A = members, B = seq_len(n), C = integer(), D = members)
  f <- .upset_row_codes
  environment(f) <- list2env(list(bitwOr = function(...) stop("updated identical membership twice")),
                            parent = environment(f))
  want <- rep.int(2L, n)
  want[members] <- 11L
  expect_identical(f(sets, n), want)
  sets$D <- members - 1L
  expect_identical(.upset_row_codes(sets, n), replace(replace(rep.int(2L, n),
    members, 3L), members - 1L, 10L))
})

test_that("One varying UpSet membership keeps frequency ties and the None group position", {
  f <- plt_upset
  environment(f) <- list2env(list(.upset_row_codes = function(...) stop("counted all bit patterns for one varying set")),
                            parent = environment(f))
  for (full in c(0L, 1L)) {
    for (count in c(120L, 200L, 270L)) {
      d <- data.frame(A = rep.int(full, 400L), B = as.integer(seq_len(400L) <= count), C = 0L)
      draw <- function(fn) fn(d, vars = names(d), levels = 1L, output = "data")
      expect_identical(draw(f), draw(plt_upset))
      expect_identical(tail(levels(draw(f)$intersect_group), 1L), "None")
    }
  }
})

test_that("Full and empty UpSet set lists reuse the same membership vectors", {
  values <- sprintf("key%04d", seq_len(1200L))
  sets <- list(all_a = values, empty_a = character(), all_b = values, empty_b = character())
  f <- plt_upset
  seen <- integer(2L)
  environment(f) <- list2env(list(rep.int = function(x, times) {
    if (identical(x, "Yes") || identical(x, "No")) {
      which <- if (x == "Yes") 1L else 2L
      seen[which] <<- seen[which] + 1L
      if (seen[which] > 1L) stop("rebuilt a full or empty UpSet column")
    }
    base::rep.int(x, times)
  }), parent = environment(f))
  expect_identical(f(sets, output = "data"), plt_upset(sets, output = "data"))
  expect_identical(seen, c(1L, 1L))
})

test_that("Three identical partial memberships require only a single row assignment", {
  a <- seq.int(1L, 1200L, by = 2L)
  sets <- list(a, 1:1200, a, integer(), a)
  f <- .upset_row_codes
  environment(f) <- list2env(list(bitwOr = function(...) stop("updated identical partial sets twice")),
                             parent = environment(f))
  want <- rep.int(2L, 1200L)
  want[a] <- 23L
  expect_identical(f(sets), want)
})

test_that("Aligned factor queries keep missing and NA-labelled membership distinct", {
  lv <- c("a", "b", "c", NA_character_)
  keys <- structure(c(rep(c(1L, 2L, 3L, 4L), 300L), NA_integer_), levels = lv, class = "factor")
  accept <- structure(c(2L, NA_integer_), levels = lv, class = "factor")
  d <- data.frame(a = keys, b = keys)
  fn <- plt_upset
  environment(fn) <- list2env(stats::setNames(list(function(x, table) {
    if (identical(substitute(x), quote(as.integer(values))) && length(x) >= 1024L)
      stop("matched each row against aligned factor codes")
    match(x, table, nomatch = 0L) > 0L
  }), "%in%"), parent = environment(fn))
  draw <- function(f) f(d, vars = c("a", "b"), levels = accept, output = "data")
  expect_identical(draw(fn), draw(plt_upset))
})

test_that("An aligned sparse subset gives the UpSet overlap without hashing rows", {
  a <- seq.int(5L, 11004L, by = 4L)
  z <- c(a, seq.int(11005L, 12000L, by = 4L))
  f <- .upset_observed_intersections
  environment(f) <- list2env(stats::setNames(list(function(x, table) {
    if (identical(substitute(x), quote(left)) && identical(substitute(table), quote(right)))
      stop("hashed an aligned sparse UpSet prefix")
    match(x, table, nomatch = 0L) > 0L
  }), "%in%"), parent = environment(f))
  expect_identical(f(list(a, z)), 2L)
  expect_identical(f(list(z, a)), 2L)
})

test_that("An UpSet suffix intersection uses its two observed regions", {
  large <- seq.int(2L, 6400L, by = 2L)
  small <- utils::tail(large, 1200L)
  count <- .upset_observed_intersections
  environment(count) <- list2env(list(`%in%` = function(x, table) {
    stop("hashed nested suffix membership")
  }), parent = environment(count))
  expect_equal(count(list(large, small)), 2L)
  expect_equal(count(list(small, large, integer())), 2L)
  altered <- c(small[1L] - 1L, small[-1L])
  expect_equal(.upset_observed_intersections(list(large, altered)), 3L)
})

test_that("Sorted sparse UpSet factors map character members in row order", {
  lv <- sprintf("item%05d", 1:4800)
  ids <- seq.int(2L, 2800L, by = 2L)
  d <- data.frame(a = factor(lv[ids], levels = lv), b = factor(lv[ids], levels = lv))
  f <- plt_upset
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(table), quote(observed)) && identical(substitute(x), quote(codes))) {
      stop("rematched sorted factor membership")
    }
    base::match(x, table, ...)
  }), parent = environment(f))
  draw <- function(fn) fn(d, vars = c("a", "b"),
                          levels = c(lv[seq.int(20L, 2400L, 20L)], "unobserved"),
                          output = "data")
  expect_identical(draw(f), draw(plt_upset))
})

test_that("Mixed native numeric UpSet vectors keep exact membership and missing identities", {
  d <- list(int = c(2L, 4L, 9L, NA_integer_), dbl = c(4, 8.75, 9, NA_real_, NaN),
            other = c(2L, 7L))
  f <- plt_upset
  environment(f) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(member_in(all_elements, x))))
      stop("scanned all numeric rows independently for each mixed set")
    base::which(x, ...)
  }), parent = environment(f))
  expect_identical(f(d, output = "data"), plt_upset(d, output = "data"))
})

test_that("Decreasing sparse UpSet categories keep their row memberships", {
  n <- 1250L
  levels <- sprintf("r%04d", seq_len(3L * n))
  a <- structure(seq.int(2L * n, 2L, by = -2L), levels = levels, class = "factor")
  d <- data.frame(a = a, b = rep(c("yes", "no"), length.out = n))
  f <- plt_upset
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(codes)) && length(x) == n)
      stop("deduplicated decreasing sparse UpSet membership codes")
    base::unique(x, ...)
  }), parent = environment(f))
  draw <- function(fn) fn(d, names(d), levels = c(levels[c(2L, 4L, 42L)], "yes"), output = "data")
  expect_identical(draw(f), draw(plt_upset))
})

test_that("Universal UpSet membership reuses sparse residual intersections", {
  n <- 30000L
  a <- seq.int(2L, n, by = 8L)
  b <- seq.int(4L, n, by = 7L)
  f <- .upset_observed_intersections
  environment(f) <- list2env(list(.upset_row_codes = function(...) {
    stop("allocated all row codes below universal UpSet membership")
  }), parent = environment(f))
  expect_identical(f(list(universal = seq_len(n), a = a, b = b)), 4L)
  expect_identical(f(list(universal = seq_len(n), a = a, b = a)), 2L)
})

test_that("Sparse repeated UpSet factor labels preserve selected rows", {
  n <- 1600L
  dictionary <- sprintf("target%05d", seq_len(4400L))
  x <- structure(rep(c(3001L, 2700L, 271L, 1L), each = n / 4L),
                 levels = dictionary, class = c("ordered", "factor"))
  d <- data.frame(a = x, b = rep(c(dictionary[3001L], "other"), n / 2L))
  f <- plt_upset
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(codes)) && length(x) == n)
      stop("hashed repeated sparse UpSet labels")
    base::unique(x, ...)
  }), parent = environment(f))
  draw <- function(fn) fn(d, vars = c("a", "b"), levels = dictionary[c(271L, 3001L)], output = "data")
  expect_identical(draw(f), draw(plt_upset))
})

test_that("Mixed dense and sparse UpSet patterns use region boundaries", {
  f <- .upset_observed_intersections
  environment(f) <- list2env(list(.upset_row_codes = function(...) stop("allocated UpSet codes per addressed row")),
                             parent = environment(f))
  for (sets in list(list(1:5000, integer(), 1000:7500, c(1L, 999L, 1200L, 7400L, 8200L)),
                   list(c(100L, 1001L, 9000L), 1000:1000, 1001:9000))) {
    codes <- .upset_row_codes(sets)
    expect_identical(f(sets), length(unique(codes[codes > 0L])))
  }
})

test_that("Repeated large UpSet memberships share the first row update", {
  a <- seq.int(2L, 7800L, by = 2L)
  b <- seq.int(1L, 7800L, by = 3L)
  sets <- list(a, 1:7800, a, b, a, integer())
  fn <- .upset_row_codes
  passes <- 0L
  environment(fn) <- list2env(list(bitwOr = function(a, b) {
    passes <<- passes + 1L
    bitwOr(a, b)
  }), parent = environment(fn))
  expect_identical(fn(sets), .upset_row_codes(sets))
  expect_identical(passes, 1L)
})

test_that("Native calendar UpSet matches need no complete row mask", {
  d <- data.frame(a = as.Date(rep(c(-3, 0, 14), 490L), origin = "1970-01-01"),
                  b = as.Date(rep(c(0, 27), 735L), origin = "1970-01-01"))
  wanted <- as.Date(c(0, 14, NA), origin = "1970-01-01")
  fn <- plt_upset
  environment(fn) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(values)) && inherits(x, "Date") && length(x) == nrow(d))
      stop("added a complete calendar UpSet mask")
    base::is.na(x)
  }), parent = environment(fn))
  draw <- function(f) f(d, vars = names(d), levels = wanted, output = "data")
  expect_identical(draw(fn), draw(plt_upset))
})

test_that("Logical UpSet membership selectors preserve requested missing states", {
  d <- data.frame(a = rep(c(TRUE, FALSE, NA), 500L), b = rep(c(NA, TRUE, TRUE, FALSE), 375L))
  choices <- list(TRUE, FALSE, c(FALSE, NA), c(TRUE, FALSE, NA), c(TRUE, FALSE))
  reference <- lapply(choices, function(k) plt_upset(d, vars = names(d), levels = k, output = "data"))
  fn <- plt_upset
  lookup <- function(x, table) {
    if (is.logical(x) && length(x) == nrow(d)) stop("looked up all logical UpSet selections")
    base::`%in%`(x, table)
  }
  environment(fn) <- list2env(setNames(list(lookup), "%in%"), parent = environment(fn))
  expect_identical(lapply(choices, function(k) fn(d, vars = names(d), levels = k, output = "data")), reference)
})

test_that("UpSet combines large duplicates that follow an unrelated first set", {
  rows <- seq.int(3L, 8000L, by = 5L)
  other <- seq.int(4L, 8000L, by = 5L)
  sets <- list(c(1L, 7000L), rows, other, rows, other, rows)
  f <- .upset_row_codes
  touched <- 0L
  environment(f) <- list2env(list(bitwOr = function(a, b) {
    if (length(a) >= 1024L) touched <<- touched + 1L
    base::bitwOr(a, b)
  }), parent = environment(f))
  expect_identical(f(sets, n = 8000L), .upset_row_codes(sets, n = 8000L))
  expect_equal(touched, 2L)
})

test_that("Disjoint ordered memberships write unused UpSet rows directly", {
  sets <- list(seq.int(2L, 2499L, by = 2L), 2600:5400, integer(), 5600:8500)
  n <- 9000L
  expected <- .upset_row_codes(sets, n)
  f <- .upset_row_codes
  environment(f) <- list2env(list(bitwOr = function(...) stop("merged codes for disjoint memberships")),
                             parent = environment(f))
  expect_identical(f(sets, n), expected)
  expect_identical(f(lapply(sets, as.double), n), expected)
  sets[[2L]][[17L]] <- 2L
  expect_error(f(sets, n), "merged codes for disjoint memberships")
})

test_that("Set pattern counts accept exact double row addresses", {
  sets <- list(c(1, 3, 5), c(2, 3, 7), c(5, 8), numeric())
  integer_sets <- lapply(sets, as.integer)
  expect_identical(.upset_observed_intersections(sets), .upset_observed_intersections(integer_sets))
  expect_identical(.upset_row_codes(sets), .upset_row_codes(integer_sets))
})

test_that("Disconnected upset ranges preserve each component's observed intersections", {
  sets <- list(c(1L, 4L, 7L), c(4L, 6L, 10L),
               1000000L + c(1L, 4L, 7L), 1000000L + c(4L, 6L, 10L))
  local_mocked_bindings(.upset_row_codes = function(...) stop("built disconnected upset row codes"),
                        .package = "UtilsR")
  expect_identical(.upset_observed_intersections(sets), 6L)
  expect_identical(.upset_observed_intersections(list(1:100, 2:5, 10:12)), 3L)
})

test_that("Dense upset intersections sweep distinct row boundaries", {
  sets <- list(1:15, 3:10, 5:16, 11:17, c(3L, 13L))
  expected <- .upset_observed_intersections(sets)
  f <- .upset_observed_intersections
  environment(f) <- list2env(list(`>=` = function(e1, e2) {
    if (identical(substitute(e1), quote(starts_at)))
      stop("classified every dense interval boundary")
    base::`>=`(e1, e2)
  }), parent = environment(f))
  expect_identical(f(sets), expected)
  expect_identical(f(sets[1:4]), .upset_observed_intersections(sets[1:4]))
})

test_that("Out-of-order disjoint UpSet memberships do not need bitwise merges", {
  sets <- list(3001:5000, 1:2000, 2001:3000)
  fn <- .upset_row_codes
  environment(fn) <- list2env(list(bitwOr = function(...) {
    stop("merged bitmasks for disjoint upset memberships")
  }), parent = environment(fn))
  expect_identical(fn(sets), rep.int(c(2L, 4L, 1L), c(2000, 1000, 2000)))
  overlap <- list(3001:5000, 1:2000, 2000:3001)
  expect_identical(.upset_row_codes(overlap)[c(1L, 2000L, 2001L, 3001L, 3002L)],
                   c(2L, 6L, 4L, 5L, 1L))
})

test_that("Identically referenced UpSet sets reuse the original member vector", {
  members <- rep(c("z", "a", NA_character_, "b"), 600L)
  input <- list(A = members, B = members, C = members)
  ref <- plt_upset(input, output = "data")
  fn <- plt_upset
  environment(fn) <- list2env(list(unlist = function(x, ...) {
    if (identical(substitute(x), quote(data))) stop("concatenated the same upset set repeatedly")
    base::unlist(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(input, output = "data"), ref)
})

test_that("Matching factor UpSet sets keep coded and genuine missing member identities", {
  x <- structure(rep(c(1L, 2L, NA_integer_, 1L, 3L), 360L),
                 levels = c("a", NA_character_, "b", "unused"), class = "factor")
  sets <- list(first = x, second = x, third = x)
  ref <- plt_upset(sets, output = "data")
  f <- plt_upset
  environment(f) <- list2env(list(unlist = function(x, ...) {
    if (identical(substitute(x), quote(data))) stop("assembled multiple references to the same factor set")
    base::unlist(x, ...)
  }), parent = environment(f))
  expect_identical(f(sets, output = "data"), ref)
})

test_that("Aliased binary set columns keep their separate UpSet group names", {
  x <- rep(c("selected", "other", NA_character_), 480L)
  d <- vctrs::new_data_frame(list(first = x, second = x))
  f <- plt_upset
  original <- base::match
  scans <- 0L
  environment(f) <- list2env(list(`%in%` = function(x, table) {
    if (length(x) == nrow(d) && identical(table, "selected")) {
      scans <<- scans + 1L
      if (scans > 1L) stop("searched the same UpSet set column twice")
    }
    original(x, table, nomatch = 0L) > 0L
  }), parent = environment(f))
  draw <- function(fn) fn(d, vars = c("first", "second"), levels = "selected", output = "data")
  expect_identical(draw(f), draw(plt_upset))
  expect_identical(scans, 1L)
})

test_that("Complete logical sets selected on both flags need no missingness mask", {
  d <- data.frame(a = rep(c(TRUE, FALSE), 650L), b = rep(c(FALSE, TRUE, TRUE, FALSE), 325L))
  f <- plt_upset
  environment(f) <- list2env(list(is.na = function(x) {
    if (is.logical(x) && length(x) == nrow(d)) stop("allocated a mask for already complete logical sets")
    base::is.na(x)
  }), parent = environment(f))
  run <- function(fn, d) fn(d, vars = c("a", "b"), levels = c(TRUE, FALSE), output = "data")
  expect_identical(run(f, d), run(plt_upset, d))
})

test_that("Interior sparse membership subsets avoid full set matching", {
  large <- seq.int(1L, 18001L, by = 2L)
  subset <- large[1001:3000]
  fn <- .upset_observed_intersections
  environment(fn) <- list2env(list("%in%" = function(x, table) {
    if (identical(x, subset) && identical(table, large)) stop("matched a complete interior set slice")
    base::`%in%`(x, table)
  }), parent = environment(fn))
  expect_identical(fn(list(subset, large)), 2L)
  changed <- subset
  changed[[20L]] <- changed[[20L]] + 1L
  expect_identical(fn(list(changed, large)), 3L)
})

test_that("Data-only UpSet results need no default palette decoding", {
  d <- list(A = c("a", "b"), B = c("b", "c"))
  expected <- plt_upset(d, output = "data")
  rgb <- grDevices::col2rgb
  calls <- 0L
  local_mocked_bindings(col2rgb = function(...) {
    calls <<- calls + 1L
    rgb(...)
  }, .package = "grDevices")
  expect_identical(plt_upset(d, output = "data"), expected)
  expect_identical(calls, 0L)
  expect_error(plt_upset(d, output = "data", colors = "invalid-colour-name"), "valid colours")
})

test_that("Aliased calendar UpSet columns reuse exact membership rows", {
  days <- as.Date("2024-01-01") + rep(c(0L, 1L, NA_integer_), 440L)
  d <- data.frame(first = days, second = days)
  fn <- plt_upset
  calls <- 0L
  native <- .native_time_na
  environment(fn) <- list2env(list(.native_time_na = function(x, ...) {
    if (identical(x, days)) calls <<- calls + 1L
    native(x, ...)
  }), parent = environment(fn))
  run <- function(f) f(d, vars = names(d), levels = days[c(1L, 3L)], output = "data")
  expect_identical(run(fn), run(plt_upset))
  expect_identical(calls, 1L)
})

test_that("Overlapping contiguous UpSet ranges use direct membership assignments", {
  n <- 9000L
  sets <- list(A = seq_len(n), B = 1000:6200, C = 4170:7800)
  expected <- .upset_row_codes(sets, n)
  fn <- .upset_row_codes
  environment(fn) <- list2env(list(bitwOr = function(...) stop("merged each overlapping dense row individually")),
                             parent = environment(fn))
  expect_identical(fn(sets, n), expected)
  expect_identical(expected[c(1L, 1000L, 4170L, 6210L)], c(1L, 3L, 7L, 5L))
})

test_that("Overlapping contiguous membership codes need no synthetic index ranges", {
  n <- 5200L
  left <- seq_len(3500L)
  right <- seq.int(1800L, 4200L)
  sets <- list(left, right, seq_len(n))
  f <- .upset_row_codes
  environment(f) <- list2env(list(seq.int = function(from, ...) {
    if (identical(substitute(from), quote(left[[1L]])) ||
        identical(substitute(from), quote(right[[1L]])))
      stop("compared a contiguous membership vector with a duplicate range")
    base::seq.int(from, ...)
  }), parent = environment(f))
  expect_identical(f(sets, n), .upset_row_codes(sets, n))
  sets[[1L]] <- rev(left)
  expect_identical(f(sets, n), .upset_row_codes(sets, n))
})

test_that("Venn treatment formats each outline set identifier once", {

  outline <- data.frame(X = seq_len(4800L), Y = 0, id = factor(rep(c("b", "a", "c"), each = 1600L)))
  base <- ggplot2::ggplot() + ggplot2::geom_polygon(data = outline) + ggplot2::geom_polygon(data = outline)
  f <- .plt_upset_venn_fill
  environment(f) <- list2env(list(as.character = function(x, ...) {
    if (is.factor(x) && length(x) == nrow(outline)) stop("converted every Venn outline vertex to text")
    base::as.character(x, ...)
  }), parent = environment(f))
  draw <- function(fn) fn(base, "category", c("red", "blue", "green"), 0.6, "black")
  expect_identical(draw(f)[["scales"]]$get_scales("fill")$palette(3L),
                   draw(.plt_upset_venn_fill)[["scales"]]$get_scales("fill")$palette(3L))
  expect_identical(draw(f)[["layers"]][[1L]][["data"]], outline)

})

test_that("Empty UpSet bit coding returns the zero-length result", {

  expect_identical(.upset_row_codes(list()), integer())
  expect_identical(.upset_row_codes(list(), n = 4L), rep.int(0L, 4L))

})

test_that("Sparse two-set UpSet intersections avoid the sorted lookup clamp", {

  left <- seq.int(2L, 200000L, by = 2L)
  right <- c(5L, 8L, 10L, 220001L)
  f <- .upset_observed_intersections
  environment(f) <- list2env(list(pmax.int = function(..., na.rm = FALSE) {
    stop("clamped all sparse UpSet lookup indices")
  }), parent = environment(f))
  expect_identical(f(list(a = left, b = right)), 3L)
  expect_identical(f(list(a = left, b = c(5L, 220001L))), 2L)

})

test_that("Ordered aliased UpSet lists retain their shared factor dictionary", {

  n <- 1400L
  x <- ordered(rep(c("early", "late", NA), length.out = n), levels = c("late", "early", "unused"))
  x_copy <- x[seq_len(n)]
  f <- plt_upset
  environment(f) <- list2env(list(unlist = function(x, ...) {
    if (identical(substitute(x), quote(data)) && all(vapply(x, is.ordered, logical(1L))))
      stop("merged the same ordered UpSet dictionary for each set")
    base::unlist(x, ...)
  }), parent = environment(f))
  expect_identical(f(list(A = x, B = x), output = "data"),
                   plt_upset(list(A = x, B = x_copy), output = "data"))

})

test_that("Sparse in-range UpSet members keep all lookup positions", {

  a <- seq.int(2L, 160000L, by = 2L)
  b <- c(5L, 8L, 10L, 140007L)
  f <- .upset_observed_intersections
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (!missing(i) && identical(substitute(x), quote(at)) && is.logical(i))
      stop("resliced the full valid UpSet lookup")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  expect_identical(f(list(a = a, b = b)), 3L)

})

test_that("A completely contained UpSet membership uses its known size", {
  full <- seq_len(22000L)
  contained <- seq.int(2L, 20000L, by = 2L)
  f <- .upset_observed_intersections
  environment(f) <- list2env(list(findInterval = function(x, vec, ...) {
    if (identical(substitute(vec), quote(sparse)) && identical(x, c(1, 20000))) {
      stop("searched the boundaries of a fully contained UpSet membership")
    }
    base::findInterval(x, vec, ...)
  }), parent = environment(f))
  expect_identical(f(list(a = full, b = contained)), 2L)
  expect_identical(f(list(a = contained, b = full)), 2L)
  expect_identical(f(list(a = seq.int(3L, 15000L), b = contained)), 3L)
})

test_that("Aliased named native UpSet vectors share their member dictionary", {
  x <- stats::setNames(rep(seq_len(600L), 3L), sprintf("m%04d", seq_len(1800L)))
  d <- list(a = x, b = x)
  f <- plt_upset
  environment(f) <- list2env(list(unlist = function(x, ...) {
    if (identical(substitute(x), quote(data))) stop("performed redundant work")
    base::unlist(x, ...)
  }), parent = environment(f))
  expect_identical(f(d, output = "data"), plt_upset(d, output = "data"))
})

test_that("Two sparse memberships touching at one endpoint share that row", {
  sets <- list(a = seq.int(1L, 4001L, 2L), b = seq.int(4001L, 8001L, 2L))
  f <- .upset_observed_intersections
  environment(f) <- list2env(list("%in%" = function(x, table) {
    if (identical(substitute(x), quote(left))) stop("performed redundant work")
    base::"%in%"(x, table)
  }), parent = environment(f))
  expect_identical(f(sets), 3L)
  expect_identical(f(rev(sets)), 3L)
})

test_that("Explicit factor missing levels reuse the flattened member positions", {
  a <- factor(c("x","y",NA,"x"), exclude = NULL)
  b <- factor(c("q","y",NA,"q"), exclude = NULL)
  d <- list(A = a, B = b)
  f <- plt_upset
  environment(f) <- list2env(list("unlist" = function(x, ...) {
    if (identical(substitute(x), quote(codes)) && exists("all_elements", envir = parent.frame(), inherits = FALSE)) stop("performed redundant work")
    base::"unlist"(x, ...)
  }), parent = environment(f))
  expect_identical(f(d, output = "data"), plt_upset(d, output = "data"))
})

test_that("UpSet intersection counting reuses observed endpoints", {
  f <- .upset_observed_intersections
  copies <- 0L
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(last)) && identical(substitute(i), quote(observed)))
      copies <<- copies + 1L
    base::"["(x, i, ...)
  }), parent = environment(f))
  sets <- list(a = seq_len(10L), empty = integer(), b = seq_len(230L), c = seq_len(191L))
  expect_identical(f(sets), 3L)
  expect_identical(copies, 0L)
})

test_that("A sparse UpSet edge singleton needs no interval search", {
  f <- .upset_observed_intersections
  environment(f) <- list2env(list("findInterval" = function(x, ...) {
    if (TRUE) stop("performed redundant work")
    base::"findInterval"(x, ...)
  }), parent = environment(f))
  sets <- list(a = 12L, b = seq.int(12L, 4400L, by = 2L))
  expect_identical(f(sets), .upset_observed_intersections(sets))
  expect_identical(f(sets), 2L)
  sets$a <- 13L
  expect_identical(.upset_observed_intersections(sets), 2L)
})

test_that("Presorted disjoint UpSet spans need no interval ordering pass", {
  sets <- lapply(seq_len(30L), function(j) seq.int(100L * j, length.out = 55L))
  f <- .upset_observed_intersections
  environment(f) <- list2env(list("order" = function(x, ...) {
    if (identical(substitute(x), quote(starts)) && length(x) == 30L && x[[1L]] < x[[30L]]) stop("performed redundant work")
    base::"order"(x, ...)
  }), parent = environment(f))
  expect_identical(f(sets), 30L)
  expect_identical(f(rev(sets)), .upset_observed_intersections(sets))
})

test_that("Reuse the positions of populated sets for UpSet intersection counts", {
  f <- .upset_observed_intersections
  environment(f) <- list2env(list("sum" = function(x, ...) {
    if (identical(substitute(x), quote(sizes > 0L))) stop("unnecessary sum call")
    base::`sum`(x, ...)
  }), parent = environment(f))
  expect_identical(f(list(integer(), 2:6, 5:7)), 3L)
  expect_identical(f(list(integer(), 1:2)), 1L)
})

test_that("Count residual members from the two selected set lengths", {
  f <- .upset_observed_intersections
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(sizes)) && identical(substitute(i), quote(observed))) stop("unnecessary [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  expect_identical(f(list(3:9, integer(), 4:7)), 2L)
  expect_identical(f(list(3:9, 3:9)), 1L)
})

test_that("Use the smaller sparse set for the remaining membership probes", {
  f <- .upset_observed_intersections
  environment(f) <- list2env(list("%in%" = function(x, ...) {
    if (length(x) > 10L) stop("unnecessary %in% call")
    base::`%in%`(x, ...)
  }), parent = environment(f))
  x <- seq.int(1L, 1000L, by = 3L)
  expect_identical(f(list(x, c(4L, 9L, 13L))), 3L)
  large <- seq.int(1L, 120000L, by = 2L)
  small <- seq.int(2L, 120000L, by = 41L)
  expect_identical(f(list(large, small)), 3L)
  expect_identical(f(list(small, large)), 3L)
  expect_identical(f(list(large, large + 1L)), 2L)
})

test_that("Reuse the sparse lookup offset to exclude only leading misses", {
  f <- .upset_observed_intersections
  environment(f) <- list2env(list("which" = function(x, ...) {
    if (identical(substitute(x), quote(at > 0L))) stop("unnecessary which call")
    base::`which`(x, ...)
  }), parent = environment(f))
  x <- seq.int(11L, 10000L, by = 3L)
  expect_identical(f(list(c(1L, 11L, 13L, 14L), x)), 3L)
})

test_that("Bypass repeated equality checks for identical dense spans", {
  f <- .upset_observed_intersections
  environment(f) <- list2env(list("vapply" = function(x, ...) {
    if (identical(substitute(x), quote(sets[observed[-1L]]))) stop("unnecessary vapply call")
    base::`vapply`(x, ...)
  }), parent = environment(f))
  x <- seq_len(4096L)
  expect_identical(f(list(x, as.double(x), integer(), x)), 1L)
})

test_that("Count singleton UpSet components without another intersection pass", {
  f <- .upset_observed_intersections
  environment(f) <- list2env(list(".upset_observed_intersections" = function(sets) {
    if (length(sets) == 1L) stop("unnecessary recursion")
    .upset_observed_intersections(sets)
  }), parent = environment(f))
  expect_identical(f(list(1:4, 8:11, 9:13, 99L)), 5L)
})

test_that("Reuse dense span endpoints for the UpSet boundary sweep", {
  f <- .upset_observed_intersections
  environment(f) <- list2env(list("as.double" = function(x, ...) {
    if (identical(substitute(x), quote(ends[dense]))) stop("unnecessary as.double call")
    base::`as.double`(x, ...)
  }), parent = environment(f))
  expect_identical(f(list(1:1000, 501:1500, c(1L, 1000L))), 5L)
})

test_that("Count all positive UpSet patterns without a second code vector", {
  f <- .upset_observed_intersections
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(codes)) && identical(substitute(i), quote(codes > 0L))) stop("unnecessary [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  expect_identical(f(list(1:10, 3:9, 5:12)), 5L)
  expect_identical(f(list(2:11, 4:10, 6:13)), 5L)
})

test_that("Reuse grouped membership metadata for sparse UpSet row encoding", {
  f <- .upset_observed_intersections
  environment(f) <- list2env(list("max" = function(x, ...) {
    if (identical(substitute(x), quote(last))) stop("unnecessary max call")
    base::`max`(x, ...)
  }), parent = environment(f))
  expect_identical(f(list(c(2L, 9L), c(3L, 9L), c(2L, 8L), integer())), 4L)
})

test_that("Allocate integer UpSet codes directly without universal sets", {
  f <- .upset_row_codes
  environment(f) <- list2env(list("rep.int" = function(x, ...) {
    if (identical(substitute(x), quote(full_code))) stop("unnecessary rep.int call")
    base::`rep.int`(x, ...)
  }), parent = environment(f))
  expect_identical(f(list(2:4, 3:5), 6L), c(0L, 1L, 3L, 3L, 2L, 0L))
})

test_that("Bypass overlap processing for one partial UpSet membership", {
  f <- .upset_row_codes
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(partial))) stop("unnecessary [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  expect_identical(f(list(1:5, 2:3, integer())), c(1L, 3L, 3L, 1L, 1L))
  expect_identical(f(list(integer()), 3L), integer(3))
})

test_that("Fill matching contiguous UpSet ranges in one pass", {
  f <- .upset_row_codes
  environment(f) <- list2env(list("[<-" = function(x, i, value) {
    if (identical(substitute(i), quote(left))) stop("unnecessary range assignment")
    base::`[<-`(x, i, value)
  }), parent = environment(f))
  x <- 1001:4000
  expect_identical(f(list(x, 1:4000), 5000L), rep(c(2L, 3L, 0L), c(1000, 3000, 1000)))
})

test_that("Avoid duplicate size sorting for small UpSet memberships", {
  f <- .upset_row_codes
  environment(f) <- list2env(list("duplicated" = function(...) stop("unnecessary duplicated call")), parent = environment(f))
  expect_identical(f(list(1:2, 1:3, 3:4)), c(3L, 3L, 6L, 4L))
})

test_that("Inspect only earlier candidates when merging equal UpSet sets", {
  f <- .upset_row_codes
  environment(f) <- list2env(list("duplicated" = function(x, ..., fromLast = FALSE) {
    if (!fromLast) stop("unnecessary forward duplicate scan")
    base::duplicated(x, ..., fromLast = fromLast)
  }), parent = environment(f))
  x <- 1:1100
  y <- 2:1101
  expect_identical(f(list(x, y, x), 1102L), c(5L, rep.int(7L, 1099), 2L, 0L))
})

test_that("Leave distinct equal-size UpSet groups out of bit merging", {
  f <- .upset_row_codes
  environment(f) <- list2env(list("sum" = function(x, ...) {
    if (identical(substitute(x), quote(bits[same]))) stop("unnecessary sum call")
    base::`sum`(x, ...)
  }), parent = environment(f))
  expect_identical(f(list(1:1500, 1501:3000, 3001:4500)), rep(c(1L, 2L, 4L), each = 1500L))
})

test_that("Use natural span order for sorted UpSet row assignments", {
  f <- .upset_row_codes
  environment(f) <- list2env(list("order" = function(x, ...) {
    if (identical(substitute(x), quote(first))) stop("unnecessary order call")
    base::`order`(x, ...)
  }), parent = environment(f))
  expect_identical(f(list(1:2200, 2201:5000)), rep(c(1L, 2L), c(2200L, 2800L)))
})

test_that("Build singleton UpSet combinations directly from set names", {
  f <- plt_upset
  environment(f) <- list2env(list(".colSums" = function(x, m, n, ...) {
    if (m == 1L) stop("unnecessary singleton aggregation")
    base::.colSums(x, m, n, ...)
  }), parent = environment(f))
  d <- list(A = 1:3, B = 2:4, C = 4:6)
  expect_identical(f(d, output = "data"), plt_upset(d, output = "data"))
})

test_that("Build the full intersection label without a combination matrix", {
  f <- plt_upset
  environment(f) <- list2env(list(".colSums" = function(x, m, n, ...) {
    if (m == 3L) stop("unnecessary full intersection matrix")
    base::.colSums(x, m, n, ...)
  }), parent = environment(f))
  d <- list(A = 1:3, B = 2:4, C = 4:6)
  expect_identical(f(d, output = "data"), plt_upset(d, output = "data"))
})

test_that("Pass known UpSet set sizes to row coding", {
  f <- plt_upset
  environment(f) <- list2env(list(".upset_row_codes" = function(sets, n, sizes) {
    if (missing(sizes)) stop("unnecessary membership recount")
    .upset_row_codes(sets, n, sizes)
  }), parent = environment(f))
  d <- list(A = 1:3, B = 2:4, C = 4:6)
  expect_identical(f(d, output = "data"), plt_upset(d, output = "data"))
})

test_that("Keep natural group order for empty UpSet results", {
  f <- plt_upset
  environment(f) <- list2env(list("setdiff" = function(...) stop("unnecessary setdiff call")), parent = environment(f))
  d <- data.frame(A = c(FALSE, FALSE), B = c(FALSE, FALSE))
  x <- f(d, vars = names(d), levels = TRUE, output = "data")$intersect_group
  expect_identical(as.character(x), c("None", "None"))
  expect_identical(levels(x), c("A", "B", "A/B", "None"))
})

test_that("Count partially enclosed UpSet ranges from one open end", {
  f <- .upset_observed_intersections
  environment(f) <- list2env(list("diff" = function(x, ...) {
    if (identical(substitute(x), quote(findInterval(c(as.double(lo) - 1, hi), sparse)))) stop("redundant diff call")
    base::`diff`(x, ...)
  }), parent = environment(f))
  expect_identical(f(list(1:40, c(10L, 32L, 80L))), 3L)
  expect_identical(f(list(c(1L, 8L, 32L), 5:40)), 3L)
})

test_that("Handle short aligned UpSet subsets at either outer edge", {
  f <- .upset_observed_intersections
  environment(f) <- list2env(list("%in%" = function(x, ...) {
    if (identical(substitute(x), quote(small))) stop("redundant %in% call")
    base::`%in%`(x, ...)
  }), parent = environment(f))
  expect_identical(f(list(c(1L, 4L), c(1L, 4L, 10L))), 2L)
  expect_identical(f(list(c(4L, 10L), c(1L, 4L, 10L))), 2L)
})

test_that("Inspect complete UpSet lists without reselecting all entries", {
  f <- .upset_observed_intersections
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(sets)) && !missing(i) && identical(substitute(i), quote(observed))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  s <- list(1:1000, 501:1500, 701:1800)
  expect_identical(f(s), .upset_observed_intersections(s))
})

test_that("Preserve all populated UpSet endpoints without an index copy", {
  f <- .upset_observed_intersections
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(last)) && !missing(i) && identical(substitute(i), quote(observed))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  s <- list(1:1000, 501:1500, 701:1800)
  expect_identical(f(s), .upset_observed_intersections(s))
})

test_that("Use supplied membership sizes directly across a complete UpSet list", {
  f <- .upset_observed_intersections
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(sizes)) && !missing(i) && identical(substitute(i), quote(observed))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  s <- list(1:1000, 501:1500, c(1L, 1000L))
  expect_identical(f(s), .upset_observed_intersections(s))
})

test_that("Skip cumulative endpoint scans for sets with a shared start", {
  f <- .upset_observed_intersections
  environment(f) <- list2env(list("cummax" = function(x, ...) {
    if (identical(substitute(x), quote(ends[by_start]))) stop("redundant cummax call")
    base::`cummax`(x, ...)
  }), parent = environment(f))
  s <- list(1:200, 1:100, 1:900)
  expect_identical(f(s), .upset_observed_intersections(s))
})

test_that("Use ordered endpoints directly when scanning for UpSet span gaps", {
  f <- .upset_observed_intersections
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(ends)) && !missing(i) && identical(substitute(i), quote(by_start))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  expect_identical(f(list(1:100, 201:300, 401:500)), 3L)
})

test_that("Read a lone sparse membership size from the occupied subset", {
  f <- .upset_observed_intersections
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(sizes)) && !missing(i) && identical(substitute(i), quote(observed[sparse]))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  s <- list(1:1000, 501:1500, c(1L, 1000L))
  expect_identical(f(s), .upset_observed_intersections(s))
})

test_that("Take dense UpSet sweep coordinates without filtering all spans", {
  f <- .upset_observed_intersections
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(starts)) && !missing(i) && identical(substitute(i), quote(dense))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  s <- list(1:1000, 501:1500, 701:1800)
  expect_identical(f(s), .upset_observed_intersections(s))
})

test_that("Use only observed edges for fully dense UpSet sweeps", {
  f <- .upset_observed_intersections
  environment(f) <- list2env(list("max" = function(x, ...) {
    if (identical(substitute(x), quote(ends))) stop("redundant max call")
    base::`max`(x, ...)
  }), parent = environment(f))
  s <- list(11:1000, 501:1500, 701:1800)
  expect_identical(f(s), .upset_observed_intersections(s))
})

test_that("Reuse all dense intersection bits during an UpSet sweep", {
  f <- .upset_observed_intersections
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(bits)) && !missing(i) && identical(substitute(i), quote(dense))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  s <- list(1:1000, 501:1500, 701:1800)
  expect_identical(f(s), .upset_observed_intersections(s))
})

test_that("Return full UpSet bitsets without gathering a full logical selection", {
  f <- .upset_row_codes
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(bits)) && !missing(i) && identical(substitute(i), quote(full))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  expect_identical(f(list(1:10, 1:10, 1:10)), rep.int(7L, 10L))
})

test_that("Skip complementing universal memberships when none exist", {
  f <- .upset_row_codes
  environment(f) <- list2env(list("!" = function(x, ...) {
    if (identical(substitute(x), quote(full))) stop("redundant ! call")
    base::`!`(x, ...)
  }), parent = environment(f))
  sets <- list(1:3, 5:7, integer())
  expect_identical(f(sets, 8L), .upset_row_codes(sets, 8L))
})

test_that("Avoid summing a pair of partial set sizes twice", {
  f <- .upset_row_codes
  scans <- 0L
  environment(f) <- list2env(list("sum" = function(x, ...) {
    if (identical(substitute(x), quote(sizes[partial]))) {
      scans <<- scans + 1L
      if (scans > 1L) stop("redundant pair size scan")
    }
    base::sum(x, ...)
  }), parent = environment(f))
  sets <- list(1:2000, 2501:5100)
  expect_identical(f(sets, 5500L), .upset_row_codes(sets, 5500L))
})

test_that("Use existing UpSet member rows for a contained intersection", {
  f <- .upset_row_codes
  environment(f) <- list2env(list("seq.int" = function(x, ...) {
    if (identical(substitute(x), quote(lo))) stop("redundant seq.int call")
    base::`seq.int`(x, ...)
  }), parent = environment(f))
  sets <- list(1:4000, 1001:3500)
  expect_identical(f(sets, 4500L), .upset_row_codes(sets, 4500L))
})

test_that("Compare equal-sized UpSet pairs without an intermediate list", {
  f <- .upset_row_codes
  environment(f) <- list2env(list("vapply" = function(x, ...) {
    if (identical(substitute(x), quote(sets[partial[-1L]]))) stop("redundant vapply call")
    base::`vapply`(x, ...)
  }), parent = environment(f))
  expect_identical(f(list(c(1L, 3L), c(1L, 3L)), 4L), c(3L, 0L, 3L, 0L))
})

test_that("Avoid duplicate searches for two distinct large set sizes", {
  f <- .upset_row_codes
  environment(f) <- list2env(list("duplicated" = function(x, ...) {
    if (identical(substitute(x), quote(matching_sizes))) stop("redundant duplicated call")
    base::`duplicated`(x, ...)
  }), parent = environment(f))
  sets <- list(1:1800, 10:2300, 11:20)
  expect_identical(f(sets, 3000L), .upset_row_codes(sets, 3000L))
})

test_that("Compare single UpSet merge candidates directly", {
  f <- .upset_row_codes
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(sets)) && !missing(i) && identical(substitute(i), quote(candidates))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  sets <- list(1:1400, 1:1400, 1:800)
  expect_identical(f(sets, 2000L), .upset_row_codes(sets, 2000L))
})

test_that("Retain complete sets of matching UpSet candidates", {
  f <- .upset_row_codes
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(candidates)) && !missing(i) && identical(substitute(i), quote(equal))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  sets <- list(1:1400, 1:1400, 1:1400, 1:500)
  expect_identical(f(sets, 2000L), .upset_row_codes(sets, 2000L))
})

test_that("Avoid rewriting partial membership positions when no bits merge", {
  f <- .upset_row_codes
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(partial)) && !missing(i) && identical(substitute(i), quote(bits[partial] != 0L))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  sets <- list(1:1800, 500:2299, 1801:3600)
  expect_identical(f(sets, 4000L), .upset_row_codes(sets, 4000L))
})

test_that("Use the original list to check spans across all partial memberships", {
  f <- .upset_row_codes
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(sets)) && !missing(i) && identical(substitute(i), quote(partial))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  sets <- list(1:2000, 2001:4100, 4101:6500)
  expect_identical(f(sets, 6800L), .upset_row_codes(sets, 6800L))
})

test_that("Compare adjacent disjoint ranges directly in natural order", {
  f <- .upset_row_codes
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(first)) && !missing(i) && identical(substitute(i), quote(by_start[-1L]))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  sets <- list(1:2000, 2001:4100, 4101:6500)
  expect_identical(f(sets, 6800L), .upset_row_codes(sets, 6800L))
})

test_that("Reuse a complete UpSet input frame for set selection", {
  f <- plt_upset
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(data)) && !missing(i) && identical(substitute(i), quote(vars))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(a = c(TRUE, FALSE, NA), b = c(FALSE, TRUE, TRUE))
  run <- function(fn) fn(d, vars = names(d), levels = TRUE, output = "data")
  expect_identical(run(f), run(plt_upset))
})

test_that("Check missing UpSet variables only for partial selections", {
  f <- plt_upset
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(vars)) && !missing(i) && identical(substitute(i), quote(!vars %in% names(data)))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(a = c("Y", NA, "N"), b = c("N", "Y", "Y"))
  run <- function(fn) fn(d, vars = names(d), levels = "Y", output = "data")
  expect_identical(run(f), run(plt_upset))
})

test_that("Skip time-class filtering for unclassed UpSet selectors", {
  f <- plt_upset
  environment(f) <- list2env(list("vapply" = function(x, ...) {
    if (identical(substitute(x), quote(time_classes))) stop("redundant vapply call")
    base::`vapply`(x, ...)
  }), parent = environment(f))
  d <- data.frame(a = c("Y", NA, "N"), b = c("N", "Y", "Y"))
  run <- function(fn) fn(d, vars = names(d), levels = "Y", output = "data")
  expect_identical(run(f), run(plt_upset))
})

test_that("Share logical UpSet selector flags across columns", {
  f <- plt_upset
  scans <- 0L
  environment(f) <- list2env(list("%in%" = function(x, table) {
    if (identical(substitute(table), quote(value_levels)) && identical(x, TRUE)) {
      scans <<- scans + 1L
      if (scans > 1L) stop("redundant logical selection")
    }
    base::`%in%`(x, table)
  }), parent = environment(f))
  d <- data.frame(a = c(TRUE, FALSE, NA), b = c(FALSE, TRUE, TRUE))
  run <- function(fn) fn(d, vars = names(d), levels = c(TRUE, NA), output = "data")
  expect_identical(run(f), run(plt_upset))
})

test_that("Avoid building logical missing flags for complete UpSet members", {
  f <- plt_upset
  environment(f) <- list2env(list("is.na" = function(x, ...) {
    if (identical(substitute(x), quote(values))) stop("redundant is.na call")
    base::`is.na`(x, ...)
  }), parent = environment(f))
  d <- data.frame(a = c(TRUE, FALSE), b = c(FALSE, TRUE))
  run <- function(fn) fn(d, vars = names(d), levels = c(TRUE, NA), output = "data")
  expect_identical(run(f), run(plt_upset))
})

test_that("Use plain nonmissing UpSet matches directly when gaps are excluded", {
  f <- plt_upset
  environment(f) <- list2env(list("is.na" = function(x, ...) {
    if (identical(substitute(x), quote(values))) stop("redundant is.na call")
    base::`is.na`(x, ...)
  }), parent = environment(f))
  d <- data.frame(a = c("Y", NA, "N"), b = c("N", "Y", "Y"))
  run <- function(fn) fn(d, vars = names(d), levels = "Y", output = "data")
  expect_identical(run(f), run(plt_upset))
})

test_that("Reuse sparse UpSet selection flags that already exclude missing codes", {
  f <- plt_upset
  environment(f) <- list2env(list("anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(selected))) stop("redundant anyNA call")
    base::`anyNA`(x, ...)
  }), parent = environment(f))
  d <- data.frame(a = factor(c(1L, NA, 3L), levels = 1:12), b = factor(c(1L, 2L, 1L), levels = 1:12))
  run <- function(fn) fn(d, vars = names(d), levels = "1", output = "data")
  expect_identical(run(f), run(plt_upset))
})

test_that("Reuse negated UpSet codes for descending sparse factor runs", {
  f <- plt_upset
  scans <- 0L
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(codes)) && !...length()) {
      scans <<- scans + 1L
      if (scans > 1L) stop("redundant descending code allocation")
    }
    base::`-`(x, ...)
  }), parent = environment(f))
  d <- data.frame(a = factor(rep(600:1, each = 2L), levels = 1:2000),
                  b = rep(c("1", "3"), 600L))
  run <- function(fn) fn(d, vars = names(d), levels = "1", output = "data")
  expect_identical(run(f), run(plt_upset))
})

test_that("Bypass missing flag repairs for fully selected factor levels", {
  f <- plt_upset
  environment(f) <- list2env(list("anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(selected))) stop("redundant anyNA call")
    base::`anyNA`(x, ...)
  }), parent = environment(f))
  d <- data.frame(a = factor(c("Y","Y",NA)), b = factor(c("Y", NA, "Y")))
  run <- function(fn) fn(d, vars = names(d), levels = "Y", output = "data")
  expect_identical(run(f), run(plt_upset))
})

test_that("Avoid gathering unselected factor levels for empty UpSet matches", {
  f <- plt_upset
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(selected_levels)) && !missing(i) && identical(substitute(i), quote(codes))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(a = factor(c("x","z",NA)), b = factor(c("a", "b", "a")))
  run <- function(fn) fn(d, vars = names(d), levels = "Y", output = "data")
  expect_identical(run(f), run(plt_upset))
})

test_that("Read aligned UpSet display labels without matching names", {
  f <- plt_upset
  environment(f) <- list2env(list("match" = function(x, ...) {
    if (identical(substitute(x), quote(display_names))) stop("redundant match call")
    base::`match`(x, ...)
  }), parent = environment(f))
  d <- data.frame(a = c(TRUE, FALSE, NA), b = c(FALSE, TRUE, TRUE))
  run <- function(fn) fn(d, vars = names(d), levels = TRUE, output = "data", set.labels = c(a = "First", b = "Second"))
  expect_identical(run(f), run(plt_upset))
})

test_that("Use occupied UpSet regions directly for a lone partial set", {
  f <- plt_upset
  environment(f) <- list2env(list("match" = function(x, ...) {
    if (identical(substitute(x), quote(added))) stop("redundant match call")
    base::`match`(x, ...)
  }), parent = environment(f))
  d <- data.frame(a = c(TRUE, FALSE, TRUE), b = rep(FALSE, 3L))
  run <- function(fn) fn(d, vars = names(d), levels = TRUE, output = "data")
  expect_identical(run(f), run(plt_upset))
})

test_that("Assign the sole universal UpSet region without a name lookup", {
  f <- plt_upset
  environment(f) <- list2env(list("match" = function(x, ...) {
    if (identical(substitute(x), quote(region))) stop("redundant match call")
    base::`match`(x, ...)
  }), parent = environment(f))
  d <- data.frame(a = rep(TRUE, 4L), b = rep(FALSE, 4L))
  run <- function(fn) fn(d, vars = names(d), levels = TRUE, output = "data")
  expect_identical(run(f), run(plt_upset))
})

test_that("Skip empty UpSet variable subsets after successful name validation", {
  f <- plt_upset
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(vars)) && !missing(i) && identical(substitute(i), quote(!vars %in% names(data)))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(a = c(TRUE, FALSE), b = c(FALSE, TRUE), extra = 1:2)
  vars <- c("a", "b")
  expect_identical(f(d, vars, levels = TRUE, output = "data"),
                   plt_upset(d, vars, levels = TRUE, output = "data"))
  expect_error(f(d, c("a", "unknown"), output = "data"), "not found")
})

test_that("Count nested intervals from distinct right endpoints", {
  sets <- list(a = 2:12, b = 2:5, c = 2:7, d = 2:5, e = integer())
  expect_identical(.upset_observed_intersections(sets), 3L)
})

test_that("Count common-end interval memberships by their distinct starts", {
  sets <- list(a = 20:40, b = 4:40, c = 40L, d = 4:40)
  expect_identical(.upset_observed_intersections(sets), 3L)
})

test_that("Exclude empty memberships before reading UpSet endpoints", {
  sets <- list(a = integer(), b = 3:4, c = integer(), d = 5:6, e = 4:5)
  expect_identical(.upset_observed_intersections(sets), 4L)
})

test_that("Return separated sorted spans before accumulating endpoints", {
  x <- list(c(1L, 10L), integer(), 11:15, c(16L, 100L))
  expect_identical(.upset_observed_intersections(x), 3L)
})

test_that("Reuse active UpSet rows when comparing equal sparse sets", {
  x <- c(4L, 11L, 35L)
  expect_identical(.upset_observed_intersections(list(x, integer(), x, x)), 1L)
  expect_identical(.upset_observed_intersections(list(x, x, c(4L, 9L, 35L))), 3L)
})

test_that("Skip ordering span starts that are already decreasing", {
  sets <- list(70:80, 31:36, 10:14, 2:4)
  expect_identical(.upset_observed_intersections(sets), 4L)
})

test_that("Reuse the maximum row address throughout mixed UpSet counts", {
  sets <- list(1:1000, 501:2000, c(4L, 1400L))
  expect_identical(.upset_observed_intersections(sets), 5L)
})

test_that("Count overlaps of two sparse two-member sets from their endpoints", {
  expect_identical(.upset_observed_intersections(list(c(1, 9), c(1, 7))), 3L)
  expect_identical(.upset_observed_intersections(list(c(1, 9), c(1, 9))), 1L)
  expect_identical(.upset_observed_intersections(list(c(1, 9), c(4, 7))), 2L)
})

test_that("Skip sparse membership identity checks for unequal row counts", {
  expect_identical(.upset_observed_intersections(list(c(1L, 6L, 9L), c(1L, 5L, 6L, 9L))), 2L)
})

test_that("Exclude the empty UpSet code without a full logical vector", {
  x <- list(c(1L, 3L), c(1L, 2L), c(2L, 4L), c(1L, 4L))
  expect_identical(.upset_observed_intersections(x), 4L)
})

test_that("Compare adjacent span ends directly for an ordered UpSet sweep", {
  sets <- list(1:4, 3:5, 6:9, 7:10)
  expect_identical(.upset_observed_intersections(sets), 6L)
})

test_that("Compact only populated UpSet sets for sparse row addresses", {
  sets <- list(c(2L, 101L), c(5L, 300L), integer(), c(8L, 405L))
  expect_identical(.upset_observed_intersections(sets), 3L)
})

test_that("Return zero UpSet codes for empty membership lists", {
  x <- list(integer(), integer(), integer())
  expect_identical(.upset_row_codes(x, 12L), integer(12L))
})

test_that("Use every bit directly for fully shared partial memberships", {
  rows <- c(2L, 4L)
  expect_identical(.upset_row_codes(list(rows, rows, rows), 5L), c(0L, 7L, 0L, 7L, 0L))
})

test_that("Detect equal large paired memberships before constructing interval coordinates", {
  rows <- seq.int(2L, 5000L, 2L)
  out <- .upset_row_codes(list(rows, rows), 5000L)
  expect_identical(out, rep(c(0L, 3L), 2500L))
})

test_that("Write disjoint large pair bits without allocating a span list", {
  out <- .upset_row_codes(list(3001:6000, 1:2500), 6100L)
  expect_identical(out, rep(c(2L, 0L, 1L, 0L), c(2500, 500, 3000, 100)))
})

test_that("Reuse short shared native UpSet columns for value membership", {
  x <- c("Yes", "No", NA, "Yes")
  d <- vctrs::new_data_frame(list(a = x, b = x))
  out <- plt_upset(d, names(d), output = "data")
  expect_identical(as.character(out$intersect_group), c("a/b", "None", "None", "a/b"))
})

test_that("Use scalar logical UpSet selectors without constructing two match tables", {
  d <- data.frame(a = c(TRUE, FALSE, NA), b = c(FALSE, FALSE, TRUE))
  out <- plt_upset(d, names(d), levels = FALSE, output = "data")
  expect_identical(as.character(out$intersect_group), c("b", "a/b", "None"))
})

test_that("Return empty memberships for a missing-only query on complete native columns", {
  d <- data.frame(a = 1:3, b = c(NA, 2, 3))
  out <- plt_upset(d, names(d), levels = NA, output = "data")
  expect_identical(as.character(out$intersect_group), c("b", "None", "None"))
})

test_that("Select scalar numeric UpSet hits without repairing unused missing flags", {
  d <- data.frame(a = c(1, NA, NaN, 2), b = c(1L, 0L, 1L, 2L))
  out <- plt_upset(d, names(d), levels = 1, output = "data")
  expect_identical(as.character(out$intersect_group), c("a/b", "None", "b", "None"))
})

test_that("Use native timestamp hits directly when missing values are excluded", {
  x <- as.Date("2020-01-01") + c(0, NA, 1)
  d <- data.frame(a = x, b = rev(x))
  out <- plt_upset(d, names(d), levels = x[1], output = "data")
  expect_identical(as.character(out$intersect_group), c("a", "None", "b"))
})

test_that("Reuse named native vectors for matching UpSet selectors of the same type", {
  d <- vctrs::new_data_frame(list(a = c(x = "Yes", y = NA), b = c("No", "Yes")))
  out <- plt_upset(d, names(d), output = "data")
  expect_identical(as.character(out$intersect_group), c("a", "b"))
})

test_that("Share validated dimensions for exact UpSet frame selections", {
  d <- data.frame(a = c("Yes", "No"), b = c("No", "Yes"))
  out <- plt_upset(d, names(d), output = "data")
  expect_identical(out[names(d)], d)
  expect_identical(as.character(out$intersect_group), c("a", "b"))
})

test_that("Read complete reordered UpSet labels directly from matched positions", {
  d <- data.frame(a = c("No", "Yes"), b = c("Yes", "Yes"))
  out <- plt_upset(d, names(d), set.labels = c(b = "B", a = "A"), output = "data")
  expect_identical(as.character(out$intersect_group), c("B", "A/B"))
})

test_that("Use direct pair labels when enumerating UpSet combinations", {
  d <- data.frame(a = c(1, 1, 0), b = c(1, 0, 1), c = c(0, 1, 1))
  out <- plt_upset(d, names(d), levels = 1, output = "data")
  expect_identical(as.character(out$intersect_group), c("a/b", "a/c", "b/c"))
  expect_identical(levels(out$intersect_group)[4:8], c("a", "b", "c", "a/b/c", "None"))
})

test_that("Locate a lone partial UpSet group from its set position", {
  d <- data.frame(a = FALSE, b = c(FALSE, TRUE, FALSE))
  out <- plt_upset(d, names(d), levels = TRUE, output = "data")
  expect_identical(levels(out$intersect_group), c("b", "a", "a/b", "None"))
  expect_identical(as.integer(out$intersect_group), c(4L, 1L, 4L))
})

test_that("Reuse the ordered pair of observed UpSet groups for both assignments", {
  d <- data.frame(a = TRUE, b = c(TRUE, TRUE, FALSE))
  out <- plt_upset(d, names(d), levels = TRUE, output = "data")
  expect_identical(levels(out$intersect_group), c("a/b", "a", "b", "None"))
  expect_identical(as.integer(out$intersect_group), c(1L, 1L, 2L))
})
