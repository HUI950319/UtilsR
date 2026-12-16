# =============================================================================
# fmt_plot_utils.R -- Shared plot-container helpers for the fmt_* family
# =============================================================================
#
# Architecture (1 layer; consumed by every formatter in fmt_plot.R):
#
#   L1  fmt_flatten(plot)                           -- public API
#       (alias flatten_patchwork)
#             flatten nested patchwork objects into a single grid
#
#   L2  .to_plot_list()        ggplot | patchwork | list -> list of ggplots
#       .from_plot_list()      list of ggplots -> original container type
#       .detect_scale_type()   classify x / y position scales
# =============================================================================

# ---- Internal helpers ----

# A transform with equal infinite endpoints can still decrease locally.
.position_scale_decreasing <- function(transformation, limits) {
  if (identical(transformation$name, "reverse") &&
      identical(transformation$transform, scales::transform_reverse()$transform)) return(TRUE)
  if (identical(transformation$name, "identity") &&
      identical(transformation$transform, scales::transform_identity()$transform)) return(FALSE)
  ends <- tryCatch(suppressWarnings(transformation$transform(transformation$domain)),
                   error = function(e) NULL)
  if (isTRUE(ends[1L] > ends[2L])) return(TRUE)
  if (isTRUE(ends[1L] < ends[2L])) return(FALSE)
  bound <- limits[is.finite(limits)][1L]
  if (!isTRUE(is.finite(bound))) return(FALSE)
  if (is.function(transformation$d_transform)) {
    slope <- tryCatch(suppressWarnings(transformation$d_transform(bound)),
                      error = function(e) NA_real_)
    if (isTRUE(slope < 0)) return(TRUE)
    if (isTRUE(slope > 0)) return(FALSE)
  }
  step <- sqrt(.Machine$double.eps) * max(1, abs(bound))
  domain <- transformation$domain
  around <- pmin(domain[2L], pmax(domain[1L], bound + c(-step, step)))
  ends <- tryCatch(suppressWarnings(transformation$transform(around)), error = function(e) NULL)
  isTRUE(ends[1L] > ends[2L])
}

#' @noRd
.is_layout_inset <- function(plot) {
  if (!inherits(plot, "inset_patch")) return(FALSE)
  if (!inherits(plot, "patchwork")) return(TRUE)
  classes <- class(plot)
  match("inset_patch", classes) < match("patchwork", classes)
}

# Read children without reconstructing a patchwork for each index.
.patchwork_children <- function(plot) {
  if (identical(class(plot)[1L], "patchwork") &&
      is.null(attr(plot, "patchwork_free_settings", exact = TRUE)) &&
      !is.null(utils::getS3method("as.list", "patchwork", optional = TRUE))) {
    return(as.list(plot))
  }
  lapply(seq_along(plot), function(i) plot[[i]])
}

#' @noRd
.map_plot_leaves <- function(plot, fun, wrapped = NULL, read_only = FALSE) {
  # A patchwork ending in an inset can inherit its class and still own cells.
  if (.is_layout_inset(plot)) return(plot)
  if (inherits(plot, "patchwork")) {
    if (read_only) {
      for (child in .patchwork_children(plot)) .map_plot_leaves(child, fun, wrapped, read_only = TRUE)
      return(plot)
    }
    free_settings <- attr(plot, "patchwork_free_settings")
    indices <- seq_along(plot)
    children <- if (length(indices) > 1L && identical(class(plot)[1L], "patchwork") &&
                    is.null(free_settings)) .patchwork_children(plot)
    for (i in indices) {
      child <- if (is.null(children)) plot[[i]] else children[[i]]
      updated <- .map_plot_leaves(child, fun, wrapped)
      if (!identical(updated, child)) plot[[i]] <- updated
    }
    if (!is.null(free_settings)) {
      attr(plot, "patchwork_free_settings") <- free_settings
      class(plot) <- unique(c("free_plot", class(plot)))
    }
    return(plot)
  }
  # Indexing a patchwork's last plot also copies its container-only free class.
  if (inherits(plot, "free_plot") && is.null(attr(plot, "free_settings")) &&
      !is.null(attr(plot, "patchwork_free_settings"))) {
    attr(plot, "patchwork_free_settings") <- NULL
    class(plot) <- setdiff(class(plot), "free_plot")
  }
  if (!is.null(wrapped) && inherits(plot, "wrapped_patch")) return(wrapped(plot))
  if (inherits(plot, c("spacer", "guide_area", "inset_patch", "wrapped_patch"))) return(plot)
  if (is.list(plot) && !inherits(plot, "gg")) {
    if (!is.null(dim(plot))) cli::cli_abort("Plot lists must be one-dimensional.")
    if (read_only) {
      for (child in plot) .map_plot_leaves(child, fun, wrapped, read_only = TRUE)
      return(plot)
    }
    if (all(names(attributes(plot)) %in% "names")) {
      for (i in seq_along(plot)) {
        child <- plot[[i]]
        updated <- .map_plot_leaves(child, fun, wrapped)
        if (!identical(updated, child)) plot[i] <- list(updated)
      }
      return(plot)
    }
    return(lapply(plot, .map_plot_leaves, fun = fun, wrapped = wrapped))
  }
  fun(plot)
}

