test_that("inset graphics validate before building the main plot", {
  for (bad in list(NULL, 1, "text", list(1)))
    expect_error(grob_insert(stop("plot evaluated"), bad), "inset")
  table <- gtable::gtable(widths = grid::unit(1, "cm"), heights = grid::unit(1, "cm"))
  table <- gtable::gtable_add_grob(table, grid::rectGrob(), t = 1, l = 1, name = "panel")
  expect_s3_class(grob_insert(table, grid::textGrob("Inset")), "gtable")
})

test_that("inset controls fail before evaluating the main plot", {
  calls <- 0L
  plot <- ggplot2::ggplot(data.frame(x = 1:3, y = 1:3), ggplot2::aes(x, y)) +
    ggplot2::geom_point(data = function(data) {
      calls <<- calls + 1L
      data
    })
  for (arg in c("left", "right", "bottom", "top", "on_top", "clip")) {
    bad <- if (arg %in% c("on_top", "clip")) {
      list(NULL, NA, c(TRUE, FALSE), 1)
    } else list(NULL, c(.1, .2), matrix(.1), Inf, grid::unit(c(.1, .2), "npc"))
    for (value in bad) {
      calls <- 0L
      args <- list(plot = plot, inset = grid::rectGrob())
      args[arg] <- list(value)
      error <- tryCatch(do.call(grob_insert, args), error = identity)
      expect_s3_class(error, "error")
      if (inherits(error, "error")) expect_match(conditionMessage(error), arg)
      expect_identical(calls, 0L)
    }
  }
})

test_that("grob_insert() excludes panel annotations when standard panels exist", {
  withr::local_pdf(NULL)
  table <- gtable::gtable(widths = grid::unit(rep(1, 6), "cm"),
                          heights = grid::unit(rep(1, 5), "cm"))
  table <- gtable::gtable_add_grob(table, grid::rectGrob(),
    t = 2, b = 4, l = 2, r = 5, name = "panel")

  for (name in c("annotation-for-panel", "side-panel-note", "main_panel_label",
                 "panel-note", "panel-1-note", "panelist")) {
    annotated <- gtable::gtable_add_grob(table, grid::textGrob("Panel note"),
      t = 1, b = 5, l = 1, r = 6, name = name)
    before <- annotated

    result <- grob_insert(annotated, grid::textGrob("Inset"))
    added <- result$layout[nrow(result$layout), , drop = FALSE]

    expect_equal(unname(unlist(added[c("t", "l", "b", "r")])), c(2, 2, 4, 5))
    expect_identical(annotated, before)
    expect_no_error(grid::grid.draw(result))
  }
})

test_that("grob_insert() retains the custom panel-name fallback", {
  withr::local_pdf(NULL)
  table <- gtable::gtable(widths = grid::unit(rep(1, 7), "cm"),
                          heights = grid::unit(rep(1, 6), "cm"))
  table <- gtable::gtable_add_grob(table, grid::rectGrob(),
    t = 2, b = 3, l = 2, r = 3, name = "central-panel-left")
  table <- gtable::gtable_add_grob(table, grid::rectGrob(),
    t = 4, b = 5, l = 5, r = 6, name = "central-panel-right")
  table <- gtable::gtable_add_grob(table, grid::textGrob("Title"),
    t = 1, l = 1, r = 7, name = "title")

  result <- grob_insert(table, grid::rectGrob())
  added <- result$layout[nrow(result$layout), , drop = FALSE]

  expect_equal(unname(unlist(added[c("t", "l", "b", "r")])), c(2, 2, 5, 6))
  expect_no_error(grid::grid.draw(result))
})

test_that("grob_insert() reports a missing panel without range warnings", {
  table <- gtable::gtable(widths = grid::unit(rep(1, 3), "cm"),
                          heights = grid::unit(rep(1, 2), "cm"))
  annotated <- gtable::gtable_add_grob(table, grid::textGrob("Title"),
    t = 1, l = 1, r = 3, name = "title")

  for (input in list(table, annotated)) {
    expect_no_warning(expect_error(
      grob_insert(input, grid::rectGrob()),
      "Cannot find the panel area in 'plot'.", fixed = TRUE
    ))
  }
})

test_that("grob_insert() spans faceted panels without including annotations", {
  withr::local_pdf(NULL)
  data <- expand.grid(x = 1:3, row = c("Top", "Bottom"),
                       column = c("Left", "Right"))
  data$y <- rep(c(2, 1, 3), 4)
  plot <- ggplot2::ggplot(data, ggplot2::aes(x, y)) + ggplot2::geom_point()
  plots <- list(
    plot + ggplot2::facet_wrap(~row, ncol = 2, scales = "free"),
    plot + ggplot2::facet_grid(row ~ column, switch = "both")
  )

  for (i in seq_along(plots)) {
    table <- ggplot2::ggplotGrob(plots[[i]])
    panels <- table$layout[grepl("^panel", table$layout$name), , drop = FALSE]
    expect_equal(nrow(panels), c(2L, 4L)[i])
    annotated <- gtable::gtable_add_grob(table, grid::textGrob("Panel note"),
      t = 1, b = nrow(table), l = 1, r = ncol(table), name = "panel-1-note")
    before <- annotated

    result <- grob_insert(annotated, grid::rectGrob())
    added <- result$layout[nrow(result$layout), , drop = FALSE]

    expect_equal(unname(unlist(added[c("t", "l", "b", "r")])),
                 c(min(panels$t), min(panels$l), max(panels$b), max(panels$r)))
    expect_equal(dim(result), dim(annotated))
    expect_identical(annotated, before)
    expect_no_error(grid::grid.draw(result))
  }
})

