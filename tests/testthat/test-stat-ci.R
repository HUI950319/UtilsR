test_that("default CI and SD formatting stays unchanged", {
  expect_identical(stat_ci(1.23, .95, 1.59), "1.23 (0.95\u20131.59)")
  expect_identical(stat_ci(1.23, .95, 1.59, bracket = "[", sep = " to "),
                   "1.23 [0.95 to 1.59]")
  expect_identical(stat_ci(1.23, .15), "1.2(0.1)")
  expect_identical(stat_ci("1.23 (0.95, 1.59)", sep = " to "),
                   "1.23 (0.95 to 1.59)")
  expect_identical(stat_ci(12, 10, 15, digits = 0), "12 (10\u201315)")
})

test_that("character intervals allow whitespace inside both bracket types", {
  x <- c(open = "1.00 ( 0.50, 1.50)", close = "1.00 (0.50, 1.50 )",
         square = "1.00 [ 0.50; 1.50 ]", multiline = "1.00 (\t0.50,\n1.50\r\n)")
  expected <- stats::setNames(rep("1.00 (0.50\u20131.50)", length(x)), names(x))
  expect_no_warning(actual <- stat_ci(x))
  expect_identical(actual, expected)
  expect_no_warning(actual <- stat_ci(x, bracket = "[", sep = " to "))
  expect_identical(actual, stats::setNames(rep("1.00 [0.50 to 1.50]", length(x)), names(x)))
})

test_that("surrounding NBSP is ignored when character intervals are reformatted", {
  x <- c(leading = "\u00a01.00 (0.50, 1.50)",
         trailing = "1.00 (0.50, 1.50)\u00a0",
         mixed = " \t\u00a01.00 (0.50, 1.50)\u00a0\n",
         stars = "\u00a01.00 (0.50, 1.50)\u00a0**\u00a0")
  expected <- stats::setNames(rep("1.00 (0.50\u20131.50)", length(x)), names(x))
  expect_no_warning(actual <- stat_ci(x))
  expect_identical(actual, expected)
  expect_no_warning(actual <- stat_ci(x, bracket = "[", sep = ", "))
  expect_identical(actual, stats::setNames(rep("1.00 [0.50, 1.50]", length(x)), names(x)))
})

test_that("Unicode bracket gaps preserve signs and detected scientific precision", {
  x <- c(comma = "\u20130.25\u00a0(\u00a0\u20130.40\u00a0,\u00a0\u20130.10\u00a0)\u00a0*\u00a0*",
         semicolon = "\u22120.25\uff08\u2003\u20140.40\u00a0;\u00a0\u20140.10\u2003\uff09",
         words = "2.5e-1\u00a0[\u202f1.0e-1\u00a0to\u20034.0e-1\u202f]")
  expected <- c(comma = "-0.25 [-0.40 to -0.10]",
                semicolon = "-0.25 [-0.40 to -0.10]",
                words = "0.25 [0.10 to 0.40]")
  expect_no_warning(actual <- stat_ci(x, bracket = "[", sep = " to "))
  expect_identical(actual, expected)
})

test_that("Unicode whitespace does not hide malformed strings or trailing text", {
  x <- c(brackets = "1.00 (\u00a00.50,\u00a01.50 ]",
         estimate = "1.\u00a000 (0.50, 1.50)",
         sign = "1.00 (-\u00a00.50, 1.50)",
         exponent = "1.00 (0.50e\u00a0-1, 1.50)")
  expect_warning(actual <- stat_ci(x), "4 elements could not")
  expect_identical(actual, x)
  expect_warning(actual <- stat_ci(
    "\u00a01.00 (\u00a00.50, 1.50\u00a0)\u00a0footnote\u00a0"),
    "1 element had trailing text")
  expect_identical(actual, "1.00 (0.50\u20131.50)")
})

test_that("whitespace preserves precision overrides and output separators", {
  x <- c(decimal = "1.230 (0.950, 1.590)",
         scientific = "-1.2e-3 (-1.7e-3, -0.7e-3)")
  spaced <- gsub("(", "(\u00a0", x, fixed = TRUE)
  spaced <- gsub(")", "\u00a0)", spaced, fixed = TRUE)
  spaced <- stats::setNames(paste0("\u00a0", spaced, "\u00a0"), names(x))
  for (digits in list(NULL, 0L, 4L)) {
    for (sep in c(", ", " to ")) {
      expected <- stat_ci(x, digits = digits, bracket = "[", sep = sep)
      expect_no_warning(actual <- stat_ci(
        spaced, digits = digits, bracket = "[", sep = sep))
      expect_identical(actual, expected)
    }
  }
})

test_that("digits is validated before coercion and formatting in every mode", {
  invalid <- list(-1, 1.9, NA_real_, Inf, numeric(), c(1, 2), "2", TRUE,
                  8191, .Machine$integer.max + 1, matrix(2),
                  as.difftime(2, units = "secs"))
  for (digits in invalid) {
    expect_error(stat_ci(1.23, .95, 1.59, digits = digits), "digits")
    expect_error(stat_ci(1.23, .15, digits = digits), "digits")
    expect_error(stat_ci("1.23 (0.95, 1.59)", digits = digits), "digits")
    expect_error(stat_ci(character(), digits = digits), "digits")
  }
  expect_identical(stat_ci(1.23, .95, 1.59, digits = 2L),
                   stat_ci(1.23, .95, 1.59, digits = 2))
})

test_that("large precision respects the formatted-number width limit", {
  expect_error(stat_ci(1e308, 0, Inf, digits = 8000), "digits.*8192")
  expect_error(stat_ci(0, 1e308, digits = 8000), "digits.*8192")
  expect_error(stat_ci("1e308 (0, 1e308)", digits = 8000), "digits.*8192")
  expect_no_error(stat_ci(1, 0, 2, digits = 8190))
  expect_no_error(stat_ci(1.23, .15, digits = 100))
})

test_that("numeric storage must represent ordinary one-dimensional values", {
  values <- list(structure(10, class = "integer64"), as.Date("2020-01-01"),
                 as.POSIXct("2020-01-01", tz = "UTC"),
                 as.difftime(10, units = "days"))
  for (x in values) {
    expect_error(stat_ci(x, 5, 20), "ordinary numeric")
    expect_error(stat_ci(10, x, 20), "ordinary numeric")
    expect_error(stat_ci(10, 5, x), "ordinary numeric")
    expect_error(stat_ci(10, x), "ordinary numeric")
  }
  for (x in list(matrix(1), array(1, c(1, 1, 1)))) {
    expect_error(stat_ci(x, 0, 2), "vector")
    expect_error(stat_ci(1, x, 2), "vector")
    expect_error(stat_ci(1, 0, x), "vector")
    expect_error(stat_ci(1, x), "vector")
  }
  expect_error(stat_ci(matrix("1.23 (0.95, 1.59)")), "vector")
  expect_identical(stat_ci(1.23, .95, 1.59), "1.23 (0.95\u20131.59)")
  expect_identical(stat_ci("1.23 (0.95, 1.59)", y = matrix(1), z = Sys.Date()),
                   "1.23 (0.95\u20131.59)")
})

test_that("empty inputs retain the character return type in every mode", {
  expect_identical(stat_ci(character()), character())
  expect_identical(stat_ci(character(), digits = 2L), character())
  expect_identical(stat_ci(numeric(), numeric(), numeric()), character())
  expect_identical(stat_ci(numeric(), numeric()), character())
  expect_error(stat_ci(character(), digits = -1), "digits")
})

test_that("discarded trailing text is reported once for the input vector", {
  x <- c("1.23 (0.95, 1.59), p=0.02", "1.23 (0.95, 1.59) footnote",
         "1.23 (0.95, 1.59)**", "1.23 (0.95, 1.59)")
  expect_warning(out <- stat_ci(x), "2 elements.*trailing text")
  expect_identical(out, rep("1.23 (0.95\u20131.59)", 4))
  expect_no_warning(stat_ci("1.23 (0.95, 1.59)** "))
  expect_no_warning(stat_ci("1.23 (0.95, 1.59)."))
})

test_that("missing numeric components produce genuine missing strings", {
  expect_identical(stat_ci(c(NA, 1, 1, NaN, 1), c(.1, NA, .5, 0, .5),
                           c(2, 1.5, NA, 1, 1.5)),
                   c(rep(NA_character_, 4), "1.00 (0.50\u20131.50)"))
  expect_identical(stat_ci(c(NA, 1, 1), c(.1, NA, .1)),
                   c(NA_character_, NA_character_, "1.0(0.1)"))
  expect_identical(stat_ci(NA, NA, NA), NA_character_)
  expect_identical(stat_ci(NA, NA), NA_character_)
  expect_error(stat_ci(TRUE, .1), "numeric")
  expect_identical(stat_ci(1, -Inf, Inf), "1.00 (-Inf\u2013Inf)")
})

test_that("serialized labelled missing codes retain their meaning", {
  x <- structure(c(1, 99, NA), na_values = 99,
                 class = c("haven_labelled_spss", "haven_labelled",
                           "vctrs_vctr", "double"))
  expect_identical(stat_ci(x, c(.5, 98, 0), c(1.5, 100, 1)),
                   c("1.00 (0.50\u20131.50)", NA_character_, NA_character_))
  expect_identical(stat_ci(c(1, 1, 1), x),
                   c("1.0(1.0)", NA_character_, NA_character_))
})

