test_that("single scatter group orders require one-dimensional level vectors", {
  for (bad in list(matrix(c("a", "b")), list("a", "b")))
    expect_error(PlotScatter1(stop("data evaluated"), "x", "y", "g", group_levels = bad), "group_levels")
  d <- data.frame(x = 1:6, y = 6:1, g = rep(c("a", "b"), 3))
  expect_s3_class(PlotScatter1(d, "x", "y", "g", group_levels = c("b", "a"), show_ellipse = FALSE), "wrapped_patch")
})

test_that("marginal scatter annotations expand native correlation method names", {
  d <- data.frame(x = 1:6, y = c(1, 3, 2, 4, 6, 5), g = rep(c("a", "b"), 3))
  text_labels <- function(g) {
    if (inherits(g, "text")) return(as.character(g$label))
    unlist(lapply(c(g$grobs, as.list(g$children)), text_labels), use.names = FALSE)
  }
  for (fun in list(PlotScatter1, PlotScatter2)) for (method in c("pearson", "spea", "kendall")) {
    canonical <- if (method == "spea") "spearman" else method
    ref <- stats::cor.test(d$x, d$y, method = canonical)
    coefficient <- unname(c(pearson = "r", spearman = "rho", kendall = "tau")[canonical])
    expected <- sprintf("%s:\n%s = %.3f\np = %s", tools::toTitleCase(canonical),
      coefficient, ref$estimate, format(ref$p.value, digits = 3, scientific = TRUE))
    p <- fun(d, "x", "y", "g", show_ellipse = FALSE, show_cor = TRUE, cor_method = method)
    grob <- if (inherits(p, "wrapped_patch")) attr(p, "grobs")$full else patchwork::patchworkGrob(p)
    labels <- text_labels(grob)
    expect_identical(labels[grepl("\np = ", labels, fixed = TRUE)], expected)
  }
})

test_that("paired scatter correlation labels match canonical native methods", {
  d <- data.frame(Control = 1:6, Treat = c(1, 3, 2, 4, 6, 5), group = rep(c("a", "b"), 3))
  for (method in c("spea", "kendall")) {
    p <- PlotScatter3(d, test_method = "none", cor_method = method, theme_use = ggplot2::theme_classic)
    labels <- unlist(lapply(ggplot2::ggplot_build(p[[1]])$data, function(x) x$label))
    expect_match(labels, if (method == "spea") "^rho =" else "^tau =")
  }
  for (bad in list(NA_character_, character(), matrix("pearson"), c("pearson", "spearman")))
    expect_error(PlotScatter3(stop("data evaluated"), cor_method = bad), "cor_method")
})

test_that("dual scatter mappings reject ambiguous keys and dimensional containers", {
  d <- data.frame(x = 1:6, y = 6:1, g = rep(c("a", "b"), 3), h = rep(c("a", "b"), 3))
  for (arg in c("colors", "shapes", "fill_colors_shape")) {
    values <- if (arg == "shapes") c(16, 17, 15) else c("red", "blue", "green")
    for (bad in list(stats::setNames(values, c("a", "a", "b")), matrix(values))) {
      args <- c(list(data = d, x = "x", y = "y", group = "g", group2 = "h"), stats::setNames(list(bad), arg))
      expect_error(do.call("PlotScatter2", args), arg)
    }
  }
  expect_s3_class(PlotScatter2(d, "x", "y", "g", shapes = stop("inactive"),
                              fill_colors_shape = stop("inactive")), "patchwork")
})

test_that("paired scatter group levels require two distinct vector entries", {
  d <- data.frame(Control = 1:6, Treat = c(2, 2, 4, 5, 4, 7), group = rep(c("a", "b"), 3))
  for (bad in list(c("a", "b", "c"), c("a", "a"), c("a", NA),
                   matrix(c("a", "b")), list("a", "b")))
    expect_error(PlotScatter3(d, group_levels = bad, test_method = "none", cor_method = "none"), "group_levels")
  p <- PlotScatter3(d, group_levels = c("b", "a"), test_method = "none", cor_method = "none")
  expect_identical(levels(p[[1]][["data"]][["group"]]), c("b", "a"))
})

scatter_main_points <- function(grob) {
  if (inherits(grob, "points") && grepl("geom_point", grob$name)) {
    return(length(grob$x))
  }
  children <- c(grob$grobs, as.list(grob$children))
  sum(vapply(children, scatter_main_points, numeric(1L)))
}

scatter_grob_labels <- function(grob) {
  labels <- if (inherits(grob, "text")) as.character(grob$label) else character()
  children <- c(grob$grobs, as.list(grob$children))
  c(labels, unlist(lapply(children, scatter_grob_labels), use.names = FALSE))
}

scatter3_capture_inset <- function(...) {
  inset <- NULL
  plot <- testthat::with_mocked_bindings(
    PlotScatter3(..., theme_use = ggplot2::theme_classic),
    ggplotGrob = function(x, ...) {
      inset <<- x
      grid::nullGrob()
    }, .package = "ggplot2"
  )
  list(main = plot[[1]], inset = inset)
}

scatter3_integer_pairs <- function() {
  data.frame(
    Control = c(-2000000000L, -1999999998L, 2000000000L, 1999999998L,
                10L, 20L, 30L, 40L),
    Treat = c(2000000000L, 1999999995L, -1999999991L, -1999999990L,
              12L, 25L, 37L, 51L),
    group = rep(c("NS", "S"), 4)
  )
}

test_that("grouped scatter diagnoses empty and dimensional manual mappings", {
  withr::local_options(lifecycle_verbosity = "quiet")
  d <- data.frame(x = 1:6, y = c(2, 1, 4, 3, 6, 5), g = rep(c("A", "B"), 3))
  for (bad in list(character(), matrix("red"), "not-a-colour"))
    expect_error(PlotScatter1(d, "x", "y", "g", show_ellipse = FALSE, colors = bad), "colors")
  for (bad in list(numeric(), matrix(16)))
    expect_error(PlotScatter1(d, "x", "y", "g", show_ellipse = FALSE, shapes = bad), "shapes")
  p <- PlotScatter1(d, "x", "y", "g", show_ellipse = FALSE, box_jitter = FALSE,
                    colors = "red", shapes = 16)
  expect_equal(scatter_main_points(attr(p, "grobs")$full), nrow(d))
})

test_that("grouped scatter validates active raster resolution before reading data", {
  withr::local_options(lifecycle_verbosity = "quiet")
  for (bad in list(0, Inf, NA_real_, matrix(100), structure(100, class = "encoded"), 1.5))
    expect_error(PlotScatter1(stop("data evaluated"), "x", "y", "g",
      raster = TRUE, raster.dpi = bad), "raster.dpi")
  d <- data.frame(x = 1:8, y = c(3, 1, 2, 4, 8, 6, 7, 5), g = rep(c("A", "B"), 4))
  expect_s3_class(PlotScatter1(d, "x", "y", "g", show_ellipse = FALSE,
    raster = FALSE, raster.dpi = stop("unused")), "ggplot")
})

test_that("grouped scatter styles fail before data and unused ellipse settings stay lazy", {
  for (arg in c("point_size", "point_alpha", "layout_ratio")) {
    args <- list(data = quote(stop("data evaluated")), x = "x", y = "y", group = "g")
    args[[arg]] <- if (arg == "layout_ratio") c(1, NA) else NA_real_
    expect_error(do.call("PlotScatter1", args), arg)
  }
  expect_error(PlotScatter1(stop("data evaluated"), "x", "y", "g", ellipse_level = 1), "ellipse_level")
  d <- data.frame(x = 1:6, y = 6:1, g = rep(c("a", "b"), 3))
  withr::local_options(lifecycle_verbosity = "quiet")
  expect_no_warning(PlotScatter1(d, "x", "y", "g", show_ellipse = FALSE,
    ellipse_level = stop("unused ellipse"), box_jitter = FALSE))
})

test_that("PlotScatter1 rejects ambiguous data-frame column names", {
  d <- data.frame(x = 1:4, y = 4:1, g = rep(c("a", "b"), 2), x = 5:8, check.names = FALSE)
  expect_error(PlotScatter1(d, "x", "y", "g", show_ellipse = FALSE,
    theme_use = function() stop("theme evaluated")), "unique.*column names")
  for (bad in list(matrix(1:4, 2), list(x = 1:4, y = 4:1, g = letters[1:4])))
    expect_error(PlotScatter1(bad, "x", "y", "g"), "data.frame")
})

test_that("PlotScatter1 rejects non-vector axes before theme evaluation", {
  for (col in c("x", "y")) for (bad in list(1:4 + 1i, as.list(1:4), matrix(1:4, 4))) {
    d <- data.frame(x = 1:4, y = 4:1, g = rep(c("a", "b"), 2))
    d[[col]] <- bad
    expect_error(PlotScatter1(d, "x", "y", "g", show_ellipse = FALSE,
      theme_use = function() stop("theme evaluated")), "must contain a real vector")
  }
})

test_that("PlotScatter1 validates selectors and logical controls before reading data", {
  for (arg in c("x", "y", "group")) {
    for (bad in list(NULL, character(), c("x", "y"), NA_character_, matrix("x"))) {
      args <- list(data = quote(stop("data evaluated")), x = "x", y = "y", group = "g")
      args[arg] <- list(bad)
      expect_error(do.call(PlotScatter1, args), arg)
    }
  }
  for (arg in c("show_ellipse", "show_refline", "show_regression", "show_cor",
                "box_jitter", "raster")) {
    for (bad in list(NA, 1, c(TRUE, FALSE), matrix(TRUE))) {
      args <- list(data = quote(stop("data evaluated")), x = "x", y = "y", group = "g")
      args[arg] <- list(bad)
      expect_error(do.call(PlotScatter1, args), arg)
    }
  }
})

test_that("dual-group scatter validates active annotation coordinates and sizes", {
  for (bad in list(1, c(1, NA), c(1, Inf), matrix(c(1, 2)), structure(c(1, 2), class = "encoded")))
    expect_error(PlotScatter2(stop("data evaluated"), "x", "y", "g",
      annot_text = "note", annot_pos = bad), "annot_pos")
  for (bad in list(-1, NA_real_, Inf, matrix(2)))
    expect_error(PlotScatter2(stop("data evaluated"), "x", "y", "g",
      annot_text = "note", annot_size = bad), "annot_size")
  d <- data.frame(x = 1:6, y = 6:1, g = rep(c("A", "B"), 3))
  withr::local_options(lifecycle_verbosity = "quiet")
  p <- PlotScatter2(d, "x", "y", "g", annot_text = "note", annot_pos = c(2, 4))
  expect_true("note" %in% scatter_grob_labels(patchwork::patchworkGrob(p)))
  expect_s3_class(PlotScatter2(d, "x", "y", "g", annot_pos = stop("unused"),
    annot_size = stop("unused")), "patchwork")
})

test_that("dual-group scatter styles reject invalid scalar and layout controls", {
  for (arg in c("point_size", "point_alpha", "box_width", "base_size", "layout_main", "layout_margin"))
    for (bad in list(NA_real_, Inf, matrix(1))) {
      args <- list(data = quote(stop("data evaluated")), x = "x", y = "y", group = "g")
      args[[arg]] <- bad
      expect_error(do.call("PlotScatter2", args), arg)
    }
  d <- data.frame(x = 1:6, y = 6:1, g = rep(c("a", "b"), 3))
  withr::local_options(lifecycle_verbosity = "quiet")
  expect_s3_class(PlotScatter2(d, "x", "y", "g"), "patchwork")
})

test_that("PlotScatter2 rejects ambiguous data-frame column names", {
  d <- data.frame(x = 1:4, y = 4:1, g = rep(c("a", "b"), 2), x = 5:8, check.names = FALSE)
  expect_error(PlotScatter2(d, "x", "y", "g", legend_color_pos = stop("theme evaluated")),
    "unique.*column names")
  expect_error(PlotScatter2(list(x = 1:4, y = 4:1, g = letters[1:4]), "x", "y", "g"), "data.frame")
})

test_that("PlotScatter2 rejects non-vector axes before theme evaluation", {
  for (col in c("x", "y")) for (bad in list(1:4 + 1i, as.list(1:4), matrix(1:4, 4))) {
    d <- data.frame(x = 1:4, y = 4:1, g = rep(c("a", "b"), 2))
    d[[col]] <- bad
    expect_error(PlotScatter2(d, "x", "y", "g", legend_color_pos = stop("theme evaluated")),
      "must contain a real vector")
  }
})

test_that("PlotScatter2 validates selectors and logical controls before reading data", {
  for (arg in c("x", "y", "group", "group2")) {
    for (bad in list(character(), c("x", "y"), NA_character_, matrix("x"))) {
      args <- list(data = quote(stop("data evaluated")), x = "x", y = "y", group = "g")
      args[arg] <- list(bad)
      expect_error(do.call(PlotScatter2, args), arg)
    }
  }
  for (arg in c("show_ellipse", "show_regression", "show_cor", "x_top")) {
    for (bad in list(NA, 1, c(TRUE, FALSE), matrix(TRUE))) {
      args <- list(data = quote(stop("data evaluated")), x = "x", y = "y", group = "g")
      args[arg] <- list(bad)
      expect_error(do.call(PlotScatter2, args), arg)
    }
  }
})

test_that("paired scatter validates rendered dimensions before statistics", {
  for (arg in c("point_size", "point_stroke", "p_size", "cor_size", "median_label_size",
                "inset_angle", "inset_vp_width", "inset_vp_height")) {
    args <- list(data = quote(stop("data evaluated")))
    args[[arg]] <- NA_real_
    expect_error(do.call("PlotScatter3", args), arg)
  }
  for (bad in list(structure(30, class = "encoded_number"), 2^31))
    expect_error(PlotScatter3(stop("data evaluated"), hist_bins = bad), "hist_bins")
})

test_that("paired scatter rejects ambiguous input column names before tests", {
  d <- data.frame(Control = 1:8, Treat = 2:9, group = rep(c("NS", "S"), 4),
    Control = 11:18, check.names = FALSE)
  expect_error(PlotScatter3(d, theme_use = function() stop("theme evaluated")), "unique.*column names")
})

test_that("PlotScatter3 validates paired controls before evaluating data or devices", {
  for (arg in c("x", "y", "group")) {
    for (bad in list(NULL, character(), c("x", "y"), NA_character_, matrix("x"))) {
      args <- list(data = quote(stop("data evaluated")))
      args[arg] <- list(bad)
      expect_error(do.call(PlotScatter3, args), arg)
    }
  }
  for (bad in list(NA, 1, c(TRUE, FALSE), matrix(TRUE))) {
    expect_error(PlotScatter3(stop("data evaluated"), show_refline = bad), "show_refline")
  }
  for (bad in list(0, -1, 1.5, Inf, NA_real_, matrix(2))) {
    expect_error(PlotScatter3(stop("data evaluated"), hist_bins = bad), "hist_bins")
  }
  calls <- 0L
  testthat::local_mocked_bindings(pdf = function(...) {
    calls <<- calls + 1L
    stop("device opened")
  }, .package = "grDevices")
  for (bad in list(matrix(1:8, 8), 1:8 + 1i, as.list(1:8))) {
    data <- scatter3_integer_pairs()
    data$Control <- bad
    expect_no_warning(expect_error(PlotScatter3(data), "Control"))
  }
  expect_identical(calls, 0L)
})

test_that("PlotScatter3 retains differences beyond the integer range", {
  data <- scatter3_integer_pairs()
  before <- serialize(data, NULL)
  differences <- as.double(data$Treat) - as.double(data$Control)
  expect_no_warning(p <- scatter3_capture_inset(
    data, test_method = "none", cor_method = "none"
  ))
  built <- ggplot2::ggplot_build(p$inset)
  expect_equal(sum(built$data[[1]]$count), nrow(data))
  expect_equal(built$data[[2]]$x, stats::median(differences))
  expect_equal(rlang::eval_tidy(p$inset$mapping$x, data = p$inset$data), differences)
  expect_identical(serialize(data, NULL), before)

  for (direction in c(-1L, 1L)) {
    data$Control <- direction * (-2000000000L + 0:7)
    data$Treat <- direction * (2000000000L - 0:7)
    expect_no_warning(p <- scatter3_capture_inset(
      data, test_method = "none", cor_method = "none"
    ))
    built <- ggplot2::ggplot_build(p$inset)
    expect_equal(sum(built$data[[1]]$count), nrow(data))
    expect_equal(built$data[[2]]$x,
                 stats::median(as.double(data$Treat) - as.double(data$Control)))
  }
})

test_that("PlotScatter3 paired tests agree with double precision reference tests", {
  data <- scatter3_integer_pairs()
  for (method in c("wilcox", "t.test")) {
    test_fn <- if (method == "wilcox") stats::wilcox.test else stats::t.test
    expected <- test_fn(as.double(data$Control), as.double(data$Treat),
                        paired = TRUE, alternative = "two.sided")
    expect_no_warning(p <- scatter3_capture_inset(
      data, test_method = method, cor_method = "none", show_refline = FALSE
    ))
    label <- ggplot2::ggplot_build(p$main)$data[[2]]$label
    expect_equal(label, paste0("p = ", format.pval(expected$p.value, digits = 2)))
  }
})

test_that("PlotScatter3 paired tests omit missing observations pairwise", {
  data <- data.frame(Control = c(1L, 2L, NA_integer_, 4L, 5L, 6L, 7L),
                     Treat = c(2L, 6L, 10L, NA_integer_, 10L, 12L, 20L),
                     group = rep(c("NS", "S"), length.out = 7))
  complete <- stats::complete.cases(data[c("Control", "Treat")])
  for (method in c("wilcox", "t.test")) {
    test_fn <- if (method == "wilcox") stats::wilcox.test else stats::t.test
    expected <- test_fn(data$Control[complete], data$Treat[complete], paired = TRUE)
    p <- scatter3_capture_inset(data, test_method = method, cor_method = "none",
                                show_refline = FALSE)
    label <- ggplot2::ggplot_build(p$main)$data[[2]]$label
    expect_equal(label, paste0("p = ", format.pval(expected$p.value, digits = 2)))
  }
})

test_that("PlotScatter3 draws every paired difference with coarse histogram bins", {
  data <- data.frame(
    Control = seq_len(8),
    Treat = seq_len(8) + c(-3, -2, -1, 0, 1, 2, 2.5, 4),
    group = rep(c("NS", "S"), 4)
  )
  for (bins in c(1L, 2L, 5L, 30L)) {
    p <- scatter3_capture_inset(data, test_method = "none", cor_method = "none",
                                hist_bins = bins)
    built <- ggplot2::ggplot_build(p$inset)
    histogram <- built$data[[1]]
    visible <- is.finite(histogram$xmin) & is.finite(histogram$xmax)
    expect_equal(sum(histogram$count[visible]), nrow(data))
    expect_equal(as.vector(tapply(histogram$count[visible], histogram$group[visible], sum)),
                 rep(4, 2))
    expect_equal(built$data[[2]]$x, 0.5)
    expect_equal(built$data[[3]]$label, 0.5)
    expect_no_warning(ggplot2::ggplotGrob(p$inset))
  }
})

test_that("PlotScatter3 draws rotated insets without clipping warnings", {
  grDevices::pdf(NULL)
  withr::defer(grDevices::dev.off())
  data <- data.frame(Control = -3:4, Treat = c(-2, 0, -0.5, 2, 4, 2.5, 6, 8),
                     group = rep(c("NS", "S"), 4))
  for (angle in c(0, -45, 30)) {
    expect_no_warning(p <- PlotScatter3(
      data, test_method = "none", cor_method = "none", inset_angle = angle,
      theme_use = ggplot2::theme_classic
    ))
    expect_no_warning(grid::grid.draw(patchwork::patchworkGrob(p)))
  }
})

test_that("PlotScatter3 preserves scale warnings and statistics when ranges exclude data", {
  grDevices::pdf(NULL)
  withr::defer(grDevices::dev.off())
  data <- data.frame(Control = -3:4, Treat = c(-2, 0, -0.5, 2, 4, 2.5, 6, 8),
                     group = rep(c("NS", "S"), 4))
  warnings <- character()
  withCallingHandlers({
    p <- PlotScatter3(data, test_method = "t.test", cor_method = "none",
                      show_refline = FALSE, axis_limits = c(-1, 1),
                      hist_x_limits = c(-1, 1), theme_use = ggplot2::theme_classic)
    grob <- patchwork::patchworkGrob(p)
    grid::grid.draw(grob)
  }, warning = function(w) {
    warnings <<- c(warnings, conditionMessage(w))
    invokeRestart("muffleWarning")
  })
  for (layer in c("stat_bin", "geom_point", "geom_segment", "geom_text")) {
    expect_match(paste(warnings, collapse = " "), layer)
  }
  expect_length(grep("cannot clip", warnings), 0L)
  expect_equal(scatter_main_points(grob), 1)
  expected <- stats::t.test(data$Control, data$Treat, paired = TRUE)
  label <- ggplot2::ggplot_build(p[[1]])$data[[2]]$label
  expect_equal(label, paste0("p = ", format.pval(expected$p.value, digits = 2)))
})

test_that("PlotScatter3 computed differences are independent of similarly named columns", {
  data <- scatter3_integer_pairs()
  data$diff_values <- NA_real_
  data$x_values <- 0
  data$y_values <- 1
  p <- scatter3_capture_inset(data, test_method = "none", cor_method = "none")
  differences <- as.double(data$Treat) - as.double(data$Control)
  expect_equal(rlang::eval_tidy(p$inset$mapping$x, data = p$inset$data), differences)
  expect_equal(sum(ggplot2::ggplot_build(p$inset)$data[[1]]$count), nrow(data))
})

test_that("PlotScatter3 derives automatic histogram limits from paired differences", {
  withr::local_options(lifecycle_verbosity = "quiet")
  inset <- NULL
  testthat::local_mocked_bindings(ggplotGrob = function(x, ...) {
    inset <<- x
    grid::nullGrob()
  }, .package = "ggplot2")
  for (offset in c(10, -20)) {
    data <- data.frame(Control = offset + 0:5,
                       Treat = offset + c(1, 3, 4, 4, 6, 8),
                       group = rep(c("NS", "S"), 3))
    PlotScatter3(data, test_method = "none", cor_method = "none")
    histogram <- ggplot2::ggplot_build(inset)$data[[1]]
    expect_equal(sum(histogram$count), 6)
    expect_lte(inset$scales$get_scales("x")$limits[1], 1)
    expect_gte(inset$scales$get_scales("x")$limits[2], 3)
  }
  data$Treat <- data$Control + 2
  PlotScatter3(data, test_method = "none", cor_method = "none")
  expect_equal(sum(ggplot2::ggplot_build(inset)$data[[1]]$count), 6)
  expect_gt(diff(inset$scales$get_scales("x")$limits), 0)
  data$Treat <- data$Control
  PlotScatter3(data, test_method = "none", cor_method = "none")
  expect_equal(sum(ggplot2::ggplot_build(inset)$data[[1]]$count), 6)
  expect_gt(diff(inset$scales$get_scales("x")$limits), 0)
  PlotScatter3(data, test_method = "none", cor_method = "none", hist_x_limits = c(-2, 4))
  expect_identical(inset$scales$get_scales("x")$limits, c(-2, 4))
})

