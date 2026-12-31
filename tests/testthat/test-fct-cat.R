test_that("factor dot selectors never flatten dimensional level arrays", {
  x <- factor(letters[1:3])
  expect_error(fct_cat(x, matrix(c("c", "a"))), "dimensions")
  expect_error(fct_cat(x, AB = matrix(c("a", "b"))), "dimensions")
  expect_identical(levels(fct_cat(x, c("c", "a"))), c("c", "a", "b"))
  expect_identical(as.character(fct_cat(x, AB = c("a", "b"))), c("AB", "AB", "c"))
})

test_that("factor modes reject dimensional switches references and labels", {
  x <- factor(c("a", "b", "c"))
  for (flag in c(TRUE, FALSE)) expect_error(fct_cat(x, reverse = matrix(flag)), "reverse")
  for (reference in list(matrix(0), matrix("a")))
    expect_error(fct_cat(x, ref_idx = reference), "ref_idx")
  expect_error(fct_cat(x, new_labels = matrix(LETTERS[1:3])), "new_labels")
  expect_identical(fct_cat(x, ref_idx = 0), x)
  expect_identical(levels(fct_cat(x, reverse = TRUE)), c("c", "b", "a"))
})

test_that("recoding into an unmatched level keeps every observation", {
  x <- factor(c("a", "b", "c", NA), levels = letters[1:4])
  expected <- factor(c("b", "b", "c", NA), levels = c("b", "c"))

  expect_identical(fct_cat(x, b = "a"), expected)
  expect_identical(fct_cat(x, b = 1L), expected)
  expect_identical(fct_cat(x, groups = list(b = 1L)), expected)
  expect_identical(fct_to_group(x, list(b = 1L)), expected)
  expect_identical(levels(x), letters[1:4])
  expect_identical(as.character(x), c("a", "b", "c", NA_character_))
})

test_that("recoding retains group-first ordering and drops unused levels", {
  x <- factor(c("a", "b", "c"), levels = letters[1:4])
  expect_identical(fct_cat(x, Z = "c"),
                   factor(c("a", "b", "Z"), levels = c("Z", "a", "b")))
})

test_that("binary reference labels cannot collide with the other group", {
  x <- factor(c("Oth", "a"), levels = c("Oth", "a"))
  expect_error(fct_cat(x, ref_idx = 1L), "conflicts with.*Oth")
  expect_identical(fct_cat(x, ref_idx = 2L),
                   factor(c("Oth", "a"), levels = c("a", "Oth")))
  expect_identical(fct_cat(factor("Oth"), ref_idx = 1L), factor("Oth"))
})

test_that("dots cannot be silently ignored by another factor mode", {
  x <- factor(letters[1:3])
  expect_error(fct_cat(x, A = "a", reverse = TRUE), "Only one mode")
  expect_error(fct_cat(x, "b", ref_idx = 1L), "Only one mode")
  expect_error(fct_cat(x, A = "a", groups = list(B = 2L)), "Only one mode")
  expect_error(fct_cat(x, A = "a", new_labels = LETTERS[1:3]), "Only one mode")
  expect_error(fct_cat(x, stop("dots must not be evaluated"), reverse = TRUE),
               "Only one mode")
  expect_identical(fct_cat(x, reverse = FALSE), x)
  expect_identical(fct_cat(x, A = "a", reverse = FALSE),
                   factor(c("A", "b", "c")))
})

test_that("factor modes validate logical flags and finite integer indices", {
  x <- factor(letters[1:3])
  for (flag in list(NA, NULL, 1, c(TRUE, FALSE))) {
    expect_error(fct_cat(x, reverse = flag), "single.*logical")
  }
  for (idx in list(NA_integer_, NaN, Inf, -Inf, 1.5, 1 + 1i)) {
    expect_no_warning(expect_error(fct_cat(x, ref_idx = idx), "finite integer"))
    expect_no_warning(expect_error(fct_cat(x, groups = list(A = idx)), "finite integer"))
    expect_no_warning(expect_error(fct_cat(x, idx), "finite integer"))
  }
  expect_no_warning(expect_error(fct_cat(x, 1e20), "between"))
  expect_error(fct_cat(x, "a", "a"), "duplicated")
  expect_error(fct_cat(x, groups = setNames(list(1L), "")), "non-empty names")
  expect_error(fct_cat(x, groups = setNames(list(1L), NA_character_)), "non-empty names")
})

test_that("recoding resolves each group's index or label before checking it", {
  x <- factor(c("a", "b", "c", NA))
  expect_identical(fct_cat(x, A = 1L, B = "b"),
                   factor(c("A", "B", "c", NA)))
  expect_error(fct_cat(x, A = "typo"), "not found.*typo")
  expect_error(fct_cat(x, A = 1L, B = "a"), "non-unique")
  expect_error(fct_cat(x, A = list("a")), "character.*integer")
  expect_identical(fct_cat(x, groups = list(A = 1L, A = 2L)),
                   factor(c("A", "A", "c", NA)))
})

test_that("factor operations preserve explicit missing levels and metadata", {
  x <- factor(c("a", NA, "b", "a"),
              levels = c("a", "b", "unused", NA),
              exclude = NULL, ordered = TRUE)
  is.na(x) <- c(FALSE, FALSE, FALSE, TRUE)
  names(x) <- paste0("r", 1:4)
  attr(x, "label") <- "Clinical grade"
  original <- x

  results <- list(
    reverse = fct_cat(x, reverse = TRUE),
    reorder = fct_cat(x, "b"),
    recode = fct_cat(x, AB = c("a", "b")),
    group = fct_cat(x, groups = list(AB = 1:2)),
    wrapper = fct_to_group(x, list(AB = 1:2)),
    binary = fct_cat(x, ref_idx = 1L),
    relabel = fct_cat(x, new_labels = c("A", "B", "U", "Missing"))
  )
  for (result in results) {
    expect_identical(class(result), class(x))
    expect_identical(names(result), names(x))
    expect_identical(attr(result, "label"), "Clinical grade")
    expect_identical(is.na(as.integer(result)), c(FALSE, FALSE, FALSE, TRUE))
  }
  expect_identical(levels(results[["reverse"]]), rev(levels(x)))
  expect_identical(levels(results[["reorder"]]), c("b", "a", "unused", NA))
  expect_identical(levels(results[["recode"]]), c("AB", NA_character_))
  expect_identical(as.integer(results[["recode"]]), c(1L, 2L, 1L, NA_integer_))
  expect_identical(x, original)
})

test_that("relabelling preserves metadata and base merging semantics", {
  x <- factor(c("a", "b", "c", NA), levels = letters[1:4])
  attr(x, "label") <- "Grade"
  for (labels in list(LETTERS[1:4], c("A", "A", "C", "U"),
                     c("A", NA, "C", "U"), setNames(LETTERS[1:4], 1:4), 1:4)) {
    expected <- x
    levels(expected) <- labels
    expect_identical(fct_cat(x, new_labels = labels), expected)
    expect_identical(fct_label(x, labels), expected)
    df <- data.frame(grade = x, id = 1:4)
    result <- fct_label(df, grade, labels)
    expect_identical(result[["grade"]], expected)
    expect_identical(result[["id"]], df[["id"]])
  }
})

test_that("rowwise relabelling rebuilds grouping keys", {
  data <- dplyr::rowwise(tibble::tibble(g = factor(c("a", "a", "b")), value = 1:3), g)
  original <- data
  result <- fct_label(data, g, c("A", "B"))
  expect_s3_class(result, "rowwise_df")
  expect_identical(dplyr::group_vars(result), "g")
  expect_identical(as.character(dplyr::group_keys(result)$g), c("A", "A", "B"))
  summary <- dplyr::summarise(result, total = sum(value), .groups = "drop")
  expect_identical(as.character(summary$g), c("A", "A", "B"))
  expect_identical(summary$total, 1:3)
  expect_identical(data, original)
})

test_that("fct_label rejects selectors that are not single column names", {
  data <- data.frame(first = factor(c("a", "b")),
                     grade = factor(c("a", "b")))
  original <- data
  for (selector in list(NULL, character(), NA_character_, "",
                        c("first", "grade"), c(grade = "grade", first = "first"),
                        2, TRUE, factor("grade"), list("grade"),
                        matrix("grade"), array("grade", c(1, 1, 1)))) {
    expect_error(fct_label(data, identity(selector), c("A", "B")),
                 "var.*single.*string", class = "rlang_error")
    expect_identical(data, original)
  }
  expect_error(fct_label(data, labels = c("A", "B")),
               "var.*single.*string", class = "rlang_error")
})

test_that("fct_label cannot use typed selectors as positional indices", {
  data <- data.frame(first = factor(c("a", "b")),
                     second = factor(c("a", "b")))
  for (case in list(list(names = c("2", "other"), selector = 2),
                    list(names = c("other", "TRUE"), selector = TRUE),
                    list(names = c("other", "grade"), selector = factor("grade")))) {
    names(data) <- case[["names"]]
    original <- data
    expect_error(fct_label(data, case[["selector"]], c("A", "B")),
                 "var.*single.*string", class = "rlang_error")
    expect_identical(data, original)
  }
})

test_that("fct_label rejects ambiguous duplicated column names", {
  data <- data.frame(first = factor(c("a", "b")),
                     second = factor(c("a", "b")))
  names(data) <- c("grade", "grade")
  original <- data
  expect_error(fct_label(data, grade, stop("labels must not be evaluated")),
               "grade.*more than once", class = "rlang_error")
  expect_error(fct_label(data, "grade", c("A", "B")),
               "grade.*more than once", class = "rlang_error")
  expect_identical(data, original)
})

test_that("fct_label keeps bare names separate from caller expressions", {
  data <- data.frame(first = factor(c("a", "b")),
                     grade = factor(c("a", "b")))
  expected <- data
  levels(expected[["grade"]]) <- c("A", "B")
  grade <- "first"
  selected <- "grade"
  expect_identical(fct_label(data, grade, c("A", "B")), expected)
  expect_identical(fct_label(data, "grade", c("A", "B")), expected)
  expect_identical(fct_label(data, identity(selected), c("A", "B")), expected)
  expect_identical(fct_label(data, !!selected, c("A", "B")), expected)
  column <- rlang::quo(grade)
  expect_identical(fct_label(data, !!column, c("A", "B")), expected)
  expect_identical(fct_label(data, setNames("grade", "ignored"), c("A", "B")),
                   expected)
  expect_error(fct_label(data, selected, stop("labels must not be evaluated")),
               "selected.*not found", class = "rlang_error")
  expect_error(fct_label(data, "gra", stop("labels must not be evaluated")),
               "gra.*not found", class = "rlang_error")
})

test_that("fct_label evaluates a selector expression only once", {
  data <- data.frame(grade = factor(c("a", "b")))
  calls <- 0L
  select_column <- function() {
    calls <<- calls + 1L
    "grade"
  }
  result <- fct_label(data, select_column(), c("A", "B"))
  expect_identical(calls, 1L)
  expect_identical(as.character(result[["grade"]]), c("A", "B"))
})

test_that("fct_label accepts exact nonstandard column names", {
  data <- data.frame(first = factor(c("a", "b")),
                     second = factor(c("a", "b")))
  for (name in c("2", "TRUE", "NA", "clinical grade", " grade ", " ",
                 "\u7b49\u7ea7")) {
    names(data) <- c("other", name)
    expected <- data
    levels(expected[[name]]) <- c("A", "B")
    expect_identical(fct_label(data, identity(name), c("A", "B")), expected)
    expect_identical(fct_label(data, !!rlang::sym(name), c("A", "B")), expected)
  }
  data <- data.frame(grade = factor(c("a", "b")), first = 1:2, second = 3:4)
  names(data) <- c("grade", "other", "other")
  expected <- data
  levels(expected[["grade"]]) <- c("A", "B")
  expect_identical(fct_label(data, grade, c("A", "B")), expected)
})

test_that("fct_label preserves frame classes and grouping metadata", {
  data <- tibble::tibble(grade = ordered(c("a", "b", "a")), value = 1:3)
  attr(data[["grade"]], "label") <- "Grade"
  expected <- data
  levels(expected[["grade"]]) <- c("A", "B")
  constructors <- list(as.data.frame, identity,
                       function(x) dplyr::group_by(x, grade, .drop = FALSE),
                       function(x) dplyr::rowwise(x, grade))
  for (construct in constructors) {
    frame <- construct(data)
    original <- frame
    result <- fct_label(frame, grade, c("A", "B"))
    expect_identical(result, construct(expected))
    expect_identical(fct_label(frame, "grade", c("A", "B")), result)
    expect_error(fct_label(frame, c("grade", "value"),
                           stop("labels must not be evaluated")),
                 "var.*single.*string", class = "rlang_error")
    expect_identical(frame, original)
  }
})

test_that("fct_label preserves empty and missing columns after selection", {
  for (values in list(factor(character()),
                      factor(character(), levels = c("a", "b")),
                      factor(rep(NA_character_, 3)),
                      factor(rep(NA_character_, 3), levels = c("a", "b")),
                      factor(c("a", NA), levels = c("a", NA), exclude = NULL))) {
    data <- data.frame(grade = values, id = seq_along(values))
    labels <- LETTERS[seq_len(nlevels(values))]
    expected <- data
    levels(expected[["grade"]]) <- labels
    expect_identical(fct_label(data, grade, labels), expected)
    expect_identical(fct_label(data, "grade", labels), expected)
  }
  expect_error(fct_label(data.frame(), "grade", c("A", "B")),
               "grade.*not found", class = "rlang_error")
})

test_that("fct_label does not mutate a data.table through selection", {
  skip_if_not_installed("data.table")
  data <- data.table::data.table(first = factor(c("a", "b")),
                                  grade = factor(c("a", "b")))
  original <- data.table::copy(data)
  expect_error(fct_label(data, factor("grade"),
                         stop("labels must not be evaluated")),
               "var.*single.*string", class = "rlang_error")
  result <- fct_label(data, grade, c("A", "B"))
  expect_identical(as.character(result[["grade"]]), c("A", "B"))
  expect_identical(result[["first"]], original[["first"]])
  expect_identical(class(result), class(data))
  expect_identical(data, original)
})

test_that("fct_label refreshes affected data.table keys and indices", {
  skip_if_not_installed("data.table")
  data <- data.table::data.table(grade = factor(letters[1:4]), value = 1:4)
  data.table::setkeyv(data, "grade")
  data.table::setindexv(data, c("grade", "value"))
  data.table::setindexv(data, "value")
  original <- data.table::copy(data)
  result <- fct_label(data, grade, c("A", "B", "A", "B"))
  expect_null(data.table::key(result))
  expect_identical(data.table::indices(result), "value")
  expect_identical(as.character(result[["grade"]]), c("A", "B", "A", "B"))
  expect_identical(data, original)
})

test_that("fct_to_group only evaluates naming controls for unnamed groups", {
  x <- factor(letters[1:3])
  expect_identical(fct_to_group(x, list(AB = 1:2, C = 3),
                                name_prefix = stop("prefix evaluated"),
                                name_sep = stop("separator evaluated")),
                   factor(c("AB", "AB", "C")))
  for (arg in c("name_prefix", "name_sep")) {
    for (bad in list(NULL, NA_character_, c("a", "b"), matrix("g"), 1)) {
      args <- list(x = x, g_lis = list(1:2))
      args[arg] <- list(bad)
      expect_error(do.call(fct_to_group, args), arg)
    }
  }
  result <- fct_to_group(x, list(AB = 1:2, 3), name_prefix = "G", name_sep = "+")
  expect_identical(as.character(result), c("AB", "AB", "G3"))
})

test_that("empty and entirely missing factors keep valid levels", {
  empty <- factor(character())
  expect_identical(fct_cat(empty, reverse = TRUE), empty)
  expect_identical(fct_cat(empty, new_labels = character()), empty)
  x <- factor(rep(NA_character_, 3), levels = letters[1:3])
  expect_identical(fct_cat(x, AB = 1:2), factor(rep(NA_character_, 3)))
  expect_identical(levels(fct_cat(x, reverse = TRUE)), rev(levels(x)))
})

test_that("changed levels discard matrix contrasts but retain other metadata", {
  x <- factor(rep(letters[1:3], 2))
  contrasts(x) <- contr.sum(3)
  attr(x, "label") <- "Grade"
  original <- x
  results <- list(
    fct_cat(x, reverse = TRUE), fct_cat(x, "c"),
    fct_cat(x, AB = 1:2), fct_cat(x, ref_idx = 1L),
    fct_to_group(x, list(AB = 1:2)),
    fct_cat(x, new_labels = LETTERS[1:3]),
    fct_cat(x, new_labels = c("A", "A", "C")),
    fct_label(x, LETTERS[1:3])
  )
  for (result in results) {
    expect_null(attr(result, "contrasts"))
    expect_identical(attr(result, "label"), "Grade")
  }
  grouped <- fct_cat(x, AB = 1:2)
  design <- model.matrix(~ grouped)
  expect_identical(ncol(design), 2L)
  expect_identical(qr(design)[["rank"]], 2L)
  expect_false(anyNA(coef(lm(seq_along(grouped) ~ grouped))))
  expect_identical(x, original)
  expect_identical(attr(fct_cat(x, "a"), "contrasts"), attr(x, "contrasts"))
  expect_identical(attr(fct_cat(x, a = "a"), "contrasts"), attr(x, "contrasts"))
  expect_identical(attr(fct_cat(x, new_labels = levels(x)), "contrasts"),
                   attr(x, "contrasts"))
})

test_that("named contrast functions remain usable after regrouping", {
  x <- factor(rep(letters[1:3], 2))
  contrasts(x) <- "contr.sum"
  result <- fct_cat(x, AB = 1:2)
  expect_identical(attr(result, "contrasts"), "contr.sum")
  expect_identical(dim(contrasts(result)), c(2L, 1L))
  expect_identical(ncol(model.matrix(~ result)), 2L)
})

test_that("changed levels also discard sparse contrast matrices", {
  skip_if_not_installed("Matrix")
  x <- factor(rep(letters[1:3], 2))
  contrasts(x) <- contr.treatment(3, sparse = TRUE)
  result <- fct_cat(x, AB = 1:2)
  expect_null(attr(result, "contrasts"))
  expect_identical(ncol(model.matrix(~ result)), 2L)
})

test_that("replacement labels cannot invoke list-based grouping", {
  x <- factor(c("a", "b"))
  data <- data.frame(grade = x, id = 1:2)
  original <- data
  for (labels in list(list("A", "B"),
                      list(A = c("a", "b"), B = character()),
                      data.frame(label = c("A", "B")),
                      expression(A, B))) {
    expect_error(fct_cat(x, new_labels = labels), "atomic vector")
    expect_error(fct_label(x, labels), "atomic vector")
    expect_error(fct_label(data, grade, labels), "atomic vector")
  }
  expect_identical(fct_cat(x, new_labels = 1:2), factor(c("1", "2")))
  expect_identical(data, original)
})

