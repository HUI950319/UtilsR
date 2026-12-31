# =============================================================================
# fct_num.R -- Numeric to factor conversion: fct_num()
# =============================================================================
#
# Architecture (2 layers):
#
#   L1  fct_num(x, breaks, labels, nbins, type)     -- public API
#         +-- L2  .make_break_labels()        labels from explicit breaks
#         +-- L2  .make_default_bin_labels()  labels for quantile/equal bins
#         +-- L2  .fct_num_cut()             reuse codes for plain inputs
# =============================================================================

#' Convert Numeric to Factor
#'
#' Cut a numeric vector into factor groups. Works on vectors (usable in
#' \code{mutate()}). Supports fixed cut points or automatic binning.
#'
#' @param x A numeric vector without dimensions; matrices and arrays are not supported.
#'   Vectors with \code{integer64} storage are not supported.
#'   SPSS user-missing vectors must first be normalized with \code{haven::zap_missing()}.
#'   Time-span classes \code{Duration}, \code{Period}, and \code{Interval} are not
#'   supported; choose a time unit and convert to numeric values before binning.
#' @param breaks Numeric vector of finite, distinct cut points. E.g. \code{50} for binary,
#'   \code{c(20, 50)} for 3 groups. Mutually exclusive with \code{nbins}.
#'   Vectors with \code{integer64} storage are not supported.
#'   SPSS user-missing vectors must first be normalized with \code{haven::zap_missing()}.
#'   Time-span classes must be converted to numeric cut points in the same unit as \code{x}.
#' @param labels Character vector of group labels. If \code{NULL}, labels
#'   are auto-generated (e.g. \code{"below_50"}, \code{"50-80"}, \code{"above_80"}).
#'   Additional digits distinguish cut points whose usual text representations coincide.
#'   Logical labels, including \code{FALSE}, are not supported; the result is always a factor.
#' @param nbins Single finite integer number of bins, at least 2 and less than
#'   \code{.Machine$integer.max}. Mutually exclusive with \code{breaks}.
#'   Integer64 bin counts require \pkg{bit64}, which is loaded when needed.
#'   Time-span classes are not supported; supply a dimensionless bin count.
#' @param type Binning method when using \code{nbins}: \code{"quantile"}
#'   (default) or \code{"equal"} width. Constant non-missing data cannot be
#'   automatically split into multiple groups and produce an error.
#'   Equal-width binning also errors when numeric precision cannot represent distinct cut points.
#'
#' @details Intervals are right-closed: each cut point belongs to the lower
#'   group. The lowest endpoint is included. Thus \code{"below_50"} includes 50.
#'
#'   Automatic labels for fixed cut points follow the current numeric formatting,
#'   including \code{getOption("scipen")}. Supply \code{labels} when factor level
#'   names must remain stable across sessions or display settings.
#'
#'   Quantile binning removes repeated cut points with a warning. The resulting
#'   number of intervals may be smaller than \code{nbins}; custom \code{labels}
#'   must match the number of remaining intervals.
#'
#'   Repeated custom labels merge intervals into one factor level, following
#'   \code{\link{cut}()}. Use distinct labels to keep every interval separate.
#'
#'   With fixed cut points, observations equal to \code{-Inf} or \code{Inf}
#'   belong to the first or last interval, respectively. Equal-width binning
#'   requires finite minimum and maximum values. Quantile binning passes
#'   infinite observations to \code{stats::quantile()} without filtering them;
#'   they may lead to fewer intervals or an error.
#'
#' @return A factor.
#'
#' @examples
#' x <- c(10, 25, 40, 55, 70, 85, 100)
#'
#' # Fixed cut points
#' fct_num(x, breaks = 50)
#' fct_num(x, breaks = c(30, 70))
#' fct_num(x, breaks = c(30, 70), labels = c("Low", "Mid", "High"))
#'
#' # Explicit labels stay stable across numeric formatting settings
#' fct_num(c(50000, 150000), breaks = 100000, labels = c("Lower", "Higher"))
#'
#' # Automatic binning
#' fct_num(x, nbins = 3)
#' fct_num(x, nbins = 2, labels = c("Low", "High"))
#' fct_num(x, nbins = 4, type = "equal")
#'
#' # Quantile ties reduce four requested bins to two, with a warning
#' fct_num(c(1, 1, 1, 2), nbins = 4)
#'
#' # Repeated labels merge intervals into the same factor level
#' fct_num(c(1, 5, 9), breaks = c(3, 7), labels = c("Lower", "Lower", "Higher"))
#'
#' # Fixed cut points retain infinite observations in the outer intervals
#' fct_num(c(-Inf, 50, Inf, NA), breaks = 50)
#'
#' # In mutate():
#' \dontrun{
#' df %>% mutate(age_grp = fct_num(age, breaks = c(40, 60)))
#' df %>% mutate(age_q4 = fct_num(age, nbins = 4))
#' }
#'
#' @export
#' @family factor tools
fct_num <- function(x, breaks = NULL, labels = NULL,
                    nbins = NULL, type = c("quantile", "equal")) {

  if (!is.numeric(x) || is.complex(x)) {
    cli::cli_abort("{.arg x} must be real numeric, got {.cls {class(x)}}.")
  }
  if (!is.null(dim(x))) {
    cli::cli_abort("{.arg x} must be a numeric vector without dimensions.")
  }
  if (inherits(x, "integer64")) {
    cli::cli_abort("{.arg x} with {.cls integer64} storage is not supported.")
  }
  if (inherits(x, "haven_labelled_spss")) {
    cli::cli_abort("{.arg x} with {.cls haven_labelled_spss} storage is not supported. Use {.code haven::zap_missing()} first.")
  }
  if (inherits(x, c("Duration", "Period", "Interval"))) {
    cli::cli_abort("{.arg x} with a time-span class is not supported. Choose a time unit and convert to numeric values first.")
  }
  plain_x <- !is.object(x)
  observed_endpoint <- plain_x && length(x) > 0L &&
    (!is.na(x[[1L]]) || !is.na(x[[length(x)]]))
  if (!observed_endpoint) {
    missing <- if (plain_x && length(x) >= 1024L) {
      is.na(x[[length(x) %/% 2L]]) && .count_missing_values(x) == length(x)
    } else all(is.na(x))
    if (missing) cli::cli_abort("{.arg x} is all NA.")
  }

  if (!is.null(breaks) && !is.null(nbins)) {
    cli::cli_abort("Use {.arg breaks} or {.arg nbins}, not both.")
  }
  if (is.null(breaks) && is.null(nbins)) {
    cli::cli_abort("Provide {.arg breaks} (cut points) or {.arg nbins} (number of bins).")
  }

  type <- if (missing(type)) type[[1L]] else match.arg(type)
  if (!is.null(dim(labels)))
    cli::cli_abort("{.arg labels} must be a vector without dimensions.")
  if (is.logical(labels)) {
    cli::cli_abort("{.arg labels} must not be logical. Use {.code NULL} for automatic labels or supply group names.")
  }

  # --- Mode 1: fixed cut points ---
  if (!is.null(breaks)) {
    if (inherits(breaks, "integer64")) {
      cli::cli_abort("{.arg breaks} with {.cls integer64} storage is not supported.")
    }
    if (inherits(breaks, "haven_labelled_spss")) {
      cli::cli_abort("{.arg breaks} with {.cls haven_labelled_spss} storage is not supported. Use {.code haven::zap_missing()} first.")
    }
    if (inherits(breaks, c("Duration", "Period", "Interval"))) {
      cli::cli_abort("{.arg breaks} with a time-span class is not supported. Convert to numeric values in the same unit as {.arg x} first.")
    }
    if (length(breaks) == 0) {
      cli::cli_abort("{.arg breaks} must have at least one value.")
    }
    if (!is.numeric(breaks) || is.complex(breaks) || !is.null(dim(breaks))) {
      cli::cli_abort("{.arg breaks} must be a numeric vector of cut points.")
    }
    finite_breaks <- if (is.object(breaks)) {
      finite <- all(is.finite(breaks))
      !anyNA(breaks) && finite
    } else if (length(breaks) == 1L) {
      is.finite(breaks[[1L]])
    } else if (is.integer(breaks)) {
      !anyNA(breaks)
    } else if (length(breaks) == 2L) {
      is.finite(breaks[[1L]]) && is.finite(breaks[[2L]])
    } else {
      is.finite(min(breaks)) && is.finite(max(breaks))
    }
    if (!finite_breaks) {
      cli::cli_abort("{.arg breaks} must contain only finite, non-missing values.")
    }
    if (is.object(breaks) || (length(breaks) > 1L &&
      (breaks[[1L]] >= breaks[[length(breaks)]] ||
       (length(breaks) > 2L && is.unsorted(breaks, strictly = TRUE))))) {
      n_breaks <- length(breaks)
    reversed <- if (!is.object(breaks) && n_breaks < 1024L && is.null(attributes(breaks)) &&
        breaks[[1L]] > breaks[[2L]] && breaks[[1L]] > breaks[[n_breaks]]) rev(breaks) else
        if (!is.object(breaks) && n_breaks >= 1024L && breaks[[1L]] > breaks[[n_breaks]] &&
                      isFALSE(is.unsorted(rev(breaks[seq.int(1L, n_breaks, length.out = 32L)]),
                                          strictly = TRUE))) rev(breaks)
      if (length(reversed) && (n_breaks == 2L || isFALSE(is.unsorted(reversed, strictly = TRUE)))) {
        breaks <- reversed
      } else {
        if ((!is.object(breaks) && breaks[[1L]] == breaks[[n_breaks]]) || anyDuplicated(breaks)) {
          cli::cli_abort("{.arg breaks} must contain distinct values.")
        }
        breaks <- sort(breaks)
      }
    }
    full_breaks <- c(-Inf, breaks, Inf)

    if (is.null(labels)) {
      labels <- .make_break_labels(breaks)
    }

    if (length(labels) != length(full_breaks) - 1) {
      cli::cli_abort("{.arg labels} must have length {length(full_breaks) - 1} (number of groups), got {length(labels)}.")
    }

    return(.fct_num_cut(x, full_breaks, labels))
  }

  # --- Mode 2: automatic binning ---
  .register_integer64(nbins)
  if (inherits(nbins, c("Duration", "Period", "Interval"))) {
    cli::cli_abort("{.arg nbins} with a time-span class is not supported. Supply a dimensionless bin count.")
  }
  if (!is.numeric(nbins) || is.complex(nbins) || length(nbins) != 1L ||
      !is.null(dim(nbins)) || is.na(nbins) || !is.finite(nbins) ||
      nbins < 2 || nbins >= .Machine$integer.max || nbins != floor(nbins)) {
    cli::cli_abort("{.arg nbins} must be a single finite integer >= 2 and < {(.Machine$integer.max)}.")
  }
  nbins <- as.integer(nbins)
  has_na <- !plain_x || (type == "quantile" &&
    (is.na(x[[1L]]) || is.na(x[[length(x)]]) || anyNA(x)))
  plain_range <- NULL
  integer_quantiles <- plain_x && is.integer(x) && type == "quantile"
  integer_range <- NULL
  if (integer_quantiles) {
    integer_limits <- function() {
      c(min(x, na.rm = has_na), max(x, na.rm = has_na))
    }
    if (!isTRUE(x[[1L]] != x[[length(x)]]) &&
        !(length(x) > 1L && isTRUE(x[[1L]] != x[[2L]])) &&
        !(length(x) > 2L && isTRUE(x[[length(x)]] != x[[length(x) - 1L]])) &&
        !(length(x) >= 1024L && isTRUE(x[[1L]] != x[[length(x) %/% 2L]]))) {
      integer_range <- integer_limits()
      if (integer_range[1L] == integer_range[2L]) {
        cli::cli_abort("Cannot split constant {.arg x} into multiple groups.")
      }
    }
  }
  if (!integer_quantiles &&
      (plain_x || identical(class(x), "AsIs") || inherits(x, "haven_labelled"))) {
    numeric_x <- if (plain_x) x else as.double(x)
    remove_na <- type == "equal" || has_na
    bounds <- c(min(numeric_x, na.rm = remove_na), max(numeric_x, na.rm = remove_na))
    if (!is.double(bounds) || is.object(bounds)) bounds <- as.double(bounds)
    if (is.finite(bounds[1L]) && bounds[1L] == bounds[2L]) {
      cli::cli_abort("Cannot split constant {.arg x} into multiple groups.")
    }
    magnitude <- max(-bounds[[1L]], bounds[[2L]])
    span <- bounds[2L] - bounds[1L]
    if (is.finite(magnitude) && magnitude > 0 && magnitude < .Machine$double.xmin) {
      # Keep unrepresentable fractional cut points in the scaled coordinates.
      x <- numeric_x / magnitude
    } else if (is.finite(span) && span > 0 && span < .Machine$double.xmin) {
      x <- (numeric_x - bounds[1L]) / span
    } else if (plain_x) {
      plain_range <- bounds
    }
  }

  if (type == "quantile") {
    probs <- seq.int(0, 1, length.out = nbins + 1L)
    n <- length(x)
    source <- x
    if (plain_x && has_na && n >= 1024L && (is.na(x[[1L]]) || is.na(x[[n]]))) {
      source <- x[!is.na(x)]
    }
    observed_n <- length(source)
    descending <- FALSE
    ordered_x <- plain_x && (!has_na || observed_n < n) && observed_n >= 128L &&
      (if (source[[1L]] > source[[observed_n]]) {
         isFALSE(is.unsorted(-source[seq.int(1L, observed_n, length.out = 32L)])) &&
           (descending <- !is.unsorted(-source))
       } else !is.unsorted(source))
    cumulative <- NULL
    if (integer_quantiles && !ordered_x && n >= 1024L &&
        !isTRUE(abs(as.double(x[[1L]]) - x[[n]]) >= min(4096L, n / 8L)) &&
        !isTRUE(abs(as.double(x[[1L]]) - x[[n %/% 2L]]) >= min(4096L, n / 8L))) {
      if (is.null(integer_range)) integer_range <- integer_limits()
      start <- integer_range[[1L]]
      span <- as.double(integer_range[[2L]]) - start
      if (span < 4096L && span < n / 8L) {
        bins <- if (start == 1L) source else if (start > -.Machine$integer.max) {
          source - (start - 1L)
        } else source - start + 1L
        cumulative <- cumsum(tabulate(bins, nbins = span + 1L))
        observed_n <- cumulative[[length(cumulative)]]
      }
    }
    if (plain_x && !integer_quantiles && !ordered_x && n >= 1024L && !is.null(plain_range)) {
      start <- plain_range[[1L]]
      span <- plain_range[[2L]] - start
      if (is.finite(start) && is.finite(span) && start >= -.Machine$integer.max &&
          plain_range[[2L]] <= .Machine$integer.max && start == trunc(start) &&
          plain_range[[2L]] == trunc(plain_range[[2L]]) &&
          span < 4096L && span < n / 8L &&
          !isTRUE(source[[1L]] != trunc(source[[1L]])) &&
          !isTRUE(source[[observed_n]] != trunc(source[[observed_n]])) &&
          !isTRUE(source[[1L + observed_n %/% 2L]] != trunc(source[[1L + observed_n %/% 2L]]))) {
        probe <- source[seq.int(1L, observed_n, length.out = 32L)]
        if (all(probe == trunc(probe), na.rm = TRUE)) {
          integer_x <- as.integer(source)
          if (all(source == integer_x, na.rm = TRUE)) {
            bins <- if (start == 1) integer_x else if (start > -.Machine$integer.max) {
              integer_x - (as.integer(start) - 1L)
            } else integer_x - as.integer(start) + 1L
            cumulative <- cumsum(tabulate(bins, nbins = span + 1L))
            observed_n <- cumulative[[length(cumulative)]]
          }
        }
      }
    }
    keys <- NULL
    if (plain_x && !ordered_x && is.null(cumulative) && n >= 4096L &&
        nbins >= 8L && .pal_use_unique(source)) {
      keys <- sort.int(unique(source), na.last = if (has_na && length(source) == n) NA else TRUE)
      bins <- match(source, keys)
      cumulative <- cumsum(tabulate(bins, nbins = length(keys)))
      observed_n <- cumulative[[length(cumulative)]]
    }
    bin_breaks <- if (ordered_x || !is.null(cumulative)) {
      # Read type-7 order statistics from the sorted input or cumulative counts.
      value_at <- if (!is.null(keys)) {
        function(i) keys[findInterval(i - 1, cumulative) + 1L]
      } else if (!is.null(cumulative)) {
        function(i) start + findInterval(i - 1, cumulative)
      } else if (descending) {
        function(i) source[observed_n + 1 - i]
      } else function(i) source[i]
      .ordered_type_seven(observed_n, probs, value_at)
    } else if (plain_x) {
      stats::quantile(source, probs = probs, na.rm = has_na && length(source) == n, names = FALSE)
    } else {
      stats::quantile(x, probs = probs, na.rm = TRUE)
    }
    increasing <- !is.object(bin_breaks) && isFALSE(is.unsorted(bin_breaks, strictly = TRUE))
    if (!increasing && anyNA(bin_breaks)) {
      cli::cli_abort("Quantile cut points are undefined for {.arg x}; use explicit {.arg breaks} for infinite observations.")
    }
    # Deduplicate (ties in quantiles)
    if (!increasing && (!is.object(bin_breaks) || is.unsorted(bin_breaks, strictly = TRUE))) {
      bin_breaks <- unique(bin_breaks)
    }
    n_groups <- length(bin_breaks) - 1L
    if (n_groups < 1L) {
      cli::cli_abort("Cannot split constant {.arg x} into multiple groups.")
    }
    if (n_groups < nbins) {
      cli::cli_warn("Ties in quantiles reduced {nbins} bins to {n_groups}.")
    }
  } else {
    rng <- if (is.null(plain_range)) range(x, na.rm = TRUE) else plain_range
    if ((is.null(plain_range) || !is.finite(rng[[1L]])) && rng[1] == rng[2]) {
      cli::cli_abort("Cannot split constant {.arg x} into multiple groups.")
    }
    if (any(!is.finite(rng))) {
      cli::cli_abort("{.arg x} must have finite endpoints for equal-width bins. Use explicit {.arg breaks} for infinite observations.")
    }
    bin_breaks <- if (is.null(plain_range)) seq(rng[1], rng[2], length.out = nbins + 1L) else
      seq.int(rng[[1L]], rng[[2L]], length.out = nbins + 1L)
    if (is.unsorted(bin_breaks, strictly = TRUE) && anyDuplicated(bin_breaks)) {
      cli::cli_abort("Cannot create {nbins} equal-width bins at the numeric precision of {.arg x}. Reduce {.arg nbins} or use explicit {.arg breaks}.")
    }
    n_groups <- nbins
  }

  if (is.null(labels)) {
    labels <- .make_default_bin_labels(n_groups)
  }

  if (length(labels) != n_groups) {
    cli::cli_abort("{.arg labels} must have length {n_groups}, got {length(labels)}.")
  }

  # A compact histogram already maps each input row to a distinct value.
  if (type == "quantile" && !is.null(cumulative) &&
      (length(source) == n || (integer_quantiles && is.null(keys) && start == 1L)) &&
      n_groups >= 4L && !is.object(labels) &&
      typeof(labels) %in% c("integer", "double", "character")) {
    values <- if (is.null(keys)) start + (seq_along(cumulative) - 1L) else keys
    dictionary <- .fct_num_cut(values, bin_breaks, labels, covered = TRUE)
    # With one-based integer bins, the original rows already carry their missing positions.
    if (length(source) < n) bins <- x
    return(structure(as.integer(dictionary)[bins], levels = levels(dictionary), class = "factor"))
  }
  .fct_num_cut(x, bin_breaks, labels, covered = TRUE)
}


