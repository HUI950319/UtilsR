test_that("point position options reject table containers only on active paths", {
  expect_error(fmt_point(stop("plot evaluated"), type = "jitter",
    jitter.args = data.frame(width = .2)), "jitter.args")
  expect_error(fmt_point(stop("plot evaluated"), type = "beeswarm",
    beeswarm.args = data.frame(cex = 3)), "beeswarm.args")
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x))
  built <- ggplot2::ggplot_build(fmt_point(p, jitter.args = stop("unused"),
    beeswarm.args = stop("unused")))
  expect_equal(built$data[[1]]$x, 1:3)
})

test_that("white borders resolve stage masks in isolated mapping environments", {
  d <- data.frame(x = 1:4, y = 4:1, g = rep(c("a", "b"), 2))
  mapping <- ggplot2::aes(x, y, colour = g, shape = g)
  mapping[] <- lapply(mapping, function(x)
    rlang::new_quosure(rlang::get_expr(x), baseenv()))
  p <- ggplot2::ggplot(d, mapping) +
    ggplot2::scale_shape_manual(values = c(a = 16, b = 17))
  native <- ggplot2::ggplot_build(p + ggplot2::geom_point())$data[[1L]]
  built <- ggplot2::ggplot_build(fmt_point(p, white_border = TRUE))$data[[1L]]
  expect_identical(built$colour, rep("#FFFFFF", 4))
  expect_identical(built$fill, native$colour)
  expect_equal(built$shape, c(21, 24, 21, 24))
})

test_that("sampling preserves the caller's random stream", {
  p <- ggplot2::ggplot(data.frame(x = 1:12, y = 12:1), ggplot2::aes(x, y))
  withr::local_seed(123)
  before <- .Random.seed
  first <- fmt_point(p, sample_n = 4)
  expect_identical(.Random.seed, before)
  second <- fmt_point(p, sample_n = 4)
  expect_identical(first$layers[[1]]$data, second$layers[[1]]$data)
  expect_identical(.Random.seed, before)
  invisible(fmt_point(p, sample_n = 100))
  expect_identical(.Random.seed, before)
})

test_that("sampling does not create a previously absent random seed", {
  withr::local_preserve_seed()
  if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) {
    rm(".Random.seed", envir = .GlobalEnv)
  }
  p <- ggplot2::ggplot(data.frame(x = 1:6, y = 6:1), ggplot2::aes(x, y))
  invisible(fmt_point(p, sample_n = 2))
  expect_identical(exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE), FALSE)
})

test_that("sampling evaluates group expressions and prioritizes explicit groups", {
  d <- data.frame(x = rep(1:2, each = 6), y = 1:12,
                  g = rep(c("a", "b"), 6))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = factor(g)))
  result <- fmt_point(p, sample_n = 2)
  expect_equal(table(result$layers[[1]]$data$g), c(a = 2L, b = 2L),
               ignore_attr = TRUE)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = y,
                                     group = interaction(x, g)))
  sampled <- fmt_point(p, sample_n = 2)$layers[[1]]$data
  expect_equal(nrow(sampled), 8L)
  expect_equal(as.integer(table(sampled$x, sampled$g)), rep(2L, 4))
})

test_that("sampling retains missing groups and leaves small groups complete", {
  d <- data.frame(x = 1:12, y = 12:1, g = rep(c("a", "b", NA), 4))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = g))
  sampled <- fmt_point(p, sample_n = 10)$layers[[1]]$data
  expect_equal(nrow(sampled), 12L)
  expect_equal(sum(is.na(sampled$g)), 4L)
  sampled <- fmt_point(p, sample_n = 2)$layers[[1]]$data
  expect_equal(nrow(sampled), 6L)
  expect_equal(sum(is.na(sampled$g)), 2L)
})

test_that("sampling keeps numeric groups with identical printed labels separate", {
  values <- c(1, 1 + 1e-15, 1 + 2e-15)
  d <- data.frame(x = 1:12, y = 12:1, g = rep(values, each = 4))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, group = g))
  for (data in list(NULL, ~ .x, identity)) {
    out <- fmt_point(p, data = data, sample_n = 2, dodge.width = 0)
    built <- ggplot2::ggplot_build(out)$data[[1]]
    expect_equal(nrow(built), 6L)
    expect_equal(tabulate(match(d$g[built$x], values), nbins = 3), rep(2L, 3))
  }
  expect_identical(p$data, d)
})

test_that("numeric sampling strata retain infinities and distinct missing values", {
  values <- c(-Inf, 1, 1 + 1e-15, Inf)
  d <- data.frame(x = 1:24, y = 24:1,
                  g = rep(c(values, NA_real_, NaN), each = 4))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, group = g))
  withr::local_seed(321)
  before <- .Random.seed
  for (k in c(0L, 2L, 10L)) {
    sampled <- fmt_point(p, sample_n = k)$layers[[1]]$data
    counts <- vapply(values, function(value) sum(sampled$g == value, na.rm = TRUE),
                     integer(1))
    expect_equal(counts, rep(min(4L, k), 4))
    expect_equal(sum(is.nan(sampled$g)), min(4L, k))
    expect_equal(sum(is.na(sampled$g) & !is.nan(sampled$g)), min(4L, k))
    expect_equal(nrow(sampled), 6L * min(4L, k))
    expect_identical(.Random.seed, before)
  }
  expect_identical(p$data, d)
})

test_that("numeric sampling preserves existing factor group ordering", {
  d <- data.frame(x = 1:28, y = 28:1,
                  g = rep(c(7, -Inf, 0, Inf, -3, NA_real_, NaN), each = 4))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, group = g))
  reference <- ggplot2::ggplot(d, ggplot2::aes(x, y, group = factor(g)))
  for (k in c(0L, 2L, 7L)) {
    expect_identical(fmt_point(p, sample_n = k)$layers[[1]]$data,
                     fmt_point(reference, sample_n = k)$layers[[1]]$data)
  }
})

test_that("continuous colour does not partition sampling into singleton groups", {
  p <- ggplot2::ggplot(data.frame(x = 1:12, y = 12:1),
                       ggplot2::aes(x, y, colour = y))
  sampled <- fmt_point(p, sample_n = 2)$layers[[1]]$data
  expect_equal(nrow(sampled), 2L)
})

test_that("nested patchworks add points to every ordinary leaf", {
  skip_if_not_installed("patchwork")
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 3:1), ggplot2::aes(x, y))
  original <- (p | p) / p + patchwork::plot_annotation(title = "Nested")
  result <- fmt_point(original)
  expect_equal(vapply(list(result[[1]][[1]], result[[1]][[2]], result[[2]]),
                      function(q) length(q$layers), integer(1)), rep(1L, 3))
  expect_equal(vapply(list(result[[1]][[1]], result[[1]][[2]], result[[2]]),
                      function(q) nrow(ggplot2::ggplot_build(q)$data[[1]]),
                      integer(1)), rep(3L, 3))
  expect_equal(vapply(list(original[[1]][[1]], original[[1]][[2]], original[[2]]),
                      function(q) length(q$layers), integer(1)), rep(0L, 3))
  expect_identical(result$patches$annotation$title, "Nested")
  expect_s3_class(patchwork::patchworkGrob(result), "gtable")
  results <- fmt_point(list(original, p))
  expect_length(results[[1]][[1]][[1]]$layers, 1L)
  expect_length(results[[2]]$layers, 1L)
})

test_that("point overlays preserve spacers and independent sibling layers", {
  skip_if_not_installed("patchwork")
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 3:1), ggplot2::aes(x, y))
  original <- p + patchwork::plot_spacer()
  result <- fmt_point(original, sample_n = 2)
  expect_s3_class(result[[2]], "spacer")
  expect_length(result[[2]]$layers, 0L)
  expect_s3_class(patchwork::patchworkGrob(result), "gtable")
  siblings <- fmt_point(list(p, p), sample_n = 2)
  siblings[[1]]$layers[[1]]$aes_params$size <- 8
  expect_equal(siblings[[2]]$layers[[1]]$aes_params$size, 1)
  expect_length(p$layers, 0L)
})

test_that("white borders preserve scaled group colours and existing fills", {
  d <- data.frame(x = 1:4, y = 4:1, g = rep(c("a", "b"), 2))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = g)) +
    ggplot2::scale_colour_manual(values = c(a = "red", b = "blue"))
  original <- ggplot2::ggplot_build(fmt_point(p))$data[[1]]
  result <- ggplot2::ggplot_build(fmt_point(p, white_border = TRUE))$data[[1]]
  expect_equal(result$fill, original$colour)
  expect_equal(result$colour, rep("#FFFFFF", 4))
  expect_equal(result$shape, rep(21, 4))
  result <- ggplot2::ggplot_build(fmt_point(p, white_border = TRUE,
                                           fill = "purple"))$data[[1]]
  expect_equal(result$fill, rep("purple", 4))
  grob <- ggplot2::ggplotGrob(fmt_point(p, white_border = TRUE))
  point_fills <- function(g) {
    if (inherits(g, "points")) return(as.character(g$gp$fill))
    unlist(c(lapply(g$grobs, point_fills), lapply(g$children, point_fills)),
           use.names = FALSE)
  }
  guides <- grob$grobs[grepl("guide-box", grob$layout$name)]
  expect_setequal(unlist(lapply(guides, point_fills)), c("#FF0000FF", "#0000FFFF"))
})

test_that("white borders normalize colour aliases and include shape 25", {
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 3:1), ggplot2::aes(x, y))
  for (spelling in c("color", "colour")) {
    result <- do.call(fmt_point, c(list(plot = p, white_border = TRUE),
                                   stats::setNames(list("red"), spelling)))
    built <- ggplot2::ggplot_build(result)$data[[1]]
    expect_equal(built$colour, rep("#FFFFFF", 3))
    expect_equal(built$fill, rep("red", 3))
  }
  result <- ggplot2::ggplot_build(fmt_point(p, shape = 25, colour = "red",
                                           fill = "blue", white_border = TRUE))$data[[1]]
  expect_equal(result$colour, rep("#FFFFFF", 3))
  expect_equal(result$fill, rep("blue", 3))
})

test_that("white borders retain mapped shapes and after-scale colours", {
  stage <- ggplot2::stage
  d <- data.frame(x = 1:4, y = 4:1, g = rep(c("a", "b"), 2))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = g, shape = g)) +
    ggplot2::scale_shape_manual(values = c(a = 16, b = 17))
  result <- ggplot2::ggplot_build(fmt_point(p, white_border = TRUE))$data[[1]]
  expect_equal(result$shape, c(21, 24, 21, 24))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y,
    colour = stage(start = g, after_scale = scales::alpha(colour, 0.5))))
  native <- ggplot2::ggplot_build(p + ggplot2::geom_point())$data[[1]]
  result <- ggplot2::ggplot_build(fmt_point(p, white_border = TRUE))$data[[1]]
  expect_equal(result$fill, native$colour)
  expect_equal(result$colour, rep("#FFFFFF", 4))
})

test_that("sampling function and formula data remains deferred", {
  d <- data.frame(x = 1:12, y = 12:1)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y))
  calls <- 0L
  callback <- function(data) {
    calls <<- calls + 1L
    utils::head(data, 8)
  }
  withr::local_seed(321)
  before <- .Random.seed
  result <- fmt_point(p, data = callback, sample_n = 3)
  expect_identical(calls, 0L)
  first <- ggplot2::ggplot_build(result)$data[[1]]
  expect_identical(calls, 1L)
  expect_equal(nrow(first), 3L)
  expect_equal(first$x <= 8, rep(TRUE, 3))
  expect_identical(.Random.seed, before)
  expect_identical(ggplot2::ggplot_build(result)$data[[1]], first)
  expect_identical(calls, 2L)
  result <- fmt_point(p, data = ~ utils::head(.x, 8), sample_n = 3)
  expect_equal(nrow(ggplot2::ggplot_build(result)$data[[1]]), 3L)
  expect_equal(nrow(ggplot2::ggplot_build(
    fmt_point(p, data = ~ .x[FALSE, ], sample_n = 3))$data[[1]]), 0L)
})

test_that("sampled data callbacks retain only their own sampling context", {
  p <- ggplot2::ggplot(data.frame(x = 1:6, y = 6:1))
  p$mapping <- ggplot2::aes(x, y)
  for (name in names(p$mapping)) {
    p$mapping[[name]] <- rlang::new_quosure(rlang::get_expr(p$mapping[[name]]), baseenv())
  }
  formula <- rlang::new_formula(NULL, quote(utils::head(.x, 4)), baseenv())
  small <- fmt_point(list(p, p), data = formula, sample_n = 2)[[1]]
  peer <- ggplot2::ggplot(data.frame(x = 1:100000, y = seq_len(100000)))
  peer$mapping <- p$mapping
  large <- fmt_point(list(p, peer), data = formula, sample_n = 2)[[1]]
  expect_equal(length(serialize(large$layers[[1]]$data, NULL)),
               length(serialize(small$layers[[1]]$data, NULL)))
  expect_equal(nrow(ggplot2::ggplot_build(large)$data[[1]]), 2L)
})

test_that("point layers respect local mappings and explicit aesthetic overrides", {
  d <- data.frame(x = 1:6, y = 6:1, g = rep(c("a", "b"), 3))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y))
  native <- ggplot2::ggplot_build(p + ggplot2::geom_point(ggplot2::aes(shape = g)))$data[[1]]
  result <- ggplot2::ggplot_build(fmt_point(p, mapping = ggplot2::aes(shape = g)))$data[[1]]
  expect_equal(result$shape, native$shape)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, shape = g, size = y))
  result <- ggplot2::ggplot_build(fmt_point(p, shape = 17, size = 7))$data[[1]]
  expect_equal(result$shape, rep(17, 6))
  expect_equal(result$size, rep(7, 6))
  result <- ggplot2::ggplot_build(fmt_point(p, inherit.aes = FALSE,
    mapping = ggplot2::aes(x, y), size = 7))$data[[1]]
  expect_equal(result$size, rep(7, 6))
})

test_that("sampling uses the effective layer mapping", {
  d <- data.frame(x = 1:12, y = 12:1, g = rep(c("a", "b"), 6))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y))
  result <- fmt_point(p, mapping = ggplot2::aes(colour = g), sample_n = 2)
  expect_equal(nrow(result$layers[[1]]$data), 4L)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = g))
  result <- fmt_point(p, inherit.aes = FALSE, mapping = ggplot2::aes(x, y), sample_n = 2)
  expect_equal(nrow(result$layers[[1]]$data), 2L)
})

