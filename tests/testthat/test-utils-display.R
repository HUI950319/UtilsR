# Capture everything a display helper writes -- stdout and cli messages alike --
# with ANSI colour forced on, so styling can be asserted.
capture_display <- function(expr) {
  withr::local_options(cli.num_colors = 256)
  out <- character()
  msg <- cli::cli_fmt(out <- utils::capture.output(expr))
  c(out, msg)
}

test_that("table style selectors and captions fail before forcing input tables", {
  for (bad in list(1, NA_character_, matrix("x")))
    expect_error(.cat_tb(stop("table evaluated"), numeric_columns = bad), "numeric_columns")
  for (arg in c("titles", "subtitles", "captions", "footnotes")) {
    args <- list(quote(stop("table evaluated")))
    args[[arg]] <- matrix("text")
    expect_error(do.call(".cat_tb", args), arg)
  }
  expect_error(.cat_tb(stop("table evaluated"), highlight_pattern = "x", highlight_color = "bad-color"),
    "highlight_color")
})

test_that("saved-file notices diagnose non-scalar fields before printing", {
  for (arg in c("subject", "path", "size", "kind")) {
    args <- list(subject = "saved", path = "figure.pdf", size = "4x3 in", existed = FALSE, kind = "PDF")
    args[[arg]] <- c("one", "two")
    expect_error(do.call(".cat_saved", args), arg)
    args[[arg]] <- matrix("one")
    expect_error(do.call(".cat_saved", args), arg)
  }
})

test_that("console separator labels diagnose dimensional and repeated text", {
  for (bad in list(c("a", "b"), character(), matrix("a")))
    expect_error(.cat_line(bad), "text")
  expect_no_error(suppressMessages(.cat_line(42)))
})

test_that(".cat_line validates width and rule patterns before evaluating text", {
  for (bad in list(NULL, NA_real_, Inf, 0, -1, 1.5, matrix(40))) {
    expect_error(.cat_line(stop("text evaluated"), width = bad), "width")
  }
  for (bad in list(NULL, NA_character_, character(), c("-", "="), "", "\u0301")) {
    expect_error(.cat_line(stop("text evaluated"), line_char = bad), "line_char")
  }
})

test_that("numeric table gradients preserve positions across overflowing finite ranges", {
  values <- c(-1e308, 0, 1e308, NA_real_)
  expect_no_warning(actual <- .cat_tb(data.frame(value = values),
    numeric_columns = "value", theme = "none"))
  reference <- .cat_tb(data.frame(value = c(-1, 0, 1, NA_real_)),
    numeric_columns = "value", theme = "none")
  expect_identical(actual[["_styles"]], reference[["_styles"]])
  expect_identical(actual[["_data"]][["value"]], values)
})

test_that("numeric table colours use finite domains and preserve infinite values", {
  data <- data.frame(value = c(1, Inf, NA_real_, -Inf, 2))
  expect_no_warning(table <- .cat_tb(data, numeric_columns = "value", theme = "none"))
  expect_identical(table[["_data"]][["value"]], data$value)
  rows <- table[["_styles"]][["rownum"]]
  expect_setequal(rows[!is.na(rows)], c(1L, 3L, 5L))
  expect_no_warning(infinite <- .cat_tb(data.frame(value = c(Inf, -Inf)),
                                        numeric_columns = "value", theme = "none"))
  expect_identical(infinite[["_data"]][["value"]], c(Inf, -Inf))
})

test_that("warning labels use black text on the yellow background", {
  shown <- list(
    line    = function() .cat_line("Sparse levels", type = "warning", width = 40),
    box     = function() .cat_box("Sparse levels", type = "warning"),
    message = function() .cat_message("Sparse levels", type = "warning")
  )
  for (nm in names(shown)) {
    out <- paste(capture_display(shown[[nm]]()), collapse = "\n")
    expect_match(out, "\033[30m", fixed = TRUE, info = nm)
    expect_false(grepl("\033[97m", out, fixed = TRUE), info = nm)
  }

  info <- paste(capture_display(.cat_message("Loaded", type = "info")), collapse = "\n")
  expect_match(info, "\033[97m", fixed = TRUE)
})

test_that("boxed notices follow the suppressible message channel", {
  expect_identical(capture.output(suppressMessages(.cat_box("literal {x}"))), character())
  shown <- cli::cli_fmt(value <- withVisible(.cat_box("literal {x}")))
  expect_match(paste(cli::ansi_strip(shown), collapse = "\n"), "literal \\{x\\}")
  expect_false(value$visible)
  expect_message(.cat_box("boxed notice"), "boxed notice")
})

test_that("message controls fail before forcing message text", {
  for (arg in c("verbose", "wrap")) for (bad in list(NA, 1, c(TRUE, FALSE), matrix(TRUE))) {
    args <- list(message = quote(stop("text evaluated")))
    args[[arg]] <- bad
    expect_error(do.call(.cat_message, args), arg)
  }
  for (bad in list(NA_character_, character(), c("a", "b"), matrix(""), 1))
    expect_error(.cat_message(stop("text evaluated"), timestamp_format = bad), "timestamp_format")
  expect_invisible(.cat_message(stop("text evaluated"), verbose = FALSE,
    wrap = stop("wrap evaluated"), timestamp_format = stop("stamp evaluated")))
})

test_that(".cat_message() emits a message that suppressMessages() silences", {
  expect_identical(
    utils::capture.output(suppressMessages(.cat_message("Loaded"))),
    character()
  )

  shown <- cli::ansi_strip(cli::cli_fmt(.cat_message("Loaded {n} rows\nsecond line")))
  expect_length(shown, 2L)
  expect_match(shown[1], "Loaded {n} rows", fixed = TRUE)
  expect_match(shown[2], "second line", fixed = TRUE)

  expect_identical(cli::cli_fmt(.cat_message("Loaded", verbose = FALSE)), character())
})

test_that(".cat_message() prints every element of a vector and nothing for none", {
  out <- cli::ansi_strip(cli::cli_fmt(.cat_message(c("first", "second\nthird"),
                                                   timestamp_format = "%H:%M",
                                                   style = "chip")))
  expect_length(out, 3L)
  expect_match(out[1], "INFO  first$")
  expect_identical(trimws(out[2:3]), c("second", "third"))
  expect_identical(cli::cli_fmt(.cat_message(character())), character())
  expect_match(cli::ansi_strip(cli::cli_fmt(.cat_message(c("a", NA), style = "chip")))[2],
               "NA$")
})

test_that(".cat_message() leaves the timestamp out for NULL or an empty format", {
  for (fmt in list(NULL, "")) {
    chip <- cli::ansi_strip(cli::cli_fmt(.cat_message("Loading\nsecond", style = "chip",
                                                      timestamp_format = fmt)))
    expect_identical(chip, c(" INFO  Loading", paste0(strrep(" ", 7L), "second")))
    full <- sub(" +$", "", cli::ansi_strip(cli::cli_fmt(
      .cat_message("Loading\nsecond", timestamp_format = fmt))))
    expect_identical(full, c(" ℹ Loading", "   second"))
  }
})

test_that(".cat_message(style = \"chip\") colours only a short type label", {
  out <- capture_display(.cat_message("Loading\nsecond line", type = "warning",
                                      timestamp_format = "%H:%M", style = "chip"))
  plain <- cli::ansi_strip(out)
  expect_match(plain[1], "^[0-9]{2}:[0-9]{2}  WARN  Loading$")
  expect_identical(plain[2], paste0(strrep(" ", 13L), "second line"))
  # the background closes before the message text, which stays unstyled
  expect_match(out[1], "WARN .*\033\\[49m.*Loading$")

  chips <- c(info = " INFO ", success = " DONE ", error = " FAIL ")
  for (type in names(chips)) {
    shown <- cli::ansi_strip(capture_display(.cat_message("x", type = type, style = "chip")))
    expect_match(shown, chips[[type]], fixed = TRUE, info = type)
  }
})

test_that("progress step counts retain whole values beyond integer range", {
  run <- function() .cat_step("Large step", i = 3e9, n = 4e9)
  expect_no_warning(out <- cli::ansi_strip(cli::cli_fmt(run())))
  expect_true(any(grepl("[3000000000/4000000000]", out, fixed = TRUE)))
})

test_that("progress controls fail before evaluating message promises", {
  for (arg in c("i", "n", "verbose", ".envir")) {
    bad <- switch(arg,
      i = list(NA, 1.5, Inf, c(1, 2), matrix(1)),
      n = list(NA, 1.5, Inf, c(1, 2), matrix(1)),
      verbose = list(NA, 1, c(TRUE, FALSE), matrix(TRUE)),
      .envir = list(NULL, "globalenv", list()))
    for (value in bad) {
      args <- list(msg = quote(stop("message was evaluated")),
                   msg_done = quote(stop("done message was evaluated")))
      args[arg] <- list(value)
      expect_error(do.call(.cat_step, args), arg, fixed = TRUE)
    }
  }
})

test_that(".cat_step() numbers steps and ends each in the caller's frame", {
  run <- function() {
    nm <- "Cox"
    .cat_step("Fitting {nm} models", i = 1, n = 2)
    Sys.sleep(0.25)
    .cat_step("Drawing plot", i = 2, n = 2, msg_done = "Drew plot")
    invisible()
  }
  out <- cli::ansi_strip(cli::cli_fmt(run()))

  # the first step stays open across the sleep, so its time includes it
  done1 <- grep("[1/2] Fitting Cox models [", out, fixed = TRUE, value = TRUE)
  expect_length(done1, 1L)
  expect_match(done1, "\\[(2[0-9]{2}|[3-9][0-9]{2})ms\\]$|\\[[0-9.]+s\\]$")
  expect_true(any(grepl("[2/2] Drew plot [", out, fixed = TRUE)))
  expect_false(any(grepl("[1/2] [1/2]", out, fixed = TRUE)))

  quiet <- function() .cat_step("Fitting", verbose = FALSE)
  expect_identical(cli::cli_fmt(quiet()), character())
})

test_that(".cat_step() shows text cli cannot parse as written", {
  run <- function() .cat_step("Fitting {I, II} models", msg_done = "Fitted {I, II}")
  out <- cli::ansi_strip(cli::cli_fmt(run()))
  expect_true(any(grepl("Fitting {I, II} models", out, fixed = TRUE)))
  expect_true(any(grepl("Fitted {I, II} [", out, fixed = TRUE)))
})

test_that("message wrapping uses timestamp display width on narrow consoles", {
  withr::local_options(cli.width = 25)
  for (style in c("chip", "full")) {
    out <- cli::ansi_strip(cli::cli_fmt(.cat_message(
      "alpha beta gamma delta epsilon zeta eta theta",
      timestamp_format = "\u65f6\u95f4", style = style
    )))
    expect_gt(length(out), 1L)
    expect_true(all(cli::ansi_nchar(out, type = "width") <= 25))
    indent <- if (style == "chip") 12L else 8L
    expect_true(all(startsWith(out[-1L], strrep(" ", indent))))
  }
})

test_that(".cat_message() wraps long lines under the message text", {
  withr::local_options(cli.width = 50)
  msg <- paste(rep("Fitting the multivariable Cox model.", 4), collapse = " ")
  out <- cli::ansi_strip(cli::cli_fmt(.cat_message(msg, timestamp_format = "%H:%M",
                                                   style = "chip")))
  expect_gt(length(out), 1L)
  expect_true(all(cli::ansi_nchar(out, type = "width") <= 50))
  expect_true(all(startsWith(out[-1], strrep(" ", 13L))))
  full <- cli::ansi_strip(cli::cli_fmt(.cat_message(msg, timestamp_format = "%H:%M")))
  expect_gt(length(full), 1L)
  expect_true(all(cli::ansi_nchar(full, type = "width") <= 50))
})

test_that("save notices reject unknown replacement status before emitting text", {
  for (bad in list(NA, 1, logical(), c(TRUE, FALSE), matrix(TRUE)))
    expect_error(.cat_saved(stop("subject evaluated"), "x.pdf", "1x1 in", bad, "PDF"), "existed")
})

test_that(".cat_saved() reports the path, size and a replaced file", {
  saved <- function(existed) {
    out <- cli::cli_fmt(.cat_saved("the plot has been saved to", "fig.pdf",
                                   "7x5 in", existed, "PDF"))
    gsub("\\s+", " ", paste(cli::ansi_strip(out), collapse = " "))
  }
  expect_match(saved(FALSE), "the plot has been saved to: fig.pdf [7x5 in, new PDF]",
               fixed = TRUE)
  expect_match(saved(TRUE), "[7x5 in, replaced the existing PDF]", fixed = TRUE)
  expect_message(.cat_saved("saved to", "a.docx", "2x3 cells", FALSE, "DOCX"))
})

test_that(".cat_message(wrap = FALSE) keeps a line meant to be copied whole", {
  withr::local_options(cli.width = 50)
  call <- 'save = list(filename = "Figure 1. A long figure title.pdf", width = 7)'
  out <- cli::ansi_strip(cli::cli_fmt(.cat_message(paste0("Laid out\n", call),
                                                   wrap = FALSE)))
  expect_length(out, 2L)
  expect_true(endsWith(trimws(out[2]), call))
})

test_that("formula notices validate column names before accessing outcomes", {
  for (arg in c("time", "outcome"))
    for (bad in list(NA_character_, character(), c("a", "b"), "", matrix("x"), 1)) {
      args <- list(data = quote(stop("data evaluated")), co_var = "x")
      args[[arg]] <- bad
      expect_error(do.call(".cat_formula", args), arg)
    }
  for (bad in list(NA_character_, matrix("x"), c("x", ""), 1))
    expect_error(.cat_formula(stop("data evaluated"), bad), "co_var")
})

test_that("intercept-only model notices contain a usable unadjusted formula", {
  data <- data.frame(time = 1:3, DSS = c(0, 1, 0))
  for (co_var in list(NULL, character())) for (time in list(NULL, "time")) {
    shown <- cli::ansi_strip(cli::cli_fmt(.cat_formula(data, co_var, time = time)))
    expect_true(any(grepl("unadjusted:", shown, fixed = TRUE)))
    formula <- sub("^.*: ", "", shown)
    parsed <- parse(text = formula)[[1L]]
    expect_identical(parsed[[3L]], 1)
  }
})

test_that(".cat_formula() announces a model in one notice line", {
  d <- data.frame(time = 1:4, DSS = c(0, 1, 0, 1), event = c(0, 1, 2, 1))
  one <- function(...) {
    out <- trimws(cli::ansi_strip(cli::cli_fmt(.cat_formula(d, ...))))
    expect_length(out, 1L)
    out
  }
  expect_true(endsWith(one("Sex"), "Cox model, unadjusted: Surv(time, DSS) ~ Sex"))
  expect_true(endsWith(one(c("Sex", "Age"), outcome = "event"),
                       "CRR model, adjusted: Surv(time, event) ~ Sex + Age"))
  expect_true(endsWith(one("Sex", time = NULL),
                       "Logistic model, unadjusted: DSS ~ Sex"))
  expect_message(.cat_formula(d, "Sex"))

  # a missing outcome is not a third level
  d$DSS[2] <- NA
  expect_true(endsWith(one("Sex"), "Cox model, unadjusted: Surv(time, DSS) ~ Sex"))
})

