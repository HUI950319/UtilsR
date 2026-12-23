raster_find_grobs <- function(g, cls) {
  kids <- if (inherits(g, "gtable")) g$grobs else if (inherits(g, "gTree")) g$children
  c(if (inherits(g, cls)) list(g),
    unlist(lapply(kids, raster_find_grobs, cls = cls), recursive = FALSE))
}

test_that("layer raster devices require scalar selectors only for active targets", {
  skip_if_not_installed("ggrastr")
  p <- ggplot2::ggplot(data.frame(x = 1:3), ggplot2::aes(x, x))
  for (bad in list(matrix("ragg"), NA_character_, character(), list("ragg")))
    expect_error(fmt_raster(p + ggplot2::geom_point(), dev = bad), "dev")
  lines <- p + ggplot2::geom_line()
  expect_identical(fmt_raster(lines, dev = stop("inactive")), lines)
  expect_s3_class(fmt_raster(p + ggplot2::geom_point(), dev = "ragg"), "ggplot")
})

test_that("image renders the whole plot, text included, into one raster", {
  skip_if_not_installed("ragg")
  grDevices::pdf(NULL, width = 10, height = 6)
  on.exit(grDevices::dev.off(), add = TRUE)
  device <- grDevices::dev.cur()
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 1:3), ggplot2::aes(x, y)) +
    ggplot2::geom_point() + ggplot2::labs(title = "Title")

  result <- fmt_raster(p, method = "image", dpi = 50, width = 2, height = 1.5)
  expect_true(inherits(result, "patchwork"))
  expect_identical(attr(result, "size"),
                   list(width = 2, height = 1.5, units = "in"))
  full <- attr(result, "grobs")$full
  rasters <- raster_find_grobs(full, "rastergrob")
  expect_length(rasters, 1L)
  expect_equal(dim(rasters[[1]]$raster), c(75L, 100L))
  expect_length(raster_find_grobs(full, "text"), 0L)
  expect_identical(grDevices::dev.cur(), device)

  # Without a size the open device's size is used, in `units`.
  auto <- fmt_raster(p, method = "image", dpi = 10, units = "cm")
  expect_equal(attr(auto, "size"),
               list(width = 25.4, height = 15.24, units = "cm"))

  named <- fmt_raster(list(a = p, b = p), method = "image", dpi = 10,
                      width = 1, height = 1)
  expect_named(named, c("a", "b"))
  expect_error(fmt_raster(p, method = "image", width = c(1, 2), height = 1),
               "width")
})

test_that("image draws recorded plots and other printable objects", {
  skip_if_not_installed("ragg")
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  grDevices::dev.control(displaylist = "enable")
  graphics::plot(1:3)
  recorded <- grDevices::recordPlot()
  # A classed list drawn by its own print method, as a forestplot is.
  rlang::local_bindings(print.fmt_raster_test_plot = function(x, ...) {
    grid::grid.newpage()
    grid::grid.rect(gp = grid::gpar(fill = "red", col = NA))
    invisible(x)
  }, .env = globalenv())
  drawn <- structure(list(1), class = "fmt_raster_test_plot")

  # Large enough for the base plot's default margins.
  result <- fmt_raster(list(recorded = recorded, drawn = drawn),
                       method = "image", dpi = 10, width = 4, height = 4)
  expect_named(result, c("recorded", "drawn"))
  pixels <- lapply(result, function(r) {
    raster_find_grobs(attr(r, "grobs")$full, "rastergrob")[[1]]$raster
  })
  expect_true(any(bitwAnd(bitwShiftR(pixels$recorded, 24), 255L) > 0))
  centre <- pixels$drawn[20, 20]
  expect_equal(c(bitwAnd(centre, 255L), bitwAnd(bitwShiftR(centre, 8), 255L)),
               c(255, 0))
  expect_error(fmt_raster(list(drawn, NULL), method = "image"), "All elements")
})

test_that("ragg preserves every panel and the labels of nested patchworks", {
  skip_if_not_installed("ragg")
  skip_if_not_installed("png")
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 1:3), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  plots <- list(p | (p + ggplot2::labs(title = "Second")),
                (p | (p + ggplot2::labs(title = "Second"))) /
                  (p + ggplot2::labs(title = "Third")))
  for (i in seq_along(plots)) {
    result <- fmt_raster(plots[[i]], method = "ragg", dpi = 72)
    gt <- patchwork::patchworkGrob(result)
    expect_length(raster_find_grobs(gt, "rastergrob"), i + 1L)
    labels <- unlist(lapply(raster_find_grobs(gt, "text"), function(g) g$label))
    expect_true("Second" %in% labels)
    if (i == 2) expect_true("Third" %in% labels)
  }
})

test_that("ragg native capture retains transparent and translucent pixels", {
  skip_if_not_installed("ragg")
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  p <- ggplot2::ggplot() +
    ggplot2::annotate("rect", xmin = 0.25, xmax = 0.75, ymin = 0.25, ymax = 0.75,
                       fill = "red", colour = NA, alpha = 0.5) +
    ggplot2::scale_x_continuous(limits = c(0, 1), expand = c(0, 0)) +
    ggplot2::scale_y_continuous(limits = c(0, 1), expand = c(0, 0)) +
    ggplot2::theme_void()
  result <- fmt_raster(p, method = "ragg", dpi = 72, width = 1, height = 1)
  raster <- raster_find_grobs(attr(result, "grobs")$full, "rastergrob")[[1]]$raster
  expect_s3_class(raster, "nativeRaster")
  expect_equal(dim(raster), c(72L, 72L))
  pixels <- raster[cbind(c(1, 36), c(1, 36))]
  colours <- vapply(c(0, 8, 16, 24), function(shift) {
    bitwAnd(bitwShiftR(pixels, shift), 255L)
  }, integer(2))
  expect_equal(unname(colours[1, 4]), 0)
  expect_equal(unname(colours[2, ]), c(255, 0, 0, 128))
})

test_that("ragg detects custom text and rasterizes viewport geometry", {
  skip_if_not_installed("ragg")
  skip_if_not_installed("png")
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  base <- ggplot2::ggplot(data.frame(x = 0.5, y = 0.5), ggplot2::aes(x, y)) +
    ggplot2::theme_void()
  custom_text <- ggplot2::ggproto("GeomCustomText", ggplot2::Geom,
    required_aes = c("x", "y"),
    draw_panel = function(data, panel_params, coord) {
      grid::textGrob("custom text", name = "custom_content")
    }
  )
  text_plot <- base + ggplot2::layer(geom = custom_text, stat = "identity",
                                     position = "identity")
  text_result <- fmt_raster(text_plot, method = "ragg", dpi = 72,
                            width = 1, height = 1)
  expect_length(raster_find_grobs(attr(text_result, "grobs")$full, "text"), 1L)

  geometry <- base + ggplot2::annotation_custom(
    grid::rectGrob(name = "custom_geometry", gp = grid::gpar(fill = "red")))
  geom_result <- fmt_raster(geometry, method = "ragg", dpi = 72,
                            width = 1, height = 1)
  gt <- attr(geom_result, "grobs")$full
  panel <- gt$grobs[[which(gt$layout$name == "panel")]]
  expect_length(raster_find_grobs(panel, "rastergrob"), 1L)
  expect_length(raster_find_grobs(panel, "rect"), 0L)

  mixed <- ggplot2::ggproto("GeomMixedContent", custom_text,
    draw_panel = function(data, panel_params, coord) {
      grid::gTree(name = "custom_mixed", children = grid::gList(
        grid::rectGrob(), grid::textGrob("mixed content", name = "custom_content")))
    }
  )
  mixed_plot <- base + ggplot2::layer(geom = mixed, stat = "identity",
                                      position = "identity")
  mixed_result <- fmt_raster(mixed_plot, method = "ragg", dpi = 72,
                             width = 1, height = 1)
  expect_length(raster_find_grobs(attr(mixed_result, "grobs")$full, "text"), 1L)
})

test_that("ragg rejects conflicting dimensions in shared facet columns", {
  skip_if_not_installed("ragg")
  skip_if_not_installed("png")
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) +
    ggplot2::geom_point() + ggplot2::facet_grid(vs ~ am)
  expect_error(fmt_raster(p, method = "ragg", dpi = 72,
                          width = c(1, 2, 3, 4), height = 1), "width.*sharing")
  expect_error(fmt_raster(p, method = "ragg", dpi = 72,
                          width = 1, height = c(1, 2, 3, 4)), "height.*sharing")
  expect_error(fmt_raster(p, method = "ragg", dpi = 72,
                          width = c(1, 2)), "width.*must be 1 or 4")
  result <- fmt_raster(p, method = "ragg", dpi = 72,
                       width = c(1, 1, 2, 2), height = 1)
  gt <- attr(result, "grobs")$full
  indices <- grep("^panel-", gt$layout$name)
  expected <- c(1, 1, 2, 2)
  for (i in seq_along(indices)) {
    panel <- gt$grobs[[indices[i]]]
    raster <- raster_find_grobs(panel, "rastergrob")[[1]]$raster
    expect_equal(ncol(raster) / 72, expected[i])
    columns <- gt$layout$l[indices[i]]:gt$layout$r[indices[i]]
    expect_equal(grid::convertWidth(sum(gt$widths[columns]), "in", TRUE), expected[i])
  }
})

test_that("automatic nested ragg outputs retain a complete physical size", {
  skip_if_not_installed("ragg")
  skip_if_not_installed("png")
  grDevices::pdf(NULL, width = 8, height = 6)
  on.exit(grDevices::dev.off(), add = TRUE)
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 1:3), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  nested <- (p | p) / (p | p)
  result <- fmt_raster(nested, method = "ragg", dpi = 72)
  expect_equal(attr(result, "size")$width, 8)
  expect_equal(attr(result, "size")$height, 6)
  expect_error(fmt_raster((p | p) / p, method = "ragg", dpi = 72,
                          width = 1, height = 1), "incompatible.*nested")
})

test_that("automatic ragg panel sizes use the device and respect units", {
  skip_if_not_installed("ragg")
  skip_if_not_installed("png")
  grDevices::pdf(NULL, width = 10, height = 6)
  on.exit(grDevices::dev.off(), add = TRUE)
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 1:3), ggplot2::aes(x, y)) +
    ggplot2::geom_point() + ggplot2::theme_void()
  factors <- c("in" = 1, "cm" = 2.54, "mm" = 25.4)
  for (unit in names(factors)) {
    result <- fmt_raster(p, method = "ragg", dpi = 72, units = unit)
    expect_equal(attr(result, "size")$width / factors[[unit]], 10)
    expect_equal(attr(result, "size")$height / factors[[unit]], 6)
  }
  data <- data.frame(x = c(1, 2, 1, 10), y = 1, group = c("a", "a", "b", "b"))
  facets <- ggplot2::ggplot(data, ggplot2::aes(x, y)) + ggplot2::geom_point() +
    ggplot2::facet_grid(~group, scales = "free_x", space = "free_x")
  gt <- ggplot2::ggplotGrob(facets)
  indices <- grep("^panel", gt$layout$name)
  widths <- UtilsR:::.resolve_panel_size(gt, indices, "width", NULL, "in")
  expect_equal(widths[2] / widths[1], 9)
  fixed <- fmt_raster(p + ggplot2::coord_fixed(ratio = 2), method = "ragg", dpi = 72)
  expect_equal(attr(fixed, "size")$height / attr(fixed, "size")$width, 2)
})

test_that("ragg preserves named plot lists and checks all elements first", {
  skip_if_not_installed("ragg")
  skip_if_not_installed("png")
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 1:3), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  result <- fmt_raster(list(first = p, second = p | p), method = "ragg",
                       dpi = 72, width = 1, height = 1)
  expect_named(result, c("first", "second"))
  expect_true(all(vapply(result, inherits, logical(1), "patchwork")))
  expect_length(raster_find_grobs(patchwork::patchworkGrob(result[[2]]), "rastergrob"), 2L)
  expect_equal(fmt_raster(list(), method = "ragg"), list())
  devices <- grDevices::dev.list()
  expect_error(fmt_raster(list(p, NULL), method = "ragg"), "All elements")
  expect_identical(grDevices::dev.list(), devices)
})

test_that("ggrastr rasterizes point and tile layers only", {
  skip_if_not_installed("ggrastr")
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  data <- data.frame(x = c(0, 1, 1, 0), y = c(0, 0, 1, 1))
  # Lines, bars and polygons are few objects: as images they only grow a PDF.
  geoms <- list(point = ggplot2::geom_point(), jitter = ggplot2::geom_jitter(),
                tile = ggplot2::geom_tile(), col = ggplot2::geom_col(),
                polygon = ggplot2::geom_polygon(), line = ggplot2::geom_line())
  expected <- c(point = 1L, jitter = 1L, tile = 1L, col = 0L, polygon = 0L,
                line = 0L)
  for (name in names(geoms)) {
    p <- ggplot2::ggplot(data, ggplot2::aes(x, y)) + geoms[[name]] +
      ggplot2::geom_text(label = "text") + ggplot2::geom_label(label = "label")
    result <- fmt_raster(p, dpi = 72)
    expect_length(raster_find_grobs(ggplot2::ggplotGrob(result), "rasteriser"),
                  expected[[name]])
  }
  # Nothing to rasterize: no warning about clipping.
  unclipped <- ggplot2::ggplot(data, ggplot2::aes(x, y)) + ggplot2::geom_line() +
    ggplot2::coord_cartesian(clip = "off")
  expect_no_warning(fmt_raster(unclipped, dpi = 72))
})

test_that("ggrastr visits all leaves without changing nested layouts", {
  skip_if_not_installed("ggrastr")
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 1:3), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  original <- ((p | p) / p) | p
  result <- fmt_raster(original, dpi = 72)
  expect_length(raster_find_grobs(patchwork::patchworkGrob(result), "rasteriser"), 4L)
  expect_equal(result$patches$layout, original$patches$layout)
  expect_equal(result[[1]]$patches$layout, original[[1]]$patches$layout)
})

test_that("unclipped panels retain geometry outside the panel", {
  skip_if_not_installed("ragg")
  skip_if_not_installed("ggrastr")
  skip_if_not_installed("png")
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  files <- replicate(3, tempfile(fileext = ".png"))
  on.exit(unlink(files), add = TRUE)
  p <- ggplot2::ggplot(data.frame(x = 1.08, y = 0.5), ggplot2::aes(x, y)) +
    ggplot2::geom_point(size = 14, colour = "red") +
    ggplot2::coord_cartesian(xlim = c(0, 1), ylim = c(0, 1),
                             expand = FALSE, clip = "off") +
    ggplot2::theme_void() +
    ggplot2::theme(plot.margin = ggplot2::margin(0, 50, 0, 50))
  expect_warning(a <- fmt_raster(p, method = "ggrastr", dpi = 100), "clipping.*vectors")
  expect_warning(b <- fmt_raster(p, method = "ragg", dpi = 100,
                                 width = 2, height = 2), "clipping.*vectors")
  plots <- list(p, a, b)
  for (i in seq_along(plots)) {
    ragg::agg_png(files[i], width = 4, height = 3, units = "in", res = 100)
    print(plots[[i]])
    grDevices::dev.off()
  }
  red_pixels <- vapply(files, function(file) {
    image <- png::readPNG(file)
    sum(image[, , 1] > 0.7 & image[, , 2] < 0.4 & image[, , 3] < 0.4)
  }, numeric(1), USE.NAMES = FALSE)
  expect_gt(red_pixels[1], 1000)
  expect_equal(red_pixels[2], red_pixels[1])
  expect_gt(red_pixels[3], red_pixels[1] * 0.9)
})

