# =============================================================================
# utils_print.R -- Building blocks for S3 print methods
# =============================================================================
#
# Architecture (2 layers):
#
#   L1  print helpers: write to stdout, return the lines invisibly -- public API
#         pr_head(class, ...)          class chip + grey one-line summary
#         pr_kv(x)                     aligned key-value block
#         pr_section(title)            grey rule with a bold title
#         pr_note(...)                 grey italic "# note", cli markup
#         pr_badge(key, value)         two-part badge strings (not printed)
#         pr_table(data, p_col, ...)   console table, P values coloured
#               +-- ._p_cells()
#         pr_tree(x)                   structure tree of a nested result list
#               +-- ._obj_desc()
#         pr_box(x, header, footer)    rounded box of key-value lines
#               +-- ._kv_lines()
#         pr_spark(data, vars)         one distribution line per column
#
#   L2  shared internals
#         ._chip()       short label on a solid background (utils_display.R)
#         ._kv_lines()   named values -> aligned "key  value" lines
#         ._as_text()    values -> text, numbers as print() shows them
#         ._pr_restore() load methods for supported stored vector classes
#         ._pr_escape()  keep control characters within a single-line field
#         ._pr_trim()    trim only fields that exceed their display budget
#         ._pr_wrap()    wrap words and split overlong runs by display width
#         ._pr_count()   validate whole-number display controls
#         ._p_cells()    P values -> coloured cells (stat_pval() wording)
#         ._obj_desc()   object -> short "<type size>" description
#         ._pr_colour()  does stdout show ANSI colours?
#         ._pr_label()   class chip, or "<class>" without colour
#         ._pr_out()     write lines to stdout, return them invisibly
#
# Print methods write to stdout with cat(), as print() output is expected
# to; running notices belong to .cat_message() / .cat_step() instead.
# =============================================================================

# Does stdout show ANSI colours? cli's own styling follows its default
# stream, stderr outside interactive sessions, so `Rscript x.R > log.txt`
# from a terminal would otherwise write colour codes into the file.
._pr_colour <- function() cli::num_ansi_colors(stdout()) > 1L

# Class label: a chip where stdout shows colour, "<text>" otherwise, so the
# label still stands out in knitted documents and log files
._pr_label <- function(text, bg, fg) {
  text <- ._pr_escape(text)
  if (._pr_colour()) ._chip(text, bg, fg) else paste0("<", text, ">")
}

# Write lines to stdout and return them invisibly; no lines print nothing
# (cat(character(), sep = "\n") would still end an empty line). Colour
# codes are dropped when stdout shows no colour.
._pr_out <- function(lines) {
  if (!._pr_colour()) lines <- cli::ansi_strip(lines)
  if (length(lines)) cat(lines, sep = "\n")
  invisible(lines)
}

# Restore the methods for supported classed storage read from an RDS file.
# In particular, integer64 is a double bit pattern, not a double value.
._pr_restore <- function(v) {
  if (!is.object(v) && !isS4(v)) return(v)
  # inherits() can attach the class package while resolving an unloaded S4 class.
  pkg <- if (isS4(v) && any(class(v) %in% c("Duration", "Period", "Interval"))) "lubridate" else
    if (inherits(v, "integer64")) "bit64" else
    if (inherits(v, "haven_labelled")) "haven" else
      if (inherits(v, c("Duration", "Period", "Interval"))) "lubridate" else NULL
  if (!is.null(pkg) && !requireNamespace(pkg, quietly = TRUE)) {
    cli::cli_abort("Printing {.cls {class(v)[1]}} values requires package {.pkg {pkg}}.")
  }
  v
}

._pr_shared_encoding <- function(text) {
  n <- length(text)
  if (n >= 128L && !is.object(text)) {
    first <- Encoding(text[[1L]])
    if (first == "bytes" || first == "latin1" || first != Encoding(text[[n]]) ||
        first != Encoding(text[[n %/% 2L]])) return(FALSE)
  }
  encoding <- Encoding(text)
  first <- encoding[[1L]]
  first %in% c("unknown", "UTF-8") && all(encoding == first)
}

# Escape layout controls without changing literal backslashes or ANSI styles.
._pr_escape <- function(text) {
  affected <- if (is.character(text)) {
    if (!is.object(text) && !length(text)) return(text)
    if (length(text) > 1024L && !is.object(text)) {
      first <- text[[1L]]
      if (!is.na(first) && identical(first, text[[length(text)]]) &&
          identical(first, text[[length(text) %/% 2L]]) &&
          !grepl("[^ -~]", first, useBytes = TRUE) && isTRUE(all(text == first))) return(text)
    }
    hit <- grep("[\n\r\t\b\f\v]", text, perl = TRUE, useBytes = TRUE)
    if (!length(hit)) return(text)
    hit
  }
  from <- c("\n", "\r", "\t", "\b", "\f", "\v")
  to <- c("\\n", "\\r", "\\t", "\\b", "\\f", "\\v")
  if (length(affected) && is.vector(text)) {
    values <- if (length(affected) == length(text)) text else text[affected]
    lookup <- NULL
    shared_encoding <- length(values) >= 128L && ._pr_shared_encoding(values)
    if (length(values) > 1024L && shared_encoding) {
      first <- values[[1L]]
      keys <- if (identical(first, values[[length(values)]]) &&
                  identical(first, values[[length(values) %/% 2L]]) && all(values == first)) {
        first
      } else if (length(unique(values[seq.int(1L, length(values), length.out = 128L)])) < 64L) {
        unique(values)
      } else values
      if (length(keys) < length(values) / 2L) {
        if (length(keys) > 1L) {
          lookup <- if (length(keys) == 2L) 1L + (values == keys[[2L]]) else match(values, keys)
        }
        values <- keys
      }
    }
    present <- if ((length(values) == 1L || shared_encoding) &&
                   nchar(values[[1L]], type = "bytes") == 1L &&
                   (length(values) == 1L || all(nchar(values, type = "bytes") == 1L))) {
      values[] <- to[match(values, from)]
      integer()
    } else if (length(values) >= 128L && shared_encoding) {
      which(vapply(from, function(mark) any(grepl(mark, values, fixed = TRUE, useBytes = TRUE)),
                   logical(1L)))
    } else seq_along(from)
    for (i in present) values <- gsub(from[i], to[i], values, fixed = TRUE)
    escaped <- if (is.null(lookup)) values else values[lookup]
    if (length(affected) == length(text)) {
      if (length(escaped) == 1L && length(text) > 1L) escaped <- rep.int(escaped, length(text))
      if (!is.null(names(text))) names(escaped) <- names(text)
      return(escaped)
    }
    text[affected] <- escaped
    return(text)
  }
  for (i in seq_along(from)) text <- gsub(from[i], to[i], text, fixed = TRUE)
  text
}

._pr_trim <- function(text, width) {
  working <- text
  if (is.character(text) && !is.object(text) && is.null(dim(text)) && length(text) > 1024L &&
      length(width) == 1L && ._pr_shared_encoding(text)) {
    first <- text[[1L]]
    keys <- if (!is.na(first) && identical(first, text[[length(text)]]) &&
                identical(first, text[[length(text) %/% 2L]]) && isTRUE(all(text == first))) {
      first
    } else if (length(unique(text[seq.int(1L, length(text), length.out = 128L)])) < 64L) {
      unique(text)
    } else text
    if (length(keys) < length(text) / 2L) {
      working <- keys
    }
  }
  if (is.character(working) && !is.object(working) && length(working) < 128L &&
      length(width) == 1L && is.numeric(width) && !is.na(width) &&
      !any(grepl("[^ -~]", working, useBytes = TRUE)) &&
      all(nchar(working, type = "bytes") <= width, na.rm = TRUE)) return(text)
  printable_ascii <- is.character(working) && length(working) >= 128L &&
    !any(grepl("[^ -~]", working, useBytes = TRUE))
  widths <- if (printable_ascii) nchar(working, type = "bytes") else
    cli::ansi_nchar(working, type = "width")
  if (printable_ascii && length(width) == 1L && is.numeric(width) && !is.object(width) &&
      isTRUE(max(widths) <= width)) return(text)
  over <- which(widths > width)
  if (!length(over)) return(text)
  ellipsis <- if (printable_ascii && length(width) == 1L && is.finite(width) &&
                  width == trunc(width)) cli::symbol$ellipsis
  remaining <- if (length(ellipsis)) width - cli::ansi_nchar(ellipsis, type = "width")
  selected <- if (length(over) == length(working) && is.null(attributes(working)) &&
                  is.character(working)) working else working[over]
  clipped <- if (length(remaining) && remaining > 0L) {
    paste0(substr(selected, 1L, remaining), ellipsis)
  } else cli::ansi_strtrim(selected, width)
  if (length(over) == length(working) && is.null(attributes(working)) &&
      is.character(working) && length(clipped) == length(working)) {
    working <- as.character(clipped)
  } else working[over] <- clipped
  if (length(working) == length(text)) return(working)
  clipped <- if (length(working) == 1L) working else if (length(keys) == 2L && !anyNA(keys)) {
    working[1L + (text == keys[[2L]])]
  } else working[match(text, keys)]
  if (is.null(attributes(text))) {
    return(if (length(clipped) == 1L) rep.int(clipped, length(text)) else clipped)
  }
  text[] <- clipped
  text
}

# cli wraps at spaces; split overlong words or CJK runs without losing text.
._pr_wrap <- function(text, width, exdent = 0L) {
  width <- max(1L, floor(width))
  if (anyNA(text)) text[is.na(text)] <- "NA"
  if (length(text) == 1L && is.character(text) && is.null(attributes(text)) && nzchar(text)) {
    bytes <- nchar(text, type = "bytes")
    if (bytes <= width && !grepl("^ | $| {2}|[^ -~]", text, useBytes = TRUE)) return(text)
    if (bytes > width && exdent == 0L && !grepl("[^!-~]", text, useBytes = TRUE)) {
      first <- seq.int(1L, bytes, by = width)
      return(substring(text, first, first + width - 1L))
    }
    if (bytes > width && exdent == 0L && grepl("[^ -~]", text, useBytes = TRUE) &&
        Encoding(text) != "bytes" && validEnc(text) &&
        grepl("(*UTF)^[!-~\\x{00c0}-\\x{017f}]+$", enc2utf8(text), perl = TRUE)) {
      chars <- nchar(text)
      if (chars <= width) return(text)
      first <- seq.int(1L, chars, by = width)
      return(substring(text, first, first + width - 1L))
    }
    if (width >= 2L && exdent == 0L && bytes > width &&
        grepl("^[\u4e00-\u9fff]+$", text, perl = TRUE)) {
      stride <- width %/% 2L
      chars <- nchar(text)
      if (chars <= stride) return(text)
      first <- seq.int(1L, chars, by = stride)
      return(substring(text, first, first + stride - 1L))
    }
  }
  if (length(text) == 1L && grepl("\033", text, fixed = TRUE) &&
      cli::ansi_nchar(text, type = "width") == 0L) {
    plain <- cli::ansi_strip(text)
    if (nzchar(plain) && !grepl("[[:cntrl:]]", plain)) return(text)
  }
  lines <- as.character(cli::ansi_strwrap(text, width = width, exdent = exdent))
  if (!length(lines)) return(NULL)
  widths <- if (isTRUE(all(grepl("^[ -~]*$", lines, useBytes = TRUE)))) {
    nchar(lines, type = "bytes")
  } else cli::ansi_nchar(lines, type = "width")
  over <- which(widths > width)
  if (!length(over)) return(lines)
  pieces <- as.list(lines)
  pieces[over] <- lapply(lines[over], function(s) {
    # Printable ASCII has one console column per character.
    if (!grepl("[^ -~]", s)) {
      first <- seq.int(1L, nchar(s), by = width)
      return(substring(s, first, first + (width - 1)))
    }
    # Plain BMP Han ideographs occupy two columns and have no ANSI state.
    if (width >= 2L && grepl("^[\u4e00-\u9fff]+$", s, perl = TRUE)) {
      stride <- width %/% 2L
      first <- seq.int(1L, nchar(s), by = stride)
      return(substring(s, first, first + (stride - 1L)))
    }
    out <- list()
    remaining <- cli::ansi_nchar(s, type = "chars")
    while (cli::ansi_nchar(s, type = "width") > width) {
      part <- cli::ansi_strtrim(s, width, ellipsis = "")
      n <- cli::ansi_nchar(part, type = "chars")
      if (!n) {
        n <- 1L
        part <- cli::ansi_strtrim(cli::ansi_substr(s, 1L, 1L), width)
      }
      out[[length(out) + 1L]] <- part
      s <- cli::ansi_substr(s, n + 1L, remaining)
      remaining <- remaining - n
    }
    if (nzchar(cli::ansi_strip(s)) || !length(out)) out[[length(out) + 1L]] <- s
    unlist(out, use.names = FALSE)
  })
  unlist(pieces, use.names = FALSE)
}

