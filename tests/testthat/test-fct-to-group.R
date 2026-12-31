test_that("single-index group labels preserve supplied names and exact indices", {
  x <- factor(rep(letters, each = 3L), levels = letters)
  ids <- c(26L, 2L, 10L, 1L)
  groups <- setNames(as.list(ids), c("", "keep this", NA_character_, ""))
  names <- c("grp_26", "keep this", "grp_10", "grp_1")
  expect_identical(fct_to_group(x, groups, name_prefix = "grp_", name_sep = "+"),
                   fct_to_group(x, setNames(as.list(ids), names)))
  expect_identical(levels(fct_to_group(x, as.list(ids)))[seq_along(ids)],
                   paste0("g", ids))
})

test_that("many plain singleton groups validate their bounds as one vector", {
  x <- factor(rep(1:2000, each = 2L))
  groups <- rep(list(1L), 1200L)
  groups <- setNames(as.list(seq_along(groups)), paste0("tag", seq_along(groups)))
  expected <- fct_cat(x, groups = groups)
  f <- fct_to_group
  validate <- .check_integer_index
  calls <- 0L
  environment(f) <- list2env(list(.check_integer_index = function(...) {
    calls <<- calls + 1L
    validate(...)
  }), parent = environment(f))
  expect_identical(f(x, groups), expected)
  expect_identical(calls, 1L)
  groups[[300L]] <- 90000L
  expect_error(f(x, groups), "g_lis.*between")
})

test_that("Check large lists of plain double indices in one pass", {
  regroup <- fct_to_group
  checked <- integer()
  original <- getFromNamespace(".check_integer_index", "UtilsR")
  environment(regroup) <- list2env(list(.check_integer_index = function(x, ...) {
    checked <<- c(checked, length(x))
    original(x, ...)
  }), parent = environment(regroup))
  indices <- as.list(as.double(seq_len(1024L)))
  indices[[2L]] <- 2L
  x <- factor(c("v0001", "v1024", NA), levels = sprintf("v%04d", seq_len(1024L)))
  expect_identical(as.character(regroup(x, indices)), c("g1", "g1024", NA))
  expect_identical(checked, 1024L)
  indices[[91L]] <- 91.5
  expect_error(regroup(x, indices), "finite integer")
})

test_that("Name regrouping lists with singleton and empty items together", {
  x <- factor(c("b", "a", "c", NA), levels = c("a", "b", "c"))
  groups <- list(2L, integer(), 1L)
  f <- with_test_bindings(fct_to_group, paste = function(...) {
    stop("formatted singleton and empty recode labels separately")
  })
  expect_identical(f(x, groups, name_prefix = "G"), fct_to_group(x, groups, name_prefix = "G"))
  expect_identical(as.character(f(x, groups, name_prefix = "G")), c("G2", "G1", "c", NA))
})

test_that("Mixed regrouping names batch singleton suffixes", {
  x <- factor(sprintf("v%04d", seq_len(2049L)))
  groups <- as.list(seq_len(2048L))
  groups[[2L]] <- c(2L, 2049L)
  groups[[3L]] <- integer()
  f <- with_test_bindings(fct_to_group, paste = function(..., collapse = NULL) {
    if (identical(collapse, "/") && length(list(...)[[1L]]) <= 1L)
      stop("collapsed a singleton or empty regrouping name")
    base::paste(..., collapse = collapse)
  })
  got <- f(x, groups)
  expect_identical(as.character(got)[c(1L, 2L, 3L, 2049L)], c("g1", "g2/2049", "v0003", "g2/2049"))
})

test_that("Unnamed scalar group captions use their entire validated index vector", {
  n <- 1200L
  d <- factor(seq_len(n))
  indices <- as.list(seq_len(n))
  f <- with_test_bindings(fct_to_group, paste0 = function(...) {
    expr <- as.list(substitute(list(...)))[-1L]
    if (identical(expr, list(quote(name_prefix), quote(singleton_indices[unnamed]))))
      stop("gathered a complete factor group index")
    base::paste0(...)
  })
  expect_identical(f(d, indices), fct_to_group(d, indices))
  expect_identical(levels(f(d, indices)), paste0("g", seq_len(n)))
})

