# =============================================================================
# stat_ci_parse.R -- Parse CI strings, derive p-values, re-level intervals
# =============================================================================
#
# Architecture (2 layers):
#
#   L1  stat_ci_parse(x, output, level, exp, digits, ...)   -- public API
#         |   output = ci | p | ci_p | ci_star | p_star
#         +-- L2  .ci_extract()   "est (lo, hi)" -> estimate + bounds +
#                                 rounding unit of each printed number
#         +-- L2  .ci_scale()     ratio (log) or difference scale per element;
#                                 flags invalid, undecidable and asymmetric
#                                 intervals
# =============================================================================

#' Parse Confidence Interval Strings
#'
#' Extract components from CI strings like \code{"1.23 (0.95, 1.59)"},
#' compute p-values, adjust confidence levels, and optionally add stars.
#'
#' @param x Character vector of CI strings (e.g. \code{"1.23 (0.95, 1.59)"}).
#'   Brackets \code{()} or \code{[]}; separators \code{,} \code{;}
#'   \code{-} \code{~} en/em dash or \code{to}; numbers may carry a sign or
#'   an exponent. Full-width punctuation, the Unicode minus and an en or em
#'   dash written as a minus sign before a number are accepted.
#'   Whitespace, including non-breaking spaces, is allowed around brackets
#'   and separators and at either end of the string.
#'   Trailing stars are ignored, other trailing text is dropped with a
#'   warning, and \code{NA} / whitespace-only strings pass through silently.
#' @param output What to return:
#'   \describe{
#'     \item{\code{"ci"}}{(default) CI string (adjusted if \code{level} is set).}
#'     \item{\code{"p"}}{Numeric p-value vector.}
#'     \item{\code{"ci_p"}}{CI string with p-value appended.}
#'     \item{\code{"ci_star"}}{CI string with significance stars.}
#'     \item{\code{"p_star"}}{Formatted p-value with stars.}
#'   }
#' @param level Target confidence level for CI adjustment (e.g. \code{0.90}).
#'   Default \code{NULL} keeps original 95\% CI.
#' @param exp Scale of the interval: \code{TRUE} for ratios (HR, OR, RR;
#'   null = 1, normal approximation on the log scale), \code{FALSE} for
#'   differences (null = 0), or \code{"auto"} (default) to infer it. Set it
#'   explicitly whenever the effect measure is known. See Details.
#' @param digits A single finite integer from 0 to 8190, giving the decimal
#'   places for output. Default: the most decimals among the estimate and its
#'   bounds, so \code{output = "ci"}
#'   without \code{level} does not round the input; at least one with
#'   \code{level}. Detected precision has the same upper limit. Each formatted
#'   number must also fit within \code{sprintf()}'s 8192-byte limit, including
#'   the sign, integer part and decimal point; otherwise an error is raised.
#' @param map_signif Named numeric vector for star thresholds.
#'   Default: \code{c("***" = 0.001, "**" = 0.01, "*" = 0.05)}.
#'   Thresholds must be finite, non-missing values between 0 and 1, with
#'   non-missing names. Empty symbols are allowed; an empty numeric vector
#'   disables stars. For repeated thresholds, the first symbol is used.
#'   Only used when \code{output} is \code{"ci_star"} or \code{"p_star"}.
#'
#' @details
#' The input is read as a 95\% CI and the p-value is backed out with the
#' normal approximation of Altman & Bland (BMJ 2011;343:d2304):
#' \eqn{SE = (hi - lo) / (2 \times 1.96)} on the working scale. An interval
#' at another level (e.g. a 90\% CI) is still read as 95\% and gives a wrong
#' p-value; convert it first.
#' Log-scale comparisons use stable log ratios to avoid intermediate products
#' overflowing or underflowing for finite positive inputs.
#' Raw-scale comparisons and interval widths avoid intermediate overflow
#' for extreme finite values by rescaling before subtraction when needed.
#' If a difference-scale SE exceeds floating-point range, calculations use
#' rescaled values while retaining the same normal approximation.
#'
#' \strong{\code{exp = "auto"}.} An interval symmetric on the log scale is a
#' ratio, and one symmetric on the raw scale is a difference; bounds
#' \eqn{\le 0} rule out a ratio. The comparison allows for the rounding of
#' the printed digits, so a narrow interval such as \code{"0.98 (0.95, 1.01)"}
#' fits both scales. Such an interval takes the scale of the intervals in
#' \code{x} that can be decided, provided they all agree. Otherwise it is
#' treated as a ratio, with a warning.
#'
#' \strong{Asymmetric intervals.} An interval that stays clearly asymmetric
#' on its scale gets a warning (exact, profile-likelihood or bootstrap
#' intervals, or a typo). The threshold is \eqn{|hi + lo - 2 est| / (hi - lo)
#' > 0.2} after allowing for rounding. Its SE comes from the half of the
#' interval facing the null, so \code{p < 0.05} exactly when the interval
#' excludes the null. \code{level} rescales each half separately, so
#' \code{level = 0.95} returns the interval unchanged.
#'
#' \strong{Invalid intervals.} If the estimate lies outside its bounds, the
#' width is zero, or a bound is \eqn{\le 0} under \code{exp = TRUE}, the
#' string is returned as-is and its p-value is \code{NA}, with a warning.
#'
#' With \code{level}, the p-value is read off the re-levelled interval as if
#' it were a 95\% CI. Its stars therefore agree with the interval shown and
#' are not the p-value of the original test.
#'
#' @return Character vector (for ci/ci_p/ci_star/p_star) or numeric vector
#'   (for p), with the names of \code{x}, including for empty vectors.
#'
#' @examples
#' # Basic: return CI as-is
#' stat_ci_parse("1.23 (0.95, 1.59)")
#'
#' # Whitespace pasted from manuscripts
#' stat_ci_parse("\u00a01.23 ( 0.95, 1.59 )\u00a0", exp = TRUE)
#'
#' # Extract p-value
#' stat_ci_parse("2.45 (1.20, 4.80)", output = "p")
#'
#' # CI with stars
#' stat_ci_parse(c("2.45 (1.20, 4.80)", "1.23 (0.95, 1.59)"), output = "ci_star")
#'
#' # CI with p-value
#' stat_ci_parse("2.45 (1.20, 4.80)", output = "ci_p")
#'
#' # Adjust confidence level
#' stat_ci_parse("1.23 (0.95, 1.59)", level = 0.90)
#'
#' # In mutate()
#' # df %>% mutate(p = stat_ci_parse(hr_ci, output = "p"))
#' # df %>% mutate(hr_star = stat_ci_parse(hr_ci, output = "ci_star"))
#'
#' @export
#' @family stat formatting
stat_ci_parse <- function(x,
                     output = c("ci", "p", "ci_p", "ci_star", "p_star"),
                     level = NULL,
                     exp = "auto",
                     digits = NULL,
                     map_signif = c("***" = 0.001, "**" = 0.01, "*" = 0.05)) {

  output <- match.arg(output)
  if (!is.character(x)) cli::cli_abort("{.arg x} must be a character vector.")
  if (!is.null(dim(x))) cli::cli_abort("{.arg x} must be a vector without dimensions.")
  if (!is.null(dim(exp)) || !(identical(exp, "auto") || isTRUE(exp) || isFALSE(exp))) {
    cli::cli_abort("{.arg exp} must be {.val auto}, {.code TRUE} or {.code FALSE}.")
  }
  if (!is.null(level) && !(is.numeric(level) && !is.object(level) &&
                           is.null(dim(level)) && length(level) == 1L &&
                           !is.na(level) && level > 0 && level < 1)) {
    cli::cli_abort("{.arg level} must be a single number between 0 and 1.")
  }
  if (!is.null(digits) && !(is.numeric(digits) && !is.object(digits) &&
                            is.null(dim(digits)) && length(digits) == 1L &&
                            is.finite(digits) && digits >= 0 &&
                            digits <= 8190L && digits == round(digits))) {
    cli::cli_abort("{.arg digits} must be a single integer between 0 and 8190.")
  }
  if (output %in% c("ci_star", "p_star")) .validate_signif_map(map_signif)
  if (!length(x)) {
    out <- if (output == "p") numeric(0) else character(0)
    names(out) <- names(x)
    return(out)
  }

  # --- Parse CI strings ---
  probability_only <- output %in% c("p", "p_star")
  parsed <- .ci_extract(x, need_style = !probability_only,
                        need_digits = is.null(digits))
  est <- parsed$estimate
  lo  <- parsed$lower
  hi  <- parsed$upper
  d   <- if (is.null(digits)) parsed$digits else as.integer(digits)
  valid <- parsed$valid

  all_valid <- all(valid)
  any_valid <- all_valid || any(valid)
  # Warn about unparseable elements (NA and "" pass through silently)
  if (!all_valid) {
    n_fail <- .ci_unparsed_count(if (any_valid) x[!valid] else x)
    if (n_fail > 0L) {
      cli::cli_warn("{n_fail} element{?s} could not be parsed as CI string{?s} and {?was/were} returned as-is.")
    }
  }
  n_tail <- sum(parsed$trailing)
  if (n_tail > 0L) {
    cli::cli_warn("{n_tail} element{?s} had trailing text after the closing bracket, which was dropped.")
  }

  if (any_valid) {
    # --- Scale of each interval (ratio -> log scale, null = 0 there) ---
    scale <- .ci_scale(est, lo, hi, parsed$unit, exp, valid)
    is_exp <- scale$is_exp
    asym <- scale$asymmetric
    n_bad <- sum(scale$invalid)
    if (n_bad > 0L) {
      valid <- if (all_valid) !scale$invalid else valid & !scale$invalid
      all_valid <- FALSE
      any_valid <- any(valid)
      cli::cli_warn("{n_bad} interval{?s} {?is/are} invalid (estimate outside the bounds, zero width, or a bound <= 0 under {.code exp = TRUE}) and {?was/were} returned as-is.")
    }
    n_amb <- sum(scale$ambiguous)
    if (n_amb > 0L) {
      cli::cli_warn("{n_amb} interval{?s} did not reveal {?its/their} scale from the printed digits and {?was/were} treated as ratio{?s} ({.code exp = TRUE}); set {.arg exp} explicitly.")
    }
    n_asym <- sum(asym)
    if (n_asym > 0L) {
      cli::cli_warn("{n_asym} interval{?s} {?is/are} not symmetric on {?its/their} scale; p uses the half facing the null and {.arg level} rescales each half.")
    }
  }

  if (!any_valid) {
    out <- switch(output, p = rep(NA_real_, length(x)),
                  p_star = rep(NA_character_, length(x)), x)
    names(out) <- names(x)
    return(out)
  }

  adjust <- !is.null(level) && level != .95
  if (!probability_only && !is.null(level) && is.null(digits) &&
      !isTRUE(min(d) >= 1L)) {
    d <- if (all_valid && isTRUE(max(d) == 0)) 1L else pmax(d, 1L)
  }
  if (output != "ci" || adjust) {
    # --- Compute SE and p-value on the working scale ---
    if (probability_only && all_valid && length(est) >= 1024L &&
        isTRUE(est[[1L]] == is_exp[[1L]] && est[[length(est)]] == is_exp[[length(est)]]) &&
        isTRUE(all(est == is_exp)) && isTRUE(max(d) <= 7881L && min(d) >= 0)) {
      one <- if (output == "p") 1 else stat_pval(1, map_signif = map_signif)
      return(stats::setNames(rep.int(one, length(est)), names(x)))
    }
    z95 <- qnorm(0.975)
    e_s <- est; l_s <- lo; h_s <- hi
    tight <- integer()
    all_exp <- !identical(exp, FALSE) && all(is_exp)
    exp_rows <- if (!all_exp && !identical(exp, FALSE)) which(is_exp)
    if (all_exp || length(exp_rows)) {
      if (all_exp) {
        e_s <- log_est <- log(est)
        l_s <- log_lo <- log(lo)
        h_s <- log_hi <- log(hi)
      } else {
        e_s[exp_rows] <- log_est <- log(est[exp_rows])
        l_s[exp_rows] <- log_lo <- log(lo[exp_rows])
        h_s[exp_rows] <- log_hi <- log(hi[exp_rows])
      }
      close <- pmax.int(abs(log_lo - log_est), abs(log_hi - log_est)) <
        sqrt(.Machine$double.eps) * pmax.int(1, abs(log_est))
      tight <- if (all_exp) {
        if (isTRUE(all(close))) seq_along(est) else which(close)
      } else exp_rows[close]
    }
    all_tight <- length(tight) == length(est)
    if (length(tight)) {
      tight_est <- if (all_tight) est else est[tight]
      tight_lo <- if (all_tight) lo else lo[tight]
      tight_hi <- if (all_tight) hi else hi[tight]
      tight_lower <- log1p((tight_est - tight_lo) / tight_lo)
      tight_upper <- log1p((tight_hi - tight_est) / tight_est)
      tight_asym <- if (!n_asym) FALSE else if (all_tight) asym else asym[tight]
      tight_se <- if (any(tight_asym)) {
        centers <- if (all_tight) e_s else e_s[tight]
        facing <- if (isTRUE(min(centers) > 0)) tight_lower else
          if (isTRUE(max(centers) <= 0)) tight_upper else
            ifelse(centers > 0, tight_lower, tight_upper)
        if (all(tight_asym)) facing / z95 else
          ifelse(tight_asym, facing, (tight_lower + tight_upper) / 2) / z95
      } else (tight_lower + tight_upper) / 2 / z95
    }
    # Full width for symmetric intervals; for asymmetric ones the half facing
    # the null, so that p < 0.05 exactly when the interval excludes the null
    asymmetric_rows <- if (n_asym && n_asym < length(e_s)) which(asym)
    se_of <- function(l, h) {
      if (all_tight) return(tight_se)
      if (n_asym < length(e_s)) {
        full <- (h - l) / (2 * z95)
        wide <- if (length(full) && (!is.finite(max(full)) || !is.finite(min(full))))
          which(!is.finite(full))
        if (length(wide)) {
          lower <- l[wide]
          upper <- h[wide]
          finite <- is.finite(lower) & is.finite(upper)
          if (all(finite)) {
            full[wide] <- upper / (2 * z95) - lower / (2 * z95)
          } else if (any(finite)) {
            full[wide[finite]] <- upper[finite] / (2 * z95) - lower[finite] / (2 * z95)
          }
        }
      }
      if (n_asym) {
        if (n_asym == length(e_s)) {
          center <- e_s
          lower <- l
          upper <- h
        } else {
          center <- e_s[asymmetric_rows]
          lower <- l[asymmetric_rows]
          upper <- h[asymmetric_rows]
        }
        half <- if (isTRUE(min(center) > 0)) (center - lower) / z95 else
          if (isTRUE(max(center) <= 0)) (upper - center) / z95 else
            ifelse(center > 0, center - lower, upper - center) / z95
        wide <- if (!is.finite(max(half)) || !is.finite(min(half))) which(!is.finite(half))
        if (length(wide)) {
          wide <- wide[is.finite(center[wide]) & is.finite(lower[wide]) & is.finite(upper[wide])]
          half[wide] <- ifelse(center[wide] > 0,
            center[wide] / z95 - lower[wide] / z95, upper[wide] / z95 - center[wide] / z95)
        }
        if (n_asym == length(e_s)) full <- half else full[asymmetric_rows] <- half
      }
      if (length(tight)) full[tight] <- tight_se
      full
    }
    se <- se_of(l_s, h_s)
    work_scale <- 1
    stable_se <- all_exp || isTRUE(min(se) >= .Machine$double.xmin && is.finite(max(se)))
    unstable <- if (stable_se) FALSE else
      !is.finite(se) | (abs(se) < .Machine$double.xmin & l_s != h_s)
    needs_bounds <- adjust && (!probability_only || max(-Inf, d, na.rm = TRUE) > 7881L)
    if (adjust) {
      # Near zero, the central normal probability is linear to double precision.
      z_new <- if (level < sqrt(.Machine$double.eps)) sqrt(pi / 2) * level else
        qnorm((1 - level) / 2, lower.tail = FALSE)
      ratio <- z_new / z95
    }
    if (needs_bounds && !all_tight) {
      adjusted_bounds <- function() {
        if (n_asym == length(e_s)) {
          return(list(lower = e_s - (e_s - l_s) * ratio,
                      upper = e_s + (h_s - e_s) * ratio))
        }
        change <- z_new * se
        lo <- e_s - change
        hi <- e_s + change
        if (length(asymmetric_rows)) {
          rows <- asymmetric_rows
          centers <- e_s[rows]
          lo[rows] <- centers - (centers - l_s[rows]) * ratio
          hi[rows] <- centers + (h_s[rows] - centers) * ratio
        }
        list(lower = lo, upper = hi)
      }
      adjusted <- adjusted_bounds()
      stable_bounds <- all_exp || (length(est) >= 1024L && stable_se && all_valid &&
        is.finite(min(adjusted$lower)) && is.finite(max(adjusted$lower)) &&
        is.finite(min(adjusted$upper)) && is.finite(max(adjusted$upper)))
      if (!stable_bounds) {
        unstable <- unstable | !is.finite(adjusted$lower) | !is.finite(adjusted$upper)
      }
    }
    rescale <- if (all_exp || identical(unstable, FALSE)) {
      integer()
    } else if (!length(exp_rows)) {
      if (all_valid) which(unstable) else which(valid & unstable)
    } else which(valid & !is_exp & unstable)
    if (length(rescale)) {
      centers <- e_s[rescale]
      lower <- l_s[rescale]
      upper <- h_s[rescale]
      finite <- is.finite(centers) & is.finite(lower) & is.finite(upper)
      if (!all(finite)) {
        rescale <- rescale[finite]
        centers <- centers[finite]
        lower <- lower[finite]
        upper <- upper[finite]
      }
    }
    if (length(rescale)) {
      factor <- pmax(abs(centers), abs(lower), abs(upper))
      if (needs_bounds) {
        if (length(rescale) == length(est)) work_scale <- factor else {
          work_scale <- rep(1, length(est))
          work_scale[rescale] <- factor
        }
      }
      e_s[rescale] <- centers / factor
      l_s[rescale] <- lower / factor
      h_s[rescale] <- upper / factor
      se <- se_of(l_s, h_s)
    }

    if (needs_bounds && !all_tight) {
      if (length(rescale)) adjusted <- adjusted_bounds()
      l_s <- adjusted$lower
      h_s <- adjusted$upper
      if (all_exp) {
        lo <- exp(l_s)
        hi <- exp(h_s)
      } else if (all_valid && !length(exp_rows)) {
        lo <- if (length(rescale)) l_s * work_scale else l_s
        hi <- if (length(rescale)) h_s * work_scale else h_s
      } else {
        linear_rows <- if (!length(exp_rows)) which(valid) else which(valid & !is_exp)
        if (length(rescale)) {
          scale <- work_scale[linear_rows]
          lo[linear_rows] <- l_s[linear_rows] * scale
          hi[linear_rows] <- h_s[linear_rows] * scale
        } else {
          lo[linear_rows] <- l_s[linear_rows]
          hi[linear_rows] <- h_s[linear_rows]
        }
        if (length(exp_rows)) {
          lo[exp_rows] <- exp(l_s[exp_rows])
          hi[exp_rows] <- exp(h_s[exp_rows])
        }
      }
    }
    if (needs_bounds && length(tight)) {
      if (all(tight_asym)) {
        down <- tight_lower * ratio
        up <- tight_upper * ratio
      } else {
        down <- up <- z_new * tight_se
        if (any(tight_asym)) {
          down[tight_asym] <- tight_lower[tight_asym] * ratio
          up[tight_asym] <- tight_upper[tight_asym] * ratio
        }
      }
      if (all_tight) {
        lo <- tight_est * exp(-down)
        hi <- tight_est * exp(up)
      } else {
        lo[tight] <- tight_est * exp(-down)
        hi[tight] <- tight_est * exp(up)
      }
    }
    # An estimate on the null has z = 0 even when its null-side half has
    # rounded to zero width (0 / 0)
    if (output != "ci") {
      at_null <- all_valid && length(e_s) >= 1024L &&
        isTRUE(e_s[[1L]] == 0 && e_s[[length(e_s)]] == 0 && min(e_s) == 0 && max(e_s) == 0)
      z <- if (at_null) 0 else if (adjust && level < .Machine$double.xmin) {
        unit <- .Machine$double.xmin
        normal_ratio <- (level / unit) * (sqrt(pi / 2) / z95)
        (e_s / (se * normal_ratio)) / unit
      } else {
        value <- e_s / se
        if (adjust) value / ratio else value
      }
      if (!at_null) {
        away <- length(e_s) > 1024L && if (isTRUE(e_s[[1L]] < 0)) {
          isTRUE(max(e_s) < 0)
        } else isTRUE(min(e_s) > 0)
        if (!away) z[e_s == 0] <- 0
      }
      repeated_z <- at_null || (all_valid && length(z) >= 1024L &&
        isTRUE(z[[1L]] == z[[length(z)]] && min(z) == z[[1L]] && max(z) == z[[1L]]))
      if (repeated_z) z <- z[[1L]]
      pval <- 2 * pnorm(-abs(z))
      if (!all_valid) pval[!valid] <- NA_real_
      underflow <- if (repeated_z) {
        if (isTRUE(pval == 0)) 1L
      } else if (min(Inf, pval, na.rm = TRUE) == 0) which(pval == 0)
      if (length(underflow)) {
        scores <- if (length(underflow) == length(z)) z else z[underflow]
        finite <- is.finite(scores)
        if (!all(finite)) {
          underflow <- underflow[finite]
          scores <- scores[finite]
        }
        if (length(underflow)) {
          pval[underflow] <- exp(log(2) + pnorm(-abs(scores), log.p = TRUE))
        }
      }
      if (repeated_z && output == "p") pval <- rep.int(pval, length(est))
    }
  }

  # --- Rebuild the CI string in its original bracket/separator style ---
  if (!all_valid && is.null(digits)) d[!valid] <- 0L
  upper_digits <- if (length(d) == 1L) d else max(d)
  lower_digits <- if (length(d) == 1L) upper_digits else min(d)
  if (is.na(upper_digits) || upper_digits > 8190L || lower_digits < 0) {
    cli::cli_abort("The detected {.arg digits} must be between 0 and 8190.")
  }
  .check_width <- function(v, d, rounded = FALSE) {
    if (length(d) == 1L && length(v) >= 128L) {
      bounds <- c(min(Inf, v, na.rm = TRUE), max(-Inf, v, na.rm = TRUE))
      if (all(is.finite(bounds))) v <- bounds
    }
    at <- which(is.finite(v) & d > 7881L)
    if (!length(at)) return(invisible(NULL))
    complete <- length(at) == length(v)
    precision <- if (length(d) == 1L || complete) d else d[at]
    values <- if (complete) v else v[at]
    if (!rounded) {
      values <- round(values, precision)
      values[values == 0] <- 0
    }
    widths <- nchar(sprintf("%.0f", trunc(values)))
    if (any(widths + 1L + precision > 8192L)) {
      cli::cli_abort("{.arg digits} exceeds the 8192-byte limit for a formatted number.")
    }
  }
  if (probability_only) {
    if (upper_digits > 7881L) {
      # Enforce the displayed-number byte contract without building unused labels.
      if (all_valid || length(d) > 1L) {
        .check_width(est, d)
        .check_width(lo, d)
        .check_width(hi, d)
      } else {
        .check_width(est[valid], d)
        .check_width(lo[valid], d)
        .check_width(hi[valid], d)
      }
    }
    out <- if (output == "p") pval else stat_pval(pval, map_signif = map_signif)
    if (output == "p_star" && repeated_z) out <- rep.int(out, length(est))
    names(out) <- names(x)
    return(out)
  }
  .format_once <- function(v, d) {
    v <- round(v, d)
    if (length(d) == 1L && d == 0L && length(v) >= 128L &&
        isTRUE(min(v) >= -.Machine$integer.max && max(v) <= .Machine$integer.max)) {
      return(as.character(as.integer(v)))
    }
    away <- length(v) && if (isTRUE(v[[1L]] < 0)) isTRUE(max(v) < 0) else isTRUE(min(v) > 0)
    if (length(v) && !away) {
      v[v == 0] <- 0    # -0 would print as "-0.00"
    }
    if (upper_digits > 7881L) .check_width(v, d, rounded = TRUE)
    if (length(d) == 1L && length(v) >= 128L) sprintf(sprintf("%%.%df", d), v) else
      sprintf("%.*f", d, v)
  }
  fmt <- function(v, d) {
    n <- length(v)
    constant <- n > 1024L && isTRUE(v[[1L]] == v[[n]] &&
      v[[1L]] == v[[n %/% 2L]] && min(v) == v[[1L]] && max(v) == v[[1L]])
    if (n > 1024L && length(d) == 1L) {
      if (constant) {
        return(rep.int(.format_once(v[[1L]], d[[1L]]), n))
      }
      decreasing <- isTRUE(v[[1L]] > v[[n]]) &&
        isFALSE(is.unsorted(-v[seq.int(1L, n, length.out = 32L)]))
      ordered <- if (decreasing) -v else v
      if ((isTRUE(v[[1L]] == v[[n]]) || !isFALSE(is.unsorted(ordered, strictly = TRUE))) &&
          .pal_use_unique(v)) {
        if (isFALSE(is.unsorted(ordered)) && "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
          sizes <- getExportedValue("vctrs", "vec_run_sizes")(v)
          if (length(sizes) < n / 2L) {
            return(rep.int(.format_once(v[cumsum(sizes)], d[[1L]]), sizes))
          }
        }
        keys <- unique(v)
        if (length(keys) < n / 2) {
          rendered <- .format_once(keys, d[[1L]])
          return(if (length(keys) == 1L) rep.int(rendered, n) else rendered[match(v, keys)])
        }
      }
    } else if (n > 1024L) {
      if (constant) {
        places <- unique(d)
        rendered <- .format_once(rep.int(v[[1L]], length(places)), places)
        return(if (length(places) == 1L) rep.int(rendered, n) else rendered[match(d, places)])
      }
      if ((isTRUE(v[[1L]] < v[[n]]) && isFALSE(is.unsorted(v, strictly = TRUE))) ||
          (isTRUE(v[[1L]] > v[[n]]) &&
           isFALSE(is.unsorted(-v[seq.int(1L, n, length.out = 32L)], strictly = TRUE)) &&
           isFALSE(is.unsorted(-v, strictly = TRUE)))) return(.format_once(v, d))
      probe <- seq.int(1L, n, length.out = 1024L)
      keys <- vctrs::new_data_frame(list(v = v[probe], d = d[probe]))
      if (vctrs::vec_unique_count(keys) < length(probe) / 2) {
        ids <- vctrs::vec_group_id(vctrs::new_data_frame(list(v = v, d = d)))
        count <- attr(ids, "n")
        if (count < n / 2) {
          first <- if (count == 1L) 1L else which(!duplicated(ids, nmax = count))
          rendered <- .format_once(v[first], d[first])
          return(if (count == 1L) rep.int(rendered, n) else rendered[ids])
        }
      }
    }
    .format_once(v, d)
  }
  if (!all_valid && length(valid) >= 1024L && !is.object(x)) valid <- which(valid)
  if (output == "ci_p") {
    text <- stat_pval(if (all_valid) pval else pval[valid], mode = "pvalue")
    bound <- startsWith(text, "<")
    prefix <- if (isTRUE(all(bound))) "" else if (isTRUE(!any(bound))) "=" else {
      signs <- rep.int("=", length(bound))
      signs[bound] <- ""
      if (anyNA(bound)) signs[is.na(bound)] <- NA_character_
      signs
    }
  }
  ci_str <- x
  precision <- if (length(d) == 1L || all_valid) d else d[valid]
  if (length(precision) > 1L && precision[[1L]] == precision[[length(precision)]] &&
      (if (all_valid) lower_digits == upper_digits else min(precision) == max(precision))) {
    precision <- precision[[1L]]
  }
  single_interval <- all_valid && length(x) >= 1024L && length(precision) == 1L &&
    (output == "ci" || repeated_z) && is.vector(x, mode = "character") && identical(x[[1L]], x[[length(x)]]) &&
    identical(x[[1L]], x[[length(x) %/% 2L]]) && isTRUE(all(x == x[[1L]]))
  if (single_interval) {
    ci_str <- paste0(fmt(est[[1L]], precision), " ", parsed$open[[1L]],
                     fmt(lo[[1L]], precision), parsed$sep[[1L]],
                     fmt(hi[[1L]], precision), parsed$close[[1L]])
  } else if (all_valid) {
    center <- fmt(est, precision)
    lower <- if (rlang::is_reference(est, lo)) center else fmt(lo, precision)
    upper <- if (rlang::is_reference(est, hi)) center else fmt(hi, precision)
    ci_str <- if (output == "ci_p") {
      paste0(center, " ", parsed$open, lower, parsed$sep, upper, parsed$close, ", p", prefix, text)
    } else paste0(center, " ", parsed$open, lower, parsed$sep, upper, parsed$close)
  } else if (output == "ci_p" && !is.object(x)) {
    ci_str[valid] <- paste0(fmt(est[valid], precision), " ", parsed$open[valid],
                            fmt(lo[valid], precision), parsed$sep[valid],
                            fmt(hi[valid], precision), parsed$close[valid], ", p", prefix, text)
  } else {
    intervals <- paste0(fmt(est[valid], precision), " ", parsed$open[valid],
                        fmt(lo[valid], precision), parsed$sep[valid],
                        fmt(hi[valid], precision), parsed$close[valid])
    if (output == "ci" || is.object(x)) ci_str[valid] <- intervals
    if (output != "ci" && is.object(x)) intervals <- ci_str[valid]
  }

  # --- Return based on output ---
  out <- switch(output,
    ci = ci_str,
    ci_p = {
      if (single_interval) {
        paste0(ci_str, ", p", prefix, text)
      } else if (all_valid || !is.object(x)) ci_str else {
        value <- x
        value[valid] <- paste0(intervals, ", p", prefix, text)
        value
      }
    },
    ci_star = {
      if (all_valid) {
        if (repeated_z && !single_interval) pval <- rep.int(pval, length(est))
        stat_pval(ci_str, add_star_p = pval, map_signif = map_signif)
      } else {
        ci_str[valid] <- stat_pval(intervals, add_star_p = pval[valid], map_signif = map_signif)
        ci_str
      }
    }
  )
  if (single_interval) out <- rep.int(out, length(est))
  names(out) <- names(x)
  out
}


