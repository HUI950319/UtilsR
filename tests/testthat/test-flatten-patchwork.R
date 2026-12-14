flatten_test_plot <- function(title, colour = FALSE) {
  mapping <- if (colour) ggplot2::aes(x, y, colour = factor(x)) else ggplot2::aes(x, y)
  ggplot2::ggplot(data.frame(x = 1:3, y = c(2, 1, 3)),
                   mapping) + ggplot2::geom_point() +
    ggplot2::labs(title = title, x = "Shared X", y = "Shared Y")
}

flatten_test_titles <- function(plot) {
  vapply(seq_along(plot), function(i) plot[[i]]$labels$title, character(1))
}

flatten_test_labels <- function(grob) {
  labels <- if (inherits(grob, "text")) as.character(grob$label) else character()
  children <- if (inherits(grob, "gtable")) grob$grobs else grob$children
  c(labels, unlist(lapply(children, flatten_test_labels), use.names = FALSE))
}

test_that("fmt_flatten() is flatten_patchwork() under its fmt_* name", {
  expect_identical(flatten_patchwork, fmt_flatten)
  p1 <- flatten_test_plot("First")
  p2 <- flatten_test_plot("Second")
  expect_equal(flatten_test_titles(fmt_flatten((p1 | p2) / p1)),
               c("First", "Second", "First"))
})

test_that("errors name the called function and the unsupported object", {
  p <- flatten_test_plot("Data")
  error <- tryCatch(fmt_flatten(list(p, list(p, data.frame(x = 1)))), error = identity)
  expect_identical(conditionCall(error)[[1]], quote(fmt_flatten))
  expect_match(conditionMessage(error), "data.frame")
  expect_error(fmt_flatten(list(p, 42)), "numeric")
  inset <- patchwork::inset_element(p, .5, .5, 1, 1)
  error <- tryCatch(flatten_patchwork(list(list(inset), p)), error = identity)
  expect_identical(conditionCall(error)[[1]], quote(flatten_patchwork))
})

test_that("explicit axes replace the inherited axis_titles", {
  p <- flatten_test_plot("Data")
  input <- (p | p) / (p | p) + patchwork::plot_layout(axes = "collect")
  output <- flatten_patchwork(input, axes = "keep", ncol = 2)
  expect_identical(output$patches$layout$axis_titles, "keep")
  labels <- flatten_test_labels(patchwork::patchworkGrob(output))
  expect_equal(sum(labels == "Shared Y"), 4L)
  both <- flatten_patchwork(input, axes = "keep", axis_titles = "collect", ncol = 2)
  expect_identical(both$patches$layout$axis_titles, "collect")
  expect_identical(flatten_patchwork(input, ncol = 2)$patches$layout$axis_titles, "collect")
})

test_that("flattening accepts lists and preserves named design assignments", {
  p1 <- flatten_test_plot("First")
  p2 <- flatten_test_plot("Second")
  input <- list(B = p2, A = p1)
  output <- flatten_patchwork(input, design = "AB")
  expect_s3_class(output, "patchwork")
  expect_equal(flatten_test_titles(output), c("First", "Second"))
  expect_identical(input, list(B = p2, A = p1))

  nested <- list(p1 | p2, list(p1))
  expect_equal(flatten_test_titles(flatten_patchwork(nested)),
                 c("First", "Second", "First"))
  expect_equal(flatten_test_titles(flatten_patchwork(p1)), "First")
  expect_error(flatten_patchwork(list(p1, 42)), "ggplot|grob")
})

test_that("flattening retains cell names through nested lists and insets", {
  first <- flatten_test_plot("First")
  second <- flatten_test_plot("Second")
  inset <- second + patchwork::inset_element(flatten_test_plot("Inset"), .5, .5, 1, 1)
  for (input in list(list(B = inset, A = first),
                    list(group = list(B = inset, A = first)),
                    list(group = list(B = inset), A = first))) {
    before <- serialize(input, NULL)
    output <- flatten_patchwork(input, design = "AB")
    expect_true(identical(serialize(input, NULL), before))
    expect_length(output, 3L)
    expect_identical(output[[1]]$labels$title, "First")
    selected <- flatten_patchwork(output, select_inds = 2)
    expect_equal(flatten_test_labels(patchwork::patchworkGrob(selected)),
      flatten_test_labels(patchwork::patchworkGrob(inset)))
  }
})

