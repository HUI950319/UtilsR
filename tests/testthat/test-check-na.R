# Special-value counts of check_na() and lv(): whole-word patterns, each
# value counted once.

# The tables reach the console only as gt objects; record the data each
# gt::gt() call receives.
capture_gt_data <- function(expr) {
  seen <- list()
  gt_orig <- gt::gt
  testthat::local_mocked_bindings(
    gt = function(data, ...) {
      seen[[length(seen) + 1L]] <<- data
      gt_orig(data, ...)
    },
    .package = "gt"
  )
  invisible(utils::capture.output(suppressMessages(expr)))
  seen
}

# Source notes are added after all styles; retain the fully constructed table.
capture_gt_table <- function(expr) {
  seen <- NULL
  note_orig <- gt::tab_source_note
  testthat::local_mocked_bindings(
    tab_source_note = function(data, ...) {
      seen <<- note_orig(data, ...)
      seen
    },
    .package = "gt"
  )
  invisible(utils::capture.output(suppressMessages(expr)))
  seen
}

special_values_data <- function() {
  data.frame(
    region = c("Regional", "National", "Canada", "Local", "Distant", "Local"),
    status = c("NA", "n/a", "Unknown", "Alive", "Blank(s)", ""),
    combo = c("Unknown/NA", "Not available", "missing data", "ok", NA,
              "unknown / n/a"),
    stage = factor(c("I", "II", "Unknown", "Unknown", "II", "I"),
                   levels = c("I", "II", "Unknown", "NA's")),
    stringsAsFactors = FALSE
  )
}

expected_special <- c(region = 0, status = 5, combo = 4, stage = 2)

test_that("check_na counts special values as whole words, once per value", {
  seen <- capture_gt_data(check_na(special_values_data(), show_all = TRUE))
  tab <- seen[[1L]]
  counts <- stats::setNames(
    as.numeric(sub(" .*", "", tab$special_combined)), tab$variable
  )
  expect_equal(counts[names(expected_special)], expected_special)
})

test_that("lv counts special values as whole words, once per value", {
  seen <- capture_gt_data(lv(special_values_data()))
  tab <- Filter(function(x) "n_special" %in% names(x), seen)[[1L]]
  counts <- stats::setNames(as.numeric(tab$n_special), tab$vars)
  expect_equal(counts[names(expected_special)], expected_special)
})

test_that("check_na returns its gt table visibly after inspecting selected columns", {
  data <- data.frame(a = c(1, NA), b = c("ok", "Unknown"))
  attr(data, "source") <- "original"
  before <- data
  seen <- capture_gt_data(result <- withVisible(check_na(data, a)))

  expect_s3_class(result$value, "gt_tbl")
  expect_true(result$visible)
  expect_identical(result$value[["_data"]]$variable, "a")
  expect_identical(seen[[1L]]$variable, "a")
  expect_identical(data, before)
})

test_that("check_na returns NULL invisibly when selected columns have no issues", {
  data <- data.frame(a = c(1, NA), b = c("ok", "ok"))
  seen <- capture_gt_data(result <- withVisible(check_na(data, b)))

  expect_null(result$value)
  expect_false(result$visible)
  expect_length(seen, 0L)
})

test_that("check_na inspects renamed selections without changing the input", {
  data <- data.frame(a = c(1, NA), b = c("ok", "Unknown"))
  seen <- capture_gt_data(result <- check_na(data, renamed = a))

  expect_identical(seen[[1L]]$variable, "renamed")
  expect_identical(seen[[1L]]$missing_combined, "1 (50.0%)")
  expect_s3_class(result, "gt_tbl")
})

test_that("check_na does not expand unmatched selections to every column", {
  data <- data.frame(a = c(1, NA), b = c("ok", "Unknown"))
  selected <- capture_gt_data(result <- check_na(data, dplyr::starts_with("absent")))
  patterned <- capture_gt_data(check_na(data, pattern = "^absent"))

  expect_length(selected, 0L)
  expect_length(patterned, 0L)
  expect_null(result)
})

test_that("check_na selects grouped inputs across all rows", {
  data <- dplyr::group_by(data.frame(group = c("A", "B"), x = c(1, NA)), group)
  all <- capture_gt_data(result <- check_na(data, show_all = TRUE))
  selected <- capture_gt_data(check_na(data, x, show_all = TRUE))

  expect_setequal(all[[1L]]$variable, c("group", "x"))
  expect_identical(selected[[1L]]$variable, "x")
  expect_identical(selected[[1L]]$missing_combined, "1 (50.0%)")
  expect_s3_class(result, "gt_tbl")
})

test_that("check_na returns empty inputs without constructing percentages", {
  inputs <- list(data.frame(x = numeric()), data.frame(row.names = 1:2),
                 data.frame())
  for (data in inputs) {
    for (show_all in c(FALSE, TRUE)) {
      seen <- capture_gt_data(result <- withVisible(check_na(data, show_all = show_all)))
      expect_null(result$value)
      expect_false(result$visible)
      expect_length(seen, 0L)
    }
  }
})

test_that("check_na rejects ambiguous column names before pattern selection", {
  data <- data.frame(a = c(1, NA), b = c("ok", "Unknown"))
  for (bad_names in list(c("x", "x"), c("x", ""), c("x", NA_character_))) {
    names(data) <- bad_names
    expect_error(capture_gt_data(check_na(data, pattern = ".")),
                 "unique, non-empty column names")
  }
})

test_that("check_na rejects multidimensional selected columns", {
  data <- data.frame(good = c(1, NA), matrix = I(matrix(NA_real_, 2, 2)))
  expect_error(capture_gt_data(check_na(data, show_all = TRUE)), "one-dimensional")
  seen <- capture_gt_data(check_na(data, good))
  expect_identical(seen[[1L]]$missing_combined, "1 (50.0%)")
})

test_that("check_na validates show_all as a non-missing logical scalar", {
  for (value in list(NA, NULL, c(TRUE, FALSE), 1)) {
    expect_error(check_na(data.frame(x = 1), show_all = value),
                 "single non-missing logical")
  }
})

test_that("check_na counts whitespace-only and whitespace-normalized markers", {
  values <- c("", " ", "\t", "\r\n", "Not  available", "not\tavailable",
              "Unknown / N/A", "Canada", NA_character_)
  data <- data.frame(text = values, factor = factor(values))
  seen <- capture_gt_data(check_na(data, show_all = TRUE))

  expect_identical(seen[[1L]]$special_combined, rep("7 (77.8%)", 2L))
  expect_identical(seen[[1L]]$missing_combined, rep("1 (11.1%)", 2L))
})

test_that("lv uses the same whitespace-normalized special-value counts", {
  data <- data.frame(text = c(" ", "\t", "Not  available", "ok", NA_character_),
                     factor = factor(c("", "\r\n", "not\tavailable", "ok", NA)))
  seen <- capture_gt_data(lv(data))
  tab <- Filter(function(x) "n_special" %in% names(x), seen)[[1L]]

  expect_equal(as.numeric(tab$n_special), c(3, 3))
})

unicode_special_values_data <- function() {
  words <- c("na\u00efve", "NA\u00cfVE", "na\u00efve T cells", "Canada", "NACT",
             "Unknown", "N/A", "Blank(s)", "missing data")
  spaces <- c("\u00a0", "\u202f", "\u2007", "\u0085", "\u3000",
              "not\u00a0available", "ok", "ok", NA_character_)
  data.frame(words = words, word_factor = factor(words),
             spaces = spaces, space_factor = factor(spaces))
}

test_that("check_na respects Unicode words and whitespace", {
  seen <- capture_gt_data(check_na(unicode_special_values_data(), show_all = TRUE))
  tab <- seen[[1L]]
  counts <- stats::setNames(tab$special_combined, tab$variable)
  missing <- stats::setNames(tab$missing_combined, tab$variable)

  expect_identical(unname(counts[c("words", "word_factor")]), rep("4 (44.4%)", 2L))
  expect_identical(unname(counts[c("spaces", "space_factor")]), rep("6 (66.7%)", 2L))
  expect_identical(unname(missing[c("spaces", "space_factor")]), rep("1 (11.1%)", 2L))
})

test_that("lv uses the same Unicode special-value semantics", {
  seen <- capture_gt_data(lv(unicode_special_values_data()))
  tab <- Filter(function(x) "n_special" %in% names(x), seen)[[1L]]
  counts <- stats::setNames(as.numeric(tab$n_special), tab$vars)

  expect_equal(unname(counts[c("words", "word_factor")]), c(4, 4))
  expect_equal(unname(counts[c("spaces", "space_factor")]), c(6, 6))
})

spss_special_values_data <- function() {
  codes <- list(marker = "Unknown", blank = "", both = c("Unknown", ""))
  as.data.frame(lapply(codes, function(code) {
    structure(c("Unknown", "", NA_character_, "ok", "Unknown"),
              class = c("haven_labelled_spss", "haven_labelled", "vctrs_vctr",
                        "character"), na_values = code)
  }))
}

test_that("check_na counts SPSS user missings only as missing values", {
  data <- spss_special_values_data()
  expect_identical(unname(vapply(data, function(x) sum(is.na(x)), integer(1))),
                   c(3L, 2L, 4L))
  seen <- capture_gt_data(result <- check_na(data, show_all = TRUE))
  tab <- seen[[1L]]
  special <- stats::setNames(tab$special_combined, tab$variable)
  missing <- stats::setNames(tab$missing_combined, tab$variable)

  expect_identical(unname(special[names(data)]),
                   c("1 (20.0%)", "2 (40.0%)", "0 (0.0%)"))
  expect_identical(unname(missing[names(data)]),
                   c("3 (60.0%)", "2 (40.0%)", "4 (80.0%)"))
  expect_s3_class(result, "gt_tbl")
})

test_that("lv excludes SPSS user missings from special-value counts", {
  seen <- capture_gt_data(lv(spss_special_values_data()))
  tab <- Filter(function(x) "n_special" %in% names(x), seen)[[1L]]

  expect_equal(as.numeric(tab$n_special), c(1, 2, 0))
  expect_equal(as.numeric(tab$n_na), c(3, 2, 4))
})

test_that("check_na rounds percentages only when formatting them", {
  for (case in list(c(6L, 13L, "46.2"), c(1L, 26L, "3.8"))) {
    count <- as.integer(case[[1L]])
    n <- as.integer(case[[2L]])
    data <- data.frame(missing = c(rep(NA_real_, count), rep(1, n - count)),
                       special = c(rep("Unknown", count), rep("ok", n - count)))
    seen <- capture_gt_data(check_na(data))
    tab <- seen[[1L]]
    expected <- paste0(count, " (", case[[3L]], "%)")

    expect_identical(tab$missing_combined[tab$variable == "missing"], expected)
    expect_identical(tab$special_combined[tab$variable == "special"], expected)
  }
})

test_that("check_na assigns severity styles using unrounded proportions", {
  n <- 100000L
  data <- data.frame(
    missing_medium = c(rep(NA_real_, 20001L), rep(1, n - 20001L)),
    missing_high = c(rep(NA_real_, 50001L), rep(1, n - 50001L)),
    missing_rare = c(NA_real_, rep(1, n - 1L)),
    special_medium = c(rep("Unknown", 10001L), rep("ok", n - 10001L)),
    special_high = c(rep("Unknown", 30001L), rep("ok", n - 30001L)),
    special_rare = c("Unknown", rep("ok", n - 1L))
  )
  tab <- capture_gt_table(check_na(data))
  fills <- function(variable, column) {
    row <- match(variable, tab[["_data"]]$variable)
    styles <- tab[["_styles"]]
    cells <- styles$styles[styles$colname == column & styles$rownum == row]
    unlist(lapply(cells, function(x) x[["cell_fill"]][["color"]]),
           use.names = FALSE)
  }

  expect_identical(fills("missing_medium", "missing_combined"), "#FFCC80")
  expect_identical(fills("missing_high", "missing_combined"), "#FFCDD2")
  expect_identical(fills("missing_rare", "missing_combined"), "#FFF176")
  # Special-value fills darken with severity.
  expect_identical(fills("special_medium", "special_combined"), "#BBDEFB")
  expect_identical(fills("special_high", "special_combined"), "#90CAF9")
  expect_identical(fills("special_rare", "special_combined"), "#E3F2FD")
})

test_that("check_na validates pattern as NULL or one non-missing string", {
  data <- data.frame(a = c(1, NA), b = c("ok", "Unknown"))
  invalid <- list(NA_character_, character(), c("^a$", "^b$"), 1, TRUE,
                  factor("a"), list("a"))
  for (pattern in invalid) {
    expect_error(capture_gt_data(check_na(data, pattern = pattern)),
                 "single non-missing character string")
  }
})

test_that("check_na retains empty patterns and pattern precedence", {
  data <- data.frame(a = c(1, NA), b = c("ok", "Unknown"))
  expect_warning(
    all <- capture_gt_data(check_na(data, dplyr::starts_with("absent"), pattern = "")),
    "selection in `...` is ignored"
  )
  expect_warning(
    selected <- capture_gt_data(result <- check_na(data, a, pattern = "^b$")),
    "selection in `...` is ignored"
  )

  expect_setequal(all[[1L]]$variable, names(data))
  expect_identical(selected[[1L]]$variable, "b")
  expect_s3_class(result, "gt_tbl")
  expect_no_warning(capture_gt_data(check_na(data, pattern = "^b$")))
})

test_that("check_na reports invalid pattern regular expressions", {
  data <- data.frame(a = c(1, NA), b = c("ok", "Unknown"))
  for (pattern in c("(", "a{2")) {
    expect_error(capture_gt_data(check_na(data, pattern = pattern)),
                 "must be a valid regular expression")
  }
})

test_that("check_na distinguishes affected variables from missing cells", {
  data <- data.frame(missing = c(NA, NA, 3, 4),
                     special = c("Unknown", "Unknown", "ok", "ok"),
                     complete = 1:4)
  tab <- capture_gt_table(check_na(data))
  subtitle <- as.character(tab[["_heading"]][["subtitle"]])

  expect_match(subtitle, "*4* observations, *3* variables", fixed = TRUE)
  expect_match(subtitle, "*1* variables with missing values", fixed = TRUE)
  expect_match(subtitle, "*1* variables with special values", fixed = TRUE)
  html <- gt::as_raw_html(tab)
  expect_match(html, "2 missing values (16.67%)", fixed = TRUE)
  expect_match(html, "2 special values (16.67%)", fixed = TRUE)
})

test_that("check_na explains its severity shading under the table", {
  data <- data.frame(missing = c(NA, 2), special = c("Unknown", "ok"))
  tab <- capture_gt_table(check_na(data))
  note <- paste(unlist(tab[["_source_notes"]]), collapse = " ")

  expect_match(note, "missing values >0-20% yellow, >20-50% orange, >50% red",
               fixed = TRUE)
  expect_match(note, "special values >0-10%, >10-30%, >30% light to dark blue",
               fixed = TRUE)
})

# Load only the inspection sources in a fresh process: load_all() would preload
# Imports and hide missing S3 registrations. Installed checks use the namespace.
inspect_in_fresh_r <- function(data, entry = "check_na") {
  files <- c(script = tempfile(fileext = ".R"), input = tempfile(fileext = ".rds"),
             output = tempfile(fileext = ".rds"))
  on.exit(unlink(files), add = TRUE)
  saveRDS(data, files[["input"]])
  writeLines(c(
    "local({",
    "  args <- commandArgs(TRUE)",
    "  .libPaths(strsplit(args[[5L]], .Platform[['path.sep']], fixed = TRUE)[[1L]])",
    "  ns <- asNamespace('UtilsR')",
    "  e <- ns",
    "  if (file.exists(args[[1L]])) {",
    "    e <- new.env(parent = ns)",
    "    sys.source(args[[1L]], e)",
    "    if (args[[4L]] == 'lv') {",
    "      sys.source(file.path(dirname(args[[1L]]), 'lv.R'), e)",
    "      registerS3method('lv', 'data.frame', e[['lv.data.frame']], envir = ns)",
    "    }",
    "  }",
    "  seen <- list()",
    "  original <- gt::gt",
    "  testthat::local_mocked_bindings(gt = function(data, ...) {",
    "    seen[[length(seen) + 1L]] <<- data",
    "    original(data, ...)",
    "  }, .package = 'gt')",
    "  before <- c(haven = 'haven' %in% loadedNamespaces(),",
    "              bit64 = 'bit64' %in% loadedNamespaces())",
    "  available <- length(find.package('bit64', quiet = TRUE)) > 0L",
    "  data <- readRDS(args[[2L]])",
    "  f <- if (args[[4L]] == 'lv') getExportedValue('UtilsR', 'lv') else e[['check_na']]",
    "  error <- NULL",
    "  returned <- NULL",
    "  output <- capture.output(tryCatch(suppressMessages({",
    "    returned <- if (args[[4L]] == 'lv') f(data) else f(data, show_all = TRUE)",
    "  }), error = function(cnd) { error <<- conditionMessage(cnd) }))",
    "  saveRDS(list(before = before, available = available, error = error,",
    "               tables = seen, returned = returned), args[[3L]])",
    "})"
  ), files[["script"]])
  source <- normalizePath(testthat::test_path("..", "..", "R", "na.R"),
                          winslash = "/", mustWork = FALSE)
  executable <- file.path(R.home("bin"), if (.Platform$OS.type == "windows")
    "Rscript.exe" else "Rscript")
  previous_tests <- Sys.getenv("R_TESTS", unset = NA_character_)
  Sys.unsetenv("R_TESTS")
  on.exit(if (is.na(previous_tests)) Sys.unsetenv("R_TESTS") else
    Sys.setenv(R_TESTS = previous_tests), add = TRUE)
  output <- system2(executable,
    c("--vanilla", shQuote(files[["script"]]), shQuote(source),
      shQuote(files[["input"]]), shQuote(files[["output"]]), entry,
      shQuote(paste(.libPaths(), collapse = .Platform$path.sep))),
    stdout = TRUE, stderr = TRUE)
  if (!is.null(attr(output, "status")) || !file.exists(files[["output"]])) {
    stop(paste(output, collapse = "\n"))
  }
  readRDS(files[["output"]])
}

test_that("inspection registers SPSS methods in a fresh R process", {
  data <- spss_special_values_data()
  data$numeric <- structure(c(1, 9, NA_real_, 1, 1),
    class = c("haven_labelled_spss", "haven_labelled", "vctrs_vctr", "double"),
    na_values = 9)
  for (entry in c("check_na", "lv")) {
    result <- inspect_in_fresh_r(data, entry)
    expect_false(result$before[["haven"]])
    expect_null(result$error)
    if (!is.null(result$error)) next
    if (entry == "check_na") {
      tab <- result$tables[[1L]]
      counts <- stats::setNames(tab$missing_combined, tab$variable)
      expect_identical(unname(counts[names(data)]),
                       c("3 (60.0%)", "2 (40.0%)", "4 (80.0%)", "2 (40.0%)"))
      expect_s3_class(result$returned, "gt_tbl")
    } else {
      tab <- Filter(function(x) "n_na" %in% names(x), result$tables)[[1L]]
      expect_equal(as.numeric(tab$n_na), c(3, 2, 4, 2))
      expect_equal(as.numeric(tab$n_special), c(1, 2, 0, 0))
    }
  }
})

test_that("inspection registers integer64 methods in a fresh R process", {
  # IEEE negative zero is bit64's NA sentinel; ordinary zero is integer64 zero.
  data <- structure(list(x = structure(c(0, -0.0, 0), class = "integer64")),
                    class = "data.frame", row.names = c(NA_integer_, -3L))
  for (entry in c("check_na", "lv")) {
    result <- inspect_in_fresh_r(data, entry)
    expect_false(result$before[["bit64"]])
    if (!result$available) {
      expect_match(result$error, "bit64")
    } else {
      expect_null(result$error)
      if (!is.null(result$error)) next
      if (entry == "check_na") {
        expect_identical(result$tables[[1L]]$missing_combined, "1 (33.3%)")
        expect_s3_class(result$returned, "gt_tbl")
      } else {
        tab <- Filter(function(x) "n_na" %in% names(x), result$tables)[[1L]]
        expect_equal(as.numeric(tab$n_na), 1)
      }
    }
  }
})