test_that(".cat_formula() excludes SPSS user-missing outcome codes", {
  skip_if_not_installed("haven")
  withr::local_options(cli.width = 200)
  outcomes <- list(
    haven::labelled_spss(c(0, 1, 99, NA), na_values = 99),
    haven::labelled_spss(c(0, 1, 2, 99, NA), na_values = 99),
    haven::labelled_spss(c(0, 1, 8, 9, NA), na_values = c(8, 9))
  )
  models <- c("Cox", "CRR", "Cox")
  for (i in seq_along(outcomes)) {
    d <- data.frame(time = seq_along(outcomes[[i]]))
    d$DSS <- outcomes[[i]]
    before <- serialize(d, NULL)
    shown <- trimws(cli::ansi_strip(cli::cli_fmt(.cat_formula(d, "age"))))
    expect_length(shown, 1L)
    expect_match(shown, paste0(models[[i]], " model, unadjusted:"), fixed = TRUE)
    expect_identical(serialize(d, NULL), before)
  }
})

test_that(".cat_formula() excludes SPSS missing ranges and combined codes", {
  skip_if_not_installed("haven")
  withr::local_options(cli.width = 200)
  outcomes <- list(
    haven::labelled_spss(c(0, 1, 8, 8.5, 9, NA), na_range = c(8, 9)),
    haven::labelled_spss(c(0, 1, 2, 8, 8.5, 9), na_range = c(8, 9)),
    haven::labelled_spss(c(0, 1, 2, 8, 8.5, 9, 99, NA),
                         na_values = 99, na_range = c(8, 9))
  )
  for (i in seq_along(outcomes)) {
    d <- data.frame(time = seq_along(outcomes[[i]]))
    d$DSS <- outcomes[[i]]
    before <- serialize(d, NULL)
    shown <- trimws(cli::ansi_strip(cli::cli_fmt(.cat_formula(d, "age"))))
    expect_match(shown, paste0(c("Cox", "CRR", "CRR")[[i]], " model,"),
                 fixed = TRUE)
    expect_identical(serialize(d, NULL), before)
  }
})

test_that(".cat_formula() quotes non-syntactic survival column names", {
  withr::local_options(cli.width = 240)
  d <- data.frame(time = 1:4, DSS = c(0, 1, 0, 1), age = 4:7, x = 8:11)
  names(d) <- c("follow up", "event status", "age group", "x+y")
  shown <- trimws(cli::ansi_strip(cli::cli_fmt(.cat_formula(
    d, c("age group", "x+y"), time = "follow up", outcome = "event status"))))
  expected <- "Surv(`follow up`, `event status`) ~ `age group` + `x+y`"
  expect_length(shown, 1L)
  expect_identical(endsWith(shown, expected), TRUE)
  formula <- sub("^.*?adjusted: ", "", shown, perl = TRUE)
  expect_identical(all.vars(stats::as.formula(formula)), names(d))
})

test_that(".cat_formula() quotes logistic columns and reserved words", {
  withr::local_options(cli.width = 200)
  d <- data.frame(DSS = c(0, 1, 0, 1), age = 4:7, x = 8:11)
  names(d) <- c("if", "TRUE", "1st")
  shown <- trimws(cli::ansi_strip(cli::cli_fmt(.cat_formula(
    d, c("TRUE", "1st"), time = NULL, outcome = "if"))))
  expect_identical(endsWith(shown, "`if` ~ `TRUE` + `1st`"), TRUE)
  formula <- sub("^.*?adjusted: ", "", shown, perl = TRUE)
  expect_identical(all.vars(stats::as.formula(formula)), names(d))
})

test_that(".cat_formula() preserves column whitespace in a narrow console", {
  withr::local_options(cli.width = 42)
  co_var <- paste(rep("long predictor", 6), collapse = "  ")
  d <- data.frame(time = 1:4, DSS = c(0, 1, 0, 1), x = 4:7)
  names(d) <- c("follow  up", "event  status", co_var)
  shown <- trimws(cli::ansi_strip(cli::cli_fmt(.cat_formula(
    d, co_var, time = "follow  up", outcome = "event  status"))))
  expected <- paste0("Surv(`follow  up`, `event  status`) ~ `", co_var, "`")
  expect_length(shown, 1L)
  expect_identical(endsWith(shown, expected), TRUE)
  formula <- sub("^.*?adjusted: ", "", shown, perl = TRUE)
  expect_identical(all.vars(stats::as.formula(formula)), names(d))
})

test_that(".cat_formula() escapes literal column names without interpreting them", {
  withr::local_options(cli.width = 400)
  co_var <- c("a`b", "a\\b", "line\nbreak", "tab\tname", "{label}",
              "x;stop('bad')", "  padded  ", "percent%field", "x#y")
  d <- data.frame(time = 1:4, DSS = c(0, 1, 0, 1))
  for (nm in co_var) d[[nm]] <- 4:7
  before <- serialize(d, NULL)
  shown <- trimws(cli::ansi_strip(cli::cli_fmt(.cat_formula(d, co_var))))
  expect_length(shown, 1L)
  formula <- sub("^.*?adjusted: ", "", shown, perl = TRUE)
  expect_identical(all.vars(stats::as.formula(formula)), names(d))
  expect_identical(serialize(d, NULL), before)
})

test_that(".cat_formula() preserves ordinary outcome classification", {
  withr::local_options(cli.width = 200)
  outcomes <- list(
    c(0, 1, NA), c(0, 1, 2, NA), c(FALSE, TRUE, NA),
    c("alive", "dead", NA),
    factor(c("alive", "dead", NA), levels = c("alive", "dead", "unused")),
    c(NA_real_, NaN), numeric(), c(0, 1, 1 + 1e-12)
  )
  models <- c("Cox", "CRR", "Cox", "Cox", "Cox", "Cox", "Cox", "CRR")
  for (i in seq_along(outcomes)) {
    d <- data.frame(time = seq_along(outcomes[[i]]))
    d$DSS <- outcomes[[i]]
    shown <- cli::ansi_strip(cli::cli_fmt(.cat_formula(d, "age")))
    expect_match(shown, paste0(models[[i]], " model,"), fixed = TRUE)
  }
})

test_that(".cat_formula() handles SPSS outcome storage and all-missing values", {
  skip_if_not_installed("haven")
  withr::local_options(cli.width = 200)
  outcomes <- list(
    haven::labelled_spss(c(0L, 1L, 99L, NA_integer_), na_values = 99L),
    haven::labelled_spss(c("alive", "dead", "missing", NA), na_values = "missing"),
    haven::labelled_spss(c("alive", "disease", "other", "missing"), na_values = "missing"),
    haven::labelled_spss(c(8, 9, 99, NA), na_range = c(8, 9), na_values = 99),
    haven::labelled(c(0, 1, haven::tagged_na("a"), NA),
                    labels = c(no = 0, yes = 1, unused = 2))
  )
  for (i in seq_along(outcomes)) {
    d <- data.frame(time = seq_along(outcomes[[i]]))
    d$DSS <- outcomes[[i]]
    before <- serialize(d, NULL)
    shown <- cli::ansi_strip(cli::cli_fmt(.cat_formula(d, "age")))
    expect_match(shown, paste0(c("Cox", "Cox", "CRR", "Cox", "Cox")[[i]],
                               " model,"), fixed = TRUE)
    expect_identical(serialize(d, NULL), before)
  }
})

test_that(".cat_formula() reports a missing SPSS dependency only when needed", {
  d <- data.frame(time = 1:4)
  d$DSS <- structure(c(0, 1, 99, NA), na_values = 99,
                     class = c("haven_labelled_spss", "haven_labelled", "vctrs_vctr"))
  fn <- .cat_formula
  isolated <- new.env(parent = environment(fn))
  isolated$requireNamespace <- function(package, quietly = FALSE) FALSE
  environment(fn) <- isolated
  shown <- cli::cli_fmt(error <- tryCatch(fn(d, "age"), error = identity))
  expect_s3_class(error, "error")
  expect_match(conditionMessage(error), "requires package.*haven")
  expect_identical(shown, character())
  expect_match(cli::ansi_strip(cli::cli_fmt(fn(d, "age", time = NULL))),
               "Logistic model,", fixed = TRUE)
  d$DSS <- c(0, 1, 0, 1)
  expect_match(cli::ansi_strip(cli::cli_fmt(fn(d, "age"))), "Cox model,", fixed = TRUE)
})

test_that(".cat_formula() retains message, return, and suppression contracts", {
  withr::local_options(cli.width = 200)
  d <- data.frame(time = 1:4, DSS = c(0, 1, 0, 1))
  for (type in c("info", "success", "warning", "error")) {
    shown <- cli::cli_fmt(returned <- withVisible(.cat_formula(d, "age", type = type)))
    expect_length(shown, 1L)
    expect_null(returned$value)
    expect_identical(returned$visible, FALSE)
  }
  messages <- character()
  withCallingHandlers(suppressMessages(.cat_formula(d, "age")),
    message = function(c) messages <<- c(messages, conditionMessage(c)))
  expect_identical(messages, character())
  expect_identical(capture.output(suppressMessages(.cat_formula(d, "age"))), character())
})

test_that(".cat_formula() handles serialized SPSS outcomes before haven is loaded", {
  skip_if_not_installed("haven")
  files <- c(script = tempfile(fileext = ".R"), input = tempfile(fileext = ".rds"),
             output = tempfile(fileext = ".rds"))
  on.exit(unlink(files), add = TRUE)
  isolated <- new.env(parent = baseenv())
  helpers <- c(".cat_formula", ".cat_message", "._type_cfg", "._cli_bg", "._cli_fg",
               "._chip", "console_width")
  for (nm in helpers) {
    fn <- get(nm, envir = environment(.cat_formula), inherits = TRUE)
    environment(fn) <- isolated
    assign(nm, fn, envir = isolated)
  }
  d <- data.frame(time = 1:5, age = 4:8)
  names(d) <- c("follow  up", "age`group")
  d[["event status"]] <- haven::labelled_spss(c(0, 1, 99, NA, 0), na_values = 99)
  competing <- d
  competing[["event status"]] <- haven::labelled_spss(c(0, 1, 2, 8, 9), na_range = c(8, 9))
  saveRDS(list(fn = isolated$.cat_formula, data = list(d, competing), libs = .libPaths()),
          files[["input"]])
  writeLines(c(
    "options(device = function(...) grDevices::pdf(NULL, ...), cli.width = 42)",
    "local({",
    "  args <- commandArgs(TRUE)",
    "  fixture <- readRDS(args[[1L]])",
    "  .libPaths(fixture[['libs']])",
    "  loaded_before <- 'haven' %in% loadedNamespaces()",
    "  before <- serialize(fixture[['data']], NULL)",
    "  shown <- lapply(fixture[['data']], function(d) {",
    "    out <- cli::cli_fmt(fixture[['fn']](d, 'age`group',",
    "      time = 'follow  up', outcome = 'event status'))",
    "    trimws(cli::ansi_strip(out))",
    "  })",
    "  saveRDS(list(loaded_before = loaded_before, shown = shown,",
    "    loaded_after = 'haven' %in% loadedNamespaces(),",
    "    unchanged = identical(before, serialize(fixture[['data']], NULL))), args[[2L]])",
    "})"
  ), files[["script"]])
  withr::local_envvar(R_TESTS = NA_character_)
  executable <- file.path(R.home("bin"), if (.Platform$OS.type == "windows") "Rscript.exe" else "Rscript")
  output <- system2(executable,
                    c("--vanilla", shQuote(files[["script"]]), shQuote(files[["input"]]),
                      shQuote(files[["output"]])), stdout = TRUE, stderr = TRUE)
  expect_null(attr(output, "status"))
  expect_identical(file.exists(files[["output"]]), TRUE)
  if (!file.exists(files[["output"]])) stop(paste(output, collapse = "\n"))
  result <- readRDS(files[["output"]])
  expect_identical(result$loaded_before, FALSE)
  expect_identical(result$loaded_after, TRUE)
  expect_identical(result$unchanged, TRUE)
  for (i in seq_along(result$shown)) {
    shown <- result$shown[[i]]
    expect_length(shown, 1L)
    expect_match(shown, paste0(c("Cox", "CRR")[[i]], " model,"), fixed = TRUE)
    formula <- sub("^.*?adjusted: ", "", shown, perl = TRUE)
    expect_identical(all.vars(stats::as.formula(formula)),
                     c("follow  up", "event status", "age`group"))
  }
})

test_that("show_color rejects unsupported colour storage before output", {
  withr::local_options(cli.num_colors = 0)
  bad <- list(NULL, NA, TRUE, 1:2, factor(c("red", "blue")),
              matrix("red"), array("red", c(1, 1, 1)), list("red"),
              data.frame(x = "red"), as.Date("2026-11-02"),
              as.POSIXct("2026-11-02", tz = "UTC"),
              as.difftime(1, units = "days"), 1 + 1i,
              structure(c(1, 2), class = "integer64"),
              structure("red", class = "haven_labelled"))
  for (x in bad) {
    out <- capture.output(error <- tryCatch(show_color(x), error = identity))
    expect_s3_class(error, "error")
    if (inherits(error, "error")) expect_match(conditionMessage(error), "`x`", fixed = TRUE)
    expect_identical(out, character())
  }
})

test_that("show_color identifies all invalid colours and numeric palette indices", {
  withr::local_options(cli.num_colors = 0)
  for (bad in c("2", "2.0", "2e0", "+2", " 2", "02", "0x2")) {
    out <- capture.output(error <- tryCatch(show_color(c("red", bad)), error = identity))
    expect_s3_class(error, "error")
    if (inherits(error, "error")) expect_match(conditionMessage(error), "2", fixed = TRUE)
    expect_identical(out, character())
  }
  error <- tryCatch(show_color(c("red", "notacolor", "blue", "2e0")), error = identity)
  expect_s3_class(error, "error")
  for (value in c("`x`", "2", "4", "notacolor", "2e0")) {
    expect_match(conditionMessage(error), value, fixed = TRUE)
  }
})

test_that("show_color reports repeated invalid colours at their original positions", {
  withr::local_options(cli.num_colors = 0, cli.width = 80)
  cols <- setNames(c("red", "notacolor", "red", "notacolor", "2e0", NA_character_),
                   letters[1:6])
  for (named in c(FALSE, TRUE)) {
    x <- if (named) cols else unname(cols)
    out <- capture.output(error <- tryCatch(show_color(x), error = identity))
    expect_s3_class(error, "error")
    text <- conditionMessage(error)
    for (value in c("2", "4", "5", "notacolor", "2e0")) {
      expect_match(text, value, fixed = TRUE)
    }
    expect_identical(out, character())
  }
})

