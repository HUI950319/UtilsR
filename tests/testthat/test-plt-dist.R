dist_test_plot <- function(...) {
  output <- utils::capture.output(p <- plt_dist(...))
  p
}

test_that("bar calculations do not overwrite selected input names", {
  data <- data.frame(x = c("A", "A", "B", "B"),
                     group = c("F", "M", "F", "M"))
  original <- data
  reference <- ggplot2::ggplot_build(
    dist_test_plot(data, c("x", "group"), type = "bar")
  )$data

  for (column in c("x", "group")) {
    for (name in c("n", "prop", ".lab")) {
      renamed <- data
      names(renamed)[names(renamed) == column] <- name
      variables <- if (column == "x") c(name, "group") else c("x", name)
      p <- dist_test_plot(renamed, variables, type = "bar")
      expect_identical(as.character(p$data[[name]]),
                       as.character(factor(data[[column]])))
      expect_equal(ggplot2::ggplot_build(p)$data, reference)
    }
  }
  expect_identical(data, original)
})

dist_label_data <- function() {
  data.frame(x = rep(c("A", "B"), c(1500, 3)),
             group = c(rep("F", 1499), "M", "F", "M", "M"))
}

test_that("plt_dist packs its plot settings into plt_alluvial-style lists", {
  expect_identical(
    names(formals(plt_dist)),
    c("data", "dis_vars", "type", "facet", "color", "alpha", "label_args",
      "flow_args", "stratum_args", "facet_args", "legend_args", "fmt_text",
      "theme_use", "save")
  )
  defaults <- lapply(
    c("label_args", "flow_args", "stratum_args", "facet_args", "legend_args"),
    \(argument) eval(formals(plt_dist)[[argument]])
  )
  expect_identical(defaults, list(
    list(style = "count_percent", min_pct = 0, size = NULL, color = "black",
         box = TRUE, fill = "white", alpha = 1, pct_accuracy = 0.1),
    list(curve_type = "linear"),
    list(width = 0.5, color = "gray50", linewidth = 0.3, gap = 0.01),
    list(nrow = NULL, ncol = NULL, scales = "fixed"),
    list(position = NULL, ncol = 1)
  ))
  data <- data.frame(x = c("A", "B"), group = c("F", "M"))
  # `label` partially matches `label_args`, so an old string value is rejected there.
  expect_error(plt_dist(data, c("x", "group"), label = "none"), "label_args.*named list")
  expect_error(plt_dist(data, c("x", "group"), gap = 0), "unused argument")
  expect_error(plt_dist(data, c("x", "group"), curve_type = "linear"), "unused argument")
  for (argument in c("label_args", "flow_args", "stratum_args", "facet_args",
                     "legend_args")) {
    expect_error(rlang::exec(plt_dist, data, c("x", "group"), type = "bar",
                             !!!stats::setNames(list(list(unknown = 1)), argument)),
                 "unknown")
  }
  expect_error(plt_dist(data, c("x", "group"), type = "bar",
                        label_args = list(style = "name")), "label_args\\$style")
  expect_error(plt_dist(data, c("x", "group"), type = "bar",
                        label_args = list(pct_accuracy = 0)), "pct_accuracy")
  expect_error(plt_dist(data, c("x", "group"), type = "bar",
                        legend_args = list(position = "middle")), "position")
})

test_that("list-argument errors name the plotting function", {
  data <- data.frame(x = c("A", "B"), group = c("F", "M"))
  calls <- list(
    plt_dist = quote(plt_dist(data, c("x", "group"), type = "bar",
                              label_args = list(unknown = 1))),
    plt_alluvial = quote(plt_alluvial(data, "x", "group",
                                      flow_args = list(unknown = 1))),
    plt_sankey = quote(plt_sankey(data, c("x", "group"),
                                  node_args = list(unknown = 1)))
  )
  needs <- c(plt_dist = "ggplot2", plt_alluvial = "ggalluvial", plt_sankey = "ggsankey")
  for (fn in names(calls)) {
    if (!requireNamespace(needs[[fn]], quietly = TRUE)) next
    err <- tryCatch(eval(calls[[fn]]), error = identity)
    expect_match(conditionMessage(err), "has unknown field: ")
    expect_identical(rlang::call_name(conditionCall(err)), fn)
  }
})

test_that("bar labels, axis and label boxes follow label_args", {
  bar <- dist_test_plot(dist_label_data(), c("x", "group"), type = "bar")
  labels <- ggplot2::layer_data(bar, 2L)
  expect_identical(labels$label,
                   c("1,499 (99.9%)", "1 (0.1%)", "1 (33.3%)", "2 (66.7%)"))
  expect_true(all(labels$fill == "white"))
  expect_equal(unique(labels$size), (14 - 4) / ggplot2::.pt)
  bars <- ggplot2::layer_data(bar, 1L)
  expect_equal(labels$y, (bars$ymin + bars$ymax) / 2)
  built <- ggplot2::ggplot_build(bar)
  expect_identical(built$layout$panel_params[[1]]$y$get_labels(),
                   c("0%", "25%", "50%", "75%", "100%"))

  wrap <- dist_test_plot(dist_label_data(), c("x", "group"), type = "bar",
                         label_args = list(style = "count_percent_wrap",
                                           min_pct = 0.05, pct_accuracy = 1,
                                           size = 4, box = FALSE, color = "red"))
  expect_s3_class(wrap$layers[[2]]$geom, "GeomText")
  labels <- ggplot2::layer_data(wrap, 2L)
  expect_identical(labels$label[!is.na(labels$label)],
                   c("1,499\n100%", "1\n33%", "2\n67%"))
  expect_true(all(labels$colour == "red"))
  expect_equal(unique(labels$size), 4)

  heat <- data.frame(x = c("A", "B"), y = "C", group = c("F", "M"))
  tiles <- dist_test_plot(heat, c("x", "y", "group"),
                          label_args = list(style = "count_percent_wrap"))
  expect_identical(as.character(ggplot2::layer_data(tiles, 2L)$label), c("F", "M"))
  expect_equal(unique(ggplot2::layer_data(tiles, 2L)$size), (14 - 2) / ggplot2::.pt)
})

test_that("distribution labels inherit base font size from partial themes", {
  previous <- ggplot2::theme_get()
  withr::defer(ggplot2::theme_set(previous))
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  data <- data.frame(x = rep(c("A", "B"), each = 2),
                     y = rep(c("C", "D"), 2), group = rep(c("F", "M"), 2))
  partials <- list(ggplot2::theme(),
                   ggplot2::theme(axis.text = ggplot2::element_text(colour = "red")),
                   ggplot2::theme(text = ggplot2::element_text(colour = "red")),
                   ggplot2::theme(complete = TRUE))
  defaults <- list(ggplot2::theme_bw(base_size = 30), ggplot2::theme(),
                   ggplot2::theme(axis.text = ggplot2::element_text(colour = "red")))
  label_fonts <- function(grob, labels) {
    if (inherits(grob, "text") && any(as.character(grob$label) %in% labels))
      return(grob$gp$fontsize)
    children <- c(grob$grobs, as.list(grob$children))
    unlist(lapply(children, label_fonts, labels = labels), use.names = FALSE)
  }
  for (i in seq_along(defaults)) {
    ggplot2::theme_set(defaults[[i]])
    themes <- if (i == 1L) partials else partials[1:2]
    expected_sizes <- if (i == 1L) c(26, 28) else c(7, 9)
    for (thm in themes) {
      for (heatmap in c(FALSE, TRUE)) {
        variables <- if (heatmap) c("x", "y", "group") else c("x", "group")
        expected <- expected_sizes[if (heatmap) 2L else 1L]
        p <- dist_test_plot(data, variables, type = "bar", theme_use = thm,
                           label_args = list(style = "count", box = FALSE))
        built <- ggplot2::ggplot_build(p)
        expect_equal(unique(built$data[[2L]]$size) * ggplot2::.pt, expected)
        expect_equal(unique(label_fonts(ggplot2::ggplotGrob(p),
                                        built$data[[2L]]$label)), expected)
      }
    }
    expect_identical(ggplot2::theme_get(), defaults[[i]])
  }
})

test_that("distribution label font inheritance respects complete and explicit sizes", {
  previous <- ggplot2::theme_set(ggplot2::theme_bw(base_size = 30))
  withr::defer(ggplot2::theme_set(previous))
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  data <- data.frame(x = rep(c("A", "B"), each = 2),
                     y = rep(c("C", "D"), 2), group = rep(c("F", "M"), 2))
  for (heatmap in c(FALSE, TRUE)) {
    variables <- if (heatmap) c("x", "y", "group") else c("x", "group")
    complete <- dist_test_plot(data, variables, type = "bar",
                              theme_use = ggplot2::theme_bw(base_size = 18))
    expect_equal(unique(ggplot2::layer_data(complete, 2L)$size) * ggplot2::.pt,
                 if (heatmap) 16 else 14)
    explicit <- dist_test_plot(data, variables, type = "bar",
                              theme_use = ggplot2::theme(),
                              label_args = list(size = 4.5))
    expect_equal(unique(ggplot2::layer_data(explicit, 2L)$size), 4.5)
    default <- dist_test_plot(data, variables, type = "bar")
    expect_equal(unique(ggplot2::layer_data(default, 2L)$size) * ggplot2::.pt,
                 if (heatmap) 12 else 10)
  }
})

test_that("alluvial partial themes retain their own base font fallback", {
  skip_if_not_installed("ggalluvial")
  previous <- ggplot2::theme_set(ggplot2::theme_bw(base_size = 30))
  withr::defer(ggplot2::theme_set(previous))
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  data <- data.frame(x = rep(c("A", "B"), each = 2), group = rep(c("F", "M"), 2))
  p <- dist_test_plot(data, c("x", "group"), theme_use = ggplot2::theme())
  expect_equal(ggplot2::calc_element("text", ggplot2::ggplot_build(p)$plot$theme)$size, 14)
  expect_equal(unique(ggplot2::layer_data(p, 3L)$size), 3)
  expect_identical(p$theme$axis.text$colour, "black")
})

test_that("bar segments stack in legend order, like the alluvial strata", {
  data <- data.frame(x = rep(c("A", "B"), each = 6),
                     g = factor(rep(c("g1", "g2", "g3"), 4)))
  bar <- dist_test_plot(data, c("x", "g"), type = "bar")
  bars <- ggplot2::layer_data(bar, 1L)
  first <- bars[bars$x == 1, ]
  expect_identical(levels(data$g)[first$group[order(-first$ymax)]],
                   c("g1", "g2", "g3"))
  expect_equal(ggplot2::layer_data(bar, 2L)$y, (bars$ymin + bars$ymax) / 2)
})

test_that("labelled categories show their value labels in every mode", {
  data <- data.frame(x = rep(c("A", "B"), 3))
  data$sex <- labelled::labelled(rep(c(1, 2, 1), 2), c(Male = 1, Female = 2))
  for (type in c("bar", "alluvial")) {
    if (type == "alluvial" && !requireNamespace("ggalluvial", quietly = TRUE)) next
    p <- dist_test_plot(data, c("x", "sex"), type = type,
                        color = c(Female = "red", Male = "blue"))
    fill <- ggplot2::ggplot_build(p)$plot$scales$get_scales("fill")
    expect_equal(as.character(fill$get_breaks()), c("Male", "Female"))
  }
  heat <- data.frame(x = c("A", "B"), y = "C")
  heat$z <- labelled::labelled(c(1, 2), c(Low = 1, High = 2))
  tiles <- dist_test_plot(heat, c("x", "y", "z"))
  expect_identical(as.character(ggplot2::layer_data(tiles, 2L)$label),
                   c("Low", "High"))
})