# ---- Internal helpers (not exported) ----

#' @noRd
.ci_unparsed_count <- function(text) {
  n <- length(text)
  if (n < 1024L && !is.object(text) && !any(nzchar(text, keepNA = TRUE), na.rm = TRUE)) return(0L)
  if (n >= 1024L) {
    first <- text[[1L]]
    if (!is.na(first) && identical(first, text[[n]]) &&
        identical(first, text[[n %/% 2L]]) && grepl("^[ -~]*$", first, useBytes = TRUE) && isTRUE(all(text == first))) {
      return(if (nzchar(trimws(first))) n else 0L)
    }
    if (!isTRUE(nzchar(first, keepNA = TRUE)) && !isTRUE(nzchar(text[[n]], keepNA = TRUE)) &&
        !isTRUE(nzchar(text[[n %/% 2L]], keepNA = TRUE)) &&
        !any(nzchar(text, keepNA = TRUE), na.rm = TRUE)) return(0L)
  }
  if (n >= 1024L && !is.object(text) &&
      !length(grep("[\\x80-\\xff]", text, perl = TRUE, useBytes = TRUE))) {
    return(sum(grepl("[^\\h\\v]", text, perl = TRUE)))
  }
  bad <- !validEnc(text) | Encoding(text) == "bytes"
  if (!any(bad)) return(sum(grepl("[^\\h\\v]", text, perl = TRUE)))
  if (all(bad)) return(n)
  sum(bad) + sum(grepl("[^\\h\\v]", text[!bad], perl = TRUE))
}

