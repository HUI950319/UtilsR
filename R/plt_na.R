# =============================================================================
# plt_na.R -- Missing-value pattern plot
# =============================================================================

#' Plot Missing Values
#'
#' Create a missing-value matrix, a missing-percentage bar chart, or one of
#' two combined layouts for a data frame or an `mlr3::Task`.
#' Use [plt_upset()] with `levels = NA` to visualise joint missing-value
#' patterns across selected variables.
#'
#' @param data A data frame, tibble, or object inheriting from `Task`.
#'   Missing values follow each original column's \code{is.na()} method,
#'   including SPSS user-missing codes and ranges. An explicit factor NA level
#'   remains a category. Methods for stored integer64 and time-span columns
#'   are loaded before inspection. Columns must be one-dimensional and have
#'   unique, non-missing, non-empty names; matrix and array columns are rejected.
#' @param name.map Optional named character vector used to replace variable
#'   names in the plot. Names must be the original variable names. Distinct
#'   variables may share a displayed label without being merged. Mapping keys
#'   must be unique, non-missing and non-empty.
#' @param miss_palette Character vector of at least three colours. The first
#'   colour represents present values, the second represents missing values,
#'   and the third colours the 30% reference line. Defaults to the first three
#'   colours of [pal_lancet()]. Names attached to the colours are ignored.
#' @param output Plot layout to return. One of `"both"` (missingness matrix on
#'   the left and percentages on the right), `"both_reverse"` (percentages on
#'   the left and matrix on the right), `"matrix"`, or `"percentage"`.
#' @param sort Variable order by missing rate: `"desc"` (default, largest to
#'   smallest) or `"asc"` (smallest to largest).
#'   Percentage labels below 0.01\% or above 99.99\% use bounds so positive
#'   missingness does not display as zero or incomplete missingness as 100\%.
#'
#' @param save \code{NULL}, an empty list (default), or a named list forwarded
#'   to \code{RegR::save_plt()} for PDF output: \code{filename} and optionally
#'   \code{width} and \code{height}. A \code{width} or \code{height} left out
#'   defaults to the page the plot is laid out for -- 0.3 in per variable (at
#'   least 3 in) tall, with a 5 in matrix panel and a 3.5 in percentage panel,
#'   beside the measured axis text, strips and legend -- which every call prints
#'   with the matching \code{save} line; with no missing values there is no
#'   file. Saving, and the size note, need the \pkg{RegR} package.
#'
#' @return A single ggplot-compatible object, carrying that page size as
#'   \code{attr(p, "plot_size")}, \code{c(width, height)} in inches. Combined
#'   outputs return a patchwork object, which inherits from ggplot. Returns
#'   `NULL` with a warning when no missing values are found.
#'
#' @examples
#' dat <- data.frame(age = c(30, NA, 50), marker = c(NA, 2, 3))
#' plt_na(dat, output = "percentage")
#'
#' \donttest{
#' if (requireNamespace("ToyData", quietly = TRUE)) {
#'   plt_na(ToyData::oc)
#'   plt_na(ToyData::oc, output = "both_reverse")
#'   plt_na(ToyData::oc, output = "matrix")
#'   plt_na(ToyData::oc, output = "percentage", sort = "asc")
#' }
#'
#' if (requireNamespace("ToyData", quietly = TRUE) &&
#'     requireNamespace("ggVennDiagram", quietly = TRUE)) {
#'   plt_upset(
#'     ToyData::oc0,
#'     vars = c("BMI_1", "BMI_2", "BMI_3"),
#'     levels = NA,
#'     output = "upset"
#'   )
#' }
#' }
#'
#' @seealso [fmt_strip()], [plt_upset()]
#' @export
#' @family inspect
plt_na <- function(
    data,
    name.map = NULL,
    miss_palette = as.character(pal_lancet[c(1, 2, 3)]),
    output = c("both", "both_reverse", "matrix", "percentage"),
    sort = c("desc", "asc"),
    save = list()) {
  output <- match.arg(output)
  sort <- match.arg(sort)
  if (!is.character(miss_palette) || !is.null(dim(miss_palette)) || length(miss_palette) < 3L)
    cli::cli_abort("{.arg miss_palette} must contain at least three colours in a vector.")
  miss_palette <- unname(miss_palette[seq_len(3L)])
  tryCatch(grDevices::col2rgb(miss_palette, alpha = TRUE), error = function(e) {
    cli::cli_abort("{.arg miss_palette} must contain valid R colours.", parent = e)
  })

  if (!is.null(name.map) &&
      (!is.character(name.map) || !is.null(dim(name.map)) ||
       is.null(names(name.map)) || anyNA(names(name.map)) ||
       any(!nzchar(names(name.map))) || anyDuplicated(names(name.map)))) {
    cli::cli_abort("{.arg name.map} must have unique, non-missing, non-empty names and be a character vector.")
  }

  if (inherits(data, "Task")) {
    df <- data$data()
  } else if (is.data.frame(data)) {
    df <- data
  } else {
    cli::cli_abort("{.arg data} must be a data.frame, tibble, or Task object.")
  }

  if (!inherits(df, "data.table") && !identical(class(df), c("tbl_df", "tbl", "data.frame")))
    df <- as.data.frame(df)
  if (nrow(df) == 0L) {
    cli::cli_abort("{.arg data} must contain at least one observation.")
  }
  if (anyNA(names(df)) || any(!nzchar(names(df))) || anyDuplicated(names(df))) {
    cli::cli_abort("{.arg data} must have unique, non-missing, non-empty column names.")
  }
  unsupported <- vapply(df, function(x) !is.null(dim(x)), logical(1))
  if (any(unsupported)) {
    cli::cli_abort("Columns must be one-dimensional; unsupported columns: {.val {names(df)[unsupported]}}.")
  }

  keep_masks <- output != "percentage"
  all_missing_mask <- NULL
  column_missing <- function(x) {
    pkg <- if (is.object(x) || isS4(x)) {
      if (inherits(x, "integer64")) "bit64" else
        if (inherits(x, "haven_labelled")) "haven" else
          if (inherits(x, c("Duration", "Period", "Interval"))) "lubridate"
    }
    if (!is.null(pkg) && !requireNamespace(pkg, quietly = TRUE)) {
      cli::cli_abort("Inspecting {.cls {class(x)[1]}} columns requires package {.pkg {pkg}}.")
    }
    ordinary_factor <- identical(class(x), "factor") ||
      identical(class(x), c("ordered", "factor"))
    codes <- if (ordinary_factor && nlevels(x) > 0L) unclass(x)
    all_missing_factor <- ordinary_factor && (is.null(codes) ||
      (length(x) >= 1024L && is.na(codes[[1L]]) &&
       is.na(codes[[length(x)]]) && is.na(codes[[length(x) %/% 2L]]) &&
       max(0L, codes, na.rm = TRUE) == 0L))
    if (all_missing_factor) {
      if (!keep_masks) return(length(x))
      if (is.null(all_missing_mask)) all_missing_mask <<- rep.int(TRUE, length(x))
      return(all_missing_mask)
    }
    if (keep_masks && is.null(attributes(x)) &&
        (is.logical(x) || is.integer(x) || is.double(x)) && length(x) >= 1024L &&
        is.na(x[[1L]]) && is.na(x[[length(x)]]) && is.na(x[[length(x) %/% 2L]]) &&
        min(Inf, x, na.rm = TRUE) == Inf &&
        (is.integer(x) || is.logical(x) || max(-Inf, x, na.rm = TRUE) == -Inf)) {
      if (is.null(all_missing_mask)) all_missing_mask <<- rep.int(TRUE, length(x))
      return(all_missing_mask)
    }
    if (!keep_masks && !is.object(x) && (is.logical(x) || (is.numeric(x) && !is.complex(x)))) {
      n <- length(x)
      if (n >= 1024L && is.na(x[[1L]]) && is.na(x[[n]])) return(.count_missing_values(x))
    }
    if (!keep_masks && !ordinary_factor && is.object(x)) {
      time_count <- .native_time_na(x, count = TRUE)
      if (!is.null(time_count)) return(time_count)
    }
    known_missing <- if (ordinary_factor) {
      is.na(codes[[length(codes)]]) || anyNA(codes)
    } else if (!is.object(x) && is.atomic(x) && !is.expression(x)) {
      (length(x) && is.na(x[[length(x)]])) || anyNA(x)
    } else if (keep_masks) .native_time_na(x)
    if (isFALSE(known_missing)) return(if (keep_masks) NULL else 0L)
    if (keep_masks && !is.null(all_missing_mask) && isTRUE(known_missing) &&
        !ordinary_factor && is.object(x) && length(x) >= 1024L &&
        is.null(names(x)) && is.null(dim(x))) {
      raw <- unclass(x)
      if (is.na(raw[[1L]]) && is.na(raw[[length(raw)]]) && is.na(raw[[length(raw) %/% 2L]]) &&
          min(Inf, raw, na.rm = TRUE) == Inf &&
          (is.integer(raw) || max(-Inf, raw, na.rm = TRUE) == -Inf)) {
        return(all_missing_mask)
      }
    }
    mask <- if (ordinary_factor) {
      is.na(codes)
    } else if (is.object(x) && !is.null(known_missing)) {
      is.na(unclass(x))
    } else is.na(if (is.expression(x)) as.list(x) else x)
    if (keep_masks) {
      if (isTRUE(known_missing) && is.null(attributes(mask)) && length(mask) &&
          isTRUE(mask[[1L]] && mask[[length(mask)]] && mask[[(length(mask) + 1) %/% 2L]]) &&
          all(mask)) {
        if (is.null(all_missing_mask)) all_missing_mask <<- mask
        return(all_missing_mask)
      }
      if (isTRUE(known_missing) || any(mask)) mask else NULL
    } else sum(mask)
  }
  previous_column <- previous_missing <- NULL
  inspect_column <- function(x) {
    reusable <- length(x) >= 1024L &&
      ((is.null(attributes(x)) && typeof(x) %in% c("logical", "integer", "double", "character")) ||
       identical(class(x), "factor") || identical(class(x), c("ordered", "factor")) ||
       identical(class(x), "Date") || identical(class(x), c("POSIXct", "POSIXt")) ||
       identical(class(x), "difftime") || identical(class(x), c("hms", "difftime")))
    if (reusable && rlang::is_reference(x, previous_column)) return(previous_missing)
    value <- column_missing(x)
    if (reusable) {
      previous_column <<- x
      previous_missing <<- value
    }
    value
  }
  if (keep_masks) {
    missing_data <- lapply(df, inspect_column)
    previous_mask <- NULL
    previous_total <- 0L
    missing_counts <- vapply(missing_data, function(mask) {
      if (is.null(mask)) return(0L)
      if (!is.null(all_missing_mask) && rlang::is_reference(mask, all_missing_mask)) {
        return(length(mask))
      }
      if (length(mask) < 1024L) return(sum(mask))
      if (rlang::is_reference(mask, previous_mask)) return(previous_total)
      previous_mask <<- mask
      previous_total <<- sum(mask)
      previous_total
    }, integer(1L))
  } else {
    missing_counts <- vapply(df, inspect_column, integer(1))
  }

  map_name <- function(x) {
    if (is.null(name.map)) {
      return(x)
    }
    mapped <- if (identical(names(name.map), x)) unname(name.map) else unname(name.map[x])
    if (anyNA(mapped)) {
      missing <- is.na(mapped)
      if (is.null(attributes(mapped)) && all(missing)) return(x)
      mapped[missing] <- x[missing]
    }
    mapped
  }

  missing_at <- which(missing_counts > 0L)
  all_selected <- length(missing_at) == length(missing_counts)
  missing_vars <- if (all_selected) names(missing_counts) else names(missing_counts)[missing_at]
  if (length(missing_vars) == 0L) {
    warning("No missing values found in the dataset.", call. = FALSE)
    return(NULL)
  }

  counts <- if (length(missing_counts) == 1L) missing_counts else if (length(missing_at) == 1L) {
    missing_counts[missing_at]
  } else {
    by_name <- order(missing_vars, method = "radix")
    missing_counts[if (all_selected) by_name else missing_at[by_name]]
  }
  count_bounds <- if (length(counts) == 1L) rep.int(counts[[1L]], 2L) else
    c(min(counts), max(counts))
  descending <- identical(sort, "desc")
  ordered <- count_bounds[1L] == count_bounds[2L] ||
    (length(counts) >= 32L &&
       (if (descending) counts[[1L]] >= counts[[length(counts)]] else
         counts[[1L]] <= counts[[length(counts)]]) &&
       !is.unsorted(if (descending) -counts else counts))
  ordering <- if (ordered) seq_along(counts) else if (length(counts) == 2L) {
    if ((counts[[1L]] > counts[[2L]]) == descending) 1:2 else 2:1
  } else order(counts, decreasing = descending)
  ordered_names <- if (ordered) names(counts) else names(counts)[ordering]
  display_labels <- map_name(ordered_names)
  variable_levels <- if (!is.null(name.map) && length(display_labels) > 1L && anyDuplicated(display_labels)) {
    make.unique(display_labels)
  } else display_labels
  names(display_labels) <- variable_levels
  variable_keys <- stats::setNames(variable_levels, ordered_names)

  missing_summary <- if (output != "matrix") {
    n_rows <- nrow(df)
    if (count_bounds[1L] == n_rows) {
      numbers <- unname(counts)
      columns <- seq_along(counts)
      isna <- rep.int(TRUE, length(counts))
    } else {
      numbers <- if (count_bounds[1L] == count_bounds[2L] && length(counts) > 1L) {
        rep.int(c(n_rows - counts[[1L]], counts[[1L]]), length(counts))
      } else as.vector(rbind(n_rows - counts, counts))
      if (count_bounds[2L] < n_rows) {
        columns <- rep(seq_along(counts), each = 2L)
        isna <- rep.int(c(FALSE, TRUE), length(counts))
      } else {
        included <- which(numbers > 0)
        numbers <- numbers[included]
        columns <- (included + 1L) %/% 2L
        isna <- included %% 2L == 0L
      }
    }
    codes <- if (!ordered && length(ordering) > 2L && is.unsorted(ordering)) {
      inverse <- integer(length(ordering))
      inverse[ordering] <- seq_along(ordering)
      inverse
    } else ordering
    tibble::tibble(
      name = if (length(columns) == length(counts)) names(counts) else names(counts)[columns],
      isna = isna,
      num = numbers,
      total = n_rows,
      pct = numbers / n_rows * 100,
      label = structure(if (length(columns) == length(codes)) codes else codes[columns],
                        levels = variable_levels, class = "factor")
    )
  }

  .plt_na_plot(
    missing_data = if (keep_masks) vctrs::new_data_frame(
      if (all_selected) missing_data else missing_data[missing_at], n = nrow(df)
    ),
    missing_summary = missing_summary,
    missing_vars = missing_vars,
    variable_levels = variable_levels,
    display_labels = display_labels,
    variable_keys = variable_keys,
    miss_palette = miss_palette,
    output = output,
    save = save,
    all_missing = count_bounds[1L] == nrow(df)
  )
}

