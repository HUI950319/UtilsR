test_that("rank rendering controls validate only when a plot is requested", {
  scores <- stats::setNames(c(3, 1, 2), letters[1:3])
  for (arg in c("label_size", "point_size", "base_size")) {
    for (bad in list(-1, NA_real_, Inf, matrix(2), structure(2, class = "encoded"))) {
      args <- list(data = scores)
      args[[arg]] <- bad
      expect_error(do.call("PlotRank", args), arg)
    }
  }
  expect_s3_class(PlotRank(scores, return_type = "data",
                          point_size = stop("unused")), "data.frame")
  expect_s3_class(ggplot2::ggplotGrob(PlotRank(scores, label_size = 0, point_size = 0)), "gtable")
  for (bad in list(matrix(TRUE), NA, c(TRUE, FALSE), 1))
    expect_error(PlotRank(scores, clean_names = bad, return_type = "data"), "clean_names")
})

test_that("rank inputs reject ambiguous source and matrix group names", {
  d <- data.frame(gene = letters[1:3], importance = 1:3, importance = 4:6, check.names = FALSE)
  expect_error(PlotRank(d, return_type = "data"), "unique.*column names")
  m <- matrix(1:6, 3, dimnames = list(letters[1:3], c("A", "A")))
  expect_error(PlotRank(m, return_type = "data"), "unique.*group names")
  d <- data.frame(gene = letters[1:3], importance = 1:3)
  for (arg in c("group_col", "name_col", "value_col")) {
    args <- list(data = d, return_type = "data")
    args[[arg]] <- matrix("gene")
    expect_error(do.call("PlotRank", args), arg)
  }
})

test_that("PlotRank rejects distinct groups with colliding character labels", {
  groups <- c(1, 1 + 1e-15)
  expect_length(unique(groups), 2L)
  expect_length(unique(as.character(groups)), 1L)
  data <- data.frame(cell_type = rep(groups, each = 3), gene = letters[1:6],
                     importance = c(9, 6, 3, 20, 10, 0))
  original <- data
  filename <- withr::local_tempfile(fileext = ".pdf")
  selections <- list(list(), list(groups = "1"), list(groups = groups[2]),
                     list(group_levels = "1"))
  for (selection in selections) {
    for (scale in c("none", "group", "top_n")) {
      for (type in c("plot", "data", "both")) {
        args <- c(list(data = data, value_scale = scale, return_type = type,
                       filename = filename), selection)
        error <- tryCatch(do.call(PlotRank, args), error = identity)
        expect_s3_class(error, "error")
        if (inherits(error, "error")) {
          expect_match(conditionMessage(error), "Distinct grouping values.*identical character labels")
          expect_match(conditionMessage(error), "unique character labels")
          expect_null(conditionCall(error))
        }
        expect_length(Sys.glob(filename), 0L)
      }
    }
  }
  expect_identical(data, original)
})

test_that("PlotRank ranks close numeric groups after explicit unique labelling", {
  data <- data.frame(cell_type = rep(c(1, 1 + 1e-15), each = 3),
                     gene = letters[1:6], importance = c(9, 6, 3, 20, 10, 0))
  data$cell_type <- sprintf("%.17g", data$cell_type)
  groups <- unique(data$cell_type)
  expected <- list(none = c(9, 6, 20, 10), group = c(1, .5, 1, .5),
                    top_n = c(1, 0, 1, 0))
  for (scale in names(expected)) {
    result <- PlotRank(data, max_show = 2, top_n = 1, value_scale = scale,
                         return_type = "both")
    expect_identical(levels(result$data$Group), groups)
    expect_identical(result$data$Label, c("a", "b", "d", "e"))
    expect_equal(unname(result$data$Score), expected[[scale]])
    built <- ggplot2::ggplot_build(result$plot)
    expect_identical(as.character(built$layout$layout$Group), groups)
    expect_equal(built$data[[1]]$y, expected[[scale]])
    expect_identical(built$data[[2]]$label, c("a", "d"))
  }
  selected <- PlotRank(data, groups = groups[2], return_type = "data")
  expect_identical(selected$Label, c("d", "e", "f"))
  expect_equal(unname(selected$Score), c(20, 10, 0))
})

test_that("PlotRank keeps numeric groups with distinct character labels", {
  data <- data.frame(cell_type = rep(c(2, 1, 1.00001), each = 3),
                     gene = letters[1:9], importance = c(8, 4, 0, 9, 6, 3, 20, 10, NA))
  original <- data
  control <- data
  control$cell_type <- as.character(control$cell_type)
  for (scale in c("none", "group", "top_n")) {
    result <- PlotRank(data, max_show = 2, value_scale = scale, return_type = "data")
    expected <- PlotRank(control, max_show = 2, value_scale = scale, return_type = "data")
    expect_identical(result, expected)
    expect_identical(levels(result$Group), c("2", "1", "1.00001"))
  }
  selected <- PlotRank(data, groups = "1.00001", return_type = "data")
  expect_identical(selected$Label, c("g", "h"))
  expect_equal(unname(selected$Score), c(20, 10))
  ordered <- PlotRank(data, group_levels = c("1.00001", "2"), return_type = "data")
  expect_identical(levels(ordered$Group), c("1.00001", "2"))
  expect_identical(ordered$Label, c("g", "h", "a", "b", "c"))
  expect_identical(data, original)
})

test_that("full-range rank scaling keeps interleaved and constant groups aligned", {
  d <- data.frame(cell_type = rep(c("A", "B", "C"), 3), gene = rep(letters[1:3], each = 3),
    importance = c(3, 1e308, 5, 1, -1e308, 5, 2, 0, 5))
  result <- PlotRank(d, max_show = 2, value_scale = "group", return_type = "data")
  expect_equal(result$Score, c(1, 0.5, 1, 0.5, 0, 0))
  expect_identical(as.character(result$Group), rep(c("A", "B", "C"), each = 2))
  expect_identical(result$Label, c("a", "c", "a", "c", "a", "b"))
})

test_that("PlotRank scales extreme finite ranges without losing the middle score", {
  for (values in list(c(-1e308, 0, 1e308), c(-1.5e308, .5e308, 1.5e308))) {
    data <- stats::setNames(c(values, NA_real_), letters[1:4])
    before <- data
    control <- stats::setNames(c(values / 1e308, NA_real_), letters[1:4])
    for (mode in c("group", "top_n")) {
      actual <- PlotRank(data, value_scale = mode, return_type = "data")
      expected <- PlotRank(control, value_scale = mode, return_type = "data")
      expect_equal(actual, expected)
      expect_true(all(is.finite(actual$Score)))
    }
    expect_identical(data, before)
  }
  data <- stats::setNames(c(-1e308, 0, 1e308), letters[1:3])
  full_range <- PlotRank(data, value_scale = "group", max_show = 2, return_type = "data")
  shown_range <- PlotRank(data, value_scale = "top_n", max_show = 2, return_type = "data")
  expect_equal(unname(full_range$Score), c(1, .5))
  expect_equal(unname(shown_range$Score), c(1, 0))
})

test_that("PlotRank rejects non-vector and non-real score storage", {
  for (value in list(matrix(1:6, 3), array(1:6, c(3, 2, 1)), list(1, 2, 3),
                     c(1 + 1i, 2 + 2i, 3 + 3i), factor(1:3), as.raw(1:3))) {
    data <- data.frame(gene = letters[1:3])
    data$importance <- value
    expect_error(PlotRank(data, return_type = "data"), "one-dimensional real numeric")
  }
  data <- matrix(1:6, 3, dimnames = list(letters[1:3], c("A", "B")))
  result <- PlotRank(data, return_type = "data")
  expect_equal(nrow(result), 6L)
  expect_setequal(result$Label, letters[1:3])
  scores <- stats::setNames(c(3, NA, 1), letters[1:3])
  result <- PlotRank(scores, return_type = "data")
  expect_identical(result$Label, c("a", "c"))
  expect_equal(unname(result$Score), c(3, 1))
})

test_that("PlotRank excludes class-defined labelled missing scores", {
  skip_if_not_installed("haven")
  scores <- haven::labelled_spss(c(1, 99, 2, NA), na_values = 99)
  names(scores) <- letters[1:4]
  data <- data.frame(gene = letters[1:4], importance = scores)
  original <- data
  result <- PlotRank(data, top_n = 1, return_type = "both")
  expect_identical(result$data$Label, c("c", "a"))
  expect_identical(result$data$Label[result$data$IsTop], "c")
  expect_equal(as.numeric(ggplot2::ggplot_build(result$plot)$data[[1]]$y), c(2, 1))
  expect_s3_class(result$data$Score, "haven_labelled_spss")
  expect_identical(data, original)
  vector <- PlotRank(scores, top_n = 1, return_type = "data")
  expect_identical(vector$Label, c("c", "a"))
})

test_that("PlotRank rejects integer64 and time scores explicitly", {
  values <- list(as.Date(c("2020-01-01", "2020-01-02", NA)),
                 as.POSIXct(c("2020-01-01", "2020-01-02", NA), tz = "UTC"),
                 as.POSIXlt(as.POSIXct(c("2020-01-01", "2020-01-02", NA), tz = "UTC")),
                 as.difftime(c(1, 2, NA), units = "hours"))
  for (value in values) {
    data <- data.frame(gene = letters[1:3])
    data$importance <- value
    expect_error(PlotRank(data, return_type = "data"), "one-dimensional real numeric")
  }
  skip_if_not_installed("bit64")
  value <- bit64::as.integer64(c(1, 2, NA))
  expect_error(PlotRank(stats::setNames(value, letters[1:3]), return_type = "data"),
               "integer64.*not supported.*precision")
  data$importance <- value
  expect_error(PlotRank(data, return_type = "data"), "integer64.*not supported.*precision")
})

test_that("PlotRank rejects lubridate scores without implicit conversion", {
  skip_if_not_installed("lubridate")
  for (value in list(lubridate::dseconds(c(1, 2, NA)), lubridate::seconds(c(1, 2, NA)))) {
    data <- data.frame(gene = letters[1:3])
    data$importance <- value
    expect_error(PlotRank(data, return_type = "data"), "one-dimensional real numeric")
  }
})

test_that("PlotRank restores labelled missingness in a fresh process", {
  skip_if_not_installed("haven")
  skip_if_not_installed("bit64")
  isolated <- new.env(parent = asNamespace("stats"))
  for (name in c("PlotRank", ".pr_parse", ".pr_single", ".pr_facet")) {
    fn <- get(name, environment(PlotRank))
    environment(fn) <- isolated
    assign(name, fn, envir = isolated)
  }
  directory <- withr::local_tempdir()
  fixture <- file.path(directory, "fixture.rds")
  script <- file.path(directory, "cold.R")
  output <- file.path(directory, "result.rds")
  scores <- haven::labelled_spss(c(1, 99, 2, NA), na_values = 99)
  names(scores) <- letters[1:4]
  saveRDS(list(functions = as.list(isolated), scores = scores, libs = .libPaths(),
               integer64 = stats::setNames(bit64::as.integer64(1:3), letters[1:3])), fixture)
  writeLines(c(
    "args <- commandArgs(TRUE)",
    "fixture <- readRDS(args[[1]])",
    ".libPaths(fixture[['libs']])",
    "stopifnot(!any(c('haven', 'bit64') %in% loadedNamespaces()))",
    "list2env(fixture[['functions']], .GlobalEnv)",
    "error <- tryCatch(PlotRank(fixture[['integer64']], return_type = 'data'), error = conditionMessage)",
    "stopifnot(is.character(error), grepl('integer64.*not supported', error), !'bit64' %in% loadedNamespaces())",
    "result <- PlotRank(fixture[['scores']], top_n = 1, return_type = 'data')",
    "saveRDS(list(labels = result[['Label']], top = result[['Label']][result[['IsTop']]]), args[[2]])"
  ), script)
  status <- system2(file.path(R.home("bin"), "Rscript"),
                     c("--vanilla", shQuote(script), shQuote(fixture), shQuote(output)),
                     stdout = TRUE, stderr = TRUE)
  expect_null(attr(status, "status"), info = paste(status, collapse = "\n"))
  if (is.null(attr(status, "status"))) {
    expect_identical(readRDS(output), list(labels = c("c", "a"), top = "c"))
  }
})

test_that("PlotRank skips empty factor levels and entirely missing groups", {
  data <- data.frame(cell_type = factor(rep(c("A", "B"), each = 3), levels = c("A", "B", "unused")),
                     gene = letters[1:6], importance = c(3, 1, 2, NA, NA, NA))
  original <- data
  for (scale in c("none", "group", "top_n")) {
    result <- PlotRank(data, value_scale = scale, return_type = "data")
    control <- PlotRank(droplevels(data[1:3, ]), value_scale = scale, return_type = "data")
    expect_identical(result, control)
    expect_identical(levels(result$Group), "A")
  }
  matrix <- matrix(c(3, 1, 2, NA, NA, NA), 3, dimnames = list(letters[1:3], c("A", "B")))
  result <- PlotRank(matrix, return_type = "data")
  expect_equal(nrow(result), 3L)
  expect_identical(levels(result$Group), "A")
  expect_identical(data, original)
})