.ci_extract <- function(x, need_unit = TRUE, need_style = TRUE, need_digits = TRUE) {
  n <- length(x)
  empty_match <- function() {
    empty <- rep.int(NA_real_, n)
    text <- if (need_style) rep.int(NA_character_, n)
    d <- if (need_digits) rep.int(2L, n)
    absent <- logical(n)
    return(list(estimate = empty, lower = empty, upper = empty, digits = d,
      open = text, sep = text, close = text, valid = absent,
      unit = if (need_unit) matrix(NA_real_, n, 3L), trailing = absent))
  }
  first <- if (n >= 1024L && is.null(attributes(x))) x[[1L]]
  uniform_ascii <- !is.null(first) && if (is.na(first)) {
    is.na(x[[n]]) && is.na(x[[n %/% 2L]]) && all(is.na(x))
  } else {
    identical(first, x[[n]]) && identical(first, x[[n %/% 2L]]) &&
      grepl("^[ -~]*$", first, useBytes = TRUE) && isTRUE(all(x == first))
  }
  if (uniform_ascii && (is.na(first) || !nzchar(trimws(first)))) return(empty_match())
  rows <- if (uniform_ascii) integer() else
    grep("[\\x80-\\xff]", x, perl = TRUE, useBytes = TRUE)
  if (length(rows)) {
    text <- if (length(rows) == n) x else x[rows]
    bad <- !validEnc(text) | Encoding(text) == "bytes"
    if (length(rows) == n && all(bad)) return(empty_match())
    if (any(bad)) x[if (all(bad)) rows else rows[bad]] <- NA_character_
  }
  if (uniform_ascii || n > 1024L) {
    probe <- if (uniform_ascii) first else unique(x[seq.int(1L, n, length.out = 1024L)])
    sizes <- if (length(probe) > 1L && length(probe) <= 32L &&
                 (length(rows) || !is.null(attributes(x)) || {
                   at <- seq.int(1L, n - 1L, length.out = 32L)
                   sum(x[at] != x[at + 1L], na.rm = TRUE) < 16L
                 }) &&
                 "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
      getExportedValue("vctrs", "vec_run_sizes")(x)
    }
    heads <- if (length(sizes) && (length(sizes) <= 64L ||
        (length(sizes) < n / 4L && is.null(attributes(x)) &&
         (!length(rows) || ._pr_shared_encoding(x))))) {
      ends <- cumsum(sizes)
      x[if (!length(rows)) ends else ends - sizes + 1L]
    }
    keys <- if (length(heads)) unique(heads)
    if (!length(keys)) {
      constant <- uniform_ascii || (length(probe) == 1L &&
        (if (is.na(probe)) all(is.na(x)) else isTRUE(all(x == probe))))
      keys <- if (constant) {
        probe
      } else if (length(probe) < 512L) unique(x)
    }
    if (length(keys) && length(keys) < n / 2) {
      parsed <- .ci_extract(keys, need_unit = need_unit, need_style = need_style,
                            need_digits = need_digits)
      if (length(keys) == 1L) {
        return(lapply(parsed, function(value) {
          if (is.null(value)) return(NULL)
          if (!is.matrix(value)) return(rep.int(value, n))
          if (isTRUE(all(value == value[[1L]])) || all(is.na(value))) {
            return(matrix(value[[1L]], n, ncol(value)))
          }
          expanded <- rep.int(value, rep.int(n, ncol(value)))
          dim(expanded) <- c(n, ncol(value))
          expanded
        }))
      }
      if (length(heads)) {
        from <- if (length(heads) != length(keys)) match(heads, keys)
        return(lapply(parsed, function(value) {
          if (is.null(value)) return(NULL)
          if (!is.matrix(value)) return(rep.int(if (is.null(from)) value else value[from], sizes))
          if (isTRUE(all(value == value[[1L]]))) return(matrix(value[[1L]], n, ncol(value)))
          if (!is.null(from)) value <- value[from, , drop = FALSE]
          expanded <- rep.int(value, rep.int(sizes, ncol(value)))
          dim(expanded) <- c(n, ncol(value))
          expanded
        }))
      }
      index <- match(x, keys)
      return(lapply(parsed, function(value) {
        if (is.null(value)) return(NULL)
        if (is.matrix(value)) return(value[index, , drop = FALSE])
        if ((is.logical(value) || is.character(value)) && isTRUE(all(value == value[[1L]]))) {
          return(rep.int(value[[1L]], n))
        }
        value[index]
      }))
    }
  }
  # Full-width punctuation and Unicode spacing/minus (pasted from Word/PDF)
  space <- "[\\h\\v]"
  leading <- grep(paste0("^", space), x, perl = TRUE)
  if (length(leading) == n && n && is.null(attributes(x))) {
    x <- sub(paste0("^", space, "+"), "", x, perl = TRUE)
  } else if (length(leading)) {
    x[leading] <- sub(paste0("^", space, "+"), "", x[leading], perl = TRUE)
  }
  translated_chars <- "\u2212\uff08\uff09\uff0c\uff1b\uff5e"
  if (length(rows)) {
    translation_pattern <- paste0("[", translated_chars, "]")
    unicode_pattern <- paste0("[", translated_chars, "\u2013\u2014]")
  }
  dash_pattern <- "[\u2013\u2014]"
  candidates <- if (!length(rows)) rows else if (n >= 1024L &&
                    sum(grepl(unicode_pattern, x[seq.int(1L, n, length.out = 64L)],
                              perl = TRUE)) < 16L) {
    marks <- grep(unicode_pattern, if (length(rows) == n) x else x[rows], perl = TRUE)
    if (length(marks) == length(rows)) rows else rows[marks]
  }
  if (is.null(candidates)) {
    translate <- grep(translation_pattern, x, perl = TRUE)
    dash_rows <- grep(dash_pattern, x, perl = TRUE)
  } else if (length(candidates)) {
    # Translating minus signs and fullwidth marks does not change en or em dashes.
    marked <- x[candidates]
    translated <- grep(translation_pattern, marked, perl = TRUE)
    dashes <- grep(dash_pattern, marked, perl = TRUE)
    translate <- if (length(translated) == length(candidates)) candidates else candidates[translated]
    dash_rows <- if (length(dashes) == length(candidates)) candidates else candidates[dashes]
  } else translate <- dash_rows <- integer()
  xs <- x
  if (length(translate) == n && n && is.null(attributes(x))) {
    xs <- chartr(translated_chars, "-(),;~", x)
  } else if (length(translate)) {
    input <- if (length(translate) == length(candidates)) marked else x[translate]
    xs[translate] <- chartr(translated_chars, "-(),;~", input)
  }
  # An en or em dash right before a number is a minus sign, as Word and PDF
  # tables print negatives, when it opens the string or follows the bracket
  # or a separator; between two numbers it stays the separator
  if (length(dash_rows)) {
    pattern <- paste0("(^|[[(,;~\u2013\u2014-]", space, "*|", space,
                      "to", space, "+|(?<=[0-9.])[eE])[\u2013\u2014](?=\\.?\\d)")
    if (length(dash_rows) == n && is.null(attributes(xs))) {
      xs <- gsub(pattern, "\\1-", xs, perl = TRUE)
    } else {
      xs[dash_rows] <- gsub(pattern, "\\1-", xs[dash_rows], perl = TRUE)
    }
  }
  suffix <- "(?<![*\\h\\v])[*\\h\\v]++$"
  decorated <- grep("[.*\\h\\v]\\z", xs, perl = TRUE)
  trailing <- if (length(decorated)) {
    period <- endsWith(if (length(decorated) == n) xs else xs[decorated], ".")
    if (!any(period)) decorated else if (!all(period)) decorated[!period]
  }
  if (length(trailing) == n && n && is.null(attributes(xs))) {
    xs <- sub(suffix, "", xs, perl = TRUE)
  } else if (length(trailing)) xs[trailing] <- sub(suffix, "", xs[trailing], perl = TRUE)
  dots <- if (length(decorated)) {
    if (length(trailing)) {
      trimmed <- if (length(trailing) == n) xs else xs[trailing]
      if (length(trailing) == length(period)) period <- endsWith(trimmed, ".") else
        period[!period] <- endsWith(trimmed, ".")
    }
    if (all(period)) decorated else if (any(period)) decorated[period]
  }
  if (length(dots)) {
    end_period <- "(?<![*\\h\\v])[*\\h\\v]*+\\.\\z"
    if (length(dots) == n && is.null(attributes(xs))) {
      xs <- sub(end_period, "", xs, perl = TRUE)
    } else xs[dots] <- sub(end_period, "", xs[dots], perl = TRUE)
  }

  # est (lower sep upper) -- one pattern for every bracket and separator;
  # groups: 1 est, 2 open, 3 lower, 4 sep, 5 upper, 6 close
  num <- "([-+]?(?:\\d+(?:\\.\\d*)?|\\.\\d+)(?:[eE][-+]?\\d+)?)"
  re <- paste0("^", num, space, "*([[(])", space, "*", num,
               "(", space, "*[,;~\u2013\u2014-]", space, "*|",
               space, "+to", space, "+)", num, space, "*([])])")
  matched <- regexpr(re, xs, perl = TRUE)
  mixed <- n > 1L && isTRUE((matched[[1L]] > 0L) != (matched[[n]] > 0L))
  hit <- if (mixed) which(matched > 0L) else if (n && isTRUE(matched[[1L]] > 0L) &&
      isTRUE(min(matched) > 0L)) seq_len(n) else
    if (n && isTRUE(max(matched) < 1L)) integer() else which(matched > 0L)
  if (!length(hit)) return(empty_match())
  starts <- attr(matched, "capture.start")
  lengths <- attr(matched, "capture.length")
  complete_hit <- length(hit) == n
  text <- if (complete_hit) xs else xs[hit]
  match_widths <- attr(matched, "match.length")
  widths <- if (complete_hit) match_widths else match_widths[hit]
  opening <- if (complete_hit) starts[, 2L] else starts[hit, 2L]
  left <- substring(text, opening, opening)
  right <- substring(text, widths, widths)
  paired <- (left == "(") == (right == ")")
  if (!all(paired)) {
    if (!any(paired)) return(empty_match())
    keep <- which(paired)
    hit <- if (complete_hit) keep else hit[keep]
    complete_hit <- FALSE
    if (need_style) {
      left <- left[keep]
      right <- right[keep]
    }
    text <- text[keep]
    widths <- widths[keep]
  }
  g <- lapply(seq_len(6L), function(k) {
    if (k == 2L) return(left)
    if (k == 6L) return(right)
    if (k == 4L && !need_style) return(NULL)
    width <- if (complete_hit) lengths[, k] else lengths[hit, k]
    if (k == 1L) return(substring(text, 1L, width))
    first <- if (complete_hit) starts[, k] else starts[hit, k]
    substring(text, first, first + width - 1L)
  })
  size <- if (!length(rows)) nchar(text, type = "bytes") else nchar(text)
  extra <- which(widths < size)
  has_trailing <- if (!length(extra)) NULL else if (length(extra) == length(hit)) {
    grepl("[^\\h\\v]", substring(text, widths + 1L), perl = TRUE)
  } else {
    flags <- logical(length(hit))
    flags[extra] <- grepl("[^\\h\\v]",
                         substring(text[extra], widths[extra] + 1L), perl = TRUE)
    flags
  }
  tokens <- g[c(1L, 3L, 5L)]
  use <- c(1L, 2L, 3L)
  if (identical(tokens[[2L]], tokens[[1L]])) use[[2L]] <- 1L
  if (identical(tokens[[3L]], tokens[[1L]])) {
    use[[3L]] <- 1L
  } else if (use[[2L]] == 2L && identical(tokens[[3L]], tokens[[2L]])) use[[3L]] <- 2L
  distinct <- identical(use, 1:3)
  token_columns <- if (distinct) use else which(use == 1:3)
  token_index <- if (use[[2L]] == 1L && use[[3L]] == 3L) c(1L, 1L, 2L) else use
  fields <- if (distinct) tokens else tokens[token_columns]
  if (length(hit) >= 1024L) {
    fields <- lapply(fields, function(s) {
      first <- s[[1L]]
      if (is.null(names(s)) && identical(first, s[[length(s)]]) &&
          identical(first, s[[length(s) %/% 2L]]) && all(s == first)) first else s
    })
  }
  decoded <- lapply(fields, .parse_decimal_tokens)
  finite <- vapply(decoded, function(v) {
    if (length(v) == 1L) is.finite(v[[1L]]) else is.finite(min(v)) && is.finite(max(v))
  }, logical(1))
  if (length(hit) >= 1024L) {
    scalar <- lengths(decoded) == 1L
    if (any(scalar & !finite)) return(empty_match())
    if (any(scalar)) decoded[scalar] <- lapply(decoded[scalar], rep.int, times = length(hit))
  }
  ok <- TRUE
  if (!all(finite)) {
    for (value in decoded[!finite]) {
      ok <- if (isTRUE(ok)) is.finite(value) else ok & is.finite(value)
    }
  }
  if (!all(ok)) {
    if (!any(ok)) return(empty_match())
    if (length(ok) >= 1024L) ok <- which(ok)
    hit <- if (length(hit) == n && is.integer(ok)) ok else hit[ok]
    if (need_style) {
      for (k in c(2L, 4L, 6L)) g[[k]] <- g[[k]][ok]
    }
    if (need_unit || need_digits) {
      fields <- lapply(fields, function(s) if (length(s) == 1L) s else s[ok])
    }
    decoded <- lapply(decoded, "[", ok)
    if (length(extra)) has_trailing <- has_trailing[ok]
  }

  values <- if (distinct) decoded else decoded[token_index]
  complete <- length(hit) == n
  restore <- function(values, missing) {
    if (complete) return(if (is.null(names(values))) values else unname(values))
    out <- rep.int(missing, n)
    out[hit] <- values
    out
  }
  est <- restore(values[[1L]], NA_real_)
  lo <- if (use[[2L]] == 1L) est else restore(values[[2L]], NA_real_)
  hi <- switch(use[[3L]], est, lo, restore(values[[3L]], NA_real_))
  open <- separator <- close <- NULL
  if (need_style) {
    open <- restore(g[[2L]], NA_character_)
    close <- restore(g[[6L]], NA_character_)
    # Recognize the usual spellings before normalizing uncommon spacing.
    styles <- c("," = ", ", ", " = ", ", ";" = "; ", "; " = "; ", "~" = "~",
                "\u2013" = "\u2013", "\u2014" = "\u2014", "-" = "-",
                "to" = " to ", " to " = " to ")
    raw_separator <- g[[4L]]
    n_separators <- length(raw_separator)
    repeated <- n_separators >= 1024L && identical(raw_separator[[1L]], raw_separator[[n_separators]]) &&
      identical(raw_separator[[1L]], raw_separator[[n_separators %/% 2L]]) &&
      isTRUE(all(raw_separator == raw_separator[[1L]]))
    if (repeated) raw_separator <- raw_separator[[1L]]
    separators <- unname(styles[raw_separator])
    if (anyNA(separators)) {
      other <- if (length(separators) == 1L) 1L else which(is.na(separators))
      all_other <- length(other) == length(raw_separator)
      raw <- if (all_other) raw_separator else raw_separator[other]
      keys <- gsub(paste0(space, "+"), "", raw, perl = TRUE)
      if (all_other) separators <- unname(styles[keys]) else separators[other] <- styles[keys]
    }
    if (repeated) separators <- rep.int(separators, n_separators)
    separator <- restore(separators, NA_character_)
  }
  # decimals shown = mantissa decimals - exponent ("1.2e-3" -> 4)
  dec <- if (need_unit || need_digits) {
    lapply(fields, function(s) {
      if (is.null(names(s)) && !grepl("[.eE]", s[[1L]], useBytes = TRUE) &&
          (length(s) == 1L || !length(grep("[.eE]", s, useBytes = TRUE)))) {
        return(if (length(s) >= 1024L) 0 else numeric(length(s)))
      }
      parts <- .pvalue_decimal_parts(s)
      s <- parts$mantissa
      ex <- parts$exponent
      at <- regexpr(".", s, fixed = TRUE)
      if (at[[1L]] > 0L && isTRUE(min(at) > 0L)) {
        return(nchar(s, type = "bytes") - as.integer(at) - ex + 0)
      }
      if (at[[1L]] < 1L && max(at) < 1L) return(0 - ex)
      dotted <- which(at > 0L)
      if (length(dotted)) {
        ex[dotted] <- ex[dotted] - (nchar(s[dotted], type = "bytes") - at[dotted])
      }
      -ex + 0
    })
  }
  common <- if ((need_unit || need_digits) && length(hit) >= 1024L) {
    vapply(dec, function(values) {
      first <- values[[1L]]
      if (length(values) == 1L) return(first)
      if (isTRUE(first == values[[length(values)]] &&
                 min(values) == first && max(values) == first)) first else NA_real_
    }, numeric(1L))
  }
  fixed_precision <- length(common) > 0L && !anyNA(common)
  d <- if (need_digits) {
    precision <- if (fixed_precision) rep.int(max(0, common), length(hit)) else
      if (length(dec) == 1L) pmax.int(dec[[1L]], 0L) else do.call(pmax, c(dec, list(0L)))
    restore(precision, 2L)
  }
  # Display-only callers use the printed precision but never infer a scale.
  unit <- if (need_unit) {
    if (fixed_precision) {
      if (length(common) == 1L || all(common == common[[1L]])) {
        units <- matrix(10^-common[[1L]], length(hit), 3L)
      } else {
        places <- if (distinct) common else common[token_index]
        units <- rep.int(10^-places, rep.int(length(hit), 3L))
        dim(units) <- c(length(hit), 3L)
      }
    } else if (length(dec) == 1L && is.null(names(dec[[1L]]))) {
      units <- matrix(10^-dec[[1L]], length(hit), 3L)
    } else {
      units <- 10^-do.call(cbind, dec)
      if (length(dec) < 3L) units <- units[, token_index, drop = FALSE]
    }
    if (complete) units else {
      full <- matrix(NA_real_, n, 3L)
      full[hit, ] <- units
      full
    }
  }

  trailing <- if (!length(extra)) logical(n) else restore(has_trailing, FALSE)
  valid <- rep.int(complete, n)
  if (!complete) valid[hit] <- TRUE
  list(estimate = est, lower = lo, upper = hi, digits = d,
       open = open, sep = separator, close = close, valid = valid,
       unit = unit, trailing = trailing)
}