test_that("PlotScatter3 preserves axes and statistics when grouping uses an axis", {
  data <- data.frame(Control = rep(c(10, 30), 6),
                     Treat = rep(c(100, 200), each = 6),
                     .scatter3_group = -seq_len(12), .scatter3_group.1 = seq_len(12))
  before <- serialize(data, NULL)
  cases <- list(
    list(x = "Control", y = "Treat", group = "Control"),
    list(x = "Control", y = "Treat", group = "Treat"),
    list(x = c(axis = "Control"), y = "Treat", group = "Control",
         group_levels = c(30, 10))
  )
  for (case in cases) {
    p <- do.call(scatter3_capture_inset, c(list(data = data), case,
      list(test_method = "t.test", show_refline = FALSE)))
    main <- ggplot2::ggplot_build(p$main)$data
    inset <- ggplot2::ggplot_build(p$inset)$data
    differences <- data$Treat - data$Control
    expected_test <- stats::t.test(data$Control, data$Treat, paired = TRUE)
    expected_cor <- stats::cor.test(data$Control, data$Treat)
    levels <- if (is.null(case$group_levels)) unique(data[[case$group]]) else case$group_levels
    expect_equal(main[[1]]$x, data$Control)
    expect_equal(main[[1]]$y, data$Treat)
    expect_identical(main[[1]]$fill,
                     c("#FFFFFF10", "#f71d53")[match(data[[case$group]], levels)])
    expect_equal(main[[2]]$label,
                 paste0("p = ", format.pval(expected_test$p.value, digits = 2)))
    expect_match(main[[3]]$label,
                 paste0("r = ", round(expected_cor$estimate, 3), ","), fixed = TRUE)
    expect_equal(rlang::eval_tidy(p$inset$mapping$x, data = p$inset$data), differences)
    expect_equal(sum(inset[[1]]$count), nrow(data))
    expect_equal(inset[[2]]$x, stats::median(differences))
    expect_identical(serialize(data, NULL), before)
  }
})

test_that("PlotScatter3 supports a column named .data in every plotting role", {
  data <- data.frame(Control = rep(c(10, 30), 6),
                     Treat = rep(c(100, 200), each = 6),
                     group = rep(c("NS", "S"), 6),
                     .scatter3_data = -seq_len(12), .scatter3_data.1 = seq_len(12))
  for (role in c("x", "y", "group")) {
    columns <- c(x = "Control", y = "Treat", group = "group")
    renamed <- data
    names(renamed)[match(columns[[role]], names(renamed))] <- ".data"
    columns[[role]] <- ".data"
    before <- serialize(renamed, NULL)
    p <- do.call(scatter3_capture_inset, c(list(data = renamed), as.list(columns),
      list(test_method = "t.test", show_refline = FALSE)))
    main <- ggplot2::ggplot_build(p$main)$data
    inset <- ggplot2::ggplot_build(p$inset)$data
    expected_test <- stats::t.test(data$Control, data$Treat, paired = TRUE)
    expect_equal(main[[1]]$x, data$Control)
    expect_equal(main[[1]]$y, data$Treat)
    expect_identical(main[[1]]$fill, rep(c("#FFFFFF10", "#f71d53"), 6))
    expect_equal(main[[2]]$label,
                 paste0("p = ", format.pval(expected_test$p.value, digits = 2)))
    expect_match(main[[3]]$label, "r = 0,", fixed = TRUE)
    expect_equal(sum(inset[[1]]$count), nrow(data))
    expect_equal(inset[[2]]$x, stats::median(data$Treat - data$Control))
    expect_identical(serialize(renamed, NULL), before)
  }
})

test_that("PlotScatter3 preserves a .data axis that is also its grouping column", {
  data <- data.frame(.data = rep(c(10, 30), 6),
                     Treat = rep(c(100, 200), each = 6),
                     .scatter3_data = -seq_len(12), .scatter3_data.1 = seq_len(12),
                     .scatter3_group = seq_len(12), .scatter3_group.1 = -seq_len(12))
  before <- serialize(data, NULL)
  for (y in c("Treat", ".data")) {
    p <- scatter3_capture_inset(data, ".data", y, ".data",
                                test_method = "none", show_refline = FALSE)
    main <- ggplot2::ggplot_build(p$main)$data
    inset <- ggplot2::ggplot_build(p$inset)$data
    expect_equal(main[[1]]$x, data[[".data"]])
    expect_equal(main[[1]]$y, data[[y]])
    expect_match(main[[2]]$label, if (y == ".data") "r = 1," else "r = 0,", fixed = TRUE)
    expect_equal(sum(inset[[1]]$count), nrow(data))
    expect_equal(inset[[2]]$x, stats::median(data[[y]] - data[[".data"]]))
    expect_identical(serialize(data, NULL), before)
  }
})

scatter1_capture_panels <- function(...) {
  panels <- list()
  main <- NULL
  ggplot_grob <- ggplot2::ggplotGrob
  ggplot_build <- ggplot2::ggplot_build
  plot <- testthat::with_mocked_bindings(
    PlotScatter1(...),
    ggplot_build = function(plot, ...) {
      if (is.null(main)) main <<- plot
      ggplot_build(plot, ...)
    },
    ggplotGrob = function(x, ...) {
      panels[[length(panels) + 1L]] <<- x
      ggplot_grob(x, ...)
    }, .package = "ggplot2"
  )
  names(panels) <- c("top", "annotation", "right")
  list(plot = plot, panels = c(panels[1:2], list(main = main), panels[3L]))
}

test_that("custom scatter annotations skip unused correlation tests", {
  local_mocked_bindings(cor.test = function(...) stop("unused correlation"), .package = "stats")
  d <- data.frame(x = 1:8, y = (1:8)^2, g = rep(c("A", "B"), 4))
  withr::local_options(lifecycle_verbosity = "quiet")
  p <- scatter1_capture_panels(d, "x", "y", "g", show_cor = TRUE,
    annot_text = "Custom result", show_ellipse = FALSE, box_jitter = FALSE)
  expect_true(any(vapply(p$panels, function(x) any(vapply(x$layers, function(l)
    identical(l$aes_params$label, "Custom result"), logical(1))), logical(1))))
})

test_that("PlotScatter1 preserves numeric axes that are also grouping columns", {
  data <- data.frame(x = rep(c(10, 30), 6), y = rep(c(100, 200), each = 6))
  before <- serialize(data, NULL)
  cases <- list(
    list(x = "x", y = "y", group = "x"),
    list(x = "x", y = "y", group = "y"),
    list(x = "x", y = "x", group = "x"),
    list(x = c(axis = "x"), y = "y", group = "x")
  )
  for (case in cases) {
    p <- do.call(scatter1_capture_panels, c(list(data = data), case,
      list(show_ellipse = FALSE, show_refline = FALSE, box_jitter = FALSE)))
    points <- ggplot2::ggplot_build(p$panels$main)$data[[1]]
    expect_equal(points$x, data[[case$x]])
    expect_equal(points$y, data[[case$y]])
    expect_equal(unname(p$panels$main$labels$x), unname(case$x))
    expect_equal(unname(p$panels$main$labels$y), unname(case$y))
    expect_identical(serialize(data, NULL), before)
    expect_s3_class(p$plot, "ggplot")
  }
})

test_that("PlotScatter1 avoids collisions with internal grouping columns", {
  data <- data.frame(x = rep(c(10, 30), 6), y = rep(c(100, 200), each = 6),
                     .scatter1_group = -seq_len(12), .scatter1_group.1 = seq_len(12),
                     .scatter1_data = seq_len(12), .scatter1_data.1 = -seq_len(12))
  for (input in list(data, tibble::as_tibble(data))) {
    before <- serialize(input, NULL)
    for (group in c("x", "y")) {
      p <- scatter1_capture_panels(input, "x", "y", group,
        show_ellipse = FALSE, show_refline = FALSE, box_jitter = FALSE)
      points <- ggplot2::ggplot_build(p$panels$main)$data[[1]]
      expect_equal(points$x, input$x)
      expect_equal(points$y, input$y)
      for (panel in p$panels[c("top", "main", "right")]) {
        for (col in names(input)) expect_identical(panel$data[[col]], input[[col]])
      }
      expect_identical(serialize(input, NULL), before)
    }
  }
})

test_that("PlotScatter1 supports a shared axis and group named .data", {
  data <- data.frame(x = rep(c(10, 30), 6), y = rep(c(100, 200), each = 6),
                     .scatter1_group = -seq_len(12), .scatter1_group.1 = seq_len(12),
                     .scatter1_data = seq_len(12), .scatter1_data.1 = -seq_len(12))
  for (axis in c("x", "y")) {
    input <- data
    names(input)[match(axis, names(input))] <- ".data"
    axes <- c(x = "x", y = "y")
    axes[[axis]] <- ".data"
    before <- serialize(input, NULL)
    p <- scatter1_capture_panels(input, axes[["x"]], axes[["y"]], ".data",
      show_ellipse = FALSE, show_refline = FALSE, box_jitter = FALSE)
    points <- ggplot2::ggplot_build(p$panels$main)$data[[1]]
    expect_equal(points$x, data$x)
    expect_equal(points$y, data$y)
    expect_equal(p$panels$main$labels$x, axes[["x"]])
    expect_equal(p$panels$main$labels$y, axes[["y"]])
    expect_identical(serialize(input, NULL), before)
  }
})

test_that("PlotScatter1 respects group order and mappings on shared numeric axes", {
  data <- data.frame(x = rep(c(30, 10), 6), y = rep(c(100, 200), each = 6))
  cases <- list(
    list(group = "x", levels = NULL, order = c("30", "10")),
    list(group = "x", levels = c(10, 30), order = c("10", "30")),
    list(group = "y", levels = c(200, 100), order = c("200", "100")),
    list(group = "x", levels = c(10, 30), order = c("10", "30"), named = TRUE)
  )
  for (case in cases) {
    colors <- c("#112233", "#445566")
    shapes <- c(16, 17)
    if (isTRUE(case$named)) {
      names(colors) <- names(shapes) <- rev(case$order)
    }
    p <- scatter1_capture_panels(data, "x", "y", case$group,
      group_levels = case$levels, colors = colors, shapes = shapes,
      show_ellipse = FALSE, show_refline = FALSE, box_jitter = FALSE,
      legend_theme = ggplot2::theme(legend.title = ggplot2::element_text()))
    main <- ggplot2::ggplot_build(p$panels$main)
    groups <- factor(data[[case$group]], levels = case$order)
    indices <- if (isTRUE(case$named)) match(as.character(groups), names(colors)) else
      as.integer(groups)
    expect_identical(main$data[[1]]$colour, unname(colors[indices]))
    expect_identical(main$data[[1]]$shape, unname(shapes[indices]))
    expect_equal(main$data[[1]]$x, data$x)
    expect_equal(main$data[[1]]$y, data$y)
    expect_equal(main$plot$scales$get_scales("colour")$get_labels(), case$order)
    expect_equal(p$panels$main$labels$colour, case$group)
    expect_equal(p$panels$main$labels$shape, case$group)
    for (panel in c("top", "right")) {
      boxes <- ggplot2::ggplot_build(p$panels[[panel]])$data[[1]]
      values <- if (panel == "top") data$x else data$y
      medians <- vapply(split(values, groups), stats::median, numeric(1L))
      expect_equal(boxes$middle, unname(medians))
      expect_identical(boxes$fill, unname(if (isTRUE(case$named))
        colors[match(case$order, names(colors))] else colors))
    }
  }
})

test_that("PlotScatter1 preserves factor ordering when grouping a separate column", {
  data <- data.frame(x = 1:12, y = 12:1,
                     g = factor(rep(c("a", "b"), 6), levels = c("b", "a")))
  before <- serialize(data, NULL)
  for (levels in list(NULL, c("a", "b"))) {
    p <- scatter1_capture_panels(data, "x", "y", "g", group_levels = levels,
      show_ellipse = FALSE, show_refline = FALSE, box_jitter = FALSE)
    main <- ggplot2::ggplot_build(p$panels$main)
    expected <- if (is.null(levels)) c("b", "a") else levels
    expect_equal(main$plot$scales$get_scales("colour")$get_labels(), expected)
    expect_equal(main$data[[1]]$x, data$x)
    expect_equal(main$data[[1]]$y, data$y)
    expect_identical(serialize(data, NULL), before)
  }
})

test_that("PlotScatter1 uses original shared axis values for regression and correlation", {
  data <- data.frame(x = c(10, 11, 14, 17, 19, 21, 26, 31, 34, 38, 42, 50))
  data$y <- 3 * data$x + c(5, -4, 3, -2, 7, -1, 0, -5, 4, 2, 6, -3)
  before <- serialize(data, NULL)
  cases <- list(
    list(y = "y", group = "x", method = "pearson", regression = "lm"),
    list(y = "y", group = "y", method = "spearman", regression = "loess"),
    list(y = "x", group = "x", method = "pearson", regression = "lm")
  )
  for (case in cases) {
    p <- scatter1_capture_panels(data, "x", case$y, case$group,
      show_ellipse = FALSE, show_refline = FALSE, box_jitter = FALSE,
      show_cor = TRUE, cor_method = case$method,
      show_regression = TRUE, reg_method = case$regression)
    main <- ggplot2::ggplot_build(p$panels$main)
    reference_data <- data.frame(x = data$x, y = data[[case$y]])
    reference <- ggplot2::ggplot_build(
      ggplot2::ggplot(reference_data, ggplot2::aes(x = x, y = y)) +
        ggplot2::geom_smooth(method = case$regression, formula = y ~ x, se = FALSE)
    )$data[[1]]
    expect_equal(main$data[[2]][c("x", "y")], reference[c("x", "y")])
    correlation <- stats::cor.test(data$x, data[[case$y]], method = case$method)
    coefficient <- if (case$method == "spearman") "rho" else "r"
    expected <- sprintf("%s:\n%s = %.3f\np = %s", tools::toTitleCase(case$method),
      coefficient, correlation$estimate, format(correlation$p.value, digits = 3, scientific = TRUE))
    annotation <- ggplot2::ggplot_build(p$panels$annotation)$data[[1]]$label
    expect_equal(annotation, expected)
    expect_identical(serialize(data, NULL), before)
  }
})

test_that("PlotScatter1 uses numeric shared axes in every marginal geometry", {
  data <- data.frame(x = rep(c(10, 30), 6), y = rep(c(100, 200), each = 6))
  for (group in c("x", "y")) {
    reference_data <- data
    reference_data$g <- factor(data[[group]], levels = unique(data[[group]]))
    for (mtype in c("boxplot", "violin", "violin_box")) {
      p <- scatter1_capture_panels(data, "x", "y", group, marginal_type = mtype,
        show_ellipse = FALSE, show_refline = FALSE,
        xlim = c(5, 35), ylim = c(90, 210))
      main <- ggplot2::ggplot_build(p$panels$main)$layout$panel_params[[1]]
      top <- ggplot2::ggplot_build(p$panels$top)
      right <- ggplot2::ggplot_build(p$panels$right)
      expect_equal(main$x.range, c(5, 35))
      expect_equal(main$y.range, c(90, 210))
      expect_equal(top$layout$panel_params[[1]]$x.range, main$x.range)
      expect_equal(right$layout$panel_params[[1]]$y.range, main$y.range)
      for (panel in c("top", "right")) {
        values <- if (panel == "top") "x" else "y"
        reference <- ggplot2::ggplot(reference_data,
          ggplot2::aes(x = g, y = .data[[values]], fill = g))
        if (mtype == "boxplot") {
          reference <- reference + ggplot2::geom_boxplot()
          columns <- c("lower", "middle", "upper", "ymin", "ymax")
        } else {
          reference <- reference + ggplot2::geom_violin(trim = FALSE, scale = "width")
          columns <- c("y", "density", "scaled", "count")
        }
        expected <- ggplot2::ggplot_build(reference)$data[[1]]
        actual <- ggplot2::ggplot_build(p$panels[[panel]])$data[[1]]
        expect_equal(actual[columns], expected[columns])
      }
      expect_equal(scatter_main_points(attr(p$plot, "grobs")$full), 3 * nrow(data))
      expect_no_warning(grid::grid.draw(attr(p$plot, "grobs")$full))
    }
  }
})

test_that("PlotScatter1 raster backends preserve shared axis coordinates", {
  skip_if_not_installed("scattermore")
  skip_if_not_installed("ggrastr")
  data <- data.frame(x = rep(c(10, 30), 6), y = rep(c(100, 200), each = 6))
  for (method in c("scattermore", "ggrastr")) {
    p <- scatter1_capture_panels(data, "x", "y", "x", raster = TRUE,
      raster_method = method, raster.dpi = 64,
      show_ellipse = FALSE, show_refline = FALSE, box_jitter = FALSE)
    points <- ggplot2::ggplot_build(p$panels$main)$data[[1]]
    expect_equal(points$x, data$x)
    expect_equal(points$y, data$y)
    expect_no_warning(grid::grid.draw(attr(p$plot, "grobs")$full))
  }
})

test_that("PlotScatter1 requires explicit mappings beyond twelve groups", {
  data <- data.frame(x = 1:26, y = rep(1:2, 13), g = rep(letters[1:13], each = 2))
  draw <- function(...) PlotScatter1(data, "x", "y", "g", show_ellipse = FALSE,
                                     box_jitter = FALSE, ...)
  expect_error(draw(), "12.*colors.*shapes")
  expect_error(draw(colors = grDevices::hcl.colors(13)), "12.*shapes")
  expect_error(draw(shapes = rep(16, 13)), "12.*colors")
  p <- draw(colors = grDevices::hcl.colors(13), shapes = rep(16, 13))
  expect_equal(scatter_main_points(attr(p, "grobs")$full), 26)
  recycled <- draw(colors = "red", shapes = 16)
  expect_equal(scatter_main_points(attr(recycled, "grobs")$full), 26)
  boundary <- PlotScatter1(data[1:24, ], "x", "y", "g", show_ellipse = FALSE,
                           box_jitter = FALSE)
  expect_equal(scatter_main_points(attr(boundary, "grobs")$full), 24)
})

test_that("PlotScatter2 requires explicit mappings beyond its default capacities", {
  data <- data.frame(x = 1:26, y = rep(1:2, 13), g = rep(letters[1:13], each = 2))
  expect_error(PlotScatter2(data, "x", "y", "g"), "12.*colors")
  p <- PlotScatter2(data, "x", "y", "g", colors = grDevices::hcl.colors(13))
  points <- ggplot2::ggplot_build(p[[1]])$data[[1]]
  expect_equal(nrow(points), 26L)
  expect_false(anyNA(points$colour))

  data <- data.frame(x = 1:14, y = rep(1:2, 7), g = "a",
                     h = rep(letters[1:7], each = 2))
  draw <- function(...) PlotScatter2(data, "x", "y", "g", group2 = "h", ...)
  shapes <- stats::setNames(rep(16, 7), letters[1:7])
  fills <- stats::setNames(grDevices::hcl.colors(7), letters[1:7])
  expect_error(draw(), "6.*shapes.*fill_colors_shape")
  expect_error(draw(shapes = shapes), "6.*fill_colors_shape")
  expect_error(draw(fill_colors_shape = fills), "6.*shapes")
  p <- draw(shapes = shapes, fill_colors_shape = fills)
  points <- ggplot2::ggplot_build(p[[1]])$data[[1]]
  expect_equal(nrow(points), 14L)
  expect_false(anyNA(points$shape))
  boundary <- PlotScatter2(data[1:12, ], "x", "y", "g", group2 = "h")
  expect_false(anyNA(ggplot2::ggplot_build(boundary[[1]])$data[[1]]$shape))
})

test_that("PlotScatter2 rejects incomplete explicit mappings", {
  data <- data.frame(x = 1:9, y = 9:1,
                     g = rep(c("b", "a", "c"), each = 3),
                     h = rep(c("Y", "X", "Z"), each = 3))
  draw <- function(...) PlotScatter2(data, "x", "y", "g", group2 = "h", ...)
  mappings <- list(
    colors = c(b = "red", c = "blue", unused = "black"),
    shapes = c(Y = 17, Z = 15, unused = 16),
    fill_colors_shape = c(Y = "gold", Z = "green", unused = "black")
  )
  missing <- c(colors = "a", shapes = "X", fill_colors_shape = "X")
  for (arg in names(mappings)) {
    message <- tryCatch({
      do.call(draw, stats::setNames(list(mappings[[arg]]), arg))
      NULL
    }, error = conditionMessage)
    expect_identical(message, sprintf("'%s' is missing mappings for: %s.",
                                      arg, missing[[arg]]))

    message <- tryCatch({
      do.call(draw, stats::setNames(list(unname(mappings[[arg]][1:2])), arg))
      NULL
    }, error = conditionMessage)
    expect_identical(message, sprintf(
      "'%s' must supply at least 3 values, one for each observed group level.", arg
    ))
  }
})

test_that("PlotScatter2 matches complete named mappings by level", {
  data <- data.frame(x = 1:9, y = 9:1,
                     g = factor(rep(c("b", "a", "c"), each = 3),
                                levels = c("unused", "c", "a", "b")),
                     h = rep(c("Y", "X", "Z"), each = 3))
  colors <- c(c = "#336699", a = "#993333", b = "#339933", extra = "black")
  shapes <- c(Z = 15, X = 18, Y = 17, extra = 16)
  fills <- c(X = "#999933", Z = "#993399", Y = "#339999", extra = "white")
  p <- PlotScatter2(data, "x", "y", "g", group2 = "h", colors = colors,
                    shapes = shapes, fill_colors_shape = fills)
  points <- ggplot2::ggplot_build(p[[1]])$data[[1]]
  expect_identical(points$colour, unname(colors[as.character(data$g)]))
  expect_identical(points$shape, unname(shapes[data$h]))
  for (panel in c(2, 4)) {
    boxes <- ggplot2::ggplot_build(p[[panel]])$data[[1]]
    expect_identical(boxes$fill, unname(colors[c("b", "a", "c")]))
  }
  for (panel in c(3, 5)) {
    boxes <- ggplot2::ggplot_build(p[[panel]])$data[[1]]
    expect_identical(boxes$fill, unname(fills[c("Y", "X", "Z")]))
  }
})

test_that("PlotScatter2 matches unnamed mappings in order of first appearance", {
  data <- data.frame(x = 1:9, y = 9:1,
                     g = rep(c("b", "a", "c"), each = 3),
                     h = rep(c("Y", "X", "Z"), each = 3))
  colors <- c("#336699", "#993333", "#339933", "black")
  shapes <- c(17, 18, 15, 16)
  fills <- c("#999933", "#993399", "#339999", "white")
  p <- PlotScatter2(data, "x", "y", "g", group2 = "h", colors = colors,
                    shapes = shapes, fill_colors_shape = fills)
  points <- ggplot2::ggplot_build(p[[1]])$data[[1]]
  expect_identical(points$colour, rep(colors[1:3], each = 3))
  expect_identical(points$shape, rep(shapes[1:3], each = 3))
  for (panel in c(2, 4)) {
    boxes <- ggplot2::ggplot_build(p[[panel]])$data[[1]]
    expect_identical(boxes$fill, colors[1:3])
  }
  for (panel in c(3, 5)) {
    boxes <- ggplot2::ggplot_build(p[[panel]])$data[[1]]
    expect_identical(boxes$fill, fills[1:3])
  }
})

test_that("PlotScatter2 labels shape fills from unnamed mappings", {
  data <- data.frame(x = 1:9, y = 9:1,
                     g = rep(c("b", "a", "c"), each = 3),
                     h = rep(c("Y", "X", "Z"), each = 3))
  p <- PlotScatter2(data, "x", "y", "g", group2 = "h",
                    fill_colors_shape = c("gold", "green", "blue"))
  labels <- scatter_grob_labels(ggplot2::ggplotGrob(p[[6]]))
  expect_setequal(intersect(labels, c("Y", "X", "Z")), c("Y", "X", "Z"))
})

