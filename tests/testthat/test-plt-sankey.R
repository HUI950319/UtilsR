sankey_data <- function() {
  data.frame(
    sex = factor(c("M", "M", "M", "F"), levels = c("M", "F")),
    stage = factor(c("I", "I", "II", "II"), levels = c("I", "II")),
    grade = factor(c("Low", "High", "Low", "Low"), levels = c("Low", "High"))
  )
}

sankey_payload_plot <- function(include_payload) {
  data <- data.frame(A = c("a", "a", "b", "b"), B = c("x", "y", "x", "y"))
  data$unused <- I(lapply(seq_len(4), function(i) as.raw((seq_len(250000) + i) %% 256)))
  sankey_plot(if (include_payload) data else data[c("A", "B")],
               vars = c("A", "B"), show_text = "name")
}

sankey_plot <- function(data = sankey_data(), vars = names(data), ...) {
  withr::local_options(lifecycle_verbosity = "quiet")
  withCallingHandlers(
    plt_sankey(data, vars = vars, ...),
    warning = function(w) {
      if (identical(conditionMessage(w),
                    "attributes are not identical across measure variables; they will be dropped")) {
        invokeRestart("muffleWarning")
      }
    }
  )
}

test_that("sankey flags and fixed colours reject dimensional scalar storage", {
  skip_if_not_installed("ggsankey")
  expect_error(plt_sankey(stop("data evaluated"), c("a", "b"), reverse_levels = matrix(TRUE)), "reverse_levels")
  expect_error(plt_sankey(stop("data evaluated"), c("a", "b"), label_args = list(box = matrix(FALSE))), "box")
  for (arg in c("flow_args", "node_args", "label_args")) {
    args <- c(list(data = quote(stop("data evaluated")), vars = c("a", "b")),
              stats::setNames(list(list(color = matrix("red"))), arg))
    expect_error(do.call("plt_sankey", args), arg)
  }
  expect_s3_class(sankey_plot(reverse_levels = FALSE, label_args = list(box = FALSE, color = NA)), "ggplot")
})

test_that("sankey selections reject positional selectors and ambiguous columns", {
  skip_if_not_installed("ggsankey")
  d <- data.frame("1" = c("a", "b"), "2" = c("x", "y"), check.names = FALSE)
  for (bad in list(1:2, factor(c("1", "2")), matrix(c("1", "2")), c("1", "1")))
    expect_error(plt_sankey(d, vars = bad), "vars")
  names(d) <- c("a", "a")
  expect_error(plt_sankey(d, vars = c("a", "b")), "unique.*column names")
  p <- sankey_plot(vars = c(sex = "Same label", stage = "Same label"))
  expect_s3_class(p, "ggplot")
})

test_that("sankey controls reject encoded and dimensional scalar storage", {
  skip_if_not_installed("ggsankey")
  defaults <- list(flow_args = list(alpha = 0.5, smooth = 8),
    node_args = list(width = 0.4, space = 0.1, linewidth = 0.2),
    label_args = list(size = 3, lineheight = 1.2, hjust = 0.5, alpha = 1,
                      min_pct = 0.1, pct_accuracy = 0.1))
  for (arg in names(defaults)) for (field in names(defaults[[arg]]))
    for (shape in c("matrix", "encoded")) {
      value <- defaults[[arg]][[field]]
      bad <- if (shape == "matrix") matrix(value) else structure(value, class = "encoded_number")
      args <- list(data = quote(stop("data evaluated")), vars = c("x", "y"))
      args[[arg]] <- stats::setNames(list(bad), field)
      expect_error(do.call("plt_sankey", args), arg)
    }
})

test_that("plt_sankey retains the default and existing label styles", {
  skip_if_not_installed("ggsankey")

  expected <- list(
    all = c("F (1, 25.0%)", "M (3, 75.0%)", "II (2, 50.0%)", "I (2, 50.0%)",
            "High (1, 25.0%)", "Low (3, 75.0%)"),
    n = c("F (1)", "M (3)", "II (2)", "I (2)", "High (1)", "Low (3)"),
    pct = c("F (25.0%)", "M (75.0%)", "II (50.0%)", "I (50.0%)",
            "High (25.0%)", "Low (75.0%)"),
    name = c("F", "M", "II", "I", "High", "Low")
  )
  expect_identical(levels(sankey_plot()$data$label), expected$all)
  for (style in names(expected)) {
    expect_identical(levels(sankey_plot(show_text = style)$data$label),
                     expected[[style]])
  }
})

test_that("plt_sankey places count and percentage together on the second line", {
  skip_if_not_installed("ggsankey")

  plot <- sankey_plot(show_text = "all_wrap")
  expected <- c(
    "F\n(1, 25.0%)", "M\n(3, 75.0%)", "II\n(2, 50.0%)", "I\n(2, 50.0%)",
    "High\n(1, 25.0%)", "Low\n(3, 75.0%)"
  )
  expect_s3_class(plot, "ggplot")
  expect_identical(levels(plot$data$label), expected)
  expect_setequal(as.character(ggplot2::ggplot_build(plot)$data[[3]]$label),
                  expected)
})

test_that("plt_sankey wrapping preserves flows, counts, ordering and colours", {
  skip_if_not_installed("ggsankey")

  data <- sankey_data()
  original <- data
  for (reverse in c(TRUE, FALSE)) {
    for (palette in list(NULL, c("#114477", "#77AADD"))) {
      build <- function(style) ggplot2::ggplot_build(sankey_plot(
        data, show_text = style, reverse_levels = reverse,
        palette = palette, node_args = list(space = 0)
      ))$data
      single <- build("all")
      wrapped <- build("all_wrap")
      expect_length(wrapped, length(single))
      for (i in seq_along(wrapped)) {
        for (field in intersect(c("node", "label"), names(wrapped[[i]]))) {
          wrapped[[i]][[field]] <- gsub("\n", " ",
            as.character(wrapped[[i]][[field]]), fixed = TRUE)
          single[[i]][[field]] <- as.character(single[[i]][[field]])
        }
        expect_equal(wrapped[[i]], single[[i]])
      }
    }
  }
  expect_identical(data, original)
})

test_that("plt_sankey accepts variable-to-label maps without changing geometry", {
  skip_if_not_installed("ggsankey")

  name_map <- c(stage = "Disease\nstage", sex = "Sex", grade = "")
  plain <- sankey_plot(vars = names(name_map), show_text = "all_wrap")
  named <- sankey_plot(vars = name_map, show_text = "all_wrap")
  plain_build <- ggplot2::ggplot_build(plain)
  named_build <- ggplot2::ggplot_build(named)

  expect_identical(named$data, plain$data)
  expect_equal(named_build$data, plain_build$data)
  expect_identical(plain_build$layout$panel_scales_x[[1]]$get_labels(),
                   paste0(names(name_map), "_label"))
  expect_identical(as.character(named_build$layout$panel_scales_x[[1]]$get_labels()),
                   unname(name_map))
  reordered <- ggplot2::ggplot_build(suppressMessages(named + ggplot2::scale_x_discrete(
    limits = c("sex_label", "stage_label", "grade_label"),
    labels = named$scales$get_scales("x")$labels
  )))
  expect_identical(as.character(reordered$layout$panel_scales_x[[1]]$get_labels()),
                   unname(name_map[c("sex", "stage", "grade")]))
  label_index <- match(reordered$data[[3]]$label, reordered$data[[2]]$label)
  expect_equal(reordered$data[[3]]$x, reordered$data[[2]]$x[label_index])
})

test_that("plt_sankey validates named variable maps", {
  skip_if_not_installed("ggsankey")

  expect_error(sankey_plot(vars = c(sex = "Sex", "Stage")), "non-empty")
  expect_error(sankey_plot(vars = c(sex = "Sex", sex = "Stage")), "unique")
  expect_error(sankey_plot(vars = setNames(c("Sex", "Stage"), c("sex", NA))),
               "non-empty")
  expect_error(sankey_plot(vars = c(sex = "Sex", stage = NA_character_)),
               "non-missing")
  expect_error(sankey_plot(vars = c(sex = 1, stage = 2)), "character")
  expect_error(sankey_plot(vars = c(sex = "Sex", missing = "Stage")),
               "not found.*missing")
})

test_that("plt_sankey isolates counting and stage fields from input names", {
  skip_if_not_installed("ggsankey")
  data <- data.frame(A = c("a", "a", "b", "b"), B = c("x", "y", "x", "y"))
  reference <- ggplot2::ggplot_build(sankey_plot(data, reverse_levels = FALSE,
                                               show_text = "name"))$data
  for (columns in list(c("A", "A_label"), c(".n", "B"), c(".pct", "B"), c("..r", "B"))) {
    renamed <- data
    names(renamed) <- columns
    original <- renamed
    p <- sankey_plot(renamed, reverse_levels = FALSE, show_text = "name")
    paths <- paste(p$data$node[!is.na(p$data$next_x)],
                   p$data$next_node[!is.na(p$data$next_x)])
    expect_equal(length(unique(paths)), 4L)
    built <- ggplot2::ggplot_build(p)
    expect_equal(built$data, reference)
    expect_identical(as.character(built$layout$panel_scales_x[[1]]$get_labels()),
                     paste0(columns, "_label"))
    expect_identical(renamed, original)
  }
  data$..r <- seq_len(nrow(data))
  p <- sankey_plot(data, vars = c("A", "B"), reverse_levels = FALSE, show_text = "name")
  expect_equal(ggplot2::ggplot_build(p)$data, reference)
  named <- sankey_plot(stats::setNames(data[c("A", "B")], c("A", "A_label")),
                       vars = c(A = "First", A_label = "Second"), show_text = "name")
  expect_identical(as.character(ggplot2::ggplot_build(named)$layout$panel_scales_x[[1]]$get_labels()),
                   c("First", "Second"))
})

test_that("plt_sankey sizes default palettes to displayed nodes", {
  skip_if_not_installed("ggsankey")
  data <- data.frame(A = factor(c("a", NA, "a", NA), levels = c("a", "unused", "other")),
                     B = factor(c("x", "y", "x", "y")))
  original <- data
  for (reverse in c(FALSE, TRUE)) {
    p <- sankey_plot(data, reverse_levels = reverse)
    built <- ggplot2::ggplot_build(p)$data
    reference <- ggplot2::ggplot_build(sankey_plot(droplevels(data),
                                                   reverse_levels = reverse))$data
    expect_equal(built, reference)
    expect_setequal(as.character(built[[3]]$label),
                     c("a (2, 50.0%)", "NA (2, 50.0%)", "x (2, 50.0%)", "y (2, 50.0%)"))
    expect_equal(length(unique(built[[2]]$fill)), 4L)
  }
  expect_no_error(ggplot2::ggplot_build(sankey_plot(droplevels(data))))
  expect_identical(data, original)
})

test_that("plt_sankey treats SPSS user-missing codes as missing nodes", {
  skip_if_not_installed("ggsankey")
  skip_if_not_installed("haven")

  data <- data.frame(
    a = haven::labelled_spss(c(1, 99, 2, 99, NA, 1),
                            labels = c(No = 1, Yes = 2, Missing = 99), na_values = 99),
    b = c("x", "x", "y", "y", "x", "y")
  )
  original <- data
  plot <- sankey_plot(data, reverse_levels = FALSE)
  built <- ggplot2::ggplot_build(plot)$data
  expect_setequal(as.character(built[[3]]$label),
                   c("1 (2, 33.3%)", "2 (1, 16.7%)", "NA (3, 50.0%)",
                     "x (3, 50.0%)", "y (3, 50.0%)"))
  expect_equal(built[[2]]$ymax - built[[2]]$ymin, c(2, 1, 3, 3, 3))
  expect_identical(data, original)
})

test_that("plt_sankey normalizes SPSS ranges and character missing codes", {
  skip_if_not_installed("ggsankey")
  skip_if_not_installed("haven")

  values <- list(
    haven::labelled_spss(c(89, 90, 95, 99, 100, 777, NA, 89),
                         na_range = c(90, 99), na_values = 777),
    haven::labelled_spss(c("low", "missing", "high", "missing", NA, "low"),
                         na_values = "missing")
  )
  normalized <- list(c(89, NA, NA, NA, 100, NA, NA, 89),
                     c("low", NA, "high", NA, NA, "low"))
  for (i in seq_along(values)) {
    data <- data.frame(a = values[[i]], b = rep(c("x", "y"), length.out = length(values[[i]])))
    original <- data
    reference <- data
    reference$a <- normalized[[i]]
    for (reverse in c(FALSE, TRUE)) {
      plot <- sankey_plot(data, reverse_levels = reverse)
      expected <- sankey_plot(reference, reverse_levels = reverse)
      expect_equal(ggplot2::ggplot_build(plot)$data,
                   ggplot2::ggplot_build(expected)$data)
    }
    expect_identical(data, original)
  }
})

test_that("plt_sankey preserves missing nodes across label styles", {
  skip_if_not_installed("ggsankey")
  skip_if_not_installed("haven")

  data <- data.frame(a = haven::labelled_spss(c(1, 99, NA, 1), na_values = 99),
                     b = c("x", "x", "y", "y"))
  baseline <- ggplot2::ggplot_build(sankey_plot(data))$data
  expect_equal(baseline[[2]]$ymax - baseline[[2]]$ymin, rep(2, 4))
  for (style in c("all_wrap", "n", "pct", "name", "none")) {
    built <- ggplot2::ggplot_build(sankey_plot(data, show_text = style))$data
    for (i in 1:2) {
      fields <- setdiff(names(baseline[[i]]), "label")
      expect_equal(built[[i]][fields], baseline[[i]][fields], info = style)
    }
    if (style == "name") expect_true("NA" %in% built[[3]]$label)
  }
})