test_that("bar facets use observed levels and the facet and legend lists", {
  data <- data.frame(
    x = factor(rep(c("A", "B"), 6), levels = c("A", "B", "Unused")),
    group = rep(c("F", "M"), each = 6),
    panel = factor(rep(c("P1", "P2", "P3"), 4),
                   levels = c("P1", "P2", "P3", "U1", "U2", "U3", "U4"))
  )
  p <- dist_test_plot(data, c("x", "group"), type = "bar", facet = "panel")
  layout <- ggplot2::ggplot_build(p)$layout$layout
  expect_identical(c(max(layout$ROW), max(layout$COL)), c(1L, 3L))
  custom <- dist_test_plot(data, c("x", "group"), type = "bar", facet = "panel",
                           facet_args = list(ncol = 1, scales = "free_x"),
                           legend_args = list(position = "bottom", ncol = 2))
  layout <- ggplot2::ggplot_build(custom)$layout$layout
  expect_identical(c(max(layout$ROW), max(layout$COL)), c(3L, 1L))
  expect_true(custom$facet$params$free$x)
  expect_identical(custom$theme$legend.position, "bottom")
  expect_identical(custom$guides$guides$fill$params$ncol, 2)
  skip_if_not_installed("RegR")
  plain <- dist_test_plot(droplevels(data), c("x", "group"), type = "bar",
                          facet = "panel")
  expect_equal(attr(p, "plot_size"), attr(plain, "plot_size"))
})

test_that("alluvial mode forwards the list settings to plt_alluvial", {
  skip_if_not_installed("ggalluvial")
  p <- dist_test_plot(dist_label_data(), c("x", "group"))
  expect_identical(p$data$.label[!is.na(p$data$.label)],
                   c("F (1,499, 99.9%)", "F (1, 33.3%)", "M (1, 0.1%)", "M (2, 66.7%)"))
  expect_equal(unique(ggplot2::layer_data(p, 3L)$size), 3)
  wrap <- dist_test_plot(
    dist_label_data(), c("x", "group"), theme_use = theme_my(base_size = 21),
    label_args = list(style = "count_percent_wrap", min_pct = 0.05, pct_accuracy = 1),
    flow_args = list(curve_type = "sigmoid"),
    stratum_args = list(width = 0.3, gap = 0),
    legend_args = list(position = "bottom")
  )
  expect_identical(wrap$data$.label[!is.na(wrap$data$.label)],
                   c("F\n1,499 (100%)", "F\n1 (33%)", "M\n2 (67%)"))
  expect_equal(unique(ggplot2::layer_data(wrap, 3L)$size), 3 * 21 / 14)
  expect_identical(wrap$layers[[1]]$geom_params$curve_type, "sigmoid")
  strata <- ggplot2::layer_data(wrap, 2L)
  expect_equal(unique(round(strata$xmax - strata$xmin, 6)), 0.3)
  expect_false(any(wrap$data$.is_gap))
  expect_identical(wrap$theme$legend.position, "bottom")
})

test_that("distribution counts ignore unrelated input grouping", {
  data <- data.frame(x = rep(c("A", "B"), each = 4),
                     group = rep(c("F", "M"), 4),
                     batch = rep(c("b1", "b1", "b2", "b2"), 2))
  data$tile <- paste(data$x, data$group)
  for (input in list(dplyr::group_by(data, batch), dplyr::rowwise(data))) {
    original <- input
    for (variables in list(c("x", "group"), c("x", "group", "tile"))) {
      p <- dist_test_plot(input, variables, type = "bar")
      reference <- dist_test_plot(data, variables, type = "bar")
      expect_equal(as.data.frame(p$data), as.data.frame(reference$data))
      expect_equal(ggplot2::ggplot_build(p)$data,
                   ggplot2::ggplot_build(reference)$data)
    }
    expect_identical(input, original)
  }
})

test_that("bar facets accept literal non-syntactic column names", {
  data <- data.frame(x = c("A", "A", "B", "B"),
                     group = c("F", "M", "F", "M"),
                     panel = c("P1", "P1", "P2", "P2"))
  reference <- ggplot2::ggplot_build(
    dist_test_plot(data, c("x", "group"), type = "bar", facet = "panel")
  )$data
  for (name in c("panel group", "panel+group", "panel`group")) {
    renamed <- data
    names(renamed)[3L] <- name
    p <- dist_test_plot(renamed, c("x", "group"), type = "bar", facet = name)
    expect_equal(ggplot2::ggplot_build(p)$data, reference)
    expect_identical(as.character(p$data[[name]]), data$panel)
  }
})

test_that("heatmaps reject cells containing more than one fill category", {
  conflicting <- data.frame(x = "A", y = "B", group = c("F", rep("M", 9)))
  for (label in c("count_percent", "none")) {
    expect_error(plt_dist(conflicting, c("x", "y", "group"),
                          label_args = list(style = label)),
                 "more than one.*category")
  }
  valid <- data.frame(x = c("A", "A", "B"), y = "C", group = c("F", "F", "M"))
  p <- dist_test_plot(valid, c("x", "y", "group"))
  expect_equal(p$data$n, c(2L, 1L))
  tiles <- ggplot2::ggplot_build(p)$data[[1L]]
  expect_equal(nrow(unique(tiles[c("x", "y")])), nrow(tiles))
})

test_that("heatmaps preserve nearby numeric cells and reject distinct fill conflicts", {
  values <- c(1, 1 + 1e-15)
  for (axis in c("x", "y")) {
    data <- data.frame(x = "A", y = "B", group = c("F", "M", "M"))
    data[[axis]] <- values[c(1, 2, 2)]
    p <- dist_test_plot(data, c("x", "y", "group"))
    expect_identical(as.double(levels(p$data[[axis]])), values)
    expect_equal(p$data$n, c(1L, 2L))
    built <- ggplot2::ggplot_build(p)
    tiles <- built$data[[1L]]
    expect_equal(nrow(tiles), 2L)
    expect_equal(nrow(unique(tiles[c("x", "y")])), 2L)
  }

  conflicting <- data.frame(x = "A", y = "B", group = values)
  for (style in c("count_percent", "none")) {
    expect_error(plt_dist(conflicting, c("x", "y", "group"),
                          label_args = list(style = style)),
                 "more than one.*category")
  }
})

test_that("distribution palettes keep category names and unused-level positions", {
  data <- data.frame(x = c("A", "B"), y = "C", group = c("F", "M"))
  for (mode in c("bar", "alluvial", "heatmap")) {
    if (mode == "alluvial" && !requireNamespace("ggalluvial", quietly = TRUE)) next
    variables <- if (mode == "heatmap") c("x", "y", "group") else c("x", "group")
    type <- if (mode == "alluvial") "alluvial" else "bar"
    p <- dist_test_plot(data, variables, type = type, color = c(M = "red", F = "blue"))
    built <- ggplot2::ggplot_build(p)
    mapped <- built$plot$scales$get_scales("fill")$map(c("F", "M"))
    expect_equal(unname(grDevices::col2rgb(mapped)),
                 unname(grDevices::col2rgb(c("blue", "red"))))
    expect_error(plt_dist(data, variables, type = type, color = c(F = "blue")),
                 "every observed fill category")
  }
  data$group <- factor(data$group, levels = c("Unused", "F", "M"))
  p <- dist_test_plot(data, c("x", "group"), type = "bar",
                     color = c("red", "blue", "green"))
  mapped <- ggplot2::ggplot_build(p)$plot$scales$get_scales("fill")$map(c("F", "M"))
  expect_equal(unname(grDevices::col2rgb(mapped)),
               unname(grDevices::col2rgb(c("blue", "green"))))
})

test_that("unlabelled heatmaps retain a visible category legend", {
  data <- data.frame(x = c("A", "B"), y = "C", group = c("F", "M"))
  for (theme in list(theme_heat(14), ggplot2::theme_bw() +
                     ggplot2::theme(legend.position = "bottom"))) {
    p <- dist_test_plot(data, c("x", "y", "group"), label_args = list(style = "none"),
                        theme_use = theme)
    expected <- if (identical(theme$legend.position, "none")) "right" else "bottom"
    expect_identical(p$theme$legend.position, expected)
    grob <- ggplot2::ggplotGrob(p)
    guides <- grob$grobs[grepl("^guide-box", grob$layout$name)]
    expect_true(any(vapply(guides, inherits, logical(1), what = "gtable")))
  }
  labelled <- dist_test_plot(data, c("x", "y", "group"))
  expect_identical(labelled$theme$legend.position, "none")
})

test_that("distribution selectors and transparency are validated consistently", {
  data <- data.frame(x = c("A", "B"), group = c("F", "M"), panel = c("P1", "P2"))
  for (type in c("bar", "alluvial")) {
    for (variables in list(c("x", "x"), c("x", NA_character_),
                           list("x", "group"), matrix(c("x", "group"), nrow = 1))) {
      expect_error(plt_dist(data, variables, type = type), "dis_vars")
    }
    for (facet in list(c("x", "panel"), NA_character_, 1, "", "absent", "x")) {
      expect_error(plt_dist(data, c("x", "group"), type = type, facet = facet),
                   "facet")
    }
    for (alpha in list(-0.1, 1.1, NA_real_, Inf, numeric(), c(0.2, 0.3), TRUE)) {
      expect_error(plt_dist(data, c("x", "group"), type = type, alpha = alpha),
                   "alpha")
    }
  }
  reference <- dist_test_plot(data, c("x", "panel", "group"))
  ignored <- dist_test_plot(data, c("x", "panel", "group"), type = "ignored")
  expect_equal(ggplot2::ggplot_build(ignored)$data,
               ggplot2::ggplot_build(reference)$data)
})

test_that("all distribution modes use complete required rows and report removals", {
  data <- data.frame(x = c("A", "A", "A", "B"),
                     group = c("F", "M", NA, "M"),
                     panel = c("P1", "P1", "P1", NA), unrelated = NA_real_)
  for (type in c("bar", "alluvial")) {
    if (type == "alluvial" && !requireNamespace("ggalluvial", quietly = TRUE)) next
    expect_message(output <- utils::capture.output(
      p <- plt_dist(data, c("x", "group"), type = type, facet = "panel")
    ), "Removed 2 rows")
    if (type == "bar") {
      expect_equal(p$data$n, c(1L, 1L))
      expect_equal(p$data$prop, c(0.5, 0.5))
    } else {
      expect_equal(sum(p$data$count), 2)
      expect_equal(p$data$percent[!p$data$.is_gap], c(0.5, 0.5))
    }
    expect_error(plt_dist(data[FALSE, ], c("x", "group"), type = type),
                 "No complete rows")
    expect_error(plt_dist(data.frame(x = NA_character_, group = "F"),
                          c("x", "group"), type = type), "No complete rows")
  }
  heat <- data.frame(x = LETTERS[1:4], y = c("Y", "Y", NA, "Y"),
                     group = c("F", "M", "F", NA), unrelated = NA_real_)
  expect_message(output <- utils::capture.output(
    p <- plt_dist(heat, c("x", "y", "group"), facet = "ignored")
  ), "Removed 2 rows")
  expect_equal(nrow(p$data), 2L)
  expect_identical(as.character(p$data$x), c("A", "B"))
})

