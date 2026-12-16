butterfly_payload_plot <- function(include_payload, fill, type) {
  data <- data.frame(stat = "A", value = seq_len(12), group = rep(c("L", "R"), each = 6),
                     fill = rep(c("A", "B", "B", "C"), each = 3))
  if (include_payload) data$unused <- I(lapply(1:12, function(i) as.raw((seq_len(83334) + i) %% 256)))
  PlotButterfly2(data, stat.by = "stat", value.by = "value", group.by = "group", fill.by = fill, type = type)
}

butterfly_without_text_warning <- function(expr) {
  withCallingHandlers(expr, warning = function(warning) {
    if (startsWith(conditionMessage(warning), "Vectorized input to `element_text()`")) {
      invokeRestart("muffleWarning")
    }
  })
}

test_that("split butterfly fill mappings reject ambiguous keys and invalid colours", {
  d <- data.frame(stat = "A", value = 1:12, group = rep(c("L", "R"), each = 6), fill = rep(c("X", "Y"), 6))
  draw <- function(palette) butterfly_without_text_warning(PlotButterfly2(d,
    stat.by = "stat", value.by = "value", group.by = "group", fill.by = "fill", type = "box", palette = palette))
  for (bad in list(matrix(c("red", "blue")), c(X = "red", X = "blue", Y = "green"), "invalid-colour"))
    expect_error(draw(bad), "palette")
  colours <- c(Y = "#33669980", X = "red")
  p <- draw(colours)
  expect_setequal(ggplot2::ggplot_build(p[[1]])$data[[1]]$fill, unname(colours))
})

test_that("split butterfly point sizes and opacities validate only when drawn", {
  for (type in c("violin_box", "beeswarm_quasirandom"))
    for (arg in c("pt.size", "pt.alpha"))
      for (bad in list(-1, Inf, matrix(.5), structure(.5, class = "encoded"))) {
        args <- list(data = quote(stop("data evaluated")), type = type, add_point = TRUE,
                     stat.by = "stat", value.by = "value", group.by = "group")
        args[[arg]] <- bad
        expect_error(do.call("PlotButterfly2", args), arg, fixed = TRUE)
      }
  expect_error(PlotButterfly2(stop("data evaluated"), type = "violin", add_point = FALSE,
    stat.by = "stat", value.by = "value", group.by = "group",
    pt.size = stop("inactive"), pt.alpha = stop("inactive")), "data evaluated")
})

test_that("bar butterflies diagnose unsupported score-column storage", {
  for (bad in list(matrix(1:4, 4), as.list(1:4), 1:4 + 1i)) {
    d <- data.frame(stat = "A", fill = "F", group = rep(c("L", "R"), each = 2))
    d$value <- bad
    expect_error(PlotButterfly(d, stat.by = "stat", fill.by = "fill", value.by = "value",
      group.by = "group", base_size = stop("theme evaluated")), "value.*real vector")
  }
})

test_that("bar butterflies reject ambiguous data-frame columns", {
  d <- data.frame(stat = "A", fill = "F", value = 1:2, group = c("L", "R"),
    value = 3:4, check.names = FALSE)
  expect_error(PlotButterfly(d, stat.by = "stat", fill.by = "fill", value.by = "value",
    group.by = "group"), "unique.*column names")
})

test_that("PlotButterfly validates switches before reading input data", {
  for (arg in c("minmax", "add_box", "add_point"))
    for (bad in list(NA, 1, c(TRUE, FALSE), matrix(TRUE))) {
      args <- list(data = quote(stop("data evaluated")))
      args[[arg]] <- bad
      expect_error(do.call("PlotButterfly", args), arg)
    }
})

test_that("PlotButterfly validates required bar selectors individually", {
  data <- data.frame(stat = c("A", "A"), fill = "F", value = 1:2, group = c("L", "R"))
  for (arg in c("stat.by", "fill.by", "value.by", "group.by")) {
    for (bad in list(NULL, character(), c("stat", "fill"), NA_character_, matrix("stat"))) {
      args <- list(data = data, stat.by = "stat", fill.by = "fill", value.by = "value", group.by = "group")
      args[arg] <- list(bad)
      expect_error(do.call(PlotButterfly, args), arg)
    }
  }
})

test_that("PlotButterfly minmax retains entirely missing blocks without range warnings", {
  data <- data.frame(stat = rep(c("A", "B"), 2), fill = "F",
                     value = c(NA_real_, NA_real_, 1, 2), group = rep(c("L", "R"), each = 2))
  expect_no_warning(plot <- butterfly_without_text_warning(PlotButterfly(
    data, stat.by = "stat", fill.by = "fill", value.by = "value", group.by = "group", minmax = TRUE)))
  left <- ggplot2::ggplot_build(plot[[1]])$data[[1]]
  right <- ggplot2::ggplot_build(plot[[2]])$data[[1]]
  expect_equal(left$x, c(0, 0))
  expect_equal(sort(right$x), c(0, 1))
})

test_that("split butterfly geometry controls fail before data", {
  for (arg in c("alpha", "box.width", "dodge.width")) {
    args <- list(data = quote(stop("data evaluated")), stat.by = "stat", value.by = "value", group.by = "group")
    args[[arg]] <- NA_real_
    expect_error(do.call("PlotButterfly2", args), arg)
  }
  expect_error(PlotButterfly2(stop("data evaluated"), type = "beeswarm", cex = Inf,
    stat.by = "stat", value.by = "value", group.by = "group"), "cex")
})

test_that("split butterflies reject ambiguous source column names", {
  d <- data.frame(stat = "A", value = 1:4, group = rep(c("L", "R"), each = 2),
    value = 5:8, check.names = FALSE)
  expect_error(PlotButterfly2(d, stat.by = "stat", value.by = "value", group.by = "group"),
    "unique.*column names")
})

test_that("PlotButterfly2 validates used point overlays before reading data", {
  for (bad in list(NA, 1, c(TRUE, FALSE), matrix(TRUE)))
    expect_error(PlotButterfly2(stop("data evaluated"), stat.by = "stat", value.by = "value",
      group.by = "group", add_point = bad), "add_point")
})

test_that("beeswarm butterflies do not force unused overlay controls", {
  skip_if_not_installed("ggbeeswarm")
  d <- data.frame(stat = "A", value = 1:12, group = rep(c("L", "R"), each = 6), fill = "F")
  butterfly_without_text_warning(p <- PlotButterfly2(d, stat.by = "stat", value.by = "value",
    group.by = "group", fill.by = "fill", type = "beeswarm_quasirandom",
    add_point = stop("unused overlay evaluated")))
  expect_s3_class(p, "patchwork")
  expect_length(p, 2L)
})

test_that("PlotButterfly2 rejects malformed selectors and score storage before plotting", {
  for (arg in c("stat.by", "value.by", "group.by", "fill.by")) {
    for (bad in list(character(), c("stat", "fill"), NA_character_, matrix("stat"))) {
      args <- list(data = data.frame(stat = "A", value = 1:2, group = c("L", "R"), fill = "F"),
                   stat.by = "stat", value.by = "value", group.by = "group")
      args[arg] <- list(bad)
      expect_error(do.call(PlotButterfly2, args), arg)
    }
  }
  for (bad in list(matrix(1:4, 4), 1:4 + 1i, as.list(1:4))) {
    data <- data.frame(stat = "A", value = 1:4, group = rep(c("L", "R"), each = 2))
    data$value <- bad
    expect_error(PlotButterfly2(data, stat.by = "stat", value.by = "value", group.by = "group"), "value")
  }
})

test_that("PlotButterfly2 plots release unselected input payloads in both paths", {
  skip_if_not_installed("ggbeeswarm")
  files <- c(withr::local_tempfile(), withr::local_tempfile())
  for (settings in list(list(fill = "fill", type = "box"), list(fill = NULL, type = "box"),
                        list(fill = "fill", type = "beeswarm_quasirandom"))) {
    full <- suppressMessages(butterfly_payload_plot(TRUE, settings$fill, settings$type))
    selected <- suppressMessages(butterfly_payload_plot(FALSE, settings$fill, settings$type))
    for (i in 1:2) {
      expect_identical(ggplot2::ggplot_build(full[[i]])$data, ggplot2::ggplot_build(selected[[i]])$data)
    }
    saveRDS(full, files[1], compress = FALSE)
    saveRDS(selected, files[2], compress = FALSE)
    expect_lt(abs(diff(file.info(files)$size)), 65536)
  }
})

test_that("PlotButterfly2 shares observed shape mappings across beeswarm panels", {
  skip_if_not_installed("ggbeeswarm")
  data <- data.frame(stat = "S", value = seq_len(12) / 10, group = rep(c("L", "R"), each = 6),
                     fill = factor(rep(c("A", "B", "B", "C"), each = 3), levels = c("A", "unused", "B", "C")))
  for (type in c("beeswarm", "beeswarm_quasirandom")) {
    plot <- suppressMessages(PlotButterfly2(data, stat.by = "stat", value.by = "value", group.by = "group",
      fill.by = "fill", type = type, color_by = "logFC"))
    for (i in 1:2) {
      built <- ggplot2::ggplot_build(plot[[i]])
      expect_identical(built$plot$scales$get_scales("shape")$map("B"), 17)
      expect_equal(sum(!is.na(built$data[[1]]$shape)), 6)
    }
  }
})

test_that("PlotButterfly2 diagnoses shape capacity using observed categories", {
  skip_if_not_installed("ggbeeswarm")
  data <- data.frame(stat = "S", value = seq_len(30) / 10, group = rep(c("L", "R"), each = 15),
                     fill = factor(rep(rep(LETTERS[1:5], each = 3), 2)))
  expect_error(PlotButterfly2(data, stat.by = "stat", value.by = "value", group.by = "group",
    fill.by = "fill", type = "beeswarm_quasirandom", color_by = "logFC"), "at most 4 observed")
  data <- data[data$fill != "D", ]
  plot <- suppressMessages(PlotButterfly2(data, stat.by = "stat", value.by = "value", group.by = "group",
    fill.by = "fill", type = "beeswarm_quasirandom", color_by = "logFC"))
  for (i in 1:2) {
    built <- ggplot2::ggplot_build(plot[[i]])
    expect_identical(built$plot$scales$get_scales("shape")$map("E"), 18)
    expect_equal(sum(!is.na(built$data[[1]]$shape)), 12)
  }
})

test_that("PlotButterfly2 keeps category colours consistent across panels", {
  data <- data.frame(stat = "A", value = seq_len(12), group = rep(c("L", "R"), each = 6),
                     fill = rep(c("A", "B", "B", "C"), each = 3))
  original <- data
  for (palette in list(c("red", "green", "blue"), c("red", "green", "blue", "orange"))) {
    plot <- PlotButterfly2(data, stat.by = "stat", value.by = "value", group.by = "group",
                           fill.by = "fill", type = "box", palette = palette)
    for (i in 1:2) {
      scale <- ggplot2::ggplot_build(plot[[i]])$plot$scales$get_scales("fill")
      expect_identical(scale$map("B"), "green")
    }
  }
  expect_identical(data, original)
})

test_that("PlotButterfly2 shares the gradient range across panels", {
  skip_if_not_installed("ggbeeswarm")
  data <- data.frame(stat = "A", value = c(-1, -.5, 0, .3, .7, 1, -4, -2, 0, 1, 2, 4),
                     group = rep(c("L", "R"), each = 6))
  for (fill in list(NULL, "fill")) {
    data$fill <- rep(c("A", "B"), 6)
    plot <- suppressMessages(PlotButterfly2(data, stat.by = "stat", value.by = "value",
      group.by = "group", fill.by = fill, type = "beeswarm_quasirandom", color_by = "logFC"))
    scales <- lapply(1:2, function(i) ggplot2::ggplot_build(plot[[i]])$plot$scales$get_scales("colour"))
    expect_identical(scales[[1]]$map(1), scales[[2]]$map(1))
    expect_equal(scales[[1]]$get_limits(), c(-4, 4))
    expect_equal(scales[[2]]$get_limits(), c(-4, 4))
  }
})

test_that("PlotButterfly minmax scaling respects small and constant ranges", {
  for (values in list(c(1e-14, 2e-14, 3e-14), c(7, 7, 7), c(-1e308, 0, 1e308))) {
    data <- data.frame(stat = rep(letters[1:3], 2), fill = "F",
                       group = rep(c("L", "R"), each = 3), value = rep(values, 2))
    original <- data
    plot <- PlotButterfly(data, stat.by = "stat", fill.by = "fill", value.by = "value",
                          group.by = "group", minmax = TRUE)
    expected <- if (length(unique(values)) == 1) rep(0, 3) else c(0, 0.5, 1)
    for (i in 1:2) expect_equal(plot[[i]]$data$value, expected)
    expect_identical(data, original)
  }
})

test_that("PlotButterfly2 honours ungrouped chart type and violin scaling", {
  data <- data.frame(stat = "A", value = seq_len(12), group = rep(c("L", "R"), each = 6))
  expected <- list(box = "GeomBoxplot", violin = "GeomViolin",
                    violin_box = c("GeomViolin", "GeomBoxplot"))
  for (type in names(expected)) {
    plot <- PlotButterfly2(data, stat.by = "stat", value.by = "value", group.by = "group",
                           type = type, violin.scale = "count")
    for (i in 1:2) {
      layers <- plot[[i]]$layers
      expect_identical(unname(vapply(layers, function(layer) class(layer$geom)[1], "")), expected[[type]])
      for (layer in layers) {
        if (inherits(layer$geom, "GeomViolin")) expect_identical(layer$stat_params$scale, "count")
      }
    }
  }
})

test_that("PlotButterfly2 saves the requested ungrouped chart type", {
  data <- data.frame(stat = "A", value = seq_len(12), group = rep(c("L", "R"), each = 6))
  saved <- NULL
  calls <- 0L
  original <- ggplot2::ggsave
  testthat::local_mocked_bindings(ggsave = function(filename, plot, ...) {
    saved <<- plot
    calls <<- calls + 1L
    original(filename, plot, ...)
  }, .package = "ggplot2")
  file <- withr::local_tempfile(fileext = ".pdf")
  plot <- suppressMessages(PlotButterfly2(data, stat.by = "stat", value.by = "value",
    group.by = "group", type = "box", filename = file, width = 5, height = 4))
  expect_identical(calls, 1L)
  expect_gt(file.info(file)$size, 0)
  for (i in 1:2) {
    expect_identical(class(saved[[i]]$layers[[1]]$geom)[1], "GeomBoxplot")
    expect_identical(length(saved[[i]]$layers), length(plot[[i]]$layers))
  }
})

test_that("PlotButterfly preserves named bar palettes in both panels", {
  data <- expand.grid(stat = "S", fill = c("A", "B"), group = c("L", "R"))
  data$value <- seq_len(nrow(data))
  plot <- PlotButterfly(data, stat.by = "stat", fill.by = "fill",
    value.by = "value", group.by = "group", palette = c(B = "blue", A = "red"))
  for (i in 1:2) {
    built <- ggplot2::ggplot_build(plot[[i]])
    expect_identical(built$plot$scales$get_scales("fill")$map(c("A", "B")), c("red", "blue"))
    expect_identical(built$data[[1]]$fill, c("red", "blue"))
  }
})

test_that("PlotButterfly2 preserves named fill palettes in both panels", {
  data <- expand.grid(value = seq_len(4), fill = c("A", "B"), group = c("L", "R"))
  data$stat <- "S"
  plot <- PlotButterfly2(data, stat.by = "stat", fill.by = "fill",
    value.by = "value", group.by = "group", type = "box",
    palette = c(B = "blue", A = "red"))
  for (i in 1:2) {
    built <- ggplot2::ggplot_build(plot[[i]])
    expect_identical(built$plot$scales$get_scales("fill")$map(c("A", "B")), c("red", "blue"))
    expect_identical(built$data[[1]]$fill, c("red", "blue"))
  }
})