test_that("PlotRank reports a clear error when no valid scores remain", {
  inputs <- list(stats::setNames(numeric(), character()),
                 stats::setNames(c(NA_real_, NaN), c("a", "b")),
                 data.frame(gene = character(), importance = numeric()),
                 data.frame(gene = c("a", "b"), importance = c(NA, NA)))
  for (data in inputs) expect_error(PlotRank(data, return_type = "data"), "No valid scores")
  data <- data.frame(cell_type = c("A", "B"), gene = c("a", "b"), importance = c(1, NA))
  expect_error(PlotRank(data, group_levels = "B", return_type = "data"), "No valid scores")
})

test_that("PlotRank validates top_n before ranking", {
  scores <- stats::setNames(c(5, 3, 1), letters[1:3])
  invalid <- list(1.5, -1, NA_real_, NaN, Inf, -Inf, numeric(), c(1, 2),
                  NULL, "2", TRUE, 1 + 1i, list(1), as.raw(1), factor(1),
                  matrix(1, 1, 1), array(1, 1), structure(1, class = "count"))
  for (value in invalid) {
    error <- tryCatch(PlotRank(scores, top_n = value, return_type = "data"),
                       error = identity)
    expect_s3_class(error, "error")
    if (inherits(error, "error")) {
      expect_match(conditionMessage(error), "`top_n`.*finite.*non-negative integer")
      expect_null(conditionCall(error))
    }
  }
})

test_that("PlotRank validates max_show before selecting rows", {
  scores <- stats::setNames(c(5, 3, 1), letters[1:3])
  invalid <- list(2.5, .5, 0, -1, NA_real_, NaN, Inf, -Inf, numeric(), c(1, 2),
                  NULL, "2", TRUE, 1 + 1i, list(1), as.raw(1), factor(1),
                  matrix(1, 1, 1), array(1, 1), structure(1, class = "count"))
  for (value in invalid) {
    error <- tryCatch(PlotRank(scores, max_show = value, return_type = "data"),
                       error = identity)
    expect_s3_class(error, "error")
    if (inherits(error, "error")) {
      expect_match(conditionMessage(error), "`max_show`.*finite.*positive integer")
      expect_null(conditionCall(error))
    }
  }
})

test_that("PlotRank validates ncol for single and faceted inputs", {
  scores <- stats::setNames(c(5, 3, 1), letters[1:3])
  grouped <- matrix(1:6, 3, dimnames = list(letters[1:3], c("A", "B")))
  invalid <- list(1.5, 0, -1, NA_real_, NaN, Inf, -Inf, numeric(), c(1, 2),
                  "2", TRUE, 1 + 1i, list(1), as.raw(1), factor(1),
                  matrix(1, 1, 1), array(1, 1), structure(1, class = "count"))
  for (data in list(scores, grouped)) {
    for (value in invalid) {
      error <- tryCatch(PlotRank(data, ncol = value, return_type = "data"),
                         error = identity)
      expect_s3_class(error, "error")
      if (inherits(error, "error")) {
        expect_match(conditionMessage(error), "`ncol`.*finite.*positive integer")
        expect_null(conditionCall(error))
      }
    }
  }
})

test_that("PlotRank rejects ncol beyond the facet whole-number range", {
  scores <- stats::setNames(c(5, 3, 1), letters[1:3])
  grouped <- matrix(1:6, 3, dimnames = list(letters[1:3], c("A", "B")))
  for (data in list(scores, grouped)) {
    for (value in c(2^53, .Machine$double.xmax)) {
      error <- tryCatch(PlotRank(data, ncol = value, return_type = "data"),
                         error = identity)
      expect_s3_class(error, "error")
      if (inherits(error, "error")) {
        expect_match(conditionMessage(error), "`ncol`.*supported whole-number range")
        expect_null(conditionCall(error))
      }
    }
  }
})

test_that("PlotRank keeps valid count boundaries without integer overflow", {
  scores <- stats::setNames(c(5, 3, 1), letters[1:3])
  all <- PlotRank(scores, top_n = .Machine$double.xmax,
                   max_show = .Machine$double.xmax, return_type = "data")
  expect_identical(all$Rank, 1:3)
  expect_identical(all$Label, letters[1:3])
  expect_identical(all$IsTop, rep(TRUE, 3))

  grouped <- matrix(c(5, 3, 1, 6, 4, 2), 3,
                     dimnames = list(letters[1:3], c("A", "B")))
  first <- PlotRank(grouped, top_n = 0, max_show = 1, return_type = "both")
  expect_identical(first$data$Rank, c(1L, 1L))
  expect_identical(first$data$Label, c("a", "a"))
  expect_identical(first$data$Score, c(5, 6))
  expect_identical(first$data$IsTop, c(FALSE, FALSE))
  expect_equal(nrow(ggplot2::ggplot_build(first$plot)$data[[2]]), 0L)
  for (value in c(2^31, 2^52)) {
    plot <- PlotRank(grouped, ncol = value)
    expect_identical(ggplot2::ggplot_build(plot)$layout$layout$COL, c(1L, 2L))
  }
})

test_that("PlotRank keeps count semantics across every return path", {
  scores <- stats::setNames(c(5, 3, 1), letters[1:3])
  grouped <- matrix(c(5, 3, 1, 6, 4, 2), 3,
                     dimnames = list(letters[1:3], c("A", "B")))
  long <- data.frame(cell_type = rep(c("A", "B"), each = 3),
                      gene = rep(letters[1:3], 2), importance = c(5, 3, 1, 6, 4, 2))
  for (data in list(scores, grouped, long)) {
    original <- data
    single <- is.numeric(data) && is.null(dim(data))
    groups <- if (single) "All" else c("A", "B")
    expected_scores <- if (single) c(5, 3) else c(5, 3, 6, 4)
    for (top in 0:1) {
      ranked <- PlotRank(data, top_n = top, max_show = 2, ncol = NULL,
                          return_type = "data")
      expect_identical(names(ranked), c("Group", "Rank", "Score", "Label", "IsTop"))
      expect_identical(ranked$Group, factor(rep(groups, each = 2), levels = groups))
      expect_identical(ranked$Rank, rep(1:2, length(groups)))
      expect_identical(ranked$Score, expected_scores)
      expect_identical(ranked$Label, rep(c("a", "b"), length(groups)))
      expect_identical(ranked$IsTop, rep(c(top == 1L, FALSE), length(groups)))
      plot <- PlotRank(data, top_n = top, max_show = 2, ncol = NULL)
      both <- PlotRank(data, top_n = top, max_show = 2, ncol = NULL,
                        return_type = "both")
      expect_identical(names(both), c("plot", "data"))
      expect_identical(both$data, ranked)
      for (p in list(plot, both$plot)) {
        expect_s3_class(p, "ggplot")
        built <- ggplot2::ggplot_build(p)
        expect_identical(built$data[[1]]$y, expected_scores)
        expect_equal(built$data[[1]]$x, rep(1:2, length(groups)))
        expected_colors <- if (top == 0L) rep("#BECEE3", 2) else c("#007D9B", "#BECEE3")
        expect_identical(built$data[[1]]$colour, rep(expected_colors, length(groups)))
        expect_equal(nrow(built$data[[2]]), top * length(groups))
        if (top == 1L) expect_identical(built$data[[2]]$label, rep("a", length(groups)))
      }
    }
    expect_identical(data, original)
  }
})

test_that("PlotRank rejects invalid counts before saving on every return path", {
  scores <- stats::setNames(c(5, 3, 1), letters[1:3])
  grouped <- matrix(1:6, 3, dimnames = list(letters[1:3], c("A", "B")))
  filename <- withr::local_tempfile(fileext = ".pdf")
  for (data in list(scores, grouped)) {
    for (return_type in c("plot", "data", "both")) {
      for (argument in c("top_n", "max_show", "ncol")) {
        args <- list(data = data, return_type = return_type, filename = filename)
        args[[argument]] <- 1.5
        error <- tryCatch(do.call(PlotRank, args), error = identity)
        expect_s3_class(error, "error")
        if (inherits(error, "error")) {
          expect_match(conditionMessage(error), paste0("`", argument, "`.*integer"))
          expect_null(conditionCall(error))
        }
        expect_length(Sys.glob(filename), 0L)
      }
    }
  }
})

test_that("rank data returns avoid constructing unused plots", {
  local_mocked_bindings(
    .pr_single = function(...) stop("unused plot constructed"),
    .pr_facet = function(...) stop("unused plot constructed"))
  scores <- c(a = 3, b = 1, c = 2)
  for (data in list(scores, cbind(A = scores, B = scores * 2))) {
    result <- PlotRank(data, return_type = "data", clean_names = FALSE)
    expect_equal(result$Rank, rep(1:3, length.out = nrow(result)))
    expect_equal(result$Label, rep(c("a", "c", "b"), length.out = nrow(result)))
  }
})

test_that("legacy plot filenames validate before data and graphics side effects", {
  functions <- list(PlotRank, PlotDumbbell, PlotScatter1, PlotScatter2, PlotScatter3,
    PlotCircleLollipop, PlotHeatmapJaccard, PlotButterfly, PlotButterfly2)
  for (fun in functions) for (bad in list(character(), NA_character_, c("a.pdf", "b.pdf"), matrix("a.pdf"), 1))
    expect_error(fun(data = stop("data evaluated"), filename = bad), "filename")
  expect_invisible(.check_plot_filename("relative path.pdf"))
})

test_that("rank group selections reject dimensional and duplicated identifiers", {
  d <- matrix(1:6, 3, dimnames = list(letters[1:3], c("A", "B")))
  for (arg in c("groups", "group_levels"))
    for (bad in list(matrix(c("A", "B")), list("A", "B"), c("A", "A"), c("A", NA))) {
      args <- c(list(data = d, return_type = "data"), stats::setNames(list(bad), arg))
      expect_error(do.call("PlotRank", args), arg)
    }
  out <- PlotRank(d, group_levels = c("B", "A"), return_type = "data")
  expect_identical(levels(out[["Group"]]), c("B", "A"))
  expect_equal(nrow(out), 6L)
})

test_that("numeric rank selectors use matrix column labels", {
  m <- matrix(c(10, 9, 8, 3, 2, 1), 3L, dimnames = list(letters[1:3], c("2", "1")))
  actual <- PlotRank(m, groups = 1, return_type = "data")
  expected <- PlotRank(m, groups = "1", return_type = "data")
  expect_identical(actual, expected)
  expect_identical(actual[["Score"]], c(3, 2, 1))
})

test_that("rank groups retain explicit NA levels without label collisions", {
  grouping <- structure(c(2L, 3L, 1L, 2L, NA_integer_),
                        levels = c("<NA>", "a", NA_character_), class = "factor")
  d <- data.frame(cell_type = grouping, gene = letters[1:5], importance = c(3, 8, 7, 1, 4))
  out <- PlotRank(d, return_type = "data", clean_names = FALSE)
  expect_equal(nrow(out), 4L)
  expect_identical(sort(out[["Score"]]), c(1, 3, 7, 8))
  expect_identical(as.character(out[["Group"]][out[["Label"]] == "b"]), "<NA>.1")
  expect_identical(as.character(out[["Group"]][out[["Label"]] == "c"]), "<NA>")
})

test_that("single rank plots release input retained by unused colors", {
  skip_if_not_installed("lobstr")
  make_plot <- function(bytes, top) {
    d <- data.frame(gene = letters[1:5], importance = 5:1)
    attr(d, "unrelated_payload") <- raw(bytes)
    UtilsR::PlotRank(d, max_show = 3, top_n = top)
  }
  environment(make_plot) <- globalenv()
  invisible(make_plot(0L, 0L))
  invisible(make_plot(0L, 1L))
  invisible(make_plot(0L, 20L))
  for (top in c(0L, 1L, 20L)) {
    small <- make_plot(0L, top)
    large <- make_plot(1000000L, top)
    expect_lt(as.numeric(lobstr::obj_size(large)) - as.numeric(lobstr::obj_size(small)), 100000)
    expect_identical(large$data, small$data)
    expect_identical(ggplot2::ggplot_build(large)$data, ggplot2::ggplot_build(small)$data)
  }
  d <- data.frame(gene = letters[1:3], importance = 3:1)
  expect_no_error(PlotRank(d, top_n = 20, base_color = stop("unused base color")))
  expect_no_error(PlotRank(d, top_n = 0, highlight_color = stop("unused highlight color")))
})