#' @noRd
.to_plot_list <- function(plot, recurse = FALSE) {
  if (recurse) {
    info <- if (inherits(plot, "patchwork")) {
      list(plots = NULL, is_patchwork = TRUE, is_single = FALSE, pw_orig = plot)
    } else .to_plot_list(plot)
    special <- c("patchwork", "spacer", "guide_area", "inset_patch", "wrapped_patch", "free_plot")
    plain_list <- all(names(attributes(info$plots)) %in% "names")
    if (!info$is_patchwork && plain_list && !any(vapply(info$plots, inherits, logical(1), special))) {
      info$plots <- unname(info$plots)
    } else {
      plots <- list()
      invisible(.map_plot_leaves(plot, function(p) {
        plots[[length(plots) + 1L]] <<- p
        p
      }, read_only = TRUE))
      info$plots <- plots
    }
    info$pw_orig <- plot
    return(info)
  }
  is_patchwork <- inherits(plot, "patchwork")
  is_single <- inherits(plot, "gg") && !is_patchwork

  if (is_single) {
    return(list(plots = list(plot), is_patchwork = FALSE, is_single = TRUE,
                pw_orig = NULL))
  }

  if (is_patchwork) {
    raw <- .patchwork_children(plot)
    # Keep only actual ggplot objects (skip layout/spacer elements)
    is_plot <- vapply(raw, inherits, logical(1L), "gg")
    plots <- if (all(is_plot)) raw else raw[is_plot]
    if (length(plots) == 0) {
      cli::cli_abort("Patchwork contains no ggplot objects.")
    }
    return(list(plots = plots, is_patchwork = TRUE, is_single = FALSE,
                pw_orig = plot))
  }

  if (is.list(plot)) {
    if (!is.null(dim(plot))) cli::cli_abort("Plot lists must be one-dimensional.")
    ok <- vapply(plot, inherits, logical(1), "gg")
    if (!all(ok)) cli::cli_abort("All elements in the list must be ggplot objects.")
    return(list(plots = plot, is_patchwork = FALSE, is_single = FALSE,
                pw_orig = NULL))
  }

  cli::cli_abort("Input must be a ggplot, patchwork, or list of ggplots.")
}

#' @noRd
.from_plot_list <- function(plot_list, was_patchwork, was_single, pw_orig = NULL,
                            recurse = FALSE, ...) {
  if (recurse) {
    if (was_single && length(plot_list) == 1L && inherits(pw_orig, "gg") &&
        !inherits(pw_orig, c("patchwork", "spacer", "guide_area", "inset_patch", "wrapped_patch"))) {
      return(plot_list[[1L]])
    }
    special <- c("patchwork", "spacer", "guide_area", "inset_patch", "wrapped_patch", "free_plot")
    if (!was_patchwork && is.list(pw_orig) && !is.object(pw_orig) && is.null(dim(pw_orig)) &&
        length(pw_orig) == length(plot_list) && all(vapply(pw_orig, function(p) {
          inherits(p, "gg") && !inherits(p, special)
        }, logical(1)))) {
      original_names <- names(pw_orig)
      return(if (identical(names(plot_list), original_names)) plot_list else
        stats::setNames(plot_list, original_names))
    }
    i <- 0L
    return(.map_plot_leaves(pw_orig, function(p) {
      i <<- i + 1L
      plot_list[[i]]
    }))
  }
  if (was_single) return(plot_list[[1]])
  if (was_patchwork) {
    # In-place assignment preserves original layout (/, |, design, etc.)
    if (!is.null(pw_orig)) {
      free_settings <- attr(pw_orig, "patchwork_free_settings")
      # Map modified gg plots back to the correct positions in the patchwork
      current <- .patchwork_children(pw_orig)
      gg_idx <- which(vapply(current, inherits, logical(1), "gg"))
      for (j in seq_len(min(length(plot_list), length(gg_idx)))) {
        i <- gg_idx[j]
        if (!identical(current[[i]], plot_list[[j]])) pw_orig[[i]] <- plot_list[[j]]
      }
      if (!is.null(free_settings)) {
        attr(pw_orig, "patchwork_free_settings") <- free_settings
        class(pw_orig) <- unique(c("free_plot", class(pw_orig)))
      }
      return(pw_orig)
    }
    return(patchwork::wrap_plots(plot_list, ...))
  }
  plot_list
}

# Keep the preferred private name when the caller does not use it.
.plot_column_alias <- function(columns, preferred) {
  if (!preferred %in% columns) return(preferred)
  utils::tail(make.unique(c(columns, preferred)), 1L)
}

#' @noRd
.broadcast_plot <- function(plot, e) {
  # `&` adds `e` to every plot of a patchwork; for a plain list it falls back
  # to `+`, which returns NULL, so list elements are formatted one by one.
  if (inherits(plot, "gg")) return(plot & e)
  .to_plot_list(plot)  # validates the list
  lapply(plot, function(p) p & e)
}