test_that("Large named grouping lists keep the size and order of each group", {
  n <- 1100L
  dictionary <- sprintf("l%04d", seq_len(n * 2L))
  x <- ordered(dictionary, levels = dictionary)
  g <- stats::setNames(lapply(seq_len(n), function(i) c(2 * i, 2 * i - 1)),
                       sprintf("stratum-%04d", seq_len(n)))
  f <- with_test_bindings(fct_to_group, .check_integer_index = function(x, arg_name, n_levels) {
    if (length(x) == 2L) stop("validated each named grouping block separately")
    .check_integer_index(x, arg_name, n_levels)
  })
  result <- f(x, g)
  expect_identical(as.integer(result), rep(seq_len(n), each = 2L))
  expect_identical(levels(result), names(g))
  expect_identical(result, fct_to_group(x, g))
  invalid <- g
  invalid[[2L]] <- c(0, 2)
  invalid[[3L]] <- c(2, -3)
  problem <- tryCatch(fct_to_group(x, invalid), error = conditionMessage)
  expect_match(problem, "must be between 1")
  expect_match(problem, "got:.*0")
  expect_false(grepl("-3", problem, fixed = TRUE))
})

test_that("Many mixed-size factor groups keep anonymous names after bulk validation", {
  sizes <- rep(c(1L, 2L, 3L), 374L)
  ends <- cumsum(sizes)
  groups <- Map(seq.int, ends - sizes + 1L, ends)
  groups <- lapply(groups, as.double)
  names(groups) <- rep(c("", "given", NA_character_), length.out = length(groups))
  x <- ordered(sprintf("l%05d", seq_len(sum(sizes))))
  f <- with_test_bindings(fct_to_group, .check_integer_index = function(x, ...) {
    if (length(x) <= 3L) stop("validated each mixed factor grouping block")
    .check_integer_index(x, ...)
  })
  expect_identical(f(x, groups, name_sep = ":"), fct_to_group(x, groups, name_sep = ":"))
  expect_identical(head(levels(f(x, groups, name_sep = ":")), 3L), c("g1", "given", "g4:5:6"))
})

test_that("Long paired factor groups use one grouped suffix pass", {
  groups <- lapply(seq_len(1100L), function(i) c(2L * i - 1L, 2L * i))
  x <- factor(seq_len(2200L))
  names(groups) <- rep("", length(groups))
  names(groups)[c(2L, 17L)] <- c("pair2", "pair17")
  f <- with_test_bindings(fct_to_group, vapply = function(X, FUN, FUN.VALUE, ...) {
    if (identical(substitute(X), quote(selected[multiple]))) stop("pasted each factor pair separately")
    base::vapply(X, FUN, FUN.VALUE, ...)
  })
  expect_identical(f(x, groups, name_prefix = "pair_", name_sep = "+"),
                   fct_to_group(x, groups, name_prefix = "pair_", name_sep = "+"))
})

test_that("Batch factor groups reuse the group length calculation", {
  n <- 1250L
  x <- factor(seq_len(n))
  groups <- as.list(seq_len(n))
  f <- fct_to_group
  seen <- 0L
  environment(f) <- list2env(list(lengths = function(x, ...) {
    if (identical(substitute(x), quote(g_lis))) seen <<- seen + 1L
    base::lengths(x, ...)
  }), parent = environment(f))
  expect_identical(f(x, groups), fct_to_group(x, groups))
  expect_identical(seen, 1L)
})

test_that("Uniform factor triples reuse their flattened naming indices", {
  n <- 1100L
  x <- factor(rep(seq_len(3L * n), 2L), levels = seq_len(3L * n))
  groups <- lapply(seq_len(n), function(i) seq.int(3L * i - 2L, 3L * i))
  names(groups) <- rep(c("", NA, "custom"), length.out = n)
  keep <- which(names(groups) == "custom")
  names(groups)[keep] <- paste0("custom", keep)
  expected <- fct_to_group(x, groups, name_prefix = "set_", name_sep = ":")
  draw <- with_test_bindings(fct_to_group, vapply = function(x, fun, ...) {
    if (is.list(x) && identical(fun, paste)) stop("named each uniform factor group separately")
    base::vapply(x, fun, ...)
  })
  expect_identical(draw(x, groups, name_prefix = "set_", name_sep = ":"), expected)
})

