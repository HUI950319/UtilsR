rank_cor_data <- function() {
  data.frame(item = rep(letters[1:4], 2), method = rep(c("M1", "M2"), each = 4),
             score = c(4, 3, 2, NA, 3, 1, 2, 4))
}

quiet_rank_cor <- function(data, ...) {
  invisible(utils::capture.output(p <- PlotRankCor(
    data, stat.by = "item", value.by = "score", method.by = "method",
    show.label = FALSE, ...)))
  p
}

rank_cor_group_data <- function(groups = c(1, 2)) {
  data <- expand.grid(item = letters[1:4], group = groups, method = c("M1", "M2"))
  data$score <- c(40, 30, 20, 10, 1, 2, 3, 4, 4, 3, 2, 1, 8, 6, 4, 2)
  data
}

test_that("rank-correlation renders numeric and logical groups as discrete colours", {
  for (groups in list(c(1, 2), c(10L, 20L), c(FALSE, TRUE))) {
    data <- rank_cor_group_data(groups)
    before <- data
    palette <- stats::setNames(c("red", "blue"), as.character(groups))
    p <- quiet_rank_cor(data, group.by = "group", palette = palette)
    built <- ggplot2::ggplot_build(p)
    expect_equal(nrow(built$layout$layout), 2L)
    expect_identical(built$data[[1L]]$colour, unname(palette[as.character(p$data$group)]))
    results <- attr(p, "cor_results")
    expect_equal(results$rho[match(as.character(groups), results$group)], c(1, -1))
    expect_identical(data, before)
  }
})

test_that("rank-correlation keeps close numeric groups separate for statistics and scaling", {
  groups <- c(1, 1 + .Machine$double.eps)
  data <- rank_cor_group_data(groups)
  expect_identical(as.character(groups), c("1", "1"))
  labels <- c("1", "1.1")
  for (ranked in c(TRUE, FALSE)) {
    p <- quiet_rank_cor(data, group.by = "group", use_rank = ranked,
                        scale_x = "minmax", scale_y = "zscore")
    results <- attr(p, "cor_results")
    expect_equal(nrow(results), 2L)
    expect_equal(results$rho[match(labels, results$group)], c(1, -1))
    expect_equal(results$p.value[match(labels, results$group)], c(0, 0))
    for (i in seq_along(groups)) {
      observed <- p$data[as.character(p$data$group) == labels[i], ]
      observed <- observed[match(letters[1:4], observed$item), ]
      x <- data$score[data$group == groups[i] & data$method == "M1"]
      y <- data$score[data$group == groups[i] & data$method == "M2"]
      expected_x <- if (ranked) rank(-x) else (x - min(x)) / diff(range(x))
      expected_y <- if (ranked) rank(-y) else as.numeric(scale(y))
      expect_equal(observed$M1, expected_x)
      expect_equal(observed$M2, expected_y)
    }
  }
})

test_that("rank-correlation group suffixes preserve existing labels and palette keys", {
  data <- rank_cor_group_data(c(1, 1 + .Machine$double.eps))
  extra <- data[data$group == 1, ]
  extra$group <- 1.1
  data <- rbind(data, extra)
  palette <- c("1" = "red", "1.1" = "green", "1.2" = "blue")
  p <- quiet_rank_cor(data, group.by = "group", palette = palette)
  results <- attr(p, "cor_results")
  expect_equal(results$rho[match(c("1", "1.2", "1.1"), results$group)], c(1, -1, 1))
  expect_equal(table(p$data$group), table(rep(names(palette), each = 4L)))
  built <- ggplot2::ggplot_build(p)
  expect_equal(nrow(built$layout$layout), 3L)
  expect_identical(built$data[[1L]]$colour, unname(palette[p$data$group]))

  data <- expand.grid(item = letters[1:4], group = c(NA, "<NA>", "<NA>.1", "<NA>.2"),
                      method = c("M1", "M2"), stringsAsFactors = FALSE)
  data$score <- rep(4:1, 8)
  palette <- c("<NA>" = "red", "<NA>.1" = "blue", "<NA>.2" = "green", "<NA>.3" = "purple")
  p <- quiet_rank_cor(data, group.by = "group", palette = palette)
  expect_identical(sort(unique(p$data$group)), sort(names(palette)))
  expect_equal(attr(p, "cor_results")$rho, rep(1, 4))
  expect_identical(ggplot2::ggplot_build(p)$data[[1L]]$colour, unname(palette[p$data$group]))
})

test_that("rank-correlation shared grouping columns retain numeric values and labels", {
  groups <- c(1, 1 + .Machine$double.eps)
  data <- rank_cor_group_data(groups)
  before <- data
  palette <- c("1" = "red", "1.1" = "blue")
  p <- quiet_rank_cor(data, group.by = "group", size_by = "group", alpha_by = "group",
                      palette = palette)
  expect_identical(sort(p$data$group), rep(groups, each = 4L))
  results <- attr(p, "cor_results")
  expect_equal(results$rho[match(names(palette), results$group)], c(1, -1))
  built <- ggplot2::ggplot_build(p)
  expect_equal(nrow(built$layout$layout), 2L)
  expect_equal(sort(unique(built$data[[1L]]$colour)), sort(unname(palette)))
  expect_equal(sum(is.finite(built$data[[1L]]$size)), 8L)
  expect_equal(sum(is.finite(built$data[[1L]]$alpha)), 8L)
  expect_identical(data, before)

  data$item <- data$group
  data$method <- as.character(data$method)
  data$method[data$method == "M1"] <- "item.1"
  before <- data
  invisible(capture.output(p <- PlotRankCor(data, "item", "score", "item", "method",
                                           palette = palette)))
  expect_identical(p$data$item, groups)
  expect_equal(nrow(attr(p, "cor_results")), 2L)
  built <- ggplot2::ggplot_build(p)
  expect_equal(nrow(built$layout$layout), 2L)
  expect_identical(built$data[[3L]]$label, groups)
  expect_identical(data, before)
})

test_that("rank-correlation group classes keep exact identities and factor order", {
  group_types <- list(as.Date(c("2026-01-01", "2026-01-02")),
                      as.POSIXct("2026-01-01", tz = "UTC") + c(0, 0.25),
                      as.difftime(c(1, 2), units = "days"),
                      ordered(c("z", "a"), levels = c("a", "z", "unused")))
  for (groups in group_types) {
    data <- rank_cor_group_data()
    data$group <- groups[match(data$group, c(1, 2))]
    before <- data
    labels <- make.unique(as.character(groups))
    p <- quiet_rank_cor(data, group.by = "group")
    results <- attr(p, "cor_results")
    expect_equal(results$rho[match(labels, results$group)], c(1, -1))
    built <- ggplot2::ggplot_build(p)
    expect_equal(nrow(built$layout$layout), 2L)
    if (is.factor(groups)) {
      expect_identical(levels(p$data$group), levels(groups))
      expect_s3_class(p$data$group, "ordered")
      expect_identical(as.character(built$layout$layout$group), c("a", "z"))
    } else {
      expect_identical(sort(unique(p$data$group)), sort(labels))
    }
    expect_identical(data, before)
  }

  data <- rank_cor_group_data()
  data$group <- c(NA_real_, NaN)[match(data$group, c(1, 2))]
  p <- quiet_rank_cor(data, group.by = "group")
  results <- attr(p, "cor_results")
  expect_identical(sort(results$group), c("<NA>", "<NA>.1"))
  expect_equal(results$rho[match(c("<NA>", "<NA>.1"), results$group)], c(1, -1))
  expect_equal(nrow(ggplot2::ggplot_build(p)$layout$layout), 2L)
})

test_that("rank-correlation integer64 groups retain their exact labels", {
  skip_if_not_installed("bit64")
  groups <- bit64::as.integer64(c("9007199254740992", "9007199254740993"))
  data <- rank_cor_group_data()
  data$group <- groups[match(data$group, c(1, 2))]
  p <- quiet_rank_cor(data, group.by = "group")
  results <- attr(p, "cor_results")
  expect_equal(results$rho[match(as.character(groups), results$group)], c(1, -1))
  expect_identical(sort(unique(p$data$group)), as.character(groups))
  expect_equal(nrow(ggplot2::ggplot_build(p)$layout$layout), 2L)
})

test_that("missing scores do not acquire ranks or enter correlations", {
  dat <- rank_cor_data()
  p <- quiet_rank_cor(dat)
  expect_true(is.na(p$data$M1[p$data$item == "d"]))
  expected <- stats::cor.test(c(1, 2, 3), c(2, 4, 3), method = "spearman",
                              exact = FALSE)
  expect_equal(attr(p, "cor_results")$rho, unname(expected$estimate))
  expect_equal(attr(p, "cor_results")$p.value, expected$p.value)
  points <- ggplot2::ggplot_build(p)$data[[1L]]
  expect_equal(sum(stats::complete.cases(points[, c("x", "y")])), 3)

  raw <- quiet_rank_cor(dat, use_rank = FALSE, scale_x = "rank")
  expect_true(is.na(raw$data$M1[raw$data$item == "d"]))
  dat$score[dat$method == "M1"] <- NA_real_
  empty <- quiet_rank_cor(dat)
  expect_true(all(is.na(empty$data$M1)))
  expect_true(is.na(attr(empty, "cor_results")$rho))
  expect_true(is.na(attr(empty, "cor_results")$p.value))
})

test_that("the correlations print as a table named after the coefficient", {
  dat <- rank_cor_data()
  run <- function(...) utils::capture.output(p <- PlotRankCor(
    dat, stat.by = "item", value.by = "score", method.by = "method",
    show.label = FALSE, ...))
  out <- run()
  expect_true(any(grepl("^  group +rho +P$", out)))
  expect_false(any(grepl("rho =", out, fixed = TRUE)))
  # Pearson coefficients are r, as in the subtitle
  expect_true(any(grepl("^  group +r +P$", run(use_rank = FALSE))))
})

test_that("a saved rank correlation plot is announced with its size and the file state", {
  # no missing score, whose dropped point ggsave() would warn about
  dat <- rank_cor_data()
  dat$score[is.na(dat$score)] <- 1
  path <- withr::local_tempfile(fileext = ".pdf")
  saved <- function() {
    out <- cli::cli_fmt(utils::capture.output(PlotRankCor(
      dat, stat.by = "item", value.by = "score", method.by = "method",
      show.label = FALSE, filename = path, width = 6, height = 4)))
    gsub("\\s+", " ", paste(cli::ansi_strip(out), collapse = " "))
  }
  first <- saved()
  expect_match(first, "PlotRankCor: the plot has been saved to:", fixed = TRUE)
  expect_match(first, "[6x4 in, new PDF]", fixed = TRUE)
  expect_match(saved(), "[6x4 in, replaced the existing PDF]", fixed = TRUE)
})

test_that("minmax scaling preserves missing values and handles empty ranges", {
  dat <- rank_cor_data()
  dat$score[dat$method == "M1"] <- c(5, 5, NA, NA)
  p <- quiet_rank_cor(dat, use_rank = FALSE, scale_x = "minmax")
  expect_equal(p$data$M1[match(letters[1:4], p$data$item)], c(0, 0, NA, NA))
  dat$score[dat$method == "M1"] <- NA_real_
  expect_warning(p <- quiet_rank_cor(dat, use_rank = FALSE, scale_x = "minmax"), NA)
  expect_true(all(is.na(p$data$M1)))
})

test_that("zscore scaling handles sparse values on either axis", {
  for (axis in c("x", "y")) {
    method <- if (axis == "x") "M1" else "M2"
    scaling <- stats::setNames(list("zscore"), paste0("scale_", axis))
    for (values in list(rep(NA_real_, 4), c(5, NA, NA, NA))) {
      dat <- rank_cor_data()
      dat$score[dat$method == method] <- values
      p <- do.call(quiet_rank_cor, c(list(data = dat, use_rank = FALSE), scaling))
      expect_true(all(is.na(p$data[[method]])))
      expect_true(is.na(attr(p, "cor_results")$rho))
    }
    dat$score[dat$method == method] <- c(5, 5, NA, NA)
    p <- do.call(quiet_rank_cor, c(list(data = dat, use_rank = FALSE), scaling))
    expect_equal(p$data[[method]][match(letters[1:4], p$data$item)], c(0, 0, NA, NA))
  }
})

test_that("ordinary scaling still uses the observed range and sample sd", {
  dat <- rank_cor_data()
  p <- quiet_rank_cor(dat, use_rank = FALSE, scale_x = "minmax", scale_y = "zscore")
  expect_equal(p$data$M1[match(letters[1:4], p$data$item)], c(1, 0.5, 0, NA))
  expect_equal(p$data$M2[match(letters[1:4], p$data$item)], as.numeric(scale(c(3, 1, 2, 4))))
  expect_s3_class(ggplot2::ggplot_build(p), "ggplot_built")
})

test_that("rank-correlation working columns do not replace user identities", {
  data <- rank_cor_data()
  data$score[is.na(data$score)] <- 1
  original <- quiet_rank_cor(data)
  for (name in c(".group", ".plot_val", ".plot_val.item", ".method", ".method.1")) {
    x <- data; names(x)[names(x) == "item"] <- name
    invisible(capture.output(p <- PlotRankCor(x, name, "score", method.by = "method", show.label = FALSE)))
    expect_identical(sort(as.character(p$data[[name]])), letters[1:4])
    expect_equal(attr(p, "cor_results"), attr(original, "cor_results"))
  }
})

test_that("rank-correlation method names do not collide with id or size columns", {
  data <- rank_cor_data(); data$score[is.na(data$score)] <- 1
  reference <- quiet_rank_cor(data)
  data$method[data$method == "M1"] <- "item"
  p <- quiet_rank_cor(data)
  expect_identical(p$data$item, reference$data$item)
  expect_equal(attr(p, "cor_results"), attr(reference, "cor_results"))
  data <- rank_cor_data(); data$score[is.na(data$score)] <- 1
  data$M1 <- rep(10:13, 2)
  p <- quiet_rank_cor(data, size_by = "M1")
  expect_equal(attr(p, "cor_results"), attr(reference, "cor_results"))
  expect_equal(ggplot2::ggplot_build(p)$data[[1]]$x,
               ggplot2::ggplot_build(reference)$data[[1]]$x)
})

test_that("rank-correlation tuple keys keep separator-bearing identities distinct", {
  data <- expand.grid(item = letters[1:4], group = c("G", "H"), method = c("M1", "M2"))
  data$score <- rep(c(4, 1, 3, 2), 4)
  data$weight <- seq_len(nrow(data))
  reference <- quiet_rank_cor(data, group.by = "group", size_by = "weight")
  data$item <- as.character(data$item); data$group <- as.character(data$group)
  data$item[data$group == "G"] <- paste0("x|||", data$item[data$group == "G"])
  data$group[data$group == "H"] <- "x|||H"
  p <- quiet_rank_cor(data, group.by = "group", size_by = "weight")
  expect_equal(nrow(p$data), nrow(reference$data))
  expect_equal(sort(p$data$weight), sort(reference$data$weight))
  expect_equal(attr(p, "cor_results")$rho, attr(reference, "cor_results")$rho)

  # These two distinct tuples have identical pasted text keys.
  data <- data.frame(item = rep(c("a|||b", "a"), 2),
                     group = rep(c("c", "b|||c"), 2),
                     method = rep(c("M1", "M2"), each = 2), score = 1:4, weight = 1:4)
  p <- quiet_rank_cor(data, group.by = "group", size_by = "weight")
  expect_equal(nrow(p$data), 2L)
  expect_equal(sort(p$data$weight), c(2, 3))
})

test_that("rank-correlation tuple keys keep dotted ranks and pairings distinct", {
  data <- expand.grid(item = letters[1:3], group = c("g", "g.m"), method = c("m.x", "x"))
  data$score <- seq_len(nrow(data))
  p <- quiet_rank_cor(data, group.by = "group")
  expect_equal(nrow(p$data), 6L)
  expect_equal(sort(p$data[["m.x"]]), rep(1:3, each = 2))
  expect_equal(sort(p$data$x), rep(1:3, each = 2))
  data <- data.frame(item = rep(c("a.b", "a"), 2), group = rep(c("c", "b.c"), 2),
                     method = rep(c("M1", "M2"), each = 2), score = 1:4)
  p <- quiet_rank_cor(data, group.by = "group")
  expect_equal(nrow(p$data), 2L)
})

