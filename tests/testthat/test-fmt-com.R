com_plot <- function(data = iris) {
  ggplot2::ggplot(data, ggplot2::aes(Species, Sepal.Length)) +
    ggplot2::geom_boxplot()
}

com_stat <- function(plot) {
  built <- ggplot2::ggplot_build(plot)
  unique(built$data[[length(built$data)]][, c("PANEL", "group1", "group2", "p", "p.adj", "label", "xmin", "xmax")])
}

test_that("comparison option containers and scalar selectors validate before plots", {
  expect_error(fmt_com(stop("plot evaluated"), method.args = data.frame(paired = FALSE)), "method.args")
  expect_error(fmt_com(stop("plot evaluated"), label = matrix("p.signif")), "label")
  expect_error(fmt_com(stop("plot evaluated"), method.args = list(paired = TRUE, id = matrix("id"))), "id")
  expect_error(fmt_com(stop("plot evaluated"), group.by = matrix("x.var")), "group.by")
})

test_that("comparison flags fail before resolving statistical data", {
  for (bad in list(1, NA, matrix(TRUE), c(TRUE, FALSE))) {
    expect_error(fmt_com(stop("plot evaluated"), method.args = list(paired = bad)), "paired")
    expect_error(fmt_com(stop("plot evaluated"), inherit.aes = bad), "inherit.aes")
  }
})

test_that("comparisons resolve observed groups in displayed scale order", {
  p <- com_plot(subset(iris, Species != "versicolor"))
  expect_error(fmt_com(p, com_method = list(c("setosa", "versicolor"))),
               "observed")
  s <- com_stat(fmt_com(p, com_method = list(c("setosa", "virginica"))))
  expect_equal(as.numeric(s$xmin), 1)
  expect_equal(as.numeric(s$xmax), 2)

  p <- com_plot() + ggplot2::scale_x_discrete(
    limits = c("virginica", "setosa", "versicolor")
  )
  s <- com_stat(fmt_com(p, com_method = list(c("setosa", "versicolor"))))
  expect_equal(as.numeric(s$xmin), 2)
  expect_equal(as.numeric(s$xmax), 3)
  expected <- stats::wilcox.test(iris$Sepal.Length[iris$Species == "setosa"],
                                iris$Sepal.Length[iris$Species == "versicolor"])$p.value
  expect_equal(s$p, signif(expected, 3), tolerance = 0.01)
  s <- com_stat(fmt_com(p))
  expect_equal(as.numeric(s$xmin), c(1, 2))
  expect_equal(as.numeric(s$xmax), c(2, 3))
})

test_that("automatic comparisons use the groups available in each facet", {
  d <- rbind(transform(subset(iris, Species != "setosa"), panel = "A"),
             transform(subset(iris, Species != "versicolor"), panel = "B"))
  p <- com_plot(d) + ggplot2::facet_wrap(~panel, scales = "free_x")
  s <- com_stat(fmt_com(p))
  expect_equal(nrow(s), 2L)
  expect_equal(as.numeric(s$xmin), c(1, 1))
  expect_equal(as.numeric(s$xmax), c(2, 2))
})

test_that("adjusted labels and custom templates preserve the raw-label default", {
  set.seed(401)
  d <- data.frame(Species = rep(LETTERS[1:5], each = 20),
                  Sepal.Length = rnorm(100) + rep(seq(0, .8, length.out = 5), each = 20))
  p <- com_plot(d)
  s <- com_stat(fmt_com(p, com_method = "all", method = "t_test",
                       p.adjust.method = "bonferroni", label = "p.adj.signif"))
  changed <- s$p < .05 & s$p.adj >= .05
  expect_equal(sum(changed), 1L)
  expect_equal(s$label[changed], "ns")
  raw <- com_stat(fmt_com(p, com_method = "all", method = "t_test",
                         p.adjust.method = "bonferroni"))
  expect_equal(raw$label[changed], "*")
  formatted <- com_stat(fmt_com(p, label = "p.adj.format"))
  expect_type(formatted$label, "character")
  custom <- com_stat(fmt_com(p, label = "adjusted {p.adj.format}"))
  expect_equal(startsWith(custom$label, "adjusted "), rep(TRUE, nrow(custom)))
})

test_that("extra arguments override defaults without duplicate matching", {
  p <- com_plot()
  q <- fmt_com(p, method = "t_test", method.args = list(paired = TRUE),
               com_method = list(c("setosa", "versicolor")), fontface = "plain",
               symnum.args = list(cutpoints = c(0, .05, Inf), symbols = c("yes", "no")))
  s <- com_stat(q)
  expected <- stats::t.test(iris$Sepal.Length[iris$Species == "setosa"],
                           iris$Sepal.Length[iris$Species == "versicolor"], paired = TRUE)$p.value
  expect_equal(s$p, signif(expected, 3), tolerance = 0.01)
  expect_equal(s$label, "yes")
  expect_equal(q$layers[[2]]$aes_params$fontface, "plain")
  q <- fmt_com(p, method = "t_test", method.args = list(alternative = "greater"),
               com_method = list(c("setosa", "versicolor")))
  expect_equal(com_stat(q)$p, 1)
  expect_error(fmt_com(p, method.args = list(comparisons = list(c(1, 2)))),
               "com_method")
  expect_equal(length(p$layers), 1L)
})

test_that("explicit grouping controls retain the intended comparison variable", {
  d <- transform(ToothGrowth, dose = factor(dose))
  p <- ggplot2::ggplot(d, ggplot2::aes(dose, len, group = interaction(dose, supp))) +
    ggplot2::geom_boxplot()
  actual <- com_stat(fmt_com(p, group.by = "x.var", method = "t_test"))
  expected <- com_stat(p + ggpubr::geom_pwc(group.by = "x.var", method = "t_test"))
  expected_p <- vapply(split(d, d$dose), function(part) {
    stats::t.test(len ~ supp, data = part)$p.value
  }, numeric(1))
  expect_equal(actual$p, unname(signif(expected_p, 3)))
  expect_equal(as.numeric(actual$xmin), as.numeric(expected$xmin))
  expect_equal(as.numeric(actual$xmax), as.numeric(expected$xmax))

  p <- ggplot2::ggplot(d, ggplot2::aes(dose, len, fill = supp)) + ggplot2::geom_boxplot()
  s <- com_stat(fmt_com(p, group.by = "x.var", method = "t_test",
                       com_method = list(c("OJ", "VC"))))
  expect_equal(nrow(s), 3L)
  s <- com_stat(fmt_com(p, group.by = "legend.var", method = "t_test"))
  expect_equal(nrow(s), 4L)
  q <- fmt_com(p, mapping = ggplot2::aes(group = supp), method = "t_test")
  expect_equal(nrow(com_stat(q)), 3L)

  subjects <- transform(iris, subject = rep(seq_len(50), 3))
  trajectories <- com_plot(subjects) + ggplot2::aes(group = subject)
  mapping_before <- trajectories$mapping$group
  expect_equal(com_stat(fmt_com(trajectories))$p, com_stat(fmt_com(com_plot()))$p)
  expect_identical(trajectories$mapping$group, mapping_before)
})

test_that("full-family methods filter requested pairs and display available P values", {
  p <- com_plot()
  pair <- list(c("setosa", "versicolor"))
  for (method in c("dunn_test", "tukey_hsd", "games_howell_test")) {
    s <- com_stat(fmt_com(p, method = method, com_method = pair))
    expect_equal(nrow(s), 1L, info = method)
    expect_equal(as.numeric(s$xmin), 1, info = method)
    expect_equal(as.numeric(s$xmax), 2, info = method)
    expect_equal(nzchar(s$label), TRUE, info = method)
    expect_equal(nrow(com_stat(fmt_com(p, method = method))), 2L, info = method)
    expect_equal(nrow(com_stat(fmt_com(p, method = method, com_method = "all"))), 3L,
                 info = method)
  }
  dunn <- rstatix::dunn_test(iris, Sepal.Length ~ Species)
  expected <- dunn$p.adj[dunn$group1 == "setosa" & dunn$group2 == "versicolor"]
  expect_equal(com_stat(fmt_com(p, method = "dunn_test", com_method = pair))$p.adj,
               expected)
})

test_that("nested containers retain layout, annotations and protected cells", {
  p <- com_plot()
  pw <- (p | p) / (p | p) + patchwork::plot_annotation(title = "Comparisons")
  q <- fmt_com(pw)
  counts <- function(x) {
    if (inherits(x, "patchwork")) {
      return(unlist(lapply(seq_along(x), function(i) counts(x[[i]]))))
    }
    length(x$layers)
  }
  expect_equal(counts(q), rep(2L, 4))
  expect_identical(q$patches$layout, pw$patches$layout)
  expect_identical(q$patches$annotation, pw$patches$annotation)
  grDevices::pdf(file = NULL)
  device <- grDevices::dev.cur()
  tryCatch(expect_s3_class(patchwork::patchworkGrob(q), "gtable"),
           finally = grDevices::dev.off(device))
  expect_equal(counts(pw), rep(1L, 4))
  expect_identical(pw[[1]][[1]]$data, iris)

  mixed <- p + patchwork::plot_spacer() + patchwork::guide_area() +
    patchwork::wrap_elements(full = p)
  q <- fmt_com(mixed)
  expect_equal(length(q[[1]]$layers), 2L)
  for (i in 2:4) expect_identical(q[[i]], mixed[[i]])
  inset <- p + patchwork::inset_element(p, .6, .6, 1, 1)
  q <- fmt_com(inset)
  expect_equal(length(q[[1]]$layers), 2L)
  expect_identical(q[[2]], inset[[2]])
  named <- list(first = p, second = pw)
  expect_equal(names(fmt_com(named)), names(named))
})

com_y <- function(plot) {
  b <- ggplot2::ggplot_build(plot)
  d <- b$data[[length(b$data)]]
  d[d$x != d$xend, c("PANEL", "y")]
}