test_that("ragg restores graphics devices after success and draw errors", {
  skip_if_not_installed("ragg")
  skip_if_not_installed("png")
  initial <- grDevices::dev.list()
  on.exit({
    for (id in setdiff(grDevices::dev.list(), initial)) grDevices::dev.off(id)
  }, add = TRUE)
  grDevices::pdf(NULL)
  grDevices::pdf(NULL)
  current <- grDevices::dev.cur()
  devices <- grDevices::dev.list()
  p <- ggplot2::ggplot(data.frame(x = 1, y = 1), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  fmt_raster(p, method = "ragg", dpi = 72, width = 1, height = 1)
  expect_identical(grDevices::dev.cur(), current)
  expect_identical(grDevices::dev.list(), devices)

  grDevices::dev.set(current)
  bad_geom <- ggplot2::ggproto("GeomBadColour", ggplot2::Geom,
    required_aes = c("x", "y"),
    draw_panel = function(data, panel_params, coord) {
      grid::rectGrob(name = "bad_geometry", gp = grid::gpar(fill = "invalid-colour"))
    }
  )
  bad <- ggplot2::ggplot(data.frame(x = 1, y = 1), ggplot2::aes(x, y)) +
    ggplot2::layer(geom = bad_geom, stat = "identity", position = "identity")
  expect_error(fmt_raster(bad, method = "ragg", dpi = 72, width = 1, height = 1),
               "invalid color")
  expect_identical(grDevices::dev.cur(), current)
  expect_identical(grDevices::dev.list(), devices)
})

test_that("raster dimensions reject class-encoded storage before selecting a device", {
  encoded <- structure(300, class = "integer64")
  expect_error(fmt_raster(stop("plot evaluated"), dpi = encoded), "dpi")
  for (method in c("ragg", "image")) {
    for (arg in c("width", "height")) {
      args <- list(plot = quote(stop("plot evaluated")), method = method)
      args[arg] <- list(encoded)
      expect_error(do.call(fmt_raster, args), arg)
    }
  }
})

test_that("raster background colours are diagnosed before device and plot work", {
  for (method in c("ragg", "image")) {
    for (bad in list("invalid-background", c("red", "blue"), matrix("white"))) {
      expect_error(fmt_raster(stop("plot evaluated"), method = method, bg = bad), "bg")
    }
  }
})

test_that("invalid resolutions and panel dimensions fail before the backend", {
  local_mocked_bindings(
    .fmt_raster_ragg = function(...) stop("backend was called"),
    .fmt_raster_ggrastr = function(...) stop("backend was called"),
    .package = "UtilsR"
  )
  for (method in c("ragg", "ggrastr")) {
    for (value in list(0, -1, NA_real_, Inf, numeric(), c(72, 100), "300",
                       matrix(72), grid::unit(72, "pt"))) {
      expect_error(fmt_raster(NULL, method = method, dpi = value), "dpi.*positive")
    }
  }
  for (argument in c("width", "height")) {
    for (value in list(0, -1, NA_real_, Inf, numeric(), "2", matrix(2))) {
      args <- c(list(plot = NULL, method = "ragg"), setNames(list(value), argument))
      expect_error(do.call(fmt_raster, args), paste0(argument, ".*positive"))
    }
    for (method in c("ragg", "image")) {
      args <- c(list(plot = NULL, method = method),
                setNames(list(grid::unit(2, "cm")), argument))
      expect_error(do.call(fmt_raster, args), paste0(argument, ".*positive"))
    }
  }
})

test_that("ragg keeps the draw order between text and geometry", {
  skip_if_not_installed("ragg")
  skip_if_not_installed("png")
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  files <- c(tempfile(fileext = ".png"), tempfile(fileext = ".png"))
  on.exit(unlink(files), add = TRUE)
  p <- ggplot2::ggplot(data.frame(x = 0.5, y = 0.5), ggplot2::aes(x, y)) +
    ggplot2::geom_text(label = "COVERED", colour = "black", size = 10) +
    ggplot2::annotate("rect", xmin = 0, xmax = 1, ymin = 0, ymax = 1,
                       fill = "red") +
    ggplot2::scale_x_continuous(limits = c(0, 1), expand = c(0, 0)) +
    ggplot2::scale_y_continuous(limits = c(0, 1), expand = c(0, 0)) +
    ggplot2::theme_void()
  result <- fmt_raster(p, method = "ragg", dpi = 72, width = 2, height = 2)
  for (i in 1:2) {
    ragg::agg_png(files[i], width = 2, height = 2, units = "in", res = 72)
    print(if (i == 1) p else result)
    grDevices::dev.off()
  }
  black_pixels <- function(file) {
    image <- png::readPNG(file)
    sum(image[, , 1] < 0.2 & image[, , 2] < 0.2 & image[, , 3] < 0.2)
  }
  expect_equal(black_pixels(files[1]), 0)
  expect_equal(black_pixels(files[2]), 0)
  red_pixels <- function(file) {
    image <- png::readPNG(file)
    sum(image[, , 1] > 0.7 & image[, , 2] < 0.4 & image[, , 3] < 0.4)
  }
  expect_gt(red_pixels(files[1]), 18000)
  expect_gt(red_pixels(files[2]), red_pixels(files[1]) * 0.9)
  gt <- attr(result, "grobs")$full
  expect_length(raster_find_grobs(gt, "text"), 1L)
})

test_that("ragg rejects positive panel dimensions smaller than one pixel", {
  skip_if_not_installed("ragg")
  skip_if_not_installed("png")
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  p <- ggplot2::ggplot(data.frame(x = 1, y = 1), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  expect_error(fmt_raster(p, method = "ragg", dpi = 72, width = 0.1,
                          height = 10, units = "mm"), "at least one pixel")
})

test_that("ragg and image leave the random stream where it was", {
  skip_if_not_installed("ragg")
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  # ragg before 1.5.1 named each capture device with sample() (r-lib/ragg#211).
  capture <- ragg::agg_capture
  local_mocked_bindings(agg_capture = function(...) {
    sample.int(10L, 1L)
    capture(...)
  }, .package = "ragg")
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 1:3), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  set.seed(1)
  expected <- stats::runif(1)
  for (method in c("ragg", "image")) {
    set.seed(1)
    fmt_raster(p, method = method, dpi = 10, width = 1, height = 1)
    expect_identical(stats::runif(1), expected)
  }
})

test_that("pdf() draws rasters opaque after translucent vector grobs", {
  skip_if_not_installed("ragg")
  skip_if_not_installed("png")
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  data <- data.frame(x = c(1, 3), y = 1)
  p <- ggplot2::ggplot(mapping = ggplot2::aes(x, y)) +
    ggplot2::geom_point(data = data[1, ], colour = "blue", size = 20) +
    ggplot2::annotate("text", x = 2, y = 1, label = "TEXT", alpha = 0.3, size = 10) +
    ggplot2::geom_point(data = data[2, ], colour = "blue", size = 20) +
    ggplot2::scale_x_continuous(limits = c(0, 4), expand = c(0, 0)) +
    ggplot2::theme_void()
  result <- fmt_raster(p, method = "ragg", dpi = 72, width = 4, height = 2)
  # Each raster comes after an opaque grob that resets pdf()'s fill alpha.
  holders <- Filter(function(g) {
    any(vapply(g$children, inherits, logical(1), "rastergrob"))
  }, raster_find_grobs(attr(result, "grobs")$full, "gTree"))
  expect_length(holders, 2L)
  for (g in holders) {
    expect_false(inherits(g$children[[1]], "rastergrob"))
    expect_equal(grDevices::col2rgb(g$children[[1]]$gp$fill, alpha = TRUE)[4], 255)
  }

  skip_if(!nzchar(Sys.which("pdftoppm")), "pdftoppm is not available")
  file <- tempfile(fileext = ".pdf")
  stub <- tempfile()
  on.exit(unlink(c(file, paste0(stub, ".png"))), add = TRUE)
  size <- attr(result, "size")
  grDevices::pdf(file, width = size$width, height = size$height)
  print(result)
  grDevices::dev.off()
  system2("pdftoppm", c("-r", "72", "-png", "-singlefile", file, stub))
  image <- png::readPNG(paste0(stub, ".png"))
  # The point drawn after the translucent text is as pure a blue as the first.
  blue <- image[, , 1] < 0.1 & image[, , 2] < 0.1 & image[, , 3] > 0.9
  left <- seq_len(ncol(blue) %/% 2)
  expect_gt(sum(blue[, left]), 100)
  expect_gt(sum(blue[, -left]), 0.9 * sum(blue[, left]))
})

test_that("pdf() draws ggrastr rasters opaque after translucent vector grobs", {
  skip_if_not_installed("ggrastr")
  skip_if_not_installed("ragg")
  skip_if_not_installed("png")
  skip_if(!nzchar(Sys.which("pdftoppm")), "pdftoppm is not available")
  data <- data.frame(x = c(1, 3), y = 1)
  p <- ggplot2::ggplot(mapping = ggplot2::aes(x, y)) +
    ggplot2::geom_point(data = data[1, ], colour = "blue", size = 20) +
    ggplot2::annotate("text", x = 2, y = 1, label = "TEXT", alpha = 0.3, size = 10) +
    ggplot2::geom_point(data = data[2, ], colour = "blue", size = 20) +
    ggplot2::scale_x_continuous(limits = c(0, 4), expand = c(0, 0)) +
    ggplot2::theme_void()
  result <- fmt_raster(p, dpi = 72)
  file <- tempfile(fileext = ".pdf")
  stub <- tempfile()
  on.exit(unlink(c(file, paste0(stub, ".png"))), add = TRUE)
  grDevices::pdf(file, width = 4, height = 2)
  print(result)
  grDevices::dev.off()
  system2("pdftoppm", c("-r", "72", "-png", "-singlefile", file, stub))
  image <- png::readPNG(paste0(stub, ".png"))
  # The point drawn after the translucent text is as pure a blue as the first.
  blue <- image[, , 1] < 0.1 & image[, , 2] < 0.1 & image[, , 3] > 0.9
  left <- seq_len(ncol(blue) %/% 2)
  expect_gt(sum(blue[, left]), 100)
  expect_gt(sum(blue[, -left]), 0.9 * sum(blue[, left]))

  # A repeated call rasterizes each layer once, at the latest dpi.
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  rasters <- raster_find_grobs(ggplot2::ggplotGrob(fmt_raster(result, dpi = 150)), "rasteriser")
  expect_length(rasters, 2L)
  expect_identical(unname(vapply(rasters, function(g) g$dpi, numeric(1))), c(150, 150))
})

test_that("ragg keeps the panel grid and border vector and drops empty grobs", {
  skip_if_not_installed("ragg")
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point() +
    ggplot2::annotate("text", x = 3, y = 30, label = "a") + ggplot2::geom_blank() +
    ggplot2::annotate("text", x = 4, y = 30, label = "b") + ggplot2::theme_bw()
  result <- fmt_raster(p, method = "ragg", dpi = 72, width = 2, height = 2)
  gt <- attr(result, "grobs")$full
  panel <- gt$grobs[[which(gt$layout$name == "panel")]]
  expect_length(raster_find_grobs(panel, "rastergrob"), 1L)
  expect_true(any(startsWith(names(panel$children), "grill")))
  expect_true(any(startsWith(names(panel$children), "panel.border")))
  expect_gt(length(raster_find_grobs(panel, "polyline")), 0L)
  expect_false(any(vapply(panel$children, inherits, logical(1), "null")))
})

test_that("image fills its own size without patchwork margins", {
  skip_if_not_installed("ragg")
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 1:3), ggplot2::aes(x, y)) +
    ggplot2::geom_point() +
    ggplot2::theme(plot.background = ggplot2::element_rect(fill = "red", colour = NA))
  result <- fmt_raster(p, method = "image", dpi = 50, width = 2, height = 1)
  capture <- ragg::agg_capture(width = 2, height = 1, units = "in", res = 50,
                               background = "white")
  device <- grDevices::dev.cur()
  on.exit(grDevices::dev.off(device), add = TRUE)
  print(result)
  pixels <- capture()
  expect_identical(pixels[c(1, 50), c(1, 100)], matrix("red", 2, 2))
})

test_that("the ggrastr backend keeps fmt_com() brackets drawable", {
  skip_if_not_installed("ggrastr")
  skip_if_not_installed("ggpubr")
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  d <- data.frame(g = rep(c("A", "B", "C"), each = 20),
                  y = rep(1:3, each = 20) + rep(seq(-1, 1, length.out = 20), 3))
  p <- fmt_com(ggplot2::ggplot(d, ggplot2::aes(g, y)) + ggplot2::geom_boxplot() +
                 ggplot2::geom_point())
  # ggrastr::rasterise() cannot draw ggpubr's bracket layer, so it stays vector.
  expect_no_error(g <- ggplot2::ggplotGrob(fmt_raster(p, dpi = 72)))
  expect_length(raster_find_grobs(g, "rasteriser"), 1L)
})

test_that("ragg panel runs avoid copying geometry prefixes", {
  skip_if_not_installed("ragg")
  withr::local_pdf(NULL)
  geometry <- lapply(seq_len(70L), function(i) {
    grid::pointsGrob(x = i / 80, y = .5, name = paste0("points", i))
  })
  children <- do.call(grid::gList, c(geometry[1:35], list(grid::textGrob("middle", name = "middle")),
    geometry[36:70]))
  panel <- grid::gTree(children = children)
  fn <- .rasterize_panel_grob
  env <- new.env(parent = environment(fn))
  copied <- 0L
  env$c <- function(...) {
    args <- list(...)
    if (length(args) == 2L && is.integer(args[[1L]]) && is.integer(args[[2L]]) &&
        length(args[[2L]]) == 1L) copied <<- copied + length(args[[1L]])
    base::c(...)
  }
  environment(fn) <- env
  result <- fn(panel, w = 1, h = 1, dpi = 36, units = "in", bg = "transparent")
  expect_identical(copied, 0L)
  expect_length(result$children, 3L)
  expect_length(raster_find_grobs(result$children[[1L]], "rastergrob"), 1L)
  expect_identical(result$children[[2L]]$label, "middle")
  expect_length(raster_find_grobs(result$children[[3L]], "rastergrob"), 1L)
})

