test_that("named vectors cannot change paste or order controls", {
  a <- factor(c("M", "F", "M"), levels = c("M", "F"))
  b <- factor(c("old", "young", "young"), levels = c("young", "old"))
  expected <- factor(c("M & old", "F & young", "M & young"),
                     levels = c("M & young", "M & old", "F & young"))

  for (nm in c("collapse", "recycle0", "na.last", "decreasing", "method")) {
    inputs <- stats::setNames(list(a, b), c("a", nm))
    expect_identical(do.call(fct_to_combine, inputs), expected)
    expect_identical(rlang::exec(fct_to_combine, !!!inputs), expected)
    data <- as.data.frame(inputs)
    data[["combined"]] <- do.call(fct_to_combine, c(inputs, list(sep = " & ")))
    expect_identical(data[["combined"]], expected)
  }

  data <- data.frame(a = a, sep = b)
  expect_identical(fct_to_combine(data, c("a", "sep"))[["a_sep"]], expected)
})

test_that("rowwise combinations rebuild replaced grouping keys", {
  data <- dplyr::rowwise(tibble::tibble(g = c("a", "a", "b"),
                                       b = c("x", "y", "x"), value = 1:3), g)
  original <- data
  result <- fct_to_combine(data, c("g", "b"), var_name = "g")
  expect_s3_class(result, "rowwise_df")
  expect_identical(dplyr::group_vars(result), "g")
  expect_identical(as.character(dplyr::group_keys(result)$g), as.character(result$g))
  summary <- dplyr::summarise(result, total = sum(value), .groups = "drop")
  expect_identical(as.character(summary$g), as.character(result$g))
  expect_identical(summary$total, 1:3)
  added <- fct_to_combine(data, c("g", "b"), var_name = "combined")
  expect_identical(dplyr::group_keys(added), dplyr::group_keys(data))
  expect_identical(data, original)
})

test_that("factor combination string controls reject arrays", {
  d <- data.frame(a = c("M", "F"), b = c("old", "young"))
  expect_error(fct_to_combine(d$a, d$b, sep = matrix("/")), "sep")
  expect_error(fct_to_combine(d, c("a", "b"), var_name = matrix("combined")), "var_name")
  expect_identical(names(d), c("a", "b"))
})

test_that("combination controls are validated before changing data", {
  data <- data.frame(a = c("M", "F"), b = c("old", "young"))
  for (sep in list(NA_character_, c("/", "|"), character(), 1, list("/"))) {
    expect_error(fct_to_combine(data$a, data$b, sep = sep),
                 "sep.*single.*string")
  }
  for (nm in list("", NA_character_, c("x", "y"), 1, list("x"))) {
    expect_error(fct_to_combine(data, c("a", "b"), var_name = nm),
                 "var_name.*single.*non-empty")
  }
  for (vars in list(c("a", "a"), c("a", NA), c("a", ""))) {
    expect_error(fct_to_combine(data, vars), "vars.*unique.*non-empty")
  }
  expect_error(fct_to_combine(data, c("a", "b"), var_namx = "group"),
               "must be empty")
  duplicated_names <- data
  names(duplicated_names) <- c("a", "a")
  expect_error(fct_to_combine(duplicated_names, c("a", "b")), "not found")
  duplicated_names$c <- c("X", "Y")
  expect_error(fct_to_combine(duplicated_names, c("a", "c")), "unique.*data")
  expect_identical(as.character(fct_to_combine(data$a, data$b, sep = "")),
                   c("Mold", "Fyoung"))
  expect_identical(fct_to_combine(data, c("a", "b"), var_name = "a")$a,
                   fct_to_combine(data$a, data$b))
})

test_that("combination inputs are one-dimensional atomic vectors", {
  for (x in list(matrix(1:4, 2), array(1:4, c(2, 1, 2)), list(1, 2))) {
    expect_error(fct_to_combine(x, x), "one-dimensional atomic vectors")
  }
  expect_error(fct_to_combine(matrix(c("a", "b"), 1)),
               "one-dimensional atomic vectors")
  expect_error(fct_to_combine(1:2, 1:3), "same length")
  expect_identical(fct_to_combine(character(), character()), factor(character()))
  x <- as.Date(c("2020-01-01", "2020-01-02"))
  expect_identical(as.character(fct_to_combine(x, c("A", "B"))),
                   c("2020-01-01 & A", "2020-01-02 & B"))
})

test_that("combination inputs reject implicit Duration and Period conversion", {
  skip_if_not_installed("lubridate")
  for (x in list(lubridate::dseconds(c(1, 2, NA)), lubridate::seconds(c(1, 2, NA)))) {
    original <- x
    expect_error(fct_to_combine(x, rep("A", 3)), "Duration.*Period.*convert.*unit")
    expect_error(fct_to_combine(data.frame(time = x, g = "A"), c("time", "g")),
                 "Duration.*Period.*convert.*unit")
    expect_identical(as.character(fct_to_combine(as.numeric(x), rep("A", 3))),
                     c("1 & A", "2 & A", NA_character_))
    expect_identical(x, original)
  }
})

test_that("missing inputs propagate without consuming the literal NA category", {
  a <- factor(c(NA, "NA", "A", "A"), levels = c("NA", "A"))
  b <- c("X", "X", NA, "Y")
  expected <- factor(c(NA, "NA & X", NA, "A & Y"),
                     levels = c("NA & X", "A & Y"))
  expect_identical(fct_to_combine(a, b), expected)
  expect_identical(fct_to_combine(data.frame(a, b), c("a", "b"))$a_b, expected)
  expect_identical(is.na(fct_to_combine(c(1, NA, NaN), rep("X", 3))),
                   c(FALSE, TRUE, TRUE))
  expect_identical(fct_to_combine(c(NA, NA), c("A", "B")),
                   factor(c(NA_character_, NA_character_)))
})

test_that("SPSS missing codes and ranges propagate", {
  skip_if_not_installed("haven")
  x <- haven::labelled_spss(c(1, 9, 90, 95, NA, NaN),
                           na_values = 9, na_range = c(90, 99))
  expect_identical(is.na(fct_to_combine(x, rep("X", 6))),
                   c(FALSE, TRUE, TRUE, TRUE, TRUE, TRUE))
  expect_identical(levels(fct_to_combine(x, rep("X", 6))), "1 & X")
  x <- haven::labelled(c(1, haven::tagged_na("a"), NA))
  expect_identical(is.na(fct_to_combine(x, rep("X", 3))), c(FALSE, TRUE, TRUE))
})

test_that("integer64 labels and missing values retain their meaning", {
  skip_if_not_installed("bit64")
  x <- bit64::as.integer64(c("9007199254740993", "9007199254740994", NA))
  expect_identical(as.character(fct_to_combine(x, rep("X", 3))),
                   c("9007199254740993 & X", "9007199254740994 & X", NA))
})

test_that("integer64 combinations use exact ordering across the supported range", {
  skip_if_not_installed("bit64")
  sorted <- c("-9223372036854775807", "-9223372036854775806",
              "-9223372036854775805", "-4611686018427387904",
              "-9007199254740994", "-9007199254740993", "-1", "0", "1",
              "9007199254740993", "9223372036854775806", "9223372036854775807")
  rows <- c(12L, 2L, 8L, 1L, 4L, 5L, 6L, 10L, 11L, 3L, 7L, 9L, 2L, NA, 1L)
  labels <- sorted[rows]
  x <- bit64::as.integer64(labels)
  before <- x
  expected <- factor(ifelse(is.na(labels), NA_character_, paste(labels, "X", sep = " & ")),
                     levels = paste(sorted, "X", sep = " & "))

  expect_identical(fct_to_combine(x), factor(labels, levels = sorted))
  expect_identical(fct_to_combine(x, rep("X", length(x))), expected)
  reverse_rows <- rev(seq_along(x))
  expect_identical(fct_to_combine(x[reverse_rows], rep("X", length(x))),
                   expected[reverse_rows])
  expect_identical(fct_to_combine(x[0], character()), factor(character()))
  expect_identical(fct_to_combine(x[is.na(x)], "X"), factor(NA_character_))
  expect_identical(x, before)
})

test_that("integer64 ordering reaches data-frame and data-mask call paths", {
  skip_if_not_installed("bit64")
  labels <- c("-1", "-9223372036854775806", "-9223372036854775807",
              "-9223372036854775806", "-9223372036854775807", NA,
              "9223372036854775807", "0")
  data <- data.frame(value = bit64::as.integer64(labels),
                     group = factor(c("A", "A", "A", "B", "B", "A", "B", NA),
                                    levels = c("B", "A")))
  before <- data
  expected <- factor(c("-1 & A", "-9223372036854775806 & A",
                       "-9223372036854775807 & A", "-9223372036854775806 & B",
                       "-9223372036854775807 & B", NA, "9223372036854775807 & B", NA),
                     levels = c("-9223372036854775807 & B", "-9223372036854775807 & A",
                                "-9223372036854775806 & B", "-9223372036854775806 & A",
                                "-1 & A", "9223372036854775807 & B"))

  expect_identical(fct_to_combine(data$value, data$group), expected)
  expect_identical(fct_to_combine(data, c("value", "group"))$value_group, expected)
  expect_identical(fct_to_combine(data, c("value", "group"), var_name = "value")$value,
                   expected)
  expect_identical(dplyr::mutate(data, g = fct_to_combine(value, group))$g, expected)
  expect_identical(dplyr::mutate(data, g = fct_to_combine(c("value", "group")))$g,
                   expected)
  grouped <- dplyr::group_by(data, group)
  combined <- fct_to_combine(grouped, c("value", "group"), var_name = "g")
  expect_identical(combined$g, expected)
  expect_identical(dplyr::group_data(combined), dplyr::group_data(grouped))
  expect_identical(data, before)

  reversed <- factor(c("A & -1", "A & -9223372036854775806",
                      "A & -9223372036854775807", "B & -9223372036854775806",
                      "B & -9223372036854775807", NA, "B & 9223372036854775807", NA),
                    levels = c("B & -9223372036854775807", "B & -9223372036854775806",
                               "B & 9223372036854775807", "A & -9223372036854775807",
                               "A & -9223372036854775806", "A & -1"))
  expect_identical(fct_to_combine(data$group, data$value), reversed)
})

test_that("distinct tuples cannot silently share a label", {
  a <- c("A & B", "A")
  b <- c("C", "B & C")
  expect_error(fct_to_combine(a, b), "Distinct combinations.*same label")
  expect_error(fct_to_combine(data.frame(a, b), c("a", "b")),
               "Distinct combinations.*same label")
  expect_error(fct_to_combine(c("ab", "a"), c("c", "bc"), sep = ""),
               "Distinct combinations.*same label")
  expect_identical(as.character(fct_to_combine(a, b, sep = " / ")),
                   c("A & B / C", "A / B & C"))
  expect_identical(fct_to_combine(rep("A & B", 3), rep("C", 3)),
                   factor(rep("A & B & C", 3)))
})

test_that("numeric formatting cannot collapse distinct combinations", {
  inputs <- list(
    c(1, 1 + 1e-15),
    c(1e15, 1e15 + 1),
    c(1 + 1i, 1 + (1 + 1e-15) * 1i),
    as.difftime(c(1, 1 + 1e-15), units = "secs"),
    as.Date(c(0, 0.001), origin = "1970-01-01"),
    as.POSIXct(c(1, 1 + 1e-7), origin = "1970-01-01", tz = "UTC")
  )
  for (x in inputs) {
    expect_error(fct_to_combine(x, rep("X", 2)),
                 "Distinct combinations.*same label")
    expect_error(fct_to_combine(x), "Distinct combinations.*same label")
    data <- data.frame(value = x, group = "X")
    before <- data
    expect_error(fct_to_combine(data, c("value", "group"), var_name = "value"),
                 "Distinct combinations.*same label")
    expect_identical(data, before)

    labels <- paste(as.character(x), c("B", "A"), sep = " & ")
    expected <- factor(labels, levels = labels)
    expect_identical(fct_to_combine(x, c("B", "A")), expected)
    rows <- c(2, 1, 2)
    expect_identical(fct_to_combine(x[rows], c("A", "B", "A")), expected[rows])
  }
})

test_that("rounded labels respect complete observed tuples in all call paths", {
  x <- c(1 + 1e-15, 1, 1 + 1e-15, NA_real_, NaN)
  data <- data.frame(value = x, group = c("A", "B", "A", "X", "X"))
  expected <- factor(c("1 & A", "1 & B", "1 & A", NA, NA),
                     levels = c("1 & B", "1 & A"))
  expect_identical(fct_to_combine(data$value, data$group), expected)
  expect_identical(fct_to_combine(data, c("value", "group"))$value_group, expected)
  expect_identical(dplyr::mutate(data, g = fct_to_combine(value, group))$g, expected)
  expect_identical(dplyr::mutate(data, g = fct_to_combine(c("value", "group")))$g,
                   expected)
  expect_identical(fct_to_combine(x, c(NA, "X", NA, "X", "X")),
                   factor(c(NA, "1 & X", NA, NA, NA)))
  expect_identical(fct_to_combine(x[c(1, 3)], rep("X", 2)),
                   factor(rep("1 & X", 2)))
  expect_error(fct_to_combine(x[1:3], rep("X", 3)),
               "Distinct combinations.*same label")
  expect_identical(as.character(fct_to_combine(sprintf("%.17g", x[1:3]),
                                              rep("X", 3))),
                   paste(sprintf("%.17g", x[1:3]), "X", sep = " & "))
})

test_that("labelled numeric values retain identity before formatting", {
  skip_if_not_installed("haven")
  for (x in list(haven::labelled(c(1, 1 + 1e-15)),
                 haven::labelled_spss(c(1, 1 + 1e-15), na_values = 99))) {
    expect_error(fct_to_combine(x, rep("X", 2)),
                 "Distinct combinations.*same label")
    expect_identical(fct_to_combine(x, c("B", "A")),
                     factor(c("1 & B", "1 & A"), levels = c("1 & B", "1 & A")))
  }
})

test_that("observed combinations follow input level priority", {
  a <- ordered(c("B", "A", "B", "B"), levels = c("B", "unused", "A"))
  b <- factor(c("X", "Y", "Y", "X"), levels = c("Y", "unused", "X"))
  expected <- factor(c("B & X", "A & Y", "B & Y", "B & X"),
                     levels = c("B & Y", "B & X", "A & Y"))
  expect_identical(fct_to_combine(a, b), expected)
  expect_identical(fct_to_combine(a[4:1], b[4:1]), expected[4:1])
  expect_identical(fct_to_combine(a[0], b[0]), factor(character()))
  expect_identical(fct_to_combine(a[1], b[1]), factor("B & X"))
  names(a) <- letters[1:4]
  expect_identical(fct_to_combine(a, b), expected)
  expect_identical(fct_to_combine(a), factor(c("B", "A", "B", "B"),
                                           levels = c("B", "A")))
})

