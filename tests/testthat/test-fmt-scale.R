x_params <- function(p) ggplot2::ggplot_build(p)$layout$panel_params[[1]]$x

test_that("fmt_scale() updates supplied fields and keeps the rest of an existing scale", {
  d <- data.frame(x = c(0, 50, 100), y = 1:3)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::scale_x_continuous(limits = c(0, 120), breaks = seq(0, 120, 30),
                                sec.axis = ggplot2::dup_axis())
  out <- fmt_scale(p, x = list(labels = function(x) paste0(x, "d")))

  sc <- out$scales$get_scales("x")
  expect_identical(sc$breaks, seq(0, 120, 30))
  expect_identical(sc$limits, c(0, 120))
  expect_s3_class(sc$secondary.axis, "AxisSecondary")
  expect_identical(x_params(out)$get_labels(), paste0(seq(0, 120, 30), "d"))
  # The input plot is not modified by reference
  expect_identical(x_params(p)$get_labels(), as.character(seq(0, 120, 30)))
})

test_that("fmt_scale() keeps the existing transformation and re-expresses limits", {
  d <- data.frame(x = c(1, 25, 100), y = 1:3)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::scale_x_continuous(transform = "sqrt", breaks = c(1, 25, 100))
  out <- fmt_scale(p, x = list(limits = c(0, 100)))
  sc <- out$scales$get_scales("x")
  expect_identical(sc$trans$name, "sqrt")
  expect_equal(sc$limits, c(0, 10))
  expect_identical(sc$breaks, c(1, 25, 100))

  lim <- suppressMessages(
    p + ggplot2::scale_x_continuous(transform = "sqrt", limits = c(1, 100))
  )
  logged <- fmt_scale(lim, x = list(transform = "log10"))$scales$get_scales("x")
  expect_identical(logged$trans$name, "log-10")
  expect_equal(logged$limits, c(0, 2))
})

test_that("fmt_scale() keeps temporal and discrete scale settings", {
  dates <- as.Date("2026-01-01") + c(0, 40, 80)
  lims <- as.Date(c("2025-12-01", "2026-04-01"))
  pd <- ggplot2::ggplot(data.frame(x = dates, y = 1:3), ggplot2::aes(x, y)) +
    ggplot2::geom_point() + ggplot2::scale_x_date(limits = lims)
  od <- fmt_scale(pd, x = list(date_breaks = "1 month", date_labels = "%b"))
  expect_equal(od$scales$get_scales("x")$limits, as.numeric(lims))
  date_labels <- x_params(od)$get_labels()
  expect_identical(date_labels[!is.na(date_labels)][1:2],
                   format(as.Date(c("2025-12-01", "2026-01-01")), "%b"))

  pc <- ggplot2::ggplot(data.frame(x = c("a", "b", "c"), y = 1:3), ggplot2::aes(x, y)) +
    ggplot2::geom_point() + ggplot2::scale_x_discrete(limits = c("c", "b", "a"))
  oc <- fmt_scale(pc, x = list(labels = toupper))
  expect_identical(oc$scales$get_scales("x")$limits, c("c", "b", "a"))
  expect_identical(as.character(x_params(oc)$get_labels()), c("C", "B", "A"))
})

test_that("fmt_scale() still adds a scale when none exists", {
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 1:3), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  out <- fmt_scale(p, y = list(breaks = 1:3))
  expect_s3_class(out$scales$get_scales("y"), "ScaleContinuousPosition")
  expect_identical(out$scales$get_scales("y")$breaks, 1:3)
})

test_that("changing transformation preserves observations across reversed limits", {
  d <- data.frame(x = c(1, 10, 100), y = 1:3)
  base <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  cases <- list(
    list(from = "identity", to = "reverse", x = c(-1, -10, -100)),
    list(from = "reverse", to = "identity", x = c(1, 10, 100)),
    list(from = "sqrt", to = "reverse", x = c(-1, -10, -100))
  )
  for (case in cases) {
    p <- base + ggplot2::scale_x_continuous(transform = case$from,
                                          limits = c(1, 100))
    original <- p$scales$get_scales("x")$limits
    q <- fmt_scale(p, x = list(transform = case$to))
    expect_equal(ggplot2::ggplot_build(q)$data[[1]]$x, case$x)
    expect_identical(p$scales$get_scales("x")$limits, original)
  }
  explicit <- fmt_scale(base, x = list(transform = "reverse", limits = c(1, 100)))
  expect_equal(ggplot2::ggplot_build(explicit)$data[[1]]$x, c(-1, -10, -100))
})

test_that("axis settings reach every nested patchwork leaf without changing layout", {
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 1:3), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  nested <- (p | p) / (p | p) + patchwork::plot_annotation(title = "Four panels")
  q <- fmt_scale(nested, x = list(breaks = c(1, 3)), y = list(labels = toupper))
  leaves <- .to_plot_list(q, recurse = TRUE)$plots
  expect_length(leaves, 4L)
  for (leaf in leaves) {
    expect_identical(ggplot2::ggplot_build(leaf)$layout$panel_params[[1]]$x$get_breaks(),
                     c(1, 3))
  }
  expect_identical(q$patches$layout, nested$patches$layout)
  expect_identical(q$patches$annotation, nested$patches$annotation)
  expect_null(p$scales$get_scales("x"))
  expect_s3_class(patchwork::patchworkGrob(q), "gtable")
})

test_that("function and formula layer data keep categorical axis settings", {
  d <- data.frame(x = factor(c("a", "b", "c")), y = 1:3)
  for (layer_data in list(function(d) d, ~ .x)) {
    p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point(data = layer_data)
    q <- fmt_scale(p, x = list(labels = toupper))
    built <- ggplot2::ggplot_build(q)
    expect_identical(as.character(built$layout$panel_params[[1]]$x$get_labels()),
                     c("A", "B", "C"))
    expect_equal(as.numeric(built$data[[1]]$x), 1:3)
    expect_null(p$scales$get_scales("x"))
  }
})

test_that("temporal settings use function output without extra data calls", {
  calls <- 0L
  layer_data <- function(d) {
    calls <<- calls + 1L
    d$x <- as.Date("2026-01-01") + d$x
    d
  }
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 1:3), ggplot2::aes(x, y)) +
    ggplot2::geom_point(data = layer_data)
  q <- fmt_scale(p, x = list(date_breaks = "1 day", date_labels = "%m-%d"))
  expect_identical(calls, 0L)
  built <- ggplot2::ggplot_build(q)
  expect_identical(calls, 1L)
  expect_s3_class(built$plot$scales$get_scales("x"), "ScaleContinuousDate")
  labels <- built$layout$panel_params[[1]]$x$get_labels()
  expect_identical(labels[!is.na(labels)], c("01-02", "01-03", "01-04"))
})

