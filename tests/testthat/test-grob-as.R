grob_as_test_labels <- function(grob) {
  labels <- if (inherits(grob, "text")) as.character(grob$label) else character()
  children <- if (inherits(grob, "gtable")) grob$grobs else grob$children
  c(labels, unlist(lapply(children, grob_as_test_labels), use.names = FALSE))
}

test_that("grob_as() retains nested patchwork plots, annotations and guides", {
  withr::local_pdf(NULL, width = 7, height = 7)
  data <- data.frame(x = 1:6, y = c(2, 4, 1, 6, 3, 5),
                     group = rep(c("A", "B"), each = 3))
  plot <- ggplot2::ggplot(data, ggplot2::aes(x, y, colour = group)) +
    ggplot2::geom_point() + ggplot2::theme_gray()
  first <- plot + ggplot2::labs(title = "First panel")
  second <- plot + ggplot2::labs(title = "Second panel")
  third <- plot + ggplot2::labs(title = "Third panel")
  combined <- ((first | second) / third) +
    patchwork::plot_layout(heights = c(1, 2), guides = "collect") +
    patchwork::plot_annotation(title = "Whole composition", tag_levels = "A")
  native <- patchwork::patchworkGrob(combined)

  result <- grob_as(combined)

  expect_s3_class(result, "gtable")
  expect_equal(result$layout, native$layout)
  expect_equal(grid::convertWidth(result$widths, "mm", valueOnly = TRUE),
               grid::convertWidth(native$widths, "mm", valueOnly = TRUE))
  expect_equal(grid::convertHeight(result$heights, "mm", valueOnly = TRUE),
               grid::convertHeight(native$heights, "mm", valueOnly = TRUE))
  labels <- grob_as_test_labels(result)
  for (label in c("First panel", "Second panel", "Third panel",
                  "Whole composition", "group")) {
    expect_equal(sum(labels == label), 1L)
  }
  expect_equal(labels, grob_as_test_labels(native))
  expect_no_error(grid::grid.draw(result))
})

test_that("grob_as() keeps composite plots through its downstream wrappers", {
  withr::local_pdf(NULL)
  data <- data.frame(x = 1:3, y = c(2, 1, 3))
  plot <- ggplot2::ggplot(data, ggplot2::aes(x, y)) + ggplot2::geom_point()
  combined <- (plot + ggplot2::labs(title = "Left panel")) |
    (plot + ggplot2::labs(title = "Right panel"))

  wrapped <- ggplot2::ggplotGrob(grob_to_gg(combined))
  inserted <- grob_insert(combined, grid::textGrob("Inset label"))

  for (result in list(wrapped, inserted)) {
    labels <- grob_as_test_labels(result)
    expect_equal(sum(labels == "Left panel"), 1L)
    expect_equal(sum(labels == "Right panel"), 1L)
    expect_no_error(grid::grid.draw(result))
  }
  expect_equal(sum(grob_as_test_labels(inserted) == "Inset label"), 1L)
})

test_that("grob_as() preserves the other supported input conversions", {
  withr::local_pdf(NULL)
  data <- data.frame(x = 1:3, y = c(2, 1, 3))
  plot <- ggplot2::ggplot(data, ggplot2::aes(x, y)) + ggplot2::geom_point()
  table <- ggplot2::ggplotGrob(plot)
  grob <- grid::textGrob("Single grob")
  grobs <- grid::gList(grob, grid::textGrob("Second grob"))

  expect_s3_class(grob_as(plot), "gtable")
  expect_identical(grob_as(table), table)
  expect_identical(grob_as(grob), grob)
  expect_equal(grob_as_test_labels(grob_as(grobs)),
               c("Single grob", "Second grob"))
  expect_warning(result <- grob_as(42), "Cannot convert object")
  expect_null(result)
})

test_that("grob_as() does not leave devices or files when converting headlessly", {
  directory <- withr::local_tempdir()
  script <- file.path(directory, "headless.R")
  child_code <- c(
    paste0(".libPaths(", paste(capture.output(dput(.libPaths())), collapse = "\n"), ")"),
    paste0("grob_as <- ", paste(deparse(grob_as), collapse = "\n")),
    "options(device = 'pdf')",
    paste0("setwd(", encodeString(directory, quote = '"'), ")"),
    "data <- data.frame(x = 1:3, y = c(2, 1, 3))",
    "plot <- ggplot2::ggplot(data, ggplot2::aes(x, y)) + ggplot2::geom_point()",
    "objects <- list(plot = plot, patchwork = patchwork::wrap_plots(plot, plot),",
    "  grob = grid::textGrob('Raw grob'), gList = grid::gList(),",
    "  failure = ggplot2::ggplot(data, ggplot2::aes(unknown, y)) + ggplot2::geom_point())",
    "state <- list()",
    "for (name in names(objects)) {",
    "  before <- unname(grDevices::dev.cur())",
    "  result <- tryCatch(grob_as(objects[[name]]), error = identity)",
    "  state[[name]] <- list(before = before, after = unname(grDevices::dev.cur()),",
    "    error = inherits(result, 'error'), grob = grid::is.grob(result))",
    "  if (grDevices::dev.cur() > 1L) grDevices::dev.off()",
    "}",
    "saveRDS(list(state = state, files = list.files(pattern = '^Rplots')), 'state.rds')"
  )
  writeLines(child_code, script)
  rscript <- file.path(R.home("bin"),
                       if (.Platform$OS.type == "windows") "Rscript.exe" else "Rscript")
  stdout <- file.path(directory, "stdout.log")
  stderr <- file.path(directory, "stderr.log")
  status <- system2(rscript, c("--vanilla", shQuote(script)),
                    stdout = stdout, stderr = stderr)
  expect_equal(status, 0L, info = paste(readLines(stderr, warn = FALSE), collapse = "\n"))
  result <- readRDS(file.path(directory, "state.rds"))

  expect_length(result$files, 0L)
  for (name in names(result$state)) {
    state <- result$state[[name]]
    expect_equal(state$before, 1L)
    expect_equal(state$after, 1L)
    expect_identical(state$error, name == "failure")
    expect_identical(state$grob, name != "failure")
  }
})