._pr_count <- function(value, arg, lower = 0L, null = FALSE, infinite = FALSE) {
  if (null && is.null(value)) return(invisible(value))
  ok <- is.numeric(value) && !is.object(value) && is.null(dim(value)) &&
    length(value) == 1L && !is.na(value)
  if (ok) {
    ok <- if (is.integer(value)) value >= lower else
      (infinite && is.infinite(value) && value > 0) ||
        (is.finite(value) && value >= lower && value == trunc(value))
  }
  if (!ok) {
    extra <- paste0(if (infinite) ", or Inf" else "", if (null) ", or NULL" else "")
    cli::cli_abort("{.arg {arg}} must be a single whole number >= {lower}{extra}.")
  }
  invisible(value)
}

# Values -> text: doubles to getOption("digits") significant digits, as
# print() shows them (as.character() writes 15: 1/3 -> 0.333333333333333);
# factors, dates and other classed vectors through their as.character()
._as_text <- function(v) {
  v <- ._pr_restore(v)
  if (is.character(v) && is.null(attributes(v))) return(v)
  if (is.object(v) && is.null(dim(v))) {
    cls <- class(v)
    ordinary_factor <- identical(cls, "factor") || identical(cls, c("ordered", "factor"))
    if (identical(cls, "integer64") || identical(cls, "Date") ||
        identical(cls, c("POSIXct", "POSIXt")) ||
        (ordinary_factor && !anyNA(levels(v)))) return(as.character(v))
  }
  if (!is.object(v) && (is.character(v) || is.integer(v) || is.logical(v))) return(as.character(v))
  if (is.double(v) && !is.object(v)) v <- signif(v, getOption("digits", 7L))
  if (!is.object(v) && (is.character(v) || is.numeric(v) || is.logical(v)) && !anyNA(v)) {
    return(as.character(v))
  }
  missing <- if (is.expression(v)) is.na(as.list(v)) else
    if (is.language(v)) rep(FALSE, length(v)) else is.na(v)
  text <- as.character(v)
  if (any(missing)) text[missing] <- NA_character_
  if (is.factor(v) && anyNA(text)) {
    coded_na <- !missing & is.na(text)
    if (any(coded_na)) text[coded_na] <- "<NA>"
  }
  text
}

# Named values -> "key  value" lines with grey keys aligned by display width,
# so wide (CJK) keys line up. NULL values are dropped, atomic vectors joined
# with ", " (the first 20 items, then the count), and other objects described
# by ._obj_desc(). Values wrap at `width` under their own column, as do the
# lines of a value with embedded newlines.
._kv_lines <- function(x, arg = "x", width = Inf) {
  x <- ._pr_restore(x)
  keys <- names(x)
  if (length(x) && (is.null(keys) || anyNA(keys) || !all(nzchar(keys)))) {
    cli::cli_abort("Every element of {.arg {arg}} must be named.")
  }
  plain_atomic <- is.atomic(x) && !is.object(x)
  bulk <- length(x) >= 32L && is.null(dim(x)) &&
    ((plain_atomic && typeof(x) %in% c("character", "double", "integer", "logical", "complex")) ||
       (is.atomic(x) && (identical(class(x), "Date") || identical(class(x), "factor") ||
                          identical(class(x), c("ordered", "factor")) ||
                          identical(class(x), "integer64") ||
                          (identical(class(x), c("POSIXct", "POSIXt")) && getRversion() >= "4.4.0"))))
  x <- if (bulk) x else if (is.atomic(x) && is.object(x)) {
    lapply(seq_along(x), function(i) x[i])
  } else as.list(x)
  if (!length(x)) return(character())
  if (!plain_atomic && !bulk) {
    empty <- vapply(x, is.null, logical(1))
    if (all(empty)) return(character())
    if (any(empty)) {
      keep <- !empty
      keys <- keys[keep]
      x <- x[keep]
    }
  }
  keys <- ._pr_escape(keys)
  vals <- if (bulk) {
    size <- length(x)
    text <- NULL
    if (is.integer(x) && !is.object(x) && size >= 1024L) {
      at <- seq.int(1L, size - 1L, length.out = 32L)
      if (sum(x[at] == x[at + 1L], na.rm = TRUE) >= 24L &&
          "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
        runs <- getExportedValue("vctrs", "vec_run_sizes")(x)
        if (length(runs) < size / 4L) {
          keys_at <- cumsum(runs)
          text <- rep.int(._as_text(x[keys_at]), runs)
        }
      }
    }
    if (is.null(text)) text <- ._as_text(x)
    if (anyNA(text)) text[is.na(text)] <- "NA"
    text
  } else vapply(x, function(v) {
    if (!plain_atomic) v <- ._pr_restore(v)
    if (!is.atomic(v)) return(._obj_desc(v))
    size <- length(v)
    if (size > 20L) v <- v[seq_len(20L)]
    v <- ._as_text(v)
    if (size > 20L) {
      total <- format(size, scientific = FALSE, trim = TRUE)
      v <- c(v, sprintf("%s (%s)", cli::symbol$ellipsis, total))
    }
    if (length(v) == 1L && !is.na(v)) v else paste(v, collapse = ", ")
  }, character(1), USE.NAMES = FALSE)
  ascii <- length(keys) >= 128L && !grepl("[^ -~]", keys[[1L]], useBytes = TRUE) &&
    all(grepl("^[ -~]*$", keys, useBytes = TRUE))
  key_widths <- if (ascii) nchar(keys, type = "bytes") else cli::ansi_nchar(keys, type = "width")
  widest <- max(key_widths)
  kw <- min(widest, max(1L, floor((width - 2L) / 2L)))
  if (widest > kw) keys <- ._pr_trim(keys, kw)
  if (!ascii || widest != kw || key_widths[[1L]] != kw ||
      key_widths[[length(key_widths)]] != kw || min(key_widths) != kw) {
    keys <- cli::ansi_align(keys, kw)
  }
  keys <- cli::col_grey(keys)
  avail <- max(1L, width - kw - 2L)
  if (length(vals) >= 128L &&
      (identical(avail, Inf) || isTRUE(max(nchar(vals, type = "bytes")) <= avail)) &&
      !any(grepl("^ | $| {2}|[^ -~]", vals, useBytes = TRUE))) {
    return(paste0(keys, "  ", vals))
  }
  lead  <- strrep(" ", kw + 2)
  wrap_value <- function(value) {
    segs <- if (grepl("\n", value, fixed = TRUE)) {
      value <- gsub("\r\n", "\n", value, fixed = TRUE)
      cli::ansi_strsplit(paste0(value, "\n"), "\n", fixed = TRUE)[[1L]]
    } else {
      return(if (nzchar(cli::ansi_strip(value))) ._pr_wrap(value, width = avail) else "")
    }
    unlist(lapply(if (length(segs)) segs else "", function(s) {
      if (nzchar(cli::ansi_strip(s))) ._pr_wrap(s, width = avail) else ""
    }))
  }
  distinct <- if (length(vals) >= 128L &&
      length(unique(vals[seq.int(1L, length(vals), length.out = 64L)])) < 32L &&
      ._pr_shared_encoding(vals)) {
    first <- vals[[1L]]
    if (!is.na(first) && identical(first, vals[[length(vals)]]) && isTRUE(all(vals == first))) {
      first
    } else unique(vals)
  }
  wrapped <- if (length(distinct) && length(distinct) < length(vals) / 2L) {
    bodies <- lapply(distinct, wrap_value)
    if (length(distinct) == 1L && length(bodies[[1L]]) == 1L) {
      return(paste0(keys, "  ", bodies[[1L]]))
    }
    if (length(distinct) == 1L) bodies else bodies[match(vals, distinct)]
  }
  unlist(lapply(seq_along(keys), function(i) {
    body <- if (is.null(wrapped)) wrap_value(vals[[i]]) else
      wrapped[[if (length(wrapped) == 1L) 1L else i]]
    c(paste0(keys[i], "  ", body[1]),
      if (length(body) > 1L) paste0(lead, body[-1]))
  }))
}

# ------------- pr_head ------------------------------------------------------

#' Header line for a print method
#'
#' Print a class label on a solid background followed by a grey one-line
#' summary: the first line of an S3 print method.
#'
#' @param class Character. Label shown on the chip, usually
#'   \code{class(x)[1]}.
#' @param ... Pieces of the summary, joined by a middle dot. \code{NULL},
#'   \code{NA} and empty strings are dropped, so optional pieces can be
#'   passed as \code{if (cond) "text"}. Numbers show as \code{print()}
#'   shows them, factors and dates as their labels. SPSS user-missing values
#'   are omitted; explicit missing factor levels remain as \code{<NA>}.
#' @param bg,fg Background and text colour of the chip: anything
#'   \code{cli::make_ansi_style()} accepts, i.e. an ANSI colour name such as
#'   \code{"blue"} or \code{"br_white"}, an R colour name or a hex code.
#'   Without colour (knitted documents, log files) the label prints as
#'   \code{<class>}.
#'
#' @details A line longer than the console is cut with an ellipsis.
#'
#' @return The printed line, invisibly.
#'
#' @examples
#' pr_head("sens_res", 'method = "cox"', "tipr 1.0.2", "n = 2,314")
#'
#' @export
#' @family print helpers
pr_head <- function(class, ..., bg = "blue", fg = "br_white") {
  if (!is.character(class) || !is.null(dim(class)) || length(class) != 1L || is.na(class))
    cli::cli_abort("{.arg class} must be a single non-missing character string.")
  # piece by piece: unlist() would turn a factor into its codes and a date
  # into a day count
  parts <- unlist(lapply(list(...), ._as_text), use.names = FALSE)
  if (anyNA(parts) || "" %in% parts) parts <- parts[!is.na(parts) & nzchar(parts)]
  parts <- ._pr_escape(parts)
  line  <- ._pr_label(class, cli::make_ansi_style(bg, bg = TRUE),
                      cli::make_ansi_style(fg))
  if (length(parts)) {
    line <- paste(line, cli::col_grey(paste(parts, collapse = " \u00b7 ")))
  }
  ._pr_out(cli::ansi_strtrim(line, console_width()))
}

# ------------- pr_kv --------------------------------------------------------

#' Aligned key-value block for a print method
#'
#' Print one \code{key  value} line per element, keys in grey and aligned by
#' their display width, so Chinese or other wide-character keys line up.
#'
#' @param x A named list or named vector. Classed vector elements retain
#'   their types when split into fields. \code{NULL} elements are dropped,
#'   so optional settings can be passed as they are; atomic values are
#'   joined with \code{", "} (the first 20 items, then the count;
#'   numbers as \code{print()} shows them) and
#'   other objects are described by type and size, e.g.
#'   \code{<data.frame 6 x 11>} or \code{<lm>}. Long values
#'   wrap at the console width under the value column, as do the lines of a
#'   value that contains newlines, preserving ANSI styles. Long keys are
#'   shortened to reserve space for their values.
#'   SPSS user-missing values display as \code{NA}; explicit missing factor
#'   levels display as \code{<NA>}.
#' @param indent Non-negative integer. Spaces before each key (default 2).
#'   Must leave at least four console columns for the key and value.
#'
#' @return The printed lines, invisibly.
#'
#' @examples
#' pr_kv(list(treat = "Surgery", outcome = "Surv(time, DSS)",
#'            conf_level = 0.95, instrument = NULL))
#'
#' @export
#' @family print helpers
pr_kv <- function(x, indent = 2) {
  ._pr_count(indent, "indent")
  if (console_width() - indent < 4L) {
    cli::cli_abort("{.arg indent} must leave at least four columns for a key and value.")
  }
  lines <- ._kv_lines(x, width = console_width() - indent)
  if (length(lines)) lines <- paste0(strrep(" ", indent), lines)
  ._pr_out(lines)
}

# ------------- pr_section ---------------------------------------------------

#' Section rule for a print method
#'
#' Print a thin grey rule led by a bold title, to separate the blocks of a
#' print method.
#'
#' @param title Character. Section title.
#' @param width Positive integer. Rule width in characters; \code{NULL} uses
#'   the console width, capped at 80 so the rule does not stretch across
#'   wide consoles. A title too long for the rule is cut with an ellipsis.
#'
#' @return The printed line, invisibly.
#'
#' @examples
#' pr_section("Effect ranges")
#'
#' @export
#' @family print helpers
pr_section <- function(title, width = NULL) {
  ._pr_count(width, "width", lower = 1L, null = TRUE)
  if (!is.character(title) || !is.null(dim(title)) || length(title) != 1L || is.na(title))
    cli::cli_abort("{.arg title} must be a single non-missing character string.")
  title <- ._pr_escape(title)
  width <- width %||% min(console_width(), 80L)
  # keep two line characters on each side of the title
  title <- ._pr_trim(title, max(1L, width - 6L))
  line  <- cli::rule(left = cli::style_bold(title), line_col = cli::col_grey,
                     width = width)
  ._pr_out(as.character(line))
}

# ------------- pr_note ------------------------------------------------------