test_that("plt_sankey conserves SPSS flows and input-row denominators", {
  skip_if_not_installed("ggsankey")
  skip_if_not_installed("haven")

  data <- data.frame(
    a = haven::labelled_spss(c(1, 1, 99, 99, 2, NA, 2, 99), na_values = 99),
    b = haven::labelled_spss(c(1, 99, 2, NA, 2, 2, 99, 1), na_values = 99),
    c = haven::labelled_spss(c(999, NA, 999, NA, 999, NA, 999, NA), na_values = 999)
  )
  built <- ggplot2::ggplot_build(sankey_plot(data))$data
  nodes <- built[[2]]
  expect_equal(as.numeric(tapply(nodes$ymax - nodes$ymin, nodes$x, sum)), rep(8, 3))
  expect_setequal(as.character(built[[3]]$label),
                   c("1 (2, 25.0%)", "2 (2, 25.0%)", "NA (4, 50.0%)",
                     "2 (3, 37.5%)", "NA (3, 37.5%)", "NA (8, 100.0%)"))
  flows <- unique(built[[1]][c("group", "xmax", "flow_start_ymin", "flow_start_ymax",
                                "flow_end_ymin", "flow_end_ymax")])
  counts <- flows$flow_start_ymax - flows$flow_start_ymin
  expect_equal(sort(counts), c(rep(1, 6), 2, 2, 3, 3))
  expect_equal(counts, flows$flow_end_ymax - flows$flow_end_ymin)
  expect_equal(as.numeric(tapply(counts, flows$xmax, sum)), c(8, 8))

  filtered <- ggplot2::ggplot_build(sankey_plot(data, label_args = list(min_pct = 0.5)))$data
  expect_equal(filtered[1:2], built[1:2])
  expect_setequal(as.character(filtered[[3]]$label), c("NA (4, 50.0%)", "NA (8, 100.0%)"))
})

test_that("plt_sankey keeps serialized SPSS missingness and valid labelled codes", {
  skip_if_not_installed("ggsankey")
  skip_if_not_installed("haven")

  data <- data.frame(
    a = haven::labelled_spss(c(1, 99, haven::tagged_na("a"), NA, 2, 1),
                            labels = c(No = 1, Yes = 2, Missing = 99), na_values = 99),
    b = haven::labelled(c(1, 1, 99, NA, 2, 2), labels = c(No = 1, Yes = 2, Valid = 99))
  )
  path <- withr::local_tempfile(fileext = ".rds")
  saveRDS(data, path)
  restored <- readRDS(path)
  reference <- data.frame(a = c(1, NA, NA, NA, 2, 1), b = c(1, 1, 99, NA, 2, 2))
  for (style in c("all", "name")) {
    plot <- sankey_plot(restored, show_text = style)
    expected <- sankey_plot(reference, show_text = style)
    expect_equal(ggplot2::ggplot_build(plot)$data,
                 ggplot2::ggplot_build(expected)$data)
  }
  expect_identical(restored, data)
})

test_that("plt_sankey does not retain unused payload in the returned plot", {
  skip_if_not_installed("ggsankey")
  skip_if_not_installed("ragg")
  full <- sankey_payload_plot(TRUE)
  selected <- sankey_payload_plot(FALSE)
  # Compare serialized plot sizes to include captured environments.
  files <- c(withr::local_tempfile(), withr::local_tempfile())
  saveRDS(full, files[1], compress = FALSE)
  saveRDS(selected, files[2], compress = FALSE)
  expect_lt(abs(diff(file.info(files)$size)), 50000)
  expect_equal(ggplot2::ggplot_build(full)$data, ggplot2::ggplot_build(selected)$data)
  capture <- function(plot) {
    pixels <- ragg::agg_capture(width = 650, height = 450, units = "px")
    on.exit(grDevices::dev.off())
    print(plot)
    pixels()
  }
  expect_identical(capture(full), capture(selected))
})

test_that("plt_sankey keeps identical category labels distinct across variables", {
  skip_if_not_installed("ggsankey")

  data <- data.frame(a = c("No", "Yes", "No", "Yes"),
                     b = c("No", "Yes", "Yes", "No"))
  plain <- sankey_plot(data, show_text = "name")
  counts <- sankey_plot(data, show_text = "all_wrap")
  plain_build <- ggplot2::ggplot_build(plain)
  counts_build <- ggplot2::ggplot_build(counts)
  nodes <- plain_build$data[[2]]
  expect_equal(nrow(nodes), 4L)
  expect_equal(nodes$ymax - nodes$ymin, rep(2, 4))
  expect_equal(length(unique(nodes$node)), 4L)
  expect_equal(table(as.character(plain_build$data[[3]]$label)),
               table(c("No", "Yes", "No", "Yes")))
  expect_identical(plain$data$node, counts$data$node)
  expect_identical(nodes$fill, counts_build$data[[2]]$fill)
})

test_that("plt_sankey labels follow custom node spacing", {
  skip_if_not_installed("ggsankey")

  for (space in list(NULL, 0, 2)) {
    plot <- sankey_plot(node_args = list(space = space, width = 0.7))
    built <- ggplot2::ggplot_build(plot)
    nodes <- built$data[[2]]
    labels <- built$data[[3]]
    node_labels <- plot$data$label[match(nodes$node, plot$data$node)]
    index <- match(paste(labels$x, labels$label), paste(nodes$x, node_labels))
    expect_false(anyNA(index))
    expect_equal(labels$y, (nodes$ymin[index] + nodes$ymax[index]) / 2)
  }
})

test_that("plt_sankey exposes grouped styling and rejects legacy arguments", {
  skip_if_not_installed("ggsankey")

  defaults <- formals(plt_sankey)
  expect_identical(eval(defaults$flow_args),
                   list(alpha = 0.6, fill = "grey", color = "grey80", smooth = 8))
  expect_identical(eval(defaults$node_args),
                   list(width = 0.4, space = NULL, color = NA, linewidth = NULL))
  expect_identical(eval(defaults$label_args),
                   list(size = 3, lineheight = 1.2, hjust = 0.5, color = "black", box = TRUE,
                        fill = "white", alpha = 1, min_pct = 0, pct_accuracy = 0.1))
  expect_identical(tail(names(defaults), 1), "save")
  for (arg in c("width", "space", "alpha", "label_size", "label_hjust")) {
    expect_error(do.call(sankey_plot, stats::setNames(list(0.5), arg)),
                 "unused argument")
  }
})

test_that("plt_sankey grouped styles reach the rendered layers", {
  skip_if_not_installed("ggsankey")

  plot <- sankey_plot(
    flow_args = list(alpha = 0.25, fill = "red", color = "blue", smooth = 3),
    node_args = list(width = 0.6, space = 0, color = "black", linewidth = 0.8),
    label_args = list(size = 4, hjust = 0, color = "navy", box = FALSE, alpha = 0.7)
  )
  built <- ggplot2::ggplot_build(plot)$data
  expect_identical(unique(built[[1]]$fill), "red")
  expect_identical(unique(built[[1]]$colour), "blue")
  expect_equal(unique(built[[1]]$alpha), 0.25)
  expect_equal(as.numeric(built[[2]]$xmax - built[[2]]$xmin), rep(0.6, nrow(built[[2]])))
  expect_identical(unique(built[[2]]$colour), "black")
  expect_equal(unique(built[[2]]$linewidth), 0.8)
  expect_s3_class(plot$layers[[3]]$geom, "GeomText")
  expect_equal(unique(built[[3]]$size), 4)
  expect_equal(unique(built[[3]]$hjust), 0)
  expect_identical(unique(built[[3]]$colour), "navy")
  expect_equal(unique(built[[3]]$alpha), 0.7)
  # get_labs() exists only from ggplot2 4.0; 3.5.0 keeps labels in `$labels`.
  labels <- if (exists("get_labs", envir = asNamespace("ggplot2"), inherits = FALSE)) {
    ggplot2::get_labs(plot)
  } else {
    plot$labels
  }
  expect_null(labels$y)
})

test_that("plt_sankey controls multiline spacing for boxed and plain labels", {
  skip_if_not_installed("ggsankey")

  for (box in c(TRUE, FALSE)) {
    baseline <- ggplot2::ggplot_build(sankey_plot(
      show_text = "all_wrap", label_args = list(box = box)))$data
    compact <- ggplot2::ggplot_build(sankey_plot(
      show_text = "all_wrap", label_args = list(box = box, lineheight = 0.8)))$data
    expect_equal(unique(baseline[[3]]$lineheight), 1.2)
    expect_equal(unique(compact[[3]]$lineheight), 0.8)
    expect_equal(compact[1:2], baseline[1:2])
    fields <- setdiff(names(baseline[[3]]), "lineheight")
    expect_equal(compact[[3]][fields], baseline[[3]][fields])
  }
  for (bad in list(0, -1, NA_real_, Inf, "1", c(1, 2), NULL)) {
    expect_error(sankey_plot(label_args = list(lineheight = bad)),
                 "lineheight.*positive and finite")
  }
})

test_that("plt_sankey hides labels without changing nodes or flows", {
  skip_if_not_installed("ggsankey")

  visible <- ggplot2::ggplot_build(sankey_plot())
  filtered <- ggplot2::ggplot_build(sankey_plot(label_args = list(min_pct = 0.5)))
  hidden <- ggplot2::ggplot_build(sankey_plot(show_text = "none"))
  expect_equal(nrow(filtered$data[[3]]), 4L)
  expect_length(hidden$data, 2L)
  expect_equal(filtered$data[1:2], visible$data[1:2])
  for (i in 1:2) {
    cols <- setdiff(names(visible$data[[i]]), "label")
    expect_equal(hidden$data[[i]][cols], visible$data[[i]][cols])
  }
  thirds <- data.frame(a = c("a", "b", "b"), b = c("x", "x", "y"))
  labels <- ggplot2::ggplot_build(sankey_plot(thirds,
    label_args = list(pct_accuracy = 1)))$data[[3]]$label
  expect_true(any(grepl("33%", labels, fixed = TRUE)))
})

test_that("plt_sankey validates grouped arguments before rendering", {
  skip_if_not_installed("ggsankey")

  for (arg in c("flow_args", "node_args", "label_args")) {
    for (bad in list(1, list(1), list(unknown = 1),
                    structure(list(1, 2), names = c("alpha", "alpha")))) {
      expect_error(do.call(sankey_plot, stats::setNames(list(bad), arg)), arg)
    }
  }
  expect_error(sankey_plot(flow_args = list(alpha = 2)), "alpha")
  expect_error(sankey_plot(flow_args = list(smooth = 0)), "smooth")
  expect_error(sankey_plot(flow_args = list(fill = "not-a-colour")), "fill")
  expect_error(sankey_plot(node_args = list(width = 0)), "width")
  expect_error(sankey_plot(node_args = list(space = -1)), "space")
  expect_error(sankey_plot(node_args = list(linewidth = Inf)), "linewidth")
  expect_error(sankey_plot(label_args = list(size = 0)), "size")
  expect_error(sankey_plot(label_args = list(hjust = NA)), "hjust")
  expect_error(sankey_plot(label_args = list(alpha = -1)), "alpha")
  expect_error(sankey_plot(label_args = list(box = NA)), "box")
  expect_error(sankey_plot(label_args = list(min_pct = 1.1)), "min_pct")
  expect_error(sankey_plot(label_args = list(pct_accuracy = 0)), "pct_accuracy")
  expect_error(sankey_plot(base_size = 0), "base_size")
  expect_error(sankey_plot(reverse_levels = NA), "reverse_levels")
  default <- ggplot2::ggplot_build(sankey_plot())$data
  empty <- ggplot2::ggplot_build(sankey_plot(
    flow_args = list(), node_args = list(), label_args = list()))$data
  expect_equal(empty, default)
})

test_that("plt_sankey applies custom themes and saves the final plot", {
  skip_if_not_installed("ggsankey")

  theme <- ggplot2::theme_minimal(base_size = 17)
  plot <- sankey_plot(theme_use = theme, base_size = 9)
  expect_equal(plot$theme$text$size, 17)
  expect_equal(sankey_plot(base_size = 19)$theme$text$size, 19)
  for (bad in list(1, list("file"), list(plot = "file"),
                  list(filename = "a", filename = "b"))) {
    expect_error(sankey_plot(save = bad), "save")
  }
  directory <- withr::local_tempdir()
  expect_s3_class(sankey_plot(save = NULL), "ggplot")
  expect_s3_class(sankey_plot(save = list()), "ggplot")
  expect_length(list.files(directory), 0L)
  skip_if_not_installed("RegR")
  path <- file.path(directory, "sankey")
  saved <- sankey_plot(theme_use = theme,
    save = list(filename = path, width = 6, height = 4))
  expect_true(file.exists(paste0(path, ".pdf")))
  expect_gt(file.info(paste0(path, ".pdf"))$size, 0)
  expect_equal(ggplot2::ggplot_build(saved)$data, ggplot2::ggplot_build(plot)$data)
  expect_error(sankey_plot(save = list(filename = paste0(path, ".png"))), "PDF|pdf")
  expect_error(sankey_plot(save = list(filename = path, width = 0)), "width")
  expect_error(sankey_plot(save = list(width = 6)), "filename")
})

test_that("plt_sankey saves at the page its variables and levels are laid out for", {
  skip_if_not_installed("ggsankey")
  skip_if_not_installed("RegR")
  withr::local_pdf(withr::local_tempfile(fileext = ".pdf"))
  f <- withr::local_tempfile(fileext = ".pdf")
  # Older RegR builds write to stdout; current builds emit cli messages.
  out <- utils::capture.output(
    cli_out <- cli::cli_fmt(p <- sankey_plot(save = list(filename = f)))
  )
  expect_saved_at_plot_size(c(out, cli_out), p)
  expect_true(file.exists(f))
  expect_gt(file.info(f)$size, 0)
})

test_that("Sankey nodes retain nearby numeric identities and numeric order", {
  for (values in list(c(1, 1 + .Machine$double.eps), c(-1, -1 - .Machine$double.eps))) {
    d <- data.frame(a = values, b = c("x", "y"))
    p <- suppressMessages(sankey_plot(d, vars = c("a", "b"), show_text = "none", reverse_levels = FALSE))
    nodes <- unique(p$data[as.character(p$data$x) == "a_label", c("node", "label")])
    expect_equal(nrow(nodes), 2L)
    expect_identical(grepl(" [(]1, 50(?:[.]0)?%[)]$", as.character(nodes$label), perl = TRUE), c(TRUE, TRUE))
    labels <- nodes$label[order(as.character(nodes$node))]
    expect_identical(sub(" [(].*", "", as.character(labels)), sprintf("%.17g", sort(values)))
  }
})

