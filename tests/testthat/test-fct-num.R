test_that("numeric binning rejects unsupported integer64 storage", {
  skip_if_not_installed("bit64")
  x <- bit64::as.integer64(c(1, 5, 9, NA))
  expect_error(fct_num(x, breaks = 5), "x.*integer64")
  expect_error(fct_num(x, nbins = 3), "x.*integer64")
  expect_error(fct_num(c(1, 5, 9), breaks = bit64::as.integer64(5)),
               "breaks.*integer64")
  for (type in c("quantile", "equal")) {
    expect_identical(fct_num(1:12, nbins = bit64::as.integer64(3), type = type),
                     fct_num(1:12, nbins = 3, type = type))
  }
})

test_that("numeric binning rejects SPSS user-missing storage", {
  x <- structure(c(1, 2, 99, NA_real_),
                 class = c("haven_labelled_spss", "haven_labelled", "vctrs_vctr", "double"),
                 na_values = 99)
  expect_error(fct_num(x, breaks = 2), "zap_missing")
  expect_error(fct_num(x, nbins = 2), "zap_missing")
  expect_error(fct_num(x, nbins = 2, type = "equal"), "zap_missing")
  expect_error(fct_num(1:4, breaks = x[1]), "breaks.*haven_labelled_spss")
})

test_that("numeric binning rejects time-span classes before using numeric storage", {
  for (cls in c("Duration", "Period", "Interval")) {
    x <- structure(c(60, 120, 180), class = cls)
    expect_error(fct_num(x, breaks = 120), "x.*time-span")
    expect_error(fct_num(x, nbins = 2), "x.*time-span")
    expect_error(fct_num(x, nbins = 2, type = "equal"), "x.*time-span")
    expect_error(fct_num(c(60, 120, 180), breaks = structure(120, class = cls)),
                 "breaks.*time-span")
  }
})

test_that("numeric binning rejects dimensional data instead of flattening it", {
  for (x in list(matrix(1:4, nrow = 2), array(1:8, dim = c(2, 2, 2)),
                 array(1:4, dim = 4))) {
    expect_error(fct_num(x, breaks = 2), "x.*vector.*dimension")
    expect_error(fct_num(x, nbins = 2), "x.*vector.*dimension")
    expect_error(fct_num(x, nbins = 2, type = "equal"), "x.*vector.*dimension")
  }
})

test_that("bin counts reject time-span classes before integer conversion", {
  for (cls in c("Duration", "Period", "Interval")) {
    for (type in c("quantile", "equal")) {
      expect_error(fct_num(1:12, nbins = structure(3, class = cls), type = type),
                   "nbins.*time-span")
    }
  }
})

test_that("numeric binning retains right-closed boundaries and missing values", {
  x <- c(-Inf, 49, 50, 51, Inf, NA, NaN)
  expect_identical(fct_num(x, breaks = 50),
                   factor(c("below_50", "below_50", "below_50",
                            "above_50", "above_50", NA, NA),
                          levels = c("below_50", "above_50")))
  expect_identical(fct_num(c(44, 45, 54, 55, NA), breaks = c(44, 54),
                           labels = c("<45", "45-54", ">=55")),
                   factor(c("<45", "45-54", "45-54", ">=55", NA),
                          levels = c("<45", "45-54", ">=55")))
})

test_that("fixed cuts with an observed endpoint skip whole-input missing checks", {
  x <- c(-Inf, rep(c(NA_real_, 0, NaN, 2), length.out = 998L), Inf)
  fn <- fct_num
  env <- new.env(parent = environment(fn))
  reject_full_scan <- function(check) {
    force(check)
    function(values) {
      if (length(values) == length(x)) stop("scanned all observations for missing values")
      check(values)
    }
  }
  env$anyNA <- reject_full_scan(base::anyNA)
  env$is.na <- reject_full_scan(base::is.na)
  environment(fn) <- env

  for (values in list(x, replace(x, 1L, NA_real_), replace(x, length(x), NaN))) {
    expect_identical(fn(values, breaks = 0), fct_num(values, breaks = 0))
  }
})

test_that("fixed cut points must be finite distinct numeric values", {
  for (breaks in list(numeric(), NA_real_, c(NA_real_, 5), NaN, Inf, -Inf,
                     c(5, Inf), c(5, 5), c("2", "10"), TRUE, list(5),
                     1 + 1i, matrix(c(2, 5), nrow = 1))) {
    expect_no_warning(expect_error(fct_num(c(1, 5, 9), breaks = breaks),
                                   "breaks.*(numeric|finite|distinct|value)"))
  }
  expect_identical(fct_num(c(1, 5, 9), breaks = c(7, 3)),
                   factor(c("below_3", "3-7", "above_7"),
                          levels = c("below_3", "3-7", "above_7")))
})

test_that("automatic labels keep nearby cut points in separate groups", {
  for (breaks in list(1 + c(0, 1e-15, 2e-15, 3e-15),
                     -1 + c(0, 1e-15, 2e-15, 3e-15),
                     1e12 + c(0, 0.001, 0.002, 0.003))) {
    result <- fct_num(c(breaks, Inf, NA), breaks = breaks)
    expect_identical(as.integer(result), c(1:5, NA_integer_))
    expect_length(levels(result), 5L)
    expect_identical(anyDuplicated(levels(result)), 0L)
  }
  expect_identical(levels(fct_num(1:10, breaks = c(2.5, 7.5))),
                   c("below_2.5", "2.5-7.5", "above_7.5"))
})

test_that("many fixed cut points retain interval order and labels", {
  result <- fct_num(c(-Inf, 1, 500, 1000, Inf, NA), breaks = 1:1000)
  expect_identical(as.integer(result), c(1L, 1L, 500L, 1000L, 1001L, NA_integer_))
  expect_length(levels(result), 1001L)
  expect_identical(anyDuplicated(levels(result)), 0L)
  expect_identical(levels(result)[c(1, 2, 500, 1000, 1001)],
                   c("below_1", "1-2", "499-500", "999-1000", "above_1000"))
})

test_that("automatic bin counts are validated before integer conversion", {
  for (nbins in list(2.9, "3", factor("3", levels = c("2", "3")),
                    integer(), c(2, 3), NA_real_, NaN, Inf, -Inf, 1, 0, -2,
                    TRUE, list(3), 2 + 1i, matrix(3), .Machine$integer.max, 1e20)) {
    expect_no_warning(expect_error(fct_num(1:10, nbins = nbins),
                                   "nbins.*single finite integer"))
  }
  expect_identical(fct_num(1:6, nbins = 3),
                   factor(c("low", "low", "middle", "middle", "high", "high"),
                          levels = c("low", "middle", "high")))
  expect_identical(fct_num(1:6, nbins = 3), fct_num(1:6, nbins = 3L))
})

test_that("automatic binning reports constant data before constructing groups", {
  for (type in c("quantile", "equal")) {
    for (x in list(5, rep(5, 4), c(0, 0, NA, NaN), c(-3, NA, -3))) {
      expect_no_warning(expect_error(fct_num(x, nbins = 3, type = type),
                                     "constant.*x"))
    }
  }
  expect_identical(fct_num(rep(5, 3), breaks = 5),
                   factor(rep("below_5", 3), levels = c("below_5", "above_5")))
  expect_warning(result <- fct_num(c(1, 1, 1, 2), nbins = 4),
                 "reduced 4 bins to 2")
  expect_identical(result,
                   factor(c("low", "low", "low", "high"), levels = c("low", "high")))
})

test_that("equal-width binning diagnoses insufficient numeric precision", {
  for (x in list(c(1, 1 + .Machine$double.eps),
                 c(-1, -1 + .Machine$double.eps),
                 c(1e12, 1e12 + 0.0001220703125))) {
    expect_error(fct_num(x, nbins = 4, type = "equal"), "numeric precision")
    expect_error(fct_num(x, nbins = 4, type = "equal", labels = letters[1:4]),
                 "numeric precision")
    expect_identical(as.integer(fct_num(x, breaks = x[1])), 1:2)
  }
})

test_that("equal-width ranges retain endpoints and class-specific methods", {
  x <- c(-4, -2, 0, 2, 4, NA, NaN)
  expect_identical(as.integer(fct_num(x, nbins = 4, type = "equal")),
                   c(1L, 1L, 2L, 3L, 4L, NA_integer_, NA_integer_))
  methods <- get(".__S3MethodsTable__.", envir = asNamespace("base"))
  rlang::local_bindings(range.fct_num_test_range = function(..., na.rm = FALSE) {
    c(-10, 20)
  }, .env = methods)
  x <- structure(c(1, 5.25, 10, NA), class = "fct_num_test_range")
  expect_identical(as.integer(fct_num(x, nbins = 2, type = "equal")),
                   c(1L, 2L, 2L, NA_integer_))
  expect_identical(as.integer(fct_num(as.numeric(x), nbins = 2, type = "equal")),
                   c(1L, 1L, 2L, NA_integer_))
})

test_that("numeric binning retains missing-data and classed-vector behavior", {
  for (x in list(numeric(), NA_real_, c(NA_real_, NaN))) {
    expect_error(fct_num(x, breaks = 2), "all NA")
    expect_error(fct_num(x, nbins = 2), "all NA")
  }
  expected <- factor(c("low", "low", "middle", "middle", "high", "high", NA, NA),
                     levels = c("low", "middle", "high"))
  expect_identical(fct_num(c(1:6, NA, NaN), nbins = 3), expected)
  expect_identical(fct_num(I(1:6), nbins = 3), fct_num(1:6, nbins = 3))
  expect_identical(fct_num(I(1:6), nbins = 3, type = "equal"),
                   fct_num(1:6, nbins = 3, type = "equal"))
})

test_that("logical labels cannot switch numeric binning to integer codes", {
  expect_error(fct_num(c(1, 1, 1, 2), nbins = 2, labels = FALSE), "labels.*logical")
  for (labels in list(FALSE, TRUE, NA, logical(), c(TRUE, FALSE))) {
    expect_error(fct_num(1:4, breaks = 2, labels = labels), "labels.*logical")
    expect_error(fct_num(1:4, nbins = 2, labels = labels), "labels.*logical")
    expect_error(fct_num(1:4, nbins = 2, type = "equal", labels = labels),
                 "labels.*logical")
  }
})

test_that("numeric binning preserves custom labels and unused groups", {
  x <- c(-Inf, 0, 1, 2, Inf, NA, NaN)
  for (labels in list(c("A", "B", "C"), c("A", "A", "C"),
                     c("A", NA, "C"), setNames(c("A", "B", "C"), letters[1:3]),
                     factor(c("A", "B", "C")), c(10, 20, 30), list("A", "B", "C"))) {
    expect_identical(fct_num(x, breaks = c(0, 1), labels = labels),
                     cut(x, c(-Inf, 0, 1, Inf), labels = labels, include.lowest = TRUE))
  }
  expect_identical(fct_num(c(0, 10, NA), nbins = 4, type = "equal"),
                   factor(c("low", "very_high", NA),
                          levels = c("low", "medium", "high", "very_high")))
  expect_identical(fct_num(setNames(1:4, letters[1:4]), breaks = 2),
                   fct_num(1:4, breaks = 2))
})

