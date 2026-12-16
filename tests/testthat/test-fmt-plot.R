plot_fixture <- function() {
  d <- data.frame(x = 1:3, y = c(2, 4, 3))
  ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
}

test_that("fmt_plot() and fmt_plot_base() format each plot of a plain list", {
  p <- plot_fixture()

  res <- fmt_plot(list(a = p, b = p), plot.margin = 4)
  expect_type(res, "list")
  expect_named(res, c("a", "b"))
  for (q in res) {
    expect_s3_class(q, "ggplot")
    expect_equal(as.numeric(q$theme$plot.margin), rep(4, 4))
  }

  res <- fmt_plot_base(list(p, p | p), ggtheme = ggplot2::theme_bw(),
                       labs_list = list(x = "X"))
  expect_length(res, 2L)
  expect_s3_class(res[[2]], "patchwork")
  # get_labs() exists only from ggplot2 4.0; 3.5.0 keeps labels in `$labels`.
  labs_of <- if (exists("get_labs", envir = asNamespace("ggplot2"), inherits = FALSE)) {
    ggplot2::get_labs
  } else {
    function(plot) plot$labels
  }
  expect_identical(labs_of(res[[1]])$x, "X")
  expect_identical(labs_of(res[[2]][[1]])$x, "X")

  expect_error(fmt_plot(list(p, 1), plot.margin = 4), "ggplot")
  expect_error(fmt_plot_base(list(p, 1), labs_list = list(x = "X")), "ggplot")
})

test_that("fmt_plot() rejects arguments it does not have", {
  p <- plot_fixture()
  expect_error(fmt_plot(p, fmt_strip_list = list(label = "A")), "unused argument")
  expect_error(fmt_plot(p, plot_margin = 4), "unused argument")
})

test_that("fmt_plot_base() applies scale settings through fmt_scale()", {
  d <- data.frame(x = 1:3, y = c(2, 4, 3), g = c("a", "b", "c"))
  p_con <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  p_dis <- ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_col()

  # A discrete axis keeps a discrete scale instead of failing to build.
  res <- fmt_plot_base(p_con | p_dis, scale_x_list = list(expand = c(0, 0)))
  expect_no_error(built <- ggplot2::ggplot_build(res[[2]]))
  expect_s3_class(built$layout$panel_scales_x[[1]], "ScaleDiscrete")

  # An existing scale keeps the settings the list leaves out, without messages.
  p_log <- p_con + ggplot2::scale_y_log10()
  expect_no_message(res <- fmt_plot_base(p_log | p_log, scale_y_list = list(limits = c(1, 10))))
  native <- (p_con + ggplot2::scale_y_log10(limits = c(1, 10)))$scales$get_scales("y")
  for (i in 1:2) {
    sc <- res[[i]]$scales$get_scales("y")
    expect_identical(sc$trans$name, "log-10")
    expect_equal(sc$limits, native$limits)
  }

  res <- fmt_plot_base(list(p_con, p_con), scale_y_list = list(limits = c(0, 5)))
  expect_length(res, 2L)
  expect_equal(res[[2]]$scales$get_scales("y")$limits, c(0, 5))
})

test_that("fmt_plot validates option lists and numeric margins before applying formatters", {
  for (arg in c("fmt_axis_list", "fmt_tag_list", "fmt_legend_list", "fmt_ref_list")) {
    for (bad in list(1, list(TRUE), list(plot = 1), setNames(list(1, 2), c("x", "x")))) {
      args <- list(plot = quote(stop("plot evaluated")))
      args[arg] <- list(bad)
      expect_error(do.call(fmt_plot, args), arg)
    }
  }
  for (bad in list(NA_real_, Inf, matrix(1), structure(1, class = "integer64"))) {
    expect_error(fmt_plot(stop("plot evaluated"), plot.margin = bad), "plot.margin")
  }
})

test_that("fmt_plot_base preflights named option lists before theme factories", {
  for (arg in c("labs_list", "scale_y_list", "scale_x_list")) {
    for (bad in list(1, list("x"), setNames(list(1, 2), c("x", "x")))) {
      args <- list(plot = plot_fixture(), ggtheme = function() stop("theme evaluated"))
      args[arg] <- list(bad)
      expect_error(do.call(fmt_plot_base, args), arg)
    }
  }
  p <- plot_fixture()
  expect_identical(fmt_plot_base(p, labs_list = list()), p)
})

test_that("plot-leaf traversal retains unchanged siblings and edits each data leaf once", {
  p <- plot_fixture()
  pw <- patchwork::wrap_plots(p, p + p, patchwork::plot_spacer()) +
    patchwork::plot_annotation(title = "Container")
  expect_identical(UtilsR:::.map_plot_leaves(pw, identity), pw)
  seen <- 0L
  out <- UtilsR:::.map_plot_leaves(pw, function(p) {
    seen <<- seen + 1L
    if (seen == 2L) p + ggplot2::labs(title = "Edited") else p
  })
  expect_identical(seen, 3L)
  expect_identical(out[[1]], pw[[1]])
  expect_identical(out[[2]][[1]]$labels$title, "Edited")
  expect_identical(out$patches$annotation, pw$patches$annotation)
  expect_identical(out$patches$layout, pw$patches$layout)
})