test_that("numeric distribution categories and facets use numeric order", {
  skip_if_not_installed("ggalluvial")
  expected <- c("1", "2", "10")
  colors <- c("10" = "red", "1" = "blue", "2" = "green")
  for (values in list(c(10L, 2L, 1L), c(10, 2, 1))) {
    data <- expand.grid(x = values, group = values, panel = values)
    data$unrelated <- seq_len(nrow(data))
    original <- data
    for (type in c("bar", "alluvial")) {
      p <- dist_test_plot(data, c("x", "group"), type = type,
                          facet = "panel", color = colors)
      built <- ggplot2::ggplot_build(p)
      expect_identical(built$layout$panel_params[[1]]$x$get_labels(), expected)
      fill <- built$plot$scales$get_scales("fill")
      expect_equal(as.character(fill$get_breaks()), expected)
      expect_equal(unname(grDevices::col2rgb(fill$map(expected))),
                   unname(grDevices::col2rgb(colors[expected])))
      facet_column <- if (type == "bar") "panel" else ".facet"
      expect_identical(as.character(built$layout$layout[[facet_column]]), expected)
      expect_identical(data, original)
    }
    heat <- expand.grid(x = values, y = values)
    heat$group <- rep(values, 3)
    built <- ggplot2::ggplot_build(
      dist_test_plot(heat, c("x", "y", "group"), color = colors)
    )
    expect_identical(built$layout$panel_params[[1]]$x$get_labels(), expected)
    expect_identical(built$layout$panel_params[[1]]$y$get_labels(), rev(expected))
    expect_equal(as.character(built$plot$scales$get_scales("fill")$get_breaks()),
                 expected)
  }
})

test_that("numeric distribution categories remain distinct beyond display precision", {
  for (values in list(c(1, 1 + 1e-15), 1e15 + c(0, 1),
                      -rev(1e15 + c(0, 1)))) {
    data <- data.frame(x = "A", group = values[c(2, 1, 2, 2)])
    original <- data
    p <- dist_test_plot(data, c("x", "group"), type = "bar")
    expect_identical(as.double(levels(p$data$group)), values)
    expect_equal(p$data$n, c(1L, 3L))
    expect_equal(p$data$prop, c(0.25, 0.75))
    built <- ggplot2::ggplot_build(p)
    expect_equal(built$data[[1L]]$ymax - built$data[[1L]]$ymin,
                 c(0.25, 0.75))
    expect_identical(as.double(built$plot$scales$get_scales("fill")$get_breaks()),
                     values)
    expect_identical(data, original)

    axes <- dist_test_plot(data, c("group", "x"), type = "bar")
    built_axes <- ggplot2::ggplot_build(axes)
    expect_identical(as.double(built_axes$layout$panel_scales_x[[1]]$get_labels()),
                     values)
    expect_equal(as.double(built_axes$data[[1L]]$x), c(1, 2))
  }
})

test_that("nearby numeric categories keep facet and palette identities in every mode", {
  values <- c(1, 1 + 1e-15)
  labels <- c("1", "1.0000000000000011")
  colors <- stats::setNames(c("red", "blue"), rev(labels))
  for (mode in c("bar", "alluvial", "heatmap")) {
    if (mode == "alluvial" && !requireNamespace("ggalluvial", quietly = TRUE)) next
    data <- if (mode == "heatmap") {
      heat <- expand.grid(x = rev(values), y = rev(values))
      heat$group <- rep(rev(values), 2)
      heat
    } else {
      expand.grid(x = rev(values), group = rev(values), panel = rev(values))
    }
    original <- data
    p <- if (mode == "heatmap") {
      dist_test_plot(data, c("x", "y", "group"), color = colors)
    } else {
      dist_test_plot(data, c("x", "group"), type = mode, facet = "panel",
                     color = colors)
    }
    built <- ggplot2::ggplot_build(p)
    expect_identical(built$layout$panel_scales_x[[1]]$get_labels(), labels)
    fill <- built$plot$scales$get_scales("fill")
    expect_identical(as.character(fill$get_breaks()), labels)
    expect_equal(unname(grDevices::col2rgb(fill$map(labels))),
                 unname(grDevices::col2rgb(colors[labels])))
    if (mode == "heatmap") {
      expect_identical(built$layout$panel_scales_y[[1]]$get_labels(), rev(labels))
      expect_equal(nrow(built$data[[1L]]), 4L)
    } else {
      facet_column <- if (mode == "bar") "panel" else ".facet"
      expect_identical(as.character(built$layout$layout[[facet_column]]), labels)
      counts <- p$data[[if (mode == "bar") "n" else "count"]]
      expect_equal(sum(counts), nrow(data))
    }
    expect_identical(data, original)
  }
})

test_that("numeric category precision preserves missingness under display options", {
  withr::local_options(list(digits = 3, scipen = 999, OutDec = ","))
  values <- c(-Inf, -rev(1e15 + c(0, 1)), 0, 1, 1 + 1e-15, Inf)
  data <- data.frame(x = "A", group = c(rev(values), NA, NaN, 1))
  original <- data
  for (type in c("bar", "alluvial")) {
    if (type == "alluvial" && !requireNamespace("ggalluvial", quietly = TRUE)) next
    expect_message(p <- dist_test_plot(data, c("x", "group"), type = type),
                   "Removed 2 rows")
    counts <- p$data[[if (type == "bar") "n" else "count"]]
    groups <- p$data[[if (type == "bar") "group" else ".group"]]
    expect_identical(as.double(as.character(groups[counts > 0])), values)
    expect_equal(sum(counts), length(values) + 1L)
    expect_equal(counts[as.character(groups) == "1"], 2)
    expect_identical(data, original)
  }
})

test_that("distribution normalization preserves factors and character order", {
  skip_if_not_installed("ggalluvial")
  values <- c("10", "2", "1")
  for (factor_input in c(FALSE, TRUE)) {
    data <- expand.grid(x = values, group = values, panel = values,
                        stringsAsFactors = FALSE)
    if (factor_input) {
      data[] <- lapply(data, ordered, levels = c("2", "10", "1", "unused"))
    }
    original <- data
    for (type in c("bar", "alluvial")) {
      p <- dist_test_plot(data, c("x", "group"), type = type, facet = "panel")
      built <- ggplot2::ggplot_build(p)
      expected <- if (factor_input) c("2", "10", "1") else
        if (type == "bar") sort(values) else values
      expect_identical(built$layout$panel_params[[1]]$x$get_labels(), expected)
      expect_equal(as.character(built$plot$scales$get_scales("fill")$get_breaks()),
                   expected)
      expect_identical(data, original)
    }
  }
})

test_that("numeric distribution normalization keeps missing-value rules", {
  skip_if_not_installed("ggalluvial")
  data <- data.frame(x = c(10, 2, 1, NA, 2, 1),
                     group = c(2, 1, 2, 1, NaN, 2),
                     panel = c(10, 2, 1, 1, 2, NA), unrelated = NA_real_)
  for (type in c("bar", "alluvial")) {
    expect_message(output <- utils::capture.output(
      p <- plt_dist(data, c("x", "group"), type = type, facet = "panel")
    ), "Removed 3 rows")
    count <- if (type == "bar") p$data$n else p$data$count[!p$data$.is_gap]
    expect_equal(sum(count), 3)
    columns <- if (type == "bar") c("x", "group", "panel") else
      c(".cat_var", ".group", ".facet")
    expect_false(anyNA(p$data[columns]))
  }
})

test_that("distribution class-aware missingness agrees across modes", {
  skip_if_not_installed("haven")
  skip_if_not_installed("ggalluvial")
  data <- data.frame(x = rep("A", 4), cell = letters[1:4])
  data$group <- haven::labelled_spss(c(1, 99, 2, NA),
                                    labels = c(No = 1, Yes = 2, Missing = 99),
                                    na_values = 99)
  original <- data
  for (type in c("bar", "alluvial")) {
    expect_message(p <- dist_test_plot(data, c("x", "group"), type = type),
                   "Removed 2 rows")
    counts <- p$data[[if (type == "bar") "n" else "count"]]
    groups <- p$data[[if (type == "bar") "group" else ".group"]]
    proportions <- p$data[[if (type == "bar") "prop" else "percent"]]
    expect_equal(sum(counts), 2)
    expect_setequal(as.character(groups[counts > 0]), c("No", "Yes"))
    expect_equal(proportions[counts > 0], c(0.5, 0.5))
  }
  heat <- dist_test_plot(data, c("x", "cell", "group"))
  expect_equal(sum(heat$data$n), 2)
  expect_setequal(as.character(heat$data$group), c("No", "Yes"))
  expect_identical(data, original)
})

test_that("distribution missingness accepts POSIXlt columns", {
  skip_if_not_installed("ggalluvial")
  data <- data.frame(group = c("F", "M", "F"), cell = "A")
  data$x <- as.POSIXlt(as.POSIXct(c("2020-01-01", "2020-01-02", NA), tz = "UTC"))
  original <- data
  for (type in c("bar", "alluvial")) {
    p <- dist_test_plot(data, c("x", "group"), type = type)
    expect_equal(sum(p$data[[if (type == "bar") "n" else "count"]]), 2)
    axis <- ggplot2::ggplot_build(p)$layout$panel_scales_x[[1]]
    expect_identical(axis$get_labels(), c("2020-01-01", "2020-01-02"))
  }
  heat <- dist_test_plot(data, c("x", "cell", "group"))
  expect_equal(sum(heat$data$n), 2)
  expect_identical(data, original)
})

test_that("fmt_text formats every mode before the plot is saved", {
  plot_labels <- function(p) {
    if (exists("get_labs", envir = asNamespace("ggplot2"))) {
      ggplot2::get_labs(p)
    } else {
      p$labels
    }
  }
  data <- data.frame(x = c("A", "A", "B", "B"), group = c("F", "M", "F", "M"))
  bar <- dist_test_plot(data, c("x", "group"), type = "bar")
  expect_identical(plot_labels(bar)[c("x", "y")], list(x = "x", y = "Proportion"))
  bar <- dist_test_plot(data, c("x", "group"), type = "bar",
                        fmt_text = list(xlab = "Tumor size (mm)",
                                        ylab = "Percentage",
                                        axis_title_face = "bold"))
  expect_identical(plot_labels(bar)[c("x", "y")],
                   list(x = "Tumor size (mm)", y = "Percentage"))
  expect_identical(bar$theme$axis.title$face, "bold")
  heat <- dist_test_plot(data.frame(x = c("A", "B"), y = c("C", "C"),
                                    fill = c("F", "M")),
                         c("x", "y", "fill"), fmt_text = list(xlab = "Size"))
  expect_identical(plot_labels(heat)$x, "Size")
  expect_identical(plot_labels(dist_test_plot(data, c("x", "group"),
                                              type = "bar",
                                              fmt_text = NULL))$x, "x")
  for (bad in list("Size", list("Size"), list(xlab = "a", xlab = "b"),
                   list(plot = 1))) {
    expect_error(dist_test_plot(data, c("x", "group"), type = "bar",
                                fmt_text = bad), "fmt_text")
  }

  skip_if_not_installed("RegR")
  file <- tempfile(fileext = ".pdf")
  on.exit(unlink(file), add = TRUE)
  plain <- dist_test_plot(data, c("x", "group"), type = "bar")
  saved <- dist_test_plot(data, c("x", "group"), type = "bar",
                          fmt_text = list(title = "Distribution"),
                          save = list(filename = file))
  expect_true(file.exists(file))
  expect_identical(plot_labels(saved)$title, "Distribution")
  expect_gt(attr(saved, "plot_size")[[2]], attr(plain, "plot_size")[[2]])

  skip_if_not_installed("ggalluvial")
  alluvial <- dist_test_plot(data, c("x", "group"),
                             fmt_text = list(title = "Flow"))
  expect_identical(plot_labels(alluvial)$title, "Flow")
  expect_gt(attr(alluvial, "plot_size")[[2]],
            attr(dist_test_plot(data, c("x", "group")), "plot_size")[[2]])
})