test_that("ragg discovers each nested gtable panel once", {
  skip_if_not_installed("ragg")
  withr::local_pdf(NULL, width = 2, height = 2)
  p <- ggplot2::ggplot(data.frame(x = 1:2, y = 2:1), ggplot2::aes(x, y)) +
    ggplot2::geom_point() + ggplot2::theme_void()
  deep <- ggplot2::ggplotGrob(p)
  depth <- 8L
  for (i in seq_len(depth)) {
    table <- gtable::gtable(widths = grid::unit(1, "null"), heights = grid::unit(1, "null"))
    deep <- gtable::gtable_add_grob(table, deep, t = 1L, l = 1L, name = paste0("nested", i))
  }
  fn <- .fmt_raster_ragg
  env <- new.env(parent = environment(fn))
  scans <- 0L
  env$grep <- function(pattern, x, ...) {
    if (identical(pattern, "^panel(-[0-9]+)*$") && length(x) && !all(grepl("^guide", x))) {
      if (any(startsWith(x, "nested")) || "panel" %in% x) scans <<- scans + 1L
    }
    base::grep(pattern, x, ...)
  }
  environment(fn) <- env
  result <- fn(deep, dpi = 36, width = NULL, height = NULL, units = "in", bg = "transparent")
  expect_identical(scans, depth + 1L)
  expect_length(raster_find_grobs(attr(result, "grobs")$full, "rastergrob"), 1L)
})

test_that("ragg respects inherited panel viewport clipping", {
  skip_if_not_installed("ragg")
  withr::local_pdf(NULL, width = 2, height = 2)
  table <- gtable::gtable(widths = grid::unit(1, "in"), heights = grid::unit(1, "in"))
  for (spec in list(c("on", "on"), c("inherit", "on"), c("off", "on"), c("inherit", "off"))) {
    panel <- grid::grobTree(grid::pointsGrob(0.5, 0.5), vp = grid::viewport(clip = spec[1L]))
    input <- gtable::gtable_add_grob(table, panel, t = 1, l = 1, clip = spec[2L], name = "panel")
    clipped <- spec[1L] != "off" && spec[2L] == "on"
    if (clipped) {
      expect_no_warning(plot <- fmt_raster(input, method = "ragg", dpi = 20))
    } else {
      expect_warning(plot <- fmt_raster(input, method = "ragg", dpi = 20), "clipping disabled")
    }
    rasters <- raster_find_grobs(patchwork::patchworkGrob(plot), "rastergrob")
    expect_length(rasters, as.integer(clipped))
  }
})

test_that("ragg skips measuring tables without panels", {
  skip_if_not_installed("ragg")
  table <- gtable::gtable(widths = grid::unit(rep(1, 500), "pt"), heights = grid::unit(1, "in"))
  testthat::local_mocked_bindings(
    grid.layout = function(...) stop("layout measured for panel-free table"),
    .package = "grid"
  )
  expect_warning(result <- fmt_raster(table, method = "ragg", dpi = 20), "No panels detected")
  expect_identical(result, table)
  expect_error(fmt_raster(table, method = "ragg", dpi = 20, width = c(1, 2)), "number of panels")
})

test_that("ragg accepts bare panel grobs in custom tables", {
  skip_if_not_installed("ragg")
  withr::local_pdf(NULL, width = 2, height = 2)
  panel <- function(grob) {
    table <- gtable::gtable(widths = grid::unit(1, "in"), heights = grid::unit(1, "in"))
    gtable::gtable_add_grob(table, grob, t = 1L, l = 1L, clip = "on", name = "panel")
  }
  point <- fmt_raster(panel(grid::pointsGrob(.5, .5)), method = "ragg", dpi = 20)
  expect_length(raster_find_grobs(patchwork::patchworkGrob(point), "rastergrob"), 1L)
  text <- fmt_raster(panel(grid::textGrob("Keep this text")), method = "ragg", dpi = 20)
  expect_length(raster_find_grobs(patchwork::patchworkGrob(text), "text"), 1L)
  empty <- panel(grid::nullGrob())
  expect_warning(result <- fmt_raster(empty, method = "ragg", dpi = 20), "No panels detected")
  expect_identical(result, empty)
})

test_that("image rasters require a pixel in each dimension", {
  skip_if_not_installed("ragg")
  grob <- grid::rectGrob(gp = grid::gpar(fill = "red", col = NA))
  for (unit in c("in", "cm", "mm")) {
    per_inch <- c(inch = 1, cm = 2.54, mm = 25.4)[[if (unit == "in") "inch" else unit]]
    expect_error(fmt_raster(grob, method = "image", dpi = 10, units = unit,
                            width = per_inch / 20, height = per_inch), "one pixel")
    expect_error(fmt_raster(grob, method = "image", dpi = 10, units = unit,
                            width = per_inch, height = per_inch / 20), "one pixel")
    expect_no_error(fmt_raster(grob, method = "image", dpi = 10, units = unit,
                              width = per_inch / 10, height = per_inch / 10))
  }
})

test_that("ragg panel viewport size is applied once", {
  skip_if_not_installed("ragg")
  panel <- grid::grobTree(grid::rectGrob(
    width = grid::unit(4, "native"), height = grid::unit(6, "native"),
    gp = grid::gpar(fill = "red", col = NA)),
    vp = grid::viewport(width = .5, height = .5, clip = "on", xscale = c(0, 8), yscale = c(0, 10)))
  red_pixels <- function(grob) {
    capture <- ragg::agg_capture(width = 100, height = 100, units = "px", res = 100,
                                 background = "transparent")
    on.exit(grDevices::dev.off())
    grid::grid.draw(grob)
    colors <- grDevices::col2rgb(as.vector(capture()), alpha = TRUE)
    sum(colors[1L, ] > 200 & colors[2L, ] < 50 & colors[3L, ] < 50 & colors[4L, ] >= 128)
  }
  result <- .rasterize_panel_grob(panel, w = 1, h = 1, dpi = 100, units = "in", bg = "transparent")
  expect_equal(red_pixels(panel), 750)
  expect_lt(abs(red_pixels(result) - red_pixels(panel)), 80)
  expect_identical(result$vp, panel$vp)
})

test_that("image rasterization draws grid graphic collections", {
  skip_if_not_installed("ragg")
  grob <- grid::gList(grid::rectGrob(gp = grid::gpar(fill = "red", col = NA)))
  invisible(capture.output(p <- fmt_raster(grob, method = "image", width = 1, height = 1, dpi = 10)))
  rasters <- raster_find_grobs(patchwork::patchworkGrob(p), "rastergrob")
  expect_length(rasters, 1L)
  reference <- fmt_raster(grid::grobTree(children = grob), method = "image",
                          width = 1, height = 1, dpi = 10)
  expected <- raster_find_grobs(patchwork::patchworkGrob(reference), "rastergrob")
  expect_identical(rasters[[1L]]$raster, expected[[1L]]$raster)
})

test_that("raster backends require one-dimensional plot lists", {
  skip_if_not_installed("ragg")
  skip_if_not_installed("ggrastr")
  plot <- ggplot2::ggplot(data.frame(x = 1:2), ggplot2::aes(x, x)) + ggplot2::geom_point()
  dimensional <- array(list(plot, plot), dim = c(1, 2))
  for (method in c("ggrastr", "ragg", "image")) {
    expect_error(fmt_raster(dimensional, method = method, dpi = 20), "one-dimensional")
  }
})

test_that("raster panel dimensions reuse measured single cells", {
  table <- gtable::gtable(widths = grid::unit(c(1, 2, 3), "cm"), heights = grid::unit(1, "cm"))
  table <- gtable::gtable_add_grob(table, list(grid::rectGrob(), grid::rectGrob()),
    t = 1, l = c(2, 1), r = c(2, 3), name = c("panel-1", "panel-2"))
  fn <- .resolve_panel_size
  env <- new.env(parent = environment(fn))
  env$sum <- function(x, ...) {
    if (length(x) == 1L) stop("summed a single measured cell")
    base::sum(x, ...)
  }
  environment(fn) <- env
  expect_identical(fn(table, c(2L, 1L), "width", NULL, "cm", c(1, 2, 3)), c(6, 2))
})

test_that("failed raster panel measurements restore the previous viewport", {
  withr::local_pdf(NULL)
  grid::grid.newpage()
  grid::pushViewport(grid::viewport(name = "caller"))
  table <- gtable::gtable(widths = grid::unit(1, "cm"), heights = grid::unit(1, "cm"))
  table <- gtable::gtable_add_grob(table, grid::rectGrob(), t = 1, l = 1, name = "panel")
  local_mocked_bindings(convertWidth = function(...) stop("measurement failed"), .package = "grid")
  expect_error(.resolve_panel_size(table, 1L, "width", NULL, "cm"), "measurement failed")
  expect_identical(grid::current.viewport()$name, "caller")
})

test_that("raster text detection stops at the first text descendant", {
  fn <- .is_text_grob
  env <- new.env(parent = environment(fn))
  env$.is_text_grob <- function(child, name) {
    if (identical(name, "second")) stop("inspected another sibling")
    fn(child, name)
  }
  environment(fn) <- env
  g <- grid::grobTree(grid::textGrob("title"), grid::rectGrob(name = "second"), name = "container")
  expect_true(fn(g, g$name))
  p <- grid::grobTree(grid::rectGrob(), grid::rectGrob())
  expect_false(fn(p, p$name))
})

test_that("image rasterization rejects objects without a drawing class", {
  skip_if_not_installed("ragg")
  withr::local_pdf(NULL)
  before <- grDevices::dev.cur()
  for (x in list(NULL, 1:3, "not a plot")) {
    expect_error(invisible(capture.output(fmt_raster(x, method = "image", width = 1, height = 1, dpi = 20))),
      "drawable")
  }
  expect_identical(grDevices::dev.cur(), before)
  expect_s3_class(fmt_raster(grid::rectGrob(), method = "image", width = 1, height = 1, dpi = 20),
    "patchwork")
})

test_that("ggrastr leaves unchanged nested vector children in place", {
  skip_if_not_installed("ggrastr")
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_line()
  original <- (p | p) / (p | p)
  fn <- .fmt_raster_ggrastr
  env <- new.env(parent = environment(fn))
  env[["[[<-"]] <- function(x, i, value) {
    if (inherits(x, "patchwork")) stop("reassigned an unchanged child")
    base::`[[<-`(x, i, value)
  }
  environment(fn) <- env
  expect_identical(fn(original, 72, "ragg"), original)
})

test_that("raster text-only panels retain both the explicit background and vector label", {
  label <- grid::textGrob("Keep vector text", name = "single_label")
  p <- .rasterize_panel_grob(label, 1, 1, 20, "in", "red")
  expect_s3_class(p, "gTree")
  expect_identical(p$children[[1L]]$gp$fill, "red")
  expect_identical(p$children[[2L]], label)
  for (bg in c("transparent", NA_character_)) {
    expect_identical(.rasterize_panel_grob(label, 1, 1, 20, "in", bg), label)
  }
})

test_that("panel raster dimensions follow depth-first gtable order", {
  skip_if_not_installed("ragg")
  make_table <- function(grobs, names) {
    gt <- gtable::gtable(grid::unit(rep(2, length(grobs)), "in"), grid::unit(1, "in"))
    gtable::gtable_add_grob(gt, grobs, t = 1L, l = seq_along(grobs), name = names, clip = "on")
  }
  rect <- grid::rectGrob(gp = grid::gpar(fill = "black"))
  nested <- make_table(list(rect), "panel")
  for (gt in list(make_table(list(rect, nested), c("panel", "nested")),
                  make_table(list(nested, rect), c("nested", "panel")))) {
    p <- fmt_raster(gt, method = "ragg", dpi = 20, width = c(1, 2), height = .8)
    rasters <- raster_find_grobs(patchwork::patchworkGrob(p), "rastergrob")
    expect_identical(unname(lapply(rasters, function(g) dim(g$raster))), list(c(16L, 20L), c(16L, 40L)))
  }
})

test_that("raster tables convert fixed physical cell units together", {
  skip_if_not_installed("ragg")
  dimensions <- grid::unit(rep(2, 80L), "points")
  gt <- gtable::gtable(dimensions, grid::unit(2, "inches"))
  gt <- gtable::gtable_add_grob(gt, grid::rectGrob(), t = 1L, l = 1L, r = 80L,
    name = "panel", clip = "on")
  reference <- fmt_raster(gt, method = "ragg", dpi = 20)
  native <- grid::convertWidth
  calls <- 0L
  testthat::local_mocked_bindings(convertWidth = function(...) {
    calls <<- calls + 1L
    if (calls > 8L) stop("measured each fixed cell separately")
    native(...)
  }, .package = "grid")
  result <- fmt_raster(gt, method = "ragg", dpi = 20)
  expect_equal(attr(result, "size"), attr(reference, "size"))
  rasters <- function(p) unname(lapply(raster_find_grobs(patchwork::patchworkGrob(p), "rastergrob"),
    function(g) g$raster))
  expect_identical(rasters(result), rasters(reference))
})

test_that("nested image rasterization rejects plot arrays before opening a device", {
  skip_if_not_installed("ragg")
  d <- array(list(grid::rectGrob(), grid::rectGrob()), c(1L, 2L))
  local_mocked_bindings(.agg_capture = function(...) stop("opened a device for a plot array"),
                        .package = "UtilsR")
  expect_error(fmt_raster(list(list(d)), method = "image"), "Plot lists must be one-dimensional")
})

test_that("raster captures reject overflowing pixel dimensions before opening a device", {
  skip_if_not_installed("ragg")
  g <- grid::rectGrob()
  local_mocked_bindings(.agg_capture = function(...) stop("opened a capture device for an unrepresentable bitmap"),
                        .package = "UtilsR")
  expect_error(fmt_raster(g, method = "image", width = 1e308, height = 1, dpi = 300), "integer pixel")
  expect_error(.rasterize_panel_grob(g, 1, 2^31, 100, "mm", "transparent"), "integer pixel")
  expect_error(fmt_raster(g, method = "image", width = .001, height = 1, dpi = 100), "one pixel")
  expect_error(.rasterize_panel_grob(g, .001, 1, 100, "in", "transparent"), "one pixel")
})

test_that("image lists validate all entries before rendering any plot", {
  skip_if_not_installed("ragg")
  local_mocked_bindings(.agg_capture = function(...) stop("opened an image device before validating its siblings"),
                        .package = "UtilsR")
  p <- grid::rectGrob()
  expect_error(fmt_raster(list(first = p, bad = list(42)), method = "image"), "drawable plot object")
  expect_error(fmt_raster(list(first = p, bad = array(list(p), c(1L, 1L))),
                          method = "image"), "one-dimensional")
  expect_error(fmt_raster(list(first = p, bad = list(NULL)), method = "image"), "elements in the list")
})

test_that("panel raster input validation precedes graphics measurement", {
  skip_if_not_installed("ragg")
  g <- grid::rectGrob()
  local_mocked_bindings(.agg_capture = function(...) stop("opened a device for a non panel object"),
                        .package = "UtilsR")
  for (bad in list(g, 123)) {
    expect_error(fmt_raster(bad, method = "ragg"), "requires a ggplot, patchwork, or gtable", fixed = TRUE)
  }
})