test_that("plot containers reject arrays before flattening away dimensions", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  plots <- structure(list(p, p), dim = c(1L, 2L))
  expect_error(fmt_text(plots, title = "Title"), "one-dimensional")
  expect_error(fmt_scale(plots), "one-dimensional")
  expect_identical(fmt_text(list(a = p, b = p)), list(a = p, b = p))
})

test_that("base plot formatting preserves quoted lab values", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  label <- quote(alpha + beta)
  plots <- fmt_plot_base(list(p, p), labs_list = list(title = label, x = quote(gamma)))
  for (plot in plots) {
    expect_identical(plot$labels$title, label)
    expect_identical(plot$labels$x, quote(gamma))
    expect_s3_class(ggplot2::ggplotGrob(plot), "gtable")
  }
})

test_that("strip formatting validates wrapped panels during leaf collection", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  nested <- p | p
  fn <- fmt_strip
  env <- new.env(parent = environment(fn))
  env$inherits <- function(x, what, ...) {
    if (identical(what, "patchwork") && inherits(x, "patchwork")) {
      stop("ran a separate wrapped-panel traversal")
    }
    base::inherits(x, what, ...)
  }
  environment(fn) <- env
  expect_s3_class(fn(nested / p), "patchwork")
  expect_error(fn(nested / patchwork::wrap_elements(grid::rectGrob())), "wrap_elements")
})

test_that("recursive plot inspection walks patchwork leaves only once", {
  p <- ggplot2::ggplot(data.frame(x = 1:4, y = 4:1), ggplot2::aes(x, y)) + ggplot2::geom_point()
  pw <- patchwork::wrap_plots(p, patchwork::plot_spacer(), patchwork::wrap_plots(p, p))
  expected <- .to_plot_list(pw, recurse = TRUE)
  fn <- .to_plot_list
  env <- new.env(parent = environment(fn))
  env$.to_plot_list <- function(...) stop("scanned patchwork children before visiting leaves")
  environment(fn) <- env
  expect_identical(fn(pw, recurse = TRUE), expected)
  expect_length(expected$plots, 3L)
})

test_that("scale inference snapshots do not inspect unrelated bindings", {
  scales <- plot_fixture()$scales
  reads <- 0L
  makeActiveBinding("unused", function() { reads <<- reads + 1L; 1 }, scales)
  result <- .scale_inference_parent(scales)
  expect_equal(reads, 0L)
  for (name in c("add_defaults", "add_missing")) {
    original <- scales[[name]]
    copy <- result[[name]]
    expect_identical(environment(copy)[["f"]], environment(original)[["f"]])
  }
})

test_that("scale clones preserve deferred labels without evaluation", {
  for (active in c(TRUE, FALSE)) {
    reads <- 0L
    scale <- ggplot2::scale_x_continuous()
    rm("labels", envir = scale)
    if (active) makeActiveBinding("labels", function() { reads <<- reads + 1L; ggplot2::waiver() }, scale) else
      delayedAssign("labels", { reads <<- reads + 1L; ggplot2::waiver() }, assign.env = scale, eval.env = new.env(parent = environment()))
    p <- plot_fixture() + scale
    copy <- .clone_plot_scales(p$scales)$scales[[1L]]
    expect_equal(reads, 0L)
    if (active) expect_true(bindingIsActive("labels", copy)) else
      expect_true(rlang::env_binding_are_lazy(copy, "labels")[[1L]])
    expect_s3_class(copy$labels, "waiver")
    expect_equal(reads, 1L)
  }
})

test_that("facet strip scalar and named labels need no level discovery", {
  values <- list(g = rep(c("a", "b", "c"), 300L), h = rep("panel", 900L))
  fn <- .fmt_strip_labeller
  env <- new.env(parent = environment(fn))
  env$unique <- function(...) stop("deduplicated facet values")
  environment(fn) <- env
  for (replacement in list("Group", c(a = "A", c = "C"))) {
    expected <- .fmt_strip_labeller(ggplot2::label_value, "g", replacement)(values)
    expect_identical(fn(ggplot2::label_value, "g", replacement)(values), expected)
  }
})

test_that("background stripes reuse the categorical axis observation check", {
  d <- data.frame(g = rep(c(NA, "B", "A"), 300L), y = seq_len(900L))
  p <- ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_point()
  expected <- ggplot2::ggplot_build(fmt_bg(p))$data[[1L]]
  fn <- fmt_bg
  env <- new.env(parent = environment(fn))
  checks <- 0L
  env$is.na <- function(x) {
    if (identical(x, d$g)) checks <<- checks + 1L
    base::is.na(x)
  }
  environment(fn) <- env
  expect_identical(ggplot2::ggplot_build(fn(p))$data[[1L]], expected)
  expect_identical(checks, 1L)
})

