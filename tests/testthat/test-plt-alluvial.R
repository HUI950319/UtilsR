alluvial_data <- function() {
  data.frame(
    category = c("B", "B", "A", "A", "B", "A", "A", "A"),
    group = c("G2", "G2", "G1", "G2", "G1", "G2", "G2", "G1"),
    panel = c("P1", "P1", "P1", "P1", "P2", "P2", "P2", "P2")
  )
}

test_that("alluvial style selectors reject scalar arrays before theme resolution", {
  skip_if_not_installed("ggalluvial")
  settings <- list(flow_args = list(curve_type = "linear"),
    stratum_args = list(color = "red"), label_args = list(style = "name", color = "black", fill = "white", box = TRUE),
    facet_args = list(scales = "fixed"), legend_args = list(position = "right"))
  for (arg in names(settings)) for (field in names(settings[[arg]])) {
    args <- list(data = alluvial_data(), cat_var = "category", group = "group", theme_use = quote(stop("theme evaluated")))
    args[[arg]] <- stats::setNames(list(matrix(settings[[arg]][[field]])), field)
    expect_error(do.call("plt_alluvial", args), arg)
  }
})

test_that("alluvial column selectors reject dimensions and ambiguous input names", {
  skip_if_not_installed("ggalluvial")
  d <- alluvial_data()
  for (arg in c("cat_var", "group", "facet")) {
    value <- c(cat_var = "category", group = "group", facet = "panel")[[arg]]
    args <- list(data = d, cat_var = "category", group = "group", theme_use = quote(stop("theme evaluated")))
    args[[arg]] <- matrix(value)
    expect_error(do.call("plt_alluvial", args), arg)
  }
  d[["duplicate"]] <- d[["group"]]
  names(d)[4] <- "group"
  expect_error(plt_alluvial(d, "category", "group"), "unique.*column names")
})

test_that("alluvial controls reject encoded and dimensional numeric settings", {
  skip_if_not_installed("ggalluvial")
  d <- data.frame(x = c("a", "b"), y = c("c", "d"))
  settings <- list(flow_args = list(alpha = 0.5),
    stratum_args = list(width = 0.5, linewidth = 0.3, gap = 0.01),
    label_args = list(min_pct = 0.1, size = 3, alpha = 1, pct_accuracy = 0.1),
    facet_args = list(nrow = 1, ncol = 1), legend_args = list(ncol = 1))
  for (arg in names(settings)) for (field in names(settings[[arg]]))
    for (shape in c("matrix", "encoded")) {
      value <- settings[[arg]][[field]]
      bad <- if (shape == "matrix") matrix(value) else structure(value, class = "encoded_number")
      args <- list(data = d, cat_var = "x", group = "y", theme_use = quote(stop("theme evaluated")))
      args[[arg]] <- stats::setNames(list(bad), field)
      expect_error(do.call("plt_alluvial", args), arg)
    }
})

test_that("plt_alluvial keeps the documented public argument order", {
  expect_identical(
    names(formals(plt_alluvial)),
    c(
      "data",
      "cat_var",
      "group",
      "facet",
      "y_type",
      "color",
      "flow_args",
      "stratum_args",
      "label_args",
      "facet_args",
      "legend_args",
      "fmt_text",
      "theme_use",
      "save"
    )
  )
})

test_that("plt_alluvial advertises semantic list defaults", {
  defaults <- lapply(
    c(
      "flow_args",
      "stratum_args",
      "label_args",
      "facet_args",
      "legend_args"
    ),
    \(argument) eval(formals(plt_alluvial)[[argument]])
  )

  expect_identical(
    defaults,
    list(
      list(alpha = 0.4, curve_type = "linear"),
      list(width = 0.5, color = "gray50", linewidth = 0.3, gap = 0.01),
      list(
        style = "count_percent",
        min_pct = 0,
        size = 3,
        color = "black",
        box = TRUE,
        fill = "white",
        alpha = 1,
        pct_accuracy = 0.1
      ),
      list(nrow = NULL, ncol = NULL, scales = "fixed"),
      list(ncol = 1, position = "right")
    )
  )
})

test_that("plt_alluvial returns a facet-aware ggplot", {
  skip_if_not_installed("ggalluvial")

  plot <- plt_alluvial(
    alluvial_data(),
    cat_var = "category",
    group = "group",
    facet = "panel"
  )

  expect_s3_class(plot, "ggplot")
  expect_equal(
    length(unique(ggplot2::ggplot_build(plot)$layout$layout$PANEL)),
    2L
  )

  real <- plot$data[!plot$data$.is_gap, ]
  totals <- stats::aggregate(
    real$percent,
    by = list(real$.facet, real$.cat_var),
    FUN = sum
  )
  expect_equal(totals$x, rep(1, nrow(totals)))
  built <- ggplot2::ggplot_build(plot)
  expect_equal(sum(!is.na(built$data[[3]]$label)), sum(real$count > 0))
  expect_setequal(as.character(built$layout$layout$.facet), c("P1", "P2"))
})

test_that("plt_alluvial supports count mode and preserves input order", {
  skip_if_not_installed("ggalluvial")

  data <- alluvial_data()
  data$group <- factor(data$group, levels = c("G1", "G2"))
  plot <- plt_alluvial(
    data,
    "category",
    "group",
    facet = "panel",
    y_type = "count"
  )
  real <- plot$data[!plot$data$.is_gap, ]

  expect_equal(levels(plot$data$.cat_var), c("B", "A"))
  expect_equal(unique(as.character(real$.group)), c("G1", "G2"))
  expect_equal(real$.y, real$count)
  expect_true(any(real$count == 0))
})

test_that("plt_alluvial distinguishes real group names from gap strata", {
  skip_if_not_installed("ggalluvial")

  for (gap in c(0, 0.01)) {
    data <- alluvial_data()
    data$group <- ifelse(data$group == "G1", ".gap_1", ".gap_clinical")
    plot <- plt_alluvial(data, "category", "group", stratum_args = list(gap = gap))
    real <- plot$data[!plot$data$.is_gap, ]
    expect_equal(sum(real$count), nrow(data))
    expect_setequal(
      stats::na.omit(as.character(unlist(lapply(
        ggplot2::ggplot_build(plot)$data, `[[`, "label"
      )))),
      real$.label[!is.na(real$.label)]
    )
    expect_length(intersect(
      as.character(plot$data$.group[plot$data$.is_gap]), data$group
    ), 0L)
  }
})

test_that("plt_alluvial inserts facet-specific gap space", {
  skip_if_not_installed("ggalluvial")

  percent <- plt_alluvial(
    alluvial_data(),
    "category",
    "group",
    facet = "panel",
    stratum_args = list(gap = 0.05),
    label_args = list(style = "none")
  )
  percent_totals <- stats::aggregate(
    percent$data$.y,
    by = list(percent$data$.facet, percent$data$.cat_var),
    FUN = sum
  )
  expect_equal(percent_totals$x, rep(1, nrow(percent_totals)))
  expect_equal(unique(percent$data$.y[percent$data$.is_gap]), 0.05)

  count <- plt_alluvial(
    alluvial_data(),
    "category",
    "group",
    facet = "panel",
    y_type = "count",
    stratum_args = list(gap = 0.1),
    label_args = list(style = "none")
  )
  expected_gap <- c(P1 = 0.2, P2 = 0.3)
  gap_rows <- count$data[count$data$.is_gap, ]
  expect_equal(
    unname(gap_rows$.y),
    unname(expected_gap[as.character(gap_rows$.facet)])
  )
})

test_that("plt_alluvial maps labels correctly with free x scales", {
  skip_if_not_installed("ggalluvial")

  data <- data.frame(
    category = c("B", "B", "A", "A", "A"),
    group = c("G1", "G2", "G1", "G1", "G2"),
    panel = c("P1", "P1", "P1", "P2", "P2")
  )
  plot <- plt_alluvial(
    data,
    "category",
    "group",
    facet = "panel",
    facet_args = list(scales = "free_x"),
    stratum_args = list(gap = 0)
  )
  built <- ggplot2::ggplot_build(plot)
  labels <- built$data[[3]]
  panel <- built$layout$layout$PANEL[built$layout$layout$.facet == "P2"]
  expect_setequal(
    labels$label[labels$PANEL == panel & !is.na(labels$label)],
    plot$data$.label[plot$data$.facet == "P2" & !is.na(plot$data$.label)]
  )
})

test_that("plt_alluvial labels follow final axis positions and stratum centers", {
  skip_if_not_installed("ggalluvial")

  data <- data.frame(
    category = rep(c("A", "B"), each = 4),
    group = c("F", "F", "F", "M", "F", "M", "M", "M")
  )
  for (box in c(TRUE, FALSE)) for (gap in c(0, 0.01)) {
    plot <- plt_alluvial(
      data, "category", "group", stratum_args = list(gap = gap),
      label_args = list(box = box)
    )
    real <- plot$data[!plot$data$.is_gap, ]
    built <- ggplot2::ggplot_build(plot + ggplot2::scale_x_discrete(limits = rev))
    labels <- built$data[[3]]
    labels <- labels[!is.na(labels$label), ]
    source <- real[match(labels$label, real$.label), ]
    expected_x <- match(as.character(source$.cat_var), c("B", "A"))
    expect_equal(as.numeric(labels$x), expected_x)
    strata <- built$data[[2]]
    index <- match(
      paste(expected_x, source$.group), paste(strata$x, strata$stratum)
    )
    expect_equal(labels$y, (strata$ymin[index] + strata$ymax[index]) / 2)
    expect_no_warning(ggplot2::ggplotGrob(plot))
  }
})

test_that("plt_alluvial exposes the requested label styles", {
  skip_if_not_installed("ggalluvial")

  styles <- c("count_percent", "count", "percent", "name", "none",
              "count_percent_wrap")
  plots <- lapply(styles, function(style) {
    plt_alluvial(
      alluvial_data(),
      "category",
      "group",
      stratum_args = list(gap = 0),
      label_args = list(style = style)
    )
  })

  expect_match(plots[[1]]$data$.label[1], "G2.*2.*66\\.7%")
  expect_match(plots[[2]]$data$.label[1], "G2.*2")
  expect_match(plots[[3]]$data$.label[1], "66\\.7%")
  expect_identical(plots[[4]]$data$.label[1], "G2")
  expect_true(all(is.na(plots[[5]]$data$.label)))
  expect_identical(plots[[6]]$data$.label[1], "G2\n2 (66.7%)")
  expect_true("G2\n2 (66.7%)" %in% ggplot2::layer_data(plots[[6]], 3L)$label)
  rounded <- plt_alluvial(alluvial_data(), "category", "group",
                          label_args = list(pct_accuracy = 1))
  expect_identical(rounded$data$.label[1], "G2 (2, 67%)")
  expect_error(plt_alluvial(alluvial_data(), "category", "group",
                            label_args = list(pct_accuracy = -1)), "pct_accuracy")
})

test_that("plt_alluvial applies list overrides and colour resolution", {
  skip_if_not_installed("ggalluvial")

  plot <- plt_alluvial(
    alluvial_data(),
    "category",
    "group",
    color = c("#112233", "#445566"),
    flow_args = list(alpha = 0.2, curve_type = "sigmoid"),
    stratum_args = list(width = 0.3, color = "red", linewidth = 0.8, gap = 0),
    label_args = list(
      min_pct = 0.1,
      size = 4,
      color = "blue",
      box = FALSE,
      fill = "yellow",
      alpha = 0.5
    ),
    facet = "panel",
    facet_args = list(nrow = 1, scales = "free_y"),
    legend_args = list(ncol = 2, position = "bottom")
  )

  scale <- plot$scales$get_scales("fill")
  expect_equal(unname(scale$palette(2)), c("#112233", "#445566"))
  expect_identical(plot$theme$legend.position, "bottom")
  expect_identical(plot$guides$guides$fill$params$ncol, 2L)
  expect_equal(plot$facet$params$nrow, 1)
  expect_true(plot$facet$params$free$y)
  expect_identical(plot$layers[[1]]$aes_params$alpha, 0.2)
  expect_identical(plot$layers[[1]]$geom_params$curve_type, "sigmoid")
  expect_identical(plot$layers[[1]]$geom_params$width, 0.3)
  expect_identical(plot$layers[[2]]$aes_params$colour, "red")
  expect_identical(plot$layers[[2]]$aes_params$linewidth, 0.8)
  expect_s3_class(plot$layers[[3]]$geom, "GeomText")
  expect_identical(plot$layers[[3]]$aes_params$size, 4)
  expect_identical(plot$layers[[3]]$aes_params$colour, "blue")
  expect_identical(plot$layers[[3]]$aes_params$alpha, 0.5)

  single <- plt_alluvial(
    alluvial_data(),
    "category",
    "group",
    color = "red",
    label_args = list(style = "none")
  )
  single_colors <- unname(single$scales$get_scales("fill")$palette(2))
  expect_equal(
    grDevices::col2rgb(single_colors[single_colors != "transparent"]),
    grDevices::col2rgb(rep("red", 2))
  )

  registered <- plt_alluvial(
    alluvial_data(),
    "category",
    "group",
    color = "lancet",
    label_args = list(style = "none")
  )
  registered_colors <- registered$scales$get_scales("fill")$palette(2)
  expect_length(registered_colors[registered_colors != "transparent"], 2L)
})

test_that("plt_alluvial removes incomplete required rows", {
  skip_if_not_installed("ggalluvial")

  data <- alluvial_data()
  data$group[1] <- NA
  expect_message(
    capture.output(plot <- plt_alluvial(
      data, "category", "group", label_args = list(style = "none")
    )),
    "Removed 1 row with missing values in required columns.",
    fixed = TRUE
  )
  expect_equal(sum(plot$data$count[!plot$data$.is_gap]), 7)
})

test_that("plt_alluvial rejects matrix columns before counting rows", {
  skip_if_not_installed("ggalluvial")

  for (as_input in list(identity, tibble::as_tibble)) {
    for (column in c("category", "group", "panel")) {
      data <- alluvial_data()
      data[[column]] <- I(matrix(rep(c("A", "B"), 8), nrow = 8))
      result <- tryCatch(
        plt_alluvial(as_input(data), "category", "group", facet = "panel"),
        error = identity
      )
      expect_s3_class(result, "rlang_error")
      if (inherits(result, "error")) {
        expect_match(conditionMessage(result), "one-dimensional column")
      }
    }
  }
})