test_that("Mixed-size anonymous factor groups name the already validated integer positions", {
  sizes <- rep(c(1L, 0L, 2L), 370L)
  end <- cumsum(sizes)
  groups <- Map(function(n, last) if (n) as.double(seq.int(last - n + 1L, last)) else numeric(),
                sizes, end)
  x <- factor(seq_len(sum(sizes)))
  want <- fct_to_group(x, groups)
  f <- with_test_bindings(fct_to_group, lapply = function(X, FUN, ...) {
    if (identical(substitute(X), quote(selected)) && identical(FUN, base::as.integer))
      stop("reconverted the already validated factor group indices")
    base::lapply(X, FUN, ...)
  })
  expect_identical(f(x, groups), want)
})

test_that("Mixed singleton and pair labels are formed from their group boundaries", {
  sizes <- rep.int(c(0L, 1L, 2L), 400L)
  ends <- cumsum(sizes)
  groups <- Map(function(n, end) {
    if (n) seq.int(end - n + 1L, end) else integer()
  }, sizes, ends)
  names(groups) <- rep.int("", length(groups))
  names(groups)[c(3L, 5L)] <- c(NA_character_, "given")
  x <- ordered(seq_len(max(ends)), levels = seq_len(max(ends)))
  expected <- fct_to_group(x, groups, name_sep = "+")
  regroup <- with_test_bindings(fct_to_group, vapply = function(x, fun, ...) {
    if (identical(fun, base::paste)) stop("formed each pair label separately")
    base::vapply(x, fun, ...)
  })
  actual <- regroup(x, groups, name_sep = "+")
  expect_identical(actual, expected)
  expect_identical(head(levels(actual), 4L), c("g1", "g2+3", "given", "g5+6"))
})

test_that("Large empty recoding groups receive their usual names directly", {
  groups <- rep(list(integer()), 1250L)
  names(groups) <- c("explicit", rep("", 1248L), NA_character_)
  f <- with_test_bindings(fct_to_group, lapply = function(X, FUN, ...) {
    if (identical(substitute(X), quote(unnamed))) stop("rebuilt an empty recoding vector for each group")
    base::lapply(X, FUN, ...)
  })
  x <- factor(c("a", "b", NA), levels = c("b", "a", "unused"))
  expect_identical(f(x, groups, name_prefix = "empty"), fct_to_group(x, groups, name_prefix = "empty"))
})

test_that("Long unnamed factor groups reuse their validated sizes", {
  x <- factor(c(1L, 2L, 30L), levels = seq_len(3300L))
  groups <- split(seq_len(3300L), rep(seq_len(1100L), each = 3L))
  groups[[1100L]] <- c(groups[[1100L]], 3301L)
  levels(x) <- c(levels(x))
  x <- factor(as.character(x), levels = as.character(seq_len(3301L)))
  groups <- unname(groups)
  f <- with_test_bindings(fct_to_group, lengths = function(x, ...) {
    if (identical(substitute(x), quote(selected))) stop("performed redundant work")
    base::lengths(x, ...)
  })
  expect_identical(f(x, groups), fct_to_group(x, groups))
})

test_that("Wide factor subgroup recodes reuse the validated group lengths", {
  g <- lapply(seq_len(1200L), function(i) c(2L * i - 1L, 2L * i))
  x <- ordered(sprintf("code-%05d", seq_len(2400L)))
  names(g)[c(1L, 600L)] <- c("first", "middle")
  recode <- with_test_bindings(.recode_factor, lengths = function(x, ...) {
    if (identical(substitute(x), quote(newlevels)) && length(x) == 1200L)
      stop("performed redundant work")
    base::lengths(x, ...)
  })
  f <- fct_to_group
  environment(f) <- list2env(list(.recode_factor = recode), parent = environment(f))
  expect_identical(f(x, g), fct_to_group(x, g))
})