test_that("comparison preparation does not recycle full ordinary mappings", {
  d <- data.frame(g = rep(c("B", "A"), each = 200L), y = as.double(seq_len(400L)))
  p <- ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_boxplot()
  expected <- suppressMessages(fmt_com(p))
  fn <- fmt_com
  env <- new.env(parent = environment(fn))
  env$rep <- function(x, ..., length.out = NA) {
    if (!is.na(length.out) && length.out == length(x) && length(x) == 400L) {
      calls <- sys.calls()
      if (any(vapply(calls, function(cl) identical(cl[[1L]], quote(get_comparisons)), logical(1))))
        stop("recycled a full comparison column")
    }
    if (missing(length.out)) base::rep(x, ...) else base::rep(x, ..., length.out = length.out)
  }
  environment(fn) <- env
  result <- suppressMessages(fn(p))
  expect_length(result$layers, length(expected$layers))
})

test_that("axis tile guides keep fully labelled keys", {
  parent <- ggplot2::ggproto(NULL, ggplot2::GuideAxis,
    build_labels = function(key, elements, params) key)
  fn <- .axis_tile_guide
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, i, ...) {
    if (is.data.frame(x) && ".fmt_label" %in% names(x) &&
        !missing(i) && is.logical(i) && isTRUE(all(i))) stop("copied all axis label rows")
    base::"["(x, i, ...)
  }
  environment(fn) <- env
  guide <- fn(parent, list(mode = "tile"))
  key <- data.frame(x = 1:80, .fmt_label = TRUE)
  expect_identical(guide$build_labels(key, list(), list()), key)
  key$.fmt_label[2L] <- FALSE
  expect_identical(guide$build_labels(key, list(), list()), key[-2L, ])
})

test_that("histogram positions share one unbinned restore index", {
  p <- ggplot2::ggplot(data.frame(x = seq(0, 10, length.out = 303L)), ggplot2::aes(x)) +
    ggplot2::geom_histogram(bins = 100L)
  p <- fmt_his(p)
  expected <- ggplot2::ggplot_build(p)$data
  # the overlay is drawn under the plot's layers (2026-12-09)
  index <- which(vapply(p$layers, inherits, logical(1), "LayerHis"))
  geom <- p$layers[[index]]$geom
  method <- environment(geom$use_defaults)$f
  env <- new.env(parent = environment(method))
  calls <- 0L
  env$any <- function(...) {
    calls <<- calls + 1L
    if (calls > 1L) stop("rescanned histogram bin markers")
    base::any(...)
  }
  environment(method) <- env
  p$layers[[index]]$geom <- ggplot2::ggproto(NULL, geom, use_defaults = method)
  expect_identical(ggplot2::ggplot_build(p)$data, expected)
})

test_that("background palettes build fallback levels only for unmatched training", {
  d <- data.frame(g = rep(letters[1:10], 8L), y = seq_len(80L),
    panel = rep(seq_len(8L), each = 10L))
  p <- ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(ggplot2::vars(panel), scales = "free_x")
  p <- fmt_bg(p, palcolor = stats::setNames(rep(c("red", "blue"), 5L), letters[1:10]))
  expected <- ggplot2::ggplotGrob(p)
  geom <- p$layers[[1L]]$geom
  draw <- environment(geom$draw_layer)$f
  env <- new.env(parent = environment(draw))
  env$unique <- function(x, ...) {
    if (is.character(x) && length(x) > nrow(d)) stop("combined unnecessary fallback levels")
    base::unique(x, ...)
  }
  environment(draw) <- env
  p$layers[[1L]]$geom <- ggplot2::ggproto(NULL, geom, draw_layer = draw)
  expect_identical(ggplot2::ggplotGrob(p)$layout, expected$layout)
})

test_that("statistical comparisons decode only distinct factor labels", {
  d <- data.frame(g = ordered(rep(c("B", "A"), each = 130L), levels = c("unused", "A", "B")),
    y = seq_len(260L))
  p <- ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_boxplot()
  expected <- suppressMessages(fmt_com(p))
  fn <- fmt_com
  env <- new.env(parent = environment(fn))
  env$as.character <- function(x, ...) {
    cl <- substitute(x)
    if (is.factor(x) && length(x) > 100L && is.call(cl) && identical(cl[[2L]], quote(x_data)))
      stop("decoded full comparison groups")
    base::as.character(x, ...)
  }
  environment(fn) <- env
  actual <- suppressMessages(fn(p))
  expect_length(actual$layers, length(expected$layers))
})

test_that("scale inference reads ordinary mapped columns directly", {
  d <- data.frame(value = seq_len(80L), cat = rep(c("b", "a"), 40L))
  p <- ggplot2::ggplot(d, ggplot2::aes(cat, value)) + ggplot2::geom_point()
  original <- rlang::eval_tidy
  local_mocked_bindings(eval_tidy = function(expr, data = NULL, ...) {
    if (identical(data, d) && is.symbol(rlang::get_expr(expr)))
      stop("evaluated an ordinary direct axis column")
    original(expr, data = data, ...)
  }, .package = "rlang")
  expect_identical(.detect_scale_type(p, "x"), "scale_x_discrete")
  expect_identical(.detect_scale_type(p, "y"), "scale_y_continuous")
})