# Construct returned plots without retaining the original input frame.
.plt_na_plot <- function(missing_data, missing_summary, missing_vars,
                         variable_levels, display_labels, variable_keys,
                         miss_palette, output, save, all_missing = FALSE) {
  force(missing_data)
  force(missing_summary)
  force(missing_vars)
  force(variable_levels)
  force(display_labels)
  force(variable_keys)
  force(miss_palette)
  force(output)
  force(save)
  force(all_missing)

  fill_values <- c("FALSE" = miss_palette[1], "TRUE" = miss_palette[2])
  fill_labels <- c("FALSE" = "Present", "TRUE" = "Missing")
  combined_gap <- 2

  build_percentage_plot <- function(
      reverse = FALSE,
      combined = FALSE,
      gap_side = NULL) {
    common_layers <- list(
      ggplot2::geom_bar(
        ggplot2::aes(
          x = .data[["label"]],
          y = .data[["pct"]],
          fill = .data[["isna"]]
        ),
        stat = "identity",
        alpha = 0.8
      ),
      ggplot2::geom_hline(
        yintercept = 30,
        color = miss_palette[3],
        linetype = "dashed",
        linewidth = 1
      ),
      ggplot2::scale_fill_manual(
        name = "",
        values = fill_values,
        labels = fill_labels
      ),
      ggplot2::scale_x_discrete(
        limits = rev(variable_levels),
        labels = display_labels,
        expand = c(0, 0)
      ),
      ggplot2::coord_flip(),
      ggplot2::labs(y = "Percentage of missing values", x = NULL),
      theme_my()
    )

    y_scale <- if (reverse) {
      ggplot2::scale_y_continuous(
        trans = "reverse",
        limits = c(100, 0),
        oob = scales::oob_squish,
        breaks = seq(0, 100, 25),
        expand = c(0, 0)
      )
    } else {
      ggplot2::scale_y_continuous(
        limits = c(0, 100),
        oob = scales::oob_squish,
        breaks = seq(0, 100, 25),
        expand = c(0, 0)
      )
    }

    plot <- ggplot2::ggplot(missing_summary) +
      common_layers +
      ggplot2::geom_label(
        data = \(x) x[which(x[["isna"]]), , drop = FALSE],
        ggplot2::aes(
          label = ifelse(.data[["pct"]] > 0 & .data[["pct"]] < 0.01, "<0.01%",
            ifelse(.data[["pct"]] < 100 & .data[["pct"]] > 99.99, ">99.99%",
                   paste0(round(.data[["pct"]], 2), "%"))),
          x = .data[["label"]],
          y = if (reverse) {
            pmax(.data[["pct"]] - 2.8, 2.8)
          } else {
            pmin(.data[["pct"]] + 2.8, 97.2)
          }
        ),
        hjust = "inward",
        vjust = 0.5,
        size = 3,
        color = "black"
      ) +
      y_scale

    if (combined) {
      plot_margin <- ggplot2::margin(0, 0, 0, 0, "pt")
      if (identical(gap_side, "left")) {
        plot_margin <- ggplot2::margin(0, 0, 0, combined_gap, "pt")
      } else if (identical(gap_side, "right")) {
        plot_margin <- ggplot2::margin(0, combined_gap, 0, 0, "pt")
      }
      combined_theme <- list(
        legend.position = "top",
        panel.spacing = grid::unit(0, "pt"),
        plot.margin = plot_margin
      )
      if (!reverse) {
        combined_theme$axis.text.y <- ggplot2::element_blank()
        combined_theme$axis.ticks.y <- ggplot2::element_blank()
      }
      plot <- plot + do.call(ggplot2::theme, combined_theme)
    }

    plot
  }

  build_matrix_plot <- function(
      show_legend = FALSE,
      show_y_labels = TRUE,
      gap_side = NULL) {
    n <- nrow(missing_data)
    n_vars <- length(missing_vars)
    if (n_vars == 1L) {
      value <- unname(missing_data[[1L]])
      row_ids <- seq_len(n)
    } else {
      row_ids <- rep(seq_len(n), each = n_vars)
      if (all_missing) {
        value <- rep.int(TRUE, as.double(n) * n_vars)
      } else if (n >= 1024L &&
                 all(vapply(missing_data[-1L], identical, logical(1L), y = missing_data[[1L]]))) {
        value <- rep(unname(missing_data[[1L]]), each = n_vars)
      } else {
        value <- do.call(rbind, unname(missing_data))
        dim(value) <- NULL
      }
    }
    axis_labels <- if (identical(names(variable_keys), missing_vars)) variable_levels else
      unname(variable_keys[missing_vars])
    labels <- if (identical(axis_labels, variable_levels)) {
      structure(seq_along(axis_labels), levels = variable_levels, class = "factor")
    } else factor(axis_labels, levels = variable_levels)
    matrix_data <- tibble::tibble(
      id = row_ids,
      name = rep.int(missing_vars, n),
      value = value,
      isna = value,
      label = rep.int(labels, n)
    )

    plot_margin <- ggplot2::margin(0, 0, 0, 0, "pt")
    if (identical(gap_side, "left")) {
      plot_margin <- ggplot2::margin(0, 0, 0, combined_gap, "pt")
    } else if (identical(gap_side, "right")) {
      plot_margin <- ggplot2::margin(0, combined_gap, 0, 0, "pt")
    }

    plot <- ggplot2::ggplot(
      matrix_data,
      ggplot2::aes(
        x = .data[["label"]],
        y = .data[["id"]],
        fill = .data[["isna"]]
      )
    ) +
      ggplot2::geom_tile(alpha = 0.8, colour = "black") +
      ggplot2::scale_fill_manual(
        name = "",
        values = fill_values,
        labels = fill_labels
      ) +
      ggplot2::scale_x_discrete(
        limits = rev(variable_levels),
        labels = display_labels,
        expand = c(0.03, 0)
      ) +
      ggplot2::scale_y_continuous(
        limits = c(0.5, nrow(missing_data) + 0.5),
        expand = c(0, 0)
      ) +
      ggplot2::coord_flip() +
      ggplot2::labs(x = NULL, y = "Case Number") +
      theme_my() +
      ggplot2::theme(
        legend.position = if (show_legend) "right" else "none",
        panel.spacing = grid::unit(0, "pt"),
        plot.margin = plot_margin
      )

    if (!show_y_labels) {
      plot <- plot + ggplot2::theme(
        axis.text.y = ggplot2::element_blank(),
        axis.ticks.y = ggplot2::element_blank()
      )
    }

    plot
  }

  rows_h <- max(3, 0.3 * length(missing_vars))
  finish <- function(p, panel) {
    .save_sized(p, save, panel, lead = "missing-value plot laid out for",
                filename = "Figure X. Missing values.pdf")
  }
  if (output == "percentage") {
    return(finish(UtilsR::fmt_strip(
      build_percentage_plot(),
      label = "Percentage of Missing Values"
    ), c(3.5, rows_h)))
  }

  reverse <- output == "both_reverse"
  combined_output <- output %in% c("both", "both_reverse")
  matrix_gap_side <- if (combined_output) {
    if (reverse) "left" else "right"
  }

  matrix_plot <- build_matrix_plot(
    show_legend = output == "matrix",
    show_y_labels = output != "both_reverse",
    gap_side = matrix_gap_side
  )
  missing_data <- NULL
  if (output == "matrix") {
    return(finish(UtilsR::fmt_strip(
      matrix_plot,
      label = "Distribution of Missing Values"
    ), c(5, rows_h)))
  }

  percentage_plot <- build_percentage_plot(
    reverse = reverse,
    combined = TRUE,
    gap_side = if (reverse) "right" else "left"
  )

  if (reverse) {
    combined_plot <- patchwork::wrap_plots(
      percentage_plot,
      matrix_plot,
      ncol = 2
    )
    strip_labels <- c(
      "Percentage of Missing Values",
      "Distribution of Missing Values"
    )
  } else {
    combined_plot <- patchwork::wrap_plots(
      matrix_plot,
      percentage_plot,
      ncol = 2
    )
    strip_labels <- c(
      "Distribution of Missing Values",
      "Percentage of Missing Values"
    )
  }

  finish(UtilsR::fmt_strip(combined_plot, label = strip_labels),
         c(4.25, rows_h))
}