test_that("Reuse mixed group widths when all captions are generated", {
  f <- with_test_bindings(fct_to_group, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(sizes)) && identical(substitute(i), quote(unnamed))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  g <- rep(list(1L, 2:3, integer()), 360L)
  start <- cumsum(lengths(g)) - lengths(g)
  g <- Map(function(x, i) if (length(x)) seq_along(x) + i else x, g, start)
  x <- factor(seq_len(sum(lengths(g))))
  expect_identical(f(x, g), fct_to_group(x, g))
})

test_that("Build unnamed pair captions from integer group boundaries", {
  f <- with_test_bindings(fct_to_group, "as.double" = function(x, ...) {
    if (identical(substitute(x), quote(unnamed))) stop("performed redundant work")
    base::"as.double"(x, ...)
  })
  x <- factor(1:2400)
  g <- split(1:2400, rep(1:1200, each = 2L))
  g <- unname(g)
  expect_identical(f(x, g), fct_to_group(x, g))
})

test_that("Skip rewriting names on fully specified grouping lists", {
  f <- with_test_bindings(fct_to_group, "names<-" = function(x, value) {
    if (is.list(x)) stop("performed redundant work")
    base::"names<-"(x, value)
  })
  x <- factor(1:1200)
  g <- setNames(as.list(1:1200), paste0("L", 1:1200))
  expect_identical(levels(f(x, g)), names(g))
})

test_that("Classify mixed grouping widths from the original range scan", {
  f <- with_test_bindings(fct_to_group, "max" = function(x, ...) {
    if (identical(substitute(x), quote(sizes)) && !is.null(parent.frame()$group_indices)) stop("performed redundant work")
    base::"max"(x, ...)
  })
  x <- factor(1:1200)
  g <- Map(function(i) if (i %% 2L) c(i, i + 1L) else integer(), 1:1200)
  expect_identical(f(x, g), fct_to_group(x, g))
})

test_that("Build empty and paired group captions without a singleton slice", {
  f <- with_test_bindings(fct_to_group, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(ends)) && identical(substitute(i), quote(single))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- factor(1:1200)
  g <- Map(function(i) if (i %% 2L) c(i, i + 1L) else integer(), 1:1200)
  expect_identical(f(x, g), fct_to_group(x, g))
})

test_that("Reuse the entire checked grouping list for unnamed recodes", {
  f <- with_test_bindings(fct_to_group, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(g_lis)) && identical(substitute(i), quote(unnamed))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- factor(letters)
  expect_identical(f(x, list(4L, 1:3, 6:7)), fct_to_group(x, list(4L, 1:3, 6:7)))
})

test_that("Generate short singleton captions from the complete index list", {
  f <- with_test_bindings(fct_to_group, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(selected)) && identical(substitute(i), quote(single))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- ordered(letters)
  g <- setNames(as.list(c(4L, 1L, 9L)), c("", "given", NA_character_))
  expect_identical(levels(f(x, g))[1:3], c("g4", "given", "g9"))
})

test_that("Use each supplied group directly for multi-index captions", {
  f <- with_test_bindings(fct_to_group, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(selected)) && identical(substitute(i), quote(multiple))) stop("performed redundant work")
    base::"["(x, i, ...)
  })
  x <- factor(letters)
  g <- list(c(4L, 7L), 1:3, 8:12)
  expect_identical(levels(f(x, g, name_sep = "+"))[1:3], c("g4+7", "g1+2+3", "g8+9+10+11+12"))
})

test_that("Assign empty group captions together for anonymous lists", {
  f <- with_test_bindings(fct_to_group, "[<-" = function(x, i, ..., value) {
    if (is.null(x)) stop("performed redundant work")
    base::"[<-"(x, i, ..., value = value)
  })
  x <- factor(1:2500)
  g <- rep(list(integer()), 1200L)
  expect_identical(f(x, g), fct_to_group(x, g))
})

test_that("Use the full singleton index vector for blank group names", {
  f <- with_test_bindings(fct_to_group, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(group_indices)) && !missing(i) && identical(substitute(i), quote(unnamed))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  x <- factor(1:1200)
  g <- setNames(as.list(1:1200), rep(c("", NA_character_), 600L))
  expect_identical(levels(f(x, g)), paste0("g", 1:1200))
})