test_that("plt_alluvial rejects other dimensional columns", {
  skip_if_not_installed("ggalluvial")

  values <- list(
    matrix("A", nrow = 8, ncol = 1),
    matrix(character(), nrow = 8, ncol = 0),
    array("A", dim = c(8, 1, 2)),
    data.frame(value = rep("A", 8))
  )
  for (value in values) {
    data <- alluvial_data()
    data$category <- value
    result <- tryCatch(
      plt_alluvial(data, "category", "group"), error = identity
    )
    expect_s3_class(result, "rlang_error")
    if (inherits(result, "error")) {
      expect_match(conditionMessage(result), "one-dimensional column")
    }
  }
})

test_that("plt_alluvial keeps adjacent numeric values in separate categories", {
  skip_if_not_installed("ggalluvial")

  values <- c(1, 1 + .Machine$double.eps)
  columns <- c(category = ".cat_var", group = ".group", panel = ".facet")
  for (column in names(columns)) {
    data <- alluvial_data()
    index <- match(data[[column]], unique(data[[column]]))
    data[[column]] <- values[index]
    plot <- plt_alluvial(
      data, "category", "group", facet = "panel",
      stratum_args = list(gap = 0)
    )
    field <- columns[[column]]
    expect_equal(as.numeric(levels(plot$data[[field]])), values, tolerance = 0)
    totals <- tapply(plot$data$count, plot$data[[field]], sum)
    expect_equal(as.numeric(totals), tabulate(index, nbins = 2))
  }
})

test_that("plt_alluvial preserves distinct typed values with colliding labels", {
  skip_if_not_installed("ggalluvial")

  close <- c(1, 1 + .Machine$double.eps)
  values <- list(
    complex = complex(real = 1, imaginary = close),
    date = as.Date(close, origin = "1970-01-01"),
    time = as.POSIXct(c(0, 1e-9), origin = "1970-01-01", tz = "UTC"),
    duration = as.difftime(close, units = "secs")
  )
  for (value in values) {
    data <- alluvial_data()
    data$group <- value[c(1, 1, 2, 1, 2, 1, 1, 2)]
    plot <- plt_alluvial(data, "category", "group")
    real <- plot$data[!plot$data$.is_gap, ]
    expect_length(levels(droplevels(real$.group)), 2)
    expect_equal(
      as.numeric(tapply(real$count, droplevels(real$.group), sum)), c(5, 3)
    )
    built <- ggplot2::ggplot_build(plot)
    expect_setequal(
      built$data[[3]]$label[!is.na(built$data[[3]]$label)],
      real$.label[!is.na(real$.label)]
    )
  }
})

test_that("plt_alluvial removes labelled missing values before resolving precision", {
  skip_if_not_installed("ggalluvial")
  skip_if_not_installed("haven")

  data <- alluvial_data()
  data$group <- haven::labelled_spss(
    c(1, 1 + .Machine$double.eps, 99, NA, 1 + .Machine$double.eps, 1, 99, NaN),
    na_values = 99
  )
  expect_message(capture.output(plot <- plt_alluvial(
    data, "category", "group"
  )), "Removed 4 rows")
  real <- plot$data[!plot$data$.is_gap, ]
  expect_equal(
    as.numeric(levels(droplevels(real$.group))),
    c(1, 1 + .Machine$double.eps), tolerance = 0
  )
  expect_equal(as.numeric(tapply(real$count, droplevels(real$.group), sum)), c(2, 2))
})

test_that("plt_alluvial preserves integer64 and explicit factor labels", {
  skip_if_not_installed("ggalluvial")

  data <- alluvial_data()
  labels <- c("1.0000000000000002", "1")
  data$group <- factor(
    data$group, levels = c("G1", "G2", "unused"),
    labels = c(labels, "unused"), ordered = TRUE
  )
  plot <- plt_alluvial(data, "category", "group")
  real <- plot$data[!plot$data$.is_gap, ]
  expect_identical(levels(droplevels(real$.group)), labels)
  expect_equal(as.numeric(tapply(real$count, droplevels(real$.group), sum)), c(3, 5))

  skip_if_not_installed("bit64")
  labels <- c("9007199254740992", "9007199254740993")
  data$group <- bit64::as.integer64(labels)[c(1, 1, 2, 1, 2, 1, 1, 2)]
  plot <- plt_alluvial(data, "category", "group")
  real <- plot$data[!plot$data$.is_gap, ]
  expect_identical(levels(droplevels(real$.group)), labels)
  expect_equal(as.numeric(tapply(real$count, droplevels(real$.group), sum)), c(5, 3))
})

test_that("plt_alluvial renders precise group labels with named colours", {
  skip_if_not_installed("ggalluvial")

  data <- alluvial_data()
  values <- c(1, 1 + .Machine$double.eps)
  data$group <- values[match(data$group, unique(data$group))]
  colors <- stats::setNames(c("#112233", "#445566"), format(values, digits = 17))
  plot <- plt_alluvial(data, "category", "group", facet = "panel", color = colors) +
    ggplot2::scale_x_discrete(limits = rev)
  built <- ggplot2::ggplot_build(plot)
  scale <- built$plot$scales$get_scales("fill")
  expect_identical(as.character(scale$get_breaks()), names(colors))
  expect_identical(unname(scale$map(names(colors))), unname(colors))
  expect_no_warning(ggplot2::ggplotGrob(plot))
})

test_that("plt_alluvial matches named colours to observed groups", {
  skip_if_not_installed("ggalluvial")

  colors <- c(G1 = "blue", unused = "green", G2 = "red")
  plot <- plt_alluvial(alluvial_data(), "category", "group", color = colors)
  scale <- ggplot2::ggplot_build(plot)$plot$scales$get_scales("fill")
  expect_equal(
    grDevices::col2rgb(scale$map(c("G1", "G2"))),
    grDevices::col2rgb(unname(colors[c("G1", "G2")]))
  )
  expect_error(
    plt_alluvial(alluvial_data(), "category", "group", color = c(G1 = "blue")),
    "cover every observed group"
  )
  expect_error(
    plt_alluvial(alluvial_data(), "category", "group",
                 color = c(G1 = "blue", G1 = "red")),
    "unique, non-empty"
  )
})

test_that("plt_alluvial reports explicit NA levels and user-defined missing values", {
  skip_if_not_installed("ggalluvial")

  for (column in c("category", "group", "panel")) {
    data <- alluvial_data()
    data[[column]][1] <- NA
    data[[column]] <- factor(data[[column]], exclude = NULL)
    expect_message(capture.output(plot <- plt_alluvial(
      data, "category", "group", facet = "panel"
    )), "Removed 1 row")
    expect_equal(sum(plot$data$count), 7)
  }

  skip_if_not_installed("haven")
  data <- alluvial_data()
  data$group <- haven::labelled_spss(
    c(1, 2, 99, 1, 2, 97, 98, NA), na_values = 99, na_range = c(97, 98)
  )
  expect_message(capture.output(plot <- plt_alluvial(
    data, "category", "group", label_args = list(style = "none")
  )), "Removed 4 rows")
  expect_equal(sum(plot$data$count), 4)
  expect_setequal(as.character(plot$data$.group[!plot$data$.is_gap]), c("1", "2"))
})

test_that("plt_dist removes alluvial missing categories before matching named colours", {
  skip_if_not_installed("ggalluvial")

  data <- alluvial_data()
  data$group[1] <- NA
  data$group <- factor(data$group, exclude = NULL)
  expect_message(capture.output(plot <- plt_dist(
    data, c("category", "group"), color = c(G1 = "blue", G2 = "red")
  )), "Removed 1 row")
  expect_equal(sum(plot$data$count), 7)
})

test_that("plt_alluvial rejects invalid columns and overlapping roles", {
  skip_if_not_installed("ggalluvial")

  expect_snapshot(
    error = TRUE,
    plt_alluvial(alluvial_data(), "missing", "group")
  )
  expect_snapshot(
    error = TRUE,
    plt_alluvial(alluvial_data(), "category", "category")
  )
  expect_snapshot(
    error = TRUE,
    plt_alluvial(matrix(1:4, ncol = 2), "category", "group")
  )
})

test_that("plt_alluvial validates semantic list arguments", {
  skip_if_not_installed("ggalluvial")

  duplicate_alpha <- structure(
    list(0.2, 0.3),
    names = c("alpha", "alpha")
  )
  expect_snapshot(
    error = TRUE,
    plt_alluvial(
      alluvial_data(),
      "category",
      "group",
      flow_args = list(foo = 1)
    )
  )
  expect_snapshot(
    error = TRUE,
    plt_alluvial(
      alluvial_data(),
      "category",
      "group",
      flow_args = list(0.2)
    )
  )
  expect_snapshot(
    error = TRUE,
    plt_alluvial(
      alluvial_data(),
      "category",
      "group",
      flow_args = duplicate_alpha
    )
  )
  expect_snapshot(
    error = TRUE,
    plt_alluvial(
      alluvial_data(),
      "category",
      "group",
      flow_args = list(alpha = 2)
    )
  )
  expect_snapshot(
    error = TRUE,
    plt_alluvial(
      alluvial_data(),
      "category",
      "group",
      stratum_args = list(width = 0)
    )
  )
  expect_snapshot(
    error = TRUE,
    plt_alluvial(
      transform(alluvial_data(), group3 = rep(c("G1", "G2", "G3", "G1"), 2)),
      "category",
      "group3",
      stratum_args = list(gap = 0.5)
    )
  )
  expect_snapshot(
    error = TRUE,
    plt_alluvial(
      alluvial_data(),
      "category",
      "group",
      label_args = list(alpha = 2)
    )
  )
})

test_that("plt_alluvial keeps save optional and preserves its return", {
  skip_if_not_installed("ggalluvial")

  plain <- plt_alluvial(
    alluvial_data(),
    "category",
    "group",
    label_args = list(style = "none")
  )
  expect_s3_class(plain, "ggplot")

  skip_if_not_installed("RegR")
  output <- tempfile(fileext = ".pdf")
  on.exit(unlink(output), add = TRUE)
  saved <- plt_alluvial(
    alluvial_data(),
    "category",
    "group",
    label_args = list(style = "none"),
    save = list(filename = output, width = 4, height = 3)
  )

  expect_true(file.exists(output))
  expect_s3_class(saved, "ggplot")
  expect_equal(saved$data, plain$data)
})

test_that("plt_alluvial does not retain unused input columns in serialized plots", {
  skip_if_not_installed("ggalluvial")

  make_plot <- function(payload) {
    data <- alluvial_data()
    if (payload) data$unused <- I(matrix(rep(as.double(1:8), 10000), nrow = 8))
    capture.output(plot <- plt_alluvial(data, "category", "group"))
    serialize(plot, NULL)
  }
  plain <- make_plot(FALSE)
  wide <- make_plot(TRUE)
  expect_lt(length(wide) - length(plain), 100000)
  plot <- unserialize(wide)
  expect_equal(sum(plot$data$count), 8)
  expect_no_warning(ggplot2::ggplotGrob(plot))
})

test_that("plt_alluvial rejects layout integers outside the supported range", {
  skip_if_not_installed("ggalluvial")

  for (value in c(2^31, 1e50)) {
    for (field in c("nrow", "ncol")) {
      expect_error(plt_alluvial(
        alluvial_data(), "category", "group",
        facet_args = stats::setNames(list(value), field)
      ), "positive integer")
    }
    expect_error(plt_alluvial(
      alluvial_data(), "category", "group", legend_args = list(ncol = value)
    ), "positive integer")
  }
})

test_that("plt_dist alluvial mode delegates to plt_alluvial with facets", {
  skip_if_not_installed("ggalluvial")

  direct <- plt_alluvial(
    alluvial_data(),
    "category",
    "group",
    facet = "panel",
    color = c("#112233", "#445566"),
    flow_args = list(alpha = 0.6, curve_type = "cubic"),
    stratum_args = list(gap = 0.02),
    label_args = list(style = "percent"),
    theme_use = theme_alluvia(14)
  )
  adapted <- plt_dist(
    alluvial_data(),
    dis_vars = c("category", "group"),
    type = "alluvial",
    facet = "panel",
    color = c("#112233", "#445566"),
    alpha = 0.6,
    label_args = list(style = "percent"),
    flow_args = list(curve_type = "cubic"),
    stratum_args = list(gap = 0.02)
  )

  expect_equal(adapted$data, direct$data)
  expect_equal(
    length(unique(ggplot2::ggplot_build(adapted)$layout$layout$PANEL)),
    2L
  )
})

test_that("plt_alluvial and plt_dist save at the page their content is laid out for", {
  skip_if_not_installed("ggalluvial")
  skip_if_not_installed("RegR")
  capture_save_output <- function(expr) {
    printed <- capture.output(messages <- cli::cli_fmt(force(expr)))
    c(printed, messages)
  }
  withr::local_pdf(withr::local_tempfile(fileext = ".pdf"))
  expect_identical(tail(names(formals(plt_dist)), 1), "save")
  f <- withr::local_tempfile(fileext = ".pdf")
  out <- capture_save_output(p <- plt_alluvial(
    alluvial_data(), "category", "group", save = list(filename = f)
  ))
  expect_saved_at_plot_size(out, p)
  out <- capture_save_output(p <- plt_dist(
    alluvial_data(), dis_vars = c("category", "group"), save = list(filename = f)
  ))
  expect_saved_at_plot_size(out, p)
  out <- capture_save_output(p <- plt_dist(
    alluvial_data(), dis_vars = c("category", "group"),
    type = "bar", save = list(filename = f)
  ))
  expect_saved_at_plot_size(out, p)
  heat_data <- transform(alluvial_data(), tile = paste(category, group))
  out <- capture_save_output(p <- plt_dist(
    heat_data, dis_vars = c("category", "group", "tile"), save = list(filename = f)
  ))
  expect_saved_at_plot_size(out, p)
})

test_that("plt_alluvial preserves the supplied axis element and keeps default styling", {
  skip_if_not_installed("ggtext")
  skip_if_not_installed("ggalluvial")
  data <- data.frame(x = rep(c("A", "B"), 4), y = rep(c("C", "D"), each = 4))
  thm <- ggplot2::theme(axis.text = ggtext::element_markdown(size = 16, colour = "red"))
  p <- suppressMessages(plt_alluvial(data, "x", "y", theme_use = thm))
  expect_s3_class(ggplot2::ggplotGrob(p), "gtable")
  expect_s3_class(p$theme$axis.text, "element_markdown")
  expect_identical(p$theme$axis.text$colour, "red")
  expect_s3_class(p$theme$axis.title, "element_blank")
  default <- suppressMessages(plt_alluvial(data, "x", "y"))
  expect_identical(default$theme$axis.text$colour, "black")
})