test_that("duplicate ranks and approximate Spearman tests retain their contract", {
  data <- data.frame(item = c("a", "a", "b", "c", "d", letters[1:4]),
                     method = rep(c("M1", "M2"), c(5, 4)),
                     score = c(100, 0, 49, 48, 47, 100, 49, 48, 47))
  p <- quiet_rank_cor(data)
  expect_equal(p$data$M1, c(3, 2, 3, 4))
  expected <- stats::cor.test(c(3, 2, 3, 4), 1:4, method = "spearman", exact = FALSE)
  expect_equal(attr(p, "cor_results")$rho, unname(expected$estimate))
  expect_equal(attr(p, "cor_results")$p.value, expected$p.value)
  data <- rank_cor_data(); data$score <- rep(4:1, 2)
  expect_equal(attr(quiet_rank_cor(data), "cor_results")$p.value, 0)
})

test_that("rank-correlation missing groups retain points and valid statistics", {
  data <- rank_cor_data(); data$score <- rep(4:1, 2)
  data$group <- NA_character_
  for (ranked in c(TRUE, FALSE)) {
    p <- quiet_rank_cor(data, group.by = "group", use_rank = ranked, scale_x = "minmax")
    expect_equal(nrow(p$data), 4L)
    expect_equal(attr(p, "cor_results")$rho, 1)
    expect_identical(unique(p$data$group), "<NA>")
  }
  data <- rbind(data, transform(data, group = "<NA>"), transform(data, group = "G"))
  p <- quiet_rank_cor(data, group.by = "group")
  expect_equal(nrow(p$data), 12L)
  expect_equal(length(unique(p$data$group)), 3L)
  expect_equal(attr(p, "cor_results")$rho, rep(1, 3))
  expect_s3_class(ggplot2::ggplot_build(p), "ggplot_built")
})

test_that("rank-correlation handles explicit NA factor levels and rejects missing methods", {
  data <- rank_cor_data(); data$score <- rep(4:1, 2)
  data$group <- factor(rep(NA_character_, nrow(data)), exclude = NULL)
  p <- quiet_rank_cor(data, group.by = "group")
  expect_equal(attr(p, "cor_results")$rho, 1)
  data$method[1] <- NA_character_
  expect_error(quiet_rank_cor(data), "method.by.*missing|missing.*method.by")
})

test_that("rank-correlation labelled scores respect declared missing values", {
  skip_if_not_installed("haven")
  data <- rank_cor_data()
  data$score <- c(4, 3, 2, 99, 3, 1, 2, 4)
  data$score <- haven::labelled_spss(data$score, labels = c(missing = 99), na_values = 99)
  p <- quiet_rank_cor(data)
  expect_true(is.na(p$data$M1[p$data$item == "d"]))
  expect_equal(attr(p, "cor_results")$rho, 0.5)
  reference <- rank_cor_data()
  expect_equal(attr(p, "cor_results"), attr(quiet_rank_cor(reference), "cor_results"))
  p <- quiet_rank_cor(data, use_rank = FALSE)
  expect_true(is.na(p$data$M1[p$data$item == "d"]))
})

test_that("rank-correlation normalizes data-frame subclasses without changing inputs", {
  skip_if_not_installed("dplyr")
  data <- rank_cor_data()
  expected <- quiet_rank_cor(data)
  for (x in list(dplyr::group_by(data, method), dplyr::rowwise(data))) {
    before <- x
    p <- quiet_rank_cor(x)
    expect_equal(p$data, expected$data)
    expect_identical(x, before)
  }
})

test_that("rank-correlation integer64 scores keep missing values and close ranks", {
  skip_if_not_installed("bit64")
  data <- rank_cor_data()
  data$score <- bit64::as.integer64(c("9007199254740996", "9007199254740995", "9007199254740994", NA,
                                    "9007199254740995", "9007199254740993", "9007199254740994", "9007199254740996"))
  p <- quiet_rank_cor(data)
  expect_equal(p$data$M1, c(1, 2, 3, NaN))
  expect_equal(p$data$M2, c(2, 4, 3, 1))
  expect_equal(attr(p, "cor_results")$rho, 0.5)
  expect_error(quiet_rank_cor(data, use_rank = FALSE), "integer64.*precision|precision.*integer64")
})

test_that("rank-correlation validates data and scalar column selectors", {
  data <- rank_cor_data()
  expect_error(quiet_rank_cor(as.list(data)), "data.*data.frame")
  expect_error(quiet_rank_cor(data[FALSE, ]), "observation")
  names(data)[3] <- "item"
  expect_error(quiet_rank_cor(data), "unique.*column names")
  data <- rank_cor_data()
  for (arg in c("stat.by", "value.by", "method.by", "group.by", "size_by", "alpha_by")) {
    args <- list(data = data, stat.by = "item", value.by = "score", method.by = "method")
    for (bad in list(character(), c("item", "score"), NA_character_, "")) {
      args[[arg]] <- bad
      expect_error(do.call(PlotRankCor, args), paste0(arg, ".*single.*column name"))
    }
  }
})

test_that("rank-correlation rejects unsupported selected-column storage", {
  data <- rank_cor_data()
  for (bad in list(factor(data$score), as.character(data$score), as.list(data$score),
                  matrix(seq_len(16), nrow = 8), as.POSIXct(seq_len(8), origin = "1970-01-01"),
                  complex(real = seq_len(8)))) {
    data$score <- bad
    expect_error(quiet_rank_cor(data), "score.*numeric|one-dimensional")
  }
})

test_that("rank-correlation rejects encoded aesthetic controls while retaining typed scores", {
  for (arg in c("pt.size", "label.size", "base_size", "width", "height", "alpha", "max.overlaps")) {
    args <- list(data = rank_cor_data(), stat.by = "item", value.by = "score", method.by = "method",
                 palette = quote(stop("palette evaluated")))
    args[arg] <- list(structure(1, class = "integer64"))
    expect_error(do.call(PlotRankCor, args), arg)
  }
  for (arg in c("size_range", "alpha_range")) {
    args <- list(data = rank_cor_data(), stat.by = "item", value.by = "score", method.by = "method",
                 palette = quote(stop("palette evaluated")))
    args[arg] <- list(structure(c(.3, .8), class = "integer64"))
    expect_error(do.call(PlotRankCor, args), arg)
  }
})

test_that("rank-correlation validates switches and numeric aesthetic controls", {
  data <- rank_cor_data()
  for (arg in c("use_rank", "show.label", "show.diag")) {
    for (bad in list(NA, 1, c(TRUE, FALSE))) {
      expect_error(do.call(PlotRankCor, c(list(data = data, stat.by = "item", value.by = "score", method.by = "method"),
                                         setNames(list(bad), arg))),
                   paste0(arg, ".*TRUE.*FALSE"))
    }
  }
  for (args in list(list(size_range = 1), list(size_range = c(-1, 2)), list(alpha_range = c(0, 2)),
                    list(alpha = NA_real_), list(pt.size = -1), list(max.overlaps = 1.5),
                    list(width = 0), list(filename = c("a.pdf", "b.pdf")),
                    list(use_rank = FALSE, scale_x = c("none", "rank")))) {
    expect_error(do.call(quiet_rank_cor, c(list(data = data), args)))
  }
  expect_s3_class(quiet_rank_cor(data, size_by = "score", size_range = c(6, 1)), "ggplot")
})

test_that("rank-correlation factor methods keep axes stable after row reordering", {
  data <- rank_cor_data(); data$score <- c(1, 2, 5, 10, 2, 3, 8, 9)
  data$method <- factor(data$method, levels = c("M1", "unused", "M2"))
  reference <- quiet_rank_cor(data, use_rank = FALSE, scale_x = "log1p")
  data <- data[c(5:8, 1:4), ]
  p <- quiet_rank_cor(data, use_rank = FALSE, scale_x = "log1p")
  expect_identical(p$labels$x, "M1 (log1p)")
  expect_identical(p$labels$y, "M2 (value)")
  expect_equal(p$data, reference$data)
  expect_equal(attr(p, "cor_results"), attr(reference, "cor_results"))
  data$method <- as.character(data$method)
  p <- quiet_rank_cor(data)
  expect_identical(p$labels$x, "M2 (rank)")
})

test_that("rank-correlation methods retain exact identities before labelling", {
  method_types <- list(c(1, 1 + .Machine$double.eps),
                       as.POSIXct("2026-01-01", tz = "UTC") + c(0, 0.25),
                       as.difftime(c(1, 1 + .Machine$double.eps), units = "days"),
                       c(20L, 10L), c(TRUE, FALSE),
                       as.Date(c("2026-01-02", "2026-01-01")))
  if (requireNamespace("bit64", quietly = TRUE))
    method_types[["integer64"]] <- bit64::as.integer64(c("9007199254740992", "9007199254740993"))
  if (requireNamespace("haven", quietly = TRUE))
    method_types[["labelled"]] <- haven::labelled(c(1, 1 + .Machine$double.eps))
  if (requireNamespace("lubridate", quietly = TRUE))
    method_types[["duration"]] <- lubridate::ddays(c(1, 1 + .Machine$double.eps))
  expect_identical(as.character(method_types[[1L]]), c("1", "1"))
  for (methods in method_types) {
    for (ranked in c(TRUE, FALSE)) {
      data <- rank_cor_data(); data$score <- c(40, 30, 20, 10, 8, 2, 6, 4)
      reference <- quiet_rank_cor(data, use_rank = ranked,
                                  scale_x = "minmax", scale_y = "zscore")
      data$method <- methods[rep(1:2, each = 4)]
      before <- data
      p <- quiet_rank_cor(data, use_rank = ranked, scale_x = "minmax", scale_y = "zscore")
      labels <- make.unique(as.character(methods))
      expect_equal(p$data[[labels[1]]], reference$data$M1)
      expect_equal(p$data[[labels[2]]], reference$data$M2)
      expect_equal(attr(p, "cor_results"), attr(reference, "cor_results"))
      built <- ggplot2::ggplot_build(p)$data[[1L]]
      expected <- ggplot2::ggplot_build(reference)$data[[1L]]
      expect_equal(built$x, expected$x)
      expect_equal(built$y, expected$y)
      expect_identical(p$labels$x, paste0(labels[1], if (ranked) " (rank)" else " (minmax)"))
      expect_identical(p$labels$y, paste0(labels[2], if (ranked) " (rank)" else " (zscore)"))
      expect_identical(data, before)
    }
  }
})

test_that("rank-correlation counts exact methods when their text labels overlap", {
  for (methods in list(c(1, 1 + .Machine$double.eps, 2),
                       c(1, 1 + .Machine$double.eps, 1.1))) {
    data <- data.frame(item = rep(letters[1:3], 3),
                       method = methods[rep(1:3, each = 3)], score = seq_len(9))
    expect_error(quiet_rank_cor(data), "exactly 2 levels, got 3")
  }
})

test_that("missing method identifiers are rejected before label conversion", {
  method_types <- list(c(NA_real_, 1), c(NaN, 1),
                       factor(c(NA_character_, "M2"), exclude = NULL))
  if (requireNamespace("haven", quietly = TRUE)) {
    method_types[["spss_value"]] <- haven::labelled_spss(c(1, 99), na_values = 99)
    method_types[["spss_range"]] <- haven::labelled_spss(c(1, 99), na_range = c(90, 100))
  }
  if (requireNamespace("bit64", quietly = TRUE))
    method_types[["integer64"]] <- bit64::as.integer64(c("1", NA))
  for (methods in method_types) {
    data <- rank_cor_data()
    data$method <- methods[rep(1:2, each = 4)]
    expect_error(quiet_rank_cor(data), "method.by.*missing identifiers")
  }
})

test_that("ordered method factors retain level order with unused levels", {
  data <- rank_cor_data(); data$score <- c(40, 30, 20, 10, 8, 2, 6, 4)
  data$method <- ordered(data$method, levels = c("M2", "unused", "M1"))
  before <- data
  p <- quiet_rank_cor(data)
  expect_identical(p$labels$x, "M2 (rank)")
  expect_identical(p$labels$y, "M1 (rank)")
  points <- ggplot2::ggplot_build(p)$data[[1L]]
  expect_equal(points$x, rank(-data$score[5:8]))
  expect_equal(points$y, rank(-data$score[1:4]))
  expect_identical(data, before)
})

test_that("colliding method labels retain first-appearance axis order", {
  data <- rank_cor_data(); data$score <- c(40, 30, 20, 10, 8, 2, 6, 4)
  data$method <- rep(c(1, 1 + .Machine$double.eps), each = 4)
  reference <- quiet_rank_cor(data)
  data <- data[c(5:8, 1:4), ]
  p <- quiet_rank_cor(data)
  points <- ggplot2::ggplot_build(p)$data[[1L]]
  expected <- ggplot2::ggplot_build(reference)$data[[1L]]
  expect_equal(points$x, expected$y)
  expect_equal(points$y, expected$x)
  expect_equal(attr(p, "cor_results"), attr(reference, "cor_results"))
  expect_identical(p$labels$x, "1 (rank)")
  expect_identical(p$labels$y, "1.1 (rank)")

  p <- quiet_rank_cor(data, title = "Comparison", xlab = "First", ylab = "Second")
  expect_identical(p$labels$title, "Comparison")
  expect_identical(p$labels$x, "First")
  expect_identical(p$labels$y, "Second")
})

test_that("method label suffixes do not replace category or aesthetic columns", {
  data <- rank_cor_data(); data$score <- c(40, 30, 20, 10, 8, 2, 6, 4)
  reference <- quiet_rank_cor(data, size_by = "score", alpha_by = "score")
  data$method <- rep(c(1, 1 + .Machine$double.eps), each = 4)
  names(data)[names(data) == "item"] <- "1"
  names(data)[names(data) == "score"] <- "1.1"
  before <- data
  invisible(capture.output(p <- PlotRankCor(data, "1", "1.1", method.by = "method",
    size_by = "1.1", alpha_by = "1.1", show.label = FALSE)))
  expect_identical(p$data[["1"]], reference$data$item)
  expect_identical(p$data[["1.1"]], reference$data$score)
  expect_equal(attr(p, "cor_results"), attr(reference, "cor_results"))
  points <- ggplot2::ggplot_build(p)$data[[1L]]
  expected <- ggplot2::ggplot_build(reference)$data[[1L]]
  expect_equal(points[c("x", "y", "size", "alpha")], expected[c("x", "y", "size", "alpha")])
  expect_identical(p$labels$x, "1 (rank)")
  expect_identical(p$labels$y, "1.1 (rank)")
  expect_identical(data, before)
})

test_that("exact method identifiers survive shared column roles", {
  methods <- c(1, 1 + .Machine$double.eps)
  data <- rank_cor_data(); data$score <- c(40, 30, 20, 10, 8, 2, 6, 4)
  data$method <- methods[rep(1:2, each = 4)]
  before <- data
  p <- quiet_rank_cor(data, group.by = "method", size_by = "method")
  expect_identical(sort(p$data$method), rep(methods, each = 4))
  expect_identical(sort(attr(p, "cor_results")$group), c("1", "1.1"))
  points <- ggplot2::ggplot_build(p)
  expect_equal(nrow(points$layout$layout), 2L)
  expect_equal(sum(stats::complete.cases(points$data[[1L]][c("x", "y")])), 0L)

  invisible(capture.output(p <- PlotRankCor(data, "method", "score", method.by = "method")))
  expect_identical(p$data$method, methods)
  expect_identical(ggplot2::ggplot_build(p)$data[[3L]]$label, methods)

  invisible(capture.output(p <- PlotRankCor(data, "item", "method", method.by = "method",
    use_rank = FALSE, size_by = "method", alpha_by = "method", show.label = FALSE)))
  points <- ggplot2::ggplot_build(p)$data[[1L]]
  expect_identical(points$x, rep(methods[1], 4))
  expect_identical(points$y, rep(methods[2], 4))
  expect_identical(p$data$method, rep(mean(methods), 4))
  expect_identical(data, before)
})

