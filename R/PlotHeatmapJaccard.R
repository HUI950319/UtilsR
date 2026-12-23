# =============================================================================
# PlotHeatmapJaccard.R -- Jaccard similarity heatmap for set overlaps
# =============================================================================

#' Jaccard Similarity Heatmap
#'
#' Computes pairwise Jaccard similarity between groups based on a set of named
#' variables (e.g. top genes, features), then draws a colour-coded heatmap with
#' optional numeric labels per cell and optional coloured axis strips.
#'
#' @param data A data.frame containing at least a group column and a name column.
#'   Rows with missing group labels or feature names do not contribute to sets.
#'   Labelled and \code{integer64} columns use their class-defined missing values,
#'   including SPSS user-missing codes, even in a fresh R session. Interpreting
#'   these classes requires \pkg{haven} and \pkg{bit64}, respectively.
#'   \code{Duration}, \code{Period} and \code{Interval} inputs require
#'   \pkg{lubridate}. Their complete value components are retained for grouping
#'   and feature matching.
#' @param group_col A single non-missing, non-empty grouping column name
#'   (e.g. cell type). Default \code{"cell_type"}. Its character representation
#'   supplies matrix and axis labels; the original values are retained for
#'   matching.
#' @param name_col A single non-missing, non-empty feature/gene column name used
#'   to compute Jaccard similarity. Default \code{"gene"}.
#' @param title Plot title. Default \code{"Jaccard Similarity"}.
#' @param group_levels Character vector specifying the display order of groups on
#'   both axes. Non-missing entries must have unique character representations;
#'   missing entries are ignored. Unobserved groups are retained as empty sets.
#'   \code{NULL} = factor levels (if factor) or data appearance order.
#'   Typed level vectors use class-defined missing values and the same package
#'   requirements as \code{data}.
#' @param midpoint Midpoint of the colour gradient. Default \code{0.1}.
#' @param text_size Size of the numeric labels inside each cell. Default \code{2.5}.
#'   Set to \code{0} to hide labels.
#' @param show_diag Logical. Whether to show diagonal values. Default \code{FALSE}
#'   (diagonal is set to \code{NA} and shown in grey).
#' @param low_color Low end of the fill gradient. Default \code{"white"}.
#' @param high_color High end of the fill gradient. Default \code{"#B2182B"}.
#' @param show_strip Logical. Whether to draw coloured annotation strips along
#'   the bottom (X axis) and left (Y axis) of the heatmap. Default \code{FALSE}.
#' @param strip_colors Character vector of colours for each group strip.
#'   \code{NULL} = auto palette (same order as \code{group_levels} / \code{ct_names}).
#'   The 16-colour auto palette repeats for additional groups, as do shorter
#'   custom palettes.
#' @param strip_size Numeric. Width/height of the colour strip in data units.
#'   Default \code{0.45}.
#' @param return_type What to return: \code{"plot"} (default, the ggplot object),
#'   \code{"data"} (the Jaccard similarity matrix), or \code{"both"}
#'   (a list with elements \code{plot} and \code{matrix}).
#'   Matrix-only output skips plotting when \code{filename = NULL}; a requested
#'   file is still drawn and saved.
#' @param filename Output file path. \code{NULL} = no save.
#' @param width Output width in inches. Default \code{10}.
#' @param height Output height in inches. Default \code{9}.
#' @param dpi Output resolution. Default \code{300}.
#'
#' @return Depends on \code{return_type}:
#'   \describe{
#'     \item{"plot"}{A \code{ggplot} object (default).}
#'     \item{"data"}{A numeric matrix of pairwise Jaccard similarities.}
#'     \item{"both"}{A list with elements \code{plot} and \code{matrix}.}
#'   }
#'   Empty sets have similarity \code{0} to every group, including themselves.
#'   Returned plots retain heatmap inputs rather than the original data frame.
#'
#' @examples
#' \dontrun{
#' library(ToyData)
#' data(Toy_gene_importance)
#'
#' # Basic Jaccard heatmap
#' PlotHeatmapJaccard(Toy_gene_importance, name_col = "gene")
#'
#' # With coloured axis strips
#' PlotHeatmapJaccard(Toy_gene_importance, name_col = "gene", show_strip = TRUE)
#'
#' # Custom title and return matrix
#' res <- PlotHeatmapJaccard(Toy_gene_importance, name_col = "gene",
#'                            title = "Gene Importance Jaccard",
#'                            return_type = "both")
#' res$matrix
#' }
#'
#' @export
PlotHeatmapJaccard <- function(
    data,
    group_col    = "cell_type",   # grouping column
    name_col     = "gene",        # feature/name column
    title        = "Jaccard Similarity",
    group_levels = NULL,          # display order for both axes (NULL = auto)
    midpoint     = 0.1,           # colour gradient midpoint
    text_size    = 2.5,           # cell label size (0 = hide)
    show_diag    = FALSE,         # show diagonal values
    low_color    = "white",       # gradient low colour
    high_color   = "#B2182B",     # gradient high colour
    show_strip   = FALSE,         # draw coloured axis strips
    strip_colors = NULL,          # colours for each group strip (NULL = auto)
    strip_size   = 0.45,          # strip width/height in data units
    return_type  = c("plot", "data", "both"),  # return plot / matrix / both
    filename     = NULL,          # output path (NULL = no save)
    width        = 10,
    height       = 9,
    dpi          = 300
) {
  if (!is.null(filename)) .check_plot_filename(filename)
  # ---- Check dependencies ----
  if (!requireNamespace("ggplot2", quietly = TRUE))
    stop("Package 'ggplot2' is required.", call. = FALSE)
  return_type <- match.arg(return_type)
  if (!is.data.frame(data)) stop("'data' must be a data.frame.", call. = FALSE)

  # ---- Validate columns ----
  column_selectors <- list(group_col = group_col, name_col = name_col)
  for (argument in names(column_selectors)) {
    selector <- column_selectors[[argument]]
    if (!is.atomic(selector) || !is.null(dim(selector)) || length(selector) != 1L || anyNA(selector) ||
        (is.character(selector) && !nzchar(selector))) {
      stop(sprintf("'%s' must be a single non-missing, non-empty column selector.", argument),
           call. = FALSE)
    }
  }
  if (anyNA(names(data)) || any(!nzchar(names(data))) || anyDuplicated(names(data)))
    stop("'data' must have unique, non-missing, non-empty column names.", call. = FALSE)
  for (col in c(group_col, name_col)) {
    if (!col %in% colnames(data))
      stop(sprintf("Column '%s' not found in data.", col), call. = FALSE)
    if (!is.null(dim(data[[col]])))
      stop(sprintf("Column '%s' must be one-dimensional.", col), call. = FALSE)
  }
  if (!is.null(dim(group_levels)))
    stop("'group_levels' must be a one-dimensional vector.", call. = FALSE)
  class_inputs <- list(data[[group_col]], data[[name_col]], group_levels)
  labelled <- vapply(class_inputs, inherits, logical(1), what = "haven_labelled")
  if (any(labelled) && !requireNamespace("haven", quietly = TRUE))
    stop("Interpreting labelled inputs requires package 'haven'.", call. = FALSE)
  integer64 <- vapply(class_inputs, inherits, logical(1), what = "integer64")
  if (any(integer64) && !requireNamespace("bit64", quietly = TRUE))
    stop("Interpreting integer64 inputs requires package 'bit64'.", call. = FALSE)
  time_classes <- c("Duration", "Period", "Interval")
  timespan <- vapply(class_inputs, inherits, logical(1), what = time_classes)
  if (any(timespan) && !requireNamespace("lubridate", quietly = TRUE))
    stop("Interpreting time span inputs requires package 'lubridate'.", call. = FALSE)

  # ---- 1. Group order (priority: group_levels > factor levels > data order) ----
  ct_names <- if (!is.null(group_levels)) {
    group_levels
  } else if (is.factor(data[[group_col]])) {
    levels(data[[group_col]])
  } else if (timespan[1L]) {
    vctrs::vec_unique(data[[group_col]])
  } else {
    unique(data[[group_col]])
  }
  if (is.object(ct_names) || anyNA(ct_names)) ct_names <- ct_names[!is.na(ct_names)]
  # Keep typed group keys separate from their display labels.
  ct_labels <- as.character(ct_names)
  if (anyDuplicated(ct_labels)) {
    ct_labels <- as.character(.butterfly_category_labels(ct_names))
    if (anyDuplicated(ct_labels))
      stop("'group_levels' must not contain duplicate non-missing groups.", call. = FALSE)
  }
  n_ct <- length(ct_names)
  if (n_ct == 0L)
    stop("No non-missing groups available.", call. = FALSE)

  # ---- 2. Build per-group feature sets ----
  group_values <- data[[group_col]]
  complete_values <- function(x) {
    if (!is.object(x)) return(!anyNA(x))
    if (identical(class(x), "factor") || identical(class(x), c("ordered", "factor"))) {
      return(!anyNA(unclass(x)))
    }
    isFALSE(.native_time_na(x))
  }
  features <- data[[name_col]]
  if (return_type == "data" && is.null(filename) && is.null(group_levels) &&
      !is.object(group_values) && (is.integer(group_values) || is.logical(group_values) ||
                                    is.character(group_values)) &&
      rlang::is_reference(group_values, features)) {
    overlap <- diag(1, n_ct)
    dimnames(overlap) <- list(ct_labels, ct_labels)
    return(overlap)
  }
  group_complete <- complete_values(group_values)
  feature_complete <- if (rlang::is_reference(features, group_values)) group_complete else
    complete_values(features)
  complete <- group_complete && feature_complete
  non_missing <- if (complete) TRUE else if (group_complete) !is.na(features) else
    if (feature_complete) !is.na(group_values) else !is.na(group_values) & !is.na(features)
  if (return_type == "data" && is.null(filename) && !complete &&
      !any(non_missing) && !is.object(features) && !is.object(group_values) &&
      is.atomic(features) && is.atomic(group_values) && !is.object(ct_names)) {
    return(matrix(0, n_ct, n_ct, dimnames = list(ct_labels, ct_labels)))
  }
  if (return_type == "data" && is.null(filename) && n_ct == 1L &&
      is.null(group_levels) &&
      (complete || (!is.object(group_values) && is.atomic(group_values)) ||
        identical(class(group_values), "factor") ||
        identical(class(group_values), c("ordered", "factor"))) &&
      (!is.factor(group_values) || !anyNA(levels(group_values)))) {
    # The diagonal only needs to know whether the group has any features.
    present <- nrow(data) > 0L && any(non_missing)
    return(matrix(as.double(present), 1L, 1L, dimnames = list(ct_labels, ct_labels)))
  }
  if (inherits(group_values, "haven_labelled"))
    group_values <- as.vector(group_values)
  factor_groups <- identical(class(group_values), "factor") ||
    identical(class(group_values), c("ordered", "factor"))
  indexable_groups <- factor_groups || (is.character(group_values) && !is.object(group_values))
  lookup_levels <- if (factor_groups && is.factor(ct_names)) as.character(ct_names) else
    if (inherits(ct_names, "haven_labelled")) as.vector(ct_names) else ct_names
  base_groups <- !is.object(group_values) && !is.object(lookup_levels) &&
    ((is.numeric(group_values) && is.numeric(lookup_levels)) ||
     (is.logical(group_values) && is.logical(lookup_levels)))
  time_groups <- timespan[1L] && identical(class(group_values), class(ct_names))
  scalar_time_groups <- inherits(group_values, c("Date", "POSIXt", "difftime")) &&
    identical(class(group_values), class(ct_names))
  integer64_levels <- inherits(ct_names, "integer64")
  integer64_groups <- (integer64[1L] && integer64_levels) ||
    (integer64[1L] && !is.object(ct_names) && is.numeric(ct_names) &&
                       !is.complex(ct_names)) ||
    (integer64[3L] && !is.object(group_values) && is.numeric(group_values) &&
       !is.complex(group_values))
  group_rows <- if (complete && n_ct == 1L && is.null(group_levels) &&
                    (!factor_groups || !anyNA(levels(group_values)))) {
    list(seq_len(nrow(data)))
  } else if (base_groups || time_groups || scalar_time_groups || integer64_groups ||
             (indexable_groups && is.character(lookup_levels) && !is.object(lookup_levels))) {
    rows <- if (complete) seq_len(nrow(data)) else which(non_missing)
    keys <- if (complete) group_values else group_values[rows]
    labels <- lookup_levels
    if (time_groups) {
      keys <- vctrs::vec_proxy_equal(keys)
      labels <- vctrs::vec_proxy_equal(labels)
    } else if (scalar_time_groups) {
      if (inherits(keys, "difftime")) {
        keys <- as.numeric(keys, units = "secs")
        labels <- as.numeric(labels, units = "secs")
      } else if (identical(class(keys), "Date") || identical(class(keys), c("POSIXct", "POSIXt"))) {
        keys <- unclass(keys)
        labels <- unclass(labels)
      } else {
        keys <- as.numeric(keys)
        labels <- as.numeric(labels)
      }
    } else if (integer64_groups) {
      as_group_key <- function(value) {
        valid <- is.finite(value) & value > -2^63 & value < 2^63 & value == trunc(value)
        value[!valid] <- NA_real_
        bit64::as.integer64(value)
      }
      if (!integer64[1L]) keys <- as_group_key(keys)
      if (!integer64_levels) labels <- as_group_key(labels)
    }
    if (return_type == "data" && is.null(filename) && n_ct == 1L) {
      found <- if (integer64_groups || time_groups) {
        !is.na(vctrs::vec_match(labels, keys))
      } else if (factor_groups) {
        code <- match(labels[[1L]], levels(keys))
        !is.na(code) && match(code, as.integer(keys), nomatch = 0L) > 0L
      } else match(labels[[1L]], keys, nomatch = 0L) > 0L
      return(matrix(as.double(found), 1L, 1L, dimnames = list(ct_labels, ct_labels)))
    }
    ids <- if (integer64_groups || time_groups) {
      vctrs::vec_match(keys, labels)
    } else if (factor_groups) {
      if (identical(levels(keys), labels)) {
        as.integer(keys)
      } else if (nlevels(keys) >= 1024L && nlevels(keys) > 4 * length(keys)) {
        tally <- .factor_tally(keys)
        matched <- match(levels(keys)[tally$codes], labels)
        if (identical(tally$codes, seq_along(tally$codes))) matched[tally$row_codes] else
          matched[match(tally$row_codes, tally$codes)]
      } else match(levels(keys), labels)[as.integer(keys)]
    } else {
      match(keys, labels)
    }
    if (n_ct == 1L) {
      list(if (anyNA(ids)) rows[which(ids == 1L)] else rows)
    } else if (n_ct >= 128L && length(ids) == n_ct && identical(ids, seq_len(n_ct))) {
      as.list(rows)
    } else if (n_ct >= 128L && length(ids) == n_ct &&
               isTRUE(ids[[1L]] == n_ct && ids[[n_ct]] == 1L) &&
               identical(ids, seq.int(n_ct, 1L))) {
      as.list(rev(rows))
    } else if (complete && length(ids) >= 1024L && n_ct <= length(ids) / 4L &&
               (isFALSE(is.unsorted(ids)) ||
                (isTRUE(ids[[1L]] > ids[[length(ids)]]) &&
                 isFALSE(is.unsorted(-ids[seq.int(1L, length(ids), length.out = 32L)])) &&
                 isFALSE(is.unsorted(-ids)))) &&
               "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
      sizes <- getExportedValue("vctrs", "vec_run_sizes")(ids)
      ends <- cumsum(sizes)
      blocks <- Map(seq.int, ends - sizes + 1L, ends)
      if (length(sizes) == n_ct && ids[[1L]] == 1L) blocks else {
        groups <- rep(list(integer()), n_ct)
        groups[ids[ends]] <- blocks
        groups
      }
    } else split(rows, structure(ids, levels = as.character(seq_len(n_ct)), class = "factor"))
  } else NULL
  if (return_type == "data" && is.null(filename) && n_ct == 1L && !is.null(group_rows)) {
    present <- length(group_rows[[1L]]) > 0L
    return(matrix(as.double(present), 1L, 1L, dimnames = list(ct_labels, ct_labels)))
  }
  # Cache equality proxies without repeatedly restoring S4 time span objects.
  typed_features <- timespan[2L] || integer64[2L] || inherits(features, "POSIXlt")
  factor_features <- identical(class(features), "factor") ||
    identical(class(features), c("ordered", "factor"))
  feature_values <- if (typed_features) vctrs::vec_proxy_equal(features) else
    if (factor_features) as.integer(features) else features
  if (is.null(group_rows)) {
    ct_keys <- if (inherits(ct_names, time_classes)) {
      lapply(seq_len(n_ct), function(i) ct_names[i])
    } else {
      as.list(ct_names)
    }
    group_labels <- if (timespan[1L] && any(vapply(ct_keys, is.character, logical(1)))) {
      as.character(group_values)
    } else {
      NULL
    }
  }
  top_sets <- lapply(
    stats::setNames(seq_len(n_ct), ct_labels),
    function(i) {
      if (!is.null(group_rows)) {
        rows <- group_rows[[i]]
      } else {
        ct <- ct_keys[[i]]
        group_match <- if (timespan[1L] && is.character(ct)) {
          group_labels == ct
        } else if (is.character(group_values) && inherits(ct, time_classes)) {
          group_values == as.character(ct)
        } else if (timespan[1L] && inherits(ct, time_classes)) {
          vctrs::vec_equal(group_values, ct, na_equal = FALSE)
        } else if (is.character(ct) && inherits(group_values, c("Date", "POSIXt"))) {
          key <- tryCatch(
            if (inherits(group_values, "Date")) as.Date(ct) else
              as.POSIXct(ct, tz = (attr(group_values, "tzone", exact = TRUE) %||% "")[[1L]]),
            error = function(e) NA
          )
          if (is.na(key)) FALSE else group_values == key
        } else {
          group_values == ct
        }
        rows <- which(group_match & non_missing)
      }
      values <- if (typed_features) {
        vctrs::vec_slice(feature_values, rows)
      } else if (!is.object(feature_values) && length(rows) == length(feature_values)) {
        feature_values
      } else feature_values[rows]
      if (typed_features) return(vctrs::vec_unique(values))
      values <- as.vector(values)
      if (length(values) <= 1L && is.atomic(values)) return(values)
      if (is.logical(values) && length(values) >= 1024L &&
          isTRUE(values[[1L]] != values[[length(values)]])) {
        return(c(values[[1L]], values[[length(values)]]))
      }
      n <- length(values)
      if (is.logical(values) && n >= 1024L && !anyNA(values)) {
        both <- if (values[[1L]]) !all(values) else any(values)
        return(if (both) c(values[[1L]], !values[[1L]]) else values[1L])
      }
      order_key <- values
      if (is.numeric(values)) {
        if (n >= 1024L && isTRUE(values[[1L]] == values[[n]] && min(values) == max(values)))
          return(values[1L])
        descending <- n >= 1024L && isTRUE(values[[1L]] > values[[n]]) &&
          isFALSE(is.unsorted(-values[seq.int(1L, n, length.out = 32L)]))
        if (descending) order_key <- -values
        if (isFALSE(is.unsorted(order_key, strictly = TRUE))) return(values)
      }
      if (is.numeric(values) && n >= 1024L && isFALSE(is.unsorted(order_key))) {
        n <- length(values)
        if ("vec_run_sizes" %in% getNamespaceExports("vctrs")) {
          sizes <- getExportedValue("vctrs", "vec_run_sizes")(values)
          return(values[cumsum(sizes)])
        }
        return(values[c(1L, which(values[-1L] != values[-n]) + 1L)])
      }
      if (is.character(values) && length(values) >= 1024L) {
        n <- length(values)
        at <- seq.int(1L, n - 1L, length.out = 32L)
        if (sum(values[at] == values[at + 1L], na.rm = TRUE) >= 24L &&
            "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
          sizes <- getExportedValue("vctrs", "vec_run_sizes")(values)
          if (length(sizes) < n / 4L) return(unique(values[cumsum(sizes)]))
        }
      }
      unique(values)
    }
  )
  set_sizes <- if (typed_features) {
    vapply(top_sets, vctrs::vec_size, numeric(1L))
  } else {
    as.double(lengths(top_sets))
  }

  comparison_sizes <- set_sizes
  # ---- 3. Compute pairwise Jaccard similarity ----
  jmat <- matrix(0, nrow = n_ct, ncol = n_ct,
                 dimnames = list(ct_labels, ct_labels))
  occupied <- which(set_sizes > 0L)
  jmat[occupied + (occupied - 1) * n_ct] <- 1
  if ((typed_features || is.atomic(feature_values)) && length(occupied) >= 8L &&
      all(set_sizes[occupied] == 1L)) {
    member_ids <- if (typed_features) {
      members <- do.call(vctrs::vec_c, unname(top_sets[occupied]))
      vctrs::vec_group_id(members)
    } else {
      members <- unlist(top_sets[occupied], use.names = FALSE)
      if (anyDuplicated(members)) match(members, members)
    }
    if (length(member_ids)) {
      if (all(member_ids == member_ids[[1L]])) {
        jmat[occupied, occupied] <- 1
      } else {
        counts <- tabulate(member_ids)
        shared <- counts[member_ids] > 1L
        for (block in split(occupied[shared], member_ids[shared])) jmat[block, block] <- 1
      }
    }
    occupied <- integer()
  }
  if (length(occupied) > 4L && all(set_sizes[occupied] == set_sizes[occupied[1L]])) {
    first_set <- top_sets[[occupied[1L]]]
    equal_sets <- TRUE
    for (i in occupied[-1L]) {
      other <- top_sets[[i]]
      # Both sets already hold distinct members and have equal lengths.
      if (identical(first_set, other)) next
      if (!typed_features && is.integer(first_set) && is.integer(other) && length(other) >= 1024L &&
          isTRUE(first_set[[1L]] != other[[1L]]) && isFALSE(is.unsorted(first_set)) &&
          isFALSE(is.unsorted(other))) {
        equal_sets <- FALSE
        break
      }
      same <- if (typed_features) {
        !anyNA(vctrs::vec_match(other, first_set))
      } else is.atomic(first_set) && !anyNA(match(other, first_set))
      if (!same) {
        equal_sets <- FALSE
        break
      }
    }
    if (equal_sets) {
      jmat[occupied, occupied] <- 1
      occupied <- integer()
    }
  }
  if (!typed_features && !is.object(feature_values) && is.numeric(feature_values) &&
      length(occupied) > 4L && sum(set_sizes) >= 2048L) {
    limits <- vapply(top_sets[occupied], function(x) c(min(x), max(x)), numeric(2L))
    starts <- limits[1L, ]
    upper <- limits[2L, ]
    if (!isFALSE(is.unsorted(starts))) {
      by_start <- order(starts)
      starts <- starts[by_start]
      upper <- upper[by_start]
    }
    if (all(upper[-length(upper)] < starts[-1L])) occupied <- integer()
  }
  first_at <- NULL
  sparse_pairs <- length(occupied) > 16L && !typed_features && is.atomic(feature_values)
  if (sparse_pairs) {
    membership <- unlist(top_sets, use.names = FALSE)
    if (!anyDuplicated(membership)) {
      occupied <- integer()
      sparse_pairs <- FALSE
    }
  }
  if (sparse_pairs) {
    first_at <- match(membership, membership)
    repeated <- which(first_at != seq_along(membership))
    first <- first_at[repeated]
    extra <- which(duplicated(first))
    fourth <- if (length(extra)) extra[duplicated(first[extra])] else integer()
    higher_pairs <- list()
    rest <- fourth
    next_rows <- rest[duplicated(first[rest])]
    # Each additional occurrence contributes one pair with each earlier one.
    while (length(next_rows) && length(higher_pairs) < 4L) {
      prior <- rest[match(first[next_rows], first[rest])]
      higher_pairs[[length(higher_pairs) + 1L]] <- list(later = next_rows, prior = prior)
      rest <- next_rows
      next_rows <- rest[duplicated(first[rest])]
    }
    sparse_pairs <- !length(next_rows)
    if (sparse_pairs && length(repeated)) {
      if (length(repeated) < length(membership) / 8) {
        ends <- cumsum(set_sizes)
        i <- findInterval(repeated - 1, ends) + 1L
        j <- findInterval(first - 1, ends) + 1L
      } else {
        groups <- rep(seq_len(n_ct), times = set_sizes)
        i <- groups[repeated]
        j <- groups[first]
      }
      # Count pairs between later memberships as well as pairs with the first.
      if (length(extra)) {
        previous <- match(first[extra], first)
        third <- if (length(fourth)) extra[match(first[fourth], first[extra])]
        later_groups <- i
        j <- c(j, later_groups[previous], later_groups[third])
        i <- c(i, later_groups[extra], later_groups[fourth])
        for (step in higher_pairs) {
          j <- c(j, later_groups[step$prior])
          i <- c(i, later_groups[step$later])
        }
      }
      slots <- as.double(n_ct) * n_ct
      keys <- if (slots <= .Machine$integer.max) {
        i + (j - 1L) * as.integer(n_ct)
      } else i + (j - 1) * n_ct
      if (slots <= .Machine$integer.max && slots <= length(keys)) {
        counts <- tabulate(keys, nbins = slots)
        pairs <- which(counts > 0L)
        counts <- counts[pairs]
      } else if (length(keys) == 1L) {
        pairs <- keys
        counts <- 1L
      } else {
        ids <- vctrs::vec_group_id(keys)
        distinct <- attr(ids, "n")
        if (distinct == length(keys)) {
          pairs <- keys
          counts <- rep.int(1L, distinct)
        } else {
          pairs <- if (distinct == 1L) keys[1L] else keys[!duplicated(ids, nmax = distinct)]
          counts <- tabulate(ids, nbins = distinct)
        }
      }
      i <- (pairs - 1) %% n_ct + 1
      j <- (pairs - 1) %/% n_ct + 1
      values <- counts / (set_sizes[i] + set_sizes[j] - counts)
      jmat[pairs] <- values
      jmat[j + (i - 1) * n_ct] <- values
    }
    if (sparse_pairs) occupied <- integer()
  }
  if (length(occupied) > 4L) {
    shared <- if (!is.null(first_at)) {
      shared <- logical(length(first_at))
      shared[c(first, repeated)] <- TRUE
      shared
    } else if (typed_features) {
      membership <- do.call(vctrs::vec_c, unname(top_sets))
      vctrs::vec_duplicate_detect(membership)
    } else {
      membership <- if (is.list(feature_values)) do.call(c, unname(top_sets)) else
        unlist(top_sets, use.names = FALSE)
      if (typeof(membership) %in% c("integer", "double")) {
        vctrs::vec_duplicate_detect(membership)
      } else {
        duplicated(membership) | duplicated(membership, fromLast = TRUE)
      }
    }
    if (is.null(first_at) && !any(shared)) {
      occupied <- integer()
    } else if (!is.null(first_at) || !all(shared)) {
      end <- cumsum(set_sizes)
      for (i in occupied) {
        rows <- seq.int(end[i] - set_sizes[i] + 1, end[i])
        included <- shared[rows]
        top_sets[[i]] <- if (!is.null(first_at)) first_at[rows[included]] else
          if (typed_features) vctrs::vec_slice(top_sets[[i]], which(included)) else
            top_sets[[i]][included]
      }
      comparison_sizes <- if (typed_features) vapply(top_sets, vctrs::vec_size, integer(1L)) else
        lengths(top_sets)
      occupied <- which(comparison_sizes > 0L)
    }
  }
  if (!is.null(first_at) && length(occupied) > 16L && all(comparison_sizes[occupied] == 1L)) {
    # Reuse one member ID per group and fill each column without a second matrix.
    member <- vapply(occupied, function(i) top_sets[[i]][[1L]], numeric(1L))
    for (block in split(occupied, member)) {
      sizes <- set_sizes[block]
      if (length(block) > 1L && min(sizes) == max(sizes)) {
        jmat[block, block] <- 1 / (2 * sizes[[1L]] - 1)
        jmat[block + (block - 1) * n_ct] <- 1
        next
      }
      for (i in block) {
        jmat[block, i] <- 1 / (sizes + set_sizes[i] - 1)
        jmat[i, i] <- 1
      }
    }
    occupied <- integer()
  }
  bounds <- if (!typed_features && length(occupied) > 2L &&
                is.numeric(feature_values) && sum(set_sizes[occupied] >= 1024L) > 2L) {
    lapply(top_sets, function(values) if (length(values) >= 1024L) range(values))
  }
  dense <- rep.int(NA, n_ct)
  sorted_large <- rep.int(NA, n_ct)
  previous_large_id <- interval_vector <- NULL
  dense_set <- function(i, values, limits) {
    if (is.na(dense[[i]])) {
      dense[[i]] <<- length(values) == as.double(limits[2L]) - limits[1L] + 1 &&
        (is.integer(values) || (max(abs(limits)) < 2^52 && all(values == trunc(values))))
    }
    dense[[i]]
  }
  for (pos in seq_along(occupied)) {
    i <- occupied[pos]
    gi <- top_sets[[i]]
    size_i <- comparison_sizes[i]
    for (j in occupied[seq_len(pos - 1L)]) {
      gj <- top_sets[[j]]
      size_j <- comparison_sizes[j]
      n_intersect <- if (identical(gi, gj)) {
        if (typed_features) vctrs::vec_size(gi) else size_i
      } else if (typed_features) {
        sum(vctrs::vec_in(gi, gj))
      } else if (size_j == 1L) {
        as.integer(gj %in% gi)
      } else if (size_i == 1L) {
        as.integer(gi %in% gj)
      } else if (is.numeric(gi) && is.numeric(gj) && max(size_i, size_j) >= 65536L &&
                 min(size_i, size_j) <= max(size_i, size_j) / 64) {
        shorter <- size_i < size_j
        small <- if (shorter) gi else gj
        large <- if (shorter) gj else gi
        large_id <- if (shorter) j else i
        if (is.na(sorted_large[[large_id]])) sorted_large[[large_id]] <- isFALSE(is.unsorted(large))
        if (sorted_large[[large_id]]) {
          first <- large[[1L]]
          last <- large[[length(large)]]
          if (is.integer(large) && is.integer(small) && !is.object(large) && !is.object(small) &&
              length(large) == as.double(last) - first + 1) {
            sum(small >= first & small <= last)
          } else {
            if (!identical(large_id, previous_large_id)) {
              interval_vector <- if (is.integer(large) && !is.object(large)) as.double(large) else large
              previous_large_id <- large_id
            }
            large <- interval_vector
            at <- findInterval(small, large)
            if (min(at) > 0L) {
              sum(large[at] == small)
            } else {
              present <- which(at > 0L)
              sum(large[at[present]] == small[present])
            }
          }
        } else sum(small %in% large)
      } else if (min(size_i, size_j) >= 1024L && is.numeric(gi) && is.numeric(gj)) {
        a <- if (is.null(bounds)) range(gi) else bounds[[i]]
        b <- if (is.null(bounds)) range(gj) else bounds[[j]]
        lower <- max(a[1L], b[1L])
        upper <- min(a[2L], b[2L])
        if (upper < lower) {
          0L
        } else if (upper == lower) {
          1L
        } else if (!is.object(gi) && !is.object(gj)) {
          dense_i <- dense_set(i, gi, a)
          dense_j <- dense_set(j, gj, b)
          if (dense_i && dense_j) {
            as.double(upper) - lower + 1
          } else if (is.integer(gi) && is.integer(gj) && (dense_i || dense_j)) {
            sparse <- if (dense_i) gj else gi
            n_sparse <- length(sparse)
            decreasing <- isTRUE(sparse[[1L]] > sparse[[n_sparse]]) &&
              isFALSE(is.unsorted(-sparse[seq.int(1L, n_sparse, length.out = 32L)]))
            ordered <- if (decreasing) -sparse else sparse
            if (isFALSE(is.unsorted(ordered))) {
              limits <- if (decreasing) c(-as.double(upper) - 1, -as.double(lower)) else
                c(as.double(lower) - 1, upper)
              at <- findInterval(limits, ordered)
              at[2L] - at[1L]
            } else sum(sparse >= lower & sparse <= upper)
          } else sum(gi %in% gj)
        } else sum(gi %in% gj)
      } else sum(gi %in% gj)
      n_union <- set_sizes[i] + set_sizes[j] - n_intersect
      jmat[i, j] <- if (n_union > 0) n_intersect / n_union else 0
      jmat[j, i] <- jmat[i, j]
    }
  }

  if (return_type == "data" && is.null(filename)) return(jmat)
  p <- .build_jaccard_plot(jmat, ct_labels, list(title = title, midpoint = midpoint,
    text_size = text_size, show_diag = show_diag, low_color = low_color, high_color = high_color,
    show_strip = show_strip, strip_colors = strip_colors, strip_size = strip_size))

  # ---- Save ----
  if (!is.null(filename)) {
    existed <- file.exists(filename)
    ggplot2::ggsave(filename, p, width = width, height = height, dpi = dpi, bg = "white")
    .cat_saved("PlotHeatmapJaccard: the plot has been saved to", filename,
               sprintf("%sx%s in", format(width), format(height)), existed,
               toupper(tools::file_ext(filename)))
  }
  switch(return_type, plot = p, data = jmat, both = list(plot = p, matrix = jmat))
}

