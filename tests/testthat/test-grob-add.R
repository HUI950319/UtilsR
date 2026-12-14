test_that("grob_add treats a grob list as one grouped margin graphic", {
  withr::local_pdf(NULL)
  table <- gtable::gtable(widths = grid::unit(1, "cm"), heights = grid::unit(1, "cm"))
  table <- gtable::gtable_add_grob(table, grid::rectGrob(), t = 1, l = 1, name = "panel")
  graphics <- grid::gList(grid::rectGrob(), grid::textGrob("Margin"))
  for (position in c("top", "bottom", "left", "right")) {
    result <- grob_add(table, graphics, position = position, space = grid::unit(1, "cm"))
    expect_length(result$grobs, length(table$grobs) + 1L)
    added <- tail(result$grobs, 1L)[[1L]]
    expect_s3_class(added, "gTree")
    expect_length(added$children, 2L)
    expect_no_error(grid::grid.draw(result))
  }
})

test_that("margin additions prefer canonical panels to panel-named annotations", {
  table <- gtable::gtable(widths = grid::unit(rep(1, 6), "cm"),
                          heights = grid::unit(rep(1, 5), "cm"))
  table <- gtable::gtable_add_grob(table, grid::rectGrob(),
    t = 2, b = 4, l = 2, r = 5, name = "panel")
  table <- gtable::gtable_add_grob(table, grid::textGrob("Note"),
    t = 1, b = 5, l = 1, r = 6, name = "panel-note")
  before <- table
  for (position in c("top", "bottom", "left", "right")) {
    result <- grob_add(table, grid::rectGrob(), position = position,
                        space = grid::unit(1, "cm"))
    added <- result$layout[nrow(result$layout), , drop = FALSE]
    if (position %in% c("top", "bottom")) {
      expect_equal(unname(unlist(added[c("l", "r")])), c(2, 5))
    } else {
      expect_equal(unname(unlist(added[c("t", "b")])), c(2, 4))
    }
    expect_identical(table, before)
  }
})

test_that("grob_add() uses full panel extents in all four directions", {
  withr::local_pdf(NULL)
  table <- gtable::gtable(widths = grid::unit(rep(1, 8), "cm"),
                          heights = grid::unit(rep(1, 7), "cm"))
  table <- gtable::gtable_add_grob(
    table, list(grid::rectGrob(), grid::rectGrob()),
    t = c(2, 5), b = c(3, 6), l = c(2, 5), r = c(3, 7),
    name = c("panel-1", "panel-2")
  )
  before <- table
  expected <- list(top = c(1, 2, 1, 7), bottom = c(8, 2, 8, 7),
                    left = c(2, 1, 6, 1), right = c(2, 9, 6, 9))
  space <- grid::unit(4, "mm")

  for (position in names(expected)) {
    result <- grob_add(table, grid::rectGrob(), position = position,
                        space = space, clip = "off")
    added <- result$layout[nrow(result$layout), , drop = FALSE]
    bounds <- unname(unlist(added[c("t", "l", "b", "r")]))

    expect_equal(bounds, expected[[position]])
    expect_equal(bounds, round(bounds))
    expect_identical(added$clip, "off")
    if (position %in% c("top", "bottom")) {
      edge <- if (position == "top") 1L else nrow(result)
      expect_equal(grid::convertHeight(result$heights[edge], "mm", TRUE), 4)
    } else {
      edge <- if (position == "left") 1L else ncol(result)
      expect_equal(grid::convertWidth(result$widths[edge], "mm", TRUE), 4)
    }
    expect_no_error(grid::grid.draw(result))
  }
  expect_identical(table, before)
})