test_that("recursive plot discovery keeps ordinary flat leaves directly", {
  p <- ggplot2::ggplot(iris, ggplot2::aes(Sepal.Length, Sepal.Width)) + ggplot2::geom_point()
  plots <- list(alpha = p, beta = p + ggplot2::labs(title = "B"))
  fn <- .to_plot_list
  environment(fn) <- list2env(list(.map_plot_leaves = function(...) {
    stop("walked a validated flat list of plot leaves")
  }), parent = environment(fn))
  expect_identical(fn(plots, recurse = TRUE), .to_plot_list(plots, recurse = TRUE))
  expect_identical(fn(p, recurse = TRUE), .to_plot_list(p, recurse = TRUE))
  expect_error(fn(list(checked = p, invalid = 1), recurse = TRUE), "ggplot objects")
  annotated <- structure(plots, display_hint = "caller metadata")
  expect_null(attr(.to_plot_list(annotated, recurse = TRUE)$plots, "display_hint"))
})

test_that("recursive single-plot restoration skips remapping the plot tree", {
  p <- ggplot2::ggplot(iris, ggplot2::aes(Sepal.Length, Sepal.Width)) + ggplot2::geom_point()
  q <- p + ggplot2::labs(title = "Replacement")
  fn <- .from_plot_list
  environment(fn) <- list2env(list(.map_plot_leaves = function(...) {
    stop("walked the source to return a single formatted plot")
  }), parent = environment(fn))
  expect_identical(fn(list(q), FALSE, TRUE, pw_orig = p, recurse = TRUE), q)
})

test_that("unfaceted plots skip the facet expression walk", {
  p <- ggplot2::ggplot(iris, ggplot2::aes(Sepal.Length, Sepal.Width)) + ggplot2::geom_point()
  fn <- .plot_facet_columns
  environment(fn) <- list2env(list(lapply = function(x, fun, ...) {
    if (!length(x)) stop("walked an empty set of facet expressions")
    base::lapply(x, fun, ...)
  }), parent = environment(fn))
  expect_null(fn(p))
  facets <- p + ggplot2::facet_wrap(ggplot2::vars(Species))
  expect_identical(fn(facets), "Species")
})

test_that("complete named facet labels do not allocate replacement flags", {
  f <- .fmt_strip_labeller
  environment(f) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(mapped)) && !anyNA(x))
      stop("masked completely replaced strip labels")
    base::is.na(x)
  }), parent = environment(f))
  values <- data.frame(g = c("a", "b", "a"))
  actual <- f(ggplot2::label_value, "g", c(a = "A", b = "B"))
  expect_identical(actual(values), list(g = c("A", "B", "A")))
  partial <- f(ggplot2::label_value, "g", c(a = "A"))
  expect_identical(partial(values), list(g = c("A", "b", "A")))
})

test_that("facet column discovery distinguishes data and environment pronouns", {
  panel <- rep("outside", nrow(mtcars))
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) +
    ggplot2::facet_wrap(ggplot2::vars(f = .data$cyl, g = .env$panel, h = .data[["gear"]]))
  expect_setequal(.plot_facet_columns(p), c("f", "g", "h", "cyl", "gear"))
})

test_that("flat plot lists restore names without recursive traversal", {
  p <- ggplot2::ggplot() + ggplot2::labs(title = "Original")
  a <- p + ggplot2::labs(title = "First")
  b <- p + ggplot2::labs(title = "Second")
  f <- .from_plot_list
  environment(f) <- list2env(list(.map_plot_leaves = function(...) stop("remapped flat plot leaves")),
                             parent = environment(f))
  expect_identical(f(list(a, b), FALSE, FALSE, list(left = p, right = p), TRUE),
                   list(left = a, right = b))
})

test_that("scale inference reads the base mapping only once", {
  p <- ggplot2::ggplot(data.frame(a = c("d", "u"), b = c(1, 2)), ggplot2::aes(a, b)) +
    ggplot2::geom_vline(xintercept = 1) +
    ggplot2::geom_vline(xintercept = 2) +
    ggplot2::geom_point()
  reads <- 0L
  f <- .detect_scale_type
  environment(f) <- list2env(list("$" = function(x, name) {
    field <- as.character(substitute(name))
    if (identical(substitute(x), quote(plot)) && identical(field, "data")) reads <<- reads + 1L
    do.call(base::"$", list(x, field))
  }), parent = environment(f))
  expect_identical(f(p, "x"), "scale_x_discrete")
  expect_identical(reads, 1L)
})

test_that("plot text uses already sized ordinary label vectors", {
  fn <- fmt_text
  environment(fn) <- list2env(list("rep_len" = function(x, length.out) {
    if (length(x) == length.out && is.character(x) && is.null(attributes(x))) stop("unnecessary rep_len in fmt_text")
    base::rep_len(x, length.out)
  }), parent = environment(fn))
  p <- ggplot2::ggplot()
  out <- fn(list(p, p), title = c("One", "Two"), subtitle = "Shared")
  expect_identical(lapply(out, function(x) x$labels$title), list("One", "Two"))
  expect_identical(lapply(out, function(x) x$labels$subtitle), list("Shared", "Shared"))
})

