z95 <- qnorm(0.975)
p_of <- function(z) 2 * (1 - pnorm(abs(z)))

test_that("CI scale switches reject dimensional logical flags", {
  for (flag in c(TRUE, FALSE))
    expect_error(stat_ci_parse("2 (1, 4)", exp = matrix(flag)), "exp")
  expect_equal(stat_ci_parse("2 (1, 4)", output = "p", exp = TRUE),
               .05)
})

test_that("relevelled extreme difference intervals avoid intermediate overflow", {
  x <- c("1.0e308 (-1.0e308, 1.5e308)", "1.0e308 (0.0e308, 1.5e308)")
  control <- c("1.0 (-1.0, 1.5)", "1.0 (0.0, 1.5)")
  for (level in c(.5, .8, .9, .95, .99)) {
    expect_warning(actual <- stat_ci_parse(x, output = "p", level = level, exp = FALSE), "not symmetric")
    expect_warning(expected <- stat_ci_parse(control, output = "p", level = level, exp = FALSE), "not symmetric")
    expect_equal(actual, expected)
  }
  expect_warning(ci <- stat_ci_parse(x, level = .8, exp = FALSE), "not symmetric")
  expect_identical(grepl("Inf", ci, fixed = TRUE), c(FALSE, FALSE))
})

test_that("overflowing CI tokens remain unparsed without aborting other intervals", {
  x <- c(estimate = "1e309 (1e308, 1e310)",
         lower = "0 (-1e999, 1)", upper = "0 (-1, 1e999)",
         valid = "2.00 (1.00, 3.00)")
  expect_warning(formatted <- stat_ci(x), "could not be parsed")
  expect_identical(formatted[1:3], x[1:3])
  expect_warning(p <- stat_ci_parse(x, output = "p", exp = FALSE),
                 "could not be parsed")
  expect_identical(unname(p[1:3]), rep(NA_real_, 3))
  expect_equal(unname(p[[4L]]), 2 * stats::pnorm(-2 * stats::qnorm(.975)))
})

test_that("difference intervals retain valid p-values when their SE exceeds double range", {
  large <- c("1.790e308 (-1.790e308, 1.797e308)", "-1.790e308 (-1.797e308, 1.790e308)")
  control <- c("1.790 (-1.790, 1.797)", "-1.790 (-1.797, 1.790)")
  for (level in list(NULL, .95, .9, .99)) {
    expect_warning(actual <- stat_ci_parse(large, output = "p", exp = FALSE, level = level), "not symmetric")
    expect_warning(expected <- stat_ci_parse(control, output = "p", exp = FALSE, level = level), "not symmetric")
    expect_equal(actual, expected, tolerance = 1e-12)
    expect_true(all(is.finite(actual) & actual > 0 & actual < 1))
  }
})

test_that("auto does not read a narrow ratio near 1 as a difference", {
  for (x in c("0.98 (0.95, 1.01)", "1.00 (0.99, 1.01)", "0.95 (0.90, 1.00)")) {
    expect_warning(p <- stat_ci_parse(x, output = "p"), "ratio")
    expect_identical(p, stat_ci_parse(x, output = "p", exp = TRUE))
  }
  se <- (log(1.01) - log(0.95)) / (2 * z95)
  expect_equal(suppressWarnings(stat_ci_parse("0.98 (0.95, 1.01)", output = "p")),
               p_of(log(0.98) / se))
})

test_that("auto borrows the scale of the wider intervals in the same vector", {
  hr <- c("1.50 (1.10, 2.05)", "0.98 (0.95, 1.01)")
  expect_no_warning(p <- stat_ci_parse(hr, output = "p"))
  expect_identical(p, stat_ci_parse(hr, output = "p", exp = TRUE))

  md <- c("-0.50 (-1.00, 0.00)", "1.00 (0.90, 1.10)")
  expect_no_warning(p <- stat_ci_parse(md, output = "p"))
  expect_identical(p, stat_ci_parse(md, output = "p", exp = FALSE))
})

test_that("symmetric intervals keep the full-width p-value and rescaling", {
  expect_no_warning(p <- stat_ci_parse("2.45 (1.20, 4.80)", output = "p"))
  expect_equal(p, p_of(log(2.45) / ((log(4.8) - log(1.2)) / (2 * z95))))
  expect_equal(stat_ci_parse("-0.50 (-0.90, -0.10)", output = "p"),
               p_of(-0.5 / (0.8 / (2 * z95))))

  se <- (log(1.53) - log(0.97)) / (2 * z95)
  z90 <- qnorm(0.95)
  expect_identical(
    stat_ci_parse("1.22 (0.97, 1.53)", level = 0.9),
    sprintf("%.2f (%.2f, %.2f)", 1.22, exp(log(1.22) - z90 * se),
            exp(log(1.22) + z90 * se))
  )
})

test_that("asymmetric intervals use the half facing the null", {
  expect_warning(p <- stat_ci_parse("0.10 (0.01, 0.30)", output = "p",
                                    exp = FALSE), "symmetric")
  expect_equal(p, p_of(0.10 / (0.09 / z95)))
  expect_lt(p, 0.05)

  expect_identical(
    suppressWarnings(stat_ci_parse("2.0 (1.9, 5.0)", level = 0.95)),
    "2.0 (1.9, 5.0)"
  )
  k <- qnorm(0.95) / z95
  expect_identical(
    suppressWarnings(stat_ci_parse("0.05 (-0.02, 0.40)", level = 0.9)),
    sprintf("%.2f (%.2f, %.2f)", 0.05, 0.05 - 0.07 * k, 0.05 + 0.35 * k)
  )
})

test_that("impossible intervals give NA instead of a p-value", {
  bad <- c("1.50 (2.00, 3.00)", "1.50 (2.00, 1.00)")
  expect_warning(p <- stat_ci_parse(bad, output = "p"), "invalid")
  expect_identical(p, c(NA_real_, NA_real_))
  expect_identical(suppressWarnings(stat_ci_parse(bad, output = "ci_star")), bad)

  w <- capture_warnings(p <- stat_ci_parse("0.20 (-0.10, 0.50)",
                                           output = "p", exp = TRUE))
  expect_length(w, 1L)
  expect_match(w, "invalid")
  expect_identical(p, NA_real_)
})

test_that("common manuscript spellings parse to the same interval", {
  ref <- stat_ci_parse("-0.25 (-0.40, -0.10)", output = "p")
  for (x in c("−0.25 (−0.40, −0.10)", "-0.25 (-0.40--0.10)",
              "-0.25（-0.40，-0.10）", "-0.25 (-0.40~-0.10)",
              "-0.25 (-0.40; -0.10)", "-0.25 (-0.40—-0.10)",
              "-0.25 (-0.40～-0.10)", "-2.5e-1 (-4.0e-1, -1.0e-1)",
              "–0.25 (–0.40, –0.10)", "–0.25 (–0.40––0.10)",
              "—0.25 (—0.40 to —0.10)", "–.25 (–.40, –.10)")) {
    expect_no_warning(p <- stat_ci_parse(x, output = "p"))
    expect_equal(p, ref)
  }
  # a dash before a number is a minus sign; between two numbers, the separator
  expect_identical(stat_ci_parse("–0.15 (–0.40–0.10)"), "-0.15 (-0.40–0.10)")
  expect_identical(stat_ci_parse("0.25 (0.10–0.40)"), "0.25 (0.10–0.40)")
  expect_identical(stat_ci_parse("+0.25 (+0.10, +0.40)"), "0.25 (0.10, 0.40)")
  expect_identical(stat_ci_parse("1.23 (0.95~1.59)"), "1.23 (0.95~1.59)")
  expect_identical(stat_ci_parse("1.23 (0.95；1.59)"), "1.23 (0.95; 1.59)")
})

test_that("whitespace inside brackets preserves interval values and style", {
  x <- c(open = "1.00 ( 0.50, 1.50)", close = "1.00 (0.50, 1.50 )",
         square = "1.00 [ 0.50; 1.50 ]", multiline = "1.00 (\t0.50,\n1.50\r\n)")
  expected <- c(open = "1.00 (0.50, 1.50)", close = "1.00 (0.50, 1.50)",
                square = "1.00 [0.50; 1.50]", multiline = "1.00 (0.50, 1.50)")
  expect_no_warning(actual <- stat_ci_parse(x, exp = FALSE))
  expect_identical(actual, expected)
  expect_no_warning(p <- stat_ci_parse(x, output = "p", exp = FALSE))
  expect_identical(p, stat_ci_parse(expected, output = "p", exp = FALSE))
})

test_that("surrounding Unicode whitespace is ignored without trailing-text warnings", {
  x <- c(leading = "\u00a01.00 (0.50, 1.50)",
         trailing = "1.00 (0.50, 1.50)\u00a0",
         mixed = " \t\u00a01.00 (0.50, 1.50)\u00a0\n",
         stars = "\u00a01.00 (0.50, 1.50)\u00a0**\u00a0")
  expected <- stats::setNames(rep("1.00 (0.50, 1.50)", length(x)), names(x))
  expect_no_warning(actual <- stat_ci_parse(x, exp = FALSE))
  expect_identical(actual, expected)
  expect_no_warning(p <- stat_ci_parse(x, output = "p", exp = FALSE))
  expect_identical(p, stat_ci_parse(expected, output = "p", exp = FALSE))
})

test_that("Unicode gaps retain signed numbers, scientific notation and separators", {
  x <- c(comma = "\u20130.25\u00a0(\u00a0\u20130.40\u00a0,\u00a0\u20130.10\u00a0)\u00a0*\u00a0*",
         semicolon = "\u22120.25\uff08\u2003\u20140.40\u00a0;\u00a0\u20140.10\u2003\uff09",
         words = "2.5e-1\u00a0[\u202f1.0e-1\u00a0to\u20034.0e-1\u202f]")
  expected <- c(comma = "-0.25 (-0.40, -0.10)",
                semicolon = "-0.25 (-0.40; -0.10)",
                words = "0.25 [0.10 to 0.40]")
  expect_no_warning(actual <- stat_ci_parse(x, exp = FALSE))
  expect_identical(actual, expected)
  expect_no_warning(p <- stat_ci_parse(x, output = "p", exp = FALSE))
  expect_identical(p, stat_ci_parse(expected, output = "p", exp = FALSE))
})

test_that("whitespace never joins broken numeric tokens or mismatched brackets", {
  x <- c(brackets = "1.00 (\u00a00.50,\u00a01.50 ]",
         estimate = "1.\u00a000 (0.50, 1.50)",
         sign = "1.00 (-\u00a00.50, 1.50)",
         exponent = "1.00 (0.50e\u00a0-1, 1.50)")
  expect_warning(actual <- stat_ci_parse(x, exp = FALSE), "4 elements could not")
  expect_identical(actual, x)
  expect_warning(p <- stat_ci_parse(x, output = "p", exp = FALSE),
                 "4 elements could not")
  expect_identical(p, stats::setNames(rep(NA_real_, length(x)), names(x)))
  expect_warning(actual <- stat_ci_parse(
    "\u00a01.00 (\u00a00.50, 1.50\u00a0)\u00a0footnote\u00a0", exp = FALSE),
    "1 element had trailing text")
  expect_identical(actual, "1.00 (0.50, 1.50)")
})

test_that("whitespace leaves every output and confidence-level calculation unchanged", {
  for (exp in c(TRUE, FALSE)) {
    x <- if (exp) {
      c(effect = "2.00 (1.00, 4.00)", null = "1.00 (0.50, 2.00)")
    } else {
      c(effect = "-0.50 (-0.90, -0.10)", null = "0.00 (-1.00, 1.00)")
    }
    spaced <- gsub("(", "(\u00a0", x, fixed = TRUE)
    spaced <- gsub(")", "\u00a0)", spaced, fixed = TRUE)
    spaced <- stats::setNames(paste0("\u00a0", spaced, "\u00a0"), names(x))
    for (level in list(NULL, .9, .95)) {
      for (output in c("ci", "p", "ci_p", "ci_star", "p_star")) {
        expected <- stat_ci_parse(x, output = output, level = level, exp = exp)
        expect_no_warning(actual <- stat_ci_parse(
          spaced, output = output, level = level, exp = exp))
        expect_identical(actual, expected)
      }
    }
  }
})

test_that("Unicode blanks pass through silently in every output mode", {
  x <- c(missing = NA_character_, empty = "", ascii = " \t\n",
         nbsp = "\u00a0", unicode = "\u00a0\u2003")
  for (output in c("ci", "ci_p", "ci_star", "p", "p_star")) {
    expected <- switch(output,
      p = stats::setNames(rep(NA_real_, length(x)), names(x)),
      p_star = stats::setNames(rep(NA_character_, length(x)), names(x)),
      x)
    expect_no_warning(actual <- stat_ci_parse(x, output = output))
    expect_identical(actual, expected)
  }
  expect_warning(actual <- stat_ci_parse(c(x, reference = "Reference")),
                 "1 element could not")
  expect_identical(actual, c(x, reference = "Reference"))
})

test_that("NA and empty strings pass through silently; other text warns", {
  x <- c("1.23 (0.95, 1.59)", NA, "", "Reference")
  w <- capture_warnings(out <- stat_ci_parse(x, output = "ci"))
  expect_identical(out, x)
  expect_length(w, 1L)
  expect_match(w, "^1 element")
})

test_that("trailing text is dropped with a warning", {
  expect_warning(out <- stat_ci_parse("1.23 (0.95, 1.59), p=0.12"), "trailing")
  expect_identical(out, "1.23 (0.95, 1.59)")
  expect_no_warning(stat_ci_parse(c("1.23 (0.95, 1.59)** ", "1.23 (0.95, 1.59).")))
})

test_that("output keeps the printed precision, sign of zero and names", {
  expect_identical(stat_ci_parse("1.2 (0.95, 1.59)", exp = TRUE),
                   "1.20 (0.95, 1.59)")
  expect_identical(stat_ci_parse("12 (10, 15)", exp = FALSE), "12 (10, 15)")
  expect_identical(stat_ci_parse("0.20 (-0.04, 0.44)", level = 0.9),
                   "0.20 (0.00, 0.40)")
  expect_identical(stat_ci_parse(c(a = "1.23 (0.95, 1.59)")),
                   c(a = "1.23 (0.95, 1.59)"))
  expect_named(stat_ci_parse(c(a = "1.23 (0.95, 1.59)"), output = "p"), "a")
  expect_identical(stat_ci_parse(character(0)), character(0))
  expect_identical(stat_ci_parse(character(0), output = "p"), numeric(0))
})

test_that("empty outputs preserve both named and unnamed vector contracts", {
  for (x in list(character(), setNames(character(), character()))) {
    for (output in c("ci", "p", "ci_p", "ci_star", "p_star")) {
      expected <- if (output == "p") setNames(numeric(), names(x)) else x
      expect_no_warning(actual <- stat_ci_parse(x, output = output,
        level = .9, digits = 0, map_signif = numeric()))
      expect_identical(actual, expected)
    }
  }
})

test_that("level keeps at least one decimal for integer input", {
  expect_identical(stat_ci_parse("2 (1, 3)", level = 0.9, exp = FALSE),
                   "2.0 (1.2, 2.8)")
})

test_that("confidence levels below one retain finite normal quantiles", {
  level <- 1 - .Machine$double.eps / 2
  z <- stats::qnorm((1 - level) / 2, lower.tail = FALSE)
  expected <- sprintf("1.00 (%.2f, %.2f)", 1 - z / z95, 1 + z / z95)
  expect_no_warning(actual <- stat_ci_parse("1.00 (0.00, 2.00)",
                                            level = level, exp = FALSE))
  expect_identical(actual, expected)
  p <- stat_ci_parse("1.00 (0.00, 2.00)", level = level, exp = FALSE, output = "p")
  expect_equal(p, 2 * pnorm(-z95^2 / z))
  expect_true(is.finite(p) && p > .05 && p < 1)
})

test_that("numeric-only CI results preserve names and formatting-limit errors", {
  x <- c(positive = "2.00 (1.00, 3.00)", zero = "0.00 (-1.00, 1.00)", missing = NA_character_)
  expected <- c(positive = 2 * pnorm(-2 * z95), zero = 1, missing = NA_real_)
  reference <- stat_ci_parse(x, output = "p", exp = FALSE, digits = 2)
  expect_equal(reference, expected)
  for (digits in c(7881, 8189)) {
    expect_identical(stat_ci_parse(x, output = "p", exp = FALSE, digits = digits), reference)
  }
  expect_error(stat_ci_parse("-1 (-2, 0)", output = "p", exp = FALSE, digits = 8190),
               "digits.*8192-byte")
})

test_that("an estimate on a printed bound still gets a finite p-value", {
  expect_identical(suppressWarnings(
    stat_ci_parse("1.0 (0.6, 1.0)", output = "p", exp = TRUE)), 1)
  p <- suppressWarnings(stat_ci_parse("1.50 (1.50, 2.00)", output = "p",
                                      exp = TRUE))
  expect_true(is.finite(p) && p < 0.05)
  expect_identical(suppressWarnings(
    stat_ci_parse("1.0 (0.6, 1.0)", output = "ci_p", exp = TRUE)),
    "1.0 (0.6, 1.0), p=1.000")
})

test_that("very small p-values do not underflow to 0", {
  se <- (log(6.25) - log(4)) / (2 * z95)
  p <- stat_ci_parse("5.00 (4.00, 6.25)", output = "p")
  expect_gt(p, 0)
  expect_equal(p, 2 * pnorm(-log(5) / se))
})

test_that("finite extreme ratio intervals avoid intermediate overflow", {
  x <- c("1e200 (5e199, 2e200)", "1e-200 (5e-201, 2e-200)",
         "1 (1e-200, 1e200)")
  expect_no_warning(p <- stat_ci_parse(x, output = "p", exp = TRUE))
  expected <- 2 * pnorm(-abs(log(c(1e200, 1e-200, 1))) /
                         (c(log(4), log(4), 400 * log(10)) / (2 * z95)))
  expect_equal(p, expected)
  expect_true(all(is.finite(p)))

  values <- c(1, 1 - 1e-14, 1 + 3e-14)
  for (scale in c(1, 1e200)) {
    interval <- sprintf("%.17e (%.17e, %.17e)",
                         values[1] * scale, values[2] * scale, values[3] * scale)
    expect_warning(p <- stat_ci_parse(interval, output = "p", exp = TRUE), "not symmetric")
    expect_true(is.finite(p))
  }
})

test_that("finite extreme difference intervals avoid intermediate overflow", {
  x <- c("1e308 (8e307, 1.2e308)", "-1e308 (-1.2e308, -8e307)",
         "1.00e307 (-1.00e308, 1.20e308)")
  reference <- c("1 (0.8, 1.2)", "-1 (-1.2, -0.8)", "0.10 (-1.00, 1.20)")
  expect_no_warning(p <- stat_ci_parse(x, output = "p", exp = FALSE))
  expect_equal(log(p), log(stat_ci_parse(reference, output = "p", exp = FALSE)), tolerance = 1e-12)
  expect_true(all(is.finite(p)))
  expect_warning(auto <- stat_ci_parse(x[1], output = "p"), "treated as ratio")
  expect_identical(auto, stat_ci_parse(x[1], output = "p", exp = TRUE))
  expect_no_warning(auto <- stat_ci_parse("1.00e308 (8.00e307, 1.20e308)", output = "p"))
  expect_equal(log(auto), log(p[1]), tolerance = 1e-12)
  expect_warning(asymmetric <- stat_ci_parse("1.00e308 (-1.00e308, 1.20e308)",
    output = "p", exp = FALSE), "not symmetric")
  expect_warning(control <- stat_ci_parse("1.00 (-1.00, 1.20)", output = "p", exp = FALSE),
    "not symmetric")
  expect_equal(asymmetric, control, tolerance = 1e-12)
})

test_that("ratio rounding allowances remain stable near floating-point limits", {
  est <- c(1.40, 1.67, 1.38, 1.37)
  lo <- c(.9, .95, 1.1, .99)
  hi <- c(1.75, 1.74, 1.79, 1.7)
  unit <- rbind(c(.01, .1, .01), c(.01, .01, .01),
                c(.01, .1, .01), c(.01, .01, .1))
  reference <- UtilsR:::.ci_scale(est, lo, hi, unit, "auto", rep(TRUE, 4))
  large <- UtilsR:::.ci_scale(est * 1e308, lo * 1e308, hi * 1e308,
                             unit * 1e308, "auto", rep(TRUE, 4))
  expect_identical(large, reference)
  expect_warning(stat_ci_parse("1.38e308 (1.1e308, 1.79e308)", output = "p"),
                 "treated as ratio")
})

test_that("ci_p writes p<0.001, not p=<0.001", {
  expect_identical(stat_ci_parse("2.00 (1.50, 2.67)", output = "ci_p"),
                   "2.00 (1.50, 2.67), p<0.001")
  expect_identical(stat_ci_parse("1.23 (0.95, 1.59)", output = "ci_p"),
                   "1.23 (0.95, 1.59), p=0.115")
})

test_that("CI parser rejects dimensional strings and non-scalar controls before empty returns", {
  for (x in list(matrix("2 (1, 3)"), array(character(), c(0, 1, 1)))) {
    expect_error(stat_ci_parse(x), "x")
  }
  for (arg in c("level", "digits")) {
    value <- if (arg == "level") .95 else 2
    for (bad in list(matrix(value), array(value, c(1, 1, 1)),
                     structure(value, class = "unit_count"))) {
      args <- list(x = character())
      args[arg] <- list(bad)
      expect_error(do.call(stat_ci_parse, args), arg)
    }
  }
})

test_that("arguments are validated up front", {
  x <- "1.23 (0.95, 1.59)"
  expect_error(stat_ci_parse(x, exp = "yes"), "exp")
  for (dg in list(-1, NA, 1.5, c(1, 2))) {
    expect_error(stat_ci_parse(x, digits = dg), "digits")
  }
  for (lv in list(c(0.9, 0.95), NA, "0.9", 90)) {
    expect_error(stat_ci_parse(x, level = lv), "level")
  }
  expect_error(stat_ci_parse(x, output = "ci_star", map_signif = 0.05),
               "map_signif")
})

test_that("non-finite and excessive digits fail before coercion or empty returns", {
  for (dg in list(Inf, -Inf, NaN, 8191, .Machine$integer.max + 1, 1e100)) {
    for (x in list("1.23 (0.95, 1.59)", character())) {
      expect_no_warning(expect_error(stat_ci_parse(x, digits = dg), "digits"))
    }
  }
})

test_that("precision respects the formatted-number byte limit", {
  expect_no_warning(positive <- stat_ci_parse("1 (0, 2)", digits = 8190, exp = FALSE))
  expect_identical(nchar(positive), 24581L)
  expect_match(positive, "^1\\.0+ \\(0\\.0+, 2\\.0+\\)$")
  expect_no_warning(negative <- stat_ci_parse("-1 (-2, 0)", digits = 8189, exp = FALSE))
  expect_identical(nchar(negative), 24580L)
  expect_match(negative, "^-1\\.0+ \\(-2\\.0+, 0\\.0+\\)$")
  expect_no_warning(large <- stat_ci_parse("1e308 (8e307, 1.2e308)",
    digits = 7882, exp = FALSE))
  expect_identical(nchar(large), 24580L)

  for (case in list(list("-1 (-2, 0)", 8190),
                   list("1e308 (8e307, 1.2e308)", 7883),
                   list("-1e308 (-1.2e308, -8e307)", 7882))) {
    expect_no_warning(expect_error(stat_ci_parse(case[[1]], digits = case[[2]],
      exp = FALSE), "digits.*8192-byte"))
  }
})

test_that("excessive detected precision fails without integer coercion warnings", {
  for (x in c("1 (0e-8191, 2)", "1 (0e-2147483648, 2)")) {
    expect_no_warning(expect_error(stat_ci_parse(x, exp = FALSE), "detected.*digits"))
  }
  expect_no_warning(out <- stat_ci_parse("1 (0e-8190, 2)", exp = FALSE))
  expect_identical(nchar(out), 24581L)
  expect_warning(invalid <- stat_ci_parse("9 (0e-8191, 2)", exp = FALSE), "invalid")
  expect_identical(invalid, "9 (0e-8191, 2)")
})

test_that("star outputs share the stat_pval significance map contract", {
  x <- c(a = "2.00 (1.00, 3.00)", b = "0.00 (-1.00, 1.00)")
  p <- stat_ci_parse(x, output = "p", exp = FALSE)
  maps <- list(numeric(), setNames(.05, ""),
               c(loose = 1, first = .05, second = .05))
  for (map in maps) {
    expect_identical(stat_ci_parse(x, output = "ci_star", exp = FALSE, map_signif = map),
                     stat_pval(x, add_star_p = p, map_signif = map))
    expect_identical(stat_ci_parse(x, output = "p_star", exp = FALSE, map_signif = map),
                     stat_pval(p, map_signif = map))
  }
  invalid <- list(.05, c("*" = NA_real_), c("*" = Inf), c("*" = -.1),
                  c("*" = 1.2), setNames(.05, NA_character_), matrix(.05),
                  structure(.05, class = "integer64"))
  for (map in invalid) {
    for (output in c("ci_star", "p_star")) {
      expect_error(stat_ci_parse(x, output = output, map_signif = map), "map_signif")
      expect_error(stat_ci_parse(character(), output = output, map_signif = map), "map_signif")
    }
  }
  expect_identical(stat_ci_parse(x, output = "ci", exp = FALSE, map_signif = "ignored"), x)
  expect_identical(eval(formals(stat_ci_parse)$map_signif),
                   c("***" = .001, "**" = .01, "*" = .05))
})

test_that("subnormal difference intervals preserve scale invariant P values", {
  tiny <- c("5e-324 (0, 1e-323)", "1e-320 (0, 2e-320)")
  control <- c(".5 (0, 1)", "1 (0, 2)")
  for (level in list(NULL, .9, .95, .99))
    expect_equal(stat_ci_parse(tiny, exp = FALSE, level = level, output = "p"),
                 stat_ci_parse(control, exp = FALSE, level = level, output = "p"), tolerance = 1e-12)
})

test_that("original confidence level preserves exact stored ratio bounds", {
  x <- c("1e200 (5e199, 2e200)", "1e-200 (5e-201, 2e-200)")
  expect_identical(stat_ci_parse(x, exp = TRUE, level = .95, digits = 1),
                   stat_ci_parse(x, exp = TRUE, digits = 1))
  expect_equal(stat_ci_parse(x, exp = TRUE, level = .95, output = "p"),
               stat_ci_parse(x, exp = TRUE, output = "p"))
})

test_that("CI stars followed by a terminal period are harmless suffixes", {
  x <- c("1 (0, 2)***.", "1 (0, 2) * . ")
  expect_warning(formatted <- stat_ci(x), NA)
  expect_identical(formatted, rep(stat_ci("1 (0, 2)"), 2L))
  expect_warning(p <- stat_ci_parse(x, exp = FALSE, output = "p"), NA)
  expect_equal(p, rep(.05, 2L))
  expect_warning(stat_ci("1 (0, 2) note."), "trailing text")
})

test_that("narrow ratio intervals retain their widths around extreme estimates", {
  for (estimate in c(1e200, 1e-200)) {
    lower <- estimate * (1 - 1e-14)
    upper <- estimate * (1 + 1e-14)
    x <- sprintf("%.17g (%.17g, %.17g)", estimate, lower, upper)
    for (level in c(.8, .9, .99)) {
      result <- stat_ci_parse(x, exp = TRUE, level = level, digits = 230)
      parsed <- .ci_extract(result)
      bounds <- c(parsed$lower, parsed$upper)
      ratio <- stats::qnorm((1 - level) / 2, lower.tail = FALSE) / stats::qnorm(.975)
      expect_lt(bounds[[1L]], estimate)
      expect_gt(bounds[[2L]], estimate)
      expect_equal((bounds - estimate) / (upper - lower), c(-ratio / 2, ratio / 2), tolerance = .03)
    }
  }
})

test_that("long scientific CI mantissas retain finite estimates and bounds", {
  long <- function(value) paste0(value, strrep("0", 5000L), "e-5000")
  short <- c("1 (0, 2)", "-1 (-2, 0)", "2 (1, 3)")
  input <- c(paste0(long(1), " (", long(0), ", ", long(2), ")"),
             paste0(long(-1), " (", long(-2), ", ", long(0), ")"),
             paste0(long(2), " (", long(1), ", ", long(3), ")"))
  expect_no_warning(actual <- stat_ci_parse(input, exp = FALSE, output = "p"))
  expect_equal(actual, stat_ci_parse(short, exp = FALSE, output = "p"))
  expect_no_warning(formatted <- stat_ci(input, digits = 2))
  expect_identical(formatted, stat_ci(short, digits = 2))
  expect_true(all(.ci_extract(input)$valid))
})

test_that("repeated CI vectors avoid rescanning every occurrence", {
  fn <- .ci_extract
  e <- new.env(parent = environment(fn))
  examined <- 0L
  e$grepl <- function(pattern, x, ...) {
    examined <<- examined + length(x)
    base::grepl(pattern, x, ...)
  }
  environment(fn) <- e
  e$.ci_extract <- fn
  catalog <- c("1.2 (0.8, 1.6)", "-1 [-2;0]", "bad", NA_character_, "1 (0, 2) note")
  x <- rep(catalog, 2000)
  actual <- fn(x)
  expect_lt(examined, length(x))
  reference <- .ci_extract(catalog)
  index <- rep(seq_along(catalog), 2000)
  expected <- lapply(reference, function(value) {
    if (is.matrix(value)) value[index, , drop = FALSE] else value[index]
  })
  expect_identical(actual, expected)
  expect_warning(stat_ci(rep("bad", 2000)), "2000.*could not be parsed")
})