test_that("PlotScatter2 honors colour legend positions with and without shapes", {
  data <- data.frame(x = 1:12, y = 12:1, g = rep(c("a", "b"), 6),
                     h = rep(c("X", "Y"), each = 6))
  cases <- list(
    list(group2 = NULL, color = "right", shape = "none"),
    list(group2 = NULL, color = "bottom", shape = "none"),
    list(group2 = "h", color = "right", shape = c(0.15, 0.15)),
    list(group2 = "h", color = "left", shape = "none"),
    list(group2 = "h", color = "top", shape = "bottom"),
    list(group2 = "h", color = "none", shape = "right")
  )
  for (case in cases) {
    p <- PlotScatter2(data, "x", "y", "g", group2 = case$group2,
                      legend_color_pos = case$color, legend_shape_pos = case$shape)
    grob <- ggplot2::ggplotGrob(p[[1]])
    if (case$color != "none") {
      color_box <- grob$grobs[[which(grob$layout$name ==
                                      paste0("guide-box-", case$color))]]
      expect_setequal(intersect(scatter_grob_labels(color_box), c("g", "h")), "g")
    } else {
      expect_equal(sum(scatter_grob_labels(grob) == "g"), 0L)
    }
    if (!is.null(case$group2) && !identical(case$shape, "none")) {
      shape_position <- if (is.numeric(case$shape)) "inside" else case$shape
      shape_box <- grob$grobs[[which(grob$layout$name ==
                                      paste0("guide-box-", shape_position))]]
      expect_setequal(intersect(scatter_grob_labels(shape_box), c("g", "h")), "h")
    } else {
      expect_equal(sum(scatter_grob_labels(grob) == "h"), 0L)
    }
  }
})

test_that("PlotScatter2 retains both fill legends without gridExtra", {
  no_grid_env <- new.env(parent = environment(PlotScatter2))
  no_grid_env$requireNamespace <- function(package, ...) {
    if (identical(package, "gridExtra")) FALSE else base::requireNamespace(package, ...)
  }
  draw <- PlotScatter2
  environment(draw) <- no_grid_env
  legend <- .make_scatter2_legend
  environment(legend) <- no_grid_env
  no_grid_env$.make_scatter2_legend <- legend
  data <- data.frame(x = 1:12, y = 12:1, g = rep(c("a", "b"), 6),
                     h = rep(c("X", "Y"), each = 6))
  p <- draw(data, "x", "y", "g", group2 = "h")
  legend_grob <- ggplot2::ggplotGrob(p[[6]])
  expected <- c("g", "h", "a", "b", "X", "Y")
  expect_setequal(intersect(scatter_grob_labels(legend_grob), expected), expected)
  grid::grid.draw(legend_grob)
})

test_that("PlotScatter2 groups ellipses by colour independently of point shapes", {
  set.seed(42)
  data <- data.frame(x = rnorm(40), y = rnorm(40),
                     g = rep(c("a", "b"), each = 20), h = rep(c("X", "Y"), 20))
  single <- PlotScatter2(data, "x", "y", "g", show_ellipse = TRUE)
  dual <- PlotScatter2(data, "x", "y", "g", group2 = "h", show_ellipse = TRUE)
  single_ellipse <- ggplot2::ggplot_build(single[[1]])$data[[2]]
  dual_ellipse <- ggplot2::ggplot_build(dual[[1]])$data[[2]]
  expect_length(unique(dual_ellipse$group), 2L)
  expect_equal(dual_ellipse[c("x", "y", "colour")],
               single_ellipse[c("x", "y", "colour")])
})

test_that("PlotScatter2 aligns marginal numeric ranges with the main panel", {
  set.seed(42)
  data <- data.frame(x = rnorm(40), y = rnorm(40),
                     g = rep(c("a", "b"), each = 20), h = rep(c("X", "Y"), 20))
  cases <- list(
    list(),
    list(group2 = "h", show_ellipse = TRUE, x_top = FALSE),
    list(group2 = "h", annot_text = "Note", annot_pos = c(8, -8))
  )
  for (mtype in c("boxplot", "violin", "violin_box")) {
    for (case in cases) {
      p <- do.call(PlotScatter2, c(list(data, "x", "y", "g", marginal_type = mtype),
                                  case))
      main <- ggplot2::ggplot_build(p[[1]])$layout$panel_params[[1]]
      n_groups <- if (is.null(case$group2)) 1L else 2L
      for (i in seq_len(n_groups)) {
        right <- ggplot2::ggplot_build(p[[i + 1L]])$layout$panel_params[[1]]
        bottom <- ggplot2::ggplot_build(p[[i + n_groups + 1L]])$layout$panel_params[[1]]
        expect_equal(right$y.range, main$y.range)
        expect_equal(bottom$x.range, main$x.range)
      }
    }
  }
})

test_that("PlotScatter2 defers ellipse notices until the main plot is drawn", {
  data <- data.frame(x = 1:6, y = c(3, 1, 4, 1, 5, 9),
                     g = rep(c("a", "b"), each = 3))
  get_messages <- function(code) {
    messages <- character()
    withCallingHandlers(force(code), message = function(m) {
      messages <<- c(messages, conditionMessage(m))
      invokeRestart("muffleMessage")
    })
    messages
  }
  expect_length(get_messages(
    p <- PlotScatter2(data, "x", "y", "g", show_ellipse = TRUE)
  ), 0L)
  draw_messages <- get_messages(ggplot2::ggplot_build(p[[1]]))
  expect_match(paste(draw_messages, collapse = " "), "Too few points")
})

test_that("PlotScatter2 builds fill legends independently of global legend visibility", {
  original_theme <- ggplot2::theme_get()
  withr::defer(ggplot2::theme_set(original_theme))
  ggplot2::theme_set(ggplot2::theme_void() + ggplot2::theme(legend.position = "none"))
  data <- data.frame(x = 1:12, y = 12:1, g = rep(c("a", "b"), 6),
                     h = rep(c("X", "Y"), each = 6))
  p <- PlotScatter2(data, "x", "y", "g", group2 = "h")
  labels <- scatter_grob_labels(ggplot2::ggplotGrob(p[[6]]))
  expected <- c("g", "h", "a", "b", "X", "Y")
  expect_setequal(intersect(labels, expected), expected)
})

test_that("PlotScatter2 keeps automatic annotation coordinates finite", {
  data <- data.frame(x = 1:12, y = 12:1, g = rep(c("a", "b"), 6))
  cases <- list(
    list(data = data, want = c(1.22, 11.78)),
    list(data = transform(data, x = replace(x, 1, Inf)), want = c(2.2, 11.78)),
    list(data = transform(data, y = replace(y, 1, Inf)), want = c(1.22, 10.8)),
    list(data = transform(data, y = NA_real_), want = c(1.22, 0.98)),
    list(data = data[FALSE, ], want = c(0.02, 0.98)),
    list(data = transform(data, y = replace(y, 1, Inf)),
         pos = c(-2, 5), want = c(-2, 5))
  )
  for (case in cases) {
    p <- suppressWarnings(PlotScatter2(case$data, "x", "y", "g",
                                       annot_text = "Annotation", annot_pos = case$pos))
    text <- ggplot2::ggplot_build(p[[1]])$data[[2]]
    expect_equal(c(text$x, text$y), case$want)
    grob <- suppressWarnings(ggplot2::ggplotGrob(p[[1]]))
    expect_equal(sum(scatter_grob_labels(grob) == "Annotation"), 1L)
  }
})

test_that("PlotScatter2 preserves numeric axes that are also grouping columns", {
  data <- data.frame(x = rep(c(10, 30), 6), y = rep(c(100, 200), each = 6),
                     g = rep(c("b", "a"), 6), h = rep(c("Y", "X"), each = 6),
                     .scatter2_axis = -seq_len(12), .scatter2_axis.1 = seq_len(12))
  before <- serialize(data, NULL)
  cases <- list(
    list(x = "x", y = "y", group = "x"),
    list(x = "x", y = "y", group = "x", group2 = "h", x_top = FALSE,
         show_cor = TRUE, show_regression = TRUE),
    list(x = "x", y = "y", group = "y"),
    list(x = "x", y = "y", group = "g", group2 = "x"),
    list(x = "x", y = "y", group = "g", group2 = "y"),
    list(x = "x", y = "y", group = "x", group2 = "y"),
    list(x = "x", y = "x", group = "x"),
    list(x = c(axis = "x"), y = "y", group = "x", x_top = FALSE)
  )
  for (case in cases) {
    p <- do.call(PlotScatter2, c(list(data = data), case))
    built <- ggplot2::ggplot_build(p[[1]])
    expect_equal(built$data[[1]]$x, data[[case$x]])
    expect_equal(built$data[[1]]$y, data[[case$y]])
    expect_equal(unname(p[[1]]$labels$x), unname(case$x))
    expect_equal(unname(p[[1]]$labels$y), unname(case$y))
    expect_identical(serialize(data, NULL), before)
    if (isTRUE(case$show_cor)) {
      expect_match(built$data[[3]]$label, "r = 0.000", fixed = TRUE)
      expect_equal(built$data[[2]]$y, rep(150, nrow(built$data[[2]])))
    }
    grid::grid.draw(patchwork::patchworkGrob(p))
  }
})

test_that("PlotScatter2 supports a column named .data in each plotting role", {
  data <- data.frame(x = rep(c(10, 30), 6), y = rep(c(100, 200), each = 6),
                     g = rep(c("b", "a"), 6), h = rep(c("Y", "X"), each = 6),
                     .scatter2_data = -seq_len(12), .scatter2_data.1 = seq_len(12))
  for (role in c("x", "y", "group", "group2")) {
    columns <- c(x = "x", y = "y", group = "g", group2 = "h")
    renamed <- data
    names(renamed)[match(columns[[role]], names(renamed))] <- ".data"
    columns[[role]] <- ".data"
    before <- serialize(renamed, NULL)
    p <- do.call(PlotScatter2, c(list(data = renamed), as.list(columns),
      list(colors = c(b = "#112233", a = "#445566"),
           shapes = c(Y = 16, X = 17))))
    points <- ggplot2::ggplot_build(p[[1]])$data[[1]]
    expect_equal(points$x, data$x)
    expect_equal(points$y, data$y)
    expect_identical(points$colour, rep(c("#112233", "#445566"), 6))
    expect_identical(points$shape, rep(c(16, 17), each = 6))
    expect_equal(p[[1]]$labels$x, columns[["x"]])
    expect_equal(p[[1]]$labels$y, columns[["y"]])
    labels <- scatter_grob_labels(ggplot2::ggplotGrob(p[[6]]))
    expected <- unname(columns[c("group", "group2")])
    expect_setequal(intersect(labels, expected), expected)
    expect_identical(serialize(renamed, NULL), before)
    grid::grid.draw(patchwork::patchworkGrob(p))
  }
  names(data)[1] <- ".data"
  p <- PlotScatter2(data, ".data", "y", ".data", group2 = "h")
  points <- ggplot2::ggplot_build(p[[1]])$data[[1]]
  expect_equal(points$x, data[[".data"]])
  expect_equal(points$y, data$y)
  grid::grid.draw(patchwork::patchworkGrob(p))
})

test_that("PlotScatter2 preserves integer64 group identifiers in a fresh process", {
  skip_if_not_installed("bit64")
  scratch <- withr::local_tempdir()
  source_file <- file.path(scratch, "scatter2.R")
  input_file <- file.path(scratch, "groups.rds")
  script_file <- file.path(scratch, "verify.R")
  dump(c("PlotScatter2", ".make_scatter2_legend", ".scatter_group_factor", ".plot_column_alias",
         ".scatter_margin_scale", ".scatter_margin_limits",
         ".butterfly_category_labels", ".cat_time_key", ".register_integer64"), file = source_file,
       envir = environment(PlotScatter2))
  data <- data.frame(x = 1:12, y = 12:1)
  data$g <- bit64::as.integer64(rep(c("9007199254740993", "9007199254740995"), 6))
  data$h <- bit64::as.integer64(rep(c("9007199254741001", "9007199254741003"), each = 6))
  saveRDS(data, input_file)
  writeLines(c(
    "options(device = function(...) grDevices::pdf(NULL, ...), lifecycle_verbosity = 'quiet')",
    sprintf("sys.source(%s, envir = globalenv())", deparse(source_file)),
    sprintf("data <- readRDS(%s)", deparse(input_file)),
    "stopifnot(!('bit64' %in% loadedNamespaces()))",
    "colors <- c('9007199254740993' = '#112233', '9007199254740995' = '#445566')",
    "shapes <- c('9007199254741001' = 16, '9007199254741003' = 17)",
    "fills <- c('9007199254741001' = '#3377AA', '9007199254741003' = '#AA7733')",
    "p <- PlotScatter2(data, 'x', 'y', 'g', group2 = 'h', colors = colors,",
    "                  shapes = shapes, fill_colors_shape = fills)",
    "stopifnot(identical(levels(p[[1]]$data$g), names(colors)),",
    "          identical(levels(p[[1]]$data$h), names(shapes)))",
    "grid::grid.draw(patchwork::patchworkGrob(p))",
    "cat('INTEGER64_GROUPS_OK\\n')"
  ), script_file)
  output <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"),
    c("--vanilla", shQuote(script_file)), stdout = TRUE, stderr = TRUE))
  status <- attr(output, "status")
  if (is.null(status)) status <- 0L
  expect_identical(status, 0L, info = paste(output, collapse = "\n"))
  expect_identical(tail(output, 1L), "INTEGER64_GROUPS_OK")
})

test_that("PlotScatter2 reports the missing integer64 grouping dependency", {
  skip_if_not_installed("bit64")
  no_bit64_env <- new.env(parent = environment(PlotScatter2))
  no_bit64_env$requireNamespace <- function(package, ...) {
    if (identical(package, "bit64")) FALSE else base::requireNamespace(package, ...)
  }
  draw <- PlotScatter2
  environment(draw) <- no_bit64_env
  data <- data.frame(x = 1:4, y = 4:1)
  data$g <- bit64::as.integer64(c("9007199254740993", "9007199254740995", NA, NA))
  message <- tryCatch({
    draw(data, "x", "y", "g")
    NULL
  }, error = conditionMessage)
  expect_identical(message, "Package 'bit64' is required for integer64 grouping columns.")
})

test_that("PlotScatter3 shares theme validation and keeps its NULL theme", {
  data <- data.frame(Control = 1:8, Treat = c(1.2, 1.8, 3.5, 4.2, 5, 7, 7.3, 8),
                     group = rep(c("NS", "S"), 4))
  plot <- function(theme_use) {
    PlotScatter3(data, test_method = "none", cor_method = "none", theme_use = theme_use)
  }
  expect_error(plot("theme_mimimal"), "Theme 'theme_mimimal' not found")
  expect_error(plot(function() ggplot2::geom_point()), "must return a ggplot2 theme")
  expect_equal(plot("theme_minimal")[[1L]]$theme, plot(ggplot2::theme_minimal())[[1L]]$theme)
  expect_equal(plot(NULL)[[1L]]$theme, plot(ggplot2::theme_classic())[[1L]]$theme)
})

test_that("PlotScatter1 resolves the main theme without accepting plot components", {
  data <- data.frame(x = 1:8, y = c(1, 5, 2, 6, 3, 7, 4, 8),
                     g = rep(c("A", "B"), each = 4))
  draw <- function(theme_use) {
    scatter1_capture_panels(
      data, "x", "y", "g", show_ellipse = FALSE, show_refline = FALSE,
      box_jitter = FALSE, legend_pos = "none", theme_use = theme_use
    )$panels$main
  }

  expect_equal(draw("theme_minimal")$theme$text$size, 11)
  expect_equal(draw(function() ggplot2::theme_bw(base_size = 23))$theme$text$size, 23)
  expect_error(draw(function() ggplot2::geom_point()), "must return a ggplot2 theme")
  expect_length(draw(NULL)$layers, 1L)
})

test_that("PlotScatter1 honours the supplied main-panel styles and keeps layout", {
  skip_if_not_installed("ggtext")
  data <- data.frame(x = 1:8, y = c(1, 5, 2, 6, 3, 7, 4, 8),
                     g = rep(c("A", "B"), each = 4))
  draw <- function(th) scatter1_capture_panels(
    data, "x", "y", "g", show_ellipse = FALSE, show_refline = FALSE,
    box_jitter = FALSE, legend_pos = "none", theme_use = th
  )$panels$main

  styled <- draw(ggplot2::theme_bw() + ggplot2::theme(
    axis.title = ggplot2::element_text(size = 24, colour = "red"),
    panel.background = ggplot2::element_rect(fill = "#DDDABC"),
    legend.position = "right"
  ))
  expect_equal(styled$theme$axis.title$size, 24)
  expect_identical(styled$theme$axis.title$colour, "red")
  expect_identical(styled$theme$panel.background$fill, "#DDDABC")
  expect_identical(styled$theme$legend.position, "none")
  expect_s3_class(draw(ggplot2::theme(axis.title = ggplot2::element_blank()))$theme$axis.title,
                  "element_blank")
  md <- draw(ggplot2::theme(axis.title = ggtext::element_markdown(size = 21)))
  expect_s3_class(md$theme$axis.title, "element_markdown")
  expect_equal(draw(NULL)$theme$axis.title$size, 14)
})

test_that("scatter and rank groups decode integer64 storage in cold processes", {
  skip_if_not_installed("bit64")
  scratch <- withr::local_tempdir()
  source_file <- file.path(scratch, "functions.R")
  input_file <- file.path(scratch, "input.rds")
  script_file <- file.path(scratch, "verify.R")
  dump(c("PlotScatter1", "PlotScatter3", "PlotRank", ".pr_parse", ".resolve_theme", ".plot_column_alias",
         ".scatter_margin_scale", ".scatter_margin_limits",
         ".scatter_group_factor", ".butterfly_category_labels", ".cat_time_key",
         ".register_integer64"), source_file, envir = environment(PlotScatter1))
  labels <- c("9007199254740993", "9007199254740995")
  d <- data.frame(x = 1:8, y = c(2, 4, 3, 5, 7, 6, 9, 8), gene = letters[1:8])
  d[["g"]] <- bit64::as.integer64(rep(labels, 4L))
  saveRDS(d, input_file)
  calls <- c(
    "p <- PlotScatter1(d, 'x', 'y', 'g', show_ellipse = FALSE, box_jitter = FALSE); walk <- function(g) {if (inherits(g, 'text')) return(as.character(g$label)); unlist(lapply(c(g$grobs, as.list(g$children)), walk), use.names = FALSE)}; result <- walk(attr(p, 'grobs')$full)",
    "p <- PlotScatter3(d, 'x', 'y', 'g', test_method = 'none', cor_method = 'none', theme_use = ggplot2::theme_classic); result <- levels(p[[1]]$data$g)",
    "p <- PlotRank(d, group_col = 'g', name_col = 'gene', value_col = 'y', return_type = 'data'); result <- levels(p$Group)")
  for (call in calls) {
    writeLines(c(
      "options(device = function(...) grDevices::pdf(NULL, ...), lifecycle_verbosity = 'quiet')",
      sprintf("source(%s)", deparse(source_file)),
      "`%||%` <- rlang::`%||%`",
      sprintf("d <- readRDS(%s)", deparse(input_file)),
      "stopifnot(!('bit64' %in% loadedNamespaces()))", call,
      "stopifnot(all(c('9007199254740993', '9007199254740995') %in% result))",
      "cat('COLD_GROUPS_OK\n')"), script_file)
    output <- suppressWarnings(system2(file.path(R.home('bin'), 'Rscript'), c('--vanilla', shQuote(script_file)), stdout = TRUE, stderr = TRUE))
    expect_null(attr(output, 'status'), info = paste(output, collapse = '\n'))
    expect_identical(tail(output, 1L), 'COLD_GROUPS_OK')
  }
})

test_that("scatter statistics exclude SPSS user missing axis values", {
  skip_if_not_installed("haven")
  d <- data.frame(Control = 1:8, Treat = c(2, 4, 3, 5, 7, 6, 9, 99), group = rep(c("a", "b"), 4L))
  d[["Treat"]] <- haven::labelled_spss(d[["Treat"]], na_values = 99)
  normalized <- haven::zap_missing(d)
  before <- serialize(d, NULL)
  expect_identical(.scatter_cor_label(d[["Control"]], d[["Treat"]], "pearson"),
                   .scatter_cor_label(normalized[["Control"]], normalized[["Treat"]], "pearson"))
  draw <- function(data) withCallingHandlers(
    PlotScatter3(data, test_method = "t.test", cor_method = "none", theme_use = ggplot2::theme_classic),
    warning = function(w) {
      if (grepl("^Removed 1 row containing non-finite", conditionMessage(w)) &&
          grepl("stat_bin", conditionMessage(w), fixed = TRUE)) invokeRestart("muffleWarning")
    })
  p <- draw(d)
  q <- draw(normalized)
  labels <- function(plot) lapply(plot[[1L]]$layers, function(layer) layer$aes_params$label)
  expect_identical(labels(p), labels(q))
  expect_identical(is.na(as.double(p[[1L]]$data$Treat)), c(rep(FALSE, 7L), TRUE))
  p2 <- PlotScatter2(d, "Control", "Treat", "group")
  expect_identical(is.na(as.double(p2[[1L]]$data$Treat)), c(rep(FALSE, 7L), TRUE))
  expect_identical(serialize(d, NULL), before)
})

test_that("paired scatter annotation coordinates remain finite on wide axes", {
  d <- data.frame(Control = 1:8, Treat = c(2, 4, 3, 5, 7, 6, 9, 8), group = rep(c("a", "b"), 4L))
  p <- PlotScatter3(d, test_method = "t.test", cor_method = "pearson", axis_limits = c(-1e308, 1e308), axis_breaks = 0, hist_x_limits = c(-5, 5), hist_x_breaks = c(-5, 0, 5), theme_use = ggplot2::theme_classic)
  layers <- Filter(function(layer) inherits(layer$geom, "GeomText"), p[[1L]]$layers)
  expect_length(layers, 2L)
  expect_equal(vapply(layers, function(layer) layer$data$x / 1e308, numeric(1)), c(-.9, .9), ignore_attr = TRUE)
  expect_equal(vapply(layers, function(layer) layer$data$y / 1e308, numeric(1)), c(.96, -.84), ignore_attr = TRUE)
})

test_that("Pearson scatter annotations retain finite scale invariant statistics", {
  x <- 1:8
  y <- c(2, 4, 3, 5, 7, 6, 9, 8)
  expected <- .scatter_cor_label(x, y, "pearson")
  labels <- function(unit) {
    d <- data.frame(Control = x * unit, Treat = y * unit, group = rep(c("a", "b"), 4))
    p <- PlotScatter3(d, test_method = "none", cor_method = "pearson",
      axis_limits = c(0, 10) * unit, axis_breaks = c(0, 5, 10) * unit,
      hist_x_limits = c(-5, 5) * unit, hist_x_breaks = c(-5, 0, 5) * unit,
      median_line_yend = 1, theme_use = ggplot2::theme_classic)
    expect_identical(p[[1L]]$data$Control, d$Control)
    unlist(lapply(p[[1L]]$layers, function(layer) layer$aes_params$label), use.names = FALSE)
  }
  control <- labels(1)
  for (unit in c(1e-200, 1e200)) {
    expect_identical(.scatter_cor_label(x * unit, y * unit, "pearson"), expected)
    expect_identical(labels(unit), control)
  }
})

test_that("paired scatter t tests retain p values at extreme scales", {
  x <- 1:8
  y <- c(2, 4, 3, 5, 7, 6, 9, 8)
  labels <- function(unit) {
    d <- data.frame(Control = x * unit, Treat = y * unit, group = rep(c("a", "b"), 4))
    p <- PlotScatter3(d, test_method = "t.test", cor_method = "none",
      axis_limits = c(0, 10) * unit, axis_breaks = c(0, 5, 10) * unit,
      hist_x_limits = c(-5, 5) * unit, hist_x_breaks = c(-5, 0, 5) * unit,
      median_line_yend = 1, theme_use = ggplot2::theme_classic)
    expect_identical(p[[1L]]$data$Control, d$Control)
    unlist(lapply(p[[1L]]$layers, function(layer) layer$aes_params$label), use.names = FALSE)
  }
  control <- labels(1)
  for (unit in c(1e-200, 1e200)) expect_identical(labels(unit), control)
  test <- .con_pairwise_test("t.test")
  expect_equal(test(c(1, 2, 3, 1e308), c(2, 4, 5, NA), paired = TRUE)$p.value,
               stats::t.test(1:3, c(2, 4, 5), paired = TRUE)$p.value)
})