test_that("missing and whitespace-only strings pass through without warnings", {
  blanks <- c(NA_character_, "", " \t\n", "\u00a0\u2003")
  expect_no_warning(out <- stat_ci(blanks))
  expect_identical(out, blanks)
  expect_warning(out <- stat_ci(c(blanks, "Reference")), "1 element could not")
  expect_identical(out, c(blanks, "Reference"))
})

test_that("output names follow x in every formatting mode", {
  x <- c(first = 1.23, missing = NA_real_)
  expect_identical(stat_ci(x, c(.95, .5), c(1.59, 1.5)),
                   c(first = "1.23 (0.95\u20131.59)", missing = NA_character_))
  expect_identical(stat_ci(x, c(.15, .1)),
                   c(first = "1.2(0.1)", missing = NA_character_))
  expect_identical(stat_ci(c(first = "1.23 (0.95, 1.59)", missing = NA)),
                   c(first = "1.23 (0.95\u20131.59)", missing = NA_character_))
  expect_identical(stat_ci(c(missing = NA), NA), c(missing = NA_character_))
  empty <- stats::setNames(character(), character())
  expect_identical(stat_ci(empty), empty)
  expect_null(names(stat_ci(1.23, c(other = .95), 1.59)))
})

test_that("formatted zero loses its sign without changing other rounding", {
  expect_identical(stat_ci(-.0001, -.004, .004), "0.00 (0.00\u20130.00)")
  expect_identical(stat_ci(-.0001, -.0001, digits = 2), "0.00(0.00)")
  expect_identical(stat_ci("-0.0001 (-0.004, 0.004)", digits = 2),
                   "0.00 (0.00\u20130.00)")
  expect_identical(stat_ci(-.1, -.4, .4, digits = 0), "0 (0\u20130)")
  expect_identical(stat_ci(-.01, -.10, .20), "-0.01 (-0.10\u20130.20)")
  expect_identical(stat_ci(-.15, .15, digits = 1), sprintf("%.1f(%.1f)", -.15, .15))
  expect_warning(out <- stat_ci("Reference -0.00"), "could not be parsed")
  expect_identical(out, "Reference -0.00")
})

test_that("character vectors retain independently detected precision", {
  x <- c(integer = "12 (10, 15)", precise = "1.200 (0.950, 1.590)",
         scientific = "1.2e-3 (0.8e-3, 1.7e-3)", missing = NA_character_)
  expect_identical(stat_ci(x, bracket = "[", sep = " to "),
                   c(integer = "12 [10 to 15]", precise = "1.200 [0.950 to 1.590]",
                     scientific = "0.0012 [0.0008 to 0.0017]", missing = NA_character_))
})

test_that("repeated CI and SD formats avoid formatting every occurrence", {
  fn <- stat_ci
  e <- new.env(parent = environment(fn))
  formatted <- 0L
  e$sprintf <- function(fmt, ...) {
    formatted <<- formatted + max(c(length(fmt), lengths(list(...))))
    base::sprintf(fmt, ...)
  }
  environment(fn) <- e
  x <- c(-1e-9, (1:99) / 100)
  y <- x - .2
  z <- x + .2
  formatted <- 0L
  expect_identical(fn(rep(x, 100), rep(y, 100), rep(z, 100)), rep(stat_ci(x, y, z), 100))
  expect_lte(formatted, 2L * length(x))
  formatted <- 0L
  expect_identical(fn(rep(x, 100), rep(abs(y), 100)), rep(stat_ci(x, abs(y)), 100))
  expect_lte(formatted, 2L * length(x))
  text <- stat_ci(x, y, z)
  formatted <- 0L
  expect_identical(fn(rep(text, 100)), rep(stat_ci(text), 100))
  expect_lte(formatted, 2L * length(x))
})

test_that("CI formatting skips hashing large nearly unique inputs", {
  group_id <- vctrs::vec_group_id
  scans <- integer()
  testthat::local_mocked_bindings(vec_group_id = function(x) {
    scans <<- c(scans, nrow(x))
    group_id(x)
  }, .package = "vctrs")
  values <- seq_len(2000L)
  values[2L] <- values[1L]
  result <- stat_ci(values, values - 1L, values + 1L, digits = 0, sep = ", ")
  expect_identical(scans, 1024L)
  expect_identical(result, sprintf("%d (%d, %d)", values, values - 1L, values + 1L))

  scans <- integer()
  repeated <- rep(c(2, 5), 1000L)
  result <- stat_ci(repeated, repeated - 1, repeated + 1, digits = 0, sep = ", ")
  expect_identical(scans, c(1024L, 2000L))
  expect_identical(result, rep(c("2 (1, 3)", "5 (4, 6)"), 1000L))
})

test_that("numeric interval formatting retains complete input storage", {
  fn <- with_test_bindings(stat_ci, `[` = function(x, i, ...) {
    if (is.double(x) && length(x) == 400L && is.logical(i) && all(i))
      stop("copied complete numeric formatting inputs")
    base::`[`(x, i, ...)
  })
  x <- as.double(1:400)
  y <- x - .5
  z <- x + .5
  expect_identical(fn(x, y, z), stat_ci(x, y, z))
  expect_identical(fn(x, y), stat_ci(x, y))
  x[20L] <- NA
  expect_identical(fn(x, y, z), stat_ci(x, y, z))
})

test_that("mixed confidence interval text formats only parsed rows", {
  fn <- stat_ci
  env <- new.env(parent = environment(fn))
  env$sprintf <- function(fmt, ...) {
    if (startsWith(fmt, "%.*f") && length(list(...)[[1L]]) > 2L) stop("formatted unparsed rows")
    base::sprintf(fmt, ...)
  }
  environment(fn) <- env
  x <- c("1.20 (0.90, 1.50)", rep(NA_character_, 40), "2.00 [1.00; 3.00]", "")
  expect_identical(fn(x), stat_ci(x))
})

test_that("complete numeric confidence interval formatting avoids missing masks", {
  fn <- stat_ci
  env <- new.env(parent = environment(fn))
  env$is.na <- function(x) {
    if (is.double(x) && length(x) == 500L && !anyNA(x)) stop("built a full numeric missing mask")
    base::is.na(x)
  }
  environment(fn) <- env
  x <- stats::setNames(as.double(seq_len(500L)), seq_len(500L))
  expect_identical(fn(x, x - .5, x + .5), stat_ci(x, x - .5, x + .5))
  expect_identical(fn(x, x / 2), stat_ci(x, x / 2))
  expect_identical(fn(x[1:2], x[1:2] / 2, digits = 7900), stat_ci(x[1:2], x[1:2] / 2, digits = 7900))
})

test_that("interval formatting skips signed zero regex for positive values", {
  fn <- stat_ci
  env <- new.env(parent = environment(fn))
  env$gsub <- function(...) stop("scanned positive interval text for signed zeros")
  environment(fn) <- env
  x <- seq(1, 2, length.out = 200L)
  expect_identical(fn(x, x/2, x*2), stat_ci(x, x/2, x*2))
  expect_identical(stat_ci(-.001, -.002, .001, digits = 2), "0.00 (0.00\u20130.00)")
})

test_that("confidence interval string precision stays scalar when explicit", {
  x <- c(rep("0.3 (0.1,0.5)", 1400L), NA, "")
  expected <- stat_ci(x, digits = 3L)
  fn <- stat_ci
  env <- new.env(parent = environment(fn))
  env$rep.int <- function(x, times) {
    if (identical(x, 3L) && times > 1000L) stop("expanded scalar CI precision")
    base::rep.int(x, times)
  }
  environment(fn) <- env
  expect_identical(fn(x, digits = 3L), expected)
})

test_that("confidence interval signed-zero cleanup touches only affected labels", {
  x <- c(-.001, seq(-.99, -.2, length.out = 610L))
  y <- rep(.25, length(x))
  expected <- stat_ci(x, y, digits = 2L)
  fn <- stat_ci
  env <- new.env(parent = environment(fn))
  env$gsub <- function(pattern, replacement, x, ...) {
    if (startsWith(pattern, "-0") && length(x) > 5L) stop("rewrote unaffected interval labels")
    base::gsub(pattern, replacement, x, ...)
  }
  environment(fn) <- env
  expect_identical(fn(x, y, digits = 2L), expected)
})

test_that("complete high precision CI and SD inputs skip full vector slicing", {
  fn <- stat_ci
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, i, ...) {
    if (identical(substitute(i), quote(observed)) && is.logical(i) && all(i)) {
      stop("copied complete interval formatting values")
    }
    base::"["(x, i, ...)
  }
  environment(fn) <- env
  for (z in list(NULL, c(2, 3, 4))) {
    args <- list(x = stats::setNames(c(1, 2, 3), letters[1:3]),
                 y = c(.1, .2, .3), z = z, digits = 7882L)
    expect_identical(do.call(fn, args), do.call(stat_ci, args))
    args$x[[2L]] <- NA_real_
    expect_identical(do.call(fn, args), do.call(stat_ci, args))
  }
})

test_that("complete interval formatting avoids scanning an empty invalid subset", {
  x <- c(low = "-1.5 (-2.5, -0.5)", high = "2.3 [1.01 to 4.54]")
  fn <- with_test_bindings(stat_ci, .ci_unparsed_count = function(x) {
    if (!length(x)) stop("inspected an empty malformed interval subset")
    .ci_unparsed_count(x)
  })
  expect_identical(fn(x), stat_ci(x))
  expect_warning(out <- fn(c(x, "text", NA_character_, " ")), "1 element")
  expect_identical(unname(out[3:5]), c("text", NA_character_, " "))
})