test_that("show_color batches large colour diagnostics and retains duplicate positions", {
  withr::local_options(cli.num_colors = 0, cli.width = 80)
  native_col2rgb <- grDevices::col2rgb
  calls <- integer()
  testthat::local_mocked_bindings(
    col2rgb = function(col, ...) {
      calls <<- c(calls, length(col))
      native_col2rgb(col, ...)
    },
    .package = "grDevices"
  )
  cols <- setNames(sprintf("#%06X", seq_len(2048L)), paste0("c", seq_len(2048L)))
  cols[c(256L, 257L, 513L, 2048L)] <- c("not_a_colour", "not_a_colour", "2e0", "unknown_colour")
  out <- capture.output(error <- tryCatch(show_color(cols), error = identity))
  expect_s3_class(error, "error")
  for (value in c("256", "257", "513", "2048", "not_a_colour", "2e0", "unknown_colour")) {
    expect_match(conditionMessage(error), value, fixed = TRUE)
  }
  expect_identical(out, character())
  expect_lt(sum(calls == 1L), length(cols) * 3 / 4)
})

test_that("show_color requires one non-missing logical reverse control", {
  withr::local_options(cli.num_colors = 0)
  for (bad in list(NULL, logical(), NA, 1, 0, "TRUE", c(TRUE, FALSE),
                   matrix(TRUE), structure(TRUE, class = "AsIs"))) {
    out <- capture.output(error <- tryCatch(show_color("red", rev = bad), error = identity))
    expect_s3_class(error, "error")
    if (inherits(error, "error")) expect_match(conditionMessage(error), "`rev`", fixed = TRUE)
    expect_identical(out, character())
  }
  cols <- c(first = "red", second = "blue", third = "#F008")
  out <- capture.output(value <- withVisible(show_color(cols, rev = TRUE)))
  expect_identical(value$value, rev(cols))
  expect_identical(value$visible, FALSE)
  swatches <- out[grepl("^ #", out)]
  expect_match(swatches[[1]], "#FF000088   #0000FF   #FF0000", fixed = TRUE)
})

test_that("show_color contrasts text against quantised terminal backgrounds", {
  withr::local_options(cli.num_colors = 256)
  out <- capture.output(value <- show_color("#008833"))
  expect_match(out[[1]], "\033[38;5;232m", fixed = TRUE)
  expect_match(out[[1]], "\033[48;5;35m", fixed = TRUE)
  expect_identical(value, "#008833")
  # xterm colour 35 is #00AF5F, where the dark text has higher contrast.
  contrast <- colorspace::contrast_ratio("#00AF5F", c("#080808", "#EEEEEE"))
  expect_gt(contrast[[1]], contrast[[2]])
  expect_gt(contrast[[1]], 4.5)
  for (depth in c(8, 16)) {
    options(cli.num_colors = depth)
    out <- capture.output(show_color("#008833"))
    expect_match(out[[1]], "\033[30m", fixed = TRUE)
    expect_match(out[[1]], "\033[42m", fixed = TRUE)
  }
  options(cli.num_colors = 16777216)
  out <- capture.output(show_color("#008833"))
  expect_match(out[[1]], "\033[38;2;255;255;255m", fixed = TRUE)
  expect_match(out[[1]], "\033[48;2;0;136;51m", fixed = TRUE)
})

test_that("show_color preserves missing values, transparency and copyable attributes", {
  withr::local_options(cli.num_colors = 0, cli.width = 40, width = 40)
  cols <- c(missing = NA_character_, literal = "NA", transparent = "transparent",
            alpha = "#FF000080", short = "#00F8", named = "light blue")
  attr(cols, "type") <- "custom"
  for (depth in c(0, 1, 8, 16, 256, 16777216)) {
    options(cli.num_colors = depth)
    out <- capture.output(value <- withVisible(show_color(cols)))
    plain <- cli::ansi_strip(out)
    swatches <- grepl("^ #", plain)
    labels <- unlist(regmatches(plain[swatches], gregexpr("#[0-9A-F]{8}|#[0-9A-F]{6}", plain[swatches])))
    expect_identical(unname(labels), c(rep("#FFFFFF00", 3), "#FF000080", "#0000FF88", "#ADD8E6"))
    expect_identical(value$value, cols)
    expect_identical(value$visible, FALSE)
    expect_identical(eval(parse(text = plain[!swatches])), cols)
    expect_lte(max(nchar(plain[swatches], type = "width")), 40L)
  }
})

test_that("show_color retains an empty character vector and its public signature", {
  withr::local_options(cli.num_colors = 0)
  out <- capture.output(value <- withVisible(show_color(character())))
  expect_identical(value$value, character())
  expect_identical(value$visible, FALSE)
  expect_identical(tail(out, 1), "character(0)")
  expect_identical(names(formals(show_color)), c("x", "rev"))
  expect_identical(formals(show_color)[["rev"]], FALSE)
})

test_that("show_color round-trips numeric attributes without losing precision", {
  withr::local_options(cli.num_colors = 0, cli.width = 40, width = 40)
  cols <- structure(c(A = "red", B = "#FF000080"),
                    breaks = c(1 / 3, pi, 1e-100),
                    note = list(value = 1 / 3 + pi * 1i, count = 2L))
  for (depth in c(0, 1, 8, 16, 256, 16777216)) for (reverse in c(FALSE, TRUE)) {
    options(cli.num_colors = depth)
    out <- capture.output(value <- withVisible(show_color(cols, rev = reverse)))
    plain <- cli::ansi_strip(out)
    copy <- eval(parse(text = plain[!grepl("^ #", plain)]))
    expect_identical(copy, value$value)
    expect_identical(attributes(value$value)[-1], attributes(cols)[-1])
    expect_identical(value$visible, FALSE)
  }
})

test_that("show_color retains duplicate order and original colour spellings", {
  withr::local_options(cli.num_colors = 0, cli.width = 40, width = 40)
  cols <- setNames(c("red", "#F00", "blue", "red", "#F008", "#FF000088",
                     NA_character_, "transparent"), letters[1:8])
  expected <- c("#FF0000", "#FF0000", "#0000FF", "#FF0000", "#FF000088",
                "#FF000088", "#FFFFFF00", "#FFFFFF00")
  for (depth in c(0, 8, 256, 16777216)) for (reverse in c(FALSE, TRUE)) {
    options(cli.num_colors = depth)
    out <- capture.output(value <- withVisible(show_color(cols, rev = reverse)))
    plain <- cli::ansi_strip(out)
    swatches <- grepl("^ #", plain)
    labels <- unlist(regmatches(plain[swatches], gregexpr("#[0-9A-F]{8}|#[0-9A-F]{6}", plain[swatches])))
    expect_identical(unname(labels), if (reverse) rev(expected) else expected)
    expect_identical(value$value, if (reverse) rev(cols) else cols)
    expect_identical(eval(parse(text = plain[!swatches])), value$value)
  }
})

test_that("show_color keeps complete labels within narrow console widths", {
  withr::local_options(cli.num_colors = 0, cli.width = 40, width = 40)
  cols <- c("red", "blue", "#FF000080", NA_character_)
  expected <- c("#FF0000", "#0000FF", "#FF000080", "#FFFFFF00")
  for (depth in c(0, 8, 256, 16777216)) for (width in c(1, 7, 8, 9, 10, 11, 12, 19)) {
    options(cli.num_colors = depth, cli.width = width)
    out <- capture.output(value <- withVisible(show_color(cols)))
    plain <- cli::ansi_strip(out)
    swatches <- plain[grepl("^ *#", plain)]
    labels <- unlist(regmatches(swatches, gregexpr("#[0-9A-F]{8}|#[0-9A-F]{6}", swatches)))
    expect_identical(unname(labels), expected)
    expect_lte(max(nchar(swatches, type = "width")), max(width, 9))
    expect_identical(value$value, cols)
  }
  options(cli.num_colors = 0, cli.width = 19)
  out <- capture.output(show_color(c("red", "blue")))
  expect_identical(out[[1]], " #FF0000   #0000FF ")
})

test_that("show_color retains swatches at the maximum console width", {
  withr::local_options(cli.num_colors = 0, cli.width = .Machine$integer.max,
                      width = 80, warn = 2)
  cols <- c(A = "red", B = "#F008", C = NA_character_, D = "blue")
  expected <- c("#FF0000", "#FF000088", "#FFFFFF00", "#0000FF")
  for (depth in c(0, 1, 8, 16, 256, 16777216)) for (reverse in c(FALSE, TRUE)) {
    options(cli.num_colors = depth)
    out <- capture.output(value <- withVisible(show_color(cols, rev = reverse)))
    plain <- cli::ansi_strip(out)
    swatches <- grepl("^ *#", plain)
    labels <- unlist(regmatches(plain[swatches], gregexpr("#[0-9A-F]{8}|#[0-9A-F]{6}", plain[swatches])))
    expect_identical(unname(labels), if (reverse) rev(expected) else expected)
    expect_identical(value$value, if (reverse) rev(cols) else cols)
    expect_identical(eval(parse(text = plain[!swatches])), value$value)
    expect_identical(value$visible, FALSE)
  }
})

test_that("show_color reverses names while retaining custom vector attributes", {
  withr::local_options(cli.num_colors = 0, cli.width = 40, width = 40)
  for (named in c(FALSE, TRUE)) {
    cols <- structure(c(A = "red", B = "blue", C = NA_character_, D = "#FF000080"),
                      type = "discrete", note = "metadata")
    expected <- structure(c(D = "#FF000080", C = NA_character_, B = "blue", A = "red"),
                          type = "discrete", note = "metadata")
    if (!named) {
      names(cols) <- NULL
      names(expected) <- NULL
    }
    for (depth in c(0, 1, 8, 16, 256, 16777216)) {
      options(cli.num_colors = depth)
      out <- capture.output(value <- withVisible(show_color(cols, rev = TRUE)))
      plain <- cli::ansi_strip(out)
      expect_identical(value$value, expected)
      expect_identical(value$visible, FALSE)
      expect_identical(eval(parse(text = plain[!grepl("^ #", plain)])), expected)
    }
  }
  empty <- structure(character(), type = "discrete")
  out <- capture.output(value <- show_color(empty, rev = TRUE))
  expect_identical(value, empty)
})

test_that("show_color respects the loaded cli renderer when true colour is requested", {
  withr::local_options(cli.num_colors = 16777216)
  out <- capture.output(value <- withVisible(show_color("#008833")))
  if (getNamespaceVersion("cli") < "3.1.0") {
    expect_match(out[[1]], "38;5;232", fixed = TRUE)
    expect_match(out[[1]], "48;5;35", fixed = TRUE)
  } else {
    expect_match(out[[1]], "38;2;255;255;255", fixed = TRUE)
    expect_match(out[[1]], "48;2;0;136;51", fixed = TRUE)
  }
  expect_identical(value$value, "#008833")
  expect_identical(value$visible, FALSE)
  expect_identical(getOption("cli.num_colors"), 16777216)
})

test_that("show_color preserves interleaved foreground and background styles", {
  withr::local_options(cli.num_colors = 16777216, cli.width = 80, width = 80)
  cols <- structure(c(dark = "#000001", light = "#FFFFFE", again = "#000001",
                      alpha = "#00000080", cyan = "#00FFFF"),
                    note = list(precision = 1 / 3))
  backgrounds <- c("#000001", "#FFFFFE", "#000001", "#7F7F7F", "#00FFFF")
  foregrounds <- c("#FFFFFF", "#000000", "#FFFFFF", "#000000", "#000000")
  for (depth in c(8, 256, 16777216)) {
    options(cli.num_colors = depth)
    expected_foregrounds <- foregrounds
    if (depth < 256) expected_foregrounds[[4L]] <- "#FFFFFF"
    reference <- vapply(seq_along(cols), function(i) {
      cli::combine_ansi_styles(cli::make_ansi_style(expected_foregrounds[[i]]),
        cli::make_ansi_style(backgrounds[[i]], bg = TRUE, grey = FALSE))(
          paste0(" ", cols[[i]], " "))
    }, character(1))
    before <- getOption("cli.num_colors")
    output <- capture.output(value <- withVisible(show_color(cols)))
    expect_identical(output[[1L]], paste(reference, collapse = " "))
    expect_identical(value$value, cols)
    expect_false(value$visible)
    expect_identical(getOption("cli.num_colors"), before)
    expect_identical(eval(parse(text = output[-1L])), cols)
  }
})

test_that("show_color preserves distinct labels on shared composited backgrounds", {
  withr::local_options(cli.num_colors = 0, cli.width = 80, width = 80)
  cols <- structure(c(A = "#00000000", B = "#FF000000", C = "#00FF0000",
                      D = "#0000FF00", E = "#000000", F = "#FFFFFF",
                      G = "#00000000", H = "#FF000001"),
                    note = list(precision = pi))
  backgrounds <- c(rep("#FFFFFF", 4L), "#000000", "#FFFFFF", "#FFFFFF", "#FFFEFE")
  foregrounds <- c(rep("#000000", 4L), "#FFFFFF", rep("#000000", 3L))
  for (depth in c(0, 8, 256, 16777216)) for (reverse in c(FALSE, TRUE)) {
    options(cli.num_colors = depth)
    order <- if (reverse) rev(seq_along(cols)) else seq_along(cols)
    expected <- cols
    expected[] <- cols[order]
    names(expected) <- names(cols)[order]
    reference <- vapply(order, function(i) {
      label <- paste0(" ", cols[[i]], " ")
      if (depth == 0) return(label)
      cli::combine_ansi_styles(cli::make_ansi_style(foregrounds[[i]]),
        cli::make_ansi_style(backgrounds[[i]], bg = TRUE, grey = FALSE))(label)
    }, character(1))
    for (width in c(20, 80)) {
      options(cli.width = width)
      output <- capture.output(value <- withVisible(show_color(cols, rev = reverse)))
      swatches <- grepl("^ *#", cli::ansi_strip(output))
      rows <- if (width == 20) reference else c(paste(reference[1:6], collapse = " "),
                                                paste(reference[7:8], collapse = " "))
      expect_identical(output[swatches], unname(rows))
      expect_identical(value$value, expected)
      expect_false(value$visible)
      expect_identical(eval(parse(text = output[!swatches])), expected)
      expect_identical(getOption("cli.num_colors"), depth)
    }
  }
})

test_that("show_color retains indexed contrast across the standard xterm palette", {
  withr::local_options(cli.num_colors = 256, cli.width = 4096, width = 80)
  base <- c("#000000", "#CD0000", "#00CD00", "#CDCD00", "#0000EE", "#CD00CD", "#00CDCD", "#E5E5E5",
            "#7F7F7F", "#FF0000", "#00FF00", "#FFFF00", "#5C5CFF", "#FF00FF", "#00FFFF", "#FFFFFF")
  index <- 0:215
  levels <- c(0, 95, 135, 175, 215, 255)
  cube <- rbind(levels[index %/% 36L + 1L], levels[index %/% 6L %% 6L + 1L],
                levels[index %% 6L + 1L])
  rgb <- cbind(grDevices::col2rgb(base), cube,
               matrix(rep(8L + 10L * (0:23), each = 3L), 3L))
  cols <- grDevices::rgb(rgb[1L, ], rgb[2L, ], rgb[3L, ], maxColorValue = 255)
  emitted_colour <- function(style) {
    shown <- style(" ")
    tag <- regmatches(shown, regexpr("\\[[0-9;]+m", shown))
    code <- as.integer(strsplit(substr(tag, 2L, nchar(tag) - 1L), ";", fixed = TRUE)[[1L]])
    index <- if (length(code) == 3L) code[[3L]] else {
      code[[1L]] %% 10L + if (code[[1L]] >= 90L) 8L else 0L
    }
    cols[[index + 1L]]
  }
  for (depth in c(8, 16, 256)) {
    options(cli.num_colors = depth)
    foreground <- lapply(c("#000000", "#FFFFFF"), cli::make_ansi_style)
    actual_foreground <- vapply(foreground, emitted_colour, character(1))
    reference <- vapply(cols, function(col) {
      background <- cli::make_ansi_style(col, bg = TRUE, grey = FALSE)
      ratios <- colorspace::contrast_ratio(emitted_colour(background), actual_foreground)
      cli::combine_ansi_styles(foreground[[which.max(ratios)]], background)(paste0(" ", col, " "))
    }, character(1), USE.NAMES = FALSE)
    output <- capture.output(value <- withVisible(show_color(cols)))
    expect_identical(output[[1L]], paste(reference, collapse = " "))
    expect_identical(value$value, cols)
    expect_false(value$visible)
    expect_identical(getOption("cli.num_colors"), depth)
  }
})