test_that("data-frame and data-mask paths retain their documented contracts", {
  data <- tibble::tibble(a = factor(c("B", "A", "B"), levels = c("B", "A")),
                         b = factor(c("X", "Y", "Y")))
  expected <- fct_to_combine(data$a, data$b)
  expect_identical(class(fct_to_combine(data, c("a", "b"))), class(data))
  expect_identical(fct_to_combine(data[0, ], c("a", "b"))$a_b, factor(character()))
  expect_identical(dplyr::mutate(data, g = fct_to_combine(a, b))$g, expected)
  cols <- c("a", "b")
  expect_identical(dplyr::mutate(data, g = fct_to_combine(cols))$g, expected)
  grouped <- dplyr::group_by(data, a)
  combined <- fct_to_combine(grouped, cols)
  expect_identical(class(combined), class(grouped))
  expect_identical(dplyr::group_vars(combined), "a")
  expect_identical(combined$a_b, expected)
  expect_identical(as.character(dplyr::mutate(grouped, g = fct_to_combine(a, b))$g),
                   as.character(expected))
  expect_error(dplyr::mutate(grouped, g = fct_to_combine(cols)), "Cannot resolve")
  expect_error(fct_to_combine(c("A", "B")), "Cannot resolve")
})

test_that("data.table writes invalidate changed keys and indices without modifying input", {
  skip_if_not_installed("data.table")
  data <- data.table::data.table(a = c("a", "a", "a", "a", "b"),
                                b = c("Y", "X", "Y", "X", "Z"))
  data.table::setkeyv(data, "a")
  data.table::setindexv(data, "b")
  before <- data.table::copy(data)

  result <- fct_to_combine(data, c("a", "b"), var_name = "a")
  expect_null(data.table::key(result))
  expect_identical(as.character(result$a),
                   c("a & Y", "a & X", "a & Y", "a & X", "b & Z"))
  expect_identical(as.integer(table(result$a)), c(2L, 2L, 1L))
  expect_identical(data, before)
  expect_identical(class(result), class(data))

  result <- fct_to_combine(data, c("a", "b"), var_name = "b")
  expect_false("b" %in% data.table::indices(result))
  expect_identical(data, before)

  result <- fct_to_combine(data, c("a", "b"), var_name = "group")
  expect_identical(data.table::key(result), "a")
  expect_identical(data.table::indices(result), "b")
  expect_identical(as.character(result$group),
                   c("a & Y", "a & X", "a & Y", "a & X", "b & Z"))
  expect_identical(data, before)
})

test_that("column-name shortcuts share data-frame selector validation", {
  data <- data.frame(a = c("B", "A"), b = c("X", "Y"))
  for (cols in list(c("a", "a"), c("a", NA), c("a", ""))) {
    expect_error(dplyr::mutate(data, g = fct_to_combine(cols)),
                 "unique.*non-empty")
  }
  cols <- c(sep = "a", collapse = "b")
  expected <- fct_to_combine(data$a, data$b)
  expect_identical(dplyr::mutate(data, g = fct_to_combine(cols))$g, expected)
  expect_identical(fct_to_combine(data, cols, var_name = "g")$g, expected)
})

test_that("output names must identify an unambiguous column", {
  data <- data.frame(a = c("A", "B"), b = c("X", "Y"),
                     g = 1:2, g = 3:4, check.names = FALSE)
  before <- data
  expect_error(fct_to_combine(data, c("a", "b"), var_name = "g"),
               "Output column name.*ambiguous")
  expect_identical(data, before)
  names(data)[3:4] <- c("a_b", "a_b")
  expect_error(fct_to_combine(data, c("a", "b")),
               "Output column name.*ambiguous")

  result <- fct_to_combine(data, c("a", "b"), var_name = "group")
  expect_identical(result$group, fct_to_combine(data$a, data$b))
  expect_identical(names(result)[c(1, 2, 5)], c("a", "b", "group"))
})

test_that("a named data-frame x dispatches independently of control order", {
  data <- data.frame(a = c("A", "B"), b = c("X", "Y"))
  expected <- fct_to_combine(data, c("a", "b"), var_name = "g", sep = "/")
  controls <- list(vars = c("a", "b"), var_name = "g", sep = "/")
  for (i in 0:3) {
    call <- append(controls, list(x = data), after = i)
    expect_identical(do.call(fct_to_combine, call), expected)
    expect_identical(rlang::exec(fct_to_combine, !!!call), expected)
  }
  expect_identical(fct_to_combine(b = data$b, x = data$a),
                   fct_to_combine(data$b, data$a))
})

test_that("unsupported selector dimensions and raw storage fail explicitly", {
  data <- data.frame(a = c("A", "B"), b = c("X", "Y"))
  for (vars in list(matrix(c("a", "b"), 1), array(c("a", "b"), c(1, 1, 2)))) {
    expect_error(fct_to_combine(data, vars), "vars.*one-dimensional character")
  }
  expect_error(fct_to_combine(as.raw(c(1, 2)), data$b), "Raw vectors.*not supported")
  expect_error(fct_to_combine(raw(), character()), "Raw vectors.*not supported")
})

test_that("whole-data combination retains global level order in grouped frames", {
  data <- tibble::tibble(
    group = c("g1", "g1", "g2", "g2"),
    a = factor(c("B", "B", "A", "A"), levels = c("A", "B")),
    b = factor(c("Y", "X", "X", "Y"), levels = c("X", "Y"))
  )
  grouped <- dplyr::group_by(data, group)
  whole <- fct_to_combine(grouped, c("a", "b"), var_name = "z")
  expect_identical(levels(whole$z), c("A & X", "A & Y", "B & X", "B & Y"))
  expect_identical(dplyr::group_data(whole), dplyr::group_data(grouped))
  per_group <- dplyr::mutate(grouped, z = fct_to_combine(a, b))
  expect_identical(as.character(per_group$z), as.character(whole$z))
  expect_identical(levels(per_group$z), c("B & X", "B & Y", "A & X", "A & Y"))
  per_row <- dplyr::mutate(dplyr::rowwise(data), z = fct_to_combine(a, b))
  expect_identical(as.character(per_row$z), as.character(whole$z))
  expect_identical(levels(per_row$z), c("B & Y", "B & X", "A & X", "A & Y"))
})

test_that("missing rows never contribute observed combination levels", {
  a <- factor(c("B", "A", NA, "B", "A"), levels = c("B", "A"))
  b <- factor(c(NA, "Y", "X", "X", NA), levels = c("Y", "X"))
  expected <- factor(c(NA, "A & Y", NA, "B & X", NA),
                     levels = c("B & X", "A & Y"))
  expect_identical(fct_to_combine(a, b), expected)
  expect_identical(fct_to_combine(factor(rep(NA_character_, 5)), factor(1:5)),
                   factor(rep(NA_character_, 5)))
})

test_that("explicit missing levels remain distinct from missing codes", {
  a <- factor(c(NA, "A", NA), exclude = NULL)
  is.na(a) <- c(FALSE, FALSE, TRUE)
  expect_identical(is.na(a), c(FALSE, FALSE, TRUE))
  expect_identical(fct_to_combine(a, rep("X", 3)),
                   factor(c("NA & X", "A & X", NA),
                          levels = c("A & X", "NA & X")))
  expect_identical(fct_to_combine(a, rep(NA_character_, 3)),
                   factor(rep(NA_character_, 3)))
  expect_error(fct_to_combine(factor(c(NA, "NA"), exclude = NULL), rep("X", 2)),
               "Distinct combinations.*same label")
})

test_that("all missing plain combinations skip unrelated value encoding", {
  original <- vctrs::vec_unique
  calls <- 0L
  local_mocked_bindings(vec_unique = function(...) {
    calls <<- calls + 1L
    original(...)
  }, .package = "vctrs")
  n <- 10000L
  actual <- fct_to_combine(rep(NA_real_, n), seq_len(n))
  expect_identical(calls, 0L)
  expect_identical(actual, structure(rep(NA_integer_, n), levels = character(), class = "factor"))
  expect_error(fct_to_combine(as.raw(1:2), c(NA, NA)), "Raw vectors")
  expect_error(fct_to_combine(matrix(1:2), c(NA, NA)), "one-dimensional")
})

test_that("complete factor combinations avoid full missing masks", {
  a <- rep(c("x", "y"), 1000L)
  b <- rep(c(1L, 1L, 2L, 2L), 500L)
  fn <- fct_to_combine.default
  env <- new.env(parent = environment(fn))
  examined <- 0L
  env$is.na <- function(x) {
    if (length(x) == length(a)) examined <<- examined + 1L
    base::is.na(x)
  }
  environment(fn) <- env
  combined <- fn(a, b)
  expect_identical(examined, 0L)
  expect_identical(as.character(combined), paste(a, b, sep = " & "))
  b[2L] <- NA_integer_
  expect_identical(is.na(fn(a, b)), is.na(b))
})

test_that("sparse factor combinations inspect only incomplete inputs", {
  a <- rep(c("east", "west"), 1000L)
  b <- rep(1:4, 500L)
  b[c(3L, 127L)] <- NA_integer_
  flag <- rep(c(TRUE, FALSE, FALSE, TRUE), 500L)
  fn <- fct_to_combine.default
  env <- new.env(parent = environment(fn))
  scanned <- 0L
  env$is.na <- function(x) {
    if (length(x) == length(a)) scanned <<- scanned + 1L
    base::is.na(x)
  }
  environment(fn) <- env
  actual <- fn(a, b, flag)
  expected <- paste(a, b, flag, sep = " & ")
  expected[is.na(b)] <- NA_character_
  expect_identical(scanned, 1L)
  expect_identical(as.character(actual), expected)
  expect_identical(fn(c(NA, 1), c(2, NA)), factor(rep(NA_character_, 2L)))
})

test_that("combined factor codes use a direct group permutation", {
  a <- factor(rep(c("B", "A", NA, "B"), 200L), levels = c("A", "B"))
  b <- rep(c(1L, 3L, 4L, 2L), 200L)
  fn <- fct_to_combine.default
  env <- new.env(parent = environment(fn))
  env$match <- function(x, table, ...) {
    if (is.integer(x) && length(x) > 500L) stop("rehashed all row codes")
    base::match(x, table, ...)
  }
  environment(fn) <- env
  expect_identical(fn(a, b), fct_to_combine(a, b))
  expect_identical(fn(droplevels(a[!is.na(a)]), b[!is.na(a)]),
                   fct_to_combine(droplevels(a[!is.na(a)]), b[!is.na(a)]))
})

test_that("plain combination encodes only the complete observations", {
  a <- c(10, 20, 10, NA, NA, 30, NA, NA)
  b <- c("one", "one", "two", "unused", "extra", NA, "extra", "never")
  reference <- fct_to_combine(a, b)
  unique <- vctrs::vec_unique
  local_mocked_bindings(vec_unique = function(x, ...) {
    if (is.double(x) && length(x) == length(a)) stop("encoded discarded observations")
    unique(x, ...)
  }, .package = "vctrs")
  result <- fct_to_combine(a, b)
  expect_identical(result, reference)
  expect_identical(levels(result), c("10 & one", "10 & two", "20 & one"))
})

test_that("factor combinations encode ordinary categories only on complete rows", {
  a <- ordered(rep(c("b", NA, "a", "b"), 40L), levels = c("b", "a", "unused"))
  b <- factor(rep(c(NA, "y", "x", "x"), 40L), levels = c("y", "x", NA), exclude = NULL)
  x <- rep(c(1L, 2L, NA_integer_, 3L), 40L)
  fn <- fct_to_combine.default
  env <- new.env(parent = environment(fn))
  env$as.integer <- function(x, ...) {
    if (is.factor(x) && length(x) == length(a)) stop("encoded every factor row")
    base::as.integer(x, ...)
  }
  environment(fn) <- env
  expect_identical(fn(a, b, x), fct_to_combine(a, b, x))
  expect_true(is.na(fn(a, b, x)[2L]))
  expect_identical(as.character(fn(a, b, x)[1L]), "b & NA & 1")
})

test_that("one factor combines without a row dictionary", {
  x <- structure(c(4L, 2L, NA_integer_, 3L, 4L, 2L),
    levels = c("unused", "", NA_character_, "b"), class = c("ordered", "factor"))
  names(x) <- letters[1:6]
  expected <- fct_to_combine(x)
  fn <- fct_to_combine.default
  testthat::local_mocked_bindings(vec_group_id = function(...) {
    stop("built a row dictionary for one factor")
  }, .package = "vctrs")
  expect_identical(fn(x), expected)
  expect_identical(levels(expected), c("", "NA", "b"))
  expect_identical(fn(x[FALSE]), factor(character()))
  attr(x, "levels") <- c("unused", "", NA_character_, "NA")
  expect_error(fn(x), "Distinct combinations")
})

test_that("identical combined columns do not copy a data table", {
  skip_if_not_installed("data.table")
  d <- data.table::data.table(a = factor(c("A", "B", "A")), b = c("x", "y", "x"))
  d <- fct_to_combine(d, c("a", "b"))
  native <- data.table::copy
  testthat::local_mocked_bindings(copy = function(x, ...) {
    if (identical(x, d)) stop("copied a complete combined data table")
    native(x, ...)
  }, .package = "data.table")
  expect_identical(fct_to_combine(d, c("a", "b")), d)
})

test_that("single sparse factors combine from observed code tallies", {
  x <- structure(c(1L, 3L, 1L, 2L, NA_integer_), levels =
    c("a", NA, "b", paste0("unused", seq_len(20000))), class = c("ordered", "factor"))
  expected <- fct_to_combine(x)
  group <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    stop("grouped sparse single-factor codes through the generic fallback")
  }, .package = "vctrs")
  expect_identical(fct_to_combine(x), expected)
  expect_identical(fct_to_combine(factor(character(), levels = letters)),
    structure(integer(), levels = character(), class = "factor"))
})