test_that("rank parsing indexes automatic groups without repeated full scans", {
  fn <- .pr_parse
  e <- new.env(parent = environment(fn))
  examined <- 0L
  e$`==` <- function(x, y) {
    if (length(x) == 5000L) examined <<- examined + length(x)
    base::`==`(x, y)
  }
  environment(fn) <- e
  d <- data.frame(cell_type = rep(sprintf("g%02d", 1:50), 100),
                  gene = paste0("gene", 1:5000), importance = seq_len(5000))
  actual <- fn(d, "cell_type", "gene", "importance", NULL)
  expect_identical(examined, 0L)
  expected <- fn(d, "cell_type", "gene", "importance", unique(d$cell_type))
  expect_identical(actual, expected)
  expect_identical(examined, 0L)
  cases <- list(c("b", "a", NA, "b", "a"), c(2L, 1L, NA, 2L, 1L),
    c(TRUE, FALSE, NA, TRUE, FALSE), c(2, 1, NaN, NA, 1),
    factor(c("b", "a", NA, "b", "a"), levels = c("a", "b", "unused")),
    structure(c(2L, 1L, NA_integer_, 2L, 1L), levels = c("a", NA_character_, "unused"), class = "factor"))
  for (g in cases) {
    d <- data.frame(cell_type = g, gene = factor(letters[1:5]), importance = c(5, 3, NA, 1, 2))
    expected_groups <- if (is.factor(g)) {
      lev <- levels(g)
      lev[is.na(lev)] <- "<NA>"
      lev
    } else unique(g)
    expect_identical(fn(d, "cell_type", "gene", "importance", NULL),
                     fn(d, "cell_type", "gene", "importance", expected_groups))
  }
})

test_that("rank plots retain observed empty group labels in all scales", {
  for (factor_group in c(FALSE, TRUE)) {
    g <- rep(c("", "B"), each = 3)
    if (factor_group) g <- factor(g, levels = c("B", ""))
    d <- data.frame(cell_type = g, gene = rep(letters[1:3], 2), importance = c(3, 1, 2, 5, 2, 1))
    control <- d
    if (factor_group) levels(control$cell_type)[levels(control$cell_type) == ""] <- "A"
    else control$cell_type[control$cell_type == ""] <- "A"
    for (scale in c("none", "group", "top_n")) {
      result <- PlotRank(d, value_scale = scale, return_type = "data", max_show = 2)
      expected <- PlotRank(control, value_scale = scale, return_type = "data", max_show = 2)
      expected$Group <- factor(ifelse(expected$Group == "A", "", "B"),
        levels = if (factor_group) c("B", "") else c("", "B"))
      expect_identical(result, expected)
      expect_equal(sum(as.character(result$Group) == ""), 2)
      p <- PlotRank(d, value_scale = scale, max_show = 2)
      expect_equal(nrow(ggplot2::ggplot_build(p)$data[[1L]]), 4)
    }
  }
})

test_that("rank factor point colours retain labels in every panel mode", {
  inputs <- list(stats::setNames(3:1, letters[1:3]),
    data.frame(cell_type = rep(c("A", "B"), each = 3), gene = rep(letters[1:3], 2), importance = 6:1))
  for (d in inputs) for (factor_arg in c("highlight_color", "base_color")) {
    args <- list(data = d, top_n = 1, highlight_color = "red", base_color = "blue")
    reference <- ggplot2::ggplot_build(do.call(PlotRank, args))$data[[1L]]$colour
    value <- args[[factor_arg]]
    args[[factor_arg]] <- factor(value, levels = c("unused", value))
    expect_identical(ggplot2::ggplot_build(do.call(PlotRank, args))$data[[1L]]$colour, reference)
  }
})

test_that("rank matrices without row names retain labels with cleaning disabled", {
  matrix <- matrix(c(1, 3, 2, 4, 6, 5), nrow = 3,
    dimnames = list(NULL, c("A", "B")))
  for (m in list(matrix[, "A", drop = FALSE], matrix)) {
    before <- m
    reference <- PlotRank(m, clean_names = TRUE, return_type = "both")
    actual <- PlotRank(m, clean_names = FALSE, return_type = "both")
    expect_identical(actual$data, reference$data)
    expect_equal(nrow(actual$data), length(m))
    expect_identical(actual$data$Label, rep(NA_character_, length(m)))
    expect_identical(ggplot2::ggplot_build(actual$plot)$data[[1L]],
                     ggplot2::ggplot_build(reference$plot)$data[[1L]])
    expect_identical(PlotRank(m, clean_names = FALSE, return_type = "data"), actual$data)
    expect_identical(m, before)
  }
})

test_that("rank outputs retain missing feature labels without invalid row names", {
  score <- stats::setNames(c(3, 2, 1), c("high", NA, "low"))
  for (clean in c(TRUE, FALSE)) {
    result <- PlotRank(score, clean_names = clean, return_type = "both")
    expect_identical(result$data$Label, names(score))
    expect_identical(rownames(result$data), as.character(1:3))
    expect_equal(ggplot2::ggplot_build(result$plot)$data[[1L]]$y, unname(score))
  }
  matrix <- matrix(1:6, 3L, dimnames = list(NULL, c("A", "B")))
  result <- PlotRank(matrix, max_show = 1, return_type = "data")
  expect_identical(result$Label, rep(NA_character_, 2))
  named <- PlotRank(stats::setNames(3:1, c("a", "b", "c")), return_type = "data")
  expect_identical(rownames(named), c("a", "b", "c"))
})

test_that("rank scaling preserves integer range and labelled fractions", {
  skip_if_not_installed("haven")
  plain <- stats::setNames(c(-.Machine$integer.max, 0L, .Machine$integer.max), letters[1:3])
  for (scale in c("group", "top_n")) {
    expect_no_warning(wide <- PlotRank(plain, value_scale = scale, return_type = "data"))
    expect_equal(wide$Score, c(1, .5, 0))
  }
  score <- stats::setNames(haven::labelled(1:3, label = "score"), letters[1:3])
  result <- PlotRank(score, value_scale = "top_n", return_type = "data")
  expect_equal(as.numeric(result$Score), c(1, .5, 0))
  expect_s3_class(result$Score, "haven_labelled")
  expect_identical(attr(result$Score, "label"), "score")
  integral <- PlotRank(score, max_show = 2, value_scale = "top_n", return_type = "data")
  expect_type(integral$Score, "integer")
})

test_that("rank label cleaning visits displayed rows only", {
  fn <- PlotRank
  e <- new.env(parent = environment(fn))
  examined <- 0L
  e$sub <- function(pattern, replacement, x, ...) {
    examined <<- examined + length(x)
    base::sub(pattern, replacement, x, ...)
  }
  environment(fn) <- e
  n <- 2000L
  d <- data.frame(cell_type = rep(c("B", "A"), each = n / 2L),
    gene = paste0("HALLMARK_GENE_", seq_len(n), "(+)"),
    importance = seq_len(n))
  reference <- PlotRank(d, return_type = "data")
  keep <- reference$Rank <= 4L
  actual <- fn(d, max_show = 4L, return_type = "data")
  expect_identical(actual, reference[keep, ])
  expect_lt(examined, n)
})

test_that("rank top scaling avoids repeated full group comparisons", {
  n_groups <- 40L
  d <- data.frame(cell_type = rep(paste0("G", seq_len(n_groups)), each = 4L),
    gene = rep(letters[1:4], n_groups), importance = rep(c(9, 5, 3, 1), n_groups))
  fn <- PlotRank
  env <- new.env(parent = environment(fn))
  scans <- 0L
  env[["=="]] <- function(x, y) {
    if ((is.character(x) || is.factor(x)) && length(x) == 3L * n_groups && length(y) == 1L) {
      scans <<- scans + 1L
    }
    base::`==`(x, y)
  }
  environment(fn) <- env
  out <- fn(d, top_n = 3L, max_show = 3L, value_scale = "top_n", return_type = "data")
  expect_identical(scans, 0L)
  expect_equal(as.numeric(out$Score), rep(c(1, 1/3, 0), n_groups))
})

test_that("rank capping materializes only displayed ordinary scores", {
  scores <- stats::setNames(rep(c(3, 1, 2, 3), 1000L), paste0("id", 1:4000))
  fn <- PlotRank
  env <- new.env(parent = environment(fn))
  full_sorts <- 0L
  env$sort <- function(x, ...) {
    if (length(x) == length(scores)) full_sorts <<- full_sorts + 1L
    base::sort(x, ...)
  }
  environment(fn) <- env
  actual <- fn(scores, max_show = 6L, clean_names = FALSE, return_type = "data")
  expected <- head(sort(scores, decreasing = TRUE), 6L)
  expect_identical(full_sorts, 0L)
  expect_identical(actual$Score, unname(expected))
  expect_identical(actual$Label, names(expected))
})

test_that("complete ranked scores avoid allocating missing value masks", {
  values <- stats::setNames(seq_len(2000L), paste0("score", 1:2000))
  fn <- PlotRank
  env <- new.env(parent = environment(fn))
  scanned <- 0L
  env$is.na <- function(x) {
    if (is.integer(x) && length(x) == length(values)) scanned <<- scanned + 1L
    base::is.na(x)
  }
  environment(fn) <- env
  shown <- fn(values, max_show = 5L, return_type = "data")
  expect_identical(scanned, 0L)
  expect_identical(shown$Score, 2000:1996)
  values[1999L] <- NA_integer_
  shown <- fn(values, max_show = 5L, return_type = "data")
  expect_identical(scanned, 1L)
  expect_identical(shown$Score, c(2000L, 1998:1995))
})

test_that("rank top scaling assigns the score column once", {
  groups <- paste0("group", 1:30)
  d <- data.frame(cell_type = rep(groups, each = 3L), gene = rep(letters[1:3], 30L),
    importance = rep(c(6, 3, 2), 30L))
  fn <- PlotRank
  env <- new.env(parent = environment(fn))
  writes <- 0L
  env[["$<-"]] <- function(x, name, value) {
    key <- as.character(substitute(name))
    if (is.data.frame(x) && identical(key, "Score")) writes <<- writes + 1L
    base::`[[<-`(x, key, value = value)
  }
  environment(fn) <- env
  out <- fn(d, value_scale = "top_n", return_type = "data")
  expect_identical(writes, 1L)
  expect_equal(out$Score, rep(c(1, .25, 0), 30L))
})

test_that("rank plots index requested plain groups in one pass", {
  parser <- .pr_parse
  environment(parser) <- list2env(list(`==` = function(x, y) {
    if (length(x) == 100L) stop("repeated group lookup")
    base::`==`(x, y)
  }), parent = environment(parser))
  data <- data.frame(group = rep(letters[1:5], each = 20L), name = paste0("F", 1:100),
                     value = 1:100)
  expected <- list(e = setNames(81:100, data$name[81:100]), absent = setNames(integer(), character()),
                   b = setNames(21:40, data$name[21:40]))
  expect_identical(parser(data, "group", "name", "value", c("e", "absent", "b")), expected)
  data$group <- factor(data$group, levels = rev(letters[1:5]))
  expect_identical(parser(data, "group", "name", "value", c("e", "absent", "b")), expected)
})

test_that("rank feature labels decode integer64 in a fresh process", {
  skip_if_not_installed("bit64")
  dir <- withr::local_tempdir()
  f <- file.path(dir, "functions.R")
  input <- file.path(dir, "input.rds")
  output <- file.path(dir, "output.rds")
  script <- file.path(dir, "check.R")
  expected <- c("9007199254740992", "9007199254740993")
  d <- data.frame(cell_type = "A", gene = bit64::as.integer64(expected), importance = 1:2)
  saveRDS(list(data = d, libs = .libPaths()), input)
  dump(c(".pr_parse", ".register_integer64"), f, envir = environment(PlotRank))
  writeLines(c(
    "args <- commandArgs(TRUE)",
    "fixture <- readRDS(args[[1L]])",
    ".libPaths(fixture[['libs']])",
    "source(args[[2L]])",
    "stopifnot(!'bit64' %in% loadedNamespaces())",
    "d <- fixture[['data']]",
    "result <- lapply(list(d, d[-1L]), function(x) names(.pr_parse(x, 'cell_type', 'gene', 'importance', NULL)[[1L]]))",
    "saveRDS(result, args[[3L]])"
  ), script)
  status <- system2(file.path(R.home("bin"), "Rscript"),
    c("--vanilla", shQuote(c(script, input, f, output))), stdout = TRUE, stderr = TRUE)
  expect_null(attr(status, "status"), info = paste(status, collapse = "\n"))
  if (file.exists(output)) expect_identical(readRDS(output), list(expected, expected))
})