test_that("automatic dodging uses explicit and layer-local groups", {
  d <- data.frame(x = rep(c("x", "y"), each = 4), y = 1:8,
                  g = rep(c("a", "b"), 4))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, group = g))
  native <- ggplot2::ggplot_build(p + ggplot2::geom_point(
    position = ggplot2::position_dodge(width = 0.8)))$data[[1]]
  result <- ggplot2::ggplot_build(fmt_point(p))$data[[1]]
  expect_equal(result$x, native$x)
  reference <- if (utils::packageVersion("ggplot2") < "4.0.0")
    p + ggplot2::aes(fill = factor(g)) else p
  native_jitter <- ggplot2::ggplot_build(reference + ggplot2::geom_point(
    position = ggplot2::position_jitterdodge(jitter.width = 0.2,
      jitter.height = 0, dodge.width = 0.8, seed = 42)))$data[[1]]
  expect_equal(ggplot2::ggplot_build(fmt_point(p, type = "jitter"))$data[[1]]$x,
               native_jitter$x)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y))
  result <- ggplot2::ggplot_build(fmt_point(p, mapping = ggplot2::aes(group = g)))$data[[1]]
  expect_equal(result$x, native$x)
  result <- ggplot2::ggplot_build(fmt_point(p, mapping = ggplot2::aes(group = g),
                                           dodge.width = 0))$data[[1]]
  expect_equal(as.numeric(result$x), rep(1:2, each = 4))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = g))
  result <- fmt_point(p, inherit.aes = FALSE, mapping = ggplot2::aes(x, y))
  expect_s3_class(result$layers[[1]]$position, "PositionIdentity")
})

test_that("beeswarm arguments reach the position adjustment", {
  skip_if_not_installed("ggbeeswarm")
  p <- ggplot2::ggplot(data.frame(x = rep("a", 8), y = rep(1:4, 2)),
                       ggplot2::aes(x, y))
  result <- fmt_point(p, type = "beeswarm",
                      beeswarm.args = list(priority = "descending", side = 1))
  native <- p + ggbeeswarm::geom_beeswarm(size = 1, shape = 19,
    cex = 3, corral = "wrap", corral.width = 0.5, dodge.width = 0.8,
    priority = "descending", side = 1)
  expect_equal(ggplot2::ggplot_build(result)$data[[1]]$x,
               ggplot2::ggplot_build(native)$data[[1]]$x)
  expect_identical(result$layers[[1]]$position$priority, "descending")
  expect_equal(result$layers[[1]]$position$side, 1)
  if (requireNamespace("ragg", quietly = TRUE)) {
    capture <- function(q) {
      device <- ragg::agg_capture(width = 640, height = 480, res = 100)
      on.exit(grDevices::dev.off(), add = TRUE)
      print(q)
      device(native = TRUE)
    }
    expect_identical(capture(result), capture(native))
  }
  expect_error(fmt_point(p, type = "beeswarm", beeswarm.args = list(priorit = "none")),
               "beeswarm.args.*priorit")
  expect_error(fmt_point(p, type = "beeswarm", beeswarm.args = list(cex = 2, cex = 3)),
               "beeswarm.args.*unique")
})

test_that("sampling controls reject invalid sizes consistently", {
  d <- data.frame(x = 1:6, y = 6:1, g = rep(c("a", "b"), 3))
  for (mapping in list(ggplot2::aes(x, y), ggplot2::aes(x, y, colour = g))) {
    p <- ggplot2::ggplot(d, mapping)
    for (invalid in list(2.5, -1, NA_real_, Inf, numeric(), c(1, 2), TRUE, "2")) {
      expect_error(fmt_point(p, sample_n = invalid), "sample_n.*non-negative integer")
    }
    expect_equal(nrow(fmt_point(p, sample_n = 0)$layers[[1]]$data), 0L)
    expect_error(fmt_point(p, sample_n = 2, seed = NA_real_), "seed")
  }
})

test_that("sampling groups cannot silently recycle incompatible lengths", {
  d <- data.frame(x = 1:6, y = 6:1)
  bad_groups <- c("a", "b")
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = bad_groups))
  expect_error(fmt_point(p, sample_n = 2), "colour.*length")
})

test_that("point layout controls fail early with argument-specific errors", {
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 3:1), ggplot2::aes(x, y))
  expect_error(fmt_point(p, dodge.width = -1), "dodge.width")
  expect_error(fmt_point(p, white_border = NA), "white_border")
  expect_error(fmt_point(p, rasterize = NA), "rasterize")
  expect_error(fmt_point(p, rasterize = TRUE, rasterize.dpi = 0), "rasterize.dpi")
  for (args in list(list(0.2), list(width = 0.2, width = 0.3),
                    stats::setNames(list(0.2), NA_character_), list(widht = 0.2))) {
    expect_error(fmt_point(p, type = "jitter", jitter.args = args), "jitter.args")
  }
  expect_error(fmt_point(p, type = "jitter", jitter.args = list(width = -1)),
               "jitter.args.*width")
  native <- p + ggplot2::geom_point(shape = 19, size = 1,
    position = ggplot2::position_jitter(width = NULL, height = 0, seed = 42))
  result <- fmt_point(p, type = "jitter", jitter.args = list(width = NULL))
  expect_equal(ggplot2::ggplot_build(result)$data[[1]]$x,
               ggplot2::ggplot_build(native)$data[[1]]$x)
})

test_that("stratified sampling preserves data frames with one or complex columns", {
  d <- data.frame(x = 1:12)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, x, colour = factor(x %% 2)))
  sampled <- fmt_point(p, sample_n = 2)$layers[[1]]$data
  expect_s3_class(sampled, "data.frame")
  expect_identical(names(sampled), "x")
  expect_equal(nrow(sampled), 4L)
  expect_equal(as.integer(table(sampled$x %% 2)), c(2L, 2L))
  d <- data.frame(x = 1:12, y = 12:1,
    g = factor(rep(c("b", "a", NA), 4), levels = c("b", "a", "unused")),
    date = as.Date("2020-01-01") + 1:12)
  d$list_column <- as.list(seq_len(12))
  d$matrix_column <- I(matrix(seq_len(24), ncol = 2))
  for (input in list(d, tibble::as_tibble(d))) {
    p <- ggplot2::ggplot(input, ggplot2::aes(x, y, colour = g))
    sampled <- fmt_point(p, sample_n = 2)$layers[[1]]$data
    expect_identical(class(sampled), class(input))
    expect_identical(names(sampled), names(input))
    expect_identical(levels(sampled$g), levels(input$g))
    expect_identical(sampled$date, input$date[sampled$x])
    expect_identical(sampled$list_column, input$list_column[sampled$x])
    expect_equal(as.vector(sampled$matrix_column),
                 as.vector(input$matrix_column[sampled$x, , drop = FALSE]))
    expect_identical(dim(sampled$matrix_column), c(6L, 2L))
    expect_equal(nrow(sampled), 6L)
  }
})

test_that("sampled white-border jitter also renders through rasterization", {
  skip_if_not_installed("ggrastr")
  skip_if_not_installed("ragg")
  d <- data.frame(x = rep(c("x", "y"), each = 6), y = 1:12,
                  g = rep(c("a", "b"), 6))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = g))
  result <- fmt_point(p, type = "jitter", data = ~ utils::head(.x, 10),
    sample_n = 2, white_border = TRUE, rasterize = TRUE)
  built <- ggplot2::ggplot_build(result)$data[[1]]
  expect_equal(nrow(built), 4L)
  expect_equal(built$colour, rep("#FFFFFF", 4))
  device <- ragg::agg_capture(width = 640, height = 480, res = 100)
  on.exit(grDevices::dev.off(), add = TRUE)
  expect_no_warning(print(result))
  expect_identical(dim(device(native = TRUE)), c(480L, 640L))
})

test_that("sampling uses the start expression of staged group colours", {
  d <- data.frame(x = 1:12, y = 12:1, g = rep(c("a", "b"), 6))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = ggplot2::stage(
    start = factor(g), after_scale = scales::alpha(colour, 0.5))))
  result <- fmt_point(p, sample_n = 2, white_border = TRUE)
  expect_equal(as.integer(table(result$layers[[1]]$data$g)), c(2L, 2L))
  built <- ggplot2::ggplot_build(result)$data[[1]]
  expect_equal(nrow(built), 4L)
  expect_setequal(built$fill, c("#F8766D80", "#00BFC480"))
})

test_that("white borders retain visible non-fillable and named symbols", {
  d <- data.frame(x = rep(letters[1:6], each = 2), y = rep(1:2, 6),
                  g = factor(rep(letters[1:6], each = 2)))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = g, shape = g))
  result <- fmt_point(p, white_border = TRUE)
  built <- ggplot2::ggplot_build(result)$data[[1]]
  colours <- function(g) {
    if (inherits(g, "points")) return(as.character(g$gp$col))
    unlist(c(lapply(g$grobs, colours), lapply(g$children, colours)), use.names = FALSE)
  }
  drawn <- colours(ggplot2::ggplotGrob(result))
  expect_true(all(scales::alpha(built$fill[!built$shape %in% 21:25], 1) %in% drawn))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y))
  for (shape in list("circle", "triangle", NULL)) {
    result <- fmt_point(p, shape = shape, colour = "red", white_border = TRUE)
    expect_no_warning(built <- ggplot2::ggplot_build(result)$data[[1]])
    expect_true(all(built$shape %in% 21:25))
    expect_equal(built$fill, rep("red", nrow(d)))
  }
  expect_no_warning(result <- fmt_point(p, shape = NA_character_, white_border = TRUE))
  expect_true(all(is.na(ggplot2::ggplot_build(result)$data[[1]]$shape)))
})

test_that("sampling distinguishes stage functions from ordinary column names", {
  d <- data.frame(x = 1:12, y = 12:1, stage = factor(rep(c("I", "II", "III"), 4)))
  for (name in c("stage", "after_stat", "after_scale", "from_theme")) {
    names(d)[3] <- name
    p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = !!rlang::sym(name)))
    sampled <- fmt_point(p, sample_n = 2)$layers[[1]]$data
    expect_equal(as.integer(table(sampled[[name]])), rep(2L, 3))
  }
  names(d)[3] <- "stage"
  for (mapping in list(ggplot2::aes(x, y, group = stage),
                      ggplot2::aes(x, y, colour = factor(stage)),
                      ggplot2::aes(x, y, colour = ggplot2::stage(start = stage)))) {
    sampled <- fmt_point(ggplot2::ggplot(d, mapping), sample_n = 2)$layers[[1]]$data
    expect_equal(as.integer(table(sampled$stage)), rep(2L, 3))
  }
})

test_that("unmapped dplyr grouping does not change sampling", {
  d <- data.frame(x = 1:12, y = 12:1, g = rep(letters[1:3], 4))
  expected <- fmt_point(ggplot2::ggplot(d, ggplot2::aes(x, y)), sample_n = 2)$layers[[1]]$data
  for (input in list(dplyr::group_by(d, g), dplyr::rowwise(d))) {
    out <- fmt_point(ggplot2::ggplot(input, ggplot2::aes(x, y)), sample_n = 2)
    sampled <- out$layers[[1]]$data
    expect_equal(nrow(sampled), 2L)
    expect_identical(class(sampled), class(input))
    expect_identical(sampled$x, expected$x)
    expect_no_warning(ggplot2::ggplot_build(out))
  }
})

test_that("continuous and null aesthetics do not trigger dodge", {
  d <- data.frame(x = rep(c("x", "y"), each = 6), y = 1:12)
  for (mapping in list(ggplot2::aes(x, y, colour = y), ggplot2::aes(x, y, size = y),
                      ggplot2::aes(x, y, alpha = y), ggplot2::aes(x, y, colour = NULL))) {
    p <- ggplot2::ggplot(d, mapping)
    expected <- ggplot2::ggplot_build(fmt_point(p, type = "jitter", dodge.width = 0))$data[[1]]
    for (data in list(NULL, ~ .x)) {
      actual <- ggplot2::ggplot_build(fmt_point(p, type = "jitter", data = data))$data[[1]]
      expect_identical(actual$x, expected$x)
      expect_identical(actual$y, expected$y)
    }
  }
})

test_that("ignored geom arguments cannot partially match formatting controls", {
  d <- data.frame(x = 1:12, y = 12:1, g = rep(letters[1:3], 4))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = g))
  expect_warning(out <- fmt_point(p, sample_n = 2, inherit.aes_extra = FALSE),
                 "Ignoring unknown parameters")
  expect_equal(nrow(out$layers[[1]]$data), 6L)
  expect_true(out$layers[[1]]$inherit.aes)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y))
  expect_warning(out <- fmt_point(p, white_border = TRUE, fill_extra = "red"),
                 "Ignoring unknown parameters")
  expect_equal(ggplot2::ggplot_build(out)$data[[1]]$fill, rep("black", nrow(d)))
})

test_that("sampling diagnoses row vectors outside layer data", {
  d <- data.frame(x = 1:12, y = 12:1)
  colours <- rep(c("red", "blue"), 6)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y))
  expect_error(fmt_point(p, sample_n = 2, colour = colours), "Sampling.*scalar")
  for (mapping in list(ggplot2::aes(x, y, colour = .env$colours),
                      ggplot2::aes(x, y, colour = colours),
                      ggplot2::aes(x, y, colour = factor(.env[["colours"]])))) {
    p <- ggplot2::ggplot(d, mapping)
    expect_error(fmt_point(p, sample_n = 2), "Sampling.*external")
    deferred <- fmt_point(p, data = ~ .x, sample_n = 2)
    expect_error(ggplot2::ggplot_build(deferred), "Sampling.*external")
    expect_no_warning(ggplot2::ggplot_build(fmt_point(p, sample_n = 20)))
  }
  d$colours <- colours
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = colours))
  expect_equal(nrow(ggplot2::ggplot_build(fmt_point(p, sample_n = 2))$data[[1]]), 4L)
  d$matrix_column <- I(matrix(1:24, nrow = 12))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, matrix_column[, 1], colour = colours))
  expect_equal(nrow(ggplot2::ggplot_build(fmt_point(p, sample_n = 2))$data[[1]]), 4L)
})

test_that("explicit positions override automatic point positioning", {
  d <- data.frame(x = 1:6, y = 6:1, g = rep(c("a", "b"), 3))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = g))
  expected <- ggplot2::ggplot_build(p + ggplot2::geom_point(
    position = ggplot2::position_nudge(x = 1, y = 2)))$data[[1]]
  for (type in c("point", "jitter")) {
    actual <- ggplot2::ggplot_build(fmt_point(p, type = type,
      position = ggplot2::position_nudge(x = 1, y = 2)))$data[[1]]
    expect_identical(actual$x, expected$x)
    expect_identical(actual$y, expected$y)
  }
})