test_that("parsed interval formatting reuses repeated value precision pairs", {
  fn <- stat_ci_parse
  e <- new.env(parent = environment(fn))
  formatted <- 0L
  e$sprintf <- function(fmt, ...) {
    if (identical(fmt, "%.*f")) formatted <<- formatted + max(lengths(list(...)))
    base::sprintf(fmt, ...)
  }
  environment(fn) <- e
  keys <- c("1.00 (0.90, 1.10)", "2.000 [1.900; 2.100]", "0.000 (-0.005, 0.005)")
  x <- stats::setNames(rep(keys, 1500), paste0("row", seq_len(4500)))
  for (output in c("ci", "ci_p", "ci_star", "p_star")) for (digits in list(NULL, 0L, 8L)) {
    expected <- stats::setNames(rep(stat_ci_parse(keys, output = output, digits = digits, exp = FALSE), 1500), names(x))
    formatted <- 0L
    expect_identical(fn(x, output = output, digits = digits, exp = FALSE), expected)
    expect_lt(formatted, 2L * length(x))
  }
  invalid <- rep(c(keys, "bad", NA_character_), 300)
  expect_warning(result <- fn(invalid, exp = FALSE), "300 elements could not be parsed")
  expect_identical(result[invalid %in% "bad"], rep("bad", 300))
  expect_identical(is.na(result), is.na(invalid))
})

test_that("long malformed decimal tokens retain parser diagnostics", {
  bad <- paste0(strrep("9", 5000L), "x")
  warnings <- character()
  withCallingHandlers(expect_error(stat_pval(bad), "numeric strings"),
    warning = function(w) {
      warnings <<- c(warnings, conditionMessage(w))
      invokeRestart("muffleWarning")
    })
  expect_identical(warnings, character())
  for (input in c(bad, paste0("1 (", bad, ", 2)"), paste0("1 (0, ", bad, ")"))) {
    for (fn in list(stat_ci, stat_ci_parse)) {
      warnings <- character()
      actual <- withCallingHandlers(fn(input), warning = function(w) {
        warnings <<- c(warnings, conditionMessage(w))
        invokeRestart("muffleWarning")
      })
      expect_identical(actual, input)
      expect_length(warnings, 1L)
      expect_match(warnings, "1 element could not be parsed")
    }
  }
  expect_true(all(.ci_extract(c("+1. (0, 2.)", ".1 [.0; .2]", "1e-1 (0e0, 2e-1)"))$valid))
})

test_that("parsed confidence intervals preserve subnormal two sided probabilities", {
  z <- c(37, 38, 38.5, 39)
  half <- stats::qnorm(.975)
  ci <- sprintf("%.17g (%.17g, %.17g)", z, z - half, z + half)
  result <- stat_ci_parse(ci, exp = FALSE, output = "p")
  derived_z <- z * (2 * half) / ((z + half) - (z - half))
  expected <- exp(log(2) + stats::pnorm(-derived_z, log.p = TRUE))
  expect_gt(result[2L], 0)
  expect_identical(result[3:4], expected[3:4])
  expect_equal(result[2L] / expected[2L], 1, tolerance = 1e-7)
  expect_identical(result[1L], 2 * stats::pnorm(-z[1L] / (((z + half) - (z - half))[1L] / (2 * half))))
})

test_that("confidence interval extraction matches each full pattern once", {
  fn <- .ci_extract
  env <- new.env(parent = environment(fn))
  matches <- 0L
  count <- function(pattern) {
    if (grepl("([[(])", pattern, fixed = TRUE)) matches <<- matches + 1L
  }
  env$grepl <- function(pattern, ...) { count(pattern); base::grepl(pattern, ...) }
  env$sub <- function(pattern, ...) { count(pattern); base::sub(pattern, ...) }
  env$regexpr <- function(pattern, ...) { count(pattern); base::regexpr(pattern, ...) }
  environment(fn) <- env
  d <- c("2 (1, 3)", "4 [3 to 5] notes\nmore", "1 (0, 2]", NA_character_,
    "\u22122\uff08\u22123\uff0c\u22121\uff09")
  result <- fn(d)
  expect_identical(matches, 1L)
  expect_equal(result$estimate, c(2, 4, NA, NA, -2))
  expect_identical(result$valid, c(TRUE, TRUE, FALSE, FALSE, TRUE))
  expect_identical(result$trailing, c(FALSE, TRUE, FALSE, FALSE, FALSE))
  expect_identical(result$sep, c(", ", " to ", NA, NA, ", "))
  expect_length(fn(character())$estimate, 0L)
})

test_that("interval suffix trimming handles long malformed annotation runs", {
  text <- paste0("2 (1, 3)", strrep("*", 25000L), "annotation")
  elapsed <- system.time(parsed <- .ci_extract(text))[["elapsed"]]
  expect_lt(elapsed, 2)
  expect_identical(parsed$valid, TRUE)
  expect_identical(parsed$trailing, TRUE)
  good <- .ci_extract(c("2 (1, 3) **. *", "2 (1, 3) **. suffix", "2 (1, 3)\u3000**"))
  expect_identical(good$trailing, c(FALSE, TRUE, FALSE))
})

test_that("significance output skips rebuilding parsed confidence intervals", {
  x <- c(null = "0 (-1, 1)", nonnull = "2 (1, 3)", missing = NA_character_)
  fn <- stat_ci_parse
  env <- new.env(parent = environment(fn))
  rebuilt <- 0L
  env$sprintf <- function(fmt, ...) {
    if (identical(fmt, "%.*f")) rebuilt <<- rebuilt + 1L
    base::sprintf(fmt, ...)
  }
  environment(fn) <- env
  expected <- stat_pval(stat_ci_parse(x, exp = FALSE, output = "p"))
  actual <- fn(x, exp = FALSE, output = "p_star")
  expect_identical(rebuilt, 0L)
  expect_identical(actual, expected)
  expect_identical(names(actual), names(x))
  expect_error(fn("-1 (-2, 0)", digits = 8190L, exp = FALSE, output = "p_star"),
    "digits.*8192-byte")
})

test_that("interval whitespace preprocessing handles long interior runs", {
  fn <- .ci_extract
  env <- new.env(parent = environment(fn))
  trims <- 0L
  env$trimws <- function(x, ...) {
    if (any(nchar(x) > 4000L, na.rm = TRUE)) trims <<- trims + 1L
    base::trimws(x, ...)
  }
  environment(fn) <- env
  padding <- strrep(" ", 12000L)
  x <- c(paste0("invalid", padding, "suffix"),
    paste0("2 (1, 3)", padding, "annotation"), "\u00a0\u2003 2 [1 to 3]\u00a0",
    "2 (1, 3) **. \n", "2 (1, 3)\n continuation", NA_character_)
  parsed <- fn(x)
  expect_identical(trims, 0L)
  expect_identical(parsed$valid, c(FALSE, TRUE, TRUE, TRUE, TRUE, FALSE))
  expect_identical(parsed$trailing, c(FALSE, TRUE, FALSE, FALSE, TRUE, FALSE))
  expect_equal(parsed$estimate, c(NA, 2, 2, 2, 2, NA))
})

test_that("CI diagnostics skip trimming full strings", {
  forbid_full_trim <- function(x, ...) {
    if (any(nchar(x) > 1000L, na.rm = TRUE)) stop("CI diagnostics trimmed a full input")
    base::trimws(x, ...)
  }
  parser <- stat_ci_parse
  formatter <- stat_ci
  environment(parser) <- list2env(list(trimws = forbid_full_trim), parent = environment(parser))
  environment(formatter) <- list2env(list(trimws = forbid_full_trim), parent = environment(formatter))
  padding <- strrep(" ", 12000L)
  input <- c(ok = paste0("2", padding, "(1, 3)"), blank = "\u00a0\n", absent = NA,
             malformed = paste0("no", padding, "interval"))
  expect_warning(parsed <- parser(input, output = "ci", exp = FALSE), "1 element could not be parsed")
  expect_warning(formatted <- formatter(input, sep = ", "), "1 element could not be parsed")
  expect_identical(parsed[1L], c(ok = "2 (1, 3)"))
  expect_identical(formatted, parsed)
})

test_that("interval-only output skips normal tail probabilities", {
  fn <- stat_ci_parse
  env <- new.env(parent = environment(fn))
  env$pnorm <- function(...) stop("calculated an unused p-value")
  environment(fn) <- env
  x <- c(first = "2.00 (1.00, 3.00)", second = "1.00 [0.50, 1.50]")
  expect_identical(fn(x, output = "ci", exp = FALSE, level = .9),
                   stat_ci_parse(x, output = "ci", exp = FALSE, level = .9))
})

test_that("mixed parsed intervals format only valid endpoints", {
  fn <- stat_ci_parse
  env <- new.env(parent = environment(fn))
  env$sprintf <- function(fmt, ...) {
    if (identical(fmt, "%.*f") && length(list(...)[[2L]]) > 2L) stop("formatted invalid endpoints")
    base::sprintf(fmt, ...)
  }
  environment(fn) <- env
  x <- c("2.00 (1.00, 3.00)", rep(NA_character_, 25L), "", "1.00 [0.50, 1.50]")
  for (output in c("ci", "ci_p", "ci_star", "p", "p_star")) {
    expect_identical(fn(x, output, exp = FALSE), stat_ci_parse(x, output, exp = FALSE))
  }
})

test_that("empty interval sets skip normal quantile calculations", {
  fn <- stat_ci_parse
  env <- new.env(parent = environment(fn))
  env$qnorm <- function(...) stop("computed a quantile with no valid intervals")
  environment(fn) <- env
  x <- c(blank = "", missing = NA_character_)
  for (output in c("ci", "ci_p", "ci_star", "p", "p_star")) {
    expect_identical(fn(x, output, exp = FALSE), stat_ci_parse(x, output, exp = FALSE))
  }
  expect_warning(out <- fn(c("Reference", ""), "p", exp = FALSE), "could not be parsed")
  expect_identical(out, c(NA_real_, NA_real_))
})

test_that("unchanged CI strings skip inference work while keeping precision", {
  fn <- stat_ci_parse
  env <- new.env(parent = environment(fn))
  env$qnorm <- function(...) stop("calculated an unused standard error")
  environment(fn) <- env
  x <- stats::setNames(c("2 (1, 3)", "1.25 [1.00, 1.50]", NA), c("first", "second", "third"))
  expect_identical(fn(x, output = "ci", exp = FALSE), x)
  expect_identical(fn(x, output = "ci", exp = FALSE, level = .95),
    stats::setNames(c("2.0 (1.0, 3.0)", "1.25 [1.00, 1.50]", NA), names(x)))
})

test_that("CI parsing skips token extraction when no rows match", {
  fn <- .ci_extract
  env <- new.env(parent = environment(fn))
  env$.parse_decimal_tokens <- function(...) stop("extracted tokens from empty matches")
  environment(fn) <- env
  for (x in list(character(), c(NA, "", "unparsed", "1-2"))) {
    out <- fn(x)
    expect_identical(out$valid, rep(FALSE, length(x)))
    expect_identical(out$digits, rep(2L, length(x)))
    expect_identical(out$trailing, rep(FALSE, length(x)))
    expect_identical(out$unit, matrix(NA_real_, length(x), 3L))
  }
})

test_that("sparsely repeated CI strings skip full deduplication", {
  fn <- .ci_extract
  env <- new.env(parent = environment(fn))
  env$unique <- function(x, ...) {
    if (length(x) > 1024L) stop("hashed the full near-unique interval vector")
    base::unique(x, ...)
  }
  environment(fn) <- env
  n <- 4100L
  x <- sprintf("%d (%d, %d)", seq_len(n), seq_len(n) - 1L, seq_len(n) + 1L)
  sampled <- seq.int(1L, n, length.out = 1024L)
  x[sampled[2L]] <- x[sampled[1L]]
  x[3L] <- NA_character_
  expect_identical(fn(x), .ci_extract(x))
  expect_identical(fn(x)$estimate[sampled[1:2]], rep(1, 2L))
})

test_that("tiny positive confidence levels retain finite inferred p-values", {
  level <- 1e-20
  z <- sqrt(pi / 2) * level
  se <- 1 / stats::qnorm(.975)
  x <- c(positive = "1e-30 (-1, 1)", negative = "-1e-30 (-1, 1)")
  expected <- rep(2 * stats::pnorm(-1e-30 / (z * se * se)), 2L)
  expect_equal(stat_ci_parse(x, output = "p", exp = FALSE, level = level),
               stats::setNames(expected, names(x)), tolerance = 1e-13)
  expect_identical(stat_ci_parse("0 (-1, 1)", output = "p", exp = FALSE, level = level), 1)
})

test_that("linear interval asymmetry survives large common offsets", {
  x <- "1000000000000000.0000 (999999999999999.8750, 1000000000000000.2500)"
  expect_warning(out <- stat_ci_parse(x, exp = FALSE, level = .9, digits = 4),
                 "not symmetric")
  expect_identical(out, x)
  symmetric <- "1000000000000000.0000 (999999999999999.7500, 1000000000000000.2500)"
  expect_no_warning(stat_ci_parse(symmetric, exp = FALSE, level = .9, digits = 4))
})

test_that("linear confidence checks bypass log-scale asymmetry", {
  x <- c("2.00 (1.00, 3.00)", "2.00 (3.00, 5.00)", "0 (-1, 1)")
  expected <- suppressWarnings(stat_ci_parse(x, exp = FALSE, output = "p"))
  fn <- .ci_scale
  env <- new.env(parent = environment(fn))
  env$log <- function(...) stop("computed log asymmetry for a linear interval")
  environment(fn) <- env
  testthat::local_mocked_bindings(.ci_scale = fn, .package = "UtilsR")
  expect_warning(actual <- stat_ci_parse(x, exp = FALSE, output = "p"), "invalid")
  expect_identical(actual, expected)
})

test_that("interval dash normalization visits only strings with Unicode dashes", {
  x <- c(rep("0 (-1, 1)", 500L), "\u20131 (\u20132 to 0)", "1 (0\u20132)", NA)
  expected <- .ci_extract(x)
  fn <- .ci_extract
  env <- new.env(parent = environment(fn))
  env$gsub <- function(pattern, replacement, x, ...) {
    if (grepl("\u2013", pattern, fixed = TRUE) && length(x) > 2L)
      stop("rewrote Unicode dashes in ASCII intervals")
    base::gsub(pattern, replacement, x, ...)
  }
  environment(fn) <- env
  expect_identical(fn(x), expected)
  expect_true(all(expected$valid[501:502]))
})

test_that("interval formatters isolate malformed text encodings", {
  for (encoding in c("UTF-8", "bytes")) {
    bad <- rawToChar(as.raw(255L))
    Encoding(bad) <- encoding
    x <- c(good = "1 (0, 2)", bad = bad, blank = "", missing = NA_character_)
    expect_warning(out <- stat_ci_parse(x, exp = FALSE, digits = 2), "1 element.*could not")
    expect_identical(out[["good"]], "1.00 (0.00, 2.00)")
    expect_identical(out[["bad"]], bad)
    expect_warning(p <- stat_ci_parse(x, exp = FALSE, output = "p"), "1 element.*could not")
    expect_true(is.finite(p[["good"]]))
    expect_true(is.na(p[["bad"]]))
    expect_warning(formatted <- stat_ci(x, digits = 2), "1 element.*could not")
    expect_identical(formatted[["bad"]], bad)
  }
})

test_that("CI with p-values assembles the decimal separator directly", {
  x <- c(strong = "9.0 (8.0, 10.0)", weak = "0 (-1, 1)", missing = NA_character_, bad = "text")
  expected <- suppressWarnings(stat_ci_parse(x, exp = FALSE, output = "ci_p"))
  fn <- stat_ci_parse
  env <- new.env(parent = environment(fn))
  env$sub <- function(pattern, replacement, x, ...) {
    if (identical(pattern, "=<")) stop("rewrote complete CI strings to attach the p-value")
    base::sub(pattern, replacement, x, ...)
  }
  environment(fn) <- env
  actual <- suppressWarnings(fn(x, exp = FALSE, output = "ci_p"))
  expect_identical(actual, expected)
  expect_match(actual[["strong"]], "p<0.001", fixed = TRUE)
  expect_match(actual[["weak"]], "p=1.000", fixed = TRUE)
})

test_that("ratio confidence checks bypass linear asymmetry", {
  x <- c("2.00 (1.00, 4.00)", "1 (0, 2)", "9 (3, 27)", NA)
  expected <- suppressWarnings(stat_ci_parse(x, exp = TRUE, output = "p"))
  fn <- .ci_scale
  env <- new.env(parent = environment(fn))
  env$abs <- function(x) {
    if (identical(substitute(x), quote((hi - est) - (est - lo))))
      stop("computed additive asymmetry for a ratio interval")
    base::abs(x)
  }
  environment(fn) <- env
  local_mocked_bindings(.ci_scale = fn, .package = "UtilsR")
  expect_warning(actual <- stat_ci_parse(x, exp = TRUE, output = "p"), "invalid")
  expect_identical(actual, expected)
})

test_that("unparsed confidence intervals skip scale inference", {
  testthat::local_mocked_bindings(.ci_scale = function(...) stop("inferred scales without valid intervals"))
  d <- c(a = NA_character_, b = "", c = "not an interval")
  expect_warning(actual <- stat_ci_parse(d, output = "p"), "could not be parsed")
  expect_identical(actual, c(a = NA_real_, b = NA_real_, c = NA_real_))
  expect_warning(actual <- stat_ci_parse(d, output = "ci"), "could not be parsed")
  expect_identical(actual, d)
  expect_identical(stat_ci_parse(c(a = NA_character_, b = ""), output = "p_star"),
    c(a = NA_character_, b = NA_character_))
})

test_that("nearby confidence interval endpoints skip redundant logarithms", {
  estimate <- c(1.1, 1.2, 1.3)
  lower <- estimate/1.1
  upper <- estimate*1.1
  unit <- matrix(.001, length(estimate), 3L)
  entries <- list(estimate, lower, upper, unit, TRUE, rep(TRUE, length(estimate)))
  expected <- do.call(.ci_scale, entries)
  fn <- .ci_scale
  env <- new.env(parent = environment(fn))
  env$log <- function(...) stop("computed unnecessary logarithms of nearby endpoints")
  environment(fn) <- env
  expect_identical(do.call(fn, entries), expected)
})

test_that("repeated confidence intervals share tuple scale diagnostics", {
  at <- rep(1:4, 600)
  est <- c(2, 0, 3, NA_real_)[at]
  lo <- c(1, -1, 1, NA_real_)[at]
  hi <- c(4, 1, 5, NA_real_)[at]
  unit <- matrix(rep(c(0.1, 0.01, 0.1)[rep(1:3, each = length(at))], 1), ncol = 3)
  valid <- !is.na(est)
  fn <- with_test_bindings(.ci_scale, log = function(x, ...) {
    if (length(x) > 8L) stop("repeated interval logarithms")
    base::log(x, ...)
  }, log1p = function(x) {
    if (length(x) > 8L) stop("repeated interval logarithms")
    base::log1p(x)
  })
  for (exponentiate in list("auto", TRUE, FALSE))
    expect_identical(fn(est, lo, hi, unit, exponentiate, valid),
      .ci_scale(est, lo, hi, unit, exponentiate, valid))
})

test_that("symmetric intervals skip unused asymmetric half widths", {
  x <- c("1.00 (0.00, 2.00)", "3.00 (1.00, 5.00)")
  expected <- stat_ci_parse(x, exp = FALSE, output = "p")
  fn <- with_test_bindings(stat_ci_parse, ifelse = function(test, yes, no) {
    if (identical(substitute(test), quote(e_s > 0))) stop("unused asymmetric half width")
    base::ifelse(test, yes, no)
  })
  expect_identical(fn(x, exp = FALSE, output = "p"), expected)
})

test_that("difference intervals skip empty log scale assignments", {
  x <- c("1.00 (0.00, 2.00)", "3.00 (1.00, 5.00)")
  expected <- stat_ci_parse(x, exp = FALSE, output = "p")
  fn <- with_test_bindings(stat_ci_parse, "[<-" = function(x, i, ..., value) {
    if (identical(x, c(1, 3)) && is.logical(i) && !any(i))
      stop("empty difference log assignment")
    base::"[<-"(x, i, ..., value = value)
  })
  expect_identical(fn(x, exp = FALSE, output = "p"), expected)
})

test_that("ordinary intervals skip absent tight interval restoration", {
  x <- c("1.00 (0.00, 2.00)", "3.00 (1.00, 5.00)")
  expected <- stat_ci_parse(x, exp = FALSE, output = "p")
  fn <- with_test_bindings(stat_ci_parse, "[<-" = function(x, i, ..., value) {
    if (identical(substitute(i), quote(tight)) && !length(i))
      stop("empty tight interval restoration")
    base::"[<-"(x, i, ..., value = value)
  })
  expect_identical(fn(x, exp = FALSE, output = "p"), expected)
})

test_that("finite confidence interval captures avoid complete validity slices", {
  x <- c("1.0 (0.0, 2.0)", "3.0 (1.0, 5.0)")
  expected <- .ci_extract(x)
  fn <- with_test_bindings(.ci_extract, "[" = function(x, i, ...) {
    if (!missing(i) && identical(substitute(x), quote(hit)) && is.logical(i) &&
        length(i) && all(i)) stop("complete capture validity slice")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  expect_identical(fn(x), expected)
  partly <- c(x, "1 (0, 1e9999)")
  expect_identical(fn(partly), .ci_extract(partly))
})

test_that("unparsed interval counts reuse normally encoded strings", {
  text <- c("unparsed", "", " \t ", NA_character_, "another")
  fn <- with_test_bindings(.ci_unparsed_count, "[" = function(x, i, ...) {
    if (identical(x, text) && is.logical(i) && all(i)) stop("complete encoding row slice")
    base::"["(x, i, ...)
  })
  expect_equal(fn(text), 2)
})

test_that("complete confidence interval p values bypass validity reallocation", {
  x <- c(a = "1.00 (0.00, 2.00)", b = "3.00 (1.00, 5.00)")
  fn <- with_test_bindings(stat_ci_parse, ifelse = function(test, yes, no) {
    if (identical(substitute(test), quote(valid)) && all(test))
      stop("reshaped complete CI probabilities")
    base::ifelse(test, yes, no)
  })
  expect_identical(fn(x, exp = FALSE, output = "p"), stat_ci_parse(x, exp = FALSE, output = "p"))
  mixed <- c(x, missing = NA_character_)
  expect_identical(fn(mixed, exp = FALSE, output = "p"), stat_ci_parse(mixed, exp = FALSE, output = "p"))
})

test_that("linear confidence intervals skip the log proximity pass", {
  input <- rep("0.2 (0.1, 0.3)", 70L)
  expected <- stat_ci_parse(input, output = "p", exp = FALSE)
  fn <- stat_ci_parse
  env <- new.env(parent = environment(fn))
  env$pmax <- function(...) stop("computed log proximity for linear intervals")
  environment(fn) <- env
  expect_identical(fn(input, output = "p", exp = FALSE), expected)
})

test_that("asymmetric confidence widths touch only affected intervals", {
  input <- c(rep("0.2 (0.1, 0.3)", 80L), "0.2 (0.17, 0.5)", "-0.2 (-0.5, -0.17)")
  expected <- suppressWarnings(stat_ci_parse(input, output = "p", exp = FALSE))
  fn <- stat_ci_parse
  env <- new.env(parent = environment(fn))
  env$ifelse <- function(test, yes, no) {
    if (identical(substitute(test), quote(e_s > 0)) && length(test) == length(input))
      stop("calculated asymmetric widths for symmetric intervals")
    base::ifelse(test, yes, no)
  }
  environment(fn) <- env
  expect_warning(actual <- fn(input, output = "p", exp = FALSE), "not symmetric")
  expect_identical(actual, expected)
})

test_that("ordinary confidence intervals use a scalar working scale", {
  input <- rep(c("0.2 (0.1, 0.3)", "-0.2 (-0.3, -0.1)"), 80L)
  expected <- stat_ci_parse(input, output = "ci_p", exp = FALSE, level = .80)
  fn <- stat_ci_parse
  env <- new.env(parent = environment(fn))
  env$rep <- function(x, times, ...) {
    if (identical(x, 1) && !missing(times) && times == length(input))
      stop("allocated a full unit working scale")
    if (missing(times)) base::rep(x, ...) else base::rep(x, times, ...)
  }
  environment(fn) <- env
  expect_identical(fn(input, output = "ci_p", exp = FALSE, level = .80), expected)
})

test_that("CI suffix rechecks only text with a terminal dot", {
  ci <- c("2 (1, 3) **. *", "2 (1, 3) **. suffix", rep("2 (1, 3)\u3000**", 60L), NA)
  fn <- .ci_extract
  env <- new.env(parent = environment(fn))
  calls <- 0L
  env$sub <- function(pattern, replacement, x, ...) {
    if (startsWith(pattern, "(?<![*") && length(x) == length(ci)) {
      calls <<- calls + 1L
      if (calls > 1L) stop("retrimmed confidence interval text without dots")
    }
    base::sub(pattern, replacement, x, ...)
  }
  environment(fn) <- env
  expect_identical(fn(ci), .ci_extract(ci))
})

test_that("CI parser skips extracting absent trailing text", {
  ci <- c(rep("2 (1, 3)", 100L), "2 (1, 3) extra", "\u22122 [\u22123, \u22121]", "bad", NA)
  expected <- .ci_extract(ci)
  fn <- .ci_extract
  env <- new.env(parent = environment(fn))
  env$substring <- function(text, first, last = 1000000L) {
    if (missing(last) && length(text) > 1L) stop("extracted an empty suffix for complete intervals")
    base::substring(text, first, last)
  }
  environment(fn) <- env
  expect_identical(fn(ci), expected)
  expect_identical(which(expected$trailing), 101L)
})

test_that("CI precision extracts exponents only on scientific tokens", {
  x <- c(rep("2.00 (1.0, 3.000)", 100L), "2.1e-3 (1e-3, 3.00e-3)")
  fn <- .ci_extract
  env <- new.env(parent = environment(fn))
  env$sub <- function(pattern, replacement, x, ...) {
    if (identical(pattern, "^.*[eE]") && length(x) > 1L)
      stop("extracted exponents from ordinary decimal tokens")
    base::sub(pattern, replacement, x, ...)
  }
  environment(fn) <- env
  expected <- .ci_extract(x)
  expect_identical(fn(x), expected)
  expect_identical(as.integer(tail(expected$digits, 1L)), 5L)
})

test_that("CI scale probes and classification share rounding unit columns", {
  estimate <- seq(1, 4, length.out = 1100L)
  unit <- matrix(.001, nrow = length(estimate), ncol = 3L)
  fn <- .ci_scale
  env <- new.env(parent = environment(fn))
  accesses <- integer(3L)
  env[["["]] <- function(x, i, j, ...) {
    if (is.matrix(x) && missing(i) && !missing(j)) {
      accesses[j] <<- accesses[j] + 1L
      if (accesses[j] > 1L) stop("materialized a rounding unit column twice")
      return(base::"["(x, , j, ...))
    }
    if (missing(j)) base::"["(x, i, ...) else base::"["(x, i, j, ...)
  }
  environment(fn) <- env
  args <- list(estimate, estimate - .1, estimate + .2, unit, "auto", rep(TRUE, length(estimate)))
  expect_identical(do.call(fn, args), do.call(.ci_scale, args))
  expect_identical(accesses, rep(1L, 3L))
})

test_that("CI P-value stars keep invalid and missing intervals without remasking", {
  fn <- stat_ci_parse
  env <- new.env(parent = environment(fn))
  env$ifelse <- function(test, yes, no) {
    if (is.call(substitute(yes)) && identical(substitute(yes)[[1L]], quote(stat_pval)))
      stop("masked an already missing P-value twice")
    base::ifelse(test, yes, no)
  }
  environment(fn) <- env
  x <- c(a = "2.00 (1.00, 3.00)", bad = "2.00 (3.00, 4.00)", absent = NA, null = "0.00 (-1.00, 1.00)")
  expect_warning(out <- fn(x, output = "p_star", exp = FALSE), "invalid")
  expect_warning(p <- stat_ci_parse(x, output = "p", exp = FALSE), "invalid")
  expect_identical(out, stat_pval(p, map_signif = c("***" = .001, "**" = .01, "*" = .05)))
})

test_that("forced linear confidence intervals skip logarithmic eligibility", {
  fn <- with_test_bindings(.ci_scale, ">" = function(x, y) {
    if (identical(substitute(x), quote(lo)) && identical(y, 0))
      stop("computed logarithmic eligibility for linear intervals")
    base::">"(x, y)
  })
  unit <- matrix(.01, 4L, 3L)
  expect_identical(fn(c(-3, .5, 2, NA), c(-4, .1, 3, NA), c(-2, 1, 4, NA),
                      unit, FALSE, c(TRUE, TRUE, TRUE, FALSE)),
                   list(is_exp = rep(FALSE, 4L), invalid = c(FALSE, FALSE, TRUE, FALSE),
                        ambiguous = rep(FALSE, 4L), asymmetric = rep(FALSE, 4L)))
})

test_that("log confidence interval scoring extracts each positive endpoint once", {
  fn <- .ci_scale
  hits <- 0L
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(hi)) && identical(substitute(i), quote(pos))) {
      hits <<- hits + 1L
      if (hits > 1L) stop("extracted positive endpoints more than once")
    }
    if (missing(i)) return(base::"["(x, , ...))
    base::"["(x, i, ...)
  }), parent = environment(fn))
  args <- list(c(.5, 1, -3, 1.25), c(.125, .9, -5, .1), c(2, 1.1, -1, 16),
               matrix(.001, 4L, 3L), "auto", rep(TRUE, 4L))
  expect_identical(do.call(fn, args), do.call(.ci_scale, args))
})

test_that("valid confidence intervals keep their existing eligibility mask", {
  fn <- with_test_bindings(stat_ci_parse, "!" = function(x) {
    if (identical(deparse(substitute(x)), "scale$invalid") && !any(x))
      stop("rebuilt CI eligibility with an empty invalidity mask")
    base::"!"(x)
  })
  data <- c("0.50 (0.25-0.75)", "-1.0 (-2.0,-0.0)", NA_character_)
  expect_identical(fn(data, exp = FALSE), stat_ci_parse(data, exp = FALSE))
  expect_warning(out <- fn(c(data, "9 (2, 3)"), exp = FALSE), "invalid")
  expect_identical(out[4L], "9 (2, 3)")
})