test_that("plt_alluvial draws legacy plot backgrounds", {
  skip_if_not_installed("ggalluvial")
  rect <- structure(list(fill = "gold", colour = "blue", linewidth = 2,
                         linetype = 3, inherit.blank = FALSE),
                    class = c("element_rect", "element"))
  legacy <- structure(list(plot.background = rect), class = c("theme", "gg"),
                      complete = FALSE, validate = TRUE)
  for (thm in list(legacy, suppressWarnings((ggplot2::theme() + legacy)))) {
    plot <- suppressWarnings(plt_alluvial(alluvial_data(), cat_var = "category",
                                          group = "group", theme_use = thm))
    g <- suppressWarnings(ggplot2::ggplotGrob(plot))
    i <- which(g$layout$name == "background")
    expect_length(i, 1L)
    if (length(i)) {
      expect_identical(g$grobs[[i]]$gp$fill, "gold")
      expect_identical(g$grobs[[i]]$gp$col, "blue")
      expect_equal(g$grobs[[i]]$gp$lwd, 2 * 72.27 / 25.4)
      expect_equal(g$grobs[[i]]$gp$lty, 3)
    }
  }
})

test_that("alluvial option merging rejects table and array containers", {
  d <- data.frame(cat = c("A", "B"), group = c("X", "Y"))
  for (bad in list(data.frame(alpha = .5),
                   structure(list(.5), dim = c(1L, 1L), names = "alpha")))
    expect_error(plt_alluvial(d, cat_var = "cat", group = "group", flow_args = bad), "flow_args")
  expect_identical(UtilsR:::.merge_args(list(alpha = .5), list(alpha = 1), "flow_args"), list(alpha = .5))
})

test_that("flow plots retain integer64 categories in cold processes", {
  skip_if_not_installed("bit64")
  directory <- withr::local_tempdir()
  fixture <- file.path(directory, "input.rds")
  script <- file.path(directory, "verify.R")
  d <- data.frame(cat = rep(c("u", "v"), 2L))
  d$g <- bit64::as.integer64(rep(c("-1", "-2"), each = 2L))
  saveRDS(list(data = d, functions = list(plt_alluvial = plt_alluvial, plt_sankey = plt_sankey,
    .butterfly_category_labels = .butterfly_category_labels, .factor_tally = .factor_tally,
    .sankey_path_rows = .sankey_path_rows,
    .alluvial_calendar_runs = .alluvial_calendar_runs)), fixture)
  for (mode in c("alluvial", "sankey")) {
    writeLines(c("options(device = function(...) grDevices::pdf(NULL, ...), lifecycle_verbosity = 'quiet')",
      sprintf("payload <- readRDS(%s)", deparse(fixture)),
      "stopifnot(!('bit64' %in% loadedNamespaces()))",
      "e <- new.env(parent = asNamespace('UtilsR')); for (name in names(payload$functions)) {fn <- payload$functions[[name]]; environment(fn) <- e; e[[name]] <- fn}",
      if (mode == "alluvial") "p <- suppressMessages(e$plt_alluvial(payload$data, 'cat', 'g')); counts <- tapply(p$data$count, p$data$.group, sum); stopifnot(all(counts[c('-1', '-2')] == 2))" else "p <- withCallingHandlers(suppressMessages(e$plt_sankey(payload$data, c('g', 'cat'), show_text = 'none')), warning = function(w) {if (identical(conditionMessage(w), 'attributes are not identical across measure variables; they will be dropped')) invokeRestart('muffleWarning') else stop(w)}); nodes <- unique(as.character(p$data$label[as.character(p$data$x) == 'g_label'])); stopifnot(length(nodes) == 2L, any(startsWith(nodes, '-1 ')), any(startsWith(nodes, '-2 ')))",
      "cat('COLD_FLOW_OK\n')"), script)
    output <- suppressWarnings(system2(file.path(R.home('bin'), 'Rscript'), c('--vanilla', shQuote(script)), stdout = TRUE, stderr = TRUE))
    expect_null(attr(output, 'status'), info = paste(output, collapse = '\n'))
    expect_identical(tail(output, 1L), 'COLD_FLOW_OK')
  }
})

test_that("alluvial missing checks avoid extra text conversions of ordinary columns", {
  d <- data.frame(stage = rep(c(1, 2), 100L), group = rep(c("A", "B"), each = 100L))
  fn <- plt_alluvial
  env <- new.env(parent = environment(fn))
  conversions <- 0L
  env$as.character <- function(x, ...) {
    if (is.double(x) && length(x) == nrow(d)) conversions <<- conversions + 1L
    base::as.character(x, ...)
  }
  environment(fn) <- env
  p <- fn(d, cat_var = "stage", group = "group")
  expect_identical(conversions, 0L)
  expect_equal(sum(p$data$count), nrow(d))
  expect_identical(levels(p$data$.cat_var), c("1", "2"))
})

test_that("alluvial count gaps retain empty facet labels", {
  d <- data.frame(stage = rep(c("a", "b"), each = 4L), group = rep(c("g1", "g2"), 4L),
    facet = rep(c("", "Other"), each = 4L))
  p <- plt_alluvial(d, cat_var = "stage", group = "group", facet = "facet",
    y_type = "count", stratum_args = list(gap = .05))
  gap <- p$data[p$data$.is_gap, , drop = FALSE]
  expect_length(gap$.y, 2L)
  expect_equal(gap$.y, c(.2, .2))
  expect_true("" %in% as.character(gap$.facet))
  expect_no_warning(ggplot2::ggplot_build(p))
})

test_that("alluvial labels call only their formatters", {
  skip_if_not_installed("ggalluvial")
  comma <- scales::comma
  percent <- scales::percent
  calls <- character()
  testthat::local_mocked_bindings(
    comma = function(...) {
      calls <<- c(calls, "comma")
      comma(...)
    },
    percent = function(...) {
      calls <<- c(calls, "percent")
      percent(...)
    },
    .package = "scales"
  )

  expected <- list(name = character(), count = "comma", percent = "percent",
                   count_percent = c("comma", "percent"))
  labels <- c(name = "G2", count = "G2 (2)", percent = "G2 66.7%",
              count_percent = "G2 (2, 66.7%)")
  for (style in names(expected)) {
    calls <- character()
    plot <- plt_alluvial(alluvial_data(), "category", "group",
                         stratum_args = list(gap = 0), label_args = list(style = style))
    expect_identical(calls, expected[[style]])
    expect_identical(plot$data$.label[[1L]], labels[[style]])
  }
})

test_that("alluvial stratum counts keep observed pairs and empty groups", {
  skip_if_not_installed("ggalluvial")
  data <- alluvial_data()
  data <- data[!(data$panel == "P2" & data$category == "B"), ]
  data$panel <- ordered(data$panel, levels = c("P2", "P1", "unused"))
  data$category <- ordered(data$category, levels = c("A", "B", "unused"))
  plot_without_split <- plt_alluvial
  environment(plot_without_split) <- list2env(
    list(split = function(...) stop("unexpected panel split")),
    parent = environment(plt_alluvial)
  )

  plot <- plot_without_split(data, "category", "group", facet = "panel",
                             stratum_args = list(gap = 0))
  expect_identical(as.character(plot$data$.facet), rep(c("P2", "P1", "P1"), 2L))
  expect_identical(as.character(plot$data$.cat_var), rep(c("A", "A", "B"), 2L))
  expect_identical(as.character(plot$data$.group), rep(c("G2", "G1"), each = 3L))
  expect_identical(plot$data$count, c(2L, 1L, 2L, 1L, 1L, 0L))
  expect_identical(plot$data$group_total, rep(c(3L, 2L, 2L), 2L))
  expect_false(is.ordered(plot$data$.facet))
  expect_false(is.ordered(plot$data$.cat_var))
})

test_that("alluvial gaps reuse one row for each observed pair", {
  skip_if_not_installed("ggalluvial")
  format <- plt_alluvial
  environment(format) <- list2env(list(unique = function(x, ...) {
    if (is.data.frame(x) && identical(names(x), c(".facet", ".cat_var", "group_total"))) {
      stop("recounted the observed facet pairs")
    }
    base::unique(x, ...)
  }), parent = environment(format))
  args <- list(data = alluvial_data(), cat_var = "category", group = "group",
               facet = "panel", y_type = "count", stratum_args = list(gap = .1))
  p <- suppressMessages(do.call(format, args))
  reference <- suppressMessages(do.call(plt_alluvial, args))
  expect_identical(p$data, reference$data)
  expect_equal(sort(p$data$.y[p$data$.is_gap]), c(.2, .2, .3, .3))
})

test_that("alluvial gap rows avoid per-gap data frames", {
  skip_if_not_installed("ggalluvial")
  fn <- plt_alluvial
  environment(fn) <- list2env(list(data.frame = function(...) {
    args <- list(...)
    if (length(args[[".is_gap"]]) && isTRUE(args[[".is_gap"]]) &&
        length(args[[".group"]]) == 1L) stop("allocated one data frame per gap")
    base::data.frame(...)
  }), parent = environment(fn))
  data <- expand.grid(category = c("A", "B"), group = c("G1", "G2", "G3"),
                      facet = c("P1", "P2"))
  for (y_type in c("percent", "count")) {
    args <- list(data = data, cat_var = "category", group = "group", facet = "facet",
                 y_type = y_type, stratum_args = list(gap = .1))
    result <- suppressMessages(do.call(fn, args))$data
    plain <- suppressMessages(do.call(plt_alluvial, args))$data
    expect_identical(result, plain)
    rows <- result[result$.is_gap, ]
    expect_identical(as.character(rows$.group), rep(c(".gap_1", ".gap_2"), each = 4L))
    expect_equal(rows$.y, rep(if (y_type == "percent") .1 else .3, 8L))
  }
})

test_that("alluvial observed factor levels reuse integer codes", {
  skip_if_not_installed("ggalluvial")
  d <- data.frame(category = ordered(rep(c("later", "first"), 100L),
    levels = c("first", "unused", "later")),
    group = factor(rep(c("B", "A"), each = 100L), levels = c("A", "unused", "B")))
  fn <- plt_alluvial
  env <- new.env(parent = environment(fn))
  conversions <- 0L
  env$as.character <- function(x, ...) {
    if (is.factor(x) && length(x) == nrow(d)) conversions <<- conversions + 1L
    base::as.character(x, ...)
  }
  environment(fn) <- env
  expected <- plt_alluvial(d, "category", "group")
  result <- fn(d, "category", "group")
  expect_identical(conversions, 0L)
  expect_identical(result$data, expected$data)
  observed <- result$data[!result$data$.is_gap, ]
  expect_identical(levels(droplevels(observed$.cat_var)), c("first", "later"))
  expect_identical(levels(droplevels(observed$.group)), c("A", "B"))
})

test_that("Alluvial projects selected data.table columns without copying unused data", {
  skip_if_not_installed("data.table")
  skip_if_not_installed("ggalluvial")
  withr::local_options(lifecycle_verbosity = "quiet")
  d <- alluvial_data()
  x <- data.table::as.data.table(d)
  x$payload <- lapply(seq_len(nrow(x)), function(i) raw(1000L))
  fn <- plt_alluvial
  env <- new.env(parent = environment(fn))
  env$as.data.frame <- function(x, ...) {
    if (inherits(x, "data.table") && "payload" %in% names(x)) stop("copied unused table columns")
    base::as.data.frame(x, ...)
  }
  environment(fn) <- env
  before <- data.table::copy(x)
  reference <- suppressMessages(plt_alluvial(d, "category", "group", facet = "panel"))
  result <- suppressMessages(fn(x, "category", "group", facet = "panel"))
  expect_identical(result$data, reference$data)
  expect_identical(x, before)
})

test_that("alluvial zero strata are created in their final order", {
  skip_if_not_installed("ggalluvial")
  d <- alluvial_data()
  d$category <- ordered(d$category, levels = c("B", "A"))
  d$panel <- factor(d$panel, levels = c("P2", "P1"))
  draw <- function(fn) suppressMessages(fn(d, "category", "group", facet = "panel", save = NULL))
  expected <- draw(plt_alluvial)
  fn <- plt_alluvial
  env <- new.env(parent = environment(fn))
  env$order <- function(...) {
    args <- list(...)
    if (length(args) == 3L && all(vapply(args, is.factor, logical(1L)))) {
      stop("sorted the expanded stratum grid")
    }
    base::order(...)
  }
  environment(fn) <- env
  expect_identical(draw(fn)$data, expected$data)
})

test_that("alluvial facets and categories keep their existing factor codes", {
  skip_if_not_installed("ggalluvial")
  d <- alluvial_data()
  fn <- plt_alluvial
  env <- new.env(parent = environment(fn))
  env$factor <- function(x, ...) {
    expr <- substitute(x)
    if (identical(expr, quote(stat$.facet)) || identical(expr, quote(stat$.cat_var))) {
      stop("re-encoded alluvial factor levels")
    }
    base::factor(x, ...)
  }
  environment(fn) <- env
  for (gap in c(0, .02)) {
    draw <- function(f) suppressMessages(f(d, "category", "group", facet = "panel",
                                            stratum_args = list(gap = gap), save = NULL))
    expect_identical(draw(fn)$data, draw(plt_alluvial)$data)
  }
})

test_that("alluvial gap levels remap the existing factor codes", {
  skip_if_not_installed("ggalluvial")
  d <- alluvial_data()
  d$group[d$group == "G2"] <- ""
  d$group <- factor(d$group, levels = c("", "G1"))
  fn <- plt_alluvial
  env <- new.env(parent = environment(fn))
  env$factor <- function(x, levels, ...) {
    if (is.factor(x) && !missing(levels) && ".gap_1" %in% levels) stop("re-encoded all strata")
    if (missing(levels)) base::factor(x, ...) else base::factor(x, levels, ...)
  }
  environment(fn) <- env
  draw <- function(f, gap) suppressMessages(f(d, "category", "group", facet = "panel",
    stratum_args = list(gap = gap)))
  for (gap in c(0, .04)) expect_identical(draw(fn, gap)$data, draw(plt_alluvial, gap)$data)
  expect_identical(levels(draw(fn, .04)$data$.group), c("", ".gap_1", "G1"))
})