test_that("grob_insert() uses the panel area of patchwork compositions", {
  withr::local_pdf(NULL, width = 7, height = 7)
  data <- expand.grid(x = 1:3, row = c("Top", "Bottom"),
                       column = c("Left", "Right"))
  data$y <- rep(c(2, 1, 3), 4)
  plot <- ggplot2::ggplot(data, ggplot2::aes(x, y)) + ggplot2::geom_point()
  plots <- list(
    patchwork::wrap_plots(plot, plot + ggplot2::coord_fixed()),
    patchwork::wrap_plots(patchwork::wrap_plots(plot, plot),
                          patchwork::wrap_plots(plot, plot), ncol = 1),
    patchwork::wrap_plots(plot + ggplot2::facet_grid(row ~ column), plot)
  )

  for (composition in plots) {
    table <- patchwork::patchworkGrob(composition)
    panel_area <- table$layout[table$layout$name == "panel-area", , drop = FALSE]
    expect_equal(nrow(panel_area), 1L)
    annotated <- gtable::gtable_add_grob(table, grid::textGrob("Panel note"),
      t = 1, b = nrow(table), l = 1, r = ncol(table), name = "panel-note")

    for (input in list(composition, annotated)) {
      result <- grob_insert(input, grid::textGrob("Inset"))
      added <- result$layout[nrow(result$layout), , drop = FALSE]

      expect_equal(added[c("t", "l", "b", "r")],
                   panel_area[c("t", "l", "b", "r")], ignore_attr = TRUE)
      expect_equal(result$respect, table$respect)
      expect_equal(result$widths, table$widths)
      expect_equal(result$heights, table$heights)
      expect_no_error(grid::grid.draw(result))
    }
  }
})

test_that("grob_insert() keeps successive insets aligned to custom panels", {
  withr::local_pdf(NULL)
  table <- gtable::gtable(widths = grid::unit(rep(1, 6), "cm"),
                          heights = grid::unit(rep(1, 5), "cm"))
  table <- gtable::gtable_add_grob(table, grid::rectGrob(),
    t = 2, b = 4, l = 2, r = 5, name = "custom-panel")

  result <- grob_insert(grob_insert(table, grid::rectGrob()),
                         grid::textGrob("Second inset"), left = 0.2, bottom = 0.2)
  insets <- result$layout[result$layout$name %in% c("inset", "inset.1"), , drop = FALSE]

  expect_identical(insets$name, c("inset", "inset.1"))
  expect_equal(nrow(insets), 2L)
  expect_equal(insets$t, c(2, 2))
  expect_equal(insets$l, c(2, 2))
  expect_equal(insets$b, c(4, 4))
  expect_equal(insets$r, c(5, 5))
  expect_no_error(grid::grid.draw(result))
})

test_that("grob_insert() keeps panel, plot and full reference areas distinct", {
  withr::local_pdf(NULL)
  table <- gtable::gtable(widths = grid::unit(rep(1, 6), "cm"),
                          heights = grid::unit(rep(1, 5), "cm"))
  table <- gtable::gtable_add_grob(table, grid::rectGrob(),
    t = 2, b = 4, l = 2, r = 5, name = "background")
  table <- gtable::gtable_add_grob(table, grid::rectGrob(),
    t = 3, l = 3, r = 4, name = "panel")
  table <- gtable::gtable_add_grob(table, grid::textGrob("Panel note"),
    t = 1, b = 5, l = 1, r = 6, name = "annotation-for-panel")
  expected <- list(panel = c(3, 3, 3, 4), plot = c(2, 2, 4, 5),
                    full = c(1, 1, 5, 6))

  for (align_to in names(expected)) {
    result <- grob_insert(table, grid::rectGrob(), align_to = align_to)
    added <- result$layout[nrow(result$layout), , drop = FALSE]

    expect_equal(unname(unlist(added[c("t", "l", "b", "r")])), expected[[align_to]])
    expect_no_error(grid::grid.draw(result))
  }
})

test_that("grob_insert() supports plot and full alignment without panels", {
  withr::local_pdf(NULL)
  table <- gtable::gtable(widths = grid::unit(rep(1, 6), "cm"),
                          heights = grid::unit(rep(1, 5), "cm"))
  table <- gtable::gtable_add_grob(table, grid::textGrob("Title"),
    t = 1, l = 2, r = 5, name = "title")

  for (align_to in c("plot", "full")) {
    result <- grob_insert(table, grid::rectGrob(), align_to = align_to)
    added <- result$layout[nrow(result$layout), , drop = FALSE]

    expect_equal(unname(unlist(added[c("t", "l", "b", "r")])), c(1, 1, 5, 6))
    expect_no_error(grid::grid.draw(result))
  }
})