test_that("factor combination reuses the row codes from its tally", {
  x <- structure(c(2L, 1L, NA_integer_, 2L), levels = c("B", "A", "unused"),
    class = c("ordered", "factor"))
  expected <- fct_to_combine(x)
  fn <- fct_to_combine.default
  environment(fn) <- list2env(list(as.integer = function(x, ...) {
    if (is.factor(x)) stop("factor row codes decoded again")
    base::as.integer(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(x), expected)
  expect_identical(.factor_tally(x)$row_codes, as.integer(x))
})

test_that("combining a single fully observed factor reuses its codes", {
  x <- ordered(rep(c("b", NA, "a"), 400L), levels = c("a", "b"))
  fn <- fct_to_combine.default
  env <- new.env(parent = environment(fn))
  env$match <- function(x, table, ...) {
    if (length(x) >= 100L) stop("rematched fully observed factor codes")
    base::match(x, table, ...)
  }
  environment(fn) <- env
  expect_identical(fn(x), fct_to_combine(x))
})

test_that("mixed factor combination types skip complete ordinary masks", {
  input <- rep(c("x", "b"), 130L)
  time <- as.Date("2001-01-01") + rep(c(0, 1, NA), length.out = length(input))
  expected <- fct_to_combine(time, input)
  fn <- fct_to_combine.default
  env <- new.env(parent = environment(fn))
  env$is.na <- function(x) {
    if (identical(x, input)) stop("built missing mask for a complete combination column")
    base::is.na(x)
  }
  environment(fn) <- env
  expect_identical(fn(time, input), expected)
})

test_that("distinct factor combinations reuse their row positions", {
  a <- factor(rep(rev(letters[1:8]), 6L))
  b <- rep(6:1, each = 8L)
  fn <- fct_to_combine.default
  env <- new.env(parent = environment(fn))
  env$match <- function(x, table, ...) {
    if (identical(substitute(table), quote(ids))) stop("matched every distinct combination back to its row")
    base::match(x, table, ...)
  }
  environment(fn) <- env
  out <- fn(a, b, sep = ":")
  expect_identical(out, fct_to_combine(a, b, sep = ":"))
  expect_identical(as.character(out), paste(a, b, sep = ":"))
  expect_identical(levels(out), as.vector(t(outer(letters[1:8], 1:6, paste, sep = ":"))))
})

test_that("plain combination columns avoid a second value dictionary lookup", {
  x <- rep(c(-4L, 9L, 2L, 9L, NA_integer_), 1024L)
  y <- rep(c("z", "a", "", "B", "z"), 1024L)
  z <- rep(c(FALSE, TRUE), 2560L)
  expected <- fct_to_combine(x, y, z, sep = "|")
  expected_missing <- fct_to_combine(x, y, I(z), sep = "|")
  original <- vctrs::vec_match
  local_mocked_bindings(vec_match = function(needles, haystack, ...) {
    if (!is.object(needles) && length(needles) > 3000L && (is.integer(needles) || is.logical(needles)))
      stop("matched all plain combination values after obtaining their keys")
    original(needles, haystack, ...)
  }, .package = "vctrs")
  expect_identical(fct_to_combine(x, y, z, sep = "|"), expected)
  expect_identical(fct_to_combine(x, y, I(z), sep = "|"), expected_missing)
  expect_identical(as.character(fct_to_combine(c(-.Machine$integer.max, 2L, .Machine$integer.max),
                                               c(TRUE, TRUE, NA))),
                   c("-2147483647 & TRUE", "2 & TRUE", NA_character_))
})

test_that("ordered factor combinations retain their counting codes", {
  x <- factor(c("b", "b", "a", "a", NA), levels = c("b", "a"))
  y <- factor(c("z", "z", "z", "y", "y"), levels = c("z", "y"))
  fn <- fct_to_combine.default
  environment(fn) <- list2env(list(integer = function(length = 0L) {
    if (identical(substitute(length), quote(length(ord))) &&
        !is.unsorted(get("ord", envir = parent.frame())))
      stop("allocated an inverse permutation for already ordered combinations")
    base::integer(length)
  }), parent = environment(fn))
  expect_identical(fn(x, y), fct_to_combine(x, y))
  expect_identical(as.character(fn(x, y)), c("b & z", "b & z", "a & z", "a & y", NA_character_))
  expect_identical(fn(rev(x), rev(y)), fct_to_combine(rev(x), rev(y)))
})

test_that("all distinct factor tuples sort without gathering complete columns", {
  a <- factor(rep(c("c", "b", "a"), 4L))
  b <- rep(4:1, each = 3L)
  f <- fct_to_combine.default
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(v)) && identical(substitute(i), quote(first)) &&
        identical(i, seq_along(x))) stop("gathered every distinct combination code before sorting")
    base::"["(x, i, ...)
  }), parent = environment(f))
  expect_identical(f(a, b), fct_to_combine(a, b))
  expect_identical(f(c(a, a), c(b, b)), fct_to_combine(c(a, a), c(b, b)))
})

test_that("factor combination keeps sorted ordinary value dictionaries", {
  a <- rep(c("a", "b", "c"), each = 5L)
  b <- rep(c(1.1, 4.4, 7.7, 8.8, 9.9), 3L)
  f <- fct_to_combine.default
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(values)) && identical(substitute(i), quote(ord)) &&
        !is.object(x) && identical(i, seq_along(x)))
      stop("gathered an already sorted combination value dictionary")
    base::"["(x, i, ...)
  }), parent = environment(f))
  expect_identical(f(a, b), fct_to_combine(a, b))
  expect_identical(f(rev(a), rev(b)), fct_to_combine(rev(a), rev(b)))
})

test_that("single factor combinations reuse the fully observed level dictionary", {
  x <- ordered(rep(c("b", NA, "a"), 10L), levels = c("a", "b"))
  fn <- fct_to_combine.default
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(levels(x))) && identical(substitute(i), quote(observed)))
      stop("sliced a complete combined factor level dictionary")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(fn))
  expect_identical(fn(x), fct_to_combine(x))
  na_level <- addNA(x)
  expect_identical(fn(na_level), fct_to_combine(na_level))
})

test_that("character combination columns retain character grouping codes", {
  x <- c("z", "beta", "alpha", "alpha", NA)
  y <- c(1L, 2L, 1L, 2L, 1L)
  expected <- fct_to_combine(x, y)
  original <- vctrs::vec_match
  local_mocked_bindings(vec_match = function(needles, haystack, ...) {
    if (identical(needles, x[!is.na(x)]) && is.character(haystack))
      stop("rematched an ordinary character combination column")
    original(needles, haystack, ...)
  }, .package = "vctrs")
  expect_identical(fct_to_combine(x, y), expected)
  expect_identical(as.character(expected), c("z & 1", "beta & 2", "alpha & 1", "alpha & 2", NA))
})

test_that("single input combination can group its codes without a frame", {
  d <- c(2, 1, NA_real_, 3, 1, 2)
  expected <- fct_to_combine(d)
  original <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x) {
    if (is.data.frame(x) && identical(names(x), "v1"))
      stop("built a frame for a single combination key")
    original(x)
  }, .package = "vctrs")
  expect_identical(fct_to_combine(d), expected)
  expect_identical(levels(expected), c("1", "2", "3"))
})

test_that("ordered character dictionaries keep existing group codes", {
  x <- rep(c("alpha", "epsilon", "zeta"), 1024L)
  f <- fct_to_combine.default
  environment(f) <- list2env(list(integer = function(length = 0L) {
    if (identical(substitute(length), quote(length(order_at))))
      stop("reindexed an already ordered character dictionary")
    base::integer(length)
  }), parent = environment(f))
  result <- f(x, TRUE | seq_along(x) > 2L)
  expect_identical(levels(result), paste(c("alpha", "epsilon", "zeta"), "TRUE", sep = " & "))
  expect_identical(as.integer(result), rep(1:3, 1024L))
})

test_that("factor combinations bound first-row lookup by their unique keys", {
  a <- rep(c("north", "north", "west", "west"), 800L)
  b <- rep(1:2, 1600L)
  fn <- fct_to_combine.default
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(table), quote(ids))) stop("hashed every row to find distinct factor tuples")
    base::match(x, table, ...)
  }), parent = environment(fn))
  expected <- paste(a, b, sep = " / ")
  actual <- fct_to_combine(a[1:4], b[1:4], sep = " / ")
  out <- fn(a, b, sep = " / ")
  expect_identical(levels(out), levels(actual))
  expect_identical(as.character(out), expected)
  expect_identical(fn(rep(TRUE, 12L), rep("a", 12L)), factor(rep("TRUE & a", 12L)))
})

test_that("ordered character combination keys skip a sorting permutation", {
  x <- rep(c("alpha", "beta", "gamma"), 500L)
  fn <- fct_to_combine.default
  environment(fn) <- list2env(list(order = function(...) {
    if (identical(substitute(list(...)), quote(list(values))) && !is.unsorted(...))
      stop("sorted a complete ordered character dictionary")
    base::order(...)
  }), parent = environment(fn))
  expect_identical(fn(x, rep(TRUE, length(x))), fct_to_combine(x, rep(TRUE, length(x))))
  x <- rev(x)
  expect_identical(fn(x, rep(TRUE, length(x))), fct_to_combine(x, rep(TRUE, length(x))))
})

test_that("factor combination lengths are checked without allocating a dictionary", {
  fn <- fct_to_combine.default
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(lens))) stop("hashed all combination input lengths")
    base::unique(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(1:3, c(TRUE, TRUE, FALSE)), fct_to_combine(1:3, c(TRUE, TRUE, FALSE)))
  expect_error(fn(1:3, c(TRUE, FALSE)), "same length")
  expect_length(fn(integer(), logical()), 0L)
})

test_that("named factor groups do not build an unnamed index when all keys are supplied", {
  fn <- fct_to_group
  environment(fn) <- list2env(list("which" = function(x, ...) {
    if (identical(substitute(x), quote(is.na(cur_names) | cur_names == ""))) stop("unexpected which in fct_to_group")
    base::which(x, ...)
  }), parent = environment(fn))
  x <- factor(c("A", "B", "C", "D"))
  expect_identical(fn(x, list(M = c(1L, 3L), N = 2L)), factor(c("M", "N", "M", "D"), levels = c("M", "N", "D")))
  expect_identical(fn(x, setNames(list(1L, 2L), c(NA, ""))), fct_to_group(x, list(1L, 2L)))
})

test_that("repeated character combinations bound key lookup by the dictionary", {
  fn <- fct_to_combine.default
  environment(fn) <- list2env(list("duplicated" = function(x, ..., nmax = NA_integer_) {
    if (identical(substitute(x), quote(ids)) && length(x) == 1500L && !identical(nmax, attr(x, "n"))) stop("unexpected duplicated in fct_to_combine.default")
    base::duplicated(x, ..., nmax = nmax)
  }), parent = environment(fn))
  x <- rep(c("late", "early", "middle"), 500L)
  y <- factor(rep(c("b", "a"), 750L))
  expect_identical(fn(x, y), fct_to_combine(x, y))
  x[] <- "same"
  expect_identical(fn(x, y), fct_to_combine(x, y))
  expect_identical(levels(fn(x, y)), c("same & a", "same & b"))
})

test_that("complete ordinary combinations skip combining empty masks", {
  fn <- fct_to_combine.default
  environment(fn) <- list2env(list("Reduce" = function(f, x, ...) {
    if (identical(substitute(x), quote(lapply(args[incomplete], is.na))) && !length(x)) stop("unexpected Reduce in fct_to_combine.default")
    base::Reduce(f, x, ...)
  }), parent = environment(fn))
  d <- data.frame(x = rep(LETTERS[1:3], 200L), y = rep(c(TRUE, FALSE), 300L))
  expect_identical(fn(d$x, d$y), fct_to_combine(d$x, d$y))
  d$x[2L] <- NA_character_
  expect_identical(fn(d$x, d$y), fct_to_combine(d$x, d$y))
})

test_that("one observed sparse factor uses its only output code", {
  fn <- fct_to_combine.default
  environment(fn) <- list2env(list("match" = function(x, table, ...) {
    if (identical(substitute(x), quote(tally$row_codes)) && !anyNA(x) && length(table) == 1L) stop("unexpected match in fct_to_combine.default")
    base::match(x, table, ...)
  }), parent = environment(fn))
  x <- factor(rep("live", 170L), levels = c(paste0("unused", 1:400), "live"))
  expect_identical(fn(x), factor(rep("live", 170L)))
  x[1L] <- NA
  expect_identical(fn(x), fct_to_combine(x))
})

test_that("wide combinations resolve source positions once and keep requested order", {
  columns <- as.list(rep(list(c("b", "a", "b")), 1000L))
  names(columns) <- paste0("field", seq_along(columns))
  columns[[8L]] <- factor(c("first", "second", "second"), levels = c("second", "first"))
  d <- as.data.frame(columns)
  names(d)[500:501] <- "unselected"
  vars <- c("field1000", "field8", "field1")
  result <- fct_to_combine(d, vars, var_name = "result")
  expect_identical(result$result, fct_to_combine(d[[1000L]], d[[8L]], d[[1L]]))
  expect_identical(names(d)[500:501], rep("unselected", 2L))
  names(d)[501L] <- "field8"
  expect_error(fct_to_combine(d, vars), "Selected column names must be unique")
})

test_that("two logical factors use a compact ordered lookup with missing rows", {
  a <- setNames(c(TRUE, TRUE, FALSE, NA, FALSE, TRUE), letters[1:6])
  b <- c(FALSE, TRUE, TRUE, TRUE, NA, FALSE)
  ref <- fct_to_combine(factor(a), factor(b), sep = "/")
  local_mocked_bindings(vec_group_id = function(...) {
    stop("hashed two plain logical columns")
  }, .package = "vctrs")
  expect_identical(fct_to_combine(a, b, sep = "/"), ref)
  expect_identical(levels(ref), c("FALSE/TRUE", "TRUE/FALSE", "TRUE/TRUE"))
  expect_identical(which(is.na(ref)), c(4L, 5L))
  expect_identical(fct_to_combine(logical(), logical()), factor(character()))
  expect_identical(levels(fct_to_combine(c(NA, NA), c(TRUE, FALSE))), character())
})

test_that("bounded combination dictionaries retain the order of observed tuples", {
  a <- factor(c("z", "x", "z", NA, "y", "z"), levels = c("z", "x", "y", "unused"))
  b <- c(1L, -3L, 1L, 9L, 1L, -3L)
  z <- c(TRUE, FALSE, NA, TRUE, FALSE, TRUE)
  one <- fct_to_combine(a, b, z, sep = "_")
  many <- fct_to_combine(rep(a, 1000L), rep(b, 1000L), rep(z, 1000L), sep = "_")
  expect_identical(many, rep(one, 1000L))
  collision <- rep(factor(c("x", "x y")), 1000L)
  second <- rep(factor(c("y z", "z")), 1000L)
  expect_error(fct_to_combine(collision, second, sep = " "), "same label")
})

test_that("single-level combinations do not retally their existing codes", {
  actual <- structure(c(1L, NA_integer_, 1L), names = letters[1:3],
                      levels = NA_character_, class = c("ordered", "factor"))
  testthat::local_mocked_bindings(.factor_tally = function(...) {
    stop("unnecessarily tallied one level")
  }, .package = "UtilsR")
  expect_identical(fct_to_combine(actual), factor(c("NA", NA, "NA")))
  expect_identical(fct_to_combine(actual[c(2L, 2L)]), factor(c(NA_character_, NA_character_)))
})

test_that("combination missing masks accumulate across all selected columns", {
  a <- c(1, 2, NA, 1, 2)
  b <- c(NA, "yes", "no", "no", "no")
  z <- factor(c("x", "x", "x", NA, "y"))
  result <- fct_to_combine(a, b, z, sep = "/")
  expect_identical(as.character(result), c(NA, "2/yes/x", NA, NA, "2/no/y"))
  expect_identical(levels(result), c("2/no/y", "2/yes/x"))
})

test_that("fully excluded plain rows skip further missing-value masks", {
  a <- c(1L, NA_integer_, 1L, NA_integer_)
  b <- c(NA_integer_, 2L, NA_integer_, 2L)
  extra <- c(8L, NA_integer_, 9L, NA_integer_)
  f <- fct_to_combine.default
  environment(f) <- list2env(list(is.na = function(x) {
    if (identical(x, extra)) stop("rebuilt a missing mask after excluding all rows")
    base::is.na(x)
  }), parent = environment(f))
  expect_identical(f(a, b, extra), factor(rep(NA_character_, 4L)))
})

