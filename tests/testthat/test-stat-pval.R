test_that("default formatting and significance boundaries stay unchanged", {
  expect_identical(formals(stat_pval)$digits, NULL)
  expect_identical(formals(stat_pval)$mode, quote(c("stars", "pvalue", "plain")))
  expect_identical(eval(formals(stat_pval)$map_signif),
                   c("***" = 0.001, "**" = 0.01, "*" = 0.05, "." = 0.1))
  expect_identical(stat_pval(c(0.00049, 0.00099, 0.001, 0.001001,
                             0.01, 0.05, 0.050001, 0.1, 0.100001)),
                   c("<0.001***", "<0.001***", "0.001***", "0.001**",
                     "0.010**", "0.050*", "0.050.", "0.100.", "0.100"))
  expect_identical(stat_pval(1.2345, mode = "plain"), "1.23")
  expect_identical(stat_pval("HR", add_star_p = 0.01, mode = "ignored",
                            digits = "ignored"), "HR**")
})

test_that("P-values below the smallest displayed step print as that bound", {
  p <- c(0.00095, 0.000999, 0.001, 0.0012, 0.00149, 0.0015, 0.0003)
  stars <- c("<0.001***", "<0.001***", "0.001***", "0.001**", "0.001**",
             "0.002**", "<0.001***")
  expect_identical(stat_pval(p), stars)
  expect_identical(stat_pval(p, mode = "pvalue"), sub("[*]+$", "", stars))
  expect_identical(stat_pval(as.character(p)), stars)
  expect_identical(stat_pval(rep(p, 200L)), rep(stars, 200L))
  expect_identical(stat_pval(0.00095, digits = 3, mode = "plain"), "0.001")
  expect_identical(stat_pval(c(0.0095, 0.01, 0.0001), digits = 2),
                   c("<0.01**", "0.01**", "<0.01***"))
  expect_identical(stat_pval(c("0.000999999999999999999", "0.001000000000000000001",
                               "1e-3", "9.5e-4", "0.1e-2")),
                   c("<0.001***", "0.001**", "0.001***", "<0.001***", "0.001***"))
})

test_that("missing values stay missing when stars are appended", {
  for (mode in c("stars", "pvalue", "plain")) {
    expect_identical(stat_pval(c(NA_real_, NaN), mode = mode),
                     rep(NA_character_, 2))
    expect_identical(stat_pval(c(NA_character_, "NA", "NaN"), mode = mode),
                     rep(NA_character_, 3))
  }
  expect_identical(stat_pval(c(NA_character_, "HR"), add_star_p = c(.01, NA)),
                   c(NA_character_, "HR"))
  expect_identical(stat_pval(c(NaN, 1), add_star_p = c(.01, .01)),
                   c(NA_character_, "1**"))
  expect_identical(stat_pval(c("", "HR"), add_star_p = c(NA, .01)), c("", "HR**"))
})

test_that("character bounds retain their meaning without inferred stars", {
  x <- c("<0.001", ">0.05", "<=0.01", ">=0.1", "\u22640.05", "\u22650.1")
  for (mode in c("stars", "pvalue", "plain")) {
    expect_identical(stat_pval(x, mode = mode), x)
  }
  expect_identical(stat_pval(c("  < 0.001  ", " 1e-2 ")),
                   c("< 0.001", "0.010**"))
  for (x in c("1<2", "P=0.03", "0.03*", "", "text", "<<0.05", "<Inf")) {
    expect_error(stat_pval(x), "numeric strings")
  }
})

test_that("P-value paths reject nonfinite and out-of-range observations", {
  for (p in c(-0.1, 1.2, Inf, -Inf)) {
    for (mode in c("stars", "pvalue")) {
      expect_error(stat_pval(c(NA, .05, p), mode = mode), "between 0 and 1")
      expect_error(stat_pval(as.character(p), mode = mode), "between 0 and 1")
    }
    expect_error(stat_pval("HR", add_star_p = p), "between 0 and 1")
  }
  expect_error(stat_pval("<1.5"), "between 0 and 1")
  expect_error(stat_pval("1e999"), "between 0 and 1")
  expect_identical(stat_pval(c(0, 1)), c("<0.001***", "1.000"))
  expect_identical(stat_pval(c(-.1, 1.2, Inf, -Inf), mode = "plain"),
                   c("-0.10", "1.20", "Inf", "-Inf"))
})

test_that("numeric P-value text is checked before double rounding", {
  invalid <- c("-1e-999", "-.1E-9999999999", "-0.0000000001e-999",
                "1.00000000000000001", "100000000000000001e-17",
                ".100000000000000001E+1")
  for (x in invalid) {
    for (mode in c("stars", "pvalue")) {
      expect_error(stat_pval(c(NA_character_, "0.05", x), mode = mode),
                   "between 0 and 1")
    }
  }
})

test_that("all bound operators validate the original P-value endpoint", {
  for (endpoint in c("-1e-999", "1.00000000000000001", ".100000000000000001E+1")) {
    for (operator in c("<", "<=", ">", ">=", "\u2264", "\u2265")) {
      x <- paste0("\u2009", operator, "\u00a0", endpoint, "\u202f")
      for (mode in c("stars", "pvalue")) {
        expect_error(stat_pval(x, mode = mode), "between 0 and 1")
      }
      expect_identical(stat_pval(x, mode = "plain"),
                       paste0(operator, "\u00a0", endpoint))
    }
  }
})

test_that("extreme exponents preserve valid tiny values and exact endpoints", {
  huge <- strrep("9", 400)
  zeros <- strrep("0", 400)
  tiny <- c(paste0("1e-", huge), paste0("+000.1E-", zeros, "999"))
  bounds <- c(paste0("<", tiny), paste0(">", tiny),
              paste0("<=-0e", huge), paste0("\u22650E-", huge),
              paste0(">=1e+", zeros), ">0.99999999999999999")
  x <- c(missing = NA_character_, first = tiny[[1]], second = tiny[[2]],
         setNames(bounds, paste0("bound", seq_along(bounds))), absent = "NaN")
  for (mode in c("stars", "pvalue", "plain")) {
    small <- switch(mode, stars = "<0.001***", pvalue = "<0.001", plain = "0.00")
    expected <- c(NA_character_, small, small, bounds, NA_character_)
    expect_identical(stat_pval(x, mode = mode), setNames(expected, names(x)))
  }
  impossible <- c(paste0("<0e", huge), paste0("<-0E-", huge),
                  paste0(">1e-", zeros), paste0(">.1e+", zeros, "1"))
  for (x in impossible) {
    for (mode in c("stars", "pvalue")) {
      expect_error(stat_pval(x, mode = mode), "possible P-value")
    }
    expect_identical(stat_pval(x, mode = "plain"), x)
  }
})

test_that("numeric parser overflow cannot hide invalid P-value text", {
  zeros <- strrep("0", 5000)
  above <- paste0("1", zeros, "1e-5001")
  negative <- paste0("-1", zeros, "e-9999999999")
  for (x in c(above, negative, paste0("<=", above), paste0("\u2265", negative))) {
    for (mode in c("stars", "pvalue")) {
      expect_error(stat_pval(x, mode = mode), "between 0 and 1")
    }
  }
  expect_error(stat_pval(paste0(">1", zeros, "e-5000")), "possible P-value")
})

test_that("long decimal strings equal to one retain their numeric value", {
  zeros <- strrep("0", 5000)
  one <- c(integer = paste0("1", zeros, "e-5000"),
           decimal = paste0("1", zeros, ".0e-5000"),
           trailing = paste0("1.", zeros),
           signed = paste0("+0001", zeros, ".000e-5000"),
           fractional = paste0("0.", zeros, "1e5001"),
           shifted = paste0(".1", zeros, "E+1"),
           exponent = paste0("1", zeros, "E-", strrep("0", 400), "5000"))
  for (mode in c("stars", "pvalue", "plain")) {
    expected <- if (mode == "plain") "1.00" else "1.000"
    expect_identical(stat_pval(one, mode = mode),
                     setNames(rep(expected, length(one)), names(one)))
  }
})

test_that("recovered unit values keep their positions and significance symbols", {
  one <- paste0("1", strrep("0", 5000), "e-5000")
  x <- c(absent = NA_character_, unit = one, ordinary = "0.05",
         bound = paste0("<=", one), nan = "NaN", other_unit = "1")
  expected <- c(absent = NA_character_, unit = "1.000unit", ordinary = "0.050small",
                bound = paste0("<=", one), nan = NA_character_, other_unit = "1.000unit")
  expect_identical(stat_pval(x, map_signif = c(small = .05, unit = 1)), expected)
  expect_identical(stat_pval(one, map_signif = c(small = .05)), "1.000")
  expect_identical(stat_pval(one, map_signif = numeric()), "1.000")
  for (mode in c("stars", "pvalue", "plain")) {
    expect_identical(stat_pval(x, mode = mode, digits = 4),
                     c(absent = NA_character_, unit = "1.0000",
                       ordinary = if (mode == "stars") "0.0500*" else "0.0500",
                       bound = paste0("<=", one), nan = NA_character_, other_unit = "1.0000"))
  }
})

test_that("long unit endpoints keep bound and range validation", {
  zeros <- strrep("0", 5000)
  one <- c(paste0("1", zeros, "e-5000"), paste0("1.", zeros))
  for (endpoint in one) {
    bounds <- paste0(c("<", "<=", ">=", "\u2264", "\u2265"), "\u00a0", endpoint)
    for (mode in c("stars", "pvalue", "plain")) {
      expect_identical(stat_pval(paste0("\u2009", bounds, "\u202f"), mode = mode), bounds)
    }
    impossible <- paste0(">\u00a0", endpoint)
    for (mode in c("stars", "pvalue")) {
      expect_error(stat_pval(impossible, mode = mode), "possible P-value")
      expect_error(stat_pval(paste0("-", endpoint), mode = mode), "between 0 and 1")
      expect_error(stat_pval(paste0("<=-", endpoint), mode = mode), "between 0 and 1")
    }
    expect_identical(stat_pval(impossible, mode = "plain"), impossible)
  }
  above_one <- paste0("1", zeros, "1e-5001")
  for (mode in c("stars", "pvalue")) {
    expect_error(stat_pval(above_one, mode = mode), "between 0 and 1")
    expect_error(stat_pval(paste0("<=", above_one), mode = mode), "between 0 and 1")
  }
})

test_that("special numeric storage cannot be mistaken for P-values", {
  values <- list(as.difftime(.01, units = "secs"), as.Date("1970-01-01"),
                 as.POSIXct("1970-01-01", tz = "UTC"))
  for (x in values) {
    for (mode in c("stars", "pvalue", "plain")) {
      expect_error(stat_pval(x, mode = mode), "ordinary numeric")
    }
    expect_error(stat_pval("HR", add_star_p = x), "ordinary numeric")
  }
})

test_that("integer64 input is rejected before reading its double storage", {
  skip_if_not_installed("bit64")
  x <- bit64::as.integer64(c(0, 1, NA))
  for (mode in c("stars", "pvalue", "plain")) {
    expect_error(stat_pval(x, mode = mode), "ordinary numeric")
  }
  expect_error(stat_pval(rep("HR", 3), add_star_p = x), "ordinary numeric")
  expect_identical(stat_pval(as.double(x)), c("<0.001***", "1.000", NA_character_))
})

test_that("digits is checked before conversion or formatting", {
  invalid <- list(-1, -.9, 1.9, NA_real_, Inf, numeric(), c(2, 3), "3", TRUE,
                  .Machine$integer.max + 1, as.difftime(3, units = "secs"))
  for (digits in invalid) {
    for (mode in c("stars", "pvalue", "plain")) {
      expect_error(stat_pval(.0123, digits = digits, mode = mode), "digits")
    }
  }
  expect_error(stat_pval(.1, digits = 0), "digits")
  expect_error(stat_pval(.1, digits = 0, mode = "pvalue"), "digits")
  expect_identical(stat_pval(1.2, digits = 0, mode = "plain"), "1")
  expect_identical(stat_pval(.0123, digits = 4L), "0.0123*")
})

test_that("star maps have the same validation in both entry paths", {
  invalid <- list(.05, c("*" = NA_real_), c("*" = Inf), c("*" = -.1),
                  c("*" = 1.2), setNames(.05, NA_character_), c("*" = "0.05"),
                  matrix(.05), structure(.05, class = "integer64"))
  for (map in invalid) {
    expect_error(stat_pval(.01, map_signif = map), "map_signif")
    expect_error(stat_pval("HR", add_star_p = .01, map_signif = map), "map_signif")
  }
  expect_identical(stat_pval(.01, map_signif = numeric()), "0.010")
  expect_identical(stat_pval("HR", add_star_p = .01, map_signif = numeric()), "HR")
  expect_identical(stat_pval(.01, map_signif = c(first = .05, second = .05)),
                   "0.010first")
  expect_identical(stat_pval(c(.01, .1), map_signif = setNames(c(.05, .1), c("", "!"))),
                   c("0.010", "0.100!"))
  expect_identical(stat_pval(.01, mode = "pvalue", map_signif = "ignored"), "0.010")
})

test_that("empty vectors have a stable character return type", {
  for (x in list(numeric(), character(), setNames(numeric(), character()))) {
    for (mode in c("stars", "pvalue", "plain")) {
      expect_identical(stat_pval(x, mode = mode), setNames(character(), names(x)))
    }
    expect_identical(stat_pval(x, add_star_p = numeric()),
                     setNames(character(), names(x)))
  }
})

test_that("formatting preserves names from x in every mode", {
  x <- c(low = .01, missing = NA_real_, high = .5)
  for (mode in c("stars", "pvalue", "plain")) {
    expect_identical(stat_pval(x, mode = mode),
                     setNames(stat_pval(unname(x), mode = mode), names(x)))
  }
  expect_identical(stat_pval(c(bound = "<0.001", exact = "0.05")),
                   c(bound = "<0.001", exact = "0.050*"))
  expect_identical(stat_pval(c(effect = "HR", missing = NA_character_),
                            add_star_p = c(first = .01, second = .05)),
                   c(effect = "HR**", missing = NA_character_))
  expect_identical(x, c(low = .01, missing = NA_real_, high = .5))
})

test_that("matrix and array inputs are rejected instead of flattened", {
  for (x in list(matrix(.01, 1, 1), array(.01, c(1, 1, 1)))) {
    for (mode in c("stars", "pvalue", "plain")) {
      expect_error(stat_pval(x, mode = mode), "x.*vector")
    }
    expect_error(stat_pval(x, add_star_p = .01), "x.*vector")
    expect_error(stat_pval("HR", add_star_p = x), "add_star_p.*vector")
  }
})

test_that("star lookup respects unsorted maps, ties, and exact cutoffs", {
  p <- c(0, .01, .01 + 1e-12, .05, .05 + 1e-12, .1, .1 + 1e-12, 1, NA, NaN)
  map <- c(loose = .1, first = .01, second = .01, middle = .05)
  expected <- c("first", "first", "middle", "middle", "loose", "loose",
                "", "", "", "")
  expect_identical(stat_pval(rep("", length(p)), add_star_p = p, map_signif = map),
                   expected)
  formatted <- paste0(stat_pval(p, mode = "pvalue"), expected)
  formatted[is.na(p)] <- NA_character_
  expect_identical(stat_pval(p, map_signif = map), formatted)
  expect_identical(stat_pval(rep("HR", 2), add_star_p = c(NA_real_, NaN)),
                   rep("HR", 2))
  expect_identical(stat_pval(c(0, 1), map_signif = c(zero = 0, one = 1)),
                   c("<0.001zero", "1.000one"))
})

test_that("signed zero follows the same P-value display and star rules", {
  for (x in list(-1 / Inf, "-0", "-0.0e0")) {
    expect_identical(stat_pval(x), "<0.001***")
    expect_identical(stat_pval(x, mode = "pvalue", digits = 4), "<0.0001")
    expect_identical(stat_pval(x, map_signif = c(zero = 0)), "<0.001zero")
  }
  expect_identical(stat_pval("-0", mode = "plain"), "-0.00")
})

test_that("logical vectors are accepted only when entirely missing", {
  for (mode in c("stars", "pvalue", "plain")) {
    expect_identical(stat_pval(c(a = NA, b = NA), mode = mode),
                     c(a = NA_character_, b = NA_character_))
    expect_identical(stat_pval(logical(), mode = mode), character())
    expect_error(stat_pval(c(NA, TRUE), mode = mode), "numeric or character")
    expect_error(stat_pval(FALSE, mode = mode), "numeric or character")
  }
  expect_identical(stat_pval(c(a = "HR", b = NA_character_), add_star_p = c(NA, NA)),
                   c(a = "HR", b = NA_character_))
  expect_identical(stat_pval(character(), add_star_p = logical()), character())
  expect_error(stat_pval("HR", add_star_p = TRUE), "numeric")
  expect_error(stat_pval("HR", add_star_p = NA, map_signif = .05), "map_signif")
})

test_that("decimal precision respects the formatter's output limit", {
  for (x in list(.01, numeric(), NA_real_)) {
    for (mode in c("stars", "pvalue", "plain")) {
      expect_error(stat_pval(x, digits = 8191, mode = mode), "digits")
    }
  }
  expect_error(stat_pval(numeric(), digits = 1000000), "digits")
  expect_error(stat_pval(-.Machine$double.xmax, digits = 8000, mode = "plain"),
               "8192-byte")
  expect_error(stat_pval("-0", digits = 8190), "8192-byte")
  expect_identical(nchar(stat_pval(.01, digits = 8190, mode = "pvalue")), 8192L)
  expect_identical(nchar(stat_pval(9.99, digits = 8190, mode = "plain")), 8192L)
  expect_identical(stat_pval(numeric(), digits = 8190), character())
  expect_error(stat_pval(numeric(), map_signif = .05), "map_signif")
})

test_that("mixed missing, bounded and exact values retain their positions", {
  x <- c(a = NA_character_, b = "<0.001", c = "0.01", d = "NaN", e = ">=0.5")
  expect_identical(stat_pval(x),
                   c(a = NA_character_, b = "<0.001", c = "0.010**",
                     d = NA_character_, e = ">=0.5"))
  expect_identical(stat_pval(x, mode = "plain"),
                   c(a = NA_character_, b = "<0.001", c = "0.01",
                     d = NA_character_, e = ">=0.5"))
  expect_identical(stat_pval(c(Inf, NA, -Inf), mode = "plain"),
                   c("Inf", NA_character_, "-Inf"))
  for (x in list(c(NA_real_, NaN), c("<0.001", ">0.5"))) {
    expect_error(stat_pval(x, map_signif = .05), "map_signif")
    expect_identical(stat_pval(x, map_signif = numeric()),
                     stat_pval(x, mode = "pvalue"))
  }
})

test_that("numeric text accepts Unicode outer and bound-prefix whitespace", {
  for (space in c("\u00a0", "\u2009", "\u202f", "\u3000", "\u2028", "\t\n")) {
    x <- c(exact = paste0(space, "0.05", space),
           bound = paste0(space, "<", space, "0.001", space),
           unicode = paste0(space, "\u2264", space, "0.05", space),
           missing = paste0(space, "NA", space))
    for (mode in c("stars", "pvalue", "plain")) {
      expected <- c(exact = switch(mode, stars = "0.050*", pvalue = "0.050", plain = "0.05"),
                    bound = paste0("<", space, "0.001"),
                    unicode = paste0("\u2264", space, "0.05"), missing = NA_character_)
      expect_identical(stat_pval(x, mode = mode), expected)
    }
    expect_error(stat_pval(paste0("0", space, ".05")), "numeric strings")
    expect_error(stat_pval(space), "numeric strings")
  }
  expect_identical(stat_pval("\u00a0HR\u00a0", add_star_p = .01),
                   "\u00a0HR\u00a0**")
})