#' @noRd
.detect_scale_type <- function(plot, axis = c("x", "y"), defer = FALSE) {
  axis <- match.arg(axis)
  sc <- plot$scales$get_scales(axis)
  if (!is.null(sc)) {
    type <- if (inherits(sc, "ScaleDiscrete")) {
      "discrete"
    } else if (inherits(sc, c("ScaleContinuousDatetime", "ScaleDatetime"))) {
      "datetime"
    } else if (inherits(sc, c("ScaleContinuousDate", "ScaleDate"))) {
      "date"
    } else if (identical(sc$trans$name, "hms") &&
               identical(sc$trans$inverse, scales::transform_hms()$inverse)) {
      "time"
    } else {
      "continuous"
    }
    return(paste0("scale_", axis, "_", type))
  }

  mapping_is_late <- function(expr) {
    if (rlang::is_missing(expr)) return(FALSE)
    if (is.symbol(expr)) return(grepl("^\\.\\..+\\.\\.$", as.character(expr)))
    if (!is.call(expr)) return(FALSE)
    name <- rlang::call_name(expr)
    if (any(name %in% c("after_stat", "stat", "after_scale", "from_theme"))) return(TRUE)
    if (identical(name, "stage")) {
      start <- match.call(ggplot2::stage, expr)[["start"]]
      return(mapping_is_late(start))
    }
    for (part in as.list(expr)[-1L]) {
      if (mapping_is_late(part)) return(TRUE)
    }
    FALSE
  }

  layers <- if (length(plot$layers)) plot$layers else list(NULL)
  plot_map <- plot$mapping
  plot_mapping <- plot_map[[axis]]
  plot_mapping_names <- if (defer) names(plot_map)
  plot_data <- plot$data
  aliases <- if (defer) paste0(axis, c("min", "max", "end", "intercept", "lower",
                                     "middle", "upper", "notchlower", "notchupper", "0"))
  for (layer in layers) {
    var_quo <- plot_mapping
    data <- plot_data
    fixed <- names(layer$aes_params)
    layer_map <- layer$mapping
    layer_mapping_names <- names(layer_map)
    inherit <- is.null(layer) || isTRUE(layer$inherit.aes)
    if (defer) {
      active <- aliases[!aliases %in% fixed]
      if (any(active %in% layer_mapping_names) ||
          (inherit && any(active %in% plot_mapping_names))) return(NULL)
    }
    if (!is.null(layer)) {
      if (axis %in% fixed) next
      if (!inherit || axis %in% layer_mapping_names) {
        var_quo <- layer_map[[axis]]
      }
      layer_data <- layer$data
      if (!is.null(layer_data) && !inherits(layer_data, "waiver")) data <- layer_data
    }
    if (is.null(var_quo)) next
    if (is.function(data)) {
      if (defer) return(NULL)
      next
    }
    if (defer && !is.null(layer) && is.numeric(layer$layout)) return(NULL)
    expr <- rlang::get_expr(var_quo)
    if (mapping_is_late(expr)) {
      if (defer) return(NULL)
      next
    }
    direct_column <- FALSE
    if (is.call(expr)) {
      accessor <- rlang::call_name(expr)
      direct_column <- length(expr) == 3L && identical(expr[[2L]], quote(.data)) &&
        ((identical(accessor, "$") && is.symbol(expr[[3L]])) ||
         (identical(accessor, "[[") && rlang::is_string(expr[[3L]])))
      if (direct_column) {
        head <- expr[[1L]]
        if (is.symbol(head)) {
          scope <- rlang::get_env(var_quo, default = baseenv())
          while (!identical(scope, emptyenv()) && !identical(scope, baseenv())) {
            if (exists(accessor, envir = scope, inherits = FALSE)) {
              if (bindingIsActive(accessor, scope) ||
                  rlang::env_binding_are_lazy(scope, accessor)[[1L]]) {
                direct_column <- FALSE
                break
              }
              value <- get(accessor, envir = scope, inherits = FALSE)
              if (is.function(value)) {
                direct_column <- identical(value, get(accessor, envir = baseenv()))
                break
              }
            }
            scope <- parent.env(scope)
          }
        } else direct_column <- identical(head, quote(base::`$`)) ||
          identical(head, quote(base::`[[`))
      }
      if (defer && !direct_column) return(NULL)
    }
    column <- if (is.symbol(expr)) as.character(expr) else if (direct_column) as.character(expr[[3L]]) else ""
    if (defer && identical(column, "PANEL")) return(NULL)
    source_column <- nzchar(column) && is.data.frame(data) && column %in% names(data)
    if (defer && is.symbol(expr) && !source_column) {
      binding_env <- rlang::get_env(var_quo)
      while (!identical(binding_env, emptyenv())) {
        if (exists(column, envir = binding_env, inherits = FALSE)) {
          if (bindingIsActive(column, binding_env) ||
              rlang::env_binding_are_lazy(binding_env, column)[[1L]])
            return(NULL)
          break
        }
        binding_env <- parent.env(binding_env)
      }
    }
    ordinary_data <- identical(class(data), "data.frame") ||
      identical(class(data), c("tbl_df", "tbl", "data.frame"))
    d <- if (ordinary_data && source_column &&
             (direct_column || !column %in% c(".data", ".env"))) {
      data[[column]]
    } else {
      tryCatch(
        rlang::eval_tidy(var_quo, data = if (is.data.frame(data)) data else NULL),
        error = function(e) {
          cli::cli_abort("Cannot infer the {axis}-axis scale from the mapping.", parent = e)
        }
      )
    }
    if (length(d) == 0L) next
    if (defer && any(!class(d) %in% c(
      "factor", "ordered", "Date", "POSIXct", "POSIXlt", "POSIXt",
      "hms", "difftime", "numeric", "integer", "character", "logical"
    ))) return(NULL)
    if (defer && inherits(d, "difftime") && !inherits(d, "hms")) return(NULL)
    if (is.atomic(d) && is.infinite(d[[1L]]) &&
        (is.object(d) || is.infinite(d[[length(d)]])) && all(is.infinite(d))) next
    type <- if (is.factor(d) || is.character(d) || is.logical(d)) {
      "discrete"
    } else if (inherits(d, "Date")) {
      "date"
    } else if (inherits(d, c("POSIXct", "POSIXt"))) {
      "datetime"
    } else if (inherits(d, "hms")) {
      "time"
    } else "continuous"
    constructor <- paste0("scale_", axis, "_", type)
    if (defer) {
      # Native scale discovery checks the plot's own environment first.
      constructors <- if (is.ordered(d)) c(paste0("scale_", axis, "_ordinal"), constructor) else constructor
      for (name in constructors) {
        env <- plot$plot_env
        while (is.environment(env) && !identical(env, emptyenv())) {
          if (exists(name, envir = env, inherits = FALSE)) {
            if (bindingIsActive(name, env) ||
                rlang::env_binding_are_lazy(env, name)[[1L]]) return(NULL)
            candidate <- get(name, envir = env, inherits = FALSE)
            if (is.function(candidate)) {
              if (name != constructor ||
                  !identical(candidate, getExportedValue("ggplot2", constructor))) return(NULL)
              break
            }
          }
          env <- parent.env(env)
        }
      }
    }
    return(constructor)
  }
  if (defer) NULL else paste0("scale_", axis, "_continuous")
}