test_that("numeric bins reject complex data and dimensional labels before cutting", {
  expect_error(fct_num(1:3 + 1i, breaks = stop("breaks evaluated")), "x.*numeric")
  expect_error(fct_num(1:3, breaks = 2, labels = matrix(c("L", "H"))), "labels")
  expect_identical(fct_num(1:3, breaks = 2, labels = c("L", "H")),
                   factor(c("L", "L", "H"), levels = c("L", "H")))
})

test_that("automatic numeric bins retain membership on subnormal coordinates", {
  unit <- .Machine$double.xmin * .Machine$double.eps
  for (n in c(4, 12, 20)) for (sign in c(-1, 1)) {
    x <- c(sign * seq_len(n), NA_real_)
    for (type in c("quantile", "equal")) {
      expected <- fct_num(x, nbins = 2, type = type)
      expect_identical(fct_num(x * unit, nbins = 2, type = type), expected)
    }
  }
  x <- c(1, 2, 2, 3, 4, NA_real_)
  expect_identical(fct_num(x * unit, nbins = 2, labels = c("L", "H")),
                   fct_num(x, nbins = 2, labels = c("L", "H")))
})

test_that("automatic bins retain subnormal spread above a normal offset", {
  tiny <- .Machine$double.xmin * .Machine$double.eps
  for (sign in c(-1, 1)) {
    x <- sign * (.Machine$double.xmin + (0:19) * tiny)
    for (type in c("equal", "quantile")) {
      actual <- fct_num(c(x, NA_real_), nbins = 4L, type = type)
      reference <- fct_num(c(sign * (0:19), NA_real_), nbins = 4L, type = type)
      expect_identical(actual, reference)
    }
  }
})

test_that("wrapped numeric values retain subnormal bin membership", {
  skip_if_not_installed("haven")
  u <- .Machine$double.xmin * .Machine$double.eps
  for (offset in c(0, .Machine$double.xmin)) {
    x <- c(offset, offset + u, NA_real_)
    for (values in list(I(x), haven::labelled(x, label = "Measure"))) {
      for (type in c("equal", "quantile")) {
        expect_no_warning(result <- fct_num(values, nbins = 2L, type = type))
        expect_identical(result, factor(c("low", "high", NA), levels = c("low", "high")))
      }
    }
  }
})

test_that("equal-width bins reuse the validated plain range", {
  fn <- fct_num
  env <- new.env(parent = environment(fn))
  calls <- c(min = 0L, max = 0L)
  observe <- function(name, extreme) function(x, ...) {
    if (length(x) == 500L) calls[[name]] <<- calls[[name]] + 1L
    extreme(x, ...)
  }
  env$min <- observe("min", base::min)
  env$max <- observe("max", base::max)
  environment(fn) <- env
  values <- seq(0, 5, length.out = 500)
  for (input in list(values, c(values[-1L], NA))) {
    expected <- fct_num(input, nbins = 5, type = "equal")
    calls[] <- 0L
    expect_identical(fn(input, nbins = 5, type = "equal"), expected)
    expect_identical(calls, c(min = 1L, max = 1L))
  }
})

test_that("ordered fixed cut points skip the extra sort", {
  breaks <- seq_len(2000L)
  input <- c(-Inf, 1, 1.5, 1999, 2000.5, Inf, NA_real_)
  expected <- fct_num(input, breaks)
  fn <- fct_num
  env <- new.env(parent = environment(fn))
  env$sort <- function(x, ...) {
    if (identical(x, breaks)) stop("sorted already ordered cut points")
    base::sort(x, ...)
  }
  environment(fn) <- env
  expect_identical(fn(input, breaks), expected)
  expect_identical(fn(input, rev(breaks)), expected)
  expect_error(fn(input, c(1L, 2L, 1L)), "distinct values")
})

test_that("complex observations fail before numeric bins are constructed", {
  for (x in list(1 + 2i, c(NA_complex_, 1 + 0i))) {
    expect_error(fct_num(x, breaks = stop("breaks evaluated")), "real numeric")
    expect_error(fct_num(x, nbins = 2), "real numeric")
  }
})

test_that("constant plain quantile inputs skip allocating probabilities", {
  fn <- fct_num
  env <- new.env(parent = environment(fn))
  env$seq <- function(...) stop("allocated quantile probabilities for constant values")
  environment(fn) <- env
  for (x in list(rep(6L, 3L), c(6, NA, 6), rep(0, 3L))) {
    expect_error(fn(x, nbins = 5000L), "Cannot split constant")
  }
  expect_identical(fn(c(1, NA, 6), breaks = 3), fct_num(c(1, NA, 6), breaks = 3))
})

test_that("ordered fixed numeric breaks do not require a duplicate index", {
  x <- c(-Inf, 1, 3, 10, Inf, NA)
  breaks <- as.double(seq_len(900L))
  labels <- paste0("bin", seq_len(length(breaks) + 1L))
  expected <- fct_num(x, breaks, labels)
  fn <- .fct_num_cut
  env <- new.env(parent = environment(fn))
  env$anyDuplicated <- function(x, ...) {
    if (is.numeric(x)) stop("searched sorted break values for duplicates")
    base::anyDuplicated(x, ...)
  }
  environment(fn) <- env
  expect_identical(fn(x, c(-Inf, breaks, Inf), labels), expected)
  expect_identical(fn(x, c(-Inf, NA, Inf), "all"),
                   base::cut(x, c(-Inf, NA, Inf), labels = "all", include.lowest = TRUE))
})

test_that("unbounded equal-width data receive a finite endpoint diagnostic", {
  for (x in list(c(-Inf, 1, 2), c(1, 2, Inf), c(-Inf, Inf))) {
    expect_error(fct_num(x, nbins = 4L, type = "equal"), "finite endpoints.*x|x.*finite endpoints")
    expect_identical(as.integer(fct_num(x, breaks = 0)), ifelse(x > 0, 2L, 1L))
  }
})

test_that("constant classed quantile inputs do not allocate probabilities", {
  skip_if_not_installed("haven")
  fn <- fct_num
  env <- new.env(parent = environment(fn))
  env$seq <- function(...) stop("allocated probabilities for a constant classed input")
  environment(fn) <- env
  for (input in list(I(c(NA, 2, 2)), haven::labelled(c(3, 3, NA), c(High = 3)),
                     I(rep(.Machine$double.xmin / 8, 3)))) {
    expect_error(fn(input, nbins = 10000L), "Cannot split constant")
  }
})

test_that("AsIs numeric cuts use bin codes without factor rematching", {
  values <- I(c(-1, 0, 1, 2, NA, Inf))
  expected <- fct_num(values, breaks = c(0, 1))
  fn <- .fct_num_cut
  env <- new.env(parent = environment(fn))
  env$cut <- function(...) stop("rematched AsIs cut codes through factor construction")
  environment(fn) <- env
  local_mocked_bindings(.fct_num_cut = fn)
  expect_identical(fct_num(values, breaks = c(0, 1)), expected)
})

test_that("opposite infinite quantiles explain their undefined cut points", {
  expect_error(fct_num(c(-Inf, Inf), nbins = 2L), "Quantile cut points.*undefined")
  expect_identical(as.integer(fct_num(c(-Inf, Inf), breaks = 0)), c(1L, 2L))
})

test_that("valid integer cut points need no second finiteness mask", {
  fn <- fct_num
  env <- new.env(parent = environment(fn))
  env$is.finite <- function(x) {
    if (identical(substitute(x), quote(breaks)) && is.integer(x))
      stop("checked finite integer cut points twice")
    base::is.finite(x)
  }
  environment(fn) <- env
  x <- c(-Inf, 1, 200, 400, Inf, NA)
  expect_identical(fn(x, breaks = 1:400), fct_num(x, breaks = 1:400))
  expect_error(fn(x, breaks = c(NA_integer_, 1L)), "finite")
  expect_error(fn(x, breaks = c(1, Inf)), "finite")
})

test_that("repeated interval labels reuse checked bin codes", {
  x <- setNames(c(-Inf, -1, 0, 1, 2, Inf, NA, NaN), letters[1:8])
  fn <- .fct_num_cut
  environment(fn) <- list2env(list(cut = function(...) stop("re-binned validated intervals")),
    parent = environment(fn))
  breaks <- c(-Inf, 0, 1, Inf)
  for (labels in list(c("A", "A", "B"), c(NA_character_, "B", "A"), c("", "a", ""))) {
    expect_identical(fn(x, breaks, labels), cut(x, breaks, labels, include.lowest = TRUE))
  }
})

test_that("fixed break labels assemble without assigning a full placeholder vector", {
  fn <- .make_break_labels
  env <- new.env(parent = environment(fn))
  env$character <- function(length = 0L) {
    if (length > 1L) stop("allocated placeholder interval labels")
    base::character(length)
  }
  environment(fn) <- env
  expect_identical(fn(c(-5, 2, 10)), c("below_-5", "-5-2", "2-10", "above_10"))
  expect_identical(fn(3), c("below_3", "above_3"))
  x <- 1 + c(0, .Machine$double.eps, 5 * .Machine$double.eps)
  expect_identical(fn(x), .make_break_labels(x))
})

test_that("plain numeric bin labels reuse bin codes and keep merged levels", {
  x <- c(-Inf, -3, -1, 0, 1, 3, Inf, NA)
  knots <- c(-Inf, -1, 0, 1, Inf)
  fn <- .fct_num_cut
  environment(fn) <- list2env(list(cut = function(...) {
    stop("rebuilt cuts for ordinary numeric bin labels")
  }), parent = environment(fn))
  for (labels in list(c(1L, 3L, NA_integer_, 1L), c(-0, 1.5, Inf, NaN), c(1, 2, 3, 4))) {
    expect_identical(fn(x, knots, labels), cut(x, knots, labels = labels, include.lowest = TRUE))
  }
})

test_that("automatic factor bins use numeric endpoint summaries", {
  d <- c(-8.1, 4.4, NA_real_, 0, 15)
  f <- fct_num
  environment(f) <- list2env(list(range = function(x, ...) {
    if (identical(substitute(x), quote(numeric_x))) stop("rebuilt the full range of automatic bin values")
    base::range(x, ...)
  }), parent = environment(f))
  expect_identical(f(d, nbins = 2L, type = "equal"), fct_num(d, nbins = 2L, type = "equal"))
  expect_identical(f(d, nbins = 2L), fct_num(d, nbins = 2L))
  expect_identical(f(1:12, nbins = 3L), fct_num(1:12, nbins = 3L))
})

test_that("quantile bins keep distinct breakpoints without deduplication", {
  fn <- fct_num
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(bin_breaks)) && !anyDuplicated(x))
      stop("deduplicated distinct quantile breakpoints")
    base::unique(x, ...)
  }), parent = environment(fn))
  values <- c(seq_len(120L), NA_integer_)
  expect_identical(fn(values, nbins = 10L), fct_num(values, nbins = 10L))
  tied <- c(rep(0, 100), rep(1, 20), 2)
  expect_warning(observed <- fn(tied, nbins = 5L), "Ties in quantiles")
  expect_identical(observed, suppressWarnings(fct_num(tied, nbins = 5L)))
})