test_that("sampling preserves joint aesthetic and existing facet strata", {
  d <- expand.grid(g = c("a", "b"), h = c("c", "d"), panel = c("u", "v", "w"),
                    replicate = 1:5)
  d$x <- seq_len(nrow(d))
  d$y <- rev(d$x)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = g, fill = h)) +
    ggplot2::facet_wrap(~ panel)
  for (data in list(NULL, ~ .x)) {
    out <- fmt_point(p, sample_n = 2, data = data)
    built <- ggplot2::ggplot_build(out)$data[[1]]
    expect_equal(nrow(built), 24L)
    expect_true(all(table(built$colour, built$fill, built$PANEL) == 2L))
  }
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, group = g, colour = h)) +
    ggplot2::facet_grid(rows = ggplot2::vars(panel))
  sampled <- fmt_point(p, sample_n = 2)$layers[[1]]$data
  expect_equal(as.integer(table(sampled$g, sampled$panel)), rep(2L, 6))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::facet_wrap(~ panel)
  sampled <- fmt_point(p, sample_n = 2)$layers[[1]]$data
  expect_equal(as.integer(table(sampled$panel)), rep(2L, 3))
  layer_data <- d[c("x", "y")]
  out <- fmt_point(p, data = layer_data, sample_n = 2)
  expect_equal(nrow(ggplot2::ggplot_build(out)$data[[1]]), 6L)
})

test_that("joint sampling retains lexical group order and matrix columns", {
  d <- expand.grid(g = letters[1:12], h = c("u", "v"), replicate = 1:3)
  d$g <- factor(d$g, levels = c("unused", letters[1:12], "last"))
  d$x <- seq_len(nrow(d))
  d$y <- rev(d$x)
  d$matrix <- I(matrix(seq_len(nrow(d) * 2), ncol = 2,
    dimnames = list(paste0("r", d$x), c("one", "two"))))
  expected <- c(9L, 21L, 10L, 22L, 35L, 47L, 36L, 24L, 49L, 61L, 2L, 14L,
                27L, 39L, 28L, 64L, 53L, 17L, 6L, 66L, 7L, 67L, 8L, 20L)
  for (input in list(d, tibble::as_tibble(d))) {
    p <- ggplot2::ggplot(input, ggplot2::aes(x, y, colour = g, fill = h))
    sampled <- fmt_point(p, sample_n = 1)$layers[[1L]]$data
    expect_identical(sampled$x, expected)
    expect_identical(levels(sampled$g), levels(input$g))
    expect_identical(class(sampled), class(input))
    expect_equal(as.vector(sampled$matrix),
                 as.vector(input$matrix[expected, , drop = FALSE]))
    expect_identical(p$data, input)
  }
})

test_that("sampling keeps exact numeric facet values in joint strata", {
  values <- c(1, 1 + 1e-15, 1 + 2e-15)
  d <- expand.grid(g = c("a", "b"), panel = values, replicate = 1:4)
  d$x <- seq_len(nrow(d))
  d$y <- rev(d$x)
  for (mapping in list(ggplot2::aes(x, y), ggplot2::aes(x, y, colour = g))) {
    p <- ggplot2::ggplot(d, mapping) + ggplot2::facet_wrap(~ panel)
    expected <- if (is.null(mapping$colour)) rep(2L, 3) else rep(4L, 3)
    for (data in list(NULL, ~ .x, identity)) {
      out <- fmt_point(p, data = data, sample_n = 2, dodge.width = 0)
      built <- ggplot2::ggplot_build(out)$data[[1]]
      panel_ids <- match(d$panel[built$x], values)
      expect_equal(tabulate(panel_ids, nbins = 3), expected)
      if (!is.null(mapping$colour)) {
        expect_equal(as.integer(table(built$colour, panel_ids)), rep(2L, 6))
      }
    }
    expect_identical(p$data, d)
  }
})

test_that("returned point layers do not retain unrelated plot leaves", {
  make_plot <- function(n) {
    p <- ggplot2::ggplot(data.frame(x = rep(c("a", "b"), length.out = n),
      y = rep(1, n)), eval(quote(ggplot2::aes(x, y)), baseenv()))
    p$plot_env <- baseenv()
    p
  }
  environment(make_plot) <- baseenv()
  make_result <- function(n, settings) {
    do.call(fmt_point, c(list(plot = list(make_plot(12), make_plot(n))), settings))[[1L]]
  }
  environment(make_result) <- list2env(list(make_plot = make_plot, fmt_point = fmt_point),
                                      parent = baseenv())
  cases <- list(list(), list(sample_n = 2), list(white_border = TRUE),
    list(type = "jitter"), list(position = "identity"),
    list(data = rlang::new_formula(NULL, quote(.x), baseenv()), sample_n = 2))
  if (requireNamespace("ggbeeswarm", quietly = TRUE))
    cases <- c(cases, list(list(type = "beeswarm")))
  if (requireNamespace("ggrastr", quietly = TRUE))
    cases <- c(cases, list(list(rasterize = TRUE)))
  for (settings in cases) {
    small <- make_result(12L, settings)
    large <- make_result(2000L, settings)
    expect_equal(length(serialize(large, NULL)), length(serialize(small, NULL)))
    restored <- unserialize(serialize(large, NULL))
    expect_identical(ggplot2::ggplot_build(restored)$data,
                     ggplot2::ggplot_build(small)$data)
  }
})

test_that("factor configuration vectors do not count as external rows", {
  d <- data.frame(x = 1:12, y = 12:1, g = rep(c("Jan", "Feb"), 6))
  levels <- month.abb
  labels <- tolower(levels)
  mappings <- list(
    ggplot2::aes(x, y, colour = factor(g, levels = month.abb)),
    ggplot2::aes(x, y, colour = base::factor(g, .env$levels, .env$labels)),
    ggplot2::aes(x, y, colour = ordered(g, levels = .env$levels)))
  for (mapping in mappings) for (data in list(NULL, ~ .x)) {
    p <- ggplot2::ggplot(d, mapping)
    out <- fmt_point(p, sample_n = 2, data = data, dodge.width = 0)
    built <- ggplot2::ggplot_build(out)$data[[1L]]
    expect_equal(nrow(built), 4L)
    expect_equal(as.integer(table(built$colour)), c(2L, 2L))
  }
  colours <- rep(c("red", "blue"), 6)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = factor(colours, levels = colours)))
  expect_error(fmt_point(p, sample_n = 2), "Sampling.*external")
})

test_that("cut configuration vectors do not count as external rows", {
  d <- data.frame(x = 1:6, y = 6:1)
  breaks <- c(0, 2, 4, 6, 8, 10)
  labels <- letters[1:6]
  mappings <- list(
    ggplot2::aes(x, y, colour = cut(y, breaks = breaks)),
    ggplot2::aes(x, y, colour = base::cut(y, .env$breaks)),
    ggplot2::aes(x, y, colour = cut(y, 0:6, labels = .env$labels)))
  for (i in seq_along(mappings)) for (data in list(NULL, ~ .x, identity)) {
    p <- ggplot2::ggplot(d, mappings[[i]])
    out <- fmt_point(p, sample_n = 1, data = data, dodge.width = 0)
    built <- ggplot2::ggplot_build(out)$data[[1L]]
    expect_equal(nrow(built), c(3L, 3L, 6L)[[i]])
    expect_equal(as.integer(table(built$colour)), rep(1L, nrow(built)))
  }
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) +
    ggplot2::facet_wrap(ggplot2::vars(cut(y, breaks = .env$breaks)))
  out <- fmt_point(p, sample_n = 1)
  expect_equal(as.integer(table(ggplot2::ggplot_build(out)$data[[1L]]$PANEL)),
               c(1L, 1L, 1L))
})

test_that("cut configuration handling still rejects external row inputs", {
  d <- data.frame(x = 1:6, y = 6:1)
  external <- d$y
  breaks <- c(0, 2, 4, 6, 8, 10)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y,
    colour = base::cut(.env$external, breaks = breaks)))
  expect_error(fmt_point(p, sample_n = 1), "Sampling.*external")
  cut <- function(x, breaks) ifelse(x > breaks, "high", "low")
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = cut(y, breaks)))
  expect_error(fmt_point(p, sample_n = 1), "Sampling.*external")
})

test_that("sampling accepts anonymous and dynamically selected functions", {
  d <- data.frame(x = 1:12, y = 12:1, g = rep(c("a", "b"), 6))
  transform <- factor
  factory <- function() factor
  mappings <- list(
    ggplot2::aes(x, y, colour = (function(z) factor(z))(g)),
    ggplot2::aes(x, y, colour = (.env$transform)(g)),
    ggplot2::aes(x, y, colour = (factory())(g)))
  expected <- fmt_point(ggplot2::ggplot(d, ggplot2::aes(x, y, colour = g)),
    sample_n = 2, dodge.width = 0)
  for (mapping in mappings) for (data in list(NULL, ~ .x)) {
    p <- ggplot2::ggplot(d, mapping)
    out <- fmt_point(p, sample_n = 2, data = data, dodge.width = 0)
    expect_identical(ggplot2::ggplot_build(out)$data,
                     ggplot2::ggplot_build(expected)$data)
  }
  colours <- rep(c("red", "blue"), 6)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = (function(z) z)(colours)))
  expect_error(fmt_point(p, sample_n = 2), "Sampling.*external")
})

test_that("point leaves snapshot explicit and inherited position settings", {
  d <- data.frame(x = 1:6, y = 6:1)
  for (type in c("point", "jitter")) {
    parent <- ggplot2::position_nudge(x = 1, y = 2)
    position <- ggplot2::ggproto("PositionPointTest", parent)
    p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) +
      ggplot2::geom_point(position = position)
    out <- fmt_point(list(p, p), type = type, position = position)
    expected <- ggplot2::ggplot_build(p + ggplot2::geom_point(size = 1, shape = 19,
      position = ggplot2::position_nudge(x = 1, y = 2)))$data[[2L]]
    expect_identical(ggplot2::ggplot_build(out[[1L]])$data[[2L]], expected)
    expect_s3_class(out[[1L]]$layers[[2L]]$position, "PositionPointTest")
    position$x <- 3
    parent$y <- 4
    expect_equal(out[[1L]]$layers[[2L]]$position$x, 1)
    expect_equal(out[[2L]]$layers[[2L]]$position$y, 2)
    expect_identical(ggplot2::ggplot_build(out[[2L]])$data[[2L]], expected)
    out[[1L]]$layers[[2L]]$position$x <- 9
    expect_equal(out[[2L]]$layers[[2L]]$position$x, 1)
    expect_equal(position$x, 3)
    expect_equal(parent$x, 1)
    expect_identical(p$layers[[1L]]$position, position)
  }
})

test_that("point aliases override omitted defaults and mapped aesthetics", {
  d <- data.frame(x = 1:6, y = 6:1, g = rep(c("a", "b"), 3))
  plain <- ggplot2::ggplot(d, ggplot2::aes(x, y))
  expect_no_warning(out <- fmt_point(plain, pch = 17, cex = 4))
  expect_identical(ggplot2::ggplot_build(out)$data,
                   ggplot2::ggplot_build(plain + ggplot2::geom_point(pch = 17, cex = 4))$data)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, shape = g, size = y))
  native <- p + ggplot2::geom_point(pch = 17, cex = 4)
  for (type in c("point", "jitter")) {
    expect_no_warning(out <- fmt_point(p, type = type, pch = 17, cex = 4,
      position = "identity"))
    expect_identical(ggplot2::ggplot_build(out)$data, ggplot2::ggplot_build(native)$data)
    expect_no_warning(out <- fmt_point(p, type = type, shape = 15, size = 2,
      pch = 17, cex = 4, position = "identity"))
    built <- ggplot2::ggplot_build(out)$data[[1L]]
    expect_equal(built$shape, rep(15, 6))
    expect_equal(built$size, rep(2, 6))
  }
  expect_no_warning(out <- fmt_point(p, pch = 17, cex = 4, white_border = TRUE))
  expected <- fmt_point(p, shape = 17, size = 4, white_border = TRUE)
  expect_identical(ggplot2::ggplot_build(out)$data, ggplot2::ggplot_build(expected)$data)
  expect_error(fmt_point(p, sample_n = 2, cex = 1:6), "Sampling.*scalar")
  if (requireNamespace("ggbeeswarm", quietly = TRUE)) {
    expect_no_warning(out <- fmt_point(p, type = "beeswarm", pch = 17, cex = 5,
      beeswarm.args = list(cex = 2)))
    expected <- fmt_point(p, type = "beeswarm", shape = 17, beeswarm.args = list(cex = 2))
    expect_identical(ggplot2::ggplot_build(out)$data, ggplot2::ggplot_build(expected)$data)
  }
})

test_that("unused sampling strata retain factor levels and matrix attributes", {
  d <- data.frame(x = 1:24, y = 24:1,
    g = factor(rep(c("b", "a", NA), 8),
      levels = c("unused_first", "b", "unused_middle", "a", "unused_last")))
  d$matrix <- I(matrix(1:48, ncol = 2,
    dimnames = list(paste0("row", 1:24), c("one", "two"))))
  for (input in list(d, tibble::as_tibble(d))) for (k in c(0, 2)) {
    p <- ggplot2::ggplot(input, ggplot2::aes(x, y, group = g, colour = g)) +
      ggplot2::scale_colour_discrete(drop = FALSE)
    reference <- p
    reference$mapping$group <- ggplot2::aes(group = droplevels(g))$group
    withr::local_seed(321)
    before <- .Random.seed
    out <- fmt_point(p, sample_n = k)
    expected <- fmt_point(reference, sample_n = k)
    expect_equal(nrow(out$layers[[1L]]$data), 3L * k)
    expect_identical(out$layers[[1L]]$data, expected$layers[[1L]]$data)
    expect_identical(ggplot2::ggplot_build(out)$data, ggplot2::ggplot_build(expected)$data)
    expect_identical(levels(out$layers[[1L]]$data$g), levels(input$g))
    expect_identical(p$data, input)
    expect_identical(.Random.seed, before)
  }
})

test_that("white-border shape names retain missing entries in either order", {
  data <- data.frame(x = 1:3, y = 3:1)
  p <- ggplot2::ggplot(data, ggplot2::aes(x, y))
  for (shape in list(c(NA_character_, "circle open", "square open"),
                     c("circle open", NA_character_, "square open"))) {
    out <- fmt_point(p, shape = shape, white_border = TRUE)
    expected <- ifelse(is.na(shape), NA_real_, ifelse(shape == "circle open", 21, 22))
    expect_identical(ggplot2::ggplot_build(out)$data[[1]]$shape, expected)
  }
})

test_that("point sampling and positioning controls reject encoded or dimensional scalars", {
  for (arg in c("sample_n", "seed", "dodge.width", "rasterize.dpi")) {
    for (bad in list(matrix(1), structure(1, class = "integer64"))) {
      args <- list(plot = quote(stop("plot evaluated")))
      if (arg == "seed") args$sample_n <- 1
      if (arg == "rasterize.dpi") args$rasterize <- TRUE
      args[arg] <- list(bad)
      expect_error(do.call(fmt_point, args), arg)
    }
  }
  for (arg in c("white_border", "rasterize")) {
    args <- list(plot = quote(stop("plot evaluated")))
    args[arg] <- list(matrix(TRUE))
    expect_error(do.call(fmt_point, args), arg)
  }
  expect_error(fmt_point(stop("plot evaluated"), type = "jitter",
                          jitter.args = list(width = matrix(.2))), "jitter.args")
})