test_that("bracket positions use data units and panel-local transformed ranges", {
  p <- com_plot()
  expect_equal(com_y(fmt_com(p, label.y = 8))$y[1], 8)
  expect_equal(com_y(fmt_com(p, label.y = 8, bracket.nudge.y = .1))$y[1], 8.36)
  q <- p + ggplot2::scale_y_log10()
  expect_equal(com_y(fmt_com(q, label.y = 8))$y[1], log10(8))
  limits <- range(log10(iris$Sepal.Length))
  expected <- limits[1] + .9 * diff(limits)
  expect_equal(com_y(fmt_com(q, label.y.prop = .9))$y[1], unname(expected))
  expect_equal(com_y(fmt_com(q, label.y = 8, label.y.prop = .2))$y[1], log10(8))

  d <- rbind(transform(iris, panel = "small"),
             transform(iris, Sepal.Length = Sepal.Length * 100, panel = "large"))
  q <- com_plot(d) + ggplot2::facet_wrap(~panel, scales = "free_y")
  y <- com_y(fmt_com(q, label.y.prop = .9))
  first <- y$y[!duplicated(y$PANEL)]
  expect_equal(first, c(754, 7.54))
})

test_that("invalid comparison and position arguments fail before drawing", {
  p <- com_plot()
  for (bad in list(list(), list(c("setosa", "setosa")), list(c("setosa", NA)),
                  list(c("setosa", "versicolor"), c("versicolor", "setosa")))) {
    expect_error(fmt_com(p, com_method = bad), "com_method")
  }
  for (bad in list(-.1, 2, NA_real_, c(.5, .9), "high")) {
    expect_error(fmt_com(p, label.y.prop = bad), "label.y.prop")
  }
  expect_error(fmt_com(p, label.y = Inf), "label.y")
  expect_error(fmt_com(p, tip.length = -.1), "tip.length")
  expect_error(fmt_com(p, step.increase = NA_real_), "step.increase")
  expect_error(fmt_com(p, size = -1), "size")
  expect_error(fmt_com(p, method.args = 1), "method.args")
  expect_error(fmt_com(p, method.args = list(TRUE)), "method.args")
  expect_error(fmt_com(p, method.args = list(paired = TRUE, paired = FALSE)), "method.args")
  expect_error(fmt_com(p, y.position = 8), "label.y")
  expect_error(fmt_com(com_plot(subset(iris, Species == "setosa"))), "two")
  expect_error(fmt_com(ggplot2::ggplot(iris, ggplot2::aes(Sepal.Width, Sepal.Length)) +
                         ggplot2::geom_point()), "categorical")
})

test_that("statistical sources resolve layer mappings and explicit overrides", {
  root <- com_plot()
  layer_only <- ggplot2::ggplot() +
    ggplot2::geom_boxplot(data = iris, ggplot2::aes(Species, Sepal.Length))
  expect_equal(com_stat(fmt_com(layer_only))$p, com_stat(fmt_com(root))$p)
  partial <- ggplot2::ggplot(iris, ggplot2::aes(Species)) +
    ggplot2::geom_boxplot(ggplot2::aes(y = Sepal.Length))
  expect_equal(com_stat(fmt_com(partial))$p, com_stat(fmt_com(root))$p)
  d <- subset(iris, Species != "versicolor")
  q <- fmt_com(root, data = d, com_method = list(c("setosa", "virginica")))
  expect_equal(com_stat(q)$p, com_stat(fmt_com(com_plot(d)))$p)
  expect_error(fmt_com(root, data = d, com_method = list(c("setosa", "versicolor"))), "observed")
  ambiguous <- layer_only + ggplot2::geom_point(data = d, ggplot2::aes(Species, Sepal.Length))
  expect_error(fmt_com(ambiguous), "ambiguous")
  expect_equal(com_stat(fmt_com(ambiguous, data = iris,
                               mapping = ggplot2::aes(Species, Sepal.Length)))$p,
               com_stat(fmt_com(root))$p)
  expect_error(fmt_com(root, data = function(d) d), "data.frame")
})

test_that("SPSS user-missing outcomes are omitted before statistical mapping", {
  skip_if_not_installed("haven")
  d <- data.frame(x = rep(c("A", "B"), each = 7),
                  y = c(1, 2, 3, 4, 5, 95, 99, 2, 3, 4, 7, 8, 9, 10))
  expected <- signif(stats::t.test(1:5, c(2, 3, 4, 7, 8, 9, 10))$p.value, 3)
  missing <- list(list(na_values = c(95, 99)), list(na_range = c(95, 99)),
                  list(na_values = 99, na_range = c(95, 98)))
  for (spec in missing) {
    data <- d
    data$y <- do.call(haven::labelled_spss, c(list(x = d$y), spec))
    p <- ggplot2::ggplot(data, ggplot2::aes(x, y * 2)) + ggplot2::geom_point()
    q <- fmt_com(p, method = "t_test", na.rm = TRUE)
    s <- unique(ggplot2::ggplot_build(q)$data[[2]][, c("n1", "n2", "p")])
    expect_equal(s$n1, 5L)
    expect_equal(s$n2, 7L)
    expect_equal(s$p, expected)
    expect_identical(p$data, data)
  }
})

test_that("SPSS omissions apply to plot, layer and explicit statistical sources", {
  skip_if_not_installed("haven")
  d <- data.frame(x = rep(c("A", "B", "missing"), each = 6),
                  y = c(1, 2, 3, 5, 7, 9, 2, 3, 4, 7, 8, 10, rep(99, 6)))
  d$x <- haven::labelled_spss(d$x, na_values = "missing")
  d$y <- haven::labelled_spss(d$y, na_values = 99)
  p <- ggplot2::ggplot(d, ggplot2::aes(factor(x), y * 2)) + ggplot2::geom_point()
  layer <- ggplot2::ggplot() +
    ggplot2::geom_point(data = d, ggplot2::aes(factor(x), y * 2))
  expected <- signif(stats::t.test(c(1, 2, 3, 5, 7, 9), c(2, 3, 4, 7, 8, 10))$p.value, 3)
  plots <- list(fmt_com(p, method = "t_test", na.rm = TRUE),
                 fmt_com(layer, method = "t_test", na.rm = TRUE),
                 fmt_com(ggplot2::ggplot(), data = d,
                         mapping = ggplot2::aes(factor(x), y * 2),
                         method = "t_test", na.rm = TRUE))
  for (plot in plots) {
    s <- com_stat(plot)
    expect_equal(nrow(s), 1L)
    expect_equal(s$p, expected)
  }
  expect_identical(p$data, d)
  expect_identical(layer$layers[[1]]$data, d)
  expect_error(fmt_com(p, com_method = list(c("A", "missing"))), "observed")

  only_missing <- data.frame(x = rep(c("A", "B", "C"), each = 6), y = d$y)
  p <- ggplot2::ggplot(only_missing, ggplot2::aes(x, y)) + ggplot2::geom_point()
  expect_error(fmt_com(p, com_method = list(c("A", "C"))), "observed")
  only_missing$y <- haven::labelled_spss(rep(99, nrow(only_missing)), na_values = 99)
  p$data <- only_missing
  expect_error(fmt_com(p), "finite numeric observations")
})

test_that("SPSS omissions retain row alignment for paired tests", {
  skip_if_not_installed("haven")
  d <- data.frame(id = rep(1:5, 2), x = rep(c("A", "B"), each = 5),
                  y = c(1, 2, 4, 8, 99, 99, 5, 5, 9, 16))
  d$y <- haven::labelled_spss(d$y, na_values = 99)
  expected <- signif(stats::t.test(c(2, 4, 8), c(5, 5, 9), paired = TRUE)$p.value, 3)
  for (id in list(NULL, "id")) {
    data <- if (is.null(id)) d else d[c(1:5, 10:6), ]
    p <- ggplot2::ggplot(data, ggplot2::aes(x, y)) + ggplot2::geom_point()
    q <- fmt_com(p, method = "t_test", method.args = list(paired = TRUE, id = id),
                 na.rm = TRUE)
    s <- unique(ggplot2::ggplot_build(q)$data[[2]][, c("n1", "n2", "p")])
    expect_equal(s$n1, 3L)
    expect_equal(s$n2, 3L)
    expect_equal(s$p, expected)
    expect_identical(p$data, data)
  }
})

test_that("SPSS outcome omissions preserve the original facet values", {
  skip_if_not_installed("haven")
  d <- data.frame(x = rep(rep(c("A", "B"), each = 6), 2),
                  y = rep(c(1, 2, 3, 4, 5, 99, 2, 3, 4, 7, 8, 9), 2),
                  panel = rep(c(1, 99), each = 12))
  d$y <- haven::labelled_spss(d$y, na_values = 99)
  d$panel <- haven::labelled_spss(d$panel, na_values = 99)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(~panel)
  before <- ggplot2::ggplot_build(p)$layout$layout
  q <- fmt_com(p, method = "t_test", na.rm = TRUE)
  built <- ggplot2::ggplot_build(q)
  expect_identical(built$layout$layout, before)
  s <- unique(built$data[[2]][, c("PANEL", "n1", "n2", "p")])
  expected <- signif(stats::t.test(1:5, c(2, 3, 4, 7, 8, 9))$p.value, 3)
  expect_equal(s$n1, rep(5L, 2))
  expect_equal(s$n2, rep(6L, 2))
  expect_equal(s$p, rep(expected, 2))
  expect_identical(p$data, d)
})

test_that("SPSS outcomes mapped from an environment omit user-missing values", {
  skip_if_not_installed("haven")
  d <- data.frame(x = rep(c("A", "B"), each = 6),
                  .fmt_com_x = 1:12, .fmt_com_y = 12:1)
  outcome <- haven::labelled_spss(c(1, 2, 3, 4, 5, 99, 2, 3, 4, 7, 8, 9),
                                 na_values = 99)
  original <- outcome
  p <- ggplot2::ggplot(d, ggplot2::aes(x, .env$outcome)) + ggplot2::geom_point()
  q <- fmt_com(p, method = "t_test", na.rm = TRUE)
  s <- unique(ggplot2::ggplot_build(q)$data[[2]][, c("n1", "n2", "p")])
  expected <- signif(stats::t.test(1:5, c(2, 3, 4, 7, 8, 9))$p.value, 3)
  expect_equal(s$n1, 5L)
  expect_equal(s$n2, 6L)
  expect_equal(s$p, expected)
  expect_identical(p$data, d)
  expect_identical(outcome, original)
})