test_that("distribution labels use registered default text settings", {
  previous_theme <- ggplot2::theme_get()
  previous_text <- ggplot2::calc_element(
    "text", ggplot2::theme(text = ggplot2::element_text())
  )
  withr::defer({
    ggplot2::register_theme_elements(text = previous_text, element_tree = list())
    ggplot2::theme_set(previous_theme)
  })
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  ggplot2::register_theme_elements(
    text = ggplot2::theme_bw(base_size = 23)$text, element_tree = list()
  )
  ggplot2::theme_set(ggplot2::theme())
  data <- data.frame(x = c("A", "A", "B", "B"), y = c("C", "D", "C", "D"),
                     group = c("F", "M", "F", "M"))
  for (vars in list(c("x", "group"), c("x", "y", "group"))) {
    p <- dist_test_plot(data, vars, type = "bar", theme_use = ggplot2::theme(),
                        label_args = list(style = "count", box = FALSE))
    expected <- if (length(vars) == 2L) 19 else 21
    expect_equal(unique(ggplot2::layer_data(p, 2L)$size) * ggplot2::.pt, expected)
  }
})

test_that("typed distribution categories keep exact identities", {
  values <- list(as.Date(c(0, 0.25), origin = "1970-01-01"),
    as.difftime(c(1, 1 + .Machine$double.eps), units = "secs"),
    as.POSIXct(c(1636263000, 1636266600), origin = "1970-01-01", tz = "America/New_York"),
    complex(real = 1, imaginary = c(1, 1 + .Machine$double.eps)),
    I(c(1, 1 + .Machine$double.eps)))
  for (value in values) {
    d <- data.frame(x = value, cell = "Y", g = c("A", "B"))
    original <- d
    bar <- dist_test_plot(d, c("x", "g"), type = "bar")
    expect_length(unique(bar$data$x), 2L)
    expect_equal(bar$data$prop, c(1, 1))
    heat <- dist_test_plot(d, c("x", "cell", "g"))
    expect_length(unique(heat$data$x), 2L)
    expect_equal(sum(heat$data$n), 2)
    expect_identical(d, original)
  }
})

test_that("stacked distribution label styles skip unused formatters", {
  d <- data.frame(a = rep("A", 6L), b = c(rep("common", 5L), "rare"))
  labels <- list(style = "count", min_pct = .25)
  reference <- plt_dist(d, c("a", "b"), type = "bar", label_args = labels, save = NULL)$data
  format <- scales::comma
  local_mocked_bindings(comma = function(x, ...) {
    if (length(x) > 1L) stop("formatted hidden counts")
    format(x, ...)
  }, percent = function(...) stop("formatted unused percentages"), .package = "scales")
  result <- plt_dist(d, c("a", "b"), type = "bar", label_args = labels, save = NULL)$data
  expect_identical(result, reference)
  expect_identical(result$.lab, c("5", NA_character_))
})

test_that("distribution palettes find observed ordinary factor levels by their codes", {
  d <- data.frame(x = rep(c("X", "Y"), each = 100L), fill = ordered(
    rep(c("last", "", "first", "last"), 50L), levels = c("last", "unused", "", "first")))
  palette <- c(last = "red", "blue", first = "green")
  names(palette)[2L] <- ""
  fn <- plt_dist
  env <- new.env(parent = environment(fn))
  env$as.character <- function(x, ...) {
    if (identical(x, d$fill)) stop("decoded all distribution fill values")
    base::as.character(x, ...)
  }
  environment(fn) <- env
  output <- function(f) suppressMessages(f(d, c("x", "fill"), type = "bar", color = palette))
  actual <- output(fn)
  expected <- output(plt_dist)
  expect_identical(actual$data, expected$data)
  expect_equal(ggplot2::ggplot_build(actual)$data, ggplot2::ggplot_build(expected)$data)
})

test_that("distribution data tables project selected inputs before subsetting rows", {
  skip_if_not_installed("data.table")
  d <- data.table::data.table(x = rep(c("a", "b"), each = 3L),
    y = rep(letters[1:3], 2L), fill = rep(c("A", "B"), 3L), site = "one",
    n = 1:6, prop = 2:7, .lab = 3:8, payload = rep(list(raw(2000L)), 6L))
  d[["fill"]][2L] <- NA_character_
  before <- data.table::copy(d)
  native_ungroup <- dplyr::ungroup
  inputs <- list(list(dis_vars = c("x", "fill"), type = "bar", facet = "site"),
    list(dis_vars = c("x", "y", "fill")))
  draw <- function(args) suppressMessages(do.call(plt_dist, c(list(data = d), args)))
  expected <- lapply(inputs, draw)
  testthat::local_mocked_bindings(ungroup = function(x, ...) {
    if (inherits(x, "data.table") && "payload" %in% names(x)) {
      stop("copied unused distribution columns")
    }
    native_ungroup(x, ...)
  }, .package = "dplyr")
  out <- lapply(inputs, draw)
  expect_identical(lapply(out, function(p) p$data), lapply(expected, function(p) p$data))
  expect_true("n.1" %in% names(out[[1L]]$data))
  expect_s3_class(out[[2L]]$data, "data.table")
  expect_identical(d, before)
})

test_that("distribution layout sizes reuse grouped plot columns", {
  d <- data.frame(x = rep(letters[1:6], 60L), fill = rep(c("one", "two"), each = 180L),
    site = rep(c("s1", "s2", "s3", "s4"), 90L))
  d$x <- factor(d$x, levels = c("unused", rev(letters[1:6])))
  d$site <- factor(d$site, levels = c("unused", "s4", "s2", "s1", "s3"))
  expected <- dist_test_plot(d, c("x", "fill"), type = "bar", facet = "site")
  fn <- plt_dist
  env <- new.env(parent = environment(fn))
  env$unique <- function(x, ...) {
    if (is.factor(x) && length(x) == nrow(d)) stop("rescanned distribution inputs for layout dimensions")
    base::unique(x, ...)
  }
  environment(fn) <- env
  actual <- suppressMessages(fn(d, c("x", "fill"), type = "bar", facet = "site"))
  expect_identical(actual$data, expected$data)
  expect_identical(attr(actual, "plot_size"), attr(expected, "plot_size"))
  expect_identical(actual$facet$params$nrow, 2)
})

test_that("alluvial distributions check ordinary missingness without decoding rows", {
  skip_if_not_installed("ggalluvial")
  d <- data.frame(a = factor(rep(c("a", "b"), 60L)), b = ordered(rep(c("x", "y", NA), 40L)))
  draw <- function(fn) suppressMessages(fn(d, c("a", "b"), type = "alluvial"))
  expected <- draw(plt_dist)
  fn <- plt_dist
  env <- new.env(parent = environment(fn))
  env$as.character <- function(x, ...) {
    if (is.factor(x) && length(x) == nrow(d)) stop("decoded complete alluvial factor rows for missingness")
    base::as.character(x, ...)
  }
  environment(fn) <- env
  expect_identical(draw(fn)$data, expected$data)
})

test_that("numeric distribution factors reuse matching codes with full precision", {
  near <- 1 + .Machine$double.eps
  d <- data.frame(x = rep(c(near, 1, 2), 80L), fill = rep(c("a", "b"), each = 120L))
  expected <- dist_test_plot(d, c("x", "fill"), type = "bar")
  fn <- plt_dist
  env <- new.env(parent = environment(fn))
  env$factor <- function(x, ...) {
    if (is.integer(x) && length(x) == nrow(d)) stop("re-encoded matched numeric distribution codes")
    base::factor(x, ...)
  }
  environment(fn) <- env
  actual <- suppressMessages(fn(d, c("x", "fill"), type = "bar"))
  expect_identical(actual$data, expected$data)
  expect_identical(levels(actual$data$x), sprintf("%.17g", c(1, near, 2)))
})

test_that("distribution scalar controls diagnose shaped and oversized settings", {
  d <- data.frame(a = c("x", "y"), b = c("u", "v"), site = c("P", "Q"))
  draw <- function(...) plt_dist(d, c("a", "b"), type = "bar",
     theme_use = function(...) stop("theme evaluated"), ...)
  expect_error(draw(alpha = matrix(.5)), "alpha")
  expect_error(draw(facet = matrix("site")), "facet")
  expect_error(draw(label_args = list(style = matrix("count"))), "style")
  expect_error(draw(label_args = list(size = matrix(2))), "size")
  expect_error(draw(facet_args = list(ncol = 2^31)), "facet_args")
  expect_error(draw(legend_args = list(ncol = 2^31)), "legend_args")
  expect_s3_class(dist_test_plot(d, c("a", "b"), type = "bar",
    alpha = .5, facet = "site", facet_args = list(ncol = 2)), "ggplot")
})

test_that("distribution aesthetics support literal data pronoun columns", {
  d <- data.frame(x = c("A", "B", "A", "B"), y = c("I", "I", "II", "II"),
                  fill = c("red", "blue", "red", "blue"))
  for (vars in list(c("x", "fill"), names(d))) {
    draw <- function(d, vars) ggplot2::ggplot_build(dist_test_plot(d, vars, type = "bar"))
    expected <- draw(d, vars)$data
    for (field in vars) {
      input <- d
      names(input)[names(input) == field] <- ".data"
      out <- draw(input, replace(vars, vars == field, ".data"))
      expect_identical(out$data, expected)
      expect_true(".data" %in% names(out$plot$data))
    }
  }
})

test_that("distribution labelled data retain adjacent doubles", {
  skip_if_not_installed("haven")
  skip_if_not_installed("ggalluvial")
  values <- c(1, 1 + .Machine$double.eps)
  d <- data.frame(x = rep("A", 4), cell = letters[1:4])
  d$g <- haven::labelled(c(values, 2, 2), labels = c(Two = 2, Unused = 3), label = "Study group")
  bar <- dist_test_plot(d, c("x", "g"), type = "bar")
  alluvial <- dist_test_plot(d, c("x", "g"), type = "alluvial")
  heat <- dist_test_plot(d, c("x", "cell", "g"))
  expected <- c(sprintf("%.17g", values), "Two")
  expect_setequal(as.character(bar$data$g[bar$data$n > 0]), expected)
  expect_setequal(as.character(alluvial$data$.group[alluvial$data$count > 0]), expected)
  expect_setequal(as.character(heat$data$g[heat$data$n > 0]), expected)
  expect_equal(sort(bar$data$n[bar$data$n > 0]), c(1L, 1L, 2L))
  d$g <- haven::labelled(c(values, 2, 2), labels = c(First = 1, Two = 2))
  expect_setequal(as.character(dist_test_plot(d, c("x", "g"), type = "bar")$data$g),
    c("First", sprintf("%.17g", values[2L]), "Two"))
  d$g <- haven::labelled(c(1, 2, 1, 2), labels = stats::setNames(c(1, 2), rep("same", 2L)))
  expect_identical(unique(as.character(dist_test_plot(d, c("x", "g"), type = "bar")$data$g)), "same")
})

test_that("complete distribution data do not allocate row masks", {
  d <- data.frame(x = rep(1:3, each = 200L), g = rep(c("low", "high"), 300L))
  expected <- plt_dist(d, c("x", "g"), type = "bar")$data
  fn <- plt_dist
  env <- new.env(parent = environment(fn))
  env$is.na <- function(x) {
    if (identical(x, d$x) || identical(x, d$g)) stop("allocated a complete-case distribution mask")
    base::is.na(x)
  }
  environment(fn) <- env
  expect_identical(fn(d, c("x", "g"), type = "bar")$data, expected)
})