test_that("P-value bounds must describe a possible value", {
  impossible <- c("<0", "< -0.0", "<+0e-10", "<.000e+999", ">1", ">+1.0",
                  ">10e-1", ">.1e1", ">00100.0e-2", ">\u00a01.0")
  for (x in impossible) {
    expect_error(stat_pval(x), "possible P-value")
    expect_error(stat_pval(x, mode = "pvalue"), "possible P-value")
    expect_identical(stat_pval(x, mode = "plain"), x)
  }
  valid <- c(a = "<=0", b = ">=1", c = "\u22640", d = "\u22651", e = "<1",
             f = ">0", g = "<1e-999", h = ">0.99999999999999999", i = NA_character_)
  for (mode in c("stars", "pvalue", "plain")) {
    expect_identical(stat_pval(valid, mode = mode), valid)
  }
  expect_identical(stat_pval("<0", add_star_p = .01), "<0**")
})

test_that("SPSS numeric formatting handles discrete and ranged missing values", {
  skip_if_not_installed("haven")
  x <- haven::labelled_spss(
    c(small = .0003, lower = .02, middle = .03, upper = .04, large = .5,
      code = 99, missing = NA_real_, nan = NaN, tagged = haven::tagged_na("a")),
    labels = c(Small = .0003, Missing = 99),
    na_values = 99, na_range = c(.02, .04)
  )
  before <- serialize(x, NULL)
  for (mode in c("stars", "pvalue", "plain")) {
    small <- switch(mode, stars = "<0.001***", pvalue = "<0.001", plain = "0.00")
    large <- if (mode == "plain") "0.50" else "0.500"
    expect_identical(stat_pval(x, mode = mode),
                     c(small = small, lower = NA_character_, middle = NA_character_,
                       upper = NA_character_, large = large, code = NA_character_,
                       missing = NA_character_, nan = NA_character_, tagged = NA_character_))
  }
  expect_identical(serialize(x, NULL), before)
})

test_that("SPSS P-values leave observed text unchanged when user-missing", {
  skip_if_not_installed("haven")
  p <- haven::labelled_spss(c(.01, .02, .03, .04, .5, 99, NA_real_,
                            haven::tagged_na("a")),
                          na_values = 99, na_range = c(.02, .04))
  x <- setNames(c("HR", "RR", "OR", "MD", NA, "SD", "AUC", "C"),
                paste0("effect", seq_along(p)))
  before <- serialize(list(x, p), NULL)
  expect_identical(stat_pval(x, add_star_p = p),
                   setNames(c("HR**", "RR", "OR", "MD", NA, "SD", "AUC", "C"), names(x)))
  expect_identical(serialize(list(x, p), NULL), before)
})

test_that("SPSS display values stay missing when ordinary P-values add stars", {
  skip_if_not_installed("haven")
  x <- haven::labelled_spss(c(a = 1.5, b = .02, c = .03, d = .04, e = 99,
                            f = NA_real_, g = NaN, h = haven::tagged_na("a")),
                          na_values = 99, na_range = c(.02, .04))
  before <- serialize(x, NULL)
  expect_identical(stat_pval(x, add_star_p = rep(.01, length(x))),
                   c(a = "1.5**", b = NA_character_, c = NA_character_,
                     d = NA_character_, e = NA_character_, f = NA_character_,
                     g = NA_character_, h = NA_character_))
  expect_identical(serialize(x, NULL), before)
})

test_that("SPSS character missing codes are removed before parsing or annotation", {
  skip_if_not_installed("haven")
  x <- haven::labelled_spss(
    c(exact = "0.05", code = "missing", bound = "<0.001", absent = NA_character_,
      nan = "NaN", empty = ""), na_values = c("missing", "")
  )
  before <- serialize(x, NULL)
  for (mode in c("stars", "pvalue", "plain")) {
    exact <- switch(mode, stars = "0.050*", pvalue = "0.050", plain = "0.05")
    expect_identical(stat_pval(x, mode = mode),
                     c(exact = exact, code = NA_character_, bound = "<0.001",
                       absent = NA_character_, nan = NA_character_, empty = NA_character_))
  }
  expect_identical(stat_pval(x, add_star_p = rep(.01, length(x))),
                   c(exact = "0.05**", code = NA_character_, bound = "<0.001**",
                     absent = NA_character_, nan = "NaN**", empty = NA_character_))
  expect_identical(serialize(x, NULL), before)
})

test_that("empty and entirely missing SPSS vectors retain their return contract", {
  skip_if_not_installed("haven")
  for (x in list(haven::labelled_spss(numeric(), na_values = 99),
                 haven::labelled_spss(character(), na_values = "missing"))) {
    for (mode in c("stars", "pvalue", "plain")) {
      expect_identical(stat_pval(x, mode = mode), character())
    }
    expect_identical(stat_pval(x, add_star_p = numeric()), character())
  }
  x <- haven::labelled_spss(c(a = .01, b = .02, c = 99, d = NA_real_),
                          na_values = c(.01, 99), na_range = c(.02, .04))
  for (mode in c("stars", "pvalue", "plain")) {
    expect_identical(stat_pval(x, mode = mode), setNames(rep(NA_character_, 4), names(x)))
  }
  expect_identical(stat_pval(rep("HR", 4), add_star_p = x), rep("HR", 4))
  expect_identical(stat_pval(x, add_star_p = x), setNames(rep(NA_character_, 4), names(x)))
})

test_that("SPSS metadata does not hide invalid observed P-values or controls", {
  skip_if_not_installed("haven")
  x <- haven::labelled_spss(c(.02, 1.2), na_values = .02)
  for (mode in c("stars", "pvalue")) {
    expect_error(stat_pval(x, mode = mode), "between 0 and 1")
  }
  expect_identical(stat_pval(x, mode = "plain"), c(NA_character_, "1.20"))
  expect_error(stat_pval(c("HR", "RR"), add_star_p = x), "between 0 and 1")
  expect_error(stat_pval(.01, digits = haven::labelled_spss(3)), "digits")
  expect_error(stat_pval(.01, map_signif = haven::labelled_spss(c("*" = .05))), "map_signif")
  expect_error(stat_pval("HR", add_star_p = haven::labelled_spss("missing", na_values = "missing")),
               "numeric")
})

test_that("SPSS normalization reports an unavailable optional dependency", {
  x <- structure(c(.01, 99), class = c("haven_labelled_spss", "haven_labelled"), na_values = 99)
  fn <- stat_pval
  isolated <- new.env(parent = environment(fn))
  isolated$requireNamespace <- function(package, quietly = FALSE) FALSE
  environment(fn) <- isolated
  expect_error(fn(x), "requires package.*haven")
  expect_error(fn(c("HR", "RR"), add_star_p = x), "requires package.*haven")
  expect_identical(fn(.01), "0.010**")
  expect_identical(fn("HR", add_star_p = .01), "HR**")
})

# Avoid preloading UtilsR's Imports, which would register haven's S3 methods.
stat_pval_in_fresh_r <- function(args) {
  files <- c(script = tempfile(fileext = ".R"), input = tempfile(fileext = ".rds"),
             output = tempfile(fileext = ".rds"))
  on.exit(unlink(files), add = TRUE)
  isolated <- new.env(parent = baseenv())
  isolated$stat_pval <- stat_pval
  isolated$.register_integer64 <- get(".register_integer64", envir = environment(stat_pval))
  isolated$.validate_signif_map <- get(".validate_signif_map", envir = environment(stat_pval))
  isolated$.parse_decimal_tokens <- get(".parse_decimal_tokens", envir = environment(stat_pval))
  isolated$.pvalue_decimal_parts <- get(".pvalue_decimal_parts", envir = environment(stat_pval))
  isolated$.trim_pvalue_space <- get(".trim_pvalue_space", envir = environment(stat_pval))
  isolated$.normalize_pvalue_exponent <- get(".normalize_pvalue_exponent", envir = environment(stat_pval))
  isolated$`%||%` <- function(x, y) if (is.null(x)) y else x
  for (name in ls(isolated, all.names = TRUE)) environment(isolated[[name]]) <- isolated
  saveRDS(list(fn = isolated$stat_pval, args = args, libs = .libPaths()), files[["input"]])
  writeLines(c(
    "local({",
    "  args <- commandArgs(TRUE)",
    "  fixture <- readRDS(args[[1L]])",
    "  .libPaths(fixture[['libs']])",
    "  loaded_before <- 'haven' %in% loadedNamespaces()",
    "  before <- serialize(fixture[['args']], NULL)",
    "  error <- NULL",
    "  value <- tryCatch(do.call(fixture[['fn']], fixture[['args']]),",
    "                    error = function(e) { error <<- conditionMessage(e); NULL })",
    "  saveRDS(list(loaded_before = loaded_before, error = error, value = value,",
    "               unchanged = identical(before, serialize(fixture[['args']], NULL))),",
    "          args[[2L]])",
    "})"
  ), files[["script"]])
  executable <- file.path(R.home("bin"), if (.Platform$OS.type == "windows") "Rscript.exe" else "Rscript")
  previous_tests <- Sys.getenv("R_TESTS", unset = NA_character_)
  Sys.unsetenv("R_TESTS")
  on.exit(if (is.na(previous_tests)) Sys.unsetenv("R_TESTS") else
    Sys.setenv(R_TESTS = previous_tests), add = TRUE)
  output <- system2(executable, c("--vanilla", shQuote(files[["script"]]),
                                 shQuote(files[["input"]]), shQuote(files[["output"]])),
                    stdout = TRUE, stderr = TRUE)
  if (!is.null(attr(output, "status")) || !file.exists(files[["output"]])) {
    stop(paste(output, collapse = "\n"))
  }
  readRDS(files[["output"]])
}

test_that("serialized SPSS annotation P-values work before haven is loaded", {
  skip_if_not_installed("haven")
  p <- haven::labelled_spss(c(.01, .02, 99, NA_real_), na_values = c(.02, 99))
  result <- stat_pval_in_fresh_r(list(x = c(a = "HR", b = "RR", c = "OR", d = "MD"),
                                     add_star_p = p))
  expect_identical(result$loaded_before, FALSE)
  expect_null(result$error)
  expect_identical(result$value, c(a = "HR**", b = "RR", c = "OR", d = "MD"))
  expect_identical(result$unchanged, TRUE)
})

test_that("serialized SPSS numeric inputs work in every mode before haven is loaded", {
  skip_if_not_installed("haven")
  x <- haven::labelled_spss(
    c(small = .0003, lower = .02, middle = .03, upper = .04, large = .5,
      code = 99, missing = NA_real_, nan = NaN, tagged = haven::tagged_na("a")),
    na_values = 99, na_range = c(.02, .04)
  )
  for (mode in c("stars", "pvalue", "plain")) {
    result <- stat_pval_in_fresh_r(list(x = x, mode = mode))
    small <- switch(mode, stars = "<0.001***", pvalue = "<0.001", plain = "0.00")
    large <- if (mode == "plain") "0.50" else "0.500"
    expect_identical(result$loaded_before, FALSE)
    expect_null(result$error)
    expect_identical(result$value,
                     c(small = small, lower = NA_character_, middle = NA_character_,
                       upper = NA_character_, large = large, code = NA_character_,
                       missing = NA_character_, nan = NA_character_, tagged = NA_character_))
    expect_identical(result$unchanged, TRUE)
  }
})

test_that("serialized SPSS display text keeps user-missing values missing", {
  skip_if_not_installed("haven")
  x <- haven::labelled_spss(c(a = "HR", b = "missing", c = NA_character_, d = "RR"),
                          na_values = "missing")
  result <- stat_pval_in_fresh_r(list(x = x, add_star_p = c(.01, .01, .01, NA)))
  expect_identical(result$loaded_before, FALSE)
  expect_null(result$error)
  expect_identical(result$value, c(a = "HR**", b = NA_character_, c = NA_character_, d = "RR"))
  expect_identical(result$unchanged, TRUE)
})

test_that("textual P significance respects exact decimal boundaries", {
  x <- c("0.050000000000000000001", "0.010000000000000000001", "0.001000000000000000001")
  expect_identical(stat_pval(x), c("0.050.", "0.010*", "0.001**"))
  expect_identical(stat_pval(c("0.05", "0.01", "0.001")), c("0.050*", "0.010**", "0.001***"))
  expect_identical(stat_pval(c("1e-999", "0"), map_signif = c(Z = 0, S = .05)), c("<0.001S", "<0.001Z"))
  expect_identical(stat_pval(c("0.050000000000000005", "0.05000000000000002"), map_signif = c(S = .05000000000000001)), c("0.050S", "0.050"))
})

test_that("oversized decimal mantissas preserve finite P values", {
  zeros <- strrep("0", 5000L)
  x <- c(a = paste0("2", zeros, "e-5001"), b = paste0("123456", zeros, "e-5006"))
  expect_identical(stat_pval(x), c(a = "0.200", b = "0.123"))
  cold <- stat_pval_in_fresh_r(list(x = x))
  expect_null(cold$error)
  expect_identical(cold$value, stat_pval(x))
  expect_identical(stat_pval(paste0("-2", zeros, "e-5001"), mode = "plain"), "-0.20")
  expect_identical(stat_pval(paste0("<2", zeros, "e-5001")), paste0("<2", zeros, "e-5001"))
})

test_that("numeric significance lookup avoids repeated full vector comparisons", {
  fn <- stat_pval
  e <- new.env(parent = environment(fn))
  examined <- 0L
  e$`<=` <- function(x, y) {
    examined <<- examined + length(x)
    base::`<=`(x, y)
  }
  environment(fn) <- e
  p <- rep(c(0, .05, .5, 1, NA_real_), 2000)
  map <- stats::setNames(seq(0, 1, length.out = 30), sprintf("S%02d", 1:30))
  actual <- fn(p, map_signif = map)
  expect_lte(examined, 2L * length(p))
  expect_identical(actual, rep(c("<0.001S01", "0.050S03", "0.500S16", "1.000S30", NA_character_), 2000))
})

test_that("repeated numeric P values reuse validated formatting work", {
  fn <- stat_pval
  e <- new.env(parent = environment(fn))
  formatted <- 0L
  e$sprintf <- function(fmt, ...) {
    if (length(fmt) == 1L && grepl("^%\\.[0-9]+f$", fmt))
      formatted <<- formatted + max(lengths(list(...)))
    base::sprintf(fmt, ...)
  }
  environment(fn) <- e
  catalog <- c(0, -0, .0002, .05, .1, 1, NA_real_, NaN)
  p <- stats::setNames(rep(catalog, 600), paste0("row", seq_len(4800)))
  for (mode in c("stars", "pvalue")) for (map in list(c(S = .05, Z = 0, N = 1), numeric())) {
    expected <- stats::setNames(rep(stat_pval(catalog, mode = mode, map_signif = map), 600), names(p))
    formatted <- 0L
    expect_identical(fn(p, mode = mode, map_signif = map), expected)
    expect_lte(formatted, length(catalog))
  }
  expected <- stats::setNames(rep(stat_pval(catalog, mode = "plain"), 600), names(p))
  expect_identical(fn(p, mode = "plain", map_signif = stop("unused map")), expected)
  text <- rep(c("0.05", "0.050000000000000000001"), 1200)
  expect_identical(fn(text), rep(c("0.050*", "0.050."), 1200))
  expect_error(fn(c(rep(.05, 4800), 1.1)), "finite P-values")
})

test_that("P-value formatters trim only whitespace at the edges", {
  slow_trim <- function(x, ...) {
    if (any(nchar(x) > 1000L, na.rm = TRUE)) stop("repeated interior whitespace")
    base::trimws(x, ...)
  }
  p <- stat_pval
  cells <- UtilsR:::._p_cells
  environment(p) <- list2env(list(trimws = slow_trim), parent = environment(p))
  environment(cells) <- list2env(list(trimws = slow_trim, ._pr_colour = function() FALSE),
                                parent = environment(cells))
  padding <- strrep(" ", 12000L)
  values <- c(a = paste0("\u00a0<", padding, "0.01\u202f"), b = "\u20030.5\n")
  expect_true(identical(p(values), c(a = paste0("<", padding, "0.01"), b = "0.500")))
  expect_error(p(paste0("0.05", padding, "text")), "numeric strings or numeric bounds")
  expect_identical(cells(values), c(paste0("<", padding, "0.01**"), "0.5"))
})

test_that("external P-value stars preserve serialized integer64 labels", {
  skip_if_not_installed("bit64")
  scratch <- withr::local_tempdir()
  script <- file.path(scratch, "check.R")
  input <- file.path(scratch, "input.rds")
  labels <- setNames(bit64::as.integer64(c("9007199254740993", NA_character_)), c("one", "two"))
  saveRDS(list(labels = labels, libs = .libPaths(),
               path = getNamespaceInfo(asNamespace("UtilsR"), "path")), input)
  writeLines(c(sprintf("payload <- readRDS(%s)", deparse(input)),
    '.libPaths(payload[["libs"]])',
    'path <- payload[["path"]]',
    'if (file.exists(file.path(path, "Meta", "package.rds"))) {',
    '  library("UtilsR", lib.loc = dirname(path))',
    '} else pkgload::load_all(path, quiet = TRUE)',
    'stopifnot(!("bit64" %in% loadedNamespaces()))',
    'value <- UtilsR::stat_pval(payload[["labels"]], add_star_p = c(.001, .2))',
    'stopifnot(identical(value, c(one = "9007199254740993***", two = NA_character_)))',
    'cat("COLD_INTEGER_LABEL_OK\\n")'), script)
  output <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"),
    c("--vanilla", shQuote(script)), stdout = TRUE, stderr = TRUE))
  expect_null(attr(output, "status"), info = paste(output, collapse = "\n"))
  expect_true("COLD_INTEGER_LABEL_OK" %in% output)
})

test_that("repeated p-value strings parse only distinct text", {
  values <- c("0.001", "0.0010000000000000001", "0.005", "< 1e-5", "NaN", NA, " 0.50 ")
  x <- rep(values, length.out = 5000L)
  names(x) <- paste0("n", seq_along(x))
  fn <- stat_pval
  env <- new.env(parent = environment(fn))
  env$stat_pval <- fn
  env$.parse_decimal_tokens <- function(text) {
    if (length(text) > length(values)) stop("parsed the repeated strings")
    .parse_decimal_tokens(text)
  }
  environment(fn) <- env
  env$stat_pval <- fn
  for (mode in c("stars", "pvalue", "plain")) {
    expected <- stats::setNames(rep(stat_pval(values, mode = mode), length.out = length(x)), names(x))
    expect_identical(fn(x, mode = mode), expected)
  }
})

test_that("decimal P stars use intervals and correct only tied cutoffs", {
  fn <- stat_pval
  env <- new.env(parent = environment(fn))
  calls <- 0L
  env$findInterval <- function(x, ...) {
    calls <<- calls + 1L
    base::findInterval(x, ...)
  }
  environment(fn) <- env
  x <- c("0.01", "0.0100000000000000001", "0.0099999999999999999",
    "0.0500000000000000001", "1e-999", "0", NA)
  map <- c(loose = .05, first = .01, second = .01, zero = 0)
  expect_identical(fn(x, map_signif = map), c("0.010first", "0.010loose", "0.010first",
    "0.050", "<0.001first", "<0.001zero", NA_character_))
  expect_true(calls == 1L, info = "used no interval lookup")
})

test_that("p-value text avoids deduplication for mostly unique samples", {
  x <- sprintf("%.7f", seq_len(4100L) / 5000)
  x[2L] <- x[1L]
  x[5L] <- x[1L]
  names(x) <- sprintf("value-%d", seq_along(x))
  expected <- stat_pval(x, mode = "stars")
  fn <- stat_pval
  env <- new.env(parent = environment(fn))
  env$unique <- function(value, ...) {
    if (length(value) == length(x)) stop("deduplicated mostly unique p-value text")
    base::unique(value, ...)
  }
  environment(fn) <- env
  expect_identical(fn(x, mode = "stars"), expected)
  expect_identical(fn(x[1:5], mode = "stars"), expected[1:5])
})