test_that("many recode groups validate all old levels together", {
  old <- sprintf("L%03d", 1:200)
  labels <- sprintf("G%02d", 1:40)
  x <- factor(c(old, NA), levels = old)
  recode <- split(old, rep(labels, each = 5))
  expected <- factor(c(rep(labels, each = 5), NA), levels = labels)
  expect_identical(do.call(fct_cat, c(list(x), recode)), expected)
  indices <- split(seq_along(old), rep(labels, each = 5))
  expect_identical(fct_cat(x, groups = indices), expected)
  recode[[40]] <- c(recode[[40]], "unknown")
  expect_error(do.call(fct_cat, c(list(x), recode)), "not found.*unknown")
  expect_error(fct_cat(x, missing = NA_character_), "not found")
})

test_that("unchanged ordering preserves complete factor attributes", {
  x <- ordered(c("a", NA, "b", "a"),
               levels = c("a", "b", NA), exclude = NULL)
  is.na(x) <- c(FALSE, FALSE, FALSE, TRUE)
  names(x) <- paste0("r", seq_along(x))
  attr(x, "label") <- "Grade"
  contrasts(x) <- contr.sum(3)
  original <- x
  expect_identical(fct_cat(x, 1L), original)
  expect_identical(fct_cat(x, seq_len(nlevels(x))), original)
  expect_identical(fct_cat(x, levels(x)), original)
  expect_identical(x, original)

  single <- ordered(c("a", NA))
  attr(single, "label") <- "Single level"
  expect_identical(fct_cat(single, reverse = TRUE), single)
  empty <- factor(character())
  expect_identical(fct_cat(empty, integer()), empty)
  expect_identical(fct_cat(empty, reverse = TRUE), empty)
})

test_that("integer64 indices use their values in every factor mode", {
  skip_if_not_installed("bit64")
  x <- factor(c("a", "b", "c", NA))
  idx <- bit64::as.integer64(c(3L, 1L))
  expected <- factor(c("CA", "b", "CA", NA), levels = c("CA", "b"))
  expect_identical(fct_cat(x, CA = idx), expected)
  expect_identical(fct_cat(x, groups = list(CA = idx)), expected)
  expect_identical(fct_to_group(x, list(CA = idx)), expected)
  expect_identical(fct_cat(x, idx),
                   factor(c("a", "b", "c", NA), levels = c("c", "a", "b")))
  expect_identical(fct_cat(x, ref_idx = idx),
                   factor(c("c_a", "Oth", "c_a", NA), levels = c("c_a", "Oth")))
  too_large <- bit64::as.integer64("9007199254740993")
  expect_no_warning(expect_error(fct_cat(x, ref_idx = too_large), "between"))
  expect_identical(as.character(x), c("a", "b", "c", NA_character_))
})

test_that("serialized integer64 factor arguments work in fresh R processes", {
  skip_if_not_installed("bit64")
  functions <- c("fct_cat", "fct_to_group", "fct_num", ".as_factor",
                 ".check_integer_index", ".recode_factor", ".do_binary",
                 ".relevel_factor", ".factor_attributes", ".register_integer64",
                 ".fct_num_cut", ".make_default_bin_labels", ".make_break_labels", ".factor_tally")
  ns <- environment(fct_cat)
  isolated <- new.env(parent = baseenv())
  for (name in functions[vapply(functions, exists, logical(1L), envir = ns)]) {
    fn <- get(name, envir = ns)
    environment(fn) <- isolated
    assign(name, fn, envir = isolated)
  }
  directory <- withr::local_tempdir()
  fixture <- file.path(directory, "fixture.rds")
  script <- file.path(directory, "cold.R")
  output <- file.path(directory, "result.rds")
  saveRDS(list(functions = as.list(isolated), libs = .libPaths(),
               scalar = bit64::as.integer64(3), vector = bit64::as.integer64(c(3, 1)),
               labels = bit64::as.integer64(c(3, 1, 2))), fixture)
  writeLines(c(
    "args <- commandArgs(TRUE)",
    "fixture <- readRDS(args[[1]])",
    ".libPaths(fixture[['libs']])",
    "stopifnot(!'bit64' %in% loadedNamespaces())",
    "list2env(fixture[['functions']], .GlobalEnv)",
    "x <- factor(c('a', 'b', 'c', NA))",
    "result <- switch(args[[2]],",
    " ref = fct_cat(x, ref_idx = fixture[['scalar']]),",
    " reorder = fct_cat(x, fixture[['vector']]),",
    " named = fct_to_group(x, list(A = fixture[['vector']])),",
    " auto = fct_to_group(x, list(fixture[['vector']])),",
    " factor = fct_cat(fixture[['labels']], reverse = TRUE),",
    " labels = fct_cat(x, new_labels = fixture[['labels']]),",
    " quantile = fct_num(1:12, nbins = fixture[['scalar']]),",
    " equal = fct_num(1:12, nbins = fixture[['scalar']], type = 'equal'))",
    "saveRDS(result, args[[3]])"
  ), script)
  x <- factor(c("a", "b", "c", NA))
  expected <- list(ref = fct_cat(x, ref_idx = 3L), reorder = fct_cat(x, c(3L, 1L)),
                    named = fct_to_group(x, list(A = c(3L, 1L))),
                    auto = fct_to_group(x, list(c(3L, 1L))),
                    factor = factor(c("3", "1", "2"), levels = c("3", "2", "1")),
                    labels = fct_cat(x, new_labels = c("3", "1", "2")),
                    quantile = fct_num(1:12, nbins = 3),
                    equal = fct_num(1:12, nbins = 3, type = "equal"))
  for (mode in names(expected)) {
    status <- system2(file.path(R.home("bin"), "Rscript"),
                       c("--vanilla", shQuote(script), shQuote(fixture), mode, shQuote(output)),
                       stdout = TRUE, stderr = TRUE)
    expect_null(attr(status, "status"), info = paste(mode, paste(status, collapse = "\n")))
    if (is.null(attr(status, "status"))) expect_identical(readRDS(output), expected[[mode]])
  }
})

test_that("reorder vector names do not change levels or contrasts", {
  x <- factor(rep(letters[1:3], each = 2))
  contrasts(x) <- contr.sum(3)
  names(x) <- paste0("r", seq_along(x))
  original <- x
  result <- fct_cat(x, c(first = "a"))
  expect_identical(result, original)
  expect_identical(model.matrix(~ grade, data.frame(grade = result)),
                   model.matrix(~ grade, data.frame(grade = original)))
  expect_identical(fct_cat(x, c(first = "c", second = "b")),
                   fct_cat(x, "c", "b"))
  expect_identical(x, original)
})

test_that("converted replacement labels are checked before updating levels", {
  methods <- get(".__S3MethodsTable__.", envir = asNamespace("base"))
  rlang::local_bindings(as.character.fct_cat_labels = function(x, ...) {
    attr(x, "converted")
  }, .env = methods)
  x <- factor(c("a", "b"))
  labels <- structure(c("A", "B"), class = "fct_cat_labels",
                      converted = c("X", "X"))
  expected <- factor(c("X", "X"))
  expect_identical(fct_cat(x, new_labels = labels), expected)
  expect_identical(fct_label(x, labels), expected)
  data <- data.frame(grade = x)
  expect_identical(fct_label(data, grade, labels)[["grade"]], expected)
  attr(labels, "converted") <- c("X", NA_character_)
  expect_identical(fct_cat(x, new_labels = labels), factor(c("X", NA)))
  attr(labels, "converted") <- "X"
  expect_error(fct_cat(x, new_labels = labels), "After conversion.*length")
  expect_error(fct_label(data, grade, labels), "After conversion.*length")
  expect_identical(data[["grade"]], x)
})

test_that("binary conversion requires at least one reference index", {
  x <- factor(c("a", "b", NA))
  expect_error(fct_cat(x, ref_idx = integer()), "at least one")
  expect_error(fct_cat(x, ref_idx = numeric()), "at least one")
  expect_error(fct_cat(factor(character()), ref_idx = integer()), "at least one")
  expect_identical(fct_cat(x, ref_idx = 1:2), factor(c("a_b", "a_b", NA)))
})

test_that("grouping wrappers use core validation without max warnings", {
  x <- factor(c("a", "b", NA), levels = letters[1:3])
  expect_no_warning(expect_identical(fct_to_group(x, list(A = integer())),
                                      factor(c("a", "b", NA))))
  for (idx in list(NA_integer_, Inf, 1.5, 1 + 1i)) {
    expect_no_warning(expect_error(fct_to_group(x, list(A = idx)), "finite integer"))
  }
  expect_no_warning(expect_error(fct_to_group(x, list(A = 4L)), "between"))
  expect_identical(fct_to_group(x, list(2L, 1L)),
                   factor(c("g1", "g2", NA), levels = c("g2", "g1")))
})

test_that("reordering cannot mix labels and positions", {
  x <- factor(c("b", "1", "2"), levels = c("b", "1", "2"))
  expect_error(fct_cat(x, 1L, "b"), "cannot mix")
  expect_error(fct_cat(x, "b", 1L), "cannot mix")
  expect_identical(fct_cat(x, "1", "2"),
                   factor(c("b", "1", "2"), levels = c("1", "2", "b")))
})

test_that("reordering normalizes each numeric argument before combining", {
  skip_if_not_installed("bit64")
  x <- factor(letters[1:3])
  expect_identical(fct_cat(x, 1L, bit64::as.integer64(3L)),
                   factor(letters[1:3], levels = c("a", "c", "b")))
})

test_that("changed level mappings discard obsolete reorder scores", {
  x <- stats::reorder(factor(rep(letters[1:3], each = 2)), 1:6)
  attr(x, "label") <- "Grade"
  original <- x
  results <- list(fct_cat(x, reverse = TRUE), fct_cat(x, "c"),
                  fct_cat(x, AB = 1:2), fct_cat(x, ref_idx = 1L),
                  fct_to_group(x, list(AB = 1:2)),
                  fct_label(x, LETTERS[1:3]),
                  fct_cat(x, a = "b", b = "a"))
  for (result in results) {
    expect_null(attr(result, "scores"))
    expect_identical(attr(result, "label"), "Grade")
  }
  expect_identical(fct_cat(x, "a"), original)
  expect_identical(fct_cat(x, a = "a"), original)
  expect_identical(fct_cat(x, new_labels = levels(x)), original)
  expect_identical(x, original)
})

test_that("unchanged replacement labels retain base missing-label semantics", {
  x <- factor(c("a", NA), levels = c("a", NA), exclude = NULL)
  expected <- x
  levels(expected) <- levels(x)
  expect_identical(fct_cat(x, new_labels = levels(x)), expected)
  expect_identical(levels(x), c("a", NA_character_))
  empty <- factor(character())
  attr(empty, "label") <- "Empty"
  expect_identical(fct_cat(empty, new_labels = character()), empty)
})


test_that("ref_idx also takes the reference levels by name", {
  x <- factor(c("Yes", "No", "No", "Unknown", "Yes"),
              levels = c("Yes", "No", "Unknown"))
  expect_identical(fct_cat(x, ref_idx = "No"), fct_cat(x, ref_idx = 2L))
  expect_identical(fct_cat(x, ref_idx = c("Unknown", "Yes")),
                   fct_cat(x, ref_idx = c(3L, 1L)))
  expect_identical(levels(fct_cat(x, ref_idx = "No")), c("No", "Oth"))
  # A character vector is coerced to a factor first, as for indices.
  expect_identical(fct_cat(c("b", "a", "c"), ref_idx = "c"),
                   fct_cat(c("b", "a", "c"), ref_idx = 3L))
  expect_error(fct_cat(x, ref_idx = c("No", "Maybe")),
               "ref_idx.*not found.*Maybe")
  expect_error(fct_cat(x, ref_idx = NA_character_), "not found")
  expect_error(fct_cat(x, ref_idx = character()), "at least one")
})


test_that("binary_ref, the former name of ref_idx, still works with a warning", {
  x <- factor(c("a", "b", "c", "b"))
  expect_warning(old <- fct_cat(x, binary_ref = 2L),
                 "binary_ref.*deprecated.*ref_idx")
  expect_identical(old, fct_cat(x, ref_idx = 2L))
  expect_warning(expect_identical(fct_cat(x, binary_ref = "c"),
                                  fct_cat(x, ref_idx = 3L)), "deprecated")
  expect_error(fct_cat(x, ref_idx = 1L, binary_ref = 1L),
               "ref_idx.*only.*binary_ref")
  expect_identical(names(formals(fct_cat)),
                   c("x", "...", "reverse", "ref_idx", "groups",
                     "new_labels", "binary_ref"))
})


test_that("ref_idx = 0 is the same as NULL: nothing collapses", {
  x <- factor(c("a", "b", "c", "b"))
  expect_identical(fct_cat(x, ref_idx = 0), x)
  expect_identical(fct_cat(x, ref_idx = 0L), x)
  expect_identical(fct_cat(c("b", "a"), ref_idx = 0), factor(c("b", "a")))
  # It is not an active mode, so another mode still runs.
  expect_identical(fct_cat(x, "c", ref_idx = 0), fct_cat(x, "c"))
  expect_identical(fct_cat(x, reverse = TRUE, ref_idx = 0),
                   fct_cat(x, reverse = TRUE))
  # Only a single 0 means "none"; a 0 among indices is still out of range.
  expect_error(fct_cat(x, ref_idx = c(0, 1)), "between 1 and 3")
  expect_warning(expect_identical(fct_cat(x, binary_ref = 0), x), "deprecated")
})

test_that("group wrappers reject dimensional list containers", {
  x <- factor(c("a", "b", "c"))
  groups <- structure(list(1:2, 3L), dim = c(2L, 1L))
  expect_error(fct_to_group(x, groups), "g_lis.*list")
  expect_identical(levels(fct_to_group(x, list(1:2, 3L))), c("g1/2", "g3"))
})

test_that("plain integer selectors avoid redundant numeric conversion scans", {
  fn <- .check_integer_index
  e <- new.env(parent = environment(fn))
  examined <- 0L
  e$is.finite <- function(x) {
    examined <<- examined + length(x)
    base::is.finite(x)
  }
  e$trunc <- function(x) {
    examined <<- examined + length(x)
    base::trunc(x)
  }
  environment(fn) <- e
  x <- seq_len(100000)
  expect_identical(fn(x, "indices", length(x)), x)
  expect_identical(examined, 0L)
  expect_error(fn(c(1L, NA_integer_), "indices", 2), "finite integer")
  expect_error(fn(c(0L, 2L), "indices", 2), "between 1")
  expect_error(fn(c(1, 1.5), "indices", 2), "finite integer")
})

test_that("factor helpers preserve close numeric identities and numeric ordering", {
  x <- c(high = 10, near = 1 + .Machine$double.eps, low = 1, missing = NA_real_)
  actual <- fct_cat(x)
  expect_identical(as.integer(actual), c(3L, 2L, 1L, NA_integer_))
  expect_identical(as.numeric(levels(actual)), sort(unname(x), na.last = NA))
  expect_identical(names(actual), names(x))
  expect_identical(as.character(fct_to_group(x, list(small = 1:2))),
    c("10", "small", "small", NA_character_))
  ordinary <- c(y = 12.5, x = 2.5, z = NA_real_)
  expect_identical(fct_cat(ordinary), factor(ordinary))
})

test_that("factor grouping recodes each checked index once", {
  check <- .check_integer_index
  checks <- 0L
  testthat::local_mocked_bindings(.check_integer_index = function(...) {
    checks <<- checks + 1L
    check(...)
  }, .package = "UtilsR")
  values <- ordered(letters[1:4], levels = letters[1:5])
  groups <- list(early = c(1L, 3L), late = 2L)
  direct <- fct_cat(values, groups = groups)
  expect_identical(checks, 2L)
  checks <- 0L
  wrapped <- fct_to_group(values, groups)
  expect_identical(checks, 2L)
  expect_identical(direct, wrapped)
  expect_identical(as.character(direct), c("early", "late", "early", "d"))
  expect_true(is.ordered(direct))
})

test_that("factor grouping rejects shaped lists before inspecting values", {
  shaped <- structure(list(early = 1L, late = 2L), dim = c(1L, 2L))
  for (bad in list(shaped, data.frame(early = 1L, late = 2L))) {
    expect_error(fct_cat(stop("input inspected"), groups = bad), "groups.*named list")
  }
  expect_identical(as.character(fct_cat(factor(c("a", "b")), groups = list(first = 1L))),
                   c("first", "b"))
})

test_that("factor relabelling checks column names once", {
  d <- as.data.frame(setNames(rep(list(1:3), 128L), paste0("column", seq_len(128L))))
  d$grade <- factor(c("a", "b", "a"))
  fn <- fct_label.data.frame
  env <- new.env(parent = environment(fn))
  env[["%in%"]] <- function(x, table) {
    if (identical(table, names(d))) stop("searched column names twice")
    base::`%in%`(x, table)
  }
  environment(fn) <- env
  result <- fn(d, grade, c("A", "B"))
  expect_identical(levels(result$grade), c("A", "B"))
  expect_identical(result[names(d)[1:128]], d[names(d)[1:128]])
})

test_that("factor recoding compacts observed levels through their target positions", {
  x <- structure(c(3L, 1L, 4L, NA_integer_, 3L), names = letters[1:5],
    levels = c("a", "unused", "b", NA_character_, "other"),
    class = c("ordered", "factor"))
  changes <- list(b = "a", dropped = "unused")
  expected <- .recode_factor(x, changes)
  fn <- .recode_factor
  env <- new.env(parent = environment(fn))
  env[["%in%"]] <- function(...) stop("matched displayed labels again")
  environment(fn) <- env
  expect_identical(fn(x, changes), expected)
  expect_identical(levels(expected), c("b", NA_character_))
})

test_that("factor conversion retains calendar period components", {
  skip_if_not_installed("lubridate")
  p <- lubridate::period(months = c(3L, 1L, 2L, NA_integer_, 3L))
  expected <- factor(as.character(p))
  expect_identical(fct_cat(p), expected)
  expect_identical(fct_cat(p, reverse = TRUE), fct_cat(expected, reverse = TRUE))
})

test_that("time factor conversion preserves distinct instants with the same labels", {
  dates <- stats::setNames(as.Date(c(.75, .25, 1.25, NA), origin = "1970-01-01"), letters[1:4])
  timestamps <- as.POSIXct("2026-11-01 05:30:00", tz = "UTC") + c(3600, 0, 7200, NA)
  attr(timestamps, "tzone") <- "America/New_York"
  names(timestamps) <- names(dates)
  for (x in list(dates, timestamps, as.POSIXlt(timestamps))) {
    out <- .as_factor(x)
    expect_identical(as.integer(out), c(2L, 1L, 3L, NA_integer_))
    expect_identical(names(out), names(x))
  }
  ordinary <- as.Date(c("2020-01-03", "2020-01-01", NA))
  expect_identical(.as_factor(ordinary), factor(ordinary))
})

test_that("protected numeric vectors retain distinct exact factor levels", {
  x <- stats::setNames(c(1 + .Machine$double.eps, 1, 2, NA), letters[1:4])
  expect_identical(.as_factor(I(x)), .as_factor(x))
  expect_identical(as.integer(.as_factor(I(x))), c(2L, 1L, 3L, NA_integer_))
  y <- I(matrix(1:4, 2L))
  expect_identical(.as_factor(y), factor(y))
})