test_that("flattening without overrides retains existing layout arguments", {
  fn <- fmt_flatten
  environment(fn) <- list2env(list("setdiff" = function(x, y) {
    if (identical(substitute(x), quote(names(layout_args))) && !length(y)) stop("unnecessary setdiff in fmt_flatten")
    base::setdiff(x, y)
  }), parent = environment(fn))
  p <- ggplot2::ggplot()
  result <- fn(list(p, p))
  expect_length(result, 2L)
  expect_equal(fn(list(p, p), ncol = 1L)$patches$layout$ncol, 1L)
})

test_that("reading nested leaves skips unchanged patchwork child comparisons", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  pw <- p + (p + patchwork::guide_area()) + patchwork::free(p)
  expected <- .to_plot_list(pw, recurse = TRUE)
  fn <- .to_plot_list
  map <- .map_plot_leaves
  env <- list2env(list(identical = function(x, y, ...) {
    if (base::identical(substitute(x), quote(updated))) stop("compared an unchanged leaf")
    base::identical(x, y, ...)
  }), parent = environment(fn))
  environment(fn) <- environment(map) <- env
  env$.map_plot_leaves <- map
  expect_identical(fn(pw, recurse = TRUE), expected)
  expect_length(expected$plots, 3L)
  expect_s3_class(expected$plots[[3L]], "free_plot")
})

test_that("Plot readers enumerate ordinary patchworks once", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  pw <- patchwork::wrap_plots(p, p, p + patchwork::plot_spacer())
  flat <- .to_plot_list
  visit <- .map_plot_leaves
  env <- list2env(list("[[" = function(x, i, ...) {
    if (inherits(x, "patchwork")) stop("indexed ordinary patchwork children individually")
    base::`[[`(x, i, ...)
  }), parent = environment(flat))
  environment(flat) <- environment(visit) <- env
  env$.map_plot_leaves <- visit
  expect_identical(flat(pw)$plots, Filter(function(x) inherits(x, "gg"),
    lapply(seq_along(pw), function(i) pw[[i]])))
  found <- list()
  expect_identical(visit(pw, function(leaf) { found[[length(found) + 1L]] <<- leaf; leaf },
                         read_only = TRUE), pw)
  expect_identical(found, .to_plot_list(pw, recurse = TRUE)$plots)
})

test_that("A uniform character axis produces the same single background stripe", {
  d <- data.frame(x = rep.int("one group", 1500L), y = seq_len(1500L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  f <- fmt_bg
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(axis_values)) && length(x) == nrow(d))
      stop("hashed every copy of the background axis")
    base::unique(x, ...)
  }), parent = environment(f))
  expect_identical(ggplot2::ggplot_build(f(p))$data[[1L]],
                   ggplot2::ggplot_build(fmt_bg(p))$data[[1L]])
})

test_that("One histogram bin per ordered facet keeps the native panel rows", {
  n <- 36L
  d <- data.frame(x = rep(c(1, 2), n), y = rep(c(1, 2), n),
                  facet = factor(rep(seq_len(n), each = 2L)))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(ggplot2::vars(facet))
  p <- fmt_his(p, binwidth = 50)
  built <- ggplot2::ggplot_build(p)
  # the overlay is drawn under the plot's layers (2026-12-09)
  expected <- built$data[[1L]]
  expect_identical(nrow(expected), n)
  data <- expected
  attr(data, "fmt_his_layer") <- p$layers[[1L]]
  facet <- built$plot$facet
  method <- environment(facet$finish_data)$f
  environment(method) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(panel)) && length(x) > 32L)
      stop("deduplicated one histogram bin per ordered panel")
    base::unique(x, ...)
  }), parent = environment(method))
  layout <- built$layout
  actual <- method(facet, data, layout$layout, layout$panel_scales_x, layout$panel_scales_y,
                   layout$facet_params)
  expect_identical(actual, expected)
})

test_that("Formatted patchwork children retain the original layout and annotations", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  pw <- patchwork::wrap_plots(p, p, ncol = 1L) + patchwork::plot_annotation(title = "Original")
  updated <- list(p + ggplot2::labs(title = "First"), p + ggplot2::labs(title = "Second"))
  f <- .from_plot_list
  environment(f) <- list2env(list("[[" = function(x, i, ...) {
    if (inherits(x, "patchwork")) stop("restored patchwork through individual lookups")
    base::`[[`(x, i, ...)
  }), parent = environment(f))
  got <- f(updated, TRUE, FALSE, pw_orig = pw)
  expect_identical(got, .from_plot_list(updated, TRUE, FALSE, pw_orig = pw))
  expect_identical(got$patches$annotation$title, "Original")
  expect_identical(got$patches$layout$ncol, 1L)
})