test_that("fixed ordinary bin thresholds avoid full comparison masks", {
  breaks <- seq(0.5, 70.5, length.out = 71L)
  fn <- fct_num
  environment(fn) <- list2env(list(is.finite = function(x) {
    if (identical(substitute(x), quote(breaks)) && length(x) == 71L)
      stop("built finiteness flags for ordinary cut points")
    base::is.finite(x)
  }), parent = environment(fn))
  expect_identical(fn(1:90, breaks = breaks), fct_num(1:90, breaks = breaks))
  expect_error(fn(1:90, breaks = c(breaks, Inf)), "finite, non-missing")
})

test_that("plain integer quantile bins do not precompute numeric bounds", {
  x <- c(1:100, NA_integer_)
  fn <- fct_num
  scans <- 0L
  environment(fn) <- list2env(list(min = function(x, ...) {
    if (is.integer(x) && length(x) >= 100L) scans <<- scans + 1L
    base::min(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(x, nbins = 4), fct_num(x, nbins = 4))
  expect_identical(fn(x[-length(x)], nbins = 4), fct_num(x[-length(x)], nbins = 4))
  expect_identical(scans, 0L)
  expect_error(fn(rep(3L, 101L), nbins = 4), "constant")
  expect_identical(scans, 1L)
})

test_that("plain bin labels enter the factor dictionary without coercion", {
  fn <- .fct_num_cut
  environment(fn) <- list2env(list("as.character" = function(x, ...) {
    if (identical(substitute(x), quote(labels)) && is.null(attributes(x)) && is.character(x)) stop("unnecessary as.character in .fct_num_cut")
    base::as.character(x, ...)
  }), parent = environment(fn))
  x <- c(0, 1, 1.5, 2, 3, NA)
  breaks <- c(0, 1, 2, 3)
  expect_identical(fn(x, breaks, c("low", "mid", "high")), cut(x, breaks, c("low", "mid", "high"), include.lowest = TRUE))
  expect_identical(fn(x, breaks, c(a = "first", b = "second", c = "third")),
                   cut(x, breaks, c("first", "second", "third"), include.lowest = TRUE))
  expect_identical(levels(fn(x, breaks, c(1L, 2L, 1L))), c("1", "2"))
})

test_that("distinct equal-width bin boundaries do not need a duplicate search", {
  fn <- fct_num
  environment(fn) <- list2env(list("anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(bin_breaks)) && !is.unsorted(x, strictly = TRUE)) stop("unexpected anyDuplicated in fct_num")
    base::anyDuplicated(x, ...)
  }), parent = environment(fn))
  x <- 1:1000
  labels <- paste0("g", 1:50)
  expect_identical(fn(x, nbins = 50L, labels = labels, type = "equal"),
    cut(x, breaks = seq(1, 1000, length.out = 51L), labels = labels, include.lowest = TRUE))
  expect_error(fn(c(1, 1 + .Machine$double.eps), nbins = 5L, type = "equal"), "numeric precision")
})

test_that("strictly increasing quantile boundaries skip duplicate hashing", {
  fn <- fct_num
  environment(fn) <- list2env(list("anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(bin_breaks)) && !is.unsorted(x, strictly = TRUE)) stop("unexpected anyDuplicated in fct_num")
    base::anyDuplicated(x, ...)
  }), parent = environment(fn))
  x <- 1:1024
  expect_identical(fn(x, nbins = 16L),
    cut(x, breaks = stats::quantile(x, probs = (0:16) / 16), labels = paste0("g", 1:16), include.lowest = TRUE))
  expect_warning(out <- fn(rep(1:2, each = 5L), nbins = 6L), "Ties in quantiles")
  expect_length(out, 10L)
})

test_that("a single unbounded split preserves base-cut endpoint behavior", {
  x <- setNames(c(-Inf, -2, 0, 1, 1 + .Machine$double.eps, Inf, NA, NaN),
                letters[1:8])
  for (labels in list(c("low", "high"), c("same", "same"), c(NA, "kept"))) {
    expect_identical(fct_num(x, breaks = 1, labels = labels),
                     cut(x, c(-Inf, 1, Inf), labels = labels, include.lowest = TRUE))
  }
})

test_that("ordered observations keep the type-seven quantile interpolation", {
  x <- sort(c(seq(-5, 5, length.out = 1501L), rep(1, 30L)))
  cases <- list(x, as.integer(x * 100), c(-Inf, x, Inf))
  expected <- lapply(cases, function(v) {
    cuts <- stats::quantile(v, probs = seq(0, 1, length.out = 7L), names = FALSE)
    cut(v, cuts, labels = paste0("g", 1:6), include.lowest = TRUE)
  })
  testthat::local_mocked_bindings(quantile = function(...) stop("sorted again"), .package = "stats")
  expect_identical(lapply(cases, fct_num, nbins = 6L), expected)
})

test_that("Keep distinct sorted interval labels without hashing them", {
  breaks <- seq.int(0, 1500)
  labels <- sprintf("bin%04d", seq_len(length(breaks) + 1L))
  x <- c(400, 0, 900, NA, 1750)
  f <- .fct_num_cut
  environment(f) <- list2env(list(anyDuplicated = function(x, ...) {
    if (is.character(x) && length(x) == length(labels)) stop("hashed already sorted bin labels")
    base::anyDuplicated(x, ...)
  }), parent = environment(f))
  expect_identical(f(x, c(-Inf, breaks, Inf), labels),
                   cut(x, c(-Inf, breaks, Inf), labels, include.lowest = TRUE))
  expect_identical(.fct_num_cut(c(-1, 1), c(-Inf, 0, Inf), c("a", "a")), factor(c("a", "a")))
  expect_identical(.fct_num_cut(1, c(-Inf, Inf), NA_character_),
                   cut(1, c(-Inf, Inf), labels = NA_character_, include.lowest = TRUE))
})

test_that("Ordered integer bin labels need no string hash", {
  cut_bins <- .fct_num_cut
  environment(cut_bins) <- list2env(list(anyDuplicated = function(x, ...) {
    if (is.character(x) && length(x) > 1024L) stop("hashed ordered integer label strings")
    base::anyDuplicated(x, ...)
  }), parent = environment(cut_bins))
  cutoff <- c(-Inf, seq_len(1999L), Inf)
  x <- c(-5, 1L, 1251.5, 4000, NA)
  expect_identical(cut_bins(x, cutoff, seq_len(2000L)),
                   cut(x, cutoff, include.lowest = TRUE, labels = seq_len(2000L)))
})

test_that("Descending numeric values need no second quantile sort", {
  inputs <- list(2048:1, setNames(rep((1000:1) / 9, each = 2L), paste0("r", 1:2000)),
                 c(Inf, 1300:1, -Inf))
  expected <- lapply(inputs, fct_num, nbins = 7L)
  testthat::local_mocked_bindings(quantile = function(...) stop("sorted descending values again"),
                                 .package = "stats")
  expect_identical(lapply(inputs, fct_num, nbins = 7L), expected)
})

test_that("Descending integer bin labels retain their original order", {
  bounds <- c(-Inf, 1:260, Inf)
  labels <- 261:1
  f <- .fct_num_cut
  environment(f) <- list2env(list(anyDuplicated = function(x, ...) {
    if (is.character(x) && length(x) == length(labels)) stop("hashed descending integer bin labels")
    base::anyDuplicated(x, ...)
  }), parent = environment(f))
  v <- c(-Inf, 0, 11, 110, 260, Inf, NA_real_)
  expect_identical(f(v, bounds, labels), cut(v, bounds, labels, include.lowest = TRUE))
})

test_that("Compact unordered integer quantiles reuse exact type-seven order statistics", {
  input <- rep(c(-17L, 80L, -3L, 1L, 2L, 25L, 50L, 99L, 15L, 45L), 600L)
  a <- input + 18L
  expected <- list(fct_num(input, nbins = 5L), fct_num(a, nbins = 5L))
  local_mocked_bindings(quantile = function(...) stop("sorted a compact integer survey column"),
                        .package = "stats")
  expect_identical(list(fct_num(input, nbins = 5L), fct_num(a, nbins = 5L)), expected)
})

test_that("Compact integer quantiles preserve the observed sample size with missing rows", {
  x <- rep(-24:24, 500L)
  x[seq.int(1L, length(x), by = 4L)] <- NA_integer_
  names(x) <- paste0("item", seq_along(x))
  expected <- fct_num(x, nbins = 11L)
  q <- stats::quantile
  local_mocked_bindings(quantile = function(x, ...) {
    if (length(x) >= 4096L && is.integer(x) && anyNA(x))
      stop("sorted nonmissing values of a compact survey column")
    q(x, ...)
  }, .package = "stats")
  expect_identical(fct_num(x, nbins = 11L), expected)
  expect_identical(is.na(fct_num(x, nbins = 11L)), unname(is.na(x)))
})

test_that("Wide integer cut dictionaries keep their exact interval labels", {
  breaks <- seq.int(-480L, 720L)
  x <- c(-1000, -3.5, 0, 2, 728, NA)
  want <- fct_num(x, breaks = breaks)
  f <- .make_break_labels
  environment(f) <- list2env(list(anyDuplicated = function(x, ...) {
    if (identical(substitute(x), quote(break_text)) && length(x) >= 1024L)
      stop("deduplicated exact integer interval text")
    base::anyDuplicated(x, ...)
  }), parent = environment(f))
  local_mocked_bindings(.make_break_labels = f, .package = "UtilsR")
  expect_identical(fct_num(x, breaks = breaks), want)
  expect_identical(levels(want)[c(1L, 1202L)], c("below_-480", "above_720"))
})

test_that("Descending numeric cut points require no general sort", {
  breaks <- seq.int(1400L, 1L)
  x <- c(-Inf, 1, 1000, 1399.9, Inf, NA_real_)
  f <- fct_num
  environment(f) <- list2env(list(sort = function(x, ...) {
    if (identical(substitute(x), quote(breaks))) stop("sorted descending cut points")
    base::sort(x, ...)
  }), parent = environment(f))
  expect_identical(f(x, breaks = breaks), fct_num(x, breaks = rev(breaks)))
  expect_identical(f(x, breaks = breaks + 0.25), fct_num(x, breaks = rev(breaks + 0.25)))
  expect_error(f(x, breaks = c(breaks, 1L)), "distinct values")
})

test_that("Ordered quantile cuts reuse the contiguous observed values between missing edges", {
  core <- seq_len(1400L) / 8
  inputs <- list(c(rep.int(NA_real_, 32L), core, NaN),
                 c(NA_real_, rev(core), rep.int(NA_real_, 31L)))
  calc <- function(x) fct_num(x, nbins = 5L, type = "quantile")
  want <- lapply(inputs, calc)
  local_mocked_bindings(quantile = function(...) stop("sorted an ordered quantile column with missing edges"),
                        .package = "stats")
  expect_identical(lapply(inputs, calc), want)
})

test_that("An entirely one-sided numeric bin uses a single repeated code", {
  f <- .fct_num_cut
  environment(f) <- list2env(stats::setNames(list(function(e1, e2) {
    if (identical(substitute(e1), quote(x)) && length(e1) >= 1024L)
      stop("compared every row in one numeric bin")
    base::`>`(e1, e2)
  }), ">"), parent = environment(f))
  x <- seq_len(1250L)
  run <- function(fn, x) fn(x, c(-Inf, 1500, Inf), c("low", "high"))
  expect_identical(run(f, x), run(.fct_num_cut, x))
  expect_identical(run(f, x + 2000), run(.fct_num_cut, x + 2000))
  expect_identical(run(f, c(3, NA)), run(.fct_num_cut, c(3, NA)))
})

test_that("Same exterior fixed bin is reused for complete numeric inputs", {
  cuts <- c(-Inf, 1500, 1700, 2000, Inf)
  labels <- c("low", "a", "b", "high")
  f <- .fct_num_cut
  environment(f) <- list2env(list(.bincode = function(...) stop("searched repeated exterior bins")),
                             parent = environment(f))
  for (x in list(c(-Inf, seq_len(1300L), 1500), c(seq_len(1300L) + 2000, Inf))) {
    expect_identical(f(x, cuts, labels), cut(x, cuts, labels, include.lowest = TRUE))
  }
  expect_identical(.fct_num_cut(c(1, NA, Inf), cuts, labels),
                   cut(c(1, NA, Inf), cuts, labels, include.lowest = TRUE))
})

test_that("Explicit numeric bins need one cut for constant vectors", {
  breaks <- c(-5, 2, 8, 20)
  labels <- c("Low", "Middle", "High")
  f <- .fct_num_cut
  environment(f) <- list2env(list(.bincode = function(x, ...) {
    if (length(x) >= 1024L) stop("binned each row of a constant measurement")
    base::.bincode(x, ...)
  }), parent = environment(f))
  for (value in c(-10, -5, 2, 3.125, 8, Inf)) {
    x <- rep.int(value, 1800L)
    expect_identical(f(x, breaks, labels), cut(x, breaks, labels, include.lowest = TRUE))
  }
})

test_that("Wide bounded bin assignments retain right-closed interval membership", {
  x <- rep(c(4, 1, 2, 3), 500L)
  breaks <- seq.int(-64L, 64L, by = 4L)
  labels <- paste0("Bin ", seq_len(length(breaks) - 1L))
  f <- .fct_num_cut
  environment(f) <- list2env(list(.bincode = function(x, ...) {
    if (length(x) >= 1024L && !anyNA(x) && all(x > 0 & x <= 4))
      stop("binned each value inside one common bounded interval")
    base::.bincode(x, ...)
  }), parent = environment(f))
  expect_identical(f(x, breaks, labels), cut(x, breaks, labels, include.lowest = TRUE))
  x[c(15L, 23L)] <- c(NA, 8)
  expect_identical(f(x, breaks, labels), cut(x, breaks, labels, include.lowest = TRUE))
})

test_that("Consecutive repeated numeric bins retain boundary and missing membership", {
  breaks <- seq(-15, 15, by = 1.5)
  x <- rep(c(-Inf, -15, -7.5, -.1, NA, 0, 1.5, 19, Inf), each = 281L)
  limits <- c(-Inf, breaks, Inf)
  labels <- paste0("b", seq_len(length(limits) - 1L))
  fn <- .fct_num_cut
  environment(fn) <- list2env(list(.bincode = function(x, ...) {
    if (length(x) >= 1024L) stop("binned all consecutive repeated observations")
    base::.bincode(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(x, limits, labels), cut(x, limits, labels = labels, include.lowest = TRUE))
})

test_that("Finite bin cuts avoid classifying long columns with no covered value", {
  cuts <- c(0, 1, 2, 4)
  x <- seq.int(-1600L, -1L)
  f <- .fct_num_cut
  environment(f) <- list2env(list(.bincode = function(x, ...) {
    if (length(x) == 1600L) stop("binned all observations outside the cut range")
    base::.bincode(x, ...)
  }), parent = environment(f))
  for (values in list(x, -x + 5L)) {
    expect_identical(f(values, cuts, letters[1:3]),
                     cut(values, cuts, labels = letters[1:3], include.lowest = TRUE))
  }
})

test_that("Ordered bin ranges keep all repeated right boundary observations", {
  x <- rep(seq.int(-30L, 30L), each = 181L)
  breaks <- c(-30L, -10L, 0L, 10L, 30L)
  f <- .fct_num_cut
  environment(f) <- list2env(list(.bincode = function(x, ...) {
    if (length(x) > 8192L) stop("searched every ordered value against the cut points")
    base::.bincode(x, ...)
  }), parent = environment(f))
  for (v in list(x, as.double(x))) {
    expect_identical(f(v, breaks, letters[1:4]),
                     cut(v, breaks, labels = letters[1:4], include.lowest = TRUE))
  }
})

test_that("Short cut dictionaries reuse one proven interior bin", {
  limits <- c(-10, -2, 1, 4, 6)
  labels <- c("a", "b", "c", "d")
  x <- rep(c(1.5, 2.75, 4, 3.25), 600L)
  f <- .fct_num_cut
  environment(f) <- list2env(list(.bincode = function(values, ...) {
    if (length(values) > 1024L && all(values > 1 & values <= 4)) stop("searched rows inside one short dictionary bin")
    base::.bincode(values, ...)
  }), parent = environment(f))
  expect_identical(f(x, limits, labels), cut(x, limits, labels, include.lowest = TRUE))
  x[[6L]] <- -2
  expect_identical(f(x, limits, labels), cut(x, limits, labels, include.lowest = TRUE))
})

test_that("Complete values inside one numeric interval share their bin", {
  x <- rep(c(2L, 0L, 5L, 1L), 1024L)
  expected <- cut(x, c(0, 5), labels = "retained", include.lowest = TRUE)
  native <- base::.bincode
  f <- .fct_num_cut
  environment(f) <- list2env(list(.bincode = function(x, ...) {
    if (is.integer(x) && !anyNA(x) && length(x) > 2L) stop("recomputed each single-interval bin")
    native(x, ...)
  }), parent = environment(f))
  expect_identical(f(x, c(0, 5), "retained"), expected)
  fractional <- as.double(x) / 2
  expect_identical(f(fractional, c(0, 5), "retained"),
                   cut(fractional, c(0, 5), labels = "retained", include.lowest = TRUE))
  x[[2L]] <- NA_integer_
  expect_identical(f(x, c(0, 5), "retained"),
                   cut(x, c(0, 5), labels = "retained", include.lowest = TRUE))
})

test_that("Descending numeric bins retain right-closed cut points", {
  x <- rep(1100:1, each = 10L)
  b <- c(1, 2, 75, 100, 400, 472, 1100)
  labels <- letters[seq_len(length(b) - 1L)]
  expected <- cut(x, b, labels = labels, include.lowest = TRUE)
  f <- .fct_num_cut
  environment(f) <- list2env(list(.bincode = function(x, ...) {
    if (length(x) > 2L) stop("binned each descending numeric value")
    base::.bincode(x, ...)
  }), parent = environment(f))
  expect_identical(f(x, b, labels), expected)
})

test_that("AsIs numeric bins reuse one repeated observed code", {
  x <- I(rep(11.5, 3000L))
  breaks <- c(-Inf, seq_len(50L), Inf)
  expected <- .fct_num_cut(x, breaks, paste0("bin", seq_len(51L)))
  f <- .fct_num_cut
  environment(f) <- list2env(list(.bincode = function(x, ...) {
    if (length(x) == 3000L) stop("binned every AsIs observation")
    base::.bincode(x, ...)
  }), parent = environment(f))
  expect_identical(f(x, breaks, paste0("bin", seq_len(51L))), expected)
  expect_identical(f(I(c(NA, NaN, Inf, -Inf, 0.5)), breaks, seq_len(51L)),
                   .fct_num_cut(c(NA, NaN, Inf, -Inf, 0.5), breaks, seq_len(51L)))
})

test_that("Automatic two-bin factors use their internal threshold directly", {
  x <- rep(c(1L, 100L, 23L, 51L, 91L, NA_integer_), 400L)
  expected <- fct_num(x, nbins = 2L, type = "equal")
  fn <- fct_num
  cut <- .fct_num_cut
  env <- list2env(list(.bincode = function(x, ...) {
    if (length(x) == 2400L) stop("binned every observation for two automatic intervals")
    base::.bincode(x, ...)
  }), parent = environment(cut))
  environment(cut) <- env
  environment(fn) <- list2env(list(.fct_num_cut = cut), parent = environment(fn))
  expect_identical(fn(x, nbins = 2L, type = "equal"), expected)
  expect_identical(fn(c(-2, 0, 1, 5), nbins = 2L), fct_num(c(-2, 0, 1, 5), nbins = 2L))
})

test_that("Compact whole-number double quantiles use cumulative counts", {
  values <- rep(c(4, 8, 5, 2, 9, 1, 10, NA_real_, 7), 1000L)
  expected <- fct_num(values, nbins = 3L)
  old <- stats::quantile
  local_mocked_bindings(quantile = function(x, ...) {
    if (identical(x, values)) stop("sorted a compact whole-number double column")
    old(x, ...)
  }, .package = "stats")
  expect_identical(fct_num(values, nbins = 3L), expected)
  fraction <- replace(values, 30L, 4.25)
  expect_identical(fct_num(fraction, nbins = 3L), fct_num(fraction, nbins = 3L,
    labels = levels(expected)))
})

test_that("One surviving automatic quantile bin fills its observed codes", {
  values <- c(rep.int(0L, 2000L), 1L, NA_integer_)
  fn <- fct_num
  cut <- .fct_num_cut
  environment(cut) <- list2env(list(.bincode = function(x, ...) {
    if (length(x) == length(values)) stop("binned every value of a single automatic interval")
    base::.bincode(x, ...)
  }), parent = environment(cut))
  environment(fn) <- list2env(list(.fct_num_cut = cut), parent = environment(fn))
  expect_warning(ref <- fct_num(values, nbins = 2L), "Ties in quantiles")
  expect_warning(out <- fn(values, nbins = 2L), "Ties in quantiles")
  expect_identical(out, ref)
  expect_identical(tail(as.integer(out), 2L), c(1L, NA_integer_))
})

test_that("One covered interval assigns complete doubles without a per-value bin search", {
  x <- c(-0, seq(0, 2.5, length.out = 2400L))
  fn <- .fct_num_cut
  environment(fn) <- list2env(list(.bincode = function(x, ...) {
    if (length(x) > 1000L) stop("searched every covered numeric value in one bin")
    base::.bincode(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(x, c(0, 2.5), "one"), factor(rep("one", length(x))))
  boundary <- c(x, NA_real_, 3)
  expect_identical(.fct_num_cut(boundary, c(0, 2.5), "one"),
                   cut(boundary, c(0, 2.5), labels = "one", include.lowest = TRUE))
})

test_that("All-missing numeric factors reject large inputs without a missingness allocation", {
  x <- rep(c(NA, NaN), 900L)
  f <- fct_num
  environment(f) <- list2env(list(is.na = function(x) {
    if (length(x) >= 1024L && all(base::is.na(x))) stop("created a missingness flag for every numeric bin input")
    base::is.na(x)
  }), parent = environment(f))
  expect_error(f(x, nbins = 3), "all NA")
  x[800L] <- 3
  expect_identical(f(x, breaks = 5), fct_num(x, breaks = 5))
})

test_that("A repeated two-bin input checks only the reachable threshold bound", {
  f <- .fct_num_cut
  kind <- c("low", "high")
  breaks <- c(-Inf, 3, Inf)
  low <- rep(c(0, 1), 600L)
  high <- rep(c(4, 5), 600L)
  environment(f) <- list2env(list(max = function(...) stop("checked the wrong upper limit of high values")),
                             parent = environment(.fct_num_cut))
  expect_identical(f(high, breaks, kind), .fct_num_cut(high, breaks, kind))
  environment(f) <- list2env(list(min = function(...) stop("checked the wrong lower limit of low values")),
                             parent = environment(.fct_num_cut))
  expect_identical(f(low, breaks, kind), .fct_num_cut(low, breaks, kind))
  mixed <- replace(low, 9L, 4)
  expect_identical(f(mixed, breaks, kind), .fct_num_cut(mixed, breaks, kind))
})

test_that("Integer quantile binning reuses its validated input range", {
  x <- c(44L, rep(seq_len(100L), 60L), 44L)
  f <- fct_num
  scans <- 0L
  environment(f) <- list2env(list(min = function(x, ...) {
    if (identical(substitute(x), quote(x)) && length(x) == 6002L) {
      scans <<- scans + 1L
      if (scans > 1L) stop("read the validated integer bin range again")
    }
    base::min(x, ...)
  }), parent = environment(f))
  expect_identical(f(x, nbins = 4L), fct_num(x, nbins = 4L))
  expect_identical(scans, 1L)
  scans <- 0L
  expect_error(f(rep.int(44L, 6002L), nbins = 4L), "Cannot split constant")
  expect_identical(scans, 1L)
})

test_that("Ordered integer bin labels reuse the established missingness check", {
  breaks <- seq.int(0L, 160L)
  labels <- seq.int(162L, 1L)
  x <- c(-1, breaks, 161, NA)
  expected <- .fct_num_cut(x, c(-Inf, breaks, Inf), labels)
  cut <- .fct_num_cut
  environment(cut) <- list2env(list(anyNA = function(x, ...) {
    if (is.character(x) && length(x) > 128L) stop("rescanned complete integer label text")
    base::anyNA(x, ...)
  }), parent = environment(cut))
  expect_identical(cut(x, c(-Inf, breaks, Inf), labels), expected)
  expect_identical(levels(expected), as.character(labels))
})

test_that("Descending integer quantiles retain integer storage for their order check", {
  x <- seq.int(6000L, -2000L)
  f <- fct_num
  environment(f) <- list2env(list(as.double = function(x, ...) {
    if (identical(substitute(x), quote(source)) && is.integer(x))
      stop("allocated double storage to check sorted integer quantile input")
    base::as.double(x, ...)
  }), parent = environment(f))
  out <- f(x, nbins = 6L, type = "quantile")
  expect_identical(out, fct_num(x, nbins = 6L, type = "quantile"))
  expect_identical(is.na(out), rep.int(FALSE, length(x)))
})

test_that("Descending explicit cuts reuse their reversed break sequence", {

  n <- 1550L
  breaks <- seq.int(n, 1L)
  x <- c(-Inf, 0, 1, 1.5, 55, n, n + 1, Inf, NA_real_)
  f <- fct_num
  environment(f) <- list2env(list(is.unsorted = function(x, ...) {
    if (identical(substitute(x), quote(-breaks)) && length(x) == n)
      stop("negated a break vector that also needs reversal")
    base::is.unsorted(x, ...)
  }), parent = environment(f))
  expect_identical(f(x, breaks), fct_num(x, rev(breaks)))

})

test_that("Constant cut buckets retain the already computed outside code", {

  x <- rep.int(2, 4600L)
  limits <- c(4, 7, 8, 11)
  lookups <- 0L
  f <- .fct_num_cut
  environment(f) <- list2env(list(max = function(x, ...) {
    if (rlang::is_reference(x, values)) lookups <<- lookups + 1L
    base::max(x, ...)
  }), parent = environment(f))
  values <- x
  expect_identical(f(x, limits, letters[1:3]), cut(x, limits, labels = letters[1:3], include.lowest = TRUE))
  expect_identical(lookups, 1L)

})

test_that("Out-of-range direct cut endpoints prevent coverage scans", {
  x <- c(-12L, rep(c(2L, 3L), 650L))
  f <- .fct_num_cut
  environment(f) <- list2env(list("min" = function(v, ...) {
    if (identical(substitute(v), quote(x)) && length(v) >= 1024L) stop("performed redundant work")
    base::"min"(v, ...)
  }), parent = environment(f))
  expect_identical(f(x, c(0L, 7L), "seen"), .fct_num_cut(x, c(0L, 7L), "seen"))
})

test_that("Unordered numeric cut points bypass full reversal", {
  f <- fct_num
  environment(f) <- list2env(list("rev" = function(x, ...) {
    if (identical(substitute(x), quote(breaks)) && length(x) == 1600L) stop("performed redundant work")
    base::"rev"(x, ...)
  }), parent = environment(f))
  breaks <- c(1600L, seq_len(1598L) + 1L, 1L)
  x <- c(0, 1, 17, 128.5, 1600, 1700, NA_real_)
  expect_identical(f(x, breaks = breaks), fct_num(x, breaks = sort(breaks)))
})

test_that("Unordered quantiles reject decreasing order with a small sample", {
  x <- c(2001.25, seq_len(1900L) / 2, -3.5)
  f <- fct_num
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(source)) && length(x) > 1024L) stop("performed redundant work")
    base::"-"(x, ...)
  }), parent = environment(f))
  expect_identical(f(x, nbins = 5L, type = "quantile"), fct_num(x, nbins = 5L, type = "quantile"))
})

test_that("Unordered integer bin labels avoid a full descending order key", {
  labels <- c(2001L, seq_len(1500L), -2L)
  breaks <- c(-Inf, seq_len(length(labels) - 1L), Inf)
  x <- c(-3, seq(1, 1499, by = 3), NA_real_, 2000)
  f <- .fct_num_cut
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(labels)) && length(x) == length(labels)) stop("performed redundant work")
    base::"-"(x, ...)
  }), parent = environment(f))
  expected <- .fct_num_cut(x, breaks, labels)
  expect_identical(f(x, breaks, labels), expected)
  expect_identical(levels(expected), as.character(labels))
})