# ggplot2 lets a layer omit a facet column and repeat across trained panels.
.facet_possible_columns <- function(plot, facets) {
  if (any(vapply(facets, function(x) !is.symbol(rlang::get_expr(x)), logical(1)))) {
    plot_names <- names(plot$data)
    previous <- plot_names
    layer_names <- lapply(plot$layers, function(layer) {
      data <- layer$data
      if (!is.data.frame(data)) return(NULL)
      current <- names(data)
      if (identical(current, previous)) return(NULL)
      previous <<- current
      current
    })
    additions <- unlist(layer_names, use.names = FALSE)
    if (!length(additions) && !anyDuplicated(plot_names)) plot_names else unique(c(plot_names, additions))
  }
}

.facet_layer_mask <- function(data, possible_columns) {
  if (!length(possible_columns)) return(data)
  columns <- names(data)
  if (identical(possible_columns, columns)) return(data)
  absent <- setdiff(possible_columns, columns)
  if (!length(absent)) return(data)
  bindings <- rlang::new_environment(as.list(data))
  undefined <- function() {
    rlang::abort("Facet column unavailable in this layer.", class = "utilsr_missing_facet_column")
  }
  rlang::env_bind_active(bindings, !!!rlang::rep_named(absent, list(undefined)))
  mask <- rlang::new_data_mask(bindings)
  mask$.data <- rlang::as_data_pronoun(mask)
  mask
}

# A literal mapping to an empty data column cannot supply new layer rows.
.plot_source_columns_only <- function(mapping, columns) {
  is_source <- function(value) {
    expr <- rlang::get_expr(value)
    if (is.null(expr)) return(TRUE)
    if (is.symbol(expr)) return(as.character(expr) %in% columns)
    if (!is.call(expr) || length(expr) != 3L || !identical(expr[[2L]], quote(.data)))
      return(FALSE)
    if (identical(expr[[1L]], quote(`$`)) && is.symbol(expr[[3L]]))
      return(as.character(expr[[3L]]) %in% columns)
    identical(expr[[1L]], quote(`[[`)) && rlang::is_string(expr[[3L]]) &&
      expr[[3L]] %in% columns
  }
  for (value in mapping) if (!is_source(value)) return(FALSE)
  TRUE
}