test_that("PlotButterfly keeps named violin colours when variables are reordered", {
  left <- data.frame(A = seq_len(6), B = 11:16)
  right <- left[, c("B", "A")]
  for (order in list(c("B", "A"), "up", "down")) {
    plot <- butterfly_without_text_warning(PlotButterfly(type = "violin",
      data.left = left, data.right = right, levels = order,
      palette = c(B = "blue", A = "red"), add_box = FALSE))
    for (i in 1:2) {
      built <- ggplot2::ggplot_build(plot[[i]])
      expect_identical(built$plot$scales$get_scales("fill")$map(c("A", "B")), c("red", "blue"))
      expected <- c(A = "red", B = "blue")[levels(plot[[i]]$data$Variable)]
      expect_identical(built$data[[1]]$fill, unname(expected[as.integer(built$data[[1]]$y)]))
    }
  }
})

test_that("PlotButterfly2 keeps named category colours in delegated chart types", {
  data <- expand.grid(value = seq_len(6), stat = c("A", "B"), group = c("L", "R"))
  data$value <- data$value + ifelse(data$stat == "B", 10, 0)
  for (type in c("violin", "violin_box", "box")) {
    plot <- butterfly_without_text_warning(PlotButterfly2(data, stat.by = "stat",
      value.by = "value", group.by = "group", type = type, levels = c("B", "A"),
      palette = c(B = "blue", A = "red")))
    for (i in 1:2) {
      built <- ggplot2::ggplot_build(plot[[i]])
      expect_identical(built$plot$scales$get_scales("fill")$map(c("A", "B")), c("red", "blue"))
      expected <- c("blue", "red")[as.integer(built$data[[1]]$y)]
      expect_identical(built$data[[1]]$fill, expected)
    }
  }
})

test_that("PlotButterfly keeps named bar colours after row and factor reordering", {
  data <- expand.grid(stat = "S", fill = c("A", "B", "C"), group = c("L", "R"))
  data$value <- seq_len(nrow(data))
  data$fill <- factor(data$fill, levels = c("C", "unused", "B", "A"))
  original <- data
  for (type in c("bar", "bar_dodge")) {
    for (rows in list(seq_len(nrow(data)), rev(seq_len(nrow(data))))) {
      plot <- PlotButterfly(data[rows, ], stat.by = "stat", fill.by = "fill",
        value.by = "value", group.by = "group", type = type,
        palette = c(C = "green", B = "blue", A = "red"))
      for (i in 1:2) {
        built <- ggplot2::ggplot_build(plot[[i]])
        expect_identical(built$plot$scales$get_scales("fill")$map(c("A", "B", "C")), c("red", "blue", "green"))
        expect_setequal(built$data[[1]]$fill, c("red", "blue", "green"))
      }
    }
  }
  expect_identical(data, original)
})

test_that("PlotButterfly2 keeps named fills stable with reordered and absent groups", {
  data <- expand.grid(value = seq_len(4), fill = c("A", "B", "C"), group = c("L", "R"))
  data$stat <- "S"
  data <- data[!(data$group == "L" & data$fill == "C") &
    !(data$group == "R" & data$fill == "A"), ]
  data$fill <- factor(data$fill, levels = c("C", "unused", "B", "A"))
  original <- data
  for (type in c("violin", "violin_box", "box")) {
    for (rows in list(seq_len(nrow(data)), rev(seq_len(nrow(data))))) {
      plot <- PlotButterfly2(data[rows, ], stat.by = "stat", fill.by = "fill",
        value.by = "value", group.by = "group", type = type,
        palette = c(C = "green", B = "blue", A = "red"))
      for (i in 1:2) {
        built <- ggplot2::ggplot_build(plot[[i]])
        expect_identical(built$plot$scales$get_scales("fill")$map("B"), "blue")
        expected <- if (plot[[i]]$data$group[1] == "L") c("red", "blue") else c("blue", "green")
        expect_setequal(built$data[[1]]$fill, expected)
      }
    }
  }
  expect_identical(data, original)
})

test_that("PlotButterfly matches partial and extended palettes by name", {
  data <- expand.grid(stat = "S", fill = c("A", "B"), group = c("L", "R"))
  data$value <- seq_len(nrow(data))
  wide <- data.frame(A = seq_len(6), B = 11:16)
  palettes <- list(c(unused = "orange", B = "blue", A = "red"), c(A = "red"))
  expected <- list(c("red", "blue"), c("red", "grey50"))
  for (type in c("bar", "bar_dodge", "violin")) {
    for (j in seq_along(palettes)) {
      expect_warning(plot <- butterfly_without_text_warning(PlotButterfly(data,
        stat.by = "stat", fill.by = "fill", value.by = "value", group.by = "group",
        type = type, data.left = wide, data.right = wide, palette = palettes[[j]],
        add_box = FALSE)), if (j == 2L) "palette.*missing.*B" else NA)
      for (i in 1:2) {
        built <- ggplot2::ggplot_build(plot[[i]])
        expect_identical(built$plot$scales$get_scales("fill")$map(c("A", "B")), expected[[j]])
        expect_setequal(built$data[[1]]$fill, expected[[j]])
      }
    }
  }
})

test_that("PlotButterfly rejects ambiguous palette names and invalid colours", {
  data <- expand.grid(stat = "S", fill = c("A", "B"), group = c("L", "R"))
  data$value <- seq_len(nrow(data))
  draw <- function(palette) PlotButterfly(data, stat.by = "stat", fill.by = "fill",
    value.by = "value", group.by = "group", palette = palette)
  expect_error(draw(c(A = "red", A = "green", B = "blue")), "duplicate.*A")
  expect_error(draw(c(A = "lancet")), "palette.*invalid colours")
  expect_error(draw(character()), "non-empty[[:space:]]+colour[[:space:]]+vector")
  expect_identical(ggplot2::ggplot_build(draw("lancet")[[1]])$data[[1]]$fill,
                   pal_get("lancet", n = 2L))
})

test_that("PlotButterfly checks empty named palettes and reports no matches once", {
  data <- expand.grid(stat = "S", fill = c("A", "B"), group = c("L", "R"))
  data$value <- seq_len(nrow(data))
  draw <- function(palette) PlotButterfly(data, stat.by = "stat", fill.by = "fill",
    value.by = "value", group.by = "group", palette = palette)
  expect_error(draw(setNames(character(), character())), "non-empty")
  expect_error(draw(setNames(list(), character())), "non-empty")
  expect_warning(plot <- draw(c(Z = "red")), "palette.*missing.*A.*B")
  for (i in 1:2) {
    expect_warning(built <- ggplot2::ggplot_build(plot[[i]]), NA)
    expect_identical(built$data[[1]]$fill, rep("grey50", 2))
  }
})

test_that("PlotButterfly2 matches named point palettes in both beeswarm types", {
  skip_if_not_installed("ggbeeswarm")
  data <- expand.grid(value = seq_len(4), fill = c("A", "B", "C"), group = c("L", "R"))
  data$stat <- "S"
  data <- data[!(data$group == "L" & data$fill == "C") &
    !(data$group == "R" & data$fill == "A"), ]
  data <- data[rev(seq_len(nrow(data))), ]
  data$fill <- factor(data$fill, levels = c("C", "unused", "B", "A"))
  palettes <- list(c(unused = "orange", C = "green", B = "blue", A = "red"), c(B = "blue"))
  for (type in c("beeswarm", "beeswarm_quasirandom")) {
    for (j in seq_along(palettes)) {
      plot <- suppressMessages(PlotButterfly2(data, stat.by = "stat", fill.by = "fill",
        value.by = "value", group.by = "group", type = type, palette = palettes[[j]]))
      for (i in 1:2) {
        built <- ggplot2::ggplot_build(plot[[i]])
        expect_identical(built$plot$scales$get_scales("colour")$map("B"), "blue")
        expected <- if (j == 2L) c("grey50", "blue") else if (plot[[i]]$data$group[1] == "L") c("red", "blue") else c("blue", "green")
        expect_setequal(built$data[[1]]$colour, expected)
      }
    }
  }
})

test_that("PlotButterfly retains positional palette recycling and truncation", {
  data <- expand.grid(stat = "S", fill = c("A", "B"), group = c("L", "R"))
  data$value <- seq_len(nrow(data))
  wide <- data.frame(A = seq_len(6), B = 11:16)
  palettes <- list("red", c("red", "blue", "green"))
  expected <- list(c("red", "red"), c("red", "blue"))
  for (type in c("bar", "bar_dodge", "violin")) {
    for (j in seq_along(palettes)) {
      plot <- butterfly_without_text_warning(PlotButterfly(data,
        stat.by = "stat", fill.by = "fill", value.by = "value", group.by = "group",
        type = type, data.left = wide, data.right = wide, palette = palettes[[j]],
        add_box = FALSE))
      for (i in 1:2) {
        built <- ggplot2::ggplot_build(plot[[i]])
        expect_identical(built$plot$scales$get_scales("fill")$map(c("A", "B")), expected[[j]])
        expect_setequal(built$data[[1]]$fill, expected[[j]])
      }
    }
  }
})

test_that("PlotButterfly2 retains positional fill palettes across factor levels", {
  data <- expand.grid(value = seq_len(4), fill = c("A", "B", "C"), group = c("L", "R"))
  data$stat <- "S"
  data$fill <- factor(data$fill, levels = c("C", "B", "A"))
  palettes <- list(c("red", "blue"), c("red", "blue", "green", "orange"))
  expected <- list(c("red", "blue", "red"), c("red", "blue", "green"))
  for (type in c("violin", "violin_box", "box")) {
    for (j in seq_along(palettes)) {
      plot <- PlotButterfly2(data, stat.by = "stat", fill.by = "fill",
        value.by = "value", group.by = "group", type = type, palette = palettes[[j]])
      for (i in 1:2) {
        built <- ggplot2::ggplot_build(plot[[i]])
        expect_identical(built$plot$scales$get_scales("fill")$map(c("C", "B", "A")), expected[[j]])
        expect_setequal(built$data[[1]]$fill, expected[[j]])
      }
    }
  }
})

test_that("butterfly panels distinguish nearby numeric group values", {
  values <- c(1, 1 + 1e-15)
  data <- data.frame(stat = "S", fill = "F", value = 1:8,
                     group = rep(values, each = 4))
  original <- data
  for (fun in list(PlotButterfly, PlotButterfly2)) {
    plot <- fun(data, stat.by = "stat", value.by = "value",
                group.by = "group", fill.by = "fill")
    for (i in 1:2) {
      expect_identical(as.double(unique(as.character(plot[[i]]$data$group))), values[i])
      expect_equal(sort(plot[[i]]$data$value), (1:4) + (i - 1) * 4)
      expect_equal(length(unique(ggplot2::ggplot_build(plot[[i]])$data[[1]]$group)), 1)
    }
  }
  expect_identical(data, original)
})

test_that("PlotButterfly completes bars using precise numeric category keys", {
  values <- c(1, 1 + 1e-15)
  for (axis in c("stat", "fill")) {
    data <- expand.grid(stat = c("A", "B"), fill = c("F", "G"),
                         group = c("L", "R"), stringsAsFactors = FALSE)
    data[[axis]] <- values[match(data[[axis]], unique(data[[axis]]))]
    data$value <- seq_len(nrow(data))
    data <- data[-nrow(data), ]
    original <- data
    for (type in c("bar", "bar_dodge")) {
      plot <- PlotButterfly(data, stat.by = "stat", value.by = "value",
                            group.by = "group", fill.by = "fill", type = type)
      for (i in 1:2) {
        expect_identical(as.double(levels(plot[[i]]$data[[axis]])), values)
        expect_equal(nrow(plot[[i]]$data), 4)
        expected <- if (i == 1) 1:4 else c(0, 5:7)
        expect_equal(sort(plot[[i]]$data$value), expected)
        built <- ggplot2::ggplot_build(plot[[i]])
        expect_equal(length(unique(round(built$data[[1]]$y))), 2)
        expect_equal(length(unique(built$data[[1]]$fill)), 2)
      }
    }
    expect_identical(data, original)
  }
})

test_that("PlotButterfly2 preserves precise categories in direct plot types", {
  values <- c(1, 1 + 1e-15)
  data <- expand.grid(value = seq_len(4), stat = values, fill = values,
                       group = c("L", "R"))
  original <- data
  for (type in c("violin", "violin_box", "box")) {
    plot <- butterfly_without_text_warning(suppressMessages(PlotButterfly2(data,
      stat.by = "stat", value.by = "value", group.by = "group",
      fill.by = "fill", type = type)))
    for (i in 1:2) {
      expect_identical(as.double(levels(plot[[i]]$data$stat)), values)
      expect_identical(as.double(levels(plot[[i]]$data$fill)), values)
      expect_equal(nrow(plot[[i]]$data), 16)
      built <- ggplot2::ggplot_build(plot[[i]])
      expect_equal(length(unique(built$data[[1]]$group)), 4)
      expect_equal(length(unique(built$data[[1]]$fill)), 2)
    }
  }
  expect_identical(data, original)
})

test_that("PlotButterfly2 keeps precise categories when converting to wide data", {
  values <- c(1, 1 + 1e-15)
  data <- expand.grid(value = seq_len(4), stat = values, group = c("L", "R"))
  data$value <- data$value + rep(c(0, 10), each = 4, times = 2)
  original <- data
  for (type in c("violin", "violin_box", "box")) {
    plot <- butterfly_without_text_warning(PlotButterfly2(data,
      stat.by = "stat", value.by = "value", group.by = "group", type = type))
    for (i in 1:2) {
      expect_identical(as.double(levels(plot[[i]]$data$Variable)), values)
      expect_equal(sort(plot[[i]]$data$Value), c(1:4, 11:14))
      built <- ggplot2::ggplot_build(plot[[i]])
      expect_equal(length(unique(built$data[[1]]$group)), 2)
    }
  }
  expect_identical(data, original)
})

test_that("PlotButterfly minmax scaling separates precise numeric groups and fills", {
  values <- c(1, 1 + 1e-15)
  data <- expand.grid(stat = LETTERS[1:3], fill = values, group = values)
  data$value <- c(10, 20, 30, 7, 7, 7, 30, 60, 90, 1e-14, 2e-14, 3e-14)
  original <- data
  plot <- PlotButterfly(data, stat.by = "stat", value.by = "value",
                        group.by = "group", fill.by = "fill", minmax = TRUE)
  for (i in 1:2) {
    panel <- plot[[i]]$data
    expect_identical(as.double(unique(panel$group)), values[i])
    for (j in 1:2) {
      selected <- panel[as.double(as.character(panel$fill)) == values[j], ]
      expected <- if (i == 1 && j == 2) c(0, 0, 0) else c(0, 0.5, 1)
      expect_equal(selected$value[order(selected$stat)], expected)
    }
    expect_equal(nrow(ggplot2::ggplot_build(plot[[i]])$data[[1]]), 6)
  }
  expect_identical(data, original)
})

test_that("butterfly sorting and named palettes retain precise numeric categories", {
  values <- c(1, 1 + 1e-15)
  labels <- c("1", "1.0000000000000011")
  data <- expand.grid(value = seq_len(4), stat = values, fill = values,
                       group = c("L", "R"))
  data$value <- data$value + ifelse(data$stat == values[2], 10, 0)
  palette <- stats::setNames(c("red", "blue"), labels)
  for (fun in list(PlotButterfly, PlotButterfly2)) {
    for (rows in list(seq_len(nrow(data)), rev(seq_len(nrow(data))))) {
      for (order in list("up", "down", rev(labels))) {
        plot <- butterfly_without_text_warning(fun(data[rows, ],
          stat.by = "stat", value.by = "value", group.by = "group",
          fill.by = "fill", levels = order, palette = palette))
        expected <- if (identical(order, "up")) values else rev(values)
        for (i in 1:2) {
          expect_identical(as.double(levels(plot[[i]]$data$stat)), expected)
          built <- ggplot2::ggplot_build(plot[[i]])
          expect_identical(built$plot$scales$get_scales("fill")$map(labels), c("red", "blue"))
          expect_setequal(built$data[[1]]$fill, c("red", "blue"))
        }
      }
    }
  }
})