#' Grey note line for a print method
#'
#' Print a grey italic \code{# ...} line for caveats and next steps, such as
#' the plotting call that suits the printed result.
#'
#' The text goes through \code{cli::format_inline()}: \code{{x}} is
#' interpolated from \code{.envir}, inline markup such as \code{{.code ...}}
#' and \code{{.fn ...}} is styled, and in consoles that support hyperlinks
#' (recent RStudio versions) \code{{.run pkg::fun(x)}} and
#' \code{{.help pkg::fun}} become clickable links. Double literal braces, as
#' in \code{"{{x}}"}. Text that cli cannot parse, such as data that
#' contains braces, is printed as written instead of failing the print.
#' Long notes wrap at the console width, every line starting with \code{#};
#' a \code{"\\n"} starts a new line. Unbroken text also wraps by display width.
#' Combining marks and multi-code-point emoji stay together during wrapping.
#' No supplied pieces print nothing; an explicit empty string prints only
#' the comment marker.
#'
#' @param ... Character pieces of the note, pasted together.
#' @param .envir Environment in which \code{{}} expressions are evaluated;
#'   defaults to the caller.
#'
#' @return The printed line, invisibly.
#'
#' @examples
#' n_panel <- 2
#' pr_note("RV / xRV are partial R2; E-values are risk-ratio multipliers.")
#' pr_note("Plot with {.run causalR::plt_sens(res)} ({n_panel} panels)")
#'
#' @export
#' @family print helpers
pr_note <- function(..., .envir = parent.frame()) {
  raw  <- paste0(...)
  if (!length(raw)) return(._pr_out(character()))
  # line by line: format_inline() and ansi_strwrap() would join the lines
  segs <- raw
  if (any(grepl("\n", raw, fixed = TRUE))) {
    raw <- gsub("\r\n", "\n", raw, fixed = TRUE)
    segs <- unlist(lapply(cli::ansi_strsplit(raw, "\n", fixed = TRUE),
                          function(s) if (length(s)) s else ""))
  }
  width <- max(1L, console_width() - 2L)
  body <- unlist(lapply(segs, function(s) {
    text <- if (grepl("[{}]", s)) {
      tryCatch(cli::format_inline(s, .envir = .envir), error = function(e) s)
    } else s
    if (nzchar(cli::ansi_strip(text))) ._pr_wrap(text, width = width)
    else ""
  }))
  ._pr_out(cli::col_grey(cli::style_italic(paste("#", body))))
}

# ------------- pr_badge -----------------------------------------------------

#' Two-part key-value badge
#'
#' Build badges in the style of a status badge: the key on dark grey, the
#' value on a colour that can carry its meaning (e.g. red for a violated
#' assumption). Unlike the other print helpers, \code{pr_badge()} returns the
#' strings without printing them, so several badges can share a line.
#'
#' @param key,value Keys and values, recycled to a common length (equal
#'   lengths, or length 1). Values are converted with \code{as.character()};
#'   SPSS user-missing values display as \code{NA}.
#'   Explicit missing factor levels display as \code{<NA>} categories.
#'   Layout controls in keys and values are escaped.
#' @param bg,fg Background and text colour of the value part: anything
#'   \code{cli::make_ansi_style()} accepts, as in \code{\link{pr_head}()}.
#'
#' @return A character vector of badges, one per key; without colour
#'   they read \code{[key: value]}.
#'
#' @examples
#' cat(pr_badge("model", "cox"), pr_badge("n", "2,314", bg = "green"),
#'     pr_badge("PH", "violated", bg = "red"), "\n")
#'
#' @export
#' @family print helpers
pr_badge <- function(key, value, bg = "blue", fg = "br_white") {
  for (arg in c("key", "value")) {
    if (!is.null(dim(get(arg)))) cli::cli_abort("{.arg {arg}} must be a vector without dimensions.")
  }
  key <- ._pr_restore(key)
  value <- ._pr_restore(value)
  if (inherits(key, "haven_labelled_spss")) key[is.na(key)] <- NA
  if (inherits(value, "haven_labelled_spss")) value[is.na(value)] <- NA
  n <- max(length(key), length(value))
  if (!all(c(length(key), length(value)) %in% c(1L, n))) {
    cli::cli_abort("{.arg key} and {.arg value} must have the same length, or length 1.")
  }
  if (n == 0L) return(character())
  key <- ._pr_escape(if (is.factor(key)) ._as_text(key) else as.character(key))
  value <- ._pr_escape(if (is.factor(value)) ._as_text(value) else as.character(value))
  if (!._pr_colour()) {
    return(sprintf("[%s: %s]", rep_len(key, n), rep_len(value, n)))
  }
  if (!length(key) %in% c(1L, n)) key <- rep_len(key, n)
  if (!length(value) %in% c(1L, n)) value <- rep_len(value, n)
  white <- cli::make_ansi_style("br_white")
  paste0(._chip(key, cli::make_ansi_style("grey30", bg = TRUE), white),
         ._chip(value, cli::make_ansi_style(bg, bg = TRUE), cli::make_ansi_style(fg)))
}

# ------------- pr_table -----------------------------------------------------

# Read formatted numbers back using the decimal mark chosen by formatC().
._pr_decimal_number <- function(text) {
  mark <- getOption("OutDec", ".")
  if (!identical(mark, ".")) text <- sub(mark, ".", text, fixed = TRUE)
  suppressWarnings(as.numeric(text))
}

# P values -> cells: numbers take stat_pval()'s "<0.001" wording, with more
# decimals where it would round up to 0.05 or 0.01, text keeps its own; bold
# red below 0.001, red below 0.05, grey otherwise. A text bound is significant
# only when every possible value it describes is below the relevant cut-off.
._p_cells <- function(v) {
  numeric_input <- is.numeric(v)
  if (numeric_input) {
    num <- v
    txt <- stat_pval(v, mode = "pvalue")
    smallest <- if (!is.object(v) && length(v)) min(Inf, v, na.rm = TRUE)
    tiny <- if (is.object(v)) which(v < 0.001)
    if (length(tiny)) txt[tiny] <- "<0.001"
    # a value just under 0.05 or 0.01 rounds up to it (0.0499 -> "0.050"):
    # more decimals, so the text agrees with its colour and stars
    largest <- if (!is.null(smallest) && length(v) >= 1024L &&
      (is.na(v[[1L]]) || v[[1L]] < 0.0095) &&
      (is.na(v[[length(v)]]) || v[[length(v)]] < 0.0095) &&
      (is.na(v[[length(v) %/% 2L]]) || v[[length(v) %/% 2L]] < 0.0095)) max(-Inf, v, na.rm = TRUE)
    below_edges <- !is.null(largest) && largest < 0.0095
    candidates <- if (!below_edges && (is.null(smallest) ||
                                      (!is.integer(v) && !isTRUE(smallest >= 0.05)))) {
      if (isTRUE(smallest >= 0.0495)) which(v < 0.05) else
        if (isTRUE(smallest >= 0.01)) which(v >= 0.0495 & v < 0.05) else
        which((v >= 0.0495 & v < 0.05) | (v >= 0.0095 & v < 0.01))
    }
    repeated <- NULL
    if (!is.object(v) && length(candidates) >= 1024L) {
      first <- candidates[seq.int(1L, length(candidates), length.out = 64L)]
      if (length(unique(v[first])) < 32L) {
        values <- if (length(candidates) == length(v) && is.null(attributes(v))) v else v[candidates]
        keys <- if (values[[1L]] == values[[length(values)]] &&
                    (if (length(candidates) == length(v)) smallest else min(values)) == max(values)) {
          values[[1L]]
        } else unique(values)
        if (length(keys) < length(values) / 2L) {
          at <- if (length(keys) == 1L) candidates[1L] else candidates[match(keys, values)]
          repeated <- list(rows = candidates, at = at,
                           id = if (length(keys) > 1L) match(values, keys))
          candidates <- at
        }
      }
    }
    for (d in 4:18) {
      if (!length(candidates)) break
      complete <- length(candidates) == length(v) && !is.object(v) && is.null(attributes(v))
      shown <- ._pr_decimal_number(if (complete) txt else txt[candidates])
      values <- if (complete) v else v[candidates]
      refine <- if (isTRUE(smallest >= 0.01)) {
        !is.na(shown) & shown >= 0.05
      } else {
        !is.na(shown) & ((values < 0.05 & shown >= 0.05) |
                         (values < 0.01 & shown >= 0.01))
      }
      if (is.object(v) || !isTRUE(all(refine))) {
        if (!any(refine)) break
        candidates <- candidates[refine]
        values <- v[candidates]
      }
      rendered <- formatC(values, format = "f", digits = d)
      if (complete && length(candidates) == length(txt)) txt <- rendered else
        txt[candidates] <- rendered
    }
    if (!is.null(repeated)) {
    text <- txt[repeated$at]
    if (length(repeated$rows) == length(txt) && is.null(attributes(txt))) {
      txt <- if (is.null(repeated$id)) rep.int(text, length(txt)) else text[repeated$id]
    } else txt[repeated$rows] <- if (is.null(repeated$id)) text else text[repeated$id]
    }
    if (isTRUE(smallest >= 0.05)) {
      if (anyNA(txt)) txt[is.na(txt)] <- "NA"
      txt <- as.character(._pr_escape(txt))
      return(if (._pr_colour()) as.character(cli::col_grey(txt)) else txt)
    }
    if (!is.null(largest) && largest < 0.001 && !anyNA(v)) {
      return(if (._pr_colour()) as.character(cli::style_bold(cli::col_red(txt))) else paste0(txt, "***"))
    }
    if (below_edges && smallest >= 0.001 && !anyNA(v) && !._pr_colour()) {
      return(paste0(._pr_escape(txt), "**"))
    }
    valid <- if (!is.object(num) && !anyNA(num)) TRUE else !is.na(num)
  } else {
    txt <- .trim_pvalue_space(if (is.character(v) && is.null(attributes(v))) v else as.character(v))
    if (length(txt) > 1024L && (anyDuplicated(txt[seq_len(128L)]) ||
        anyDuplicated(txt[seq.int(1L, length(txt), length.out = 128L)])) &&
        ._pr_shared_encoding(txt)) {
      n <- length(txt)
      first <- txt[[1L]]
      if (identical(first, txt[[n]]) && identical(first, txt[[n %/% 2L]]) &&
          (if (is.na(first)) all(is.na(txt)) else
            grepl("^[ -~]*$", first, useBytes = TRUE) && isTRUE(all(txt == first)))) {
        return(rep.int(._p_cells(first), n))
      }
      probe <- seq.int(1L, n - 1L, length.out = 32L)
      left <- txt[probe]
      right <- txt[probe + 1L]
      if (sum((left == right) | (is.na(left) & is.na(right)), na.rm = TRUE) >= 24L &&
          "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
        sizes <- getExportedValue("vctrs", "vec_run_sizes")(txt)
        if (length(sizes) < n / 4L) {
          heads <- txt[cumsum(sizes) - sizes + 1L]
          if (!any(Encoding(heads) == "bytes") && all(validEnc(heads))) {
            keys <- if (length(heads) == 2L) heads else unique(heads)
            cells <- ._p_cells(keys)
            if (length(keys) != length(heads)) cells <- cells[match(heads, keys)]
            return(rep.int(cells, sizes))
          }
        }
      }
      keys <- unique(txt)
      if (length(keys) < length(txt) / 2L) {
        cells <- ._p_cells(keys)
        return(if (length(keys) == 1L) rep.int(cells, length(txt)) else cells[match(txt, keys)])
      }
    }
    number <- "[+-]?(?:[0-9]+(?:\\.[0-9]*)?|\\.[0-9]+)(?:[eE][+-]?[0-9]+)?"
    bound <- "(?:[<>]=?|[\u2264\u2265])"
    normalized <- .normalize_pvalue_exponent(txt)
    valid <- grepl(paste0("^(?:", bound, "[\\h\\v]*)?", number, "$"), normalized, perl = TRUE)
    if (!any(valid)) {
      if (anyNA(txt)) txt[is.na(txt)] <- "NA"
      txt <- ._pr_escape(txt)
      return(if (._pr_colour()) as.character(cli::col_grey(txt)) else as.character(txt))
    }
    parsed <- if (all(valid)) normalized else replace(normalized, !valid, NA_character_)
    prefix <- regexpr(paste0("^(", bound, ")[\\h\\v]*"), parsed, perl = TRUE)
    bounded <- which(prefix > 0L)
    op <- ""
    decimal <- parsed
    if (length(bounded)) {
      ends <- attr(prefix, "capture.length")
      widths <- attr(prefix, "match.length")
      if (length(bounded) == length(parsed)) {
        op <- substring(parsed, 1L, ends[, 1L])
        decimal <- substring(parsed, widths + 1L)
      } else {
        op <- rep.int("", length(parsed))
        bound_text <- parsed[bounded]
        op[bounded] <- substring(bound_text, 1L, ends[bounded, 1L])
        decimal[bounded] <- substring(bound_text, widths[bounded] + 1L)
      }
    }
    parts <- suppressWarnings(.pvalue_decimal_parts(decimal))
    mantissa <- parts$mantissa
    exponent <- parts$exponent
    signed <- grep("^[+-]", mantissa)
    negative <- FALSE
    if (length(signed)) {
      negative <- startsWith(mantissa, "-")
      if (length(signed) == length(mantissa)) {
        mantissa <- substring(mantissa, 2L)
      } else mantissa[signed] <- substring(mantissa[signed], 2L)
    }
    dots <- regexpr(".", mantissa, fixed = TRUE)
    dotted <- if (!isTRUE(min(dots) > 0L)) which(dots > 0L)
    if (is.null(dotted)) {
      places <- nchar(mantissa, type = "bytes") - dots
    } else {
      places <- integer(length(mantissa))
      if (length(dotted)) places[dotted] <- nchar(mantissa[dotted], type = "bytes") - dots[dotted]
    }
    coefficient <- mantissa
    if (is.null(dotted)) {
      coefficient <- gsub(".", "", mantissa, fixed = TRUE)
    } else if (length(dotted)) {
      coefficient[dotted] <- gsub(".", "", mantissa[dotted], fixed = TRUE)
    }
    coefficient <- sub("^0+", "", coefficient)
    zero <- coefficient == ""
    power <- exponent - places + nchar(coefficient) - 1L
    unit_power <- power == 0
    strict <- if (length(bounded) && "<" %in% op) op == "<"
    check_one <- any(unit_power, na.rm = TRUE)
    significant <- if ((check_one || !is.null(strict)) && any(endsWith(coefficient, "0"), na.rm = TRUE)) {
      sub("0+$", "", coefficient)
    } else coefficient
    digit <- suppressWarnings(as.integer(substr(significant, 1L, 1L)))
    one <- if (check_one) unit_power & significant == "1" else FALSE
    if (length(signed)) valid <- valid & (!negative | zero)
    valid <- valid & (zero | power < 0 | one)
    if (length(bounded)) {
      if (is.null(strict) || !all(strict)) valid <- valid & op %in% c("", "<", "<=", "\u2264")
      if (!is.null(strict) && any(zero, na.rm = TRUE)) valid <- valid & !(strict & zero)
    }
  }
  below <- function(cut) {
    if (numeric_input) return(if (isTRUE(valid)) num < cut else valid & num < cut)
    # Decimal endpoints can differ from a cut-off after parsing as doubles.
    cut_power <- if (cut == 0.001) -3L else -2L
    cut_digit <- if (cut == 0.05) 5L else 1L
    less <- zero | power < cut_power | (power == cut_power & digit < cut_digit)
    if (is.null(strict)) return(valid & less)
    equal <- power == cut_power & significant == as.character(cut_digit)
    valid & (less | (strict & equal))
  }
  strong <- if (numeric_input && isTRUE(smallest >= 0.001)) FALSE else below(0.001)
  sig <- if (isFALSE(strong)) below(0.05) else !strong & below(0.05)
  txt <- ._pr_escape(txt)
  if (anyNA(txt)) txt[is.na(txt)] <- "NA"
  # without colour, stars carry the significance instead
  if (!._pr_colour()) {
    if (length(strong) && isTRUE(all(strong))) return(paste0(txt, "***"))
    has_sig <- any(sig)
    if (!has_sig && !any(strong)) return(txt)
    stars <- character(length(txt))
    if (has_sig) {
      stars[sig] <- "*"
      if (!numeric_input || !isTRUE(smallest >= 0.01)) {
        two <- sig & below(0.01)
        if (any(two)) stars[two] <- "**"
      }
    }
    stars[strong] <- "***"
    return(paste0(txt, stars))
  }
  out <- as.character(cli::col_grey(txt))
  if (any(sig)) out[sig] <- cli::col_red(txt[sig])
  if (any(strong)) out[strong] <- cli::style_bold(cli::col_red(txt[strong]))
  out
}