test_that("literal p-value bounds bypass decimal field width checks", {
  x <- c(lower = ">-1", upper = ">1e308", missing = NA_character_, exact = "0.5")
  out <- stat_pval(x, mode = "plain", digits = 8190L)
  expect_identical(out[1:3], x[1:3])
  expect_identical(unname(nchar(out[4L])), 8192L)
  expect_error(stat_pval(c(">1e308", "-1"), mode = "plain", digits = 8190L), "8192-byte")
})

test_that("rounded-zero p-value detection visits only possible zeros", {
  x <- c(-0, 0, 1e-30, .0004999, .0005, .0005001, NA, seq(.01, 1, length.out = 3000L))
  expected <- stat_pval(x, mode = "stars")
  fn <- stat_pval
  env <- new.env(parent = environment(fn))
  env$grepl <- function(pattern, x, ...) {
    if (identical(pattern, "^-?0\\.0*$") && length(x) > 10L)
      stop("checked ordinary p-values for formatted zero")
    base::grepl(pattern, x, ...)
  }
  environment(fn) <- env
  expect_identical(fn(x, mode = "stars"), expected)
  expect_identical(fn(x[1:7], mode = "stars"), expected[1:7])
  expect_identical(fn(c(0, 5e-324, .1), digits = 325L, mode = "pvalue"),
                   stat_pval(c(0, 5e-324, .1), digits = 325L, mode = "pvalue"))
})

test_that("empty significance maps skip threshold indexing", {
  empty <- stats::setNames(numeric(), character())
  x <- c(a = .03, b = NA, c = .9)
  expected <- stat_pval(x, mode = "pvalue")
  fn <- stat_pval
  env <- new.env(parent = environment(fn))
  env$findInterval <- function(...) stop("indexed an empty significance map")
  environment(fn) <- env
  expect_identical(fn(x, mode = "stars", map_signif = empty), expected)
  expect_identical(fn(c("one", NA, "two"), add_star_p = x, map_signif = empty),
                   c("one", NA, "two"))
  expect_identical(fn(c("0.03", "<.01"), mode = "stars", map_signif = empty),
                   c("0.030", "<.01"))
})

test_that("p-value parsing strips operators only from bounded text", {
  x <- c(rep("0.025", 200L), "\u2264 0.05", "> 0.02", NA, "NaN")
  expected <- stat_pval(x, mode = "stars")
  fn <- stat_pval
  env <- new.env(parent = environment(fn))
  env$sub <- function(pattern, replacement, x, ...) {
    if (startsWith(pattern, "^(?:[<>]") && length(x) > 2L)
      stop("processed exact values with the bound operator expression")
    base::sub(pattern, replacement, x, ...)
  }
  environment(fn) <- env
  expect_identical(fn(x, mode = "stars"), expected)
  expect_error(fn(c("0.01", "bad"), mode = "pvalue"), "numeric strings")
})

test_that("p-value text diagnoses malformed bytes through input validation", {
  for (encoding in c("UTF-8", "bytes")) {
    bad <- rawToChar(as.raw(255L))
    Encoding(bad) <- encoding
    expect_error(stat_pval(c(".05", bad)), "numeric strings or numeric bounds", class = "rlang_error")
  }
  expect_identical(stat_pval(c("\u2264 .01", ".05", NA)), c("\u2264 .01", "0.050*", NA))
})

test_that("P value tokens use the applicable validation pattern", {
  x <- c("0.002", " <= 0.05 ", "\u22650.2", "0.30", NA, "NaN", "0.08", "<0.001")
  expected <- stat_pval(x)
  fn <- stat_pval
  env <- new.env(parent = environment(fn))
  env$grepl <- function(pattern, x, ...) {
    if (length(x) == length(expected) && startsWith(pattern, "^(?:")) {
      stop("applied both P-value grammars to every value")
    }
    base::grepl(pattern, x, ...)
  }
  environment(fn) <- env
  expect_identical(fn(x), expected)
  expect_error(fn(c("0.01", "<bad")), "numeric strings or numeric bounds", fixed = TRUE)
  expect_error(fn(c("0.01", "=")), "numeric strings or numeric bounds", fixed = TRUE)
})

test_that("numeric P-value formatting needs no bound vector", {
  x <- rep(c(.02, NA, .0001, .75), 400L)
  expected <- stat_pval(x)
  fn <- stat_pval
  env <- new.env(parent = environment(fn))
  env$rep <- function(x, ...) {
    if (identical(x, FALSE)) stop("allocated a bound vector for numeric P-values")
    base::rep(x, ...)
  }
  environment(fn) <- env
  expect_identical(fn(x), expected)
})

test_that("external significance lengths validate before coercing values", {
  x <- rep("row", 1500L)
  fn <- stat_pval
  env <- new.env(parent = environment(fn))
  env$as.character <- function(x, ...) {
    if (length(x) == 1500L) stop("converted all values before checking external P-value length")
    base::as.character(x, ...)
  }
  environment(fn) <- env
  expect_error(fn(x, add_star_p = 0.01), "same length")
  expect_identical(fn(c("entry", NA), add_star_p = c(0.012, .5)), c("entry*", NA_character_))
})

test_that("plain numeric formatting reuses repeated nonzero values", {
  x <- rep(c(0.25, 1.5, -3.2, NA_real_, Inf), 500)
  expected <- stat_pval(x, mode = "plain", digits = 3)
  fn <- stat_pval
  environment(fn) <- list2env(list(sprintf = function(fmt, ...) {
    if (any(lengths(list(...)) > 8L)) stop("repeated plain numeric formatting")
    base::sprintf(fmt, ...)
  }), parent = environment(fn))
  expect_identical(fn(x, mode = "plain", digits = 3), expected)
  signed <- rep(c(0, -0, 0.1), 500)
  expect_identical(stat_pval(signed, mode = "plain"), sprintf("%.2f", signed))
})

test_that("complete decimal tokens skip unneeded NaN recovery scans", {
  text <- c("0.25", "2", "1e308", "Inf")
  fn <- .parse_decimal_tokens
  environment(fn) <- list2env(list(is.nan = function(x) {
    if (!anyNA(x)) stop("unneeded decimal NaN scan")
    base::is.nan(x)
  }), parent = environment(fn))
  expect_identical(fn(text), as.numeric(text))
  expect_identical(fn(c("0.25", NA_character_)), c(0.25, NA_real_))
})

test_that("external P-value stars avoid a complete label mask", {
  x <- stats::setNames(paste0("code", seq_len(800L)), paste0("row", seq_len(800L)))
  p <- rep(c(.001, .02, .9, NA_real_), 200L)
  expected <- stat_pval(x, add_star_p = p)
  fn <- stat_pval
  env <- new.env(parent = environment(fn))
  env$is.na <- function(v) {
    if (identical(v, x)) stop("allocated missing mask for complete external labels")
    base::is.na(v)
  }
  environment(fn) <- env
  expect_identical(fn(x, add_star_p = p), expected)
})

test_that("complete significance star vectors skip missing replacement", {
  p <- seq(0, .8, length.out = 512L)
  args <- list(x = rep("label", length(p)), add_star_p = p)
  expected <- do.call(stat_pval, args)
  fn <- stat_pval
  env <- new.env(parent = environment(fn))
  env$is.na <- function(x) {
    if (identical(substitute(x), quote(pvals)) && identical(x, p))
      stop("rewrote missing slots in complete star input")
    base::is.na(x)
  }
  environment(fn) <- env
  expect_identical(do.call(fn, args), expected)
})

test_that("ordinary P validation needs no vector finite check", {
  p <- c(.0001, .051, .8, NA_real_, NaN)
  fn <- stat_pval
  env <- new.env(parent = environment(fn))
  env$is.finite <- function(x) {
    if (identical(x, p)) stop("allocated a finite flag for every P-value")
    base::is.finite(x)
  }
  environment(fn) <- env
  expect_identical(fn(p), stat_pval(p))
  expect_identical(fn(c(NA_real_, NaN)), c(NA_character_, NA_character_))
  expect_error(fn(c(NA, Inf, .1)), "between 0 and 1")
  expect_error(fn(c(NA, .1, -.01)), "between 0 and 1")
})

test_that("ordinary decimal P-values skip building empty threshold tie groups", {
  fn <- stat_pval
  env <- new.env(parent = environment(fn))
  env$split <- function(x, f, ...) {
    if (identical(substitute(x), quote(tied)) && !length(x))
      stop("grouped an empty set of threshold ties")
    base::split(x, f, ...)
  }
  environment(fn) <- env
  for (x in list(c(".031", ".16", ".07", "3e-4", NA), c(".05", "0.050000000000000000001"))) {
    expect_identical(fn(x), stat_pval(x))
  }
})

test_that("decimal star formatting skips empty missing-symbol writes", {
  fn <- stat_pval
  environment(fn) <- list2env(list("[<-" = function(x, i, ..., value) {
    if (identical(substitute(i), quote(is.na(pvals))) && !any(i))
      stop("replaced empty missing decimal significance symbols")
    base::"[<-"(x, i, ..., value = value)
  }), parent = environment(fn))
  x <- c(".005", ".05", ".050000000000000001", "0.4", NA_character_, "<0.01")
  expect_identical(fn(x), stat_pval(x))
  expect_identical(fn(c("a", "b"), add_star_p = c(.02, NA)), c("a*", "b"))
})

test_that("sorted significance maps keep their existing order and duplicate precedence", {
  fn <- stat_pval
  map <- c("I" = 0, "first" = .05, "second" = .05, "wide" = .1)
  environment(fn) <- list2env(list(sort = function(x, ...) {
    if (identical(x, map)) stop("sorted an already ordered significance map")
    base::sort(x, ...)
  }), parent = environment(fn))
  x <- c(0, .01, .05, .06, .2, NA)
  for (p in list(x, as.character(x))) {
    expect_identical(fn(p, map_signif = map), stat_pval(p, map_signif = map))
  }
  expect_identical(fn(x, map_signif = rev(map)), stat_pval(x, map_signif = rev(map)))
})

test_that("significance validation uses extrema on complete threshold maps", {
  fn <- .validate_signif_map
  env <- new.env(parent = environment(fn))
  env$is.finite <- function(x) stop("allocated a finiteness mask over the threshold map")
  environment(fn) <- env
  expect_no_error(fn(setNames(seq(0, 1, length.out = 250L), seq_len(250L))))
  expect_no_error(fn(numeric()))
  for (bad in list(c(a = -Inf), c(a = Inf), c(a = -1e-15), c(a = NA_real_),
      c(a = 2), c(a = NaN), c(.1), setNames(.1, NA_character_))) {
    expect_error(fn(bad), "map_signif")
  }
})

test_that("P-value boundary trimming visits both ends in one pass", {
  x <- c(" \t.05 \r\n", "\u00a0.25\u2002", "\t\n", " a\n b ", NA_character_,
         paste0("1", strrep(" ", 4000L), "0\n"))
  expected <- sub("(?<![\\h\\v])[\\h\\v]++\\z", "", sub("^[\\h\\v]+", "", x, perl = TRUE),
                  perl = TRUE)
  fn <- .trim_pvalue_space
  passes <- 0L
  environment(fn) <- list2env(list(sub = function(...) {
    passes <<- passes + 1L
    if (passes > 1L) stop("performed a second P-token whitespace scan")
    base::sub(...)
  }), parent = environment(fn))
  expect_identical(fn(x), expected)
})

test_that("validated ordinary p values do not need an absolute-value copy", {
  fn <- stat_pval
  environment(fn) <- list2env(list(abs = function(x) {
    if (identical(substitute(x), quote(format_x)) && !is.object(x))
      stop("allocated absolute values for validated probabilities")
    base::abs(x)
  }), parent = environment(fn))
  x <- c(-0, .00045, .0005, .00051, .01, .05, .5, 1, NA_real_, NaN)
  for (input in list(x, I(x), c("-0", "<.001", ".007", "0.0005", NA_character_))) {
    for (mode in c("pvalue", "stars")) expect_identical(fn(input, mode = mode), stat_pval(input, mode = mode))
  }
})

test_that("decimal significance maps avoid selecting an unchanged threshold dictionary", {
  map <- setNames(seq(0, 1, length.out = 400L), paste0("s", seq_len(400L)))
  fn <- stat_pval
  environment(fn) <- list2env(list(duplicated = function(x, ...) {
    if (identical(x, map)) stop("subselected a unique significance dictionary")
    base::duplicated(x, ...)
  }), parent = environment(fn))
  x <- c("0.0011", "0.03", "0", "0.05000000000000001", "0.912", NA)
  for (thresholds in list(map, c(map[1L], map))) {
    expect_identical(fn(x, map_signif = thresholds), stat_pval(x, map_signif = thresholds))
  }
})

test_that("significance map bounds need no temporary range vector input", {
  fn <- .validate_signif_map
  environment(fn) <- list2env(list(range = function(...) stop("copied significance thresholds to calculate their range")),
    parent = environment(fn))
  map <- setNames(seq(0, 1, length.out = 1024L), seq_len(1024L))
  expect_identical(fn(map), NULL)
  expect_error(fn(c(map, bad = Inf)), "map_signif")
  expect_error(fn(c(map, bad = -1e-9)), "map_signif")
})

test_that("plain P-value validation avoids rebuilding a numeric range", {
  f <- stat_pval
  environment(f) <- list2env(list(range = function(...) stop("recomputed the range of plain P-value inputs")),
                             parent = environment(f))
  for (x in list(c(a = .01, b = NA_real_, c = .2, d = 1), c(NA_real_, NaN), numeric())) {
    expect_identical(f(x), stat_pval(x))
  }
  expect_error(f(c(.5, -Inf)), "finite P-values")
  expect_error(f("1.1"), "finite P-values")
})

test_that("ordinary P value text skips an empty missing token update", {
  f <- stat_pval
  environment(f) <- list2env(list("[<-" = function(x, i, ..., value) {
    if (is.character(x) && identical(value, NA_character_) && is.logical(i) && !any(i))
      stop("assigned an empty P-value missing token selection")
    base::"[<-"(x, i, ..., value = value)
  }), parent = environment(f))
  for (x in list(c("<0.001", "0.02", "1"), c("0.02", "NA", "NaN", "0.9"))) {
    expect_identical(f(x), stat_pval(x))
  }
})

test_that("complete exact P-value strings validate the existing vector", {
  x <- c("0.001", ".02", "1", "0", "0.5", "0.00e+00")
  f <- stat_pval
  environment(f) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(!is.na(text))) && all(x))
      stop("collected rows for complete exact P-value strings")
    base::which(x, ...)
  }), parent = environment(f))
  for (value in list(x, c(x, NA_character_), c(x, "<0.002", "≥0.005"))) {
    expect_identical(f(value), stat_pval(value))
  }
  expect_error(f(c(x, "broken")), "numeric strings")
})

test_that("P-value star annotations accept expression entries without evaluation", {
  x <- expression(alpha, stop("do not evaluate"), NA_character_)
  names(x) <- c("label", "call", "missing")
  want <- c("alpha**", paste0(as.character(x)[2L], "**"), NA_character_)
  names(want) <- names(x)
  expect_identical(stat_pval(x, add_star_p = rep(.01, 3L)), want)
  expect_identical(stat_pval(expression(), add_star_p = numeric()), character())
})

test_that("identical threshold strings share decimal comparison work", {
  x <- rep(c("0.001", "0.100"), 40L)
  fn <- stat_pval
  environment(fn) <- list2env(list(sub = function(pattern, replacement, x, ...) {
    if (length(x) > 1L &&
        identical(pattern, "[eE].*$") && length(unique(x)) == 1L)
      stop("parsed identical tied P-value decimal text repeatedly")
    base::sub(pattern, replacement, x, ...)
  }), parent = environment(fn))
  expect_identical(fn(x), stat_pval(x))
  x[1:3] <- c("0.001000000000000000001", "0.000999999999999999999", "0.001")
  expect_identical(fn(x), stat_pval(x))
})

test_that("AsIs numeric P-value star selection uses threshold indexing", {
  x <- letters[1:6]
  p <- I(c(.001, .02, NA, NaN, .05, .2))
  f <- stat_pval
  environment(f) <- list2env(list("[<-" = function(x, i, ..., value) {
    if (is.character(x) && length(x) == length(p) && is.logical(i) && value %in% c("*", "**", "***", "."))
      stop("assigned P-value stars separately for each AsIs threshold")
    base::"[<-"(x, i, ..., value = value)
  }), parent = environment(f))
  expect_identical(f(x, add_star_p = p), stat_pval(x, add_star_p = p))
  expect_identical(f(setNames(x, x), add_star_p = p), stat_pval(setNames(x, x), add_star_p = p))
})

test_that("repeated mixed decimal ties compare one copy of each spelling", {
  x <- rep(c("0.04999999999999999999", "0.050000000000000001", "5e-2"), 110L)
  fn <- stat_pval
  environment(fn) <- list2env(list(sub = function(pattern, replacement, x, ...) {
    if (identical(pattern, "[eE].*$") && length(x) == 330L)
      stop("split decimal mantissas for repeated ties")
    base::sub(pattern, replacement, x, ...)
  }), parent = environment(fn))
  expected <- rep(c("0.050*", "0.050", "0.050*"), 110L)
  expect_identical(fn(x, mode = "stars", map_signif = c("*" = 0.05)), expected)
})