test_that("alluvial completeness uses ordinary factor missing codes directly", {
  skip_if_not_installed("ggalluvial")
  d <- alluvial_data()[rep(seq_len(nrow(alluvial_data())), 20L), ]
  d$category <- ordered(d$category, levels = c("B", "A", "unused"))
  d$category[2L] <- NA
  d$group <- factor(d$group, levels = c("G2", "G1", NA), exclude = NULL)
  d$group[3L] <- NA
  fn <- plt_alluvial
  env <- new.env(parent = environment(fn))
  env$as.character <- function(x, ...) {
    if (identical(x, d$category)) stop("decoded full factor")
    base::as.character(x, ...)
  }
  environment(fn) <- env
  draw <- function(f) suppressMessages(f(d, "category", "group", facet = "panel"))
  expect_identical(draw(fn)$data, draw(plt_alluvial)$data)
  expect_equal(sum(draw(fn)$data$count), 158L)
})

test_that("gap-free alluvial plots use the existing group levels", {
  skip_if_not_installed("ggalluvial")
  d <- data.frame(cat = rep(c("a", "b", "c"), 4L),
    grp = factor(rep(c("x", "y", "", "z"), each = 3L), levels = c("z", "y", "", "x")))
  draw <- function(fn) suppressMessages(fn(d, cat_var = "cat", group = "grp", stratum_args = list(gap = 0)))
  expected <- draw(plt_alluvial)
  fn <- plt_alluvial
  env <- new.env(parent = environment(fn))
  env$lapply <- function(X, FUN, ...) {
    if (identical(substitute(X), quote(seq_along(group_levels))))
      stop("rebuilt gap-free alluvial group levels")
    base::lapply(X, FUN, ...)
  }
  environment(fn) <- env
  actual <- draw(fn)
  expect_identical(actual$data, expected$data)
  expect_identical(levels(actual$data$.group), c("z", "y", "", "x"))
})

test_that("alluvial stratum grid limits precede expansion", {
  skip_if_not_installed("ggalluvial")
  values <- seq_len(46341L)
  d <- data.frame(category = values, group = values)
  fn <- plt_alluvial
  env <- new.env(parent = environment(fn))
  env$rep.int <- function(x, times) {
    if (as.double(length(x)) * times >= 2^31) stop("allocated an oversized stratum grid")
    base::rep.int(x, times)
  }
  environment(fn) <- env
  expect_error(fn(d, "category", "group", stratum_args = list(gap = 0)), "stratum grid.*2\\^31")
  small <- suppressMessages(fn(d[1:3, ], "category", "group", stratum_args = list(gap = 0)))
  expect_equal(nrow(small$data), 9L)
})

test_that("alluvial page width uses the prepared category levels", {
  skip_if_not_installed("ggalluvial")
  d <- data.frame(category = ordered(rep(letters[1:5], 3L), levels = c("unused", letters[5:1])),
                  group = rep(c("a", "b", "c"), each = 5L))
  fn <- plt_alluvial
  env <- new.env(parent = environment(fn))
  env$unique <- function(x, ...) {
    if (identical(substitute(x), quote(stat$.cat_var))) stop("rescanned alluvial strata to size the page")
    base::unique(x, ...)
  }
  environment(fn) <- env
  expected <- suppressMessages(plt_alluvial(d, "category", "group"))
  actual <- suppressMessages(fn(d, "category", "group"))
  expect_identical(attr(actual, "plot_size"), attr(expected, "plot_size"))
  expect_identical(actual$data, expected$data)
})

test_that("alluvial percentage gap validation precedes grid allocation", {
  skip_if_not_installed("ggalluvial")
  d <- data.frame(x = LETTERS[1:4], g = letters[1:4])
  fn <- plt_alluvial
  env <- new.env(parent = environment(fn))
  env$tabulate <- function(bin, nbins, ...) {
    if (nbins == 16L) stop("allocated the alluvial grid")
    base::tabulate(bin, nbins, ...)
  }
  environment(fn) <- env
  expect_error(fn(d, "x", "g", stratum_args = list(gap = 0.4)),
               "space must be less than 1")
})

test_that("alluvial strata reuse existing group indices", {
  skip_if_not_installed("ggalluvial")
  d <- data.frame(x = LETTERS[1:5], g = ordered(c("z", "", "x", "z", ""),
    levels = c("", "unused", "z", "x")))
  draw <- function(fn) suppressMessages(fn(d, "x", "g", stratum_args = list(gap = 0)))
  expected <- draw(plt_alluvial)
  fn <- plt_alluvial
  env <- new.env(parent = environment(fn))
  env$factor <- function(x, ...) {
    if (is.character(x) && length(x) == 15L) stop("re-encoded every alluvial stratum group")
    base::factor(x, ...)
  }
  environment(fn) <- env
  out <- draw(fn)
  expect_identical(out$data, expected$data)
  expect_identical(levels(out$data$.group), c("", "z", "x"))
})

test_that("sparse alluvial factors remap only observed level codes", {
  skip_if_not_installed("ggalluvial")
  declared <- c("x", paste0("unused", 1:25000), "y")
  d <- data.frame(x = factor(c("y", "x", "y", "x"), levels = declared, ordered = TRUE),
    g = factor(c("one", "two", "one", "two")))
  reference <- d
  reference$x <- droplevels(reference$x)
  expected <- suppressMessages(plt_alluvial(reference, "x", "g"))
  fn <- plt_alluvial
  env <- new.env(parent = environment(fn))
  env$tabulate <- function(bin, nbins = max(1L, bin, na.rm = TRUE)) {
    if (nbins > nrow(d)) stop("allocated a dense alluvial factor table")
    base::tabulate(bin, nbins)
  }
  environment(fn) <- env
  result <- suppressMessages(fn(d, "x", "g"))
  expect_identical(result$data, expected$data)
})

test_that("alluvial category order inverts its permutation directly", {
  skip_if_not_installed("ggalluvial")
  d <- data.frame(x = factor(rep(c("c", "b", "a", "d"), 4L)),
    g = rep(c("first", "second"), each = 8L), f = rep(c("f2", "f1"), 8L))
  expected <- suppressMessages(plt_alluvial(d, "x", "g", facet = "f"))
  fn <- plt_alluvial
  env <- new.env(parent = environment(fn))
  env$order <- function(x, ...) {
    if (identical(substitute(x), quote(pair_order))) stop("resorted the alluvial pair permutation")
    base::order(x, ...)
  }
  environment(fn) <- env
  actual <- suppressMessages(fn(d, "x", "g", facet = "f"))
  expect_identical(actual$data, expected$data)
})

test_that("alluvial strata reuse prepared facet and category codes", {
  skip_if_not_installed("ggalluvial")
  d <- data.frame(x = ordered(rep(letters[1:3], 4L)), g = factor(rep(c("b", "a"), each = 6L)),
    f = ordered(rep(c("right", "left"), 6L), levels = c("left", "right")))
  expected <- suppressMessages(plt_alluvial(d, "x", "g", facet = "f"))
  fn <- plt_alluvial
  env <- new.env(parent = environment(fn))
  env$factor <- function(x, ...) {
    if (identical(substitute(x), quote(pairs$.facet)) ||
        identical(substitute(x), quote(pairs$.cat_var))) stop("rebuilt prepared alluvial factors")
    base::factor(x, ...)
  }
  environment(fn) <- env
  actual <- suppressMessages(fn(d, "x", "g", facet = "f"))
  expect_identical(actual$data, expected$data)
})

test_that("complete alluvial columns skip missingness masks", {
  skip_if_not_installed("ggalluvial")
  d <- data.frame(x = rep(letters[1:3], 100L), g = rep(1:2, 150L))
  expected <- suppressMessages(plt_alluvial(d, "x", "g"))$data
  fn <- plt_alluvial
  env <- new.env(parent = environment(fn))
  env$is.na <- function(x) {
    if (identical(x, d$x) || identical(x, d$g)) stop("allocated missingness flags for complete alluvial observations")
    base::is.na(x)
  }
  environment(fn) <- env
  expect_identical(suppressMessages(fn(d, "x", "g"))$data, expected)
})

test_that("unlabelled alluvial plots skip selecting label rows", {
  skip_if_not_installed("ggalluvial")
  d <- data.frame(cat = rep(c("a", "b"), each = 6L), group = rep(c("x", "y"), 6L))
  args <- list(data = d, cat_var = "cat", group = "group", label_args = list(style = "none"))
  expected <- suppressMessages(do.call(plt_alluvial, args))
  fn <- plt_alluvial
  env <- new.env(parent = environment(fn))
  env[["&"]] <- function(e1, e2) {
    if (identical(substitute(e1), quote(stat$count > 0))) stop("selected rows for disabled alluvial labels")
    base::"&"(e1, e2)
  }
  environment(fn) <- env
  actual <- suppressMessages(do.call(fn, args))
  expect_identical(actual$data, expected$data)
  expect_length(actual$layers, length(expected$layers))
})

test_that("alluvial labels reuse highly repeated counts and shares", {
  skip_if_not_installed("ggalluvial")
  local_mocked_bindings(.save_sized = function(p, ...) p)
  d <- data.frame(cat = rep(sprintf("category%04d", 1:560), each = 2L),
    group = rep(c("left", "right"), 560L))
  args <- list(data = d, cat_var = "cat", group = "group",
    label_args = list(style = "count_percent"))
  reference <- suppressMessages(do.call(plt_alluvial, args))
  original <- scales::percent
  local_mocked_bindings(percent = function(x, ...) {
    if (length(x) > 1000L) stop("formatted repeated alluvial shares in bulk")
    original(x, ...)
  }, .package = "scales")
  expect_identical(suppressMessages(do.call(plt_alluvial, args))$data$.label, reference$data$.label)
})

test_that("alluvial missing factor levels use codes before counting flows", {
  d <- data.frame(a = structure(rep(c(1L, 2L, NA_integer_, 3L), 30L),
      levels = c("a", NA, "b"), class = "factor"),
    b = factor(rep(c("i", "i", "j", "j"), 30L)))
  fn <- plt_alluvial
  env <- new.env(parent = environment(fn))
  env$as.character <- function(x, ...) {
    if (identical(x, d$a)) stop("expanded alluvial factor observations to find missing levels")
    base::as.character(x, ...)
  }
  environment(fn) <- env
  draw <- function(f) suppressWarnings(suppressMessages(f(d, "a", "b")))
  out <- draw(fn)
  expect_identical(out$data, draw(plt_alluvial)$data)
  expect_true(all(is.finite(out$data$.y)))
  expect_identical(sum(out$data$count), 60)
})

test_that("alluvial observed factors keep existing complete level codes", {
  d <- data.frame(a = ordered(rep(c("a", "b"), 60L), levels = c("b", "a")),
    b = factor(rep(c("x", "y", "x"), 40L)))
  fn <- plt_alluvial
  env <- new.env(parent = environment(fn))
  env$cumsum <- function(x) {
    if (identical(substitute(x), quote(observed)) && all(x))
      stop("remapped all observed factor levels")
    base::cumsum(x)
  }
  environment(fn) <- env
  draw <- function(f, d) suppressMessages(f(d, "a", "b"))$data
  expect_identical(draw(fn, d), draw(plt_alluvial, d))
  d$a <- ordered(d$a, levels = c("b", "unused", "a"))
  expect_identical(draw(fn, d), draw(plt_alluvial, d))
})

test_that("alluvial gap strata use their final factor codes at construction", {
  d <- data.frame(a = rep(c("left", "right"), 12L),
    b = factor(rep(c(".gap_1", "B", "C"), 8L), levels = c("C", ".gap_1", "B")))
  fn <- plt_alluvial
  env <- new.env(parent = environment(fn))
  env$match <- function(x, table, ...) {
    if (identical(substitute(table), quote(all_group_levels)))
      stop("matched stratum names back to gap order")
    base::match(x, table, ...)
  }
  environment(fn) <- env
  draw <- function(f, y) suppressMessages(f(d, "a", "b", y_type = y,
    stratum_args = list(gap = .04)))$data
  for (y in c("count", "percent")) {
    out <- draw(fn, y)
    expect_identical(out, draw(plt_alluvial, y))
    expect_identical(levels(out$.group)[c(1L, 3L, 5L)], levels(d$b))
    expect_identical(unique(as.integer(out$.group[out$.is_gap])), c(2L, 4L))
  }
})

test_that("ordinary alluvial labels keep their encounter positions in one code pass", {
  x <- data.frame(a = rep(c("b", "", "a"), 20L), b = rep(c("z", "x", "z", "y"), 15L))
  fn <- plt_alluvial
  env <- new.env(parent = environment(fn))
  env$factor <- function(x, ...) {
    if (identical(substitute(x), quote(value_chr))) {
      stop("encoded ordinary character strata through a second factor match")
    }
    base::factor(x, ...)
  }
  environment(fn) <- env
  draw <- function(f) suppressMessages(f(x, "a", "b", stratum_args = list(gap = 0)))
  out <- draw(fn)
  expect_identical(out$data, draw(plt_alluvial)$data)
  expect_identical(levels(out$data$.cat_var), c("b", "", "a"))
  expect_identical(levels(out$data$.group), c("z", "x", "y"))
})

test_that("unfaceted alluvial counts use category codes alone for pair grouping", {
  d <- data.frame(a = factor(rep(letters[1:5], 200L)),
    b = factor(rep(c("B", "A"), 500L)))
  original <- vctrs::vec_group_id
  expected <- suppressMessages(plt_alluvial(d, "a", "b"))$data
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && identical(names(x), c(".facet", ".cat_var")))
      stop("grouped a constant facet column across all records")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(suppressMessages(plt_alluvial(d, "a", "b"))$data, expected)
})

test_that("unfaceted count gaps do not allocate a per-facet summary", {
  d <- data.frame(category = c("a", "b", "b", "b", "c", "c"),
    group = rep(c("left", "right"), 3L))
  fn <- plt_alluvial
  environment(fn) <- list2env(list(tapply = function(...) {
    stop("grouped alluvial gap heights by a constant facet")
  }), parent = environment(fn))
  draw <- function(f) suppressMessages(f(d, "category", "group", y_type = "count",
    stratum_args = list(gap = .1))[["data"]])
  expect_identical(draw(fn), draw(plt_alluvial))
  expect_equal(draw(fn)[[".y"]][draw(fn)[[".is_gap"]]], rep(.3, 3L))
})