test_that("axis arguments require valid named lists before scale selection", {
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 1:3), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  invalid <- list(c(breaks = 1), list(1:3),
                  structure(list(1:3), names = NA_character_),
                  structure(list(1:3, 1:3), names = c("breaks", "breaks")))
  for (plot in list(p, p + ggplot2::scale_x_continuous())) {
    for (args in invalid) expect_error(fmt_scale(plot, x = args), "list|names")
    expect_error(fmt_scale(plot, y = c(breaks = 1)), "list")
    expect_error(fmt_scale(plot, x = list(brek = 1:3)), "Unknown|ambiguous")
    expect_error(fmt_scale(plot, x = list(lim = c(1, 2), limits = c(1, 3))), "unique")
  }
})

test_that("partial argument names update new and existing scales consistently", {
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 1:3), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  for (plot in list(p, p + ggplot2::scale_x_continuous(limits = c(1, 3)))) {
    q <- fmt_scale(plot, x = list(lim = c(1, 2), breaks = 1:2,
                                 lab = function(x) paste0("N", x)))
    expect_equal(q$scales$get_scales("x")$limits, c(1, 2))
    expect_identical(ggplot2::ggplot_build(q)$layout$panel_params[[1]]$x$get_labels(),
                     c("N1", "N2"))
  }
})

test_that("invalid temporal settings retain their original error without a type fallback", {
  p <- ggplot2::ggplot(data.frame(x = as.Date("2026-01-01") + 0:2, y = 1:3),
                       ggplot2::aes(x, y)) + ggplot2::geom_point()
  expect_error(fmt_scale(p, x = list(transform = "sqrt")), "x-axis")
  error <- tryCatch(fmt_scale(p, x = list(limits = c(0, 1))), error = identity)
  expect_s3_class(error, "error")
  if (inherits(error, "error")) {
    expect_match(conditionMessage(error), "x-axis")
    expect_s3_class(error$parent, "error")
    expect_match(conditionMessage(error$parent), "Date")
  }
  expect_null(p$scales$get_scales("x"))
})