test_that("show_color retains empty expressions and validation at every colour depth", {
  withr::local_options(cli.num_colors = 0, cli.width = 80, width = 80)
  inputs <- list(character(), structure(character(), type = "discrete",
                                       note = list(precision = c(pi, 1 / 3))))
  for (cols in inputs) {
    expected <- c("", capture.output(dput(cols, control = c(
      "keepNA", "keepInteger", "niceNames", "showAttributes", "digits17"))))
    for (depth in c(0, 1, 8, 16, 256, 16777216)) for (reverse in c(FALSE, TRUE)) {
      options(cli.num_colors = depth)
      output <- capture.output(value <- withVisible(show_color(cols, rev = reverse)))
      expect_identical(output, expected)
      expect_identical(value$value, cols)
      expect_false(value$visible)
      expect_identical(eval(parse(text = output[-1L])), cols)
      expect_identical(getOption("cli.num_colors"), depth)
    }
  }
  for (bad in list(NULL, NA, 1, matrix(TRUE))) {
    output <- capture.output(expect_error(show_color(character(), rev = bad), "`rev`"))
    expect_identical(output, character())
  }
  for (bad in list(NULL, logical(), list(), matrix(character(), nrow = 0L))) {
    output <- capture.output(expect_error(show_color(bad), "`x`"))
    expect_identical(output, character())
  }
})

test_that("table highlight patterns are validated before forcing table inputs", {
  for (pattern in list(NA_character_, character(), c("a", "b"),
                        matrix("a"), 1, "[")) {
    expect_error(.cat_tb(stop("table input was evaluated"),
                         highlight_pattern = pattern, theme = "none"),
                 "highlight_pattern")
  }
})

test_that("table highlighting keeps style updates bounded as matching rows grow", {
  original <- gt::tab_style
  calls <- 0L
  local_mocked_bindings(tab_style = function(...) {
    calls <<- calls + 1L
    original(...)
  }, .package = "gt")
  counts <- vapply(c(4L, 20L), function(n) {
    calls <<- 0L
    .cat_tb(data.frame(a = rep("hit", n), b = factor(rep("HIT", n))),
            highlight_pattern = "hit", theme = "none")
    calls
  }, integer(1))
  expect_equal(counts[[2L]], counts[[1L]])
})

test_that("table highlighting preserves matched cells and missing values", {
  data <- data.frame(text = c("hit", NA, "other", "HIT"),
                     category = factor(c("other", "hit", NA, "hit")),
                     value = c(1, 2, 3, NA))
  result <- .cat_tb(data, highlight_pattern = "hit", theme = "none")
  styles <- result[["_styles"]]
  body <- styles[!is.na(styles[["rownum"]]), , drop = FALSE]
  expect_identical(sort(paste(body[["colname"]], body[["rownum"]], sep = ":")),
                   c("category:2", "category:4", "text:1", "text:4"))
  expect_identical(result[["_data"]], tibble::as_tibble(data))
  expect_error(.cat_tb(data, highlight_pattern = NA, theme = "none"),
               "highlight_pattern")

  empty <- .cat_tb(data[FALSE, ], highlight_pattern = "hit", theme = "none")
  expect_equal(sum(!is.na(empty[["_styles"]][["rownum"]])), 0L)
})

test_that("messages retain explicit trailing blank lines", {
  for (style in c("full", "chip")) {
    out <- cli::ansi_strip(cli::cli_fmt(.cat_message(c("first\n", "second\n\n"), style = style, timestamp_format = NULL)))
    expect_length(out, 5L)
    expect_identical(trimws(out[c(2L, 4L, 5L)]), rep("", 3L))
    expect_match(out[[3L]], "second", fixed = TRUE)
  }
})

test_that("console tables restore cold integer64 numeric columns", {
  skip_if_not_installed("bit64")
  directory <- withr::local_tempdir()
  fixture <- file.path(directory, "input.rds")
  script <- file.path(directory, "verify.R")
  d <- data.frame(x = bit64::as.integer64(c(-1, -2, -3)))
  saveRDS(list(fn = .cat_tb, data = d), fixture)
  writeLines(c(sprintf("payload <- readRDS(%s)", deparse(fixture)),
    "stopifnot(!('bit64' %in% loadedNamespaces()))",
    "tb <- payload$fn(payload$data, numeric_columns = 'x', theme = 'none')",
    "html <- gt::as_raw_html(tb)",
    "stopifnot(!grepl('NaN', html, fixed = TRUE), all(vapply(c('1.00', '2.00', '3.00'), grepl, logical(1), x = html, fixed = TRUE)))",
    "fills <- unlist(lapply(tb[['_styles']][['styles']], function(s) s[['cell_fill']][['color']]), use.names = FALSE)",
    "stopifnot(length(unique(fills)) == 3L)",
    "cat('COLD_TABLE_OK\n')"), script)
  output <- suppressWarnings(system2(file.path(R.home('bin'), 'Rscript'), c('--vanilla', shQuote(script)), stdout = TRUE, stderr = TRUE))
  expect_null(attr(output, 'status'), info = paste(output, collapse = '\n'))
  expect_identical(tail(output, 1L), 'COLD_TABLE_OK')
})

test_that("console table gradients retain exact integer64 offsets", {
  skip_if_not_installed("bit64")
  fills <- function(table) unlist(lapply(table[["_styles"]][["styles"]], function(s) s[["cell_fill"]][["color"]]), use.names = FALSE)
  d <- data.frame(x = bit64::as.integer64(c("9007199254740993", "9007199254740994", "9007199254740995")))
  reference <- .cat_tb(data.frame(x = 1:3), numeric_columns = "x", theme = "none")
  expect_warning(actual <- .cat_tb(d, numeric_columns = "x", theme = "none"), NA)
  expect_identical(fills(actual), fills(reference))
  expect_identical(actual[["_data"]]$x, d$x)
  wide <- data.frame(x = bit64::as.integer64(c("-9223372036854775807", "0", "9223372036854775807")))
  expect_warning(actual <- .cat_tb(wide, numeric_columns = "x", theme = "none"), NA)
  expect_identical(fills(actual), fills(reference))
})

test_that("console tables exclude SPSS user missing codes from display and gradients", {
  skip_if_not_installed("haven")
  d <- data.frame(x = haven::labelled_spss(c(1, 2, 97, 99), na_values = 99, na_range = c(97, 98)))
  before <- serialize(d, NULL)
  fills <- function(table) unlist(lapply(table[["_styles"]][["styles"]], function(s) s[["cell_fill"]][["color"]]), use.names = FALSE)
  reference <- .cat_tb(data.frame(x = c(1, 2, NA_real_, NA_real_)), numeric_columns = "x", theme = "none")
  for (input in list(d, gt::gt(d))) {
    plain <- .cat_tb(input, theme = "none")
    expect_identical(as.numeric(plain[["_data"]]$x), c(1, 2, NA_real_, NA_real_))
    expect_false(grepl("99.00", gt::as_raw_html(plain), fixed = TRUE))
    actual <- .cat_tb(input, numeric_columns = "x", theme = "none")
    expect_identical(fills(actual), fills(reference))
    expect_identical(as.numeric(actual[["_data"]]$x), c(1, 2, NA_real_, NA_real_))
    expect_false(grepl("99.00", gt::as_raw_html(actual), fixed = TRUE))
  }
  expect_identical(serialize(d, NULL), before)
})

test_that("boxed notices retain complete borders for embedded newlines", {
  withr::local_options(cli.num_colors = 1L, cli.width = 60L)
  box <- function(text) cli::ansi_strip(cli::cli_fmt(.cat_box(text)))
  expect_identical(box("a\nb"), box(c("a", "b")))
  expect_identical(box("a\nb\n"), box(c("a", "b", "")))
  expect_identical(box(42), box("42"))
  expect_identical(utils::capture.output(suppressMessages(.cat_box("a\nb"))), character())
})

test_that("labelled table values share native numeric formatting", {
  skip_if_not_installed("haven")
  cells <- function(table) {
    html <- gt::as_raw_html(table)
    values <- regmatches(html, gregexpr("<td[^>]*>[^<]*</td>", html))[[1L]]
    gsub("<[^>]*>", "", values)
  }
  plain <- data.frame(x = c(1234.5678, -2.34567, NA_real_, Inf))
  d <- data.frame(x = haven::labelled(plain$x, label = "measurement"))
  before <- serialize(d, NULL)
  for (locale in c("en", "de")) {
    for (cols in list(NULL, "x")) {
      input <- gt::gt(d, locale = locale)
      reference <- .cat_tb(gt::gt(plain, locale = locale), numeric_columns = cols, theme = "none")
      actual <- .cat_tb(input, numeric_columns = cols, theme = "none")
      expect_identical(cells(actual), cells(reference))
      expect_identical(actual[["_data"]]$x, d$x)
    }
  }
  text <- data.frame(x = haven::labelled(c("A", "B")))
  expect_identical(cells(.cat_tb(text, numeric_columns = "x", theme = "none")), c("A", "B"))
  expect_identical(serialize(d, NULL), before)
})

test_that("gtsummary pattern highlighting targets the displayed column", {
  d <- data.frame(x = c("search_here", "other", "other"))
  summary <- gtsummary::tbl_summary(d, type = list(x ~ "categorical"))
  result <- .cat_tb(summary, highlight_pattern = "^search_here$", theme = "none")
  at <- which(result[["_data"]][["label"]] == "search_here")
  expect_length(at, 1L)
  styles <- result[["_styles"]]
  fill <- styles[!is.na(styles[["rownum"]]) &
    vapply(styles[["styles"]], function(x) "cell_fill" %in% names(x), logical(1)), , drop = FALSE]
  expect_identical(fill[["colname"]], "label")
  expect_equal(fill[["rownum"]], at)
  expect_match(gt::as_raw_html(result), "search_here", fixed = TRUE)
})

test_that("console message wrapping preserves uninterrupted text", {
  withr::local_options(cli.width = 24L, cli.num_colors = 1L)
  for (style in c("full", "chip")) {
    for (token in c(strrep("A", 55), strrep("\u4e2d", 28))) {
      out <- cli::ansi_strip(cli::cli_fmt(.cat_message(token, timestamp_format = NULL, style = style)))
      expect_true(all(cli::ansi_nchar(out, type = "width") <= 24L))
      pieces <- if (style == "chip") sub("^ *INFO +", "", out) else sub("^ *[^ ]+ +", "", out[1L])
      if (style == "full") pieces <- c(pieces, out[-1L])
      expect_identical(paste0(trimws(pieces), collapse = ""), token)
    }
  }
})

test_that("long plain Han runs wrap without repeatedly trimming their suffixes", {
  trim <- cli::ansi_strtrim
  trims <- 0L
  local_mocked_bindings(ansi_strtrim = function(x, ...) {
    if (length(x) == 1L && startsWith(x, "\u4e2d")) trims <<- trims + 1L
    trim(x, ...)
  }, .package = "cli")
  token <- strrep("\u4e2d\u6587", 1000L)
  lines <- ._pr_wrap(token, 31L)
  expect_identical(trims, 0L)
  expect_true(all(cli::ansi_nchar(lines, type = "width") <= 31L))
  expect_identical(paste0(lines, collapse = ""), token)
  expect_true(all(nchar(head(lines, -1L)) == 15L))
})

test_that("unwrapped notices leave console width unused", {
  fn <- .cat_message
  env <- new.env(parent = environment(fn))
  env$console_width <- function() stop("measured unwrapped console")
  environment(fn) <- env
  text <- paste(rep("unchanged {literal}", 8L), collapse = " ")
  message <- cli::ansi_strip(paste(cli::cli_fmt(fn(text, wrap = FALSE,
    timestamp_format = NULL)), collapse = "\n"))
  expect_match(message, text, fixed = TRUE)
})

test_that("table highlights check repeated factor labels once", {
  data <- data.frame(a = factor(rep(c("hit", "other", NA, "HIT"), 25L)))
  fn <- .cat_tb
  env <- new.env(parent = environment(fn))
  scanned <- integer()
  env$grepl <- function(pattern, x, ...) {
    if (identical(pattern, "^hit$") && length(x) > 1L) scanned <<- c(scanned, length(x))
    base::grepl(pattern, x, ...)
  }
  environment(fn) <- env
  result <- fn(data, highlight_pattern = "^hit$", theme = "none")
  cells <- result[["_styles"]]
  expect_identical(scanned, nlevels(data$a))
  expect_identical(sort(cells$rownum[!is.na(cells$rownum)]),
    which(grepl("^hit$", as.character(data$a), ignore.case = TRUE)))
})

test_that("full notices style all message lines in one batch", {
  lines <- paste("line", seq_len(12L))
  expected <- cli::ansi_strip(cli::cli_fmt(.cat_message(lines, timestamp_format = NULL, wrap = FALSE)))
  style_calls <- integer()
  bold <- cli::style_bold
  local_mocked_bindings(style_bold = function(x, ...) {
    n <- length(x)
    style_calls <<- c(style_calls, n)
    bold(x, ...)
  }, .package = "cli")
  actual <- cli::ansi_strip(cli::cli_fmt(.cat_message(lines, timestamp_format = NULL, wrap = FALSE)))
  expect_identical(sort(style_calls), c(1L, 12L))
  expect_identical(actual, expected)
})

test_that("styled notices handle CRLF line breaks", {
  for (style in c("full", "chip")) {
    lines <- function(x) cli::ansi_strip(cli::cli_fmt(.cat_message(x,
      style = style, timestamp_format = NULL, wrap = FALSE)))
    expect_identical(lines("first\r\nsecond\r\n"), lines("first\nsecond\n"))
  }
  box <- function(x) cli::ansi_strip(cli::cli_fmt(.cat_box(x)))
  expect_identical(box("first\r\nsecond"), box("first\nsecond"))
})

test_that("survival formula notices require the named outcome column", {
  d <- data.frame(age = 1:3, time = 1:3, status = c(0, 1, 0))
  expect_error(.cat_formula(d, "age", outcome = "missing status"), "missing status")
  expect_match(paste(cli::cli_fmt(.cat_formula(d, "age", outcome = "status")), collapse = " "),
               "Cox model", fixed = TRUE)
  expect_match(paste(cli::cli_fmt(.cat_formula(NULL, "age", time = NULL)), collapse = " "),
               "Logistic model", fixed = TRUE)
})