test_that("labelled factor conversions preserve exact values and SPSS missingness", {
  skip_if_not_installed("haven")
  values <- c(1, 1 + .Machine$double.eps, 99, NA)
  regular <- haven::labelled(values, c(first = 1))
  spss <- haven::labelled_spss(values, c(first = 1), na_values = 99)
  expect_identical(.as_factor(regular), .as_factor(values))
  expect_identical(.as_factor(spss), .as_factor(replace(values, 3L, NA_real_)))
  labels <- haven::labelled(c("a", "b", NA), c(alpha = "a"))
  expect_identical(.as_factor(labels), factor(c("a", "b", NA)))
})

test_that("unchanged factor labels retain data table keys and indices", {
  skip_if_not_installed("data.table")
  d <- data.table::data.table(g = factor(rep(c("a", "b"), each = 4L)), index = 8:1)
  data.table::setkeyv(d, "g")
  data.table::setindexv(d, "index")
  original <- data.table::copy(d)
  p <- fct_label(d, g, levels(d$g))
  expect_identical(data.table::key(p), "g")
  expect_identical(data.table::indices(p), "index")
  expect_identical(p, original)
  expect_identical(d, original)
  changed <- fct_label(d, g, c("second", "first"))
  expect_identical(levels(changed$g), c("second", "first"))
  expect_identical(d, original)
})

test_that("factor grouping keeps checked integer positions through the recode", {
  f <- factor(c("b", "a", NA, "c"), levels = c("b", "a", "c", NA), exclude = NULL)
  fn <- .recode_factor
  env <- new.env(parent = environment(fn))
  env$match <- function(x, table, ...) {
    if (identical(x, c("a", NA_character_))) stop("matched already validated levels")
    base::match(x, table, ...)
  }
  environment(fn) <- env
  testthat::local_mocked_bindings(.recode_factor = fn, .package = "UtilsR")
  expected <- c("b", "new", "new", "c")
  expect_identical(as.character(fct_cat(f, groups = list(new = c(2L, 4L)))), expected)
  expect_identical(as.character(fct_to_group(f, list(new = c(2L, 4L)))), expected)
  expect_error(fct_cat(f, same = 2L, other = "a"), "non-unique")
  expect_error(fct_cat(f, missing = "missing"), "not found")
})

test_that("binary factor recoding uses validated reference positions", {
  x <- structure(c(1L, 2L, NA_integer_, 3L, 1L),
    levels = c("yes", NA_character_, "no", "unused"), class = c("ordered", "factor"))
  expected <- fct_cat(x, ref_idx = c(2L, 1L))
  check <- .check_integer_index
  local_mocked_bindings(.check_integer_index = function(x, arg_name, n_levels) {
    if (arg_name == "recode index") stop("revalidated already selected binary indices")
    check(x, arg_name, n_levels)
  }, .package = "UtilsR")
  expect_identical(fct_cat(x, ref_idx = c(2L, 1L)), expected)
  expect_error(fct_cat(x, ref_idx = c(1L, 1L)), "duplicat|non-unique")
})

test_that("unchanged rowwise factor labels skip column reassignment", {
  d <- dplyr::rowwise(data.frame(id = 1:3, g = factor(c("a", "b", "a"))), id)
  native <- dplyr::dplyr_col_modify
  testthat::local_mocked_bindings(dplyr_col_modify = function(data, cols) {
    if (identical(cols$g, data$g)) stop("reassigned an unchanged rowwise factor")
    native(data, cols)
  }, .package = "dplyr")
  expect_identical(fct_label(d, g, c("a", "b")), d)
  expect_identical(levels(fct_label(d, g, c("A", "B"))$g), c("A", "B"))
})

test_that("factor group naming controls validate before observation coercion", {
  expect_error(fct_to_group(stop("observations were evaluated"), list(1L), name_prefix = NA_character_),
    "name_prefix")
  expect_error(fct_to_group(stop("observations were evaluated"), list(1L), name_sep = matrix("/")),
    "name_sep")
  x <- factor(letters[1:3])
  expect_identical(fct_to_group(x, list(X = 1:2), name_prefix = stop("unused prefix")),
    fct_to_group(x, list(X = 1:2)))
})

test_that("sparse factor recoding does not tabulate every declared level", {
  x <- structure(c(1L, 3L, 2L, 1L, NA_integer_), levels =
    c("a", NA, "c", paste0("unused", seq_len(20000))), class = c("ordered", "factor"))
  args <- list(groups = list(first = 1L, second = 2:3))
  expected <- do.call(fct_cat, c(list(x), args))
  fn <- .recode_factor
  env <- new.env(parent = environment(fn))
  env$tabulate <- function(bin, nbins) {
    if (nbins > length(x)) stop("tabulated every unused factor level")
    base::tabulate(bin, nbins)
  }
  environment(fn) <- env
  local_mocked_bindings(.recode_factor = fn)
  expect_identical(do.call(fct_cat, c(list(x), args)), expected)
})

test_that("sparse factor recodes avoid mapping the full levels dictionary", {
  x <- structure(c(5L, 3L, 2L, NA_integer_, 5L), names = letters[1:5],
    levels = c("a", "b", NA_character_, "d", "e", paste0("unused", 1:5000)),
    class = c("ordered", "factor"))
  groups <- list("e" = c(2L, 6L), "third" = 3L, "empty" = 7L)
  expected <- .recode_factor(x, groups)
  fn <- with_test_bindings(.recode_factor, match = function(x, table, ...) {
    if (length(x) > 1000L) stop("full recode dictionary")
    base::match(x, table, ...)
  })
  expect_identical(fn(x, groups), expected)
  expect_identical(levels(expected), c("e", "third"))
  expect_identical(as.integer(expected), c(1L, 2L, 1L, NA_integer_, 1L))
})

test_that("sparse binary factors only enumerate observed nonreference levels", {
  x <- ordered(c("b", "a", "c", NA), levels = c("a", "b", "c", paste0("unused", 1:2000)))
  fn <- .do_binary
  env <- new.env(parent = environment(fn))
  env$seq_len <- function(n) {
    if (n == nlevels(x)) stop("enumerated all binary levels")
    base::seq_len(n)
  }
  environment(fn) <- env
  expect_identical(fn(x, 1L), .do_binary(x, 1L))
  levels(x)[1L] <- "Oth"
  expect_error(fn(x, 1L), "reference label conflicts")
})

test_that("sparse factor ordering remaps only observed source labels", {
  x <- ordered(c("b", "a", NA, "c"), levels = c("a", "b", "c", paste0("unused", 1:2000)))
  names(x) <- letters[1:4]
  lvls <- rev(levels(x))
  fn <- .relevel_factor
  env <- new.env(parent = environment(fn))
  env$match <- function(x, table, ...) {
    if (is.character(x) && length(x) > 10L) stop("matched all declared source levels")
    base::match(x, table, ...)
  }
  environment(fn) <- env
  expect_identical(fn(x, lvls), .relevel_factor(x, lvls))
})

test_that("factor construction matches ordinary integers and logicals directly", {
  fn <- .as_factor
  env <- new.env(parent = environment(fn))
  env$factor <- function(x, ...) {
    if (length(x) > 100L) stop("factorized the full ordinary input")
    base::factor(x, ...)
  }
  environment(fn) <- env
  for (x in list(rep(c(3L, -1L, NA, 0L), 300L), rep(c(TRUE, FALSE, NA), 400L))) {
    names(x) <- as.character(seq_along(x))
    expect_identical(fn(x), factor(x))
  }
})

test_that("valid ordinary factor indices skip the rejection mask", {
  fn <- .check_integer_index
  env <- new.env(parent = environment(fn))
  env[["|"]] <- function(e1, e2) {
    if (identical(substitute(e1), quote(x < 1)) && !any(e1) && !any(e2))
      stop("created a rejection mask for valid factor indices")
    base::"|"(e1, e2)
  }
  environment(fn) <- env
  expect_identical(fn(1:1024, "index", 1024L), 1:1024)
  expect_error(fn(c(0L, 1025L), "index", 1024L), "between")
})

test_that("logical factor conversion keeps boolean levels without distinct hashing", {
  fn <- .as_factor
  env <- new.env(parent = environment(fn))
  env$unique <- function(x, ...) stop("hashed observations to collect logical factor levels")
  environment(fn) <- env
  for (x in list(rep(c(TRUE, NA, FALSE), 300L), rep(c(TRUE, NA), 60L),
      c(a = FALSE, b = NA), c(a = NA, b = NA), logical())) {
    expect_identical(fn(x), factor(x))
  }
})

test_that("sparse factor recoding reuses observation codes from its tally", {
  x <- structure(c(a = 2L, b = 3L, c = NA_integer_, d = 2L), class = "factor",
    levels = c("unused", "old", "keep", paste0("extra", seq_len(800L))))
  fn <- .recode_factor
  env <- new.env(parent = environment(fn))
  env$as.integer <- function(x, ...) {
    if (is.factor(x)) stop("decoded sparse factor observations twice")
    base::as.integer(x, ...)
  }
  environment(fn) <- env
  out <- fn(x, list(new = 2L), checked_indices = TRUE)
  expect_identical(as.character(out), c("new", "keep", NA, "new"))
  expect_identical(names(out), names(x))
})

test_that("factor reversal reuses ordinary integer positions", {
  x <- structure(c(first = 2L, second = 3L, third = NA_integer_, fourth = 1L),
    levels = c("b", NA_character_, "a", "unused"), class = c("ordered", "factor"))
  attr(x, "scores") <- 1:4
  original <- fct_cat(x, reverse = TRUE)
  fn <- with_test_bindings(fct_cat, .relevel_factor = function(...) {
    stop("re-matched the complete reverse level dictionary")
  })
  expect_identical(fn(x, reverse = TRUE), original)
  expect_identical(as.integer(original), c(3L, 2L, NA_integer_, 4L))
  expect_identical(fn(x[FALSE], reverse = TRUE), fct_cat(x[FALSE], reverse = TRUE))
})

test_that("numeric factor reorder skips checking validated names", {
  x <- ordered(c("B", "A", NA, "C"), levels = c("A", "B", "C", "declared"))
  fn <- with_test_bindings(fct_cat, setdiff = function(x, y, ...) {
    if (identical(substitute(x), quote(new_order))) stop("validated already resolved level names")
    base::setdiff(x, y, ...)
  })
  expect_identical(fn(x, c(3L, 1L)), fct_cat(x, c(3L, 1L)))
  expect_error(fn(x, c(4L, 4L)), "duplicated")
  expect_error(fn(x, 5L), "between")
})

test_that("repeated numeric factors group observations once and keep precise levels", {
  x <- rep(c(-Inf, 0, -0, 1, 1 + .Machine$double.eps, Inf, NA_real_, NaN), 1024L)
  names(x) <- paste0("r", seq_along(x))
  fn <- with_test_bindings(.as_factor, match = function(x, table, ...) {
    if (length(x) > 4000L) stop("hashed the complete repeated numeric factor values twice")
    base::match(x, table, ...)
  })
  expected <- .as_factor(x)
  expect_identical(fn(x), expected)
  expect_identical(length(levels(expected)), 5L)
  expect_identical(as.integer(expected)[1:8], c(1L, 2L, 2L, 3L, 4L, 5L, NA_integer_, NA_integer_))
})

test_that("positional factor reordering appends other levels by their index", {
  x <- structure(c(3L, NA_integer_, 2L, 4L, 1L), levels = c("B", NA_character_, "", "C"),
    class = c("ordered", "factor"))
  names(x) <- letters[1:5]
  fn <- with_test_bindings(fct_cat, setdiff = function(x, y) {
    if (identical(substitute(x), quote(cur)))
      stop("rematched factor labels after resolving positional selectors")
    base::setdiff(x, y)
  })
  expect_identical(fn(x, 4L, 2L), fct_cat(x, 4L, 2L))
  expect_identical(levels(fn(x, 4L, 2L)), c("C", NA_character_, "B", ""))
  expect_error(fn(x, 1L, 1L), "duplicated")
})

test_that("factor index bounds use scalar extrema", {
  fn <- .check_integer_index
  environment(fn) <- list2env(list(range = function(...) stop("rebuilt a range for valid factor positions")),
                             parent = environment(fn))
  expect_identical(fn(c(1, 4, 3), "positions", 4L), c(1L, 4L, 3L))
  expect_identical(fn(integer(), "positions", 4L), integer())
  expect_error(fn(c(1L, 8L), "positions", 4L), "must be between")
  expect_error(fn(c(1, Inf), "positions", 4L), "finite integer")
})

test_that("sparse binary factor grouping tallies observed levels once", {
  x <- ordered(c("yes", "no", "yes", NA), levels = c("no", "yes", paste0("unused", 1:2000)))
  expected <- fct_cat(x, ref_idx = 2L)
  tally <- .factor_tally
  calls <- 0L
  local_mocked_bindings(.factor_tally = function(x) {
    calls <<- calls + 1L
    if (calls > 1L) stop("tallied the same sparse binary factor twice")
    tally(x)
  }, .package = "UtilsR")
  expect_identical(fct_cat(x, ref_idx = 2L), expected)
  expect_identical(calls, 1L)
})

test_that("complete recoded factors retain their mapped level indices", {
  x <- ordered(c("b", "a", "c", "b", NA), levels = c("a", "b", "c"))
  groups <- list(any = c(2L, 3L), ref = 1L)
  fn <- with_test_bindings(.recode_factor, cumsum = function(x) {
    if (identical(substitute(x), quote(used)) && all(x))
      stop("compressed level IDs with no unused output levels")
    base::cumsum(x)
  })
  draw <- function(f, values) f(values, groups, checked_indices = TRUE)
  expect_identical(draw(fn, x), draw(.recode_factor, x))
  y <- x[is.na(x) | x == "a"]
  expect_identical(draw(fn, y), draw(.recode_factor, y))
})

test_that("unnamed factor groups use their positions without a placeholder name vector", {
  x <- factor(letters[1:5])
  f <- with_test_bindings(fct_to_group, rep = function(x, ...) {
    if (identical(x, "")) stop("built blank names for every unnamed factor group")
    base::rep(x, ...)
  })
  expect_identical(f(x, list(c(1L, 3L), 4L)), fct_to_group(x, list(c(1L, 3L), 4L)))
  themed <- setNames(list(c(1L, 3L), 4L), c("selected", NA_character_))
  expect_identical(f(x, themed), fct_to_group(x, themed))
})

test_that("fully observed factor recodes skip allocation of an output coverage mask", {
  x <- ordered(c("b", NA, "a", "a", "c"), levels = c("c", "b", "a"))
  g <- list(early = 3L, later = c(1L, 2L))
  fn <- with_test_bindings(.recode_factor, logical = function(length) {
    if (identical(substitute(length), quote(base::length(new_levels))) ||
        identical(substitute(length), quote(length(new_levels))))
      stop("allocated recode output coverage mask")
    base::logical(length)
  })
  expect_identical(fn(x, g, checked_indices = TRUE), fct_cat(x, groups = g))
})

test_that("complete and incomplete logical factor encodings need no match", {
  fn <- with_test_bindings(.as_factor, match = function(x, table, ...) {
    if (is.logical(x)) stop("rematched logical factor values")
    base::match(x, table, ...)
  })
  forms <- list(c(a = TRUE, b = NA), c(FALSE, NA, FALSE), c(TRUE, NA, FALSE), c(NA, NA), logical())
  for (x in forms) expect_identical(fn(x), factor(x))
})

test_that("character factor orders reuse matched level positions", {
  x <- ordered(c("a", "c", "d", "a"), levels = c("a", "b", "c", "d"))
  fn <- with_test_bindings(fct_cat, setdiff = function(x, y, ...) {
    if (is.character(x) && is.character(y)) stop("recomputed a set difference for factor reordering")
    base::setdiff(x, y, ...)
  })
  expect_identical(fn(x, c("c", "a")), fct_cat(x, c("c", "a")))
  expect_identical(levels(fn(x, c("c", "a"))), c("c", "a", "b", "d"))
  x <- addNA(x)
  expect_identical(fn(x, c(NA_character_, "d")), fct_cat(x, c(NA_character_, "d")))
  expect_error(fn(x, c("nope", "nope")), "not found")
  expect_error(fn(x, c("c", "c")), "duplicated")
})

test_that("repeated ordinary numeric factors avoid row-wide dictionary flags", {
  f <- with_test_bindings(.as_factor, duplicated = function(x, ...) {
    if (length(x) > 1000L) stop("built a row-wide flag for numeric factor labels")
    base::duplicated(x, ...)
  })
  x <- stats::setNames(rep(c(1.5, 1 + 2^-52, 1, NA_real_, NaN), 300L), as.character(1:1500))
  expected <- structure(rep(c(3L, 2L, 1L, NA_integer_, NA_integer_), 300L),
    names = names(x), levels = c("1", "1.0000000000000002", "1.5"), class = "factor")
  expect_identical(f(x), expected)
})

test_that("sparse factors with one present code reuse the same remapped row code", {
  d <- ordered(rep("x5", 15L), levels = paste0("x", 1:2000L))
  f <- with_test_bindings(.relevel_factor, match = function(x, table, ...) {
    if (identical(substitute(x), quote(tally$row_codes)) && !anyNA(x))
      stop("rehash of one complete relevelled code")
    base::match(x, table, ...)
  })
  reordered <- rev(levels(d))
  expect_identical(f(d, reordered), ordered(rep("x5", 15L), levels = reordered))
  d[1L] <- NA
  expect_identical(f(d, reordered), ordered(as.character(d), levels = reordered))
})

test_that("single complete sparse category recoding skips a row match", {
  fn <- with_test_bindings(.recode_factor, "match" = function(x, table, ...) {
    if (identical(substitute(x), quote(tally$row_codes)) && !anyNA(x)) stop("unnecessary match in .recode_factor")
    base::match(x, table, ...)
  })
  x <- ordered(rep("g2", 6L), levels = paste0("g", 1:100))
  recode <- list(replaced = 2L)
  out <- fn(x, recode, checked_indices = TRUE)
  expect_identical(out, ordered(rep("replaced", 6L)))
  x[2L] <- NA
  expect_identical(as.character(fn(x, recode, checked_indices = TRUE)), c("replaced", NA, rep("replaced", 4L)))
})

test_that("strictly ordered numeric categories have known row codes", {
  fn <- with_test_bindings(.as_factor, "match" = function(x, table, ...) {
    if (length(x) == 1200L && is.numeric(x) && !is.unsorted(x, strictly = TRUE)) stop("unexpected match in .as_factor")
    base::match(x, table, ...)
  })
  x <- stats::setNames(seq_len(1200L), paste0("x", seq_len(1200L)))
  expect_identical(fn(x), factor(x))
  expect_identical(fn(c(1, 1 + .Machine$double.eps)), .as_factor(c(1, 1 + .Machine$double.eps)))
  expect_identical(fn(c(10L, NA_integer_, 5L, 10L)), factor(c(10L, NA_integer_, 5L, 10L)))
})