test_that("shared plotting labels distinguish typed category identities", {
  values <- list(as.Date(c(1, 1.5), origin = "1970-01-01"),
    as.difftime(c(1, 1 + .Machine$double.eps), units = "secs"),
    as.POSIXct(c(1636263000, 1636266600), origin = "1970-01-01", tz = "America/New_York"),
    complex(real = 1, imaginary = c(1, 1 + .Machine$double.eps)),
    I(c(1, 1 + .Machine$double.eps)))
  for (value in values) {
    d <- data.frame(a = value, b = c("x", "y"))
    p <- suppressMessages(sankey_plot(d, vars = c("a", "b"), show_text = "none", reverse_levels = FALSE))
    nodes <- unique(p$data[as.character(p$data$x) == "a_label", c("node", "label")])
    expect_equal(nrow(nodes), 2L)
    expect_true(all(grepl(" [(]1, 50(?:[.]0)?%[)]$", as.character(nodes$label), perl = TRUE)))
    dumbbell <- PlotDumbbell(data.frame(start = 1:2, end = 3:4, category = value), sort_by = "none", legend_pos = "none")
    expect_identical(as.integer(dumbbell$data$category), 1:2)
    expect_equal(as.numeric(ggplot2::layer_data(dumbbell)$y), 1:2)
    expect_identical(d$a, value)
  }
  ordinary <- as.Date(c(1, 2), origin = "1970-01-01")
  expect_identical(.butterfly_category_labels(ordinary), ordinary)
  ordinary <- I(c(1, 2))
  expect_identical(.butterfly_category_labels(ordinary), ordinary)
})

test_that("Sankey node counts distinguish observed missing labels and true missing rows", {
  skip_if_not_installed("ggsankey")
  value <- structure(c(1L, 2L, 2L, NA_integer_),
    levels = c("yes", NA_character_), class = "factor")
  d <- data.frame(A = value, B = c("x", "x", "y", "z"))
  before <- d
  p <- suppressMessages(sankey_plot(d, vars = c("A", "B"), show_text = "none", reverse_levels = FALSE))
  rows <- p$data[as.character(p$data$x) == "A_label", ]
  expect_length(unique(rows$node), 3L)
  expect_identical(as.integer(rows$node), c(1L, 2L, 2L, 3L))
  expect_identical(sub(",.*", "", as.character(rows$label[c(1L, 2L, 4L)])),
                   c("yes (1", "NA (2", "NA (1"))
  expect_identical(d, before)
})

test_that("Sankey stages reshape without incompatible factor attribute warnings", {
  skip_if_not_installed("ggsankey")
  d <- sankey_data()
  withr::local_options(lifecycle_verbosity = "quiet")
  expect_no_warning(p <- suppressMessages(plt_sankey(d, vars = names(d),
    theme_use = ggplot2::theme_minimal(), show_text = "none")))
  expect_identical(levels(p$data$x), paste0(names(d), "_label"))
  expect_true(is.factor(p$data$node))
  expect_type(p$data$next_node, "character")
  expect_equal(nrow(p$data), nrow(d) * ncol(d))
  expect_true(all(as.character(p$data$next_node[p$data$x == "sex_label"]) ==
    as.character(p$data$node[p$data$x == "stage_label"])))
  expect_no_warning(cat <- suppressMessages(plt_cat(d, names(d), type = "sankey")))
  expect_equal(sum(cat$data$value[cat$data$x == "sex"]), nrow(d))
})

test_that("Sankey sizing reuses counted levels including unused and missing codes", {
  skip_if_not_installed("ggsankey")
  withr::local_options(lifecycle_verbosity = "quiet")
  d <- data.frame(first = factor(c(letters[1:12], NA), levels = c(letters[1:13], NA), exclude = NULL),
    second = factor(rep(c("A", "B"), length.out = 13L)))
  fn <- plt_sankey
  env <- new.env(parent = environment(fn))
  extra <- 0L
  dimensions <- NULL
  env$factor <- function(x, ...) {
    if (is.factor(x) && length(x) == nrow(d)) extra <<- extra + 1L
    base::factor(x, ...)
  }
  env$.save_sized <- function(plot, save, size, ...) {
    dimensions <<- size
    plot
  }
  environment(fn) <- env
  fn(d, c("first", "second"), show_text = "none")
  expect_identical(extra, 0L)
  expect_identical(dimensions, c(4, 6))
})

test_that("Sankey count and name labels do not format percentages", {
  skip_if_not_installed("ggsankey")
  withr::local_options(lifecycle_verbosity = "quiet")
  count <- 0L
  original <- scales::percent
  local_mocked_bindings(percent = function(...) {
    count <<- count + 1L
    original(...)
  }, .package = "scales")
  d <- data.frame(first = c("a", "a", "b"), second = c("x", "y", "x"))
  for (mode in c("n", "name")) {
    p <- plt_sankey(d, names(d), show_text = mode)
    expect_identical(count, 0L)
    expect_true((if (mode == "n") "a (2)" else "a") %in% levels(p$data$label))
  }
  p <- plt_sankey(d, names(d), show_text = "pct")
  expect_identical(count, 2L)
  expect_true("a (66.7%)" %in% levels(p$data$label))
})

test_that("Sankey reshaping does not round-trip stage node factors", {
  skip_if_not_installed("ggsankey")
  withr::local_options(lifecycle_verbosity = "quiet")
  format <- with_test_bindings(plt_sankey, lapply = function(X, FUN, ...) {
    if (is.data.frame(X) && ncol(X) == 3L && all(vapply(X, is.factor, logical(1)))) {
      stop("converted stage node factors")
    }
    base::lapply(X, FUN, ...)
  })
  data <- sankey_data()
  original <- suppressMessages(plt_sankey(data, names(data), show_text = "none"))
  result <- suppressMessages(format(data, names(data), show_text = "none"))
  expect_identical(result$data, original$data)
  expect_identical(levels(result$data$node), levels(original$data$node))
})

test_that("Sankey categories diagnose packed matrices by column name", {
  skip_if_not_installed("ggsankey")
  data <- data.frame(stage = letters[1:4], unused = seq_len(4))
  data$matrix_stage <- matrix(seq_len(8), nrow = 4L)
  expect_error(plt_sankey(data, c("stage", "matrix_stage")), "matrix_stage.*one-dimensional")
  expect_no_error(suppressMessages(sankey_plot(data, c("stage", "unused"), show_text = "none")))
})

test_that("Sankey label positions build nodes without flow polygons", {
  skip_if_not_installed("ggsankey")
  build <- ggplot2::ggplot_build
  layer_counts <- integer()
  testthat::local_mocked_bindings(.save_sized = function(p, ...) p, .package = "UtilsR")
  testthat::local_mocked_bindings(ggplot_build = function(plot, ...) {
    layer_counts <<- c(layer_counts, length(plot$layers))
    build(plot, ...)
  }, .package = "ggplot2")
  data <- sankey_data()
  data$sex[1L] <- NA
  plot <- suppressMessages(sankey_plot(data))
  expect_identical(layer_counts, 1L)
  expect_length(plot$layers, 3L)
  actual <- build(plot)$data
  expect_equal(sort(actual[[3L]]$y), sort((actual[[2L]]$ymin + actual[[2L]]$ymax) / 2))
})

test_that("Sankey stage reshaping keeps exact successor rows", {
  skip_if_not_installed("ggsankey")
  withr::local_options(lifecycle_verbosity = "quiet")
  vars <- c("sex", "stage", "grade")
  data <- sankey_data()
  data <- data[rep(seq_len(nrow(data)), 50L), ]
  data$sex[2L] <- NA
  original <- ggsankey::make_long
  testthat::local_mocked_bindings(make_long = function(...) stop("grouped once per observation"),
                                .package = "ggsankey")
  for (order in list(vars, rev(vars))) {
    plot <- suppressMessages(plt_sankey(data, order, show_text = "none"))
    long <- plot$data
    label_vars <- paste0(order, "_label")
    wide <- setNames(lapply(label_vars, function(v) as.character(long$node[long$x == v])), label_vars)
    reference <- original(as.data.frame(wide), dplyr::all_of(label_vars))
    expect_identical(long$x, reference$x)
    expect_identical(long$next_x, reference$next_x)
    expect_identical(as.character(long$node), reference$node)
    expect_identical(long$next_node, reference$next_node)
  }
})

test_that("filtered Sankey labels skip the position build", {
  skip_if_not_installed("ggsankey")
  data <- data.frame(a = c("A", "A", "B", "B"), b = c("X", "Y", "X", "Y"))
  build <- ggplot2::ggplot_build
  testthat::local_mocked_bindings(.save_sized = function(p, ...) p, .package = "UtilsR")
  testthat::local_mocked_bindings(ggplot_build = function(...) stop("built positions for filtered labels"),
                                .package = "ggplot2")
  p <- suppressMessages(sankey_plot(data, label_args = list(min_pct = 1)))
  expect_length(p$layers, 2L)
  expect_true(all(grepl("50", as.character(p$data$label), fixed = TRUE)))
  expect_equal(nrow(build(p)$data[[2L]]), 4L)
})

test_that("Sankey label stages use the node index", {
  skip_if_not_installed("ggsankey")
  withr::local_options(lifecycle_verbosity = "quiet")
  d <- data.frame(first = rep(c("a", "b"), 60L), second = rep(c("a", "c"), 60L),
    third = rep(c("b", "c"), 60L))
  fn <- plt_sankey
  env <- new.env(parent = environment(fn))
  long_scan <- 0L
  env$match <- function(x, table, ...) {
    if (length(table) == nrow(d) * 3L && all(grepl("^\\.sankey_", table))) {
      long_scan <<- long_scan + 1L
    }
    base::match(x, table, ...)
  }
  environment(fn) <- env
  p <- fn(d, vars = names(d), show_text = "name")
  labels <- p$layers[[3L]]$data
  expect_identical(long_scan, 0L)
  expect_identical(as.character(labels$x), rep(levels(p$data$x), each = 2L))
  expect_setequal(labels$label, c("a", "b", "c"))
})

test_that("Sankey projects selected data.table columns without copying unused data", {
  skip_if_not_installed("data.table")
  skip_if_not_installed("ggsankey")
  withr::local_options(lifecycle_verbosity = "quiet")
  d <- sankey_data()
  x <- data.table::as.data.table(d)
  x$payload <- lapply(seq_len(nrow(x)), function(i) raw(1000L))
  fn <- plt_sankey
  env <- new.env(parent = environment(fn))
  env$as.data.frame <- function(x, ...) {
    if (inherits(x, "data.table") && "payload" %in% names(x)) stop("copied unused table columns")
    base::as.data.frame(x, ...)
  }
  environment(fn) <- env
  before <- data.table::copy(x)
  reference <- suppressMessages(plt_sankey(d, vars = names(d), show_text = "name"))
  result <- suppressMessages(fn(x, vars = names(d), show_text = "name"))
  expect_identical(result$data, reference$data)
  expect_identical(x, before)
})

test_that("Sankey reversal preserves explicit NA and missing rows", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(s = structure(c(1L, 2L, NA_integer_, 1L, 2L),
    levels = c("a", NA_character_), class = "factor"), t = letters[1:5])
  for (reverse in c(FALSE, TRUE)) {
    p <- sankey_plot(d, reverse_levels = reverse, show_text = "n")
    rows <- p$data[p$data$x == levels(p$data$x)[1L], ]
    expect_identical(sort(as.integer(table(rows$node)[table(rows$node) > 0L])), c(1L, 2L, 2L))
    labels <- as.character(rows$label[!duplicated(rows$node)])
    expect_true(all(c("a (2)", "NA (2)", "NA (1)") %in% labels))
  }
})

test_that("Sankey stages retain distinct month components in Period vectors", {
  skip_if_not_installed("lubridate")
  skip_if_not_installed("ggsankey")
  months <- lubridate::period(months = c(1L, 2L, 3L))
  d <- tibble::tibble(period = months, stage = c("A", "B", "C"))
  result <- sankey_plot(d, reverse_levels = FALSE, show_text = "name")
  rows <- result$data[result$data$x == "period_label", ]
  expect_identical(as.character(rows$label), as.character(months))
  expect_length(unique(rows$node), 3L)
})

test_that("Sankey stage factors use the existing positions", {
  fn <- .sankey_path_rows
  env <- new.env(parent = environment(fn))
  env$factor <- function(...) stop("re-encoded stage names")
  environment(fn) <- env
  d <- data.frame(A = c("x", NA, "z"), B = c("a", "b", NA), C = c("u", "v", "w"))
  for (input in list(d, d[0, ])) {
    rows <- fn(input, c("C", "A", "B"))
    stages <- if (nrow(input)) c("C", "A", "B") else character()
    expect_identical(rows$x, factor(rep(c("C", "A", "B"), nrow(input)), levels = stages))
    expect_identical(rows$next_x, factor(rep(c("A", "B", NA), nrow(input)), levels = stages))
    expect_identical(rows$next_node, as.vector(rbind(input$A, input$B, rep(NA_character_, nrow(input)))))
  }
})

test_that("Sankey labels reuse node codes with repeated captions", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = rep(c("same", "A"), each = 120L),
    b = rep(c("same", "B", NA), 80L))
  fn <- plt_sankey
  env <- new.env(parent = environment(fn))
  env$as.character <- function(x, ...) {
    if (is.factor(x) && length(x) > 100L && any(startsWith(levels(x), ".sankey_"))) {
      stop("expanded all node keys")
    }
    base::as.character(x, ...)
  }
  environment(fn) <- env
  args <- list(data = d, vars = c("a", "b"), show_text = "name", label_args = list(min_pct = 1))
  withr::local_options(lifecycle_verbosity = "quiet")
  p <- suppressMessages(do.call(fn, args))
  b <- replace(d$b, is.na(d$b), "NA")
  expect_identical(as.character(p$data$label), as.vector(rbind(d$a, b)))
  expect_identical(levels(p$data$label), c("same", "A", "B", "NA"))
})

test_that("Sankey tallies distinguish explicit and missing codes in one pass", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = structure(rep(c(1L, 2L, NA_integer_, 1L), 100L),
    levels = c("observed", NA_character_, "unused"), class = "factor"),
    b = rep(c("red", "blue"), 200L))
  expected <- suppressMessages(plt_sankey(d, c("a", "b"), show_text = "none", theme_use = ggplot2::theme_void()))
  fn <- plt_sankey
  env <- new.env(parent = environment(fn))
  env$is.na <- function(x) {
    if (is.integer(x) && length(x) == nrow(d))
      stop("rescanned Sankey stage codes for missing values")
    base::is.na(x)
  }
  environment(fn) <- env
  actual <- suppressMessages(fn(d, c("a", "b"), show_text = "none", theme_use = ggplot2::theme_void()))
  expect_identical(actual$data, expected$data)
  expect_equal(sort(as.integer(table(actual$data$node[actual$data$x == "a_label"]))),
               c(0L, 0L, 100L, 100L, 200L))
})