test_that("Shift compact quantile histograms by their one-based origin", {
  f <- fct_num
  environment(f) <- list2env(list("+" = function(x, ...) {
    if (length(x) >= 4096L && identical(list(...)[[1L]], 1L)) stop("performed redundant work")
    base::"+"(x, ...)
  }), parent = environment(f))
  x <- rep(c(25L, 30L, 24L, 42L, 31L, 34L), 1000L)
  expect_identical(f(x, nbins = 3), fct_num(x, nbins = 3))
  expect_identical(f(as.double(x), nbins = 3), fct_num(x, nbins = 3))
})

test_that("Skip interpolation assignment for tied quantile neighbours", {
  f <- .ordered_type_seven
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(fractional)) && identical(substitute(i), quote(different))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  x <- rep(1:3, each = 4L)
  probs <- c(0, 0.1, 0.5, 0.9, 1)
  expect_identical(f(length(x), probs, function(i) x[i]), c(1, 1, 2, 3, 3))
})

test_that("Reuse the integer endpoint observations in quantile validation", {
  f <- fct_num
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(x)) && identical(substitute(i), quote(c(1L, length(x))))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  x <- rep(1:20, 300L)
  expect_identical(f(x, nbins = 4L, type = "quantile"), fct_num(x, nbins = 4L, type = "quantile"))
})