test_that("check_na handles totals above the integer limit", {
  # Shared column storage keeps this valid 2.2-billion-cell fixture compact.
  n <- 2000000L
  p <- 1100L
  data <- structure(stats::setNames(rep(list(rep(NA_real_, n)), p),
                                    paste0("V", seq_len(p))),
                    class = "data.frame", row.names = c(NA_integer_, -n))
  tab <- capture_gt_table(check_na(data))
  note <- paste(unlist(tab[["_source_notes"]]), collapse = " ")

  expect_identical(tab[["_data"]]$missing_combined[[1L]], "2000000 (100.0%)")
  expect_match(note, "2200000000 missing values (100.00%)", fixed = TRUE)
  expect_match(note, "0 special values (0.00%)", fixed = TRUE)
  expect_match(note, "out of 2200000000 total data points", fixed = TRUE)
})

test_that("inspection preserves factors with unused and missing levels", {
  data <- data.frame(
    ordered = ordered(c("ok", "Unknown", NA, "Unknown"),
                      levels = c("ok", "Unknown", "", "unused")),
    na_level = factor(c("ok", NA, "ok", NA),
                      levels = c("ok", NA, "Unknown"), exclude = NULL)
  )
  before <- data
  seen <- capture_gt_data(result <- check_na(data, show_all = TRUE))
  counts <- stats::setNames(seen[[1L]]$special_combined, seen[[1L]]$variable)

  expect_identical(unname(counts[names(data)]), c("2 (50.0%)", "0 (0.0%)"))
  expect_s3_class(result, "gt_tbl")
  expect_identical(data, before)
  tab <- Filter(function(x) "n_special" %in% names(x),
                capture_gt_data(lv(data["ordered"])))[[1L]]
  expect_equal(as.numeric(tab$n_special), 2)
  expect_identical(data, before)
})

test_that("check_na distinguishes small positive percentages from zero", {
  n <- 20000L
  data <- data.frame(
    missing_rare = c(NA, rep("ok", n - 1L)),
    missing_near = c(rep(NA, 19L), rep("ok", n - 19L)),
    missing_at = c(rep(NA, 20L), rep("ok", n - 20L)),
    special_rare = c("Unknown", rep("ok", n - 1L)),
    special_near = c(rep("Unknown", 19L), rep("ok", n - 19L)),
    special_at = c(rep("Unknown", 20L), rep("ok", n - 20L)),
    clean = rep("ok", n)
  )
  tab <- capture_gt_table(result <- check_na(data, show_all = TRUE))
  missing <- stats::setNames(tab[["_data"]]$missing_combined, tab[["_data"]]$variable)
  special <- stats::setNames(tab[["_data"]]$special_combined, tab[["_data"]]$variable)
  expected <- c("1 (<0.1%)", "19 (<0.1%)", "20 (0.1%)", "0 (0.0%)")

  expect_identical(unname(missing[c("missing_rare", "missing_near", "missing_at", "clean")]),
                   expected)
  expect_identical(unname(special[c("special_rare", "special_near", "special_at", "clean")]),
                   expected)
  expect_s3_class(result, "gt_tbl")
  expect_true(grepl("1 (&lt;0.1%)", gt::as_raw_html(tab), fixed = TRUE))
})

test_that("check_na formats tiny summary proportions and their boundaries", {
  n <- 100000L
  for (marker in c(NA_character_, "Unknown")) {
    kind <- if (is.na(marker)) "missing" else "special"
    for (count in c(0L, 1L, 6L, 10L)) {
      data <- data.frame(x = c(rep(marker, count), rep("ok", n - count)))
      tab <- capture_gt_table(check_na(data, show_all = TRUE))
      note <- paste(unlist(tab[["_source_notes"]]), collapse = " ")
      pct <- if (count == 0L) "0.00%" else if (count < 10L) "<0.01%" else "0.01%"
      expected <- sprintf("%d %s values (%s)", count, kind, pct)

      expect_match(note, expected, fixed = TRUE)
      expect_true(grepl(sub("<", "&lt;", expected, fixed = TRUE),
                        gt::as_raw_html(tab), fixed = TRUE))
    }
  }
})

extended_special_values_data <- function() {
  values <- c("Blanks", "Unknowns", "Not applicable", "not  stated",
              "Not reported", "NULL", "?", "-", "...", "None", "nullable",
              "3.5", "-1", "Unknown primary site", "ok", NA_character_)
  data.frame(text = values, factor = factor(values))
}

test_that("check_na recognizes plural and extended built-in markers", {
  seen <- capture_gt_data(check_na(extended_special_values_data(), show_all = TRUE))

  # Ten markers plus a category that contains "Unknown"; None, nullable,
  # numbers and NA are not special.
  expect_identical(seen[[1L]]$special_combined, rep("10 (62.5%)", 2L))
})

test_that("lv uses the extended built-in markers", {
  seen <- capture_gt_data(lv(extended_special_values_data()))
  tab <- Filter(function(x) "n_special" %in% names(x), seen)[[1L]]

  expect_equal(as.numeric(tab$n_special), c(10, 10))
})

test_that("check_na special replaces the built-in markers", {
  data <- data.frame(text = c("None", "NONE", "not  stated", "Unknown", "", "ok", NA),
                     stringsAsFactors = TRUE)
  count <- function(special) {
    seen <- capture_gt_data(check_na(data, special = special, show_all = TRUE))
    seen[[1L]]$special_combined
  }

  expect_identical(count(NULL), "3 (42.9%)")
  expect_identical(count("^none$"), "2 (28.6%)")
  expect_identical(count(c("^none$", "\\bnot stated\\b")), "3 (42.9%)")
  expect_identical(count(character()), "0 (0.0%)")
  expect_identical(count("^$"), "1 (14.3%)")
})

test_that("check_na matches custom regular expressions independently", {
  cases <- list(
    list(values = c("aa", "abab", "AA", "ab", "ok", NA_character_),
         special = c("^(a)\\1$", "^(ab)\\1$"), count = "3 (50.0%)"),
    list(values = c("aa", "bb", "AA", "ab", "ok", NA_character_),
         special = c("^(?<same>a)\\k<same>$", "^(?<same>b)\\k<same>$"),
         count = "3 (50.0%)"),
    list(values = c("beta", "BETA", "ok", "no", NA_character_),
         special = c("(*UTF)^beta$", "^ok$"), count = "3 (60.0%)"),
    list(values = c("aa", "AA", "beta", "no", NA_character_),
         special = c("(?x)^aa$ # trailing comment", "^beta$"),
         count = "3 (60.0%)"),
    list(values = c("aa", "AA", "b b", "bb", "ok", NA_character_),
         special = c("(?x-i)^a a$", "^b b$"), count = "2 (33.3%)"),
    list(values = c("na", "NA", "\u00e9na", "\u4e2dna", "ok", NA_character_),
         special = c("\\bna\\b", "^ok$"), count = "3 (50.0%)")
  )
  for (case in cases) {
    data <- data.frame(text = case$values, factor = factor(case$values))
    before <- data
    seen <- capture_gt_data(result <- check_na(
      data, special = case$special, show_all = TRUE
    ))

    expect_identical(seen[[1L]]$special_combined, rep(case$count, 2L))
    expect_s3_class(result, "gt_tbl")
    expect_identical(data, before)
  }
})

test_that("check_na counts overlapping custom matches once after normalization", {
  values <- c("Unknown / N/A", "Unknown / N/A", "not\tstated", "", "ok", NA)
  data <- data.frame(text = values, factor = factor(values))
  seen <- capture_gt_data(check_na(
    data, special = c("\\bunknown\\b", "\\bn/a\\b", "^not stated$", "^$"),
    show_all = TRUE
  ))

  expect_identical(seen[[1L]]$special_combined, rep("4 (66.7%)", 2L))
  expect_identical(seen[[1L]]$missing_combined, rep("1 (16.7%)", 2L))
})

test_that("check_na reports through the print helpers", {
  shown <- function(expr) cli::ansi_strip(utils::capture.output(expr))
  # assign the returned gt table, which capture.output() would otherwise print
  expect_identical(shown(res <- check_na(data.frame(a = c(1, NA), b = 1:2))),
                   "<check_na> 1 variables with data quality issues")
  expect_identical(shown(res <- check_na(data.frame(a = c(1, NA), b = 1:2),
                                         show_all = TRUE)),
                   "<check_na> showing all 2 variables")
  expect_identical(shown(check_na(data.frame(a = 1:3))),
                   "<check_na> no missing or special values found")
  expect_identical(shown(check_na(data.frame(a = 1)[0, , drop = FALSE])),
                   "# No observations available for data quality analysis.")
})

test_that("check_na validates special", {
  data <- data.frame(text = c("None", "ok"))
  for (special in list(NA_character_, c("a", NA), 1, TRUE, list("a"))) {
    expect_error(capture_gt_data(check_na(data, special = special)),
                 "NULL or a character vector")
  }
  expect_error(capture_gt_data(check_na(data, special = c("^none$", "("))),
               "valid regular expressions")
})

test_that("missing-value report controls reject arrays before column inspection", {
  d <- data.frame(x = c(1, NA))
  expect_error(check_na(d, show_all = matrix(TRUE)), "show_all")
  expect_error(check_na(d, pattern = matrix("x")), "pattern")
  expect_error(check_na(d, special = matrix("unknown")), "special")
})

test_that("complete inspection columns avoid allocating missing masks", {
  fn <- .count_missing_values
  e <- new.env(parent = environment(fn))
  examined <- 0L
  e$is.na <- function(x) {
    examined <<- examined + length(x)
    base::is.na(x)
  }
  environment(fn) <- e
  expect_identical(fn(seq_len(20000L)), 0L)
  expect_identical(fn(rep(c("yes", "no"), 10000L)), 0L)
  expect_equal(examined, 0L)
  expect_identical(fn(c(1, NaN, NA_real_, 3)), 2L)
  expect_identical(fn(factor(c("a", NA))), 1L)
})

test_that("quality reports format only displayed variables", {
  d <- as.data.frame(setNames(rep(list(1:4), 64L), paste0("complete", seq_len(64L))))
  d$missing <- c(1, 2, NA, 4)
  fn <- check_na
  env <- new.env(parent = environment(fn))
  formatted <- integer()
  env$sprintf <- function(fmt, ...) {
    if (identical(fmt, "%.0f (%s)")) formatted <<- c(formatted, length(list(...)[[1L]]))
    base::sprintf(fmt, ...)
  }
  environment(fn) <- env
  seen <- capture_gt_data(fn(d))
  expect_identical(formatted, c(1L, 1L))
  expect_identical(seen[[1L]]$missing_combined, "1 (25.0%)")
})

test_that("quality reports style only occupied severity ranges", {
  style_calls <- 0L
  native <- gt::tab_style
  local_mocked_bindings(tab_style = function(data, style, locations) {
    style_calls <<- style_calls + 1L
    native(data, style, locations)
  }, .package = "gt")
  quiet <- function(d) invisible(utils::capture.output(check_na(d, show_all = TRUE)))
  quiet(data.frame(a = 1:4))
  expect_identical(style_calls, 2L)
  style_calls <- 0L
  quiet(data.frame(a = c(1, 2, 3, NA)))
  expect_identical(style_calls, 4L)
})

test_that("clean character values avoid building special membership", {
  x <- rep(paste0("identifier", seq_len(500L)), 2L)
  fn <- .count_special_values
  env <- new.env(parent = environment(fn))
  env$match <- function(x, table, ...) {
    if (length(x) == 1000L) stop("full character membership")
    base::match(x, table, ...)
  }
  environment(fn) <- env
  expect_equal(fn(x), 0)
  with_markers <- c(x, "missing", "unknown", NA_character_, "n/a", "unknown")
  expect_equal(fn(with_markers), 4)
  expect_equal(fn(with_markers, c("^unknown$", "^missing$")), 3)
})

test_that("quality marker patterns skip matched values", {
  fn <- .is_special_value
  env <- new.env(parent = environment(fn))
  scanned <- integer()
  env$grepl <- function(pattern, x, ...) {
    if (startsWith(pattern, "(*UCP)")) scanned <<- c(scanned, length(x))
    base::grepl(pattern, x, ...)
  }
  env$grep <- function(pattern, x, ...) {
    if (startsWith(pattern, "(*UCP)")) scanned <<- c(scanned, length(x))
    base::grep(pattern, x, ...)
  }
  environment(fn) <- env
  x <- c(paste0("missing", seq_len(40L)), "not available", "normal", NA_character_)
  hits <- fn(x, c("^missing[0-9]+$", "^not available$", "^normal$", "anything"))
  expect_identical(hits, c(rep(TRUE, 42L), FALSE))
  expect_identical(scanned, c(42L, 2L, 1L))
})

test_that("special marker checks rewrite only whitespace labels", {
  fn <- .is_special_value
  env <- new.env(parent = environment(fn))
  normalizations <- integer()
  env$gsub <- function(pattern, replacement, x, ...) {
    n <- length(x)
    normalizations <<- c(normalizations, n)
    base::gsub(pattern, replacement, x, ...)
  }
  environment(fn) <- env
  expect_identical(fn(c("Unknown", "USA", "", NA_character_)), c(TRUE, FALSE, TRUE, FALSE))
  expect_identical(normalizations, integer())
  expect_identical(fn(c("not   available", "ok", "  ")), c(TRUE, FALSE, TRUE))
  expect_identical(normalizations, c(2L, 2L))
})

test_that("quality reports skip constructing clean variable rows", {
  d <- data.frame(clean = c(12, 13, 14), issue = c("A", "Unknown", NA))
  fn <- check_na
  env <- new.env(parent = environment(fn))
  env$class <- function(x) {
    if (identical(x, d$clean)) stop("classified a clean variable for display")
    base::class(x)
  }
  environment(fn) <- env
  expected <- check_na(d)
  result <- fn(d)
  expect_identical(result[["_data"]], expected[["_data"]])
  expect_identical(result[["_data"]]$variable, "issue")
  expect_identical(check_na(d, show_all = TRUE)[["_data"]]$variable, c("issue", "clean"))
})

test_that("data quality factor tallies reuse observed level counts", {
  f <- factor(c("ok", "Unknown", NA, NA, ""), levels = c("ok", "Unknown", "", NA), exclude = NULL)
  is.na(f)[4L] <- TRUE
  d <- data.frame(stage = f, other = 1:5)
  fn <- check_na
  env <- new.env(parent = environment(fn))
  env$.count_missing_values <- function(x) {
    if (is.factor(x)) stop("recounted factor missing values")
    .count_missing_values(x)
  }
  environment(fn) <- env
  for (special in list(NULL, "Unknown")) {
    actual <- capture_gt_data(fn(d, show_all = TRUE, special = special))[[1L]]
    expected <- capture_gt_data(check_na(d, show_all = TRUE, special = special))[[1L]]
    expect_identical(actual, expected)
    expect_identical(.count_missing_values(f), 1L)
  }
})

test_that("disabled special markers skip unused factor level tables", {
  values <- structure(c(1L, NA_integer_, 2L, 3L, 1L),
    levels = c("Unknown", NA, "present", paste0("unused", seq_len(20000L))),
    class = c("ordered", "factor"))
  d <- data.frame(values = values)
  expected <- capture_gt_data(check_na(d, special = character(), show_all = TRUE))[[1L]]
  fn <- check_na
  env <- new.env(parent = environment(fn))
  env$tabulate <- function(x, ...) {
    if (is.factor(x)) stop("tabulated factor levels with markers disabled")
    base::tabulate(x, ...)
  }
  environment(fn) <- env
  actual <- capture_gt_data(fn(d, special = character(), show_all = TRUE))[[1L]]
  expect_identical(actual, expected)
  expect_identical(.count_missing_values(values), 1L)
})

test_that("data quality tallies only observed sparse factor levels", {
  values <- structure(c(1L, NA_integer_, 2L, 3L, 1L, 4L),
    levels = c("Unknown", NA, "present", "", paste0("unused", seq_len(20000L))),
    class = c("ordered", "factor"))
  d <- data.frame(values = values)
  fn <- check_na
  env <- new.env(parent = environment(fn))
  env$tabulate <- function(bin, nbins = max(1L, bin, na.rm = TRUE)) {
    if (nbins > length(values)) stop("allocated tally bins for unused levels")
    base::tabulate(bin, nbins)
  }
  environment(fn) <- env
  for (special in list(NULL, "Unknown")) {
    expected <- capture_gt_data(check_na(d, special = special, show_all = TRUE))[[1L]]
    actual <- capture_gt_data(fn(d, special = special, show_all = TRUE))[[1L]]
    expect_identical(actual, expected)
  }
})

test_that("entirely special columns skip rescanning their marker membership", {
  x <- rep(c("Unknown", "", "Not Available"), 200L)
  fn <- .count_special_values
  env <- new.env(parent = environment(fn))
  env[["%in%"]] <- function(x, table) {
    if (length(x) == 600L) stop("rescanned entirely special values")
    base::'%in%'(x, table)
  }
  environment(fn) <- env
  expect_identical(fn(x), as.double(length(x)))
  expect_identical(fn(c("known", "Unknown", NA_character_)), 1)
})

test_that("quality displays construct only their four output columns", {
  d <- data.frame(a = c("unknown", "ok", NA), b = c(1L, NA_integer_, 3L))
  expected <- capture_gt_data(check_na(d))
  original <- dplyr::mutate
  local_mocked_bindings(mutate = function(.data, ...) {
    if (all(c("missing_count", "special_count", "missing_percentage") %in% names(.data)))
      stop("mutated the full quality summary")
    original(.data, ...)
  }, .package = "dplyr")
  expect_identical(capture_gt_data(check_na(d)), expected)
})

test_that("first custom marker scan keeps the supplied value vector", {
  x <- rep(c("A", "B", "C", "D"), 30L)
  patterns <- c("^a$", "^(B|C)$")
  fn <- .is_special_value
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, i, ...) {
    if (identical(substitute(i), quote(remaining)) && identical(x, rep(c("A", "B", "C", "D"), 30L)) &&
        length(i) == length(x)) stop("copied all special-marker inputs")
    base::"["(x, i, ...)
  }
  environment(fn) <- env
  expect_identical(fn(x, patterns), rep(c(TRUE, TRUE, TRUE, FALSE), 30L))
  expect_identical(fn(c("A", NA, "C", "D"), patterns), c(TRUE, FALSE, TRUE, FALSE))
})

test_that("missingness shading preserves threshold edges with a single partition", {
  rates <- c(0, 1, 10, 11, 20, 21, 30, 31, 50, 51)
  d <- as.data.frame(setNames(lapply(rates, function(n) c(rep(NA, n), rep(1, 100L - n))),
    paste0("x", rates)))
  for (n in rates) d[[paste0("s", n)]] <- c(rep("Unknown", n), rep("value", 100L - n))
  expected <- capture_gt_table(check_na(d, show_all = TRUE))
  fn <- check_na
  env <- new.env(parent = environment(fn))
  env[[">"]] <- function(e1, e2) {
    if (identical(substitute(e1), quote(res_na$missing_percentage)) ||
        identical(substitute(e1), quote(res_na$special_percentage))) {
      stop("rescanned missingness shading thresholds")
    }
    base::">"(e1, e2)
  }
  environment(fn) <- env
  actual <- capture_gt_table(fn(d, show_all = TRUE))
  expect_identical(actual[["_data"]], expected[["_data"]])
  expect_identical(actual[["_styles"]], expected[["_styles"]])
})

test_that("complete factors skip missing masks with marker detection disabled", {
  d <- data.frame(stage = ordered(rep(c("I", "II", "Unknown"), 70L)),
    incomplete = factor(rep(c("I", NA), 105L)))
  fn <- check_na
  env <- new.env(parent = environment(fn))
  env$is.na <- function(x) {
    if (identical(x, unclass(d$stage))) stop("allocated a complete factor missingness mask")
    base::is.na(x)
  }
  environment(fn) <- env
  args <- list(data = d, special = character(), show_all = TRUE)
  expected <- capture_gt_data(do.call(check_na, args))
  expect_identical(capture_gt_data(do.call(fn, args)), expected)
})