test_that("grob_add() spans all columns and rows of faceted ggplots", {
  withr::local_pdf(NULL)
  data <- expand.grid(x = 1:3, row = c("Top", "Bottom"),
                       column = c("Left", "Right"))
  data$y <- rep(c(2, 1, 3), 4)
  plot <- ggplot2::ggplot(data, ggplot2::aes(x, y)) +
    ggplot2::geom_point() + ggplot2::facet_grid(row ~ column)
  native <- ggplot2::ggplotGrob(plot)
  panels <- native$layout[grepl("^panel", native$layout$name), , drop = FALSE]
  expect_equal(nrow(panels), 4L)

  for (position in c("top", "bottom", "left", "right")) {
    result <- grob_add(plot, grid::rectGrob(), position = position,
                        space = grid::unit(2, "mm"))
    added <- result$layout[nrow(result$layout), , drop = FALSE]
    if (position %in% c("top", "bottom")) {
      expect_equal(c(added$l, added$r), c(min(panels$l), max(panels$r)))
    } else {
      expect_equal(c(added$t, added$b), c(min(panels$t), max(panels$b)))
    }
    expect_no_error(grid::grid.draw(result))
  }
})

test_that("grob_add() preserves single-panel placement and automatic spacing", {
  withr::local_pdf(NULL)
  data <- data.frame(x = 1:3, y = c(2, 1, 3))
  plot <- ggplot2::ggplot(data, ggplot2::aes(x, y)) + ggplot2::geom_point()
  native <- ggplot2::ggplotGrob(plot)
  panel <- native$layout[native$layout$name == "panel", , drop = FALSE]
  side <- gtable::gtable(widths = grid::unit(2, "cm"),
                         heights = grid::unit(3, "cm"))

  for (position in c("top", "bottom", "left", "right")) {
    result <- grob_add(plot, side, position = position)
    added <- result$layout[nrow(result$layout), , drop = FALSE]
    if (position %in% c("top", "bottom")) {
      expect_equal(c(added$l, added$r), c(panel$l, panel$r))
      edge <- if (position == "top") 1L else nrow(result)
      expect_equal(grid::convertHeight(result$heights[edge], "mm", TRUE), 30)
    } else {
      expect_equal(c(added$t, added$b), c(panel$t, panel$b))
      edge <- if (position == "left") 1L else ncol(result)
      expect_equal(grid::convertWidth(result$widths[edge], "mm", TRUE), 20)
    }
  }
})

test_that("grob_add() reports missing panels only when adding a grob", {
  table <- gtable::gtable(widths = grid::unit(1, "cm"),
                          heights = grid::unit(1, "cm"))
  expect_identical(grob_add(table, NULL), table)
  expect_identical(grob_add(table, grid::rectGrob(), position = "none"), table)
  expect_error(grob_add(table, grid::rectGrob()), "panel area")
})

test_that("grob_add() preserves fixed-aspect patchwork constraints", {
  withr::local_pdf(NULL, width = 7, height = 7)
  data <- data.frame(x = 1:3, y = c(2, 1, 3))
  plot <- ggplot2::ggplot(data, ggplot2::aes(x, y)) + ggplot2::geom_point()
  table <- grob_as(patchwork::wrap_plots(plot + ggplot2::coord_fixed(), plot))
  expect_true(is.matrix(table$respect))

  for (position in c("top", "bottom", "left", "right")) {
    result <- grob_add(table, grid::rectGrob(), position = position,
                        space = grid::unit(3, "mm"))
    expected <- switch(position, top = rbind(0, table$respect),
      bottom = rbind(table$respect, 0), left = cbind(0, table$respect),
      right = cbind(table$respect, 0))

    expect_equal(dim(result$respect), dim(result))
    expect_equal(result$respect, expected)
    expect_no_error(grid::grid.draw(result))
  }
})