# Interpolate type-seven quantiles using a reader for ordered observations.
.ordered_type_seven <- function(n, probs, value_at) {
  index <- 1 + (n - 1) * probs
  lower <- floor(index)
  values <- value_at(lower)
  if (identical(index, lower)) return(if (is.null(names(values))) values else unname(values))
  fractional <- which(index > lower)
  if (length(fractional)) {
    complete <- length(fractional) == length(lower) && is.null(attributes(values)) && is.null(attributes(lower))
    next_values <- value_at(if (complete) lower + 1 else lower[fractional] + 1)
    current <- if (complete) values else values[fractional]
    unequal <- next_values != current
    if (isTRUE(all(unequal))) {
      interpolate <- fractional
    } else {
      if (!any(unequal, na.rm = TRUE)) {
        return(if (is.double(values) && is.null(attributes(values))) values else as.double(values))
      }
      different <- which(unequal)
      interpolate <- fractional[different]
      current <- current[different]
      next_values <- next_values[different]
    }
    h <- if (complete && length(interpolate) == length(index)) index - lower else index[interpolate] - lower[interpolate]
    values[interpolate] <- (1 - h) * current + h * next_values
  }
  if (is.null(names(values))) values else unname(values)
}

# ---- Internal: avoid rematching already computed integer bin codes ----
.fct_num_cut <- function(x, breaks, labels, covered = FALSE) {
  if ((!is.object(x) || identical(class(x), "AsIs")) && !is.complex(x) && !is.object(breaks) &&
      typeof(labels) %in% c("character", "integer", "double") && !is.object(labels) &&
      is.null(dim(labels)) && length(labels) == length(breaks) - 1L &&
      length(breaks) > 1L &&
      (if (length(breaks) <= 3L && is.numeric(breaks)) {
        isTRUE(breaks[[1L]] < breaks[[2L]] &&
                 (length(breaks) == 2L || breaks[[2L]] < breaks[[3L]]))
      } else isFALSE(is.unsorted(breaks, strictly = TRUE)))) {
    if (identical(class(x), "AsIs") && is.null(dim(x))) x <- unclass(x)
    codes <- if (!is.object(x) && length(breaks) == 2L &&
                 (covered || (breaks[[1L]] == -Inf && breaks[[2L]] == Inf))) {
      result <- rep.int(1L, length(x))
      if ((length(x) && (is.na(x[[1L]]) || is.na(x[[length(x)]]))) || anyNA(x)) {
        result[is.na(x)] <- NA_integer_
      }
      result
    } else if (!is.object(x) && length(breaks) == 3L &&
                 (covered || (breaks[[1L]] == -Inf && breaks[[3L]] == Inf))) {
      # When the endpoints cover the data, only the internal break matters.
      cutpoint <- breaks[[2L]]
      same_side <- length(x) >= 1024L &&
        isTRUE((x[[1L]] > cutpoint) == (x[[length(x)]] > cutpoint)) &&
        isTRUE((x[[1L]] > cutpoint) == (x[[length(x) %/% 2L]] > cutpoint))
      code <- if (same_side) {
        if (x[[1L]] > cutpoint) {
          if (isTRUE(min(x) > cutpoint)) 2L
        } else if (isTRUE(max(x) <= cutpoint)) 1L
      }
      if (is.null(code)) {
        ids <- 1L + (x > cutpoint)
        if (is.null(attributes(ids))) ids else unname(ids)
      } else rep.int(code, length(x))
    } else {
      n <- length(x)
      last <- length(breaks)
      code <- if (!is.object(x) && n >= 1024L &&
                  breaks[[1L]] == -Inf && breaks[[last]] == Inf) {
        if (isTRUE(x[[1L]] <= breaks[[2L]] && x[[n]] <= breaks[[2L]] &&
                   x[[n %/% 2L]] <= breaks[[2L]]) &&
            isTRUE(max(x) <= breaks[[2L]])) 1L else
          if (isTRUE(x[[1L]] > breaks[[last - 1L]] && x[[n]] > breaks[[last - 1L]] &&
                     x[[n %/% 2L]] > breaks[[last - 1L]]) &&
              isTRUE(min(x) > breaks[[last - 1L]])) last - 1L
      }
      if (is.null(code) && !is.object(x) && is.numeric(x) && n >= 1024L && last == 2L &&
          isTRUE(x[[1L]] >= breaks[[1L]] && x[[1L]] <= breaks[[2L]] &&
                 x[[n]] >= breaks[[1L]] && x[[n]] <= breaks[[2L]] &&
                 min(x) >= breaks[[1L]] && max(x) <= breaks[[2L]])) code <- 1L
      if (is.null(code) && !is.object(x) && n >= 1024L &&
          isTRUE(x[[1L]] == x[[n]] && x[[1L]] == x[[n %/% 2L]] &&
                   min(x) == x[[1L]] && max(x) == x[[1L]])) {
        code <- .bincode(x[[1L]], breaks, right = TRUE, include.lowest = TRUE)
      }
      outside <- is.null(code) && !is.object(x) && n >= 1024L && !covered &&
        (breaks[[1L]] != -Inf || breaks[[last]] != Inf) &&
        ((isTRUE(x[[1L]] < breaks[[1L]] && x[[n]] < breaks[[1L]] &&
                     x[[n %/% 2L]] < breaks[[1L]]) &&
          isTRUE(max(x) < breaks[[1L]])) ||
         (isTRUE(x[[1L]] > breaks[[last]] && x[[n]] > breaks[[last]] &&
                     x[[n %/% 2L]] > breaks[[last]]) &&
          isTRUE(min(x) > breaks[[last]])))
      if (outside) code <- NA_integer_
      if (is.null(code) && !is.object(x) && n >= 1024L && last >= 4L &&
          !is.na(x[[1L]]) && !is.na(x[[n]]) &&
          (x[[1L]] <= breaks[[2L]]) == (x[[n]] <= breaks[[2L]]) &&
          (x[[1L]] > breaks[[last - 1L]]) == (x[[n]] > breaks[[last - 1L]])) {
        end_codes <- .bincode(x[c(1L, n)], breaks, right = TRUE, include.lowest = TRUE)
        if (isTRUE(end_codes[[1L]] == end_codes[[2L]]) &&
            !(breaks[[1L]] == -Inf && breaks[[last]] == Inf &&
              (end_codes[[1L]] == 1L || end_codes[[1L]] == last - 1L))) {
          bin <- end_codes[[1L]]
          inside <- if (bin == 1L) breaks[[1L]] == -Inf || min(x) >= breaks[[1L]] else
            min(x) > breaks[[bin]]
          if (isTRUE(inside) && isTRUE(max(x) <= breaks[[bin + 1L]])) code <- bin
        }
      }
      in_order <- !is.object(x) && is.null(code) && n >= 8192L && last >= 4L && last <= n / 64
      descending <- in_order && isTRUE(x[[1L]] > x[[n]] &&
        x[[n]] >= breaks[[1L]] && x[[1L]] <= breaks[[last]])
      reversed <- if (descending && isFALSE(is.unsorted(-x[seq.int(1L, n, length.out = 32L)]))) -x
      if (!is.null(code)) {
        rep.int(code, n)
      } else if (in_order && !descending && isTRUE(x[[1L]] < x[[n]] &&
                 x[[1L]] >= breaks[[1L]] && x[[n]] <= breaks[[last]]) &&
                 isFALSE(is.unsorted(x))) {
        ends <- findInterval(breaks[seq.int(2L, last - 1L)], x)
        rep.int(seq_len(last - 1L), diff(c(0L, ends, n)))
      } else if (length(reversed) && isFALSE(is.unsorted(reversed))) {
        ends <- findInterval(-breaks[seq.int(last - 1L, 2L)], reversed, left.open = TRUE)
        rep.int(seq.int(last - 1L, 1L), diff(c(0L, ends, n)))
      } else {
        sizes <- if (!is.object(x) && n >= 1024L && last >= 17L) {
          at <- seq.int(1L, n - 1L, length.out = 32L)
          if (sum(x[at] == x[at + 1L], na.rm = TRUE) >= 24L &&
              "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
            getExportedValue("vctrs", "vec_run_sizes")(x)
          }
        }
        if (length(sizes) && length(sizes) < n / 4L) {
          keys <- x[cumsum(sizes)]
          rep.int(.bincode(keys, breaks, right = TRUE, include.lowest = TRUE), sizes)
        } else .bincode(x, breaks, right = TRUE, include.lowest = TRUE)
      }
    }
    n_labels <- length(labels)
    unique_integers <- is.integer(labels) && n_labels > 1L &&
      ((isTRUE(as.double(labels[[n_labels]]) - labels[[1L]] >= n_labels - 1L) &&
        isFALSE(is.unsorted(labels, strictly = TRUE))) ||
       (n_labels > 128L &&
        isTRUE(as.double(labels[[1L]]) - labels[[n_labels]] >= n_labels - 1L) &&
        isFALSE(is.unsorted(-labels[seq.int(1L, n_labels, length.out = 32L)], strictly = TRUE)) &&
        isFALSE(is.unsorted(-labels, strictly = TRUE))))
    if (!is.character(labels) || !is.null(attributes(labels))) labels <- as.character(labels)
    if (n_labels == 1L || unique_integers || (!anyNA(labels) &&
      ((n_labels == 2L && labels[[1L]] != labels[[2L]]) ||
         (n_labels > 128L && labels[[1L]] != labels[[n_labels]] &&
             isFALSE(is.unsorted(labels, strictly = TRUE))) ||
         (labels[[1L]] != labels[[n_labels]] && !anyDuplicated(labels))))) {
      return(structure(codes, levels = labels, class = "factor"))
    }
    if (n_labels == 2L && identical(labels[[1L]], labels[[2L]])) {
      return(structure(c(1L, 1L)[codes], levels = labels[1L], class = "factor"))
    }
    merged <- unique(labels)
    if (length(merged) < n_labels) codes <- match(labels, merged)[codes]
    return(structure(codes, levels = merged, class = "factor"))
  }
  cut(x, breaks = breaks, labels = labels, include.lowest = TRUE)
}


# ---- Internal: auto-generate labels for fixed breaks ----
.make_break_labels <- function(breaks) {
  n <- length(breaks)
  break_text <- as.character(breaks)
  distinct_integers <- n > 1L && is.integer(breaks) && !is.object(breaks) &&
    isFALSE(is.unsorted(breaks, strictly = TRUE))
  if (n > 1L && !distinct_integers &&
      (if (n == 2L) identical(break_text[[1L]], break_text[[2L]]) else anyDuplicated(break_text))) {
    break_text <- sprintf("%.17g", breaks)
  }
  middle <- if (n == 2L) paste0(break_text[[1L]], "-", break_text[[2L]]) else
    if (n > 2L) paste0(break_text[seq_len(n - 1L)], "-", break_text[seq.int(2L, n)])
  c(paste0("below_", break_text[1L]), middle, paste0("above_", break_text[n]))
}

# ---- Internal: auto-generate labels for nbins ----
.make_default_bin_labels <- function(n) {
  switch(as.character(n),
    "2" = c("low", "high"),
    "3" = c("low", "middle", "high"),
    "4" = c("low", "medium", "high", "very_high"),
    paste0("g", seq_len(n))
  )
}