test_that("sparse factor tallies group codes once while preserving explicit NA levels", {
  values <- structure(rep(c(20L, 5L, 20L, NA_integer_, 5001L, 5L), 512L),
    levels = c(as.character(seq_len(5000L)), NA_character_), class = "factor")
  fn <- with_test_bindings(.factor_tally, match = function(x, table, ...) {
    if (identical(substitute(x), quote(row_codes)) && length(x) > 1024L) stop("rematched sparse factor observations to their observed codes")
    base::match(x, table, ...)
  })
  expected <- list(codes = c(5L, 20L, 5001L), counts = c(1024L, 1024L, 512L),
    row_codes = as.integer(values))
  expect_identical(fn(values), expected)
  expect_identical(fn(values[0L]), .factor_tally(values[0L]))
})

test_that("quality reports collect both column metrics without a list of pairs", {
  data <- data.frame(f = factor(c("Unknown", NA, "ok")), value = c(1, NA, 2),
    text = c("", "plain", "N/A"))
  fn <- with_test_bindings(check_na, lapply = function(X, FUN, ...) {
    if (identical(substitute(X), quote(data))) stop("allocated a result list for quality counts")
    base::lapply(X, FUN, ...)
  })
  for (d in list(data, data["f"])) {
    expect_identical(fn(d, show_all = TRUE)[["_data"]], check_na(d, show_all = TRUE)[["_data"]])
  }
})

test_that("complete factor tallies keep their existing count vector", {
  x <- factor(rep(c("c", "a", "b"), each = 4L))
  fn <- with_test_bindings(.factor_tally, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(counts)) && identical(i, seq_along(x)))
      stop("copied all observed factor counts")
    base::"["(x, i, ...)
  })
  expect_identical(fn(x), .factor_tally(x))
  x <- x[x != "a"]
  expect_identical(fn(x), .factor_tally(x))
  expect_identical(fn(factor(character())), .factor_tally(factor(character())))
})

test_that("complete quality summaries order their original count vectors", {
  d <- data.frame(a = c(1, NA, 3), b = c("ok", "N/A", ""), z = c(NA, NA, 3))
  fn <- with_test_bindings(check_na, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(missing_count)) &&
        identical(i, seq_along(x))) stop("sliced all quality counts before ordering")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  expect_identical(capture_gt_data(fn(d, show_all = TRUE)),
                   capture_gt_data(check_na(d, show_all = TRUE)))
})

test_that("complete ordinary factors short circuit missing-value counts", {
  x <- structure(c(1L, 2L, 1L), levels = c("observation", NA_character_), class = c("ordered", "factor"))
  fn <- with_test_bindings(.count_missing_values, is.na = function(x) {
    if (is.factor(x) && !anyNA(unclass(x))) stop("allocated a complete factor missing mask")
    base::is.na(x)
  })
  expect_identical(fn(x), 0L)
  expect_identical(fn(c(x, NA)), 1L)
})

test_that("special-value factor counts reuse whole level names", {
  values <- c("unknown", "not applicable", "known", "Another", NA_character_)
  x <- structure(rep(1:5, 12L), levels = values, class = "factor")
  fn <- with_test_bindings(.count_special_values, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(levels(x)))) stop("copied a complete special factor dictionary")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  expect_identical(fn(x), 24)
  expect_identical(fn(x, special = "known"), 24)
  expect_identical(fn(x, special = ".*"), 48)
})

test_that("unique character columns count special values without membership matching", {
  x <- c("UNKNOWN", paste0("identifier_", seq_len(600L)), "  ", NA_character_, "N/A")
  fn <- with_test_bindings(.count_special_values, "%in%" = function(x, table) {
    if (identical(substitute(table), quote(markers)) && !anyDuplicated(x)) stop("rematched unique observations to special values")
    base::"%in%"(x, table)
  })
  expect_identical(fn(x), 3)
  expect_identical(fn(x, special = "^identifier_10$"), 1)
  expect_identical(fn(c("N/A", "N/A", "test")), 2)
})

test_that("blank markers share the standard marker scan", {
  fn <- with_test_bindings(.is_special_value, `%in%` = function(x, table) {
    if (identical(table, "")) stop("matched normalized blanks a second time")
    base::`%in%`(x, table)
  })
  x <- c("", " ", "\u2009\t", NA, "Canada", "Unknown case", "n/a", "--", "null")
  expect_identical(fn(x), c(TRUE, TRUE, TRUE, FALSE, FALSE, TRUE, TRUE, TRUE, TRUE))
  expect_identical(fn(x, "^unknown"), c(FALSE, FALSE, FALSE, FALSE, FALSE, TRUE, FALSE, FALSE, FALSE))
})

test_that("disabled special markers leave label text unscanned", {
  fn <- with_test_bindings(.is_special_value, grepl = function(...) {
    stop("normalized labels for disabled special markers")
  })
  expect_identical(fn(c(" ", "Not available", NA), character()), rep(FALSE, 3L))
  expect_identical(fn(character()), logical())
})

test_that("ordinary factor labels skip empty tally slices", {
  x <- factor(c("local", "regional", NA, "local"), levels = c("local", "regional", "unknown"))
  tally <- .factor_tally(x)
  fn <- with_test_bindings(.count_special_values, `[` = function(x, i, ...) {
    if (identical(substitute(x), quote(n)) && identical(substitute(i), quote(hit)) &&
        !any(i)) stop("subset a factor tally using all false markers")
    base::`[`(x, i, ...)
  })
  expect_identical(fn(x, tally = tally), 0)
  expect_identical(fn(x, "local", tally = tally), 2)
})

test_that("wide sparse factor counts use the observed code dictionary", {
  row_codes <- rep(c(4L, 9000L, NA_integer_, 9000L), 260L)
  x <- structure(row_codes, levels = c(as.character(seq_len(8999L)), NA_character_),
                 class = "factor")
  fn <- with_test_bindings(.factor_tally, duplicated = function(x, ...) {
    if (length(x) == length(row_codes)) stop("built a sparse factor row mask")
    base::duplicated(x, ...)
  })
  expect_identical(fn(x), list(codes = c(4L, 9000L), counts = c(260L, 520L), row_codes = row_codes))
  expect_identical(fn(rep(x[1L], 1040L))$counts, 1040L)
})

test_that("special marker counts reuse the predicate's missing handling", {
  fn <- with_test_bindings(.count_special_values, is.na = function(x) {
    if (identical(substitute(x), quote(u))) stop("remasked missing special-value labels")
    base::is.na(x)
  })
  x <- c("NA", NA_character_, "?", "valid", "NA")
  expect_identical(fn(x), 3)
  expect_identical(fn(addNA(x)), 3)
  expect_identical(fn(x, "^[?]$"), 1)
  expect_identical(fn(addNA(x), "^[?]$"), 1)
})

test_that("known zero percentages skip small positive flags", {
  f <- with_test_bindings(check_na, ">" = function(e1, e2) {
    if (length(e1) > 1L && e2 == 0 && identical(substitute(e1), quote(x)) && all(e1 == 0))
      stop("built small-percent flags for zero missingness")
    base::">"(e1, e2)
  })
  d <- data.frame(a = rep("normal", 2000L), b = rep("?", 2000L))
  out <- suppressMessages(f(d, show_all = TRUE))[["_data"]]
  expect_identical(out$missing_combined, rep("0 (0.0%)", 2L))
  d$a[1L] <- NA_character_
  expect_match(suppressMessages(f(d))[["_data"]]$missing_combined[1L], "<0.1%", fixed = TRUE)
})

test_that("columns without missingness skip computing shading bands", {
  f <- with_test_bindings(check_na, findInterval = function(x, ...) {
    if (length(x) && all(x == 0)) stop("built shade bands for unshaded rows")
    base::findInterval(x, ...)
  })
  d <- data.frame(a = c("x", "?"), b = c("x", "y"))
  out <- f(d, show_all = TRUE)
  expect_s3_class(out, "gt_tbl")
  expect_identical(out[["_data"]]$special_combined, c("1 (50.0%)", "0 (0.0%)"))
})

test_that("empty special marker matches do not copy the category dictionary", {
  fn <- with_test_bindings(.count_special_values, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(u)) && is.logical(i) && !any(i)) stop("unnecessary [ in .count_special_values")
    base::"["(x, i, ...)
  })
  x <- rep(c("stable", "visible", NA_character_), 500L)
  expect_identical(fn(x), 0)
  expect_identical(fn(x, "^[s]"), 500)
  expect_identical(fn(c(NA, "??", "Unknown", "ok"), NULL), 2)
})

test_that("special patterns without matches retain their remaining row indices", {
  fn <- with_test_bindings(.is_special_value, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(remaining)) && is.logical(i) &&
        length(i) && all(i)) stop("unnecessary [ in .is_special_value")
    base::"["(x, i, ...)
  })
  expect_identical(fn(c("abc", "def", "ghi", NA), c("abc", "not here", "ghi")), c(TRUE, FALSE, TRUE, FALSE))
  expect_identical(fn(c("A A", "B"), c("never", "\\bB\\b")), c(FALSE, TRUE))
})

test_that("one sparse factor code shares its count across all rows", {
  fn <- with_test_bindings(.factor_tally, "tabulate" = function(bin, ...) {
    if (length(bin) >= 1024L && identical(attr(bin, "n"), 1L)) stop("unnecessary tabulate in .factor_tally")
    base::tabulate(bin, ...)
  })
  labels <- paste0("level", 1:3000)
  d <- factor(rep("level4", 1600L), levels = labels)
  expect_identical(fn(d), list(codes = 4L, counts = 1600L, row_codes = rep(4L, 1600L)))
  d[1:1600] <- NA
  expect_identical(fn(d), list(codes = integer(), counts = integer(), row_codes = rep(NA_integer_, 1600L)))
})

test_that("one instance of every factor level takes its ordered count directly", {
  fn <- .factor_tally
  environment(fn) <- list2env(list("tabulate" = function(bin, nbins = max(1L, bin, na.rm = TRUE)) {
    if (length(bin) == 250L && identical(bin, seq_len(250L))) stop("unexpected tabulate in .factor_tally")
    base::tabulate(bin, nbins = nbins)
  }), parent = environment(fn))
  x <- factor(sprintf("%03d", seq_len(250L)))
  expect_identical(fn(x), list(codes = 1:250, counts = rep.int(1L, 250L), row_codes = 1:250))
  x <- x[c(1:249, NA_integer_)]
  expect_identical(fn(x), .factor_tally(x))
})

test_that("sorted unique sparse factor codes have known one-count tallies", {
  fn <- with_test_bindings(.factor_tally, "unique" = function(x, ...) {
    if (identical(substitute(x), quote(row_codes)) && length(x) < 1024L && isFALSE(is.unsorted(x, strictly = TRUE))) stop("unexpected unique in .factor_tally")
    base::unique(x, ...)
  })
  x <- structure(seq(1L, 220L, 3L), levels = paste0("item", 1:2000), class = "factor")
  expect_identical(fn(x), .factor_tally(x))
  expect_identical(fn(x[c(1L, NA_integer_, 1L)]), .factor_tally(x[c(1L, NA_integer_, 1L)]))
  expect_identical(fn(x[0L]), .factor_tally(x[0L]))
})

test_that("all special factor labels count without subsetting tallies", {
  fn <- with_test_bindings(.count_special_values, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(n)) && identical(substitute(i), quote(hit)) && all(i)) stop("unexpected [ in .count_special_values")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  x <- factor(rep(c("Unknown", "Blank", "?"), 100L))
  expect_equal(fn(x), 300)
  x <- factor(c(as.character(x), "known", NA_character_))
  expect_equal(fn(x), 300)
  expect_equal(fn(x, "^blank$"), 100)
})

test_that("special marker normalization selects whitespace positions directly", {
  fn <- with_test_bindings(.is_special_value, "grepl" = function(pattern, x, ...) {
    if (identical(pattern, "[\\h\\v]")) stop("unexpected grepl in .is_special_value")
    base::grepl(pattern, x, ...)
  })
  x <- c("regional", " Unknown ", NA, "", "\t", "not\u00a0available", "a.b")
  expect_identical(fn(x), .is_special_value(x))
  expect_identical(fn(x, c("^Unknown$", "a[.]b")), .is_special_value(x, c("^Unknown$", "a[.]b")))
})


test_that("check_na matches data.table column names without evaluating them in the data", {
  skip_if_not_installed("data.table")
  d <- data.table::data.table(matched = 1:3, stage = c("I", NA, "Unknown"),
                              status = c("Alive", "Missing", "Alive"))
  before <- data.table::copy(d)
  reference <- as.data.frame(d)
  for (pattern in c("^stage$", "^sta", "^absent$", "")) {
    expect_identical(capture_gt_data(check_na(d, pattern = pattern, show_all = TRUE)),
                     capture_gt_data(check_na(reference, pattern = pattern, show_all = TRUE)))
  }
  expect_identical(d, before)
})

test_that("reused unmatched values track the correct rows across custom patterns", {
  x <- c(NA, "Missing", " no\u00a0 answer ", "Unseen", "Missing again",
         "missing", "A A", " ", NA, "not stated", "different", "OTHER")
  patterns <- c("^never$", "^missing$", "^no answer$", "^still absent$",
                "^missing again$", "^(A) \\1$", "^$", "^not stated$",
                "^other$", "missing", "^unseen$")
  expect_identical(
    .is_special_value(x, patterns),
    c(FALSE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, FALSE, TRUE, FALSE, TRUE)
  )
  expect_identical(.is_special_value(c("yes", NA, "YES"), c("^yes$", "^never$")),
                   c(TRUE, FALSE, TRUE))
})

test_that("factor subclass missing values do not also count as special", {
  rlang::local_bindings(is.na.missing_marker_factor = function(x) {
    codes <- as.integer(x)
    is.na(codes) | codes == 2L
  }, .env = globalenv())
  x <- structure(c(1L, 2L, 2L, 3L, NA_integer_),
    levels = c("Unknown", "Blank", "known"),
    class = c("missing_marker_factor", "factor"))
  seen <- capture_gt_data(check_na(data.frame(x = x), show_all = TRUE))[[1L]]
  expect_identical(seen$missing_combined, "3 (60.0%)")
  expect_identical(seen$special_combined, "1 (20.0%)")
  expect_identical(.count_special_values(x, special = "^Blank$"), 0)
})

test_that("character subclass missingness is resolved before deduplication", {
  rlang::local_bindings(is.na.coded_missing_chr = function(x) {
    values <- unclass(x)
    is.na(values) | values == "Blank"
  }, .env = globalenv())
  x <- structure(c("Blank", "Unknown", "Blank", "known", NA_character_),
    class = "coded_missing_chr")
  seen <- capture_gt_data(check_na(data.frame(x = x), show_all = TRUE))[[1L]]
  expect_identical(seen$missing_combined, "3 (60.0%)")
  expect_identical(seen$special_combined, "1 (20.0%)")
  expect_identical(.count_special_values(x, distinct = unique(x)), 1)
})

test_that("Count widely declared factor codes in a compact observed range", {
  codes <- rep(c(4210L, 4211L, NA_integer_, 4210L, 4214L), 400L)
  x <- structure(codes, levels = paste0("k", seq_len(6000L)), class = "factor")
  local_mocked_bindings(vec_group_id = function(...) {
    stop("hashed all rows of a compact factor code range")
  }, .package = "vctrs")
  observed <- .factor_tally(x)
  expect_identical(observed$codes, c(4210L, 4211L, 4214L))
  expect_identical(observed$counts, c(800L, 400L, 400L))
  expect_identical(observed$row_codes, codes)
  is.na(x) <- TRUE
  expect_identical(.factor_tally(x)$codes, integer())
})

test_that("Count complete single-level factors without allocating bins", {
  fn <- with_test_bindings(.factor_tally, tabulate = function(bin, ...) {
    if (length(bin) == 4000L && !anyNA(bin)) stop("tabulated a complete one-level factor")
    base::tabulate(bin, ...)
  })
  x <- structure(rep.int(1L, 4000L), levels = NA_character_, class = "factor")
  expect_identical(fn(x), list(codes = 1L, counts = 4000L, row_codes = rep.int(1L, 4000L)))
  dropped <- as.integer(x)
  dropped[1L] <- NA_integer_
  attributes(dropped) <- attributes(x)
  x <- dropped
  expect_identical(fn(x)$counts, 3999L)
})

test_that("Exclude a missing singleton factor code from sparse tallies", {
  absent <- factor(NA_character_, levels = c("a", "b", "c"))
  counted <- structure(2L, levels = c("a", NA_character_, "c"), class = "factor")
  expect_identical(.factor_tally(absent), list(codes = integer(), counts = integer(), row_codes = NA_integer_))
  expect_identical(.factor_tally(counted), list(codes = 2L, counts = 1L, row_codes = 2L))
  expect_identical(.factor_tally(factor("b", levels = c("a", "b", "c")))$codes, 2L)
})

test_that("Validate each special marker expression only once", {
  fn <- check_na
  checked <- character()
  environment(fn) <- list2env(list(grepl = function(pattern, x, ...) {
    if (identical(x, "") && pattern %in% c("^missing$", "^(un)?known$"))
      checked <<- c(checked, pattern)
    base::grepl(pattern, x, ...)
  }), parent = environment(fn))
  d <- data.frame(flag = c("missing", "UNKNOWN", "ordinary", NA))
  run <- function(f, special) {
    invisible(capture.output(value <- suppressMessages(f(d, special = special))))
    value[["_data"]]
  }
  expected <- run(check_na, c("^missing$", "^(un)?known$"))
  actual <- run(fn, c("^missing$", "^(un)?known$", "^missing$", "^(un)?known$"))
  expect_identical(actual, expected)
  expect_identical(checked, c("^missing$", "^(un)?known$"))
})

test_that("Repeated text missing markers need no dictionary", {
  count <- with_test_bindings(.count_special_values, unique = function(x, ...) {
    if (length(x) > 1024L) stop("hashed a constant character column")
    base::unique(x, ...)
  })
  expect_identical(count(rep.int(" Unknown ", 4096L)), 4096)
  expect_identical(count(rep.int("somewhere", 4096L)), 0)
  expect_identical(count(rep.int("special", 4096L), special = "^special$"), 4096)
  complete <- rep.int("missing", 4096L)
  complete[2:3] <- c("present", NA_character_)
  expect_equal(.count_special_values(complete), 4094)
})

test_that("Uniform dense factor tallies reuse the observed code", {
  count <- .factor_tally
  environment(count) <- list2env(list(tabulate = function(...) stop("tabulated a uniform dense factor")),
    parent = environment(count))
  x <- ordered(rep.int("same", 4096L), levels = c("other", "same", "unused"))
  expect_identical(count(x), list(codes = 2L, counts = 4096L, row_codes = rep.int(2L, 4096L)))
  x[2L] <- NA
  expect_identical(.factor_tally(x)$counts, 4095L)
})

test_that("Sparse one-code factors count true missing rows directly", {
  tally <- .factor_tally
  environment(tally) <- list2env(list(tabulate = function(...) stop("binned a single sparse code")),
    parent = environment(tally))
  codes <- rep.int(5000L, 4096L)
  codes[11L] <- NA_integer_
  levels <- c(as.character(seq_len(4999L)), NA_character_)
  v <- structure(codes, levels = levels, class = "factor")
  expect_identical(tally(v), list(codes = 5000L, counts = 4095L, row_codes = codes))
  expect_identical(sum(is.na(v)), 1L)
})

test_that("Dense factor counts avoid bins for an unused suffix", {
  labels <- paste0("level", seq_len(18000L))
  codes <- rep(c(2L, 4L, 5L, NA_integer_), 6000L)
  f <- structure(codes, levels = labels, class = "factor")
  tally <- with_test_bindings(.factor_tally, tabulate = function(bin, nbins, ...) {
    if (nbins > 5L) stop("allocated bins for an unused factor suffix")
    base::tabulate(bin, nbins, ...)
  })
  expect_identical(tally(f), .factor_tally(f))
  expect_identical(tally(f)$counts, rep(6000L, 3L))
  f[] <- NA
  expect_identical(tally(f)$codes, integer())
})

test_that("Tied missingness columns retain input order without a sorting permutation", {
  d <- as.data.frame(setNames(rep(list(c("x", NA_character_, "yes")), 80L), sprintf("v%03d", 80:1)))
  f <- with_test_bindings(check_na, order = function(x, ...) {
    if (identical(substitute(x), quote(missing_count))) stop("sorted tied missingness counts")
    base::order(x, ...)
  })
  a <- suppressMessages(f(d, show_all = TRUE))
  b <- suppressMessages(check_na(d, show_all = TRUE))
  expect_identical(a[["_data"]], b[["_data"]])
  expect_identical(a[["_data"]]$variable, names(d))
})

