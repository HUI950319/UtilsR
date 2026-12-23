# =============================================================================
# PlotRank.R -- Rank scatter plot for per-group ranked measurements
# =============================================================================
#
# Architecture (2 layers):
#
#   L1  PlotRank(data, group_col, name_col, value_col, ...)  -- public API
#         +-- L2  .pr_parse()    normalise input -> named numeric vectors
#         +-- L2  .pr_single()   single-panel rank scatter
#         +-- L2  .pr_facet()    faceted multi-panel rank scatter
# =============================================================================

#' Rank Scatter Plot
#'
#' Ranks features (genes, pathways, regulons, etc.) by their scores and
#' highlights the top-ranked ones with coloured points and text labels.
#' Designed for DNN model interpretation outputs (Integrated Gradients
#' importance scores) but works with any named score data.
#'
#' @param data Input data in one of the following formats:
#'   \describe{
#'     \item{data.frame}{Must contain columns specified by \code{name_col}
#'       and \code{value_col}.  If \code{group_col} exists, a faceted
#'       multi-panel plot is produced.}
#'     \item{Named numeric vector}{Values are scores; names are feature
#'       labels.  Produces a single-panel plot.}
#'     \item{Matrix}{Rows = features, columns = groups (e.g. cell types).
#'       Use \code{groups} to select specific columns.}
#'   }
#'   Scores must be one-dimensional real numeric values. Numeric haven
#'   labelled scores are supported, with class-defined missing values
#'   (including SPSS user missings) excluded before ranking. Matrix and list
#'   columns, integer64, time classes and complex scores are not supported;
#'   convert them explicitly after choosing units and checking precision.
#' @param group_col Column name for the grouping variable (e.g. cell type).
#'   Default \code{"cell_type"}.  Ignored for vector / matrix input.
#'   Distinct grouping values must have unique character labels. Values with
#'   identical labels (for example, very close numeric values) are rejected;
#'   explicitly assign unique character labels before plotting.
#' @param name_col Column name for the feature names.
#'   Default \code{"gene"}.  Ignored for vector / matrix input.
#' @param value_col Column name for the numeric scores.
#'   Default \code{"importance"}.  Ignored for vector / matrix input.
#' @param groups Character vector of groups to plot (for matrix or
#'   data.frame input).  \code{NULL} (default) = all groups.
#'   Groups without non-missing scores are skipped. An error is raised when
#'   no valid scores remain after group selection.
#' @param group_levels Character vector specifying display order.
#'   \code{NULL} = data appearance order or factor levels.
#' @param top_n Single finite non-negative integer. Number of top-ranked
#'   features to highlight per group. Default \code{5}; \code{0} highlights
#'   no features. Fractional values are rejected instead of truncated.
#' @param max_show Single finite positive integer. Maximum features to display
#'   per panel. Default \code{200}. Fractional values are rejected instead
#'   of truncated.
#' @param value_scale Per-group score scaling strategy. Three options:
#'   \describe{
#'     \item{\code{"none"} (default)}{No scaling; raw scores are plotted as-is.}
#'     \item{\code{"group"}}{Scale each group independently to \code{[0, 1]}
#'       using the group's full value range from the \strong{original} data
#'       (before \code{max_show} truncation). Useful when absolute score
#'       magnitudes differ greatly across groups.}
#'     \item{\code{"top_n"}}{Scale each group to \code{[0, 1]} using only the
#'       displayed (post-\code{max_show}) values. Stretches the visible range
#'       within each panel to maximise visual separation.}
#'   }
#'   Extreme finite ranges are rescaled before subtraction to avoid overflow.
#' @param highlight_color Colour for top-ranked points.
#'   Default \code{"#007D9B"}.
#' @param base_color Colour for remaining points.
#'   Default \code{"#BECEE3"}.
#' @param label_size Numeric. Text label size. Default \code{4}.
#' @param point_size Numeric. Point size. Default \code{3}.
#' @param title Character. Plot title. \code{NULL} = auto.
#' @param ylab Character. Y-axis label. Default \code{"Importance"}.
#' @param base_size Numeric. Base font size. Default \code{12}.
#' @param ncol Single finite positive integer. Number of columns in faceted
#'   layout. Default \code{4}; \code{NULL} uses an automatic layout.
#'   Invalid values are rejected for both single-panel and faceted inputs.
#'   Must be within the faceting backend's supported whole-number range.
#' @param clean_names Logical. Strip common prefixes (\code{HALLMARK_},
#'   \code{KEGG_}, etc.) and replace underscores with spaces.
#'   Default \code{TRUE}.
#' @param return_type What to return: \code{"plot"} (default),
#'   \code{"data"} (the ranked data.frame), or \code{"both"}.
#' @param filename Output file path. \code{NULL} = no save.
#' @param width Output width in inches. Default \code{12}.
#' @param height Output height in inches. Default \code{10}.
#' @param dpi Output resolution. Default \code{300}.
#'
#' @return Depends on \code{return_type}:
#'   \describe{
#'     \item{"plot"}{A \code{ggplot} object (default).}
#'     \item{"data"}{A data.frame with columns: Group, Rank, Score, Label, IsTop.}
#'     \item{"both"}{A list with elements \code{plot} and \code{data}.}
#'   }
#'
#' @examples
#' set.seed(42)
#' scores <- setNames(runif(12), paste0("Gene", seq_len(12)))
#'
#' # Highlight three of the eight displayed features
#' rank_plot <- PlotRank(scores, top_n = 3, max_show = 8)
#' rank_plot
#'
#' # Return ranked data without highlighting features
#' ranked_data <- PlotRank(scores, top_n = 0, max_show = 5, return_type = "data")
#' ranked_data
#'
#' # Rank two groups with automatic faceting and full-range scaling
#' score_matrix <- matrix(runif(24), nrow = 12,
#'                        dimnames = list(names(scores), c("Group A", "Group B")))
#' ranked_groups <- PlotRank(score_matrix, top_n = 3, max_show = 8,
#'                          value_scale = "group", ncol = NULL,
#'                          return_type = "both")
#' ranked_groups$plot
#' head(ranked_groups$data)
#'
#' @family plot
#' @seealso \code{\link{PlotRankCor}()} for comparing ranks from two methods.
#'
#' @export
PlotRank <- function(
    data,
    group_col       = "cell_type",
    name_col        = "gene",
    value_col       = "importance",
    groups          = NULL,
    group_levels    = NULL,
    top_n           = 5L,
    max_show        = 200L,
    value_scale     = c("none", "group", "top_n"),
    highlight_color = "#007D9B",
    base_color      = "#BECEE3",
    label_size      = 4,
    point_size      = 3,
    title           = NULL,
    ylab            = "Importance",
    base_size       = 12,
    ncol            = 4L,
    clean_names     = TRUE,
    return_type     = c("plot", "data", "both"),
    filename        = NULL,
    width           = 12,
    height          = 10,
    dpi             = 300
) {
  if (!is.null(filename)) .check_plot_filename(filename)
  # ---- Check dependencies ----
  for (pkg in c("ggplot2", "ggrepel")) {
    if (!requireNamespace(pkg, quietly = TRUE))
      stop(sprintf("Package '%s' is required.", pkg), call. = FALSE)
  }
  return_type  <- match.arg(return_type)
  value_scale  <- match.arg(value_scale)
  if (!is.logical(clean_names) || !is.null(dim(clean_names)) ||
      length(clean_names) != 1L || is.na(clean_names))
    stop("'clean_names' must be TRUE or FALSE.", call. = FALSE)

  validate_count <- function(value, name, minimum) {
    if (length(value) != 1L || !is.numeric(value) || is.object(value) ||
        is.complex(value) || !is.null(dim(value)) || !is.finite(value) ||
        value < minimum || value != trunc(value)) {
      requirement <- if (minimum == 0) "non-negative" else "positive"
      stop(sprintf("`%s` must be a single finite %s integer.", name, requirement),
           call. = FALSE)
    }
  }
  validate_count(top_n, "top_n", 0)
  validate_count(max_show, "max_show", 1)
  if (!is.null(ncol)) {
    validate_count(ncol, "ncol", 1)
    if (!rlang::is_scalar_integerish(ncol)) {
      stop("`ncol` is outside the supported whole-number range.", call. = FALSE)
    }
  }

  for (arg in c("groups", "group_levels")) {
    value <- get(arg)
    if (!is.null(value) && (!is.atomic(value) || !is.null(dim(value)) ||
        anyNA(value) || anyDuplicated(as.character(value))))
      stop("'", arg, "' must contain unique, non-missing values in a one-dimensional vector.", call. = FALSE)
  }

  if (return_type != "data" || !is.null(filename)) {
    for (arg in c("label_size", "point_size", "base_size")) {
      value <- get(arg)
      if (!is.numeric(value) || is.object(value) || !is.null(dim(value)) ||
          length(value) != 1L || !is.finite(value) || value < 0)
        stop("'", arg, "' must be a single finite non-negative number.", call. = FALSE)
    }
  }

  # ---- Parse input into named list of named numeric vectors ----
  score_list <- .pr_parse(data, group_col, name_col, value_col, groups)

  # ---- Group order ----
  if (!is.null(group_levels) && !identical(group_levels, names(score_list))) {
    score_list <- score_list[intersect(group_levels, names(score_list))]
  }
  score_list <- lapply(score_list, function(v) {
    if (!is.object(v)) {
      if (!anyNA(v)) return(v)
      n <- length(v)
      if (n >= 1024L && is.na(v[[1L]]) && is.na(v[[n]]) &&
          min(Inf, v, na.rm = TRUE) == Inf && max(-Inf, v, na.rm = TRUE) == -Inf) {
        return(v[integer()])
      }
    }
    v[!is.na(v)]
  })
  nonempty <- lengths(score_list) > 0L
  if (!all(nonempty)) score_list <- score_list[nonempty]
  if (!length(score_list)) stop("No valid scores remain after group selection.", call. = FALSE)

  # ---- Keep original full ranges for "group" scaling ----
  descending_ranges <- logical(length(score_list))
  if (value_scale == "group") {
    orig_ranges <- lapply(seq_along(score_list), function(i) {
      v <- score_list[[i]]
      if (is.object(v)) return(range(v, na.rm = TRUE))
      if (length(v) >= 1024L) {
        last <- length(v)
        if (isFALSE(is.unsorted(v))) return(unname(v[c(1L, last)]))
        if (isTRUE(v[[1L]] > v[[last]]) &&
            isFALSE(is.unsorted(-v[seq.int(1L, last, length.out = 32L)])) &&
            isFALSE(is.unsorted(-v))) {
          descending_ranges[[i]] <<- TRUE
          return(unname(v[c(last, 1L)]))
        }
      }
      c(min(v), max(v))
    })
    names(orig_ranges) <- names(score_list)
  }

  # Clean the labels of displayed scores only.
  clean_labels <- function(nm) {
    plain <- grepl("^[[:alnum:]]+$", nm)
    if (all(plain)) return(nm)
    todo <- if (any(plain)) which(!plain)
    labels <- if (is.null(todo)) nm else nm[todo]
    from <- repeat_n <- NULL
    if (length(labels) >= 1024L &&
        length(unique(labels[seq.int(1L, length(labels), length.out = 128L)])) < 64L) {
      first <- labels[[1L]]
      n <- length(labels)
      keys <- if (identical(first, labels[[n]]) && Encoding(first) != "bytes" &&
                   isTRUE(all(labels == first))) first else unique(labels)
      if (length(keys) < n / 2L) {
        if (length(keys) == 1L) repeat_n <- n else from <- match(labels, keys)
        labels <- keys
      }
    }
    suffix <- which(endsWith(labels, ")"))
    if (length(suffix)) {
      pattern <- "(\\(\\d+g\\))?(\\(-\\))?(\\(\\+\\))?$"
      if (length(suffix) == length(labels)) labels <- sub(pattern, "", labels) else
        labels[suffix] <- sub(pattern, "", labels[suffix])
    }
    labels <- trimws(labels)
    prefix <- "^(?:HALLMARK_)?(?:KEGG_)?(?:REACTOME_)?(?:GOBP_)?(?:PROGENY_)?(?:WP_)?(?:PID_)?(?:BIOCARTA_)?"
    if (length(labels) >= 1024L && ._pr_shared_encoding(labels) && all(validEnc(labels))) {
      rows <- grep("^[HKRGPWB]", labels, useBytes = TRUE)
      if (length(rows)) labels[rows] <- sub(prefix, "", labels[rows], perl = TRUE)
    } else labels <- sub(prefix, "", labels, perl = TRUE)
    labels <- gsub("_", " ", labels)
    if (!is.null(repeat_n)) labels <- rep.int(labels, repeat_n)
    if (!is.null(from)) labels <- labels[from]
    if (is.null(todo)) return(labels)
    nm[todo] <- labels
    nm
  }

  # ---- Build ranked data.frame ----
  native_matrix <- length(score_list) > 1L && is.matrix(data) && !is.object(data) &&
    (is.integer(data) || is.double(data)) && is.null(rownames(data))
  all_df <- lapply(seq_along(score_list), function(i) {
    grp <- names(score_list)[i]
    scores <- score_list[[i]]
    n <- min(length(scores), max_show)
    maximum <- if (value_scale == "group") orig_ranges[[i]][2L]
    leading_ties <- n > 1L && !is.object(scores) &&
      length(scores) >= 8192L && scores[1L] == scores[n] &&
      ((scores[1L] == scores[length(scores)] &&
        ((!is.null(maximum) && orig_ranges[[i]][1L] == maximum) || !is.unsorted(scores))) ||
       (n <= length(scores) / 64 && all(scores[seq_len(n)] == scores[1L]) &&
        scores[1L] == (maximum %||% max(scores))))
    descending <- descending_ranges[[i]]
    if (!descending && !leading_ties && n > 1L && !is.object(scores) && length(scores) >= 8192L &&
        scores[1L] > scores[length(scores)]) {
      probe <- scores[seq.int(1L, length(scores), length.out = 128L)]
      descending <- !is.unsorted(-probe) && !is.unsorted(-scores)
    }
    leading_ties <- leading_ties || descending
    candidates <- NULL
    ascending_ties <- !leading_ties && !is.object(scores) && length(scores) >= 8192L &&
      n > 1L && n <= length(scores) / 64 && scores[[1L]] < scores[[length(scores)]] &&
      isFALSE(is.unsorted(scores))
    first_tied <- if (!leading_ties && !ascending_ties && n > 1L && n <= 32L &&
                      !is.object(scores) && length(scores) >= 8192L) {
      first <- scores[seq_len(128L)]
      largest <- max(first)
      tied <- which(first == largest)
      if (length(tied) >= n && (maximum %||% max(scores)) == largest) tied[seq_len(n)]
    }
    if (!length(first_tied) && !leading_ties && !ascending_ties && n > 1L && !is.object(scores) &&
        (is.double(scores) || (is.integer(scores) && length(scores) >= 65536L)) &&
        length(scores) >= 8192L && n <= length(scores) / 64) {
      probe <- scores[seq.int(1L, length(scores), length.out = 1024L)]
      if (is.unsorted(probe) && is.unsorted(rev(probe))) {
        cut <- max(2L, ceiling(4 * length(probe) / length(scores) * n))
        at <- length(probe) - cut + 1L
        threshold <- sort.int(probe, partial = at)[at]
        rows <- which(scores >= threshold)
        # Sorting the candidates is exact only when they cover all shown ranks.
        if (length(rows) >= n && length(rows) <= length(scores) / 8) candidates <- rows
      }
    }
    shown <- if (n == 1L && !is.object(scores)) {
      scores[which.max(scores)]
    } else if (leading_ties) {
      # The displayed prefix already has the requested order.
      if (n == length(scores)) scores else scores[seq_len(n)]
    } else if (ascending_ties) {
      scores[.top_ascending_rows(scores, n)]
    } else if (length(first_tied)) {
      scores[first_tied]
    } else if (!is.object(scores) && !is.unsorted(scores, strictly = TRUE)) {
      scores[seq.int(length(scores), length.out = n, by = -1L)]
    } else if (!is.null(candidates)) {
      positions <- order(scores[candidates], decreasing = TRUE, method = "radix")[seq_len(n)]
      scores[candidates[positions]]
    } else if (!is.object(scores) && n < length(scores)) {
      scores[order(scores, decreasing = TRUE, method = "radix")[seq_len(n)]]
    } else {
      sorted <- sort(scores, decreasing = TRUE)
      if (!is.object(scores) && n == length(scores)) sorted else sorted[seq_len(n)]
    }
    labels <- if (is.null(names(shown))) rep(NA_character_, n) else names(shown)
    if (clean_names && !is.null(names(shown))) {
      labels <- clean_labels(labels)
      names(shown) <- labels
    }
    if (anyNA(names(shown))) names(shown) <- NULL
    ranks <- seq_len(n)
    if (native_matrix) {
      return(list(Rank = ranks, Score = shown, Label = labels, IsTop = ranks <= top_n))
    }
    data.frame(
      Group = grp,
      Rank = ranks,
      Score = shown,
      Label = labels,
      IsTop = ranks <= top_n,
      stringsAsFactors = FALSE
    )
  })
  native <- vapply(all_df, function(part) !is.object(part$Score), logical(1L))
  plot_df <- if (length(all_df) == 1L && native[[1L]]) {
    all_df[[1L]]
  } else if (native_matrix || (all(native) &&
      all(vapply(all_df, .row_names_info, integer(1L), type = 1L) < 0L))) {
    columns <- names(all_df[[1L]])
    ranked <- lapply(columns, function(column) unlist(lapply(all_df, "[[", column), use.names = FALSE))
    vctrs::new_data_frame(stats::setNames(ranked, columns))
  } else do.call(rbind, all_df)

  # ---- Per-group value scaling (value_scale) ----
  scale_scores <- function(x, rng) {
    if (is.integer(rng)) rng <- as.double(rng)
    if (rng[2] == rng[1]) return(rep(0, length(x)))
    span <- rng[2] - rng[1]
    if (!is.finite(span) && all(is.finite(rng))) {
      magnitude <- max(abs(rng))
      return((x / magnitude - rng[1] / magnitude) /
               (rng[2] / magnitude - rng[1] / magnitude))
    }
    (x - rng[1]) / span
  }
  if (value_scale == "group") {
    # Scale using the FULL group range from original data (before max_show)
    if (is.object(plot_df$Score)) {
      values <- lapply(all_df, function(part) {
        group <- match(as.character(part$Group[[1L]]), names(orig_ranges))
        as.double(scale_scores(part$Score, orig_ranges[[group]]))
      })
      plot_df$Score <- unlist(values, use.names = FALSE)
    } else if (length(all_df) == 1L) {
      plot_df$Score <- as.double(scale_scores(plot_df$Score, orig_ranges[[1L]]))
    } else {
      values <- Map(function(part, bounds) scale_scores(part$Score, bounds), all_df, orig_ranges)
      plot_df$Score <- as.double(unlist(values, use.names = FALSE))
    }
  } else if (value_scale == "top_n" && !is.object(plot_df$Score)) {
    scale_top <- function(part) {
      scores <- part$Score
      bounds <- c(scores[length(scores)], scores[1L])
      scale_scores(scores, bounds)
    }
    plot_df$Score <- if (length(all_df) == 1L) unname(scale_top(all_df[[1L]])) else
      unlist(lapply(all_df, scale_top), use.names = FALSE)
  } else if (value_scale == "top_n") {
    # Scale using only the displayed values within each group
    indices <- split(seq_len(nrow(plot_df)), plot_df$Group)
    scores <- plot_df$Score
    for (idx in indices) {
      vals <- scores[idx]
      scaled <- scale_scores(vals, range(vals, na.rm = TRUE))
      if (inherits(scores, "haven_labelled") && is.integer(scores) &&
          any(scaled != trunc(scaled), na.rm = TRUE)) {
        scores <- vctrs::vec_cast(scores, vctrs::vec_ptype2(scores, double()))
      }
      scores[idx] <- scaled
    }
    plot_df$Score <- scores
  }

  # Enforce group order as factor
  grp_order <- unique(names(score_list))
  plot_df$Group <- if (length(grp_order) == 1L) {
    structure(rep.int(1L, nrow(plot_df)), levels = grp_order, class = "factor")
  } else if (length(grp_order) == length(all_df) && !anyNA(grp_order)) {
    sizes <- vapply(all_df, function(part) length(part$Score), integer(1L))
    structure(rep.int(seq_along(sizes), sizes), levels = grp_order, class = "factor")
  } else factor(plot_df$Group, levels = grp_order)
  if (native_matrix) plot_df <- plot_df[c("Group", "Rank", "Score", "Label", "IsTop")]
  if (return_type == "data" && is.null(filename)) return(plot_df)

  # ---- Build plot ----
  is_single <- length(score_list) == 1L

  if (is_single) {
    p <- .pr_single(plot_df, highlight_color, base_color,
                    label_size, point_size,
                    if (!is.null(title)) title else grp_order[1],
                    ylab, base_size)
  } else {
    p <- .pr_facet(plot_df, highlight_color, base_color,
                   label_size, point_size, title,
                   ylab, base_size, ncol)
  }

  # ---- Save ----
  if (!is.null(filename)) {
    # measured before writing, which creates the file
    existed <- file.exists(filename)
    ggplot2::ggsave(filename, p,
                    width = width, height = height, dpi = dpi, bg = "white")
    .cat_saved("PlotRank: the plot has been saved to", filename,
               sprintf("%sx%s in", format(width), format(height)), existed,
               toupper(tools::file_ext(filename)))
  }

  # ---- Return ----
  switch(return_type,
    plot = p,
    data = plot_df,
    both = list(plot = p, data = plot_df)
  )
}