test_that("binned position scales accept bin controls and retain transformations", {
  p <- ggplot2::ggplot(data.frame(x = c(1, 10, 100), y = 1:3), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  scale_args <- list(name = "Dose", breaks = c(1, 10, 100), limits = c(1, 100),
                     transform = "log10", right = TRUE)
  original <- p + do.call(ggplot2::scale_x_binned, scale_args)
  q <- fmt_scale(original, x = list(right = FALSE, nice.breaks = FALSE, show.limits = TRUE))
  scale <- q$scales$get_scales("x")
  expect_s3_class(scale, "ScaleBinnedPosition")
  expect_identical(scale$trans$name, "log-10")
  expect_identical(scale$name, "Dose")
  expect_false(scale$right)
  expected <- p + do.call(ggplot2::scale_x_binned,
    utils::modifyList(scale_args, list(right = FALSE, nice.breaks = FALSE, show.limits = TRUE)))
  expect_equal(ggplot2::ggplot_build(q)$data, ggplot2::ggplot_build(expected)$data)
  trimmed <- fmt_scale(original, x = list(limits = c(1, 10)))
  expect_equal(trimmed$scales$get_scales("x")$limits, c(0, 1))
  expect_true(original$scales$get_scales("x")$right)
})

test_that("unchanged settings reuse scales and changed axes clone only once", {
  calls <- 0L
  scale <- ggplot2::ggproto("ScaleFmtTracked", ggplot2::scale_x_log10(breaks = c(1, 100)),
    custom_setting = "retained", clone = function(self) {
      calls <<- calls + 1L
      ggplot2::ggproto_parent(ggplot2::ScaleContinuous, self)$clone()
    })
  p <- ggplot2::ggplot(data.frame(x = c(1, 10, 100), y = 1:3), ggplot2::aes(x, y)) +
    ggplot2::geom_point() + scale + ggplot2::scale_y_continuous(breaks = 1:3)
  same <- fmt_scale(p, x = list(breaks = c(1, 100)), y = list(breaks = 1:3))
  expect_true(identical(same$scales, p$scales))
  calls <- 0L
  changed <- fmt_scale(p, x = list(breaks = c(1, 10, 100)), y = list(breaks = c(1, 3)))
  expect_identical(calls, 1L)
  expect_s3_class(changed$scales$get_scales("x"), "ScaleFmtTracked")
  expect_identical(changed$scales$get_scales("x")$custom_setting, "retained")
  expect_identical(p$scales$get_scales("y")$breaks, 1:3)
})

test_that("repeated scale changes keep storage bounded and retain earlier results", {
  p <- ggplot2::ggplot(data.frame(x = c(1, 10, 100), y = 1:3, g = factor(letters[1:3])),
                       ggplot2::aes(x, y, colour = g)) + ggplot2::geom_point()
  plots <- list(
    p + ggplot2::scale_x_log10() + ggplot2::scale_y_continuous(),
    p + ggplot2::aes(x = g) + ggplot2::scale_x_discrete(drop = FALSE),
    p + ggplot2::scale_x_binned(breaks = c(1, 10, 100)),
    p + ggplot2::geom_point(data = function(d) d)
  )
  for (plot in plots) {
    first <- fmt_scale(plot, x = list(labels = toupper), y = list(breaks = 1:3))
    initial_size <- length(serialize(first$scales, NULL))
    repeated <- first
    for (i in 1:25) repeated <- fmt_scale(repeated,
      x = list(labels = if (i %% 2L) tolower else toupper), y = list(breaks = c(1, 3)))
    expect_lte(length(serialize(repeated$scales, NULL)), initial_size + 8192)
    built <- ggplot2::ggplot_build(repeated)
    expect_identical(built$layout$panel_params[[1]]$y$get_breaks(), c(1, 3))
    expect_identical(ggplot2::ggplot_build(first)$layout$panel_params[[1]]$y$get_breaks(),
                     as.numeric(1:3))
  }
})

test_that("changing transformation keeps partial limits on the same observations", {
  p <- ggplot2::ggplot(data.frame(x = 1:5, y = 1:5), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  cases <- list(
    list(from = "identity", to = "reverse", limits = c(NA, 4), x = c(-1, -2, -3, -4, NA)),
    list(from = "identity", to = "reverse", limits = c(2, NA), x = c(NA, -2, -3, -4, -5)),
    list(from = "reverse", to = "identity", limits = c(NA, 4), x = c(NA, NA, NA, 4, 5)),
    list(from = "reverse", to = "log10", limits = c(2, NA), x = c(0, log10(2), NA, NA, NA)),
    list(from = "sqrt", to = "reverse", limits = c(NA, 4), x = c(-1, -2, -3, -4, NA))
  )
  for (case in cases) {
    original <- p + ggplot2::scale_x_continuous(transform = case$from,
                                               limits = case$limits)
    limits <- original$scales$get_scales("x")$limits
    q <- fmt_scale(original, x = list(transform = case$to))
    expect_equal(ggplot2::ggplot_build(q)$data[[1]]$x, case$x)
    expect_identical(original$scales$get_scales("x")$limits, limits)
  }
})

test_that("deferred scale and expansion settings compose independently on both axes", {
  p <- ggplot2::ggplot(data.frame(x = 1:5, y = 1:5), ggplot2::aes(x, y)) +
    ggplot2::geom_point(data = ~ .x)
  labels <- function(x) paste0("L", x)
  first <- fmt_scale(p, x = list(labels = labels), y = list(breaks = c(1, 3, 5)))
  q <- fmt_expand(first, axis = "x", mult = 0, add = 0)
  q <- fmt_scale(q, x = list(breaks = 1:5))
  built <- ggplot2::ggplot_build(q)
  expect_equal(built$layout$panel_params[[1]]$x.range, c(1, 5))
  expect_identical(built$layout$panel_params[[1]]$x$get_labels(), paste0("L", 1:5))
  expect_identical(built$layout$panel_params[[1]]$y$get_breaks(), c(1, 3, 5))
  expect_equal(ggplot2::ggplot_build(first)$layout$panel_params[[1]]$x.range, c(0.8, 5.2))

  q <- fmt_expand(p, axis = "y", mult = 0.1, add = 0)
  q <- fmt_scale(q, x = list(labels = labels, breaks = 1:5), y = list(breaks = 1:5))
  q <- fmt_expand(q, axis = "x", mult = 0.2, add = 0)
  built <- ggplot2::ggplot_build(q)
  expect_equal(built$layout$panel_params[[1]]$x.range, c(0.2, 5.8))
  expect_equal(built$layout$panel_params[[1]]$y.range, c(0.6, 5.4))
  expect_identical(built$layout$panel_params[[1]]$x$get_labels(), paste0("L", 1:5))
  expect_null(p$scales$get_scales("x"))
  expect_null(p$scales$get_scales("y"))
  expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
})

test_that("mapping calls run only during native building and preserve random state", {
  calls <- 0L
  draw <- function() {
    calls <<- calls + 1L
    stats::runif(5)
  }
  p <- ggplot2::ggplot(data.frame(y = 1:5), ggplot2::aes(x = draw(), y = y)) +
    ggplot2::geom_point()
  set.seed(420)
  native <- ggplot2::ggplot_build(p)
  set.seed(420)
  calls <- 0L
  seed <- .Random.seed
  q <- fmt_scale(p, x = list(labels = function(x) paste0("L", x)))
  expect_identical(calls, 0L)
  expect_true(identical(.Random.seed, seed))
  built <- ggplot2::ggplot_build(q)
  expect_identical(calls, 1L)
  expect_identical(built$data, native$data)
  expect_null(p$scales$get_scales("x"))
})

test_that("lazy mapping values retain native evaluation order during formatting", {
  make_plot <- function() {
    env <- new.env()
    env$calls <- 0L
    delayedAssign("values", {
      calls <- calls + 1L
      stats::runif(3)
    }, assign.env = env, eval.env = env)
    mapping <- ggplot2::aes(x = stats::rnorm(3), y = values)
    mapping$y <- rlang::new_quosure(quote(values), env)
    list(plot = ggplot2::ggplot(mapping = mapping) + ggplot2::geom_point(), env = env)
  }
  set.seed(421)
  native <- ggplot2::ggplot_build(make_plot()$plot)
  set.seed(421)
  fixture <- make_plot()
  seed <- .Random.seed
  q <- fmt_scale(fixture$plot, x = list(breaks = c(-1, 0, 1)), y = list(labels = scales::label_number()))
  expect_identical(fixture$env$calls, 0L)
  expect_true(rlang::env_binding_are_lazy(fixture$env, "values")[[1L]])
  expect_true(identical(.Random.seed, seed))
  expect_identical(ggplot2::ggplot_build(q)$data, native$data)
  expect_identical(fixture$env$calls, 1L)
})

test_that("statistic-produced categorical axes keep native scales and formatted labels", {
  dat <- data.frame(x = c(1, 1, 2))
  statistic <- ggplot2::ggproto("StatFmtScaleDiscrete", ggplot2::StatCount,
    default_aes = ggplot2::aes(y = ggplot2::after_stat(factor(count))))
  plots <- list(
    ggplot2::ggplot(dat, ggplot2::aes(x)) + ggplot2::stat_count(
      ggplot2::aes(y = ggplot2::after_stat(factor(count))), geom = "point"),
    ggplot2::ggplot(dat, ggplot2::aes(x)) + ggplot2::geom_point(stat = statistic)
  )
  for (p in plots) {
    native <- ggplot2::ggplot_build(p)
    q <- fmt_scale(p, y = list(labels = function(x) paste0("n", x)))
    built <- ggplot2::ggplot_build(q)
    expect_s3_class(built$plot$scales$get_scales("y"), "ScaleDiscretePosition")
    expect_identical(built$data, native$data)
    expect_identical(as.character(built$layout$panel_params[[1]]$y$get_labels()), c("n1", "n2"))
    expect_null(p$scales$get_scales("y"))
    explicit <- q + ggplot2::scale_y_discrete(labels = c("ONE", "TWO"))
    expect_identical(as.character(ggplot2::ggplot_build(explicit)$layout$panel_params[[1]]$y$get_labels()),
                     c("ONE", "TWO"))
    expect_s3_class(ggplot2::ggplotGrob(q), "gtable")
  }
})

test_that("deferred partial names merge by canonical arguments in call order", {
  p <- ggplot2::ggplot(data.frame(x = 1:5, y = 1:5), ggplot2::aes(x, y)) +
    ggplot2::geom_point(data = function(d) d)
  for (names in list(c("lim", "limits"), c("limits", "lim"))) {
    q <- fmt_scale(p, x = setNames(list(c(1, 4)), names[[1L]]))
    q <- fmt_scale(q, x = setNames(list(c(2, 5)), names[[2L]]))
    expect_equal(ggplot2::ggplot_build(q)$data[[1]]$x, c(NA, 2, 3, 4, 5))
    # An unchanged raw value becomes the most recent setting again.
    q <- fmt_scale(q, x = setNames(list(c(1, 4)), names[[1L]]))
    expect_equal(ggplot2::ggplot_build(q)$data[[1]]$x, c(1, 2, 3, 4, NA))
  }
  first <- fmt_scale(p, x = list(lab = function(x) paste0("old", x), breaks = 1:5))
  q <- fmt_scale(first, x = list(labels = function(x) paste0("new", x)))
  expect_identical(x_params(q)$get_labels(), paste0("new", 1:5))
  expect_identical(x_params(first)$get_labels(), paste0("old", 1:5))
  q <- fmt_scale(q, x = list(lab = NULL))
  expect_null(ggplot2::ggplot_build(q)$plot$scales$get_scales("x")$labels)
  expect_null(p$scales$get_scales("x"))
})

test_that("trans aliases share one deferred transformation setting", {
  p <- ggplot2::ggplot(data.frame(x = c(1, 10, 100), y = 1:3), ggplot2::aes(x, y)) +
    ggplot2::geom_point(data = ~ .x)
  for (names in list(c("trans", "transform"), c("transform", "trans"))) {
    q <- fmt_scale(p, x = setNames(list("sqrt"), names[[1L]]))
    q <- fmt_scale(q, x = setNames(list("log10"), names[[2L]]))
    expect_equal(ggplot2::ggplot_build(q)$data[[1]]$x, c(0, 1, 2))
  }
  duplicates <- list(list(lim = c(1, 10), limits = c(1, 100)),
                      list(trans = "sqrt", transform = "log10"))
  for (args in duplicates)
    expect_error(ggplot2::ggplot_build(fmt_scale(p, x = args)), "unique")
})

test_that("deferred temporal abbreviations use the actual scale's arguments", {
  dates <- as.Date("2026-01-01") + 0:2
  p <- ggplot2::ggplot(data.frame(x = dates, y = 1:3), ggplot2::aes(x, y)) +
    ggplot2::geom_point(data = function(d) d)
  q <- fmt_scale(p, x = list(date_lab = "%b", breaks = dates))
  q <- fmt_scale(q, x = list(date_labels = "%m-%d"))
  expect_identical(x_params(q)$get_labels(), c("01-01", "01-02", "01-03"))
  expect_error(ggplot2::ggplot_build(fmt_scale(p, x = list(date_l = "%b", date_labels = "%Y"))),
               "unique")
})

test_that("updated scales do not share secondary axes with the input plot", {
  right_labels <- function(plot) {
    g <- ggplot2::ggplotGrob(plot)
    text <- function(x) {
      labels <- if (inherits(x, "text")) as.character(x$label) else character()
      children <- if (inherits(x, "gtable")) x$grobs else x$children
      c(labels, unlist(lapply(children, text), use.names = FALSE))
    }
    text(g$grobs[[which(g$layout$name == "axis-r")]])
  }
  base <- ggplot2::ggplot(data.frame(x = 1:8, y = 1:8), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  p <- base + ggplot2::scale_y_continuous(sec.axis = ggplot2::dup_axis())
  q <- fmt_scale(p, y = list(breaks = c(2, 6)))
  expect_identical(right_labels(q), c("2", "6"))
  expect_identical(right_labels(p), c("2", "4", "6", "8"))
  # Drawing p filled its own derived axis settings; a new axis follows again.
  labelled <- fmt_scale(p, y = list(labels = function(x) paste0(x, "%"),
                                    sec.axis = ggplot2::dup_axis()))
  expect_identical(right_labels(labelled), c("2%", "4%", "6%", "8%"))
  expect_identical(right_labels(p), c("2", "4", "6", "8"))
})

test_that("empty scale settings retain exact containers and validate inputs", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  plots <- list(a = patchwork::wrap_plots(p, p + p), b = patchwork::plot_spacer())
  expect_identical(fmt_scale(plots), plots)
  expect_identical(fmt_scale(plots, x = list(), y = list()), plots)
  expect_error(fmt_scale(list(p, 1)), "ggplot")
  expect_error(fmt_scale(plots, x = list(1)), "x")
})

test_that("axis scale options reject table and array containers before plots", {
  for (bad in list(data.frame(limits = c(0, 4)),
                   structure(list(c(0, 4)), dim = c(1L, 1L), names = "limits")))
    expect_error(fmt_scale(stop("plot evaluated"), x = bad), "x")
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  built <- ggplot2::ggplot_build(fmt_scale(p, x = list(limits = c(0, 4))))
  expect_equal(built$layout$panel_scales_x[[1]]$get_limits(), c(0, 4))
})

test_that("scale inference ignores mappings replaced by fixed positions", {
  d <- data.frame(y = 1:3)
  p <- ggplot2::ggplot(d, ggplot2::aes(absent, y)) + ggplot2::geom_point(x = 3)
  expected <- ggplot2::ggplot_build(p + ggplot2::scale_x_log10(breaks = c(1, 3, 9)))
  result <- fmt_scale(p, x = list(transform = "log10", breaks = c(1, 3, 9)))
  actual <- ggplot2::ggplot_build(result)
  expect_equal(actual$data[[1L]]$x, expected$data[[1L]]$x)
  expect_identical(actual$layout$panel_scales_x[[1L]]$get_transformation()$name, "log-10")
  expect_no_error(ggplot2::ggplot_build(fmt_expand(p, axis = "x", mult = .1)))
})

test_that("scale inference reads only the requested mapped axis", {
  d <- data.frame(x = 1:3, when = as.Date("2026-01-01") + 1:3, y = 4:6)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = y, shape = factor(y))) +
    ggplot2::geom_point(ggplot2::aes(x = when))
  merge <- utils::modifyList
  local_mocked_bindings(modifyList = function(x, val, ...) {
    if ("x" %in% names(x) && "colour" %in% names(x) && "x" %in% names(val)) {
      stop("merged all aesthetic mappings")
    }
    merge(x, val, ...)
  }, .package = "utils")
  expect_identical(.detect_scale_type(p, "x", defer = TRUE), "scale_x_date")
  expect_identical(.detect_scale_type(p, "y", defer = TRUE), "scale_y_continuous")
})