test_that("Descending quality counts preserve the original ranked columns", {
  n <- 40L
  d <- as.data.frame(stats::setNames(lapply(n:1, function(k) c(rep(NA_integer_, k), seq_len(n - k))),
                                   paste0("column", n:1)))
  f <- with_test_bindings(check_na, order = function(...) {
    args <- as.list(substitute(list(...)))[-1L]
    if (identical(args[[1L]], quote(missing_count))) stop("sorted quality rows with determined order")
    base::order(...)
  })
  run <- function(fn) suppressMessages(fn(d, show_all = TRUE, special = character()))[["_data"]]
  expect_identical(run(f), run(check_na))
  expect_identical(run(f)$variable, names(d))
})

test_that("Quality tables reuse the exact zero measure across columns", {
  d <- as.data.frame(stats::setNames(rep(list(c(NA_integer_, 1L, 2L)), 44L), paste0("x", 1:44)))
  f <- with_test_bindings(check_na, sprintf = function(fmt, ...) {
    args <- list(...)
    if (identical(fmt, "%.0f (%s)") && length(args[[1L]]) == 44L && all(args[[1L]] == 0))
      stop("reformatted zero quality counts for every column")
    base::sprintf(fmt, ...)
  })
  run <- function(fn) suppressMessages(fn(d, show_all = TRUE))[["_data"]]
  expect_identical(run(f), run(check_na))
  expect_identical(unique(run(f)$special_combined), "0 (0.0%)")
})

test_that("Disabling special markers counts missing data without scanning sentinel values", {
  d <- data.frame(text = c("unknown", NA, ""), num = c(1, NaN, NA_real_),
                  day = as.Date(c("2024-01-01", NA, "2024-01-03")),
                  group = ordered(c("unknown", "alpha", NA)))
  f <- with_test_bindings(check_na, .count_special_values = function(...) {
    stop("counted disabled special markers")
  })
  capture.output(expected <- check_na(d, special = character(), show_all = TRUE))
  capture.output(actual <- f(d, special = character(), show_all = TRUE))
  actual <- actual[["_data"]]
  expect_identical(actual, expected[["_data"]])
  expect_identical(actual$missing_combined, c("2 (66.7%)", rep("1 (33.3%)", 3L)))
  expect_identical(actual$special_combined, rep("0 (0.0%)", 4L))
})

test_that("Sorted repeated sparse factor codes use their consecutive counts", {
  k <- 24000L
  codes <- rep(c(1L, 7000L, 12000L, k), times = c(640L, 500L, 680L, 600L))
  levels <- sprintf("level%05d", seq_len(k))
  levels[k] <- NA_character_
  x <- structure(codes, levels = levels, class = c("ordered", "factor"))
  want <- .factor_tally(x)
  legacy <- with_test_bindings(.factor_tally, getNamespaceExports = function(ns) {
    setdiff(base::getNamespaceExports(ns), "vec_run_sizes")
  })
  expect_identical(legacy(x), want)
  if ("vec_run_sizes" %in% getNamespaceExports("vctrs")) {
    group <- vctrs::vec_group_id
    local_mocked_bindings(vec_group_id = function(x, ...) {
      if (identical(x, codes)) stop("hashed sorted runs in a sparse factor")
      group(x, ...)
    }, .package = "vctrs")
  }
  expect_identical(.factor_tally(x), want)
  expect_identical(want$codes, c(1L, 7000L, 12000L, k))
  expect_identical(want$counts, c(640L, 500L, 680L, 600L))
})

test_that("All-missing numeric counts require no vector mask and retain infinities as observations", {
  x <- rep(c(NA_real_, NaN), 700L)
  f <- with_test_bindings(.count_missing_values, is.na = function(x) {
    if (length(x) == 1400L && all(base::is.na(x))) stop("made a mask for an entirely missing numeric vector")
    base::is.na(x)
  })
  expect_identical(f(x), length(x))
  for (v in c(-Inf, Inf, 0)) expect_identical(f(replace(x, 51L, v)), length(x) - 1L)
})

test_that("Descending sparse factor codes retain levels and unit counts", {
  k <- 4800L
  codes <- seq.int(3900L, length.out = 1300L, by = -3L)
  x <- structure(codes, levels = paste0("level", seq_len(k)), class = "factor")
  group <- vctrs::vec_group_id
  testthat::local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(x, codes)) stop("grouped decreasing sparse factor levels")
    group(x, ...)
  }, .package = "vctrs")
  out <- .factor_tally(x)
  expect_identical(out$codes, rev(codes))
  expect_identical(out$counts, rep.int(1L, length(codes)))
  expect_identical(out$row_codes, codes)
})

test_that("Tied nonzero quality counts retain all table rows with one label", {
  n <- 64L
  d <- as.data.frame(setNames(rep(list(c("unknown", NA, "x", "ok")), n), paste0("v", seq_len(n))))
  f <- with_test_bindings(check_na, sprintf = function(fmt, ...) {
    args <- list(...)
    if (identical(fmt, "%.0f (%s)") && length(args[[1L]]) == n)
      stop("formatted every tied nonzero quality count")
    base::sprintf(fmt, ...)
  })
  draw <- function(fn) suppressMessages(fn(d))[["_data"]]
  expect_identical(draw(f), draw(check_na))
  expect_identical(unique(draw(f)$missing_combined), "1 (25.0%)")
})

test_that("Filtered quality columns retain already descending missing counts", {
  n <- 45L
  d <- as.data.frame(setNames(lapply(n:0L, function(k) c(rep(NA_integer_, k), seq_len(n - k))),
                             paste0("field", n:0L)))
  f <- with_test_bindings(check_na, order = function(...) {
    x <- list(...)[[1L]]
    if (is.numeric(x) && length(x) == n && all(x == seq.int(n, 1L)))
      stop("sorted descending filtered quality counts")
    base::order(...)
  })
  draw <- function(fn) suppressMessages(fn(d, special = character()))[["_data"]]
  expect_identical(draw(f), draw(check_na))
  expect_identical(draw(f)$variable, names(d)[seq_len(n)])
})

test_that("All-missing native logical vectors retain missingness totals without a full mask", {
  n <- 1500L
  x <- rep.int(NA, n)
  f <- with_test_bindings(.count_missing_values, is.na = function(x) {
    if (is.logical(x) && length(x) == n && !any(x, na.rm = TRUE)) stop("built a full all-missing logical mask")
    base::is.na(x)
  })
  expect_identical(f(x), n)
  expect_identical(f(replace(x, n / 2L, TRUE)), n - 1L)
})

test_that("Decreasing repeated sparse factor codes keep counts in level order", {
  k <- 22000L
  keys <- c(k, 12000L, 6000L, 1L)
  sizes <- c(501L, 405L, 270L, 650L)
  codes <- rep(keys, sizes)
  labels <- sprintf("level%05d", seq_len(k))
  labels[k] <- NA_character_
  x <- structure(codes, levels = labels, class = c("ordered", "factor"))
  expected <- list(codes = rev(keys), counts = rev(sizes), row_codes = codes)
  legacy <- with_test_bindings(.factor_tally, getNamespaceExports = function(ns) {
    setdiff(base::getNamespaceExports(ns), "vec_run_sizes")
  })
  expect_identical(legacy(x), expected)
  if (!"vec_run_sizes" %in% getNamespaceExports("vctrs")) return(invisible(NULL))
  group <- vctrs::vec_group_id
  testthat::local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(x, codes)) stop("hashed decreasing repeated factor runs")
    group(x, ...)
  }, .package = "vctrs")
  expect_identical(.factor_tally(x), expected)
})

test_that("Native missing time storage keeps full counts without class dispatch", {
  raw <- rep(c(NA_real_, NaN), 768L)
  columns <- list(structure(raw, class = "Date"),
                  structure(raw, class = c("POSIXct", "POSIXt"), tzone = "UTC"),
                  structure(raw, class = "difftime", units = "hours"))
  f <- .count_missing_values
  local <- new.env(parent = environment(f))
  local$is.na <- function(x) {
    if (inherits(x, c("Date", "POSIXct", "difftime"))) stop("scanned a classed time missingness vector")
    base::is.na(x)
  }
  environment(f) <- local
  local$.count_missing_values <- f
  for (x in columns) {
    expect_identical(f(x), length(x))
    values <- unclass(x)
    values[21:23] <- c(-Inf, Inf, 1)
    attributes(values) <- attributes(x)
    expect_identical(f(values), sum(base::is.na(values)))
  }
})

test_that("High active factor levels retain offsets and coded missing levels", {
  k <- 32768L
  codes <- rep(c(k - 7L, NA_integer_, k, k - 2L), length.out = k + 4L)
  levels <- c(paste0("label", seq_len(k - 1L)), NA_character_)
  x <- structure(codes, levels = levels, class = "factor")
  target <- with_test_bindings(.factor_tally, tabulate = function(bin, nbins) {
    if (nbins >= k) stop("allocated the full high-level factor tally")
    base::tabulate(bin, nbins)
  })
  expect_identical(target(x), .factor_tally(x))
  expect_identical(target(x)$counts, rep(8193L, 3L))
  expect_identical(target(x)$codes, c(k - 7L, k - 2L, k))
})

test_that("Tied descending quality counts keep their original row order", {
  n <- 24L
  columns <- lapply(rep(n:1, each = 2L), function(k) c(rep(NA_integer_, k), seq_len(n - k)))
  d <- as.data.frame(stats::setNames(columns, paste0("field", seq_along(columns))))
  f <- check_na
  environment(f) <- list2env(list(order = function(...) {
    args <- as.list(substitute(list(...)))[-1L]
    if (length(args) && any(vapply(list(quote(missing_count), quote(counts)),
                                   identical, logical(1L), y = args[[1L]]))) {
      stop("sorted tied descending quality counts")
    }
    base::order(...)
  }), parent = environment(f))
  for (show in c(TRUE, FALSE)) {
    run <- function(fn) suppressMessages(fn(d, show_all = show, special = character()))[["_data"]]
    expect_identical(run(f), run(check_na))
    expect_identical(run(f)$variable, names(d))
  }
})

test_that("Repeated quality factor dictionaries retain their marker counts", {
  x <- ordered(c("Unknown", "yes", "no", NA), levels = c("yes", "no", "Unknown"))
  data <- as.data.frame(stats::setNames(rep(list(x), 12L), paste0("v", seq_len(12L))))
  run <- function() suppressMessages(check_na(data, show_all = TRUE))[["_data"]]
  expected <- run()
  classify <- .is_special_value
  n <- 0L
  testthat::local_mocked_bindings(.is_special_value = function(u, special) {
    if (identical(u, levels(x))) n <<- n + 1L
    classify(u, special)
  }, .package = "UtilsR")
  expect_identical(run(), expected)
  expect_identical(n, 1L, info = "rescanned one fully observed factor dictionary")
})

test_that("Complete hms vectors use native missingness checks", {
  skip_if_not_installed("hms")
  seconds <- hms::hms(seconds = rep(1:12, 125L))
  f <- with_test_bindings(.count_missing_values, is.na = function(x) {
    if (inherits(x, "hms")) stop("allocated a complete hms missingness mask")
    base::is.na(x)
  })
  expect_identical(f(seconds), 0L)
  for (v in list(c(0, NA, NaN), c(NA_real_, NaN), numeric())) {
    x <- hms::hms(seconds = v)
    expect_identical(.count_missing_values(x), sum(is.na(x)))
  }
})

test_that("Missing report skips factor tallies if a small dictionary has no markers", {
  g <- factor(rep(c("apple", NA, "pear"), 1800L), levels = c("apple", "pear", NA, "unused"),
              exclude = NULL)
  is.na(g)[2L] <- TRUE
  d <- data.frame(g = g)
  expected <- check_na(d)[["_data"]]
  fn <- .factor_tally
  local_mocked_bindings(.factor_tally = function(x, ...) {
    if (identical(x, g)) stop("tallied a long factor without markers")
    fn(x, ...)
  })
  expect_identical(check_na(d)[["_data"]], expected)
  sparse <- structure(rep(c(3L, 9L, NA_integer_), 4000L),
                      levels = paste0("value", seq_len(8000L)), class = "factor")
  wide <- as.data.frame(setNames(rep(list(sparse), 8L), paste0("column", 1:8)))
  markers <- .is_special_value
  local_mocked_bindings(.is_special_value = function(u, ...) {
    if (length(u) > 64L) stop("scanned unobserved levels of a wide factor dictionary")
    markers(u, ...)
  })
  expect_equal(nrow(check_na(wide)[["_data"]]), 8L)
})

test_that("Middle ranges in wide factors tally only observed neighbours", {
  n <- 15700L
  key <- rep(c(6410L, 6450L, NA_integer_, 6410L, 6495L), n / 5L)
  x <- structure(key, levels = paste0("l", seq_len(12500L)), class = "factor")
  fn <- with_test_bindings(.factor_tally, tabulate = function(bin, nbins, ...) {
    if (nbins > 4000L) stop("allocated the complete wide middle factor dictionary")
    base::tabulate(bin, nbins, ...)
  })
  expect_identical(fn(x), list(codes = c(6410L, 6450L, 6495L),
                                counts = c(6280L, 3140L, 3140L), row_codes = key))
})

test_that("Special text markers count ordered runs including repeated separate blocks", {
  x <- rep(c(" unknown ", "valid", " unknown ", NA_character_, "", "No data"),
           c(440L, 770L, 218L, 54L, 301L, 420L))
  fn <- with_test_bindings(.count_special_values, unique = function(x, ...) {
    if (length(x) > 1024L) stop("hashed all of the consecutive special text markers")
    base::unique(x, ...)
  })
  for (marker in list(NULL, "^ unknown $", c("^valid$", "^$"))) {
    expect_identical(fn(x, marker), .count_special_values(x, marker))
  }
})

test_that("Wide ordered factor dictionaries only count observed runs", {
  lev <- sprintf("tag%05d", seq_len(8700L))
  codes <- rep(c(11L, 4000L, 8000L, 8600L), c(4000L, 2010L, 1060L, 2170L))
  f <- with_test_bindings(.factor_tally, tabulate = function(bin, nbins, ...) {
    if (nbins >= 8000L) stop("tabulated unused factor dictionary slots")
    base::tabulate(bin, nbins, ...)
  })
  for (rows in list(codes, rev(codes))) {
    x <- structure(rows, levels = lev, class = c("ordered", "factor"))
    expect_identical(f(x), .factor_tally(x))
  }
})

test_that("Ordinary factors count missing codes without materializing their method mask", {
  n <- 2800L
  values <- structure(rep(NA_integer_, n), levels = c("observed", NA_character_), class = "factor")
  count <- with_test_bindings(.count_missing_values, is.na = function(x) {
    if (is.factor(x)) stop("materialized a factor missingness mask")
    base::is.na(x)
  })
  expect_identical(count(values), n)
  values[1:3] <- structure(c(2L, 1L, NA_integer_), levels = levels(values), class = "factor")
  expect_equal(count(values), sum(is.na(values)))
  expect_equal(count(ordered(values, exclude = NULL)), sum(is.na(ordered(values, exclude = NULL))))
})

test_that("Dense descending factor codes do not need a count dictionary", {
  n <- 8600L
  x <- structure(rev(seq_len(n)), levels = paste0("x", seq_len(n)), class = "factor")
  expected <- .factor_tally(x)
  tally <- .factor_tally
  environment(tally) <- list2env(list(tabulate = function(...) stop("allocated dense descending factor bins")),
                               parent = environment(tally))
  expect_identical(tally(x), expected)
  expect_identical(expected$codes, seq_len(n))
  expect_true(all(expected$counts == 1L))
})

test_that("Compact observed factor bins need one row offset", {
  n <- 1800L
  x <- structure(rep(c(75L, NA_integer_, 71L, 78L), n / 4L),
    levels = paste0("unused", seq_len(2800L)), class = "factor")
  expected <- .factor_tally(x)
  f <- with_test_bindings(.factor_tally, "+" = function(a, b) {
    if (length(a) == n && identical(b, 1L)) stop("allocated a second compact factor offset")
    .Primitive("+")(a, b)
  })
  expect_identical(f(x), expected)
})

test_that("Missing-only reports do not build a mask for an entirely missing factor", {
  d <- data.frame(empty = factor(rep(NA_character_, 1800L), levels = c("a", "b")),
                  partial = factor(rep(c(NA, "a"), 900L), exclude = NULL))
  f <- with_test_bindings(check_na, is.na = function(x) {
    if (identical(substitute(x), quote(codes)) && length(x) == nrow(d))
      stop("allocated a missing-only factor mask")
    base::is.na(x)
  })
  actual <- f(d, special = character(), show_all = TRUE)
  expected <- check_na(d, special = character(), show_all = TRUE)
  expect_identical(actual, expected)
})

test_that("Native calendar missing counts check their storage only once", {
  data <- as.Date("2025-01-01") + c(rep(0, 1023L), NA_real_)
  scans <- 0L
  local <- new.env(parent = environment(.count_missing_values))
  local$anyNA <- function(x, ...) {
    scans <<- scans + 1L
    base::anyNA(x, ...)
  }
  local$.count_missing_values <- .count_missing_values
  local$.native_time_na <- .native_time_na
  environment(local$.count_missing_values) <- local
  environment(local$.native_time_na) <- local
  expect_identical(local$.count_missing_values(data), 1L)
  expect_identical(scans, 1L)
  expect_identical(local$.count_missing_values(as.difftime(rep(NA_real_, 1024L), units = "secs")), 1024L)
})

test_that("Factor tallies keep a narrow code dictionary with missing boundary rows", {
  raw <- c(NA_integer_, rep(c(9002L, 9004L, 9008L), 4000L), NA_integer_)
  x <- structure(raw, levels = sprintf("L%d", 1:12000), class = "factor")
  f <- with_test_bindings(.factor_tally, tabulate = function(bin, nbins = max(1L, bin, na.rm = TRUE)) {
    if (nbins > 4096L) stop("allocated an unused factor tally prefix")
    base::tabulate(bin, nbins)
  })
  expect_identical(f(x), list(codes = c(9002L, 9004L, 9008L),
                              counts = rep.int(4000L, 3L), row_codes = raw))
})

test_that("Filtered missingness rows retain stable ties without sorting the inventory again", {
  cols <- c(rep(list(c("unknown", "known")), 40L), rep(list(c("ok", "ok")), 5L))
  d <- vctrs::new_data_frame(stats::setNames(cols, sprintf("item%02d", 1:45)))
  run <- function(fn) utils::capture.output(result <- fn(d, show_all = FALSE))
  ref <- run(check_na)
  f <- with_test_bindings(check_na, order = function(...) {
    if (identical(as.list(substitute(list(...)))[[2L]], quote(counts)))
      stop("resorted already ordered filtered missingness counts")
    base::order(...)
  })
  expect_identical(run(f), ref)
})

test_that("Missing and special summary counts are reused for aliased columns", {
  x <- rep(c("Unknown", "observed", NA_character_), 420L)
  d <- vctrs::new_data_frame(list(first = x, second = x))
  f <- check_na
  count <- .count_special_values
  calls <- 0L
  environment(f) <- list2env(list(.count_special_values = function(x, ...) {
    calls <<- calls + 1L
    if (calls > 1L) stop("rescanned shared special-value data")
    count(x, ...)
  }), parent = environment(f))
  expected_output <- capture.output(expected <- check_na(d, special = "^unknown$"))
  actual_output <- capture.output(actual <- f(d, special = "^unknown$"))
  expect_identical(actual_output, expected_output)
  expect_identical(actual[["_data"]], expected[["_data"]])
  expect_identical(actual[["_styles"]], expected[["_styles"]])
  expect_identical(calls, 1L)
})

test_that("Missing-only reports reuse alias counts", {
  x <- c(NA_integer_, seq_len(1300L))
  data <- data.frame(a = x, b = x)
  fn <- check_na
  inspected <- 0L
  original <- .count_missing_values
  environment(fn) <- list2env(list(.count_missing_values = function(x) {
    inspected <<- inspected + 1L
    original(x)
  }), parent = environment(fn))
  want <- check_na(data, special = character())
  actual <- fn(data, special = character())
  expect_identical(actual$summary, want$summary)
  expect_identical(inspected, 1L)
})