test_that("grob_insert() preserves inset coordinates and drawing controls", {
  withr::local_pdf(NULL)
  data <- data.frame(x = 1:3, y = c(2, 1, 3))
  plot <- ggplot2::ggplot(data, ggplot2::aes(x, y)) + ggplot2::geom_point()
  inset <- grid::gList(grid::rectGrob(), grid::textGrob("Inset"))
  table <- ggplot2::ggplotGrob(plot)

  for (on_top in c(TRUE, FALSE)) {
    result <- grob_insert(plot, inset, left = 0.2, bottom = 0.3,
                           right = 0.8, top = 0.7, on_top = on_top, clip = on_top)
    added <- result$layout[nrow(result$layout), , drop = FALSE]
    viewport <- result$grobs[[length(result$grobs)]]$vp

    expect_equal(as.numeric(viewport$x), 0.2)
    expect_equal(as.numeric(viewport$y), 0.3)
    expect_equal(as.numeric(viewport$width), 0.6)
    expect_equal(as.numeric(viewport$height), 0.4)
    expect_equal(grid::unitType(viewport$width), "npc")
    expect_identical(added$clip, if (on_top) "on" else "off")
    expect_equal(added$z, if (on_top) max(table$layout$z) + 1L else 0L)
    expect_no_error(grid::grid.draw(result))
  }

  result <- grob_insert(table, grid::rectGrob(),
                         left = grid::unit(2, "mm"), bottom = grid::unit(3, "mm"),
                         right = grid::unit(12, "mm"), top = grid::unit(13, "mm"))
  viewport <- result$grobs[[length(result$grobs)]]$vp
  expect_equal(grid::convertWidth(viewport$width, "mm", valueOnly = TRUE), 10)
  expect_equal(grid::convertHeight(viewport$height, "mm", valueOnly = TRUE), 10)
  expect_no_error(grid::grid.draw(result))
})

test_that("inset clipping limits pixels to the requested rectangle", {
  skip_if_not_installed("ragg")
  table <- gtable::gtable(widths = grid::unit(1, "npc"), heights = grid::unit(1, "npc"))
  table <- gtable::gtable_add_grob(table, grid::rectGrob(gp = grid::gpar(fill = "white", col = NA)), t = 1, l = 1, name = "panel")
  inset <- grid::rectGrob(width = grid::unit(3, "npc"), height = grid::unit(3, "npc"), gp = grid::gpar(fill = "red", col = NA))
  red_width <- function(clip) {
    capture <- ragg::agg_capture(width = 100, height = 100, units = "px", res = 96, background = "white")
    on.exit(grDevices::dev.off())
    grid::grid.draw(grob_insert(table, inset, left = .4, bottom = .4, right = .6, top = .6, clip = clip))
    img <- capture()
    at <- which(matrix(as.vector(img) %in% c("#FF0000", "#FF0000FF", "red"), nrow = 100L), arr.ind = TRUE)
    diff(range(at[, 2L])) + 1L
  }
  expect_equal(red_width(TRUE), 20L)
  expect_equal(red_width(FALSE), 60L)
})

test_that("inserting into an empty gtable assigns a finite drawing order", {
  gt <- gtable::gtable(grid::unit(1, "null"), grid::unit(1, "null"))
  for (alignment in c("plot", "full")) {
    expect_no_warning(result <- grob_insert(gt, grid::rectGrob(), align_to = alignment))
    expect_identical(result$layout$name, "inset")
    expect_equal(result$layout$z, 1)
    expect_length(gt$grobs, 0L)
    expect_no_error(grid::grid.draw(result))
  }
})

test_that("behind-panel insets respect custom gtable drawing orders", {
  for (orders in list(c(-6, -5), c(5, 6))) {
    base <- gtable::gtable(widths = grid::unit(1, "null"), heights = grid::unit(1, "null"))
    base <- gtable::gtable_add_grob(base, list(grid::rectGrob(), grid::pointsGrob()),
      t = 1, l = 1, name = c("background", "panel"), z = orders)
    result <- grob_insert(base, grid::textGrob("Behind"), on_top = FALSE)
    z <- stats::setNames(result$layout$z, result$layout$name)
    expect_gte(unname(z["inset"]), unname(z["background"]))
    expect_lt(unname(z["inset"]), unname(z["panel"]))
    expect_no_error(grid::grid.draw(result))
  }
})

test_that("inset coordinates decode serialized integer64 values", {
  skip_if_not_installed("bit64")
  scratch <- withr::local_tempdir()
  input <- file.path(scratch, "input.rds")
  script <- file.path(scratch, "verify.R")
  path <- getNamespaceInfo(asNamespace("UtilsR"), "path")
  bounds <- stats::setNames(lapply(c(1, 2, 3, 5), bit64::as.integer64),
                            c("left", "bottom", "right", "top"))
  saveRDS(list(path = path, libs = .libPaths(), bounds = bounds), input)
  writeLines(c(sprintf("payload <- readRDS(%s)", deparse(input)),
    '.libPaths(payload[["libs"]])',
    'path <- payload[["path"]]',
    'if (file.exists(file.path(path, "Meta", "package.rds"))) {',
    '  library("UtilsR", lib.loc = dirname(path))',
    '} else pkgload::load_all(path, quiet = TRUE)',
    'stopifnot(!("bit64" %in% loadedNamespaces()))',
    'base <- gtable::gtable(widths = grid::unit(1, "cm"), heights = grid::unit(1, "cm"))',
    'out <- do.call(UtilsR::grob_insert, c(list(base, grid::rectGrob(), align_to = "full"), payload[["bounds"]]))',
    'stopifnot("bit64" %in% loadedNamespaces())',
    'vp <- out[["grobs"]][[1L]][["vp"]]',
    'stopifnot(identical(vapply(vp[c("x", "y", "width", "height")], as.numeric, 0),',
    '                    c(x = 1, y = 2, width = 2, height = 3)))',
    'cat("COLD_INSET_OK\\n")'), script)
  output <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"),
    c("--vanilla", shQuote(script)), stdout = TRUE, stderr = TRUE))
  expect_null(attr(output, "status"), info = paste(output, collapse = "\n"))
  expect_true("COLD_INSET_OK" %in% output)
})