test_that("fully parsed confidence interval input bypasses malformed-row inspection", {
  x <- c("1.5 (1.0, 2.0)", "-2.0 [-2.5; -1.5]")
  fn <- with_test_bindings(stat_ci_parse, .ci_unparsed_count = function(text) {
    if (!length(text)) stop("inspected nonexistent malformed confidence intervals")
    .ci_unparsed_count(text)
  })
  expect_identical(fn(x, exp = FALSE, output = "p"), stat_ci_parse(x, exp = FALSE, output = "p"))
  expect_warning(out <- fn(c(x, "unparsed", NA), exp = FALSE, output = "p"), "1 element")
  expect_identical(out[3:4], rep(NA_real_, 2L))
})

test_that("automatic CI diagnostics scan logarithmic votes once", {
  fn <- .ci_scale
  scanned <- 0L
  environment(fn) <- list2env(list(any = function(..., na.rm = FALSE) {
    if (identical(substitute(list(...)), quote(list(log_wins)))) {
      scanned <<- scanned + 1L
      if (scanned > 1L) stop("rescanned confidence interval logarithmic votes")
    }
    base::any(..., na.rm = na.rm)
  }), parent = environment(fn))
  a <- list(c(1, 4, -2, 2), c(.5, 2, -3, 1), c(2, 8, -1, 4),
            matrix(.001, 4L, 3L), "auto", rep(TRUE, 4L))
  expect_identical(do.call(fn, a), do.call(.ci_scale, a))
  expect_identical(scanned, 1L)
})

test_that("complete interval captures reuse their original normalized text", {
  fn <- with_test_bindings(.ci_extract, "[" = function(x, i, ...) {
    if (!missing(i) && identical(substitute(x), quote(xs)) && identical(substitute(i), quote(hit)) &&
        length(i) == length(x)) stop("copied fully matched interval text")
    if (missing(i)) return(base::"["(x, , ...))
    base::"["(x, i, ...)
  })
  x <- c(" +1.00 [0.5, 2.0]", "\u22123.1 (\u22124.5; \u22122)", "2.1 (1.9 to 4.5)*")
  expect_identical(fn(x), .ci_extract(x))
  expect_identical(fn(c(x, NA, "missing", "2 [1, 3)")),
                   .ci_extract(c(x, NA, "missing", "2 [1, 3)")))
})

test_that("CI parsing reuses final row validity across output preparation", {
  x <- c(a = "1.20 (0.90, 1.50)", b = "-.2 [-.4; 0.0]")
  fn <- stat_ci_parse
  count <- 0L
  environment(fn) <- list2env(list(all = function(..., na.rm = FALSE) {
    if (identical(substitute(list(...)), quote(list(valid)))) {
      count <<- count + 1L
      if (count > 2L) stop("rescanned valid interval rows after the scale check")
    }
    base::all(..., na.rm = na.rm)
  }), parent = environment(fn))
  for (value in list(x, c(x, absent = NA_character_))) {
    count <- 0L
    expect_identical(fn(value, exp = FALSE, output = "ci_p"),
                     stat_ci_parse(value, exp = FALSE, output = "ci_p"))
  }
})

test_that("fully matched interval and probability text uses complete computed rows", {
  x <- c(a = "50 (49, 51)", b = "0.0 (-.5, .5)", c = "1.5 (0.0, 3.0)")
  fn <- with_test_bindings(stat_ci_parse, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(pval)) && identical(substitute(i), quote(valid)) && all(i))
      stop("resliced each probability for already complete intervals")
    if (missing(i)) return(base::"["(x, , ...))
    base::"["(x, i, ...)
  })
  for (value in list(x, c(x, absent = NA_character_))) {
    expect_identical(fn(value, exp = FALSE, output = "ci_p"),
                     stat_ci_parse(value, exp = FALSE, output = "ci_p"))
  }
})

test_that("complete starred confidence intervals keep the formatted labels directly", {
  x <- c(a = "1.10 (0.90, 1.30)", b = "-1.1 (-2.0, -.2)")
  fn <- with_test_bindings(stat_ci_parse, ifelse = function(test, yes, no) {
    if (identical(substitute(test), quote(valid)) && all(test))
      stop("allocated a selection vector for complete starred intervals")
    base::ifelse(test, yes, no)
  })
  for (value in list(x, c(x, absent = NA_character_))) {
    expect_identical(fn(value, exp = FALSE, output = "ci_star"),
                     stat_ci_parse(value, exp = FALSE, output = "ci_star"))
  }
})

test_that("undotted interval mantissas bypass fractional precision substitutions", {
  fn <- with_test_bindings(.ci_extract, sub = function(pattern, replacement, x, ...) {
    if (identical(pattern, "^[-+]?\\d*\\.?") && any(!grepl(".", x, fixed = TRUE)))
      stop("searched undotted interval tokens for decimal digits")
    base::sub(pattern, replacement, x, ...)
  })
  x <- c("1 (0, 2)", "1e2 (50, 2e2)", "+.5 (0.120, 1.)", "1E-10 (0, 2e-10)", NA)
  expect_identical(fn(x), .ci_extract(x))
  expect_identical(fn(x)[["digits"]], c(0, 0, 3, 10, 2))
})

test_that("routine linear interval scoring checks only instability candidates", {
  fn <- with_test_bindings(.ci_scale, is.finite = function(x) {
    if (identical(substitute(x), quote(est)) && length(x) > 10L)
      stop("scanned every CI estimate for the overflow fallback")
    base::is.finite(x)
  })
  x <- c(seq_len(30L), 0, NA_real_)
  lo <- c(seq_len(30L) - 1, -1.7e308, NA_real_)
  hi <- c(seq_len(30L) + 1, 1.7e308, NA_real_)
  args <- list(x, lo, hi, matrix(.005, length(x), 3L), FALSE, !is.na(x))
  expect_identical(do.call(fn, args), do.call(.ci_scale, args))
})

test_that("linear CI rescaling checks only candidate rows", {
  v <- c("2.3 (1.3, 3.3)", "3.1 (2.5, 3.7)", "-1.1 (-2.1, -0.1)")
  f <- with_test_bindings(stat_ci_parse, is.finite = function(x) {
    if (identical(substitute(x), quote(e_s)) && length(x) == length(v))
      stop("scanned every confidence interval for rescaling finiteness")
    base::is.finite(x)
  })
  expect_identical(f(v, output = "p", exp = FALSE),
                   stat_ci_parse(v, output = "p", exp = FALSE))
  extreme <- c(v, "5e307 (-1.1e308, 1.7e308)")
  expect_identical(suppressWarnings(f(extreme, output = "p", exp = FALSE)),
                   suppressWarnings(stat_ci_parse(extreme, output = "p", exp = FALSE)))
})

test_that("confidence z scores restore null values without a conditional result vector", {
  v <- c("0.00 (-0.3, 0.4)", "2.00 (2.0, 3.0)", "-0.4 (-0.8, 0.0)", NA_character_)
  f <- with_test_bindings(stat_ci_parse, ifelse = function(test, yes, no) {
    if (identical(substitute(test), quote(e_s == 0)))
      stop("selected every confidence interval z score with ifelse")
    base::ifelse(test, yes, no)
  })
  p <- suppressWarnings(f(v, output = "p", exp = FALSE))
  expect_identical(p, suppressWarnings(stat_ci_parse(v, output = "p", exp = FALSE)))
  expect_identical(p[[1L]], 1)
})

test_that("ordinary CI widths avoid raw endpoint overflow masks", {
  x <- c("1.3 (0.2, 2.4)", "2.2 (1.9, 3.3)", "-2.6 (-3.9, -0.4)")
  f <- with_test_bindings(stat_ci_parse, is.finite = function(x) {
    if (identical(substitute(x), quote(l)) && length(x) == 3L)
      stop("tested every ordinary CI width for raw endpoint finiteness")
    base::is.finite(x)
  })
  expect_identical(suppressWarnings(f(x, output = "p", exp = FALSE)),
                   suppressWarnings(stat_ci_parse(x, output = "p", exp = FALSE)))
  y <- "8e307 (-1e308, 1.7e308)"
  expect_identical(suppressWarnings(f(y, output = "p", exp = FALSE)),
                   suppressWarnings(stat_ci_parse(y, output = "p", exp = FALSE)))
})

test_that("complete linear confidence intervals restore endpoints directly", {
  x <- c("2.50 (1.40, 3.60)", "-0.40 (-1.70, 0.90)", "3.20 (2.10, 4.60)")
  f <- with_test_bindings(stat_ci_parse, ifelse = function(test, yes, no) {
    if (identical(substitute(test), quote(valid)) &&
        grepl("work_scale", paste(deparse(substitute(yes)), collapse = ""), fixed = TRUE))
      stop("selected adjusted complete linear bounds row by row")
    base::ifelse(test, yes, no)
  })
  expect_identical(suppressWarnings(f(x, level = .89, output = "ci", exp = FALSE)),
                   suppressWarnings(stat_ci_parse(x, level = .89, output = "ci", exp = FALSE)))
})

test_that("asymmetric confidence width does not scan stable endpoint vectors", {
  input <- rep(c("0.20 (-1.30, 0.25)", "2.00 (1.95, 3.60)"), 80L)
  fn <- with_test_bindings(stat_ci_parse, is.finite = function(x) {
    expr <- substitute(x)
    if (is.symbol(expr) && as.character(expr) %in% c("center", "lower", "upper") && length(x) == 160L)
      stop("scanned all asymmetric endpoints")
    base::is.finite(x)
  })
  expect_identical(suppressWarnings(fn(input, exp = FALSE, output = "p")),
    suppressWarnings(stat_ci_parse(input, exp = FALSE, output = "p")))
  extreme <- c(input[1:2], "1.00e308 (-1.00e308, 1.20e308)")
  expect_identical(suppressWarnings(fn(extreme, exp = FALSE, output = "p")),
    suppressWarnings(stat_ci_parse(extreme, exp = FALSE, output = "p")))
})

test_that("confidence probability underflow recovery only checks zero candidates", {
  input <- rep(c("0.2 (-0.4, 0.8)", "0.8 (0.6, 1.0)"), 60L)
  fn <- with_test_bindings(stat_ci_parse, is.finite = function(x) {
    if (identical(substitute(x), quote(z)) && length(x) == 120L)
      stop("checked finite z values for every confidence interval")
    base::is.finite(x)
  })
  expect_identical(fn(input, exp = FALSE, output = "p"),
    stat_ci_parse(input, exp = FALSE, output = "p"))
  extreme <- append(input[1:2], "3.90 (3.70, 4.10)")
  expect_identical(fn(extreme, exp = FALSE, output = "p"),
    stat_ci_parse(extreme, exp = FALSE, output = "p"))
})

test_that("nonzero interval values avoid empty signed zero replacement", {
  d <- c("1.2 (0.4, 2.6)", "2.3 (0.4, 4.0)")
  fn <- with_test_bindings(stat_ci_parse, "[<-" = function(x, i, ..., value) {
    if (identical(value, 0) && is.double(x) && !length(i))
      stop("assigned zero to an empty interval selection")
    base::"[<-"(x, i, ..., value = value)
  })
  expect_identical(fn(d), stat_ci_parse(d))
  expect_identical(fn("-0.0001 (-2, 4)", digits = 2), "0.00 (-2.00, 4.00)")
})

test_that("tight log confidence checks omit ordinary linear rows", {
  d <- c(rep(c("1.2 (-1.5, 3.9)", "2.1 (-0.4, 4.6)"), 80L), "2.00 (1.00, 4.00)")
  fn <- with_test_bindings(stat_ci_parse, pmax = function(..., na.rm = FALSE) {
    if (identical(substitute(list(...))[[2L]], quote(abs(l_s - e_s))))
      stop("compared linear confidence rows with tight log widths")
    base::pmax(..., na.rm = na.rm)
  })
  expect_identical(suppressWarnings(fn(d, output = "p")),
    suppressWarnings(stat_ci_parse(d, output = "p")))
})

test_that("confidence formatting validates detected precision from its extrema", {
  d <- rep(c("12 (10, 14)", "0.12 (-0.31, 0.55)", "1.2 (0.5, 1.9)"), 40L)
  fn <- with_test_bindings(stat_ci_parse, is.finite = function(x) {
    if (identical(substitute(x), quote(d)) && length(x) == 120L)
      stop("built a finiteness mask for confidence precision")
    base::is.finite(x)
  })
  expect_identical(fn(d, exp = FALSE), stat_ci_parse(d, exp = FALSE))
})

test_that("confidence conversion reuses stable trial endpoints", {
  input <- rep(c("2.00 (1.20, 2.80)", "4.00 (1.00, 4.10)"), 50L)
  fn <- with_test_bindings(stat_ci_parse, ifelse = function(test, yes, no) {
    if (identical(substitute(yes), quote(e_s - (e_s - l_s) * ratio)))
      stop("recomputed all adjusted confidence endpoints")
    base::ifelse(test, yes, no)
  })
  run <- function(f, x, level) suppressWarnings(f(x, exp = FALSE, level = level, output = "ci_p"))
  expect_identical(run(fn, input, 0.90), run(stat_ci_parse, input, 0.90))
  wide <- c(input[1:2], "1.00e308 (-1.00e308, 1.20e308)")
  expect_identical(run(fn, wide, 0.99), run(stat_ci_parse, wide, 0.99))
})

test_that("fully parsed confidence fields avoid scattering every row", {
  input <- setNames(c("2.0 (1.0, 3.0)", "0.10 [0.03 to 0.17]", "9 (8; 10)"), letters[1:3])
  f <- with_test_bindings(.ci_extract, "[<-" = function(x, i, ..., value) {
    if (is.double(x) && length(x) == 3L && all(is.na(x)) && length(i) == 3L)
      stop("scattered all parsed interval rows into preallocated columns")
    base::"[<-"(x, i, ..., value = value)
  })
  expect_identical(f(input)$estimate, c(2, .1, 9))
  expect_identical(f(input)$open, c("(", "[", "("))
  expect_identical(f(input)$digits, c(1, 2, 0))
  expect_identical(f(c(input, "invalid")), .ci_extract(c(input, "invalid")))
})

test_that("uniform interval precision groups repeated values directly", {
  x <- rep(c("3.120 (2.275, 4.010)", "8.024 (7.012, 9.025)"), 750L)
  expected <- stat_ci_parse(x, exp = FALSE, digits = 4L)
  make <- vctrs::new_data_frame
  local_mocked_bindings(new_data_frame = function(x = list(), ...) {
    if (identical(names(x), c("v", "d"))) stop("hashed a repeated constant precision column")
    make(x, ...)
  }, .package = "vctrs")
  expect_identical(stat_ci_parse(x, exp = FALSE, digits = 4L), expected)
})

test_that("positive confidence intervals reuse log scale inputs", {
  fn <- with_test_bindings(.ci_scale, `[` = function(x, i, ...) {
    if (identical(substitute(i), quote(pos))) stop("subset a completely positive interval column")
    base::`[`(x, i, ...)
  })
  est <- c(1, 2, 3, 0.7)
  lo <- c(0.5, 1, 1, 0.2)
  hi <- c(2, 7, 4, 1.3)
  unit <- matrix(0.01, length(est), 3L)
  expected <- .ci_scale(est, lo, hi, unit, "auto", rep(TRUE, length(est)))
  expect_identical(fn(est, lo, hi, unit, "auto", rep(TRUE, length(est))), expected)
})

test_that("mismatched brackets skip decimal conversion", {
  fn <- with_test_bindings(.ci_extract, .parse_decimal_tokens = function(text) {
    if ("999" %in% text) stop("converted a rejected bracket row")
    .parse_decimal_tokens(text)
  })
  x <- c("999 (0, 1]", "2.0 [1, 3]", NA, "4 (3, 5) extra")
  got <- fn(x)
  expect_identical(got$estimate, c(NA_real_, 2, NA_real_, 4))
  expect_identical(got$valid, c(FALSE, TRUE, FALSE, TRUE))
  expect_identical(got$trailing, c(FALSE, FALSE, FALSE, TRUE))
  expect_identical(fn("999 [0, 1)"), .ci_extract("999 [0, 1)"))
})

test_that("interval scale detection skips log work for wholly nonpositive bounds", {
  fn <- with_test_bindings(.ci_scale, log1p = function(...) {
    stop("computed a log ratio without eligible intervals")
  })
  est <- c(0, -4, -1, NA_real_)
  low <- c(-2, -5, -2, NA_real_)
  high <- c(2, -1, -1, NA_real_)
  units <- matrix(0.01, 4L, 3L)
  valid <- c(TRUE, TRUE, TRUE, FALSE)
  apply <- function(f, scale) f(est, low, high, units, scale, valid)
  expect_identical(apply(fn, "auto"), apply(.ci_scale, "auto"))
  expect_identical(apply(fn, TRUE), apply(.ci_scale, TRUE))
  expect_identical(apply(fn, TRUE)$invalid, c(TRUE, TRUE, TRUE, FALSE))
})

test_that("complete ratio interval inference uses full logarithm inputs", {
  x <- c("2.00 (1.00, 4.00)", "3.00 (1.00, 9.00)", "0.50 (0.25, 1.00)")
  fn <- with_test_bindings(stat_ci_parse, `[` = function(x, i, ...) {
    if (identical(substitute(i), quote(exp_rows)) && length(i) == length(x))
      stop("gathered an entire ratio interval column")
    base::`[`(x, i, ...)
  })
  expect_identical(fn(x, exp = TRUE, output = "p"), stat_ci_parse(x, exp = TRUE, output = "p"))
  expect_identical(fn(x, exp = TRUE, output = "ci", level = 0.8),
                   stat_ci_parse(x, exp = TRUE, output = "ci", level = 0.8))
})

test_that("ordinary intervals do not compute absent tight logarithms", {
  fn <- with_test_bindings(stat_ci_parse, log1p = function(x) {
    if (!length(x)) stop("computed logarithms with no tight interval rows")
    base::log1p(x)
  })
  for (x in list(c("1.00 (0.00, 2.00)", "3.00 (1.00, 5.00)"),
                 c("1.00000000001 (1.00000000000, 1.00000000002)", "2 (1, 4)"))) {
    expect_identical(fn(x, exp = startsWith(x[[1L]], "1.000"),
                        output = "p"), stat_ci_parse(x, exp = startsWith(x[[1L]], "1.000"), output = "p"))
  }
})

test_that("parsed finite intervals skip full component finiteness flags", {
  x <- sprintf("%d (%d,%d)", 2:8, 1:7, 3:9)
  fn <- with_test_bindings(.ci_extract, is.finite = function(x) {
    if (length(x) > 1L) stop("computed full finite flags for parsed intervals")
    base::is.finite(x)
  })
  expect_identical(fn(x), .ci_extract(x))
  expect_identical(.ci_extract(c(x, "1e309 (0,2)"))$valid, c(rep(TRUE, length(x)), FALSE))
})

test_that("ordinary rounded CI values avoid zero flag allocation", {
  f <- with_test_bindings(stat_ci_parse, which = function(x, ...) {
    if (identical(substitute(x), quote(v == 0))) stop("flagged zero in a positive CI component")
    base::which(x, ...)
  })
  x <- c("2.50 (1.30,3.50)", "9.00 (7.80,10.20)")
  expect_identical(f(x, output = "ci"), stat_ci_parse(x, output = "ci"))
})

test_that("near ratio CI components use their relative extrema", {
  fn <- with_test_bindings(.ci_scale, abs = function(x) {
    if (identical(substitute(x), quote(relative)) && all(base::abs(x) < .5))
      stop("allocated row flags for uniformly close CI ratios")
    base::abs(x)
  })
  est <- c(1.02, 1.2, 2, 3.5)
  lo <- est * .95
  hi <- est * 1.05
  args <- list(est, lo, hi, matrix(.01, 4L, 3L), TRUE, rep(TRUE, 4L))
  expect_identical(do.call(fn, args), do.call(.ci_scale, args))
})

test_that("parsed precision reuses its upper bound before the P-only return", {
  f <- with_test_bindings(stat_ci_parse, ">" = function(e1, e2) {
    if (identical(substitute(e1), quote(d)) && identical(e2, 7881L) && length(e1) > 1L)
      stop("built a high precision mask before returning P-values")
    base::">"(e1, e2)
  })
  x <- c("2.0 (1.0,3.0)", "3.00 (2.00,4.00)", "5.00 (4.00,6.00)")
  for (output in c("p", "p_star"))
    expect_identical(f(x, output = output, exp = FALSE), stat_ci_parse(x, output = output, exp = FALSE))
})

test_that("anchored interval parsing reuses the known match origin", {
  fn <- with_test_bindings(.ci_extract, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(matched))) stop("unnecessary [ in .ci_extract")
    base::`[`(x, i, ...)
  })
  x <- c("0.2 (0.1, 0.3)", "4 [2 to 8] after", "invalid", "8 [6, 9) wrong")
  parsed <- fn(x)
  expect_identical(parsed$valid, c(TRUE, TRUE, FALSE, FALSE))
  expect_identical(parsed$trailing, c(FALSE, TRUE, FALSE, FALSE))
  expect_identical(parsed$estimate, c(.2, 4, NA_real_, NA_real_))
})

test_that("repeated identical confidence intervals reuse a single parse index", {
  fn <- with_test_bindings(.ci_extract, "match" = function(x, table, ...) {
    if (length(table) == 1L && length(x) > 1024L) stop("unnecessary match in .ci_extract")
    base::match(x, table, ...)
  })
  x <- "0.2 [0.1, 0.7]"
  out <- fn(rep(x, 1200L))
  one <- fn(x)
  expect_identical(out$estimate, rep(one$estimate, 1200L))
  expect_identical(out$unit, one$unit[rep.int(1L, 1200L), , drop = FALSE])
  expect_identical(out$trailing, rep(FALSE, 1200L))
})

test_that("repeated identical interval components select their first row directly", {
  fn <- with_test_bindings(.ci_scale, "match" = function(x, table, ...) {
    if (length(x) == 1L && length(table) > 1024L) stop("unnecessary match in .ci_scale")
    base::match(x, table, ...)
  })
  unit <- matrix(.01, 1056L, 3L)
  out <- fn(rep(2, 1056L), rep(1, 1056L), rep(4, 1056L), unit, "auto", rep(TRUE, 1056L))
  one <- fn(2, 1, 4, unit[1L, , drop = FALSE], "auto", TRUE)
  expect_identical(out, lapply(one, rep, times = 1056L))
})

test_that("valid positive intervals preserve the original invalidity flags", {
  fn <- with_test_bindings(.ci_scale, "|" = function(e1, e2) {
    if (identical(substitute(e1), quote(invalid)) && !any(e2))
      stop("recombined validity for entirely positive intervals")
    base::"|" (e1, e2)
  })
  unit <- matrix(.01, 2L, 3L)
  expect_identical(fn(c(2, 4), c(1, 2), c(4, 8), unit, TRUE, c(TRUE, TRUE))$invalid, c(FALSE, FALSE))
  expect_identical(fn(c(2, 4), c(1, 0), c(4, 8), unit, TRUE, c(TRUE, TRUE))$invalid, c(FALSE, TRUE))
})

test_that("constant parsed precision is shared by repeated formatted keys", {
  fn <- with_test_bindings(stat_ci_parse, "rep.int" = function(x, times) {
    if (identical(substitute(x), quote(d[[1L]]))) stop("unexpected rep.int in stat_ci_parse")
    base::rep.int(x, times)
  })
  candidates <- c("1.20 (0.90, 1.50)", "1.20 [0.90; 1.50]", "2.20 (1.90, 2.50)")
  x <- rep(candidates, 350L)
  expect_identical(fn(x, exp = FALSE), rep(stat_ci_parse(candidates, exp = FALSE), 350L))
  expect_identical(fn(x, exp = FALSE, digits = 7882L),
    rep(stat_ci_parse(candidates, exp = FALSE, digits = 7882L), 350L))
})

test_that("multi-key interval scaling tracks only observed representative IDs", {
  fn <- with_test_bindings(.ci_scale, "match" = function(x, table, ...) {
    if (identical(substitute(x), quote(seq_len(count))) && identical(substitute(table), quote(groups))) stop("unexpected match in .ci_scale")
    base::match(x, table, ...)
  })
  est <- rep(c(1, 2, 7), 600L)
  lo <- est - 0.2
  hi <- est + 0.3
  unit <- matrix(0.1, length(est), 3L)
  valid <- rep(TRUE, length(est))
  expect_identical(fn(est, lo, hi, unit, "auto", valid),
                   .ci_scale(est, lo, hi, unit, "auto", valid))
})

test_that("varying parsed precision tracks only observed format groups", {
  fn <- with_test_bindings(stat_ci_parse, "match" = function(x, table, ...) {
    if (identical(substitute(x), quote(seq_len(count))) && identical(substitute(table), quote(ids))) stop("unexpected match in stat_ci_parse")
    base::match(x, table, ...)
  })
  keys <- c("1.2 (0.9, 1.5)", "1.20 (0.90, 1.50)", "2.20 [1.90; 2.50]", "2.2 (1.9, 2.5)")
  x <- rep(keys, 400L)
  expect_identical(fn(x, exp = FALSE), rep(stat_ci_parse(keys, exp = FALSE), 400L))
})

test_that("interval parsing collects notation positions directly", {
  fn <- with_test_bindings(.ci_extract, "which" = function(x, ...) {
    if (identical(substitute(x), quote(grepl("[eE]", s)))) stop("unexpected which in .ci_extract")
    base::which(x, ...)
  })
  x <- c("12 (10, 14)", "2.5e-3 [1.4e-03; 3.90e-3]", "5e1 (4.e1, 7.3E1)", NA_character_)
  got <- fn(x)
  expect_identical(got, .ci_extract(x))
  expect_equal(got$digits, c(0, 5, 0, 2))
  expect_equal(got$unit[2L, ], c(1e-4, 1e-4, 1e-5))
})

test_that("complete interval widths need no exceptional positions", {
  fn <- with_test_bindings(stat_ci_parse, "is.finite" = function(x) {
    if (identical(substitute(x), quote(full)) && length(x) > 100L && all(base::is.finite(x))) stop("unexpected is.finite in stat_ci_parse")
    base::is.finite(x)
  })
  x <- rep(c("1.0 (0.5, 1.5)", "20.0 (10.0, 30.0)", "-0.2 (-1.2, 0.8)"), 70L)
  expect_identical(fn(x, exp = FALSE, output = "p"), stat_ci_parse(x, exp = FALSE, output = "p"))
  expect_equal(fn("0 (-1e308, 1e308)", exp = FALSE, output = "p"), 1)
})

test_that("standard confidence levels do not rebuild an unchanged interval", {
  fn <- with_test_bindings(stat_ci_parse, "qnorm" = function(p, ..., lower.tail = TRUE) {
    if (!lower.tail && isTRUE(abs(p - 0.025) < 1e-14)) stop("unexpected qnorm in stat_ci_parse")
    stats::qnorm(p, ..., lower.tail = lower.tail)
  })
  x <- c("1.03 (0.95, 1.11)", "2.419 (2.001, 2.835)", "-2.4 [-3.7, -1.1]",
    "1.0e308 (2e307, 1.78e308)", "1.0e-300 (0.2e-300, 1.8e-300)")
  expect_equal(fn(x, level = .95, output = "p", exp = FALSE),
    stat_ci_parse(x, output = "p", exp = FALSE), tolerance = 1e-14)
  expect_identical(fn(x, level = .90, output = "ci_p", exp = FALSE),
    stat_ci_parse(x, level = .90, output = "ci_p", exp = FALSE))
})

test_that("one parsed interval expands fields without creating row indices", {
  fn <- with_test_bindings(.ci_extract, "rep.int" = function(x, times) {
    if (identical(x, 1L) && times == 1400L) stop("unexpected rep.int in .ci_extract")
    base::rep.int(x, times)
  })
  for (token in c("3.25 [2.22, 4.3]", "", NA_character_)) {
    got <- fn(rep(token, 1400L))
    parsed <- .ci_extract(token)
    expect_identical(got$open, rep(parsed$open, 1400L))
    expect_identical(got$estimate, rep(parsed$estimate, 1400L))
    expect_equal(got$unit, parsed$unit[rep(1L, 1400L), , drop = FALSE])
    expect_identical(got, .ci_extract(rep(token, 1400L)))
  }
})

test_that("one exact interval tuple expands scale diagnostics without an ID vector", {
  fn <- with_test_bindings(.ci_scale, "as.integer" = function(x, ...) {
    if (identical(substitute(x), quote(groups)) && attr(x, "n") == 1L && length(x) > 1000L) stop("unexpected as.integer in .ci_scale")
    base::as.integer(x, ...)
  })
  n <- 1400L
  u <- matrix(.1, n, 3L)
  expect_identical(fn(rep(2, n), rep(1.2, n), rep(3.7, n), u, "auto", rep(TRUE, n)),
    .ci_scale(rep(2, n), rep(1.2, n), rep(3.7, n), u, "auto", rep(TRUE, n)))
})

test_that("complete relevelled ratio intervals restore endpoints without masks", {
  x <- c(first = "2.00 (1.00, 4.00)", second = "3.00 [1.50; 6.00]")
  fn <- with_test_bindings(stat_ci_parse, ifelse = function(test, yes, no) {
    if (identical(substitute(test), quote(is_exp)) ||
        identical(substitute(test), quote(valid))) stop("rebuilt complete ratio bounds")
    base::ifelse(test, yes, no)
  })
  expect_identical(fn(x, exp = TRUE, level = .90),
                   stat_ci_parse(x, exp = TRUE, level = .90))
  expect_equal(fn(x, exp = TRUE, level = .90, output = "p"),
               stat_ci_parse(x, exp = TRUE, level = .90, output = "p"))
  with_na <- c(NA_character_, x, "")
  expect_identical(stat_ci_parse(with_na, exp = TRUE, level = .90),
                   c(NA_character_, fn(x, exp = TRUE, level = .90), ""))
})