test_that("rank-correlation palette names determine group colours", {
  data <- expand.grid(item = letters[1:4], group = c("G", "H"), method = c("M1", "M2"))
  data$score <- rep(4:1, 4)
  palette <- c(H = "blue", G = "red")
  p <- quiet_rank_cor(data, group.by = "group", palette = palette)
  expect_equal(ggplot2::ggplot_build(p)$data[[1]]$colour, unname(palette[as.character(p$data$group)]))
  expect_error(quiet_rank_cor(data, group.by = "group", palette = c(G = "red")), "palette.*group|group.*palette")
  expect_error(quiet_rank_cor(data, group.by = "group", palette = c(G = "red", G = "blue")), "palette.*unique")
})

test_that("rank-correlation default palettes cover more than fifteen groups", {
  data <- expand.grid(item = letters[1:3], group = paste0("G", 1:16), method = c("M1", "M2"))
  data$score <- rep(3:1, 32)
  p <- quiet_rank_cor(data, group.by = "group")
  built <- ggplot2::ggplot_build(p)
  expect_length(unique(built$data[[1]]$colour), 16L)
  p <- quiet_rank_cor(data, group.by = "group", palette = "red")
  expect_identical(unique(ggplot2::ggplot_build(p)$data[[1]]$colour), "red")
})

test_that("rank-correlation facets accept non-syntactic column names", {
  for (name in c("group name", "g+1", "g`roup")) {
    data <- expand.grid(item = letters[1:4], group = c("G", "H"), method = c("M1", "M2"))
    data$score <- rep(4:1, 4)
    names(data)[names(data) == "group"] <- name
    p <- quiet_rank_cor(data, group.by = name)
    built <- ggplot2::ggplot_build(p)
    expect_equal(nrow(built$layout$layout), 2L)
    expect_equal(as.character(built$layout$layout[[name]]), c("G", "H"))
  }
})

test_that("rank-correlation scaling remains finite for extreme numeric values", {
  data <- rank_cor_data(); data$score <- rep(c(-1, 0, 1, 0.5) * 1e308, 2)
  p <- quiet_rank_cor(data, use_rank = FALSE, scale_x = "minmax", scale_y = "zscore")
  expect_equal(p$data$M1, c(0, 0.5, 1, 0.75))
  expect_equal(p$data$M2, as.numeric(scale(c(-1, 0, 1, 0.5))))
  expect_equal(attr(p, "cor_results")$rho, 1)
  data$score <- rep(c(-1, 0, 1, 0.5) * 1e-300, 2)
  p <- quiet_rank_cor(data, use_rank = FALSE, scale_x = "zscore")
  expect_equal(p$data$M1, as.numeric(scale(c(-1, 0, 1, 0.5))))
  expect_equal(attr(p, "cor_results")$rho, 1)
})

test_that("rank-correlation tests use finite nonconstant pairs without warnings", {
  data <- rank_cor_data(); data$score <- c(Inf, 4, 3, 2, 5, 4, 3, 1)
  expect_no_warning(p <- quiet_rank_cor(data, use_rank = FALSE))
  expected <- stats::cor.test(c(4, 3, 2), c(4, 3, 1))
  expect_equal(attr(p, "cor_results")$rho, unname(expected$estimate))
  expect_equal(attr(p, "cor_results")$p.value, expected$p.value)
  data$score <- rep(1, 8)
  expect_no_warning(p <- quiet_rank_cor(data, use_rank = FALSE))
  expect_true(is.na(attr(p, "cor_results")$rho))
  expect_true(is.na(attr(p, "cor_results")$p.value))
})

test_that("rank-correlation distinguishes omitted and explicit legend positions", {
  data <- rank_cor_data()
  for (mapping in c("size_by", "alpha_by")) {
    args <- setNames(list("score"), mapping)
    hidden <- do.call(quiet_rank_cor, c(list(data = data, legend.position = "none"), args))
    expect_identical(hidden$theme$legend.position, "none")
    automatic <- do.call(quiet_rank_cor, c(list(data = data), args))
    expect_false(identical(automatic$theme$legend.position, "none"))
    right <- do.call(quiet_rank_cor, c(list(data = data, legend.position = "right"), args))
    expect_identical(right$theme$legend.position, "right")
  }
})

test_that("rank-correlation reports mapped aesthetics without usable means", {
  data <- rank_cor_data(); data$weight <- NA_real_
  reference <- quiet_rank_cor(data)
  for (mapping in c("size_by", "alpha_by")) {
    args <- setNames(list("weight"), mapping)
    expect_warning(p <- do.call(quiet_rank_cor, c(list(data = data), args)), "no finite.*means")
    expect_equal(nrow(p$data), 4L)
    expect_equal(attr(p, "cor_results"), attr(reference, "cor_results"))
  }
})

test_that("rank-correlation saved plots release unrelated input payloads", {
  make_plot <- function(bytes) {
    data <- expand.grid(item = letters[1:4], group = c("G", "H"), method = c("M1", "M2"))
    data$score <- seq_len(nrow(data)); data$weight <- data$score
    attr(data, "unrelated_payload") <- raw(bytes)
    invisible(capture.output(p <- UtilsR::PlotRankCor(data, "item", "score", "group", "method",
      size_by = "weight", alpha_by = "weight")))
    p
  }
  environment(make_plot) <- globalenv()
  files <- c(tempfile(fileext = ".rds"), tempfile(fileext = ".rds"))
  withr::defer(unlink(files))
  invisible(make_plot(0L))
  saveRDS(make_plot(0L), files[1], compress = FALSE)
  saveRDS(make_plot(1000000L), files[2], compress = FALSE)
  expect_lt(file.info(files[2])$size - file.info(files[1])$size, 100000)
  restored <- readRDS(files[2])
  expect_s3_class(ggplot2::ggplot_build(restored), "ggplot_built")
})

test_that("raw correlations and scaling preserve small differences around an offset", {
  for (base in c(1e16, 1e308, -1e308, 1e-300)) {
    step <- 2^(floor(log2(abs(base))) - 52)
    data <- data.frame(item = rep(letters[1:6], 2),
                       method = rep(c("M1", "M2"), each = 6),
                       score = c(base + (0:5) * step, 0:5))
    before <- data
    p <- quiet_rank_cor(data, use_rank = FALSE)
    expect_equal(attr(p, "cor_results")$rho, 1, tolerance = 1e-14)
    expect_equal(attr(p, "cor_results")$p.value, 0, tolerance = 1e-14)
    for (scaling in c("minmax", "zscore")) {
      expected <- if (scaling == "minmax") (0:5) / 5 else as.numeric(scale(0:5))
      p <- quiet_rank_cor(data, use_rank = FALSE, scale_x = scaling, scale_y = scaling)
      expect_equal(p$data$M1, expected, tolerance = 1e-14)
      expect_equal(p$data$M2, expected, tolerance = 1e-14)
      expect_equal(attr(p, "cor_results")$rho, 1, tolerance = 1e-14)
      points <- ggplot2::ggplot_build(p)$data[[1L]]
      expect_equal(points$x, expected, tolerance = 1e-14)
      expect_equal(points$y, expected, tolerance = 1e-14)
    }
    expect_identical(data, before)
  }
})

test_that("empty method labels keep valid plot columns and exact pairings", {
  method_types <- list(c("", "M2"), c("M2", ""), c("", ".method"),
                       ordered(c("", ".method"), levels = c("", "unused", ".method")))
  for (ranked in c(TRUE, FALSE)) {
    data <- rank_cor_data(); data$score <- c(4, 3, 2, 1, 4, 2, 3, 1)
    reference <- quiet_rank_cor(data, use_rank = ranked)
    expected <- ggplot2::ggplot_build(reference)$data[[1L]]
    for (methods in method_types) {
      data$method <- methods[rep(1:2, each = 4)]
      before <- data
      p <- quiet_rank_cor(data, use_rank = ranked)
      points <- ggplot2::ggplot_build(p)$data[[1L]]
      expect_equal(points$x, expected$x)
      expect_equal(points$y, expected$y)
      expect_equal(attr(p, "cor_results"), attr(reference, "cor_results"))
      expect_equal(sum(nzchar(names(p$data))), ncol(p$data))
      suffix <- if (ranked) " (rank)" else " (value)"
      expect_identical(p$labels$x, paste0(as.character(methods[1]), suffix))
      expect_identical(p$labels$y, paste0(as.character(methods[2]), suffix))
      expect_identical(data, before)
    }
  }
})

test_that("aesthetic summaries preserve missing category keys and other mapped values", {
  data <- data.frame(item = rep(c(1, 2, NA_real_, NaN), 2),
                     method = rep(c("M1", "M2"), each = 4),
                     score = c(4, 3, 2, 1, 4, 2, 3, 1),
                     weight = rep(c(2, 4, 6, 8), 2))
  before <- data
  keys <- data[1:4, c("item", "weight")]
  for (ranked in c(TRUE, FALSE)) {
    reference <- quiet_rank_cor(data, use_rank = ranked)
    for (mapping in list(list(size_by = "item", alpha_by = "weight"),
                         list(size_by = "weight", alpha_by = "item"))) {
      p <- do.call(quiet_rank_cor, c(list(data = data, use_rank = ranked), mapping))
      rows <- vctrs::vec_match(p$data["item"], keys["item"])
      expect_identical(sort(rows), 1:4)
      expect_identical(p$data$item, reference$data$item)
      expect_equal(p$data$weight, keys$weight[rows])
      expect_equal(p$data[c("M1", "M2")], reference$data[c("M1", "M2")])
      expect_equal(attr(p, "cor_results"), attr(reference, "cor_results"))
      points <- ggplot2::ggplot_build(p)$data[[1L]]
      aesthetic <- if (mapping$size_by == "weight") "size" else "alpha"
      expect_equal(sum(is.finite(points[[aesthetic]])), 4L)
      expect_identical(data, before)
    }
  }
})

test_that("many-group subtitles wrap without changing individual summaries", {
  data <- expand.grid(item = letters[1:4], group = sprintf("G%02d", 1:12),
                      method = c("M1", "M2"))
  data$score <- rep(c(4, 1, 3, 2), 24)
  p <- quiet_rank_cor(data, group.by = "group")
  results <- attr(p, "cor_results")
  parts <- sprintf("%s: rho = %.3f (p = %.3g)", results$group, results$rho, results$p.value)
  expect_match(p$labels$subtitle, "\n", fixed = TRUE)
  expect_identical(gsub("\n", "    ", p$labels$subtitle, fixed = TRUE), paste(parts, collapse = "    "))
  expect_equal(results$rho, rep(1, 12))
  expect_equal(results$p.value, rep(0, 12))
  grob <- ggplot2::ggplotGrob(p)
  subtitle <- grob$grobs[[match("subtitle", grob$layout$name)]]
  expect_lt(grid::convertWidth(grid::grobWidth(subtitle), "in", valueOnly = TRUE), 12)

  short <- quiet_rank_cor(data[data$group %in% c("G01", "G02"), ], group.by = "group")
  expect_identical(short$labels$subtitle, paste(parts[1:2], collapse = "    "))
})

test_that("rank correlations cache group rows for scaling and testing", {
  fn <- PlotRankCor
  e <- new.env(parent = environment(fn))
  examined <- 0L
  e$`==` <- function(x, y) {
    if (length(x) == 200L && is.character(x)) examined <<- examined + length(x)
    base::`==`(x, y)
  }
  environment(fn) <- e
  d <- data.frame(item = rep(letters[1:10], 40), score = (seq_len(400) %% 17) + 1,
    group = rep(sprintf("g%02d", 1:20), each = 20),
    method = rep(rep(c("A", "B"), each = 10), 20))
  before <- d
  p <- NULL
  utils::capture.output(p <- fn(d, "item", "score", "group", "method", use_rank = FALSE,
    scale_x = "minmax", scale_y = "zscore", show.label = FALSE))
  expect_identical(examined, 0L)
  expect_equal(nrow(attr(p, "cor_results")), 20)
  for (i in seq_len(20)) {
    sub <- d[d$group == sprintf("g%02d", i), ]
    ref <- NULL
    utils::capture.output(ref <- PlotRankCor(sub, "item", "score", "group", "method", use_rank = FALSE,
      scale_x = "minmax", scale_y = "zscore", show.label = FALSE))
    expect_equal(p$data[p$data$group == sub$group[1], c("A", "B")], ref$data[c("A", "B")], ignore_attr = TRUE)
    expect_equal(attr(p, "cor_results")[i, c("rho", "p.value")], attr(ref, "cor_results")[c("rho", "p.value")], ignore_attr = TRUE)
  }
  expect_identical(d, before)
})

test_that("rank correlation orders only aggregated pivot keys", {
  fn <- PlotRankCor
  e <- new.env(parent = environment(fn))
  examined <- 0L
  e$order <- function(...) {
    examined <<- examined + max(lengths(list(...)), 0L)
    base::order(...)
  }
  environment(fn) <- e
  keys <- expand.grid(item = letters[1:8], method = c("a", "b"), stringsAsFactors = FALSE)
  d <- keys[rep(seq_len(nrow(keys)), 100L), ]
  d$score <- rep(seq_len(nrow(keys)), 100L) + rep(seq_len(100L), each = nrow(keys))
  aggregate <- dplyr::summarise(dplyr::group_by(d, item, method), score = mean(score), .groups = "drop")
  invisible(capture.output(p <- fn(d, "item", "score", method.by = "method",
    use_rank = FALSE, show.label = FALSE)))
  invisible(capture.output(reference <- PlotRankCor(aggregate, "item", "score", method.by = "method",
    use_rank = FALSE, show.label = FALSE)))
  expect_identical(p$data, reference$data)
  expect_identical(attr(p, "cor_results"), attr(reference, "cor_results"))
  expect_lt(examined, nrow(d))
})

test_that("unique rank correlation scores bypass singleton means", {
  fn <- PlotRankCor
  e <- new.env(parent = environment(fn))
  singleton_means <- 0L
  e$mean <- function(x, ...) {
    if (length(x) == 1L) singleton_means <<- singleton_means + 1L
    base::mean(x, ...)
  }
  environment(fn) <- e
  n <- 1500L
  d <- data.frame(item = rep(seq_len(n), 2), method = rep(c("a", "b"), each = n),
                  score = rep(seq_len(n), 2) + rep(c(0, .25), each = n))
  d$score[1:4] <- c(NA_real_, -0, NaN, Inf)
  invisible(capture.output(p <- fn(d, "item", "score", method.by = "method",
    use_rank = FALSE, show.label = FALSE)))
  invisible(capture.output(reference <- PlotRankCor(d, "item", "score", method.by = "method",
    use_rank = FALSE, show.label = FALSE)))
  expect_true(identical(p$data, reference$data, num.eq = FALSE, single.NA = FALSE))
  expect_identical(attr(p, "cor_results"), attr(reference, "cor_results"))
  expect_lt(singleton_means, 10L)
})

test_that("paired and rank correlation mappings accept a literal data pronoun column", {
  score <- data.frame(item = rep(letters[1:4], 2), method = rep(c("m1", "m2"), each = 4),
    score = c(1, 4, 2, 3, 4, 6, 5, 7))
  build <- function(d, stat = "item") {
    invisible(capture.output(p <- PlotRankCor(d, stat, "score", method.by = "method",
      use_rank = FALSE, show.label = TRUE)))
    p
  }
  control <- ggplot2::ggplot_build(build(score))$data
  names(score)[1L] <- ".data"
  p <- build(score, ".data")
  expect_true(".data" %in% names(p$data))
  expect_equal(ggplot2::ggplot_build(p)$data, control)
  score$method[score$method == "m1"] <- ".data"
  names(score)[1L] <- "item"
  expect_equal(ggplot2::ggplot_build(build(score))$data, control)
  d <- data.frame(start = 1:4, end = 2:5, category = letters[1:4])
  plot <- function(d, selectors = names(d)) {
    invisible(capture.output(p <- PlotDumbbell(d, x_col = selectors[1], xend_col = selectors[2],
      y_col = selectors[3], legend_pos = "none", sort_by = "none", show_delta = TRUE,
      label_x = "start", label_xend = "end")))
    p
  }
  expected <- ggplot2::ggplot_build(plot(d))$data
  for (j in seq_along(d)) {
    alias <- d
    names(alias)[j] <- ".data"
    p <- plot(alias)
    expect_true(".data" %in% names(p$data))
    expect_equal(ggplot2::ggplot_build(p)$data, expected)
  }
})