test_that("alluvial pairs already in display order retain their original keys", {
  d <- data.frame(category = factor(rep(c("a", "b", "c"), each = 4L)),
    group = rep(c("left", "right"), 6L), panel = factor(rep(c("first", "second"), each = 2L, times = 3L)))
  fn <- plt_alluvial
  environment(fn) <- list2env(list(integer = function(length = 0L) {
    if (identical(substitute(length), quote(length(pair_order))) &&
        !is.unsorted(get("pair_order", envir = parent.frame())))
      stop("rebuilt counting keys for already ordered alluvial pairs")
    base::integer(length)
  }), parent = environment(fn))
  draw <- function(f, data) suppressMessages(f(data, "category", "group", facet = "panel")[["data"]])
  expect_identical(draw(fn, d), draw(plt_alluvial, d))
  expect_identical(draw(fn, d[12:1, ]), draw(plt_alluvial, d[12:1, ]))
})

test_that("alluvial distinct category and facet pairs skip duplicate row filters", {
  d <- data.frame(cat = factor(letters[1:6]), g = rep(c("I", "II"), 3L),
                  facet = rep(c("A", "B", "C"), 2L))
  fn <- plt_alluvial
  environment(fn) <- list2env(list(duplicated = function(x, ...) {
    if (identical(substitute(x), quote(pair_id)) && length(x) == attr(x, "n"))
      stop("filtered distinct alluvial stratum keys again")
    base::duplicated(x, ...)
  }), parent = environment(fn))
  draw <- function(f) suppressMessages(f(d, "cat", "g", facet = "facet"))$data
  expect_identical(draw(fn), draw(plt_alluvial))
  d <- rbind(d, d[1L, ])
  expect_identical(draw(fn), draw(plt_alluvial))
})

test_that("alluvial all-distinct text columns keep their level vectors", {
  d <- data.frame(cat = c("b", "a", "c", "d"), g = rep(c("x", "y"), 2L))
  fn <- plt_alluvial
  environment(fn) <- list2env(list(duplicated = function(x, ...) {
    if (identical(substitute(x), quote(codes)) && length(x) == attr(x, "n"))
      stop("built duplicate flags for unique alluvial text values")
    base::duplicated(x, ...)
  }), parent = environment(fn))
  draw <- function(f) suppressMessages(f(d, "cat", "g"))$data
  expect_identical(draw(fn), draw(plt_alluvial))
  expect_identical(levels(draw(fn)$.cat_var), d$cat)
})

test_that("gap free alluvial heights directly retain their shares", {
  skip_if_not_installed("ggalluvial")
  local_mocked_bindings(.save_sized = function(p, ...) p)
  d <- data.frame(x = rep(letters[1:20], each = 3L), g = rep(c("one", "two", "two"), 20L))
  fn <- plt_alluvial
  environment(fn) <- list2env(list("*" = function(e1, e2) {
    if (identical(substitute(e1), quote(stat$percent)) && e2 == 1) stop("rescaled alluvial shares by one")
    base::"*"(e1, e2)
  }), parent = environment(fn))
  run <- function(f, gap) suppressMessages(f(d, "x", "g", stratum_args = list(gap = gap)))$data
  expect_identical(run(fn, 0), run(plt_alluvial, 0))
  expect_identical(run(fn, 0.05), run(plt_alluvial, 0.05))
})

test_that("zero threshold alluvial labels skip the share condition", {
  skip_if_not_installed("ggalluvial")
  local_mocked_bindings(.save_sized = function(p, ...) p)
  d <- data.frame(x = rep(letters[1:20], each = 3L), g = rep(c("one", "two", "two"), 20L))
  fn <- plt_alluvial
  environment(fn) <- list2env(list(">=" = function(e1, e2) {
    if (identical(substitute(e1), quote(stat$percent)) && e2 == 0)
      stop("checked every share against a zero threshold")
    base::">="(e1, e2)
  }), parent = environment(fn))
  run <- function(f, threshold) suppressMessages(f(d, "x", "g",
    label_args = list(min_pct = threshold)))$data
  expect_identical(run(fn, 0), run(plt_alluvial, 0))
  expect_identical(run(fn, 0.40), run(plt_alluvial, 0.40))
})

test_that("dense alluvial factors retain fully observed codes", {
  skip_if_not_installed("ggalluvial")
  local_mocked_bindings(.save_sized = function(p, ...) p)
  d <- data.frame(x = ordered(rep(c("b", "a", "c"), 8L)), g = factor(rep(c("L", "R"), 12L)))
  fn <- plt_alluvial
  environment(fn) <- list2env(list(">" = function(e1, e2) {
    if (identical(substitute(e1), quote(tabulate(codes, length(value_levels)))))
      stop("built alluvial factor coverage flags for complete levels")
    base::">"(e1, e2)
  }), parent = environment(fn))
  run <- function(f) suppressMessages(f(d, "x", "g"))$data
  expect_identical(run(fn), run(plt_alluvial))
})

test_that("unfaceted alluvial strata count their final category codes", {
  skip_if_not_installed("ggalluvial")
  local_mocked_bindings(.save_sized = function(p, ...) p)
  d <- data.frame(x = ordered(rep(c("c", "b", "a"), 12L), levels = c("a", "c", "b")),
    g = rep(c("L", "R"), 18L), panel = rep(c("Z", "Y"), each = 18L))
  original <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(as.integer(plot_input$.cat_var))))
      stop("rehashed existing alluvial category codes")
    original(x, ...)
  }, .package = "vctrs")
  p <- suppressMessages(plt_alluvial(d, "x", "g", stratum_args = list(gap = 0)))
  expect_identical(as.character(p$data$.cat_var), rep(c("a", "c", "b"), 2L))
  expect_identical(p$data$count, rep.int(6L, 6L))
})

test_that("alluvial filters explicit levels and missing factor codes in one pass", {
  skip_if_not_installed("ggalluvial")
  d <- data.frame(category = structure(c(1L, 2L, NA_integer_, 3L, 1L),
    levels = c("A", NA_character_, "B"), class = "factor"), group = c("left", "left", "right", "right", "left"))
  fn <- plt_alluvial
  environment(fn) <- list2env(list(is.na = function(x) {
    if (is.factor(x) && length(x) == nrow(d)) stop("allocated separate row flags for coded alluvial missingness")
    base::is.na(x)
  }), parent = environment(fn))
  run <- function(f) f(d, "category", "group", label_args = list(style = "none"))
  expect_message(p <- run(fn), "Removed 2 rows")
  expect_identical(p$data, suppressMessages(run(plt_alluvial))$data)
  expect_equal(sum(p$data$count), 3)
})

test_that("bounded alluvial count grid uses integer positions", {
  skip_if_not_installed("ggalluvial")
  d <- alluvial_data()
  fn <- plt_alluvial
  environment(fn) <- list2env(list(tabulate = function(bin, nbins, ...) {
    if (identical(substitute(bin), quote(count_id)) && !is.integer(bin))
      stop("expanded alluvial count positions to double")
    base::tabulate(bin, nbins, ...)
  }), parent = environment(fn))
  run <- function(f, facet) suppressMessages(f(d, "category", "group", facet = facet,
    label_args = list(style = "none")))$data
  for (facet in list(NULL, "panel")) expect_identical(run(fn, facet), run(plt_alluvial, facet))
})

test_that("alluvial tibble preparation narrows columns before coercion", {
  skip_if_not_installed("ggalluvial")
  d <- tibble::tibble(a = rep(c("A", "B"), 6L), g = rep(c("x", "y"), each = 6L), extra = seq_len(12))
  fn <- plt_alluvial
  environment(fn) <- list2env(list(as.data.frame = function(x, ...) {
    if ("extra" %in% names(x)) stop("coerced unrelated alluvial input columns")
    base::as.data.frame(x, ...)
  }), parent = environment(fn))
  act <- fn(d, "a", "g", label_args = list(style = "none"))
  expect_identical(act$data, plt_alluvial(as.data.frame(d), "a", "g",
    label_args = list(style = "none"))$data)
})

test_that("alluvial removal counts reuse the retained-row mask", {
  skip_if_not_installed("ggalluvial")
  d <- data.frame(a = c("one", NA, "two", "one"), g = c("A", "B", "B", NA))
  fn <- plt_alluvial
  environment(fn) <- list2env(list("!" = function(x) {
    if (identical(substitute(x), quote(keep))) stop("allocated the inverse alluvial row mask")
    base::"!"(x)
  }), parent = environment(fn))
  expect_message(p <- fn(d, "a", "g"), "Removed 2 rows")
  expect_equal(sum(p$data$count), 2)
})

test_that("ordinary numeric alluvial levels format only group keys", {
  skip_if_not_installed("ggalluvial")
  d <- data.frame(a = rep(c(1 + 2^-52, 1, 7), 12L), g = rep(c(TRUE, FALSE), 18L))
  fn <- plt_alluvial
  environment(fn) <- list2env(list(as.character = function(x, ...) {
    if (identical(x, d$a)) stop("formatted every alluvial category observation")
    base::as.character(x, ...)
  }), parent = environment(fn))
  p <- fn(d, "a", "g", label_args = list(style = "none"))
  expect_identical(levels(p$data$.cat_var), format(unique(d$a), digits = 17, trim = TRUE))
  expect_identical(levels(p$data$.group)[c(1L, 3L)], c("TRUE", "FALSE"))
})

test_that("one observed facet reuses alluvial category codes", {
  d <- data.frame(stage = factor(c("last", "first", "last", "first"), c("first", "last")),
    group = c("B", "B", "A", "A"), region = factor("kept", levels = c("unused", "kept")))
  g <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x) {
    if (is.data.frame(x) && identical(names(x), c(".facet", ".cat_var")))
      stop("built a dictionary for one alluvial facet")
    g(x)
  }, .package = "vctrs")
  p <- plt_alluvial(d, "stage", "group", facet = "region", label_args = list(style = "none"))
  expect_identical(levels(p$data$.facet), "kept")
  expect_identical(levels(p$data$.cat_var), c("first", "last"))
  expect_equal(p$data$count[!p$data$.is_gap], rep(1, 4L))
  expect_s3_class(p$facet, "FacetWrap")
})

test_that("sparse single level alluvial factors skip row lookup", {
  d <- data.frame(a = factor(rep("only", 80L), c("only", paste0("unused", 1:150))),
    g = rep(c("x", "y"), 40L))
  fn <- plt_alluvial
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(codes)) && length(table) == 1L)
      stop("looked up a single sparse alluvial level per row")
    base::match(x, table, ...)
  }), parent = environment(fn))
  p <- fn(d, "a", "g", label_args = list(style = "none"))
  expect_equal(p$data$count[!p$data$.is_gap], c(40, 40))
  expect_identical(levels(p$data$.cat_var), "only")
})

test_that("one observed alluvial group uses its pair codes as count keys", {
  fn <- plt_alluvial
  environment(fn) <- list2env(list("as.integer" = function(x, ...) {
    if (identical(substitute(x), quote(plot_input$.group)) && length(levels(x)) == 1L) stop("unnecessary as.integer in plt_alluvial")
    base::as.integer(x, ...)
  }), parent = environment(fn))
  d <- data.frame(a = c("a", "a", "a", "b", "b"), g = "one", f = c("left", "left", "right", "right", "right"))
  p <- fn(d, "a", "g", facet = "f", label_args = list(style = "none"))
  expect_equal(p$data$count, c(2, 1, 2))
  expect_equal(p$data$percent, c(1, 1, 1))
})

test_that("bounded alluvial facet pairs group packed integer codes", {
  d <- data.frame(category = factor(rep(c("A", "A", "B", "C"), 2L), c("C", "B", "A")),
    group = rep(c("g2", "g1"), each = 4L), facet = rep(c("right", "left"), each = 2L))
  ref <- plt_alluvial(d, "category", "group", facet = "facet", stratum_args = list(gap = 0))
  old <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x) {
    if (is.data.frame(x) && identical(names(x), c(".facet", ".cat_var")))
      stop("grouped a bounded frame of facet and category codes")
    old(x)
  }, .package = "vctrs")
  result <- plt_alluvial(d, "category", "group", facet = "facet", stratum_args = list(gap = 0))
  expect_identical(result$data, ref$data)
})

test_that("alluvial pair representatives bound duplicate tracking to observed keys", {
  fn <- plt_alluvial
  environment(fn) <- list2env(list("duplicated" = function(x, ..., nmax = NA_integer_) {
    if (identical(substitute(x), quote(pair_id)) && !identical(nmax, attr(x, "n"))) stop("unexpected duplicated in plt_alluvial")
    base::duplicated(x, ..., nmax = nmax)
  }), parent = environment(fn))
  d <- data.frame(stage = rep(c("second", "first", "first", "final"), 300L),
    group = rep(c("A", "B"), each = 600L), facet = rep(c("west", "east"), 600L))
  draw <- function(f) f(d, "stage", "group", facet = "facet", stratum_args = list(gap = 0),
    label_args = list(style = "none"))$data
  expect_identical(draw(fn), draw(plt_alluvial))
  expect_equal(sum(draw(fn)$count), nrow(d))
})

test_that("single-group alluvial totals reuse their stratum tally", {
  skip_if_not_installed("ggalluvial")
  fn <- plt_alluvial
  calls <- 0L
  environment(fn) <- list2env(list(tabulate = function(bin, ...) {
    if (identical(substitute(bin), quote(count_id)) || identical(substitute(bin), quote(pair_id)))
      calls <<- calls + 1L
    base::tabulate(bin, ...)
  }), parent = environment(fn))
  d <- data.frame(a = c("A", "A", "A", "B"), g = "only", f = c("left", "left", "right", "right"))
  p <- fn(d, "a", "g", facet = "f", y_type = "count", label_args = list(style = "none"))
  expect_identical(calls, 1L)
  expect_identical(p$data$count, c(2L, 1L, 1L))
  expect_identical(p$data$group_total, p$data$count)
  expect_identical(p$data$percent, rep(1, 3L))
})

test_that("a single observed facet uses one count gap height", {
  d <- data.frame(x = c("A", "A", "A", "B"), g = c("u", "v", "v", "u"),
                  f = factor("one", levels = c("unused", "one")))
  fn <- plt_alluvial
  environment(fn) <- list2env(list(tapply = function(...) {
    stop("grouped gap heights despite a single observed facet")
  }), parent = environment(fn))
  out <- suppressMessages(fn(d, "x", "g", facet = "f", y_type = "count",
                             stratum_args = list(gap = .1)))$data
  expect_equal(out$.y[out$.is_gap], c(.3, .3))
  expect_identical(levels(out$.facet), "one")
})