test_that("releveling intervals and probabilities calculates each width once", {
  x <- c(a = "0.2 (-1, 1.4)", b = "1.0 (-1.5, 3.5)")
  fn <- stat_ci_parse
  width_calls <- 0L
  environment(fn) <- list2env(list("-" = function(e1, e2) {
    if (identical(substitute(e1), quote(h)) && identical(substitute(e2), quote(l)))
      width_calls <<- width_calls + 1L
    if (missing(e2)) base::`-`(e1) else base::`-`(e1, e2)
  }), parent = environment(fn))
  expected <- stat_ci_parse(x, exp = FALSE, level = .90)
  expect_identical(fn(x, exp = FALSE, level = .90), expected)
  expect_identical(width_calls, 1L)
  width_calls <- 0L
  expect_equal(fn(x, exp = FALSE, level = .90, output = "p"),
               stat_ci_parse(x, exp = FALSE, level = .90, output = "p"))
  expect_identical(width_calls, 1L)
})

test_that("one-pass separator normalization retains notation and Unicode spacing", {
  fn <- with_test_bindings(.ci_extract, trimws = function(...) {
    stop("trimmed the captured separators in two passes")
  })
  x <- c("2 (1,\u00a03)", "2 [1 \u2003; 3]", "2 (1\u3000to\u202f3)",
         "2 (1~3)", "2 (1-3)", "2 (1 \u2013 3)", "2 (1\u2014 3)", "unknown")
  parsed <- fn(x)
  expect_identical(parsed$sep, c(", ", "; ", " to ", "~", "-", "\u2013", "\u2014", NA_character_))
  expect_identical(parsed$valid, c(rep(TRUE, 7L), FALSE))
})

test_that("high-precision probability output validates widths without building CI labels", {
  x <- c(a = "1 (0, 2)", b = NA_character_, c = "3 [2; 4]")
  fn <- with_test_bindings(stat_ci_parse, sprintf = function(fmt, ...) {
    if (identical(fmt, "%.*f")) stop("rendered an unused high-precision CI label")
    base::sprintf(fmt, ...)
  })
  for (output in c("p", "p_star")) {
    expect_identical(fn(x, output = output, digits = 8190L, exp = FALSE),
                     stat_ci_parse(x, output = output, digits = 2L, exp = FALSE))
    expect_error(fn("-1 (-2, 0)", output = output, digits = 8190L, exp = FALSE),
                 "8192-byte")
  }
  expect_no_warning(stat_ci_parse("1 (-0.0, 2)", output = "p", digits = 8190L, exp = FALSE))
})

test_that("probability-only intervals do not extract display styles", {
  fn <- stat_ci_parse
  env <- new.env(parent = environment(fn))
  seen <- logical()
  env$.ci_extract <- function(x, need_style = TRUE, ...) {
    seen <<- c(seen, need_style)
    got <- .ci_extract(x, need_style = need_style, ...)
    if (!need_style) expect_null(got$sep)
    got
  }
  environment(fn) <- env
  x <- c(a = "0.5 [0, 1]", b = NA, c = "4 (2 to 6)")
  expect_identical(fn(x, "p", exp = FALSE), stat_ci_parse(x, "p", exp = FALSE))
  expect_identical(fn(x, "p_star", exp = FALSE), stat_ci_parse(x, "p_star", exp = FALSE))
  expect_identical(fn(x, "ci", exp = FALSE), c(a = "0.5 [0.0, 1.0]", b = NA, c = "4 (2 to 6)"))
  expect_identical(seen, c(FALSE, FALSE, TRUE))
})

test_that("fixed CI precision remains scalar even on large mixed batches", {
  fn <- stat_ci_parse
  env <- new.env(parent = environment(fn))
  env$.ci_extract <- function(x, ...) {
    got <- .ci_extract(x, ...)
    expect_null(got$digits)
    expect_true(is.matrix(got$unit))
    got
  }
  env$sprintf <- function(fmt, ...) {
    args <- list(...)
    if (identical(fmt, "%.*f")) expect_length(args[[1L]], 1L)
    base::sprintf(fmt, ...)
  }
  environment(fn) <- env
  x <- c(sprintf("%d (%d, %d)", 1:1500, 0:1499, 2:1501), NA_character_)
  expected <- c(sprintf("%.1f (%.1f, %.1f)", 1:1500, 0:1499, 2:1501), NA_character_)
  expect_identical(fn(x, exp = FALSE, digits = 1L), expected)
  # Invalid estimates are not tested for an unused high-precision label width.
  suppressWarnings(expect_identical(fn(c("1 (0, 2)", "1.000e300 (9.000e299, 9.500e299)"),
    output = "p", exp = FALSE, digits = 8190L),
    c(stat_ci_parse("1 (0, 2)", output = "p", exp = FALSE), NA_real_)))
})

test_that("homogeneous inferred CI scales avoid elementwise excess selection", {
  fn <- .ci_scale
  env <- new.env(parent = environment(fn))
  env$ifelse <- function(test, yes, no) stop("selected asymmetry excess row by row")
  environment(fn) <- env
  unit <- matrix(1e-5, 3L, 3L)
  ratio <- c(2, 4, 8)
  difference <- c(0.5, 0.8, 1.3)
  expect_identical(fn(ratio, ratio / 2, ratio * 2, unit, "auto", rep(TRUE, 3L)),
                   .ci_scale(ratio, ratio / 2, ratio * 2, unit, TRUE, rep(TRUE, 3L)))
  expect_identical(fn(difference, difference - 1 / 3, difference + 1 / 3, unit, "auto", rep(TRUE, 3L)),
                   .ci_scale(difference, difference - 1 / 3, difference + 1 / 3, unit, FALSE, rep(TRUE, 3L)))
})

test_that("ordinary relevelled probabilities stay on the working scale", {
  fn <- stat_ci_parse
  env <- new.env(parent = environment(fn))
  transforms <- 0L
  env$exp <- function(x) {
    transforms <<- transforms + 1L
    base::exp(x)
  }
  environment(fn) <- env
  x <- c(a = "4 (2,8)", b = "2 (1,4)")
  want <- 2 * pnorm(-log(c(4, 2)) / (log(2) * qnorm(.95) / qnorm(.975)^2))
  expect_equal(fn(x, output = "p", level = .9, exp = TRUE), setNames(want, names(x)))
  expect_identical(fn(x, output = "p_star", level = .9, exp = TRUE), setNames(stat_pval(want), names(x)))
  expect_identical(transforms, 0L)
  expect_equal(fn(x, output = "p", level = .9, exp = TRUE, digits = 8190L), setNames(want, names(x)))
  expect_identical(transforms, 2L)
})

test_that("Keep the effective width of relevelled subnormal intervals", {
  unit <- .Machine$double.xmin * .Machine$double.eps
  estimate <- 5 * unit
  level <- 1e-15
  z95 <- qnorm(0.975)
  ratio <- (sqrt(pi / 2) * level) / z95
  text <- sprintf("%.17g (-1e-307, 1e-307)", estimate)
  expected <- 2 * pnorm(-abs((estimate / (1e-307 / z95)) / ratio))
  result <- stat_ci_parse(text, output = "p", level = level, exp = FALSE)
  expect_equal(result, expected, tolerance = 1e-12)
})

test_that("Keep ratios at the smallest positive confidence levels", {
  unit <- .Machine$double.xmin * .Machine$double.eps
  x <- c(sprintf("%.17g (-10, 10)", unit), "1e-15 (-1.6e308, 1.6e308)")
  with_level <- stat_ci_parse(x, output = "p", level = unit, exp = FALSE)
  z <- c(1 / 10, (1e-15 / (1.6e308 * .Machine$double.xmin)) / .Machine$double.eps) * qnorm(.975)^2 / sqrt(pi / 2)
  expected <- 2 * pnorm(-z)
  expect_equal(with_level[1L], expected[1L], tolerance = 1e-12)
  expect_equal(with_level[2L], expected[2L], tolerance = 1e-10)
})

test_that("Skip a replacement pass for clean leading interval text", {
  text <- c("1 (-1, 2)", "\u00a0\u20092 (0, 3)", "3 (0, 4)", NA_character_)
  parse <- with_test_bindings(.ci_extract, sub = function(pattern, replacement, x, ...) {
    if (identical(pattern, "^[\\h\\v]+") && length(x) != 1L)
      stop("trimmed leading whitespace on all intervals")
    base::sub(pattern, replacement, x, ...)
  })
  expect_identical(parse(text), .ci_extract(text))
})

test_that("Normalize punctuation only on confidence strings that contain it", {
  text <- c(rep("1.2 (0.5, 2)", 30L), "1.5\uff08\u22120.2\uff0c2.3\uff09", NA_character_)
  parse <- with_test_bindings(.ci_extract, chartr = function(old, new, x) {
    if (length(x) > 1L) stop("translated the entire interval vector")
    base::chartr(old, new, x)
  })
  expect_identical(parse(text), .ci_extract(text))
})

test_that("Avoid constructing relevelled endpoints for ordinary probability output", {
  plot <- with_test_bindings(stat_ci_parse, "*" = function(e1, e2) {
    if (identical(substitute(e1), quote(z_new)) && identical(substitute(e2), quote(se)))
      stop("constructed endpoints for probability-only output")
    base::`*`(e1, e2)
  })
  x <- c("0.5 (-1.2, 2.2)", "1.04 (0.96, 1.12)")
  expect_equal(plot(x[1L], level = .90, output = "p", exp = FALSE),
               stat_ci_parse(x[1L], level = .90, output = "p", exp = FALSE))
  expect_equal(plot(x[2L], level = .90, output = "p_star", exp = TRUE),
               stat_ci_parse(x[2L], level = .90, output = "p_star", exp = TRUE))
})

test_that("Trim interval suffixes only when stars or spaces are present", {
  text <- c("1.2 (1.0, 1.6)", "1.3 (1.0, 1.7) *\u00a0",
            "1.4 (1.0, 1.8).", "1.5 (1.0, 1.9) notes", NA_character_)
  fn <- with_test_bindings(.ci_extract, sub = function(pattern, replacement, x, ...) {
    if (startsWith(pattern, "(?<!") && length(x) > 1L)
      stop("rewrote suffixes on unaffected confidence strings")
    base::sub(pattern, replacement, x, ...)
  })
  expect_identical(fn(text), .ci_extract(text))
  expect_identical(fn(text)$trailing, c(FALSE, FALSE, FALSE, TRUE, FALSE))
})

test_that("Repeated confidence text needs no full dictionary", {
  parse <- with_test_bindings(.ci_extract, unique = function(x, ...) {
    if (length(x) > 1024L) stop("hashed an identical confidence interval column")
    base::unique(x, ...)
  })
  input <- rep.int("2.00 (0.50, 3.50)", 4200L)
  out <- parse(input)
  expect_identical(out$estimate, rep.int(2, length(input)))
  expect_identical(out$valid, rep.int(TRUE, length(input)))
  expect_equal(out$unit[10L, ], rep(.01, 3L))
  input[2L] <- "1.20 (0.90, 1.50)"
  expect_identical(.ci_extract(input)$estimate[2L], 1.2)
})

test_that("Positive interval probabilities need no tail recovery index", {
  example <- "0.6 (0.2, 1.0)"
  f <- with_test_bindings(stat_ci_parse, which = function(x, ...) {
    if (identical(substitute(x), quote(pval == 0))) stop("inspected zero-tail rows with positive probabilities")
    base::which(x, ...)
  })
  reference <- stat_ci_parse(example, exp = FALSE, output = "p")
  expect_identical(f(rep.int(example, 2300L), exp = FALSE, output = "p"),
                   rep.int(reference, 2300L))
  z <- 38.4
  interval <- sprintf("%.17g (%.17g, %.17g)", z, z - qnorm(.975), z + qnorm(.975))
  expect_true(stat_ci_parse(interval, exp = FALSE, output = "p") > 0)
})

test_that("Uniform parsed interval tuples need no complete group IDs", {
  n <- 3300L
  unit <- matrix(.001, n, 3L)
  id <- vctrs::vec_group_id
  testthat::local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && nrow(x) == n && ncol(x) == 7L) stop("grouped uniform parsed intervals")
    id(x, ...)
  }, .package = "vctrs")
  for (scale in list(FALSE, TRUE, "auto")) {
    one <- .ci_scale(2, 1, 4, unit[1L, , drop = FALSE], scale, TRUE)
    batch <- .ci_scale(rep.int(2, n), rep.int(1, n), rep.int(4, n), unit, scale, rep.int(TRUE, n))
    expect_identical(batch, lapply(one, rep.int, times = n))
  }
})

test_that("Fixed-precision repeated intervals format each field once", {
  f <- with_test_bindings(stat_ci_parse, unique = function(x, ...) {
    if (is.numeric(x) && length(x) > 1024L) stop("hashed a constant formatted interval field")
    base::unique(x, ...)
  })
  text <- "0.00 (-0.50, 0.50)"
  expect_identical(f(rep.int(text, 2800L), exp = FALSE, digits = 2L), rep.int(text, 2800L))
})

test_that("Mostly standard interval strings normalize only the relevant Unicode rows", {
  v <- sprintf("%d (%d, %d)", 1:1500, 0:1499, 2:1501)
  v[c(7L, 44L, 351L)] <- c("\u2212.5 \uff08\u22121\uff0c0\uff09", "2 (1\u20133)", "10 (9\u201412)")
  f <- with_test_bindings(.ci_extract, grep = function(pattern, x, ...) {
    if ((identical(pattern, "[\u2013\u2014]") ||
         identical(pattern, "[\u2212\uff08\uff09\uff0c\uff1b\uff5e]")) && length(x) > 1024L)
      stop("normalized Unicode punctuation over every interval")
    base::grep(pattern, x, ...)
  })
  expect_identical(f(v), .ci_extract(v))
  expect_identical(f(v)$estimate[c(7L, 44L, 351L)], c(-0.5, 2, 10))
})

test_that("Separated log interval coordinates need no elementwise closeness mask", {
  n <- 1500L
  est <- seq(2, 3, length.out = n)
  lo <- rep.int(.21, n)
  hi <- rep.int(11, n)
  unit <- matrix(.01, n, 3L)
  f <- with_test_bindings(.ci_scale, is.finite = function(x) {
    if (identical(substitute(x), quote(relative)) && length(x) >= 1024L)
      stop("tested closeness of every separated log ratio")
    base::is.finite(x)
  })
  run <- function(fn) fn(est, lo, hi, unit, exp = TRUE, valid = rep.int(TRUE, n))
  expect_identical(run(f), run(.ci_scale))
})

test_that("Intervals with only mismatched brackets skip decimal conversion", {
  f <- with_test_bindings(.ci_extract, lapply = function(X, FUN, ...) {
    if (identical(substitute(FUN), quote(.parse_decimal_tokens)))
      stop("converted decimals after every interval bracket was rejected")
    base::lapply(X, FUN, ...)
  })
  input <- c("2 (1, 3]", "5 [2, 8)", NA_character_)
  expect_identical(f(input), .ci_extract(input))
  expect_identical(f(input, FALSE, FALSE, FALSE), .ci_extract(input, FALSE, FALSE, FALSE))
})

test_that("Complete finite interval widths avoid row-level overflow flags", {
  estimate <- seq(1, 6, length.out = 2304L)
  lower <- estimate - .5
  upper <- estimate + .5
  unit <- matrix(.01, nrow = length(estimate), ncol = 3)
  valid <- rep.int(TRUE, length(estimate))
  f <- with_test_bindings(.ci_scale, is.finite = function(x) {
    if (identical(substitute(x), quote(span)) && length(x) == length(estimate))
      stop("built a row-wide CI overflow flag")
    base::is.finite(x)
  })
  for (exponent in list(FALSE, "auto")) {
    expect_identical(f(estimate, lower, upper, unit, exponent, valid),
                     .ci_scale(estimate, lower, upper, unit, exponent, valid))
  }
})

test_that("Stable ordinary linear intervals do not inspect row-level rescaling flags", {
  text <- stats::setNames(sprintf("%.3f (%.3f, %.3f)", 1:1300 / 10,
                                 1:1300 / 10 - .25, 1:1300 / 10 + .25), seq_len(1300L))
  f <- with_test_bindings(stat_ci_parse, which = function(x, ...) {
    if (identical(substitute(x), quote(valid & !is_exp & unstable)))
      stop("inspected all row-level confidence interval rescaling flags")
    base::which(x, ...)
  })
  want <- stat_ci_parse(text, exp = FALSE, output = "p")
  expect_identical(f(text, exp = FALSE, output = "p"), want)
  expect_true(all(want >= 0 & want <= 1))
})

test_that("Linear confidence estimates away from zero need no null index", {
  f <- with_test_bindings(stat_ci_parse, which = function(x, ...) {
    if (identical(substitute(x), quote(e_s == 0)))
      stop("looked for null estimates outside the working-scale range")
    base::which(x, ...)
  })
  for (sgn in c(-1, 1)) {
    x <- sgn * seq(0.01, 0.9, length.out = 1300L)
    text <- sprintf("%.6f (%.6f, %.6f)", x, x - .1, x + .1)
    expect_identical(f(text, exp = FALSE, output = "p"),
                     stat_ci_parse(text, exp = FALSE, output = "p"))
  }
  expect_identical(stat_ci_parse("0 (-1, 1)", exp = FALSE, output = "p"), 1)
})

test_that("Fully parsed confidence interval styles reuse the known complete matches", {
  raw <- c("2.0 (1.0, 3.0)", "4.0 [3.0 to 5.0]", "6.0 (4.0; 8.0)")
  f <- with_test_bindings(.ci_extract, is.na = function(x) {
    if (identical(substitute(x), quote(open))) stop("rescanned the parsed opening brackets")
    base::is.na(x)
  })
  expect_identical(f(raw), .ci_extract(raw))
  expect_identical(f(raw)$valid, rep(TRUE, 3L))
  expect_identical(f(c(raw, "10 (8, 11]", NA))$valid, c(rep(TRUE, 3L), FALSE, FALSE))
})

test_that("Probability-only intervals do not increase unused precision", {
  text <- sprintf("%d (%d, %d)", seq_len(240L), seq_len(240L) - 1L, seq_len(240L) + 1L)
  f <- with_test_bindings(stat_ci_parse, pmax = function(...) {
    args <- as.list(substitute(list(...)))[-1L]
    if (identical(args, list(quote(d), 1L))) stop("expanded unused confidence display precision")
    base::pmax(...)
  })
  for (output in c("p", "p_star")) {
    expect_identical(f(text, output = output, exp = FALSE, level = .9),
                     stat_ci_parse(text, output = output, exp = FALSE, level = .9))
  }
  expect_identical(stat_ci_parse("2 (1, 3)", exp = FALSE, level = .95), "2.0 (1.0, 3.0)")
})

test_that("Bracket fields keep their paired style without looking up widths", {
  x <- c("2.50 (1.25, 3.75)", "2 [1 to 3]", "3 \uff082\uff0c4\uff09", "3 (2, 4]", NA)
  f <- with_test_bindings(.ci_extract, "[" = function(x, i, j, ...) {
    if (identical(substitute(x), quote(lengths)) && !missing(j) && j %in% c(2L, 6L))
      stop("looked up widths of single confidence brackets")
    call <- sys.call()
    call[[1L]] <- base::`[`
    eval(call, parent.frame())
  })
  expect_identical(f(x), .ci_extract(x))
  expect_identical(f(x[1:3]), .ci_extract(x[1:3]))
})

test_that("Valid confidence text does not construct a combined invalid-encoding mask", {
  f <- .ci_extract
  environment(f) <- list2env(stats::setNames(list(function(e1, e2) {
    if (identical(substitute(e1), quote(!validEnc(x)))) stop("built an unused invalid interval encoding mask")
    base::`|`(e1, e2)
  }), "|"), parent = environment(f))
  d <- c("1.2 [1.1, 1.4]", "3.5 (2.5, 4.6)", NA_character_)
  expect_identical(f(d), .ci_extract(d))
})

test_that("Unique ordered estimates skip duplicate interval sampling", {
  n <- 1400L
  e <- seq(10, 14, length.out = n)
  u <- matrix(.01, n, 3L)
  infer <- .ci_scale
  run <- function(fn) fn(e, .9 * e, 1.1 * e, u, "auto", rep(TRUE, n))
  expected <- run(infer)
  environment(infer) <- list2env(list(lapply = function(X, FUN, ...) {
    if (identical(substitute(X), quote(parts))) stop("sampled intervals with unique estimates")
    base::lapply(X, FUN, ...)
  }), parent = environment(infer))
  expect_identical(run(infer), expected)
})

test_that("A fully matched interval batch needs no positive-match mask", {
  x <- sprintf("%d (%d,%d)", 1001:2600, 1000:2599, 1002:2601)
  parse <- with_test_bindings(.ci_extract, which = function(x, ...) {
    if (identical(substitute(x), quote(matched > 0L))) stop("indexed a complete set of interval matches")
    base::which(x, ...)
  })
  expect_identical(parse(x), .ci_extract(x))
  expect_true(all(parse(x)$valid))
})

test_that("Overflowing interval triples return the usual empty parse directly", {
  texts <- sprintf("%de999 (%d,%d)", 1:1350, 0:1349, 2:1351)
  parse <- with_test_bindings(.ci_extract, lapply = function(X, FUN, ...) {
    if (identical(substitute(list(...)), quote(list(ok)))) stop("filtered every overflowing interval output")
    base::lapply(X, FUN, ...)
  })
  for (style in c(FALSE, TRUE)) {
    out <- parse(texts, need_style = style)
    expect_identical(out, .ci_extract(rep(NA_character_, length(texts)), need_style = style))
  }
})

test_that("Interval probability labels share their prefix without changing bound text", {
  f <- with_test_bindings(stat_ci_parse, ifelse = function(test, yes, no) {
    if (identical(yes, "") && identical(no, "=") && length(test) >= 32L && all(test))
      stop("allocated one copy of the interval bound prefix per row")
    base::ifelse(test, yes, no)
  })
  x <- rep.int("10 (9.9, 10.1)", 1450L)
  draw <- function(fn, x) fn(x, exp = FALSE, output = "ci_p")
  expect_identical(draw(f, x), draw(stat_ci_parse, x))
  expect_true(all(endsWith(draw(f, x), ", p<0.001")))
  expect_identical(draw(f, c(x[1:12], "0 (-1, 1)")),
                   draw(stat_ci_parse, c(x[1:12], "0 (-1, 1)")))
})

test_that("Ascending interval coordinates keep exact fixed display precision", {
  n <- 1450L
  e <- seq_len(n)
  x <- sprintf("%d (%d,%d)", e, e - 1L, e + 1L)
  f <- with_test_bindings(stat_ci_parse, .pal_use_unique = function(x) {
    if (is.numeric(x) && length(x) == n) stop("sampled strictly ordered interval coordinates")
    .pal_use_unique(x)
  })
  expect_identical(f(x, digits = 2L), stat_ci_parse(x, digits = 2L))
})

test_that("Constant confidence endpoints reuse one value across displayed precisions", {
  keys <- c("0.4 (0.0, 0.8)", "0.40 [-0.00; 0.80]", "0.400 (0.000, 0.800)")
  n <- 1500L
  x <- stats::setNames(rep(keys, length.out = n), paste0("r", seq_len(n)))
  want <- stats::setNames(rep(stat_ci_parse(keys, exp = FALSE), length.out = n), names(x))
  group <- vctrs::vec_group_id
  testthat::local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(names(x), c("v", "d")) && nrow(x) >= 1024L)
      stop("grouped constant confidence values with varying digits")
    group(x, ...)
  }, .package = "vctrs")
  expect_identical(stat_ci_parse(x, exp = FALSE), want)
})

test_that("All-decimal interval fields derive units without gathering rows", {
  i <- seq_len(1500L)
  x <- sprintf("%d.25 (%d.000, %d.5)", i, i - 1L, i + 1L)
  x[1:50] <- sprintf("%d.250e-3 [%d.0e-3; %d.75e-3]", i[1:50], i[1:50] - 1L, i[1:50] + 1L)
  f <- with_test_bindings(.ci_extract, which = function(x, ...) {
    if (identical(substitute(x), quote(at > 0L)) && length(x) >= 1024L && all(x))
      stop("indexed every dotted confidence token")
    base::which(x, ...)
  })
  expected <- Map(function(a, b) if (is.matrix(a)) rbind(a, b) else c(a, b),
                  .ci_extract(x[1:750]), .ci_extract(x[751:1500]))
  expect_true(identical(f(x), expected, num.eq = FALSE))
  x[4L] <- "3 (1, 4)"
  expect_identical(f(x), .ci_extract(x))
})

test_that("Distinct ordered interval endpoints skip precision dictionary sampling", {
  n <- 1250L
  v <- seq_len(n) + .5
  d <- rep(c(1L, 3L), length.out = n)
  x <- sprintf("%.*f (%.*f, %.*f)", d, v, d, v - .5, d, v + .5)
  expected <- stat_ci_parse(x, exp = FALSE)
  group <- vctrs::vec_group_id
  testthat::local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(names(x), c("v", "d"))) stop("sampled unique ordered interval format keys")
    group(x, ...)
  }, .package = "vctrs")
  expect_identical(stat_ci_parse(x, exp = FALSE), expected)
})

test_that("Consecutive interval text retains parsed fields and missing flags", {
  x <- rep(c("1.2 (0.1, 2.3)", NA_character_, "5.12 [4.00 to 6.24]", "bad interval"),
           c(324L, 321L, 504L, 780L))
  fn <- with_test_bindings(.ci_extract, match = function(x, table, ...) {
    if (identical(substitute(table), quote(keys)) && length(x) >= 1024L)
      stop("rematched all ordered interval strings")
    base::match(x, table, ...)
  })
  for (unit in c(FALSE, TRUE)) {
    expect_identical(fn(x, need_unit = unit), .ci_extract(x, need_unit = unit))
  }
})

test_that("Distinct decreasing confidence interval endpoints bypass lookup probes", {
  n <- 1560L
  x <- sprintf("%d.00 (%d.00, %d.00)", n:1, n:1 - 1L, n:1 + 1L)
  fn <- with_test_bindings(stat_ci_parse, .pal_use_unique = function(v) {
    if (length(v) == n) stop("sampled each decreasing interval endpoint")
    .pal_use_unique(v)
  })
  expect_identical(fn(x, exp = FALSE), stat_ci_parse(x, exp = FALSE))
  mixed <- x
  mixed[2L] <- sub("\\.00 ", ".000 ", mixed[2L])
  expected <- stat_ci_parse(mixed, exp = FALSE)
  group_ids <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && identical(names(x), c("v", "d")))
      stop("probed distinct decreasing interval precisions")
    group_ids(x, ...)
  }, .package = "vctrs")
  expect_identical(fn(mixed, exp = FALSE), expected)
})

test_that("Recurring interval text runs retain invalid rows and exact values", {
  labels <- c("1.2 (0.2, 2.2)", "3 [1.5 to 4.5]", NA_character_,
              "1.2 (0.2, 2.2)", "3 [1.5 to 4.5]")
  x <- rep(labels, c(540L, 330L, 420L, 615L, 450L))
  n <- length(x)
  f <- with_test_bindings(.ci_extract, match = function(x, table, ...) {
    if (length(x) == n && identical(substitute(x), quote(x)))
      stop("matched every recurring confidence interval label")
    base::match(x, table, ...)
  })
  expect_identical(f(x), .ci_extract(x))
})

test_that("Repeated interval probabilities use one normal tail evaluation", {
  f <- with_test_bindings(stat_ci_parse, pnorm = function(q, ...) {
    if (length(q) > 1024L) stop("computed the same interval probability for every row")
    stats::pnorm(q, ...)
  })
  labels <- c("0.30 (0.10, 0.50)", "38.45 (36.49, 40.41)", "-0.04 (-.06, -.02)")
  for (label in labels) {
    x <- setNames(rep(label, 1250L), paste0("k", seq_len(1250L)))
    expect_identical(f(x, output = "p", exp = FALSE), stat_ci_parse(x, output = "p", exp = FALSE))
  }
})

test_that("Completely missing interval text reuses the sampled missing key", {
  n <- 2000L
  x <- rep(NA_character_, n)
  wanted <- .ci_extract(x)
  f <- with_test_bindings(.ci_extract, unique = function(value, ...) {
    if (length(value) == n) stop("hashed entirely missing interval text")
    base::unique(value, ...)
  })
  expect_identical(f(x), wanted)
  expect_identical(f(x, need_unit = FALSE, need_digits = FALSE)$unit, NULL)
})

test_that("Stable printed CI precision reuses powers across distinct intervals", {
  text <- sprintf("%.2f [%.3f, %.4f]", seq_len(1600L), seq_len(1600L) - .5, seq_len(1600L) + .5)
  expected <- matrix(rep(c(10^-2, 10^-3, 10^-4), each = length(text)), ncol = 3L)
  f <- with_test_bindings(.ci_extract, do.call = function(what, args, ...) {
    if (identical(what, cbind) && length(args[[1L]]) > 100L) stop("recomputed printed CI unit powers")
    base::do.call(what, args, ...)
  })
  expect_identical(f(text)$unit, expected)
  text[[300L]] <- NA_character_
  expected[300L, ] <- NA_real_
  expect_identical(f(text)$unit, expected)
})

test_that("Empty and missing CI text skip encoding checks for unparsed counts", {
  text <- rep(c("", NA_character_), 800L)
  f <- .ci_unparsed_count
  environment(f) <- list2env(list(validEnc = function(x) stop("validated blank CI text encoding")),
                            parent = environment(f))
  expect_identical(f(text), 0L)
  expect_identical(.ci_unparsed_count(c(text, "unknown")), 1L)
})

test_that("Consecutive confidence intervals infer scale from their run heads", {
  x <- rep(c("2.0 [1.0, 4.0]", "0.0 [-0.1, 0.1]", NA_character_,
             "1.0 [0.8, 1.2]"), each = 1200L)
  ref <- suppressWarnings(stat_ci_parse(x, output = "p"))
  saved <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && nrow(x) == 4800L && identical(names(x)[1L], "est"))
      stop("grouped every repeated confidence interval")
    saved(x, ...)
  }, .package = "vctrs")
  expect_identical(suppressWarnings(stat_ci_parse(x, output = "p")), ref)
})