test_that("plot-aligned ggplot insets exclude outer margin cells", {
  withr::local_pdf(NULL)
  plot <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) +
    ggplot2::geom_point() + ggplot2::theme(plot.margin = ggplot2::margin(20, 30, 40, 50))
  full <- grob_insert(plot, grid::rectGrob(), align_to = "full")
  inner <- grob_insert(plot, grid::rectGrob(), align_to = "plot")
  row <- inner$layout[nrow(inner$layout), ]
  expect_equal(c(row$t, row$l, row$b, row$r), c(2, 2, nrow(inner) - 1, ncol(inner) - 1))
  outer <- full$layout[nrow(full$layout), ]
  expect_equal(c(outer$t, outer$l, outer$b, outer$r), c(1, 1, nrow(full), ncol(full)))
  expect_no_error(grid::grid.draw(inner))
})

test_that("plot-aligned insets locate the actual named background", {
  table <- gtable::gtable(widths = grid::unit(rep(1, 4), "cm"),
                          heights = grid::unit(rep(1, 4), "cm"))
  table <- gtable::gtable_add_grob(table, list(grid::nullGrob(), grid::rectGrob()),
    t = c(1L, 2L), b = c(4L, 3L), l = c(1L, 2L), r = c(4L, 3L),
    name = c(NA_character_, "background"))
  result <- grob_insert(table, grid::textGrob("inset"), align_to = "plot")
  expect_equal(unname(unlist(tail(result$layout, 1L)[c("t", "b", "l", "r")])), c(2, 3, 2, 3))
})

test_that("behind insets account for overlapping grobs with missing names", {
  gt <- gtable::gtable(grid::unit(rep(1, 3L), "cm"), grid::unit(rep(1, 3L), "cm"))
  gt <- gtable::gtable_add_grob(gt,
    list(grid::rectGrob(), grid::rectGrob(), grid::rectGrob()),
    t = c(1, 2, 2), b = c(3, 2, 2), l = c(1, 2, 2), r = c(3, 2, 2),
    name = c("background", NA, "panel"), z = c(-50, -10, 1))
  result <- grob_insert(gt, grid::rectGrob(), on_top = FALSE)
  expect_equal(tail(result$layout$z, 1L), -11)
})

test_that("plot alignment matches for ggplots and their rendered gtables", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point() +
    ggplot2::theme(plot.margin = ggplot2::margin(7, 11, 13, 17))
  bounds <- function(x, align) {
    row <- tail(grob_insert(x, grid::rectGrob(), align_to = align)$layout, 1L)
    unname(unlist(row[c("t", "l", "b", "r")]))
  }
  for (plot in list(p, p + ggplot2::facet_wrap(ggplot2::vars(cyl)))) {
    gt <- grob_as(plot)
    expect_equal(bounds(gt, "plot"), bounds(plot, "plot"))
    expect_equal(bounds(gt, "full"), bounds(plot, "full"))
  }
})

test_that("behind insets remain below very negative finite drawing orders", {
  gt <- gtable::gtable(widths = grid::unit(1, "in"), heights = grid::unit(1, "in"))
  gt <- gtable::gtable_add_grob(gt, grid::rectGrob(), 1L, 1L, z = -1e30, name = "panel")
  result <- grob_insert(gt, grid::circleGrob(), on_top = FALSE)
  expect_lt(result$layout$z[result$layout$name == "inset"], -1e30)
  expect_identical(result$layout$name[order(result$layout$z)], c("inset", "panel"))
})

test_that("behind insets respect equal background and foreground draw orders", {
  gt <- gtable::gtable(grid::unit(1, "in"), grid::unit(1, "in"))
  gt <- gtable::gtable_add_grob(gt, list(grid::rectGrob(gp = grid::gpar(fill = "white")),
    grid::pointsGrob(.5, .5)), t = 1L, l = 1L, z = 0, name = c("background", "panel"))
  inset <- grid::rectGrob(gp = grid::gpar(fill = "red"), name = "red-square")
  out <- grob_insert(gt, inset, left = .1, bottom = .1, right = .9, top = .9,
    on_top = FALSE, align_to = "full")
  expect_identical(out$layout$name[order(out$layout$z)], c("background", "inset", "panel"))
  expect_identical(out$grobs[[2L]]$children[[1L]]$name, "red-square")
})

test_that("behind insets precede the smallest representable finite drawing order", {
  gt <- gtable::gtable(grid::unit(1, "in"), grid::unit(1, "in"))
  gt <- gtable::gtable_add_grob(gt, grid::rectGrob(), 1L, 1L,
    z = -.Machine$double.xmax, name = "panel")
  q <- grob_insert(gt, grid::circleGrob(), on_top = FALSE, align_to = "full")
  expect_identical(q$layout$name[order(q$layout$z)], c("inset", "panel"))
  expect_true(all(is.finite(q$layout$z)))
})