test_that("data frame factor relabelling reuses verified column positions", {
  fn <- with_test_bindings(fct_label.data.frame, "[[" = function(x, i, ...) {
    if (identical(substitute(i), quote(v)) && is.data.frame(x)) stop("unexpected [[ in fct_label.data.frame")
    base::"[["(x, i, ...)
  })
  d <- data.frame(before = 1:3, value = ordered(c("a", "b", "a")), across = 3:1)
  expect_identical(fn(d, value, c("low", "high")), fct_label(d, value, c("low", "high")))
  expect_error(fn(d, "absent", c("a", "b")), "not found")
  names(d)[1L] <- "value"
  expect_error(fn(d, "value", c("a", "b")), "more than once")
})

test_that("dense binary factor splits use only two output codes", {
  x <- structure(c(1L, 2L, 3L, 2L, NA_integer_, 1L),
    names = letters[1:6], levels = c("a", NA_character_, "unused", "d"),
    class = c("ordered", "factor"), label = "clinical groups")
  g <- list(NA_d = c(2L, 4L), Oth = c(1L, 3L))
  expected <- fct_cat(x, groups = g)
  fn <- fct_cat
  environment(fn) <- list2env(list(.do_binary = .do_binary), parent = environment(fn))
  direct <- environment(fn)$.do_binary
  environment(direct) <- list2env(list(.recode_factor = function(...) {
    stop("used the general factor recode for a dense binary split")
  }), parent = environment(direct))
  environment(fn)$.do_binary <- direct
  expect_identical(fn(x, ref_idx = c(2L, 4L)), expected)
  expect_identical(fn(x, ref_idx = 4L),
                   fct_cat(x, groups = list(d = 4L, Oth = 1:3)))
  expect_identical(fn(x, ref_idx = 1:4),
                   fct_cat(x, groups = list(a_NA_unused_d = 1:4)))
  expect_identical(fn(x[rep(5L, 4L)], ref_idx = 2L),
                   fct_cat(x[rep(5L, 4L)], groups = list("NA" = 2L, Oth = c(1L, 3L, 4L))))
})

test_that("character recode groups share one lookup against a wide set of levels", {
  x <- factor(c(letters, rev(letters)))
  groups <- setNames(as.list(letters[1:12]), LETTERS[1:12])
  expected <- fct_cat(x, groups = setNames(as.list(1:12), names(groups)))
  fn <- .recode_factor
  lookups <- 0L
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (identical(table, levels(expected)) || identical(table, letters)) {
      if (identical(table, letters)) lookups <<- lookups + 1L
    }
    base::match(x, table, ...)
  }), parent = environment(fn))
  expect_identical(fn(x, groups), expected)
  expect_identical(lookups, 1L)
  expect_error(fn(x, list(first = "missing", second = "other")), "not found")
  expect_error(fn(x, list(first = "a", second = "a")), "non-unique")
})

test_that("sorted distinct character inputs already define their factor dictionary", {
  x <- sort(c("z", "e", "\u00e9", "A", "a", "b", "B", "Z"))
  names(x) <- letters[seq_along(x)]
  fn <- with_test_bindings(.as_factor, factor = function(...) {
    stop("recomputed the dictionary for an already ordered unique input")
  })
  expect_identical(fn(x), factor(x))
  for (other in list(c("b", "a"), c("x", "x"), c("a", NA_character_))) {
    expect_identical(fct_cat(other), factor(other))
  }
})

test_that("explicit level order can reuse its integer permutation on dense factors", {
  x <- structure(rep(c(1L, 2L, 3L, 4L, NA_integer_), 2L),
    names = letters[1:10], levels = c("a", "b", NA_character_, "d"),
    class = c("ordered", "factor"), label = "staging")
  expected <- .relevel_factor(x, c("d", NA_character_, "a", "b"))
  original <- .relevel_factor
  scope <- list2env(list(match = function(...) {
    stop("rehashed factor labels with an explicit permutation")
  }), parent = environment(original))
  environment(original) <- scope
  expect_identical(original(x, levels(expected), c(4L, 3L, 1L, 2L)), expected)
  expect_identical(fct_cat(x, c(4L, 3L)), expected)
  expect_identical(fct_cat(x, c("d", NA_character_)), expected)
})

test_that("compact integer factor values use exact codes and omit empty bins", {
  x <- setNames(rep(c(-2147483647L, NA_integer_, -2147483646L, -2147483640L), 300L),
                rep(letters[1:4], 300L))
  expect_identical(fct_cat(x), factor(x))
  expect_identical(fct_cat(rep(NA_integer_, 1024L)), factor(rep(NA_integer_, 1024L)))
  expect_identical(fct_cat(rep(c(-2147483647L, 2147483647L), 700L)),
                   factor(rep(c(-2147483647L, 2147483647L), 700L)))
})

test_that("validated scalar integer indices avoid the vector extrema path", {
  fn <- .check_integer_index
  environment(fn) <- list2env(list(min = function(...) stop("computed unneeded lower bound"),
                                  max = function(...) stop("computed unneeded upper bound")),
                             parent = environment(fn))
  expect_identical(fn(4L, "ref_idx", 5L), 4L)
  expect_identical(fn(.Machine$integer.max, "ref_idx", .Machine$integer.max),
                   .Machine$integer.max)
  expect_error(fn(NA_integer_, "ref_idx", 5L), "finite integer")
  expect_error(.check_integer_index(c(index = 6L), "ref_idx", 5L), "between")
})

test_that("Keep complete factors when an explicit recode is identical", {
  x <- ordered(rep(c("a", "b", "c", NA), 100L), levels = c("a", "b", "c"))
  attr(x, "scores") <- c(a = 2, b = 5, c = 8)
  f <- with_test_bindings(.recode_factor, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(target_id)) && identical(substitute(i), quote(x)))
      stop("remapped rows for an identical factor recode")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  })
  recode <- list(a = "a", b = "b", c = "c")
  expect_identical(f(x, recode), x)
  expect_identical(levels(.recode_factor(x[x != "b" & !is.na(x)], recode)), c("a", "c"))
})

test_that("Preserve single missing values through ordinary factor encoding", {
  for (x in list(c(item = NA_real_), c(item = NA_integer_), c(item = NA_character_), c(item = NaN))) {
    expect_identical(.as_factor(x), factor(x))
    expect_identical(fct_cat(x), factor(x))
  }
})

test_that("Match multiple character keys together in mixed recode lists", {
  x <- factor(c("k001", "k015", "k091", "k128", NA),
              levels = sprintf("k%03d", seq_len(1000L)))
  recode <- list(left = c("k001", "k091"), middle = 15L, absent = character(),
                 right = "k128")
  f <- with_test_bindings(.recode_factor, match = function(x, table, ...) {
    if (identical(substitute(table), quote(lvls)) && identical(substitute(x), quote(i)))
      stop("matched mixed recode labels one group at a time")
    base::match(x, table, ...)
  })
  expect_identical(f(x, recode), .recode_factor(x, recode))
  recode$right <- "unknown"
  expect_error(f(x, recode), "not found")
})

test_that("Constant numeric factor inputs need no dictionary", {
  convert <- with_test_bindings(.as_factor,
    unique = function(x, ...) stop("hashed a constant numeric factor"),
    tabulate = function(x, ...) stop("tabulated a constant numeric factor")
  )
  for (key in list(2L, 8.125, -Inf, -0)) {
    v <- setNames(rep.int(key, 4000L), paste0("r", seq_len(4000L)))
    expect_identical(convert(v), factor(v))
  }
  v <- rep.int(2L, 4000L)
  v[2:3] <- c(NA_integer_, 1L)
  expect_identical(fct_cat(v), factor(v))
})

test_that("Identity label edits reuse complete factors", {
  relabel <- with_test_bindings(fct_cat, anyDuplicated = function(x, ...) {
    if (is.character(x) && length(x) >= 3000L) stop("hashed unchanged labels")
    base::anyDuplicated(x, ...)
  })
  d <- factor(sprintf("level%04d", seq_len(4000L)))
  attr(d, "scores") <- seq_along(levels(d))
  expect_identical(relabel(d, new_labels = levels(d)), d)
  coded <- factor(c("known", NA_character_), exclude = NULL)
  expect_true(is.na(fct_cat(coded, new_labels = levels(coded)))[2L])
})

test_that("Complete one-level binary factors need no classification", {
  collapse <- with_test_bindings(.do_binary, tabulate = function(...) {
    stop("classified a complete one-level factor")
  })
  v <- ordered(rep.int("same", 4000L))
  attr(v, "scores") <- 7L
  expect_identical(collapse(v, 1L), v)
  coded <- factor(rep(NA_character_, 4000L), exclude = NULL)
  expect_identical(collapse(coded, 1L), factor(rep.int("NA", 4000L)))
  missing <- factor(rep(NA_character_, 4000L), levels = "same")
  expect_identical(fct_cat(missing, ref_idx = 1L), factor(rep(NA_character_, 4000L)))
})

test_that("Exhaustive binary references keep true missing codes and factor attributes", {
  value <- ordered(rep(c("x", "y", NA), 800L), levels = c("x", "y", NA), exclude = NULL)
  is.na(value)[3L] <- TRUE
  attr(value, "scores") <- seq_len(3L)
  names(value) <- paste0("row", seq_along(value))
  f <- .do_binary
  environment(f) <- list2env(list(tabulate = function(...) stop("counted an exhaustive binary factor mapping")),
                             parent = environment(f))
  refs <- c(3L, 1L, 2L)
  expect_identical(f(value, refs), .do_binary(value, refs))
  value[] <- NA
  is.na(value) <- seq_along(value)
  expect_identical(f(value, refs), .do_binary(value, refs))
})

test_that("Descending distinct numeric factor values need no key sort", {
  v <- setNames((1800:1) * 0.25, paste0("row", seq_len(1800L)))
  f <- .as_factor
  want <- f(v)
  environment(f) <- list2env(list(sort = function(...) stop("sorted an already descending factor column"),
                                 order = function(...) stop("sorted an already descending factor column")),
                             parent = environment(f))
  expect_identical(f(v), want)
  expect_identical(as.integer(want), 1800:1)
})

test_that("Compact one-based factor values keep their existing codes", {
  v <- setNames(rep(c(3L, 1L, NA_integer_), 550L), paste0("row", 1:1650))
  f <- with_test_bindings(.as_factor, "-" = function(a, b) {
    if (!missing(b) && identical(substitute(a), quote(x)) && identical(b, 1L))
      stop("rebased an existing compact factor code")
    if (missing(b)) base::"-"(a) else base::"-"(a, b)
  })
  expect_identical(f(v), .as_factor(v))
  expect_identical(levels(f(v)), c("1", "3"))
  expect_identical(f(v + 5L), .as_factor(v + 5L))
})

test_that("Compact whole-valued doubles preserve exact factor levels and names", {
  v <- setNames(rep(c(18, -6, 2, NA_real_, NaN), 450L), paste0("row", seq_len(2250L)))
  f <- with_test_bindings(.as_factor, .pal_use_unique = function(...) {
    stop("hashed compact whole-valued double factor codes")
  })
  expect_identical(f(v), .as_factor(v))
  expect_identical(levels(f(v)), c("-6", "2", "18"))
  expect_identical(names(f(v)), names(v))
})

test_that("Sparse recodes keep true missing rows beside one occupied level", {
  lvls <- c(sprintf("g%04d", 1:2200), NA_character_)
  x <- structure(rep(c(length(lvls), NA_integer_), 600L), levels = lvls,
                 class = c("ordered", "factor"))
  names(x) <- paste0("row", seq_along(x))
  fn <- with_test_bindings(.recode_factor, match = function(x, table, ...) {
    if (identical(substitute(table), quote(observed))) stop("matched sparse rows to their one level")
    base::match(x, table, ...)
  })
  run <- function(f) f(x, list(Unknown = length(lvls)))
  expect_identical(run(fn), run(.recode_factor))
  expect_identical(levels(run(fn)), "Unknown")
  expect_identical(as.integer(run(fn)), rep(c(1L, NA_integer_), 600L))
})

test_that("Long double-stored factor indices retain value and validate their range", {
  x <- stats::setNames(as.double(rev(seq_len(1200L))), paste0("r", 1:1200))
  f <- with_test_bindings(.check_integer_index, is.finite = function(x) {
    if (length(x) == 1200L) stop("built finite flags for valid double level indices")
    base::is.finite(x)
  })
  expect_identical(f(x, "ref_idx", 1200L), as.integer(x))
  expect_error(.check_integer_index(c(x[-1L], 1.5), "ref_idx", 1200L), "finite integer")
  expect_error(.check_integer_index(x, "ref_idx", 1199L), "between")
})

test_that("Many scalar factor groups keep their recoded order and validation", {
  n <- 1230L
  x <- ordered(seq_len(n), levels = seq_len(n))
  names(x) <- paste0("r", seq_len(n))
  groups <- stats::setNames(as.list(rev(seq_len(n))), sprintf("label%04d", seq_len(n)))
  f <- with_test_bindings(fct_cat, .check_integer_index = function(...) {
    stop("validated each scalar grouping separately")
  })
  expect_identical(f(x, groups = groups), fct_cat(x, groups = groups))
  groups[[321L]] <- NA_integer_
  expect_error(fct_cat(x, groups = groups), "label0321")
})

test_that("Sparse factor reordering keeps the single observed code and missing names", {
  lvls <- sprintf("value%04d", 1:2400)
  x <- ordered(rep(c(lvls[[1201L]], NA_character_), 550L), levels = lvls)
  names(x) <- paste0("row", seq_along(x))
  f <- with_test_bindings(.relevel_factor, match = function(x, table, ...) {
    if (identical(substitute(x), quote(tally$row_codes))) stop("matched sparse relevel rows to one code")
    base::match(x, table, ...)
  })
  target <- rev(lvls)
  expect_identical(f(x, target), .relevel_factor(x, target))
  expect_identical(as.integer(f(x, target)), rep(c(1200L, NA_integer_), 550L))
})

test_that("A partly missing binary reference factor keeps its existing code metadata", {
  x <- ordered(rep(c(NA_character_, "seen"), 600L), levels = "seen")
  names(x) <- paste0("r", seq_along(x))
  attr(x, "scores") <- 2
  f <- .do_binary
  environment(f) <- list2env(list(tabulate = function(...) stop("tabulated the only binary reference level")),
                             parent = environment(f))
  expect_identical(f(x, 1L), x)
  expect_identical(fct_cat(x, ref_idx = 1L), x)
  is.na(x) <- seq_along(x)
  expect_length(levels(fct_cat(x, ref_idx = 1L)), 0L)
})

test_that("Native sorted integer categories use run codes even across wide ranges", {
  x <- rep(c(-2147483647L, 5L, 80000L, 2147483647L), each = 420L)
  names(x) <- paste0("n", seq_along(x))
  want <- fct_cat(x)
  group_id <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.integer(x) && length(x) > 1600L) stop("hashed wide sorted integer categories")
    group_id(x, ...)
  }, .package = "vctrs")
  expect_identical(fct_cat(x), want)
  expect_identical(as.integer(want), rep(1:4, each = 420L))
  expect_identical(names(want), names(x))
})

test_that("Verified singleton recodes never recycle one label per original level", {
  f <- with_test_bindings(.recode_factor, rep = function(x, ...) {
    if (identical(substitute(x), quote(names(newlevels)))) stop("repeated validated singleton labels")
    base::rep(x, ...)
  })
  x <- factor(c("a", "c", NA, "b"))
  groups <- list(first = 1L, second = 2L, last = 3L)
  expect_identical(f(x, groups, checked_indices = TRUE, indices = 1:3), fct_to_group(x, groups))
  labels <- sprintf("level%03d", seq_len(150L))
  wide <- factor(labels[1:5], levels = labels)
  mixed <- list(first = labels[1:2], second = labels[[3L]], last = 4L)
  expect_identical(as.character(.recode_factor(wide, mixed)),
                   c("first", "first", "second", "last", labels[[5L]]))
})

test_that("Valid native integer indexes use inclusive bounds without a separate missing check", {
  x <- stats::setNames(seq_len(1300L), paste0("x", seq_len(1300L)))
  f <- with_test_bindings(.check_integer_index, anyNA = function(x, ...) {
    if (is.integer(x) && length(x) == 1300L && !base::anyNA(x))
      stop("scanned valid native integer indexes for missing values again")
    base::anyNA(x, ...)
  })
  expect_identical(f(x, "x", 1300L), unname(x))
  expect_error(f(replace(x, 21L, NA_integer_), "x", 1300L), "finite integer")
})

test_that("Strictly ordered sparse rows reuse the level reordering positions", {
  n <- 1300L
  x <- ordered(seq.int(1L, 2L * n, by = 2L), levels = seq_len(2L * n))
  names(x) <- paste0("r", seq_along(x))
  f <- with_test_bindings(.relevel_factor, match = function(x, table, ...) {
    if (identical(substitute(x), quote(tally$row_codes)) && length(x) == n)
      stop("matched aligned sparse relevel codes")
    base::match(x, table, ...)
  })
  perm <- rev(seq_len(nlevels(x)))
  expect_identical(f(x, levels(x)[perm], perm), .relevel_factor(x, levels(x)[perm], perm))
})

test_that("Repeated plain text factor levels keep their row names", {
  n <- 1550L
  encode <- with_test_bindings(.as_factor, factor = function(x, ...) {
    if (is.character(x) && length(x) == n) stop("factored each copy of one text level")
    base::factor(x, ...)
  })
  for (label in c("one observed group", "")) {
    x <- stats::setNames(rep.int(label, n), paste0("row", seq_len(n)))
    expect_identical(encode(x), factor(x))
  }
})

test_that("Ordered sparse recodes preserve names and mapped values directly", {
  key <- sprintf("g%04d", seq_len(4200L))
  x <- ordered(key[seq.int(2L, 2800L, by = 2L)], levels = key)
  names(x) <- paste0("row", seq_along(x))
  map <- list(A = c(2L, 4L), B = c(10L, 12L))
  f <- with_test_bindings(.recode_factor, match = function(x, table, ...) {
    if (identical(substitute(x), quote(tally$row_codes))) stop("rematched ordered sparse recode rows")
    base::match(x, table, ...)
  })
  actual <- f(x, map, checked_indices = TRUE)
  expect_identical(actual, fct_to_group(x, map))
  expect_identical(names(actual), names(x))
  expect_identical(as.character(actual[1:2]), c("A", "A"))
})

test_that("Sparse integer category runs retain named codes without adjacent slices", {
  sizes <- c(605L, 520L, 420L)
  values <- c(-9000L, 44L, 3000L)
  x <- stats::setNames(rep(values, sizes), paste0("r", seq_len(sum(sizes))))
  f <- with_test_bindings(.as_factor, which = function(x, ...) {
    if ("vec_run_sizes" %in% getNamespaceExports("vctrs") &&
        identical(substitute(x), quote(x[-1L] != x[-n])))
      stop("sliced each adjacent integer category row")
    base::which(x, ...)
  })
  expect_identical(f(x), factor(x))
})