test_that("Predominantly ASCII confidence intervals avoid full Unicode punctuation scans", {
  x <- sprintf("%d (%d, %d)", 2:1601, 1:1600, 3:1602)
  x[19L] <- "19\uff0820\uff0c22\uff09"
  x[59L] <- "59 [57\u201360]"
  ref <- .ci_extract(x)
  f <- with_test_bindings(.ci_extract, grep = function(pattern, x, ...) {
    if (length(x) == 1600L && grepl("\u2212", pattern, fixed = TRUE))
      stop("scanned ASCII confidence intervals for Unicode punctuation")
    base::grep(pattern, x, ...)
  })
  expect_identical(f(x), ref)
})

test_that("Repeated confidence columns reuse token parsing and retain precision", {
  text <- sprintf("%d.00 (%d.00, %d.25)", 1:1500, 1:1500, 2:1501)
  text[650L] <- "5e-323 (5e-323, 8e-323)"
  ref <- .ci_extract(text)
  fn <- .ci_extract
  parsed <- 0L
  environment(fn) <- list2env(list(.parse_decimal_tokens = function(x) {
    parsed <<- parsed + 1L
    .parse_decimal_tokens(x)
  }), parent = environment(fn))
  expect_identical(fn(text), ref)
  expect_identical(parsed, 2L)
})

test_that("Repeated interval warning strings use only one printable label check", {
  f <- with_test_bindings(.ci_unparsed_count, validEnc = function(x) {
    if (length(x) >= 1024L) stop("validated every repeated unparsed interval string")
    base::validEnc(x)
  })
  expect_identical(f(rep("no confidence limits", 1600L)), 1600L)
  expect_identical(f(rep(" ", 1600L)), 0L)
})

test_that("Scientific confidence intervals normalize Word dashes in exponents", {
  ascii <- c("1e-3 (1e-4, 1e-2)", "2.0E-3 [1.0E-3 to 4.0E-3]")
  word <- c("1e\u20133 (1e\u20134, 1e\u20132)", "2.0E\u20143 [1.0E\u20143 to 4.0E\u20143]")
  expect_identical(stat_ci(word), stat_ci(ascii))
  for (output in c("ci", "p", "ci_p", "ci_star", "p_star")) {
    expect_identical(stat_ci_parse(word, output = output, exp = TRUE),
                     stat_ci_parse(ascii, output = output, exp = TRUE))
  }
  expect_identical(stat_ci("0.4 (0.2\u20130.6)"), stat_ci("0.4 (0.2, 0.6)"))
})

test_that("Identical CI token columns share their parsed range checks", {
  x <- sprintf("%d (%d, %d)", 1:1400, 1:1400, 2:1401)
  reference <- .ci_extract(x)
  f <- .ci_extract
  checks <- 0L
  environment(f) <- list2env(list(min = function(..., na.rm = FALSE) {
    values <- list(...)
    if (length(values) == 1L && identical(values[[1L]], as.double(seq_len(1400L)))) {
      checks <<- checks + 1L
      if (checks > 1L) stop("checked identical decoded CI columns twice")
    }
    base::min(..., na.rm = na.rm)
  }), parent = environment(f))
  expect_identical(f(x), reference)
  expect_identical(checks, 1L)
})

test_that("Ordered confidence intervals expand formatted numeric runs without a lookup", {
  centres <- rep.int(c(0, 2, 5, 10), c(250L, 350L, 251L, 305L))
  text <- sprintf("%d (%d, %d)", centres, centres - 1, centres + 1)
  expected <- stat_ci_parse(text, exp = FALSE, digits = 2L)
  f <- with_test_bindings(stat_ci_parse, unique = function(x, ...) {
    if (identical(substitute(x), quote(v)) && length(x) == length(centres))
      stop("hashed ordered confidence-interval runs")
    base::unique(x, ...)
  })
  expect_identical(f(text, exp = FALSE, digits = 2L), expected)
})

test_that("Incomplete confidence text applies significance only to parsed rows", {
  raw <- c(estimate = "2 (1, 3)", blank = "", missing = NA_character_)
  reference <- stat_ci_parse(raw, output = "ci_star", exp = FALSE)
  f <- with_test_bindings(stat_ci_parse, stat_pval = function(x, ...) {
    if (length(x) != 1L) stop("formatted invalid interval rows")
    stat_pval(x, ...)
  })
  expect_identical(f(raw, output = "ci_star", exp = FALSE), reference)
})

test_that("Interval parsing expands repeated text fields directly from runs", {
  skip_if_not("vec_run_sizes" %in% getNamespaceExports("vctrs"))
  text <- c("1.00 (0.85, 1.30)", "2.00 [1.10, 4.00]", "1.00 (0.85, 1.30)", NA_character_)
  sizes <- c(380L, 500L, 420L, 480L)
  x <- rep.int(text, sizes)
  f <- with_test_bindings(.ci_extract, rep.int = function(x, times) {
    if (identical(x, c(1L, 2L, 1L, 3L)) && identical(times, sizes))
      stop("expanded interval run lookup indices")
    base::rep.int(x, times)
  })
  for (style in c(TRUE, FALSE)) {
    expect_identical(f(x, need_unit = FALSE, need_style = style),
                     .ci_extract(x, need_unit = FALSE, need_style = style))
  }
})

test_that("CI parsing inspects encoding only for rows that can need validation", {
  values <- rep(c("1 [0, 2]", "-0.25 [-1, 0.5]"), each = 670L)
  values[[100L]] <- "−3 (−4, −2)"
  bytes <- rawToChar(as.raw(c(49L, 32L, 91L, 48L, 44L, 32L, 50L, 93L, 255L)))
  Encoding(bytes) <- "bytes"
  values[[1000L]] <- bytes
  f <- with_test_bindings(.ci_extract, validEnc = function(x) {
    if (length(x) > 32L) stop("validated encoding for every ASCII interval")
    base::validEnc(x)
  })
  expect_identical(f(values), .ci_extract(values))
  expect_false(f(values)$valid[[1000L]])
})

test_that("Interval punctuation reuses the encoding scan", {
  x <- sprintf("%s (0, 2000)", seq_len(1300L))
  x[[40L]] <- "1\uff082\uff0c3\uff09"
  x[[80L]] <- "4 (\u22122, 5)"
  expected <- .ci_extract(x)
  fn <- .ci_extract
  reads <- 0L
  environment(fn) <- list2env(list(grep = function(pattern, x, ...) {
    if (identical(pattern, "[\\x80-\\xff]") && length(x) > 1024L) reads <<- reads + 1L
    base::grep(pattern, x, ...)
  }), parent = environment(fn))
  expect_identical(fn(x), expected)
  expect_identical(reads, 1L)
  expect_identical(expected$lower[c(40L, 80L)], c(2, -2))
})

test_that("Intact interval brackets do not need a second acceptance scan", {
  x <- c("1 (0, 2)", "2 [1, 3]", "2 [1, 3)")
  f <- with_test_bindings(.ci_extract, any = function(...) {
    if (identical(substitute(list(...))[[2L]], quote(paired))) stop("rescanned acceptance of intact interval brackets")
    base::any(...)
  })
  expect_identical(f(x[1:2]), .ci_extract(x[1:2]))
  expect_identical(.ci_extract(x)$valid, c(TRUE, TRUE, FALSE))
  expect_false(.ci_extract(x[3L])$valid)
})

test_that("Integral interval mantissas have no decimal positions to gather", {
  i <- seq_len(1210L)
  text <- paste0(i + 1L, " (", i, ", ", i + 2L, ")")
  f <- with_test_bindings(.ci_extract, which = function(x, ...) {
    if (identical(substitute(x), quote(at > 0L))) stop("gathered decimal places for all-integer interval text")
    base::which(x, ...)
  })
  expect_identical(f(text), .ci_extract(text))
  expect_true(all(f(text)$digits == 0))
})

test_that("Confidence interval scales reuse valid rows when none are rejected", {
  e <- seq_len(1400L)
  u <- matrix(1, length(e), 3L)
  valid <- rep.int(TRUE, length(e))
  f <- with_test_bindings(.ci_scale, "&" = function(x, y) {
    if (identical(substitute(x), quote(valid)) && identical(substitute(y), quote(!invalid)))
      stop("rebuilt CI row flags without rejected rows")
    base::`&`(x, y)
  })
  expect_identical(f(e, e - 1, e + 1, u, FALSE, valid),
                   .ci_scale(e, e - 1, e + 1, u, FALSE, valid))
})

test_that("Forced additive intervals share their unset scale flags", {
  e <- seq_len(1600L)
  u <- matrix(1, length(e), 3L)
  out <- .ci_scale(e, e - 1, e + 1, u, FALSE, rep.int(TRUE, length(e)))
  expect_false(any(out$is_exp))
  expect_false(any(out$ambiguous))
  expect_true(rlang::is_reference(out$is_exp, out$ambiguous))
})

test_that("Positive interval bounds reuse their validated row flags", {
  e <- seq_len(1100L) + 1
  valid <- rep.int(TRUE, length(e))
  valid[100L] <- FALSE
  unit <- matrix(1, length(e), 3L)
  f <- with_test_bindings(.ci_scale, "&" = function(x, y) {
    if (identical(substitute(y), quote(lo > 0))) stop("built row-length positivity masks for positive intervals")
    base::`&`(x, y)
  })
  expect_identical(f(e, e - 1, e + 1, unit, TRUE, valid), .ci_scale(e, e - 1, e + 1, unit, TRUE, valid))
  expect_false(f(e, e - 1, e + 1, unit, TRUE, valid)$is_exp[[100L]])
})

test_that("Uniform parsed intervals skip constructing a scale sample dictionary", {
  n <- 1600L
  e <- rep.int(2, n)
  expected <- .ci_scale(e, e / 2, e * 2, matrix(.01, n, 3L), TRUE, rep.int(TRUE, n))
  native <- vctrs::vec_unique_count
  local_mocked_bindings(vec_unique_count = function(x, ...) {
    if (is.data.frame(x) && ncol(x) == 7L) stop("grouped a sample from uniform interval inputs")
    native(x, ...)
  }, .package = "vctrs")
  expect_identical(.ci_scale(e, e / 2, e * 2, matrix(.01, n, 3L), TRUE, rep.int(TRUE, n)), expected)
})

test_that("Complete ratio intervals skip collecting every logarithm row", {
  x <- c("2.0 (1.0, 4.0)", "3.0 (1.0, 9.0)", "0.50 (0.25, 1.00)")
  f <- with_test_bindings(stat_ci_parse, which = function(x, ...) {
    if (identical(substitute(x), quote(is_exp)) && all(x)) stop("collected every ratio confidence row")
    base::which(x, ...)
  })
  expect_identical(f(x, exp = TRUE, output = "p"), stat_ci_parse(x, exp = TRUE, output = "p"))
  expect_identical(f(x, exp = TRUE, output = "ci", level = .8),
                   stat_ci_parse(x, exp = TRUE, output = "ci", level = .8))
})

test_that("Interval precision extrema already detect missing values", {
  x <- c("1.5 (0.5, 2.5)", "2.25 (1.25, 3.25)", NA_character_)
  f <- with_test_bindings(stat_ci_parse, anyNA = function(x, ...) {
    if (identical(substitute(x), quote(d))) stop("rescanned parsed interval precision for missingness")
    base::anyNA(x, ...)
  })
  expect_identical(f(x, exp = FALSE), stat_ci_parse(x, exp = FALSE))
})

test_that("Nonfinite interval spans skip subsequent width scans before recovery", {
  n <- 1300L
  est <- as.double(seq_len(n))
  lo <- rep(-1.2e308, n)
  hi <- -lo
  units <- matrix(.01, n, 3L)
  valid <- rep.int(TRUE, n)
  f <- with_test_bindings(.ci_scale, min = function(..., na.rm = FALSE) {
    x <- list(...)[[1L]]
    if (identical(substitute(list(...))[[2L]], quote(x)) && length(x) == n &&
        isTRUE(x[[1L]] == 0 && x[[n]] == 0))
      stop("scanned a secondary interval width after detecting overflow")
    base::min(..., na.rm = na.rm)
  })
  expect_identical(f(est, lo, hi, units, FALSE, valid),
                   .ci_scale(est, lo, hi, units, FALSE, valid))
})

test_that("Sparse matched CI brackets reuse positions across fields", {

  n <- 2600L
  x <- sprintf("%d (%d, %d]", seq_len(n), seq_len(n) - 1L, seq_len(n) + 1L)
  at <- c(12L, 200L, 2055L)
  x[at] <- sub("]", ")", x[at], fixed = TRUE)
  f <- with_test_bindings(.ci_extract, lapply = function(X, FUN, ...) {
    if (identical(substitute(X), quote(g)) && length(list(...)) &&
        is.logical(list(...)[[1L]]) && length(list(...)[[1L]]) == n)
      stop("selected each captured CI field with the full bracket mask")
    base::lapply(X, FUN, ...)
  })
  actual <- f(x)
  expect_identical(actual, .ci_extract(x))
  expect_identical(which(actual[["valid"]]), at)

})

test_that("Identical CI tokens contribute to displayed precision once", {

  n <- 1300L
  val <- sprintf("%d.125", seq_len(n))
  x <- paste0(val, " (", val, ", ", seq_len(n) + 1L, ")")
  f <- with_test_bindings(.ci_extract, pmax = function(..., na.rm = FALSE) {
    args <- list(...)
    if (length(args) == 4L && length(args[[1L]]) == n && identical(args[[1L]], args[[2L]]))
      stop("compared identical token precision columns")
    base::pmax(..., na.rm = na.rm)
  })
  actual <- f(x)
  expect_identical(actual, .ci_extract(x))
  expect_equal(actual[["digits"]], rep.int(3, n))

})

test_that("Wholly unparseable intervals keep their original text", {
  f <- with_test_bindings(stat_ci_parse, "[" = function(x, ...) {
    if (identical(substitute(list(...))[[2L]], quote(!valid)) && length(x) == 1200L) stop("performed redundant work")
    base::"["(x, ...)
  })
  x <- setNames(paste("unparsed interval", seq_len(1200L)), paste0("row", seq_len(1200L)))
  out <- suppressWarnings(f(x))
  expect_identical(out, x)
  expect_identical(suppressWarnings(f(x, output = "p")), setNames(rep(NA_real_, length(x)), names(x)))
})

test_that("Decreasing repeated estimates can format their adjacent runs", {
  f <- with_test_bindings(stat_ci_parse, "unique" = function(x, ...) {
    if (identical(substitute(x), quote(v)) && length(x) == 1200L && x[[1L]] > tail(x, 1L)) stop("performed redundant work")
    base::"unique"(x, ...)
  })
  skip_if(!"vec_run_sizes" %in% getNamespaceExports("vctrs"))
  e <- rep(12:1, each = 100L)
  x <- sprintf("%0.3f (%0.3f, %0.3f)", e, e - seq_along(e)/1000, e + seq_along(e)/1000)
  expected <- stat_ci_parse(x, exp = FALSE, digits = 3L)
  expect_identical(f(x, exp = FALSE, digits = 3L), expected)
})

test_that("Ordinary interval precision bypasses repeated width threshold checks", {
  f <- with_test_bindings(stat_ci_parse, "any" = function(x, ...) {
    if (identical(substitute(x), quote(d > 7881L))) stop("performed redundant work")
    base::"any"(x, ...)
  })
  values <- c("0.13 (0.01, 0.25)", "0.135 (0.005, 0.265)")
  expect_identical(f(values, exp = FALSE), stat_ci_parse(values, exp = FALSE))
  large <- "0 (0, 1)"
  expect_identical(f(large, exp = FALSE, digits = 8000),
                   stat_ci_parse(large, exp = FALSE, digits = 8000))
})

test_that("Identical interval precision columns share a grouping field", {
  n <- 1200L
  e <- rep(c(3, 4), each = n / 2)
  units <- matrix(0.01, n, 3L)
  valid <- rep(TRUE, n)
  expected <- .ci_scale(e, e - 1, e + 1, units, FALSE, valid)
  unique_count <- vctrs::vec_unique_count
  local_mocked_bindings(vec_unique_count = function(x, ...) {
    if (all(c("ue", "ul", "uh") %in% names(x))) stop("performed redundant work")
    unique_count(x, ...)
  }, .package = "vctrs")
  expect_identical(.ci_scale(e, e - 1, e + 1, units, FALSE, valid), expected)
})

test_that("Mixed log interval ratios handle overflow without extra masks", {
  f <- with_test_bindings(.ci_scale, "is.finite" = function(x, ...) {
    if (identical(substitute(x), quote(relative))) stop("performed redundant work")
    base::"is.finite"(x, ...)
  })
  e <- c(1.4, 1, 4, 5)
  l <- c(1, .Machine$double.xmin, 2, 4)
  h <- c(1.8, 1e300, 6, 9)
  u <- matrix(0.01, length(e), 3L)
  ok <- rep(TRUE, length(e))
  expect_identical(f(e, l, h, u, TRUE, ok), .ci_scale(e, l, h, u, TRUE, ok))
})

test_that("Aliased interval tokens reuse varying unit precision", {
  x <- sprintf("%d (%d, %.1f)", seq_len(600L), seq_len(600L), seq_len(600L) + 0.5)
  x <- c(x, sprintf("%.2f (%.2f, %.3f)", seq_len(600L), seq_len(600L), seq_len(600L) + 0.125))
  f <- .ci_extract
  reference <- f(x)
  environment(f) <- list2env(list(vapply = function(X, FUN, FUN.VALUE, ...) {
    if (identical(substitute(X), quote(dec)) && length(X) == 3L)
      stop("performed redundant work")
    base::vapply(X, FUN, FUN.VALUE, ...)
  }), parent = environment(f))
  result <- f(x)
  expect_identical(result, reference)
  expect_identical(result$unit[, 1L], result$unit[, 2L])
  expect_true(all(result$unit[, 1L] != result$unit[, 3L]))
})

test_that("Unequal displayed precisions avoid checking every interval", {
  f <- with_test_bindings(stat_ci_parse, "min" = function(x, ...) {
    if (identical(substitute(x), quote(precision))) stop("performed redundant work")
    base::"min"(x, ...)
  })
  x <- c("0.5 (0.1, 0.9)", "0.500 (0.100, 0.900)", "0.50 (0.10, 0.90)")
  expect_identical(f(x, exp = FALSE), stat_ci_parse(x, exp = FALSE))
})

test_that("Ordered interval runs avoid comparing full rounding columns", {
  f <- with_test_bindings(.ci_scale, "identical" = function(x, ...) {
    if (identical(substitute(x), quote(ul)) && length(x) == 1600L) stop("performed redundant work")
    base::"identical"(x, ...)
  })
  est <- rep(c(4, 6), each = 800L)
  units <- matrix(0.01, length(est), 3L)
  valid <- rep(TRUE, length(est))
  expect_identical(f(est, est - 1, est + 1, units, FALSE, valid),
                   .ci_scale(est, est - 1, est + 1, units, FALSE, valid))
})

test_that("Fixed decimal fields reuse the detected display precision", {
  f <- with_test_bindings(.ci_extract, "pmax" = function(x, ...) {
    if (length(x) == 1300L) stop("performed redundant work")
    base::"pmax"(x, ...)
  })
  x <- sprintf("%d.25 (%d.00, %d.500)", seq_len(1300L), seq_len(1300L), seq_len(1300L))
  expect_identical(f(x), .ci_extract(x))
  expect_identical(f(x)$digits, rep(3, length(x)))
})

test_that("Log intervals reuse extrema and one exceptional row index", {
  f <- with_test_bindings(.ci_scale, "all" = function(x, ...) {
    if (identical(substitute(x), quote(close))) stop("performed redundant work")
    base::"all"(x, ...)
  })
  e <- c(1.1, 1.7, 1.1)
  l <- c(1, 1, 1)
  h <- c(1.4, 3, 1e300)
  u <- matrix(0.01, length(e), 3L)
  expect_identical(f(e, l, h, u, TRUE, rep(TRUE, length(e))),
                   .ci_scale(e, l, h, u, TRUE, rep(TRUE, length(e))))
})

test_that("Probability precision checks do not build a digit mask", {
  f <- with_test_bindings(stat_ci_parse, "any" = function(x, ...) {
    if (identical(substitute(x), quote(d > 7881L))) stop("performed redundant work")
    base::"any"(x, ...)
  })
  x <- c("0.5 (0.1, 0.9)", "1.400 (1.200, 1.600)", "0.25 (0.10, 0.40)")
  run <- function(fn) fn(x, exp = FALSE, output = "p", level = 0.9)
  expect_identical(run(f), run(stat_ci_parse))
})

test_that("Uniform ASCII intervals skip repeated encoding and sample probes", {
  x <- rep.int("3.20 (2.10, 4.30)", 1250L)
  f <- with_test_bindings(.ci_extract, grep = function(pattern, x, ...) {
    if (identical(substitute(x), quote(x)) && length(x) == 1250L && identical(x, text))
      stop("performed redundant work")
    base::grep(pattern, x, ...)
  })
  text <- x
  expect_identical(f(x), .ci_extract(x))
  expect_identical(f(c(x[1:8], "4.10 (3.00, 5.20)")), .ci_extract(c(x[1:8], "4.10 (3.00, 5.20)")))
})

test_that("Skip ratio row discovery for explicitly additive intervals", {
  f <- with_test_bindings(stat_ci_parse, "which" = function(x, ...) {
    if (identical(substitute(x), quote(is_exp))) stop("performed redundant work")
    base::"which"(x, ...)
  })
  x <- sprintf("%d (%d, %d)", 2:1301, 1:1300, 3:1302)
  run <- function(fn) fn(x, exp = FALSE, output = "p")
  expect_identical(run(f), run(stat_ci_parse))
})

test_that("Use the asymmetry count to bypass symmetric row searches", {
  f <- with_test_bindings(stat_ci_parse, "which" = function(x, ...) {
    if (identical(substitute(x), quote(asym))) stop("performed redundant work")
    base::"which"(x, ...)
  })
  x <- sprintf("%d (%d, %d)", 2:1301, 1:1300, 3:1302)
  run <- function(fn) fn(x, exp = FALSE, output = "p")
  expect_identical(run(f), run(stat_ci_parse))
})

test_that("Bypass additive rescaling for wholly logarithmic confidence intervals", {
  f <- with_test_bindings(stat_ci_parse, "which" = function(x, ...) {
    if (identical(substitute(x), quote(valid & !is_exp & unstable))) stop("performed redundant work")
    base::"which"(x, ...)
  })
  x <- c("2 (1, 4)", "3 (1, 9)")
  run <- function(fn) fn(x, exp = TRUE, output = "ci", level = 0.90)
  expect_identical(run(f), run(stat_ci_parse))
})

test_that("Reuse adjusted additive limits when the working scale is unchanged", {
  f <- with_test_bindings(stat_ci_parse, "*" = function(e1, e2) {
    if (identical(substitute(e1), quote(l_s)) && identical(substitute(e2), quote(work_scale))) stop("performed redundant work")
    base::"*"(e1, e2)
  })
  x <- sprintf("%d (%d, %d)", 2:1301, 1:1300, 3:1302)
  run <- function(fn) fn(x, exp = FALSE, output = "ci", level = 0.9)
  expect_identical(run(f), run(stat_ci_parse))
})

test_that("Use validated digit bounds for complete interval precision", {
  f <- with_test_bindings(stat_ci_parse, "min" = function(x, ...) {
    if (identical(substitute(x), quote(precision))) stop("performed redundant work")
    base::"min"(x, ...)
  })
  x <- sprintf("%d (%d, %d)", 2:1301, 1:1300, 3:1302)
  run <- function(fn) fn(x, exp = FALSE, output = "ci")
  expect_identical(run(f), run(stat_ci_parse))
})

test_that("Avoid a Unicode sample when interval text is entirely ASCII", {
  f <- with_test_bindings(.ci_extract, "grepl" = function(pattern, ...) {
    if (identical(substitute(pattern), quote(unicode_pattern))) stop("performed redundant work")
    base::"grepl"(pattern, ...)
  })
  x <- sprintf("%d (%d, %d)", 2:1301, 1:1300, 3:1302)
  expect_identical(f(x), .ci_extract(x))
})

test_that("Trim fully indented interval columns without gathering all rows", {
  f <- with_test_bindings(.ci_extract, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(x)) && identical(substitute(i), quote(leading))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- paste0("  ", c("1 (0, 2)", "3 (2, 4)"))
  expect_identical(f(x), .ci_extract(x))
})

test_that("Translate full width interval punctuation directly for complete columns", {
  f <- with_test_bindings(.ci_extract, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(x)) && identical(substitute(i), quote(translate))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- c("2 \uff081\uff0c3\uff09", "1 \uff080\uff0c2\uff09")
  expect_identical(f(x), .ci_extract(x))
})

test_that("Reuse decoded estimates for identical incomplete confidence columns", {
  f <- with_test_bindings(.ci_extract, "rep.int" = function(x, ...) {
    if (is.double(x) && is.na(x[[1L]]) && { calls <<- calls + 1L; calls > 1L }) stop("performed redundant work")
    base::"rep.int"(x, ...)
  })
  calls <- 0L
  x <- c(sprintf("%d (%d, %d)", 1:1300, 1:1300, 1:1300), NA_character_)
  got <- f(x, need_unit = FALSE, need_style = FALSE)
  expect_identical(got$estimate, c(as.double(1:1300), NA_real_))
  expect_identical(got$lower, got$estimate)
  expect_identical(got$upper, got$estimate)
})

test_that("Reuse half units when checking confidence interval rounding", {
  f <- with_test_bindings(.ci_scale, "/" = function(e1, e2) {
    if (identical(substitute(e1), quote(ue)) && identical(e2, 2) && { calls <<- calls + 1L; calls > 1L }) stop("performed redundant work")
    base::"/"(e1, e2)
  })
  calls <- 0L
  x <- as.double(1:1280)
  units <- matrix(0.01, length(x), 3L)
  valid <- rep(TRUE, length(x))
  expect_identical(f(x, x - 1, x + 1, units, FALSE, valid),
                   .ci_scale(x, x - 1, x + 1, units, FALSE, valid))
})

test_that("Remap fully parsed interval validity directly from scale diagnostics", {
  f <- with_test_bindings(stat_ci_parse, "&" = function(e1, e2) {
    if (identical(substitute(e1), quote(valid)) && identical(substitute(e2), quote(!scale$invalid))) stop("performed redundant work")
    base::"&"(e1, e2)
  })
  x <- c("2.0 (1.0, 3.0)", "1.0 (3.0, 4.0)")
  expect_warning(result <- f(x, exp = FALSE, output = "p"), "invalid")
  expect_true(is.finite(result[[1L]]))
  expect_true(is.na(result[[2L]]))
})

test_that("Share selected estimates and bounds across tight ratio calculations", {
  f <- with_test_bindings(stat_ci_parse, "/" = function(e1, e2) {
    if (identical(substitute(e1), quote((est[tight] - lo[tight])))) stop("performed redundant work")
    base::"/"(e1, e2)
  })
  x <- sprintf("%.17g (%.17g, %.17g)", 2, 2 - 1e-12, 2 + 1e-12)
  expect_identical(f(x, exp = TRUE, level = .9, digits = 15L),
                   stat_ci_parse(x, exp = TRUE, level = .9, digits = 15L))
})

test_that("Read wholly asymmetric confidence limits without copying each field", {
  f <- with_test_bindings(stat_ci_parse, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(e_s)) && identical(substitute(i), quote(asymmetric_rows))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- rep(c("0.20 (-1.30, 0.25)", "2.00 (1.95, 3.60)"), 80L)
  expect_identical(suppressWarnings(f(x, exp = FALSE, output = "ci_p", level = .90)),
                   suppressWarnings(stat_ci_parse(x, exp = FALSE, output = "ci_p", level = .90)))
})

test_that("Reuse asymmetric centres when rescaling each confidence half", {
  f <- with_test_bindings(stat_ci_parse, "*" = function(e1, e2) {
    if (identical(substitute(e1), quote((e_s[rows] - l_s[rows])))) stop("performed redundant work")
    base::"*"(e1, e2)
  })
  x <- rep(c("0.20 (-1.30, 0.25)", "2.00 (1.95, 3.60)"), 80L)
  expect_identical(suppressWarnings(f(x, exp = FALSE, output = "ci_p", level = .90)),
                   suppressWarnings(stat_ci_parse(x, exp = FALSE, output = "ci_p", level = .90)))
})

test_that("Skip additive rescaling flags when all adjusted intervals are ratios", {
  f <- with_test_bindings(stat_ci_parse, "is.finite" = function(x, ...) {
    if (identical(substitute(x), quote(adjusted$lower))) stop("performed redundant work")
    base::"is.finite"(x, ...)
  })
  x <- c(first = "2.00 (1.00, 4.00)", second = "3.00 [1.50; 6.00]")
  expect_identical(f(x, exp = TRUE, level = .90), stat_ci_parse(x, exp = TRUE, level = .90))
})

test_that("Restore incomplete additive intervals without empty log transforms", {
  f <- with_test_bindings(stat_ci_parse, "exp" = function(x, ...) {
    if (identical(substitute(x), quote(l_s[exp_rows]))) stop("performed redundant work")
    base::"exp"(x, ...)
  })
  x <- c(NA_character_, "1.00 (0.00, 2.00)", "")
  expect_identical(f(x, exp = FALSE, level = .90),
                   stat_ci_parse(x, exp = FALSE, level = .90))
})

test_that("Avoid full endpoint copies for uniformly wide precision checks", {
  f <- with_test_bindings(stat_ci_parse, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(v)) && identical(substitute(i), quote(at))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- c("0.1 (-0.1, 0.3)", "0.2 (-0.1, 0.5)")
  expect_identical(f(x, exp = FALSE, output = "p", digits = 7900L),
                   stat_ci_parse(x, exp = FALSE, output = "p"))
})