test_that("unbounded P-value text needs no allocated bound flags", {
  x <- c(NA_character_, "0", "1", "0.05", "0.04", "nan")
  x[6L] <- "NaN"
  fn <- stat_pval
  environment(fn) <- list2env(list(rep = function(x, ...) {
    if (identical(x, FALSE)) stop("allocated bound flags for unbounded text")
    base::rep(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(x, mode = "stars"), stat_pval(x, mode = "stars"))
  expect_identical(fn(x, mode = "plain"), stat_pval(x, mode = "plain"))
})

test_that("one significance cut keeps ties together", {
  fn <- stat_pval
  environment(fn) <- list2env(list(split = function(...) {
    stop("split ties for a single P-value threshold")
  }), parent = environment(fn))
  x <- c("0.050000000000000001", "0.05", "5e-2", ".049999999999999999", NA, ">0.1")
  expect_identical(fn(x, mode = "stars", map_signif = c("*" = 0.05)),
                   c("0.050", "0.050*", "0.050*", "0.050*", NA, ">0.1"))
})

test_that("underflowing P-value powers avoid insignificant digit padding", {
  fn <- stat_pval
  environment(fn) <- list2env(list(strrep = function(x, times) {
    if (identical(x, "0") && length(times) == 4L) stop("padded digits for unequal decimal powers")
    base::strrep(x, times)
  }), parent = environment(fn))
  x <- c("1e-400", ".000e-500", "3e-500", "+0", ".1")
  expect_identical(fn(x, mode = "stars", map_signif = c("*" = 0)),
                   c("<0.001", "<0.001*", "<0.001", "<0.001*", "0.100"))
})

test_that("interior decimal P-values do not allocate endpoint flags", {
  x <- c("0.001", "0.0010000000000000001", "0.34", "0.99", "<0.05")
  fn <- stat_pval
  environment(fn) <- list2env(list(`%in%` = function(x, table) {
    if (identical(substitute(x), quote(x_num)) && identical(table, c(0, 1)))
      stop("compared every interior decimal P-value with both endpoints")
    base::`%in%`(x, table)
  }), parent = environment(fn))
  expect_identical(fn(x, mode = "stars"), stat_pval(x, mode = "stars"))
  expect_identical(fn(x, mode = "plain"), stat_pval(x, mode = "plain"))
})

test_that("P-values above the rounding boundary skip candidate flags", {
  f <- stat_pval
  environment(f) <- list2env(list(which = function(x, ...) {
    if (is.call(substitute(x)) && identical(substitute(x)[[2L]], quote(magnitude)))
      stop("looked for rounded zeros in interior P-values")
    base::which(x, ...)
  }), parent = environment(f))
  x <- c(a = .014, b = .121, c = NA_real_)
  expect_identical(f(x, mode = "pvalue"), c(a = "0.014", b = "0.121", c = NA_character_))
  expect_identical(stat_pval(c(0, .00023), mode = "pvalue"), rep("<0.001", 2L))
})

test_that("nonsignificant P-values bypass interval searches", {
  f <- stat_pval
  environment(f) <- list2env(list(findInterval = function(x, ...) {
    if (length(x) && min(x) > .05) stop("searched significance thresholds for nonsignificant values")
    base::findInterval(x, ...)
  }), parent = environment(f))
  levels <- c("*" = 0.05, "**" = 0.01)
  expect_identical(f(c(.1, .9), mode = "stars", map_signif = levels), c("0.100", "0.900"))
  expect_identical(f(c("0.100", "0.900"), mode = "stars", map_signif = levels), c("0.100", "0.900"))
  expect_identical(f(c(0.05, 0.009), mode = "stars", map_signif = levels), c("0.050*", "0.009**"))
})

test_that("empty P-value inputs skip finite-range evaluation", {
  f <- stat_pval
  environment(f) <- list2env(list(min = function(...) {
    if (identical(as.list(substitute(list(...)))[[2L]], quote(p)) && !length(list(...)[[1L]]))
      stop("scanned limits of empty P-values")
    base::min(...)
  }), parent = environment(f))
  expect_identical(f(numeric(), mode = "pvalue"), character())
  expect_identical(f(numeric(), mode = "stars"), character())
  expect_error(f(numeric(), mode = "stars", map_signif = c("*" = Inf)), "map_signif")
})

test_that("small plain P-value vectors bypass duplicate eligibility scans", {
  fn <- stat_pval
  environment(fn) <- list2env(list("==" = function(e1, e2) {
    if (identical(substitute(e1), quote(x_num)) && length(e1) <= 1024L) stop("unnecessary == in stat_pval")
    base::`==`(e1, e2)
  }), parent = environment(fn))
  expect_identical(fn(c(-0, 0, 0.04), mode = "plain"), c("-0.00", "0.00", "0.04"))
  x <- rep(c(-0, 0, .95), 650L)
  expect_identical(fn(x, mode = "plain"), rep(c("-0.00", "0.00", "0.95"), 650L))
})

test_that("missing P-values do not force significance work above all limits", {
  fn <- stat_pval
  environment(fn) <- list2env(list("findInterval" = function(x, vec, ...) {
    if (length(x) > 100L && !any(x < max(vec), na.rm = TRUE)) stop("unnecessary findInterval in stat_pval")
    base::findInterval(x, vec, ...)
  }), parent = environment(fn))
  text <- rep(c("observed", "missing"), 600L)
  expect_identical(fn(text, add_star_p = rep(c(.5, NA), 600L)), text)
  expect_identical(fn(text, add_star_p = rep(NA_real_, length(text))), text)
  expect_identical(fn("cell", add_star_p = .001), "cell***")
})

test_that("decimal star ties drop missing comparisons without a separate mask", {
  fn <- stat_pval
  environment(fn) <- list2env(list("is.na" = function(x) {
    if (identical(substitute(x), quote(pvals)) && !anyNA(x)) stop("unnecessary is.na in stat_pval")
    base::is.na(x)
  }), parent = environment(fn))
  x <- c("0.049999999999999999", "0.050000000000000001", "0.06", NA_character_)
  expect_identical(fn(x), c("0.050*", "0.050.", "0.060.", NA_character_))
  expect_identical(fn("0.05", map_signif = c("!" = 0.05)), "0.050!")
})

test_that("decimal significance rows are indexed once per cutoff", {
  fn <- stat_pval
  calls <- 0L
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(rows)) && identical(substitute(i), quote(above))) calls <<- calls + 1L
    base::"["(x, i, ...)
  }), parent = environment(fn))
  # Include an exact cutoff so the tied group needs a partial row selection.
  x <- c("0.049999999999999999", "0.050000000000000001", "0.05")
  expect_identical(fn(x), c("0.050*", "0.050.", "0.050*"))
  expect_identical(calls, 1L)
})

test_that("validated p-value bounds share one presence flag through formatting", {
  fn <- stat_pval
  environment(fn) <- list2env(list("any" = function(..., na.rm = FALSE) {
    if (identical(substitute(list(...))[[2L]], quote(bounded))) stop("unexpected any in stat_pval")
    base::any(..., na.rm = na.rm)
  }), parent = environment(fn))
  x <- rep(c("<=0", "0.01", " 0.5 ", ">=1", NA_character_), 300L)
  for (mode in c("stars", "plain")) expect_identical(fn(x, mode = mode), stat_pval(x, mode = mode))
  expect_error(fn(rep(c("0.1", "<0"), 300L)), "strict bound")
  expect_error(fn(c("<words", "0.5")), "numeric bounds")
})

test_that("decimal significance exponent extraction is limited to scientific spellings", {
  fn <- stat_pval
  environment(fn) <- list2env(list("sub" = function(pattern, replacement, x, ...) {
    if (identical(pattern, "^.*[eE]") && identical(substitute(x), quote(text))) stop("unexpected sub in stat_pval")
    base::sub(pattern, replacement, x, ...)
  }), parent = environment(fn))
  x <- c("0.05", "0.0500000000000000001", "5e-2", "50E-3", "0.0499999999999999999")
  expect_identical(fn(x, digits = 3L), stat_pval(x, digits = 3L))
  result <- fn(x, digits = 3L, mode = "stars")
  expect_identical(result, stat_pval(x, digits = 3L, mode = "stars"))
  expect_identical(endsWith(result, "*"), c(TRUE, FALSE, TRUE, TRUE, TRUE))
})

test_that("large vectors of identical character p values restore output by replication", {
  fn <- stat_pval
  environment(fn) <- list2env(list("match" = function(x, table, ...) {
    if (identical(substitute(table), quote(keys)) && length(table) == 1L && length(x) > 1000L) stop("unexpected match in stat_pval")
    base::match(x, table, ...)
  }), parent = environment(fn))
  x <- stats::setNames(rep("0.0499999", 1100L), paste0("g", 1:1100))
  expect_identical(fn(x), stats::setNames(rep(stat_pval(x[[1L]]), length(x)), names(x)))
  x[1L] <- "<0.01"
  expect_identical(fn(x), stat_pval(x))
})

test_that("one numeric p-value key expands without row remapping", {
  fn <- stat_pval
  environment(fn) <- list2env(list("match" = function(x, table, ...) {
    if (identical(substitute(x), quote(x_num)) && length(table) == 1L && length(x) >= 1024L) stop("unexpected match in stat_pval")
    base::match(x, table, ...)
  }), parent = environment(fn))
  for (v in c(0, 0.05, .85, NA_real_)) {
    x <- stats::setNames(rep(v, 1200L), paste0("cell", 1:1200))
    for (mode in c("plain", "pvalue", "stars")) {
      expect_identical(fn(x, mode = mode), stats::setNames(rep(stat_pval(v, mode = mode), length(x)), names(x)))
    }
  }
})

test_that("plain decimal formatting skips P-value endpoint diagnostics", {
  fn <- stat_pval
  environment(fn) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(!is.na(values) & (is.na(x_num) | x_num %in% c(0, 1)))))
      stop("audited P-value endpoints in plain mode")
    base::which(x, ...)
  }), parent = environment(fn))
  x <- c(zero = "0", negzero = "-0", one = "1", exponent = "5e-400",
         beyond = "2", bound = " >1 ", long = paste0("1", strrep("0", 8000L), "e-8000"),
         absent = NA_character_)
  expect_identical(fn(x, mode = "plain"),
                   setNames(c("0.00", "-0.00", "1.00", "0.00", "2.00", ">1",
                              "1.00", NA_character_), names(x)))
  expect_error(stat_pval(x["beyond"]), "between 0 and 1")
  expect_error(stat_pval(">1"), "strict bound")
})

test_that("bound detection collects indices without a full logical mask", {
  x <- c(missing = NA_character_, left = " \u2264 0.05", exact = ".01",
         another = NA_character_, right = " >=1 ", tiny = "0.0002")
  fn <- stat_pval
  environment(fn) <- list2env(list(grepl = function(pattern, x, ...) {
    if (identical(pattern, "^[<>\u2264\u2265]")) stop("reserved a full bound mask")
    base::grepl(pattern, x, ...)
  }), parent = environment(fn))
  expect_identical(fn(x), stat_pval(x))
  expect_identical(fn(x[c(1L, 3L, 4L, 6L)]), stat_pval(x[c(1L, 3L, 4L, 6L)]))
  expect_identical(fn(x[-c(1L, 4L)]), stat_pval(x[-c(1L, 4L)]))
  expect_identical(fn(x[c(2L, 5L)]), stat_pval(x[c(2L, 5L)]))
  expect_error(fn(c(x, "<words")), "numeric strings or numeric bounds")
})

test_that("sparse p-value bounds are tracked by position without a second row mask", {
  fn <- stat_pval
  env <- new.env(parent = environment(fn))
  env$rep <- function(x, ...) {
    if (identical(x, FALSE)) stop("allocated a separate full-length bounds mask")
    base::rep(x, ...)
  }
  environment(fn) <- env
  x <- c(exact = "0.05", missing = NA_character_, bound = " > 0.10 ", zero = "0",
         token = "NaN", bound2 = "\u2264 1", plain = "0.20")
  expect_identical(fn(x), stats::setNames(c("0.050*", NA, "> 0.10", "<0.001***",
    NA, "\u2264 1", "0.200"), names(x)))
  expect_error(fn(c(NA_character_, " > 1 ", "<= 0")), "strict bound")
})

test_that("stat_pval does not allocate a vector of empty significance labels", {
  fn <- stat_pval
  env <- new.env(parent = environment(fn))
  env$paste0 <- function(...) {
    args <- list(...)
    if (length(args) != 2L || !identical(args[[2L]], ""))
      stop("pasted a vector of empty significance labels")
    base::paste0(...)
  }
  environment(fn) <- env
  x <- c(a = "ER", b = NA_character_, c = "PR")
  expect_identical(fn(x, add_star_p = c(.2, NA, .5)), x)
  expect_identical(fn(c(a = .2, b = NA, c = .5)), c(a = "0.200", b = NA, c = "0.500"))
  expect_identical(fn(x, add_star_p = c(.001, .001, .01), map_signif = numeric()), x)
  latin1 <- iconv("caf\u00e9", to = "latin1")
  Encoding(latin1) <- "latin1"
  expect_identical(Encoding(fn(latin1, add_star_p = .2)), Encoding(paste0(latin1, "")))
  expect_identical(fn(c(a = .001, b = .02), map_signif = numeric()), c(a = "0.001", b = "0.020"))
  expect_error(fn(.2, map_signif = c(star = Inf)), "map_signif")
})

test_that("plain zero-heavy vectors share formatting without losing signed zero", {
  fn <- stat_pval
  env <- new.env(parent = environment(fn))
  length_formatted <- NULL
  env$sprintf <- function(fmt, ...) {
    if (identical(fmt, "%.2f")) length_formatted <<- length(list(...)[[1L]])
    base::sprintf(fmt, ...)
  }
  environment(fn) <- env
  for (zero in list(0L, 0, -1 / Inf)) {
    x <- rep(c(zero, 2L), 700L)
    expect_identical(fn(x, mode = "plain"), base::sprintf("%.2f", x))
    expect_identical(length_formatted, 2L)
  }
  x <- rep(c(0, -1 / Inf, 2), 500L)
  expect_identical(fn(x, mode = "plain"), base::sprintf("%.2f", x))
  expect_identical(length_formatted, length(x))
})

test_that("Reuse the strongest significance mark when every probability is below its threshold", {
  x <- seq(1e-6, 9e-4, length.out = 1500L)
  f <- stat_pval
  environment(f) <- list2env(list(findInterval = function(x, vec, ...) {
    if (length(x) == 1500L && length(vec) > 1L) stop("looked up every uniformly strongest significance mark")
    base::findInterval(x, vec, ...)
  }), parent = environment(f))
  expect_identical(f(x), stat_pval(x))
  expect_true(all(endsWith(f(x), "***")))
  expect_identical(f(sprintf("%.12f", x)), stat_pval(sprintf("%.12f", x)))
})

test_that("Constant finite probabilities need no full dictionary", {
  format_p <- stat_pval
  environment(format_p) <- list2env(list(unique = function(x, ...) {
    if (length(x) > 1024L) stop("hashed a constant probability vector")
    base::unique(x, ...)
  }), parent = environment(format_p))
  x <- setNames(rep(.004, 4096L), paste0("row", seq_len(4096L)))
  for (mode in c("stars", "pvalue", "plain")) {
    expected <- setNames(rep(stat_pval(.004, mode = mode), length(x)), names(x))
    expect_identical(format_p(x, mode = mode), expected)
  }
  nearly <- rep(.004, 4096L)
  nearly[2L] <- NA_real_
  nearly[3L] <- .8
  expect_identical(stat_pval(nearly), stat_pval(c(.004, NA_real_, .8))[match(nearly, c(.004, NA_real_, .8))])
  signed <- rep(c(0, -0), 2048L)
  expect_identical(stat_pval(signed, mode = "plain"), sprintf("%.2f", signed))
})

test_that("Large scientific vectors collect mantissas and exponents with one full scan", {
  values <- rep(c("1.2e-200", "0.1E+3", "-4e+10", "3.45", NA_character_), 500L)
  f <- .pvalue_decimal_parts
  expected <- f(values)
  environment(f) <- list2env(list(grep = function(pattern, x, ...) {
    if (identical(pattern, "[eE]") && length(x) > 1024L) stop("scanned scientific input twice")
    base::grep(pattern, x, ...)
  }), parent = environment(f))
  expect_identical(f(values), expected)
  expect_identical(expected$exponent[1:5], c(-200, 3, 10, 0, 0))
})

test_that("Completely missing p-value vectors preserve names without formatting keys", {
  v <- setNames(rep.int(NA_character_, 1500L), paste0("row", 1:1500))
  f <- stat_pval
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (is.character(x) && length(x) > 1024L) stop("deduplicated a completely missing p-value vector")
    base::unique(x, ...)
  }), parent = environment(f))
  expect_identical(f(v, mode = "stars"), v)
  expect_identical(f(rep(c(NaN, NA_real_), 750L), mode = "plain"), unname(v))
  expect_error(f(v, mode = "stars", map_signif = c(star = Inf)), "map_signif")
})

test_that("All-bound p-value strings retain their labels and map validation", {
  input <- c(a = " < 0.1 ", b = "\u22650.01", c = "> 0.4", d = "<=1")
  fn <- stat_pval
  environment(fn) <- list2env(list(sprintf = function(fmt, ...) {
    if (identical(fmt, "%%.%df")) stop("prepared numeric formats for all-bound probability text")
    base::sprintf(fmt, ...)
  }), parent = environment(fn))
  for (mode in c("stars", "pvalue", "plain")) {
    expect_identical(fn(input, mode = mode), stat_pval(input, mode = mode))
  }
  expect_error(fn(input, mode = "stars", map_signif = c("x" = 1.1)), "map_signif")
})

test_that("Ordinary missing decimal tokens do not require another full text scan", {
  x <- rep(c("0.125", NA_character_, "0.6", "1e-9"), 600L)
  f <- .parse_decimal_tokens
  environment(f) <- list2env(list("is.na" = function(x) {
    if (identical(substitute(x), quote(text)) && length(x) > 1024L)
      stop("rechecked all decimal text for an ordinary missing value")
    base::is.na(x)
  }), parent = environment(f))
  expect_identical(f(x), as.numeric(x))
})

test_that("Repeated UTF-8 probability padding is trimmed once per spelling", {
  x <- enc2utf8(rep(c("\u00a00.004\u2003", "\u2002>=0.05\u00a0"), 712L))
  f <- .trim_pvalue_space
  environment(f) <- list2env(list(gsub = function(pattern, replacement, x, ...) {
    if (identical(substitute(pattern), quote(trim)) && length(x) > 1024L)
      stop("trimmed every repeated probability label")
    base::gsub(pattern, replacement, x, ...)
  }), parent = environment(f))
  expect_identical(f(x), .trim_pvalue_space(x))
  expect_identical(unique(f(x)), c("0.004", ">=0.05"))
})

test_that("Complex P values report the offending real-valued input contract", {
  expect_error(stat_pval(c(0.025 + 0i, 1i)), "x.*real")
  expect_error(stat_pval(1i, mode = "plain"), "x.*real")
  expect_error(stat_pval("estimate", add_star_p = 0.025 + 0i), "add_star_p.*real")
  expect_identical(stat_pval(1i, add_star_p = 0.025), stat_pval("0+1i", add_star_p = 0.025))
})

test_that("Repeated numeric P values keep their names without sampling duplicates", {
  p <- stats::setNames(rep.int(0.04567, 6000L), paste0("p", seq_len(6000L)))
  f <- stat_pval
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (is.numeric(x) && length(x) == 1024L) stop("sampled a constant P-value vector")
    base::unique(x, ...)
  }), parent = environment(f))
  for (mode in c("plain", "stars", "pvalue")) {
    expect_identical(f(p, mode = mode), stat_pval(p, mode = mode))
  }
  expect_identical(f(unname(p), mode = "pvalue"), rep.int("0.046", length(p)))
})

test_that("Probabilities strictly inside one middle band can share their markers", {
  p <- seq(0.015, 0.045, length.out = 2000L)
  f <- stat_pval
  environment(f) <- list2env(list(findInterval = function(x, ...) {
    if (identical(substitute(x), quote(pvals)) && length(x) == length(p))
      stop("indexed every P value within one significance band")
    base::findInterval(x, ...)
  }), parent = environment(f))
  expect_identical(f(rep.int("row", length(p)), add_star_p = p), rep.int("row*", length(p)))
  text <- sprintf("%.9f", p)
  expect_identical(f(text), stat_pval(text))
  tie <- replace(text, 99L, "0.0500000000000000001")
  expect_identical(stat_pval(tie)[99L], stat_pval("0.0500000000000000001"))
})

test_that("Repeated textual P value endpoints need only one representative string", {
  d <- stats::setNames(rep.int(" 0.001000000000000001 ", 1250L), paste0("r", 1:1250))
  f <- stat_pval
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(x)) && length(x) == length(d))
      stop("hashed a uniform text probability")
    base::unique(x, ...)
  }), parent = environment(f))
  expect_identical(f(d), stat_pval(d))
  expect_identical(names(f(d)), names(d))
})

test_that("Uniform Unicode P value whitespace is trimmed only once without a full lookup", {
  d <- rep.int(enc2utf8("\u00a00.0125\u2003"), 1400L)
  f <- .trim_pvalue_space
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(text)) && length(x) == length(d))
      stop("deduplicated an identical probability whitespace buffer")
    base::unique(x, ...)
  }), parent = environment(f))
  expect_identical(f(d), rep.int("0.0125", length(d)))
})