test_that("Sorted double factor runs retain precise levels and names", {
  keys <- c(0, 1, 1 + .Machine$double.eps, seq(2, 300, length.out = 90L))
  x <- stats::setNames(rep(keys, each = 18L), paste0("row", seq_len(18L * length(keys))))
  x[2:18] <- -0
  f <- with_test_bindings(.as_factor, unique = function(x, ...) {
    if (is.double(x) && length(x) >= length(keys) * 18L) stop("hashed sorted repeated double levels")
    base::unique(x, ...)
  })
  want <- structure(rep(seq_along(keys), each = 18L), names = names(x),
                    class = "factor", levels = sprintf("%.17g", keys))
  expect_identical(f(x), want)
  expect_identical(f(x), .as_factor(x))
})

test_that("Wide factor recoding retains labels across grouped integer blocks", {
  size <- 1100L
  dictionary <- sprintf("level-%05d", seq_len(2L * size))
  x <- ordered(dictionary, levels = dictionary)
  groups <- stats::setNames(lapply(seq_len(size), function(i) c(2L * i - 1L, 2L * i)),
                           sprintf("group-%05d", seq_len(size)))
  f <- with_test_bindings(fct_cat, .check_integer_index = function(x, arg_name, n_levels) {
    if (length(x) == 2L && startsWith(arg_name, "groups$"))
      stop("validated two factor indices for each group separately")
    .check_integer_index(x, arg_name, n_levels)
  })
  out <- f(x, groups = groups)
  expect_identical(levels(out), names(groups))
  expect_identical(as.integer(out), rep(seq_len(size), each = 2L))
  expect_identical(out, fct_cat(x, groups = groups))
  bad <- groups
  bad[[2L]] <- c(0L, 4L)
  expect_error(fct_cat(x, groups = bad), "groups\\$group-00002")
})

test_that("Decreasing repeated numeric factor keys preserve exact ascending labels", {
  x <- rep(c(seq(42.5, 2.5, by = -.5), 1 + .Machine$double.eps, 1, 0), each = 20L)
  x[length(x) - 8L] <- -0
  names(x) <- paste0("r", seq_along(x))
  expected <- .as_factor(x)
  f <- with_test_bindings(.as_factor, unique = function(x, ...) {
    if (is.double(x) && length(x) >= 1024L) stop("hashed decreasing repeated factor keys")
    base::unique(x, ...)
  })
  expect_identical(f(x), expected)
  expect_identical(levels(f(x))[1:3], c("0", "1", "1.0000000000000002"))
})

test_that("Complete factor collapse preserves missing codes and metadata", {
  x <- ordered(rep(c("alpha", NA, "omega"), 570L), levels = c("alpha", "omega", "unused"))
  names(x) <- paste0("row", seq_along(x))
  attr(x, "description") <- "example"
  fn <- .recode_factor
  environment(fn) <- list2env(list(.factor_tally = function(...) stop("tallied fully collapsed factor levels")),
                              parent = environment(fn))
  for (input in list(x, x[rep(2L, length(x))])) {
    expected <- .recode_factor(input, list(combined = levels(input)))
    expect_identical(fn(input, list(combined = levels(input))), expected)
  }
})

test_that("Ordered calendar factors retain their levels without rematching observations", {
  raw <- rep(c(17.75, 2.5, -12.25), c(750L, 520L, 465L))
  inputs <- list(structure(rev(raw), class = "Date"),
                 structure(raw, class = c("POSIXct", "POSIXt"), tzone = "UTC"))
  f <- with_test_bindings(.as_factor, factor = function(x, ...) {
    if (inherits(x, c("Date", "POSIXct")) && length(x) == length(raw))
      stop("factored every repeated calendar observation")
    base::factor(x, ...)
  })
  for (x in inputs) {
    names(x) <- paste0("row", seq_along(x))
    expect_identical(f(x), factor(x))
  }
})

test_that("Sorted text factors use observed contiguous levels directly", {
  levels <- sort(c("ABC", "\u00e9", "start", ""))
  x <- setNames(rep(levels, c(330L, 600L, 320L, 250L)), paste0("k", 1:1500))
  f <- with_test_bindings(.as_factor, factor = function(x, ...) {
    if (length(x) == 1500L) stop("factored every consecutive text row")
    base::factor(x, ...)
  })
  expect_identical(f(x), factor(x))
})

test_that("Binary factor edges can establish both observed levels directly", {
  x <- ordered(c(rep(c("ref", NA, "other"), 500L), "other"), levels = c("ref", "other", "unused"))
  f <- with_test_bindings(.do_binary, tabulate = function(bin, nbins, ...) {
    if (nbins == 2L && length(bin) == length(x)) stop("counted already established binary levels")
    base::tabulate(bin, nbins, ...)
  })
  expect_identical(f(x, 1L), .do_binary(x, 1L))
})

test_that("Recode contiguous observed factor levels without matching every sparse row", {
  values <- rep(c(980L, NA_integer_, 981L, 982L, 980L), 265L)
  x <- structure(values, levels = sprintf("v%05d", seq_len(5400L)), class = "factor",
                 names = paste0("j", seq_along(values)))
  f <- with_test_bindings(.recode_factor, match = function(x, table, ...) {
    if (identical(substitute(x), quote(tally$row_codes))) stop("matched every contiguous sparse factor row")
    base::match(x, table, ...)
  })
  args <- list(newlevels = list("pair" = c(980L, 982L)), checked_indices = TRUE)
  expect_identical(do.call(f, c(list(x), args)), do.call(.recode_factor, c(list(x), args)))
})

test_that("Distinct ordered dates and timestamps do not allocate factor runs", {
  skip_if_not("vec_run_sizes" %in% getNamespaceExports("vctrs"))
  n <- 1800L
  x <- list(as.Date(seq_len(n), origin = "2020-01-01"),
            as.POSIXct(rev(seq_len(n)), origin = "2020-01-01", tz = "UTC"))
  names(x[[1L]]) <- paste0("date", seq_len(n))
  expected <- lapply(x, .as_factor)
  sizes <- getExportedValue("vctrs", "vec_run_sizes")
  local_mocked_bindings(vec_run_sizes = function(x, ...) {
    if (length(x) == n) stop("allocated factor runs for distinct ordered dates")
    sizes(x, ...)
  }, .package = "vctrs")
  expect_identical(lapply(x, .as_factor), expected)
})

test_that("Distinct integer factor labels do not need a text dictionary", {
  x <- seq.int(-8000L, 8000L, by = 4L)
  f <- with_test_bindings(.as_factor, anyDuplicated = function(x, ...) {
    if (identical(substitute(x), quote(labels)) && length(x) > 1024L)
      stop("checked for duplicate integer factor labels")
    base::anyDuplicated(x, ...)
  })
  expect_identical(f(x), factor(x))
  expect_identical(f(rev(x)), factor(rev(x)))
})

test_that("Compact numeric factor offsets keep signed integer limits", {
  x <- rep(c(12L, 10L, 13L, NA_integer_), 450L)
  f <- with_test_bindings(.as_factor, "+" = function(a, b) {
    if (length(a) == length(x) && identical(b, 1L)) stop("allocated the second numeric factor offset")
    .Primitive("+")(a, b)
  })
  expect_identical(f(x), factor(x))
  edge <- rep(-.Machine$integer.max + c(2L, 0L, 1L, NA_integer_), 450L)
  expect_identical(.as_factor(edge), factor(edge))
})

test_that("An all missing numeric factor does not build a dictionary", {
  x <- rep(c(NA_real_, NaN), 850L)
  names(x) <- paste0("subject", seq_along(x))
  f <- with_test_bindings(.as_factor, .pal_use_unique = function(values) {
    if (length(values) == length(x) && all(is.na(values))) stop("grouped an all missing numeric factor")
    .pal_use_unique(values)
  })
  expect_identical(f(x), .as_factor(x))
  expect_identical(levels(f(x)), character())
  x[[10L]] <- Inf
  expect_identical(f(x), .as_factor(x))
})

test_that("Contiguous sparse factor levels relevel without matching every row", {
  levels <- paste0("l", seq_len(5000L))
  x <- structure(rep(c(3502L, 3504L, NA, 3503L), 400L), levels = levels, class = "factor")
  target <- rev(levels)
  expected <- .relevel_factor(x, target)
  f <- with_test_bindings(.relevel_factor, match = function(x, table, ...) {
    if (identical(substitute(x), quote(tally$row_codes))) stop("matched each contiguous factor code")
    base::match(x, table, ...)
  })
  expect_identical(f(x, target), expected)
  expect_identical(as.character(expected), as.character(x))
})

test_that("Descending character runs preserve factor order and names", {
  x <- setNames(rep(c("z", "b", "a"), c(1100L, 330L, 610L)), paste0("r", seq_len(2040L)))
  f <- with_test_bindings(.as_factor, factor = function(x, ...) {
    if (is.character(x) && length(x) >= 1024L) stop("factored all descending character rows")
    base::factor(x, ...)
  })
  expect_identical(f(x), factor(x))
})

test_that("Mixed singleton and empty recodes use previously validated indices", {
  groups <- rep(list(integer()), 1300L)
  picked <- seq.int(1L, 1300L, by = 2L)
  groups[picked] <- as.list(picked)
  x <- factor(seq_len(1400L))
  f <- with_test_bindings(fct_to_group, lapply = function(X, FUN, ...) {
    if (identical(substitute(X), quote(selected)) && identical(substitute(FUN), quote(as.integer)))
      stop("coerced each already checked recode index")
    base::lapply(X, FUN, ...)
  })
  expect_identical(f(x, groups), fct_to_group(x, groups))
})

test_that("An already leading factor selection does not create a complement", {
  x <- ordered(rep(c("a", "b", "c"), 500L), levels = c("a", "b", "c", "d"))
  f <- with_test_bindings(fct_cat, rep.int = function(x, times) {
    if (identical(x, TRUE) && identical(substitute(times), quote(length(cur))))
      stop("built a complement for the unchanged factor")
    base::rep.int(x, times)
  })
  expect_identical(f(x, 1:2), x)
  expect_identical(f(x, integer()), x)
  expect_error(f(x, 2:1), "built a complement for the unchanged factor")
})

test_that("Long lists of native factor positions share index validation", {
  x <- factor(seq_len(512L))
  args <- c(list(x), as.list(seq.int(350L, 1L)))
  expected <- do.call(fct_cat, args)
  validator <- .check_integer_index
  seen <- 0L
  local_mocked_bindings(.check_integer_index = function(x, arg_name, n_levels) {
    seen <<- seen + 1L
    validator(x, arg_name, n_levels)
  }, .package = "UtilsR")
  expect_identical(do.call(fct_cat, args), expected)
  expect_identical(seen, 1L)
  args[[200L]] <- -1L
  expect_error(do.call(fct_cat, args), "must be between")
})

test_that("A matching factor level prefix needs no lookup and retains its attributes", {
  levels <- sprintf("lv%04d", 1:1300)
  x <- structure(c(1L, 10L, NA_integer_), levels = levels, class = "factor",
                 label = "Category")
  f <- with_test_bindings(fct_cat, match = function(x, table, ...) {
    if (identical(substitute(x), quote(new_order))) stop("looked up a factor prefix already in order")
    base::match(x, table, ...)
  })
  expect_identical(f(x, levels[1:300]), x)
  expect_identical(fct_cat(x, levels[1:300]), x)
})

test_that("Sorted replacement labels keep factor codes and metadata", {
  labels <- sprintf("label_%04d", seq_len(200L))
  x <- stats::setNames(ordered(rep(c("old_0004", "old_0001", NA), 17L),
    levels = sprintf("old_%04d", seq_len(200L))), paste0("row", seq_len(51L)))
  attr(x, "label") <- "Band"
  expected <- fct_cat(x, new_labels = labels)
  f <- with_test_bindings(fct_cat, anyDuplicated = function(x, ...) {
    if (identical(x, labels)) stop("hashed sorted replacement labels")
    base::anyDuplicated(x, ...)
  })
  expect_identical(f(x, new_labels = labels), expected)
  expect_identical(levels(expected), labels)
  expect_identical(attr(expected, "label"), "Band")
})

test_that("Opposite logical endpoints suffice to declare both factor levels", {
  f <- .as_factor
  x <- stats::setNames(c(rep(c(FALSE, NA, TRUE), 405L), TRUE), paste0("id", seq_len(1216L)))
  environment(f) <- list2env(list(all = function(..., na.rm = FALSE) {
    if (identical(list(...)[[1L]], x)) stop("rescanned both logical levels despite opposite endpoints")
    base::all(..., na.rm = na.rm)
  }), parent = environment(f))
  expect_identical(f(x), factor(x))
  for (other in list(rep(NA, 1200L), rep(FALSE, 1200L), rep(TRUE, 1200L))) {
    expect_identical(f(other), factor(other))
  }
})

test_that("Long double factor indices reuse the checked integer conversion", {
  x <- seq_len(1700L) / 1
  fn <- with_test_bindings(.check_integer_index, trunc = function(x, ...) {
    if (length(x) > 1024L && all(x == base::trunc(x))) stop("truncated already convertible factor indices")
    base::trunc(x, ...)
  })
  expect_identical(fn(x, "indices", length(x)), seq_along(x))
  expect_error(fn(c(1, 2.5), "indices", 3L), "finite integer values")
  expect_error(fn(c(1, 5), "indices", 3L), "between 1 and 3")
})

test_that("All-missing sparse factors do not look up empty recode targets", {
  x <- ordered(rep.int(NA_character_, 1300L), levels = sprintf("k%04d", 1:5400))
  fn <- with_test_bindings(.recode_factor, match = function(x, table, ...) {
    if (identical(substitute(x), quote(tally$row_codes)) && !length(table))
      stop("looked up wholly missing factor codes")
    base::match(x, table, ...)
  })
  expect_identical(fn(x, list(known = "k0001")), ordered(rep.int(NA_character_, 1300L)))
  expect_error(fn(x, list(known = "unseen")), "not found")
})

test_that("Ascending recode positions establish uniqueness without a hash table", {
  x <- ordered(seq_len(1536L), levels = seq_len(1536L))
  groups <- list(lo = 1:768, hi = 769:1536)
  expected <- .recode_factor(x, groups, checked_indices = TRUE)
  recode <- with_test_bindings(.recode_factor, anyDuplicated = function(x, ...) {
    if (length(x) == 1536L) stop("hashed ascending recode positions")
    base::anyDuplicated(x, ...)
  })
  expect_identical(recode(x, groups, checked_indices = TRUE), expected)
  expect_identical(levels(expected), c("lo", "hi"))
})

test_that("Plain numeric factor groups share one checked index vector", {
  n <- 1300L
  x <- ordered(seq_len(n), levels = seq_len(n))
  g <- stats::setNames(as.list(as.double(seq_len(n))), paste0("group", seq_len(n)))
  expected <- fct_cat(x, groups = g)
  recode <- with_test_bindings(fct_cat, .check_integer_index = function(x, ...) {
    if (length(x) == 1L) stop("validated each numeric recode group")
    .check_integer_index(x, ...)
  })
  expect_identical(recode(x, groups = g), expected)
  expect_identical(levels(expected), names(g))
  g[[10L]] <- 2.5
  expect_error(fct_cat(x, groups = g), "group10.*finite integer")
})

test_that("Unnamed factor positions do not allocate a vector of missing argument names", {
  input <- ordered(c("a", "b", NA, "c"), levels = letters[1:3])
  reorder <- with_test_bindings(fct_cat, logical = function(length = 0L) {
    if (identical(substitute(length), quote(length(dots)))) stop("allocated a mask for unnamed factor arguments")
    base::logical(length)
  })
  expect_identical(reorder(input, 3L, 1L), fct_cat(input, 3L, 1L))
  expect_error(reorder(input, 3L, a = 1L), "must be ALL named")
})

test_that("Small native factor index vectors reuse validated extrema", {
  check <- with_test_bindings(.check_integer_index, anyNA = function(x, ...) {
    if (is.integer(x)) stop("checked native index missingness again")
    base::anyNA(x, ...)
  })
  expect_identical(check(c(first = 3L, second = 2L, last = 1L), "ref_idx", 3L), c(3L, 2L, 1L))
  expect_error(.check_integer_index(c(1L, NA_integer_), "ref_idx", 3L), "finite integer")
  expect_error(.check_integer_index(c(1L, 4L), "ref_idx", 3L), "between 1 and 3")
})

test_that("Wholly missing native integers do not need two factor range probes", {
  x <- stats::setNames(rep.int(NA_integer_, 1500L), rep.int("missing", 1500L))
  expected <- .as_factor(x)
  convert <- with_test_bindings(.as_factor, max = function(...) {
    if (identical(substitute(list(...))[[2L]], quote(-Inf))) stop("read a second integer missingness sentinel")
    base::max(...)
  })
  expect_identical(convert(x), expected)
  nonfinite <- c(NA_real_, -Inf, rep.int(NA_real_, 1498L))
  expect_identical(levels(.as_factor(nonfinite)), "-Inf")
})

test_that("Binary factor splits index native codes without an integer copy", {

  x <- ordered(rep(c("early", "late", NA, "mid"), 510L),
               levels = c("early", "mid", "late"))
  names(x) <- rep(c("p", "q"), length.out = length(x))
  f <- with_test_bindings(.do_binary, as.integer = function(x, ...) {
    if (is.factor(x) && length(x) > 2000L) stop("copied the factor codes before applying the binary lookup")
    base::as.integer(x, ...)
  })
  expect_identical(f(x, c(1L, 3L)), fct_cat(x, ref_idx = c(1L, 3L)))

})

test_that("Releveling a wholly missing sparse factor keeps its missing positions directly", {
  x <- ordered(rep.int(NA_integer_, 1200L), levels = seq_len(1600L))
  f <- with_test_bindings(.relevel_factor, "match" = function(v, ...) {
    if (identical(substitute(v), quote(tally$row_codes))) stop("performed redundant work")
    base::"match"(v, ...)
  })
  want <- rev(levels(x))
  expect_identical(f(x, want, rev(seq_along(want))), .relevel_factor(x, want, rev(seq_along(want))))
})

test_that("All-missing binary factors allocate only final missing codes", {
  f <- with_test_bindings(.do_binary, "is.na" = function(x, ...) {
    if (identical(substitute(x), quote(codes))) stop("performed redundant work")
    base::"is.na"(x, ...)
  })
  x <- ordered(rep(NA_character_, 1600L), levels = c("control", "treatment"))
  names(x) <- paste0("row", seq_along(x))
  out <- f(x, 1:2)
  expect_identical(out, .do_binary(x, 1:2))
  expect_identical(levels(out), character())
  expect_true(all(is.na(out)))
})

test_that("Single-target factor recodes handle fully missing codes without a mask", {
  x <- ordered(rep(NA_character_, 1500L), levels = c("a", "b"))
  names(x) <- paste0("row", seq_along(x))
  expected <- fct_cat(x, any = c("a", "b"))
  f <- with_test_bindings(.recode_factor, "is.na" = function(x, ...) {
    if (is.integer(x) && length(x) == 1500L) stop("performed redundant work")
    base::"is.na"(x, ...)
  })
  expect_identical(f(x, list(any = c("a", "b"))), expected)
  expect_identical(levels(expected), character())
})

test_that("Native integer index vectors use validated plain storage", {
  plain <- rep.int(c(1L, 3L, 2L), 420L)
  f <- with_test_bindings(.check_integer_index, "as.integer" = function(x, ...) {
    if (identical(x, plain)) stop("performed redundant work")
    base::"as.integer"(x, ...)
  })
  expect_identical(f(plain, "recode index", 3L), plain)
  expect_identical(f(setNames(plain, seq_along(plain)), "recode index", 3L), plain)
  expect_error(f(c(plain, NA_integer_), "recode index", 3L), "finite integer")
})