test_that("flattening validates indices without changing integer selection", {
  plots <- lapply(1:4, function(i) flatten_test_plot(paste0("P", i)))
  input <- patchwork::wrap_plots(plots)
  for (indices in list(1.9, NA_integer_, Inf, TRUE, "1", 1 + 1i,
                         matrix(1:2), c(1, 5), -5)) {
    expect_error(flatten_patchwork(input, select_inds = indices), "select_inds")
  }
  for (indices in list(integer(), 0L, -seq_len(4))) {
    expect_error(flatten_patchwork(input, select_inds = indices), "no plots")
  }
  expect_error(flatten_patchwork(input, select_inds = c(1, -2)), "select_inds")
  expect_error(flatten_patchwork(list()), "no plots")
  expect_equal(flatten_test_titles(flatten_patchwork(input, select_inds = c(3, 1, 1))),
                 c("P3", "P1", "P1"))
  expect_equal(flatten_test_titles(flatten_patchwork(input, select_inds = c(0, -2))),
                 c("P1", "P3", "P4"))
})

test_that("named character designs reject ambiguous duplicate cell names", {
  plots <- list(A = flatten_test_plot("First"), B = flatten_test_plot("Second"))
  expect_error(flatten_patchwork(plots, select_inds = c(1, 1, 2), design = "ABC"),
    "unique.*names|unnamed")
  expect_error(flatten_patchwork(list(A = plots[[1]], A = plots[[2]]), design = "AB"),
    "unique.*names|unnamed")
  repeated <- flatten_patchwork(unname(plots), select_inds = c(1, 1, 2), design = "ABC")
  expect_equal(flatten_test_titles(repeated), c("First", "First", "Second"))
  labels <- flatten_test_labels(patchwork::patchworkGrob(repeated))
  expect_equal(sum(labels == "First"), 2L)
  expect_equal(sum(labels == "Second"), 1L)
  expect_equal(flatten_test_titles(flatten_patchwork(plots, select_inds = c(1, 1, 2))),
    c("First", "First", "Second"))
  names(plots) <- c("X", "Y")
  expect_equal(flatten_test_titles(flatten_patchwork(plots, select_inds = c(1, 1, 2),
    design = "ABC")), c("First", "First", "Second"))
})

test_that("layout dots reject unknown, unnamed and duplicate arguments", {
  p <- flatten_test_plot("Data")
  expect_error(flatten_patchwork(p | p, ncols = 2), "ncols")
  expect_error(flatten_patchwork(p | p, guide = "collect"), "guide")
  expect_error(flatten_patchwork(p, p), "plots.*list|list.*plots")
  expect_error(flatten_patchwork(p, 2), "named")
  expect_error(flatten_patchwork(p, ncol = 1, ncol = 2), "unique")
  output <- flatten_patchwork(p | p, ncol = 2L, nrow = 1L, byrow = FALSE,
    widths = c(1, 2), heights = 1, guides = "collect", tag_level = "keep",
    design = NULL, axes = "collect", axis_titles = "collect")
  expect_identical(output$patches$layout$ncol, 2L)
  expect_s3_class(patchwork::patchworkGrob(output), "gtable")
})

test_that("row interleaving rejects invalid counts and handles uneven grids", {
  plots <- lapply(1:5, function(i) flatten_test_plot(paste0("P", i)))
  input <- patchwork::wrap_plots(plots)
  for (rows in list(0, -1, 1.5, NA_integer_, Inf, TRUE, "2", 1 + 1i,
                      matrix(2), integer(), c(2, 3), 6)) {
    expect_error(flatten_patchwork(input, nrow_inds_order = rows), "nrow_inds_order")
  }
  expect_equal(flatten_test_titles(flatten_patchwork(input, nrow_inds_order = 2)),
                 c("P1", "P3", "P5", "P2", "P4"))
  expect_equal(flatten_test_titles(flatten_patchwork(input, select_inds = c(5, 3, 1),
                                                     nrow_inds_order = 2)),
                 c("P5", "P1", "P3"))
  expect_error(flatten_patchwork(input, select_inds = 1, nrow_inds_order = 2),
                 "nrow_inds_order")
})