test_that("Ordinary probabilities below the display step need no printed zero scan", {
  f <- stat_pval
  environment(f) <- list2env(list(grepl = function(pattern, x, ...) {
    if (identical(substitute(x), quote(out[maybe_zero]))) stop("scanned formatted probability zeroes")
    base::grepl(pattern, x, ...)
  }), parent = environment(f))
  expect_identical(f(c(-0, 0.0002, 0.00091, 0.001, NA), mode = "pvalue"),
                   c("<0.001", "<0.001", "<0.001", "0.001", NA_character_))
  expect_identical(f(c(0, 1e-320), digits = 325L, mode = "pvalue"),
                   stat_pval(c(0, 1e-320), digits = 325L, mode = "pvalue"))
  expect_identical(f(c("0.00099999999999999999", "0.001"), mode = "pvalue"),
                   c("<0.001", "0.001"))
})

test_that("Sub-step probability vectors share one bound and retain their significance bands", {
  p <- seq(0.00001, 0.00099, length.out = 1400L)
  f <- stat_pval
  environment(f) <- list2env(list(sprintf = function(fmt, ...) {
    args <- as.list(substitute(list(...)))[-1L]
    if (identical(args, list(quote(format_x))) && length(list(...)[[1L]]) >= 1024L)
      stop("formatted a vector entirely below the smallest step")
    base::sprintf(fmt, ...)
  }), parent = environment(f))
  expect_identical(f(p, mode = "pvalue"), rep.int("<0.001", length(p)))
  map <- c("!" = 0.0005, "*" = 0.05)
  expect_identical(f(p, map_signif = map), stat_pval(p, map_signif = map))
})

test_that("Scientific-only decimal rows reuse their token and exponent positions", {
  x <- stats::setNames(sprintf("%de-%d", seq_len(1400L), rep(3:10, length.out = 1400L)),
                      paste0("r", seq_len(1400L)))
  f <- .pvalue_decimal_parts
  environment(f) <- list2env(stats::setNames(list(function(x, ...) {
    expr <- as.list(substitute(list(...)))[-1L]
    if (identical(substitute(x), quote(text)) && identical(expr, list(quote(scientific))) &&
        length(list(...)[[1L]]) == length(x)) stop("gathered every scientific token")
    base::`[`(x, ...)
  }), "["), parent = environment(f))
  expect_identical(f(x), .pvalue_decimal_parts(x))
  x[5:6] <- c(NA, "0.25")
  expect_identical(f(x), .pvalue_decimal_parts(x))
})

test_that("Inclusive numeric significance cutoffs use a common star label", {
  p <- seq(.02, .05, length.out = 1500L)
  format <- stat_pval
  environment(format) <- list2env(list(findInterval = function(x, ...) {
    if (length(x) > 1024L) stop("classified every value in one inclusive band")
    base::findInterval(x, ...)
  }), parent = environment(format))
  expect_identical(format(p, mode = "stars"), stat_pval(p, mode = "stars"))
  expect_true(all(endsWith(format(p, mode = "stars"), "*")))
  expect_false(endsWith(format("0.050000000000000001", mode = "stars"), "*"))
})

test_that("A mixed probability batch does not format decimals for its hidden bound rows", {
  x <- c(0, NA_real_, seq(1e-7, .000999, length.out = 1200L),
          seq(.001, .1, length.out = 400L))
  format <- stat_pval
  environment(format) <- list2env(list(sprintf = function(fmt, ...) {
    if (identical(fmt, "%.3f") && length(list(...)[[1L]]) > 1024L)
      stop("formatted decimal text for bounded probability rows")
    base::sprintf(fmt, ...)
  }), parent = environment(format))
  for (mode in c("pvalue", "stars")) {
    expect_identical(format(x, mode = mode), stat_pval(x, mode = mode))
  }
})

test_that("Plain scientific vectors produce mantissas and exponents without row indices", {
  n <- 1600L
  mantissa <- rep(c("1.23", "-0.32", "+4.40", "5"), length.out = n)
  exponent <- rep(c(-200, 42, 16, 0), length.out = n)
  values <- paste0(mantissa, rep(c("e", "E"), length.out = n), sprintf("%+d", exponent))
  f <- .pvalue_decimal_parts
  environment(f) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(positions > 0L)) && length(x) == n)
      stop("indexed every scientific decimal row")
    base::which(x, ...)
  }), parent = environment(f))
  expect_identical(f(values), list(mantissa = mantissa, exponent = exponent))
})

test_that("Named scientific tokens retain names without collecting row indices", {
  n <- 1600L
  parts <- stats::setNames(rep(c("1.10", "-4.2", "0.7"), length.out = n), paste0("r", seq_len(n)))
  exp <- rep(c(-12, 10, -200), length.out = n)
  text <- stats::setNames(paste0(parts, "e", exp), names(parts))
  f <- .pvalue_decimal_parts
  environment(f) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(positions > 0L)) && all(x))
      stop("indexed every named scientific row")
    base::which(x, ...)
  }), parent = environment(f))
  expect_identical(f(text), list(mantissa = parts, exponent = exp))
  text <- structure(text, description = "fixture")
  expect_identical(.pvalue_decimal_parts(text)$mantissa,
                   structure(parts, description = "fixture"))
})

test_that("Uniform significance bands recycle one marker during formatting", {
  n <- 1800L
  x <- seq(.027, .046, length.out = n)
  labels <- sprintf("Label%04d", seq_len(n))
  f <- stat_pval
  environment(f) <- list2env(list(rep.int = function(x, times) {
    if (is.character(x) && identical(x, "*") && times == n)
      stop("expanded a common significance marker before concatenation")
    base::rep.int(x, times)
  }), parent = environment(f))
  expect_identical(f(labels, add_star_p = x), paste0(labels, "*"))
  expect_identical(f(x, mode = "stars"), paste0(stat_pval(x, mode = "pvalue"), "*"))
})

test_that("Fixed scientific positions retain token names and exponents", {
  n <- 1450L
  mantissa <- sprintf("%d.%03d", seq_len(n) %% 9L, seq_len(n) %% 1000L)
  ex <- rep(c(13L, -7L, 4L), length.out = n)
  x <- stats::setNames(paste0(mantissa, "e", sprintf("%+03d", ex)), paste0("p", seq_len(n)))
  f <- .pvalue_decimal_parts
  environment(f) <- list2env(list(substring = function(text, first, last = 1000000L) {
    if (length(text) >= 1024L && (length(first) > 1L || length(last) > 1L))
      stop("allocated one scientific split offset per string")
    base::substring(text, first, last)
  }), parent = environment(f))
  expect_identical(f(x), .pvalue_decimal_parts(x))
  expect_identical(f(x)$exponent, as.double(ex))
})

test_that("Uniform signed zeros need one P-value rendering", {
  x <- rep(c(-0, 0), 1024L)
  fn <- stat_pval
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (length(x) > 1024L) stop("deduplicated all signs of a zero P-value")
    base::unique(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(x, mode = "pvalue"), rep("<0.001", length(x)))
  expect_identical(fn(x, mode = "stars"), rep("<0.001***", length(x)))
  expect_identical(stat_pval(x, mode = "plain"), rep(c("-0.00", "0.00"), 1024L))
})

test_that("Subnormal decimal P-values respect the requested displayed step", {
  x <- c(zero = "0", below = "9e-325", boundary = "1e-324", rounded = "1.51e-324",
         carry = "9.96e-323", even = "2.5e-324", bound = "<1e-325", absent = NA_character_)
  step <- paste0("0.", strrep("0", 323L), "1")
  expected <- c(zero = paste0("<", step), below = paste0("<", step), boundary = step,
                rounded = paste0("0.", strrep("0", 323L), "2"),
                carry = paste0("0.", strrep("0", 321L), "100"),
                even = paste0("0.", strrep("0", 323L), "2"),
                bound = "<1e-325", absent = NA_character_)
  expect_identical(stat_pval(x, mode = "pvalue", digits = 324L), expected)
  star <- stat_pval(x, mode = "stars", digits = 324L)
  expect_identical(star[1:6], setNames(paste0(expected[1:6], "***"), names(expected)[1:6]))
  expect_identical(star[7:8], expected[7:8])
})

test_that("Ordered repeated numerical P-values keep signed zeros and significance labels", {
  x <- rep(c(.89, .051, .049, .0001, 0, -0), c(240L, 460L, 420L, 380L, 163L, 146L))
  fn <- stat_pval
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(x_num)) && length(x) >= 1024L)
      stop("matched every ordered numerical P-value")
    base::match(x, table, ...)
  }), parent = environment(fn))
  for (mode in c("plain", "pvalue", "stars")) {
    expect_identical(fn(x, mode = mode), stat_pval(x, mode = mode))
  }
})

test_that("Decimal p-values near the normal boundary retain their exact digits", {
  values <- c("2.2250738585072012e-308", "2.2250738585072014e-308")
  expected <- paste0("0.", strrep("0", 307L), c("22250738585072012", "22250738585072014"))
  expect_identical(stat_pval(values, digits = 324L, mode = "pvalue"), expected)
})

test_that("Exact tiny p-value labels batch decimal padding while retaining carry and ties", {
  x <- c(sprintf("%d.125e-320", 1:128), "9.99995e-320", "1.125e-321", "1.175e-321",
         "2.5e-324", "2.51e-324", "3.5e-324", "1e-327", "0")
  want <- .format_tiny_pvalues(x, 324L)
  f <- .format_tiny_pvalues
  calls <- 0L
  environment(f) <- list2env(list(strrep = function(x, times) {
    calls <<- calls + 1L
    base::strrep(x, times)
  }), parent = environment(f))
  expect_identical(f(x, 324L), want)
  expect_lte(calls, 8L)
})

test_that("One observed probability band need not locate an interval for each row", {
  p <- rep(c(NA_real_, 0.002, 0.004, 0.007), times = 400L)
  label <- rep("coefficient", length(p))
  expected <- stat_pval(label, add_star_p = p)
  f <- stat_pval
  environment(f) <- list2env(list(findInterval = function(x, ...) {
    if (length(x) > 2L) stop("located each row of one observed significance band")
    base::findInterval(x, ...)
  }), parent = environment(f))
  expect_identical(f(label, add_star_p = p), expected)
  expect_identical(unique(expected[is.na(p)]), "coefficient")
})

test_that("Validated external probabilities reuse their observed bounds", {
  p <- rep(c(.0015, .0045, NA_real_, .009), 450L)
  x <- paste0("term", seq_along(p))
  expected <- stat_pval(x, add_star_p = p)
  f <- stat_pval
  calls <- 0L
  environment(f) <- list2env(list(min = function(..., na.rm = FALSE) {
    inputs <- list(...)
    if (length(inputs) == 2L && identical(inputs[[2L]], p)) {
      calls <<- calls + 1L
      if (calls > 1L) stop("rescanned validated external probability bounds")
    }
    base::min(..., na.rm = na.rm)
  }), parent = environment(f))
  expect_identical(f(x, add_star_p = p), expected)
  expect_identical(calls, 1L)
})

test_that("Repeated P-value bounds retain separate UTF-8 and Latin-1 encodings", {
  token <- paste0("<=", intToUtf8(160L), "0.03")
  latin <- iconv(token, from = "UTF-8", to = "latin1")
  skip_if(is.na(latin), "Latin-1 conversion unavailable")
  Encoding(latin) <- "latin1"
  expected <- stat_pval(c(token, latin), mode = "pvalue")
  expect_identical(Encoding(expected), c("UTF-8", "latin1"))
  values <- rep(c(token, latin), 900L)
  actual <- stat_pval(values, mode = "pvalue")
  expect_identical(actual, rep(expected, 900L))
  expect_identical(Encoding(actual), rep(Encoding(expected), 900L))
})

test_that("Numeric significance bands reuse validated probability extrema", {
  values <- seq(0.01, 0.02, length.out = 1500L)
  f <- stat_pval
  environment(f) <- list2env(list(min = function(..., na.rm = FALSE) {
    if (identical(substitute(list(...))[[2L]], quote(Inf)) &&
        length(substitute(list(...))) > 2L &&
        identical(substitute(list(...))[[3L]], quote(pvals)))
      stop("recomputed validated significance limits")
    base::min(..., na.rm = na.rm)
  }), parent = environment(f))
  expect_identical(f(values, mode = "stars"), stat_pval(values, mode = "stars"))
  values <- c(values, NA, .999)
  expect_identical(f(values, mode = "stars"), stat_pval(values, mode = "stars"))
})

test_that("Mixed decimal tokens locate frequent scientific exponents without a second scan", {
  raw <- rep(c("0.2", "0.06", "1.1e-12", "0.2", "3E-4", "0.05",
               "0.08", "0.3", "0.04", "0.1", "0.4", "0.5"), 300L)
  f <- .pvalue_decimal_parts
  environment(f) <- list2env(list(grep = function(pattern, x, ...) {
    if (identical(pattern, "[eE]") && length(x) == length(raw))
      stop("rescanned all decimal tokens for exponents")
    base::grep(pattern, x, ...)
  }), parent = environment(f))
  expect_identical(f(raw), .pvalue_decimal_parts(raw))
  expect_equal(f(raw)$exponent[1:5], c(0, 0, -12, 0, -4))
})

test_that("Long missing P-values retain names without building a whole-vector mask", {
  x <- stats::setNames(rep(c(NA_real_, NaN), 1000L), sprintf("p%d", 1:2000))
  fn <- stat_pval
  environment(fn) <- list2env(list(is.na = function(x) {
    if (length(x) == 2000L) stop("allocated a mask for entirely missing P-values")
    base::is.na(x)
  }), parent = environment(fn))
  for (mode in c("plain", "stars")) {
    expect_identical(fn(x, mode = mode), stats::setNames(rep(NA_character_, 2000L), names(x)))
  }
})

test_that("Decimal tokens find infrequent exponent marks while keeping their mantissas exact", {
  x <- sprintf(".%06d", 1:1600)
  x[c(11L, 173L, 919L)] <- c("3.4e-003", "-9E-02", "8e+003")
  ref <- .pvalue_decimal_parts(x)
  fn <- .pvalue_decimal_parts
  environment(fn) <- list2env(list(grep = function(pattern, x, ..., useBytes = FALSE) {
    if (identical(pattern, "[eE]") && !useBytes) stop("used locale matching for ASCII decimal exponent marks")
    base::grep(pattern, x, ..., useBytes = useBytes)
  }), parent = environment(fn))
  expect_identical(fn(x), ref)
  expect_identical(ref$exponent[c(11L, 173L, 919L)], c(-3, -2, 3))
})

test_that("Plain integer P-value formatting preserves names without double formatting", {
  values <- stats::setNames(c(-701:701, NA_integer_), paste0("row", 1:1404))
  expected <- stat_pval(values, mode = "plain", digits = 0)
  f <- stat_pval
  environment(f) <- list2env(list(sprintf = function(fmt, ...) {
    if (identical(fmt, "%.0f") && length(list(...)[[1L]]) > 1000L)
      stop("formatted every plain integer value as a double")
    base::sprintf(fmt, ...)
  }), parent = environment(f))
  expect_identical(f(values, mode = "plain", digits = 0), expected)
})

test_that("Ordered P-value blocks repeat the formatted strings directly", {
  raw <- c(.0001, .0123, .244, .82)
  sizes <- c(250L, 510L, 370L, 230L)
  values <- rep.int(raw, sizes)
  names(values) <- paste0("row", seq_along(values))
  f <- stat_pval
  environment(f) <- list2env(list(rep.int = function(x, times) {
    if (identical(x, seq_along(sizes)) && identical(times, sizes))
      stop("expanded a row index for ordered probability blocks")
    base::rep.int(x, times)
  }), parent = environment(f))
  for (mode in c("plain", "stars", "pvalue")) {
    expected <- stats::setNames(rep.int(stat_pval(raw, mode = mode), sizes), names(values))
    expect_identical(f(values, mode = mode), expected)
  }
})

test_that("Numeric probability formatting reuses validated bounds across display branches", {
  x <- c(seq(.0001, .3, length.out = 1550L), NA, .6)
  reference <- stat_pval(x, mode = "pvalue")
  f <- stat_pval
  environment(f) <- list2env(list(min = function(..., na.rm = FALSE) {
    symbols <- as.list(substitute(list(...)))[-1L]
    if (length(symbols) == 1L && identical(symbols[[1L]], quote(format_x)) && length(list(...)[[1L]]) > 1024L)
      stop("rechecked an already validated P-value minimum")
    base::min(..., na.rm = na.rm)
  }, max = function(..., na.rm = FALSE) {
    symbols <- as.list(substitute(list(...)))[-1L]
    if (length(symbols) == 1L && identical(symbols[[1L]], quote(format_x)) && length(list(...)[[1L]]) > 1024L)
      stop("rechecked an already validated P-value maximum")
    base::max(..., na.rm = na.rm)
  }), parent = environment(f))
  expect_identical(f(x, mode = "pvalue"), reference)
  expect_identical(f(c("<0.001", "0.20", NA), mode = "pvalue"), c("<0.001", "0.200", NA))
})

test_that("Copied scientific P-values preserve their exponent and original inequality label", {
  x <- c(estimate = "2e\u22123", bound = "<1E\u20133", text = " \u22642e\u20142 ", NA)
  expected <- c(estimate = "0.002**", bound = "<1E\u20133", text = "\u22642e\u20142", NA)
  names(expected)[4L] <- ""
  expect_identical(stat_pval(x), expected)
  expect_identical(stat_pval(c("2e\u22123", "5E\u20132"), mode = "pvalue"), c("0.002", "0.050"))
})

test_that("Missing external logical probabilities do not require a row-sized mask", {
  labels <- rep(c("OR", "RR", NA_character_), 480L)
  p <- rep(NA, length(labels))
  f <- stat_pval
  environment(f) <- list2env(list(is.na = function(x) {
    if (is.logical(x) && length(x) >= 1024L)
      stop("allocated an all-missing external P-value mask")
    base::is.na(x)
  }), parent = environment(f))
  expect_identical(f(labels, add_star_p = p), labels)
  p[30L] <- TRUE
  expect_error(f(labels, add_star_p = p), "numeric")
})

test_that("Significance threshold bounds already detect missing entries", {
  fn <- .validate_signif_map
  environment(fn) <- list2env(list(anyNA = function(x, ...) {
    if (is.numeric(x)) stop("scanned thresholds before checking their bounds")
    base::anyNA(x, ...)
  }), parent = environment(fn))
  expect_null(fn(c(a = 0, b = 0.05, c = 1)))
  expect_error(fn(c(a = NA_real_, b = 0.05)), "map_signif")
  expect_error(fn(c(a = 0.05, b = Inf)), "map_signif")
  expect_error(fn(c(a = -0.01, b = 0.05)), "map_signif")
})

test_that("Repeated p-value text formats directly from consecutive run heads", {
  heads <- c("<= 0.001", "0.05", "<= 0.001", NA_character_, "0.00004")
  sizes <- c(1000L, 1200L, 800L, 250L, 500L)
  x <- stats::setNames(rep.int(heads, sizes), paste0("p", seq_len(sum(sizes))))
  fn <- stat_pval
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (is.character(x) && length(x) == sum(sizes)) stop("looked up every repeated p-value label")
    base::match(x, table, ...)
  }), parent = environment(fn))
  expect_identical(fn(x), stats::setNames(rep.int(stat_pval(heads), sizes), names(x)))
})

