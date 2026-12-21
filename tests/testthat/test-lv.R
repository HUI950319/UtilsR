# Observe constructed reports without replacing their statistical calculations.
# As at an interactive console: lv() prints its HTML tables only there, and
# gtsummary builds the grouped table's gt object only when it is printed.
capture_lv <- function(expr) {
  withr::local_options(rlang_interactive = TRUE)
  tables <- list()
  original_gt <- gt::gt
  testthat::local_mocked_bindings(
    gt = function(data, ...) {
      tables[[length(tables) + 1L]] <<- data
      original_gt(data, ...)
    },
    .package = "gt"
  )
  output <- utils::capture.output(suppressMessages(value <- withVisible(expr)))
  list(tables = tables, output = output, value = value)
}

test_that("Literal inspection columns need no data mask while expressions keep their lookup", {
  columns <- c("group", "non-syntactic name", paste0("other", seq_len(2000L)))
  resolve <- .lv_resolve_vars
  masks <- 0L
  environment(resolve) <- list2env(list(as.list = function(x, ...) {
    if (identical(x, columns)) masks <<- masks + 1L
    base::as.list(x, ...)
  }), parent = environment(resolve))
  literal <- rlang::new_quosure(columns[1:2], emptyenv())
  expect_identical(resolve(literal, columns, "count", multiple = TRUE), columns[1:2])
  expect_error(resolve(rlang::quo("absent"), columns, "group"), "not found in data")
  expect_identical(masks, 0L)

  group <- "non-syntactic name"
  expect_identical(resolve(rlang::quo(group), columns, "group"), "group")
  expect_identical(resolve(rlang::quo(.env$group), columns, "group"), group)
  expect_identical(masks, 2L)
})

test_that("cross-tabulation separates original columns from frequency columns", {
  data <- data.frame(n = c(10, 90, 90), category = c("a", "b", "b"))
  single <- capture_lv(lv(data, count = n))
  text <- paste(single$output, collapse = "\n")
  expect_match(text, "33.3%", fixed = TRUE)
  expect_match(text, "66.7%", fixed = TRUE)
  expect_false(grepl("n_pct", text, fixed = TRUE))

  for (name in c("n", "pct", "n_pct")) {
    names(data)[1L] <- name
    vars <- c(name, "category")
    result <- capture_lv(lv(data, count = vars))
    wide <- result$tables[[1L]]
    expect_identical(wide[["a"]], c("1 (100.0%)", "0", "1 (33.3%)"))
    expect_identical(wide[["b"]], c("0", "2 (100.0%)", "2 (66.7%)"))
    expect_identical(wide[["Total"]], c("1", "2", "3"))
    expect_identical(result$value$value, data)
    expect_false(result$value$visible)
  }
})

test_that("a Total category is retained beside the separate row total", {
  data <- data.frame(g = c("A", "A", "B"), x = c("Total", "x", "Total"))
  result <- capture_lv(lv(data, count = c(g, x)))
  wide <- result$tables[[1L]]
  expect_identical(wide[["Total"]], c("1 (50.0%)", "1 (100.0%)", "2 (66.7%)"))
  expect_identical(wide[["Total_1"]], c("2", "1", "3"))
  expect_identical(names(wide), c("g", "Total", "x", "Total_1"))
})

test_that("cross-tabulation uses the requested variables on grouped input", {
  data <- data.frame(stratum = c("U", "V", "V"),
                     a = c("A", "A", "A"), b = c("X", "X", "Y"))
  grouped <- dplyr::group_by(data, stratum)
  result <- capture_lv(lv(grouped, count = c(a, b)))
  expect_identical(result$tables[[1L]][["X"]], c("2 (66.7%)", "2 (66.7%)"))
  expect_identical(result$tables[[1L]][["Y"]], c("1 (33.3%)", "1 (33.3%)"))
  expect_false("stratum" %in% names(result$tables[[1L]]))
  expect_identical(result$value$value, grouped)
})

test_that("lv preserves the caller's complete gtsummary theme", {
  original <- gtsummary::get_gtsummary_theme()
  withr::defer({
    gtsummary::reset_gtsummary_theme()
    suppressMessages(gtsummary::set_gtsummary_theme(original))
  })
  custom <- list("pkgwide-str:theme_name" = "caller theme",
                 "pkgwide-str:language" = "en")
  suppressMessages(gtsummary::set_gtsummary_theme(custom))
  before <- gtsummary::get_gtsummary_theme()
  data <- data.frame(g = c("A", "A", "B", "B"), x = 1:4)

  capture_lv(lv(data, x))
  expect_identical(gtsummary::get_gtsummary_theme(), before)
  capture_lv(lv(data, x, group = g))
  expect_identical(gtsummary::get_gtsummary_theme(), before)
  capture_lv(lv(data, count = g))
  expect_identical(gtsummary::get_gtsummary_theme(), before)

  # Setting the compact theme for its own tables is not announced.
  for (call in list(quote(lv(data, x)), quote(lv(data, x, group = g)))) {
    utils::capture.output(expect_no_message(eval(call), message = "Setting theme"))
  }

  # Explicit missing levels are adapted before reaching the table backend.
  invalid <- data.frame(x = factor(c("a", NA), exclude = NULL))
  capture_lv(lv(invalid))
  expect_identical(gtsummary::get_gtsummary_theme(), before)
})

test_that("group and count resolve column names before caller objects", {
  data <- data.frame(g = c("A", "A", "B", "B"), x = 1:4)
  g <- 99
  grouped <- capture_lv(lv(data, x, group = g))
  expect_true(any(vapply(grouped$tables, function(x) {
    all(c("stat_1", "stat_2") %in% names(x)) && !"stat_3" %in% names(x)
  }, logical(1))))
  counted <- capture_lv(lv(data, count = g))
  expect_match(paste(counted$output, collapse = "\n"), "A +2 +50\\.0%")

  column <- "g"
  wrapper <- function(input) capture_lv(lv(input, x, group = column))
  expect_true(any(vapply(wrapper(data)$tables, function(x) {
    all(c("stat_1", "stat_2") %in% names(x))
  }, logical(1))))
  vars <- c("g", "x")
  expect_identical(capture_lv(lv(data, count = vars))$value$value, data)
  expect_identical(capture_lv(lv(data, count = c(column, "x")))$value$value, data)
})

test_that("invalid group and count controls cannot silently disable a mode", {
  data <- data.frame(g = c("A", "A", "B", "B"), x = 1:4)
  for (bad in list(FALSE, TRUE, 1, character(), NA_character_, c("g", "x"),
                   matrix("g"), list("g"))) {
    expect_error(capture_lv(lv(data, group = bad)), "group")
  }
  for (bad in list(FALSE, 1, character(), NA_character_, c("g", "g"),
                   matrix("g"), list("g"))) {
    expect_error(capture_lv(lv(data, count = bad)), "count")
  }
  expect_error(capture_lv(lv(data, count = c(g, g))), "distinct")
  expect_error(capture_lv(lv(data, group = "absent")), "not found")
})

test_that("Seurat controls use the same name resolution and preserve the object", {
  skip_if_not_installed("SeuratObject")
  counts <- matrix(rep(1:5, 8), nrow = 5,
                   dimnames = list(paste0("f", 1:5), paste0("c", 1:8)))
  object <- SeuratObject::CreateSeuratObject(Matrix::Matrix(counts, sparse = TRUE))
  object[["batch"]] <- rep(c("A", "B"), each = 4)
  object[["score"]] <- seq_len(8)
  object[["group_var"]] <- rep(c("u", "v"), 4)
  object[["count_vars"]] <- rep(c("u", "v"), 4)
  SeuratObject::Idents(object) <- rep(c("I", "II"), each = 4)
  before <- object

  column <- "batch"
  literal <- capture_lv(lv(object, score, group = "batch", add_cell_stats = FALSE))
  external <- capture_lv(lv(object, score, group = column, add_cell_stats = FALSE))
  expected <- capture_lv(lv(object[[]], score, group = "batch"))
  expect_equal(literal$tables, expected$tables)
  expect_equal(external$tables, expected$tables)
  expect_identical(external$value$value, before)
  expect_false(external$value$visible)

  vars <- c("batch", "orig.ident")
  counted <- capture_lv(lv(object, count = vars, add_cell_stats = FALSE))
  expect_identical(counted$tables[[1L]][["SeuratProject"]],
                   c("4 (100.0%)", "4 (100.0%)", "8 (100.0%)"))
  identity <- TRUE
  by_ident <- capture_lv(lv(object, score, group = identity, add_cell_stats = FALSE))
  expect_equal(by_ident$tables,
               capture_lv(lv(object, score, group = TRUE,
                             add_cell_stats = FALSE))$tables)
  expect_identical(object, before)
})

test_that("column selection retains aliases without altering input", {
  data <- data.frame(g = c("A", "A", "B", "B"), x = 1:4, other = 5:8)
  attr(data, "source") <- "unchanged"
  before <- data
  result <- capture_lv(lv(data, renamed = x))
  summary <- Filter(function(x) "n_special" %in% names(x), result$tables)[[1L]]
  expect_identical(summary$vars, "renamed")
  expect_equal(summary$n_unique, 4)
  expect_identical(result$value$value, before)
  expect_identical(data, before)
  grouped <- capture_lv(lv(data, renamed = x, group = g))
  expect_true(any(vapply(grouped$tables, function(x) {
    "label" %in% names(x) && any(grepl("renamed", x$label))
  }, logical(1))))
})

test_that("explicit empty selections do not expand to all columns", {
  data <- data.frame(g = c("A", "A", "B", "B"), x = 1:4)
  empty <- list(
    capture_lv(lv(data, dplyr::starts_with("absent"))),
    capture_lv(lv(data, pattern = "^absent$")),
    capture_lv(lv(data, g, group = g))
  )
  for (result in empty) {
    expect_length(result$tables, 0L)
    expect_identical(result$value$value, data)
    expect_false(result$value$visible)
  }
  all <- capture_lv(lv(data))
  summary <- Filter(function(x) "n_special" %in% names(x), all$tables)[[1L]]
  expect_identical(summary$vars, names(data))
})

test_that("pattern validation and override do not evaluate ignored selections", {
  data <- data.frame(x = 1:4, y = 5:8)
  expect_warning(
    result <- capture_lv(lv(data, stop("ignored"), pattern = "^y$")),
    "overrides"
  )
  summary <- Filter(function(x) "n_special" %in% names(x), result$tables)[[1L]]
  expect_identical(summary$vars, "y")
  for (pattern in list(NA_character_, c("x", "y"), 1, list("x"), "[")) {
    expect_error(capture_lv(lv(data, pattern = pattern)), "pattern")
  }
})

test_that("global data shortcuts still inspect and return the original dataset", {
  data <- data.frame(x = 1:4, y = 5:8)
  rlang::local_bindings(data = data, .env = globalenv())
  result <- capture_lv(lv(x))
  summary <- Filter(function(x) "n_special" %in% names(x), result$tables)[[1L]]
  expect_identical(summary$vars, "x")
  expect_identical(result$value$value, data)
  expect_identical(get("data", envir = globalenv()), data)
})

test_that("empty datasets return unchanged without reports or theme changes", {
  zero_rows <- data.frame(g = character(), x = numeric())
  zero_cols <- data.frame(row.names = seq_len(2))
  before <- gtsummary::get_gtsummary_theme()
  results <- list(capture_lv(lv(zero_rows)),
                  capture_lv(lv(zero_rows, group = g)),
                  capture_lv(lv(zero_rows, count = c(g, x))),
                  capture_lv(lv(zero_cols)))
  for (i in seq_along(results)) {
    result <- results[[i]]
    expect_length(result$tables, 0L)
    expect_identical(result$value$value, if (i == 4L) zero_cols else zero_rows)
    expect_false(result$value$visible)
  }
  expect_identical(gtsummary::get_gtsummary_theme(), before)
})

test_that("knitr receives native tables once in an asis chunk", {
  skip_if_not_installed("knitr")
  previous <- knitr::opts_knit$get("rmarkdown.pandoc.to")
  withr::defer(knitr::opts_knit$set(rmarkdown.pandoc.to = previous))
  knitr::opts_knit$set(rmarkdown.pandoc.to = "html")
  markdown <- knitr::knit(text = c(
    "```{r, results='asis', echo=FALSE, message=FALSE}",
    "d <- data.frame(x=c('ok','unknown'))",
    "stopifnot(identical(lv(d), d))",
    "```"
  ), quiet = TRUE)
  tables <- gregexpr("<table ", markdown, fixed = TRUE)[[1L]]
  expect_length(tables, 2L)
  expect_false(grepl("## <div", markdown, fixed = TRUE))
  expect_false(grepl("# A tibble", markdown, fixed = TRUE))

  for (call in c("lv(d, count=c(g,x))", "lv(d, x, group=g)")) {
    document <- knitr::knit(text = c(
      "```{r, results='asis', echo=FALSE, message=FALSE}",
      "d <- data.frame(g=c('A','A','B','B'),x=c('a','b','a','b'))",
      call, "```"
    ), quiet = TRUE)
    expect_true(grepl("<table ", document, fixed = TRUE))
    expect_false(grepl("# A tibble", document, fixed = TRUE))
  }

  knitr::opts_knit$set(rmarkdown.pandoc.to = "latex")
  latex <- knitr::knit(text = c(
    "```{r, results='asis', echo=FALSE, message=FALSE}",
    "lv(data.frame(x=c('ok','unknown')))",
    "```"
  ), quiet = TRUE)
  expect_true(grepl("\\begin{table}", latex, fixed = TRUE))
  expect_false(grepl("<table", latex, fixed = TRUE))
})

test_that("knitted reports carry no per-variable headings without listings", {
  data <- data.frame(a = c("x", "y", "x"), b = 1:3)
  withr::local_options(knitr.in.progress = TRUE)
  testthat::local_mocked_bindings(.lv_print_report = function(x) invisible(x),
                                  .package = "UtilsR")
  utils::capture.output(expect_no_message(lv(data), message = "summary for"))
})

test_that("suggested filters escape column names and character values", {
  values <- c('a"b', "c\\d", "line\nbreak", "", "a'b")
  for (column in c("a b", "a`b")) {
    data <- stats::setNames(data.frame(values), column)
    result <- capture_lv(lv(data))
    summary <- Filter(function(x) "n_special" %in% names(x), result$tables)[[1L]]
    expression <- parse(text = as.character(summary$unique))[[1L]]
    expect_identical(expression[[1L]], quote(get_flt))
    expect_identical(expression[[2L]][[2L]], as.name(column))
    expect_identical(eval(expression[[2L]][[3L]]), sort(values, method = "radix"))
    expect_true(all(eval(expression[[2L]], envir = data)))
    expect_identical(result$value$value, data)
  }
})

test_that("blank cross-tabulation categories remain distinct and renderable", {
  data <- data.frame(g = c("A", "A", "B"), x = c("", "", "(blank)"))
  result <- capture_lv(lv(data, count = c(g, x)))
  wide <- result$tables[[1L]]
  expect_identical(names(wide), c("g", "(blank)", "(blank)_1", "Total"))
  expect_identical(wide[["(blank)"]], c("2 (100.0%)", "0", "2 (66.7%)"))
  expect_identical(wide[["(blank)_1"]], c("0", "1 (100.0%)", "1 (33.3%)"))
  expect_identical(wide[["Total"]], c("2", "1", "3"))
  expect_identical(result$value$value, data)
})

test_that("date-time columns with more than ten values are summarized", {
  data <- data.frame(date = as.Date("2020-01-01") + 0:10,
                     time = as.POSIXct("2020-01-01", tz = "UTC") + 0:10 * 3600)
  result <- capture_lv(lv(data))
  summary <- Filter(function(x) "n_special" %in% names(x), result$tables)[[1L]]
  expect_identical(summary$vars, c("date", "time"))
  expect_equal(summary$n_unique, c(11, 11))
  expect_match(as.character(summary$unique[1L]), "2020-01-01", fixed = TRUE)
  expect_identical(result$value$value, data)
})

test_that("entirely missing character columns are summarized in every mode", {
  data <- data.frame(g = c("A", "A", "B", "B"), x = 1:4,
                     empty = rep(NA_character_, 4))
  default <- capture_lv(lv(data))
  summary <- Filter(function(x) "n_special" %in% names(x), default$tables)[[1L]]
  expect_equal(summary$n_na[summary$vars == "empty"], 4)
  expect_identical(default$value$value, data)
  grouped <- capture_lv(lv(data, x, empty, group = g))
  expect_true(any(vapply(grouped$tables, function(x) {
    "label" %in% names(x) && any(grepl("empty", x$label))
  }, logical(1))))
  expect_identical(grouped$value$value, data)
})

# Reports handed to knitr, including the styled frequency table.
capture_reports <- function(expr) {
  reports <- list()
  withr::local_options(knitr.in.progress = TRUE)
  testthat::local_mocked_bindings(
    .lv_print_report = function(x) {
      reports[[length(reports) + 1L]] <<- x
      invisible(x)
    },
    .package = "UtilsR"
  )
  utils::capture.output(suppressMessages(expr))
  reports
}

test_that("explicit factor NA levels stay distinct from missing groups", {
  missing_label <- "\u7f3a\u5931"
  for (classes in list("factor", c("ordered", "factor"))) {
    data <- data.frame(value = c("usual", "explicit", "missing", "literal",
                                 "literal_missing", "suffix", "usual"))
    data$group <- structure(c(1L, 2L, NA_integer_, 3L, 4L, 5L, 1L),
      levels = c("x", NA_character_, "<NA>", missing_label, "<NA>_1"),
      class = classes)
    before <- data
    reports <- capture_reports(lv(data, value, group = group))
    header <- reports[[1L]]$table_styling$header
    groups <- header[grepl("^stat_[1-9]", header$column), ]
    expect_identical(groups$modify_stat_level,
      c("x", "<NA>_2", "<NA>", missing_label, "<NA>_1",
        paste0(missing_label, "_1")))
    expect_equal(groups$modify_stat_n, c(2, 1, 1, 1, 1, 1))
    body <- reports[[1L]]$table_body
    expect_identical(body$stat_2[body$label == "explicit"], "1 (100%)")
    expect_identical(body$stat_6[body$label == "missing"], "1 (100%)")
    expect_identical(data, before)

    without_missing <- data[-3L, , drop = FALSE]
    reports <- capture_reports(lv(without_missing, value, group = group))
    header <- reports[[1L]]$table_styling$header
    groups <- header[grepl("^stat_[1-9]", header$column), ]
    expect_equal(sum(groups$modify_stat_n), 6)
    expect_equal(groups$modify_stat_n[groups$modify_stat_level == "<NA>_2"], 1)
  }
})

test_that("explicit factor NA levels remain distinct in summaries and filters", {
  data <- data.frame(group = structure(c(1L, 2L, NA_integer_, 1L),
    levels = c("x", NA_character_), class = "factor"))
  before <- data
  reports <- capture_reports(lv(data, group))
  summary <- reports[[1L]][["_data"]]
  expect_equal(summary$n_unique, 2)
  expect_equal(summary$n_na, 1)
  expr <- parse(text = as.character(summary$unique))[[1L]]
  expect_identical(eval(expr[[2L]], envir = data), c(TRUE, TRUE, FALSE, TRUE))
  body <- reports[[2L]][["_data"]]
  expect_true(any(body$label == "<NA>" & body$row_type == "level", na.rm = TRUE))
  expect_true(any(body$row_type == "missing"))
  expect_identical(data, before)
})