# Construct plot mappings outside the analysis frame to release input data.
.build_jaccard_plot <- function(jmat, ct_names, style) {
  force(jmat)
  force(ct_names)
  force(style)
  n_ct <- length(ct_names)
  title <- style$title
  midpoint <- style$midpoint
  text_size <- style$text_size
  show_diag <- style$show_diag
  low_color <- style$low_color
  high_color <- style$high_color
  show_strip <- style$show_strip
  strip_colors <- style$strip_colors
  strip_size <- style$strip_size
  for (arg in c("show_diag", "show_strip")) {
    value <- get(arg)
    if (!is.logical(value) || !is.null(dim(value)) || length(value) != 1L || is.na(value))
      stop("'", arg, "' must be TRUE or FALSE.", call. = FALSE)
  }
  for (arg in c("midpoint", "text_size", if (show_strip) "strip_size")) {
    value <- get(arg)
    if (!is.numeric(value) || is.object(value) || !is.null(dim(value)) ||
        length(value) != 1L || !is.finite(value))
      stop("'", arg, "' must be a single finite number.", call. = FALSE)
  }
  if (is.factor(low_color)) low_color <- as.character(low_color)
  if (is.factor(high_color)) high_color <- as.character(high_color)
  if (show_strip && is.factor(strip_colors)) strip_colors <- as.character(strip_colors)
  for (arg in c("low_color", "high_color", if (show_strip && !is.null(strip_colors)) "strip_colors")) {
    value <- get(arg)
    if (!is.atomic(value) || !is.null(dim(value)) || !length(value) ||
        (arg != "strip_colors" && length(value) != 1L))
      stop("'", arg, "' must contain valid R colours.", call. = FALSE)
    tryCatch(grDevices::col2rgb(value, alpha = TRUE), error = function(e) {
      stop("'", arg, "' must contain valid R colours.", call. = FALSE)
    })
  }

  # ---- 4. Prepare long data.frame ----
  values <- as.vector(jmat)
  if (!show_diag) values[seq.int(1L, length(values), by = n_ct + 1L)] <- NA_real_
  codes <- seq_len(n_ct)
  df_long <- data.frame(
    Group1 = structure(rep.int(codes, n_ct), levels = ct_names, class = "factor"),
    Group2 = structure(rep(codes, each = n_ct), levels = ct_names, class = "factor"),
    Jaccard = values
  )

  # ---- 5. Default strip colours ----
  if (show_strip && is.null(strip_colors)) {
    default_cols <- c(
      "#E41A1C", "#377EB8", "#4DAF4A", "#984EA3", "#FF7F00",
      "#A65628", "#F781BF", "#999999", "#66C2A5", "#FC8D62",
      "#8DA0CB", "#E78AC3", "#A6D854", "#FFD92F", "#E5C494", "#B3B3B3"
    )
    strip_colors <- rep_len(default_cols, n_ct)
  }
  if (show_strip && length(strip_colors) != n_ct)
    strip_colors <- rep_len(strip_colors, n_ct)

  # ---- 6. Build heatmap ----
  p <- ggplot2::ggplot(df_long, ggplot2::aes(
    x = .data[["Group1"]], y = .data[["Group2"]], fill = .data[["Jaccard"]]
  )) +
    ggplot2::geom_tile(colour = "white", linewidth = 0.3) +
    ggplot2::scale_fill_gradient2(
      low      = low_color,
      high     = high_color,
      midpoint = midpoint,
      limits   = c(0, 1),
      na.value = "grey95",
      name     = "Jaccard"
    ) +
    ggplot2::ggtitle(title) +
    ggplot2::theme_minimal(base_size = 11) +
    ggplot2::theme(
      axis.text.x  = ggplot2::element_text(angle = 45, hjust = 1, size = 9),
      axis.text.y  = ggplot2::element_text(size = 9),
      axis.title   = ggplot2::element_blank(),
      panel.grid   = ggplot2::element_blank(),
      plot.title   = ggplot2::element_text(hjust = 0.5, face = "bold", size = 13)
    )

  # ---- 7. Optional cell labels ----
  if (text_size > 0) {
    format_scores <- function(values) {
      if (length(values) > 1024L) {
        lower <- min(Inf, values, na.rm = TRUE)
        if (lower == max(-Inf, values, na.rm = TRUE)) {
          labels <- rep.int(sprintf("%.2f", lower), length(values))
          if (anyNA(values)) labels[is.na(values)] <- ""
          return(labels)
        }
      }
      distinct <- values
      if (length(values) > 1024L && .pal_use_unique(values)) {
        n <- length(values)
        sizes <- if ("vec_run_sizes" %in% getNamespaceExports("vctrs")) {
          at <- seq.int(1L, n - 1L, length.out = 32L)
          if (sum(values[at] == values[at + 1L], na.rm = TRUE) >= 24L)
            getExportedValue("vctrs", "vec_run_sizes")(values)
        }
        if (length(sizes) && length(sizes) < n / 4L) {
          heads <- values[cumsum(sizes) - sizes + 1L]
          keys <- unique(heads)
          labels <- sprintf("%.2f", keys)
          if (anyNA(keys)) labels[is.na(keys)] <- ""
          return(rep.int(labels[match(heads, keys)], sizes))
        }
        keys <- unique(values)
        if (length(keys) < n / 2) distinct <- keys
      }
      labels <- sprintf("%.2f", distinct)
      if (anyNA(distinct)) labels[is.na(distinct)] <- ""
      if (length(distinct) == length(values)) return(labels)
      if (length(distinct) == 1L) rep.int(labels, length(values)) else labels[match(values, distinct)]
    }
    environment(format_scores) <- environment(sys.function())
    p <- p +
      ggplot2::geom_text(
        ggplot2::aes(label = .env$format_scores(.data[["Jaccard"]])),
        size  = text_size,
        color = "black"
      )
  }

  # ---- 8. Axis colour strips ----
  # Drawn outside the panel with coord_fixed(clip = "off").
  # X positions: integer 1..n_ct (left→right, matches Group1 factor levels).
  # Y positions: integer 1..n_ct (bottom→top, matches Group2 factor levels).
  # Bottom strip: below row 1  → ymin = 0.5 - strip_size, ymax = 0.5
  # Left   strip: left of col 1 → xmin = -0.5 - strip_size, xmax = -0.5
  if (show_strip) {
    idx <- seq_len(n_ct)

    # Bottom strip: ymax = 0.5 is the exact bottom edge of row-1 tiles
    bot_strip <- ggplot2::annotate("rect",
      xmin   = idx - 0.5,
      xmax   = idx + 0.5,
      ymin   = 0.5 - strip_size,
      ymax   = 0.5,
      fill   = strip_colors,
      colour = NA
    )

    # Left strip: xmax = 0.5 is the exact left edge of column-1 tiles
    # (previous xmax = -0.5 left a 1-unit gap → corrected to 0.5)
    left_strip <- ggplot2::annotate("rect",
      xmin   = 0.5 - strip_size,
      xmax   = 0.5,
      ymin   = idx - 0.5,
      ymax   = idx + 0.5,
      fill   = strip_colors,
      colour = NA
    )

    pad <- strip_size * 20 + 5   # points of extra margin
    p <- p +
      bot_strip + left_strip +
      ggplot2::coord_fixed(clip = "off") +
      ggplot2::theme(
        plot.margin = ggplot2::margin(t = 5, r = 5, b = pad, l = pad)
      )
  } else {
    p <- p + ggplot2::coord_fixed()
  }

  p
}