test_that("paired scatter automatic histogram padding stays finite", {
  histogram <- NULL
  original <- ggplot2::ggplotGrob
  local_mocked_bindings(ggplotGrob = function(x, ...) {
    histogram <<- x
    original(x, ...)
  }, .package = "ggplot2")
  for (unit in c(1, 1e307)) {
    d <- data.frame(Control = rep(0, 6), Treat = c(1, 2, 3, 4, 5, 16) * unit,
                    group = rep(c("a", "b"), 3))
    expect_no_warning(p <- PlotScatter3(d, test_method = "none", cor_method = "none",
      axis_limits = c(0, 17) * unit, axis_breaks = 0, theme_use = ggplot2::theme_classic))
    limits <- histogram$scales$get_scales("x")$limits
    expect_true(all(is.finite(limits)))
    expect_gte(limits[[2]], max(d$Treat))
    expect_identical(limits[[1]], -limits[[2]])
    expect_identical(p[[1L]]$data$Treat, d$Treat)
    expect_equal(sum(ggplot2::ggplot_build(histogram)$data[[1L]]$count), nrow(d))
    if (unit == 1) expect_identical(limits, c(-16, 16) * 1.2)
  }
})

test_that("scatter factors preserve nearby typed group identities", {
  values <- list(c(1, 1 + .Machine$double.eps), as.Date(c(1, 1.5), origin = "1970-01-01"),
                 as.difftime(c(1, 1 + .Machine$double.eps), units = "secs"))
  for (value in values) {
    d <- data.frame(x = 1:8, y = c(2, 4, 3, 5, 6, 9, 7, 8), g = value[rep(1:2, each = 4)])
    before <- serialize(d, NULL)
    p1 <- PlotScatter1(d, "x", "y", "g", group_levels = rev(value), show_ellipse = FALSE,
                       box_jitter = FALSE, legend_pos = "none")
    expect_equal(scatter_main_points(attr(p1, "grobs")$full), nrow(d))
    p2 <- PlotScatter2(d, "x", "y", "g", group2 = "g", legend_shape_pos = "none")
    expect_identical(as.integer(p2[[1L]]$data$g), rep(1:2, each = 4))
    expect_identical(anyDuplicated(levels(p2[[1L]]$data$g)), 0L)
    p3 <- PlotScatter3(d, "x", "y", "g", group_levels = rev(value),
      test_method = "none", cor_method = "none", theme_use = ggplot2::theme_classic)
    expect_identical(as.integer(p3[[1L]]$data$g), rep(2:1, each = 4))
    expect_identical(serialize(d, NULL), before)
    expect_identical(as.integer(.scatter_group_factor(d$g, levels = value[2L])),
                     c(rep(NA_integer_, 4), rep(1L, 4)))
  }
  for (value in values) {
    out <- .scatter_group_factor(value[2L], levels = value)
    expect_identical(as.integer(out), 2L)
    expect_identical(anyDuplicated(levels(out)), 0L)
  }
  skip_if_not_installed("haven")
  x <- haven::labelled(c(1, 1 + .Machine$double.eps))
  expect_identical(as.integer(.scatter_group_factor(x)), 1:2)
  x <- c(1, 1 + .Machine$double.eps, NA_real_, NaN)
  control <- c(1, 2, NA_real_, NaN)
  expect_identical(is.na(.scatter_group_factor(x)), is.na(factor(control, levels = unique(control))))
})

test_that("dual scatter mappings retain observed empty category names", {
  d <- data.frame(x = 1:8, y = c(2, 4, 3, 5, 6, 9, 7, 8),
    g = rep(c("", "B"), each = 4), h = rep(c("a", "b"), 4))
  before <- d
  for (cols in list(c("g", NA), c("h", "g"), c("g", "h"))) {
    args <- list(data = d, x = "x", y = "y", group = cols[1], legend_shape_pos = "none")
    if (!is.na(cols[2])) args$group2 <- cols[2]
    for (explicit in c(FALSE, TRUE)) {
      if (explicit) {
        args$colors <- stats::setNames(c("#112233", "#445566"), unique(d[[cols[1]]]))
        if (!is.na(cols[2])) {
          args$shapes <- stats::setNames(c(16, 17), unique(d[[cols[2]]]))
          args$fill_colors_shape <- stats::setNames(c("#3377AA", "#AA7733"), unique(d[[cols[2]]]))
        }
      }
      p <- do.call(PlotScatter2, args)
      points <- ggplot2::ggplot_build(p[[1L]])$data[[1L]]
      expect_equal(nrow(points), nrow(d))
      expect_length(unique(points$colour), 2L)
      if (!is.na(cols[2])) expect_length(unique(points$shape), 2L)
      expect_true("" %in% levels(p[[1L]]$data$g))
      expect_no_warning(grid::grid.draw(patchwork::patchworkGrob(p)))
    }
  }
  bad <- stats::setNames(c("red", "blue"), c("", "a"))
  expect_error(PlotScatter2(d, "x", "y", "h", colors = bad), "mapping names")
  expect_identical(d, before)
})

test_that("paired histogram keeps every subnormal difference", {
  step <- .Machine$double.xmin * .Machine$double.eps
  d <- data.frame(Control = step * (1:10), Treat = step * (2 * (1:10)),
    group = rep(c("NS", "S"), 5L))
  for (bins in c(2L, 30L)) {
    expect_no_warning(p <- scatter3_capture_inset(d, test_method = "none",
      cor_method = "none", hist_bins = bins))
    expect_no_warning(built <- ggplot2::ggplot_build(p$inset))
    expect_equal(sum(built$data[[1L]]$count), nrow(d))
    expect_equal(as.vector(tapply(built$data[[1L]]$count, built$data[[1L]]$group, sum)), c(5, 5))
    expect_no_warning(ggplot2::ggplotGrob(p$inset))
  }
})

test_that("scatter axes decode integer64 in fresh R processes", {
  skip_if_not_installed("bit64")
  scratch <- withr::local_tempdir()
  script <- file.path(scratch, "verify.R")
  input <- file.path(scratch, "scatter.rds")
  d <- data.frame(x = bit64::as.integer64(1:6), y = bit64::as.integer64(c(1, 3, 3, 5, 5, 8)),
    group = rep(c("A", "B"), 3L))
  plots <- lapply(list(PlotScatter1, PlotScatter2, PlotScatter3), function(fn) {
    env <- new.env(parent = environment(fn))
    env$.scatter_axis_values <- .scatter_axis_values
    env$.scatter_margin_scale <- .scatter_margin_scale
    env$.scatter_margin_limits <- .scatter_margin_limits
    environment(fn) <- env
    fn
  })
  saveRDS(list(data = d, plots = plots, libs = .libPaths()), input)
  writeLines(c(sprintf("payload <- readRDS(%s)", deparse(input)),
    '.libPaths(payload[["libs"]])',
    'options(device = function(...) grDevices::pdf(NULL, ...), lifecycle_verbosity = "quiet")',
    'stopifnot(!("bit64" %in% loadedNamespaces()))',
    'i <- as.integer(commandArgs(TRUE)[[1L]])',
    'coords <- NULL',
    'original <- ggplot2::ggplot',
    'testthat::local_mocked_bindings(ggplot = function(data = NULL, ...) {',
    '  if (is.null(coords) && is.data.frame(data) && all(c("x", "y") %in% names(data))) coords <<- data[["x"]]',
    '  original(data, ...)',
    '}, .package = "ggplot2")',
    'extra <- switch(i, list(show_ellipse = FALSE), list(), list(test_method = "none", cor_method = "none"))',
    'invisible(do.call(payload[["plots"]][[i]], c(list(payload[["data"]], "x", "y", "group"), extra)))',
    'stopifnot("bit64" %in% loadedNamespaces(), identical(coords, as.double(1:6)))',
    'cat("COLD_AXES_OK\n")'), script)
  for (i in seq_along(plots)) {
    output <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"),
      c("--vanilla", shQuote(script), i), stdout = TRUE, stderr = TRUE))
    expect_null(attr(output, "status"), info = paste(output, collapse = "\n"))
    expect_true("COLD_AXES_OK" %in% output)
  }
})

test_that("paired scatter factor colours use their labels in both panels", {
  d <- data.frame(Control = 1:6, Treat = c(2, 3, 5, 6, 9, 9), group = rep(c("A", "B"), 3L))
  draw <- function(convert) scatter3_capture_inset(d, test_method = "none", cor_method = "none",
    highlight_color = convert("tomato"), insig_border = convert("navy"), hist_border = convert("grey60"))
  expected <- draw(identity)
  expect_no_warning(actual <- draw(factor))
  for (part in names(expected)) {
    want <- ggplot2::ggplot_build(expected[[part]])$data
    expect_no_warning(got <- ggplot2::ggplot_build(actual[[part]])$data)
    expect_equal(got, want)
  }
})

test_that("paired scatter renders an undefined correlation annotation", {
  d <- data.frame(Control = rep(1, 6L), Treat = c(2, 3, 5, 6, 9, 9),
    group = rep(c("A", "B"), 3L))
  result <- withCallingHandlers(
    scatter3_capture_inset(d, test_method = "none", cor_method = "pearson", show_refline = FALSE),
    warning = function(w) {
      if (grepl("standard deviation is zero", conditionMessage(w), fixed = TRUE)) {
        invokeRestart("muffleWarning")
      }
    }
  )
  built <- ggplot2::ggplot_build(result$main)
  labels <- unlist(lapply(built$data, function(layer) layer[["label"]]), use.names = FALSE)
  expect_true(any(grepl("^r = (NA|NaN), p = NA$", labels)))
  expect_s3_class(ggplot2::ggplotGrob(result$main), "gtable")
})

test_that("paired scatter reference lines render quietly when zero is outside the axes", {
  d <- data.frame(Control = 1:6, Treat = c(2, 3, 5, 6, 9, 9),
    group = rep(c("A", "B"), 3L))
  for (limits in list(NULL, c(-1, 10))) {
    plot <- scatter3_capture_inset(d, test_method = "none", cor_method = "none",
      axis_limits = limits)$main
    expect_no_warning(ggplot2::ggplotGrob(plot))
    built <- ggplot2::ggplot_build(plot)$data
    expect_identical(built[[4L]]$slope, 1)
    if (!is.null(limits)) {
      expect_equal(built[[2L]]$xintercept, 0)
      expect_equal(built[[3L]]$yintercept, 0)
    }
  }
})

test_that("paired scatter selects tests by their method names", {
  data <- scatter3_integer_pairs()
  methods <- c("t.test", "wilcox")
  for (method in methods) {
    plot <- scatter3_capture_inset(data, test_method = factor(method, levels = methods),
                                   cor_method = "none", show_refline = FALSE)
    direct <- scatter3_capture_inset(data, test_method = method, cor_method = "none",
                                     show_refline = FALSE)
    expect_identical(ggplot2::layer_data(plot$main, 2L)$label,
                     ggplot2::layer_data(direct$main, 2L)$label)
  }
  expect_no_error(scatter3_capture_inset(data, test_method = factor("none"),
                                        cor_method = "none", p_size = stop("inactive size")))
  for (invalid in list(NULL, NA_character_, c("wilcox", "t.test"), matrix("wilcox"), 1, "W")) {
    expect_error(PlotScatter3(stop("data evaluated"), test_method = invalid), "test_method")
  }
})

test_that("paired scatter leaves disabled P-label positions lazy", {
  data <- scatter3_integer_pairs()
  expect_no_error(scatter3_capture_inset(data, test_method = "none", cor_method = "pearson",
    p_x = stop("inactive P-label coordinates"), p_y = stop("inactive P-label coordinates")))
  p <- scatter3_capture_inset(data, test_method = "t.test", cor_method = "none",
                              show_refline = FALSE, p_x = 3, p_y = 4)
  text <- ggplot2::layer_data(p$main, 2L)
  expect_equal(c(text$x, text$y), c(3, 4))
})

test_that("paired scatter validates active P-value digits", {
  for (bad in list(0, 23, 1.5, NA, matrix(2), c(2, 3))) {
    expect_error(PlotScatter3(stop("data inspected"), p_digits = bad), "p_digits")
  }
  data <- scatter3_integer_pairs()
  expect_no_error(scatter3_capture_inset(data, test_method = "none", cor_method = "none",
                                        p_digits = stop("inactive digits")))
  p <- scatter3_capture_inset(data, test_method = "t.test", cor_method = "none",
                              show_refline = FALSE, p_digits = 4)
  expected <- stats::t.test(as.double(data$Control), as.double(data$Treat), paired = TRUE)$p.value
  expect_identical(ggplot2::layer_data(p$main, 2L)$label, paste0("p = ", format.pval(expected, digits = 4)))
})

test_that("shared integer64 scatter columns keep both groups", {
  skip_if_not_installed("bit64")
  labels <- c("9007199254740992", "9007199254740993")
  d <- data.frame(x = bit64::as.integer64(rep(labels, 3L)), y = seq_len(6L))
  quiet <- function(expr) withCallingHandlers(expr, warning = function(w) {
    if (grepl("integer precision lost", conditionMessage(w), fixed = TRUE)) invokeRestart("muffleWarning")
  })
  first <- quiet(scatter1_capture_panels(d, "x", "y", "x", show_ellipse = FALSE,
    show_refline = FALSE, box_jitter = FALSE)$panels$main)
  second <- quiet(PlotScatter2(d, "x", "y", "x"))[[1L]]
  third <- quiet(PlotScatter3(d, "x", "y", "x", test_method = "none", cor_method = "none",
    show_refline = FALSE))[[1L]]
  for (plot in list(first, second, third)) {
    groups <- Filter(is.factor, as.list(plot$data))
    expect_true(any(vapply(groups, function(x) identical(levels(x), labels), logical(1))))
  }
  expect_identical(as.character(d$x), rep(labels, 3L))
})

test_that("paired scatter statistics use exact integer64 differences", {
  skip_if_not_installed("bit64")
  expected <- c(1, 2, 1, 3, 2, 5)
  x <- bit64::as.integer64("9007199254740992") + bit64::as.integer64(0:5)
  data <- data.frame(Control = x, Treat = x + bit64::as.integer64(expected),
    group = rep(c("A", "B"), 3L))
  result <- withCallingHandlers(scatter3_capture_inset(data, test_method = "t.test",
    cor_method = "none", show_refline = FALSE), warning = function(w) {
      if (grepl("integer precision lost", conditionMessage(w), fixed = TRUE)) invokeRestart("muffleWarning")
    })
  expect_equal(ggplot2::layer_data(result$inset, 2L)$x, stats::median(expected))
  p <- stats::t.test(rep(0, length(expected)), expected, paired = TRUE)$p.value
  expect_identical(ggplot2::layer_data(result$main, 2L)$label,
    paste0("p = ", format.pval(p, digits = formals(PlotScatter3)$p_digits)))
})

test_that("paired histogram height follows visible bin counts", {
  changes <- c(-.8, -.4, .4, .8, rep(100, 36L))
  d <- data.frame(Control = 0, Treat = changes, group = rep(c("A", "B"), 20L))
  p <- scatter3_capture_inset(d, test_method = "none", cor_method = "none",
    hist_bins = 2L, hist_x_limits = c(-1, 1))$inset
  layer <- p$layers[[2L]]
  expect_equal(rlang::quo_get_env(layer$mapping$yend)$median_line_yend, 1.6)
  expect_identical(layer$data$median_diff, stats::median(changes))
})

test_that("small scatter samples retain an unavailable correlation annotation", {
  d <- data.frame(x = 1:2, y = c(2, 4), group = c("A", "B"))
  expect_no_error(PlotScatter1(d, "x", "y", "group", show_cor = TRUE,
    show_ellipse = FALSE, box_jitter = FALSE))
  expect_no_error(PlotScatter2(d, "x", "y", "group", show_cor = TRUE))
  p <- scatter3_capture_inset(d, "x", "y", "group", test_method = "none",
    cor_method = "pearson", show_refline = FALSE)$main
  expect_identical(ggplot2::layer_data(p, 2L)$label, "r = NA, p = NA")
  expect_equal(unname(.scatter_cor_test(d$x, d$y, "kendall")$estimate), 1)
  expect_true(is.na(.scatter_cor_test(c(1, NA), d$y, "kendall")$estimate))
})

test_that("scatter numeric levels match only exact integer64 keys", {
  skip_if_not_installed("bit64")
  labels <- c("1000000000000000000", "1000000000000000001", "2000000000000000000")
  d <- data.frame(x = 1:3, y = c(3, 5, 7), g = bit64::as.integer64(labels))
  p <- scatter3_capture_inset(d, "x", "y", "g", group_levels = c(1e18, 2e18),
    cor_method = "none", test_method = "none")$main
  expect_identical(as.character(p$data$g), c(labels[1L], NA_character_, labels[3L]))
  fractional <- .scatter_group_factor(bit64::as.integer64(1:3), c(1.5, 2))
  expect_identical(as.character(fractional), c(NA_character_, "2", NA_character_))
})

test_that("paired scatter rank correlation retains exact integer64 order", {
  skip_if_not_installed("bit64")
  x <- bit64::as.integer64("9007199254740992") + bit64::as.integer64(0:3)
  d <- data.frame(Control = x, Treat = 1:4, group = rep(c("A", "B"), each = 2L))
  p <- withCallingHandlers(scatter3_capture_inset(d, cor_method = "spearman",
    test_method = "none", show_refline = FALSE), warning = function(w) {
      if (grepl("integer precision lost", conditionMessage(w), fixed = TRUE)) invokeRestart("muffleWarning")
    })
  expect_match(ggplot2::layer_data(p$main, 2L)$label, "^rho = 1,")
})

test_that("marginal scatter annotation positions survive an overflowing span", {
  d <- data.frame(x = c(-1e308, -.5e308, .5e308, 1e308), y = 1:4, g = rep(c("A", "B"), each = 2L))
  p <- PlotScatter2(d, "x", "y", "g", annot_text = "Label")
  text <- ggplot2::layer_data(p[[1L]], 2L)
  expect_true(is.finite(text$x))
  expect_equal(text$x / 1e308, -.96)
  expect_equal(text$y, 3.94)
  manual <- PlotScatter2(d, "x", "y", "g", annot_text = "Label", annot_pos = c(0, 2))
  expect_identical(ggplot2::layer_data(manual[[1L]], 2L)$x, 0)
})

test_that("scatter group levels omit SPSS user-missing codes", {
  skip_if_not_installed("haven")
  d <- data.frame(x = 1:6, y = 6:1,
    g = haven::labelled_spss(c(1, 1, 2, 2, 99, 99), na_values = 99))
  p <- PlotScatter2(d, "x", "y", "g")[[1L]]
  expect_identical(levels(p$data$g), c("1", "2"))
  expect_identical(is.na(p$data$g), c(FALSE, FALSE, FALSE, FALSE, TRUE, TRUE))
})

test_that("paired scatter infers groups without treating missing labels as a third group", {
  d <- data.frame(Control = 1:6, Treat = c(2, 4, 5, 6, 7, 9),
    group = c("A", "A", "B", "B", NA, NA))
  p <- scatter3_capture_inset(d, test_method = "none", cor_method = "none")$main
  expect_identical(levels(p$data$group), c("A", "B"))
  expect_identical(nrow(p$data), 6L)
  expect_equal(sum(is.na(p$data$group)), 2L)
  d$group[5L] <- "C"
  expect_error(scatter3_capture_inset(d, test_method = "none", cor_method = "none"), "exactly 2 levels")
})

test_that("plain scatter group types use native factor levels", {
  fn <- .scatter_group_factor
  env <- new.env(parent = environment(fn))
  env$.butterfly_category_labels <- function(...) stop("reconstructed ordinary labels")
  environment(fn) <- env
  for (x in list(c("two", "", "one", NA), c(2L, 5L, 1L, NA), c(TRUE, FALSE, NA))) {
    names(x) <- letters[seq_along(x)]
    levels <- rev(unique(unname(x)))
    expect_identical(fn(x, levels), factor(x, levels = levels))
    expect_identical(fn(x), factor(x, levels = vctrs::vec_unique(x)))
  }
})

test_that("marginal scatter rank annotations retain exact integer64 order", {
  skip_if_not_installed("bit64")
  d <- data.frame(x = bit64::as.integer64("9007199254740992") + bit64::as.integer64(0:5),
                  y = c(1, 3, 2, 4, 6, 5), g = rep(c("a", "b"), 3L))
  labels <- function(g) {
    if (inherits(g, "text")) return(as.character(g$label))
    unlist(lapply(c(g$grobs, as.list(g$children)), labels), use.names = FALSE)
  }
  for (method in c("spearman", "kendall")) for (fn in list(PlotScatter1, PlotScatter2)) {
    p <- withCallingHandlers(fn(d, "x", "y", "g", show_ellipse = FALSE,
      show_cor = TRUE, cor_method = method), warning = function(w) {
        if (grepl("integer precision lost|Ties", conditionMessage(w), ignore.case = TRUE)) {
          invokeRestart("muffleWarning")
        }
      })
    grob <- if (inherits(p, "wrapped_patch")) attr(p, "grobs")$full else patchwork::patchworkGrob(p)
    text <- labels(grob)
    expect_identical(text[grepl("\np = ", text, fixed = TRUE)],
                     .scatter_cor_label(seq_len(nrow(d)), d$y, method))
  }
  paired <- scatter3_capture_inset(transform(d, x = seq_len(nrow(d))), "x", "y", "g",
    test_method = "none", cor_method = "spearman", show_refline = FALSE,
    cor_x = 2, cor_y = 3)
  label <- ggplot2::layer_data(paired$main, 2L)
  expect_equal(label$x, 2)
  expect_equal(label$y, 3)
})

test_that("Pearson scatter correlations use exact centered integer64 differences", {
  skip_if_not_installed("bit64")
  d <- data.frame(Control = bit64::as.integer64("9007199254740992") + bit64::as.integer64(0:5),
                  Treat = 1:6, group = rep(c("a", "b"), 3L))
  expected <- .scatter_cor_test(1:6, d$Treat, "pearson")
  quiet <- function(expr) withCallingHandlers(expr, warning = function(w) {
    if (grepl("integer precision lost", conditionMessage(w), fixed = TRUE)) invokeRestart("muffleWarning")
  })
  actual <- quiet(.scatter_cor_test(d$Control, d$Treat, "pearson"))
  expect_equal(actual$estimate, expected$estimate)
  expect_equal(actual$p.value, expected$p.value)
  p <- quiet(scatter3_capture_inset(d, cor_method = "pearson", test_method = "none",
                                    show_refline = FALSE))
  expect_match(quiet(ggplot2::layer_data(p$main, 2L))$label, "^r = 1,")
})

test_that("paired scatter accepts distinct calendar period groups", {
  skip_if_not_installed("lubridate")
  values <- lubridate::period(months = c(1L, 2L))
  d <- tibble::tibble(Control = 1:8, Treat = 2:9, group = rep(values, each = 4L))
  for (levels in list(NULL, rev(values))) {
    p <- scatter3_capture_inset(d, group_levels = levels, test_method = "none", cor_method = "none")
    expect_identical(base::levels(p$main$data$group), as.character(levels %||% values))
  }
})

test_that("scatter ellipse failures are isolated to the affected group", {
  d <- data.frame(x = c(0, 1, 1, 0, .5, 3:7),
    y = c(0, 0, 1, 1, .5, 3:7), g = rep(c("A", "B"), each = 5L))
  withr::local_options(lifecycle_verbosity = "quiet")
  quiet <- function(expr) withCallingHandlers(expr, warning = function(w) {
    if (grepl("stat_ellipse|ellipse for one scatter group|convergence|singular",
              conditionMessage(w), ignore.case = TRUE)) invokeRestart("muffleWarning")
  })
  draw <- list(
    function(data) scatter1_capture_panels(data, "x", "y", "g", show_ellipse = TRUE,
      show_refline = FALSE, box_jitter = FALSE)$panels$main,
    function(data) PlotScatter2(data, "x", "y", "g", show_ellipse = TRUE)[[1L]]
  )
  for (fn in draw) {
    full <- quiet(ggplot2::layer_data(fn(d), 2L))
    good <- ggplot2::layer_data(fn(d[d$g == "A", ]), 2L)
    expect_identical(nrow(full), 52L)
    if (nrow(full)) expect_equal(full[c("x", "y")], good[c("x", "y")])
  }
})