test_that("Construct anonymous mixed group names in one pass", {
  f <- with_test_bindings(fct_to_group, "[<-" = function(x, i, ..., value) {
    if (is.null(x)) stop("performed redundant work")
    base::"[<-"(x, i, ..., value = value)
  })
  x <- factor(1:2500)
  g <- lapply(1:1200, function(i) if (i %% 2L) c(2L * i - 1L, 2L * i) else i * 2L)
  expect_identical(f(x, g), fct_to_group(x, g))
})

test_that("Reuse the complete mixed group endpoint vector for singleton captions", {
  f <- with_test_bindings(fct_to_group, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(ends)) && !missing(i) && identical(substitute(i), quote(single))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  x <- factor(1:1200)
  g <- as.list(1:1198)
  g[["joined"]] <- 1199:1200
  expect_identical(levels(f(x, g)), c(paste0("g", 1:1198), "joined"))
})

test_that("Derive all requested pair captions directly from their boundaries", {
  f <- with_test_bindings(fct_to_group, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(ends)) && !missing(i) && identical(substitute(i), quote(pair))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  x <- factor(1:2401)
  g <- lapply(1:1200, function(i) 2L * i - 1:0)
  g[["last"]] <- 2401L
  expect_identical(f(x, g), fct_to_group(x, g))
})

test_that("Build anonymous variable width factor captions without replacement", {
  f <- with_test_bindings(fct_to_group, "[<-" = function(x, i, ..., value) {
    if (is.null(x)) stop("performed redundant work")
    base::"[<-"(x, i, ..., value = value)
  })
  x <- factor(letters)
  g <- list(c(7L, 1L), 3:5)
  expect_identical(levels(f(x, g))[1:2], c("g7/1", "g3/4/5"))
})

test_that("Skip singleton selection for wholly multi-index group names", {
  f <- with_test_bindings(fct_to_group, "which" = function(x, ...) {
    if (identical(substitute(x), quote(selected_sizes > 1L))) stop("performed redundant work")
    base::"which"(x, ...)
  })
  x <- factor(letters)
  g <- list(c(7L, 1L), 3:5)
  expect_identical(levels(f(x, g))[1:2], c("g7/1", "g3/4/5"))
})

test_that("Detect unequal grouping widths from their endpoints before reducing sizes", {
  f <- with_test_bindings(fct_to_group, "min" = function(x, ...) {
    if (identical(substitute(x), quote(sizes))) stop("redundant min call")
    base::`min`(x, ...)
  })
  x <- factor(seq_len(2048L))
  groups <- c(as.list(1:1023), list(1024:1025))
  expect_identical(f(x, groups), fct_to_group(x, groups))
})

test_that("Read group sizes without copying names into the width vector", {
  f <- with_test_bindings(fct_to_group, "lengths" = function(x, ...) {
    if (identical(substitute(x), quote(g_lis)) && is.null(list(...)[["use.names"]])) stop("redundant lengths call")
    base::`lengths`(x, ...)
  })
  x <- factor(seq_len(2048L))
  groups <- stats::setNames(as.list(1:1024), paste0("C", 1:1024))
  expect_identical(f(x, groups), fct_to_group(x, groups))
})

test_that("Build a single caption for wholly empty named gaps", {
  f <- with_test_bindings(fct_to_group, "rep.int" = function(x, ...) {
    if (identical(substitute(x), quote(paste0(name_prefix, "")))) stop("redundant rep.int call")
    base::`rep.int`(x, ...)
  })
  x <- factor(seq_len(2048L))
  groups <- stats::setNames(rep(list(integer()), 1024L), rep(c("A", ""), 512L))
  expect_identical(f(x, groups), fct_to_group(x, groups))
})

test_that("Build mixed singleton captions without a discarded placeholder vector", {
  f <- with_test_bindings(fct_to_group, "character" = function(x, ...) {
    if (identical(substitute(x), quote(length(unnamed)))) stop("redundant character call")
    base::`character`(x, ...)
  })
  x <- factor(seq_len(2048L))
  groups <- stats::setNames(c(as.list(1:1023), list(1024:1025)), c(rep("", 1023L), "pair"))
  expect_identical(f(x, groups), fct_to_group(x, groups))
})