test_that("Wholly missing text columns skip special marker checks", {
  x <- rep.int(NA_character_, 4096L)
  d <- data.frame(missing = x, actual = rep(c("not available", "observed"), 2048L))
  fn <- check_na
  count <- .count_special_values
  environment(fn) <- list2env(list(.count_special_values = function(x, ...) {
    if (!is.object(x) && is.character(x) && all(is.na(x))) stop("checked markers in wholly missing text")
    count(x, ...)
  }), parent = environment(fn))
  expected <- check_na(d)
  actual <- fn(d)
  expect_identical(actual[["_data"]], expected[["_data"]])
})

test_that("Special marker detection leaves ordinary phrase spacing untouched", {
  values <- c("not available", "Not  available", "  Unknown", "Not\tavailable",
              "not\u00a0available", "label regular", "\n", "not applicable", NA)
  expected <- c(TRUE, TRUE, TRUE, TRUE, TRUE, FALSE, TRUE, TRUE, FALSE)
  f <- with_test_bindings(.is_special_value, gsub = function(pattern, replacement, x, ...) {
    if (identical(pattern, "[\\h\\v]+") &&
        ("not available" %in% x || "label regular" %in% x))
      stop("normalized already ordinary phrase spacing")
    base::gsub(pattern, replacement, x, ...)
  })
  expect_identical(f(values), expected)
  expect_identical(f(values, "^not available$"), c(TRUE, TRUE, FALSE, TRUE, TRUE, FALSE, FALSE, FALSE, FALSE))
})

test_that("All-missing integers and flags need only one finite-range sentinel", {
  fn <- with_test_bindings(.count_missing_values, max = function(..., na.rm = FALSE) {
    args <- list(...)
    if (length(args) == 2L && (is.integer(args[[2L]]) || is.logical(args[[2L]])) &&
        length(args[[2L]]) >= 1024L) stop("rescanned absent integer storage for a maximum")
    base::max(..., na.rm = na.rm)
  })
  expect_identical(fn(rep.int(NA_integer_, 1440L)), 1440L)
  expect_identical(fn(rep.int(NA, 1440L)), 1440L)
  values <- c(NA_real_, Inf, rep.int(NA_real_, 1438L))
  expect_identical(fn(values), 1439L)
})

test_that("Full pattern matches keep the original native data frame", {
  d <- data.frame(x1 = c("known", NA), x2 = c(1, 2))
  expected <- suppressMessages(check_na(d, pattern = "^x"))
  fn <- with_test_bindings(check_na, "[" = function(x, ...) {
    if (rlang::is_reference(x, d)) stop("copied all columns after a full pattern match")
    base::`[`(x, ...)
  })
  expect_identical(suppressMessages(fn(d, pattern = "^x")), expected)
  expect_identical(suppressMessages(check_na(d, pattern = "^x2")), suppressMessages(check_na(d["x2"])))
})

test_that("Shared native calendar columns reuse their missing counts", {
  days <- as.Date("2025-01-01") + seq_len(1330L)
  days[c(4L, 6L)] <- NA
  d <- vctrs::new_data_frame(list(a = days, b = days))
  f <- check_na
  visits <- 0L
  original <- .count_missing_values
  environment(f) <- list2env(list(.count_missing_values = function(x) {
    if (inherits(x, "Date")) visits <<- visits + 1L
    original(x)
  }), parent = environment(f))
  for (pattern in list(NULL, character())) {
    run <- function(fn) suppressMessages(fn(d, special = pattern))[["_data"]]
    expect_identical(run(f), run(check_na))
  }
  expect_identical(visits, 2L)
})

test_that("Factors without declared levels use their known missing count", {
  value <- factor(rep(NA_character_, 1430L))
  f <- with_test_bindings(.count_missing_values, unclass = function(x) {
    if (is.factor(x) && !nlevels(x)) stop("read every factor code without any declared levels")
    base::unclass(x)
  })
  expect_identical(f(value), length(value))
  explicit <- addNA(ordered(rep(c("yes", NA), 715L)))
  explicit <- structure(replace(as.integer(explicit), 6L, NA_integer_),
    levels = levels(explicit), class = class(explicit))
  expect_identical(f(explicit), sum(is.na(explicit)))
})

test_that("Unordered sparse factors skip the full descending code allocation", {
  codes <- rep(c(4999L, 2L, 403L, 1003L), 540L)
  codes[[13L]] <- NA_integer_
  categories <- c(sprintf("k%05d", seq_len(4998L)), NA_character_, "other")
  x <- structure(codes, levels = categories, class = "factor")
  f <- with_test_bindings(.factor_tally, "-" = function(e1, e2) {
    if (missing(e2) && identical(substitute(e1), quote(row_codes)))
      stop("negated a whole unordered sparse factor")
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  })
  out <- f(x)
  expected <- tabulate(codes, nbins = length(categories))
  expect_identical(out[["codes"]], which(expected > 0L))
  expect_identical(out[["counts"]], expected[expected > 0L])
  expect_identical(out[["row_codes"]], codes)
})

test_that("Special patterns reuse sparse matched row positions", {

  x <- sprintf("safe%05d", seq_len(2200L))
  x[113L] <- "onehit"
  x[116L] <- "twohit"
  x[119L] <- "threehit"
  f <- with_test_bindings(.is_special_value, "!" = function(x) {
    if (identical(substitute(x), quote(matched)) && length(x) > 1000L)
      stop("allocated a full complement mask for a sparse marker pattern")
    base::`!`(x)
  })
  patterns <- c("^absent$", "^onehit$", "^twohit$", "^threehit$")
  expect_identical(which(f(x, patterns)), c(113L, 116L, 119L))

})

test_that("Aliased packed factor columns validate their shared codes once", {

  n <- 6000L
  v <- factor(rep(letters[1:8], length.out = n))
  d <- vctrs::new_data_frame(list(a = v, middle = factor(rep(c("m", "n"), each = n / 2L)), z = v))
  scans <- 0L
  f <- with_test_bindings(.factor_cell_counts, unclass = function(x) {
    if (rlang::is_reference(x, v)) scans <<- scans + 1L
    base::unclass(x)
  })
  expect_identical(f(d, names(d), "n"), .factor_cell_counts(d, names(d), "n"))
  expect_identical(scans, 1L)

})

test_that("Disabled marker reporting starts with known zero marker counts", {
  d <- data.frame(a = c(1, NA, 3), b = c("a", "NA", "yes"), c = c(NA, NA, 5))
  f <- with_test_bindings(check_na, min = function(x, ...) {
    if (identical(substitute(x), quote(special_count))) stop("performed redundant work")
    base::min(x, ...)
  })
  run <- function(fn) {
    invisible(capture.output(out <- fn(d, special = character(), show_all = TRUE)))
    out[["_data"]]
  }
  expect_identical(run(f), run(check_na))
})

test_that("Packed factor cell decoding does not divide its last remaining field", {
  d <- data.frame(a = factor(rep(1:4, 1200L)), b = factor(rep(1:3, 1600L)))
  f <- with_test_bindings(.factor_cell_counts, "%/%" = function(a, b) {
    if (identical(substitute(a), quote(id)) && b == 4L) stop("performed redundant work")
    base::"%/%"(a, b)
  })
  expect_identical(f(d, names(d), "n"), .factor_cell_counts(d, names(d), "n"))
})

test_that("Quality reports with zero special markers skip their shading pass", {
  d <- data.frame(x = c(1, NA, 2), y = c(NA, 3, 5))
  f <- with_test_bindings(check_na, max = function(x, ...) {
    if (identical(substitute(x), quote(percent)) && length(x) == 2L && all(x == 0)) stop("performed redundant work")
    base::max(x, ...)
  })
  run <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = TRUE)))
    out[["_data"]]
  }
  expect_identical(run(f), run(check_na))
})

test_that("Wholly missing factor rows need no level-frequency table", {
  f <- with_test_bindings(.factor_tally, "tabulate" = function(x, ...) {
    if (identical(substitute(x), quote(row_codes)) && length(x) == 2000L) stop("performed redundant work")
    base::"tabulate"(x, ...)
  })
  x <- factor(rep(NA_character_, 2000L), levels = sprintf("g%04d", seq_len(1800L)))
  tally <- f(x)
  expect_identical(tally, .factor_tally(x))
  expect_identical(tally$codes, integer())
})

test_that("One-level factors with missing rows do not scan category bounds", {
  f <- with_test_bindings(.factor_tally, "min" = function(x, ...) {
    if (identical(substitute(x), quote(row_codes))) stop("performed redundant work")
    base::"min"(x, ...)
  })
  x <- factor(rep("one", 1400L))
  x[700L] <- NA
  expect_identical(f(x), .factor_tally(x))
  expect_identical(f(x)$counts, 1399L)
  expect_identical(f(x[700L])$counts, integer())
})

test_that("Unequal endpoint counts avoid a full report uniformity check", {
  f <- with_test_bindings(check_na, "min" = function(x, ...) {
    if (identical(substitute(x), quote(count)) && length(x) >= 32L) stop("performed redundant work")
    base::"min"(x, ...)
  })
  cols <- lapply(seq_len(36L), function(n) replace(seq_len(40L), seq_len(n), NA_integer_))
  d <- vctrs::new_data_frame(setNames(cols, sprintf("col%02d", seq_along(cols))))
  expect_identical(f(d)[["_data"]], check_na(d)[["_data"]])
})

test_that("Constant text markers avoid computing consecutive run lengths", {
  values <- rep.int("Unknown", 1600L)
  f <- with_test_bindings(.count_special_values, getNamespaceExports = function(ns) {
    if (identical(ns, "vctrs")) stop("performed redundant work")
    base::getNamespaceExports(ns)
  })
  expect_identical(f(values), .count_special_values(values))
  expect_identical(f(values, special = "never matches"), 0)
  expect_identical(f(rep.int("", 1024L)), 1024)
})

test_that("One-based sparse factor counts bin their observed codes directly", {
  x <- structure(rep(c(3L, 1L, 2L, NA_integer_), 360L),
                 levels = sprintf("f-%04d", seq_len(2000L)), class = "factor")
  f <- with_test_bindings(.factor_tally, "-" = function(x, ...) {
    if (identical(substitute(x), quote(row_codes)) && length(x) == 1440L && min(x, na.rm = TRUE) == 1L) stop("performed redundant work")
    base::"-"(x, ...)
  })
  expect_identical(f(x), .factor_tally(x))
  expect_identical(f(x)$counts, rep.int(360L, 3L))
})

test_that("Keep populated compact factor bins without gathering them again", {
  f <- with_test_bindings(.factor_tally, "which" = function(x, ...) {
    if (identical(substitute(x), quote(counts > 0L))) stop("performed redundant work")
    base::"which"(x, ...)
  })
  codes <- rep(c(23L, 21L, 22L, NA_integer_), 340L)
  x <- structure(codes, levels = as.character(seq_len(2500L)), class = "factor")
  counts <- tabulate(codes, nbins = 2500L)
  expect_identical(f(x), list(codes = which(counts > 0L),
                              counts = counts[counts > 0L], row_codes = codes))
})

test_that("Probe descending factor permutations before negating dense codes", {
  f <- with_test_bindings(.factor_tally, "-" = function(e1, e2) {
    if (missing(e2) && identical(substitute(e1), quote(row_codes))) stop("performed redundant work")
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  })
  codes <- c(1400L, 2:1399, 1L)
  x <- structure(codes, levels = as.character(seq_len(1400L)), class = "factor")
  counts <- tabulate(codes, nbins = 1400L)
  expect_identical(f(x), list(codes = which(counts > 0L),
                              counts = counts[counts > 0L], row_codes = codes))
})

test_that("Reuse the minimum code across high factor ranges", {
  f <- with_test_bindings(.factor_tally, "min" = function(x, ...) {
    if (identical(substitute(x), quote(last)) && length(list(...)[[1L]]) == 12000L) stop("performed redundant work")
    base::"min"(x, ...)
  })
  codes <- rep(c(5001L, 5003L, 5002L), 4000L)
  x <- structure(codes, levels = as.character(seq_len(10000L)), class = "factor")
  counts <- tabulate(codes, nbins = 10000L)
  expect_identical(f(x), list(codes = which(counts > 0L),
                              counts = counts[counts > 0L], row_codes = codes))
})

test_that("Identify missing codes early in wide dense factors", {
  f <- with_test_bindings(.factor_tally, "seq.int" = function(x, ...) {
    if (identical(substitute(x), quote(1L))) stop("performed redundant work")
    base::"seq.int"(x, ...)
  })
  codes <- rep.int(NA_integer_, 10000L)
  x <- structure(codes, levels = as.character(seq_len(8400L)), class = "factor")
  counts <- tabulate(codes, nbins = 8400L)
  expect_identical(f(x), list(codes = which(counts > 0L),
                              counts = counts[counts > 0L], row_codes = codes))
})

test_that("Decode a single varying factor from retained cell positions", {
  f <- with_test_bindings(.factor_cell_counts, "-" = function(x, ...) {
    if (identical(substitute(x), quote(kept))) stop("performed redundant work")
    base::"-"(x, ...)
  })
  d <- data.frame(a = factor(rep(c(1L, 3L), 2400L), levels = 1:3), b = factor("fixed"))
  got <- f(d, names(d), "n")
  expect_identical(as.integer(got$a), c(1L, 3L))
  expect_identical(got$n, c(2400L, 2400L))
})

test_that("End special marker searches once all remaining values match", {
  f <- with_test_bindings(.is_special_value, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(remaining_values)) && identical(substitute(i), quote(-matched))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- c("a", "b", "a", NA_character_)
  expect_identical(f(x, c("^a$", "^b$", "z")), c(TRUE, TRUE, TRUE, FALSE))
})

test_that("Normalize wholly padded marker labels without a full subset copy", {
  f <- with_test_bindings(.is_special_value, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(u)) && identical(substitute(i), quote(ws))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  labels <- c(" NA ", "  not  stated", " other ", "\u00a0unknown")
  expect_identical(f(labels), c(TRUE, TRUE, FALSE, TRUE))
})

test_that("Count fully marked character runs from their total length", {
  f <- with_test_bindings(.count_special_values, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(sizes))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  skip_if_not("vec_run_sizes" %in% getNamespaceExports("vctrs"))
  expect_identical(f(rep(c("NA", "unknown"), each = 1200L)), 2400)
  expect_identical(f(rep(c("x", "y"), each = 1200L)), 0)
})

test_that("Count fully marked factor dictionaries from nonmissing rows", {
  f <- with_test_bindings(check_na, ".factor_tally" = function(x, ...) {
    if (is.factor(x)) stop("performed redundant work")
    .factor_tally(x, ...)
  })
  d <- data.frame(x = factor(rep(c("missing", "NA", NA), 1600L)))
  run <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = TRUE)))
    out[["_data"]]
  }
  expect_identical(run(f), run(check_na))
})

test_that("Skip marker dispatch for nontext data quality columns", {
  f <- with_test_bindings(check_na, ".count_special_values" = function(x, ...) {
    if (is.numeric(x)) stop("performed redundant work")
    .count_special_values(x, ...)
  })
  d <- data.frame(a = c(1, NA, 3), b = c("a", "NA", "yes"), c = c(NA, NA, 5))
  run <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = TRUE)))
    out[["_data"]]
  }
  expect_identical(run(f), run(check_na))
})

test_that("Reuse complete factor marker flags in dictionary order", {
  f <- with_test_bindings(check_na, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(previous_hits)) && identical(substitute(i), quote(tally$codes))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  d <- data.frame(x = factor(rep(c("missing", "yes", NA), 1600L)))
  run <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = TRUE)))
    out[["_data"]]
  }
  expect_identical(run(f), run(check_na))
})

test_that("Skip descending order checks for completely tied reports", {
  f <- with_test_bindings(check_na, "is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(-missing_count))) stop("performed redundant work")
    base::"is.unsorted"(x, ...)
  })
  d <- as.data.frame(setNames(rep(list(c("x", NA_character_, "yes")), 64L), paste0("v", 1:64)))
  run <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = TRUE)))
    out[["_data"]]
  }
  expect_identical(run(f), run(check_na))
})

test_that("Order quality reports by missingness alone for tied marker totals", {
  f <- with_test_bindings(check_na, "order" = function(x, ...) {
    if (identical(substitute(x), quote(missing_count)) && ...length() > 1L) stop("performed redundant work")
    base::"order"(x, ...)
  })
  d <- data.frame(a = c(1, NA, 3), b = c("a", "NA", "yes"), c = c(NA, NA, 5))
  run <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = TRUE, special = character())))
    out[["_data"]]
  }
  expect_identical(run(f), run(check_na))
})

test_that("Select missing columns directly when markers are disabled", {
  f <- with_test_bindings(check_na, "+" = function(e1, e2) {
    if (identical(substitute(e1), quote(missing_count))) stop("performed redundant work")
    base::"+"(e1, e2)
  })
  d <- data.frame(a = c(1, NA, 3), b = c("a", "NA", "yes"), c = c(NA, NA, 5))
  run <- function(fn) {
    invisible(capture.output(out <- fn(d, special = character())))
    out[["_data"]]
  }
  expect_identical(run(f), run(check_na))
})

test_that("Reuse selected marker totals when sorting filtered columns", {
  f <- with_test_bindings(check_na, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(special_count)) && identical(substitute(i), quote(selected))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  d <- data.frame(a = c(1, NA, 3), b = c("a", "NA", "yes"), c = c(NA, NA, 5))
  run <- function(fn) {
    invisible(capture.output(out <- fn(d, special = character())))
    out[["_data"]]
  }
  expect_identical(run(f), run(check_na))
})

test_that("Keep already ranked quality counts in their source columns", {
  f <- with_test_bindings(check_na, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(missing_count)) && identical(substitute(i), quote(rows))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  d <- as.data.frame(setNames(rep(list(c("x", NA_character_, "yes")), 64L), paste0("v", 1:64)))
  run <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = TRUE)))
    out[["_data"]]
  }
  expect_identical(run(f), run(check_na))
})

test_that("Reuse missing-only report totals without a marker comparison", {
  f <- with_test_bindings(check_na, "sum" = function(x, ...) {
    if (identical(substitute(x), quote(res_na$special_count > 0))) stop("performed redundant work")
    base::"sum"(x, ...)
  })
  d <- data.frame(a = c(1, NA, 3), b = c("a", "NA", "yes"), c = c(NA, NA, 5))
  run <- function(fn) {
    invisible(capture.output(out <- fn(d, special = character(), show_all = TRUE)))
    out[["_data"]]
  }
  expect_identical(run(f), run(check_na))
})

test_that("Skip the missingness shading pass when no selected column has gaps", {
  f <- with_test_bindings(check_na, "max" = function(x, ...) {
    if (identical(substitute(x), quote(percent))) stop("performed redundant work")
    base::"max"(x, ...)
  })
  d <- data.frame(a = 1:3, b = c("alpha", "beta", "yes"))
  run <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = TRUE)))
    out[["_data"]]
  }
  expect_identical(run(f), run(check_na))
})

test_that("Reuse complete shading band assignments in data quality tables", {
  f <- with_test_bindings(check_na, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(bands)) && identical(substitute(i), quote(rows))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  d <- data.frame(a = c(1, NA, 3), b = c("a", "NA", "yes"), c = c(NA, NA, 5))
  run <- function(fn) {
    invisible(capture.output(out <- fn(d, special = character())))
    out[["_data"]]
  }
  expect_identical(run(f), run(check_na))
})

test_that("Bypass marker dictionaries for factors without observed levels", {
  f <- with_test_bindings(.count_special_values, ".is_special_value" = function(x, ...) {
    if (length(x) == 0L) stop("performed redundant work")
    .is_special_value(x, ...)
  })
  x <- factor(rep(NA_character_, 800L), levels = c("NA", "no"))
  expect_identical(f(x), 0)
  expect_identical(f(factor(c(NA, "NA"), exclude = NULL)), 1)
})