test_that("rank panels keep separate calendar period groups", {
  skip_if_not_installed("lubridate")
  months <- lubridate::period(months = c(1L, 2L, 3L))
  d <- tibble::tibble(cell_type = months, gene = letters[1:3], importance = 1:3)
  reference <- d
  reference$cell_type <- as.character(months)
  result <- PlotRank(d, return_type = "data")
  expect_identical(result, PlotRank(reference, return_type = "data"))
})

test_that("rank panels index default Date and integer64 grouping values once", {
  skip_if_not_installed("bit64")
  groups <- list(as.Date("2026-01-01") + 0:3,
    bit64::as.integer64(c("9007199254740992", "9007199254740993", "9007199254740994", "9223372036854775807")))
  fn <- .pr_parse
  env <- new.env(parent = environment(fn))
  env$`==` <- function(x, y) {
    if (length(x) == 80L) stop("scanned the full typed group")
    base::`==`(x, y)
  }
  environment(fn) <- env
  for (g in groups) {
    d <- data.frame(group = rep(g, each = 20L), name = paste0("item-", 1:80), value = 1:80)
    out <- fn(d, "group", "name", "value", NULL)
    expect_identical(names(out), as.character(g))
    for (i in seq_along(g)) {
      rows <- seq.int((i - 1L) * 20L + 1L, i * 20L)
      expect_identical(out[[i]], stats::setNames(d$value[rows], d$name[rows]))
    }
  }
})

test_that("complete labelled rank scores skip empty missing assignments", {
  skip_if_not_installed("haven")
  d <- data.frame(cell_type = rep(c("a", "b"), each = 3L), gene = letters[1:6],
    importance = haven::labelled(c(3, 1, 2, 2, 1, 3), c(High = 3)))
  expected <- .pr_parse(d, "cell_type", "gene", "importance", NULL)
  fn <- .pr_parse
  env <- new.env(parent = environment(fn))
  env[["[<-"]] <- function(x, i, value) {
    if (inherits(x, "haven_labelled") && is.logical(i) && !any(i))
      stop("reassigned complete labelled scores")
    base::'[<-'(x, i, value = value)
  }
  environment(fn) <- env
  expect_identical(fn(d, "cell_type", "gene", "importance", NULL), expected)
})

test_that("rank label cleaning removes ordered prefixes in one pass", {
  names <- c("HALLMARK_KEGG_REACTOME_GOBP_PROGENY_WP_PID_BIOCARTA_cell_cycle",
    "KEGG_HALLMARK_A", "HALLMARK_HALLMARK_A", "WP_PID_A(-)", "plain(+)")
  x <- stats::setNames(5:1, names)
  expected <- PlotRank(x, return_type = "data")
  fn <- PlotRank
  env <- new.env(parent = environment(fn))
  env$sub <- function(pattern, ...) {
    if (pattern %in% paste0("^", c("HALLMARK", "KEGG", "REACTOME", "GOBP",
        "PROGENY", "WP", "PID", "BIOCARTA"), "_")) stop("rescanned every pathway prefix")
    base::sub(pattern, ...)
  }
  environment(fn) <- env
  expect_identical(fn(x, return_type = "data"), expected)
  expect_true("cell cycle" %in% expected$Label)
})

test_that("ranked group scaling uses the already partitioned frames", {
  x <- data.frame(group = rep(c("B", "A"), each = 4), name = rep(letters[1:4], 2),
    value = c(7L, 3L, 3L, 1L, 6L, 5L, 4L, 2L))
  args <- list(data = x, group_col = "group", name_col = "name", value_col = "value",
    max_show = 3, return_type = "data")
  fn <- PlotRank
  environment(fn) <- list2env(list(split = function(...) stop("ranked rows were grouped again")),
    parent = environment(fn))
  for (mode in c("group", "top_n")) {
    args$value_scale <- mode
    expect_identical(do.call(fn, args), do.call(PlotRank, args))
  }
})

test_that("large capped rankings select leading scores without a full order", {
  scores <- as.double(rep(c(5, Inf, 1:2048), 6L))
  scores[c(9L, 50L, 69L)] <- Inf
  names(scores) <- paste0("key", seq_along(scores))
  args <- list(data = scores, max_show = 17L, value_scale = "none", clean_names = FALSE,
    return_type = "data")
  expected <- do.call(PlotRank, args)
  fn <- PlotRank
  env <- new.env(parent = environment(fn))
  env$order <- function(..., decreasing = FALSE, method = "auto") {
    if (length(..1) > 1000L) stop("ordered all scores to show a small leading set")
    base::order(..., decreasing = decreasing, method = method)
  }
  environment(fn) <- env
  expect_identical(do.call(fn, args), expected)
})

test_that("rank candidate cutoffs fall back after sampling misses", {
  values <- as.double(seq_len(12000L))
  sample_rows <- seq.int(1L, length(values), length.out = 1024L)
  values[sample_rows] <- rev(seq_len(1024L)) + 15000
  values[sample_rows[800L]] <- 18000
  values[sample_rows[801L]] <- 18000
  names(values) <- sprintf("gene_%05d", seq_along(values))
  for (scores in list(values, sort(values), sort(values, decreasing = TRUE), as.integer(values))) {
    names(scores) <- names(values)
    ranked <- PlotRank(scores, max_show = 15L, clean_names = FALSE, return_type = "data")
    index <- order(scores, decreasing = TRUE, method = "radix")[seq_len(15L)]
    expect_identical(ranked$Label, names(scores)[index])
    expect_identical(unname(ranked$Score), unname(scores[index]))
  }
})

test_that("rank defaults obtain ordinary group keys and row positions together", {
  d <- data.frame(group = rep(c("right", "left", ""), 60L),
    name = paste0("Gene", 1:180), value = seq_len(180L))
  fn <- .pr_parse
  env <- new.env(parent = environment(fn))
  env$unique <- function(x, ...) {
    if (identical(x, d$group)) stop("rescanned rank group labels before finding their rows")
    base::unique(x, ...)
  }
  environment(fn) <- env
  expect_identical(fn(d, "group", "name", "value", NULL), .pr_parse(d, "group", "name", "value", NULL))
})

test_that("single row ranking previews avoid a full score sort", {
  score <- setNames(c(rep(-1, 4000L), Inf, 7, Inf, NA_real_), paste0("v", 1:4004))
  fn <- PlotRank
  env <- new.env(parent = environment(fn))
  env$order <- function(..., decreasing = FALSE, method = c("auto", "shell", "radix")) {
    if (decreasing && length(list(...)[[1L]]) > 100L) stop("sorted all scores for a single result")
    base::order(..., decreasing = decreasing, method = method)
  }
  environment(fn) <- env
  out <- fn(score, max_show = 1L, return_type = "data")
  expect_identical(out, PlotRank(score, max_show = 1L, return_type = "data"))
  expect_identical(out$Label, "v4001")
})

test_that("unnamed ranking observations do not clean synthetic missing labels", {
  fn <- PlotRank
  env <- new.env(parent = environment(fn))
  env$sub <- function(pattern, replacement, x, ...) {
    if (is.character(x) && length(x) && all(is.na(x))) stop("cleaned nonexistent score labels")
    base::sub(pattern, replacement, x, ...)
  }
  environment(fn) <- env
  dat <- matrix(c(2, 1, 3, 7, 4, 0), ncol = 2L, dimnames = list(NULL, c("first", "second")))
  expect_identical(fn(dat, clean_names = TRUE, return_type = "data"),
    PlotRank(dat, clean_names = TRUE, return_type = "data"))
})

test_that("ranked rows use group order from score vectors before expanding", {
  d <- data.frame(group = factor(rep(c("B", "A", "C"), each = 5L), levels = c("A", "B", "C", "unused")),
    label = rep(letters[1:5], 3L), score = c(1:5, 8:12, rep(NA_real_, 5L)))
  fn <- PlotRank
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(plot_df[["Group"]])) ||
        identical(deparse(substitute(x)), "plot_df$Group"))
      stop("grouped all displayed ranks a second time")
    base::unique(x, ...)
  }), parent = environment(fn))
  draw <- function(f, lv) f(d, group_col = "group", name_col = "label", value_col = "score",
    group_levels = lv, return_type = "data")
  for (lv in list(NULL, c("C", "B", "A"))) expect_identical(draw(fn, lv), draw(PlotRank, lv))
  expect_identical(levels(draw(fn, c("C", "B", "A"))[["Group"]]), c("B", "A"))
})

test_that("ranking label cleanup preserves legacy chained suffix order", {
  tails <- c("", "(+)", "(-)", "(18g)", " ", "\n", "_")
  cases <- expand.grid(tails, tails, tails, stringsAsFactors = FALSE)
  labels <- paste0("HALLMARK_REACTOME_X_", cases[[1L]], cases[[2L]], cases[[3L]])
  values <- setNames(rev(seq_along(labels)), labels)
  fn <- PlotRank
  environment(fn) <- list2env(list(sub = function(pattern, replacement, x, ...) {
    if (identical(pattern, "\\(\\+\\)$")) stop("scanned ranking scores for each sign suffix")
    base::sub(pattern, replacement, x, ...)
  }), parent = environment(fn))
  expected <- sub("\\(\\d+g\\)$", "", sub("\\(\\-\\)$", "", sub("\\(\\+\\)$", "", labels)))
  expected <- gsub("_", " ", sub("^HALLMARK_REACTOME_", "", trimws(expected)))
  out <- fn(values, max_show = length(values), return_type = "data")
  expect_identical(out[["Label"]], expected)
})