test_that("Sankey fill mappings use prepared node factors", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = c("x", "y", "x", NA), b = c("x", "y", "y", "x"))
  p <- suppressMessages(plt_sankey(d, names(d), show_text = "name", theme_use = ggplot2::theme_void()))
  expect_identical(rlang::eval_tidy(p$mapping$fill, data = p$data), p$data$node)
  expect_identical(rlang::get_expr(p$mapping$fill), quote(.data[["node"]]))
  restored <- p
  restored$mapping$fill <- ggplot2::aes(fill = factor(.data[["node"]]))$fill
  expect_identical(ggplot2::ggplot_build(p)$data, ggplot2::ggplot_build(restored)$data)
})

test_that("Sankey label layers reuse stage and caption positions", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = c("same", "same", "rare", "same"),
                  b = c("same", "other", NA, "other"),
                  c = c("same", "rare", "same", "same"))
  draw <- function(fn) suppressMessages(fn(d, c("c", "b", "a"), show_text = "name",
    label_args = list(min_pct = .5), theme_use = ggplot2::theme_void()))
  expected <- draw(plt_sankey)
  fn <- plt_sankey
  env <- new.env(parent = environment(fn))
  env$factor <- function(x, ...) {
    if (identical(substitute(x), quote(unname(node_stages[ids])))) {
      stop("re-encoded displayed stage names")
    }
    base::factor(x, ...)
  }
  environment(fn) <- env
  actual <- draw(fn)
  expect_identical(actual$layers[[3L]]$data, expected$layers[[3L]]$data)
  expect_identical(levels(actual$layers[[3L]]$data$x), paste0(c("c", "b", "a"), "_label"))
  expect_setequal(actual$layers[[3L]]$data$label, c("same", "other"))
})

test_that("Sankey stages reuse default ramp constructors across the palette cycle", {
  skip_if_not_installed("ggsankey")
  d <- as.data.frame(setNames(lapply(1:8, function(i) rep(letters[seq_len(i)], length.out = 8L)),
                            paste0("stage", 1:8)))
  draw <- function(fn) suppressMessages(fn(d, names(d), show_text = "none",
                                           theme_use = ggplot2::theme_void()))
  expected <- draw(plt_sankey)
  fn <- plt_sankey
  env <- new.env(parent = environment(fn))
  used <- character()
  env$pal_get <- function(palette, ...) {
    if (palette %in% used) stop("rebuilt a repeated stage colour ramp")
    used <<- c(used, palette)
    pal_get(palette, ...)
  }
  environment(fn) <- env
  out <- draw(fn)
  expect_length(used, 6L)
  expect_identical(out$data, expected$data)
  expect_identical(out$scales$get_scales("fill")$palette(length(levels(out$data$node))),
    expected$scales$get_scales("fill")$palette(length(levels(expected$data$node))))
})

test_that("Sankey node counts ignore unused factor tally bins", {
  withr::local_options(lifecycle_verbosity = "quiet")
  d <- data.frame(a = structure(c(1L, 2L, 3L, NA_integer_, 1L),
    levels = c("x", NA, "z", paste0("unused", 1:25000)), class = "factor"),
    b = factor(c("n", "m", "m", "n", "m")))
  expected <- suppressMessages(plt_sankey(d, c("a", "b"), reverse_levels = TRUE))
  fn <- plt_sankey
  env <- new.env(parent = environment(fn))
  env$tabulate <- function(bin, nbins) {
    if (nbins > nrow(d)) stop("allocated Sankey tally bins for unused levels")
    base::tabulate(bin, nbins)
  }
  environment(fn) <- env
  result <- suppressMessages(fn(d, c("a", "b"), reverse_levels = TRUE))
  expect_identical(result$data, expected$data)
})

test_that("Sankey successors reuse the final stage mask", {
  local_mocked_bindings(lead = function(...) stop("shifted all Sankey labels"), .package = "dplyr")
  d <- data.frame(A = c("a", NA), B = c("b", "c"), C = c(NA, "d"))
  out <- .sankey_path_rows(d, c("C", "A", "B"))
  expect_identical(out$next_node, c("a", "b", NA, NA, "c", NA))
  expect_identical(as.integer(out$next_x), c(2L, 3L, NA, 2L, 3L, NA))
  expect_identical(.sankey_path_rows(d[0, ], names(d))$next_node, character())
})

test_that("Sankey caption factors reuse node code mappings", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = rep(c("A", "same", NA_character_), 60L),
    b = rep(c("B", "same", NA_character_), 60L))
  args <- list(data = d, vars = c("a", "b"), show_text = "name",
    label_args = list(min_pct = 1))
  withr::local_options(lifecycle_verbosity = "quiet")
  expected <- suppressMessages(do.call(plt_sankey, args))
  fn <- plt_sankey
  env <- new.env(parent = environment(fn))
  env$factor <- function(x, ...) {
    if (is.character(x) && length(x) == 2L * nrow(d) && !any(startsWith(x, ".sankey_"), na.rm = TRUE))
      stop("built captions for every Sankey row")
    base::factor(x, ...)
  }
  environment(fn) <- env
  expect_identical(suppressMessages(do.call(fn, args))$data, expected$data)
})

test_that("Sankey successor stages repeat one compact template", {
  d <- data.frame(a = rep(c("x", "y"), 50L), b = "next", c = "last")
  fn <- .sankey_path_rows
  env <- new.env(parent = environment(fn))
  env[["+"]] <- function(e1, e2) {
    if (identical(substitute(e1), quote(stage))) stop("incremented all Sankey stage rows")
    base::"+"(e1, e2)
  }
  environment(fn) <- env
  expect_identical(fn(d, names(d)), .sankey_path_rows(d, names(d)))
  expect_identical(fn(d[0L, ], names(d)), .sankey_path_rows(d[0L, ], names(d)))
  expect_identical(fn(d["a"], "a"), .sankey_path_rows(d["a"], "a"))
})

test_that("visible Sankey labels keep the complete layout rows", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = c("I", "II", "I"), b = c("III", "I", "I"))
  fn <- plt_sankey
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, i, ...) {
    if (is.data.frame(x) && "label" %in% names(x) &&
        identical(substitute(i), quote(keep)) && all(i)) stop("copied complete Sankey label rows")
    base::"["(x, i, ...)
  }
  environment(fn) <- env
  draw <- function(f, threshold) suppressMessages(f(d, c("a", "b"), show_text = "name",
    label_args = list(min_pct = threshold), theme_use = ggplot2::theme_void()))
  for (threshold in c(0, .5)) {
    expect_identical(draw(fn, threshold)$layers[[3L]]$data,
      draw(plt_sankey, threshold)$layers[[3L]]$data)
  }
})

test_that("Sankey terminal rows use fixed successor positions", {
  d <- data.frame(a = rep(c("one", NA), 20L), b = rep(c("two", "three"), each = 20L),
    c = rep(letters[1:4], 10L))
  fn <- .sankey_path_rows
  env <- new.env(parent = environment(fn))
  env[["=="]] <- function(e1, e2) {
    if (identical(substitute(e1), quote(stage))) stop("compared every Sankey stage position to the terminal level")
    base::"=="(e1, e2)
  }
  environment(fn) <- env
  actual <- fn(d, names(d))
  expect_identical(actual, .sankey_path_rows(d, names(d)))
  expect_identical(which(is.na(actual$next_x)), seq.int(3L, 120L, by = 3L))
  expect_identical(fn(d[0L, ], names(d)), .sankey_path_rows(d[0L, ], names(d)))
})

test_that("complete Sankey stages keep their existing membership codes", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = factor(rep(c("a", "b"), 18L)),
    b = factor(rep(c("I", "II", "III"), 12L)))
  fn <- plt_sankey
  env <- new.env(parent = environment(fn))
  env$match <- function(x, table, ...) {
    if (identical(substitute(x), quote(codes)) && identical(substitute(table), quote(observed)))
      stop("rematched complete Sankey stage codes")
    base::match(x, table, ...)
  }
  environment(fn) <- env
  draw <- function(f, reverse) suppressMessages(f(d, names(d), show_text = "name",
    reverse_levels = reverse, theme_use = ggplot2::theme_void()))
  for (reverse in c(FALSE, TRUE)) {
    expected <- draw(plt_sankey, reverse)
    actual <- draw(fn, reverse)
    expect_identical(actual$data, expected$data)
    expect_identical(actual$layers[[3L]]$data, expected$layers[[3L]]$data)
  }
  expect_identical(as.character(draw(fn, FALSE)$data$node[1:4]),
    c(".sankey_1_1", ".sankey_2_1", ".sankey_1_2", ".sankey_2_2"))
})

test_that("Sankey node paths drop matrix dimensions without character coercion", {
  d <- data.frame(a = factor(c("A", NA, "B")), b = c("", "two", "two"), c = ordered(c("x", "x", "y")))
  fn <- with_test_bindings(.sankey_path_rows, as.character = function(x, ...) {
    if (is.matrix(x)) stop("coerced the complete Sankey node matrix to character")
    base::as.character(x, ...)
  })
  for (data in list(d, d[0L, ])) for (stages in list(names(d), "a", character())) {
    expect_identical(fn(data, stages), .sankey_path_rows(data, stages))
  }
})

test_that("dense Sankey stages reuse code positions with distinct missing observations", {
  skip_if_not_installed("ggsankey")
  x <- structure(rep(c(1L, 2L, 1L, 4L), 4L),
    levels = c("one", NA_character_, "unused", "two"), class = "factor")
  d <- data.frame(a = x, b = factor(rep(c("A", "B"), 8L)))
  fn <- with_test_bindings(plt_sankey, match = function(x, table, ...) {
    if (identical(substitute(x), quote(codes)) && identical(substitute(table), quote(observed)) && !anyNA(x))
      stop("rematched complete Sankey stage observations to their original codes")
    base::match(x, table, ...)
  })
  draw <- function(f, rev) suppressMessages(f(d, c("a", "b"), show_text = "none",
    reverse_levels = rev, theme_use = ggplot2::theme_minimal())[["data"]])
  for (rev in c(TRUE, FALSE)) {
    out <- draw(fn, rev)
    expect_identical(out, draw(plt_sankey, rev))
    expect_identical(length(unique(out[["node"]][seq(1L, 8L, by = 2L)])), 3L)
  }
  d[["a"]][3L] <- NA
  expect_identical(draw(fn, TRUE), draw(plt_sankey, TRUE))
})

test_that("Sankey unique node captions retain their original indices", {
  skip_if_not_installed("ggsankey")
  withr::local_options(lifecycle_verbosity = "quiet")
  d <- data.frame(first = c("a", "b", "a", "c"), next_step = c("I", "II", "I", "III"))
  f <- with_test_bindings(plt_sankey, match = function(x, table, ...) {
    if (identical(substitute(x), quote(node_labels)) && !anyDuplicated(x))
      stop("rematched unique Sankey node captions")
    base::match(x, table, ...)
  })
  draw <- function(fn) suppressMessages(fn(d, names(d), palette = "red", show_text = "name"))$data
  expect_identical(draw(f), draw(plt_sankey))
  d$next_step <- d$first
  expect_identical(draw(f), draw(plt_sankey))
})

test_that("complete Sankey stages retain their original level names", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = factor(rep(c("A", "B", "C"), 4L)),
    b = ordered(rep(c("I", "II", "III"), 4L)))
  fn <- with_test_bindings(plt_sankey, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(levels(value))) &&
        identical(substitute(i), quote(observed)) && !is.unsorted(i))
      stop("sliced a complete Sankey caption dictionary")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  run <- function(f) suppressMessages(f(d, names(d), palette = "red", show_text = "none",
    reverse_levels = FALSE, theme_use = ggplot2::theme_minimal()))$data
  expect_identical(run(fn), run(plt_sankey))
})

test_that("zero threshold Sankey labels skip repeated share lookup", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = rep(c("A", "B"), 8L), b = rep(c("I", "II", "II", "III"), 4L))
  fn <- with_test_bindings(plt_sankey, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(node_pct)) && identical(substitute(i), quote(positions)))
      stop("looked up share values for an unrestricted Sankey label")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  })
  run <- function(f) suppressMessages(f(d, names(d), palette = "red", show_text = "name",
    label_args = list(min_pct = 0), theme_use = ggplot2::theme_minimal()))$layers[[3L]]$data
  expect_identical(run(fn), run(plt_sankey))
})

test_that("Sankey captions reuse their node codes when all labels are distinct", {
  skip_if_not_installed("ggsankey")
  withr::local_options(lifecycle_verbosity = "quiet")
  d <- data.frame(a = rep(c("left A", "left B"), each = 40L),
                  b = rep(c("right A", "right B"), times = 40L))
  fn <- with_test_bindings(plt_sankey, `[` = function(x, i, ...) {
    if (identical(substitute(x), quote(caption_codes)))
      stop("gathered identity caption codes for Sankey nodes")
    base::`[`(x, i, ...)
  })
  p <- suppressMessages(fn(d, vars = c("a", "b"), show_text = "name", label_args = list(min_pct = 1)))
  expect_identical(as.character(p$data$label), as.vector(rbind(d$a, d$b)))
  expect_identical(as.integer(p$data$label), as.integer(p$data$node))
})

test_that("built Sankey labels use native node codes with matching levels", {
  skip_if_not_installed("ggsankey")
  withr::local_options(lifecycle_verbosity = "quiet")
  d <- data.frame(a = factor(rep(c("a", "b"), 6L), levels = c("unused", "b", "a")),
                  b = rep(c("b", "other", NA), each = 4L))
  fn <- with_test_bindings(plt_sankey, as.character = function(x, ...) {
    if (identical(substitute(x), quote(label_data$node)) && is.factor(x))
      stop("converted aligned built Sankey node labels to text")
    base::as.character(x, ...)
  })
  run <- function(f, rev) suppressMessages(f(d, vars = c("a", "b"), show_text = "n",
      reverse_levels = rev))$layers[[3L]]$data
  for (rev in c(FALSE, TRUE)) expect_identical(run(fn, rev), run(plt_sankey, rev))
})

test_that("adjacent Sankey nodes are laid out without row successor indexes", {
  d <- data.frame(a = factor(c("a", "b", "c")), b = c("p", "", NA), c = c("x", "y", "z"))
  fn <- with_test_bindings(.sankey_path_rows, seq_along = function(x) {
    if (identical(substitute(x), quote(nodes))) stop("indexed every Sankey successor row")
    base::seq_along(x)
  })
  result <- fn(d, c("b", "a", "c"))
  expect_identical(result$next_node, c("a", "x", NA, "b", "y", NA, "c", "z", NA))
  expect_identical(fn(d, "a")$next_node, rep(NA_character_, 3L))
  expect_identical(fn(d[0L, ], names(d))$next_node, character())
})