test_that("Skip half selection for symmetric tight ratio intervals", {
  f <- with_test_bindings(stat_ci_parse, "ifelse" = function(test, yes, no) {
    if (identical(substitute(test), quote(asym[tight]))) stop("performed redundant work")
    base::"ifelse"(test, yes, no)
  })
  x <- sprintf("%.17g (%.17g, %.17g)", 2, 2 - 1e-12, 2 + 1e-12)
  expect_identical(f(x, exp = TRUE, output = "p"),
                   stat_ci_parse(x, exp = TRUE, output = "p"))
})

test_that("Inspect asymmetric standard errors for overflow only outside finite extrema", {
  f <- with_test_bindings(stat_ci_parse, "which" = function(x, ...) {
    if (identical(substitute(x), quote(!is.finite(half)))) stop("performed redundant work")
    base::"which"(x, ...)
  })
  x <- rep(c("0.20 (-1.30, 0.25)", "2.00 (1.95, 3.60)"), 80L)
  expect_identical(suppressWarnings(f(x, exp = FALSE, output = "ci_p", level = .90)),
                   suppressWarnings(stat_ci_parse(x, exp = FALSE, output = "ci_p", level = .90)))
})

test_that("Share the restored width across both narrow symmetric ratio limits", {
  f <- with_test_bindings(stat_ci_parse, "*" = function(e1, e2) {
    if (identical(substitute(e1), quote(est[tight]))) stop("performed redundant work")
    base::"*"(e1, e2)
  })
  x <- sprintf("%.17g (%.17g, %.17g)", 2, 2 - 1e-12, 2 + 1e-12)
  expect_identical(f(x, exp = TRUE, level = .9, digits = 15L),
                   stat_ci_parse(x, exp = TRUE, level = .9, digits = 15L))
})

test_that("Expand distinct interval runs in their original order", {
  f <- with_test_bindings(.ci_extract, "match" = function(x, ...) {
    if (identical(substitute(x), quote(heads))) stop("performed redundant work")
    base::"match"(x, ...)
  })
  x <- rep(c("1.00 (0.0, 2.00)", "2 (1, 3)", "3.0 [2; 4]"), each = 500L)
  expect_identical(f(x, need_unit = FALSE), .ci_extract(x, need_unit = FALSE))
})

test_that("Reuse uniform interval units across all three fields", {
  f <- with_test_bindings(.ci_extract, "rep" = function(x, ...) {
    if (identical(substitute(x), quote(value))) stop("performed redundant work")
    base::"rep"(x, ...)
  })
  x <- rep("1.0 (0.0, 2.0)", 1600L)
  expect_identical(f(x)$unit, matrix(.1, 1600L, 3L))
})

test_that("Avoid punctuation passes on an empty Unicode candidate list", {
  f <- with_test_bindings(.ci_extract, "grep" = function(pattern, x, ...) {
    if (!length(x) && identical(substitute(x), quote(x[candidates]))) stop("performed redundant work")
    base::"grep"(pattern, x, ...)
  })
  x <- sprintf("%d (%d, %d)", 1:1200, 0:1199, 2:1201)
  expect_identical(f(x)$estimate, as.double(1:1200))
})

test_that("Normalize complete dash-delimited interval columns directly", {
  f <- with_test_bindings(.ci_extract, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(xs)) && identical(substitute(i), quote(dash_rows))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- c("1e\u20133 (0, 2e\u20133)", "\u20142 (\u20143, \u20141)")
  expect_identical(f(x)$estimate, c(.001, -2))
})

test_that("Strip terminal stars from full interval columns without row copies", {
  f <- with_test_bindings(.ci_extract, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(xs)) && identical(substitute(i), quote(trailing))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- c("1 (0, 2)**", "2 (1, 3) * ", "3 (2, 4)\t")
  expect_identical(f(x), .ci_extract(c("1 (0, 2)", "2 (1, 3)", "3 (2, 4)")))
})

test_that("Use paired bracket positions directly for fully matched intervals", {
  f <- with_test_bindings(.ci_extract, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(hit)) && identical(substitute(i), quote(keep))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- c("1 (0, 2]", "2 [1, 3]", "3 (2, 4)")
  expect_identical(f(x)$valid, c(FALSE, TRUE, TRUE))
})

test_that("Decode complete interval annotations in one vector", {
  f <- with_test_bindings(.ci_extract, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(text)) && identical(substitute(i), quote(extra))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- c("1 (0, 2) note", "2 [1, 3] a")
  expect_identical(f(x)$trailing, c(TRUE, TRUE))
})

test_that("Map complete columns of spaced interval separators directly", {
  f <- with_test_bindings(.ci_extract, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(raw_separator)) && identical(substitute(i), quote(other))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- c("1.0 (0  ,  2)", "2 [1  to    3]", "3 [2  ;  4]")
  expect_identical(f(x)$sep, c(", ", " to ", "; "))
})

test_that("Measure decimal intervals directly for short fully dotted captures", {
  f <- with_test_bindings(.ci_extract, "which" = function(x, ...) {
    if (identical(substitute(x), quote(at > 0L))) stop("performed redundant work")
    base::"which"(x, ...)
  })
  x <- c("1.0 (0.50, 1.50)", "2.4e-2 (0.01, 0.038)")
  expect_identical(f(x)$digits, c(2, 3))
})

test_that("Reuse the linear excess in automatic CI scale comparisons", {
  f <- with_test_bindings(.ci_scale, "ifelse" = function(test, yes, no) {
    if (identical(substitute(yes), quote(a_log - r_log))) stop("performed redundant work")
    base::"ifelse"(test, yes, no)
  })
  x <- .ci_extract(c("2.00 (1.00, 4.00)", "0.20 (-0.60, 1.00)"))
  result <- f(x$estimate, x$lower, x$upper, x$unit, "auto", x$valid)
  expect_identical(result$is_exp, c(TRUE, FALSE))
  expect_identical(result$asymmetric, c(FALSE, FALSE))
})

test_that("Expand unit aware interval runs without matching distinct heads", {
  f <- with_test_bindings(.ci_extract, "match" = function(x, ...) {
    if (identical(substitute(x), quote(heads))) stop("performed redundant work")
    base::"match"(x, ...)
  })
  x <- rep(c("1.2 (1, 1.4)", "13 [12,14]", "2.501 (2, 3)"), each = 600L)
  expect_identical(f(x), .ci_extract(x))
})

test_that("Strip a final period from complete interval batches in place", {
  f <- with_test_bindings(.ci_extract, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(xs)) && identical(substitute(i), quote(dots))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- c("0.4 (0.1,0.7).", "1.22 [0.22,2.22]**.", "0 (-1,1).")
  expect_identical(f(x), .ci_extract(x))
})

test_that("Bypass interval token remapping when all three fields differ", {
  f <- with_test_bindings(.ci_extract, "match" = function(x, ...) {
    if (identical(substitute(x), quote(use))) stop("performed redundant work")
    base::"match"(x, ...)
  })
  x <- sprintf("%d.5 (%d, %d)", 1:1300, 1:1300, 2:1301)
  expect_identical(f(x), .ci_extract(x))
})

test_that("Skip empty interval validation subsets for finite fields", {
  f <- with_test_bindings(.ci_extract, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(decoded)) && identical(substitute(i), quote(!finite))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- c("3 (-1,7)", "20 (10,30)", "4 [3,5]")
  expect_identical(f(x), .ci_extract(x))
})

test_that("Recognize fixed decimal precision for display only intervals", {
  f <- with_test_bindings(.ci_extract, "do.call" = function(x, ...) {
    if (identical(substitute(x), quote(pmax))) stop("performed redundant work")
    base::"do.call"(x, ...)
  })
  x <- sprintf("%d.5 (%d, %d)", 1:1300, 1:1300, 2:1301)
  expect_identical(f(x, need_unit = FALSE, need_style = FALSE), .ci_extract(x, need_unit = FALSE, need_style = FALSE))
})

test_that("Use full input fields for batches of narrow log intervals", {
  f <- with_test_bindings(stat_ci_parse, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(est)) && !missing(i) && identical(substitute(i), quote(tight))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  x <- rep(sprintf("%.17g (%.17g, %.17g)", 2, 2 - 1e-12, 2 + 1e-12), 120L)
  expect_identical(f(x, exp = TRUE, output = "ci_p", level = .90, digits = 14L),
                   stat_ci_parse(x, exp = TRUE, output = "ci_p", level = .90, digits = 14L))
})

test_that("Return the precise standard errors for a fully tight CI vector", {
  f <- with_test_bindings(stat_ci_parse, "-" = function(e1, e2) {
    if (identical(substitute(e1), quote(h)) && identical(substitute(e2), quote(l))) stop("performed redundant work")
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  })
  x <- rep(sprintf("%.17g (%.17g, %.17g)", 2, 2 - 1e-12, 2 + 1e-12), 120L)
  expect_identical(f(x, exp = TRUE, output = "ci_p", level = .90, digits = 14L),
                   stat_ci_parse(x, exp = TRUE, output = "ci_p", level = .90, digits = 14L))
})

test_that("Use all asymmetric standard errors without forming symmetric widths", {
  f <- with_test_bindings(stat_ci_parse, "-" = function(e1, e2) {
    if (identical(substitute(e1), quote(h)) && identical(substitute(e2), quote(l))) stop("performed redundant work")
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  })
  x <- rep(c("0.20 (-1.30, 0.25)", "2.00 (1.95, 3.60)"), 80L)
  expect_identical(suppressWarnings(f(x, exp = FALSE, output = "ci_p", level = .90)),
                   suppressWarnings(stat_ci_parse(x, exp = FALSE, output = "ci_p", level = .90)))
})

test_that("Rescale all asymmetric confidence limits from their separate widths", {
  f <- with_test_bindings(stat_ci_parse, "*" = function(e1, e2) {
    if (identical(substitute(e1), quote(z_new)) && identical(substitute(e2), quote(se))) stop("performed redundant work")
    base::"*"(e1, e2)
  })
  x <- rep(c("0.20 (-1.30, 0.25)", "2.00 (1.95, 3.60)"), 80L)
  expect_identical(suppressWarnings(f(x, exp = FALSE, output = "ci_p", level = .90)),
                   suppressWarnings(stat_ci_parse(x, exp = FALSE, output = "ci_p", level = .90)))
})

test_that("Collect asymmetric positions only for mixed batches", {
  f <- with_test_bindings(stat_ci_parse, "which" = function(x, ...) {
    if (identical(substitute(x), quote(asym))) stop("performed redundant work")
    base::"which"(x, ...)
  })
  x <- rep(c("0.20 (-1.30, 0.25)", "2.00 (1.95, 3.60)"), 80L)
  expect_identical(suppressWarnings(f(x, exp = FALSE, output = "ci_p", level = .90)),
                   suppressWarnings(stat_ci_parse(x, exp = FALSE, output = "ci_p", level = .90)))
})

test_that("Compute one sided standard errors directly for positive estimates", {
  f <- with_test_bindings(stat_ci_parse, "ifelse" = function(x, ...) {
    if (identical(substitute(x), quote(center > 0))) stop("performed redundant work")
    base::"ifelse"(x, ...)
  })
  x <- rep(c("0.20 (-1.30, 0.25)", "2.00 (1.95, 3.60)"), 80L)
  expect_identical(suppressWarnings(f(x, exp = FALSE, output = "ci_p", level = .90)),
                   suppressWarnings(stat_ci_parse(x, exp = FALSE, output = "ci_p", level = .90)))
})

test_that("Skip instability masks for finite adjusted linear confidence bounds", {
  f <- with_test_bindings(stat_ci_parse, "is.finite" = function(x, ...) {
    if (identical(substitute(x), quote(adjusted$lower))) stop("performed redundant work")
    base::"is.finite"(x, ...)
  })
  x <- rep(c("1.00 (0.00, 2.00)", "3.00 (1.50, 6.00)"), 1100L)
  expect_identical(f(x, output = "ci_p", level = .90), stat_ci_parse(x, output = "ci_p", level = .90))
})

test_that("Restore mixed additive bounds directly at unit scale", {
  f <- with_test_bindings(stat_ci_parse, "*" = function(e1, e2) {
    if (identical(substitute(e1), quote(l_s[linear_rows]))) stop("performed redundant work")
    base::"*"(e1, e2)
  })
  x <- rep(c("1.00 (0.00, 2.00)", "3.00 (1.50, 6.00)"), 125L)
  expect_identical(f(x, output = "ci_p", level = .90), stat_ci_parse(x, output = "ci_p", level = .90))
})

test_that("Short circuit confidence tail recovery for infinite statistics", {
  f <- with_test_bindings(stat_ci_parse, "abs" = function(x, ...) {
    if (identical(substitute(x), quote(z[underflow]))) stop("performed redundant work")
    base::"abs"(x, ...)
  })
  x <- "1.00 (1.00, 2.00)"
  expect_identical(suppressWarnings(f(x, output = "p", exp = FALSE)), 0)
})

test_that("Read ordered interval runs at cumulative end positions", {
  f <- with_test_bindings(stat_ci_parse, "-" = function(e1, e2) {
    if (identical(substitute(e1), quote(cumsum(sizes)))) stop("performed redundant work")
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  })
  skip_if_not("vec_run_sizes" %in% getNamespaceExports("vctrs"))
  x <- rep(c("1.00 (0.00, 2.00)", "2.00 (1.00, 3.00)"), each = 1024L)
  expect_identical(f(x, exp = FALSE), x)
})

test_that("Bypass text matching for all missing confidence interval columns", {
  f <- with_test_bindings(.ci_extract, "unique" = function(x, ...) {
    if (length(x) == 1024L) stop("performed redundant work")
    base::"unique"(x, ...)
  })
  x <- rep(NA_character_, 2400L)
  expect_identical(f(x), .ci_extract(x))
})

test_that("Reuse compact run heads for long sequences of repeated interval blocks", {
  f <- with_test_bindings(.ci_extract, "unique" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("performed redundant work")
    base::"unique"(x, ...)
  })
  skip_if_not("vec_run_sizes" %in% getNamespaceExports("vctrs"))
  x <- rep(rep(c("1.0 (0.5, 1.5)", "2.0 [1, 3]"), each = 32L), 80L)
  expect_identical(f(x), .ci_extract(x))
})

test_that("Reuse the complete confidence interval token list for decimal widths", {
  f <- with_test_bindings(.ci_extract, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(g[c(1L, 3L, 5L)])) && !missing(i) && identical(substitute(i), quote(token_columns))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  x <- sprintf("%d.5 (%d, %d)", 1:1300, 1:1300, 2:1301)
  expect_identical(f(x), .ci_extract(x))
})

test_that("Read unaliased confidence interval units without a second mapping", {
  f <- with_test_bindings(.ci_extract, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(common)) && !missing(i) && identical(substitute(i), quote(token_index))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  x <- sprintf("%d.5 (%d, %d)", 1:1300, 1:1300, 2:1301)
  expect_identical(f(x), .ci_extract(x))
})

test_that("Fill uniform interval units from a scalar", {
  f <- with_test_bindings(.ci_extract, "rep" = function(x, ...) {
    if (length(x) == 3L && is.double(x) && all(x == 0.1)) stop("performed redundant work")
    base::"rep"(x, ...)
  })
  x <- sprintf("%d.0 (%d.0, %d.0)", 1:1700, 0:1699, 2:1701)
  expect_identical(f(x), .ci_extract(x))
})

test_that("Treat entirely unmatched interval vectors as empty without gathering positions", {
  f <- with_test_bindings(.ci_extract, "which" = function(x, ...) {
    if (identical(substitute(x), quote(matched > 0L))) stop("performed redundant work")
    base::"which"(x, ...)
  })
  x <- c("missing", "not an interval", "1.23", "error")
  expect_identical(f(x), .ci_extract(x))
})

test_that("Skip paired bracket selection for uniformly mismatched intervals", {
  f <- with_test_bindings(.ci_extract, "which" = function(x, ...) {
    if (identical(substitute(x), quote(paired))) stop("performed redundant work")
    base::"which"(x, ...)
  })
  x <- c("1 (0, 2]", "1 [0, 2)")
  expect_identical(f(x), .ci_extract(x))
})

test_that("Read one digit unit column for identically captured interval fields", {
  f <- with_test_bindings(.ci_extract, "do.call" = function(x, ...) {
    if (identical(substitute(x), quote(cbind))) stop("performed redundant work")
    base::"do.call"(x, ...)
  })
  x <- sprintf("%s (%s, %s)", paste0(1:1400, c(".0", ".00")),
               paste0(1:1400, c(".0", ".00")), paste0(1:1400, c(".0", ".00")))
  expect_identical(f(x), .ci_extract(x))
})

test_that("Bypass CI grouping for clearly decreasing unique estimates", {
  f <- with_test_bindings(.ci_scale, "lapply" = function(x, ...) {
    if (identical(substitute(x), quote(parts))) stop("performed redundant work")
    base::"lapply"(x, ...)
  })
  e <- as.double(2300:1)
  u <- matrix(0.01, length(e), 3L)
  valid <- rep(TRUE, length(e))
  expect_identical(f(e, e - 1, e + 1, u, FALSE, valid),
                   .ci_scale(e, e - 1, e + 1, u, FALSE, valid))
})

test_that("Drop duplicate rounding units before comparing interval runs", {
  f <- with_test_bindings(.ci_scale, "lapply" = function(x, FUN, ...) {
    if (length(x) == 7L && !identical(substitute(FUN), "[")) stop("performed redundant work")
    base::"lapply"(x, FUN, ...)
  })
  e <- rep(c(1, 3, 5), each = 800L)
  u <- matrix(0.01, length(e), 3L)
  valid <- rep(TRUE, length(e))
  expect_identical(f(e, e - 1, e + 1, u, FALSE, valid),
                   .ci_scale(e, e - 1, e + 1, u, FALSE, valid))
})

test_that("Test neighbouring interval values before fetching run support", {
  f <- with_test_bindings(.ci_scale, "getNamespaceExports" = function(x, ...) {
    if (identical(substitute(x), quote("vctrs"))) stop("performed redundant work")
    base::"getNamespaceExports"(x, ...)
  })
  e <- rep(c(1, 3, 5), 1000L)
  u <- matrix(0.01, length(e), 3L)
  valid <- rep(TRUE, length(e))
  expect_identical(f(e, e - 1, e + 1, u, FALSE, valid),
                   .ci_scale(e, e - 1, e + 1, u, FALSE, valid))
})

test_that("Read grouped CI diagnostics at cumulative run boundaries", {
  f <- with_test_bindings(.ci_scale, "-" = function(e1, e2) {
    if (identical(substitute(e1), quote(cumsum(sizes)))) stop("performed redundant work")
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  })
  skip_if_not("vec_run_sizes" %in% getNamespaceExports("vctrs"))
  e <- rep(c(1, 3, 5), each = 800L)
  u <- matrix(0.01, length(e), 3L)
  valid <- rep(TRUE, length(e))
  expect_identical(f(e, e - 1, e + 1, u, FALSE, valid),
                   .ci_scale(e, e - 1, e + 1, u, FALSE, valid))
})

test_that("Keep existing ambiguous interval flags when scale votes disagree", {
  f <- with_test_bindings(.ci_scale, "&" = function(e1, e2) {
    if (identical(substitute(e1), quote(undecided)) && identical(substitute(e2), quote(!agree))) stop("performed redundant work")
    base::"&"(e1, e2)
  })
  x <- .ci_extract(c("2.00 (1.00, 4.00)", "0.20 (-0.60, 1.00)", "3 (2, 4)"))
  run <- function(fn) fn(x$estimate, x$lower, x$upper, x$unit, "auto", x$valid)
  expect_identical(run(f), run(.ci_scale))
})

test_that("Count completely invalid encodings without testing empty CI text", {
  f <- with_test_bindings(.ci_unparsed_count, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(text)) && !missing(i) && identical(substitute(i), quote(!bad))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  x <- rep(rawToChar(as.raw(255L)), 5)
  Encoding(x) <- "bytes"
  expect_identical(f(x), 5L)
})

test_that("Reuse all malformed interval rows for encoding replacement", {
  f <- with_test_bindings(.ci_extract, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(rows)) && !missing(i) && identical(substitute(i), quote(bad))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  x <- rep(rawToChar(as.raw(255L)), 4)
  Encoding(x) <- "bytes"
  expect_identical(f(x), .ci_extract(x))
})

test_that("Reuse nonascii row positions when every candidate needs CI punctuation handling", {
  f <- with_test_bindings(.ci_extract, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(rows)) && !missing(i) && identical(substitute(i), quote(grep(unicode_pattern, x[rows], perl = TRUE)))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  x <- sprintf("%d (1, 3)", 1:1300)
  x[29] <- "1\uff082\uff0c3\uff09"
  expect_identical(f(x), .ci_extract(x))
})

test_that("Reuse the full CI capture widths to flag appended notes", {
  f <- with_test_bindings(.ci_extract, "+" = function(e1, e2) {
    if (identical(substitute(e1), quote(1L)) && length(e2) == 1200L) stop("performed redundant work")
    if (missing(e2)) base::"+"(e1) else base::"+"(e1, e2)
  })
  x <- sprintf("%d (1,3)", 1:1200)
  expect_identical(f(x), .ci_extract(x))
})

test_that("Keep the first nonfinite interval mask without an identity conjunction", {
  f <- with_test_bindings(.ci_extract, "&" = function(e1, e2) {
    if (identical(substitute(e1), quote(ok)) && isTRUE(e1)) stop("performed redundant work")
    base::"&"(e1, e2)
  })
  x <- c("1e999 (2,3)", "2 (1,3)", "7.1 [0, 9] note")
  expect_identical(f(x), .ci_extract(x))
})

test_that("Collect finite confidence indices once for reuse across captures", {
  f <- with_test_bindings(.ci_extract, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(hit)) && !missing(i) && identical(substitute(i), quote(ok)) && is.logical(i)) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  x <- sprintf("%d (1,3)", 1:1400)
  x[77] <- "1e999 (2,3)"
  expect_identical(f(x), .ci_extract(x))
})

test_that("Skip unused token copies after interval overflow filtering", {
  f <- with_test_bindings(.ci_extract, "lapply" = function(x, FUN, ...) {
    if (identical(substitute(x), quote(g))) stop("performed redundant work")
    base::"lapply"(x, FUN, ...)
  })
  x <- c("1e999 (2,3)", "2 (1,3)", "7.1 [0, 9] note")
  expect_identical(f(x, FALSE, FALSE, FALSE), .ci_extract(x, FALSE, FALSE, FALSE))
})

test_that("Keep complete unnamed CI results out of attribute removal", {
  f <- with_test_bindings(.ci_extract, "unname" = function(x, ...) {
    if (identical(substitute(x), quote(values))) stop("performed redundant work")
    base::"unname"(x, ...)
  })
  x <- c("2 (1,3)", "7.1 [0, 9] note")
  expect_identical(f(x), .ci_extract(x))
})

test_that("Avoid a missing separator search for one unusual CI style", {
  f <- with_test_bindings(.ci_extract, "which" = function(x, ...) {
    if (identical(substitute(x), quote(is.na(separators)))) stop("performed redundant work")
    base::"which"(x, ...)
  })
  x <- "1.2 (1.1   ;   1.3)"
  expect_identical(f(x), .ci_extract(x))
})

test_that("Avoid rebuilding completely absent trailing interval flags", {
  f <- with_test_bindings(.ci_extract, "logical" = function(x, ...) {
    if (identical(substitute(x), quote(n)) && { count <<- count + 1L; count > 1L }) stop("performed redundant work")
    base::"logical"(x, ...)
  })
  count <- 0L
  x <- sprintf("invalid%d", 1:1300)
  expect_identical(f(x), .ci_extract(x))
})

test_that("Use the first nonempty invalid interval to skip the blank endpoint probe", {
  f <- with_test_bindings(.ci_unparsed_count, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(text)) && identical(substitute(i), quote(c(1L, n)))) stop("redundant [ call")
    base::`[`(x, i, ...)
  })
  x <- rep(c("bad", " ", NA_character_), 500L)
  expect_identical(f(x), 500L)
})

test_that("Skip full encoding metadata for failed ASCII interval labels", {
  f <- with_test_bindings(.ci_unparsed_count, "validEnc" = function(x, ...) {
    if (identical(substitute(x), quote(text))) stop("redundant validEnc call")
    base::`validEnc`(x, ...)
  })
  x <- rep(c("\t", "bad", "?", NA_character_), 500L)
  expect_identical(f(x), 1000L)
})

test_that("Recognize constant interval strings at the exact sampling threshold", {
  f <- with_test_bindings(.ci_extract, "grep" = function(x, ...) {
    if (identical(substitute(x), quote("[\\x80-\\xff]"))) stop("redundant grep call")
    base::`grep`(x, ...)
  })
  x <- rep.int("1.2 (1.0, 1.4)", 1024L)
  expect_identical(f(x)$estimate, rep.int(1.2, 1024L))
})

test_that("Use the existing ASCII scan for repeated interval blocks", {
  f <- with_test_bindings(.ci_extract, "._pr_shared_encoding" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant ._pr_shared_encoding call")
    ._pr_shared_encoding(x, ...)
  })
  x <- rep(rep(c("1.0 (0.5, 1.5)", "2.0 [1, 3]"), each = 32L), 80L)
  z <- f(x)
  expect_identical(z$estimate, rep(rep(c(1, 2), each = 32L), 80L))
  expect_identical(z, .ci_extract(x))
})

test_that("Read interval run representatives at cumulative positions for ASCII input", {
  f <- with_test_bindings(.ci_extract, "-" = function(x, ...) {
    if (identical(substitute(x), quote(cumsum(sizes)))) stop("redundant - call")
    base::`-`(x, ...)
  })
  x <- rep(rep(c("1.0 (0.5, 1.5)", "2.0 [1, 3]"), each = 32L), 80L)
  z <- f(x)
  expect_identical(z$estimate, rep(rep(c(1, 2), each = 32L), 80L))
  expect_identical(z, .ci_extract(x))
})

test_that("Fill missing confidence interval units without replicating a missing row", {
  f <- with_test_bindings(.ci_extract, "rep" = function(x, ...) {
    if (identical(substitute(x), quote(value))) stop("redundant rep call")
    base::`rep`(x, ...)
  })
  x <- rep(NA_character_, 2600L)
  z <- f(x)
  expect_identical(z$unit, matrix(NA_real_, length(x), 3L))
  expect_identical(z$valid, rep(FALSE, length(x)))
})

test_that("Defer Unicode punctuation patterns for ordinary ASCII intervals", {
  f <- with_test_bindings(.ci_extract, "paste0" = function(x, ...) {
    if (identical(substitute(x), quote("["))) stop("redundant paste0 call")
    base::`paste0`(x, ...)
  })
  x <- sprintf("%d (%d, %d)", 1:1500, 0:1499, 2:1501)
  z <- f(x)
  expect_identical(z$estimate, as.double(1:1500))
  expect_identical(z, .ci_extract(x))
})

test_that("Use mismatched interval endpoints to bypass both match extrema", {
  f <- with_test_bindings(.ci_extract, "min" = function(x, ...) {
    if (identical(substitute(x), quote(matched))) stop("redundant min call")
    base::`min`(x, ...)
  })
  x <- c(sprintf("%d (0, 2000)", 1:1300), "invalid")
  z <- f(x)
  expect_identical(z$valid, c(rep(TRUE, 1300L), FALSE))
  expect_identical(z$estimate, c(1:1300, NA_real_))
})

test_that("Decode a single shared interval token without a uniqueness table", {
  f <- with_test_bindings(.ci_extract, "unique" = function(x, ...) {
    if (identical(substitute(x), quote(use))) stop("redundant unique call")
    base::`unique`(x, ...)
  })
  x <- sprintf("%d (%d, %d)", 1:1500, 1:1500, 1:1500)
  z <- f(x)
  expect_identical(z$lower, as.double(1:1500))
  expect_identical(z, .ci_extract(x))
})

test_that("Reuse token positions for shared lower and upper interval limits", {
  f <- with_test_bindings(.ci_extract, "match" = function(x, ...) {
    if (identical(substitute(x), quote(use))) stop("redundant match call")
    base::`match`(x, ...)
  })
  x <- sprintf("%d (0, 0)", 1:1500)
  z <- f(x)
  expect_identical(z$lower, z$upper)
  expect_identical(z, .ci_extract(x))
})