test_that("group scaled rank plots check extrema after removing missing scores", {
  d <- c(a = 2, b = NA_real_, c = 4, d = 10)
  fn <- PlotRank
  environment(fn) <- list2env(list(range = function(x, ...) {
    if (identical(x, c(a = 2, c = 4, d = 10))) stop("dispatched range for a cleaned full rank group")
    base::range(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(d, value_scale = "group", max_show = 2L)$data,
                   PlotRank(d, value_scale = "group", max_show = 2L)$data)
})

test_that("complete top rank scaling uses displayed scalar extrema", {
  d <- matrix(as.double(c(8, 3, 6, 1, 5, 9, 2, 7)), ncol = 2L,
    dimnames = list(letters[1:4], c("x", "y")))
  fn <- PlotRank
  environment(fn) <- list2env(list(range = function(x, ...) {
    if (identical(substitute(x), quote(part$Score))) stop("rebuilt an ordinary displayed ranking range")
    base::range(x, ...)
  }), parent = environment(fn))
  run <- function(f) f(d, max_show = 3L, value_scale = "top_n", return_type = "data")
  expect_identical(run(fn), run(PlotRank))
})

test_that("facet rank labels use direct assignment for complete top flags", {
  d <- data.frame(Rank = rep(1:4, 2L), Score = 1:8, Group = rep(c("b", "a"), each = 4L),
    Label = letters[1:8], IsTop = rep(c(TRUE, TRUE, FALSE, FALSE), 2L))
  fn <- .pr_facet
  environment(fn) <- list2env(list(ifelse = function(test, yes, no) {
    if (identical(substitute(test), quote(df$IsTop))) stop("repacked complete faceted rank flags")
    base::ifelse(test, yes, no)
  }), parent = environment(fn))
  run <- function(f) f(d, "red", "blue", 4, 3, NULL, "Score", 12, 2)$data
  expect_identical(run(fn), run(.pr_facet))
})

test_that("all highlighted rank rows reuse their labelled frame", {
  d <- stats::setNames(c(5, 8, 3, 10, 12), paste0("item", seq_len(5L)))
  source <- .pr_single
  env <- list2env(list(`[` = function(x, i, ...) {
    if (is.data.frame(x) && identical(substitute(i), quote(df$IsTop)) && isTRUE(all(i)))
      stop("copied all highlighted rows of a rank plot")
    call <- sys.call()
    call[[1L]] <- base::`[`
    eval(call, parent.frame())
  }), parent = environment(source))
  environment(source) <- env
  fn <- PlotRank
  environment(fn) <- list2env(list(.pr_single = source), parent = environment(fn))
  run <- function(f, n) f(d, top_n = n, max_show = 5L)$layers[[2L]]$data
  expect_identical(run(fn, 5L), run(PlotRank, 5L))
  expect_identical(run(fn, 2L), run(PlotRank, 2L))
})

test_that("single complete rank groups keep their score and label storage", {
  d <- data.frame(group = rep("one", 40L), name = paste0("item", seq_len(40L)), value = seq_len(40L))
  fn <- .pr_parse
  environment(fn) <- list2env(list(`[` = function(x, i, ...) {
    if (identical(substitute(x), quote(scores)) && length(i) == length(x))
      stop("copied a complete score vector through group row positions")
    call <- sys.call()
    call[[1L]] <- base::`[`
    eval(call, parent.frame())
  }), parent = environment(fn))
  read <- function(f, d) f(d, "group", "name", "value", NULL)
  expect_identical(read(fn, d), list(one = stats::setNames(d$value, d$name)))
  d$group[seq(1L, nrow(d), by = 2L)] <- "two"
  expect_identical(read(fn, d), read(.pr_parse, d))
})

test_that("strictly ascending ordinary scores select ranks without sorting", {
  x <- stats::setNames(seq_len(1200L) / 10, paste0("p", 1:1200))
  f <- PlotRank
  environment(f) <- list2env(list(order = function(...) {
    if (identical(list(...)[[1L]], x)) stop("reordered an already sorted score vector")
    base::order(...)
  }), parent = environment(f))
  out <- f(x, max_show = 24L, return_type = "data")
  rows <- 1200:1177
  expect_identical(out$Score, unname(x[rows]))
  expect_identical(out$Label, names(x)[rows])
})

test_that("top rank scaling reads the displayed endpoints", {
  d <- stats::setNames(c(24, 1.5, 22, 20, 13, 2), paste0("a", 1:6))
  f <- PlotRank
  environment(f) <- list2env(list(min = function(..., na.rm = FALSE) {
    if (identical(as.list(substitute(list(...)))[[2L]], quote(scores)))
      stop("rescanned a sorted displayed rank interval")
    base::min(..., na.rm = na.rm)
  }), parent = environment(f))
  result <- f(d, max_show = 4L, value_scale = "top_n", return_type = "data")
  expect_identical(result$Score, (c(24, 22, 20, 13) - 13) / 11)
})

test_that("single ordinary rank panels keep their bound frame", {
  x <- stats::setNames(c(9.2, 5.5, 10.5, 10.5, 2.1), paste0("level", 1:5))
  f <- PlotRank
  environment(f) <- list2env(list(do.call = function(what, args, ...) {
    if (identical(what, base::rbind) && identical(substitute(args), quote(all_df)))
      stop("bound one ordinary rank frame")
    base::do.call(what, args, ...)
  }), parent = environment(f))
  out <- f(x, top_n = 3L, max_show = 4L, return_type = "data")
  expect_identical(out$Score, c(10.5, 10.5, 9.2, 5.5))
  expect_identical(out$Label, c("level3", "level4", "level1", "level2"))
})

test_that("complete rank group locations need no sequence comparison", {
  d <- data.frame(Group = "solo", Label = paste0("a", 1:20), Score = seq_len(20))
  f <- .pr_parse
  environment(f) <- list2env(list(seq_along = function(x) {
    if (identical(substitute(x), quote(scores))) stop("recreated full rank group positions")
    base::seq_along(x)
  }), parent = environment(f))
  expect_identical(f(d, "Group", "Label", "Score", NULL),
                   list(solo = stats::setNames(d$Score, d$Label)))
  d$Group[1L] <- "other"
  expect_identical(f(d, "Group", "Label", "Score", "solo"),
                   list(solo = stats::setNames(d$Score[-1L], d$Label[-1L])))
})

test_that("rank score lists keep all nonempty groups without slicing", {
  d <- data.frame(Group = rep(c("a", "b"), each = 4L), Label = letters[1:8], Score = 1:8)
  f <- PlotRank
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(score_list)) && is.logical(i) && all(i))
      stop("sliced a complete rank group list")
    base::"["(x, i, ...)
  }), parent = environment(f))
  expect_identical(f(d, group_col = "Group", name_col = "Label", value_col = "Score", return_type = "data"), PlotRank(d, group_col = "Group", name_col = "Label", value_col = "Score", return_type = "data"))
  d$Score[5:8] <- NA_integer_
  expect_equal(nrow(f(d, group_col = "Group", name_col = "Label", value_col = "Score", return_type = "data")), 4L)
})

test_that("rank plot size checks do not inspect input data", {
  expect_error(PlotRank(stop("rank data were evaluated"), point_size = -1), "point_size")
  d <- c(a = 4, b = 1, c = 3)
  expect_identical(PlotRank(d, base_size = NA, return_type = "data"), PlotRank(d, return_type = "data"))
  expect_error(PlotRank(stop("rank data were evaluated"), return_type = "data",
                        filename = tempfile(fileext = ".pdf"), label_size = -1), "label_size")
})

test_that("rank top markers reuse the returned rank sequence", {
  fn <- PlotRank
  environment(fn) <- list2env(list("rep" = function(x, ...) {
    if (is.logical(x) && length(x) == 1L && !is.na(x)) stop("unnecessary rep in PlotRank")
    base::rep(x, ...)
  }), parent = environment(fn))
  x <- setNames(seq_len(12L), letters[1:12])
  for (k in c(0L, 4L, 30L)) {
    result <- fn(x, top_n = k, max_show = 9L, return_type = "data")
    expect_identical(result$Rank, 1:9)
    expect_identical(result$IsTop, seq_len(9L) <= k)
    expect_identical(unname(result$Score), 12:4)
  }
})

test_that("one ordinary ranked group uses its scaled score vector directly", {
  fn <- PlotRank
  environment(fn) <- list2env(list("Map" = function(f, ...) {
    if (identical(substitute(list(...)), quote(list(all_df, orig_ranges)))) stop("unnecessary Map in PlotRank")
    base::Map(f, ...)
  }), parent = environment(fn))
  x <- c(a = 0L, b = 1L, c = 3L, d = 10L)
  result <- fn(x, value_scale = "group", return_type = "data", max_show = 3L)
  expect_identical(result$Score, c(1, .3, .1))
  expect_identical(result$Rank, 1:3)
})

test_that("a single ranked group uses its known factor code", {
  fn <- PlotRank
  environment(fn) <- list2env(list("factor" = function(x, ...) {
    if (identical(substitute(x), quote(plot_df$Group)) && length(x) > 100L && length(unique(x)) == 1L) stop("unexpected factor in PlotRank")
    base::factor(x, ...)
  }), parent = environment(fn))
  x <- stats::setNames(seq_len(400L), paste0("g", seq_len(400L)))
  d <- fn(x, max_show = 200L, return_type = "data")
  expect_identical(d, PlotRank(x, max_show = 200L, return_type = "data"))
  expect_identical(d$Group, factor(rep("All", 200L)))
})

test_that("rank facet labels reuse data when all rows are highlighted", {
  fn <- .pr_facet
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(df)) && identical(substitute(i), quote(top)) && all(i)) stop("unexpected [ in .pr_facet")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(fn))
  d <- data.frame(Rank = rep(1:5, 2L), Score = 1:10, Label = letters[1:10],
    Group = factor(rep(c("a", "b"), each = 5L)), IsTop = TRUE)
  run <- function(f, d) f(d, "red", "grey50", 1, 1, "Ranks", "Score", 11, 2)
  got <- run(fn, d)
  expect_identical(got$layers[[2L]]$data, got$data)
  d$IsTop[c(5L, 10L)] <- FALSE
  expect_identical(run(fn, d)$layers[[2L]]$data$Label, d$Label[d$IsTop])
})

test_that("large capped constant rankings keep ties in input order without sorting", {
  x <- setNames(rep(1, 30000L), rev(sprintf("gene%05d", seq_len(30000L))))
  fn <- PlotRank
  env <- new.env(parent = environment(fn))
  for (name in c("order", "sort")) env[[name]] <- function(...)
    stop("reordered tied scores")
  environment(fn) <- env
  out <- fn(x, max_show = 20, clean_names = FALSE, return_type = "data")
  expect_identical(out$Label, names(x)[seq_len(20L)])
  expect_identical(unname(out$Score), rep(1, 20L))
})

test_that("a leading tied maximum supplies capped ranks without sorting mixed scores", {
  scores <- c(rep(10, 20L), rep(c(4, 10, 3, 2), 2500L))
  x <- setNames(scores, sprintf("gene%05d", seq_along(scores)))
  fn <- PlotRank
  env <- new.env(parent = environment(fn))
  env$order <- env$sort <- function(...) stop("sorted a known maximum prefix")
  environment(fn) <- env

  out <- fn(x, max_show = 20L, clean_names = FALSE, return_type = "data")
  expect_identical(out$Label, names(x)[1:20])
  expect_identical(unname(out$Score), rep(10, 20L))
})

test_that("rank parses default datetime and duration groups without scanning rows per group", {
  fn <- .pr_parse
  environment(fn) <- list2env(list(`==` = function(e1, e2) {
    if (identical(substitute(e1), quote(data[[group_col]])) && !is.na(e2)) stop("scanned a time group")
    base::`==`(e1, e2)
  }), parent = environment(fn))
  for (groups in list(as.POSIXct("2026-01-01", tz = "UTC") + c(60, 0, 60, NA, 0),
                     as.POSIXlt(as.POSIXct("2026-01-01", tz = "UTC") + c(60, 0, 60, NA, 0)),
                     as.difftime(c(60, 0, 60, NA, 0), units = "mins"))) {
    d <- data.frame(cell_type = groups, gene = letters[1:5], score = seq_len(5L))
    parsed <- fn(d, "cell_type", "gene", "score", NULL)
    expect_identical(names(parsed)[1:2], as.character(groups[c(1L, 2L)]))
    got <- PlotRank(d, value_col = "score", return_type = "data")
    expect_identical(levels(got$Group), as.character(groups[c(1L, 2L)]))
    expect_identical(got$Label, c("c", "a", "e", "b"))
  }
})

test_that("Keep existing stable descending rank orders", {
  x <- setNames(rep(seq(6000, 1), each = 2L), sprintf("v%05d", 1:12000))
  plot <- PlotRank
  environment(plot) <- list2env(list(sort = function(...) stop("sorted descending scores"),
    order = function(...) stop("ordered descending scores")), parent = environment(plot))
  actual <- plot(x, max_show = 77L, clean_names = FALSE, return_type = "data")
  expect_identical(actual$Label, names(x)[1:77])
  expect_identical(unname(actual$Score), unname(x[1:77]))
})

test_that("Keep ordinary alphanumeric ranked labels without normalization", {
  x <- setNames(seq_len(201L), paste0("Gene", seq_len(201L)))
  f <- PlotRank
  environment(f) <- list2env(list(sub = function(pattern, replacement, x, ...) {
    if (length(x) == 200L && all(startsWith(x, "Gene"))) stop("ran cleanup for already clean labels")
    base::sub(pattern, replacement, x, ...)
  }), parent = environment(f))
  actual <- f(x, clean_names = TRUE, return_type = "data")
  expect_identical(actual$Label, rev(names(x))[-201L])
})

test_that("Mixed rank labels clean only the exceptional names", {
  labels <- paste0("Gene", seq_len(160L))
  labels[2:3] <- c("HALLMARK_A_B", "KEGG_C_D(4g)")
  scores <- setNames(rev(seq_along(labels)), labels)
  f <- PlotRank
  environment(f) <- list2env(list(gsub = function(pattern, replacement, x, ...) {
    if (identical(pattern, "_") && length(x) > 2L) stop("cleaned unaffected rank labels")
    base::gsub(pattern, replacement, x, ...)
  }), parent = environment(f))
  d <- f(scores, max_show = length(scores), return_type = "data")
  labels[2:3] <- c("A B", "C D")
  expect_identical(as.character(d$Label), labels)
})

test_that("Repeated ranked pathway labels preserve all rows after shared cleaning", {
  labels <- rep(c("REACTOME_GENE_A(3g)", "KEGG_GENE_B(+)"), 768L)
  x <- stats::setNames(as.double(seq_along(labels)), labels)
  run <- function(fn) fn(x, top_n = 0, max_show = length(x), return_type = "data")
  f <- PlotRank
  environment(f) <- list2env(list(sub = function(pattern, replacement, x, ...) {
    if (length(x) > 1024L && identical(substitute(x), quote(labels)))
      stop("cleaned each repeated ranked pathway label")
    base::sub(pattern, replacement, x, ...)
  }), parent = environment(f))
  expect_identical(run(f), run(PlotRank))
  expect_identical(head(run(PlotRank)$Label, 2L), c("GENE B", "GENE A"))
})