test_that("equal Sankey proportions use one percentage formatting call", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = rep(letters[1:5], 5L), b = rep(LETTERS[1:5], each = 5L))
  percent <- scales::percent
  local_mocked_bindings(percent = function(x, ...) {
    if (length(x) > 1L && all(x == .2)) stop("formatted every equal Sankey proportion")
    percent(x, ...)
  }, .package = "scales")
  p <- suppressMessages(plt_sankey(d, names(d), show_text = "pct",
    label_args = list(pct_accuracy = .1), theme_use = ggplot2::theme_void()))
  expect_identical(levels(p$data$label), paste0(c(rev(letters[1:5]), rev(LETTERS[1:5])), " (20.0%)"))
})

test_that("uncontested Sankey stage names are used directly", {
  fn <- with_test_bindings(plt_sankey, "make.unique" = function(names, ...) {
    if (identical(names, c("a", "b", "a_label", "b_label"))) stop("unnecessary make.unique in plt_sankey")
    base::make.unique(names, ...)
  })
  d <- data.frame(a = c("yes", "no", "yes"), b = c("x", "x", "z"))
  p <- fn(d, theme_use = ggplot2::theme_void(), vars = c(a = "First", b = "Second"))
  expect_identical(levels(p$data$x), c("a_label", "b_label"))
  expect_identical(unname(p$scales$get_scales("x")$labels), c("First", "Second"))
  names(d)[2L] <- "a_label"
  expect_identical(fn(d, theme_use = ggplot2::theme_void(), vars = names(d))$data, plt_sankey(d, theme_use = ggplot2::theme_void(), vars = names(d))$data)
})

test_that("name-only Sankey captions keep complete labels", {
  fn <- with_test_bindings(plt_sankey, "sprintf" = function(fmt, ...) {
    if (identical(fmt, "%s") && !anyNA(list(...)[[1L]])) stop("unnecessary sprintf in plt_sankey")
    base::sprintf(fmt, ...)
  })
  d <- data.frame(a = factor(c("x", "y", "x")), b = factor(c("m", "n", "m")))
  expect_setequal(levels(fn(d, theme_use = ggplot2::theme_void(), vars = names(d), show_text = "name")$data$label), c("x", "y", "m", "n"))
  d$a[1L] <- NA
  expect_true("NA" %in% levels(fn(d, theme_use = ggplot2::theme_void(), vars = names(d), show_text = "name")$data$label))
})

test_that("reversing one complete Sankey level reuses dense codes", {
  fn <- with_test_bindings(plt_sankey, "-" = function(e1, e2) {
    if (!missing(e2) && identical(substitute(e2), quote(codes)) && length(unique(e2)) == 1L) stop("unnecessary - in plt_sankey")
    if (missing(e2)) base::`-`(e1) else base::`-`(e1, e2)
  })
  d <- data.frame(a = factor(rep("one", 6L)), b = factor(rep(c("x", "y"), 3L)))
  draws <- fn(d, theme_use = ggplot2::theme_void(), vars = names(d), reverse_levels = TRUE, show_text = "name")
  expect_identical(as.character(draws$data$label), rep(c("one", "x", "one", "y"), 3L))
  expect_identical(levels(draws$data$label), c("one", "y", "x"))
})

test_that("one-stage Sankey paths require no matrix reshape", {
  fn <- with_test_bindings(.sankey_path_rows, "do.call" = function(what, args, ...) {
    if (identical(what, base::rbind) && length(args) == 1L) stop("unexpected do.call in .sankey_path_rows")
    base::do.call(what, args, ...)
  })
  d <- data.frame(a = factor(c("b", NA, "a")), b = c("one", "two", "two"))
  expect_identical(fn(d, "a"), .sankey_path_rows(d, "a"))
  expect_identical(fn(d[0L, ], "a"), .sankey_path_rows(d[0L, ], "a"))
  expect_identical(fn(d, names(d)), .sankey_path_rows(d, names(d)))
  expect_identical(fn(d, "a")$next_node, rep(NA_character_, nrow(d)))
})

test_that("Sankey paths remove node dimensions without a vector conversion", {
  d <- data.frame(a = c("A", NA, "B"), b = c("x", "y", NA), c = c("b", "a", "b"))
  fn <- with_test_bindings(.sankey_path_rows, as.vector = function(x, ...) {
    if (is.matrix(x)) stop("copied a Sankey node matrix")
    base::as.vector(x, ...)
  })
  p <- fn(d, names(d))
  expect_identical(p$node, unname(c(t(d))))
  expect_identical(p$next_node, c("x", "b", NA, "y", "a", NA, NA, "b", NA))
})

test_that("Sankey plot paths use shared integer node codes before drawing", {
  withr::local_options(lifecycle_verbosity = "quiet")
  skip_if_not_installed("ggsankey")
  d <- data.frame(A = c("x", "x", "y", NA), B = c("x", "z", "x", "z"))
  expected <- suppressMessages(plt_sankey(d, c("A", "B"), reverse_levels = TRUE))
  fn <- plt_sankey
  baseline <- .sankey_path_rows
  environment(fn) <- list2env(list(.sankey_path_rows = function(data, stages, node_levels = NULL, ...) {
    expect_true(all(vapply(data[stages], is.integer, logical(1))))
    expect_type(node_levels, "character")
    baseline(data, stages, node_levels, ...)
  }), parent = environment(fn))
  result <- suppressMessages(fn(d, c("A", "B"), reverse_levels = TRUE))
  expect_identical(result$data$node, expected$data$node)
  expect_identical(result$data$next_node, c(".sankey_2_2", NA, ".sankey_2_1", NA,
                                          ".sankey_2_2", NA, ".sankey_2_1", NA))
})

test_that("an all-missing Sankey stage reuses its single node code", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = rep(c("x", "y"), 20L),
                  b = factor(rep(NA_character_, 40L), levels = "unused"))
  fn <- plt_sankey
  env <- new.env(parent = environment(fn))
  env$match <- function(x, table, ...) {
    if (identical(substitute(x), quote(codes)) && length(x) == nrow(d) && all(is.na(x)))
      stop("looked up the known all-missing node code")
    base::match(x, table, ...)
  }
  environment(fn) <- env
  p <- suppressMessages(fn(d, names(d), show_text = "name", theme_use = ggplot2::theme_void()))
  rows <- p$data[p$data$x == "b_label", ]
  expect_identical(as.integer(rows$node), rep.int(3L, nrow(d)))
  expect_true(all(as.character(rows$label) == "NA"))
})

test_that("Reuse native logical and ordered stage factor encodings", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(flag = c(TRUE, NA, TRUE, FALSE), group = c("D", "A", "A", "Z"))
  fn <- with_test_bindings(plt_sankey, factor = function(x, ...) {
    if (is.logical(x) && identical(x, d$flag)) stop("ran full logical stage factorization")
    base::factor(x, ...)
  })
  run <- function(f) suppressMessages(f(d, vars = names(d), show_text = "none", theme_use = ggplot2::theme_minimal))$data
  expect_identical(run(fn), run(plt_sankey))
})

test_that("Select requested tibble stages before data-frame coercion", {
  skip_if_not_installed("ggsankey")
  d <- tibble::tibble(a = c("X", "Y", "X"), b = c("I", "II", "I"), unused = 1:3)
  f <- with_test_bindings(plt_sankey, as.data.frame = function(x, ...) {
    if (inherits(x, "tbl_df") && "unused" %in% names(x))
      stop("converted unused Sankey input columns")
    base::as.data.frame(x, ...)
  })
  draw <- function(fun, data) suppressMessages(fun(data, c("b", "a"), show_text = "none",
    theme_use = ggplot2::theme_minimal))$data
  expect_identical(draw(f, d), draw(plt_sankey, d[c("b", "a")]))
})

test_that("Single-category Sankey stages reuse their offset code", {
  skip_if_not_installed("ggsankey")
  f <- with_test_bindings(plt_sankey, "+" = function(a, b) {
    if (identical(substitute(a), quote(node_codes)) && length(a) > 1024L)
      stop("added the offset to every constant Sankey row")
    base::`+`(a, b)
  })
  d <- data.frame(a = factor(rep.int("A", 2100L)), b = factor(rep.int("B", 2100L)))
  run <- function(f) suppressMessages(f(d, c("a", "b"), palette = "red", show_text = "name", theme_use = ggplot2::theme_minimal))
  out <- run(f)
  expect_identical(out$data, run(plt_sankey)$data)
  expect_identical(as.integer(out$data$node), rep(c(1L, 2L), 2100L))
})

test_that("Sankey named and literal palettes use the exported catalogue directly", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(before = rep(c("A", "B"), 6L), after = rep(c("X", "Y"), each = 6L))
  f <- plt_sankey
  e <- new.env(parent = environment(f))
  makeActiveBinding("palette_list", function() stop("used a bare Sankey palette list"), e)
  environment(f) <- e
  draw <- function(fn, palette) suppressMessages(fn(d, c("before", "after"),
    palette = palette, show_text = "none", theme_use = ggplot2::theme_void()))
  for (palette in c("RdBu", "#112233AA")) {
    expect_identical(draw(f, palette)$data, draw(plt_sankey, palette)$data)
    expect_identical(draw(f, palette)$scales$get_scales("fill")$palette(4L),
                     draw(plt_sankey, palette)$scales$get_scales("fill")$palette(4L))
  }
})

test_that("Sankey stage indices distinguish missing rows from an explicit NA level", {
  skip_if_not_installed("ggsankey")
  k <- 1300L
  a <- structure(rep(c(seq_len(k + 1L), NA_integer_), 4L),
    levels = c(sprintf("g%04d", seq_len(k)), NA_character_, "unused"),
    class = c("ordered", "factor"))
  d <- data.frame(a = a, b = factor(rep(c("x", "y"), length.out = length(a))))
  f <- with_test_bindings(plt_sankey, match = function(x, table, ...) {
    if (identical(substitute(x), quote(codes)) && length(x) == nrow(d))
      stop("matched all rows to a compact Sankey stage")
    base::match(x, table, ...)
  })
  run <- function(f, reverse) suppressMessages(f(d, c("a", "b"), reverse_levels = reverse,
    show_text = "none", theme_use = ggplot2::theme_void()))$data
  for (reverse in c(FALSE, TRUE)) expect_identical(run(f, reverse), run(plt_sankey, reverse))
})

test_that("Sankey labels retain node positions when all shares meet a positive cutoff", {
  skip_if_not_installed("ggsankey")
  local_mocked_bindings(.save_sized = function(p, ...) p, .package = "UtilsR")
  d <- data.frame(first = factor(rep(c("a", "b"), 6L)),
                  last = factor(rep(c("X", "Y", "Y", "X"), 3L)))
  f <- with_test_bindings(plt_sankey, unname = function(obj, ...) {
    if (identical(substitute(obj), quote(eligible_labels[positions])))
      stop("reapplied a threshold to qualifying Sankey labels")
    base::unname(obj, ...)
  })
  run <- function(fn, min_pct) {
    p <- suppressMessages(fn(d, names(d), show_text = "name",
      label_args = list(min_pct = min_pct), palette = "#353EAA", theme_use = ggplot2::theme_void()))
    p$layers[[length(p$layers)]]$data
  }
  expect_identical(run(f, .5), run(plt_sankey, .5))
  expect_setequal(run(f, .5)$label, c("a", "b", "X", "Y"))
})

test_that("Sankey name captions can reuse the present names around missing nodes", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = factor(c("one", NA, "two", "NA")), b = ordered(c("x", "x", "y", NA)))
  f <- with_test_bindings(plt_sankey, sprintf = function(fmt, ...) {
    args <- as.list(substitute(list(...)))[-1L]
    if (identical(fmt, "%s") && identical(args, list(quote(names_at)))) stop("formatted every Sankey name caption")
    base::sprintf(fmt, ...)
  })
  run <- function(fn) suppressWarnings(fn(d, c("a", "b"), show_text = "name"))$data
  expect_identical(run(f), run(plt_sankey))
  expect_true("NA" %in% levels(run(f)$label))
})

test_that("Sorted sparse Sankey nodes retain the requested level direction", {
  skip_if_not_installed("ggsankey")
  n <- 1200L
  keys <- sprintf("node%04d", seq_len(n * 3L))
  a <- factor(keys[seq.int(2L, 2L * n, 2L)], levels = keys)
  d <- data.frame(a = a, b = factor(rep(c("A", "B"), length.out = n)))
  f <- with_test_bindings(plt_sankey, match = function(x, table, ...) {
    if (identical(substitute(x), quote(codes)) && identical(substitute(table), quote(observed)))
      stop("matched increasing sparse Sankey stage codes")
    base::match(x, table, ...)
  })
  run <- function(fn, reverse) suppressMessages(fn(d, names(d), palette = "red", show_text = "none",
    reverse_levels = reverse, theme_use = ggplot2::theme_void()))$data
  for (reverse in c(FALSE, TRUE)) {
    actual <- run(f, reverse)
    expect_identical(actual, run(plt_sankey, reverse))
    expect_identical(as.integer(actual$node)[seq.int(1L, 2L * n, 2L)],
                     if (reverse) seq.int(n, 1L) else seq_len(n))
  }
})

test_that("Descending sparse Sankey nodes keep the requested stage direction", {
  skip_if_not_installed("ggsankey")
  n <- 1240L
  keys <- sprintf("step%04d", seq_len(3L * n))
  a <- structure(seq.int(2L * n, 2L, by = -2L), levels = keys, class = c("ordered", "factor"))
  d <- data.frame(a = a, b = factor(rep(c("A", "B"), length.out = n)))
  f <- with_test_bindings(plt_sankey, match = function(x, table, ...) {
    if (identical(substitute(x), quote(codes)) && identical(substitute(table), quote(observed)))
      stop("matched decreasing unique Sankey stage codes")
    base::match(x, table, ...)
  })
  run <- function(fn, reverse) suppressMessages(fn(d, names(d), palette = "red", show_text = "none",
    reverse_levels = reverse, theme_use = ggplot2::theme_void()))$data
  for (reverse in c(FALSE, TRUE)) {
    actual <- run(f, reverse)
    rows <- seq.int(1L, 2L * n, 2L)
    expect_identical(as.integer(actual$node)[rows], if (reverse) seq_len(n) else seq.int(n, 1L))
    expect_identical(as.character(actual$node)[rows], levels(actual$node)[as.integer(actual$node)[rows]])
    expect_identical(actual$next_node[rows], as.character(actual$node)[rows + 1L])
  }
})