test_that("Equal printed exponents are converted to numbers once", {
  tokens <- sprintf("%04de-1001", seq_len(1420L))
  expected <- .pvalue_decimal_parts(tokens)
  fn <- .pvalue_decimal_parts
  environment(fn) <- list2env(list(as.numeric = function(x, ...) {
    if (is.character(x) && length(x) > 1024L && all(x == "-1001"))
      stop("parsed every identical scientific exponent")
    base::as.numeric(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(tokens), expected)
  tokens[[31L]] <- "0031e-1031"
  expect_identical(fn(tokens), .pvalue_decimal_parts(tokens))
})

test_that("Repeated validated probabilities reuse known bounds for uniformity", {
  x <- rep.int(.045, 1600L)
  f <- stat_pval
  environment(f) <- list2env(list(min = function(...) {
    if (identical(substitute(list(...))[[2L]], quote(x_num))) stop("scanned the validated uniform probability range again")
    base::min(...)
  }), parent = environment(f))
  expect_identical(f(x), stat_pval(x))
  x[27L] <- NA_real_
  expect_identical(f(x), stat_pval(x))
  expect_true(is.na(f(x)[27L]))
})

test_that("Formatted probability rows need no further significance missingness scan", {
  x <- c(.003, .024, NA, .3, .051, .19)
  f <- stat_pval
  environment(f) <- list2env(list(anyNA = function(x, ...) {
    if (identical(substitute(x), quote(pvals))) stop("rescanned filtered significance probabilities")
    base::anyNA(x, ...)
  }), parent = environment(f))
  expect_identical(f(x), stat_pval(x))
  expect_identical(f(as.character(x)), stat_pval(as.character(x)))
  expect_identical(stat_pval(letters[1:3], add_star_p = c(.02, NA, .001)),
                   c("a*", "b", "c***"))
})

test_that("Validated exponent text need not be checked for encoding twice", {
  x <- c("2e\u22124", "3E\u20134", "<1e\u20143", NA_character_)
  f <- stat_pval
  native <- .normalize_pvalue_exponent
  checks <- 0L
  environment(f) <- list2env(list(.normalize_pvalue_exponent = function(text, validated = FALSE) {
    if (!validated) checks <<- checks + 1L
    native(text)
  }), parent = environment(f))
  expect_identical(f(x), stat_pval(x))
  expect_identical(checks, 0L)
  invalid <- rawToChar(as.raw(255L))
  Encoding(invalid) <- "UTF-8"
  expect_error(stat_pval(invalid), "numeric strings")
  expect_identical(native(invalid), invalid)
})

test_that("Sparse small P values reuse the first display threshold selection", {
  values <- c(seq(1e-6, .0008, length.out = 20L), seq(.002, .99, length.out = 1380L))
  f <- stat_pval
  environment(f) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(magnitude < step))) stop("searched the same P value threshold twice")
    base::which(x, ...)
  }), parent = environment(f))
  out <- f(values, mode = "pvalue")
  expect_identical(out, stat_pval(values, mode = "pvalue"))
  expect_identical(out[1:20], rep("<0.001", 20L))
})

test_that("Unequal scientific token ends avoid a constant position scan", {

  n <- 2500L
  text <- rep(c("1e-9", "1.234e-8"), length.out = n)
  f <- .pvalue_decimal_parts
  environment(f) <- list2env(list(max = function(x, ...) {
    if (identical(substitute(x), quote(positions)) && length(x) == n)
      stop("scanned every exponent marker after its endpoints differed")
    base::max(x, ...)
  }), parent = environment(f))
  expect_identical(f(text), list(mantissa = rep(c("1", "1.234"), n / 2L),
                                exponent = rep(c(-9, -8), n / 2L)))

})

test_that("Exactly represented tiny decimals skip discarded suffix processing", {

  text <- sprintf("%de-319", seq_len(1250L))
  f <- .format_tiny_pvalues
  environment(f) <- list2env(list(substring = function(text, first, last = 1000000L) {
    if (identical(substitute(first), quote(places + 1L))) stop("read discarded digits from all exact subnormal tokens")
    base::substring(text, first, last)
  }), parent = environment(f))
  expect_identical(f(text, 325L), .format_tiny_pvalues(text, 325L))
  half <- c("125e-325", "135e-325", "12345675e-329", "99999e-328", "5e-328")
  expect_identical(f(half, 323L), .format_tiny_pvalues(half, 323L))

})

test_that("Interior P-value strings share validated bounds", {
  f <- stat_pval
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(x, Inf) && length(list(...)) && identical(substitute(list(...))[[2L]], quote(p))) stop("performed redundant work")
    base::"min"(x, ...)
  }), parent = environment(f))
  values <- c(a = "0.017", b = "0.015", c = "0.099")
  expect_identical(f(values, mode = "stars"), stat_pval(values, mode = "stars"))
})

test_that("Multiple bands at one P-value threshold need one range check", {
  f <- stat_pval
  environment(f) <- list2env(list("max" = function(x, ...) {
    if (identical(substitute(x), quote(pvals)) && !length(list(...))) stop("performed redundant work")
    base::"max"(x, ...)
  }), parent = environment(f))
  x <- c(seq(0.001, 0.1, length.out = 1301L), NA_real_, 0.05)
  stars <- c("*" = 0.05)
  expect_identical(f(x, mode = "stars", map_signif = stars),
                   stat_pval(x, mode = "stars", map_signif = stars))
})

test_that("Distinct decimal spellings at a threshold avoid a uniformity scan", {
  f <- stat_pval
  environment(f) <- list2env(list("all" = function(x, ...) {
    if (identical(substitute(x), quote(text == text[[1L]]))) stop("performed redundant work")
    base::"all"(x, ...)
  }), parent = environment(f))
  x <- c("0.050000000000000001", "5e-2", "0.049999999999999999", "0.1")
  stars <- c("*" = 0.05)
  expect_identical(f(x, mode = "stars", map_signif = stars),
                   stat_pval(x, mode = "stars", map_signif = stars))
})

test_that("Numeric P-value strings use their existing range during display", {
  f <- stat_pval
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(format_x))) stop("performed redundant work")
    base::"min"(x, ...)
  }), parent = environment(f))
  x <- c("0.000031", "0.034", NA_character_, "0.22")
  expect_identical(f(x, mode = "stars"), stat_pval(x, mode = "stars"))
  y <- c("<0.000001", "0.008", NA_character_, "0.22")
  expect_identical(stat_pval(y, mode = "stars")[[1L]], y[[1L]])
})

test_that("Zero probabilities with underflowed display steps format directly", {
  f <- stat_pval
  environment(f) <- list2env(list("sprintf" = function(fmt, ...) {
    if (identical(fmt, "%.340f")) stop("performed redundant work")
    base::"sprintf"(fmt, ...)
  }), parent = environment(f))
  values <- setNames(rep.int(0, 1400L), paste0("p", seq_len(1400L)))
  expect_identical(f(values, digits = 340, mode = "stars"),
                   stat_pval(values, digits = 340, mode = "stars"))
  expect_identical(f(c("1e-337", "0"), digits = 340),
                   stat_pval(c("1e-337", "0"), digits = 340))
})

test_that("Already clean repeated probability text need not be reassembled", {
  f <- .trim_pvalue_space
  environment(f) <- list2env(list("match" = function(x, ...) {
    if (length(x) == 1200L) stop("performed redundant work")
    base::"match"(x, ...)
  }), parent = environment(f))
  x <- rep(c("0.14", "0.02", "1"), 400L)
  expect_identical(f(x), x)
  y <- rep(c(" 0.14", "0.02", "1\t"), 400L)
  expect_identical(.trim_pvalue_space(y), x)
})

test_that("Wholly missing validated probabilities need no fixed decimal format", {
  f <- stat_pval
  environment(f) <- list2env(list("sprintf" = function(fmt, ...) {
    if (identical(fmt, "%%.%df")) stop("performed redundant work")
    base::"sprintf"(fmt, ...)
  }), parent = environment(f))
  x <- c(a = NA_real_, b = NaN)
  expect_identical(f(x, mode = "stars"), c(a = NA_character_, b = NA_character_))
  expect_error(f(x, mode = "stars", map_signif = c(mark = Inf)), "map_signif")
})

test_that("Subnormal probability display reuses coefficient widths", {
  f <- .format_tiny_pvalues
  environment(f) <- list2env(list("nchar" = function(x, ...) {
    if (identical(substitute(x), quote(coefficient))) stop("performed redundant work")
    base::"nchar"(x, ...)
  }), parent = environment(f))
  values <- c("0", "1e-323", "9.997e-325", "4.94e-324", "0.001e-317")
  expect_identical(f(values, 324L), .format_tiny_pvalues(values, 324L))
})

test_that("Science-only mantissas are assembled without replacing every input field", {
  f <- .pvalue_decimal_parts
  environment(f) <- list2env(list("[<-" = function(x, ...) {
    if (is.character(x) && identical(names(x), c("a", "b", "c"))) stop("performed redundant work")
    base::"[<-"(x, ...)
  }), parent = environment(f))
  x <- c(a = "1.4e-03", b = "4.E-1", c = "0.4e+0")
  expect_identical(f(x), .pvalue_decimal_parts(x))
  expect_identical(names(f(x)$mantissa), names(x))
})

test_that("Complete Unicode exponent normalization uses the source vector directly", {
  text <- rep(c("1e−4", "3E–6", "5e—8"), 460L)
  f <- .normalize_pvalue_exponent
  environment(f) <- list2env(list("[" = function(x, ...) {
    if (identical(substitute(x), quote(text)) && length(x) == 1380L) stop("performed redundant work")
    base::"["(x, ...)
  }), parent = environment(f))
  expect_identical(f(text), rep(c("1e-4", "3E-6", "5e-8"), 460L))
  mixed <- c(text[1:6], "7e-4", NA_character_)
  expect_identical(f(mixed), .normalize_pvalue_exponent(mixed))
})

test_that("Subnormal display reuses coefficient widths through rounding and carry", {
  x <- c("5e-324", "1.2455e-322", "9.999e-322", "8e-330", "5.99e-324")
  f <- .format_tiny_pvalues
  environment(f) <- list2env(list("nchar" = function(x, ...) {
    if (identical(substitute(x), quote(head))) stop("performed redundant work")
    base::"nchar"(x, ...)
  }), parent = environment(f))
  expect_identical(f(x, 324L), .format_tiny_pvalues(x, 324L))
  expect_identical(f(rep(x, 30L), 325L), .format_tiny_pvalues(rep(x, 30L), 325L))
})

test_that("Classify a single significance cutoff from probability bounds", {
  f <- stat_pval
  environment(f) <- list2env(list("findInterval" = function(x, ...) {
    if (length(x) == 2L) stop("performed redundant work")
    base::"findInterval"(x, ...)
  }), parent = environment(f))
  p <- seq(0.011, 0.05, length.out = 1500L)
  map <- c("*" = 0.05)
  expect_identical(f(p, map_signif = map), paste0(sprintf("%.3f", p), "*"))
  p[2L] <- 0.3
  expect_identical(f(p, map_signif = map), stat_pval(p, map_signif = map))
})

test_that("Avoid recounting zero ties at underflowed probability steps", {
  f <- stat_pval
  environment(f) <- list2env(list("which" = function(x, ...) {
    if (identical(substitute(x), quote(magnitude == step))) stop("performed redundant work")
    base::"which"(x, ...)
  }), parent = environment(f))
  tokens <- c("0", "2e-325", "0.5", "1")
  expect_identical(f(tokens, digits = 325L, mode = "pvalue"),
                   stat_pval(tokens, digits = 325L, mode = "pvalue"))
})

test_that("Reuse interior decimal validation when selecting probability rows", {
  f <- stat_pval
  environment(f) <- list2env(list("anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(x_num))) stop("performed redundant work")
    base::"anyNA"(x, ...)
  }), parent = environment(f))
  x <- c("0.123", "0.023", "0.005")
  expect_identical(f(x), c("0.123", "0.023*", "0.005**"))
})

test_that("Skip strict bound checks for plain decimal probability endpoints", {
  f <- stat_pval
  environment(f) <- list2env(list("startsWith" = function(x, ...) {
    if (identical(substitute(x), quote(text[edge]))) stop("performed redundant work")
    base::"startsWith"(x, ...)
  }), parent = environment(f))
  x <- c("0", "1", "1e-500", NA_character_)
  expect_identical(f(x, mode = "pvalue"), c("<0.001", "1.000", "<0.001", NA))
  expect_error(f("1.00000000000000001"), "finite P-values")
})

test_that("Build subnormal labels directly when every coefficient is visible", {
  f <- .format_tiny_pvalues
  environment(f) <- list2env(list("rep.int" = function(x, ...) {
    if (identical(substitute(x), quote(bound))) stop("performed redundant work")
    base::"rep.int"(x, ...)
  }), parent = environment(f))
  x <- rep(c("1e-323", "2e-323", "9.9e-323"), 50L)
  expect_identical(f(x, 324L), .format_tiny_pvalues(x, 324L))
})

test_that("Avoid copying parsed probabilities when no decimal one needs correction", {
  f <- stat_pval
  environment(f) <- list2env(list("[<-" = function(x, i, value) {
    if (is.double(x) && length(x) == 540L && !length(i)) stop("performed redundant work")
    base::"[<-"(x, i, value = value)
  }), parent = environment(f))
  x <- rep(c("0", "1e-400", "0.01"), 180L)
  expect_identical(f(x, mode = "pvalue"), rep(c("<0.001", "<0.001", "0.010"), 180L))
})

test_that("Expand distinct P value text runs in encounter order", {
  f <- stat_pval
  environment(f) <- list2env(list("match" = function(x, ...) {
    if (identical(substitute(x), quote(heads))) stop("performed redundant work")
    base::"match"(x, ...)
  }), parent = environment(f))
  skip_if_not("vec_run_sizes" %in% getNamespaceExports("vctrs"))
  labels <- c("0.15", "<0.01", "1e-4", NA_character_)
  x <- rep(labels, each = 330L)
  expect_identical(f(x), rep(stat_pval(labels), each = 330L))
})

test_that("Validate P label encodings without combining two row masks", {
  f <- stat_pval
  environment(f) <- list2env(list("|" = function(e1, e2) {
    if (identical(substitute(e1), quote(!validEnc(x)))) stop("performed redundant work")
    base::"|"(e1, e2)
  }), parent = environment(f))
  x <- sprintf("%.6f", (1:600) / 600)
  expect_identical(f(x), stat_pval(x))
  bad <- rawToChar(as.raw(255))
  Encoding(bad) <- "bytes"
  expect_error(f(bad), "numeric strings")
})

test_that("Strip operators directly from complete bounded P columns", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(normalized)) && identical(substitute(i), quote(bound_at)) && length(x) == length(i)) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  x <- sprintf("< %.8f", 1:1200 / 1200)
  expect_identical(f(x), x)
  expect_error(f(c("<0.01", ">1")), "strict bound")
})

test_that("Skip missing symbol lookup when every probability has a numeric bound", {
  f <- stat_pval
  environment(f) <- list2env(list("%in%" = function(x, ...) {
    if (identical(substitute(x), quote(values))) stop("performed redundant work")
    base::"%in%"(x, ...)
  }), parent = environment(f))
  x <- sprintf("<=%.6f", (1:1300) / 1300)
  expect_identical(f(x), x)
  expect_identical(stat_pval(c("NaN", "<0.2", "NA")), c(NA, "<0.2", NA))
})

test_that("Compare a complete set of decimal cutoff ties without a row copy", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(endpoints)) && identical(substitute(i), quote(rows))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  x <- rep(c("0.05", "0.050000000000000001", "5e-2"), 80L)
  expect_identical(f(x), rep(c("0.050*", "0.050.", "0.050*"), 80L))
})

test_that("Use complete decimal mantissas to count fractional places at star cutoffs", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(mantissa)) && identical(substitute(i), quote(dotted)) && length(i) == length(x)) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  x <- rep(c("0.05", "0.050000000000000001", "0.05000"), 80L)
  expect_identical(f(x), rep(c("0.050*", "0.050.", "0.050*"), 80L))
})

test_that("Compare equal-power P coefficients without gathering every digit string", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(input$digits)) && identical(substitute(i), quote(equal_power)) && length(i) == length(x)) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  x <- rep(c("0.05", "0.050000000000000001", "5e-2"), 80L)
  expect_identical(f(x), rep(c("0.050*", "0.050.", "0.050*"), 80L))
})

test_that("Leave exact star cutoff ties untouched when no spelling exceeds the threshold", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(above)) && identical(substitute(i), quote(lookup))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  x <- rep(c(".050", "0.05", "5e-2"), 90L)
  expect_identical(f(x), rep.int("0.050*", length(x)))
  expect_identical(stat_pval("0.050000000000000001"), "0.050.")
})

test_that("Keep full precision fields together for visible subnormal P labels", {
  f <- .format_tiny_pvalues
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(power)) && identical(substitute(i), quote(rows))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  x <- sprintf("%d.125e-320", 1:160)
  expect_identical(f(x, 324L), .format_tiny_pvalues(x, 324L))
})

test_that("Index rounded tiny P coefficients once for the retained and discarded digits", {
  f <- .format_tiny_pvalues
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(coefficient)) && identical(substitute(i), quote(cut)) && { reads <<- reads + 1L; reads > 1L }) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  reads <- 0L
  x <- c("9.99995e-320", "1.125e-321", "2.51e-324", "0")
  expect_identical(f(x, 324L), .format_tiny_pvalues(x, 324L))
})

test_that("Propagate subnormal P carries only when digits overflow", {
  f <- .format_tiny_pvalues
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(increment)) && identical(substitute(i), quote(carry)) && !any(i)) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  x <- rep(c("2.51e-324", "3.5e-324"), 70L)
  expect_identical(f(x, 324L), .format_tiny_pvalues(x, 324L))
})

test_that("Reuse entire endpoint spellings for binary zero and one checks", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(values)) && identical(substitute(i), quote(edge))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  x <- c("0", "1", "1e-342", "1.0")
  expect_identical(f(x, mode = "pvalue"), c("<0.001", "1.000", "<0.001", "1.000"))
})

test_that("Short circuit negative probability checks before combining endpoint flags", {
  f <- stat_pval
  environment(f) <- list2env(list("|" = function(e1, e2) {
    if (identical(substitute(e1), quote(negative))) stop("performed redundant work")
    base::"|"(e1, e2)
  }), parent = environment(f))
  expect_identical(f(c("1", "-0"), mode = "pvalue"), c("1.000", "<0.001"))
  expect_error(f("-1e-450", mode = "pvalue"), "between 0 and 1")
  expect_error(f("1.000000000000000000001", mode = "pvalue"), "between 0 and 1")
})

test_that("Read zero signs directly for plain all-zero columns", {
  f <- stat_pval
  environment(f) <- list2env(list("which" = function(x, ...) {
    if (identical(substitute(x), quote(x_num == 0))) stop("performed redundant work")
    base::"which"(x, ...)
  }), parent = environment(f))
  x <- rep(c(-0, 0), 1200L)
  expect_identical(f(x, mode = "plain"), rep(c("-0.00", "0.00"), 1200L))
  expect_identical(f(rep(-0, 1200L), mode = "plain"), rep("-0.00", 1200L))
})

test_that("Skip decimal width rendering for validated positive probabilities", {
  f <- stat_pval
  environment(f) <- list2env(list("trunc" = function(x, ...) {
    if (identical(substitute(x), quote(format_x[is.finite(format_x)]))) stop("performed redundant work")
    base::"trunc"(x, ...)
  }), parent = environment(f))
  x <- c(.125, 1)
  expect_identical(f(x, mode = "pvalue", digits = 8190L), sprintf("%.8190f", x))
})

test_that("Use the computed probability step in the rounding tolerance", {
  f <- stat_pval
  environment(f) <- list2env(list("^" = function(e1, e2) {
    if (identical(substitute(e2), quote(-d)) && exists("step", parent.frame(), inherits = FALSE)) stop("performed redundant work")
    base::"^"(e1, e2)
  }), parent = environment(f))
  x <- c(.0006, .001, .0234, 1)
  expect_identical(f(x, mode = "pvalue"), c("<0.001", "0.001", "0.023", "1.000"))
})

test_that("Exclude exact positive numeric step minima from censoring scans", {
  f <- stat_pval
  environment(f) <- list2env(list("which" = function(x, ...) {
    if (identical(substitute(x), quote(magnitude < step))) stop("performed redundant work")
    base::"which"(x, ...)
  }), parent = environment(f))
  x <- c(.001, .02, .4)
  expect_identical(f(x, mode = "pvalue"), c("0.001", "0.020", "0.400"))
})