test_that("Encode sorted character dictionaries directly", {
  values <- setNames(sprintf("value%05d", 1:2000), rev(seq_len(2000L)))
  expected <- fct_to_combine(values, rep("group", length(values)))
  group_id <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.character(x) && length(x) == length(values) && identical(x, values))
      stop("hashed the sorted unique character dictionary")
    group_id(x, ...)
  }, .package = "vctrs")
  result <- fct_to_combine(values, rep("group", length(values)))
  expect_identical(result, expected)
  expect_identical(as.character(result), paste(unname(values), "group", sep = " & "))
})

test_that("Pack three or four logical columns without filtering missing rows", {
  a <- c(TRUE, NA, TRUE, FALSE, FALSE, TRUE)
  b <- c(FALSE, TRUE, TRUE, FALSE, TRUE, NA)
  c <- c(TRUE, NA, FALSE, TRUE, FALSE, TRUE)
  d <- c(FALSE, TRUE, TRUE, TRUE, FALSE, FALSE)
  expected <- c("TRUE/FALSE/TRUE/FALSE", NA, "TRUE/TRUE/FALSE/TRUE",
                "FALSE/FALSE/TRUE/TRUE", "FALSE/TRUE/FALSE/FALSE", NA)
  combine <- fct_to_combine.default
  environment(combine) <- list2env(list(anyNA = function(x, ...) {
    if (is.logical(x) && length(x) == 6L) stop("scanned missing flags before packing")
    base::anyNA(x, ...)
  }), parent = environment(combine))
  out <- combine(a, b, c, d, sep = "/")
  expect_identical(as.character(out), expected)
  expect_identical(levels(out), sort(expected[!is.na(expected)], method = "radix"))
  expect_identical(levels(combine(NA, NA, NA)), character())
})

test_that("Encode one logical column without grouping its rows", {
  local_mocked_bindings(vec_group_id = function(...) {
    stop("grouped one logical factor combination")
  }, .package = "vctrs")
  x <- setNames(c(TRUE, NA, FALSE, TRUE), letters[1:4])
  expect_identical(fct_to_combine(x), factor(unname(x)))
  expect_identical(fct_to_combine(c(NA, NA)), factor(c(NA, NA)))
  expect_identical(fct_to_combine(c(NA, TRUE, TRUE)), factor(c(NA, TRUE, TRUE)))
})

test_that("Encode an already sorted single numeric combination directly", {
  x <- setNames(seq(-1000, 1000, by = 0.25), rep("row", 8001L))
  expected <- factor(unname(as.character(x)), levels = unname(as.character(x)))
  local_mocked_bindings(vec_group_id = function(...) {
    stop("grouped a sorted single numeric dictionary")
  }, .package = "vctrs")
  expect_identical(fct_to_combine(x), expected)
  expect_identical(fct_to_combine(NA_real_), factor(NA_real_))
})

test_that("Single-level combination fields use no row arithmetic", {
  combine <- fct_to_combine.default
  environment(combine) <- list2env(list(
    "*" = function(x, y) {
      if (length(x) >= 1024L) stop("packed a single-level field for each row")
      base::`*`(x, y)
    },
    tabulate = function(bin, nbins) {
      if (nbins == 1L) stop("tabulated a known single combination")
      base::tabulate(bin, nbins)
    }
  ), parent = environment(combine))
  first <- factor(rep.int("site", 4096L))
  second <- factor(rep(c("east", "west", NA), length.out = length(first)), levels = c("west", "east"))
  last <- ordered(rep.int("day", length(first)))
  got <- combine(first, second, last, sep = "/")
  expected <- factor(ifelse(is.na(second), NA_character_, paste("site", second, "day", sep = "/")),
                     levels = c("site/west/day", "site/east/day"))
  expect_identical(got, expected)
  expect_identical(combine(first, last), factor(rep.int("site & day", length(first))))
})

test_that("Existing one-based integer combination codes avoid rebasing", {
  d <- rep(c(3L, 1L, 2L), 1000L)
  other <- factor(rep(c("T", "F"), 1500L), levels = c("T", "F"))
  combine <- fct_to_combine.default
  environment(combine) <- list2env(list("-" = function(x, y) {
    if (!missing(y) && identical(y, 1L) &&
        identical(substitute(x), quote(v)) && length(x) > 1024L)
      stop("rebased one-based combination codes")
    if (missing(y)) base::`-`(x) else base::`-`(x, y)
  }), parent = environment(combine))
  expect_identical(combine(d, other), fct_to_combine(d, other))
  expect_identical(combine(d + 4L, other), fct_to_combine(d + 4L, other))
})

test_that("Wide bounded combination dictionaries group one exact integer key", {
  d <- rep(seq_len(512L), 10L)
  levels <- paste0("g", seq_len(16L))
  g <- factor(levels[(seq_along(d) %% 16L) + 1L], levels = rev(levels))
  g[7L] <- NA
  run <- function() fct_to_combine(d, g)
  expected <- run()
  original <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && identical(names(x), c("v1", "v2")))
      stop("hashed a frame of bounded combination keys")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), expected)
  expect_true(is.na(run()[7L]))
})

test_that("Large logical tuples use their bounded bits without a group frame", {
  combinations <- expand.grid(rep(list(c(FALSE, TRUE)), 6L))
  args <- lapply(combinations, function(x) rep(x, 40L))
  args[[2L]][4:5] <- NA
  f <- fct_to_combine.default
  expected <- do.call(f, unname(args))
  original <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && ncol(x) == 6L) stop("hashed a logical combination data frame")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(do.call(f, unname(args)), expected)
  expect_identical(which(is.na(expected)), 4:5)
  expect_length(levels(expected), 64L)
})

test_that("One compact integer combination avoids grouping its encoded rows again", {
  value <- setNames(rep(c(3L, 1L, NA_integer_, 4L), 700L), paste0("row", seq_len(2800L)))
  fn <- fct_to_combine.default
  expected <- fn(value)
  original <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.integer(x) && length(x) > 1024L) stop("grouped an already encoded integer vector")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(fn(value), expected)
  expect_null(names(expected))
})

test_that("One observed combination encodes missing rows without matching a level", {
  values <- rep(c("middle", NA_character_, "middle"), 512L)
  x <- factor(values, levels = c("last", "middle", "first"))
  f <- fct_to_combine.default
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(table), quote(observed))) stop("matched the only occupied combination level")
    base::match(x, table, ...)
  }), parent = environment(f))
  expect_identical(f(x), factor(values))
})

test_that("Compact whole-valued double tuples preserve each level and missing row", {
  x <- rep(c(-12, -8, 2, -8, NA_real_), 510L)
  y <- rep(c("a", "b", "a"), length.out = length(x))
  want <- fct_to_combine(x, y)
  unique <- vctrs::vec_unique
  local_mocked_bindings(vec_unique = function(x, ...) {
    if (length(x) > 1024L && is.double(x) && all(x == trunc(x), na.rm = TRUE))
      stop("hashed compact whole-valued double combination keys")
    unique(x, ...)
  }, .package = "vctrs")
  expect_identical(fct_to_combine(x, y), want)
  x[12L] <- 1.5
  expect_identical(as.character(fct_to_combine(x, y)[12L]), paste(x[12L], y[12L], sep = " & "))
})

test_that("Ordered unique wide factor tuples need no hashing or sorting", {
  n <- 2304L
  a <- factor(rep(seq_len(48L), each = 48L), levels = seq_len(72L))
  b <- factor(rep(seq_len(48L), 48L), levels = seq_len(72L))
  a[[907L]] <- NA
  expected <- fct_to_combine(a, b)
  original <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.integer(x) && length(x) == n - 1L) stop("hashed ordered wide factor tuples")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(fct_to_combine(a, b), expected)
  expect_identical(unname(which(is.na(expected))), 907L)
  expect_length(levels(expected), n - 1L)
})

test_that("Descending double combination keys retain exact values and level order", {
  x <- seq.int(1430L, 1L) / 8 + .03125
  g <- factor(rep(c("B", "A"), length.out = length(x)))
  expected <- fct_to_combine(x, g)
  orig <- vctrs::vec_unique
  local_mocked_bindings(vec_unique = function(x, ...) {
    if (is.double(x) && length(x) >= 1024L) stop("hashed a distinct descending combination column")
    orig(x, ...)
  }, .package = "vctrs")
  expect_identical(fct_to_combine(x, g), expected)
  expect_identical(as.character(expected), paste(x, g, sep = " & "))
})

test_that("Sorted wide tuple repeats can be encoded without a dictionary", {
  a <- factor(rep(seq_len(90L), each = 120L))
  b <- factor(rep(rep(seq_len(60L), 90L), each = 2L))
  a[17L] <- NA
  want <- fct_to_combine(a, b)
  vctrs_group <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(packed_wide))) stop("hashed sorted repeated wide tuples")
    vctrs_group(x, ...)
  }, .package = "vctrs")
  expect_identical(fct_to_combine(a, b), want)
  expect_identical(as.integer(want[1:4]), c(1L, 1L, 2L, 2L))
  expect_true(is.na(want[17L]))
})

test_that("Single descending decimal combinations retain the sorted levels", {
  x <- seq(81, .2, length.out = 1800L)
  expected <- fct_to_combine(x)
  group <- vctrs::vec_group_id
  testthat::local_mocked_bindings(vec_group_id = function(x, ...) {
    if (length(x) == 1800L) stop("grouped one decreasing numeric combination")
    group(x, ...)
  }, .package = "vctrs")
  expect_identical(fct_to_combine(x), expected)
  expect_identical(levels(expected), as.character(rev(x)))
})

test_that("Uniform real combination fields reuse one displayed value", {
  x <- rep.int(.125, 1800L)
  other <- factor(rep(c("b", "a", NA_character_), 600L))
  reference <- fct_to_combine(x, other)
  values <- vctrs::vec_unique
  testthat::local_mocked_bindings(vec_unique = function(x, ...) {
    if (is.double(x) && length(x) > 1024L) stop("hashed a uniform real combination field")
    values(x, ...)
  }, .package = "vctrs")
  expect_identical(fct_to_combine(x, other), reference)
  expect_identical(levels(reference), c("0.125 & a", "0.125 & b"))
})

test_that("Descending wide combination tuples preserve their canonical factor levels", {
  n <- 2400L
  x <- factor(seq.int(n, 1L), levels = seq_len(n))
  y <- factor(rep.int("present", n), levels = c("present", "unused"))
  expected <- fct_to_combine(x, y)
  group <- vctrs::vec_group_id
  testthat::local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(packed_wide))) stop("hashed unique descending combination tuples")
    group(x, ...)
  }, .package = "vctrs")
  expect_identical(fct_to_combine(x, y), expected)
  expect_identical(as.integer(expected), seq.int(n, 1L))
})

test_that("Constant ASCII combination fields reuse their one label", {
  n <- 1800L
  x <- rep.int("Control group", n)
  y <- factor(rep(c("b", "a", NA_character_), length.out = n))
  expected <- factor(ifelse(is.na(y), NA_character_, paste(x, y, sep = " & ")))
  group <- vctrs::vec_group_id
  testthat::local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.character(x) && length(x) >= 1024L && identical(x[[1L]], "Control group"))
      stop("grouped every row of a constant combination field")
    group(x, ...)
  }, .package = "vctrs")
  expect_identical(fct_to_combine(x, y), expected)
})

test_that("Repeated sorted wide factor pairs use native run counts", {
  a <- factor(rep(seq_len(80L), each = 96L), levels = seq_len(100L))
  b <- factor(rep(rep(seq_len(48L), each = 2L), 80L), levels = seq_len(80L))
  a[14L] <- NA
  f <- fct_to_combine.default
  environment(f) <- list2env(list(diff = function(x, ...) {
    if ("vec_run_sizes" %in% getNamespaceExports("vctrs") &&
        identical(substitute(x), quote(packed_wide))) stop("differenced all wide combination rows")
    base::diff(x, ...)
  }), parent = environment(f))
  expect_identical(f(a, b), fct_to_combine(a, b))
})

test_that("Monotone repeated combination values keep their numeric level order", {
  keys <- seq(1.25, 199.25, by = 0.5)
  values <- rep(keys, each = 6L)
  flags <- rep(c("x", "y", "x"), length.out = length(values))
  cases <- list(values, rev(values))
  want <- lapply(cases, function(x) fct_to_combine(x, flags))
  unique <- vctrs::vec_unique
  testthat::local_mocked_bindings(vec_unique = function(x, ...) {
    if (identical(substitute(x), quote(v)) && is.double(x) && length(x) == length(values))
      stop("hashed a repeated numeric combination input")
    unique(x, ...)
  }, .package = "vctrs")
  expect_identical(lapply(cases, function(x) fct_to_combine(x, flags)), want)
})

test_that("Sorted repeated combination text keeps the expected labels", {
  x <- rep(sprintf("group%03d", seq_len(25L)), each = 50L)
  y <- factor(rep(letters[1:2], length.out = length(x)))
  keep <- fct_to_combine(x, y)
  group_id <- vctrs::vec_group_id
  testthat::local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(v)) && is.character(x) && length(x) >= 1024L)
      stop("hashed sorted repeated combination text")
    group_id(x, ...)
  }, .package = "vctrs")
  expect_identical(fct_to_combine(x, y), keep)
  expect_identical(as.character(keep), paste(x, y, sep = " & "))
})

test_that("Small dictionaries in six factor fields use bounded tuple codes", {
  k <- 1500L
  fields <- lapply(seq_len(6L), function(i) {
    factor(rep(c("first", NA, "last", "first", "last"), k), levels = c("last", "first", "unused"))
  })
  fields[[2L]] <- rev(fields[[2L]])
  small <- lapply(fields, function(x) x[seq_len(5L)])
  sample <- do.call(fct_to_combine, small)
  expected <- factor(rep(as.character(sample), k), levels = levels(sample))
  local_mocked_bindings(vec_group_id = function(...) stop("hashed six compact categorical fields"),
                        .package = "vctrs")
  expect_identical(do.call(fct_to_combine, fields), expected)
})

test_that("Decreasing repeated wide tuples preserve canonical codes", {
  a <- factor(rep(c("C", "B", "A"), c(620L, 430L, 929L)), levels = c("A", "B", "C", paste0("z", 1:80)))
  b <- factor(rep(c("e", "d", "c"), c(620L, 430L, 929L)), levels = c("c", "d", "e", paste0("q", 1:80)))
  want <- factor(paste(a, b, sep = " & "), levels = c("A & c", "B & d", "C & e"))
  group <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(packed_wide))) stop("hashed decreasing packed tuple runs")
    group(x, ...)
  }, .package = "vctrs")
  expect_identical(fct_to_combine(a, b), want)
})

test_that("Ordered calendar combination columns keep their native labels", {
  seconds <- rep(c(-86400, -2, 90000), c(540L, 941L, 350L))
  dates <- list(as.Date(seconds %/% 86400, origin = "1970-01-01"),
                as.POSIXct(seconds, origin = "1970-01-01", tz = "Pacific/Auckland"))
  g <- rep(c(TRUE, FALSE), length.out = length(seconds))
  expected <- lapply(dates, function(x) fct_to_combine(x, g))
  unique_values <- vctrs::vec_unique
  local_mocked_bindings(vec_unique = function(x, ...) {
    if (length(x) == length(g) && inherits(x, c("Date", "POSIXct")))
      stop("collected every ordered calendar combination key")
    unique_values(x, ...)
  }, .package = "vctrs")
  expect_identical(lapply(dates, function(x) fct_to_combine(x, g)), expected)
})