test_that("Different Sankey categories can reuse repeated percentage text", {
  skip_if_not_installed("ggsankey")
  n <- 1050L
  sizes <- rep(c(1L, 5L, 25L), length.out = n)
  keys <- sprintf("stage%04d", seq_len(n))
  d <- data.frame(a = factor(rep(keys, sizes), levels = keys), b = factor("done"))
  draw <- function() suppressMessages(plt_sankey(d, names(d), show_text = "pct",
    reverse_levels = FALSE, theme_use = ggplot2::theme_void()))$data
  expected <- draw()
  percent <- scales::percent
  testthat::local_mocked_bindings(percent = function(x, ...) {
    if (length(x) == n) stop("formatted all repeated Sankey percentages")
    percent(x, ...)
  }, .package = "scales")
  expect_identical(draw(), expected)
})

test_that("Repeated Sankey palette requests retain their ordered node fills", {
  skip_if_not_installed("ggsankey")
  n <- c(2L, 3L, 2L, 3L, 2L, 3L, 2L, 2L)
  d <- as.data.frame(stats::setNames(lapply(n, function(k) rep(letters[seq_len(k)], length.out = 6L)),
                                           paste0("stage", seq_along(n))))
  fill <- function(p) p$scales$get_scales("fill")$palette(sum(n))
  expected <- fill(sankey_plot(d, show_text = "none"))
  ramp <- grDevices::colorRampPalette
  calls <- integer()
  testthat::local_mocked_bindings(colorRampPalette = function(...) {
    make <- ramp(...)
    function(n) {
      calls <<- c(calls, n)
      make(n)
    }
  }, .package = "grDevices")
  expect_identical(fill(sankey_plot(d, show_text = "none")), expected)
  expect_identical(calls, n[-7L], info = "interpolated the same Sankey stage colors again")
})

test_that("Compact sparse Sankey stage levels retain node order and missing labels", {
  skip_if_not_installed("ggsankey")
  n <- 1500L
  codes <- rep(c(2001L, 2003L, NA_integer_, 2002L), length.out = n)
  d <- data.frame(stage = structure(codes, levels = sprintf("lvl%05d", seq_len(5500L)), class = "factor"),
                  outcome = factor(rep(c("yes", "no"), n / 2L)))
  f <- with_test_bindings(plt_sankey, match = function(x, table, ...) {
    if (identical(substitute(x), quote(codes)) && length(x) == n)
      stop("matched compact sparse Sankey codes row by row")
    base::match(x, table, ...)
  })
  for (reverse in c(FALSE, TRUE)) {
    run <- function(fn) suppressMessages(fn(d, names(d), show_text = "none", reverse_levels = reverse,
                                        theme_use = ggplot2::theme_void()))$data
    expect_identical(run(f), run(plt_sankey))
  }
})

test_that("Indexed two-stage Sankey paths use successor slots directly", {
  d <- data.frame(a = rep(c(1L, 2L), 701L), b = rep(c(3L, NA_integer_), 701L))
  levels <- c("A", "B", "C")
  needle <- quote(c(columns[-1L], list(rep.int(missing_node, n))))
  fn <- with_test_bindings(.sankey_path_rows, do.call = function(what, args, ...) {
    if (identical(substitute(args), needle)) stop("assembled a two-stage successor matrix")
    base::do.call(what, args, ...)
  })
  expected <- .sankey_path_rows(d, c("a", "b"), levels)
  expect_identical(fn(d, c("a", "b"), levels), expected)
  expect_identical(expected$next_node[1:4], c("C", NA_character_, NA_character_, NA_character_))
})

test_that("Sparse ordered Sankey nodes preserve stage direction and labels", {
  n <- 1500L
  lev <- sprintf("l%04d", seq_len(4200L))
  codes <- rep(c(8L, 2300L, 4000L), c(220L, 541L, 739L))
  d <- data.frame(a = structure(codes, levels = lev, class = "factor"),
                  b = factor(rep(c("b", "c"), n / 2L)))
  fn <- with_test_bindings(plt_sankey, match = function(x, table, ...) {
    if (identical(substitute(x), quote(codes)) && length(x) == n)
      stop("matched every sparse ordered Sankey code")
    base::match(x, table, ...)
  })
  for (reverse in c(FALSE, TRUE)) {
    for (idx in list(seq_len(n), rev(seq_len(n)))) {
      do_plot <- function(f) f(d[idx, , drop = FALSE], names(d), reverse_levels = reverse, theme_use = ggplot2::theme_void(), save = NULL)$data
      expect_identical(do_plot(fn), do_plot(plt_sankey))
    }
  }
})

test_that("Long indexed Sankey paths avoid a successor matrix", {
  d <- data.frame(a = rep(c(2L, 1L), 800L),
                  b = rep(c(3L, NA_integer_, 1L, 2L), 400L),
                  c = rep(c(4L, 3L), 800L), d = rep(c(4L, NA_integer_), 800L))
  levels <- LETTERS[1:4]
  run <- function(fn) fn(d, names(d), levels)
  expect_equal(run(.sankey_path_rows)$next_node[1:8],
               c("C", "D", "D", NA, NA, "C", NA, NA))
  want <- run(.sankey_path_rows)
  f <- with_test_bindings(.sankey_path_rows, do.call = function(what, args, ...) {
    if (identical(substitute(args), quote(c(columns[-1L], list(rep.int(missing_node, n))))))
      stop("assembled a full Sankey successor matrix")
    base::do.call(what, args, ...)
  })
  expect_identical(run(f), want)
})

test_that("Sankey calendar stages keep their exact typed order and transitions", {
  n <- 1410L
  days <- as.Date(rep(c(900, 30, 2), each = n / 3L), origin = "1970-01-01")
  d <- data.frame(stage = days, outcome = rep(c("yes", "no"), length.out = n))
  f <- with_test_bindings(plt_sankey, .butterfly_category_labels = function(x) {
    if (inherits(x, "Date") && length(x) == n) stop("rebuilt the entire Sankey calendar label vector")
    .butterfly_category_labels(x)
  })
  run <- function(fn) suppressMessages(fn(d, names(d), show_text = "none", theme_use = ggplot2::theme_void()))$data
  expect_identical(run(f), run(plt_sankey))
})

test_that("Constant Sankey successors need one node label lookup", {
  n <- 1600L
  d <- data.frame(start = rep.int(c(1L, 2L), n / 2L),
                  middle = rep.int(3L, n),
                  final = rep.int(c(4L, 5L), n / 2L))
  lev <- letters[1:5]
  expected <- .sankey_path_rows(d, names(d), lev)
  read_rows <- with_test_bindings(.sankey_path_rows, "[" = function(x, i, ...) {
    if (identical(x, lev) && length(i) == n && all(i == 3L))
      stop("decoded every constant Sankey successor")
    .Primitive("[")(x, i, ...)
  })
  expect_identical(read_rows(d, names(d), lev), expected)
})

test_that("Uniform indexed Sankey paths repeat their rows without transposition", {
  d <- data.frame(a = rep.int(1L, 1800L), b = rep.int(2L, 1800L), c = rep.int(3L, 1800L))
  levels <- c("nodeA", "nodeB", "nodeC")
  f <- with_test_bindings(.sankey_path_rows, do.call = function(what, args, ...) {
    if (identical(what, rbind)) stop("transposed repeated Sankey paths")
    base::do.call(what, args, ...)
  })
  expected <- .sankey_path_rows(d, names(d), levels)
  expect_identical(f(d, names(d), levels), expected)
  expect_identical(head(expected$next_node, 6L), rep(c("nodeB", "nodeC", NA_character_), 2L))
})

test_that("Count-only Sankey labels skip unused share calculation", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = rep(c("x", "y"), c(9L, 3L)), b = rep(c("p", "q"), 6L))
  run <- function(fn, threshold) suppressMessages(fn(d, names(d), show_text = "n",
                                                     label_args = list(min_pct = threshold), theme_use = ggplot2::theme_minimal()))
  expected <- run(plt_sankey, 0)
  fn <- with_test_bindings(plt_sankey, "/" = function(e1, e2) {
    if (identical(substitute(e1), quote(counts))) stop("computed unused Sankey proportions")
    base::`/`(e1, e2)
  })
  expect_identical(run(fn, 0)$data, expected$data)
  expect_error(run(fn, 0.26), "computed unused Sankey proportions")
})

test_that("Two-stage Sankey successors use the native terminal node labels", {
  data <- data.frame(a = rep(1:2, 10L), b = rep(c(3L, 4L, 4L, 3L), 5L))
  levels <- c("first-a", "first-b", "last-a", "last-b")
  expected <- .sankey_path_rows(data, c("a", "b"), levels)
  f <- with_test_bindings(.sankey_path_rows, do.call = function(what, args, ...) {
    if (identical(substitute(args), quote(c(columns[-1L], list(rep.int(missing_node, n))))))
      stop("transposed all Sankey successors")
    base::do.call(what, args, ...)
  })
  expect_identical(f(data, c("a", "b"), levels), expected)
  expect_identical(expected$next_node[seq.int(1L, nrow(expected), by = 2L)], levels[data$b])
  expect_true(all(is.na(expected$next_node[seq.int(2L, nrow(expected), by = 2L)])))
})

test_that("Sorted Sankey captions require no repeated label dictionary", {
  labels <- sprintf("item%04d", 1:1800)
  data <- data.frame(a = factor(labels), b = factor("zzzzzz"))
  f <- with_test_bindings(plt_sankey, anyDuplicated = function(x, ...) {
    if (identical(substitute(x), quote(node_labels)) && length(x) == 1801L)
      stop("hashed sorted Sankey captions")
    base::anyDuplicated(x, ...)
  })
  draw <- function(fn) suppressMessages(fn(data, c("a", "b"), show_text = "name", reverse_levels = FALSE,
    label_args = list(min_pct = 1), theme_use = ggplot2::theme_void()))$data
  expect_identical(draw(f), draw(plt_sankey))
})

test_that("Repeated indexed Sankey stages keep all paths without assembling a matrix", {
  x <- rep(c(2L, 3L, NA_integer_, 1L), 480L)
  d <- vctrs::new_data_frame(list(a = x, b = x, c = x))
  levels <- c("first", "second", "third")
  ref <- .sankey_path_rows(d, names(d), levels)
  fn <- with_test_bindings(.sankey_path_rows, do.call = function(what, args, ...) {
    if (identical(what, base::rbind)) stop("assembled duplicate sankey stage columns")
    base::do.call(what, args, ...)
  })
  out <- fn(d, names(d), levels)
  expect_identical(out, ref)
  expect_identical(out$next_node[1:9], c("second", "second", NA, "third", "third", NA, NA, NA, NA))
})

test_that("Repeated Sankey palette cycles keep the same ramp assignments without string keys", {
  skip_if_not_installed("ggsankey")
  d <- stats::setNames(rep(list(factor(rep(c("first", "second"), 40L))), 13L),
                       paste0("p", 1:13))
  d <- vctrs::new_data_frame(d)
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  run <- function(fn) fn(d, vars = names(d), show_text = "none",
                          theme_use = ggplot2::theme_minimal(), save = NULL)$scales$get_scales("fill")$palette(26L)
  ref <- run(plt_sankey)
  f <- with_test_bindings(plt_sankey, paste = function(..., sep = " ", collapse = NULL) {
    args <- as.list(substitute(list(...)))[-1L]
    if (length(args) && identical(args[[1L]], quote(stage_palette)))
      stop("created string keys for repeated Sankey palettes")
    base::paste(..., sep = sep, collapse = collapse)
  })
  expect_identical(run(f), ref)
})

test_that("Shared Sankey nodes use the same row path with two indexed stages", {
  stages <- c("first", "second")
  ids <- rep(c(3L, 1L, 1L, 3L), 300L)
  input <- vctrs::new_data_frame(stats::setNames(list(ids, ids), stages))
  levels <- c("A", "B", "C")
  f <- .sankey_path_rows
  scans <- 0L
  environment(f) <- list2env(list(min = function(x, ...) {
    if (rlang::is_reference(x, ids)) {
      scans <<- scans + 1L
      if (scans > 1L) stop("rescanned identical Sankey stage codes")
    }
    base::min(x, ...)
  }), parent = environment(f))
  actual <- f(input, stages, levels)
  expect_identical(scans, 1L)
  expect_identical(actual, .sankey_path_rows(input, stages, levels))
  expect_identical(as.character(actual$node), rep(levels[ids], each = 2L))
  expect_identical(actual$next_node, as.vector(rbind(levels[ids], NA_character_)))
})

test_that("Character successors for a two-stage path avoid constructing a second matrix", {
  d <- data.frame(a = rep(c("first", "other"), 700L), b = rep(c("second", NA, "last", "next"), 350L))
  f <- with_test_bindings(.sankey_path_rows, do.call = function(what, args, ...) {
    if (identical(what, base::rbind) && length(args) == 2L && all(is.na(args[[2L]])))
      stop("constructed a padded character successor matrix")
    base::do.call(what, args, ...)
  })
  out <- f(d, names(d))
  expect_identical(out, .sankey_path_rows(d, names(d)))
  expect_identical(out$next_node, as.vector(rbind(d$b, NA_character_)))
})

test_that("Repeated character stages generate Sankey rows directly", {
  stages <- c("entry", "middle", "exit")
  values <- rep(c("A", "\u00e9", NA_character_, "B"), 300L)
  data <- data.frame(entry = values, middle = values, exit = values)
  fn <- .sankey_path_rows
  environment(fn) <- list2env(list(rbind = function(...) stop("bound a matrix of repeated stages")),
                             parent = environment(fn))
  out <- fn(data, stages)
  expect_identical(out$node, rep(values, each = 3L))
  successor <- rep(values, each = 3L)
  successor[seq.int(3L, length(successor), by = 3L)] <- NA_character_
  expect_identical(out$next_node, successor)
  expect_identical(as.character(out$x), rep(stages, length(values)))
})

test_that("Aliased factor Sankey stages share counts and retain distinct node IDs", {
  stage <- ordered(rep(c("clear", "unclear", NA), 440L), levels = c("clear", "unclear", "unused"))
  data <- data.frame(entry = stage, exit = stage)
  fn <- plt_sankey
  calls <- 0L
  count <- .factor_tally
  environment(fn) <- list2env(list(.factor_tally = function(x) {
    if (identical(x, stage)) calls <<- calls + 1L
    count(x)
  }, .save_sized = function(p, ...) p), parent = environment(fn))
  run <- function(f) suppressMessages(f(data, vars = c("entry", "exit"), show_text = "none", theme_use = ggplot2::theme_minimal()))
  expected <- run(plt_sankey)
  got <- run(fn)
  expect_identical(got$data, expected$data)
  expect_identical(calls, 1L)
  expect_length(levels(got$data$node), 6L)
})