test_that("flattening keeps nested insets with their main plot", {
  main <- flatten_test_plot("Main")
  overlay <- flatten_test_plot("Inset 1") | flatten_test_plot("Inset 2")
  input <- main + patchwork::inset_element(overlay, .5, .5, 1, 1)
  before <- serialize(input, NULL)
  output <- flatten_patchwork(input)
  expect_length(output, 2L)
  expect_identical(serialize(input, NULL), before)
  expect_equal(flatten_test_labels(patchwork::patchworkGrob(output)),
                 flatten_test_labels(patchwork::patchworkGrob(input)))
  expect_equal(patchwork::patchworkGrob(output)$layout,
                 patchwork::patchworkGrob(input)$layout)
  expect_identical(attr(output[[2]], "inset_settings"),
                     attr(input[[2]], "inset_settings"))

  double <- input + patchwork::inset_element(overlay, 0, 0, .4, .4, on_top = FALSE)
  cells <- flatten_patchwork(list(double, main))
  expect_length(cells, 4L)
  first <- flatten_patchwork(cells, select_inds = 1)
  expect_equal(flatten_test_labels(patchwork::patchworkGrob(first)),
                 flatten_test_labels(patchwork::patchworkGrob(double)))
  expect_equal(patchwork::patchworkGrob(first)$layout,
                 patchwork::patchworkGrob(double)$layout)
  selected <- flatten_patchwork(list(main, double), select_inds = 2)
  expect_equal(flatten_test_labels(patchwork::patchworkGrob(selected)),
                 flatten_test_labels(patchwork::patchworkGrob(double)))
  reordered <- flatten_patchwork(list(double, main), select_inds = c(2, 1))
  second <- flatten_patchwork(reordered, select_inds = 2)
  expect_equal(flatten_test_labels(patchwork::patchworkGrob(second)),
                 flatten_test_labels(patchwork::patchworkGrob(double)))
  expect_error(flatten_patchwork(patchwork::inset_element(overlay, .5, .5, 1, 1)),
                 "inset.*main plot")
})

test_that("flattening keeps an inset attached to its composite host", {
  host <- flatten_test_plot("Host 1") | flatten_test_plot("Host 2")
  overlay <- flatten_test_plot("Inset")
  other <- flatten_test_plot("Other")
  for (align_to in c("panel", "plot", "full")) {
    input <- patchwork::wrap_plots(list(host)) +
      patchwork::inset_element(overlay, .5, .5, 1, 1, align_to = align_to)
    before <- serialize(input, NULL)
    output <- flatten_patchwork(input)
    expect_true(identical(serialize(input, NULL), before))
    expect_length(output, 2L)
    expect_equal(flatten_test_labels(patchwork::patchworkGrob(output)),
      flatten_test_labels(patchwork::patchworkGrob(input)))
    expect_equal(patchwork::patchworkGrob(output)$layout,
      patchwork::patchworkGrob(input)$layout)
    selected <- flatten_patchwork(list(input, other), select_inds = c(2, 1))
    expect_length(selected, 3L)
    host_cell <- flatten_patchwork(selected, select_inds = 2)
    expect_equal(flatten_test_labels(patchwork::patchworkGrob(host_cell)),
      flatten_test_labels(patchwork::patchworkGrob(input)))
    repeated <- flatten_patchwork(output)
    expect_length(repeated, 2L)
    expect_equal(patchwork::patchworkGrob(repeated)$layout,
      patchwork::patchworkGrob(input)$layout)
  }
})

test_that("list inputs bind insets before flattening their hosts", {
  host <- flatten_test_plot("Host 1") | flatten_test_plot("Host 2")
  overlay <- patchwork::inset_element(grid::rectGrob(), .6, .6, .9, .9,
    align_to = "full")
  other <- flatten_test_plot("Other")
  for (input in list(list(host, overlay, other),
                    list(list(host), list(overlay), other),
                    list(list(host, overlay), other))) {
    before <- serialize(input, NULL)
    output <- flatten_patchwork(input, ncol = 2)
    expect_true(identical(serialize(input, NULL), before))
    native <- patchwork::wrap_plots(list(host, overlay, other), ncol = 2)
    expect_length(output, 3L)
    expect_equal(flatten_test_labels(patchwork::patchworkGrob(output)),
      flatten_test_labels(patchwork::patchworkGrob(native)))
    expect_equal(patchwork::patchworkGrob(output)$layout,
      patchwork::patchworkGrob(native)$layout)
    selected <- flatten_patchwork(input, select_inds = 1)
    expect_equal(flatten_test_labels(patchwork::patchworkGrob(selected)),
      flatten_test_labels(patchwork::patchworkGrob(patchwork::wrap_plots(list(host, overlay)))))
    expect_error(flatten_patchwork(input, select_inds = 3), "select_inds")
  }
  input <- list(B = host, overlay, A = other)
  output <- flatten_patchwork(input, design = "AB")
  expect_equal(output[[1]]$labels$title, "Other")
  selected <- flatten_patchwork(output, select_inds = 2)
  expect_equal(flatten_test_labels(patchwork::patchworkGrob(selected)),
    flatten_test_labels(patchwork::patchworkGrob(patchwork::wrap_plots(list(host, overlay)))))
  grob_input <- list(grid::textGrob("Host"), overlay)
  output <- flatten_patchwork(grob_input)
  expect_equal(flatten_test_labels(patchwork::patchworkGrob(output)),
    flatten_test_labels(patchwork::patchworkGrob(patchwork::wrap_plots(grob_input))))
})