test_that("Wide patchwork leaf edits retain cell classes and order", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  pw <- patchwork::wrap_plots(c(rep(list(p), 16L), list(patchwork::guide_area(), p)), ncol = 4L)
  edit <- function(p) p + ggplot2::labs(title = "Updated")
  f <- .map_plot_leaves
  environment(f) <- list2env(list("[[" = function(x, i, ...) {
    if (inherits(x, "patchwork")) stop("read wide patchwork leaves one at a time")
    base::`[[`(x, i, ...)
  }), parent = environment(f))
  got <- f(pw, edit)
  expect_identical(got, .map_plot_leaves(pw, edit))
  expect_s3_class(got[[17L]], "guide_area")
  expect_identical(got[[18L]]$labels$title, "Updated")
})

test_that("Collect strip leaves in read-only mode before applying labels", {
  skip_if_not_installed("patchwork")
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  f <- fmt_strip
  real <- .map_plot_leaves
  environment(f) <- list2env(list(.map_plot_leaves = function(plot, fun, wrapped, read_only = FALSE) {
    if (!missing(wrapped) && !read_only) stop("used mutable traversal while collecting strips")
    if (missing(wrapped)) real(plot, fun, read_only = read_only) else
      real(plot, fun, wrapped, read_only = read_only)
  }), parent = environment(f))
  actual <- f((p | p) / p, label = c("A", "B", "C"))
  expected <- fmt_strip((p | p) / p, label = c("A", "B", "C"))
  a <- patchwork::patchworkGrob(actual)
  b <- patchwork::patchworkGrob(expected)
  expect_identical(a$layout, b$layout)
  expect_error(f(p + patchwork::wrap_elements(grid::rectGrob()), "x"), "wrapped|wrap_elements")
})

test_that("Shared strip themes reuse the inherited border resolution", {
  skip_if_not_installed("ggh4x")
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  p <- p + ggplot2::theme(strip.background = ggplot2::element_blank())
  native <- ggplot2::calc_element
  calls <- 0L
  local_mocked_bindings(calc_element = function(element, theme, ...) {
    if (identical(element, "strip.background")) calls <<- calls + 1L
    native(element, theme, ...)
  }, .package = "ggplot2")
  out <- fmt_strip(list(p, p, p), c("a", "b", "c"), label_fill = "red")
  expect_identical(calls, 1L)
  for (plot in out)
    expect_identical(plot$facet$strip$given_elements$background_x[[1L]]$colour, "transparent")
})

test_that("New facet strip fills retain explicit directional border colours", {
  d <- data.frame(x = 1:4, y = 1:4, a = rep(c("a", "b"), each = 2L), b = rep(c("c", "d"), 2L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_grid(a ~ b) + ggplot2::theme(
      strip.background = ggplot2::element_blank(),
      strip.background.x = ggplot2::element_rect(colour = "red", fill = "yellow", inherit.blank = FALSE),
      strip.background.y = ggplot2::element_rect(colour = "blue", fill = "orange", inherit.blank = FALSE)
    )
  out <- fmt_strip(p, label = "Name", label_fill = "green")
  th <- ggplot2::theme_get() + out$theme
  x <- ggplot2::calc_element("strip.background.x", th)
  y <- ggplot2::calc_element("strip.background.y", th)
  expect_identical(c(x$colour, y$colour), c("red", "blue"))
  expect_identical(c(x$fill, y$fill), rep("green", 2L))
  themed <- p + ggh4x::facet_grid2(a ~ b, strip = ggh4x::strip_themed(
    background_x = list(ggplot2::element_rect(fill = "yellow", colour = "green4")),
    background_y = list(ggplot2::element_rect(fill = "orange", colour = "purple"))
  ))
  themed <- fmt_strip(themed, label_fill = "green")
  elements <- themed$facet$strip$given_elements
  expect_identical(c(elements$background_x[[1]]$colour, elements$background_y[[1]]$colour),
                   c("green4", "purple"))
  expect_s3_class(ggplot2::ggplotGrob(out), "gtable")
})

test_that("Facet masks combine shared layer schemas only once per run", {
  source <- data.frame(x = 1:3, panel = c("a", "b", "c"))
  extra <- data.frame(x = 1:3, layer_only = 1:3)
  later <- data.frame(x = 1:3, later_only = 1:3)
  p <- ggplot2::ggplot(source, ggplot2::aes(x, x)) +
    ggplot2::geom_point(data = source) + ggplot2::geom_point(data = extra) +
    ggplot2::geom_point(data = extra) + ggplot2::geom_point(data = later)
  get_columns <- .facet_possible_columns
  environment(get_columns) <- list2env(list(unlist = function(x, ...) {
    if (sum(lengths(x)) > 4L) stop("flattened duplicate facet layer schemas")
    base::unlist(x, ...)
  }), parent = environment(get_columns))
  expect_identical(get_columns(p, ggplot2::vars(factor(panel))),
                   c("x", "panel", "layer_only", "later_only"))
  expect_null(get_columns(p, ggplot2::vars(panel)))
})

test_that("Functional layer data defers expansion scale selection", {
  d <- data.frame(x = c(1, 2), y = c(3, 4), g = c("a", "b"))
  calls <- 0L
  change <- function(data) {
    calls <<- calls + 1L
    transform(data, x = g)
  }
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) +
    ggplot2::geom_point(data = change) +
    ggplot2::geom_point()
  expect_null(.detect_scale_type(p, "x", defer = TRUE))
  expect_identical(calls, 0L)
  expect_identical(.detect_scale_type(p, "x"), "scale_x_continuous")
  expect_identical(calls, 0L)
})

test_that("Facet data keys are located after reordered arguments", {
  column <- "gear"
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) +
    ggplot2::facet_wrap(ggplot2::vars(a = get(inherits = FALSE, x = column),
                                    b = get0(inherits = FALSE, "cyl"),
                                    c = exists(inherits = FALSE, x = "am"),
                                    d = mget(envir = parent.frame(), x = "vs")))
  expect_setequal(.plot_facet_columns(p), c("a", "b", "c", "d", "gear", "cyl", "am", "vs"))
})

