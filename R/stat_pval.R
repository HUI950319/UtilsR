# =============================================================================
# stat_pval.R -- Format p-values and numbers, and append significance stars
# =============================================================================

#' Format P-values, Numbers, or Add Stars to Any Value
#'
#' Unified formatting for p-values and plain numbers. When \code{x} is provided
#' alone, formats p-values. When \code{add_star_p} is also provided,
#' appends significance stars to \code{x} based on \code{add_star_p}.
#'
#' @param x Numeric/character vector of p-values (when \code{add_star_p} is NULL),
#'   or any value to annotate with stars (when \code{add_star_p} is provided).
#'   Numeric strings may use scientific notation. Decimal strings equal to 1
#'   exactly remain formattable even when their mantissa is too long for the
#'   numeric parser. Strings beginning with
#'   \code{<}, \code{<=}, \code{>}, \code{>=}, or their Unicode equivalents
#'   are returned with outer whitespace removed, without inferring stars.
#'   ASCII and Unicode whitespace is accepted around numbers and after
#'   a bound operator; whitespace within a number is not accepted.
#'   Other non-numeric strings are rejected.
#'   In P-value modes, observed values and numeric bound endpoints must be
#'   finite and between 0 and 1. Numeric text is checked against these endpoints
#'   before double-precision rounding; negative values that underflow to zero
#'   are still rejected. Positive values below the numeric range remain valid.
#'   Strict bounds \code{<0} and \code{>1}
#'   are rejected because they cannot describe a possible P-value.
#'   Ordinary numbers in \code{plain} mode are
#'   not restricted to that range.
#'   Numeric input must not use \code{integer64}, date, date-time, or
#'   time-span storage; convert such values explicitly before formatting.
#'   Matrix and array inputs are not supported.
#'   A logical vector is accepted only when all its elements are missing.
#'   For SPSS vectors of class \code{haven_labelled_spss}, user-missing codes
#'   and defined missing ranges are treated as missing before formatting or
#'   star annotation. This requires the optional \pkg{haven} package, including
#'   for vectors restored from a serialized file.
#' @param add_star_p Numeric vector of p-values for star annotation. When provided,
#'   stars are appended to \code{x} based on these p-values.
#'   Missing values in \code{x} remain missing; a missing P-value leaves
#'   non-missing text unchanged.
#'   SPSS user-missing values are treated as missing, as described for \code{x}.
#'   Observed P-values must be finite and between 0 and 1.
#'   Matrix and array inputs are not supported.
#'   An entirely missing logical vector is also accepted.
#' @param digits Single integer, decimal places (default: 3 for stars/pvalue,
#'   2 for plain). Must be at least 1 for P-value modes or 0 for \code{plain}.
#'   At most 8190; a sign or a longer integer part can lower this limit to
#'   keep each formatted number within the 8192-byte limit of \code{sprintf}.
#'   Ignored when \code{add_star_p} is provided.
#' @param mode Formatting mode (ignored when \code{add_star_p} is provided):
#'   \describe{
#'     \item{\code{"stars"}}{(default) P-value with significance stars.}
#'     \item{\code{"pvalue"}}{P-value with \code{"<0.001"} for small values.}
#'     \item{\code{"plain"}}{Plain number formatting.}
#'   }
#'   In both P-value modes, values below the smallest step shown by
#'   \code{digits} (0.001 for three digits) print as \code{"<0.001"}, with
#'   stars in \code{"stars"} mode, rather than rounding up to \code{"0.001"}.
#' @param map_signif Named numeric vector of significance thresholds.
#'   Default: \code{c("***" = 0.001, "**" = 0.01, "*" = 0.05, "." = 0.1)}.
#'   Thresholds must be finite, non-missing values between 0 and 1, with
#'   non-missing names. Empty symbols are allowed; an empty numeric vector
#'   disables stars. For repeated thresholds, the first symbol is used.
#'   The smallest threshold greater than or equal to the unrounded P-value
#'   determines its symbol. Ignored in \code{pvalue} and \code{plain} modes
#'   when \code{add_star_p} is NULL.
#'
#' @return Character vector of formatted values, preserving the names of
#'   \code{x}. Empty input returns a zero-length character vector.
#'
#' @examples
#' # --- Format p-values (x only) ---
#' stat_pval(c(0.0003, 0.005, 0.03, 0.08, 0.5))
#' # "<0.001***" "0.005**"   "0.030*"    "0.080."    "0.500"
#'
#' stat_pval(c(0.0003, 0.05), mode = "pvalue")
#' # "<0.001" "0.050"
#'
#' stat_pval(1.2345, digits = 2, mode = "plain")
#' # "1.23"
#'
#' # --- Add stars to any value (x + add_star_p) ---
#' stat_pval(c(1.85, 0.72, 1.25), add_star_p = c(0.001, 0.05, 0.5))
#' # "1.85***" "0.72*"   "1.25"
#'
#' # With stat_ci output
#' # df %>% mutate(hr_ci = stat_pval(stat_ci(hr, lo, hi), add_star_p = pvalue))
#'
#' @export
#' @family stat formatting
stat_pval <- function(x,
                  add_star_p = NULL,
                  digits = NULL,
                  mode = c("stars", "pvalue", "plain"),
                  map_signif = c("***" = 0.001, "**" = 0.01, "*" = 0.05, "." = 0.1)) {

  if (!is.null(dim(x))) cli::cli_abort("{.arg x} must be a vector, not a matrix or array.")
  if (!is.null(dim(add_star_p))) cli::cli_abort("{.arg add_star_p} must be a vector, not a matrix or array.")
  input_names <- names(x)
  numeric_input <- if (is.null(add_star_p)) x else add_star_p
  if (length(numeric_input) && is.complex(numeric_input)) {
    arg <- if (is.null(add_star_p)) "x" else "add_star_p"
    cli::cli_abort("{.arg {arg}} must contain real, rather than complex, numeric values.")
  }
  if (inherits(numeric_input, c("integer64", "Date", "POSIXt", "difftime",
                                "Duration", "Period", "Interval"))) {
    arg <- if (is.null(add_star_p)) "x" else "add_star_p"
    cli::cli_abort("{.arg {arg}} must use ordinary numeric values, not integer64, date, date-time, or time-span storage.")
  }

  .normalize_spss <- function(value) {
    if (!inherits(value, "haven_labelled_spss")) return(value)
    if (!requireNamespace("haven", quietly = TRUE)) {
      cli::cli_abort("Interpreting SPSS user-missing values requires package {.pkg haven}.")
    }
    # Normalize missing codes before comparisons or character conversion.
    vctrs::vec_data(haven::zap_missing(value))
  }
  x <- .normalize_spss(x)
  add_star_p <- .normalize_spss(add_star_p)

  .validate_p <- function(p, arg) {
    if (!length(p)) return(invisible(NULL))
    bounds <- NULL
    invalid <- if (!is.object(p)) {
      bounds <- c(min(Inf, p, na.rm = TRUE), max(-Inf, p, na.rm = TRUE))
      bounds[[1L]] < 0 || bounds[[2L]] > 1
    } else any(!is.na(p) & (!is.finite(p) | p < 0 | p > 1))
    if (invalid) {
      cli::cli_abort("{.arg {arg}} must contain finite P-values between 0 and 1, or missing values.")
    }
    invisible(bounds)
  }

  # --- Stars helper (shared) ---
  .add_stars <- function(pvals, map, endpoints = NULL, bounds = NULL, complete = FALSE) {
    .validate_signif_map(map)
    if (!length(map) || !length(pvals)) return(NULL)
    if (length(map) > 1L && is.unsorted(map)) map <- sort(map)
    if (!is.object(pvals)) {
      lower <- if (is.null(bounds)) min(Inf, pvals, na.rm = TRUE) else bounds[[1L]]
      if (lower > map[[length(map)]]) return(NULL)
      if (length(pvals) > 1024L ||
          (length(pvals) > 2L && is.null(endpoints) && !is.null(bounds) && bounds[[1L]] == bounds[[2L]])) {
        upper <- if (is.null(bounds)) max(pvals, na.rm = TRUE) else bounds[[2L]]
        band <- if (upper <= map[[1L]]) c(1L, 1L) else if (length(map) == 1L) c(1L, 2L) else
          findInterval(c(lower, upper), map, left.open = TRUE) + 1L
        if (band[[1L]] == band[[2L]] &&
            (is.null(endpoints) || upper < map[[band[[1L]]]])) {
          marker <- names(map)[[band[[1L]]]]
          if (!nzchar(marker)) return(NULL)
          if (complete || (!is.na(pvals[[length(pvals)]]) && !anyNA(pvals))) return(marker)
          stars <- rep.int(marker, length(pvals))
          stars[is.na(pvals)] <- ""
          return(stars)
        }
      }
    }
    if (is.null(endpoints) && !is.object(pvals) && length(map) == 1L) {
      cutoff <- map[[1L]]
      marker <- names(map)[[1L]]
      stars <- rep.int("", length(pvals))
      stars[pvals <= cutoff] <- marker
      return(stars)
    }
    if (is.null(endpoints) && (!is.object(pvals) || identical(class(pvals), "AsIs"))) {
      index <- findInterval(pvals, map, left.open = TRUE) + 1L
      stars <- c(names(map), "")[index]
      if (!complete && anyNA(pvals)) stars[is.na(pvals)] <- ""
      return(stars)
    }
    if (is.null(endpoints)) {
      out <- rep("", length(pvals))
      observed <- !is.na(pvals)
      for (i in seq.int(length(map), 1L)) out[observed & pvals <= map[[i]]] <- names(map)[[i]]
      return(out)
    }
    if (length(map) > 1L && anyDuplicated(map)) map <- map[!duplicated(map)]
    index <- findInterval(pvals, map, left.open = TRUE) + 1L
    tied <- if (length(map) == 1L) which(pvals == map[[1L]]) else which(pvals == unname(map)[index])
    decimal <- function(text) {
      parts <- .pvalue_decimal_parts(text)
      mantissa <- parts$mantissa
      exponent <- parts$exponent
      dotted <- grep(".", mantissa, fixed = TRUE)
      if (length(dotted) == length(mantissa)) {
        places <- nchar(sub("^.*[.]", "", mantissa))
      } else {
        places <- integer(length(mantissa))
        if (length(dotted)) places[dotted] <- nchar(sub("^.*[.]", "", mantissa[dotted]))
      }
      coefficient <- sub("^0+", "", gsub("[.+-]", "", mantissa))
      power <- exponent - places + nchar(coefficient) - 1L
      power[coefficient == ""] <- -Inf
      list(power = power, digits = sub("0+$", "", coefficient))
    }
    tied_groups <- if (length(tied)) {
      if (length(map) == 1L || length(tied) == 1L) list(tied) else {
        bands <- if (length(tied) == length(index)) index else index[tied]
        if (min(bands) == max(bands)) list(tied) else split(tied, bands)
      }
    }
    for (rows in tied_groups) {
      cut <- if (length(map) == 1L) map[[1L]] else map[[index[rows[1L]]]]
      candidate <- sprintf("%.1g", cut)
      if (!isTRUE(as.numeric(candidate) == cut)) {
        candidates <- sprintf("%.*g", 2:17, cut)
        candidate <- candidates[match(cut, as.numeric(candidates))]
      }
      cutoff <- decimal(candidate)
      text <- if (length(rows) == length(endpoints)) endpoints else endpoints[rows]
      lookup <- NULL
      if (length(text) > 1L && identical(text[[1L]], text[[length(text)]]) &&
          all(text == text[[1L]])) {
        text <- text[[1L]]
      } else if (length(text) > 32L && anyDuplicated(text)) {
        keys <- unique(text)
        lookup <- match(text, keys)
        text <- keys
      }
      input <- decimal(text)
      above <- input$power > cutoff$power
      equal_power <- which(input$power == cutoff$power)
      if (length(equal_power)) {
        full_power <- length(equal_power) == length(above)
        digits <- if (full_power) input$digits else input$digits[equal_power]
        n_digits <- nchar(digits)
        cutoff_width <- nchar(cutoff$digits)
        if (all(n_digits == cutoff_width)) {
          higher <- digits > cutoff$digits
        } else {
          width <- if (cutoff_width == 1L) n_digits else pmax(n_digits, cutoff_width)
          a <- if (cutoff_width == 1L || all(width == n_digits)) digits else paste0(digits, strrep("0", width - n_digits))
          b <- if (all(width == cutoff_width)) cutoff$digits else
            paste0(cutoff$digits, strrep("0", width - cutoff_width))
          higher <- a > b
        }
        if (full_power) above <- higher else above[equal_power] <- higher
      }
      if (!any(above)) next
      advance <- if (length(rows) == 1L || all(above)) rows else {
        if (!is.null(lookup)) above <- above[lookup]
        rows[above]
      }
      if (length(advance) == length(index)) index <- index + 1L else
        if (length(advance)) index[advance] <- index[advance] + 1L
    }
    stars <- c(names(map), "")[index]
    if (!complete && anyNA(pvals)) stars[is.na(pvals)] <- ""
    stars
  }

  # --- Mode 2: Add stars to x based on external p ---
  if (!is.null(add_star_p)) {
    if (is.logical(add_star_p)) {
      missing <- if (!is.object(add_star_p) && length(add_star_p) >= 1024L) {
        is.na(add_star_p[[1L]]) && is.na(add_star_p[[length(add_star_p)]]) &&
          is.na(add_star_p[[length(add_star_p) %/% 2L]]) &&
          .count_missing_values(add_star_p) == length(add_star_p)
      } else all(is.na(add_star_p))
      if (missing) add_star_p <- as.double(add_star_p)
    }
    if (!is.numeric(add_star_p)) cli::cli_abort("{.arg add_star_p} must be numeric.")
    p_bounds <- .validate_p(add_star_p, "add_star_p")
    if (!is.object(x) && length(add_star_p) != length(x)) {
      cli::cli_abort("{.arg x} and {.arg add_star_p} must have the same length.")
    }
    .register_integer64(x)
    missing_x <- if (is.expression(x)) is.na(as.list(x)) else if (is.object(x) || anyNA(x)) is.na(x)
    if (!is.vector(x, mode = "character")) x <- as.character(x)
    if (length(add_star_p) != length(x)) {
      cli::cli_abort("{.arg x} and {.arg add_star_p} must have the same length.")
    }
    stars <- .add_stars(add_star_p, map_signif, bounds = p_bounds)
    # Keep paste0()'s encoding and coercion behavior for arbitrary labels.
    out <- if (!length(x)) character() else if (length(x) >= 1024L &&
        is.vector(x, mode = "character") && ._pr_shared_encoding(x)) {
      if (is.null(stars)) x else if (length(stars) == 1L &&
          identical(x[[1L]], x[[length(x)]]) && isTRUE(all(x == x[[1L]]))) {
        rep.int(paste0(x[[1L]], stars), length(x))
      } else if (length(stars) > 1L) {
        marked <- which(nzchar(stars))
        if (length(marked) < length(x) / 2L) {
          if (length(marked)) x[marked] <- paste0(x[marked], stars[marked])
          x
        } else if (length(map_signif) < length(x) / 4L &&
                   identical(x[[1L]], x[[length(x)]]) && isTRUE(all(x == x[[1L]])) &&
                   ._pr_shared_encoding(stars)) {
          symbols <- unique(stars)
          paste0(x[[1L]], symbols)[match(stars, symbols)]
        } else paste0(x, stars)
      } else paste0(x, stars)
    } else paste0(x, if (is.null(stars)) "" else stars)
    if (length(missing_x)) out[missing_x] <- NA_character_
    names(out) <- input_names
    return(out)
  }

  # --- Mode 1: Format p-values ---
  mode <- match.arg(mode)
  d <- digits %||% if (mode == "plain") 2L else 3L
  min_digits <- if (mode == "plain") 0L else 1L
  if (!is.numeric(d) || is.object(d) || !is.null(dim(d)) || length(d) != 1L ||
      !is.finite(d) || d < min_digits || d %% 1 != 0 || d > 8190L) {
    cli::cli_abort("{.arg digits} must be a single integer between {min_digits} and 8190 for this mode.")
  }
  d <- as.integer(d)

  if (length(x) > 1024L && !is.object(x) &&
      (is.character(x) || is.numeric(x) || is.logical(x)) &&
      is.na(x[[1L]]) && is.na(x[[length(x)]]) &&
      (if (is.character(x)) is.na(x[[length(x) %/% 2L]]) && all(is.na(x)) else
        .count_missing_values(x) == length(x))) {
    if (mode == "stars") .add_stars(numeric(), map_signif)
    return(stats::setNames(rep.int(NA_character_, length(x)), input_names))
  }
  if (is.character(x) && !is.object(x) && length(x) > 1024L &&
      length(unique(x[seq.int(1L, length(x), length.out = 1024L)])) < 512L &&
      ._pr_shared_encoding(x)) {
    n <- length(x)
    first <- x[[1L]]
    constant <- !is.na(first) && identical(first, x[[n]]) &&
      identical(first, x[[n %/% 2L]]) && isTRUE(all(x == first))
    sizes <- if (!constant) {
      probe <- seq.int(1L, n - 1L, length.out = 32L)
      if (sum(x[probe] == x[probe + 1L], na.rm = TRUE) >= 24L &&
          "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
        getExportedValue("vctrs", "vec_run_sizes")(x)
      }
    }
    heads <- if (length(sizes) && length(sizes) < n / 4L) x[cumsum(sizes)]
    keys <- if (constant) first else if (length(heads) == 2L) unname(heads) else
      unique(if (length(heads)) heads else x)
    if (length(keys) < n / 2L) {
      formatted <- stat_pval(keys, digits = d, mode = mode, map_signif = map_signif)
      out <- if (length(keys) == 1L) rep.int(formatted, n) else if (length(heads)) {
        if (length(keys) < length(heads)) formatted <- formatted[match(heads, keys)]
        rep.int(formatted, sizes)
      } else formatted[match(x, keys)]
      return(stats::setNames(out, input_names))
    }
  }

  bound_at <- NULL
  validated_bounds <- NULL
  x_num <- if (is.character(x)) {
    if (!all(validEnc(x)) || any(Encoding(x) == "bytes")) {
      cli::cli_abort("{.arg x} must contain numeric strings or numeric bounds.")
    }
    text <- .trim_pvalue_space(x)
    number <- "[+-]?(?:[0-9]+(?:\\.[0-9]*)?|\\.[0-9]+)(?:[eE][+-]?[0-9]+)?"
    prefix <- "(?:[<>]=?|[\u2264\u2265])[\\h\\v]*"
    normalized <- .normalize_pvalue_exponent(text, validated = TRUE)
    present <- if ((length(normalized) && is.na(normalized[[length(normalized)]])) ||
                   anyNA(normalized)) which(!is.na(normalized))
    observed <- if (is.null(present)) normalized else normalized[present]
    accepted <- paste0("^(?:", number, "|[+-]?Inf(?:inity)?|NaN|NA|", prefix, number, ")$")
    if (!all(grepl(accepted, observed, perl = TRUE))) {
      cli::cli_abort("{.arg x} must contain numeric strings or numeric bounds.")
    }
    bound_rows <- grep("^[<>\u2264\u2265]", observed)
    if (length(bound_rows)) {
      bound_at <- if (is.null(present)) bound_rows else
        if (length(bound_rows) == length(present)) present else present[bound_rows]
    }
    values <- normalized
    if (length(bound_at) && length(bound_at) == length(normalized) && is.null(attributes(normalized))) {
      values <- if (length(normalized) >= 1024L &&
                    all(grepl("^[<>][.0-9+-]", normalized, perl = TRUE, useBytes = TRUE))) {
        substring(normalized, 2L)
      } else if (length(normalized) >= 1024L &&
                 all(grepl("^[<>]=[.0-9+-]", normalized, perl = TRUE, useBytes = TRUE))) {
        substring(normalized, 3L)
      } else sub(paste0("^", prefix), "", normalized, perl = TRUE)
    } else if (length(bound_rows)) {
      tokens <- if (length(bound_rows) == length(observed)) observed else normalized[bound_at]
      values[bound_at] <- sub(paste0("^", prefix), "", tokens, perl = TRUE)
    }
    literal_missing <- FALSE
    if (length(bound_rows) < length(observed)) {
      missing_tokens <- values %in% c("NA", "NaN")
      literal_missing <- any(missing_tokens)
      if (literal_missing) values[missing_tokens] <- NA_character_
    }
    .parse_decimal_tokens(values)
  } else if (is.numeric(x)) {
    x
  } else if (is.logical(x) && all(is.na(x))) {
    rep(NA_real_, length(x))
  } else {
    cli::cli_abort("{.arg x} must be numeric or character.")
  }

  if (is.character(x) && mode != "plain") {
    if (length(x_num)) {
      lower <- min(Inf, x_num, na.rm = TRUE)
      if (lower > 0) {
        upper <- max(-Inf, x_num, na.rm = TRUE)
        if (upper < 1) validated_bounds <- c(lower, upper)
      }
    }
    edge <- if (is.null(validated_bounds)) {
      endpoints <- is.na(x_num) | x_num %in% c(0, 1)
      if (anyNA(values)) which(!is.na(values) & endpoints) else which(endpoints)
    }
    if (length(edge)) {
      # Inspect decimal text where rounding or parser overflow can hide values.
      endpoint <- if (length(edge) == length(values)) values else values[edge]
      if (length(bound_at) || is.object(endpoint) || !all(endpoint %in% c("0", "1"))) {
        parts <- .pvalue_decimal_parts(endpoint)
        mantissa <- parts$mantissa
        exponent <- parts$exponent
        decimals <- nchar(sub("^[^.]*[.]?", "", mantissa))
        coefficient <- sub("^0+", "", gsub("[.+-]", "", mantissa))
        zero <- coefficient == ""
        unit_exponent <- decimals - nchar(coefficient) + 1L
        one <- grepl("^10*$", coefficient) & exponent == unit_exponent
        negative <- startsWith(mantissa, "-") & !zero
        above_one <- !zero & (exponent > unit_exponent |
                                (exponent == unit_exponent & !one))
        if (any(negative) || any(above_one)) {
          cli::cli_abort("{.arg x} must contain finite P-values between 0 and 1, or missing values.")
        }
        if (length(bound_at)) {
          labels <- if (length(edge) == length(text)) text else text[edge]
          strict <- grepl("^[<>](?!=)", labels, perl = TRUE)
          if (any(strict) && any(strict & ((startsWith(labels, "<") & zero) | (startsWith(labels, ">") & one)))) {
            cli::cli_abort("{.arg x} contains a strict bound that cannot describe a possible P-value (<0 or >1).")
          }
        }
        # Long mantissas can parse as NaN even when the decimal value is exactly one.
        if (any(one)) x_num[if (all(one)) edge else edge[one]] <- 1
      }
    }
  }
  p_bounds <- if (mode != "plain") validated_bounds %||% .validate_p(x_num, "x")
  if (!length(x_num)) {
    if (mode == "stars") .add_stars(x_num, map_signif)
    return(stats::setNames(character(), input_names))
  }
  if (length(bound_at) == length(x_num) ||
      (length(bound_at) && !is.null(present) && length(bound_at) == length(present) &&
       is.vector(text, mode = "character"))) {
    if (mode == "stars") .add_stars(numeric(), map_signif)
    return(stats::setNames(text, input_names))
  }
  if (!is.null(p_bounds) && p_bounds[[1L]] == Inf) {
    if (mode == "stars") .validate_signif_map(map_signif)
    return(stats::setNames(rep.int(NA_character_, length(x_num)), input_names))
  }
  # Reuse formatting work only for repeated ordinary numeric P-values.
  expand <- repeats <- NULL
  repeat_one <- FALSE
  if (mode == "pvalue" && length(x_num) > 1024L && !is.null(p_bounds) &&
      !is.character(x) && !is.object(x) && p_bounds[[2L]] < 10^-d && !anyNA(x_num)) {
    label <- paste0("<0.", strrep("0", d - 1L), "1")
    return(stats::setNames(rep.int(label, length(x_num)), input_names))
  }
  if (is.numeric(x) && !is.object(x) && length(x_num) > 1024L) {
    n <- length(x_num)
    first <- x_num[[1L]]
    constant <- is.finite(first) && (first != 0 || mode != "plain") &&
      isTRUE(first == x_num[[n]] && first == x_num[[n %/% 2L]]) &&
      if (is.null(p_bounds)) {
        isTRUE(min(x_num) == first && max(x_num) == first)
      } else {
        p_bounds[[1L]] == first && p_bounds[[2L]] == first && !anyNA(x_num)
      }
    sizes <- NULL
    keys <- if (constant) {
      first
    } else {
      sample_keys <- unique(x_num[seq.int(1L, n, length.out = 1024L)])
      if (length(sample_keys) < 512L) {
        decreasing <- isTRUE(x_num[[1L]] > x_num[[n]]) &&
          isFALSE(is.unsorted(-x_num[seq.int(1L, n, length.out = 32L)]))
        if (!isTRUE(first == x_num[[n]]) &&
            isFALSE(is.unsorted(if (decreasing) -x_num else x_num)) &&
            "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
          sizes <- getExportedValue("vctrs", "vec_run_sizes")(x_num)
        }
        if (length(sizes)) x_num[cumsum(sizes)] else unique(x_num)
      }
    }
    if (length(keys) && length(keys) < length(x_num) / 2) {
      # unique() treats -0 and +0 as equal, but %f preserves the sign.
      same_zeros <- TRUE
      if (mode == "plain" && is.double(keys) && any(keys == 0, na.rm = TRUE)) {
        zeros <- if (length(keys) == 1L) x_num else x_num[which(x_num == 0)]
        negative_zero <- 1 / zeros < 0
        same_zeros <- !any(negative_zero) || all(negative_zero)
      }
      if (same_zeros) {
        repeat_one <- length(keys) == 1L
        if (!repeat_one) {
          if (length(sizes)) repeats <- sizes else expand <- match(x_num, keys)
        }
        x_num <- keys
      }
    }
  }

  # Only subset when some values do not need numeric formatting.
  missing_num <- if (!is.null(validated_bounds)) length(present) > 0L || literal_missing else
    ((!is.object(x_num) && is.na(x_num[[length(x_num)]])) || anyNA(x_num))
  selective <- missing_num || length(bound_at) > 0L
  if (selective) {
    if (missing_num && is.character(x) && !length(bound_at) && !literal_missing &&
        !is.null(present) && !is.null(validated_bounds)) {
      format_at <- present
    } else if (missing_num) {
      observed_num <- !is.na(x_num)
      if (length(bound_at)) observed_num[bound_at] <- FALSE
      format_at <- which(observed_num)
    } else {
      format_at <- if (bound_at[[length(bound_at)]] == length(bound_at)) {
        seq.int(length(bound_at) + 1L, length(x_num))
      } else if (bound_at[[1L]] == length(x_num) - length(bound_at) + 1L) {
        seq_len(bound_at[[1L]] - 1L)
      } else seq_along(x_num)[-bound_at]
    }
    format_x <- if (!length(format_at) && !is.object(x_num)) numeric() else x_num[format_at]
  } else {
    format_x <- x_num
  }
  # A finite double needs at most 310 bytes before the decimal point.
  # A validated plain probability needs at most two, including signed zero.
  if (d > 7881L && (mode == "plain" || is.object(format_x) ||
                     (d == 8190L && !isTRUE(p_bounds[[1L]] > 0)))) {
    finite <- if (mode != "plain" && !is.object(format_x)) format_x else format_x[is.finite(format_x)]
    widths <- nchar(sprintf("%.0f", trunc(finite)))
    if (any(widths + 1L + d > 8192L)) {
      cli::cli_abort("{.arg digits} exceeds the 8192-byte limit for a formatted number in {.arg x}.")
    }
  }
  step <- if (mode != "plain") 10^-d
  numeric_bounds <- if (!length(bound_at)) p_bounds
  smallest <- function() if (is.null(numeric_bounds)) min(format_x) else numeric_bounds[[1L]]
  largest <- function() if (is.null(numeric_bounds)) max(format_x) else numeric_bounds[[2L]]
  tiny_only <- is.character(x) && mode != "plain" && d >= 308L &&
    length(format_x) > 0L && isTRUE(largest() <= .Machine$double.xmin)
  below_step <- !tiny_only && !is.null(step) && !is.object(format_x) &&
    if (step == 0) length(format_x) > 0L && isTRUE(largest() == 0) else
      length(format_x) >= 1024L && isTRUE(largest() < step)
  tiny <- if (!tiny_only && length(format_x) && is.character(x) && mode != "plain" &&
              d >= 308L && isTRUE(smallest() <= .Machine$double.xmin)) {
    which(format_x <= .Machine$double.xmin)
  }
  bounded <- below_step || tiny_only || length(tiny) > 0L
  hidden <- NULL
  out <- if (tiny_only) {
    .format_tiny_pvalues(if (selective) values[format_at] else values, d)
  } else if (length(tiny)) {
    display <- character(length(format_x))
    normal <- seq_along(format_x)[-tiny]
    display[normal] <- sprintf("%.*f", d, format_x[normal])
    display[tiny] <- .format_tiny_pvalues(values[if (selective) format_at[tiny] else tiny], d)
    display
  } else if (mode == "plain" && is.integer(format_x) && !is.object(format_x) &&
             (d == 0L || (length(format_x) >= 1024L && d <= 7881L))) {
    if (!d) as.character(format_x) else paste0(format_x, ".", strrep("0", d))
  } else if (below_step) {
    rep.int(paste0("<0.", strrep("0", d - 1L), "1"), length(format_x))
  } else {
    fmt <- sprintf("%%.%df", d)
    hidden <- if (!is.null(step) && step > 0 && !is.character(x) &&
                  !is.object(format_x) && length(format_x) >= 1024L &&
                  isTRUE(smallest() < step)) which(format_x < step)
    if (length(hidden) >= length(format_x) / 4 && length(hidden)) {
      bounded <- TRUE
      display <- rep.int(paste0("<0.", strrep("0", d - 1L), "1"), length(format_x))
      visible <- if (hidden[[length(hidden)]] == length(hidden)) {
        seq.int(length(hidden) + 1L, length(format_x))
      } else if (hidden[[1L]] == length(format_x) - length(hidden) + 1L) {
        seq_len(hidden[[1L]] - 1L)
      } else seq_along(format_x)[-hidden]
      display[visible] <- sprintf(fmt, format_x[visible])
      display
    } else sprintf(fmt, format_x)
  }
  if (mode != "plain" && !bounded && length(out)) {
    # Include a small margin for the binary approximation to the decimal boundary.
    magnitude <- if (is.object(format_x)) abs(format_x) else format_x
    cutoff <- 0.5 * step * (1 + 4 * .Machine$double.eps)
    # P-values below the smallest step (0.001 for three digits) print as that
    # bound rather than rounding up to it, so a shown step never hides P < step.
    if (is.object(magnitude) || !isTRUE(
      if (is.character(x) || step == 0) smallest() > max(cutoff, step) else smallest() >= step
    )) {
      below <- if (!is.object(format_x)) {
        if (!is.null(hidden)) hidden else
          if (step == 0) which(magnitude == 0) else which(magnitude < step)
      } else {
        maybe_zero <- which(magnitude <= cutoff)
        zero <- if (length(maybe_zero)) maybe_zero[grepl("^-?0\\.0*$", out[maybe_zero])]
        c(zero, which(magnitude < step))
      }
      tied <- if (is.character(x) && step > 0) which(magnitude == step)
      if (length(tied)) {
        # Decimal text can lie below the step yet parse to the step's double.
        tokens <- if (length(tied) == length(values)) values else
          values[if (selective) format_at[tied] else tied]
        parts <- .pvalue_decimal_parts(tokens)
        mantissa <- parts$mantissa
        decimals <- nchar(sub("^[^.]*[.]?", "", mantissa))
        coefficient <- sub("^0+", "", gsub("[.+-]", "", mantissa))
        power <- parts$exponent - decimals + nchar(coefficient) - 1L
        under <- power < -d
        if (any(under)) {
          extra <- tied[under]
          below <- if (length(below)) c(below, extra) else extra
        }
      }
      if (length(below)) out[below] <- paste0("<0.", strrep("0", d - 1L), "1")
    }
  }
  if (mode == "stars") {
    endpoints <- if (is.character(x)) {
      if (selective) values[format_at] else values
    } else NULL
    stars <- .add_stars(format_x, map_signif, endpoints,
                        bounds = numeric_bounds,
                        complete = !is.object(format_x))
    if (!is.null(stars)) {
      out <- if (below_step && length(stars) == 1L) {
        rep.int(paste0(out[[1L]], stars), length(out))
      } else if (length(stars) >= 1024L) {
        marked <- which(nzchar(stars))
        if (length(marked) < length(out) / 2L) {
          if (length(marked)) out[marked] <- paste0(out[marked], stars[marked])
          out
        } else paste0(out, stars)
      } else paste0(out, stars)
    }
  }
  if (selective) {
    formatted <- rep(NA_character_, length(x_num))
    formatted[format_at] <- out
    if (length(bound_at)) formatted[bound_at] <- text[bound_at]
    out <- formatted
  }
  if (repeat_one) out <- rep.int(out, length(x))
  else if (!is.null(repeats)) out <- rep.int(out, repeats)
  else if (!is.null(expand)) out <- out[expand]
  names(out) <- input_names
  out
}