test_that("panel raster viewports retain physical geometry sizes", {
  capture <- .agg_capture(width = 1, height = 1, units = "in", res = 100, background = "white")
  device <- grDevices::dev.cur()
  on.exit(if (device %in% grDevices::dev.list()) grDevices::dev.off(device), add = TRUE)
  red_size <- function(pixels) {
    selected <- bitwAnd(pixels, 255L) > 240L &
      bitwAnd(bitwShiftR(pixels, 8L), 255L) < 10L
    dim(selected) <- dim(pixels)
    c(sum(colSums(selected) > 0), sum(rowSums(selected) > 0))
  }
  for (size in list(c(0.5, 1), c(0.3, 0.7))) {
    panel <- grid::grobTree(grid::rectGrob(width = grid::unit(0.2, "in"),
      height = grid::unit(0.2, "in"), gp = grid::gpar(fill = "red", col = NA)),
      vp = grid::viewport(width = size[1], height = size[2]))
    grid::grid.newpage()
    grid::grid.draw(panel)
    expected <- red_size(capture(native = TRUE))
    raster <- .rasterize_panel_grob(panel, 1, 1, dpi = 100, units = "in", bg = "transparent")
    grid::grid.newpage()
    grid::grid.draw(raster)
    expect_equal(red_size(capture(native = TRUE)), expected)
    expect_equal(expected, c(20, 20))
  }
})

test_that("raster panel detection classifies panel grobs only", {
  skip_if_not_installed("ragg")
  gt <- gtable::gtable(widths = grid::unit(1, "in"), heights = grid::unit(1, "in"))
  gt <- gtable::gtable_add_grob(gt, grid::rectGrob(), 1, 1, name = "panel", clip = "on")
  gt <- gtable::gtable_add_grob(gt, rep(list(grid::nullGrob()), 60L),
    1, 1, name = paste0("guide-", seq_len(60L)))
  fn <- .fmt_raster_ragg
  env <- new.env(parent = environment(fn))
  env$vapply <- function(X, FUN, FUN.VALUE, ...) {
    if (length(X) > 1L && identical(FUN, inherits) &&
        identical(list(...), list(c("zeroGrob", "null")))) {
      stop("classified non-panel raster decorations")
    }
    base::vapply(X, FUN, FUN.VALUE, ...)
  }
  environment(fn) <- env
  local_mocked_bindings(.fmt_raster_ragg = fn)
  result <- fmt_raster(gt, method = "ragg", dpi = 20)
  expect_s3_class(result, "patchwork")
  expect_identical(attr(result, "size")$width, 1)
})

test_that("interleaved raster runs share one bitmap dimension check", {
  skip_if_not_installed("ragg")
  g <- grid::grobTree(grid::rectGrob(), grid::textGrob("A"), grid::circleGrob())
  fn <- .rasterize_panel_grob
  env <- new.env(parent = environment(fn))
  count <- 0L
  env$.check_raster_pixels <- function(...) {
    count <<- count + 1L
    if (count > 1L) stop("checked the same raster dimensions twice")
    .check_raster_pixels(...)
  }
  environment(fn) <- env
  out <- fn(g, 1, 1, 24, "in", "transparent")
  expect_length(out$children, 3L)
  expect_identical(count, 1L)
})

test_that("raster panel sizes reuse repeated cell spans", {
  gt <- gtable::gtable(grid::unit(rep(1, 20), "cm"), grid::unit(rep(1, 40), "cm"))
  gt <- gtable::gtable_add_grob(gt, rep(list(grid::rectGrob()), 40L),
    t = seq_len(40L), l = 1L, r = 20L, name = "panel")
  fn <- .resolve_panel_size
  env <- new.env(parent = environment(fn))
  count <- 0L
  env$sum <- function(...) {
    count <<- count + 1L
    if (count > 1L) stop("measured a shared raster panel span again")
    base::sum(...)
  }
  environment(fn) <- env
  out <- fn(gt, seq_len(40L), "width", NULL, "cm", cell_sizes = seq_len(20L) / 7)
  expected <- .resolve_panel_size(gt, seq_len(40L), "width", NULL, "cm",
    cell_sizes = seq_len(20L) / 7)
  expect_identical(out, expected)
})

test_that("flat raster layouts need no cumulative decoration offsets", {
  skip_if_not_installed("ragg")
  gt <- gtable::gtable(grid::unit(1, "in"), grid::unit(1, "in"))
  gt <- gtable::gtable_add_grob(gt, rep(list(grid::nullGrob()), 140L), 1L, 1L,
    name = paste0("guide-", 1:140))
  gt <- gtable::gtable_add_grob(gt, grid::rectGrob(), 1L, 1L, name = "panel", clip = "on")
  fn <- .fmt_raster_ragg
  env <- new.env(parent = environment(fn))
  env$cumsum <- function(x) {
    if (length(x) > 100L) stop("planned offsets across every raster decoration")
    base::cumsum(x)
  }
  environment(fn) <- env
  local_mocked_bindings(.fmt_raster_ragg = fn)
  out <- fmt_raster(gt, method = "ragg", dpi = 20)
  expect_s3_class(out, "patchwork")
  expect_identical(attr(out, "size")$width, 1)
})

test_that("raster panel children already in order skip name lookup", {
  skip_if_not_installed("ragg")
  g <- grid::grobTree(grid::rectGrob(name = "shape"), grid::textGrob("label", name = "text"))
  fn <- .rasterize_panel_grob
  env <- new.env(parent = environment(fn))
  env$match <- function(x, table, ...) {
    if (identical(x, table)) stop("rematched child names already in draw order")
    base::match(x, table, ...)
  }
  environment(fn) <- env
  draw <- function(f, g) f(g, 1, 1, 32, "in", "transparent")
  reordered <- g
  reordered$childrenOrder <- rev(g$childrenOrder)
  for (panel in list(g, reordered)) {
    actual <- draw(fn, panel)
    expected <- draw(.rasterize_panel_grob, panel)
    expect_identical(unname(lapply(actual$children, class)),
      unname(lapply(expected$children, class)))
  }
})

test_that("rasterization skips device creation for direct tables without panels", {
  skip_if_not_installed("ragg")
  gt <- gtable::gtable(grid::unit(1, "in"), grid::unit(1, "in"))
  gt <- gtable::gtable_add_grob(gt, grid::nullGrob(), t = 1L, l = 1L, name = "panel")
  fn <- .fmt_raster_ragg
  env <- new.env(parent = environment(fn))
  env$.agg_capture <- function(...) stop("opened unused measurement device")
  environment(fn) <- env
  device <- grDevices::dev.cur()
  expect_warning(out <- fn(gt, 72, NULL, NULL, "in", "transparent"), "No panels detected")
  expect_identical(out, gt)
  expect_identical(grDevices::dev.cur(), device)
  expect_error(fn(gt, 72, c(1, 1), NULL, "in", "transparent"), "number of panels")
})

test_that("text-only raster panels preserve vector viewport without measuring it", {
  g <- grid::grobTree(grid::textGrob("annotation", name = "text"),
    vp = grid::viewport(width = .5, height = .5))
  fn <- .rasterize_panel_grob
  environment(fn) <- list2env(list(local = function(...) {
    stop("measured a raster viewport for a text-only panel")
  }), parent = environment(fn))
  result <- fn(g, 1, 1, 96, "in", "transparent")
  expect_identical(result[["vp"]], g[["vp"]])
  expect_identical(result[["children"]][["text"]], g[["children"]][["text"]])
})

test_that("raster size inference skips span processing for one-cell panels", {
  gt <- gtable::gtable(widths = grid::unit(c(1, 2, 3), "cm"), heights = grid::unit(1, "cm"))
  gt <- gtable::gtable_add_grob(gt, list(grid::rectGrob(), grid::circleGrob()), t = 1,
    l = c(1, 3), name = c("panel-1", "panel-2"))
  fn <- .resolve_panel_size
  environment(fn) <- list2env(list(vapply = function(X, FUN, FUN.VALUE, ...) {
    if (identical(substitute(X), quote(distinct)) && !length(X))
      stop("inspected an empty set of raster panel spans")
    base::vapply(X, FUN, FUN.VALUE, ...)
  }), parent = environment(fn))
  expect_identical(fn(gt, 1:2, "width", NULL, "cm", c(1, 2, 3)), c(1, 3))
  gt[["layout"]][["r"]][1L] <- 2L
  expect_identical(fn(gt, 1:2, "width", NULL, "cm", c(1, 2, 3)), c(3, 3))
})

test_that("raster children in native draw order reuse their list", {
  skip_if_not_installed("ragg")
  g <- grid::grobTree(grid::rectGrob(name = "body"), grid::textGrob("test", name = "caption"))
  f <- .rasterize_panel_grob
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(g$children)) && identical(substitute(i), quote(ordered)) &&
        identical(i, seq_along(x))) stop("gathered all panel children in the existing order")
    base::"["(x, i, ...)
  }), parent = environment(f))
  draw <- function(fn, panel) {
    out <- fn(panel, 1, 1, 20L, "in", "transparent")
    list(unname(lapply(raster_find_grobs(out, "rastergrob"), function(child) child$raster)),
         unname(vapply(raster_find_grobs(out, "text"), function(child) child$label, character(1))))
  }
  expect_identical(unname(draw(f, g)), unname(draw(.rasterize_panel_grob, g)))
  g$childrenOrder <- rev(g$childrenOrder)
  expect_identical(unname(draw(f, g)), unname(draw(.rasterize_panel_grob, g)))
})

test_that("raster recursion keeps already complete nested plans", {
  skip_if_not_installed("ragg")
  leaf <- gtable::gtable(grid::unit(1, "in"), grid::unit(1, "in"))
  leaf <- gtable::gtable_add_grob(leaf, grid::rectGrob(), 1L, 1L, name = "panel", clip = "on")
  root <- gtable::gtable(grid::unit(c(1, 1), "in"), grid::unit(1, "in"))
  root <- gtable::gtable_add_grob(root, list(leaf, leaf), 1L, 1:2, name = c("left", "right"))
  f <- .fmt_raster_ragg
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(nested)) && is.logical(i) && length(i) && all(i))
      stop("filtered a complete nested raster plan")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  result <- f(root, dpi = 20L, width = NULL, height = NULL, units = "in", bg = "transparent")
  expect_length(raster_find_grobs(patchwork::patchworkGrob(result), "rastergrob"), 2L)
})

test_that("raster measurement skips deduplication for unique spans", {
  gt <- gtable::gtable(grid::unit(rep(1, 12L), "cm"), grid::unit(1, "cm"))
  gt <- gtable::gtable_add_grob(gt, rep(list(grid::rectGrob()), 10L),
    t = 1L, l = 1:10, r = 3:12, name = "panel")
  f <- .resolve_panel_size
  environment(f) <- list2env(list(duplicated = function(x, ...) {
    if (identical(substitute(x), quote(span_ids)) && length(x) == attr(x, "n"))
      stop("resliced distinct raster panel spans")
    base::duplicated(x, ...)
  }), parent = environment(f))
  args <- list(gtable = gt, panel_index = 1:10, dim = "width",
               user_val = NULL, units = "cm", cell_sizes = 1:12 / 7)
  expect_identical(do.call(f, args), do.call(.resolve_panel_size, args))
})

test_that("native text grobs skip regular expression dispatch", {
  f <- .is_text_grob
  environment(f) <- list2env(list(grepl = function(pattern, x, ...) {
    if ("text" %in% x) stop("classified a native grid text grob by regex")
    base::grepl(pattern, x, ...)
  }), parent = environment(f))
  child <- grid::textGrob("keep", name = "custom")
  expect_true(f(child, child$name))
  expect_true(f(grid::grobTree(child, name = "wrapper"), "wrapper"))
  expect_false(f(grid::rectGrob(name = "rectangle"), "rectangle"))
})

test_that("vector raster requests reuse their original plot containers", {
  skip_if_not_installed("ggrastr")
  d <- data.frame(x = 1:4, y = 4:1)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) + ggplot2::geom_line()
  f <- .fmt_raster_ggrastr
  environment(f) <- list2env(list(.from_plot_list = function(...) {
    stop("reassembled an unchanged vector-only raster request")
  }), parent = environment(f))
  plots <- list(p, p + ggplot2::labs(title = "Second"))
  expect_identical(f(plots, dpi = 25, dev = "cairo"), plots)
  patch <- patchwork::wrap_plots(plots, ncol = 1)
  expect_identical(f(patch, dpi = 25, dev = "cairo"), patch)
})

test_that("raster panel dimensions validate their extrema", {
  gt <- gtable::gtable(widths = grid::unit(rep(1, 20L), "cm"), heights = grid::unit(1, "cm"))
  gt$layout <- data.frame(l = 1:20, r = 1:20, t = 1L, b = 1L)
  fn <- .resolve_panel_size
  environment(fn) <- list2env(list(is.finite = function(x) {
    if (identical(substitute(x), quote(sizes))) stop("allocated a mask for all panel sizes")
    base::is.finite(x)
  }), parent = environment(fn))
  sizes <- seq_len(20L) / 4
  expect_identical(fn(gt, 1:20, "width", NULL, "cm", sizes), sizes)
  expect_error(fn(gt, 1:20, "width", NULL, "cm", replace(sizes, 2L, Inf)), "positive panel")
  expect_error(fn(gt, 1:20, "width", NULL, "cm", replace(sizes, 2L, 0)), "positive panel")
})

test_that("vector only raster panels keep their native child list", {
  g <- grid::grobTree(grid::textGrob("a", name = "left"),
    grid::textGrob("b", name = "right"))
  fn <- .rasterize_panel_grob
  environment(fn) <- list2env(list(vector = function(mode, length = 0L) {
    if (identical(mode, "list")) stop("allocated an output list for an unchanged vector panel")
    base::vector(mode, length)
  }), parent = environment(fn))
  expect_identical(fn(g, 2, 1, 90, "in", "transparent"), g)
})

test_that("mixed raster panels classify vector children only once", {
  skip_if_not_installed("ragg")
  g <- grid::grobTree(grid::textGrob("a", name = "left"), grid::rectGrob(name = "zone"),
    grid::textGrob("b", name = "right"))
  fn <- .rasterize_panel_grob
  seen <- character()
  environment(fn) <- list2env(list(.is_text_grob = function(child, name) {
    if (name %in% seen) stop("classified a mixed raster child twice")
    seen <<- c(seen, name)
    .is_text_grob(child, name)
  }), parent = environment(fn))
  out <- fn(g, 1.5, 1, 60, "in", "transparent")
  expect_identical(seen, names(g$children))
  expect_identical(length(out$children), 3L)
})