test_that("Skip subnormal label lookup above the normal double boundary", {
  f <- stat_pval
  environment(f) <- list2env(list("which" = function(x, ...) {
    if (identical(substitute(x), quote(format_x <= .Machine$double.xmin))) stop("performed redundant work")
    base::"which"(x, ...)
  }), parent = environment(f))
  x <- c("0.5", "0.25")
  expect_identical(f(x, mode = "pvalue", digits = 310L), sprintf("%.310f", c(.5, .25)))
})

test_that("Normalize every selected Unicode exponent without indexing the selection twice", {
  f <- .normalize_pvalue_exponent
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(unicode)) && identical(substitute(i), quote(hit))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  x <- c("1e\u22123", "2e-3", "3E\u20135")
  expect_identical(f(x), c("1e-3", "2e-3", "3E-5"))
})

test_that("Skip regrouping cutoff indices when every probability is tied", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(index)) && !missing(i) && identical(substitute(i), quote(tied))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  x <- rep(c("0.05", "0.050000000000000001", "5e-2"), 80L)
  expect_identical(f(x), rep(c("0.050*", "0.050.", "0.050*"), 80L))
})

test_that("Compare significance digits directly at matching widths", {
  f <- stat_pval
  environment(f) <- list2env(list("pmax" = function(x, ...) {
    if (identical(substitute(x), quote(n_digits))) stop("performed redundant work")
    base::"pmax"(x, ...)
  }), parent = environment(f))
  x <- rep(c(".050", "0.05", "5e-2"), 70L)
  expect_identical(f(x), rep.int("0.050*", length(x)))
})

test_that("Advance complete decimal tie groups in their existing rows", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(rows)) && !missing(i) && identical(substitute(i), quote(above))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  x <- rep(c("0.050000000000000001", "5.0000000000000001e-2"), 60L)
  expect_identical(f(x), rep.int("0.050.", length(x)))
})

test_that("Reject observed logical annotation probabilities at their endpoints", {
  f <- stat_pval
  environment(f) <- list2env(list(".count_missing_values" = function(x, ...) {
    if (identical(substitute(x), quote(add_star_p))) stop("performed redundant work")
    .count_missing_values(x, ...)
  }), parent = environment(f))
  x <- rep.int("text", 1200L)
  expect_error(f(x, rep.int(TRUE, 1200L)), "must be numeric")
  expect_error(f(x, c(rep.int(NA, 1199L), FALSE)), "must be numeric")
})

test_that("Preserve plain character annotation values without coercion", {
  f <- stat_pval
  environment(f) <- list2env(list("as.character" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("performed redundant work")
    base::"as.character"(x, ...)
  }), parent = environment(f))
  x <- c("yes", "high", NA_character_, "low")
  expect_identical(f(x, c(0.001, 0.09, 0.4, 0.7)), c("yes***", "high.", NA_character_, "low"))
})

test_that("Check for adjacent P label repetitions before loading run helpers", {
  f <- stat_pval
  environment(f) <- list2env(list("getNamespaceExports" = function(x, ...) {
    if (identical(substitute(x), quote("vctrs"))) stop("performed redundant work")
    base::"getNamespaceExports"(x, ...)
  }), parent = environment(f))
  x <- rep(c("0.013", "0.9", "0.003"), 600L)
  expect_identical(f(x), stat_pval(x))
})

test_that("Use all original P labels for full endpoint validation", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(text)) && !missing(i) && identical(substitute(i), quote(edge))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  x <- c("<=0", ">=1", "<1", ">0")
  expect_identical(f(x), x)
  expect_error(f(c("<=1", ">1")), "strict bound")
})

test_that("Use endpoint positions directly for all unit probabilities", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(edge)) && !missing(i) && identical(substitute(i), quote(one))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  x <- c("1", "10e-1", "1.0", "0.04")
  expect_identical(f(x), stat_pval(x))
})

test_that("Test P value ordering before inspecting numeric run support", {
  f <- stat_pval
  environment(f) <- list2env(list("getNamespaceExports" = function(x, ...) {
    if (identical(substitute(x), quote("vctrs"))) stop("performed redundant work")
    base::"getNamespaceExports"(x, ...)
  }), parent = environment(f))
  x <- rep(c(.04, .2, .007), 700L)
  expect_identical(f(x), stat_pval(x))
})

test_that("Use cumulative endpoints for sorted numeric probability runs", {
  f <- stat_pval
  environment(f) <- list2env(list("-" = function(e1, e2) {
    if (identical(substitute(e1), quote(cumsum(sizes)))) stop("performed redundant work")
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  }), parent = environment(f))
  x <- rep(c(.001, .05, .07, .8), each = 350L)
  expect_identical(f(x), stat_pval(x))
  z <- rep(c(-0, 0), each = 600L)
  expect_identical(f(z, mode = "plain"), stat_pval(z, mode = "plain"))
})

test_that("Gather only the selected decimal step ties", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(values)) && !missing(i) && identical(substitute(i), quote(format_at))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  x <- c(NA, "0.001", "<0.003", "0.00099999999999999999", "0.25")
  expect_identical(f(x, mode = "pvalue"), stat_pval(x, mode = "pvalue"))
})

test_that("Avoid extending the hidden set at exact decimal steps", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(tied)) && !missing(i) && identical(substitute(i), quote(power < -d))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  x <- rep(c(".001", ".0010", "1e-3"), 80L)
  expect_identical(f(x), stat_pval(x))
})

test_that("Format entirely tiny probability columns from the original tokens", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(values)) && !missing(i) && identical(substitute(i), quote(tiny))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  x <- c("1e-316", "2e-315", "9e-320")
  expect_identical(f(x, mode = "pvalue", digits = 320L), stat_pval(x, mode = "pvalue", digits = 320L))
})

test_that("Skip format template creation for plain integer probabilities", {
  f <- stat_pval
  environment(f) <- list2env(list("sprintf" = function(x, ...) {
    if (identical(substitute(x), quote("%%.%df"))) stop("performed redundant work")
    base::"sprintf"(x, ...)
  }), parent = environment(f))
  x <- c(5L, -2L, 0L, NA_integer_)
  expect_identical(f(x, digits = 0L, mode = "plain"), as.character(x))
})

test_that("Retain known present positions for wholly bounded P text", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(present)) && !missing(i) && identical(substitute(i), quote(bound_rows))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  x <- c("<0.05", NA_character_, ">0.8")
  expect_identical(f(x), x)
})

test_that("Strip complete observed probability bounds from their existing fields", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(normalized)) && !missing(i) && identical(substitute(i), quote(bound_at))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  x <- c(a = "<0.05", b = NA_character_, c = ">0.8")
  expect_identical(f(x), x)
})

test_that("Exclude absent probability rows from missing token dictionary checks", {
  f <- stat_pval
  environment(f) <- list2env(list("%in%" = function(x, table) {
    if (identical(substitute(x), quote(values))) stop("performed redundant work")
    base::"%in%"(x, table)
  }), parent = environment(f))
  x <- c(NA_character_, "<0.001", NA_character_, ">=0.8")
  expect_identical(f(x), x)
})

test_that("Avoid constructing an empty P value formatting subset", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(x_num)) && !missing(i) && identical(substitute(i), quote(format_at)) && !length(i)) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  x <- c("<0.05", NA_character_, "<=0.8")
  expect_identical(f(x), x)
})

test_that("Share visible numeric positions across probability formatting and assignment", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(format_x)) && !missing(i) && identical(substitute(i), quote(-hidden))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  x <- c(seq(0.0001, 0.0005, length.out = 1200), seq(0.1, 0.3, length.out = 1200))
  expect_identical(f(x), stat_pval(x))
})

test_that("Check strict P endpoints only when a strict operator occurs", {
  f <- stat_pval
  environment(f) <- list2env(list("&" = function(e1, e2) {
    if (identical(substitute(e1), quote(strict))) stop("performed redundant work")
    base::"&"(e1, e2)
  }), parent = environment(f))
  x <- c("<=0", ">=1", "\u22641", "\u22650")
  expect_identical(f(x), x)
})

test_that("Keep exact P cutoff digits unpadded for already wide coefficients", {
  f <- stat_pval
  environment(f) <- list2env(list("strrep" = function(x, times) {
    if (identical(substitute(times), quote(width - n_digits))) stop("performed redundant work")
    base::"strrep"(x, times)
  }), parent = environment(f))
  x <- c("0.050000000000000001", "0.05")
  expect_identical(f(x), c("0.050.", "0.050*"))
})

test_that("Read a sole significance threshold without indexing the tie group", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(index)) && !missing(i) && identical(substitute(i), quote(rows[1L]))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  x <- c("0.05", "0.050000000000000001")
  expect_identical(f(x, map_signif = c("*" = 0.05)), c("0.050*", "0.050"))
})

test_that("Defer decimal exponent buffers until sparse assembly", {
  f <- .pvalue_decimal_parts
  environment(f) <- list2env(list("numeric" = function(x, ...) {
    if (identical(substitute(x), quote(n))) stop("performed redundant work")
    base::"numeric"(x, ...)
  }), parent = environment(f))
  x <- c("2e-30", "4.1E+2")
  expect_identical(f(x), list(mantissa = c("2", "4.1"), exponent = c(-30, 2)))
})

test_that("Use complete subnormal coefficients when every token needs rounding", {
  f <- .format_tiny_pvalues
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(coefficient)) && !missing(i) && identical(substitute(i), quote(cut))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  x <- c("2.51e-324", "3.59e-324", "7.01e-324")
  expect_identical(f(x, 324L), .format_tiny_pvalues(x, 324L))
})

test_that("Avoid selecting all half-step subnormal ties a second time", {
  f <- .format_tiny_pvalues
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(discarded)) && !missing(i) && identical(substitute(i), quote(ties))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  x <- c("2.50e-324", "3.5e-324", "8.51e-324")
  expect_identical(f(x, 324L), .format_tiny_pvalues(x, 324L))
})

test_that("Reuse retained subnormal positions at half steps", {
  f <- .format_tiny_pvalues
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(places)) && !missing(i) && identical(substitute(i), quote(tied)) && { reads <<- reads + 1L; reads > 1L }) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  reads <- 0L
  x <- c("2.50e-324", "3.5e-324", "8.1e-324")
  expect_identical(f(x, 324L), .format_tiny_pvalues(x, 324L))
})

test_that("Bypass ordinary subnormal rounding positions on full carry", {
  f <- .format_tiny_pvalues
  environment(f) <- list2env(list("which" = function(x, ...) {
    if (identical(substitute(x), quote(!carry))) stop("performed redundant work")
    base::"which"(x, ...)
  }), parent = environment(f))
  x <- c("9.75e-324", "9.99e-324")
  expect_identical(f(x, 324L), .format_tiny_pvalues(x, 324L))
})

test_that("Stop star annotation after map validation for empty inputs", {
  f <- stat_pval
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(map))) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  }), parent = environment(f))
  expect_identical(f(character(), numeric()), character())
})

test_that("Skip ordering a lone significance threshold", {
  f <- stat_pval
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(map))) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  }), parent = environment(f))
  x <- c(0.01, 0.6, NA_real_)
  expect_identical(f(x, map_signif = c("*" = 0.05)), c("0.010*", "0.600", NA))
})

test_that("Assign the strongest significance band directly from the upper bound", {
  f <- stat_pval
  environment(f) <- list2env(list("findInterval" = function(x, ...) {
    if (identical(substitute(x), quote(c(lower, upper)))) stop("redundant findInterval call")
    base::`findInterval`(x, ...)
  }), parent = environment(f))
  expect_identical(f(rep("A", 1500L), rep(0.001, 1500L)), rep("A***", 1500L))
})

test_that("Use a missing last probability to avoid a completeness scan", {
  f <- stat_pval
  environment(f) <- list2env(list("anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(pvals))) stop("redundant anyNA call")
    base::`anyNA`(x, ...)
  }), parent = environment(f))
  x <- rep("A", 1500L)
  p <- c(rep(0.04, 1499L), NA)
  expect_identical(f(x, p), c(rep("A*", 1499L), "A"))
})

test_that("Visit classed annotation cutoffs in descending order directly", {
  f <- stat_pval
  environment(f) <- list2env(list("rev" = function(x, ...) {
    if (identical(substitute(x), quote(seq_along(map)))) stop("redundant rev call")
    base::`rev`(x, ...)
  }), parent = environment(f))
  p <- structure(c(0.01, 0.2, NA), class = "probability")
  expect_identical(f(c("A", "B", "C"), p), c("A**", "B", "C"))
})

test_that("Skip duplicate detection for one decimal cutoff", {
  f <- stat_pval
  environment(f) <- list2env(list("anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(map))) stop("redundant anyDuplicated call")
    base::`anyDuplicated`(x, ...)
  }), parent = environment(f))
  expect_identical(f(c("0.05", "0.2"), map_signif = c("*" = 0.05)), c("0.050*", "0.200"))
})

test_that("Compare decimal probabilities against a sole cutoff by recycling", {
  f <- stat_pval
  environment(f) <- list2env(list("unname" = function(x, ...) {
    if (identical(substitute(x), quote(map[index]))) stop("redundant unname call")
    base::`unname`(x, ...)
  }), parent = environment(f))
  x <- c(".05", ".050000000000000001", ".2")
  expect_identical(f(x, map_signif = c("*" = 0.05)), c("0.050*", "0.050", "0.200"))
})

test_that("Skip splitting a single decimal tie into groups", {
  f <- stat_pval
  environment(f) <- list2env(list("split" = function(x, ...) {
    if (identical(substitute(x), quote(tied))) stop("redundant split call")
    base::`split`(x, ...)
  }), parent = environment(f))
  expect_identical(f(c(".05", ".321")), c("0.050*", "0.321"))
})

test_that("Resolve short decimal cutoffs before formatting longer candidates", {
  f <- stat_pval
  environment(f) <- list2env(list("sprintf" = function(x, ...) {
    if (identical(substitute(x), quote("%.*g"))) stop("redundant sprintf call")
    base::`sprintf`(x, ...)
  }), parent = environment(f))
  x <- c("0.05", "0.050000000000000001", "5e-2")
  expect_identical(f(x), c("0.050*", "0.050.", "0.050*"))
})

test_that("Set zero powers directly when decoding star cutoff ties", {
  f <- stat_pval
  environment(f) <- list2env(list("ifelse" = function(x, ...) {
    if (identical(substitute(x), quote(coefficient == ""))) stop("redundant ifelse call")
    base::`ifelse`(x, ...)
  }), parent = environment(f))
  x <- c("0", "1e-500", "0.05", "0.050000000000000001")
  expect_identical(f(x, map_signif = c("z" = 0, "*" = 0.05)),
                   c("<0.001z", "<0.001*", "0.050*", "0.050"))
})

test_that("Avoid parallel maxima for one-digit significance cutoffs", {
  f <- stat_pval
  environment(f) <- list2env(list("pmax" = function(x, ...) {
    if (identical(substitute(x), quote(n_digits))) stop("redundant pmax call")
    base::`pmax`(x, ...)
  }), parent = environment(f))
  x <- c("0.05", "0.050000000000000001", "5e-2")
  expect_identical(f(x), c("0.050*", "0.050.", "0.050*"))
})

test_that("Advance a lone decimal tie without filtering its row", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(rows)) && !missing(i) && identical(substitute(i), quote(above))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  expect_identical(f(c(".050000000000000001", ".12")), c("0.050.", "0.120"))
})

test_that("Reject observed central annotation probabilities before missing counts", {
  f <- stat_pval
  environment(f) <- list2env(list(".count_missing_values" = function(x, ...) {
    if (identical(substitute(x), quote(add_star_p))) stop("redundant .count_missing_values call")
    .count_missing_values(x, ...)
  }), parent = environment(f))
  p <- rep(NA, 2048L)
  p[[1024L]] <- TRUE
  expect_error(f(rep("A", 2048L), p), "must be numeric")
})

test_that("Read probability text run representatives at cumulative endpoints", {
  f <- stat_pval
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(cumsum(sizes)))) stop("redundant - call")
    base::`-`(x, ...)
  }), parent = environment(f))
  x <- rep(c(".01", "0.030", "0.01", NA), each = 600L)
  expect_identical(f(x), rep(c("0.010**", "0.030*", "0.010**", NA), each = 600L))
})

test_that("Use a trailing absent P label before scanning for missing text", {
  f <- stat_pval
  environment(f) <- list2env(list("anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(normalized))) stop("redundant anyNA call")
    base::`anyNA`(x, ...)
  }), parent = environment(f))
  expect_identical(f(c(".05", "<.01", NA)), c("0.050*", "<.01", NA))
})

test_that("Skip the missing label mask for complete decimal endpoints", {
  f <- stat_pval
  environment(f) <- list2env(list("is.na" = function(x, ...) {
    if (identical(substitute(x), quote(values))) stop("redundant is.na call")
    base::`is.na`(x, ...)
  }), parent = environment(f))
  expect_identical(f(c("0", "1", ".8")), c("<0.001***", "1.000", "0.800"))
})

test_that("Reuse complete comparison results for equal decimal powers", {
  f <- stat_pval
  environment(f) <- list2env(list("[<-" = function(x, i, ...) {
    if (identical(substitute(i), quote(equal_power))) stop("redundant [<- call")
    base::`[<-`(x, i, ...)
  }), parent = environment(f))
  x <- c("0.05", "0.050000000000000001", "5e-2")
  expect_identical(f(x), c("0.050*", "0.050.", "0.050*"))
})

test_that("Rule out ordered numeric runs at matching nonconstant endpoints", {
  f <- stat_pval
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(if (decreasing) -x_num else x_num))) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  }), parent = environment(f))
  x <- rep(c(.2, .05, .2), 600L)
  expect_identical(f(x), rep(c("0.200", "0.050*", "0.200"), 600L))
})

test_that("Use a missing final probability before scanning numeric rows", {
  f <- stat_pval
  environment(f) <- list2env(list("anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(x_num))) stop("redundant anyNA call")
    base::`anyNA`(x, ...)
  }), parent = environment(f))
  x <- c(a = .01, b = NaN)
  expect_identical(f(x), c(a = "0.010**", b = NA))
})

test_that("Select a contiguous probability range after leading bounds", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(seq_along(x_num))) && !missing(i) && identical(substitute(i), quote(-bound_at))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  expect_identical(f(c("<.004", ">= .2", ".25", ".01")), c("<.004", ">= .2", "0.250", "0.010**"))
})

test_that("Reuse validated probabilities for high precision width checks", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(format_x)) && !missing(i) && identical(substitute(i), quote(is.finite(format_x)))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  out <- f(c(0, 1), digits = 8190L, mode = "pvalue")
  expect_identical(nchar(out), c(8193L, 8192L))
})

test_that("Skip empty zero-label matching on classed probabilities", {
  f <- stat_pval
  environment(f) <- list2env(list("grepl" = function(x, y, ...) {
    if (identical(substitute(y), quote(out[maybe_zero]))) stop("redundant grepl call")
    base::grepl(x, y, ...)
  }), parent = environment(f))
  expect_identical(f(I(c(.01, .2))), c("0.010**", "0.200"))
})

test_that("Read decimal step ties directly from complete token vectors", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(values)) && !missing(i) && identical(substitute(i), quote(if (selective) format_at[tied] else tied))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  x <- c(".001", "1e-3", "0.00099999999999999999")
  expect_identical(f(x, mode = "pvalue"), c("0.001", "0.001", "<0.001"))
})