test_that("Reverse factor codes with a single subtraction", {
  f <- with_test_bindings(fct_cat, "+" = function(e1, e2) {
    if (length(e1) > 1024L && identical(e2, 1L)) stop("performed redundant work")
    base::"+"(e1, e2)
  })
  x <- ordered(rep(c(1L, NA, 2L, 3L), 400L))
  got <- f(x, reverse = TRUE)
  expect_identical(as.integer(got), 4L - as.integer(x))
  expect_identical(levels(got), rev(levels(x)))
})

test_that("Use matched level positions for character reorder duplicate checks", {
  f <- with_test_bindings(fct_cat, "anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(new_order))) stop("performed redundant work")
    base::"anyDuplicated"(x, ...)
  })
  x <- factor(letters)
  expect_identical(levels(f(x, rev(letters))), rev(letters))
  expect_error(f(x, c("b", "b")), "duplicated")
})

test_that("Match complete character level orders without copying the level vector", {
  f <- with_test_bindings(fct_cat, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(cur)) && identical(substitute(i), quote(seq_along(new_order)))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- factor(seq_len(1800L))
  expect_identical(f(x, levels(x)), x)
})

test_that("Validate sorted binary references without a duplicate table", {
  f <- with_test_bindings(.do_binary, "anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(ref_idx))) stop("performed redundant work")
    base::"anyDuplicated"(x, ...)
  })
  x <- factor(seq_len(1800L))
  expect_identical(as.integer(f(x, 1:900)), rep(1:2, each = 900L))
})

test_that("Skip empty level position lookups for missing sparse factors", {
  f <- with_test_bindings(.relevel_factor, "match" = function(x, ...) {
    if (identical(substitute(x), quote(observed))) stop("performed redundant work")
    base::"match"(x, ...)
  })
  x <- ordered(rep(NA_integer_, 1250L), levels = 1:1500)
  got <- f(x, rev(levels(x)), 1500:1)
  expect_identical(levels(got), rev(levels(x)))
  expect_identical(as.integer(got), as.integer(x))
})

test_that("Reuse singleton character recode names without repeating them", {
  f <- with_test_bindings(.recode_factor, "rep" = function(x, ...) {
    if (identical(substitute(x), quote(names(newlevels)))) stop("performed redundant work")
    base::"rep"(x, ...)
  })
  x <- factor(letters)
  groups <- setNames(as.list(letters), LETTERS)
  expect_identical(levels(f(x, groups)), LETTERS)
})

test_that("Map a complete ordered recode without allocating a level replacement copy", {
  f <- with_test_bindings(.recode_factor, "[<-" = function(x, i, value) {
    if (identical(substitute(i), quote(pos)) && is.character(x)) stop("performed redundant work")
    base::"[<-"(x, i, value = value)
  })
  x <- factor(1:1800)
  groups <- setNames(as.list(1:1800), paste0("id", 1:1800))
  got <- f(x, groups, checked_indices = TRUE, indices = 1:1800)
  expect_identical(levels(got), names(groups))
  expect_identical(as.integer(got), 1:1800)
})

test_that("Keep native missing integer storage when constructing a factor", {
  f <- with_test_bindings(.as_factor, "rep.int" = function(x, ...) {
    if (identical(x, NA_integer_)) stop("performed redundant work")
    base::"rep.int"(x, ...)
  })
  x <- setNames(rep.int(NA_integer_, 1500L), paste0("id", 1:1500))
  expect_identical(f(x), factor(x))
  tagged <- structure(x, label = "raw data")
  expect_identical(f(tagged), factor(x))
})

test_that("Encode strictly descending text factors without a run dictionary", {
  f <- with_test_bindings(.as_factor, "getExportedValue" = function(x, ...) {
    if (identical(x, "vctrs")) stop("performed redundant work")
    base::"getExportedValue"(x, ...)
  })
  skip_if_not("vec_run_sizes" %in% getNamespaceExports("vctrs"))
  x <- sprintf("v%04d", 1600:1)
  expect_identical(f(x), factor(x))
})

test_that("Reuse ordered distinct keys for repeated numeric category encodings", {
  f <- with_test_bindings(.as_factor, "order" = function(x, ...) {
    if (identical(substitute(x), quote(keys)) && !anyNA(x)) stop("performed redundant work")
    base::"order"(x, ...)
  })
  x <- rep(c(0.5, 1.5, 2.5), 520L)
  expect_identical(f(x), factor(x))
  for (blank in list(NA_integer_, NA_real_, NaN)) {
    missing <- f(rep.int(blank, 64L))
    expect_identical(levels(missing), character())
    expect_identical(as.integer(missing), rep.int(NA_integer_, 64L))
  }
})

test_that("Select mixed recode label lists only once", {
  f <- with_test_bindings(.recode_factor, "lengths" = function(x, ...) {
    if (identical(substitute(x), quote(newlevels[literal]))) stop("performed redundant work")
    base::"lengths"(x, ...)
  })
  x <- factor(c("v1", "v5", "v9", NA), levels = paste0("v", 1:200))
  groups <- list(first = c("v1", "v3"), second = 5L, third = "v9")
  expect_identical(f(x, groups), .recode_factor(x, groups))
})

test_that("Use the sparse tally codes directly when no level is observed", {
  f <- with_test_bindings(.recode_factor, "rep.int" = function(x, ...) {
    if (identical(substitute(x), quote(NA_integer_))) stop("performed redundant work")
    base::"rep.int"(x, ...)
  })
  x <- ordered(rep(NA_character_, 50L), levels = as.character(1:100))
  names(x) <- paste0("r", seq_along(x))
  expect_identical(f(x, list(first = 2L)), .recode_factor(x, list(first = 2L)))
})

test_that("Map complete sparse recodes by their observed level numbers", {
  f <- with_test_bindings(.recode_factor, "match" = function(x, ...) {
    if (identical(substitute(x), quote(observed))) stop("performed redundant work")
    base::"match"(x, ...)
  })
  x <- ordered(c(1L, 900L, 400L, NA), levels = 1:1200)
  g <- setNames(as.list(1:1200), paste0("label", 1:1200))
  expect_identical(f(x, g, checked_indices = TRUE), .recode_factor(x, g, checked_indices = TRUE))
})

test_that("Reuse mapped labels when every sparse observation is recoded", {
  f <- with_test_bindings(.recode_factor, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(lvls)) && identical(substitute(i), quote(observed))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- factor(c(2L, 10L, 22L, NA), levels = 1:50)
  g <- list(B = c(2L, 22L), A = 10L)
  expect_identical(f(x, g), .recode_factor(x, g))
})

test_that("Retain dense observation codes for pure level relabelling", {
  f <- with_test_bindings(.recode_factor, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(target_id)) && identical(substitute(i), quote(x))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- ordered(rep(c(1:6, NA_integer_), 240L))
  names(x) <- paste0("r", seq_along(x))
  g <- setNames(as.list(1:6), LETTERS[1:6])
  expect_identical(f(x, g), .recode_factor(x, g))
  expect_identical(as.integer(f(x, g)), as.integer(x))
})

test_that("Return existing missing binary codes for a fully selected reference", {
  f <- with_test_bindings(.do_binary, "rep.int" = function(x, ...) {
    if (identical(substitute(x), quote(NA_integer_))) stop("performed redundant work")
    base::"rep.int"(x, ...)
  })
  x <- ordered(rep(NA_character_, 1500L), levels = c("ref", "other"))
  names(x) <- paste0("r", seq_along(x))
  expect_identical(f(x, 1:2), .do_binary(x, 1:2))
})

test_that("Recognize entirely missing character categories before ordering labels", {
  f <- with_test_bindings(.as_factor, "is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("performed redundant work")
    base::"is.unsorted"(x, ...)
  })
  x <- setNames(rep(NA_character_, 1200L), as.character(1:1200))
  expect_identical(f(x), factor(x))
})

test_that("Validate group labels without a vector of negated names", {
  f <- with_test_bindings(fct_cat, "!" = function(x, ...) {
    if (identical(substitute(x), quote(nzchar(names(groups))))) stop("performed redundant work")
    base::"!"(x, ...)
  })
  x <- factor(rep(seq_len(300L), 2L))
  expect_identical(f(x, groups = list(early = 1:100, late = 101:300)), fct_cat(x, groups = list(early = 1:100, late = 101:300)))
})

test_that("Reuse plain character labels in factor relabelling", {
  f <- with_test_bindings(fct_cat, "as.character" = function(x, ...) {
    if (identical(substitute(x), quote(new_labels))) stop("performed redundant work")
    base::"as.character"(x, ...)
  })
  x <- factor(rep(seq_len(300L), 2L))
  expect_identical(f(x, new_labels = sprintf("key%03d", 1:300)), fct_cat(x, new_labels = sprintf("key%03d", 1:300)))
})

test_that("Avoid collecting unused factor mode arguments", {
  f <- with_test_bindings(fct_cat, "list" = function(...) {
    if (...length() == 0L) stop("performed redundant work")
    base::"list"(...)
  })
  x <- factor(c("high", "low", NA))
  expect_identical(f(x), x)
  expect_identical(f(1:12), factor(1:12))
})

test_that("Keep a single plain character level order intact", {
  f <- with_test_bindings(fct_cat, "unname" = function(x, ...) {
    if (identical(substitute(x), quote(c(...)))) stop("performed redundant work")
    base::"unname"(x, ...)
  })
  x <- factor(rep(seq_len(300L), 2L))
  expect_identical(f(x, rev(levels(x))), fct_cat(x, rev(levels(x))))
})

test_that("Validate a lone numeric factor order directly", {
  f <- with_test_bindings(fct_cat, "unlist" = function(x, ...) {
    if (identical(substitute(x), quote(indices))) stop("performed redundant work")
    base::"unlist"(x, ...)
  })
  x <- factor(rep(seq_len(300L), 2L))
  expect_identical(f(x, c(9L, 3L, 5L, 8L)), fct_cat(x, c(9L, 3L, 5L, 8L)))
})

test_that("Classify literal recode arguments only once for mixed mappings", {
  f <- with_test_bindings(.recode_factor, "vapply" = function(x, ...) {
    if (identical(substitute(x), quote(newlevels)) && { passes <<- passes + 1L; passes > 1L }) stop("performed redundant work")
    base::"vapply"(x, ...)
  })
  passes <- 0L
  x <- factor(1:256)
  g <- list(alpha = "1", beta = c("2", "3"), gamma = 4:9)
  expect_identical(f(x, g), .recode_factor(x, g))
})

test_that("Detect singleton recoding widths without an equality mask", {
  f <- with_test_bindings(.recode_factor, "==" = function(e1, e2) {
    if (identical(substitute(e1), quote(sizes))) stop("performed redundant work")
    base::"=="(e1, e2)
  })
  x <- factor(1:160)
  g <- stats::setNames(as.list(1:160), paste0("group", 1:160))
  expect_identical(f(x, g, checked_indices = TRUE), .recode_factor(x, g, checked_indices = TRUE))
})

test_that("Derive dense merged factor levels from occupied group names", {
  f <- with_test_bindings(.recode_factor, "unique" = function(x, ...) {
    if (identical(substitute(x), quote(mapped))) stop("performed redundant work")
    base::"unique"(x, ...)
  })
  x <- factor(rep(1:1600, 2L))
  g <- list(a = 1:800, empty = integer(), b = 801:1600)
  expect_identical(f(x, g, checked_indices = TRUE), factor(rep(rep(c("a", "b"), each = 800L), 2L)))
})

test_that("Use native codes for binary factors already in reference order", {
  f <- with_test_bindings(.do_binary, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(level_codes)) && identical(substitute(i), quote(x))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- ordered(rep(c("a", "b", NA), 500L))
  expect_identical(f(x, 1L), .do_binary(x, 1L))
})

test_that("Skip binary set subtraction for empty observed factor domains", {
  f <- with_test_bindings(.do_binary, "setdiff" = function(x, ...) {
    if (identical(substitute(x), quote(candidate_codes))) stop("performed redundant work")
    base::"setdiff"(x, ...)
  })
  x <- factor(rep(NA_integer_, 6L), levels = 1:20)
  expect_identical(f(x, 5L), .do_binary(x, 5L))
})

test_that("Reuse integer conversion for short whole double factor indices", {
  f <- with_test_bindings(.check_integer_index, "trunc" = function(x, ...) {
    if (identical(substitute(x), quote(x)) && length(x) > 1L) stop("performed redundant work")
    base::"trunc"(x, ...)
  })
  expect_identical(f(c(3, 1, 2), "index", 5L), c(3L, 1L, 2L))
  expect_error(f(0.1, "index", 5L), "finite integer")
})

test_that("Filter unused recoding names only when a group is empty", {
  f <- with_test_bindings(.recode_factor, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(names(newlevels))) && !missing(i) && identical(substitute(i), quote(sizes > 0L))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  x <- factor(letters[1:6])
  expect_identical(levels(f(x, list(ab = 1:2, rest = 3:6))), c("ab", "rest"))
})

test_that("Bypass level lookup when sparse recodes miss all observed levels", {
  f <- with_test_bindings(.recode_factor, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(groups)) && !missing(i) && identical(substitute(i), quote(recoded))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  x <- factor(c("b", "c", NA_character_), levels = letters)
  expect_identical(f(x, list(tail = 20:26)), droplevels(x))
})

test_that("Resolve date run support only for repeated sorted timestamps", {
  f <- with_test_bindings(.as_factor, "getNamespaceExports" = function(x, ...) {
    if (identical(substitute(x), quote("vctrs"))) stop("performed redundant work")
    base::"getNamespaceExports"(x, ...)
  })
  x <- as.Date("2020-01-01") + 1:1300
  expect_identical(f(x), .as_factor(x))
})

test_that("Reuse cumulative run endpoints for repeated date labels", {
  f <- with_test_bindings(.as_factor, "-" = function(e1, e2) {
    if (identical(substitute(e1), quote(cumsum(sizes)))) stop("performed redundant work")
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  })
  x <- as.Date("2020-01-01") + rep(20:1, each = 80)
  expect_identical(f(x), .as_factor(x))
})

test_that("Construct descending time factor codes from the run count", {
  f <- with_test_bindings(.as_factor, "rev" = function(x, ...) {
    if (identical(substitute(x), quote(ids))) stop("performed redundant work")
    base::"rev"(x, ...)
  })
  x <- as.POSIXct("2020-01-01", tz = "UTC") + rep(20:1, each = 80)
  expect_identical(f(x), .as_factor(x))
})

test_that("Delay character run discovery until the factor order is known", {
  f <- with_test_bindings(.as_factor, "getNamespaceExports" = function(x, ...) {
    if (identical(substitute(x), quote("vctrs"))) stop("performed redundant work")
    base::"getNamespaceExports"(x, ...)
  })
  x <- sprintf("c%04d", 1500:1)
  expect_identical(f(x), .as_factor(x))
})

test_that("Generate descending category run codes without reversing indices", {
  f <- with_test_bindings(.as_factor, "rev" = function(x, ...) {
    if (identical(substitute(x), quote(ids))) stop("performed redundant work")
    base::"rev"(x, ...)
  })
  x <- rep(sprintf("c%04d", 30:1), each = 60)
  expect_identical(f(x), .as_factor(x))
})

test_that("Read integer category representatives directly at run ends", {
  f <- with_test_bindings(.as_factor, "-" = function(e1, e2) {
    if (identical(substitute(e1), quote(cumsum(sizes)))) stop("performed redundant work")
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  })
  x <- rep(c(1L, 6000L, 24000L), each = 600)
  expect_identical(f(x), .as_factor(x))
})

test_that("Construct reverse numeric category indices in one step", {
  f <- with_test_bindings(.as_factor, "rev" = function(x, ...) {
    if (identical(substitute(x), quote(seq_along(sizes)))) stop("performed redundant work")
    base::"rev"(x, ...)
  })
  x <- rep(c(8.5, 3.1, 2.2), each = 600)
  expect_identical(f(x), .as_factor(x))
})

test_that("Use native missing codes for fully collapsed recodes", {
  f <- with_test_bindings(.recode_factor, "rep.int" = function(x, times) {
    if (identical(substitute(x), quote(NA_integer_)) && identical(substitute(times), quote(n))) stop("performed redundant work")
    base::"rep.int"(x, times)
  })
  x <- ordered(rep(NA_integer_, 1500), levels = 1:3)
  g <- list(all = 1:3)
  expect_identical(f(x, g), .recode_factor(x, g))
})

test_that("Keep both observed binary labels without subsetting", {
  f <- with_test_bindings(.do_binary, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(labels)) && !missing(i) && identical(substitute(i), quote(present))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  x <- factor(rep(c("A", "B"), 850))
  expect_identical(f(x, 1L), .do_binary(x, 1L))
})

test_that("Bypass duplicate tables for single binary references", {
  f <- with_test_bindings(.do_binary, "anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(ref_idx))) stop("performed redundant work")
    base::"anyDuplicated"(x, ...)
  })
  x <- factor(c("A", "B", "C"))
  expect_identical(f(x, 2L), .do_binary(x, 2L))
})

test_that("Read a single plain recode label vector without flattening a list", {
  f <- with_test_bindings(.recode_factor, "unlist" = function(x, ...) {
    if (identical(substitute(x), quote(newlevels))) stop("redundant unlist call")
    base::`unlist`(x, ...)
  })
  x <- factor(rep(letters, 20))
  y <- f(x, list(first = letters[1:3]))
  expect_identical(levels(y), c("first", letters[4:26]))
  expect_identical(as.integer(y)[1:4], c(1L, 1L, 1L, 2L))
})

test_that("Skip the duplicate table for singleton factor recodes", {
  f <- with_test_bindings(.recode_factor, "anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(pos))) stop("redundant anyDuplicated call")
    base::`anyDuplicated`(x, ...)
  })
  y <- f(factor(letters), list(start = "b"))
  expect_identical(levels(y), c("start", letters[-2L]))
  expect_identical(as.integer(y)[1:2], 2:1)
})

test_that("Reuse observed factor keys when a sparse recode follows their exact order", {
  f <- with_test_bindings(.recode_factor, "match" = function(x, ...) {
    if (identical(substitute(x), quote(observed))) stop("redundant match call")
    base::`match`(x, ...)
  })
  x <- structure(c(2L, NA_integer_, 1L, 1L), levels = as.character(1:5000), class = "factor")
  y <- f(x, list(low = "1", high = "2"))
  expect_identical(levels(y), c("low", "high"))
  expect_identical(as.integer(y), as.integer(x))
})

test_that("Avoid filtering complete sparse recode labels against themselves", {
  f <- with_test_bindings(.recode_factor, "%in%" = function(x, ...) {
    if (identical(substitute(x), quote(new_levels))) stop("redundant %in% call")
    base::`%in%`(x, ...)
  })
  x <- structure(c(2L, NA_integer_, 1L, 1L), levels = as.character(1:5000), class = "factor")
  y <- f(x, list(a = 1L, b = 2L))
  expect_identical(as.character(y), c("b", NA, "a", "a"))
})