test_that("Count short sparse single-code factors without a sort or join", {
  f <- with_test_bindings(.factor_tally, "sort" = function(x, ...) {
    if (identical(substitute(x), quote(distinct))) stop("performed redundant work")
    base::"sort"(x, ...)
  })
  for (code in c(300L, NA_integer_)) {
    x <- structure(rep(code, 120L), levels = as.character(1:400), class = "factor")
    expect_identical(f(x), .factor_tally(x))
  }
})

test_that("Retain sorted sparse dictionaries after duplicate removal", {
  f <- with_test_bindings(.factor_tally, "sort" = function(x, ...) {
    if (identical(substitute(x), quote(distinct))) stop("performed redundant work")
    base::"sort"(x, ...)
  })
  codes <- rep(c(2L, 100L, 190L), each = 40L)
  x <- structure(codes, levels = as.character(1:250), class = "factor")
  expect_identical(f(x), list(codes = c(2L, 100L, 190L), counts = rep(40L, 3L), row_codes = codes))
})

test_that("Start factor cell packing without an empty alias search", {
  f <- with_test_bindings(.factor_cell_counts, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(columns)) && identical(substitute(i), quote(varying)) && !length(i)) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- factor(rep(c("y", "x"), 2400L))
  d <- vctrs::new_data_frame(list(a = x, b = factor(rep("b", length(x)))))
  expect_identical(f(d, names(d), "n"), .factor_cell_counts(d, names(d), "n"))
})

test_that("Use the validated key positions for restoring aliased cells", {
  f <- with_test_bindings(.factor_cell_counts, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(columns)) && identical(substitute(i), quote(key == seq_along(key)))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- factor(rep(c("y", "x"), 2400L))
  d <- vctrs::new_data_frame(list(a = x, b = factor(rep("b", length(x)))))
  expect_identical(f(d, names(d), "n"), .factor_cell_counts(d, names(d), "n"))
})

test_that("Skip unmatched position remapping when every residual marker matches", {
  f <- with_test_bindings(.is_special_value, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(remaining)) && identical(substitute(i), quote(matched))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- rep(c("NA", "absent", NA_character_, "unknown"), 500L)
  expect_identical(f(x, c("^NA$", "absent|unknown", "none")), !is.na(x))
})

test_that("Keep initial marker hits in source coordinates", {
  f <- with_test_bindings(.is_special_value, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(remaining)) && identical(substitute(i), quote(matched)) && length(x) == 1600L) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- rep(c("ok", "NA", "clean", "unknown"), 400L)
  expect_identical(f(x, c("absent", "^NA$", "unknown")), rep(c(FALSE, TRUE), 800L))
})

test_that("Keep dense factor counts in place across fully populated local ranges", {
  f <- with_test_bindings(.factor_tally, "which" = function(x, ...) {
    if (identical(substitute(x), quote(counts > 0L))) stop("performed redundant work")
    base::"which"(x, ...)
  })
  levels <- as.character(seq_len(8192L))
  for (start in c(2801L, 8190L)) {
    codes <- rep(c(start, start + 2L, NA_integer_, start + 1L), 2200L)
    x <- structure(codes, levels = levels, class = "factor")
    expect_identical(f(x), list(codes = start + 0:2, counts = rep.int(2200L, 3L), row_codes = codes))
  }
})

test_that("Skip empty regular expression validation in data quality reports", {
  f <- with_test_bindings(check_na, "vapply" = function(x, ...) {
    if (identical(substitute(x), quote(special))) stop("performed redundant work")
    base::"vapply"(x, ...)
  })
  d <- data.frame(a = c("yes", NA, NA), b = c(1, 3, NA), c = 1:3)
  report <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = TRUE)))
    out[["_data"]]
  }
  expect_identical(report(f), report(check_na))
})

test_that("Check quality table column names without an inverse mask", {
  f <- with_test_bindings(check_na, "!" = function(x, ...) {
    if (identical(substitute(x), quote(nzchar(names(data))))) stop("performed redundant work")
    base::"!"(x, ...)
  })
  d <- data.frame(a = c("yes", NA, NA), b = c(1, 3, NA), c = 1:3)
  report <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = TRUE)))
    out[["_data"]]
  }
  expect_identical(report(f), report(check_na))
})

test_that("Use endpoint disagreement to rule out uniform marker counts", {
  f <- with_test_bindings(check_na, "min" = function(x, ...) {
    if (identical(substitute(x), quote(special_count))) stop("performed redundant work")
    base::"min"(x, ...)
  })
  d <- data.frame(a = c("unknown", "a"), b = c("b", NA), c = 1:2)
  report <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = TRUE)))
    out[["_data"]]
  }
  expect_identical(report(f), report(check_na))
})

test_that("Bypass the descending quality probe for rising endpoints", {
  f <- with_test_bindings(check_na, "is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(-missing_count))) stop("performed redundant work")
    base::"is.unsorted"(x, ...)
  })
  d <- as.data.frame(lapply(stats::setNames(1:40, paste0("v", 1:40)),
                            function(k) replace(1:40, seq_len(k), NA_integer_)))
  report <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = TRUE)))
    out[["_data"]]
  }
  expect_identical(report(f), report(check_na))
})

test_that("Filter missing rows directly for unmarked quality reports", {
  f <- with_test_bindings(check_na, "+" = function(e1, e2) {
    if (identical(substitute(e1), quote(missing_count))) stop("performed redundant work")
    base::"+"(e1, e2)
  })
  d <- data.frame(a = c("yes", NA, NA), b = c(1, 3, NA), c = 1:3)
  report <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = FALSE)))
    out[["_data"]]
  }
  expect_identical(report(f), report(check_na))
})

test_that("Reuse the full missing count vector for inclusive quality filters", {
  f <- with_test_bindings(check_na, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(missing_count)) && identical(substitute(i), quote(selected))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  d <- data.frame(a = c("unknown", "a"), b = c("b", NA), c = c(NA, NA))
  report <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = FALSE)))
    out[["_data"]]
  }
  expect_identical(report(f), report(check_na))
})

test_that("Retain original variable names in already ranked quality reports", {
  f <- with_test_bindings(check_na, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(names(data))) && identical(substitute(i), quote(rows))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  d <- data.frame(a = c("yes", NA, NA), b = c(1, 3, NA), c = 1:3)
  report <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = TRUE)))
    out[["_data"]]
  }
  expect_identical(report(f), report(check_na))
})

test_that("Postpone marker run lookup until a repeated text sample warrants it", {
  f <- with_test_bindings(.count_special_values, "getNamespaceExports" = function(x, ...) {
    if (identical(substitute(x), quote("vctrs"))) stop("performed redundant work")
    base::"getNamespaceExports"(x, ...)
  })
  x <- rep(c("not stated", "normal", "N/A", NA_character_), 450L)
  expect_identical(f(x), 900)
  expect_identical(f(x, "^N/A$"), 450)
})

test_that("Read complete factor cell frames without selecting every column", {
  f <- with_test_bindings(.factor_cell_counts, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(data)) && identical(substitute(i), quote(vars))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  x <- factor(rep(c("a", "b"), 2400L))
  d <- vctrs::new_data_frame(list(first = x, second = x, fixed = factor(rep("f", length(x)))))
  expect_identical(f(d, names(d), "n"), .factor_cell_counts(d, names(d), "n"))
})

test_that("Compare a single preceding cell key without a list search", {
  f <- with_test_bindings(.factor_cell_counts, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(columns)) && identical(substitute(i), quote(varying))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  x <- factor(rep(c("a", "b"), 2400L))
  d <- vctrs::new_data_frame(list(first = x, second = x, fixed = factor(rep("f", length(x)))))
  expect_identical(f(d, names(d), "n"), .factor_cell_counts(d, names(d), "n"))
})

test_that("Choose sparse factor sort direction from the first and last codes", {
  f <- with_test_bindings(.factor_tally, "is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(row_codes))) stop("performed redundant work")
    base::"is.unsorted"(x, ...)
  })
  x <- factor(2000:1, levels = 1:10000)
  expect_identical(f(x), .factor_tally(x))
})

test_that("Reconstruct contiguous reversed factor levels from their endpoints", {
  f <- with_test_bindings(.factor_tally, "rev" = function(x, ...) {
    if (identical(substitute(x), quote(row_codes))) stop("performed redundant work")
    base::"rev"(x, ...)
  })
  x <- factor(2000:1, levels = 1:10000)
  expect_identical(f(x), .factor_tally(x))
})

test_that("Count sparse first level observations without a row mask", {
  f <- with_test_bindings(.factor_tally, "is.na" = function(x, ...) {
    if (identical(substitute(x), quote(row_codes))) stop("performed redundant work")
    base::"is.na"(x, ...)
  })
  x <- factor(rep(c(1L, NA_integer_), 1300L), levels = 1:5000)
  expect_identical(f(x)$counts, 1300L)
  expect_identical(f(x), .factor_tally(x))
})

test_that("Reuse occupied one based bins as sparse factor codes", {
  f <- with_test_bindings(.factor_tally, "+" = function(e1, e2) {
    if (identical(substitute(e1), quote(first - 1L))) stop("performed redundant work")
    if (missing(e2)) base::"+"(e1) else base::"+"(e1, e2)
  })
  x <- factor(rep(c(1L, 4L, 6L, NA_integer_), 300L), levels = 1:5000)
  expect_identical(f(x)$codes, c(1L, 4L, 6L))
  expect_identical(f(x), .factor_tally(x))
})

test_that("Defer dense factor run support lookup until after sampling", {
  f <- with_test_bindings(.factor_tally, "getNamespaceExports" = function(x, ...) {
    if (identical(substitute(x), quote("vctrs"))) stop("performed redundant work")
    base::"getNamespaceExports"(x, ...)
  })
  x <- factor(rep(c(3L, 17L, 24L, 81L), 3000L), levels = 1:9000)
  expect_identical(f(x), .factor_tally(x))
})

test_that("Skip factor alias allocation when every cell dimension varies independently", {
  f <- with_test_bindings(.factor_cell_counts, "!=" = function(e1, e2) {
    if (identical(substitute(e1), quote(key))) stop("performed redundant work")
    base::"!="(e1, e2)
  })
  d <- data.frame(a = factor(rep(1:2, 3000L)), b = factor(rep(1:3, 2000L)))
  expect_identical(f(d, names(d), "n"), .factor_cell_counts(d, names(d), "n"))
})

test_that("Avoid testing for constant factors when every field is a varying key", {
  f <- with_test_bindings(.factor_cell_counts, "==" = function(e1, e2) {
    if (identical(substitute(e1), quote(sizes)) && identical(e2, 1L)) stop("performed redundant work")
    base::"=="(e1, e2)
  })
  a <- factor(rep(c("a", "b"), 2500L))
  d <- vctrs::new_data_frame(list(a = a, b = a, c = factor(rep("x", length(a)))))
  expect_identical(f(d, names(d), "n"), .factor_cell_counts(d, names(d), "n"))
})

test_that("Rule out tied missing counts from unequal report endpoints", {
  f <- with_test_bindings(check_na, "min" = function(x, ...) {
    if (identical(substitute(x), quote(missing_count))) stop("performed redundant work")
    base::"min"(x, ...)
  })
  d <- as.data.frame(lapply(stats::setNames(1:40, paste0("v", 1:40)),
                            function(k) replace(1:40, seq_len(k), NA_integer_)))
  report <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = TRUE)))
    out[["_data"]]
  }
  expect_identical(report(f), report(check_na))
})

test_that("Select all columns when tied marker counts are positive", {
  f <- with_test_bindings(check_na, "+" = function(e1, e2) {
    if (identical(substitute(e1), quote(missing_count))) stop("performed redundant work")
    if (missing(e2)) base::"+"(e1) else base::"+"(e1, e2)
  })
  d <- data.frame(a = c("unknown", NA), b = c("unknown", "normal"))
  report <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = FALSE)))
    out[["_data"]]
  }
  expect_identical(report(f), report(check_na))
})

test_that("Check filtered quality report endpoints before testing descending order", {
  f <- with_test_bindings(check_na, "is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(-counts))) stop("performed redundant work")
    base::"is.unsorted"(x, ...)
  })
  d <- as.data.frame(lapply(stats::setNames(1:40, paste0("v", 1:40)),
                            function(k) replace(1:40, seq_len(k), NA_integer_)))
  report <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = FALSE)))
    out[["_data"]]
  }
  expect_identical(report(f), report(check_na))
})

test_that("Count fully marked cached factor levels without another selection", {
  f <- with_test_bindings(check_na, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(tally$counts)) && !missing(i) && identical(substitute(i), quote(hit))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  d <- as.data.frame(setNames(rep(list(factor(c("missing", "unknown", NA))), 8L), letters[1:8]))
  report <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = FALSE)))
    out[["_data"]]
  }
  expect_identical(report(f), report(check_na))
})

test_that("Reuse complete marker totals as observed factor counts", {
  f <- with_test_bindings(check_na, "sum" = function(x, ...) {
    if (identical(substitute(x), quote(tally$counts)) && { sums <<- sums + 1L; sums > 8L }) stop("performed redundant work")
    base::"sum"(x, ...)
  })
  sums <- 0L
  d <- as.data.frame(stats::setNames(rep(list(factor(c("unknown", "NA", NA))), 8L), letters[1:8]))
  report <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = FALSE)))
    out[["_data"]]
  }
  expect_identical(report(f), report(check_na))
})

test_that("Reuse full report order when every selected column has tied markers", {
  f <- with_test_bindings(check_na, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(selected)) && !missing(i) && identical(substitute(i), quote(order(counts, decreasing = TRUE)))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  d <- data.frame(a = c("unknown", NA), b = c("unknown", "normal"))
  report <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = FALSE)))
    out[["_data"]]
  }
  expect_identical(report(f), report(check_na))
})

test_that("Skip marker percentages in disabled quality scans", {
  f <- with_test_bindings(check_na, "/" = function(e1, e2) {
    if (identical(substitute(e1), quote(special_count))) stop("performed redundant work")
    base::"/"(e1, e2)
  })
  d <- data.frame(a = c("unknown", NA), b = c("unknown", "normal"))
  report <- function(fn) {
    invisible(capture.output(out <- fn(d, special = character())))
    out[["_data"]]
  }
  expect_identical(report(f), report(check_na))
})

test_that("Use the known positive count for quality shading", {
  f <- with_test_bindings(check_na, "max" = function(x, ...) {
    if (identical(substitute(x), quote(percent))) stop("performed redundant work")
    base::"max"(x, ...)
  })
  d <- data.frame(a = c("unknown", NA), b = c("unknown", "normal"))
  report <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = FALSE)))
    out[["_data"]]
  }
  expect_identical(report(f), report(check_na))
})

test_that("Bypass empty quality style lookups for unshaded missingness", {
  f <- with_test_bindings(check_na, "which" = function(x, ...) {
    if (identical(substitute(x), quote(lengths(missing_rows) > 0L))) stop("performed redundant work")
    base::"which"(x, ...)
  })
  d <- data.frame(a = c("unknown", "ok"), b = 1:2)
  report <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = FALSE)))
    out[["_data"]]
  }
  expect_identical(report(f), report(check_na))
})

test_that("Reuse the dense factor sample for adjacent comparisons", {
  f <- with_test_bindings(.factor_tally, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(row_codes)) && !missing(i) && identical(substitute(i), quote(probe)) && { reads <<- reads + 1L; reads > 1L }) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  reads <- 0L
  x <- factor(rep(100:1, each = 100), levels = 1:8500)
  expect_identical(f(x), .factor_tally(x))
})

test_that("Bypass distinct keys for short missing sparse factors", {
  f <- with_test_bindings(.factor_tally, "unique" = function(x, ...) {
    if (identical(substitute(x), quote(row_codes))) stop("performed redundant work")
    base::"unique"(x, ...)
  })
  x <- factor(rep(NA_integer_, 30), levels = 1:5000)
  expect_identical(f(x), .factor_tally(x))
})

test_that("Avoid ordering a complete pair of short sparse factor keys", {
  f <- with_test_bindings(.factor_tally, "sort" = function(x, ...) {
    if (identical(substitute(x), quote(distinct))) stop("performed redundant work")
    base::"sort"(x, ...)
  })
  x <- factor(rep(c(37, 2), 30), levels = 1:5000)
  expect_identical(f(x), .factor_tally(x))
})

test_that("Build the initial list of variable cell dimensions without a full mask", {
  f <- with_test_bindings(.factor_cell_counts, "which" = function(x, ...) {
    if (identical(substitute(x), quote(sizes > 1L))) stop("performed redundant work")
    base::"which"(x, ...)
  })
  d <- data.frame(a = factor(rep(1:2, 3000)), b = factor(rep(1:3, 2000)))
  expect_identical(f(d, names(d), "n"), .factor_cell_counts(d, names(d), "n"))
})

test_that("Use a trailing missing number to bypass a redundant presence scan", {
  f <- with_test_bindings(.count_missing_values, "anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant anyNA call")
    base::`anyNA`(x, ...)
  })
  expect_identical(f(c(1:5000, NA_integer_)), 1L)
  expect_identical(f(c(rep(TRUE, 3000L), NA)), 1L)
})

test_that("Count special text runs using cumulative ends", {
  f <- with_test_bindings(.count_special_values, "-" = function(x, ...) {
    if (identical(substitute(x), quote(cumsum(sizes)))) stop("redundant - call")
    base::`-`(x, ...)
  })
  x <- rep(c("unknown", "a", NA, "unknown"), each = 400L)
  expect_identical(f(x), 800)
  expect_identical(f(x, "a"), 400)
})

test_that("Check both sparse factor endpoints before allocating a missingness mask", {
  f <- with_test_bindings(.factor_tally, "is.na" = function(x, ...) {
    if (identical(substitute(x), quote(row_codes))) stop("redundant is.na call")
    base::`is.na`(x, ...)
  })
  x <- structure(c(NA_integer_, 2L, 3L, 2L), levels = as.character(1:5000), class = "factor")
  y <- f(x)
  expect_identical(y$codes, 2:3)
  expect_identical(y$counts, c(2L, 1L))
})

test_that("Count a short sparse factor with one observed code and missing values directly", {
  f <- with_test_bindings(.factor_tally, "match" = function(x, ...) {
    if (identical(substitute(x), quote(row_codes))) stop("redundant match call")
    base::`match`(x, ...)
  })
  x <- structure(rep(c(NA_integer_, 49L, 49L), 17L), levels = as.character(1:5000), class = "factor")
  y <- f(x)
  expect_identical(y$codes, 49L)
  expect_identical(y$counts, 34L)
})

test_that("Count two short sparse factor levels by complement", {
  f <- with_test_bindings(.factor_tally, "match" = function(x, ...) {
    if (identical(substitute(x), quote(row_codes))) stop("redundant match call")
    base::`match`(x, ...)
  })
  x <- structure(rep(c(400L, 2L, 400L), 300L), levels = as.character(1:5000), class = "factor")
  y <- f(x)
  expect_identical(y$codes, c(2L, 400L))
  expect_identical(y$counts, c(300L, 600L))
})

test_that("Skip the minimum scan for sparse codes starting at the first level", {
  f <- with_test_bindings(.factor_tally, "min" = function(x, ...) {
    if (identical(substitute(x), quote(last))) stop("redundant min call")
    base::`min`(x, ...)
  })
  x <- structure(rep(c(1L, 3L, NA_integer_), 500L), levels = as.character(1:5000), class = "factor")
  y <- f(x)
  expect_identical(y$codes, c(1L, 3L))
  expect_identical(y$counts, c(500L, 500L))
})

test_that("Test dense factor repetition before probing descending order", {
  f <- with_test_bindings(.factor_tally, "-" = function(x, ...) {
    if (identical(substitute(x), quote(sampled))) stop("redundant - call")
    base::`-`(x, ...)
  })
  x <- structure(rep(8192:1, 2L), levels = as.character(1:8192), class = "factor")
  y <- f(x)
  expect_identical(y$codes, 1:8192)
  expect_identical(y$counts, rep.int(2L, 8192L))
})

test_that("Rule out high bin sampling from the first dense factor code", {
  f <- with_test_bindings(.factor_tally, "seq.int" = function(x, ...) {
    if (identical(substitute(x), quote(1L)) && identical(list(...)[[1L]], 12000L)) stop("redundant seq.int call")
    base::`seq.int`(x, ...)
  })
  x <- structure(rep(c(1L, 9800L), 6000L), levels = as.character(1:10000), class = "factor")
  y <- f(x)
  expect_identical(y$codes, c(1L, 9800L))
  expect_identical(y$counts, c(6000L, 6000L))
})