test_that("flattening retains top annotations and collection with explicit overrides", {
  p <- flatten_test_plot("Data", colour = TRUE)
  input <- ((p | p) / (p | p)) +
    patchwork::plot_layout(guides = "collect", axis_titles = "collect") +
    patchwork::plot_annotation(title = "Overall title", subtitle = "Overall subtitle",
      caption = "Overall caption", tag_levels = "A", tag_prefix = "Tag ",
      theme = ggplot2::theme(plot.background = ggplot2::element_rect(fill = "pink")))
  before <- serialize(input, NULL)
  output <- flatten_patchwork(input, ncol = 2)
  expect_identical(output$patches$annotation, input$patches$annotation)
  expect_identical(output$patches$layout$guides, "collect")
  expect_identical(output$patches$layout$axis_titles, "collect")
  overridden <- flatten_patchwork(input, ncol = 2, guides = "keep", axis_titles = "keep")
  expect_identical(overridden$patches$layout$guides, "keep")
  expect_identical(overridden$patches$layout$axis_titles, "keep")
  expect_true(identical(serialize(input, NULL), before))
  labels <- flatten_test_labels(patchwork::patchworkGrob(output))
  for (label in c("Overall title", "Overall subtitle", "Overall caption",
                    "Shared X", "Shared Y", paste0("Tag ", LETTERS[1:4]))) {
    expect_equal(sum(labels == label), 1L)
  }
})

test_that("ordinary inset hosts retain shared axis collection", {
  first <- flatten_test_plot("First")
  second <- flatten_test_plot("Second")
  overlay <- patchwork::inset_element(grid::rectGrob(), .6, .6, .9, .9)
  input <- first + overlay + second +
    patchwork::plot_layout(ncol = 2, axes = "collect", axis_titles = "collect")
  before <- serialize(input, NULL)
  output <- flatten_patchwork(input, ncol = 2)
  expect_true(identical(serialize(input, NULL), before))
  labels <- flatten_test_labels(patchwork::patchworkGrob(output))
  expect_equal(sum(labels == "Shared X"), 1L)
  expect_equal(sum(labels == "Shared Y"), 1L)
  expect_equal(patchwork::patchworkGrob(output)$layout,
    patchwork::patchworkGrob(input)$layout)
  reordered <- flatten_patchwork(input, select_inds = c(2, 1), ncol = 2)
  expect_equal(reordered[[1]]$labels$title, "Second")
  expect_equal(reordered[[2]]$labels$title, "First")
  expect_s3_class(reordered[[3]], "inset_patch")
  repeated <- flatten_patchwork(output, ncol = 2)
  expect_equal(patchwork::patchworkGrob(repeated)$layout,
    patchwork::patchworkGrob(output)$layout)
})

test_that("flattening documents collection scope changes and wrapped protection", {
  p <- flatten_test_plot("Data", colour = TRUE)
  input <- ((p | p) + patchwork::plot_layout(guides = "keep")) / p +
    patchwork::plot_layout(guides = "collect")
  label <- "factor(x)"
  expect_equal(sum(flatten_test_labels(patchwork::patchworkGrob(input)) == label), 3L)
  output <- flatten_patchwork(input)
  expect_equal(sum(flatten_test_labels(patchwork::patchworkGrob(output)) == label), 1L)
  kept <- flatten_patchwork(input, guides = "keep")
  expect_equal(sum(flatten_test_labels(patchwork::patchworkGrob(kept)) == label), 3L)
  wrapped <- flatten_patchwork(patchwork::wrap_elements(full = input), guides = "collect")
  expect_length(wrapped, 1L)
  expect_equal(sum(flatten_test_labels(patchwork::patchworkGrob(wrapped)) == label), 3L)
  areas <- ((p | patchwork::guide_area()) + patchwork::plot_layout(guides = "collect")) /
    ((p | patchwork::guide_area()) + patchwork::plot_layout(guides = "collect"))
  collected <- flatten_patchwork(areas, guides = "collect")
  expect_warning(grob <- patchwork::patchworkGrob(collected), "first guide area")
  expect_equal(sum(flatten_test_labels(grob) == label), 1L)
})