test_that("single scatter coordinate legends use native inside positioning", {
  d <- data.frame(x = 1:8, y = c(2, 1, 3, 4, 7, 5, 8, 6), g = rep(c("a", "b"), 4L))
  native_theme <- ggplot2::theme
  testthat::local_mocked_bindings(theme = function(...) {
    args <- list(...)
    if (is.numeric(args[["legend.position"]])) stop("deprecated coordinates")
    native_theme(...)
  }, .package = "ggplot2")
  p <- scatter1_capture_panels(d, "x", "y", "g", legend_pos = c(.25, .75),
    show_ellipse = FALSE, show_refline = FALSE, box_jitter = FALSE)$panels$main
  expect_identical(p$theme$legend.position, "inside")
  expect_identical(p$theme$legend.position.inside, c(.25, .75))
})

test_that("paired scatter t tests display unavailable results for constant differences", {
  d <- data.frame(Control = 1:6, Treat = 2:7, group = rep(c("a", "b"), each = 3L))
  one_pair <- d
  one_pair$Treat[-1L] <- NA_real_
  for (input in list(d, one_pair)) {
    p <- suppressWarnings(PlotScatter3(input, test_method = "t.test", cor_method = "none"))
    labels <- unlist(lapply(ggplot2::ggplot_build(p[[1L]])$data, function(layer) layer$label))
    expect_true("p = NA" %in% labels)
  }
})

test_that("ordinary scatter correlations avoid shifting whole axes", {
  x <- seq(1, 12, length.out = 80L)
  y <- x + sin(x)
  expected <- .scatter_cor_test(x, y, "pearson")
  fn <- .scatter_cor_test
  env <- new.env(parent = environment(fn))
  env[["-"]] <- function(a, b) {
    if (length(a) > 2L && length(b) == 1L) stop("shifted routine Pearson coordinates")
    base::`-`(a, b)
  }
  environment(fn) <- env
  expect_identical(fn(x, y, "pearson"), expected)
  expect_equal(.scatter_cor_test(x * 1e-180, y * 1e-180, "pearson")$estimate, expected$estimate)
})

test_that("paired scatter automatic axes ignore infinite observations", {
  withr::local_options(lifecycle_verbosity = "quiet")
  d <- data.frame(Control = c(1, 2, 3, Inf), Treat = c(2, 3, 4, -Inf),
    group = rep(c("NS", "S"), 2L))
  p <- suppressWarnings(PlotScatter3(d, test_method = "none", cor_method = "none",
    theme_use = ggplot2::theme_classic))
  expect_identical(p[[1]]$scales$get_scales("x")$limits, c(1, 4))
  expect_identical(p[[1]]$scales$get_scales("y")$limits, c(1, 4))
  d$Control <- d$Treat <- rep(Inf, 4L)
  expect_error(PlotScatter3(d, test_method = "none", cor_method = "none"),
    "finite coordinates")
})

test_that("paired scatter closes only its own temporary device", {
  current <- 1L
  closed <- integer()
  testthat::local_mocked_bindings(
    dev.cur = function() current,
    pdf = function(...) current <<- 2L,
    dev.off = function(which = current) {
      closed <<- c(closed, which)
      invisible(which)
    },
    .package = "grDevices"
  )
  testthat::local_mocked_bindings(ggplotGrob = function(...) grid::nullGrob(), .package = "ggplot2")
  d <- data.frame(Control = 1:4, Treat = c(3, 2, 4, 6), group = rep(c("NS", "S"), 2L))
  theme <- function() {
    current <<- 3L
    ggplot2::theme_classic()
  }
  PlotScatter3(d, test_method = "none", cor_method = "none", theme_use = theme)
  expect_identical(closed, 2L)
})

test_that("scatter group recoding uses factor codes and keeps row names", {
  value <- ordered(rep(c("B", "A", NA, "C"), 250L), levels = LETTERS[1:4])
  names(value) <- paste0("row", seq_along(value))
  order <- c("C", "A", "absent", "B")
  expected <- factor(value, levels = order)
  fn <- .scatter_group_factor
  env <- new.env(parent = environment(fn))
  env$factor <- function(x, ...) {
    if (is.factor(x) && length(x) == length(value)) stop("expanded all scatter factor labels")
    base::factor(x, ...)
  }
  environment(fn) <- env
  expect_identical(fn(value, levels = order), expected)
  expect_identical(fn(value), factor(value, levels = vctrs::vec_unique(value)))
})

test_that("complete scatter correlations avoid copying pair coordinates", {
  x <- as.double(1:80)
  y <- sqrt(x)
  fn <- .scatter_cor_test
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, i, ...) {
    if (length(x) == 80L && is.logical(i) && all(i)) stop("copied complete paired coordinates")
    base::'['(x, i, ...)
  }
  environment(fn) <- env
  expect_identical(fn(x, y, "pearson"), .scatter_cor_test(x, y, "pearson"))
  x[3L] <- NA_real_
  expect_identical(fn(x, y, "pearson"), .scatter_cor_test(x, y, "pearson"))
})

test_that("paired scatter cleanup accepts a previously closed owned device", {
  current <- 1L
  testthat::local_mocked_bindings(
    dev.cur = function() current,
    pdf = function(...) current <<- 2L,
    dev.list = function() NULL,
    dev.off = function(...) stop("closed an already closed temporary device"),
    .package = "grDevices")
  testthat::local_mocked_bindings(ggplotGrob = function(...) grid::nullGrob(), .package = "ggplot2")
  d <- data.frame(Control = 1:4, Treat = c(2, 4, 3, 7), group = rep(c("NS", "S"), 2))
  expect_no_error(PlotScatter3(d, test_method = "none", cor_method = "none",
    theme_use = ggplot2::theme_classic))
})

test_that("numeric scatter categories format a compact label dictionary", {
  x <- rep(c(1, 1 + 2^-50, 2, NA_real_, NaN), 400)
  levels <- c(2, 1 + 2^-50, 1, NA_real_, NaN)
  expected <- .scatter_group_factor(x, levels)
  fn <- .scatter_group_factor
  environment(fn) <- list2env(list(as.character = function(x, ...) {
    if (is.numeric(x) && length(x) > 20L) stop("numeric scatter label expansion")
    base::as.character(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(x, levels), expected)
  names(x) <- paste0("row", seq_along(x))
  expect_identical(fn(x, levels), .scatter_group_factor(x, levels))
})

test_that("scatter group inference reuses complete ordinary values", {
  d <- data.frame(x = 1:8, y = c(3, 5, 2, 8, 6, 4, 1, 7), group = rep(c("A", "B"), each = 4))
  fn <- PlotScatter3
  environment(fn) <- list2env(list(is.na = function(x) {
    if (identical(x, d$group)) stop("complete scatter group missingness rescan")
    base::is.na(x)
  }), parent = environment(fn))
  expected <- PlotScatter3(d, x = "x", y = "y", group = "group", test_method = "none", cor_method = "none")
  result <- fn(d, x = "x", y = "y", group = "group", test_method = "none", cor_method = "none")
  expect_identical(result$data, expected$data)
})

test_that("scatter group matching constructs factors from existing positions", {
  fn <- .scatter_group_factor
  env <- new.env(parent = environment(fn))
  env$factor <- function(x, ...) {
    if (length(x) > 10L) stop("rebuilt already matched scatter categories")
    base::factor(x, ...)
  }
  environment(fn) <- env
  inputs <- list(
    list(x = rep(c("a", "c", NA_character_, "b"), 30L), levels = c("c", "b", "a")),
    list(x = rep(c(1L, NA, 3L, 9L), 30L), levels = c(3L, 1L)),
    list(x = rep(c(2.1, 3.1, NA, NaN), 30L), levels = c(NA_real_, 3.1, 2.1, NaN))
  )
  for (input in inputs) {
    names(input$x) <- as.character(seq_along(input$x))
    expect_identical(fn(input$x, input$levels), .scatter_group_factor(input$x, input$levels))
  }
})

test_that("complete ordinary scatter pairs need no case mask", {
  x <- seq(1, 50)
  y <- x + sin(x)
  expected <- .scatter_cor_test(x, y, "pearson")
  original <- stats::complete.cases
  local_mocked_bindings(complete.cases = function(...) {
    args <- list(...)
    if (identical(sys.function(sys.parent()), .scatter_cor_test) &&
        length(args) == 2L && all(lengths(args) == 50L) && !anyNA(args, recursive = TRUE))
      stop("allocated a complete scatter mask")
    original(...)
  }, .package = "stats")
  actual <- .scatter_cor_test(x, y, "pearson")
  expect_identical(actual$estimate, expected$estimate)
  expect_identical(actual$p.value, expected$p.value)
  y[3L] <- NA_real_
  expect_equal(unname(.scatter_cor_test(x, y, "pearson")$estimate),
    stats::cor(x, y, use = "complete.obs"))
})

test_that("default numeric scatter groups reuse observed levels for exact labels", {
  values <- rep(c(1 + .Machine$double.eps, NA, 1, 2, NaN), 400L)
  names(values) <- as.character(seq_along(values))
  fn <- .scatter_group_factor
  env <- new.env(parent = environment(fn))
  env$unique <- function(x, ...) {
    if (identical(x, values)) stop("rescanned the entire scatter group vector")
    base::unique(x, ...)
  }
  environment(fn) <- env
  out <- fn(values)
  expect_identical(out, .scatter_group_factor(values))
  expect_identical(names(out), names(values))
  expect_identical(as.integer(out)[1:5], c(1L, NA_integer_, 2L, 3L, 4L))
})

test_that("integer category labels do not scan exact integer keys", {
  x <- rep(c(-2147483647L, NA_integer_, 2147483647L, 0L), 600L)
  names(x) <- as.character(seq_along(x))
  fn <- .butterfly_category_labels
  env <- new.env(parent = environment(fn))
  env$unique <- function(x, ...) stop("probed ordinary integer labels for collisions")
  environment(fn) <- env
  expect_identical(fn(x), x)
})

test_that("scatter grouping reuses factor codes for an identical level dictionary", {
  f <- ordered(c("b", NA, "a", "b"), levels = c("b", "a", "unused"))
  names(f) <- letters[1:4]
  fn <- .scatter_group_factor
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(current_levels)) && identical(x, table))
      stop("rematched an identical scatter factor dictionary")
    base::match(x, table, ...)
  }), parent = environment(fn))
  expect_identical(fn(f, levels(f)), f)
  expect_identical(fn(f, c("a", "b")), .scatter_group_factor(f, c("a", "b")))
})

test_that("complete default scatter groups keep first occurrence codes without rematching", {
  x <- c(third = "z", first = "a", empty = "", repeated = "z")
  fn <- .scatter_group_factor
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(value)) && length(x) == 4L && !anyNA(x))
      stop("rematched all observations to default scatter groups")
    base::match(x, table, ...)
  }), parent = environment(fn))
  for (values in list(x, c(3L, -1L, 10L, 3L), c(TRUE, FALSE, TRUE, FALSE), character())) {
    expect_identical(fn(values), .scatter_group_factor(values))
  }
  expect_identical(fn(c(x, NA)), .scatter_group_factor(c(x, NA)))
})

test_that("complete typed scatter groups avoid selecting nonexistent missing labels", {
  fn <- .scatter_group_factor
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(i), quote(is.na(combined))) && !any(i))
      stop("selected nonexistent missing typed scatter labels")
    base::"["(x, i, ...)
  }), parent = environment(fn))
  d <- as.Date("2026-01-01") + c(3, 1, 3, 2)
  for (values in list(d, c(d, NA))) {
    expect_identical(fn(values), .scatter_group_factor(values))
  }
})

test_that("ordinary Pearson input uses extrema instead of a vector finite mask", {
  x <- (1:80) * 1e-180
  y <- (1:80 + cos(1:80)) * 1e-180
  fn <- .scatter_cor_test
  environment(fn) <- list2env(list(is.finite = function(x) {
    if (length(x) > 2L) stop("allocated a Pearson coordinate finiteness mask")
    base::is.finite(x)
  }), parent = environment(fn))
  expect_identical(fn(x, y, "pearson"), .scatter_cor_test(x, y, "pearson"))
  y[5L] <- NA_real_
  expect_identical(fn(x, y, "pearson"), .scatter_cor_test(x, y, "pearson"))
})

test_that("complete paired scatter coordinates avoid constructing a joined range input", {
  withr::local_options(lifecycle_verbosity = "quiet")
  d <- data.frame(x = c(-2, 0, 1.5, 3), y = c(-1, 2, 2.5, 4), group = c("A", "B", "A", "B"))
  fn <- PlotScatter3
  environment(fn) <- list2env(list(range = function(..., na.rm = FALSE, finite = FALSE) {
    args <- list(...)
    if (length(args) == 2L && all(lengths(args) == 4L) && all(is.finite(unlist(args))))
      stop("joined both paired scatter axes for automatic limits")
    base::range(..., na.rm = na.rm, finite = finite)
  }), parent = environment(fn))
  draw <- function(f) suppressMessages(f(d, x = "x", y = "y", group = "group",
    cor_method = "none", test_method = "none"))
  a <- draw(fn)
  b <- draw(PlotScatter3)
  expect_identical(a[[1L]]$scales$get_scales("x")$limits, b[[1L]]$scales$get_scales("x")$limits)
})

test_that("scatter marginal annotations skip filtering complete axes", {
  d <- data.frame(x = seq(-1, 3, length.out = 12L), y = c(29:23, 50:46), g = rep(c("A", "B"), each = 6L))
  fn <- PlotScatter2
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(z)) && !missing(i) && is.logical(i) && all(i))
      stop("filtered complete scatter annotation coordinates")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(fn))
  draw <- function(f) {
    p <- f(d, "x", "y", "g", annot_text = "result")
    p[[1L]]$layers[[length(p[[1L]]$layers)]]$data
  }
  expect_identical(draw(fn), draw(PlotScatter2))
})

test_that("unique inferred scatter groups retain their original value sequence", {
  fn <- .scatter_group_factor
  environment(fn) <- list2env(list(duplicated = function(x, ...) {
    if (identical(substitute(x), quote(ids))) stop("built duplicate masks for unique scatter groups")
    base::duplicated(x, ...)
  }), parent = environment(fn))
  for (x in list(c(c = "c", b = "b", a = "a"), c(z = 40L, y = 10L, x = -3L), c(TRUE, FALSE))) {
    expect_identical(fn(x), factor(x, levels = unique(x)))
  }
})

test_that("factor scatter groups reuse complete label dictionaries", {
  x <- ordered(c("a", "b", "a", NA), levels = c("a", "b"))
  fn <- .scatter_group_factor
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(labels)) && identical(substitute(i), quote(!is.na(labels))) && all(i))
      stop("filtered a complete factor level dictionary")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(fn))
  expect_identical(fn(x, c("b", "a")), .scatter_group_factor(x, c("b", "a")))
  expect_identical(fn(x, c("b", "a", NA)), .scatter_group_factor(x, c("b", "a", NA)))
})

test_that("complete in-window scatter differences avoid an extra histogram slice", {
  d <- data.frame(Control = 1:8, Treat = 1:8 + rep(c(-.8, -.4, .4, .8), 2L),
    group = rep(c("A", "B"), 4L))
  fn <- PlotScatter3
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(diff_values)) && is.logical(i) && length(i) && all(i))
      stop("copied all visible paired histogram differences")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(fn))
  expect_s3_class(fn(d, test_method = "none", cor_method = "none",
    show_refline = FALSE, hist_bins = 3L, hist_x_limits = c(-1, 1)), "patchwork")
})

test_that("numeric scatter groups keep the complete level label sequence", {
  x <- c(a = 1.1, b = 3.8, c = NA_real_, d = 2.6)
  fn <- .scatter_group_factor
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(level_labels)) && is.logical(i) && all(i))
      stop("rebuilt numeric scatter labels with no omitted levels")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(fn))
  for (v in list(c(3.8, 1.1, 2.6), c(3.8, NA_real_, 2.6))) {
    expect_identical(fn(x, levels = v), .scatter_group_factor(x, levels = v))
  }
})

test_that("complete double scatter groups reuse their first appearance codes", {
  x <- stats::setNames(c(1 + 2^-52, 1, Inf, 1, 1 + 2^-52), letters[1:5])
  fn <- .scatter_group_factor
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (length(x) == 5L) stop("rematched complete numeric scatter groups")
    base::match(x, table, ...)
  }), parent = environment(fn))
  out <- fn(x)
  expect_identical(as.integer(out), c(1L, 2L, 3L, 2L, 1L))
  expect_identical(names(out), names(x))
  expect_identical(levels(out), c("1.0000000000000002", "1", "Inf"))
})

test_that("complete integer64 correlation vectors avoid a missingness scan", {
  skip_if_not_installed("bit64")
  x <- bit64::as.integer64("9007199254740993") + bit64::as.integer64(1:80)
  y <- as.double((1:80)^2)
  fn <- .scatter_cor_test
  environment(fn) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(value)) && inherits(x, "integer64") && !anyNA(x)) stop("allocated the complete integer64 axis mask")
    base::is.na(x)
  }), parent = environment(fn))
  expected <- stats::cor.test(as.double(0:79), y, method = "pearson")
  expect_equal(fn(x, y, "pearson")$estimate, expected$estimate)
  expect_equal(fn(x, y, "pearson")$p.value, expected$p.value)
  x[2L] <- NA
  expect_equal(fn(x, y, "pearson")$estimate, .scatter_cor_test(x, y, "pearson")$estimate)
})

test_that("scatter reuses the grouping factor shared by colour and shape", {
  d <- data.frame(x = 1:8, y = 2:9, group = rep(c("b", "a"), each = 4L))
  calls <- 0L
  fn <- PlotScatter2
  environment(fn) <- list2env(list(.scatter_group_factor = function(...) {
    calls <<- calls + 1L
    if (calls > 1L) stop("factored the shared scatter group twice")
    .scatter_group_factor(...)
  }), parent = environment(fn))
  draw <- function(f) f(d, x = "x", y = "y", group = "group", group2 = "group")
  p <- draw(fn)
  expect_identical(calls, 1L)
  expect_identical(p[[1L]]$data$group, draw(PlotScatter2)[[1L]]$data$group)
})

test_that("complete ordered scatter palette mappings skip a missing-key comparison", {
  d <- data.frame(x = 1:6, y = 2:7, group = rep(c("a", "b"), each = 3L))
  fn <- PlotScatter2
  environment(fn) <- list2env(list(setdiff = function(x, y, ...) {
    if (identical(x, c("a", "b")) && identical(x, y))
      stop("searched an already aligned scatter palette for missing mappings")
    base::setdiff(x, y, ...)
  }), parent = environment(fn))
  draw <- function(f, colors) f(d, x = "x", y = "y", group = "group", colors = colors)
  colors <- c(a = "red", b = "blue")
  expect_identical(draw(fn, colors)[[1L]]$data, draw(PlotScatter2, colors)[[1L]]$data)
  expect_error(draw(fn, c(a = "red")), "missing mappings for: b")
})

test_that("automatic scatter histogram endpoints avoid a finite difference copy", {
  d <- data.frame(Control = 1:10, Treat = 1:10 + c(-4, -2, 0, 1, 3, 4, 2, -1, 5, 6),
                  group = rep(c("NS", "S"), 5L))
  fn <- PlotScatter3
  environment(fn) <- list2env(list(abs = function(x) {
    if (identical(substitute(x), quote(finite_diff))) stop("calculated absolute values of all paired differences")
    base::abs(x)
  }), parent = environment(fn))
  inset <- NULL
  local_mocked_bindings(ggplotGrob = function(p, ...) {
    inset <<- p
    grid::nullGrob()
  }, .package = "ggplot2")
  draw <- function(f, data) {
    suppressWarnings(f(data, test_method = "none", cor_method = "none"))
    list(limits = inset$scales$get_scales("x")$limits, counts = suppressWarnings(ggplot2::layer_data(inset, 1L)$count))
  }
  expect_identical(draw(fn, d), draw(PlotScatter3, d))
  d$Treat[1L] <- NA
  expect_identical(draw(fn, d), draw(PlotScatter3, d))
})

test_that("scatter bounds first-occurrence hashing by observed groups", {
  x <- stats::setNames(rep(c(1 + 2^-52, 1, Inf), 5), letters[1:15])
  fn <- .scatter_group_factor
  environment(fn) <- list2env(list(duplicated = function(x, ..., nmax = NA_integer_) {
    if (is.integer(x) && length(x) == 15L) expect_identical(nmax, 3L)
    base::duplicated(x, ..., nmax = nmax)
  }), parent = environment(fn))
  expected <- structure(rep(1:3, 5), names = names(x),
                        levels = c("1.0000000000000002", "1", "Inf"), class = "factor")
  expect_identical(fn(x), expected)
  expect_identical(fn(rep("a", 20)), factor(rep("a", 20)))
  expect_identical(fn(numeric()), factor())
})

test_that("default marginal scatter shape legend uses native inside coordinates", {
  withr::local_options(lifecycle_verbosity = "warning")
  d <- data.frame(x = 1:8, y = 2:9, colour = rep(c("b", "a"), each = 4L),
                  shape = rep(c("j", "k"), 4L))
  expect_warning(p <- PlotScatter2(d, "x", "y", "colour", group2 = "shape"), NA)
  expect_identical(p[[1L]]$theme$legend.position, "inside")
  expect_equal(p[[1L]]$theme$legend.position.inside, c(.15, .15))
})

test_that("complete double scatter labels avoid full row flags", {
  f <- .scatter_group_factor
  environment(f) <- list2env(list(duplicated = function(x, ...) {
    if (length(x) == 28L) stop("allocated a row-wide scatter group flag")
    base::duplicated(x, ...)
  }), parent = environment(f))
  x <- stats::setNames(rep(c(1 + 2^-52, 1, -0, Inf), 7L), as.character(1:28))
  y <- f(x)
  expect_identical(levels(y), c("1.0000000000000002", "1", "-0", "Inf"))
  expect_identical(names(y), names(x))
  expect_identical(as.integer(y), rep(1:4, 7L))
})

test_that("unscaled scatter histograms do not divide their observations", {
  withr::local_pdf(NULL)
  d <- data.frame(x = 1:8, y = c(2, 3, 1, 5, 5, 2, 8, 9), g = rep(c("A", "B"), each = 4L))
  f <- PlotScatter3
  environment(f) <- list2env(list("/" = function(e1, e2) {
    if (identical(substitute(e1), quote(visible)) && identical(e2, 1))
      stop("divided the complete scatter differences by one")
    base::"/"(e1, e2)
  }), parent = environment(f))
  expect_no_error(f(d, "x", "y", "g", test_method = "none", cor_method = "none"))
})

test_that("automatic scatter histograms reuse the paired difference extrema", {
  withr::local_pdf(NULL)
  d <- data.frame(x = 1:8, y = c(2, 3, 1, 5, 5, 2, 8, 9), g = rep(c("A", "B"), each = 4L))
  hits <- 0L
  f <- PlotScatter3
  environment(f) <- list2env(list(min = function(...) {
    if (identical(as.list(substitute(list(...)))[[2L]], quote(diff_values))) hits <<- hits + 1L
    base::min(...)
  }), parent = environment(f))
  f(d, "x", "y", "g", test_method = "none", cor_method = "none")
  expect_identical(hits, 1L)
})

test_that("plain incomplete grouping uses one typed scatter dictionary", {
  original <- vctrs::vec_unique
  local_mocked_bindings(vec_unique = function(x, ...) {
    if (is.atomic(x) && !is.object(x) && anyNA(x))
      stop("looked up incomplete ordinary groups separately")
    original(x, ...)
  }, .package = "vctrs")
  for (x in list(c("b", NA, "a", "b"), c(3L, NA, 1L, 3L), c(TRUE, NA, FALSE, TRUE))) {
    names(x) <- letters[1:4]
    expect_identical(.scatter_group_factor(x), factor(x, levels = unique(x)))
  }
  expect_identical(.scatter_group_factor(c(NA_character_, NA_character_)), factor(rep(NA_character_, 2L)))
})