test_that("rank correlation statistics use existing positional group indexes", {
  groups <- paste0("group", seq_len(24L))
  d <- data.frame(feature = rep(letters[1:4], 48L),
    group = rep(groups, each = 8L), method = rep(rep(c("x", "y"), each = 4L), 24L),
    score = rep(c(1, 2, 3, 4, 2, 1, 4, 3), 24L))
  fn <- PlotRankCor
  env <- new.env(parent = environment(fn))
  lookups <- 0L
  env$match <- function(x, table, ...) {
    if (length(x) == 1L && length(table) == length(groups) &&
        is.character(table) && setequal(table, groups)) lookups <<- lookups + 1L
    base::match(x, table, ...)
  }
  environment(fn) <- env
  invisible(capture.output(p <- fn(d, stat.by = "feature", value.by = "score",
    group.by = "group", method.by = "method", use_rank = FALSE,
    scale_x = "minmax", scale_y = "minmax")))
  expect_identical(lookups, 0L)
  expect_equal(range(p$data$x), c(0, 1))
  expect_equal(range(p$data$y), c(0, 1))
  expect_identical(nrow(p$data), 4L * length(groups))
  expected <- stats::cor.test(1:4, c(2, 1, 4, 3))
  expect_equal(attr(p, "cor_results")$p.value, rep(expected$p.value, length(groups)))
})

test_that("rank correlation scaling assigns each axis column once", {
  d <- data.frame(feature = rep(letters[1:4], 40L), group = rep(paste0("g", 1:20), each = 8L),
    method = rep(rep(c("x", "y"), each = 4L), 20L), score = rep(c(1, 2, 4, 5, 8, 4, 6, 2), 20L))
  fn <- PlotRankCor
  env <- new.env(parent = environment(fn))
  writes <- 0L
  env[["[[<-"]] <- function(x, i, ..., value) {
    if (is.data.frame(x) && is.character(i) && length(i) == 1L &&
        i %in% c("x", "y") && all(c("feature", "group") %in% names(x))) writes <<- writes + 1L
    base::`[[<-`(x, i, ..., value = value)
  }
  environment(fn) <- env
  invisible(capture.output(p <- fn(d, stat.by = "feature", value.by = "score",
    group.by = "group", method.by = "method", use_rank = FALSE, scale_x = "minmax", scale_y = "zscore")))
  expect_identical(writes, 4L)
  expect_equal(range(p$data$x), c(0, 1))
  expect_equal(stats::sd(p$data$y[p$data$group == "g1"]), 1)
})

test_that("rank correlations check finite variation without a unique vector", {
  fn <- PlotRankCor
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (is.double(x) && length(x) > 100L) stop("allocated distinct paired scores")
    base::unique(x, ...)
  }), parent = environment(fn))
  data <- data.frame(item = rep(sprintf("F%03d", 1:120), 2L),
                     method = rep(c("A", "B"), each = 120L), score = rep(seq(1, 60.5, .5), 2L))
  run <- function(d) {
    invisible(capture.output(result <- fn(d, stat.by = "item", value.by = "score",
                                          method.by = "method", use_rank = FALSE, show.label = FALSE)))
    attr(result, "cor_results")$rho
  }
  expect_equal(run(data), 1)
  data$score[121:240] <- 2
  expect_identical(run(data), NA_real_)
})

test_that("rank correlation subtitle lines avoid copying completed lines", {
  fn <- PlotRankCor
  environment(fn) <- list2env(list(c = function(...) {
    args <- list(...)
    if (length(args) == 2L && is.character(args[[1L]]) &&
        is.character(args[[2L]]) && any(grepl(": rho =", args[[2L]], fixed = TRUE))) {
      stop("copied a completed subtitle")
    }
    base::c(...)
  }), parent = environment(fn))
  data <- expand.grid(item = letters[1:4], group = sprintf("Group %02d", 1:24),
                      method = c("A", "B"))
  data$score <- rep(c(4, 1, 3, 2), 48L)
  invisible(capture.output(p <- fn(data, stat.by = "item", value.by = "score", method.by = "method",
                                   group.by = "group", show.label = FALSE)))
  results <- attr(p, "cor_results")
  parts <- sprintf("%s: rho = %.3f (p = %.3g)", results$group, results$rho, results$p.value)
  expect_identical(gsub("\n", "    ", p$labels$subtitle, fixed = TRUE), paste(parts, collapse = "    "))
})

test_that("rank correlation joins aesthetics without sorting its ordered pairs again", {
  data <- rank_cor_group_data()
  data$weight <- seq_len(nrow(data))
  data <- data[rev(seq_len(nrow(data))), ]
  fn <- PlotRankCor
  environment(fn) <- list2env(list(order = function(...) {
    args <- list(...)
    if (length(args) == 2L && all(vapply(args, is.character, logical(1)))) {
      stop("second pair sort")
    }
    base::order(...)
  }), parent = environment(fn))
  invisible(capture.output(plot <- fn(data, stat.by = "item", value.by = "score",
                                      method.by = "method", group.by = "group", size_by = "weight",
                                      show.label = FALSE)))
  expect_identical(as.character(plot$data$item), rep(letters[1:4], each = 2L))
  expect_identical(as.character(plot$data$group), rep(c("1", "2"), 4L))
  expect_equal(plot$data$weight, c(5, 9, 6, 10, 7, 11, 8, 12))
})

test_that("rank correlations write the completed rank column once", {
  fn <- PlotRankCor
  partial <- logical()
  environment(fn) <- list2env(list(rank = function(...) {
    partial <<- c(partial, ".plot_val" %in% names(parent.frame()$rank_long))
    base::rank(...)
  }), parent = environment(fn))
  data <- rank_cor_group_data()
  invisible(capture.output(actual <- fn(data, stat.by = "item", value.by = "score",
                                        method.by = "method", group.by = "group", show.label = FALSE)))
  expect_identical(partial, rep(FALSE, 4L))
  expect_identical(actual$data, quiet_rank_cor(data, group.by = "group")$data)
})

test_that("rank reshaping only averages duplicate method keys", {
  d <- rank_cor_data()
  d <- rbind(d, transform(d[1L, ], score = 10))
  fn <- PlotRankCor
  env <- new.env(parent = environment(fn))
  env$mean <- function(x, ...) {
    if (length(x) == 1L) stop("averaged a singleton score")
    base::mean(x, ...)
  }
  environment(fn) <- env
  result <- fn(d, "item", "score", method.by = "method", use_rank = FALSE, show.label = FALSE)
  reference <- PlotRankCor(d, "item", "score", method.by = "method", use_rank = FALSE, show.label = FALSE)
  expect_identical(result$data, reference$data)
  expect_identical(attr(result, "cor_results"), attr(reference, "cor_results"))
})

test_that("rank correlations use one group for all SPSS missing codes", {
  skip_if_not_installed("haven")
  d <- rank_cor_data()
  d$score <- rep(4:1, 2L)
  d <- do.call(rbind, lapply(c(1, 98, 99, NA), function(group) transform(d, g = group)))
  reference <- d
  reference$g[reference$g %in% c(98, 99)] <- NA_real_
  d$g <- haven::labelled_spss(d$g, na_range = c(98, 99))
  actual <- quiet_rank_cor(d, group.by = "g")
  expected <- quiet_rank_cor(reference, group.by = "g")
  expect_identical(actual$data, expected$data)
  expect_identical(attr(actual, "cor_results"), attr(expected, "cor_results"))
})

test_that("rank correlation batches ordinary two observation aesthetic means", {
  d <- expand.grid(item = letters[1:7], method = c("M1", "M2"), stringsAsFactors = FALSE)
  d$score <- c(1:7, 2, 1, 3, 7, 6, 4, 5)
  d$weight <- c(1e6, 1e308, NA, 1e-320, -1e6, 4, -0,
                3e6, 1e308, 6, -1e-320, 2e6, NA, 0)
  fn <- PlotRankCor
  env <- new.env(parent = environment(fn))
  env$mean <- function(x, ...) {
    if (length(x) == 2L && any(abs(x) >= 1e6, na.rm = TRUE)) stop("calculated a mean for each pair")
    base::mean(x, ...)
  }
  environment(fn) <- env
  invisible(capture.output(p <- fn(d, stat.by = "item", value.by = "score", method.by = "method",
    size_by = "weight", show.label = FALSE)))
  expected <- vapply(split(d$weight, d$item), mean, numeric(1), na.rm = TRUE)
  expect_identical(p$data$weight, unname(expected[p$data$item]))
})

test_that("singleton rank groups skip ranking calls", {
  d <- data.frame(item = rep(letters[1:4], 2L), group = rep(letters[1:4], 2L),
    method = rep(c("m1", "m2"), each = 4L), score = c(NA, 3, 4, 5, 7, 8, Inf, 10))
  reference <- suppressMessages(PlotRankCor(d, "item", "score", group.by = "group", method.by = "method",
    show.label = FALSE))
  fn <- PlotRankCor
  env <- new.env(parent = environment(fn))
  env$rank <- function(x, ...) {
    if (length(x) == 1L) stop("ranked singleton scores")
    base::rank(x, ...)
  }
  environment(fn) <- env
  actual <- suppressMessages(fn(d, "item", "score", group.by = "group", method.by = "method",
    show.label = FALSE))
  expect_identical(actual$data, reference$data)
})

test_that("rank aesthetics do not flatten large group row locations", {
  d <- expand.grid(item = letters[1:12], method = c("m1", "m2"), repeat_id = 1:5)
  d$score <- seq_len(nrow(d))
  d$size <- d$score/7
  draw <- function(fn) suppressMessages(fn(d, "item", "score", method.by = "method",
    size_by = "size", show.label = FALSE))
  expected <- draw(PlotRankCor)
  fn <- PlotRankCor
  env <- new.env(parent = environment(fn))
  env$unlist <- function(x, ...) {
    if (identical(substitute(x), quote(agg_groups$loc))) stop("flattened the large aesthetic groups")
    base::unlist(x, ...)
  }
  environment(fn) <- env
  expect_identical(draw(fn)$data, expected$data)
})

test_that("stable rank correlation centers reuse complete observed vectors", {
  d <- rank_cor_data()
  d$score <- c(4, 3, 2, 1, 3, 1, 2, 4)
  expected <- quiet_rank_cor(d, use_rank = FALSE, scale_x = "minmax", scale_y = "zscore")
  fn <- PlotRankCor
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (!missing(i) && identical(substitute(x), quote(centered)) && length(i) == length(x))
      stop("complete centered vector slice")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(fn))
  invisible(utils::capture.output(result <- fn(d, stat.by = "item", value.by = "score",
    method.by = "method", show.label = FALSE, use_rank = FALSE, scale_x = "minmax", scale_y = "zscore")))
  expect_identical(result$data, expected$data)
  expect_identical(attr(result, "cor_results"), attr(expected, "cor_results"))
})

test_that("rank correlation pivot ordering formats only factor levels", {
  d <- rank_cor_data()
  d$item <- factor(d$item, levels = c("d", "b", "a", "c", "unused"))
  expected <- quiet_rank_cor(d)
  fn <- PlotRankCor
  environment(fn) <- list2env(list(as.character = function(x, ...) {
    if (is.factor(x) && length(x) > nlevels(x)) stop("rank key text expansion")
    base::as.character(x, ...)
  }), parent = environment(fn))
  invisible(utils::capture.output(result <- fn(d, stat.by = "item", value.by = "score",
    method.by = "method", show.label = FALSE)))
  expect_identical(result$data, expected$data)
})

test_that("unique rank correlation pivot rows avoid complete row copies", {
  d <- rank_cor_data()
  expected <- quiet_rank_cor(d)
  fn <- PlotRankCor
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (!missing(i) && is.data.frame(x) && identical(substitute(x), quote(pivot_data)) &&
        is.logical(i) && length(i) == nrow(x) && all(i)) stop("complete pivot row copy")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(fn))
  invisible(utils::capture.output(result <- fn(d, stat.by = "item", value.by = "score",
    method.by = "method", show.label = FALSE)))
  expect_identical(result$data, expected$data)
})

test_that("complete rank correlation scaling skips empty missing assignments", {
  d <- rank_cor_data()
  d$score[is.na(d$score)] <- 1
  expected <- quiet_rank_cor(d, use_rank = FALSE, scale_x = "minmax")
  fn <- PlotRankCor
  environment(fn) <- list2env(list("[<-" = function(x, i, ..., value) {
    if (is.numeric(x) && length(x) > 2L && identical(value, NA_real_) &&
        is.logical(i) && length(i) == length(x) && !any(i))
      stop("empty rank missing assignment")
    base::"[<-"(x, i, ..., value = value)
  }), parent = environment(fn))
  invisible(utils::capture.output(result <- fn(d, stat.by = "item", value.by = "score",
    method.by = "method", show.label = FALSE, use_rank = FALSE, scale_x = "minmax")))
  expect_identical(result$data, expected$data)
  expect_identical(attr(result, "cor_results"), attr(expected, "cor_results"))
})

test_that("rank correlation needs no duplicate mask for unique pivot keys", {
  d <- data.frame(id = rep(letters[1:7], 2L), method = rep(c("X", "Y"), each = 7L),
    score = c(7:1, 1:7))
  args <- list(data = d, stat.by = "id", method.by = "method", value.by = "score", use_rank = FALSE)
  expected <- suppressMessages(do.call(PlotRankCor, args))
  fn <- PlotRankCor
  env <- new.env(parent = environment(fn))
  env$duplicated <- function(x, ...) {
    if (length(x) == nrow(d) && identical(as.integer(attr(x, "n")), nrow(d))) {
      stop("scanned unique rank pivot ids")
    }
    base::duplicated(x, ...)
  }
  environment(fn) <- env
  expect_identical(suppressMessages(do.call(fn, args))$data, expected$data)
})

test_that("rank correlation keeps complete paired scores", {
  d <- data.frame(gene = rep(sprintf("g%03d", 1:210), 2L),
    method = rep(c("first", "second"), each = 210L), score = c(1:210, (1:210)^2))
  args <- list(data = d, stat.by = "gene", method.by = "method", value.by = "score",
    use_rank = FALSE, show.label = FALSE)
  expected <- capture.output(suppressMessages(do.call(PlotRankCor, args)))
  fn <- PlotRankCor
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, i, ...) {
    if (identical(substitute(i), quote(ok)) && !missing(i) && length(i) == 210L && all(i))
      stop("copied fully paired rank scores")
    base::"["(x, i, ...)
  }
  environment(fn) <- env
  expect_identical(capture.output(suppressMessages(do.call(fn, args))), expected)
})

test_that("rank correlation subtitles format group summaries together", {
  d <- data.frame(gene = rep(letters[1:5], 30L), g = rep(sprintf("cohort_%02d", 1:15), each = 10L),
    m = rep(rep(c("first", "second"), each = 5L), 15L), score = rep(c(1:5, c(4, 2, 5, 3, 1)), 15L))
  args <- list(data = d, stat.by = "gene", method.by = "m", value.by = "score", group.by = "g", use_rank = FALSE)
  invisible(capture.output(expected <- suppressMessages(do.call(PlotRankCor, args))))
  fn <- PlotRankCor
  env <- new.env(parent = environment(fn))
  env$sprintf <- function(fmt, ...) {
    if (identical(fmt, "%s: %s = %.3f (p = %.3g)") && length(..1) != 15L)
      stop("formatted rank subtitle one group at a time")
    base::sprintf(fmt, ...)
  }
  environment(fn) <- env
  invisible(capture.output(actual <- suppressMessages(do.call(fn, args))))
  expect_identical(actual$labels$subtitle, expected$labels$subtitle)
})