test_that("nested empty label grobs do not turn geometry into vector text", {
  empty <- grid::grobTree(grid::pointsGrob(), grid::nullGrob(name = "empty_label"))
  visible <- grid::grobTree(grid::pointsGrob(), grid::textGrob("label"))
  expect_false(.is_text_grob(empty, "geometry"))
  expect_true(.is_text_grob(visible, "geometry"))
  expect_false(.is_text_grob(ggplot2::zeroGrob(), "empty_label"))
})

test_that("a single native geometry run keeps the existing children", {
  skip_if_not_installed("ragg")
  g <- grid::grobTree(grid::rectGrob(name = "area"), grid::pointsGrob(.4, .6, name = "point"))
  f <- .rasterize_panel_grob
  environment(f) <- list2env(list(do.call = function(what, args, ...) {
    if (identical(what, grid::gList) && length(args) == 2L) stop("rebuilt all geometry children")
    base::do.call(what, args, ...)
  }), parent = environment(f))
  out <- f(g, w = .5, h = .5, dpi = 40, units = "in", bg = "transparent")
  expect_length(out$children, 1L)
  expect_s3_class(out$children[[1L]]$children[[2L]], "rastergrob")
  expect_equal(dim(out$children[[1L]]$children[[2L]]$raster), c(20L, 20L))
})

test_that("a repeated raster panel span is measured directly", {
  fn <- .resolve_panel_size
  environment(fn) <- list2env(list("duplicated" = function(x, ...) {
    if (identical(substitute(x), quote(span_ids)) && attr(x, "n") == 1L) stop("unnecessary duplicated in .resolve_panel_size")
    base::duplicated(x, ...)
  }), parent = environment(fn))
  tab <- list(layout = data.frame(l = rep(1L, 10L), r = rep(3L, 10L)))
  expect_identical(fn(tab, 1:10, "width", NULL, "cm", c(1, 2, 4)), rep(7, 10L))
  tab$layout$r[10L] <- 2L
  expect_identical(fn(tab, 1:10, "width", NULL, "cm", c(1, 2, 4)), c(rep(7, 9L), 3))
})

test_that("one ordinary ggrastr plot goes directly through the layer adapter", {
  fn <- .fmt_raster_ggrastr
  environment(fn) <- list2env(list(".to_plot_list" = function(plot, ...) {
    if (inherits(plot, "gg") && !inherits(plot, "patchwork")) stop("unnecessary .to_plot_list in .fmt_raster_ggrastr")
    .to_plot_list(plot, ...)
  }), parent = environment(fn))
  base <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg))
  line <- base + ggplot2::geom_line()
  expect_identical(fn(line, 100, "cairo"), line)
  skip_if_not_installed("ggrastr")
  point <- base + ggplot2::geom_point()
  expect_identical(ggplot2::ggplot_build(fn(point, 100, "cairo"))$data,
    ggplot2::ggplot_build(point)$data)
})

test_that("layer rasterization uses a single metadata-aware patchwork walk", {
  fn <- .fmt_raster_ggrastr
  environment(fn) <- list2env(list(".to_plot_list" = function(plot, ...) {
    if (inherits(plot, "patchwork")) stop("unexpected .to_plot_list in .fmt_raster_ggrastr")
    UtilsR:::.to_plot_list(plot, ...)
  }), parent = environment(fn))
  skip_if_not_installed("ggrastr")
  skip_if_not_installed("patchwork", "1.3.0")
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  pw <- patchwork::free(p | p, side = "l") / p
  got <- fn(pw, 36, "ragg")
  expect_identical(got$patches$layout, pw$patches$layout)
  expect_identical(attr(got[[1L]], "patchwork_free_settings"), attr(pw[[1L]], "patchwork_free_settings"))
  expect_length(raster_find_grobs(patchwork::patchworkGrob(got), "rasteriser"), 3L)
})

test_that("panel enumeration matches positions without an intermediate logical vector", {
  fn <- .fmt_raster_ragg
  environment(fn) <- list2env(list("grepl" = function(pattern, x, ...) {
    if (identical(pattern, "^panel(-[0-9]+)*$")) stop("unexpected grepl in .fmt_raster_ragg")
    base::grepl(pattern, x, ...)
  }), parent = environment(fn))
  skip_if_not_installed("ragg")
  u <- grid::unit(c(1, 1.5), "in")
  gt <- gtable::gtable(u, grid::unit(1, "in"))
  gt <- gtable::gtable_add_grob(gt, list(grid::rectGrob(), ggplot2::zeroGrob()),
    t = 1, l = 1:2, clip = "on", name = c("panel-1", "panel-2"))
  out <- fn(gt, 40, 1, 1, "in", "transparent")
  expect_equal(attr(out, "size"), list(width = 2.5, height = 1, units = "in"))
  expect_length(raster_find_grobs(patchwork::patchworkGrob(out), "rastergrob"), 1L)
})

test_that("explicit widths for distinct single-cell panels need no conflict loop", {
  fn <- .fmt_raster_ragg
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(assigned)) && identical(substitute(i), quote(cells))) stop("unexpected [ in .fmt_raster_ragg")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(fn))
  skip_if_not_installed("ragg")
  u <- grid::unit(rep(1, 4L), "in")
  gt <- gtable::gtable(u, grid::unit(1, "in"))
  gt <- gtable::gtable_add_grob(gt, rep(list(grid::rectGrob()), 4L), t = 1, l = 1:4,
    clip = "on", name = paste0("panel-", seq_len(4L)))
  out <- fn(gt, 40, c(.5, .75, 1, 1.25), NULL, "in", "transparent")
  expect_equal(attr(out, "size")$width, 3.5)
  expect_length(raster_find_grobs(patchwork::patchworkGrob(out), "rastergrob"), 4L)
})

test_that("vector-only plots can bypass the optional layer rasterizer", {
  f <- .fmt_raster_ggrastr
  environment(f) <- list2env(list(requireNamespace = function(package, ...) {
    if (identical(package, "ggrastr")) return(FALSE)
    base::requireNamespace(package, ...)
  }), parent = environment(f))
  local_mocked_bindings(.fmt_raster_ggrastr = f)
  d <- data.frame(x = 1:2, y = 2:1)
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y))
  lines <- p + ggplot2::geom_line()
  points <- p + ggplot2::geom_point()
  expect_identical(fmt_raster(lines), lines)
  expect_identical(fmt_raster(list(lines, lines)), list(lines, lines))
  expect_error(fmt_raster(points), "Package.*ggrastr.*required")
  clipped <- points + ggplot2::coord_cartesian(clip = "off")
  expect_warning(result <- fmt_raster(clipped), "clipping disabled")
  expect_identical(result, clipped)
})

test_that("mixed raster layouts measure physical cells together", {
  skip_if_not_installed("ragg")
  withr::local_pdf(NULL, width = 6, height = 5)
  columns <- grid::unit.c(grid::unit(rep(2, 72L), "points"),
                         grid::unit(1, "null"), grid::unit(25.4, "mm"))
  gt <- gtable::gtable(columns, grid::unit(2, "in"))
  gt <- gtable::gtable_add_grob(gt, grid::rectGrob(), t = 1L, l = 73L,
                               name = "panel", clip = "on")
  native <- grid::convertWidth
  calls <- 0L
  local_mocked_bindings(convertWidth = function(...) {
    calls <<- calls + 1L
    native(...)
  }, .package = "grid")
  out <- fmt_raster(gt, method = "ragg", dpi = 20, units = "in")
  expect_lte(calls, 8L)
  expect_equal(attr(out, "size"), list(width = 6, height = 2, units = "in"))
  rasters <- raster_find_grobs(patchwork::patchworkGrob(out), "rastergrob")
  expect_length(rasters, 1L)
  expected_width <- as.integer(20 * (6 - 144 / 72.27 - 1))
  expect_identical(dim(rasters[[1L]]$raster), c(40L, expected_width))
})

test_that("fully shared raster spans resolve without constructing group IDs", {
  gt <- list(layout = data.frame(l = rep(2L, 100L), r = rep(4L, 100L),
                                 t = rep(1L, 100L), b = rep(2L, 100L)))
  original <- vctrs::vec_group_id
  calls <- 0L
  local_mocked_bindings(vec_group_id = function(...) {
    calls <<- calls + 1L
    original(...)
  }, .package = "vctrs")
  cells <- c(1, 2, 4, 8)
  expect_identical(.resolve_panel_size(gt, 1:100, "width", NULL, "in", cells), rep(14, 100L))
  expect_identical(.resolve_panel_size(gt, 1:100, "height", NULL, "in", cells), rep(3, 100L))
  expect_identical(calls, 0L)
  gt$layout$r[100L] <- 3L
  expect_identical(.resolve_panel_size(gt, 1:100, "width", NULL, "in", cells), c(rep(14, 99L), 6))
  expect_identical(calls, 1L)
})

test_that("scalar raster dimensions batch assignment to shared panel cells", {
  skip_if_not_installed("ragg")
  fn <- .fmt_raster_ragg
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(assigned)) && identical(substitute(i), quote(cells)))
      stop("checked a conflict for the same scalar in single-cell panels")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(fn))
  u <- grid::unit(c(1, 1), "in")
  gt <- gtable::gtable(u, u)
  gt <- gtable::gtable_add_grob(gt, rep(list(grid::rectGrob()), 4L),
    t = c(1L, 1L, 2L, 2L), l = c(1L, 2L, 1L, 2L),
    clip = "on", name = paste0("panel-", seq_len(4L)))
  out <- fn(gt, 40, 1.5, .5, "in", "transparent")
  expect_equal(attr(out, "size"), list(width = 3, height = 1, units = "in"))
  rasters <- raster_find_grobs(patchwork::patchworkGrob(out), "rastergrob")
  expect_length(rasters, 4L)
  expect_true(all(vapply(rasters, function(x) identical(dim(x$raster), c(20L, 60L)), logical(1))))
  expect_error(.fmt_raster_ragg(gt, 40, c(1, 1, 2, 1), .5, "in", "transparent"),
               "sharing layout cells must agree")
})

test_that("shared single-cell raster sizes compare successive panel requests", {
  skip_if_not_installed("ragg")
  gt <- gtable::gtable(grid::unit(1, "in"), grid::unit(rep(0.5, 3L), "in"))
  gt <- gtable::gtable_add_grob(gt, rep(list(grid::rectGrob()), 3L),
    t = 1:3, l = 1L, clip = "on", name = paste0("panel-", 1:3))
  requested <- 1 + c(0, 8e-9, 16e-9)
  out <- .fmt_raster_ragg(gt, 40, requested, 0.5, "in", "transparent")
  expect_equal(attr(out, "size")$width, requested[3L], tolerance = 1e-12)
  expect_error(.fmt_raster_ragg(gt, 40, 1 + c(0, 2e-8, 0), 0.5, "in", "transparent"),
               "sharing layout cells must agree")
})

test_that("Raster panel cells do not build empty span indexes", {
  measure <- .resolve_panel_size
  environment(measure) <- list2env(list(which = function(x, ...) {
    if (length(x) == 1000L && !any(x)) stop("built an empty panel span index")
    base::which(x, ...)
  }), parent = environment(measure))
  column <- seq_len(1000L)
  gt <- list(layout = data.frame(l = column, r = column))
  cells <- column / 200
  expect_identical(measure(gt, column, "width", NULL, "in", cells), cells)
  gt$layout$r[1L] <- 2L
  expect_identical(measure(gt, column, "width", NULL, "in", cells),
                   c(sum(cells[1:2]), cells[-1L]))
})

test_that("Modern raster capture does not inspect the RNG binding", {
  skip_if_not_installed("ragg")
  f <- .agg_capture
  if (utils::packageVersion("ragg") >= "1.5.1") {
    environment(f) <- list2env(list(get0 = function(x, ...) {
      if (identical(x, ".Random.seed")) stop("read the RNG binding for modern ragg")
      base::get0(x, ...)
    }), parent = environment(f))
  }
  withr::local_seed(37L)
  seed <- get(".Random.seed", envir = globalenv(), inherits = FALSE)
  image <- f(width = .5, height = .5, units = "in", res = 40)
  device <- grDevices::dev.cur()
  on.exit(if (device %in% grDevices::dev.list()) grDevices::dev.off(device), add = TRUE)
  grid::grid.rect()
  expect_equal(dim(image()), c(20L, 20L))
  expect_identical(get(".Random.seed", envir = globalenv(), inherits = FALSE), seed)
})

test_that("Ordered unique raster span starts use independent measurements", {
  u <- grid::unit(rep(1, 26L), "cm")
  gt <- gtable::gtable_add_grob(gtable::gtable(u, u), rep(list(grid::rectGrob()), 20L),
                              t = 1L, l = 1:20, r = c(1L, 5:23), name = "panel")
  run <- function() .resolve_panel_size(gt, 1:20, "width", NULL, "cm", cell_sizes = 1:26 / 11)
  expected <- run()
  original <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && identical(names(x), c("from", "to"))) stop("hashed distinct raster spans")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), expected)
  expect_equal(expected[[1L]], 1/11)
})

test_that("Native uniform raster units are classified from one coefficient", {
  skip_if_not_installed("ragg")
  gt <- gtable::gtable(grid::unit(rep(.08, 160L), "in"), grid::unit(.2, "in"))
  gt <- gtable::gtable_add_grob(gt, grid::rectGrob(), t = 1L, l = 2L, name = "panel")
  original <- grid::unitType
  local_mocked_bindings(unitType = function(x, ...) {
    if (identical(substitute(x), quote(spec)) && length(x) > 128L)
      stop("classified every uniform layout unit")
    original(x, ...)
  }, .package = "grid")
  p <- fmt_raster(gt, method = "ragg", dpi = 40, units = "in")
  expect_equal(attr(p, "size"), list(width = 12.8, height = .2, units = "in"))
})

test_that("Identical requests on shared raster cells need no conflict sort", {
  skip_if_not_installed("ragg")
  gt <- gtable::gtable(grid::unit(.7, "in"), grid::unit(rep(.2, 6L), "in"))
  gt <- gtable::gtable_add_grob(gt, rep(list(grid::rectGrob()), 6L), t = 1:6, l = 1L,
                              name = paste0("panel-", 1:6))
  f <- .fmt_raster_ragg
  environment(f) <- list2env(list(order = function(...) {
    if (identical(substitute(list(...))[[2L]], quote(from))) stop("sorted equal requests on a shared raster cell")
    base::order(...)
  }), parent = environment(f))
  out <- f(gt, 20, rep(.8, 6L), .2, "in", "transparent")
  expect_equal(attr(out, "size"), list(width = .8, height = 1.2, units = "in"))
})