test_that("Skip the maximum scan for sparse codes ending at the final level", {
  f <- with_test_bindings(.factor_tally, "max" = function(x, ...) {
    if (identical(substitute(x), quote(0L))) stop("redundant max call")
    base::`max`(x, ...)
  })
  x <- structure(rep(c(4999L, 5000L), 900L), levels = as.character(1:5000), class = "factor")
  y <- f(x)
  expect_identical(y$codes, 4999:5000)
  expect_identical(y$counts, c(900L, 900L))
})

test_that("Reject oversized factor dimensions before searching for aliases", {
  f <- with_test_bindings(.factor_cell_counts, "seq_along" = function(x, ...) {
    if (identical(substitute(x), quote(columns))) stop("redundant seq_along call")
    base::`seq_along`(x, ...)
  })
  d <- data.frame(a = factor(1:5000), b = factor(rep(1:2, 2500L)))
  expect_null(f(d, names(d), "n"))
})

test_that("Reuse initial cell keys for an entirely varying factor frame", {
  f <- with_test_bindings(.factor_cell_counts, "seq_along" = function(x, ...) {
    if (identical(substitute(x), quote(sizes))) stop("redundant seq_along call")
    base::`seq_along`(x, ...)
  })
  d <- data.frame(a = factor(rep(1:2, each = 2500L)), b = factor(rep(2:1, 2500L)))
  z <- f(d, names(d), "n")
  expect_identical(z$n, rep.int(1250L, 4L))
  expect_identical(as.integer(z$b), c(1L, 2L, 1L, 2L))
})

test_that("Bypass minimum frequency calculation for constant cell keys", {
  f <- with_test_bindings(.factor_cell_counts, "min" = function(x, ...) {
    if (identical(substitute(x), quote(counts))) stop("redundant min call")
    base::`min`(x, ...)
  })
  d <- data.frame(a = factor(rep("a", 4096)), b = ordered(rep("b", 4096)))
  z <- f(d, names(d), "n")
  expect_identical(z$n, 4096L)
  expect_identical(z$b, ordered("b"))
})

test_that("Decode factor cells with a direct reverse iterator", {
  f <- with_test_bindings(.factor_cell_counts, "rev" = function(x, ...) {
    if (identical(substitute(x), quote(seq_along(vars)))) stop("redundant rev call")
    base::`rev`(x, ...)
  })
  d <- data.frame(a = factor(rep(1:2, each = 2500L)), b = factor(rep(2:1, 2500L)))
  z <- f(d, names(d), "n")
  expect_identical(z$n, rep.int(1250L, 4L))
  expect_identical(as.integer(z$b), c(1L, 2L, 1L, 2L))
})

test_that("Reuse the identity index when marking sparse cell aliases", {
  f <- with_test_bindings(.factor_cell_counts, "seq_along" = function(x, ...) {
    if (identical(substitute(x), quote(key))) stop("redundant seq_along call")
    base::`seq_along`(x, ...)
  })
  x <- factor(rep(1:2, 2500L))
  d <- structure(list(a = x, b = x), class = "data.frame", row.names = 1:5000)
  z <- f(d, names(d), "n")
  expect_identical(z$n, c(2500L, 2500L))
  expect_identical(z$a, z$b)
})

test_that("Search an unmatched dictionary directly with the last custom pattern", {
  f <- with_test_bindings(.is_special_value, "seq_along" = function(x, ...) {
    if (identical(substitute(x), quote(values))) stop("redundant seq_along call")
    base::`seq_along`(x, ...)
  })
  x <- c("x", "missing", NA, "X", "b")
  expect_identical(f(x, c("^none$", "^x$")), c(TRUE, FALSE, FALSE, TRUE, FALSE))
})

test_that("Reuse the native missingness probe for long vector endpoints", {
  f <- with_test_bindings(.count_missing_values, "is.na" = function(x, ...) {
    if (identical(substitute(x), quote(x[[length(x)]])) || identical(substitute(x), quote(x[[n]]))) stop("redundant is.na call")
    base::`is.na`(x, ...)
  })
  expect_identical(f(seq_len(20000L)), 0L)
  expect_identical(f(c(rep(0, 1023L), NA_real_)), 1L)
  expect_identical(f(rep(NaN, 5000L)), 5000L)
})

test_that("Detect leading gaps before scanning long numeric columns", {
  f <- with_test_bindings(.count_missing_values, "anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant anyNA call")
    base::`anyNA`(x, ...)
  })
  x <- c(NaN, rep(2, 2047L))
  expect_identical(f(x), 1L)
})

test_that("Exclude observed interior values from all missing range checks", {
  f <- with_test_bindings(.count_missing_values, "min" = function(x, ...) {
    if (identical(substitute(x), quote(Inf))) stop("redundant min call")
    base::`min`(x, ...)
  })
  x <- rep(NA_real_, 2048L)
  x[[1024L]] <- 0
  expect_identical(f(x), 2047L)
})

test_that("Skip whitespace matching for an entirely absent custom dictionary", {
  f <- with_test_bindings(.is_special_value, "grep" = function(x, ...) {
    if (identical(substitute(x), quote(changed_space))) stop("redundant grep call")
    base::`grep`(x, ...)
  })
  expect_identical(f(rep(NA_character_, 2048L), c("NA", "N/A")), logical(2048L))
})

test_that("Use a known trailing gap to select present marker strings", {
  f <- with_test_bindings(.is_special_value, "anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(u))) stop("redundant anyNA call")
    base::`anyNA`(x, ...)
  })
  expect_identical(f(c("red", "na", NA), c("na", "blue")), c(FALSE, TRUE, FALSE))
})

test_that("Reuse the first custom marker match summary", {
  f <- .is_special_value
  scans <- 0L
  environment(f) <- list2env(list("any" = function(x, ...) {
    if (identical(substitute(x), quote(hit))) {
      scans <<- scans + 1L
      if (scans > 1L) stop("redundant first pattern check")
    }
    base::any(x, ...)
  }), parent = environment(f))
  x <- c("one", "two", "other")
  patterns <- c("one", "two")
  expect_identical(f(x, patterns), .is_special_value(x, patterns))
})

test_that("Avoid an all hit reduction when the first pattern missed everything", {
  f <- with_test_bindings(.is_special_value, "all" = function(x, ...) {
    if (identical(substitute(x), quote(hit))) stop("redundant all call")
    base::`all`(x, ...)
  })
  x <- rep(c("y", "z", "ok"), 512L)
  patterns <- c("^x$", "^y$", "^z$")
  expect_identical(f(x, patterns), .is_special_value(x, patterns))
})

test_that("Use a full dictionary hit vector when a later marker covers all rows", {
  f <- with_test_bindings(.is_special_value, "[<-" = function(x, i, ...) {
    if (identical(substitute(i), quote(remaining))) stop("redundant [<- call")
    base::`[<-`(x, i, ...)
  })
  expect_identical(f(c("a", "b", NA), c("x", "[ab]", "y")), c(TRUE, TRUE, FALSE))
})

test_that("Use a missing trailing code to count a single factor level directly", {
  f <- with_test_bindings(.factor_tally, "anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(row_codes))) stop("redundant anyNA call")
    base::`anyNA`(x, ...)
  })
  x <- factor(c(rep(1L, 2048L), NA), levels = seq_len(1L))
  expect_identical(f(x), .factor_tally(x))
})

test_that("Read a single observed sparse factor code without sorting", {
  f <- with_test_bindings(.factor_tally, "is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(row_codes))) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  })
  x <- factor(7L, levels = seq_len(40L))
  expect_identical(f(x), .factor_tally(x))
})

test_that("Recognize constant short sparse factors before hashing codes", {
  f <- with_test_bindings(.factor_tally, "unique" = function(x, ...) {
    if (identical(substitute(x), quote(row_codes))) stop("redundant unique call")
    base::`unique`(x, ...)
  })
  x <- factor(rep(23L, 500L), levels = seq_len(2500L))
  expect_identical(f(x), .factor_tally(x))
})

test_that("Count a lone sparse first level with missing rows by tabulation", {
  f <- with_test_bindings(.factor_tally, "==" = function(x, y) {
    if (identical(substitute(x), quote(row_codes)) && identical(substitute(y), quote(code))) stop("redundant == call")
    base::`==`(x, y)
  })
  x <- factor(rep(c(1L, NA), 127L), levels = seq_len(500L))
  expect_identical(f(x), .factor_tally(x))
})

test_that("Read the maximum sparse level from a leading final code", {
  f <- with_test_bindings(.factor_tally, "max" = function(x, ...) {
    if (identical(substitute(x), quote(0L))) stop("redundant max call")
    base::`max`(x, ...)
  })
  x <- factor(rep(c(5000L, 4998L, 4999L), 400L), levels = seq_len(5000L))
  expect_identical(f(x), .factor_tally(x))
})

test_that("Use a final first-level code to bound a sparse factor range", {
  f <- with_test_bindings(.factor_tally, "min" = function(x, ...) {
    if (identical(substitute(x), quote(last))) stop("redundant min call")
    base::`min`(x, ...)
  })
  x <- factor(rep(c(3L, 9L, 1L), 400L), levels = seq_len(5000L))
  expect_identical(f(x), .factor_tally(x))
})

test_that("Reject sorted sparse spans when their endpoints agree", {
  f <- with_test_bindings(.factor_tally, "is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(ordered_codes))) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  })
  x <- factor(rep(c(2L, 4200L, 2L), 400L), levels = seq_len(9000L))
  expect_identical(f(x), .factor_tally(x))
})

test_that("Stop all-missing dense factor checks on an observed middle code", {
  f <- with_test_bindings(.factor_tally, "max" = function(x, ...) {
    if (identical(substitute(x), quote(0L))) stop("redundant max call")
    base::`max`(x, ...)
  })
  x <- factor(c(NA, rep(2L, 2048L), NA), levels = seq_len(3L))
  expect_identical(f(x), .factor_tally(x))
})

test_that("Rule out dense factor uniformity from the middle observation", {
  f <- with_test_bindings(.factor_tally, "min" = function(x, ...) {
    if (identical(substitute(x), quote(row_codes))) stop("redundant min call")
    base::`min`(x, ...)
  })
  x <- factor(c(rep(1L, 500L), rep(2L, 1000L), rep(1L, 500L)), levels = seq_len(5L))
  expect_identical(f(x), .factor_tally(x))
})

test_that("Return the typed empty tally for zero-row factors", {
  f <- with_test_bindings(.factor_tally, "is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(row_codes))) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  })
  x <- factor(integer(), levels = seq_len(32L))
  expect_identical(f(x), list(codes = integer(), counts = integer(), row_codes = integer()))
  expect_identical(f(factor(integer(), levels = 1L)), f(x))
})

test_that("Count a first-level pair without a full logical comparison", {
  f <- with_test_bindings(.factor_tally, "sum" = function(x, ...) {
    if (identical(substitute(x), quote(row_codes == observed[[1L]]))) stop("redundant sum call")
    base::`sum`(x, ...)
  })
  x <- factor(rep(c(9L, 1L), 144L), levels = seq_len(600L))
  expect_identical(f(x), .factor_tally(x))
})

test_that("Validate a single frequency axis from its known size", {
  f <- with_test_bindings(.factor_cell_counts, "max" = function(x, ...) {
    if (identical(substitute(x), quote(0L))) stop("redundant max call")
    base::`max`(x, ...)
  })
  d <- data.frame(a = factor(rep(1:3, 2000L)))
  expect_identical(f(d, names(d), "n"), .factor_cell_counts(d, names(d), "n"))
})

test_that("Bypass varying dimension searches for constant factor grids", {
  f <- with_test_bindings(.factor_cell_counts, "which" = function(x, ...) {
    if (identical(substitute(x), quote(sizes > 1L))) stop("redundant which call")
    base::`which`(x, ...)
  })
  d <- data.frame(a = factor(rep("x", 5000L)), b = factor(rep("y", 5000L)))
  expect_identical(f(d, names(d), "n"), .factor_cell_counts(d, names(d), "n"))
})

test_that("Compare the last varying factor directly for adjacent aliases", {
  f <- with_test_bindings(.factor_cell_counts, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(columns)) && !missing(i) && identical(substitute(i), quote(varying))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  })
  x <- factor(rep(1:3, 2000L))
  d <- data.frame(a = factor(rep(1:2, 3000L)), b = x, c = x)
  expect_identical(f(d, names(d), "n"), .factor_cell_counts(d, names(d), "n"))
})

test_that("Skip alias discovery after retaining every nonconstant cell key", {
  f <- with_test_bindings(.factor_cell_counts, "!=" = function(x, ...) {
    if (identical(substitute(x), quote(key))) stop("redundant != call")
    base::`!=`(x, ...)
  })
  d <- data.frame(a = factor(rep(1L, 6000L)), b = factor(rep(1:2, 3000L)))
  expect_identical(f(d, names(d), "n"), .factor_cell_counts(d, names(d), "n"))
})

test_that("Use the sole categorical column without extending the key list", {
  f <- with_test_bindings(.factor_cell_counts, "c" = function(x, ...) {
    if (identical(substitute(x), quote(varying))) stop("redundant c call")
    base::`c`(x, ...)
  })
  d <- data.frame(a = factor(rep(1:3, 2000L)))
  expect_identical(f(d, names(d), "n"), .factor_cell_counts(d, names(d), "n"))
})

test_that("Pack a pair of factor dimensions without creating an iterator", {
  f <- with_test_bindings(.factor_cell_counts, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(varying)) && !missing(i) && identical(substitute(i), quote(-1L))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  })
  d <- data.frame(a = factor(rep(1:2, 3000L)), b = factor(rep(1:3, 2000L)))
  expect_identical(f(d, names(d), "n"), .factor_cell_counts(d, names(d), "n"))
})

test_that("Recognize empty initial frequency bins before reducing counts", {
  f <- with_test_bindings(.factor_cell_counts, "min" = function(x, ...) {
    if (identical(substitute(x), quote(counts))) stop("redundant min call")
    base::`min`(x, ...)
  })
  d <- data.frame(a = factor(rep(2:3, 2500L), levels = 1:4))
  expect_identical(f(d, names(d), "n"), .factor_cell_counts(d, names(d), "n"))
})

test_that("Use scalar factor codes when the grid has no varying dimension", {
  f <- with_test_bindings(.factor_cell_counts, "rep.int" = function(x, ...) {
    if (identical(substitute(x), quote(1L))) stop("redundant rep.int call")
    base::`rep.int`(x, ...)
  })
  d <- data.frame(a = factor(rep("x", 5000L)), b = factor(rep("y", 5000L)))
  expect_identical(f(d, names(d), "n"), .factor_cell_counts(d, names(d), "n"))
})

test_that("Skip empty cached factor marker selections in quality summaries", {
  f <- with_test_bindings(check_na, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(tally$counts)) && !missing(i) && identical(substitute(i), quote(hit))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  })
  d <- as.data.frame(stats::setNames(rep(list(factor(c("a", "b", NA))), 8L), letters[1:8]))
  report <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = TRUE)))
    out[["_data"]]
  }
  expect_identical(report(f), report(check_na))
})

test_that("Reject tied special counts after finding a smaller interior count", {
  f <- with_test_bindings(check_na, "max" = function(x, ...) {
    if (identical(substitute(x), quote(special_count))) stop("redundant max call")
    base::`max`(x, ...)
  })
  d <- data.frame(a = c("unknown", "ok"), b = c("yes", "no"), c = c("NA", "yes"))
  report <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = TRUE)))
    out[["_data"]]
  }
  expect_identical(report(f), report(check_na))
})

test_that("Stop missing-count uniformity checks at a smaller interior total", {
  f <- with_test_bindings(check_na, "max" = function(x, ...) {
    if (identical(substitute(x), quote(missing_count))) stop("redundant max call")
    base::`max`(x, ...)
  })
  d <- data.frame(a = c(NA, 2), b = c(0, 2), c = c(NA, 1))
  report <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = TRUE)))
    out[["_data"]]
  }
  expect_identical(report(f), report(check_na))
})

test_that("Use the natural report order for tied filtered columns", {
  f <- with_test_bindings(check_na, "order" = function(x, ...) {
    if (identical(substitute(x), quote(counts))) stop("redundant order call")
    base::`order`(x, ...)
  })
  d <- data.frame(a = c(NA, 2), b = c(0, 2), c = c(NA, 1))
  report <- function(fn) {
    invisible(capture.output(out <- fn(d)))
    out[["_data"]]
  }
  expect_identical(report(f), report(check_na))
})

test_that("Reuse known zero special percentages without recomputation", {
  f <- with_test_bindings(check_na, "/" = function(x, ...) {
    if (identical(substitute(x), quote(special_count))) stop("redundant / call")
    base::`/`(x, ...)
  })
  d <- data.frame(a = c(NA, 2), b = c(0, 2), c = c(NA, 1))
  report <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = TRUE)))
    out[["_data"]]
  }
  expect_identical(report(f), report(check_na))
})

test_that("Derive marked column totals from a uniform dictionary count", {
  f <- with_test_bindings(check_na, "sum" = function(x, ...) {
    if (identical(substitute(x), quote(res_na$special_count > 0))) stop("redundant sum call")
    base::`sum`(x, ...)
  })
  d <- data.frame(a = c("unknown", NA), b = c("yes", "NA"))
  report <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = TRUE)))
    list(out[["_data"]], out[["_source_notes"]], out[["_heading"]])
  }
  expect_identical(report(f), report(check_na))
})

test_that("Derive missing column totals from an unmarked filter", {
  f <- with_test_bindings(check_na, "sum" = function(x, ...) {
    if (identical(substitute(x), quote(res_na$missing_count > 0))) stop("redundant sum call")
    base::`sum`(x, ...)
  })
  d <- data.frame(a = c(NA, 2), b = c(0, 2), c = c(NA, 1))
  report <- function(fn) {
    invisible(capture.output(out <- fn(d)))
    list(out[["_data"]], out[["_source_notes"]], out[["_heading"]])
  }
  expect_identical(report(f), report(check_na))
})

test_that("Avoid range reductions on single report percentages", {
  f <- with_test_bindings(check_na, "max" = function(x, ...) {
    if (identical(substitute(x), quote(x)) && length(x) == 1L) stop("redundant max call")
    base::`max`(x, ...)
  })
  d <- data.frame(x = c(NA, 1:9))
  report <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = TRUE)))
    out[["_data"]]
  }
  expect_identical(report(f), report(check_na))
})

test_that("Skip splitting one highlighted quality row into groups", {
  f <- with_test_bindings(check_na, "split" = function(x, ...) {
    if (identical(substitute(x), quote(rows))) stop("redundant split call")
    base::`split`(x, ...)
  })
  d <- data.frame(x = c(NA, 1:9), y = 1:10)
  report <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = TRUE)))
    list(out[["_data"]], out[["_styles"]][c("locname", "rownum", "colname")], out[["_heading"]])
  }
  expect_identical(report(f), report(check_na))
})

test_that("Skip report column sums after establishing zero missingness", {
  f <- with_test_bindings(check_na, "sum" = function(x, ...) {
    if (identical(substitute(x), quote(res_na$missing_count))) stop("redundant sum call")
    base::`sum`(x, ...)
  })
  d <- data.frame(a = c("unknown", "ok"), b = c("yes", "no"), c = c("NA", "yes"))
  report <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = TRUE)))
    list(out[["_data"]], out[["_source_notes"]], out[["_heading"]])
  }
  expect_identical(report(f), report(check_na))
})

test_that("Skip summing unmarked columns in quality report footnotes", {
  f <- with_test_bindings(check_na, "sum" = function(x, ...) {
    if (identical(substitute(x), quote(res_na$special_count))) stop("redundant sum call")
    base::`sum`(x, ...)
  })
  d <- data.frame(a = c(NA, 2), b = c(0, 2), c = c(NA, 1))
  report <- function(fn) {
    invisible(capture.output(out <- fn(d, show_all = TRUE)))
    list(out[["_data"]], out[["_source_notes"]], out[["_heading"]])
  }
  expect_identical(report(f), report(check_na))
})