test_that("SPSS environment vectors are normalized before mapping transformations", {
  skip_if_not_installed("haven")
  d <- data.frame(x = rep(c("A", "B"), each = 6))
  outcome <- haven::labelled_spss(c(1, 2, 3, 4, 5, 99, 2, 3, 4, 7, 8, 9),
                                 na_values = 99)
  external <- data.frame(outcome = outcome)
  original <- outcome
  original_external <- external
  twice <- function(z) z * 2
  stage <- function(z) z * 2
  key <- "outcome"
  nested <- rlang::quo(.env$outcome)
  mappings <- list(ggplot2::aes(x, .env$outcome * 2),
                    ggplot2::aes(x, outcome * 2),
                    ggplot2::aes(x, .env[[key]] * 2),
                    ggplot2::aes(x, .env$external$outcome * 2),
                    ggplot2::aes(x, .env$external[, "outcome"] * 2),
                    ggplot2::aes(x, .env$twice(.env$outcome)),
                    ggplot2::aes(x, (function(z) z * 2)(.env$outcome)),
                    ggplot2::aes(x, 1 + stage(.env$outcome)),
                    ggplot2::aes(x, (!!nested) * 2),
                    ggplot2::aes(x, (!!outcome) * 2))
  expected <- signif(stats::t.test(1:5, c(2, 3, 4, 7, 8, 9))$p.value, 3)
  for (mapping in mappings) {
    p <- ggplot2::ggplot(d, mapping) + ggplot2::geom_point()
    q <- fmt_com(p, method = "t_test", na.rm = TRUE)
    s <- unique(ggplot2::ggplot_build(q)$data[[2]][, c("n1", "n2", "p")])
    expect_equal(s$n1, 5L)
    expect_equal(s$n2, 6L)
    expect_equal(s$p, expected)
    expect_identical(p$data, d)
  }
  p <- ggplot2::ggplot(d, ggplot2::aes(x, log(.env$outcome))) + ggplot2::geom_point()
  expected_log <- signif(stats::t.test(log(1:5), log(c(2, 3, 4, 7, 8, 9)))$p.value, 3)
  expect_equal(com_stat(fmt_com(p, method = "t_test", na.rm = TRUE))$p, expected_log)
  with_stage <- d
  with_stage$stage <- outcome
  p <- ggplot2::ggplot(with_stage, ggplot2::aes(x, 1 + stage * 2)) +
    ggplot2::geom_point()
  expect_equal(com_stat(fmt_com(p, method = "t_test", na.rm = TRUE))$p, expected)
  expect_identical(p$data, with_stage)
  shadowed <- d
  shadowed$outcome <- as.numeric(outcome)
  p <- ggplot2::ggplot(shadowed, ggplot2::aes(x, outcome * 2)) + ggplot2::geom_point()
  expected_plain <- signif(stats::t.test(outcome ~ x, data = shadowed)$p.value, 3)
  expect_equal(com_stat(fmt_com(p, method = "t_test", na.rm = TRUE))$p, expected_plain)
  expect_identical(outcome, original)
  expect_identical(external, original_external)
})

test_that("ordinary missing comparison subsets do not depend on SPSS columns", {
  d <- expand.grid(id = 1:5, g = c("A", "B", NA_character_),
                    x = c("left", "right"), KEEP.OUT.ATTRS = FALSE,
                    stringsAsFactors = FALSE)
  d$y <- d$id + ifelse(is.na(d$g), 3, ifelse(d$g == "B", 1, 0))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, fill = g)) + ggplot2::geom_point()
  actual <- com_stat(fmt_com(p, group.by = "legend.var", method = "t_test"))
  expected_data <- d[!is.na(d$g), ]
  clean <- ggplot2::ggplot(expected_data, ggplot2::aes(x, y, fill = g)) +
    ggplot2::geom_point()
  expected <- com_stat(fmt_com(clean, group.by = "legend.var", method = "t_test"))
  expect_equal(actual, expected)
  expect_identical(p$data, d)
  if (requireNamespace("haven", quietly = TRUE)) {
    unrelated <- p
    unrelated$data$unused <- haven::labelled_spss(rep(1, nrow(d)), na_values = 99)
    expect_equal(com_stat(fmt_com(unrelated, group.by = "legend.var", method = "t_test")),
                 expected)
  }
})

test_that("SPSS missing comparison groups are omitted within grouped subsets", {
  skip_if_not_installed("haven")
  d <- expand.grid(subject = 1:6, g = c("A", "B", "missing"),
                    x = c("left", "right"), panel = c(1, 99),
                    KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)
  d$y <- d$subject + ifelse(d$g == "B", c(1, 2, 1, 3, 2, 5)[d$subject], 0)
  d$y[d$g == "A" & d$subject == 6 | d$g == "B" & d$subject == 1] <- 99
  d$g <- haven::labelled_spss(d$g, na_values = "missing")
  d$y <- haven::labelled_spss(d$y, na_values = 99)
  d$panel <- haven::labelled_spss(d$panel, na_values = 99)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, fill = factor(g))) +
    ggplot2::geom_point() + ggplot2::facet_wrap(~panel)
  external_group <- d$g
  plain <- data.frame(x = d$x, y = as.numeric(haven::zap_missing(d$y)),
                       panel = as.numeric(d$panel))
  external <- ggplot2::ggplot(plain, ggplot2::aes(x, y)) +
    ggplot2::geom_point(na.rm = TRUE) + ggplot2::facet_wrap(~panel)
  plots <- list(fmt_com(p, group.by = "legend.var", method = "t_test", na.rm = TRUE),
                 fmt_com(external, group.by = "legend.var", method = "t_test",
                         mapping = ggplot2::aes(group = .env$external_group), na.rm = TRUE))
  for (plot in plots) {
    built <- ggplot2::ggplot_build(plot)$data[[2]]
    s <- unique(built[, c("PANEL", "xmin", "xmax", "n1", "n2")])
    expect_equal(nrow(s), 4L)
    expect_equal(s$n1, rep(5L, 4))
    expect_equal(s$n2, rep(5L, 4))
  }
  q <- fmt_com(p, group.by = "x.var", method = "t_test", na.rm = TRUE,
               method.args = list(paired = TRUE, id = "subject"), label.y = c(20, 30))
  built <- ggplot2::ggplot_build(q)
  expect_identical(built$layout$layout, ggplot2::ggplot_build(p)$layout$layout)
  s <- unique(built$data[[2]][, c("PANEL", "xmin", "xmax", "n1", "n2", "p")])
  expected <- signif(stats::t.test(2:5, c(4, 4, 7, 7), paired = TRUE)$p.value, 3)
  expect_equal(nrow(s), 4L)
  expect_equal(s$n1, rep(4L, 4))
  expect_equal(s$n2, rep(4L, 4))
  expect_equal(s$p, rep(expected, 4))
  expect_identical(p$data, d)
})

test_that("missing panel pairs are skipped and retained scale gaps stay aligned", {
  p <- com_plot(subset(iris, Species != "versicolor")) +
    ggplot2::scale_x_discrete(drop = FALSE)
  s <- com_stat(fmt_com(p))
  expect_equal(as.numeric(s$xmin), 1)
  expect_equal(as.numeric(s$xmax), 3)
  d <- rbind(transform(subset(iris, Species != "setosa"), panel = "A"),
             transform(subset(iris, Species != "versicolor"), panel = "B"))
  q <- com_plot(d) + ggplot2::facet_wrap(~panel)
  s <- com_stat(fmt_com(q, com_method = list(c("setosa", "virginica"))))
  expect_equal(nrow(s), 1L)
  expect_equal(as.character(s$PANEL), "2")

  d <- subset(transform(ToothGrowth, dose = factor(dose)), dose != "1")
  p <- ggplot2::ggplot(d, ggplot2::aes(dose, len, fill = supp)) +
    ggplot2::geom_boxplot() + ggplot2::scale_x_discrete(drop = FALSE)
  s <- com_stat(fmt_com(p, group.by = "x.var", method = "t_test"))
  expect_equal(as.numeric(s$xmin), c(.8, 2.8))
  expect_equal(as.numeric(s$xmax), c(1.2, 3.2))
  s <- com_stat(fmt_com(p, group.by = "legend.var", method = "t_test"))
  expect_equal(sort(as.numeric(s$xmin)), c(.8, 1.2))
  expect_equal(sort(as.numeric(s$xmax)), c(2.8, 3.2))
})

test_that("reference groups control the comparison family", {
  p <- com_plot()
  s <- com_stat(fmt_com(p, ref.group = 1))
  expect_equal(as.numeric(s$xmin), c(1, 1))
  expect_equal(as.numeric(s$xmax), c(2, 3))
  expected <- com_stat(p + ggpubr::geom_pwc(ref.group = "all"))
  actual <- com_stat(fmt_com(p, ref.group = "all"))
  expect_equal(actual$p, expected$p)
  expect_equal(as.numeric(actual$xmin), c(1, 2, 3))
  expect_equal(as.numeric(actual$xmax), c(1, 2, 3))
  d <- transform(ToothGrowth, dose = factor(dose))
  grouped <- ggplot2::ggplot(d, ggplot2::aes(supp, len, fill = dose)) +
    ggplot2::geom_boxplot()
  s <- com_stat(fmt_com(grouped, group.by = "x.var", ref.group = "0.5"))
  expect_equal(nrow(s), 4L)
  expect_error(fmt_com(p, ref.group = 1, com_method = list(c("setosa", "versicolor"))),
               "ref.group")
})