test_that("single-group alluvial composition does not divide stratum totals", {
  d <- data.frame(x = c("a", "a", "b", "b", "b"), g = "only")
  fn <- plt_alluvial
  environment(fn) <- list2env(list(`/` = function(a, b) {
    if (identical(a, b)) stop("divided identical stratum counts")
    base::`/`(a, b)
  }), parent = environment(fn))
  out <- suppressMessages(fn(d, "x", "g", stratum_args = list(gap = 0)))$data
  expect_identical(out$count, c(2L, 3L))
  expect_identical(out$percent, c(1, 1))
})

test_that("Tabulate one alluvial category across observed facet codes", {
  skip_if_not_installed("ggalluvial")
  d <- data.frame(category = factor(rep("A", 8L)),
                  group = factor(c("left", "left", "right", "left", "right", "right", "right", "left")),
                  facet = factor(c("Z", "Z", "Z", "Y", "Y", "Y", "X", "X"),
                                 levels = c("X", "Y", "unused", "Z")))
  run <- function() suppressMessages(plt_alluvial(d, "category", "group", facet = "facet",
    stratum_args = list(gap = 0), label_args = list(style = "none")))$data
  expected <- run()
  original <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(codes)) && length(x) == 8L)
      stop("rehash of one alluvial category per panel")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), expected)
  expect_identical(expected$count, c(1L, 1L, 2L, 1L, 2L, 1L))
})

test_that("Keep each facet total for a one-category count gap", {
  skip_if_not_installed("ggalluvial")
  fn <- plt_alluvial
  environment(fn) <- list2env(list(tapply = function(x, ...) {
    if (identical(substitute(x), quote(observed$group_total))) stop("regrouped a single category")
    base::tapply(x, ...)
  }), parent = environment(fn))
  d <- data.frame(category = "X", group = rep(c("a", "b"), 5L),
                  facet = factor(rep(c("B", "A"), c(7L, 3L))))
  run <- function(f) suppressMessages(f(d, "category", "group", facet = "facet",
    y_type = "count", stratum_args = list(gap = 0.1), label_args = list(style = "none")))$data
  actual <- run(fn)
  expect_identical(actual, run(plt_alluvial))
  expect_equal(sort(actual$.y[actual$.is_gap]), c(0.3, 0.7))
})

test_that("A single alluvial stratum needs no bin counting", {
  skip_if_not_installed("ggalluvial")
  f <- plt_alluvial
  environment(f) <- list2env(list(tabulate = function(bin, nbins, ...) {
    if (nbins == 1L && length(bin) == 4096L) stop("tabulated an alluvial total")
    base::tabulate(bin, nbins, ...)
  }), parent = environment(f))
  d <- data.frame(x = factor(rep.int("X", 4096L)), g = factor(rep.int("A", 4096L)))
  p <- suppressMessages(f(d, "x", "g", y_type = "count"))
  expect_identical(p$data$count, 4096L)
  expect_equal(p$data$percent, 1)
})

test_that("Uniform alluvial labels bypass repeated-count hashing", {
  skip_if_not_installed("ggalluvial")
  testthat::local_mocked_bindings(.save_sized = function(p, ...) p, .package = "UtilsR")
  f <- plt_alluvial
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (is.numeric(x) && length(x) > 1024L && isTRUE(min(x) == max(x)))
      stop("hashed a constant set of alluvial labels")
    base::unique(x, ...)
  }), parent = environment(f))
  d <- data.frame(x = factor(rep(seq_len(1030L), each = 2L)), g = factor("case"))
  p <- suppressMessages(f(d, "x", "g", label_args = list(style = "count")))
  expect_identical(p$data$.label, rep.int("case (2)", 1030L))
})

test_that("Ordered distinct alluvial pairs retain the facet-category table", {
  skip_if_not_installed("ggalluvial")
  testthat::local_mocked_bindings(.save_sized = function(p, ...) p, .package = "UtilsR")
  d <- data.frame(category = factor(rep(1:70, 2L)), group = factor(rep(c("A", "B"), 70L)),
                  facet = factor(rep(c("X", "Y"), each = 70L)))
  run <- function() suppressMessages(plt_alluvial(d, "category", "group", facet = "facet",
    stratum_args = list(gap = 0), label_args = list(style = "none")))$data
  expected <- run()
  original <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(codes)) && length(x) == nrow(d))
      stop("hashed ordered distinct alluvial pairs")
    original(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), expected)
  expect_equal(sum(expected$count), nrow(d))
})

test_that("Distinct sparse alluvial factor rows do not need a second lookup", {
  skip_if_not_installed("ggalluvial")
  local_mocked_bindings(.save_sized = function(p, ...) p, .package = "UtilsR")
  d <- data.frame(cat = structure(2L * seq_len(135L), levels = sprintf("l%03d", 1:300), class = "factor"),
                  group = factor("one"))
  fn <- plt_alluvial
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(codes)) && length(x) >= 128L)
      stop("deduplicated ordered sparse alluvial rows")
    base::unique(x, ...)
  }), parent = environment(fn))
  draw <- function(f) suppressMessages(f(d, "cat", "group", label_args = list(style = "none")))$data
  expect_identical(draw(fn), draw(plt_alluvial))
})

test_that("Distinct sorted alluvial text categories keep their own codes", {
  skip_if_not_installed("ggalluvial")
  local_mocked_bindings(.save_sized = function(p, ...) p, .package = "UtilsR")
  d <- data.frame(cat = sprintf("c%04d", 1:1030), group = factor("all"))
  draw <- function() suppressMessages(plt_alluvial(d, "cat", "group", label_args = list(style = "none")))$data
  expected <- draw()
  old <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(value)) && is.character(x) && length(x) >= 1024L)
      stop("hashed ordered alluvial text")
    old(x, ...)
  }, .package = "vctrs")
  expect_identical(draw(), expected)
  expect_equal(nrow(expected), nrow(d))
})

test_that("Distinct ordered alluvial categories already establish facet pair order", {
  skip_if_not_installed("ggalluvial")
  local_mocked_bindings(.save_sized = function(p, ...) p, .package = "UtilsR")
  n <- 144L
  d <- data.frame(category = factor(sprintf("g%03d", seq_len(n))),
    group = factor(rep(c("A", "B"), n / 2L)), facet = rep(c("X", "Y"), n / 2L))
  run <- function(f) suppressMessages(f(d, "category", "group", facet = "facet",
     stratum_args = list(gap = 0), label_args = list(style = "none")))$data
  f <- plt_alluvial
  environment(f) <- list2env(list(order = function(...) {
    exprs <- as.list(substitute(list(...)))[-1L]
    if (identical(exprs[[1L]], quote(category_codes)))
      stop("sorted alluvial facet pairs already ordered by category")
    base::order(...)
  }), parent = environment(f))
  expected <- run(plt_alluvial)
  expect_identical(run(f), expected)
  expect_identical(sum(expected$count), n)
})

test_that("Every observed single-group alluvial stratum qualifies for its label", {
  skip_if_not_installed("ggalluvial")
  local_mocked_bindings(.save_sized = function(p, ...) p, .package = "UtilsR")
  d <- data.frame(x = factor(c("b", "a", "b"), levels = c("unused", "a", "b")),
                  g = factor("case"), facet = c("x", "y", "x"))
  f <- plt_alluvial
  environment(f) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(stat$count > 0 & stat$percent >= label_args$min_pct)))
      stop("filtered positive labels in a single-group alluvial plot")
    base::which(x, ...)
  }), parent = environment(f))
  draw <- function(fn) suppressMessages(fn(d, "x", "g", facet = "facet",
      label_args = list(style = "count", min_pct = 1)))$data
  expect_identical(draw(f), draw(plt_alluvial))
  expect_setequal(draw(f)$.label, c("case (1)", "case (2)"))
})

test_that("Alluvial counts skip unused levels of a long uniform ordered factor", {
  skip_if_not_installed("ggalluvial")
  local_mocked_bindings(.save_sized = function(p, ...) p, .package = "UtilsR")
  d <- data.frame(x = ordered(rep("B", 1450L), levels = c("A", "B", "C")),
                  group = factor(rep(c("one", "two"), 725L)))
  f <- plt_alluvial
  environment(f) <- list2env(list(tabulate = function(bin, nbins, ...) {
    if (identical(substitute(nbins), quote(length(value_levels))) && length(bin) >= 1024L &&
        identical(nbins, 3L)) stop("tallied unused alluvial categories")
    base::tabulate(bin, nbins, ...)
  }), parent = environment(f))
  draw <- function(fn) suppressMessages(fn(d, "x", "group", label_args = list(style = "none")))$data
  expect_identical(draw(f), draw(plt_alluvial))
  expect_equal(sum(draw(f)$count), nrow(d))
})

test_that("Consecutive alluvial facet-category pairs retain their stratum counts", {
  skip_if_not_installed("ggalluvial")
  d <- expand.grid(x = factor(letters[1:10]), facet = factor(1:4))
  d <- d[rep(seq_len(nrow(d)), each = 30L), , drop = FALSE]
  d$g <- factor(rep(c("one", "two"), nrow(d) / 2))
  run <- function() plt_alluvial(d, "x", "g", facet = "facet", label_args = list(style = "none"))$data
  want <- run()
  orig <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(codes)) && length(x) == nrow(d))
      stop("hashed ordered repeated alluvial pairs")
    orig(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), want)
})

test_that("Below-threshold alluvial strata do not allocate label row positions", {
  skip_if_not_installed("ggalluvial")
  d <- expand.grid(x = factor(letters[1:15]), g = factor(c("A", "B", "C")))
  f <- plt_alluvial
  environment(f) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(stat$count > 0 & stat$percent >= label_args$min_pct)))
      stop("indexed invisible alluvial labels")
    base::which(x, ...)
  }), parent = environment(f))
  draw <- function(fn) fn(d, "x", "g", label_args = list(style = "name", min_pct = .7))$data
  expect_identical(draw(f), draw(plt_alluvial))
  expect_true(all(is.na(draw(f)$.label)))
})

test_that("Long constant numeric alluvial strata retain their counts", {
  skip_if_not_installed("ggalluvial")
  d <- data.frame(category = rep.int(2.125, 1500L),
                  group = factor(rep(c("b", "a"), 750L)))
  run <- function() plt_alluvial(d, "category", "group", label_args = list(style = "none"))$data
  expected <- run()
  id <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(value)) && is.double(x) && length(x) == nrow(d))
      stop("grouped a uniform numeric alluvial category")
    id(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), expected)
  expect_equal(sum(expected$count), 1500L)
})

test_that("Descending sparse alluvial categories preserve their level order and counts", {
  skip_if_not_installed("ggalluvial")
  local_mocked_bindings(.save_sized = function(p, ...) p, .package = "UtilsR")
  n <- 1040L
  d <- data.frame(category = factor(seq.int(2L * n, 2L, by = -2L), levels = seq_len(3L * n)),
                  group = factor(rep("shared", n)))
  f <- plt_alluvial
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(codes)) && length(x) == n)
      stop("hashed distinct descending alluvial codes")
    base::unique(x, ...)
  }), parent = environment(f))
  draw <- function(fn) fn(d, "category", "group", label_args = list(style = "none"))$data
  expect_identical(draw(f), draw(plt_alluvial))
  expect_equal(sum(draw(f)$count), n)
})

test_that("Equal single-group alluvial captions are composed once", {
  skip_if_not_installed("ggalluvial")
  testthat::local_mocked_bindings(.save_sized = function(p, ...) p, .package = "UtilsR")
  n <- 1250L
  d <- data.frame(x = factor(rep(seq_len(n), each = 3L)), g = factor("Cohort"))
  f <- plt_alluvial
  environment(f) <- list2env(list(sprintf = function(fmt, ...) {
    if (identical(fmt, "%s (%s, %s)") && any(lengths(list(...)) > 1L))
      stop("repeated the same complete alluvial caption")
    base::sprintf(fmt, ...)
  }), parent = environment(f))
  p <- suppressMessages(f(d, "x", "g", label_args = list(style = "count_percent")))
  expect_identical(p$data$.label, rep.int("Cohort (3, 100.0%)", n))
  expect_identical(p$data$count, rep.int(3L, n))
})

test_that("Complete alluvial annotations reuse all row values", {
  skip_if_not_installed("ggalluvial")
  testthat::local_mocked_bindings(.save_sized = function(p, ...) p, .package = "UtilsR")
  d <- data.frame(category = rep(letters[1:6], 2L), group = rep(c("A", "B"), each = 6L))
  f <- plt_alluvial
  environment(f) <- list2env(stats::setNames(list(function(x, ...) {
    arg <- as.list(substitute(list(...)))[-1L]
    if (identical(arg, list(quote(show_label))) && length(x) == length(list(...)[[1L]]))
      stop("gathered every alluvial caption row")
    base::`[`(x, ...)
  }), "["), parent = environment(f))
  draw <- function(fn, min_pct = 0) suppressMessages(fn(d, "category", "group",
    label_args = list(style = "count_percent", min_pct = min_pct)))$data
  expect_identical(draw(f), draw(plt_alluvial))
  expect_identical(draw(f, .6), draw(plt_alluvial, .6))
})

test_that("Repeated sorted alluvial facet pairs reuse consecutive counts", {
  skip_if_not_installed("ggalluvial")
  testthat::local_mocked_bindings(.save_sized = function(p, ...) p, .package = "UtilsR")
  d <- expand.grid(g = factor(c("A", "B")), x = factor(seq_len(60L)),
                   f = factor(seq_len(12L)))
  f <- plt_alluvial
  environment(f) <- list2env(list(diff = function(x, ...) {
    if ("vec_run_sizes" %in% getNamespaceExports("vctrs") &&
        identical(substitute(x), quote(codes)) && length(x) >= 1024L)
      stop("differenced every repeated alluvial pair")
    base::diff(x, ...)
  }), parent = environment(f))
  draw <- function(fn) suppressMessages(fn(d, "x", "g", facet = "f",
    label_args = list(style = "none")))$data
  expect_identical(draw(f), draw(plt_alluvial))
})

test_that("Sparse alluvial factor runs retain counts and unused-level order", {
  skip_if_not_installed("ggalluvial")
  testthat::local_mocked_bindings(.save_sized = function(p, ...) p, .package = "UtilsR")
  keys <- rep(seq.int(10L, 200L, by = 10L), each = 60L)
  dictionary <- sprintf("L%05d", seq_len(4000L))
  f <- plt_alluvial
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(codes)) && length(x) == length(keys))
      stop("hashed sparse repeated alluvial factor codes")
    base::unique(x, ...)
  }), parent = environment(f))
  for (codes in list(keys, rev(keys))) {
    d <- data.frame(cat = structure(codes, levels = dictionary, class = c("ordered", "factor")),
                    group = factor("all"))
    draw <- function(fn) suppressMessages(fn(d, "cat", "group", label_args = list(style = "none")))$data
    expect_identical(draw(f), draw(plt_alluvial))
  }
})