# ============================================================================
# Internal helpers
# ============================================================================

# Earliest rows of each tied score are kept in a descending top selection.
.top_ascending_rows <- function(scores, n) {
  total <- length(scores)
  pivot <- total - n + 1L
  cutoff <- scores[[pivot]]
  if (total >= 8192L) {
    first <- last <- pivot
    if (scores[[1L]] == cutoff) {
      first <- 1L
    } else if (pivot > 1L && scores[[pivot - 1L]] == cutoff) {
      left <- 0
      while (first - left > 1) {
        middle <- floor((left + first) / 2)
        if (scores[[middle]] < cutoff) left <- middle else first <- middle
      }
    }
    if (scores[[total]] == cutoff) {
      last <- total
    } else if (pivot < total && scores[[pivot + 1L]] == cutoff) {
      right <- as.double(total) + 1
      while (right - last > 1) {
        middle <- floor((last + right) / 2)
        if (scores[[middle]] <= cutoff) last <- middle else right <- middle
      }
    }
  } else {
    first <- if (pivot > 1L && scores[[pivot - 1L]] == cutoff) {
      findInterval(cutoff, scores, left.open = TRUE) + 1L
    } else pivot
    last <- if (pivot < total && scores[[pivot + 1L]] == cutoff) {
      findInterval(cutoff, scores)
    } else pivot
  }
  higher <- if (last < length(scores)) seq.int(last + 1L, length(scores)) else integer()
  if (length(higher) > 1L && scores[[higher[[1L]]]] != scores[[total]]) {
    high_scores <- scores[higher]
    higher <- if (isFALSE(is.unsorted(high_scores, strictly = TRUE))) rev(higher) else
      higher[order(high_scores, decreasing = TRUE, method = "radix")]
  }
  c(higher, seq.int(first, length.out = n - length(higher)))
}