test_that("PlotButterfly2 maps precise numeric beeswarm categories in both panels", {
  skip_if_not_installed("ggbeeswarm")
  values <- 1 + c(0, 1e-15, 2e-15, 3e-15)
  labels <- c("1", "1.0000000000000011", "1.000000000000002", "1.0000000000000031")
  data <- expand.grid(value = seq_len(3), stat = values[1:2],
                       fill = values, group = 2 + c(0, 1e-15))
  palette <- stats::setNames(c("red", "blue", "green", "orange"), labels)
  for (type in c("beeswarm", "beeswarm_quasirandom")) {
    for (color_by in c("fixed", "logFC")) {
      plot <- butterfly_without_text_warning(suppressMessages(PlotButterfly2(data,
        stat.by = "stat", value.by = "value", group.by = "group",
        fill.by = "fill", type = type, color_by = color_by, palette = palette)))
      for (i in 1:2) {
        expect_equal(nrow(plot[[i]]$data), 24)
        built <- ggplot2::ggplot_build(plot[[i]])
        expect_equal(length(unique(built$data[[1]]$group)), 8)
        if (color_by == "logFC") {
          expect_identical(built$plot$scales$get_scales("shape")$map(labels), c(16, 17, 15, 18))
          expect_setequal(built$data[[1]]$shape, c(16, 17, 15, 18))
        } else {
          expect_identical(built$plot$scales$get_scales("colour")$map(labels), unname(palette))
          expect_setequal(built$data[[1]]$colour, unname(palette))
        }
      }
    }
  }
  data <- expand.grid(value = seq_len(3), stat = "S", fill = 1 + (0:4) * 1e-15,
                       group = c("L", "R"))
  expect_error(PlotButterfly2(data, stat.by = "stat", value.by = "value",
    group.by = "group", fill.by = "fill", type = "beeswarm_quasirandom",
    color_by = "logFC"), "at most 4 observed")
})

test_that("butterfly group validation counts original numeric identities", {
  data <- data.frame(stat = "S", fill = "F", value = 1:12,
                     group = rep(1 + c(0, 1e-15, 2e-15), each = 4))
  for (fun in list(PlotButterfly, PlotButterfly2)) {
    expect_error(fun(data, stat.by = "stat", value.by = "value",
      group.by = "group", fill.by = "fill"), "exactly 2 levels, got 3")
  }
})

test_that("PlotButterfly2 intersects numeric categories before rounding", {
  values <- 1 + c(0, 1e-15, 2e-15)
  disjoint <- data.frame(stat = rep(values[1:2], each = 4), value = 1:8,
                         group = rep(c("L", "R"), each = 4))
  expect_error(PlotButterfly2(disjoint, stat.by = "stat", value.by = "value",
    group.by = "group", type = "box"), "No common")
  data <- data.frame(stat = rep(values[c(1, 2, 2, 3)], each = 4),
                     value = c(1:4, 11:14, 21:24, 31:34),
                     group = rep(c("L", "R"), each = 8))
  original <- data
  plot <- PlotButterfly2(data, stat.by = "stat", value.by = "value",
                         group.by = "group", type = "box")
  for (i in 1:2) {
    expect_identical(as.double(levels(plot[[i]]$data$Variable)), values[2])
    expect_equal(plot[[i]]$data$Value, (1:4) + i * 10)
    expect_equal(nrow(ggplot2::ggplot_build(plot[[i]])$data[[1]]), 1)
  }
  expect_identical(data, original)
})

test_that("butterfly numeric identities survive magnitude and display options", {
  withr::local_options(list(digits = 3, scipen = 999, OutDec = ","))
  categories <- list(1e15 + c(0, 1), -rev(1e15 + c(0, 1)),
                      1e-300 + c(0, 1e-315), 1e308 + c(0, 2e292))
  for (values in categories) {
    data <- expand.grid(value = seq_len(4), stat = values, fill = values,
                         group = values)
    original <- data
    for (fun in list(PlotButterfly, PlotButterfly2)) {
      plot <- butterfly_without_text_warning(fun(data, stat.by = "stat",
        value.by = "value", group.by = "group", fill.by = "fill"))
      for (i in 1:2) {
        expect_identical(as.double(unique(as.character(plot[[i]]$data$group))), values[i])
        expect_setequal(as.double(levels(plot[[i]]$data$stat)), values)
        expect_setequal(as.double(levels(plot[[i]]$data$fill)), values)
        expect_equal(nrow(plot[[i]]$data), 16)
        expect_equal(length(unique(ggplot2::ggplot_build(plot[[i]])$data[[1]]$group)), 4)
      }
    }
    expect_identical(data, original)
  }
})

test_that("butterfly minmax scaling keeps category tuples distinct", {
  d <- data.frame(s = c("u", "v", "u", "v"), g = c("a.b", "a.b", "a", "a"), f = c("c", "c", "b.c", "b.c"), v = c(0, 10, 100, 200))
  p <- PlotButterfly(d, stat.by = "s", fill.by = "f", value.by = "v", group.by = "g", minmax = TRUE)
  for (i in seq_len(length(p))) {
    data <- p[[i]]$data
    fill <- if (as.character(data$g[[1L]]) == "a.b") "c" else "b.c"
    expect_identical(sort(data$v[as.character(data$f) == fill]), c(0, 1))
  }
})

test_that("butterfly bars allow shared category columns", {
  d <- data.frame(s = c("u", "v", "u", "v"), g = rep(c("a", "b"), each = 2L), v = 1:4)
  for (fill in c("s", "g")) {
    d[["f"]] <- d[[fill]]
    actual <- PlotButterfly(d, stat.by = "s", fill.by = fill, value.by = "v", group.by = "g")
    expected <- PlotButterfly(d, stat.by = "s", fill.by = "f", value.by = "v", group.by = "g")
    for (i in seq_len(length(actual))) {
      active <- function(p) {
        layer <- ggplot2::ggplot_build(p)$data[[1L]]
        layer$length <- abs(layer$xmax - layer$xmin)
        layer <- layer[layer$length > 0, , drop = FALSE]
        list(length = sort(layer$length), fill = layer$fill[order(layer$length)])
      }
      expect_identical(active(actual[[i]]), active(expected[[i]]))
    }
  }
})

test_that("butterfly grouping restores integer64 categories in cold processes", {
  skip_if_not_installed("bit64")
  directory <- withr::local_tempdir()
  fixture <- file.path(directory, "input.rds")
  script <- file.path(directory, "verify.R")
  d <- data.frame(cat = rep(c("u", "v"), 2L), fill = "x", value = 1:4)
  d$group <- bit64::as.integer64(rep(c("-1", "-2"), each = 2L))
  d2 <- d
  d2$cat <- bit64::as.integer64(rep(c("-1", "-2"), 2L))
  d2$group <- rep(c("A", "B"), each = 2L)
  saveRDS(list(data = d, data2 = d2, functions = list(PlotButterfly = PlotButterfly, PlotButterfly2 = PlotButterfly2, .butterfly_category_labels = .butterfly_category_labels)), fixture)
  for (i in 1:2) {
    writeLines(c(sprintf("payload <- readRDS(%s)", deparse(fixture)),
      "stopifnot(!('bit64' %in% loadedNamespaces()))",
      "e <- new.env(parent = asNamespace('UtilsR')); for (name in names(payload$functions)) {fn <- payload$functions[[name]]; environment(fn) <- e; e[[name]] <- fn}",
      if (i == 1L) "p <- e$PlotButterfly(payload$data, stat.by = 'cat', fill.by = 'fill', value.by = 'value', group.by = 'group'); expected <- c('-1', '-2'); field <- 'subtitle'" else "p <- e$PlotButterfly2(payload$data2, stat.by = 'cat', value.by = 'value', group.by = 'group', text.colors = 'black'); expected <- c('A', 'B'); field <- 'title'",
      "stopifnot(length(p) == 2L, identical(vapply(seq_along(p), function(i) as.character(p[[i]]$labels[[field]]), character(1)), expected))",
      "cat('COLD_BUTTERFLY_OK\n')"), script)
    output <- suppressWarnings(system2(file.path(R.home('bin'), 'Rscript'), c('--vanilla', shQuote(script)), stdout = TRUE, stderr = TRUE))
    expect_null(attr(output, 'status'), info = paste(output, collapse = '\n'))
    expect_identical(tail(output, 1L), 'COLD_BUTTERFLY_OK')
  }
})

test_that("butterfly wide conversion groups each side in one pass", {
  levels <- paste0("kind", seq_len(30L))
  cats <- c(rev(levels), levels[1L])
  d <- data.frame(kind = factor(rep(cats, 2L), levels = levels),
    value = seq_len(2L * length(cats)), side = rep(c("L", "R"), each = length(cats)))
  fn <- PlotButterfly2
  env <- new.env(parent = environment(fn))
  scans <- 0L
  env[["=="]] <- function(x, y) {
    if (is.character(x) && length(x) == length(cats) && length(y) == 1L) scans <<- scans + 1L
    base::`==`(x, y)
  }
  original <- NULL
  env$PlotButterfly <- function(data.left, data.right, ...) {
    original <<- list(data.left, data.right)
    list()
  }
  environment(fn) <- env
  fn(d, stat.by = "kind", value.by = "value", group.by = "side", type = "box")
  expect_identical(scans, 0L)
  expect_identical(names(original[[1L]]), rev(levels))
  expect_identical(original[[1L]][[levels[1L]]], c(30L, 31L))
  expect_identical(original[[2L]][[levels[30L]]], c(32L, NA_integer_))
})

test_that("uniform butterfly label colours use a scalar theme style", {
  left <- data.frame(A = c(1, 2, 3), B = c(2, 4, 6))
  right <- data.frame(A = c(2, 3, 5), B = c(1, 3, 5))
  for (cols in list(NULL, "purple", rep("purple", 2L))) {
    color <- if (is.null(cols)) "black" else "purple"
    expect_no_warning(p <- PlotButterfly(type = "violin", data.left = left,
      data.right = right, text.colors = cols))
    expect_identical(p[[2L]]$theme$axis.text.y$colour, color)
    d <- data.frame(category = rep(c("A", "B"), each = 3L, times = 2L),
      value = c(unlist(left, use.names = FALSE), unlist(right, use.names = FALSE)),
      side = rep(c("left", "right"), each = 6L), fill = "Group")
    expect_no_warning(p <- PlotButterfly2(d, "category", "value", "side",
      fill.by = "fill", type = "box", text.colors = cols))
    expect_identical(p[[2L]]$theme$axis.text.y$colour, color)
  }
})

test_that("missing butterfly category codes do not create placeholder rows", {
  d <- data.frame(category = factor(rep(c("A", "B", NA), 4L), exclude = NULL),
    value = 1:12, side = rep(c("left", "right"), each = 6L), fill = "F")
  ordinary <- d[!is.na(as.character(d$category)), , drop = FALSE]
  ordinary$category <- droplevels(ordinary$category)
  for (fill in list(NULL, "fill")) {
    draw <- function(x) PlotButterfly2(x, "category", "value", "side", fill.by = fill, type = "box")
    control <- draw(ordinary)
    actual <- draw(d)
    for (i in 1:2) {
      expect_equal(ggplot2::ggplot_build(actual[[i]])$data,
                   ggplot2::ggplot_build(control[[i]])$data)
    }
  }
})

test_that("butterfly measurements can also supply categorical labels", {
  d <- data.frame(category = rep(1:3, 4L), side = rep(c("L", "R"), each = 6L), fill = "F")
  control <- transform(d, score = category)
  expected <- PlotButterfly2(control, "category", "score", "side",
    fill.by = "fill", type = "box")
  actual <- PlotButterfly2(d, "category", "category", "side",
    fill.by = "fill", type = "box")
  for (i in 1:2) {
    expect_no_warning(built <- ggplot2::ggplot_build(actual[[i]]))
    expect_equal(built$data, ggplot2::ggplot_build(expected[[i]])$data)
  }
  expect_identical(actual[[2L]]$labels$x, "category")
})

test_that("butterfly aesthetics handle a literal data column name", {
  control <- data.frame(category = rep(letters[1:3], 4L), score = 1:12,
    side = rep(c("L", "R"), each = 6L), fill = "F")
  draw <- function(d, cols) PlotButterfly2(d, cols[1L], cols[2L], cols[3L],
    fill.by = cols[4L], type = "box")
  expected <- draw(control, names(control))
  for (j in seq_along(control)) {
    d <- control
    names(d)[j] <- ".data"
    actual <- draw(d, names(d))
    for (i in 1:2) {
      expect_equal(ggplot2::ggplot_build(actual[[i]])$data,
                   ggplot2::ggplot_build(expected[[i]])$data)
    }
  }
})

test_that("butterfly bars preserve numeric roles on shared category columns", {
  data <- data.frame(v = rep(1:2, 2), fill = "one", side = rep(c("L", "R"), each = 2))
  for (type in c("bar", "bar_dodge")) {
    plot <- PlotButterfly(data, type = type, stat.by = "v", fill.by = "fill", value.by = "v",
                           group.by = "side", alpha.by = "v")
    expect_equal(sort(ggplot2::layer_data(plot[[1L]])$xmin), c(-2, -1))
    expect_equal(sort(ggplot2::layer_data(plot[[2L]])$xmax), c(1, 2))
    expect_identical(plot$patches$annotation$caption, "v")
    expect_no_error(patchwork::patchworkGrob(plot))
  }
})

test_that("butterfly integer bar ranges scale without overflow", {
  data <- data.frame(item = rep(c("small", "large"), 2L), fill = "one",
                     score = rep(c(-.Machine$integer.max, .Machine$integer.max), 2L),
                     group = rep(c("Left", "Right"), each = 2L))
  expect_no_warning(plot <- PlotButterfly(data, stat.by = "item", fill.by = "fill",
                                           value.by = "score", group.by = "group", minmax = TRUE))
  expect_equal(sort(ggplot2::layer_data(plot[[1L]])$xmin), c(-1, 0))
  expect_equal(sort(ggplot2::layer_data(plot[[2L]])$xmax), c(0, 1))
})

test_that("butterfly bars decode serialized integer64 scores", {
  skip_if_not_installed("bit64")
  temp <- withr::local_tempdir()
  input <- file.path(temp, "input.rds")
  script <- file.path(temp, "check.R")
  data <- data.frame(item = rep(c("A", "B"), 2L), fill = "one",
    score = bit64::as.integer64(rep(1:2, 2L)), group = rep(c("L", "R"), each = 2L))
  saveRDS(list(data = data, libs = .libPaths(),
    path = getNamespaceInfo(asNamespace("UtilsR"), "path")), input)
  writeLines(c(sprintf("payload <- readRDS(%s)", deparse(input)),
    '.libPaths(payload[["libs"]])',
    'path <- payload[["path"]]',
    'options(device = function(...) grDevices::pdf(NULL, ...))',
    'if (file.exists(file.path(path, "Meta", "package.rds"))) {',
    '  library("UtilsR", lib.loc = dirname(path))',
    '} else pkgload::load_all(path, quiet = TRUE)',
    'stopifnot(!("bit64" %in% loadedNamespaces()))',
    'p <- UtilsR::PlotButterfly(payload[["data"]], stat.by = "item", fill.by = "fill",',
    '                          value.by = "score", group.by = "group")',
    'stopifnot(identical(sort(as.numeric(ggplot2::layer_data(p[[2L]])[["x"]])), c(1, 2)))',
    'cat("COLD_BAR_OK\\n")'), script)
  output <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"),
    c("--vanilla", shQuote(script)), stdout = TRUE, stderr = TRUE))
  expect_null(attr(output, "status"), info = paste(output, collapse = "\n"))
  expect_true("COLD_BAR_OK" %in% output)
})