test_that("Rule out a strict increase from confidence estimate endpoints", {
  f <- with_test_bindings(.ci_scale, "is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(est))) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  })
  e <- seq(2000, 1)
  n <- length(e)
  u <- matrix(0.01, n, 3L)
  valid <- rep(TRUE, n)
  z <- f(e, e - 1, e + 1, u, FALSE, valid)
  expect_identical(z, .ci_scale(e, e - 1, e + 1, u, FALSE, valid))
})

test_that("End the uniform confidence scale probe at a lower internal value", {
  f <- with_test_bindings(.ci_scale, "max" = function(x, ...) {
    if (identical(substitute(x), quote(value))) stop("redundant max call")
    base::`max`(x, ...)
  })
  e <- rep(c(5, 2, 5), 800L)
  n <- length(e)
  u <- matrix(0.01, n, 3L)
  valid <- rep(TRUE, n)
  z <- f(e, e - 1, e + 1, u, FALSE, valid)
  expect_identical(z, .ci_scale(e, e - 1, e + 1, u, FALSE, valid))
})

test_that("Skip the third sample comparison for identical rounding units", {
  f <- with_test_bindings(.ci_scale, "identical" = function(x, y, ...) {
    if (base::identical(substitute(x), quote(sampled$uh)) && base::identical(substitute(y), quote(sampled$ul))) stop("redundant identical call")
    base::identical(x, y, ...)
  })
  e <- rep(c(2, 4, 6), 1000L)
  n <- length(e)
  u <- matrix(0.01, n, 3L)
  valid <- rep(TRUE, n)
  z <- f(e, e - 1, e + 1, u, FALSE, valid)
  expect_identical(z, .ci_scale(e, e - 1, e + 1, u, FALSE, valid))
})

test_that("Share adjacent confidence sample indices across rounding and estimate fields", {
  f <- with_test_bindings(.ci_scale, "+" = function(x, ...) {
    if (identical(substitute(x), quote(probe)) && { seen <<- seen + 1L; seen > 1L }) stop("redundant + call")
    base::`+`(x, ...)
  })
  seen <- 0L
  e <- rep(c(2, 4, 6), each = 1200L)
  n <- length(e)
  u <- matrix(0.01, n, 3L)
  valid <- rep(TRUE, n)
  z <- f(e, e - 1, e + 1, u, FALSE, valid)
  expect_identical(z, .ci_scale(e, e - 1, e + 1, u, FALSE, valid))
})

test_that("Compare complete adjacent confidence samples without two missing masks", {
  f <- with_test_bindings(.ci_scale, "is.na" = function(x, ...) {
    if (identical(substitute(x), quote(a))) stop("redundant is.na call")
    base::`is.na`(x, ...)
  })
  e <- rep(c(2, 4, 6), each = 1200L)
  n <- length(e)
  u <- matrix(0.01, n, 3L)
  valid <- rep(TRUE, n)
  z <- f(e, e - 1, e + 1, u, FALSE, valid)
  expect_identical(z, .ci_scale(e, e - 1, e + 1, u, FALSE, valid))
})

test_that("Reuse all independent fields for confidence run comparisons", {
  f <- with_test_bindings(.ci_scale, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(parts)) && !missing(i) && identical(substitute(i), quote(names(sampled)))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  })
  e <- rep(c(2, 4, 6), each = 1200L)
  n <- length(e)
  u <- matrix(rep(c(0.01, 0.1, 0.001), each = n), n, 3L)
  valid <- rep(TRUE, n)
  z <- f(e, e - 1, e + 1, u, FALSE, valid)
  expect_identical(z, .ci_scale(e, e - 1, e + 1, u, FALSE, valid))
})

test_that("Reuse native group indices for confidence diagnostics", {
  f <- with_test_bindings(.ci_scale, "as.integer" = function(x, ...) {
    if (identical(substitute(x), quote(groups))) stop("redundant as.integer call")
    base::`as.integer`(x, ...)
  })
  e <- rep(c(2, 4, 6), 1000L)
  n <- length(e)
  u <- matrix(0.01, n, 3L)
  valid <- rep(TRUE, n)
  z <- f(e, e - 1, e + 1, u, FALSE, valid)
  expect_identical(z, .ci_scale(e, e - 1, e + 1, u, FALSE, valid))
})

test_that("Reuse both precision half widths across additive interval checks", {
  f <- with_test_bindings(.ci_scale, "/" = function(x, ...) {
    if (identical(substitute(x), quote(ul)) && { seen <<- seen + 1L; seen > 1L }) stop("redundant / call")
    base::`/`(x, ...)
  })
  seen <- 0L
  e <- seq_len(2000L)
  n <- length(e)
  u <- matrix(0.01, n, 3L)
  valid <- rep(TRUE, n)
  z <- f(e, e - 1, e + 1, u, FALSE, valid)
  expect_identical(z, .ci_scale(e, e - 1, e + 1, u, FALSE, valid))
})

test_that("Skip the upper ratio bound when every logarithmic gap is wide", {
  f <- with_test_bindings(.ci_scale, "max" = function(x, ...) {
    if (identical(substitute(x), quote(relative))) stop("redundant max call")
    base::`max`(x, ...)
  })
  e <- seq_len(2000L)
  n <- length(e)
  u <- matrix(0.01, n, 3L)
  valid <- rep(TRUE, n)
  z <- f(e, e / 2, e * 2, u, TRUE, valid)
  expect_identical(z, .ci_scale(e, e / 2, e * 2, u, TRUE, valid))
})

test_that("Check one captured confidence number for finiteness only once", {
  f <- with_test_bindings(.ci_extract, "max" = function(x, ...) {
    if (identical(substitute(x), quote(v))) stop("redundant max call")
    base::`max`(x, ...)
  })
  z <- f("1.25 (1.00, 1.50)")
  expect_identical(z$estimate, 1.25)
  expect_identical(z$valid, TRUE)
})

test_that("Use complete interval match positions directly after overflow rejection", {
  f <- with_test_bindings(.ci_extract, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(hit)) && !missing(i) && identical(substitute(i), quote(ok))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  })
  x <- sprintf("%d (0, 9999)", 1:1500)
  x[[500L]] <- "1e999 (0, 1)"
  z <- f(x)
  expect_identical(which(!z$valid), 500L)
  expect_identical(z, .ci_extract(x))
})

test_that("Reuse extracted numeric tokens when all interval fields are finite", {
  f <- with_test_bindings(.ci_extract, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(g)) && !missing(i) && identical(substitute(i), quote(c(1L, 3L, 5L))) &&
        { copies <<- copies + 1L; copies > 1L }) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  })
  copies <- 0L
  x <- sprintf("%d (%d, %d)", 1:1500, 0:1499, 2:1501)
  z <- f(x)
  expect_identical(z$estimate, as.double(1:1500))
  expect_identical(z, .ci_extract(x))
})

test_that("Choose the decimal location scan from the first interval token", {
  f <- with_test_bindings(.ci_extract, "min" = function(x, ...) {
    if (identical(substitute(x), quote(at))) stop("redundant min call")
    base::`min`(x, ...)
  })
  x <- sprintf("%d (%d, %d)", 1:1500, 0:1499, 2:1501)
  z <- f(x)
  expect_identical(z$estimate, as.double(1:1500))
  expect_identical(z, .ci_extract(x))
})

test_that("Skip absent-dot checks after finding a decimal in the leading token", {
  f <- with_test_bindings(.ci_extract, "max" = function(x, ...) {
    if (identical(substitute(x), quote(at))) stop("redundant max call")
    base::`max`(x, ...)
  })
  x <- c("1.00 (0.9, 1.1)", "2 (1, 3)")
  z <- f(x)
  expect_equal(z$digits, c(2, 0))
  expect_identical(z, .ci_extract(x))
})

test_that("Stop decimal precision checks on smaller interior widths", {
  f <- with_test_bindings(.ci_extract, "max" = function(x, ...) {
    if (identical(substitute(x), quote(values)) && x[[1L]] == 2) stop("redundant max call")
    base::`max`(x, ...)
  })
  x <- sprintf("%d.00 (0, 4000)", 1:1500)
  x[[450L]] <- "450 (0, 4000)"
  expect_equal(f(x)$digits[[450L]], 0)
  expect_identical(f(x), .ci_extract(x))
})

test_that("Avoid a repeated-unit comparison for fully shared interval tokens", {
  f <- with_test_bindings(.ci_extract, "all" = function(x, ...) {
    if (identical(substitute(x), quote(common == common[[1L]]))) stop("redundant all call")
    base::`all`(x, ...)
  })
  x <- sprintf("%d (%d, %d)", 1:1500, 1:1500, 1:1500)
  z <- f(x)
  expect_identical(z$lower, as.double(1:1500))
  expect_identical(z, .ci_extract(x))
})

test_that("Keep an absent trailing-text mask when restoring partial intervals", {
  f <- with_test_bindings(.ci_extract, "rep.int" = function(x, ...) {
    if (identical(substitute(x), quote(missing)) && isFALSE(x)) stop("redundant rep.int call")
    base::`rep.int`(x, ...)
  })
  x <- c("1 (0, 2)", "n/a", NA, "2 [1, 3]")
  z <- f(x)
  expect_identical(z$trailing, rep(FALSE, 4L))
  expect_identical(z$valid, c(TRUE, FALSE, FALSE, TRUE))
})

test_that("Reuse the bound for a scalar confidence precision", {
  f <- with_test_bindings(stat_ci_parse, "min" = function(x, ...) {
    if (identical(substitute(x), quote(d))) stop("redundant min call")
    base::`min`(x, ...)
  })
  x <- rep("2.00 (1.50, 2.50)", 2000L)
  expect_identical(f(x, output = "ci", exp = FALSE, digits = 3L), stat_ci_parse(x, output = "ci", exp = FALSE, digits = 3L))
})

test_that("Avoid a minimum precision vector when every interval has decimals", {
  f <- with_test_bindings(stat_ci_parse, "pmax" = function(x, ...) {
    if (identical(substitute(x), quote(d))) stop("redundant pmax call")
    base::`pmax`(x, ...)
  })
  x <- rep(c("1.00 (0.50, 1.50)", NA, "2.00 (1.50, 2.50)"), 800L)
  expect_identical(f(x, level = 0.95, exp = FALSE), stat_ci_parse(x, level = 0.95, exp = FALSE))
})

test_that("Use the first sign to choose a null confidence range check", {
  f <- with_test_bindings(stat_ci_parse, "min" = function(x, ...) {
    if (identical(substitute(x), quote(e_s))) stop("redundant min call")
    base::`min`(x, ...)
  })
  x <- rep("-2.0 (-3.0, -1.0)", 2000L)
  expect_identical(f(x, output = "p", exp = FALSE), stat_ci_parse(x, output = "p", exp = FALSE))
})

test_that("Stop a constant confidence statistic check at a smaller internal score", {
  f <- with_test_bindings(stat_ci_parse, "max" = function(x, ...) {
    if (identical(substitute(x), quote(z))) stop("redundant max call")
    base::`max`(x, ...)
  })
  x <- rep(c("3 (2, 4)", "1 (0, 2)", "3 (2, 4)"), 600L)
  expect_identical(f(x, output = "p", exp = FALSE), stat_ci_parse(x, output = "p", exp = FALSE))
})

test_that("Use a scalar probability directly for repeated confidence tails", {
  f <- with_test_bindings(stat_ci_parse, "min" = function(x, ...) {
    if (identical(substitute(x), quote(Inf)) && length(list(...)[[1L]]) == 1L) stop("redundant min call")
    base::`min`(x, ...)
  })
  x <- rep("2.00 (1.50, 2.50)", 2000L)
  expect_identical(f(x, output = "p", exp = FALSE), stat_ci_parse(x, output = "p", exp = FALSE))
})

test_that("Choose a rounded confidence zero check by endpoint sign", {
  f <- with_test_bindings(stat_ci_parse, "min" = function(x, ...) {
    if (identical(substitute(x), quote(v)) && length(x) == 1L && x[[1L]] < 0) stop("redundant min call")
    base::`min`(x, ...)
  })
  x <- rep("-2.0 (-3.0, -1.0)", 2000L)
  expect_identical(f(x, exp = FALSE, digits = 2L), stat_ci_parse(x, exp = FALSE, digits = 2L))
})

test_that("Exclude strict order for repeated confidence values at equal endpoints", {
  f <- with_test_bindings(stat_ci_parse, "is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(ordered)) && isTRUE(list(...)$strictly)) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  })
  x <- rep(c("3 (2, 4)", "1 (0, 2)", "3 (2, 4)"), 600L)
  expect_identical(f(x, exp = FALSE, digits = 2L), stat_ci_parse(x, exp = FALSE, digits = 2L))
})

test_that("Skip an increasing scan for decreasing mixed-precision intervals", {
  f <- with_test_bindings(stat_ci_parse, "is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(v))) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  })
  x <- sprintf(ifelse((1:1500) %% 2L == 0L, "%.1f (%.1f, %.1f)", "%.2f (%.2f, %.2f)"),
               1500:1, 1499:0, 1501:2)
  expect_identical(f(x, exp = FALSE), stat_ci_parse(x, exp = FALSE))
})

test_that("Index partial confidence output once across styles and numeric fields", {
  f <- with_test_bindings(stat_ci_parse, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(est)) && !missing(i) && identical(substitute(i), quote(valid)) && is.logical(i)) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  })
  x <- rep(c("1.00 (0.50, 1.50)", NA, "2.00 (1.50, 2.50)"), 800L)
  expect_identical(f(x, output = "ci_p", exp = FALSE), stat_ci_parse(x, output = "ci_p", exp = FALSE))
})

test_that("Keep captured interval precision separate from normalized separators", {
  f <- .ci_extract

  x <- c("2.0 (1.23,\u00a03)", "2 [1; 4.125]", "unknown")
  out <- f(x)
  expect_identical(out$digits, c(2, 3, 2))
  expect_equal(out$unit[1L, ], c(0.1, 0.01, 1))
  expect_identical(f(x[1L])$digits, 2)
})

test_that("Return early for short lists of empty or missing interval labels", {
  f <- with_test_bindings(.ci_unparsed_count, "validEnc" = function(x, ...) {
    stop("unnecessary validEnc work")
    base::`validEnc`(x, ...)
  })
  expect_identical(f(c(NA_character_, "", NA_character_)), 0L)
  expect_identical(f(character()), 0L)
})

test_that("Build missing interval fields directly for blank ASCII columns", {
  f <- with_test_bindings(.ci_extract, ".ci_extract" = function(x, ...) {
    stop("unnecessary .ci_extract work")
    .ci_extract(x, ...)
  })
  for (v in c(NA_character_, "   ", "")) {
    x <- rep(v, 1200L)
    result <- f(x)
    expect_identical(result$digits, rep(2L, 1200L))
    expect_identical(result$unit, matrix(NA_real_, 1200L, 3L))
    expect_false(any(result$valid | result$trailing))
    expect_null(f(x, need_style = FALSE)$open)
  }
})

test_that("Expand different rounding units of a repeated interval by column counts", {
  f <- with_test_bindings(.ci_extract, "rep" = function(x, ...) {
    if (identical(substitute(x), quote(value))) stop("unnecessary rep work")
    base::`rep`(x, ...)
  })
  x <- rep("1.21 (1.0, 2)", 1300L)
  expect_identical(f(x)$unit, matrix(rep(c(.01, .1, 1), each = 1300L), ncol = 3L))
})

test_that("Expand interval runs with units without allocating a full row lookup", {
  f <- with_test_bindings(.ci_extract, "rep.int" = function(x, ...) {
    if (identical(substitute(x), quote(from))) stop("unnecessary rep.int work")
    base::`rep.int`(x, ...)
  })
  blocks <- c("1.22 (1, 1.4)", "3.1 [3.0, 3.20]", NA, "1.22 (1, 1.4)")
  sizes <- c(451L, 302L, 400L, 365L)
  z <- f(rep.int(blocks, sizes))
  i <- rep.int(seq_along(blocks), sizes)
  expect_identical(z$unit, .ci_extract(blocks)$unit[i, , drop = FALSE])
  expect_identical(z$valid, !is.na(blocks[i]))
})

test_that("Avoid full run detection for rapidly alternating interval labels", {
  f <- with_test_bindings(.ci_extract, "getNamespaceExports" = function(x, ...) {
    if (identical(x, "vctrs")) stop("unnecessary getNamespaceExports work")
    base::`getNamespaceExports`(x, ...)
  })
  x <- rep(c("1.25 (1, 1.5)", "2.3 [1.1, 3.5]"), 900L)
  z <- f(x)
  expect_identical(z$estimate, rep(c(1.25, 2.3), 900L))
  expect_identical(z$open, rep(c("(", "["), 900L))
})

test_that("Inspect full non-ASCII interval columns without gathering every row", {
  f <- with_test_bindings(.ci_extract, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(x)) && !missing(i) && identical(substitute(i), quote(rows)) && length(i) == length(x)) stop("unnecessary [ work")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  })
  x <- sprintf("%d\u00a0(1, 1300)", seq_len(1200L))
  x[23L] <- "23\uff081\uff0c1300\uff09"
  z <- f(x)
  expect_identical(z$estimate, as.double(seq_len(1200L)))
  expect_true(all(z$valid))
})

test_that("Inspect sparse interval punctuation once for translation and dash positions", {
  f <- with_test_bindings(.ci_extract, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(xs)) && !missing(i) && identical(substitute(i), quote(candidates))) stop("unnecessary [ work")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  })
  x <- sprintf("%d (0, 2000)", seq_len(1500L))
  x[10:12] <- c("10\uff080\uff0c2000\uff09", "11 (\u20132, 12)", "\u221212 [\u201420, 0]")
  z <- f(x)
  expect_identical(z$estimate[10:12], c(10, 11, -12))
  expect_identical(z$lower[10:12], c(0, -2, -20))
})

test_that("Restrict terminal period checks to decorated interval strings", {
  f <- with_test_bindings(.ci_extract, "endsWith" = function(x, ...) {
    if (length(x) == 1400L) stop("unnecessary endsWith work")
    base::`endsWith`(x, ...)
  })
  x <- sprintf("%d (1, 1400)", seq_len(1400L))
  x[1:4] <- paste0(x[1:4], c("**.", ".* ", " .", " . text"))
  z <- f(x)
  expect_identical(z$estimate, as.double(seq_len(1400L)))
  expect_identical(which(z$trailing), 4L)
})

test_that("Read the anchored estimate using its captured length alone", {
  f <- with_test_bindings(.ci_extract, "[" = function(x, i, j, ...) {
    if (identical(substitute(x), quote(starts)) && !missing(j) && j == 1L) stop("unnecessary [ work")
    { call <- sys.call(); call[[1L]] <- base::`[`; eval(call, parent.frame()) }
  })
  x <- c(" +2.10 (1, 3)", NA_character_, "-1.5e-3 (-.002, 0)")
  expect_identical(f(x)$estimate, c(2.1, NA_real_, -.0015))
  expect_identical(f(x[-2L])$estimate, c(2.1, -.0015))
})

test_that("Share the closing bracket position with trailing text detection", {
  f <- with_test_bindings(.ci_extract, "[" = function(x, i, j, ...) {
    if (identical(substitute(x), quote(starts)) && !missing(j) && j == 6L) stop("unnecessary [ work")
    { call <- sys.call(); call[[1L]] <- base::`[`; eval(call, parent.frame()) }
  })
  x <- c("1 [0,2] after", "bad", "3 (1, 4]", "4 (2\u20136)")
  z <- f(x)
  expect_identical(z$close, c("]", NA, NA, ")"))
  expect_identical(z$trailing, c(TRUE, FALSE, FALSE, FALSE))
})

test_that("Check ASCII interval lengths in bytes when testing for trailing annotations", {
  f <- with_test_bindings(.ci_extract, "nchar" = function(x, ...) {
    if (identical(substitute(x), quote(text)) && !length(list(...))) stop("unnecessary nchar work")
    base::`nchar`(x, ...)
  })
  x <- sprintf("%d (0, 1800)", seq_len(1600L))
  x[[180L]] <- paste0(x[[180L]], " p=0.3")
  expect_identical(which(f(x)$trailing), 180L)
})

test_that("Defer empty trailing flags until finite interval rows are known", {
  f <- with_test_bindings(.ci_extract, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(has_trailing)) && !missing(i) && identical(substitute(i), quote(ok))) stop("unnecessary [ work")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  })
  x <- c("1 (0, 2)", "1e400 (0, 1e400)", "", "2 [1, 3]")
  z <- f(x)
  expect_identical(z$valid, c(TRUE, FALSE, FALSE, TRUE))
  expect_identical(z$trailing, logical(4L))
})

test_that("Decode one numeric token for a constant interval endpoint", {
  f <- with_test_bindings(.ci_extract, ".parse_decimal_tokens" = function(x, ...) {
    if (length(x) > 1L && identical(x[[1L]], "0.000")) stop("unnecessary .parse_decimal_tokens work")
    .parse_decimal_tokens(x)
  })
  x <- sprintf("%d (0.000, %d)", 1:1500, 2:1501)
  z <- f(x)
  expect_identical(z$lower, numeric(1500L))
  expect_identical(z$upper, as.double(2:1501))
  expect_identical(z$digits, rep(3, 1500L))
})

test_that("Derive decimal places directly from compact interval endpoint tokens", {
  f <- with_test_bindings(.ci_extract, ".pvalue_decimal_parts" = function(x, ...) {
    if (length(x) > 1L && identical(x[[1L]], "0.0e-2")) stop("unnecessary .pvalue_decimal_parts work")
    .pvalue_decimal_parts(x)
  })
  x <- sprintf("%d (0.0e-2, %d.01)", 1:1200, 2:1201)
  x[48L] <- "48.1234 (0.0e-2, 49.01)"
  z <- f(x)
  expect_identical(z$unit[, 2L], rep(.001, 1200L))
  expect_identical(z$digits[c(1L, 48L)], c(3, 4))
})

test_that("Recognize whole interval fields before splitting mantissas and powers", {
  f <- with_test_bindings(.ci_extract, ".pvalue_decimal_parts" = function(x, ...) {
    if (length(x) >= 1024L && !any(grepl('[.eE]', x))) stop("unnecessary .pvalue_decimal_parts work")
    .pvalue_decimal_parts(x)
  })
  x <- sprintf("%d (%d, %d)", 1:1300, 0:1299, 2:1301)
  z <- f(x)
  expect_identical(z$digits, numeric(1300L))
  expect_identical(z$unit, matrix(1, 1300L, 3L))
  x[930L] <- "930 (929.5, 931)"
  expect_identical(f(x)$unit[930L, ], c(1, .1, 1))
})

test_that("Allocate unequal fixed rounding units from explicit column lengths", {
  f <- with_test_bindings(.ci_extract, "rep" = function(x, ...) {
    if (identical(substitute(x), quote(10^-places))) stop("unnecessary rep work")
    base::`rep`(x, ...)
  })
  x <- sprintf("%d.20 (%d.0, %d.500)", 1:1200, 0:1199, 2:1201)
  expect_identical(f(x)$unit, matrix(rep(c(.01, .1, .001), each = 1200L), ncol = 3L))
})

test_that("Reject a uniform confidence scale from a different middle observation", {
  f <- with_test_bindings(.ci_scale, "min" = function(x, ...) {
    if (identical(substitute(x), quote(value)) && length(x) == 1550L) stop("unnecessary min work")
    base::`min`(x, ...)
  })
  e <- replace(rep(3, 1550L), 775L, 2)
  n <- length(e)
  u <- matrix(.01, n, 3L)
  valid <- rep(TRUE, n)
  expect_identical(f(e, e - 1, e + 1, u, FALSE, valid),
                   .ci_scale(e, e - 1, e + 1, u, FALSE, valid))
})

test_that("Sample confidence estimates before grouping all scale components", {
  f <- with_test_bindings(.ci_scale, "lapply" = function(x, FUN, ...) {
    if (identical(substitute(x), quote(parts)) && identical(substitute(FUN), "[")) stop("unnecessary lapply work")
    base::`lapply`(x, FUN, ...)
  })
  e <- c(4, seq_len(1499L))
  n <- length(e)
  u <- matrix(.01, n, 3L)
  valid <- rep(TRUE, n)
  expect_identical(f(e, e - 1, e + 1, u, FALSE, valid),
                   .ci_scale(e, e - 1, e + 1, u, FALSE, valid))
})

test_that("Stop confidence run probes when too few neighbours still agree", {
  f <- with_test_bindings(.ci_scale, "Reduce" = function(x, ...) {
    stop("unnecessary Reduce work")
    base::`Reduce`(x, ...)
  })
  e <- rep(c(2, 3, 4), 600L)
  n <- length(e)
  u <- matrix(.01, n, 3L)
  valid <- rep(TRUE, n)
  expect_identical(f(e, e - 1, e + 1, u, "auto", valid),
                   .ci_scale(e, e - 1, e + 1, u, "auto", valid))
})

test_that("Share half units across equally precise interval coordinates", {
  f <- with_test_bindings(.ci_scale, "/" = function(x, y) {
    if ((identical(substitute(x), quote(ul)) || identical(substitute(x), quote(uh))) && identical(y, 2)) stop("unnecessary / work")
    base::`/`(x, y)
  })
  e <- seq_len(1600L)
  n <- length(e)
  u <- matrix(.01, n, 3L)
  valid <- rep(TRUE, n)
  expect_identical(f(e, e - 1, e + 1, u, "auto", valid),
                   .ci_scale(e, e - 1, e + 1, u, "auto", valid))
})

test_that("Avoid masking interval violations when every input parsed successfully", {
  f <- with_test_bindings(.ci_scale, "&" = function(x, y) {
    if (identical(substitute(x), quote(valid)) && length(x) == 1500L) stop("unnecessary & work")
    base::`&`(x, y)
  })
  e <- seq_len(1500L)
  n <- length(e)
  u <- matrix(.01, n, 3L)
  valid <- rep(TRUE, n)
  expect_identical(f(e, e - 1, e + 1, u, FALSE, valid),
                   .ci_scale(e, e - 1, e + 1, u, FALSE, valid))
})

test_that("Skip scale scoring for batches without any usable interval", {
  f <- with_test_bindings(.ci_scale, "-" = function(x, y) {
    if (identical(substitute(x), quote(hi)) && identical(substitute(y), quote(lo))) stop("unnecessary - work")
    if (missing(y)) base::`-`(x) else base::`-`(x, y)
  })
  e <- c(2, 3, 5)
  for (scale in list(TRUE, FALSE, "auto")) {
    z <- f(e, e + 1, e, matrix(.01, 3L, 3L), scale, rep(TRUE, 3L))
    expect_identical(z, list(is_exp = logical(3L), invalid = rep(TRUE, 3L),
                             ambiguous = logical(3L), asymmetric = logical(3L)))
  }
})

test_that("Gather overflowing interval coordinates once for finite rescaling", {
  f <- .ci_scale
  reads <- 0L
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(est)) && !missing(i) && identical(substitute(i), quote(wide)) && { reads <<- reads + 1L; reads > 1L }) stop("unnecessary [ work")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  e <- c(-1e306, 0, 1e306)
  lo <- rep(-1.6e308, 3L)
  hi <- rep(1.7e308, 3L)
  u <- matrix(.1, 3L, 3L)
  ok <- rep(TRUE, 3L)
  expect_identical(f(e, lo, hi, u, FALSE, ok), .ci_scale(e, lo, hi, u, FALSE, ok))
})

test_that("Share the scaled span across extreme asymmetry and rounding calculations", {
  f <- .ci_scale
  spans <- 0L
  environment(f) <- list2env(list("-" = function(x, y) {
    if (identical(substitute(x), quote(h)) && identical(substitute(y), quote(l)) &&
      { spans <<- spans + 1L; spans > 1L }) stop("unnecessary - work")
    if (missing(y)) base::`-`(x) else base::`-`(x, y)
  }), parent = environment(f))
  e <- c(-1e306, 0, 1e306)
  lo <- rep(-1.6e308, 3L)
  hi <- rep(1.7e308, 3L)
  u <- matrix(.1, 3L, 3L)
  ok <- rep(TRUE, 3L)
  expect_identical(f(e, lo, hi, u, "auto", ok), .ci_scale(e, lo, hi, u, "auto", ok))
})

test_that("Rule out ratio eligibility for wholly nonpositive confidence limits", {
  f <- with_test_bindings(.ci_scale, ">" = function(x, y) {
    if (identical(substitute(x), quote(lo)) && length(x) >= 1024L) stop("unnecessary > work")
    base::`>`(x, y)
  })
  e <- -seq_len(1400L)
  n <- length(e)
  u <- matrix(.01, n, 3L)
  valid <- rep(TRUE, n)
  expect_identical(f(e, e - 1, e + 1, u, "auto", valid),
                   .ci_scale(e, e - 1, e + 1, u, "auto", valid))
})

test_that("Reuse selected positive positions for partial log scale estimates", {
  f <- with_test_bindings(.ci_scale, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(lo)) && !missing(i) && identical(substitute(i), quote(pos)) && is.logical(i) && length(i) >= 1024L) stop("unnecessary [ work")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  })
  e <- seq_len(1600L) - 1250
  n <- length(e)
  u <- matrix(.01, n, 3L)
  valid <- rep(TRUE, n)
  expect_identical(f(e, e - 1, e + 1, u, "auto", valid),
                   .ci_scale(e, e - 1, e + 1, u, "auto", valid))
})

test_that("Index close ratios once when logarithm methods differ across rows", {
  f <- with_test_bindings(.ci_scale, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(relative)) && !missing(i) && identical(substitute(i), quote(close)) && is.logical(i) && length(i) >= 1024L) stop("unnecessary [ work")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  })
  e <- seq_len(1350L) + 1
  n <- length(e)
  u <- matrix(.01, n, 3L)
  valid <- rep(TRUE, n)
  expect_identical(f(e, e - 1, e + 1, u, TRUE, valid),
                   .ci_scale(e, e - 1, e + 1, u, TRUE, valid))
})

test_that("Compute forced ratio diagnostics on positive rows before restoring flags", {
  f <- with_test_bindings(.ci_scale, "rep.int" = function(x, times) {
    if (identical(x, Inf) && times == 1300L) stop("unnecessary rep.int work")
    base::`rep.int`(x, times)
  })
  e <- seq_len(1300L) - 1100
  n <- length(e)
  u <- matrix(.01, n, 3L)
  valid <- rep(TRUE, n)
  expect_identical(f(e, e - 1, e + 1, u, TRUE, valid),
                   .ci_scale(e, e - 1, e + 1, u, TRUE, valid))
})

test_that("Compare automatic scale scores directly for fully positive intervals", {
  f <- with_test_bindings(.ci_scale, "&" = function(x, y) {
    if (identical(substitute(x), quote(pos))) stop("unnecessary & work")
    base::`&`(x, y)
  })
  e <- c(1, 4, 8, 16)
  u <- matrix(1e-5, 4L, 3L)
  z <- f(e, e / 2, e * 2, u, "auto", rep(TRUE, 4L))
  expect_identical(z$is_exp, rep(TRUE, 4L))
  expect_false(any(z$ambiguous))
})

test_that("Use the agreed interval scale directly when votes are complete", {
  f <- with_test_bindings(.ci_scale, "&" = function(x, y) {
    if (identical(substitute(x), quote(ok)) && identical(substitute(y), quote(!log_wins))) stop("unnecessary & work")
    base::`&`(x, y)
  })
  u <- matrix(c(.001, 2), 2L, 3L)
  for (lo in c(-1, 1)) {
    z <- f(c(2, 2), c(lo, 1), c(4, 3), u, "auto", c(TRUE, TRUE))
    expect_identical(z$is_exp, rep(lo == 1, 2L))
    expect_identical(z$ambiguous, logical(2L))
  }
})