test_that("grob_add() keeps added margins out of subsequent panel alignment", {
  withr::local_pdf(NULL)
  sequences <- list(c("top", "left"), c("left", "top"),
                     c("bottom", "right"), c("right", "bottom"))
  expected <- list(c(3, 1, 5, 1), c(1, 3, 1, 6),
                    c(2, 7, 4, 7), c(6, 2, 6, 5))

  for (name in c("layout", "panel", "main-panel")) {
    table <- gtable::gtable(widths = grid::unit(rep(1, 6), "cm"),
                            heights = grid::unit(rep(1, 5), "cm"), name = name)
    table <- gtable::gtable_add_grob(table, grid::rectGrob(),
      t = 2, b = 4, l = 2, r = 5, name = "panel-1")
    for (i in seq_along(sequences)) {
      result <- table
      for (position in sequences[[i]]) {
        result <- grob_add(result, grid::rectGrob(), position = position,
                            space = grid::unit(2, "mm"))
      }
      added <- result$layout[nrow(result$layout), , drop = FALSE]

      expect_equal(unname(unlist(added[c("t", "l", "b", "r")])), expected[[i]])
      expect_no_error(grid::grid.draw(result))
    }
  }
})

test_that("grob_add() prefers panel prefixes over unrelated panel mentions", {
  withr::local_pdf(NULL)
  table <- gtable::gtable(widths = grid::unit(rep(1, 6), "cm"),
                          heights = grid::unit(rep(1, 5), "cm"))
  table <- gtable::gtable_add_grob(table, grid::rectGrob(),
    t = 2, b = 4, l = 2, r = 5, name = "panel-1")
  expected <- list(top = c(1, 2, 1, 5), bottom = c(6, 2, 6, 5),
                    left = c(2, 1, 4, 1), right = c(2, 7, 4, 7))

  for (name in c("annotation-for-panel", "side-panel-note", "main_panel_label")) {
    annotated <- gtable::gtable_add_grob(table, grid::textGrob("Panel note"),
      t = 1, b = 5, l = 1, r = 6, name = name)
    for (position in names(expected)) {
      result <- grob_add(annotated, grid::rectGrob(), position = position,
                          space = grid::unit(2, "mm"))
      added <- result$layout[nrow(result$layout), , drop = FALSE]

      expect_equal(unname(unlist(added[c("t", "l", "b", "r")])), expected[[position]])
      expect_no_error(grid::grid.draw(result))
    }
  }

  table$layout$name <- "central-panel"
  for (position in names(expected)) {
    result <- grob_add(table, grid::rectGrob(), position = position,
                        space = grid::unit(2, "mm"))
    added <- result$layout[nrow(result$layout), , drop = FALSE]
    expect_equal(unname(unlist(added[c("t", "l", "b", "r")])), expected[[position]])
  }
})

test_that("grob margins diagnose invalid controls before converting plots", {
  for (bad in list(NA_character_, "bad", c("on", "off"), matrix("on")))
    expect_error(grob_add(stop("plot evaluated"), grid::nullGrob(), clip = bad), "clip")
  for (bad in list(1, matrix(1), grid::unit(NA_real_, "mm")))
    expect_error(grob_add(stop("plot evaluated"), grid::nullGrob(), space = bad), "space")
})

test_that("margin additions reject non-graphics before building the main plot", {
  for (bad in list(1, "text", list(1)))
    expect_error(grob_add(stop("plot evaluated"), bad), "grob")
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  expect_s3_class(grob_add(p, stop("inactive"), position = "none"), "gtable")
  additions <- list(grid::rectGrob(), grid::textGrob("Note"))
  expect_s3_class(grob_add(p, additions, space = grid::unit(1, "cm")), "gtable")
})