test_that("point sampling retains cold integer64 strata", {
  skip_if_not_installed("bit64")
  directory <- withr::local_tempdir()
  functions <- file.path(directory, "sample.R")
  fixture <- file.path(directory, "input.rds")
  script <- file.path(directory, "verify.R")
  dump(c(".fmt_point_sample", ".fmt_point_stage_args"), functions, envir = environment(fmt_point))
  d <- data.frame(x = 1:8, y = 8:1)
  d[["id"]] <- bit64::as.integer64(rep(c("-1", "-2", "-3", "-4"), each = 2L))
  saveRDS(d, fixture)
  writeLines(c(sprintf("source(%s)", deparse(functions)),
    sprintf("d <- readRDS(%s)", deparse(fixture)),
    "stopifnot(!('bit64' %in% loadedNamespaces()))",
    "result <- .fmt_point_sample(d, ggplot2::aes(x, y, group = id), sample_n = 1, seed = 42)",
    "stopifnot(nrow(result) == 4L, identical(sort(as.character(result$id)), c('-1', '-2', '-3', '-4')))",
    "cat('COLD_SAMPLE_OK\n')"), script)
  output <- suppressWarnings(system2(file.path(R.home('bin'), 'Rscript'), c('--vanilla', shQuote(script)), stdout = TRUE, stderr = TRUE))
  expect_null(attr(output, 'status'), info = paste(output, collapse = '\n'))
  expect_identical(tail(output, 1L), 'COLD_SAMPLE_OK')
  p <- fmt_point(ggplot2::ggplot(d, ggplot2::aes(x, y, group = id)), sample_n = 1)
  expect_equal(nrow(p$layers[[1L]]$data), 4L)
})

test_that("point sampling preserves typed time strata and their source columns", {
  skip_if_not_installed("lubridate")
  values <- list(as.Date(c(1, 1.5), origin = "1970-01-01"),
    as.POSIXct(c(1, 1 + .Machine$double.eps), origin = "1970-01-01", tz = "UTC"),
    as.difftime(c(1, 1 + .Machine$double.eps), units = "secs"),
    lubridate::seconds(c(1, 1 + .Machine$double.eps)),
    lubridate::dseconds(c(1, 1 + .Machine$double.eps)))
  withr::local_seed(321)
  before_seed <- .Random.seed
  for (value in values) {
    d <- data.frame(x = 1:8, y = 8:1)
    d$g <- rep(value, each = 4)
    before <- serialize(d, NULL)
    for (facet in c(FALSE, TRUE)) {
      p <- if (facet) ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::facet_wrap(~g) else
        ggplot2::ggplot(d, ggplot2::aes(x, y, group = g))
      sampled <- fmt_point(p, sample_n = 1)$layers[[1L]]$data
      expect_equal(nrow(sampled), 2L)
      expect_length(vctrs::vec_unique(sampled$g), 2L)
      expect_identical(class(sampled$g), class(d$g))
      expect_identical(serialize(d, NULL), before)
      expect_identical(.Random.seed, before_seed)
    }
  }
})

test_that("point sampling separates explicit NA factor levels from missing codes", {
  for (class in list("factor", c("ordered", "factor"))) {
    d <- data.frame(x = 1:8, y = 8:1)
    d$g <- structure(rep(c(1L, NA_integer_), each = 4), levels = NA_character_, class = class)
    for (facet in c(FALSE, TRUE)) for (k in c(0, 1, 3)) {
      p <- if (facet) ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::facet_wrap(~g) else
        ggplot2::ggplot(d, ggplot2::aes(x, y, group = g))
      sampled <- fmt_point(p, sample_n = k)$layers[[1L]]$data
      expect_equal(nrow(sampled), 2L * k)
      expect_equal(sum(is.na(sampled$g)), k)
      expect_equal(sum(!is.na(sampled$g)), k)
      expect_identical(levels(sampled$g), levels(d$g))
      expect_identical(class(sampled$g), class(d$g))
    }
  }
})

test_that("point sampling keeps exact labelled numeric strata", {
  skip_if_not_installed("haven")
  step <- .Machine$double.eps
  values <- rep(c(1, 1 + step), c(9L, 1L))
  d <- data.frame(x = 1:10, y = 11:20, g = haven::labelled(values, label = "Group"))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, group = g))
  out <- fmt_point(p, sample_n = 2L, seed = 1L)$layers[[1L]]$data
  expect_identical(sort(unique(as.double(out$g))), c(1, 1 + step))
  expect_equal(nrow(out), 3L)
  expect_s3_class(out$g, "haven_labelled")
  expect_identical(d$g, haven::labelled(values, label = "Group"))
})

test_that("point sampling defers legacy computed aesthetics", {
  withr::local_options(lifecycle_verbosity = "quiet")
  data <- data.frame(x = rep(1:3, each = 4L))
  mappings <- list(
    ggplot2::aes(x, colour = ..count..),
    ggplot2::aes(x, colour = stat(count)),
    ggplot2::aes(x, colour = ggplot2::after_stat(count))
  )
  counts <- lapply(mappings, function(mapping) {
    plot <- fmt_point(ggplot2::ggplot(data, mapping), sample_n = 5,
                      stat = "count", dodge.width = 0)
    expect_equal(nrow(plot$layers[[1L]]$data), 5L)
    ggplot2::layer_data(plot)$count
  })
  expect_identical(counts[[1L]], counts[[3L]])
  expect_identical(counts[[2L]], counts[[3L]])
  expect_equal(sum(counts[[3L]]), 5)
})

test_that("single point strata skip redundant factor reconstruction", {
  d <- data.frame(x = 1:10, y = 10:1,
    group = factor(rep(c("C", "A", NA, "A", "C"), 2L), levels = c("C", "unused", "A")))
  mapping <- ggplot2::aes(x, y, group = group)
  expected <- .fmt_point_sample(d, mapping, sample_n = 2, seed = 12)
  fn <- .fmt_point_sample
  env <- new.env(parent = environment(fn))
  env$droplevels <- function(...) stop("rebuilt an ordinary point stratum")
  environment(fn) <- env
  expect_identical(fn(d, mapping, sample_n = 2, seed = 12), expected)
})

test_that("fmt_point skips automatic positioning with an explicit position", {
  d <- data.frame(x = rep(c("a", "b"), each = 5L), y = 1:10, g = rep(c("one", "two"), 5L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = g))
  fn <- fmt_point
  env <- new.env(parent = environment(fn))
  env$do.call <- function(what, ...) {
    if (identical(what, ggplot2::ggproto)) stop("constructed an unused dodge")
    base::do.call(what, ...)
  }
  environment(fn) <- env
  for (type in c("jitter", "point")) {
    built <- ggplot2::layer_data(fn(p, type = type, position = ggplot2::position_identity()))
    expect_equal(as.numeric(built$x), rep(1:2, each = 5L))
    expect_equal(built$y, d$y)
  }
})

test_that("point sampling leaves full-length group and facet vectors unreplicated", {
  d <- data.frame(x = 1:24, y = 24:1, g = ordered(rep(c("a", "b", NA), 8L)),
                  panel = rep(c("one", "two"), each = 12L))
  mapping <- ggplot2::aes(x, y, group = g)
  facets <- ggplot2::vars(panel)
  expected <- .fmt_point_sample(d, mapping, sample_n = 2L, seed = 40L, facets = facets)
  fn <- .fmt_point_sample
  env <- new.env(parent = environment(fn))
  env$rep_len <- function(x, length.out) {
    if (length(x) == nrow(d)) stop("recycled a row-aligned point stratum")
    base::rep_len(x, length.out)
  }
  environment(fn) <- env
  expect_identical(fn(d, mapping, sample_n = 2L, seed = 40L, facets = facets), expected)

  # Preserve the recycling dispatch for custom strata and matrix columns.
  custom <- d
  custom$g <- structure(rep(c(1L, 2L, NA_integer_), 8L), class = "custom_stratum")
  custom$panel <- I(matrix(d$panel, ncol = 1L))
  plain <- custom
  plain$g <- rep_len(custom$g, nrow(custom))
  plain$panel <- rep_len(custom$panel, nrow(custom))
  used <- character()
  env$rep_len <- function(x, length.out) {
    used <<- c(used, class(x)[1L])
    base::rep_len(x, length.out)
  }
  expect_identical(fn(custom, mapping, sample_n = 2L, seed = 40L, facets = facets)$x,
    .fmt_point_sample(plain, mapping, sample_n = 2L, seed = 40L, facets = facets)$x)
  expect_identical(used, c("custom_stratum", "AsIs"))
})

test_that("zero point sampling does not draw random indices", {
  d <- data.frame(x = 1:12, y = 12:1, g = factor(rep(c("a", "b"), 6L)))
  fn <- .fmt_point_sample
  env <- new.env(parent = environment(fn))
  env$sample.int <- function(...) stop("drew random indices for a zero-row sample")
  environment(fn) <- env
  for (mapping in list(ggplot2::aes(x, y), ggplot2::aes(x, y, group = g))) {
    expect_identical(fn(d, mapping, sample_n = 0L, seed = 2L), d[FALSE, , drop = FALSE])
  }
  expect_error(fn(d, ggplot2::aes(x, y), sample_n = 0L, seed = 2L,
                  fixed = list(size = 1:12)), "scalar fixed aesthetics")
})

test_that("point sampling visits only observed factor strata", {
  d <- data.frame(x = 1:40, y = 41:80, group = factor(rep("a", 40),
    levels = c("a", paste0("unused", 1:30))))
  mapping <- ggplot2::aes(x, y, group = group)
  expected <- .fmt_point_sample(d, mapping, sample_n = 3L, seed = 12L)
  fn <- .fmt_point_sample
  environment(fn) <- list2env(list(lapply = function(X, FUN, ...) {
    if (length(X) > 1L && all(vapply(X, is.integer, logical(1))) && any(lengths(X) == 0L))
      stop("empty stratum callback")
    base::lapply(X, FUN, ...)
  }), parent = environment(fn))
  expect_identical(fn(d, mapping, sample_n = 3L, seed = 12L), expected)
  d$group <- addNA(d$group)
  d$group[1L] <- NA
  expect_identical(fn(d, mapping, sample_n = 3L, seed = 12L),
    .fmt_point_sample(d, mapping, sample_n = 3L, seed = 12L))
})

test_that("position clones preserve deferred field bindings", {
  for (active in c(TRUE, FALSE)) {
    reads <- 0L
    position <- ggplot2::position_jitter(width = 0.1, height = 0, seed = 42)
    rm("width", envir = position)
    if (active) makeActiveBinding("width", function() { reads <<- reads + 1L; 0.1 }, position) else
      delayedAssign("width", { reads <<- reads + 1L; 0.1 }, assign.env = position, eval.env = new.env(parent = environment()))
    position$.hidden <- 12
    copy <- .clone_plot_position(position)
    expect_equal(reads, 0L)
    if (active) expect_true(bindingIsActive("width", copy)) else
      expect_true(rlang::env_binding_are_lazy(copy, "width")[[1L]])
    expect_identical(copy$width, 0.1)
    expect_equal(reads, 1L)
    position$.hidden <- 99
    expect_identical(copy$.hidden, 12)
  }
})

test_that("sampling constructor lookup preserves native deferred function semantics", {
  d <- data.frame(x = 1:4, y = 4:1, g = rep(c("A", "B"), each = 2))
  reads <- 0L
  e <- new.env(parent = globalenv())
  makeActiveBinding("factor", function() {
    reads <<- reads + 1L
    if (reads == 1L) base::factor else function(x, ...) base::factor(rep("A", length(x)))
  }, e)
  mapping <- ggplot2::aes(x, y, group = factor(g))
  mapping[["group"]] <- rlang::quo_set_env(mapping[["group"]], e)
  sampled <- .fmt_point_sample(d, mapping, sample_n = 1L, seed = 42L)
  expect_equal(reads, 1L)
  expect_equal(nrow(sampled), 2L)
  e <- list2env(list(factor = 1, lev = c("A", "B", "C", "D")), parent = globalenv())
  mapping <- ggplot2::aes(x, y, group = factor(g, levels = lev))
  mapping[["group"]] <- rlang::quo_set_env(mapping[["group"]], e)
  expect_equal(nrow(.fmt_point_sample(d, mapping, sample_n = 1L, seed = 42L)), 2L)
  forced_during_inspection <- FALSE
  e <- new.env(parent = globalenv())
  delayedAssign("ordered", {
    forced_during_inspection <<- any(vapply(sys.calls(), function(call) {
      identical(call[[1L]], quote(external_vector))
    }, logical(1)))
    base::ordered
  }, assign.env = e, eval.env = new.env(parent = environment()))
  mapping <- ggplot2::aes(x, y, group = ordered(g))
  mapping[["group"]] <- rlang::quo_set_env(mapping[["group"]], e)
  expect_equal(nrow(.fmt_point_sample(d, mapping, sample_n = 1L, seed = 42L)), 2L)
  expect_false(forced_during_inspection)
})

test_that("ordinary whole point shapes use numeric code lookup", {
  fn <- .shape_convert
  env <- new.env(parent = environment(fn))
  env$as.character <- function(x, ...) {
    if (is.numeric(x) && length(x) > 100L) stop("decoded all numeric shapes")
    base::as.character(x, ...)
  }
  environment(fn) <- env
  for (shapes in list(rep(c(0L, 19L, 21L, 8L, NA_integer_), 40L),
                      rep(c(0, 19, 21, 8, NA_real_), 40L))) {
    names(shapes) <- seq_along(shapes)
    expect_identical(fn(shapes), .shape_convert(shapes))
  }
})

test_that("filled point panels reuse all or no foreground rows", {
  base_plot <- ggplot2::ggplot(data.frame(x = 1:20, y = 20:1), ggplot2::aes(x, y)) +
    ggplot2::geom_point(shape = 8, fill = "red")
  build <- ggplot2::ggplot_build(base_plot)
  data <- build$data[[1L]]
  params <- build$layout$panel_params[[1L]]
  coord <- build$layout$coord
  fn <- .fmt_point_draw_panel
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, i, ...) {
    if (is.data.frame(x) && identical(names(x), names(data)) &&
        !missing(i) && is.logical(i) && length(i) == nrow(data)) {
      stop("subset a complete point panel")
    }
    base::"["(x, i, ...)
  }
  environment(fn) <- env
  expect_s3_class(fn(data, params, coord), "gTree")
  data$shape <- 21L
  expect_s3_class(fn(data, params, coord), "points")
})