test_that("literal progress steps skip inline markup preflight", {
  format <- cli::format_inline
  seen <- 0L
  local_mocked_bindings(format_inline = function(text, ...) {
    if (identical(text, "Literal work") || identical(text, "Literal done")) seen <<- seen + 1L
    format(text, ...)
  }, .package = "cli")
  run <- function() .cat_step("Literal work", msg_done = "Literal done", i = 2L)
  out <- paste(cli::cli_fmt(run()), collapse = " ")
  expect_identical(seen, 0L)
  expect_match(out, "Literal work", fixed = TRUE)
  expect_match(out, "Literal done", fixed = TRUE)
})

test_that("formula classification decodes integer64 missing outcomes in a fresh process", {
  skip_if_not_installed("bit64")
  folder <- withr::local_tempdir()
  script <- file.path(folder, "formula.R")
  input <- file.path(folder, "formula.rds")
  functions <- c(".cat_formula", ".cat_message", "._type_cfg", "._cli_bg", "._cli_fg",
    "._chip", "console_width", ".register_integer64")
  isolated <- new.env(parent = baseenv())
  for (name in functions) {
    fn <- get(name, asNamespace("UtilsR"))
    environment(fn) <- isolated
    assign(name, fn, isolated)
  }
  data <- data.frame(time = 1:5, DSS = bit64::as.integer64(c("1", "2", NA, "1", "2")))
  saveRDS(list(data = data, fun = isolated$.cat_formula, libs = .libPaths()), input)
  writeLines(c("fixture <- readRDS(commandArgs(TRUE)[1L])", ".libPaths(fixture[['libs']])",
    "stopifnot(!('bit64' %in% loadedNamespaces()))",
    "out <- cli::ansi_strip(cli::cli_fmt(fixture[['fun']](fixture[['data']], NULL)))",
    "cat(out, '\\n', 'loaded_after=', 'bit64' %in% loadedNamespaces(), '\\n', sep='')"), script)
  output <- system2(file.path(R.home("bin"), "Rscript"),
    c("--vanilla", shQuote(script), shQuote(input)), stdout = TRUE, stderr = TRUE)
  expect_true(any(grepl("Cox model", output, fixed = TRUE)), info = paste(output, collapse = "\n"))
  expect_true("loaded_after=TRUE" %in% output)
})

test_that("table highlights evaluate a pattern on repeated character values once", {
  d <- data.frame(a = rep(c("hit", "other", NA, "HIT", "x hit"), 400L))
  fn <- .cat_tb
  env <- new.env(parent = environment(fn))
  env$grepl <- function(pattern, x, ...) {
    if (identical(pattern, "^hit$") && length(x) > 128L) stop("scanned repeated table cells")
    base::grepl(pattern, x, ...)
  }
  environment(fn) <- env
  result <- fn(d, highlight_pattern = "^hit$", theme = "none")
  styles <- result[["_styles"]]
  expect_identical(sort(styles$rownum[!is.na(styles$rownum)]),
    which(grepl("^hit$", d$a, ignore.case = TRUE)))
})

test_that("notices split only elements containing line breaks", {
  messages <- c("first", "", NA_character_, "{literal}", "last")
  render <- function(fn, text, style) {
    cli::ansi_strip(cli::cli_fmt(fn(text, timestamp_format = NULL, wrap = FALSE, style = style)))
  }
  fn <- .cat_message
  env <- new.env(parent = environment(fn))
  env$strsplit <- function(x, ...) {
    if (all(lengths(base::strsplit(x, "\n", fixed = TRUE)) == 1L))
      stop("split single-line notice elements")
    base::strsplit(x, ...)
  }
  environment(fn) <- env
  for (style in c("full", "chip")) {
    expect_identical(render(fn, messages, style), render(.cat_message, messages, style))
    mixed <- c(messages, "two\r\nlines\r\n", "")
    out <- render(fn, mixed, style)
    expect_identical(out, render(.cat_message, mixed, style))
    expect_identical(trimws(out[2:9]), c("", "NA", "{literal}", "last", "two", "lines", "", ""))
  }
})

test_that("console boxes split text only when a line break is present", {
  x <- c("ready", "", NA_character_, cli::col_red("done"))
  draw <- function(text) cli::cli_fmt(.cat_box(text))
  expected <- draw(x)
  multiline <- draw("ready\r\n\r\ndone\r\n")
  ansi_strsplit <- cli::ansi_strsplit
  local_mocked_bindings(ansi_strsplit = function(x, split, ...) {
    if (identical(split, "\n") && identical(x, paste0(c("ready", "", NA_character_, cli::col_red("done")), "\n")))
      stop("split console box text without line breaks")
    ansi_strsplit(x, split, ...)
  }, .package = "cli")
  expect_identical(draw(x), expected)
  expect_identical(draw("ready\n\ndone\n"), multiline)
})

test_that("console colour errors escape malformed byte sequences", {
  for (encoding in c("UTF-8", "bytes")) {
    bad <- rawToChar(as.raw(255L))
    Encoding(bad) <- encoding
    expect_error(show_color(c("red", bad)), "positions.*2.*(?:<ff>|ff)", class = "rlang_error")
  }
})

test_that("console rules keep embedded layout controls on one line", {
  withr::local_options(cli.num_colors = 8L)
  draw <- function(x, line = "=") capture.output(.cat_line(x, line_char = line, width = 50L))
  expect_identical(draw(cli::col_red("first\nsecond")), draw(cli::col_red("first\\nsecond")))
  expect_identical(draw("text", "x\ny"), draw("text", "x\\ny"))
  expect_length(draw("text", "\u2500"), 1L)
})

test_that("console message continuation lines carry their own ANSI styles", {
  withr::local_options(cli.num_colors = 256L, cli.width = 80L)
  draw <- function(x, wrap) cli::cli_fmt(.cat_message(x, style = "chip",
    timestamp_format = NULL, wrap = wrap))
  for (wrap in c(FALSE, TRUE)) {
    actual <- draw(cli::col_red("first\r\nsecond"), wrap)
    expected <- draw(c(cli::col_red("first"), cli::col_red("second")), wrap)
    expect_identical(actual, expected)
    expect_identical(trimws(cli::ansi_strip(actual[2L])), "second")
  }
})

test_that("table gradients do not interpret matrix cells as extra rows", {
  skip_if_not_installed("gt")
  d <- data.frame(id = letters[1:2], x = I(matrix(1:4, 2L)), y = c(1, 2))
  color <- gt::data_color
  calls <- list()
  local_mocked_bindings(data_color = function(data, columns, rows, ...) {
    selector <- rlang::enquo(columns)
    selected <- names(dplyr::select(data[["_data"]], !!selector))
    if ("x" %in% selected) stop("numeric data colour called for a matrix")
    calls[[length(calls) + 1L]] <<- selected
    color(data, columns = !!selector, rows = {{ rows }}, ...)
  }, .package = "gt")
  out <- .cat_tb(d, theme = "none", numeric_columns = c("x", "y"))
  expect_s3_class(out, "gt_tbl")
  expect_identical(calls, list("y"))
  expect_identical(out[["_data"]]$x, d$x)
})

test_that("survival formula notices classify observed factor codes directly", {
  d <- data.frame(time = 1:6, status = ordered(c("0", "1", "0", NA, "2", "0"),
    levels = c("unused", "2", "1", "0")))
  draw <- function() cli::ansi_strip(cli::cli_fmt(.cat_formula(d, "time", time = "time", outcome = "status")))
  expected <- draw()
  n_distinct <- dplyr::n_distinct
  local_mocked_bindings(n_distinct = function(...) {
    x <- list(...)
    if (is.factor(x[[1L]])) stop("hashed every factor outcome to classify the notice")
    n_distinct(...)
  }, .package = "dplyr")
  expect_identical(draw(), expected)
  expect_true(any(grepl("CRR", expected, fixed = TRUE)))
})

test_that("ANSI palette previews reuse the original colour bytes", {
  withr::local_options(cli.num_colors = 256L)
  cols <- c(first = "navy", half = "#FF000080", again = "navy", clear = "#ABCDEF00")
  for (reverse in c(FALSE, TRUE)) {
    expected <- capture.output(value <- show_color(cols, rev = reverse))
    rgb <- grDevices::col2rgb
    alpha_reads <- 0L
    withr::local_options(cli.num_colors = 256L)
    local({
      local_mocked_bindings(col2rgb = function(col, alpha = FALSE) {
        if (isTRUE(alpha) && any(col %in% cols)) {
          alpha_reads <<- alpha_reads + 1L
          if (alpha_reads > 1L) stop("decoded original palette bytes again")
        }
        rgb(col, alpha = alpha)
      }, .package = "grDevices")
      expect_identical(capture.output(actual <- show_color(cols, rev = reverse)), expected)
      expect_identical(actual, value)
      expect_identical(alpha_reads, 1L)
    })
  }
})

test_that("model notices classify sparse factor outcomes with observed tallies", {
  d <- data.frame(time = 1:6, status = factor(rep(c("0", "1", "2"), 2L),
    levels = c("0", "1", "2", paste0("unused", seq_len(25000L)))))
  fn <- .cat_formula
  env <- new.env(parent = environment(fn))
  env$tabulate <- function(bin, nbins) {
    if (nbins > nrow(d)) stop("allocated unused model-outcome levels")
    base::tabulate(bin, nbins)
  }
  environment(fn) <- env
  actual <- testthat::capture_messages(fn(d, "x", time = "time", outcome = "status"))
  expected <- testthat::capture_messages(.cat_formula(d, "x", time = "time", outcome = "status"))
  expect_identical(actual, expected)
  expect_match(actual, "CRR model")
})

test_that("ordinary table colour domains avoid finite row slices", {
  values <- c(-2, 0, 5, NA_real_, Inf, -Inf)
  d <- data.frame(value = values)
  expected <- .cat_tb(d, numeric_columns = "value", theme = "none")
  fn <- .cat_tb
  environment(fn) <- list2env(list("[" = function(x, ...) {
    if (identical(x, values) && length(list(...)) &&
        is.logical(list(...)[[1L]])) stop("finite row slice")
    base::"["(x, ...)
  }), parent = environment(fn))
  result <- fn(d, numeric_columns = "value", theme = "none")
  expect_identical(result[["_styles"]], expected[["_styles"]])
  expect_no_warning(fn(data.frame(value = c(NA_real_, Inf)),
    numeric_columns = "value", theme = "none"))
})

test_that("table highlighting skips unused sparse factor labels", {
  d <- data.frame(group = factor(rep(c("flag", "other", NA), 10),
    levels = c("flag", "other", paste0("unused", 1:5000))))
  expected <- .cat_tb(d, highlight_pattern = "flag", theme = "none")
  fn <- .cat_tb
  environment(fn) <- list2env(list(grepl = function(pattern, x, ...) {
    if (length(x) > nrow(d)) stop("unused highlight labels")
    base::grepl(pattern, x, ...)
  }), parent = environment(fn))
  result <- fn(d, highlight_pattern = "flag", theme = "none")
  expect_identical(result[["_styles"]], expected[["_styles"]])
  expect_identical(result[["_data"]], expected[["_data"]])
})

test_that("console swatches validate distinct colour spellings only once", {
  colors <- rep(c("red", "blue", NA_character_, "transparent"), 300)
  fn <- show_color
  environment(fn) <- list2env(list(as.numeric = function(x, ...) {
    if (length(x) > 4L) stop("repeated colour numeric validation")
    base::as.numeric(x, ...)
  }), parent = environment(fn))
  expected <- capture_display(show_color(colors))
  result <- capture_display(returned <- fn(colors))
  expect_identical(result, expected)
  expect_identical(returned, colors)
})

test_that("console swatches use decoded channels for contrast", {
  x <- c("black", "red", "#00000040", "#4682B4", "#FFFFFF80")
  fn <- show_color
  env <- new.env(parent = environment(fn))
  env$strtoi <- function(...) stop("decoded swatch hex text again")
  environment(fn) <- env
  for (depth in c(16L, 256L, 16777216L)) {
    withr::local_options(cli.num_colors = depth)
    expect_identical(capture.output(fn(x, rev = TRUE)), capture.output(show_color(x, rev = TRUE)))
  }
})

test_that("console swatches print rows without splitting the styled vector", {
  withr::local_options(cli.num_colors = 1L, width = 49L)
  x <- rep(c("black", "red", "white", "#00000080", "blue"), 210L)
  fn <- show_color
  env <- new.env(parent = environment(fn))
  env$split <- function(x, f, ...) {
    if (is.character(x) && length(x) > 1024L) stop("prebuilt all console swatch rows")
    base::split(x, f, ...)
  }
  environment(fn) <- env
  expect_identical(capture.output(fn(x)), capture.output(show_color(x)))
  expect_identical(capture.output(fn(character())), capture.output(show_color(character())))
})

test_that("console color previews avoid mostly unique row lookups", {
  withr::local_options(cli.num_colors = 1L)
  x <- sprintf("#%06X", seq_len(3300L))
  x[round(seq.int(1, length(x), length.out = 1024L))] <- "red"
  expected <- capture.output(show_color(x))
  fn <- show_color
  env <- new.env(parent = environment(fn))
  env$match <- function(x, table, ...) {
    if (length(table) > 1600L) stop("matched mostly unique console colors")
    base::match(x, table, ...)
  }
  environment(fn) <- env
  expect_identical(capture.output(fn(x)), expected)
})

test_that("table gradients need no infinity selector for integer columns", {
  d <- data.frame(x = c(1L, 2L, NA_integer_, 4L))
  expected <- .cat_tb(d, theme = "none", numeric_columns = "x")
  fn <- .cat_tb
  env <- new.env(parent = environment(fn))
  env$is.infinite <- function(x) {
    if (identical(x, d$x)) stop("checked integer table colors for infinity")
    base::is.infinite(x)
  }
  environment(fn) <- env
  actual <- fn(d, theme = "none", numeric_columns = "x")
  expect_identical(actual[["_styles"]], expected[["_styles"]])
})

test_that("hex console swatches bypass numeric palette-index coercion", {
  withr::local_options(cli.num_colors = 1L)
  fn <- show_color
  environment(fn) <- list2env(list(as.numeric = function(x, ...) {
    if (is.character(x) && any(startsWith(x, "#"))) stop("tried to parse a hex swatch as a numeric index")
    base::as.numeric(x, ...)
  }), parent = environment(fn))
  x <- c(red = "#FF0A0CCC", blue = "blue", black = "#000000", missing = NA_character_)
  expect_identical(capture.output(fn(x)), capture.output(show_color(x)))
  expect_error(fn(c("#FFFFFF", "0x2", "#broken")), "positions.*2.*3")
})

test_that("repeated console colours reuse their first swatch index", {
  withr::local_options(cli.num_colors = 256L, width = 90L)
  x <- c(pale = "#00000000", blue = "blue", again = "#0000FF", black = "#000000",
         white = "#FFFFFF", faded = "#00000000")
  fn <- show_color
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(hex))) stop("rematched rendered console swatches to their colours")
    base::match(x, table, ...)
  }), parent = environment(fn))
  for (reverse in c(TRUE, FALSE)) {
    expect_identical(capture.output(fn(x, rev = reverse)),
                     capture.output(show_color(x, rev = reverse)))
  }
})