test_that("Single repeated ordered numeric combinations retain their native labels and codes", {
  old <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(codes[[1L]]))) stop("grouped single ordered numeric combination codes")
    old(x, ...)
  }, .package = "vctrs")
  for (x in list(rep(c(-7.5, 0, 2.25), c(312L, 620L, 501L)),
                 rep(c(2.25, 0, -7.5), c(501L, 620L, 312L)))) {
    expect_identical(fct_to_combine(x), factor(x, levels = c(-7.5, 0, 2.25)))
  }
})

test_that("Descending calendar combinations preserve the ordered level dictionary", {
  raw <- rep(c(1200.25, 10.25, -85), c(650L, 475L, 615L))
  values <- list(structure(raw, class = "Date"),
                 structure(raw, class = c("POSIXct", "POSIXt"), tzone = "Pacific/Auckland"))
  flag <- rep(c(TRUE, FALSE), length.out = length(raw))
  draw <- function(x) fct_to_combine(x, flag)
  expected <- lapply(values, draw)
  distinct <- vctrs::vec_unique
  local_mocked_bindings(vec_unique = function(x, ...) {
    if (inherits(x, c("Date", "POSIXct")) && length(x) == length(raw))
      stop("hashed every descending calendar combination key")
    distinct(x, ...)
  }, .package = "vctrs")
  expect_identical(lapply(values, draw), expected)
})

test_that("Constant fields do not force broad factor combination keys to be hashed as tables", {
  n <- 1600L
  a <- rep(1:110, length.out = n)
  b <- rev(rep(1:95, length.out = n))
  draw <- function() fct_to_combine(a, rep(FALSE, n), b, rep("north", n), rep(1L, n))
  want <- draw()
  group <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && nrow(x) == n) stop("hashed a wide tuple with fixed factor fields")
    group(x, ...)
  }, .package = "vctrs")
  expect_identical(draw(), want)
})

test_that("Contiguous text combinations preserve their sorted level order", {
  x <- rep(c("z", "abc", "\u00e9", "middle"), c(320L, 440L, 400L, 510L))
  y <- seq_along(x) %% 3L > 0L
  draw <- function() fct_to_combine(x, y)
  want <- draw()
  group <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.character(x) && length(x) == length(y)) stop("hashed all contiguous combination labels")
    group(x, ...)
  }, .package = "vctrs")
  expect_identical(draw(), want)
})

test_that("Identical long flag pairs retain tuple levels without packed arithmetic", {
  fn <- fct_to_combine.default
  environment(fn) <- list2env(list("*" = function(e1, e2) {
    if (is.logical(e2) && length(e2) >= 1024L) stop("packed identical logical columns")
    base::`*`(e1, e2)
  }), parent = environment(fn))
  flags <- rep(c(NA, TRUE, TRUE, FALSE), 800L)
  actual <- fn(flags, flags, sep = "/")
  expect_identical(actual, fct_to_combine(flags, flags, sep = "/"))
  expect_identical(levels(actual), c("FALSE/FALSE", "TRUE/TRUE"))
  for (flag in c(FALSE, TRUE, NA)) {
    values <- rep(flag, 1200L)
    expect_identical(fn(values, values), fct_to_combine(values, values))
  }
})

test_that("Repeated ordinary combination columns use one dictionary encoding", {
  x <- rep(c("b", "a", "c", NA_character_), 500L)
  expected <- fct_to_combine(x, x)
  group_id <- vctrs::vec_group_id
  scans <- 0L
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.character(x) && length(x) == 1500L) scans <<- scans + 1L
    group_id(x, ...)
  }, .package = "vctrs")
  expect_identical(fct_to_combine(x, x), expected)
  expect_identical(scans, 1L)
})

test_that("Repeated ordinary factor inputs do not scan the same missing rows twice", {
  x <- factor(rep(c("b", NA_character_, "a"), 650L))
  ref <- fct_to_combine(x, x, sep = ":")
  fn <- fct_to_combine.default
  calls <- 0L
  environment(fn) <- list2env(list(is.na = function(x) {
    if (is.factor(x) && length(x) == 1950L) calls <<- calls + 1L
    base::is.na(x)
  }), parent = environment(fn))
  expect_identical(fn(x, x, sep = ":"), ref)
  expect_identical(calls, 1L)
})

test_that("A combined factor keeps contiguous observed codes and genuine missing rows", {
  raw <- rep(c(1000L, 1002L, NA_integer_, 1001L), 410L)
  x <- structure(raw, levels = sprintf("lv%d", 1:1400), class = "factor")
  ref <- fct_to_combine(x)
  f <- fct_to_combine.default
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(tally$row_codes))) stop("matched a contiguous combined factor interval")
    base::match(x, table, ...)
  }), parent = environment(f))
  expect_identical(f(x), ref)
  expect_identical(as.integer(ref), raw - 999L)
  x[] <- NA
  expect_identical(fct_to_combine(x),
                   structure(rep.int(NA_integer_, length(x)), levels = character(), class = "factor"))
})

test_that("Combining shared logical flags keeps all tuple labels and missing codes", {
  combine <- fct_to_combine.default
  environment(combine) <- list2env(list(tabulate = function(...)
    stop("tabulated repeated flag tuples")), parent = environment(combine))
  n <- 1800L
  for (keys in list(c(FALSE, TRUE, NA), c(TRUE, NA), c(FALSE, NA), NA)) {
    flags <- rep_len(keys, n)
    for (fields in c(3L, 5L, 8L)) {
      args <- c(rep(list(flags), fields), list(sep = ":"))
      expect_identical(do.call(combine, args), do.call(fct_to_combine.default, args))
    }
  }
})

test_that("Aliased factor tuple columns share one native factor encoding", {
  x <- factor(rep(c("small", "big", "medium"), 380L), levels = c("small", "medium", "big"))
  f <- fct_to_combine.default
  casts <- 0L
  environment(f) <- list2env(list(as.integer = function(value, ...) {
    if (rlang::is_reference(x, value)) {
      casts <<- casts + 1L
      if (casts > 1L) stop("encoded all aliased factor tuple columns separately")
    }
    base::as.integer(value, ...)
  }), parent = environment(f))
  expect_identical(f(x, x, x, sep = "|"), fct_to_combine(x, x, x, sep = "|"))
  expect_identical(casts, 1L)
  x[10L] <- NA
  expect_identical(f(x, x, x, x), fct_to_combine(x, x, x, x))
})

test_that("Descending packed factor tuples generate final codes directly from runs", {
  ids <- rep(80:1, each = 30L)
  labels <- sprintf("k%03d", seq_len(80L))
  x <- structure(ids, levels = labels, class = "factor")
  y <- structure(ids, levels = paste0("q", labels), class = "factor")
  f <- fct_to_combine.default
  environment(f) <- list2env(list(rep.int = function(x, times) {
    if (identical(x, seq_len(80L)) && identical(times, rep.int(30L, 80L)))
      stop("expanded temporary ascending tuple IDs")
    base::rep.int(x, times)
  }), parent = environment(f))
  expected <- structure(ids, levels = paste(labels, paste0("q", labels), sep = "|"), class = "factor")
  expect_identical(f(x, y, sep = "|"), expected)
  expect_identical(fct_to_combine(rev(x), rev(y), sep = "|"), rev(expected))
})

test_that("Repeated flag columns format only their observed levels", {
  flags <- rep(c(TRUE, FALSE, NA), 400L)
  columns <- rep(list(flags), 8L)
  fn <- fct_to_combine.default
  observe <- do.call
  environment(fn) <- new.env(parent = environment(fn))
  expected <- factor(rep(c(paste(rep(TRUE, 8L), collapse = " & "),
                           paste(rep(FALSE, 8L), collapse = " & "), NA), 400L))
  expect_identical(do.call(fn, columns), expected)
  single <- rep.int(TRUE, length(flags))
  environment(fn)$do.call <- function(what, args, ...) {
    if (identical(what, paste) && length(args) == 9L && length(args[[1L]]) > 1L)
      stop("formatted an unobserved flag level")
    observe(what, args, ...)
  }
  expect_identical(do.call(fn, rep(list(single), 8L)),
                   factor(rep.int(paste(rep(TRUE, 8L), collapse = " & "), length(flags))))
  expect_identical(do.call(fn, rep(list(rep(NA, length(flags))), 8L)), factor(rep(NA, length(flags))))
})

test_that("Compact double factor tuples reuse integer conversion", {
  x <- rep(c(3, 1, 2, 3, NA), 330L)
  y <- rep(c("b", "c", "a", "d", "a"), 330L)
  fn <- fct_to_combine.default
  environment(fn) <- list2env(list(trunc = function(x, ...) {
    if (identical(substitute(x), quote(v)) && length(x) > 1024L)
      stop("truncated and then separately converted a compact factor component")
    base::trunc(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(x, y), fct_to_combine.default(x, y))
  x[[18L]] <- 1.5
  expect_identical(fn(x, y), fct_to_combine.default(x, y))
})

test_that("Repeated factor components share their missingness scan", {
  x <- factor(rep(c("d", NA, "e", "e"), 375L))
  y <- rep(c(3L, 1L, 2L, NA), 375L)
  fn <- fct_to_combine.default
  calls <- 0L
  environment(fn) <- list2env(list(anyNA = function(value, ...) {
    if (identical(value, x) || identical(value, unclass(x))) calls <<- calls + 1L
    base::anyNA(value, ...)
  }), parent = environment(fn))
  expect_identical(fn(x, x, y), fct_to_combine.default(x, x, y))
  expect_identical(calls, 1L)
})

test_that("Shared flags retain both tuple labels when their endpoints differ", {
  flags <- rep(c(TRUE, FALSE, NA, TRUE, FALSE), 280L)
  f <- fct_to_combine.default
  environment(f) <- list2env(list(all = function(..., na.rm = FALSE) {
    if (identical(substitute(list(...))[[2L]], quote(flags)))
      stop("scanned shared tuple flags after observing both endpoint values")
    base::all(..., na.rm = na.rm)
  }), parent = environment(f))
  expected <- fct_to_combine.default(flags, flags)
  expect_identical(f(flags, flags), expected)
  expect_identical(levels(expected), c("FALSE & FALSE", "TRUE & TRUE"))
  expect_identical(is.na(expected), is.na(flags))
})

test_that("Repeated incomplete tuple fields reuse their original missing mask", {
  x <- factor(rep(c("a", "b", NA), 420L))
  f <- fct_to_combine.default
  checks <- 0L
  environment(f) <- list2env(list(all = function(..., na.rm = FALSE) {
    if (identical(substitute(list(...))[[2L]], quote(combined))) checks <<- checks + 1L
    base::all(..., na.rm = na.rm)
  }), parent = environment(f))
  result <- f(x, x, x, x)
  expect_identical(result, fct_to_combine.default(x, x, x, x))
  expect_identical(is.na(result), is.na(x))
  expect_identical(checks, 0L)
})

test_that("Partial factor tuple aliases share filtered input encoding", {

  n <- 4200L
  x <- factor(rep(c("high", "low", NA), length.out = n))
  g <- factor(rep(c("one", "two"), each = n / 2L))
  f <- fct_to_combine.default
  count <- 0L
  environment(f) <- list2env(list(as.integer = function(arg, ...) {
    if (identical(substitute(arg), quote(v)) && is.factor(arg) && identical(levels(arg), levels(x)))
      count <<- count + 1L
    base::as.integer(arg, ...)
  }), parent = environment(f))
  expect_identical(f(x, x, g), fct_to_combine(x, x, g))
  expect_identical(count, 1L)

})

test_that("Descending numeric runs use one ordering vector", {

  f <- fct_to_combine.default
  passes <- 0L
  environment(f) <- list2env(list("-" = function(e1, e2) {
    if (missing(e2) && identical(substitute(e1), quote(x)) && length(e1) == 1600L)
      passes <<- passes + 1L
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  }), parent = environment(f))
  x <- rep(seq(20.5, 1.5), each = 80L)
  expect_identical(f(x), fct_to_combine(x))
  expect_identical(passes, 1L)
})

test_that("Uniform logical combination inputs use a single observed key", {
  x <- rep.int(TRUE, 1500L)
  y <- factor(rep(c("b", "a", "c"), 500L))
  f <- fct_to_combine.default
  environment(f) <- list2env(list("+" = function(x, ...) {
    if (identical(substitute(x), quote(v)) && is.logical(x) && length(x) == 1500L) stop("performed redundant work")
    base::"+"(x, ...)
  }), parent = environment(f))
  expect_identical(f(x, y), fct_to_combine(x, y))
  expect_identical(f(!x, y), fct_to_combine(!x, y))
})

test_that("Shuffled numeric combinations reject descending order before allocating a key", {
  x <- c(2001.25, seq_len(1410L) / 3, -5.5)
  y <- factor(rep(c("t1", "t2"), length.out = length(x)))
  f <- fct_to_combine.default
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(v)) && length(x) == length(y)) stop("performed redundant work")
    base::"-"(x, ...)
  }), parent = environment(f))
  expect_identical(f(x, y), fct_to_combine(x, y))
})

test_that("Keep original factor codes when only a level suffix is unused", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(tally$row_codes))) stop("performed redundant work")
    base::"-"(x, ...)
  }), parent = environment(f))
  x <- factor(rep(c(1, 3, 2, NA), 400L), levels = 1:9)
  expect_identical(as.integer(f(x)), as.integer(x))
  expect_identical(f(x), fct_to_combine(x))
})

test_that("Reuse complete row filtering when encoding character combinations", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(v))) stop("performed redundant work")
    base::"anyNA"(x, ...)
  }), parent = environment(f))
  x <- rep(c("b", "a", "x", NA), 450L)
  y <- rep(c(1L, 2L), 900L)
  expect_identical(f(x, y), fct_to_combine(x, y))
})

test_that("Combine compact numeric offsets in one integer pass", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("+" = function(x, ...) {
    if (length(x) == 1500L && is.integer(x) && identical(substitute(x), quote(codes - lower))) stop("performed redundant work")
    base::"+"(x, ...)
  }), parent = environment(f))
  x <- rep(c(21L, 23L, 22L), 500L)
  y <- rep.int(TRUE, 1500L)
  expect_identical(f(x, y), fct_to_combine(x, y))
})

test_that("Decode constant combination components from a single label", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("%%" = function(e1, e2) {
    if (identical(substitute(e1), quote(key)) && e2 == 1L) stop("performed redundant work")
    base::"%%"(e1, e2)
  }), parent = environment(f))
  x <- rep(c(1L, 2L, 3L), 500L)
  y <- rep("fixed", 1500L)
  expect_identical(f(x, y), fct_to_combine(x, y))
})

test_that("Read ordered combination labels from their original code columns", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(codes[[i]])) && identical(substitute(i), quote(first))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  x <- factor(1:1800)
  y <- factor(rep(1:5, 360L))
  expect_identical(f(x, y), fct_to_combine(x, y))
})