test_that("Decreasing repeated alluvial facet pairs preserve count and order", {
  n <- 1440L
  d <- data.frame(category = factor(rep(c("b", "a", "b", "a"), each = n / 4L)),
                  facet = factor(rep(c("right", "left"), each = n / 2L)),
                  group = factor(rep(c("1", "2", "1"), n / 3L)))
  draw <- function() plt_alluvial(d, "category", "group", facet = "facet", save = NULL)$data
  expected <- draw()
  ids <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(codes)) && length(x) == n)
      stop("hashed repeated decreasing alluvial pairs")
    ids(x, ...)
  }, .package = "vctrs")
  expect_identical(draw(), expected)
})

test_that("Alluvial logical keys keep first-observed group order", {
  d <- data.frame(category = factor(rep(c("c", "b", "a"), 400L)),
                  g = rep(c(TRUE, FALSE, TRUE, TRUE), 300L))
  draw <- function() plt_alluvial(d, "category", "g", save = NULL)$data
  expected <- draw()
  group_ids <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.logical(x) && length(x) == nrow(d)) stop("hashed alluvial logical category codes")
    group_ids(x, ...)
  }, .package = "vctrs")
  expect_identical(draw(), expected)
  expect_identical(setdiff(levels(draw()$.group), ".gap_1"), c("TRUE", "FALSE"))
})

test_that("Ordered alluvial numeric category runs retain exact typed labels", {
  x <- rep(c(9, 3.0000000000000004, 3, -1), c(450L, 310L, 250L, 503L))
  d <- data.frame(x = x, g = rep(c("low", "high", "high"), length.out = length(x)))
  run <- function() suppressMessages(plt_alluvial(d, "x", "g", save = NULL))$data
  want <- run()
  ids <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(value)) && is.numeric(x) && length(x) == nrow(d))
      stop("hashed ordered repeated alluvial numeric keys")
    ids(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), want)
  expect_length(levels(want$.cat_var), 4L)
})

test_that("Alluvial text runs retain observation labels without a full dictionary", {
  n <- 1400L
  d <- data.frame(stage = rep(c("brief", "before", "\u00e9"), c(400L, 530L, 470L)),
                  end = rep(c("group 2", "group 1"), each = n / 2L))
  run <- function() plt_alluvial(d, cat_var = "stage", group = "end", label_args = list(style = "none"))$data
  want <- run()
  group <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(x, d$stage)) stop("hashed every consecutive alluvial label")
    group(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), want)
})

test_that("Calendar alluvial categories retain their observed order from consecutive rows", {
  n <- 1410L
  d <- data.frame(day = as.Date(rep(c(50, 20, -1), each = n / 3L), origin = "1970-01-01"),
                  end = rep(c("no", "yes"), length.out = n))
  draw <- function() plt_alluvial(d, "day", "end", label_args = list(style = "none"))$data
  want <- draw()
  unique <- vctrs::vec_unique
  local_mocked_bindings(vec_unique = function(x, ...) {
    if (inherits(x, "Date") && length(x) == n) stop("hashed every consecutive calendar alluvial row")
    unique(x, ...)
  }, .package = "vctrs")
  expect_identical(draw(), want)
})

test_that("Sparse alluvial factors with one observed category share its stratum code", {
  skip_if_not_installed("ggalluvial")
  lv <- paste0("v", seq_len(4200L))
  d <- data.frame(category = factor(rep(lv[[3100L]], 1800L), levels = lv),
                  group = factor(rep(c("a", "b"), 900L)))
  f <- plt_alluvial
  environment(f) <- list2env(list(getNamespaceExports = function(ns) {
    if (identical(ns, "vctrs"))
      stop("enumerated uniform sparse alluvial factor codes")
    base::getNamespaceExports(ns)
  }), parent = environment(f))
  expect_identical(f(d, "category", "group")$data, plt_alluvial(d, "category", "group")$data)
})

test_that("Singleton alluvial pairs populate exactly one group stratum", {
  d <- data.frame(category = letters[1:8], group = rep(c("b", "a"), 4L),
                  facet = rep(c("f1", "f2"), each = 4L))
  f <- plt_alluvial
  environment(f) <- list2env(list(tabulate = function(bin, nbins = max(1L, bin, na.rm = TRUE)) {
    if (identical(substitute(bin), quote(count_id))) stop("tabulated singleton alluvial strata")
    base::tabulate(bin, nbins)
  }), parent = environment(f))
  expected <- plt_alluvial(d, cat_var = "category", group = "group", facet = "facet")
  actual <- f(d, cat_var = "category", group = "group", facet = "facet")
  expect_identical(actual$data, expected$data)
})

test_that("Alluvial calendar validity formats only distinct run values", {
  date <- as.Date("2025-08-08") + rep(c(0, NA, 2, 4), each = 600L)
  d <- data.frame(day = date, group = rep(c("a", "b"), length.out = length(date)))
  f <- plt_alluvial
  environment(f) <- list2env(list(as.character = function(x, ...) {
    if (identical(substitute(x), quote(value)) && inherits(x, "Date") && length(x) == nrow(d))
      stop("formatted every calendar row for validity")
    base::as.character(x, ...)
  }), parent = environment(f))
  run <- function(fn) suppressMessages(fn(d, "day", "group", label_args = list(style = "none")))$data
  expect_identical(run(f), run(plt_alluvial))
  expect_false(anyNA(run(f)$.cat_var))
})

test_that("Descending distinct alluvial categories avoid hashing and preserve order", {
  d <- data.frame(x = seq(1100, 1) / 4, g = "A")
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  run <- function() suppressMessages(plt_alluvial(d, "x", "g", save = NULL,
                                        label_args = list(style = "none")))$data
  want <- run()
  f <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(value)) && is.numeric(x) && length(x) == nrow(d))
      stop("hashed decreasing unique alluvial category keys")
    f(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), want)
})

test_that("Alluvial category and group roles share the encoding of aliased native columns", {
  keys <- rep(c("a", "b", "b", "c"), 300L)
  d <- vctrs::new_data_frame(list(stage = keys, group = keys))
  f <- plt_alluvial
  converted <- 0L
  code <- .scatter_group_factor
  environment(f) <- list2env(list(.scatter_group_factor = function(value) {
    if (rlang::is_reference(value, keys)) {
      converted <<- converted + 1L
      if (converted > 1L) stop("encoded the same alluvial role column twice")
    }
    code(value)
  }), parent = environment(f))
  draw <- function(fn) fn(d, cat_var = "stage", group = "group")
  expect_identical(draw(f)$data, draw(plt_alluvial)$data)
  expect_identical(converted, 1L)
})

test_that("Sorted repeated alluvial counts expand label text from their run sizes", {
  skip_if_not("vec_run_sizes" %in% getNamespaceExports("vctrs"))
  stages <- sprintf("stage%04d", seq_len(1100L))
  vals <- rep(stages, times = rep(2:3, each = 550L))
  d <- data.frame(stage = vals, group = "present")
  local_mocked_bindings(.save_sized = function(p, ...) p, .package = "UtilsR")
  f <- plt_alluvial
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(table, 2:3) && length(x) == length(stages))
      stop("matched repeated alluvial count labels once per stratum")
    base::match(x, table, ...)
  }), parent = environment(f))
  draw <- function(fn) fn(d, cat_var = "stage", group = "group", label_args = list(style = "count"))
  expect_identical(draw(f)$data, draw(plt_alluvial)$data)
})

test_that("Aliased alluvial roles share missing-row validation", {
  x <- rep(c("a", "b", NA_character_), 440L)
  d <- data.frame(role1 = x, role2 = x)
  fn <- plt_alluvial
  reads <- 0L
  environment(fn) <- list2env(list(anyNA = function(v, ...) {
    if (identical(substitute(v), quote(value)) && identical(v, x)) reads <<- reads + 1L
    base::anyNA(v, ...)
  }), parent = environment(fn))
  expect <- suppressMessages(plt_alluvial(d, cat_var = "role1", group = "role2"))
  actual <- suppressMessages(fn(d, cat_var = "role1", group = "role2"))
  expect_identical(actual$data, expect$data)
  expect_identical(reads, 1L)
})

test_that("Distinct alluvial calendar levels use their existing positions", {
  date <- as.Date("2024-02-01") + seq_len(1040L)
  d <- data.frame(day = date, g = rep(c("A", "B"), 520L))
  local_mocked_bindings(.save_sized = function(p, ...) p, .package = "UtilsR")
  run <- function() suppressMessages(plt_alluvial(d, cat_var = "day", group = "g", label_args = list(style = "none")))
  expected <- run()$data
  native <- vctrs::vec_run_sizes
  local_mocked_bindings(vec_run_sizes = function(x, ...) {
    if (identical(x, unclass(date))) stop("counted runs for distinct alluvial dates")
    native(x, ...)
  }, .package = "vctrs")
  expect_identical(run()$data, expected)
})

test_that("Alluvial completeness checks reuse aliased native dates", {
  dates <- as.Date("2024-01-01") + rep(1:2, each = 650L)
  d <- vctrs::new_data_frame(list(category = dates, group = dates))
  draw <- plt_alluvial
  scans <- 0L
  native <- .alluvial_calendar_runs
  environment(draw) <- list2env(list(.alluvial_calendar_runs = function(x) {
    if (inherits(x, "Date")) scans <<- scans + 1L
    native(x)
  }, .save_sized = function(p, ...) p), parent = environment(draw))
  run <- function(fn) suppressMessages(fn(d, cat_var = "category", group = "group", label_args = list(style = "none")))$data
  expect_identical(run(draw), run(plt_alluvial))
  expect_identical(scans, 1L)
})

test_that("Native calendar roles reuse their observed alluvial category encoding", {
  days <- as.Date("2025-02-01") + rep(c(2, 4, 7), each = 460L)
  d <- vctrs::new_data_frame(list(cat = days, visit = days))
  f <- plt_alluvial
  reads <- 0L
  environment(f) <- list2env(list(as.character = function(x, ...) {
    if (identical(substitute(x), quote(value[cumsum(sizes)])) && inherits(x, "Date"))
      reads <<- reads + 1L
    base::as.character(x, ...)
  }), parent = environment(f))
  run <- function(fn) suppressMessages(fn(d, cat_var = "cat", group = "visit",
    label_args = list(style = "none")))[["data"]]
  expect_identical(run(f), run(plt_alluvial))
  expect_identical(reads, 1L)
})

test_that("Opposite logical alluvial endpoints establish both observed levels", {
  n <- 1240L
  flags <- rep(c(TRUE, FALSE), n / 2L)
  d <- data.frame(category = flags, group = rep(c("A", "B"), each = n / 2L))
  f <- plt_alluvial
  environment(f) <- list2env(list(all = function(..., na.rm = FALSE) {
    if (identical(substitute(list(...))[[2L]], quote(value)) && identical(list(...)[[1L]], flags))
      stop("scanned alluvial flags after finding both endpoint levels")
    base::all(..., na.rm = na.rm)
  }), parent = environment(f))
  run <- function(fn) suppressMessages(fn(d, cat_var = "category", group = "group"))[["data"]]
  expect_identical(run(f), run(plt_alluvial))
})

test_that("Alluvial facet and category aliases use their observed factor codes directly", {
  category <- factor(rep(c("C", "A", "B", "A"), 350L), levels = c("C", "A", "B", "unused"))
  d <- vctrs::new_data_frame(list(cat = category, facet = category,
    group = rep(c("case", "control"), 700L)))
  f <- plt_alluvial
  environment(f) <- list2env(list(as.integer = function(x, ...) {
    if (identical(substitute(x), quote(plot_input$.facet)))
      stop("packed redundant facet and category codes in alluvial pairs")
    base::as.integer(x, ...)
  }), parent = environment(f))
  run <- function(fn) suppressMessages(fn(d, "cat", "group", facet = "facet",
    label_args = list(style = "none")))[["data"]]
  expect_identical(run(f), run(plt_alluvial))
})

test_that("Dense alluvial tables reuse counted strata for pair totals", {

  n <- 6000L
  d <- data.frame(x = factor(rep(letters[1:6], length.out = n)),
                  g = factor(rep(c("a", "b", "c"), each = n / 3L)))
  f <- plt_alluvial
  environment(f) <- list2env(list(tabulate = function(bin, nbins = max(1L, bin, na.rm = TRUE)) {
    if (identical(substitute(bin), quote(pair_id)) && length(bin) == n)
      stop("retallied each alluvial row for its pair total")
    base::tabulate(bin, nbins)
  }), parent = environment(f))
  draw <- function(fn) fn(d, "x", "g")$data
  expect_identical(draw(f), draw(plt_alluvial))

})

test_that("Positive alluvial label cutoffs use percentages directly", {

  d <- data.frame(x = rep(letters[1:5], each = 40L),
                  g = rep(c("a", "b"), times = c(160L, 40L)))
  f <- plt_alluvial
  environment(f) <- list2env(list(which = function(x, ...) {
    expr <- paste(deparse(substitute(x)), collapse = " ")
    if (grepl("stat$count > 0 &", expr, fixed = TRUE)) stop("tested a second positive count for the label cutoff")
    base::which(x, ...)
  }), parent = environment(f))
  draw <- function(fn) fn(d, "x", "g", label_args = list(style = "count_percent", min_pct = .7))$data
  expect_identical(draw(f), draw(plt_alluvial))
  expect_identical(sum(!is.na(draw(f)$.label)), 5L)

})

test_that("Alluvial label ranges check count endpoints before testing uniformity", {
  n <- 1120L
  cats <- sprintf("b%04d", seq_len(n))
  d <- data.frame(category = factor(c(cats, tail(cats, 1L)), levels = cats))
  d$group <- factor("yes")
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  f <- plt_alluvial
  environment(f) <- list2env(list(min = function(x, ...) {
    if (identical(substitute(x), quote(values)) && length(x) == n) stop("performed redundant work")
    base::min(x, ...)
  }), parent = environment(f))
  run <- function(fn) suppressMessages(fn(d, "category", "group", label_args = list(style = "count"), fmt_text = NULL, save = NULL))$data
  expect_identical(run(f), run(plt_alluvial))
})