test_that("console swatch width comes from decoded alpha instead of all labels", {
  withr::local_options(cli.num_colors = 1L, width = 21L)
  fn <- show_color
  environment(fn) <- list2env(list(nchar = function(x, ...) {
    if (identical(substitute(x), quote(hex))) stop("measured every hexadecimal swatch label")
    base::nchar(x, ...)
  }), parent = environment(fn))
  for (values in list(character(), c("black", "white"), c("#00000000", "#FFFFFF", "red"))) {
    expect_identical(capture.output(fn(values)), capture.output(show_color(values)))
  }
})

test_that("valid repeated colour swatches avoid expanding validation masks", {
  withr::local_options(cli.num_colors = 1L)
  cols <- rep(c("red", "#10101080", "blue"), 402L)
  allow_invalid <- FALSE
  f <- show_color
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(bad_encoding)) && !missing(i) && length(i) == length(cols) &&
        is.integer(i) && !allow_invalid) stop("expanded the success-path colour validation mask")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  expect_identical(capture.output(f(cols)), capture.output(show_color(cols)))
  allow_invalid <- TRUE
  cols[11L] <- "not a palette colour"
  expected <- tryCatch(show_color(cols), error = conditionMessage)
  actual <- tryCatch(f(cols), error = conditionMessage)
  expect_identical(actual, expected)
})

test_that("opaque console swatches reuse decoded RGB bytes", {
  cols <- c("navy", "red", "#00AAFF", "green")
  mixed <- c("#FF000080", "navy", "#AAAAAA00", "red")
  rgb <- grDevices::col2rgb
  draw <- function(x) capture.output(show_color(x, rev = TRUE))
  for (depth in c(16L, 256L, 16777216L)) {
    withr::local_options(cli.num_colors = depth)
    expected <- lapply(list(cols, mixed), draw)
    local({
      local_mocked_bindings(col2rgb = function(col, alpha = FALSE) {
        if (!alpha && length(col) > 1L && any(col %in% c("#000080", "#FF0000")))
          stop("decoded composited RGB for an opaque console swatch")
        rgb(col, alpha = alpha)
      }, .package = "grDevices")
      expect_identical(lapply(list(cols, mixed), draw), expected)
    })
  }
})

test_that("composited console swatches group preview positions once", {
  cols <- c("#FEFEFE00", "#00000000", "#FFFFFF", "#004488", "#00110000")
  f <- show_color
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(preview))) stop("rematched composited swatch colour keys")
    base::match(x, table, ...)
  }), parent = environment(f))
  for (depth in c(16L, 256L, 16777216L)) {
    withr::local_options(cli.num_colors = depth)
    expect_identical(capture.output(f(cols, rev = TRUE)), capture.output(show_color(cols, rev = TRUE)))
  }
})

test_that("console swatch contrast avoids calculating both transforms per channel", {
  x <- c("black", "#00000000", "#7F7F7F", "#222222", "#10AAC2", "#CE200080")
  f <- show_color
  environment(f) <- list2env(list(ifelse = function(test, yes, no) {
    if (identical(substitute(test), quote(v <= 0.03928)))
      stop("calculated both transformations for console channels")
    base::ifelse(test, yes, no)
  }), parent = environment(f))
  for (depth in c(16L, 256L, 16777216L)) {
    withr::local_options(cli.num_colors = depth)
    expect_identical(capture.output(f(x)), capture.output(show_color(x)))
  }
})

test_that("binary model notices skip distinct outcome hashing", {
  n_distinct <- dplyr::n_distinct
  local_mocked_bindings(n_distinct = function(..., na.rm = FALSE) {
    x <- list(...)[[1L]]
    if (is.logical(x) || (is.integer(x) && all(x %in% c(0L, 1L, NA_integer_))))
      stop("grouped the values of a binary model outcome")
    n_distinct(..., na.rm = na.rm)
  }, .package = "dplyr")
  for (out in list(c(FALSE, TRUE, NA, TRUE), c(0L, 1L, NA_integer_, 1L))) {
    d <- data.frame(time = 4:1, event = out)
    expect_match(testthat::capture_messages(.cat_formula(d, "age", outcome = "event")), "Cox model")
  }
  d <- data.frame(time = 4:1, event = c(0L, 1L, 2L, 1L))
  expect_match(testthat::capture_messages(.cat_formula(d, "age", outcome = "event")), "CRR model")
})

test_that("hex swatch previews skip numeric index flag allocation", {
  x <- c("#123456", "#98765488", "#ABCDEF")
  fn <- show_color
  environment(fn) <- list2env(list(rep = function(x, ...) {
    if (identical(x, FALSE)) stop("allocated numeric palette index flags for hex swatches")
    base::rep(x, ...)
  }), parent = environment(fn))
  expect_identical(capture.output(fn(x)), capture.output(show_color(x)))
  expect_error(fn(c(x, "#BADHEX")), "BADHEX")
})

test_that("distinct forward swatches reuse their RGBA matrix", {
  cols <- c("#A06030", "blue", "#0D8329A0", "#FAC07080")
  withr::local_options(cli.num_colors = 16777216L)
  fn <- show_color
  environment(fn) <- list2env(list(`[` = function(x, i, j, ...) {
    if (!missing(j) && identical(substitute(j), quote(source)) && is.matrix(x))
      stop("copied all resolved console swatch channels")
    cl <- sys.call()
    cl[[1L]] <- base::`[`
    eval(cl, envir = parent.frame())
  }), parent = environment(fn))
  expect_identical(utils::capture.output(fn(cols)), utils::capture.output(show_color(cols)))
})

test_that("explicit table colouring visits only the selected numeric columns", {
  fn <- .cat_tb
  environment(fn) <- list2env(list("vapply" = function(X, FUN, FUN.VALUE, ...) {
    if (identical(FUN, is.numeric) && identical(names(X), c("score", "other", "label"))) stop("unexpected vapply in .cat_tb")
    base::vapply(X, FUN, FUN.VALUE, ...)
  }), parent = environment(fn))
  d <- data.frame(score = c(1, 2, 3), other = 6:8, label = c("A", "B", "C"))
  result <- fn(d, numeric_columns = "score", theme = "none")
  expected <- .cat_tb(d, numeric_columns = "score", theme = "none")
  expect_identical(result[["_data"]], expected[["_data"]])
  expect_identical(result[["_styles"]], expected[["_styles"]])
})

test_that("unmatched repeated table highlights avoid remapping row positions", {
  fn <- .cat_tb
  environment(fn) <- list2env(list("match" = function(x, table, ...) {
    if (identical(substitute(x), quote(values)) && identical(substitute(table), quote(keys)) && isTRUE(getOption("utilsr.test.empty_highlight"))) stop("unexpected match in .cat_tb")
    base::match(x, table, ...)
  }), parent = environment(fn))
  withr::local_options(utilsr.test.empty_highlight = TRUE)
  d <- data.frame(a = rep(c("text", "answer", NA), 500L))
  result <- fn(d, highlight_pattern = "^find$", theme = "none")
  expect_identical(result[["_styles"]], .cat_tb(d, highlight_pattern = "^find$", theme = "none")[["_styles"]])
  withr::local_options(utilsr.test.empty_highlight = FALSE)
  result <- fn(d, highlight_pattern = "^text$", theme = "none")
  expect_equal(stats::na.omit(result[["_styles"]]$rownum) |> as.integer(), seq.int(1, 1500, by = 3L))
})

test_that("unmatched factor table highlights skip row position lookup", {
  fn <- .cat_tb
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(hit)) && !any(x)) stop("unexpected [ in .cat_tb")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(fn))
  values <- rep(c("yes", "no", NA), 40L)
  d <- data.frame(small = factor(values),
    sparse = factor(values, levels = c("yes", "no", paste0("unused", 1:1000))))
  out <- fn(d, highlight_pattern = "^absent$", theme = "none")
  expect_identical(out[["_styles"]], .cat_tb(d, highlight_pattern = "^absent$", theme = "none")[["_styles"]])
  out <- fn(d, highlight_pattern = "^yes$", theme = "none")
  expect_equal(sum(!is.na(out[["_styles"]]$rownum)), 80L)
})

test_that("Fully matched dense factors use observed table rows", {
  f <- .cat_tb
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(hit)) && length(i) > 64L)
      stop("looked up all matched factor rows")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(status = factor(rep(c("Hit A", "Hit B", NA), 40L)))
  tbl <- f(d, highlight_pattern = "^hit", theme = "none")
  expect_equal(sort(tbl[["_styles"]]$rownum), which(!is.na(d$status)))
})

test_that("Constant double outcomes avoid cardinality hashing for formula labels", {
  d <- data.frame(time = 1:2000, DSS = rep(0.5, 2000))
  show <- function(d) testthat::capture_messages(.cat_formula(d, co_var = NULL))
  original <- dplyr::n_distinct
  local_mocked_bindings(n_distinct = function(..., na.rm = FALSE) {
    a <- list(...)
    if (length(a) == 1L && is.double(a[[1L]]) && length(a[[1L]]) == 2000L &&
        min(a[[1L]]) == max(a[[1L]])) stop("hashed a constant survival outcome")
    original(..., na.rm = na.rm)
  }, .package = "dplyr")
  expect_match(show(d), "Cox model", fixed = TRUE)
  d$DSS[1:2] <- c(0, 1)
  expect_match(show(d), "CRR model", fixed = TRUE)
})

test_that("Uniform table highlight columns need no complete label dictionary", {
  d <- data.frame(label = rep.int("ready", 1800L))
  f <- .cat_tb
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(values)) && length(x) == nrow(d))
      stop("deduplicated a uniform table highlight column")
    base::unique(x, ...)
  }), parent = environment(f))
  for (pattern in c("^ready$", "^missing$")) {
    got <- f(d, highlight_pattern = pattern, theme = "none")
    expect_identical(got[["_styles"]],
      .cat_tb(d, highlight_pattern = pattern, theme = "none")[["_styles"]])
  }
})

test_that("Repeated message wrapping keeps lines and indentation while reusing results", {
  withr::local_options(width = 38L, cli.num_colors = 1L)
  msg <- rep(c("a line wider than the given console width for wrapping", "", "other message", NA), 60L)
  f <- .cat_message
  wraps <- 0L
  environment(f) <- list2env(list(._pr_wrap = function(...) {
    wraps <<- wraps + 1L
    if (wraps > 4L) stop("wrapped copies of the same console message")
    ._pr_wrap(...)
  }), parent = environment(f))
  draw <- function(fn) cli::ansi_strip(cli::cli_fmt(fn(msg, timestamp_format = NULL)))
  expect_identical(draw(f), draw(.cat_message))
})

test_that("Windows line breaks are normalized without rescanning unrelated messages", {
  msg <- rep("simple line", 700L)
  msg[c(11L, 355L, 698L)] <- c("first\r\nsecond", "quoted\ntext", "last\n")
  f <- .cat_message
  environment(f) <- list2env(list(grep = function(pattern, x, ...) {
    if (identical(pattern, "\r\n") && length(x) > 3L) stop("searched nonmultiline messages for CRLF")
    base::grep(pattern, x, ...)
  }), parent = environment(f))
  draw <- function(fn) cli::ansi_strip(cli::cli_fmt(fn(msg, timestamp_format = NULL, wrap = FALSE)))
  expect_identical(draw(f), draw(.cat_message))
})

test_that("Identically wrapped console messages expand directly in chip and text styles", {
  withr::local_options(width = 34L, cli.num_colors = 1L)
  lines <- rep("two words are followed by other words beyond the line width", 160L)
  f <- .cat_message
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(lines)) && length(table) == 1L)
      stop("rematched identical wrapped messages")
    base::match(x, table, ...)
  }), parent = environment(f))
  render <- function(fn, style) cli::ansi_strip(cli::cli_fmt(fn(lines, style = style, timestamp_format = NULL)))
  for (style in c("chip", "full")) expect_identical(render(f, style), render(.cat_message, style))
})

test_that("Complete console messages do not build a missing label mask", {
  msg <- rep(c("a line", "", "another\tline"), 180L)
  f <- .cat_message
  environment(f) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(lines)) && !anyNA(x))
      stop("built missing flags for complete console lines")
    base::is.na(x)
  }), parent = environment(f))
  render <- function(fn, x) cli::ansi_strip(cli::cli_fmt(fn(x, timestamp_format = NULL, wrap = FALSE)))
  expect_identical(render(f, msg), render(.cat_message, msg))
  msg[22L] <- NA_character_
  expect_identical(render(f, msg), render(.cat_message, msg))
})

test_that("Wrapping many uniform messages never builds the full line dictionary", {
  lines <- rep.int("one repeatable message", 1200L)
  f <- .cat_message
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(lines)) && length(x) == length(lines))
      stop("deduplicated a uniform message buffer")
    base::unique(x, ...)
  }), parent = environment(f))
  withr::local_options(cli.width = 80L)
  run <- function(fn) cli::cli_fmt(fn(lines, timestamp_format = NULL))
  actual <- run(f)
  expect_length(actual, length(lines))
  expect_identical(actual, run(.cat_message))
})

test_that("A fully matched sparse factor table does not index missing row positions", {
  skip_if_not_installed("gt")
  d <- data.frame(cell = factor(rep(c("matchOne", "matchTwo"), 42L),
                   levels = c("matchOne", "matchTwo", paste0("spare", 1:512))))
  f <- .cat_tb
  environment(f) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(!is.na(codes)))) stop("indexed complete sparse factor rows")
    base::which(x, ...)
  }), parent = environment(f))
  run <- function(fn) fn(d, highlight_pattern = "^match", theme = "none")[["_styles"]]
  expect_identical(run(f), run(.cat_tb))
  d$cell[19L] <- NA
  expect_false(19L %in% .cat_tb(d, highlight_pattern = "^match", theme = "none")[["_styles"]]$rownum)
})

test_that("Ordered sparse table factors align highlights without rematching codes", {
  lv <- sprintf("level%05d", 1:3600)
  d <- data.frame(key = factor(lv[seq.int(2L, 2400L, 2L)], levels = lv))
  f <- .cat_tb
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(codes)) && identical(substitute(table), quote(observed)))
      stop("rematched ordered sparse factor codes")
    base::match(x, table, ...)
  }), parent = environment(f))
  out <- f(d, highlight_pattern = "00$", theme = "none")[["_styles"]]
  expect_identical(out$rownum[!is.na(out$rownum)], seq.int(50L, 1200L, 50L))
})

test_that("Descending sparse table keys keep their highlighted rows", {
  n <- 1220L
  labels <- sprintf("key%05d", seq_len(3L * n))
  ids <- seq.int(2L * n, 2L, by = -2L)
  d <- data.frame(group = structure(ids, levels = labels, class = "factor"))
  f <- .cat_tb
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(codes)) && identical(substitute(table), quote(observed)))
      stop("rematched decreasing sparse table keys")
    base::match(x, table, ...)
  }), parent = environment(f))
  out <- f(d, highlight_pattern = "40$", theme = "none")[["_styles"]]
  expect_identical(out$rownum[!is.na(out$rownum)], grep("40$", labels[ids]))
})