test_that("position scale changes read only requested fields for literal settings", {
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 3:1), ggplot2::aes(x, y)) +
    ggplot2::geom_point() + ggplot2::scale_x_continuous(breaks = 1:3)
  fn <- fmt_scale
  env <- new.env(parent = environment(fn))
  env$as.list <- function(x, ...) {
    if (inherits(x, "ScaleContinuousPosition")) stop("enumerated all scale fields")
    base::as.list(x, ...)
  }
  environment(fn) <- env
  expect_identical(fn(p, x = list(breaks = 1:3))$scales, p$scales)
  updated <- fn(p, x = list(labels = c("one", "two", "three")))
  expect_identical(x_params(updated)$get_labels(), c("one", "two", "three"))
  expect_identical(x_params(p)$get_labels(), as.character(1:3))
})

test_that("explicit position scales need no layer callback scan", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) +
    ggplot2::geom_point(data = function(x) x) + ggplot2::scale_x_continuous()
  guard <- function(fn) {
    env <- new.env(parent = environment(fn))
    env$vapply <- function(X, FUN, FUN.VALUE, ...) {
      if (identical(X, p$layers)) stop("scanned layers for existing scales")
      base::vapply(X, FUN, FUN.VALUE, ...)
    }
    environment(fn) <- env
    fn
  }
  scale <- guard(fmt_scale)(p, x = list(breaks = c(1L, 3L)))
  expect_identical(x_params(scale)$get_labels(), c("1", "3"))
  expand <- guard(fmt_expand)(p, mult = .1, axis = "x")
  expect_equal(expand$scales$get_scales("x")$expand, ggplot2::expansion(mult = .1))
  expect_null(expand$scales$get_scales("y"))
  mixed <- fmt_scale(p, x = list(breaks = c(1L, 3L)), y = list(breaks = 2L))
  expect_identical(ggplot2::ggplot_build(mixed)$layout$panel_params[[1L]]$y$get_labels(), "2")
})