test_that("unequal butterfly samples preserve integer64 missing padding", {
  skip_if_not_installed("bit64")
  data <- data.frame(item = rep(c("A", "A", "B"), 2L), side = rep(c("L", "R"), each = 3L),
                     score = bit64::as.integer64(c(1, 2, 10, 3, 4, 20)))
  plot <- PlotButterfly2(data, stat.by = "item", value.by = "score", group.by = "side", type = "box")
  values <- lapply(seq_along(plot), function(i) plot[[i]]$data$Value)
  expect_identical(vapply(values, function(x) sum(is.na(x)), 1L), c(1L, 1L))
  expect_false(any(vapply(values, function(x) any(x == 0, na.rm = TRUE), logical(1))))
  expect_equal(sort(suppressWarnings(as.double(values[[1L]]))), c(1, 2, 10))
  expect_equal(sort(suppressWarnings(as.double(values[[2L]]))), c(3, 4, 20))
})

test_that("butterfly integer64 mean ordering preserves fractions", {
  skip_if_not_installed("bit64")
  d <- data.frame(item = rep(c("A", "B"), 2L), fill = "one", side = rep(c("L", "R"), each = 2L),
    score = bit64::as.integer64(c(1, 1, 2, 1)))
  bar <- PlotButterfly(d, stat.by = "item", fill.by = "fill", value.by = "score",
    group.by = "side", levels = "up")
  expect_identical(levels(bar[[1L]]$data$item), c("B", "A"))
  filled <- PlotButterfly2(d, stat.by = "item", fill.by = "fill", value.by = "score",
    group.by = "side", levels = "up", type = "box")
  expect_identical(levels(filled[[1L]]$data$item), c("B", "A"))
  unfilled <- PlotButterfly2(d, stat.by = "item", value.by = "score",
    group.by = "side", levels = "up", type = "box")
  expect_identical(levels(unfilled[[1L]]$data$Variable), c("B", "A"))
})

test_that("butterfly minmax retains fractions after missing integer64 blocks", {
  skip_if_not_installed("bit64")
  d <- data.frame(item = rep(letters[1:3], 2L), fill = "one", side = rep(c("L", "R"), each = 3L),
    score = bit64::as.integer64(c(NA, NA, NA, 1, 2, 3)))
  p <- PlotButterfly(d, stat.by = "item", fill.by = "fill", value.by = "score",
    group.by = "side", minmax = TRUE)
  expect_identical(p[[1L]]$data$score, rep(0, 3L))
  expect_equal(p[[2L]]$data$score, c(0, .5, 1))
})

test_that("butterfly minmax retains unit differences across integer64 ranges", {
  skip_if_not_installed("bit64")
  scores <- bit64::as.integer64(c("-9223372036854775807", "-9223372036854775806", "9223372036854775807"))
  d <- data.frame(item = rep(letters[1:3], 2L), fill = "one", side = rep(c("L", "R"), each = 3L),
    score = rep(scores, 2L))
  p <- PlotButterfly(d, stat.by = "item", fill.by = "fill", value.by = "score",
    group.by = "side", minmax = TRUE)
  for (i in 1:2) {
    values <- p[[i]]$data$score
    expect_true(values[2L] > 0)
    expect_equal(values * 2^64, c(0, 1, 2^64))
  }
})

test_that("butterfly bar aesthetics accept literal pronoun columns", {
  d <- data.frame(item = rep(c("A", "B"), 2L), fill = "one", side = rep(c("L", "R"), each = 2L),
    score = 1:4, opacity = c(.25, .5, .75, 1))
  draw <- function(data, columns) PlotButterfly(data, stat.by = columns[1L],
    fill.by = columns[2L], group.by = columns[3L], value.by = columns[4L],
    alpha.by = columns[5L])
  expected <- draw(d, names(d))
  for (name in c(".data", ".env")) for (column in c(1L, 2L, 4L, 5L)) {
    renamed <- d
    names(renamed)[column] <- name
    result <- draw(renamed, names(renamed))
    expect_equal(ggplot2::layer_data(result[[2L]]), ggplot2::layer_data(expected[[2L]]))
    expect_identical(result$patches$annotation$caption, names(renamed)[4L])
  }
})

test_that("butterfly distributions decode cold integer64 scores", {
  skip_if_not_installed("bit64")
  temp <- withr::local_tempdir()
  input <- file.path(temp, "data.rds")
  script <- file.path(temp, "verify.R")
  scores <- rep(c(1, 2, 4, 5, 1, 3, 5, 7), 2L)
  d <- data.frame(item = rep(rep(c("A", "B"), each = 4L), 2L),
    side = rep(c("L", "R"), each = 8L), fill = "one", score = bit64::as.integer64(scores))
  saveRDS(list(d = d, scores = scores, libs = .libPaths(),
    path = getNamespaceInfo(asNamespace("UtilsR"), "path")), input)
  writeLines(c(sprintf("payload <- readRDS(%s)", deparse(input)),
    '.libPaths(payload[["libs"]])',
    'path <- payload[["path"]]',
    'options(device = function(...) grDevices::pdf(NULL, ...))',
    'if (file.exists(file.path(path, "Meta", "package.rds"))) library("UtilsR", lib.loc = dirname(path)) else pkgload::load_all(path, quiet = TRUE)',
    'stopifnot(!("bit64" %in% loadedNamespaces()))',
    'fill <- if (identical(commandArgs(TRUE), "filled")) "fill" else NULL',
    'quartiles <- function(data) {',
    '  p <- UtilsR::PlotButterfly2(data, "item", "score", "side", fill.by = fill, type = "box")',
    '  ggplot2::layer_data(p[[2L]])[c("xlower", "xmiddle", "xupper")]',
    '}',
    'observed <- quartiles(payload[["d"]])',
    'ref <- payload[["d"]]; ref[["score"]] <- payload[["scores"]]',
    'if (!isTRUE(all.equal(observed, quartiles(ref)))) stop("WRONG_QUARTILES")',
    'cat("COLD_DISTRIBUTION_OK\\n")'), script)
  for (mode in c("filled", "unfilled")) {
    output <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"),
      c("--vanilla", shQuote(script), mode), stdout = TRUE, stderr = TRUE))
    expect_true("COLD_DISTRIBUTION_OK" %in% output, info = paste(output, collapse = "\n"))
  }
})

test_that("butterfly distribution layers exclude SPSS missing scores", {
  skip_if_not_installed("haven")
  d <- data.frame(category = rep("A", 8L), fill = "one", group = rep(c("L", "R"), each = 4L),
    score = haven::labelled_spss(c(1, 99, 3, 4, 2, 4, 6, 8), na_values = 99))
  reference <- d
  reference$score <- c(1, NA, 3, 4, 2, 4, 6, 8)
  for (fill in list(NULL, "fill")) {
    draw <- function(x) PlotButterfly2(x, stat.by = "category", fill.by = fill,
      value.by = "score", group.by = "group", type = "box")
    result <- draw(d)
    expected <- draw(reference)
    layers <- function(plot) lapply(seq_along(plot), function(i) {
      suppressWarnings(ggplot2::ggplot_build(plot[[i]])$data)
    })
    expect_equal(layers(result), layers(expected))
  }
})

test_that("butterfly distributions select data.table columns before copying", {
  skip_if_not_installed("data.table")
  d <- data.frame(category = rep(c("A", "B"), each = 2L, times = 2L),
    group = rep(c("L", "R"), each = 4L), score = 1:8, fill = "one")
  x <- data.table::as.data.table(d)
  x$unused <- lapply(seq_len(nrow(x)), function(i) raw(3000L))
  fn <- PlotButterfly2
  env <- new.env(parent = environment(fn))
  env$as.data.frame <- function(x, ...) {
    if (inherits(x, "data.table") && "unused" %in% names(x)) stop("copied unused butterfly columns")
    base::as.data.frame(x, ...)
  }
  environment(fn) <- env
  before <- data.table::copy(x)
  args <- list(stat.by = "category", value.by = "score", group.by = "group", fill.by = "fill", type = "box")
  p <- do.call(fn, c(list(x), args))
  q <- do.call(PlotButterfly2, c(list(d), args))
  expect_identical(p[[1L]]$data, q[[1L]]$data)
  expect_identical(x, before)
})

test_that("butterfly bar scaling ignores SPSS missing scores", {
  skip_if_not_installed("haven")
  d <- data.frame(category = rep(letters[1:4], 2L), fill = "one",
    group = rep(c("L", "R"), each = 4L),
    score = haven::labelled_spss(c(1, 99, 3, 4, 2, 4, 6, 8), na_values = 99))
  reference <- d
  reference$score <- c(1, NA, 3, 4, 2, 4, 6, 8)
  for (scale in c(FALSE, TRUE)) {
    draw <- function(x) PlotButterfly(x, stat.by = "category", fill.by = "fill",
      value.by = "score", group.by = "group", type = "bar", minmax = scale)
    result <- draw(d)
    expected <- draw(reference)
    expect_equal(lapply(seq_along(result), function(i) ggplot2::ggplot_build(result[[i]])$data),
                 lapply(seq_along(expected), function(i) ggplot2::ggplot_build(expected[[i]])$data))
  }
})

test_that("butterfly minmax scales scores without splitting complete frames", {
  d <- data.frame(stat = rep(letters[1:3], 4L), fill = rep(c("b", "a"), each = 3L, times = 2L),
    group = rep(c("L", "R"), each = 6L), score = c(1, 2, 3, NA, NA, NA, 8, 4, 1, 7, 7, 7),
    payload = rep("keep", 12L))
  fn <- PlotButterfly
  env <- new.env(parent = environment(fn))
  env$split <- function(x, ...) {
    if (is.data.frame(x)) stop("split the complete butterfly frame")
    base::split(x, ...)
  }
  environment(fn) <- env
  draw <- function(f) f(d, stat.by = "stat", fill.by = "fill", value.by = "score",
                        group.by = "group", type = "bar", minmax = TRUE)
  p <- draw(fn)
  q <- draw(PlotButterfly)
  expect_identical(lapply(seq_along(p), function(i) p[[i]]$data),
                   lapply(seq_along(q), function(i) q[[i]]$data))
})

test_that("butterfly wide conversion materializes only shared categories", {
  d <- data.frame(category = rep(c("A", "B", "left", "B", "A", "right"), each = 3L),
                  group = rep(c("L", "R"), each = 9L), score = 1:18)
  draw <- function(fn) fn(d, stat.by = "category", value.by = "score", group.by = "group", type = "box")
  expected <- draw(PlotButterfly2)
  fn <- PlotButterfly2
  env <- new.env(parent = environment(fn))
  env$as.data.frame <- function(x, ...) {
    if (is.list(x) && !is.object(x) && length(x) > 2L) stop("materialized an exclusive butterfly category")
    base::as.data.frame(x, ...)
  }
  environment(fn) <- env
  result <- draw(fn)
  expect_identical(lapply(seq_along(result), function(i) result[[i]]$data),
                   lapply(seq_along(expected), function(i) expected[[i]]$data))
})

test_that("butterfly wide pivots preserve blank category names", {
  left <- stats::setNames(data.frame(a = 1:3, b = 4:6), c("", "B"))
  right <- stats::setNames(data.frame(a = 2:4, b = 5:7), c("", "B"))
  p <- PlotButterfly(type = "violin", data.left = left, data.right = right)
  expect_identical(levels(p[[1L]]$data$Variable), c("", "B"))
  expect_equal(sum(p[[1L]]$data$Variable == ""), 3L)
  d <- data.frame(category = rep(c("", "", "B", "B"), 2L), score = 1:8,
                  group = rep(c("L", "R"), each = 4L))
  q <- PlotButterfly2(d, stat.by = "category", value.by = "score", group.by = "group", type = "box")
  expect_identical(levels(q[[1L]]$data$Variable), c("", "B"))
})

test_that("butterfly bar grids keep distinct calendar period groups", {
  skip_if_not_installed("lubridate")
  months <- lubridate::period(months = rep(1:2, each = 2L))
  d <- tibble::tibble(stat = rep(c("A", "B"), 2L), group = months, score = 1:4, fill = "one")
  reference <- d
  reference$group <- as.character(months)
  draw <- function(x) PlotButterfly(x, stat.by = "stat", fill.by = "fill", group.by = "group",
                                    value.by = "score", type = "bar", minmax = TRUE)
  actual <- draw(d)
  expected <- draw(reference)
  for (i in seq_along(actual)) expect_identical(actual[[i]]$data, expected[[i]]$data)
})

test_that("butterfly distributions distinguish calendar period fills", {
  skip_if_not_installed("lubridate")
  months <- lubridate::period(months = rep(1:2, 6L))
  d <- tibble::tibble(stat = rep(rep(c("A", "B"), each = 3L), 2L),
    value = 1:12, group = rep(c("L", "R"), each = 6L), fill = months)
  reference <- d
  reference$fill <- as.character(months)
  draw <- function(x) PlotButterfly2(x, "stat", "value", "group", "fill", type = "box")
  actual <- draw(d)
  expected <- draw(reference)
  expect_identical(levels(actual[[1L]]$data$fill), unique(as.character(months)))
  expect_equal(ggplot2::ggplot_build(actual[[1L]])$data, ggplot2::ggplot_build(expected[[1L]])$data)
})

test_that("wide butterfly violins normalize labelled score columns independently", {
  skip_if_not_installed("haven")
  left <- data.frame(a = haven::labelled_spss(c(1, 3, 99, 2, 4), na_values = 99),
    b = haven::labelled(c(2, 4, 3, 5, 6), c(lower = 2)))
  right <- data.frame(a = 1:5, b = 3:7)
  plain <- data.frame(a = c(1, 3, NA, 2, 4), b = c(2, 4, 3, 5, 6))
  draw <- function(data) PlotButterfly(type = "violin", data.left = data, data.right = right)
  layers <- function(plot) lapply(seq_along(plot), function(i) ggplot2::ggplot_build(plot[[i]])$data)
  expect_equal(suppressWarnings(layers(draw(left))), suppressWarnings(layers(draw(plain))))
})

test_that("filled butterfly boxplots reflect labelled numeric scores", {
  skip_if_not_installed("haven")
  d <- data.frame(category = "A", fill = rep(c("one", "two"), each = 3L),
    g = rep(c("L", "R"), each = 6L), score = 1:12)
  labelled <- d
  labelled$score <- haven::labelled(d$score, c(first = 1))
  draw <- function(input) PlotButterfly2(input, stat.by = "category", value.by = "score",
    group.by = "g", fill.by = "fill", type = "box")
  layers <- function(p) lapply(seq_along(p), function(i) ggplot2::ggplot_build(p[[i]])$data)
  expect_equal(layers(draw(labelled)), layers(draw(d)))
})

test_that("butterfly bars negate labelled scores using their numeric values", {
  skip_if_not_installed("haven")
  d <- data.frame(category = rep(letters[1:3], 2L), g = rep(c("L", "R"), each = 3L), fill = "one", score = 1:6)
  labelled <- d
  labelled$score <- haven::labelled(d$score, c(low = 1))
  draw <- function(input) PlotButterfly(input, stat.by = "category",
    value.by = "score", group.by = "g", fill.by = "fill", type = "bar")
  layers <- function(p) lapply(seq_along(p), function(i) ggplot2::ggplot_build(p[[i]])$data)
  expect_equal(layers(draw(labelled)), layers(draw(d)))
})

