# =============================================================================
# plt_sankey.R -- Sankey diagram for categorical variable flows
# =============================================================================

#' Sankey Diagram for Categorical Variables
#'
#' Visualise the flow/proportion changes across multiple categorical variables
#' using a Sankey (alluvial) diagram. Each node label shows the level name,
#' count, and percentage.
#'
#' @param data A data frame. Only selected columns are retained in the plot's
#'   working data; unrelated columns do not increase the returned plot size.
#'   Missing values form separate nodes; all input rows contribute to flows
#'   and percentage denominators. SPSS user-missing codes and ranges are
#'   converted to \code{NA} before categorization, requiring \pkg{haven}.
#' @param vars Character vector selecting at least two categorical variables,
#'   displayed left-to-right in the given order. An unnamed vector contains
#'   column names and retains the existing axis labels. A named vector maps
#'   column names to display labels, e.g. \code{c(sex = "Sex", stage = "Stage")}.
#'   All names must be non-empty, unique column names; partially named vectors
#'   are not supported. Labels must be non-missing strings. Empty strings hide
#'   individual labels, and line breaks are preserved.
#'   Input names such as \code{.n}, \code{.pct}, and names ending in
#'   \code{_label} are kept separate from generated fields.
#' @param palette Colour palette name from \code{pal_get()}, or a character
#'   vector of colours. Default \code{NULL} auto-generates colours per variable
#'   using sequential HCL palettes sized to the displayed nodes, including
#'   displayed missing-value nodes and excluding unused factor levels.
#' @param reverse_levels Logical, reverse factor levels for display.
#'   Default \code{TRUE}.
#' @param show_text Single character string. Controls node label content:
#'   \itemize{
#'     \item \code{"all"} (default) — name + count + percentage, e.g.
#'       \code{"A (10, 30.3\%)"}.
#'     \item \code{"all_wrap"} — name on the first line, with count and
#'       percentage together on the second line, e.g. \code{"A"} above
#'       \code{"(10, 30.3\%)"}.
#'     \item \code{"n"} — name + count, e.g. \code{"A (10)"}.
#'     \item \code{"pct"} — name + percentage, e.g. \code{"A (30.3\%)"}.
#'     \item \code{"name"} — name only, e.g. \code{"A"}.
#'     \item \code{"none"} — hide labels without removing nodes or flows.
#'   }
#' @param flow_args Named list controlling flow ribbons:
#'   \describe{
#'     \item{\code{alpha}}{Numeric opacity in [0, 1]. Default 0.6.}
#'     \item{\code{fill}}{Single fill colour or \code{NA}. Default \code{"grey"}.}
#'     \item{\code{color}}{Single border colour or \code{NA}. Default \code{"grey80"}.}
#'     \item{\code{smooth}}{Positive finite numeric value controlling the
#'       sigmoid curve steepness in ggsankey. Default 8.}
#'   }
#' @param node_args Named list controlling nodes and flow endpoints:
#'   \describe{
#'     \item{\code{width}}{Numeric width in (0, 1], relative to adjacent
#'       x-axis positions. Default 0.4.}
#'     \item{\code{space}}{\code{NULL} for automatic spacing, or a non-negative
#'       gap in count units. Default \code{NULL}; 0 removes gaps. Labels use
#'       the resulting node centers.}
#'     \item{\code{color}}{Single border colour or \code{NA} for no border.
#'       Default \code{NA}. Node fills are controlled by \code{palette}.}
#'     \item{\code{linewidth}}{\code{NULL} to retain the backend default,
#'       or a non-negative border width in mm. Default \code{NULL}.}
#'   }
#' @param label_args Named list controlling node labels:
#'   \describe{
#'     \item{\code{size}}{Positive text size in mm. Default 3.}
#'     \item{\code{lineheight}}{Positive finite line spacing multiplier relative
#'       to text size. Default 1.2; smaller values make multiline labels more
#'       compact. Applies to boxed and plain labels, including \code{all_wrap}
#'       and category names containing line breaks. Does not set box padding.}
#'     \item{\code{hjust}}{Finite numeric horizontal justification: 0 is left,
#'       0.5 is centered, and 1 is right. Default 0.5.}
#'     \item{\code{color}}{Single text colour or \code{NA}. Default \code{"black"}.}
#'     \item{\code{box}}{Logical; use boxed labels when \code{TRUE}, plain text
#'       when \code{FALSE}. Default \code{TRUE}.}
#'     \item{\code{fill}}{Single background colour or \code{NA}, used only
#'       when \code{box = TRUE}. Default \code{"white"}.}
#'     \item{\code{alpha}}{Numeric opacity in [0, 1]. Default 1.}
#'     \item{\code{min_pct}}{Numeric proportion in [0, 1]. Show labels only
#'       when the category count divided by the number of input rows meets
#'       this threshold. Default 0; nodes and flows are never filtered.}
#'     \item{\code{pct_accuracy}}{Positive rounding accuracy in percentage
#'       points, used by styles containing percentages. Default 0.1.}
#'   }
#' @param base_size Positive base font size in points for the default theme.
#'   Default 14; ignored when \code{theme_use} is supplied.
#' @param theme_use \code{NULL} for \code{ggsankey::theme_sankey(base_size)},
#'   or a theme specification accepted by the internal \code{.resolve_theme()}
#'   resolver (theme object, function, or function name). Default \code{NULL}.
#' @param save \code{NULL}, an empty list, or a named list forwarded to
#'   \code{RegR::save_plt()}. Allowed fields are \code{filename} (required),
#'   \code{width} and \code{height} (in inches). Writes PDF only; the saver
#'   appends the extension. A \code{width} or \code{height} left out defaults
#'   to the page the plot is laid out for -- 2 in per variable and 0.5 in per
#'   level of the variable with most levels, at least 4 x 4 in, beside the
#'   measured axis text -- which every call prints with the matching
#'   \code{save} line. Saving, and the size note, need the \pkg{RegR} package.
#'
#' @return A ggplot object carrying that page size as \code{attr(p,
#'   "plot_size")}, \code{c(width, height)} in inches. A non-empty \code{save}
#'   also writes this plot to PDF.
#'
#' @details Each configuration list supports partial overrides; unknown,
#'   duplicate, and empty field names are rejected. The former top-level
#'   \code{alpha} is now \code{flow_args$alpha}; \code{width} and \code{space}
#'   are now in \code{node_args}; \code{label_size} and \code{label_hjust}
#'   are now \code{label_args$size} and \code{label_args$hjust}.
#'
#' @note Requires the \pkg{ggsankey} package
#'   (\code{pak::pak("davidsjoberg/ggsankey")}).
#'
#' @examplesIf requireNamespace("ggsankey", quietly = TRUE)
#' df <- data.frame(
#'   sex = factor(sample(c("M","F"), 200, TRUE)),
#'   stage = factor(sample(c("I","II","III"), 200, TRUE)),
#'   grade = factor(sample(c("Low","High"), 200, TRUE))
#' )
#'
#' # Basic sankey
#' plt_sankey(df, vars = c("sex", "stage", "grade"))
#'
#' # Two variables
#' plt_sankey(df, vars = c("sex", "stage"))
#'
#' # Map column names to axis labels
#' plt_sankey(df, vars = c(sex = "Sex", stage = "Disease\nstage"))
#'
#' # Custom palette
#' plt_sankey(df, vars = c("sex", "stage"), palette = "Paired")
#'
#' # Without counts in labels
#' plt_sankey(df, vars = c("sex", "stage", "grade"), show_text = "pct")
#'
#' # Count and percentage on the second line, with compact line spacing
#' plt_sankey(df, vars = c("sex", "stage", "grade"), show_text = "all_wrap",
#'            label_args = list(lineheight = 1))
#'
#' # Adjust appearance
#' plt_sankey(df, vars = c("sex", "stage"),
#'            flow_args = list(alpha = 0.4), node_args = list(width = 0.3),
#'            label_args = list(size = 4, box = FALSE, min_pct = 0.05))
#'
#' @export
#' @family plot
plt_sankey <- function(data,
                       vars,
                       palette = NULL,
                       reverse_levels = TRUE,
                       show_text = c("all", "n", "pct", "name", "all_wrap", "none"),
                       flow_args = list(alpha = 0.6, fill = "grey", color = "grey80", smooth = 8),
                       node_args = list(width = 0.4, space = NULL, color = NA, linewidth = NULL),
                       label_args = list(size = 3, lineheight = 1.2, hjust = 0.5, color = "black", box = TRUE,
                                         fill = "white", alpha = 1, min_pct = 0, pct_accuracy = 0.1),
                       base_size = 14,
                       theme_use = NULL,
                       save = list()) {

  show_text <- match.arg(show_text)

  if (!requireNamespace("ggsankey", quietly = TRUE)) {
    cli::cli_abort("Package {.pkg ggsankey} is required. Install with: {.code pak::pak('davidsjoberg/ggsankey')}")
  }

  flow_args <- .merge_args(flow_args,
    list(alpha = 0.6, fill = "grey", color = "grey80", smooth = 8), "flow_args")
  node_args <- .merge_args(node_args,
    list(width = 0.4, space = NULL, color = NA, linewidth = NULL), "node_args")
  label_args <- .merge_args(label_args,
    list(size = 3, lineheight = 1.2, hjust = 0.5, color = "black", box = TRUE,
         fill = "white", alpha = 1, min_pct = 0, pct_accuracy = 0.1), "label_args")

  is_number <- function(value, lower = -Inf, upper = Inf, positive = FALSE) {
    is.numeric(value) && !is.object(value) && is.null(dim(value)) &&
      length(value) == 1L && !is.na(value) &&
      is.finite(value) && value >= lower && value <= upper && (!positive || value > 0)
  }
  if (!is_number(flow_args$alpha, 0, 1)) cli::cli_abort("{.arg flow_args$alpha} must be in [0, 1].")
  if (!is_number(flow_args$smooth, positive = TRUE)) cli::cli_abort("{.arg flow_args$smooth} must be positive and finite.")
  if (!is_number(node_args$width, 0, 1, positive = TRUE)) cli::cli_abort("{.arg node_args$width} must be in (0, 1].")
  if (!is.null(node_args$space) && !is_number(node_args$space, 0)) cli::cli_abort("{.arg node_args$space} must be NULL or non-negative and finite.")
  if (!is.null(node_args$linewidth) && !is_number(node_args$linewidth, 0)) cli::cli_abort("{.arg node_args$linewidth} must be NULL or non-negative and finite.")
  if (!is_number(label_args$size, positive = TRUE)) cli::cli_abort("{.arg label_args$size} must be positive and finite.")
  if (!is_number(label_args$lineheight, positive = TRUE)) cli::cli_abort("{.arg label_args$lineheight} must be positive and finite.")
  if (!is_number(label_args$hjust)) cli::cli_abort("{.arg label_args$hjust} must be finite numeric.")
  if (!is_number(label_args$alpha, 0, 1)) cli::cli_abort("{.arg label_args$alpha} must be in [0, 1].")
  if (!is_number(label_args$min_pct, 0, 1)) cli::cli_abort("{.arg label_args$min_pct} must be in [0, 1].")
  if (!is_number(label_args$pct_accuracy, positive = TRUE)) cli::cli_abort("{.arg label_args$pct_accuracy} must be positive and finite.")
  if (!is.logical(label_args$box) || !is.null(dim(label_args$box)) ||
      length(label_args$box) != 1L || is.na(label_args$box)) {
    cli::cli_abort("{.arg label_args$box} must be TRUE or FALSE.")
  }
  styles <- list(flow_args = flow_args, node_args = node_args, label_args = label_args)
  for (arg in names(styles)) {
    for (field in intersect(c("color", "fill"), names(styles[[arg]]))) {
      value <- styles[[arg]][[field]]
      if (length(value) != 1L || !is.null(dim(value)) || !(is.character(value) || identical(value, NA)) ||
          inherits(try(grDevices::col2rgb(value), silent = TRUE), "try-error")) {
        cli::cli_abort("{.arg {arg}} field {.val {field}} must be one colour or NA.")
      }
    }
  }
  if (!is_number(base_size, positive = TRUE)) cli::cli_abort("{.arg base_size} must be positive and finite.")
  if (!is.logical(reverse_levels) || !is.null(dim(reverse_levels)) || length(reverse_levels) != 1L || is.na(reverse_levels)) {
    cli::cli_abort("{.arg reverse_levels} must be TRUE or FALSE.")
  }
  if (!is.null(save)) {
    if (!is.list(save)) cli::cli_abort("{.arg save} must be NULL or a named list.")
    if (length(save)) {
      save_names <- names(save)
      if (is.null(save_names) || anyNA(save_names) || any(!nzchar(save_names)) || anyDuplicated(save_names)) {
        cli::cli_abort("{.arg save} must have non-empty, unique field names.")
      }
      if (length(setdiff(save_names, c("filename", "width", "height")))) {
        cli::cli_abort("{.arg save} only accepts filename, width and height.")
      }
    }
  }

  if (!is.data.frame(data)) cli::cli_abort("{.arg data} must be a data frame.")
  if (anyNA(names(data)) || any(!nzchar(names(data))) || anyDuplicated(names(data)))
    cli::cli_abort("{.arg data} must have unique, non-missing, non-empty column names.")
  if (!is.character(vars) || !is.null(dim(vars)) || anyNA(vars))
    cli::cli_abort("{.arg vars} must be a character vector of non-missing values.")
  if (length(vars) < 2) cli::cli_abort("{.arg vars} must have at least 2 variables.")
  if (is.null(names(vars)) && (any(!nzchar(vars)) || anyDuplicated(vars)))
    cli::cli_abort("{.arg vars} must contain unique, non-empty column names.")
  var_labels <- NULL
  if (!is.null(names(vars))) {
    if (!is.character(vars) || anyNA(vars)) {
      cli::cli_abort("Named {.arg vars} must contain non-missing character labels.")
    }
    if (anyNA(names(vars)) || any(names(vars) == "") || anyDuplicated(names(vars))) {
      cli::cli_abort("Named {.arg vars} must have non-empty, unique column names.")
    }
    var_labels <- stats::setNames(unname(vars), paste0(names(vars), "_label"))
    vars <- names(vars)
  }
  complete_selection <- identical(vars, names(data))
  if (!complete_selection) {
    missing_vars <- vars[!vars %in% names(data)]
    if (length(missing_vars) > 0) cli::cli_abort("Variable{?s} not found: {.val {missing_vars}}")
  }
  data <- if (inherits(data, "data.table")) {
    vctrs::new_data_frame(stats::setNames(lapply(vars, function(nm) data[[nm]]), vars),
                          n = nrow(data))
  } else if (inherits(data, "tbl_df")) {
    as.data.frame(data[vars])
  } else if (identical(class(data), "data.frame")) {
    if (complete_selection) data else data[vars]
  } else {
    as.data.frame(data)[vars]
  }
  dimensional <- vapply(data, function(x) !is.null(dim(x)), logical(1))
  if (any(dimensional)) {
    cli::cli_abort("Selected columns {.val {vars[dimensional]}} must be one-dimensional.")
  }

  # Ensure factors
  previous_value <- previous_factor <- NULL
  for (v in vars) {
    values <- data[[v]]
    if (inherits(values, "haven_labelled_spss")) {
      if (!requireNamespace("haven", quietly = TRUE)) {
        cli::cli_abort("Interpreting SPSS user-missing values requires package {.pkg haven}.")
      }
      values <- haven::zap_missing(values)
      data[[v]] <- values
    }
    if (!is.factor(values)) {
      calendar <- identical(class(values), "Date") || identical(class(values), c("POSIXct", "POSIXt"))
      reusable <- calendar || (!is.object(values) &&
        typeof(values) %in% c("character", "logical", "integer", "double"))
      if (reusable && rlang::is_reference(values, previous_value)) {
        data[[v]] <- previous_factor
        next
      }
      if (calendar) {
        data[[v]] <- .as_factor(values)
      } else {
        labels <- .butterfly_category_labels(values)
        if (inherits(labels, "Period")) labels <- as.character(labels)
        if (identical(values, labels)) {
          data[[v]] <- if (is.object(values)) factor(values) else .as_factor(values)
        } else {
          data[[v]] <- factor(labels, levels = unique(labels[order(values, na.last = NA)]))
        }
      }
      if (reusable) {
        previous_value <- values
        previous_factor <- data[[v]]
      }
    }
  }

  # Add count + percentage labels to each variable
  default_labels <- paste0(vars, "_label")
  labels_collide <- any(default_labels %in% names(data))
  label_vars <- if (labels_collide) {
    utils::tail(make.unique(c(names(data), default_labels)), length(vars))
  } else default_labels
  if (!is.null(var_labels)) {
    names(var_labels) <- label_vars
  } else if (labels_collide) {
    var_labels <- stats::setNames(default_labels, label_vars)
  }
  node_labels <- node_pct <- vector("list", length(vars))
  observed_levels <- integer(length(vars))
  total <- nrow(data)
  label_style <- if (show_text == "none") "all" else show_text
  show_share <- label_style %in% c("all", "all_wrap", "pct")
  filter_shares <- show_text != "none" && label_args$min_pct > 0
  need_shares <- show_share || filter_shares
  offset <- 0L
  previous_stage <- previous_tally <- previous_missing <- NULL
  previous_labels <- previous_proportion <- previous_observed <- previous_node_codes <- NULL
  for (i in seq_along(vars)) {
    value <- data[[vars[i]]]
    reusable <- identical(class(value), "factor") || identical(class(value), c("ordered", "factor"))
    same_stage <- reusable && rlang::is_reference(value, previous_stage)
    if (same_stage) {
      tally <- previous_tally
      missing <- previous_missing
    } else {
      tally <- .factor_tally(value)
      missing <- total - sum(tally$counts)
      if (reverse_levels && length(tally$codes) > 1L) {
        tally$codes <- rev(tally$codes)
        tally$counts <- rev(tally$counts)
      }
      if (missing) {
        tally$codes <- c(tally$codes, NA_integer_)
        tally$counts <- c(tally$counts, missing)
      }
      if (reusable) {
        previous_stage <- value
        previous_tally <- tally
        previous_missing <- missing
      }
    }
    codes <- tally$row_codes
    observed <- tally$codes
    counts <- tally$counts
    # Work with codes so an explicit NA level remains separate from missing rows.
    stage_levels <- levels(value)
    level_count <- length(stage_levels)
    if (same_stage) {
      labels <- previous_labels
      proportion <- previous_proportion
      observed_levels[i] <- previous_observed
    } else {
      names_at <- if (!reverse_levels && length(observed) == level_count + (missing > 0L)) {
        if (missing) c(stage_levels, NA_character_) else stage_levels
      } else stage_levels[observed]
      missing_names <- anyNA(names_at)
      if (missing_names) absent <- is.na(names_at)
      observed_levels[i] <- if (missing_names) length(names_at) - sum(absent) else length(names_at)
      proportion <- if (need_shares) counts / total
      pct <- if (show_share) {
        if (length(proportion) > 1L && proportion[[1L]] == proportion[[length(proportion)]] &&
            min(proportion) == max(proportion)) {
          scales::percent(proportion[1L], accuracy = label_args$pct_accuracy)
        } else {
          shares <- if (length(proportion) >= 1024L && .pal_use_unique(proportion)) unique(proportion) else proportion
          text <- scales::percent(shares, accuracy = label_args$pct_accuracy)
          if (length(shares) == length(proportion)) text else text[match(proportion, shares)]
        }
      }
      labels <- switch(label_style,
        "all"  = sprintf("%s (%s, %s)", names_at, counts, pct),
        "all_wrap" = sprintf("%s\n(%s, %s)", names_at, counts, pct),
        "n"    = sprintf("%s (%s)", names_at, counts),
        "pct"  = sprintf("%s (%s)", names_at, pct),
        "name" = if (missing_names) replace(names_at, absent, "NA") else names_at
      )
      if (reusable) {
        previous_labels <- labels
        previous_proportion <- proportion
        previous_observed <- observed_levels[i]
      }
    }
    node_levels <- if (length(observed)) paste0(".sankey_", i, "_", seq_along(observed)) else character()
    node_labels[[i]] <- stats::setNames(labels, node_levels)
    if (filter_shares) node_pct[[i]] <- stats::setNames(proportion, node_levels)
    if (missing == total ||
        (!missing && length(observed) == 1L && (offset > 0L || level_count > 1L))) {
      data[[label_vars[i]]] <- rep.int(1L + offset, total)
      offset <- offset + length(node_levels)
      next
    }
    if (same_stage) {
      node_codes <- previous_node_codes
    } else if (!missing && length(observed) == level_count) {
      node_codes <- if (reverse_levels && length(observed) > 1L) (length(observed) + 1L) - codes else codes
    } else if (!missing && total >= 1024L && length(observed) == total &&
               (identical(codes, observed) ||
                (codes[[1L]] == observed[[total]] && codes[[total]] == observed[[1L]] &&
                 identical(codes, rev(observed))))) {
      node_codes <- if (codes[[1L]] == observed[[1L]]) seq_len(total) else seq.int(total, 1L)
    } else if (total >= 1024L && level_count > total && length(observed) - (missing > 0L) > 1L &&
               abs(observed[[length(observed) - (missing > 0L)]] - observed[[1L]]) + 1L ==
                 length(observed) - (missing > 0L)) {
      node_codes <- if (reverse_levels) observed[[1L]] - codes + 1L else codes - (observed[[1L]] - 1L)
      if (missing) node_codes[is.na(node_codes)] <- length(observed)
    } else if (!missing && total >= 1024L && level_count > total &&
               "vec_run_sizes" %in% getNamespaceExports("vctrs") &&
               (isFALSE(is.unsorted(codes)) ||
                (isTRUE(codes[[1L]] > codes[[total]]) && isFALSE(is.unsorted(-codes))))) {
      sizes <- getExportedValue("vctrs", "vec_run_sizes")(codes)
      ascending <- codes[[1L]] <= codes[[total]]
      ranks <- if (ascending == reverse_levels) seq.int(length(sizes), 1L) else seq_along(sizes)
      node_codes <- rep.int(ranks, sizes)
    } else if (level_count <= total && (!missing || length(observed) >= 1024L)) {
      lookup <- rep.int(NA_integer_, level_count)
      positions <- seq_along(observed)
      valid <- if (missing) positions[-length(positions)] else positions
      lookup[if (missing) observed[valid] else observed] <- valid
      node_codes <- lookup[codes]
      if (missing) node_codes <- pmin.int(node_codes, length(observed), na.rm = TRUE)
    } else {
      node_codes <- match(codes, observed)
    }
    if (reusable) previous_node_codes <- node_codes
    data[[label_vars[i]]] <- if (offset) node_codes + offset else node_codes
    offset <- offset + length(node_levels)
  }
  node_counts <- lengths(node_labels)
  node_labels <- unlist(node_labels)
  if (filter_shares) node_pct <- unlist(node_pct)

  # Reshape globally indexed node codes directly into the shared factor.
  all_levels <- names(node_labels) %||% character()
  plot_data <- .sankey_path_rows(data, label_vars, node_levels = all_levels, node_counts = node_counts)
  caption_codes <- as.integer(plot_data$node)
  missing_captions <- anyNA(node_labels)
  if (!missing_captions &&
      ((length(node_labels) >= 1024L && isFALSE(is.unsorted(unname(node_labels), strictly = TRUE))) ||
        !anyDuplicated(node_labels))) {
    captions <- unname(node_labels)
  } else {
    captions <- unique(if (missing_captions) unname(node_labels[!is.na(node_labels)]) else unname(node_labels))
    caption_codes <- if (!missing_captions && length(captions) == 1L && !anyNA(caption_codes)) {
      rep.int(1L, length(caption_codes))
    } else match(node_labels, captions)[caption_codes]
  }
  plot_data$label <- structure(caption_codes, levels = captions, class = "factor")

  # Generate colours (always as plain character, not palette class)
  if (is.null(palette)) {
    hcl_pals <- c("Blues", "Oranges", "Greens", "Purples", "Reds", "Grays")
    ramps <- lapply(hcl_pals[seq_len(min(length(vars), length(hcl_pals)))], function(name) {
      grDevices::colorRampPalette(as.character(pal_get(paste0("hcl_", name), n = 5))[2:4])
    })
    if (length(vars) > length(hcl_pals)) {
      stage_palette <- rep_len(seq_along(hcl_pals), length(vars))
      keys <- (stage_palette - 1L) * (as.double(max(node_counts)) + 1) + node_counts
      first <- !duplicated(keys)
      colors <- Map(function(ramp, n) ramp(n), ramps[stage_palette[first]], node_counts[first])
      mycol <- if (all(first)) unlist(colors) else unlist(colors[match(keys, keys[first])])
    } else {
      mycol <- unlist(Map(function(ramp, n) ramp(n), ramps, node_counts))
    }
  } else if (length(palette) == 1L &&
             palette %in% names(getExportedValue("UtilsR", "palette_list"))) {
    mycol <- as.character(pal_get(palette, n = length(all_levels)))
  } else {
    mycol <- rep_len(as.character(palette), length(all_levels))
  }

  # Plot
  geom_args <- list(
    flow.alpha = flow_args$alpha, flow.fill = flow_args$fill,
    flow.color = flow_args$color, smooth = flow_args$smooth,
    width = node_args$width, space = node_args$space, node.color = node_args$color
  )
  if (!is.null(node_args$linewidth)) geom_args$node.linewidth <- node_args$linewidth
  plot <- ggplot2::ggplot(plot_data, ggplot2::aes(
    x = .data[["x"]], next_x = .data[["next_x"]],
    node = .data[["node"]], next_node = .data[["next_node"]],
    fill = .data[["node"]],
    label = .data[["label"]]
  )) +
    do.call(ggsankey::geom_sankey, geom_args) +
    ggplot2::scale_fill_manual(values = mycol) +
    (if (is.null(theme_use)) ggsankey::theme_sankey(base_size = base_size) else .resolve_theme(theme_use)) +
    ggplot2::labs(x = NULL, y = NULL) +
    ggplot2::theme(legend.position = "none")

  if (!is.null(var_labels)) {
    plot <- plot + ggplot2::scale_x_discrete(labels = var_labels)
  }

  eligible_labels <- if (filter_shares &&
                         !isTRUE(min(node_pct) >= label_args$min_pct)) {
    node_pct >= label_args$min_pct
  }
  if (show_text != "none" && (is.null(eligible_labels) || any(eligible_labels))) {
    # Filter labels only after node positions have been computed from all rows.
    nodes <- plot
    nodes$layers <- plot$layers[2L]
    label_data <- ggplot2::ggplot_build(nodes)$data[[1L]]
    node <- label_data$node
    positions <- if (is.factor(node) && identical(levels(node), all_levels)) {
      as.integer(node)
    } else match(as.character(node), all_levels)
    labels <- unname(node_labels[positions])
    keep <- !is.na(labels)
    if (!is.null(eligible_labels)) keep <- keep & unname(eligible_labels[positions])
    if (!all(keep)) {
      label_data <- label_data[keep, , drop = FALSE]
      positions <- positions[keep]
      labels <- labels[keep]
    }
    if (nrow(label_data)) {
      stage_codes <- if (length(positions) < length(node_labels) / 8L) {
        findInterval(positions - 1L, cumsum(node_counts)) + 1L
      } else rep.int(seq_along(node_counts), node_counts)[positions]
      label_data$x <- structure(stage_codes, levels = levels(plot_data[["x"]]),
                                class = "factor")
      label_data$label <- labels
      label_data$y <- (label_data$ymin + label_data$ymax) / 2
      label_geom <- if (label_args$box) ggplot2::geom_label else ggplot2::geom_text
      label_params <- list(
        data = label_data,
        mapping = ggplot2::aes(x = .data[["x"]], y = .data[["y"]], label = .data[["label"]]),
        inherit.aes = FALSE, size = label_args$size, lineheight = label_args$lineheight,
        hjust = label_args$hjust,
        color = label_args$color, alpha = label_args$alpha
      )
      if (label_args$box) label_params$fill <- label_args$fill
      plot <- plot + do.call(label_geom, label_params)
    }
  }
  n_level <- max(observed_levels)
  .save_sized(plot, save, c(max(4, 2 * length(vars)), max(4, 0.5 * n_level)),
              lead = "Sankey diagram laid out for",
              filename = "Figure X. Sankey diagram.pdf")
}