test_that("distribution palettes check only observed sparse fill levels", {
  d <- data.frame(a = factor(rep(c("A", "B"), 4)),
    b = factor(rep(c("C", "D"), each = 4), levels = c("C", "D", paste0("unused", 1:5000))))
  fn <- plt_dist
  environment(fn) <- list2env(list(tabulate = function(bin, nbins, ...) {
    if (nbins > nrow(d)) stop("unused distribution tally")
    base::tabulate(bin, nbins, ...)
  }), parent = environment(fn))
  expected <- plt_dist(d, c("a", "b"), type = "bar", color = c(C = "red", D = "blue"))
  result <- fn(d, c("a", "b"), type = "bar", color = c(C = "red", D = "blue"))
  expect_identical(result$data, expected$data)
})

test_that("distribution time labels format representatives before collision checks", {
  d <- data.frame(a = lubridate::period(month = rep(c(1, 2), 20)),
    b = rep(c("C", "D"), 20))
  expected <- plt_dist(d, c("a", "b"), type = "bar")
  fn <- plt_dist
  environment(fn) <- list2env(list(as.character = function(x, ...) {
    if (inherits(x, "Period") && length(x) > 2L) stop("repeated distribution label expansion")
    base::as.character(x, ...)
  }), parent = environment(fn))
  result <- fn(d, c("a", "b"), type = "bar")
  expect_identical(result$data, expected$data)
})

test_that("distribution explicit facet layouts skip counting facet values", {
  d <- data.frame(x = rep(c("a", "b"), 8L), y = rep(c("m", "m", "n", "n"), 4L),
    facet = rep(LETTERS[1:4], each = 4L))
  args <- list(data = d, dis_vars = c("x", "y"), type = "bar",
    facet = "facet", facet_args = list(ncol = 2L))
  expected <- suppressMessages(do.call(plt_dist, args))
  fn <- plt_dist
  env <- new.env(parent = environment(fn))
  env$unique <- function(x, ...) {
    if (identical(substitute(x), quote(plotdata[[facet]]))) stop("counted facet values for an explicit grid")
    base::unique(x, ...)
  }
  environment(fn) <- env
  actual <- suppressMessages(do.call(fn, args))
  expect_identical(actual$data, expected$data)
  expect_identical(actual$facet$params$ncol, expected$facet$params$ncol)
})

test_that("stacked distributions pool facet totals without a grouped mutate", {
  d <- data.frame(x = rep(c("b", "a"), 12L),
    y = rep(rep(c("m", "n"), each = 3L), 4L), facet = rep(c("one", "two"), each = 12L))
  args <- list(data = d[-c(1L, 3L, 14L), ], dis_vars = c("x", "y"), type = "bar", facet = "facet")
  expected <- suppressMessages(do.call(plt_dist, args))
  mutate <- dplyr::mutate
  local_mocked_bindings(mutate = function(.data, ...) {
    if (inherits(.data, "grouped_df") && all(c("x", "y", "facet", "n") %in% names(.data))) {
      stop("mutated grouped stacked distribution rows")
    }
    mutate(.data, ...)
  }, .package = "dplyr")
  actual <- suppressMessages(do.call(plt_dist, args))
  expect_identical(actual$data, expected$data)
})

test_that("alluvial distribution omission checks explicit missing factor codes", {
  skip_if_not_installed("ggalluvial")
  x <- structure(c(1L, 2L, NA_integer_, 3L, 1L), levels = c("a", NA_character_, "b"), class = "factor")
  d <- data.frame(x = x, y = c("m", "n", "n", "m", "n"))
  args <- list(data = d, dis_vars = names(d), type = "alluvial")
  expected <- suppressMessages(do.call(plt_dist, args))
  fn <- plt_dist
  env <- new.env(parent = environment(fn))
  env$as.character <- function(x, ...) {
    if (identical(x, d$x)) stop("expanded alluvial missing factor labels")
    base::as.character(x, ...)
  }
  environment(fn) <- env
  expect_identical(suppressMessages(do.call(fn, args))$data, expected$data)
})

test_that("stacked distribution labels use complete visible count vectors", {
  d <- expand.grid(x = letters[1:10], fill = LETTERS[1:6], stringsAsFactors = FALSE)
  fn <- plt_dist
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, i, ...) {
    if (identical(substitute(i), quote(visible)) && length(i) == length(x))
      stop("copied an entirely visible stacked label vector")
    base::"["(x, i, ...)
  }
  environment(fn) <- env
  draw <- function(f) suppressMessages(f(d, c("x", "fill"), type = "bar",
    label_args = list(style = "count_percent"), save = NULL))$data
  expect_identical(draw(fn), draw(plt_dist))
})

test_that("distribution numeric groups reuse the shared exact factor conversion", {
  d <- data.frame(x = rep(c(1, 1 + .Machine$double.eps, 2), 6L), fill = rep(c("I", "II"), 9L))
  fn <- plt_dist
  env <- new.env(parent = environment(fn))
  calls <- 0L
  env$.as_factor <- function(x) {
    calls <<- calls + 1L
    .as_factor(x)
  }
  environment(fn) <- env
  draw <- function(f) suppressMessages(f(d, c("x", "fill"), type = "bar", save = NULL))
  expect_identical(draw(fn)$data, draw(plt_dist)$data)
  expect_true(calls > 0L, info = "did not reuse exact distribution factor conversion")
})

test_that("distribution heatmaps check collisions with typed cell identities", {
  d <- data.frame(x = c("a", "a", "b"), y = c("c", "d", "c"), value = c("I", "II", "II"))
  fn <- plt_dist
  env <- new.env(parent = environment(fn))
  env$anyDuplicated <- function(x, ...) {
    if (is.data.frame(x) && ncol(x) == 2L)
      stop("grouped heatmap cells through the slower data-frame comparison")
    base::anyDuplicated(x, ...)
  }
  environment(fn) <- env
  draw <- function(f, data) suppressMessages(f(data, names(d), save = NULL))
  expect_identical(draw(fn, d)$data, draw(plt_dist, d)$data)
  expect_error(draw(fn, rbind(d, transform(d[1L, ], value = "extra"))),
    "more than one fill category")
})

test_that("labelled integer distribution categories need no decimal collision table", {
  skip_if_not_installed("haven")
  d <- data.frame(grp = c("a", "b", "a", "b"),
    status = haven::labelled(c(1L, 2L, 2L, 3L), c(yes = 1L, no = 2L)))
  fn <- plt_dist
  environment(fn) <- list2env(list(as.character = function(x, ...) {
    if (identical(deparse(substitute(x)), "c(labels, unlabelled)"))
      stop("built decimal collision keys for labelled integer categories")
    base::as.character(x, ...)
  }), parent = environment(fn))
  draw <- function(f) suppressMessages(f(d, c("grp", "status"), type = "bar")[["data"]])
  expect_identical(draw(fn), draw(plt_dist))
})

test_that("fully visible distribution bars directly receive their formatted text", {
  d <- data.frame(x = c("a", "a", "a", "b", "b", "b"), fill = c("X", "X", "Y", "X", "Y", "Y"))
  fn <- plt_dist
  environment(fn) <- list2env(list(rep = function(x, ...) {
    if (identical(x, NA_character_) && identical(as.list(substitute(list(...)))[-1L],
                                                  list(quote(nrow(plotdata)))))
      stop("allocated missing labels for fully visible distribution segments")
    base::rep(x, ...)
  }), parent = environment(fn))
  draw <- function(f, threshold) suppressMessages(f(d, c("x", "fill"), type = "bar",
    label_args = list(style = "count_percent", min_pct = threshold))[["data"]])
  expect_identical(draw(fn, 0), draw(plt_dist, 0))
  expect_identical(sum(is.na(draw(plt_dist, .5)[[".lab"]])), 2L)
})

test_that("named distribution palettes reuse filtered character categories", {
  d <- data.frame(x = c("a", "b", "a", "b", "a"), fill = c("", "two", "two", "", NA))
  fn <- plt_dist
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(fill_values)) && is.character(x) && is.logical(i))
      stop("sliced complete distribution fill observations for colour validation")
    if (missing(i)) return(base::"["(x, , ...))
    base::"["(x, i, ...)
  }), parent = environment(fn))
  cols <- setNames(c("red", "blue"), c("", "two"))
  draw <- function(f) suppressMessages(f(d, c("x", "fill"), type = "bar", color = cols)[["data"]])
  expect_identical(draw(fn), draw(plt_dist))
})

test_that("typed distribution category keys retain their first observations", {
  d <- data.frame(group = c("x", "x", "y", "y", "y"),
    time = as.Date(c(16000, 16000.1, 16000, 16001, 16001.2), origin = "1970-01-01"))
  f <- plt_dist
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(distinct)) && identical(substitute(table), quote(key)))
      stop("rematched normalized distribution key strings")
    base::match(x, table, ...)
  }), parent = environment(f))
  draw <- function(fn, data) suppressMessages(fn(data, c("group", "time")))$data
  expect_identical(draw(f, d), draw(plt_dist, d))
  d <- rbind(d, d[1:2, ])
  expect_identical(draw(f, d), draw(plt_dist, d))
})

test_that("single-segment distributions do not pool group totals", {
  d <- data.frame(x = rep(c("a", "b", "c"), each = 4L),
                  z = rep(c("X", "Y", "X"), each = 4L),
                  facet = rep(rep(c("first", "second"), each = 2L), 3L))
  f <- plt_dist
  environment(f) <- list2env(list(rowsum = function(...) stop("pooled group totals for unique stack segments")),
                             parent = environment(f))
  draw <- function(fn) suppressMessages(fn(d, c("x", "z"), type = "bar", facet = "facet"))$data
  expect_identical(draw(f), draw(plt_dist))
  expect_identical(draw(f)$prop, rep(1, 6L))
})

test_that("zero threshold distribution labels reuse all stack rows", {
  d <- data.frame(x = c("a", "a", "b", "b", "a"), z = c("X", "Y", "X", "Y", "Y"))
  f <- plt_dist
  environment(f) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(proportions >= label_args$min_pct)) && all(x))
      stop("collected every visible distribution label index")
    base::which(x, ...)
  }), parent = environment(f))
  draw <- function(fn) suppressMessages(fn(d, c("x", "z"), type = "bar",
                                         label_args = list(min_pct = 0)))$data
  expect_identical(draw(f), draw(plt_dist))
})

test_that("distribution palettes keep complete factor level dictionaries", {
  d <- data.frame(x = rep(c("a", "b"), 22L),
    g = ordered(rep(c("L", "L", "R", "R"), 11L), levels = c("R", "L")))
  color <- c(L = "red", R = "blue")
  fn <- plt_dist
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(i), quote(.factor_tally(fill_values)$codes)))
      stop("sliced a complete distribution fill dictionary")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(fn))
  expect_identical(fn(d, c("x", "g"), color = color)$data,
    plt_dist(d, c("x", "g"), color = color)$data)
})