test_that("character confidence intervals use scalar uniform precision", {
  x <- rep(c("0.10 (0.01, 0.20)", "0.12 (0.08, 0.27)"), 550L)
  expected <- stat_ci(x)
  f <- with_test_bindings(stat_ci, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(args)) && identical(substitute(i), quote(varying)) &&
        length(i) > 3L) stop("grouped a repeated CI precision column")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  expect_identical(f(x), expected)
})

test_that("confidence display precision needs no row-sized finite test", {
  x <- rep(c("2.50 (1.50, 3.50)", "0.2 (-0.3, 0.7)"), 60L)
  fn <- with_test_bindings(stat_ci, is.finite = function(x) {
    if (identical(substitute(x), quote(d)) && length(x) == 120L)
      stop("allocated a vector of interval digit flags")
    base::is.finite(x)
  })
  expect_identical(fn(x), stat_ci(x))
  expect_identical(fn(numeric(), numeric()), character())
})

test_that("confidence interval text skips a regular expression on unaffected values", {
  fn <- with_test_bindings(stat_ci, grepl = function(pattern, x, ...) {
    if (identical(substitute(pattern), quote(pattern)) && length(x) == 4L)
      stop("ran the signed-zero regular expression over every interval")
    base::grepl(pattern, x, ...)
  })
  out <- fn(c(5, -0.0001, -0.01, 0), rep(0.001, 4L), digits = 2)
  expect_identical(out, c("5.00(0.00)", "0.00(0.00)", "-0.01(0.00)", "0.00(0.00)"))
})

test_that("scalar high precision checks do not expand the digits vector", {
  fn <- with_test_bindings(stat_ci, rep_len = function(x, length.out) {
    if (identical(x, 7882L) && length.out == 6L)
      stop("expanded a scalar interval precision across the data")
    base::rep_len(x, length.out)
  })
  x <- seq_len(6L)
  expect_identical(fn(x, x + 1L, digits = 7882L), stat_ci(x, x + 1L, digits = 7882L))
  expect_error(fn(rep(-1e308, 6), x, digits = 7882L), "8192-byte")
})

test_that("all incomplete numeric intervals skip formatting work", {
  fn <- with_test_bindings(stat_ci, do.call = function(what, args, ...) {
    if (identical(what, sprintf)) stop("formatted zero complete interval rows")
    base::do.call(what, args, ...)
  })
  x <- c(a = NA_real_, b = 1, c = NA_real_)
  y <- c(4, NA, 3)
  expected <- stats::setNames(rep(NA_character_, 3), names(x))
  expect_identical(fn(x, y), expected)
  expect_identical(fn(x, y, rep(5, 3L)), expected)
})

test_that("numeric intervals mask only incomplete inputs", {
  x <- stats::setNames(as.double(1:5), letters[1:5])
  y <- c(.2, .4, NA_real_, NaN, .3)
  z <- as.double(3:7)
  fn <- with_test_bindings(stat_ci, is.na = function(value) {
    if (identical(value, x) || identical(value, z)) stop("masked a complete interval component")
    base::is.na(value)
  })
  expect_identical(fn(x, y, z), stat_ci(x, y, z))
  expect_identical(fn(x, y), stat_ci(x, y))
  expect_identical(fn(x, y, z)[3:4], stats::setNames(c(NA_character_, NA_character_), c("c", "d")))
})

test_that("one repeated interval uses its first formatting input directly", {
  fn <- with_test_bindings(stat_ci, "match" = function(x, table, ...) {
    if (identical(substitute(table), quote(ids)) && length(x) == 1L) stop("unexpected match in stat_ci")
    base::match(x, table, ...)
  })
  x <- setNames(rep(-0, 1400L), paste0("row", 1:1400))
  expect_identical(fn(x, rep(-1.2, length(x)), rep(.4, length(x)), sep = ", "),
                   setNames(rep("0.00 (-1.20, 0.40)", length(x)), names(x)))
  expect_identical(fn(x, rep(1, length(x)), digits = 1), setNames(rep("0.0(1.0)", length(x)), names(x)))
})

test_that("ordinary interval precisions reuse their checked upper bound", {
  fn <- with_test_bindings(stat_ci, ">" = function(e1, e2) {
    if (identical(substitute(e1), quote(d)) && length(e1) > 1L && e2 == 7881L) stop("unexpected > in stat_ci")
    base::">"(e1, e2)
  })
  x <- rep(c("0.1 (0, 2)", "0.025 (0, 1)"), 800L)
  expect_identical(fn(x, sep = ", "), rep(c("0.1 (0.0, 2.0)", "0.025 (0.000, 1.000)"), 800L))
  expect_error(fn(1e300, 0, 1, digits = 8190L), "8192-byte")
})

test_that("short interval inputs avoid duplicate grouping preparation", {
  fn <- with_test_bindings(stat_ci, "which" = function(x, ...) {
    if (identical(substitute(x), quote(lens == n))) stop("unexpected which in stat_ci")
    base::which(x, ...)
  })
  expect_identical(fn(c(1, 3), c(.5, .4)), c("1.0(0.5)", "3.0(0.4)"))
  expect_identical(fn(c("2.34 (1.2,3.6)", "0.07 [0.01,0.08]"), sep = ", "),
    c("2.34 (1.20, 3.60)", "0.07 (0.01, 0.08)"))
})

test_that("interval precision dictionaries take first group rows with bounded tracking", {
  fn <- with_test_bindings(stat_ci, "match" = function(x, table, ...) {
    if (identical(substitute(x), quote(seq_len(count))) && identical(substitute(table), quote(ids))) stop("unexpected match in stat_ci")
    base::match(x, table, ...)
  })
  keys <- c("1.1 (0.6, 1.6)", "8.00 (7.50, 8.50)", "2.123 (1.623, 2.623)")
  x <- rep(keys, 450L)
  expect_identical(fn(x), rep(stat_ci(keys), 450L))
})

test_that("formatted interval signs check only possible negative zeros", {
  fn <- with_test_bindings(stat_ci, "which" = function(x, ...) {
    if (identical(substitute(x), quote(grepl("-0", text, fixed = TRUE)))) stop("unexpected which in stat_ci")
    base::which(x, ...)
  })
  values <- c(-0.004, -0.05, -0, 3, NA_real_)
  got <- fn(values, rep(0.125, 5L), digits = 2L)
  expect_identical(got, stat_ci(values, rep(0.125, 5L), digits = 2L))
  expect_identical(got[c(1L, 3L)], rep("0.00(0.12)", 2L))
})

test_that("display-only interval formatting skips scale-inference units", {
  fn <- stat_ci
  env <- new.env(parent = environment(fn))
  env$.ci_extract <- function(x, ...) {
    out <- .ci_extract(x, ...)
    expect_null(out$unit)
    out
  }
  environment(fn) <- env
  x <- c(short = "0.20 (0.05, 0.35)", scientific = "1e-3 [0e-3; 2e-3]",
         absent = NA_character_, blank = "")
  for (value in list(x, rep(x, 375L), rep(x[1L], 1500L), rep(NA_character_, 1500L))) {
    expect_identical(fn(value, bracket = "[", sep = " to "),
                     stat_ci(value, bracket = "[", sep = " to "))
    expect_equal(dim(.ci_extract(value)$unit), c(length(value), 3L))
  }
})

test_that("canonical CI formatting never extracts the original separator style", {
  fn <- stat_ci
  env <- new.env(parent = environment(fn))
  env$.ci_extract <- function(x, ...) {
    out <- .ci_extract(x, ...)
    expect_null(out$sep)
    expect_null(out$open)
    expect_null(out$close)
    out
  }
  environment(fn) <- env
  x <- c(first = "2.0 [1; 3]", other = "3.0 (2\u00a0to 4)", blank = NA_character_)
  for (value in list(x, rep(x, 500L), rep(x[[1L]], 1500L), rep("", 1500L))) {
    expect_identical(fn(value, bracket = "(", sep = ", "),
                     stat_ci(value, bracket = "(", sep = ", "))
  }
  expect_warning(out <- fn(c(x, "2.0 [1; 3)")), "1 element")
  expect_identical(out[[4L]], "2.0 [1; 3)")
})

test_that("explicit CI display precision skips counting printed decimals", {
  fn <- stat_ci
  env <- new.env(parent = environment(fn))
  env$.ci_extract <- function(x, ...) {
    got <- .ci_extract(x, ...)
    expect_null(got$digits)
    expect_null(got$unit)
    got
  }
  environment(fn) <- env
  x <- rep(c("1.2e-2 (1.1e-2, 1.5e-2)", "4.000 [3.50, 4.50]", NA_character_), 400L)
  expect_identical(fn(x, digits = 3L), rep(c("0.012 (0.011\u20130.015)",
    "4.000 (3.500\u20134.500)", NA_character_), 400L))
})

test_that("Format a complete constant confidence interval only once", {
  n <- 1600L
  x <- setNames(rep.int(-0, n), paste0("r", seq_len(n)))
  lo <- rep.int(-1.25, n)
  hi <- rep.int(1.25, n)
  expected <- stat_ci(x, lo, hi, digits = 2L)
  local_mocked_bindings(vec_group_id = function(...) stop("grouped constant interval rows"),
                         .package = "vctrs")
  expect_identical(stat_ci(x, lo, hi, digits = 2L), expected)
  expect_identical(stat_ci(rep.int(2, n), rep.int(0.5, n)),
                   rep.int(stat_ci(2, 0.5), n))
})