test_that("grob lists receive automatic margin dimensions", {
  withr::local_pdf(NULL)
  p <- gtable::gtable(widths = grid::unit(1, "in"), heights = grid::unit(1, "in"))
  p <- gtable::gtable_add_grob(p, grid::rectGrob(), t = 1, l = 1, name = "panel")
  additions <- list(grid::rectGrob(width = grid::unit(3, "cm"), height = grid::unit(1, "cm")),
                    grid::rectGrob(width = grid::unit(4, "cm"), height = grid::unit(2, "cm")))
  for (position in c("top", "bottom", "left", "right")) {
    actual <- grob_add(p, additions, position = position)
    vertical <- position %in% c("top", "bottom")
    expected <- grob_add(p, additions, position = position, space = grid::unit(if (vertical) 2 else 4, "cm"))
    expect_equal(actual$layout, expected$layout)
    size <- if (vertical) actual$heights else actual$widths
    reference <- if (vertical) expected$heights else expected$widths
    expect_equal(grid::convertUnit(size, "cm", valueOnly = TRUE), grid::convertUnit(reference, "cm", valueOnly = TRUE))
    expect_no_error(grid::grid.draw(actual))
  }
})

test_that("margin grobs span all cells in explicit vector units", {
  base <- gtable::gtable(widths = grid::unit(1, "null"), heights = grid::unit(1, "null"))
  base <- gtable::gtable_add_grob(base, grid::rectGrob(), 1, 1, name = "panel")
  space <- grid::unit(c(1, 2), "cm")
  for (pos in c("top", "bottom", "left", "right")) {
    result <- grob_add(base, grid::textGrob("Margin"), position = pos, space = space)
    row <- result$layout[result$layout$name == paste0("grob_add_", pos), ]
    span <- if (pos %in% c("top", "bottom")) c(row$t, row$b) else c(row$l, row$r)
    expect_equal(span, if (pos %in% c("top", "left")) c(1, 2) else c(2, 3))
  }
})

test_that("empty margin graphic collections keep the existing layout", {
  base <- gtable::gtable(widths = grid::unit(1, "null"), heights = grid::unit(1, "null"))
  base <- gtable::gtable_add_grob(base, grid::rectGrob(), 1, 1, name = "panel")
  for (g in list(list(), grid::gList())) {
    for (pos in c("top", "bottom", "left", "right")) {
      expect_identical(grob_add(base, g, position = pos), base)
    }
  }
})

test_that("gList margins measure their children before grouping", {
  withr::local_pdf(NULL)
  base <- gtable::gtable(widths = grid::unit(1, "null"), heights = grid::unit(1, "null"))
  base <- gtable::gtable_add_grob(base, grid::rectGrob(), 1, 1, name = "panel")
  margin <- grid::gList(
    grid::rectGrob(width = grid::unit(4, "cm"), height = grid::unit(2, "cm")),
    grid::circleGrob(r = grid::unit(0.5, "cm"))
  )

  for (position in c("top", "bottom", "left", "right")) {
    result <- grob_add(base, margin, position = position)
    vertical <- position %in% c("top", "bottom")
    added <- result$layout[nrow(result$layout), ]
    size <- if (vertical) result$heights[added$t] else result$widths[added$l]
    expect_equal(grid::convertUnit(size, "cm", valueOnly = TRUE), if (vertical) 2 else 4)
    expect_length(result$grobs, 2L)
    expect_length(result$grobs[[2L]]$children, 2L)
  }
})

test_that("grob placement reads coordinates without copying panel layout rows", {
  gt <- gtable::gtable(widths = grid::unit(rep(1, 4L), "cm"), heights = grid::unit(rep(1, 3L), "cm"))
  gt <- gtable::gtable_add_grob(gt, grid::rectGrob(), t = 2L, l = 2L, r = 3L, name = "panel")
  add <- grob_add
  env <- new.env(parent = environment(add))
  env[["["]] <- function(x, i, ...) {
    if (is.data.frame(x) && identical(x, gt$layout)) stop("copied the panel layout")
    call <- sys.call()
    call[[1L]] <- quote(base::`[`)
    eval(call, parent.frame())
  }
  environment(add) <- env
  result <- add(gt, grid::rectGrob(), position = "top", space = grid::unit(1, "cm"))
  expect_equal(unname(unlist(tail(result$layout, 1L)[c("l", "r")])), c(2, 3))
  inset <- grob_insert
  environment(inset) <- env
  result <- inset(gt, grid::rectGrob())
  expect_equal(unname(unlist(tail(result$layout, 1L)[c("t", "b", "l", "r")])), c(2, 2, 2, 3))
})