test_that("Skip pair positions when unnamed mixed groups are all singletons", {
  f <- with_test_bindings(fct_to_group, "which" = function(x, ...) {
    if (identical(substitute(x), quote(widths == 2L))) stop("redundant which call")
    base::`which`(x, ...)
  })
  x <- factor(seq_len(2048L))
  groups <- stats::setNames(c(as.list(1:1023), list(1024:1025)), c(rep("", 1023L), "pair"))
  expect_identical(f(x, groups), fct_to_group(x, groups))
})

test_that("Compute consecutive paired group offsets as an integer sequence", {
  f <- with_test_bindings(fct_to_group, "-" = function(x, ...) {
    if (identical(substitute(x), quote(unnamed))) stop("redundant - call")
    base::`-`(x, ...)
  })
  x <- factor(seq_len(2048L))
  groups <- split(1:2048, rep(1:1024, each = 2L)) |> unname()
  expect_identical(f(x, groups), fct_to_group(x, groups))
})

test_that("Build singleton captions without a second character conversion", {
  f <- with_test_bindings(fct_to_group, "as.character" = function(x, ...) {
    if (identical(substitute(x), quote(unlist(selected, use.names = FALSE)))) stop("redundant as.character call")
    base::`as.character`(x, ...)
  })
  x <- factor(seq_len(5L))
  groups <- list(1L, 2L, 3L)
  expect_identical(f(x, groups), fct_to_group(x, groups))
})

test_that("Use known short group widths to exclude all multi-index captions", {
  f <- with_test_bindings(fct_to_group, "min" = function(x, ...) {
    if (identical(substitute(x), quote(selected_sizes))) stop("redundant min call")
    base::`min`(x, ...)
  })
  x <- factor(seq_len(6L))
  groups <- list(1L, 2:3, 4L)
  expect_identical(f(x, groups), fct_to_group(x, groups))
})

test_that("Use one collapse for an individual multi-index caption", {
  f <- with_test_bindings(fct_to_group, "vapply" = function(x, ...) {
    if (identical(substitute(x), quote(selected))) stop("redundant vapply call")
    base::`vapply`(x, ...)
  })
  x <- factor(seq_len(5L))
  groups <- list(c(1L, 3L, 4L))
  expect_identical(f(x, groups), fct_to_group(x, groups))
})

test_that("Batch medium length factor group lists without changing index diagnostics", {
  x <- ordered(c(1:16, NA))
  g <- as.list(as.double(1:16))
  out <- fct_to_group(x, g)
  expect_identical(out, ordered(c(paste0("g", 1:16), NA), levels = paste0("g", 1:16)))
})

test_that("Reuse original integer groups when building variable width captions", {
  x <- factor(c(1:36, NA))
  g <- split(1:36, rep(1:8, times = 1:8))
  out <- fct_to_group(x, unname(g))
  expect_identical(levels(out), paste0("g", vapply(g, paste, "", collapse = "/")))
  expect_identical(as.integer(out), c(rep(1:8, times = 1:8), NA_integer_))
})

test_that("Build uniform factor pairs without a temporary list of columns", {
  x <- factor(1:20)
  g <- unname(split(1:20, rep(1:10, each = 2)))
  expect_identical(levels(fct_to_group(x, g, "p", "-")), paste0("p", 1:10 * 2 - 1, "-", 1:10 * 2))
})

test_that("Treat entirely blank group names as one anonymous list", {
  x <- factor(1:24)
  g <- split(1:24, rep(1:8, each = 3))
  names(g) <- rep(c("", NA_character_), 4L)
  expect_identical(fct_to_group(x, g), fct_to_group(x, unname(g)))
})

test_that("Use validated singleton indices directly when unnamed groups include empty slots", {
  x <- factor(1:6)
  g <- list(1L, integer(), 2L, integer(), 3L, 4L, 5L, 6L)
  expect_identical(fct_to_group(x, g), factor(paste0("g", 1:6)))
})

test_that("Skip pair selection for partially named singleton and empty groups", {
  x <- factor(c(1:6, NA))
  g <- list(1L, integer(), keep = 2L, integer(), 3L, 4L, 5L, 6L)
  expected <- c("g1", "keep", paste0("g", 3:6))
  expect_identical(fct_to_group(x, g), factor(c(expected, NA), levels = expected))
})