test_that("cross-tabulations separate explicit factor NA levels and missing values", {
  missing_label <- "\u7f3a\u5931"
  data <- data.frame(value = c("usual", "explicit", "missing", "literal",
                               "literal_missing", "suffix", "usual"))
  data$group <- structure(c(1L, 2L, NA_integer_, 3L, 4L, 5L, 1L),
    levels = c("x", NA_character_, "<NA>", missing_label, "<NA>_1"),
    class = "factor")
  before <- data

  one <- capture_reports(lv(data, count = group))[[1L]][["_data"]]
  expect_equal(one$n[as.character(one$group) == "<NA>_2"], 1)
  expect_equal(one$n[as.character(one$group) == paste0(missing_label, "_1")], 1)

  wide <- capture_reports(lv(data, count = c(value, group)))[[1L]][["_data"]]
  expect_identical(wide[["<NA>_2"]][wide$value == "explicit"], "1 (100.0%)")
  expect_identical(wide[[paste0(missing_label, "_1")]][wide$value == "missing"],
                   "1 (100.0%)")
  reverse <- capture_reports(lv(data, count = c(group, value)))[[1L]][["_data"]]
  expect_identical(reverse$explicit[reverse$group == "<NA>_2"], "1 (100.0%)")
  expect_identical(reverse$missing[reverse$group == paste0(missing_label, "_1")],
                   "1 (100.0%)")
  expect_identical(data, before)
})

test_that("explicit factor NA levels preserve grouped input objects", {
  data <- data.frame(value = c("usual", "level", "missing", "usual"))
  data$group <- structure(c(1L, 2L, NA_integer_, 1L),
                          levels = c("x", NA_character_), class = "factor")
  inputs <- list(dplyr::group_by(data, value), dplyr::rowwise(data))
  if (requireNamespace("data.table", quietly = TRUE)) {
    inputs[[3L]] <- data.table::as.data.table(data)
  }
  for (input in inputs) {
    before <- if (inherits(input, "data.table")) data.table::copy(input) else input
    report <- capture_reports(lv(input, value, group = group))[[1L]]
    header <- report$table_styling$header
    groups <- header[grepl("^stat_[1-9]", header$column), ]
    expect_equal(groups$modify_stat_n, c(2, 1, 1))
    wide <- capture_reports(lv(input, count = c(value, group)))[[1L]][["_data"]]
    expect_identical(wide[["<NA>"]][wide$value == "level"], "1 (100.0%)")
    expect_identical(wide[["\u7f3a\u5931"]][wide$value == "missing"], "1 (100.0%)")
    expect_identical(input, before)
  }
})

test_that("a sole explicit NA level produces a usable filter", {
  data <- data.frame(group = structure(c(1L, NA_integer_, 1L),
    levels = NA_character_, class = "factor"))
  summary <- capture_reports(lv(data))[[1L]][["_data"]]
  expect_equal(summary$n_unique, 1)
  expect_equal(summary$n_na, 1)
  expr <- parse(text = as.character(summary$unique))[[1L]]
  expect_identical(eval(expr[[2L]], envir = data), c(TRUE, FALSE, TRUE))
})

filled_labels <- function(gt_tbl, color) {
  styles <- gt_tbl[["_styles"]]
  fill <- vapply(styles$styles, function(s) {
    colors <- unlist(lapply(s, function(x) x$color))
    if (length(colors)) colors[[1L]] else NA_character_
  }, character(1))
  rows <- styles$rownum[styles$colname == "label" & fill %in% color]
  as.character(gt_tbl[["_data"]]$label[sort(unique(rows))])
}

test_that("explicit factor NA levels do not acquire special-value highlighting", {
  data <- data.frame(group = structure(c(1L, 2L, 3L, NA_integer_),
    levels = c("x", NA_character_, "<NA>"), class = "factor"))
  reports <- capture_reports(lv(data))
  expect_equal(reports[[1L]][["_data"]]$n_special, 1)
  expect_identical(filled_labels(reports[[2L]], "#BBDEFB"), "<NA>")
})

test_that("special-value highlights follow the special-value counts", {
  data <- data.frame(
    v = c("Blanket", "Unknownness", "n/a", "Missing", "Not stated", "ok"),
    unknown_flag = c(1, 1, 2, 2, 3, 3)
  )
  reports <- capture_reports(lv(data))
  summary <- reports[[1L]][["_data"]]
  expect_equal(summary$n_special, c(3, 0))
  highlighted <- filled_labels(reports[[2L]], "#BBDEFB")
  expect_setequal(highlighted, c("n/a", "Missing", "Not stated"))
})

test_that("count shades mean one thing each and are named in a legend", {
  data <- data.frame(v = c(rep("a", 88), rep("b", 3), rep("c", 7), "Unknown", NA))
  styled <- capture_reports(lv(data))[[2L]]
  expect_identical(filled_labels(styled, "#FFCDD2"), "缺失")
  expect_identical(filled_labels(styled, "#BBDEFB"), "Unknown")
  styles <- styled[["_styles"]]
  fill <- vapply(styles$styles, function(s) {
    s[["cell_fill"]][["color"]] %||% NA_character_
  }, character(1))
  body <- styled[["_data"]]
  shaded <- function(color) {
    as.character(body$label[styles$rownum[styles$colname == "stat_0" & fill %in% color]])
  }
  expect_setequal(shaded("#FFB74D"), c("b", "Unknown"))
  expect_identical(shaded("#FFE0B2"), "c")
  # the missing row's share is not a category's
  missing_row <- which(body$row_type == "missing")
  expect_false(any(styles$rownum == missing_row & styles$colname == "stat_0" &
                     !is.na(fill)))
  note <- paste(unlist(styled[["_source_notes"]]), collapse = " ")
  expect_match(note, "shares 1-5% orange, 5-10% light orange", fixed = TRUE)
  expect_match(note, "missing rows red, Unknown/Blank/N/A values blue", fixed = TRUE)
  expect_false(grepl("below 1%", note, fixed = TRUE))
})

test_that("columns with more than 100 categories stay out of summary tables", {
  data <- data.frame(id = sprintf("P%03d", 1:150), x = rep(1:3, 50),
                     g = rep(c("A", "B"), 75),
                     f = factor(rep("a", 150), levels = as.character(1:101)))
  reports <- capture_reports(lv(data))
  expect_identical(reports[[1L]][["_data"]]$vars, c("id", "x", "g", "f"))
  expect_equal(reports[[1L]][["_data"]]$n_unique[1L], 150)
  expect_identical(unique(reports[[2L]][["_data"]]$variable), c("x", "g"))
  utils::capture.output(
    expect_message(lv(data), "more than 100 categories")
  )

  grouped <- capture_reports(lv(data, id, x, f, group = g))
  expect_identical(unique(grouped[[1L]]$table_body$variable), "x")
  only_id <- capture_reports(lv(data, id, group = g))
  expect_length(only_id, 0L)
  expect_length(capture_reports(lv(data, id)), 1L)
})

test_that("vectors and matrices are inspected; column names still select", {
  summary_of <- function(result) {
    Filter(function(x) "n_special" %in% names(x), result$tables)[[1L]]
  }
  data <- data.frame(a = 1:5, b = letters[1:5], c = 6:10)
  rlang::local_bindings(data = data, .env = globalenv())

  numbers <- capture_lv(lv(1:2))
  expect_equal(summary_of(numbers)$n_unique, 2)
  expect_false(any(c("a", "b") %in% summary_of(numbers)$vars))
  expect_identical(numbers$value$value, 1:2)
  expect_false(numbers$value$visible)
  letters_in <- capture_lv(lv(c("x", "y", "x")))
  expect_equal(summary_of(letters_in)$n_unique, 2)
  matrix_in <- as.matrix(data.frame(p = 1:3, q = 4:6))
  matrix_out <- capture_lv(lv(matrix_in))
  expect_identical(summary_of(matrix_out)$vars, c("p", "q"))
  expect_identical(matrix_out$value$value, matrix_in)

  expect_identical(summary_of(capture_lv(lv("b")))$vars, "b")
  columns <- c("a", "b")
  expect_identical(summary_of(capture_lv(lv(columns)))$vars, c("a", "b"))
  a <- 99
  by_name <- summary_of(capture_lv(lv(a)))
  expect_identical(by_name$vars, "a")
  expect_equal(by_name$n_unique, 5)
})

test_that("caller vectors select columns without tidyselect deprecation warnings", {
  withr::local_options(lifecycle_verbosity = "warning")
  summary_of <- function(result) {
    Filter(function(x) "n_special" %in% names(x), result$tables)[[1L]]
  }
  data <- data.frame(a = 1:5, b = letters[1:5], c = 6:10)
  rlang::local_bindings(data = data, .env = globalenv())
  vars <- c("a", "b")
  idx <- 3L
  expect_no_warning(selected <- capture_lv(lv(data, vars)))
  expect_identical(summary_of(selected)$vars, c("a", "b"))
  expect_no_warning(combined <- capture_lv(lv(data, c(idx, vars))))
  expect_identical(summary_of(combined)$vars, c("c", "a", "b"))
  expect_no_warning(dropped <- capture_lv(lv(data, -vars)))
  expect_identical(summary_of(dropped)$vars, "c")
  expect_no_warning(renamed <- capture_lv(lv(data, first = idx)))
  expect_identical(summary_of(renamed)$vars, "first")
  expect_no_warning(shortcut <- capture_lv(lv(vars)))
  expect_identical(summary_of(shortcut)$vars, c("a", "b"))
  # Column names still win over caller objects of the same name.
  a <- "c"
  expect_identical(summary_of(capture_lv(lv(data, a)))$vars, "a")
})

test_that("without default data, vectors are inspected and typos are named", {
  rlang::local_bindings(data = 1, data_all = 1, .env = globalenv())
  result <- capture_lv(lv(mtcars$cyl))
  summary <- Filter(function(x) "n_special" %in% names(x), result$tables)[[1L]]
  expect_equal(summary$n_unique, 3)
  expect_error(capture_lv(lv(not_an_object)), "not_an_object")
})

test_that("missing group values form their own group in the grouped table", {
  data <- data.frame(g = c("A", "A", "B", NA, NA, NA), x = 1:6)
  reports <- capture_reports(lv(data, x, group = g))
  header <- reports[[1L]]$table_styling$header
  labels <- header$label[grepl("^stat_", header$column)]
  expect_length(labels, 4L)
  expect_true(any(grepl("Overall", labels) & grepl("N = 6", labels)))
  expect_true(any(grepl("\u7f3a\u5931", labels) & grepl("N = 3", labels)))

  factor_data <- data.frame(g = factor(c("B", NA, "A"), levels = c("B", "A")),
                            x = 1:3)
  reports <- capture_reports(lv(factor_data, x, group = g))
  header <- reports[[1L]]$table_styling$header
  labels <- header$label[grepl("^stat_[1-9]", header$column)]
  expect_true(all(mapply(grepl, c("**B**", "**A**", "\u7f3a\u5931"), labels, fixed = TRUE)))
  expect_identical(factor_data$g, factor(c("B", NA, "A"), levels = c("B", "A")))
})

test_that("missing groups stay separate from a literal missing label", {
  missing_label <- "\u7f3a\u5931"
  data <- data.frame(g = c(missing_label, missing_label, NA, "A"),
                     x = c("known", "known", "unrecorded", "known"))
  before <- data
  reports <- capture_reports(value <- withVisible(lv(data, x, group = g)))
  header <- reports[[1L]]$table_styling$header
  groups <- header[grepl("^stat_[1-9]", header$column), ]
  expect_identical(groups$modify_stat_level,
                   c("A", missing_label, paste0(missing_label, "_1")))
  expect_equal(groups$modify_stat_n, c(1, 2, 1))
  body <- reports[[1L]]$table_body
  expect_identical(unname(unlist(body[body$label == "unrecorded", groups$column])),
                   c("0 (0%)", "0 (0%)", "1 (100%)"))
  expect_identical(value$value, before)
  expect_identical(value$visible, FALSE)
  expect_identical(data, before)
})

test_that("missing-group labels avoid occupied suffixes and unused factor levels", {
  missing_label <- "\u7f3a\u5931"
  group_levels <- c("B", paste0(missing_label, "_1"), missing_label,
                    paste0(missing_label, "_2"), "A")
  for (make_factor in list(factor, ordered)) {
    data <- data.frame(
      g = make_factor(c("B", missing_label, NA, "A", NA), levels = group_levels),
      x = c("known", "known", "unrecorded", "known", "unrecorded")
    )
    before <- data
    reports <- capture_reports(lv(data, x, group = g))
    header <- reports[[1L]]$table_styling$header
    groups <- header[grepl("^stat_[1-9]", header$column), ]
    observed <- groups$modify_stat_n > 0
    expect_identical(groups$modify_stat_level[observed],
                     c("B", missing_label, "A", paste0(missing_label, "_3")))
    expect_equal(groups$modify_stat_n[observed], c(1, 1, 1, 2))
    expect_equal(sum(groups$modify_stat_n), nrow(data))
    missing_column <- groups$column[groups$modify_stat_level == paste0(missing_label, "_3")]
    body <- reports[[1L]]$table_body
    expect_identical(unname(unlist(body[body$label == "unrecorded", missing_column])),
                     "2 (100%)")
    expect_identical(data, before)
  }
})

test_that("the grouped table names its grouping and size", {
  data <- data.frame(g = rep(c("A", "B"), 600), x = seq_len(1200))
  grouped <- capture_reports(lv(data, x, group = g))
  expect_identical(as.character(grouped[[1L]]$table_styling$caption),
                   "**Variable summary by g** (n = 1,200)")
})

test_that("two-way counts give one table of counts with row shares", {
  data <- data.frame(a = c("x", "x", "y", NA), b = c("u", "v", "u", "u"))
  reports <- capture_reports(lv(data, count = c(a, b)))
  expect_length(reports, 1L)
  tab <- reports[[1L]][["_data"]]
  expect_identical(tab$a, c("x", "y", NA, "Total"))
  expect_identical(tab$u, c("1 (50.0%)", "1 (100.0%)", "1 (100.0%)", "3 (75.0%)"))
  expect_identical(tab$v, c("1 (50.0%)", "0", "0", "1 (25.0%)"))
  expect_identical(tab$Total, c("2", "1", "1", "4"))
  expect_identical(reports[[1L]][["_spanners"]]$spanner_label[[1L]], "b")
})

test_that("missing rows give their share of the rows", {
  data <- data.frame(g = c("A", "A", "B", "B", "B"), x = c(1, NA, NA, 4, 5))
  default <- capture_reports(lv(data, x))
  body <- default[[2L]][["_data"]]
  expect_identical(body$stat_0[body$row_type == "missing"], "2 (40%)")
  grouped <- capture_reports(lv(data, x, group = g))
  shown <- gtsummary::as_tibble(grouped[[1L]], col_labels = FALSE)
  expect_identical(shown$stat_0[shown$label == "\u7f3a\u5931"], "2 (40%)")
})

test_that("console reports render each default table once", {
  data <- data.frame(x = c("a", "b", "a"), y = 1:3)
  withr::local_options(rlang_interactive = TRUE)
  output <- utils::capture.output(suppressMessages(lv(data)))
  tables <- gregexpr("<table", paste(output, collapse = "\n"), fixed = TRUE)[[1L]]
  expect_length(tables, 2L)
  expect_false(any(grepl("# A tibble", output, fixed = TRUE)))
})

test_that("HTML tables are not printed as source outside interactive sessions", {
  data <- data.frame(g = c("A", "A", "B"), x = c("a", "b", "a"), y = 1:3)
  withr::local_options(rlang_interactive = FALSE)
  for (call in list(quote(lv(data)), quote(lv(data, y, group = g)),
                    quote(lv(data, count = c(g, x))))) {
    expect_message(output <- utils::capture.output(eval(call)), "interactive")
    expect_false(any(grepl("<table", output, fixed = TRUE)))
  }
})

test_that("suggested filters keep literals runnable and count observed levels", {
  data <- data.frame(num = c(1:12, 0.5), int = rep(1:2, length.out = 13),
                     flag = rep(c(TRUE, FALSE), length.out = 13),
                     f = factor(rep("a", 13), levels = c("a", "b", "c")),
                     float = rep(c(0.1 + 0.2, 1), length.out = 13))
  reports <- capture_reports(lv(data))
  summary <- reports[[1L]][["_data"]]
  filters <- stats::setNames(as.character(summary$unique), summary$vars)
  expect_identical(filters[["num"]],
                   "get_flt(num %in% c(0.5, 1, 2, 3, 4, 5, 6, 7))  # +5 more")
  expect_identical(filters[["int"]], "get_flt(int %in% c(1, 2))")
  expect_identical(filters[["flag"]], "get_flt(flag %in% c(FALSE, TRUE))")
  expect_identical(filters[["f"]], 'get_flt(f %in% c("a"))')
  expect_equal(summary$n_unique, c(13, 2, 2, 1, 2))
  for (v in c("int", "flag", "f", "float")) {
    call <- parse(text = filters[[v]])[[1L]]
    expect_true(all(eval(call[[2L]], envir = data)))
  }
  labels <- as.character(reports[[2L]][["_data"]]$label)
  expect_true("f (factor, 1)" %in% labels)
})

test_that("suggested filters print as plain, sorted lines", {
  data <- data.frame(s = c("b", "c", "a", "b"), n = c(3, 1, 2, 3))
  out <- cli::ansi_strip(utils::capture.output(suppressMessages(lv(data))))
  expect_true('get_flt(s %in% c("a", "b", "c"))' %in% out)
  expect_true("get_flt(n %in% c(1, 2, 3))" %in% out)
  expect_false(any(grepl("[1] get_flt", out, fixed = TRUE)))
})

test_that("suggested filters print on a light ground where the console shows colour", {
  data <- data.frame(s = c("b", "a"))
  filter <- 'get_flt(s %in% c("a", "b"))'
  withr::local_options(cli.num_colors = 256)
  out <- utils::capture.output(suppressMessages(lv(data)))
  line <- out[cli::ansi_strip(out) == filter]
  expect_length(line, 1L)
  expect_true(cli::ansi_has_any(line))
  withr::local_options(cli.num_colors = 1)
  expect_true(filter %in% utils::capture.output(suppressMessages(lv(data))))
})

test_that("count warns that it ignores selections and group", {
  data <- data.frame(g = c("A", "A", "B"), x = c("p", "q", "p"), y = 1:3)
  for (call in list(quote(lv(data, y, count = c(g, x))),
                    quote(lv(data, count = g, group = x)),
                    quote(lv(data, pattern = "^y$", count = g)))) {
    expect_warning(capture_lv(eval(call)), "count")
  }
  expect_no_warning(capture_lv(lv(data, count = c(g, x))))
})

test_that("time spans are summarized and list columns stay out of tables", {
  data <- data.frame(g = rep(c("A", "B"), length.out = 5), x = 1:5,
                     span = as.difftime(c(1:4, NA), units = "days"))
  data$items <- list(1, 2:3, "a", NULL, 4)
  reports <- capture_reports(lv(data))
  expect_identical(reports[[1L]][["_data"]]$vars, c("g", "x", "span", "items"))
  expect_identical(unique(reports[[2L]][["_data"]]$variable), c("g", "x", "span"))
  utils::capture.output(expect_message(lv(data), "list column"))
  grouped <- capture_reports(lv(data, x, span, items, group = g))
  expect_identical(unique(grouped[[1L]]$table_body$variable), c("x", "span"))
})