#' @noRd
.ci_scale <- function(est, lo, hi, unit, exp, valid) {
  n <- length(est)
  ue <- unit[, 1L]; ul <- unit[, 2L]; uh <- unit[, 3L]
  if (n > 1024L && is.null(names(est)) && is.null(names(lo)) &&
      is.null(names(hi)) && is.null(names(valid)) && is.null(rownames(unit)) &&
      !(isTRUE(est[[1L]] < est[[n]]) && isFALSE(is.unsorted(est, strictly = TRUE))) &&
      !(isTRUE(est[[1L]] > est[[n]]) &&
        isFALSE(is.unsorted(-est[seq.int(1L, n, length.out = 32L)], strictly = TRUE)) &&
        isFALSE(is.unsorted(-est, strictly = TRUE)))) {
    parts <- list(est = est, lo = lo, hi = hi, ue = ue, ul = ul, uh = uh, valid = valid)
    uniform <- TRUE
    for (value in parts) {
      if (!isTRUE(value[[1L]] == value[[n]] && value[[1L]] == value[[n %/% 2L]] &&
                  min(value) == value[[1L]] && max(value) == value[[1L]])) {
        uniform <- FALSE
        break
      }
    }
    if (uniform) {
      single <- .ci_scale(est[1L], lo[1L], hi[1L], unit[1L, , drop = FALSE], exp, valid[1L])
      return(lapply(single, rep.int, times = n))
    }
    sample <- seq.int(1L, n, length.out = 128L)
    sampled_est <- est[sample]
    sample_count <- vctrs::vec_unique_count(sampled_est)
    if (sample_count < 64L) {
      sampled <- c(list(est = sampled_est), lapply(parts[-1L], "[", sample))
      lower_alias <- identical(sampled$ul, sampled$ue)
      upper_alias <- identical(sampled$uh, sampled$ue)
      upper_lower_alias <- if (upper_alias) lower_alias else identical(sampled$uh, sampled$ul)
      if (lower_alias) sampled$ul <- NULL
      if (upper_alias || upper_lower_alias) sampled$uh <- NULL
      sample_count <- vctrs::vec_unique_count(vctrs::new_data_frame(sampled))
    }
    if (sample_count < 64L) {
      probe <- seq.int(1L, n - 1L, length.out = 32L)
      next_probe <- probe + 1L
      components <- if (length(sampled) == length(parts)) parts else parts[names(sampled)]
      equal <- TRUE
      for (x in components) {
        a <- x[probe]
        b <- x[next_probe]
        same <- if (!anyNA(a) && !anyNA(b)) a == b else a == b | (is.na(a) & is.na(b))
        equal <- equal & same
        matches <- sum(equal, na.rm = TRUE)
        if (matches < 24L) break
      }
      if (isTRUE(valid[[1L]]) && isTRUE(valid[[n]]) && isTRUE(all(valid))) parts$valid <- NULL
      if (matches >= 24L &&
          "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
        sizes <- getExportedValue("vctrs", "vec_run_sizes")(vctrs::new_data_frame(parts))
        if (length(sizes) < n / 4L) {
          at <- cumsum(sizes)
          result <- .ci_scale(est[at], lo[at], hi[at], unit[at, , drop = FALSE], exp, valid[at])
          return(lapply(result, rep.int, times = sizes))
        }
      }
      if (lower_alias && identical(ul, ue)) parts$ul <- NULL
      if ((upper_alias && identical(uh, ue)) ||
          (upper_lower_alias && identical(uh, ul))) parts$uh <- NULL
      groups <- vctrs::vec_group_id(vctrs::new_data_frame(parts))
      count <- attr(groups, "n")
      if (count < n / 2L) {
        at <- if (count == 1L) 1L else which(!duplicated(groups, nmax = count))
        result <- .ci_scale(est[at], lo[at], hi[at], unit[at, , drop = FALSE], exp, valid[at])
        if (count == 1L) return(lapply(result, rep.int, times = n))
        return(lapply(result, "[", groups))
      }
    }
  }
  # Rounding moves each printed number by up to half its unit, no further
  half_estimate <- ue / 2
  half_lower <- if (n >= 1024L && identical(ul, ue, num.eq = FALSE)) half_estimate else ul / 2
  half_upper <- if (n >= 1024L && identical(uh, ue, num.eq = FALSE)) half_estimate else
    if (n >= 1024L && identical(uh, ul, num.eq = FALSE)) half_lower else uh / 2
  lower_margin <- half_estimate + half_lower
  upper_margin <- if (n >= 1024L && rlang::is_reference(half_lower, half_upper)) lower_margin else
    half_estimate + half_upper
  violations <- lo >= hi | est < lo - lower_margin | est > hi + upper_margin
  complete <- n >= 1024L && is.null(attributes(valid)) && isTRUE(all(valid))
  invalid <- if (complete) violations else valid & violations
  ok <- if (isFALSE(any(invalid))) valid else if (complete) !invalid else valid & !invalid
  if (isFALSE(any(ok)) && is.null(attributes(ok)) && is.null(attributes(invalid))) {
    unset <- logical(n)
    return(list(is_exp = unset, invalid = invalid, ambiguous = unset, asymmetric = unset))
  }
  if (!isTRUE(exp)) {
    # Compare the two half-widths before subtracting to preserve small differences.
    span <- hi - lo
    a_lin <- abs((hi - est) - (est - lo)) / span
    r_lin <- (half_lower + half_upper + ue) / span
    finite_widths <- length(span) >= 1024L
    if (finite_widths) for (x in list(span, a_lin, r_lin)) {
      if (!is.finite(min(x)) || !is.finite(max(x))) {
        finite_widths <- FALSE
        break
      }
    }
    wide <- if (!finite_widths) which(ok & (!is.finite(span) | !is.finite(a_lin) | !is.finite(r_lin)))
    if (length(wide)) {
      full_span <- length(wide) == n
      e <- if (full_span) est else est[wide]
      l <- if (full_span) lo else lo[wide]
      h <- if (full_span) hi else hi[wide]
      finite <- is.finite(e) & is.finite(l) & is.finite(h)
      if (!all(finite)) {
        wide <- wide[finite]
        e <- e[finite]
        l <- l[finite]
        h <- h[finite]
      }
    }
    if (length(wide)) {
      magnitude <- pmax(abs(e), abs(l), abs(h))
      e <- e / magnitude; l <- l / magnitude; h <- h / magnitude
      scaled_span <- h - l
      if (length(wide) == n) {
        a_lin <- abs((h - e) - (e - l)) / scaled_span
        r_lin <- (ul / magnitude / 2 + uh / magnitude / 2 + ue / magnitude) / scaled_span
      } else {
        a_lin[wide] <- abs((h - e) - (e - l)) / scaled_span
        r_lin[wide] <- (ul[wide] / magnitude / 2 + uh[wide] / magnitude / 2 +
                         ue[wide] / magnitude) / scaled_span
      }
    }
  }
  if (identical(exp, FALSE)) {
    unset <- rep.int(FALSE, n)
    return(list(is_exp = unset, invalid = invalid,
                ambiguous = unset, asymmetric = ok & a_lin - r_lin > 0.2))
  }
  pos <- if (n >= 1024L && is.null(attributes(ok)) && is.null(attributes(lo)) &&
             is.null(attributes(est)) && isTRUE(lo[[1L]] <= 0 && max(lo) <= 0)) {
    logical(n)
  } else if (n >= 1024L && isTRUE(min(lo) > 0 && min(est) > 0)) ok else
    ok & lo > 0 & est > 0
  all_positive <- all(pos)
  if (isTRUE(exp)) {
    if (!all_positive && (n < 1024L || !rlang::is_reference(pos, ok))) invalid <- invalid | (ok & !pos)
    ok <- pos
  }
  if (!all_positive && !any(pos)) {
    unset <- rep.int(FALSE, n)
    return(list(is_exp = unset, invalid = invalid, ambiguous = unset,
                asymmetric = if (isTRUE(exp)) unset else ok & a_lin - r_lin > 0.2))
  }
  log_ratio <- function(a, b) {
    relative <- (a - b) / b
    if (length(relative)) {
      lower <- min(relative)
      if (isTRUE(lower >= 0.5)) return(log(a) - log(b))
      upper <- max(relative)
      if (isTRUE(lower > -0.5 && upper < 0.5)) return(log1p(relative))
      if (isTRUE(upper <= -0.5)) return(log(a) - log(b))
    }
    close <- abs(relative) < 0.5
    if (!any(close)) return(log(a) - log(b))
    far <- which(!close)
    if (length(close) >= 1024L) close <- which(close)
    out <- numeric(length(a))
    out[close] <- log1p(relative[close])
    out[far] <- log(a[far]) - log(b[far])
    out
  }
  if (all_positive) {
    w <- log_ratio(hi, lo)
    a_log <- abs(log_ratio(hi, est) - log_ratio(est, lo)) / w
    r_log <- (ul / lo / 2 + uh / hi / 2 + ue / est) / w
  } else {
    # Only the automatic mode needs full log scores for comparisons.
    selected <- if (n >= 1024L && !anyNA(pos)) which(pos) else pos
    lower <- lo[selected]
    estimate <- est[selected]
    upper <- hi[selected]
    w <- log_ratio(upper, lower)
    distance <- abs(log_ratio(upper, estimate) - log_ratio(estimate, lower)) / w
    tolerance <- (ul[selected] / lower / 2 + uh[selected] / upper / 2 +
                    ue[selected] / estimate) / w
    if (isTRUE(exp) && (is.integer(selected) ||
        (is.null(attributes(selected)) && is.null(attributes(distance)) && !anyNA(selected)))) {
      asymmetric <- ok
      asymmetric[selected] <- distance - tolerance > 0.2
      return(list(is_exp = ok, invalid = invalid, ambiguous = logical(n), asymmetric = asymmetric))
    }
    a_log <- rep.int(Inf, n)
    r_log <- numeric(n)
    a_log[selected] <- distance
    r_log[selected] <- tolerance
  }

  if (identical(exp, "auto")) {
    # A scale is decided only when its asymmetry beats the other's by more
    # than rounding; bounds <= 0 decide "difference" outright
    linear_excess <- a_lin - r_lin
    log_excess <- a_log - r_log
    if (all_positive && is.null(attributes(pos)) && is.null(attributes(ok))) {
      log_wins <- linear_excess > (a_log + r_log)
      lin_wins <- log_excess > (a_lin + r_lin)
    } else {
      log_wins <- pos & linear_excess > (a_log + r_log)
      lin_wins <- ok & (!pos | log_excess > (a_lin + r_lin))
    }
    # A vector usually holds one kind of effect: undecided intervals follow
    # the decided ones when those agree, and are read as ratios otherwise
    has_log_votes <- any(log_wins)
    agree <- has_log_votes != any(lin_wins)
    if (isTRUE(agree) && is.null(attributes(ok)) && is.null(attributes(log_wins)) &&
        is.null(attributes(lin_wins)) && !anyNA(log_wins) && !anyNA(lin_wins)) {
      is_exp <- if (has_log_votes) ok else log_wins
      ambiguous <- logical(n)
    } else {
      undecided <- ok & !log_wins & !lin_wins
      is_exp <- if (isFALSE(agree)) log_wins | undecided else
        log_wins | (undecided & (!agree | has_log_votes))
      ambiguous <- if (isFALSE(agree)) undecided else undecided & !agree
    }
  } else {
    asymmetric <- a_log - r_log > 0.2
    if (!all_positive || !is.null(attributes(ok))) asymmetric <- ok & asymmetric
    return(list(is_exp = ok, invalid = invalid, ambiguous = logical(n), asymmetric = asymmetric))
  }

  excess <- if (isTRUE(all(is_exp))) {
    log_excess
  } else if (isFALSE(any(is_exp))) {
    linear_excess
  } else if (n >= 1024L && !anyNA(is_exp) && is.null(attributes(is_exp)) &&
             is.null(attributes(linear_excess))) {
    index <- which(is_exp)
    linear_excess[index] <- log_excess[index]
    linear_excess
  } else ifelse(is_exp, log_excess, linear_excess)
  list(is_exp = is_exp, invalid = invalid, ambiguous = ambiguous,
       asymmetric = ok & excess > 0.2)
}