test_that("gradient butterfly shapes use observed factor codes", {
  skip_if_not_installed("ggbeeswarm")
  d <- data.frame(cat = rep(c("A", "B"), 6L), group = rep(c("left", "right"), each = 6L),
    score = seq_len(12L), fill = ordered(rep(c("", "seen", NA), 4L),
      levels = c("u1", "seen", "", "u2", "u3")))
  args <- list(data = d, stat.by = "cat", value.by = "score", group.by = "group",
               fill.by = "fill", type = "beeswarm", color_by = "logFC")
  expected <- suppressMessages(do.call(PlotButterfly2, args))
  fn <- PlotButterfly2
  env <- new.env(parent = environment(fn))
  env$as.character <- function(x, ...) {
    if (identical(substitute(x), quote(data[[fill.by]])) && is.factor(x))
      stop("decoded all fill rows to choose butterfly shapes")
    base::as.character(x, ...)
  }
  environment(fn) <- env
  actual <- suppressMessages(do.call(fn, args))
  for (i in seq_along(actual)) {
    expect_identical(actual[[i]]$data, expected[[i]]$data)
    expect_identical(actual[[i]]$scales$get_scales("shape")$palette(2L),
                     expected[[i]]$scales$get_scales("shape")$palette(2L))
  }
})

test_that("unfilled butterfly panels avoid decoding every side label", {
  d <- data.frame(item = rep(c("a", "b"), each = 6L), value = 1:12,
                  side = factor(rep(c("r", "l"), 6L), levels = c("l", "unused", "r")))
  draw <- function(fn) fn(d, stat.by = "item", value.by = "value",
                          group.by = "side", type = "box")
  expected <- draw(PlotButterfly2)
  fn <- PlotButterfly2
  env <- new.env(parent = environment(fn))
  decodes <- 0L
  env$as.character <- function(x, ...) {
    if (identical(substitute(x), quote(data[[group.by]]))) {
      decodes <<- decodes + 1L
      if (decodes > 1L) stop("decoded butterfly sides again")
    }
    base::as.character(x, ...)
  }
  environment(fn) <- env
  actual <- draw(fn)
  expect_identical(decodes, 0L)
  for (i in seq_along(expected)) {
    expect_identical(ggplot2::ggplot_build(actual[[i]])$data,
                     ggplot2::ggplot_build(expected[[i]])$data)
  }
})

test_that("butterfly grids check row limits before expansion", {
  n <- 50000L
  d <- data.frame(cat = paste0("category", seq_len(n)), fill = paste0("fill", seq_len(n)),
    g = rep(c("left", "right"), length.out = n), value = 1)
  fn <- PlotButterfly
  env <- new.env(parent = environment(fn))
  env$expand.grid <- function(...) stop("expanded an excessive butterfly grid")
  environment(fn) <- env
  expect_error(fn(d, stat.by = "cat", group.by = "g", fill.by = "fill",
    value.by = "value", type = "bar"), "grid exceeds the R row limit")
})

test_that("butterfly reshaping shares categories across both wings", {
  d <- data.frame(site = c("B", "A", "B", "D", "D", "D", "A", "B", "C", "C"),
    g = rep(c("Left", "Right"), c(6L, 4L)), score = 1:10)
  draw <- function(fn) suppressMessages(fn(d, stat.by = "site", group.by = "g", value.by = "score"))
  reference <- draw(PlotButterfly2)
  fn <- PlotButterfly2
  env <- new.env(parent = environment(fn))
  env$match <- function(x, table, ...) {
    if (identical(substitute(x), quote(categories))) stop("reindexed categories for a butterfly wing")
    base::match(x, table, ...)
  }
  environment(fn) <- env
  actual <- draw(fn)
  expect_identical(lapply(seq_along(actual), function(i) actual[[i]]$data),
    lapply(seq_along(reference), function(i) reference[[i]]$data))
})

test_that("butterfly completion does not generate discarded grid labels", {
  d <- expand.grid(cat = paste0("g", 1:10), wing = c("L", "R"), fill = c("x", "y"),
    stringsAsFactors = FALSE)
  d$score <- seq_len(nrow(d))
  draw <- function(fn) suppressMessages(fn(d, stat.by = "cat", value.by = "score",
    group.by = "wing", fill.by = "fill", type = "bar"))
  expected <- draw(PlotButterfly)
  fn <- PlotButterfly
  env <- new.env(parent = environment(fn))
  env$expand.grid <- function(...) {
    result <- base::expand.grid(...)
    if (!is.null(attr(result, "out.attrs"))) stop("generated unused display attributes")
    result
  }
  environment(fn) <- env
  actual <- draw(fn)
  expect_identical(lapply(1:2, function(i) actual[[i]]$data),
    lapply(1:2, function(i) expected[[i]]$data))
})

test_that("time collision labels format distinct representatives only", {
  x <- lubridate::period(month = rep(c(1, 2, 3), 800))
  expected <- .butterfly_category_labels(x)
  fn <- .butterfly_category_labels
  environment(fn) <- list2env(list(as.character = function(x, ...) {
    if (inherits(x, "Period") && length(x) > 3L) stop("repeated time label expansion")
    base::as.character(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(x), expected)
  y <- structure(rep(c(1, 2), 1000), units = "secs", class = "difftime")
  expect_identical(fn(y), .butterfly_category_labels(y))
})

test_that("sparse butterfly gradient shapes count only observed levels", {
  d <- data.frame(cat = rep(c("A", "B"), 6L), group = rep(c("left", "right"), each = 6L),
    score = seq_len(12L), fill = factor(rep(c("first", "second"), 6L),
      levels = c("first", "second", paste0("unused", 1:2000))))
  args <- list(data = d, stat.by = "cat", value.by = "score", group.by = "group",
    fill.by = "fill", type = "beeswarm", color_by = "logFC")
  expected <- suppressMessages(do.call(PlotButterfly2, args))
  fn <- PlotButterfly2
  environment(fn) <- list2env(list(tabulate = function(bin, nbins, ...) {
    if (nbins > nrow(d)) stop("unused butterfly shape tally")
    base::tabulate(bin, nbins, ...)
  }), parent = environment(fn))
  result <- suppressMessages(do.call(fn, args))
  for (i in seq_along(result)) {
    expect_identical(result[[i]]$data, expected[[i]]$data)
    expect_identical(result[[i]]$scales$get_scales("shape")$palette(2),
      expected[[i]]$scales$get_scales("shape")$palette(2))
  }
})

test_that("butterfly gradient limits reuse complete finite score vectors", {
  d <- data.frame(cat = rep(c("A", "B"), 6L), group = rep(c("left", "right"), each = 6L),
    score = seq_len(12L), fill = rep(c("first", "second"), 6L))
  args <- list(data = d, stat.by = "cat", value.by = "score", group.by = "group",
    fill.by = "fill", type = "beeswarm", color_by = "logFC")
  expected <- suppressMessages(do.call(PlotButterfly2, args))
  fn <- PlotButterfly2
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (!missing(i) && identical(x, d$score) && is.logical(i) &&
        length(i) == length(x) && all(i)) stop("complete butterfly score slice")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(fn))
  result <- suppressMessages(do.call(fn, args))
  for (i in seq_along(result)) expect_identical(result[[i]]$data, expected[[i]]$data)
})

test_that("butterfly filtering does not expand complete ordinary factor categories", {
  d <- data.frame(cat = ordered(rep(c("b", "a"), 8L), levels = c("a", "b", "Mixed")),
    group = rep(c("L", "R"), each = 8L), score = 1:16, fill = "one")
  args <- list(data = d, stat.by = "cat", value.by = "score", group.by = "group",
    fill.by = "fill", type = "box", levels = c("b", "a"))
  expected <- suppressMessages(do.call(PlotButterfly2, args))
  fn <- PlotButterfly2
  env <- new.env(parent = environment(fn))
  env$as.character <- function(x, ...) {
    if (identical(x, d$cat)) stop("decoded raw butterfly filter categories")
    base::as.character(x, ...)
  }
  environment(fn) <- env
  actual <- suppressMessages(do.call(fn, args))
  expect_identical(actual[[1L]]$data, expected[[1L]]$data)
  expect_identical(actual[[2L]]$data, expected[[2L]]$data)
})

test_that("butterfly distribution tibble coercion keeps selected columns only", {
  d <- tibble::tibble(cat = rep(c("a", "b"), 8L), group = rep(c("L", "R"), each = 8L), score = 1:16,
    extra = rep(list(list(payload = seq_len(100L))), 16L))
  args <- list(data = d, stat.by = "cat", value.by = "score", group.by = "group", type = "box")
  expected <- suppressMessages(do.call(PlotButterfly2, args))
  fn <- PlotButterfly2
  env <- new.env(parent = environment(fn))
  env$as.data.frame <- function(x, ...) {
    if (inherits(x, "tbl_df") && "extra" %in% names(x)) stop("copied irrelevant butterfly tibble columns")
    base::as.data.frame(x, ...)
  }
  environment(fn) <- env
  actual <- suppressMessages(do.call(fn, args))
  expect_identical(actual[[1L]]$data, expected[[1L]]$data)
  expect_identical(actual[[2L]]$data, expected[[2L]]$data)
})

test_that("butterfly grids decode only observed factor codes", {
  d <- data.frame(category = ordered(rep(c("b", "a"), 16L), levels = c("a", "unused", "b")),
    side = factor(rep(c("R", "L"), each = 16L)), fill = factor(rep(c("no", "yes"), each = 4L, times = 4L)),
    value = seq_len(32L))
  args <- list(data = d, stat.by = "category", value.by = "value", group.by = "side",
    fill.by = "fill", type = "bar")
  expected <- suppressMessages(do.call(PlotButterfly, args))
  fn <- PlotButterfly
  env <- new.env(parent = environment(fn))
  env$as.character <- function(x, ...) {
    if (is.factor(x) && length(x) == nrow(d)) stop("decoded all butterfly factor rows")
    base::as.character(x, ...)
  }
  environment(fn) <- env
  actual <- suppressMessages(do.call(fn, args))
  expect_identical(actual[[1L]]$data, expected[[1L]]$data)
  expect_identical(actual[[2L]]$data, expected[[2L]]$data)
})

test_that("missing butterfly wing groups report the grouping field", {
  d <- data.frame(feature = rep(c("a", "b"), 4L), score = 1:8,
    wing = factor(rep(c("L", NA), each = 4L)), fill = "one")
  for (fill in list(NULL, "fill")) {
    expect_error(PlotButterfly2(d, "feature", "score", "wing", fill.by = fill, type = "box"),
      "group.by.*missing")
  }
  d$wing <- factor(rep(c("L", "R"), each = 4L))
  expect_length(suppressMessages(PlotButterfly2(d, "feature", "score", "wing", fill.by = "fill")), 2L)
})

test_that("wide butterfly preparation reuses ordinary category codes", {
  d <- data.frame(category = ordered(rep(c("b", "a", "b", ""), 4L),
    levels = c("", "a", "unused", "b")), score = 1:16, group = rep(c("L", "R"), each = 8L))
  fn <- PlotButterfly2
  env <- new.env(parent = environment(fn))
  env$as.character <- function(x, ...) {
    if (identical(x, d$category)) stop("converted all butterfly category observations to labels")
    base::as.character(x, ...)
  }
  environment(fn) <- env
  draw <- function(f) suppressMessages(f(d, "category", "score", "group", type = "box"))
  expect_identical(lapply(draw(fn), function(p) p$data), lapply(draw(PlotButterfly2), function(p) p$data))
})

test_that("butterfly distribution wings reuse factor codes in appearance order", {
  d <- data.frame(feature = rep(c("a", "b"), 6L), score = 1:12, fill = "one",
    wing = ordered(rep(c("R", "L"), each = 6L), levels = c("L", "R", "unused")))
  fn <- PlotButterfly2
  environment(fn) <- list2env(list(as.character = function(x, ...) {
    if (identical(x, d[["wing"]])) stop("decoded every butterfly wing label")
    base::as.character(x, ...)
  }), parent = environment(fn))
  for (fill in list(NULL, "fill")) {
    draw <- function(f) suppressMessages(f(d, "feature", "score", "wing", fill.by = fill, type = "box"))
    actual <- draw(fn)
    expected <- draw(PlotButterfly2)
    expect_identical(lapply(actual, function(p) p[["data"]]), lapply(expected, function(p) p[["data"]]))
    expect_identical(vapply(actual, function(p) p[["labels"]][["title"]], character(1)), c("R", "L"))
  }
  d[["wing"]] <- factor(c(rep(c("R", "L"), each = 5L), NA, NA), exclude = NULL)
  expect_error(fn(d, "feature", "score", "wing", type = "box"), "group.by.*missing")
})

test_that("unique time labels skip bidirectional collision masks", {
  fn <- .butterfly_category_labels
  d <- rep(as.Date("2020-01-01") + (1:5), 12L)
  t <- as.POSIXct("2020-01-01", tz = "UTC") + c(.1, .2, 1)
  environment(fn) <- list2env(list(duplicated = function(x, ...) {
    if (identical(substitute(x), quote(labels)) && !anyDuplicated(x))
      stop("built a duplicate mask for unique time display labels")
    base::duplicated(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(d), d)
  expect_identical(fn(t), .butterfly_category_labels(t))
})

test_that("distinct numeric category labels preserve exact labels without rematching", {
  x <- c(1 + 2*.Machine$double.eps, 1 + .Machine$double.eps, 1, NA_real_)
  fn <- .butterfly_category_labels
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(raw))) stop("rematched distinct numeric values after formatting labels")
    base::match(x, table, ...)
  }), parent = environment(fn))
  expect_identical(fn(x), .butterfly_category_labels(x))
  expect_equal(length(unique(fn(x)[1:3])), 3L)
})

test_that("complete butterfly factor categories avoid a missing row mask", {
  d <- data.frame(item = factor(rep(c("A", "A", "B", "B"), 2L)),
                  side = rep(c("L", "R"), each = 4L), score = seq_len(8L))
  fn <- PlotButterfly2
  environment(fn) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(codes))) stop("allocated a complete butterfly category mask")
    base::is.na(x)
  }), parent = environment(fn))
  run <- function(f, data) {
    p <- f(data, stat.by = "item", group.by = "side", value.by = "score", type = "box")
    lapply(seq_along(p), function(i) p[[i]]$data)
  }
  expect_identical(run(fn, d), run(PlotButterfly2, d))
  d$item[1L] <- NA
  expect_identical(nrow(run(PlotButterfly2, d)[[1L]]), 4L)
})

test_that("balanced butterfly columns skip padding their row indices", {
  d <- data.frame(item = rep(c("A", "A", "B", "B"), 2L),
                  side = rep(c("L", "R"), each = 4L), score = seq_len(8L))
  fn <- PlotButterfly2
  environment(fn) <- list2env(list(`[` = function(x, i, ...) {
    if (identical(substitute(i), quote(padding)) && length(x) == length(i))
      stop("padded already full butterfly sample indices")
    base::`[`(x, i, ...)
  }), parent = environment(fn))
  run <- function(f, data) {
    p <- f(data, stat.by = "item", group.by = "side", value.by = "score", type = "box")
    lapply(seq_along(p), function(i) p[[i]]$data$Value)
  }
  expect_identical(run(fn, d), run(PlotButterfly2, d))
  d <- d[-1L, ]
  expect_identical(run(fn, d), run(PlotButterfly2, d))
})

test_that("missing butterfly wing values get a grouping diagnostic", {
  d <- data.frame(category = rep(c("A", "B"), 2L), fill = "count",
                  score = 1:4, wing = c("left", "left", NA, NA))
  draw <- function(d) PlotButterfly(d, stat.by = "category", fill.by = "fill",
    value.by = "score", group.by = "wing")
  expect_error(draw(d), "group.by.*missing group values")
  d$wing <- addNA(factor(d$wing))
  expect_error(draw(d), "group.by.*missing group values")
  d$wing <- rep(c("left", "right"), each = 2L)
  expect_no_error(draw(d))
})