test_that("compound grid units expose nonfinite component coefficients before plotting", {
  rect <- grid::rectGrob()
  for (bad in list(grid::unit(Inf, "npc") + grid::unit(1, "mm"),
                   grid::unit.pmax(grid::unit(2, "cm"), grid::unit(NA, "mm")))) {
    expect_error(grob_add(stop("plot evaluated"), rect, space = bad), "space")
    expect_error(grob_insert(stop("plot evaluated"), rect, left = bad), "left")
  }
  p <- ggplot2::ggplot()
  valid <- grid::unit(0.1, "npc") + grid::unit(1, "mm")
  expect_s3_class(grob_add(p, rect, space = valid), "gtable")
  expect_s3_class(grob_insert(p, rect, left = valid), "gtable")
  expect_s3_class(grob_add(p, rect, space = grid::grobHeight(rect)), "gtable")
})

test_that("grob side additions draw every sibling in their shared cell", {
  skip_if_not_installed("ragg")
  main <- gtable::gtable(grid::unit(1, "in"), grid::unit(1, "in"))
  main <- gtable::gtable_add_grob(main, grid::rectGrob(), 1L, 1L, name = "panel")
  item <- function(x, fill) grid::rectGrob(x = x, width = .5, gp = grid::gpar(fill = fill, col = NA))
  out <- grob_add(main, list(item(.25, "red"), item(.75, "blue")),
    position = "top", space = grid::unit(1, "in"))
  capture <- ragg::agg_capture(width = 1, height = 2, units = "in", res = 40,
    background = "white")
  on.exit(grDevices::dev.off())
  grid::grid.draw(out)
  expect_identical(unname(grDevices::col2rgb(capture()[20L, c(10L, 30L)])),
    unname(grDevices::col2rgb(c("red", "blue"))))
})

test_that("gtable bounds keep a compact set of panel positions", {
  names <- paste0("layer", 1:400)
  names[c(31L, 156L, 279L)] <- c("panel-1-1", "panel-1-2", "panel-area")
  d <- data.frame(t = seq_len(400), b = seq_len(400) + 2L,
    l = seq_len(400) %% 12L, r = seq_len(400) %% 12L + 1L, name = names)
  fn <- .grob_panel_bounds
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, i, ...) {
    if (identical(substitute(i), quote(index)) && is.logical(i))
      stop("reused a full-table panel mask for layout coordinates")
    base::"["(x, i, ...)
  }
  environment(fn) <- env
  expect_identical(fn(d), .grob_panel_bounds(d))
  d$name[31L] <- "custom-panel"
  d$name[c(156L, 279L)] <- "none"
  expect_identical(fn(d), .grob_panel_bounds(d))
})

test_that("gtable panel bounds scan ordinary and area names together", {
  layout <- data.frame(name = c("panel-2-3", "panel-area", "background", "panel-notes"),
    t = c(2L, 1L, 1L, 1L), b = c(3L, 4L, 100L, 99L),
    l = c(2L, 2L, 1L, 1L), r = c(3L, 5L, 120L, 105L))
  fn <- .grob_panel_bounds
  environment(fn) <- list2env(list("%in%" = function(x, table) {
    if (identical(table, "panel-area")) stop("tested panel-area names separately")
    base::"%in%"(x, table)
  }), parent = environment(fn))
  expect_identical(fn(layout), c(t = 1L, b = 4L, l = 2L, r = 5L))
  expect_identical(fn(layout[4L, ]), c(t = 1L, b = 99L, l = 1L, r = 105L))
})