test_that("POSIXlt columns are summarized rather than skipped as lists", {
  data <- data.frame(g = c("A", "B", "A"))
  data$when <- as.POSIXlt(c("2020-01-01", "2020-02-01", NA), tz = "UTC")
  utils::capture.output(expect_no_message(lv(data), message = "list column"))
  reports <- capture_reports(lv(data))
  expect_true("when" %in% reports[[2L]][["_data"]]$variable)
  grouped <- capture_reports(lv(data, when, group = g))
  expect_identical(unique(grouped[[1L]]$table_body$variable), "when")
})

test_that("group variables with more than 100 values are rejected", {
  data <- data.frame(id = sprintf("P%03d", 1:150), x = rnorm(150),
                     age = rep(20:79, length.out = 150))
  expect_error(capture_lv(lv(data, x, group = id)), "150 distinct values")
  data$f <- factor(rep("a", 150), levels = as.character(1:101))
  expect_error(capture_lv(lv(data, x, group = f)), "101")
  expect_no_error(capture_lv(lv(data, x, group = age)))
})

test_that("two-way counts with more than 100 categories skip the wide tables", {
  data <- data.frame(id = sprintf("P%03d", 1:150), g = rep(c("A", "B"), 75))
  for (vars in list(c("g", "id"), c("id", "g"))) {
    result <- capture_lv(lv(data, count = vars))
    expect_length(result$tables, 0L)
    expect_true(any(grepl("0.7%", result$output, fixed = TRUE)))
    utils::capture.output(expect_message(lv(data, count = vars), "more than 100"))
  }
})

test_that("empty categories display as (blank) in every table", {
  data <- data.frame(x = c("", "a", "a", ""), g = c("A", "B", "", "A"),
                     f = factor(c("", "u", "u", "u")))
  default <- capture_reports(lv(data))
  labels <- as.character(default[[2L]][["_data"]]$label)
  expect_equal(sum(labels == "(blank)"), 3)
  expect_equal(default[[1L]][["_data"]]$n_special, c(2, 1, 1))
  grouped <- capture_reports(lv(data, x, group = g))
  body <- grouped[[1L]]$table_body
  expect_true("(blank)" %in% body$label)
  header <- grouped[[1L]]$table_styling$header
  expect_true(any(grepl("(blank)", header$label, fixed = TRUE)))
  counted <- capture_reports(lv(data, count = c(x, g)))
  expect_true("(blank)" %in% counted[[1L]][["_data"]]$x)

  # A genuine "(blank)" value keeps both categories apart.
  clash <- data.frame(x = c("", "(blank)", "(blank)"))
  reports <- capture_reports(lv(clash))
  body <- reports[[2L]][["_data"]]
  expect_setequal(as.character(body$label[body$row_type == "level"]),
                  c("", "(blank)"))
})

test_that("Seurat cluster statistics leave out the sample identity", {
  skip_if_not_installed("SeuratObject")
  counts <- matrix(rep(1:5, 8), nrow = 5,
                   dimnames = list(paste0("f", 1:5), paste0("c", 1:8)))
  object <- SeuratObject::CreateSeuratObject(Matrix::Matrix(counts, sparse = TRUE))
  object[["seurat_clusters"]] <- factor(rep(0:1, 4))
  object[["score"]] <- seq_len(8)
  # the cell statistics print to stdout at the console
  out <- cli::ansi_strip(utils::capture.output(suppressMessages(lv(object, score))))
  clusters <- grep("clusters", out, value = TRUE)
  expect_true(any(grepl("seurat_clusters", clusters)))
  expect_false(any(grepl("orig.ident", clusters)))
})

test_that("the summary subtitle counts variables with missing or special values", {
  data <- data.frame(x = c(1, NA, NA), y = c("unknown", "a", "b"), z = 1:3)
  reports <- capture_reports(lv(data))
  subtitle <- as.character(reports[[1L]][["_heading"]]$subtitle)
  expect_match(subtitle, "*1* with missing values", fixed = TRUE)
  expect_match(subtitle, "*1* with Unknown/Blank/N/A", fixed = TRUE)
})

test_that("counts take thousands separators and shares one decimal", {
  data <- data.frame(g = rep(c("A", "B"), c(1200, 300)))
  single <- capture_lv(lv(data, count = g))
  text <- paste(cli::ansi_strip(single$output), collapse = "\n")
  for (shown in c("1,200", "80.0%", "20.0%")) expect_match(text, shown, fixed = TRUE)
  reports <- capture_reports(lv(data))
  expect_match(as.character(reports[[1L]][["_heading"]]$subtitle),
               "*1,500* observations", fixed = TRUE)
})

test_that("the variable summary gives shares, shades counts and shortens calls", {
  data <- data.frame(x = c(1, NA, NA, 4), y = c("unknown", "a", "b", "c"),
                     z = strrep("abcdefghij", 1:4))
  summary <- capture_reports(lv(data))[[1L]]
  expect_equal(summary[["_data"]]$n_na, c(2, 0, 0))
  html <- as.character(gt::as_raw_html(summary, inline_css = FALSE))
  for (shown in c("2 (50.0%)", "1 (25.0%)", "\u2026")) expect_match(html, shown, fixed = TRUE)
  styles <- summary[["_styles"]]
  fill <- vapply(styles$styles, function(s) {
    s[["cell_fill"]][["color"]] %||% NA_character_
  }, character(1))
  shaded <- function(column, color) {
    summary[["_data"]]$vars[styles$rownum[styles$colname == column & fill %in% color]]
  }
  expect_identical(shaded("n_na", "#FFCDD2"), "x")
  expect_identical(shaded("n_special", "#BBDEFB"), "y")
  expect_match(paste(unlist(summary[["_source_notes"]]), collapse = " "),
               "counts shaded: missing red, Unknown/Blank/N/A blue", fixed = TRUE)
  out <- sub(" +$", "", cli::ansi_strip(utils::capture.output(suppressMessages(lv(data)))))
  at <- grep("Variable summary (3 variables)", out, fixed = TRUE)
  expect_match(out[at + 3L], "^  x +numeric +2 +2 \\(50\\.0%\\) +0$")
})

test_that("missing default data errors name the global data frames", {
  rlang::local_bindings(data = 1, data_all = 1, lv_candidate = mtcars,
                        .env = globalenv())
  expect_error(capture_lv(lv()), "lv_candidate")
  direct <- tryCatch(capture_lv(lv()), error = conditionMessage)
  expect_false(grepl("Cannot evaluate", direct))
  expect_error(capture_lv(lv(not_an_object)), "not_an_object")
  expect_error(capture_lv(lv(not_an_object)), "lv_candidate")
  rlang::local_bindings(`odd{name}` = mtcars, .env = globalenv())
  expect_error(capture_lv(lv()), "odd{name}", fixed = TRUE)
})

test_that("the variable summary tints rows by variable type", {
  data <- data.frame(chr = c("a", "b", "a"), num = c(1.5, 2, 3), int = 1:3,
                     fac = factor(c("x", "y", "x")),
                     ord = factor(c("lo", "hi", "lo"), c("lo", "hi"), ordered = TRUE),
                     flag = c(TRUE, FALSE, TRUE))
  summary <- capture_reports(lv(data))[[1L]]
  styles <- summary[["_styles"]]
  fill <- vapply(styles$styles, function(s) {
    color <- s[["cell_fill"]][["color"]]
    if (is.null(color)) NA_character_ else color
  }, character(1))
  filled <- unique(data.frame(var = summary[["_data"]]$vars[styles$rownum],
                              col = styles$colname, fill = fill)[!is.na(fill), ])
  expect_setequal(filled$fill[filled$var == "chr"], "#FDF0E6")
  expect_setequal(filled$fill[filled$var %in% c("num", "int")], "#E9F2FB")
  expect_setequal(filled$fill[filled$var %in% c("fac", "ord")], "#EAF5E4")
  columns <- c("vars", "class", "n_unique", "n_na", "n_special", "unique")
  for (v in c("chr", "num", "int", "fac", "ord")) {
    expect_setequal(filled$col[filled$var == v], columns)
  }
  expect_false("flag" %in% filled$var)
})

test_that("lv() prints its headings with the tables at the console, as messages when knitting", {
  data <- data.frame(a = c("x", "y", "x"), b = c("u", "u", "v"))
  cross <- cli::ansi_strip(utils::capture.output(suppressMessages(
    lv(data, count = c("a", "b")))))
  expect_true(any(grepl("Cross-tabulation: a \u00d7 b", cross, fixed = TRUE)))
  expect_true(any(grepl("Variables  a, b", cross, fixed = TRUE)))
  expect_false(any(grepl("Row Percentages", cross, fixed = TRUE)))
  expect_true(any(grepl("Cells give n (row %)", cross, fixed = TRUE)))
  grouped <- cli::ansi_strip(utils::capture.output(suppressMessages(
    lv(data, a, group = "b"))))
  expect_true(any(grepl("Variable Summary by b", grouped, fixed = TRUE)))
  expect_true(any(grepl("Groups  2", grouped, fixed = TRUE)))
  expect_false(any(grepl("summary for", utils::capture.output(suppressMessages(lv(data))),
                         fixed = TRUE)))

  withr::local_options(knitr.in.progress = TRUE)
  expect_message(utils::capture.output(lv(data, count = c("a", "b"))), "Cross-tabulation")
})

test_that("each variable lists its counts, shares and filter in one block", {
  data <- data.frame(
    stage = factor(c("I", "II", "II", NA, "Unknown"), levels = c("I", "II", "Unknown")),
    id = sprintf("P%02d", 1:5)
  )
  many <- data.frame(id = sprintf("P%02d", 1:20))
  out <- sub(" +$", "", cli::ansi_strip(utils::capture.output(suppressMessages(lv(data)))))
  head <- grep("stage (factor)", out, fixed = TRUE)
  expect_length(head, 1L)
  expect_match(out[head], "3 levels \u00b7 NA 1 \\(20\\.0%\\) \u00b7 special 1 \\(20\\.0%\\)")
  expect_match(out[head + 1L], "^  stage +n +pct +cum$")
  expect_identical(out[head + 3:6], c("  I        1  20.0%  20.0%",
                                      "  II       2  40.0%  60.0%",
                                      "  Unknown  1  20.0%  80.0%",
                                      "  <NA>     1  20.0%"))
  expect_identical(out[head + 7L], 'get_flt(stage %in% c("I", "II", "Unknown"))')
  expect_identical(out[head + 8L], "")
  ids <- sub(" +$", "", cli::ansi_strip(utils::capture.output(suppressMessages(lv(many)))))
  expect_true("  (6 others)  6  30.0%  100.0%" %in% ids)
})

test_that("the console report opens with a summary of the data set", {
  data <- data.frame(x = c(1, NA, 3), y = c("unknown", "a", "b"),
                     z = factor(c("p", "q", "p")))
  out <- sub(" +$", "", cli::ansi_strip(utils::capture.output(suppressMessages(lv(data)))))
  expect_identical(out[1L], "<lv> 3 rows · 3 variables")
  expect_match(out[2L], "^  Types +1 character, 1 factor, 1 numeric$")
  expect_match(out[3L], "^  Missing values +x$")
  expect_match(out[4L], "^  Unknown/Blank/N/A +y$")
  expect_identical(out[5L], "")
  clean <- sub(" +$", "", cli::ansi_strip(utils::capture.output(suppressMessages(
    lv(data.frame(a = 1:3))))))
  expect_identical(clean[1L], "<lv> 3 rows · 1 variable")
  expect_match(clean[3L], "^  Missing values +none$")
})

test_that("frequency tables give times in full and spans unpadded", {
  data <- data.frame(span = as.difftime(c(1, 10, 10), units = "hours"))
  data$when <- as.POSIXct("2020-01-01", tz = "UTC") + c(0, 3600, 3600)
  out <- sub(" +$", "", cli::ansi_strip(utils::capture.output(suppressMessages(lv(data)))))
  expect_true(any(startsWith(out, "  1 hours ")))
  expect_true(any(startsWith(out, "  2020-01-01 00:00:00 ")))
  at <- grep("Variable distributions", out, fixed = TRUE)
  expect_identical(out[at - 1L], "")
})

test_that("numeric variables with many values list their distribution", {
  data <- data.frame(age = c(seq(10, 110, by = 10), NA), dss = c(0, 1, NA, rep(1, 9)))
  out <- sub(" +$", "", cli::ansi_strip(utils::capture.output(suppressMessages(lv(data)))))
  head <- grep("age (numeric)", out, fixed = TRUE)
  expect_match(out[head], "11 values · NA 1 \\(8\\.3%\\)")
  expect_match(out[head + 1L], "^  Distribution  ")
  expect_identical(out[head + 2:4], c("  Range            10 to 110",
                                      "  Median [Q1, Q3]  60 [35, 85]",
                                      "  Mean (SD)        60 (33.2)"))
  expect_match(out[head + 5L], "^get_flt\\(age %in% c\\(10, 20, ")
  # a code with few values keeps its frequency table
  dss <- grep("dss (numeric)", out, fixed = TRUE)
  expect_match(out[dss + 1L], "^  dss +n +pct +cum$")
})

test_that("the console overview gives one distribution line per variable", {
  data <- data.frame(age = c(40, 50, 60), sex = c("M", "F", "M"))
  out <- cli::ansi_strip(utils::capture.output(suppressMessages(lv(data))))
  expect_false(any(grepl("**Vars**", out, fixed = TRUE)))
  expect_false(any(grepl("__age", out, fixed = TRUE)))
  at <- grep("Variable distributions (2 variables)", out, fixed = TRUE)
  expect_length(at, 1L)
  expect_match(out[at + 1L], "^  age .*mean 50\\.0")
  expect_match(out[at + 2L], "^  sex .*2 levels")
})

test_that("lv prints its console sections with pr_section()", {
  data <- data.frame(age = c(40, 50, 50), sex = c("M", "F", "M"))
  out <- cli::ansi_strip(utils::capture.output(suppressMessages(lv(data))))
  rules <- gsub(cli::symbol$line, "-", out[grepl(cli::symbol$line, out, fixed = TRUE)],
                fixed = TRUE)
  expect_true(any(grepl("^-- age \\(numeric\\) \u00b7 2 values -+$", rules)))
  expect_true(any(grepl("^-- sex \\(character\\) \u00b7 2 values -+$", rules)))
  expect_false(any(grepl("unique values", rules, fixed = TRUE)))
  expect_true(any(grepl("^-- Variable summary \\(2 variables\\) -+$", rules)))
  expect_false(any(grepl("----1.", out, fixed = TRUE)))
})

test_that("SPSS user-missing codes stay out of continuous statistics", {
  skip_if_not_installed("haven")
  data <- data.frame(x = haven::labelled_spss(c(1:11, 98, 99, 100, NA),
                                             na_values = 100, na_range = c(98, 99)))
  before <- data
  clean <- data.frame(x = as.numeric(data$x))
  clean$x[is.na(data$x)] <- NA
  reports <- capture_reports(lv(data))
  summary <- reports[[1L]][["_data"]]
  expect_equal(summary$n_na, 4)
  expect_equal(summary$n_unique, 11)
  body <- reports[[2L]][["_data"]]
  expected <- capture_reports(lv(clean))[[2L]][["_data"]]
  expect_identical(body$stat_0, expected$stat_0)

  output <- cli::ansi_strip(utils::capture.output(suppressMessages(lv(data))))
  expect_match(paste(output, collapse = "\n"), "Range +1 to 11")
  expect_match(paste(output, collapse = "\n"), "Mean \\(SD\\) +6 \\(3\\.32\\)")
  expect_identical(data, before)
})

test_that("SPSS user-missing character values stay out of category totals", {
  skip_if_not_installed("haven")
  data <- data.frame(g = c("A", "A", "B", "B"),
                     x = haven::labelled_spss(c("known", "known", "missing", NA),
                                              na_values = "missing"))
  before <- data
  reports <- capture_reports(lv(data, x))
  expect_equal(reports[[1L]][["_data"]]$n_na, 2)
  body <- reports[[2L]][["_data"]]
  expect_identical(body$label[body$row_type == "level"], "known")
  expect_identical(body$stat_0[body$row_type == "level"], "2 (100%)")
  grouped <- capture_reports(lv(data, x, group = g))[[1L]]$table_body
  expect_identical(grouped$stat_0[grouped$row_type == "level"], "2 (100%)")
  expect_identical(grouped$stat_2[grouped$row_type == "missing"], "2 (100%)")
  empty <- data[3:4, , drop = FALSE]
  empty_body <- capture_reports(lv(empty, x))[[2L]][["_data"]]
  expect_identical(empty_body$stat_0[empty_body$row_type == "missing"], "2 (100%)")
  expect_identical(data, before)
})

test_that("SPSS user-missing groups and count categories are consolidated", {
  skip_if_not_installed("haven")
  for (group in list(
    haven::labelled_spss(c(1, 1, 98, 99, NA), na_range = c(98, 99)),
    haven::labelled_spss(c("A", "A", "missing", "missing", NA), na_values = "missing")
  )) {
    data <- data.frame(g = group, x = c("known", "known", rep("unrecorded", 3)))
    before <- data
    reports <- capture_reports(value <- withVisible(lv(data, x, group = g)))
    header <- reports[[1L]]$table_styling$header
    groups <- header[grepl("^stat_[1-9]", header$column), ]
    expect_equal(groups$modify_stat_n, c(2, 3))
    expect_identical(tail(groups$modify_stat_level, 1L), "\u7f3a\u5931")
    expect_identical(value$value, before)
    expect_identical(value$visible, FALSE)

    counts <- capture_reports(lv(data, count = g))[[1L]][["_data"]]
    expect_identical(counts$n, c(2L, 3L))
    expect_identical(counts$pct, c("40.0%", "60.0%"))
    expect_equal(sum(is.na(counts$g)), 1)
    wide <- capture_reports(lv(data, count = c(x, g)))[[1L]][["_data"]]
    expect_identical(wide[["NA"]], c("0", "3 (100.0%)", "3 (60.0%)"))
    expect_identical(data, before)
  }
})

test_that("suggested filters retain exact double values after truncation", {
  skip_if_not_installed("haven")
  data <- data.frame(
    close = c(0.123456789012345 + seq(0, 1e-15, length.out = 11), NA),
    large = c(1e20 + seq(0, 2e5, length.out = 11), NA),
    tiny = c(1e-200 * seq(1, 2, length.out = 11), NA)
  )
  data$labelled <- haven::labelled_spss(replace(data$close, 12L, 99), na_values = 99)
  before <- data
  summary <- capture_reports(lv(data))[[1L]][["_data"]]
  expect_equal(summary$n_unique, rep(11, 4))
  for (i in seq_len(nrow(summary))) {
    values <- data[[summary$vars[i]]]
    expected <- head(sort(as.numeric(values[!is.na(values)])), 8)
    code <- as.character(summary$unique[i])
    call <- parse(text = code)[[1L]]
    expect_identical(eval(call[[2L]][[3L]]), expected)
    expect_identical(eval(call[[2L]], envir = data), as.numeric(values) %in% expected)
    expect_equal(sum(eval(call[[2L]], envir = data)), 8)
    expect_match(code, "# +3 more", fixed = TRUE)
  }
  expect_identical(data, before)
})