# Keep input spelling for display; only normalize copies used for parsing.
.normalize_pvalue_exponent <- function(text, validated = FALSE) {
  rows <- grep("[\\x80-\\xff]", text, perl = TRUE, useBytes = TRUE)
  if (!length(rows)) return(text)
  full <- length(rows) == length(text) && is.null(attributes(text))
  unicode <- if (full) text else text[rows]
  if (!validated) {
    valid <- validEnc(unicode) & Encoding(unicode) != "bytes"
    if (!all(valid)) {
      if (!any(valid)) return(text)
      rows <- rows[valid]
      unicode <- unicode[valid]
    }
  }
  pattern <- "([eE])[\u2212\u2013\u2014](?=[0-9])"
  hit <- grep(pattern, unicode, perl = TRUE)
  if (length(hit) && length(hit) == length(unicode)) {
    normalized <- gsub(pattern, "\\1-", unicode, perl = TRUE)
    if (full) return(normalized)
    text[rows] <- normalized
    return(text)
  }
  if (length(hit)) {
    target <- if (length(unicode) == length(text)) hit else rows[hit]
    text[target] <- gsub(pattern, "\\1-", unicode[hit], perl = TRUE)
  }
  text
}

# Subnormal decimal strings can lose their first significant digit in a double.
.format_tiny_pvalues <- function(text, digits) {
  if (!length(text)) return(character())
  parts <- .pvalue_decimal_parts(text)
  if (all(grepl("^[1-9][0-9]*$", parts$mantissa, perl = TRUE))) {
    decimals <- 0L
    coefficients <- parts$mantissa
  } else {
    decimals <- nchar(sub("^[^.]*[.]?", "", parts$mantissa))
    coefficients <- sub("^0+", "", gsub("[.+-]", "", parts$mantissa))
  }
  widths <- nchar(coefficients)
  power <- parts$exponent - decimals + widths - 1L
  rows <- if (!isTRUE(max(power) < -digits)) which(widths > 0L & power >= -digits)
  if (length(rows) < length(text)) {
    bound <- paste0("<0.", strrep("0", digits - 1L), "1")
    out <- rep.int(bound, length(text))
    if (!length(rows)) return(out)
  }
  if (length(rows) < length(text)) {
    power <- power[rows]
    coefficients <- coefficients[rows]
    widths <- widths[rows]
  }
  places <- digits + power + 1L
  coefficient <- coefficients
  head <- coefficient
  width <- widths
  cut <- which(width > places)
  increment <- integer()
  if (length(cut)) {
    complete_cut <- length(cut) == length(coefficient)
    selected <- if (complete_cut) coefficient else coefficient[cut]
    keep <- if (complete_cut) places else places[cut]
    retained <- substring(selected, 1L, keep)
    if (complete_cut) {
      head <- retained
      width <- keep
    } else {
      head[cut] <- retained
      width[cut] <- keep
    }
    next_digit <- substring(selected, keep + 1L, keep + 1L)
    increment <- which(next_digit > "5")
    if (!complete_cut) increment <- cut[increment]
    ties <- if (length(increment) < length(next_digit)) which(next_digit == "5")
    if (length(ties)) {
      all_tied <- length(ties) == length(cut)
      tied <- if (all_tied) cut else cut[ties]
      last_kept <- if (all_tied) keep else places[tied]
      retained_ties <- if (all_tied) retained else retained[ties]
      odd <- substring(retained_ties, last_kept, last_kept) %in% c("1", "3", "5", "7", "9")
      if (all(odd)) {
        round_up <- tied
      } else if (all((if (all_tied && complete_cut) widths else widths[tied]) == last_kept + 1L)) {
        round_up <- tied[odd]
      } else {
        tails <- if (all_tied) selected else selected[ties]
        round_up <- tied[odd | grepl("[1-9]", substring(tails, last_kept + 2L))]
      }
      increment <- if (length(increment)) c(increment, round_up) else round_up
    }
  }
  if (length(increment)) {
    ordered <- length(increment) == length(head) && !is.unsorted(increment)
    digits_up <- if (ordered) head else head[increment]
    if (any(endsWith(digits_up, "9"))) {
      prefix <- sub("9+$", "", digits_up)
      last <- nchar(prefix)
    } else {
      prefix <- digits_up
      last <- if (ordered) width else width[increment]
    }
    carry <- last == 0L
    has_carry <- any(carry)
    full_carry <- has_carry && all(carry)
    if (full_carry && ordered) {
      head <- paste0("1", strrep("0", places))
      width <- places + 1L
    } else if (has_carry) {
      moved <- if (full_carry) increment else increment[carry]
      moved_places <- places[moved]
      head[moved] <- paste0("1", strrep("0", moved_places))
      width[moved] <- moved_places + 1L
    }
    if (!full_carry) {
      if (has_carry) {
        at <- which(!carry)
        final <- last[at]
        value <- prefix[at]
        target <- increment[at]
      } else {
        final <- last
        value <- prefix
        target <- increment
      }
      whole <- ordered && !has_carry
      target_places <- if (whole) places else places[target]
      incremented <- if (all(target_places == 1L)) {
        as.character(as.integer(value) + 1L)
      } else paste0(
        substring(value, 1L, final - 1L), as.integer(substring(value, final, final)) + 1L,
        strrep("0", target_places - final)
      )
      if (whole) head <- incremented else head[target] <- incremented
    }
  }
  labels <- if (all(width == places)) {
    padding <- if (length(width) >= 128L && min(width) == max(width)) width[[1L]] else width
    paste0("0.", strrep("0", digits - padding), head)
  } else if (all(width >= places)) {
    paste0("0.", strrep("0", digits - width), head)
  } else if (all(width <= places)) {
    paste0("0.", strrep("0", digits - places), head, strrep("0", places - width))
  } else {
    paste0("0.", strrep("0", digits - pmax(places, width)),
           head, strrep("0", pmax(0L, places - width)))
  }
  if (length(rows) == length(text)) return(labels)
  out[rows] <- labels
  out
}