.sankey_path_rows <- function(data, stages, node_levels = NULL, node_counts = NULL) {
  stage_ids <- seq_along(stages)
  n <- nrow(data)
  stage <- if (n == 1L) stage_ids else rep.int(stage_ids, n)
  stage_levels <- if (n) stages else character()
  indexed <- !is.null(node_levels)
  missing_node <- if (indexed) NA_integer_ else NA_character_
  columns <- if (identical(class(data), "data.frame") && identical(stages, names(data)) &&
                 !anyDuplicated(stages) && !anyNA(stages) && all(nzchar(stages))) {
    unname(as.list(data))
  } else unname(data[stages])
  if (!indexed) {
    previous <- previous_labels <- NULL
    columns <- lapply(columns, function(value) {
      if (is.character(value) && is.null(attributes(value))) return(value)
      if (!is.null(previous) && rlang::is_reference(value, previous)) return(previous_labels)
      labels <- as.character(value)
      if (identical(class(value), "factor") || identical(class(value), c("ordered", "factor"))) {
        previous <<- value
        previous_labels <<- labels
      }
      labels
    })
  }
  two_stages <- length(columns) == 2L && n > 1L
  fill_successors <- indexed && length(columns) >= 2L && n >= 1024L
  constant <- if (fill_successors && !is.null(node_counts)) node_counts == 1L
  all_known_constant <- !is.null(constant) && all(constant)
  shared_columns <- !all_known_constant && n >= 1024L && length(columns) >= 2L &&
    rlang::is_reference(columns[[2L]], columns[[1L]]) &&
    (two_stages || all(vapply(columns[-(1:2)], rlang::is_reference, logical(1L), y = columns[[1L]])))
  if (fill_successors && is.null(constant)) {
    stage_is_constant <- function(codes) {
      isTRUE(codes[[1L]] == codes[[n]] && codes[[1L]] == codes[[n %/% 2L]] &&
             min(codes) == max(codes))
    }
    constant <- if (shared_columns) rep.int(stage_is_constant(columns[[1L]]), length(columns)) else
      vapply(columns, stage_is_constant, logical(1L))
  }
  pattern <- if (fill_successors && (all_known_constant || (is.null(node_counts) && all(constant)))) {
    if (shared_columns && is.integer(columns[[1L]]) && !is.object(columns[[1L]])) {
      rep.int(columns[[1L]][[1L]], length(columns))
    } else if (all(vapply(columns, is.integer, logical(1L)))) {
      vapply(columns, `[[`, integer(1L), 1L, USE.NAMES = FALSE)
    } else unlist(lapply(columns, `[`, 1L), use.names = FALSE)
  }
  same_columns <- shared_columns && !length(pattern)
  nodes <- if (!n && length(columns)) {
    if (indexed) integer() else character()
  } else if (length(pattern)) {
    rep.int(pattern, n)
  } else if (two_stages) {
    values <- rbind(columns[[1L]], columns[[2L]], deparse.level = 0L)
    dim(values) <- NULL
    values
  } else if (same_columns) {
    rep(columns[[1L]], each = length(columns))
  } else if (length(columns) == 1L) unname(columns[[1L]]) else if (n == 1L && length(columns)) {
    unlist(columns, use.names = FALSE)
  } else {
    values <- do.call(rbind, columns)
    if (is.null(values)) {
      character()
    } else {
      dim(values) <- NULL
      values
    }
  }
  successors <- if (length(stage_ids) == 1L) NA_integer_ else if (length(stage_ids)) {
    c(stage_ids[-1L], NA_integer_)
  } else integer()
  next_stage <- if (n == 1L) successors else rep.int(successors, n)
  targets <- if (fill_successors && !two_stages && !length(pattern) &&
                 !same_columns && all(constant[-1L])) {
    destinations <- columns[-1L]
    if (all(vapply(destinations, is.integer, logical(1L)))) {
      vapply(destinations, `[[`, integer(1L), 1L, USE.NAMES = FALSE)
    }
  }
  next_node <- if (!n && length(columns)) {
    if (indexed) integer() else character()
  } else if (length(pattern)) {
    rep.int(c(node_levels[pattern[-1L]], NA_character_), n)
  } else if (same_columns && !two_stages) {
    labels <- if (indexed) {
      rep(node_levels[columns[[1L]]], each = length(columns))
    } else nodes
    labels[seq.int(length(columns), length(labels), by = length(columns))] <- NA_character_
    labels
  } else if (length(columns) == 1L) {
    rep.int(missing_node, n)
  } else if (n == 1L && length(columns)) {
    c(nodes[-1L], missing_node)
  } else if (two_stages && fill_successors && constant[[2L]]) {
    rep.int(c(node_levels[[columns[[2L]][[1L]]]], NA_character_), n)
  } else if (two_stages) {
    destination <- if (indexed) node_levels[columns[[2L]]] else columns[[2L]]
    labels <- rbind(destination, NA_character_, deparse.level = 0L)
    dim(labels) <- NULL
    labels
  } else if (length(targets)) {
    rep.int(c(unname(node_levels[targets]), NA_character_), n)
  } else if (fill_successors) {
    labels <- rep.int(NA_character_, length(nodes))
    width <- length(columns)
    for (j in seq_len(length(columns) - 1L)) {
      codes <- columns[[j + 1L]]
      slots <- seq.int(j, length(nodes), by = width)
      labels[slots] <- if (constant[[j + 1L]]) node_levels[[codes[[1L]]]] else node_levels[codes]
    }
    labels
  } else if (length(columns)) {
    next_nodes <- do.call(rbind, c(columns[-1L], list(missing_node)))
    dim(next_nodes) <- NULL
    next_nodes
  } else character()
  if (indexed) {
    nodes <- structure(nodes, levels = node_levels, class = "factor")
    if (!fill_successors && !two_stages) next_node <- node_levels[next_node]
  }
  tibble::tibble(
    x = structure(stage, levels = stage_levels, class = "factor"), node = nodes,
    next_x = structure(next_stage, levels = stage_levels, class = "factor"),
    next_node = next_node
  )
}