# Names referenced by standard wrap and grid facet expressions.
.plot_facet_columns <- function(plot) {
  params <- plot$facet$params
  facets <- c(params$facets, params$rows, params$cols)
  if (!length(facets)) return(NULL)
  facet_names <- names(facets)
  if (!anyDuplicated(facet_names) && length(facet_names) == length(facets) &&
      all(vapply(seq_along(facets), function(i) {
        expr <- rlang::get_expr(facets[[i]])
        is.symbol(expr) && identical(as.character(expr), facet_names[[i]])
      }, logical(1L)))) return(facet_names)
  static_lookup <- function(expr, env) {
    if (rlang::is_string(expr)) return(expr)
    if (!is.symbol(expr)) return(character())
    name <- as.character(expr)
    while (!identical(env, emptyenv()) && !rlang::env_has(env, name)[[1L]]) {
      env <- parent.env(env)
    }
    if (identical(env, emptyenv()) || bindingIsActive(name, env) ||
        rlang::env_binding_are_lazy(env, name)[[1L]]) return(character())
    value <- get(name, envir = env, inherits = FALSE)
    if (is.character(value) && !is.object(value) && is.null(dim(value))) value else character()
  }
  symbols <- function(expr, env) {
    if (rlang::is_missing(expr)) return(character())
    if (is.symbol(expr)) return(as.character(expr))
    if (!is.call(expr)) return(character())
    name <- rlang::call_name(expr)
    if (length(expr) == 3L && (identical(name, "$") || identical(name, "[[")) &&
        (is.symbol(expr[[3L]]) && identical(name, "$") || rlang::is_string(expr[[3L]]))) {
      if (identical(expr[[2L]], quote(.env))) return(character())
      if (identical(expr[[2L]], quote(.data))) return(as.character(expr[[3L]]))
    }
    if (isTRUE(name %in% c("exists", "get", "get0", "mget")) && length(expr) > 1L) {
      selector <- match("x", names(expr))
      if (is.na(selector)) {
        selector <- if (is.null(names(expr))) 2L else match("", names(expr)[-1L]) + 1L
      }
      possible <- if (!is.na(selector)) static_lookup(expr[[selector]], env)
      if (length(possible)) return(possible)
    }
    unlist(lapply(as.list(expr)[-1L], symbols, env = env), use.names = FALSE)
  }
  unique(c(names(facets), unlist(lapply(facets, function(x) {
    symbols(rlang::get_expr(x), rlang::get_env(x, default = emptyenv()))
  }), use.names = FALSE)))
}

.scale_inference_parent <- function(scales) {
  methods <- lapply(c("add_defaults", "add_missing"), function(name) {
    method <- scales[[name]]
    if (inherits(method, "ggproto_method")) environment(method)[["f"]] else method
  })
  names(methods) <- c("add_defaults", "add_missing")
  do.call(ggplot2::ggproto, c(list(NULL), methods), quote = TRUE, envir = baseenv())
}

.clone_plot_position <- function(position) {
  copy <- do.call(ggplot2::ggproto, list(NULL, position), envir = baseenv())
  current <- position
  repeat {
    rlang::env_coalesce(copy, current)
    if (!is.function(current$super)) break
    current <- current$super()
    if (is.null(current)) break
  }
  copy
}

.clone_plot_scales <- function(scales) {
  flatten <- function(original, copy) {
    parent <- original
    while (is.function(parent$super)) {
      candidate <- parent$super()
      if (!identical(class(candidate), class(original))) break
      parent <- candidate
    }
    # Copy bindings by value without forcing deferred settings.
    result <- do.call(ggplot2::ggproto, list(NULL, parent), envir = baseenv())
    object <- copy
    while (!identical(object, parent)) {
      rlang::env_coalesce(result, object)
      if (!is.function(object$super)) break
      object <- object$super()
      if (is.null(object)) break
    }
    attributes(result) <- attributes(copy)
    result
  }
  copy <- scales$clone()
  copy$scales <- Map(flatten, scales$scales, copy$scales)
  # ggplot2 fills derived secondary-axis fields in place when a plot is drawn;
  # a child axis keeps those fills out of the input plot.
  for (scale in copy$scales) {
    if (inherits(scale$secondary.axis, "AxisSecondary"))
      scale$secondary.axis <- do.call(ggplot2::ggproto, list(NULL, scale$secondary.axis))
  }
  if (!is.null(copy$.fmt_expand_parent))
    copy$.fmt_expand_parent <- .scale_inference_parent(copy$.fmt_expand_parent)
  flatten(scales, copy)
}

# Apply padding after ggplot2 selects a scale from actual layer values.
.add_expansion_defaults <- function(self, data, env) {
  .apply_deferred_scale_settings(self, "add_defaults", data, env)
}

.add_expansion_missing <- function(self, aesthetics, env) {
  .apply_deferred_scale_settings(self, "add_missing", aesthetics, env)
}

# ---- Exported ----