test_that("complete ordinary butterfly score blocks skip missing masks", {
  d <- data.frame(category = rep(letters[1:5], 2L), fill = "total",
                  score = c(12:16, rep(6L, 5L)), wing = rep(c("L", "R"), each = 5L))
  fn <- PlotButterfly
  environment(fn) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(values)) && length(x) == 5L && !anyNA(x))
      stop("allocated missing flags for a complete butterfly score block")
    base::is.na(x)
  }), parent = environment(fn))
  run <- function(f, d) {
    p <- f(d, stat.by = "category", fill.by = "fill", value.by = "score",
      group.by = "wing", minmax = TRUE)
    lapply(seq_along(p), function(i) p[[i]]$data)
  }
  expect_identical(run(fn, d), run(PlotButterfly, d))
  d$score[2L] <- NA_integer_
  expect_identical(run(fn, d), run(PlotButterfly, d))
})

test_that("plain categories bypass time key discovery", {
  fn <- .butterfly_category_labels
  environment(fn) <- list2env(list(.cat_time_key = function(x, ...) {
    if (!is.object(x)) stop("computed a time key for an ordinary category")
    .cat_time_key(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(stats::setNames(c("NA", "close"), c("a", "b"))),
                   stats::setNames(c("NA", "close"), c("a", "b")))
  expect_identical(fn(c(1 + 2^-52, 1)), c("1.0000000000000002", "1"))
  days <- as.Date(c("2026-11-20", "2026-11-23"))
  expect_identical(fn(days), days)
})

test_that("plain butterfly palette names allocate a duplicate list only on failure", {
  fn <- PlotButterfly
  environment(fn) <- list2env(list(duplicated = function(x, ...) {
    if (identical(substitute(x), quote(palette_names)) && !anyDuplicated(x))
      stop("built duplicate flags for unique butterfly palette names")
    base::duplicated(x, ...)
  }), parent = environment(fn))
  d <- data.frame(var = rep(c("a", "b"), 2L), wing = rep(c("left", "right"), each = 2L),
                  score = c(1, 2, 3, 4))
  call <- function(pal) fn(d, stat.by = "var", value.by = "score", group.by = "wing", fill.by = "var",
                           palette = pal)
  expect_s3_class(call(c(a = "red", b = "blue")), "patchwork")
  expect_error(call(c(a = "red", a = "blue")), "duplicate names")
})

test_that("complete merged butterfly bar scores reuse their values", {
  fn <- PlotButterfly
  environment(fn) <- list2env(list("is.na" = function(x) {
    if (identical(substitute(x), quote(data[[value.by]])) && !anyNA(x)) stop("unnecessary is.na in PlotButterfly")
    base::is.na(x)
  }), parent = environment(fn))
  d <- expand.grid(category = c("A", "B"), side = c("left", "right"), fill = c("u", "v"))
  d$score <- 1:8
  run <- function(f, d) f(d, stat.by = "category", group.by = "side", value.by = "score", fill.by = "fill", type = "bar")
  ref <- run(PlotButterfly, d)
  p <- run(fn, d)
  expect_identical(p[[1L]]$data, ref[[1L]]$data)
  d <- d[-1L, ]
  expect_identical(run(fn, d)[[1L]]$data, run(PlotButterfly, d)[[1L]]$data)
})

test_that("already increasing numeric category keys are retained without deduplication", {
  fn <- .butterfly_category_labels
  environment(fn) <- list2env(list("unique" = function(x, ...) {
    if (identical(substitute(x), quote(raw)) && isFALSE(is.unsorted(x, strictly = TRUE))) stop("unexpected unique in .butterfly_category_labels")
    base::unique(x, ...)
  }), parent = environment(fn))
  x <- setNames(seq(.1, 300, length.out = 1000L), seq_len(1000L))
  expect_identical(fn(x), x)
  x <- c(1, 1 + .Machine$double.eps, 2)
  expect_identical(fn(x), .butterfly_category_labels(x))
  expect_false(anyDuplicated(fn(x)) > 0L)
})

test_that("complete gradient scores use their endpoints directly", {
  fn <- PlotButterfly2
  environment(fn) <- list2env(list("is.finite" = function(x) {
    if (identical(substitute(x), quote(gradient_values)) && length(x) > 2L && all(base::is.finite(x))) stop("unexpected is.finite in PlotButterfly2")
    base::is.finite(x)
  }), parent = environment(fn))
  d <- data.frame(cat = rep(c("A", "B"), 6L), side = rep(c("left", "right"), each = 6L),
    score = 1:12, fill = rep(c("one", "two"), 6L))
  run <- function(f, d) suppressMessages(f(d, stat.by = "cat", group.by = "side", value.by = "score",
    fill.by = "fill", type = "beeswarm", color_by = "logFC"))
  ranges <- function(p) lapply(seq_along(p), function(i) p[[i]]$scales$get_scales("colour")$limits)
  expect_identical(ranges(run(fn, d)), ranges(run(PlotButterfly2, d)))
  d$score[1L] <- NA_integer_
  expect_identical(ranges(run(fn, d)), ranges(run(PlotButterfly2, d)))
})

test_that("complete named butterfly palettes avoid verifying the same coverage twice", {
  fn <- PlotButterfly
  environment(fn) <- list2env(list("%in%" = function(x, table) {
    if (identical(substitute(x), quote(categories)) &&
        identical(substitute(table), quote(palette_names)) && all(base::"%in%"(x, table))) stop("unexpected %in% in PlotButterfly")
    base::"%in%"(x, table)
  }), parent = environment(fn))
  d <- expand.grid(cat = c("A", "B"), side = c("left", "right"), fill = c("x", "y"))
  d$score <- 1:8
  run <- function(f) f(d, stat.by = "cat", group.by = "side", value.by = "score", fill.by = "fill",
    palette = c(x = "red", y = "blue"), type = "bar")
  expect_identical(run(fn)[[1L]]$data, run(PlotButterfly)[[1L]]$data)
})

test_that("two complete factor wings derive their observed order from the first row", {
  fn <- PlotButterfly2
  environment(fn) <- list2env(list("unique" = function(x, ...) {
    if (identical(substitute(x), quote(wing_codes)) && !anyNA(x) && length(x) > 100L) stop("unexpected unique in PlotButterfly2")
    base::unique(x, ...)
  }), parent = environment(fn))
  d <- data.frame(feature = rep(c("a", "b"), 60L), score = rep(1:15, 8L),
    wing = factor(rep(c("right", "left"), each = 60L), levels = c("left", "right")))
  out <- fn(d, "feature", "score", "wing", type = "box")
  expect_equal(out[[1L]]$labels$title, "right")
  expect_equal(out[[2L]]$labels$title, "left")
  d$wing[1L] <- NA
  expect_error(fn(d, "feature", "score", "wing", type = "box"), "missing group values")
})

test_that("one distinct native time label needs no representative match", {
  fn <- .butterfly_category_labels
  environment(fn) <- list2env(list("match" = function(x, table, ...) {
    if (identical(substitute(x), quote(distinct)) && length(x) == 1L && length(table) > 100L) stop("unexpected match in .butterfly_category_labels")
    base::match(x, table, ...)
  }), parent = environment(fn))
  d <- rep(as.POSIXct("2022-07-01 16:00:00", tz = "UTC"), 500L)
  expect_identical(fn(d), d)
  date <- rep(as.Date(NA_character_), 500L)
  expect_identical(fn(date), date)
  distinct <- as.POSIXct(c(1636263000, 1636266600), origin = "1970-01-01", tz = "America/New_York")
  expect_identical(fn(rep(distinct, 80L)), .butterfly_category_labels(rep(distinct, 80L)))
})

test_that("butterfly2 wide delegates pad only to the longest shared category", {
  left <- data.frame(category = c("A", "A", "B", rep("left-only", 50L)),
                     wing = "left", score = seq_len(53L))
  right <- data.frame(category = c("A", "B", "B", "B", rep("right-only", 20L)),
                      wing = "right", score = seq_len(24L))
  captured <- list()
  original <- PlotButterfly
  wrapper <- function(type, data.left, data.right, ...) {
    captured <<- list(left = data.left, right = data.right)
    original(type = type, data.left = data.left, data.right = data.right, ...)
  }
  testthat::local_mocked_bindings(PlotButterfly = wrapper, .package = "UtilsR")
  PlotButterfly2(rbind(left, right), stat.by = "category", value.by = "score",
                 group.by = "wing", type = "box")
  expect_identical(captured$left, data.frame(A = c(1L, 2L), B = c(3L, NA_integer_)))
  expect_identical(captured$right, data.frame(A = c(1L, NA_integer_, NA_integer_), B = 2:4))
})

test_that("butterfly2 aligns categories when one wing lacks a category", {
  d <- data.frame(category = rep(c("left-only", "shared", "right-only"), each = 3L),
                  wing = rep(c("left", "right"), times = c(5L, 4L)),
                  score = seq_len(9L), subgroup = "one")
  p <- PlotButterfly2(d, stat.by = "category", value.by = "score", group.by = "wing",
                     fill.by = "subgroup", type = "box")
  expected <- c("left-only", "shared", "right-only")
  for (i in 1:2) {
    built <- ggplot2::ggplot_build(p[[i]])
    expect_equal(as.character(built$layout$panel_params[[1L]]$y$get_breaks()), expected)
  }
})

test_that("Group butterfly min-max scaling without a factor product", {
  d <- expand.grid(category = c("z", "x", "y"), fill = c("High", "Low"), side = c("L", "R"),
    stringsAsFactors = FALSE)
  d$score <- rep(c(3, 8, 13), length.out = nrow(d))
  d$fill <- factor(d$fill, levels = c("Low", "unused", "High"))
  d$side <- ordered(d$side, levels = c("R", "unused", "L"))
  f <- PlotButterfly
  environment(f) <- list2env(list(interaction = function(...) stop("built a butterfly interaction factor")),
    parent = environment(f))
  run <- function(fn) {
    p <- fn(type = "bar", data = d, stat.by = "category", fill.by = "fill",
              group.by = "side", value.by = "score", minmax = TRUE)
    lapply(seq_along(p), function(i) p[[i]]$data)
  }
  expect_identical(run(f), run(PlotButterfly))
})

test_that("Single-category butterfly wings reuse observed row positions", {
  d <- data.frame(category = factor("one"), score = c(1:128, 3:130),
                  group = rep(c("left", "right"), each = 128L))
  f <- PlotButterfly2
  environment(f) <- list2env(list(intersect = function(x, y) {
    if (length(x) == 128L && length(y) == 128L) stop("intersected a known butterfly category")
    base::intersect(x, y)
  }), parent = environment(f))
  call <- function(f) suppressMessages(f(d, "category", "score", "group"))
  expected <- call(PlotButterfly2)
  got <- call(f)
  expect_identical(got[[1L]]$data, expected[[1L]]$data)
  expect_identical(got[[2L]]$data, expected[[2L]]$data)
})

test_that("Butterfly category order is preserved without decoding every factor row", {
  n <- 1600L
  d <- data.frame(category = factor(rep(c("beta", "alpha"), length.out = n),
                                    levels = c("alpha", "unused", "beta")),
                  score = seq_len(n) / n,
                  group = rep(c("Left", "Right"), each = n / 2L),
                  fill = factor(rep(c("one", "two"), length.out = n)))
  f <- PlotButterfly2
  environment(f) <- list2env(list(as.character = function(x, ...) {
    if (identical(substitute(x), quote(data[[stat.by]])) && length(x) == n)
      stop("decoded every butterfly category label")
    base::as.character(x, ...)
  }), parent = environment(f))
  run <- function(fn) suppressMessages(fn(d, "category", "score", "group", fill.by = "fill", type = "box"))
  expect_identical(levels(run(f)[[1L]]$data$category), levels(run(PlotButterfly2)[[1L]]$data$category))
  expect_identical(levels(run(f)[[1L]]$data$category), c("beta", "alpha"))
})

test_that("Repeated butterfly fills keep encounter order with missing values", {
  n <- 1600L
  d <- data.frame(category = rep(c("a", "b"), length.out = n), score = seq_len(n) / n,
                  group = rep(c("Left", "Right"), each = n / 2L),
                  fill = rep(c("second", "first", NA_character_), length.out = n))
  f <- PlotButterfly2
  environment(f) <- list2env(list(factor = function(x, ...) {
    if (identical(substitute(x), quote(data[[fill.by]])) && length(x) >= 1024L)
      stop("rebuilt repeated butterfly fill labels")
    base::factor(x, ...)
  }), parent = environment(f))
  run <- function(fn) suppressMessages(fn(d, "category", "score", "group", fill.by = "fill", type = "box"))
  expect_identical(run(f)[[1L]]$data, run(PlotButterfly2)[[1L]]$data)
})

test_that("Uniform numeric category labels preserve the original values and names", {
  x <- stats::setNames(rep.int(3.14159, 4096L), paste0("row", seq_len(4096L)))
  fn <- .butterfly_category_labels
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(raw)) && length(x) == 4096L && !anyNA(x))
      stop("collected distinct labels for a uniform category")
    base::unique(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(x), x)
  x[6L] <- NA_real_
  expect_identical(fn(x), .butterfly_category_labels(x))
})

test_that("Wide butterfly columns retain category order and padded rows", {
  data <- data.frame(stat = c("c", "a", "a", "c", "a", "a", "c", "c", "a"),
    value = c(13L, 18L, 21L, 32L, 37L, 39L, 42L, 46L, 51L), group = rep(c("L", "R"), c(4L, 5L)))
  f <- PlotButterfly2
  environment(f) <- list2env(list(as.data.frame = function(x, ...) {
    if (identical(substitute(x), quote(unname(mat)))) stop("coerced ordinary wide butterfly columns")
    base::as.data.frame(x, ...)
  }), parent = environment(f))
  run <- function(fn) {
    p <- butterfly_without_text_warning(fn(data, stat.by = "stat", value.by = "value", group.by = "group",
                                           type = "violin"))
    lapply(1:2, function(i) p[[i]]$data)
  }
  expect_identical(run(f), run(PlotButterfly2))
})

test_that("Grouped butterflies resolve palette names without an attached registry binding", {
  d <- data.frame(stat = rep(c("A", "B"), 6L), v = seq_len(12L),
                  side = rep(c("L", "R"), each = 6L), fill = rep(c("X", "Y"), 6L))
  f <- PlotButterfly2
  e <- new.env(parent = environment(f))
  makeActiveBinding("palette_list", function() stop("used a bare butterfly palette list"), e)
  environment(f) <- e
  draw <- function(fn, palette) butterfly_without_text_warning(fn(d, "stat", "v", "side",
    fill.by = "fill", palette = palette, type = "violin"))
  for (palette in c("RdBu", "#102030BB")) {
    expect_identical(draw(f, palette)[[1L]]$data, draw(PlotButterfly2, palette)[[1L]]$data)
    expect_identical(draw(f, palette)[[1L]]$scales$get_scales("fill")$palette(2L),
                     draw(PlotButterfly2, palette)[[1L]]$scales$get_scales("fill")$palette(2L))
  }
})

test_that("Butterfly category and fill aliases share one observed label scan", {
  d <- data.frame(category = factor(rep(c("b", "a", "b"), 20L)), value = seq_len(60L),
                  side = factor(rep(c("L", "R"), each = 30L)))
  f <- PlotButterfly
  scans <- 0L
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(as.integer(x))) && identical(x, as.integer(d$category))) {
      scans <<- scans + 1L
      if (scans > 1L) stop("rescanned shared category and fill labels")
    }
    base::unique(x, ...)
  }), parent = environment(f))
  run <- function(fn) {
    p <- butterfly_without_text_warning(fn(d, stat.by = "category", fill.by = "category",
      value.by = "value", group.by = "side", type = "bar"))
    lapply(1:2, function(i) p[[i]]$data)
  }
  expect_identical(run(f), run(PlotButterfly))
  expect_identical(scans, 1L)
})

test_that("Butterfly grid labels follow ordered factor codes directly", {
  n <- 1100L
  d <- data.frame(category = factor(seq_len(n), levels = seq_len(2L * n)),
                  value = seq_len(n) / n, side = rep(c("L", "R"), n / 2))
  f <- PlotButterfly
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(as.integer(x))) && length(x) == n)
      stop("hashed every ordered butterfly factor code")
    base::unique(x, ...)
  }), parent = environment(f))
  run <- function(fn) fn(d, stat.by = "category", fill.by = "side",
                         value.by = "value", group.by = "side")
  expect_identical(run(f)[[1L]]$data, run(PlotButterfly)[[1L]]$data)
  expect_identical(run(f)[[2L]]$data, run(PlotButterfly)[[2L]]$data)
})