test_that("Sparse nested raster panels keep their depth-first dimension order", {
  skip_if_not_installed("ragg")
  panel <- grid::rectGrob(gp = grid::gpar(fill = "black"))
  inner <- gtable::gtable(grid::unit(2, "in"), grid::unit(1, "in"))
  inner <- gtable::gtable_add_grob(inner, panel, t = 1L, l = 1L, name = "panel")
  gt <- gtable::gtable(grid::unit(rep(2, 3L), "in"), grid::unit(1, "in"))
  gt <- gtable::gtable_add_grob(gt, list(panel, inner, panel), t = 1L, l = 1:3,
                               name = c("panel-1", "nested", "panel-2"))
  gt <- gtable::gtable_add_grob(gt, rep(list(grid::nullGrob()), 80L),
                               t = 1L, l = 1L, name = "decor")
  f <- .fmt_raster_ragg
  environment(f) <- list2env(list(cumsum = function(x, ...) {
    if (identical(substitute(x), quote(c(0L, sizes))) && length(x) > 80L)
      stop("allocated traversal positions for decorative entries")
    base::cumsum(x, ...)
  }), parent = environment(f))
  p <- f(gt, 20L, c(.5, .75, 1), .4, "in", "transparent")
  images <- raster_find_grobs(patchwork::patchworkGrob(p), "rastergrob")
  expect_identical(unname(vapply(images, function(g) ncol(g$raster), integer(1))), c(10L, 15L, 20L))
})

test_that("Shared raster span endpoints require only one grouping key", {
  n <- 12L
  gt <- list(layout = data.frame(l = rep.int(1L, n), r = rep(c(2L, 4L), n / 2)))
  resolve <- function() .resolve_panel_size(gt, seq_len(n), "width", NULL, "in",
                                              cell_sizes = c(0.2, 0.4, 2, 1))
  want <- resolve()
  group_id <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && identical(names(x), c("from", "to")))
      stop("grouped a fixed raster endpoint")
    group_id(x, ...)
  }, .package = "vctrs")
  expect_identical(resolve(), want)
  expect_equal(resolve()[1:2], c(0.6, 3.6))
})

test_that("Text-only panels can prepend their background without traversing raster runs", {
  g <- grid::grobTree(grid::textGrob("A", name = "a"), grid::textGrob("B", name = "b"))
  f <- .rasterize_panel_grob
  environment(f) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(vector_children))) stop("walked the raster runs of a text-only panel")
    base::which(x, ...)
  }), parent = environment(f))
  out <- f(g, 2, 1, 72, "in", "white")
  expect_true(inherits(out$children[[1L]], "rect"))
  expect_identical(unname(as.list(out$children)[-1L]), unname(as.list(g$children)))
})

test_that("Many uniform raster spans reuse their measured cell width", {
  n <- 45L
  cells <- data.frame(l = seq_len(n), r = seq_len(n) + 3L)
  table <- list(layout = cells)
  measure <- .resolve_panel_size
  environment(measure) <- list2env(list(sum = function(..., na.rm = FALSE) {
    if (length(list(...)[[1L]]) == 4L) stop("summed every uniform raster span")
    base::sum(..., na.rm = na.rm)
  }), parent = environment(measure))
  run <- function(fn) fn(table, seq_len(n), "width", NULL, "in", cell_sizes = rep(.125, n + 3L))
  expect_identical(run(measure), rep(.5, n))
})

test_that("Nested raster tables compare already frozen physical cells", {
  skip_if_not_installed("ragg")
  leaf <- gtable::gtable(grid::unit(c(1, 2), "cm"), grid::unit(1.5, "cm"))
  leaf <- gtable::gtable_add_grob(leaf, grid::rectGrob(), t = 1, l = 1, name = "panel", clip = "on")
  outer <- gtable::gtable(grid::unit(c(3, 2), "cm"), grid::unit(1.5, "cm"))
  outer <- gtable::gtable_add_grob(outer, leaf, t = 1, l = 1, name = "nested")
  convert <- grid::convertWidth
  testthat::local_mocked_bindings(convertWidth = function(x, ...) {
    if (identical(substitute(x), quote(sum(child$widths))))
      stop("converted already frozen nested raster widths")
    convert(x, ...)
  }, .package = "grid")
  result <- fmt_raster(outer, method = "ragg", dpi = 30, units = "cm")
  expect_equal(attr(result, "size"), list(width = 5, height = 1.5, units = "cm"))
})

test_that("Transparent vector-only raster panels keep their empty placeholders", {
  p <- grid::grobTree(grid::textGrob("Label", name = "label"),
                      grid::nullGrob(name = "empty"), ggplot2::zeroGrob())
  out <- .rasterize_panel_grob(p, 2, 2, 50, "in", "transparent")
  expect_identical(out, p, info = "rebuilt a panel that has only vector labels and empty placeholders")
})

test_that("Ragg panels retain named viewport paths shared by children", {
  skip_if_not_installed("ragg")
  panel <- grid::grobTree(
    grid::textGrob("A", vp = grid::viewport(name = "mark", width = .5, height = .5), name = "label_A"),
    grid::rectGrob(vp = grid::vpPath("mark"), name = "draw_rect")
  )
  gt <- gtable::gtable(grid::unit(2, "in"), grid::unit(2, "in"))
  gt <- gtable::gtable_add_grob(gt, panel, 1, 1, name = "panel", clip = "on")
  for (bg in c("transparent", "#F0F0F0")) {
    converted <- fmt_raster(gt, method = "ragg", dpi = 40, bg = bg)
    plot <- patchwork::patchworkGrob(converted)
    expect_length(raster_find_grobs(plot, "rastergrob"), 0L)
    withr::local_pdf(NULL)
    expect_no_error(grid::grid.draw(plot))
  }
})

test_that("Fixed physical raster tables need only the panel capture device", {
  skip_if_not_installed("ragg")
  gt <- gtable::gtable(grid::unit(2, "in"), grid::unit(1.5, "in"))
  gt <- gtable::gtable_add_grob(gt, grid::grobTree(grid::rectGrob()), 1, 1, name = "panel", clip = "on")
  draw <- function() fmt_raster(gt, method = "ragg", dpi = 40, units = "in")
  image <- function(p) raster_find_grobs(patchwork::patchworkGrob(p), "rastergrob")[[1L]]$raster
  want <- draw()
  prior <- grDevices::dev.cur()
  capture <- .agg_capture
  testthat::local_mocked_bindings(.agg_capture = function(width, height, units, res, background) {
    if (identical(units, "px") && res == 72) stop("opened a separate device to read fixed panel units")
    capture(width = width, height = height, units = units, res = res, background = background)
  }, .package = "UtilsR")
  out <- draw()
  expect_identical(grDevices::dev.cur(), prior)
  expect_identical(image(out), image(want))
  expect_identical(attr(out, "size"), attr(want, "size"))
})

test_that("Nested static image grobs reuse capture with identical pixels", {
  skip_if_not_installed("ragg")
  rect <- grid::rectGrob(width = .5, gp = grid::gpar(fill = "#AA002288", col = NA))
  line <- grid::segmentsGrob(x0 = .1, y0 = .2, x1 = .8, y1 = .8,
                             gp = grid::gpar(col = "navy", lwd = 2))
  label <- grid::textGrob("A", x = .6, y = .4)
  draw <- function(x) .fmt_raster_image(x, dpi = 56, width = 1.25, height = 1,
                                       units = "in", bg = "transparent")
  render <- function(p) raster_find_grobs(attr(p, "grobs")$full, "rastergrob")[[1L]]$raster
  wanted <- lapply(list(rect, line, label), function(g) render(draw(g)))
  old_device <- grDevices::dev.cur()
  n <- 0L
  capture <- .agg_capture
  testthat::local_mocked_bindings(.agg_capture = function(...) {
    n <<- n + 1L
    capture(...)
  }, .package = "UtilsR")
  actual <- draw(list(shape = rect, extra = list(line = line, label = label, empty = list())))
  expect_identical(n, 1L, info = "opened a capture for each static image")
  expect_identical(grDevices::dev.cur(), old_device)
  expect_named(actual, c("shape", "extra"))
  expect_named(actual$extra, c("line", "label", "empty"))
  expect_identical(actual$extra$empty, list())
  expect_identical(lapply(list(actual$shape, actual$extra$line, actual$extra$label), render), wanted)
  expect_identical(attr(actual$shape, "size"), list(width = 1.25, height = 1, units = "in"))
})

test_that("Static panel geometry runs reuse capture without changing pixels", {
  skip_if_not_installed("ragg")
  withr::local_pdf(NULL)
  prior <- grDevices::dev.cur()
  g <- grid::grobTree(
    grid::rectGrob(x = .35, width = .4, gp = grid::gpar(fill = "#44000088", col = NA)),
    grid::textGrob("In between", name = "middle"),
    grid::pointsGrob(x = .8, y = .3, gp = grid::gpar(col = "blue")))
  run <- function(fn) fn(g, 1.25, 1, 48, "in", "transparent")
  rasters <- function(x) unname(lapply(raster_find_grobs(x, "rastergrob"), function(g) g$raster))
  reference <- .rasterize_panel_grob
  environment(reference) <- list2env(list(.is_native_raster_leaf = function(g) FALSE),
                                    parent = environment(reference))
  expected <- rasters(run(reference))
  n <- 0L
  capture <- .agg_capture
  testthat::local_mocked_bindings(.agg_capture = function(...) {
    n <<- n + 1L
    capture(...)
  }, .package = "UtilsR")
  result <- run(.rasterize_panel_grob)
  expect_identical(n, 1L, info = "opened multiple devices for static panel geometry")
  expect_identical(rasters(result), expected)
  expect_identical(result$children[[2L]]$label, "In between")
  expect_identical(grDevices::dev.cur(), prior)
})

test_that("Repeated raster layout spans preserve their named physical widths", {
  withr::local_pdf(NULL, width = 5, height = 5)
  grid::grid.newpage()
  n <- 18L
  gt <- gtable::gtable(grid::unit(c(1, 2), "null"), grid::unit(rep(1, n), "null"), respect = TRUE)
  gt <- gtable::gtable_add_grob(gt, rep(list(grid::rectGrob()), n), t = seq_len(n),
                                l = 1L, r = 2L, name = paste0("panel-", seq_len(n)))
  positions <- stats::setNames(seq_len(n), gt$layout$name)
  run <- function() .resolve_panel_size(gt, positions, "width", NULL, "in")
  expected <- run()
  count <- 0L
  convert <- grid::convertWidth
  testthat::local_mocked_bindings(convertWidth = function(...) {
    count <<- count + 1L
    convert(...)
  }, .package = "grid")
  expect_identical(run(), expected)
  expect_identical(count, 1L, info = "remeasured an identical native panel span")
})

test_that("Integral raster cells resolve varying spans with exact totals", {
  n <- 80L
  cells <- rep(c(1, 5, 2, 3), n / 4L)
  tbl <- gtable::gtable(widths = grid::unit(cells, "cm"), heights = grid::unit(1, "cm"))
  left <- seq_len(n - 10L)
  right <- left + 10L
  tbl <- gtable::gtable_add_grob(tbl, rep(list(grid::rectGrob()), length(left)), t = 1L,
                                  l = left, r = right, name = "panel")
  fn <- .resolve_panel_size
  environment(fn) <- list2env(list(sum = function(...) {
    if (identical(as.list(substitute(list(...)))[[2L]], quote(cell_sizes[from[i]:to[i]])))
      stop("summed each distinct integral raster span")
    base::sum(...)
  }), parent = environment(fn))
  expected <- vapply(left, function(i) sum(cells[i:(i + 10L)]), numeric(1L))
  expect_identical(fn(tbl, left, "width", NULL, "cm", cells), expected)
})

test_that("Repeated raster viewport spans share measurement across layout rows", {
  grDevices::pdf(NULL)
  withr::defer(grDevices::dev.off())
  count <- 0L
  convert <- grid::convertWidth
  fn <- .resolve_panel_size
  tbl <- gtable::gtable(widths = grid::unit(c(1, 4, 2), "null"), heights = grid::unit(c(2, 3), "null"))
  tbl <- gtable::gtable_add_grob(tbl, rep(list(grid::rectGrob()), 32L), name = "panel",
                                  t = rep(1:2, 16L), l = rep(c(1L, 2L), each = 16L),
                                  r = rep(c(2L, 3L), each = 16L))
  pos <- setNames(seq_len(32L), paste0("span", seq_len(32L)))
  want <- fn(tbl, pos, "width", NULL, "cm")
  local_mocked_bindings(convertWidth = function(...) {
    count <<- count + 1L
    if (count > 2L) stop("measured a repeated raster viewport position")
    convert(...)
  }, .package = "grid")
  expect_identical(fn(tbl, pos, "width", NULL, "cm"), want)
  expect_identical(count, 2L)
})

test_that("Repeated raster requests update a shared spanning panel layout once", {
  gt <- gtable::gtable(grid::unit(rep(1, 3L), "cm"), grid::unit(rep(1, 8L), "cm"))
  gt <- gtable::gtable_add_grob(gt, rep(list(grid::rectGrob()), 8L), t = 1:8, l = 1L, r = 3L,
                                 name = "panel", clip = "on")
  f <- .fmt_raster_ragg
  environment(f) <- list2env(list(seq_along = function(x) {
    if (identical(substitute(x), quote(indices)) &&
        exists("assigned", envir = parent.frame(), inherits = FALSE))
      stop("wrote the repeated raster panel span")
    base::seq_along(x)
  }), parent = environment(f))
  apply_width <- function(fn) fn(gt, dpi = 32, width = 1.5, height = NULL, units = "cm",
                                 bg = "transparent")
  observed <- apply_width(f)
  expected <- apply_width(.fmt_raster_ragg)
  expect_identical(attr(observed, "size"), attr(expected, "size"))
  expect_identical(attr(observed, "size")$width, 1.5)
})

test_that("Split geometry raster runs keep native child lists and exact pixels", {
  skip_if_not_installed("ragg")
  panel <- grid::grobTree(
    grid::rectGrob(x = .23, width = .4, name = "box-first", gp = grid::gpar(fill = "navy")),
    grid::textGrob("a", name = "label-between"),
    grid::circleGrob(x = .75, r = .14, name = "circle-last", gp = grid::gpar(fill = "tomato"))
  )
  f <- .rasterize_panel_grob
  environment(f) <- list2env(list(do.call = function(what, args, ...) {
    if (identical(substitute(args), quote(g$children[indices])))
      stop("revalidated an existing grid child list")
    base::do.call(what, args, ...)
  }), parent = environment(f))
  draw <- function(fn) fn(panel, 1, 1, 40, "in", "transparent")
  compact <- function(g) lapply(g$children, function(child) {
    if (inherits(child, "rastergrob")) return(child$raster)
    child$label
  })
  expect_identical(unname(compact(draw(f))), unname(compact(draw(.rasterize_panel_grob))))
})