test_that("Positive interval text skips negative-zero cleanup", {
  x <- seq_len(1400L) / 100
  fn <- with_test_bindings(stat_ci, grep = function(pattern, x, ...) {
    if (identical(pattern, "-0") && length(x) > 1024L) stop("scanned positive intervals for negative zero")
    base::grep(pattern, x, ...)
  })
  expect_identical(fn(x, x / 2, x + 1, sep = " to "), stat_ci(x, x / 2, x + 1, sep = " to "))
  expect_identical(fn(-0.0001, -0, 1, digits = 2L), stat_ci(0, 0, 1, digits = 2L))
})

test_that("Entirely missing CI components retain all output names", {
  n <- 1500L
  x <- stats::setNames(seq_len(n), paste0("r", seq_len(n)))
  absent <- rep(c(NA_real_, NaN), n / 2L)
  fn <- with_test_bindings(stat_ci, "is.na" = function(x) {
    if (identical(substitute(x), quote(incomplete_inputs[[1L]])) && length(x) == n)
      stop("allocated a row mask for wholly missing interval data")
    base::is.na(x)
  })
  expect_identical(fn(x, absent), stat_ci(x, absent))
  expect_identical(fn(x, x / 3, absent), stats::setNames(rep.int(NA_character_, n), names(x)))
  absent[7L] <- Inf
  expect_true(!is.na(stat_ci(x, absent)[7L]))
})

test_that("An ordered CI column already identifies every formatting row", {
  x <- stats::setNames(seq(-1.25, 6, length.out = 1200L), paste0("row", seq_len(1200L)))
  run <- function() stat_ci(x, x - 0.125, rep.int(10, length(x)), digits = 6, sep = ", ")
  expected <- run()
  original <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && nrow(x) == 1024L) stop("sampled already distinct CI formatting rows")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), expected)
  expect_identical(names(run()), names(x))
})

test_that("Repeated interval rows do not include constant fields in their dictionary", {
  n <- 1420L
  values <- rep(c(2, 4, 6, 8), length.out = n)
  run <- function() stat_ci(values, rep.int(1.125, n), rep.int(9, n), digits = 3L)
  expected <- run()
  original <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && nrow(x) >= 1024L && ncol(x) > 1L)
      stop("hashed constant interval fields")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), expected)
})

test_that("A descending distinct estimate identifies each confidence interval by itself", {
  e <- seq.int(1490L, 1L)
  low <- rep.int(0, length(e))
  high <- rep.int(1600, length(e))
  expected <- stat_ci(e, low, high, digits = 0L, sep = ", ")
  local_mocked_bindings(vec_group_id = function(...) stop("sampled distinct descending interval rows"),
                        .package = "vctrs")
  expect_identical(stat_ci(e, low, high, digits = 0L, sep = ", "), expected)
})

test_that("Large wholly negative intervals keep their exact text without a zero scan", {
  x <- seq(-12, -2, length.out = 1530L)
  f <- with_test_bindings(stat_ci, grep = function(pattern, x, ...) {
    if (identical(pattern, "-0") && length(x) == 1530L)
      stop("scanned a wholly negative interval for signed zero")
    base::grep(pattern, x, ...)
  })
  expect_identical(f(x, x - .1, x + .1), stat_ci(x, x - .1, x + .1))
  expect_identical(f(-1e-8, -.001, .001), stat_ci(-1e-8, -.001, .001))
})

test_that("Shared confidence interval separator spacing is normalized consistently", {
  n <- 1480L
  i <- seq_len(n)
  x <- sprintf("%d (%d   ,  %d)", i, i - 1L, i + 1L)
  f <- with_test_bindings(.ci_extract, gsub = function(pattern, replacement, x, ...) {
    if (identical(substitute(x), quote(raw_separator[other])) && length(x) >= 1024L)
      stop("normalized every copy of a confidence interval separator")
    base::gsub(pattern, replacement, x, ...)
  })
  expected <- .ci_extract(x)
  expect_identical(f(x), expected)
  expect_identical(expected$sep, rep(", ", n))
})

test_that("One varying confidence interval field needs no grouping frame", {
  x <- rep(c(-1.25, -.0001, 0, 2.75), 490L)
  y <- rep.int(-3.5, length(x))
  z <- rep.int(5.5, length(x))
  expected <- stat_ci(x, y, z, digits = 2L)
  ids <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && ncol(x) == 1L) stop("built a one-field confidence interval grouping frame")
    ids(x, ...)
  }, .package = "vctrs")
  expect_identical(stat_ci(x, y, z, digits = 2L), expected)
})

test_that("Consecutive confidence interval rows format once per run", {
  centres <- rep(c(0, 4, -.01, 4), c(507L, 690L, 485L, 401L))
  scales <- rep(c(.9, .3, 2, .3), c(507L, 690L, 485L, 401L))
  x <- setNames(centres, paste0("j", seq_along(centres)))
  draw <- function() stat_ci(x, centres - scales, centres + scales,
                            digits = 1L, bracket = "[", sep = ", ")
  expected <- draw()
  group <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && nrow(x) == length(centres))
      stop("hashed the consecutive confidence intervals")
    group(x, ...)
  }, .package = "vctrs")
  expect_identical(draw(), expected)
})

test_that("Complex interval components fail before numeric formatting", {
  expect_error(stat_ci(1 + 2i, 0), "x.*must contain real numeric values")
  expect_error(stat_ci(1, 2 + 2i), "y.*must contain real numeric values")
  expect_error(stat_ci(1, 0, 2 + 2i), "z.*must contain real numeric values")
})

test_that("Repeated interval inputs share their missingness mask", {
  a <- rep(c(1.25, NA_real_, 2.5, 4), 600L)
  b <- a + 1
  f <- with_test_bindings(stat_ci, is.na = function(x) {
    if (identical(substitute(x), quote(values)) && rlang::is_reference(x, a))
      stop("masked the same CI vector again")
    base::is.na(x)
  })
  expect_identical(f(a, a, b), stat_ci(a, a, b))
})