test_that("behind insets preserve negative infinite draw order", {
  gt <- gtable::gtable(grid::unit(1, "in"), grid::unit(1, "in"))
  gt <- gtable::gtable_add_grob(gt, list(grid::rectGrob(), grid::pointsGrob(.5, .5)),
    t = 1L, l = 1L, name = c("background", "panel"))
  gt$layout$z <- c(-Inf, -Inf)
  out <- grob_insert(gt, grid::rectGrob(), on_top = FALSE, align_to = "full")
  expect_identical(out$layout$name[order(out$layout$z)], c("background", "inset", "panel"))
})

test_that("two insets in one cell both draw", {
  skip_if_not_installed("ragg")
  rect <- function(fill) grid::rectGrob(gp = grid::gpar(fill = fill, col = NA))
  gt <- gtable::gtable(grid::unit(1, "in"), grid::unit(1, "in"))
  gt <- gtable::gtable_add_grob(gt, rect("white"), 1L, 1L, name = "panel")
  p <- grob_insert(gt, rect("red"), left = 0, bottom = 0, right = .5, top = 1)
  p <- grob_insert(p, rect("blue"), left = .5, bottom = 0, right = 1, top = 1)
  capture <- ragg::agg_capture(width = 1, height = 1, units = "in", res = 40,
    background = "white")
  on.exit(grDevices::dev.off())
  grid::grid.draw(p)
  expect_identical(unname(grDevices::col2rgb(capture()[20L, c(10L, 30L)])),
    unname(grDevices::col2rgb(c("red", "blue"))))
})

test_that("behind insets preserve positive infinite draw order", {
  rect <- function(fill) grid::rectGrob(gp = grid::gpar(fill = fill, col = NA))
  gt <- gtable::gtable(grid::unit(1, "in"), grid::unit(1, "in"))
  gt <- gtable::gtable_add_grob(gt, list(rect("white"), grid::pointsGrob(.5, .5)),
    t = 1L, l = 1L, name = c("background", "panel"))
  for (z in list(c(Inf, Inf), c(0, Inf))) {
    gt$layout$z <- z
    inset <- grob_insert(gt, rect("red"), on_top = FALSE, align_to = "full")
    expect_identical(inset$layout$name[order(inset$layout$z)], c("background", "inset", "panel"))
    expect_identical(inset$layout$z[match(gt$layout$name, inset$layout$name)], z)
  }
})

test_that("first inset names skip all layout coordinate scans", {
  gt <- gtable::gtable(grid::unit(1, "in"), grid::unit(1, "in"))
  gt <- gtable::gtable_add_grob(gt, grid::rectGrob(), t = 1L, l = 1L, name = "panel")
  fn <- grob_insert
  env <- new.env(parent = environment(fn))
  env[["=="]] <- function(e1, e2) {
    if (identical(substitute(e1), quote(gt$layout$t))) {
      stop("compared inset coordinates without an existing inset name")
    }
    base::"=="(e1, e2)
  }
  environment(fn) <- env
  out <- fn(gt, grid::pointsGrob(), align_to = "full")
  expect_identical(out$layout, grob_insert(gt, grid::pointsGrob(), align_to = "full")$layout)
  added <- grob_insert(out, grid::pointsGrob(), align_to = "full")
  expect_identical(added$layout$name, c("panel", "inset", "inset.1"))
})

test_that("simple grid coordinates avoid classifying compound units", {
  f <- .grob_finite_unit
  native <- grid::unitType
  local_mocked_bindings(unitType = function(x, ...) {
    if (inherits(x, "simpleUnit")) stop("classified a simple grid unit as a possible compound")
    native(x, ...)
  }, .package = "grid")
  expect_true(f(grid::unit(c(1, 2), "in")))
  expect_false(f(grid::unit(Inf, "npc")))
  expect_true(f(grid::unit(1, "npc") + grid::unit(1, "cm")))
})

test_that("grob panel bounds keep wholly panel layout columns", {
  layout <- data.frame(name = paste0("panel-", 1:4), t = 1:4, b = 1:4,
                       l = c(4L, 2L, 1L, 4L), r = c(4L, 2L, 1L, 5L))
  f <- .grob_panel_bounds
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(i), quote(index)) && identical(i, seq_along(x)))
      stop("sliced a complete grob panel layout column")
    base::"["(x, i, ...)
  }), parent = environment(f))
  expect_identical(f(layout), c(t = 1L, b = 4L, l = 1L, r = 5L))
  layout$name[3L] <- "guide-box"
  expect_identical(f(layout), .grob_panel_bounds(layout))
})

test_that("behind insets skip tie indexing at finite background free offsets", {
  gt <- gtable::gtable(grid::unit(1, "in"), grid::unit(1, "in"))
  gt <- gtable::gtable_add_grob(gt, list(grid::rectGrob(), grid::pointsGrob(.5, .5)),
                                t = 1L, l = 1L, z = c(0, 1), name = c("panel", "symbol"))
  f <- grob_insert
  environment(f) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(overlaps & layout$z == lowest)))
      stop("collected unneeded finite inset tie indices")
    base::which(x, ...)
  }), parent = environment(f))
  result <- f(gt, grid::textGrob("under"), on_top = FALSE)
  expect_identical(result$layout$name[order(result$layout$z)], c("inset", "panel", "symbol"))
  expect_equal(min(result$layout$z), -1)
})