test_that("Index sparse recode targets directly after dropping unused labels", {
  f <- with_test_bindings(.recode_factor, "match" = function(x, ...) {
    if (identical(substitute(x), quote(target))) stop("redundant match call")
    base::`match`(x, ...)
  })
  x <- structure(c(2L, NA_integer_, 1L, 1L), levels = as.character(1:5000), class = "factor")
  y <- f(x, list(absent = "5000", a = "1", b = "2"))
  expect_identical(levels(y), c("a", "b"))
  expect_identical(as.integer(y), as.integer(x))
})

test_that("Retain sparse row codes when a recode changes only the observed labels", {
  f <- with_test_bindings(.recode_factor, "match" = function(x, ...) {
    if (identical(substitute(x), quote(tally$row_codes))) stop("redundant match call")
    base::`match`(x, ...)
  })
  x <- structure(c(2L, NA_integer_, 1L, 1L), levels = as.character(1:5000), class = "factor")
  names(x) <- letters[1:4]
  y <- f(x, list(first = 1L, second = 2L))
  expect_identical(names(y), names(x))
  expect_identical(as.integer(y), as.integer(x))
  expect_identical(levels(y), c("first", "second"))
})

test_that("Reuse short ordered sparse rows for nonidentity recodes", {
  f <- with_test_bindings(.recode_factor, "match" = function(x, ...) {
    if (identical(substitute(x), quote(tally$row_codes))) stop("redundant match call")
    base::`match`(x, ...)
  })
  x <- factor(c(4, 5, 9), levels = 1:100)
  y <- f(x, list(first = "9", rest = c("4", "5")))
  expect_identical(levels(y), c("first", "rest"))
  expect_identical(as.integer(y), c(2L, 2L, 1L))
})

test_that("Use the new level positions directly for a single observed row", {
  f <- with_test_bindings(.relevel_factor, "rep.int" = function(x, ...) {
    if (identical(substitute(x), quote(positions))) stop("redundant rep.int call")
    base::`rep.int`(x, ...)
  })
  x <- ordered("b", levels = letters)
  y <- f(x, rev(letters))
  expect_identical(y, ordered("b", levels = rev(letters)))
})

test_that("Use a constant binary lookup for a two-level reference in original order", {
  f <- with_test_bindings(.do_binary, "rep.int" = function(x, ...) {
    if (identical(substitute(x), quote(2L))) stop("redundant rep.int call")
    base::`rep.int`(x, ...)
  })
  x <- ordered(c("a", NA, "b", "a"))
  y <- f(x, 1L)
  expect_identical(y, ordered(c("a", NA, "Oth", "a"), levels = c("a", "Oth")))
})

test_that("Use a present final code to confirm a single binary level", {
  f <- with_test_bindings(.do_binary, "max" = function(x, ...) {
    if (identical(substitute(x), quote(0L))) stop("redundant max call")
    base::`max`(x, ...)
  })
  x <- factor(c(rep(NA_character_, 4000L), "ref"))
  expect_identical(f(x, 1L), x)
})

test_that("Retain original rows when releveling only unused factor levels", {
  f <- with_test_bindings(.relevel_factor, "match" = function(x, ...) {
    if (identical(substitute(x), quote(tally$row_codes))) stop("redundant match call")
    base::`match`(x, ...)
  })
  x <- structure(c(2L, NA_integer_, 1L, 1L), levels = as.character(1:5000), class = "factor")
  p <- c(1:2, 5000:3)
  y <- f(x, levels(x)[p], p)
  expect_identical(levels(y), levels(x)[p])
  expect_identical(as.integer(y), as.integer(x))
})

test_that("Establish a present logical level from equal nonmissing endpoints", {
  f <- with_test_bindings(.as_factor, "all" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant all call")
    base::`all`(x, ...)
  })
  x <- rep(c(FALSE, NA, FALSE), 1000)
  expect_identical(f(x), factor(x))
})

test_that("Read repeated character factor labels at cumulative run ends", {
  f <- with_test_bindings(.as_factor, "-" = function(x, ...) {
    if (identical(substitute(x), quote(cumsum(sizes)))) stop("redundant - call")
    base::`-`(x, ...)
  })
  x <- rep(c("c", "b", "a"), each = 500L)
  names(x) <- seq_along(x)
  expect_identical(f(x), factor(x))
})

test_that("Check compact factor bin coverage without allocating a presence mask", {
  f <- with_test_bindings(.as_factor, ">" = function(x, ...) {
    if (identical(substitute(x), quote(tabulate(bins, nbins = span + 1L)))) stop("redundant > call")
    base::`>`(x, ...)
  })
  x <- rep(c(4L, 2L, 3L, NA_integer_), 1000)
  expect_identical(f(x), factor(x))
})

test_that("Generate only occupied compact integer labels for gapped category ranges", {
  f <- with_test_bindings(.as_factor, "seq.int" = function(x, ...) {
    if (identical(substitute(x), quote(lower))) stop("redundant seq.int call")
    base::`seq.int`(x, ...)
  })
  x <- rep(c(100L, NA_integer_, -4L, 17L), 1000)
  expect_identical(f(x), factor(x))
})

test_that("Skip ordered category checks when a grouped numeric key begins with a reversal", {
  f <- with_test_bindings(.as_factor, "anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(keys))) stop("redundant anyNA call")
    base::`anyNA`(x, ...)
  })
  x <- rep(c(3.25, 1.5, -2.5), 2000L)
  expect_identical(f(x), factor(x))
})

test_that("Validate a single double factor index without computing extrema", {
  f <- with_test_bindings(.check_integer_index, "min" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant min call")
    base::`min`(x, ...)
  })
  expect_identical(f(c(named = 2), "index", 3L), 2L)
  expect_identical(f(1, "index", 2L), 1L)
})

test_that("Accept an empty native index before range validation", {
  f <- with_test_bindings(.check_integer_index, "anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant anyNA call")
    base::`anyNA`(x, ...)
  })
  expect_identical(f(integer(), "index", 4L), integer())
  expect_identical(f(numeric(), "index", 4L), integer())
})

test_that("Validate a decreasing factor permutation without a duplicate table", {
  f <- with_test_bindings(fct_cat, "anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(indices))) stop("redundant anyDuplicated call")
    base::`anyDuplicated`(x, ...)
  })
  x <- factor(1:512)
  y <- f(x, 512:1)
  expect_identical(levels(y), rev(levels(x)))
  expect_identical(as.integer(y), 512:1)
})

test_that("Keep short matched character prefixes in their current factor order", {
  f <- with_test_bindings(fct_cat, "rep.int" = function(x, ...) {
    if (identical(substitute(x), quote(TRUE))) stop("redundant rep.int call")
    base::`rep.int`(x, ...)
  })
  x <- ordered(c("d", "c", "b", "a"))
  expect_identical(f(x, c("a", "b")), x)
})

test_that("Keep one validated group vector instead of flattening it again", {
  f <- with_test_bindings(.recode_factor, "unlist" = function(x, ...) {
    if (identical(substitute(x), quote(newlevels))) stop("redundant unlist call")
    base::`unlist`(x, ...)
  })
  x <- factor(c("a", "b", "c", NA, "a"))
  expect_identical(f(x, list(first = 1:2), checked_indices = TRUE), .recode_factor(x, list(first = 1:2), checked_indices = TRUE))
})

test_that("Avoid hashing a single replacement level", {
  f <- with_test_bindings(fct_cat, "anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(new_labels))) stop("redundant anyDuplicated call")
    base::`anyDuplicated`(x, ...)
  })
  x <- ordered(c("a", NA))
  expect_identical(f(x, new_labels = "only"), fct_cat(x, new_labels = "only"))
})

test_that("Send labels with equal endpoints directly to factor merging", {
  f <- with_test_bindings(fct_cat, "anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(new_labels))) stop("redundant anyDuplicated call")
    base::`anyDuplicated`(x, ...)
  })
  x <- factor(c("a", "b", "c", NA, "a"))
  expect_identical(f(x, new_labels = c("X", "Y", "X")), fct_cat(x, new_labels = c("X", "Y", "X")))
})

test_that("Reuse the checked replacement vector when updating label metadata", {
  f <- with_test_bindings(fct_cat, "levels" = function(x, ...) {
    if (identical(substitute(x), quote(x)) && identical(attr(x, "levels"), LETTERS[1:3])) stop("redundant levels call")
    base::`levels`(x, ...)
  })
  x <- factor(c("a", "b", "c", NA, "a"))
  expect_identical(f(x, new_labels = LETTERS[1:3]), fct_cat(x, new_labels = LETTERS[1:3]))
})

test_that("Bypass name reductions on unnamed reorder arguments", {
  f <- with_test_bindings(fct_cat, "any" = function(x, ...) {
    if (identical(substitute(x), quote(has_names))) stop("redundant any call")
    base::`any`(x, ...)
  })
  x <- factor(c("a", "b", "c", NA, "a"))
  expect_identical(f(x, 3L, 2L), fct_cat(x, 3L, 2L))
})

test_that("Classify a single reorder vector without a list traversal", {
  f <- with_test_bindings(fct_cat, "vapply" = function(X, FUN, FUN.VALUE, ...) {
    if (identical(substitute(FUN), quote(is.character))) stop("redundant vapply call")
    base::vapply(X, FUN, FUN.VALUE, ...)
  })
  x <- factor(c("a", "b", "c", NA, "a"))
  expect_identical(f(x, c("b", "c")), fct_cat(x, c("b", "c")))
})

test_that("Reuse a complete short level order for the identity check", {
  f <- with_test_bindings(fct_cat, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(cur)) && !missing(i) && identical(substitute(i), quote(indices))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  })
  x <- factor(c("a", "b", "c", NA, "a"))
  expect_identical(f(x, c("a", "b", "c")), fct_cat(x, c("a", "b", "c")))
})

test_that("Skip the reorder identity sequence when the first index moves", {
  f <- with_test_bindings(fct_cat, "seq_along" = function(x, ...) {
    if (identical(substitute(x), quote(indices))) stop("redundant seq_along call")
    base::`seq_along`(x, ...)
  })
  x <- factor(seq_len(2048L), levels = seq_len(2048L))
  expect_identical(f(x, 2048:1), fct_cat(x, 2048:1))
})

test_that("Check strictly increasing numeric orders without duplicate hashing", {
  f <- with_test_bindings(fct_cat, "anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(indices))) stop("redundant anyDuplicated call")
    base::`anyDuplicated`(x, ...)
  })
  x <- factor(seq_len(2048L), levels = seq_len(2048L))
  expect_identical(f(x, 2:1024), fct_cat(x, 2:1024))
})

test_that("Skip the duplicate table for a scalar numeric level move", {
  f <- with_test_bindings(fct_cat, "anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(indices))) stop("redundant anyDuplicated call")
    base::`anyDuplicated`(x, ...)
  })
  x <- factor(c("a", "b", "c", NA, "a"))
  expect_identical(f(x, 2L), fct_cat(x, 2L))
})

test_that("Skip duplicate lookups for single character level moves", {
  f <- with_test_bindings(fct_cat, "anyDuplicated" = function(x, ...) {
    if (is.integer(x) && length(x) == 1L) stop("redundant anyDuplicated call")
    base::`anyDuplicated`(x, ...)
  })
  x <- factor(c("a", "b", "c", NA, "a"))
  expect_identical(f(x, "b"), fct_cat(x, "b"))
})

test_that("Test position endpoints before scanning a long ascending recode", {
  f <- with_test_bindings(.recode_factor, "is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(pos))) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  })
  x <- factor(seq_len(2048L), levels = seq_len(2048L))
  expect_identical(f(x, list(rev = 2048:1), checked_indices = TRUE), .recode_factor(x, list(rev = 2048:1), checked_indices = TRUE))
})

test_that("Accept strictly descending recode positions without a duplicate table", {
  f <- with_test_bindings(.recode_factor, "anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(pos))) stop("redundant anyDuplicated call")
    base::`anyDuplicated`(x, ...)
  })
  x <- factor(seq_len(2048L), levels = seq_len(2048L))
  expect_identical(f(x, list(first = 2048:1025, second = 1024:1), checked_indices = TRUE), .recode_factor(x, list(first = 2048:1025, second = 1024:1), checked_indices = TRUE))
})

test_that("Locate a multiple recode from the first width before reducing all sizes", {
  f <- with_test_bindings(.recode_factor, "min" = function(x, ...) {
    if (identical(substitute(x), quote(sizes))) stop("redundant min call")
    base::`min`(x, ...)
  })
  x <- factor(c("a", "b", "c", NA, "a"))
  expect_identical(f(x, list(ab = c("a", "b"))), .recode_factor(x, list(ab = c("a", "b"))))
})

test_that("Use the supplied label for a single singleton recode", {
  f <- with_test_bindings(.recode_factor, "max" = function(x, ...) {
    if (identical(substitute(x), quote(sizes))) stop("redundant max call")
    base::`max`(x, ...)
  })
  x <- factor(c("a", "b", "c", NA, "a"))
  expect_identical(f(x, list(X = "a")), .recode_factor(x, list(X = "a")))
})

test_that("Use observed codes for short complete increasing sparse recodes", {
  f <- with_test_bindings(.recode_factor, "match" = function(x, ...) {
    if (identical(substitute(x), quote(observed))) stop("redundant match call")
    base::`match`(x, ...)
  })
  x <- factor(c("a", "b", NA), levels = letters)
  expect_identical(f(x, list(A = 1:13, B = 14:26), checked_indices = TRUE), .recode_factor(x, list(A = 1:13, B = 14:26), checked_indices = TRUE))
})

test_that("Avoid scanning known complete sparse recode positions for gaps", {
  f <- with_test_bindings(.recode_factor, "anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(groups))) stop("redundant anyNA call")
    base::`anyNA`(x, ...)
  })
  x <- factor(c("a", "b", NA), levels = letters)
  expect_identical(f(x, list(A = 1:13, B = 14:26), checked_indices = TRUE), .recode_factor(x, list(A = 1:13, B = 14:26), checked_indices = TRUE))
})

test_that("Reuse mapped sparse labels when all targets are in order", {
  f <- with_test_bindings(.recode_factor, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(mapped)) && !missing(i) && identical(substitute(i), quote(groups))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  })
  x <- factor(c("a", "b", NA), levels = letters)
  expect_identical(f(x, list(A = "a", B = "b")), .recode_factor(x, list(A = "a", B = "b")))
})

test_that("Reduce repeated sparse group labels before expanding the output dictionary", {
  f <- with_test_bindings(.recode_factor, "unique" = function(x, ...) {
    if (identical(substitute(x), quote(mapped))) stop("redundant unique call")
    base::`unique`(x, ...)
  })
  x <- factor(c("a", "b", NA), levels = letters)
  expect_identical(f(x, list(X = c("a", "b"))), .recode_factor(x, list(X = c("a", "b"))))
})

test_that("Check the middle code before scanning a collapsed factor for missingness", {
  f <- with_test_bindings(.recode_factor, "max" = function(x, ...) {
    if (identical(substitute(x), quote(-Inf))) stop("redundant max call")
    base::`max`(x, ...)
  })
  x <- factor(c(NA, rep(letters[1:3], 1000L), NA))
  expect_identical(f(x, list(X = letters[1:3])), .recode_factor(x, list(X = letters[1:3])))
})

test_that("Reuse the known trailing gap when collapsing a complete recode", {
  f <- with_test_bindings(.recode_factor, "anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(codes))) stop("redundant anyNA call")
    base::`anyNA`(x, ...)
  })
  x <- factor(c(rep(letters[1:3], 1000L), NA))
  expect_identical(f(x, list(X = letters[1:3])), .recode_factor(x, list(X = letters[1:3])))
})

test_that("Keep the single label when a dense recode merges the whole dictionary", {
  f <- with_test_bindings(.recode_factor, "unique" = function(x, ...) {
    if (identical(substitute(x), quote(if (min(sizes) > 0L) names(newlevels) else names(newlevels)[sizes > 0L]))) stop("redundant unique call")
    base::`unique`(x, ...)
  })
  x <- factor(rep_len(letters[1:3], 3000L))
  expect_identical(f(x, list(X = letters[1:3])), .recode_factor(x, list(X = letters[1:3])))
})

test_that("Drop unused original labels directly for a dense identity mapping", {
  f <- with_test_bindings(.recode_factor, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(target_id)) && !missing(i) && identical(substitute(i), quote(observed))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  })
  x <- factor(c("a", "b", NA, "b"), levels = letters[1:3])
  expect_identical(f(x, list(X = "a")), .recode_factor(x, list(X = "a")))
})

test_that("Bypass the recode coverage mask for a dense factor with no observed levels", {
  f <- with_test_bindings(.recode_factor, "logical" = function(x, ...) {
    if (identical(substitute(x), quote(length(new_levels)))) stop("redundant logical call")
    base::`logical`(x, ...)
  })
  x <- factor(rep(NA_character_, 256L), levels = letters)
  expect_identical(f(x, list(Z = "c")), .recode_factor(x, list(Z = "c")))
})

test_that("Use reference endpoints before checking ascending binary indices", {
  f <- with_test_bindings(.do_binary, "is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(ref_idx))) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  })
  x <- factor(1:512)
  expect_identical(f(x, 400:1), .do_binary(x, 400:1))
})

test_that("Confirm a single binary level from a middle row", {
  f <- with_test_bindings(.do_binary, "max" = function(x, ...) {
    if (identical(substitute(x), quote(0L))) stop("redundant max call")
    base::`max`(x, ...)
  })
  x <- factor(c(NA, rep("a", 3000L), NA))
  expect_identical(f(x, 1L), .do_binary(x, 1L))
})

test_that("Avoid scanning all binary references when a middle row is observed", {
  f <- with_test_bindings(.do_binary, "max" = function(x, ...) {
    if (identical(substitute(x), quote(0L))) stop("redundant max call")
    base::`max`(x, ...)
  })
  x <- factor(c(NA, rep(letters[1:3], 1000L), NA))
  expect_identical(f(x, 1:3), .do_binary(x, 1:3))
})

test_that("Mark trailing missing binary rows without a preliminary full scan", {
  f <- with_test_bindings(.do_binary, "anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(codes))) stop("redundant anyNA call")
    base::`anyNA`(x, ...)
  })
  x <- factor(c(rep(letters[1:3], 1000L), NA))
  expect_identical(f(x, 1:3), .do_binary(x, 1:3))
})

test_that("Detect both binary outcomes from an interior code when endpoints agree", {
  f <- with_test_bindings(.do_binary, "tabulate" = function(x, ...) {
    if (identical(substitute(x), quote(out))) stop("redundant tabulate call")
    base::`tabulate`(x, ...)
  })
  x <- factor(c("a", rep("b", 3000L), "a"))
  expect_identical(f(x, 1L), .do_binary(x, 1L))
})

test_that("Retain both binary labels when a short tally has no empty cell", {
  f <- with_test_bindings(.do_binary, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(labels)) && !missing(i) && identical(substitute(i), quote(present))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  })
  x <- ordered(c("a", "b", NA))
  expect_identical(f(x, 1L), .do_binary(x, 1L))
})