test_that("Repeated interval value references use one formatter key", {
  x <- rep(c(3.125, -2.5, 0), 500L)
  ref <- stat_ci(x, x, x)
  original <- vctrs::new_data_frame
  local_mocked_bindings(new_data_frame = function(x, ...) {
    if (identical(names(x), c("v1", "v2", "v3"))) stop("grouped three copies of one confidence vector")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(stat_ci(x, x, x), ref)
})

test_that("Large missing logical intervals avoid a coercion mask", {
  missing <- rep(NA, 1300L)
  labels <- paste0("patient", seq_along(missing))
  values <- stats::setNames(rep(.5, length(missing)), labels)
  f <- with_test_bindings(stat_ci, is.na = function(x) {
    if (is.logical(x) && length(x) == 1300L && all(base::is.na(x)))
      stop("allocated a logical coercion mask")
    base::is.na(x)
  })
  expect_identical(f(values, missing, values), stats::setNames(rep(NA_character_, 1300L), labels))
  expect_error(f(values, replace(missing, 3L, TRUE), values), "All inputs must be numeric")
})

test_that("Aliased interval columns are checked for completeness once", {
  x <- seq_len(1600L) / 77
  x[777L] <- NA_real_
  reference <- stat_ci(x, x, x)
  f <- stat_ci
  calls <- 0L
  environment(f) <- list2env(list(anyNA = function(x, ...) {
    if (length(x) == 1600L && is.double(x)) {
      calls <<- calls + 1L
      if (calls > 1L) stop("repeated a missingness check on aliased CI columns")
    }
    base::anyNA(x, ...)
  }), parent = environment(f))
  expect_identical(f(x, x, x), reference)
  expect_identical(calls, 1L)
})

test_that("Equal confidence limits use one missingness mask even when estimates differ", {
  n <- 1350L
  limits <- rep(c(0.1, .6, .8, NA_real_, .2), length.out = n)
  estimates <- rep(c(.5, .2, NA_real_), n / 3L)
  f <- stat_ci
  scanned <- 0L
  environment(f) <- list2env(list(is.na = function(x) {
    if (rlang::is_reference(x, limits)) {
      scanned <<- scanned + 1L
      if (scanned > 1L) stop("built the same confidence limit missingness mask twice")
    }
    base::is.na(x)
  }), parent = environment(f))
  expect_identical(f(estimates, limits, limits), stat_ci(estimates, limits, limits))
  expect_identical(scanned, 1L)
})

test_that("Nonnegative integer intervals skip signed zero cleanup", {
  x <- seq.int(0L, 1400L)
  fn <- with_test_bindings(stat_ci, grep = function(pattern, x, ...) {
    if (identical(pattern, "-0") && length(x) > 1024L)
      stop("scanned integer intervals for signed zero")
    base::grep(pattern, x, ...)
  })
  expect_identical(fn(x, x, x + 1L), sprintf("%.2f (%.2f\u2013%.2f)", x, x, x + 1L))
  expect_identical(stat_ci(-0.0001, -0, 1), stat_ci(0, 0, 1))
})

test_that("A distinct interval field ends the row uniqueness scan", {
  n <- 1460L
  estimate <- seq_len(n)
  lower <- rep(c(-2, -1), length.out = n)
  upper <- rep(c(1500, 1501), length.out = n)
  f <- with_test_bindings(stat_ci, is.unsorted = function(x, ...) {
    if (identical(x, lower) || identical(x, upper))
      stop("checked another interval field after finding unique rows")
    base::is.unsorted(x, ...)
  })
  expect_identical(f(estimate, lower, upper), stat_ci(estimate, lower, upper))
})

test_that("Distinct interval values probe descending order before negation", {

  n <- 1500L
  x <- c(n, seq_len(n - 2L), 0L)
  f <- with_test_bindings(stat_ci, as.double = function(x, ...) {
    if (identical(substitute(x), quote(x)) && length(x) == n &&
        any(vapply(sys.calls(), function(cl) identical(cl[[1L]], quote(.format_values)), logical(1L))))
      stop("negated all interval values before probing their order")
    base::as.double(x, ...)
  })
  expect_identical(f(x, x - 1L, x + 1L, digits = 2L), stat_ci(x, x - 1L, x + 1L, digits = 2L))

})

test_that("Wide interval precision validates shared numeric inputs once", {
  v <- c(1, 8, 10)
  f <- stat_ci
  scans <- 0L
  environment(f) <- list2env(list(trunc = function(x, ...) {
    if (identical(substitute(x), quote(values[at]))) {
      scans <<- scans + 1L
      if (scans > 1L) stop("performed redundant work")
    }
    base::trunc(x, ...)
  }), parent = environment(f))
  expect_identical(f(v, v, v, digits = 7882L), stat_ci(v, v, v, digits = 7882L))
  expect_identical(scans, 1L)
})

test_that("Aliased incomplete interval columns reuse the selected numeric values", {
  x <- rep(seq_len(650L) / 5, 2L)
  x[35L] <- NA_real_
  mixed <- FALSE
  f <- with_test_bindings(stat_ci, "[" = function(v, i, ...) {
    if (identical(substitute(i), quote(observed)) && is.numeric(v) &&
        length(v) == length(x) &&
        (identical(substitute(v), quote(z)) ||
         identical(substitute(v), quote(y)) && rlang::is_reference(v, x) && !mixed)) stop("performed redundant work")
    base::"["(v, i, ...)
  })
  expect_identical(f(x, x), stat_ci(x, x))
  expect_identical(f(x, x, x), stat_ci(x, x, x))
  mixed <- TRUE
  expect_identical(f(x + 1, x, x), stat_ci(x + 1, x, x))
})

test_that("Fixed high precision checks only native interval extrema", {
  f <- with_test_bindings(stat_ci, "trunc" = function(x, ...) {
    if (identical(substitute(x), quote(values[at])) && length(x) >= 128L) stop("performed redundant work")
    base::"trunc"(x, ...)
  })
  x <- seq(-512, 500, length.out = 128L)
  run <- function(fn) fn(x, x - 1, x + 1, digits = 7882L)
  expect_identical(run(f), run(stat_ci))
  expect_error(f(x, x - 1, x + 1, digits = 8190L), "8192-byte")
  zeros <- rep.int(0, 128L)
  zeros[[64L]] <- -0
  expect_error(stat_ci(zeros, zeros, zeros, digits = 8190L), "8192-byte")
})

test_that("Retain integer storage for descending confidence fields", {
  f <- with_test_bindings(stat_ci, "as.double" = function(x, ...) {
    if (is.integer(x) && length(x) == 1400L) stop("performed redundant work")
    base::"as.double"(x, ...)
  })
  x <- 1400:1
  expect_identical(f(x, x - 1L, x + 1L), stat_ci(x, x - 1L, x + 1L))
})

test_that("Reuse the validated precision range when formatting interval strings", {
  f <- with_test_bindings(stat_ci, "max" = function(x, ...) {
    if (identical(substitute(x), quote(d))) stop("performed redundant work")
    base::"max"(x, ...)
  })
  x <- c("1.2 (1.0, 1.4)", "0.4 (0.3, 0.5)")
  expect_identical(f(x, sep = ", "), x)
  expect_identical(f(c(x, "1 (0, 2)")), stat_ci(c(x, "1 (0, 2)")))
})

test_that("Avoid slicing all invalid interval labels just to count warnings", {
  f <- with_test_bindings(stat_ci, "[" = function(x, i, ...) {
    if (identical(substitute(i), quote(!valid)) && length(x) == 1536L) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- rep(c(NA_character_, ""), 768L)
  expect_identical(f(x), x)
})

test_that("Normalize complete negative zero interval batches in place", {
  f <- with_test_bindings(stat_ci, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(text)) && identical(substitute(i), quote(hit))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- c(-0.01, -0.02, -0.03)
  expect_identical(f(x, c(1, 2, 3)), c("0.0(1.0)", "0.0(2.0)", "0.0(3.0)"))
})

test_that("Keep constant confidence fields scalar during dictionary formatting", {
  f <- with_test_bindings(stat_ci, "sprintf" = function(fmt, ...) {
    if (length(list(...)) == 3L && length(list(...)[[2L]]) > 1L) stop("performed redundant work")
    base::"sprintf"(fmt, ...)
  })
  x <- rep(c(1, 2, 3), 450L)
  expect_identical(f(x, rep(0, length(x)), x + 1),
                   stat_ci(x, rep(0, length(x)), x + 1))
})

test_that("Clean rounded negative zero without reindexing full candidate columns", {
  f <- with_test_bindings(stat_ci, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(hit))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- c(-0.003, -0.22, -0.001)
  expect_identical(f(x, abs(x), digits = 2), c("0.00(0.00)", "-0.22(0.22)", "0.00(0.00)"))
})

test_that("Reuse a single interval field for adjacent run detection", {
  f <- with_test_bindings(stat_ci, "Reduce" = function(f, x, ...) {
    if (length(x) == 1L) stop("performed redundant work")
    base::"Reduce"(f, x, ...)
  })
  x <- rep(1:3, each = 600L)
  expect_identical(f(x, x), rep(stat_ci(1:3, 1:3), each = 600L))
})

test_that("Keep distinct confidence inputs together for missingness checks", {
  f <- with_test_bindings(stat_ci, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(inputs)) && identical(substitute(i), quote(keep))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- rep(c(1.52, 5.31, 8.13), 450L)
  expect_identical(f(x, x - 0.25, x + 0.6), stat_ci(x, x - 0.25, x + 0.6))
})

test_that("Use all incomplete interval fields directly", {
  f <- with_test_bindings(stat_ci, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(inputs)) && identical(substitute(i), quote(incomplete))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- c(NA, 2, 3, 4, NA_real_)
  expect_identical(f(x, c(1, NA, 2, 0, 1), c(2, 4, 4, NA, 3)), stat_ci(x, c(1, NA, 2, 0, 1), c(2, 4, 4, NA, 3)))
})

test_that("Normalize rounded zero directly on fully matched candidate subsets", {
  f <- with_test_bindings(stat_ci, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(hit)) && identical(substitute(i), quote(matches))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- c(-0.0001, 1.25, -0.004, 2, 3)
  expect_identical(f(x, x + 1, digits = 2L), stat_ci(x, x + 1, digits = 2L))
})

test_that("Reuse all interval argument fields for constant detection", {
  f <- with_test_bindings(stat_ci, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(args)) && identical(substitute(i), quote(varying))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- rep.int(1.5, 2000L)
  expect_identical(f(x, x - 1, x + 1), stat_ci(x, x - 1, x + 1))
})

test_that("Share nonconstant interval positions between uniqueness and grouping", {
  f <- with_test_bindings(stat_ci, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(varying)) && identical(substitute(i), quote(!constant)) && { reads <<- reads + 1L; reads > 1L }) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  reads <- 0L
  x <- rep(c(1.52, 5.31, 8.13), 450L)
  expect_identical(f(x, rep(0, length(x)), x + 0.9), stat_ci(x, rep(0, length(x)), x + 0.9))
})

test_that("Keep independent confidence grouping fields in place", {
  f <- with_test_bindings(stat_ci, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(key_args)) && identical(substitute(i), quote(keep))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- rep(c(1.52, 5.31, 8.13), 450L)
  expect_identical(f(x, x + 1), stat_ci(x, x + 1))
})

test_that("Collect representative numeric intervals from cumulative run lengths", {
  f <- with_test_bindings(stat_ci, "-" = function(e1, e2) {
    if (identical(substitute(e1), quote(cumsum(sizes)))) stop("performed redundant work")
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  })
  x <- rep(c(2.01, 5.02, 7.03), each = 900L)
  expect_identical(f(x, x - 0.2, x + 0.4), stat_ci(x, x - 0.2, x + 0.4))
})

test_that("Reject populated logical CI inputs before counting every missing entry", {
  f <- with_test_bindings(stat_ci, ".count_missing_values" = function(x, ...) {
    if (identical(substitute(x), quote(value))) stop("performed redundant work")
    .count_missing_values(x, ...)
  })
  x <- rep(c(TRUE, FALSE), 900L)
  expect_error(f(x, seq_along(x)), "numeric")
  expect_error(f(rev(x), seq_along(x)), "numeric")
})

test_that("Avoid repeated precision bounds for a single interval digit count", {
  f <- with_test_bindings(stat_ci, "min" = function(x, ...) {
    if (identical(substitute(x), quote(d))) stop("performed redundant work")
    base::"min"(x, ...)
  })
  x <- c(1.345, 0.222, -1.253)
  expect_identical(f(x, x + 0.12, digits = 3L), stat_ci(x, x + 0.12, digits = 3L))
})

test_that("Skip CI hit remapping when no negative zero rounded away", {
  f <- with_test_bindings(stat_ci, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(hit)) && !missing(i) && identical(substitute(i), quote(matches))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  x <- c(-0.2, 1.5, -0.5)
  expect_identical(f(x, x), stat_ci(x, x))
})

test_that("Reuse all changing interval fields in the ordering probe", {
  f <- with_test_bindings(stat_ci, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(args)) && !missing(i) && identical(substitute(i), quote(changing))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  x <- rep(1:4, 512)
  expect_identical(f(x, rev(x)), stat_ci(x, rev(x)))
})

test_that("Avoid materializing the complement of a fully missing CI mask", {
  f <- with_test_bindings(stat_ci, "!" = function(x) {
    if (identical(substitute(x), quote(missing))) stop("performed redundant work")
    base::"!"(x)
  })
  x <- c(1, NA_real_, NA_real_, 2)
  y <- c(NA_real_, 1, 2, NA_real_)
  expect_identical(f(x, y), rep(NA_character_, 4))
})

test_that("Reuse valid row positions for partially parsed confidence labels", {
  f <- with_test_bindings(stat_ci, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(est)) && !missing(i) && identical(substitute(i), quote(valid)) && is.logical(i)) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  x <- rep(c("2 (1, 3)", NA_character_, NA_character_), 512)
  expect_identical(f(x), stat_ci(x))
})

test_that("Index measured CI triples once before formatting incomplete rows", {
  f <- with_test_bindings(stat_ci, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(x)) && !missing(i) && identical(substitute(i), quote(observed)) && is.logical(i)) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  x <- rep(c(3, NA_real_, 5), 512)
  expect_identical(f(x, x - 1, x + 1), stat_ci(x, x - 1, x + 1))
})

test_that("Share selected CI positions across centre and spread", {
  f <- with_test_bindings(stat_ci, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(x)) && !missing(i) && identical(substitute(i), quote(observed)) && is.logical(i)) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  x <- rep(c(3, NA_real_, NA_real_), 512)
  expect_identical(f(x, x + 1), stat_ci(x, x + 1))
})