test_that("Inherited raster panel clipping preserves geometry past the child viewport", {
  skip_if_not_installed("ragg")
  make <- function(clip) {
    gt <- gtable::gtable(grid::unit(1, "in"), grid::unit(1, "in"))
    panel <- grid::grobTree(grid::rectGrob(width = 1.5, height = .7,
                                         gp = grid::gpar(fill = "red", col = NA)),
                           vp = grid::viewport(width = .5, height = .5, clip = clip))
    gtable::gtable_add_grob(gt, panel, t = 1L, l = 1L, clip = "on", name = "panel")
  }
  draw <- function(g) {
    capture <- ragg::agg_capture(width = 100, height = 100, units = "px", res = 100,
                                  background = "transparent")
    on.exit(grDevices::dev.off(), add = TRUE)
    grid::grid.draw(g)
    pixels <- capture(native = TRUE)
    red <- bitwAnd(pixels[50L, ], 255L) > 240L &
      bitwAnd(bitwShiftR(pixels[50L, ], 8L), 255L) < 10L
    sum(red)
  }
  for (clip in c("inherit", "on")) {
    input <- make(clip)
    converted <- patchwork::patchworkGrob(fmt_raster(input, method = "ragg", dpi = 100))
    expect_equal(draw(converted), draw(input))
    expect_length(raster_find_grobs(converted, "rastergrob"), as.integer(clip == "on"))
  }
})

test_that("Nested raster panel grobs keep named viewport dependencies", {
  skip_if_not_installed("ragg")
  for (vp in list(grid::vpPath("mark"), grid::vpStack(grid::vpPath("mark"), grid::viewport(width = .5)))) {
    panel <- grid::grobTree(
      grid::textGrob("A", vp = grid::viewport(name = "mark", width = .5, height = .5), name = "label_A"),
      grid::grobTree(grid::grobTree(grid::rectGrob(vp = vp, name = "draw_rect")))
    )
    gt <- gtable::gtable(grid::unit(1, "in"), grid::unit(1, "in"))
    gt <- gtable::gtable_add_grob(gt, panel, 1, 1, name = "panel", clip = "on")
    for (bg in c("transparent", "navy")) {
      converted <- patchwork::patchworkGrob(fmt_raster(gt, method = "ragg", dpi = 40, bg = bg))
      expect_length(raster_find_grobs(converted, "rastergrob"), 0L)
      withr::local_pdf(NULL)
      expect_no_error(grid::grid.draw(converted))
    }
  }
})

test_that("Stacked panel viewports retain their geometry without a false clipping warning", {
  skip_if_not_installed("ragg")
  vp <- grid::vpStack(grid::viewport(width = .8), grid::viewport(height = .6))
  panel <- grid::grobTree(grid::circleGrob(r = .3), vp = vp)
  gt <- gtable::gtable(grid::unit(1, "in"), grid::unit(1, "in"))
  gt <- gtable::gtable_add_grob(gt, panel, 1L, 1L, name = "panel", clip = "on")
  expect_no_warning(out <- fmt_raster(gt, method = "ragg", dpi = 40))
  built <- patchwork::patchworkGrob(out)
  expect_length(raster_find_grobs(built, "rastergrob"), 0L)
  withr::local_pdf(NULL)
  expect_no_error(grid::grid.draw(built))
})

test_that("Fixed raster layout widths are reused in the requested unit", {
  skip_if_not_installed("ragg")
  widths <- c(.31, 1.43, .27)
  gt <- gtable::gtable(grid::unit(widths, "in"), grid::unit(1.2, "in"))
  gt <- gtable::gtable_add_grob(gt, grid::grobTree(grid::pointsGrob(.5, .5)),
    t = 1L, l = 2L, name = "panel", clip = "on")
  expected <- fmt_raster(gt, method = "ragg", dpi = 60)
  unit <- grid::unit
  local_mocked_bindings(unit = function(x, units, ...) {
    if (identical(x, widths) && units %in% c("in", "inches")) stop("recreated fixed raster layout widths")
    unit(x, units, ...)
  }, .package = "grid")
  got <- fmt_raster(gt, method = "ragg", dpi = 60)
  expect_identical(got$widths, expected$widths)
  expect_identical(got$heights, expected$heights)
  expect_identical(raster_find_grobs(got, "rastergrob")[[1L]]$raster,
                   raster_find_grobs(expected, "rastergrob")[[1L]]$raster)
})

test_that("Raster panel measurements can group single cells by one coordinate", {
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  g <- gtable::gtable(widths = grid::unit(c(2, 3), "cm"), heights = grid::unit(rep(1, 10L), "cm"))
  cols <- rep(1:2, 10L)
  g$layout <- data.frame(t = rep(seq_len(10L), each = 2L), b = rep(seq_len(10L), each = 2L),
                         l = cols, r = cols)
  native <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && identical(names(x), c("first", "last"))) stop("hashed coincident panel cell coordinates")
    native(x, ...)
  }, .package = "vctrs")
  expect_equal(.resolve_panel_size(g, seq_along(cols), "width", NULL, "cm"), rep(c(2, 3), 10L))
})

test_that("All raster panels reuse the full layout position vectors", {
  n <- 36L
  table <- list(layout = data.frame(l = seq_len(n), r = seq_len(n), t = 1L, b = 1L))
  fn <- .resolve_panel_size
  environment(fn) <- list2env(list(`[` = function(x, ...) {
    if (identical(substitute(list(...))[[2L]], quote(panel_index)))
      stop("copied all raster layout coordinates")
    base::`[`(x, ...)
  }), parent = environment(fn))
  sizes <- seq_len(n) / 12
  expect_identical(fn(table, seq_len(n), "width", NULL, "in", sizes), sizes)
  expect_identical(fn(table, seq_len(n), "height", NULL, "in", 1), rep(1, n))
})

test_that("Custom raster panel drawing preserves semi-transparent pixels exactly", {
  skip_if_not_installed("ragg")
  class_name <- "UtilsRTestShadedPanel"
  register <- get("registerS3method", envir = baseenv())
  methods <- get(".__S3MethodsTable__.", envir = asNamespace("grid"))
  method <- paste("drawDetails", class_name, sep = ".")
  previous <- get0(method, envir = methods, inherits = FALSE)
  withr::defer({
    if (is.null(previous)) rm(list = method, envir = methods) else assign(method, previous, envir = methods)
  })
  register("drawDetails", class_name, function(x, recording) {
    grid::grid.draw(grid::rectGrob(gp = grid::gpar(fill = "#FF000080", col = NA)),
                    recording = FALSE)
  }, envir = asNamespace("grid"))
  panel <- grid::gTree(children = grid::gList(grid::circleGrob(
    x = .7, y = .7, r = .2, gp = grid::gpar(fill = "royalblue", col = NA)
  )), cl = class_name)
  capture <- function(g) {
    snapshot <- ragg::agg_capture(width = 100, height = 100, units = "px", res = 100,
                                  background = "transparent")
    on.exit(grDevices::dev.off(), add = TRUE)
    grid::grid.draw(g)
    snapshot(native = TRUE)
  }
  actual <- .rasterize_panel_grob(panel, 1, 1, 100, "in", "transparent")
  expect_identical(capture(actual), capture(panel))
  with_bg <- .rasterize_panel_grob(panel, 1, 1, 100, "in", "white")
  backed <- grid::grobTree(grid::rectGrob(gp = grid::gpar(fill = "white", col = NA)), panel)
  expect_identical(capture(with_bg), capture(backed))
})

test_that("Raster panels preserve per-child alpha under a real grid mask", {
  skip_if_not_installed("ragg")
  capture <- function(g) {
    pixels <- ragg::agg_capture(width = 100, height = 100, units = "px", res = 100,
                                background = "transparent")
    on.exit(grDevices::dev.off(), add = TRUE)
    grid::grid.draw(g)
    pixels(native = TRUE)
  }
  rect <- grid::rectGrob(gp = grid::gpar(fill = "red", col = NA))
  mask <- grid::rectGrob(gp = grid::gpar(fill = "#FFFFFF80", col = NA))
  panel <- grid::grobTree(rect, rect, vp = grid::viewport(mask = mask))
  expected <- capture(panel)
  actual <- capture(.rasterize_panel_grob(panel, 1, 1, 100, "in", "transparent"))
  expect_identical(actual, expected)
})

test_that("Grid clip paths preserve clipped pixels without an unclipped-panel warning", {
  skip_if_not_installed("ragg")
  make <- function(clip) {
    table <- gtable::gtable(grid::unit(1, "in"), grid::unit(1, "in"))
    rect <- grid::rectGrob(gp = grid::gpar(fill = "red", col = NA))
    panel <- grid::grobTree(rect, vp = grid::viewport(clip = clip))
    gtable::gtable_add_grob(table, panel, 1L, 1L, clip = "on", name = "panel")
  }
  capture <- function(g) {
    grab <- ragg::agg_capture(width = 100, height = 100, units = "px", res = 100,
                              background = "white")
    on.exit(grDevices::dev.off(), add = TRUE)
    grid::grid.draw(patchwork::patchworkGrob(g))
    grab(native = TRUE)
  }
  panel <- make(grid::circleGrob(r = .3))
  expect_no_warning(actual <- fmt_raster(panel, method = "ragg", dpi = 100))
  expect_identical(capture(actual), capture(patchwork::wrap_plots(panel)))
  expect_warning(fmt_raster(make("off"), method = "ragg", dpi = 100),
                 "Panels with clipping disabled")
})

test_that("Full raster viewport measurements reuse their layout endpoints", {
  withr::local_pdf(NULL)
  n <- 24L
  g <- gtable::gtable(grid::unit(rep(1, n), "cm"), grid::unit(1, "cm"))
  for (i in seq_len(n))
    g <- gtable::gtable_add_grob(g, grid::rectGrob(), 1L, i)
  f <- .resolve_panel_size
  environment(f) <- list2env(list(`[` = function(x, ...) {
    expr <- substitute(list(...))
    if (length(expr) > 1L && identical(expr[[2L]], quote(panel_index)))
      stop("copied the complete raster viewport coordinates")
    base::`[`(x, ...)
  }), parent = environment(f))
  expect_equal(f(g, seq_len(n), "width", NULL, "cm"), rep(1, n))
  expect_identical(f(g, seq_len(n), "height", NULL, "cm"),
                   .resolve_panel_size(g, seq_len(n), "height", NULL, "cm"))
})

test_that("Raster measurements group shared ending columns without a coordinate frame", {
  gt <- gtable::gtable(widths = grid::unit(1:3, "cm"), heights = grid::unit(1, "cm"))
  g <- rep(list(grid::rectGrob()), 20)
  starts <- rep(c(2L, 1L), 10)
  gt <- gtable::gtable_add_grob(gt, g, t = 1L, l = starts, r = 3L)
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off())
  original <- vctrs::new_data_frame
  local_mocked_bindings(new_data_frame = function(x, ...) {
    if (identical(names(x), c("first", "last"))) stop("built a raster frame for a shared end cell")
    original(x, ...)
  }, .package = "vctrs")
  expect_equal(.resolve_panel_size(gt, seq_along(g), "width", NULL, "cm"),
               rep(c(5, 6), 10))
})

test_that("Fully spanning raster panels do not copy unused single-cell sizes", {
  bounds <- data.frame(l = 1:8, r = 2:9, t = 1L, b = 1L)
  fixed <- list(layout = bounds)
  values <- c(.4,.7,.8,.9,1,1.03,1.15,2,3)
  f <- .resolve_panel_size
  environment(f) <- list2env(list(`[` = function(x, i, ...) {
    if (identical(substitute(x), quote(cell_sizes)) && identical(substitute(i), quote(from)))
      stop("copied unused single-cell sizes")
    base::`[`(x, i, ...)
  }), parent = environment(f))
  expected <- vapply(seq_len(8L), function(i) sum(values[i:(i + 1L)]), numeric(1))
  expect_identical(f(fixed, 1:8, "width", NULL, "in", values), expected)
})

test_that("Sparse panel size requests never build the full layout row sequence", {
  n <- 5000L
  gt <- list(layout = data.frame(l = rep(1L, n), r = rep(3L, n)))
  f <- .resolve_panel_size
  environment(f) <- list2env(list(seq_len = function(length.out) {
    if (length.out == n) stop("built all layout indices for a sparse raster selection")
    base::seq_len(length.out)
  }), parent = environment(f))
  rows <- c(1200L, 3700L)
  expect_identical(f(gt, rows, "width", NULL, "in", c(.5, 2, 1.5)), c(4, 4))
  expect_identical(f(gt, rows, "width", 2, "in", NULL), c(2, 2))
})

test_that("A repeated nested raster table reuses the same panel plan", {
  skip_if_not_installed("ragg")
  child <- gtable::gtable(widths = grid::unit(.5, "in"), heights = grid::unit(.5, "in"))
  child <- gtable::gtable_add_grob(child, grid::rectGrob(), 1L, 1L, name = "panel")
  parent <- gtable::gtable(widths = grid::unit(c(.5, .5), "in"), heights = grid::unit(.5, "in"))
  parent <- gtable::gtable_add_grob(parent, list(child, child), 1L, 1:2, name = c("left", "right"))
  f <- .fmt_raster_ragg
  visits <- 0L
  environment(f) <- list2env(list(grep = function(pattern, x, ...) {
    if (identical(x, child$layout$name)) {
      visits <<- visits + 1L
      if (visits > 1L) stop("planned the same nested raster panels twice")
    }
    base::grep(pattern, x, ...)
  }), parent = environment(f))
  out <- f(parent, dpi = 20, width = NULL, height = NULL, units = "in", bg = "transparent")
  expect_identical(visits, 1L)
  expect_s3_class(out, "patchwork")
  expect_true(all(parent$layout$name %in% patchwork::patchworkGrob(out)$grobs[[1L]]$layout$name) ||
                length(patchwork::patchworkGrob(out)$grobs) > 0L)
})

test_that("Raster leaf detection stops at the first compound unit", {
  simple <- grid::rectGrob()
  compound <- grid::rectGrob(x = grid::unit(1, "npc") + grid::unit(1, "mm"))
  compound$sentinel <- structure(list(), class = "after_compound")
  fn <- .is_native_raster_leaf
  environment(fn) <- list2env(list(inherits = function(x, ...) {
    if (identical(class(x), "after_compound")) stop("inspected fields after a compound unit")
    base::inherits(x, ...)
  }), parent = environment(fn))
  expect_true(fn(simple))
  expect_false(fn(compound))
})

test_that("Reversed panel span starts need no grouping keys", {
  n <- 60L
  first <- seq.int(n, 1L)
  cells <- seq_len(n + 2L) / 7
  tab <- list(layout = data.frame(l = first, r = first + 2L))
  expected <- vapply(first, function(i) sum(cells[i:(i + 2L)]), numeric(1L))
  local_mocked_bindings(vec_group_id = function(...) stop("grouped distinct reversed spans"),
                        .package = "vctrs")
  expect_identical(.resolve_panel_size(tab, seq_len(n), "width", NULL, "in", cells), expected)
})