test_that("suggested date-time filters preserve exact instants and time zones", {
  withr::local_options(digits.secs = 0)
  origin <- as.POSIXct("2020-11-01 04:59:59", tz = "UTC")
  offsets <- c(0, 0.1, 0.2, 1:8, NA_real_)
  for (zone in c("UTC", "Asia/Shanghai", "America/New_York")) {
    time <- structure(as.numeric(origin + offsets),
                      class = c("POSIXct", "POSIXt"), tzone = zone)
    data <- data.frame(instant = time)
    data$broken_down <- as.POSIXlt(time)
    before <- data
    summary <- capture_reports(lv(data))[[1L]][["_data"]]
    expect_equal(summary$n_unique, c(11, 11))
    for (i in seq_len(nrow(summary))) {
      expr <- parse(text = as.character(summary$unique[i]))[[1L]]
      condition <- expr[[2L]]
      expect_identical(eval(condition, envir = data), c(rep(TRUE, 8), rep(FALSE, 4)))
      values <- eval(condition[[3L]])
      expect_s3_class(values, "POSIXct")
      expect_identical(as.numeric(values), as.numeric(time[1:8]))
      expect_identical(attr(values, "tzone"), zone)
      expect_match(as.character(summary$unique[i]), "# +3 more", fixed = TRUE)
    }
    expect_identical(data, before)
  }
})

test_that("all-missing date-time columns produce empty usable filters", {
  time <- as.POSIXct(c(NA, NA), origin = "1970-01-01", tz = "UTC")
  data <- data.frame(instant = time)
  data$broken_down <- as.POSIXlt(time)
  before <- data
  summary <- capture_reports(lv(data))[[1L]][["_data"]]
  expect_equal(summary$n_unique, c(0, 0))
  expect_equal(summary$n_na, c(2, 2))
  for (i in seq_len(nrow(summary))) {
    expr <- parse(text = as.character(summary$unique[i]))[[1L]]
    expect_identical(eval(expr[[2L]], envir = data), c(FALSE, FALSE))
  }
  expect_identical(data, before)
})

test_that("date-time filters distinguish repeated daylight-saving clock times", {
  origin <- as.POSIXct("2020-11-01 05:30:00", tz = "UTC")
  time <- structure(as.numeric(origin + c(0:7, 3600:3602)),
                    class = c("POSIXct", "POSIXt"), tzone = "America/New_York")
  data <- data.frame(instant = time)
  data$broken_down <- as.POSIXlt(time)
  summary <- capture_reports(lv(data))[[1L]][["_data"]]
  for (i in seq_len(nrow(summary))) {
    expr <- parse(text = as.character(summary$unique[i]))[[1L]]
    expect_identical(eval(expr[[2L]], envir = data), c(rep(TRUE, 8), rep(FALSE, 3)))
  }
})

test_that("date-time filters retain an absent or local time zone", {
  for (zone in list(NULL, "")) {
    time <- structure(c(0, 0.1, NA_real_),
                      class = c("POSIXct", "POSIXt"), tzone = zone)
    data <- data.frame(instant = time)
    summary <- capture_reports(lv(data))[[1L]][["_data"]]
    expr <- parse(text = as.character(summary$unique))[[1L]]
    expect_identical(eval(expr[[2L]], envir = data), c(TRUE, TRUE, FALSE))
    expect_identical(attr(eval(expr[[2L]][[3L]]), "tzone"), zone)
  }
})

test_that("date-time filters work with the real RegR filtering entry point", {
  skip_if_not_installed("RegR")
  time <- as.POSIXct("2020-01-01 12:00:00", tz = "UTC") + c(0, 0.1, 0.2, NA)
  data <- data.frame(id = 1:4)
  data[["time value"]] <- as.POSIXlt(time)
  summary <- capture_reports(lv(data, `time value`))[[1L]][["_data"]]
  expr <- parse(text = as.character(summary$unique))[[1L]]
  call <- as.call(list(quote(RegR::get_flt), quote(data), expr[[2L]]))
  invisible(utils::capture.output(result <- eval(call)))
  expect_identical(result$id, 1:3)
})

test_that("standard deviations stay finite across finite numeric scales", {
  read_sd <- function(text) {
    as.numeric(gsub(",", "", sub(".*\\(([^()]*)\\)$", "\\1", trimws(text)), fixed = TRUE))
  }
  expected <- stats::sd(seq(-1, 1, length.out = 11))
  for (scale in c(1e200, 1e308, 1e-200)) {
    data <- data.frame(x = c(seq(-1, 1, length.out = 11) * scale, NA))
    before <- data
    output <- cli::ansi_strip(utils::capture.output(suppressMessages(lv(data))))
    line <- grep("^  Mean \\(SD\\)", output, value = TRUE)
    expect_length(line, 1L)
    expect_equal(read_sd(line) / scale, expected, tolerance = 0.001)
    if (scale > 1) {
      body <- capture_reports(lv(data))[[2L]][["_data"]]
      mean_sd <- body$stat_0[body$label == "Mean (SD)"]
      expect_length(mean_sd, 1L)
      expect_equal(read_sd(mean_sd) / scale, expected, tolerance = 1e-12)
    }
    expect_identical(data, before)
  }
})

test_that("dataset hints survive unreadable global bindings", {
  good <- "utilsr_hint_dataset_fixture"
  bad <- "utilsr_hint_unreadable_fixture"
  rlang::local_bindings(!!!stats::setNames(list(data.frame(x = 1:2)), good), .env = .GlobalEnv)
  makeActiveBinding(bad, function(value) stop("binding unavailable"), .GlobalEnv)
  withr::defer(rm(list = bad, envir = .GlobalEnv))
  expect_no_error(hint <- .lv_dataset_hint())
  expect_true(any(grepl(good, hint, fixed = TRUE)))
})

test_that("time filter suggestions distinguish values with identical printed labels", {
  inputs <- list(as.difftime(1 + (0:10) * .Machine$double.eps, units = "days"), as.Date(1 + (0:10) / 100, origin = "1970-01-01"))
  for (x in inputs) {
    d <- data.frame(x = x)
    summary <- capture_reports(lv(d))[[1L]][["_data"]]
    expect_equal(summary$n_unique, 11L)
    expression <- parse(text = as.character(summary$unique))[[1L]]
    expect_identical(eval(expression[[2L]], envir = d), c(rep(TRUE, 8L), rep(FALSE, 3L)))
    expect_identical(d[["x"]], x)
  }
})

test_that("grouped inspection restores cold integer64 grouping labels", {
  skip_if_not_installed("bit64")
  directory <- withr::local_tempdir()
  fixture <- file.path(directory, "input.rds")
  script <- file.path(directory, "verify.R")
  d <- data.frame(y = 1:6)
  d[["g"]] <- bit64::as.integer64(c("-1", "-1", "-2", "-2", NA, NA))
  saveRDS(list(fn = lv.data.frame, resolve_vars = .lv_resolve_vars,
               data = d, libs = .libPaths()), fixture)
  writeLines(c(sprintf("fixture <- readRDS(%s)", deparse(fixture)),
    ".libPaths(fixture[['libs']])",
    "stopifnot(!('bit64' %in% loadedNamespaces()))",
    "fn <- fixture[['fn']]; e <- new.env(parent = environment(fn)); environment(fn) <- e",
    "e$.lv_resolve_vars <- fixture[['resolve_vars']]",
    "reports <- list(); e$.lv_print_report <- function(x) reports[[length(reports) + 1L]] <<- x",
    "invisible(capture.output(suppressMessages(fn(fixture[['data']], pattern = '^y$', group = 'g'))))",
    "header <- reports[[1L]]$table_styling$header",
    "labels <- header$label[grepl('^stat_[1-3]$', header$column)]",
    "stopifnot(length(labels) == 3L, any(grepl('-1', labels, fixed = TRUE)), any(grepl('-2', labels, fixed = TRUE)), all(grepl('N = 2', labels, fixed = TRUE)))",
    "cat('COLD_INSPECTION_OK\n')"), script)
  output <- suppressWarnings(system2(file.path(R.home('bin'), 'Rscript'), c('--vanilla', shQuote(script)), stdout = TRUE, stderr = TRUE))
  expect_null(attr(output, 'status'), info = paste(output, collapse = '\n'))
  expect_identical(tail(output, 1L), 'COLD_INSPECTION_OK')
})

test_that('tiny nonzero standard deviations survive partial variance underflow', {
  for (offset in c(0, 1e-150)) {
    x <- offset + c(0, 2.5e-162)
    text <- cli::ansi_strip(utils::capture.output(pr_spark(data.frame(x = x))))
    expect_match(paste(text, collapse = ' '), 'sd 1.77e-162', fixed = TRUE)
    interval <- .con_mean_sd(x)
    expect_equal((interval$ymax - interval$ymin) / diff(x), sqrt(2), tolerance = 0.001)
  }
  d <- data.frame(x = (0:11) * 5e-163)
  output <- cli::ansi_strip(utils::capture.output(suppressMessages(lv(d))))
  line <- grep('^  Mean [(]SD[)]', output, value = TRUE)
  expect_length(line, 1L)
  spread <- as.numeric(sub('[)]$', '', tail(strsplit(trimws(line), '(', fixed = TRUE)[[1L]], 1L)))
  expect_equal(spread / 5e-163, stats::sd(0:11), tolerance = .003)
})

test_that("count priority does not evaluate ignored inspection controls", {
  d <- data.frame(g = c("A", "A", "B"), x = 1:3)
  for (data in list(d, as.matrix(d))) {
    reference <- capture_reports(lv(data, count = g))[[1L]][["_data"]]
    calls <- list(quote(lv(data, stop("UNUSED SELECTION"), count = g)),
      quote(lv(data, count = g, group = stop("UNUSED GROUP"))),
      quote(lv(data, count = g, pattern = stop("UNUSED PATTERN"))),
      quote(lv(data, count = g, pattern = "[")))
    for (call in calls) {
      expect_warning(actual <- capture_reports(eval(call)), "count")
      expect_identical(actual[[1L]][["_data"]], reference)
    }
  }
})

test_that("Seurat count priority does not evaluate ignored inspection controls", {
  skip_if_not_installed("SeuratObject")
  counts <- matrix(rep(1:5, 4), nrow = 5,
    dimnames = list(paste0("gene", 1:5), paste0("cell", 1:4)))
  object <- SeuratObject::CreateSeuratObject(Matrix::Matrix(counts, sparse = TRUE))
  object$g <- c("A", "A", "B", "B")
  reference <- capture_reports(lv(object, count = g, add_cell_stats = FALSE))[[1L]][["_data"]]
  expect_warning(actual <- capture_reports(lv(object, stop("UNUSED SELECTION"), count = g,
    group = stop("UNUSED GROUP"), pattern = stop("UNUSED PATTERN"), add_cell_stats = FALSE)), "count")
  expect_identical(actual[[1L]][["_data"]], reference)
})

test_that("inspection reports distinguish typed category labels", {
  inputs <- list(c(1, 1 + .Machine$double.eps),
    as.Date(c(1, 1.5), origin = "1970-01-01"),
    complex(real = 1, imaginary = c(1, 1 + .Machine$double.eps)))
  for (value in inputs) {
    d <- data.frame(g = c("A", "A", "B", "B"))
    d$x <- value[c(1, 2, 1, 2)]
    before <- serialize(d, NULL)
    count <- capture_reports(lv(d, count = c(g, x)))[[1L]][["_data"]]
    expect_equal(ncol(count), 4L)
    expect_identical(unname(unlist(count[1L, 2:3])), c("1 (50.0%)", "1 (50.0%)"))
    expect_length(unique(names(count)[2:3]), 2L)
    by <- data.frame(y = c("a", "a", "b", "b"))
    by$g <- rep(value, each = 2)
    grouped <- capture_reports(lv(by, y, group = g))[[1L]]
    header <- grouped$table_styling$header
    labels <- header$label[header$column %in% c("stat_1", "stat_2")]
    expect_length(unique(labels), 2L)
    if (inherits(value, "Date")) expect_true(all(grepl("1970-01-02", labels, fixed = TRUE)))
    if (!is.complex(value)) {
      shown <- list()
      local({
        local_mocked_bindings(pr_table = function(data, ...) {
          if (all(c("pct", "cum") %in% names(data))) shown[[length(shown) + 1L]] <<- data
          invisible(character())
        })
        withr::local_options(knitr.in.progress = FALSE)
        invisible(utils::capture.output(suppressMessages(lv(d, x))))
      })
      expect_length(shown, 1L)
      expect_length(unique(shown[[1L]]$x), 2L)
    }
    expect_identical(serialize(d, NULL), before)
  }
})

test_that("inspection column limits use a bounded cardinality proof", {
  fn <- lv.data.frame
  e <- new.env(parent = environment(fn))
  examined <- 0L
  reports <- list()
  e$unique <- function(x, ...) {
    if (is.character(x) && length(x) && all(startsWith(x[!is.na(x)], "PATIENT_"))) {
      examined <<- examined + length(x)
    }
    base::unique(x, ...)
  }
  e$.lv_print_report <- function(x) reports[[length(reports) + 1L]] <<- x
  environment(fn) <- e
  d <- data.frame(g = rep(c("A", "B"), each = 1000), id = sprintf("PATIENT_%04d", 1:2000), y = 1:2000)
  invisible(utils::capture.output(suppressMessages(fn(d, group = "g"))))
  expect_lte(examined, 101L)
  expect_false("id" %in% reports[[1L]]$table_body$variable)
  for (prefix in list(rep("PATIENT_repeat", 101), c(NA_character_, sprintf("PATIENT_%04d", 2:101)))) {
    d$id[1:101] <- prefix
    examined <- 0L
    reports <- list()
    invisible(utils::capture.output(suppressMessages(fn(d, group = "g"))))
    expect_gte(examined, nrow(d) - 1L)
    expect_false("id" %in% reports[[1L]]$table_body$variable)
  }
})

test_that("complex columns retain exact categories through summary tables", {
  x <- c(1 + 2i, 1 + 2i + 1e-14, 1 + 2i, NA_complex_)
  data <- data.frame(x = x, g = c("a", "b", "b", "a"))
  for (grouped in c(FALSE, TRUE)) {
    result <- if (grouped) capture_lv(lv(data, x, group = g)) else capture_lv(lv(data, x))
    expect_identical(result$value$value, data)
    tables <- Filter(function(t) all(c("row_type", "label") %in% names(t)), result$tables)
    expect_true(length(tables) > 0L)
    levels <- tables[[1L]]$label[tables[[1L]]$row_type == "level"]
    expect_length(levels, 2L)
    expect_identical(anyDuplicated(levels), 0L)
    expect_true(any(tables[[1L]]$row_type == "missing"))
  }
  missing <- data.frame(x = rep(NA_complex_, 3))
  result <- capture_lv(lv(missing))
  expect_identical(result$value$value, missing)
  large <- data.frame(x = as.complex(seq_len(101)))
  expect_message(result <- capture_lv(lv(large)), NA)
  expect_identical(result$value$value, large)
})

test_that("suggested complex filters select exact literals after truncation", {
  data <- data.frame(z = c(1 + 2i + seq(0, 1e-14, length.out = 11), NA_complex_))
  before <- data
  summary <- capture_reports(lv(data))[[1L]][["_data"]]
  call <- parse(text = as.character(summary$unique))[[1L]]
  expected <- head(unique(data$z[!is.na(data$z)]), 8)
  expect_identical(eval(call[[2L]][[3L]]), expected)
  expect_identical(eval(call[[2L]], envir = data), data$z %in% expected)
  expect_equal(sum(eval(call[[2L]], envir = data)), 8)
  expect_match(as.character(summary$unique), "# +3 more", fixed = TRUE)
  expect_identical(data, before)
})

test_that("inspection histograms retain subnormal measurement shapes", {
  tiny <- .Machine$double.xmin * .Machine$double.eps
  for (sign in c(-1, 1)) {
    ordinary <- data.frame(x = c(sign * seq_len(20), NA_real_))
    data <- data.frame(x = ordinary$x * tiny)
    before <- data
    reference <- cli::ansi_strip(capture_lv(lv(ordinary))$output)
    actual <- cli::ansi_strip(capture_lv(lv(data))$output)
    expect_identical(grep("^  Distribution  ", actual, value = TRUE),
                     grep("^  Distribution  ", reference, value = TRUE))
    expect_identical(data, before)
  }
})

test_that("inspection summaries preserve narrow integer64 spreads", {
  skip_if_not_installed("bit64")
  reference <- cli::ansi_strip(capture_lv(lv(data.frame(x = c(1:20, NA))))$output)
  for (origin in c("9007199254740993", "-9007199254740993")) {
    x <- bit64::as.integer64(origin) + bit64::as.integer64(c(1:20, NA))
    data <- data.frame(x = x)
    before <- serialize(data, NULL)
    actual <- cli::ansi_strip(capture_lv(lv(data))$output)
    expect_identical(grep("^  Distribution  ", actual, value = TRUE),
                     grep("^  Distribution  ", reference, value = TRUE))
    expect_match(grep("^  Mean [(]SD[)]", actual, value = TRUE), "(5.92)", fixed = TRUE)
    expect_identical(serialize(data, NULL), before)
  }
})

test_that("inspection accepts missing factors without declared levels", {
  for (x in list(factor(rep(NA_character_, 3)), ordered(rep(NA_character_, 3)))) {
    data <- data.frame(x = x, g = c("a", "b", "b"))
    for (grouped in c(FALSE, TRUE)) {
      result <- if (grouped) capture_lv(lv(data, x, group = g)) else capture_lv(lv(data, x))
      expect_identical(result$value$value, data)
      expect_false(result$value$visible)
      expect_true(any(vapply(result$tables, function(t) "variable" %in% names(t) &&
        any(t$variable == "x"), logical(1))))
      if (!grouped) {
        expect_identical(result$tables[[1L]]$class, class(x)[1L])
        expect_identical(result$tables[[1L]]$n_na, 3L)
        expect_identical(result$tables[[1L]]$n_unique, 0L)
      }
    }
  }
})

test_that("two way inspection distinguishes missing and literal NA headers", {
  d <- data.frame(a = rep(c("a", "b"), each = 3), b = rep(c("NA", NA, "<NA>"), 2))
  for (categorical in c(FALSE, TRUE)) {
    if (categorical) d$b <- factor(d$b)
    before <- d
    result <- capture_lv(lv(d, count = c(a, b)))
    wide <- result$tables[[1L]]
    expect_identical(wide[["NA"]], rep("1 (33.3%)", 2) |> c("2 (33.3%)"))
    expect_identical(wide[["<NA>_1"]], wide[["NA"]])
    expect_identical(wide[["<NA>"]], wide[["NA"]])
    expect_identical(wide[["Total"]], c("3", "3", "6"))
    expect_identical(result$value$value, before)
  }
})

test_that("expression column inspection counts stored values without evaluation", {
  d <- data.frame(score = 1:4)
  d$expr <- expression(stop("Stored call was evaluated"), NA,
    stop("Stored call was evaluated"), 2L)
  before <- d
  expect_no_warning(report <- capture_lv(lv(d)))
  summary <- report$tables[[1L]]
  row <- which(summary$vars == "expr")
  expect_identical(summary$class[row], "expression")
  expect_equal(summary$n_unique[row], 2)
  expect_equal(summary$n_na[row], 1)
  expect_identical(report$value$value, before)
  expect_match(paste(report$output, collapse = "\n"), "expression column", fixed = TRUE)

  invisible(capture.output(expect_no_warning(quality <- check_na(d))))
  expect_identical(quality[["_data"]]$missing_combined, "1 (25.0%)")
  expect_no_warning(plot <- plt_na(d, output = "matrix"))
  expect_identical(as.logical(plot$data$value), c(FALSE, TRUE, FALSE, FALSE))
  expect_identical(d, before)
})