test_that("sampling sparse coded missing point strata uses observed levels only", {
  levels <- c(paste0("unused", seq_len(2000L)), NA_character_)
  d <- data.frame(g = structure(rep(c(3L, 2001L, NA_integer_, 30L), 14L),
    levels = levels, class = "factor"), x = seq_len(56L))
  mapping <- ggplot2::aes(group = g)
  expected <- .fmt_point_sample(d, mapping, sample_n = 3L, seed = 17L)
  fn <- .fmt_point_sample
  env <- new.env(parent = environment(fn))
  env$seq_along <- function(x) {
    if (identical(x, levels)) stop("formatted unused coded sampling strata")
    base::seq_along(x)
  }
  environment(fn) <- env
  expect_identical(fn(d, mapping, sample_n = 3L, seed = 17L), expected)
})

test_that("explicit point grouping skips the mapped aesthetic scan", {
  fn <- .fmt_point_position_setup
  env <- new.env(parent = environment(fn))
  env$vapply <- function(...) stop("inspected unused mapped aesthetics")
  environment(fn) <- env
  self <- list(explicit_group = TRUE,
    dodge = list(setup_params = function(data) list(n = nrow(data))),
    plain = list(setup_params = function(data) list()))
  data <- data.frame(fill = rep(c("a", "b"), 100), x = 1:200, y = 1:200)
  expect_identical(fn(self, data), list(position = self$dodge, args = list(n = 200L)))
})

test_that("shape name detection skips collecting every nonmissing point index", {
  x <- rep(c(NA_character_, "triangle", "circle", "square cross"), 300L)
  fn <- .shape_convert
  env <- new.env(parent = environment(fn))
  env$which <- function(x, ...) stop("collected nonmissing shape positions")
  environment(fn) <- env
  for (value in list(x, c(NA_character_, NA_character_), c("q", "square"))) {
    expect_identical(fn(value), .shape_convert(value))
  }
})

test_that("unconverted shapes keep their names without replacement", {
  fn <- .shape_convert
  env <- new.env(parent = environment(fn))
  env[["[<-"]] <- function(x, i, ..., value) {
    if (identical(substitute(i), quote(!is.na(converted))) && !any(i))
      stop("replaced an empty set of converted point shapes")
    base::"[<-"(x, i, ..., value = value)
  }
  environment(fn) <- env
  for (value in list(c(A = 4, B = 7, C = 8, D = NA), c(12, 19, 5, NA), c("q", "z"))) {
    expect_identical(fn(value), .shape_convert(value))
  }
})

test_that("point sampling preserves complete factor strata without recoding missing levels", {
  d <- data.frame(row = 1:15, group = ordered(rep(c("b", "a", "c"), 5L),
    levels = c("c", "b", "unused", "a")))
  mapping <- ggplot2::aes(group = group)
  fn <- .fmt_point_sample
  environment(fn) <- list2env(list(addNA = function(x, ...) {
    if (is.factor(x) && !anyNA(x)) stop("recoded a complete point sampling stratum")
    base::addNA(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(d, mapping, 2L, 481L), .fmt_point_sample(d, mapping, 2L, 481L))
  d[["group"]][1L] <- NA
  expect_identical(fn(d, mapping, 2L, 481L), .fmt_point_sample(d, mapping, 2L, 481L))
})

test_that("point sampling retains all rows directly when every stratum fits", {
  d <- data.frame(row = seq_len(15L), group = ordered(rep(c("b", "a", "c"), 5L),
    levels = c("c", "b", "unused", "a")))
  map <- ggplot2::aes(group = group)
  fn <- .fmt_point_sample
  environment(fn) <- list2env(list(lapply = function(X, FUN, ...) {
    if (identical(substitute(X), quote(rows)) && identical(names(formals(FUN)), "indices") &&
        all(lengths(X) <= 5L))
      stop("called the sampler for every group already within the cap")
    base::lapply(X, FUN, ...)
  }), parent = environment(fn))
  expect_identical(fn(d, map, 5L, 11L), .fmt_point_sample(d, map, 5L, 11L))
  d[["group"]][1:4] <- "a"
  expect_identical(fn(d, map, 3L, 11L), .fmt_point_sample(d, map, 3L, 11L))
})

test_that("complete numeric point sampling strata keep their sorted distinct order", {
  d <- data.frame(x = seq_len(30L), y = 31:60, g = rep(c(1, -1, 0, Inf, -Inf), 6L))
  mapping <- ggplot2::aes(x, y, group = g)
  fn <- .fmt_point_sample
  environment(fn) <- list2env(list(as.factor = function(x) {
    if (is.double(x) && length(x) == 5L && !anyNA(x)) stop("refactored sorted complete numeric strata")
    base::as.factor(x)
  }), parent = environment(fn))
  draw <- function(f) f(d, mapping, sample_n = 2L, seed = 917L)
  expect_identical(draw(fn), draw(.fmt_point_sample))
  d$g[1:2] <- c(NA_real_, NaN)
  expect_identical(draw(fn), draw(.fmt_point_sample))
})

test_that("point sampling distinguishes literal lookups of external and data vectors", {
  d <- data.frame(x = seq_len(12L), y = 13:24, g = rep(c("a", "b"), 6L))
  external <- d$g
  draw <- function(mapping) fmt_point(ggplot2::ggplot(d, mapping), sample_n = 2L)
  expect_error(draw(ggplot2::aes(x, y, colour = get("external"))),
               "Sampling cannot align external row vectors")
  expect_error(draw(ggplot2::aes(x, y, colour = base::get(x = "external"))),
               "Sampling cannot align external row vectors")
  columns <- draw(ggplot2::aes(x, y, colour = get("g")))
  expect_equal(nrow(ggplot2::layer_data(columns)), 4L)
  get <- function(x) "custom"
  scalar <- draw(ggplot2::aes(x, y, colour = get("external")))
  expect_equal(nrow(ggplot2::layer_data(scalar)), 2L)
})

test_that("point sampling keeps complete single-stratum partitions", {
  d <- data.frame(x = seq_len(12L), y = 13:24, g = factor(rep(c("b", "a"), 6L)))
  mapping <- ggplot2::aes(x, y, group = g)
  fn <- .fmt_point_sample
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(rows)) && is.logical(i) && all(i))
      stop("sliced complete sampling partitions")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(fn))
  expected <- .fmt_point_sample(d, mapping, sample_n = 2L, seed = 8L)
  expect_identical(fn(d, mapping, sample_n = 2L, seed = 8L), expected)
})

test_that("point sampling rejects injected row vector literals", {
  d <- data.frame(x = 1:12, y = 13:24, g = rep(c("b", "a"), 6L))
  vector <- d$g
  draw <- function(mapping) fmt_point(ggplot2::ggplot(d, mapping), sample_n = 2L)
  expect_error(draw(ggplot2::aes(x, y, colour = !!vector)),
    "Sampling cannot align external row vectors")
  expect_error(draw(ggplot2::aes(x, y, shape = factor(!!vector))),
    "Sampling cannot align external row vectors")
  sampled <- draw(ggplot2::aes(x, y, group = g, colour = !!"literal"))
  expect_equal(nrow(ggplot2::layer_data(sampled)), 4L)
})

test_that("point sampling reuses ordered multicolumn group partitions", {
  d <- data.frame(x = 1:12, y = 1:12, f = rep(c("a", "b"), each = 3L), g = rep(c("L", "R"), each = 6L))
  fn <- .fmt_point_sample
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(groups$loc)) && !is.unsorted(i))
      stop("reordered existing point sampling group lists")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(fn))
  run <- function(f, d) f(d, ggplot2::aes(x, y, fill = f, colour = g), 1L, 7L)
  expect_identical(run(fn, d), run(.fmt_point_sample, d))
  expect_identical(run(fn, d[12:1, ]), run(.fmt_point_sample, d[12:1, ]))
})

test_that("numeric point shapes are not rounded by a character fallback", {
  fractional <- 19 + 16 * .Machine$double.eps
  expect_true(fractional > 19)
  x <- c(19, fractional, 0, NA_real_)
  expect_identical(.shape_convert(x), c(21, fractional, 22, NA_real_))
  expect_identical(.shape_convert(c("19", "6", "13")), c("21", "25", "13"))
})

test_that("sparse point sampling splits native codes without dropping all unused levels", {
  d <- data.frame(x = 1:40, y = 41:80, group = factor(rep(c("b", "a"), each = 20L),
    levels = c("a", paste0("unused", seq_len(1000L)), "b")))
  mapping <- ggplot2::aes(x, y, group = group)
  expected <- .fmt_point_sample(d, mapping, sample_n = 3L, seed = 12L)
  fn <- .fmt_point_sample
  environment(fn) <- list2env(list(droplevels = function(x, ...) {
    if (is.factor(x) && length(x) == nrow(d)) stop("rebuilt the sparse point sampling factor")
    base::droplevels(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(d, mapping, sample_n = 3L, seed = 12L), expected)
  expect_identical(as.character(expected$group), rep(c("a", "b"), each = 3L))
})

test_that("factor sampling tuples need codes without synthetic levels", {
  g <- structure(rep(c(3L, 9000L, NA_integer_, 3L, 9000L, NA_integer_), 4L),
                 levels = c(as.character(1:8999), NA_character_), class = "factor")
  d <- data.frame(id = seq_along(g), g = g, f = rep(c("x", "x", "x", "y", "y", "y"), 4L))
  f <- .fmt_point_sample
  environment(f) <- list2env(list(as.character = function(x, ...) {
    if (identical(substitute(x), quote(seq_along(levels(x)))))
      stop("built synthetic labels for complete factor dictionaries")
    base::as.character(x, ...)
  }), parent = environment(f))
  out <- f(d, ggplot2::aes(group = g), sample_n = 1L, seed = 31L, facets = list(rlang::quo(f)))
  expect_identical(sort(unique(as.integer(out$g))), c(3L, 9000L))
  expect_equal(sum(is.na(as.integer(out$g))), 2L)
  expect_equal(nrow(out), 6L)
})

test_that("converted fill shapes skip mapping a second time", {
  f <- .shape_convert
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (is.integer(x) && identical(x, 21:25)) stop("matched already fillable point shapes")
    base::match(x, table, ...)
  }), parent = environment(f))
  expect_identical(f(21:25), 21:25)
  expect_identical(f(c(a = 19, b = 24, c = NA)), c(a = 21, b = 24, c = NA_real_))
})

test_that("fillable integer point panels avoid foreground row flags", {
  f <- .fmt_point_draw_panel
  environment(f) <- list2env(list("%in%" = function(x, table) {
    if (identical(x, rep(21:25, 4L))) stop("built a foreground mask for filled point shapes")
    base::"%in%"(x, table)
  }), parent = environment(f))
  p <- ggplot2::ggplot(data.frame(x = 1:20, s = rep(21:25, 4L)), ggplot2::aes(x, x, shape = I(s))) +
    ggplot2::geom_point()
  built <- ggplot2::ggplot_build(p)
  d <- built$data[[1L]]
  d$shape <- as.integer(d$shape)
  out <- f(d, built$layout$panel_params[[1L]], built$layout$coord)
  expect_s3_class(out, "points")
  expect_length(out$pch, 20L)
})

test_that("point sampling reads ordinary symbol grouping columns directly", {
  d <- data.frame(x = 1:18, group = factor(rep(c("a", "b", "c"), 6L)))
  mapping <- ggplot2::aes(group = group)
  ref <- .fmt_point_sample(d, mapping, 2L, 73L)
  evaluation <- rlang::eval_tidy
  local_mocked_bindings(eval_tidy = function(expr, data = NULL, ...) {
    if (identical(data, d) && identical(rlang::get_expr(expr), quote(group)))
      stop("constructed a data mask for point grouping")
    evaluation(expr, data = data, ...)
  }, .package = "rlang")
  expect_identical(.fmt_point_sample(d, mapping, 2L, 73L), ref)
})

test_that("unmapped numeric shape codes with missing entries skip the lookup", {
  fn <- .shape_convert
  environment(fn) <- list2env(list("match" = function(x, table, ...) {
    if (is.numeric(x) && anyNA(x) && all(x[!is.na(x)] > 20L)) stop("unnecessary match in .shape_convert")
    base::match(x, table, ...)
  }), parent = environment(fn))
  shape <- c(a = 21L, b = NA_integer_, c = 25L)
  expect_identical(fn(shape), shape)
  expect_identical(fn(NA_integer_), NA_integer_)
  expect_identical(fn(c(1L, NA_integer_, 25L)), c(21, NA_real_, 25))
})

test_that("single complete sampling strata reuse row order", {
  fn <- .fmt_point_sample
  environment(fn) <- list2env(list("split" = function(x, f, ...) {
    if (is.factor(f) && nlevels(f) == 1L && !anyNA(f)) stop("unnecessary split in .fmt_point_sample")
    base::split(x, f, ...)
  }), parent = environment(fn))
  d <- data.frame(x = seq_len(50L), y = 50:1, g = factor("only"))
  map <- ggplot2::aes(x, y, colour = g)
  expect_identical(fn(d, map, 10L, 813L), .fmt_point_sample(d, map, 10L, 813L))
  d$g[1L] <- NA
  expect_identical(fn(d, map, 10L, 813L), .fmt_point_sample(d, map, 10L, 813L))
})

test_that("complete fixed point attributes skip empty mapping validation", {
  fn <- .fmt_point_sample
  environment(fn) <- list2env(list("lengths" = function(x, ...) {
    if (identical(substitute(x), quote(fixed)) && !length(x)) stop("unnecessary lengths in .fmt_point_sample")
    base::lengths(x, ...)
  }), parent = environment(fn))
  d <- data.frame(x = 1:20, y = 20:1)
  map <- ggplot2::aes(x, y)
  expect_identical(fn(d, map, 5L, 121L), .fmt_point_sample(d, map, 5L, 121L))
  expect_error(fn(d, map, 5L, 121L, fixed = list(colour = c("red", "blue"))), "scalar fixed")
})

test_that("point sampling diagnoses external row vectors read through get0", {
  d <- data.frame(x = 1:20, y = 20:1)
  external <- seq_len(nrow(d))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, get0("external")))
  expect_error(fmt_point(p, sample_n = 5L), "external row vectors")
  p <- ggplot2::ggplot(d, ggplot2::aes(x, base::get0("y")))
  expect_no_error(out <- fmt_point(p, sample_n = 5L))
  expect_equal(nrow(ggplot2::ggplot_build(out)$data[[1L]]), 5L)
})

test_that("point sampling exits a staged expression at the first calculated piece", {
  fn <- .fmt_point_sample
  environment(fn) <- list2env(list("vapply" = function(X, FUN, FUN.VALUE, ...) {
    if (identical(substitute(X), quote(as.list(expr)[-1L])) && length(X) > 1L) stop("unexpected vapply in .fmt_point_sample")
    base::vapply(X, FUN, FUN.VALUE, ...)
  }), parent = environment(fn))
  d <- data.frame(x = 1:30)
  mapping <- ggplot2::aes(x, colour = paste0(ggplot2::after_stat(x), "-point"))
  expect_identical(fn(d, mapping, 3L, 40L), .fmt_point_sample(d, mapping, 3L, 40L))
})