test_that("Use consecutive run ends as representative combination rows", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(ends)) && identical(substitute(i), quote(-length(ends)))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  x <- factor(rep(80:1, each = 30L))
  y <- factor(rep(1:80, each = 30L))
  expect_identical(f(x, y), fct_to_combine(x, y))
})

test_that("Bypass tuple label decoding for wholly missing logical combinations", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("bitwAnd" = function(x, ...) {
    if (identical(substitute(x), quote(keys))) stop("performed redundant work")
    base::"bitwAnd"(x, ...)
  }), parent = environment(f))
  x <- rep(c(NA, TRUE), 600L)
  y <- rep(c(FALSE, NA), 600L)
  expect_identical(f(x, y), factor(rep(NA_character_, length(x))))
})

test_that("Use packed positions directly for prefix-only logical tuples", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("cumsum" = function(x, ...) {
    if (identical(substitute(x), quote(present))) stop("performed redundant work")
    base::"cumsum"(x, ...)
  }), parent = environment(f))
  x <- rep(c(FALSE, FALSE, TRUE, NA), 400L)
  y <- rep(c(FALSE, TRUE, FALSE, TRUE), 400L)
  expect_identical(f(x, y), fct_to_combine(x, y))
  expect_identical(as.integer(f(x, y)), rep(c(1L, 2L, 3L, NA_integer_), 400L))
})

test_that("Avoid unpacking a single factor with no declared levels", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list(".factor_tally" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("performed redundant work")
    .factor_tally(x, ...)
  }), parent = environment(f))
  x <- ordered(rep.int(NA_character_, 2048L))
  expect_identical(f(x), factor(rep.int(NA_character_, 2048L)))
})

test_that("Remap increasing sparse single factors with consecutive output codes", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("match" = function(x, ...) {
    if (identical(substitute(x), quote(tally$row_codes))) stop("performed redundant work")
    base::"match"(x, ...)
  }), parent = environment(f))
  x <- ordered(seq.int(1L, 3000L, by = 2L), levels = 1:3000)
  expect_identical(f(x), factor(as.character(x), levels = as.character(x)))
})

test_that("Merge complete sets of incomplete tuple inputs without a list copy", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(args)) && identical(substitute(i), quote(incomplete))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  x <- rep(c("x", "y", NA_character_), 500L)
  y <- rep(c(1L, NA_integer_, 2L), 500L)
  expect_identical(f(x, y), fct_to_combine(x, y))
})

test_that("Screen long text run counts before materializing combination keys", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(v)) && identical(substitute(i), quote(cumsum(sizes) - sizes + 1L))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  x <- sprintf("t%04d", rev(seq_len(1400L)))
  at <- seq.int(1L, length(x) - 1L, length.out = 32L)
  x[at + 1L] <- x[at]
  y <- rep(1:7, 200L)
  expect_identical(f(x, y), fct_to_combine(x, y))
})

test_that("Select full factor combination frames by position", {
  f <- fct_to_combine.data.frame
  environment(f) <- list2env(list("match" = function(x, ...) {
    if (identical(substitute(x), quote(vars))) stop("performed redundant work")
    base::"match"(x, ...)
  }), parent = environment(f))
  df <- data.frame(a = 1:3, b = c("E", "G", "J"))
  expect_identical(f(df, names(df)), fct_to_combine(df, names(df)))
})

test_that("Use the first complete tuple mask without a redundant presence scan", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("any" = function(x, ...) {
    if (identical(substitute(x), quote(missing_rows))) stop("performed redundant work")
    base::"any"(x, ...)
  }), parent = environment(f))
  x <- c(NA_integer_, 1:2000)
  y <- rep(c("A", "B"), length.out = length(x))
  expect_identical(f(x, y), fct_to_combine(x, y))
})

test_that("Avoid slicing fully classed tuple input lists", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(args)) && identical(substitute(i), quote(incomplete))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  x <- as.Date("2022-01-01") + c(NA_integer_, 0:20)
  y <- factor(rep(c("x", "y"), 11L))
  expect_identical(f(x, y), fct_to_combine(x, y))
})

test_that("Probe character tuple runs before loading run support", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("getNamespaceExports" = function(x, ...) {
    if (identical(substitute(x), quote("vctrs"))) stop("performed redundant work")
    base::"getNamespaceExports"(x, ...)
  }), parent = environment(f))
  x <- rep(c("b", "a", "c"), 400L)
  y <- factor(rep(1:4, 300L))
  expect_identical(f(x, y), fct_to_combine(x, y))
})

test_that("Reuse bounded tuple codes when only an unused suffix is absent", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("cumsum" = function(x, ...) {
    if (identical(substitute(x), quote(present))) stop("performed redundant work")
    base::"cumsum"(x, ...)
  }), parent = environment(f))
  x <- factor(rep(1:3, 500L), levels = 1:12)
  y <- factor(rep(1L, 1500L))
  expect_identical(f(x, y), fct_to_combine(x, y))
})

test_that("Allocate tuple field names only for data frame grouping", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("paste0" = function(x, ...) {
    if (identical(substitute(x), quote("v"))) stop("performed redundant work")
    base::"paste0"(x, ...)
  }), parent = environment(f))
  x <- factor(1:1800)
  y <- factor(rep(1:5, 360L))
  expect_identical(f(x, y), fct_to_combine(x, y))
})

test_that("Reuse ascending tuple representatives without permuting run ends", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(first)) && identical(substitute(i), quote(ord))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  x <- factor(rep(1:80, each = 32L))
  y <- factor(rep(80:1, each = 32L))
  expect_identical(f(x, y), fct_to_combine(x, y))
})

test_that("Use monotone tuple order directly for ascending factor codes", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(ord))) stop("performed redundant work")
    base::"is.unsorted"(x, ...)
  }), parent = environment(f))
  x <- factor(1:1800)
  y <- factor(rep(1:5, 360L))
  expect_identical(f(x, y), fct_to_combine(x, y))
})

test_that("Decode constant components once in wide combination labels", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(inputs[[i]]$labels)) && identical(substitute(i), quote(field)) && length(x) == 1L) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  x <- factor(rep(1:5500, 2L))
  y <- factor(rep("fixed", length(x)))
  expect_identical(f(x, y), fct_to_combine(x, y))
})

test_that("Use run endpoints for repeated single numeric combinations", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("-" = function(e1, e2) {
    if (identical(substitute(e1), quote(cumsum(sizes)))) stop("performed redundant work")
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  }), parent = environment(f))
  x <- rep(seq(0.25, 450.25, by = 0.5), each = 3L)
  for (v in list(x, rev(x))) expect_identical(f(v), fct_to_combine(v))
})

test_that("Extract ordered numeric tuple labels at the existing run endpoints", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("-" = function(e1, e2) {
    if (identical(substitute(e1), quote(cumsum(sizes)))) stop("performed redundant work")
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  }), parent = environment(f))
  x <- rep(seq(0.25, 400.25, by = 0.5), each = 3L)
  y <- factor(rep(c("X", "Y", "Z"), length.out = length(x)))
  expect_identical(f(x, y), fct_to_combine(x, y))
})

test_that("Collect time tuple labels directly at cumulative run lengths", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("-" = function(e1, e2) {
    if (identical(substitute(e1), quote(cumsum(sizes)))) stop("performed redundant work")
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  }), parent = environment(f))
  x <- as.Date("2021-02-03") + rep(390:1, each = 4L)
  y <- factor(rep(c("X", "Y"), length.out = length(x)))
  expect_identical(f(x, y), fct_to_combine(x, y))
})

test_that("Reuse the validated column uniqueness for full combination frames", {
  f <- fct_to_combine.data.frame
  environment(f) <- list2env(list("anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(frame_names))) stop("performed redundant work")
    base::"anyDuplicated"(x, ...)
  }), parent = environment(f))
  x <- data.frame(a = 1:3, b = c("x", "y", "x"))
  expect_identical(f(x, names(x)), fct_to_combine(x, names(x)))
})

test_that("Reuse the declared level count when combining one factor", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("nlevels" = function(x, ...) {
    if (identical(substitute(x), quote(x)) && { queries <<- queries + 1L; queries > 1L }) stop("performed redundant work")
    base::"nlevels"(x, ...)
  }), parent = environment(f))
  queries <- 0L
  x <- factor(c("a", NA, "c"), levels = letters)
  expect_identical(f(x), fct_to_combine(x))
})

test_that("Skip integer conversion for constant prefix combination codes", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("rep.int" = function(x, times) {
    if (identical(substitute(x), quote(1L)) && identical(substitute(times), quote(group_n))) stop("performed redundant work")
    base::"rep.int"(x, times)
  }), parent = environment(f))
  x <- factor(rep(1L, 1500), levels = 1:3)
  expect_identical(f(x, x), fct_to_combine(x, x))
})

test_that("Omit unused leading quotients in compact tuple decoding", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("%/%" = function(e1, e2) {
    if (identical(substitute(e1), quote(key)) && { divisions <<- divisions + 1L; divisions > 1L }) stop("performed redundant work")
    base::"%/%"(e1, e2)
  }), parent = environment(f))
  divisions <- 0L
  x <- rep(1:4, 400)
  expect_identical(f(x, rev(x)), fct_to_combine(x, rev(x)))
})

test_that("Avoid reversing consecutive codes for descending numeric tuple runs", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("rev" = function(x, ...) {
    if (identical(substitute(x), quote(seq_along(sizes)))) stop("performed redundant work")
    base::"rev"(x, ...)
  }), parent = environment(f))
  x <- rep(c(3.75, 2.5, 0.1), each = 600)
  expect_identical(f(x, seq_along(x)), fct_to_combine(x, seq_along(x)))
})

test_that("Form descending time tuple positions without reversing an index", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("rev" = function(x, ...) {
    if (identical(substitute(x), quote(positions))) stop("performed redundant work")
    base::"rev"(x, ...)
  }), parent = environment(f))
  x <- as.Date("2020-01-01") + rep(3:1, each = 600)
  expect_identical(f(x, seq_along(x)), fct_to_combine(x, seq_along(x)))
})

test_that("Generate decreasing single input run codes directly", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("rev" = function(x, ...) {
    if (identical(substitute(x), quote(seq_along(sizes)))) stop("performed redundant work")
    base::"rev"(x, ...)
  }), parent = environment(f))
  x <- rep(c(1.25, 0.5), each = 900)
  expect_identical(f(x), fct_to_combine(x))
})

test_that("Construct reverse tuple run order directly from the group count", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("rev" = function(x, ...) {
    if (identical(substitute(x), quote(seq_len(keys)))) stop("performed redundant work")
    base::"rev"(x, ...)
  }), parent = environment(f))
  x <- rep(120:1, each = 12)
  expect_identical(f(x, x), fct_to_combine(x, x))
})

test_that("Skip missing position checks when combining every frame column in order", {
  f <- fct_to_combine.data.frame
  environment(f) <- list2env(list("anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(positions))) stop("redundant anyNA call")
    base::`anyNA`(x, ...)
  }), parent = environment(f))
  d <- data.frame(a = 3:1, b = factor(letters[1:3]))
  z <- f(d, names(d), sep = "-")
  expect_identical(as.character(z$a_b), c("3-a", "2-b", "1-c"))
  expect_identical(z[names(d)], d)
})

test_that("Bypass length range comparisons for a single combination input", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(lens))) stop("redundant min call")
    base::`min`(x, ...)
  }), parent = environment(f))
  x <- ordered(c("z", "b", NA))
  expect_identical(f(x), factor(c("z", "b", NA)))
})

test_that("Generate logical combination bit offsets in descending order", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("rev" = function(x, ...) {
    if (identical(substitute(x), quote(seq_along(args) - 1L))) stop("redundant rev call")
    base::`rev`(x, ...)
  }), parent = environment(f))
  a <- c(TRUE, FALSE, NA, TRUE)
  y <- f(a, !a, a)
  expect_identical(levels(y), c("FALSE & TRUE & FALSE", "TRUE & FALSE & TRUE"))
  expect_identical(as.integer(y), c(2L, 1L, NA_integer_, 2L))
})

test_that("Decode every logical combination without selecting occupied positions", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("which" = function(x, ...) {
    if (identical(substitute(x), quote(present))) stop("redundant which call")
    base::`which`(x, ...)
  }), parent = environment(f))
  a <- rep(c(FALSE, TRUE, FALSE, TRUE, NA), 600L)
  b <- rep(c(FALSE, TRUE, TRUE, FALSE, TRUE), 600L)
  y <- f(a, b)
  expect_identical(levels(y), c("FALSE & FALSE", "FALSE & TRUE", "TRUE & FALSE", "TRUE & TRUE"))
  expect_identical(as.integer(y), rep(c(1L, 4L, 2L, 3L, NA_integer_), 600L))
})

test_that("Use known logical endpoints for shared tuple membership", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("any" = function(x, ...) {
    if (identical(substitute(x), quote(flags))) stop("redundant any call")
    base::`any`(x, ...)
  }), parent = environment(f))
  x <- rep(c(TRUE, NA, TRUE), 500L)
  z <- f(x, x)
  expect_identical(levels(z), "TRUE & TRUE")
  expect_identical(is.na(z), is.na(x))
})

test_that("Use both endpoints to recognize an occupied singleton factor", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(2L))) stop("redundant min call")
    base::`min`(x, ...)
  }), parent = environment(f))
  x <- factor(c(rep(NA_character_, 2000L), "a"))
  expect_identical(f(x), x)
})

test_that("Remap short contiguous factor combinations by offset", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("match" = function(x, ...) {
    if (identical(substitute(x), quote(tally$row_codes))) stop("redundant match call")
    base::`match`(x, ...)
  }), parent = environment(f))
  x <- ordered(c("d", "c", NA, "c"), levels = letters)
  expect_identical(f(x), factor(c("d", "c", NA, "c")))
})

test_that("Check single numeric combination order before loading run support", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("getNamespaceExports" = function(x, ...) {
    if (identical(substitute(x), quote("vctrs"))) stop("redundant getNamespaceExports call")
    base::`getNamespaceExports`(x, ...)
  }), parent = environment(f))
  x <- rep(c(1, 3, 2), 1000L)
  expect_identical(f(x), factor(x))
})

test_that("Pack a pair of logical columns without constructing a third index", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("seq_along" = function(x, ...) {
    if (identical(substitute(x), quote(args))) stop("redundant seq_along call")
    base::`seq_along`(x, ...)
  }), parent = environment(f))
  a <- rep(c(FALSE, TRUE, FALSE, TRUE, NA), 600L)
  b <- rep(c(FALSE, TRUE, TRUE, FALSE, TRUE), 600L)
  y <- f(a, b)
  expect_identical(levels(y), c("FALSE & FALSE", "FALSE & TRUE", "TRUE & FALSE", "TRUE & TRUE"))
  expect_identical(as.integer(y), rep(c(1L, 4L, 2L, 3L, NA_integer_), 600L))
})

test_that("Skip collision hashing for sparse factors with one used label", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(lvls))) stop("redundant anyDuplicated call")
    base::`anyDuplicated`(x, ...)
  }), parent = environment(f))
  x <- factor(c("b", NA, "b"), levels = letters)
  expect_identical(f(x), factor(c("b", NA, "b")))
})