test_that("Reuse a scalar missingness probe for the leading numeric value", {
  f <- with_test_bindings(.count_missing_values, "is.na" = function(x, ...) {
    if (identical(substitute(x), quote(x[[1L]]))) stop("redundant is.na call")
    base::`is.na`(x, ...)
  })
  expect_identical(f(seq_len(4096L)), 0L)
  expect_identical(f(c(NA, rep(2L, 4095L))), 1L)
  expect_identical(f(rep(NA_real_, 4096L)), 4096L)
})

test_that("Probe both endpoints and the middle of a missingness column together", {
  f <- with_test_bindings(.count_missing_values, "anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant anyNA call")
    base::`anyNA`(x, ...)
  })
  x <- numeric(4096L)
  x[[2048L]] <- NA
  expect_identical(f(x), 1L)
})

test_that("Read reversed sparse factor sequences directly for medium samples", {
  ids <- 300:45
  x <- structure(ids, levels = as.character(seq_len(1000L)), class = "factor")
  counts <- tabulate(ids, nbins = 1000L)
  observed <- which(counts > 0L)
  expect_identical(.factor_tally(x), list(codes = observed, counts = counts[observed], row_codes = ids))
})

test_that("Count low sparse codes without rematching short samples", {
  ids <- rep(c(8L, 1L, 3L, NA_integer_), 32L)
  x <- structure(ids, levels = as.character(seq_len(4096L)), class = "factor")
  counts <- tabulate(ids, nbins = 4096L)
  observed <- which(counts > 0L)
  expect_identical(.factor_tally(x), list(codes = observed, counts = counts[observed], row_codes = ids))
})

test_that("Tabulate small observed code pairs without an observation-sized comparison", {
  ids <- rep(c(18L, 5L), 128L)
  x <- structure(ids, levels = as.character(seq_len(1024L)), class = "factor")
  counts <- tabulate(ids, nbins = 1024L)
  observed <- which(counts > 0L)
  expect_identical(.factor_tally(x), list(codes = observed, counts = counts[observed], row_codes = ids))
})

test_that("Reuse low code bins when sparse factors contain one level and missing values", {
  ids <- rep(c(9L, NA_integer_), 64L)
  x <- structure(ids, levels = as.character(seq_len(512L)), class = "factor")
  counts <- tabulate(ids, nbins = 512L)
  observed <- which(counts > 0L)
  expect_identical(.factor_tally(x), list(codes = observed, counts = counts[observed], row_codes = ids))
})

test_that("Skip allocation of a missing mask for narrow single-level tallies", {
  ids <- rep(c(6L, NA_integer_, 6L), 1200L)
  x <- structure(ids, levels = as.character(seq_len(10000L)), class = "factor")
  counts <- tabulate(ids, nbins = 10000L)
  observed <- which(counts > 0L)
  expect_identical(.factor_tally(x), list(codes = observed, counts = counts[observed], row_codes = ids))
})

test_that("Trim a small histogram instead of offsetting a large sparse factor column", {
  ids <- rep(c(5L, 30L, NA_integer_, 16L), 800L)
  x <- structure(ids, levels = as.character(seq_len(9000L)), class = "factor")
  counts <- tabulate(ids, nbins = 9000L)
  observed <- which(counts > 0L)
  expect_identical(.factor_tally(x), list(codes = observed, counts = counts[observed], row_codes = ids))
})

test_that("Use sparse factor endpoints as a two-key dictionary when both keys are seen", {
  ids <- rep(c(8000L, 19L), 900L)
  x <- structure(ids, levels = as.character(seq_len(12000L)), class = "factor")
  counts <- tabulate(ids, nbins = 12000L)
  observed <- which(counts > 0L)
  expect_identical(.factor_tally(x), list(codes = observed, counts = counts[observed], row_codes = ids))
})

test_that("Order two distinct sparse codes directly after grouping", {
  ids <- rep(c(7000L, 13L, 7000L), 520L)
  x <- structure(ids, levels = as.character(seq_len(7500L)), class = "factor")
  counts <- tabulate(ids, nbins = 7500L)
  observed <- which(counts > 0L)
  expect_identical(.factor_tally(x), list(codes = observed, counts = counts[observed], row_codes = ids))
})

test_that("Reject nonfactor cell dimensions before reducing the maximum width", {
  d <- data.frame(group = factor(rep(letters[1:2], 2048L)), value = 1:4096)
  expect_null(.factor_cell_counts(d, names(d), "n"))
})

test_that("Resolve nonadjacent aliases of the first cell dimension without a list search", {
  x <- factor(rep(c("a", "b"), 2048))
  y <- ordered(rep(c("A", "B"), each = 2048))
  d <- vctrs::new_data_frame(list(x = x, y = y, again = x))
  z <- .factor_cell_counts(d, names(d), "n")
  expect_identical(z$again, z$x)
  expect_identical(z$n, rep(1024L, 4))
})

test_that("Visit validated cell keys without constructing a frame minus aliases", {
  x <- ordered(rep(c("z", "a"), 2048), levels = c("z", "a"))
  d <- vctrs::new_data_frame(list(a = x, b = x, c = x))
  out <- .factor_cell_counts(d, names(d), "n")
  expect_identical(out$a, x[1:2])
  expect_identical(out$b, out$c)
  expect_identical(out$n, rep(2048L, 2L))
})

test_that("Decode a complete factor grid by repeating its level codes", {
  a <- factor(rep(c("A", "B"), each = 2400))
  b <- ordered(rep(1:3, 1600))
  d <- data.frame(a, b)
  z <- .factor_cell_counts(d, names(d), "n")
  expect_identical(as.integer(z$a), rep(1:2, each = 3L))
  expect_identical(z$b, ordered(rep(1:3, 2)))
  expect_identical(z$n, rep(800L, 6L))
})

test_that("Reuse marker scans for short shared text and factor columns", {
  x <- c("observed", "skip", NA_character_, "other")
  y <- ordered(x)
  d <- vctrs::new_data_frame(list(a = x, b = x, c = y, d = y))
  invisible(capture.output(tab <- check_na(d, special = "^skip$")))
  expect_identical(tab[["_data"]]$special_combined, rep("1 (25.0%)", 4L))
  expect_identical(tab[["_data"]]$data_type, rep(c("character", "ordered"), each = 2L))
})

test_that("Check shared column identity before repeating cache eligibility tests", {
  x <- rep(c(1, 2, NA_real_), 500L)
  d <- vctrs::new_data_frame(list(a = x, b = x, c = x, d = x + 1))
  for (markers in list(character(), NULL)) {
    invisible(capture.output(tab <- check_na(d, special = markers)))
    expect_identical(tab[["_data"]]$missing_combined, rep("500 (33.3%)", 4L))
  }
})

test_that("Count ordinary factors without levels before building a quality tally", {
  d <- data.frame(a = ordered(rep(NA_character_, 3L)), b = factor(c("ok", NA, "N/A")))
  invisible(capture.output(tab <- check_na(d)))
  expect_identical(tab[["_data"]]$missing_combined, c("3 (100.0%)", "1 (33.3%)"))
  expect_identical(tab[["_data"]]$special_combined, c("0 (0.0%)", "1 (33.3%)"))
})

test_that("Defer disabled marker counts to the displayed report rows", {
  d <- data.frame(a = c(1, 2), b = c(1, NA), c = c(NA, NA), d = c("NA", "ok"))
  invisible(capture.output(tab <- check_na(d, special = character())))
  expect_identical(tab[["_data"]]$variable, c("c", "b"))
  expect_identical(tab[["_data"]]$special_combined, rep("0 (0.0%)", 2L))
})

test_that("Keep short descending quality summaries in input order", {
  d <- data.frame(a = rep(NA, 3L), b = c(NA, NA, 1), c = c(1, NA, 1), d = 1:3)
  for (show in c(TRUE, FALSE)) {
    invisible(capture.output(tab <- check_na(d, show_all = show)))
    expect_identical(tab[["_data"]]$variable, if (show) letters[1:4] else letters[1:3])
  }
})

test_that("Use ordered endpoints for fully affected and complete column totals", {
  d <- data.frame(a = c(NA, NA), b = c(NA, 1))
  invisible(capture.output(tab <- check_na(d, show_all = TRUE)))
  expect_match(as.character(tab[["_heading"]]$subtitle), "2.*variables with missing values")
  invisible(capture.output(tab <- check_na(data.frame(x = c("NA", "ok")))))
  expect_match(as.character(tab[["_heading"]]$subtitle), "0.*variables with missing values")
})

test_that("Group quality rows directly when their shading band is uniform", {
  d <- data.frame(a = c(NA, 1:9), b = c(NA, NA, 1:8), c = 1:10)
  invisible(capture.output(tab <- check_na(d, show_all = TRUE)))
  styles <- tab[["_styles"]]
  fills <- vapply(styles$styles, function(s) identical(s[["cell_fill"]][["color"]], "#FFF176"), logical(1))
  expect_equal(sort(styles$rownum[fills]), c(1, 2))
  expect_identical(tab[["_data"]]$variable, c("b", "a", "c"))
})

test_that("Use singleton and empty text directly as marker dictionaries", {
  expect_identical(.count_special_values(character()), 0)
  expect_identical(.count_special_values(c(first = " Unknown ")), 1)
  expect_identical(.count_special_values(NA_character_), 0)
  expect_identical(.count_special_values("A", special = c("^b$", "^a$")), 1)
})

test_that("Exclude a differing midpoint before comparing a complete text column", {
  x <- rep("ok", 1200L)
  x[[600L]] <- "unknown"
  expect_identical(.count_special_values(x), 1)
  x[[600L]] <- NA_character_
  expect_identical(.count_special_values(x, "^ok$"), 1199)
})

test_that("Bypass the character dictionary for a wholly missing text vector", {
  x <- rep(NA_character_, 2048L)
  expect_identical(.count_special_values(x, c(".", "^NA$")), 0)
  x[[500L]] <- "NA"
  expect_identical(.count_special_values(x), 1)
})

test_that("Reuse zero missing counts as percentages for marker-only reports", {
  d <- data.frame(a = c("ok", "Unknown"), b = c("NA", "Unknown"), c = c(1, 2))
  invisible(capture.output(tab <- check_na(d)))
  expect_identical(tab[["_data"]]$missing_combined, rep("0 (0.0%)", 2L))
  expect_identical(tab[["_data"]]$special_combined, c("2 (100.0%)", "1 (50.0%)"))
})

test_that("Count long character vectors with a final gap without an extra missing scan", {
  x <- c(rep("present", 2048L), NA_character_)
  expect_identical(.count_missing_values(x), 1L)
})

test_that("Count special values by complement when only ordinary missing labels differ", {
  x <- rep(c("unknown", NA_character_, "n/a", "?"), 600L)
  expect_identical(.count_special_values(x), 1800)
})

test_that("Avoid a second vector scan for single-level factors missing in the middle", {
  x <- factor(rep("A", 2048))
  x[1024L] <- NA
  expect_identical(.factor_tally(x)$counts, 2047L)
})

test_that("Detect empty sparse factors without allocating missing masks", {
  x <- factor(rep(NA_character_, 80L), levels = as.character(1:200))
  expect_identical(.factor_tally(x)$codes, integer())
})

test_that("Return directly tabulated dense prefixes of small sparse dictionaries", {
  x <- factor(rep(c(3, 2, 1, NA), 20), levels = 1:100)
  expect_identical(.factor_tally(x)$counts, c(20L, 20L, 20L))
})

test_that("Reuse known edge gaps when counting a single observed sparse code", {
  x <- factor(c(rep(1700, 1200L), NA), levels = 1:2000)
  expect_identical(.factor_tally(x)$counts, 1200L)
})

test_that("Recover a second distant factor level directly from group ids", {
  x <- factor(c(rep(c(6000, 2), 550L), 6000), levels = 1:8000)
  p <- .factor_tally(x)
  expect_identical(p$codes, c(2L, 6000L))
  expect_identical(p$counts, c(550L, 551L))
})

test_that("Use the confirmed two-level span instead of checking missing codes twice", {
  x <- factor(rep(c(5000, 3), 700), levels = 1:6000)
  expect_identical(.factor_tally(x)$codes, c(3L, 5000L))
})

test_that("Skip completeness scans when levels at the edges of a factor are unused", {
  x <- factor(rep(c(2, 500), 500), levels = 1:1000)
  expect_identical(.factor_tally(x)$counts, c(500L, 500L))
})

test_that("Retain compact counts without a full minimum scan when the top level is unused", {
  x <- factor(rep(c(8200, 9000), 5000L), levels = 1:10000)
  expect_identical(.factor_tally(x)$codes, c(8200L, 9000L))
})

test_that("Locate interior factor aliases without copying the selected data frame", {
  d <- data.frame(x = factor(rep(1:2, 2048)), y = factor(rep(1:4, 1024)), z = factor(rep(1:8, 512)))
  d$alias <- d$y
  out <- .factor_cell_counts(d, names(d), "n")
  expect_identical(out$alias, out$y)
  expect_identical(out$n, rep(512L, 8L))
})

test_that("Count singleton factor rows directly when only one level exists", {
  x <- factor(NA, levels = "u")
  expect_identical(.factor_tally(x), list(codes = integer(), counts = integer(), row_codes = NA_integer_))
})

test_that("Detect missing first rows in a one-level factor before scanning codes", {
  x <- factor(c(NA, rep("a", 1024L)))
  expect_identical(.factor_tally(x)$counts, 1024L)
})

test_that("Count a decreasing sparse pair by swapping codes without constructing a dictionary", {
  x <- factor(c("d", "a"), levels = letters)
  expect_identical(.factor_tally(x), list(codes = c(1L, 4L), counts = c(1L, 1L), row_codes = c(4L, 1L)))
})

test_that("Return the sole observed member of a sparse pair without matching missing rows", {
  x <- factor(c(NA, "q"), levels = letters)
  expect_identical(.factor_tally(x)$codes, 17L)
  expect_identical(.factor_tally(rev(x))$counts, 1L)
})

test_that("Use integer sorting for unordered sparse factor codes", {
  x <- factor(c("y", "m", NA, "a", "a"), levels = letters)
  expect_identical(.factor_tally(x)$counts, c(2L, 1L, 1L))
})

test_that("Take the first distinct sparse pair in sorted order without rev", {
  x <- factor(c("z","h","z"), levels = letters)
  expect_identical(.factor_tally(x)$codes, c(8L, 26L))
})

test_that("Recognize complete adjacent sparse levels without a minimum count scan", {
  x <- factor(rep(c(1499L, 1500L, NA_integer_), 400L), levels = 1:1800)
  expect_identical(.factor_tally(x)$counts, c(400L, 400L))
})

test_that("Use a central missing observation when counting a single sparse factor code", {
  x <- factor(replace(rep(1999L, 1600L), 800L, NA_integer_), levels = 1:2000)
  expect_identical(.factor_tally(x)$counts, 1599L)
})

test_that("Use the initial factor dictionary when group ids form a complete prefix", {
  x <- factor(rep(c(5000L, 2L, 80L, NA_integer_), 300L), levels = 1:6000)
  tally <- .factor_tally(x)
  expect_identical(tally$codes, c(2L, 80L, 5000L))
  expect_identical(tally$counts, rep(300L, 3L))
})

test_that("Read a second sparse code from the next row before searching group ids", {
  x <- factor(c(rep(c(5500L, 1L), 550L), 5500L), levels = 1:6000)
  expect_identical(.factor_tally(x)$counts, c(550L, 551L))
})

test_that("Count only the leading used levels of a descending high-cardinality factor", {
  x <- factor(rep(c(2000L, 1L), 3200L), levels = 1:6000)
  expect_identical(.factor_tally(x)$codes, c(1L, 2000L))
})

test_that("Avoid a second upper bound scan when the final row uses the last dictionary entry", {
  x <- factor(rep(c(12L, 5000L), 2700L), levels = 1:5000L)
  expect_identical(.factor_tally(x)$counts, c(2700L, 2700L))
})

test_that("Skip dense completeness scans for confirmed binary endpoints", {
  x <- ordered(c("b", NA, "b", "a"))
  expect_identical(.factor_tally(x)$counts, c(1L, 2L))
})

test_that("Return the observed binary level without gathering a positive count mask", {
  x <- factor(c("b", NA, "b"), levels = c("a", "b"))
  expect_identical(.factor_tally(x)$codes, 2L)
  expect_identical(.factor_tally(x[rep(2L, 3L)])$counts, integer())
})

test_that("Reuse consecutive run starts for descending level runs in large dictionaries", {
  x <- factor(rep(c(9000L, 83L, 1L), c(4000L, 3000L, 2500L)), levels = 1:9000)
  tally <- .factor_tally(x)
  expect_identical(tally$codes, c(1L, 83L, 9000L))
  expect_identical(tally$counts, c(2500L, 3000L, 4000L))
})

test_that("Use the centre of a character column to avoid scanning for a known missing value", {
  x <- replace(rep("abc", 2000), 1000, NA_character_)
  expect_identical(.count_missing_values(x), 1L)
})

test_that("Probe integer missingness without allocating a subset of names", {
  x <- setNames(c(rep(4L, 1600L), NA_integer_), rep("v", 1601L))
  expect_identical(.count_missing_values(x), 1L)
})

test_that("Do not scan a whole text column for missingness with a present middle value", {
  x <- c(NA, rep("?", 1200), NA)
  expect_identical(.count_special_values(x), 1200)
})

test_that("Count two distinct adjacent special marker runs by their lengths", {
  x <- rep(c("unknown", "case"), c(700, 900))
  expect_identical(.count_special_values(x), 700)
})

test_that("Count repeated marker labels by the sole unmarked value in complete text", {
  x <- rep(c("unknown", "?", "ok", "-"), 600L)
  expect_identical(.count_special_values(x), 1800)
})

test_that("Reduce one observed special factor level to its existing count", {
  x <- factor(c("N/A", NA, "N/A"), levels = c("case", "N/A"))
  expect_identical(.count_special_values(x), 2)
})

test_that("Select the special count directly in a mixed binary factor", {
  x <- factor(c("ok", "?", "ok", NA), levels = c("ok", "?"))
  expect_identical(.count_special_values(x), 1)
})

test_that("Avoid scanning the full dictionary for missing labels when the first label is missing", {
  x <- c(NA, "a", "x", "b")
  expect_identical(.is_special_value(x, c("^a$", "b")), c(FALSE, TRUE, FALSE, TRUE))
})

test_that("Match the second marker directly on unmatched labels for two patterns", {
  x <- c("case", " b  ", "x", NA, "CASE")
  expect_identical(.is_special_value(x, c("^case$", "^b$")), c(TRUE, TRUE, FALSE, FALSE, TRUE))
})

test_that("Fill a complete custom marker match in place instead of allocating a logical vector", {
  expect_identical(.is_special_value(c("A", "B"), c("no", "[ab]", "other")), c(TRUE, TRUE))
})

test_that("Read a single grouping cardinality without applying nlevels across a list", {
  d <- data.frame(x = factor(rep(c("a", "b"), 2100L)))
  expect_identical(.factor_cell_counts(d, "x", "total")$total, c(2100L, 2100L))
})

test_that("Reject an oversized leading factor before visiting the remaining dimensions", {
  d <- data.frame(x = factor(1:4096), y = factor("abc"))
  expect_null(.factor_cell_counts(d, names(d), "n"))
})

test_that("Skip a completeness scan when the final joint cell is absent", {
  d <- data.frame(x = factor(rep(1:2, 2100L), levels = 1:4))
  expect_identical(.factor_cell_counts(d, "x", "n")$n, c(2100L, 2100L))
})

test_that("Decode full trailing grid coordinates with direct recycling when stride is one", {
  d <- data.frame(a = factor(rep(1:2, 2100)), b = factor(rep(1:3, 1400)))
  expect_identical(as.integer(.factor_cell_counts(d, names(d), "n")$b), rep(1:3, 2))
})

test_that("Keep a scalar constant code for a single occupied joint cell", {
  d <- data.frame(x = factor(rep(2L, 4096L), levels = 1:3), y = factor("s"))
  z <- .factor_cell_counts(d, names(d), "n")
  expect_identical(list(z$y, z$n), list(factor("s"), 4096L))
})