test_that("scale changes preserve plotmath axis titles as data", {
  title <- quote(log[10](Dose))
  d <- data.frame(x = 1:3, y = 1:3)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y))
  inputs <- list(p + ggplot2::geom_point(),
                 p + ggplot2::geom_point() + ggplot2::scale_x_continuous(name = "Old"),
                 p + ggplot2::geom_point(data = identity))
  for (input in inputs) {
    output <- fmt_scale(input, x = list(name = title, breaks = 1:3, labels = ~ paste0(.x, "%")))
    built <- ggplot2::ggplot_build(output)
    expect_identical(built$plot$scales$get_scales("x")$name, title)
    expect_identical(built$layout$panel_params[[1L]]$x$get_labels(), c("1%", "2%", "3%"))
    expect_s3_class(ggplot2::ggplotGrob(output), "gtable")
  }
})

test_that("deferred temporal settings honor the latest field update across aliases", {
  days <- as.Date("2026-01-01") + 0:10
  p <- ggplot2::ggplot(data.frame(x = days, y = seq_along(days)), ggplot2::aes(x, y)) +
    ggplot2::geom_point(data = identity)
  dates <- list(date_breaks = "3 days", date_labels = "%d", date_minor_breaks = "2 days")
  explicit <- list(breaks = days[c(3L, 7L)], labels = function(x) format(x, "%Y-%m-%d"),
                   minor_breaks = days[c(2L, 4L)])
  p1 <- fmt_scale(fmt_scale(p, x = dates), x = explicit)
  expect_identical(na.omit(x_params(p1)$get_labels()), c("2026-01-03", "2026-01-07"))
  expect_equal(na.omit(x_params(p1)$minor_breaks), as.numeric(explicit$minor_breaks))
  native <- x_params(p + do.call(ggplot2::scale_x_date, c(explicit, dates)))
  for (input in list(fmt_scale(fmt_scale(p, x = explicit), x = dates),
                     fmt_scale(p, x = c(dates, explicit)))) {
    actual <- x_params(input)
    expect_identical(actual$get_labels(), native$get_labels())
    expect_equal(actual$minor_breaks, native$minor_breaks)
  }
})

test_that("discrete scale changes update continuous axis limits on existing scales", {
  d <- data.frame(x = letters[1:3], y = 1:3)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  args <- list(continuous.limits = c(0, 4))
  explicit <- p + ggplot2::scale_x_discrete()
  if ("continuous.limits" %in% names(formals(ggplot2::scale_x_discrete))) {
    panel_range <- function(plot) ggplot2::ggplot_build(plot)$layout$panel_params[[1L]]$x.range
    output <- fmt_scale(explicit, x = args)
    expected <- p + do.call(ggplot2::scale_x_discrete, args)
    expect_equal(panel_range(output), panel_range(expected))
    expect_equal(panel_range(fmt_scale(output, x = list(continuous.limits = NULL))),
                 panel_range(explicit))
    expect_null(explicit$scales$get_scales("x")$continuous_limits)
  } else {
    expect_error(fmt_scale(explicit, x = args), "continuous.limits", fixed = TRUE)
  }
})

test_that("infinite placeholder layers leave category scale selection to data", {
  p <- ggplot2::ggplot(data.frame(x = c(Inf, -Inf), y = 1:2), ggplot2::aes(x, y)) +
    ggplot2::geom_point() +
    ggplot2::geom_point(data = data.frame(x = letters[1:3], y = 1:3))
  axis <- function(p) ggplot2::ggplot_build(p)$plot$scales$get_scales("x")
  expect_s3_class(axis(p), "ScaleDiscretePosition")
  padded <- fmt_expand(p, axis = "x", add = 1)
  expect_s3_class(axis(padded), "ScaleDiscretePosition")
  expect_equal(axis(padded)$expand, ggplot2::expansion(add = 1))
  titled <- fmt_scale(p, x = list(labels = toupper))
  expect_identical(as.character(x_params(titled)$get_labels()), c("A", "B", "C"))
  expect_null(p$scales$get_scales("x"))
})

test_that("axis defaults retain plot environment scale constructors", {
  p <- local({
    scale_x_continuous <- function() ggplot2::scale_x_continuous(name = "Custom", transform = "log10")
    ggplot2::ggplot(data.frame(x = c(1, 10, 100), y = 1:3), ggplot2::aes(x, y)) + ggplot2::geom_point()
  })
  base <- ggplot2::ggplot_build(p)
  expect_equal(as.numeric(base$data[[1L]]$x), 0:2)
  formatted <- list(fmt_scale(p, x = list(breaks = c(1, 10, 100))),
    fmt_expand(p, axis = "x", mult = .05))
  for (q in formatted) {
    result <- ggplot2::ggplot_build(q)
    expect_identical(result$data[[1L]]$x, base$data[[1L]]$x)
    expect_identical(result$layout$panel_scales_x[[1L]]$name, "Custom")
  }
})

test_that("position scale field extraction does not enumerate the prototype", {
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 4:6), ggplot2::aes(x, y)) +
    ggplot2::geom_point() + ggplot2::scale_x_continuous(name = "Original")
  scale <- p$scales$get_scales("x")
  args <- list(breaks = function(x) range(x), labels = function(x) paste0("x", x))
  fn <- .update_position_scale
  env <- new.env(parent = environment(fn))
  env$as.list <- function(x, ...) {
    if (inherits(x, "Scale")) stop("enumerated the complete candidate scale")
    base::as.list(x, ...)
  }
  environment(fn) <- env
  expected <- .update_position_scale(scale, args, "x", "scale_x_continuous", fields_only = TRUE)
  result <- fn(scale, args, "x", "scale_x_continuous", fields_only = TRUE)
  expect_identical(names(result), names(expected))
  expect_identical(result$breaks(c(1, 3)), expected$breaks(c(1, 3)))
  expect_identical(result$labels(2:3), c("x2", "x3"))
})

test_that("scale callback replacement leaves unrelated lazy bindings untouched", {
  label <- function(x) paste0("old", x)
  next_label <- function(x) paste0("new", x)
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) +
    ggplot2::geom_point() + ggplot2::scale_x_continuous(labels = label)
  scale <- p$scales$get_scales("x")
  delayedAssign("unrelated", stop("forced an unrelated scale binding"), assign.env = scale)
  expect_identical(fmt_scale(p, x = list(labels = label)), p)
  changed <- fmt_scale(p, x = list(labels = next_label))
  expect_identical(changed$scales$get_scales("x")$labels(c(1, 2)), c("new1", "new2"))
  expect_identical(scale$labels(c(1, 2)), c("old1", "old2"))
})