test_that("ungrouped inspection reuses observed cardinality for table selection", {
  fn <- lv.data.frame
  examined <- 0L
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (is.character(x) && length(x)) {
      sample <- startsWith(x, "SAMPLE_")
      if (any(sample, na.rm = TRUE) && all(sample, na.rm = TRUE)) examined <<- examined + length(x)
    }
    base::unique(x, ...)
  }), parent = environment(fn))

  data <- data.frame(
    label = rep(c("SAMPLE_a", "SAMPLE_b", "SAMPLE_c", NA_character_), 240L),
    factor = factor(rep("used", 960L), levels = c("used", as.character(1:100)))
  )
  reports <- capture_reports(fn(data))
  expect_identical(examined, nrow(data))
  expect_equal(reports[[1L]][["_data"]]$n_unique, c(3, 1))
  expect_identical(unique(reports[[2L]][["_data"]]$variable), "label")
})

test_that("inspection reuses normalized time spans across reports", {
  d <- data.frame(span = as.difftime(c(1, 2, 3, NA), units = "hours"))
  fn <- lv.data.frame
  env <- new.env(parent = environment(fn))
  conversions <- 0L
  env$as.numeric <- function(x, ...) {
    if (inherits(x, "difftime") && length(x) == nrow(d)) conversions <<- conversions + 1L
    base::as.numeric(x, ...)
  }
  environment(fn) <- env
  result <- capture_lv(fn(d))
  expect_identical(conversions, 1L)
  expect_identical(result$value$value, d)
  expect_match(paste(result$output, collapse = "\n"), "Variable distributions", fixed = TRUE)
})

test_that("inspection cross tabulations sum their count matrix once", {
  d <- data.frame(a = c("A", "A", "B", "B", "B"), b = c("one", "two", "two", "three", "three"))
  fn <- lv.data.frame
  env <- new.env(parent = environment(fn))
  full_sums <- 0L
  env$sum <- function(x, ...) {
    if (identical(dim(x), c(2L, 3L))) full_sums <<- full_sums + 1L
    base::sum(x, ...)
  }
  environment(fn) <- env
  result <- capture_reports(fn(d, count = c(a, b)))[[1L]][["_data"]]
  expected <- capture_reports(lv(d, count = c(a, b)))[[1L]][["_data"]]
  expect_identical(full_sums, 1L)
  expect_identical(result, expected)
})

test_that("complete inspection columns reuse their missingness count", {
  skip_if_not_installed("knitr")
  d <- data.frame(x = rep(1:5, 1000L))
  fn <- lv.data.frame
  env <- new.env(parent = environment(fn))
  env$is.na <- function(x) {
    if (identical(x, d$x)) stop("rescanned complete inspection values")
    base::is.na(x)
  }
  environment(fn) <- env
  reports <- capture_reports(fn(d))
  expect_identical(reports[[1L]][["_data"]]$n_unique, 5L)
})

test_that("inspection listings preserve a small integer64 mean", {
  skip_if_not_installed("bit64")
  large <- bit64::as.integer64("9007199254740992") + bit64::as.integer64(0:5)
  data <- data.frame(measure = c(large, -large[-1L], -large[1L] + 1L))
  out <- cli::ansi_strip(capture.output(suppressMessages(lv(data))))
  row <- grep("^ +Mean \\(SD\\)", out, value = TRUE)
  expect_length(row, 1L)
  expect_match(row, "^ +Mean \\(SD\\) +0\\.0833 ")
})

test_that("inspection factor frequencies count codes without grouping the data", {
  data <- data.frame(stage = structure(c(3L, 1L, NA_integer_, 1L, 2L),
    levels = c("I", NA_character_, "III", "unused"), class = c("ordered", "factor")))
  reference <- capture.output(suppressMessages(lv(data)))
  count <- dplyr::count
  local_mocked_bindings(count = function(x, ...) {
    if (identical(names(x), "value") && is.factor(x$value)) stop("grouped a factor frequency table")
    count(x, ...)
  }, .package = "dplyr")
  expect_identical(capture.output(suppressMessages(lv(data))), reference)
})

test_that("all-missing Date columns retain a missing-count summary", {
  d <- data.frame(visit = as.Date(rep(NA_real_, 3L)), group = c("a", "a", "b"))
  invisible(capture.output(expect_no_warning(expect_no_error(lv(d)))))
  invisible(capture.output(expect_no_warning(expect_no_error(lv(d, group = group)))))
  expect_s3_class(d$visit, "Date")
})

test_that("lv measurement listings convert the observed vector once", {
  d <- data.frame(x = c(seq_len(1000L), Inf, NA_real_))
  observed <- d$x[!is.na(d$x)]
  fn <- lv.data.frame
  env <- new.env(parent = environment(fn))
  calls <- 0L
  env$as.numeric <- function(x, ...) {
    in_listing <- any(vapply(sys.calls(), function(call) identical(call[[1L]], quote(.lv_listing)), logical(1)))
    if (in_listing && identical(x, observed)) {
      calls <<- calls + 1L
      if (calls > 1L) stop("converted the observed vector again")
    }
    base::as.numeric(x, ...)
  }
  environment(fn) <- env
  actual <- capture.output(suppressMessages(fn(d, x)))
  expect_identical(actual, capture.output(suppressMessages(lv.data.frame(d, x))))
  expect_identical(calls, 1L)
})

test_that("lv checks the blank label only when an empty value occurs", {
  d <- data.frame(x = rep(c("A", "B"), 500L))
  fn <- lv.data.frame
  env <- new.env(parent = environment(fn))
  env[["%in%"]] <- function(x, table) {
    if (identical(x, "(blank)") && identical(table, d$x)) {
      stop("looked up the blank label in a complete column")
    }
    base::`%in%`(x, table)
  }
  environment(fn) <- env
  expect_identical(capture.output(suppressMessages(fn(d, x))),
    capture.output(suppressMessages(lv.data.frame(d, x))))
})

test_that("inspection tolerates decimal commas in console reports", {
  withr::local_options(OutDec = ",", cli.num_colors = 1L)
  data <- data.frame(x = c(seq_len(1200L) / 8, NA))
  expect_no_warning(result <- capture_lv(lv(data, x)))
  expect_true(any(grepl("1,200 values", result$output, fixed = TRUE)))
  expect_true(any(grepl("0,125 to 150", result$output, fixed = TRUE)))
  expect_identical(result$value$value, data)
})

test_that("wide inspection counts skip long percentage construction", {
  d <- expand.grid(a = paste0("a", 1:8), b = paste0("b", 1:10), stringsAsFactors = FALSE)
  expected <- capture_reports(lv(d, count = c(a, b)))[[1L]][["_data"]]
  native <- dplyr::mutate
  testthat::local_mocked_bindings(
    mutate = function(.data, ...) {
      expr <- vapply(as.list(substitute(list(...)))[-1L],
        function(x) paste(deparse(x), collapse = " "), character(1))
      if (any(grepl(".fmt_pct", expr, fixed = TRUE))) stop("constructed long count percentages")
      native(.data, ...)
    }, .package = "dplyr")
  expect_identical(capture_reports(lv(d, count = c(a, b)))[[1L]][["_data"]], expected)
})

test_that("noninteractive inspection does not style an undisplayed HTML table", {
  withr::local_options(rlang_interactive = FALSE, knitr.in.progress = FALSE)
  d <- expand.grid(a = letters[1:4], b = LETTERS[1:5], stringsAsFactors = FALSE)
  testthat::local_mocked_bindings(gt = function(...) stop("built an undisplayed HTML table"),
    .package = "gt")
  expect_message(output <- capture.output(result <- withVisible(lv(d, count = c(a, b)))),
    "HTML table not shown")
  expect_identical(result$value, d)
  expect_false(result$visible)
  expect_true(any(grepl("Cells give n", output, fixed = TRUE)))
})

test_that("inspection factor summaries share a tally of observed levels", {
  skip_if_not_installed("knitr")
  values <- structure(c(1L, NA_integer_, 2L, 3L, 1L, 4L),
    levels = c("Unknown", NA, "present", "", paste0("unused", seq_len(20000L))),
    class = c("ordered", "factor"))
  d <- data.frame(v = values)
  fn <- lv.data.frame
  env <- new.env(parent = environment(fn))
  env$tabulate <- function(bin, nbins = max(1L, bin, na.rm = TRUE)) {
    if (nbins > length(values)) stop("allocated unused factor levels for inspection")
    base::tabulate(bin, nbins)
  }
  environment(fn) <- env
  tables <- capture_reports(fn(d))
  summary <- tables[[1L]][["_data"]]
  expect_equal(summary$n_unique, 4)
  expect_equal(summary$n_na, 1)
  expect_equal(summary$n_special, 3)
})

test_that("inspection frequency rows skip distinct-key regrouping when labels are unique", {
  d <- data.frame(d = as.Date("2026-11-01") + rep(c(1, 0, 2), each = 5L))
  expected <- capture.output(suppressMessages(lv(d)))
  native <- vctrs::vec_unique
  testthat::local_mocked_bindings(vec_unique = function(x, ...) {
    if (inherits(x, "Date") && length(x) == 3L &&
        any(vapply(sys.calls(), function(call) identical(call[[1L]], quote(.distinct_labels)),
          logical(1)))) stop("regrouped distinct inspection rows")
    native(x, ...)
  }, .package = "vctrs")
  expect_identical(capture.output(suppressMessages(lv(d))), expected)
})

test_that("complete measurement listings avoid observed and finite row copies", {
  d <- data.frame(x = as.double(1:100))
  expected <- capture_lv(lv.data.frame(d))
  fn <- lv.data.frame
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    in_listing <- any(vapply(sys.calls(), function(call) identical(call[[1L]], quote(.lv_listing)), logical(1)))
    if (in_listing && !missing(i) && identical(x, d$x) &&
        is.logical(i) && length(i) == length(x) && all(i)) stop("complete measurement row copy")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(fn))
  result <- capture_lv(fn(d))
  listing <- function(out) grep("^  (Distribution|Range|Median|Mean)", cli::ansi_strip(out), value = TRUE)
  expect_length(listing(result$output), 4L)
  expect_identical(listing(result$output), listing(expected$output))
  expect_identical(result$tables, expected$tables)
})

test_that("character level summaries reuse observed values for marker counts", {
  d <- data.frame(x = rep(c("unknown", " \t", NA_character_), 5L))
  expected <- capture_lv(lv(d))
  fn <- .count_special_values
  env <- new.env(parent = environment(fn))
  env$unique <- function(x, ...) {
    if (identical(x, d$x)) stop("scanned character levels again")
    base::unique(x, ...)
  }
  environment(fn) <- env
  local_mocked_bindings(.count_special_values = fn)
  actual <- capture_lv(lv(d))
  expect_identical(actual$tables, expected$tables)
  expect_identical(actual$tables[[1L]]$n_special, 10)
})

test_that("ordinary inspection frequencies use direct value tallies", {
  d <- data.frame(code = rep(c("z", NA, "", "a", "\u00e9"), 40L),
    flag = rep(c(TRUE, FALSE, NA, TRUE, FALSE), 40L))
  reference <- capture.output(suppressMessages(lv(d)))
  count <- dplyr::count
  local_mocked_bindings(count = function(x, ...) {
    if (identical(names(x), "value") && !is.object(x$value)) stop("grouped ordinary frequency rows")
    count(x, ...)
  }, .package = "dplyr")
  expect_identical(capture.output(suppressMessages(lv(d))), reference)
})

test_that("inspection table styling only checks level labels for special markers", {
  d <- data.frame(code = factor(rep(c("I", "Unknown", NA), 6L)), score = seq_len(18L))
  expected <- capture_reports(lv(d))
  marker <- .is_special_value
  fn <- lv.data.frame
  env <- new.env(parent = environment(fn))
  env$.is_special_value <- function(x, ...) {
    if (identical(substitute(x), quote(as.character(body$label)))) stop("inspected every report body label")
    marker(x, ...)
  }
  environment(fn) <- env
  actual <- capture_reports(fn(d))
  expect_identical(lapply(actual, function(x) x[["_data"]]),
    lapply(expected, function(x) x[["_data"]]))
  expect_identical(lapply(actual, function(x) x[["_styles"]]),
    lapply(expected, function(x) x[["_styles"]]))
})

test_that("grouped inspection reuses distinct ordinary group keys", {
  d <- data.frame(grouping = rep(c("c", "b", NA_character_, "a"), 40L),
    category = rep(letters[1:5], 32L))
  fn <- lv.data.frame
  env <- new.env(parent = environment(fn))
  keys <- 0L
  env$unique <- function(x, ...) {
    if (identical(substitute(x), quote(by_values)) ||
        identical(substitute(x), quote(by_values[!is.na(by_values)]))) {
      keys <<- keys + 1L
      if (keys > 1L) stop("encoded ordinary inspection group keys twice")
    }
    base::unique(x, ...)
  }
  environment(fn) <- env
  expected <- capture_reports(lv(d, group = grouping))
  actual <- capture_reports(fn(d, group = grouping))
  expect_identical(lapply(actual, function(x) x$table_body), lapply(expected, function(x) x$table_body))
  expect_identical(keys, 1L)
})

test_that("inspection table inputs normalize mixed columns with one pass", {
  d <- data.frame(cat = c("", "value", NA), missing = rep(NA_character_, 3L),
    date = as.Date("2020-01-01") + c(0, NA, 1),
    span = as.difftime(c(0, 1, NA), units = "days"), score = c(1 + 1i, NA, 2 + 1i))
  fn <- lv.data.frame
  env <- new.env(parent = environment(fn))
  env$vapply <- function(X, FUN, ...) {
    if (identical(substitute(X), quote(df)) && is.data.frame(X)) {
      stop("rescanned the report frame during table preparation")
    }
    base::vapply(X, FUN, ...)
  }
  environment(fn) <- env
  extract <- function(tables) lapply(tables, function(x) if (inherits(x, "gt_tbl")) x[["_data"]] else x$table_body)
  expect_identical(extract(capture_reports(fn(d))), extract(capture_reports(lv(d))))
})

test_that("logical frequency listings count boolean values without matching observations", {
  d <- data.frame(flag = rep(c(TRUE, FALSE, NA, FALSE), 40L),
    one = rep(c(TRUE, NA), 80L), absent = rep(NA, 160L))
  fn <- lv.data.frame
  env <- new.env(parent = environment(fn))
  env$match <- function(x, table, ...) {
    if (is.logical(x) && identical(substitute(table), quote(valid)))
      stop("matched each logical observation to its displayed value")
    base::match(x, table, ...)
  }
  environment(fn) <- env
  draw <- function(f) capture.output(suppressMessages(f(d)))
  expect_identical(draw(fn), draw(lv))
})

test_that("numeric frequency listings count grouped values without rematching observations", {
  d <- data.frame(integer = rep(c(106L, -5L, 3L, 3L, NA_integer_), 14L),
    score = rep(c(-Inf, -0, 0, 1.5, Inf, NaN, NA_real_), 10L))
  fn <- lv.data.frame
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (is.numeric(x) && identical(substitute(table), quote(valid)))
      stop("rematched numeric observations to their frequency keys")
    base::match(x, table, ...)
  }), parent = environment(fn))
  draw <- function(f) capture.output(suppressMessages(f(d)))
  expect_identical(draw(fn), draw(lv))
})

test_that("inspection distributions reuse numeric endpoints for binning", {
  d <- data.frame(score = c(seq(-2.5, 12, by = .25), NA_real_))
  fn <- lv.data.frame
  environment(fn) <- list2env(list(min = function(..., na.rm = FALSE) {
    if (identical(as.list(substitute(list(...)))[-1L], list(quote(shape))))
      stop("rescanned inspection distribution endpoints")
    base::min(..., na.rm = na.rm)
  }), parent = environment(fn))
  draw <- function(f) capture.output(suppressMessages(f(d)))
  expect_identical(draw(fn), draw(lv))
})

test_that("inspection special highlighting scopes explicit missing checks to candidates", {
  d <- data.frame(category = factor(c("Unknown", "ok", NA, NA, "ok", "N/A"), exclude = NULL),
    other = c("ok", "", "Missing", "ok", "plain", NA), score = 1:6)
  fn <- lv.data.frame
  environment(fn) <- list2env(list(logical = function(length = 0L) {
    if (identical(substitute(length), quote(nrow(body))))
      stop("allocated a full report mask for special highlights")
    base::logical(length)
  }), parent = environment(fn))
  actual <- capture_reports(fn(d))[[2L]]
  expected <- capture_reports(lv(d))[[2L]]
  expect_identical(filled_labels(actual, "#BBDEFB"), filled_labels(expected, "#BBDEFB"))
  expect_setequal(filled_labels(actual, "#BBDEFB"), c("Unknown", "N/A", "(blank)", "Missing"))
})

test_that("ordinary lv standard deviations skip whole-column finite scans", {
  d <- data.frame(score = seq(-3.5, 8.5, length.out = 105L))
  fn <- lv.data.frame
  environment(fn) <- list2env(list(is.finite = function(x) {
    if (identical(x, d$score) &&
        grepl("stats::sd", paste(deparse(sys.function(-1L)), collapse = " "), fixed = TRUE))
      stop("scanned a normal inspection deviation for finite values")
    base::is.finite(x)
  }), parent = environment(fn))
  draw <- function(f) capture.output(suppressMessages(f(d)))
  expect_identical(draw(fn), draw(lv))
})

test_that("lv sorted distinct observations are reused in summary levels", {
  d <- data.frame(value = seq(0.5, 8.5, by = .5))
  fn <- lv.data.frame
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (identical(x, d$value) && identical(substitute(x), quote(if (complete) x else x[!is.na(x)])))
      stop("recomputed unique levels for sorted distinct numbers")
    base::unique(x, ...)
  }), parent = environment(fn))
  draw <- function(f) capture.output(suppressMessages(f(d)))
  expect_identical(draw(fn), draw(lv))
})

test_that("numeric lv frequencies preserve unit counts for unique values", {
  d <- data.frame(value = c(4.25, 1.25, 0.25, NA_real_, 5.25))
  fn <- lv.data.frame
  environment(fn) <- list2env(list(tabulate = function(bin, nbins, ...) {
    if (identical(substitute(bin), quote(ids)) && length(bin) == 5L &&
        identical(attr(bin, "n"), 5L)) stop("retallied unique inspection frequencies")
    base::tabulate(bin, nbins, ...)
  }), parent = environment(fn))
  draw <- function(f) capture.output(suppressMessages(f(d)))
  expect_identical(draw(fn), draw(lv))
  d$value[1L] <- d$value[2L]
  expect_identical(draw(fn), draw(lv))
})

test_that("lv complete factor summaries reuse their declared levels", {
  d <- data.frame(stage = ordered(rep(c("III", "I", "II"), 4L), levels = c("I", "II", "III")))
  fn <- lv.data.frame
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (!missing(i) && identical(substitute(x), quote(levels(col_data))) &&
        identical(substitute(i), quote(tally$codes)) && length(i) == length(x))
      stop("sliced the complete inspected level vector")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(fn))
  draw <- function(f) capture.output(suppressMessages(f(d)))
  expect_identical(draw(fn), draw(lv))
  d <- d[d$stage != "I", , drop = FALSE]
  expect_identical(draw(fn), draw(lv))
})