test_that("Text highlights select contiguous rows without matching every cell", {
  n <- 1400L
  data <- data.frame(cell = rep(c("none", "YES", NA_character_, "yes"), c(300L, 400L, 400L, 300L)))
  f <- .cat_tb
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(values)) && length(x) == n)
      stop("matched every highlighted cell label")
    base::match(x, table, ...)
  }), parent = environment(f))
  draw <- function(fn) fn(data, highlight_pattern = "^yes$")
  want <- draw(.cat_tb)
  got <- draw(f)
  expect_identical(got[["_styles"]], want[["_styles"]])
})

test_that("Repeated multiline notices preserve blank lines without repeated splitting", {
  msg <- rep(c("first\r\n", "", "second\nthird\n", "first\r\n"), 90L)
  run <- function(fn) capture.output(fn(msg, timestamp_format = NULL, wrap = FALSE), type = "message")
  f <- .cat_message
  environment(f) <- list2env(list(strsplit = function(x, ...) {
    if (length(x) == length(msg)) stop("split all repeated multiline notices")
    base::strsplit(x, ...)
  }), parent = environment(f))
  expect_identical(run(f), run(.cat_message))
})

test_that("Console notices skip wrapping already fitting plain lines", {
  values <- c(sprintf("Item %03d", seq_len(400L)), strrep("long", 20L), "leading  spaces", "   ")
  f <- .cat_message
  environment(f) <- list2env(list(._pr_wrap = function(text, width, ...) {
    if (startsWith(text, "Item ")) stop("wrapped a fitting plain message line")
    ._pr_wrap(text, width, ...)
  }), parent = environment(f))
  withr::local_options(list(width = 65L))
  run <- function(fn) capture.output(fn(values, timestamp_format = NULL), type = "message")
  expect_identical(run(f), run(.cat_message))
})

test_that("Unstyled console boxes preserve line breaks without ANSI splitting", {
  withr::local_options(cli.num_colors = 1L, cli.width = 68L)
  message <- c("first\r\nsecond\n", "", "final")
  read <- function() capture.output(.cat_box(message), type = "message")
  expected <- read()
  original <- cli::ansi_strsplit
  local_mocked_bindings(ansi_strsplit = function(x, split, ...) {
    if (identical(split, "\n") && any(startsWith(x, "first")))
      stop("used ANSI splitting in a plain console box")
    original(x, split, ...)
  }, .package = "cli")
  expect_identical(read(), expected)
})

test_that("Long formula notices only quote terms requiring R name escaping", {
  heads <- c(paste0("var", seq_len(128L)), "if", ".1", "café", "a b")
  data <- data.frame(outcome = 0:1)
  f <- .cat_formula
  environment(f) <- list2env(list(deparse1 = function(expr, ...) {
    if (is.name(expr) && startsWith(as.character(expr), "var"))
      stop("deparsed an ordinary formula name")
    base::deparse1(expr, ...)
  }), parent = environment(f))
  capture <- function(fn) cli::ansi_strip(cli::cli_fmt(fn(data, heads, time = NULL, outcome = "outcome")))
  expect_identical(capture(f), capture(.cat_formula))
})

test_that("Adjacent table highlights reuse the same rows for shared text columns", {
  x <- rep(c("match", "other", NA_character_), 440L)
  d <- vctrs::new_data_frame(list(a = x, b = x))
  pattern <- "^match$"
  expected <- .cat_tb(d, highlight_pattern = pattern, theme = "none")[["_styles"]]
  calls <- 0L
  f <- .cat_tb
  environment(f) <- list2env(list(grepl = function(pattern, x, ...) {
    if (identical(pattern, "^match$") && length(x) > 1L) calls <<- calls + 1L
    base::grepl(pattern, x, ...)
  }), parent = environment(f))
  out <- f(d, highlight_pattern = pattern, theme = "none")
  expect_identical(calls, 1L)
  expect_identical(out[["_styles"]], expected)
})

test_that("Numeric table selectors remain literal when local names are data columns", {
  d <- data.frame(fmt_cols = c("x", "y"), col = c(FALSE, TRUE), value = c(2.3, 5.6))
  formatted <- .cat_tb(d, theme = "none")
  expect_identical(formatted[["_formats"]][[1L]][["cols"]], "value")
  coloured <- .cat_tb(d, numeric_columns = "value", theme = "none")
  styles <- coloured[["_styles"]]
  cells <- styles[styles$locname == "data", , drop = FALSE]
  expect_identical(unique(cells$colname), "value")
  expect_identical(sort(unique(cells$rownum)), 1:2)
})

test_that("Table colour row selection is independent of internal field names", {
  d <- data.frame(complete = c(FALSE, TRUE), ordinary = 1:2,
                  rows = c(40L, 50L), value = c(2.3, 5.6))
  table <- .cat_tb(d, numeric_columns = "value", theme = "none")
  styles <- table[["_styles"]]
  styles <- styles[styles$locname == "data", , drop = FALSE]
  expect_identical(sort(unique(styles[["rownum"]])), 1:2)
  expect_identical(unique(styles[["colname"]]), "value")
})

test_that("Highlights use resolved row positions when a table includes a rows column", {
  data <- data.frame(rows = rep(1L, 3L), group = c("hit", "miss", "hit"))
  result <- .cat_tb(data, theme = "none", highlight_pattern = "^hit$")
  styles <- result[["_styles"]]
  expect_identical(styles$rownum[styles$locname == "data" & styles$colname == "group"], c(1L, 3L))
})

test_that("Table headers keep existing fields when changing only a subtitle or title", {
  d <- data.frame(a = 1:3)
  made <- .cat_tb(d, subtitles = "New subtitle", theme = "none")
  expect_identical(as.character(made[["_heading"]][["subtitle"]]), "New subtitle")
  expect_match(gt::as_raw_html(made), "New subtitle", fixed = TRUE)
  original <- gt::tab_header(gt::gt(d), gt::md("**Original**"), gt::md("Old subtitle"))
  heading <- original[["_heading"]]
  titled <- .cat_tb(original, titles = "Changed")
  subtitled <- .cat_tb(original, subtitles = "Changed")
  expect_identical(titled[["_heading"]][["subtitle"]], heading[["subtitle"]])
  expect_identical(subtitled[["_heading"]][["title"]], heading[["title"]])
})

test_that("Binary outcome factors use their declared levels in formula notices", {
  data <- data.frame(time = rep(12, 1460L), DSS = ordered(rep(c("Dead", NA, "Alive", NA), 365L)))
  f <- .cat_formula
  environment(f) <- list2env(list(.factor_tally = function(...) stop("counted levels in a binary outcome")),
                            parent = environment(f))
  text <- capture.output(f(data, "age"), type = "message")
  expect_true(any(grepl("Cox model", text, fixed = TRUE)))
})

test_that("Compact integer model outcomes use direct counts for the formula notice", {
  d <- data.frame(time = rep(12, 1440L), DSS = rep(c(-2L, 3L, 7L, NA_integer_), 360L))
  original <- dplyr::n_distinct
  local_mocked_bindings(n_distinct = function(..., na.rm = FALSE) {
    if (identical(list(...)[[1L]], d$DSS)) stop("hashed a compact model outcome")
    original(..., na.rm = na.rm)
  }, .package = "dplyr")
  output <- capture.output(.cat_formula(d, "age"), type = "message")
  expect_true(any(grepl("CRR model", output, fixed = TRUE)))
})

test_that("Formula notices quote repeated non-syntactic names only once", {
  d <- data.frame(time = c(3, 6), DSS = c(0, 1))
  terms <- rep(c("age", "score with space", "if", "x+z"), 300L)
  f <- .cat_formula
  calls <- 0L
  environment(f) <- list2env(list(deparse1 = function(expr, ...) {
    if (identical(expr, as.name("score with space"))) {
      calls <<- calls + 1L
      if (calls > 1L) stop("quoted the same formula term repeatedly")
    }
    base::deparse1(expr, ...)
  }), parent = environment(f))
  render <- function(fn) {
    text <- cli::ansi_strip(capture.output(fn(d, terms), type = "message"))
    sub("^\\[[^]]+\\] +", "", text)
  }
  expect_identical(render(f), render(.cat_formula))
  expect_identical(calls, 1L)
})

test_that("Console boxes normalize only lines with carriage returns", {
  x <- c(sprintf("entry %02d", 1:40), "line A\r\nline B", "with\nnewline", NA)
  show <- function(f) cli::ansi_strip(cli::cli_fmt(f(x)))
  expected <- show(.cat_box)
  fn <- .cat_box
  environment(fn) <- list2env(list(gsub = function(pattern, replacement, x, ...) {
    if (identical(pattern, "\r\n") && length(x) > 1L) stop("rewrote unaffected console box lines")
    base::gsub(pattern, replacement, x, ...)
  }), parent = environment(fn))
  expect_identical(show(fn), expected)
  expect_match(paste(expected, collapse = "\n"), "line B")
})

test_that("Untimestamped console messages skip measuring an empty stamp", {
  show <- function(stamp, style) cli::ansi_strip(
    cli::cli_fmt(.cat_message(c("first", "second"), timestamp_format = stamp, style = style)))
  expected <- lapply(c("full", "chip"), function(style) show(NULL, style))
  native <- cli::ansi_nchar
  local_mocked_bindings(ansi_nchar = function(x, ...) {
    if (identical(x, "") && identical(sys.call(-1L)[[1L]], quote(.cat_message)))
      stop("measured an absent console timestamp")
    native(x, ...)
  }, .package = "cli")
  expect_identical(lapply(c("full", "chip"), function(style) show(NULL, style)), expected)
})

test_that("A chip notice does not style its timestamp twice", {
  withr::local_options(cli.num_colors = 16777216L)
  run <- function(style) capture.output(.cat_message("finished", style = style, timestamp_format = "Log", wrap = FALSE), type = "message")
  old <- run("chip")
  regular <- run("full")
  native <- cli::col_magenta
  local_mocked_bindings(col_magenta = function(x) {
    if (identical(x, "Log")) stop("coloured a chip timestamp as a full notice")
    native(x)
  }, .package = "cli")
  expect_identical(run("chip"), old)
  expect_match(paste(cli::ansi_strip(regular), collapse = "\n"), "finished")
})

test_that("Plain boxes split only their multiline entries", {
  withr::local_options(cli.num_colors = 1L, cli.width = 55L)
  value <- c("", paste("Line", 1:149), "A\r\nB\n")
  display <- .cat_box
  environment(display) <- list2env(list(strsplit = function(x, ...) {
    if (length(x) == length(value)) stop("split every plain box line")
    base::strsplit(x, ...)
  }), parent = environment(display))
  show <- function(fn) capture.output(fn(value), type = "message")
  expect_identical(show(display), show(.cat_box))
})

test_that("Unmatched dense factor highlights skip converting their row codes", {
  d <- data.frame(a = factor(rep(c("blue", "red", NA), 430L)))
  f <- .cat_tb
  environment(f) <- list2env(list(as.integer = function(x, ...) {
    if (identical(substitute(x), quote(values)) && rlang::is_reference(x, d[["a"]]))
      stop("converted all table factor codes for a pattern with no matching label")
    base::as.integer(x, ...)
  }), parent = environment(f))
  draw <- function(fn) fn(d, highlight_pattern = "^unmatched$", theme = "none")[["_styles"]]
  expect_identical(draw(f), draw(.cat_tb))
})

test_that("Repeated multiline box notices expand shared split rows", {

  lines <- rep(c("one line\nnext", "second\npart"), 150L)
  f <- .cat_box
  environment(f) <- list2env(list(strsplit = function(x, ...) {
    if (length(x) > 10L) stop("split every repeated multiline box message")
    base::strsplit(x, ...)
  }), parent = environment(f))
  withr::local_options(list(width = 50L, cli.num_colors = 1L))
  expect_identical(capture.output(f(lines), type = "message"),
                   capture.output(.cat_box(lines), type = "message"))

})

test_that("Colour diagnostics reuse the existing distinct input dictionary", {

  x <- rep(c("red", "#12345688", "not-a-colour", "2"), 440L)
  fn <- show_color
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(x[!bad_encoding])) && length(x) > 1000L)
      stop("rehashed colour labels after their batched validation failed")
    base::unique(x, ...)
  }), parent = environment(fn))
  error <- function(f) tryCatch(f(x), error = conditionMessage)
  expect_identical(error(fn), error(show_color))

})

test_that("All multiline box entries reuse the original text for carriage-return checks", {
  f <- .cat_box
  environment(f) <- list2env(list("[" = function(x, ...) {
    if (identical(substitute(x), quote(cat_text)) && identical(substitute(list(...))[[2L]], quote(multiline))) stop("performed redundant work")
    base::"["(x, ...)
  }), parent = environment(f))
  values <- c("a\nb", "c\r\nd", "e\nf\ng")
  expect_identical(cli::ansi_strip(cli::cli_fmt(f(values))),
                   cli::ansi_strip(cli::cli_fmt(.cat_box(values))))
})

test_that("Unwrapped one-line notices skip measuring an existing timestamp", {
  f <- .cat_message
  environment(f) <- list2env(list(Sys.time = function() as.POSIXct("2026-01-02 03:04:05", tz = "UTC")),
                           parent = environment(f))
  show <- function() cli::ansi_strip(cli::cli_fmt(f("done", timestamp_format = "%H:%M", wrap = FALSE)))
  expected <- show()
  width <- cli::ansi_nchar
  local_mocked_bindings(ansi_nchar = function(x, ...) {
    if (identical(x, "03:04")) stop("performed redundant work")
    width(x, ...)
  }, .package = "cli")
  expect_identical(show(), expected)
})

test_that("Well-encoded colour diagnostics reuse the original vector", {
  f <- show_color
  environment(f) <- list2env(list("[" = function(x, ...) {
    if (identical(substitute(x), quote(x)) && identical(substitute(list(...))[[2L]], quote(!bad_encoding))) stop("performed redundant work")
    base::"["(x, ...)
  }), parent = environment(f))
  values <- c("red", "not-a-colour", "3")
  expect_error(f(values), "positions.*2.*3")
})

test_that("Hex swatches find numeric candidates without a missingness mask", {
  f <- show_color
  environment(f) <- list2env(list("is.na" = function(x, ...) {
    if (identical(substitute(x), quote(colours))) stop("performed redundant work")
    base::"is.na"(x, ...)
  }), parent = environment(f))
  values <- c("#FF0000", "#AAAA0010", "#00007F", NA_character_)
  output <- function(fn) capture.output(out <- fn(values))
  expect_identical(output(f), output(show_color))
})

test_that("Probe descending sparse highlight codes before allocating their negatives", {
  f <- .cat_tb
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(codes))) stop("performed redundant work")
    base::"-"(x, ...)
  }), parent = environment(f))
  labels <- sprintf("key%05d", 1:3200)
  codes <- c(3000L, rep(1:120, 10L), 1L)
  d <- data.frame(group = structure(codes, levels = labels, class = "factor"))
  out <- f(d, highlight_pattern = "80$", theme = "none")[["_styles"]]
  expect_identical(out$rownum[!is.na(out$rownum)], grep("80$", labels[codes]))
})

