# =============================================================================
# stat_ci.R -- Format confidence intervals and mean (SD)
# =============================================================================

#' Format Confidence Intervals or Mean (SD)
#'
#' Build CI strings from numeric vectors, or reformat existing CI strings
#' with different brackets and separators. Automatically detects
#' CI mode (3 vectors) or SD mode (2 vectors) for numeric input.
#'
#' @param x Numeric vector (estimate/mean) or character vector (CI strings to
#'   reformat). Whitespace, including non-breaking spaces, is ignored around
#'   brackets and separators and at either end of the string. Trailing stars
#'   and a terminal period are ignored; other text after a parsed interval
#'   is dropped with a warning. Missing and
#'   whitespace-only strings pass through unchanged without a warning.
#' @param y Numeric vector: lower CI bound (CI mode) or SD (SD mode).
#'   Ignored when \code{x} is character.
#'   Numeric inputs must be one-dimensional; integer64, date, date-time and
#'   time-span storage are rejected instead of formatting their internal codes.
#' @param z Numeric vector (optional): upper CI bound. If provided, CI mode
#'   is used; otherwise SD mode. Ignored when \code{x} is character.
#' @param digits A single integer from 0 to 8190, giving the number of decimal
#'   places (default: 2 for CI, 1 for SD). For character input, default is
#'   auto-detected from the string. Each formatted number must fit within
#'   \code{sprintf()}'s 8192-byte limit, including its integer part and sign.
#' @param bracket Character, bracket type: \code{"("} (default) or \code{"["}.
#' @param sep Character, separator between CI bounds (default: en dash).
#'   Only used in CI mode. Common choices: \code{"\u2013"}, \code{", "}, \code{" to "}.
#'
#' @return Character vector of formatted strings. Empty input returns
#'   \code{character(0)}. In numeric modes, a missing component (including
#'   \code{NaN} and SPSS user-missing codes) makes the whole string
#'   \code{NA_character_}. Entirely missing logical vectors are accepted.
#'   Output names are taken from \code{x}. Rounded zeros are displayed without
#'   a minus sign; other rounding follows \code{sprintf()}.
#'
#' @examples
#' # --- Numeric: CI mode (3 arguments) ---
#' stat_ci(1.23, 0.95, 1.51)
#' # "1.23 (0.95\u20131.51)"
#'
#' stat_ci(1.23, 0.95, 1.51, bracket = "[", sep = " to ")
#' # "1.23 [0.95 to 1.51]"
#'
#' # --- Numeric: SD mode (2 arguments) ---
#' stat_ci(1.23, 0.15)
#' # "1.2(0.1)"
#'
#' # --- Character: reformat CI strings ---
#' stat_ci("1.23 (0.95, 1.59)", bracket = "[", sep = "\u2013")
#' # "1.23 [0.95\u20131.59]"
#'
#' stat_ci("1.23 [0.95\u20131.59]", sep = " to ", bracket = "(")
#' # "1.23 (0.95 to 1.59)"
#'
#' # Whitespace pasted from manuscripts
#' stat_ci("\u00a01.23 ( 0.95, 1.59 )\u00a0")
#'
#' # --- In mutate() ---
#' # df %>% mutate(ci = stat_ci(est, ci_low, ci_high))
#' # df %>% mutate(ci_new = stat_ci(ci_old, bracket = "["))
#'
#' @export
#' @family stat formatting
stat_ci <- function(x, y = NULL, z = NULL,
                   digits = NULL,
                   bracket = c("(", "["),
                   sep = c("\u2013", ", ", " to ")) {
  bracket <- match.arg(bracket)
  sep <- match.arg(sep)
  bp <- if (bracket == "(") c("(", ")") else c("[", "]")
  input_names <- names(x)

  if (!is.null(digits)) {
    if (!is.numeric(digits) || is.object(digits) || !is.null(dim(digits)) ||
        length(digits) != 1L || !is.finite(digits) || digits < 0 ||
        digits %% 1 != 0 || digits > 8190L) {
      cli::cli_abort("{.arg digits} must be a single integer between 0 and 8190.")
    }
    digits <- as.integer(digits)
  }
  .check_precision <- function(d, ...) {
    largest <- if (length(d) == 1L) d else max(-Inf, d)
    smallest <- if (length(d) == 1L) largest else if (length(d)) min(d) else Inf
    if (is.na(largest) || smallest < 0 || largest > 8190L) {
      cli::cli_abort("The detected {.arg digits} must be between 0 and 8190.")
    }
    if (largest > 7881L) {
      if (smallest == largest && length(d) > 1L) d <- d[[1L]]
      wide <- if (length(d) > 1L && smallest <= 7881L) which(d > 7881L)
      checked <- list()
      for (values in list(...)) {
        if (!is.object(values)) {
          if (length(checked) && any(vapply(checked, rlang::is_reference, logical(1L), y = values))) next
          checked[[length(checked) + 1L]] <- values
        }
        bounds <- if (length(d) == 1L && length(values) >= 128L &&
                      !is.object(values) && is.numeric(values) && !is.complex(values)) {
          c(min(Inf, values, na.rm = TRUE), max(-Inf, values, na.rm = TRUE))
        }
        if (length(bounds) && all(is.finite(bounds)) && (d < 8190L || bounds[[1L]] != 0)) {
          widths <- nchar(sprintf("%.0f", trunc(bounds)))
          precision <- d
        } else {
          at <- if (is.null(wide)) which(is.finite(values)) else wide[is.finite(values[wide])]
          if (!length(at)) next
          widths <- nchar(sprintf("%.0f", trunc(values[at])))
          precision <- if (length(d) == 1L) d else d[at]
        }
        too_wide <- if (length(precision) == 1L) max(widths) > 8191L - precision else
          any(widths + 1L + precision > 8192L)
        if (too_wide) {
          cli::cli_abort("{.arg digits} exceeds the 8192-byte limit for a formatted number.")
        }
      }
    }
    smallest == largest
  }
  .observed <- function(...) {
    inputs <- list(...)
    if (length(inputs[[1L]]) >= 1024L) {
      keep <- rep.int(TRUE, length(inputs))
      for (i in seq_along(inputs)[-1L]) {
        value <- inputs[[i]]
        if (!is.object(value)) {
          keep[[i]] <- if (i == 2L) !rlang::is_reference(inputs[[1L]], value) else
            !(rlang::is_reference(inputs[[1L]], value) || rlang::is_reference(inputs[[2L]], value))
        }
      }
      if (!all(keep)) inputs <- inputs[keep]
    }
    incomplete <- if (length(inputs) == 1L && !is.object(inputs[[1L]])) {
      is.na(inputs[[1L]][[length(inputs[[1L]])]]) || anyNA(inputs[[1L]])
    } else vapply(inputs, function(x) {
      is.object(x) || (length(x) >= 1024L && (is.na(x[[1L]]) || is.na(x[[length(x)]]))) || anyNA(x)
    }, logical(1L))
    if (!any(incomplete)) return(TRUE)
    incomplete_inputs <- if (all(incomplete)) inputs else inputs[incomplete]
    if (length(inputs[[1L]]) >= 1024L &&
        (length(inputs) == 1L || !any(vapply(inputs, is.object, logical(1)))) &&
        any(vapply(incomplete_inputs, function(x) {
          !is.complex(x) && is.na(x[[1L]]) && is.na(x[[length(x)]]) &&
            is.na(x[[length(x) %/% 2L]]) && min(Inf, x, na.rm = TRUE) == Inf &&
            (is.integer(x) || max(-Inf, x, na.rm = TRUE) == -Inf)
        }, logical(1)))) return(FALSE)
    first <- incomplete_inputs[[1L]]
    missing <- is.na(first)
    if (length(incomplete_inputs) > 1L) for (i in seq.int(2L, length(incomplete_inputs))) {
      values <- incomplete_inputs[[i]]
      if (!is.object(values) && (rlang::is_reference(values, first) ||
          (isTRUE(missing[[1L]]) && isTRUE(missing[[length(missing)]]) && all(missing)))) next
      missing <- missing | is.na(values)
    }
    if (length(missing) && !is.object(missing) && isTRUE(missing[[1L]]) &&
        isTRUE(missing[[length(missing)]]) &&
        (length(missing) < 1024L || isTRUE(missing[[length(missing) %/% 2L]])) &&
        all(missing)) FALSE else !missing
  }
  .drop_signed_zero <- function(text) {
    pattern <- "-0(?=(?:\\.0+)?(?:[^0-9.]|$))"
    # Uniform %f fields have exactly d decimal places, so the token is complete.
    literal <- length(text) >= 128L && length(d) == 1L && d <= 32L &&
      (d == 0L || Sys.localeconv()[["decimal_point"]] == ".")
    token <- if (literal && d > 0L) paste0("-0.", strrep("0", d)) else "-0"
    hit <- grep(token, text, fixed = TRUE)
    if (length(hit)) {
      candidates <- if (length(hit) == length(text)) text else text[hit]
      if (literal) {
        clean <- gsub(token, substring(token, 2L), candidates, fixed = TRUE)
        if (length(hit) == length(text)) return(clean)
        text[hit] <- clean
        return(text)
      }
      if (length(hit) == 1L) {
        clean <- gsub(pattern, "0", candidates, perl = TRUE)
        if (length(text) == 1L) return(clean)
        text[hit] <- clean
        return(text)
      }
      matches <- grep(pattern, candidates, perl = TRUE)
      if (!length(matches)) return(text)
      if (length(matches) == length(hit)) {
        clean <- gsub(pattern, "0", candidates, perl = TRUE)
        if (length(hit) == length(text)) return(clean)
        text[hit] <- clean
      } else {
        at <- if (length(hit) == length(text)) matches else hit[matches]
        text[at] <- gsub(pattern, "0", candidates[matches], perl = TRUE)
      }
    }
    text
  }
  .format_values <- function(fmt, ...) {
    if (length(..1) <= 1024L) return(.drop_signed_zero(sprintf(fmt, ...)))
    args <- list(...)
    reduced <- FALSE
    lens <- lengths(args)
    n <- max(lens, 0L)
    equal_lengths <- all(lens == n)
    if ((equal_lengths || all(lens %in% c(1L, n))) &&
        !any(vapply(args, is.object, logical(1)))) {
      varying <- if (equal_lengths) seq_along(args) else which(lens == n)
      fields <- if (length(varying) == length(args)) args else args[varying]
      constant <- vapply(fields, function(x) {
        is.numeric(x) && isTRUE(x[[1L]] == x[[n]]) &&
          isTRUE(x[[n %/% 2L]] == x[[1L]]) &&
          isTRUE(min(x) == x[[1L]] && max(x) == x[[1L]])
      }, logical(1L))
      if (all(constant)) {
        if (length(varying) == length(args)) args <- lapply(fields, `[[`, 1L) else
          args[varying] <- lapply(fields, `[`, 1L)
        text <- do.call(sprintf, c(list(fmt), args))
        if (!all(vapply(args, is.integer, logical(1L)))) text <- .drop_signed_zero(text)
        return(rep.int(text, n))
      }
      distinct_rows <- FALSE
      changing <- if (any(constant)) varying[!constant] else varying
      probes <- if (length(changing) == length(args)) args else args[changing]
      for (x in probes) {
        if (is.numeric(x) && ((isTRUE(x[[1L]] < x[[length(x)]]) &&
                               isFALSE(is.unsorted(x, strictly = TRUE))) ||
            (isTRUE(x[[1L]] > x[[length(x)]]) &&
             isFALSE(is.unsorted(-x[seq.int(1L, length(x), length.out = 32L)],
                                 strictly = TRUE)) &&
             isFALSE(is.unsorted(-x, strictly = TRUE))))) {
          distinct_rows <- TRUE
          break
        }
      }
      if (!distinct_rows) {
        if (length(changing) != length(varying)) {
          fixed <- varying[constant]
          args[fixed] <- lapply(args[fixed], `[[`, 1L)
          reduced <- TRUE
          varying <- changing
        }
        key_args <- probes
        if (length(key_args) > 1L) {
          keep <- rep.int(TRUE, length(key_args))
          for (i in seq_along(key_args)[-1L]) {
            keep[[i]] <- if (i == 2L) !rlang::is_reference(key_args[[1L]], key_args[[2L]]) else
              if (i == 3L) !(rlang::is_reference(key_args[[1L]], key_args[[3L]]) ||
                             (keep[[2L]] && rlang::is_reference(key_args[[2L]], key_args[[3L]]))) else
              !any(vapply(key_args[seq_len(i - 1L)], rlang::is_reference,
                          logical(1L), y = key_args[[i]]))
          }
          if (!all(keep)) key_args <- key_args[keep]
        }
        one_field <- length(key_args) == 1L
        at <- seq.int(1L, n, length.out = 1024L)
        if (one_field) {
          probe <- key_args[[1L]][at]
        } else {
          names(key_args) <- paste0("v", seq_along(key_args))
          probe <- vctrs::new_data_frame(lapply(key_args, `[`, at))
        }
        probe_ids <- vctrs::vec_group_id(probe)
        if (attr(probe_ids, "n") < length(probe_ids) / 2) {
          keys <- if (one_field) key_args[[1L]] else vctrs::new_data_frame(key_args)
          adjacent <- seq.int(1L, n - 1L, length.out = 32L)
          following <- adjacent + 1L
          same <- if (one_field) {
            keys[adjacent] == keys[following]
          } else if (length(key_args) == 2L) {
            key_args[[1L]][adjacent] == key_args[[1L]][following] &
              key_args[[2L]][adjacent] == key_args[[2L]][following]
          } else Reduce(`&`, lapply(key_args, function(value) value[adjacent] == value[following]))
          if (sum(same, na.rm = TRUE) >= 24L && "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
            sizes <- getExportedValue("vctrs", "vec_run_sizes")(keys)
            if (length(sizes) < n / 4L) {
              first <- cumsum(sizes)
              if (length(varying) == length(args)) args <- lapply(args, `[`, first) else
                args[varying] <- lapply(args[varying], `[`, first)
              return(rep.int(.drop_signed_zero(do.call(sprintf, c(list(fmt), args))), sizes))
            }
          }
          ids <- vctrs::vec_group_id(keys)
          count <- attr(ids, "n")
          if (count < n / 2) {
            first <- if (count == 1L) 1L else if (count == 2L) c(1L, match(2L, ids)) else
              which(!duplicated(ids, nmax = count))
            if (length(varying) == length(args)) args <- lapply(args, `[`, first) else
              args[varying] <- lapply(args[varying], `[`, first)
            text <- .drop_signed_zero(do.call(sprintf, c(list(fmt), args)))
            return(if (count == 1L) rep.int(text, n) else text[ids])
          }
        }
      }
    }
    if (length(args) <= 3L && !is.object(args[[1L]]) &&
        rlang::is_reference(args[[1L]], args[[2L]]) &&
        (length(args) == 2L || rlang::is_reference(args[[1L]], args[[3L]]))) {
      value <- args[[1L]]
      label <- if (is.integer(value) && d <= 32L &&
                   (d == 0L || Sys.localeconv()[["decimal_point"]] == ".")) {
        if (d) paste0(value, ".", strrep("0", d)) else as.character(value)
      } else sprintf("%.*f", d, value)
      if (!is.integer(value) && !isTRUE((value[[1L]] > 0 && min(value) > 0) ||
          (value[[1L]] <= -1 && max(value) <= -1))) label <- .drop_signed_zero(label)
      if (length(args) == 2L) return(paste0(label, bp[1], label, bp[2]))
      return(paste0(label, " ", bp[1], label, sep, label, bp[2]))
    }
    if (length(args) <= 3L && d <= 32L &&
        all(vapply(args, function(x) is.integer(x) && !is.object(x), logical(1L))) &&
        (d == 0L || Sys.localeconv()[["decimal_point"]] == ".")) {
      suffix <- if (d) paste0(".", strrep("0", d)) else ""
      end <- paste0(suffix, bp[2])
      if (length(args) == 2L) {
        return(paste0(args[[1L]], paste0(suffix, bp[1]), args[[2L]], end))
      }
      return(paste0(args[[1L]], paste0(suffix, " ", bp[1]), args[[2L]],
                    paste0(suffix, sep), args[[3L]], end))
    }
    text <- if (reduced) do.call(sprintf, c(list(fmt), args)) else sprintf(fmt, ...)
    if (all(vapply(args, function(x) {
      is.character(x) || (!is.object(x) && is.numeric(x) &&
                            (is.integer(x) || isTRUE((x[[1L]] > 0 && min(x) > 0) ||
                              (x[[1L]] <= -1 && max(x) <= -1))))
    }, logical(1)))) return(text)
    .drop_signed_zero(text)
  }
  if (!is.null(dim(x))) cli::cli_abort("{.arg x} must be a vector, not a matrix or array.")
  if (!is.character(x)) {
    inputs <- list(x = x, y = y, z = z)
    for (arg in names(inputs)) {
      value <- inputs[[arg]]
      if (!is.null(dim(value))) {
        cli::cli_abort("{.arg {arg}} must be a vector, not a matrix or array.")
      }
      if (is.complex(value)) cli::cli_abort("{.arg {arg}} must contain real numeric values.")
      if (is.object(value) || isS4(value)) {
        if (inherits(value, c("integer64", "Date", "POSIXt", "difftime",
                              "Duration", "Period", "Interval"))) {
          cli::cli_abort("{.arg {arg}} must use ordinary numeric values, not integer64, date, date-time, or time-span storage.")
        }
        if (inherits(value, "haven_labelled")) loadNamespace("labelled")
      }
      if (is.logical(value)) {
        all_missing <- if (!is.object(value) && length(value) >= 1024L) {
          is.na(value[[1L]]) && is.na(value[[length(value)]]) &&
            is.na(value[[length(value) %/% 2L]]) && .count_missing_values(value) == length(value)
        } else all(is.na(value))
        if (all_missing) inputs[[arg]] <- as.double(value)
      }
    }
    x <- inputs[["x"]]
    y <- inputs[["y"]]
    z <- inputs[["z"]]
  }

  # --- Character input: reformat CI strings ---
  if (is.character(x)) {
    if (!length(x)) return(stats::setNames(character(), input_names))
    parsed <- .ci_extract(x, need_unit = FALSE, need_style = FALSE,
                          need_digits = is.null(digits))
    est <- parsed$estimate
    lo  <- parsed$lower
    hi  <- parsed$upper
    d   <- digits %||% parsed$digits
    valid <- parsed$valid
    if ((is.null(digits) || d > 7881L) && .check_precision(d, est, lo, hi) &&
        length(d) > 1L) d <- d[[1L]]

    # Warn about unparseable elements
    complete <- all(valid)
    if (!complete) {
      any_valid <- any(valid)
      n_fail <- .ci_unparsed_count(if (any_valid) x[!valid] else x)
      if (n_fail > 0L) {
        cli::cli_warn("{n_fail} element{?s} could not be parsed as CI string{?s} and {?was/were} returned as-is.")
      }
    }
    if (!complete && !any_valid) return(x)
    n_tail <- sum(parsed$trailing)
    if (n_tail > 0L) {
      cli::cli_warn("{n_tail} element{?s} had trailing text after the closing bracket, which was dropped.")
    }

    # Format mixed precisions in one vectorized call.
    if (!complete) {
      if (length(valid) >= 1024L && !is.object(x)) valid <- which(valid)
      if (length(d) > 1L) {
        d <- d[valid]
        if (length(d) > 1L && min(d) == max(d)) d <- d[[1L]]
      }
      estimate <- est[valid]
      lower <- if (rlang::is_reference(lo, est)) estimate else lo[valid]
      hi <- if (rlang::is_reference(hi, est)) estimate else
        if (rlang::is_reference(hi, lo)) lower else hi[valid]
      est <- estimate
      lo <- lower
    }
    if (length(d) == 1L) {
      fmt <- sprintf("%%.%df %s%%.%df%s%%.%df%s", d, bp[1], d, sep, d, bp[2])
      formatted <- .format_values(fmt, est, lo, hi)
    } else {
      formatted <- .format_values("%.*f %s%.*f%s%.*f%s", d, est, bp[1], d, lo, sep, d, hi, bp[2])
    }
    if (complete) out <- formatted else {
      out <- x
      out[valid] <- formatted
    }
    names(out) <- input_names
    return(out)
  }

  # --- Numeric: CI mode (3 args) ---
  if (!is.null(z)) {
    if (!is.numeric(x) || !is.numeric(y) || !is.numeric(z)) {
      cli::cli_abort("All inputs must be numeric.")
    }
    n <- length(x)
    if (length(y) != n || length(z) != n) {
      cli::cli_abort("All vectors must have the same length.")
    }
    if (!n && !is.object(x) && !is.object(y) && !is.object(z)) {
      return(stats::setNames(character(), input_names))
    }
    d <- digits %||% 2L
    observed <- .observed(x, y, z)
    if (n && !any(observed)) return(stats::setNames(rep.int(NA_character_, n), input_names))
    fmt <- sprintf("%%.%df %s%%.%df%s%%.%df%s", d, bp[1], d, sep, d, bp[2])
    if (all(observed)) {
      if (d > 7881L) .check_precision(d, x, y, z)
      out <- .format_values(fmt, x, y, z)
    } else {
    if (n >= 1024L && !is.object(x) && !is.object(y) && !is.object(z)) {
      observed <- which(observed)
    }
      estimate <- x[observed]
      lower <- if (!is.object(y) && rlang::is_reference(y, x)) estimate else y[observed]
      upper <- if (!is.object(z) && rlang::is_reference(z, x)) estimate else
        if (!is.object(z) && rlang::is_reference(z, y)) lower else z[observed]
      if (d > 7881L) .check_precision(d, estimate, lower, upper)
      out <- rep(NA_character_, n)
      out[observed] <- .format_values(fmt, estimate, lower, upper)
    }
    names(out) <- input_names
    return(out)
  }

  # --- Numeric: SD mode (2 args) ---
  if (is.null(y)) cli::cli_abort("At least 2 arguments required for numeric input.")
  if (!is.numeric(x) || !is.numeric(y)) {
    cli::cli_abort("All inputs must be numeric.")
  }
  if (length(x) != length(y)) {
    cli::cli_abort("All vectors must have the same length.")
  }
  if (!length(x) && !is.object(x) && !is.object(y)) {
    return(stats::setNames(character(), input_names))
  }
  d <- digits %||% 1L
  observed <- .observed(x, y)
  if (length(x) && !any(observed)) {
    return(stats::setNames(rep.int(NA_character_, length(x)), input_names))
  }
  fmt <- sprintf("%%.%df%s%%.%df%s", d, bp[1], d, bp[2])
  if (all(observed)) {
    if (d > 7881L) .check_precision(d, x, y)
    out <- .format_values(fmt, x, y)
  } else {
    if (length(x) >= 1024L && !is.object(x) && !is.object(y)) observed <- which(observed)
    centre <- x[observed]
    spread <- if (!is.object(y) && rlang::is_reference(y, x)) centre else y[observed]
    if (d > 7881L) .check_precision(d, centre, spread)
    out <- rep(NA_character_, length(x))
    out[observed] <- .format_values(fmt, centre, spread)
  }
  names(out) <- input_names
  out
}