test_that("unique short sparse factors do not rematch their codes", {
  lev <- c(paste0("level", 1:80), NA_character_)
  x <- structure(c(52L, NA_integer_, 81L, 7L), levels = lev, class = "factor")
  fn <- .factor_tally
  environment(fn) <- list2env(list(match = function(...) {
    stop("rematched unique short factor codes")
  }), parent = environment(fn))
  expect_identical(fn(x), list(codes = c(7L, 52L, 81L),
    counts = rep.int(1L, 3L), row_codes = as.integer(x)))
  expect_identical(fn(x[FALSE]), .factor_tally(x[FALSE]))
})

test_that("large sparse factors reuse distinct row codes", {
  set.seed(412)
  lev <- c(paste0("level", 1:2400), NA_character_)
  codes <- c(sample.int(2300L, 1198L), 2401L, NA_integer_)
  x <- structure(codes, levels = lev, class = "factor")
  fn <- .factor_tally
  environment(fn) <- list2env(list(duplicated = function(...) {
    stop("collected duplicate masks for distinct sparse factor")
  }), parent = environment(fn))
  expect_identical(fn(x), list(codes = sort(codes), counts = rep.int(1L, 1199L),
    row_codes = codes))
  repeated <- x[c(seq_len(1199L), 1L)]
  expect_identical(.factor_tally(repeated)$counts[match(codes[1L], sort(codes))], 2L)
})

test_that("dense factor tallies enumerate all observed levels directly", {
  lvls <- c(paste0("id", 1:1023), NA_character_)
  x <- structure(c(1024:1, NA_integer_, 43L), levels = lvls, class = "factor")
  fn <- .factor_tally
  environment(fn) <- list2env(list(which = function(x, ...) {
    if (length(x) && all(x)) stop("collected nonzero positions for a fully observed factor")
    base::which(x, ...)
  }), parent = environment(fn))
  expected <- c(rep.int(1L, 42L), 2L, rep.int(1L, 981L))
  expect_identical(fn(x)$codes, seq_len(1024L))
  expect_identical(fn(x)$counts, expected)
  expect_identical(fn(x[-2L]), .factor_tally(x[-2L]))
  expect_identical(fn(factor()), .factor_tally(factor()))
})

test_that("unambiguous inspection labels skip duplicate masks", {
  d <- data.frame(x = c(1, 1, 3, 6, NA_real_))
  fn <- lv.data.frame
  environment(fn) <- list2env(list(duplicated = function(x, ...) {
    if (identical(substitute(x), quote(distinct))) stop("built collision masks for unambiguous labels")
    base::duplicated(x, ...)
  }), parent = environment(fn))
  expect_identical(capture.output(fn(d, count = x)), capture.output(lv(d, count = x)))
})

test_that("inspection frequency tables reuse fully observed factor labels", {
  d <- data.frame(x = ordered(c("a", "b", "c", "a", NA), levels = c("c", "b", "a")))
  fn <- lv.data.frame
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(levels(x))) && identical(substitute(i), quote(tally$codes)))
      stop("gathered a full frequency level vector")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(fn))
  expect_identical(capture.output(fn(d, x)), capture.output(lv(d, x)))
})

test_that("complete numeric inspection labels reuse row group codes", {
  d <- data.frame(x = rep(c(3.2, 1.4, 8.1, 0.2), each = 5L),
    g = rep(c("L", "R"), length.out = 20L))
  original <- vctrs::vec_match
  local_mocked_bindings(vec_match = function(needles, haystack, ...) {
    if (is.double(needles) && length(needles) == 8L && length(haystack) == 4L)
      stop("rematched complete numeric values while labeling")
    original(needles, haystack, ...)
  }, .package = "vctrs")
  out <- suppressMessages(lv(d, count = c(x, g)))
  expect_identical(out, d)
})

test_that("complete inspection listings skip finiteness masks for measurements", {
  d <- data.frame(value = seq(-10, 12, length.out = 200L))
  fn <- lv.data.frame
  environment(fn) <- list2env(list(is.finite = function(x) {
    if (identical(substitute(x), quote(values)) && identical(x, d$value))
      stop("allocated a finiteness mask for a complete inspection column")
    base::is.finite(x)
  }), parent = environment(fn))
  expect_identical(capture.output(suppressMessages(fn(d))),
    capture.output(suppressMessages(lv(d))))
})

test_that("complete ordinary numeric inspection values keep their sorted sequence", {
  d <- data.frame(x = 1:9)
  fn <- lv.data.frame
  environment(fn) <- list2env(list(order = function(..., na.last = TRUE, decreasing = FALSE, method = "auto") {
    if (identical(substitute(list(...))[[2L]], quote(values)))
      stop("gathered a full sorted inspection frequency permutation")
    base::order(..., na.last = na.last, decreasing = decreasing, method = method)
  }), parent = environment(fn))
  expect_identical(capture.output(suppressMessages(fn(d))), capture.output(suppressMessages(lv(d))))
})

test_that("long factor frequency listings normalize only visible labels", {
  d <- data.frame(category = factor(paste0("level", seq_len(20L))))
  fn <- lv.data.frame
  environment(fn) <- list2env(list(as.character = function(x, ...) {
    if (is.call(substitute(x)) && identical(substitute(x)[[1L]], quote(.label_blank)) &&
        length(x) > 15L && !"" %in% x) stop("formatted every factor frequency label")
    base::as.character(x, ...)
  }), parent = environment(fn))
  capture <- function(f, x) cli::ansi_strip(utils::capture.output(suppressMessages(f(x))))
  expected <- capture(lv.data.frame, d)
  expect_identical(capture(fn, d), expected)
  expect_true(any(grepl("(6 others)", expected, fixed = TRUE)))
  levels(d$category)[c(1L, 20L)] <- c("", "(blank)")
  expect_identical(capture(lv.data.frame, d), capture(fn, d))
})

test_that("inspection cross-tabulations pass only their selected columns to counting", {
  d <- dplyr::group_by(tibble::tibble(a = c("a", "b", "a"), b = c(1L, 1L, 2L),
                                        unused = c("x", "y", "z")), unused)
  draw <- function() cli::ansi_strip(utils::capture.output(suppressMessages(lv(d, count = c("a", "b")))))
  expected <- draw()
  original <- dplyr::count
  local_mocked_bindings(count = function(x, ...) {
    if (all(c("a", "b", "unused") %in% names(x))) stop("counted through unrelated inspection columns")
    original(x, ...)
  }, .package = "dplyr")
  expect_identical(draw(), expected)
  expect_identical(dplyr::group_vars(d), "unused")
})

test_that("inspection cross-tabulations reuse a common formatted share", {
  d <- data.frame(a = letters[1:6], b = rep(c("first", "second"), 3L), c = rep(1:3, 2L))
  fn <- lv.data.frame
  environment(fn) <- list2env(list(sprintf = function(fmt, ...) {
    if (identical(fmt, "%.1f%%") && length(list(...)[[1L]]) == nrow(d))
      stop("formatted the same inspection percentage for every row")
    base::sprintf(fmt, ...)
  }), parent = environment(fn))
  draw <- function(f) cli::ansi_strip(utils::capture.output(suppressMessages(f(d, count = c("a", "b", "c")))))
  expect_identical(draw(fn), draw(lv.data.frame))
})

test_that("long character frequency listings render only labels shown", {
  d <- data.frame(label = paste0("term_", 1:35))
  f <- lv.data.frame
  environment(f) <- list2env(list(as.character = function(x, ...) {
    if (length(x) == 35L && is.call(substitute(x)) &&
        identical(substitute(x)[[1L]], quote(.label_blank)))
      stop("formatted all hidden character frequencies")
    base::as.character(x, ...)
  }), parent = environment(f))
  do_print <- function(fn, x) cli::ansi_strip(capture.output(suppressMessages(fn(x))))
  seen <- do_print(f, d)
  expect_identical(seen, do_print(lv.data.frame, d))
  expect_true(any(grepl("(21 others)", seen, fixed = TRUE)))
})

test_that("complete text inspection tables avoid missing flags", {
  d <- data.frame(x = rep(letters[1:3], 3L), y = rep(NA_character_, 9L))
  f <- lv.data.frame
  environment(f) <- list2env(list(all = function(..., na.rm = FALSE) {
    args <- as.list(substitute(list(...)))[-1L]
    if (identical(args, alist(is.na(x))) && identical(get("x", parent.frame()), d$x))
      stop("masked a complete inspection text column")
    base::all(..., na.rm = na.rm)
  }), parent = environment(f))
  render <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(render(f), render(lv.data.frame))
})

test_that("character inspection avoids flagging absent blanks", {
  d <- data.frame(grp = c("one", "two", "two"), x = c("v1", "v2", "v2"))
  f <- lv.data.frame
  environment(f) <- list2env(list("%in%" = function(x, table) {
    if (length(x) > 1L && identical(table, "") && !"" %in% x)
      stop("checked every inspection label for absent blanks")
    base::"%in%"(x, table)
  }), parent = environment(f))
  render <- function(fn, value) cli::ansi_strip(capture.output(suppressMessages(fn(value))))
  expect_identical(render(f, d), render(lv.data.frame, d))
  d$x[1L] <- ""
  expect_identical(render(f, d), render(lv.data.frame, d))
})

test_that("distinct inspection labels need no numeric regrouping", {
  d <- data.frame(a = c(1.25, 2.25, 8.5), b = rep("v", 3L))
  f <- lv.data.frame
  id <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x) {
    if (identical(x, d$a)) stop("regrouped unique numeric inspection labels")
    id(x)
  }, .package = "vctrs")
  text <- cli::ansi_strip(capture.output(suppressMessages(f(d, count = "a"))))
  expect_true(any(grepl("1.25", text, fixed = TRUE)))
  expect_true(any(grepl("8.5", text, fixed = TRUE)))
})

test_that("sorted numeric frequency keys keep the original observed vector", {
  fn <- lv.data.frame
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (!missing(i) && identical(substitute(x), quote(values)) &&
        identical(substitute(i), quote(observed)) && identical(i, seq_along(x))) stop("unnecessary [ in lv.data.frame")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(fn))
  d <- data.frame(x = rep(c(1, 2, 5, 7), 20L), y = rep(c(6, NA, 3, Inf), 20L))
  draw <- function(f) capture.output(suppressMessages(f(d)))
  expect_identical(draw(fn), draw(lv))
})

test_that("single distinct numeric inspection values avoid a duplicate mask", {
  fn <- lv.data.frame
  environment(fn) <- list2env(list("duplicated" = function(x, ...) {
    if (identical(substitute(x), quote(ids)) && attr(x, "n") == 1L) stop("unnecessary duplicated in lv.data.frame")
    base::duplicated(x, ...)
  }), parent = environment(fn))
  d <- data.frame(a = rep(3.5, 800L), b = rep(NaN, 800L))
  draw <- function(f) capture.output(suppressMessages(f(d)))
  expect_identical(draw(fn), draw(lv))
})

test_that("logical inspection frequencies share their observed flags", {
  fn <- lv.data.frame
  checks <- 0L
  environment(fn) <- list2env(list(">" = function(e1, e2) {
    if (identical(substitute(e1), quote(counts)) && length(e1) == 2L) checks <<- checks + 1L
    base::">"(e1, e2)
  }), parent = environment(fn))
  d <- data.frame(flag = rep(c(TRUE, NA, FALSE), 50L))
  draw <- function(f) capture.output(suppressMessages(f(d)))
  expect_identical(draw(fn), draw(lv))
  expect_identical(checks, 1L)
})

test_that("missing ordinary inspection strings are removed from the dictionary", {
  fn <- lv.data.frame
  environment(fn) <- list2env(list("is.na" = function(x) {
    if (identical(substitute(x), quote(x)) && is.character(x) && length(x) == 400L &&
        any(vapply(sys.calls(), function(call) identical(call[[1L]], quote(.get_levels)), logical(1)))) stop("unnecessary is.na in lv.data.frame")
    base::is.na(x)
  }), parent = environment(fn))
  d <- data.frame(code = rep(c("a", "é", "", NA_character_), 100L))
  run <- function(f) capture.output(suppressMessages(f(d)))
  expect_identical(run(fn), run(lv))
})

test_that("repeated display values size inspection duplicate tracking to observed keys", {
  fn <- lv.data.frame
  environment(fn) <- list2env(list("duplicated" = function(x, ..., nmax = NA_integer_) {
    if (identical(substitute(x), quote(index)) && length(x) > 3L && !identical(nmax, attr(x, "n"))) stop("unexpected duplicated in lv.data.frame")
    base::duplicated(x, ..., nmax = nmax)
  }), parent = environment(fn))
  d <- expand.grid(value = c(1, 1 + .Machine$double.eps, 8), group = letters[1:6], stringsAsFactors = FALSE)
  run <- function(f) cli::ansi_strip(capture.output(suppressMessages(f(d, count = c("value", "group")))))
  expect_identical(run(fn), run(lv.data.frame))
  d$value[] <- 5
  expect_identical(run(fn), run(lv.data.frame))
})

test_that("distinct character frequency listings use one count per key", {
  fn <- lv.data.frame
  environment(fn) <- list2env(list("match" = function(x, table, ...) {
    if (identical(substitute(table), quote(valid)) && is.character(x) && length(x) >= 50L && !anyNA(x) && (length(table) == length(x) || length(table) == 1L)) stop("unexpected match in lv.data.frame")
    base::match(x, table, ...)
  }), parent = environment(fn))
  d <- data.frame(id = sprintf("k%03d", seq_len(130L)))
  run <- function(f, d) cli::ansi_strip(capture.output(suppressMessages(f(d))))
  expect_identical(run(fn, d), run(lv.data.frame, d))
  d$id[] <- "same"
  expect_identical(run(fn, d), run(lv.data.frame, d))
  d$id[1L] <- NA_character_
  expect_identical(run(fn, d), run(lv.data.frame, d))
})

test_that("Preview only the smallest displayed high cardinality numeric values", {
  x <- c(9500:1, NA_integer_, rep(77L, 10L))
  d <- data.frame(measure = x)
  draw <- function(f) capture.output(suppressMessages(f(d)))
  inspection <- lv.data.frame
  environment(inspection) <- list2env(list(sort = function(x, ..., partial = NULL) {
    in_summary <- any(vapply(sys.calls(), function(call) {
      identical(call[[1L]], quote(.get_levels)) || identical(call[[1L]], quote(.lv_one))
    }, logical(1)))
    if (in_summary && length(x) == 9500L && is.null(partial))
      stop("sorted all inspection values for a preview")
    base::sort(x, ..., partial = partial)
  }), parent = environment(inspection))
  expect_identical(draw(inspection), draw(lv.data.frame))
  expect_true(any(grepl("9492 more", draw(inspection), fixed = TRUE)))
})

test_that("Discover global dataset hints without evaluating active or lazy bindings", {
  active_name <- "UtilsR_lv_hint_active"
  lazy_name <- "UtilsR_lv_hint_lazy"
  plain_name <- "UtilsR_lv_hint_plain"
  keys <- c(active_name, lazy_name, plain_name)
  env <- globalenv()
  expect_false(any(rlang::env_has(env, keys)))
  withr::defer(rm(list = keys, envir = env))
  reads <- 0L
  makeActiveBinding(active_name, function() {
    reads <<- reads + 1L
    data.frame(a = 1L)
  }, env)
  delayedAssign(lazy_name, {
    reads <- reads + 1L
    data.frame(b = 2L)
  }, eval.env = environment(), assign.env = env)
  assign(plain_name, data.frame(c = 3L), envir = env)
  hint <- .lv_dataset_hint()
  expect_identical(reads, 0L)
  expect_match(unname(hint), plain_name, fixed = TRUE)
})

test_that("Use the next default dataset when a global candidate fails", {
  env <- new.env(parent = emptyenv())
  makeActiveBinding("data", function() stop("default binding unavailable"), env)
  env[["data_all"]] <- data.frame(x = 1:3)
  f <- .lv_default_data
  environment(f) <- list2env(list(globalenv = function() env), parent = environment(f))
  expect_identical(f(), env[["data_all"]])
})

test_that("Keep a single numeric NA or NaN out of the observed frequencies", {
  tables <- list()
  local_mocked_bindings(pr_table = function(data, ...) {
    if ("cum" %in% names(data)) tables[[length(tables) + 1L]] <<- data
    invisible(NULL)
  })
  for (x in c(NA_real_, NaN)) {
    invisible(capture.output(suppressMessages(lv(data.frame(value = x)))))
  }
  expect_length(tables, 2L)
  for (d in tables) {
    expect_identical(d$cum, "")
    expect_identical(d$pct, "100.0%")
    expect_true(is.na(d$value))
  }
})

test_that("Extreme inspection deviations reuse scalar bounds", {
  d <- data.frame(x = seq(-1, 1, length.out = 25L) * 1e200)
  f <- lv.data.frame
  environment(f) <- list2env(list(is.finite = function(x) {
    if (identical(substitute(x), quote(x)) && length(x) == 25L)
      stop("built a row-sized standard-deviation finiteness mask")
    base::is.finite(x)
  }), parent = environment(f))
  out <- cli::ansi_strip(capture.output(suppressMessages(f(d, x))))
  line <- grep("Mean (SD)", out, value = TRUE, fixed = TRUE)
  expect_length(line, 1L)
  expect_false(grepl("Inf", line, fixed = TRUE))
})

test_that("Large constant inspection columns avoid a unique value vector", {
  d <- data.frame(x = rep.int(3.25, 9000L))
  f <- lv.data.frame
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(col_data)) && length(x) > 8192L)
      stop("hashed a constant inspected numeric column")
    base::unique(x, ...)
  }), parent = environment(f))
  expected <- capture.output(suppressMessages(lv(d, x)))
  expect_identical(capture.output(suppressMessages(f(d, x))), expected)
})

test_that("One constant numeric frequency uses the known row count", {
  d <- data.frame(x = rep.int(1.5, 3000L), y = rep.int(Inf, 3000L))
  show <- function() cli::ansi_strip(capture.output(suppressMessages(lv(d))))
  expected <- show()
  original <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.numeric(x) && length(x) == nrow(d)) stop("hashed one constant numeric frequency")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(show(), expected)
  expect_true(any(grepl("3,000", expected, fixed = TRUE)))
})

test_that("Logical inspection levels are read without deduplicating the column", {
  d <- data.frame(value = rep(c(TRUE, FALSE, NA), 700L))
  f <- lv.data.frame
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (is.logical(x) && length(x) >= 1024L) stop("deduplicated an inspected logical column")
    base::unique(x, ...)
  }), parent = environment(f))
  show <- function(fn, d) cli::ansi_strip(capture.output(suppressMessages(fn(d))))
  expect_identical(show(f, d), show(lv.data.frame, d))
  d$value[d$value %in% FALSE] <- NA
  expect_identical(show(f, d), show(lv.data.frame, d))
})

test_that("Empty text preview rows preserve real blank labels", {
  f <- lv.data.frame
  environment(f) <- list2env(list("%in%" = function(x, table) {
    if (identical(table, "") && is.character(x) && length(x) == 3L)
      stop("matched all empty text labels through a dictionary")
    base::"%in%"(x, table)
  }), parent = environment(f))
  show <- function(fn, d) cli::ansi_strip(capture.output(suppressMessages(fn(d))))
  d <- data.frame(letter = rep(c("", "a", "b"), 7L))
  expect_identical(show(f, d), show(lv.data.frame, d))
  d$letter[d$letter == "b"] <- "(blank)"
  expect_identical(show(f, d), show(lv.data.frame, d))
})