test_that("mixed noncompound units need no nested operand inspection", {
  ordinary <- grid::unit.c(grid::unit(1, "cm"), grid::unit(.25, "npc"))
  expect_true(inherits(ordinary, "unit_v2"))
  fn <- .grob_finite_unit
  environment(fn) <- list2env(list(unclass = function(x) {
    if (identical(x, ordinary)) stop("disassembled noncompound grid layout units")
    base::unclass(x)
  }), parent = environment(fn))
  expect_true(fn(ordinary))
  expect_false(fn(grid::unit(Inf, "cm")))
  expect_true(fn(grid::unit(1, "cm") + grid::unit(.25, "npc")))
})

test_that("grid units validate numeric extrema before compound operands", {
  fn <- .grob_finite_unit
  environment(fn) <- list2env(list(is.finite = function(x) {
    if (length(x) > 2L) stop("allocated finiteness flags for all grid units")
    base::is.finite(x)
  }), parent = environment(fn))
  expect_true(fn(grid::unit(seq_len(80L), "pt")))
  expect_false(fn(grid::unit(c(seq_len(80L), Inf), "pt")))
  expect_false(fn(grid::unit(c(1, NA, 2), "npc")))
  expect_true(fn(grid::unit(0.1, "npc") + grid::unit(1, "pt")))
  expect_false(fn(grid::unit(0.1, "npc") + grid::unit(Inf, "pt")))
})

test_that("one measured side grob uses its original size", {
  u <- grid::unit(1, "cm")
  main <- gtable::gtable_add_grob(gtable::gtable(u, u), grid::rectGrob(),
                                  t = 1L, l = 1L, name = "panel")
  side <- grid::textGrob("Single margin")
  f <- grob_add
  environment(f) <- list2env(list(do.call = function(what, args, ...) {
    if (identical(what, grid::unit.pmax) && length(args) == 1L) stop("maximized one measured margin")
    base::do.call(what, args, ...)
  }), parent = environment(f))
  a <- f(main, list(side), position = "top")
  b <- grob_add(main, side, position = "top")
  expect_identical(a$heights, b$heights)
  expect_identical(a$layout, b$layout)
})

test_that("Side grob lists retain the established numbered names", {
  u <- grid::unit(1, "cm")
  gt <- gtable::gtable_add_grob(gtable::gtable(u, u), grid::rectGrob(),
                               t = 1L, l = 1L, name = "panel")
  margins <- rep(list(grid::textGrob("label")), 80L)
  f <- grob_add
  environment(f) <- list2env(list(make.unique = function(...) stop("deduplicated generated side grob names")),
                             parent = environment(f))
  for (where in c("top", "right")) {
    actual <- f(gt, margins, position = where, space = u)$layout
    expected <- grob_add(gt, margins, position = where, space = u)$layout
    expect_identical(actual, expected)
    expect_identical(tail(actual$name, 1L), paste0("grob_add_", where, ".79"))
  }
})

test_that("Large simple grid units use their existing numeric coefficients", {
  f <- .grob_finite_unit
  environment(f) <- list2env(list(as.numeric = function(x, ...) {
    if (inherits(x, "simpleUnit")) stop("converted native simple unit coefficients")
    base::as.numeric(x, ...)
  }), parent = environment(f))
  expect_identical(f(grid::unit(rep.int(1, 1800L), "pt")), TRUE)
  expect_identical(f(grid::unit(c(1, NA_real_, 3), "pt")), FALSE)
  expect_identical(f(grid::unit(.5, "npc") + grid::unit(1, "pt")), TRUE)
})

test_that("Adding two native plots shares one headless conversion device", {
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x)) + ggplot2::geom_point()
  current <- grDevices::dev.cur()
  opens <- 0L
  pdf <- grDevices::pdf
  testthat::local_mocked_bindings(pdf = function(file, ...) {
    if (is.null(file)) opens <<- opens + 1L
    pdf(file, ...)
  }, .package = "grDevices")
  out <- grob_add(p, p, position = "top")
  expect_s3_class(out, "gtable")
  expect_identical(opens, if (current == 1L) 1L else 0L,
    info = "opened two separate devices for a headless plot pair")
  expect_identical(grDevices::dev.cur(), current)
})