test_that("Format unnamed pairs together when mixed group sizes are already labelled", {
  g <- list(a = 1L, 2:3, b = 4L, 5:6, 7:8, 9:10, 11:12, 13:14)
  out <- fct_to_group(factor(1:14), g)
  expect_identical(levels(out), c("a", "g2/3", "b", "g5/6", "g7/8", "g9/10", "g11/12", "g13/14"))
})

test_that("Avoid computing group width extrema for fully named medium lists", {
  x <- ordered(c(1:20, NA))
  g <- split(1:20, rep(letters[1:10], each = 2L))
  expect_identical(fct_to_group(x, g), fct_cat(x, groups = g))
})

test_that("Validate an individual ordinary grouping block without rebuilding the list", {
  x <- ordered(c(3, 2, 1, NA))
  expect_identical(fct_to_group(x, list(c(1, 3))), fct_cat(x, groups = list("g1/3" = c(1L, 3L))))
})

test_that("Locate unnamed grouping blocks without hashing both missing and empty labels", {
  g <- setNames(as.list(1:10), rep(c(NA_character_, ""), 5L))
  expect_identical(fct_to_group(factor(1:10), g), fct_to_group(factor(1:10), unname(g)))
})

test_that("Find empty group names in one pass for complete name vectors", {
  g <- list(a = 1L, 2L)
  x <- factor(1:2)
  expect_identical(fct_to_group(x, g), fct_cat(x, groups = setNames(g, c("a", "g2"))))
  expect_identical(fct_to_group(x, list(a = 1L, b = 2L)), factor(c("a", "b")))
})

test_that("Skip the minimum width scan when group endpoints differ from the maximum", {
  g <- list(1L, 2:3, 4L, 5L, 6L, 7L, 8L, 9L)
  x <- factor(1:9)
  expect_identical(fct_to_group(x, g), fct_cat(x, groups = setNames(g, c("g1", "g2/3", paste0("g", 4:9)))))
})

test_that("Skip repeated group width scans for dictionaries made entirely of empty blocks", {
  x <- factor(1:3)
  expect_identical(fct_to_group(x, rep(list(integer()), 10)), x)
})

test_that("Use checked singleton shapes for small unnamed group labels", {
  g <- list(2L)
  x <- factor(1:3)
  expect_identical(fct_to_group(x, g), fct_cat(x, groups = setNames(g, "g2")))
})

test_that("Read a single selected grouping width without traversing its list", {
  g <- list(X = 1L, 2:3)
  x <- factor(1:3)
  expect_identical(fct_to_group(x, g), fct_cat(x, groups = setNames(g, c("X", "g2/3"))))
})

test_that("Read regular group pairs directly from consecutive odd and even positions", {
  g <- unname(split(1:20, rep(1:10, each = 2)))
  x <- factor(1:20)
  expect_identical(fct_to_group(x, g), fct_cat(x, groups = setNames(g, paste0("g", seq(1, 19, 2), "/", seq(2, 20, 2)))))
})

test_that("Build three-index group labels without a temporary argument list", {
  g <- unname(split(1:24, rep(1:8, each = 3)))
  x <- factor(1:24)
  expect_identical(fct_to_group(x, g), fct_cat(x, groups = setNames(g, vapply(g, function(i) paste0("g", paste(i, collapse = "/")), character(1)))))
})

test_that("Format mixed singleton and pair groups without a redundant pair length comparison", {
  g <- list(1L, 2:3, 4:5, 6:7, 8:9, 10L, 11L, 12L)
  x <- factor(1:12)
  expect_identical(fct_to_group(x, g), fct_cat(x, groups = setNames(g, c("g1", "g2/3", "g4/5", "g6/7", "g8/9", "g10", "g11", "g12"))))
})

test_that("Skip building a singleton mask for unnamed pairs in mixed group lists", {
  g <- list(aa = 1L, 2:3, bb = 4L, 5:6, 7:8, 9:10, 11:12, 13:14)
  x <- factor(1:14)
  expect_identical(fct_to_group(x, g), fct_cat(x, groups = setNames(g, c("aa", "g2/3", "bb", "g5/6", "g7/8", "g9/10", "g11/12", "g13/14"))))
})