test_that("Uniform inspection text uses its first level throughout", {
  d <- data.frame(x = rep.int(enc2utf8("\u5355\u4e00\u7c7b"), 4000L))
  f <- lv.data.frame
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (length(x) == nrow(d) && identical(substitute(x), quote(x)) && is.character(x))
      stop("deduplicated all copies of one inspection label")
    base::unique(x, ...)
  }), parent = environment(f))
  run <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(run(f), run(lv.data.frame))
})

test_that("Descending distinct inspection values display the same low-end preview", {
  d <- data.frame(measure = 9000:1)
  f <- lv.data.frame
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(col_data)) && length(x) == nrow(d))
      stop("collected distinct keys for a descending inspection preview")
    base::unique(x, ...)
  }), parent = environment(f))
  run <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(run(f), run(lv.data.frame))
  expect_true(any(grepl("8992 more", run(f), fixed = TRUE)))
})

test_that("Compact integer frequencies preserve missing counts and negative labels", {
  d <- data.frame(value = rep(c(1L, -3L, -2L, 1L, NA_integer_), 360L))
  run <- function() capture.output(suppressMessages(lv(d)))
  expected <- run()
  original <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(x)) && is.integer(x) && length(x) == nrow(d))
      stop("hashed compact integer inspection frequencies")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), expected)
})

test_that("Sorted numerical codes in inspection are counted by their run sizes", {
  codes <- rep(c(-23.25, 0, 5.125, 422.5), c(900L, 261L, 650L, 1100L))
  d <- data.frame(value = codes)
  draw <- function(fn = lv) capture.output(suppressMessages(fn(d)))
  want <- draw()
  legacy <- lv.data.frame
  environment(legacy) <- list2env(list(getNamespaceExports = function(ns) {
    setdiff(base::getNamespaceExports(ns), "vec_run_sizes")
  }), parent = environment(legacy))
  expect_identical(draw(legacy), want)
  if ("vec_run_sizes" %in% getNamespaceExports("vctrs")) {
    group <- vctrs::vec_group_id
    local_mocked_bindings(vec_group_id = function(x, ...) {
      if (identical(substitute(x), quote(x)) && identical(x, codes))
        stop("hashed ordered numerical inspection frequencies")
      group(x, ...)
    }, .package = "vctrs")
  }
  expect_identical(draw(), want)
})

test_that("Inspection previews for long sorted repeated integers skip a row dictionary", {
  d <- data.frame(x = rep(seq_len(14L), each = 650L))
  f <- lv.data.frame
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(col_data)) && length(x) == nrow(d))
      stop("deduplicated every ordered inspection observation")
    base::unique(x, ...)
  }), parent = environment(f))
  capture <- function(fn) capture.output(fn(d))
  expect_identical(capture(f), capture(lv.data.frame))
})

test_that("Native sorted inspection groups report exact group cardinality without hashing", {
  skip_if_not_installed("gtsummary")
  d <- data.frame(id = seq_len(1260L), value = rep(c("a", "b"), 630L))
  f <- lv.data.frame
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(by_values)) && length(x) == nrow(d))
      stop("deduplicated sorted inspection group identities")
    base::unique(x, ...)
  }), parent = environment(f))
  expect_error(f(d, group = "id"), "1260 distinct values")
})

test_that("Chronological Date summaries retain previews without hashing the entire column", {
  day <- as.Date("2024-01-01") + seq_len(1450L)
  d <- data.frame(day = day)
  f <- lv.data.frame
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (inherits(x, "Date") && length(x) == length(day)) stop("hashed consecutive Date levels")
    base::unique(x, ...)
  }), parent = environment(f))
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Inspection count tables reuse exact unclassed integer identifiers", {
  n <- 1200L
  d <- data.frame(id = c(-599:599, NA_integer_), grp = rep(c("A", "B"), n / 2), flag = TRUE)
  render <- function(f) {
    table <- NULL
    environment(f) <- list2env(list(pr_table = function(data, ...) {
      table <<- data
      invisible(character())
    }), parent = environment(f))
    invisible(capture.output(suppressMessages(f(d, count = names(d)))))
    table
  }
  expected <- render(lv.data.frame)
  f <- lv.data.frame
  environment(f) <- list2env(list(as.character = function(x, ...) {
    if (identical(substitute(x), quote(value)) && is.integer(x) && length(x) == n)
      stop("converted exact inspection count keys to text")
    base::as.character(x, ...)
  }), parent = environment(f))
  actual <- render(f)
  expect_identical(actual, expected)
  expect_identical(actual$id, d$id)
  expect_identical(actual$n, rep.int("1", n))
})

test_that("Inspection previews reuse run sizes for sorted integer rows", {
  d <- data.frame(x = rep(seq.int(-100L, 100L, by = 4L), each = 165L))
  f <- lv.data.frame
  environment(f) <- list2env(list(which = function(x, ...) {
    if ("vec_run_sizes" %in% getNamespaceExports("vctrs") &&
        identical(substitute(x), quote(col_data[-1L] != col_data[-n])))
      stop("gathered adjacent rows for an integer inspection preview")
    base::which(x, ...)
  }), parent = environment(f))
  show <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(show(f), show(lv.data.frame))
})

test_that("Decreasing numeric group identifiers retain the inspection limit count", {
  n <- 1420L
  d <- data.frame(id = seq.int(n, 1L), value = 3)
  f <- lv.data.frame
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(by_values)) && length(x) == n)
      stop("hashed decreasing inspection grouping keys")
    base::unique(x, ...)
  }), parent = environment(f))
  expect_error(f(d, group = id), "1420 distinct values")
})

test_that("Chronological repeated Date summaries preserve distinct days", {
  day <- as.Date("2024-01-01") + rep(seq_len(1200L), rep(c(2L, 3L), 600L))
  d <- data.frame(day = day)
  f <- lv.data.frame
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (inherits(x, "Date") && length(x) == length(day)) stop("hashed repeated chronological Dates")
    base::unique(x, ...)
  }), parent = environment(f))
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Long double inspection previews agree with their sorted distinct values", {
  x <- rep(seq(0, 88, by = .25), each = 25L)
  d <- data.frame(x = x)
  f <- lv.data.frame
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(col_data)) && is.double(x) && length(x) == nrow(d))
      stop("hashed a long ordered double preview")
    base::unique(x, ...)
  }), parent = environment(f))
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Reversed Date previews retain chronological values", {
  d <- data.frame(day = as.Date("2024-01-01") + rep(800:1, each = 3L))
  f <- lv.data.frame
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (inherits(x, "Date") && length(x) == nrow(d)) stop("hashed reversed date preview values")
    base::unique(x, ...)
  }), parent = environment(f))
  run <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(run(f), run(lv.data.frame))
})

test_that("Descending numeric previews keep smaller distinct values first", {
  d <- data.frame(x = rep(seq(50.5, -50.5, by = -.5), each = 44L))
  f <- lv.data.frame
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(col_data)) && length(x) == nrow(d))
      stop("hashed decreasing repeated numeric preview values")
    base::unique(x, ...)
  }), parent = environment(f))
  run <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(run(f), run(lv.data.frame))
})

test_that("Ordered dates use consecutive frequencies", {
  d <- data.frame(day = as.Date(rep(c(-600, -2, 13, 63.5), c(940, 281, 301, 720)),
                                origin = "1970-01-01"))
  legacy <- lv.data.frame
  environment(legacy) <- list2env(list(getNamespaceExports = function(ns) {
    setdiff(base::getNamespaceExports(ns), "vec_run_sizes")
  }), parent = environment(legacy))
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  want <- draw(legacy)
  count <- dplyr::count
  local_mocked_bindings(count = function(x, ...) {
    if ("value" %in% names(x) && identical(x[["value"]], d[["day"]]))
      stop("grouped the complete ordered Date vector")
    count(x, ...)
  }, .package = "dplyr")
  expect_identical(draw(lv.data.frame), want)
})

test_that("Ordered repeated text previews keep C locale label order", {
  d <- data.frame(value = rep(c("A", "z", "\u00e9"), c(750L, 380L, 650L)))
  fn <- lv.data.frame
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(x)) && identical(x, d[["value"]]))
      stop("deduplicated all inspection text")
    base::unique(x, ...)
  }), parent = environment(fn))
  draw <- function(f) capture.output(suppressMessages(f(d)))
  expect_identical(draw(fn), draw(lv.data.frame))
})

test_that("Decreasing numerical codes use consecutive inspection frequencies", {
  codes <- rep(c(422.5, 5.125, 0, -23.25), c(900L, 261L, 650L, 1100L))
  d <- data.frame(value = codes)
  draw <- function() capture.output(suppressMessages(lv(d)))
  expected <- draw()
  group <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(x)) && identical(x, codes))
      stop("hashed ordered decreasing inspection frequencies")
    group(x, ...)
  }, .package = "vctrs")
  expect_identical(draw(), expected)
})

test_that("Complete native calendar columns avoid an all-missing summary scan", {
  d <- data.frame(day = as.Date(rep(c(10L, 40L), each = 560L), origin = "1970-01-01"),
                  g = rep(c(TRUE, FALSE), 560L))
  f <- lv.data.frame
  environment(f) <- list2env(list(all = function(..., na.rm = FALSE) {
    args <- as.list(substitute(list(...)))[-1L]
    if (length(args) && identical(args[[1L]], quote(is.na(x)))) {
      column <- get("x", envir = parent.frame(), inherits = FALSE)
      if (inherits(column, "Date") && length(column) == nrow(d))
        stop("checked each native date for the all-missing summary path")
    }
    base::all(..., na.rm = na.rm)
  }), parent = environment(f))
  draw <- function(fn) capture.output(suppressMessages(fn(d, group = g)))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Ordered calendar frequencies avoid a full grouping table", {
  origin <- as.POSIXct("2021-11-07 04:00:00", tz = "UTC")
  time <- structure(as.numeric(origin) + rep(c(12600, 9000, 5400), c(500L, 480L, 360L)),
                    class = c("POSIXct", "POSIXt"), tzone = "America/New_York")
  inputs <- list(rev(time), time, as.Date(rep(c(1078, 909, -8), each = 480L), origin = "1970-01-01"))
  draw <- function(values) capture.output(suppressMessages(lv(data.frame(value = values))))
  expected <- lapply(inputs, draw)
  count <- dplyr::count
  local_mocked_bindings(count = function(x, ...) {
    if ("value" %in% names(x) && inherits(x[["value"]], c("Date", "POSIXct")) && nrow(x) >= 1024L)
      stop("grouped the full ordered calendar column")
    count(x, ...)
  }, .package = "dplyr")
  expect_identical(lapply(inputs, draw), expected)
})

test_that("Ordered timestamp and duration inspection keeps exact display levels", {
  x <- rep(c(8612.5, 154, -17), c(355L, 510L, 420L))
  vals <- list(structure(x, class = c("POSIXct", "POSIXt"), tzone = "America/New_York"),
               as.difftime(rev(x), units = "mins"))
  f <- lv.data.frame
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(x)) && inherits(x, c("POSIXct", "difftime")) && length(x) >= 1024L)
      stop("hashed every ordered time level in an inspection summary")
    base::unique(x, ...)
  }), parent = environment(f))
  run <- function(fn, value) capture.output(suppressMessages(fn(data.frame(value = value))))
  for (value in vals) expect_identical(run(f, value), run(lv.data.frame, value))
})

test_that("Complete inspection counts format shares without selecting every row", {
  d <- data.frame(x = c(NA, NA, 0, 1, 2, 3), g = rep(c("left", "right"), each = 3L))
  f <- lv.data.frame
  environment(f) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(!empty)) && length(x) && all(x))
      stop("selected every complete inspection share")
    base::which(x, ...)
  }), parent = environment(f))
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Inspection patterns that match every variable retain the original columns", {
  d <- data.frame(value = 1:4, group = c("X", "Y", "X", "Y"))
  f <- lv.data.frame
  environment(f) <- list2env(list(`[` = function(x, i, j, ...) {
    if (!missing(j) && identical(substitute(j), quote(matched)) && all(j))
      stop("copied every inspection column after a complete pattern match")
    call <- sys.call()
    call[[1L]] <- base::`[`
    eval(call, parent.frame())
  }), parent = environment(f))
  draw <- function(fn) capture.output(suppressMessages(fn(d, pattern = ".")))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Compact factor inspection tables retain observed counts and row percentages", {
  d <- expand.grid(first = factor(c("Z", "A"), levels = c("A", "unused", "Z")),
                   second = ordered(c("low", "high"), levels = c("high", "low", "none")))
  d <- d[rep(1:4, c(950L, 1300L, 880L, 1240L)), , drop = FALSE]
  draw <- function() capture.output(suppressMessages(lv(d, count = c(first, second))))
  want <- draw()
  count <- dplyr::count
  local_mocked_bindings(count = function(x, ...) {
    if (nrow(x) == nrow(d)) stop("counted every original inspection stratum in dplyr")
    count(x, ...)
  }, .package = "dplyr")
  expect_identical(draw(), want)
})

test_that("Small factor inspection dictionaries establish the cross-tabulation limit", {
  d <- data.frame(row = factor(rep(c("A", "B"), each = 20L), levels = c("B", "unused", "A")),
                  col = ordered(rep(c("one", "two"), 20L), levels = c("one", "two", "extra")))
  draw <- function() capture.output(suppressMessages(lv(d, count = c(row, col))))
  want <- draw()
  distinct <- dplyr::n_distinct
  local_mocked_bindings(n_distinct = function(...) {
    x <- list(...)[[1L]]
    if (is.factor(x) && length(x) == 4L) stop("checked distinct cells despite the known factor limit")
    distinct(...)
  }, .package = "dplyr")
  expect_identical(draw(), want)
})

test_that("Complete continuous inspection data reuse the summary missing count", {
  d <- data.frame(value = seq_len(1200L) / 7)
  f <- lv.data.frame
  environment(f) <- list2env(list(anyNA = function(x, ...) {
    if (identical(substitute(x), quote(col_data)) && is.numeric(x))
      stop("checked continuous inspection missingness again")
    base::anyNA(x, ...)
  }), parent = environment(f))
  read <- function(fn) cli::ansi_strip(utils::capture.output(suppressMessages(fn(d))))
  expect_identical(read(f), read(lv.data.frame))
})

test_that("Ordered integer inspection quartiles retain the exact console text", {
  run <- function(x) cli::ansi_strip(utils::capture.output(suppressMessages(lv(data.frame(score = x)))))
  x <- rep(seq_len(3000L), each = 3L)
  expected <- list(run(x), run(rev(x)))
  quantile <- stats::quantile
  local_mocked_bindings(quantile = function(x, ...) {
    if (length(x) == 9000L) stop("sorted the complete integer inspection column")
    quantile(x, ...)
  }, .package = "stats")
  expect_identical(list(run(x), run(rev(x))), expected)
})

test_that("Inspection factor category bounds do not hash the complete count columns", {
  k <- sprintf("label%03d", 1:100)
  d <- data.frame(group = factor(rep("g", 100L)), name = factor(k))
  before <- utils::capture.output(lv(d, count = c("group", "name")))
  original <- dplyr::n_distinct
  local_mocked_bindings(n_distinct = function(...) {
    args <- list(...)
    if (length(args) == 1L && is.factor(args[[1L]]) && nlevels(args[[1L]]) == 100L)
      stop("hashed the bounded inspection factor categories")
    original(...)
  }, .package = "dplyr")
  after <- utils::capture.output(lv(d, count = c("group", "name")))
  expect_identical(after, before)

  missing <- rbind(d, data.frame(group = factor("g"), name = factor(NA_character_, levels = k)))
  expect_message(utils::capture.output(lv(missing, count = c("group", "name"))),
                 "more than 100 categories")
})

test_that("Compact factor counts produce identical inspection cross-tables without a pivot", {
  d <- data.frame(row = ordered(rep(c("B", "B", "A"), 1600L),
                                levels = c("A", "unused", "B")),
                  col = factor(rep(c("Total", "", ""), 1600L),
                               levels = c("", "unused", "Total")))
  baseline <- lv.data.frame
  environment(baseline) <- list2env(list(.factor_cell_counts = function(...) NULL),
                                   parent = environment(baseline))
  run <- function(fn) utils::capture.output(fn(d, count = c("row", "col")))
  ref <- run(baseline)
  local_mocked_bindings(pivot_wider = function(...) stop("pivoted compact factor counts"),
                        .package = "tidyr")
  expect_identical(run(lv.data.frame), ref)
})

test_that("Unordered compact integer inspection quartiles preserve the console output", {
  x <- rep(c(88:43, 91:111), length.out = 8300L)
  run <- function() cli::ansi_strip(utils::capture.output(suppressMessages(lv(data.frame(score = x)))))
  ref <- run()
  f <- stats::quantile
  local_mocked_bindings(quantile = function(x, ...) {
    if (identical(substitute(x), quote(x)) && length(x) == 8300L)
      stop("partially sorted compact integer inspection quartiles")
    f(x, ...)
  }, .package = "stats")
  expect_identical(run(), ref)
})

test_that("Inspection previews reuse the known missing count for logical levels", {
  d <- data.frame(value = rep(c(FALSE, FALSE, TRUE, NA), 330L))
  f <- lv.data.frame
  environment(f) <- list2env(list(is.na = function(x) {
    if (is.logical(x) && length(x) == nrow(d))
      stop("built a logical level mask after counting missing entries")
    base::is.na(x)
  }), parent = environment(f))
  run <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(run(f), run(lv.data.frame))
})

test_that("Constant factor cells do not need tuple division", {
  d <- data.frame(a = factor(rep(1:4, each = 1500L)),
                  b = ordered(rep(letters[1:5], 1200L)),
                  c = factor(rep.int("held", 6000L)),
                  d = ordered(rep.int("batch", 6000L)))
  want <- .factor_cell_counts(d, names(d), "n")
  fn <- .factor_cell_counts
  environment(fn) <- list2env(list("%/%" = function(x, y) {
    if (identical(y, 1L)) stop("divided cell IDs for a constant factor")
    base::`%/%`(x, y)
  }), parent = environment(fn))
  expect_identical(fn(d, names(d), "n"), want)
  expect_identical(as.integer(want$c), rep.int(1L, 20L))
  expect_s3_class(want$d, "ordered")
})

test_that("Logical inspection endpoints establish both observed values", {
  flags <- c(FALSE, rep(c(NA, TRUE, FALSE), 430L), TRUE)
  d <- data.frame(flag = flags)
  fn <- lv.data.frame
  environment(fn) <- list2env(list(sum = function(x, ..., na.rm = FALSE) {
    in_preview <- any(vapply(sys.calls(), function(call) {
      identical(call[[1L]], quote(.get_levels))
    }, logical(1L)))
    if (in_preview && identical(x, flags) && na.rm)
      stop("counted flags to rediscover both observed levels")
    base::sum(x, ..., na.rm = na.rm)
  }), parent = environment(fn))
  expected <- capture_lv(lv.data.frame(d))
  actual <- capture_lv(fn(d))
  get_summary <- function(x) Filter(function(z) "n_unique" %in% names(z), x$tables)[[1L]]
  expect_identical(get_summary(actual), get_summary(expected))
  expect_identical(get_summary(actual)$n_unique, 2L)
})

test_that("Complete packed factor tables skip building a subset of occupied cells", {
  d <- data.frame(a = factor(rep(c("b", "a"), 2048L)), b = ordered(rep(c(2, 2, 1, 1), 1024L)))
  expected <- .factor_cell_counts(d, names(d), "n")
  count <- .factor_cell_counts
  environment(count) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(counts > 0L))) stop("collected the occupied cells of a full table")
    base::which(x, ...)
  }), parent = environment(count))
  expect_identical(count(d, names(d), "n"), expected)
  expect_identical(expected$n, rep.int(1024L, 4L))
  d$b <- ordered(rep.int(1L, nrow(d)), levels = 1:2)
  expect_identical(.factor_cell_counts(d, names(d), "n")$n, c(2048L, 2048L))
})