# Only try the final whitespace run from its first character.
.trim_pvalue_space <- function(text) {
  trim <- "^[\\h\\v]+|(?<![\\h\\v])[\\h\\v]++\\z"
  if (is.character(text) && is.null(attributes(text)) && length(text) > 1024L) {
    edge <- "^[\\h\\v]|[\\h\\v]\\z"
    probe <- text[seq.int(1L, length(text), length.out = 128L)]
    if (length(unique(probe)) < 32L && ._pr_shared_encoding(text)) {
      first <- text[[1L]]
      keys <- if (!is.na(first) && identical(first, text[[length(text)]]) &&
                  isTRUE(all(text == first))) first else unique(text)
      if (length(keys) < length(text) / 2L) {
        dirty <- grep(edge, keys, perl = TRUE)
        if (!length(dirty)) return(text)
        if (length(dirty) == length(keys)) {
          trimmed <- gsub(trim, "", keys, perl = TRUE)
        } else {
          trimmed <- keys
          trimmed[dirty] <- gsub(trim, "", keys[dirty], perl = TRUE)
        }
        return(if (length(keys) == 1L) rep.int(trimmed, length(text)) else
          trimmed[match(text, keys)])
      }
    }
    if (!any(grepl(edge, probe, perl = TRUE))) {
      rows <- grep(edge, text, perl = TRUE)
      if (!length(rows)) return(text)
      if (length(rows) < length(text) / 2L) {
        text[rows] <- gsub(trim, "", text[rows], perl = TRUE)
        return(text)
      }
    }
  }
  gsub(trim, "", text, perl = TRUE)
}