test_that("Panel lookup screens other layout names before applying the strict expression", {
  layout <- data.frame(t = c(7L, 2L, rep(1L, 1500L)), b = c(9L, 8L, rep(5L, 1500L)),
                       l = c(4L, 3L, rep(1L, 1500L)), r = c(4L, 6L, rep(9L, 1500L)),
                       name = c("panel-2-1", "panel-area", rep("guide-box", 1500L)))
  f <- .grob_panel_bounds
  environment(f) <- list2env(list(grep = function(pattern, x, ...) {
    if (startsWith(pattern, "^(") && length(x) > 1500L)
      stop("applied the strict panel expression to unrelated grobs")
    base::grep(pattern, x, ...)
  }), parent = environment(f))
  expected <- c(t = 2L, b = 9L, l = 3L, r = 6L)
  expect_identical(f(layout), expected)
  layout$name <- factor(layout$name)
  expect_identical(.grob_panel_bounds(layout), expected)
})

test_that("Canonical single panel bounds need no pattern scan", {
  layout <- data.frame(name = c("background", "panel", "axis-l"),
                       t = c(1L, 2L, 1L), b = c(5L, 4L, 5L),
                       l = c(1L, 3L, 2L), r = c(6L, 5L, 2L))
  expected <- c(t = 2L, b = 4L, l = 3L, r = 5L)
  fn <- .grob_panel_bounds
  environment(fn) <- list2env(list(grep = function(pattern, x, ...) {
    if (identical(x, "panel") || identical(x, "panel-area")) stop("matched a canonical panel name by regex")
    base::grep(pattern, x, ...)
  }), parent = environment(fn))
  expect_identical(fn(layout), expected)
  layout$name[2L] <- "panel-area"
  expect_identical(fn(layout), expected)
  layout$name[2L] <- "panel-1-2"
  expect_identical(fn(layout), expected)
})

test_that("A scalar native grid unit needs only one finite coefficient check", {
  fn <- .grob_finite_unit
  environment(fn) <- list2env(list(min = function(x, ...) {
    if (identical(substitute(x), quote(coefficients)) && length(x) == 1L)
      stop("ranged a single simple grid unit")
    base::min(x, ...)
  }), parent = environment(fn))
  expect_true(fn(grid::unit(0.8, "cm")))
  expect_false(fn(grid::unit(Inf, "npc")))
  expect_true(fn(grid::unit(c(1, 3), "cm")))
})

test_that("Repeated side grobs reuse their automatic width expressions", {
  base <- gtable::gtable(grid::unit(1, "cm"), grid::unit(1, "cm"))
  base <- gtable::gtable_add_grob(base, grid::rectGrob(), 1, 1, name = "panel")
  rect <- grid::rectGrob(width = grid::unit(3, "cm"), name = "reused")
  other <- grid::circleGrob(r = grid::unit(.6, "cm"), name = "additional")
  margin <- c(rep(list(rect), 20L), list(other))
  expected <- grob_add(base, margin, position = "left")
  original <- grid::grobWidth
  visits <- 0L
  local_mocked_bindings(grobWidth = function(x) {
    if (rlang::is_reference(x, rect)) visits <<- visits + 1L
    original(x)
  }, .package = "grid")
  actual <- grob_add(base, margin, position = "left")
  expect_identical(actual[["layout"]], expected[["layout"]])
  expect_identical(actual[["widths"]], expected[["widths"]])
  expect_identical(visits, 1L)
})

test_that("An invalid main panel stops before building its side plot", {
  base <- gtable::gtable(grid::unit(1, "cm"), grid::unit(1, "cm"))
  side <- ggplot2::ggplot() + ggplot2::geom_point(
    data = function(x) stop("side plot evaluated"), mapping = ggplot2::aes(x, y))
  expect_error(grob_add(base, side), "Cannot find the panel area")
  expect_identical(grob_add(base, side, position = "none"), base)
})