test_that("numeric reference ranks must select observed displayed groups", {
  p <- com_plot()
  for (rank in c(4, 2^31)) expect_error(fmt_com(p, ref.group = rank), "ref.group.*rank")
  expect_error(fmt_com(p, ref.group = matrix(1)), "ref.group")
  shifted <- p + ggplot2::scale_x_discrete(limits = c("missing", levels(iris$Species)))
  expect_error(fmt_com(shifted, ref.group = 1), "ref.group.*rank")
  expect_equal(com_stat(fmt_com(shifted, ref.group = 4)),
               com_stat(fmt_com(shifted, ref.group = "virginica")))
  sparse <- com_plot(subset(iris, Species != "versicolor")) +
    ggplot2::scale_x_discrete(drop = FALSE)
  expect_error(fmt_com(sparse, ref.group = 2), "ref.group.*rank")
  expect_equal(com_stat(fmt_com(sparse, ref.group = 3)),
               com_stat(fmt_com(sparse, ref.group = "virginica")))
  source <- subset(iris, Species != "versicolor")
  expect_error(fmt_com(p, data = source, ref.group = 2), "ref.group.*rank")
  expect_equal(com_stat(fmt_com(p, data = source, ref.group = 3)),
               com_stat(fmt_com(p, data = source, ref.group = "virginica")))
  missing <- iris
  missing$Sepal.Length[missing$Species == "versicolor"] <- NA_real_
  points <- ggplot2::ggplot(missing, ggplot2::aes(Species, Sepal.Length)) +
    ggplot2::geom_point()
  expect_error(fmt_com(points, ref.group = 2), "ref.group.*rank")
  explicit <- fmt_com(ggplot2::ggplot(), data = iris,
                       mapping = ggplot2::aes(Species, Sepal.Length), ref.group = 2)
  expect_equal(com_stat(explicit), com_stat(fmt_com(p, ref.group = 2)))

  d <- transform(ToothGrowth, dose = factor(dose))
  d$len[d$dose == "1"] <- NA_real_
  grouped <- ggplot2::ggplot(d, ggplot2::aes(supp, len, fill = dose)) +
    ggplot2::geom_point()
  expect_error(fmt_com(grouped, group.by = "x.var", ref.group = 2), "ref.group.*rank")
  expect_error(fmt_com(grouped, group.by = "x.var", ref.group = 4), "ref.group.*rank")
})

test_that("numeric reference ranks retain panel-local free-axis ordering", {
  d <- rbind(transform(subset(iris, Species != "setosa"), panel = "A"),
               transform(subset(iris, Species != "versicolor"), panel = "B"))
  p <- com_plot(d) + ggplot2::facet_wrap(~panel, scales = "free_x")
  expect_equal(com_stat(fmt_com(p, ref.group = 2)),
               com_stat(fmt_com(p, ref.group = "virginica")))
  expect_error(fmt_com(p, ref.group = 3), "ref.group.*rank")
  d <- rbind(transform(iris, panel = "A"),
               transform(subset(iris, Species != "versicolor"), panel = "B"))
  p <- com_plot(d) + ggplot2::facet_wrap(~panel, scales = "free_x")
  actual <- com_stat(fmt_com(p, ref.group = 3))
  expect_equal(nrow(actual), 2L)
  expect_equal(as.character(actual$PANEL), rep("1", 2))
})

test_that("numeric reference layout vectors retain unobserved scale positions", {
  d <- data.frame(x = rep(LETTERS[1:4], each = 6),
                  y = c(1, 2, 3, 4, 5, 6, 2, 3, 5, 7, 9, 10,
                        3, 4, 5, 8, 10, 12, 4, 6, 8, 10, 13, 15))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  source <- d[d$x != "B", ]
  q <- fmt_com(p, data = source, ref.group = 3, method = "t_test",
               label.y = c(20, 30), tip.length = c(.01, .02))
  built <- ggplot2::ggplot_build(q)$data[[2]]
  expect_equal(nrow(built), 6L)
  if (nrow(built)) {
    horizontal <- unique(built[built$y == built$yend, c("group1", "group2", "y")])
    expect_equal(horizontal$y, c(20, 30))
    expected <- com_stat(fmt_com(p, data = source, ref.group = "C", method = "t_test"))
    expect_equal(com_stat(q), expected)
    expected_p <- vapply(c("A", "D"), function(group) {
      signif(stats::t.test(source$y[source$x == "C"], source$y[source$x == group])$p.value, 3)
    }, numeric(1))
    # Match the backend's reported precision after the independent tests.
    expect_equal(com_stat(q)$p, rstatix::p_round(unname(expected_p)))
    expect_equal(as.numeric(expected$xmin), rep(3, 2))
    expect_equal(as.numeric(expected$xmax), c(1, 4))
    expect_equal(built$yend[1:2] - built$y[1:2], c(.14, .28))
  }
  expect_identical(p$data, d)
})

test_that("numeric reference layout vectors follow unique free-panel pairs", {
  d <- rbind(transform(subset(iris, Species != "setosa"), panel = "A"),
               transform(subset(iris, Species != "versicolor"), panel = "B"))
  p <- com_plot(d) + ggplot2::facet_wrap(~panel, scales = "free_x")
  q <- fmt_com(p, ref.group = 2, method = "t_test", label.y = c(8, 9))
  built <- ggplot2::ggplot_build(q)$data[[2]]
  expect_equal(nrow(built), 6L)
  horizontal <- unique(built[built$y == built$yend, c("PANEL", "y")])
  expect_equal(horizontal$y, c(8, 9))
  expect_equal(com_stat(q), com_stat(fmt_com(p, ref.group = "virginica", method = "t_test")))
  expected_p <- vapply(c("versicolor", "setosa"), function(group) {
    signif(stats::t.test(iris$Sepal.Length[iris$Species == "virginica"],
                        iris$Sepal.Length[iris$Species == group])$p.value, 3)
  }, numeric(1))
  expect_equal(com_stat(q)$p, unname(expected_p))

  repeated <- rbind(d, transform(subset(d, panel == "A"), panel = "C"))
  p <- com_plot(repeated[rev(seq_len(nrow(repeated))), ]) +
    ggplot2::facet_wrap(~panel, scales = "free_x")
  q <- fmt_com(p, ref.group = 2, label.y = c(8, 9))
  built <- ggplot2::ggplot_build(q)$data[[2]]
  expect_equal(nrow(built), 9L)
  horizontal <- unique(built[built$y == built$yend, c("PANEL", "y")])
  expect_equal(horizontal$y, c(8, 9, 8))

  grouped <- rbind(transform(d, g = "G1"), transform(d, g = "G2"))
  p <- ggplot2::ggplot(grouped, ggplot2::aes(Species, Sepal.Length, fill = g)) +
    ggplot2::geom_boxplot() + ggplot2::facet_wrap(~panel, scales = "free_x")
  q <- fmt_com(p, group.by = "legend.var", ref.group = 2, label.y = c(8, 9, 10, 11))
  built <- ggplot2::ggplot_build(q)$data[[2]]
  expect_equal(nrow(built), 12L)
  horizontal <- unique(built[built$y == built$yend, c("PANEL", "xmin", "y")])
  expect_equal(horizontal$y, c(8, 10, 9, 11))
  expect_identical(p$data, grouped)
})

test_that("mixed subgroup sizes retain adjusted values and labels", {
  set.seed(201)
  d <- data.frame(x = c(rep("A", 30), rep("B", 20)),
                  g = c(rep(c("G1", "G2", "G3"), each = 10), rep(c("G1", "G2"), each = 10)),
                  y = rnorm(50) + c(rep(c(0, 1, 2), each = 10), rep(c(0, 1), each = 10)))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, fill = g)) + ggplot2::geom_boxplot()
  s <- com_stat(fmt_com(p, group.by = "x.var", label = "p.adj.signif"))
  expect_equal(is.na(s$p.adj), rep(FALSE, 3L))
  expect_equal(s$p.adj[as.numeric(s$xmin) > 1.5], s$p[as.numeric(s$xmin) > 1.5])
  expect_equal(s$label[as.numeric(s$xmin) > 1.5], "*")
  panel <- com_stat(fmt_com(p, group.by = "x.var", p.adjust.by = "panel",
                            p.adjust.method = "bonferroni"))
  expect_equal(panel$p.adj, stats::p.adjust(panel$p, "bonferroni"))
})

test_that("sparse legend subsets use their observed factor levels", {
  d <- subset(ToothGrowth, !(supp == "VC" & dose == .5))
  d$dose <- factor(d$dose)
  p <- ggplot2::ggplot(d, ggplot2::aes(dose, len, fill = supp)) +
    ggplot2::geom_boxplot(position = ggplot2::position_dodge(.8))
  s <- com_stat(fmt_com(p, group.by = "legend.var"))
  expect_equal(nrow(s), 3L)
  expected <- stats::wilcox.test(len ~ dose, data = droplevels(subset(d, supp == "VC")), exact = FALSE)$p.value
  expect_equal(s$p[as.numeric(s$xmin) > 2], signif(expected, 3), tolerance = .01)
  expect_equal(sort(as.numeric(s$xmin)), c(1, 1.8, 2.2))
  expect_equal(sort(as.numeric(s$xmax)), c(1.8, 2.8, 3.2))
})

test_that("paired tests retain row alignment and support explicit subject IDs", {
  d <- data.frame(id = rep(1:5, 2), x = rep(c("A", "B"), each = 5),
                  y = c(1, 2, 4, 8, NA, NA, 5, 5, 9, 16))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  expected <- stats::t.test(c(2, 4, 8), c(5, 5, 9), paired = TRUE)$p.value
  s <- suppressWarnings(com_stat(fmt_com(p, method = "t_test", method.args = list(paired = TRUE))))
  expect_equal(s$p, signif(expected, 3))
  reordered <- d[c(1:5, 10:6), ]
  p <- ggplot2::ggplot(reordered, ggplot2::aes(x, y)) + ggplot2::geom_point()
  s <- suppressWarnings(com_stat(fmt_com(p, method = "t_test", method.args = list(paired = TRUE, id = "id"))))
  expect_equal(s$p, signif(expected, 3))
  expect_identical(p$data, reordered)
  expect_error(fmt_com(p, method.args = list(paired = TRUE, id = "missing")), "id")
  unbalanced <- p
  unbalanced$data <- reordered[-1, ]
  expect_error(fmt_com(unbalanced, method.args = list(paired = TRUE)), "id")
  faceted <- rbind(transform(d, panel = "one"), transform(d, panel = "two", y = y + 2))
  p <- ggplot2::ggplot(faceted, ggplot2::aes("all", y, fill = x)) +
    ggplot2::geom_boxplot() + ggplot2::facet_wrap(~panel)
  s <- suppressWarnings(com_stat(fmt_com(p, group.by = "x.var", method = "t_test",
                                         method.args = list(paired = TRUE, id = "id"))))
  expect_equal(s$p, rep(signif(expected, 3), 2L))
  faceted$id[2] <- faceted$id[1]
  p$data <- faceted
  expect_error(fmt_com(p, group.by = "x.var", method.args = list(paired = TRUE, id = "id")), "unique")
})