test_that("Aliased plain Sankey columns share factor conversion", {
  stage <- rep(c("blue", "green", NA_character_), 420L)
  d <- data.frame(a = stage, b = stage)
  fn <- plt_sankey
  encode <- .as_factor
  calls <- 0L
  environment(fn) <- list2env(list(.as_factor = function(x) {
    if (identical(x, stage)) calls <<- calls + 1L
    encode(x)
  }, .save_sized = function(p, ...) p), parent = environment(fn))
  run <- function(f) suppressMessages(f(d, vars = names(d), show_text = "none", theme_use = ggplot2::theme_minimal()))
  expect_identical(run(fn)$data, run(plt_sankey)$data)
  expect_identical(calls, 1L)
})

test_that("Character Sankey path building converts shared native factor stages once", {
  stage <- ordered(rep(c("a", "b", NA), 420L))
  d <- vctrs::new_data_frame(list(first = stage, second = stage, last = stage))
  expected <- .sankey_path_rows(d, names(d))
  path <- .sankey_path_rows
  loads <- 0L
  environment(path) <- list2env(list(as.character = function(x, ...) {
    if (is.factor(x) && length(x) == nrow(d)) loads <<- loads + 1L
    base::as.character(x, ...)
  }), parent = environment(path))
  expect_identical(path(d, names(d)), expected)
  expect_identical(loads, 1L)
})

test_that("Shared calendar stages encode native dates once", {
  stage <- as.Date("2020-01-01") + rep(c(1, 2, NA), 430L)
  d <- vctrs::new_data_frame(list(first = stage, second = stage))
  run <- function(fn) suppressMessages(fn(d, vars = names(d), show_text = "none", theme_use = ggplot2::theme_minimal()))$data
  expected <- run(plt_sankey)
  fn <- plt_sankey
  calls <- 0L
  native <- .as_factor
  environment(fn) <- list2env(list(.as_factor = function(x) {
    if (inherits(x, "Date")) calls <<- calls + 1L
    native(x)
  }), parent = environment(fn))
  expect_identical(run(fn), expected)
  expect_identical(calls, 1L)
})

test_that("Sankey stages sharing counts also share the missing-row total", {
  value <- ordered(c(NA, rep(c("a", "b"), 650L)))
  d <- vctrs::new_data_frame(list(past = value, current = value))
  expected <- suppressMessages(plt_sankey(d, vars = names(d), show_text = "name", theme_use = ggplot2::theme_minimal()))$data
  draw <- plt_sankey
  visits <- 0L
  environment(draw) <- list2env(list(sum = function(...) {
    expr <- substitute(list(...))[[2L]]
    if (identical(expr, quote(counts)) || identical(expr, quote(tally$counts))) visits <<- visits + 1L
    base::sum(...)
  }), parent = environment(draw))
  expect_identical(suppressMessages(draw(d, vars = names(d), show_text = "name", theme_use = ggplot2::theme_minimal()))$data, expected)
  expect_identical(visits, 1L)
})

test_that("Sankey stages reuse their level dictionary while indexing nodes", {
  stage <- ordered(rep(c("open", "closed", NA), 430L), levels = c("open", "closed", "unused"))
  d <- vctrs::new_data_frame(list(first = stage, second = stage))
  f <- with_test_bindings(plt_sankey, nlevels = function(x) {
    if (identical(substitute(x), quote(value)) && identical(x, stage))
      stop("repeated a Sankey stage dictionary lookup")
    base::nlevels(x)
  })
  run <- function(fn) suppressMessages(fn(d, vars = names(d), show_text = "name",
    reverse_levels = TRUE, theme_use = ggplot2::theme_minimal()))[["data"]]
  expect_identical(run(f), run(plt_sankey))
})

test_that("Repeated Sankey factor stages share their formatted node captions", {
  value <- factor(rep(c("A", "A", "B", "C", "C", "C"), 230L))
  d <- vctrs::new_data_frame(list(first = value, second = value))
  draw <- function() suppressMessages(plt_sankey(d, vars = names(d), show_text = "none",
    theme_use = ggplot2::theme_minimal()))[["data"]]
  wanted <- draw()
  count <- 0L
  format <- scales::percent
  local_mocked_bindings(percent = function(x, ...) {
    if (length(x) == 3L && isTRUE(all.equal(sum(x), 1))) count <<- count + 1L
    format(x, ...)
  }, .package = "scales")
  expect_identical(draw(), wanted)
  expect_identical(count, 1L)
  expect_length(levels(wanted[["node"]]), 6L)
})

test_that("Two shared indexed Sankey stages avoid transposing node codes", {

  n <- 1400L
  codes <- rep(c(1L, 2L, 3L), length.out = n)
  d <- vctrs::new_data_frame(list(a = codes, b = codes))
  f <- with_test_bindings(.sankey_path_rows, do.call = function(what, args, ...) {
    if (identical(what, base::rbind)) stop("transposed two aliased Sankey stages")
    base::do.call(what, args, ...)
  })
  lev <- c("A", "B", "C")
  expect_identical(f(d, names(d), lev), .sankey_path_rows(d, names(d), lev))
  expect_identical(head(f(d, names(d), lev)$next_node, 4L), c("A", NA, "B", NA))

})

test_that("Sparse Sankey captions find their stage without expanding all nodes", {

  d <- data.frame(a = c(rep("A major", 140L), paste("A", seq_len(64L))),
                  b = c(rep("B major", 140L), paste("B", seq_len(64L))))
  f <- with_test_bindings(plt_sankey, rep.int = function(x, times) {
    if (identical(substitute(x), quote(seq_along(node_counts)))) stop("expanded one stage code for every hidden Sankey caption")
    base::rep.int(x, times)
  })
  draw <- function(fn) fn(d, names(d), show_text = "name", palette = "red",
    label_args = list(min_pct = .5), theme_use = ggplot2::theme_void())$layers[[3L]]$data
  expect_identical(draw(f), draw(plt_sankey))
  expect_identical(as.character(draw(f)$x), c("a_label", "b_label"))

})

test_that("Aliased Sankey stages reuse the observed size and captions", {

  v <- factor(rep(c("main", "other", NA), 460L))
  d <- vctrs::new_data_frame(list(a = v, b = v, c = v))
  calls <- 0L
  f <- with_test_bindings(plt_sankey, anyNA = function(x, ...) {
    if (identical(substitute(x), quote(names_at))) calls <<- calls + 1L
    base::anyNA(x, ...)
  })
  draw <- function(fn) suppressMessages(fn(d, names(d), show_text = "none", palette = "blue",
                                            theme_use = ggplot2::theme_void()))$data
  expect_identical(draw(f), draw(plt_sankey))
  expect_identical(calls, 1L)

})

test_that("A constant indexed Sankey destination repeats its successor labels directly", {
  ids <- rep(c(1L, 2L, NA_integer_), 480L)
  destination <- rep.int(3L, length(ids))
  input <- data.frame(entry = ids, exit = destination)
  levels <- c("A", "B", "Terminal")
  f <- .sankey_path_rows
  environment(f) <- list2env(stats::setNames(list(function(x, ...) {
    if (identical(substitute(x), quote(node_levels)) &&
        identical(substitute(list(...))[[2L]], quote(columns[[2L]]))) {
      stop("looked up every constant Sankey destination")
    }
    base::`[`(x, ...)
  }), "["), parent = environment(f))
  out <- f(input, names(input), levels)
  expect_identical(as.integer(out$node), as.vector(rbind(ids, destination)))
  expect_identical(out$next_node, rep.int(c("Terminal", NA_character_), length(ids)))
  expect_identical(as.character(out$next_x), rep.int(c("exit", NA_character_), length(ids)))
})

test_that("Shared Sankey factor stages reuse their local node positions", {
  skip_if_not_installed("ggsankey")
  stage <- ordered(rep(c("visit", "home", "review"), 460L), levels = c("home", "visit", "review"))
  d <- vctrs::new_data_frame(list(before = stage, after = stage))
  f <- plt_sankey
  encodes <- 0L
  environment(f) <- list2env(list("-" = function(a, b) {
    if (!missing(b) && identical(substitute(b), quote(codes))) {
      encodes <<- encodes + 1L
      if (encodes > 1L) stop("reencoded the same Sankey stage rows")
    }
    if (missing(b)) base::"-"(a) else base::"-"(a, b)
  }), parent = environment(f))
  out <- suppressMessages(f(d, names(d), reverse_levels = TRUE, show_text = "name",
                            palette = "steelblue", theme_use = ggplot2::theme_void()))$data
  local_codes <- nlevels(stage) - as.integer(stage) + 1L
  expect_identical(as.integer(out$node), as.vector(rbind(local_codes, local_codes + nlevels(stage))))
  expect_identical(encodes, 1L)
  expect_identical(as.character(out$label), rep(as.character(stage), each = 2L))
})

test_that("Sankey paths use the precomputed number of nodes per stage", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = factor(rep(c("m", "n", "m"), 450L)),
                  b = factor("last"))
  run <- function() suppressMessages(plt_sankey(d, names(d), show_text = "none"))$data
  expected <- run()
  original <- with_test_bindings(.sankey_path_rows, min = function(x, ...) {
    if (identical(substitute(x), quote(codes)) && length(x) == nrow(d))
      stop("performed redundant work")
    base::min(x, ...)
  })
  local_mocked_bindings(.sankey_path_rows = original)
  expect_identical(run(), expected)
})

test_that("Varied Sankey share endpoints avoid a uniform percentage scan", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = factor(rep(c("x","y"), c(850L, 480L))), b = factor("end"))
  f <- with_test_bindings(plt_sankey, "min" = function(x, ...) {
    if (identical(substitute(x), quote(proportion))) stop("performed redundant work")
    base::"min"(x, ...)
  })
  run <- function(fn) suppressMessages(fn(d,names(d),show_text="none"))$data
  expect_identical(run(f), run(plt_sankey))
})

test_that("Shared Sankey stages reverse their frequency tables once", {
  skip_if_not_installed("ggsankey")
  x <- ordered(rep(c("j", "a", "m", NA), 360L), levels = c("a", "j", "m"))
  d <- vctrs::new_data_frame(list(a = x, b = x))
  f <- plt_sankey
  flips <- 0L
  environment(f) <- list2env(list(rev = function(x) {
    if (identical(substitute(x), quote(observed)) || identical(substitute(x), quote(tally$codes))) {
      flips <<- flips + 1L
      if (flips > 1L) stop("performed redundant work")
    }
    base::rev(x)
  }), parent = environment(f))
  run <- function(fn) suppressMessages(fn(d, names(d), show_text = "none", reverse_levels = TRUE,
    theme_use = ggplot2::theme_void()))$data
  expect_identical(run(f), run(plt_sankey))
  expect_identical(flips, 1L)
})

test_that("Uniform Sankey percentages recycle a single formatted share", {
  f <- with_test_bindings(plt_sankey, "rep.int" = function(x, ...) {
    if (grepl("scales::percent", paste(deparse(substitute(x)), collapse = " "), fixed = TRUE)) stop("performed redundant work")
    base::"rep.int"(x, ...)
  })
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = rep(letters[1:3], 8L), b = rep(letters[2:4], each = 8L))
  local_mocked_bindings(.save_sized = function(plot, ...) plot)
  run <- function(fn) fn(d, c("a", "b"), show_text = "none",
                         theme_use = ggplot2::theme_void(), save = NULL)$data
  expect_identical(run(f), run(plt_sankey))
})

test_that("Constant indexed Sankey stages need no comparison of column references", {
  f <- with_test_bindings(.sankey_path_rows, "vapply" = function(X, ...) {
    if (identical(substitute(X), quote(columns[-1L]))) stop("performed redundant work")
    base::"vapply"(X, ...)
  })
  d <- vctrs::new_data_frame(list(x = rep.int(1L, 1300L), y = rep.int(2L, 1300L),
                                 z = rep.int(3L, 1300L)))
  names <- c("before", "during", "after")
  expect_identical(f(d, names(d), names, node_counts = rep.int(1L, 3L)),
                   .sankey_path_rows(d, names(d), names, node_counts = rep.int(1L, 3L)))
})

test_that("Index Sankey successor slots directly at their stage stride", {
  f <- with_test_bindings(.sankey_path_rows, "+" = function(x, ...) {
    if (identical(substitute(x), quote(offsets))) stop("unnecessary + call")
    base::`+`(x, ...)
  })
  d <- data.frame(a = rep(1:2, 600), b = rep(3:4, 600), c = rep(5:6, 600))
  z <- f(d, names(d), letters)
  expect_identical(z$next_node, rep(c("c", "e", NA, "d", "f", NA), 600))
})

test_that("Extract the shared Sankey pattern without building a list of singletons", {
  f <- with_test_bindings(.sankey_path_rows, "unlist" = function(...) stop("unnecessary unlist call"))
  d <- data.frame(a = rep.int(1L, 1024L), b = rep.int(2L, 1024L))
  z <- f(d, names(d), c("x", "y"))
  expect_identical(as.integer(z$node), rep(1:2, 1024))
  expect_identical(z$next_node, rep(c("y", NA), 1024))
})

test_that("Use shared text columns for two-stage Sankey paths", {
  f <- with_test_bindings(.sankey_path_rows, "do.call" = function(x, ...) {
    if (identical(substitute(x), quote(rbind))) stop("unnecessary do.call call")
    base::`do.call`(x, ...)
  }, rep = function(x, ...) {
    if (is.character(x)) stop("expanded text nodes one by one")
    base::rep(x, ...)
  })
  x <- rep(c("a", "b", NA_character_, "d"), 300L)
  d <- vctrs::new_data_frame(list(a = x, b = x))
  z <- f(d, names(d))
  expect_identical(z$node, rep(x, each = 2L))
  expect_identical(z$next_node, as.vector(rbind(x, NA_character_)))
})

test_that("Skip collecting Sankey node percentages when label filtering is off", {
  f <- with_test_bindings(plt_sankey, "unlist" = function(x, ...) {
    if (identical(substitute(x), quote(node_pct))) stop("unnecessary unlist call")
    base::`unlist`(x, ...)
  })
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = rep(letters[1:4], 8L), b = rep(letters[3:6], each = 8L))
  run <- function(fn) suppressMessages(fn(d, names(d), show_text = "none",
    theme_use = ggplot2::theme_void(), save = NULL))$data
  expect_identical(run(f), run(plt_sankey))
})