test_that("rank correlation normalization avoids a full absolute-score vector", {
  d <- data.frame(item = rep(letters[1:16], 2L), method = rep(c("A", "B"), each = 16L),
    score = c(1:16, 17:2))
  fn <- PlotRankCor
  env <- new.env(parent = environment(fn))
  env$abs <- function(x) {
    if (identical(substitute(x), quote(observed_centered))) stop("allocated every centered absolute score")
    base::abs(x)
  }
  environment(fn) <- env
  draw <- function(f) {
    p <- NULL
    invisible(capture.output(p <- suppressMessages(f(d, "item", "score", method.by = "method",
      use_rank = FALSE, scale_x = "zscore", scale_y = "minmax", show.label = FALSE))))
    p$data
  }
  expect_identical(draw(fn), draw(PlotRankCor))
})

test_that("singleton rank groups fill observed and missing ranks together", {
  d <- data.frame(item = rep(letters[1:12], each = 2L),
    method = rep(c("left", "right"), 12L), group = rep(letters[1:12], each = 2L),
    score = replace(as.double(seq_len(24L)), 5L, NA_real_))
  fn <- PlotRankCor
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, i, ...) {
    if (identical(substitute(x), quote(scores)) && identical(substitute(i), quote(idx)) &&
        length(i) == 1L) stop("ranked singleton observations individually")
    base::"["(x, i, ...)
  }
  environment(fn) <- env
  draw <- function(f) {
    p <- NULL
    invisible(capture.output(p <- suppressMessages(f(d, "item", "score", "group", "method",
      show.label = FALSE))))
    p$data
  }
  expect_identical(draw(fn), draw(PlotRankCor))
})

test_that("rank method columns fill their positioned pairs directly", {
  d <- data.frame(item = c(letters[1:12], letters[3:14]), method = rep(c("A", "B"), each = 12L),
    score = c(1:12, 11:22))
  fn <- PlotRankCor
  env <- new.env(parent = environment(fn))
  env$match <- function(x, table, ...) {
    if (identical(substitute(table), quote(pair_id[rows]))) stop("rematched positioned rank score pairs")
    base::match(x, table, ...)
  }
  environment(fn) <- env
  draw <- function(f) {
    p <- NULL
    invisible(capture.output(p <- suppressMessages(f(d, "item", "score", method.by = "method",
      show.label = FALSE, use_rank = FALSE))))
    p$data
  }
  out <- draw(fn)
  expect_identical(out, draw(PlotRankCor))
  expect_identical(unname(out$A), c(as.double(1:12), NA_real_, NA_real_))
})

test_that("rank correlation uses level order positions without rematching labels", {
  d <- data.frame(name = factor(rep(c("z", "a", "m", "b"), 2L),
      levels = c("b", "z", "a", "m", "unused")),
    method = rep(c("X", "Y"), each = 4L), val = c(2, 3, 4, 6, 2, 3, 6, 7))
  fn <- PlotRankCor
  env <- new.env(parent = environment(fn))
  env$match <- function(x, table, ...) {
    if (identical(substitute(table), quote(sort(labels, na.last = TRUE))))
      stop("rematched already sorted rank labels")
    base::match(x, table, ...)
  }
  environment(fn) <- env
  draw <- function(f) {
    result <- NULL
    invisible(capture.output(result <- f(d, "name", "val", method.by = "method", show.label = FALSE)))
    result$data
  }
  expect_identical(draw(fn), draw(PlotRankCor))
  expect_identical(as.character(draw(fn)$name), c("a", "b", "m", "z"))
})

test_that("ordered rank pivots retain already sorted rows", {
  d <- data.frame(name = rep(letters[1:9], each = 2L), method = rep(c("X", "Y"), 9L), val = 1:18)
  fn <- PlotRankCor
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, i, ...) {
    if (identical(substitute(i), quote(key_order)) && identical(i, seq_len(nrow(x)))) {
      stop("copied an already sorted rank pivot")
    }
    base::"["(x, i, ...)
  }
  environment(fn) <- env
  draw <- function(f) {
    result <- NULL
    invisible(capture.output(result <- suppressMessages(f(d, "name", "val", method.by = "method",
      show.label = FALSE))))
    result$data
  }
  expect_identical(draw(fn), draw(PlotRankCor))
})

test_that("unique rank correlation group labels skip collision sorting", {
  d <- data.frame(feature = rep(letters[1:4], 4L),
    method = rep(c("first", "second"), each = 4L, times = 2L),
    score = rep(c(4, 2, 1, 3, 1, 3, 2, 4), 2L),
    group = rep(c("right", "left"), each = 8L))
  fn <- PlotRankCor
  environment(fn) <- list2env(list(order = function(..., na.last = TRUE, decreasing = FALSE, method = "auto") {
    if (identical(as.list(substitute(list(...)))[-1L], list(quote(missing_group))))
      stop("disambiguated an already unique rank group dictionary")
    base::order(..., na.last = na.last, decreasing = decreasing, method = method)
  }), parent = environment(fn))
  draw <- function(f) suppressMessages(f(d, "feature", "score", group.by = "group", method.by = "method")[["data"]])
  expect_identical(draw(fn), draw(PlotRankCor))
})

test_that("full rank correlation pairs use scalar finite and constant checks", {
  d <- data.frame(feature = rep(sprintf("gene%02d", 1:12), 2L),
    method = rep(c("first", "second"), each = 12L),
    score = c(1:12, c(1:6, 12:7)))
  fn <- PlotRankCor
  environment(fn) <- list2env(list(is.finite = function(x) {
    if (identical(substitute(x), quote(x)) && length(x) == 12L)
      stop("constructed a complete rank-correlation row mask")
    base::is.finite(x)
  }), parent = environment(fn))
  draw <- function(f) capture.output(p <- suppressMessages(f(d, "feature", "score", method.by = "method")))
  expect_identical(draw(fn), draw(PlotRankCor))
})

test_that("distinct rank-correlation feature pairs reuse the wide keys", {
  d <- data.frame(feature = letters[1:6], method = rep(c("M1", "M2"), each = 3L), score = 1:6)
  fn <- PlotRankCor
  environment(fn) <- list2env(list(duplicated = function(x, ...) {
    if (identical(substitute(x), quote(pair_id)) && attr(x, "n") == length(x))
      stop("deduplicated already distinct rank-correlation pairs")
    base::duplicated(x, ...)
  }), parent = environment(fn))
  draw <- function(f) suppressMessages(f(d, "feature", "score", method.by = "method")[["data"]])
  expect_identical(draw(fn), draw(PlotRankCor))
})

test_that("complete rank correlation centering skips finite row indices", {
  d <- rank_cor_data()
  d$score[4L] <- 1
  draw <- function(fn) {
    invisible(capture.output(p <- fn(d, "item", "score", method.by = "method",
      use_rank = FALSE, scale_x = "zscore", scale_y = "minmax", show.label = FALSE)))
    list(p$data, attr(p, "cor_results"))
  }
  fn <- PlotRankCor
  environment(fn) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(is.finite(x)))) stop("collected all finite score row indices")
    base::which(x, ...)
  }), parent = environment(fn))
  expect_identical(draw(fn), draw(PlotRankCor))
})

test_that("rank correlation scaling reuses the complete score decision", {
  d <- rank_cor_data()
  d$score[4L] <- 1
  f <- PlotRankCor
  environment(f) <- list2env(list(is.finite = function(x) {
    if (identical(substitute(x), quote(x)) && length(x) == 4L && all(base::is.finite(x)))
      stop("built a finite row mask for complete rank correlation scores")
    base::is.finite(x)
  }), parent = environment(f))
  draw <- function(fn) {
    invisible(capture.output(p <- fn(d, "item", "score", method.by = "method",
      use_rank = FALSE, scale_x = "zscore", scale_y = "minmax", show.label = FALSE)))
    list(p$data, attr(p, "cor_results"))
  }
  expect_identical(draw(f), draw(PlotRankCor))
  d$score[2L] <- NA
  expect_identical(draw(f), draw(PlotRankCor))
})

test_that("rank correlation centering reuses finite extrema", {
  d <- data.frame(variable = rep(letters[1:6], each = 2L),
    method = rep(c("x", "y"), 6L),
    value = c(1, 2, 3, 1, 5, 3, 7, 6, 9, 4, 11, 5))
  fn <- PlotRankCor
  environment(fn) <- list2env(list(is.finite = function(x) {
    if (identical(substitute(x), quote(observed_centered)))
      stop("built a full centered finiteness vector")
    base::is.finite(x)
  }), parent = environment(fn))
  run <- function(f, d) {
    invisible(capture.output(p <- suppressMessages(f(d, "variable", "value",
      method.by = "method", use_rank = FALSE, scale_x = "minmax",
      scale_y = "zscore", show.label = FALSE))))
    p[["data"]]
  }
  expect_identical(run(fn, d), run(PlotRankCor, d))
  d$value[c(1L, 11L)] <- c(-1.6e308, 1.6e308)
  expect_identical(run(fn, d), run(PlotRankCor, d))
})

test_that("rank correlation complete groups do not repeat missingness checks", {
  d <- data.frame(item = rep(letters[1:8], each = 2L), method = rep(c("x", "y"), 8L),
    score = c(1, 2, 3, 2, 4, 2, 6, 2, 7, 2, 9, 2, 10, 2, 11, 2))
  fn <- PlotRankCor
  environment(fn) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(x)) && length(x) == 8L)
      stop("allocated a complete scaled missingness mask")
    base::is.na(x)
  }), parent = environment(fn))
  run <- function(f) {
    invisible(capture.output(p <- suppressMessages(f(d, "item", "score", method.by = "method",
      use_rank = FALSE, scale_x = "minmax", scale_y = "zscore", show.label = FALSE))))
    p$data
  }
  expect_identical(run(fn), run(PlotRankCor))
})

test_that("finite rank correlation pairs do not repeat original extrema scans", {
  d <- data.frame(item = rep(letters[1:6], each = 2), method = rep(c("x", "y"), 6),
    score = c(1, 2, 4, 3, 5, 5, 7, 6, 9, 8, 10, 7))
  fn <- PlotRankCor
  n <- 0L
  environment(fn) <- list2env(list(min = function(..., na.rm = FALSE) {
    if (identical(substitute(list(...))[[2L]], quote(x))) {
      n <<- n + 1L
      if (n > 1L) stop("rescanned paired rank values during centering")
    }
    base::min(..., na.rm = na.rm)
  }), parent = environment(fn))
  run <- function(f) {
    invisible(capture.output(p <- f(d, "item", "score", method.by = "method",
      use_rank = FALSE, show.label = FALSE)))
    p$data
  }
  expect_identical(run(fn), run(PlotRankCor))
})

test_that("single group rank correlation scales complete axes without indexing", {
  d <- rank_cor_data()
  fn <- PlotRankCor
  environment(fn) <- list2env(list(`[` = function(x, i, ...) {
    if (identical(substitute(x), quote(values)) && identical(substitute(i), quote(idx)))
      stop("gathered an entire rank correlation axis before scaling")
    call <- sys.call()
    call[[1L]] <- base::`[`
    eval(call, parent.frame())
  }), parent = environment(fn))
  draw <- function(f) {
    invisible(capture.output(p <- f(d, "item", "score", method.by = "method",
      use_rank = FALSE, scale_x = "minmax", scale_y = "zscore", show.label = FALSE)))
    list(data = p$data, cor = attr(p, "cor_results"))
  }
  expect_identical(draw(fn), draw(PlotRankCor))
})

test_that("rank correlation centering reads existing endpoint distances", {
  fn <- PlotRankCor
  environment(fn) <- list2env(list(range = function(x, ...) {
    if (identical(substitute(x), quote(observed_centered)))
      stop("measured the full shifted rank correlation vector")
    base::range(x, ...)
  }), parent = environment(fn))
  d <- rank_cor_data()
  d$score <- c(-1.5e308, -.7e308, 0, 1.5e308, -1.1e308, -.3e308, NA_real_, 1.3e308)
  draw <- function(f) {
    invisible(capture.output(p <- f(d, "item", "score", method.by = "method",
      use_rank = FALSE, scale_x = "minmax", scale_y = "zscore", show.label = FALSE)))
    list(data = p$data, cor = attr(p, "cor_results"))
  }
  expect_identical(draw(fn), draw(PlotRankCor))
})

test_that("unique rank group keys are reused without duplicate flags", {
  d <- rank_cor_data()
  d$g <- LETTERS[seq_len(nrow(d))]
  fn <- PlotRankCor
  environment(fn) <- list2env(list(duplicated = function(x, ...) {
    if (identical(substitute(x), quote(group_id)) && attr(x, "n") == length(x))
      stop("created duplicate flags for exclusively unique rank groups")
    base::duplicated(x, ...)
  }), parent = environment(fn))
  draw <- function(f) {
    invisible(capture.output(p <- f(d, "item", "score", group.by = "g", method.by = "method",
                                     show.label = FALSE)))
    list(data = p$data, results = attr(p, "cor_results"))
  }
  expect_identical(draw(fn), draw(PlotRankCor))
})

test_that("finite rank aesthetic pairs skip missing pair masks", {
  d <- expand.grid(item = letters[1:6], method = c("m1", "m2"), stringsAsFactors = FALSE)
  d$score <- c(1:6, 6:1)
  d$weight <- 1:12 / 8
  fn <- PlotRankCor
  environment(fn) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(a)) && length(x) == 6L && min(x, na.rm = TRUE) < 1e300 && max(x, na.rm = TRUE) < 1e300 && !anyNA(x))
      stop("allocated a missing-value mask for complete rank aesthetic pairs")
    base::is.na(x)
  }), parent = environment(fn))
  draw <- function(f, d) {
    invisible(capture.output(p <- f(d, "item", "score", method.by = "method",
      size_by = "weight", show.label = FALSE)))
    p$data$weight
  }
  expect_identical(draw(fn, d), draw(PlotRankCor, d))
  expect_identical(draw(fn, d), seq(4, 9) / 8)
  d$weight[c(1L, 7L)] <- 1e308
  d$weight[2L] <- NA_real_
  expect_identical(draw(fn, d), draw(PlotRankCor, d))
})

test_that("plain rank method rows reuse exact codes", {
  d <- rank_cor_data()
  d$method <- as.character(d$method)
  match_keys <- vctrs::vec_match
  local_mocked_bindings(vec_match = function(needles, haystack, ...) {
    if (identical(substitute(needles), quote(method_values))) stop("rematched the rank method field")
    match_keys(needles, haystack, ...)
  }, .package = "vctrs")
  p <- quiet_rank_cor(d)
  expect_equal(nrow(p$data), length(unique(d$item)))
})

test_that("positive rank aesthetic means skip zero masks", {
  d <- expand.grid(item = letters[1:5], method = c("A", "B"), stringsAsFactors = FALSE)
  d$score <- c(1:5, c(2, 1, 3, 5, 4))
  d$weight <- as.double(seq_len(nrow(d)))
  fn <- PlotRankCor
  environment(fn) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(means == 0))) stop("built zero flags for positive means")
    base::which(x, ...)
  }), parent = environment(fn))
  invisible(capture.output(p <- fn(d, stat.by = "item", value.by = "score", method.by = "method",
    size_by = "weight", show.label = FALSE)))
  expect_identical(p$data$weight, seq(3.5, 7.5, by = 1))
})

test_that("rank correlation methods use observed ordered factor codes", {
  d <- rank_cor_data()
  d$method <- ordered(d$method, levels = c(rev(unique(d$method)), "unused"))
  ref <- quiet_rank_cor(d)
  group_keys <- vctrs::vec_unique
  local_mocked_bindings(vec_unique = function(x, ...) {
    if (identical(x, d$method)) stop("regrouped the ordered rank method dictionary")
    group_keys(x, ...)
  }, .package = "vctrs")
  expect_identical(quiet_rank_cor(d)$data, ref$data)
})

test_that("finite nonzero rank scores skip exceptional replacements", {
  d <- expand.grid(item = letters[1:5], method = c("A", "B"), stringsAsFactors = FALSE)
  d$score <- as.double(c(1:5, c(3, 2, 1, 5, 4)))
  fn <- PlotRankCor
  environment(fn) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(scores)) && !anyNA(x))
      stop("flagged missing values in complete pivot scores")
    base::is.na(x)
  }), parent = environment(fn))
  f <- function(fun) {
    invisible(capture.output(p <- fun(d, stat.by = "item", value.by = "score", method.by = "method")))
    p$data
  }
  expect_identical(f(fn), f(PlotRankCor))
})