test_that("flattening protects free containers and retains ordinary layout cells", {
  p <- flatten_test_plot("Data")
  free_group <- patchwork::free((p | p) / p, side = "l")
  output <- flatten_patchwork(list(free_group, p))
  expect_length(output, 2L)
  preserved <- patchwork::wrap_plots(list(output[[1]]))
  expect_equal(flatten_test_labels(patchwork::patchworkGrob(preserved)),
                 flatten_test_labels(patchwork::patchworkGrob(free_group)))
  expect_equal(patchwork::patchworkGrob(preserved)$layout,
                 patchwork::patchworkGrob(free_group)$layout)
  fixed <- patchwork::wrap_elements(full = grid::textGrob("Wrapped"))
  special <- flatten_patchwork((p | patchwork::plot_spacer()) /
                                (patchwork::guide_area() | fixed), ncol = 2)
  expect_length(special, 4L)
  expect_s3_class(special[[2]], "spacer")
  expect_s3_class(special[[3]], "guide_area")
  expect_s3_class(special[[4]], "wrapped_patch")
  expect_equal(sum(flatten_test_labels(patchwork::patchworkGrob(special)) == "Wrapped"), 1L)
})

test_that("flattening distinguishes free leaves from free containers", {
  plots <- lapply(1:3, function(i) flatten_test_plot(paste0("P", i)))
  for (type in c("panel", "label", "space")) {
    input <- ((plots[[1]] | plots[[2]]) /
      patchwork::free(plots[[3]], type = type, side = "l")) +
      patchwork::plot_layout(guides = "collect") +
      patchwork::plot_annotation(title = "Overall title")
    before <- serialize(input, NULL)
    output <- flatten_patchwork(input, ncol = 3)
    expect_true(identical(serialize(input, NULL), before))
    expect_length(output, 3L)
    expect_equal(flatten_test_titles(output), paste0("P", 1:3))
    expect_s3_class(output[[3]], "free_plot")
    expect_identical(attr(output[[3]], "free_settings"),
      attr(input[[2]], "free_settings"))
    expect_identical(output$patches$annotation, input$patches$annotation)
    expect_identical(output$patches$layout$guides, "collect")
    expect_s3_class(patchwork::patchworkGrob(output), "gtable")
    selected <- flatten_patchwork(input, select_inds = c(3, 1))
    expect_equal(flatten_test_titles(selected), c("P3", "P1"))
    expect_s3_class(patchwork::patchworkGrob(selected), "gtable")
  }
})

test_that("flattening reports unreadable children instead of omitting them", {
  rlang::local_bindings(`[[.flatten_bad_patchwork` = function(x, ...) {
    if (list(...)[[1]] == 2L) stop("Broken child")
    NextMethod()
  }, .env = .GlobalEnv)
  p <- flatten_test_plot("Data")
  input <- p | p | p
  class(input) <- c("flatten_bad_patchwork", class(input))
  expect_error(flatten_patchwork(input), "child 2")
  error <- tryCatch(flatten_patchwork(input), error = identity)
  expect_s3_class(error, "rlang_error")
  expect_match(conditionMessage(error$parent), "Broken child")
})

test_that("flattening keeps plot data and accepts standalone grobs", {
  plots <- lapply(1:4, function(i) flatten_test_plot(paste0("P", i)))
  input <- (plots[[1]] | plots[[2]]) / (plots[[3]] | plots[[4]])
  before <- serialize(input, NULL)
  output <- flatten_patchwork(input, select_inds = c(4, 2, 1), ncol = 3)
  expect_true(identical(serialize(input, NULL), before))
  for (i in seq_len(3)) {
    original <- plots[[c(4, 2, 1)[i]]]
    expect_equal(ggplot2::ggplot_build(output[[i]])$data,
                   ggplot2::ggplot_build(original)$data)
  }
  grob <- grid::textGrob("Standalone")
  output <- flatten_patchwork(grob)
  expect_s3_class(output, "patchwork")
  expect_equal(sum(flatten_test_labels(patchwork::patchworkGrob(output)) == "Standalone"), 1L)
})

test_that("flattening validates layout controls without silent truncation", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  for (arg in c("nrow", "ncol")) for (bad in list(matrix(1), structure(1, class = "encoded_count"), 1.5)) {
    args <- list(plots = list(p, p))
    args[[arg]] <- bad
    expect_error(do.call("fmt_flatten", args), arg)
  }
  expect_error(fmt_flatten(list(p, p), design = c("AB", "BA")), "design")
})