#' Console table for a print method
#'
#' Print a data frame as an aligned plain-text table: a bold header, a grey
#' rule, then one line per row. Columns are aligned by display width, so
#' Chinese text lines up; P-value columns are coloured by significance, and
#' chosen rows can be highlighted.
#'
#' Cells are formatted as follows. P-value columns: numbers take the
#' \code{\link{stat_pval}(mode = "pvalue")} wording (\code{"<0.001"}),
#' a number just under 0.05 or 0.01 that this wording would round up to the
#' cut-off taking the decimals it needs (\code{0.0499}, not \code{0.050}),
#' text is kept as written, and values print bold red below 0.001, red below
#' 0.05 and grey otherwise. Text bounds receive significance styling only
#' when their comparison guarantees a value below the cut-off; lower bounds
#' and invalid numeric text receive none. Decimal text is compared without
#' rounding its endpoint to double precision. Other double columns are rounded to
#' \code{digits} decimals, or none when every value is whole; a column whose
#' smallest non-zero value would round to zero gets enough decimals for two
#' significant digits, at most six. Nonzero values still rounded to zero,
#' and numbers wider than the available line, use scientific notation.
#' Missing values
#' print as a grey \code{NA}; an explicit missing factor level displays as
#' \code{<NA>}. Matrix and array columns are described one row
#' at a time, retaining all components. Packed data-frame columns show each
#' row as a named list. List-column cells are described as in
#' \code{\link{pr_tree}()}, e.g. \code{<dbl 2> 1.1, 2.2}. Everything else
#' uses \code{as.character()}. Classed numeric and time-span columns use their
#' format methods, retaining integer64 digits and time units. The optional
#' packages bit64, haven and lubridate are loaded by namespace when their
#' stored types are encountered.
#' POSIXlt date-times display as equivalent POSIXct vectors.
#' Layout control characters in cells and column names are escaped so they
#' cannot introduce extra table rows or misalign columns. A missing column
#' name is displayed as \code{<NA>}.
#' Without colour (knitted documents, log files), P values carry stars
#' (\code{***} below 0.001, \code{**} below 0.01, \code{*} below 0.05),
#' highlighted rows start with \code{>} and missing text cells read
#' \code{<NA>}.
#'
#' @param data A data frame (tibbles included).
#' @param p_col Character. Names of the P-value columns, or \code{NULL}.
#' @param highlight Rows to highlight in black on light yellow: integer row
#'   numbers or a logical vector. Highlighted rows drop their other colours.
#'   Missing, fractional and non-finite selectors are rejected; zero and
#'   positions outside the displayed rows are ignored.
#' @param rownames Logical. Show the row names as a first, unnamed column,
#'   e.g. the terms of \code{as.data.frame(coef(summary(fit)))}, which are
#'   otherwise not shown (default \code{FALSE}).
#'   Displayed row names are never treated as P values.
#'   They can be shown even when there are no value columns.
#' @param n Non-negative integer. Rows to show (default 20); the rest are
#'   counted in a grey footer. \code{NULL} or \code{Inf} shows every row.
#' @param align Column alignment, recycled: \code{"left"}, \code{"right"}
#'   or \code{"center"}. \code{NULL} (default) right-aligns numeric and
#'   P-value columns and left-aligns the rest.
#' @param digits Integer from 0 to 324. Decimals for double columns (default 2).
#' @param width Positive integer. Line width the table must fit; \code{NULL}
#'   (default) uses the console width. The first column and the P-value
#'   columns always show. Long required headings and, when necessary, cells
#'   are cut with an ellipsis; the other columns follow while they fit, and the
#'   footer names those left out.
#' @param indent Non-negative integer. Spaces before each line (default 2).
#'   Uncoloured highlighted output reserves at least two columns, including
#'   its marker, even when a smaller indent is requested.
#'
#' @return The printed lines, invisibly.
#'
#' @examples
#' res <- data.frame(
#'   Variable = c("Age >= 55", "Male", "Multifocal"),
#'   HR = c(1.85, 1.25, 1.08),
#'   P = c(0.0003, 0.012, 0.21)
#' )
#' pr_table(res, p_col = "P", highlight = 1)
#'
#' @export
#' @family print helpers
pr_table <- function(data, p_col = NULL, highlight = NULL, rownames = FALSE,
                     n = 20, align = NULL, digits = 2, width = NULL, indent = 2) {
  if (!is.logical(rownames) || !is.null(dim(rownames)) ||
      length(rownames) != 1L || is.na(rownames))
    cli::cli_abort("{.arg rownames} must be TRUE or FALSE.")
  if (!is.null(p_col) && (!is.character(p_col) || !is.null(dim(p_col)) || anyNA(p_col)))
    cli::cli_abort("{.arg p_col} must be NULL or a character vector without missing values.")
  if (!is.null(align)) {
    if (!is.character(align) || !is.null(dim(align)) || !length(align) || anyNA(align))
      cli::cli_abort("{.arg align} must be NULL or a character vector of alignment choices.")
    align <- tryCatch(match.arg(align, c("left", "right", "center"), several.ok = TRUE),
      error = function(e) cli::cli_abort("{.arg align} must use left, right or center.", parent = e))
  }
  if (!is.data.frame(data)) {
    cli::cli_abort("{.arg data} must be a data frame, not {.obj_type_friendly {data}}.")
  }
  ._pr_count(n, "n", null = TRUE, infinite = TRUE)
  ._pr_count(digits, "digits")
  if (digits > 324L) cli::cli_abort("{.arg digits} must not exceed the formatC limit of 324.")
  ._pr_count(width, "width", lower = 1L, null = TRUE)
  ._pr_count(indent, "indent")
  if (!is.null(highlight) &&
      (!(is.numeric(highlight) || is.logical(highlight)) || is.object(highlight) ||
       !is.null(dim(highlight)) || anyNA(highlight) ||
       (is.integer(highlight) && length(highlight) && min(highlight) < 0L) ||
       (is.double(highlight) && length(highlight) &&
        (min(highlight) < 0 || !is.finite(max(highlight)) || any(highlight != trunc(highlight)))))) {
    cli::cli_abort("{.arg highlight} must be non-negative whole row numbers or a logical vector, without missing values.")
  }
  miss <- if (length(p_col)) setdiff(p_col, names(data))
  if (length(miss)) {
    cli::cli_abort("{.arg p_col} names column{?s} absent from {.arg data}: {.val {miss}}.")
  }
  if (!ncol(data) && !isTRUE(rownames)) return(._pr_out(character()))
  if ((inherits(data, "data.table") ||
       identical(class(data), c("tbl_df", "tbl", "data.frame"))) &&
      !is.null(n) && nrow(data) > n) {
    n_rows <- nrow(data)
    data <- as.data.frame(data[seq_len(n), , drop = FALSE])
  } else {
    if (!identical(class(data), "data.frame")) data <- as.data.frame(data)
    n_rows <- nrow(data)
    if (!is.null(n) && n_rows > n) data <- data[seq_len(n), , drop = FALSE]
  }
  is_p <- if (length(p_col)) names(data) %in% p_col else logical(ncol(data))
  # not automatic for character row names: rbind() of a named list leaves
  # "cox.1", "cox.2", which would become a column of their own
  if (isTRUE(rownames)) {
    data <- cbind(stats::setNames(data.frame(row.names(data)), " "), data)
    is_p <- c(FALSE, is_p)
  }
  colour <- ._pr_colour()
  at <- if (!length(highlight)) integer() else if (is.logical(highlight)) {
    if (length(highlight) > nrow(data)) highlight <- highlight[seq_len(nrow(data))]
    if (length(highlight) >= 32L && all(highlight)) seq_along(highlight) else which(highlight)
  } else if (!is.object(highlight) && length(highlight) &&
             isTRUE(highlight[[1L]] >= 1L && highlight[[length(highlight)]] <= nrow(data)) &&
             isFALSE(is.unsorted(highlight, strictly = TRUE))) {
    unname(highlight)
  } else {
    sort(unique(highlight[highlight >= 1L & highlight <= nrow(data)]))
  }
  if (!colour && length(at)) indent <- max(indent, 2L)
  avail <- (width %||% console_width()) - indent
  # The first column and every P-value column must fit.
  keep <- if (!length(p_col)) 1L else if (is_p[[1L]]) which(is_p) else c(1L, which(is_p))
  if (avail < length(keep)) {
    cli::cli_abort("The line width must leave at least one character per required column.")
  }
  render_column <- function(j) {
    v <- ._pr_restore(data[[j]])
    if (inherits(v, "POSIXlt")) v <- as.POSIXct(v)
    if (is_p[j]) return(._p_cells(v))
    if (is.data.frame(v)) {
      return(vapply(seq_len(nrow(v)), function(i) {
        ._obj_desc(as.list(v[i, , drop = FALSE]), width = 40, inside = TRUE)
      }, character(1)))
    }
    if (is.array(v)) {
      return(vapply(seq_len(nrow(v)), function(i) {
        at <- if (length(v)) seq.int(i, length(v), by = nrow(v)) else integer()
        ._obj_desc(v[at], width = 40)
      }, character(1)))
    }
    if (is.double(v) && is.numeric(v) && !is.object(v)) {
      n_values <- length(v)
      if (n_values >= 64L && is.na(v[[1L]]) && is.na(v[[n_values]]) &&
          (if (n_values >= 1024L) {
            min(Inf, v, na.rm = TRUE) == Inf && max(-Inf, v, na.rm = TRUE) == -Inf
          } else all(is.na(v)))) {
        return(rep.int(cli::col_grey("NA"), n_values))
      }
      bounds <- if (length(v)) c(min(v), max(v)) else c(Inf, -Inf)
      finite <- if (all(is.finite(bounds)) || !length(v)) TRUE else is.finite(v)
      fin <- if (length(finite) == 1L && isTRUE(finite)) v else {
        observed <- v[finite]
        bounds <- c(min(Inf, observed), max(-Inf, observed))
        observed
      }
      constant <- length(v) > 1024L && isTRUE(finite) && bounds[1L] == bounds[2L]
      whole <- digits == 0L || (all(bounds == trunc(bounds)) && (constant || all(fin == trunc(fin))))
      d <- if (whole) 0L else digits
      # 0.0003 would print as 0.00: give the column two significant digits.
      if (d > 0L) {
        lower <- bounds[1L]
        upper <- bounds[2L]
        smallest <- if (lower > 0) lower else if (upper < 0) -upper else {
          nonzero <- abs(fin[fin != 0])
          if (length(nonzero)) min(nonzero) else Inf
        }
        if (smallest < 0.5 * 10^-d) d <- min(6L, as.integer(ceiling(-log10(smallest))) + 1L)
      }
      # Sign-bit differences at zero can affect fixed-point output.
      sizes <- NULL
      distinct <- if (constant && bounds[1L] != 0) v[1L] else if (
        !constant && !(length(v) >= 1024L && isFALSE(is.unsorted(v, strictly = TRUE))) &&
        .pal_use_unique(v) && (bounds[[1L]] > 0 || bounds[[2L]] < 0 || !any(fin == 0))
      ) {
        if (length(v) >= 1024L && isTRUE(finite) &&
            "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
          probe <- seq.int(1L, length(v) - 1L, length.out = 32L)
          if (sum(v[probe] == v[probe + 1L]) >= 24L) {
            runs <- getExportedValue("vctrs", "vec_run_sizes")(v)
            if (length(runs) < length(v) / 4L) sizes <- runs
          }
        }
        if (is.null(sizes)) unique(v) else v[cumsum(sizes) - sizes + 1L]
      } else v
      txt <- if (length(distinct) < length(v) / 2) {
        formatted <- formatC(distinct, format = "f", digits = d)
        if (length(sizes)) rep.int(formatted, sizes) else
          if (length(distinct) == 1L) rep.int(formatted, length(v)) else formatted[match(v, distinct)]
      } else {
        formatC(v, format = "f", digits = d)
      }
      limit <- max(10L, avail)
      wide <- if (constant && length(distinct) == 1L) {
        if (nchar(txt[[1L]]) > limit) seq_along(txt) else integer()
      } else if (isTRUE(finite)) which(nchar(txt) > limit) else which(finite & nchar(txt) > limit)
      candidates <- if (getOption("OutDec") %in% c(".", ",")) {
        cutoff <- 0.5 * 10^-d
        if (length(fin) && !(constant && bounds[1L] == 0) && !(bounds[1L] > cutoff || bounds[2L] < -cutoff)) {
          which(finite & v != 0 & abs(v) <= cutoff)
        } else integer()
      } else {
        which(finite & v != 0)
      }
      zero <- if (length(candidates)) candidates[which(._pr_decimal_number(txt[candidates]) == 0)]
      scientific <- if (!length(wide)) zero else if (!length(zero)) wide else union(wide, zero)
      if (length(scientific)) {
        precision <- max(1L, min(digits, 15L))
        if (constant && length(scientific) == length(v)) {
          txt <- rep.int(formatC(v[[1L]], format = "e", digits = precision), length(v))
        } else {
          txt[scientific] <- formatC(v[scientific], format = "e", digits = precision)
        }
      }
    } else if (identical(class(v), "integer64")) {
      txt <- ._pr_escape(as.character(v))
      if (anyNA(txt)) txt[is.na(txt)] <- cli::col_grey("NA")
      return(txt)
    } else if (is.object(v) && (is.numeric(v) || inherits(v, "difftime"))) {
      txt <- format(v, trim = TRUE)
    } else if (is.list(v)) {
      # a list column: describe each cell, rather than deparse it (c(1.1, 2.2))
      txt <- vapply(v, ._obj_desc, character(1), width = 40)
    } else {
      txt <- ._pr_escape(._as_text(v))
      if (!anyNA(txt)) return(txt)
      return(ifelse(is.na(txt), if (!colour && !is.numeric(v)) "<NA>" else cli::col_grey("NA"), txt))
    }
    txt <- ._pr_escape(txt)
    if (!is.object(v) && !anyNA(v)) return(txt)
    ifelse(is.na(v), if (!colour && !is.numeric(v)) "<NA>" else cli::col_grey("NA"),
           txt)
  }

  previous <- previous_cells <- previous_p <- NULL
  format_column <- function(j) {
    value <- data[[j]]
    reusable <- length(value) >= 1024L && !is.object(value) && is.atomic(value) && is.null(dim(value))
    probability <- is_p[[j]]
    if (reusable && identical(probability, previous_p) &&
        rlang::is_reference(value, previous)) return(previous_cells)
    result <- render_column(j)
    if (reusable) {
      previous <<- value
      previous_p <<- probability
      previous_cells <<- result
    }
    result
  }

  headers <- names(data)
  if (anyNA(headers)) headers[is.na(headers)] <- "<NA>"
  headers <- ._pr_escape(headers)
  header_w <- if (length(headers) >= 128L && isTRUE(all(grepl("^[ -~]*$", headers, useBytes = TRUE)))) {
    nchar(headers, type = "bytes")
  } else cli::ansi_nchar(headers, type = "width")
  previous_column <- previous_width <- NULL
  column_width <- function(column) {
    reusable <- length(column) >= 128L
    if (reusable && rlang::is_reference(column, previous_column)) return(previous_width)
    widths <- if (reusable && all(grepl("^[ -~]*$", column, useBytes = TRUE))) {
      nchar(column, type = "bytes")
    } else cli::ansi_nchar(column, type = "width")
    width <- max(0L, widths)
    if (reusable) {
      previous_column <<- column
      previous_width <<- width
    }
    width
  }
  cells <- vector("list", ncol(data))
  cells[keep] <- lapply(keep, format_column)
  cell_w <- numeric(ncol(data))
  cell_w[keep] <- vapply(cells[keep], column_width, numeric(1))
  measured_w <- pmax(header_w, cell_w)
  col_w <- measured_w
  gap <- 2L
  if (length(keep) > 1L) gap <- min(gap, max(0L, floor((avail - length(keep)) / (length(keep) - 1L))))
  if (sum(col_w[keep]) + gap * (length(keep) - 1L) > avail) {
    # Shorten required headings before sacrificing P-value contents.
    required <- keep[-1L]
    for (j in required) {
      col_w[j] <- min(col_w[j], max(1L, cell_w[j]))
    }
    col_w[1] <- min(col_w[1], max(1L, avail - sum(col_w[required]) - gap * (length(keep) - 1L)))
    over <- sum(col_w[keep]) + gap * (length(keep) - 1L) - avail
    while (over > 0) {
      j <- keep[which.max(col_w[keep])]
      cut <- min(over, col_w[j] - 1L)
      col_w[j] <- col_w[j] - cut
      over <- over - cut
    }
  }
  optional <- if (length(keep) == length(cells)) integer() else setdiff(seq_along(cells), keep)
  remaining <- avail - sum(col_w[keep]) - gap * (length(keep) - 1L)
  fitted <- 0L
  for (j in optional) {
    if (header_w[j] + gap > remaining) break
    column <- format_column(j)
    needed <- max(header_w[j], column_width(column))
    if (needed + gap > remaining) break
    cells[[j]] <- column
    col_w[j] <- measured_w[j] <- needed
    fitted <- fitted + 1L
    remaining <- remaining - needed - gap
  }
  if (fitted) {
    keep <- if (fitted == length(optional)) seq_along(cells) else sort(c(keep, optional[seq_len(fitted)]))
  }
  aligned_cells <- lapply(keep, function(j) {
    text <- c(headers[j], cells[[j]])
    if (col_w[j] < measured_w[j]) text <- ._pr_trim(text, col_w[j])
    side <- if (is.null(align)) {
      if (is_p[j] || is.numeric(data[[j]])) "right" else "left"
    } else align[[(j - 1L) %% length(align) + 1L]]
    if (length(text) >= 129L && col_w[j] >= measured_w[j] &&
        isTRUE(all(grepl("^[ -~]*$", text, useBytes = TRUE)))) {
      gap <- col_w[j] - nchar(text, type = "bytes")
      if (max(gap) == 0L) return(text)
      return(switch(side, left = paste0(text, strrep(" ", gap)),
        right = paste0(strrep(" ", gap), text),
        center = paste0(strrep(" ", ceiling(gap / 2)), text, strrep(" ", floor(gap / 2)))))
    }
    cli::ansi_align(text, col_w[j], side)
  })
  aligned_rows <- if (length(aligned_cells) == 1L) aligned_cells[[1L]] else
    do.call(paste, c(aligned_cells, sep = strrep(" ", gap)))

  pad    <- strrep(" ", indent)
  header <- paste0(pad, cli::style_bold(aligned_rows[1L]))
  rule   <- paste0(pad, cli::col_grey(strrep(cli::symbol$line,
                                             sum(col_w[keep]) + gap * (length(keep) - 1))))
  r <- aligned_rows[-1L]
  body <- if (length(r)) paste0(pad, r) else character()
  if (length(at)) {
    body[at] <- if (colour) {
      hl_bg <- cli::make_ansi_style("#FFFF99", bg = TRUE)
      paste0(pad, hl_bg(cli::col_black(cli::ansi_strip(r[at]))))
    } else paste0(">", strrep(" ", max(indent - 1L, 1L)), r[at])
  }

  more <- function(k, what) {
    sprintf("%s %d more %s%s", cli::symbol$ellipsis, k, what, if (k == 1L) "" else "s")
  }
  dropped <- if (!fitted) optional else if (fitted < length(optional))
    optional[seq.int(fitted + 1L, length(optional))]
  foot <- c(if (n_rows > nrow(data)) more(n_rows - nrow(data), "row"),
            if (length(dropped)) paste0(more(length(dropped), "column"), ": ",
                                          toString(headers[dropped])))
  if (length(foot)) {
    foot <- paste0(pad, cli::col_grey(._pr_wrap(
      paste("#", paste(foot, collapse = "; ")), width = avail, exdent = 2)))
  }
  ._pr_out(c(header, rule, body, foot))
}