test_that("Select mixed scale excess by replacing only ratio rows", {
  f <- with_test_bindings(.ci_scale, "ifelse" = function(x, ...) {
    if (identical(substitute(x), quote(is_exp))) stop("unnecessary ifelse work")
    base::`ifelse`(x, ...)
  })
  e <- seq_len(1600L)
  lo <- -e
  hi <- 3 * e
  ratio <- seq(2L, 1600L, by = 5L)
  lo[ratio] <- e[ratio] / 2
  hi[ratio] <- e[ratio] * 2
  z <- f(e, lo, hi, matrix(1e-4, 1600L, 3L), "auto", rep(TRUE, 1600L))
  expect_identical(which(z$is_exp), ratio)
  expect_false(any(z$asymmetric))
})

test_that("Keep bare terminal periods out of the interval whitespace pass", {
  f <- with_test_bindings(.ci_extract, "sub" = function(x, replacement, subject, ...) {
    if (identical(substitute(x), quote(suffix)) && any(endsWith(subject, "."))) stop("unnecessary sub work")
    base::`sub`(x, replacement, subject, ...)
  })
  x <- c("2 (1, 3).", "3 [1, 5].* ", "1 (0, 2)**.", "4 [3, 5]. note")
  z <- f(x)
  expect_identical(z$estimate, c(2, 3, 1, 4))
  expect_identical(which(z$trailing), 4L)
})

test_that("Avoid additive standard error checks for full ratio batches", {
  f <- with_test_bindings(stat_ci_parse, "min" = function(x, ...) {
    if (identical(substitute(x), quote(se))) stop("unnecessary min work")
    base::`min`(x, ...)
  })
  x <- c("2.00 (1.00, 4.00)", "0.50 [0.25, 1.00]")
  expect_identical(f(x, exp = TRUE, output = "ci_p", level = .90),
                   stat_ci_parse(x, exp = TRUE, output = "ci_p", level = .90))
})

test_that("Restore uniformly narrow ratio limits without ordinary adjusted bounds", {
  f <- with_test_bindings(stat_ci_parse, "exp" = function(x, ...) {
    if (identical(substitute(x), quote(l_s))) stop("unnecessary exp work")
    base::`exp`(x, ...)
  })
  x <- rep(sprintf("%.15f (%.15f, %.15f)", 2, 2 - 1e-12, 2 + 1e-12), 130L)
  run <- function(fn) suppressWarnings(fn(x, output = "ci_p", level = .9, exp = TRUE, digits = 15L))
  expect_identical(run(f), run(stat_ci_parse))
})

test_that("Use the complete interval sequence when every log gap is narrow", {
  f <- with_test_bindings(stat_ci_parse, "which" = function(x, ...) {
    if (identical(substitute(x), quote(close))) stop("unnecessary which work")
    base::`which`(x, ...)
  })
  x <- rep(sprintf("%.15f (%.15f, %.15f)", 2, 2 - 1e-12, 2 + 1e-12), 130L)
  run <- function(fn) suppressWarnings(fn(x, output = "p", level = NULL, exp = TRUE, digits = 15L))
  expect_identical(run(f), run(stat_ci_parse))
})

test_that("Use working estimates directly for uniformly narrow asymmetric ratios", {
  f <- with_test_bindings(stat_ci_parse, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(e_s)) && !missing(i) && identical(substitute(i), quote(tight))) stop("unnecessary [ work")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  })
  x <- rep(sprintf("%.15f (%.15f, %.15f)", 2, 2 - 1e-12, 2 + 15e-12), 130L)
  run <- function(fn) suppressWarnings(fn(x, output = "p", level = .9, exp = TRUE, digits = 15L))
  expect_identical(run(f), run(stat_ci_parse))
})

test_that("Choose the null-facing width once for same-sign narrow ratio estimates", {
  f <- with_test_bindings(stat_ci_parse, "ifelse" = function(x, ...) {
    if (identical(substitute(x), quote(centers > 0))) stop("unnecessary ifelse work")
    base::`ifelse`(x, ...)
  })
  x <- rep(sprintf("%.15f (%.15f, %.15f)", 2, 2 - 1e-12, 2 + 15e-12), 130L)
  run <- function(fn) suppressWarnings(fn(x, output = "ci_p", level = .9, exp = TRUE, digits = 15L))
  expect_identical(run(f), run(stat_ci_parse))
})

test_that("Scale fully asymmetric tight ratio limits from their two half widths", {
  f <- with_test_bindings(stat_ci_parse, "*" = function(x, y) {
    if (identical(substitute(x), quote(z_new)) && identical(substitute(y), quote(tight_se))) stop("unnecessary * work")
    base::`*`(x, y)
  })
  x <- rep(sprintf("%.15f (%.15f, %.15f)", 2, 2 - 1e-12, 2 + 15e-12), 130L)
  run <- function(fn) suppressWarnings(fn(x, output = "ci", level = .9, exp = TRUE, digits = 15L))
  expect_identical(run(f), run(stat_ci_parse))
})

test_that("Use instability flags directly for complete additive intervals", {
  f <- with_test_bindings(stat_ci_parse, "which" = function(x, ...) {
    if (identical(substitute(x), quote(valid & !is_exp & unstable))) stop("unnecessary which work")
    base::`which`(x, ...)
  })
  x <- c("1e-310 (0, 2e-310)", "2.00 (1.00, 3.00)")
  expect_identical(f(x, output = "p", exp = FALSE), stat_ci_parse(x, output = "p", exp = FALSE))
  expect_identical(f(x, exp = FALSE, level = .9, digits = 5L),
                   stat_ci_parse(x, exp = FALSE, level = .9, digits = 5L))
})

test_that("Reuse finite coordinates for the extreme interval scaling factor", {
  f <- stat_ci_parse
  reads <- 0L
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(e_s)) && !missing(i) && identical(substitute(i), quote(rescale)) && { reads <<- reads + 1L; reads > 1L }) stop("unnecessary [ work")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  x <- c("1e-310 (0, 2e-310)", "2.00 (1.00, 3.00)")
  expect_identical(f(x, output = "p", exp = FALSE), stat_ci_parse(x, output = "p", exp = FALSE))
})

test_that("Allocate interval restoration factors only when bounds will be returned", {
  f <- with_test_bindings(stat_ci_parse, "rep" = function(x, times, ...) {
    if (identical(x, 1) && identical(substitute(times), quote(length(est)))) stop("unnecessary rep work")
    if (missing(times)) base::rep(x, ...) else base::rep(x, times, ...)
  })
  x <- rep(c("1e-310 (0, 2e-310)", "2.00 (1.00, 3.00)"), 600L)
  expect_identical(f(x, output = "p", level = .9, exp = FALSE),
                   stat_ci_parse(x, output = "p", level = .9, exp = FALSE))
})

test_that("Recover tiny interval probabilities from a single tail selection", {
  f <- stat_ci_parse
  reads <- 0L
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(z)) && !missing(i) && identical(substitute(i), quote(underflow)) && { reads <<- reads + 1L; reads > 1L }) stop("unnecessary [ work")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  x <- c("38.45 (36.49, 40.41)", "1.00 (1.00, 2.00)", "0 (-1, 1)")
  run <- function(fn) suppressWarnings(fn(x, output = "p", exp = FALSE))
  expect_identical(run(f), run(stat_ci_parse))
})

test_that("Skip null position vectors for uniformly zero confidence estimates", {
  f <- with_test_bindings(stat_ci_parse, "which" = function(x, ...) {
    if (identical(substitute(x), quote(e_s == 0))) stop("unnecessary which work")
    base::`which`(x, ...)
  })
  x <- rep(c("0.00 (-1.00, 1.00)", "0.00 (-0.80, 0.80)"), 600L)
  expect_identical(f(x, output = "p", exp = FALSE), rep(1, 1200L))
  expect_identical(f(rep("1.00 (0.50, 2.00)", 1200L), output = "p", exp = TRUE),
                   rep(1, 1200L))
})

test_that("Render repeated interval probabilities before expanding their labels", {
  f <- with_test_bindings(stat_ci_parse, "stat_pval" = function(x, ...) {
    if (length(x) >= 1024L) stop("unnecessary stat_pval work")
    stat_pval(x, ...)
  })
  x <- rep(c("1.00 (0.00, 2.00)", "2.00 (0.00, 4.00)"), 650L)
  for (out in c("p_star", "ci_p")) {
    expected <- stat_ci_parse(x[1:2], output = out, exp = FALSE)
    expect_identical(f(x, output = out, exp = FALSE), rep(expected, 650L))
  }
})

test_that("Build mixed interval probability prefixes without recycling both alternatives", {
  f <- with_test_bindings(stat_ci_parse, "ifelse" = function(x, ...) {
    if (identical(substitute(x), quote(bound))) stop("unnecessary ifelse work")
    base::`ifelse`(x, ...)
  })
  x <- rep(c("0 (-1, 1)", "10 (9, 11)"), 130L)
  expected <- rep(c("0 (-1, 1), p=1.000", "10 (9, 11), p<0.001"), 130L)
  expect_identical(f(x, output = "ci_p", exp = FALSE), expected)
})

test_that("Use freshly formatted valid intervals for partial probability and star labels", {
  f <- with_test_bindings(stat_ci_parse, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(ci_str)) && !missing(i) && identical(substitute(i), quote(valid))) stop("unnecessary [ work")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  })
  x <- rep(c("1.00 (0.00, 2.00)", NA_character_, "", "2.00 (1.00, 3.00)"), 320L)
  names(x) <- seq_along(x)
  for (out in c("ci_p", "ci_star")) {
    z <- f(x, output = out, exp = FALSE)
    expect_identical(z, stat_ci_parse(x, output = out, exp = FALSE))
    expect_identical(z[2:3], x[2:3])
  }
})

test_that("Reuse the single validated display width for interval precision bounds", {
  f <- with_test_bindings(stat_ci_parse, "max" = function(x, ...) {
    if (identical(substitute(x), quote(d)) && length(x) == 1L) stop("unnecessary max work")
    base::`max`(x, ...)
  })
  x <- c("1.0 (0, 2)", "2.0 [1, 3]")
  expect_identical(f(x, digits = 2, exp = FALSE), c("1.00 (0.00, 2.00)", "2.00 [1.00, 3.00]"))
  expect_error(f("10 (1, 19)", digits = 8190, exp = FALSE), "8192-byte")
})

test_that("Check fixed high-precision interval byte limits at the finite extrema", {
  f <- with_test_bindings(stat_ci_parse, "trunc" = function(x, ...) {
    if (length(x) > 2L) stop("unnecessary trunc work")
    base::`trunc`(x, ...)
  })
  x <- sprintf("%d (%d, %d)", -70:70, -71:69, -69:71)
  expect_identical(f(x, output = "p", exp = FALSE, digits = 7900),
                   stat_ci_parse(x, output = "p", exp = FALSE))
  expect_error(f(x, output = "p", exp = FALSE, digits = 8190), "8192-byte")
})

test_that("Format fixed precision interval columns with a single conversion template", {
  f <- with_test_bindings(stat_ci_parse, "sprintf" = function(x, ...) {
    if (identical(x, "%.*f") && length(..2) >= 128L) stop("unnecessary sprintf work")
    base::`sprintf`(x, ...)
  })
  i <- seq_len(1400L)
  x <- sprintf("%d.25 (%d.25, %d.25)", i, i - 1L, i + 1L)
  expect_identical(f(x, exp = FALSE), x)
})

test_that("Render rounded whole interval values with native integer conversion", {
  f <- with_test_bindings(stat_ci_parse, "sprintf" = function(x, ...) {
    if (identical(x, "%.0f") && length(..1) >= 128L) stop("unnecessary sprintf work")
    base::`sprintf`(x, ...)
  })
  i <- -700:700
  x <- sprintf("%d (%d, %d)", i, i - 1L, i + 1L)
  expect_identical(f(x, exp = FALSE), x)
  large <- c(x, "3000000000 (2999999999, 3000000001)")
  expect_identical(stat_ci_parse(large, exp = FALSE), large)
})

test_that("Use a midpoint to rule out constant interval values before computing extrema", {
  f <- with_test_bindings(stat_ci_parse, "min" = function(x, ...) {
    if (identical(substitute(x), quote(v)) && length(x) == 1600L && x[[1L]] == 2 && x[[800L]] == 3) stop("unnecessary min work")
    base::`min`(x, ...)
  })
  x <- rep("2.00 (1.00, 3.00)", 1600L)
  x[[800L]] <- "3.00 (2.00, 4.00)"
  expect_identical(f(x, exp = FALSE), x)
  x[[800L]] <- "3.0 (2.0, 4.0)"
  expect_identical(f(x, exp = FALSE), x)
})

test_that("Count mixed precision sample keys without allocating grouping identifiers", {
  f <- with_test_bindings(stat_ci_parse, "attr" = function(x, ...) {
    if (identical(substitute(x), quote(vctrs::vec_group_id(keys)))) stop("unnecessary attr work")
    base::`attr`(x, ...)
  })
  x <- rep(c("1.2 (0.2, 2.2)", "4.25 (3.25, 5.25)", "7 (6, 8)"), 600L)
  expect_identical(f(x, exp = FALSE), x)
})

test_that("Assemble a single interval label for identical valid strings", {
  f <- with_test_bindings(stat_ci_parse, "paste0" = function(x, ...) {
    if (identical(substitute(x), quote(fmt(est, precision))) && length(x) >= 1024L) stop("unnecessary paste0 work")
    base::`paste0`(x, ...)
  })
  x <- stats::setNames(rep("1.25 [0.75, 1.75]", 1400L), seq_len(1400L))
  expect_identical(f(x, exp = FALSE), x)
  expect_identical(f(x, exp = FALSE, level = .80), stat_ci_parse(x, exp = FALSE, level = .80))
})

test_that("Expand identical confidence labels after adding probabilities or stars", {
  f <- with_test_bindings(stat_ci_parse, "paste0" = function(x, ...) {
    if (identical(substitute(x), quote(intervals)) && length(x) > 1L) stop("unnecessary paste0 work")
    base::`paste0`(x, ...)
  })
  x <- rep("3.00 [1.50, 6.00]", 1300L)
  for (out in c("ci_p", "ci_star")) {
    expected <- stat_ci_parse(x[[1L]], output = out, exp = TRUE, level = .90)
    expect_identical(f(x, output = out, exp = TRUE, level = .90), rep(expected, 1300L))
  }
})

test_that("Join varying intervals with P labels in one pass for complete columns", {
  f <- with_test_bindings(stat_ci_parse, "paste0" = function(x, ...) {
    if (identical(substitute(x), quote(intervals)) && length(x) > 1000L) stop("unnecessary paste0 work")
    base::`paste0`(x, ...)
  })
  i <- seq_len(1450L)
  x <- sprintf("%d (%d, %d)", i, i - 1L, i + 1L)
  z <- f(x, output = "ci_p", exp = FALSE)
  expect_identical(z, paste0(x, c(", p=0.050", rep(", p<0.001", 1449L))))
})

test_that("Build annotated intervals directly for valid rows of partial character input", {
  f <- with_test_bindings(stat_ci_parse, "paste0" = function(x, ...) {
    if (identical(substitute(x), quote(intervals))) stop("unnecessary paste0 work")
    base::`paste0`(x, ...)
  })
  x <- rep(c("0 (-1, 1)", NA_character_, "", "10 (9, 11)"), 400L)
  expected <- rep(c("0 (-1, 1), p=1.000", NA_character_, "", "10 (9, 11), p<0.001"), 400L)
  expect_identical(f(x, output = "ci_p", exp = FALSE), expected)
})

test_that("Reuse rendered estimates when an interval limit shares the same numeric vector", {
  f <- stat_ci_parse
  calls <- 0L
  environment(f) <- list2env(list("round" = function(x, ...) {
    if (length(x) == 1300L && { calls <<- calls + 1L; calls > 2L }) stop("unnecessary round work")
    base::`round`(x, ...)
  }), parent = environment(f))
  i <- seq_len(1300L)
  x <- sprintf("%d.00 (%d.00, %d.00)", i, i, i + 1L)
  expect_identical(suppressWarnings(f(x, exp = FALSE)), x)
  calls <- 0L
  y <- sprintf("%d.00 (%d.00, %d.00)", i, i - 1L, i)
  expect_identical(suppressWarnings(f(y, exp = FALSE)), y)
})

test_that("Skip Unicode conversion checks for short ASCII confidence intervals", {
  x <- c(a = "2 [1, 3]", b = "-0.1 (-2 to 0)", c = NA)
  expect_identical(.ci_extract(x)$lower, c(1, -2, NA))
})

test_that("Trim interval end periods with their preceding stars in one pass", {
  x <- paste0("2 (1, 3)", c("***.", " \u2003. *", "..", "."))
  expect_identical(.ci_extract(x)$trailing, c(FALSE, FALSE, TRUE, FALSE))
})

test_that("Avoid copying a period mask when only trailing marks were trimmed", {
  x <- c("1 (0,2) *", "1 (0,2). **", "1 (0,2) text ")
  expect_identical(.ci_extract(x)$trailing, c(FALSE, FALSE, TRUE))
})

test_that("Reject unpaired interval brackets before extracting their numeric fields", {
  x <- c("0 [0, 2)", "absent", "12.1 (-1, 20)")
  p <- .ci_extract(x)
  expect_identical(p$estimate, c(NA, NA, 12.1))
  expect_identical(p$close, c(NA, NA, ")"))
})

test_that("Decode shared interval fields once even in short input batches", {
  p <- .ci_extract(c("1 (1, 2.0)", "3 (3, 4.00)"))
  expect_identical(p$lower, p$estimate)
  expect_identical(p$unit, cbind(c(1, 1), c(1, 1), c(.1, .01)))
})

test_that("Select distinct confidence fields without hashing three column indices", {
  x <- paste0(1:1050, " (0, ", 1:1050, ")")
  p <- .ci_extract(x)
  expect_identical(p$upper, as.double(1:1050))
  expect_identical(p$lower, numeric(1050))
})

test_that("Short circuit constant overflow fields before expanding interval rows", {
  p <- .ci_extract(paste0(1:1200, " (0, 1e9999)"))
  expect_identical(p$valid, rep(FALSE, 1200))
  expect_identical(p$digits, rep(2L, 1200))
})

test_that("Filter nonfinite values before expanding aliased numeric columns", {
  p <- .ci_extract(c("1 (1, 3)", "1e500 (1e500, 4)", "2 (2, 5)"))
  expect_identical(p$lower, c(1, NA, 2))
  expect_identical(p$upper, c(3, NA, 5))
})

test_that("Use byte widths for validated ASCII interval annotations of any length", {
  x <- c("4 (1, 5) notes", "4 (1, 5)*")
  expect_identical(.ci_extract(x)$trailing, c(TRUE, FALSE))
})

test_that("Keep constant precision fields compact after excluding nonfinite rows", {
  x <- paste0(1:1100, " [0.0, 2000.000]")
  x[[15L]] <- "1e999 [0.0, 2000.000]"
  p <- .ci_extract(x)
  expect_identical(p$digits[14:16], c(3, 2, 3))
  expect_identical(p$sep[14:16], c(", ", NA, ", "))
})

test_that("Bypass exponent parsing for short integer interval fields", {
  p <- .ci_extract(c("-1 (-2, 0)", "2 [1, 3]"))
  expect_identical(p$digits, c(0, 0))
  expect_identical(p$unit, matrix(1, 2L, 3L))
})

test_that("Avoid general precision dispatch for identical interval components", {
  x <- c("2.50 (2.50, 2.50)", "2e1 [2e1,2e1]")
  expect_identical(.ci_extract(x)$digits, c(2, 0))
})

test_that("Remove identical unit columns before detecting confidence interval runs", {
  e <- rep(1:4, each = 512L)
  p <- .ci_scale(e, e - 1, e + 1, matrix(.01, length(e), 3L), FALSE, rep(TRUE, length(e)))
  expect_identical(p$asymmetric, logical(length(e)))
})

test_that("Share rounded half widths for equal lower and upper precision", {
  e <- 1:1100
  u <- matrix(rep(c(1, .01, .01), each = 1100), ncol = 3L)
  p <- .ci_scale(e, e + .5, e + 1, u, FALSE, rep(TRUE, 1100))
  expect_identical(p$invalid, logical(1100))
})

test_that("Reuse the lower rounding allowance for shared interval widths", {
  e <- 1:1200
  p <- .ci_scale(e, e - 1, e - .25, matrix(.1, 1200, 3L), FALSE, rep(TRUE, 1200))
  expect_identical(p$invalid, rep(TRUE, 1200))
})

test_that("Invert interval violations directly for fully parsed input", {
  e <- 1:1024
  p <- .ci_scale(e, e - 1, e + rep(c(-1, 1), 512), matrix(.01, 1024, 3), FALSE, rep(TRUE, 1024))
  expect_identical(p$invalid, rep(c(TRUE, FALSE), 512))
})

test_that("Avoid gathering coordinates when every confidence span overflows", {
  p <- .ci_scale(c(0, 1), rep(-1e308, 2), rep(1e308, 2), matrix(1, 2, 3), FALSE, c(TRUE, TRUE))
  expect_identical(p$asymmetric, c(FALSE, FALSE))
})

test_that("Normalize fully overflowing linear intervals without scattering results", {
  p <- .ci_scale(8e307, -1e308, 1e308, matrix(1, 1, 3), FALSE, TRUE)
  expect_identical(p$asymmetric, TRUE)
})

test_that("Bypass nonpositive ratio masks when every valid row is positive", {
  e <- 2:1101
  v <- rep(c(TRUE, FALSE), 550)
  p <- .ci_scale(e, e / 2, e * 2, matrix(.01, 1100, 3), TRUE, v)
  expect_identical(p$is_exp, v)
  expect_identical(p$invalid, logical(1100))
})

test_that("Write partial log scale scores directly for short unlabelled vectors", {
  e <- c(2, 0, 3)
  p <- .ci_scale(e, c(1, -1, 1.5), c(4, 1, 6), matrix(.01, 3, 3), TRUE, rep(TRUE, 3))
  expect_identical(p$invalid, c(FALSE, TRUE, FALSE))
  expect_identical(p$asymmetric, logical(3))
})

test_that("Avoid masking complete positive log scale scores a second time", {
  p <- .ci_scale(c(2, 4), c(1, 2), c(4, 4.1), matrix(.001, 2, 3), TRUE, c(TRUE, TRUE))
  expect_identical(p$asymmetric, c(FALSE, TRUE))
})

test_that("Resolve conflicting scale votes without another full conjunction", {
  p <- .ci_scale(c(0, 10), c(-1, 1), c(1, 100), matrix(.001, 2, 3), "auto", c(TRUE, TRUE))
  expect_identical(p$is_exp, c(FALSE, TRUE))
})

test_that("Omit constant validity from run keys and defer unit comparisons until grouping", {
  e <- rep(2:5, each = 320L)
  u <- matrix(rep(c(.01, .1, .001), each = length(e)), ncol = 3L)
  p <- .ci_scale(e, e - 1, e + 1, u, FALSE, rep(TRUE, length(e)))
  expect_identical(p$invalid, logical(length(e)))
})

test_that("Return null probability vectors before constructing standard errors", {
  x <- rep("1 (0.5, 2)", 1024L)
  expect_identical(stat_ci_parse(x, output = "p", exp = TRUE), rep(1, 1024L))
  expect_identical(stat_ci_parse(x, output = "p_star", exp = TRUE), rep("1.000", 1024L))
})

test_that("Compute tight log interval masks directly on numeric columns", {
  x <- c(a = "2 (1, 4)", b = "1 (0.999999999, 1.000000001)")
  expect_equal(stat_ci_parse(x, "p", exp = TRUE), c(a = .05, b = 1))
})

test_that("Use the selected log half directly when all tight intervals are asymmetric", {
  x <- "1.0000000000 (0.9999999990, 1.0000000040)"
  expect_identical(suppressWarnings(stat_ci_parse(x, "p", exp = TRUE)), 1)
})

test_that("Gather overflowing confidence endpoints only once per standard error pass", {
  x <- c("0 (-1e308, 1e308)", NA_character_)
  expect_identical(stat_ci_parse(x, "p", exp = FALSE), c(1, NA_real_))
})

test_that("Use the rescale factors directly when every interval needs them", {
  x <- c("0 (-1e-310, 1e-310)", "0 (-2e-310, 2e-310)")
  expect_identical(stat_ci_parse(x, level = .90, exp = FALSE, digits = 2L), rep("0.00 (0.00, 0.00)", 2L))
})

test_that("Avoid intersecting validity masks for adjustments on a linear scale", {
  x <- c("0 (-1, 1)", NA_character_)
  expect_identical(stat_ci_parse(x, level = .90, exp = FALSE), c("0.0 (-0.8, 0.8)", NA))
})

test_that("Set exact null z scores without collecting integer row numbers", {
  x <- c("0 (-1, 1)", NA, "1 (0, 2)")
  expect_equal(stat_ci_parse(x, "p", exp = FALSE), c(1, NA, .05))
})

test_that("Reuse all scores when every two-sided probability underflows", {
  x <- c("100 (99, 101)", "200 (199, 201)")
  expect_identical(stat_ci_parse(x, "p", exp = FALSE), c(0, 0))
})

test_that("Skip expanding digit counts for minimum precision on integral intervals", {
  x <- c("2 [1, 3]", "0 (-1, 1)")
  expect_identical(stat_ci_parse(x, level = .95, exp = FALSE), c("2.0 [1.0, 3.0]", "0.0 (-1.0, 1.0)"))
})

test_that("Normalize displayed signed zero without allocating a vector of positions", {
  x <- c("-0.0001 (-1, 1)", "0 (-1, 1)")
  expect_identical(stat_ci_parse(x, exp = FALSE, digits = 2L), rep("0.00 (-1.00, 1.00)", 2L))
})

test_that("Reject a uniform failure count when the middle CI token differs", {
  x <- rep("?", 2048L)
  x[1024L] <- " "
  expect_identical(.ci_unparsed_count(x), 2047L)
})

test_that("Avoid a full empty-string mask on CI failures with an occupied midpoint", {
  x <- rep(NA_character_, 1400L)
  x[c(3L, 700L, 988L)] <- c("", "bad", "\t")
  expect_identical(.ci_unparsed_count(x), 1L)
})

test_that("Check the middle CI row before allocating an all-missing mask", {
  x <- rep(NA_character_, 1024L)
  x[512L] <- "2 (1, 3)"
  expect_identical(which(.ci_extract(x)$valid), 512L)
})

test_that("Avoid the constant CI scan when matching endpoints surround a different interval", {
  x <- rep("1 (0, 2)", 1600L)
  x[800L] <- "3 [2, 4]"
  expect_identical(.ci_extract(x)$estimate[c(1L, 800L, 1600L)], c(1, 3, 1))
})

test_that("Return missing fields before CI matching when every row contains invalid bytes", {
  x <- rawToChar(as.raw(255L))
  Encoding(x) <- "bytes"
  v <- .ci_extract(rep(x, 4L), need_style = FALSE)
  expect_identical(v$valid, rep(FALSE, 4L))
  expect_null(v$sep)
  expect_identical(v$unit, matrix(NA_real_, 4L, 3L))
})

test_that("Expand homogeneous precision matrices directly for grouped CI runs", {
  x <- rep(c("1.0 (0.0, 2.0)", "2.0 (1.0, 3.0)"), each = 600L)
  expect_equal(.ci_extract(x)$unit, matrix(0.1, 1200L, 3L))
})

test_that("Reuse repeated scalar CI fields without gathering every dictionary index", {
  x <- rep(c("1 (0, 2)", "3 (2, 4)"), 700L)
  res <- .ci_extract(x)
  expect_identical(res$valid, rep(TRUE, 1400L))
  expect_identical(res$open, rep("(", 1400L))
  expect_identical(res$estimate, rep(c(1, 3), 700L))
})

test_that("Reuse selected CI tokens when all marked punctuation requires translation", {
  x <- sprintf("row-%d", seq_len(1024L))
  x[2L] <- "1\uff080\uff0c2\uff09"
  expect_identical(which(.ci_extract(x)$valid), 2L)
})

test_that("Skip an empty CI period subscript when decorations contain only stars", {
  res <- .ci_extract(c("1 (0, 2)**", "1 [0, 2]  "))
  expect_identical(res$valid, c(TRUE, TRUE))
  expect_identical(res$trailing, c(FALSE, FALSE))
})

test_that("Avoid slicing empty CI star suffixes for period-only annotations", {
  x <- c("0 (-1, 1).", "3 [1, 5]**.")
  expect_identical(.ci_extract(x)$trailing, c(FALSE, FALSE))
})

test_that("Use both regex endpoints to bypass a redundant CI match range check", {
  expect_identical(.ci_extract(c("?", "2 [1,3]", "N/A"))$valid, c(FALSE, TRUE, FALSE))
})

test_that("Avoid retaining bracket labels on partial CI matches when style is disabled", {
  out <- .ci_extract(c("1 (0, 2]", "1 [0, 2]"), need_style = FALSE)
  expect_identical(out$valid, c(FALSE, TRUE))
  expect_null(out$open)
})

test_that("Bypass the CI separator comparison when the middle delimiter changes", {
  x <- sprintf("%d (1, 2000)", seq_len(1024L))
  x[512L] <- "512 (1 to 2000)"
  expect_identical(.ci_extract(x)$sep[c(511L, 512L, 513L)], c(", ", " to ", ", "))
})

test_that("Compute undotted CI precision with one subtraction per exponent", {
  out <- .ci_extract(c("1e-2 (1e-3, 2e-2)", "3e0 (2e0, 4e0)"))
  expect_identical(out$digits, c(3, 0))
  expect_equal(out$unit[1L, ], c(0.01, 0.001, 0.01))
})

test_that("Read scalar CI precision directly before comparing field extrema", {
  x <- sprintf("%d (0.00, 2000)", seq_len(1024L))
  res <- .ci_extract(x)
  expect_identical(res$digits, rep(2, 1024L))
  expect_equal(res$unit[, 2L], rep(0.01, 1024L))
})