#' Flatten nested patchwork objects
#'
#' Recursively extract ordinary grid cells from nested patchwork objects and
#' arrange them in a new patchwork, optionally selecting or reordering cells.
#' \code{flatten_patchwork()} is the same function under its original name,
#' kept for existing code.
#'
#' @param plots A ggplot, patchwork object, grob, or nested list of these objects.
#' @param ... Named layout arguments passed to
#'   \code{\link[patchwork:wrap_plots]{patchwork::wrap_plots()}},
#'   such as \code{nrow}, \code{ncol}, \code{design}, \code{guides} and
#'   \code{axis_titles}. Unknown, unnamed and duplicate arguments are rejected.
#'   Supply additional graphics in \code{plots} as a list.
#' @param select_inds Integer indices applied after flattening. Positive indices
#'   select and may repeat plots; negative indices exclude plots. Zero is ignored.
#'   Missing, fractional, mixed-sign and out-of-range indices are rejected.
#'   Duplicate cell names matched by a character \code{design} are rejected;
#'   use an unnamed list to repeat cells by position in that design.
#' @param nrow_inds_order Single positive integer, at most the number of selected
#'   plots, to reorder them by interleaving rows. Applied after selection; it does
#'   not set the output layout's \code{nrow}. With \code{ceiling(n / nrow_inds_order)}
#'   output columns for \code{n} selected cells, plots take the positions that
#'   \code{byrow = FALSE} with \code{nrow = nrow_inds_order} would give them;
#'   unlike \code{byrow}, the cells themselves are reordered, so tags then run
#'   across rows instead of down columns.
#'
#' @return A patchwork object with ordinary grid cells at one level. Insets and
#'   their main plot stay together and count as one cell for selection/reordering.
#'   Containers marked with \code{patchwork::free()} also remain intact.
#'
#' @details Top-level plot annotations and the \code{guides}, \code{axes},
#'   \code{axis_titles} and \code{tag_level} settings are retained for patchwork
#'   input. Explicit arguments in \code{...} override inherited settings; an
#'   explicit \code{axes} without \code{axis_titles} also drops the inherited
#'   \code{axis_titles}, which then follows \code{axes} as in \code{wrap_plots()}.
#'   Grid geometry (dimensions, widths, heights and design) is rebuilt using
#'   \code{...}; nested annotation and tagging scopes are not promoted.
#'   Selection indices refer to the extracted cells, including spacers, guide
#'   areas and wrapped graphics. A main plot with its insets, or a protected
#'   \code{free()} container, occupies one selection index. Named list entries
#'   that produce one cell retain their name; names inside nested lists are
#'   retained without container-name prefixes. These cell names can be matched
#'   to a character layout design by \code{wrap_plots()}.
#'
#'   Tags from \code{plot_annotation(tag_levels)}, including custom tag vectors,
#'   are assigned in output order, so they follow \code{select_inds} and
#'   \code{nrow_inds_order} rather than the original positions.
#'
#'   Insets are emitted alongside ordinary hosts at the same layout level,
#'   allowing shared axes and axis titles to be collected. Composite inset hosts
#'   remain intact. The returned object's \code{length()} and \code{[[} follow
#'   native patchwork child indexing and include inset objects; selection and
#'   row interleaving use complete cells, including each host's insets.
#'   Nested lists are unwrapped before binding each inset to its preceding host,
#'   so list and patchwork inputs retain the same inset boundaries.
#'
#'   Flattening ordinary containers removes their nested collection scopes,
#'   including inner \code{guides = "keep"} or \code{guides = "collect"} settings.
#'   Collection is determined by the retained top-level settings and \code{...}.
#'   Guide areas move to the same output level; when collecting guides,
#'   patchwork uses only the first guide area if several are present. Use
#'   \code{patchwork::wrap_elements(full = group)} to retain an entire group,
#'   including its nested collection scopes, as one wrapped cell.
#'
#' @family plot formatting
#'
#' @examples
#' library(ggplot2)
#' library(patchwork)
#' p1 <- ggplot(mtcars, aes(mpg, disp)) + geom_point()
#' p2 <- ggplot(mtcars, aes(gear, disp, group = gear)) + geom_boxplot()
#' p3 <- ggplot(mtcars, aes(factor(gear))) + geom_bar()
#' p4 <- ggplot(mtcars, aes(factor(cyl), mpg)) + geom_violin()
#'
#' \donttest{
#' # Flatten nested patchwork
#' nested <- (p1 | p2) / (p3 | p4)
#' fmt_flatten(nested, nrow = 1)
#'
#' # Select specific sub-plots
#' fmt_flatten(nested, select_inds = c(1, 3))
#'
#' # Interleave indices 1, 3, 2, 4, then arrange in two columns
#' fmt_flatten(nested, nrow_inds_order = 2, ncol = 2)
#'
#' # Retain the overall title and collect matching axis titles
#' annotated <- nested + plot_annotation(title = "Example plots")
#' fmt_flatten(annotated, ncol = 2, axis_titles = "collect")
#'
#' # Names determine placement in a character design
#' fmt_flatten(list(B = p2, A = p1), design = "AB")
#'
#' # Keep a composite inset host together
#' inset_group <- wrap_plots(list(p1 | p2)) +
#'   inset_element(p3, .5, .5, 1, 1, align_to = "full")
#' fmt_flatten(list(inset_group, p4), ncol = 2)
#'
#' # Retain a nested guide scope inside a wrapped cell
#' kept_group <- (p1 | p2) + plot_layout(guides = "keep")
#' fmt_flatten(list(wrap_elements(full = kept_group), p3), guides = "collect")
#' }
#'
#' @export
fmt_flatten <- function(plots, ..., select_inds = NULL, nrow_inds_order = NULL) {
  error_call <- environment()
  dots <- list(...)
  if (length(dots)) {
    dot_names <- names(dots)
    if (is.null(dot_names) || any(is.na(dot_names) | !nzchar(dot_names))) {
      cli::cli_abort("All arguments in {.code ...} must be named layout controls; supply additional graphics in {.arg plots} as a list.")
    }
    if (anyDuplicated(dot_names)) {
      cli::cli_abort("Layout control names in {.code ...} must be unique.")
    }
    allowed <- setdiff(names(formals(patchwork::wrap_plots)), "...")
    unknown <- setdiff(dot_names, allowed)
    if (length(unknown)) {
      cli::cli_abort("Unknown layout control in {.code ...}: {.arg {unknown}}.")
    }
  }
  for (arg in c("nrow", "ncol")) {
    value <- dots[[arg]]
    if (!is.null(value) && (!is.numeric(value) || is.object(value) || !is.null(dim(value)) ||
        length(value) != 1L || !is.finite(value) || value < 1 ||
        value > .Machine$integer.max || value != trunc(value)))
      cli::cli_abort("{.arg {arg}} must be NULL or a single supported positive integer.")
  }
  if (is.character(dots$design) && (length(dots$design) != 1L ||
      !is.null(dim(dots$design)) || anyNA(dots$design)))
    cli::cli_abort("A character {.arg design} must be one non-missing layout string.")
  is_inset <- .is_layout_inset
  is_free <- function(plot) {
    inherits(plot, "free_plot") && (!inherits(plot, "patchwork") ||
      match("free_plot", class(plot)) < match("patchwork", class(plot)))
  }
  flatten_lists <- function(plot_obj) {
    # Classed lists such as data frames are reported, not walked into.
    if (!is.list(plot_obj) || is.object(plot_obj)) {
      return(list(plot_obj))
    }
    if (!is.null(dim(plot_obj))) cli::cli_abort("Plot lists must be one-dimensional.", call = error_call)
    nested <- function(x) is.list(x) && !is.object(x)
    # A flat list already carries the cell names needed by character designs.
    if (!any(vapply(plot_obj, nested, logical(1)))) return(plot_obj)
    plot_names <- names(plot_obj)
    unlist(lapply(seq_along(plot_obj), function(i) {
      children <- flatten_lists(plot_obj[[i]])
      if (length(children) == 1L && is.null(names(children)) &&
          !is.null(plot_names) && nzchar(plot_names[i])) {
        names(children) <- plot_names[i]
      }
      children
    }), recursive = FALSE)
  }
  flatten_recursive <- function(plot_obj) {
    if (is_free(plot_obj)) {
      return(list(list(plot = plot_obj, insets = list())))
    }
    if (!inherits(plot_obj, "patchwork")) {
      if (inherits(plot_obj, c("ggplot", "grob"))) {
        return(list(list(plot = plot_obj, insets = list())))
      }
      if (!is.list(plot_obj) || is.object(plot_obj)) {
        cli::cli_abort("Input must contain ggplot, patchwork, or grob objects, not {.cls {class(plot_obj)}}.",
                       call = error_call)
      }
      children <- flatten_lists(plot_obj)
    } else {
      children <- if (length(plot_obj) >= 2L && identical(class(plot_obj)[1L], "patchwork") &&
                      is.null(attr(plot_obj, "patchwork_free_settings", exact = TRUE))) {
        tryCatch(.patchwork_children(plot_obj), error = function(e) NULL)
      }
      if (is.null(children)) {
        children <- vector("list", length(plot_obj))
        for (i in seq_along(children)) {
          children[[i]] <- tryCatch(plot_obj[[i]], error = function(e) {
            cli::cli_abort("Cannot read patchwork child {i}.", parent = e, call = error_call)
          })
        }
      }
    }
    n <- length(children)
    child_names <- names(children)
    if (n >= 2L && (is.null(child_names) || all(nzchar(child_names, keepNA = TRUE) %in% TRUE)) &&
        all(vapply(children, function(child) {
          inherits(child, c("ggplot", "grob")) && !inherits(child, c("patchwork", "inset_patch"))
        }, logical(1L)))) {
      return(lapply(children, function(child) list(plot = child, insets = list())))
    }
    if (n && is_inset(children[[1L]])) {
      cli::cli_abort("An inset must follow its main plot.", call = error_call)
    }
    cells <- vector("list", n)
    i <- 1L
    while (i <= n) {
      child <- children[[i]]
      next_i <- i + 1L
      while (next_i <= n && is_inset(children[[next_i]])) {
        next_i <- next_i + 1L
      }
      insets <- if (next_i > i + 1L) children[seq.int(i + 1L, next_i - 1L)] else list()
      child_cells <- if (length(insets)) {
        if (!inherits(child, c("ggplot", "grob"))) {
          cli::cli_abort("Input must contain ggplot, patchwork, or grob objects, not {.cls {class(child)}}.",
                         call = error_call)
        }
        list(list(plot = child, insets = insets))
      } else flatten_recursive(child)
      if (length(child_cells) == 1L && is.null(names(child_cells)) &&
          !is.null(child_names) && nzchar(child_names[i])) {
        names(child_cells) <- child_names[i]
      }
      cells[[i]] <- child_cells
      i <- next_i
    }
    unlist(cells, recursive = FALSE)
  }

  if (is_inset(plots)) cli::cli_abort("An inset must follow its main plot.", call = error_call)
  all_subplots <- flatten_recursive(plots)

  if (!is.null(select_inds)) {
    valid <- is.numeric(select_inds) && !is.object(select_inds) && !is.complex(select_inds) &&
      is.null(dim(select_inds))
    if (valid && length(select_inds)) {
      lower <- min(select_inds)
      upper <- max(select_inds)
      valid <- isTRUE(lower >= -length(all_subplots) && upper <= length(all_subplots) &&
        (lower >= 0 || upper <= 0)) &&
        (is.integer(select_inds) || all(select_inds == trunc(select_inds)))
    }
    if (!valid) {
      cli::cli_abort("{.arg select_inds} must contain finite integer indices within the plot range, without mixing positive and negative indices.")
    }
    identity_order <- length(select_inds) > 0L && length(select_inds) == length(all_subplots) &&
      isTRUE(select_inds[[1L]] == 1L && select_inds[[length(select_inds)]] == length(all_subplots)) &&
      isFALSE(is.unsorted(select_inds, strictly = TRUE))
    if (!identity_order) all_subplots <- all_subplots[select_inds]
  }
  if (length(all_subplots) == 0L) {
    cli::cli_abort("There are no plots to arrange after flattening and selection.")
  }

  if (!is.null(nrow_inds_order)) {
    if (!is.numeric(nrow_inds_order) || is.object(nrow_inds_order) || is.complex(nrow_inds_order) ||
        !is.null(dim(nrow_inds_order)) || length(nrow_inds_order) != 1L ||
        !is.finite(nrow_inds_order) || nrow_inds_order != trunc(nrow_inds_order) ||
        nrow_inds_order < 1 || nrow_inds_order > length(all_subplots)) {
      cli::cli_abort("{.arg nrow_inds_order} must be a single positive integer no larger than the number of selected plots.")
    }
    n <- length(all_subplots)
    if (nrow_inds_order > 1L && nrow_inds_order < n) {
      n_rows <- as.integer(nrow_inds_order)
      lengths <- rep.int(n %/% n_rows, n_rows)
      extra <- seq_len(n %% n_rows)
      lengths[extra] <- lengths[extra] + 1L
      indices <- sequence(lengths, from = seq_len(n_rows), by = n_rows)
      all_subplots <- all_subplots[indices]
    }
  }

  layout_args <- list()
  annotation <- NULL
  if (inherits(plots, "patchwork") && !is_free(plots)) {
    annotation <- plots$patches$annotation
    layout_args <- plots$patches$layout[c("guides", "axes", "axis_titles", "tag_level")]
    layout_args <- layout_args[!vapply(layout_args, is.null, logical(1))]
  }
  if (is.character(dots$design) && !is.null(names(all_subplots))) {
    area_names <- sort(setdiff(unique(trimws(strsplit(dots$design, "")[[1]])), c("", "#")))
    area_indices <- match(names(all_subplots), area_names)
    if (!anyNA(area_indices)) {
      if (anyDuplicated(area_indices)) {
        cli::cli_abort("Cell names must be unique when matched to a character {.arg design}; use an unnamed list to repeat cells by position.")
      }
      if (length(area_indices) < length(area_names)) {
        named_cells <- vector("list", length(area_names))
        names(named_cells) <- area_names
        named_cells[area_indices] <- all_subplots
        named_cells[vapply(named_cells, is.null, logical(1))] <-
          list(list(plot = patchwork::plot_spacer(), insets = list()))
        all_subplots <- named_cells
      } else if (is.unsorted(area_indices)) {
        all_subplots <- all_subplots[order(area_indices)]
      }
    }
  }
  if (any(vapply(all_subplots, function(cell) length(cell$insets) > 0L, logical(1)))) {
    plot_objects <- unlist(lapply(all_subplots, function(cell) {
      c(list(cell$plot), cell$insets)
    }), recursive = FALSE, use.names = FALSE)
  } else {
    plot_objects <- unname(lapply(all_subplots, "[[", "plot"))
  }
  if (length(dots)) layout_args <- layout_args[setdiff(names(layout_args), names(dots))]
  # As in wrap_plots(), axis titles follow an explicit `axes` unless given.
  if ("axes" %in% names(dots) && !"axis_titles" %in% names(dots)) {
    layout_args$axis_titles <- NULL
  }
  result <- do.call(patchwork::wrap_plots, c(list(plot_objects), layout_args, dots))
  if (!is.null(annotation)) result <- result + annotation
  result
}

#' @rdname fmt_flatten
#' @export
flatten_patchwork <- fmt_flatten

# NOTE: `.resolve_theme()` moved to utils-resolve.R (shared `.resolve_*` family).
