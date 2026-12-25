# =============================================================================
# impute_na_knn.R -- Impute missing values with weighted k-nearest neighbours
# =============================================================================

#' Impute Missing Values with Weighted K-Nearest Neighbours
#'
#' Impute missing values in mixed-type data with
#' \code{\link[VIM]{kNN}}. Labelled variables are temporarily converted to
#' factors for distance calculation, then restored with their original storage
#' type, variable label, value labels, and other attributes.
#' SPSS user-missing codes are treated as missing rather than donor categories.
#' Labelled missingness is interpreted even when \pkg{haven} has not been loaded.
#' Labelled donor values are restored through their original category values,
#' without parsing rounded printed numbers.
#' Stored integer64 columns require \pkg{bit64}. When imputation is needed,
#' their observed values must be within +/-\code{2^53} for exact numeric
#' conversion. Imputed values are converted back to integer64 storage, with
#' fractional parts truncated.
#' Ordinary integer columns also retain truncation toward zero when converting
#' their weighted means back to integer storage.
#' VIM's distance weights and aggregation rules are retained. Degenerate
#' weights use equal weights for the selected neighbours. Wholly missing rows
#' are retained without imputation, and remaining missing values are reported.
#' Infinite numeric input is rejected when imputation is needed.
#' Dates, date-times, time differences and durations use numeric distances
#' and retain their original classes, time zones and units. Calendar periods
#' and intervals, complex vectors and raw vectors require explicit conversion
#' before imputation.
#'
#' @param data A data frame or tibble. Other data-frame subclasses are processed
#'   as plain data frames. Columns must have unique, non-missing, non-empty
#'   names and one-dimensional atomic storage (date-time vectors may also
#'   use POSIXlt storage). At least one predictor column is needed for imputation.
#' @param k A positive integer giving the number of nearest neighbours. Defaults
#'   to \code{5}. It must not exceed the number of observed donors in any
#'   variable being imputed.
#' @param verbose Logical. If \code{TRUE}, report the variables being imputed.
#'
#' @details Numeric variables use distance-weighted means. If a weighted sum
#'   overflows, finite donor values are rescaled before averaging to keep the
#'   imputed mean finite. Labelled variables
#'   retain categorical treatment, and VIM's categorical and ordered
#'   aggregators are retained for ordinary finite weights. Previously imputed
#'   values participate in subsequent distance calculations, so column order
#'   can affect results. Categorical tie breaking uses R's random number
#'   generator; call \code{set.seed()} before imputation when needed.
#'
#' @return A data frame with missing values imputed where possible. A tibble is
#'   returned when \code{data} is a tibble. Observation order and data-frame row
#'   names are retained.
#'
#' @examples
#' dat <- data.frame(
#'   age = c(30, 40, NA, 60),
#'   group = factor(c("A", "B", "B", "A")),
#'   marker = c(1, 5, 5, 1)
#' )
#'
#' if (requireNamespace("VIM", quietly = TRUE)) {
#'   impute_na_knn(dat, k = 1, verbose = FALSE)
#' }
#'
#' if (requireNamespace("VIM", quietly = TRUE) &&
#'     requireNamespace("ToyData", quietly = TRUE)) {
#'   oc_imputed <- impute_na_knn(ToyData::oc, k = 5, verbose = FALSE)
#'   utils::head(oc_imputed[, c("age", "BMI", "CA125")])
#' }
#'
#' @family inspect
#' @seealso \code{\link{check_na}()}
#' @export
impute_na_knn <- function(data, k = 5, verbose = TRUE) {
  if (!is.data.frame(data)) {
    cli::cli_abort(
      "{.arg data} must be a data frame, not {.cls {class(data)}}."
    )
  }
  if (anyNA(names(data)) || !all(nzchar(names(data))) || anyDuplicated(names(data))) {
    cli::cli_abort("{.arg data} must have unique, non-missing, non-empty column names.")
  }
  if (!is.numeric(k) || is.object(k) || length(k) != 1L || !is.null(dim(k)) || is.na(k) || !is.finite(k) ||
      k < 1 || k %% 1 != 0 || k > .Machine$integer.max) {
    cli::cli_abort("{.arg k} must be a single positive integer.")
  }
  if (!is.logical(verbose) || length(verbose) != 1L || !is.null(dim(verbose)) || is.na(verbose)) {
    cli::cli_abort(
      "{.arg verbose} must be either {.code TRUE} or {.code FALSE}."
    )
  }

  input_is_tibble <- inherits(data, "tbl_df")
  input_is_data_table <- inherits(data, "data.table")
  native_tibble <- identical(class(data), c("tbl_df", "tbl", "data.frame"))
  data_for_impute <- if (input_is_data_table || native_tibble || identical(class(data), "data.frame")) data else as.data.frame(data)
  supported <- vapply(data_for_impute, function(x) {
    is.null(dim(x)) && ((!is.list(x) && !is.expression(x)) || inherits(x, "POSIXlt"))
  }, logical(1))
  if (!all(supported)) {
    cli::cli_abort("Columns must be one-dimensional atomic vectors; unsupported columns: {.val {names(data_for_impute)[!supported]}}.")
  }
  classed <- vapply(data_for_impute, is.object, logical(1))
  classed_indices <- which(classed)
  classed_data <- if (length(classed_indices) == length(data_for_impute)) {
    data_for_impute
  } else if (length(classed_indices)) {
    # Single-index data.table subsetting selects rows, not columns.
    if (identical(class(data_for_impute), c("data.table", "data.frame")) &&
        ncol(data_for_impute) >= 1024L && length(classed_indices) <= ncol(data_for_impute) / 4L) {
      stats::setNames(lapply(classed_indices, function(i) data_for_impute[[i]]),
                      names(data_for_impute)[classed_indices])
    } else if (input_is_data_table) as.list(data_for_impute)[classed_indices] else
      data_for_impute[classed_indices]
  }
  has_class <- function(what) {
    if (!length(classed_indices)) return(classed)
    flags <- vapply(classed_data, inherits, logical(1), what = what)
    if (length(flags) == length(classed)) return(flags)
    result <- classed
    result[classed_indices] <- flags
    result
  }
  integer64_cols <- has_class("integer64")
  has_integer64 <- length(classed_indices) && any(integer64_cols)
  if (has_integer64 && !requireNamespace("bit64", quietly = TRUE)) {
    cli::cli_abort("Inspecting integer64 columns requires package {.pkg bit64}.")
  }
  time_methods <- has_class(c("Duration", "Period", "Interval"))
  if (length(classed_indices) && any(time_methods) && !requireNamespace("lubridate", quietly = TRUE)) {
    cli::cli_abort("Inspecting time-span columns requires package {.pkg lubridate}.")
  }
  labelled_cols <- has_class("haven_labelled")
  has_labelled <- length(classed_indices) && any(labelled_cols)
  if (has_labelled && !requireNamespace("haven", quietly = TRUE)) {
    cli::cli_abort("Inspecting labelled columns requires package {.pkg haven}.")
  }
  previous <- NULL
  previous_missing <- FALSE
  missing_cols <- vapply(data_for_impute, function(x) {
    long <- length(x) >= 1024L
    if (long && rlang::is_reference(x, previous)) return(previous_missing)
    object <- is.object(x)
    time_na <- if (object) .native_time_na(x)
    missing <- if (long && !object && is.atomic(x) && is.na(x[[length(x)]])) TRUE else
      time_na %||% anyNA(x)
    if (long && (!is.null(time_na) || (!object && is.atomic(x)) ||
                 identical(class(x), "factor") || identical(class(x), c("ordered", "factor")))) {
      previous <<- x
      previous_missing <<- missing
    }
    missing
  }, logical(1))
  if (!any(missing_cols)) {
    if (verbose) {
      cli::cli_inform(
        "No missing values found; returning {.arg data} unchanged."
      )
    }
    return(data)
  }
  all_incomplete <- all(missing_cols)
  vars_with_missing <- if (all_incomplete) names(data_for_impute) else names(data_for_impute)[missing_cols]
  if (input_is_data_table || native_tibble) data_for_impute <- as.data.frame(data_for_impute)
  if (ncol(data_for_impute) < 2L) {
    cli::cli_abort("KNN imputation needs at least one predictor column in addition to the variable being imputed.")
  }
  unsupported <- vapply(data_for_impute, function(x) {
    inherits(x, c("Period", "Interval")) ||
      (!typeof(x) %in% c("logical", "integer", "double", "character") && !inherits(x, "POSIXlt"))
  }, logical(1))
  if (any(unsupported)) {
    cli::cli_abort("Columns {.val {names(data_for_impute)[unsupported]}} use unsupported storage or calendar spans; convert them explicitly before KNN imputation.")
  }

  restore_rows <- list()
  previous_time <- previous_rows <- NULL
  previous_donor <- NULL
  previous_count <- 0L
  donor_counts <- vapply(vars_with_missing, function(var) {
    x <- data_for_impute[[var]]
    n <- length(x)
    object <- is.object(x)
    native_factor <- object && (identical(class(x), "factor") || identical(class(x), c("ordered", "factor")))
    if (!object || (native_factor && !anyNA(levels(x)))) {
      if (n >= 1024L && rlang::is_reference(x, previous_donor)) return(previous_count)
      count <- n - .count_missing_values(x)
      if (n >= 1024L) {
        previous_donor <<- x
        previous_count <<- count
      }
      return(count)
    }
    if (n >= 1024L && rlang::is_reference(x, previous_time)) {
      restore_rows[[var]] <<- previous_rows
      return(n - length(previous_rows))
    }
    missing <- .native_time_na(x, mask = TRUE)
    native_time <- !is.null(missing)
    if (!native_time) missing <- is.na(x)
    if (native_time || labelled_cols[[var]] || integer64_cols[[var]] ||
        native_factor ||
        inherits(x, c("Date", "POSIXt", "difftime", "Duration"))) {
      rows <- which(missing)
      restore_rows[[var]] <<- rows
      if (native_time && n >= 1024L) {
        previous_time <<- x
        previous_rows <<- rows
      }
      return(n - length(rows))
    }
    n - sum(missing)
  }, integer(1))
  insufficient <- donor_counts < k
  if (any(insufficient)) {
    short <- if (all(insufficient)) donor_counts else donor_counts[insufficient]
    details <- paste(sprintf("%s (%d)", names(short), short), collapse = ", ")
    cli::cli_abort(c(
      "Not enough observed donors for {.code k = {as.integer(k)}}.",
      "x" = "Insufficient donors: {details}.",
      "i" = "Reduce {.arg k} or provide more observed values."
    ))
  }

  if (!requireNamespace("VIM", quietly = TRUE)) {
    cli::cli_abort(c(
      "Package {.pkg VIM} is required for KNN imputation.",
      "i" = "Install it with {.code install.packages('VIM')}."
    ))
  }

  labelled_original <- if (has_labelled) data_for_impute[labelled_cols]
  integer64_original <- if (has_integer64) data_for_impute[integer64_cols]
  if (length(integer64_original)) {
    limit <- bit64::as.integer64("9007199254740992")
    lower_limit <- -limit
  }
  previous_integer64 <- previous_double <- NULL
  for (var_name in names(integer64_original)) {
    x <- integer64_original[[var_name]]
    reusable <- length(x) >= 1024L && identical(class(x), "integer64")
    if (reusable && rlang::is_reference(x, previous_integer64)) {
      data_for_impute[[var_name]] <- previous_double
      next
    }
    bounds <- range(x, na.rm = TRUE)
    if (bounds[1L] < lower_limit || bounds[2L] > limit) {
      cli::cli_abort("Column {.val {var_name}} contains integer64 values beyond exact double precision; convert it explicitly before KNN imputation.")
    }
    converted <- suppressWarnings(as.double(x))
    data_for_impute[[var_name]] <- converted
    if (reusable) {
      previous_integer64 <- x
      previous_double <- converted
    }
  }
  time_classes <- c("Date", "POSIXt", "difftime", "Duration")
  time_cols <- if (!length(integer64_original)) has_class(time_classes) else {
    flags <- classed
    flags[classed_indices] <- vapply(data_for_impute[classed_indices], inherits, logical(1),
                                     what = time_classes)
    flags
  }
  time_original <- if (length(classed_indices)) {
    if (all(time_cols)) data_for_impute else if (any(time_cols)) data_for_impute[time_cols]
  }
  native_complete_time <- FALSE
  for (var_name in names(time_original)) {
    x <- time_original[[var_name]]
    native_complete_time <- native_complete_time ||
      (!missing_cols[[var_name]] && (is.integer(x) || is.double(x)) &&
       (identical(class(x), "Date") || identical(class(x), "difftime") ||
        identical(class(x), c("POSIXct", "POSIXt"))))
    data_for_impute[[var_name]] <- if (inherits(x, "POSIXlt")) as.double(as.POSIXct(x)) else as.double(x)
  }

  if (length(labelled_original)) {
    data_for_impute[labelled_cols] <- lapply(
      labelled_original,
      labelled::to_factor,
      levels = "values",
      sort_levels = "none",
      user_na_to_na = TRUE
    )
  }
  labelled_lookup <- list()
  for (var_name in names(labelled_original)) {
    original <- labelled_original[[var_name]]
    raw <- vctrs::vec_data(original)
    restore <- missing_cols[[var_name]]
    if (!restore && !is.double(raw)) next
    categories <- data_for_impute[[var_name]]
    codes <- as.integer(categories)
    if (is.double(raw)) {
      missing <- restore_rows[[var_name]]
      complete <- !length(missing)
      if (!restore && length(raw) >= 1024L && nlevels(categories) >= length(raw) &&
          !anyNA(codes) && !anyDuplicated(codes)) next
      ordered <- complete && length(raw) >= 1024L &&
        isFALSE(is.unsorted(raw, strictly = TRUE))
      values <- if (ordered) raw else unique(if (complete) raw else raw[-missing])
      level_ids <- if (ordered) codes else codes[match(values, raw)]
      if (anyDuplicated(level_ids)) {
        values <- values[order(level_ids)]
        codes <- match(raw, values)
        codes[missing] <- NA_integer_
        categories <- factor(codes, levels = seq_along(values), labels = sprintf("%.17g", values))
        data_for_impute[[var_name]] <- categories
      }
    }
    if (restore) {
      labelled_lookup[[var_name]] <- raw[match(seq_len(nlevels(categories)), codes)]
    }
  }

  previous_numeric <- previous_bounds <- NULL
  numeric_bounds <- lapply(data_for_impute, function(x) {
    if (!is.double(x) || is.object(x)) return(NULL)
    reusable <- length(x) >= 1024L
    if (reusable && rlang::is_reference(x, previous_numeric)) return(previous_bounds)
    bounds <- c(min(Inf, x, na.rm = TRUE), max(-Inf, x, na.rm = TRUE))
    if (reusable) {
      previous_numeric <<- x
      previous_bounds <<- bounds
    }
    bounds
  })
  non_finite <- vapply(seq_along(data_for_impute), function(i) {
    bounds <- numeric_bounds[[i]]
    if (!is.null(bounds)) return(bounds[1L] == -Inf || bounds[2L] == Inf)
    if (!classed[[i]]) return(FALSE)
    x <- data_for_impute[[i]]
    is.object(x) && is.numeric(x) && any(!is.finite(x) & !is.na(x))
  }, logical(1))
  if (any(non_finite)) {
    cli::cli_abort("KNN requires finite numeric observations; infinite values found in {.val {names(data_for_impute)[non_finite]}}.")
  }

  distance_weights <- function(weights, for_mean = FALSE) {
    if (is.null(weights)) return(weights)
    upper <- NULL
    usable <- if (!is.object(weights) && is.numeric(weights) && length(weights)) {
      upper <- max(weights)
      is.finite(upper) && upper > 0 && is.finite(min(weights))
    } else all(is.finite(weights)) && any(weights > 0)
    if (!usable) return(if (for_mean) NULL else rep(1, length(weights)))
    if (for_mean && length(upper) && upper < sqrt(.Machine$double.eps)) weights / upper else weights
  }
  weighted_mean <- function(x, weights = NULL, ...) {
    if (!is.object(x) && is.numeric(x) && length(x) == 1L && is.null(dim(x)) &&
        is.finite(x) && (is.null(weights) || (!is.object(weights) && is.numeric(weights) &&
                                           length(weights) == 1L && is.null(dim(weights))))) {
      return(unname(x))
    }
    weights <- distance_weights(weights, for_mean = TRUE)
    remove_na <- is.object(x) || anyNA(x)
    value <- if (is.null(weights)) mean(x, na.rm = remove_na) else
      stats::weighted.mean(x, w = weights, na.rm = remove_na)
    if ((!is.finite(value) || abs(value) <= .Machine$double.xmin) && length(x)) {
      bounds <- if (!remove_na) c(min(x), max(x))
      scale <- if (!is.null(bounds)) {
        max(abs(bounds))
      } else if (all(is.finite(x))) max(abs(x)) else NA_real_
      if (is.finite(scale) &&
          (!is.finite(value) || (scale > 0 && scale < .Machine$double.xmin))) {
        # Preserve ordinary means and integer truncation outside extreme scales.
        scaled <- if (is.null(weights)) mean(x / scale, na.rm = TRUE) else
          stats::weighted.mean(x / scale, w = weights, na.rm = TRUE)
        # Roundoff must not push the scaled mean beyond the finite donor bound.
        value <- max(-1, min(1, scaled)) * scale
      }
    }
    if (is.integer(x)) as.integer(value) else value
  }
  weighted_category <- function(x, weights = NULL) {
    weights <- distance_weights(weights)
    if (identical(class(x), "factor") && length(x) && nlevels(x) <= 100L && !anyNA(levels(x)) &&
        (is.null(weights) || (!is.object(weights) && is.numeric(weights) && is.null(dim(weights)) &&
                              length(weights) == length(x)))) {
      codes <- unclass(x)
      first <- codes[[1L]]
      if (isTRUE(first == codes[[length(codes)]] && min(codes) == max(codes))) {
        return(levels(x)[[first]])
      }
    }
    VIM::maxCat(x, weights = weights)
  }
  weighted_ordered <- function(x, weights = NULL) {
    VIM::medianSamp(x, weights = distance_weights(weights))
  }

  if (verbose) {
    cli::cli_inform(c(
      "Imputing {length(vars_with_missing)} variable(s) with weighted KNN.",
      "i" = "Using {.code k = {as.integer(k)}}."
    ))
  }

  factor_na <- classed
  if (length(classed_indices)) {
    typed <- if (length(classed_indices) == ncol(data_for_impute)) data_for_impute else
      data_for_impute[classed_indices]
    factor_na[classed_indices] <- vapply(typed, function(x) {
      is.factor(x) && anyNA(levels(x))
    }, logical(1))
  }
  factor_na_original <- if (length(classed_indices) && any(factor_na)) data_for_impute[factor_na]
  factor_na_codes <- list()
  for (var_name in names(factor_na_original)) {
    x <- factor_na_original[[var_name]]
    ordinary <- identical(class(x), "factor") || identical(class(x), c("ordered", "factor"))
    if (ordinary && nlevels(x) > length(x)) {
      tally <- .factor_tally(x)
      factor_na_codes[[var_name]] <- tally$codes
      observed <- tally$codes
      n_observed <- length(observed)
      codes <- if (n_observed == 1L) {
        single <- rep.int(1L, length(x))
        missing <- restore_rows[[var_name]]
        if (length(missing)) single[missing] <- NA_integer_
        single
      } else if (length(x) >= 1024L && n_observed > 1L &&
                 observed[[n_observed]] - observed[[1L]] + 1L == n_observed) {
        if (observed[[1L]] == 1L) tally$row_codes else tally$row_codes - (observed[[1L]] - 1L)
      } else match(tally$row_codes, observed)
      x <- structure(codes, levels = paste0(".knn_level_", tally$codes), class = class(x))
    } else {
      attr(x, "levels") <- paste0(".knn_level_", seq_len(nlevels(x)))
    }
    data_for_impute[[var_name]] <- x
  }

  backend_names <- paste0(".knn_", seq_along(data_for_impute))
  converted_columns <- labelled_cols | time_cols
  converted <- any(converted_columns)
  complete_columns <- if (!native_complete_time && converted && !all_incomplete) which(!missing_cols)
  observed_rows <- if (native_complete_time || (!converted && !all_incomplete) ||
                       (length(complete_columns) && (any(!converted_columns[complete_columns]) ||
                         !anyNA(data_for_impute[[complete_columns[[1L]]]])))) {
    TRUE
  } else {
    observed <- NULL
    previous <- NULL
    for (column in data_for_impute) {
      if (!is.object(column) && length(column) >= 1024L) {
        if (rlang::is_reference(column, previous)) next
        previous <- column
      }
      present <- !is.na(column)
      observed <- if (is.null(observed)) present else observed | present
      if (all(observed)) {
        observed <- TRUE
        break
      }
    }
    observed
  }
  all_observed <- isTRUE(observed_rows)
  backend_data <- if (all_observed) data_for_impute else
    data_for_impute[observed_rows, , drop = FALSE]
  missing_backend <- if (all_observed && !converted) {
    if (all_incomplete) seq_along(missing_cols) else which(missing_cols)
  } else if (!length(classed_indices)) {
    which(donor_counts < nrow(backend_data))
  } else {
    candidates <- which(missing_cols | converted_columns | classed)
    native <- !classed[candidates]
    incomplete <- logical(length(candidates))
    if (any(native)) {
      native_counts <- donor_counts[names(data_for_impute)[candidates[native]]]
      incomplete[native] <- native_counts < nrow(backend_data)
    }
    if (any(!native)) incomplete[!native] <- vapply(backend_data[candidates[!native]], anyNA, logical(1))
    candidates[incomplete]
  }
  backend_variables <- if (length(missing_backend) == length(backend_names)) backend_names else
    backend_names[missing_backend]
  result <- data_for_impute
  if (length(backend_variables)) {
    names(backend_data) <- backend_names
    backend_scales <- rep(1, ncol(backend_data))
    backend_centers <- rep(0, ncol(backend_data))
    previous_values <- NULL
    previous_j <- 0L
    for (j in seq_along(backend_data)) {
      values <- backend_data[[j]]
      if (!is.numeric(values) || (is.integer(values) && !is.object(values))) next
      reusable <- length(values) >= 1024L && is.double(values) && !is.object(values)
      if (reusable && rlang::is_reference(values, previous_values)) {
        backend_data[[j]] <- backend_data[[previous_j]]
        backend_scales[j] <- backend_scales[previous_j]
        backend_centers[j] <- backend_centers[previous_j]
        next
      }
      bounds <- numeric_bounds[[j]]
      finite <- !is.null(bounds) && all(is.finite(bounds))
      if (!finite) {
        bounds <- range(values, na.rm = TRUE)
        finite <- all(is.finite(bounds))
      }
      if (!finite) next
      limits <- as.double(bounds)
      span <- limits[2L] - limits[1L]
      if (!is.finite(span)) {
        magnitude <- max(abs(bounds))
        backend_scales[j] <- magnitude
        backend_data[[j]] <- values / magnitude
      } else if (is.double(values) && !is.object(values) &&
                 span > 0 && max(abs(bounds)) / span > 1 / sqrt(.Machine$double.eps)) {
        # Center before the backend divides by range and subtracts distances.
        backend_centers[j] <- bounds[1L]
        backend_data[[j]] <- values - backend_centers[j]
      }
      if (reusable && (backend_scales[j] != 1 || backend_centers[j] != 0)) {
        previous_values <- values
        previous_j <- j
      }
    }
    backend_args <- list(
      data = backend_data, variable = backend_variables, k = as.integer(k),
      numFun = weighted_mean, catFun = weighted_category, weightDist = TRUE,
      useImputedDist = TRUE, imp_var = FALSE, trace = FALSE
    )
    backend_formals <- names(formals(VIM::kNN))
    if ("ordFun" %in% backend_formals) backend_args$ordFun <- weighted_ordered
    if ("methodStand" %in% backend_formals) backend_args$methodStand <- "range"
    result <- withCallingHandlers(
      do.call(VIM::kNN, backend_args),
      warning = function(w) {
        if (identical(conditionCall(w), quote(min(x[x > 0])))) invokeRestart("muffleWarning")
      }
    )
    for (j in which(backend_scales != 1 | backend_centers != 0)) {
      original <- data_for_impute[[j]]
      if (!all_observed) original <- original[observed_rows]
      if (j %in% missing_backend) {
        missing <- is.na(original)
        original[missing] <- result[[j]][missing] * backend_scales[j] + backend_centers[j]
      }
      result[[j]] <- original
    }
    names(result) <- names(data_for_impute)
    if (!all_observed) {
      expanded <- data_for_impute
      for (j in seq_along(result)) {
        column <- expanded[[j]]
        if (!is.object(column) && identical(result[[j]], backend_data[[j]])) next
        column[observed_rows] <- result[[j]]
        expanded[[j]] <- column
      }
      result <- expanded
    }
  }

  for (var_name in names(factor_na_original)) {
    original <- factor_na_original[[var_name]]
    native_factor <- identical(class(original), "factor") ||
      identical(class(original), c("ordered", "factor"))
    missing <- if (native_factor) restore_rows[[var_name]] else
      if (anyNA(unclass(original))) is.na(original)
    if (length(missing)) {
      values <- result[[var_name]][missing]
      backend_levels <- levels(data_for_impute[[var_name]])
      ordinary_factor <- identical(class(values), "factor") ||
        identical(class(values), c("ordered", "factor"))
      codes <- if (ordinary_factor && identical(levels(values), backend_levels)) {
        as.integer(values)
      } else match(as.character(values), backend_levels)
      if (!is.null(factor_na_codes[[var_name]])) codes <- factor_na_codes[[var_name]][codes]
      restored <- as.integer(original)
      restored[missing] <- codes
      attributes(restored) <- attributes(original)
      original <- restored
    }
    result[[var_name]] <- original
  }
  for (var_name in names(labelled_original)) {
    original <- labelled_original[[var_name]]
    if (missing_cols[[var_name]]) {
      missing <- restore_rows[[var_name]]
      values <- result[[var_name]][missing]
      codes <- if (is.factor(values)) as.integer(values) else
        match(as.character(values), levels(data_for_impute[[var_name]]))
      original[missing] <- labelled_lookup[[var_name]][codes]
      attributes(original) <- attributes(labelled_original[[var_name]])
    }
    result[[var_name]] <- original
  }
  for (var_name in names(integer64_original)) {
    original <- integer64_original[[var_name]]
    if (missing_cols[[var_name]]) {
      missing <- restore_rows[[var_name]]
      original[missing] <- bit64::as.integer64(result[[var_name]][missing])
      attributes(original) <- attributes(integer64_original[[var_name]])
    }
    result[[var_name]] <- original
  }
  for (var_name in names(time_original)) {
    original <- time_original[[var_name]]
    if (!missing_cols[[var_name]]) {
      result[[var_name]] <- original
      next
    }
    missing <- restore_rows[[var_name]]
    values <- result[[var_name]][missing]
    if (inherits(original, "Date")) {
      values <- as.Date(values, origin = "1970-01-01")
    } else if (inherits(original, "POSIXt")) {
      tz <- attr(original, "tzone")
      tz <- if (length(tz)) tz[1] else ""
      values <- as.POSIXct(values, origin = "1970-01-01", tz = tz)
      if (inherits(original, "POSIXlt")) values <- as.POSIXlt(values, tz = tz)
    } else if (inherits(original, "difftime")) {
      values <- as.difftime(values, units = attr(original, "units"))
    } else {
      values <- lubridate::duration(values)
    }
    original[missing] <- values
    attributes(original) <- attributes(time_original[[var_name]])
    result[[var_name]] <- original
  }
  remaining <- vapply(if (all_incomplete) result else result[vars_with_missing], .count_missing_values, numeric(1))
  if (any(remaining > 0)) {
    cli::cli_warn("KNN left {sum(remaining)} missing value(s) in {.val {names(remaining)[remaining > 0]}} because usable predictor information was unavailable.")
  }

  if (input_is_tibble) {
    result <- tibble::as_tibble(result)
  } else if (!(identical(class(result), "data.frame") &&
               identical(class(data_for_impute), "data.frame") &&
               identical(.row_names_info(result, 0L), .row_names_info(data_for_impute, 0L))) &&
             !identical(rownames(result), rownames(data_for_impute))) {
    rownames(result) <- rownames(data_for_impute)
  }

  result
}
