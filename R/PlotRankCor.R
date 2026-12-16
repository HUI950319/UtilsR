# =============================================================================
# PlotRankCor.R -- Rank correlation scatter plot
# =============================================================================

#' Rank Correlation Scatter Plot
#'
#' Compare two methods by plotting their ranks against each other. Spearman
#' correlation and p-value are computed internally and displayed as subtitles.
#' When multiple groups exist (e.g. PHPT vs SHPT), each group is shown as a
#' separate facet with its own correlation statistics.
#' Long subtitles wrap between group summaries, keeping each summary intact.
#'
#' @param data Data frame in long format. Must contain columns specified by
#'   \code{stat.by}, \code{value.by}, \code{group.by}, and \code{method.by}.
#' @param stat.by Character. Column name for the category labels
#'   (e.g. cell type). Labels are shown via \code{geom_text_repel}.
#' @param value.by Character. Column name for the numeric score used to
#'   compute ranks. Ranks are computed as \code{rank(-score)} (descending)
#'   within each \code{group.by} x \code{method.by} combination.
#'   Missing scores remain missing and do not contribute to the correlation.
#'   Duplicate categories are averaged after ranking individual observations.
#'   Spearman tests use approximate p-values (\code{exact = FALSE}).
#'   Numeric labelled scores respect their declared missing values. Stored
#'   integer64 scores require \pkg{bit64}; ranks preserve integer precision,
#'   while raw scores and mapped aesthetics must be within +/-2^53.
#' @param group.by Character. Column name for the grouping / faceting
#'   variable (e.g. comparison). Each level gets its own facet panel.
#'   If \code{NULL}, all data is treated as a single group (no faceting).
#'   Groups are identified by their original values before conversion to
#'   discrete text labels, so close numeric values remain separate. Suffixes
#'   distinguish groups with identical text labels while preserving existing
#'   labels. Non-missing factors retain their level order. Missing groups use
#'   \code{"<NA>"}, with suffixes as needed to avoid existing labels. These
#'   labels also identify rows in \code{cor_results} and named palette entries.
#' @param method.by Character. Column name identifying the two methods.
#'   Must have exactly 2 observed, non-missing values. Methods are identified
#'   by their original values before conversion to text labels; suffixes
#'   distinguish identical labels. Factor levels determine their order;
#'   other vectors use first appearance. The first maps to the x-axis and
#'   the second to the y-axis.
#'   Empty strings are valid method labels and are distinct from missing values.
#' @param use_rank Logical. If \code{TRUE} (default), plot ranks and compute
#'   Spearman correlation. If \code{FALSE}, plot raw values and compute
#'   Pearson correlation.
#'   Raw-value tests use finite pairs; fewer than three usable pairs or a
#'   constant vector yield missing correlation statistics.
#'   Finite pairs are centered before internal rescaling to limit overflow
#'   and roundoff when scores have a large common offset.
#' @param scale_x Character. Scaling method for x-axis values (only when
#'   \code{use_rank = FALSE}). One of \code{"none"} (default), \code{"minmax"},
#'   \code{"zscore"}, \code{"log1p"}, or \code{"rank"}. Applied per group.
#'   Scaling preserves missing values. Constant observed values map to zero;
#'   z-scores with fewer than two observed values remain missing.
#'   Non-finite raw values become missing during a scaling transformation.
#' @param scale_y Character. Scaling method for y-axis values (only when
#'   \code{use_rank = FALSE}). Same options as \code{scale_x}.
#' @param size_by Character or \code{NULL}. Column name for a numeric variable
#'   to map to point size. The column values are aggregated (mean) across the
#'   two methods per stat x group combination. A continuous size scale is added
#'   to the plot. Default \code{NULL} (all points use fixed \code{pt.size}).
#'   A warning reports mapped columns with no finite category/group means;
#'   the missing mapping is retained.
#'   Summaries are computed without changing the category/group keys.
#' @param size_range Numeric vector of length 2. Range of point sizes when
#'   \code{size_by} is specified. Default \code{c(1, 6)}.
#' @param alpha_by Character or \code{NULL}. Column name for a numeric
#'   variable to map to point transparency (alpha), producing a colour-depth
#'   effect -- darker points indicate higher values. Values are aggregated
#'   (mean) across the two methods per stat x group combination. Overrides
#'   the fixed \code{alpha}. Similar to \code{alpha.by} in
#'   \code{\link{PlotButterfly}}. Default \code{NULL} (uniform alpha).
#' @param alpha_range Numeric vector of length 2. Output alpha range for
#'   \code{alpha_by} mapping. Default \code{c(0.3, 1)}.
#' @param palette Named or unnamed character vector of colours for
#'   \code{group.by} levels. Default \code{NULL} uses
#'   \code{c("#B2182B", "#2166AC", ...)} from \code{pal_lancet}.
#'   Named colours must cover every observed group. An empty name matches an
#'   observed empty-string group. The default palette is interpolated when
#'   there are more groups than its available colours.
#' @param pt.size Numeric. Point size (used when \code{size_by = NULL}).
#'   Default 3.
#' @param alpha Numeric 0--1. Point transparency (used when
#'   \code{alpha_by = NULL}). Default 0.8.
#' @param label.size Numeric. Label text size. Default 3.
#' @param max.overlaps Integer. Maximum overlapping labels passed to
#'   \code{\link[ggrepel]{geom_text_repel}}. Default 20.
#' @param show.label Logical. Whether to display text labels. Default
#'   \code{TRUE}.
#' @param show.diag Logical. Whether to show the diagonal reference line
#'   (y = x). Default \code{TRUE}.
#' @param title Character. Plot title. Default \code{NULL} (auto-generated).
#' @param xlab Character. X-axis label. Default \code{NULL} (auto).
#' @param ylab Character. Y-axis label. Default \code{NULL} (auto).
#' @param base_size Numeric. Base font size. Default 13.
#' @param legend.position Legend position. Default \code{"none"}. When omitted,
#'   size or alpha mapping automatically shows an inside legend. Explicit
#'   \code{"none"} always hides the legend.
#' @param width Numeric. Output width in inches. Default 12.
#' @param height Numeric. Output height in inches. Default 6.
#' @param filename Character. File path to save the plot. Default
#'   \code{NULL} (no saving).
#'
#' @return A \code{ggplot} object. The correlation results are also
#'   attached as an attribute \code{"cor_results"} (a data frame with
#'   columns: \code{group}, \code{rho}, \code{p.value}).
#'
#' @examples
#' set.seed(42)
#' df <- data.frame(
#'   cell_type  = rep(LETTERS[1:8], times = 4),
#'   score      = runif(32, 0, 1),
#'   pvalue     = runif(32, 0, 0.1),
#'   comparison = rep(rep(c("PHPT", "SHPT"), each = 8), 2),
#'   method     = rep(c("scMMR", "miloR"), each = 16)
#' )
#'
#' # Basic usage
#' PlotRankCor(df, stat.by = "cell_type", value.by = "score",
#'             group.by = "comparison", method.by = "method")
#'
#' # With size mapping
#' PlotRankCor(df, stat.by = "cell_type", value.by = "score",
#'             group.by = "comparison", method.by = "method",
#'             size_by = "score", legend.position = "right")
#'
#' # With alpha depth (darker = higher score)
#' PlotRankCor(df, stat.by = "cell_type", value.by = "score",
#'             group.by = "comparison", method.by = "method",
#'             alpha_by = "score")
#'
#' # Combined: size + alpha depth
#' PlotRankCor(df, stat.by = "cell_type", value.by = "score",
#'             group.by = "comparison", method.by = "method",
#'             size_by = "score", alpha_by = "pvalue",
#'             legend.position = "right")
#'
#' @importFrom ggplot2 ggplot aes geom_point geom_abline facet_wrap
#'   scale_color_manual scale_size_continuous scale_alpha_continuous
#'   labs guide_legend guides
#' @importFrom ggrepel geom_text_repel
#' @export
#' @family plot
PlotRankCor <- function(
    data,
    stat.by    = NULL,
    value.by   = NULL,
    group.by   = NULL,
    method.by  = NULL,
    use_rank   = TRUE,
    scale_x    = "none",
    scale_y    = "none",
    size_by    = NULL,
    size_range = c(1, 6),
    alpha_by   = NULL,
    alpha_range = c(0.3, 1),
    palette    = NULL,
    pt.size    = 3,
    alpha      = 0.8,
    label.size = 3,
    max.overlaps = 20,
    show.label = TRUE,
    show.diag  = TRUE,
    title      = NULL,
    xlab       = NULL,
    ylab       = NULL,
    base_size  = 13,
    legend.position = "none",
    width      = 12,
    height     = 6,
    filename   = NULL
) {

  # ---- Validation ----
  if (!is.data.frame(data))
    cli::cli_abort("{.arg data} must be a data.frame.")
  if (nrow(data) == 0L)
    cli::cli_abort("{.arg data} must contain at least one observation.")
  if (anyNA(names(data)) || any(!nzchar(names(data))) || anyDuplicated(names(data)))
    cli::cli_abort("{.arg data} must have unique, non-missing, non-empty column names.")
  for (arg in c("stat.by", "value.by", "method.by", "group.by", "size_by", "alpha_by")) {
    val <- get(arg)
    if (is.null(val)) {
      if (arg %in% c("stat.by", "value.by", "method.by"))
        cli::cli_abort("{.arg {arg}} is required.")
      next
    }
    if (!is.character(val) || length(val) != 1L || !is.null(dim(val)) || is.na(val) || !nzchar(val))
      cli::cli_abort("{.arg {arg}} must be a single non-missing column name.")
    if (!val %in% names(data))
      cli::cli_abort("Column {.val {val}} not found in {.arg data}.")
  }
  for (arg in c("use_rank", "show.label", "show.diag")) {
    val <- get(arg)
    if (!is.logical(val) || length(val) != 1L || !is.null(dim(val)) || is.na(val))
      cli::cli_abort("{.arg {arg}} must be TRUE or FALSE.")
  }
  for (arg in c("pt.size", "label.size", "base_size", "width", "height", "alpha")) {
    val <- get(arg)
    positive <- arg %in% c("base_size", "width", "height")
    if (!is.numeric(val) || is.object(val) || length(val) != 1L || !is.null(dim(val)) || !is.finite(val) ||
        val < 0 || (positive && val == 0) || (arg == "alpha" && val > 1))
      cli::cli_abort("{.arg {arg}} must be a finite number in its allowed range.")
  }
  for (arg in c("size_range", "alpha_range")) {
    val <- get(arg)
    if (!is.numeric(val) || is.object(val) || length(val) != 2L || !is.null(dim(val)) ||
        any(!is.finite(val)) || any(val < 0) || (arg == "alpha_range" && any(val > 1)))
      cli::cli_abort("{.arg {arg}} must contain two finite values in its allowed range.")
  }
  if (!is.numeric(max.overlaps) || is.object(max.overlaps) || length(max.overlaps) != 1L || !is.null(dim(max.overlaps)) ||
      is.na(max.overlaps) || max.overlaps < 0 ||
      (is.finite(max.overlaps) && max.overlaps != floor(max.overlaps)))
    cli::cli_abort("{.arg max.overlaps} must be a non-negative integer or Inf.")
  if (!is.null(filename) && (!is.character(filename) || length(filename) != 1L ||
      !is.null(dim(filename)) || is.na(filename) || !nzchar(filename)))
    cli::cli_abort("{.arg filename} must be a single non-missing file path.")
  if (!use_rank) {
    valid_methods <- c("none", "minmax", "zscore", "log1p", "rank")
    for (arg in c("scale_x", "scale_y")) {
      val <- get(arg)
      if (!is.character(val) || length(val) != 1L || !is.null(dim(val)) ||
          is.na(val) || !val %in% valid_methods)
        cli::cli_abort("{.arg {arg}} must be one of {.val {valid_methods}}.")
    }
  }

  numeric_cols <- unique(c(value.by, size_by, alpha_by))
  selected_cols <- unique(c(stat.by, group.by, method.by, numeric_cols))
  data <- vctrs::new_data_frame(stats::setNames(lapply(selected_cols, function(col) data[[col]]), selected_cols),
                               n = nrow(data))
  feature_values <- data[[stat.by]]
  size_label <- size_by
  alpha_label <- alpha_by
  method_values <- data[[method.by]]
  group_values <- if (!is.null(group.by)) data[[group.by]]
  for (col in selected_cols) {
    x <- data[[col]]
    if (!is.null(dim(x)) || is.list(x) || is.expression(x))
      cli::cli_abort("Column {.val {col}} must be a one-dimensional vector.")
    pkg <- if (!is.object(x)) NULL else if (inherits(x, "integer64")) "bit64" else
      if (inherits(x, "haven_labelled")) "haven" else
        if (inherits(x, c("Duration", "Period", "Interval"))) "lubridate" else NULL
    if (!is.null(pkg) && !requireNamespace(pkg, quietly = TRUE))
      cli::cli_abort("Inspecting {.cls {class(x)[1]}} columns requires package {.pkg {pkg}}.")
    if (!col %in% numeric_cols) next
    if ((!is.numeric(x) && !is.logical(x) && !inherits(x, c("difftime", "Duration", "Period"))) ||
        is.complex(x) || inherits(x, c("Date", "POSIXt", "Interval")))
      cli::cli_abort("Column {.val {col}} must contain real numeric scores or aesthetics.")
    if (inherits(x, "integer64")) {
      if (!use_rank || col %in% c(size_by, alpha_by)) {
        limit <- bit64::as.integer64("9007199254740992")
        if (any(x > limit | x < -limit, na.rm = TRUE))
          cli::cli_abort("Column {.val {col}} contains integer64 values beyond exact double precision; use ranks without this aesthetic mapping.")
        data[[col]] <- suppressWarnings(as.numeric(x))
      }
    } else if (!is.object(x) && is.logical(x)) {
      data[[col]] <- as.numeric(x)
    } else if (is.logical(x) || inherits(x, c("haven_labelled", "difftime", "Duration", "Period"))) {
      missing_values <- is.na(x)
      data[[col]] <- as.numeric(x)
      data[[col]][missing_values] <- NA_real_
    }
  }

  if (stat.by %in% numeric_cols && !identical(feature_values, data[[stat.by]], num.eq = FALSE)) {
    numeric_feature <- tail(make.unique(c(names(data), ".numeric_feature")), 1L)
    data[[numeric_feature]] <- data[[stat.by]]
    data[[stat.by]] <- feature_values
    if (identical(value.by, stat.by)) value.by <- numeric_feature
    if (identical(size_by, stat.by)) size_by <- numeric_feature
    if (identical(alpha_by, stat.by)) alpha_by <- numeric_feature
  }

  method_factor <- (identical(class(method_values), "factor") ||
    identical(class(method_values), c("ordered", "factor"))) && !anyNA(levels(method_values))
  method_tally <- if (method_factor) {
    codes <- as.integer(method_values)
    if (length(codes) >= 1024L && nlevels(method_values) == 2L &&
        isTRUE(min(codes) == 1L && max(codes) == 2L)) {
      list(codes = 1:2, row_codes = codes)
    } else .factor_tally(method_values)
  }
  method_missing <- if (!is.object(method_values)) anyNA(method_values)
  method_ids <- if (is.logical(method_values) && !is.object(method_values) &&
                    length(method_values) >= 1024L && !method_missing) {
    first <- method_values[[1L]]
    both <- first != method_values[[length(method_values)]] ||
      if (first) !all(method_values) else any(method_values)
    ids <- if (first) 2L - method_values else 1L + method_values
    structure(ids, n = 1L + both)
  } else if (!is.object(method_values) &&
             typeof(method_values) %in% c("character", "integer", "double", "logical")) {
    n <- length(method_values)
    sizes <- if (n >= 1024L && !method_missing &&
                 (!is.character(method_values) || (._pr_shared_encoding(method_values) &&
                   all(validEnc(method_values)))) &&
                 "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
      probe <- seq.int(1L, n - 1L, length.out = 32L)
      if (sum(method_values[probe] == method_values[probe + 1L]) >= 30L)
        getExportedValue("vctrs", "vec_run_sizes")(method_values)
    }
    if (length(sizes) == 1L) {
      structure(1L, n = 1L)
    } else if (length(sizes) == 2L) {
      structure(rep.int(1:2, sizes), n = 2L)
    } else vctrs::vec_group_id(method_values)
  }
  method_keys <- if (method_factor) {
    levels(method_values)[method_tally$codes]
  } else if (is.null(method_ids)) {
    vctrs::vec_unique(method_values)
  } else {
    n_methods <- attr(method_ids, "n")
    if (n_methods == 1L) method_values[1L] else
      if (n_methods == length(method_ids)) method_values else method_values[!duplicated(method_ids, nmax = n_methods)]
  }
  if (is.factor(method_keys))
    method_keys <- method_keys[order(as.integer(method_keys))]
  methods <- as.character(method_keys)
  if ((method_missing %||% anyNA(method_values)) || anyNA(methods))
    cli::cli_abort("{.arg method.by} must not contain missing identifiers.")
  if (length(methods) != 2L)
    cli::cli_abort("{.arg method.by} must have exactly 2 levels, got {length(methods)}.")
  methods <- make.unique(methods)
  method.by_internal <- tail(make.unique(c(names(data), ".method")), 1L)
  data[[method.by_internal]] <- if (method_factor) {
    if (length(method_tally$codes) == nlevels(method_values)) method_tally$row_codes else
      match(method_tally$row_codes, method_tally$codes)
  } else if (is.null(method_ids)) {
    vctrs::vec_match(method_values, method_keys)
  } else as.integer(method_ids)

  # ---- Compute ranks ----
  if (is.null(group.by)) {
    group.by_internal <- tail(make.unique(c(names(data), ".group")), 1L)
    data[[group.by_internal]] <- "all"
  } else {
    group.by_internal <- group.by
    if (inherits(group_values, "haven_labelled_spss")) group_values <- .scatter_axis_values(group_values)
    group_id <- vctrs::vec_group_id(group_values)
    n_groups <- attr(group_id, "n")
    group_keys <- if (n_groups == length(group_id)) group_values else
      if (n_groups == 1L) group_values[1L] else group_values[!duplicated(group_id, nmax = n_groups)]
    group_labels <- as.character(group_keys)
    missing_group <- is.na(group_keys) | is.na(group_labels)
    has_missing <- any(missing_group)
    if (has_missing) group_labels[missing_group] <- "<NA>"
    if (anyDuplicated(group_labels)) {
      # Reserve existing labels before generating suffixes for missing groups.
      label_order <- order(missing_group)
      group_labels[label_order] <- make.unique(group_labels[label_order])
    }
    if (!is.factor(group_values) || has_missing) {
      if (group.by %in% c(stat.by, value.by, method.by, size_by, alpha_by))
        group.by_internal <- tail(make.unique(c(names(data), group.by)), 1L)
      data[[group.by_internal]] <- group_labels[group_id]
    }
  }
  plot_value <- tail(make.unique(c(names(data), ".plot_val")), 1L)

  # Compute plot values: rank or raw value
  rank_long <- data
  # Average one-based positions of tied values in an already ordered vector.
  rank_runs <- function(values, decreasing) {
    sizes <- getExportedValue("vctrs", "vec_run_sizes")(values)
    midpoints <- cumsum(sizes) - (sizes - 1) / 2
    rep(if (decreasing) midpoints else length(values) + 1 - midpoints, times = sizes)
  }

  if (use_rank) {
    rank_keys <- unique(c(group.by_internal, method.by_internal))
    rank_groups <- if (is.null(group.by) || length(rank_keys) == 1L) data[[method.by_internal]] else
      data[rank_keys]
    n <- length(rank_groups)
    ordered_methods <- is.integer(rank_groups) && n >= 1024L &&
      (isFALSE(is.unsorted(rank_groups)) ||
       (rank_groups[[1L]] > rank_groups[[n]] &&
        isFALSE(is.unsorted(-rank_groups[seq.int(1L, n, length.out = 32L)])) &&
        isFALSE(is.unsorted(-rank_groups))))
    rank_rows <- if (ordered_methods) {
      total <- sum(rank_groups)
      first <- if (rank_groups[[1L]] == 1L) 2 * n - total else total - n
      list(seq_len(first), seq.int(first + 1L, n))
    } else vctrs::vec_group_loc(rank_groups)$loc
    ranks <- rep(NA_real_, nrow(data))
    scores <- data[[value.by]]
    if (!is.object(scores)) {
      rank_sizes <- lengths(rank_rows)
      single <- rank_sizes == 1L
      if (all(single)) {
        ranks[] <- 1
        if (anyNA(scores)) ranks[is.na(scores)] <- NA_real_
      } else if (any(single)) {
        rows <- unlist(rank_rows[single], use.names = FALSE)
        ranks[rows] <- ifelse(is.na(scores[rows]), NA_real_, 1)
      }
      pairs <- rank_sizes == 2L
      if (any(pairs)) {
        rows <- matrix(unlist(rank_rows[pairs], use.names = FALSE), nrow = 2L)
        left <- rows[1L, ]
        right <- rows[2L, ]
        a <- scores[left]
        b <- scores[right]
        if (!anyNA(a) && !anyNA(b)) {
          base_rank <- 1 + 0.5 * (a == b)
          ranks[left] <- base_rank + (a < b)
          ranks[right] <- base_rank + (b < a)
        } else {
          rank_pair <- function(x, y) {
            out <- 1 + 0.5 * (x == y) + (x < y)
            out[is.na(y) & !is.na(x)] <- 1
            out
          }
          ranks[left] <- rank_pair(a, b)
          ranks[right] <- rank_pair(b, a)
        }
      }
      rank_rows <- rank_rows[rank_sizes > 2L]
    }
    for (idx in rank_rows) {
      values <- scores[idx]
      n <- length(values)
      ordinary <- !is.object(values) && n >= 128L
      decreasing <- ordinary && isTRUE(values[[1L]] > values[[n]])
      ordered <- if (decreasing) -unname(values) else values
      ranks[idx] <- if (ordinary && isTRUE(values[[1L]] == values[[n]] && min(values) == max(values))) {
        (n + 1) / 2
      } else if (ordinary && isFALSE(is.unsorted(ordered, strictly = TRUE))) {
        if (decreasing) seq_len(n) else seq.int(n, 1L)
      } else if (ordinary && n >= 1024L && isFALSE(is.unsorted(ordered)) &&
                 "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
        rank_runs(values, decreasing)
      } else rank(if (decreasing) ordered else -values, ties.method = "average", na.last = "keep")
    }
    rank_long[[plot_value]] <- ranks
  } else {
    rank_long[[plot_value]] <- rank_long[[value.by]]
  }
  rownames(rank_long) <- NULL

  # ---- Aggregate extra aesthetic columns before pivot ----
  extra_cols <- unique(c(size_by, alpha_by))
  extra_cols <- extra_cols[!is.null(extra_cols)]

  constant <- vapply(extra_cols, function(ec) {
    values <- rank_long[[ec]]
    is.numeric(values) && !is.object(values) && length(values) >= 1024L &&
      isTRUE(is.finite(values[[1L]]) && values[[1L]] == values[[length(values)]] &&
             min(values) == max(values))
  }, logical(1L), USE.NAMES = FALSE)
  variable_extra_cols <- extra_cols[!constant]
  if (length(variable_extra_cols)) {
    agg_groups <- if (is.null(group.by)) {
      by_feature <- vctrs::vec_group_loc(rank_long[[stat.by]])
      by_feature$key <- vctrs::new_data_frame(stats::setNames(
        list(by_feature$key, rep.int("all", length(by_feature$loc))),
        c(stat.by, group.by_internal)
      ))
      by_feature
    } else vctrs::vec_group_loc(rank_long[unique(c(stat.by, group.by_internal))])
    group_sizes <- lengths(agg_groups$loc)
    small <- group_sizes <= 2L
    all_small <- all(small)
    large_groups <- if (!all_small) agg_groups$loc[!small]
    singletons <- all(group_sizes == 1L)
    if (!singletons) {
      small_groups <- agg_groups$loc[small]
      small_sizes <- group_sizes[small]
      small_rows <- unlist(small_groups, use.names = FALSE)
      ends <- cumsum(as.double(small_sizes))
      first <- small_rows[ends - small_sizes + 1]
      last <- small_rows[ends]
    }
    agg_values <- list()
    previous_values <- previous_col <- NULL
    for (ec in variable_extra_cols) {
      values <- rank_long[[ec]]
      if (is.numeric(values) && !is.object(values) && length(values) >= 1024L) {
        if (rlang::is_reference(values, previous_values)) {
          agg_values[[ec]] <- agg_values[[previous_col]]
          next
        }
        previous_values <- values
        previous_col <- ec
      }
      if (!is.numeric(values) || is.object(values) || !any(small)) {
        agg_values[[ec]] <- vapply(agg_groups$loc, function(idx) mean(values[idx], na.rm = TRUE), numeric(1))
        next
      }
      if (singletons) {
        means <- as.double(values)
        if (anyNA(means)) means[is.na(means)] <- NaN
        if (!is.integer(values)) means[which(means == 0)] <- 0
        agg_values[[ec]] <- means
        next
      }
      a <- as.double(values[first])
      b <- as.double(values[last])
      means <- (a + b) / 2
      lower <- min(means)
      upper <- max(means)
      if (!is.finite(lower) || !is.finite(upper)) {
        overflow <- which(is.infinite(means) & is.finite(a) & is.finite(b))
        means[overflow] <- a[overflow] / 2 + b[overflow] / 2
        a_missing <- is.na(a)
        b_missing <- is.na(b)
        means[a_missing] <- b[a_missing]
        means[b_missing] <- a[b_missing]
        means[is.na(means)] <- NaN
      }
      if (!is.finite(lower) || !is.finite(upper) || (lower <= 0 && upper >= 0))
        means[which(means == 0)] <- 0
      if (all_small) {
        agg_values[[ec]] <- means
        next
      }
      result <- numeric(length(group_sizes))
      result[small] <- means
      result[!small] <- vapply(large_groups,
        function(idx) mean(values[idx], na.rm = TRUE), numeric(1))
      agg_values[[ec]] <- result
    }
    empty_aesthetics <- variable_extra_cols[!vapply(agg_values, .has_finite_plot_values, logical(1))]
    if (length(empty_aesthetics))
      cli::cli_warn("Mapped columns {.val {empty_aesthetics}} have no finite category/group means; points may be omitted or invisible.")
  }

  # Aggregate duplicates before pivot (mean per stat.by x group x method)
  pivot_keys <- unique(c(stat.by, group.by_internal, method.by_internal))
  pivot_data <- rank_long[, unique(c(pivot_keys, plot_value)), drop = FALSE]
  values <- pivot_data[[plot_value]]
  if (is.numeric(values) && !is.object(values)) {
    count_keys <- if (is.null(group.by)) c(stat.by, method.by_internal) else pivot_keys
    feature <- pivot_data[[stat.by]]
    n_long <- nrow(pivot_data)
    unique_rows <- FALSE
    if (is.null(group.by) && n_long >= 1024L &&
        (identical(class(feature), "factor") || identical(class(feature), c("ordered", "factor")))) {
      method <- pivot_data[[method.by_internal]]
      first_method <- method[[1L]]
      last_method <- method[[n_long]]
      if (first_method != last_method &&
          isFALSE(is.unsorted(if (first_method == 2L) -method else method))) {
        codes <- as.integer(feature)
        total <- sum(method)
        split_at <- if (first_method == 1L) 2 * n_long - total else total - n_long
        unique_rows <- isFALSE(is.unsorted(codes[seq_len(split_at)], strictly = TRUE)) &&
          isFALSE(is.unsorted(codes[seq.int(split_at + 1L, n_long)], strictly = TRUE))
      }
    }
    ids <- if (!unique_rows) vctrs::vec_group_id(pivot_data[count_keys])
    n_keys <- if (unique_rows) n_long else attr(ids, "n")
    complete <- unique_rows || n_keys == length(ids)
    first <- if (!complete) !duplicated(ids, nmax = n_keys)
    pivot_data <- if (complete) pivot_data[pivot_keys] else pivot_data[first, pivot_keys, drop = FALSE]
    scores <- as.double(if (complete) values else values[first])
    if (anyNA(scores)) scores[is.na(scores)] <- NaN
    if (!is.integer(values) && length(scores) && !isTRUE(min(scores) > 0 || max(scores) < 0))
      scores[which(scores == 0)] <- 0
    constant_scores <- !complete && length(values) >= 1024L && is.finite(values[[1L]]) &&
      isTRUE(values[[1L]] == values[[length(values)]] && min(values) == max(values))
    if (!complete && !constant_scores) {
      repeated <- tabulate(ids, nbins = n_keys) > 1L
      rows <- which(repeated[ids])
      groups <- split(rows, ids[rows])
      scores[as.integer(names(groups))] <- vapply(groups, function(idx) {
        mean(values[idx], na.rm = TRUE)
      }, numeric(1L))
    }
    pivot_data[[plot_value]] <- scores
  } else {
    groups <- vctrs::vec_group_loc(pivot_data[pivot_keys])
    pivot_data <- groups$key
    pivot_data[[plot_value]] <- vapply(groups$loc, function(idx) {
      mean(values[idx], na.rm = TRUE)
    }, numeric(1L))
  }
  key_order <- do.call(order, unname(lapply(pivot_data[pivot_keys], function(x) {
    if (identical(class(x), "factor") || identical(class(x), c("ordered", "factor"))) {
      labels <- levels(x)
      if (isFALSE(is.unsorted(labels, strictly = TRUE))) return(as.integer(x))
      if (!anyDuplicated(labels)) {
        ordering <- order(labels, na.last = TRUE)
        positions <- integer(length(labels))
        positions[ordering] <- seq_along(ordering)
        return(positions[as.integer(x)])
      }
      return(match(labels, sort(labels, na.last = TRUE))[as.integer(x)])
    }
    as.character(x)
  })))
  if (is.unsorted(key_order)) pivot_data <- pivot_data[key_order, , drop = FALSE]

  # Pivot to wide: one column per method
  method_names <- methods
  method_names[!nzchar(method_names)] <- ".method"
  method_cols <- tail(make.unique(c(stat.by, group.by_internal, extra_cols, method_names)), 2L)
  id_cols <- unique(c(stat.by, group.by_internal))
  pair_keys <- if (is.null(group.by) || length(id_cols) == 1L) pivot_data[[stat.by]] else
    pivot_data[id_cols]
  native_pair_factor <- (identical(class(pair_keys), "factor") ||
    identical(class(pair_keys), c("ordered", "factor"))) &&
    !anyNA(levels(pair_keys)) && !anyDuplicated(levels(pair_keys))
  native_pair_integer <- is.integer(pair_keys) && !is.object(pair_keys) && is.null(dim(pair_keys))
  pair_id <- if ((native_pair_factor || native_pair_integer) && length(pair_keys) >= 1024L &&
                 "vec_identify_runs" %in% getNamespaceExports("vctrs")) {
    getExportedValue("vctrs", "vec_identify_runs")(as.integer(pair_keys))
  } else if (is.data.frame(pair_keys) && nrow(pair_keys) >= 1024L &&
             all(vapply(pair_keys, function(key) {
               (identical(class(key), "factor") || identical(class(key), c("ordered", "factor"))) &&
                 !anyNA(levels(key)) && !anyDuplicated(levels(key))
             }, logical(1))) && "vec_identify_runs" %in% getNamespaceExports("vctrs")) {
    keys <- pair_keys
    if (ncol(keys) == 2L && as.double(nlevels(keys[[1L]])) * nlevels(keys[[2L]]) <=
        .Machine$integer.max && !anyNA(keys[[1L]]) && !anyNA(keys[[2L]])) {
      keys <- as.integer(keys[[1L]]) + (as.integer(keys[[2L]]) - 1L) * nlevels(keys[[1L]])
    }
    getExportedValue("vctrs", "vec_identify_runs")(keys)
  } else if (is.character(pair_keys) && !is.object(pair_keys) && length(pair_keys) >= 1024L &&
             "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
    probe <- seq.int(1L, length(pair_keys) - 1L, length.out = 32L)
    if (sum(pair_keys[probe] == pair_keys[probe + 1L], na.rm = TRUE) >= 8L) {
      sizes <- getExportedValue("vctrs", "vec_run_sizes")(pair_keys)
      first <- cumsum(sizes) - sizes + 1L
      if (!vctrs::vec_duplicate_any(pair_keys[first])) {
        structure(rep.int(seq_along(sizes), sizes), n = length(sizes))
      }
    }
  }
  if (is.null(pair_id)) pair_id <- vctrs::vec_group_id(pair_keys)
  n_pairs <- attr(pair_id, "n")
  rank_wide <- if (n_pairs == length(pair_id)) pivot_data[id_cols] else {
    first <- if (n_pairs == 1L) 1L else !duplicated(pair_id, nmax = n_pairs)
    pivot_data[first, id_cols, drop = FALSE]
  }
  for (i in seq_along(methods)) {
    rows <- which(pivot_data[[method.by_internal]] == i)
    column <- rep(NA_real_, nrow(rank_wide))
    column[pair_id[rows]] <- pivot_data[[plot_value]][rows]
    rank_wide[[method_cols[i]]] <- column
  }

  # Merge extra columns back into rank_wide
  if (length(variable_extra_cols))
    rows <- vctrs::vec_match(rank_wide[id_cols], agg_groups$key[id_cols])
  for (ec in setdiff(extra_cols, id_cols)) {
    rank_wide[[ec]] <- if (ec %in% variable_extra_cols) agg_values[[ec]][rows] else
      rep.int(as.double(rank_long[[ec]][[1L]]) + 0, nrow(rank_wide))
  }
  rownames(rank_wide) <- NULL

  # ---- Scale x/y values (only when use_rank = FALSE) ----
  .center_scale_vec <- function(x, complete, bounds = NULL, finite = NULL) {
    if (!length(x)) return(x)
    observed <- if (!complete) which(finite)
    if (!complete && !length(observed)) return(x)
    origin <- x[if (complete) 1L else observed[1L]]
    if (is.null(bounds)) bounds <- range(if (complete) x else x[observed])
    magnitude <- max(abs(bounds - origin))
    if (is.finite(magnitude)) {
      centered <- x - origin
    } else {
      scale <- max(abs(bounds))
      center <- origin / scale
      centered <- x / scale - center
      magnitude <- max(abs(bounds / scale - center))
    }
    if (magnitude > 0) centered <- centered / magnitude
    centered
  }

  .scale_vec <- function(x, method) {
    bounds <- if (length(x) && !is.object(x)) c(min(x), max(x))
    complete <- !is.null(bounds) && all(is.finite(bounds))
    finite <- NULL
    if (!complete) {
      bounds <- NULL
      finite <- is.finite(x)
      complete <- all(finite)
      if (!complete) x[!finite] <- NA_real_
    }
    if (method %in% c("minmax", "zscore")) {
      if (complete && length(bounds) && bounds[1L] == bounds[2L] &&
          (method == "minmax" || length(x) > 1L)) return(rep.int(0, length(x)))
      from_minimum <- method == "minmax" && complete && length(bounds) && x[[1L]] == bounds[1L]
      from_maximum <- method == "minmax" && complete && length(bounds) && x[[1L]] == bounds[2L]
      x <- .center_scale_vec(x, complete, bounds, finite)
      if (from_minimum) return(x)
      if (from_maximum) return(x + 1)
    }
    switch(method,
      "none"   = x,
      "minmax" = {
        if (!complete && !any(finite)) return(x)
        rng <- if (complete) c(min(x), max(x)) else range(x, na.rm = TRUE)
        if (rng[2] == rng[1]) {
          if (complete) x[] <- 0 else x[finite] <- 0
          return(x)
        }
        (x - rng[1]) / (rng[2] - rng[1])
      },
      "zscore" = {
        n <- if (complete) length(x) else sum(finite)
        if (n < 2L) return(rep(NA_real_, length(x)))
        mu <- mean(x, na.rm = !complete)
        sd_val <- stats::sd(x, na.rm = !complete)
        if (sd_val == 0) {
          if (complete) x[] <- 0 else x[finite] <- 0
          return(x)
        }
        (x - mu) / sd_val
      },
      "log1p" = {
        if (complete && length(bounds) && bounds[[1L]] >= 0) {
          if (bounds[[1L]] > 0) log1p(x) else log1p(abs(x))
        } else if (complete && length(bounds) && bounds[[2L]] < 0) {
          -log1p(abs(x))
        } else if (!complete && !is.object(x) && length(x) >= 1024L &&
                   min(Inf, x, na.rm = TRUE) > 0) {
          log1p(x)
        } else if (!complete && !is.object(x) && length(x) >= 1024L &&
                   max(-Inf, x, na.rm = TRUE) < 0) {
          -log1p(abs(x))
        } else log1p(abs(x)) * sign(x)
      },
      "rank"   = {
        if (complete && length(bounds) && bounds[[1L]] == bounds[[2L]]) {
          return(rep.int((length(x) + 1) / 2, length(x)))
        }
        decreasing <- complete && length(x) > 1L && x[[1L]] > x[[length(x)]]
        ordered <- if (decreasing) -x else x
        if (complete && isFALSE(is.unsorted(ordered, strictly = TRUE))) {
          as.double(if (decreasing) seq_along(x) else rev(seq_along(x)))
        } else if (complete && !is.object(x) && length(x) >= 1024L &&
                   isFALSE(is.unsorted(ordered)) && "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
          rank_runs(x, decreasing)
        } else rank(-x, ties.method = "average", na.last = "keep")
      },
      x  # fallback
    )
  }

  if (is.null(group.by)) {
    wide_groups <- "all"
    wide_rows <- list(loc = list(seq_len(nrow(rank_wide))))
  } else {
    wide_key <- rank_wide[[group.by_internal]]
    ordinary <- identical(class(wide_key), "factor") || identical(class(wide_key), c("ordered", "factor"))
    one_group <- ordinary && length(wide_key) >= 1024L &&
      isTRUE(unclass(wide_key)[[1L]] == unclass(wide_key)[[length(wide_key)]] &&
        !anyNA(levels(wide_key)) && min(unclass(wide_key)) == max(unclass(wide_key)))
    wide_rows <- if (one_group) list(key = wide_key[1L], loc = list(seq_along(wide_key))) else
      vctrs::vec_group_loc(wide_key)
    wide_groups <- as.character(wide_rows[["key"]])
  }
  if (!use_rank) {
    axis_scales <- c(scale_x, scale_y)
    shared_scale <- nrow(rank_wide) >= 1024L && axis_scales[1L] == axis_scales[2L] &&
      axis_scales[1L] != "none" &&
      identical(rank_wide[[method_cols[1L]]], rank_wide[[method_cols[2L]]], num.eq = FALSE)
    for (i in if (shared_scale) 1L else which(axis_scales != "none")) {
      values <- rank_wide[[method_cols[i]]]
      if (length(wide_groups) == 1L) {
        values <- .scale_vec(values, axis_scales[i])
      } else for (idx in wide_rows[["loc"]]) {
        values[idx] <- .scale_vec(values[idx], axis_scales[i])
      }
      rank_wide[[method_cols[i]]] <- values
    }
    if (shared_scale) rank_wide[[method_cols[2L]]] <- rank_wide[[method_cols[1L]]]
  }

  # ---- Spearman correlation per group ----
  groups <- wide_groups
  cor_method <- if (use_rank) "spearman" else "pearson"
  x_all <- rank_wide[[method_cols[1L]]]
  y_all <- rank_wide[[method_cols[2L]]]
  shared_coordinates <- rlang::is_reference(x_all, y_all)
  cor_values <- vapply(wide_rows[["loc"]], function(idx) {
    if (length(idx) < 3L) return(c(NA_real_, NA_real_))
    x <- if (length(groups) == 1L) x_all else x_all[idx]
    y <- if (shared_coordinates) x else if (length(groups) == 1L) y_all else y_all[idx]
    x_limits <- c(min(x), max(x))
    y_limits <- if (shared_coordinates) x_limits else c(min(y), max(y))
    finite_x <- all(is.finite(x_limits))
    finite_y <- all(is.finite(y_limits))
    if (!finite_x || !finite_y) {
      ok <- if (shared_coordinates || finite_y) is.finite(x) else if (finite_x) is.finite(y) else
        is.finite(x) & is.finite(y)
      if (sum(ok) < 3L) return(c(NA_real_, NA_real_))
      x <- x[ok]
      y <- if (shared_coordinates) x else y[ok]
      x_limits <- range(x)
      y_limits <- if (shared_coordinates) x_limits else range(y)
    }
    if (x_limits[1L] == x_limits[2L] || y_limits[1L] == y_limits[2L]) {
      return(c(NA_real_, NA_real_))
    }
    if (!use_rank) {
      x <- .center_scale_vec(x, complete = TRUE, bounds = x_limits)
      y <- if (shared_coordinates) x else .center_scale_vec(y, complete = TRUE, bounds = y_limits)
    }
    ct <- stats::cor.test(x, y, method = cor_method, exact = FALSE)
    c(ct$estimate, ct$p.value)
  }, numeric(2L))
  cor_results <- data.frame(group = groups, rho = unname(cor_values[1L, ]),
                            p.value = unname(cor_values[2L, ]), stringsAsFactors = FALSE)

  # Print correlation results, the coefficient named as in the subtitle
  cor_label <- if (use_rank) "rho" else "r"
  pr_table(stats::setNames(cor_results, c("group", cor_label, "P")),
           p_col = "P", digits = 3)

  # ---- Build subtitle with correlation info ----
  sub_parts <- sprintf("%s: %s = %.3f (p = %.3g)",
    cor_results$group, cor_label, cor_results$rho, cor_results$p.value)
  subtitle_lines <- character(length(sub_parts) + 1L)
  line_index <- 1L
  subtitle_line <- ""
  part_widths <- if (length(sub_parts) > 1L) nchar(sub_parts, type = "width") else 0L
  line_width <- 0L
  for (i in seq_along(sub_parts)) {
    part <- sub_parts[[i]]
    part_width <- part_widths[[i]]
    combined_width <- line_width + 4L + part_width
    if (!nzchar(subtitle_line) || combined_width > 80L) {
      if (nzchar(subtitle_line)) {
        subtitle_lines[line_index] <- subtitle_line
        line_index <- line_index + 1L
      }
      subtitle_line <- part
      line_width <- part_width
    } else {
      subtitle_line <- paste(subtitle_line, part, sep = "    ")
      line_width <- combined_width
    }
  }
  subtitle_lines[line_index] <- subtitle_line
  subtitle <- paste(subtitle_lines[seq_len(line_index)], collapse = "\n")

  # ---- Resolve palette ----
  n_groups <- length(groups)
  palette_names <- names(palette)
  if (!is.null(palette_names)) {
    if (!is.character(palette) || !is.null(dim(palette)) ||
        anyNA(palette_names) || anyDuplicated(palette_names) ||
        (any(!nzchar(palette_names)) && !"" %in% groups))
      cli::cli_abort("{.arg palette} must have unique, non-missing, non-empty group names, except for an observed empty group.")
    idx <- match(groups, palette_names)
    if (anyNA(idx))
      cli::cli_abort("Named {.arg palette} must cover every observed group: {.val {groups}}.")
    cols <- .resolve_color_values(palette[idx], "palette")
  } else if (is.null(palette) && n_groups > length(pal_lancet)) {
    cols <- as.character(pal_get("lancet", n = n_groups))
  } else {
    cols <- .resolve_color(palette, n = n_groups)
  }
  names(cols) <- groups

  # ---- Labels ----
  if (use_rank) {
    x_suffix <- "rank"
    y_suffix <- "rank"
    cor_type <- "Rank"
  } else {
    x_suffix <- if (scale_x == "none") "value" else scale_x
    y_suffix <- if (scale_y == "none") "value" else scale_y
    cor_type <- "Value"
  }
  if (is.null(title)) title <- sprintf("%s Correlation: %s vs %s",
                                       cor_type, methods[1], methods[2])
  if (is.null(xlab)) xlab <- sprintf("%s (%s)", methods[1], x_suffix)
  if (is.null(ylab)) ylab <- sprintf("%s (%s)", methods[2], y_suffix)

  # ---- Plot ----
  # Auto-show legend when size_by or alpha_by is used
  if (missing(legend.position) && identical(legend.position, "none") &&
      (!is.null(size_by) || !is.null(alpha_by))) {
    legend.position <- c(0.8, 0.2)
  }
  p <- .build_rank_cor_plot(
    rank_wide,
    columns = list(methods = method_cols, group = group.by_internal, stat = stat.by,
                   size = size_by, alpha = alpha_by),
    style = list(point_size = pt.size, alpha = alpha, label_size = label.size,
                 max_overlaps = max.overlaps, show_label = show.label, show_diag = show.diag,
                 facet = length(groups) > 1L, colors = cols, size_range = size_range,
                 alpha_range = alpha_range, legend_position = legend.position, base_size = base_size),
    labels = list(title = title, subtitle = subtitle, x = xlab, y = ylab,
                  size = size_label, alpha = alpha_label)
  )

  # ---- Save ----
  if (!is.null(filename)) {
    # measured before writing, which creates the file
    existed <- file.exists(filename)
    ggplot2::ggsave(filename, p,
                    width = width, height = height, dpi = 300, bg = "white")
    .cat_saved("PlotRankCor: the plot has been saved to", filename,
               sprintf("%sx%s in", format(width), format(height)), existed,
               toupper(tools::file_ext(filename)))
  }

  attr(p, "cor_results") <- cor_results
  p
}