test_that("literal data-pronoun scale inference uses column storage", {
  d <- data.frame(group = factor(c("a", "b")), score = c(2, 3))
  fn <- .detect_scale_type
  p <- ggplot2::ggplot(d, ggplot2::aes(.data[["group"]], .data$score)) + ggplot2::geom_point()
  p$plot_env <- baseenv()
  local_mocked_bindings(eval_tidy = function(...) stop("evaluated a literal data-pronoun axis in a data mask"),
    .package = "rlang")
  expect_identical(fn(p, "x", defer = TRUE), "scale_x_discrete")
  expect_identical(fn(p, "y", defer = TRUE), "scale_y_continuous")
  expect_identical(fn(p, "x"), "scale_x_discrete")
})

test_that("position scale validation reads constructor formals once", {
  f <- .update_position_scale
  seen <- 0L
  environment(f) <- list2env(list(formals = function(fun) {
    if (identical(substitute(fun), quote(fn))) seen <<- seen + 1L
    base::formals(fun)
  }), parent = environment(f))
  scale <- f(NULL, list(limits = c(3, 7), name = "Numeric axis"), "x", "scale_x_continuous")
  expect_identical(scale$limits, c(3, 7))
  expect_identical(scale$name, "Numeric axis")
  expect_identical(seen, 1L)
})

test_that("unaliased deferred scale arguments skip duplicate row flags", {
  f <- .update_position_scale
  environment(f) <- list2env(list(duplicated = function(x, ..., fromLast = FALSE) {
    if (isTRUE(fromLast) && identical(sort(x), c("breaks", "limits")))
      stop("checked duplicate rows for distinct scale controls")
    base::duplicated(x, ..., fromLast = fromLast)
  }), parent = environment(f))
  scale <- f(NULL, list(limits = c(1, 7), breaks = c(2, 6)), "x", "scale_x_continuous",
             arg_calls = c(limits = 1L, breaks = 2L))
  expect_identical(scale$limits, c(1, 7))
  expect_identical(scale$breaks, c(2, 6))
})

test_that("bare scale mapping symbols reuse their resolved name", {
  fn <- .detect_scale_type
  n <- 0L
  environment(fn) <- list2env(list(as.character = function(x, ...) {
    if (identical(substitute(x), quote(expr)) && identical(x, quote(z))) n <<- n + 1L
    base::as.character(x, ...)
  }), parent = environment(fn))
  z <- c(1L, 2L, 3L)
  p <- ggplot2::ggplot(data.frame(y = 1:3), ggplot2::aes(z, y)) + ggplot2::geom_point()
  expect_identical(fn(p, "x", defer = TRUE), "scale_x_continuous")
  expect_lte(n, 2L)
})

test_that("Ordered axes retain custom ordinal scales", {
  p <- local({
    scale_x_ordinal <- function(...) ggplot2::scale_x_discrete(
      limits = c("high", "low"), name = "native ordinal", ...)
    d <- data.frame(x = ordered(c("low", "high")), y = 1:2)
    ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  })
  axis <- function(plot) ggplot2::ggplot_build(plot)$layout$panel_scales_x[[1L]]
  expected <- axis(p)
  expect_identical(expected$get_limits(), c("high", "low"))
  for (changed in list(fmt_scale(p, x = list(breaks = "low")),
                       fmt_expand(p, mult = .1, axis = "x"))) {
    scale <- axis(changed)
    expect_identical(scale$get_limits(), expected$get_limits())
    expect_identical(scale$name, "native ordinal")
  }
})

test_that("Elapsed-time axes use native scale dispatch", {
  ns <- asNamespace("ggplot2")
  methods <- get(".__S3MethodsTable__.", ns, inherits = FALSE)
  old <- get0("scale_type.difftime", methods, inherits = FALSE)
  withr::defer(if (is.null(old)) rm("scale_type.difftime", envir = methods) else
    assign("scale_type.difftime", old, envir = methods))
  registerS3method("scale_type", "difftime", function(x) c("duration_test", "continuous"), envir = ns)
  p <- local({
    scale_x_duration_test <- function(...) ggplot2::scale_x_continuous(name = "elapsed axis", ...)
    d <- data.frame(x = as.difftime(1:4, units = "hours"), y = 1:4)
    ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  })
  changed <- list(p, fmt_expand(p, mult = .1, axis = "x"),
                  fmt_scale(p, x = list(breaks = 1:4)))
  for (plot in changed) {
    axis <- ggplot2::ggplot_build(plot)$layout$panel_scales_x[[1L]]
    expect_identical(axis$name, "elapsed axis")
  }
})

test_that("Position formatting follows the native scale after a layer is filtered to panels", {
  if ("layout" %in% names(formals(ggplot2::layer))) {
    a <- data.frame(x = 1L, y = 1L, g = "A")
    b <- data.frame(x = "Bcat", y = 2L, g = "B")
    p <- ggplot2::ggplot() +
      ggplot2::geom_point(ggplot2::aes(x, y), data = a, layout = 2L) +
      ggplot2::geom_point(ggplot2::aes(x, y), data = b) +
      ggplot2::facet_wrap(ggplot2::vars(g))
    native <- ggplot2::ggplot_build(p)
    for (q in list(fmt_scale(p, x = list(name = "Panel key")),
                   fmt_expand(p, mult = .1, axis = "x"))) {
      built <- ggplot2::ggplot_build(q)
      expect_identical(nrow(built$data[[1L]]), 0L)
      expect_identical(built$layout$panel_scales_x[[1L]]$get_limits(),
                       native$layout$panel_scales_x[[1L]]$get_limits())
    }
  } else {
    p <- ggplot2::ggplot(data.frame(x = c("A", "B"), y = 1:2), ggplot2::aes(x, y)) +
      ggplot2::geom_point()
    expect_identical(ggplot2::ggplot_build(fmt_expand(p, mult = .1, axis = "x"))$layout$
      panel_scales_x[[1L]]$get_limits(), c("A", "B"))
  }
})

test_that("One computed scale argument is enough to defer the position constructor", {
  p <- ggplot2::ggplot(data.frame(raw = 1:10), ggplot2::aes(x = after_stat(x) + abs(raw))) +
    ggplot2::geom_histogram(binwidth = 1)
  f <- .detect_scale_type
  environment(f) <- list2env(list(vapply = function(X, FUN, FUN.VALUE, ...) {
    if (identical(substitute(FUN), quote(mapping_is_late))) stop("visited every later scale argument")
    base::vapply(X, FUN, FUN.VALUE, ...)
  }), parent = environment(f))
  expect_null(f(p, "x", defer = TRUE))
})