test_that("unambiguous labelled distribution categories avoid duplicate masks", {
  skip_if_not_installed("haven")
  d <- data.frame(x = rep(c("A", "B"), 6L),
    g = haven::labelled(rep(c(0.1, 1.4, 3.9), 4L), labels = c(Low = 0.1)))
  fn <- plt_dist
  environment(fn) <- list2env(list(duplicated = function(x, ...) {
    if (identical(substitute(x), quote(keys))) stop("computed labelled category collisions with distinct decimals")
    base::duplicated(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(d, c("x", "g"))$data, plt_dist(d, c("x", "g"))$data)
})

test_that("equal stacked shares format one percentage per plot", {
  x <- paste0("x", seq_len(40L))
  d <- data.frame(x = rep(x, each = 2L), g = rep(c("L", "R"), 40L))
  reference <- plt_dist(d, c("x", "g"), type = "bar", label_args = list(style = "percent"))$data
  fmt <- scales::percent
  local_mocked_bindings(percent = function(x, ...) {
    if (length(x) == 80L && all(x == 0.5)) stop("formatted uniform stacked shares separately")
    fmt(x, ...)
  }, .package = "scales")
  expect_identical(plt_dist(d, c("x", "g"), type = "bar", label_args = list(style = "percent"))$data, reference)
})

test_that("uniform distribution counts reuse one console label", {
  d <- data.frame(x = rep(paste0("x", 1:30), each = 2L), g = rep(c("left", "right"), 30L))
  draw <- function() suppressMessages(plt_dist(d, c("x", "g"), type = "bar",
    label_args = list(style = "count")))$data
  expected <- draw()
  formatter <- scales::comma
  local_mocked_bindings(comma = function(x, ...) {
    if (length(x) == 60L && all(x == 1)) stop("formatted every equal stacked count")
    formatter(x, ...)
  }, .package = "scales")
  expect_identical(draw(), expected)
})

test_that("distribution legend fallback accepts named theme positions", {
  d <- data.frame(x = c("A", "B"), y = "C", group = c("F", "M"))
  hidden <- ggplot2::theme_bw() + ggplot2::theme(legend.position = c(position = "none"))
  bar <- dist_test_plot(d, c("x", "group"), type = "bar", theme_use = hidden)
  tiles <- dist_test_plot(d, c("x", "y", "group"), theme_use = hidden,
                         label_args = list(style = "none"))
  expect_identical(bar$theme$legend.position, "right")
  expect_identical(tiles$theme$legend.position, "right")
  explicit <- dist_test_plot(d, c("x", "group"), type = "bar", theme_use = hidden,
                            legend_args = list(position = "none"))
  expect_identical(explicit$theme$legend.position, "none")
})

test_that("unfaceted distribution proportions group from the axis column", {
  d <- data.frame(a = c("one", "one", "one", "two", "two"), b = c("x", "x", "y", "x", "y"))
  g <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x) {
    if (is.data.frame(x) && identical(names(x), "a")) stop("hashed an unfaceted distribution frame")
    g(x)
  }, .package = "vctrs")
  p <- plt_dist(d, c("a", "b"), type = "bar", label_args = list(style = "none"))
  expect_equal(p$data$prop, c(2/3, 1/3, .5, .5))
})

test_that("one stacked distribution group shares one total", {
  d <- data.frame(x = "one", group = c("a", "b", "a", "a", "b"))
  fn <- plt_dist
  environment(fn) <- list2env(list(rowsum = function(...) stop("repeated a single distribution total")),
                             parent = environment(fn))
  out <- fn(d, c("x", "group"), type = "bar", label_args = list(style = "none"))
  expect_identical(out$data$prop, c(.6, .4))
})

test_that("complete named distribution colours skip a missing-name subset", {
  fn <- plt_dist
  environment(fn) <- list2env(list("is.na" = function(x) {
    if (identical(substitute(x), quote(idx)) && !anyNA(x)) stop("unnecessary is.na in plt_dist")
    base::is.na(x)
  }), parent = environment(fn))
  d <- data.frame(a = rep(c("one", "two"), each = 2L), b = rep(c("A", "B"), 2L))
  draw <- function(f, colors) suppressMessages(f(d, dis_vars = c("a", "b"), type = "bar", color = colors))
  expect_identical(draw(fn, c(A = "red", B = "blue"))$data, draw(plt_dist, c(A = "red", B = "blue"))$data)
  expect_error(draw(fn, c(A = "red")), "missing")
})

test_that("time label formatting bounds first rows by observed time keys", {
  fn <- plt_dist
  environment(fn) <- list2env(list("duplicated" = function(x, ..., nmax = NA_integer_) {
    if (identical(substitute(x), quote(ids)) && !identical(nmax, attr(x, "n"))) stop("unexpected duplicated in plt_dist")
    base::duplicated(x, ..., nmax = nmax)
  }), parent = environment(fn))
  instants <- as.POSIXct(c(1636263000, 1636266600), origin = "1970-01-01", tz = "America/New_York")
  d <- data.frame(x = rep(instants, 300L), group = rep(c("A", "B", "A"), 200L))
  run <- function(f, d) suppressMessages(f(d, c("x", "group"), type = "bar"))$data
  expect_identical(run(fn, d), run(plt_dist, d))
  d$x <- rep(instants[1L], nrow(d))
  expect_identical(run(fn, d), run(plt_dist, d))
})

test_that("distribution denominators do not hash a constant explicit facet column", {
  d <- transform(dist_label_data(), panel = factor("only"))
  f <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x) {
    if (is.data.frame(x) && identical(names(x), c("x", "panel"))) stop("hashed a constant facet key")
    f(x)
  }, .package = "vctrs")
  draw <- function(facet) dist_test_plot(d, c("x", "group"), type = "bar", facet = facet)
  expect_identical(draw("panel")$data$prop, draw(NULL)$data$prop)
  expect_identical(as.character(draw("panel")$data$panel), rep("only", 4L))
})

test_that("one-axis stacked bars divide by a single total without grouping rows", {
  d <- data.frame(x = factor("single"), y = c("b", "a", "a", "a"), facet = factor("one"))
  fn <- plt_dist
  environment(fn) <- list2env(list(attr = function(x, which, ...) {
    if (identical(substitute(x), quote(group_id))) stop("looked up redundant group IDs")
    base::attr(x, which, ...)
  }), parent = environment(fn))
  out <- suppressMessages(fn(d, c("x", "y"), facet = "facet", type = "bar"))
  expect_equal(out$data$prop, c(.75, .25))
  expect_identical(out$data$y, factor(c("a", "b")))
})

test_that("Check heatmap duplicate cells directly for one complete factor axis", {
  d <- data.frame(x = factor("A"), y = factor(rep(c("low", "hi"), each = 3L)), group = factor("fill"))
  fn <- plt_dist
  environment(fn) <- list2env(list("+" = function(e1, e2) {
    if (identical(substitute(e1), quote(as.integer(x_cells)))) stop("packed an already indexed heatmap axis")
    base::`+`(e1, e2)
  }), parent = environment(fn))
  draw <- function(f) suppressMessages(f(d, c("x", "y", "group")))$data
  expect_identical(draw(fn), draw(plt_dist))
})

test_that("Singleton distribution stacks need no group dictionary", {
  labels <- paste0("G", seq_len(34L))
  d <- data.frame(a = factor(rep(labels, each = 2L), levels = labels),
                  b = factor(rep(c("first", "second"), each = 34L)))
  id <- vctrs::vec_group_id
  testthat::local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.factor(x) && identical(levels(x), labels)) stop("hashed singleton stack groups")
    id(x, ...)
  }, .package = "vctrs")
  p <- suppressMessages(plt_dist(d, c("a", "b"), type = "bar", label_args = list(style = "none")))
  expect_identical(p$data$prop, rep.int(1, length(labels)))
})

test_that("A named fill palette accepts distinct sorted labels without recomputing them", {
  labels <- sprintf("g%03d", seq_len(32L))
  d <- data.frame(x = "one", fill = labels)
  colors <- stats::setNames(rep("red", length(labels)), labels)
  f <- plt_dist
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(fill_values))) stop("deduplicated already ordered fill labels")
    base::unique(x, ...)
  }), parent = environment(f))
  local_mocked_bindings(.save_sized = function(p, ...) p, .package = "UtilsR")
  run <- function(fn) suppressMessages(fn(d, c("x", "fill"), type = "bar", color = colors))$data
  expect_identical(run(f), run(plt_dist))
})

test_that("Ordered heatmap coordinates skip hashing and still reject multiply filled cells", {
  d <- expand.grid(x = factor(1:18), y = factor(1:20))
  d$fill <- factor(rep_len(c("A", "B"), nrow(d)))
  fn <- plt_dist
  environment(fn) <- list2env(list(anyDuplicated = function(x, ...) {
    if (identical(substitute(x), quote(codes))) stop("hashed verified unique heatmap coordinates")
    base::anyDuplicated(x, ...)
  }), parent = environment(fn))
  local_mocked_bindings(.save_sized = function(p, ...) p, .package = "UtilsR")
  draw <- function(f, data) suppressMessages(f(data, names(d), label_args = list(style = "none")))$data
  expect_identical(draw(fn, d), draw(plt_dist, d))
  duplicate <- d[1L, ]
  duplicate$fill <- "B"
  expect_error(draw(plt_dist, rbind(d, duplicate)), "more than one fill category")
})

test_that("Large bounded distribution stacks retain native count columns and order", {
  d <- data.frame(x = ordered(rep(c("z", "a", "z"), 1600L), levels = c("a", "unused", "z")),
                  fill = factor(rep(c("first", "other"), 2400L), levels = c("other", "first", "unused")))
  local_mocked_bindings(.save_sized = function(p, ...) p, .package = "UtilsR")
  run <- function() suppressMessages(plt_dist(d, names(d), type = "bar",
                                             label_args = list(style = "none")))$data
  expected <- run()
  orig <- dplyr::count
  local_mocked_bindings(count = function(x, ...) {
    if (nrow(x) >= 4096L) stop("grouped all rows of a bounded distribution stack")
    orig(x, ...)
  }, .package = "dplyr")
  expect_identical(run(), expected)
  expect_equal(sum(expected$n), nrow(d))
})

test_that("An aligned distribution palette reaches the resolver without subsetting", {
  local_mocked_bindings(.save_sized = function(p, ...) p, .package = "UtilsR")
  cols <- c(b = "#31ab2280", a = "red")
  d <- data.frame(x = factor(c("one", "two", "two")),
                  fill = factor(c("a", "b", "b"), levels = names(cols)))
  f <- plt_dist
  environment(f) <- list2env(list(.resolve_color_values = function(x, ...) {
    if (identical(substitute(x), quote(color[idx])) && identical(x, cols))
      stop("copied an aligned distribution palette")
    .resolve_color_values(x, ...)
  }), parent = environment(f))
  draw <- function(fn, color) suppressMessages(fn(d, c("x", "fill"), type = "bar",
    color = color, label_args = list(style = "none")))
  expect_identical(draw(f, cols)$scales$get_scales("fill")$palette(2),
                   draw(plt_dist, cols)$scales$get_scales("fill")$palette(2))
  expect_error(draw(f, cols[1L]), "missing")
})

test_that("Unused distribution axis and facet levels need no denominator group lookup", {
  d <- data.frame(x = factor("kept", levels = c("early", "kept", "late")),
                  y = c("b", "a", "b", "b"),
                  panel = factor("observed", levels = c("observed", "omitted")))
  local_mocked_bindings(.save_sized = function(p, ...) p, .package = "UtilsR")
  run <- function() suppressMessages(plt_dist(d, c("x", "y"), facet = "panel",
                                             type = "bar", label_args = list(style = "none")))$data
  want <- run()
  group <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && identical(names(x), c("x", "panel")))
      stop("grouped the only observed distribution axis and facet")
    group(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), want)
  expect_identical(want$prop, c(.25, .75))
})

test_that("A positive label threshold needs no row mask when all stack segments qualify", {
  d <- data.frame(x = factor(rep(seq_len(64L), each = 2L)),
                  fill = factor(rep(c("A", "B"), 64L)))
  f <- plt_dist
  environment(f) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(proportions >= label_args$min_pct)))
      stop("built a visibility mask for qualifying distribution labels")
    base::which(x, ...)
  }), parent = environment(f))
  local_mocked_bindings(.save_sized = function(p, ...) p, .package = "UtilsR")
  render <- function(fn) suppressMessages(fn(d, c("x", "fill"), type = "bar",
    label_args = list(style = "percent", min_pct = .5)))$data
  expect_identical(render(f), render(plt_dist))
  expect_length(unique(render(f)$.lab), 1L)
  expect_false(anyNA(render(f)$.lab))
})