test_that("flattened plot selectors reject encoded numeric indices", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  expect_error(fmt_flatten(list(p, p), select_inds = structure(1, class = "encoded")), "select_inds")
  expect_error(fmt_flatten(list(p, p), nrow_inds_order = structure(1, class = "encoded")), "nrow_inds_order")
  expect_s3_class(fmt_flatten(list(p, p), select_inds = c(2, 1), nrow_inds_order = 1), "patchwork")
})

test_that("flattening large plot lists does not copy accumulated cells", {
  fn <- fmt_flatten
  e <- new.env(parent = environment(fn))
  copied <- 0L
  e$c <- function(...) {
    args <- list(...)
    if (length(args) && is.list(args[[1L]]) && length(args[[1L]]) &&
        identical(names(args[[1L]][[1L]]), c("plot", "insets")))
      copied <<- copied + length(args[[1L]])
    base::c(...)
  }
  environment(fn) <- e
  p <- ggplot2::ggplot(data.frame(x = 1:2), ggplot2::aes(x, x)) + ggplot2::geom_point()
  q <- p + ggplot2::labs(title = "last")
  n <- 160L
  result <- fn(c(rep(list(p), n - 1L), list(q)))
  expect_lt(copied, n)
  expect_length(result, n)
  expect_identical(result[[n]]$labels$title, "last")
})

test_that("flattened cells use one stable row order", {
  plots <- lapply(seq_len(8L), function(i) ggplot2::ggplot() + ggplot2::labs(title = paste0("p", i)))
  fn <- fmt_flatten
  env <- new.env(parent = environment(fn))
  env$seq <- function(...) stop("built row indices one row at a time")
  environment(fn) <- env
  labels <- function(p) vapply(seq_along(p), function(i) p[[i]]$labels$title, "")
  result <- fn(plots, select_inds = c(8, 2, 4, 5, 1, 7, 3), nrow_inds_order = 3L)
  expect_identical(labels(result), paste0("p", c(8, 5, 3, 2, 1, 4, 7)))
  for (n in c(1L, 8L)) expect_identical(labels(fn(plots, nrow_inds_order = n)), paste0("p", seq_len(8L)))
})

test_that("flatten rejects nested plot arrays with ambiguous ordering", {
  p <- ggplot2::ggplot()
  bad <- array(list(p, p), c(1L, 2L))
  for (x in list(bad, list(first = p, nested = list(bad)))) {
    expect_error(fmt_flatten(x), "Plot lists must be one-dimensional", fixed = TRUE)
  }
  expect_length(fmt_flatten(list(first = p, nested = list(p))), 2L)
})

test_that("flattened inset hosts are validated before patchwork assembly", {
  p <- flatten_test_plot("Host")
  inset <- patchwork::inset_element(grid::textGrob("Inset"), 0, 0, .5, .5)
  expect_error(fmt_flatten(list(1, inset)), "Input must contain ggplot, patchwork, or grob objects",
               fixed = TRUE)
  expect_error(fmt_flatten(list(p, list("bad", inset))), "Input must contain ggplot",
               fixed = TRUE)
  output <- fmt_flatten(list(p, inset))
  expect_equal(sum(flatten_test_labels(patchwork::patchworkGrob(output)) == "Inset"), 1L)
})

test_that("flatten validates layout controls before reading plot children", {
  expect_error(fmt_flatten(stop("plot was evaluated"), ncol = 0), "ncol.*positive integer")
  expect_error(fmt_flatten(stop("plot was evaluated"), design = c("A", "B")), "design")
  expect_error(fmt_flatten(stop("plot was evaluated"), bogus = 2), "Unknown layout control")
  expect_error(fmt_flatten(stop("plot was evaluated"), 2), "named layout controls")
})

test_that("flattening ordinary patchwork cells avoids wrapping every cell in a list", {
  p <- ggplot2::ggplot() + ggplot2::ggtitle("first")
  q <- ggplot2::ggplot() + ggplot2::ggtitle("second")
  fn <- fmt_flatten
  environment(fn) <- list2env(list(unlist = function(x, recursive = TRUE, use.names = TRUE) {
    if (!recursive && !use.names && all(lengths(x) == 1L))
      stop("wrapped ordinary patchwork cells in one-element lists")
    base::unlist(x, recursive = recursive, use.names = use.names)
  }), parent = environment(fn))
  result <- fn(list(B = q, A = p), design = "AB")
  expect_identical(vapply(seq_along(result), function(i) result[[i]]$labels$title, character(1)),
                   c("first", "second"))
})