test_that("independent inset placements skip full collision masks", {
  u <- grid::unit(rep(1, 3L), "cm")
  g <- gtable::gtable(u, u)
  g <- gtable::gtable_add_grob(g, grid::rectGrob(), t = 2, l = 2, name = "panel")
  g <- gtable::gtable_add_grob(g, grid::circleGrob(), t = 1, l = 1, name = "inset")
  f <- grob_insert
  environment(f) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(gt$layout$t == ref_t & gt$layout$b == ref_b &
        gt$layout$l == ref_l & gt$layout$r == ref_r))) stop("checked every layout cell for a remote inset")
    base::which(x, ...)
  }), parent = environment(f))
  expect_identical(f(g, grid::rectGrob())$layout$name, c("panel", "inset", "inset"))
  twice <- grob_insert(grob_insert(g, grid::rectGrob()), grid::rectGrob())
  expect_identical(twice$layout$name, c("panel", "inset", "inset", "inset.1"))
})

test_that("single panel bounds use existing cell coordinates", {
  fn <- .grob_panel_bounds
  environment(fn) <- list2env(list("min" = function(..., na.rm = FALSE) {
    if (length(list(...)[[1L]]) == 1L) stop("unnecessary min in .grob_panel_bounds")
    base::min(..., na.rm = na.rm)
  }), parent = environment(fn))
  d <- data.frame(name = c("title", "panel"), t = c(1L, 2L), b = c(1L, 4L),
    l = c(1L, 3L), r = c(5L, 3L))
  expect_identical(fn(d), c(t = 2L, b = 4L, l = 3L, r = 3L))
  d$name <- c("panel-1", "panel-2")
  expect_identical(fn(d), c(t = 1L, b = 4L, l = 1L, r = 5L))
})

test_that("a first inset skips collecting collisions against absent inset names", {
  fn <- grob_insert
  environment(fn) <- list2env(list("which" = function(x, ...) {
    if (identical(substitute(x), quote(layout$name == inset_name)) && !any(x, na.rm = TRUE)) stop("unexpected which in grob_insert")
    base::which(x, ...)
  }), parent = environment(fn))
  u <- grid::unit(rep(1, 60L), "cm")
  gt <- gtable::gtable(u, grid::unit(1, "cm"))
  gt <- gtable::gtable_add_grob(gt, rep(list(grid::rectGrob()), 60L),
    t = 1L, l = seq_len(60L), name = c("panel", paste0("cell", 2:60)))
  once <- fn(gt, grid::rectGrob())
  twice <- fn(once, grid::rectGrob())
  expect_identical(tail(once$layout$name, 1L), "inset")
  expect_identical(tail(twice$layout$name, 2L), c("inset", "inset.1"))
})

test_that("compound grob validation stops when a nested unit is nonfinite", {
  fn <- .grob_finite_unit
  environment(fn) <- list2env(list(as.numeric = function(x, ...) {
    if (identical(base::as.numeric(x), 568))
      stop("inspected a later unit operand")
    base::as.numeric(x, ...)
  }), parent = environment(fn))
  environment(fn)$.grob_finite_unit <- fn
  bad <- grid::unit(NA_real_, "npc") + grid::unit(568, "mm")
  expect_false(fn(bad))
  expect_true(fn(grid::unit(1, "npc") + grid::unit(4, "mm")))
})

test_that("An inset without a table background locates the first tied depth", {
  a <- grid::rectGrob(name = "foreground-a")
  b <- grid::rectGrob(name = "foreground-b")
  table <- gtable::gtable_add_grob(gtable::gtable(grid::unit(1, "in"), grid::unit(1, "in")),
                                  list(a, b), t = 1L, l = 1L, name = c("a", "b"))
  table$layout$z <- c(-Inf, -Inf)
  f <- grob_insert
  environment(f) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(depth == lowest))) stop("collected all lowest inset depths")
    base::which(x, ...)
  }), parent = environment(f))
  out <- f(table, grid::textGrob("Inset"), align_to = "full", on_top = FALSE)
  expect_identical(out$layout$name, c("inset", "a", "b"))
})

test_that("Full-canvas inset depth reuses the shared overlap geometry", {
  n <- 1200L
  tbl <- gtable::gtable(grid::unit(c(1, 2), "cm"), grid::unit(c(1, 3), "cm"))
  tbl <- gtable::gtable_add_grob(tbl, rep(list(grid::rectGrob()), n),
                                  t = rep(1:2, n / 2L), l = rep(2:1, n / 2L),
                                  z = seq_len(n), name = c("background", paste0("cell-", 2:n)))
  fn <- grob_insert
  comparison <- function(e1, e2) {
    if (identical(substitute(e1), quote(layout$t))) stop("built overlap for a complete inset canvas")
    base::`<=`(e1, e2)
  }
  environment(fn) <- list2env(setNames(list(comparison), "<="), parent = environment(fn))
  insert <- function(f) f(tbl, grid::circleGrob(), align_to = "full", on_top = FALSE)
  left <- insert(fn)$layout
  right <- insert(grob_insert)$layout
  expect_identical(left, right)
})