test_that("Use row-aligned hits for unordered distinct sparse factors", {
  f <- .cat_tb
  environment(f) <- list2env(list("match" = function(x, ...) {
    if (identical(substitute(x), quote(codes))) stop("performed redundant work")
    base::"match"(x, ...)
  }), parent = environment(f))
  labels <- sprintf("key%05d", 1:3000)
  codes <- c(601:1200, 1:600)
  d <- data.frame(group = structure(codes, levels = labels, class = "factor"))
  out <- f(d, highlight_pattern = "40$", theme = "none")[["_styles"]]
  expect_identical(out$rownum[!is.na(out$rownum)], grep("40$", labels[codes]))
})

test_that("Avoid rebuilding the numeric field frame for all-numeric tables", {
  f <- .cat_tb
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(candidates)) && identical(substitute(i), quote(num_cols))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(a = 1:6, b = (1:6) / 5, c = 6:1)
  styles <- function(fn) fn(d, numeric_columns = names(d), theme = "none")[["_styles"]]
  expect_identical(styles(f), styles(.cat_tb))
})

test_that("Pass unscaled double values directly to ordinary table gradients", {
  f <- .cat_tb
  environment(f) <- list2env(list("/" = function(e1, e2) {
    if (identical(substitute(e1), quote(x)) && identical(substitute(e2), quote(magnitude))) stop("performed redundant work")
    base::"/"(e1, e2)
  }), parent = environment(f))
  d <- data.frame(score = c(-0.5, (1:40) / 10, NA_real_))
  styles <- function(fn) fn(d, numeric_columns = names(d), theme = "none")[["_styles"]]
  expect_identical(styles(f), styles(.cat_tb))
})

test_that("Check named console colours without gathering every non-hex entry", {
  f <- show_color
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(colours)) && identical(substitute(i), quote(non_hex))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  withr::local_options(cli.num_colors = 1L)
  x <- grDevices::colors()[1:140]
  expect_identical(capture.output(f(x)), capture.output(show_color(x)))
  expect_error(f(c("navy", "3", "blue")), "positions.*2")
})

test_that("Reuse ordered validation results for distinct colour diagnostics", {
  f <- show_color
  environment(f) <- list2env(list("match" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("performed redundant work")
    base::"match"(x, ...)
  }), parent = environment(f))
  x <- c(grDevices::colors()[1:300], "not-a-colour", "6")
  diagnostic <- function(fn) tryCatch(fn(x), error = conditionMessage)
  expect_match(diagnostic(f), "positions.*301.*302")
  expect_identical(diagnostic(f), diagnostic(show_color))
})

test_that("Keep opaque ANSI previews free of a second duplicate search", {
  f <- show_color
  environment(f) <- list2env(list("anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(preview))) stop("performed redundant work")
    base::"anyDuplicated"(x, ...)
  }), parent = environment(f))
  withr::local_options(cli.num_colors = 256L)
  x <- rep(c("navy", "blue", "#0000FF", "#00AF00"), 30L)
  expect_identical(capture.output(f(x)), capture.output(show_color(x)))
})

test_that("Reuse distinct hexadecimal swatches for the ANSI preview", {
  f <- show_color
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(hex)) && identical(substitute(i), quote(ids))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  withr::local_options(cli.num_colors = 256L)
  x <- c(ink = "#001122", faded = "#FF000080", paper = "white")
  for (reverse in c(TRUE, FALSE)) {
    expect_identical(capture.output(f(x, rev = reverse)),
                     capture.output(show_color(x, rev = reverse)))
  }
})

test_that("Expand a single repeated swatch without indexing every ANSI group", {
  f <- show_color
  environment(f) <- list2env(list("as.integer" = function(x, ...) {
    if (identical(substitute(x), quote(swatch_ids))) stop("performed redundant work")
    base::"as.integer"(x, ...)
  }), parent = environment(f))
  withr::local_options(cli.num_colors = 256L)
  x <- rep(c("navy", "#000080"), 600L)
  expect_identical(capture.output(f(x)), capture.output(show_color(x)))
})

test_that("Reuse sparse highlight missingness from the observed factor dictionary", {
  f <- .cat_tb
  environment(f) <- list2env(list("anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(codes))) stop("performed redundant work")
    base::"anyNA"(x, ...)
  }), parent = environment(f))
  labels <- sprintf("cat%04d", 1:3000)
  for (ids in list(rep(1:4, 300L), c(NA_integer_, rep(1:4, 300L)))) {
    d <- data.frame(x = structure(ids, levels = labels, class = "factor"))
    out <- f(d, highlight_pattern = "cat", theme = "none")[["_styles"]]
    expect_identical(out$rownum[!is.na(out$rownum)], which(!is.na(ids)))
  }
})

test_that("Defer table run support lookup until text repeats", {
  f <- .cat_tb
  environment(f) <- list2env(list("getNamespaceExports" = function(x, ...) {
    if (identical(substitute(x), quote("vctrs"))) stop("performed redundant work")
    base::"getNamespaceExports"(x, ...)
  }), parent = environment(f))
  d <- data.frame(key = sprintf("key%04d", 1:1152))
  styles <- function(fn) fn(d, highlight_pattern = "101$", theme = "none")[["_styles"]]
  expect_identical(styles(f), styles(.cat_tb))
})

test_that("Skip missing pair checks for complete table highlight probes", {
  f <- .cat_tb
  environment(f) <- list2env(list("is.na" = function(x, ...) {
    if (identical(substitute(x), quote(left))) stop("performed redundant work")
    base::"is.na"(x, ...)
  }), parent = environment(f))
  d <- data.frame(key = rep(c("sun", "moon", "earth"), each = 400L))
  styles <- function(fn) fn(d, highlight_pattern = "moon", theme = "none")[["_styles"]]
  expect_identical(styles(f), styles(.cat_tb))
})

test_that("Return tables immediately when no requested numeric fields exist", {
  f <- .cat_tb
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(df)) && identical(substitute(i), quote(fmt_cols))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(a = 1:4, b = letters[1:4])
  styles <- function(fn) fn(d, numeric_columns = "absent", theme = "none")[["_styles"]]
  expect_identical(styles(f), styles(.cat_tb))
})

test_that("Reuse complete table selections for numeric formatting", {
  f <- .cat_tb
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(df)) && identical(substitute(i), quote(fmt_cols))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(one = 1:8, two = (1:8) / 3)
  styles <- function(fn) fn(d, numeric_columns = names(d), theme = "none")[["_styles"]]
  expect_identical(styles(f), styles(.cat_tb))
})

test_that("Reuse complete domain checks in table gradients", {
  f <- .cat_tb
  environment(f) <- list2env(list("is.finite" = function(x, ...) {
    if (identical(substitute(x), quote(domain)) && { scans <<- scans + 1L; scans > 1L }) stop("performed redundant work")
    base::"is.finite"(x, ...)
  }), parent = environment(f))
  scans <- 0L
  d <- data.frame(score = (1:40) / 17)
  styles <- function(fn) fn(d, numeric_columns = names(d), theme = "none")[["_styles"]]
  expect_identical(styles(f), styles(.cat_tb))
})

test_that("Pass plain data frames directly into table preparation", {
  f <- .cat_tb
  environment(f) <- list2env(list("as.data.frame" = function(x, ...) {
    if (identical(substitute(x), quote(data))) stop("performed redundant work")
    base::"as.data.frame"(x, ...)
  }), parent = environment(f))
  d <- data.frame(id = 1:6, group = factor(letters[1:6]))
  styles <- function(fn) fn(d, highlight_pattern = "a", theme = "none")[["_styles"]]
  expect_identical(styles(f), styles(.cat_tb))
})

test_that("Inspect fully classed table columns without copying the frame", {
  f <- .cat_tb
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(df)) && identical(substitute(i), quote(classed))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(day = as.Date("2021-01-01") + 1:6, group = factor(letters[1:6]))
  styles <- function(fn) fn(d, highlight_pattern = "b", theme = "none")[["_styles"]]
  expect_identical(styles(f), styles(.cat_tb))
})

test_that("Check palette index and encoding failures without a combined mask", {
  f <- show_color
  environment(f) <- list2env(list("|" = function(e1, e2) {
    if (identical(substitute(e1), quote(numeric_index))) stop("performed redundant work")
    base::"|"(e1, e2)
  }), parent = environment(f))
  withr::local_options(cli.num_colors = 1L)
  x <- grDevices::colors()[1:150]
  expect_identical(capture.output(f(x)), capture.output(show_color(x)))
})

test_that("Delay mixed colour index allocation until a numeric entry is found", {
  f <- show_color
  environment(f) <- list2env(list("logical" = function(x, ...) {
    if (identical(substitute(x), quote(length(colours)))) stop("performed redundant work")
    base::"logical"(x, ...)
  }), parent = environment(f))
  withr::local_options(cli.num_colors = 1L)
  x <- c("#FFEEDD", "red", "#B00600AA", "grey70")
  expect_identical(capture.output(f(x)), capture.output(show_color(x)))
})

test_that("Escape only invalid colour entries with unsafe encoding", {
  f <- show_color
  environment(f) <- list2env(list("encodeString" = function(x, ...) {
    if (identical(substitute(x), quote(invalid_colors[escaped]))) stop("performed redundant work")
    base::"encodeString"(x, ...)
  }), parent = environment(f))
  x <- c(grDevices::colors()[1:300], "not-a-colour", "8")
  diagnostic <- function(fn) tryCatch(fn(x), error = conditionMessage)
  expect_match(diagnostic(f), "301.*302")
  expect_identical(diagnostic(f), diagnostic(show_color))
})

test_that("Share the white background contribution across translucent swatch channels", {
  f <- show_color
  environment(f) <- list2env(list("-" = function(e1, e2) {
    if (identical(substitute(e1), quote(1)) && identical(substitute(e2), quote(a)) && { blends <<- blends + 1L; blends > 1L }) stop("performed redundant work")
    base::"-"(e1, e2)
  }), parent = environment(f))
  blends <- 0L
  withr::local_options(cli.num_colors = 16777216L)
  x <- c("#12345688", "#ABCDEF11", "red", "#FAFAFA00")
  expect_identical(capture.output(f(x)), capture.output(show_color(x)))
})

test_that("Reuse failed console colour chunks during detailed diagnosis", {
  f <- show_color
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(to_check)) && identical(substitute(i), quote(at)) && { blocks <<- blocks + 1L; blocks > 2L }) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  blocks <- 0L
  x <- c(grDevices::colors()[1:300], "not-a-colour", "8")
  diagnostic <- function(fn) tryCatch(fn(x), error = conditionMessage)
  message <- diagnostic(f)
  expect_match(message, "301.*302")
  expect_identical(message, diagnostic(show_color))
})

test_that("Skip repeated selection of full numeric table columns", {
  f <- .cat_tb
  environment(f) <- list2env(list("intersect" = function(x, ...) {
    if (identical(substitute(x), quote(cols))) stop("performed redundant work")
    base::"intersect"(x, ...)
  }), parent = environment(f))
  d <- data.frame(a = c(1, 2, 3), b = 3:1)
  styles <- function(fn) fn(d, numeric_columns = names(d), theme = "none")[["_styles"]]
  expect_identical(styles(f), styles(.cat_tb))
})

test_that("Reuse complete numeric table headings without indexing", {
  f <- .cat_tb
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(names(candidates))) && !missing(i) && identical(substitute(i), quote(vapply(candidates, is.numeric, logical(1))))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(a = 1:6, b = (2:7) / 3)
  styles <- function(fn) fn(d, numeric_columns = names(d), theme = "none")[["_styles"]]
  expect_identical(styles(f), styles(.cat_tb))
})

test_that("Avoid collecting unlabelled table column names", {
  f <- .cat_tb
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(num_cols))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(a = 1:6, b = (2:7) / 3)
  styles <- function(fn) fn(d, numeric_columns = names(d), theme = "none")[["_styles"]]
  expect_identical(styles(f), styles(.cat_tb))
})

test_that("Use integer table extrema directly when missing values occur", {
  f <- .cat_tb
  environment(f) <- list2env(list("range" = function(x, ...) {
    if (identical(substitute(x), quote(v))) stop("performed redundant work")
    base::"range"(x, ...)
  }), parent = environment(f))
  d <- data.frame(a = c(NA_integer_, 1:3), b = rep(NA_integer_, 4))
  styles <- function(fn) fn(d, numeric_columns = names(d), theme = "none")[["_styles"]]
  expect_identical(styles(f), styles(.cat_tb))
})

test_that("Use whole column positions for fully classed tables", {
  f <- .cat_tb
  environment(f) <- list2env(list("which" = function(x, ...) {
    if (startsWith(deparse1(substitute(x)), "vapply(df,")) stop("performed redundant work")
    base::"which"(x, ...)
  }), parent = environment(f))
  d <- data.frame(day = as.Date("2020-01-01") + 1:5, g = factor(letters[1:5]))
  styles <- function(fn) fn(d, highlight_pattern = "b", theme = "none")[["_styles"]]
  expect_identical(styles(f), styles(.cat_tb))
})

test_that("Reuse the first translucent endpoint when measuring colour width", {
  f <- show_color
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(rgba[4L, ]))) stop("performed redundant work")
    base::"min"(x, ...)
  }), parent = environment(f))
  withr::local_options(cli.num_colors = 1L)
  x <- c("#12345680", "blue", "red")
  expect_identical(capture.output(f(x)), capture.output(show_color(x)))
})

test_that("Gather translucent alpha only for mixed console swatches", {
  f <- show_color
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(alpha)) && !missing(i) && identical(substitute(i), quote(translucent))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  withr::local_options(cli.num_colors = 16777216L)
  x <- c("#12345680", "#ABCDEF66", "#10101077")
  expect_identical(capture.output(f(x)), capture.output(show_color(x)))
})

test_that("Share a single foreground across uniform true colour previews", {
  f <- show_color
  environment(f) <- list2env(list("unique" = function(x, ...) {
    if (identical(substitute(x), quote(foreground_cols))) stop("performed redundant work")
    base::"unique"(x, ...)
  }), parent = environment(f))
  withr::local_options(cli.num_colors = 16777216L)
  x <- c("white", "ivory", "yellow")
  expect_identical(capture.output(f(x)), capture.output(show_color(x)))
})

test_that("Avoid copying console colour lines that already fit", {
  f <- show_color
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(styled)) && !missing(i) && identical(substitute(i), quote(first:last))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  withr::local_options(cli.num_colors = 1L)
  x <- c("red", "blue")
  expect_identical(capture.output(f(x)), capture.output(show_color(x)))
})

test_that("Keep the original hex labels for a single reversed colour", {
  f <- show_color
  environment(f) <- list2env(list("rev" = function(x, ...) {
    if (identical(substitute(x), quote(hex))) stop("performed redundant work")
    base::"rev"(x, ...)
  }), parent = environment(f))
  withr::local_options(cli.num_colors = 1L)
  x <- "tomato"
  expect_identical(capture.output(f(x, rev = TRUE)), capture.output(show_color(x, rev = TRUE)))
})