test_that("Reuse candidate positions across multi-field CI run probes", {
  f <- with_test_bindings(stat_ci, "+" = function(e1, e2) {
    if (identical(substitute(e1), quote(adjacent)) && { probes <<- probes + 1L; probes > 1L }) stop("performed redundant work")
    if (missing(e2)) base::"+"(e1) else base::"+"(e1, e2)
  })
  probes <- 0L
  x <- rep(1:5, each = 300)
  expect_identical(f(x, x + 1), stat_ci(x, x + 1))
})

test_that("Reuse prepared confidence fields as complete grouping keys", {
  f <- with_test_bindings(stat_ci, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(args)) && !missing(i) && identical(substitute(i), quote(varying))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  x <- rep(c(1:800, 0), 2)
  expect_identical(f(x, x + 1), stat_ci(x, x + 1))
})

test_that("Compare the first confidence field directly when dropping shared inputs", {
  f <- with_test_bindings(stat_ci, "vapply" = function(x, ...) {
    if (identical(substitute(x), quote(inputs[seq_len(i - 1L)])) && length(x) == 1L) stop("redundant vapply call")
    base::`vapply`(x, ...)
  })
  x <- rep(c(1, 2, 3), 800L)
  expect_identical(f(x, x), rep(c("1.0(1.0)", "2.0(2.0)", "3.0(3.0)"), 800L))
})

test_that("Avoid building an incomplete field mask for one shared numeric interval", {
  f <- with_test_bindings(stat_ci, "vapply" = function(x, ...) {
    if (identical(substitute(x), quote(inputs)) && length(x) == 1L) stop("redundant vapply call")
    base::`vapply`(x, ...)
  })
  x <- rep(c(1, 2, 3), 800L)
  expect_identical(f(x, x), rep(c("1.0(1.0)", "2.0(2.0)", "3.0(3.0)"), 800L))
})

test_that("Recognize fully missing integer confidence fields from one bound", {
  f <- with_test_bindings(stat_ci, "max" = function(x, ...) {
    if (identical(substitute(x), quote(-Inf))) stop("redundant max call")
    base::`max`(x, ...)
  })
  x <- rep(NA_integer_, 2500L)
  expect_identical(f(x, 1:2500), rep(NA_character_, 2500L))
})

test_that("Skip the remaining missingness loop for a lone incomplete interval column", {
  f <- with_test_bindings(stat_ci, "seq_along" = function(x, ...) {
    if (identical(substitute(x), quote(incomplete_inputs))) stop("redundant seq_along call")
    base::`seq_along`(x, ...)
  })
  x <- rep(c(1, 2, 3, NA_real_), 800L)
  expect_identical(f(x, x, x, sep = ", "), rep(c("1.00 (1.00, 1.00)", "2.00 (2.00, 2.00)", "3.00 (3.00, 3.00)", NA), 800L))
})

test_that("Check numeric interval edges before scanning the whole missing mask", {
  f <- with_test_bindings(stat_ci, "all" = function(x, ...) {
    if (identical(substitute(x), quote(missing))) stop("redundant all call")
    base::`all`(x, ...)
  })
  x <- rep(c(1, 2, 3, NA_real_), 800L)
  expect_identical(f(x, x, x, sep = ", "), rep(c("1.00 (1.00, 1.00)", "2.00 (2.00, 2.00)", "3.00 (3.00, 3.00)", NA), 800L))
})

test_that("Collapse fully constant interval fields without selecting every argument", {
  f <- with_test_bindings(stat_ci, "lapply" = function(x, ...) {
    if (identical(substitute(x), quote(fields)) && identical(list(...)[[1L]], `[`)) stop("redundant lapply call")
    base::`lapply`(x, ...)
  })
  x <- rep(1.1, 1800L)
  expect_identical(f(x, x, x, sep = " to "), rep("1.10 (1.10 to 1.10)", 1800L))
})

test_that("Reject a constant interval column as soon as a smaller value is found", {
  f <- with_test_bindings(stat_ci, "max" = function(x, ...) {
    if (identical(substitute(x), quote(x)) && length(x) == 2400L) stop("redundant max call")
    base::`max`(x, ...)
  })
  x <- rep(c(3, 2, 3), 800L)
  expect_identical(f(x, x), rep(c("3.0(3.0)", "2.0(2.0)", "3.0(3.0)"), 800L))
})