test_that("Uniform butterfly side colours collapse before recycling to the grid", {
  d <- data.frame(category = rep(letters[1:8], each = 8L), side = rep(c("L", "R"), 32L),
                  value = seq_len(64L))
  f <- PlotButterfly2
  environment(f) <- list2env(list(rep_len = function(x, length.out) {
    if (identical(substitute(x), quote(text.colors))) stop("recycled uniform butterfly label colours")
    base::rep_len(x, length.out)
  }), parent = environment(f))
  run <- function(fn) fn(d, "category", "value", "side", fill.by = "category", type = "box",
                          text.colors = c("red", "red"))
  expect_identical(run(f)[[1L]]$theme$axis.text.y, run(PlotButterfly2)[[1L]]$theme$axis.text.y)
})

test_that("Logical butterfly wings retain their first-seen title and panel rows", {
  n <- 1200L
  d <- data.frame(feature = factor(rep(c("a", "b"), n / 2L)),
                  score = seq_len(n) / 8, wing = rep(c(TRUE, FALSE), each = n / 2L))
  f <- PlotButterfly2
  environment(f) <- list2env(list(as.character = function(x, ...) {
    if (identical(substitute(x), quote(group)) && is.logical(x) && length(x) == n)
      stop("converted every logical butterfly wing")
    base::as.character(x, ...)
  }), parent = environment(f))
  run <- function(fn) fn(d, "feature", "score", "wing", type = "box")
  actual <- run(f)
  expected <- run(PlotButterfly2)
  for (i in 1:2) expect_identical(actual[[i]]$data, expected[[i]]$data)
  expect_identical(actual[[1L]]$labels$title, "TRUE")
  expect_identical(actual[[2L]]$labels$title, "FALSE")
})

test_that("Butterfly wings retain their data with a long repeated text category", {
  d <- data.frame(item = rep.int("single feature", 1260L),
                  value = seq_len(1260L) / 8,
                  group = factor(rep(c("left", "right"), each = 630L)))
  run <- function() PlotButterfly2(d, "item", "value", "group", type = "box")
  expected <- run()
  ids <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.character(x) && length(x) == 1260L) stop("hashed one text category for both butterfly wings")
    ids(x, ...)
  }, .package = "vctrs")
  actual <- run()
  for (i in 1:2) expect_identical(actual[[i]]$data, expected[[i]]$data)
})

test_that("Ordered subday Date categories retain their precise unique labels", {
  n <- 1500L
  x <- as.Date("2024-01-01") + seq_len(n) / 10
  f <- .butterfly_category_labels
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(key)) && length(x) == n)
      stop("hashed ascending distinct Date category keys")
    base::unique(x, ...)
  }), parent = environment(f))
  expected <- .butterfly_category_labels(x)
  expect_identical(f(x), expected)
  expect_equal(anyDuplicated(expected), 0L)
})

test_that("Decreasing fractional dates retain the butterfly display identities", {
  n <- 1250L
  x <- as.Date("2025-10-06") - 0.125 * seq_len(n)
  f <- .butterfly_category_labels
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(key))) stop("hashed distinct decreasing butterfly date keys")
    base::unique(x, ...)
  }), parent = environment(f))
  expect_identical(f(x), .butterfly_category_labels(x))
  expect_length(unique(f(x)), n)
})

test_that("Aligned filled butterfly categories keep their order and class", {
  n <- 1200L
  category <- ordered(rep(c("one", "two"), length.out = n), levels = c("one", "two"))
  d <- data.frame(item = category, wing = rep(c("left", "right"), each = n / 2L),
                  score = seq_len(n) / n, fill = rep(c("sample", "reference"), each = 3L))
  f <- PlotButterfly2
  environment(f) <- list2env(list(factor = function(x, ...) {
    if (identical(x, category)) stop("rebuilt an already aligned butterfly factor")
    base::factor(x, ...)
  }), parent = environment(f))
  draw <- function(fn) suppressMessages(fn(d, "item", "score", "wing", fill.by = "fill", type = "box"))
  want <- draw(PlotButterfly2)
  out <- draw(f)
  for (i in 1:2) expect_identical(out[[i]]$data, want[[i]]$data)
})

test_that("Ordered butterfly min-max strata retain exact scaled values", {
  d <- data.frame(wing = factor(rep(c("L", "R"), each = 600L)),
                  fill = factor(rep(c("a", "b"), each = 1200L)),
                  category = factor(rep(letters[1:6], 400L)), score = rep(c(3, 4, 9, NA, -7), 480L))
  fn <- PlotButterfly
  environment(fn) <- list2env(list(split = function(x, ...) {
    if (identical(substitute(x), quote(seq_len(nrow(data))))) stop("split every ordered min-max row")
    base::split(x, ...)
  }), parent = environment(fn))
  draw <- function(f) f(d, stat.by = "category", fill.by = "fill", value.by = "score",
                        group.by = "wing", type = "bar", minmax = TRUE)
  p <- draw(fn)
  q <- draw(PlotButterfly)
  expect_identical(lapply(1:2, function(i) p[[i]]$data), lapply(1:2, function(i) q[[i]]$data))
})

test_that("Repeated ordered calendar category labels bypass full exact keys", {
  day <- as.Date(rep(c(-150, 8, 11), c(339L, 419L, 690L)), origin = "1970-01-01")
  instant <- as.POSIXct(rep(c(-1000, .7, 10), c(510L, 470L, 498L)),
                        origin = "1970-01-01", tz = "UTC")
  fn <- .butterfly_category_labels
  environment(fn) <- list2env(list(.cat_time_key = function(x, ...) {
    if (length(x) >= 1024L) stop("formatted an entire ordered calendar key")
    .cat_time_key(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(day), day)
  expect_identical(fn(instant), instant)
})

test_that("Two complete butterfly factor wings retain first observed group order", {
  d <- data.frame(stat = rep(c("a", "b", "c"), 480L), score = seq_len(1440L) / 5.3,
                  side = ordered(rep(c("R", "L"), 720L), levels = c("L", "R")))
  fn <- PlotButterfly
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(as.integer(x))) && length(x) == nrow(d))
      stop("deduplicated both complete butterfly wings")
    base::unique(x, ...)
  }), parent = environment(fn))
  draw <- function(f) f(d, stat.by = "stat", fill.by = "stat", value.by = "score", group.by = "side", type = "bar")
  p <- draw(fn)
  q <- draw(PlotButterfly)
  expect_identical(lapply(seq_along(p), function(i) p[[i]]$data),
                   lapply(seq_along(q), function(i) q[[i]]$data))
})

test_that("Delegated butterfly wings only split common categories", {
  left <- data.frame(category = c("z", "right-shared", "z", rep("left-private", 160L)),
                     group = "L", score = 1:163)
  right <- data.frame(category = c("right-shared", "z", "z", rep("right-private", 75L)),
                      group = "R", score = 1:78)
  d <- rbind(left, right)
  run <- function(f) f(d, "category", "score", "group", type = "box")
  get_data <- function(p) lapply(seq_along(p), function(i) p[[i]]$data)
  want <- get_data(run(PlotButterfly2))
  f <- PlotButterfly2
  environment(f) <- list2env(list(split = function(x, f, ...) {
    if (identical(substitute(x), quote(index)) &&
        (!is.factor(f) || nlevels(f) != 2L || !anyNA(f)))
      stop("split all private butterfly categories")
    base::split(x, f, ...)
  }), parent = environment(f))
  expect_identical(get_data(run(f)), want)
})

test_that("Descending calendar categories avoid a full key vector", {
  x <- as.Date(rep(c(1179, 1065, 44, -31), each = 480L), origin = "1970-01-01")
  fn <- .butterfly_category_labels
  environment(fn) <- list2env(list(.cat_time_key = function(x) {
    stop("computed every descending calendar key")
  }), parent = environment(fn))
  expect_identical(fn(x), x)
  collision <- structure(rep(c(1636266600, 1636263000), each = 600L),
                         class = c("POSIXct", "POSIXt"), tzone = "America/New_York")
  expect_true(is.character(.butterfly_category_labels(collision)))
  expect_identical(length(unique(.butterfly_category_labels(collision))), 2L)
})

test_that("Filled butterfly wings keep exact calendar group rows", {
  values <- list(
    structure(c(1.25, 2.75), class = "Date"),
    structure(c(1704081600.125, 1704103800.625),
              class = c("POSIXct", "POSIXt"), tzone = "America/New_York"),
    as.difftime(c(12, 32), units = "mins"),
    ordered(c("Left", "Right"), levels = c("Right", "unused", "Left")),
    c(TRUE, FALSE)
  )
  for (g in values) {
    d <- data.frame(wing = rep(g, each = 4L), category = rep(c("A", "B"), 4L),
                    fill = factor(rep(c("f1", "f2"), each = 2L, times = 2L)), score = 1:8)
    p <- PlotButterfly2(d, "category", "score", "wing", fill.by = "fill", type = "box")
    expect_identical(p[[1L]]$data$score, 1:4)
    expect_identical(p[[2L]]$data$score, 5:8)
  }
})

test_that("Butterfly wings encode complete logical fills with native codes", {
  n <- 1400L
  d <- data.frame(category = rep(c("A", "z"), length.out = n), value = seq_len(n) / n,
                  wing = rep(c("left", "right"), each = n / 2L),
                  subgroup = rep(c(TRUE, FALSE, TRUE, TRUE), length.out = n))
  run <- function(f, data) f(data, "category", "value", "wing", type = "box", fill.by = "subgroup")
  layers <- function(x) lapply(seq_along(x), function(j) x[[j]]$data)
  f <- PlotButterfly2
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(fill_values)) && length(x) == n)
      stop("deduplicated every butterfly fill row")
    base::unique(x, ...)
  }), parent = environment(f))
  for (mode in c("logical", "integer")) {
    if (mode == "integer") d$subgroup <- c(23L, 11L)[d$subgroup + 1L]
    expect_identical(layers(run(f, d)), layers(run(PlotButterfly2, d)))
  }
})

test_that("Large calendar butterfly wings only format representative group labels", {
  n <- 1400L
  g <- as.Date(rep(c(17.5, 99.25), each = n / 2L), origin = "1970-01-01")
  d <- data.frame(wing = g, category = rep(c("a", "b"), length.out = n),
                  fill = "one", value = seq_len(n))
  f <- PlotButterfly2
  environment(f) <- list2env(list(as.character = function(x, ...) {
    if (identical(substitute(x), quote(group)) && length(x) == n)
      stop("formatted every calendar wing group label")
    base::as.character(x, ...)
  }), parent = environment(f))
  run <- function(fn) {
    p <- fn(d, "category", "value", "wing", type = "box", fill.by = "fill")
    lapply(seq_along(p), function(i) list(data = p[[i]]$data, title = p[[i]]$labels$title))
  }
  expect_identical(run(f), run(PlotButterfly2))
})

test_that("Shared butterfly guides show actual keys for both wings", {
  d <- data.frame(value = seq_len(16L), category = "category",
                  wing = rep(c("left", "right"), each = 8L),
                  fill = factor(rep(c("left only", "right only"), each = 8L),
                                levels = c("left only", "unused", "right only")))
  has_key <- function(g) {
    if (inherits(g, c("zeroGrob", "null"))) return(FALSE)
    if (inherits(g, "gTree")) return(any(vapply(g$children, has_key, logical(1))))
    TRUE
  }
  for (type in c("box", "violin", "violin_box")) {
    p <- PlotButterfly2(d, "category", "value", "wing", fill.by = "fill", type = type)
    left <- ggplot2::ggplot_build(p[[1L]])
    scale <- left$plot$scales$get_scales("fill")
    expect_identical(as.vector(scale$get_breaks()), c("left only", "right only"))
    gt <- ggplot2::ggplotGrob(p[[1L]])
    boxes <- gt$grobs[startsWith(gt$layout$name, "guide-box")]
    visible <- Filter(function(g) inherits(g, "gtable"), boxes)
    legend <- visible[[1L]]
    guide <- legend$grobs[[which(legend$layout$name == "guides")[[1L]]]]
    keys <- guide$grobs[startsWith(guide$layout$name, "key")]
    expect_equal(sum(vapply(keys, has_key, logical(1))), 2L)
  }
})

test_that("Long logical butterfly labels encode their observed order once", {
  n <- 1300L
  d <- data.frame(group = rep(c(TRUE, FALSE), each = n / 2L),
                  stat = rep(c("z", "x"), length.out = n),
                  fill = rep(c(FALSE, TRUE, TRUE), length.out = n), value = seq_len(n) / n)
  f <- PlotButterfly
  environment(f) <- list2env(list(as.character = function(x, ...) {
    if (identical(substitute(x), quote(x)) && is.logical(x) && length(x) == n)
      stop("formatted every logical butterfly label")
    base::as.character(x, ...)
  }), parent = environment(f))
  draw <- function(fn) {
    p <- fn(type = "bar", data = d, stat.by = "stat", group.by = "group",
            fill.by = "fill", value.by = "value")
    lapply(seq_along(p), function(i) p[[i]]$data)
  }
  expect_identical(draw(f), draw(PlotButterfly))
})

test_that("Wide numeric butterfly scores pivot in their original row and category order", {
  n <- 1250L
  l <- data.frame(c(NA_integer_, seq_len(n - 1L)), (seq_len(n) - 20L) / 5)
  names(l) <- c("z", "")
  r <- l
  r[[2L]] <- rev(r[[2L]])
  draw <- function() {
    p <- PlotButterfly(type = "violin", data.left = l, data.right = r)
    lapply(seq_along(p), function(i) p[[i]]$data)
  }
  want <- draw()
  pivot <- tidyr::pivot_longer
  local_mocked_bindings(pivot_longer = function(data, ...) {
    if (nrow(data) == n) stop("called a generic pivot for the long butterfly scores")
    pivot(data, ...)
  }, .package = "tidyr")
  expect_identical(draw(), want)
})

test_that("Reversed butterfly scaling groups retain the same scores and row order", {
  n <- 1400L
  d <- data.frame(group = factor(rep(c("B", "A", "B", "A"), each = n / 4L), levels = c("A", "B")),
                  fill = factor(rep(c("high", "low"), each = n / 2L), levels = c("low", "high")),
                  stat = rep(c("x", "y"), length.out = n), score = seq_len(n) ^ .5)
  f <- PlotButterfly
  environment(f) <- list2env(list(split = function(x, f, ...) {
    if (identical(substitute(f), quote(strata)) && length(x) == n)
      stop("split all rows in descending butterfly scaling groups")
    base::split(x, f, ...)
  }), parent = environment(f))
  draw <- function(fn) {
    p <- fn(type = "bar", data = d, stat.by = "stat", value.by = "score",
            group.by = "group", fill.by = "fill", minmax = TRUE)
    lapply(seq_along(p), function(i) p[[i]]$data)
  }
  expect_identical(draw(f), draw(PlotButterfly))
})

test_that("Complete ordinary butterfly labels need no row filtering mask", {
  d <- data.frame(item = rep(c("A", "B"), 80L), wing = rep(c("left", "right"), each = 80L),
                  value = seq_len(160L))
  run <- function(f) {
    p <- f(d, "item", "value", "wing", type = "box")
    lapply(seq_len(2L), function(i) p[[i]]$data)
  }
  expected <- run(PlotButterfly2)
  draw <- PlotButterfly2
  environment(draw) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(category)) && length(x) == nrow(d))
      stop("allocated an unused butterfly category mask")
    base::is.na(x)
  }), parent = environment(draw))
  expect_identical(run(draw), expected)
})