test_that("facet symbol sampling reads ordinary source columns directly", {
  d <- data.frame(x = 1:40, panel = rep(c("left", "right"), each = 20L))
  facets <- ggplot2::vars(panel)
  want <- .fmt_point_sample(d, ggplot2::aes(x), 4L, 10L, facets = facets)
  evaluation <- rlang::eval_tidy
  local_mocked_bindings(eval_tidy = function(expr, data = NULL, ...) {
    if (identical(substitute(expr), quote(facet))) stop("evaluated a simple facet column")
    evaluation(expr, data = data, ...)
  }, .package = "rlang")
  expect_identical(.fmt_point_sample(d, ggplot2::aes(x), 4L, 10L, facets = facets), want)
  expect_equal(unname(table(want$panel)), structure(c(4L, 4L), dim = 2L, class = "table"))
})

test_that("repeated numeric point shapes reuse one conversion", {
  fn <- .shape_convert
  environment(fn) <- list2env(list("match" = function(x, table, ...) {
    if (is.numeric(x) && length(x) > 100L && !anyNA(x) && min(x) == max(x)) stop("unexpected match in .shape_convert")
    base::match(x, table, ...)
  }), parent = environment(fn))
  x <- stats::setNames(rep(16L, 300L), as.character(seq_len(300L)))
  expect_identical(fn(x), rep(21, 300L))
  x[] <- 3L
  expect_identical(fn(x), x)
  x[2L] <- NA_integer_
  expect_identical(fn(x), .shape_convert(x))
})

test_that("complete labelled sampling strata keep their raw values directly", {
  fn <- .fmt_point_sample
  environment(fn) <- list2env(list("is.na" = function(x) {
    if (inherits(x, "haven_labelled") && !is.object(vctrs::vec_data(x)) && !anyNA(vctrs::vec_data(x)) && !inherits(x, "haven_labelled_spss")) stop("unexpected is.na in .fmt_point_sample")
    base::is.na(x)
  }), parent = environment(fn))
  skip_if_not_installed("haven")
  d <- data.frame(x = 1:40, g = haven::labelled(rep(c(1, 2), 20L), c(one = 1, two = 2)))
  mapping <- ggplot2::aes(x, group = g)
  expect_identical(fn(d, mapping, 4L, 137L), .fmt_point_sample(d, mapping, 4L, 137L))
  d$g <- haven::labelled_spss(rep(c(1, 2, 3, NA), 10L), na_values = 3)
  expect_identical(fn(d, mapping, 4L, 137L), .fmt_point_sample(d, mapping, 4L, 137L))
})

test_that("distinct sorted point strata reuse row codes", {
  fn <- .fmt_point_sample
  environment(fn) <- list2env(list("unique" = function(x, ...) {
    if (is.numeric(x) && length(x) == 200L && isFALSE(is.unsorted(x, strictly = TRUE))) stop("unexpected unique in .fmt_point_sample")
    base::unique(x, ...)
  }), parent = environment(fn))
  d <- data.frame(x = 1:200, group = seq(4, 8, length.out = 200L))
  mapping <- ggplot2::aes(group = group)
  expect_identical(fn(d, mapping, 2L, 95L), .fmt_point_sample(d, mapping, 2L, 95L))
  d$group[4L] <- NA_real_
  expect_identical(fn(d, mapping, 2L, 95L), .fmt_point_sample(d, mapping, 2L, 95L))
})

test_that("mixed open point symbols without fill equivalents avoid conversion", {
  fn <- .shape_convert
  environment(fn) <- list2env(list(match = function(...) {
    stop("looked up shapes in an interval without convertible codes")
  }), parent = environment(fn))
  for (codes in list(c(3L, 4L, NA_integer_), c(7, 8, 10, 14, NA_real_))) {
    x <- setNames(rep(codes, 32L), seq_len(length(codes) * 32L))
    expect_identical(fn(x), x)
  }
  d <- data.frame(x = 1:120, y = sin(1:120), shape = rep(c(3L, 4L), 60L))
  p <- fmt_point(ggplot2::ggplot(d, ggplot2::aes(x, y, shape = I(shape))),
                 white_border = TRUE)
  expect_equal(as.numeric(ggplot2::layer_data(p, 1L)$shape), d$shape)
  expect_s3_class(ggplot2::ggplotGrob(p), "gtable")
})

test_that("ordered singleton sampling strata do not allocate a split of every row", {
  f <- .fmt_point_sample
  environment(f) <- list2env(list(split = function(...) {
    stop("allocated a split for already ordered singleton strata")
  }), parent = environment(f))
  id <- factor(paste0("id", 1:120), levels = paste0("id", 1:130))
  d <- data.frame(x = 1:120, id = id, row.names = paste0("r", 1:120))
  want <- d
  rownames(want) <- NULL
  expect_identical(f(d, ggplot2::aes(group = id), 2L, 130L), want)

  d <- d[120:1, ]
  out <- .fmt_point_sample(d, ggplot2::aes(group = id), 2L, 130L)
  expect_identical(out, want)
  p <- fmt_point(ggplot2::ggplot(d, ggplot2::aes(x, x, group = id)), sample_n = 2L)
  expect_identical(ggplot2::layer_data(p, 1L)$x, as.double(want$x))
})

test_that("a fixed point group takes precedence over colour but not facets", {
  d <- data.frame(x = 1:20, y = 1:20, colour = rep(c("A", "B"), 10),
                  panel = rep(c("Left", "Right"), each = 10))
  base <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = colour))
  one <- fmt_point(base, group = 1L, sample_n = 3L)$layers[[1L]]$data
  expect_equal(nrow(one), 3L)
  panels <- base + ggplot2::facet_wrap(~ panel)
  many <- fmt_point(panels, group = 1L, sample_n = 3L)$layers[[1L]]$data
  expect_equal(as.integer(table(many$panel)), c(3L, 3L))
  mapped <- fmt_point(panels, sample_n = 3L)$layers[[1L]]$data
  expect_equal(as.integer(table(mapped$panel)), c(6L, 6L))
})

test_that("unordered singleton strata avoid constructing a list of singleton rows", {
  d <- data.frame(x = c(8L, 2L, 6L, 1L, 4L, 7L, 3L, 5L))
  d$y <- sqrt(d$x)
  d$g <- factor(d$x, levels = c(4L, 2L, 6L, 8L, 3L, 1L, 7L, 5L, 9L))
  mapped <- ggplot2::aes(x, y, group = g)
  p <- ggplot2::ggplot(d, mapped)
  expected <- d[order(d$g), , drop = FALSE]
  rownames(expected) <- NULL
  expect_identical(fmt_point(p, sample_n = 1L)$layers[[1L]]$data, expected)
  fn <- .fmt_point_sample
  environment(fn) <- list2env(list(split = function(...) stop("split singleton groups")),
                              parent = environment(fn))
  expect_identical(fn(d, mapped, 1L, 42L), expected)
})

test_that("ambiguous fixed colour aliases are rejected regardless of borders", {
  p <- ggplot2::ggplot(data.frame(x = 1:4, y = 4:1), ggplot2::aes(x, y))
  for (border in c(FALSE, TRUE)) {
    expect_error(fmt_point(p, color = "red", colour = "blue", white_border = border),
                 "Supply only one")
    a <- fmt_point(p, color = "red", white_border = border)
    b <- fmt_point(p, colour = "red", white_border = border)
    expect_identical(ggplot2::layer_data(a), ggplot2::layer_data(b))
  }
})

test_that("Replicate sampled layers that lack a bare facet column", {
  facet <- rep("external", 4L)
  d <- data.frame(x = 1:4, y = 1:4, facet = rep(c("A", "B"), each = 2L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(ggplot2::vars(facet))
  supplied <- d[c("x", "y")]
  plot <- fmt_point(p, data = supplied, sample_n = 1L, seed = 7L)
  reference <- p + ggplot2::geom_point(data = supplied[2L, , drop = FALSE])
  sampled_data <- ggplot2::layer_data(plot, 2L)
  expect_identical(sampled_data$PANEL, ggplot2::layer_data(reference, 2L)$PANEL)
  expect_length(unique(sampled_data$x), 1L)
})

test_that("Mask missing plot columns inside sampling facet expressions", {
  facet <- rep("external", 4L)
  d <- data.frame(x = 1:4, y = 1:4, facet = rep(c("A", "B"), each = 2L))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_wrap(ggplot2::vars(paste0("group ", facet)))
  supplied <- function(data) data[c("x", "y")]
  plot <- fmt_point(p, data = supplied, sample_n = 1L, seed = 7L)
  sampled_data <- ggplot2::layer_data(plot, 2L)
  expect_length(unique(sampled_data$x), 1L)
  expect_identical(as.integer(sampled_data$PANEL), 1:2)
})

test_that("Use themed shape and colour inside bordered points", {
  skip_if_not(utils::packageVersion("ggplot2") >= "4.0.0")
  d <- data.frame(x = 1:4, y = 1:4)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = ggplot2::from_theme(ink),
             shape = ggplot2::from_theme(pointshape))) +
    ggplot2::theme(geom = ggplot2::element_geom(ink = "red", pointshape = 15))
  bordered <- ggplot2::layer_data(fmt_point(p, type = "point", white_border = TRUE))
  expect_identical(bordered$colour, rep("#FFFFFF", 4L))
  expect_identical(bordered$fill, rep("red", 4L))
  expect_equal(bordered$shape, rep(22, 4L))
  explicit <- ggplot2::layer_data(fmt_point(p, type = "point", white_border = TRUE, fill = "blue"))
  expect_identical(explicit$fill, rep("blue", 4L))
})

test_that("Avoid building the character point shape dictionary for numeric vectors", {
  f <- .shape_convert
  environment(f) <- list2env(list(c = function(...) {
    if ("square open" %in% names(as.list(substitute(list(...)))[-1L]))
      stop("built the character shape dictionary")
    base::c(...)
  }), parent = environment(f))
  x <- rep(c(17, 14, 19, 20, NA), 200L)
  expect_identical(f(x), rep(c(24, 14, 21, 21, NA), 200L))
  expect_identical(.shape_convert(c("square", "triangle down f")), c(22, 25))
})

test_that("Sample one complete point group without creating all row indices", {
  d <- data.frame(x = seq_len(5000L), g = factor("all"))
  mapping <- ggplot2::aes(x = x, group = g)
  f <- .fmt_point_sample
  environment(f) <- list2env(list(seq_len = function(length.out) {
    if (identical(substitute(length.out), quote(nrow(data))))
      stop("allocated all indices for a single sampled stratum")
    base::seq_len(length.out)
  }), parent = environment(f))
  expect_identical(f(d, mapping, 25L, 4001L), .fmt_point_sample(d, mapping, 25L, 4001L))
})

test_that("Restore a present NULL seed binding after point sampling", {
  exists_seed <- exists(".Random.seed", .GlobalEnv, inherits = FALSE)
  initial <- get0(".Random.seed", .GlobalEnv, inherits = FALSE)
  withr::defer({
    if (exists_seed) assign(".Random.seed", initial, .GlobalEnv)
    else if (exists(".Random.seed", .GlobalEnv, inherits = FALSE))
      rm(".Random.seed", envir = .GlobalEnv)
  })
  assign(".Random.seed", NULL, .GlobalEnv)
  d <- data.frame(x = seq_len(40L))
  sampled <- suppressWarnings(.fmt_point_sample(d, list(), 3L, 42L))
  expect_equal(nrow(sampled), 3L)
  expect_true(exists(".Random.seed", .GlobalEnv, inherits = FALSE))
  expect_null(get(".Random.seed", .GlobalEnv, inherits = FALSE))
})

test_that("Convert ordinary integer point shapes through their bounded code range", {
  x <- rep(c(0L, 1L, 14L, 25L, NA_integer_), 300L)
  fn <- .shape_convert
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (length(x) == 1500L && is.integer(x)) stop("hashed bounded integer point shapes")
    base::match(x, table, ...)
  }), parent = environment(fn))
  expect_identical(fn(x), rep(c(22, 21, 14, 25, NA), 300L))
  expect_identical(fn(x[1:5]), .shape_convert(x[1:5]))
})

test_that("Reuse sampling column names for each inspected aesthetic", {
  d <- data.frame(x = seq_len(40L), y = 41:80, g = rep(c("a", "b"), 20L))
  mapping <- ggplot2::aes(x, y, colour = g)
  f <- .fmt_point_sample
  environment(f) <- list2env(list(c = function(...) {
    if (identical(substitute(list(...)), quote(list(names(data), ".data", ".env"))))
      stop("rebuilt the input names for a point aesthetic")
    base::c(...)
  }), parent = environment(f))
  expect_identical(f(d, mapping, 3L, 81L), .fmt_point_sample(d, mapping, 3L, 81L))
})

test_that("Fixed sampling lengths are checked before initializing the RNG", {
  d <- data.frame(x = 1:8)
  f <- .fmt_point_sample
  environment(f) <- list2env(list(set.seed = function(...) stop("initialized random state before validation")),
                            parent = environment(f))
  expect_error(f(d, ggplot2::aes(), 3L, 1L, fixed = list(shape = 1:8)), "scalar fixed aesthetics")
  expect_identical(f(d, ggplot2::aes(), 8L, 1L, fixed = list(shape = 1:8)), d)
})

test_that("Sampling one occupied factor group keeps its seeded row selection", {
  d <- data.frame(x = seq_len(2500L), g = ordered("middle", levels = c("first", "middle", "last")))
  fn <- .fmt_point_sample
  expected <- fn(d, ggplot2::aes(group = g), 10L, 31L)
  environment(fn) <- list2env(list(split = function(...) stop("split a single occupied sampling group")),
                             parent = environment(fn))
  expect_identical(fn(d, ggplot2::aes(group = g), 10L, 31L), expected)
})