# Construct mappings in a small frame that cannot retain analysis inputs.
.build_rank_cor_plot <- function(data, columns, style, labels) {
  force(data)
  force(columns)
  force(style)
  force(labels)
  size_label <- labels$size %||% columns$size
  alpha_label <- labels$alpha %||% columns$alpha
  if (".data" %in% unlist(columns, use.names = FALSE)) {
    alias <- utils::tail(make.unique(c(names(data), ".plot_data")), 1L)
    data[[alias]] <- data[[".data"]]
    columns <- lapply(columns, function(x) {
      if (".data" %in% x) x[x == ".data"] <- alias
      x
    })
  }
  p <- ggplot2::ggplot(data, ggplot2::aes(
    x = .data[[columns$methods[1]]], y = .data[[columns$methods[2]]]))
  point_aes <- ggplot2::aes(color = .data[[columns$group]])
  if (!is.null(columns$size))
    point_aes <- utils::modifyList(point_aes, ggplot2::aes(size = .data[[columns$size]]))
  if (!is.null(columns$alpha))
    point_aes <- utils::modifyList(point_aes, ggplot2::aes(alpha = .data[[columns$alpha]]))
  fixed_params <- list()
  if (is.null(columns$size)) fixed_params$size <- style$point_size
  if (is.null(columns$alpha)) fixed_params$alpha <- style$alpha
  p <- p + do.call(ggplot2::geom_point, c(list(mapping = point_aes), fixed_params))

  if (style$show_diag)
    p <- p + ggplot2::geom_abline(slope = 1, intercept = 0,
                                 linetype = "dashed", color = "grey50")
  if (style$show_label)
    p <- p + ggrepel::geom_text_repel(ggplot2::aes(label = .data[[columns$stat]]),
                                     size = style$label_size, max.overlaps = style$max_overlaps)
  if (style$facet)
    p <- p + ggplot2::facet_wrap(ggplot2::vars(!!rlang::sym(columns$group)))

  p <- p + ggplot2::scale_color_manual(values = style$colors)
  if (!is.null(columns$size))
    p <- p + ggplot2::scale_size_continuous(range = style$size_range, name = size_label)
  if (!is.null(columns$alpha))
    p <- p + ggplot2::scale_alpha_continuous(range = style$alpha_range, name = alpha_label)
  p <- p + ggplot2::labs(title = labels$title, subtitle = labels$subtitle,
                        x = labels$x, y = labels$y) +
    theme_my(base_size = style$base_size, legend.position = style$legend_position)
  if (!is.null(columns$size) || !is.null(columns$alpha))
    p <- p + ggplot2::theme(legend.title = ggplot2::element_text())
  p
}