test_that("scatter axes need no duplicate scan for their two validated names", {
  d <- data.frame(a = 1:16, b = c(1.2, 5.4, 2.3, 7.7, 13.1, 4.4, 6.8, 8.9, 16.1, 11.2, 12.3, 2.4, 9.7, 6.7, 10.1, 14.2), g = rep(c("low", "high"), each = 8L))
  for (entry in list(PlotScatter1, PlotScatter2, PlotScatter3)) {
    fn <- entry
    environment(fn) <- list2env(list(unique = function(x, ...) {
      if (identical(substitute(x), quote(c(x, y)))) stop("hashed a pair of scatter axis names")
      base::unique(x, ...)
    }), parent = environment(fn))
    expect_true(inherits(fn(d, "a", "b", "g"), "ggplot"))
  }
})

test_that("complete scatter differences do not request NA removal for the median", {
  d <- data.frame(x = 1:6, y = c(2, 3, 5, 7, 8, 11), group = rep(c("a", "b"), 3L))
  median <- stats::median
  seen <- logical()
  local_mocked_bindings(median = function(x, na.rm = FALSE, ...) {
    if (identical(substitute(x), quote(diff_values))) seen <<- c(seen, na.rm)
    median(x, na.rm = na.rm, ...)
  }, .package = "stats")
  run <- function(data) PlotScatter3(data, "x", "y", "group", test_method = "none", cor_method = "none")
  p <- run(d)
  d$y[6L] <- NA_real_
  q <- suppressWarnings(run(d))
  expect_identical(seen, c(FALSE, TRUE))
  expect_s3_class(p, "patchwork")
  expect_s3_class(q, "patchwork")
})

test_that("strictly ordered scatter histogram breaks need no duplicate hash", {
  fn <- PlotScatter3
  environment(fn) <- list2env(list("unique" = function(x, ...) {
    if (is.numeric(x) && length(x) == 54L && !is.unsorted(x, strictly = TRUE)) stop("unexpected unique in PlotScatter3")
    base::unique(x, ...)
  }), parent = environment(fn))
  d <- data.frame(x = 1:6, y = c(2, 3, 5, 7, 8, 11), group = rep(c("a", "b"), 3L))
  run <- function(f) f(d, "x", "y", "group", hist_bins = 53L, test_method = "none", cor_method = "none")
  got <- run(fn)
  ref <- run(PlotScatter3)
  expect_equal(ggplot2::ggplot_build(got[[2L]])$data, ggplot2::ggplot_build(ref[[2L]])$data)
})

test_that("paired scatter rejects invalid histogram ranges before calculating bins", {
  for (bad in list(c(0, 0), c(2, -2), c(0, NA_real_), c(-Inf, 3),
                   1, matrix(c(-1, 1)), c("0", "1"))) {
    expect_error(PlotScatter3(stop("data evaluated"), hist_x_limits = bad),
                 "hist_x_limits.*strictly increasing")
  }
  d <- scatter3_integer_pairs()
  lower <- min(as.double(d$Treat) - as.double(d$Control))
  upper <- max(as.double(d$Treat) - as.double(d$Control))
  limits <- c(lower - 1, upper + 3)
  panel <- scatter3_capture_inset(
    d, test_method = "none", cor_method = "none", hist_x_limits = limits
  )$inset
  expect_identical(panel$scales$get_scales("x")$limits, limits)
})

test_that("paired scatter uses only one finite coordinate per annotation axis", {
  for (arg in c("p_x", "p_y", "cor_x", "cor_y")) {
    for (bad in list(c(1, 2), matrix(1), NaN, Inf, "2", numeric())) {
      args <- list(data = quote(stop("data evaluated")))
      args[[arg]] <- bad
      expect_error(do.call(PlotScatter3, args), paste0(arg, ".*single finite"))
    }
  }
  d <- scatter3_integer_pairs()
  expect_s3_class(PlotScatter3(d, test_method = "none", cor_method = "none",
    p_x = stop("unused"), p_y = stop("unused"),
    cor_x = stop("unused"), cor_y = stop("unused")), "patchwork")
})

test_that("single scatter marginals inherit each trained numeric coordinate range", {
  d <- data.frame(x = 1:6, y = 1:6, g = rep(c("A", "B"), 3L))
  build <- function(plot) ggplot2::ggplot_build(plot)$layout$panel_params[[1L]]
  for (limits in list(list(), list(xlim = c(0, 4)), list(ylim = c(0, 4)))) {
    p <- do.call(scatter1_capture_panels,
      c(list(d, "x", "y", "g", marginal_type = "violin", box_jitter = FALSE,
             show_ellipse = FALSE), limits))$panels
    main <- build(p$main)
    expect_equal(build(p$top)$x.range, main$x.range)
    expect_equal(build(p$right)$y.range, main$y.range)
  }
})

test_that("paired scatter does not round nonzero tiny medians to a displayed zero", {
  for (shift in c(1e-4, -1e-4, 0, 0.239)) {
    d <- data.frame(Control = rep(0, 6L), Treat = rep(shift, 6L),
                    group = rep(c("A", "B"), 3L))
    inset <- scatter3_capture_inset(d, test_method = "none", cor_method = "none")$inset
    label <- ggplot2::layer_data(inset, 3L)$label
    reference <- if (abs(shift) >= 0.005) round(shift, 2L) else shift
    expect_equal(as.numeric(label), reference)
    expect_equal(ggplot2::layer_data(inset, 2L)$x, shift)
  }
})

test_that("dual scatter legends omit unused entries in reusable named palettes", {
  d <- data.frame(x = 1:6, y = 6:1, g = rep(c("b", "a"), 3L),
                  h = rep(c("Team1", "Team2"), each = 3L))
  colors <- c(a = "red", b = "blue", color_extra = "green")
  shapes <- c(Team1 = 16, Team2 = 17, shape_extra = 18)
  fills <- c(Team1 = "gold", Team2 = "grey", fill_extra = "black")
  p <- PlotScatter2(d, "x", "y", "g", group2 = "h", colors = colors,
                    shapes = shapes, fill_colors_shape = fills)
  labels <- scatter_grob_labels(ggplot2::ggplotGrob(p[[6L]]))
  expect_true(all(c("a", "b", "Team1", "Team2") %in% labels))
  expect_false(any(grepl("_extra", labels, fixed = TRUE)))
  points <- ggplot2::layer_data(p[[1L]], 1L)
  expect_identical(points$colour, unname(colors[d$g]))
  expect_identical(points$shape, unname(shapes[d$h]))
})

test_that("paired scatter validates its explicit main axis range separately from the inset", {
  for (bad in list(1, c(NA_real_, 4), c(0, Inf), matrix(c(0, 4)),
                   c("0", "4"), c(2, 2))) {
    expect_error(PlotScatter3(stop("data evaluated"), axis_limits = bad),
                 "axis_limits.*distinct finite")
  }
  d <- data.frame(Control = 1:8, Treat = c(1, 2, 4, 6, 3, 1, 7, 9),
                  group = rep(c("A", "B"), 4L))
  p <- scatter3_capture_inset(d, axis_limits = c(0, 10),
    hist_x_limits = c(-5, 4), test_method = "none", cor_method = "none")
  expect_identical(p$main$scales$get_scales("x")$limits, c(0, 10))
  expect_identical(p$inset$scales$get_scales("x")$limits, c(-5, 4))
})

test_that("coincident scatter group roles keep the colour marginal palette", {
  d <- data.frame(x = 1:8, y = 9:2, g = rep(c("a", "b"), 4))
  colors <- c(a = "red", b = "blue")
  shapes <- c(a = 17L, b = 18L)
  p <- PlotScatter2(d, "x", "y", "g", group2 = "g", colors = colors,
                    shapes = shapes, fill_colors_shape = c(a = "orange", b = "green"))
  for (side in 2:3) {
    layer <- ggplot2::layer_data(p[[side]], 1L)
    expect_identical(layer$fill, unname(colors))
  }
  expect_identical(ggplot2::layer_data(p[[1L]], 1L)$shape, unname(shapes[d$g]))
})

test_that("scatter correlations omit nonfinite pairs before estimating correlations", {
  d <- data.frame(x = c(1, 4, 2, 6, Inf, 7, NA), y = c(2, 1, 3, 5, -1, -Inf, 0),
                  g = rep(c("a", "b"), length.out = 7))
  for (method in c("pearson", "spearman", "kendall")) {
    expected <- stats::cor.test(d$x[1:4], d$y[1:4], method = method)
    result <- .scatter_cor_test(d$x, d$y, method)
    expect_equal(result$estimate, expected$estimate)
    expect_equal(result$p.value, expected$p.value)
    plot <- scatter3_capture_inset(d, "x", "y", "g", show_refline = FALSE,
      test_method = "none", cor_method = method)
    label <- ggplot2::layer_data(plot$main, 2L)$label
    expect_match(label, paste0(" = ", round(expected$estimate, 3), ","), fixed = TRUE)
  }
  expect_true(is.na(.scatter_cor_test(c(1, 2, Inf), c(1, 2, 3), "pearson")$estimate))
})

test_that("paired scatter tests and medians use finite paired differences", {
  d <- data.frame(Control = c(1, 2, 3, Inf, Inf, 1),
                  Treat = c(2, 4, 9, Inf, 4, Inf),
                  group = rep(c("A", "B"), 3))
  # Only differences 1, 2 and 6 are eligible for the inset median and test.
  plot <- scatter3_capture_inset(d, test_method = "t.test", cor_method = "none",
                               show_refline = FALSE)
  inset <- suppressWarnings(ggplot2::ggplot_build(plot$inset))
  expect_equal(inset$data[[2L]]$x, 2)
  expect_equal(inset$data[[3L]]$label, 2)
  p <- stats::t.test(c(1, 2, 6))$p.value
  expect_identical(ggplot2::layer_data(plot$main, 2L)$label,
                   paste0("p = ", format.pval(p, digits = 2L)))
})

test_that("reused marginal grouping does not force an unused shape fill mapping", {
  d <- data.frame(x = 1:14, y = 14:1, g = rep(LETTERS[1:7], 2L),
                  h = rep(letters[1:7], 2L))
  shapes <- stats::setNames(15:21, LETTERS[1:7])
  p <- PlotScatter2(d, "x", "y", "g", group2 = "g", shapes = shapes,
                    fill_colors_shape = stop("unused palette"))
  expect_identical(ggplot2::layer_data(p[[1L]], 1L)$shape, unname(shapes[d$g]))
  expect_error(PlotScatter2(d, "x", "y", "g", group2 = "h", shapes = unname(shapes)),
               "fill_colors_shape")
})

test_that("Use the finite extent for a constant paired scatter median", {
  d <- data.frame(x = 1:12, y = 2:13, group = rep(c("a", "b"), each = 6L))
  original <- stats::median
  local_mocked_bindings(median = function(x, ...) {
    if (identical(substitute(x), quote(diff_values))) stop("computed a sample median for a constant difference")
    original(x, ...)
  }, .package = "stats")
  withr::local_pdf(NULL)
  expect_no_error(PlotScatter3(d, "x", "y", "group", test_method = "none", cor_method = "none"))
})

test_that("Count the single occupied histogram bin for constant scatter differences", {
  d <- data.frame(x = 1:12, y = 3:14, g = rep(c("a", "b"), each = 6L))
  original <- graphics::hist
  local_mocked_bindings(hist = function(x, ...) {
    if (identical(substitute(x), quote(visible))) stop("built an auxiliary histogram of constant differences")
    original(x, ...)
  }, .package = "graphics")
  withr::local_pdf(NULL)
  expect_no_error(PlotScatter3(d, "x", "y", "g", test_method = "none", cor_method = "none"))
})

test_that("Locate the median of sorted paired scatter differences", {
  n <- 1024L
  d <- data.frame(x = seq_len(n), y = 2 * seq_len(n), group = rep(c("a", "b"), length.out = n))
  original <- stats::median
  local_mocked_bindings(median = function(x, ...) {
    if (identical(substitute(x), quote(diff_values))) stop("selected a median by sorting ordered differences")
    original(x, ...)
  }, .package = "stats")
  withr::local_pdf(NULL)
  expect_no_error(PlotScatter3(d, "x", "y", "group", test_method = "none", cor_method = "none"))
})

test_that("Pearson correlation preserves variation at a large offset", {
  y <- c(0, 0, 1, 0, 2, 3)
  for (offset in c(2^50, 2^52, -2^54)) {
    x <- offset + c(0, 1, 0, 0, 2, 0) * abs(offset / 2^52)
    expected <- stats::cor.test(x - x[1L], y, method = "pearson")
    result <- .scatter_cor_test(x, y, "pearson")
    expect_equal(result$estimate, expected$estimate, tolerance = 1e-12)
    expect_equal(result$p.value, expected$p.value, tolerance = 1e-12)
  }
})

test_that("Ordered integer scatter groups avoid hashing", {
  labels <- setNames(seq.int(-50L, 3999L), paste0("r", 1:4050))
  expected <- factor(labels, levels = unname(labels))
  testthat::local_mocked_bindings(vec_group_id = function(...) stop("hashed ordered integer scatter groups"),
                                 .package = "vctrs")
  expect_identical(.scatter_group_factor(labels), expected)
})

test_that("A complete binary scatter factor uses its code order without unique", {
  d <- data.frame(Control = seq_len(1600L), Treat = seq_len(1600L) + 3,
                  group = ordered(rep(c("later", "earlier"), 800L), levels = c("earlier", "later")))
  show <- function() scatter3_capture_inset(d, show_refline = FALSE, test_method = "none",
                                           cor_method = "none")$main$data[["group"]]
  expected <- show()
  original <- vctrs::vec_unique
  local_mocked_bindings(vec_unique = function(x, ...) {
    if (identical(substitute(x), quote(observed)) && length(x) > 1024L)
      stop("hashed an existing binary factor")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(show(), expected)
  expect_identical(levels(expected), c("later", "earlier"))
})

test_that("Unpaired integer64 extremes cannot erase the precision of Pearson coordinates", {
  skip_if_not_installed("bit64")
  offset <- bit64::as.integer64("2305843009213693952")
  x <- c(offset + bit64::as.integer64(0:5), bit64::as.integer64(c(-1, 10)))
  y <- c(11, 18, 13, 12, 30, 15, NA_real_, Inf)
  expected <- stats::cor.test(0:5, y[1:6])
  a <- .scatter_cor_test(x, y, "pearson")
  b <- .scatter_cor_test(y, x, "pearson")
  expect_equal(a$estimate, expected$estimate)
  expect_equal(a$p.value, expected$p.value)
  expect_equal(b$estimate, expected$estimate)
  expect_equal(b$p.value, expected$p.value)
  f <- .scatter_cor_test
  environment(f) <- list2env(list(is.na = function(value) {
    if ((identical(substitute(value), quote(x)) || identical(substitute(value), quote(y))) &&
        inherits(value, "integer64") && length(value) == 6L)
      stop("allocated the complete integer64 pair mask")
    base::is.na(value)
  }), parent = environment(f))
  expect_equal(f(x[1:6], y[1:6], "pearson")$estimate, expected$estimate)
})

test_that("Descending paired differences need no second median selection", {
  n <- 1800L
  d <- data.frame(Control = seq_len(n), Treat = n + 1,
                  group = rep(c("NS", "S"), length.out = n))
  run <- function() scatter3_capture_inset(d, show_refline = FALSE, test_method = "none",
                                           cor_method = "none")$inset
  median_data <- function(p) lapply(p$layers, function(layer) {
    if (is.data.frame(layer$data) && "median_diff" %in% names(layer$data)) layer$data
  })
  expected <- median_data(run())
  original <- stats::median
  local_mocked_bindings(median = function(x, ...) {
    if (length(x) == n) stop("selected the median of descending paired differences again")
    original(x, ...)
  }, .package = "stats")
  expect_identical(median_data(run()), expected)
  expect_true(any(vapply(expected, function(x) is.data.frame(x) && x$median_diff == 900.5, logical(1))))
})

test_that("One declared scatter factor level avoids rediscovering observed labels", {
  v <- ordered(rep(c("X", NA_character_), 1200L), levels = "X")
  names(v) <- paste0("row", seq_along(v))
  f <- .scatter_group_factor
  expected <- f(v)
  original <- vctrs::vec_unique
  local_mocked_bindings(vec_unique = function(x, ...) {
    if (is.factor(x) && length(x) >= 1024L) stop("rediscovered the only scatter level")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(f(v), expected)
  v[] <- NA
  expect_identical(levels(f(v)), character())
  expect_identical(as.integer(f(v)), rep.int(NA_integer_, length(v)))
})

test_that("Large distinct ordered scatter strings use their existing positions", {
  v <- setNames(sprintf("key%04d", 1:1500), paste0("row", seq_len(1500L)))
  fn <- .scatter_group_factor
  expected <- fn(v)
  original <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.character(x) && identical(x, v)) stop("grouped distinct ordered scatter text")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(fn(v), expected)
  expect_identical(levels(fn(v)), unname(v))
  expect_identical(as.integer(fn(v)), seq_along(v))
})

test_that("Exact scatter group keys preserve supplied integer64 level order", {
  skip_if_not_installed("bit64")
  levels <- bit64::as.integer64(c("9007199254740993", "9007199254740992", NA, "9007199254740994"))
  values <- levels[rep(c(2L, 1L, 3L), 540L)]
  names(values) <- paste0("row", seq_along(values))
  fn <- .scatter_group_factor
  environment(fn) <- list2env(list(.butterfly_category_labels = function(x) {
    if (inherits(x, "integer64")) stop("formatted all integer64 scatter group rows")
    .butterfly_category_labels(x)
  }), parent = environment(fn))
  out <- fn(values, levels)
  expect_identical(out, .scatter_group_factor(values, levels))
  expect_identical(base::levels(out), as.character(levels[c(1L, 2L, 4L)]))
  expect_identical(names(out), names(values))
})

test_that("Complete binary scatter groups retain their first-seen order", {
  n <- 1100L
  d <- data.frame(x = seq_len(n), y = seq_len(n) + cos(seq_len(n)),
                  flag = rep(c(TRUE, FALSE), n / 2L))
  run <- function() PlotScatter3(d, "x", "y", "flag", test_method = "none", cor_method = "none",
                                  hist_x_limits = c(-2, 2), hist_bins = 16L,
                                  theme_use = ggplot2::theme_classic())[[1L]]$data
  expected <- run()
  original <- vctrs::vec_unique
  local_mocked_bindings(vec_unique = function(x, ...) {
    if (identical(substitute(x), quote(observed)) && is.logical(x) && length(x) == n)
      stop("hashed complete binary scatter labels")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), expected)
  expect_identical(levels(expected$flag), c("TRUE", "FALSE"))
  d$flag[] <- FALSE
  expect_error(run(), "exactly 2 levels")
})

test_that("Dense scatter factors keep observed order without rehashing the strings", {
  levs <- c("b", "c", "a", "unused")
  raw <- rep(c("a", "b", NA, "c"), 360L)
  x <- ordered(raw, levels = levs)
  names(x) <- paste0("r", seq_along(x))
  f <- .scatter_group_factor
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(current_levels))) stop("matched scatter group level strings")
    base::match(x, table, ...)
  }), parent = environment(f))
  expect_identical(f(x), .scatter_group_factor(x))
  expect_identical(levels(f(x)), c("a", "b", "c"))
  expect_identical(names(f(x)), names(x))
})

test_that("Scatter and marginal panels share one base theme construction", {
  d <- data.frame(x = 1:20, y = sin(1:20), group = rep(c("A", "B"), 10L),
                  shape = rep(letters[1:4], each = 5L))
  draw <- function() PlotScatter2(d, "x", "y", "group", group2 = "shape", show_cor = FALSE)
  expected <- draw()
  theme <- ggplot2::theme_test
  calls <- 0L
  local_mocked_bindings(theme_test = function(...) {
    if (identical(substitute(list(...))[[2L]], quote(base_size))) {
      calls <<- calls + 1L
      if (calls > 1L) stop("built the scatter base theme again for a margin")
    }
    theme(...)
  }, .package = "ggplot2")
  actual <- draw()
  expect_identical(lapply(seq_len(length(actual)), function(i) actual[[i]]$theme),
                   lapply(seq_len(length(expected)), function(i) expected[[i]]$theme))
  expect_identical(calls, 1L)
})

test_that("Whole double scatter level selectors retain integer membership and order", {
  values <- stats::setNames(rep(c(2L, 7L, -1L, NA_integer_), 350L), paste0("r", 1:1400))
  levels <- c(7, 2, 3, -1)
  f <- .scatter_group_factor
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(value)) && length(x) == 1400L)
      stop("rediscovered integer observations for exact double scatter levels")
    base::unique(x, ...)
  }), parent = environment(f))
  expect_identical(f(values, levels), .scatter_group_factor(values, levels))
  expect_identical(base::levels(f(values, levels)), as.character(levels))
})

test_that("Scatter marginal guides share one theme and retain both named legends", {
  margin_vars <- list(list(label = "Site", fill = c(A = "#A62541", B = "#34BA66")),
                      list(label = "Batch", fill = c(X = "#325ECB", Y = "#23BEAD")))
  calls <- 0L
  old_theme <- ggplot2::theme
  local_mocked_bindings(theme = function(...) {
    args <- list(...)
    if (identical(args$legend.position, "right") && identical(args$legend.title$size, 9)) {
      calls <<- calls + 1L
      if (calls > 1L) stop("rebuilt the scatter marginal legend theme")
    }
    old_theme(...)
  }, .package = "ggplot2")
  plot <- .make_scatter2_legend(margin_vars, 12)
  labels <- scatter_grob_labels(ggplot2::ggplotGrob(plot))
  expect_true(all(c("Site", "Batch", "A", "B", "X", "Y") %in% labels))
  expect_identical(calls, 1L)
})

test_that("Logical scatter group discovery retains the first nonmissing direction", {
  d <- data.frame(x = seq_len(1440L), y = seq_len(1440L) + 1 / 2,
                  flag = rep(c(NA, TRUE, FALSE, TRUE), 360L))
  draw <- function() suppressWarnings(PlotScatter3(d, "x", "y", "flag",
    test_method = "none", cor_method = "none"))[[1L]]$data
  want <- draw()
  orig <- vctrs::vec_unique
  local_mocked_bindings(vec_unique = function(x, ...) {
    if (identical(substitute(x), quote(observed)) && is.logical(x) && length(x) >= 1024L)
      stop("deduplicated all observed logical scatter groups")
    orig(x, ...)
  }, .package = "vctrs")
  expect_identical(draw(), want)
  expect_identical(levels(want$flag), c("TRUE", "FALSE"))
})

test_that("Strictly ordered observed scatter codes preserve names without a row lookup", {
  n <- 1200L
  x <- ordered(seq.int(1L, 2L * n, by = 2L), levels = seq_len(2L * n))
  names(x) <- paste0("n", seq_along(x))
  f <- .scatter_group_factor
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(raw_codes)) && length(x) == n)
      stop("hashed strictly ordered scatter factor codes")
    base::unique(x, ...)
  }), parent = environment(f))
  expect_identical(f(x), .scatter_group_factor(x))
  expect_identical(names(f(x)), names(x))
})

test_that("Adjacent integer scatter groups keep their observed order around missing values", {
  n <- 1200L
  d <- data.frame(x = seq_len(n), y = seq_len(n) + .25,
                  g = rep(c(NA_integer_, -6L, -7L), n / 3L))
  run <- function() suppressWarnings(PlotScatter3(d, "x", "y", "g", test_method = "none",
                   cor_method = "none"))[[1L]]$data
  want <- run()
  original <- vctrs::vec_unique
  local_mocked_bindings(vec_unique = function(x, ...) {
    if (identical(substitute(x), quote(observed)) && is.integer(x))
      stop("deduplicated adjacent integer scatter groups")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), want)
  expect_identical(levels(want$g), c("-6", "-7"))
})