test_that("Constant point facet keys preserve the seeded sample", {
  d <- data.frame(x = seq_len(1800L), g = factor("a", levels = c("unused", "a")),
                  panel = factor(NA_character_, levels = "present"))
  fn <- function() .fmt_point_sample(d, ggplot2::aes(group = g), 12L, 29L,
                                    facets = ggplot2::vars(panel), facet_columns = "panel")
  expected <- fn()
  original <- vctrs::vec_group_loc
  local_mocked_bindings(vec_group_loc = function(x, ...) {
    if (identical(names(x), c("s1", "s2"))) stop("hashed uniform sampling strata")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(fn(), expected)
  expect_equal(nrow(expected), 12L)
})

test_that("Repeated literal shape aliases preserve filled conversions", {
  d <- setNames(rep.int("triangle down open", 1800L), rep("row", 1800L))
  f <- .shape_convert
  environment(f) <- list2env(list(charmatch = function(x, ...) {
    if (length(x) >= 1024L) stop("matched every copy of one literal shape")
    base::charmatch(x, ...)
  }), parent = environment(f))
  expect_identical(f(d), .shape_convert(d))
  expect_identical(f(d), rep.int(25, length(d)))
  d[] <- "unknown alias"
  expect_identical(f(d), d)
})

test_that("Repeated point aliases keep numeric codes and missing shapes", {
  values <- setNames(rep(c("triangle down op", "circle open", NA_character_, "plus"), 450L),
                     paste0("row", seq_len(1800L)))
  f <- .shape_convert
  environment(f) <- list2env(list(charmatch = function(x, ...) {
    if (length(x) > 1024L) stop("matched every repeated point alias")
    base::charmatch(x, ...)
  }), parent = environment(f))
  expect_identical(f(values), .shape_convert(values))
  expect_identical(f(values)[1:4], c(25, 21, NA_real_, 3))
  values[9L] <- "invalid literal"
  expect_identical(f(values), .shape_convert(values))
})

test_that("A single large filled double shape draws without a row membership test", {
  d <- data.frame(x = seq_len(1200L), y = 1)
  built <- ggplot2::ggplot_build(ggplot2::ggplot(d, ggplot2::aes(x, y)) +
    ggplot2::geom_point(shape = 21))
  v <- built$data[[1L]]
  v$shape <- rep.int(21, nrow(v))
  f <- .fmt_point_draw_panel
  environment(f) <- list2env(list("%in%" = function(x, table) {
    if (identical(substitute(x), quote(shapes)) && length(x) >= 1024L)
      stop("matched every copy of a filled shape")
    base::"%in%"(x, table)
  }), parent = environment(f))
  draw <- function(fn) fn(v, built$layout$panel_params[[1L]], built$layout$coord)
  expect_s3_class(draw(f), "points")
  expect_identical(draw(f)$pch, draw(.fmt_point_draw_panel)$pch)
})

test_that("Removing constant point strata preserves lexical sample order", {
  n <- 1440L
  d <- data.frame(x = seq_len(n), g = factor(rep(1:12, length.out = n), 1:12),
                  region = "all", year = 2026L)
  run <- function() .fmt_point_sample(d, ggplot2::aes(group = g), 3L, 42L,
    facets = ggplot2::vars(region, year), facet_columns = c("region", "year"))
  expected <- run()
  original <- vctrs::vec_group_loc
  local_mocked_bindings(vec_group_loc = function(x, ...) {
    if (identical(names(x), c("s1", "s2", "s3"))) stop("hashed constant point strata")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), expected)
})

test_that("Repeated point glyphs and digit shapes retain their visible shape", {
  inputs <- lapply(c("+", "A", "1"), function(v) stats::setNames(rep.int(v, 1400L),
                   paste0("point", 1:1400)))
  f <- .shape_convert
  environment(f) <- list2env(list(as.character = function(x, ...) {
    if (identical(substitute(x), quote(x)) && is.character(x) && length(x) == 1400L)
      stop("decoded every copy of a repeated point glyph")
    base::as.character(x, ...)
  }), parent = environment(f))
  expect_identical(lapply(inputs, f), lapply(inputs, .shape_convert))
})

test_that("Single varying point strata preserve lexical order and seeded rows", {
  d <- data.frame(id = seq_len(1800L), g = ordered(rep(letters[1:12], 150L)),
                  panel = factor("one"))
  run <- function() .fmt_point_sample(d, ggplot2::aes(group = g), 4L, 410L,
    facets = ggplot2::vars(panel), facet_columns = "panel")
  expected <- run()
  original <- vctrs::vec_group_loc
  local_mocked_bindings(vec_group_loc = function(x, ...) {
    if (is.data.frame(x) && ncol(x) == 1L && nrow(x) == nrow(d))
      stop("constructed a frame for one varying point stratum")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), expected)
  expect_identical(nrow(expected), 48L)
})

test_that("Descending unique point strata retain ascending singleton group order", {
  n <- 1420L
  d <- data.frame(g = seq.int(n, 1L) / 8, feature = paste0("f", seq_len(n)))
  f <- .fmt_point_sample
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(x)) && is.double(x) && length(x) == n)
      stop("collected distinct keys for descending point strata")
    base::unique(x, ...)
  }), parent = environment(f))
  draw <- function(fn) fn(d, ggplot2::aes(group = g), 1L, 23L)
  expect_identical(draw(f), draw(.fmt_point_sample))
  expect_identical(draw(f)$g, rev(d$g))
})

test_that("Dense convertible point symbols reuse the filled codes around missing values", {
  x <- rep(c(NA_integer_, 15:20), 180L)
  want <- .shape_convert(x)
  f <- .shape_convert
  environment(f) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(converted)) && length(x) > 1024L)
      stop("indexed fillable point shapes after converting all observed symbols")
    base::is.na(x)
  }), parent = environment(f))
  expect_identical(f(x), want)
  expect_identical(f(x)[1:7], c(NA_real_, 22, 21, 24, 23, 21, 21))
})

test_that("One long numeric point stratum keeps its sampled rows", {
  d <- data.frame(x = seq_len(1600L), y = rev(seq_len(1600L)), g = rep.int(.125, 1600L))
  f <- .fmt_point_sample
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (is.double(x) && length(x) == nrow(d)) stop("hashed a single constant point stratum")
    base::unique(x, ...)
  }), parent = environment(f))
  draw <- function(fn) fn(d, ggplot2::aes(x, y, group = g), 48L, 1029L)
  expect_identical(draw(f), draw(.fmt_point_sample))
  expect_identical(nrow(draw(f)), 48L)
})

test_that("Complete mixed point shape names need no missing row mask", {
  x <- rep(c("triangle", "square", "diamond open", "circle filled"), 420L)
  f <- .shape_convert
  environment(f) <- list2env(list(is.na = function(x) {
    if (is.character(x) && length(x) > 1024L && !anyNA(x)) stop("made a complete shape missing mask")
    base::is.na(x)
  }), parent = environment(f))
  expect_identical(f(x), .shape_convert(x))
  expect_identical(f(replace(x, 1L, NA_character_)), .shape_convert(replace(x, 1L, NA_character_)))
})

test_that("Repeated ordered point samples keep their seeded strata rows", {
  d <- data.frame(x = seq_len(1800L), y = 3, g = rep(seq(.125, by = .25, length.out = 90L), each = 20L))
  mapping <- ggplot2::aes(x, y, group = g)
  f <- .fmt_point_sample
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if ("vec_identify_runs" %in% getNamespaceExports("vctrs") &&
        identical(substitute(x), quote(x)) && identical(substitute(table), quote(values)))
      stop("rematched sorted repeated point groups")
    base::match(x, table, ...)
  }), parent = environment(f))
  want <- .fmt_point_sample(d, mapping, sample_n = 4, seed = 22)
  expect_identical(f(d, mapping, sample_n = 4, seed = 22), want)
})

test_that("Decreasing repeated point strata keep the same fixed-seed sample", {
  key <- rep(seq.int(47L, 1L) / 3, each = 30L)
  d <- data.frame(g = key, score = seq_along(key))
  f <- .fmt_point_sample
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(x)) && identical(x, key))
      stop("hashed repeated decreasing point keys")
    base::unique(x, ...)
  }), parent = environment(f))
  draw <- function(fn) fn(d, ggplot2::aes(group = g), 4L, 31L)
  expect_identical(draw(f), draw(.fmt_point_sample))
  expect_identical(draw(f)$g, rep(sort(unique(key)), each = 4L))
})

test_that("Repeated factor sampling keeps level order through consecutive strata", {
  g <- factor(rep(c("a", "b", "NA"), c(680L, 420L, 304L)),
              levels = c("unused", "a", "b", "NA", "later"))
  d <- data.frame(row = seq_along(g), g = g)
  fn <- .fmt_point_sample
  environment(fn) <- list2env(list(split = function(x, f, ...) {
    if (identical(substitute(x), quote(seq_len(nrow(data)))))
      stop("split ordered factor sampling indices")
    base::split(x, f, ...)
  }), parent = environment(fn))
  legacy <- .fmt_point_sample
  environment(legacy) <- list2env(list(getNamespaceExports = function(ns) {
    setdiff(base::getNamespaceExports(ns), "vec_run_sizes")
  }), parent = environment(legacy))
  for (idx in list(seq_len(nrow(d)), rev(seq_len(nrow(d))))) {
    input <- d[idx, , drop = FALSE]
    draw <- function(f) f(input, ggplot2::aes(group = g), 31L, 42L)
    expect_identical(draw(fn), draw(legacy))
  }
})

test_that("Consecutive point shape strings retain glyphs and missing symbols", {
  x <- rep(c("square", "triangle down open", NA_character_, "circle open", "square"),
           c(332L, 380L, 149L, 485L, 218L))
  fn <- .shape_convert
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(table), quote(keys)) && is.character(x) && length(x) >= 1024L)
      stop("rematched every repeated point shape name")
    base::match(x, table, ...)
  }), parent = environment(fn))
  expect_identical(fn(x), .shape_convert(x))
  expect_identical(fn(x)[c(1L, 333L, 713L, 861L, 862L)], c(22, 25, NA, NA, 21))
})

test_that("Sampling named strata reads exact tibble columns directly", {
  data <- tibble::tibble(x = seq_len(125L), y = x * 2, group = factor(rep(letters[1:5], 25L)))
  mapping <- ggplot2::aes(x, y, colour = group)
  run <- function() .fmt_point_sample(data, mapping, sample_n = 8L, seed = 234L)
  expect_equal(nrow(run()), 40L)
  want <- run()
  evaluate <- rlang::eval_tidy
  local_mocked_bindings(eval_tidy = function(expr, ...) {
    if (identical(rlang::get_expr(expr), quote(group))) stop("evaluated a literal tibble stratum in a data mask")
    evaluate(expr, ...)
  }, .package = "rlang")
  expect_identical(run(), want)
})

test_that("Packed aesthetic columns sample within their original groups", {
  d <- tibble::tibble(y = 1:12, packed = tibble::tibble(x = 2:13, gr = rep(c("A", "B"), each = 6L)))
  for (mapping in list(ggplot2::aes(x = packed$x, y = y, group = packed$gr),
                       ggplot2::aes(x = .data$packed[["x"]], y = y, group = .data$packed$gr))) {
    p <- ggplot2::ggplot(d, mapping) + ggplot2::geom_point()
    expected <- ggplot2::layer_data(p)
    sampled <- fmt_point(p, sample_n = 3L, seed = 10L)
    got <- ggplot2::layer_data(sampled, length(sampled$layers))
    expect_equal(nrow(got), 6L)
    expect_identical(sort(as.integer(table(got$group))), c(3L, 3L))
    expect_identical(got$x, expected$x[match(got$y, expected$y)])
  }
  external <- d$packed
  p <- ggplot2::ggplot(d, ggplot2::aes(x = .env$external$x, y = y)) + ggplot2::geom_point()
  expect_error(fmt_point(p, sample_n = 3L, seed = 10L), "external row vectors")
  list_data <- tibble::tibble(y = 1:12, nested = rep(list(tibble::tibble(x = 2:13)), 12L))
  nested <- ggplot2::ggplot(list_data, ggplot2::aes(x = nested[[1L]]$x, y = y)) + ggplot2::geom_point()
  expect_error(fmt_point(nested, sample_n = 3L, seed = 10L), "external row vectors")
})

test_that("Whole double shapes keep original missing values while using symbol indices", {
  x <- setNames(rep(c(0, 1, 14, 20, 21, NA_real_, NaN), 220L), paste0("p", seq_len(1540L)))
  f <- .shape_convert
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (length(x) > 1024L) stop("searched the dictionary for every whole double shape")
    base::match(x, table, ...)
  }), parent = environment(f))
  expect_identical(f(x), .shape_convert(x))
  expect_identical(is.nan(f(x)), is.nan(x))
})

test_that("Ordered point strata sample directly and preserve random state", {
  groups <- rep(seq_len(300L), times = rep(c(2L, 18L, 10L), 100L))
  d <- data.frame(i = seq_along(groups), y = seq_along(groups), g = factor(groups))
  mapping <- ggplot2::aes(i, y, group = g)
  f <- .fmt_point_sample
  environment(f) <- list2env(list(Map = function(f, ...) {
    if (identical(f, base::seq.int)) stop("materialized full row ranges for sorted sampling")
    base::Map(f, ...)
  }), parent = environment(f))
  set.seed(123L)
  seed <- .Random.seed
  for (frame in list(d, d[rev(seq_len(nrow(d))), , drop = FALSE])) {
    want <- .fmt_point_sample(frame, mapping, sample_n = 4L, seed = 41L)
    expect_identical(f(frame, mapping, sample_n = 4L, seed = 41L), want)
    expect_identical(.Random.seed, seed)
  }
})

test_that("Compact sampling tuples keep seeded lexical group order", {
  d <- expand.grid(a = factor(c("r", "q")), b = factor(c("p", "o")), row = seq_len(15))
  mapping <- ggplot2::aes(x = row, y = row, colour = a, fill = b)
  expected <- .fmt_point_sample(d, mapping, sample_n = 3L, seed = 17L)
  f <- .fmt_point_sample
  environment(f) <- list2env(list(paste = function(..., sep = " ") {
    if (identical(sep, ":")) stop("formatted single-digit sampling tuple keys")
    base::paste(..., sep = sep)
  }), parent = environment(f))
  expect_identical(f(d, mapping, sample_n = 3L, seed = 17L), expected)
})

test_that("Uniform character point strata preserve the sample without refactoring", {
  d <- data.frame(row = seq_len(2200L), group = "fixed")
  mapping <- ggplot2::aes(x = row, y = row, group = group)
  expected <- .fmt_point_sample(d, mapping, 7L, 36L)
  f <- .fmt_point_sample
  environment(f) <- list2env(list(as.factor = function(x) {
    if (is.character(x) && length(x) == nrow(d)) stop("factored each uniform point stratum row")
    base::as.factor(x)
  }), parent = environment(f))
  expect_identical(f(d, mapping, 7L, 36L), expected)
})

test_that("Sampling resolves mapped columns selected from native frame and list expressions", {
  d <- data.frame(x = 1:12, y = 12:1, g = rep(letters[1:3], each = 4L))
  compute <- function(mapping) .fmt_point_sample(d, mapping, 2L, 31L)
  expected <- compute(ggplot2::aes(x, y, colour = g))
  expect_identical(compute(ggplot2::aes(x, y, colour = data.frame(g = g)$g)), expected)
  expect_identical(compute(ggplot2::aes(x, y, colour = base::list(group = .data$g)[["group"]])),
                   expected)
  ext <- d$g
  expect_error(compute(ggplot2::aes(x, y, colour = data.frame(g = ext)$g)),
               "external row vectors")
})

test_that("Already filled plotting symbols skip construction of their conversion dictionary", {
  f <- .shape_convert
  ready <- TRUE
  environment(f) <- list2env(list(c = function(...) {
    if ("0" %in% names(list(...)) && ready) stop("built a symbol dictionary for native fillable shapes")
    base::c(...)
  }), parent = environment(f))
  x <- c(rep(21L, 1100L), NA_integer_, 24L)
  expect_identical(f(x), x)
  expect_identical(f(rep(4L, 300L)), rep(4L, 300L))
  ready <- FALSE
  expect_identical(f(c(0L, 1L, 2L)), c(22, 21, 24))
})