#' Parse diverse inputs into a named list of named numeric vectors
#' @keywords internal
.pr_parse <- function(data, group_col, name_col, value_col, groups) {
  score_values <- function(x) {
    if (!is.object(x) && is.null(dim(x)) && is.logical(x)) {
      missing <- if (length(x) >= 1024L) .count_missing_values(x) == length(x) else all(is.na(x))
      if (missing) x <- as.double(x)
    }
    if (inherits(x, "integer64")) {
      stop("Scores with integer64 storage are not supported; convert explicitly after checking precision.",
           call. = FALSE)
    }
    unsupported <- inherits(x, c("Date", "POSIXt", "difftime", "Duration", "Period", "Interval")) ||
      (is.object(x) && !inherits(x, c("haven_labelled", "AsIs")))
    if (unsupported || !is.numeric(x) || is.complex(x) || !is.null(dim(x))) {
      stop("Scores must contain one-dimensional real numeric values; convert unsupported storage explicitly.",
           call. = FALSE)
    }
    if (inherits(x, "haven_labelled")) {
      if (!requireNamespace("haven", quietly = TRUE)) {
        stop("Interpreting labelled scores requires package 'haven'.", call. = FALSE)
      }
      if (anyNA(x)) x[is.na(x)] <- NA
    }
    x
  }

  ## -- Named numeric vector --
  if (!is.data.frame(data) && !is.matrix(data)) {
    data <- score_values(data)
  }
  if (is.numeric(data) && is.null(dim(data)) && !is.null(names(data))) {
    lbl <- if (!is.null(groups)) groups[1] else "All"
    return(setNames(list(data), lbl))
  }

  ## -- Matrix (rows = features, columns = groups) --
  if (is.matrix(data)) {
    columns <- colnames(data)
    if (is.null(columns) || anyNA(columns) ||
        any(!nzchar(columns)) || anyDuplicated(columns))
      stop("Matrix columns must have unique, non-missing, non-empty group names.", call. = FALSE)
    selected <- if (is.null(groups)) columns else as.character(groups)
    complete <- is.null(groups) || identical(selected, columns)
    indices <- if (complete) seq_along(columns) else match(selected, columns)
    if (!complete && anyNA(indices))
      stop("Groups not found in matrix columns: ",
           paste(unique(selected[is.na(indices)]), collapse = ", "), call. = FALSE)
    positions <- setNames(indices, selected)
    if (!is.object(data) && (is.integer(data) || is.double(data)) && nrow(data) > 1L) {
      return(lapply(positions, function(i) data[, i]))
    }
    features <- rownames(data)
    return(lapply(positions, function(i) {
      values <- score_values(data[, i])
      names(values) <- features
      values
    }))
  }

  ## -- data.frame --
  if (is.data.frame(data)) {
    columns <- names(data)
    if (anyNA(columns) || any(!nzchar(columns)) || anyDuplicated(columns))
      stop("'data' must have unique, non-missing, non-empty column names.", call. = FALSE)
    for (arg in c("group_col", "name_col", "value_col")) {
      value <- get(arg)
      if (!is.character(value) || !is.null(dim(value)) || length(value) != 1L ||
          is.na(value) || !nzchar(value))
        stop("'", arg, "' must be one non-missing column name.", call. = FALSE)
    }
    for (col in c(name_col, value_col)) {
      if (!col %in% columns)
        stop(sprintf("Column '%s' not found in data.", col), call. = FALSE)
    }
    scores <- score_values(data[[value_col]])
    .register_integer64(data[[name_col]])

    # Has group column -> faceted
    if (group_col %in% columns) {
      grouping <- data[[group_col]]
      if (!is.null(dim(grouping))) {
        stop(sprintf("Grouping column '%s' must be one-dimensional.", group_col), call. = FALSE)
      }
      if (inherits(grouping, "Period")) {
        grouping <- as.character(.butterfly_category_labels(grouping))
      }
      if (is.factor(grouping) && anyNA(levels(grouping))) {
        labels <- levels(grouping)
        missing <- is.na(labels)
        labels[missing] <- tail(make.unique(c(labels[!missing], "<NA>")), 1L)
        levels(grouping) <- labels
      }
      if (inherits(grouping, "integer64") && !requireNamespace("bit64", quietly = TRUE))
        stop("Package 'bit64' is required for integer64 grouping columns.", call. = FALSE)
      plain_default <- is.null(groups) && !is.object(grouping) &&
        (is.numeric(grouping) || is.character(grouping) || is.logical(grouping))
      scalar_time <- identical(class(grouping), "Date") ||
        identical(class(grouping), c("POSIXct", "POSIXt")) ||
        identical(class(grouping), c("POSIXlt", "POSIXt")) ||
        identical(class(grouping), "difftime")
      indexed_default <- plain_default || (is.null(groups) && scalar_time)
      locations <- if (indexed_default) {
        n <- length(grouping)
        constant <- plain_default && n >= 1024L && if (is.character(grouping)) {
          first <- grouping[[1L]]
          !is.na(first) && identical(first, grouping[[n]]) && ._pr_shared_encoding(grouping) &&
            isTRUE(all(grouping == first))
        } else isTRUE(grouping[[1L]] == grouping[[n]] && min(grouping) == max(grouping))
        native_time <- identical(class(grouping), "Date") ||
          identical(class(grouping), c("POSIXct", "POSIXt")) || identical(class(grouping), "difftime")
        numeric_keys <- if (native_time) unclass(grouping) else if (plain_default && is.numeric(grouping)) grouping
        if (native_time && n >= 1024L) {
          first <- numeric_keys[[1L]]
          constant <- isTRUE(first == numeric_keys[[n]] && min(numeric_keys) == max(numeric_keys))
        }
        runs <- if (!constant && length(numeric_keys) >= 1024L &&
                    .pal_use_unique(numeric_keys) &&
                    (isFALSE(is.unsorted(numeric_keys)) ||
                     (isTRUE(numeric_keys[[1L]] > numeric_keys[[n]]) &&
                      isFALSE(is.unsorted(-numeric_keys[seq.int(1L, n, length.out = 32L)])) &&
                      isFALSE(is.unsorted(-numeric_keys)))) &&
                    "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
          getExportedValue("vctrs", "vec_run_sizes")(numeric_keys)
        }
        text_groups <- !constant && plain_default && is.character(grouping) && n >= 1024L
        if (text_groups) {
          probe <- seq.int(1L, n - 1L, length.out = 32L)
          if (sum(grouping[probe] == grouping[probe + 1L], na.rm = TRUE) >= 24L &&
              "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
            sizes <- getExportedValue("vctrs", "vec_run_sizes")(grouping)
            if (length(sizes) <= 512L) {
              keys <- grouping[cumsum(sizes) - sizes + 1L]
              if (!anyNA(keys) && !any(Encoding(keys) == "bytes") && !anyDuplicated(keys)) runs <- sizes
            }
          }
        }
        if (constant) {
          list(key = grouping[1L], loc = list(seq_len(n)))
        } else if (plain_default && is.logical(grouping) && n >= 1024L && is.null(dim(grouping)) &&
                   !anyNA(grouping)) {
          first <- grouping[[1L]]
          members <- which(grouping)
          nonmembers <- if (!length(members)) seq_len(n) else
            if (length(members) == n) integer() else which(!grouping)
          keys <- if (length(members) && length(nonmembers)) c(first, !first) else first
          loc <- if (length(keys) == 1L) list(seq_len(n)) else
            if (first) list(members, nonmembers) else list(nonmembers, members)
          list(key = keys, loc = loc)
        } else if (plain_default && is.logical(grouping) && n >= 1024L && is.null(dim(grouping))) {
          keys <- c(FALSE, TRUE, NA)
          first <- match(keys, grouping)
          found <- which(!is.na(first))
          keys <- if (isFALSE(is.unsorted(first[found]))) keys[found] else keys[found[order(first[found])]]
          loc <- lapply(keys, function(key) {
            if (is.na(key)) return(NULL)
            which(if (key) grouping else !grouping)
          })
          list(key = keys, loc = loc)
        } else if (length(runs) && length(runs) <= 512L) {
          ends <- cumsum(runs)
          starts <- ends - runs + 1L
          list(key = grouping[starts], loc = Map(seq.int, starts, ends))
        } else vctrs::vec_group_loc(grouping)
      }
      grps <- if (indexed_default) locations$key else if (is.factor(grouping)) levels(grouping)
        else unique(grouping)
      group_labels <- as.character(grps)
      if (anyDuplicated(group_labels)) {
        stop("Distinct grouping values have identical character labels. ",
             "Convert the grouping column to unique character labels before plotting.",
             call. = FALSE)
      }
      if (!is.null(groups)) {
        grps <- groups
        group_labels <- as.character(groups)
      }
      typed_default <- is.null(groups) && inherits(grouping, c("integer64", "Date"))
      factor_default <- is.null(groups) && (identical(class(grouping), "factor") ||
        identical(class(grouping), c("ordered", "factor")))
      group_rows <- if (indexed_default) locations$loc else if (factor_default) {
        if (length(grps) == 1L && !anyNA(grouping)) {
          list(seq_along(grouping))
        } else {
          raw_codes <- as.integer(grouping)
          first <- if (length(raw_codes) >= 1024L) raw_codes[[1L]]
          if (length(first) && isTRUE(first == raw_codes[[length(raw_codes)]] &&
              min(raw_codes) == first && max(raw_codes) == first)) {
            rows <- vector("list", length(grps))
            rows[[first]] <- seq_along(grouping)
            rows
          } else {
            ordered_codes <- if (length(raw_codes) >= 1024L &&
                isTRUE(raw_codes[[1L]] > raw_codes[[length(raw_codes)]]) &&
                isFALSE(is.unsorted(-raw_codes[seq.int(1L, length(raw_codes), length.out = 32L)]))) {
              -raw_codes
            } else raw_codes
            if (length(raw_codes) >= 1024L && isFALSE(is.unsorted(ordered_codes, strictly = TRUE))) {
              rows <- vector("list", length(grps))
              rows[raw_codes] <- as.list(seq_along(raw_codes))
              rows
            } else if (length(raw_codes) >= 1024L && nlevels(grouping) <= length(raw_codes) / 4L &&
                       "vec_run_sizes" %in% getNamespaceExports("vctrs") &&
                       isFALSE(is.unsorted(ordered_codes))) {
              sizes <- getExportedValue("vctrs", "vec_run_sizes")(raw_codes)
              end <- cumsum(sizes)
              rows <- vector("list", length(grps))
              rows[raw_codes[end]] <- Map(seq.int, end - sizes + 1L, end)
              rows
            } else {
              codes <- vctrs::vec_group_loc(raw_codes)
              codes$loc[match(seq_along(grps), codes$key)]
            }
          }
        }
      } else if (typed_default || !is.object(grouping) || is.factor(grouping)) {
        locations <- vctrs::vec_group_loc(grouping)
        keys <- locations[["key"]]
        at <- if (typed_default) vctrs::vec_match(grps, keys) else match(grps, keys)
        locations[["loc"]][at]
      }
      feature_names <- if (name_col == group_col) grouping else data[[name_col]]
      return(lapply(setNames(seq_along(grps), group_labels), function(i) {
        g <- grps[[i]]
        index <- if (is.null(group_rows) || is.na(g)) {
          !is.na(grouping) & grouping == g
        } else group_rows[[i]]
        all_rows <- is.integer(index) && length(index) == length(scores)
        v <- if (all_rows) scores else scores[index]
        names(v) <- if (all_rows) feature_names else feature_names[index]
        v
      }))
    }

    # No group column -> single panel
    v <- scores
    names(v) <- data[[name_col]]
    lbl <- if (!is.null(groups)) groups[1] else "All"
    return(setNames(list(v), lbl))
  }

  stop("Unsupported input type. ",
       "Provide a data.frame, named numeric vector, or matrix.",
       call. = FALSE)
}