test_that("Below-threshold stacked shares create no visibility positions", {
  d <- expand.grid(x = paste0("x", 1:18), fill = letters[1:4])
  draw <- function(fn) fn(d, c("x", "fill"), type = "bar",
    label_args = list(style = "count_percent", min_pct = 0.6))$data
  f <- plt_dist
  environment(f) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(proportions >= label_args$min_pct))) stop("indexed hidden segment labels")
    base::which(x, ...)
  }), parent = environment(f))
  expect_identical(draw(f), draw(plt_dist))
})

test_that("Sorted repeated distribution stacks need no group dictionary", {
  d <- expand.grid(x = factor(seq_len(70L), levels = seq_len(100L)),
                   fill = factor(seq_len(18L)))
  d <- d[rep(seq_len(nrow(d)), 1L + seq_len(nrow(d)) %% 3L), , drop = FALSE]
  run <- function() plt_dist(d, c("x", "fill"), type = "bar", color = grDevices::hcl.colors(18L), label_args = list(style = "none"))$data
  expected <- run()
  group_id <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(x_group))) stop("hashed ordered distribution stacks")
    group_id(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), expected)
})

test_that("A single factor level does not re-encode every distribution cell", {
  f <- plt_dist
  environment(f) <- list2env(list("*" = function(e1, e2) {
    if (identical(substitute(e2), quote(n_fill)) && length(e1) >= 4096L)
      stop("re-encoded every single-level stacked cell")
    base::`*`(e1, e2)
  }), parent = environment(f))
  full <- factor(rep(c("a", "b"), c(3900L, 600L)))
  fixed <- factor(rep.int("one", length(full)))
  draw <- function(fn, d) fn(d, c("x", "g"), type = "bar",
                             label_args = list(style = "none"))$data
  for (d in list(data.frame(x = full, g = fixed), data.frame(x = fixed, g = full))) {
    expect_identical(draw(f, d), draw(plt_dist, d))
    expect_equal(sum(draw(f, d)$n), nrow(d))
  }
})

test_that("Sorted distribution stacks read consecutive factor counts", {
  d <- expand.grid(x = factor(seq_len(60L)), fill = factor(seq_len(24L)))
  d <- d[rep(seq_len(nrow(d)), 1L + seq_len(nrow(d)) %% 3L), , drop = FALSE]
  f <- plt_dist
  environment(f) <- list2env(list(diff = function(x, ...) {
    if ("vec_run_sizes" %in% getNamespaceExports("vctrs") &&
        identical(substitute(x), quote(as.integer(x_group)))) stop("differenced every distribution stack row")
    base::diff(x, ...)
  }), parent = environment(f))
  testthat::local_mocked_bindings(.save_sized = function(p, ...) p, .package = "UtilsR")
  draw <- function(fn) suppressMessages(fn(d, c("x", "fill"), type = "bar", color = "Paired",
    label_args = list(style = "none")))$data
  expect_identical(draw(f), draw(plt_dist))
})

test_that("Repeated but nonuniform distribution labels reuse rendered values", {
  frame <- data.frame(x = factor(rep(seq_len(540L), each = 2L)),
                      fill = factor(rep(c("L", "R"), 540L)))
  d <- frame[rep(seq_len(nrow(frame)), rep(c(1L, 4L, 2L, 4L), 270L)), ]
  testthat::local_mocked_bindings(.save_sized = function(p, ...) p, .package = "UtilsR")
  draw <- function() suppressMessages(plt_dist(d, c("x", "fill"), type = "bar",
    label_args = list(style = "count_percent")))$data
  expected <- draw()
  comma <- scales::comma
  percent <- scales::percent
  testthat::local_mocked_bindings(comma = function(x, ...) {
    if (length(x) == nrow(frame)) stop("formatted repeated distribution counts in full")
    comma(x, ...)
  }, percent = function(x, ...) {
    if (length(x) == nrow(frame)) stop("formatted repeated distribution percentages in full")
    percent(x, ...)
  }, .package = "scales")
  expect_identical(draw(), expected)
})

test_that("Wide distribution heatmaps keep observed-axis sizing", {
  d <- expand.grid(x = factor(sprintf("x%02d", 1:36), levels = c(sprintf("x%02d", 1:36), "unused")),
                   y = factor(sprintf("y%02d", 1:36)), fill = factor("sample"))
  f <- plt_dist
  environment(f) <- list2env(list(unique = function(x, ...) {
    expr <- substitute(x)
    if ((identical(expr, quote(plotdata[[x_var]])) || identical(expr, quote(plotdata[[y_var]]))) &&
        is.factor(x) && length(x) >= 1024L) stop("hashed heatmap axes for the size estimate")
    base::unique(x, ...)
  }), parent = environment(f))
  testthat::local_mocked_bindings(.save_sized = function(p, save, panel, ...) panel, .package = "UtilsR")
  run <- function(fn) fn(d, c("x", "y", "fill"), label_args = list(style = "none"))
  expect_identical(run(f), run(plt_dist))
  expect_equal(run(f), c(36 * 1.1, 36 * .6))
})

test_that("Distribution completeness reads native calendar values without a full mask", {
  d <- data.frame(a = as.Date(rep(c(1L, 3L, 6L), 650L), origin = "1970-01-01"),
                  b = factor(rep(c("p", "q"), 975L)))
  fn <- plt_dist
  environment(fn) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(value)) && inherits(x, "Date") && length(x) == nrow(d))
      stop("built a complete distribution calendar mask")
    base::is.na(x)
  }), parent = environment(fn))
  run <- function(f) f(d, c("a", "b"), label_args = list(style = "none"))$data
  expect_identical(run(fn), run(plt_dist))
})

test_that("Stacked distribution facets retain exact group proportions under packed keys", {
  d <- expand.grid(c = factor(sprintf("c%02d", 1:18)), f = factor(c("red", "blue", "green")),
                   facet = factor(c("top", "bottom", "third")))
  d <- d[rep(seq_len(nrow(d)), rep(c(1L, 2L, 3L, 7L), length.out = nrow(d))), ]
  draw <- function() plt_dist(d, c("c", "f"), facet = "facet", type = "bar", label_args = list(style = "none"))$data
  want <- draw()
  ids <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.data.frame(x) && identical(names(x), c("c", "facet")) && nrow(x) >= 128L)
      stop("grouped a full distribution facet frame")
    ids(x, ...)
  }, .package = "vctrs")
  expect_identical(draw(), want)
})

test_that("Ordered calendar distributions avoid formatting exact keys for every row", {
  n <- 1450L
  d <- data.frame(day = as.Date(rep(c(400, 30, -2), c(410L, 540L, 500L)), origin = "1970-01-01"), group = rep(c("A", "B"), length.out = n))
  f <- plt_dist
  environment(f) <- list2env(list(.cat_time_key = function(x, ...) {
    if (inherits(x, "Date") && length(x) == n) stop("formatted every ordered distribution date key")
    .cat_time_key(x, ...)
  }), parent = environment(f))
  run <- function(fn) suppressMessages(fn(d, c("day", "group"), type = "bar"))$data
  expect_identical(run(f), run(plt_dist))
})

test_that("Faceted factor distribution bars count packed cells in the correct order", {
  d <- expand.grid(x = factor(c("second", "first"), levels = c("first", "unused", "second")),
                   fill = ordered(c("z", "a"), levels = c("z", "a")),
                   panel = factor(c("p3", "p1"), levels = c("p1", "p2", "p3")))
  d <- d[rep(seq_len(nrow(d)), times = c(740L, 450L, 730L, 930L, 530L, 675L, 630L, 450L)), ]
  run <- function() suppressMessages(plt_dist(d, c("x", "fill"), type = "bar", facet = "panel"))$data
  expected <- run()
  count <- dplyr::count
  local_mocked_bindings(count = function(x, ...) {
    if (nrow(x) == nrow(d)) stop("counted the full faceted distribution table")
    count(x, ...)
  }, .package = "dplyr")
  expect_identical(run(), expected)
})

test_that("Distribution guides keep the literal fill column name after aliasing", {
  d <- data.frame(row = rep(c("first", "second"), 4L), col = rep(c("one", "two"), each = 4L),
                  .data = rep(c("a", "b"), each = 4L))
  for (vars in list(c("row", ".data"), c("row", "col", ".data"))) {
    p <- plt_dist(d, vars, type = "bar", label_args = list(style = "none"),
                  legend_args = list(position = "right"))
    expect_identical(ggplot2::ggplot_build(p)$plot$labels$fill, ".data")
  }
})

test_that("Compact factor heatmaps keep the same factor cells and counts", {
  grid <- expand.grid(x = factor(c("x2", "x1"), levels = c("x1", "x2", "x3")),
                      y = ordered(c("B", "A"), levels = c("A", "B", "C")))
  grid$z <- factor(c("k", "q", "k", "w"), levels = c("k", "q", "w", "spare"))
  d <- grid[rep(1:4, c(1120L, 930L, 880L, 1450L)), , drop = FALSE]
  draw <- function() plt_dist(d, c("x", "y", "z"), type = "bar", label_args = list(style = "none"))$data
  expected <- draw()
  count <- dplyr::count
  local_mocked_bindings(count = function(x, ...) {
    if (nrow(x) == nrow(d)) stop("counted every original heatmap factor row")
    count(x, ...)
  }, .package = "dplyr")
  expect_identical(draw(), expected)
})

test_that("Long ordered character distribution categories share the factor encoder", {
  d <- data.frame(x = rep(c("a", "b", "c"), each = 700L), y = rep(c("u", "v"), 1050L))
  expected <- plt_dist(d, c("x", "y"), type = "bar")
  f <- plt_dist
  environment(f) <- list2env(list(factor = function(x, ...) {
    if (identical(x, d$x)) stop("factored every ordered distribution category")
    base::factor(x, ...)
  }), parent = environment(f))
  actual <- f(d, c("x", "y"), type = "bar")
  expect_identical(actual$data, expected$data)
  expect_identical(ggplot2::ggplot_build(actual)$data, ggplot2::ggplot_build(expected)$data)
})

test_that("Ordered distribution stacks extract factor codes once for their denominator", {
  d <- expand.grid(x = factor(seq_len(60L)), fill = factor(seq_len(24L)))
  f <- plt_dist
  conversions <- 0L
  environment(f) <- list2env(list(as.integer = function(x, ...) {
    if (identical(substitute(x), quote(x_group))) conversions <<- conversions + 1L
    base::as.integer(x, ...)
  }), parent = environment(f))
  draw <- function(fn) suppressMessages(fn(d, c("x", "fill"), type = "bar",
    color = "Paired", label_args = list(style = "none")))$data
  expect_identical(draw(f), draw(plt_dist))
  expect_identical(conversions, 1L)
})

test_that("Wide factor distribution sizes count codes without gathering a factor dictionary", {
  x <- factor(sprintf("x%03d", seq_len(400L)), levels = sprintf("x%03d", seq_len(450L)))
  data <- data.frame(x = x, fill = factor(rep(c("a", "b"), 200L)))
  f <- plt_dist
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(value)) && is.factor(x) && nlevels(x) > 256L)
      stop("gathered a wide factor for distribution sizing")
    base::unique(x, ...)
  }), parent = environment(f))
  local_mocked_bindings(.save_sized = function(p, save, panel, ...) panel, .package = "UtilsR")
  sizes <- function(fn) fn(data, c("x", "fill"), type = "bar", label_args = list(style = "none"))
  expect_identical(sizes(f), sizes(plt_dist))
})