test_that("Collect combination text representatives at cumulative run ends", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(cumsum(sizes)))) stop("redundant - call")
    base::`-`(x, ...)
  }), parent = environment(f))
  x <- rep(c("d", "a", "b"), each = 500L)
  y <- f(x, rep(1L, length(x)))
  expect_identical(levels(y), c("a & 1", "b & 1", "d & 1"))
  expect_identical(as.integer(y), rep(c(3L, 1L, 2L), each = 500L))
})

test_that("Defer numeric tuple run lookup until the key order is verified", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("getNamespaceExports" = function(x, ...) {
    if (identical(substitute(x), quote("vctrs"))) stop("redundant getNamespaceExports call")
    base::`getNamespaceExports`(x, ...)
  }), parent = environment(f))
  x <- rep(c(1.5, 0.5, 2.5), 600L)
  z <- f(x, rep("a", length(x)))
  expect_identical(as.integer(z), rep(c(2L, 1L, 3L), 600L))
  expect_identical(levels(z), c("0.5 & a", "1.5 & a", "2.5 & a"))
})

test_that("Check timestamp tuple order before resolving run support", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("getNamespaceExports" = function(x, ...) {
    if (identical(substitute(x), quote("vctrs"))) stop("redundant getNamespaceExports call")
    base::`getNamespaceExports`(x, ...)
  }), parent = environment(f))
  x <- as.Date("2020-01-01") + rep(c(2, 0, 1), 500)
  y <- f(x, rep(1L, length(x)))
  expect_identical(as.integer(y), rep(c(3L, 1L, 2L), 500L))
  expect_identical(as.character(y), paste(x, 1L, sep = " & "))
})

test_that("Use direct sequence codes for distinct ordered time tuples", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("rep.int" = function(x, ...) {
    if (identical(substitute(x), quote(positions))) stop("redundant rep.int call")
    base::`rep.int`(x, ...)
  }), parent = environment(f))
  x <- as.Date("2020-01-01") + 1500:1
  y <- f(x, rep(1L, 1500))
  expect_identical(as.integer(y), 1500:1)
  expect_identical(as.character(y), paste(x, 1L, sep = " & "))
})

test_that("Check known missingness before scanning the last classed combination row", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("any" = function(x, ...) {
    if (identical(substitute(x), quote(missing_rows))) stop("redundant any call")
    base::`any`(x, ...)
  }), parent = environment(f))
  x <- as.Date("2020-01-01") + c(1:1500, NA_integer_)
  y <- f(x, seq_along(x))
  expect_identical(is.na(y), is.na(x))
  expect_identical(nlevels(y), 1500L)
})

test_that("Compare two shared tuple inputs without slicing the argument list", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("vapply" = function(x, ...) {
    if (identical(substitute(x), quote(args[-1L]))) stop("redundant vapply call")
    base::`vapply`(x, ...)
  }), parent = environment(f))
  x <- factor(rep(c("z", "y", NA), 1000L))
  y <- f(x, x)
  expect_identical(levels(y), c("y & y", "z & z"))
  expect_identical(as.integer(y), as.integer(x))
})

test_that("Use consecutive keys directly for fully occupied tuple dictionaries", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("which" = function(x, ...) {
    if (identical(substitute(x), quote(present))) stop("redundant which call")
    base::`which`(x, ...)
  }), parent = environment(f))
  x <- rep(c(2L, 1L, 2L, 1L), 500L)
  y <- f(x, rep(c("b", "a", "a", "b"), 500L))
  expect_identical(levels(y), c("1 & a", "1 & b", "2 & a", "2 & b"))
  expect_identical(as.integer(y), rep(c(4L, 1L, 3L, 2L), 500L))
})

test_that("Decode compact factor dimensions in direct reverse order", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("rev" = function(x, ...) {
    if (identical(substitute(x), quote(seq_along(codes)))) stop("redundant rev call")
    base::`rev`(x, ...)
  }), parent = environment(f))
  x <- rep(c(2L, 1L, 2L, 1L), 500L)
  y <- f(x, rep(c("b", "a", "a", "b"), 500L))
  expect_identical(levels(y), c("1 & a", "1 & b", "2 & a", "2 & b"))
  expect_identical(as.integer(y), rep(c(4L, 1L, 3L, 2L), 500L))
})

test_that("Read the leading component of a compact tuple from its remaining key", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("%%" = function(x, ...) {
    if (identical(substitute(x), quote(key)) && identical(list(...)[[1L]], 3L)) stop("redundant %% call")
    base::`%%`(x, ...)
  }), parent = environment(f))
  x <- rep(1:3, 600L)
  y <- f(x, rep(c(1L, 2L), 900L))
  expect_identical(levels(y), paste(rep(1:3, each = 2L), 1:2, sep = " & "))
  expect_identical(as.integer(y), rep(c(1L, 4L, 5L, 2L, 3L, 6L), 300L))
})

test_that("Skip label collision hashing for constant compact combinations", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(lvls))) stop("redundant anyDuplicated call")
    base::`anyDuplicated`(x, ...)
  }), parent = environment(f))
  x <- rep(12L, 2500L)
  y <- f(x, rep("s", 2500L))
  expect_identical(levels(y), "12 & s")
  expect_identical(as.integer(y), rep.int(1L, 2500L))
})

test_that("Skip the variable field search for constant combination domains", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("which" = function(x, ...) {
    if (identical(substitute(x), quote(sizes > 1L))) stop("redundant which call")
    base::`which`(x, ...)
  }), parent = environment(f))
  x <- rep(12L, 2500L)
  y <- f(x, rep("s", 2500L))
  expect_identical(levels(y), "12 & s")
  expect_identical(as.integer(y), rep.int(1L, 2500L))
})

test_that("Group large identical combination inputs by their common codes", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("prod" = function(x, ...) {
    if (identical(substitute(x), quote(sizes))) stop("redundant prod call")
    base::`prod`(x, ...)
  }), parent = environment(f))
  x <- rep(120:1, each = 12L)
  z <- f(x, x)
  expect_identical(as.integer(z), x)
  expect_identical(levels(z), paste(1:120, 1:120, sep = " & "))
})

test_that("Reuse all labels of the sole varying compact dimension", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("+" = function(x, ...) {
    if (identical(substitute(x), quote(index))) stop("redundant + call")
    base::`+`(x, ...)
  }), parent = environment(f))
  z <- f(rep(1:3, 500L), rep("a", 1500L))
  expect_identical(levels(z), paste(1:3, "a", sep = " & "))
  expect_identical(as.integer(z), rep(1:3, 500L))
})

test_that("Use variable positions directly to choose the wide tuple encoder", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("sum" = function(x, ...) {
    if (identical(substitute(x), quote(sizes > 1L))) stop("redundant sum call")
    base::`sum`(x, ...)
  }), parent = environment(f))
  x <- factor(rep(c(2L, 3L, 1L), 500L), levels = 1:5000)
  y <- factor(rep(letters[1:3], 500L))
  z <- f(x, y)
  expect_identical(as.integer(z), rep(c(2L, 3L, 1L), 500L))
  expect_identical(levels(z), c("1 & c", "2 & a", "3 & b"))
})

test_that("Rule out strictly increasing tuple codes at reversed endpoints", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(packed_wide))) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  }), parent = environment(f))
  x <- 2000:1
  y <- f(x, x)
  expect_identical(as.integer(y), x)
  expect_identical(levels(y), paste(1:2000, 1:2000, sep = " & "))
})

test_that("Avoid a strict tuple scan when the first descending pair is tied", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(ordered_codes)) && isTRUE(list(...)$strictly)) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  }), parent = environment(f))
  x <- rep(120:1, each = 12L)
  z <- f(x, x)
  expect_identical(as.integer(z), x)
  expect_identical(levels(z), paste(1:120, 1:120, sep = " & "))
})

test_that("Keep group codes directly for a single unordered tuple", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(ord))) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  }), parent = environment(f))
  x <- factor(rep("z", 12))
  expect_identical(f(x, x), factor(rep("z & z", 12)))
})

test_that("Skip collision checks for a single wide tuple label", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(lvls))) stop("redundant anyDuplicated call")
    base::`anyDuplicated`(x, ...)
  }), parent = environment(f))
  x <- factor(rep(100L, 1500L), levels = 1:5000)
  expect_identical(f(x, x), factor(rep("100 & 100", 1500L)))
})

test_that("Keep unnamed combination selectors in their original vector", {
  f <- fct_to_combine.data.frame
  environment(f) <- list2env(list("unname" = function(x, ...) {
    if (identical(substitute(x), quote(vars))) stop("redundant unname call")
    base::`unname`(x, ...)
  }), parent = environment(f))
  x <- data.frame(a = 1:6, b = rep(1:2, 3L), c = letters[1:6])
  expect_identical(f(x, names(x)), fct_to_combine.data.frame(x, names(x)))
})

test_that("Validate nonempty combination selectors without a negation vector", {
  f <- fct_to_combine.data.frame
  environment(f) <- list2env(list("!" = function(x, ...) {
    if (identical(substitute(x), quote(nzchar(vars)))) stop("redundant ! call")
    base::`!`(x, ...)
  }), parent = environment(f))
  x <- data.frame(a = 1:6, b = rep(1:2, 3L), c = letters[1:6])
  expect_identical(f(x, c("b", "a")), fct_to_combine.data.frame(x, c("b", "a")))
})

test_that("Combine complete plain frames directly from their column list", {
  f <- fct_to_combine.data.frame
  environment(f) <- list2env(list("lapply" = function(x, ...) {
    if (identical(substitute(x), quote(positions))) stop("redundant lapply call")
    base::`lapply`(x, ...)
  }), parent = environment(f))
  x <- data.frame(a = 1:6, b = rep(1:2, 3L), c = letters[1:6])
  expect_identical(f(x, names(x)), fct_to_combine.data.frame(x, names(x)))
})

test_that("Avoid materializing positions for complete ordinary combination frames", {
  f <- fct_to_combine.data.frame
  environment(f) <- list2env(list("seq_along" = function(x, ...) {
    if (identical(substitute(x), quote(vars))) stop("redundant seq_along call")
    base::`seq_along`(x, ...)
  }), parent = environment(f))
  x <- data.frame(a = 1:6, b = rep(1:2, 3L), c = letters[1:6])
  expect_identical(f(x, names(x)), fct_to_combine.data.frame(x, names(x)))
})

test_that("Skip the output column read when appending a new combined variable", {
  f <- fct_to_combine.data.frame
  environment(f) <- list2env(list("[[" = function(x, i, ...) {
    if (identical(substitute(i), quote(new_var))) stop("redundant [[ call")
    base::`[[`(x, i, ...)
  }), parent = environment(f))
  x <- data.frame(a = 1:6, b = rep(1:2, 3L), c = letters[1:6])
  expect_identical(f(x, c("a", "b"), var_name = "ab"), fct_to_combine.data.frame(x, c("a", "b"), var_name = "ab"))
})

test_that("Compare the two combination lengths directly", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(lens))) stop("redundant min call")
    base::`min`(x, ...)
  }), parent = environment(f))
  x <- rep_len(c(FALSE, TRUE), 2048L)
  expect_identical(f(x, !x), fct_to_combine.default(x, !x))
})

test_that("Select the logical packing path without temporary argument ranges", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("%in%" = function(x, ...) {
    if (identical(substitute(x), quote(n_args))) stop("redundant %in% call")
    base::`%in%`(x, ...)
  }), parent = environment(f))
  x <- rep_len(c(TRUE, FALSE, NA), 3000L)
  expect_identical(f(x, !x), fct_to_combine.default(x, !x))
})

test_that("Use the observed trailing value in repeated incomplete flag columns", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("any" = function(x, ...) {
    if (identical(substitute(x), quote(flags))) stop("redundant any call")
    base::`any`(x, ...)
  }), parent = environment(f))
  x <- c(rep(NA, 4096L), TRUE)
  expect_identical(f(x, x), fct_to_combine.default(x, x))
})

test_that("Use both known shared flag values without slicing them", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(c(FALSE, TRUE))) && !missing(i) && identical(substitute(i), quote(c(has_false, has_true)))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  x <- rep_len(c(FALSE, TRUE), 2048L)
  expect_identical(f(x, x), fct_to_combine.default(x, x))
})

test_that("Paste a shared flag pair directly instead of constructing a call", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("do.call" = function(x, ...) {
    if (identical(substitute(x), quote(paste))) stop("redundant do.call call")
    base::`do.call`(x, ...)
  }), parent = environment(f))
  x <- rep_len(c(TRUE, FALSE, NA), 3000L)
  expect_identical(f(x, x), fct_to_combine.default(x, x))
})

test_that("Keep plain shared flag codes without an unname pass", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("unname" = function(x, ...) {
    if (identical(substitute(x), quote(codes))) stop("redundant unname call")
    base::`unname`(x, ...)
  }), parent = environment(f))
  x <- rep_len(c(TRUE, FALSE, NA), 3000L)
  expect_identical(f(x, x), fct_to_combine.default(x, x))
})

test_that("Reuse unlabelled packed codes for entirely missing tuples", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("unname" = function(x, ...) {
    if (identical(substitute(x), quote(packed))) stop("redundant unname call")
    base::`unname`(x, ...)
  }), parent = environment(f))
  x <- rep(NA, 1024L)
  expect_identical(f(x, rep(TRUE, 1024L)), fct_to_combine.default(x, rep(TRUE, 1024L)))
})

test_that("Reuse prefix tuple codes with no row names", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("unname" = function(x, ...) {
    if (identical(substitute(x), quote(packed))) stop("redundant unname call")
    base::`unname`(x, ...)
  }), parent = environment(f))
  x <- rep_len(c(FALSE, TRUE), 2048L)
  expect_identical(f(rep(FALSE, length(x)), x), fct_to_combine.default(rep(FALSE, length(x)), x))
})

test_that("Decode flag pairs from the four possible logical combinations", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("do.call" = function(x, ...) {
    if (identical(substitute(x), quote(paste))) stop("redundant do.call call")
    base::`do.call`(x, ...)
  }), parent = environment(f))
  x <- rep_len(c(FALSE, TRUE), 2048L)
  expect_identical(f(x, rep_len(c(FALSE, FALSE, TRUE, TRUE), length(x))), fct_to_combine.default(x, rep_len(c(FALSE, FALSE, TRUE, TRUE), length(x))))
})

test_that("Reject ascending single numeric tuples from endpoint order", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  }), parent = environment(f))
  x <- as.double(4096:1)
  expect_identical(f(x), fct_to_combine.default(x))
})

test_that("Use an observed middle row in a single-level combination", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(2L))) stop("redundant min call")
    base::`min`(x, ...)
  }), parent = environment(f))
  x <- factor(c(NA, rep("X", 4096L), NA))
  expect_identical(f(x), fct_to_combine.default(x))
})

test_that("Skip missing-label scans for a dictionary known to end in NA", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(lvls))) stop("redundant anyNA call")
    base::`anyNA`(x, ...)
  }), parent = environment(f))
  x <- factor(c("a", "b", NA), exclude = NULL)
  expect_identical(f(x), fct_to_combine.default(x))
})