test_that("a single rank correlation display group uses its first key", {
  d <- rank_cor_data()
  d$group <- "one"
  fn <- PlotRankCor
  environment(fn) <- list2env(list(duplicated = function(x, ...) {
    if (identical(substitute(x), quote(group_id)) && attr(x, "n") == 1L)
      stop("built row flags for one rank correlation group")
    base::duplicated(x, ...)
  }), parent = environment(fn))
  run <- function(f, d) suppressMessages(f(d, "item", "score", "group", "method", show.label = FALSE))
  expect_identical(run(fn, d)$data, run(PlotRankCor, d)$data)
  d$group <- factor(rep(c("x", "y"), each = nrow(d)/2))
  expect_identical(run(fn, d)$data, run(PlotRankCor, d)$data)
})

test_that("rank correlation pivots take the first row for a single item", {
  fn <- PlotRankCor
  environment(fn) <- list2env(list("duplicated" = function(x, ...) {
    if (identical(substitute(x), quote(pair_id)) && attr(x, "n") == 1L) stop("unnecessary duplicated in PlotRankCor")
    base::duplicated(x, ...)
  }), parent = environment(fn))
  d <- data.frame(item = "solo", score = c(3, 8), method = c("left", "right"))
  run <- function(f) suppressMessages(f(d, "item", "score", method.by = "method",
    show.label = FALSE, use_rank = FALSE))
  expect_identical(run(fn)$data, run(PlotRankCor)$data)
  expect_identical(run(fn)$data$item, "solo")
})

test_that("rank pivot ordering keeps an already sorted factor dictionary", {
  fn <- PlotRankCor
  environment(fn) <- list2env(list(order = function(...) {
    if (identical(substitute(list(...))[[2L]], quote(labels)) && !is.unsorted(list(...)[[1L]]))
      stop("sorted a rank factor dictionary already in order")
    base::order(...)
  }), parent = environment(fn))
  d <- rank_cor_data()
  d$item <- factor(d$item)
  run <- function(f, d) suppressMessages(f(d, "item", "score", method.by = "method", show.label = FALSE))
  expect_identical(run(fn, d)$data, run(PlotRankCor, d)$data)
  d$item <- factor(d$item, levels = rev(levels(d$item)))
  expect_identical(run(fn, d)$data, run(PlotRankCor, d)$data)
})

test_that("rank correlations bound duplicate tracking by observed pivot keys", {
  fn <- PlotRankCor
  environment(fn) <- list2env(list("duplicated" = function(x, ..., nmax = NA_integer_) {
    if (identical(substitute(x), quote(ids)) && length(x) > 100L && !identical(nmax, attr(x, "n"))) stop("unexpected duplicated in PlotRankCor")
    base::duplicated(x, ..., nmax = nmax)
  }), parent = environment(fn))
  d <- rank_cor_data()
  d <- d[rep(seq_len(nrow(d)), each = 50L), ]
  run <- function(f, data) suppressMessages(f(data, "item", "score", method.by = "method", use_rank = FALSE, show.label = FALSE))
  expect_identical(run(fn, d)$data, run(PlotRankCor, d)$data)
  expect_identical(run(fn, d)$data, run(PlotRankCor, rank_cor_data())$data)
})

test_that("rank correlation maps singleton, paired and larger aesthetic groups correctly", {
  d <- data.frame(item = c("c", "a", "b", "b", "c", "c"),
                  method = c("M1", "M1", "M2", "M1", "M2", "M1"),
                  score = seq_len(6L), aesthetic = c(2, 5, NA, 7, 5, 11))
  fn <- PlotRankCor
  env <- new.env(parent = environment(fn))
  env$vapply <- function(X, ...) {
    if (identical(substitute(X), quote(small_groups))) stop("iterated over small groups")
    base::vapply(X, ...)
  }
  environment(fn) <- env
  invisible(capture.output(p <- fn(d, stat.by = "item", method.by = "method",
    value.by = "score", size_by = "aesthetic", show.label = FALSE)))
  expect_identical(as.character(p$data$item), c("a", "b", "c"))
  expect_identical(p$data$aesthetic, c(5, 7, 6))
})

test_that("two-observation rank groups avoid per-group rank calls", {
  d <- expand.grid(item = c("a", "b"), method = c("M1", "M2"),
                   group = c("directions", "tie", "missing", "infinite"),
                   stringsAsFactors = FALSE)
  d$score <- c(1, 2, 2, 1, 4, 4, 3, 5, 1, NA, NA, 2, Inf, -Inf, Inf, Inf)
  fn <- PlotRankCor
  environment(fn) <- list2env(list(rank = function(x, ...) stop("rank called for a pair")),
                             parent = environment(fn))
  invisible(capture.output(p <- fn(d, "item", "score", "group", "method", show.label = FALSE)))
  expected <- lapply(c("M1", "M2"), function(method) {
    vapply(seq_len(nrow(p$data)), function(i) {
      rows <- d[d$group == p$data$group[i] & d$method == method, ]
      stats <- rank(-rows$score, na.last = "keep", ties.method = "average")
      unname(stats[match(p$data$item[i], rows$item)])
    }, numeric(1))
  })
  expect_equal(p$data$M1, expected[[1L]])
  expect_equal(p$data$M2, expected[[2L]])
})

test_that("Use existing rows for a rank correlation without groups", {
  d <- data.frame(item = rep(letters[1:7], 2L), method = rep(c("M1", "M2"), each = 7L),
                  score = c(1:7, 8, 5, 7, 4, 2, 3, 1))
  run <- function() {
    invisible(capture.output(p <- PlotRankCor(d, "item", "score", method.by = "method",
      show.label = FALSE, use_rank = FALSE, scale_x = "minmax")))
    p$data
  }
  expected <- run()
  original <- vctrs::vec_group_loc
  local_mocked_bindings(vec_group_loc = function(x, ...) {
    if (identical(substitute(x), quote(rank_wide[group.by_internal])))
      stop("partitioned the default rank correlation group")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), expected)
})

test_that("Derive ranks directly from ascending finite rank-correlation values", {
  d <- data.frame(item = rep(letters[1:5], 2L), method = rep(c("A", "B"), each = 5L),
                  value = c(1:5, 3, 2, 5, 7, 11))
  f <- PlotRankCor
  environment(f) <- list2env(list(rank = function(x, ...) {
    if (identical(substitute(x), quote(-x)) && identical(x, -(1:5) + 0))
      stop("ranked an already ordered axis")
    base::rank(x, ...)
  }), parent = environment(f))
  run <- function(fun) {
    invisible(capture.output(plot <- fun(d, "item", "value", method.by = "method",
      use_rank = FALSE, scale_x = "rank", show.label = FALSE)))
    plot$data
  }
  expect_identical(run(f), run(PlotRankCor))
  expect_equal(run(f)$A, 5:1)
})

test_that("Use zero directly when a complete rank correlation axis is constant", {
  d <- data.frame(item = rep(letters[1:6], 2L), method = rep(c("A", "B"), each = 6L),
                  value = c(rep.int(5, 6L), 1:6))
  f <- PlotRankCor
  environment(f) <- list2env(list(mean = function(x, ...) {
    if (identical(substitute(x), quote(x)) && length(x) == 6L && all(x == 0))
      stop("computed a mean for a constant correlation axis")
    base::mean(x, ...)
  }), parent = environment(f))
  run <- function(fn, scale) {
    invisible(capture.output(p <- fn(d, "item", "value", method.by = "method", use_rank = FALSE,
      scale_x = scale, show.label = FALSE)))
    p$data
  }
  expect_identical(run(f, "zscore"), run(PlotRankCor, "zscore"))
  expect_identical(run(f, "minmax")$A, rep.int(0, 6L))
})

test_that("Positive correlation axes skip sign expansion", {
  f <- PlotRankCor
  environment(f) <- list2env(list(sign = function(x) stop("allocated a positive-axis sign vector")),
    parent = environment(f))
  x <- seq_len(64L)
  d <- data.frame(item = rep(x, 2L), method = rep(c("A", "B"), each = length(x)),
                  value = c(x / 10, sqrt(x)))
  p <- f(d, "item", "value", method.by = "method", use_rank = FALSE,
         scale_x = "log1p", show.label = FALSE)
  expect_equal(p$data$A, log1p(as.numeric(as.character(p$data$item)) / 10))
})

test_that("Descending correlation axes keep the leading value at rank one", {
  d <- data.frame(item = rep(letters[1:5], 2L), method = rep(c("A", "B"), each = 5L),
                  value = c(5:1, 3, 2, 5, 7, 11))
  f <- PlotRankCor
  environment(f) <- list2env(list(rank = function(x, ...) {
    if (identical(substitute(x), quote(-x)) && identical(x, -(5:1) + 0))
      stop("ranked a descending correlation axis")
    base::rank(x, ...)
  }), parent = environment(f))
  run <- function(fun) {
    invisible(capture.output(plot <- fun(d, "item", "value", method.by = "method",
      use_rank = FALSE, scale_x = "rank", show.label = FALSE)))
    plot$data
  }
  expect_identical(run(f), run(PlotRankCor))
  expect_equal(run(f)$A, 1:5)
})

test_that("Positive correlation values retain missing cells in the direct log transform", {
  n <- 1120L
  d <- data.frame(item = rep(sprintf("g%04d", seq_len(n)), 2L),
      method = rep(c("A", "B"), each = n), score = c(1:n, (1:n)^0.5))
  d$score[15L] <- NA_real_
  fn <- PlotRankCor
  environment(fn) <- list2env(list(sign = function(x) {
    if (length(x) >= 1024L) stop("built a sign vector for positive correlation values")
    base::sign(x)
  }), parent = environment(fn))
  run <- function(f) {
    invisible(capture.output(p <- f(d, "item", "score", method.by = "method", use_rank = FALSE,
                                  scale_x = "log1p", show.label = FALSE)))
    p$data
  }
  expect_identical(run(fn), run(PlotRankCor))
})

test_that("Centered minima already define the normalized correlation range", {
  x <- c(3, 10, 4, 8, 6)
  d <- data.frame(item = rep(letters[1:5], 2L), method = rep(c("A", "B"), each = 5L),
                  score = c(x, 1:5))
  f <- PlotRankCor
  environment(f) <- list2env(list(min = function(x, ...) {
    inside_scale <- any(vapply(sys.calls(), function(call) identical(call[[1L]], quote(.scale_vec)), logical(1)))
    if (inside_scale && identical(substitute(x), quote(x)) &&
        identical(x, (c(3, 10, 4, 8, 6) - 3) / 7))
      stop("ranged correlation coordinates already normalized at the minimum")
    base::min(x, ...)
  }), parent = environment(f))
  run <- function(fn) {
    invisible(capture.output(p <- fn(d, "item", "score", method.by = "method",
      use_rank = FALSE, scale_x = "minmax", show.label = FALSE)))
    p$data
  }
  expect_identical(run(f), run(PlotRankCor))
})

test_that("An unstratified rank correlation pivots a single identifier vector", {
  item <- factor(rep(c("c", "a", "b", "d"), 2L), levels = c("b", "d", "a", "c"))
  d <- data.frame(item, method = rep(c("x", "y"), each = 4L), score = 1:8)
  run <- function() PlotRankCor(d, "item", "score", method.by = "method",
                                show.label = FALSE, use_rank = FALSE)$data
  want <- run()
  group <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(pivot_data[id_cols]))) stop("pivot hashed a one-column frame")
    group(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), want)
  expect_identical(as.character(want$item), letters[1:4])
})

test_that("Unstratified ranking uses a single method vector", {
  d <- data.frame(id = rep(letters[1:8], 2L), value = c(8:1, 1:8),
                  method = rep(c("one", "two"), each = 8L))
  draw <- function() PlotRankCor(d, "id", "value", method.by = "method", show.label = FALSE)$data
  want <- draw()
  group <- vctrs::vec_group_loc
  local_mocked_bindings(vec_group_loc = function(x, ...) {
    if (identical(substitute(x), quote(data[unique(c(group.by_internal, method.by_internal))])))
      stop("grouped a data frame of just the ranking method")
    group(x, ...)
  }, .package = "vctrs")
  expect_identical(draw(), want)
})

test_that("Long rank method groups preserve ascending descending and equal rankings", {
  n <- 144L
  id <- sprintf("g%03d", seq_len(n))
  f <- PlotRankCor
  environment(f) <- list2env(list(rank = function(x, ...) {
    if (identical(substitute(x), quote(-scores[idx])) && length(x) == n)
      stop("sorted native rank groups that already determine their ranks")
    base::rank(x, ...)
  }), parent = environment(f))
  for (value in list(c(seq_len(n), n:1), c(rep.int(4, n), n:1))) {
    d <- data.frame(id = rep(id, 2L), value = value, method = rep(c("A", "B"), each = n))
    run <- function(fn) {
      invisible(capture.output(p <- fn(d, "id", "value", method.by = "method", show.label = FALSE)))
      p$data
    }
    expect_identical(run(f), run(PlotRankCor))
  }
})

test_that("Integer rank correlation scores do not need signed-zero indexing", {
  d <- data.frame(item = rep(letters[1:6], 2L), method = rep(c("M1", "M2"), each = 6L),
                  score = c(0:5, 5:0))
  original <- PlotRankCor
  f <- original
  environment(f) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(scores == 0))) stop("scanned integer scores for signed zero")
    base::which(x, ...)
  }), parent = environment(f))
  draw <- function(fn, d) {
    invisible(capture.output(p <- fn(d, "item", "score", method.by = "method",
                                     use_rank = FALSE, show.label = FALSE)))
    p$data
  }
  expect_identical(draw(f, d), draw(original, d))
  dbl <- d
  dbl$score <- as.double(d$score)
  dbl$score[1L] <- -0
  expect_true(identical(draw(original, dbl), draw(original, d), num.eq = FALSE))
})

test_that("Two complete factor methods can reuse their original rank codes", {
  d <- data.frame(item = rep(paste0("a", seq_len(560L)), 2L),
                  method = ordered(rep(c("m1", "m2"), each = 560L), c("m2", "m1")),
                  score = c(seq_len(560L), 560:1))
  f <- PlotRankCor
  environment(f) <- list2env(list(.factor_tally = function(x) {
    if (identical(substitute(x), quote(method_values))) stop("tallied two declared rank methods")
    UtilsR:::.factor_tally(x)
  }), parent = environment(f))
  run <- function(fn) {
    invisible(capture.output(p <- fn(d, "item", "score", method.by = "method", show.label = FALSE)))
    p$data
  }
  expect_identical(run(f), run(PlotRankCor))
})

test_that("Logical rank method codes follow the first observed method", {
  d <- data.frame(item = rep(sprintf("i%04d", seq_len(650L)), 2L),
                  method = rep(c(TRUE, FALSE), each = 650L),
                  score = c(seq_len(650L), seq_len(650L) ^ 1.1))
  expected <- quiet_rank_cor(d, use_rank = FALSE)$data
  ids <- vctrs::vec_group_id
  testthat::local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(method_values))) stop("hashed a complete logical method")
    ids(x, ...)
  }, .package = "vctrs")
  expect_identical(quiet_rank_cor(d, use_rank = FALSE)$data, expected)
  expect_true(all(c("TRUE", "FALSE") %in% names(expected)))
})

test_that("Uniform rank aesthetics share a mean across pooled point groups", {
  d <- data.frame(item = rep(paste0("point", 1:600L), 2L),
                  method = rep(c("A", "B"), each = 600L),
                  score = c(1:600L, (1:600L)^1.1), size = .75)
  f <- PlotRankCor
  environment(f) <- list2env(list(as.double = function(x, ...) {
    if (identical(substitute(x), quote(values[first])) && length(x) == 600L)
      stop("pooled every copy of one rank aesthetic")
    base::as.double(x, ...)
  }), parent = environment(f))
  draw <- function(fn) {
    capture.output(p <- suppressMessages(fn(d, "item", "score", method.by = "method",
                         use_rank = FALSE, size_by = "size", show.label = FALSE)))
    p$data
  }
  expect_identical(draw(f), draw(PlotRankCor))
  expect_true(all(draw(f)$size == .75))
})