# ------------- pr_tree ------------------------------------------------------

# Rendered tables and pages that are lists underneath: opening them shows
# their internals (a gt table has some 20 `_data`, `_styles`, ... fields),
# not the result's parts, so they stay closed like data frames and plots.
._tree_leaf <- c("gt_tbl", "fmt_page", "shiny.tag.list")

# Short description of an object: "<tibble 12 x 7>", "<ggplot>"; atomic
# values follow their type, e.g. <chr> "cox" or <chr 3> "Age", "Sex", "Stage"
# (the first 10 values, the description cut to `width` characters). With
# `colour`, the type and size are grey and NA red, values in the text colour;
# with `inside`, a container that stays closed previews what it holds.
._obj_desc <- function(v, width = 80, colour = FALSE, inside = FALSE) {
  v <- ._pr_restore(v)
  g <- if (colour) cli::col_grey else identity
  if (is.null(v)) return(g("<NULL>"))
  big <- function(n) format(n, big.mark = ",", decimal.mark = ".", scientific = FALSE, trim = TRUE)
  # values as text: strings quoted, a labelled value with its label
  # ("1 [Male]"), NA red with `colour`
  text_of <- function(first, labs = attr(first, "labels", exact = TRUE)) {
    first <- ._pr_restore(first)
    missing <- if (is.object(first) || anyNA(first)) is.na(first)
    vals <- if (is.character(first)) {
      encodeString(first, quote = "\"")
    } else if (is.factor(first)) {
      encodeString(as.character(first))
    } else if ((is.integer(first) || is.logical(first)) && !is.object(first)) {
      as.character(first)
    } else if (is.numeric(first) && !is.object(first)) {
      # format() keeps the integer part, which signif() rounded (1234.5678
      # showed as 1230, 123456L as 123000)
      vapply(first, format, character(1), digits = 3)
    } else {
      vapply(seq_along(first), function(i) format(first[i]), character(1))
    }
    vals[missing] <- "NA"
    if (length(names(labs))) {
      hit  <- names(labs)[match(unclass(first), unclass(labs))]
      labelled <- which(!is.na(hit))
      if (length(missing)) labelled <- labelled[!missing[labelled]]
      if (length(labelled) && length(labelled) == length(vals)) {
        vals <- sprintf("%s [%s]", vals, ._pr_escape(hit))
      } else if (length(labelled)) {
        vals[labelled] <- sprintf("%s [%s]", vals[labelled], ._pr_escape(hit[labelled]))
      }
    }
    if (colour && length(missing)) vals[missing] <- cli::col_red(vals[missing])
    vals
  }
  # a POSIXlt time is a list underneath; show the time it holds
  if (inherits(v, "POSIXlt")) v <- as.POSIXct(v)
  cls <- ._pr_escape(class(v)[1])
  if (is.data.frame(v)) {
    lab  <- if (inherits(v, "tbl_df")) "tibble" else cls
    head <- sprintf("<%s %s x %s>", lab, big(nrow(v)), big(ncol(v)))
    if (!inside || !ncol(v)) return(g(head))
    # its column names, as far as the line goes
    room <- max(width - cli::ansi_nchar(head, type = "width") - 1L, 10L)
    # Even empty names contribute a two-column separator.
    return(paste(g(head), cli::ansi_strtrim(paste(._pr_escape(utils::head(names(v), ceiling(room / 2) + 2L)), collapse = g(", ")), room)))
  }
  if (!is.null(dim(v))) {
    # an atomic matrix or table with its element type: <int matrix 2 x 3>
    abbr <- if (is.atomic(v)) {
      vctrs::vec_ptype_abbr(vector(typeof(v)))
    }
    return(g(sprintf("<%s %s>", paste(c(abbr, cls), collapse = " "),
                     paste(big(dim(v)), collapse = " x "))))
  }
  if (is.function(v)) {
    # its arguments, as lobstr::tree() shows them; args() reads a primitive's
    a <- names(formals(if (is.primitive(v)) args(v) else v))
    if (length(a) > 4L) a <- c(a[1:4], cli::symbol$ellipsis)
    return(g(if (is.null(a) && is.primitive(v)) "<fn>" else
      sprintf("<fn(%s)>", paste(._pr_escape(a), collapse = ", "))))
  }
  # a classed environment, such as an R6 learner, is named by its class
  if (is.environment(v)) return(g(if (is.object(v)) sprintf("<%s>", cls) else "<env>"))
  if (is.list(v)) {
    if (is.object(v) && (!inherits(v, "list") || inherits(v, ._tree_leaf))) {
      return(g(sprintf("<%s>", cls)))
    }
    head <- sprintf("<%s %s>", if (is.object(v)) cls else "list", big(length(v)))
    nm   <- names(v)
    if (!inside || is.null(nm) || !length(v)) return(g(head))
    # its names, each single atomic value after its name, as far as the line goes
    items <- vapply(seq_len(min(length(v), 20L)), function(i) {
      key <- if (is.na(nm[i]) || !nzchar(nm[i])) sprintf("[[%d]]", i) else ._pr_escape(nm[i])
      e   <- v[[i]]
      if (is.atomic(e) && length(e) == 1L && is.null(dim(e))) {
        paste(g(paste(key, "=")), text_of(e))
      } else key
    }, character(1))
    room <- max(width - cli::ansi_nchar(head, type = "width") - 1L, 10L)
    return(paste(g(head), cli::ansi_strtrim(paste(items, collapse = g(", ")), room)))
  }
  if (is.atomic(v)) {
    # vctrs names classed vectors as well: drtn, dbl+lbl, int64, ord
    abbr <- ._pr_escape(tryCatch(vctrs::vec_ptype_abbr(v), error = function(e) typeof(v)))
    # as many values as the line could hold, as vctrs takes half its width
    first <- utils::head(v, max(10L, ceiling(width / 2)))
    vals  <- text_of(first, attr(v, "labels", exact = TRUE))
    # a named value with its name
    nm <- names(first)
    if (!is.null(nm)) {
      named <- which(!is.na(nm) & nzchar(nm))
      if (length(named) && length(named) == length(vals)) {
        vals <- paste(g(paste(._pr_escape(nm), "=")), vals)
      } else if (length(named)) {
        vals[named] <- paste(g(paste(._pr_escape(nm[named]), "=")), vals[named])
      }
    }
    # a factor with its number of levels, as str() gives it
    lev  <- if (is.factor(v)) {
      sprintf(", %s level%s", big(nlevels(v)), if (nlevels(v) == 1L) "" else "s")
    } else ""
    head <- if (length(v) == 1L) sprintf("<%s%s>", abbr, lev) else
      sprintf("<%s %s%s>", abbr, big(length(v)), lev)
    if (!length(vals)) return(g(head))
    room <- max(width - cli::ansi_nchar(head, type = "width") - 1L, 10L)
    text <- paste(vals, collapse = g(", "))
    # values left out show even when the ones taken fit
    if (length(v) > length(first)) text <- paste0(text, g(", "), cli::symbol$ellipsis)
    return(paste(g(head), cli::ansi_strtrim(text, room)))
  }
  if (is.language(v)) {
    abbr <- if (inherits(v, "formula")) "formula" else if (is.name(v)) "sym" else
      if (is.expression(v)) "expr" else "call"
    room <- max(width - nchar(abbr) - 3L, 10L)
    text <- paste(deparse(v, width.cutoff = 500L, nlines = ceiling(room)), collapse = " ")
    return(paste(g(sprintf("<%s>", abbr)), cli::ansi_strtrim(text, room)))
  }
  g(sprintf("<%s>", cls))
}