test_that("Use fractional ranks directly when all quantile neighbours differ", {
  f <- .ordered_type_seven
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(fractional)) && identical(substitute(i), quote(different))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  x <- as.double(1:1200)
  p <- seq(0, 1, length.out = 16L)
  expect_identical(f(length(x), p, function(i) x[i]),
                   stats::quantile(x, probs = p, names = FALSE, type = 7))
})

test_that("Reuse the scalar cutpoint when classifying two numeric bins", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(breaks)) && identical(substitute(i), quote(2L))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  x <- setNames(c(-Inf, 0, 1, Inf, NA_real_), letters[1:5])
  breaks <- c(left = -Inf, mid = 0, right = Inf)
  expect_identical(f(x, breaks, c("A", "B")), .fct_num_cut(x, breaks, c("A", "B")))
})

test_that("Exclude exterior checks for covered numeric bin ranges", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("<" = function(e1, e2) {
    if (identical(substitute(e1), quote(max(x[[1L]], x[[n]])))) stop("performed redundant work")
    base::"<"(e1, e2)
  }), parent = environment(f))
  x <- rep(c(0, .4, 1), 400L)
  b <- c(-Inf, .1, .5, Inf)
  expect_identical(f(x, b, letters[1:3]), cut(x, breaks = b, labels = letters[1:3], include.lowest = TRUE))
})

test_that("Detect missing numeric bin endpoints before scanning the sample", {
  f <- fct_num
  environment(f) <- list2env(list("anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("performed redundant work")
    base::"anyNA"(x, ...)
  }), parent = environment(f))
  x <- c(NA_integer_, 1:1500, NA_integer_)
  expect_identical(f(x, nbins = 4L), fct_num(x, nbins = 4L))
  expect_identical(f(x, nbins = 5L, type = "equal"), fct_num(x, nbins = 5L, type = "equal"))
})

test_that("Read compact integer histogram limits without collecting nonmissing rows", {
  f <- fct_num
  environment(f) <- list2env(list("range" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("performed redundant work")
    base::"range"(x, ...)
  }), parent = environment(f))
  x <- rep(c(1L, 5L, NA_integer_, 3L, 7L, 1L), 1100L)
  expect_identical(suppressWarnings(f(x, nbins = 4L)), suppressWarnings(fct_num(x, nbins = 4L)))
  y <- rep(c(3L, NA_integer_, -6L, 0L), 1200L)
  expect_identical(f(y, nbins = 2L), fct_num(y, nbins = 2L))
})

test_that("Use endpoint direction to choose the ordered quantile check", {
  f <- fct_num
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(source))) stop("performed redundant work")
    base::"is.unsorted"(x, ...)
  }), parent = environment(f))
  x <- rep(8:1, each = 500L)
  expect_identical(f(x, nbins = 4L), fct_num(x, nbins = 4L))
  x[2010L] <- 8L
  expect_identical(f(x, nbins = 4L), fct_num(x, nbins = 4L))
})

test_that("Skip integer histogram probes for a fractional upper bound", {
  f <- fct_num
  environment(f) <- list2env(list("as.integer" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("performed redundant work")
    base::"as.integer"(x, ...)
  }), parent = environment(f))
  x <- rep(c(2, 1, 4, 3), 2048L)
  x[17L] <- 4.75
  expect_identical(f(x, nbins = 3L), fct_num(x, nbins = 3L))
})