test_that("flat unnamed plot lists skip redundant wrappers", {
  d <- data.frame(x = 1:4, y = 4:1)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  plots <- list(p, p + ggplot2::labs(title = "Second"), p + ggplot2::labs(title = "Third"))
  f <- fmt_flatten
  environment(f) <- list2env(list(lapply = function(X, FUN, ...) {
    if (identical(substitute(X), quote(seq_along(plot_obj))) && identical(X, seq_along(plots)))
      stop("unwrapped every member of a flat unnamed plot list")
    base::lapply(X, FUN, ...)
  }), parent = environment(f))
  actual <- f(plots, nrow = 1)
  expect_identical(lapply(seq_along(actual), function(i) ggplot2::layer_data(actual[[i]])),
                   rep(list(ggplot2::layer_data(p)), 3L))
  expect_identical(actual[[2L]]$labels$title, "Second")
})

test_that("flattened layout indices validate from extrema", {
  f <- fmt_flatten
  environment(f) <- list2env(list(abs = function(x) {
    if (identical(substitute(x), quote(select_inds))) stop("computed absolute values for all layout indices")
    base::abs(x)
  }), parent = environment(f))
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg, cyl)) + ggplot2::geom_point()
  plots <- list(p + ggplot2::ggtitle("first"), p + ggplot2::ggtitle("second"))
  expect_identical(f(plots, select_inds = 2L)[[1L]]$labels$title, "second")
  expect_error(f(plots, select_inds = c(1L, -2L)), "without mixing")
  expect_error(f(plots, select_inds = 4L), "within the plot range")
})

test_that("flat named plots keep their design cells without rebuilding the list", {
  a <- ggplot2::ggplot() + ggplot2::labs(title = "First")
  z <- ggplot2::ggplot() + ggplot2::labs(title = "Last")
  flatten <- fmt_flatten
  environment(flatten) <- list2env(list(unlist = function(x, recursive = TRUE, ...) {
    if (!recursive && length(x) == 2L &&
        identical(x[[1L]], list(C = z)) && identical(x[[2L]], list(A = a)))
      stop("reconstructed each member of a flat named list")
    base::unlist(x, recursive = recursive, ...)
  }), parent = environment(flatten))
  result <- flatten(list(C = z, A = a), design = "ABC")
  expect_identical(result[[1L]]$labels$title, "First")
  expect_s3_class(result[[2L]], "spacer")
  expect_identical(result[[3L]]$labels$title, "Last")
})

test_that("Interleave uneven plot rows without sorting row keys", {
  plots <- lapply(seq_len(8L), function(id) {
    ggplot2::ggplot() + ggplot2::labs(title = as.character(id))
  })
  flatten <- fmt_flatten
  environment(flatten) <- list2env(list(order = function(...) {
    stop("sorted row positions to interleave plots")
  }), parent = environment(flatten))
  result <- flatten(plots, nrow_inds_order = 3L)
  observed <- vapply(seq_along(plots), function(i) result[[i]]$labels$title, character(1))
  expect_identical(observed, as.character(c(1, 4, 7, 2, 5, 8, 3, 6)))
})

test_that("Stacking ordinary named and unnamed plot lists does not revisit leaf objects", {
  p <- ggplot2::ggplot(data.frame(x = 1:2), ggplot2::aes(x, x)) + ggplot2::geom_point()
  inputs <- rep(list(p), 16L)
  f <- fmt_flatten
  environment(f) <- list2env(list(inherits = function(x, what, ...) {
    if (identical(what, "free_plot") && base::inherits(x, "ggplot"))
      stop("recursed into an ordinary leaf plot")
    base::inherits(x, what, ...)
  }), parent = environment(f))
  for (cells in list(inputs, stats::setNames(inputs, LETTERS[1:16]))) {
    got <- f(cells, ncol = 4, select_inds = c(2L, 4L, 13L, 16L))
    want <- fmt_flatten(cells, ncol = 4, select_inds = c(2L, 4L, 13L, 16L))
    expect_identical(got$patches$layout, want$patches$layout)
    expect_identical(lapply(seq_len(length(got)), function(i) got[[i]]$data),
                     lapply(seq_len(length(want)), function(i) want[[i]]$data))
  }
})

test_that("Wide native patchwork flattening preserves the original child order", {
  plots <- lapply(seq_len(20L), function(i) flatten_test_plot(paste0("Plot ", i)))
  pw <- patchwork::wrap_plots(plots, nrow = 2L)
  f <- fmt_flatten
  environment(f) <- list2env(list("[[" = function(x, i, ...) {
    if (identical(substitute(x), quote(plot_obj)) && inherits(x, "patchwork"))
      stop("read every native flattening child individually")
    base::`[[`(x, i, ...)
  }), parent = environment(f))
  labels <- function(p) vapply(seq_along(p), function(i) p[[i]]$labels$title, character(1L))
  expect_identical(labels(f(pw)), labels(fmt_flatten(pw)))
})