#' Structure tree of a nested result object
#'
#' Print the elements of a list-based result as a tree, each with a short
#' description such as \code{<tibble 12 x 7>},
#' \code{<chr 3> "Age", "Sex", "Stage"} or \code{<ggplot>}; clearer than
#' \code{str()} for the nested lists that analysis functions return. Atomic
#' vectors show their first values, as many as fit the console width, a data
#' frame its column names, and a list left closed at \code{max_depth} its
#' names with the value of each single one (an unnamed list an ellipsis).
#' POSIXlt date-times display as equivalent POSIXct vectors.
#' Sibling names line up in a column. Types and sizes are grey, values in the
#' text colour with \code{NA} in red, and the names of elements that hold
#' others bold; a classed list starts with its class as a chip.
#' Closed previews restore methods for stored classed values; SPSS
#' user-missing values display as \code{NA}.
#'
#' The object passed in always opens: a model fit lists its components, a
#' data frame its columns and an S4 object its slots (as \code{@name}),
#' including inherited \code{.Data} storage. Below
#' it the tree descends into plain lists and into classed objects that also
#' inherit from \code{"list"} (as \code{c("eff_res", "list")} does). Data
#' frames, plots and other objects are leaves, and so are gt tables, RegR
#' pages and htmltools tag lists, which are lists underneath; R6 and other
#' classed environments show their class. Attributes other than names,
#' class, dimensions, row names, srcref and those a type keeps for itself
#' (factor levels, a time zone, value labels) are listed under an open node,
#' marked \code{attr}, and named at the end of a closed node's line as
#' \code{[attr: name]}.
#'
#' @param x A list or list-based object.
#' @param max_depth Non-negative integer, or \code{Inf}. Levels below the
#'   root to show (default 3).
#' @param max_items Non-negative integer, or \code{Inf}. Elements per node
#'   before the rest are
#'   summarised as "... n more", with their names (default 20).
#' @param max_lines Non-negative integer, or \code{Inf}. Lines shown in all
#'   (default 200); a grey footer counts the rest.
#' @param attrs Logical. Show extra attributes (default \code{TRUE}).
#'
#' @return The printed lines, invisibly.
#'
#' @examples
#' res <- structure(
#'   list(Overall = list(table = data.frame(term = "Age", HR = 1.8),
#'                       method = "cox"),
#'        Subgroup = data.frame(term = c("Male", "Female"), HR = c(1.2, 1.4))),
#'   class = c("eff_res", "list"),
#'   analysis = list(n = 120, outcome = "DSS")
#' )
#' pr_tree(res)
#'
#' @export
#' @family print helpers
pr_tree <- function(x, max_depth = 3, max_items = 20, max_lines = 200,
                    attrs = TRUE) {
  if (!is.logical(attrs) || !is.null(dim(attrs)) || length(attrs) != 1L || is.na(attrs))
    cli::cli_abort("{.arg attrs} must be TRUE or FALSE.")
  ._pr_count(max_depth, "max_depth", infinite = TRUE)
  ._pr_count(max_items, "max_items", infinite = TRUE)
  ._pr_count(max_lines, "max_lines", infinite = TRUE)
  width <- console_width()
  x <- ._pr_restore(x)
  if (inherits(x, "POSIXlt")) x <- as.POSIXct(x)
  drop_attr <- c("names", "class", "dim", "dimnames", "row.names", "srcref")
  descend <- function(v) {
    is.list(v) && !is.data.frame(v) && !inherits(v, ._tree_leaf) &&
      (!is.object(v) || inherits(v, "list"))
  }
  # the object asked about always opens: a model fit shows its components, a
  # data frame its columns and an S4 object its slots (as @name), which stay
  # closed further down
  opens <- function(v, depth) descend(v) || (depth == 0 && (is.list(v) || isS4(v)))
  parts <- function(v) {
    if (!isS4(v) || is.list(v)) return(v)
    s <- methods::slotNames(v)
    stats::setNames(lapply(s, function(a) methods::slot(v, a)),
                    if (length(s)) paste0("@", s) else character())
  }
  # attributes beyond those a type keeps for itself (factor levels, a time
  # zone, value labels, a formula's environment, S7 properties), as str()
  # lists them on every node
  standard <- c(drop_attr, "levels", "contrasts", "tzone", "units", "labels", "balanced",
                ".Environment", ".internal.selfref", "S7_class")
  extra <- function(v) {
    attrs <- names(attributes(v))
    if (!length(attrs) || isS4(v) || is.environment(v) || is.function(v)) return(character())
    properties <- if ("S7_class" %in% attrs)
      names(attr(attr(v, "S7_class", exact = TRUE), "properties", exact = TRUE))
    standard_attrs <- if (length(properties)) c(standard, properties) else standard
    if (all(attrs %in% standard_attrs)) return(character())
    a <- setdiff(attrs, standard_attrs)
    if (length(a) > 3L) c(a[1:3], cli::symbol$ellipsis) else a
  }
  rows <- new.env(parent = emptyenv())
  rows$records <- new.env(hash = TRUE, parent = emptyenv())
  rows$n  <- 0L
  add <- function(id, label, children = character()) {
    rows$records[[id]] <- list(label = label, children = children)
    id
  }
  # Lines are counted in the order the tree prints them. Within max_lines a
  # line is described ("show"); past it, it is only counted, except that a
  # line under a shown parent stays as an empty "stub", so the shown lines
  # keep the branch glyphs of the full tree. Describing and drawing every
  # node first took 3 s for a 20 x 20 x 20 list cut to 200 lines (2026-10-25).
  slot <- function(parent_shown) {
    rows$n <- rows$n + 1L
    if (rows$n <= max_lines) "show" else if (parent_shown) "stub" else "count"
  }
  node <- function(v, id, label, depth, how) {
    shown <- how == "show"
    kids <- character()
    if (depth < max_depth && opens(v, depth)) {
      p  <- parts(v)
      if (rows$n < max_lines) {
        nm <- names(p)
        sibling_count <- min(length(p), max_items)
        if (is.null(nm)) {
          take <- min(sibling_count, max_lines - rows$n)
          nm <- sprintf("[[%d]]", seq_len(take))
          wid <- nchar(nm, type = "width")
          pad <- if (sibling_count) min(nchar(sprintf("[[%d]]", sibling_count)), 18L) else 0L
        } else {
          take <- min(length(p), max_items + 50)
          nm <- nm[seq_len(take)]
          unnamed <- which(is.na(nm) | !nzchar(nm))
          if (length(unnamed)) nm[unnamed] <- sprintf("[[%d]]", unnamed)
          nm <- ._pr_escape(nm)
          # Pad sibling names to the same column, up to 18 characters.
          wid <- if (length(nm) >= 128L && all(grepl("^[ -~]*$", nm, useBytes = TRUE))) {
            nchar(nm, type = "bytes")
          } else cli::ansi_nchar(nm, type = "width")
          sibling_widths <- if (length(wid) == sibling_count) wid else wid[seq_len(sibling_count)]
          pad <- min(max(0L, sibling_widths), 18L)
        }
      }
      had_stub <- FALSE
      take_children <- min(length(p), max_items)
      kids <- character(min(take_children, max(0, max_lines - rows$n) + shown))
      displayed <- 0L
      checked_hidden <- FALSE
      for (k in seq_len(take_children)) {
        hidden <- rows$n >= max_lines && !is.object(p)
        terminal <- depth + 1L >= max_depth
        if (hidden && !checked_hidden && !terminal && take_children - k >= 31L) {
          checked_hidden <- TRUE
          terminal <- all(vapply(p[seq.int(k, take_children)], is.atomic, logical(1L)))
        }
        if (hidden && terminal) {
          rows$n <- rows$n + take_children - k + 1L
          if (shown && !had_stub) {
            displayed <- displayed + 1L
            kids[displayed] <- add(paste0(id, "/", k), "")
          }
          break
        }
        child <- p[[k]]
        h <- slot(shown)
        if (h == "stub") {
          if (had_stub) h <- "count" else had_stub <- TRUE
        }
        child_label <- ""
        if (h == "show") {
          expandable <- descend(child)
          closed <- !(expandable && depth + 1 < max_depth)
          # a closed node's attributes, which no attr line below it lists
          more <- if (closed && isTRUE(attrs)) extra(child) else character()
          tag  <- if (length(more)) {
            cli::col_cyan(sprintf("[attr: %s]", paste(._pr_escape(more), collapse = ", ")))
          } else ""
          room <- width - 2L * (depth + 1L) - max(wid[k], pad) - 1L -
            (if (nzchar(tag)) cli::ansi_nchar(tag, type = "width") + 1L else 0L)
          name <- if (expandable && length(child)) cli::style_bold(nm[k]) else nm[k]
          name <- paste0(name, strrep(" ", max(pad - wid[k], 0L)))
          child_label <- paste(name, ._obj_desc(child, room, colour = TRUE, inside = closed))
          if (nzchar(tag)) child_label <- paste(child_label, tag)
          # a list left unopened at max_depth; a named one previews its names
          if (depth + 1 >= max_depth && expandable && length(child) &&
              is.null(names(child))) {
            child_label <- paste(child_label, cli::col_grey(cli::symbol$ellipsis))
          }
          # what still overflows a narrow console (a type and an attribute tag
          # wider than the line) ends in an ellipsis; cli::tree() cut it bare
          child_label <- cli::ansi_strtrim(child_label,
                                           max(width - 2L * (depth + 1L), 10L))
        }
        child_id <- if (h == "count") "" else paste0(id, "/", k)
        kid <- node(child, child_id, child_label, depth + 1, h)
        if (h != "count") {
          displayed <- displayed + 1L
          kids[displayed] <- kid
        }
      }
      length(kids) <- displayed
      if (length(p) > max_items) {
        h <- slot(shown)
        if (h != "count") kids <- c(kids, add(paste0(id, "/more"), if (h == "show") {
          rest <- sprintf("%s %s more", cli::symbol$ellipsis,
                          format(length(p) - max_items, big.mark = ",", decimal.mark = "."))
          # the names left out, as far as the line goes
          if (!is.null(names(p))) {
            rest <- cli::ansi_strtrim(paste0(rest, ": ", paste(
                utils::head(nm[seq.int(max_items + 1L, length(nm))], 50L), collapse = ", ")),
              width - 2L * (depth + 1L))
          }
          cli::col_grey(rest)
        } else ""))
      }
      # an S4 object's attributes are its slots, listed above
      if (isTRUE(attrs) && !(isS4(v) && !is.list(v))) {
        attrs <- names(attributes(v))
        for (a in if (length(attrs)) setdiff(attrs, drop_attr)) {
          h <- slot(shown)
          if (h != "count") kids <- c(kids, add(paste0(id, "/@", a), if (h == "show") {
            name <- ._pr_escape(a)
            paste(cli::col_cyan("attr"), name, ._obj_desc(
              attr(v, a, exact = TRUE),
              width - 2L * (depth + 1L) - 6L - cli::ansi_nchar(name, type = "width"),
              colour = TRUE, inside = TRUE))
          } else ""))
        }
      }
    }
    if (how != "count") add(id, label, kids) else id
  }

  root_slot <- slot(FALSE)
  tree <- character()
  if (max_lines == 0L) {
    node(x, "x", "", 0, root_slot)
  } else {
    big <- function(n) format(n, big.mark = ",", decimal.mark = ".", scientific = FALSE, trim = TRUE)
    root_desc <- if (is.data.frame(x)) {
      cli::col_grey(sprintf("<%s %s x %s>", if (inherits(x, "tbl_df")) "tibble" else
        ._pr_escape(class(x)[1]), big(nrow(x)), big(ncol(x))))
    } else if (opens(x, 0)) {
      part_count <- if (is.list(x)) length(x) else length(methods::slotNames(x))
      cli::col_grey(sprintf("<%s %s>", if (is.list(x)) "list" else "S4", big(part_count)))
    } else {
      ._obj_desc(x, width - cli::ansi_nchar(class(x)[1], type = "width") - 3L,
                 colour = TRUE)
    }
    # the class as a chip for a classed list, a model fit or an S4 object; a
    # plain list, a vector or a data frame names its class in the description
    # already ("<list> <list 3>")
    if (opens(x, 0) && is.object(x) && !is.data.frame(x)) {
      root_desc <- paste(._pr_label(class(x)[1], cli::bg_blue, cli::col_br_white), root_desc)
    }
    root <- node(x, "x", root_desc, 0, root_slot)
    records <- as.list(rows$records, all.names = TRUE)
    tree <- as.character(cli::tree(data.frame(
      id = names(records), children = I(lapply(records, `[[`, "children")),
      label = vapply(records, `[[`, character(1), "label"), stringsAsFactors = FALSE
    ), root = root))
  }
  if (rows$n > max_lines) {
    # the argument that cut them, as rlang names what shows hidden frames
    tree <- c(tree[seq_len(max_lines)], ._pr_wrap(cli::col_grey(sprintf(
      "# %s %s more lines (max_lines = %d)", cli::symbol$ellipsis,
      format(rows$n - max_lines, big.mark = ",", decimal.mark = "."), max_lines)), width))
  }
  ._pr_out(tree)
}