test_that("A single occupied rank panel keeps unused factor levels", {
  n <- 1200L
  d <- data.frame(group = factor(rep("shown", n), c("unused", "shown", "empty")),
                  label = paste0("gene", seq_len(n)), score = seq_len(n))
  run <- function() .pr_parse(d, "group", "label", "score", NULL)
  want <- run()
  locations <- vctrs::vec_group_loc
  local_mocked_bindings(vec_group_loc = function(x, ...) {
    if (length(x) == n) stop("grouped all rows of one occupied rank panel")
    locations(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), want)
  expect_identical(names(want), levels(d$group))
  expect_length(want$shown, n)
})

test_that("Native Date rank panels retain their first-seen labels and scores", {
  day <- as.Date("2024-01-01") + rep(c(10, 3, NA, 2), 450L)
  d <- data.frame(g = day, label = paste0("feature", seq_along(day)), score = seq_along(day))
  f <- .pr_parse
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(grouping)) && identical(class(x), "Date"))
      stop("discovered Date panel keys separately from their row locations")
    base::unique(x, ...)
  }), parent = environment(f))
  want <- .pr_parse(d, "g", "label", "score", NULL)
  expect_identical(f(d, "g", "label", "score", NULL), want)
  expect_identical(names(want), as.character(unique(day)))
})

test_that("Rank panels with automatic row names retain their full output shape", {
  d <- matrix(seq_len(1280L), nrow = 160L, dimnames = list(NULL, paste0("panel", 1:8)))
  inputs <- list(d, structure(d + 0.125, dimnames = dimnames(d)))
  f <- PlotRank
  environment(f) <- list2env(list(do.call = function(what, args, ...) {
    if (identical(what, base::rbind) && identical(substitute(args), quote(all_df)))
      stop("bound ranked panels with automatic row names")
    base::do.call(what, args, ...)
  }), parent = environment(f))
  for (x in inputs) {
    draw <- function(fn) fn(x, top_n = 5L, max_show = 32L, return_type = "data")
    expect_identical(draw(f), draw(PlotRank))
  }
})

test_that("One ordinary rank group keeps its score storage and feature names", {
  d <- data.frame(group = rep(c(-0, 0), 800L), feature = sprintf("s%04d", seq_len(1600L)),
                  score = seq_len(1600L))
  run <- function() .pr_parse(d, "group", "feature", "score", NULL)
  expected <- run()
  original <- vctrs::vec_group_loc
  local_mocked_bindings(vec_group_loc = function(x, ...) {
    if (identical(x, d$group)) stop("grouped an ordinary constant rank key")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), expected)
  expect_identical(expected[[1L]], stats::setNames(d$score, d$feature))
})

test_that("Identical rank labels need no table lookup after cleanup", {
  x <- stats::setNames(seq_len(1300L), rep.int("HALLMARK_A_pathway (15g)", 1300L))
  f <- PlotRank
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(labels)) && length(x) > 1000L && length(table) == 1L)
      stop("matched an identical clean rank label")
    base::match(x, table, ...)
  }), parent = environment(f))
  run <- function(fn) fn(x, max_show = length(x), return_type = "data")
  expect_identical(run(f), run(PlotRank))
})

test_that("Ranked scores in one long textual group use the original positions", {
  n <- 1400L
  d <- data.frame(cell_type = rep.int("one group", n), gene = paste0("g", seq_len(n)), importance = seq_len(n))
  run <- function() PlotRank(d, max_show = 8L, return_type = "data")
  want <- run()
  original <- vctrs::vec_group_loc
  local_mocked_bindings(vec_group_loc = function(x, ...) {
    if (identical(substitute(x), quote(grouping))) stop("grouped every copy of one rank label")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), want)
})

test_that("Unique ordered rank factor groups use their one stored row position", {
  n <- 1120L
  d <- data.frame(cell_type = factor(seq.int(1L, 2L * n, by = 2L), levels = seq_len(2L * n)),
                  gene = paste0("name", seq_len(n)), importance = seq_len(n))
  run <- function() PlotRank(d, max_show = 1L, return_type = "data")
  want <- run()
  original <- vctrs::vec_group_loc
  local_mocked_bindings(vec_group_loc = function(x, ...) {
    if (identical(substitute(x), quote(raw_codes))) stop("hashed strictly ordered rank group codes")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), want)
})

test_that("Complete tied rank series keeps its input order without sorting", {
  count <- 8400L
  x <- stats::setNames(rep.int(2.5, count), paste0("term", seq_len(count)))
  f <- PlotRank
  environment(f) <- list2env(list(sort = function(x, ...) {
    if (identical(substitute(x), quote(scores))) stop("sorted a complete tied rank series")
    base::sort(x, ...)
  }), parent = environment(f))
  ranked <- f(x, max_show = count, top_n = 5L, return_type = "data")
  expect_identical(ranked, PlotRank(x, max_show = count, top_n = 5L, return_type = "data"))
  expect_identical(nrow(ranked), count)
})

test_that("A repeated descriptive rank label is normalized once and restored in order", {
  n <- 1500L
  x <- stats::setNames(seq_len(n), rep.int("HALLMARK_A_pathway (15g)", n))
  f <- PlotRank
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(labels)) && length(x) == n)
      stop("hashed a uniform rank label")
    base::unique(x, ...)
  }), parent = environment(f))
  draw <- function(fn) fn(x, max_show = n, return_type = "data")
  expect_identical(draw(f), draw(PlotRank))
})

test_that("Small top selections from large integer scores keep the original sort result", {
  n <- 65536L
  x <- setNames(as.integer((as.double(seq_len(n)) * 5179) %% n), paste0("value", seq_len(n)))
  f <- PlotRank
  environment(f) <- list2env(list(order = function(x, ...) {
    if (is.integer(x) && length(x) == n && identical(substitute(x), quote(scores)))
      stop("ordered every integer rank score")
    base::order(x, ...)
  }), parent = environment(f))
  draw <- function(fn) fn(x, top_n = 4L, max_show = 10L, return_type = "data")
  expect_identical(draw(f), draw(PlotRank))
})

test_that("Decreasing rank group codes preserve declared group order", {
  n <- 1120L
  labels <- sprintf("g%04d", seq_len(2L * n))
  d <- data.frame(g = structure(seq.int(2L * n, 2L, by = -2L), levels = labels, class = "factor"),
                  item = sprintf("k%04d", seq_len(n)), value = seq_len(n) / 2)
  run <- function() .pr_parse(d, "g", "item", "value", groups = NULL)
  expected <- run()
  groups <- vctrs::vec_group_loc
  testthat::local_mocked_bindings(vec_group_loc = function(x, ...) {
    if (identical(substitute(x), quote(raw_codes))) stop("hashed decreasing distinct rank factor positions")
    groups(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), expected)
})

test_that("Grouped ranks reuse consecutive locations for repeated sorted values", {
  d <- data.frame(g = rep(c(-4, 0, 1, 7, 18), c(400L, 500L, 210L, 90L, 480L)),
                  item = sprintf("item%04d", seq_len(1680L)), score = seq(1, 10, length.out = 1680L))
  run <- function() .pr_parse(d, "g", "item", "score", groups = NULL)
  reference <- run()
  group <- vctrs::vec_group_loc
  testthat::local_mocked_bindings(vec_group_loc = function(x, ...) {
    if ("vec_run_sizes" %in% getNamespaceExports("vctrs") &&
        identical(substitute(x), quote(grouping))) stop("hashed all consecutive rank group rows")
    group(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), reference)
})

test_that("Descending numeric rank facets retain their observed groups", {
  n <- 1360L
  d <- data.frame(group = rep(c(3, 1.5, -.25, -3), each = n / 4L),
                  name = paste0("feature", seq_len(n)), value = seq_len(n))
  run <- function() .pr_parse(d, "group", "name", "value", NULL)
  want <- run()
  locate <- vctrs::vec_group_loc
  testthat::local_mocked_bindings(vec_group_loc = function(x, ...) {
    if (identical(substitute(x), quote(grouping))) stop("hashed descending numeric rank facets")
    locate(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), want)
})

test_that("Top ascending rank ties keep their earlier row labels", {
  scores <- setNames(rep(c(-8.5, -.1, .75, 1.5, 7), c(4000, 2000, 2700, 4000, 12)),
                     paste0("r", seq_len(12712L)))
  n <- 19L
  fn <- PlotRank
  environment(fn) <- list2env(list(order = function(...) {
    args <- as.list(substitute(list(...)))[-1L]
    if (length(args) && identical(args[[1L]], quote(scores))) stop("sorted the full tied rank series")
    base::order(...)
  }), parent = environment(fn))
  expected <- base::order(scores, decreasing = TRUE, method = "radix")[seq_len(n)]
  out <- fn(scores, max_show = n, top_n = 4L, clean_names = FALSE, return_type = "data")
  expect_identical(out$Label, names(scores)[expected])
  expect_identical(unname(out$Score), unname(scores[expected]))
})

test_that("Repeated ordered rank groups preserve displayed factor order and unused levels", {
  g <- ordered(rep(c("z", "m", "b"), c(750L, 420L, 610L)),
               levels = c("b", "unused", "m", "z"))
  d <- data.frame(group = g, name = paste0("f", seq_along(g)), value = seq_along(g))
  run <- function() PlotRank(d, group_col = "group", name_col = "name", value_col = "value", max_show = 9L, return_type = "data")
  expected <- run()
  locs <- vctrs::vec_group_loc
  local_mocked_bindings(vec_group_loc = function(x, ...) {
    if (identical(substitute(x), quote(raw_codes)) && length(x) == nrow(d))
      stop("hashed every repeated ordered factor rank group")
    locs(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), expected)
})

test_that("Repeated rank calendar groups retain their exact observed rows", {
  t <- as.POSIXct(rep(c(400L, 7L, -4810L), c(450L, 640L, 600L)),
                  origin = "1970-01-01", tz = "Pacific/Auckland")
  d <- data.frame(group = t, name = paste0("feature", seq_along(t)), value = seq_along(t))
  run <- function() PlotRank(d, group_col = "group", name_col = "name", value_col = "value", max_show = 7L, return_type = "data")
  expected <- run()
  locs <- vctrs::vec_group_loc
  local_mocked_bindings(vec_group_loc = function(x, ...) {
    if (identical(substitute(x), quote(grouping)) && inherits(x, "POSIXct") && length(x) == nrow(d))
      stop("hashed every ordered rank calendar group")
    locs(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), expected)
})

test_that("Contiguous text rank groups retain observation order", {
  labels <- c("second", "first", "\u00e9")
  g <- rep(labels, c(530L, 520L, 400L))
  d <- data.frame(group = g, feature = paste0("f", seq_along(g)), score = seq_along(g))
  draw <- function() .pr_parse(d, "group", "feature", "score", NULL)
  want <- draw()
  expect_identical(names(want), labels)
  locate <- vctrs::vec_group_loc
  local_mocked_bindings(vec_group_loc = function(x, ...) {
    if (identical(x, g)) stop("hashed every contiguous text rank row")
    locate(x, ...)
  }, .package = "vctrs")
  expect_identical(draw(), want)
})

test_that("Ordered duration rank groups preserve units and rows", {
  elapsed <- as.difftime(rep(c(-2.5, 3, 6.75), c(540L, 480L, 400L)), units = "hours")
  inputs <- list(elapsed, rev(elapsed))
  draw <- function(x) {
    d <- data.frame(g = x, feature = paste0("x", seq_along(x)), score = seq_along(x))
    .pr_parse(d, "g", "feature", "score", NULL)
  }
  expected <- lapply(inputs, draw)
  expect_identical(names(expected[[1L]]), as.character(unique(elapsed)))
  locate <- vctrs::vec_group_loc
  local_mocked_bindings(vec_group_loc = function(x, ...) {
    if (inherits(x, "difftime") && length(x) == length(elapsed))
      stop("hashed all ordered duration rank rows")
    locate(x, ...)
  }, .package = "vctrs")
  expect_identical(lapply(inputs, draw), expected)
})

test_that("Many native matrix rank facets assemble into one table", {
  d <- matrix(rep(c(2L, 1L, 8L, NA_integer_, 8L, 3L), 63L), nrow = 6L,
              dimnames = list(NULL, paste0("panel", 1:63)))
  f <- PlotRank
  environment(f) <- list2env(list(data.frame = function(...) {
    if ("Group" %in% names(list(...))) stop("built a separate data frame for each matrix rank group")
    base::data.frame(...)
  }), parent = environment(f))
  for (mode in c("none", "group", "top_n")) {
    run <- function(fn) fn(d, max_show = 4L, top_n = 2L, value_scale = mode, return_type = "data")
    expect_identical(run(f), run(PlotRank))
  }
})

test_that("Monotone rank sources use their complete endpoint ranges", {
  x <- setNames(seq_len(1530L) * 1.25, paste0("f", seq_len(1530L)))
  f <- PlotRank
  environment(f) <- list2env(list(min = function(..., na.rm = FALSE) {
    args <- as.list(substitute(list(...)))[-1L]
    if (length(args) && identical(args[[1L]], quote(v)))
      stop("scanned all ordered scores for their lower limit")
    base::min(..., na.rm = na.rm)
  }), parent = environment(f))
  draw <- function(fn, v) fn(v, max_show = 10L, top_n = 3L, value_scale = "group", return_type = "data")
  for (v in list(x, rev(x))) expect_identical(draw(f, v), draw(PlotRank, v))
})

test_that("Explicitly aligned rank groups retain their existing order", {
  mat <- matrix(1:80, nrow = 2L, dimnames = list(NULL, paste0("g", 1:40)))
  f <- PlotRank
  environment(f) <- list2env(list(intersect = function(x, y, ...) {
    if (identical(x, y)) stop("intersected an already aligned rank group order")
    base::intersect(x, y, ...)
  }), parent = environment(f))
  run <- function(fn) fn(mat, group_levels = colnames(mat), top_n = 1L, max_show = 2L, return_type = "data")
  expect_identical(run(f), run(PlotRank))
})

test_that("An explicit complete matrix selection keeps native column positions", {
  d <- matrix(seq_len(180L), nrow = 3L, dimnames = list(c("f1", "f2", "f3"), paste0("g", 1:60)))
  f <- .pr_parse
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(selected)) && identical(x, table))
      stop("matched a complete ranked matrix group order")
    base::match(x, table, ...)
  }), parent = environment(f))
  expect_identical(f(d, "group", "item", "value", colnames(d)),
                   .pr_parse(d, "group", "item", "value", NULL))
})

