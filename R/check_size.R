# =============================================================================
# check_size.R -- Object size analysis in an environment
# =============================================================================

#' Analyze Object Sizes in an Environment
#'
#' Check memory usage of objects in an environment, \code{.GlobalEnv} by
#' default. Outputs a styled \code{gt} table with bar chart and color gradient.
#'
#' @param ... Object names (character vectors) or plain numeric vectors of
#'   finite, positive integer indices into the alphabetically sorted names in
#'   \code{envir}, including hidden names. With no arguments, all objects
#'   are analyzed. Duplicate names are inspected once. Missing names are
#'   skipped with a warning; empty selections do not select all objects.
#'   Arguments are evaluated, so an unquoted numeric variable supplies
#'   indices, not its own name; a call made from \code{envir} itself warns
#'   when this happens.
#' @param pattern Optional single, non-missing regular expression for matching
#'   object names. Takes precedence over \code{...}, with a warning when both
#'   are supplied; no matches select no objects.
#' @param envir Environment whose objects are inspected. Defaults to
#'   \code{.GlobalEnv}; parent environments are never searched.
#' @param method Size estimator: \code{"object.size"} (default) uses
#'   \code{utils::object.size()} and sums the rows for the total;
#'   \code{"lobstr"} uses \code{lobstr::obj_size()}, which requires the
#'   \pkg{lobstr} package and counts storage shared between objects once in
#'   the total.
#'
#' @return A \code{gt} table object, including a zero-row table when no objects
#'   can be inspected. Objects that fail to load are skipped with a warning
#'   identifying each binding and the underlying error message.
#'   Its underlying data contain \code{Object}, \code{Class}, \code{Size},
#'   \code{Size_fmt} and \code{Size_bar}. Objects are listed from largest to
#'   smallest, with equally sized objects in alphabetical order. Numeric
#'   sizes remain in MB (\eqn{1024^2} bytes), with automatic B, KB, MB or GB
#'   display labels.
#'   Size bars appear in HTML output; other formats retain the size labels.
#'   Object bars are scaled to the largest individual object; the total bar
#'   is capped at full width. Size cells are shaded from white to red on a
#'   log scale of bytes. A source note states the limits of the estimates.
#'
#' @details
#' By default, sizes are estimates from \code{utils::object.size()}, not
#' process memory usage or the memory that would be freed by removing an
#' object. The total sums the individual estimates; shared storage can
#' therefore be counted more than once. Environments, closure environments,
#' external pointers and compact ALTREP representations are not fully
#' accounted for by this method.
#' With \code{method = "lobstr"}, each row includes the environments an object
#' captures (except \code{envir} itself, the global and base environments and
#' namespaces), compact ALTREP vectors report their compact size, and the
#' total counts shared storage once, so it can be smaller than the sum of the
#' rows. It can be several times slower on deeply nested lists.
#' Each selected binding is read once. Reading active bindings invokes their
#' functions, and reading promises evaluates them; inspection can therefore
#' trigger user-defined computations.
#'
#' @examples
#' (function() {
#'   prefix <- basename(tempfile("check_size_example_"))
#'   object_names <- paste0(prefix, c("_small", "_large"))
#'   list2env(stats::setNames(list(1:10, raw(2048)), object_names), .GlobalEnv)
#'   on.exit(rm(list = object_names, envir = .GlobalEnv), add = TRUE)
#'   check_size(object_names)
#'   indices <- match(object_names, ls(envir = .GlobalEnv, all.names = TRUE))
#'   check_size(indices)
#'   check_size(pattern = paste0("^", prefix))
#' })()
#'
#' # Inspect a local environment instead of the global one
#' check_size(envir = list2env(list(small = 1:10, large = raw(2048))))
#'
#' # Count storage shared between objects once
#' if (requireNamespace("lobstr", quietly = TRUE)) {
#'   shared <- rnorm(1000)
#'   check_size(envir = list2env(list(x = shared, y = list(shared, shared))),
#'              method = "lobstr")
#' }
#'
#' @export
#' @family inspect
check_size <- function(..., pattern = NULL, envir = .GlobalEnv,
                       method = c("object.size", "lobstr")) {

  if (!is.environment(envir)) {
    stop("`envir` must be an environment.", call. = FALSE)
  }
  method <- match.arg(method)
  if (method == "lobstr" && !requireNamespace("lobstr", quietly = TRUE)) {
    stop("`method = \"lobstr\"` requires the lobstr package.", call. = FALSE)
  }
  all_objects <- NULL
  numeric_only <- FALSE

  if (!is.null(pattern)) {
    if (!is.character(pattern) || !is.null(dim(pattern)) || length(pattern) != 1L || is.na(pattern)) {
      stop("`pattern` must be a single, non-missing character string.", call. = FALSE)
    }
    # Count the dots without evaluating them.
    if (...length() > 0L) {
      warning("`pattern` takes precedence; the selection in `...` is ignored.",
              call. = FALSE)
    }
    all_objects <- ls(envir = envir, all.names = TRUE, sorted = FALSE)
    objects <- tryCatch(suppressWarnings(grep(pattern, all_objects, value = TRUE)),
                        error = function(e) {
                          stop("Invalid `pattern`: ", conditionMessage(e), call. = FALSE)
                        })
  } else {
    selected_objects <- list(...)
    if (length(selected_objects) == 0) {
      all_objects <- ls(envir = envir, all.names = TRUE, sorted = FALSE)
      objects <- all_objects
    } else {
      selections <- vector("list", length(selected_objects))
      # A bare symbol evaluated in `envir` is most likely the object the user
      # meant to inspect.
      called_from_envir <- identical(parent.frame(), envir)
      selected_exprs <- if (called_from_envir) as.list(substitute(list(...)))[-1L]
      numeric_only <- TRUE
      for (i in seq_along(selected_objects)) {
        obj <- selected_objects[[i]]
        if (is.object(obj) || !is.null(dim(obj))) {
          stop("Object names and indices must be plain vectors.", call. = FALSE)
        }
        if (is.character(obj)) {
          numeric_only <- FALSE
          if (anyNA(obj) || !all(nzchar(obj))) {
            stop("Object names must be non-missing, non-empty strings.", call. = FALSE)
          }
          selections[[i]] <- obj
        } else if (typeof(obj) %in% c("integer", "double")) {
          if (is.null(all_objects)) {
            all_objects <- ls(envir = envir, all.names = TRUE)
          }
          valid <- !length(obj) || (isTRUE(min(obj) >= 1L && max(obj) <= length(all_objects)) &&
            (is.integer(obj) || all(obj == trunc(obj))))
          if (!valid) {
            stop("Object indices must be finite integers within the available names.",
                 call. = FALSE)
          }
          if (called_from_envir && is.symbol(selected_exprs[[i]])) {
            var_name <- as.character(selected_exprs[[i]])
            warning(sprintf(paste0("`%s` was used as object indices. To inspect the ",
                                   "variable itself, quote its name: check_size(\"%s\")."),
                            var_name, var_name), call. = FALSE)
          }
          selections[[i]] <- if (identical(obj, seq_along(all_objects))) all_objects else all_objects[obj]
        } else {
          stop("Object names must be character vectors or numeric indices.", call. = FALSE)
        }
      }
      objects <- if (length(selections) == 1L && is.null(attributes(selections[[1L]]))) {
        selections[[1L]]
      } else unlist(selections, use.names = FALSE)
    }
  }

  # Sort once so equally sized objects keep alphabetical order for every selector.
  if (!is.null(pattern) || ...length() == 0L) {
    if (length(objects) > 1L) objects <- sort(objects)
  } else {
    if (is.unsorted(objects, strictly = TRUE)) {
      objects <- unique(objects)
      if (is.unsorted(objects)) objects <- sort(objects)
    }
    if (is.null(all_objects) && length(objects) > 1024L) {
      all_objects <- ls(envir = envir, all.names = TRUE, sorted = FALSE)
    }
    found <- if (numeric_only) TRUE else if (is.null(all_objects)) {
      vapply(objects, exists, logical(1), envir = envir, inherits = FALSE)
    } else objects %in% all_objects
    if (!all(found)) {
      warning("Objects not found in `envir`: ", paste(objects[!found], collapse = ", "),
              call. = FALSE)
      objects <- objects[found]
    }
  }

  if (length(objects) == 0) {
    pr_note("No objects selected in {.arg envir}.")
  }

  size_bytes <- if (method == "lobstr") {
    function(obj) as.numeric(lobstr::obj_size(obj, env = envir))
  } else {
    function(obj) as.numeric(utils::object.size(obj))
  }
  previous_obj <- previous_bytes <- NULL
  object_metrics <- if (length(objects)) pbapply::pblapply(objects, function(x) {
    tryCatch({
      obj <- get(x, envir = envir, inherits = FALSE)
      # lobstr needs the values again for a total that counts shared storage once.
      classes <- class(obj)
      cacheable <- (is.character(obj) || (method == "object.size" && is.list(obj))) &&
        length(obj) >= 1024L && (is.null(attributes(obj)) || identical(names(attributes(obj)), "names"))
      bytes <- if (cacheable && rlang::is_reference(obj, previous_obj)) previous_bytes else size_bytes(obj)
      if (cacheable) {
        previous_obj <<- obj
        previous_bytes <<- bytes
      }
      metrics <- list(size = bytes / (1024^2),
                      class = if (length(classes) == 1L) classes else paste(classes, collapse = ", "))
      if (method == "lobstr") metrics["value"] <- list(obj)
      metrics
    }, error = function(e) {
      list(size = NA_real_, class = "Unknown", error = conditionMessage(e))
    })
  })

  object_info <- data.frame(
    Object = objects,
    Class = vapply(object_metrics, `[[`, character(1), "class"),
    Size = vapply(object_metrics, `[[`, numeric(1), "size"),
    stringsAsFactors = FALSE
  )

  failed <- if (anyNA(object_info$Size)) is.na(object_info$Size)
  if (length(failed)) {
    reasons <- vapply(object_metrics[failed], `[[`, character(1), "error")
    warning("Could not inspect objects: ",
            paste0(object_info$Object[failed], " (", reasons, ")", collapse = ", "),
            call. = FALSE)
  }
  sizes <- object_info$Size
  ordered_sizes <- !length(failed) && (length(sizes) < 2L ||
    (length(sizes) == 2L && sizes[[1L]] >= sizes[[2L]]) ||
    (sizes[[1L]] == sizes[[length(sizes)]] && min(sizes) == max(sizes)) ||
    (length(sizes) >= 32L && sizes[[1L]] >= sizes[[length(sizes)]] &&
     isFALSE(is.unsorted(-sizes))))
  if (!ordered_sizes) {
    rows <- order(sizes, decreasing = TRUE, na.last = NA, method = "radix")
    if (length(rows) != nrow(object_info) || is.unsorted(rows)) {
      object_info <- object_info[rows, , drop = FALSE]
    }
  }
  object_count <- nrow(object_info)
  if (method == "lobstr" && object_count > 1L) {
    readable <- if (length(failed)) object_metrics[!failed] else object_metrics
    values <- lapply(readable, `[[`, "value")
    if (!is.null(names(values))) names(values) <- NULL
    total_mb <- tryCatch({
      last <- length(values)
      same_object <- object_info$Size[[1L]] == object_info$Size[[object_count]] &&
        rlang::is_reference(values[[1L]], values[[last]]) &&
        (last == 2L || all(vapply(values, rlang::is_reference,
                                 logical(1L), y = values[[1L]])))
      if (same_object) {
        object_info$Size[[1L]]
      } else {
        bytes <- do.call(lobstr::obj_size, c(values, list(env = envir)), quote = TRUE)
        as.numeric(bytes) / (1024^2)
      }
    }, error = function(e) {
      warning("Could not measure the shared total: ", conditionMessage(e), call. = FALSE)
      NA_real_
    })
  } else {
    total_mb <- sum(object_info$Size)
  }
  source_note <- if (method == "lobstr") {
    paste("Sizes are lobstr::obj_size() estimates. The total counts shared storage",
          "once, so it can be smaller than the sum of the rows.")
  } else {
    paste("Sizes are utils::object.size() estimates. The total can count shared storage",
          "more than once; environments and closures may be underestimated.")
  }
  if (object_count > 0) {
    object_info <- tibble::add_row(object_info, Object = "**TOTAL**", Class = "Summary",
                                   Size = total_mb, .before = 1)
  }

  # Share display units between body cells and the total subtitle. Thresholds
  # sit where a two-decimal label would round up to 1024 of the smaller unit.
  format_size <- function(size_mb) {
    n <- length(size_mb)
    if (n >= 128L) {
      probe <- seq.int(1L, n - 1L, length.out = 32L)
      if (sum(size_mb[probe] == size_mb[probe + 1L], na.rm = TRUE) >= 24L &&
          "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
        sizes <- getExportedValue("vctrs", "vec_run_sizes")(size_mb)
        if (length(sizes) < n / 4L) {
          return(rep.int(format_size(size_mb[cumsum(sizes)]), sizes))
        }
      }
    }
    cutoffs <- c(1023.5 / 1024^2, 1023.995 / 1024, 1023.995)
    unit <- NULL
    if (length(size_mb) > 32L) {
      bounds <- c(min(size_mb), max(size_mb))
      if (!anyNA(bounds)) {
        ends <- findInterval(bounds, cutoffs) + 1L
        if (ends[1L] == ends[2L]) unit <- ends[1L]
      }
    }
    if (is.null(unit)) unit <- findInterval(size_mb, cutoffs) + 1L
    multiplier <- c(1024^2, 1024, 1, 1 / 1024)[unit]
    template <- c("%.0f B", "%.2f KB", "%.2f MB", "%.2f GB")[unit]
    sprintf(template, size_mb * multiplier)
  }
  object_info$Size_fmt <- format_size(object_info$Size)
  object_info$Size_bar <- object_info$Size

  # Total size string
  total_str <- if (is.na(total_mb)) "unavailable" else if (object_count) {
    object_info$Size_fmt[[1L]]
  } else format_size(total_mb)

  # Render simple bars directly in HTML, including an all-zero column.
  bar_html <- function(x) {
    largest <- max(x[-1L], 0, na.rm = TRUE)
    template <- paste0('<div style="width:110px;height:18px;">',
                       '<div style="background-color:#4CAF50;width:%.4f%%;',
                       'height:18px;"></div></div>')
    if (largest == 0) return(rep.int(sprintf(template, 0), length(x)))
    if (length(x) >= 32L && is.finite(largest) && isTRUE(min(x) >= largest)) {
      return(rep.int(sprintf(template, 100), length(x)))
    }
    widths <- pmin(100, 100 * x / largest)
    if (anyNA(widths)) widths[is.na(widths)] <- 0
    if (length(widths) >= 32L && isTRUE(min(widths) == max(widths))) {
      return(rep.int(sprintf(template, widths[[1L]]), length(widths)))
    }
    sprintf(template, widths)
  }
  environment(bar_html) <- baseenv()
  bar_text <- function(x) rep("", length(x))
  environment(bar_text) <- baseenv()

  # Shade log10(bytes + 1) so objects far below the largest keep a visible
  # color. A zero-width range would take the palette midpoint; anchor it at
  # zero so one object or equally sized objects read as the largest, while
  # all-zero sizes stay white.
  size_colors <- function(x) {
    if (length(x) == 0L) return(character())
    uniform <- length(x) >= 32L && isTRUE(x[[1L]] == x[[length(x)]] && min(x) == max(x))
    log_size <- log10((if (uniform) x[[1L]] else x) * 1024^2 + 1)
    domain <- range(log_size)
    if (domain[[1L]] == domain[[2L]]) {
      domain <- c(0, if (domain[[2L]] > 0) domain[[2L]] else 1)
    }
    color <- scales::col_numeric(c("#FFFFFF", "#FF0000"), domain = domain)(log_size)
    if (uniform) rep.int(color, length(x)) else color
  }
  environment(size_colors) <- baseenv()

  summary_row <- if (object_count) 1L else integer()
  gt_table <- object_info %>%
    gt::gt() %>%
    gt::fmt_markdown(
      columns = "Object",
      rows = summary_row
    ) %>%
    gt::fmt(
      columns = "Size_bar",
      fns = list(html = bar_html, default = bar_text)
    ) %>%
    gt::data_color(
      columns = "Size",
      target_columns = "Size_fmt",
      rows = seq_len(nrow(object_info)) > 1L,
      fn = size_colors
    ) %>%
    gt::cols_hide("Size") %>%
    gt::tab_header(
      title = gt::md("**Object Size Analysis**"),
      subtitle = gt::md(sprintf(
        "Total objects: %d | Total size: %s",
        object_count,
        total_str
      ))
    ) %>%
    gt::tab_source_note(source_note) %>%
    gt::tab_style(
      style = gt::cell_text(weight = "bold"),
      locations = gt::cells_column_labels()
    ) %>%
    gt::tab_style(
      style = gt::cell_text(weight = "bold", color = "#FF0000"),
      locations = gt::cells_body(
        rows = summary_row
      )
    ) %>%
    gt::opt_table_font(font = "Arial") %>%
    gt::tab_options(
      table.font.size = gt::px(12),
      column_labels.background.color = "#E8F4FD",
      table.border.top.color = "black",
      table.border.bottom.color = "black"
    ) %>%
    gt::cols_label(
      Object = "Object",
      Class = "Class",
      Size_fmt = "Size",
      Size_bar = "Size Chart"
    )

  return(gt_table)
}