test_that("one-sided custom comparisons preserve requested direction", {
  p <- com_plot()
  pair <- list(c("virginica", "setosa"))
  args <- list(alternative = "greater")
  expected <- stats::t.test(iris$Sepal.Length[iris$Species == "virginica"],
                            iris$Sepal.Length[iris$Species == "setosa"], alternative = "greater")$p.value
  s <- com_stat(fmt_com(p, method = "t_test", com_method = pair, method.args = args))
  expect_equal(s$p, signif(expected, 3))
  q <- p + ggplot2::scale_x_discrete(limits = c("virginica", "versicolor", "setosa"))
  expect_equal(com_stat(fmt_com(q, method = "t_test", com_method = pair, method.args = args))$p, s$p)
  expect_equal(com_stat(fmt_com(p, method = "t_test", com_method = pair,
                               method.args = list(alternative = "less")))$p, 1)
  all <- com_stat(fmt_com(p, method = "t_test", com_method = "all", method.args = args))
  reversed <- com_stat(fmt_com(q, method = "t_test", com_method = "all", method.args = args))
  expect_equal(sort(reversed$p), sort(all$p))
})

test_that("layout vectors match comparisons and remain aligned after facet filtering", {
  p <- com_plot()
  expect_error(fmt_com(p, com_method = "all", label.y = c(8, 9)), "label.y")
  expect_error(fmt_com(p, com_method = "all", step.increase = c(.01, .02)), "step.increase")
  q <- fmt_com(p, com_method = "all", label.y = c(8, 9, 10), tip.length = c(.01, .02, .03))
  b <- ggplot2::ggplot_build(q)$data[[2]]
  expect_equal(b$yend[1:3] - b$y[1:3], c(.036, .072, .108))
  expect_equal(b$y[7:9] - b$yend[7:9], c(.036, .072, .108))
  d <- rbind(transform(subset(iris, Species != "setosa"), panel = "A"),
             transform(subset(iris, Species != "versicolor"), panel = "B"))
  p <- com_plot(d) + ggplot2::facet_wrap(~panel)
  pairs <- list(c("setosa", "versicolor"), c("setosa", "virginica"), c("versicolor", "virginica"))
  y <- com_y(fmt_com(p, com_method = pairs, label.y = c(8, 9, 10)))
  expect_equal(y$y, c(10, 9))
  expect_error(fmt_com(com_plot() + ggplot2::scale_y_log10(), label.y = -1), "label.y")
  q <- fmt_com(com_plot(), com_method = "all", label.y = c(8, 9, 10),
               tip.length = c(.01, .02, .03, .04, .05, .06))
  b <- ggplot2::ggplot_build(q)$data[[2]]
  expect_equal(b$yend[1:3] - b$y[1:3], c(.036, .108, .18))
  expect_equal(b$y[7:9] - b$yend[7:9], c(.072, .144, .216))
  d <- transform(ToothGrowth, dose = factor(dose))
  grouped <- ggplot2::ggplot(d, ggplot2::aes(dose, len, fill = supp)) + ggplot2::geom_boxplot()
  expect_equal(com_y(fmt_com(grouped, group.by = "x.var", label.y = c(40, 50, 60)))$y, c(40, 50, 60))
  pairs <- list(c("versicolor", "virginica"), c("setosa", "virginica"))
  expect_equal(com_y(fmt_com(com_plot(), method = "dunn_test", com_method = pairs, label.y = c(8, 9)))$y, c(9, 8))
})

test_that("extracted plots do not retain unrelated container data", {
  p <- evalq(ggplot2::ggplot(iris, ggplot2::aes(Species, Sepal.Length)) +
               ggplot2::geom_boxplot(), envir = .GlobalEnv)
  large <- p
  large$data <- iris[rep(seq_len(nrow(iris)), 200), ]
  single <- fmt_com(p)
  extracted <- fmt_com(list(p, large))[[1]]
  expect_lt(length(serialize(extracted, NULL)), 1.1 * length(serialize(single, NULL)))
  expect_equal(com_stat(extracted), com_stat(single))
  expect_identical(p$data, iris)
})

test_that("comparison layout controls reject encoded numeric storage", {
  for (arg in c("label.y", "label.y.prop", "tip.length", "step.increase", "size",
                "bracket.nudge.y", "ref.group")) {
    args <- list(plot = quote(stop("plot evaluated")))
    args[arg] <- list(structure(1, class = "integer64"))
    expect_error(do.call(fmt_com, args), arg)
  }
})

test_that("paired comparisons retain negative integer64 identity", {
  skip_if_not_installed("bit64")
  skip_if_not_installed("ggpubr")
  d <- data.frame(g = rep(c("a", "b"), each = 4L), y = c(1, 3, 2, 4, 5, 7, 6, 9))
  d[["id"]] <- bit64::as.integer64(rep(c("-1", "-2", "-3", "-4"), 2L))
  draw <- function(d) fmt_com(ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_point(), method = "t_test", method.args = list(paired = TRUE, id = "id"))
  actual <- ggplot2::ggplot_build(draw(d))$data[[2L]]$p
  d[["id"]] <- as.character(d[["id"]])
  expected <- ggplot2::ggplot_build(draw(d))$data[[2L]]$p
  expect_identical(actual, expected)
  expect_gt(length(actual), 0L)
  d[["id"]][2L] <- d[["id"]][1L]
  expect_error(draw(d), "unique")
})

test_that("paired comparison subsets keep distinct facet tuples", {
  skip_if_not_installed("ggpubr")
  d <- expand.grid(g = c("a", "b"), id = 1:4, panel = 1:2)
  d[["a"]] <- rep(c("a.b", "a"), each = 8L)
  d[["b"]] <- rep(c("c", "b.c"), each = 8L)
  d[["y"]] <- rep(c(0, 2), 8L) + d[["id"]] + c(0, .1, .3, .2)
  base <- function(d) ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_point() + ggplot2::facet_wrap(~a + b)
  draw <- function(d) fmt_com(base(d), method = "t_test", method.args = list(paired = TRUE, id = "id"))
  expect_equal(nrow(ggplot2::ggplot_build(base(d))$layout$layout), 2L)
  actual <- ggplot2::ggplot_build(draw(d))$data[[2L]]
  d[["a"]] <- rep(c("first", "second"), each = 8L)
  d[["b"]] <- "panel"
  expected <- ggplot2::ggplot_build(draw(d))$data[[2L]]
  expect_length(unique(actual[["PANEL"]]), 2L)
  expect_identical(actual[["p"]], expected[["p"]])
})

test_that("empty displayed groups can serve as comparison references", {
  data <- data.frame(g = factor(rep(c("", "B", "C"), each = 5L), levels = c("", "B", "C")),
                     y = c(1:5, 6:10, 10:14))
  p <- ggplot2::ggplot(data, ggplot2::aes(g, y)) + ggplot2::geom_boxplot()
  actual <- com_stat(fmt_com(p, ref.group = ""))
  expected <- com_stat(fmt_com(p, ref.group = 1))
  expect_equal(actual, expected)
  expect_setequal(as.numeric(actual$xmax), c(2, 3))
})

test_that("comparison layers can supply data for an empty plot frame", {
  skip_if_not_installed("ggpubr")
  d <- data.frame(x = rep(letters[1:2], each = 4), y = 1:8)
  p <- ggplot2::ggplot(d[FALSE, ], ggplot2::aes(x, y)) + ggplot2::geom_point(data = d)
  expect_equal(com_stat(fmt_com(p)), com_stat(fmt_com(p, data = d)))
  expect_error(fmt_com(p, data = d[FALSE, ]), "finite")
})

test_that("comparison validation resolves each aesthetic once", {
  skip_if_not_installed("ggpubr")
  d <- data.frame(x = rep(c("A", "B"), each = 5L), y = c(1:5, 8:12))
  counts <- c(x = 0L, y = 0L)
  xc <- function(z) { counts["x"] <<- counts["x"] + 1L; z }
  yc <- function(z) { counts["y"] <<- counts["y"] + 1L; z }
  p <- ggplot2::ggplot(d, ggplot2::aes(xc(x), yc(y))) + ggplot2::geom_point()
  out <- fmt_com(p)
  expect_identical(counts, c(x = 1L, y = 1L))
  bare <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  expect_equal(com_stat(out), com_stat(fmt_com(bare)))
})

test_that("suppressed reference brackets stay collapsed with unused positions", {
  skip_if_not_installed("ggpubr")
  d <- data.frame(x = rep(c("A", "C"), each = 5L), y = c(1:5, 12, 14, 15, 16, 19))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  stat <- function(p) {
    built <- ggplot2::ggplot_build(fmt_com(p, ref.group = "A", remove.bracket = TRUE))
    built$data[[length(built$data)]]
  }
  dense <- stat(p)
  sparse <- suppressWarnings(stat(p + ggplot2::scale_x_discrete(limits = c("A", "B", "C"))))
  for (field in c("x", "xend", "xmin", "xmax")) {
    expect_equal(as.numeric(sparse[[field]]), as.numeric(dense[[field]]) + 1)
  }
  expect_identical(sparse$p, dense$p)
})

test_that("extreme finite comparison ranges retain bracket positions", {
  d <- data.frame(g = rep(c("A", "B"), each = 5),
    y = c(seq(-1e308, -0.6e308, length.out = 5), seq(0.6e308, 1e308, length.out = 5)))
  p <- ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_point() +
    ggplot2::scale_y_continuous(expand = c(0, 0))
  zero <- ggplot2::ggplot_build(fmt_com(p, label.y = 0, tip.length = 0,
    step.increase = 0, bracket.nudge.y = 0))$data[[2L]]
  expect_true(all(is.finite(zero$y) & is.finite(zero$yend)))
  expect_equal(zero$y, rep(0, nrow(zero)))
  expect_equal(unique(zero$p), 0.00794)
  middle <- ggplot2::ggplot_build(fmt_com(p, label.y.prop = 0.5, tip.length = c(0.01, 0.02),
    step.increase = 0))$data[[2L]]
  expect_true(all(is.finite(middle$y) & is.finite(middle$yend)))
  expect_equal(sort(unique(c(middle$y, middle$yend))), c(-4e306, -2e306, 0))
})