test_that("Full identity selection uses the original flattened plot cells", {
  d <- data.frame(x = 1:3, y = 1:3)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  cells <- lapply(letters[1:5], function(a) p + ggplot2::labs(title = a))
  flatten <- fmt_flatten
  environment(flatten) <- list2env(list("[" = function(x, ...) {
    if (identical(substitute(x), quote(all_subplots))) stop("copied all flattened plot cells")
    .Primitive("[")(x, ...)
  }), parent = environment(flatten))
  got <- flatten(cells, select_inds = seq_along(cells), nrow = 1L)
  expect_identical(vapply(seq_along(got), function(i) got[[i]]$labels$title, ""), letters[1:5])
})

test_that("Short ordinary lists flatten without searching each leaf for a free container", {
  d <- data.frame(x = 1:3, y = 1:3)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point()
  cells <- list(B = p + ggplot2::labs(title = "right"),
                A = p + ggplot2::labs(title = "left"))
  f <- fmt_flatten
  environment(f) <- list2env(list(inherits = function(x, what, ...) {
    if (identical(what, "free_plot") && base::inherits(x, "ggplot")) stop("walked the short flat plot leaves")
    base::inherits(x, what, ...)
  }), parent = environment(f))
  out <- f(cells, design = "AB")
  expect_identical(out[[1L]]$labels$title, "left")
  expect_identical(out[[2L]]$labels$title, "right")
})

test_that("Whole numeric plot identity selections avoid reconstructing the cell list", {
  skip_if_not_installed("patchwork")
  p <- ggplot2::ggplot()
  plots <- list(p + ggplot2::labs(title = "one"), p + ggplot2::labs(title = "two"), p)
  f <- fmt_flatten
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(all_subplots)) &&
        identical(substitute(i), quote(select_inds))) stop("copied the full numeric plot index")
    base::`[`(x, i, ...)
  }), parent = environment(f))
  actual <- f(plots, select_inds = c(1, 2, 3))
  expected <- fmt_flatten(plots)
  expect_identical(lapply(as.list(actual), function(p) p$labels$title),
                   lapply(as.list(expected), function(p) p$labels$title))
})

test_that("Valid plot index extrema already rule out missing positions", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  plots <- lapply(letters[1:4], function(x) p + ggplot2::labs(title = x))
  flatten <- fmt_flatten
  environment(flatten) <- list2env(list(anyNA = function(x, ...) {
    if (identical(substitute(x), quote(select_inds))) stop("separately scanned the selected plot indices")
    base::anyNA(x, ...)
  }), parent = environment(flatten))
  result <- flatten(plots, select_inds = c(4L, 2L), ncol = 2L)
  expect_identical(result[[1L]]$labels$title, "d")
  expect_identical(result[[2L]]$labels$title, "b")
  expect_error(flatten(plots, select_inds = c(2L, NA_integer_)), "finite integer")
})

test_that("Flattened native patchworks batch their immediate children", {

  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  plots <- patchwork::wrap_plots(lapply(letters[1:5], function(label) p + ggplot2::ggtitle(label)))
  reads <- 0L
  f <- fmt_flatten
  environment(f) <- list2env(list(.patchwork_children = function(p) {
    reads <<- reads + 1L
    .patchwork_children(p)
  }), parent = environment(f))
  flatten <- function(fn) lapply(.patchwork_children(fn(plots, ncol = 2L, select_inds = c(4, 2, 1))),
                                 function(p) p[["labels"]][["title"]])
  expect_identical(flatten(f), flatten(fmt_flatten))
  expect_identical(reads, 1L)

})

test_that("Nested plot lists reuse their resolved names", {

  p <- ggplot2::ggplot()
  plots <- stats::setNames(rep(list(list(p)), 80L), sprintf("p%02d", seq_len(80L)))
  measured <- 0L
  f <- fmt_flatten
  environment(f) <- list2env(list(names = function(x) {
    if (rlang::is_reference(x, plots)) measured <<- measured + 1L
    base::names(x)
  }), parent = environment(f))
  a <- f(plots, ncol = 4L, select_inds = c(80L, 4L, 7L))
  b <- fmt_flatten(plots, ncol = 4L, select_inds = c(80L, 4L, 7L))
  expect_identical(a$patches[["layout"]], b$patches[["layout"]])
  expect_identical(measured, 1L)

})