test_that("Position formatters see the panel variable supplied by ggplot2", {
  d <- data.frame(PANEL = 10:12, y = 1:3)
  p <- ggplot2::ggplot(d, ggplot2::aes(PANEL, y)) + ggplot2::geom_point()
  q <- ggplot2::ggplot(d["y"], ggplot2::aes(.data[["PANEL"]], y)) + ggplot2::geom_point()
  for (plot in list(p, q)) {
    scale <- function(x) ggplot2::ggplot_build(x)$layout$panel_scales_x[[1L]]
    expected <- scale(plot)
    for (changed in list(fmt_scale(plot, x = list(name = "Panels")),
                         fmt_expand(plot, axis = "x", mult = .1))) {
      expect_identical(scale(changed)$get_limits(), expected$get_limits())
    }
  }
})

test_that("Existing position scales accept plain titles without reconstruction", {
  f <- .update_position_scale
  environment(f) <- list2env(list(do.call = function(what, args, ...) {
    if (identical(substitute(what), quote(fn))) stop("rebuilt a position scale for its literal title")
    base::do.call(what, args, ...)
  }), parent = environment(f))
  testthat::local_mocked_bindings(.update_position_scale = f, .package = "UtilsR")
  p <- ggplot2::ggplot(data.frame(x = 1:7, y = 2:8), ggplot2::aes(x, y)) +
    ggplot2::geom_point() + ggplot2::scale_x_log10(breaks = c(1, 2, 4))
  for (title in list("Adjusted title", NULL)) {
    q <- fmt_scale(p, x = list(name = title))
    scale <- q$scales$get_scales("x")
    expect_identical(scale$name, title)
    expect_identical(scale$breaks, p$scales$get_scales("x")$breaks)
    expect_identical(scale$trans$name, p$scales$get_scales("x")$trans$name)
  }
})

test_that("Earlier position aliases can choose a native axis", {
  p <- local({
    scale_xmin_discrete <- function(...) ggplot2::scale_x_discrete(name = "interval key", ...)
    ggplot2::ggplot() +
      ggplot2::geom_rect(
        ggplot2::aes(xmin = lo, xmax = hi, ymin = 0, ymax = 1),
        data = data.frame(lo = "a", hi = "b")
      ) +
      ggplot2::geom_point(ggplot2::aes(x, y), data = data.frame(x = 1.5, y = .5))
  })
  axis <- function(plot) ggplot2::ggplot_build(plot)$layout$panel_scales_x[[1L]]
  expected <- axis(p)
  expect_identical(expected$get_limits(), c("a", "b"))
  for (changed in list(fmt_scale(p, x = list(breaks = "a")),
                       fmt_expand(p, mult = .1, axis = "x"))) {
    scale <- axis(changed)
    expect_identical(scale$get_limits(), expected$get_limits())
    expect_identical(scale$name, "interval key")
  }
})

test_that("Patchwork indexing is used when list conversion is unavailable", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, wt)) + ggplot2::geom_point()
  pw <- patchwork::wrap_plots(p, p + ggplot2::labs(title = "Second"))
  expected <- lapply(seq_along(pw), function(i) pw[[i]])
  list_method <- utils::getS3method
  testthat::local_mocked_bindings(getS3method = function(f, class, ...) {
    if (identical(f, "as.list") && identical(class, "patchwork")) return(NULL)
    list_method(f, class, ...)
  }, .package = "utils")
  children <- .patchwork_children
  environment(children) <- list2env(list(as.list = function(x, ...) {
    stop("called missing patchwork list method")
  }), parent = environment(children))
  expect_identical(children(pw), expected)
})

test_that("Reciprocal scales preserve the observed side of open limits", {
  for (x in list(1:5, -5:-1)) {
    data <- data.frame(x = x, y = seq_along(x))
    base <- ggplot2::ggplot(data, ggplot2::aes(x, y)) + ggplot2::geom_point()
    original <- base + ggplot2::scale_x_continuous(limits = c(x[2L], NA))
    inverse <- fmt_scale(original, x = list(transform = "reciprocal"))
    points <- function(p) as.numeric(ggplot2::ggplot_build(p)$data[[1L]]$x)
    expect_equal(points(inverse), c(NA, 1 / x[-1L]))
    expect_equal(points(fmt_scale(inverse, x = list(transform = "identity"))),
                 points(original))
  }
})

test_that("Position aliases earlier in a shared mapping retain the native axis", {
  p <- local({
    scale_xmin_discrete <- function(...) ggplot2::scale_x_discrete(name = "interval", ...)
    d <- data.frame(a = c("A", "B"), b = c("B", "C"), x = c(1.2, 2.1), y = 1:2)
    ggplot2::ggplot(d, ggplot2::aes(xmin = a, xmax = b, x = x, y = y)) +
      ggplot2::geom_point()
  })
  axis <- function(p) ggplot2::ggplot_build(p)$layout$panel_scales_x[[1L]]
  native <- axis(p)
  expect_s3_class(native, "ScaleDiscrete")
  expect_identical(axis(fmt_scale(p, x = list(name = "label")))$get_limits(), native$get_limits())
})

test_that("Mapped bounds still choose the position scale alongside a fixed x", {
  p <- local({
    scale_xmin_discrete <- function(...) ggplot2::scale_x_discrete(name = "Alias axis", ...)
    data <- data.frame(lo = letters[1:3], hi = letters[2:4], x = 1:3, y = 1:3)
    ggplot2::ggplot(data, ggplot2::aes(xmin = lo, xmax = hi, y = y)) +
      ggplot2::geom_point(x = 1.5) +
      ggplot2::geom_point(ggplot2::aes(x = x, y = y), inherit.aes = FALSE)
  })
  axis <- function(p) ggplot2::ggplot_build(p)$layout$panel_scales_x[[1L]]
  expected <- axis(p)
  expect_identical(expected$get_limits(), letters[1:4])
  scaled <- axis(fmt_scale(p, x = list(breaks = c("a", "c"))))
  expanded <- axis(fmt_expand(p, mult = .1, axis = "x"))
  expect_identical(as.character(scaled$get_breaks()), c("a", "c"))
  expect_identical(expanded$expand, ggplot2::expansion(mult = .1))
  for (scale in list(scaled, expanded)) {
    expect_identical(scale$name, expected$name)
    expect_identical(scale$get_limits(), expected$get_limits())
  }
})

test_that("Matching scale fields retain annotated patchworks", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point() +
    ggplot2::scale_x_continuous(breaks = c(2, 3))
  panel <- (p + p) + patchwork::plot_annotation(title = "Scale settings")
  f <- fmt_scale
  environment(f) <- list2env(list(.from_plot_list = function(...) {
    stop("reassembled patchwork with matching scale fields")
  }), parent = environment(f))
  expect_identical(f(panel, x = list(breaks = c(2, 3))), panel)
  changed <- fmt_scale(panel, x = list(breaks = c(2, 4)))
  expect_identical(changed[[1L]]$scales$get_scales("x")$breaks, c(2, 4))
  expect_identical(changed$patches$annotation$title, "Scale settings")
})