test_that("One repeated scatter numeric group keeps its names and label", {
  n <- 1500L
  values <- stats::setNames(rep.int(1.23456789012345, n), paste0("p", seq_len(n)))
  expected <- .scatter_group_factor(values)
  group <- vctrs::vec_group_id
  testthat::local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.double(x) && length(x) == n) stop("grouped a constant scatter vector")
    group(x, ...)
  }, .package = "vctrs")
  expect_identical(.scatter_group_factor(values), expected)
  expect_identical(names(.scatter_group_factor(values)), names(values))
})

test_that("Uniform textual scatter groups preserve names without group identifiers", {
  n <- 1470L
  x <- stats::setNames(rep.int("sample group", n), paste0("point", seq_len(n)))
  ref <- .scatter_group_factor(x)
  groups <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.character(x) && length(x) == n) stop("hashed one scatter group name")
    groups(x, ...)
  }, .package = "vctrs")
  expect_identical(.scatter_group_factor(x), ref)
  expect_identical(levels(ref), "sample group")
  expect_identical(names(ref), names(x))
})

test_that("Explicit logical scatter levels keep their requested order and missing codes", {
  n <- 1500L
  x <- setNames(rep(c(TRUE, NA, FALSE), n / 3L), paste0("p", seq_len(n)))
  f <- .scatter_group_factor
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (is.logical(x) && length(x) == n) stop("matched long logical scatter levels")
    base::match(x, table, ...)
  }), parent = environment(f))
  for (lv in list(c(TRUE, FALSE), c(FALSE, TRUE))) {
    expect_identical(f(x, lv), .scatter_group_factor(x, lv))
  }
})

test_that("Nonadjacent compact integer scatter levels keep their first observed order", {
  n <- 1500L
  d <- data.frame(x = seq_len(n), y = seq_len(n) + .5,
                  g = rep(c(NA_integer_, 15L, 3L), n / 3L))
  draw <- function() suppressWarnings(PlotScatter3(d, "x", "y", "g",
                     test_method = "none", cor_method = "none"))[[1L]]$data
  expected <- draw()
  original <- vctrs::vec_unique
  local_mocked_bindings(vec_unique = function(x, ...) {
    if (identical(substitute(x), quote(observed)) && is.integer(x) && length(x) >= 1000L)
      stop("grouped two compact nonadjacent scatter codes")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(draw(), expected)
  expect_identical(levels(expected$g), c("15", "3"))
})

test_that("Decreasing distinct scatter factor codes keep encounter order", {
  n <- 1300L
  ids <- seq.int(2L * n, 2L, by = -2L)
  labels <- paste0("g", seq_len(3L * n))
  x <- structure(ids, levels = labels, class = c("ordered", "factor"))
  names(x) <- paste0("r", seq_len(n))
  f <- .scatter_group_factor
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(raw_codes))) stop("deduplicated decreasing scatter factor codes")
    base::unique(x, ...)
  }), parent = environment(f))
  expected <- structure(seq_len(n), names = names(x), levels = labels[ids], class = class(x))
  expect_identical(f(x), expected)
})

test_that("Sparse missing rows preserve the first two paired scatter groups", {
  n <- 1310L
  d <- data.frame(x = seq_len(n), y = 1 + seq_len(n), g = factor(rep(c(NA, "B", "A", "B"),
    length.out = n), levels = c("A", "B")))
  run <- function() PlotScatter3(d, "x", "y", "g", test_method = "none", cor_method = "none")[[1L]]$data
  expect <- run()
  distinct <- vctrs::vec_unique
  testthat::local_mocked_bindings(vec_unique = function(x, ...) {
    if (identical(substitute(x), quote(observed))) stop("gathered observed scatter factor rows")
    distinct(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), expect)
  expect_identical(levels(run()[["g"]]), c("B", "A"))
})

test_that("Repeated factor runs preserve exact scatter categories and row names", {
  n <- 1400L
  dictionary <- paste0("key", seq_len(4000L))
  first <- rep(seq.int(3L, by = 2L, length.out = n / 2L), each = 2L)
  f <- .scatter_group_factor
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(raw_codes))) stop("hashed ordered repeated scatter factor codes")
    base::unique(x, ...)
  }), parent = environment(f))
  for (codes in list(first, rev(first))) {
    x <- structure(codes, names = paste0("r", seq_len(n)), levels = dictionary,
                   class = c("ordered", "factor"))
    expected <- structure(rep(seq_len(n / 2L), each = 2L), names = names(x),
                          levels = dictionary[unique(codes)], class = class(x))
    expect_identical(f(x), expected)
  }
})

test_that("Two ordered double scatter groups preserve their observed labels", {
  n <- 1450L
  d <- data.frame(x = seq_len(n) / n, y = seq_len(n) / n + .1,
                  g = rep(c(5.25, 1.75), each = n / 2L))
  run <- function() PlotScatter3(d, "x", "y", "g", test_method = "none", cor_method = "none")[[1L]]$data
  want <- run()
  distinct <- vctrs::vec_unique
  testthat::local_mocked_bindings(vec_unique = function(x, ...) {
    if (identical(substitute(x), quote(observed)) && identical(x, d$g))
      stop("hashed the ordered double scatter group values")
    distinct(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), want)
  expect_identical(levels(want$g), c("5.25", "1.75"))
})

test_that("Compact unordered paired differences retain exact inset medians", {
  n <- 4500L
  changes <- rep(c(3L, -3L, 0L, 3L, -2L, 7L), length.out = n)
  d <- data.frame(Control = seq_len(n), Treat = seq_len(n) + changes,
                  group = rep(c("NS", "S"), length.out = n))
  read <- function(d) {
    p <- scatter3_capture_inset(d, show_refline = FALSE, test_method = "none",
                               cor_method = "none")$inset
    layer <- Filter(function(g) is.data.frame(g$data) && "median_diff" %in% names(g$data), p$layers)
    layer[[1L]]$data$median_diff
  }
  median <- stats::median
  testthat::local_mocked_bindings(median = function(x, ...) {
    if (identical(substitute(x), quote(diff_values))) stop("selected a compact paired median through sorting")
    median(x, ...)
  }, .package = "stats")
  expect_identical(read(d), median(as.double(changes)))
  expect_identical(read(d[-2L, ]), median(as.double(changes[-2L])))
})

test_that("Strictly decreasing scatter groups retain first seen integer labels", {
  x <- setNames(seq.int(1500L, -2L, by = -1L), rep("id", 1503L))
  want <- factor(x, levels = unname(x))
  local_mocked_bindings(vec_group_id = function(...) stop("hashed decreasing integer scatter groups"),
                        .package = "vctrs")
  expect_identical(.scatter_group_factor(x), want)
})

test_that("Consecutive text scatter groups keep missed observations and typed ordering", {
  x <- setNames(rep(c("z", NA_character_, "", "\u00e9"), c(530L, 21L, 391L, 750L)), rep("row", 1692L))
  expected <- factor(x, levels = c("z", "", "\u00e9"))
  local_mocked_bindings(vec_group_id = function(...) stop("hashed consecutive scatter text"),
                        .package = "vctrs")
  expect_identical(.scatter_group_factor(x), expected)
})

test_that("Safe integer histogram differences skip widening each scatter coordinate", {
  d <- data.frame(x = rep(c(1L, 3L, 10L, NA_integer_), 310L),
                  y = rep(c(4L, 4L, 9L, 11L), 310L), g = rep(c("A", "B"), 620L))
  fn <- PlotScatter3
  environment(fn) <- list2env(list(as.double = function(x, ...) {
    expr <- substitute(x)
    if (identical(expr, quote(data[[x]])) || identical(expr, quote(data[[y]])))
      stop("widened both scatter endpoints")
    base::as.double(x, ...)
  }), parent = environment(fn))
  run <- function(f) suppressWarnings(f(d, "x", "y", "g", test_method = "none", cor_method = "none"))
  expected <- run(PlotScatter3)
  candidate <- run(fn)
  expect_identical(suppressWarnings(ggplot2::ggplot_build(candidate)$data),
                   suppressWarnings(ggplot2::ggplot_build(expected)$data))
})

test_that("Named scatter legend swatches reuse their direct level codes", {
  d <- data.frame(x = 1:8, y = c(1, 4, 6, 2, 5, 8, 7, 3),
                  g = factor(rep(c("abc", "xyz"), each = 4L)))
  fn <- .make_scatter2_legend
  environment(fn) <- list2env(list(factor = function(x, ...) {
    if (identical(substitute(x), quote(lvls))) stop("matched the existing scatter legend levels")
    base::factor(x, ...)
  }), parent = environment(fn))
  local_mocked_bindings(.make_scatter2_legend = fn)
  p <- PlotScatter2(d, "x", "y", "g", colors = c(abc = "#003AFF", xyz = "#A0D510"))
  legend <- p[[length(p)]]$layers[[1L]]$geom_params$grob
  expect_s3_class(legend, "gtable")
  expect_true(length(legend$grobs) > 0L)
})

test_that("A single scatter histogram interval reuses visible paired row counts", {
  d <- data.frame(x = 1:8, y = c(1, 3, 3, 3, 9, 5, 9, 10), g = rep(c("a", "b"), 4L))
  run <- function() PlotScatter3(d, "x", "y", "g", test_method = "none", cor_method = "none",
                                 hist_bins = 1L, hist_x_limits = c(-1, 4))
  expected <- ggplot2::ggplot_build(run())$data
  local_mocked_bindings(hist = function(...) stop("recounted the single scatter histogram interval"),
                        .package = "graphics")
  expect_identical(ggplot2::ggplot_build(run())$data, expected)
})

test_that("Single paired scatter bins count clipped observations directly", {
  x <- rep(c(-4, -.6, -.2, .45, .7, 3), 230L)
  d <- data.frame(Control = 0, Treat = x, group = rep(c("A", "B"), length.out = length(x)))
  f <- PlotScatter3
  environment(f) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(diff_values >= lower & diff_values <= upper)))
      stop("collected all visible differences for a single histogram bin")
    base::which(x, ...)
  }), parent = environment(f))
  expect_no_error(suppressWarnings(f(d, "Control", "Treat", "group", test_method = "none",
                                    cor_method = "none", hist_x_limits = c(-1, 1), hist_bins = 1L)))
})

test_that("Automatic scatter annotation keeps mixed temporal axis coordinates", {
  d <- data.frame(day = as.Date("2020-01-01") + 0:5,
    stamp = as.POSIXct("2020-01-01", tz = "UTC") + (1:6) * 3600,
    group = rep(c("a", "b"), each = 3L))
  read_text <- function(x, y) {
    p <- PlotScatter2(d, x, y, "group", annot_text = "Label")
    layer <- ggplot2::layer_data(p[[1L]], 2L)
    c(layer$x, layer$y)
  }
  actual <- read_text("day", "stamp")
  expect_equal(actual[[2L]], as.numeric(d$stamp[[6L]]) - 360)
  reversed <- read_text("stamp", "day")
  expect_equal(reversed[[1L]], as.numeric(d$stamp[[1L]]) + 360)
  expect_true(abs(reversed[[2L]] - as.numeric(d$day[[6L]])) < 2)
})

test_that("Finite numeric scatter marginals reuse the native expanded ranges", {
  skip_if_not_installed("patchwork")
  d <- data.frame(x = seq(-3, 3), y = 5, g = rep(c("a", "b"), length.out = 7L))
  native <- ggplot2::ggplot_build
  local_mocked_bindings(ggplot_build = function(plot, ...) {
    if (identical(substitute(plot), quote(p_main))) stop("rebuilt the single point layer")
    native(plot, ...)
  }, .package = "ggplot2")
  p <- PlotScatter2(d, x = "x", y = "y", group = "g")
  expected <- native(p[[1L]])$layout$panel_params[[1L]]
  expect_identical(p[[2L]]$coordinates$limits$y, expected$y.range)
  expect_identical(p[[3L]]$coordinates$limits$y, expected$x.range)
})

test_that("Logical scatter groups with missing rows keep first-observed levels", {
  inputs <- list(rep(c(NA, TRUE, FALSE), 700L), rep(c(FALSE, NA, TRUE), 700L),
                  rep(c(NA, TRUE), 800L), rep(NA, 1600L))
  inputs[[1L]] <- setNames(inputs[[1L]], seq_along(inputs[[1L]]))
  expected <- lapply(inputs, .scatter_group_factor)
  native <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.logical(x) && length(x) >= 1024L) stop("hashed logical scatter groups")
    native(x, ...)
  }, .package = "vctrs")
  expect_identical(lapply(inputs, .scatter_group_factor), expected)
  expect_identical(levels(expected[[1L]]), c("TRUE", "FALSE"))
})

test_that("Matching integer64 scatter axes reuse their exact ranks", {
  skip_if_not_installed("bit64")
  x <- bit64::as.integer64(c("9007199254740993", "9007199254740996", "9007199254740991", "9007199254740994"))
  native <- vctrs::vec_rank
  calls <- 0L
  local_mocked_bindings(vec_rank = function(value, ...) {
    if (inherits(value, "integer64")) calls <<- calls + 1L
    native(value, ...)
  }, .package = "vctrs")
  actual <- .scatter_cor_test(x, x, "spearman")
  expected <- stats::cor.test(1:4, 1:4, method = "spearman")
  expect_identical(calls, 1L)
  expect_identical(actual$estimate, expected$estimate)
  expect_identical(actual$p.value, expected$p.value)
})

test_that("Scatter correlations accept native dates instants and durations", {
  y <- c(4, 1, 2, 6, 5, 3)
  axes <- list(as.Date("2025-01-01") + c(1:5, NA),
               as.POSIXlt(as.POSIXct("2025-01-01", tz = "UTC") + c(1:5, NA)),
               as.difftime(c(1:5, NA), units = "hours"))
  for (x in axes) for (method in c("pearson", "spearman", "kendall")) {
    expected <- stats::cor.test(as.numeric(x), y, method = method)
    actual <- .scatter_cor_test(x, y, method)
    expect_equal(actual$estimate, expected$estimate)
    expect_equal(actual$p.value, expected$p.value)
  }
})

test_that("Scatter calendar marginals keep native labels and aligned ranges", {
  skip_if_not_installed("patchwork")
  d <- data.frame(x = as.POSIXct("2025-01-01 12:00:00", tz = "America/New_York") + 3600 * (0:11),
                  y = as.Date("2024-12-01") + 1:12, group = rep(c("A", "B"), 6L))
  p <- PlotScatter2(d, "x", "y", "group")
  panel <- function(i) ggplot2::ggplot_build(p[[i]])$layout$panel_params[[1L]]
  expect_identical(panel(3L)$x.range, panel(1L)$x.range)
  expect_identical(panel(2L)$y.range, panel(1L)$y.range)
  expect_true(any(grepl(":", panel(3L)$x$get_labels(), fixed = TRUE)))
  expect_true(any(grepl("[[:alpha:]]", panel(2L)$y$get_labels())))
})

test_that("Dual scatter factor colours retain their palette text", {
  skip_if_not_installed("patchwork")
  d <- data.frame(x = seq_len(8), y = 8:1, g = rep(c("B", "A"), 4L))
  colour <- setNames(factor(c("#345678", "#123456")), c("A", "B"))
  expect_no_warning(p <- PlotScatter2(d, "x", "y", "g", colors = colour))
  expect_identical(ggplot2::layer_data(p[[1L]])$colour, rep(c("#123456", "#345678"), 4L))
})

test_that("An empty scatter marginal group dictionary needs no dummy legend data", {
  native <- ggplot2::ggplotGrob
  local_mocked_bindings(ggplotGrob = function(x, ...) {
    if (identical(substitute(x), quote(p_dummy)) && nrow(x$data) == 0L)
      stop("built a dummy legend with no scatter categories")
    native(x, ...)
  }, .package = "ggplot2")
  entries <- list(list(fill = setNames(character(), character()), label = "Missing"))
  out <- .make_scatter2_legend(entries, 13)
  expect_length(out$layers, 0L)
  valid <- list(fill = c(A = "#112233"), label = "Observed")
  with_empty <- .make_scatter2_legend(c(entries, list(valid)), 13)
  expect_length(with_empty$layers, length(.make_scatter2_legend(list(valid), 13)$layers))
})

test_that("Single scatter calendar and time marginals inherit their trained ranges", {
  d <- data.frame(x = as.Date("2025-01-01") + seq_len(20L),
                  y = as.POSIXct("2025-01-01", tz = "UTC") + 3600 * seq_len(20L),
                  group = rep(c("A", "B"), 10L))
  actual <- scatter1_capture_panels(d, "x", "y", "group", marginal_type = "violin",
                                    show_ellipse = FALSE, show_refline = FALSE,
                                    box_jitter = FALSE)$panels
  panel <- function(p) ggplot2::ggplot_build(p)$layout$panel_params[[1L]]
  main <- panel(actual$main)
  expect_identical(panel(actual$top)$x.range, main$x.range)
  expect_identical(panel(actual$right)$y.range, main$y.range)
})

test_that("Trained scatter legends can assemble without constructing dummy panels", {
  entries <- list(list(fill = c(Alpha = "#345678", Beta = "#123456"), label = "Title"))
  old <- .make_scatter2_legend(entries, 13)
  native <- ggplot2::ggplot_gtable
  local_mocked_bindings(ggplot_gtable = function(data, ...) {
    if (identical(names(data$plot$data), c("x", "y", "grp"))) stop("built the scatter legend dummy panel")
    native(data, ...)
  }, .package = "ggplot2")
  fresh <- .make_scatter2_legend(entries, 13)
  old_grob <- old$layers[[1L]]$geom_params$grob
  new_grob <- fresh$layers[[1L]]$geom_params$grob
  expect_s3_class(new_grob, "gtable")
  expect_identical(new_grob$layout, old_grob$layout)
  expect_equal(new_grob$widths, old_grob$widths)
  expect_equal(new_grob$heights, old_grob$heights)
})

test_that("Paired scatter groups ignore an explicit missing level during discovery", {
  g <- factor(rep(c("B", NA, "A", NA), 3L), levels = c("A", "B"))
  d <- data.frame(x = seq_len(12L), y = seq_len(12L) + rep(c(-1, 1), 6L), group = g)
  run <- function(data) PlotScatter3(data, "x", "y", "group", test_method = "none", cor_method = "none")
  p <- run(d)
  d$group <- addNA(d$group)
  q <- run(d)
  expect_identical(q$childrenOrder, p$childrenOrder)
  expect_s3_class(q, class(p)[1L])
})

test_that("Explicit scatter annotation coordinates preserve date and instant axes", {
  d <- data.frame(x = as.Date("2025-01-01") + seq_len(8L),
                  y = as.POSIXct("2025-01-01", tz = "UTC") + 3600 * seq_len(8L),
                  g = rep(c("a", "b"), 4L))
  at <- c(as.numeric(d$x[2L]), as.numeric(d$y[7L]))
  expect_no_warning(p <- PlotScatter2(d, "x", "y", "g", annot_text = "marker", annot_pos = at))
  expect_s3_class(p[[1L]]$layers[[2L]]$data$x, "Date")
  expect_s3_class(p[[1L]]$layers[[2L]]$data$y, "POSIXct")
  annotation <- ggplot2::layer_data(p[[1L]], 2L)
  expect_equal(c(annotation$x, annotation$y), at)
})

test_that("Automatic scatter annotations keep the class of an empty time axis", {
  data <- data.frame(day = rep(as.Date(NA), 4L), y = 1:4,
                     g = rep(c("a", "b"), each = 2L))
  result <- suppressWarnings(PlotScatter2(data, "day", "y", "g",
                                           annot_text = "Empty date axis", x_top = FALSE))
  layer <- result[[1L]]$layers[[2L]]
  expect_s3_class(layer$data[["x"]], "Date")
  expect_equal(as.numeric(layer$data[["x"]]), 0.02)
})

test_that("A complete scatter factor retains its dictionary in original order", {
  n <- 1400L
  lev <- paste0("level", seq_len(n))
  x <- structure(seq_len(n), levels = lev, class = c("ordered", "factor"))
  f <- .scatter_group_factor
  environment(f) <- list2env(list(`[` = function(x, ...) {
    if (identical(substitute(x), quote(current_levels)) &&
        identical(length(x), n) && length(list(...)[[1L]]) == n)
      stop("copied every scatter factor level")
    base::`[`(x, ...)
  }), parent = environment(f))
  expect_identical(f(x), x)
})