test_that("Local position direction survives unavailable derivatives", {
  make_transform <- function(derivative) {
    list(name = "local", domain = c(-1, 1),
         transform = function(x) -x * (1 - x ^ 2), d_transform = derivative)
  }
  expect_true(.position_scale_decreasing(make_transform(function(x) NA_real_), c(0, 0.1)))
  expect_true(.position_scale_decreasing(make_transform(function(x) stop("undefined slope")), c(0, 0.1)))
  expect_false(.position_scale_decreasing(make_transform(function(x) 1), c(0, 0.1)))
})

test_that("Facet masks skip name comparison when no candidates exist", {
  d <- data.frame(x = 1L, y = 2L)
  fn <- .facet_layer_mask
  environment(fn) <- list2env(list(setdiff = function(x, y) {
    if (!length(x)) stop("compared layer names with no facet candidates")
    base::setdiff(x, y)
  }), parent = environment(fn))
  expect_identical(fn(d, NULL), d)
  expect_identical(fn(d, character()), d)
  expect_identical(fn(d, "x"), d)
  expect_error(rlang::eval_tidy(quote(absent), fn(d, "absent")),
               class = "utilsr_missing_facet_column")
})

test_that("Identical facet and layer names need no missing-column mask", {
  data <- data.frame(facet = c("x", "y"), y = c(4, 5))
  mask <- .facet_layer_mask
  environment(mask) <- list2env(list(setdiff = function(...) stop("compared already identical facet names")),
                                parent = environment(mask))
  expect_identical(mask(data, c("facet", "y")), data)
  expect_true(is.environment(.facet_layer_mask(data, c("facet", "x", "y"))))
})

test_that("Computed facet discovery reads each static layer payload once", {
  layer <- new.env(parent = emptyenv())
  actual <- 0L
  layer_data <- data.frame(y = 2)
  makeActiveBinding("data", function() {
    actual <<- actual + 1L
    layer_data
  }, layer)
  p <- list(data = data.frame(x = 1), layers = list(layer, list(data = function(x) x)))
  names <- .facet_possible_columns(p, list(rlang::quo(floor(x))))
  expect_identical(names, c("x", "y"))
  expect_identical(actual, 1L)
})

test_that("Direct scale inference reuses source column names", {
  d <- data.frame(x = c(1, 2), y = c(3, 4))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  reads <- 0L
  detect <- .detect_scale_type
  environment(detect) <- list2env(list(names = function(x) {
    if (is.data.frame(x)) reads <<- reads + 1L
    base::names(x)
  }), parent = environment(detect))
  expect_identical(detect(p, "x", defer = TRUE), "scale_x_continuous")
  expect_identical(reads, 1L)
})

test_that("Position alias detection only checks active mappings", {
  data <- data.frame(x = factor(c("a", "b")), y = c(1, 2))
  base <- ggplot2::ggplot(data, ggplot2::aes(x, y, xmin = x))
  mapped <- base + ggplot2::geom_point()
  ignored <- base + ggplot2::geom_point(ggplot2::aes(x, y), inherit.aes = FALSE)
  mapped$plot_env <- ignored$plot_env <- emptyenv()
  detect <- .detect_scale_type
  environment(detect) <- list2env(list(setdiff = function(...) stop("built a vector of unrelated mappings")),
                                   parent = environment(detect))
  expect_null(detect(mapped, "x", defer = TRUE))
  expect_identical(detect(ignored, "x", defer = TRUE), "scale_x_discrete")
  mapped$layers[[1L]]$aes_params$xmin <- "a"
  expect_identical(detect(mapped, "x", defer = TRUE), "scale_x_discrete")
})

test_that("Scale discovery reuses a layer data read", {
  layer <- new.env(parent = emptyenv())
  reads <- 0L
  d <- data.frame(x = c(1, 2))
  makeActiveBinding("data", function() {
    reads <<- reads + 1L
    d
  }, layer)
  p <- list(mapping = ggplot2::aes(x), data = d, layers = list(layer),
            scales = list(get_scales = function(axis) NULL))
  layer$inherit.aes <- TRUE
  expect_identical(.detect_scale_type(p, "x"), "scale_x_continuous")
  expect_identical(reads, 1L)
})