test_that("paired size checks count only groups observed within each facet", {
  d <- data.frame(x = rep(sprintf("g%03d", 1:50), each = 2),
    f = rep(1:25, each = 4), y = seq_len(100))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(ggplot2::vars(f))
  args <- list(plot = p, com_method = list(c("g001", "g002")), method.args = list(paired = TRUE))
  expected <- do.call(fmt_com, args)
  fn <- fmt_com
  environment(fn) <- list2env(list(table = function(...) {
    values <- list(...)
    if (length(values) > 1L && length(unique(values[[1L]])) * nlevels(values[[2L]]) > 1000L)
      stop("global paired count matrix")
    do.call(base::table, values)
  }), parent = environment(fn))
  result <- do.call(fn, args)
  expect_identical(result$layers[[2L]]$data, expected$layers[[2L]]$data)
})

test_that("automatic paired IDs reuse observed tuple row locations", {
  d <- data.frame(x = rep(c("a", "b"), each = 3), y = c(1, 3, 5, 2, 6, 7))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  expected <- fmt_com(p, method.args = list(paired = TRUE))
  original <- stats::ave
  allow <- FALSE
  local_mocked_bindings(ave = function(...) {
    if (!allow) stop("automatic paired ave")
    original(...)
  }, .package = "stats")
  result <- fmt_com(p, method.args = list(paired = TRUE))
  expect_identical(result$layers[[2L]]$data, expected$layers[[2L]]$data)
  allow <- TRUE
  d$x <- factor(c("a", NA, "b", NA, "a", "b"), levels = c("a", "b", NA), exclude = NULL)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  fallback <- fmt_com(p, method.args = list(paired = TRUE))
  expect_identical(fallback$layers[[2L]]$data[[".fmt_com_pair_id"]], c(1, 2, 1, 4, 2, 2))
})

test_that("paired ID validation checks row tuples without base row serialization", {
  d <- data.frame(x = rep(c("a", "b"), each = 3), y = c(1, 3, 5, 2, 6, 7), subject = rep(1:3, 2))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  expected <- fmt_com(p, method.args = list(paired = TRUE, id = "subject"))
  fn <- fmt_com
  environment(fn) <- list2env(list(anyDuplicated = function(x, ...) {
    if (is.data.frame(x) && identical(names(x), c("stratum", "comparison", "id")))
      stop("paired row serialization")
    base::anyDuplicated(x, ...)
  }), parent = environment(fn))
  result <- fn(p, method.args = list(paired = TRUE, id = "subject"))
  expect_identical(result$layers[[2L]]$data, expected$layers[[2L]]$data)
  d$subject[2] <- d$subject[1]
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  expect_error(fn(p, method.args = list(paired = TRUE, id = "subject")), "unique")
  d <- data.frame(x = factor(rep("A", 6)), y = c(1, 3, 5, 2, 6, 7),
    subject = rep(1:3, 2))
  d$g <- bit64::as.integer64(rep(c("-1", "-2"), each = 3))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, group = g)) + ggplot2::geom_point()
  negative_groups <- fmt_com(p, group.by = "x.var", method = "t_test", method.args = list(paired = TRUE, id = "subject"))
  actual <- ggplot2::ggplot_build(negative_groups)$data[[2L]]
  expect_equal(unique(actual$p), 0.0742)
})

test_that("private paired IDs do not shadow literal facet lookups", {
  d <- data.frame(x = rep(c("a", "b"), each = 3), y = c(1, 3, 5, 2, 6, 7))
  .fmt_com_pair_id <- rep("one", 6)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(ggplot2::vars(get(".fmt_com_pair_id")))
  expected <- ggplot2::ggplot_build(p)$layout$layout
  result <- fmt_com(p, method.args = list(paired = TRUE))
  actual <- ggplot2::ggplot_build(result)$layout$layout
  expect_equal(nrow(actual), 1L)
  expect_identical(actual[["get(\".fmt_com_pair_id\")"]], expected[["get(\".fmt_com_pair_id\")"]])
})

test_that("comparison bracket layouts reuse full mapped observations", {
  d <- transform(iris, species = as.character(Species))
  p <- ggplot2::ggplot(d, ggplot2::aes(species, Sepal.Length)) + ggplot2::geom_boxplot()
  fn <- fmt_com
  env <- new.env(parent = environment(fn))
  env$rep <- function(x, ...) {
    if (identical(substitute(x), quote(mapped_values$x)) ||
        identical(substitute(x), quote(mapped_values$y)) ||
        identical(substitute(x), quote(mapped_values$group))) stop("recycled full statistical layout vectors")
    base::rep(x, ...)
  }
  environment(fn) <- env
  env$fmt_com <- fn
  draw <- function(f) ggplot2::ggplot_build(f(p, com_method = "all", label.y = c(8, 9, 10)))$data
  expect_identical(draw(fn), draw(fmt_com))
})

test_that("ordinary paired IDs reuse first occurrence group codes", {
  d <- data.frame(g = rep(c("A", "B"), each = 4L), y = c(1, 3, 4, 7, 2, 6, 5, 10),
    id = rep(c("p4", "p2", "p3", "p1"), 2L))
  p <- ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_boxplot()
  fn <- fmt_com
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(ids)) && identical(substitute(table), quote(unique(ids))))
      stop("rematched ordinary paired IDs")
    base::match(x, table, ...)
  }), parent = environment(fn))
  run <- function(f) ggplot2::ggplot_build(f(p, method = "t.test",
    method.args = list(paired = TRUE, id = "id")))$data
  expect_identical(run(fn), run(fmt_com))
})

test_that("equal paired comparison counts skip deduplicating group sizes", {
  d <- data.frame(g = rep(c("A", "B"), each = 4L), y = c(1, 3, 4, 7, 2, 6, 5, 10))
  make <- function(d) ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_boxplot()
  fn <- fmt_com
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(n[n > 0L]))) stop("collected distinct counts for equal paired groups")
    base::unique(x, ...)
  }), parent = environment(fn))
  run <- function(f, d) ggplot2::ggplot_build(f(make(d), method = "t.test", method.args = list(paired = TRUE)))$data
  expect_identical(run(fn, d), run(fmt_com, d))
  expect_error(run(fn, d[-1L, ]), "unequal original sizes")
})

test_that("comparison bracket layout uses one scan of each context key", {
  d <- data.frame(x = rep(letters[1:3], each = 8L), y = rep(c(1, 2, 7, 9, 4, 5, 9, 11), 3L),
    g = rep(c("left", "right"), each = 4L, length.out = 24L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, fill = g)) + ggplot2::geom_boxplot()
  fn <- fmt_com
  environment(fn) <- list2env(list("==" = function(e1, e2) {
    if (identical(substitute(e1), quote(context))) stop("rescanned every observation for a comparison context")
    base::"=="(e1, e2)
  }), parent = environment(fn))
  run <- function(f) ggplot2::ggplot_build(f(p, label.y = c(12, 13)))$data
  expect_identical(run(fn), run(fmt_com))
})

test_that("unfaceted bracket layout skips the duplicate panel pass", {
  d <- data.frame(x = rep(letters[1:3], each = 4L), y = c(1, 4, 2, 5, 2, 6, 5, 9, 7, 8, 6, 10))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_boxplot()
  fn <- fmt_com
  environment(fn) <- list2env(list(rep = function(x, ...) {
    if (identical(x, 1L) && length(list(...)) == 1L && identical(list(...)[[1L]], 12L))
      stop("allocated a dummy panel for the unfaceted comparison layout")
    base::rep(x, ...)
  }), parent = environment(fn))
  run <- function(f) ggplot2::ggplot_build(f(p, label.y = c(12, 13)))$data
  expect_identical(run(fn), run(fmt_com))
})

test_that("private paired columns do not shadow literal get0 facets", {
  d <- data.frame(x = rep(c("a", "b"), each = 3), y = c(1, 3, 5, 2, 6, 7))
  .fmt_com_pair_id <- rep("one", 6)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(ggplot2::vars(label = get0(".fmt_com_pair_id")))
  expect_true(".fmt_com_pair_id" %in% .plot_facet_columns(p))
  expected <- ggplot2::ggplot_build(p)$layout$layout
  actual <- ggplot2::ggplot_build(fmt_com(p, method.args = list(paired = TRUE)))$layout$layout
  expect_identical(actual, expected)
})

test_that("paired IDs avoid names found through inherited dynamic facet lookups", {
  d <- data.frame(x = rep(c("a", "b"), each = 3), y = c(1, 3, 5, 2, 6, 7))
  .fmt_com_pair_id <- rep("one", 6)
  .fmt_com_pair_id.1 <- rep("two", 6)
  facet_name <- ".fmt_com_pair_id"
  p <- local(ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_grid(ggplot2::vars(label = get(facet_name)), ggplot2::vars(next_label = get(paste0(facet_name, ".1")))))
  expected <- ggplot2::ggplot_build(p)$layout$layout
  result <- fmt_com(p, method.args = list(paired = TRUE))
  actual <- ggplot2::ggplot_build(result)$layout$layout
  expect_identical(actual, expected)
  expect_true(".fmt_com_pair_id.2" %in% names(result$layers[[2L]]$data))
})