test_that("A single alluvial pair counts groups from factor storage", {
  f <- plt_alluvial
  environment(f) <- list2env(list("as.integer" = function(x, ...) {
    if (identical(substitute(x), quote(plot_input$.group))) stop("performed redundant work")
    base::"as.integer"(x, ...)
  }), parent = environment(f))
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  d <- data.frame(cat = factor(rep("A", 1400L)), group = rep(c("one", "two"), c(900L, 500L)))
  plot <- function(fn) fn(d, "cat", "group", fmt_text = NULL, save = NULL)$data
  expect_identical(plot(f), plot(plt_alluvial))
})

test_that("Ordered alluvial counts format their consecutive runs", {
  f <- plt_alluvial
  environment(f) <- list2env(list("unique" = function(x, ...) {
    if (identical(substitute(x), quote(values)) && length(x) == 1200L) stop("performed redundant work")
    base::"unique"(x, ...)
  }), parent = environment(f))
  skip_if(!"vec_run_sizes" %in% getNamespaceExports("vctrs"))
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  cats <- sprintf("c%04d", 1:1200)
  d <- data.frame(cat = factor(rep(cats, rep(1:3, each = 400L)), levels = cats),
                  group = "only")
  run <- function(fn) fn(d, "cat", "group", label_args = list(style = "count"),
                         fmt_text = NULL, save = NULL)$data
  expect_identical(run(f), run(plt_alluvial))
})

test_that("Sparse factor alluvial groups reuse a descending ordering key", {

  f <- plt_alluvial
  passes <- 0L
  environment(f) <- list2env(list("-" = function(x, y) {
    if (missing(y) && identical(substitute(x), quote(codes)) && length(x) == 1400L)
      passes <<- passes + 1L
    if (missing(y)) base::"-"(x) else base::"-"(x, y)
  }), parent = environment(f))
  levels <- sprintf("a%04d", 1:1900)
  d <- data.frame(cat = factor(rep(levels[7:1], each = 200L), levels = levels),
                  group = rep(c("one", "two"), 700L))
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  draw <- function(fn) fn(d, "cat", "group", fmt_text = NULL, save = NULL)$data
  expect_identical(draw(f), draw(plt_alluvial))
  expect_identical(passes, 1L)
})

test_that("Repeated descending numeric alluvial keys use one signed ordering vector", {
  skip_if_not_installed("ggalluvial")
  n <- 1400L
  d <- data.frame(cat = rep(seq.int(350L, 1L) / 3, each = 4L),
                  group = factor(rep(c("a", "b"), n / 2L)))
  signed <- 0L
  f <- plt_alluvial
  environment(f) <- list2env(list(
    .save_sized = function(p, ...) p,
    "-" = function(x, y) {
      if (missing(y) && identical(substitute(x), quote(value)) && length(x) == n) {
        signed <<- signed + 1L
        if (signed > 1L) stop("performed redundant work")
      }
      if (missing(y)) base::"-"(x) else base::"-"(x, y)
    }
  ), parent = environment(f))
  expected <- plt_alluvial
  environment(expected) <- list2env(list(.save_sized = function(p, ...) p), parent = environment(expected))
  draw <- function(fn) suppressMessages(fn(d, "cat", "group", label_args = list(style = "none")))$data
  expect_identical(draw(f), draw(expected))
  expect_identical(signed, 1L)
})

test_that("Probe calendar repetition before looking up alluvial run support", {
  f <- .alluvial_calendar_runs
  environment(f) <- list2env(list("getNamespaceExports" = function(...) stop("unnecessary getNamespaceExports call")), parent = environment(f))
  dates <- as.Date("2000-01-01") + 1:2048
  expect_null(f(dates))
})

test_that("Read sorted alluvial calendar labels from their run ends", {
  f <- plt_alluvial
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(cumsum(sizes))) && exists("ordered", parent.frame(), inherits = FALSE)) stop("unnecessary - call")
    base::`-`(x, ...)
  }), parent = environment(f))
  skip_if_not_installed("ggalluvial")
  d <- data.frame(cat = as.Date("2026-01-01") + rep(1:24, each = 60), g = c("a", "b"))
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  draw <- function(fn) suppressMessages(fn(d, "cat", "g", fmt_text = NULL, save = NULL))$data
  expect_identical(draw(f), draw(plt_alluvial))
})

test_that("Generate decreasing sparse alluvial ranks in the required order", {
  f <- plt_alluvial
  environment(f) <- list2env(list("rev" = function(x, ...) {
    if (identical(substitute(x), quote(positions))) stop("unnecessary rev call")
    base::`rev`(x, ...)
  }), parent = environment(f))
  skip_if_not_installed("ggalluvial")
  d <- data.frame(cat = ordered(rep(7:1, each = 200L), levels = 1:1900), g = c("j", "m"))
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  draw <- function(fn) suppressMessages(fn(d, "cat", "g", fmt_text = NULL, save = NULL))$data
  expect_identical(draw(f), draw(plt_alluvial))
})

test_that("Extract integer alluvial categories at cumulative counts", {
  f <- plt_alluvial
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(cumsum(sizes)))) stop("unnecessary - call")
    base::`-`(x, ...)
  }), parent = environment(f))
  skip_if_not_installed("ggalluvial")
  d <- data.frame(cat = rep(1:30, each = 48L), g = c("a", "b"))
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  draw <- function(fn) suppressMessages(fn(d, "cat", "g", fmt_text = NULL, save = NULL))$data
  expect_identical(draw(f), draw(plt_alluvial))
})

test_that("Avoid rechecking integer alluvial labels for formatting collisions", {
  f <- plt_alluvial
  environment(f) <- list2env(list("anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(value_levels))) stop("unnecessary anyDuplicated call")
    base::`anyDuplicated`(x, ...)
  }), parent = environment(f))
  skip_if_not_installed("ggalluvial")
  d <- data.frame(cat = rep(c(7L, 0L, -3L, 7L), 50L), g = factor(c("a", "b")))
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  draw <- function(fn) suppressMessages(fn(d, "cat", "g", fmt_text = NULL, save = NULL))$data
  expect_identical(draw(f), draw(plt_alluvial))
})

test_that("Reuse consecutive pair boundaries when extracting alluvial strata", {
  f <- plt_alluvial
  environment(f) <- list2env(list("duplicated" = function(x, ...) {
    if (identical(substitute(x), quote(pair_id))) stop("unnecessary duplicated call")
    base::`duplicated`(x, ...)
  }), parent = environment(f))
  skip_if_not_installed("ggalluvial")
  d <- data.frame(cat = rep(1:10, each = 120), g = c("a", "b"), panel = rep(1:2, each = 600))
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  draw <- function(fn) suppressMessages(fn(d, "cat", "g", facet = "panel", fmt_text = NULL, save = NULL))$data
  expect_identical(draw(f), draw(plt_alluvial))
})

test_that("Sum alluvial strata without copying them into a matrix", {
  f <- plt_alluvial
  environment(f) <- list2env(list("matrix" = function(x, ...) {
    if (identical(substitute(x), quote(stratum_counts))) stop("unnecessary matrix call")
    base::`matrix`(x, ...)
  }), parent = environment(f))
  skip_if_not_installed("ggalluvial")
  d <- data.frame(cat = rep(1:5, 80), g = c("a", "b"))
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  draw <- function(fn) suppressMessages(fn(d, "cat", "g", fmt_text = NULL, save = NULL))$data
  expect_identical(draw(f), draw(plt_alluvial))
})

test_that("Check calendar completeness at the ends of alluvial runs", {
  f <- plt_alluvial
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(cumsum(sizes))) && exists("required", parent.frame(), inherits = FALSE)) stop("unnecessary - call")
    base::`-`(x, ...)
  }), parent = environment(f))
  skip_if_not_installed("ggalluvial")
  d <- data.frame(cat = as.Date("2026-01-01") + rep(1:24, each = 60), g = c("a", "b"))
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  draw <- function(fn) suppressMessages(fn(d, "cat", "g", fmt_text = NULL, save = NULL))$data
  expect_identical(draw(f), draw(plt_alluvial))
})

test_that("Defer calendar run discovery until duplicate timestamps are found", {
  f <- plt_alluvial
  environment(f) <- list2env(list("getNamespaceExports" = function(x, ...) {
    if (exists("calendar", parent.frame(), inherits = FALSE)) stop("unnecessary getNamespaceExports call")
    base::`getNamespaceExports`(x, ...)
  }), parent = environment(f))
  skip_if_not_installed("ggalluvial")
  d <- data.frame(cat = as.Date("2000-01-01") + 1:1050, g = factor("one"))
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  draw <- function(fn) suppressMessages(fn(d, "cat", "g", fmt_text = NULL, save = NULL))$data
  expect_identical(draw(f), draw(plt_alluvial))
})

test_that("Use the retained row count for a single alluvial pair", {
  f <- plt_alluvial
  environment(f) <- list2env(list("sum" = function(x, ...) {
    if (identical(substitute(x), quote(stratum_counts))) stop("unnecessary sum call")
    base::`sum`(x, ...)
  }), parent = environment(f))
  skip_if_not_installed("ggalluvial")
  d <- data.frame(cat = "one", g = rep(letters[1:5], 3))
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  draw <- function(fn) suppressMessages(fn(d, "cat", "g", fmt_text = NULL, save = NULL))$data
  expect_identical(draw(f), draw(plt_alluvial))
})

test_that("Use unreplicated pair codes in single group alluvial tables", {
  f <- plt_alluvial
  environment(f) <- list2env(list("rep.int" = function(x, ...) {
    if (identical(substitute(x), quote(facet_codes)) || identical(substitute(x), quote(category_codes))) stop("unnecessary rep.int call")
    base::`rep.int`(x, ...)
  }), parent = environment(f))
  skip_if_not_installed("ggalluvial")
  d <- data.frame(cat = rep(letters[1:4], 12L), g = "a")
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  draw <- function(fn) suppressMessages(fn(d, "cat", "g", fmt_text = NULL, save = NULL))$data
  expect_identical(draw(f), draw(plt_alluvial))
})

test_that("Use the group code sequence for one alluvial category pair", {
  f <- plt_alluvial
  environment(f) <- list2env(list("rep" = function(x, ...) {
    if (identical(substitute(x), quote(seq_len(n_groups)))) stop("unnecessary rep call")
    base::`rep`(x, ...)
  }), parent = environment(f))
  skip_if_not_installed("ggalluvial")
  d <- data.frame(cat = "one", g = rep(letters[1:4], 6L))
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  draw <- function(fn) suppressMessages(fn(d, "cat", "g", fmt_text = NULL, save = NULL))$data
  expect_identical(draw(f), draw(plt_alluvial))
})

test_that("Omit alluvial annotation scans when no labels qualify", {
  f <- plt_alluvial
  environment(f) <- list2env(list("is.na" = function(x, ...) {
    if (identical(substitute(x), quote(stat$.label))) stop("unnecessary is.na call")
    base::`is.na`(x, ...)
  }), parent = environment(f))
  skip_if_not_installed("ggalluvial")
  d <- data.frame(cat = rep(letters[1:3], 12L), g = c("a", "b"))
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  draw <- function(fn) suppressMessages(fn(d, "cat", "g", label_args = list(style = "name", min_pct = 0.99), fmt_text = NULL, save = NULL))$data
  expect_identical(draw(f), draw(plt_alluvial))
})

test_that("Use declared group levels for complete alluvial annotations", {
  f <- plt_alluvial
  environment(f) <- list2env(list("as.character" = function(x, ...) {
    if (is.factor(x) && length(x) == 6L) stop("unnecessary as.character call")
    base::`as.character`(x, ...)
  }), parent = environment(f))
  skip_if_not_installed("ggalluvial")
  d <- data.frame(cat = rep(letters[1:3], 12L), g = c("a", "b"))
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  draw <- function(fn) suppressMessages(fn(d, "cat", "g", label_args = list(style = "name"), fmt_text = NULL, save = NULL))$data
  expect_identical(draw(f), draw(plt_alluvial))
})

test_that("Use known group blocks when interleaving alluvial gap levels", {
  f <- plt_alluvial
  environment(f) <- list2env(list("as.integer" = function(x, ...) {
    if (identical(substitute(x), quote(stat$.group))) stop("unnecessary as.integer call")
    base::`as.integer`(x, ...)
  }), parent = environment(f))
  skip_if_not_installed("ggalluvial")
  d <- data.frame(cat = rep(letters[1:3], 12L), g = c("a", "b"))
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  draw <- function(fn) suppressMessages(fn(d, "cat", "g", fmt_text = NULL, save = NULL))$data
  expect_identical(draw(f), draw(plt_alluvial))
})

test_that("Reuse alluvial pair totals directly for a single spacer", {
  f <- plt_alluvial
  environment(f) <- list2env(list("rep.int" = function(x, ...) {
    if (identical(substitute(x), quote(observed$group_total))) stop("unnecessary rep.int call")
    base::`rep.int`(x, ...)
  }), parent = environment(f))
  skip_if_not_installed("ggalluvial")
  d <- data.frame(cat = rep(letters[1:3], 12L), g = c("a", "b"))
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  draw <- function(fn) suppressMessages(fn(d, "cat", "g", fmt_text = NULL, save = NULL))$data
  expect_identical(draw(f), draw(plt_alluvial))
})

test_that("Assign single alluvial spacer factors from existing pair columns", {
  f <- plt_alluvial
  environment(f) <- list2env(list("rep.int" = function(x, ...) {
    if (identical(substitute(x), quote(observed$.facet))) stop("unnecessary rep.int call")
    base::`rep.int`(x, ...)
  }), parent = environment(f))
  skip_if_not_installed("ggalluvial")
  d <- data.frame(cat = rep(letters[1:3], 12L), g = c("a", "b"))
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  draw <- function(fn) suppressMessages(fn(d, "cat", "g", fmt_text = NULL, save = NULL))$data
  expect_identical(draw(f), draw(plt_alluvial))
})

test_that("Compute alluvial facet gap maxima from existing pair indices", {
  f <- plt_alluvial
  environment(f) <- list2env(list("as.integer" = function(x, ...) {
    if (identical(substitute(x), quote(observed$.facet))) stop("unnecessary as.integer call")
    base::`as.integer`(x, ...)
  }), parent = environment(f))
  skip_if_not_installed("ggalluvial")
  d <- data.frame(cat = rep(letters[1:3], 12L), g = c("a", "b"), panel = rep(1:2, each = 18L))
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  draw <- function(fn) suppressMessages(fn(d, "cat", "g", facet = "panel", y_type = "count", fmt_text = NULL, save = NULL))$data
  expect_identical(draw(f), draw(plt_alluvial))
})