#' @noRd
.pvalue_decimal_parts <- function(text) {
  n <- length(text)
  positions <- if (n && (n < 1024L ||
      sum(grepl("[eE]", text[seq.int(1L, n, length.out = 64L)], useBytes = TRUE)) >= 8L)) {
    regexpr("[eE]", text, useBytes = TRUE)
  }
  if (n == 1L && isTRUE(positions[[1L]] < 0L)) return(list(mantissa = text, exponent = 0))
  first <- if (!is.null(positions)) min(positions)
  if (isTRUE(first > 0L) && is.vector(text, mode = "character")) {
    if (positions[[1L]] == first && positions[[n]] == first && first == max(positions)) positions <- first
    exponent <- substring(text, positions + 1L)
    first_exponent <- exponent[[1L]]
    power <- if (n > 1L && identical(first_exponent, exponent[[n]]) && all(exponent == first_exponent)) {
      rep.int(as.numeric(first_exponent), n)
    } else as.numeric(exponent)
    return(list(mantissa = substring(text, 1L, positions - 1L), exponent = power))
  }
  mantissa <- text
  scientific <- if (is.null(positions)) grep("[eE]", text, useBytes = TRUE) else which(positions > 0L)
  if (length(scientific)) {
    all_scientific <- length(scientific) == n
    tokens <- if (all_scientific) text else text[scientific]
    at <- if (is.null(positions)) regexpr("[eE]", tokens, useBytes = TRUE) else
      if (all_scientific) positions else positions[scientific]
    if (all_scientific && all(names(attributes(text)) %in% "names")) {
      exponent <- substring(tokens, at + 1L)
      power <- if (n > 1L && identical(exponent[[1L]], exponent[[n]]) &&
                   all(exponent == exponent[[1L]])) {
        rep.int(as.numeric(exponent[[1L]]), n)
      } else as.numeric(exponent)
      return(list(mantissa = substring(tokens, 1L, at - 1L), exponent = power))
    }
    exponent <- numeric(n)
    mantissa[scientific] <- substring(tokens, 1L, at - 1L)
    suffix <- substring(tokens, at + 1L)
    exponent[scientific] <- if (length(suffix) > 1L &&
      identical(suffix[[1L]], suffix[[length(suffix)]]) && all(suffix == suffix[[1L]])) {
      as.numeric(suffix[[1L]])
    } else as.numeric(suffix)
  } else exponent <- numeric(n)
  list(mantissa = mantissa, exponent = exponent)
}