# ------------- pr_box -------------------------------------------------------

#' Boxed summary for a print method
#'
#' Print a rounded box around key-value lines (as in \code{\link{pr_kv}()})
#' or plain lines, with an optional bold header in the top border and a grey
#' footer in the bottom one; suits a model specification such as outcome,
#' exposure, covariates and sample size.
#'
#' @param x A named list or named vector, shown as aligned key-value lines
#'   with \code{NULL} elements dropped, or an unnamed character vector, shown
#'   line by line. Embedded newlines start separate lines and retain ANSI
#'   styles. Missing plain lines display as \code{NA}.
#' @param header,footer Character, or \code{NULL} for none. Text set into
#'   the top and bottom border. Layout controls are escaped.
#' @param col Border colour: anything \code{cli::make_ansi_style()} accepts
#'   (default \code{"cyan"}).
#' @details Horizontal padding shrinks in very narrow consoles. A box needs
#'   at least three console columns, or five when border labels are supplied.
#'
#' @return The printed lines, invisibly. Nothing prints when \code{x} has no
#'   lines, e.g. when every element is \code{NULL}.
#'
#' @examples
#' pr_box(list(Outcome = "Surv(time, DSS)", Exposure = "Surgery (Yes vs No)",
#'             Adjust = "Age + Sex + Stage", N = "2,314 (412 events)"),
#'        header = "Cox model", footer = "adjusted")
#'
#' @export
#' @family print helpers
pr_box <- function(x, header = NULL, footer = NULL, col = "cyan") {
  # Keep the usual two-space padding while leaving room for narrow contents.
  width <- console_width()
  padding <- min(2L, max(0L, floor((width - 4L) / 2L)))
  avail <- max(1L, width - 2L - 2L * padding)
  lines <- if (is.character(x) && is.null(names(x))) {
    if (length(x) >= 128L && is.null(attributes(x)) && !anyNA(x) &&
        !any(grepl("^$|^ | $| {2}|[^ -~]", x, useBytes = TRUE)) &&
        max(nchar(x, type = "bytes")) <= avail) {
      x
    } else unlist(lapply(x, function(s) {
      if (is.na(s) || !grepl("\n", s, fixed = TRUE)) return(._pr_wrap(s, width = avail))
      s <- gsub("\r\n", "\n", s, fixed = TRUE)
      segs <- cli::ansi_strsplit(paste0(s, "\n"), "\n", fixed = TRUE)[[1]]
      unlist(lapply(segs, function(part) {
        if (nzchar(cli::ansi_strip(part))) ._pr_wrap(part, width = avail) else part
      }))
    }))
  } else {
    ._kv_lines(x, width = avail)
  }
  # cli::boxx() fails on no lines; an empty settings list prints nothing
  if (!length(lines)) return(._pr_out(character()))
  for (arg in c("header", "footer")) {
    value <- get(arg)
    if (!is.null(value) && (!is.character(value) || !is.null(dim(value)) || length(value) != 1L))
      cli::cli_abort("{.arg {arg}} must be NULL or a single character string.")
  }
  if (width < 3L) cli::cli_abort("The console must be at least three columns wide for a box.")
  if (!is.null(header)) header <- ._pr_escape(replace(header, is.na(header), "NA"))
  if (!is.null(footer)) footer <- ._pr_escape(replace(footer, is.na(footer), "NA"))
  if (any(nzchar(c(header, footer)))) {
    if (width < 5L) cli::cli_abort("The console must be at least five columns wide for box labels.")
    lines <- cli::ansi_align(lines, max(c(cli::ansi_nchar(lines, type = "width"), 3L - 2L * padding)))
  }
  box <- cli::boxx(
    lines,
    # boxx() already pads the header and footer with a space on each side
    header = if (is.null(header)) "" else cli::style_bold(header),
    footer = if (is.null(footer)) "" else cli::col_grey(footer),
    border_style = "round", border_col = col, padding = c(0, padding, 0, padding)
  )
  # a boxx is one string with embedded newlines
  ._pr_out(strsplit(as.character(box), "\n", fixed = TRUE)[[1]])
}

# ------------- pr_spark -----------------------------------------------------