test_that("Custom transforms with native names respect open axis limits", {
  negate <- function(x) -x
  descending <- scales::new_transform("identity", negate, negate)
  increasing <- scales::new_transform("reverse", function(x) x + 2, function(x) x - 2)
  p <- ggplot2::ggplot(data.frame(x = 1:5), ggplot2::aes(x, x)) + ggplot2::geom_point() +
    ggplot2::scale_x_continuous(limits = c(2, NA))
  x <- function(p) as.numeric(ggplot2::ggplot_build(p)$data[[1L]]$x)
  expect_equal(x(fmt_scale(p, x = list(transform = descending))), c(NA, -2:-5),
               info = "obeyed the custom transform name instead of its direction")
  expect_equal(x(fmt_scale(p, x = list(transform = increasing))), c(NA, 4:7))
})

test_that("Custom continuous transforms named hms keep their scale arguments", {
  tr <- scales::new_transform("hms", function(x) 2 * x, function(x) x / 2)
  p <- ggplot2::ggplot(data.frame(x = 1:5, y = 6:10), ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::scale_x_continuous(transform = tr)
  expect_identical(.detect_scale_type(p, "x"), "scale_x_continuous")
  updated <- fmt_scale(p, x = list(n.breaks = 3L))
  scale <- updated$scales$get_scales("x")
  expect_identical(scale$n.breaks, 3L)
  expect_identical(scale$trans$transform(4), 8)
  native <- suppressMessages(p + ggplot2::scale_x_time())
  expect_identical(.detect_scale_type(native, "x"), "scale_x_time")
})

test_that("Scale type discovery calculates position alias names once per axis", {
  p <- ggplot2::ggplot(data.frame(x = 1:6, y = 6:1), ggplot2::aes(x, y)) +
    ggplot2::geom_point(mapping = ggplot2::aes(y = y), inherit.aes = FALSE) +
    ggplot2::geom_point(mapping = ggplot2::aes(y = y), inherit.aes = FALSE) +
    ggplot2::geom_point(mapping = ggplot2::aes(x = x, y = y))
  fn <- .detect_scale_type
  count <- 0L
  environment(fn) <- list2env(list(paste0 = function(...) {
    out <- base::paste0(...)
    if (length(out) == 10L && identical(out[[1L]], "xmin")) {
      count <<- count + 1L
      if (count > 1L) stop("reconstructed the same scale alias names")
    }
    out
  }), parent = environment(fn))
  expect_identical(fn(p, "x", defer = TRUE), "scale_x_continuous")
  expect_identical(count, 1L)
})

test_that("Scale inference respects a local data pronoun accessor", {
  p <- local({
    `[[` <- function(x, i, ...) {
      if (inherits(x, "rlang_data_pronoun")) {
        return(factor(c("low", "high", "low"), levels = c("low", "mid", "high")))
      }
      base::`[[`(x, i, ...)
    }
    ggplot2::ggplot(data.frame(x = 1:3, y = 2:4), ggplot2::aes(.data[["x"]], y)) +
      ggplot2::geom_point()
  })
  built <- ggplot2::ggplot_build(fmt_scale(p, x = list(drop = FALSE)))
  expect_identical(built$layout$panel_scales_x[[1L]]$get_limits(), c("low", "mid", "high"))
})

test_that("Half-open position limits retain the correct side of bounded decreasing transforms", {
  tr <- scales::new_transform("bounded reverse", function(x) -x / sqrt(1 + x * x),
                              function(z) -z / sqrt(1 - z * z))
  d <- data.frame(x = 1:6, y = 1:6)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  for (limits in list(c(NA, 4), c(3, NA))) {
    original <- p + ggplot2::scale_x_continuous(limits = limits)
    changed <- fmt_scale(original, x = list(transform = tr))
    visible_y <- function(plot) {
      layer <- ggplot2::layer_data(plot)
      layer$y[!is.na(layer$x)]
    }
    expect_identical(visible_y(changed), visible_y(original))
  }
})

test_that("Queued scale formatting survives a mapping that becomes directly inferable", {
  d <- data.frame(x = 1:4, y = 1:4)
  p <- ggplot2::ggplot(d, ggplot2::aes(x = x + 1, y = y)) + ggplot2::geom_point()
  ref <- p + ggplot2::aes(x = x) + ggplot2::scale_x_continuous(
    name = "Keep label", expand = ggplot2::expansion(add = 2)
  )
  first_scale <- fmt_scale(p, x = list(name = "Keep label")) + ggplot2::aes(x = x)
  first_expand <- fmt_expand(p, axis = "x", add = 2) + ggplot2::aes(x = x)
  spec <- function(plot) {
    b <- ggplot2::ggplot_build(plot)
    list(name = b$layout$panel_scales_x[[1L]]$name, range = b$layout$panel_params[[1L]]$x.range)
  }
  out <- list(fmt_expand(first_scale, axis = "x", add = 2),
              fmt_scale(first_expand, x = list(name = "Keep label")))
  for (plot in out) expect_identical(spec(plot), spec(ref))
  override <- out[[1L]] + ggplot2::scale_x_continuous(name = "Override")
  expect_identical(spec(override)$name, "Override")
})

test_that("Changing an existing axis title needs no scale constructor lookup", {
  update <- .update_position_scale
  environment(update) <- list2env(list(getExportedValue = function(ns, name) {
    if (identical(name, "scale_x_continuous")) stop("looked up an unused scale constructor for a title")
    base::getExportedValue(ns, name)
  }), parent = environment(update))
  scale <- ggplot2::scale_x_continuous(name = "old", limits = c(1, 6))
  expect_identical(update(scale, list(name = "new"), "x", "scale_x_continuous", fields_only = TRUE),
                   list(name = "new"))
  expect_identical(update(scale, list(name = NULL), "x", "scale_x_continuous")$limits, scale$limits)
  expect_null(scale$name)
})

test_that("Scale inference uses a finite endpoint before flagging all coordinates", {

  n <- 2100L
  p <- ggplot2::ggplot(data.frame(x = c(-Inf, seq_len(n - 1L)), y = seq_len(n)),
                       ggplot2::aes(x, y)) + ggplot2::geom_point()
  f <- .detect_scale_type
  environment(f) <- list2env(list(is.infinite = function(x) {
    if (identical(substitute(x), quote(d)) && length(x) == n)
      stop("flagged the full scale mapping after a finite endpoint")
    base::is.infinite(x)
  }), parent = environment(f))
  expect_identical(f(p, "x"), "scale_x_continuous")

})