test_that("Use interval endpoints to exclude a strictly increasing field", {
  f <- with_test_bindings(stat_ci, "is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  })
  x <- 2000:1
  expect_identical(f(x, x), sprintf("%.1f(%.1f)", x, x))
})

test_that("Compare interval dictionary keys directly for a two-field display", {
  f <- with_test_bindings(stat_ci, "vapply" = function(x, ...) {
    if (identical(substitute(x), quote(key_args[seq_len(i - 1L)]))) stop("redundant vapply call")
    base::`vapply`(x, ...)
  })
  x <- rep(c(1, 2, 3), 800L)
  expect_identical(f(x, x), rep(c("1.0(1.0)", "2.0(2.0)", "3.0(3.0)"), 800L))
})

test_that("Reuse probed interval fields after extracting constant arguments", {
  f <- with_test_bindings(stat_ci, "[" = function(x, i, ...) {
    if (!exists("first", envir = parent.frame(), inherits = FALSE) &&
        length(x) == 2L && length(x[[2L]]) == 1L &&
        identical(substitute(x), quote(args)) && identical(substitute(i), quote(varying))) stop("redundant [ call")
    base::`[`(x, i, ...)
  })
  x <- rep(c(1, 2, 3), 800L)
  expect_identical(f(x, rep(0, 2400L)), sprintf("%.1f(0.0)", x))
})

test_that("Reuse changing interval positions when choosing dictionary fields", {
  f <- with_test_bindings(stat_ci, "any" = function(x, ...) {
    if (identical(substitute(x), quote(constant)) && exists("probes", envir = parent.frame(), inherits = FALSE)) stop("redundant any call")
    base::`any`(x, ...)
  })
  x <- rep(1:3, 600L)
  expect_identical(f(x, rep(0, length(x))), sprintf("%.1f(0.0)", x))
})

test_that("Skip reselecting every field for consecutive interval rows", {
  f <- with_test_bindings(stat_ci, "lapply" = function(x, ...) {
    if (identical(substitute(x), quote(args[varying]))) stop("redundant lapply call")
    base::`lapply`(x, ...)
  })
  x <- rep(1:10, each = 400L)
  expect_identical(f(x, x), sprintf("%.1f(%.1f)", x, x))
})

test_that("Remove rounded negative zeros on wholly matched candidates in one pass", {
  f <- with_test_bindings(stat_ci, "gsub" = function(x, replacement, subject, ...) {
    if (identical(substitute(subject), quote(text))) stop("redundant gsub call")
    base::`gsub`(x, replacement, subject, ...)
  })
  x <- c(-0.001, -0.002)
  expect_identical(f(x, x), rep("0.0(0.0)", 2L))
})

test_that("Exclude negative zero directly for complete integer interval fields", {
  f <- with_test_bindings(stat_ci, "min" = function(x, ...) {
    if (identical(substitute(x), quote(x)) && length(x) == 2000L) stop("redundant min call")
    base::`min`(x, ...)
  })
  x <- -1000:999
  expect_identical(f(x, x), sprintf("%.1f(%.1f)", x, x))
})

test_that("Skip the upper sign scan when an interval field starts above zero", {
  f <- with_test_bindings(stat_ci, "max" = function(x, ...) {
    if (identical(substitute(x), quote(x)) && length(x) == 2000L) stop("redundant max call")
    base::`max`(x, ...)
  })
  x <- seq(1000, -999, length.out = 2000L)
  expect_identical(f(x, x), sprintf("%.1f(%.1f)", x, x))
})

test_that("Return fully unparsed interval labels before constructing a format", {
  f <- with_test_bindings(stat_ci, "names<-" = function(x, ...) {
    if (identical(x, c(a = NA_character_, b = "", c = "   "))) stop("redundant names<- call")
    base::`names<-`(x, ...)
  })
  x <- c(a = NA_character_, b = "", c = "   ")
  expect_identical(f(x), x)
})

test_that("Gather repeated interval representatives directly from all numeric fields", {
  f <- with_test_bindings(stat_ci, "lapply" = function(x, ...) {
    if (identical(substitute(x), quote(args[varying]))) stop("redundant lapply call")
    base::`lapply`(x, ...)
  })
  x <- rep(c(1, 2, 3), 800L)
  expect_identical(f(x, x), rep(c("1.0(1.0)", "2.0(2.0)", "3.0(3.0)"), 800L))
})

test_that("Format small confidence intervals without constructing a dynamic call", {
  f <- with_test_bindings(stat_ci, "do.call" = function(x, ...) {
    if (identical(x, sprintf)) stop("unnecessary do.call work")
    base::`do.call`(x, ...)
  })
  x <- c(a = 1.125, b = NA_real_, c = 2)
  expect_identical(f(x, x - .25, x + .25, sep = ", "), c(a = "1.12 (0.88, 1.38)", b = NA, c = "2.00 (1.75, 2.25)"))
  expect_identical(f(1.25, .25), "1.2(0.2)")
})

test_that("Reuse the requested precision for scalar interval width checks", {
  f <- with_test_bindings(stat_ci, "max" = function(x, ...) {
    if (identical(substitute(x), quote(-Inf)) && identical(..1, 3L)) stop("unnecessary max work")
    base::`max`(x, ...)
  })
  expect_identical(f(2, 1, 3, digits = 3, sep = " to "), "2.000 (1.000 to 3.000)")
  expect_identical(f(4, 2, digits = 3), "4.000(2.000)")
})

test_that("Validate nonadjacent shared interval limits only once at high precision", {
  f <- stat_ci
  checked_limits <- 0L
  environment(f) <- list2env(list("trunc" = function(x, ...) {
    if (identical(x, limits) && { checked_limits <<- checked_limits + 1L; checked_limits > 1L }) stop("unnecessary trunc work")
    base::`trunc`(x, ...)
  }), parent = environment(f))
  limits <- c(5, 12, 14)
  out <- f(limits, limits - 1, limits, digits = 7882L)
  expect_identical(out, stat_ci(limits, limits - 1, limits, digits = 7882L))
})

test_that("Check the last observation before scanning a confidence field for gaps", {
  f <- with_test_bindings(stat_ci, "anyNA" = function(x, ...) {
    if (length(x) == 1500L && is.na(x[[1500L]])) stop("unnecessary anyNA work")
    base::`anyNA`(x, ...)
  })
  x <- c(seq_len(1499L), NA_real_)
  expect_identical(f(x, seq_along(x)), stat_ci(x, seq_along(x)))
})

test_that("Discard the all-missing interval case after observing the middle value", {
  f <- with_test_bindings(stat_ci, "min" = function(x, ...) {
    if (identical(substitute(x), quote(Inf)) && length(..1) == 2048L) stop("unnecessary min work")
    base::`min`(x, ...)
  })
  x <- rep(NA_real_, 2048L)
  x[[1024L]] <- 1
  out <- rep(NA_character_, length(x))
  out[[1024L]] <- "1.0(2.0)"
  expect_identical(f(x, rep(2, length(x))), out)
})

test_that("Short circuit interval mask unions when the first row is already observed", {
  f <- with_test_bindings(stat_ci, "all" = function(x, ...) {
    if (identical(substitute(x), quote(missing))) stop("unnecessary all work")
    base::`all`(x, ...)
  })
  x <- c(1, 2, NA, 4)
  y <- c(2, NA, 3, 0)
  expect_identical(f(x, y), c("1.0(2.0)", NA, NA, "4.0(0.0)"))
})

test_that("Reject nonmissing logical interval components from an interior observation", {
  f <- with_test_bindings(stat_ci, ".count_missing_values" = function(x, ...) {
    if (is.logical(x) && isTRUE(x[[1024L]])) stop("unnecessary .count_missing_values work")
    .count_missing_values(x, ...)
  })
  v <- rep(NA, 2048L)
  v[[1024L]] <- TRUE
  expect_error(f(seq_along(v), v), "inputs must be numeric")
  v[[1024L]] <- NA
  expect_identical(f(seq_along(v), v), rep(NA_character_, length(v)))
})

test_that("Match rounded interval zeros literally at fixed decimal precision", {
  f <- with_test_bindings(stat_ci, "grep" = function(x, ...) {
    if (identical(substitute(x), quote(pattern))) stop("unnecessary grep work")
    base::`grep`(x, ...)
  })
  x <- rep(c(-0.001, -0.01, -0.1, -1), 100L)
  expect_identical(f(x, x, digits = 2), rep(c("0.00(0.00)", "-0.01(-0.01)",
    "-0.10(-0.10)", "-1.00(-1.00)"), 100L))
  expect_identical(f(x, x, digits = 0), rep(c("0(0)", "0(0)", "0(0)", "-1(-1)"), 100L))
})

test_that("Embed uniform precision and separators once in parsed interval formats", {
  f <- with_test_bindings(stat_ci, "sprintf" = function(x, ...) {
    if (startsWith(x, "%.*f")) stop("unnecessary sprintf work")
    base::`sprintf`(x, ...)
  })
  x <- c("0.03 (0.01, 0.07)", "2.38 [1.08, 3.41]")
  expect_identical(f(x, bracket = "[", sep = " to "), c("0.03 [0.01 to 0.07]", "2.38 [1.08 to 3.41]"))
  expect_identical(f(c(x, NA), digits = 1L, sep = ", "), c("0.0 (0.0, 0.1)", "2.4 (1.1, 3.4)", NA))
})

test_that("Recover shared precision after filtering incomplete confidence strings", {
  f <- with_test_bindings(stat_ci, "sprintf" = function(x, ...) {
    if (startsWith(x, "%.*f")) stop("unnecessary sprintf work")
    base::`sprintf`(x, ...)
  })
  x <- c("1.123 (0.100, 2.000)", NA_character_, "", "3.120 (1.123, 4.121)")
  expect_identical(f(x, sep = ", "), x)
})

test_that("Pass original interval fields directly to sprintf when grouping leaves them intact", {
  f <- with_test_bindings(stat_ci, "do.call" = function(x, ...) {
    if (identical(substitute(x), quote(sprintf))) stop("unnecessary do.call work")
    base::`do.call`(x, ...)
  })
  x <- seq_len(1200L) / 8
  expect_identical(f(x, x - 2, x + 2, digits = 3L, sep = ", "),
                   sprintf("%.3f (%.3f, %.3f)", x, x - 2, x + 2))
})

test_that("Use direct argument positions for equal length interval columns", {
  f <- with_test_bindings(stat_ci, "which" = function(x, ...) {
    if (identical(substitute(x), quote(lens == n))) stop("unnecessary which work")
    base::`which`(x, ...)
  })
  x <- rep(c(1.25, 2.50), 800L)
  expect_identical(f(x, x + 1, digits = 2L), rep(c("1.25(2.25)", "2.50(3.50)"), 800L))
})

test_that("Render shared numeric interval and deviation columns only once", {
  f <- with_test_bindings(stat_ci, "sprintf" = function(x, ...) {
    if (sum(lengths(list(...)) == 1400L) > 1L) stop("unnecessary sprintf work")
    base::`sprintf`(x, ...)
  })
  x <- (seq_len(1400L) - 700.1) / 100
  expected <- sprintf("%.2f", x)
  expected[700L] <- "0.00"
  expect_identical(f(x, x, digits = 2), paste0(expected, "(", expected, ")"))
  expect_identical(f(x, x, x, bracket = "[", sep = " to "),
                   paste0(expected, " [", expected, " to ", expected, "]"))
})

test_that("Probe sampled interval columns before building a full grouping frame", {
  f <- with_test_bindings(stat_ci, "[" = function(x, ...) {
    if (identical(substitute(x), quote(keys)) && is.data.frame(x) && nrow(x) > 1024L) stop("unnecessary [ work")
    base::`[`(x, ...)
  })
  x <- c(4L, seq_len(1499L))
  expect_identical(f(x, x - 1L, x + 1L, digits = 0, sep = ", "),
                   sprintf("%d (%d, %d)", x, x - 1L, x + 1L))
})

test_that("Compare adjacent interval pairs without a reduction list", {
  f <- with_test_bindings(stat_ci, "Reduce" = function(x, ...) {
    stop("unnecessary Reduce work")
    base::`Reduce`(x, ...)
  })
  x <- rep(c(3, 1, 4), each = 500L)
  y <- rep(c(2, 5), each = 750L)
  expect_identical(f(x, y, digits = 0), sprintf("%.0f(%.0f)", x, y))
})

test_that("Skip alias tracking for a lone changing confidence field", {
  f <- with_test_bindings(stat_ci, "rep.int" = function(x, times) {
    if (identical(substitute(times), quote(length(key_args)))) stop("unnecessary rep.int work")
    base::`rep.int`(x, times)
  })
  x <- rep(c(0, 1, 2), 500L)
  expect_identical(f(x, rep(0, 1500L), rep(3, 1500L), digits = 0, sep = ", "),
                   paste0(x, " (0, 3)"))
})

test_that("Format short interval labels before collecting grouping metadata", {
  f <- with_test_bindings(stat_ci, "lengths" = function(x, ...) {
    if (identical(substitute(x), quote(args))) stop("unnecessary lengths work")
    base::`lengths`(x, ...)
  })
  expect_identical(f(c(-.04, 2.12), c(1, 3)), c("0.0(1.0)", "2.1(3.0)"))
  expect_identical(f(c("1.020 [1, 3]", "2 (0, 3)"), sep = ", "),
                   c("1.020 (1.000, 3.000)", "2 (0, 3)"))
})

test_that("Check the middle value before scanning a seemingly constant confidence field", {
  f <- with_test_bindings(stat_ci, "min" = function(x, ...) {
    if (identical(substitute(x), quote(x)) && length(x) == 1500L && x[[1L]] == 4) stop("unnecessary min work")
    base::`min`(x, ...)
  })
  x <- rep(4, 1500L)
  x[[750L]] <- 1
  expect_identical(f(x, rep(6, 1500L)), sprintf("%.1f(6.0)", x))
})

test_that("Skip formatting width validation for previously checked ordinary numeric digits", {
  f <- with_test_bindings(stat_ci, "is.na" = function(x, ...) {
    if (identical(substitute(x), quote(largest)) && x <= 7881L) stop("unnecessary is.na work")
    base::`is.na`(x, ...)
  })
  x <- c(2, NA_real_, 4)
  expect_identical(f(x, x), c("2.0(2.0)", NA, "4.0(4.0)"))
  expect_identical(f(2, 1, 3, sep = ", "), "2.00 (1.00, 3.00)")
  expect_error(f(1000, 300, digits = 8190L), "8192-byte")
})

test_that("Validate uniform long decimal intervals from their shared precision", {
  f <- with_test_bindings(stat_ci, "which" = function(x, ...) {
    if (identical(substitute(x), quote(d > 7881L))) stop("unnecessary which work")
    base::`which`(x, ...)
  })
  x <- rep(paste0("1.", strrep("0", 7882L), " (0, 2)"), 130L)
  out <- f(x, sep = ", ")
  expect_identical(out, rep(sprintf("%.7882f (%.7882f, %.7882f)", 1, 0, 2), 130L))
})

test_that("Reuse literal decimal suffixes for large integer confidence intervals", {
  f <- with_test_bindings(stat_ci, "sprintf" = function(x, ...) {
    if (length(..1) >= 1024L && is.integer(..1)) stop("unnecessary sprintf work")
    base::`sprintf`(x, ...)
  })
  i <- -700:700
  expect_identical(f(i, i + 1L, digits = 0L, bracket = "["),
                   sprintf("%d[%d]", i, i + 1L))
  expect_identical(f(i, i - 1L, i + 1L, digits = 3, sep = " to "),
                   sprintf("%.3f (%.3f to %.3f)", i, i - 1L, i + 1L))
  i[1:2] <- c(-.Machine$integer.max, .Machine$integer.max)
  expect_identical(f(i, seq_along(i)), sprintf("%.1f(%.1f)", i, seq_along(i)))
})

test_that("Check wide scalar precision against the largest formatted width", {
  s <- stat_ci(c(1, -2), c(4, 5), digits = 7882L)
  expect_identical(nchar(s), c(15770L, 15771L))
})

test_that("Check both prior interval references without constructing a prefix list", {
  x <- c(1:1100, NA_integer_)
  expect_identical(stat_ci(x, x, x, digits = 0L, sep = ", ")[c(1L, 1101L)], c("1 (1, 1)", NA))
})

test_that("Use a missing final observation to bypass a shared-field scan", {
  x <- c(1:1200, NA_integer_)
  expect_identical(tail(stat_ci(x, x), 2L), c("1200.0(1200.0)", NA))
})

test_that("Skip repeated all-missing checks when the last interval row is present", {
  x <- c(NA, 2:1025)
  y <- c(1, NA, 3:1025)
  expect_identical(stat_ci(x, y)[1:3], c(NA, NA, "3.0(3.0)"))
})

test_that("Clean a single negative zero candidate without matching it twice", {
  expect_identical(stat_ci(c(-.04, 7), c(-.02, 2)), c("0.0(0.0)", "7.0(2.0)"))
  expect_identical(stat_ci(-.2, -.4), "-0.2(-0.4)")
})

test_that("Format shared integer confidence fields without floating point conversion", {
  x <- -650:650
  expect_identical(stat_ci(x, x, digits = 3L), sprintf("%.3f(%.3f)", x, x))
})

test_that("Avoid the negative zero scan for shared fields strictly below minus one", {
  x <- -seq(1, 1300, by = .5)
  expect_identical(stat_ci(x, x), sprintf("%.1f(%.1f)", x, x))
})

test_that("Reuse validated explicit precision for character confidence inputs", {
  expect_identical(stat_ci(c(a = "1 [0, 2]", b = NA), digits = 1L, sep = ", "),
                   c(a = "1.0 (0.0, 2.0)", b = NA))
})

test_that("Reuse valid numeric fields for partial confidence strings with duplicate bounds", {
  x <- c("1 (1, 1)", NA, "2 [2, 2]")
  expect_identical(stat_ci(x, sep = ", "), c("1 (1, 1)", NA, "2 (2, 2)"))
})

test_that("Start wide CI field reference checks with the second argument", {
  x <- 1
  expect_identical(nchar(stat_ci(x, x, digits = 7882L)), 15770L)
})

test_that("Use the known minimum CI precision when every row needs width checks", {
  d <- c(7882L, 7883L)
  x <- paste0("1.", strrep("0", d), " (0, 2)")
  expect_identical(stat_ci(x, sep = ", "), sprintf("%.*f (%.*f, %.*f)", d, 1, d, 0, d, 2))
})

test_that("Stop large CI missing checks at a leading missing value", {
  x <- c(NA_real_, seq_len(1200L))
  expect_identical(stat_ci(x, seq_along(x))[1:2], c(NA, "1.0(2.0)"))
})

test_that("Skip the CI missingness object scan for a single shared ordinary field", {
  x <- c(1:1100, NA_integer_)
  out <- stat_ci(x, x, x, sep = ", ")
  expect_identical(out[c(1L, 1101L)], c("1.00 (1.00, 1.00)", NA))
})

test_that("Use an interior observation before scanning a combined CI missing mask", {
  x <- c(NA_integer_, 2:1199, NA_integer_)
  expect_identical(which(is.na(stat_ci(x, x))), c(1L, 1200L))
})

test_that("Return a cleaned single CI label without replacing a one-element slice", {
  expect_identical(stat_ci(c(a = -0.02), -0.3), c(a = "0.0(-0.3)"))
})

test_that("Detect equal CI field lengths before testing for scalar recycling", {
  x <- seq_len(1100L)
  expect_identical(stat_ci(x, x - 1L, x + 1L, sep = ", ", digits = 0L),
                   sprintf("%d (%d, %d)", x, x - 1L, x + 1L))
})

test_that("Format constant integer intervals once without scanning for signed zero", {
  x <- rep(-3L, 1200L)
  expect_identical(stat_ci(x, x + 1L), rep("-3.0(-2.0)", 1200L))
})

test_that("Reuse the first argument pair comparison for aliased CI keys", {
  x <- rep(c(3, 1, 4), 400L)
  y <- x - 1
  expect_identical(stat_ci(x, y, x, sep = ", "), sprintf("%.2f (%.2f, %.2f)", x, y, x))
})

test_that("Read the first two CI groups without building a full duplicate mask", {
  x <- rep(c(1.1, 2.2), 600L)
  expect_identical(stat_ci(x, x + 0.1), rep(c("1.1(1.2)", "2.2(2.3)"), 600L))
})

test_that("Detect negative-only shared CI fields before scanning their lower bound", {
  x <- -seq(1, 1300, length.out = 1400L)
  expect_identical(stat_ci(x, x), sprintf("%.1f(%.1f)", x, x))
})

test_that("Skip unreachable positive range scans for mixed negative CI columns", {
  x <- seq(-1200, -1)
  y <- seq(-0.01, -0.99, length.out = length(x))
  expect_identical(stat_ci(x, y)[1L], "-1200.0(0.0)")
})

test_that("Skip trailing text counts for entirely unparsed CI labels", {
  x <- c(a = NA_character_, b = "  ", c = "")
  expect_identical(stat_ci(x), x)
})

test_that("Avoid sprintf for an empty numeric CI triple", {
  x <- stats::setNames(numeric(), character())
  expect_identical(stat_ci(x, numeric(), integer()), stats::setNames(character(), character()))
})

test_that("Return an empty estimate and spread result before detecting missing pairs", {
  expect_identical(stat_ci(numeric(), integer(), bracket = "["), character())
  expect_error(stat_ci(numeric(), 1), "same length")
})