test_that("Long ordered score ties use consecutive average ranks", {
  n <- 1500L
  a <- rep(c(-Inf, -2, 0, 7, Inf), times = c(240L, 350L, 290L, 320L, 300L))
  b <- rev(a)
  d <- data.frame(item = rep(sprintf("item%04d", seq_len(n)), 2L),
                  method = rep(c("A", "B"), each = n), score = c(a, b))
  draw <- function(f) {
    invisible(capture.output(p <- f(d, "item", "score", method.by = "method", show.label = FALSE)))
    p$data
  }
  expected <- data.frame(item = d$item[seq_len(n)], A = rank(-a), B = rank(-b))
  f <- PlotRankCor
  environment(f) <- list2env(list(rank = function(x, ...) {
    if ("vec_run_sizes" %in% getNamespaceExports("vctrs") && length(x) == n)
      stop("sorted tied plot ranks again")
    base::rank(x, ...)
  }), parent = environment(f))
  actual <- draw(f)
  rows <- match(expected$item, as.character(actual$item))
  expect_identical(actual$A[rows], expected$A)
  expect_identical(actual$B[rows], expected$B)
})

test_that("Rank-scaled correlation axes preserve tied average positions", {
  a <- rep(c(-8, -1, 0, 2.5, 10), c(245L, 150L, 290L, 350L, 200L))
  n <- length(a)
  d <- data.frame(id = rep(sprintf("g%04d", seq_len(n)), 2L),
                  score = c(a, rev(a)), method = rep(c("A", "B"), each = n))
  f <- PlotRankCor
  environment(f) <- list2env(list(rank = function(x, ...) {
    if ("vec_run_sizes" %in% getNamespaceExports("vctrs") && length(x) == n)
      stop("ranked each observation despite consecutive tied scores")
    base::rank(x, ...)
  }), parent = environment(f))
  draw <- function(fun) {
    invisible(capture.output(p <- fun(d, "id", "score", method.by = "method",
      use_rank = FALSE, scale_x = "rank", scale_y = "rank", show.label = FALSE)))
    p$data
  }
  expect_identical(draw(f), draw(PlotRankCor))
})

test_that("Rank correlation pairs preserve sorted factor labels", {
  n <- 850L
  keys <- sprintf("target%05d", seq_len(n))
  d <- data.frame(item = factor(rep(keys, 2L), levels = rev(keys)),
                  method = rep(c("X", "Y"), each = n),
                  score = c(seq_len(n), seq_len(n) + sin(seq_len(n))))
  run <- function() {
    invisible(capture.output(out <- PlotRankCor(d, "item", "score", method.by = "method",
      use_rank = FALSE, show.label = FALSE)))
    list(data = out$data, cor = attr(out, "cor_results"))
  }
  expected <- run()
  ids <- vctrs::vec_group_id
  testthat::local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(pair_keys))) stop("hashed consecutive rank pairing keys")
    ids(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), expected)
})

test_that("Contiguous rank methods retain independent score ranks", {
  n <- 680L
  d <- data.frame(item = rep(sprintf("p%04d", seq_len(n)), 2L),
                  method = factor(rep(c("B", "A"), each = n), levels = c("A", "B")),
                  score = c(seq_len(n), rep(seq_len(n / 2L), each = 2L)))
  run <- function() {
    invisible(capture.output(out <- PlotRankCor(d, "item", "score", method.by = "method",
      use_rank = TRUE, show.label = FALSE)))
    list(data = out$data, cor = attr(out, "cor_results"))
  }
  want <- run()
  locate <- vctrs::vec_group_loc
  testthat::local_mocked_bindings(vec_group_loc = function(x, ...) {
    if (identical(substitute(x), quote(rank_groups))) stop("hashed two contiguous method rows")
    locate(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), want)
})

test_that("Adjacent text pairing keys retain two-method rank values", {
  n <- 600L
  d <- data.frame(gene = rep(sprintf("key%04d", seq_len(n)), 2L),
                  score = c(seq_len(n), rev(seq_len(n)) ^ 1.2),
                  method = rep(c("a", "b"), each = n))
  plot <- function() PlotRankCor(d, "gene", "score", method.by = "method", use_rank = FALSE, show.label = FALSE)
  want <- plot()$data
  fn <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(pair_keys))) stop("hashed adjacent text rank pairs")
    fn(x, ...)
  }, .package = "vctrs")
  expect_identical(plot()$data, want)
})

test_that("Rank correlation wide group rows reuse vector identities", {
  d <- data.frame(feature = rep(letters[1:8], 4L), method = rep(c("m1", "m2"), each = 16L),
                  group = ordered(rep(c("north", "south"), each = 8L, times = 2L),
                                  levels = c("south", "north", "unused")),
                  score = seq_len(32L) / 7)
  draw <- function() PlotRankCor(d, "feature", "score", group.by = "group", method.by = "method",
                                 use_rank = FALSE, scale_x = "zscore", show.label = FALSE)$data
  want <- draw()
  loc <- vctrs::vec_group_loc
  local_mocked_bindings(vec_group_loc = function(x, ...) {
    if (identical(substitute(x), quote(rank_wide[group.by_internal])))
      stop("grouped a one-column wide rank frame")
    loc(x, ...)
  }, .package = "vctrs")
  expect_identical(draw(), want)
})

test_that("Ungrouped rank aesthetics group only the feature vector", {
  d <- data.frame(gene = rep(letters[1:7], 4L),
                  method = rep(c("a", "b"), each = 14L),
                  score = seq_len(28L) / 7, amount = rep(c(.3, NA, 1.1, 3.7), 7L))
  draw <- function() PlotRankCor(d, "gene", "score", method.by = "method",
                                 size_by = "amount", show.label = FALSE, use_rank = FALSE)$data
  want <- draw()
  loc <- vctrs::vec_group_loc
  local_mocked_bindings(vec_group_loc = function(x, ...) {
    if (identical(substitute(x), quote(rank_long[unique(c(stat.by, group.by_internal))])))
      stop("grouped unvarying rank aesthetic column")
    loc(x, ...)
  }, .package = "vctrs")
  expect_identical(draw(), want)
})

test_that("Rank correlation uses one mask when a score side is complete", {
  n <- 25L
  d <- data.frame(gene = rep(sprintf("f%02d", seq_len(n)), 2L),
                  method = rep(c("m1", "m2"), each = n),
                  score = c(seq_len(n), c(NA, (n - 1L):1)))
  f <- PlotRankCor
  environment(f) <- list2env(list(is.finite = function(x) {
    if (identical(substitute(x), quote(x)) && length(x) == n && identical(x, as.double(seq_len(n))))
      stop("built a complete correlation side mask")
    base::is.finite(x)
  }), parent = environment(f))
  run <- function(fn) capture.output(invisible(fn(d, "gene", "score", method.by = "method",
                                                   use_rank = FALSE, show.label = FALSE)))
  expect_identical(run(f), run(PlotRankCor))
})

test_that("Ungrouped rank pivots omit the fixed group key and preserve duplicate means", {
  d <- data.frame(stat = rep(letters[1:6], 4L), method = rep(c("a", "b"), each = 12L),
                  score = rep(seq_len(12L), 2L) + rep(c(0, .5), each = 12L))
  draw <- function() PlotRankCor(d, "stat", "score", method.by = "method",
                                 use_rank = FALSE, show.label = FALSE)$data
  want <- draw()
  ids <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && identical(names(x), c("stat", ".group", ".method")))
      stop("hashed an unvarying rank pivot column")
    ids(x, ...)
  }, .package = "vctrs")
  expect_identical(draw(), want)
})

test_that("Sorted factor rank pairs reuse their ordered group and feature runs", {
  d <- expand.grid(feature = factor(sprintf("f%03d", 1:280)),
                   group = ordered(c("A", "B"), levels = c("B", "A")),
                   method = c("m1", "m2"))
  d$value <- seq_len(nrow(d)) / 3
  draw <- function() PlotRankCor(d, stat.by = "feature", value.by = "value",
                                method.by = "method", group.by = "group", show.label = FALSE)$data
  expected <- draw()
  group <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(pair_keys)) && is.data.frame(x) && nrow(x) == nrow(d))
      stop("hashed all sorted factor rank pairs")
    group(x, ...)
  }, .package = "vctrs")
  expect_identical(draw(), expected)
})

test_that("Ordered rank method ranges avoid one comparison per observation", {
  n <- 1150L
  d <- data.frame(feature = rep(sprintf("name%04d", seq_len(n / 2L)), 2L),
                  method = rep(c("first", "second"), each = n / 2L),
                  score = rep(seq_len(n / 2L), 2L))
  f <- PlotRankCor
  environment(f) <- list2env(list(sum = function(..., na.rm = FALSE) {
    args <- as.list(substitute(list(...)))[-1L]
    if (length(args) && identical(args[[1L]], quote(rank_groups == rank_groups[[1L]])))
      stop("built a logical rank method mask")
    base::sum(..., na.rm = na.rm)
  }), parent = environment(f))
  run <- function(fn) fn(d, "feature", "score", method.by = "method", show.label = FALSE)$data
  expect_identical(run(f), run(PlotRankCor))
})

test_that("Rank minmax scaling with an initial maximum retains exact scaled values", {
  n <- 350L
  d <- data.frame(feature = rep(sprintf("f%04d", seq_len(n)), 2L),
                  method = rep(c("A", "B"), each = n),
                  score = c(rev(seq_len(n)), rev(seq_len(n)) * 3 + 1))
  f <- PlotRankCor
  environment(f) <- list2env(list(min = function(..., na.rm = FALSE) {
    args <- as.list(substitute(list(...)))[-1L]
    if (length(args) && identical(args[[1L]], quote(x))) {
      value <- list(...)[[1L]]
      if (length(value) == n && value[[1L]] == 0 && value[[n]] == -1)
        stop("recomputed centered bounds from the initial maximum")
    }
    base::min(..., na.rm = na.rm)
  }), parent = environment(f))
  draw <- function(fn) fn(d, "feature", "score", method.by = "method", use_rank = FALSE,
                          scale_x = "minmax", scale_y = "minmax", show.label = FALSE)$data
  expect_identical(draw(f), draw(PlotRankCor))
})

test_that("One complete rank correlation panel needs no feature-row dictionary", {
  n <- 1070L
  d <- data.frame(stat = rep(sprintf("f%04d", seq_len(n)), 2L),
                  method = rep(c("A", "B"), each = n), group = ordered("b", levels = c("a", "b", "c")),
                  score = c(seq_len(n), seq_len(n) + rep(c(0, -.6), length.out = n)))
  draw <- function() PlotRankCor(d, "stat", "score", group.by = "group", method.by = "method",
                                  use_rank = FALSE, show.label = FALSE)$data
  want <- draw()
  locate <- vctrs::vec_group_loc
  local_mocked_bindings(vec_group_loc = function(x, ...) {
    if (is.factor(x) && length(x) == n && identical(as.character(x[[1L]]), "b"))
      stop("hashed all paired rows for one rank correlation panel")
    locate(x, ...)
  }, .package = "vctrs")
  expect_identical(draw(), want)
})

test_that("Two ordered rank methods certify their feature keys without hashing", {
  n <- 1024L
  data <- data.frame(item = factor(rep(seq_len(n), 2L)),
                     score = c(seq_len(n), rev(seq_len(n))),
                     method = rep(c("a", "b"), each = n))
  before <- suppressMessages(PlotRankCor(data, "item", "score", method.by = "method",
                                          show.label = FALSE, use_rank = FALSE))
  group <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && nrow(x) == 2L * n && identical(names(x)[1L], "item") &&
        ncol(x) == 2L) stop("hashed ordered rank pivot keys")
    group(x, ...)
  }, .package = "vctrs")
  after <- suppressMessages(PlotRankCor(data, "item", "score", method.by = "method",
                                         show.label = FALSE, use_rank = FALSE))
  expect_identical(after$data, before$data)
  expect_identical(attr(after, "cor_results"), attr(before, "cor_results"))
})

test_that("Constant rank scores do not repeat per-key averages after pivoting", {
  n <- 600L
  data <- data.frame(item = rep(sprintf("f%04d", seq_len(n)), each = 4L),
                     method = rep(c("a", "a", "b", "b"), n),
                     score = 0.75)
  f <- PlotRankCor
  environment(f) <- list2env(list(tabulate = function(bin, ...) {
    if (identical(substitute(bin), quote(ids)) && length(bin) == 4L * n)
      stop("allocated duplicate rank score groups")
    base::tabulate(bin, ...)
  }), parent = environment(f))
  draw <- function(fn) suppressWarnings(suppressMessages(
    fn(data, "item", "score", method.by = "method", use_rank = FALSE, show.label = FALSE)))
  expect_identical(draw(f)$data, draw(PlotRankCor)$data)
})

test_that("Long contiguous rank methods need no full method dictionary", {
  n <- 750L
  d <- data.frame(item = rep(sprintf("feature%04d", seq_len(n)), 2L),
                  score = c(seq_len(n), rev(seq_len(n))) / 13,
                  method = rep(c("m2", "m1"), each = n))
  run <- function() suppressMessages(PlotRankCor(d, "item", "score", method.by = "method",
                                                  use_rank = FALSE, show.label = FALSE))$data
  ref <- run()
  ids <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.character(x) && identical(x, d$method)) stop("hashed contiguous rank method values")
    ids(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), ref)
})

test_that("Grouped rank pairs use integer runs when both identifiers are complete factors", {
  d <- data.frame(feature = factor(rep(sprintf("f%04d", 1:600), 4L)),
                  method = factor(rep(c("A", "B"), each = 600L, times = 2L)),
                  group = factor(rep(c("g1", "g2"), each = 1200L)),
                  value = (seq_len(2400L) %% 29L) + rep(c(0, 30), each = 600L, times = 2L))
  run <- function() PlotRankCor(d, stat.by = "feature", method.by = "method",
                                value.by = "value", group.by = "group")$data
  want <- run()
  f <- vctrs::vec_identify_runs
  local_mocked_bindings(vec_identify_runs = function(x, ...) {
    if (is.data.frame(x) && setequal(names(x), c("feature", "group")))
      stop("grouped full factor rank keys as data frames")
    f(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), want)
})

test_that("One-sided correlation axes preserve zero and negative transformations", {
  d <- data.frame(item = rep(1:120, 2L), method = rep(c("A", "B"), each = 120L),
                  value = c(-0, 1:119, -rep(c(9, 12, 5), 40L)))
  run <- function(fn) fn(d, "item", "value", method.by = "method", use_rank = FALSE,
                         scale_x = "log1p", scale_y = "log1p", show.label = FALSE)$data
  ref <- run(PlotRankCor)
  f <- PlotRankCor
  environment(f) <- list2env(list(sign = function(x) stop("allocated a one-sided rank axis sign vector")),
                              parent = environment(f))
  expect_true(identical(run(f), ref, num.eq = FALSE))
})

test_that("Rank scatter means are reused for size and alpha with shared data", {
  n <- 1100L
  amounts <- rep(c(101.5, 103.25, 104.75, 107.5), length.out = n)
  d <- vctrs::new_data_frame(list(item = rep(letters[1:5], length.out = n),
      value = rep(c(.1, .3, .5), length.out = n),
      method = rep(c("a", "b"), each = n / 2L), size = amounts, alpha = amounts))
  f <- PlotRankCor
  counts <- 0L
  environment(f) <- list2env(list(mean = function(x, ...) {
    if (is.double(x) && length(x) && all(x > 100)) {
      counts <<- counts + 1L
      if (counts > 5L) stop("recomputed shared rank scatter aesthetic means")
    }
    base::mean(x, ...)
  }), parent = environment(f))
  run <- function(fn) fn(d, "item", "value", method.by = "method", use_rank = FALSE,
                         size_by = "size", alpha_by = "alpha", show.label = FALSE)$data
  expect_identical(run(f), run(PlotRankCor))
  expect_identical(counts, 5L)
})

test_that("Identical rank scatter scores share an identical raw-axis transformation", {
  n <- 1200L
  d <- data.frame(key = rep(sprintf("gene%04d", seq_len(n)), 2L), method = rep(c("A", "B"), each = n),
                  value = rep(seq_len(n) / 7, 2L))
  f <- PlotRankCor
  passes <- 0L
  environment(f) <- list2env(list(mean = function(x, ...) {
    if (length(x) == n && min(x) == 0 && max(x) == 1) {
      passes <<- passes + 1L
      if (passes > 1L) stop("rescaled the same rank scatter values twice")
    }
    base::mean(x, ...)
  }), parent = environment(f))
  run <- function(fn) fn(d, "key", "value", method.by = "method", use_rank = FALSE,
                         scale_x = "zscore", scale_y = "zscore", show.label = FALSE)$data
  expect_identical(run(f), run(PlotRankCor))
  expect_identical(passes, 1L)
})

test_that("One observed rank method needs no full group ID vector", {
  d <- data.frame(stat = seq_len(1400L), value = seq_len(1400L) / 100, method = "one")
  id <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(x, d$method)) stop("allocated a full ID for a single rank method")
    id(x, ...)
  }, .package = "vctrs")
  expect_error(PlotRankCor(d, stat.by = "stat", value.by = "value", method.by = "method"),
               "must have exactly 2 levels, got 1")
})