test_that("Small native patchworks read their leaves together", {
  skip_if(is.null(utils::getS3method("as.list", "patchwork", optional = TRUE)))
  p <- ggplot2::ggplot(data.frame(x = 1:4), ggplot2::aes(x, x)) + ggplot2::geom_point()
  pw <- (p + ggplot2::labs(title = "first")) + (p + ggplot2::labs(title = "second"))
  f <- .map_plot_leaves
  reads <- 0L
  get_children <- .patchwork_children
  environment(f) <- list2env(list(.patchwork_children = function(plot) {
    reads <<- reads + 1L
    get_children(plot)
  }), parent = environment(f))
  change <- function(plot) plot + ggplot2::labs(caption = "all panels")
  result <- f(pw, change)
  expected <- .map_plot_leaves(pw, change)
  label_list <- function(plot) lapply(as.list(plot), function(p) p[["labels"]])
  expect_identical(label_list(result), label_list(expected))
  expect_identical(reads, 1L)
  expect_null(pw[[1L]][["labels"]][["caption"]])
})

test_that("A no-op traversal reuses a plain named plot list", {
  a <- ggplot2::ggplot(data.frame(x = 1:4), ggplot2::aes(x, x))
  b <- a + ggplot2::geom_point()
  plots <- list(keep = a, drop = b)
  expect_true(rlang::is_reference(.map_plot_leaves(plots, identity), plots))
  out <- .map_plot_leaves(plots, function(x) if (length(x[["layers"]])) NULL else x)
  expect_identical(out, list(keep = a, drop = NULL))
  expect_identical(plots[["drop"]], b)
})

test_that("Flat all-plot patchworks keep the extracted child list", {
  p <- ggplot2::ggplot(data.frame(x = 1:5), ggplot2::aes(x, x)) + ggplot2::geom_point()
  pw <- p + (p + ggplot2::labs(title = "second"))
  expected <- .to_plot_list(pw)
  raw <- .patchwork_children(pw)
  f <- .to_plot_list
  environment(f) <- list2env(list(.patchwork_children = function(plot) raw), parent = environment(f))
  out <- f(pw)
  expect_identical(out, expected)
  expect_true(rlang::is_reference(out[["plots"]], raw))
})

test_that("Independent layer names with the same facet schema reuse the column union", {
  d <- data.frame(x = 1:4, p = rep(c("a", "b"), 2L))
  extra <- data.frame(x = 1:4, extra = 1:4)
  duplicate <- stats::setNames(data.frame(x = 2:5, z = 2:5), paste0(c("x", "extra")))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, x)) +
    ggplot2::geom_point(data = extra) + ggplot2::geom_point(data = duplicate)
  f <- .facet_possible_columns
  environment(f) <- list2env(list(unlist = function(x, ...) {
    if (identical(substitute(x), quote(layer_names)) && sum(lengths(x)) > 2L) stop("performed redundant work")
    base::unlist(x, ...)
  }), parent = environment(f))
  expect_identical(f(p, ggplot2::vars(factor(p))), c("x", "p", "extra"))
})

test_that("Flat plot restoration keeps names already present on the list", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x))
  incoming <- list(a = p, b = p)
  f <- .from_plot_list
  original <- stats::setNames
  local_mocked_bindings(setNames = function(object, nm) {
    if (identical(object, incoming) && identical(nm, names(incoming))) stop("performed redundant work")
    original(object, nm)
  }, .package = "stats")
  expect_identical(f(incoming, FALSE, FALSE, pw_orig = incoming, recurse = TRUE), incoming)
})

test_that("Shared facet schemas reuse already distinct source names", {
  f <- .facet_possible_columns
  environment(f) <- list2env(list("unique" = function(x, ...) {
    if (length(x) == 145L) stop("performed redundant work")
    base::"unique"(x, ...)
  }), parent = environment(f))
  data <- vctrs::new_data_frame(setNames(rep(list(1:5), 145L), paste0("k", 1:145)))
  p <- ggplot2::ggplot(data, ggplot2::aes(k1, k2)) + ggplot2::geom_point(data = data)
  vars <- ggplot2::vars(as.character(k3))
  expect_identical(f(p, vars), names(data))
})

test_that("Ordinary named facet variables retain their declaration order", {
  f <- .plot_facet_columns
  environment(f) <- list2env(list("unlist" = function(x, ...) {
    if (identical(substitute(x)[[1L]], quote(lapply))) stop("performed redundant work")
    base::"unlist"(x, ...)
  }), parent = environment(f))
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) +
    ggplot2::facet_grid(ggplot2::vars(gear), ggplot2::vars(cyl))
  expect_identical(f(p), c("gear", "cyl"))
  alias <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) +
    ggplot2::facet_wrap(ggplot2::vars(transmission = am))
  expect_identical(.plot_facet_columns(alias), c("transmission", "am"))
})