test_that("Packed cells validate shared native factor observations once", {
  x <- factor(rep(c("no", "yes"), 2500L))
  d <- vctrs::new_data_frame(list(a = x, b = x, c = x))
  count <- .factor_cell_counts
  scans <- 0L
  environment(count) <- list2env(list(anyNA = function(x, ...) {
    if (length(x) == 5000L) scans <<- scans + 1L
    base::anyNA(x, ...)
  }), parent = environment(count))
  expected <- .factor_cell_counts(d, names(d), "n")
  expect_identical(count(d, names(d), "n"), expected)
  expect_identical(scans, 1L)
  d$c[[5000L]] <- NA
  expect_null(count(d, names(d), "n"))
})

test_that("Aliased varying factors count their common cells as one factor", {
  n <- 6000L
  value <- ordered(rep(c("B", "A", "C", "B"), length.out = n),
                   levels = c("C", "unused", "B", "A"))
  constant <- factor(rep("site", n))
  d <- vctrs::new_data_frame(list(a = value, site = constant, b = value, c = value))
  fn <- .factor_cell_counts
  environment(fn) <- list2env(list(tabulate = function(bin, nbins = max(1L, bin, na.rm = TRUE)) {
    if (nbins > nlevels(value)) stop("allocated a factor cell space for the same varying column")
    base::tabulate(bin, nbins)
  }), parent = environment(fn))
  expected <- .factor_cell_counts(d, names(d), "n")
  result <- fn(d, names(d), "n")
  expect_identical(result, expected)
  expect_identical(result[["n"]], c(1500L, 3000L, 1500L))
})

test_that("Large inspection dictionaries use observed counts to choose table layout", {
  d <- data.frame(a = ordered(rep(c("L1", "L8", NA), 500L),
                                levels = paste0("L", seq_len(160L))),
                  b = factor(rep(c("Y", "X"), 750L)))
  f <- lv.data.frame
  environment(f) <- list2env(list(anyNA = function(x, ...) {
    if (identical(substitute(x), quote(tally$row_codes)))
      stop("rescanned inspection category codes after tallying the table")
    base::anyNA(x, ...)
  }), parent = environment(f))
  run <- function(fn) capture_lv(fn(d, count = c(a, b)))[["tables"]]
  expect_identical(run(f), run(lv.data.frame))
})

test_that("Partial factor aliases count only independent cell keys", {
  n <- 4800L
  item <- ordered(rep(sprintf("v%02d", seq_len(40L)), length.out = n))
  cohort <- factor(rep(c("A", "B", "A"), length.out = n))
  d <- vctrs::new_data_frame(list(a = item, group = cohort, b = item))
  out <- .factor_cell_counts(d, names(d), "n")
  expected <- dplyr::count(d, a, group, b)
  expect_identical(out, as.list(expected))
  expect_identical(sum(out[["n"]]), n)
})

test_that("Positive cross-tabulation cells bypass the zero formatting mask", {

  d <- data.frame(a = rep(letters[1:3], 24L), b = rep(c("x", "y"), each = 36L))
  f <- lv.data.frame
  environment(f) <- list2env(list("==" = function(e1, e2) {
    if (identical(substitute(e1), quote(n)) && length(e1) >= 3L && min(e1) > 0L &&
        identical(e2, 0L)) stop("allocated a zero mask for fully populated table cells")
    base::`==`(e1, e2)
  }), parent = environment(f))
  draw <- function(fn) cli::ansi_strip(capture.output(suppressMessages(fn(d, count = c("a", "b")))))
  expect_identical(draw(f), draw(lv.data.frame))

})

test_that("Character frequency preparation uses the established missing count", {
  v <- rep(c("present", "", "Unknown"), 430L)
  v[17L] <- NA_character_
  d <- data.frame(value = v)
  f <- lv.data.frame
  environment(f) <- list2env(list(anyNA = function(x, ...) {
    if (identical(substitute(x), quote(x)) && identical(x, v) &&
        any(vapply(sys.calls(), function(cl) identical(cl[[1L]], quote(.lv_frequencies)), logical(1L)))) {
      stop("performed redundant work")
    }
    base::anyNA(x, ...)
  }), parent = environment(f))
  run <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(run(f), run(lv.data.frame))
})

test_that("Coded missing labels with no collision avoid rebuilding a factor dictionary", {
  x <- factor(c("a", "b", NA, "b"), exclude = NULL)
  f <- lv.data.frame
  environment(f) <- list2env(list(make.unique = function(names, ...) {
    if (identical(substitute(names), quote(c(old[!is.na(old)], "<NA>"))))
      stop("performed redundant work")
    base::make.unique(names, ...)
  }), parent = environment(f))
  draw <- function(fn, v) capture.output(suppressMessages(fn(data.frame(value = v))))
  expect_identical(draw(f, x), draw(lv.data.frame, x))
})

test_that("Ordered native time spans use consecutive inspection frequencies", {
  d <- data.frame(value = as.difftime(rep(c(-2, 0, 5.5), c(500L, 400L, 420L)), units = "hours"))
  run <- function() capture.output(suppressMessages(lv(d)))
  expected <- run()
  original <- dplyr::count
  local_mocked_bindings(count = function(x, ...) {
    if ("value" %in% names(x) && identical(x$value, d$value)) stop("performed redundant work")
    original(x, ...)
  }, .package = "dplyr")
  expect_identical(run(), expected)
})

test_that("Group inspection renders the source group labels once", {
  d <- data.frame(g = factor(rep(c("a", "b"), 20L)), x = seq_len(40L))
  f <- lv.data.frame
  calls <- 0L
  environment(f) <- list2env(list(as.character = function(x, ...) {
    if (identical(x, d$g) && identical(substitute(x), quote(by)) ||
        identical(x, d$g) && identical(substitute(x), quote(x))) {
      calls <<- calls + 1L
      if (calls > 1L) stop("performed redundant work")
    }
    base::as.character(x, ...)
  }), parent = environment(f))
  expect_identical(suppressMessages(f(d, group = g)$table_body),
                   suppressMessages(lv(d, group = g)$table_body))
})

test_that("Unordered consecutive text blocks keep their sorted inspection levels", {
  values <- rep(c("zebra", "apricot", "beta"), each = 480L)
  d <- data.frame(v = values)
  f <- lv.data.frame
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(x, values)) stop("performed redundant work")
    base::unique(x, ...)
  }), parent = environment(f))
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Wholly missing native text has no observed levels to deduplicate", {
  values <- rep.int(NA_character_, 1290L)
  f <- lv.data.frame
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(x, values)) stop("performed redundant work")
    base::unique(x, ...)
  }), parent = environment(f))
  d <- data.frame(v = values)
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Factor inspection reuses its compact count summary in the listing", {
  v <- factor(rep(c("a", NA, "z", "a"), 440L), exclude = NULL)
  v[2L] <- NA
  is.na(v)[5L] <- TRUE
  d <- data.frame(x = v)
  f <- lv.data.frame
  scans <- 0L
  original <- .factor_tally
  environment(f) <- list2env(list(.factor_tally = function(x) {
    if (length(x) == length(v)) {
      scans <<- scans + 1L
      if (scans > 1L) stop("performed redundant work")
    }
    original(x)
  }), parent = environment(f))
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Ordered numeric group limits reuse the proven distinct count", {
  d <- data.frame(id = seq.int(1300L, 1L), value = seq_len(1300L))
  f <- lv.data.frame
  environment(f) <- list2env(list("is.na" = function(x, ...) {
    if (identical(substitute(x), quote(distinct)) && length(x) == nrow(d)) stop("performed redundant work")
    base::"is.na"(x, ...)
  }), parent = environment(f))
  expect_error(f(d, group = id), "1300 distinct values")
})

test_that("Factor group headers reuse observed code counts including missing rows", {
  values <- ordered(rep(c("high", NA, "low"), 410L), levels = c("low", "unused", "high"))
  d <- data.frame(group = values, value = rep(c(1, 5, 8), 410L))
  draw <- function(fn) capture.output(suppressMessages(fn(d, group = "group")))
  f <- lv.data.frame
  environment(f) <- list2env(list("unique" = function(x, ...) {
    if (identical(substitute(x), quote(by_values)) && length(x) == nrow(d)) stop("performed redundant work")
    base::"unique"(x, ...)
  }), parent = environment(f))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Ordered numeric level listings reverse distinct codes without sorting again", {
  withr::local_options(list(dplyr.legacy_locale = TRUE, lifecycle_verbosity = "quiet"))
  d <- data.frame(value = seq(1501.5, 1.5, by = -1))
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  f <- lv.data.frame
  environment(f) <- list2env(list("unique" = function(x, ...) {
    if (identical(substitute(x), quote(x)) && length(x) == nrow(d) && any(vapply(sys.calls(), function(cl) identical(cl[[1L]], quote(.get_levels)), logical(1L)))) stop("performed redundant work")
    base::"unique"(x, ...)
  }), parent = environment(f))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Integer64 inspection spreads find their center without slicing the source", {
  skip_if_not_installed("bit64")
  x <- bit64::as.integer64("9007199254740992") + bit64::as.integer64(c(seq_len(31L), NA))
  d <- data.frame(x = x)
  f <- lv.data.frame
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(observed)) && inherits(x, "integer64")) stop("performed redundant work")
    base::"min"(x, ...)
  }), parent = environment(f))
  run <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(run(f), run(lv.data.frame))
})

test_that("Compact survey intervals reuse their one-based distribution bins", {
  x <- rep(c(2L, 1L, 5L, 12L, 18L, 26L, 14L, 101L, 41L, 22L, 25L, 89L), 800L)
  d <- data.frame(x = x)
  f <- lv.data.frame
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(observed)) && is.integer(x) && length(x) == nrow(d)) stop("performed redundant work")
    base::"-"(x, ...)
  }), parent = environment(f))
  view <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(view(f), view(lv.data.frame))
})

test_that("Rule out uniform inspection percentages from differing endpoints", {
  f <- lv.data.frame
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(x)) && length(x) > 1L && isTRUE(x[[1L]] != x[[length(x)]]) &&
        any(vapply(sys.calls(), function(cl) identical(cl[[1L]], quote(.fmt_pct)), logical(1)))) stop("performed redundant work")
    base::"min"(x, ...)
  }), parent = environment(f))
  d <- data.frame(id = rep(sprintf("L%03d", 1:110), times = 1:110))
  draw <- function(fn) capture.output(fn(d, count = "id"))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Skip dictionary building for wholly missing long numeric previews", {
  f <- lv.data.frame
  environment(f) <- list2env(list("unique" = function(x, ...) {
    if (identical(substitute(x), quote(col_data))) stop("performed redundant work")
    base::"unique"(x, ...)
  }), parent = environment(f))
  d <- data.frame(value = rep(c(NA_real_, NaN), 4200L))
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Use sorted numeric runs for repeated inspection levels", {
  f <- lv.data.frame
  environment(f) <- list2env(list("unique" = function(x, ...) {
    if (identical(substitute(x), quote(x)) && length(x) == nrow(d)) stop("performed redundant work")
    base::"unique"(x, ...)
  }), parent = environment(f))
  skip_if_not("vec_run_sizes" %in% getNamespaceExports("vctrs"))
  d <- data.frame(value = rep(c(-2.5, 0, 0.25, 3.5), each = 450L))
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Use a single integer offset for compact inspection frequencies", {
  f <- lv.data.frame
  environment(f) <- list2env(list("+" = function(e1, e2) {
    if (identical(substitute(e1), quote(x - low))) stop("performed redundant work")
    base::"+"(e1, e2)
  }), parent = environment(f))
  d <- data.frame(value = rep(c(-3L, 0L, NA_integer_, 1L), 390L))
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Keep dense integer inspection frequencies in bin order", {
  f <- lv.data.frame
  environment(f) <- list2env(list("which" = function(x, ...) {
    if (identical(substitute(x), quote(counts > 0L))) stop("performed redundant work")
    base::"which"(x, ...)
  }), parent = environment(f))
  d <- data.frame(value = rep(c(-2L, 1L, NA_integer_, -1L, 0L), 350L))
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Reuse observed totals for a single text level with missing values", {
  f <- lv.data.frame
  environment(f) <- list2env(list("match" = function(x, ...) {
    if (identical(substitute(x), quote(x)) && identical(substitute(list(...))[[2L]], quote(valid))) stop("performed redundant work")
    base::"match"(x, ...)
  }), parent = environment(f))
  d <- data.frame(value = rep(c("recorded", NA_character_, "recorded"), 490L))
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Probe reverse ordering before negating integer quartile inputs", {
  f <- lv.data.frame
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(x)) && length(x) == nrow(d)) stop("performed redundant work")
    base::"-"(x, ...)
  }), parent = environment(f))
  d <- data.frame(value = rep(51:1, 168L))
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Use direct cell coordinates for contiguous cross-table factor axes", {
  f <- lv.data.frame
  environment(f) <- list2env(list("match" = function(x, ...) {
    if (identical(substitute(x), quote(row_codes)) || identical(substitute(x), quote(col_codes))) stop("performed redundant work")
    base::"match"(x, ...)
  }), parent = environment(f))
  d <- data.frame(row = factor(rep(c("a", "b", "c"), 2000L)),
                  col = factor(rep(c("u", "v"), 3000L)))
  run <- function(fn) capture.output(fn(d, count = c("row", "col")))
  expect_identical(run(f), run(lv.data.frame))
})

test_that("Extract uniformly parenthesized percentage cells in one pass", {
  f <- lv.data.frame
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(pct)) && identical(substitute(i), quote(parenthesized)) && length(i) && all(i)) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(key = c(rep("a", 88), rep("b", 3), rep("c", 7), "Unknown", NA))
  report <- function(fn) capture_reports(fn(d))[[2L]]
  expect_identical(report(f)[["_styles"]], report(lv.data.frame)[["_styles"]])
})

test_that("Defer special highlight exclusions until an explicit NA level appears", {
  f <- lv.data.frame
  environment(f) <- list2env(list("rep.int" = function(x, times) {
    if (identical(substitute(times), quote(length(rows_special)))) stop("performed redundant work")
    base::"rep.int"(x, times)
  }), parent = environment(f))
  d <- data.frame(key = c(rep("a", 88), rep("b", 3), rep("c", 7), "Unknown", NA))
  report <- function(fn) capture_reports(fn(d))[[2L]]
  actual <- report(f)
  expect_identical(actual[["_styles"]], report(lv.data.frame)[["_styles"]])
  expect_identical(filled_labels(actual, "#BBDEFB"), "Unknown")
})

test_that("Skip row masks for uniform inspection percentages", {
  f <- lv.data.frame
  environment(f) <- list2env(list("is.na" = function(x, ...) {
    if (identical(substitute(x), quote(x)) && length(x) == 1L && isTRUE(x == 50) && is.numeric(x)) stop("performed redundant work")
    base::"is.na"(x, ...)
  }), parent = environment(f))
  d <- data.frame(value = rep(c("low", "high"), 1024L))
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Keep plain double observations intact for inspection spread", {
  f <- lv.data.frame
  environment(f) <- list2env(list("as.numeric" = function(x, ...) {
    if (identical(substitute(x), quote(x)) && is.double(x) && length(x) == nrow(d)) stop("performed redundant work")
    base::"as.numeric"(x, ...)
  }), parent = environment(f))
  d <- data.frame(value = as.double(1:2500))
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Reject ascending inspection level scans from descending endpoints", {
  f <- lv.data.frame
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(x)) && length(x) == nrow(d)) stop("performed redundant work")
    base::"is.unsorted"(x, ...)
  }), parent = environment(f))
  d <- data.frame(value = 2000:1)
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Check label repetition before resolving text inspection runs", {
  f <- lv.data.frame
  environment(f) <- list2env(list("getNamespaceExports" = function(x, ...) {
    if (identical(substitute(x), quote("vctrs"))) stop("performed redundant work")
    base::"getNamespaceExports"(x, ...)
  }), parent = environment(f))
  d <- data.frame(value = paste0("case", 1:2048))
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Use the complete sorted date dictionary for a single observed date", {
  f <- lv.data.frame
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(ordered_days))) stop("performed redundant work")
    base::"is.unsorted"(x, ...)
  }), parent = environment(f))
  d <- data.frame(value = rep(as.Date("2023-02-04"), 1200L))
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Keep the existing eight value preview of long numeric columns", {
  f <- lv.data.frame
  environment(f) <- list2env(list("head" = function(x, ...) {
    if (identical(substitute(x), quote(unique_values)) && length(x) == 8L) stop("performed redundant work")
    utils::"head"(x, ...)
  }), parent = environment(f))
  d <- data.frame(value = seq_len(9000L))
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Pass plain double previews to numeric summaries unchanged", {
  f <- lv.data.frame
  environment(f) <- list2env(list("as.numeric" = function(x, ...) {
    if (identical(substitute(x), quote(observed))) stop("performed redundant work")
    base::"as.numeric"(x, ...)
  }), parent = environment(f))
  d <- data.frame(value = seq(0, 1, length.out = 2048L))
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Use the original integer observations to check decreasing quartile order", {
  f <- lv.data.frame
  environment(f) <- list2env(list("-" = function(e1, e2) {
    if (identical(substitute(e1), quote(x)) && missing(e2) && length(e1) == nrow(d)) stop("performed redundant work")
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  }), parent = environment(f))
  d <- data.frame(value = 9000:1)
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Translate integer inspection bins by the preceding value", {
  f <- lv.data.frame
  environment(f) <- list2env(list("+" = function(e1, e2) {
    if (identical(substitute(e1), quote(observed - low))) stop("performed redundant work")
    if (missing(e2)) base::"+"(e1) else base::"+"(e1, e2)
  }), parent = environment(f))
  d <- data.frame(value = rep(31:80, 200L))
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Use occupied histogram indices directly for one based inspection levels", {
  f <- lv.data.frame
  environment(f) <- list2env(list("as.integer" = function(x, ...) {
    if (identical(substitute(x), quote(low - 1 + used))) stop("performed redundant work")
    base::"as.integer"(x, ...)
  }), parent = environment(f))
  d <- data.frame(value = rep(c(1L, 3L, 9L, NA_integer_), 600L))
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Reuse known missing totals in console frequency lists", {
  f <- lv.data.frame
  environment(f) <- list2env(list("sum" = function(x, ...) {
    if (identical(substitute(x), quote(n))) stop("performed redundant work")
    base::"sum"(x, ...)
  }), parent = environment(f))
  d <- data.frame(value = rep(c("red", "blue", NA_character_), 600L))
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Skip grouping empty observed text dictionaries", {
  f <- lv.data.frame
  environment(f) <- list2env(list("match" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("performed redundant work")
    base::"match"(x, ...)
  }), parent = environment(f))
  d <- data.frame(value = rep(NA_character_, 2000L))
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(draw(f), draw(lv.data.frame))
})

test_that("Keep both logical frequencies without subsetting a complete pair", {
  f <- lv.data.frame
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(counts)) && !missing(i) && identical(substitute(i), quote(observed))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(value = rep(c(TRUE, FALSE, NA), 600L))
  draw <- function(fn) capture.output(suppressMessages(fn(d)))
  expect_identical(draw(f), draw(lv.data.frame))
})