test_that("Alluvial distributions check calendar labels on their distinct runs", {
  skip_if_not_installed("ggalluvial")
  time <- as.Date("2025-01-01") + rep(1:3, each = 400L)
  d <- data.frame(visit = time, status = factor(rep(c("a", "b"), 600L)))
  run <- function(fn) fn(d, dis_vars = c("visit", "status"), type = "alluvial")
  ref <- run(plt_dist)
  fn <- plt_dist
  environment(fn) <- list2env(list(as.character = function(x, ...) {
    if (inherits(x, "Date") && length(x) == 1200L) stop("formatted every calendar row before plotting its runs")
    base::as.character(x, ...)
  }), parent = environment(fn))
  expect_identical(run(fn)$data, ref$data)
})

test_that("Distinct distribution x categories need no faceted stack identifiers", {
  n <- 1200L
  d <- data.frame(x = factor(sprintf("a%04d", seq_len(n))),
                  y = factor(rep(c("g", "h"), n / 2L)),
                  site = factor(rep(c("Site 1", "Site 2"), each = n / 2L)))
  run <- function() plt_dist(d, dis_vars = c("x", "y"), facet = "site", type = "bar")$data
  ref <- run()
  fn <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.integer(x) && length(x) == n) stop("grouped independent singleton distribution stacks")
    fn(x, ...)
  }, .package = "vctrs")
  expect_identical(run(), ref)
})

test_that("One complete heatmap fill needs no duplicate hash across axes", {
  d <- data.frame(x = rep(c("X", "Y"), 16L), y = rep(c("A", "A", "B", "B"), 8L),
                  fill = factor("same"))
  run <- function() plt_dist(d, dis_vars = c("x", "y", "fill"))$data
  wanted <- run()
  f <- plt_dist
  environment(f) <- list2env(list(is.unsorted = function(x, ...) {
    if (identical(substitute(x), quote(codes))) stop("compared the axis codes of a single-fill heatmap")
    base::is.unsorted(x, ...)
  }), parent = environment(f))
  expect_identical(f(d, dis_vars = c("x", "y", "fill"))$data, wanted)
})

test_that("Distribution role filters inspect the same native source column once", {
  x <- rep(c("north", "south", NA_character_), 440L)
  d <- vctrs::new_data_frame(list(site = x, area = x))
  f <- plt_dist
  scans <- 0L
  environment(f) <- list2env(list(anyNA = function(x, ...) {
    if (rlang::is_reference(x, d$site)) {
      scans <<- scans + 1L
      if (scans > 1L) stop("rescanned an aliased distribution column for missingness")
    }
    base::anyNA(x, ...)
  }), parent = environment(f))
  draw <- function(fn) suppressMessages(fn(d, c("site", "area"), type = "bar"))
  expect_identical(ggplot2::ggplot_build(draw(f))$data, ggplot2::ggplot_build(draw(plt_dist))$data)
  expect_identical(scans, 1L)
})

test_that("Distribution heatmaps and bars reuse categorical encoding across aliased axes", {
  values <- rep(c("a", "b", "c", "b"), 300L)
  d <- vctrs::new_data_frame(list(row = values, group = values, facet = rep(c("x", "y"), 600L)))
  f <- plt_dist
  encode <- .as_factor
  visits <- 0L
  local_mocked_bindings(.save_sized = function(p, ...) p, .package = "UtilsR")
  environment(f) <- list2env(list(.as_factor = function(x) {
    if (rlang::is_reference(x, values)) {
      visits <<- visits + 1L
      if (visits > 1L) stop("converted distinct distribution roles with shared data twice")
    }
    encode(x)
  }), parent = environment(f))
  actual <- f(d, c("row", "group"), type = "bar")
  expected <- plt_dist(d, c("row", "group"), type = "bar")
  expect_identical(actual$data, expected$data)
  expect_identical(visits, 1L)
})

test_that("Unique calendar distribution values need no run counts", {
  dates <- as.Date("2024-01-01") + seq_len(1300L)
  data <- data.frame(day = dates, arm = rep(c("a", "b"), 650L))
  local_mocked_bindings(.save_sized = function(plot, ...) plot, .package = "UtilsR")
  expected <- plt_dist(data, dis_vars = c("day", "arm"), type = "bar")
  native <- vctrs::vec_run_sizes
  local_mocked_bindings(vec_run_sizes = function(x, ...) {
    if (identical(x, unclass(dates))) stop("computed runs for distinct distribution dates")
    native(x, ...)
  }, .package = "vctrs")
  expect_identical(plt_dist(data, dis_vars = c("day", "arm"), type = "bar")$data, expected$data)
})

test_that("Compact distribution axes infer missing rows from observed counts", {
  d <- expand.grid(x = factor(sprintf("x%02d", seq_len(64L))),
                   fill = factor(sprintf("f%02d", seq_len(22L))))
  d[["x"]][64L] <- NA
  f <- plt_dist
  environment(f) <- list2env(list(anyNA = function(x, ...) {
    if (identical(substitute(x), quote(tally$row_codes)))
      stop("rescanned distribution axis factor codes for missing values")
    base::anyNA(x, ...)
  }), parent = environment(f))
  local_mocked_bindings(.save_sized = function(p, save, panel, ...) panel, .package = "UtilsR")
  size <- function(fn) suppressMessages(fn(d, c("x", "fill"), type = "bar",
    color = "Paired", label_args = list(style = "none")))
  expect_identical(size(f), size(plt_dist))
})

test_that("A single heatmap fill skips checking both axis dictionaries", {
  d <- expand.grid(x = factor(letters[1:12]), y = factor(LETTERS[1:10]))
  d[["fill"]] <- factor("only")
  f <- plt_dist
  environment(f) <- list2env(list(anyNA = function(x, ...) {
    if (identical(substitute(x), quote(x_cells)) || identical(substitute(x), quote(y_cells)))
      stop("checked both axes despite having one heatmap fill")
    base::anyNA(x, ...)
  }), parent = environment(f))
  draw <- function(fn) fn(d, c("x", "y", "fill"), label_args = list(style = "none"))[["data"]]
  expect_identical(draw(f), draw(plt_dist))
})

test_that("Distribution filtering skips stripping complete native factor columns", {

  n <- 2100L
  d <- data.frame(x = factor(rep(letters[1:3], length.out = n)),
                  g = ordered(rep(c("A", "B"), length.out = n)))
  f <- plt_dist
  environment(f) <- list2env(list(as.integer = function(x, ...) {
    if (identical(substitute(x), quote(value)) && is.factor(x) && length(x) == n)
      stop("converted a complete factor just to check for missing rows")
    base::as.integer(x, ...)
  }), parent = environment(f))
  draw <- function(fn) fn(d, c("x", "g"), type = "bar")[["data"]]
  expect_identical(draw(f), draw(plt_dist))

})

test_that("Named fills reuse the sole observed native factor level", {

  n <- 2200L
  d <- data.frame(x = rep(c("x", "y"), length.out = n), g = factor(rep.int("present", n)))
  f <- plt_dist
  environment(f) <- list2env(list(.factor_tally = function(x) {
    if (length(x) == n && nlevels(x) == 1L) stop("tallied the only possible named fill category")
    .factor_tally(x)
  }), parent = environment(f))
  draw <- function(fn) fn(d, c("x", "g"), type = "bar", color = c(present = "blue"))
  expect_identical(draw(f)[["data"]], draw(plt_dist)[["data"]])
  expect_identical(draw(f)[["scales"]]$get_scales("fill")$palette(1L),
                   draw(plt_dist)[["scales"]]$get_scales("fill")$palette(1L))

})

test_that("Different distribution label endpoints bypass duplicate range scans", {

  sizes <- rep(seq_len(50L), each = 2L)
  d <- data.frame(x = factor(rep(sprintf("g%03d", seq_along(sizes)), sizes)),
                  g = "shown")
  f <- plt_dist
  environment(f) <- list2env(list(min = function(x, ...) {
    if (identical(substitute(x), quote(values)) && length(x) == length(sizes))
      stop("ranged distinct distribution label counts for a repeated label")
    base::min(x, ...)
  }), parent = environment(f))
  draw <- function(fn) fn(d, c("x", "g"), type = "bar", label_args = list(style = "count"))$data
  expect_identical(draw(f), draw(plt_dist))

})

test_that("Singleton distribution segments use their established full share", {
  x <- sprintf("x%03d", seq_len(44L))
  d <- data.frame(x = factor(x, levels = x), label = factor("yes"))
  f <- plt_dist
  environment(f) <- list2env(list(min = function(value, ...) {
    if (identical(substitute(value), quote(proportions))) stop("performed redundant work")
    base::min(value, ...)
  }), parent = environment(f))
  run <- function(fn) suppressMessages(fn(d, c("x", "label"), type = "bar",
    label_args = list(style = "percent", min_pct = .5)))$data
  expect_identical(run(f), run(plt_dist))
})

test_that("Packed factor cells count a single varying coordinate directly", {
  f <- .factor_cell_counts
  environment(f) <- list2env(list("as.integer" = function(x, ...) {
    if (identical(substitute(x), quote(columns[[varying[[1L]]]]))) stop("performed redundant work")
    base::"as.integer"(x, ...)
  }), parent = environment(f))
  x <- ordered(rep(c("a", "b", "a"), 1600L), levels = c("b", "a", "unused"))
  d <- vctrs::new_data_frame(list(x = x, y = x, z = factor(rep("only", length(x)))))
  expect_identical(f(d, names(d), "n"), .factor_cell_counts(d, names(d), "n"))
  expect_identical(f(d, names(d), "n")[["n"]], c(1600L, 3200L))
})

test_that("Faceted distribution stacks reuse category codes", {

  f <- plt_dist
  calls <- 0L
  environment(f) <- list2env(list(as.integer = function(x, ...) {
    if (identical(substitute(x), quote(x_group))) calls <<- calls + 1L
    base::as.integer(x, ...)
  }), parent = environment(f))
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  d <- expand.grid(x = factor(seq_len(50L)), g = factor(letters[1:3]), f = factor(c("u", "v")))
  plot <- function(fn) fn(d, c("x", "g"), type = "bar", facet = "f",
                          fmt_text = NULL, save = NULL)$data
  expect_identical(plot(f), plot(plt_dist))
  expect_identical(calls, 1L)
})

test_that("Equal stack annotations produce a single formatted label", {
  f <- plt_dist
  environment(f) <- list2env(list("sprintf" = function(x, ...) {
    if (identical(x, "%s (%s)") && length(list(...)[[1L]]) > 1L && length(list(...)[[2L]]) > 1L) stop("performed redundant work")
    base::"sprintf"(x, ...)
  }), parent = environment(f))
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  d <- data.frame(x = factor(rep(1:48, each = 2L)), g = factor("only"))
  draw <- function(fn) fn(d, c("x", "g"), type = "bar", fmt_text = NULL, save = NULL)$data
  expect_identical(draw(f), draw(plt_dist))
})

test_that("Bar chart sizing counts strictly ordered factor axes directly", {
  values <- sprintf("cell-%05d", seq_len(1300L))
  d <- data.frame(x = factor(values, levels = values), group = rep(c("a", "b"), 650L))
  f <- plt_dist
  environment(f) <- list2env(list(
    .save_sized = function(p, save, panel, ...) list(panel = panel, data = p$data),
    unique = function(x, ...) {
      if (identical(substitute(x), quote(as.integer(value))) && length(x) == nrow(d))
        stop("performed redundant work")
      base::unique(x, ...)
    }
  ), parent = environment(f))
  out <- f(d, c("x", "group"), type = "bar", theme_use = ggplot2::theme_void())
  expect_equal(out$panel, c(1170, 4))
  expect_identical(as.character(out$data$x), values)
})