test_that("Ordinary rank matrices validate their common score storage once", {
  m <- matrix(seq_len(600L), ncol = 30L,
              dimnames = list(paste0("feature", 1:20), paste0("group", 1:30)))
  parser <- .pr_parse
  environment(parser) <- list2env(list(inherits = function(x, what, ...) {
    if (is.integer(x) && length(x) == 20L && identical(what, "integer64"))
      stop("validated every rank matrix column separately")
    base::inherits(x, what, ...)
  }), parent = environment(parser))
  for (selected in list(NULL, c("group17", "group2", "group29"))) {
    expect_identical(parser(m, "Group", "Name", "Value", selected),
      .pr_parse(m, "Group", "Name", "Value", selected))
  }
  one <- matrix(1:2, nrow = 1L, dimnames = list(NULL, c("a", "b")))
  expect_identical(parser(one, "Group", "Name", "Value", NULL), list(a = 1L, b = 2L))
})

test_that("Native matrix rank tables allocate only the final group codes", {
  d <- matrix(rep(c(5L, 8L, 1L, NA_integer_, 3L, 2L), 64L), nrow = 6L,
              dimnames = list(NULL, paste0("column", seq_len(64L))))
  groups <- colnames(d)[c(63L, 4L, 31L, 9L)]
  draw <- PlotRank
  environment(draw) <- list2env(list(rep.int = function(x, times) {
    if (is.character(x) && length(x) == 1L && startsWith(x, "column"))
      stop("allocated per row matrix group strings")
    base::rep.int(x, times)
  }), parent = environment(draw))
  for (mode in c("group", "top_n", "none")) {
    expect_identical(draw(d, groups = groups, max_show = 4L, top_n = 2L,
                          value_scale = mode, return_type = "data"),
                     PlotRank(d, groups = groups, max_show = 4L, top_n = 2L,
                              value_scale = mode, return_type = "data"))
  }
})

test_that("Logical rank keys preserve first encounter without grouping every row", {
  n <- 1500L
  d <- data.frame(group = rep(c(TRUE, NA, FALSE), 500L),
                  feature = paste0("gene", seq_len(n)), value = seq_len(n))
  run <- function(data) .pr_parse(data, "group", "feature", "value", groups = NULL)
  data <- list(d, subset(d, !is.na(group)))
  expected <- lapply(data, run)
  locate <- vctrs::vec_group_loc
  local_mocked_bindings(vec_group_loc = function(x, ...) {
    if (is.logical(x) && length(x) >= 1024L) stop("grouped every logical rank row")
    locate(x, ...)
  }, .package = "vctrs")
  expect_identical(lapply(data, run), expected)
})

test_that("Rank identifiers keep logical labels when also used as aesthetics", {
  d <- expand.grid(item = letters[1:3], group = c(TRUE, FALSE), method = c(TRUE, FALSE))
  d$score <- seq_len(nrow(d))
  base <- PlotRankCor(d, "item", "score", "group", "method", show.label = FALSE)
  mapped <- PlotRankCor(d, "item", "score", "group", "method", show.label = FALSE,
                        size_by = "group", alpha_by = "method")
  expect_identical(attr(mapped, "cor_results"), attr(base, "cor_results"))
  expect_identical(mapped$labels$x, base$labels$x)
  expect_identical(mapped$labels$y, base$labels$y)
})

test_that("Uniform rank aesthetics bypass group matching", {
  d <- expand.grid(item = seq_len(600L), method = c("a", "b"))
  d$score <- seq_len(nrow(d))
  d$sizes <- 2
  d$alpha <- 0.5
  native <- vctrs::vec_group_loc
  local_mocked_bindings(vec_group_loc = function(x, ...) {
    if (identical(substitute(x), quote(rank_long[[stat.by]])))
      stop("grouped constant rank aesthetics")
    native(x, ...)
  }, .package = "vctrs")
  p <- PlotRankCor(d, "item", "score", method.by = "method",
                   size_by = "sizes", alpha_by = "alpha", show.label = FALSE)
  expect_identical(p$data$sizes, rep(2, 600L))
  expect_identical(p$data$alpha, rep(0.5, 600L))
})

test_that("Ascending top rank selection reverses distinct higher scores without sorting", {
  scores <- c(rep(1:3, each = 10L), 4:20)
  expect_identical(.top_ascending_rows(scores, 23L), head(order(scores, decreasing = TRUE), 23L))
  f <- .top_ascending_rows
  environment(f) <- list2env(list(order = function(...) stop("sorted strictly ordered higher score rows")),
                            parent = environment(f))
  expect_identical(f(scores, 23L), head(order(scores, decreasing = TRUE), 23L))
})

test_that("Classed group-scaled rank scores are transformed in group vectors", {
  skip_if_not_installed("haven")
  d <- data.frame(group = rep(c("A", "B"), each = 3L), label = rep(letters[1:3], 2L),
                  score = haven::labelled(c(3, 1, 2, 4, 8, 12), label = "score"))
  run <- function(fn) fn(d, group_col = "group", name_col = "label", value_col = "score",
                         value_scale = "group", return_type = "data")
  expected <- run(PlotRank)
  f <- PlotRank
  environment(f) <- list2env(list(mapply = function(...) stop("scaled classed rank scores one row at a time")),
                            parent = environment(f))
  expect_identical(run(f), expected)
  expect_identical(expected$Score, rep(c(1, 0.5, 0), 2L))
})

test_that("Large ascending top rank cutoffs preserve exact stable ties", {
  f <- .top_ascending_rows
  environment(f) <- list2env(list(findInterval = function(x, vec, ...) {
    if (length(vec) >= 8192L) stop("rescanned ascending scores to find the cutoff")
    base::findInterval(x, vec, ...)
  }), parent = environment(f))
  base <- rep(seq_len(3000L), each = 5L)
  for (scores in list(base, c(-Inf, as.double(base), Inf, Inf), rep.int(0, 15000L))) {
    for (n in c(1L, 9L, 23L)) {
      expect_equal(f(scores, n), head(order(scores, decreasing = TRUE, method = "radix"), n))
    }
  }
})

test_that("Rank point aesthetics keep the feature's original logical keys and labels", {
  d <- expand.grid(item = c(TRUE, FALSE), g = letters[1:2], method = c("A", "B"))
  d$score <- seq_len(nrow(d))
  expected <- PlotRankCor(d, "item", "score", "g", "method", show.label = TRUE)
  out <- PlotRankCor(d, "item", "score", "g", "method", show.label = TRUE,
                    size_by = "item", alpha_by = "item")
  expect_identical(out$data$item, expected$data$item)
  expect_identical(ggplot2::layer_data(out, 3L)$label, ggplot2::layer_data(expected, 3L)$label)
  expect_identical(out$scales$get_scales("size")$name, "item")
  expect_identical(out$scales$get_scales("alpha")$name, "item")
})

test_that("Rank label cleaning only sends possible score suffixes to its pattern", {
  labels <- c("HALLMARK_FOO", "HALLMARK_BAR(3g)(-)", "KEGG_BAZ(+)",
              "WP_TEST(1g) ", "PID_C(2g)\n", "REACTOME_LAST_")
  ranks <- setNames(seq_along(labels), labels)
  run <- function(fn) fn(ranks, return_type = "data", max_show = length(labels))
  expected <- run(PlotRank)
  f <- PlotRank
  environment(f) <- list2env(list(sub = function(pattern, replacement, x, ...) {
    if (grepl("d+g", pattern, fixed = TRUE) && any(!endsWith(x, ")")))
      stop("tested rank labels that cannot have a suffix")
    base::sub(pattern, replacement, x, ...)
  }), parent = environment(f))
  expect_identical(run(f), expected)
})

test_that("An untied ordered top cutoff uses its immediate neighbours", {
  scores <- seq_len(10000L)
  f <- .top_ascending_rows
  environment(f) <- list2env(list(floor = function(...) stop("searched past an untied rank")),
                             parent = environment(f))
  expect_identical(f(scores, 17L), seq.int(10000L, by = -1L, length.out = 17L))
  expect_identical(f(scores, 1L), 10000L)
})

test_that("All-missing score groups can be dropped without a rank mask", {
  input <- cbind(empty = rep(c(NA_real_, NaN), 800L), observed = seq_len(1600L))
  rownames(input) <- paste0("item", seq_len(nrow(input)))
  fn <- PlotRank
  environment(fn) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(v)) && length(x) == 1600L)
      stop("masked every value of an empty rank group")
    base::is.na(x)
  }), parent = environment(fn))
  expect_identical(fn(input, return_type = "data"), PlotRank(input, return_type = "data"))
  expect_error(fn(input[, "empty", drop = FALSE], return_type = "data"), "No valid scores remain")
})

test_that("Complete logical chart groups do not compare every value to each key", {
  d <- data.frame(group = rep(c(TRUE, FALSE, FALSE), 480L),
                  label = paste0("f", seq_len(1440L)), score = as.double(seq_len(1440L)))
  parse <- .pr_parse
  environment(parse) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(if (is.na(key)) is.na(grouping) else grouping == key)) &&
        length(x) == nrow(d)) stop("recomputed complete rank group comparisons")
    base::which(x, ...)
  }), parent = environment(parse))
  expect_identical(parse(d, "group", "label", "score", NULL),
                   .pr_parse(d, "group", "label", "score", NULL))
})

test_that("Rank label cleanup applies exact prefix rules only to possible database labels", {
  x <- stats::setNames(1800:1, paste0("Feature_", 1:1800))
  names(x)[2:4] <- c(" HALLMARK_KEGG_Signal(2g)", "WP_Immune", "simple_name")
  run <- function(fn) fn(x, max_show = length(x), clean_names = TRUE)$data$Label
  reference <- run(PlotRank)
  fn <- PlotRank
  environment(fn) <- list2env(list(sub = function(pattern, replacement, x, ...) {
    if (grepl("HALLMARK", pattern, fixed = TRUE) && length(x) > 1000L)
      stop("replaced prefixes on every rank label")
    base::sub(pattern, replacement, x, ...)
  }), parent = environment(fn))
  expect_identical(run(fn), reference)
  expect_identical(reference[2:4], c("Signal", "Immune", "simple name"))
})

test_that("Ranking repeated maxima keeps the earliest tied input rows", {
  scores <- stats::setNames(rep_len(c(1L, 9L, 3L, 2L, 9L, 7L), 9000L),
                            sprintf("row%d", 1:9000))
  f <- PlotRank
  environment(f) <- list2env(list(order = function(...) {
    if (identical(as.list(substitute(list(...)))[[2L]], quote(scores)))
      stop("ordered the entire vector of tied maxima")
    base::order(...)
  }), parent = environment(f))
  run <- function(fn) fn(scores, max_show = 12L, return_type = "data")
  out <- run(f)
  expect_identical(out, run(PlotRank))
  expect_identical(out$Label, names(scores)[head(which(scores == 9L), 12L)])
})

test_that("Top selections above a tied cutoff read their score subset once", {
  x <- rep(seq_len(4500L), each = 3L)
  n <- 75L
  f <- .top_ascending_rows
  reads <- 0L
  environment(f) <- list2env(list(`[` = function(x, i, ...) {
    if (!missing(i) && identical(substitute(i), quote(higher))) {
      reads <<- reads + 1L
      if (reads > 1L) stop("copied the higher ranking scores twice")
    }
    base::`[`(x, i, ...)
  }), parent = environment(f))
  expect_identical(f(x, n), order(x, decreasing = TRUE, method = "radix")[seq_len(n)])
  expect_identical(reads, 1L)
})