test_that("Keep decimal censoring positions when the numeric pass found none", {
  f <- stat_pval
  environment(f) <- list2env(list("c" = function(x, ...) {
    if (identical(substitute(x), quote(below))) stop("redundant c call")
    base::`c`(x, ...)
  }), parent = environment(f))
  x <- c("0.00099999999999999999", ".001", ".1")
  expect_identical(f(x, mode = "pvalue"), c("<0.001", "0.001", "0.100"))
})

test_that("Retain all visible positions for selective tiny probabilities", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(format_at)) && !missing(i) && identical(substitute(i), quote(tiny))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  x <- c("1e-318", NA, "<.01", "2e-317")
  expect_identical(f(x, digits = 320L, mode = "pvalue"), stat_pval(x, digits = 320L, mode = "pvalue"))
})

test_that("Return complete tiny probability labels without scattering them", {
  f <- stat_pval
  environment(f) <- list2env(list("[<-" = function(x, i, ...) {
    if (identical(substitute(i), quote(tiny))) stop("redundant [<- call")
    base::`[<-`(x, i, ...)
  }), parent = environment(f))
  x <- c(a = "1e-315", b = "3e-321")
  expect_identical(f(x, digits = 321L, mode = "pvalue"), stat_pval(x, digits = 321L, mode = "pvalue"))
})

test_that("Validate a singleton significance map without reducing its range", {
  f <- .validate_signif_map
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(map))) stop("redundant min call")
    base::`min`(x, ...)
  }), parent = environment(f))
  expect_null(f(c("*" = 1)))
  expect_error(f(c("*" = NA_real_)), "map_signif")
  expect_error(f(c("*" = -1)), "map_signif")
})

test_that("Return empty tiny P labels before parsing coefficients", {
  f <- .format_tiny_pvalues
  environment(f) <- list2env(list(".pvalue_decimal_parts" = function(x, ...) {
    if (identical(substitute(x), quote(text))) stop("redundant .pvalue_decimal_parts call")
    .pvalue_decimal_parts(x, ...)
  }), parent = environment(f))
  expect_identical(f(character(), 325L), character())
})

test_that("Build all retained subnormal digits directly on complete cuts", {
  f <- .format_tiny_pvalues
  environment(f) <- list2env(list("[<-" = function(x, i, ...) {
    if (identical(substitute(i), quote(cut))) stop("redundant [<- call")
    base::`[<-`(x, i, ...)
  }), parent = environment(f))
  x <- c("2.51e-324", "3.59e-324", "7.01e-324")
  expect_identical(f(x, 324L), .format_tiny_pvalues(x, 324L))
})

test_that("Use rounding positions directly when every tiny coefficient is cut", {
  f <- .format_tiny_pvalues
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(cut)) && !missing(i) && identical(substitute(i), quote(which(next_digit > "5")))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  x <- c("2.61e-324", "3.49e-324", "7.88e-324")
  expect_identical(f(x, 324L), .format_tiny_pvalues(x, 324L))
})

test_that("Reuse retained widths for a complete set of half-step ties", {
  f <- .format_tiny_pvalues
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(places)) && !missing(i) && identical(substitute(i), quote(tied))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  x <- c("2.50e-324", "3.5e-324", "8.51e-324", "1e-324")
  expect_identical(f(x, 324L), .format_tiny_pvalues(x, 324L))
})

test_that("Compare complete retained digits directly for half steps", {
  f <- .format_tiny_pvalues
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(head)) && !missing(i) && identical(substitute(i), quote(tied))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  x <- c("2.50e-324", "3.5e-324", "8.51e-324")
  expect_identical(f(x, 324L), .format_tiny_pvalues(x, 324L))
})

test_that("Skip tail searches for half steps with odd retained digits", {
  f <- .format_tiny_pvalues
  environment(f) <- list2env(list("grepl" = function(x, ...) {
    if (identical(substitute(x), quote("[1-9]"))) stop("redundant grepl call")
    base::`grepl`(x, ...)
  }), parent = environment(f))
  x <- c("3.5e-324", "7.500e-324", "1.501e-324", "8.1e-324")
  expect_identical(f(x, 324L), .format_tiny_pvalues(x, 324L))
})

test_that("Reuse coefficient order for complete non-tied rounding increments", {
  f <- .format_tiny_pvalues
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(head)) && !missing(i) && identical(substitute(i), quote(increment))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  x <- c("1.99e-324", "3.85e-324", "9.9e-324")
  expect_identical(f(x, 324L), .format_tiny_pvalues(x, 324L))
})

test_that("Use all increment positions directly for full decimal carries", {
  f <- .format_tiny_pvalues
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(increment)) && !missing(i) && identical(substitute(i), quote(carry))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  x <- c("9.75e-324", "9.99e-324", "3.3e-324")
  expect_identical(f(x, 324L), .format_tiny_pvalues(x, 324L))
})

test_that("Share subnormal carry widths across prefix and size updates", {
  f <- .format_tiny_pvalues
  scans <- 0L
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(places)) && identical(substitute(i), quote(moved))) {
      scans <<- scans + 1L
      if (scans > 1L) stop("redundant carry width selection")
    }
    base::`[`(x, i, ...)
  }), parent = environment(f))
  x <- c("9.75e-324", "3.99e-324", "1.3e-324")
  expect_identical(f(x, 324L), .format_tiny_pvalues(x, 324L))
})

test_that("Retain ordinary increment positions when no subnormal digit carries", {
  f <- .format_tiny_pvalues
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(prefix)) && !missing(i) && identical(substitute(i), quote(at))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  x <- c("2.88e-324", "3.55e-324", "6.1e-324")
  expect_identical(f(x, 324L), .format_tiny_pvalues(x, 324L))
})

test_that("Advance all rounded cutoff indices without a full gather and scatter", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(index)) && !missing(i) && identical(substitute(i), quote(advance))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  x <- c(".050000000000000001", "5.0000000000000001e-2")
  expect_identical(f(x), c("0.050.", "0.050."))
})

test_that("Reuse unchanged annotation text above every significance cutoff", {
  f <- stat_pval
  environment(f) <- list2env(list("paste0" = function(x, ...) {
    if (length(x) >= 1024L) stop("unnecessary paste0 work")
    base::`paste0`(x, ...)
  }), parent = environment(f))
  x <- setNames(rep(c("one", NA, "two"), 400L), seq_len(1200L))
  expect_identical(f(x, add_star_p = rep(.8, length(x))), x)
})

test_that("Compose a common probability annotation just once", {
  f <- stat_pval
  environment(f) <- list2env(list("paste0" = function(x, ...) {
    if (length(x) >= 1024L) stop("unnecessary paste0 work")
    base::`paste0`(x, ...)
  }), parent = environment(f))
  x <- rep("risk", 1200L)
  expect_identical(f(x, add_star_p = rep(.007, length(x))), rep("risk**", length(x)))
})

test_that("Append markers only to affected rows in sparse annotation columns", {
  f <- stat_pval
  environment(f) <- list2env(list("paste0" = function(x, ...) {
    if (length(x) >= 1024L) stop("unnecessary paste0 work")
    base::`paste0`(x, ...)
  }), parent = environment(f))
  x <- paste0("row", seq_len(1200L))
  x[27L] <- NA_character_
  p <- rep(.9, length(x))
  p[c(2L, 27L, 33L, 45L)] <- c(.007, .001, NA, .04)
  expected <- x
  expected[c(2L, 45L)] <- c("row2**", "row45*")
  expect_identical(f(x, add_star_p = p), expected)
})

test_that("Format a shared censored probability with its star label once", {
  f <- stat_pval
  environment(f) <- list2env(list("paste0" = function(x, ...) {
    if (length(x) >= 1024L) stop("unnecessary paste0 work")
    base::`paste0`(x, ...)
  }), parent = environment(f))
  p <- seq_len(2048L) / 1e7
  expect_identical(f(p), rep("<0.001***", length(p)))
})

test_that("Skip numeric grouping for complete columns below the displayed P bound", {
  f <- stat_pval
  environment(f) <- list2env(list("unique" = function(x, ...) {
    if (is.numeric(x) && length(x) == 1024L) stop("unnecessary unique work")
    base::`unique`(x, ...)
  }), parent = environment(f))
  p <- setNames(seq_len(2048L) / 1e7, seq_len(2048L))
  expect_identical(f(p, mode = "pvalue"), setNames(rep("<0.001", length(p)), names(p)))
})

test_that("Use a single decimal suffix for whole numbers in plain mode", {
  f <- stat_pval
  environment(f) <- list2env(list("sprintf" = function(x, ...) {
    if (...length() && length(..1) >= 1024L) stop("unnecessary sprintf work")
    base::`sprintf`(x, ...)
  }), parent = environment(f))
  x <- -1200L:1200L
  x[[2L]] <- NA_integer_
  expected <- sprintf("%.4f", x)
  expected[[2L]] <- NA_character_
  expect_identical(f(x, mode = "plain", digits = 4L), expected)
})

test_that("Avoid joining empty significance labels to most formatted probabilities", {
  f <- stat_pval
  environment(f) <- list2env(list("paste0" = function(x, ...) {
    if (length(x) >= 1024L) stop("unnecessary paste0 work")
    base::`paste0`(x, ...)
  }), parent = environment(f))
  p <- (seq_len(2000L) + 200) / 2400
  p[c(4L, 7L)] <- c(.003, .01)
  expected <- sprintf("%.3f", p)
  expected[1:40] <- paste0(expected[1:40], ".")
  expected[c(4L, 7L)] <- c("0.003**", "0.010**")
  expect_identical(f(p), expected)
})

test_that("Bypass decimal formatting when every observed probability is a bound", {
  f <- stat_pval
  environment(f) <- list2env(list("sprintf" = function(x, ...) {
    if (identical(x, "%%.%df")) stop("unnecessary sprintf work")
    base::`sprintf`(x, ...)
  }), parent = environment(f))
  x <- c(first = "<0.02", second = NA, third = "  >=0.8 ")
  expect_identical(f(x), c(first = "<0.02", second = NA, third = ">=0.8"))
  expect_error(f(x, map_signif = .5), "map_signif")
})

test_that("Read simple one-character probability bounds without regex replacement", {
  f <- stat_pval
  environment(f) <- list2env(list("sub" = function(x, ...) {
    if (length(..2) >= 1024L && startsWith(x, "^(?:[<>]")) stop("unnecessary sub work")
    base::`sub`(x, ...)
  }), parent = environment(f))
  x <- paste0(rep(c("<", ">"), 600L), sprintf("%.5f", seq_len(1200L) / 1201))
  expect_identical(f(x), x)
  expect_error(f(c(x, ">1")), "strict bound")
})

test_that("Strip uniform inclusive bounds at a fixed offset", {
  f <- stat_pval
  environment(f) <- list2env(list("sub" = function(x, ...) {
    if (length(..2) >= 1024L && startsWith(x, "^(?:[<>]")) stop("unnecessary sub work")
    base::`sub`(x, ...)
  }), parent = environment(f))
  x <- sprintf("<=%.6f", seq_len(1400L) / 1400)
  expect_identical(f(x), x)
  expect_error(f(c(x, ">=1.1")), "finite")
})

test_that("Select the unbounded prefix directly for trailing probability limits", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, ...) {
    if (identical(substitute(x), quote(seq_along(x_num)))) stop("unnecessary [ work")
    base::`[`(x, ...)
  }), parent = environment(f))
  x <- c("0.2", "0.005", "<0.3", ">=0.1", ">0.04")
  expect_identical(f(x), c("0.200", "0.005**", "<0.3", ">=0.1", ">0.04"))
})

test_that("Read the visible suffix directly after leading censored P values", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, ...) {
    if (identical(substitute(x), quote(seq_along(format_x)))) stop("unnecessary [ work")
    base::`[`(x, ...)
  }), parent = environment(f))
  p <- seq_len(2000L) / 1e6
  expected <- sprintf("%.3f", p)
  expected[1:999] <- "<0.001"
  expect_identical(f(p, mode = "pvalue"), expected)
})

test_that("Use the visible prefix for descending probabilities below the display step", {
  f <- stat_pval
  environment(f) <- list2env(list("[" = function(x, ...) {
    if (identical(substitute(x), quote(seq_along(format_x)))) stop("unnecessary [ work")
    base::`[`(x, ...)
  }), parent = environment(f))
  p <- rev(seq_len(2000L)) / 1e6
  expected <- sprintf("%.3f", p)
  expected[1002:2000] <- "<0.001"
  expect_identical(f(p, mode = "pvalue"), expected)
})

test_that("Preserve distinct subnormal P labels when their numeric values all underflow", {
  f <- stat_pval
  x <- sprintf("%de-332", seq_len(1500L))
  expected <- paste0("0.", strrep("0", 328L), sprintf("%04d", seq_len(1500L)), "***")
  expect_identical(f(x, digits = 332L), expected)
  expect_identical(f(x, digits = 332L, mode = "pvalue"), sub("[*]+$", "", expected))
})

test_that("Limit ordinary decimal rendering to the normal rows of mixed tiny P columns", {
  f <- stat_pval
  environment(f) <- list2env(list("sprintf" = function(x, ...) {
    if (identical(x, "%.311f") && any(..1 <= .Machine$double.xmin)) stop("unnecessary sprintf work")
    base::`sprintf`(x, ...)
  }), parent = environment(f))
  x <- c("1e-311", "0.5", NA, "0.25", "<0.001", "3e-311")
  out <- f(x, mode = "pvalue", digits = 311L)
  expect_identical(out, c(paste0("0.", strrep("0", 310L), "1"), sprintf("%.311f", .5),
                          NA, sprintf("%.311f", .25), "<0.001", paste0("0.", strrep("0", 310L), "3")))
})

test_that("Use plain integer mantissas directly for tiny scientific probabilities", {
  f <- .format_tiny_pvalues
  environment(f) <- list2env(list("gsub" = function(x, ...) {
    if (identical(x, "[.+-]")) stop("unnecessary gsub work")
    base::`gsub`(x, ...)
  }), parent = environment(f))
  x <- sprintf("%de-320", 1:1200)
  out <- f(x, 320L)
  expect_identical(out, .format_tiny_pvalues(x, 320L))
  expect_identical(substr(out, 319L, 322L), sprintf("%04d", 1:1200))
})

test_that("Omit redundant trailing zero padding on exact subnormal labels", {
  f <- .format_tiny_pvalues
  environment(f) <- list2env(list("pmax" = function(x, ...) {
    if (length(x) > 1L) stop("unnecessary pmax work")
    base::`pmax`(x, ...)
  }), parent = environment(f))
  x <- c("12e-322", "5e-322", "402e-322")
  out <- f(x, 322L)
  expect_identical(out, .format_tiny_pvalues(x, 322L))
  expect_identical(substr(out, 322L, 324L), c("012", "005", "402"))
})

test_that("Share decimal padding across equal-width subnormal coefficients", {
  f <- .format_tiny_pvalues
  environment(f) <- list2env(list("strrep" = function(x, ...) {
    if (length(..1) > 1L && min(..1) == max(..1)) stop("unnecessary strrep work")
    base::`strrep`(x, ...)
  }), parent = environment(f))
  x <- sprintf("%de-324", 100:899)
  out <- f(x, 324L)
  expect_identical(out, .format_tiny_pvalues(x, 324L))
  expect_identical(substr(out, 324L, 326L), as.character(100:899))
})

test_that("Skip half-step comparisons when every discarded digit rounds upward", {
  f <- .format_tiny_pvalues
  environment(f) <- list2env(list("which" = function(x, ...) {
    if (identical(substitute(x), quote(next_digit == "5"))) stop("unnecessary which work")
    base::`which`(x, ...)
  }), parent = environment(f))
  x <- c("16e-322", "38e-322", "67e-322")
  out <- f(x, 321L)
  expect_identical(out, .format_tiny_pvalues(x, 321L))
  expect_identical(substr(out, 323L, 323L), c("2", "4", "7"))
})

test_that("Assemble a complete run of subnormal carries without indexed replacement", {
  f <- .format_tiny_pvalues
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(places)) && identical(substitute(i), quote(moved))) stop("unnecessary [ work")
    base::`[`(x, i, ...)
  }), parent = environment(f))
  x <- c("9.7e-323", "9.9e-323", "9.8e-323")
  out <- f(x, 323L)
  expect_identical(out, .format_tiny_pvalues(x, 323L))
  expect_identical(substr(out, 324L, 325L), rep("10", 3L))
})

test_that("Build all incremented decimal coefficients without copying their destinations", {
  f <- .format_tiny_pvalues
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(places)) && identical(substitute(i), quote(target))) stop("unnecessary [ work")
    base::`[`(x, i, ...)
  }), parent = environment(f))
  x <- c("1.7e-320", "3.9e-320", "6.8e-320")
  out <- f(x, 320L)
  expect_identical(out, .format_tiny_pvalues(x, 320L))
  expect_identical(substr(out, 322L, 322L), c("2", "4", "7"))
})

test_that("Keep named probability annotations in their original character storage", {
  f <- stat_pval
  environment(f) <- list2env(list("as.character" = function(x, ...) {
    if (identical(substitute(x), quote(x)) && !is.null(names(x))) stop("unnecessary as.character work")
    base::`as.character`(x, ...)
  }), parent = environment(f))
  x <- c(a = "test", b = NA, c = "value")
  expect_identical(f(x, add_star_p = c(.01, .005, .08)), c(a = "test**", b = NA, c = "value."))
})

test_that("Join repeated annotation text once per distinct significance symbol", {
  f <- stat_pval
  environment(f) <- list2env(list("paste0" = function(x, ...) {
    if (length(x) >= 1024L) stop("unnecessary paste0 work")
    base::`paste0`(x, ...)
  }), parent = environment(f))
  x <- rep("term", 1600L)
  p <- rep(c(.001, .01, .02, .7), 400L)
  expected <- rep(c("term***", "term**", "term*", "term"), 400L)
  expect_identical(f(x, add_star_p = p), expected)
})

test_that("Avoid splitting complete decimal ties at a common probability cutoff", {
  f <- stat_pval
  environment(f) <- list2env(list("split" = function(x, ...) {
    if (length(x) >= 32L) stop("unnecessary split work")
    base::`split`(x, ...)
  }), parent = environment(f))
  x <- rep(c("0.05", "0.050000000000000001", "5.00e-2"), 32L)
  expect_identical(f(x), rep(c("0.050*", "0.050.", "0.050*"), 32L))
})

test_that("Skip endpoint masks for missing and strictly interior decimal probabilities", {
  f <- stat_pval
  environment(f) <- list2env(list("%in%" = function(x, ...) {
    if (identical(substitute(x), quote(x_num)) && identical(..1, c(0, 1))) stop("unnecessary %in% work")
    base::`%in%`(x, ...)
  }), parent = environment(f))
  x <- c("0.0002", NA_character_, "0.008", "NaN", "NA", "0.75")
  expect_identical(f(x), c("<0.001***", NA, "0.008**", NA, NA, "0.750"))
})

test_that("Reuse observed P text positions for decimal output with native missing labels", {
  f <- stat_pval
  environment(f) <- list2env(list("is.na" = function(x, ...) {
    if (identical(substitute(x), quote(x_num))) stop("unnecessary is.na work")
    base::`is.na`(x, ...)
  }), parent = environment(f))
  x <- c("0.25", NA, "0.016", NA, "0.01")
  expect_identical(f(x), c("0.250", NA, "0.016*", NA, "0.010**"))
})

test_that("Convert a shared exponent once for short scientific text vectors", {
  f <- .pvalue_decimal_parts
  environment(f) <- list2env(list("as.numeric" = function(x, ...) {
    if (length(x) > 1L) stop("unnecessary as.numeric work")
    base::`as.numeric`(x, ...)
  }), parent = environment(f))
  x <- setNames(paste0(10:60, "e-300"), 10:60)
  expect_identical(f(x), list(mantissa = setNames(as.character(10:60), 10:60),
                              exponent = rep(-300, length(x))))
})