test_that("grob_as() reuses an already open graphics device", {
  withr::local_pdf(NULL, width = 5, height = 4)
  device <- grDevices::dev.cur()
  data <- data.frame(x = 1:3, y = c(2, 1, 3))
  plot <- ggplot2::ggplot(data, ggplot2::aes(x, y)) + ggplot2::geom_point()

  result <- grob_as(plot)

  expect_identical(grDevices::dev.cur(), device)
  expect_equal(grDevices::dev.size("in"), c(5, 4))
  expect_no_error(grid::grid.draw(result))
})

test_that("grob_as() retains standalone patchwork wrappers", {
  withr::local_pdf(NULL)
  data <- data.frame(x = 1:3, y = c(2, 1, 3))
  plot <- ggplot2::ggplot(data, ggplot2::aes(x, y)) + ggplot2::geom_point()
  table <- ggplot2::ggplotGrob(plot + ggplot2::labs(title = "Table payload"))
  plots <- list(
    full = patchwork::wrap_elements(full = grid::textGrob("Full payload")),
    panel = patchwork::wrap_elements(panel = grid::textGrob("Panel payload")),
    table = patchwork::wrap_ggplot_grob(table)
  )
  payloads <- c(full = "Full payload", panel = "Panel payload", table = "Table payload")

  for (name in names(plots)) {
    native <- patchwork::patchworkGrob(patchwork::wrap_plots(plots[[name]]))
    result <- grob_as(plots[[name]])

    expect_equal(sum(grob_as_test_labels(result) == payloads[[name]]), 1L)
    expect_equal(grob_as_test_labels(result), grob_as_test_labels(native))
    expect_equal(result$layout, native$layout)
    expect_no_error(grid::grid.draw(result))

    side <- grob_add(plot, plots[[name]], position = "top", space = grid::unit(5, "mm"))
    expect_equal(sum(grob_as_test_labels(side) == payloads[[name]]), 1L)
  }
})

test_that("grob-to-ggplot conversion does not retain unused analysis payloads", {
  withr::local_pdf(NULL)
  make_plot <- function(n) {
    unused <- raw(n)
    plot <- ggplot2::ggplot(data.frame(x = 1:3, y = 1:3), ggplot2::aes(x, y)) +
      ggplot2::geom_point()
    UtilsR::grob_to_gg(plot)
  }
  environment(make_plot) <- globalenv()
  small <- make_plot(0L)
  large <- make_plot(50000L)
  sizes <- vapply(list(small, large), function(plot) {
    file <- withr::local_tempfile(fileext = ".rds")
    saveRDS(plot, file, compress = FALSE)
    file.size(file)
  }, numeric(1))
  expect_lte(sizes[[2L]], sizes[[1L]] + 2048)

  wrapped <- grob_to_gg(grid::textGrob("Wrapped payload"))
  table <- ggplot2::ggplotGrob(wrapped)
  expect_equal(sum(grob_as_test_labels(table) == "Wrapped payload"), 1L)
  expect_no_error(grid::grid.draw(table))
})

test_that("An unavailable patchwork backend leaves the graphics device unopened", {
  p <- structure(list(), class = "patchwork")
  f <- grob_as
  environment(f) <- list2env(list(requireNamespace = function(package, ...) {
    if (package == "patchwork") FALSE else base::requireNamespace(package, ...)
  }), parent = environment(f))
  local_mocked_bindings(dev.cur = function() 1L, pdf = function(...) {
    stop("opened a graphics device for an unavailable patchwork backend")
  }, .package = "grDevices")
  expect_warning(value <- f(p), "needed to convert patchwork")
  expect_null(value)
})

test_that("Finite-unit validation checks each nested stored operand directly", {
  u <- grid::unit.pmax(grid::unit(1, "cm"), grid::unit(2, "npc") + grid::unit(3, "mm"))
  invalid <- grid::unit.pmin(grid::unit(1, "mm"), grid::unit(2, "cm") + grid::unit(Inf, "npc"))
  f <- .grob_finite_unit
  environment(f) <- list2env(list("[" = function(x, ...) {
    if (identical(substitute(x), quote(operands))) stop("sliced a stored compound unit operand")
    base::"["(x, ...)
  }), parent = environment(f))
  expect_true(f(u))
  expect_false(f(invalid))
})