test_that("Compact point sampling ignores constant columns when ordering strata", {
  d <- data.frame(x = 1:1200, y = 1200:1, g = factor(rep(c("B", "A"), 600L),
                    levels = c("B", "A")), panel = "all")
  mapping <- ggplot2::aes(x, y, group = g)
  expected <- .fmt_point_sample(d, mapping, 3L, 19L)
  actual <- .fmt_point_sample(d, mapping, 3L, 19L,
                              facets = ggplot2::vars(panel), facet_columns = "panel")
  expect_identical(actual, expected)
  p <- ggplot2::ggplot(d, mapping) + ggplot2::facet_wrap(ggplot2::vars(panel))
  expect_no_error(fmt_point(p, sample_n = 3L, seed = 19L))
})

test_that("Consecutive time strata convert only their distinct run values", {
  n <- 3200L
  time <- as.POSIXct("2025-01-10 12:00", tz = "America/New_York") +
    rep(c(2, 0, 1, NA_real_), each = n / 4L)
  d <- data.frame(row = seq_along(time), time = time)
  f <- .fmt_point_sample
  environment(f) <- list2env(list(as.factor = function(x) {
    if (inherits(x, "POSIXct") && length(x) == n) stop("factored every repeated sampling timestamp")
    base::as.factor(x)
  }), parent = environment(f))
  rng <- if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) .Random.seed
  mapping <- ggplot2::aes(group = time)
  expect_identical(f(d, mapping, 4L, 19L), .fmt_point_sample(d, mapping, 4L, 19L))
  if (!is.null(rng)) expect_identical(.Random.seed, rng)
})

test_that("Literal point sampling pronouns preserve seeded groups without a data mask", {
  d <- data.frame(x = 1:100, y = rep(1:20, 5L), g = factor(rep(c("a", "b"), 50L)))
  mappings <- list(ggplot2::aes(x, y, group = .data$g),
                   ggplot2::aes(x, y, colour = .data[["g"]]))
  want <- lapply(mappings, function(mapping) .fmt_point_sample(d, mapping, 7L, 42L))
  fn <- rlang::eval_tidy
  local_mocked_bindings(eval_tidy = function(expr, ...) {
    if (any(vapply(list(quote(.data$g), quote(.data[["g"]])), identical, logical(1L),
                   y = rlang::get_expr(expr)))) stop("constructed a mask for literal point strata")
    fn(expr, ...)
  }, .package = "rlang")
  expect_identical(lapply(mappings, function(mapping) .fmt_point_sample(d, mapping, 7L, 42L)),
                   want)
})

test_that("Compact point strata preserve the seed when sampled from packed integer groups", {
  d <- data.frame(x = 1:2000, y = 2000:1,
                  g = factor(rep(c("A", "B", "C", "D"), 500L)),
                  f = factor(rep(c("east", "west"), each = 1000L)))
  mapping <- ggplot2::aes(x, y, colour = g)
  run <- function() .fmt_point_sample(d, mapping, 4L, 22L, facets = ggplot2::vars(f))
  ref <- run()
  f <- vctrs::vec_group_loc
  local_mocked_bindings(vec_group_loc = function(x, ...) {
    if (is.data.frame(x) && identical(names(x), c("s1", "s2")))
      stop("grouped every compact point stratum as a data frame")
    f(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), ref)
  expect_equal(nrow(ref), 32L)
})

test_that("Native logical point strata preserve seeded FALSE TRUE and missing groups", {
  f <- .fmt_point_sample
  environment(f) <- list2env(list(as.factor = function(x) {
    if (is.logical(x)) stop("converted every logical point stratum through as.factor")
    base::as.factor(x)
  }), parent = environment(f))
  for (keys in list(c(FALSE, TRUE, NA), c(NA, TRUE), NA, c(TRUE, FALSE))) {
    d <- data.frame(x = seq_len(1400L), g = rep_len(keys, 1400L))
    expect_identical(f(d, ggplot2::aes(colour = g), 5L, 3L),
                     .fmt_point_sample(d, ggplot2::aes(colour = g), 5L, 3L))
  }
})

test_that("Shape conversion checks a compact numeric maximum only once", {
  f <- .shape_convert
  x <- rep(c(16L, 17L, 18L, 19L, 20L), 270L)
  scans <- 0L
  environment(f) <- list2env(list(max = function(..., na.rm = FALSE) {
    args <- list(...)
    if (length(args) == 1L && length(args[[1L]]) == length(x)) {
      scans <<- scans + 1L
      if (scans > 1L) stop("rescanned the full shape mapping maximum")
    }
    base::max(..., na.rm = na.rm)
  }), parent = environment(f))
  expect_identical(f(x), .shape_convert(x))
  expect_identical(scans, 1L)
  for (other in list(replace(x, 4L, NA_integer_), c(NA, 0.1, 15:25), rep(c(2, 3, 14), 490L))) {
    scans <- 0L
    expect_identical(f(other), .shape_convert(other))
  }
})

test_that("The same facet and point group reuse one native stratum encoding", {
  g <- factor(rep(c("small", "medium", "big", NA), 320L))
  d <- vctrs::new_data_frame(list(x = seq_along(g), g = g))
  f <- .fmt_point_sample
  casts <- 0L
  environment(f) <- list2env(list(as.integer = function(x, ...) {
    if (rlang::is_reference(x, g)) {
      casts <<- casts + 1L
      if (casts > 1L) stop("encoded the shared sampling group and facet twice")
    }
    base::as.integer(x, ...)
  }), parent = environment(f))
  run <- function(fn) fn(d, ggplot2::aes(colour = g), 8L, 12L, facets = ggplot2::vars(g))
  expect_identical(run(f), run(.fmt_point_sample))
  expect_identical(casts, 1L)
})

test_that("Integer jitter dodge groups use native factor encoding", {
  n <- 1300L
  d <- data.frame(x = rep(1:2, length.out = n), y = seq_len(n),
                  group = rep(c(9L, 2L), length.out = n), PANEL = 1L)
  self <- ggplot2::position_jitterdodge(seed = 1L)
  native <- .fmt_point_jitterdodge_setup
  position <- ggplot2::ggproto(NULL, self)
  expected <- native(position, d)
  fn <- .fmt_point_jitterdodge_setup
  environment(fn) <- list2env(list(factor = function(x, ...) {
    if (identical(x, d$group)) stop("used base factor on large jitter dodge groups")
    base::factor(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(position, d), expected)
})

test_that("Complete double filled-shape conversions need no update mask", {
  x <- rep(c(15, 16, 17, 18, 19, 20), 220L)
  fn <- .shape_convert
  environment(fn) <- list2env(list(is.na = function(v) {
    if (identical(substitute(v), quote(converted)) && length(v) == length(x))
      stop("masked completely converted double point shapes")
    base::is.na(v)
  }), parent = environment(fn))
  expect_identical(fn(x), rep(c(22, 21, 24, 23, 21, 21), 220L))
  x[[17L]] <- NaN
  expect_true(is.nan(.shape_convert(x)[[17L]]))
})

test_that("Jitter dodge detection stops at the first discrete aesthetic", {
  d <- data.frame(fill = factor(c("left", "right")), colour = c(1, 2))
  fn <- .fmt_point_position_setup
  environment(fn) <- list2env(list(is.factor = function(x) {
    if (identical(x, d$colour)) stop("inspected further aesthetics after selecting dodge")
    base::is.factor(x)
  }), parent = environment(fn))
  choose <- list(explicit_group = FALSE,
                 dodge = list(setup_params = function(...) "dodge"),
                 plain = list(setup_params = function(...) "plain"))
  expect_identical(fn(choose, d)$args, "dodge")
  expect_identical(fn(choose, data.frame(size = 1:2))$args, "plain")
})

test_that("Varying point strata skip an independent missing code scan", {
  n <- 1300L
  d <- data.frame(group = factor(rep(c("a", "b"), n / 2L)), value = seq_len(n))
  d[["group"]][17L] <- NA
  mapping <- ggplot2::aes(group = group)
  expected <- .fmt_point_sample(d, mapping, 9L, 26L)
  f <- .fmt_point_sample
  environment(f) <- list2env(list(anyNA = function(x, ...) {
    if (identical(substitute(x), quote(codes)) && length(x) == n)
      stop("checked missing codes before testing for a constant stratum")
    base::anyNA(x, ...)
  }), parent = environment(f))
  expect_identical(f(d, mapping, 9L, 26L), expected)
  expect_identical(nrow(expected), 19L)
})

test_that("A constant native calendar stratum keeps its seeded sample without runs", {
  n <- 1600L
  d <- data.frame(when = rep(as.Date("2025-03-01"), n), value = seq_len(n))
  mapping <- ggplot2::aes(group = when)
  wanted <- .fmt_point_sample(d, mapping, 12L, 29L)
  native <- vctrs::vec_run_sizes
  local_mocked_bindings(vec_run_sizes = function(x, ...) {
    from_stratum <- any(vapply(sys.calls(), function(cl) identical(cl[[1L]], quote(encode_stratum)), logical(1L)))
    if (from_stratum && length(x) == n) stop("encoded all rows of a constant calendar stratum")
    native(x, ...)
  }, .package = "vctrs")
  expect_identical(.fmt_point_sample(d, mapping, 12L, 29L), wanted)
  expect_identical(nrow(wanted), 12L)
})

test_that("Interleaved named point shapes skip counting full runs", {

  x <- rep(c("square", "triangle", "circle"), 1450L)
  f <- .shape_convert
  environment(f) <- list2env(list(getExportedValue = function(ns, name) {
    if (identical(ns, "vctrs") && identical(name, "vec_run_sizes"))
      stop("counted all runs of interleaved point shapes")
    base::getExportedValue(ns, name)
  }), parent = environment(f))
  expect_identical(f(x), .shape_convert(x))
  expect_identical(head(f(x), 3L), c(22, 24, 21))

})

test_that("Decreasing numeric point strata share order check inputs", {

  n <- 2400L
  d <- data.frame(g = rep(seq.int(24, 1), each = n / 24L), value = seq_len(n))
  f <- .fmt_point_sample
  environment(f) <- list2env(list(is.unsorted = function(x, ...) {
    if (identical(substitute(x), quote(-x)) && length(x) == n)
      stop("negated the whole sampling stratum during an order check")
    base::is.unsorted(x, ...)
  }), parent = environment(f))
  draw <- function(fn) fn(d, ggplot2::aes(group = g), 7L, 297L)
  expect_identical(draw(f), draw(.fmt_point_sample))
  expect_identical(nrow(draw(f)), 168L)

})

test_that("Packed sampling handles multiple strata with more groups than fields", {

  n <- 1500L
  d <- data.frame(group = rep(1:5, each = 300L), facet = rep(c("early", "middle", "late"), length.out = n),
                  id = seq_len(n))
  actual <- .fmt_point_sample(d, ggplot2::aes(group = group), 7L, 932L, facets = ggplot2::vars(facet))
  by <- split(d$id, paste(d$group, as.integer(factor(d$facet)), sep = ":"))
  expected <- withr::with_seed(932L, unlist(lapply(by, sample, size = 7L), use.names = FALSE))
  expect_identical(actual$id, expected)

})

test_that("Shared calendar point and facet strata normalize once", {

  n <- 1500L
  days <- as.Date("2025-10-15") + rep(0:2, each = n / 3L)
  d <- data.frame(when = days, facet = days, value = seq_len(n))
  calls <- 0L
  f <- .fmt_point_sample
  environment(f) <- list2env(list(.butterfly_category_labels = function(values, ...) {
    if (inherits(values, "Date") && length(values) == n) calls <<- calls + 1L
    .butterfly_category_labels(values, ...)
  }), parent = environment(f))
  draw <- function(fn) fn(d, ggplot2::aes(group = when), 9L, 27L, facets = ggplot2::vars(facet))
  expect_identical(draw(f), draw(.fmt_point_sample))
  expect_identical(calls, 1L)

})

test_that("Different native shape endpoints skip a constant foreground check", {
  d <- data.frame(x = seq_len(1300L), y = seq_len(1300L), shape = rep(c(21, 22), 650L),
    colour = "black", fill = "red", size = 1, alpha = 1, stroke = .5)
  f <- .fmt_point_draw_panel
  environment(f) <- list2env(list(min = function(x, ...) {
    if (identical(substitute(x), quote(shapes))) stop("performed redundant work")
    base::min(x, ...)
  }), parent = environment(f))
  p <- ggplot2::ggplot_build(ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_point())
  run <- function(fn) fn(d, p$layout$panel_params[[1L]], p$layout$coord)
  expect_identical(run(f)$pch, run(.fmt_point_draw_panel)$pch)
})

test_that("Distinct numeric point strata build factor codes without recoding them", {
  d <- data.frame(group = seq(200.5, 1600.5, by = 1), id = seq_len(1401L))
  f <- .fmt_point_sample
  environment(f) <- list2env(list("as.factor" = function(x, ...) {
    if (identical(substitute(x), quote(x)) && is.integer(x) && length(x) == nrow(d)) stop("performed redundant work")
    base::"as.factor"(x, ...)
  }), parent = environment(f))
  map <- ggplot2::aes(group = group)
  expect_identical(f(d, map, 2L, 31L), .fmt_point_sample(d, map, 2L, 31L))
  expect_identical(f(d[nrow(d):1L, ], map, 2L, 31L),
                   .fmt_point_sample(d[nrow(d):1L, ], map, 2L, 31L))
})

test_that("Unchanged negative point glyphs retain their original storage", {
  x <- setNames(rep(c(-42L, -45L, NA_integer_, -64L), 350L), rep("glyph", 1400L))
  f <- .shape_convert
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (is.integer(x) && identical(substitute(x), quote(x)) && length(x) == 1400L && max(x, na.rm = TRUE) < 0)
      stop("performed redundant work")
    base::match(x, table, ...)
  }), parent = environment(f))
  expect_identical(f(x), x)
  expect_identical(f(c(20L, x[-1L])), .shape_convert(c(20L, x[-1L])))
})

test_that("A single observed sparse factor code needs no sampling dictionary", {
  lev <- c(sprintf("level-%05d", seq_len(1500L)), NA_character_)
  x <- structure(rep.int(1501L, 1200L), levels = lev, class = "factor")
  d <- data.frame(group = x, id = seq_along(x))
  f <- .fmt_point_sample
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(tally$row_codes)) && !anyNA(x)) stop("performed redundant work")
    base::match(x, table, ...)
  }), parent = environment(f))
  sample <- function(fn, d) fn(d, ggplot2::aes(group = group), 5L, 3L)
  expect_identical(sample(f, d), sample(.fmt_point_sample, d))
  is.na(d$group)[3:5] <- TRUE
  expect_identical(sample(f, d), sample(.fmt_point_sample, d))
})