#' Single-panel rank scatter
#' @keywords internal
.pr_single <- function(df, hi_col, base_col,
                       lab_size, pt_size, title,
                       ylab, base_size) {

  top <- df$IsTop
  all_top <- isTRUE(all(top))
  label_df <- if (all_top) df else df[top, ]
  point_colors <- if (all_top && is.character(hi_col) && !is.object(hi_col) && length(hi_col) == 1L) {
    rep.int(unname(hi_col), length(top))
  } else ifelse(top,
    if (is.factor(hi_col)) as.character(hi_col) else hi_col,
    if (is.factor(base_col)) as.character(base_col) else base_col)
  # A dormant color promise would retain the caller and its full input.
  hi_col <- base_col <- NULL

  ggplot2::ggplot(df, ggplot2::aes(
    x = .data[["Rank"]], y = .data[["Score"]]
  )) +
    ggplot2::geom_point(
      size  = pt_size,
      color = point_colors
    ) +
    ggrepel::geom_text_repel(
      data = label_df,
      ggplot2::aes(
        x = .data[["Rank"]], y = .data[["Score"]],
        label = .data[["Label"]]
      ),
      size = lab_size, inherit.aes = FALSE,
      max.overlaps = 20
    ) +
    ggplot2::ggtitle(title) +
    ggplot2::ylab(ylab) +
    ggplot2::theme_bw(base_size = base_size) +
    ggplot2::theme(
      panel.grid.major = ggplot2::element_blank(),
      panel.grid.minor = ggplot2::element_blank(),
      axis.line  = ggplot2::element_line(color = "black"),
      axis.ticks = ggplot2::element_line(color = "black"),
      axis.text  = ggplot2::element_text(color = "black"),
      plot.title = ggplot2::element_text(hjust = 0.5)
    )
}