test_that("Large plain method vectors are checked for missingness once", {
  n <- 600L
  d <- data.frame(id = rep(seq_len(n), 2L), value = rep(seq_len(n), 2L),
                  method = rep(c("alpha", "beta"), each = n))
  fn <- PlotRankCor
  checks <- 0L
  environment(fn) <- list2env(list(anyNA = function(x, ...) {
    if (identical(substitute(x), quote(method_values))) checks <<- checks + 1L
    base::anyNA(x, ...)
  }), parent = environment(fn))
  a <- suppressMessages(fn(d, stat.by = "id", value.by = "value", method.by = "method"))
  b <- suppressMessages(PlotRankCor(d, stat.by = "id", value.by = "value", method.by = "method"))
  expect_identical(a$data, b$data)
  expect_identical(checks, 1L)
  d$method[17L] <- NA_character_
  expect_error(fn(d, stat.by = "id", value.by = "value", method.by = "method"),
               "must not contain missing identifiers")
})

test_that("Integer rank features pair by positional runs after ordering", {
  n <- 620L
  d <- data.frame(feature = rep(seq.int(-19L, length.out = n), 2L),
                  value = seq_len(n * 2L) / 7, method = rep(c("a", "b"), each = n))
  run <- function() suppressMessages(PlotRankCor(
    d, stat.by = "feature", value.by = "value", method.by = "method", use_rank = FALSE
  ))
  expected <- run()$data
  id <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.integer(x) && length(x) == nrow(d) && anyDuplicated(x))
      stop("hashed integer rank feature pairs")
    id(x, ...)
  }, .package = "vctrs")
  expect_identical(run()$data, expected)
})

test_that("Shared scaled rank coordinates reuse their correlation bounds", {
  n <- 1190L
  d <- data.frame(id = rep(sprintf("f%04d", seq_len(n)), 2L),
                  method = rep(c("a", "b"), each = n), value = rep(seq_len(n) / 7, 2L))
  f <- PlotRankCor
  environment(f) <- list2env(list(min = function(..., na.rm = FALSE) {
    if (identical(substitute(list(...))[[2L]], quote(y)) && length(list(...)[[1L]]) == n)
      stop("remeasured the same rank correlation coordinate bounds")
    base::min(..., na.rm = na.rm)
  }), parent = environment(f))
  run <- function(fn) {
    capture.output(p <- fn(d, "id", "value", method.by = "method", use_rank = FALSE,
                           scale_x = "minmax", scale_y = "minmax", show.label = FALSE))
    p$data
  }
  expect_identical(run(f), run(PlotRankCor))
})

test_that("Z scores of complete rank coordinates skip missing-value filtering", {
  n <- 1200L
  d <- data.frame(id = rep(sprintf("f%04d", seq_len(n)), 2L), method = rep(c("a", "b"), each = n),
                  score = c(seq_len(n), rev(seq_len(n))))
  f <- PlotRankCor
  environment(f) <- list2env(list(mean = function(x, ..., na.rm = FALSE) {
    if (na.rm && length(x) == n && !anyNA(x)) stop("filtered complete rank scores before calculating their mean")
    base::mean(x, ..., na.rm = na.rm)
  }), parent = environment(f))
  run <- function(fn) {
    capture.output(p <- fn(d, "id", "score", method.by = "method", use_rank = FALSE,
                           scale_x = "zscore", show.label = FALSE))
    p$data
  }
  expect_identical(run(f), run(PlotRankCor))
})

test_that("Opposite rank method flags establish both observed methods", {
  n <- 540L
  d <- data.frame(id = rep(seq_len(n), 2L), score = c(seq_len(n), 2 * seq_len(n)),
                  method = rep(c(FALSE, TRUE), each = n))
  f <- PlotRankCor
  environment(f) <- list2env(list(any = function(...) {
    if (identical(substitute(list(...))[[2L]], quote(method_values))) stop("scanned a known two-method logical vector")
    base::any(...)
  }), parent = environment(f))
  run <- function(fn) {
    capture.output(p <- fn(d, "id", "score", method.by = "method", show.label = FALSE))
    p$data
  }
  expect_identical(run(f), run(PlotRankCor))
})

test_that("Negative incomplete correlation axes need no sign vector", {
  n <- 1150L
  d <- data.frame(item = rep(sprintf("g%04d", seq_len(n)), 2L),
                  method = rep(c("A", "B"), each = n), score = c(-seq_len(n), sqrt(seq_len(n))))
  d[["score"]][17L] <- NA_real_
  f <- PlotRankCor
  environment(f) <- list2env(list(sign = function(x) {
    if (length(x) == n) stop("built a sign mask for negative correlation scores")
    base::sign(x)
  }), parent = environment(f))
  run <- function(fn) {
    invisible(capture.output(p <- fn(d, "item", "score", method.by = "method",
      use_rank = FALSE, scale_x = "log1p", show.label = FALSE)))
    p[["data"]]
  }
  expect_identical(run(f), run(PlotRankCor))
})

test_that("Correlation centering reuses the finite rows found by scaling", {
  n <- 1220L
  d <- data.frame(item = rep(sprintf("x%04d", seq_len(n)), 2L),
                  method = rep(c("A", "B"), each = n), score = c(seq_len(n), sqrt(seq_len(n))))
  d[["score"]][c(7L, 19L, n + 4L)] <- NA_real_
  f <- PlotRankCor
  environment(f) <- list2env(list(is.finite = function(x) {
    if (identical(substitute(x), quote(x)) && length(x) == n &&
        any(vapply(sys.calls(), function(cl) identical(cl[[1L]], quote(.center_scale_vec)), logical(1L))))
      stop("recomputed finite rows while centering correlation axes")
    base::is.finite(x)
  }), parent = environment(f))
  run <- function(fn) {
    invisible(capture.output(p <- fn(d, "item", "score", method.by = "method",
      use_rank = FALSE, scale_x = "minmax", scale_y = "zscore", show.label = FALSE)))
    p[["data"]]
  }
  expect_identical(run(f), run(PlotRankCor))
})

test_that("Distinct rank correlation group endpoints skip constant range checks", {
  n <- 1200L
  d <- data.frame(item = rep(sprintf("g%04d", seq_len(n)), 2L),
                  method = rep(c("a", "b"), each = n),
                  group = factor(rep(c(rep("A", n / 2L), rep("B", n / 2L)), 2L)),
                  score = c(seq_len(n), sqrt(seq_len(n))))
  f <- PlotRankCor
  environment(f) <- list2env(list(min = function(..., na.rm = FALSE) {
    if (identical(substitute(list(...))[[2L]], quote(unclass(wide_key))))
      stop("scanned all rank group codes despite distinct endpoints")
    base::min(..., na.rm = na.rm)
  }), parent = environment(f))
  run <- function(fn) {
    invisible(capture.output(p <- fn(d, "item", "score", method.by = "method",
      group.by = "group", use_rank = FALSE, show.label = FALSE)))
    p[["data"]]
  }
  expect_identical(run(f), run(PlotRankCor))
})

test_that("Rank correlation scaling reuses incomplete axis availability", {

  n <- 1240L
  d <- data.frame(item = rep(sprintf("g%04d", seq_len(n)), 2L),
                  method = rep(c("A", "B"), each = n), score = c(seq_len(n), sqrt(seq_len(n))))
  d[["score"]][c(6L, 9L, n + 3L)] <- NA_real_
  f <- PlotRankCor
  environment(f) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(x)) && length(x) == n &&
        any(vapply(sys.calls(), function(cl) identical(cl[[1L]], quote(.scale_vec)), logical(1L))))
      stop("rebuilt a missing-value mask while scaling correlation axes")
    base::is.na(x)
  }), parent = environment(f))
  run <- function(fn) {
    invisible(capture.output(p <- fn(d, "item", "score", method.by = "method",
      use_rank = FALSE, scale_x = "minmax", scale_y = "zscore", show.label = FALSE)))
    p[["data"]]
  }
  expect_identical(run(f), run(PlotRankCor))
  expect_equal(sum(is.na(run(f)[["A"]])), 2L)

})

test_that("Shared incomplete correlation coordinates have one finite mask", {

  n <- 1260L
  score <- seq_len(n) / 10
  score[c(15L, 101L)] <- NA_real_
  d <- data.frame(item = rep(sprintf("k%04d", seq_len(n)), 2L),
                  method = rep(c("A", "B"), each = n), score = c(score, score))
  f <- PlotRankCor
  environment(f) <- list2env(list(is.finite = function(x) {
    if (identical(substitute(x), quote(y)) && length(x) == n)
      stop("rebuilt shared finite correlation coordinates")
    base::is.finite(x)
  }), parent = environment(f))
  run <- function(fn) {
    invisible(capture.output(p <- fn(d, "item", "score", method.by = "method", use_rank = FALSE,
                                    scale_x = "minmax", scale_y = "minmax", show.label = FALSE)))
    attr(p, "cor_results")
  }
  expect_identical(run(f), run(PlotRankCor))

})

test_that("Unicode correlation summaries measure one width per group", {

  names <- c("\u5217\u4e00", "\u5217\u4e8c", "Alpha", "Beta", "Gamma", "Delta")
  d <- expand.grid(item = letters[1:4], group = names, method = c("M1", "M2"))
  d$score <- rep(c(4, 1, 3, 2), 2L * length(names))
  f <- PlotRankCor
  environment(f) <- list2env(list(nchar = function(x, ...) {
    if (identical(substitute(x), quote(combined))) stop("measured a growing correlation subtitle line")
    base::nchar(x, ...)
  }), parent = environment(f))
  draw <- function(fn) {
    invisible(capture.output(p <- fn(d, "item", "score", method.by = "method", group.by = "group")))
    p$labels$subtitle
  }
  expect_identical(draw(f), draw(PlotRankCor))
  expect_true(all(nchar(strsplit(draw(f), "\n", fixed = TRUE)[[1L]], type = "width") <= 80L))

})

test_that("Distinct score endpoints bypass constant rank value scans", {
  n <- 420L
  d <- data.frame(item = rep(sprintf("k%03d", seq_len(n)), 2L),
                  method = rep(c("up", "down"), each = n),
                  score = c(seq_len(n), rev(seq_len(n))))
  f <- PlotRankCor
  environment(f) <- list2env(list(min = function(x, ...) {
    if (length(x) == n && identical(substitute(x), quote(values))) stop("performed redundant work")
    base::min(x, ...)
  }), parent = environment(f))
  run <- function(fn) {
    invisible(capture.output(out <- fn(d, "item", "score", method.by = "method", show.label = FALSE)))
    out$data
  }
  expect_identical(run(f), run(PlotRankCor))
})

test_that("Long shuffled descending-end rank groups reuse their signed keys", {
  n <- 1200L
  scores <- c(n, seq.int(1L, n - 2L), 1L)
  d <- data.frame(item = rep(sprintf("q%04d", seq_len(n)), 2L),
                  method = rep(c("A", "B"), each = n), score = c(scores, seq_len(n)))
  f <- PlotRankCor
  environment(f) <- list2env(list("-" = function(a, b) {
    if (missing(b) && identical(substitute(a), quote(values)) &&
        length(a) == n && a[[1L]] == n && a[[n]] == 1L) stop("performed redundant work")
    if (missing(b)) base::"-"(a) else base::"-"(a, b)
  }), parent = environment(f))
  run <- function(fn) {
    invisible(capture.output(out <- fn(d, "item", "score", method.by = "method", show.label = FALSE)))
    out$data
  }
  expect_identical(run(f), run(PlotRankCor))
})

test_that("Undersized correlation groups need no coordinate slices", {
  d <- expand.grid(item = letters[1:2], group = c("east", "west"), method = c("a", "b"))
  d$score <- seq_len(nrow(d))
  f <- PlotRankCor
  environment(f) <- list2env(list("[" = function(x, ...) {
    if (identical(substitute(x), quote(x_all))) stop("performed redundant work")
    base::"["(x, ...)
  }), parent = environment(f))
  run <- function(fn) {
    invisible(capture.output(out <- fn(d, "item", "score", method.by = "method",
                                      group.by = "group", use_rank = FALSE, show.label = FALSE)))
    attr(out, "cor_results")
  }
  expect_identical(run(f), run(PlotRankCor))
  expect_true(all(is.na(run(f)$rho)))
})

test_that("Interleaved descending-ended ranking methods skip a full signed probe", {
  n <- 650L
  d <- data.frame(item = rep(seq_len(n), each = 2L),
                  method = factor(rep(c("B", "A"), n), levels = c("A", "B")),
                  score = seq_len(2L * n))
  f <- PlotRankCor
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(rank_groups)) && length(x) == nrow(d)) stop("performed redundant work")
    base::"-"(x, ...)
  }), parent = environment(f))
  run <- function(fn, ...) {
    invisible(capture.output(out <- fn(d, "item", "score", method.by = "method", show.label = FALSE, ...)))
    list(data = out$data, correlation = attr(out, "cor_results"))
  }
  expect_identical(run(f), run(PlotRankCor))
})

test_that("Descending integer rank scores need no intermediate double vector", {
  n <- 650L
  d <- data.frame(item = rep(seq_len(n), 2L), method = rep(c("A", "B"), each = n),
                  score = c(seq.int(n, 1L), seq_len(n)))
  f <- PlotRankCor
  environment(f) <- list2env(list("as.double" = function(x, ...) {
    if (identical(substitute(x), quote(values)) && is.integer(x) && length(x) == n) stop("performed redundant work")
    base::"as.double"(x, ...)
  }), parent = environment(f))
  run <- function(fn, ...) {
    invisible(capture.output(out <- fn(d, "item", "score", method.by = "method", show.label = FALSE, ...)))
    list(data = out$data, correlation = attr(out, "cor_results"))
  }
  expect_identical(run(f), run(PlotRankCor))
})

test_that("Constant scaled rank axes use the established average rank", {
  n <- 1500L
  d <- data.frame(item = rep(seq_len(n), 2L), method = rep(c("A", "B"), each = n),
                  score = c(rep.int(4, n), seq_len(n)))
  f <- PlotRankCor
  environment(f) <- list2env(list(getNamespaceExports = function(ns) {
    if (identical(ns, "vctrs") &&
        any(vapply(sys.calls(), function(cl) identical(cl[[1L]], quote(.scale_vec)), logical(1L)))) {
      stop("performed redundant work")
    }
    base::getNamespaceExports(ns)
  }), parent = environment(f))
  run <- function(fn, ...) {
    invisible(capture.output(out <- fn(d, "item", "score", method.by = "method", show.label = FALSE, ...)))
    list(data = out$data, correlation = attr(out, "cor_results"))
  }
  expect_identical(run(f, use_rank = FALSE, scale_x = "rank"), run(PlotRankCor, use_rank = FALSE, scale_x = "rank"))
})