#' @noRd
.parse_decimal_tokens <- function(text) {
  value <- as.numeric(text)
  if (!anyNA(value)) return(value)
  at <- which(is.nan(value))
  if (!length(at)) return(value)
  endpoint <- if (length(at) == length(text)) text else text[at]
  if (anyNA(endpoint)) {
    keep <- !is.na(endpoint)
    at <- at[keep]
    endpoint <- endpoint[keep]
  }
  if (!length(at)) return(value)
  parts <- .pvalue_decimal_parts(endpoint)
  mantissa <- parts$mantissa
  exponent <- parts$exponent
  decimals <- nchar(sub("^[^.]*[.]?", "", mantissa))
  coefficient <- sub("^0+", "", gsub("[.+-]", "", mantissa))
  power <- exponent - decimals + nchar(coefficient) - 1L
  negative <- startsWith(mantissa, "-")
  finite <- which(is.finite(power) & nzchar(coefficient))
  complete <- length(finite) == length(power)
  if (!complete) restored <- ifelse(power < 0, 0, Inf) * ifelse(negative, -1, 1)
  if (length(finite)) {
    significant <- substr(if (complete) coefficient else coefficient[finite], 1L, 32L)
    sign <- if (complete) negative else negative[finite]
    scale <- if (complete) power else power[finite]
    normalized <- paste0(ifelse(sign, "-", ""),
      substr(significant, 1L, 1L), ".", substring(significant, 2L),
      "e", format(scale, scientific = FALSE, trim = TRUE))
    if (complete) restored <- as.numeric(normalized) else restored[finite] <- as.numeric(normalized)
  }
  if (!complete) restored[coefficient == ""] <- 0
  if (length(at) == length(value)) return(unname(restored))
  value[at] <- restored
  value
}

#' @noRd
.validate_signif_map <- function(map) {
  valid_storage <- is.numeric(map) && !is.object(map) && is.null(dim(map))
  if (valid_storage && !length(map)) return(invisible(NULL))
  valid_names <- !is.null(names(map)) && !anyNA(names(map))
  if (valid_storage && valid_names && isTRUE(
    if (length(map) == 1L) map[[1L]] >= 0 && map[[1L]] <= 1 else min(map) >= 0 && max(map) <= 1
  )) {
    return(invisible(NULL))
  }
  cli::cli_abort("{.arg map_signif} must be a named numeric vector with finite thresholds between 0 and 1 and non-missing names.")
}