test_that("Return exact type seven ranks without an interpolation mask", {
  f <- .ordered_type_seven
  environment(f) <- list2env(list("which" = function(x, ...) {
    if (identical(substitute(x), quote(index > lower))) stop("performed redundant work")
    base::"which"(x, ...)
  }), parent = environment(f))
  x <- 1:4097
  p <- seq(0, 1, length.out = 1025)
  expect_identical(f(length(x), p, function(i) x[i]), x[1L + 4096L * p])
})

test_that("Classify sorted descending intervals without an ascending pass", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("performed redundant work")
    base::"is.unsorted"(x, ...)
  }), parent = environment(f))
  x <- 9000:1
  b <- c(0, 100, 5000, 10000)
  expect_identical(f(x, b, letters[1:3]), cut(x, b, letters[1:3], include.lowest = TRUE))
})

test_that("Probe the cut values before looking up run support", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("getNamespaceExports" = function(x, ...) {
    if (TRUE) stop("performed redundant work")
    base::"getNamespaceExports"(x, ...)
  }), parent = environment(f))
  x <- rep(1:30, 100L)
  b <- 0:30
  expect_identical(f(x, b, as.character(1:30)), cut(x, b, as.character(1:30), include.lowest = TRUE))
})

test_that("Take the final observation of each repeated numeric cut run", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("-" = function(e1, e2) {
    if (identical(substitute(e1), quote(cumsum(sizes)))) stop("performed redundant work")
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  }), parent = environment(f))
  skip_if_not("vec_run_sizes" %in% getNamespaceExports("vctrs"))
  x <- rep(c(11L, 29L, NA_integer_, 1L), each = 500L)
  b <- 0:30
  expect_identical(f(x, b, as.character(1:30)), cut(x, b, as.character(1:30), include.lowest = TRUE))
})

test_that("Reject ascending integer label order at reversed endpoints", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(labels))) stop("performed redundant work")
    base::"is.unsorted"(x, ...)
  }), parent = environment(f))
  x <- c(1L, 10L, 300L, NA_integer_)
  expect_identical(f(x, 0:300, 300:1), cut(x, 0:300, as.character(300:1), include.lowest = TRUE))
})

test_that("Validate a single floating cut point without two range scans", {
  f <- fct_num
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(breaks))) stop("unnecessary min call")
    base::`min`(x, ...)
  }), parent = environment(f))
  x <- c(-Inf, 0, 0.125, 1, Inf, NA)
  expect_identical(f(x, breaks = 0.125), fct_num(x, breaks = 0.125))
})

test_that("Avoid ordering a one-element numeric break vector", {
  f <- fct_num
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(breaks))) stop("unnecessary is.unsorted call")
    base::`is.unsorted`(x, ...)
  }), parent = environment(f))
  x <- 1:30
  expect_identical(f(x, breaks = 5L, labels = c("lo", "hi")), fct_num(x, breaks = 5L, labels = c("lo", "hi")))
})

test_that("Use missing endpoints before scanning numeric bin input", {
  f <- fct_num
  environment(f) <- list2env(list("anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("unnecessary anyNA call")
    base::`anyNA`(x, ...)
  }), parent = environment(f))
  x <- c(1:4096, NA_integer_)
  expect_identical(f(x, nbins = 4L), fct_num(x, nbins = 4L))
})

test_that("Reuse trimmed quantile observations for unsorted samples", {
  f <- fct_num
  original <- stats::quantile
  local_mocked_bindings(quantile = function(x, ...) {
    if (anyNA(x)) stop("unnecessary missing rows")
    original(x, ...)
  }, .package = "stats")
  x <- c(NA_real_, rep(c(2.4, 1.1, 6.8, 7.2), 300), NA_real_)
  expect_identical(f(x, nbins = 2L), fct_num(x, breaks = 4.6, labels = c("low", "high")))
})

test_that("Drop the names of sorted quantile ranks only when present", {
  f <- .ordered_type_seven
  environment(f) <- list2env(list("unname" = function(x, ...) {
    if (identical(substitute(x), quote(values))) stop("unnecessary unname call")
    base::`unname`(x, ...)
  }), parent = environment(f))
  x <- seq_len(2049L)
  expect_identical(f(length(x), c(0, .5, 1), function(i) x[i]), c(1L, 1025L, 2049L))
})

test_that("Skip building interpolation positions for fully distinct quantile neighbours", {
  f <- .ordered_type_seven
  environment(f) <- list2env(list("which" = function(x, ...) {
    if (identical(substitute(x), quote(next_values != current)) || identical(substitute(x), quote(unequal))) stop("unnecessary which call")
    base::`which`(x, ...)
  }), parent = environment(f))
  x <- seq_len(1100L)
  p <- seq(0, 1, length.out = 201L)
  expect_identical(f(length(x), p, function(i) x[i]), stats::quantile(x, p, names = FALSE))
})

test_that("Read two-bin bounds directly without their labels", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(breaks))) stop("unnecessary [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  x <- c(1:5, NA_integer_)
  b <- c(low = -Inf, mid = 3, top = Inf)
  expect_identical(f(x, b, letters[1:2]), cut(x, b, labels = letters[1:2]))
})

test_that("Preserve plain threshold codes without clearing absent names", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("unname" = function(...) stop("unnecessary unname call")), parent = environment(f))
  x <- rep(c(-1L, NA, 1L), 500L)
  b <- c(-Inf, 0, Inf)
  expect_identical(f(x, b, letters[1:2]), cut(x, b, labels = letters[1:2]))
})

test_that("Skip numeric endpoint classification for missing edge observations", {
  f <- .fct_num_cut
  environment(f) <- list2env(list(".bincode" = function(x, ...) {
    if (length(x) == 2L) stop("unnecessary .bincode call")
    base::`.bincode`(x, ...)
  }), parent = environment(f))
  x <- c(NA_real_, rep(1:3, 400L))
  b <- c(0, 1, 2, 3)
  labels <- as.character(seq_len(length(b) - 1L))
  expect_identical(f(x, b, labels), cut(x, b, labels = labels, include.lowest = TRUE))
})

test_that("Bypass ascending bin scans for an out-of-range decreasing sample", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("unnecessary is.unsorted call")
    base::`is.unsorted`(x, ...)
  }), parent = environment(f))
  x <- c(4, rep(1:3, 3000L), -1)
  b <- c(0, 1, 2, 3)
  labels <- as.character(seq_len(length(b) - 1L))
  expect_identical(f(x, b, labels), cut(x, b, labels = labels, include.lowest = TRUE))
})

test_that("Read descending interval counts in reverse cut order", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("rev" = function(x, ...) {
    if (identical(substitute(x), quote(diff(c(0L, ends, n))))) stop("unnecessary rev call")
    base::`rev`(x, ...)
  }), parent = environment(f))
  x <- rep(3:0, each = 3000L)
  b <- c(0, 1, 2, 3)
  labels <- as.character(seq_len(length(b) - 1L))
  expect_identical(f(x, b, labels), cut(x, b, labels = labels, include.lowest = TRUE))
})

test_that("Check extreme numeric bin endpoints before computing outer ranges", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("max" = function(x, ...) {
    if (identical(substitute(x), quote(x[[1L]]))) stop("unnecessary max call")
    base::`max`(x, ...)
  }), parent = environment(f))
  x <- rep(c(-5, -4), 800L)
  b <- c(-Inf, 0, 1, Inf)
  labels <- as.character(seq_len(length(b) - 1L))
  expect_identical(f(x, b, labels), cut(x, b, labels = labels, include.lowest = TRUE))
})

test_that("Avoid duplicate searches when generating a single threshold label", {
  f <- .make_break_labels
  environment(f) <- list2env(list("anyDuplicated" = function(...) stop("unnecessary anyDuplicated call")), parent = environment(f))
  expect_identical(f(3.5), c("below_3.5", "above_3.5"))
})

test_that("Check the upper quantile endpoint before constructing an integer histogram", {
  f <- fct_num
  environment(f) <- list2env(list("as.integer" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("unnecessary as.integer call")
    base::`as.integer`(x, ...)
  }), parent = environment(f))
  x <- rep(c(-100, -50, -35, -98), 1200L)
  x[[3L]] <- 1e-16
  expect_identical(f(x, nbins = 2L), fct_num(x, nbins = 2L))
})

test_that("Check the middle observation before counting a numerically missing sample", {
  f <- fct_num
  environment(f) <- list2env(list(".count_missing_values" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant .count_missing_values call")
    .count_missing_values(x, ...)
  }), parent = environment(f))
  x <- c(NA_real_, 1:2000, NA_real_)
  y <- f(x, breaks = 1000, labels = c("a", "b"))
  expect_identical(y, cut(x, c(-Inf, 1000, Inf), labels = c("a", "b"), include.lowest = TRUE))
})

test_that("Reverse a pair of distinct numeric cut points without sorting", {
  f <- fct_num
  environment(f) <- list2env(list("sort" = function(x, ...) {
    if (identical(substitute(x), quote(breaks))) stop("redundant sort call")
    base::`sort`(x, ...)
  }), parent = environment(f))
  x <- c(-Inf, 1:6, Inf, NA_real_)
  y <- f(x, breaks = c(4, 2), labels = letters[1:3])
  expect_identical(y, cut(x, c(-Inf, 2, 4, Inf), labels = letters[1:3], include.lowest = TRUE))
})

test_that("Use the direction of numeric break endpoints before testing ascending order", {
  f <- fct_num
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(breaks))) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  }), parent = environment(f))
  x <- c(-1, 1, 1100, 2050)
  expect_identical(f(x, 2048:1), fct_num(x, 1:2048))
})

test_that("Compute integer quantile limits without filtering short incomplete samples", {
  f <- fct_num
  environment(f) <- list2env(list("range" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant range call")
    base::`range`(x, ...)
  }), parent = environment(f))
  x <- c(NA_integer_, 1:99, NA_integer_)
  y <- f(x, nbins = 4L)
  cuts <- stats::quantile(x, seq(0, 1, by = 0.25), names = FALSE, na.rm = TRUE)
  expect_identical(y, cut(x, cuts, labels = c("low", "medium", "high", "very_high"), include.lowest = TRUE))
})

test_that("Reject wide integer histograms from observed quantile endpoints", {
  f <- fct_num
  environment(f) <- list2env(list("range" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant range call")
    base::`range`(x, ...)
  }), parent = environment(f))
  x <- c(1L, 4000:1, 1:3000, 20000L)
  y <- f(x, nbins = 4L)
  cuts <- stats::quantile(x, seq(0, 1, by = 0.25), names = FALSE, na.rm = TRUE)
  expect_identical(y, cut(x, cuts, labels = c("low", "medium", "high", "very_high"), include.lowest = TRUE))
})