#' One-line distribution of each column
#'
#' Print one line per column: its name, a sparkline of its distribution, a
#' short summary and the share of missing values, for a quick look at a
#' data set before modelling.
#'
#' Numeric columns show a histogram of \code{bins} equal-width bins over the
#' finite values, with their mean and SD (3 significant digits); whole
#' numbers with no more distinct values than \code{bins} get one bar per
#' value, so no empty bin falls between two values. Date and date-time
#' columns show the same histogram with their first and last dates. Factor,
#' character and logical columns show their level counts (in level order,
#' or the \code{bins} most frequent levels when there are more), the number
#' of levels and the most frequent one with its share of non-missing
#' values; one whose values all differ, such as an identifier, shows how many
#' there are. Other columns show their class only.
#' SPSS user-missing values are excluded from summaries and counted in the
#' missing share, consistently with ordinary missing values.
#' Small positive and near-complete missing shares use bounds when rounding
#' would hide the remaining missing or observed values.
#' Shorter scientific notation is used for extreme numeric summaries.
#' Centering and scaling retain finite spread at extreme magnitudes, and
#' narrow integer64 ranges retain their differences before double conversion.
#' Empty columns show \code{empty} with an unavailable missing share;
#' entirely missing columns and columns without finite values are identified
#' separately, without a most-frequent level or undefined percentage.
#' Lines that do not fit the console use a compact summary that retains the
#' missing share; long names and summary text are shortened with an ellipsis.
#' The default includes each column by position, even when names repeat.
#' Missing and empty column names display as \code{<NA>} and \code{""}.
#'
#' @param data A data frame (tibbles included).
#' @param vars Character. Columns to show; \code{NULL} (default) shows all.
#' @param bins Positive integer. Histogram bins, and the most levels drawn for a
#'   categorical column (default 12).
#' @param indent Non-negative integer. Spaces before each line (default 2).
#'   Must leave at least twelve console columns for the name and missing share.
#'
#' @return The printed lines, invisibly.
#'
#' @examples
#' set.seed(1)
#' df <- data.frame(age = rnorm(200, 56, 11),
#'                  stage = factor(sample(c("I", "II", "III"), 200, TRUE)),
#'                  size_mm = rlnorm(200, 2.6, 0.5))
#' pr_spark(df)
#'
#' @export
#' @family print helpers
pr_spark <- function(data, vars = NULL, bins = 12, indent = 2) {
  if (!is.data.frame(data)) {
    cli::cli_abort("{.arg data} must be a data frame, not {.obj_type_friendly {data}}.")
  }
  if (!is.null(vars) && (!is.character(vars) || !is.null(dim(vars)) || anyNA(vars)))
    cli::cli_abort("{.arg vars} must be NULL or a character vector without missing values.")
  if (!is.null(vars) && anyDuplicated(names(data)) &&
      anyDuplicated(names(data)[names(data) %in% vars]))
    cli::cli_abort("Selected columns in {.arg data} must have unique column names.")
  ._pr_count(bins, "bins", lower = 1L)
  ._pr_count(indent, "indent")
  columns <- if (is.null(vars) || identical(vars, names(data))) seq_along(data) else match(vars, names(data))
  if (anyNA(columns)) {
    miss <- vars[is.na(columns)]
    cli::cli_abort("{.arg vars} names column{?s} absent from {.arg data}: {.val {miss}}.")
  }
  if (!length(columns)) return(._pr_out(character()))
  width <- console_width()
  if (width - indent < 12L) {
    cli::cli_abort("{.arg indent} must leave at least twelve columns for the name and missing share.")
  }
  vars <- if (is.null(vars)) names(data) else names(data)[columns]

  # equal-width bins, or one per value for few whole numbers
  bin <- function(x, rng = c(min(x), max(x)), whole = FALSE) {
    if (rng[1L] == rng[2L]) return(length(x))
    span <- as.double(rng[2L]) - rng[1L]
    compact <- span < bins && (whole || (length(x) >= 1024L && is.double(x) &&
      all(rng == trunc(rng)) && all(x == trunc(x))))
    if (compact) {
      bins_at <- if (rng[1L] == 1) x else if (whole) {
        origin <- if (rng[1L] > -.Machine$integer.max) rng[1L] - 1L else rng[1L] - 1
        x - origin
      } else x - rng[1L] + 1L
      counts <- tabulate(bins_at, nbins = span + 1L)
      return(if (min(counts) > 0L) counts else counts[counts > 0L])
    }
    probe <- if (length(x) <= bins + 1) x else x[seq_len(bins + 1)]
    if (whole || all(probe == round(probe))) {
      u <- unique(probe)
      if (length(u) <= bins && (whole || length(probe) == length(x) || all(x == round(x)))) {
        if (length(x) >= 1024L && length(probe) < length(x)) {
          u <- unique(x[seq.int(1L, length(x), length.out = min(length(x), 4 * (bins + 1)))])
        }
        decreasing <- whole && length(x) >= 1024L && x[[1L]] > x[[length(x)]]
        ordered <- if (whole && length(u) <= bins && length(x) >= 1024L) {
          if (decreasing) {
            sample <- x[seq.int(1L, length(x), length.out = 32L)]
            isFALSE(is.unsorted(-sample)) && isFALSE(is.unsorted(-x))
          } else isFALSE(is.unsorted(x))
        } else FALSE
        if (ordered) {
          counts <- if ("vec_run_sizes" %in% getNamespaceExports("vctrs")) {
            getExportedValue("vctrs", "vec_run_sizes")(x)
          } else {
            n <- length(x)
            ends <- c(which(x[-1L] != x[-n]), n)
            diff(c(0L, ends))
          }
          if (length(counts) <= bins) return(if (decreasing) rev(counts) else counts)
        } else {
          if (length(u) <= bins && length(probe) < length(x)) u <- unique(x)
          if (length(u) <= bins) {
            if (length(u) == length(x)) return(rep.int(1L, length(u)))
            if (is.unsorted(u)) u <- sort(u)
            return(tabulate(match(x, u), nbins = length(u)))
          }
        }
      }
    }
    if (is.finite(span) && span > 0 && span < .Machine$double.xmin) {
      x <- (x - rng[1L]) / span
      rng <- c(0, 1)
    }
    tabulate(findInterval(x, seq(rng[1], rng[2], length.out = bins + 1),
                          rightmost.closed = TRUE), nbins = bins)
  }
  spark <- function(counts) {
    if (!length(counts)) return("")
    peak <- max(counts)
    if (peak == 0) return("")
    if (!is.null(attributes(counts))) counts <- as.numeric(counts)
    format(cli::spark_bar(counts / peak))
  }
  # 3 significant digits, trailing zeros kept, without formatC()'s padding
  sig3 <- function(z) {
    fixed <- trimws(formatC(z, digits = 3, format = "fg", flag = "#"))
    scientific <- trimws(formatC(z, digits = 2, format = "e"))
    ifelse(nchar(scientific) < nchar(fixed), scientific, fixed)
  }
  # one column -> c(sparkline, summary, missing share)
  one <- function(v) {
    v <- ._pr_restore(v)
    if (inherits(v, "POSIXlt")) v <- as.POSIXct(v)
    if (!length(v)) return(c("", "empty", "NA n/a"))
    n <- length(v)
    if (n >= 1024L && !is.object(v) && is.null(dim(v)) &&
        (is.logical(v) || is.integer(v) || is.double(v)) &&
        is.na(v[[1L]]) && is.na(v[[n]]) &&
        min(Inf, v, na.rm = TRUE) == Inf &&
        (is.integer(v) || is.logical(v) || max(-Inf, v, na.rm = TRUE) == -Inf)) {
      return(c("", "all missing", sprintf("NA %.1f%%", 100)))
    }
    factor_tally <- NULL
    ordinary_time <- identical(class(v), "Date") || identical(class(v), c("POSIXct", "POSIXt"))
    if (identical(class(v), "factor") || identical(class(v), c("ordered", "factor"))) {
      factor_tally <- .factor_tally(v)
      present <- sum(factor_tally$counts)
      total <- length(v)
    } else if ((is.atomic(v) && !is.object(v) && !anyNA(v)) ||
               (ordinary_time && !anyNA(unclass(v)))) {
      missing <- FALSE
      present <- total <- length(v)
    } else {
      missing <- if (is.expression(v)) is.na(as.list(v)) else is.na(v)
      total <- length(missing)
      present <- if (is.logical(missing) && !is.object(missing)) total - sum(missing) else sum(!missing)
    }
    if (!total) return(c("", "empty", "NA n/a"))
    percentage <- 100 * ((total - present) / total)
    na <- sprintf("NA %.1f%%", percentage)
    if (percentage > 0 && na == "NA 0.0%") na <- "NA <0.1%"
    if (percentage < 100 && na == "NA 100.0%") na <- "NA >99.9%"
    if (!present) return(c("", "all missing", na))
    if (inherits(v, c("Date", "POSIXct"))) {
      bounds <- if (ordinary_time && isFALSE(missing)) c(min(v), max(v))
      if (length(bounds) && all(is.finite(bounds))) {
        fin <- v
      } else {
        fin <- v[!missing & is.finite(v)]
        if (!length(fin)) return(c("", "no finite values", na))
        bounds <- c(min(fin), max(fin))
      }
      values <- if (ordinary_time && is.null(dim(fin))) unclass(fin) else as.numeric(fin)
      return(c(spark(bin(values, as.numeric(bounds))),
               sprintf("%s to %s", format(bounds[1L]), format(bounds[2L])), na))
    }
    if (is.numeric(v)) {
      # classed numbers (integer64, labelled) as plain doubles: mean() of an
      # integer64 is an integer64, which formatC() writes as its raw bits
      num <- if (!is.object(v) && is.null(dim(v))) v else suppressWarnings(as.numeric(v))
      bounds <- if (!is.object(v) && length(missing) == 1L && !missing) {
        c(min(num), max(num))
      }
      complete <- !is.null(bounds) && all(is.finite(bounds))
      fin <- if (complete) num else {
        if (is.integer(v) && !is.object(v) && is.null(dim(v))) {
          num[!missing]
        } else {
          valid <- if (isFALSE(missing)) is.finite(num) else !missing & is.finite(num)
          if (all(valid)) num else num[valid]
        }
      }
      if (!length(fin)) return(c("", "no finite values", na))
      shape <- fin
      if (inherits(v, "integer64") && diff(range(fin)) <= 2^53) {
        observed <- if (present == total) v else v[!missing]
        shape <- suppressWarnings(as.numeric(observed - min(observed)))
      }
      whole <- is.integer(v) && !is.object(v)
      counts <- if (complete) bin(shape, bounds, whole) else bin(shape, whole = whole)
      constant <- complete && bounds[1L] == bounds[2L]
      spread <- if (constant && length(shape) > 1L) 0 else stats::sd(shape)
      if (length(shape) > 1L && !constant && (!is.finite(spread) ||
          (spread > 0 && spread < sqrt(.Machine$double.xmin)) ||
          (spread == 0 && (complete || min(shape) != max(shape))))) {
        shape_bounds <- if (complete) bounds else range(shape)
        center <- shape_bounds[1L] / 2 + shape_bounds[2L] / 2
        shifted <- shape - center
        scale <- if (complete) max(abs(bounds - center)) else max(abs(shifted))
        if (scale > 0) spread <- stats::sd(shifted / scale) * scale
      }
      average <- if (inherits(v, "integer64")) {
        .mean_plot_values(v)
      } else if (constant) {
        if (bounds[1L] == 0) 0 else bounds[1L]
      } else mean(fin)
      return(c(spark(counts),
               sprintf("mean %s  sd %s", sig3(average), sig3(spread)), na))
    }
    if (is.factor(v) || is.character(v) || is.logical(v)) {
      # Report identifiers without drawing one bar per distinct value.
      if (!is.null(factor_tally)) {
        counts <- factor_tally$counts
        if (present > bins && present == length(counts)) {
          return(c("", sprintf("%d unique values", present), na))
        }
        k <- nlevels(v)
        top <- which.max(counts)
        lab <- levels(v)[factor_tally$codes[top]]
        share <- counts[top]
        if (k > bins) {
          if (length(counts) >= 32L && present == as.double(share) * length(counts)) {
            tab <- rep.int(counts[[1L]], min(bins, length(counts)))
          } else if (bins < length(counts) / 8) {
            first <- length(counts) - bins + 1L
            largest <- sort.int(counts, partial = first)[seq.int(first, length(counts))]
            tab <- sort(largest, decreasing = TRUE)
          } else if (length(counts) <= bins) {
            tab <- if (length(counts) == 1L) counts else sort(counts, decreasing = TRUE)
          } else {
            tab <- head(sort(counts, decreasing = TRUE), bins)
          }
          if (length(tab) < bins) tab <- c(tab, integer(bins - length(tab)))
        } else if (length(counts) == k) {
          tab <- counts
        } else {
          tab <- integer(k)
          tab[factor_tally$codes] <- counts
        }
      } else if (is.logical(v) && !is.object(v)) {
        n_true <- sum(v, na.rm = TRUE)
        tab <- c("FALSE" = present - n_true, "TRUE" = n_true)
        if (n_true == 0 || n_true == present) tab <- tab[tab > 0L]
      } else {
        ok <- if (!is.object(v) && length(missing) == 1L && !missing) v else v[!missing]
        if (is.character(ok) && !is.object(v) && length(ok) > 1024L &&
            !identical(Encoding(ok[[1L]]), "bytes") &&
            identical(ok[[1L]], ok[[length(ok)]]) && all(ok == ok[[1L]])) {
          tab <- stats::setNames(length(ok), ok[[1L]])
        } else {
          ordered <- is.character(ok) && !is.object(ok) && length(ok) >= 1024L &&
            isFALSE(is.unsorted(ok, strictly = TRUE))
          if (length(ok) > bins && (ordered || !anyDuplicated(ok))) {
            return(c("", sprintf("%d unique values", length(ok)), na))
          }
          tab <- NULL
          if (is.character(ok) && !is.object(ok) && length(ok) >= 1024L &&
              isFALSE(is.unsorted(ok)) && "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
            sizes <- getExportedValue("vctrs", "vec_run_sizes")(ok)
            if (length(sizes) < length(ok) / 2L) {
              labels <- ok[cumsum(sizes) - sizes + 1L]
              if (!anyDuplicated(labels) && !any(Encoding(labels) == "bytes")) {
                tab <- stats::setNames(sizes, labels)
              }
            }
          }
          if (is.null(tab)) tab <- table(ok)
        }
      }
      if (is.null(factor_tally)) {
        if (!length(tab)) return(c("", "all missing", na))
        k <- length(tab)
        top <- which.max(tab)
        lab <- names(tab)[top]
        share <- tab[[top]]
        if (k > bins && k >= 32L && min(tab) == share) {
          tab <- rep.int(tab[[1L]], bins)
        } else if (k > bins && bins < k / 8) {
          first <- k - bins + 1L
          largest <- sort.int(as.vector(tab), partial = first)[seq.int(first, k)]
          tab <- sort(largest, decreasing = TRUE)
        } else if (k > bins) {
          tab <- sort(tab, decreasing = TRUE)[seq_len(bins)]
        }
      }
      if (is.na(lab)) lab <- "<NA>" else if (!nzchar(lab)) lab <- "\"\""
      lab <- ._pr_escape(lab)
      info <- sprintf("%d level%s \u00b7 top %s (%.1f%%)", k, if (k == 1L) "" else "s",
                      lab, 100 * share / present)
      return(c(spark(tab), info, na))
    }
    c("", paste0("<", ._pr_escape(class(v)[1]), ">"), na)
  }

  previous <- previous_parts <- NULL
  parts <- lapply(columns, function(j) {
    value <- data[[j]]
    reusable <- length(value) >= 1024L && (
      (!is.object(value) && is.atomic(value) && is.null(dim(value))) ||
      identical(class(value), "factor") || identical(class(value), c("ordered", "factor"))
    )
    if (reusable && rlang::is_reference(value, previous)) return(previous_parts)
    result <- one(value)
    if (reusable) {
      previous <<- value
      previous_parts <<- result
    }
    result
  })
  col   <- function(j) {
    x <- vapply(parts, `[`, "", j)
    cli::ansi_align(x, max(cli::ansi_nchar(x, type = "width")))
  }
  escaped <- ._pr_escape(vars)
  escaped[is.na(escaped)] <- "<NA>"
  escaped[!nzchar(escaped)] <- '""'
  name <- cli::ansi_align(escaped, max(cli::ansi_nchar(escaped, type = "width")))
  padding <- strrep(" ", indent)
  lines <- paste0(padding, cli::style_bold(name), "  ",
                  cli::col_cyan(col(1)), "  ", col(2), "  ",
                  cli::col_grey(vapply(parts, `[`, "", 3)))
  wide <- which(cli::ansi_nchar(lines, type = "width") > width)
  for (i in wide) {
    tail <- parts[[i]][3]
    room <- max(1L, width - indent - cli::ansi_nchar(tail, type = "width") - 2L)
    key <- ._pr_trim(escaped[i], max(1L, floor((room - 2L) / 3L)))
    prefix <- ._pr_trim(paste(cli::style_bold(key), parts[[i]][2]), room)
    lines[i] <- paste0(padding, prefix, "  ", cli::col_grey(tail))
  }
  ._pr_out(lines)
}