test_that("complete paired facet expressions keep their original row vectors", {
  fn <- fmt_com
  environment(fn) <- list2env(list("rep" = function(x, ...) {
    if (identical(substitute(x), quote(value)) && identical(length(x), list(...)[["length.out"]])) stop("unexpected rep in fmt_com")
    base::rep(x, ...)
  }), parent = environment(fn))
  d <- data.frame(x = rep(rep(c("a", "b"), each = 3L), 2L),
    y = c(1, 3, 7, 2, 6, 9, 2, 8, 12, 3, 10, 16), panel = rep(c("left", "right"), each = 6L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(ggplot2::vars(panel))
  draw <- function(f) ggplot2::ggplot_build(f(p, method.args = list(paired = TRUE)))$data
  expect_identical(draw(fn), draw(fmt_com))
})

test_that("grouped comparisons distinguish fallback layers that map different groups", {
  d <- expand.grid(x = c("A", "B"), g1 = c("u", "v"),
                   g2 = c("high", "low"), replicate = 1:6)
  d$y <- seq_len(nrow(d))
  first <- ggplot2::geom_point(data = d, ggplot2::aes(x, y, colour = g1))
  second <- ggplot2::geom_point(data = d, ggplot2::aes(x, y, colour = g2))
  p <- ggplot2::ggplot() + first + second
  expect_error(fmt_com(p, group.by = "x.var"), "Statistical layer sources are ambiguous")
  expect_error(fmt_com(p, group.by = "legend.var"), "Statistical layer sources are ambiguous")
  expect_no_error(fmt_com(p))
  expect_no_error(fmt_com(p, group.by = "x.var", mapping = ggplot2::aes(group = g1)))
  expect_no_error(fmt_com(ggplot2::ggplot() + first + first, group.by = "x.var"))
})

test_that("Retain valid brackets when another pair has no common IDs", {
  skip_if_not_installed("ggpubr")
  skip_if_not_installed("rstatix")
  d <- data.frame(g = rep(c("A", "B", "C"), each = 4),
                  y = c(2, 5, 7, 18, 1, 3, 5, 9, 4, 5, 22, 27),
                  id = c(1:4, 1:4, 7:10))
  p <- ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_point()
  reference <- ggplot2::layer_data(fmt_com(p, com_method = list(c("A", "B")),
    method = "t_test", method.args = list(paired = TRUE, id = "id"), label = "p"), 2L)
  observed <- ggplot2::layer_data(fmt_com(p, com_method = list(c("B", "C"), c("A", "B")),
    method = "t_test", method.args = list(paired = TRUE, id = "id"), label = "p"), 2L)
  expect_gt(nrow(reference), 0L)
  expect_equal(observed$p, reference$p)
  expect_equal(observed$p.adj, reference$p.adj)
})

test_that("Repeat comparison data without facet columns across panels", {
  skip_if_not_installed("ggpubr")
  skip_if_not_installed("rstatix")
  d <- data.frame(g = rep(c("A", "B", "C"), each = 4),
    y = c(2, 5, 7, 18, 1, 3, 5, 9, 4, 5, 22, 27), id = rep(1:4, 3))
  p <- ggplot2::ggplot(rbind(transform(d, f = "one"), transform(d, f = "two")),
      ggplot2::aes(g, y)) + ggplot2::geom_point() + ggplot2::facet_wrap(ggplot2::vars(f))
  pairs <- list(c("A", "B"), c("B", "C"))
  paired <- ggplot2::layer_data(fmt_com(p, data = d, com_method = pairs, method = "t_test",
    method.args = list(paired = TRUE, id = "id"), label = "p"), 2L)
  positioned <- ggplot2::layer_data(fmt_com(p, data = d, com_method = pairs, method = "t_test",
    label.y = c(20, 25), label = "p"), 2L)
  expect_identical(as.integer(unique(paired$PANEL)), 1:2)
  expect_identical(as.integer(unique(positioned$PANEL)), 1:2)
  expect_length(unique(paired$p), 2L)
})

test_that("Keep bracket t tests finite at extreme measurement scales", {
  skip_if_not_installed("ggpubr")
  skip_if_not_installed("rstatix")
  d <- data.frame(group = rep(c("A", "B"), each = 4L), score = c(2, 5, 7, 18, 1, 3, 5, 9))
  draw <- function(unit) {
    p <- ggplot2::ggplot(transform(d, score = score * unit), ggplot2::aes(group, score)) +
      ggplot2::geom_point()
    ggplot2::layer_data(fmt_com(p, method = "t_test", label = "p",
      method.args = list(mu = 0.5 * unit, detailed = TRUE)), 2L)
  }
  reference <- draw(1)
  for (unit in c(1e-100, 1e100)) {
    observed <- draw(unit)
    expect_equal(observed$p, reference$p)
    expect_equal(observed$estimate / unit, reference$estimate)
    expect_equal(observed$conf.low / unit, reference$conf.low)
    expect_equal(observed$conf.high / unit, reference$conf.high)
  }
})

test_that("Keep other paired brackets when a t test has only one pair", {
  skip_if_not_installed("ggpubr")
  skip_if_not_installed("rstatix")
  d <- data.frame(g = rep(c("A", "B", "C"), each = 4L),
                  y = c(2, 5, 7, 18, 1, 3, 5, 9, 4, 5, 22, 27),
                  id = c(1:4, 1:4, 4L, 7:9))
  p <- ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_point()
  draw <- function(pairs) ggplot2::layer_data(fmt_com(p, com_method = pairs, method = "t_test",
    method.args = list(paired = TRUE, id = "id"), label = "p"), 2L)
  reference <- draw(list(c("A", "B")))
  observed <- draw(list(c("A", "B"), c("B", "C")))
  expect_equal(observed$p, reference$p)
  expect_equal(observed$p.adj, reference$p.adj)
})

test_that("Check any eligible statistical comparison without enumerating all pairs", {
  skip_if_not_installed("ggpubr")
  skip_if_not_installed("rstatix")
  d <- data.frame(g = rep(LETTERS[1:5], each = 5L), y = seq_len(25L))
  p <- ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_point()
  draw <- function() ggplot2::layer_data(fmt_com(p, com_method = "all", label = "p"), 2L)
  reference <- draw()
  visits <- 0L
  original <- utils::combn
  local_mocked_bindings(combn = function(x, ...) {
    if (identical(substitute(x), quote(available))) visits <<- visits + 1L
    original(x, ...)
  }, .package = "utils")
  expect_identical(draw()$p, reference$p)
  expect_identical(visits, 1L)
})

test_that("Report matrix-valued paired identifiers before matching rows", {
  skip_if_not_installed("ggpubr")
  d <- data.frame(g = rep(c("A", "B"), each = 4L), y = seq_len(8L))
  d$id <- I(cbind(rep(1:4, 2L), rep(5:8, 2L)))
  p <- ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_point()
  expect_error(fmt_com(p, method = "t_test", method.args = list(paired = TRUE, id = "id")),
               "id must identify a one-dimensional column")
})

test_that("Retain valid comparisons beside an essentially constant paired contrast", {
  skip_if_not_installed("ggpubr")
  skip_if_not_installed("rstatix")
  d <- data.frame(g = rep(c("A", "B", "C"), each = 4L),
                  y = c(2, 5, 7, 18, 1, 3, 5, 9, 3, 5, 7, 11), id = rep(1:4, 3L))
  p <- ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_point()
  draw <- function(pairs) ggplot2::layer_data(fmt_com(p, com_method = pairs, method = "t_test",
    method.args = list(paired = TRUE, id = "id"), label = "p"), 2L)
  expected <- draw(list(c("A", "B")))
  observed <- draw(list(c("A", "B"), c("B", "C")))
  expect_equal(observed$p, expected$p)
  expect_equal(observed$p.adj, expected$p.adj)
})

test_that("Return an empty bracket layer for a panel with no usable comparison", {
  skip_if_not_installed("ggpubr")
  d <- data.frame(g = rep(c("A", "B"), each = 4L), y = 1:8, id = 1:8)
  p <- ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_point()
  expect_no_warning(empty <- ggplot2::layer_data(fmt_com(p, method = "t_test",
    method.args = list(paired = TRUE, id = "id")), 2L))
  expect_identical(nrow(empty), 0L)
})

test_that("Fixed-position layers cannot compete as automatic sources for comparisons", {
  d <- data.frame(g = rep(c("A", "B"), each = 6L), value = c(1:6, 9:14))
  overlay <- transform(d, value = value + 100)
  base <- ggplot2::ggplot() + ggplot2::geom_boxplot(ggplot2::aes(g, value), data = d)
  p <- ggplot2::ggplot() +
    ggplot2::geom_point(ggplot2::aes(g, value), data = overlay, x = 1) +
    ggplot2::geom_boxplot(ggplot2::aes(g, value), data = d)
  expect_identical(com_stat(fmt_com(p, method = "t_test")),
                   com_stat(fmt_com(base, method = "t_test")))
})

test_that("Comparison factors already aligned with the data need no recycling", {
  d <- data.frame(g = ordered(rep(c("A", "B"), each = 580L)), value = seq_len(1160L))
  p <- ggplot2::ggplot(d, ggplot2::aes(g, value)) + ggplot2::geom_boxplot()
  f <- fmt_com
  environment(f) <- list2env(list(rep = function(x, ...) {
    if (identical(substitute(x), quote(x_data)) && length(x) > 1024L)
      stop("recycled comparison factor codes already aligned with data")
    base::rep(x, ...)
  }), parent = environment(f))
  expect_identical(com_stat(f(p, method = "t_test")), com_stat(fmt_com(p, method = "t_test")))
})

test_that("Equivalent mapped layers share one comparison source", {
  d <- data.frame(g = rep(c("A", "B"), each = 4L), v = seq_len(8L))
  layer <- ggplot2::geom_boxplot(ggplot2::aes(g, v), data = d)
  p <- ggplot2::ggplot() + layer + layer + layer
  f <- fmt_com
  environment(f) <- list2env(list(vapply = function(X, ...) {
    if (identical(substitute(X), quote(candidates))) stop("collected every matching layer source")
    base::vapply(X, ...)
  }), parent = environment(f))
  expect_identical(com_stat(f(p, method = "t_test")), com_stat(fmt_com(p, method = "t_test")))
  other <- ggplot2::geom_point(ggplot2::aes(g, v), data = transform(d, v = v + 1L))
  expect_error(f(p + other), "Statistical layer sources are ambiguous")
})

test_that("Ungrouped comparison layout vectors need no synthetic grouping rows", {
  p <- com_plot()
  f <- fmt_com
  environment(f) <- list2env(list(rep = function(x, ...) {
    if (identical(x, "")) stop("repeated an ungrouped comparison context")
    base::rep(x, ...)
  }), parent = environment(f))
  run <- function(fn) com_y(fn(p, com_method = "all", label.y = c(8, 9, 10),
                               step.increase = 0, tip.length = 0))
  expect_identical(run(f), run(fmt_com))
  expect_equal(run(f)$y, c(8, 9, 10))
})

test_that("Two complete comparison factor levels need no row-level uniqueness lookup", {
  d <- data.frame(g = factor(rep(c("B", "A"), 600L)), y = seq_len(1200L))
  p <- ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_boxplot()
  f <- fmt_com
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(keys)) && length(x) == nrow(d))
      stop("deduplicated complete binary comparison groups")
    base::unique(x, ...)
  }), parent = environment(f))
  run <- function(fn) ggplot2::layer_data(fn(p, method = "t_test"), 2L)
  expect_identical(run(f), run(fmt_com))
})