test_that("Tabulate only the interior observed integer quantile sample", {
  f <- fct_num
  environment(f) <- list2env(list("tabulate" = function(x, ...) {
    if (length(x) > 4000L) stop("redundant tabulate call")
    base::`tabulate`(x, ...)
  }), parent = environment(f))
  x <- c(rep(NA_integer_, 2048L), rep(1:20, 200L), rep(NA_integer_, 2048L))
  y <- f(x, nbins = 4L)
  cuts <- stats::quantile(x, seq(0, 1, by = 0.25), names = FALSE, na.rm = TRUE)
  expect_identical(y, cut(x, cuts, labels = c("low", "medium", "high", "very_high"), include.lowest = TRUE))
})

test_that("Check the first fractional observation before probing a whole number histogram", {
  f <- fct_num
  environment(f) <- list2env(list("seq.int" = function(x, ...) {
    if (identical(substitute(x), quote(1L)) && identical(list(...)[[1L]], 6000L)) stop("redundant seq.int call")
    base::`seq.int`(x, ...)
  }), parent = environment(f))
  x <- c(0.5, rep(0:10, length.out = 5998L), 9)
  y <- f(x, nbins = 4L)
  cuts <- stats::quantile(x, seq(0, 1, by = 0.25), names = FALSE, na.rm = TRUE)
  expect_identical(y, cut(x, cuts, labels = c("low", "medium", "high", "very_high"), include.lowest = TRUE))
})

test_that("Convert only the trimmed double sample for compact quantile bins", {
  f <- fct_num
  environment(f) <- list2env(list("as.integer" = function(x, ...) {
    if (identical(substitute(x), quote(x)) && length(x) > 4000L) stop("redundant as.integer call")
    base::`as.integer`(x, ...)
  }), parent = environment(f))
  x <- c(rep(NA_real_, 2048L), rep(1:20, 200L), rep(NA_real_, 2048L))
  y <- f(x, nbins = 4L)
  cuts <- stats::quantile(x, seq(0, 1, by = 0.25), names = FALSE, na.rm = TRUE)
  expect_identical(y, cut(x, cuts, labels = c("low", "medium", "high", "very_high"), include.lowest = TRUE))
})

test_that("Return tied type seven neighbours before allocating difference positions", {
  f <- .ordered_type_seven
  environment(f) <- list2env(list("which" = function(x, ...) {
    if (identical(substitute(x), quote(unequal))) stop("redundant which call")
    base::`which`(x, ...)
  }), parent = environment(f))
  x <- rep(1:3, each = 4L)
  p <- c(0, 0.1, 0.5, 0.9, 1)
  expect_identical(f(length(x), p, function(i) x[i]), stats::quantile(x, p, names = FALSE))
})

test_that("Keep unnamed interpolated quantile values in place", {
  f <- .ordered_type_seven
  environment(f) <- list2env(list("unname" = function(x, ...) {
    if (identical(substitute(x), quote(values))) stop("redundant unname call")
    base::`unname`(x, ...)
  }), parent = environment(f))
  x <- seq(1, 20, by = 1)
  p <- c(0, 0.25, 0.5, 0.75, 1)
  expect_identical(f(length(x), p, function(i) x[i]), stats::quantile(x, p, names = FALSE))
})

test_that("Use distinct initial integer observations to avoid premature quantile bounds", {
  f <- fct_num
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant min call")
    base::`min`(x, ...)
  }), parent = environment(f))
  x <- c(1:100, NA_integer_)
  y <- f(x, nbins = 4L)
  cuts <- stats::quantile(x, seq(0, 1, by = 0.25), names = FALSE, na.rm = TRUE)
  expect_identical(y, cut(x, cuts, labels = c("low", "medium", "high", "very_high"), include.lowest = TRUE))
})

test_that("Assign the sole unbounded numeric interval without a bin search", {
  f <- .fct_num_cut
  environment(f) <- list2env(list(".bincode" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant .bincode call")
    base::`.bincode`(x, ...)
  }), parent = environment(f))
  x <- c(-Inf, -2, 0, 1, Inf, NA_real_, NaN)
  b <- c(-Inf, Inf)
  labels <- "all"
  expect_identical(f(x, b, labels), cut(x, b, labels = labels, include.lowest = TRUE))
})

test_that("Skip label hashing for a one-interval numeric factor", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(labels))) stop("redundant anyDuplicated call")
    base::`anyDuplicated`(x, ...)
  }), parent = environment(f))
  x <- c(-1, 1, 3, 4, NA_real_)
  b <- c(0, 3)
  labels <- "valid"
  expect_identical(f(x, b, labels), cut(x, b, labels = labels, include.lowest = TRUE))
})

test_that("Use ordered endpoint comparisons before scanning for exterior bins", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("max" = function(x, ...) {
    if (identical(substitute(x), quote(x[[1L]]))) stop("redundant max call")
    base::`max`(x, ...)
  }), parent = environment(f))
  x <- rep(c(-1, -4), 900L)
  b <- c(0, 1, 2, 3)
  labels <- as.character(seq_len(length(b) - 1L))
  expect_identical(f(x, b, labels), cut(x, b, labels = labels, include.lowest = TRUE))
})

test_that("Stop constant bin checks when the minimum differs from the first value", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("max" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant max call")
    base::`max`(x, ...)
  }), parent = environment(f))
  x <- rep(c(3, 1, 3), 500L)
  b <- c(0, 2, 4)
  labels <- as.character(seq_len(length(b) - 1L))
  expect_identical(f(x, b, labels), cut(x, b, labels = labels, include.lowest = TRUE))
})

test_that("Reuse the endpoint bin for equal numeric cutoff bounds", {
  f <- .fct_num_cut
  environment(f) <- list2env(list(".bincode" = function(x, ...) {
    if (identical(substitute(x), quote(bounds))) stop("redundant .bincode call")
    base::`.bincode`(x, ...)
  }), parent = environment(f))
  x <- rep(c(2.5, 3, 4), 600L)
  b <- c(0, 2, 4, 6)
  labels <- as.character(seq_len(length(b) - 1L))
  expect_identical(f(x, b, labels), cut(x, b, labels = labels, include.lowest = TRUE))
  x[[200L]] <- 2
  expect_identical(f(x, b, labels), cut(x, b, labels = labels, include.lowest = TRUE))
})

test_that("Use integer label span to rule out strict descending order", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(labels[seq.int(1L, n_labels, length.out = 32L)]))) stop("redundant - call")
    base::`-`(x, ...)
  }), parent = environment(f))
  x <- c(-1:10, 258L, NA_integer_)
  b <- 0:256
  labels <- rep(16:1, each = 16L)
  expect_identical(f(x, b, labels), cut(x, b, labels = labels, include.lowest = TRUE))
})

test_that("Rule out one shared bin when endpoints straddle the first cut", {
  f <- .fct_num_cut
  environment(f) <- list2env(list(".bincode" = function(x, ...) {
    if (identical(substitute(x), quote(x[c(1L, n)]))) stop("redundant .bincode call")
    base::`.bincode`(x, ...)
  }), parent = environment(f))
  x <- rep(c(1, 3, 2, 4), 450L)
  b <- c(-Inf, 1, 3, Inf)
  labels <- as.character(seq_len(length(b) - 1L))
  expect_identical(f(x, b, labels), cut(x, b, labels = labels, include.lowest = TRUE))
})

test_that("Recognize distinct ordered integer cut labels for short dictionaries", {
  f <- .make_break_labels
  environment(f) <- list2env(list("anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(break_text))) stop("redundant anyDuplicated call")
    base::`anyDuplicated`(x, ...)
  }), parent = environment(f))
  b <- 1:200
  expect_identical(f(b), c("below_1", paste(1:199, 2:200, sep = "-"), "above_200"))
})

test_that("Reuse strictly ordered integer labels in small bin dictionaries", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(labels))) stop("redundant anyDuplicated call")
    base::`anyDuplicated`(x, ...)
  }), parent = environment(f))
  x <- c(1, 4, 9, 128, NA_real_)
  b <- 0:100
  labels <- 1:100
  expect_identical(f(x, b, labels), cut(x, b, labels = labels, include.lowest = TRUE))
})

test_that("Check finite pairs of fixed breaks without computing extrema", {
  f <- fct_num
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(breaks))) stop("redundant min call")
    base::`min`(x, ...)
  }), parent = environment(f))
  x <- c(1, 2, 5, NA)
  expect_identical(f(x, breaks = c(1, 3)), fct_num(x, breaks = c(1, 3)))
  expect_error(f(x, breaks = c(1, Inf)), "finite")
})

test_that("Reuse the strict descending comparison for reversed break pairs", {
  f <- fct_num
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(reversed))) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  }), parent = environment(f))
  x <- c(-Inf, 1, 2, 4, Inf)
  expect_identical(f(x, breaks = c(3, 1)), fct_num(x, breaks = c(3, 1)))
})

test_that("Diagnose repeated extreme cut points before building a hash table", {
  f <- fct_num
  environment(f) <- list2env(list("anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(breaks))) stop("redundant anyDuplicated call")
    base::`anyDuplicated`(x, ...)
  }), parent = environment(f))
  expect_error(f(1:4, breaks = c(1, 4:100, 1)), "distinct")
})

test_that("Check missingness only for binning paths that use it", {
  f <- fct_num
  environment(f) <- list2env(list("anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant anyNA call")
    base::`anyNA`(x, ...)
  }), parent = environment(f))
  x <- rep_len(c(1, NA, 3, 7), 4096L)
  expect_identical(f(x, nbins = 3L, type = "equal"), fct_num(x, nbins = 3L, type = "equal"))
})

test_that("Avoid copying double bounds during numeric bin validation", {
  f <- fct_num
  environment(f) <- list2env(list("as.double" = function(x, ...) {
    if (identical(substitute(x), quote(c(min(numeric_x, na.rm = remove_na), max(numeric_x, na.rm = remove_na))))) stop("redundant as.double call")
    base::`as.double`(x, ...)
  }), parent = environment(f))
  x <- c(1.1, 3.2, NA, 7.4)
  expect_identical(f(x, nbins = 2L), fct_num(x, nbins = 2L))
})

test_that("Compute numeric bin magnitudes without allocating an absolute range", {
  f <- fct_num
  environment(f) <- list2env(list("abs" = function(x, ...) {
    if (identical(substitute(x), quote(bounds))) stop("redundant abs call")
    base::`abs`(x, ...)
  }), parent = environment(f))
  x <- c(-6, -2, -1, NA, 4)
  expect_identical(f(x, nbins = 3L), fct_num(x, nbins = 3L))
})

test_that("Bypass full integer range checks when a middle value proves variation", {
  f <- fct_num
  environment(f) <- list2env(list("range" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant range call")
    base::`range`(x, ...)
  }), parent = environment(f))
  x <- c(1L, 1L, 2:2047, 1L)
  expect_identical(f(x, nbins = 3L), fct_num(x, nbins = 3L))
})

test_that("Use plain integer extrema for compact quantile histograms", {
  f <- fct_num
  environment(f) <- list2env(list("range" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant range call")
    base::`range`(x, ...)
  }), parent = environment(f))
  x <- rep_len(1:23, 6000L)
  expect_identical(f(x, nbins = 3L), fct_num(x, nbins = 3L))
})