test_that("Plot aligned insets retain the original margins after adding side grobs", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point() +
    ggplot2::theme(plot.margin = ggplot2::margin(7, 11, 13, 17))
  inset <- grid::rectGrob()
  bounds <- function(x) {
    row <- tail(grob_insert(x, inset, align_to = "plot")$layout, 1L)
    unname(unlist(row[c("t", "b", "l", "r")]))
  }
  expected <- bounds(p)
  for (side in c("top", "bottom", "left", "right")) {
    extra <- grob_add(p, grid::textGrob("Side"), position = side,
                      space = grid::unit(c(.3, .6), "cm"))
    offset <- switch(side, top = c(2, 2, 0, 0), left = c(0, 0, 2, 2), rep(0, 4L))
    expect_equal(bounds(extra), expected + offset)
  }
  extra <- grob_add(p, inset, position = "top", space = grid::unit(1, "cm"))
  extra <- grob_add(extra, inset, position = "top", space = grid::unit(1, "cm"))
  expect_equal(bounds(extra), expected + c(2, 2, 0, 0))
})

test_that("One added grob margin covers its plot edge without enumerating cells", {
  plot <- ggplot2::ggplot(data.frame(x = 1:2, y = 2:1), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  with_margin <- grob_add(plot, grid::textGrob("Title"), position = "top")
  inset <- grid::pointsGrob(0.5, 0.5)
  f <- grob_insert
  environment(f) <- list2env(list(Map = function(f, ...) {
    if (identical(substitute(f), quote(seq.int))) stop("expanded a complete grob margin")
    base::Map(f, ...)
  }), parent = environment(f))
  result <- f(with_margin, inset, align_to = "plot")
  reference <- grob_insert(with_margin, inset, align_to = "plot")
  expect_identical(result$layout, reference$layout)
})

test_that("Split plot margins are checked without expanding layout cells", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  inset <- grid::rectGrob()
  two <- grob_add(grob_add(p, inset, "top"), inset, "top")
  ref <- grob_insert(two, inset, align_to = "plot")
  f <- grob_insert
  environment(f) <- list2env(list(Map = function(f, ...) {
    if (identical(substitute(f), quote(seq.int))) stop("expanded the split grob margin")
    base::Map(f, ...)
  }), parent = environment(f))
  expect_identical(f(two, inset, align_to = "plot")$layout, ref$layout)
  at <- which(startsWith(two$layout$name, "grob_add_top"))
  two$layout$name[at[1L]] <- "unmatched"
  expect_identical(f(two, inset, align_to = "plot")$layout,
                   grob_insert(two, inset, align_to = "plot")$layout)
})

test_that("Wrapped patchwork plots align insets like their converted tables", {
  wrapped <- patchwork::wrap_elements(full = grid::textGrob("base"))
  inset <- grid::textGrob("corner")
  area <- function(g) unname(unlist(g$layout[g$layout$name == "inset", c("t", "l", "b", "r")]))
  expect_identical(area(grob_insert(wrapped, inset, align_to = "plot")),
                   area(grob_insert(grob_as(wrapped), inset, align_to = "plot")))
  expect_identical(area(grob_insert(wrapped, inset, align_to = "plot")),
                   area(grob_insert(patchwork::wrap_plots(wrapped), inset, align_to = "plot")))
})