test_that("Filter sparse singleton references without set subtraction", {
  f <- with_test_bindings(.do_binary, "setdiff" = function(x, ...) {
    if (identical(substitute(x), quote(candidate_codes))) stop("redundant setdiff call")
    base::`setdiff`(x, ...)
  })
  x <- factor(c("a", "b"), levels = letters)
  expect_identical(f(x, 20L), .do_binary(x, 20L))
})

test_that("Use boolean labels directly for complete logical domains", {
  f <- with_test_bindings(.as_factor, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(c("FALSE", "TRUE"))) && !missing(i) && identical(substitute(i), quote(c(has_false, has_true)))) stop("redundant [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  })
  x <- c(a = TRUE, b = FALSE, d = NA)
  expect_identical(f(x), factor(x))
})

test_that("Use a present final logical value after a missing first observation", {
  f <- with_test_bindings(.as_factor, "any" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant any call")
    base::`any`(x, ...)
  })
  x <- c(rep(NA, 4096L), TRUE)
  expect_identical(f(x), factor(x))
})

test_that("Skip a full character missing mask for an observed middle label", {
  f <- with_test_bindings(.as_factor, "all" = function(x, ...) {
    if (identical(substitute(x), quote(is.na(x)))) stop("redundant all call")
    base::`all`(x, ...)
  })
  x <- c(NA, rep("b", 3000L), NA)
  expect_identical(f(x), factor(x))
})

test_that("Reject constant category text before allocating a whole equality vector", {
  f <- with_test_bindings(.as_factor, "all" = function(x, ...) {
    if (identical(substitute(x), quote(x == first))) stop("redundant all call")
    base::`all`(x, ...)
  })
  x <- c("a", rep("b", 3000L), "a")
  expect_identical(f(x), factor(x))
})

test_that("Exclude an entirely missing numeric category when its midpoint is observed", {
  f <- with_test_bindings(.as_factor, "min" = function(x, ...) {
    if (identical(substitute(x), quote(Inf))) stop("redundant min call")
    base::`min`(x, ...)
  })
  x <- c(NA_integer_, 1:4096, NA_integer_)
  expect_identical(f(x), factor(x))
})

test_that("Avoid constant category extrema for varying numeric interiors", {
  f <- with_test_bindings(.as_factor, "min" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant min call")
    base::`min`(x, ...)
  })
  x <- c(1L, rep(8L, 4096L), 1L)
  expect_identical(f(x), factor(x))
})

test_that("Use the direction of numeric endpoints before testing strict order", {
  f <- with_test_bindings(.as_factor, "is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(ordered_values))) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  })
  x <- rep_len(1:3, 3073L)
  expect_identical(f(x), factor(x))
})

test_that("Exclude compact integer bins for fractional lower or upper limits", {
  f <- with_test_bindings(.as_factor, "trunc" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant trunc call")
    base::`trunc`(x, ...)
  })
  x <- rep_len(c(2.5, 1, 3.5), 4096L)
  expect_identical(f(x), factor(x))
})

test_that("Avoid whole-vector truncation for fractional interior observations", {
  f <- with_test_bindings(.as_factor, "trunc" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("redundant trunc call")
    base::`trunc`(x, ...)
  })
  x <- rep_len(c(1, 3, 2, 1.5), 4096L)
  expect_identical(f(x), factor(x))
})

test_that("Skip duplicate label hashing for a single distinct numeric value", {
  f <- with_test_bindings(.as_factor, "anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(labels))) stop("redundant anyDuplicated call")
    base::`anyDuplicated`(x, ...)
  })
  x <- c(2, 2, NA_real_)
  expect_identical(f(x), factor(x))
})

test_that("Skip strict date order scans when endpoint instants coincide", {
  f <- with_test_bindings(.as_factor, "is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(ordered)) && isTRUE(list(...)[["strictly"]])) stop("redundant is.unsorted call")
    base::`is.unsorted`(x, ...)
  })
  x <- as.Date("2024-01-01") + rep_len(c(0, 1, 0), 3000L)
  expect_identical(f(x), factor(x))
})

test_that("Apply distinct factor labels and clean metadata in one attribute update", {
  x <- ordered(c("b", NA, "a"), levels = c("a", "b"))
  attr(x, "scores") <- c(4, 8)
  names(x) <- letters[1:3]
  out <- fct_cat(x, new_labels = c("low", "high"))
  expect_identical(out, ordered(c(a = "high", b = NA, c = "low"), levels = c("low", "high")))
  expect_identical(attr(x, "scores"), c(4, 8))
})

test_that("Batch bounds checks for medium sized numeric recode groups", {
  x <- factor(c(1:16, NA), levels = 1:16)
  g <- split(as.double(1:16), rep(letters[1:8], each = 2L))
  expect_identical(fct_cat(x, groups = g), factor(c(rep(letters[1:8], each = 2L), NA)))
})

test_that("Validate a lone factor selector without a list traversal", {
  x <- factor(c("b", "a", NA))
  expect_identical(fct_cat(x, "b"), stats::relevel(x, "b"))
  expect_error(fct_cat(x, matrix(1)), "dimensions")
})

test_that("Normalize named numeric reorder vectors without allocating an index list", {
  x <- factor(c("a", "b", NA, "c"))
  expect_identical(fct_cat(x, c(first = 3L, next_one = 1L)), stats::relevel(x, "c"))
})

test_that("Validate positional reorder arguments as a batch for medium lists", {
  x <- ordered(c(1:16, NA))
  out <- do.call(fct_cat, c(list(x), as.list(16:1)))
  expect_identical(out, ordered(c(1:16, NA), levels = 16:1))
})

test_that("Skip a level lookup for an empty character reorder", {
  x <- ordered(c("z", "x", NA), levels = c("y", "z", "x"))
  attr(x, "tag") <- "source"
  expect_identical(fct_cat(x, character()), x)
})

test_that("Reuse a complete prefix of requested levels before matching short orders", {
  x <- ordered(c("a", "b", NA, "c"))
  expect_identical(fct_cat(x, c("a", "b")), x)
  expect_identical(fct_cat(x, c("a", "b", "c")), x)
})

test_that("Avoid duplicate hashing for two distinct replacement labels", {
  x <- ordered(c("a", NA, "b"))
  expect_identical(fct_cat(x, new_labels = c("N", "Y")), ordered(c("N", NA, "Y")))
})

test_that("Identify both observed binary groups from the ends of short factors", {
  x <- ordered(c("B", NA, "A", "C"))
  out <- fct_cat(x, ref_idx = "B")
  expect_identical(out, ordered(c("B", NA, "Oth", "Oth"), levels = c("B", "Oth")))
})

test_that("Resolve one numeric recode directly against the level count", {
  x <- ordered(c("a", "b", NA, "c"))
  expect_identical(fct_cat(x, both = c(1, 3)), ordered(c("both", "b", NA, "both"), levels = c("both", "b")))
  expect_error(fct_cat(x, bad = 1.5), "integer")
})

test_that("Resolve single character recodes without a literal flag vector", {
  x <- factor(c("a", "b", NA, "c"))
  expect_identical(fct_cat(x, one = c("a", "b")), factor(c("one", "one", NA, "c"), levels = c("one", "c")))
})

test_that("Check large numeric dot recodes together while retaining per-group errors", {
  x <- factor(c(1:20, NA))
  g <- split(1:20, rep(letters[1:10], each = 2))
  out <- do.call(fct_cat, c(list(x), g))
  expect_identical(out, factor(c(rep(letters[1:10], each = 2), NA)))
})

test_that("Reuse compact group names in partial recodes with wide groups", {
  x <- factor(c(1:100, NA))
  g <- list(odd = seq(1L, 97L, 2L), empty = integer(), even = seq(2L, 98L, 2L))
  out <- fct_cat(x, groups = g)
  expect_identical(levels(out), c("odd", "even", "99", "100"))
  expect_identical(as.integer(out), c(rep(1:2, 49), 3:4, NA_integer_))
})

test_that("Reuse complete sparse target order without filtering labels twice", {
  x <- factor(c(2, NA, 4), levels = 1:1000)
  expect_identical(fct_cat(x, a = 2L, b = 4L), factor(c("a", NA, "b")))
})

test_that("Use contiguous sparse recode positions directly for small samples", {
  x <- factor(c(4, NA, 3, 5, 4), levels = 1:80)
  expect_identical(fct_cat(x, a = 3:4), factor(c("a", NA, "a", "5", "a"), levels = c("a", "5")))
})

test_that("Index contiguous sparse reorders without matching every short row", {
  x <- ordered(c(8, 9, NA, 7), levels = 1:20)
  expect_identical(fct_cat(x, 9L), ordered(c(8, 9, NA, 7), levels = c(9, (1:20)[-9])))
})

test_that("Format repeated unordered dates and times once per distinct instant", {
  ids <- rep(c(7, 1, 9, 0), 300L)
  for (start in list(as.Date("2024-02-22"), as.POSIXct("2020-01-01", tz = "UTC"))) {
    x <- start + ids
    names(x) <- paste0("row", seq_along(x))
    expect_identical(fct_cat(x), factor(x))
  }
})

test_that("Keep incomplete repeated dates on the distinct instant path", {
  x <- as.Date("2024-02-01") + rep(c(3, NA, 4, 6), 300L)
  expect_identical(fct_cat(x), factor(x))
  expect_identical(fct_cat(x[rep(2L, 1200L)]), factor(x[rep(2L, 1200L)]))
})

test_that("Reuse complete logical endpoints for short mixed factors", {
  x <- c(last = TRUE, unknown = NA, first = FALSE)
  expect_identical(fct_cat(x), factor(x))
})

test_that("Reuse checked integer codes for double categories with a compact range", {
  x <- rep(c(1, 4, 2, NA_real_), 700L)
  expect_identical(fct_cat(x), factor(x))
  x[1100] <- 2.5
  expect_identical(fct_cat(x), factor(x))
})

test_that("Reuse a sorted dictionary of recurring integer keys without a missingness pass", {
  x <- rep(c(-5000L, 300L, 6000L), 400L)
  expect_identical(fct_cat(x), factor(x))
  x[2L] <- NA_integer_
  expect_identical(fct_cat(x), factor(x))
})

test_that("Normalize named scalar positions on the integer fast path", {
  x <- factor(c("b", NA, "c", "a"))
  expect_identical(fct_cat(x, c(front = 2L)), stats::relevel(x, "b"))
})

test_that("Use a fixed reverse lookup for a second-level binary reference", {
  x <- ordered(c("b", NA, "a", "a"))
  expect_identical(fct_cat(x, ref_idx = 2L), ordered(c("b", NA, "Oth", "Oth"), levels = c("b", "Oth")))
})

test_that("Preserve NaN time labels when compacting repeated dates", {
  for (origin in list(as.Date("2024-02-22"), as.POSIXct("2024-02-22", tz = "UTC"))) {
    x <- origin + rep(c(0, NaN, NA, 2), 300L)
    expect_identical(fct_cat(x), factor(x))
  }
})

test_that("Read a complete initial group dictionary without hashing repeated numbers", {
  x <- rep(c(2.5, -1.5, 4.75, 3.5), 1024)
  expect_identical(.as_factor(x), factor(x))
})

test_that("Reverse two numeric group positions without calling order", {
  x <- rep(c(12.5, .25), 2400)
  expect_identical(.as_factor(x), factor(x))
})

test_that("Skip duplicate hashing for distinct pairs of numeric factor labels", {
  x <- c(9.25, 6.5, NA_real_)
  expect_identical(.as_factor(x), factor(x))
})

test_that("Exclude wide endpoint spans before scanning numeric factor ranges", {
  x <- rep(c(-4000L, 1200L), 800)
  expect_identical(.as_factor(x), factor(x))
})

test_that("Reject fractional first observations before computing integer factor bounds", {
  x <- rep(c(1.25, 2, 1, 3), 512)
  expect_identical(.as_factor(x), factor(x))
})

test_that("Avoid allocating integer codes when the final observation is fractional", {
  x <- c(rep(as.double(1:3), 399), 1, 4, 2.5)
  expect_identical(.as_factor(x), factor(x))
})

test_that("Recognize complete two-code integer factors without a frequency table", {
  x <- rep(c(0L, NA_integer_, 1L), 600)
  expect_identical(.as_factor(x), factor(x))
})

test_that("Reuse run endpoints when reading grouped floating point values", {
  x <- rep(c(-2.25, 0, 1.75), each = 700)
  expect_identical(.as_factor(x), factor(x))
})

test_that("Omit the ascending character probe for equal endpoints", {
  x <- c(rep(letters[1:5], 300L), "a")
  expect_identical(.as_factor(x), factor(x))
})

test_that("Avoid a full reverse probe for a missing final text value", {
  x <- c(rep(c("B", "A"), each = 600), NA_character_)
  expect_identical(.as_factor(x), factor(x))
})

test_that("Reuse unnamed text run labels directly", {
  x <- rep(c("abc", "def"), each = 900)
  expect_identical(.as_factor(x), factor(x))
})

test_that("Check middle logical values before scanning homogeneous factor endpoints", {
  x <- replace(rep(FALSE, 2000), 1000, TRUE)
  expect_identical(.as_factor(x), factor(x))
})

test_that("Use a single scalar for complete constant date factors", {
  x <- rep(as.Date("2020-02-29"), 2000L)
  expect_identical(.as_factor(x), factor(x))
})

test_that("Sort plain date keys directly before formatting repeated timestamps", {
  x <- rep(as.Date("2021-04-01") + c(3, 0, 2, NA), 400)
  expect_identical(.as_factor(x), factor(x))
})

test_that("Check date endpoints before testing whether grouped dates are ordered", {
  x <- as.Date("2020-10-01") + c(NA, rep(1:5, 240))
  expect_identical(.as_factor(x), factor(x))
})

test_that("Read single reference labels without constructing a collapsed string", {
  x <- factor(c("b", NA, "a"))
  expect_identical(fct_cat(x, ref_idx = "b"), factor(c("b", NA, "Oth"), levels = c("b", "Oth")))
})

test_that("Avoid deduplicating references for an existing single Oth level", {
  x <- factor(c("Oth", NA))
  expect_identical(.do_binary(x, 1L), x)
})

test_that("Check two validated reference positions directly", {
  x <- factor(c("a", "b", "c"))
  expect_identical(levels(fct_cat(x, ref_idx = c(2L, 1L))), c("b_a", "Oth"))
})

test_that("Avoid a full reference hash for descending factor selections", {
  x <- factor(1:300)
  y <- fct_cat(x, ref_idx = 200:1)
  expect_identical(as.integer(y), rep(1:2, c(200, 100)))
})

test_that("Avoid allocating a reference complement for small fully collapsed factors", {
  x <- ordered(c("a", "b", NA))
  expect_identical(fct_cat(x, ref_idx = 1:2), ordered(c("a_b", "a_b", NA)))
})

test_that("Skip the missing scan when a full reference starts with a gap", {
  x <- factor(c(NA, rep(1:3, 500)))
  y <- fct_cat(x, ref_idx = 1:3)
  expect_identical(is.na(y), is.na(x))
})

test_that("Reuse an existing binary factor when both labels and codes are unchanged", {
  x <- ordered(rep(c("Ref", "Oth"), 512), levels = c("Ref", "Oth"))
  attr(x, "scores") <- 1:2
  expect_identical(fct_cat(x, ref_idx = 1L), x)
})

test_that("Avoid tabulating binary outcomes when the first two differ", {
  x <- factor(c(1, 2, 1, 1, 1, 1))
  expect_identical(as.integer(.do_binary(x, 1L)), c(1L, 2L, 1L, 1L, 1L, 1L))
})

test_that("Use the final two binary codes to bypass a scan after leading gaps", {
  x <- factor(c(NA, 1, 1, 2, 1))
  expect_identical(levels(fct_cat(x, ref_idx = 1L)), c("1", "Oth"))
})

test_that("Reuse confirmed binary labels without materializing their presence mask", {
  x <- factor(1:4)
  expect_identical(.do_binary(x, 2:3), factor(c("Oth", "2_3", "2_3", "Oth"), levels = c("2_3", "Oth")))
})

test_that("Avoid selecting a score dictionary for the unchanged binary code order", {
  x <- factor(c(NA, "Oth", "Ref", NA), levels = c("Ref", "Oth"))
  attr(x, "scores") <- 1:2
  expect_identical(fct_cat(x, ref_idx = 1L), x)
})

test_that("Use a direct one-element code when reordering a single sparse observation", {
  x <- factor("b", levels = letters)
  y <- .relevel_factor(x, rev(letters))
  expect_identical(as.integer(y), 25L)
})

test_that("Use validated scalar recode lengths instead of rescanning the input list", {
  x <- factor(c("b", "c", "a", NA))
  expect_identical(fct_cat(x, first = 1:2), factor(c("first", "c", "first", NA), levels = c("first", "c")))
})

test_that("Use direct comparison for a pair of recode positions", {
  x <- ordered(1:4)
  expect_identical(levels(fct_cat(x, first = 2L, last = 4L)), c("first", "last", "1", "3"))
})

test_that("Detect contiguous small recodes without allocating a destination copy", {
  x <- factor(1:4)
  expect_identical(fct_cat(x, a = 1:2, b = 3:4), factor(c("a", "a", "b", "b")))
})

test_that("Construct ungrouped factor levels directly from a known prefix", {
  x <- factor(1:1000)
  y <- fct_cat(x, lower = 1:500)
  expect_identical(levels(y), c("lower", as.character(501:1000)))
})

test_that("Skip a second missing scan when recoding all levels after an initial gap", {
  x <- ordered(c(NA, rep(1:3, 450)))
  expect_identical(is.na(fct_cat(x, all = 1:3)), is.na(x))
})

test_that("Reuse the full recode order comparison across the observed-level checks", {
  x <- factor(1:4)
  expect_identical(as.integer(fct_cat(x, other = 3:4)), c(2L, 3L, 1L, 1L))
})

test_that("Bypass the used-level mask for unmerged recodes with unused levels", {
  x <- factor(c(1, 3, 3, 1), levels = 1:4)
  expect_identical(fct_cat(x, first = 1L), factor(c("first", "3", "3", "first"), levels = c("first", "3")))
})

test_that("Return sparse recode positions directly for one input row", {
  x <- factor("z", levels = letters)
  expect_identical(fct_cat(x, last = "z"), factor("last"))
})

test_that("Resolve a single sparse target without filtering a large unused label set", {
  x <- factor(c(500, NA, 500), levels = 1:1000)
  y <- fct_cat(x, x1 = 1L, x2 = 500L)
  expect_identical(y, factor(c("x2", NA, "x2")))
})

test_that("Skip duplicate detection for an unchanged one-level character prefix", {
  x <- factor(letters)
  expect_identical(fct_cat(x, "a"), x)
})

test_that("Avoid materializing an index sequence for a scalar reorder", {
  x <- factor(c("a", "b", NA))
  expect_identical(fct_cat(x, 1L), x)
})

test_that("Check a requested numeric level pair without hashing it", {
  x <- factor(c("a", "b", "c"))
  expect_identical(levels(fct_cat(x, 3:2)), c("c", "b", "a"))
})