test_that("A shared calendar scatter axis is converted once before correlation", {
  x <- as.Date("2025-01-01") + c(1:1500, NA_real_)
  n <- 0L
  fn <- .scatter_cor_test
  environment(fn) <- list2env(list(as.numeric = function(x, ...) {
    if (identical(substitute(x), quote(value)) && inherits(x, "Date")) n <<- n + 1L
    base::as.numeric(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(x, x, "pearson"), .scatter_cor_test(x, x, "pearson"))
  expect_identical(n, 1L)
})

test_that("Built-in scatter mappings are ready to use in observed group order", {
  data <- data.frame(x = 1:8, y = 8:1,
                     g = rep(c("B", "A"), 4L), h = rep(c("d", "c"), each = 4L))
  f <- PlotScatter2
  environment(f) <- list2env(list(anyDuplicated = function(x, ...) {
    if (identical(substitute(x), quote(names(values))))
      stop("validated an internally generated scatter mapping")
    base::anyDuplicated(x, ...)
  }), parent = environment(f))
  a <- f(data, "x", "y", "g", "h")
  b <- PlotScatter2(data, "x", "y", "g", "h")
  key <- function(p) lapply(1:5, function(i) ggplot2::ggplot_build(p[[i]])$data)
  expect_identical(key(a), key(b))
  expect_error(f(data, "x", "y", "g", colors = "red"), "must supply at least 2")
})

test_that("Explicit scatter groups must not select a coded missing factor level", {
  d <- data.frame(x = 1:8, y = 8:1, g = rep(c("no", "yes"), each = 4L))
  bad <- factor(c("no", NA_character_), exclude = NULL)
  expect_error(PlotScatter3(d, "x", "y", "g", group_levels = bad),
               "group_levels.*must contain two distinct, non-missing values")
})

test_that("Calendar scatter reference lines train on their native scales", {
  d <- data.frame(day = as.Date("1970-01-01") + (-3:4),
                  time = as.POSIXct("1970-01-01", tz = "UTC") + 60 * (-3:4),
                  group = rep(c("A", "B"), each = 4L))
  native <- ggplot2::ggplot_build
  lines <- NULL
  local_mocked_bindings(ggplot_build = function(plot, ...) {
    result <- native(plot, ...)
    if (length(plot$layers) >= 3L && inherits(plot$layers[[2L]]$geom, "GeomVline") &&
        inherits(plot$layers[[3L]]$geom, "GeomHline")) {
      lines <<- list(x = plot$layers[[2L]]$data$xintercept, y = plot$layers[[3L]]$data$yintercept,
                     built = result$data[2:3])
    }
    result
  }, .package = "ggplot2")
  expect_no_warning(PlotScatter1(d, "day", "time", "group",
                                 show_refline = TRUE, show_ellipse = FALSE))
  expect_s3_class(lines$x, "Date")
  expect_s3_class(lines$y, "POSIXct")
  expect_equal(as.numeric(lines$built[[1L]]$xintercept), 0)
  expect_equal(as.numeric(lines$built[[2L]]$yintercept), 0)
})

test_that("Ordered date scatter groups retain chronological keys without hashing", {
  n <- 1400L
  d <- data.frame(x = seq_len(n), y = rep(c(2, 4, 6, 3), length.out = n),
                  g = as.Date("2025-01-01") + rep(c(1L, 2L), each = n / 2L))
  expected <- suppressWarnings(PlotScatter3(d, "x", "y", "g"))
  native <- vctrs::vec_unique
  local_mocked_bindings(vec_unique = function(x, ...) {
    if (inherits(x, "Date") && length(x) == n) stop("hashed an ordered time group column")
    native(x, ...)
  }, .package = "vctrs")
  actual <- suppressWarnings(PlotScatter3(d, "x", "y", "g"))
  expect_identical(actual$data, expected$data)
})

test_that("Shared numeric correlation axes filter and normalize the same values once", {
  x <- c(seq_len(3000L) / 7, NA_real_, Inf)
  fn <- .scatter_cor_test
  scans <- 0L
  environment(fn) <- list2env(list(anyNA = function(x, ...) {
    if (identical(substitute(x), quote(y))) scans <<- scans + 1L
    base::anyNA(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(x, x, "pearson"), .scatter_cor_test(x, x, "pearson"))
  expect_identical(scans, 0L)
})

test_that("Complete explicit scatter pairs avoid rediscovering the observed keys", {
  levels <- c(1 + .Machine$double.eps, 1)
  values <- stats::setNames(rep(rev(levels), 700L), paste0("c", 1:1400))
  ref <- .scatter_group_factor(values, levels)
  fn <- .scatter_group_factor
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(value))) stop("regrouped an explicitly matched scatter pair")
    base::unique(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(values, levels), ref)
  expect_identical(as.integer(ref), rep.int(c(2L, 1L), 700L))
})

test_that("Exact explicit date scatter groups avoid concatenating all date values", {
  days <- as.Date(c("2026-02-04", "2025-11-21"))
  values <- stats::setNames(rep(rev(days), 850L), paste0("r", 1:1700))
  want <- .scatter_group_factor(values, days)
  fn <- vctrs::vec_c
  concatenated <- 0L
  local_mocked_bindings(vec_c = function(...) {
    if (any(vapply(list(...), length, integer(1L)) == 1700L))
      concatenated <<- concatenated + 1L
    fn(...)
  }, .package = "vctrs")
  out <- .scatter_group_factor(values, days)
  expect_identical(concatenated, 0L)
  expect_identical(out, want)
  expect_identical(levels(out), as.character(days))
})

test_that("Whole-double paired differences retain their exact histogram median", {
  changes <- rep(c(14, 9, 13, 10), 1100L)
  d <- data.frame(Control = seq_along(changes) / 4, Treat = seq_along(changes) / 4 + changes,
                  group = rep(c("a", "b"), length.out = length(changes)))
  run <- function() {
    p <- scatter3_capture_inset(d, show_refline = FALSE, test_method = "none",
                               cor_method = "none")$inset
    layer <- Filter(function(g) is.data.frame(g$data) && "median_diff" %in% names(g$data), p$layers)
    layer[[1L]]$data$median_diff
  }
  wanted <- stats::median(changes)
  median <- stats::median
  local_mocked_bindings(median = function(x, ...) {
    if (identical(substitute(x), quote(diff_values))) stop("selected the whole-double paired median by sorting")
    median(x, ...)
  }, .package = "stats")
  expect_identical(run(), wanted)
})

test_that("Aliased ordinary scatter columns share their display range calculation", {
  x <- seq_len(1300L) / 5
  d <- vctrs::new_data_frame(list(x = x, y = x, g = factor(rep(c("A", "B"), 650L))))
  f <- scales::expand_range
  calls <- 0L
  local_mocked_bindings(expand_range = function(range, ...) {
    if (identical(substitute(range), quote(bounds))) calls <<- calls + 1L
    f(range, ...)
  }, .package = "scales")
  result <- PlotScatter2(d, "x", "y", "g", show_cor = FALSE)
  expect_s3_class(result, "patchwork")
  expect_identical(calls, 1L)
})

test_that("Disjoint histogram windows keep the empty median-marker height", {
  d <- data.frame(Control = seq_len(60L), Treat = seq_len(60L) + rep(c(11, 12, 14), 20L),
                  group = rep(c("NS", "S"), 30L))
  f <- PlotScatter3
  environment(f) <- list2env(list(sum = function(..., na.rm = FALSE) {
    if (identical(as.list(substitute(list(...)))[[2L]], quote(diff_values >= lower & diff_values <= upper)))
      stop("checked every paired difference outside the histogram window")
    base::sum(..., na.rm = na.rm)
  }), parent = environment(f))
  run <- function(fn) withCallingHandlers(
    fn(d, "Control", "Treat", "group", show_refline = FALSE, test_method = "none",
       cor_method = "none", hist_x_limits = c(-10, -5), hist_bins = 1L),
    warning = function(w) {
      if (grepl("^Removed [0-9]+ rows?|^No shared levels found|^no non-missing", conditionMessage(w))) invokeRestart("muffleWarning")
    })
  expect_s3_class(run(f), "patchwork")
})

test_that("Identical paired integer axes compute zero differences without a row subtraction", {
  x <- rep(1:26, 45L)
  d <- data.frame(a = x, group = rep(c("no", "yes"), length.out = length(x)))
  f <- PlotScatter3
  environment(f) <- list2env(list(`-` = function(e1, e2) {
    if (length(e1) == length(x) && !missing(e2) && length(e2) == length(x) &&
        rlang::is_reference(e1, e2)) stop("subtracted shared integer scatter coordinates")
    if (missing(e2)) base::`-`(e1) else base::`-`(e1, e2)
  }), parent = environment(f))
  args <- list(data = d, x = "a", y = "a", group = "group",
               show_refline = FALSE, test_method = "none", cor_method = "none",
               hist_x_limits = c(-2, 2), hist_bins = 2L)
  result <- do.call(f, args)
  reference <- do.call(PlotScatter3, args)
  expect_identical(result[[1L]]$data, reference[[1L]]$data)
  expect_identical(ggplot2::layer_data(result[[2L]]), ggplot2::layer_data(reference[[2L]]))
})

test_that("Reference lines on shared time axes use one native zero", {
  d <- data.frame(day = as.Date("2021-05-01") + 1:12, groups = rep(c("a", "b"), each = 6L))
  f <- PlotScatter1
  calls <- 0L
  method <- .scatter_margin_limits
  environment(f) <- list2env(list(.scatter_margin_limits = function(bounds, values) {
    if (identical(bounds, 0)) {
      calls <<- calls + 1L
      if (calls > 1L) stop("constructed a second time-zero reference")
    }
    method(bounds, values)
  }), parent = environment(f))
  out <- f(d, "day", "day", "groups", show_refline = TRUE, show_ellipse = FALSE, show_cor = FALSE)
  expect_s3_class(out, "patch")
  expect_identical(calls, 1L)
})

test_that("Paired scatter axes with shared native values reuse scale bounds and conversion", {
  values <- rep(c(-3L, 1L, 4L, 9L), 310L)
  d <- vctrs::new_data_frame(list(a = values, b = values, g = rep(c("no", "yes"), 620L)))
  f <- PlotScatter3
  casts <- 0L
  environment(f) <- list2env(list(
    min = function(..., na.rm = FALSE) {
      inputs <- list(...)
      if (length(inputs) == 2L && all(vapply(inputs, rlang::is_reference, logical(1L), y = values)))
        stop("scanned both copies of the shared scatter scale")
      base::min(..., na.rm = na.rm)
    },
    as.double = function(x, ...) {
      if (rlang::is_reference(x, values)) casts <<- casts + 1L
      base::as.double(x, ...)
    }
  ), parent = environment(f))
  draw <- function(fn) suppressMessages(fn(d, "a", "b", "g", test_method = "none", cor_method = "pearson"))
  actual <- draw(f)
  expected <- draw(PlotScatter3)
  expect_equal(ggplot2::ggplot_build(actual)$data, ggplot2::ggplot_build(expected)$data)
  expect_identical(casts, 1L)
})

test_that("Missing aliased integer64 correlation coordinates reuse their exact pair mask", {
  skip_if_not_installed("bit64")
  x <- bit64::as.integer64(rep(c("9007199254740993", NA, "9007199254740994",
                                 "9007199254740998"), 300L))
  f <- .scatter_cor_test
  calls <- 0L
  environment(f) <- list2env(list(is.na = function(x) {
    if (inherits(x, "integer64") && length(x) > 1000L) {
      calls <<- calls + 1L
      if (calls > 1L) stop("built two missingness masks for shared integer64 correlation axes")
    }
    base::is.na(x)
  }), parent = environment(f))
  expect_identical(f(x, x, "pearson"), .scatter_cor_test(x, x, "pearson"))
  expect_identical(calls, 1L)
})

test_that("Opposite logical endpoints establish scatter group order", {
  values <- stats::setNames(c(TRUE, rep(c(NA, TRUE, FALSE), 450L), FALSE),
                            paste0("r", seq_len(1352L)))
  fn <- .scatter_group_factor
  environment(fn) <- list2env(list(anyNA = function(x, ...) {
    if (identical(x, values)) stop("scanned already observed logical scatter levels")
    base::anyNA(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(values), factor(values, levels = c(TRUE, FALSE)))
  expect_identical(fn(rev(values)), factor(rev(values), levels = c(FALSE, TRUE)))
})

test_that("Scatter time limits require only one calendar row for the timezone", {
  times <- as.POSIXlt(as.POSIXct("2024-01-01", tz = "America/New_York") +
                     seq_len(1500L) * 86400, tz = "America/New_York")
  bounds <- c(1704067200, 1750000000)
  expected <- .scatter_margin_limits(bounds, times)
  fn <- .scatter_margin_limits
  environment(fn) <- list2env(list(as.POSIXct = function(x, ...) {
    if (inherits(x, "POSIXlt") && length(x) > 1L) stop("converted the entire calendar margin")
    base::as.POSIXct(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(bounds, times), expected)
  expect_identical(attr(fn(bounds, times), "tzone"), "America/New_York")
})

test_that("Complete shared integer scatter differences have known zero bounds", {
  n <- 1150L
  value <- seq_len(n)
  d <- data.frame(x = value, y = value, group = rep(c("no", "yes"), n / 2L))
  f <- PlotScatter3
  environment(f) <- list2env(list(min = function(x, ...) {
    if (identical(substitute(x), quote(diff_values)) && length(x) == n)
      stop("ranged known zero scatter differences")
    base::min(x, ...)
  }), parent = environment(f))
  expected <- PlotScatter3(d, x = "x", y = "y", group = "group", test_method = "none", cor_method = "none")
  actual <- f(d, x = "x", y = "y", group = "group", test_method = "none", cor_method = "none")
  expect_identical(class(actual), class(expected))
})

test_that("Aliased scatter colour and shape columns share category codes", {
  groups <- rep(c("arm1", "arm2"), 620L)
  d <- data.frame(x = seq_along(groups), y = seq_along(groups) / 5,
                  colour = groups, shape = groups)
  fn <- PlotScatter2
  calls <- 0L
  encode <- .scatter_group_factor
  environment(fn) <- list2env(list(.scatter_group_factor = function(value, ...) {
    if (identical(value, groups)) calls <<- calls + 1L
    encode(value, ...)
  }), parent = environment(fn))
  p <- suppressMessages(fn(d, x = "x", y = "y", group = "colour", group2 = "shape"))
  expect_s3_class(p, "ggplot")
  expect_identical(calls, 1L)
})

test_that("Aliased integer64 scatter axes convert their plotting coordinates once", {
  z <- bit64::as.integer64(seq_len(1240L))
  d <- data.frame(x = z, y = z, g = rep(c("first", "second"), 620L))
  fn <- PlotScatter2
  calls <- 0L
  as_axis <- .scatter_axis_values
  environment(fn) <- list2env(list(.scatter_axis_values = function(x) {
    if (inherits(x, "integer64")) calls <<- calls + 1L
    as_axis(x)
  }), parent = environment(fn))
  result <- suppressMessages(fn(d, x = "x", y = "y", group = "g"))
  expect_s3_class(result, "ggplot")
  expect_identical(calls, 1L)
})

test_that("Paired scatter logical endpoints retain group order without scanning flags", {
  n <- 1320L
  flags <- rep(c(TRUE, FALSE), n / 2L)
  d <- data.frame(x = seq_len(n) / n, y = seq_len(n) / (n + 5L), g = flags)
  fn <- PlotScatter3
  environment(fn) <- list2env(list(all = function(x, ..., na.rm = FALSE) {
    if (identical(substitute(x), quote(group_values)) && identical(x, flags))
      stop("scanned logical paired-scatter levels already established by endpoints")
    base::all(x, ..., na.rm = na.rm)
  }), parent = environment(fn))
  result <- fn(d, x = "x", y = "y", group = "g", test_method = "none", cor_method = "none")
  expect_s3_class(result, "ggplot")
})

test_that("Scatter private columns keep their preferred free names without rebuilding all column names", {
  d <- data.frame(x = rep(c(5, 6), 8), y = seq_len(16L))
  fn <- PlotScatter1
  environment(fn) <- list2env(list(make.unique = function(names, ...) {
    if (tail(names, 1L) == ".scatter1_group") stop("rebuilt the entire scatter column dictionary")
    base::make.unique(names, ...)
  }), parent = environment(fn))
  expect_s3_class(suppressMessages(fn(d, "x", "y", "x", show_ellipse = FALSE)), "ggplot")
  expect_identical(.plot_column_alias(c(".scatter1_group", ".scatter1_group.1"), ".scatter1_group"),
                   ".scatter1_group.2")
})

test_that("Incomplete logical scatter groups reuse a known first observation", {
  x <- c(TRUE, rep(c(NA, FALSE, TRUE), 440L), NA)
  convert <- .scatter_group_factor
  environment(convert) <- list2env(list(match = function(x, table, ...) {
    if (isTRUE(x) && is.logical(table)) stop("looked up the already observed first logical level")
    base::match(x, table, ...)
  }), parent = environment(convert))
  expect_identical(convert(x), .scatter_group_factor(x))
  expect_identical(levels(convert(x)), c("TRUE", "FALSE"))
  expect_true(is.na(convert(x)[2L]))
})

test_that("Shared integer scatter differences retain their known missing rows", {

  n <- 1400L
  values <- rep(20:39, length.out = n)
  values[c(7L, 820L)] <- NA_integer_
  d <- data.frame(x = values, y = values, g = rep(c("A", "B"), length.out = n))
  f <- PlotScatter3
  environment(f) <- list2env(list(anyNA = function(x) {
    if (identical(substitute(x), quote(diff_values)) && length(x) == n)
      stop("rescanned missingness in shared integer axis differences")
    base::anyNA(x)
  }), parent = environment(f))
  draw <- function(fn) suppressWarnings(fn(d, "x", "y", "g", test_method = "none", cor_method = "none"))
  expect_identical(draw(f)[[1L]]$data, draw(PlotScatter3)[[1L]]$data)

})

test_that("Complete shared integer64 correlation avoids a row mask", {

  x <- bit64::as.integer64("9007199254740993") + bit64::as.integer64(seq_len(1400L))
  f <- .scatter_cor_test
  environment(f) <- list2env(list(is.na = function(x) {
    if (inherits(x, "integer64") && length(x) > 1000L)
      stop("allocated a missing row mask for complete shared integer64 coordinates")
    base::is.na(x)
  }), parent = environment(f))
  expect_identical(f(x, x, "pearson"), .scatter_cor_test(x, x, "pearson"))

})

test_that("Shared scatter axes reuse their converted marginal range", {

  n <- 1300L
  values <- as.Date("2025-03-12") + seq_len(n)
  d <- data.frame(x = values, y = values, g = rep(c("a", "b"), length.out = n))
  f <- PlotScatter2
  calls <- 0L
  environment(f) <- list2env(list(.scatter_margin_limits = function(bounds, values) {
    if (inherits(values, "Date")) calls <<- calls + 1L
    .scatter_margin_limits(bounds, values)
  }), parent = environment(f))
  got <- f(d, "x", "y", "g")
  want <- PlotScatter2(d, "x", "y", "g")
  limits <- function(p) lapply(c(p[[2L]]$scales$scales, p[[3L]]$scales$scales), function(s) s$limits)
  expect_identical(limits(got), limits(want))
  expect_identical(calls, 1L)

})

test_that("The shared scatter histogram counts only complete paired integers", {
  n <- 1400L
  value <- seq_len(n)
  value[c(14L, 1101L)] <- NA_integer_
  d <- vctrs::new_data_frame(list(x = value, y = value, g = rep(c("A", "B"), n / 2L)))
  f <- PlotScatter3
  environment(f) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(diff_values)) && length(x) == n) {
      stop("rescanned the missing pairs for the scatter histogram")
    }
    base::is.na(x)
  }), parent = environment(f))
  inset <- NULL
  local_mocked_bindings(ggplotGrob = function(x, ...) {
    inset <<- x
    grid::nullGrob()
  }, .package = "ggplot2")
  run <- function(limits) {
    f(d, "x", "y", "g", test_method = "none", cor_method = "none",
      hist_x_limits = limits, theme_use = ggplot2::theme_classic)
    marker <- inset$layers[[2L]]
    rlang::eval_tidy(marker$mapping$yend, marker$data)
  }
  expect_identical(run(c(-1, 1)), (n - 2L) * 0.8)
  expect_identical(run(c(1, 2)), 1)
})

test_that("Unordered scatter differences probe descending order before allocating keys", {
  n <- 1300L
  y <- c(n, seq.int(1L, n - 2L), 0L)
  d <- data.frame(a = 0L, b = y, g = rep(c("a", "b"), n / 2L))
  f <- PlotScatter3
  environment(f) <- list2env(list("-" = function(a, b) {
    if (missing(b) && identical(substitute(a), quote(diff_values))) stop("performed redundant work")
    if (missing(b)) base::"-"(a) else base::"-"(a, b)
  }), parent = environment(f))
  draw <- function(fn) fn(d, "a", "b", "g", test_method = "none", cor_method = "none")[[1L]]$data
  expect_identical(draw(f), draw(PlotScatter3))
})

test_that("All-missing logical scatter groups use final codes directly", {
  f <- .scatter_group_factor
  environment(f) <- list2env(list("match" = function(x, ...) {
    if (is.logical(x) && length(x) == 1L && length(list(...)[[1L]]) == 1400L) stop("performed redundant work")
    base::"match"(x, ...)
  }), parent = environment(f))
  groups <- setNames(rep(NA, 1400L), paste0("r", seq_len(1400L)))
  result <- f(groups)
  expect_identical(result, .scatter_group_factor(groups))
  expect_identical(levels(result), character())
})

test_that("Ordered integer scatter categories use consecutive runs", {

  skip_if(!"vec_run_sizes" %in% getNamespaceExports("vctrs"))
  x <- rep(seq.int(8L, 1L), each = 180L)
  expected <- .scatter_group_factor(x)
  local_mocked_bindings(vec_group_id = function(...) stop("performed redundant work"),
                        .package = "vctrs")
  expect_identical(.scatter_group_factor(x), expected)
  expect_identical(levels(expected), as.character(8:1))
})

test_that("Observed single-level scatter factors can use their endpoint code", {
  f <- .scatter_group_factor
  environment(f) <- list2env(list("max" = function(x, ...) {
    if (identical(x, 0L) && identical(substitute(list(...))[[2L]], quote(codes))) stop("performed redundant work")
    base::"max"(x, ...)
  }), parent = environment(f))
  x <- ordered(rep("used", 1200L), levels = "used")
  x[200L] <- NA
  expect_identical(f(x), .scatter_group_factor(x))
  expect_identical(levels(f(x)), "used")
})

test_that("Unordered factor scatter groups need no descending copy", {
  f <- .scatter_group_factor
  environment(f) <- list2env(list("-" = function(e1, e2) {
    if (missing(e2) && identical(substitute(e1), quote(raw_codes)))
      stop("performed redundant work")
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  }), parent = environment(f))
  values <- ordered(rep(c("z", "a"), 800L), levels = c("a", "z", "unused"))
  expect_identical(f(values), .scatter_group_factor(values))
})

test_that("Scatter annotations reuse finite native range with missing coordinates", {
  f <- PlotScatter2
  environment(f) <- list2env(list("[" = function(x, ...) {
    if (identical(substitute(x), quote(z)) && identical(substitute(list(...))[[2L]], quote(is.finite(z)))) stop("performed redundant work")
    base::"["(x, ...)
  }), parent = environment(f))
  d <- data.frame(x = c(1, NA_real_, 3:8), y = seq_len(8L), g = rep(c("a", "b"), 4L))
  output <- function(fn) fn(d, "x", "y", "g", show_cor = FALSE,
                              annot_text = "observed")[[1L]]$layers
  one <- output(f)
  two <- output(PlotScatter2)
  expect_identical(one[[2L]]$data, two[[2L]]$data)
})

test_that("Full scatter legend mappings keep their existing values", {
  f <- PlotScatter2
  environment(f) <- list2env(list("[" = function(x, ...) {
    if (identical(substitute(x), quote(values)) && identical(substitute(list(...))[[2L]], quote(seq_along(lvls)))) stop("performed redundant work")
    base::"["(x, ...)
  }), parent = environment(f))
  d <- data.frame(x = 1:8, y = 8:1, g = rep(c("a", "b"), 4L))
  draw <- function(fn) fn(d, "x", "y", "g", colors = c("red", "blue"),
                          show_cor = FALSE)[[1L]]$scales$get_scales("colour")$palette(2L)
  expect_identical(draw(f), draw(PlotScatter2))
})

test_that("Dual scatter margin guides use one theme-function lookup", {

  f <- .make_scatter2_legend
  lookups <- 0L
  environment(f) <- list2env(list(get0 = function(x, ...) {
    if (identical(x, "plot_theme")) lookups <<- lookups + 1L
    base::get0(x, ...)
  }), parent = environment(f))
  guides <- list(list(fill = c(a = "blue", b = "red"), label = "Group"),
                 list(fill = c(foo = "orange", bar = "purple"), label = "Stage"))
  expect_s3_class(f(guides, 12), "ggplot")
  expect_identical(lookups, 1L)
})

test_that("Two endpoint factor codes establish both scatter histogram groups", {
  f <- PlotScatter3
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), 2L) && identical(substitute(list(...))[[2L]], quote(codes))) stop("performed redundant work")
    base::"min"(x, ...)
  }), parent = environment(f))
  d <- data.frame(x = seq_len(1200L), y = seq_len(1200L) + rep(c(0.1, 0.4), 600L),
                  g = factor(rep(c("b", "a"), 600L), levels = c("a", "b")))
  draw <- function(fn) fn(d, "x", "y", "g", cor_method = "none",
                          test_method = "none")[[1L]]$data
  expect_identical(draw(f), draw(PlotScatter3))
})

test_that("Alternating scatter group values bypass a descending numeric copy", {

  f <- PlotScatter3
  environment(f) <- list2env(list("-" = function(e1, e2) {
    if (missing(e2) && identical(substitute(e1), quote(numeric_groups))) stop("performed redundant work")
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  }), parent = environment(f))
  d <- data.frame(x = seq_len(1200L), y = seq_len(1200L) + rep(c(.1, .4), 600L),
                  g = rep(c(0.2, 0.1), 600L))
  draw <- function(fn) fn(d, "x", "y", "g", test_method = "none", cor_method = "none")[[1L]]$data
  expect_identical(draw(f), draw(PlotScatter3))
})

test_that("Unit-based scatter differences directly index integer median bins", {
  f <- PlotScatter3
  environment(f) <- list2env(list(as.integer = function(x, ...) {
    if (identical(substitute(x), quote(diff_values - lower + 1))) stop("performed redundant work")
    base::as.integer(x, ...)
  }), parent = environment(f))
  delta <- rep(c(4L, 1L, 3L, 2L), 1050L)
  d <- data.frame(x = seq_along(delta), y = seq_along(delta) + delta,
                  g = factor(rep(c("a", "b"), 2100L)))
  draw <- function(fn) fn(d, "x", "y", "g", test_method = "none", cor_method = "none")
  expect_identical(ggplot2::ggplot_build(draw(f)[[1L]])$data,
                   ggplot2::ggplot_build(draw(PlotScatter3)[[1L]])$data)
})