test_that("Viewport references stop raster inspection before later grobs", {
  named <- grid::textGrob("label", vp = grid::vpPath("outer", "inner"))
  later <- grid::rectGrob()
  class(later) <- c("later_grob", class(later))
  child <- grid::grobTree(named, later)
  g <- grid::grobTree(child)
  fn <- .rasterize_panel_grob
  environment(fn) <- list2env(list(inherits = function(x, ...) {
    if (identical(class(x)[1L], "later_grob")) stop("inspected a later grob after a viewport reference")
    base::inherits(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(g, 1, 1, 72, "in", "transparent"), g)
})

test_that("One nested raster table needs no prefix vector", {
  skip_if_not_installed("ragg")
  rect <- grid::rectGrob(gp = grid::gpar(fill = "black"))
  inner <- gtable::gtable(grid::unit(1, "inches"), grid::unit(1, "inches"))
  inner <- gtable::gtable_add_grob(inner, rect, t = 1L, l = 1L, name = "panel", clip = "on")
  outer <- gtable::gtable(grid::unit(rep(1, 3L), "inches"), grid::unit(1, "inches"))
  outer <- gtable::gtable_add_grob(outer, list(rect, inner, rect), t = 1L, l = 1:3,
    name = c("panel-1", "nested", "panel-2"), clip = "on")
  f <- .fmt_raster_ragg
  environment(f) <- list2env(list(cumsum = function(x) {
    if (identical(substitute(x), quote(c(0L, sizes))) || identical(substitute(x), quote(counts)))
      stop("built raster prefixes for one nested table")
    base::cumsum(x)
  }), parent = environment(f))
  result <- f(outer, 20, c(.5, .6, .7), .5, "in", "white")
  rasters <- raster_find_grobs(patchwork::patchworkGrob(result), "rastergrob")
  expect_identical(unname(lapply(rasters, function(g) dim(g[["raster"]]))),
                   list(c(10L, 10L), c(10L, 12L), c(10L, 14L)))
})

test_that("Active raster leaves validate their shared device once", {
  skip_if_not_installed("ggrastr")
  p <- ggplot2::ggplot(data.frame(x = 1:4), ggplot2::aes(x, x)) + ggplot2::geom_point()
  plots <- list(first = p, second = p + ggplot2::labs(title = "other"))
  f <- .fmt_raster_ggrastr
  checked <- 0L
  environment(f) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(dev))) checked <<- checked + 1L
    base::is.na(x)
  }), parent = environment(f))
  out <- f(plots, 72, "ragg")
  expect_identical(names(out), names(plots))
  expect_equal(lapply(out, function(g) ggplot2::ggplot_build(g)[["data"]]),
               lapply(plots, function(g) ggplot2::ggplot_build(g)[["data"]]))
  expect_identical(checked, 1L)
})

test_that("Different raster span endpoints skip uniform span scans", {

  n <- 1200L
  gt <- list(layout = data.frame(l = seq_len(n), r = seq_len(n) + 1L))
  cells <- seq_len(n + 1L) / 100
  f <- .resolve_panel_size
  environment(f) <- list2env(list(min = function(x, ...) {
    if (identical(substitute(x), quote(from)) && length(x) == n)
      stop("scanned all already distinct raster span starts")
    base::min(x, ...)
  }), parent = environment(f))
  expect_identical(f(gt, seq_len(n), "width", NULL, "in", cells),
                   .resolve_panel_size(gt, seq_len(n), "width", NULL, "in", cells))

})

test_that("Integral raster cells share layout dimension bounds", {

  n <- 120L
  gt <- list(layout = data.frame(l = seq_len(n), r = seq_len(n) + 1L))
  cells <- rep(c(2L, 1L, 3L, 4L), length.out = n + 1L)
  lower_reads <- 0L
  f <- .resolve_panel_size
  environment(f) <- list2env(list(min = function(x, ...) {
    if (identical(substitute(x), quote(cell_sizes))) lower_reads <<- lower_reads + 1L
    base::min(x, ...)
  }), parent = environment(f))
  expect_identical(f(gt, seq_len(n), "width", NULL, "in", cells),
                   as.double(cells[seq_len(n)] + cells[seq_len(n) + 1L]))
  expect_identical(lower_reads, 1L)

})

test_that("Increasing raster span ends with a fixed start need no groups", {
  ends <- seq.int(2L, 161L)
  indices <- seq_along(ends)
  tab <- list(layout = data.frame(l = 1L, r = ends))
  cells <- seq_len(max(ends))
  reference <- vapply(ends, function(last) sum(cells[seq_len(last)]), numeric(1L))
  original <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(x, ends)) stop("grouped ordered distinct raster span ends")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(.resolve_panel_size(tab, indices, "width", NULL, "in", cells), reference)
  tab$layout$r[length(ends)] <- ends[[length(ends) - 1L]]
  reference[length(ends)] <- reference[[length(ends) - 1L]]
  expect_identical(.resolve_panel_size(tab, indices, "width", NULL, "in", cells), reference)
})

test_that("Different raster width endpoints bypass the uniform request scan", {
  skip_if_not_installed("ragg")
  gt <- gtable::gtable(grid::unit(c(1, 1), "cm"), grid::unit(1, "cm"))
  gt <- gtable::gtable_add_grob(gt, rep(list(grid::rectGrob()), 2L),
                                t = 1L, l = 1:2, name = c("panel-1", "panel-2"), clip = "on")
  f <- .fmt_raster_ragg
  environment(f) <- list2env(list(min = function(x, ...) {
    if (identical(substitute(x), quote(requested))) stop("performed redundant work")
    base::min(x, ...)
  }), parent = environment(f))
  run <- function(fn) fn(gt, dpi = 32, width = c(1.1, 1.3), height = NULL, units = "cm", bg = "transparent")
  expect_identical(attr(run(f), "size"), attr(run(.fmt_raster_ragg), "size"))
})

test_that("Nonuniform spanning raster panels avoid a uniform span scan", {
  skip_if_not_installed("ragg")
  gt <- gtable::gtable(grid::unit(rep(1, 4L), "cm"), grid::unit(rep(1, 8L), "cm"))
  gt <- gtable::gtable_add_grob(gt, rep(list(grid::rectGrob()), 8L), t = seq_len(8L),
    l = rep(c(1L, 3L), 4L), r = rep(c(2L, 4L), 4L), name = paste0("panel-", seq_len(8L)), clip = "on")
  f <- .fmt_raster_ragg
  environment(f) <- list2env(list(min = function(x, ...) {
    if (identical(substitute(x), quote(from)) && length(x) == 8L) stop("performed redundant work")
    base::min(x, ...)
  }), parent = environment(f))
  run <- function(fn) fn(gt, dpi = 32, width = 1.4, height = 1, units = "cm", bg = "transparent")
  expect_identical(attr(run(f), "size"), attr(run(.fmt_raster_ragg), "size"))
})

test_that("An entirely spanning raster layout reuses both endpoint vectors", {
  f <- .resolve_panel_size
  environment(f) <- list2env(list("[" = function(x, ...) {
    if (identical(substitute(x), quote(to)) && identical(substitute(list(...))[[2L]], quote(spanning))) stop("performed redundant work")
    base::"["(x, ...)
  }), parent = environment(f))
  n <- 40L
  gt <- gtable::gtable(widths = grid::unit(rep(1, 8L), "in"), heights = grid::unit(1, "in"))
  gt$layout <- data.frame(l = rep(c(1L, 2L), n/2L), r = rep(c(3L, 6L), n/2L))
  cells <- c(1, 3, 1, 4, 2, 3, 1, 3)
  expected <- rep(c(5, 13), n/2L)
  expect_identical(unname(f(gt, seq_len(n), "width", NULL, "in", cell_sizes = cells)), expected)
})

test_that("A text-only raster panel determines its output path from one scan", {

  f <- .rasterize_panel_grob
  passes <- 0L
  environment(f) <- list2env(list(all = function(x, ...) {
    if (identical(substitute(x), quote(vector_children))) passes <<- passes + 1L
    base::all(x, ...)
  }), parent = environment(f))
  g <- grid::grobTree(grid::textGrob("one"), grid::textGrob("two"))
  expect_identical(f(g, 2, 2, 100, "in", "transparent"), g)
  expect_identical(passes, 1L)
})

test_that("Integral native raster cells need no truncation scan", {
  f <- .resolve_panel_size
  environment(f) <- list2env(list("trunc" = function(x, ...) {
    if (identical(substitute(x), quote(cell_sizes))) stop("performed redundant work")
    base::"trunc"(x, ...)
  }), parent = environment(f))
  n <- 44L
  table <- list(layout = data.frame(l = seq_len(n), r = seq_len(n) + 1L))
  cells <- rep(c(1L, 2L, 4L), length.out = n + 1L)
  expect_identical(f(table, seq_len(n), "width", NULL, "in", cells),
                   .resolve_panel_size(table, seq_len(n), "width", NULL, "in", cells))
})

test_that("Opposite raster spans with unique starts need no viewport grouping", {

  n <- 32L
  gt <- gtable::gtable(grid::unit(rep(1, n), "cm"), grid::unit(1, "cm"))
  gt$layout <- data.frame(l = n:1, r = n:1, t = 1L, b = 1L)
  smaller <- .resolve_panel_size(gt, seq_len(n), "width", NULL, "cm")
  original <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (length(x) == n) stop("performed redundant work")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(.resolve_panel_size(gt, seq_len(n), "width", NULL, "cm"), smaller)
})

test_that("Unequal sample endpoints bypass tests for constant raster spans", {
  f <- .resolve_panel_size
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(first_cells)) || identical(substitute(x), quote(last_cells))) stop("performed redundant work")
    base::"min"(x, ...)
  }), parent = environment(f))
  starts <- rep(c(2L, 3L, 4L, 5L), 10L)
  table <- list(layout = data.frame(l = starts, r = starts + 4L))
  cells <- c(1, 2.5, 3, 4, 5, 6, 7.5, 8, 9)
  expect_identical(f(table, seq_along(starts), "width", NULL, "in", cells),
                   .resolve_panel_size(table, seq_along(starts), "width", NULL, "in", cells))
})

test_that("Integer cell widths cannot overflow the raster prefix safety bound", {
  n <- 430L
  start <- seq_len(n)
  end <- start + 1L
  cells <- rep(c(10000000L, 20000000L), length.out = n + 1L)
  table <- list(layout = data.frame(l = start, r = end))
  expected <- vapply(start, function(i) as.double(sum(cells[i:end[i]])), numeric(1L))
  expect_identical(.resolve_panel_size(table, start, "width", NULL, "in", cells), expected)
})

test_that("Unordered spanning raster starts need only a short descending probe", {
  n <- 1320L
  starts <- c(n, seq_len(n - 2L) + 1L, 1L)
  cells <- rep(c(1L, 2L, 4L), length.out = n + 2L)
  table <- list(layout = data.frame(l = starts, r = starts + 2L))
  f <- .resolve_panel_size
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(first_cells)) && length(x) == n) stop("performed redundant work")
    base::"-"(x, ...)
  }), parent = environment(f))
  expect_identical(f(table, seq_len(n), "width", NULL, "in", cells),
                   .resolve_panel_size(table, seq_len(n), "width", NULL, "in", cells))
})

test_that("Rule out distinct raster starts from equal extreme positions", {
  f <- .resolve_panel_size
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(first_cells))) stop("unnecessary is.unsorted call")
    base::`is.unsorted`(x, ...)
  }), parent = environment(f))
  left <- rep(1L, 48L)
  gt <- list(layout = data.frame(l = left, r = 2:49))
  cells <- rep(2, 50L)
  read <- function(fn) fn(gt, seq_along(left), "width", NULL, "in", cells)
  expect_identical(read(f), read(.resolve_panel_size))
})

test_that("Reuse the full raster span endpoints in exact panel sums", {
  f <- .resolve_panel_size
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if ((identical(substitute(x), quote(from)) || identical(substitute(x), quote(to))) && identical(substitute(i), quote(distinct))) stop("unnecessary [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  left <- seq_len(128L)
  gt <- list(layout = data.frame(l = left, r = left + 2L))
  cells <- rep(c(1L, 2L), 65L)
  read <- function(fn) fn(gt, seq_along(left), "width", NULL, "in", cells)
  expect_identical(read(f), read(.resolve_panel_size))
})

test_that("Check viewport endpoints before scanning for constant raster coordinates", {
  f <- .resolve_panel_size
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(first)) || identical(substitute(x), quote(last))) stop("unnecessary min call")
    base::`min`(x, ...)
  }), parent = environment(f))
  gt <- gtable::gtable(grid::unit(rep(1, 5), "cm"), grid::unit(1, "cm"))
  gt$layout <- data.frame(l = rep(c(1L, 2L), 10), r = rep(c(3L, 5L), 10), t = 1L, b = 1L)
  widths <- f(gt, 1:20, "width", NULL, "cm")
  expect_equal(widths, rep(c(3, 4), 10))
})

test_that("Use native child names directly for visible raster panels", {
  f <- .rasterize_panel_grob
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(child_names)) && identical(substitute(i), quote(ordered))) stop("unnecessary [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  g <- grid::grobTree(grid::textGrob("x", name = "title"), grid::textGrob("y", name = "axis"))
  expect_identical(f(g, 1, 1, 72, "in", "transparent"), g)
})

test_that("Omit text dispatch for panels containing only grid and border grobs", {
  f <- .rasterize_panel_grob
  environment(f) <- list2env(list("vapply" = function(x, ...) {
    if (identical(substitute(x), quote(ordered[other]))) stop("unnecessary vapply call")
    base::`vapply`(x, ...)
  }), parent = environment(f))
  g <- grid::grobTree(grid::rectGrob(name = "grill.box"), grid::rectGrob(name = "panel.border.2"))
  expect_identical(f(g, 2, 2, 72, "in", "transparent"), g)
})

test_that("Identify split raster geometry runs from their sorted positions", {
  f <- .rasterize_panel_grob
  environment(f) <- list2env(list("range" = function(x, ...) {
    if (identical(substitute(x), quote(geometry))) stop("unnecessary range call")
    base::`range`(x, ...)
  }), parent = environment(f))
  skip_if_not_installed("ragg")
  g <- grid::grobTree(grid::rectGrob(name = "area"), grid::pointsGrob(.4, .6, name = "point"))
  z <- f(g, 1, 1, 40, "in", "transparent")
  expect_length(z$children, 1L)
  expect_equal(dim(z$children[[1L]]$children[[2L]]$raster), c(40L, 40L))
})

test_that("Hand complete raster output lists directly to grid", {
  f <- .rasterize_panel_grob
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(output))) stop("unnecessary [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  }), parent = environment(f))
  skip_if_not_installed("ragg")
  g <- grid::grobTree(grid::rectGrob(name = "cell"), grid::textGrob("abc", name = "caption"))
  z <- f(g, 1, 1, 50, "in", "transparent")
  expect_length(z$children, 2L)
  expect_identical(z$children[[2L]], g$children[[2L]])
})

test_that("Use a shared coordinate bound for uniform single-cell raster panels", {
  f <- .resolve_panel_size
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(to))) stop("unnecessary min call")
    base::`min`(x, ...)
  }), parent = environment(f))
  left <- rep(2L, 48L)
  gt <- list(layout = data.frame(l = left, r = left))
  cells <- c(1, 2, 3)
  read <- function(fn) fn(gt, seq_along(left), "width", NULL, "in", cells)
  expect_identical(read(f), read(.resolve_panel_size))
})