test_that("Detect incomplete native tuple fields from their final observation", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("anyNA" = function(x, ...) {
    if (!is.object(x) && length(x) == 3000L && is.na(x[[3000L]])) stop("redundant anyNA call")
    base::`anyNA`(x, ...)
  }), parent = environment(f))
  x <- c(1:2999, NA_integer_)
  expect_identical(f(x, 1:3000), fct_to_combine.default(x, 1:3000))
})

test_that("Exclude entirely absent tuples from an observed first row", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("all" = function(x, ...) {
    if (identical(substitute(x), quote(missing_rows))) stop("redundant all call")
    base::`all`(x, ...)
  }), parent = environment(f))
  x <- c(1:2999, NA_integer_)
  expect_identical(f(x, 1:3000), fct_to_combine.default(x, 1:3000))
})

test_that("Avoid checking a partial missing union after a known complete leading row", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("all" = function(x, ...) {
    if (identical(substitute(x), quote(combined))) stop("redundant all call")
    base::`all`(x, ...)
  }), parent = environment(f))
  x <- c(1:1000, NA_integer_)
  expect_identical(f(x, rev(x)), fct_to_combine.default(x, rev(x)))
})

test_that("Check an interior flag before reducing mixed logical components", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("all" = function(x, ...) {
    if (identical(substitute(x), quote(v))) stop("redundant all call")
    base::`all`(x, ...)
  }), parent = environment(f))
  x <- c(TRUE, rep(FALSE, 4096L), TRUE)
  expect_identical(f(x, seq_along(x)), fct_to_combine.default(x, seq_along(x)))
})

test_that("Reject a constant numeric tuple component from its midpoint", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(v))) stop("redundant min call")
    base::`min`(x, ...)
  }), parent = environment(f))
  x <- c(1L, rep(2L, 4096L), 1L)
  expect_identical(f(x, seq_along(x)), fct_to_combine.default(x, seq_along(x)))
})

test_that("Disqualify fractional trailing tuple keys before collecting integer bounds", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(Inf))) stop("redundant min call")
    base::`min`(x, ...)
  }), parent = environment(f))
  x <- c(1:2000, 3.5)
  expect_identical(f(x, factor(rep(1L, length(x)))), fct_to_combine.default(x, factor(rep(1L, length(x)))))
})

test_that("Test the middle character key before making a constant tuple mask", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("all" = function(x, ...) {
    if (identical(substitute(x), quote(v == label))) stop("redundant all call")
    base::`all`(x, ...)
  }), parent = environment(f))
  x <- c("a", rep("Z", 4096L), "a")
  expect_identical(f(x, seq_along(x)), fct_to_combine.default(x, seq_along(x)))
})

test_that("Reject repeated run labels at equal dictionary endpoints", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(keys))) stop("redundant anyDuplicated call")
    base::`anyDuplicated`(x, ...)
  }), parent = environment(f))
  x <- c("a", rep("Z", 4096L), "a")
  expect_identical(f(x, seq_along(x)), fct_to_combine.default(x, seq_along(x)))
})

test_that("Use endpoint order to bypass ascending numeric tuple scans", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(v))) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  }), parent = environment(f))
  x <- 6000:1
  expect_identical(f(x, factor(rep(1L, length(x)))), fct_to_combine.default(x, factor(rep(1L, length(x)))))
})

test_that("Return missing factor codes before selecting an empty label dictionary", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(all_levels)) && !missing(i) && identical(substitute(i), quote(observed))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  x <- factor(rep(NA_character_, 1024L), levels = letters)
  expect_identical(f(x), fct_to_combine.default(x))
  expect_identical(f(x), factor(rep(NA_character_, 1024L)))
})

test_that("Use each individual timestamp directly for distinct time runs", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("cumsum" = function(x, ...) {
    if (identical(substitute(x), quote(sizes))) stop("redundant cumsum call")
    base::`cumsum`(x, ...)
  }), parent = environment(f))
  x <- as.Date("2025-01-01") + 1:1500
  expect_identical(f(x, factor(rep(1L, length(x)))), fct_to_combine.default(x, factor(rep(1L, length(x)))))
})

test_that("Bypass the packed dimension loop for constant or single varying fields", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(varying)) && !missing(i) && identical(substitute(i), quote(-1L))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  x <- rep_len(c(1L, 2L, 4L), 6000L)
  expect_identical(f(x, rep(1L, length(x))), fct_to_combine.default(x, rep(1L, length(x))))
})

test_that("Use the sole compact tuple key without an occupancy reduction", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("all" = function(x, ...) {
    if (identical(substitute(x), quote(present))) stop("redundant all call")
    base::`all`(x, ...)
  }), parent = environment(f))
  x <- rep(1L, 6000L)
  expect_identical(f(x, x), fct_to_combine.default(x, x))
})

test_that("Reuse plain prefix codes for compact factor tuples", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("unname" = function(x, ...) {
    if (identical(substitute(x), quote(packed))) stop("redundant unname call")
    base::`unname`(x, ...)
  }), parent = environment(f))
  x <- factor(rep_len(1:3, 3000L))
  expect_identical(f(x, rep(1L, length(x))), fct_to_combine.default(x, rep(1L, length(x))))
})

test_that("Skip the wide packing loop for a single varying component", {
  f <- fct_to_combine.default
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(varying)) && !missing(i) && identical(substitute(i), quote(-1L))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  x <- factor(1:5000)
  expect_identical(f(x, rep(1L, length(x))), fct_to_combine.default(x, rep(1L, length(x))))
})

test_that("Combine two selected data columns without assembling a call", {
  d <- data.frame(a = c(1L, 2L, NA), b = c("x", "z", "q"))
  out <- fct_to_combine(d, c("b", "a"), "pair", sep = "/")
  expect_identical(out$pair, factor(c("x/1", "z/2", NA)))
  expect_identical(out[c("a", "b")], d)
})

test_that("Compare a pair of column selectors directly for duplicates", {
  d <- data.frame(one = 1:2, two = 3:4)
  expect_error(fct_to_combine(d, c(a = "one", b = "one")), "unique")
  expect_identical(as.character(fct_to_combine(d, c("one", "two"))$one_two), c("1 & 3", "2 & 4"))
})

test_that("Classify raw and non-vector combination inputs in one pass", {
  expect_error(fct_to_combine(as.raw(1:2), matrix(1:2)), "one-dimensional")
  expect_error(fct_to_combine(as.raw(1:2), 1:2), "Raw vectors")
  expect_identical(as.character(fct_to_combine(1:2, 4:3)), c("1 & 4", "2 & 3"))
})

test_that("Return an empty combination directly for validated zero-row native columns", {
  out <- fct_to_combine(integer(), character(), numeric())
  expect_identical(out, factor(character()))
  expect_error(fct_to_combine(integer(), 2L), "same length")
})

test_that("Encode short single integer inputs without building tuple groups", {
  x <- c(a = 9L, b = NA, c = -5L, d = 9L)
  expect_identical(fct_to_combine(x), factor(unname(x)))
  expect_identical(fct_to_combine(NA_integer_), factor(NA_integer_))
})

test_that("Encode one literal text cell without creating grouping keys", {
  expect_identical(fct_to_combine(c(row = "NA")), factor("NA"))
  expect_identical(fct_to_combine(NA_character_), factor(NA_character_))
})

test_that("Pack nine to twelve logical columns into bounded integer keys", {
  inputs <- lapply(1:10, function(j) rep(c(TRUE, j %% 2L == 0L, FALSE, NA), 1024L))
  out <- do.call(fct_to_combine, inputs)
  expected <- do.call(paste, c(inputs, list(sep = " & ")))
  expected[is.na(inputs[[1L]])] <- NA_character_
  expect_identical(out, factor(expected))
})

test_that("Reuse a shared logical flag for short repeated combination columns", {
  x <- c(row = TRUE, gap = NA, other = FALSE)
  out <- fct_to_combine(x, x)
  expect_identical(out, factor(c("TRUE & TRUE", NA, "FALSE & FALSE")))
})

test_that("Build the complete three-flag label order directly from observed bits", {
  g <- expand.grid(c(FALSE, TRUE), c(FALSE, TRUE), c(FALSE, TRUE))
  out <- fct_to_combine(g[[1]], g[[2]], g[[3]], sep = "/")
  expect_identical(out, factor(paste(g[[1]], g[[2]], g[[3]], sep = "/")))
})

test_that("Detect complete native time inputs without materializing missing-row masks", {
  x <- as.Date("2024-05-01") + c(2, 0, 1)
  out <- fct_to_combine(x, 1:3, sep = "/")
  expect_identical(out, factor(paste(x, 1:3, sep = "/")))
})

test_that("Reuse complete factor checks in combinations with classed columns", {
  x <- as.Date("2025-01-01") + c(0, 3, 1)
  y <- ordered(c("a", "b", "a"))
  expect_identical(fct_to_combine(x, y), factor(paste(x, y, sep = " & ")))
})

test_that("Share input encoding for short repeated factor pairs", {
  x <- ordered(c("m", "k", "m", NA), levels = c("m", "k", "z"))
  out <- fct_to_combine(x, x, sep = "/")
  expect_identical(out, factor(c("m/m", "k/k", "m/m", NA), levels = c("m/m", "k/k")))
})

test_that("Reuse missingness checks on adjacent ordinary fields in shorter tables", {
  x <- factor(c("a", NA, "b"))
  out <- fct_to_combine(x, x, x)
  expect_identical(out, factor(c("a & a & a", NA, "b & b & b")))
})

test_that("Reuse the first encoded column for separated aliases in wide input lists", {
  x <- rep(c("a", NA, "c", "b"), 400)
  v <- rep(c(1L, 3L, 2L, 2L), 400)
  out <- fct_to_combine(x, v, x, sep = "")
  expect_identical(out, factor(rep(c("a1a", NA, "c2c", "b2b"), 400)))
})

test_that("Avoid repeated incomplete masks for adjacent aliased fields", {
  x <- c(1, 2, NA, 4)
  y <- c("a", NA, "b", "c")
  expect_identical(fct_to_combine(x, y, y, sep = ""), factor(c("1aa", NA, NA, "4cc")))
})

test_that("Use compact integer tuple keys for medium length complete samples", {
  x <- rep(c(2L, 1L), 128)
  y <- rep(c("a", "a", "b", "b"), 64)
  expect_identical(fct_to_combine(x, y, sep = ":"), factor(paste(x, y, sep = ":")))
})

test_that("Derive compact field widths without extracting a second list of labels", {
  x <- rep(c(2L, 1L), 750)
  y <- rep(c("a", "b", "a"), 500)
  expect_identical(fct_to_combine(y, x, sep = ""), factor(paste0(y, x)))
})

test_that("Join pairs of compact combination labels without dynamic calls", {
  x <- rep(c("b", "a", "c"), 500)
  y <- rep(c(3L, 1L, 2L), 500)
  expect_identical(fct_to_combine(x, y, sep = "-"), factor(paste(x, y, sep = "-")))
})

test_that("Reuse shared codes instead of building a power of the same small dictionary", {
  x <- factor(rep(c("b", NA, "a"), 500L), levels = c("c", "b", "a"))
  out <- fct_to_combine(x, x, x, sep = "/")
  expect_identical(out, factor(rep(c("b/b/b", NA, "a/a/a"), 500L), levels = c("b/b/b", "a/a/a")))
})

test_that("Expand complete tuple grids directly from each field dictionary", {
  a <- rep(c("b", "a"), 600L)
  b <- rep(c("x", "y", "z"), 400L)
  out <- fct_to_combine(a, b, sep = "")
  expect_identical(out, factor(paste0(a, b), levels = c("ax", "ay", "az", "bx", "by", "bz")))
})

test_that("Pack compact categorical tables with up to twelve input columns", {
  d <- lapply(1:10, function(i) factor(rep(c("x", if (i %% 2L) "z" else "y"), 600L)))
  out <- do.call(fct_to_combine, d)
  expect_identical(out, factor(do.call(paste, c(d, list(sep = " & ")))))
})

test_that("Skip searches for varying components when every dimension varies", {
  x <- rep(1:4, 512L)
  y <- rep(letters[1:4], 512L)
  expect_identical(fct_to_combine(x, y, sep = ""), factor(paste0(x, y)))
})

test_that("Encode strictly ordered calendar fields without computing run widths", {
  x <- as.Date("2023-01-01") + 1100:1
  out <- fct_to_combine(x, rep("a", 1100L), sep = "/")
  expect_identical(out, factor(paste(x, "a", sep = "/")))
})

test_that("Order recurring decimal categories once and reuse the group codes", {
  x <- rep(c(3.25, -1.5, 1.5), 500L)
  out <- fct_to_combine(x, rep("X", 1500L), sep = "")
  expect_identical(out, factor(paste0(x, "X"), levels = c("-1.5X", "1.5X", "3.25X")))
})

test_that("Read distinct ordered combination label fields without a row gather", {
  x <- c(1L, 1L, 2L, 3L)
  y <- c("a", "b", "a", "z")
  expect_identical(fct_to_combine(x, y, sep = ""), factor(c("1a", "1b", "2a", "3z")))
})

test_that("Avoid sorting wide tuple representatives that are already in key order", {
  x <- rep(1:120, 10L)
  y <- rep(101:220, 10L)
  out <- fct_to_combine(x, y, sep = "-")
  expect_identical(as.integer(out), x)
  expect_identical(levels(out), paste(1:120, 101:220, sep = "-"))
})

test_that("Reuse the first field for direct ordering of single encoded columns", {
  x <- c(9.8, NA, 0.5, 1.5, 9.8, 1.5)
  expect_identical(fct_to_combine(x), factor(x))
})

test_that("Reuse the representative rows of repeated tuples already in order", {
  x <- c(1L, 1L, 1L, 2L, 2L, 2L)
  y <- c("a", "a", "b", "a", "a", "b")
  expect_identical(fct_to_combine(x, y, sep = ""), factor(paste0(x, y)))
})

test_that("Return empty native factor combinations before reading row endpoints", {
  x <- ordered(character(), levels = c("a", "b"))
  out <- tryCatch(fct_to_combine(logical(), x), error = identity)
  expect_identical(out, factor(character()))
})

test_that("Use the sole incomplete classed column as the combination mask", {
  a <- as.Date("2024-01-02") + c(0L, NA, 2L)
  b <- factor(c("x", "y", "z"))
  expect_identical(fct_to_combine(a, b, sep = "/"), factor(c("2024-01-02/x", NA, "2024-01-04/z")))
})

test_that("Keep the known order of a single observed tuple", {
  x <- rep("k", 12)
  expect_identical(fct_to_combine(x, factor(rep(2L, 12))), factor(rep("k & 2", 12)))
})

test_that("Verify a small decimal key set before grouping the entire combination column", {
  x <- rep(c(3.25, -1.5, 1.5), 800L)
  y <- factor(rep(c("a", "b"), length.out = length(x)))
  for (values in list(x, replace(x, 701L, -8.75))) {
    out <- fct_to_combine(values, y, sep = "/")
    labels <- paste(values, y, sep = "/")
    expect_identical(out, factor(labels, levels = unique(labels[order(values, y)])))
  }
})