#' Faceted multi-panel rank scatter
#' @keywords internal
.pr_facet <- function(df, hi_col, base_col,
                      lab_size, pt_size, title,
                      ylab, base_size, ncol) {

  top <- df$IsTop
  all_top <- isTRUE(all(top))
  if (length(top) && all_top) {
    df$TopGroup <- rep.int("top", length(top))
  } else if (length(top) && !anyNA(top)) {
    df$TopGroup <- rep.int("other", length(top))
    df$TopGroup[top] <- "top"
  } else {
    df$TopGroup <- ifelse(top, "top", "other")
  }
  label_df <- if (all_top) df else df[top, ]

  p <- ggplot2::ggplot(
    df,
    ggplot2::aes(
      x = .data[["Rank"]], y = .data[["Score"]],
      color = .data[["TopGroup"]]
    )
  ) +
    ggplot2::geom_point(size = pt_size) +
    ggplot2::scale_color_manual(
      values = c("top" = if (is.factor(hi_col)) as.character(hi_col) else hi_col,
                 "other" = if (is.factor(base_col)) as.character(base_col) else base_col),
      guide  = "none"
    ) +
    ggrepel::geom_text_repel(
      data = label_df,
      ggplot2::aes(
        x = .data[["Rank"]], y = .data[["Score"]],
        label = .data[["Label"]]
      ),
      size = lab_size, color = "black", inherit.aes = FALSE,
      max.overlaps = 20
    ) +
    ggplot2::facet_wrap(~ Group, ncol = ncol, scales = "free") +
    ggplot2::ylab(ylab) +
    ggplot2::theme_bw(base_size = base_size) +
    ggplot2::theme(
      panel.grid.major = ggplot2::element_blank(),
      panel.grid.minor = ggplot2::element_blank(),
      axis.line  = ggplot2::element_line(color = "black"),
      axis.ticks = ggplot2::element_line(color = "black"),
      axis.text  = ggplot2::element_text(color = "black"),
      strip.text = ggplot2::element_text(face = "bold"),
      plot.title = ggplot2::element_text(hjust = 0.5)
    )

  if (!is.null(title)) p <- p + ggplot2::ggtitle(title)
  p
}