test_that("Margin-aware insets accept factor layout names", {
  p <- ggplot2::ggplot(mtcars[1:4, ], ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  g <- grob_add(p, grid::textGrob("top"), position = "top", space = grid::unit(1, "cm"))
  label <- grid::textGrob("inset")
  area <- function(t) unname(unlist(t$layout[t$layout$name == "inset", c("t", "l", "b", "r")]))
  expected <- area(grob_insert(g, label, align_to = "plot"))
  g$layout$name <- factor(g$layout$name)
  expect_identical(area(grob_insert(g, label, align_to = "plot")), expected)
})

test_that("Inset name collisions hash only names from the same family", {
  gt <- gtable::gtable(grid::unit(1, "in"), grid::unit(1, "in"))
  labels <- c("panel", paste0("detail", seq_len(320L)), "inset", "inset.1", "inset.1")
  gt <- gtable::gtable_add_grob(gt, rep(list(grid::nullGrob()), length(labels)),
                               t = 1L, l = 1L, name = labels)
  f <- grob_insert
  environment(f) <- list2env(list(make.unique = function(names, ...) {
    if (length(names) > 5L) stop("hashed unrelated layout names for an inset")
    base::make.unique(names, ...)
  }), parent = environment(f))
  out <- f(gt, grid::rectGrob())
  expect_identical(out[["layout"]], grob_insert(gt, grid::rectGrob())[["layout"]])
  expect_identical(tail(out[["layout"]][["name"]], 1L), "inset.2")
})

test_that("Inserting into a missing panel stops before building the inset", {
  base <- gtable::gtable(grid::unit(1, "cm"), grid::unit(1, "cm"))
  inset <- ggplot2::ggplot() + ggplot2::geom_point(
    data = function(x) stop("inset data evaluated"), mapping = ggplot2::aes(x, y))
  expect_error(grob_insert(base, inset), "Cannot find the panel area")
  out <- grob_insert(base, grid::rectGrob(), align_to = "full")
  expect_identical(out[["layout"]][["name"]], "inset")
})

test_that("An inset checks edge bounds only for named side grobs", {

  p <- ggplot2::ggplot() + ggplot2::theme(plot.margin = ggplot2::margin(7, 11, 13, 17))
  side <- grob_add(p, grid::rectGrob(), "top")
  side <- gtable::gtable_add_grob(side, rep(list(grid::nullGrob()), 900L),
                                  t = 2L, l = 2L, name = "decoration")
  f <- grob_insert
  environment(f) <- list2env(list(which = function(x, ...) {
    expr <- paste(deparse(substitute(x)), collapse = " ")
    if (grepl("startsWith", expr, fixed = TRUE) && grepl("start >= first", expr, fixed = TRUE))
      stop("compared coordinates for all grobs before selecting the added edge")
    base::which(x, ...)
  }), parent = environment(f))
  draw <- function(fn) tail(fn(side, grid::rectGrob(), align_to = "plot")[["layout"]], 1L)
  expect_identical(draw(f), draw(grob_insert))

})

test_that("Margin-aware insets normalize native factor layout names once", {

  p <- ggplot2::ggplot()
  for (side in c("top", "bottom", "left", "right")) p <- grob_add(p, grid::rectGrob(), side)
  p$layout$name <- factor(p$layout$name)
  f <- grob_insert
  calls <- 0L
  environment(f) <- list2env(list(as.character = function(x, ...) {
    if (is.factor(x) && identical(x, p$layout$name)) calls <<- calls + 1L
    base::as.character(x, ...)
  }), parent = environment(f))
  draw <- function(fn) tail(fn(p, grid::rectGrob(), align_to = "plot")$layout, 1L)
  expect_identical(draw(f), draw(grob_insert))
  expect_identical(calls, 1L)

})

test_that("Repeated plain panel layout names retain their bounds directly", {
  n <- 1300L
  d <- data.frame(name = rep.int("panel", n), t = seq_len(n), b = seq_len(n), l = 2L, r = 3L)
  f <- .grob_panel_bounds
  environment(f) <- list2env(list("grep" = function(x, ...) {
    if (identical(substitute(x), quote(pattern))) stop("performed redundant work")
    base::"grep"(x, ...)
  }), parent = environment(f))
  expect_identical(f(d), .grob_panel_bounds(d))
})

test_that("Split grob margins use native integer layout spans", {
  f <- grob_insert
  environment(f) <- list2env(list("floor" = function(x, ...) {
    if (identical(substitute(x), quote(starts)) || identical(substitute(x), quote(ends))) stop("performed redundant work")
    base::"floor"(x, ...)
  }), parent = environment(f))
  p <- ggplot2::ggplot(mtcars[1:4, ], ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  inset <- grid::rectGrob()
  two <- grob_add(grob_add(p, inset, "top"), inset, "top")
  for (side in c("t", "b", "l", "r")) two$layout[[side]] <- as.integer(two$layout[[side]])
  ref <- grob_insert(two, inset, align_to = "plot")
  expect_identical(f(two, inset, align_to = "plot")$layout, ref$layout)
})

test_that("An observed foreground depth needs no further missingness scan", {
  f <- grob_insert
  environment(f) <- list2env(list("any" = function(x, ...) {
    if (identical(substitute(x), quote(!is.na(foreground_z)))) stop("performed redundant work")
    base::"any"(x, ...)
  }), parent = environment(f))
  gt <- gtable::gtable(grid::unit(1, "in"), grid::unit(1, "in"))
  gt <- gtable::gtable_add_grob(gt, list(grid::rectGrob(), grid::pointsGrob(.5, .5)),
                               t = 1L, l = 1L, z = c(0, 2), name = c("background", "panel"))
  draw <- function(fn) fn(gt, grid::rectGrob(), align_to = "full", on_top = FALSE)$layout
  expect_identical(draw(f), draw(grob_insert))
})

test_that("Factor layout names match panels on their observed codes", {
  f <- .grob_panel_bounds
  environment(f) <- list2env(list("grep" = function(pattern, ...) {
    if (length(list(...)[[1L]]) >= 128L) stop("performed redundant work")
    base::"grep"(pattern, ...)
  }), parent = environment(f))
  x <- ordered(rep(c("panel-2-1", "axis", "panel-area", NA_character_), 65L),
               levels = c("panel-area", "axis", "panel-2-1", "panel-theme"))
  layout <- data.frame(name = x, t = seq_along(x), b = seq_along(x) + 1L, l = 1L, r = 2L)
  expect_identical(f(layout), .grob_panel_bounds(layout))
})

test_that("All-panel layout names reuse their full candidate vector", {
  f <- .grob_panel_bounds
  environment(f) <- list2env(list("[" = function(x, ...) {
    if (identical(substitute(x), quote(layout_names)) && identical(substitute(list(...))[[2L]], quote(candidates))) stop("performed redundant work")
    base::"["(x, ...)
  }), parent = environment(f))
  layout <- data.frame(name = sprintf("panel-%d-1", 1:260),
                       t = seq_len(260L), b = seq_len(260L), l = 1L, r = 2L)
  expect_identical(f(layout), .grob_panel_bounds(layout))
})

test_that("Already ordered side spans reuse their layout row order", {
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  gt <- gtable::gtable_add_rows(ggplot2::ggplotGrob(p), grid::unit(c(1, 1), "mm"), pos = 0)
  gt <- gtable::gtable_add_grob(gt, list(grid::rectGrob(), grid::rectGrob()),
    t = c(1L, 2L), l = 1L, name = c("grob_add_top_a", "grob_add_top_b"))
  f <- grob_insert
  environment(f) <- list2env(list("order" = function(x, ...) {
    if (identical(substitute(x), quote(starts)) && length(x) == 2L) stop("performed redundant work")
    base::"order"(x, ...)
  }), parent = environment(f))
  add <- function(fn) fn(gt, grid::rectGrob(), align_to = "plot")$layout
  expect_identical(add(f), add(grob_insert))
})