test_that("Large common outcome offsets preserve t test brackets and contrasts", {
  skip_if_not_installed("ggpubr")
  skip_if_not_installed("rstatix")
  draw <- function(offset) {
    d <- data.frame(g = rep(c("A", "B"), each = 4L),
                    y = c(0, .25, .5, .625, .75, 1, 1.25, 1.5) + offset)
    p <- ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_point()
    ggplot2::layer_data(fmt_com(p, method = "t_test", label = "p",
      method.args = list(mu = .25, detailed = TRUE)), 2L)
  }
  ref <- draw(0)
  expect_no_warning(shifted <- draw(1e15))
  expect_gt(nrow(shifted), 0L)
  for (field in c("p", "estimate", "conf.low", "conf.high"))
    expect_equal(shifted[[field]], ref[[field]], tolerance = 1e-13)
  for (field in c("estimate1", "estimate2"))
    expect_identical(shifted[[field]], ref[[field]] + 1e15)
})

test_that("Facet existence selectors reserve private comparison column names", {
  skip_if_not_installed("ggpubr")
  skip_if_not_installed("rstatix")
  key <- ".fmt_com_pair_id"
  d <- data.frame(x = rep(c("A", "B"), each = 3L), y = c(1, 3, 5, 2, 6, 7))
  base <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  plots <- list(base + ggplot2::facet_wrap(ggplot2::vars(flag = if (exists(".fmt_com_pair_id")) "yes" else "no")),
                base + ggplot2::facet_wrap(ggplot2::vars(flag = if (base::exists(key)) "yes" else "no")))
  for (p in plots) {
    expect_true(key %in% .plot_facet_columns(p))
    expected <- ggplot2::ggplot_build(p)$layout$layout$flag
    compared <- fmt_com(p, method = "t_test", label = "p", method.args = list(paired = TRUE))
    expect_identical(ggplot2::ggplot_build(compared)$layout$layout$flag, expected)
  }
  env <- new.env(parent = environment())
  makeActiveBinding("active_key", function() stop("forced a facet lookup binding"), env)
  lazy <- base + ggplot2::facet_wrap(list(flag = rlang::new_quosure(quote(exists(active_key)), env)))
  expect_no_error(.plot_facet_columns(lazy))
  computed <- base + ggplot2::facet_wrap(ggplot2::vars(anonymous = (function(value) value)(x)))
  expect_setequal(.plot_facet_columns(computed), c("anonymous", "x"))
})

test_that("An untestable unpaired constant contrast keeps the other brackets", {
  skip_if_not_installed("ggpubr")
  skip_if_not_installed("rstatix")
  d <- data.frame(group = rep(c("A", "B", "C"), each = 4L),
                  value = c(rep(1, 8L), 2, 3, 5, 7))
  p <- ggplot2::ggplot(d, ggplot2::aes(group, value)) + ggplot2::geom_point()
  pairs <- list(c("A", "C"), c("B", "C"))
  ref <- ggplot2::layer_data(fmt_com(p, com_method = pairs, method = "t_test", label = "p"), 2L)
  expect_no_warning(out <- ggplot2::layer_data(fmt_com(p, com_method = "all", method = "t_test", label = "p"), 2L))
  expect_equal(nrow(unique(out[c("group1", "group2")])), 2L)
  expect_true(all(abs(out$p - ref$p) < 0.0005))
  expect_equal(signif(out$p.adj, 3L), signif(ref$p.adj, 3L))
  expect_identical(as.character(out$group1), as.character(ref$group1))
  expect_identical(as.character(out$group2), as.character(ref$group2))
})

test_that("Comparisons use the layer that supplies an inherited data pronoun column", {
  skip_if_not_installed("ggpubr")
  d <- data.frame(g = rep(c("A", "B"), each = 6L), score = c(1:6, 11:16))
  p <- ggplot2::ggplot(data.frame(unrelated = 1), ggplot2::aes(.data$g, .data[["score"]])) +
    ggplot2::geom_point(data = d)
  run <- function(plot) suppressMessages(fmt_com(plot, com_method = list(c("A", "B"))))
  ref <- run(ggplot2::ggplot(d, ggplot2::aes(.data$g, .data[["score"]])) +
               ggplot2::geom_point())
  got <- run(p)
  expect_identical(ggplot2::layer_data(got, 2L), ggplot2::layer_data(ref, 2L))
})

test_that("Direct statistical mappings do not create additional enclosing environments", {
  skip_if_not_installed("ggpubr")
  d <- data.frame(g = rep(c("A", "B"), each = 6L), y = c(1:6, 11:16))
  p <- ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_point()
  ref <- fmt_com(p, com_method = list(c("A", "B")))
  child_env <- rlang::child_env
  calls <- 0L
  local_mocked_bindings(child_env = function(...) {
    calls <<- calls + 1L
    child_env(...)
  }, .package = "rlang")
  out <- fmt_com(p, com_method = list(c("A", "B")))
  expect_identical(calls, 0L)
  expect_identical(ggplot2::layer_data(out, 2L), ggplot2::layer_data(ref, 2L))
})

test_that("Comparison annotations keep observed factor group levels without refactoring every row", {
  skip_if_not_installed("ggpubr")
  d <- data.frame(x = factor(rep(c("b", "a"), each = 600L), levels = c("unused", "b", "a")),
                  y = rep(c(11, 12, 16, 17, 20), 240L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_boxplot()
  f <- fmt_com
  environment(f) <- list2env(list(factor = function(x, ...) {
    if (is.factor(x) && length(x) >= 1024L) stop("reconverted every comparison factor label")
    base::factor(x, ...)
  }), parent = environment(f))
  run <- function(fn) suppressMessages(ggplot2::ggplot_build(fn(p))$data)
  expect_identical(run(f), run(fmt_com))
})

test_that("Comparison test option names cannot be missing", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(factor(cyl), mpg)) + ggplot2::geom_point()
  args <- stats::setNames(list(TRUE), NA_character_)
  expect_error(fmt_com(p, method.args = args), "method.args must be a list with unique, non-empty option names")
  expect_s3_class(fmt_com(p, method.args = list(exact = FALSE)), "ggplot")
})

test_that("Factor comparison endpoints establish both observed groups", {
  n <- 1300L
  d <- data.frame(g = factor(rep(c("control", "treatment"), each = n / 2L)),
                  y = rep(seq_len(n / 2L), 2L) + rep(c(0, .1), each = n / 2L))
  p <- ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_point()
  fn <- fmt_com
  environment(fn) <- list2env(list(min = function(x, ...) {
    if (identical(substitute(x), quote(keys)) && length(x) == n)
      stop("ranged comparison groups already established by their endpoints")
    base::min(x, ...)
  }), parent = environment(fn))
  get_layer <- function(f) ggplot2::ggplot_build(f(p, method = "t.test"))$data[[2L]]
  expect_identical(get_layer(fn), get_layer(fmt_com))
})

test_that("Free comparison brackets match each legend context once", {
  d <- rbind(transform(subset(iris, Species != "setosa"), panel = "A"),
             transform(subset(iris, Species != "versicolor"), panel = "B"))
  d <- rbind(transform(d, g = "G1"), transform(d, g = "G2"))
  p <- ggplot2::ggplot(d, ggplot2::aes(Species, Sepal.Length, fill = g)) +
    ggplot2::geom_boxplot() + ggplot2::facet_wrap(~panel, scales = "free_x")
  run <- function(f) ggplot2::ggplot_build(f(p, group.by = "legend.var", ref.group = 2,
    label.y = c(8, 9, 10, 11)))[["data"]][[2L]]
  expected <- run(fmt_com)
  f <- fmt_com
  lookups <- 0L
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(subset))) lookups <<- lookups + 1L
    base::match(x, table, ...)
  }), parent = environment(f))
  expect_equal(run(f), expected)
  expect_identical(lookups, 0L)
})

test_that("Observed automatic pairs need no repeated membership checks", {
  p <- com_plot(iris)
  f <- fmt_com
  environment(f) <- list2env(list(all = function(..., na.rm = FALSE) {
    if (identical(substitute(list(...))[[2L]], quote(pair %in% available)))
      stop("rechecked an automatically selected pair")
    base::all(..., na.rm = na.rm)
  }), parent = environment(f))
  for (reference in list(NULL, 2L)) {
    label_y <- c(8, 9)
    run <- function(fn) suppressWarnings(com_stat(fn(p, ref.group = reference, label.y = label_y)))
    expect_equal(run(f), run(fmt_com))
  }
})

test_that("Paired comparison families translate source labels once", {

  n <- 300L
  d <- data.frame(x = rep(c("A", "B", "C"), each = n),
                  y = c(seq_len(n), seq_len(n) * 1.2, seq_len(n) * 1.4))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  reads <- 0L
  f <- fmt_com
  e <- list2env(list(as.character = function(x, ...) {
    if (identical(substitute(x), quote(d[[variable]])) && length(x) == nrow(d))
      reads <<- reads + 1L
    base::as.character(x, ...)
  }), parent = environment(f))
  environment(f) <- e
  e$fmt_com <- f
  draw <- function(fn) com_stat(fn(p, com_method = "all", method.args = list(paired = TRUE)))
  expect_equal(draw(f), draw(fmt_com))
  expect_identical(reads, 1L)

})

test_that("Factor comparison availability converts only observed groups", {

  n <- 1200L
  d <- data.frame(x = rep(c("A", "B", "C"), each = n / 3L),
                  y = seq_len(n) + rep(c(5, -1, 3), length.out = n))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  f <- fmt_com
  e <- list2env(list(as.character = function(x, ...) {
    if (identical(substitute(x), quote(values)) && is.factor(x) && length(x) == n)
      stop("converted every comparison factor row when finding available groups")
    base::as.character(x, ...)
  }), parent = environment(f))
  environment(f) <- e
  e$fmt_com <- f
  draw <- function(fn) com_stat(fn(p, com_method = list(c("A", "B"), c("A", "C"))))
  expect_equal(draw(f), draw(fmt_com))

})