test_that("Reverse sparse Sankey ranks directly in run order", {
  f <- with_test_bindings(plt_sankey, "rev" = function(x, ...) {
    if (identical(substitute(x), quote(ranks))) stop("unnecessary rev call")
    base::`rev`(x, ...)
  })
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = factor(rep(c(1L, 10L, 100L), each = 400L), levels = 1:5000), b = "x")
  run <- function(fn) suppressMessages(fn(d, names(d), show_text = "none",
    theme_use = ggplot2::theme_void(), save = NULL))$data
  expect_identical(run(f), run(plt_sankey))
})

test_that("Use the full observed Sankey key vector for complete stages", {
  f <- with_test_bindings(plt_sankey, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(observed)) && identical(substitute(i), quote(valid))) stop("unnecessary [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  })
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = factor(rep(c(1L, 3L), 50), levels = 1:4), b = "x")
  run <- function(fn) suppressMessages(fn(d, names(d), show_text = "none",
    theme_use = ggplot2::theme_void(), save = NULL))$data
  expect_identical(run(f), run(plt_sankey))
})

test_that("Use a single offset for sparse increasing Sankey codes", {
  f <- with_test_bindings(plt_sankey, "-" = function(x, ...) {
    if (identical(substitute(x), quote(codes)) && identical(substitute(list(...))[[2L]], quote(observed[[1L]]))) stop("unnecessary - call")
    base::`-`(x, ...)
  })
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = factor(rep(5:9, 300L), levels = 1:5000), b = "x")
  run <- function(fn) suppressMessages(fn(d, names(d), show_text = "none", reverse_levels = FALSE,
    theme_use = ggplot2::theme_void(), save = NULL))$data
  expect_identical(run(f), run(plt_sankey))
})

test_that("Build decreasing Sankey codes with one vector subtraction", {
  f <- with_test_bindings(plt_sankey, "+" = function(x, ...) {
    if (identical(substitute(x), quote(length(observed) - codes))) stop("unnecessary + call")
    base::`+`(x, ...)
  })
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = rep(letters[1:4], 8L), b = rep(letters[3:6], each = 8L))
  run <- function(fn) suppressMessages(fn(d, names(d), show_text = "none",
    theme_use = ggplot2::theme_void(), save = NULL))$data
  expect_identical(run(f), run(plt_sankey))
})

test_that("Select Sankey palette ramps in their existing stage order", {
  f <- with_test_bindings(plt_sankey, "[" = function(x, i, ...) {
    if (identical(substitute(x), quote(ramps)) && identical(substitute(i), quote(stage_palette))) stop("unnecessary [ call")
    if (missing(i)) base::`[`(x, , ...) else base::`[`(x, i, ...)
  })
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = rep(letters[1:4], 8L), b = rep(letters[3:6], each = 8L))
  run <- function(fn) suppressMessages(fn(d, names(d), show_text = "none",
    theme_use = ggplot2::theme_void(), save = NULL))$data
  expect_identical(run(f), run(plt_sankey))
})

test_that("Enumerate Sankey palettes once up to the number of stages", {
  f <- with_test_bindings(plt_sankey, "unique" = function(x, ...) {
    if (identical(substitute(x), quote(stage_palette))) stop("unnecessary unique call")
    base::`unique`(x, ...)
  })
  skip_if_not_installed("ggsankey")
  d <- as.data.frame(matrix(rep(letters[1:3], 8L), ncol = 8L))
  run <- function(fn) suppressMessages(fn(d, names(d), show_text = "none",
    theme_use = ggplot2::theme_void(), save = NULL))$data
  expect_identical(run(f), run(plt_sankey))
})

test_that("Reuse known Sankey stage variation in the constant pattern decision", {
  f <- with_test_bindings(.sankey_path_rows, "all" = function(x, ...) {
    if (identical(substitute(x), quote(constant)) && exists("shared_columns", parent.frame(), inherits = FALSE))
      stop("unnecessary second check")
    base::all(x, ...)
  })
  d <- data.frame(a = rep(1:2, 600), b = rep(3:4, 600), c = rep(5:6, 600))
  expect_identical(f(d, names(d), letters, rep(2L, 3)), .sankey_path_rows(d, names(d), letters))
})

test_that("Skip data frame subsetting for a complete Sankey stage selection", {
  d <- data.frame(a = c("B", "c"), b = c("c", "D"))
  out <- .sankey_path_rows(d, names(d))
  expect_identical(out$node, c("B", "c", "c", "D"))
  expect_identical(as.character(out$x), rep(c("a", "b"), 2L))
})

test_that("Retain plain character labels when constructing Sankey paths", {
  d <- data.frame(a = c("B", "c"), b = c("c", "D"))
  out <- .sankey_path_rows(d, names(d))
  expect_identical(out$next_node, c("c", NA, "D", NA))
})

test_that("Share short native factor conversions across aliased Sankey stages", {
  x <- ordered(c("B", NA, "A"))
  d <- vctrs::new_data_frame(list(a = x, b = x))
  out <- .sankey_path_rows(d, names(d))
  expect_identical(out$node, rep(as.character(x), each = 2L))
  expect_identical(out$next_node, c("B", NA, NA, NA, "A", NA))
})

test_that("Reuse the stage sequences for single-row Sankey input", {
  d <- data.frame(a = 2L, b = 1L, c = 3L)
  out <- .sankey_path_rows(d, names(d), LETTERS[1:3])
  expect_identical(as.integer(out$x), 1:3)
  expect_identical(as.integer(out$next_x), c(2L, 3L, NA_integer_))
  expect_identical(out$next_node, c("A", "C", NA))
})

test_that("Build a single terminal Sankey stage without slicing the stage sequence", {
  d <- data.frame(a = c("A", "B", "C"))
  out <- .sankey_path_rows(d, "a")
  expect_identical(as.integer(out$next_x), rep(NA_integer_, 3L))
  expect_identical(levels(out$next_x), "a")
})

test_that("Compare two long Sankey stage references directly", {
  x <- rep(c(1L, 2L), 600L)
  d <- vctrs::new_data_frame(list(a = x, b = x))
  out <- .sankey_path_rows(d, names(d), c("A", "B"))
  expect_identical(as.integer(out$node), rep(x, each = 2L))
})

test_that("Interleave a pair of shared integer Sankey columns with one native bind", {
  x <- rep(c(1L, 2L), 600L)
  d <- vctrs::new_data_frame(list(a = x, b = x))
  out <- .sankey_path_rows(d, names(d), c("A", "B"))
  expect_identical(out$next_node, rep(c("A", NA, "B", NA), 600L))
  expect_identical(as.integer(out$node), rep(c(1L, 1L, 2L, 2L), 600L))
})

test_that("Bind distinct two-stage Sankey nodes without dynamic invocation", {
  d <- data.frame(a = 1:3, b = 3:1)
  out <- .sankey_path_rows(d, names(d), LETTERS[1:3])
  expect_identical(as.integer(out$node), c(1L, 3L, 2L, 2L, 3L, 1L))
  expect_identical(levels(out$node), LETTERS[1:3])
})

test_that("Expand two-stage Sankey successors without allocating row indices", {
  d <- data.frame(a = 1:3, b = 3:1)
  out <- .sankey_path_rows(d, names(d), LETTERS[1:3])
  expect_identical(out$next_node, c("C", NA, "B", NA, "A", NA))
})

test_that("Extract a shared constant Sankey path from the first stage only", {
  x <- rep(2L, 1100L)
  d <- vctrs::new_data_frame(list(a = x, b = x, c = x))
  out <- .sankey_path_rows(d, names(d), LETTERS[1:3])
  expect_identical(as.integer(out$node), rep.int(2L, 3300L))
  expect_identical(out$next_node, rep.int(c("B", "B", NA), 1100L))
})

test_that("Reuse a constant destination sequence for multi-stage Sankey paths", {
  d <- data.frame(a = rep(1:2, 600L), b = 3L, c = 4L)
  out <- .sankey_path_rows(d, names(d), LETTERS[1:4], c(2L, 1L, 1L))
  expect_identical(out$next_node, rep.int(c("C", "D", NA), nrow(d)))
})

test_that("Reuse a complete validated data frame for Sankey factor encoding", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = c("A", "B", "A"), b = c("C", "C", "D"))
  out <- suppressMessages(plt_sankey(d, names(d), show_text = "none",
    theme_use = ggplot2::theme_void(), save = NULL))
  expect_identical(as.character(out$data$x), rep(c("a_label", "b_label"), 3L))
  expect_identical(d$a, c("A", "B", "A"))
})

test_that("Read each Sankey input once during category conversion", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = c(1, 2, 1), b = c(TRUE, FALSE, TRUE))
  out <- suppressMessages(plt_sankey(d, names(d), show_text = "none",
    theme_use = ggplot2::theme_void(), save = NULL))
  expect_identical(out$data$node[1L], out$data$node[5L])
  expect_identical(out$data$node[2L], out$data$node[6L])
})

test_that("Reuse aliased small native Sankey categories before factorization", {
  skip_if_not_installed("ggsankey")
  x <- c("B", "A", "B", NA)
  d <- vctrs::new_data_frame(list(a = x, b = x))
  out <- suppressMessages(plt_sankey(d, names(d), show_text = "none",
    theme_use = ggplot2::theme_void(), save = NULL))
  expect_identical(as.character(out$data$label)[c(1L, 3L, 5L, 7L)],
                   as.character(out$data$label)[c(2L, 4L, 6L, 8L)])
  expect_length(levels(out$data$node), 6L)
})

test_that("Use one tally for repeated short Sankey factor columns", {
  skip_if_not_installed("ggsankey")
  x <- factor(c("B", "A", NA, "B"), levels = c("A", "B", "C"))
  d <- vctrs::new_data_frame(list(a = x, b = x))
  out <- suppressMessages(plt_sankey(d, names(d), show_text = "none",
    theme_use = ggplot2::theme_void(), save = NULL))
  expect_identical(as.integer(out$data$node), c(1L, 4L, 2L, 5L, 3L, 6L, 1L, 4L))
  expect_identical(as.integer(out$data$label), c(1L, 1L, 2L, 2L, 3L, 3L, 1L, 1L))
})

test_that("Use factor level labels directly for complete stages with a missing node", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = factor(c("A", NA, "B")), b = factor(c(NA, "C", "D")))
  out <- suppressMessages(plt_sankey(d, names(d), reverse_levels = FALSE, show_text = "none",
    theme_use = ggplot2::theme_void(), save = NULL))
  expect_identical(sub(" .*", "", as.character(out$data$label)), c("A", "NA", "NA", "C", "B", "D"))
})

test_that("Postpone Sankey palette cycles until a ramp is reused", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = c("A", "B", "A"), b = c("C", "C", "D"))
  out <- suppressMessages(plt_sankey(d, names(d), show_text = "none",
    theme_use = ggplot2::theme_void(), save = NULL))
  expect_length(out$scales$get_scales("fill")$palette(4L), 4L)
  expect_length(levels(out$data$node), 4L)
})

test_that("Unlist unrepeated Sankey ramp requests in their original stage order", {
  skip_if_not_installed("ggsankey")
  d <- as.data.frame(matrix(rep(letters[1:4], 7L), ncol = 7L))
  d[[7L]] <- "x"
  out <- suppressMessages(plt_sankey(d, names(d), show_text = "none",
    theme_use = ggplot2::theme_void(), save = NULL))
  expect_length(levels(out$data$node), 25L)
  expect_length(out$scales$get_scales("fill")$palette(25L), 25L)
})

test_that("Stop checking for shared Sankey stages after a distinct second column", {
  d <- data.frame(a = 1:1024, b = 1024:1, c = 2L)
  p <- .sankey_path_rows(d, names(d), as.character(1:1024))
  expect_identical(p$next_node[1:3], c("1024", "2", NA))
})

test_that("Rule out constant Sankey stages at a differing midpoint", {
  x <- rep(1L, 1100L)
  x[550L] <- 2L
  d <- vctrs::new_data_frame(list(a = x, b = x))
  p <- .sankey_path_rows(d, names(d), c("A", "B"))
  expect_identical(p$next_node[1099:1100], c("B", NA))
})

test_that("Reuse destination columns when reading constant Sankey stage codes", {
  d <- data.frame(a = 1:1030, b = 2L, c = 3L, d = 4L)
  p <- .sankey_path_rows(d, names(d), as.character(1:1030), c(1030L, 1L, 1L, 1L))
  expect_identical(p$next_node, rep(c("2", "3", "4", NA), 1030))
})

test_that("Recycle the final missing Sankey destination in short path binds", {
  d <- data.frame(a = 1:2, b = 2:1, c = 3L)
  p <- .sankey_path_rows(d, names(d), LETTERS[1:3])
  expect_identical(p$next_node, c("B", "C", NA, "A", "C", NA))
})

test_that("Return empty Sankey node columns before reshaping a zero-row input", {
  d <- data.frame(a = integer(), b = integer(), c = integer())
  p <- .sankey_path_rows(d, names(d), "A")
  expect_identical(p$node, factor(character(), levels = "A"))
  expect_identical(p$next_node, character())
})

test_that("Reuse the missing label mask for Sankey names and level counts", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = c("X", NA, "Z"), b = "Y")
  p <- suppressMessages(plt_sankey(d, names(d), show_text = "name",
    palette = c("red", "blue"), theme_use = ggplot2::theme_void(), save = NULL))
  expect_identical(as.character(p$data$label)[c(1, 3, 5)], c("X", "NA", "Z"))
})

test_that("Generate valid Sankey lookup positions without slicing off a missing level", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = factor(c(1:1024, NA), levels = 1:1024), b = "x")
  p <- suppressMessages(plt_sankey(d, names(d), show_text = "name",
    palette = c("red", "blue"), theme_use = ggplot2::theme_void(), save = NULL))
  expect_identical(tail(as.character(p$data$label), 2L), c("NA", "x"))
})

test_that("Strip Sankey caption keys once before checking and reusing labels", {
  skip_if_not_installed("ggsankey")
  d <- data.frame(a = sprintf("A%04d", 1:1024), b = "B")
  p <- suppressMessages(plt_sankey(d, names(d), show_text = "name", reverse_levels = FALSE,
    palette = c("red", "blue"), theme_use = ggplot2::theme_void(), save = NULL))
  expect_identical(as.character(p$data$label)[1:4], c("A0001", "B", "A0002", "B"))
})