test_that("Chronological butterfly wings use their two observed boundaries", {
  n <- 1600L
  d <- data.frame(item = rep(c("A", "B"), n / 2L), value = seq_len(n),
    wing = rep(as.Date(c("2020-01-01", "2020-02-01")), each = n / 2L))
  draw <- function(f) {
    p <- f(d, "item", "value", "wing", type = "box")
    lapply(seq_len(2L), function(i) p[[i]]$data)
  }
  expected <- draw(PlotButterfly2)
  fn <- PlotButterfly2
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(wing_codes)) && length(x) == n)
      stop("hashed a complete chronological butterfly wing")
    base::unique(x, ...)
  }), parent = environment(fn))
  expect_identical(draw(fn), expected)
})

test_that("Chronological butterfly wings avoid matching their full time column", {
  n <- 1024L
  data <- data.frame(item = rep(c("a", "b"), length.out = n),
                     value = seq_len(n) / n,
                     time = as.POSIXct("2025-03-01 20:00", tz = "America/New_York") +
                       rep(c(3600, 0), each = n / 2L))
  reference <- PlotButterfly2
  draw <- reference
  environment(draw) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(table), quote(wing_codes))) stop("rematched butterfly wing times")
    base::match(x, table, ...)
  }), parent = environment(reference))
  expected <- suppressMessages(reference(data, "item", "value", "time"))
  actual <- suppressMessages(draw(data, "item", "value", "time"))
  expect_identical(actual$data, expected$data)
  expect_identical(actual$labels, expected$labels)
})

test_that("Descending calendar butterfly groups use their contiguous boundary", {
  n <- 1400L
  d <- data.frame(item = rep(c("a", "b"), length.out = n), value = seq_len(n),
                  wing = as.Date("2025-01-01") + rep(c(2, 1), each = n / 2L))
  fn <- PlotButterfly2
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(wing_codes))) stop("built a descending butterfly wing dictionary")
    base::unique(x, ...)
  }), parent = environment(fn))
  draw <- function(f) suppressMessages(f(d, "item", "value", "wing"))
  expect_identical(draw(fn)$data, draw(PlotButterfly2)$data)
  expect_identical(draw(fn)$labels, draw(PlotButterfly2)$labels)
})

test_that("Repeated wide butterfly columns keep row-major score order", {
  v <- c(NA_integer_, seq_len(1299L))
  wide <- vctrs::new_data_frame(list(a = v, b = v, c = v))
  f <- PlotButterfly
  environment(f) <- list2env(list(do.call = function(what, args, ...) {
    if (identical(what, base::rbind) && length(args) == 3L)
      stop("bound repeated butterfly values into a temporary matrix")
    base::do.call(what, args, ...)
  }), parent = environment(f))
  draw <- function(fn) {
    p <- fn(type = "violin", data.left = wide, data.right = wide)
    lapply(seq_along(p), function(i) p[[i]]$data)
  }
  expect_identical(draw(f), draw(PlotButterfly))
})

test_that("Butterfly violin means pool plain numeric wings without temporary frames", {
  left <- data.frame(a = c(NA_integer_, 1:49), b = 51:100)
  right <- data.frame(a = seq(1, 3, length.out = 32L), b = seq(10, 20, length.out = 32L))
  f <- PlotButterfly
  environment(f) <- list2env(list(rbind = function(...) {
    if (all(vapply(list(...), function(x) is.data.frame(x) &&
        identical(names(x), c("Variable", "Value")), logical(1L))))
      stop("bound temporary butterfly mean tables")
    base::rbind(...)
  }), parent = environment(f))
  draw <- function(fn) {
    p <- fn(type = "violin", data.left = left, data.right = right, levels = "down")
    lapply(seq_along(p), function(i) p[[i]]$data)
  }
  expect_identical(draw(f), draw(PlotButterfly))
})

test_that("Adjacent time butterfly wings use their existing boundary instead of row masks", {
  n <- 1200L
  d <- data.frame(category = factor(rep(c("c", "b", "a"), length.out = n)),
                  score = seq_len(n) / 7,
                  wing = as.Date("2024-03-01") + rep(c(1L, 2L), each = n / 2L))
  f <- PlotButterfly2
  environment(f) <- list2env(list(which = function(x, ...) {
    expr <- substitute(x)
    if (is.call(expr) && identical(expr[[2L]], quote(wing_codes)))
      stop("built a full butterfly time group mask")
    base::which(x, ...)
  }), parent = environment(f))
  draw <- function(fn) {
    p <- fn(d, "category", "score", "wing")
    lapply(seq_along(p), function(i) p[[i]]$data)
  }
  expect_identical(draw(f), draw(PlotButterfly2))
})

test_that("Butterfly beeswarm fill levels are counted only once", {
  skip_if_not_installed("ggbeeswarm")
  d <- data.frame(cat = rep(c("c1", "c2"), 6L), score = as.numeric(1:12),
                  side = rep(c("right", "left"), each = 6L),
                  fill = factor(rep(c("r", "b"), 6L), levels = c("b", "unseen", "r")))
  run <- function(fn) fn(d, stat.by = "cat", value.by = "score", group.by = "side",
                         fill.by = "fill", type = "beeswarm", color_by = "logFC")
  ref <- run(PlotButterfly2)
  calls <- 0L
  fn <- PlotButterfly2
  environment(fn) <- list2env(list(.factor_tally = function(x) {
    if (identical(x, d$fill)) calls <<- calls + 1L
    .factor_tally(x)
  }), parent = environment(fn))
  result <- run(fn)
  expect_identical(calls, 1L)
  expect_identical(result[[1L]]$scales$get_scales("shape")$get_limits(),
                   ref[[1L]]$scales$get_scales("shape")$get_limits())
})

test_that("Delegated area violins need no replacement geometry", {
  d <- data.frame(cat = rep("one", 16L), score = as.numeric(1:16),
                  side = rep(c("a", "b"), each = 8L))
  run <- function(scale) PlotButterfly2(d, stat.by = "cat", value.by = "score",
    group.by = "side", type = "violin", violin.scale = scale)
  expect_true(all(vapply(1:2, function(i) {
    identical(run("area")[[i]]$layers[[1]]$stat_params$scale, "area")
  }, logical(1))))
  original <- ggplot2::geom_violin
  calls <- 0L
  local_mocked_bindings(geom_violin = function(...) {
    if ("scale" %in% names(list(...))) calls <<- calls + 1L
    original(...)
  }, .package = "ggplot2")
  area <- run("area")
  expect_identical(calls, 0L)
  expect_length(area, 2L)
  width <- run("width")
  expect_identical(calls, 2L)
  expect_identical(width[[1L]]$layers[[1L]]$stat_params$scale, "width")
})

test_that("Opposite endpoints identify two complete native butterfly wings", {
  n <- 1300L
  d <- data.frame(wings = factor(rep(c("a", "b"), each = n / 2L)),
                  features = factor(rep(letters[1:3], length.out = n)),
                  amount = rep(c(.1, .7, .9), length.out = n))
  f <- PlotButterfly2
  environment(f) <- list2env(list(min = function(..., na.rm = FALSE) {
    x <- list(...)
    if (length(x) == 1L && is.integer(x[[1L]]) && length(x[[1L]]) == n)
      stop("rescanned the two complete butterfly wings")
    base::min(..., na.rm = na.rm)
  }), parent = environment(f))
  result <- suppressMessages(f(d, stat.by = "features", value.by = "amount", group.by = "wings"))
  expect_s3_class(result, "patchwork")
})

test_that("Distinct ordered calendar labels do not need run lengths", {
  days <- as.Date("2024-01-01") + seq_len(1600L)
  local_mocked_bindings(vec_run_sizes = function(...) stop("encoded runs for unique calendar labels"),
                        .package = "vctrs")
  expect_identical(.butterfly_category_labels(days), days)
  expect_identical(.butterfly_category_labels(rev(days)), rev(days))
})

test_that("Aliased butterfly categories share label normalization", {
  value <- rep(c("type A", "type B"), 650L)
  d <- data.frame(category = value, fill = value,
                  group = rep(c("cohort A", "cohort B"), each = 650L),
                  score = seq_along(value) / 500)
  fn <- PlotButterfly2
  calls <- 0L
  normalize <- .butterfly_category_labels
  environment(fn) <- list2env(list(.butterfly_category_labels = function(x) {
    if (identical(x, value)) calls <<- calls + 1L
    normalize(x)
  }), parent = environment(fn))
  run <- function(f) f(d, stat.by = "category", value.by = "score", group.by = "group", fill.by = "fill")
  expect_identical(run(fn)$data, run(PlotButterfly2)$data)
  expect_identical(calls, 1L)
})

test_that("Alias butterfly logical wings use their two observed endpoints", {
  n <- 1240L
  d <- data.frame(wing = rep(c(TRUE, FALSE), n / 2L),
                  feature = factor(rep(c("A", "B"), each = n / 2L)),
                  value = seq_len(n) / n)
  f <- PlotButterfly2
  environment(f) <- list2env(list(all = function(..., na.rm = FALSE) {
    if (identical(substitute(list(...))[[2L]], quote(wing_codes)))
      stop("scanned complete alias butterfly wings to rediscover the end group")
    base::all(..., na.rm = na.rm)
  }), parent = environment(f))
  run <- function(fn) {
    p <- fn(d, stat.by = "feature", value.by = "value", group.by = "wing")
    lapply(seq_along(p), function(i) p[[i]][["data"]])
  }
  expect_identical(run(f), run(PlotButterfly2))
})

test_that("Opposite native flag endpoints resolve the butterfly wing order", {
  n <- 1280L
  d <- data.frame(wing = rep(c(TRUE, FALSE), n / 2L),
                  feature = rep(c("b", "a"), each = n / 2L),
                  value = seq_len(n) / n)
  f <- PlotButterfly
  environment(f) <- list2env(list(all = function(..., na.rm = FALSE) {
    if (identical(substitute(list(...))[[2L]], quote(x)) && length(list(...)[[1L]]) == n)
      stop("scanned butterfly wing flags after finding both endpoints")
    base::all(..., na.rm = na.rm)
  }), parent = environment(f))
  run <- function(fn) {
    p <- fn(d, stat.by = "feature", value.by = "value", group.by = "wing", fill.by = "feature")
    lapply(seq_along(p), function(i) p[[i]][["data"]])
  }
  expect_identical(run(f), run(PlotButterfly))
})

test_that("Wing fill limits reuse observed counts for missing values", {

  n <- 1400L
  d <- data.frame(feature = rep(letters[1:4], length.out = n), score = seq_len(n) / 13,
                  wing = rep(c("left", "right"), each = n / 2L),
                  fill = factor(rep(c("v1", "v2", NA), length.out = n)))
  f <- PlotButterfly2
  environment(f) <- list2env(list(anyNA = function(x, ...) {
    if (identical(substitute(x), quote(value)) && identical(x, d$fill))
      stop("rescanned observed fill values to find missing codes")
    base::anyNA(x, ...)
  }), parent = environment(f))
  draw <- function(fn) fn(d, stat.by = "feature", value.by = "score", group.by = "wing", fill.by = "fill")
  scale <- function(p) p[[1L]]$scales$get_scales("fill")$limits
  expect_identical(scale(draw(f)), scale(draw(PlotButterfly2)))

})

test_that("Sorted colliding dates reuse their measured display keys", {

  n <- 1300L
  x <- as.Date("2026-01-01") + seq_len(n) / 24
  f <- .butterfly_category_labels
  largest <- 0L
  environment(f) <- list2env(list(as.character = function(x, ...) {
    if (inherits(x, "Date")) largest <<- largest + length(x)
    base::as.character(x, ...)
  }), parent = environment(f))
  expect_identical(f(x), .butterfly_category_labels(x))
  expect_equal(largest, n)

})

test_that("Distinct decreasing numeric butterfly categories skip hashing", {

  x <- seq.int(1600, 1) + .125
  f <- .butterfly_category_labels
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(raw)) && length(x) == 1600L)
      stop("hashed already distinct decreasing numeric butterfly values")
    base::unique(x, ...)
  }), parent = environment(f))
  expect_identical(f(x), x)

})

test_that("Complete wing categories do not require stripped codes for filtering", {

  n <- 1320L
  d <- data.frame(feature = factor(rep(c("a", "b", "c"), length.out = n)),
                  score = rep(c(-1, 2, 3), length.out = n),
                  wing = rep(c("left", "right"), length.out = n))
  f <- PlotButterfly2
  environment(f) <- list2env(list(as.integer = function(x, ...) {
    if (identical(substitute(x), quote(category)) && length(x) == n &&
        !exists("keep", envir = parent.frame(), inherits = FALSE))
      stop("converted every wing category before checking its missing labels")
    base::as.integer(x, ...)
  }), parent = environment(f))
  p <- f(d, stat.by = "feature", value.by = "score", group.by = "wing")
  expect_identical(p[[1L]]$data, PlotButterfly2(d, stat.by = "feature", value.by = "score", group.by = "wing")[[1L]]$data)

})

test_that("Binary butterfly presence checks reuse native extrema", {
  f <- PlotButterfly
  environment(f) <- list2env(list("anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(unclass(x))) && length(x) == 1200L) stop("performed redundant work")
    base::"anyNA"(x, ...)
  }), parent = environment(f))
  d <- data.frame(cat = rep(c("a", "b", "c"), 400L),
                  wing = factor(rep(c("right", "left"), each = 600L)), value = seq_len(1200L))
  plot <- function(fn) fn(d, stat.by = "cat", fill.by = "wing", value.by = "value", group.by = "wing")[[1L]]$data
  expect_identical(plot(f), plot(PlotButterfly))
})

test_that("A complete single butterfly fill keeps the original scaling strata", {
  f <- PlotButterfly
  environment(f) <- list2env(list("as.integer" = function(x, ...) {
    if (identical(substitute(x), quote(fill_factor))) stop("performed redundant work")
    base::"as.integer"(x, ...)
  }), parent = environment(f))
  d <- data.frame(cat = rep(c("a", "b", "c"), 400L),
    wing = factor(rep(c("up", "down"), each = 600L)), fill = factor("fixed"),
    value = seq_len(1200L))
  plot <- function(fn) fn(d, stat.by = "cat", fill.by = "fill", value.by = "value",
    group.by = "wing", minmax = TRUE)[[1L]]$data
  expect_identical(plot(f), plot(PlotButterfly))
})

test_that("Distinct end colors exclude a uniform butterfly palette", {
  f <- PlotButterfly2
  environment(f) <- list2env(list("all" = function(x, ...) {
    if (identical(substitute(x), quote(text.colors == text.colors[[1L]]))) stop("performed redundant work")
    base::"all"(x, ...)
  }), parent = environment(f))
  d <- data.frame(category = rep(letters[1:8], each = 8L), side = rep(c("L", "R"), 32L),
                  value = seq_len(64L))
  run <- function(fn) suppressWarnings(fn(d, "category", "value", "side", fill.by = "category", type = "box",
                         text.colors = c("red", "blue")))[[1L]]$theme$axis.text.y
  expect_identical(run(f), run(PlotButterfly2))
})

test_that("Varying native butterfly strata avoid a missingness scan before scaling", {
  f <- PlotButterfly
  environment(f) <- list2env(list("anyNA" = function(x, ...) {
    if (identical(substitute(x), quote(values)) && length(x) == 560L) stop("performed redundant work")
    base::"anyNA"(x, ...)
  }), parent = environment(f))
  d <- data.frame(wing = factor(rep(c("L", "R"), each = 560L)),
                  cat = factor(rep(c("a", "b"), 560L)), score = seq_len(1120L) / 3)
  d$score[50L] <- NA_real_
  draw <- function(fn) {
    p <- fn(d, stat.by = "cat", fill.by = "wing", value.by = "score", group.by = "wing",
            type = "bar", minmax = TRUE)
    lapply(seq_along(p), function(i) p[[i]]$data)
  }
  expect_identical(draw(f), draw(PlotButterfly))
})