test_that("Rank panels diagnose packed grouping columns by their name", {
  d <- data.frame(gene = c("A", "B", "C"), importance = 3:1)
  d$method <- I(matrix(c("g1", "g2", "g1", "x", "y", "z"), ncol = 2L))
  expect_error(PlotRank(d, group_col = "method", return_type = "data"),
               "Grouping column 'method' must be one-dimensional")
})

test_that("Ranking detects all-missing logical scores without a full mask", {
  x <- stats::setNames(rep(NA, 1500L), paste0("feature", seq_len(1500L)))
  f <- .pr_parse
  environment(f) <- list2env(list(is.na = function(x) {
    if (is.logical(x) && length(x) > 1024L) stop("allocated a ranking score missingness mask")
    base::is.na(x)
  }), parent = environment(f))
  d <- data.frame(name = names(x), value = unname(x))
  expect_identical(f(d, "group", "name", "value", NULL),
                   .pr_parse(d, "group", "name", "value", NULL))
  d$value[10L] <- TRUE
  expect_error(f(d, "group", "name", "value", NULL), "real numeric values")
})

test_that("Tied top ranks reuse the full range computed for group scaling", {
  scores <- stats::setNames(c(rep(9, 20), rep(c(1, 5, 3, 8, 4), 1840L)), paste0("g", seq_len(9220L)))
  f <- PlotRank
  scans <- 0L
  environment(f) <- list2env(list(max = function(..., na.rm = FALSE) {
    x <- list(...)
    if (length(x) == 1L && length(x[[1L]]) == length(scores)) {
      scans <<- scans + 1L
      if (scans > 1L) stop("rescanned the top ranking score after group bounds")
    }
    base::max(..., na.rm = na.rm)
  }), parent = environment(f))
  run <- function(fn) fn(scores, max_show = 5L, value_scale = "group", return_type = "data")
  expect_identical(run(f), run(PlotRank))
  expect_identical(scans, 1L)
})

test_that("A tied upper rank block needs no sorting or score copy", {
  scores <- c(seq_len(10000L), rep.int(15000L, 90L), rep.int(20000L, 90L))
  n <- 125L
  f <- .top_ascending_rows
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(scores)) && identical(substitute(i), quote(higher)))
      stop("copied tied upper rank scores")
    base::`[`(x, i, ...)
  }), parent = environment(f))
  expect_identical(f(scores, n), head(order(scores, decreasing = TRUE), n))
  expect_identical(f(scores, 40L), head(order(scores, decreasing = TRUE), 40L))
})

test_that("Constant calendar rank groups need no positional run dictionary", {
  instant <- as.POSIXct("2024-06-01 12:00:00", tz = "America/New_York")
  d <- data.frame(g = rep(instant, 1700L), name = sprintf("row_%04d", seq_len(1700L)), score = seq_len(1700L))
  expected <- .pr_parse(d, "g", "name", "score", NULL)
  native <- vctrs::vec_run_sizes
  local_mocked_bindings(vec_run_sizes = function(x, ...) {
    if (identical(x, unclass(d$g))) stop("grouped every constant calendar rank row")
    native(x, ...)
  }, .package = "vctrs")
  expect_identical(.pr_parse(d, "g", "name", "score", NULL), expected)
  expect_length(expected, 1L)
  d$g[850L] <- d$g[850L] + 86400
  expect_length(.pr_parse(d, "g", "name", "score", NULL), 2L)
})

test_that("Descending rank factor groups reuse their signed order keys", {
  n <- 1500L
  d <- data.frame(group = ordered(rep(c("C", "B", "A"), each = n / 3L), levels = LETTERS[1:4]),
                  name = sprintf("x%04d", seq_len(n)), value = seq_len(n))
  f <- .pr_parse
  passes <- 0L
  environment(f) <- list2env(list("-" = function(e1, e2) {
    if (missing(e2) && identical(substitute(e1), quote(raw_codes))) passes <<- passes + 1L
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  }), parent = environment(f))
  expect_identical(f(d, "group", "name", "value", NULL), .pr_parse(d, "group", "name", "value", NULL))
  expect_identical(passes, 1L)
})

test_that("Constant rank scores reuse their established scaled range", {
  scores <- stats::setNames(rep(2.5, 8195L), paste0("g", seq_len(8195L)))
  f <- PlotRank
  environment(f) <- list2env(list(is.unsorted = function(x, ...) {
    if (identical(substitute(x), quote(scores)) && length(x) == 8195L)
      stop("rescanned tied scores after obtaining their constant range")
    base::is.unsorted(x, ...)
  }), parent = environment(f))
  run <- function(fn) fn(scores, max_show = 8L, value_scale = "group", return_type = "data")
  expect_identical(run(f), run(PlotRank))
})

test_that("Large rank candidates use a partial threshold sample", {

  n <- 16000L
  scores <- withr::with_seed(701L, stats::setNames(sample(seq_len(n)) / n, sprintf("row%05d", seq_len(n))))
  f <- PlotRank
  environment(f) <- list2env(list(sort = function(x, ...) {
    if (identical(substitute(x), quote(probe)) && length(x) == 1024L)
      stop("fully sorted the rank threshold sample")
    base::sort(x, ...)
  }), parent = environment(f))
  draw <- function(fn) fn(scores, max_show = 18L)$data
  expect_identical(draw(f), draw(PlotRank))

})

test_that("A descending group range also establishes the order of its top ranks", {
  n <- 8400L
  down <- stats::setNames(rep(seq.int(n / 2L, 1L), each = 2L), sprintf("d%05d", seq_len(n)))
  up <- stats::setNames(seq_len(n), sprintf("u%05d", seq_len(n)))
  d <- data.frame(group = rep(c("descending", "ascending"), each = n),
                  feature = c(names(down), names(up)), score = c(unname(down), unname(up)))
  f <- PlotRank
  scans <- 0L
  environment(f) <- list2env(list("-" = function(e1, e2) {
    expr <- substitute(e1)
    if (missing(e2) && (identical(expr, quote(v)) || identical(expr, quote(scores))) &&
        length(e1) == n) {
      scans <<- scans + 1L
      if (scans > 1L) stop("rechecked descending rank order after obtaining the group range")
    }
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  }), parent = environment(f))
  run <- function(fn) fn(d, group_col = "group", name_col = "feature", value_col = "score",
                         max_show = 11L, value_scale = "group", return_type = "data")
  out <- run(f)
  expect_identical(out, run(PlotRank))
  expect_identical(scans, 1L)
  expect_identical(out$Label[out$Group == "descending"], head(names(down), 11L))
})

test_that("An isolated ascending rank cutoff uses its current index", {
  f <- .top_ascending_rows
  environment(f) <- list2env(list("findInterval" = function(x, ...) {
    if (identical(substitute(x), quote(cutoff))) stop("performed redundant work")
    base::"findInterval"(x, ...)
  }), parent = environment(f))
  scores <- c(rep(-1L, 20L), seq_len(100L), rep(101L, 5L))
  n <- 8L
  expect_identical(f(scores, n), head(order(scores, decreasing = TRUE), n))
})

test_that("Omit missing-index scans for complete rank matrices", {
  f <- .pr_parse
  environment(f) <- list2env(list("anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(indices))) stop("unnecessary anyNA call")
    base::`anyNA`(x, ...)
  }), parent = environment(f))
  m <- matrix(1:8, 4L, dimnames = list(NULL, c("a", "b")))
  expect_identical(f(m, NULL, NULL, NULL, NULL), list(a = 1:4, b = 5:8))
})

test_that("Reuse the explicit missing rank level mask", {
  f <- .pr_parse
  environment(f) <- list2env(list("is.na" = function(x) {
    if (identical(substitute(x), quote(labels))) {
      scans <<- scans + 1L
      if (scans > 1L) stop("unnecessary duplicate label mask")
    }
    base::is.na(x)
  }), parent = environment(f))
  scans <- 0L
  x <- factor(c("a", "<NA>", NA, "b"), exclude = NULL)
  d <- data.frame(group = x, feature = paste0("id", seq_along(x)), score = seq_along(x))
  run <- function(fn) fn(d, "group", "feature", "score", groups = NULL)
  expect_identical(run(f), run(.pr_parse))
})

test_that("Only look up numeric rank runs for ordered groups", {
  f <- .pr_parse
  environment(f) <- list2env(list("getNamespaceExports" = function(...) stop("unnecessary getNamespaceExports call")), parent = environment(f))
  x <- rep(c(1L, 3L, 2L), 450L)
  d <- data.frame(group = x, feature = paste0("id", seq_along(x)), score = seq_along(x))
  run <- function(fn) fn(d, "group", "feature", "score", groups = NULL)
  expect_identical(run(f), run(.pr_parse))
})

test_that("Locate logical rank groups in a single match call", {
  f <- .pr_parse
  environment(f) <- list2env(list("vapply" = function(x, ...) {
    if (identical(substitute(x), quote(keys))) stop("unnecessary vapply call")
    base::`vapply`(x, ...)
  }), parent = environment(f))
  x <- rep(c(FALSE, TRUE, NA), 400L)
  d <- data.frame(group = x, feature = paste0("id", seq_along(x)), score = seq_along(x))
  run <- function(fn) fn(d, "group", "feature", "score", groups = NULL)
  expect_identical(run(f), run(.pr_parse))
})

test_that("Keep encounter order for already ordered logical rank keys", {
  f <- .pr_parse
  environment(f) <- list2env(list("order" = function(...) stop("unnecessary order call")), parent = environment(f))
  x <- rep(c(FALSE, TRUE, NA), 400L)
  d <- data.frame(group = x, feature = paste0("id", seq_along(x)), score = seq_along(x))
  run <- function(fn) fn(d, "group", "feature", "score", groups = NULL)
  expect_identical(run(f), run(.pr_parse))
})

test_that("Avoid unused row positions for missing logical rank groups", {
  f <- .pr_parse
  environment(f) <- list2env(list("which" = function(x, ...) {
    if (exists("key", parent.frame(), inherits = FALSE) && is.na(parent.frame()$key)) stop("unnecessary which call")
    base::`which`(x, ...)
  }), parent = environment(f))
  x <- rep(c(NA, TRUE, FALSE), 400L)
  d <- data.frame(group = x, feature = paste0("id", seq_along(x)), score = seq_along(x))
  run <- function(fn) fn(d, "group", "feature", "score", groups = NULL)
  expect_identical(run(f), run(.pr_parse))
})

test_that("Check opposite rank factor endpoints before scanning for constant groups", {
  f <- .pr_parse
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(raw_codes))) stop("unnecessary min call")
    base::`min`(x, ...)
  }), parent = environment(f))
  x <- factor(rep(c("a", "b"), each = 700))
  d <- data.frame(group = x, feature = paste0("id", seq_along(x)), score = seq_along(x))
  run <- function(fn) fn(d, "group", "feature", "score", groups = NULL)
  expect_identical(run(f), run(.pr_parse))
})

test_that("Probe descending rank factor codes before allocating a signed copy", {
  f <- .pr_parse
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(raw_codes))) stop("unnecessary - call")
    base::`-`(x, ...)
  }), parent = environment(f))
  x <- factor(rep(3:1, 500L))
  d <- data.frame(group = x, feature = paste0("id", seq_along(x)), score = seq_along(x))
  run <- function(fn) fn(d, "group", "feature", "score", groups = NULL)
  expect_identical(run(f), run(.pr_parse))
})

test_that("Recognise an ascending cutoff tied through the final score", {
  f <- .top_ascending_rows
  environment(f) <- list2env(list("floor" = function(x, ...) {
    if (identical(substitute(x), quote((last + right) / 2))) stop("unnecessary floor call")
    base::`floor`(x, ...)
  }), parent = environment(f))
  x <- c(1:9000, rep(9100L, 1100L))
  expect_identical(f(x, 120L), head(order(x, decreasing = TRUE), 120L))
})

test_that("Recognise a rank cutoff tied from the start of an ascending series", {
  f <- .top_ascending_rows
  environment(f) <- list2env(list("floor" = function(x, ...) {
    if (identical(substitute(x), quote((left + first) / 2))) stop("unnecessary floor call")
    base::`floor`(x, ...)
  }), parent = environment(f))
  x <- c(rep.int(1L, 10000L), 2:10)
  expect_identical(f(x, 30L), head(order(x, decreasing = TRUE), 30L))
})

test_that("Keep complete native rank sorts without copying the entire result", {
  f <- PlotRank
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(sort(scores, decreasing = TRUE)))) stop("unnecessary [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  values <- setNames(c(2, 5, 3, 1, 2), letters[1:5])
  run <- function(fn) fn(values, max_show = 5L, return_type = "data")
  expect_identical(run(f), run(PlotRank))
})