test_that("Detect a missing last observation before scanning a single interval", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant anyNA call")
    base::`anyNA`(x, ...)
  }), parent = environment(f))
  x <- c(1:4096, NA_integer_)
  b <- c(-Inf, Inf)
  labels <- "all"
  expect_identical(f(x, b, labels), cut(x, b, labels = labels, include.lowest = TRUE))
})

test_that("Use a middle observation to rule out one-sided binary cuts", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("max" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant max call")
    base::`max`(x, ...)
  }), parent = environment(f))
  x <- c(0, rep(1, 2048), 0)
  b <- c(-Inf, 0, Inf)
  labels <- c("a", "b")
  expect_identical(f(x, b, labels), cut(x, b, labels = labels, include.lowest = TRUE))
})

test_that("Rule out a shared top interval from an interior observation", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant min call")
    base::`min`(x, ...)
  }), parent = environment(f))
  x <- c(6, rep(0, 2048), 7)
  b <- c(-Inf, 1, 3, 5, Inf)
  labels <- letters[1:4]
  expect_identical(f(x, b, labels), cut(x, b, labels = labels, include.lowest = TRUE))
})

test_that("Reject constant numeric samples from an interior value before reducing them", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant min call")
    base::`min`(x, ...)
  }), parent = environment(f))
  x <- c(2, rep(9, 3000), 2)
  b <- c(1, 3, 8)
  labels <- letters[1:2]
  expect_identical(f(x, b, labels), cut(x, b, labels = labels, include.lowest = TRUE))
})

test_that("Screen exterior ranges against a middle value before scanning", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("max" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant max call")
    base::`max`(x, ...)
  }), parent = environment(f))
  x <- c(-2, rep(2, 3000), -3)
  b <- c(1, 3, 8)
  labels <- letters[1:2]
  expect_identical(f(x, b, labels), cut(x, b, labels = labels, include.lowest = TRUE))
})

test_that("Bypass lower extrema for an unbounded first interval", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant min call")
    base::`min`(x, ...)
  }), parent = environment(f))
  x <- c(-1, rep(8, 2048), 0)
  b <- c(-Inf, 1, 3, Inf)
  labels <- letters[1:3]
  expect_identical(f(x, b, labels), cut(x, b, labels = labels, include.lowest = TRUE))
})

test_that("Skip shared-bin probes when the outer split separates the endpoints", {
  f <- .fct_num_cut
  environment(f) <- list2env(list(".bincode" = function(x, ...) {
    if (identical(substitute(x), quote(x[c(1L, n)]))) stop("redundant .bincode call")
    base::`.bincode`(x, ...)
  }), parent = environment(f))
  x <- 2:4097
  b <- c(-Inf, 1, 10, Inf)
  labels <- letters[1:3]
  expect_identical(f(x, b, labels), cut(x, b, labels = labels, include.lowest = TRUE))
})

test_that("Exclude nonconstant runs with matching endpoints from ascending bin scans", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  }), parent = environment(f))
  x <- c(2, rep_len(1:4, 9000L), 2)
  b <- c(0, 1, 3, 6)
  labels <- letters[1:3]
  expect_identical(f(x, b, labels), cut(x, b, labels = labels, include.lowest = TRUE))
})

test_that("Rule out impossible integer label spans before checking strict order", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(labels))) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  }), parent = environment(f))
  x <- 1:3
  b <- 0:4
  labels <- c(1L, 2L, 2L, 3L)
  expect_identical(f(x, b, labels), cut(x, b, labels = labels, include.lowest = TRUE))
})

test_that("Check for equal label endpoints before a long ascending character scan", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(labels))) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  }), parent = environment(f))
  x <- 1:200
  b <- 0:200
  labels <- rep("same", 200L)
  expect_identical(f(x, b, labels), cut(x, b, labels = labels, include.lowest = TRUE))
})

test_that("Use known repeated label endpoints to avoid duplicate hashing", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(labels))) stop("redundant anyDuplicated call")
    base::`anyDuplicated`(x, ...)
  }), parent = environment(f))
  x <- 1:3
  b <- 0:3
  labels <- c("A", "B", "A")
  expect_identical(f(x, b, labels), cut(x, b, labels = labels, include.lowest = TRUE))
})

test_that("Check the middle value before scanning a proposed lowest interval", {
  f <- .fct_num_cut
  environment(f) <- list2env(list("max" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant max call")
    base::`max`(x, ...)
  }), parent = environment(f))
  x <- c(1, 2:4096, 0)
  b <- c(-Inf, 1, 34, Inf)
  labels <- letters[1:3]
  expect_identical(f(x, b, labels), cut(x, b, labels = labels, include.lowest = TRUE))
})

test_that("Use the final pair to prove variation in incomplete integer quantiles", {
  f <- fct_num
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant min call")
    base::`min`(x, ...)
  }), parent = environment(f))
  x <- c(NA_integer_, 1:100)
  expect_identical(f(x, nbins = 4L), fct_num(x, nbins = 4L))
})

test_that("Exclude wide integer histograms using a distant middle observation", {
  f <- fct_num
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant min call")
    base::`min`(x, ...)
  }), parent = environment(f))
  x <- c(1L, 2:5000, 1L)
  expect_identical(f(x, nbins = 4L), fct_num(x, nbins = 4L))
})

test_that("Use the declared binning default without matching an omitted argument", {
  x <- c(4, 1, 2, 3, NA)
  expect_identical(fct_num(x, nbins = 2), factor(c("high", "low", "low", "high", NA), levels = c("low", "high")))
})

test_that("Accept increasing threshold pairs using their endpoint comparison", {
  x <- c(NA, -Inf, 0, 2, 3, Inf)
  expect_identical(as.integer(fct_num(x, c(0, 2))), c(NA_integer_, 1L, 1L, 2L, 3L, 3L))
})

test_that("Reverse short descending cut dictionaries before considering general sorting", {
  x <- c(NA, 6:1, 0, Inf)
  expect_identical(fct_num(x, 5:1), cut(x, c(-Inf, 1:5, Inf), labels = c("below_1", "1-2", "2-3", "3-4", "4-5", "above_5")))
})

test_that("Check two formatted thresholds directly for a precision collision", {
  b <- c(1, 1 + 1e-15)
  f <- fct_num(c(b, 2), b)
  expect_identical(as.integer(f), 1:3)
  expect_identical(levels(f)[[2L]], paste(sprintf("%.17g", b), collapse = "-"))
})

test_that("Format the sole interior interval without slicing both threshold vectors", {
  expect_identical(levels(fct_num(1:4, c(a = -2, b = 2))),
                   c("below_-2", "-2-2", "above_2"))
})

test_that("Resolve a distinct pair of interval labels without hashing", {
  x <- c(-Inf, 0, 1, NA, Inf)
  out <- fct_num(x, 0, labels = c("L", "H"))
  expect_identical(out, cut(x, c(-Inf, 0, Inf), labels = c("L", "H"), include.lowest = TRUE))
})

test_that("Collapse repeated interval labels by recoding the dictionary only", {
  x <- c(-Inf, 0, 1, 2, Inf, NA, NaN)
  for (labels in list(c("x", "y", "x"), c(NA, "x", NA), c("x", NA, "y"))) {
    expect_identical(fct_num(x, c(0, 1), labels),
                     cut(x, c(-Inf, 0, 1, Inf), labels = labels, include.lowest = TRUE))
  }
})

test_that("Keep bin codes unchanged for distinct labels containing a missing level", {
  x <- c(-1, 0, 1, 2, NA)
  out <- fct_num(x, 0, c(NA, "above"))
  expect_identical(levels(out), c(NA_character_, "above"))
  expect_identical(as.integer(out), c(1L, 1L, 2L, 2L, NA_integer_))
})

test_that("Generate quantile probabilities directly for the validated numeric bin count", {
  x <- c(0:100, NA_integer_)
  p <- stats::quantile(x, seq(0, 1, length.out = 8), na.rm = TRUE)
  expect_identical(fct_num(x, nbins = 7), cut(x, p, labels = paste0("g", 1:7), include.lowest = TRUE))
})

test_that("Sequence plain equal-width cut points without generic dispatch", {
  x <- c(-4:5, NA)
  expect_identical(fct_num(x, nbins = 3, type = "equal"),
                   cut(x, seq(-4, 5, length.out = 4), labels = c("low", "middle", "high"), include.lowest = TRUE))
})

test_that("Read type seven ranks directly for medium ordered samples", {
  x <- seq(-9.5, 5.4, length.out = 252)
  p <- stats::quantile(x, seq(0, 1, length.out = 5L), na.rm = TRUE, names = FALSE)
  expected <- cut(x, p, labels = c("low", "medium", "high", "very_high"), include.lowest = TRUE)
  expect_identical(fct_num(x, nbins = 4L), expected)
})

test_that("Reuse observed rows across gaps in ordered quantile columns", {
  x <- seq(-4, 7, length.out = 2048L)
  x[seq(1L, 2048L, 7L)] <- NA_real_
  p <- stats::quantile(x, seq(0, 1, length.out = 5L), na.rm = TRUE, names = FALSE)
  expected <- cut(x, p, labels = c("low", "medium", "high", "very_high"), include.lowest = TRUE)
  expect_identical(fct_num(x, nbins = 4L), expected)
})

test_that("Count compact integer quantiles for intermediate sample sizes", {
  x <- rep(c(1:20, NA_integer_), 64L)
  p <- stats::quantile(x, seq(0, 1, length.out = 5L), na.rm = TRUE, names = FALSE)
  expected <- cut(x, p, labels = c("low", "medium", "high", "very_high"), include.lowest = TRUE)
  expect_identical(fct_num(x, nbins = 4L), expected)
})

test_that("Use exact counts for intermediate whole-number double samples", {
  x <- rep(as.double(11:50), 50L)
  p <- stats::quantile(x, seq(0, 1, length.out = 5L), na.rm = TRUE, names = FALSE)
  expected <- cut(x, p, labels = c("low", "medium", "high", "very_high"), include.lowest = TRUE)
  expect_identical(fct_num(x, nbins = 4L), expected)
})

test_that("Read repeated fractional observations from cumulative counts for many quantiles", {
  x <- rep(c(rev(1:100) / 7, NA), 80)
  p <- stats::quantile(x, seq(0, 1, length.out = 17), na.rm = TRUE)
  expected <- cut(x, p, labels = paste0("g", 1:16), include.lowest = TRUE)
  expect_identical(fct_num(x, nbins = 16), expected)
})

test_that("Avoid an extra missingness pass for finite strictly ordered quantile breaks", {
  x <- seq_len(1001L)
  p <- stats::quantile(x, seq(0, 1, length.out = 5L), na.rm = TRUE, names = FALSE)
  expected <- cut(x, p, labels = c("low", "medium", "high", "very_high"), include.lowest = TRUE)
  expect_identical(fct_num(x, nbins = 4L), expected)
})

test_that("Reuse numeric tied quantiles without stripping absent names", {
  x <- rep(c(3.25, 7.5, 9.75), each = 10)
  p <- c(0.01, 0.40, 0.95)
  expect_identical(.ordered_type_seven(length(x), p, function(i) x[i]),
                   stats::quantile(x, p, names = FALSE))
})
