# =============================================================================
# fmt_point.R -- Add data points to a plot (point / jitter / beeswarm)
# =============================================================================
#
# Architecture (2 layers):
#
#   L1  fmt_point(plot, type, data, shape, size, ...)   -- public API
#         +-- L2  .fmt_point_layer()   isolate returned layer construction
#         +-- L2  .shape_convert()   shape name or code -> ggplot2 shape
#         +-- L2  .fmt_point_stage_args()   preserve staged aesthetics
#         +-- L2  .fmt_point_sample()   sample resolved layer data
#         +-- L2  .fmt_point_draw_panel()   white underlay for open symbols
#         +-- L2  .fmt_point_draw_key()     matching symbol keys
#         +-- L2  .fmt_point_jitterdodge_setup()   legacy group-only dodge
#         +-- L2  .fmt_point_position_setup()    resolve actual dodge groups
#         +-- L2  .fmt_point_position_layer()    delegate native positioning
# =============================================================================

#' Add Data Points to a Plot
#'
#' Unified function to overlay data points on ggplot objects. Supports
#' plain points, jittered points, and beeswarm layout. Automatically
#' detects group aesthetics to apply dodge positioning.
#'
#' @param plot A ggplot, patchwork, or list of ggplot objects.
#' @param type Point layout type: \code{"point"} (default), \code{"jitter"},
#'   or \code{"beeswarm"}.
#' @param data Data for the point layer. Default \code{NULL} inherits from plot.
#'   Can be a data.frame or a function/formula applied to the plot data
#'   (e.g. \code{~ subset(.x, value > 10)}). Functions and formulas are evaluated
#'   at plot build time, before optional sampling.
#' @param shape Point shape. Default 19 (solid circle). Omitted values preserve
#'   mapped shapes; explicitly supplied values override mappings.
#' @param size Point size. Default 1. Omitted values preserve mapped sizes;
#'   explicitly supplied values override mappings.
#' @param white_border Logical. If \code{TRUE}, converts shapes to fillable
#'   versions (21-25) with white stroke, retaining scaled colours as fills.
#'   Other symbols retain their shape and colour over a white underlay.
#'   Default \code{FALSE}.
#' @param dodge.width Dodge width for grouped data. Default 0.8.
#'   Set to 0 to disable dodging.
#' @param jitter.args Named list of jitter arguments. Only used when
#'   \code{type = "jitter"}. Defaults: \code{list(width = 0.2, height = 0)}.
#'   Width and height must be non-negative numbers or \code{NULL} for native
#'   ggplot2 defaults.
#' @param beeswarm.args Named list of beeswarm arguments. Only used when
#'   \code{type = "beeswarm"}.
#'   Defaults: \code{list(cex = 3, corral = "wrap", corral.width = 0.5)}.
#'   Also accepts \code{method}, \code{side}, \code{priority}, \code{fast},
#'   \code{orientation}, \code{groupOnX}, \code{preserve.data.axis}, and
#'   \code{beeswarmArgs} when supported by ggbeeswarm. Values override the same
#'   arguments in \code{...}; use \code{dodge.width} to control dodging.
#' @param sample_n Non-negative integer or \code{NULL}. When set, subsample data
#'   before plotting to reduce overplotting. An explicit \code{group} mapping or a fixed group
#'   takes priority; otherwise discrete color/fill mappings form joint strata,
#'   including expressions. Existing facet variables add separate strata.
#'   Sampling takes at most \code{sample_n} points \strong{per group}; missing
#'   group values form a separate group. Continuous color/fill mappings do not
#'   define sampling groups. Numeric group and facet values remain distinct
#'   even when their printed labels coincide.
#'   Sampling requires scalar fixed aesthetics; put
#'   external row vectors into \code{data} and map its columns instead.
#'   Configuration vectors in base \code{factor()}, \code{ordered()}, and
#'   \code{cut()} calls are allowed.
#'   Default \code{NULL} (no sampling).
#' @param seed Random seed for reproducible sampling. Default 42. Sampling
#'   preserves the caller's random-number state.
#' @param rasterize Logical. If \code{TRUE}, rasterizes the point layer
#'   via \code{ggrastr::rasterise} for large datasets. Default \code{FALSE}.
#' @param rasterize.dpi Integer, DPI for rasterization. Default 300.
#' @param ... Additional arguments passed to \code{geom_point} or
#'   \code{geom_beeswarm}. An explicit \code{position} overrides automatic
#'   point/jitter positioning. Supplied position objects and their inherited
#'   settings are copied separately for each plot leaf. \code{pch} is an alias
#'   for \code{shape}; for point/jitter layouts, \code{cex} is an alias for
#'   \code{size}. Explicit \code{shape} and \code{size} take precedence.
#'   Supply at most one of \code{color} and \code{colour}.
#'
#' @return Same type as input (ggplot, patchwork, or list).
#'
#' @examples
#' library(ggplot2)
#' p <- ggplot(iris, aes(Species, Sepal.Length)) + geom_boxplot()
#'
#' # Plain points
#' fmt_point(p, color = "steelblue", alpha = 0.5)
#'
#' # Jittered points
#' fmt_point(p, type = "jitter", color = "red", alpha = 0.5)
#'
#' # Custom jitter width
#' fmt_point(p, type = "jitter", jitter.args = list(width = 0.4), alpha = 0.5)
#'
#' # Beeswarm
#' fmt_point(p, type = "beeswarm", color = "darkgreen", size = 1.2)
#'
#' # White border effect
#' fmt_point(p, type = "jitter", fill = "purple",
#'           white_border = TRUE, size = 2)
#'
#' # Grouped data (auto-dodge)
#' p2 <- ggplot(iris, aes(Species, Sepal.Length, color = Species)) +
#'   geom_boxplot()
#' fmt_point(p2, type = "jitter", alpha = 0.5)
#'
#' # Subsample when too many points
#' fmt_point(p, type = "jitter", sample_n = 20, alpha = 0.5)
#'
#' # Stratified sampling (per group)
#' fmt_point(p2, type = "jitter", sample_n = 10, alpha = 0.5)
#'
#' @export
#' @family plot formatting
fmt_point <- function(plot,
                      type = c("point", "jitter", "beeswarm"),
                      data = NULL,
                      shape = 19,
                      size = 1,
                      white_border = FALSE,
                      dodge.width = 0.8,
                      jitter.args = list(width = 0.2, height = 0),
                      beeswarm.args = list(cex = 3, corral = "wrap", corral.width = 0.5),
                      sample_n = NULL,
                      seed = 42,
                      rasterize = FALSE,
                      rasterize.dpi = 300,
                      ...) {
  type <- match.arg(type)
  shape_missing <- missing(shape)
  size_missing <- missing(size)
  if (!is.null(sample_n) &&
      (!is.numeric(sample_n) || is.object(sample_n) || !is.null(dim(sample_n)) ||
       length(sample_n) != 1L || !is.finite(sample_n) ||
       sample_n < 0 || sample_n != floor(sample_n))) {
    cli::cli_abort("{.arg sample_n} must be a non-negative integer or NULL.")
  }
  if (!is.null(sample_n) && !is.null(seed) &&
      (!is.numeric(seed) || is.object(seed) || !is.null(dim(seed)) ||
       length(seed) != 1L || !is.finite(seed) ||
       seed != floor(seed) || abs(seed) > .Machine$integer.max)) {
    cli::cli_abort("{.arg seed} must be a finite integer or NULL.")
  }
  for (name in c("white_border", "rasterize")) {
    value <- get(name)
    if (!is.logical(value) || !is.null(dim(value)) || length(value) != 1L || is.na(value)) {
      cli::cli_abort("{.arg {name}} must be TRUE or FALSE.")
    }
  }
  if (!is.numeric(dodge.width) || is.object(dodge.width) || !is.null(dim(dodge.width)) ||
      length(dodge.width) != 1L || !is.finite(dodge.width) || dodge.width < 0) {
    cli::cli_abort("{.arg dodge.width} must be one finite non-negative number.")
  }
  if (rasterize && (!is.numeric(rasterize.dpi) || is.object(rasterize.dpi) ||
      !is.null(dim(rasterize.dpi)) || length(rasterize.dpi) != 1L ||
      !is.finite(rasterize.dpi) || rasterize.dpi <= 0)) {
    cli::cli_abort("{.arg rasterize.dpi} must be one finite positive number.")
  }

  # Jitter defaults
  jit <- list(width = 0.2, height = 0)
  if (type == "jitter") {
    if (!is.list(jitter.args) || is.object(jitter.args) || !is.null(dim(jitter.args)) ||
        (length(jitter.args) && (is.null(names(jitter.args)) ||
         anyNA(names(jitter.args)) || any(!nzchar(names(jitter.args))) ||
         anyDuplicated(names(jitter.args))))) {
      cli::cli_abort("{.arg jitter.args} must be a list with unique, non-empty names.")
    }
    if (length(setdiff(names(jitter.args), c("width", "height")))) {
      cli::cli_abort("{.arg jitter.args} only accepts width and height.")
    }
    jit <- utils::modifyList(jit, jitter.args, keep.null = TRUE)
    for (name in names(jit)) {
      value <- jit[[name]]
      if (!is.null(value) && (!is.numeric(value) || is.object(value) ||
          !is.null(dim(value)) || length(value) != 1L ||
          !is.finite(value) || value < 0)) {
        cli::cli_abort("{.arg jitter.args} {.val {name}} must be non-negative or NULL.")
      }
    }
  }
  if (type == "point") { jit$width <- 0; jit$height <- 0 }

  # Beeswarm defaults
  bee <- list(cex = 3, corral = "wrap", corral.width = 0.5)
  if (type == "beeswarm") {
    if (!requireNamespace("ggbeeswarm", quietly = TRUE)) {
      cli::cli_abort("Package {.pkg ggbeeswarm} is required for type='beeswarm'.")
    }
    if (!is.list(beeswarm.args) || is.object(beeswarm.args) || !is.null(dim(beeswarm.args)) ||
        (length(beeswarm.args) && (is.null(names(beeswarm.args)) ||
         anyNA(names(beeswarm.args)) || any(!nzchar(names(beeswarm.args))) ||
         anyDuplicated(names(beeswarm.args))))) {
      cli::cli_abort("{.arg beeswarm.args} must be a list with unique, non-empty names.")
    }
    allowed <- intersect(c(setdiff(names(formals(ggbeeswarm::position_beeswarm)),
                                  "dodge.width"), "beeswarmArgs"),
                         names(formals(ggbeeswarm::geom_beeswarm)))
    unknown <- setdiff(names(beeswarm.args), allowed)
    if (length(unknown)) {
      cli::cli_abort("{.arg beeswarm.args} contains unsupported names: {.val {unknown}}.")
    }
    bee <- utils::modifyList(bee, beeswarm.args, keep.null = TRUE)
  }

  fmt_point_one <- function(p) {
    params <- list(size = size, shape = shape, ...)
    if ("pch" %in% names(params)) {
      if (shape_missing) params["shape"] <- params["pch"]
      params["pch"] <- NULL
      shape_missing <- FALSE
    }
    if (type != "beeswarm" && "cex" %in% names(params)) {
      if (size_missing) params["size"] <- params["cex"]
      params["cex"] <- NULL
      size_missing <- FALSE
    }
    if ("color" %in% names(params)) {
      if ("colour" %in% names(params)) {
        cli::cli_abort("Supply only one of {.arg color} and {.arg colour}.")
      }
      params["colour"] <- params["color"]
      params[["color"]] <- NULL
    }
    layer_mapping <- if (isFALSE(params[["inherit.aes"]])) list() else as.list(p$mapping)
    layer_mapping[names(params[["mapping"]])] <- as.list(params[["mapping"]])
    if (shape_missing && !is.null(layer_mapping[["shape"]])) params[["shape"]] <- NULL
    if (size_missing && !is.null(layer_mapping[["size"]])) params[["size"]] <- NULL
    for (aes_name in intersect(names(params), names(layer_mapping))) {
      if (!is.null(params[[aes_name]])) layer_mapping[[aes_name]] <- NULL
    }

    # --- Subsample data ---
    if (!is.null(sample_n)) {
      fixed <- params[intersect(names(params), ggplot2::GeomPoint$aesthetics())]
      facet_params <- p$facet$params
      facets <- c(facet_params[["facets"]], facet_params[["rows"]], facet_params[["cols"]])
      facet_columns <- .facet_possible_columns(p, facets)
      if (is.function(data) || rlang::is_formula(data)) {
        sampled_data <- function(d) .fmt_point_sample(data_fun(d), mapping, sample_n, seed,
                                                     fixed, facets, facet_columns)
        environment(sampled_data) <- list2env(list(
          .fmt_point_sample = .fmt_point_sample, data_fun = rlang::as_function(data),
          mapping = layer_mapping, sample_n = sample_n, seed = seed, fixed = fixed,
          facets = facets, facet_columns = facet_columns
        ), parent = baseenv())
        data <- sampled_data
      } else {
        data <- .fmt_point_sample(data %||% p$data, layer_mapping, sample_n, seed,
                                  fixed, facets, facet_columns)
      }
    }

    # --- Compute position ---
    if (type != "beeswarm" && !"position" %in% names(params)) {
      has_group <- any(c("group", "fill", "colour", "linetype", "shape", "size", "alpha") %in%
                         names(layer_mapping))
      position <- if (dodge.width == 0 || !has_group) {
        if (isTRUE(jit$width == 0) && isTRUE(jit$height == 0)) {
          ggplot2::position_identity()
        } else {
          ggplot2::position_jitter(width = jit$width, height = jit$height, seed = 42)
        }
      } else {
        if (isTRUE(jit$width == 0) && isTRUE(jit$height == 0)) {
          dodge <- ggplot2::position_dodge(width = dodge.width, preserve = "total")
        } else {
          dodge <- ggplot2::position_jitterdodge(
            jitter.width = jit$width, jitter.height = jit$height,
            dodge.width = dodge.width, seed = 42
          )
          if (utils::packageVersion("ggplot2") < "4.0.0") {
            dodge <- do.call(ggplot2::ggproto, list(NULL, dodge,
              setup_params = .fmt_point_jitterdodge_setup), quote = TRUE, envir = baseenv())
          }
        }
        plain <- if (isTRUE(jit$width == 0) && isTRUE(jit$height == 0))
          ggplot2::position_identity() else
          ggplot2::position_jitter(width = jit$width, height = jit$height, seed = 42)
        do.call(ggplot2::ggproto, list(NULL, ggplot2::Position,
          required_aes = c("x", "y"), dodge = dodge, plain = plain,
          explicit_group = !is.null(rlang::get_expr(layer_mapping[["group"]])),
          setup_params = .fmt_point_position_setup,
          compute_layer = .fmt_point_position_layer), quote = TRUE, envir = baseenv())
      }
      params[["position"]] <- position
    }

    if (!is.null(data)) params[["data"]] <- data

    # --- White border ---
    if (white_border) {
      border_mapping <- layer_mapping
      if (is.null(params[["shape"]]) && is.null(border_mapping[["shape"]])) params[["shape"]] <- 19
      if (!is.null(params[["shape"]])) params[["shape"]] <- .shape_convert(params[["shape"]])
      if (!is.null(border_mapping[["shape"]]) || length(params[["shape"]]) > 0L) {
        if (!is.null(params[["size"]])) params[["size"]] <- params[["size"]] * 1.5
        if (is.null(params[["mapping"]])) params[["mapping"]] <- ggplot2::aes()
        from_theme <- function(mapping) {
          expr <- rlang::get_expr(mapping)
          is.call(expr) && identical(rlang::call_name(expr), "from_theme") &&
            "from_theme" %in% getNamespaceExports("ggplot2")
        }
        if (from_theme(border_mapping[["colour"]]) && is.null(params[["colour"]])) {
          if (is.null(params[["fill"]]) && is.null(border_mapping[["fill"]]))
            params[["mapping"]]$fill <- border_mapping[["colour"]]
          params[["colour"]] <- "#FFFFFF"
        } else if (!is.null(border_mapping[["colour"]]) && is.null(params[["colour"]])) {
          colour_mapping <- border_mapping[["colour"]]
          args <- .fmt_point_stage_args(colour_mapping)
          if (is.null(params[["fill"]]) && is.null(border_mapping[["fill"]])) {
            fill_expr <- args$after_scale %||% quote(colour)
            params[["mapping"]]$fill <- rlang::new_quosure(
              rlang::call2("after_scale", fill_expr, .ns = "ggplot2"),
              rlang::get_env(colour_mapping, default = baseenv())
            )
          }
          args$after_scale <- "#FFFFFF"
          params[["mapping"]]$colour <- rlang::new_quosure(
            rlang::call2("stage", !!!args),
            rlang::env(rlang::get_env(colour_mapping, default = baseenv()),
                       stage = ggplot2::stage)
          )
        } else {
          if (is.null(params[["fill"]]) && is.null(border_mapping[["fill"]])) {
            params[["fill"]] <- params[["colour"]] %||% "black"
          }
          params[["colour"]] <- "#FFFFFF"
        }
        if (!is.null(border_mapping[["shape"]])) {
          shape_mapping <- border_mapping[["shape"]]
          shape_env <- rlang::env(rlang::get_env(shape_mapping, default = baseenv()),
                                  .fmt_point_shape = .shape_convert)
          if (from_theme(shape_mapping)) {
            shape_expr <- rlang::get_expr(shape_mapping)[[2L]]
            converted <- rlang::call2(".fmt_point_shape", shape_expr)
            params[["mapping"]]$shape <- rlang::new_quosure(
              rlang::call2("from_theme", converted, .ns = "ggplot2"), shape_env)
          } else {
            args <- .fmt_point_stage_args(shape_mapping)
            args$after_scale <- rlang::call2(
              ".fmt_point_shape", args$after_scale %||% quote(shape))
            shape_env$stage <- ggplot2::stage
            params[["mapping"]]$shape <- rlang::new_quosure(rlang::call2("stage", !!!args), shape_env)
          }
          params[["shape"]] <- NULL
        }
      }
    }

    # --- Create geom ---
    if (type == "beeswarm") {
      params[["dodge.width"]] <- dodge.width
      params[names(bee)] <- bee
    }

    # --- Add layer (with optional rasterization) ---
    if (rasterize && !requireNamespace("ggrastr", quietly = TRUE))
      cli::cli_abort("Package {.pkg ggrastr} is required for rasterize=TRUE.")
    p + .fmt_point_layer(params, type, white_border, rasterize, rasterize.dpi)
  }

  info <- .to_plot_list(plot, recurse = TRUE)
  info$plots <- lapply(info$plots, fmt_point_one)
  .from_plot_list(info$plots, info$is_patchwork, info$is_single,
                  pw_orig = info$pw_orig, recurse = TRUE)
}

# --- Internal helper ---

.fmt_point_layer <- function(params, type, white_border, rasterize, dpi) {
  force(params)
  force(type)
  force(white_border)
  force(rasterize)
  force(dpi)
  if (inherits(params[["position"]], "Position")) {
    params$position <- .clone_plot_position(params[["position"]])
  }
  args <- lapply(names(params), function(name) call("[[", quote(params), name))
  names(args) <- names(params)
  call <- if (type == "beeswarm")
    rlang::call2("geom_beeswarm", !!!args, .ns = "ggbeeswarm") else
    rlang::call2("geom_point", !!!args, .ns = "ggplot2")
  geom <- eval(call, list2env(list(params = params), parent = baseenv()))
  if (white_border) {
    geom$geom <- do.call(ggplot2::ggproto, list(NULL, ggplot2::GeomPoint,
      draw_panel = .fmt_point_draw_panel, draw_key = .fmt_point_draw_key),
      quote = TRUE, envir = baseenv())
  }
  if (rasterize) ggrastr::rasterise(geom, dpi = dpi, dev = "ragg") else geom
}

.fmt_point_sample <- function(data, mapping, sample_n, seed, fixed = list(), facets = list(),
                              facet_columns = NULL) {
  if (!is.data.frame(data)) {
    cli::cli_abort("Sampling requires {.arg data} to resolve to a data frame.")
  }
  if (nrow(data) <= sample_n) return(data)
  if (length(fixed) && any(lengths(fixed) > 1L)) {
    cli::cli_abort("Sampling requires scalar fixed aesthetics; put row vectors in {.arg data} and map its columns.")
  }
  had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
  old_seed <- get0(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
  on.exit({
    if (!had_seed) {
      if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) {
        rm(".Random.seed", envir = .GlobalEnv)
      }
    } else {
      assign(".Random.seed", old_seed, envir = .GlobalEnv)
    }
  }, add = TRUE)
  set.seed(seed)
  group_values <- NULL
  is_late <- function(expr) {
    if (rlang::is_missing(expr)) return(FALSE)
    if (is.symbol(expr)) return(grepl("^\\.\\..+\\.\\.$", as.character(expr)))
    if (!is.call(expr)) return(FALSE)
    if (isTRUE(rlang::call_name(expr) %in% c("after_stat", "stat", "after_scale", "stage", "from_theme")))
      return(TRUE)
    for (arg in as.list(expr)[-1L]) {
      if (is_late(arg)) return(TRUE)
    }
    FALSE
  }
  data_names <- names(data)
  local_column <- function(expr) {
    if (is.symbol(expr)) {
      name <- as.character(expr)
      if (name == ".data") return(data)
      if (name != ".env" && name %in% data_names) return(data[[name]])
      return(NULL)
    }
    if (!is.call(expr) || length(expr) != 3L) return(NULL)
    accessor <- rlang::call_name(expr)
    if (!isTRUE(accessor %in% c("$", "[["))) return(NULL)
    holder <- local_column(expr[[2L]])
    if (!is.data.frame(holder)) return(NULL)
    key <- expr[[3L]]
    if (identical(accessor, "$") && is.symbol(key)) key <- as.character(key)
    if (length(key) != 1L || !(is.character(key) || is.numeric(key)) || is.na(key)) return(NULL)
    if (is.numeric(key) && (!is.finite(key) || key < 1L || key > ncol(holder) || key != trunc(key)))
      return(NULL)
    holder[[key]]
  }
  external_vector <- function(expr, env) {
    if (rlang::is_missing(expr)) return(FALSE)
    value <- NULL
    if (is.symbol(expr)) {
      name <- as.character(expr)
      if (name %in% c(".data", ".env") || name %in% data_names) return(FALSE)
      value <- get0(name, envir = env, inherits = TRUE)
    } else if (is.call(expr)) {
      accessor <- rlang::call_name(expr)
      if (isTRUE(accessor %in% c("$", "[["))) {
        holder <- expr[[2L]]
        if (identical(holder, quote(.data)) || is.data.frame(local_column(holder))) return(FALSE)
        constructor <- if (is.call(holder)) rlang::call_name(holder)
        if (isTRUE(constructor %in% c("list", "data.frame"))) {
          lookup <- if (is.symbol(holder[[1L]])) {
            get0(constructor, envir = env, mode = "function", inherits = TRUE)
          } else if (identical(rlang::call_ns(holder), "base")) getExportedValue("base", constructor)
          if (identical(lookup, getExportedValue("base", constructor))) {
            components <- as.list(holder)[-1L]
            if (any(vapply(components, function(arg) !is.null(local_column(arg)), logical(1L)))) {
              if (identical(accessor, "[[")) components <- c(components, list(expr[[3L]]))
              return(any(vapply(components, external_vector, logical(1L), env = env)))
            }
          }
        }
        value <- rlang::eval_tidy(rlang::new_quosure(expr, env), data = data)
      }
      if (is.null(value)) {
        args <- as.list(expr)[-1L]
        if (isTRUE(rlang::call_name(expr) %in% c("factor", "ordered", "cut", "get", "get0"))) {
          head <- expr[[1L]]
          fun <- NULL
          if (is.symbol(head)) {
            name <- as.character(head)
            scope <- env
            while (!identical(scope, emptyenv())) {
              if (exists(name, envir = scope, inherits = FALSE)) {
                base_binding <- identical(scope, baseenv()) || identical(scope, asNamespace("base"))
                if (bindingIsActive(name, scope) ||
                    (!base_binding && rlang::env_binding_are_lazy(scope, name)[[1L]])) break
                candidate <- get(name, envir = scope, inherits = FALSE)
                if (is.function(candidate)) {
                  fun <- candidate
                  break
                }
              }
              scope <- parent.env(scope)
            }
          } else fun <- eval(head, env)
          if ((identical(fun, base::get) || identical(fun, base::get0)) && length(expr) == 2L &&
              rlang::is_string(expr[[2L]]) && nzchar(expr[[2L]]) &&
              (is.null(names(expr)) || names(expr)[2L] %in% c("", "x"))) {
            return(external_vector(as.name(expr[[2L]]), env))
          }
          if (identical(fun, base::factor) || identical(fun, base::ordered) ||
              identical(fun, base::cut))
            args <- as.list(match.call(fun, expr))["x"]
        }
        return(any(vapply(args, external_vector, logical(1), env = env)))
      }
    } else value <- expr
    is.atomic(value) && length(value) > 1L && length(value) == nrow(data)
  }
  for (aesthetic in mapping) {
    expr <- .fmt_point_stage_args(aesthetic)$start
    if (is.null(expr) || is_late(expr)) next
    if (external_vector(expr, rlang::get_env(aesthetic, default = baseenv())))
      cli::cli_abort("Sampling cannot align external row vectors; put them in {.arg data} and map its columns.")
  }
  previous_time <- previous_time_values <- NULL
  stratum_values <- function(values) {
    native_time <- length(values) >= 1024L &&
      (identical(class(values), "Date") || identical(class(values), c("POSIXct", "POSIXt")) ||
       identical(class(values), "difftime") || identical(class(values), c("hms", "difftime")))
    if (native_time && rlang::is_reference(values, previous_time)) return(previous_time_values)
    original <- if (native_time) values
    timespan <- inherits(values, c("Duration", "Period", "Interval"))
    if (timespan && !requireNamespace("lubridate", quietly = TRUE))
      cli::cli_abort("Interpreting time-span sampling strata requires package {.pkg lubridate}.")
    if (timespan || inherits(values, c("Date", "POSIXt", "difftime"))) {
      values <- .butterfly_category_labels(values)
      if (inherits(values, c("Duration", "Period", "Interval"))) values <- as.character(values)
    }
    recycle <- length(values) == 1L || !is.null(dim(values)) ||
      (is.object(values) && !identical(class(values), "factor") &&
         !identical(class(values), c("ordered", "factor")))
    if (recycle) values <- rep_len(values, nrow(data))
    if (native_time) {
      previous_time <<- original
      previous_time_values <<- values
    }
    values
  }
  # A fixed group represents one stratum, independent of mapped colour or fill.
  grouping <- if (is.null(fixed[["group"]])) c("group", "colour", "fill")
  for (aes_name in grouping) {
    aesthetic <- mapping[[aes_name]]
    if (is.null(aesthetic)) next
    expr <- rlang::get_expr(aesthetic)
    if (is.call(expr) && identical(rlang::call_name(expr), "stage")) {
      expr <- .fmt_point_stage_args(aesthetic)$start
      if (is.null(expr)) next
      aesthetic <- rlang::new_quosure(expr, rlang::get_env(aesthetic, default = baseenv()))
    }
    if (is_late(expr)) next
    column <- if (is.symbol(expr)) {
      as.character(expr)
    } else if (is.call(expr) && length(expr) == 3L && identical(expr[[2L]], quote(.data))) {
      if (identical(expr[[1L]], quote(`$`)) && is.symbol(expr[[3L]])) as.character(expr[[3L]]) else
        if (identical(expr[[1L]], quote(`[[`)) && rlang::is_string(expr[[3L]])) expr[[3L]]
    }
    plain_data <- identical(class(data), "data.frame") ||
      identical(class(data), c("tbl_df", "tbl", "data.frame"))
    values <- if (plain_data && length(column) &&
                  !column %in% c(".data", ".env") && column %in% data_names) {
      data[[column]]
    } else rlang::eval_tidy(aesthetic, data = data)
    if (inherits(values, "integer64") && !requireNamespace("bit64", quietly = TRUE))
      cli::cli_abort("Interpreting integer64 sampling strata requires package {.pkg bit64}.")
    if (!is.null(values) &&
        (aes_name == "group" || is.factor(values) ||
         is.character(values) || is.logical(values))) {
      if (!length(values) %in% c(1L, nrow(data))) {
        cli::cli_abort("Sampling {.arg {aes_name}} must have length 1 or nrow(data).")
      }
      group_values <- c(group_values, list(stratum_values(values)))
      if (aes_name == "group") break
    }
  }
  facet_mask <- NULL
  for (facet in facets) {
    # Like ggplot2, mask known columns that are absent from this layer.
    expr <- rlang::get_expr(facet)
    values <- if (is.symbol(expr)) {
      data[[as.character(expr)]]
    } else {
      if (is.null(facet_mask)) {
        facet_mask <- .facet_layer_mask(data, facet_columns)
      }
      tryCatch(rlang::eval_tidy(facet, data = facet_mask), error = function(e) NULL)
    }
    if (is.null(values)) next
    if (!is.symbol(expr) && !is_late(expr) &&
        external_vector(expr, rlang::get_env(facet, default = baseenv()))) {
      cli::cli_abort("Sampling cannot align external row vectors; put them in {.arg data} and map its columns.")
    }
    if (inherits(values, "integer64") && !requireNamespace("bit64", quietly = TRUE))
      cli::cli_abort("Interpreting integer64 sampling strata requires package {.pkg bit64}.")
    if (!length(values) %in% c(1L, nrow(data)))
      cli::cli_abort("Sampling facet values must have length 1 or nrow(data).")
    group_values <- c(group_values, list(stratum_values(values)))
  }
  if (sample_n == 0L) {
    data <- data[integer(), , drop = FALSE]
    rownames(data) <- NULL
    return(data)
  }
  if (!is.null(group_values)) {
    encode_stratum <- function(x) {
      if (inherits(x, "haven_labelled") && is.numeric(x)) {
        raw <- vctrs::vec_data(x)
        if (inherits(x, "haven_labelled_spss") || anyNA(raw)) raw[is.na(x)] <- NA
        x <- raw
      }
      if (length(group_values) > 1L &&
          (identical(class(x), "factor") || identical(class(x), c("ordered", "factor"))) &&
          nlevels(x) < .Machine$integer.max) {
        codes <- as.integer(x)
        if (anyNA(codes)) codes[is.na(codes)] <- nlevels(x) + 1L
        return(codes)
      }
      if (is.factor(x) && anyNA(levels(x))) {
        if (length(group_values) == 1L && nlevels(x) > nrow(data)) {
          tally <- .factor_tally(x)
          codes <- if (length(tally$codes) == 1L && tally$counts[[1L]] == length(x)) {
            rep.int(1L, length(x))
          } else match(tally$row_codes, tally$codes)
          x <- structure(codes, levels = as.character(tally$codes), class = "factor")
        } else {
          x <- structure(as.integer(x), levels = as.character(seq_along(levels(x))), class = "factor")
        }
      }
      if (is.logical(x) && !is.object(x) && is.null(dim(x)) && length(x) >= 1024L) {
        return(addNA(.as_factor(x), ifany = TRUE))
      }
      if (is.character(x) && !is.object(x) && length(x) >= 1024L) {
        first <- x[[1L]]
        if (!is.na(first) && identical(first, x[[length(x)]]) &&
            Encoding(first) != "bytes" && isTRUE(all(x == first))) {
          return(structure(rep.int(1L, length(x)), levels = first, class = "factor"))
        }
      }
      n <- length(x)
      calendar <- identical(class(x), "Date") || identical(class(x), c("POSIXct", "POSIXt"))
      if (calendar && n >= 1024L && "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
        raw <- unclass(x)
        if (isTRUE(raw[[1L]] == raw[[n]] && min(raw) == max(raw))) {
          return(structure(rep.int(1L, n), levels = as.character(x[1L]), class = "factor"))
        }
        at <- seq.int(1L, n - 1L, length.out = 32L)
        if (sum(raw[at] == raw[at + 1L], na.rm = TRUE) >= 24L) {
          sizes <- getExportedValue("vctrs", "vec_run_sizes")(raw)
          if (length(sizes) < n / 2L) {
            keys <- x[cumsum(sizes) - sizes + 1L]
            groups <- addNA(as.factor(keys), ifany = TRUE)
            return(structure(rep.int(as.integer(groups), sizes),
                             levels = levels(groups), class = class(groups)))
          }
        }
      }
      if (is.numeric(x)) {
        if (!is.object(x) && n >= 1024L &&
            isTRUE(x[[1L]] == x[[n]] && min(x) == max(x))) {
          return(structure(rep.int(1L, n), levels = "1", class = "factor"))
        }
        native <- !is.object(x)
        decreasing <- native && n >= 1024L && isTRUE(x[[1L]] > x[[n]]) &&
          isFALSE(is.unsorted(-x[seq.int(1L, n, length.out = 32L)]))
        ordered_values <- if (decreasing) -x else x
        if (native && isFALSE(is.unsorted(ordered_values, strictly = TRUE))) {
          codes <- if (decreasing) seq.int(n, 1L) else seq_along(x)
          return(structure(codes, levels = as.character(seq_len(n)), class = "factor"))
        } else if (native && n >= 1024L &&
                   "vec_identify_runs" %in% getNamespaceExports("vctrs") &&
                   isFALSE(is.unsorted(ordered_values))) {
          ids <- getExportedValue("vctrs", "vec_identify_runs")(x)
          groups <- attr(ids, "n")
          codes <- if (decreasing) groups + 1L - as.integer(ids) else as.integer(ids)
          return(structure(codes, levels = as.character(seq_len(groups)), class = "factor"))
        } else {
          # Keep exact values in legacy factor order, including NaN and NA.
          values <- sort(unique(x), na.last = TRUE)
          if (is.object(x) || anyNA(values)) values <- values[order(as.factor(values), na.last = TRUE)]
          x <- match(x, values)
        }
      }
      if ((identical(class(x), "factor") || identical(class(x), c("ordered", "factor"))) &&
          !anyNA(unclass(x))) return(x)
      addNA(as.factor(x), ifany = TRUE)
    }
    previous <- previous_codes <- NULL
    strata <- lapply(group_values, function(x) {
      native <- (!is.object(x) && is.atomic(x)) ||
        identical(class(x), "factor") || identical(class(x), c("ordered", "factor"))
      cacheable <- length(x) >= 1024L && native
      if (cacheable && rlang::is_reference(x, previous)) return(previous_codes)
      result <- encode_stratum(x)
      if (cacheable) {
        previous <<- x
        previous_codes <<- result
      }
      result
    })
    has_matrix <- any(vapply(data, is.matrix, logical(1)))
    sampled_runs <- FALSE
    if (length(strata) == 1L) {
      groups <- strata[[1L]]
      ordinary <- identical(class(groups), "factor") ||
        identical(class(groups), c("ordered", "factor"))
      if (ordinary && nlevels(groups) >= nrow(data) &&
          !has_matrix) {
        codes <- unclass(groups)
        ordered <- isFALSE(is.unsorted(codes, strictly = TRUE))
        if (ordered || (!anyNA(codes) && anyDuplicated(codes) == 0L)) {
          # Singleton strata need no split lists. Retain the split order even
          # when rows are supplied out of order.
          plain_column <- function(x) {
            fields <- names(attributes(x))
            if (!is.object(x)) return(all(fields %in% "names"))
            ordinary_factor <- identical(class(x), "factor") ||
              identical(class(x), c("ordered", "factor"))
            ordinary_factor && all(fields %in% c("names", "levels", "class"))
          }
          plain_frame <- ordered && identical(class(data), "data.frame") &&
            all(names(attributes(data)) %in% c("names", "row.names", "class")) &&
            !anyDuplicated(names(data)) && all(vapply(data, plain_column, logical(1)))
          if (!plain_frame) {
            indices <- if (ordered) seq_len(nrow(data)) else order(codes, method = "radix")
            data <- data[indices, , drop = FALSE]
          }
          rownames(data) <- NULL
          return(data)
        }
      }
      codes <- if (ordinary) unclass(groups)
      one_group <- ordinary &&
        ((nlevels(groups) == 1L && !anyNA(codes)) ||
         (length(codes) >= 1024L &&
          isTRUE(codes[[1L]] == codes[[length(codes)]] && min(codes) == max(codes))))
      if (!one_group && nlevels(groups) > nrow(data)) {
        groups <- if (ordinary) as.integer(groups) else droplevels(groups, exclude = NULL)
      }
      if (one_group && !has_matrix) {
        data <- data[sample.int(nrow(data), sample_n), , drop = FALSE]
        rownames(data) <- NULL
        return(data)
      }
      decreasing <- ordinary && length(codes) >= 1024L &&
        isTRUE(codes[[1L]] > codes[[length(codes)]]) &&
        isFALSE(is.unsorted(-codes[seq.int(1L, length(codes), length.out = 32L)]))
      ordered <- if (decreasing) -codes else codes
      if (one_group) {
        rows <- list(seq_len(nrow(data)))
      } else if (ordinary && length(codes) >= 1024L && isFALSE(is.unsorted(ordered)) &&
                 "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
        sizes <- getExportedValue("vctrs", "vec_run_sizes")(codes)
        end <- cumsum(sizes)
        start <- end - sizes
        write_order <- if (decreasing) rev(seq_along(sizes)) else seq_along(sizes)
        rows <- lapply(write_order, function(i) {
          size <- sizes[[i]]
          if (size > sample_n) start[[i]] + sample.int(size, sample_n) else
            seq.int(start[[i]] + 1L, end[[i]])
        })
        sampled_runs <- TRUE
      } else {
        rows <- split(seq_len(nrow(data)), groups)
        observed <- lengths(rows) > 0L
        if (!all(observed)) rows <- rows[observed]
      }
    } else {
      codes <- lapply(strata, as.integer)
      constant <- if (nrow(data) >= 1024L) vapply(codes, function(x) {
        isTRUE(x[[1L]] == x[[length(x)]] && min(x) == max(x))
      }, logical(1))
      if (!has_matrix && length(constant) && all(constant)) {
        data <- data[sample.int(nrow(data), sample_n), , drop = FALSE]
        rownames(data) <- NULL
        return(data)
      }
      names(codes) <- paste0("s", seq_along(codes))
      reduce <- any(constant) && !all(constant)
      varying <- if (reduce) codes[!constant] else codes
      one_key <- length(varying) == 1L
      packed <- if (!one_key && nrow(data) >= 1024L && length(varying) <= 4L) {
        sizes <- vapply(varying, function(x) max(x), integer(1L))
        if (!anyNA(sizes) && prod(as.double(sizes)) <= 4096L) {
          key <- varying[[1L]]
          for (j in seq_along(varying)[-1L]) key <- (key - 1L) * sizes[[j]] + varying[[j]]
          key
        }
      }
      groups <- vctrs::vec_group_loc(if (one_key) varying[[1L]] else packed %||% vctrs::new_data_frame(varying))
      rows <- groups$loc
      group_keys <- if (is.null(packed)) groups$key else {
        first <- vapply(rows, function(index) index[[1L]], integer(1L))
        lapply(varying, `[`, first)
      }
      if (length(rows) > 1L) {
        # Format only distinct keys, retaining legacy lexical group order.
        columns <- if (reduce) {
          out <- lapply(codes, function(x) x[[1L]])
          out[!constant] <- if (one_key) list(group_keys) else unname(as.list(group_keys))
          out
        } else group_keys
        compact <- all(vapply(columns, function(values) {
          isTRUE(min(values) >= 1L && max(values) <= 9L)
        }, logical(1L)))
        if (compact) {
          if (reduce) columns <- columns[!constant]
          ordering <- do.call(order, unname(as.list(columns)))
          if (is.unsorted(ordering)) rows <- rows[ordering]
        } else {
          keys <- do.call(paste, c(unname(columns), sep = ":"))
          if (is.unsorted(keys)) rows <- rows[order(keys)]
        }
      }
    }
    large <- if (!sampled_runs) which(lengths(rows) > sample_n)
    if (length(large)) {
      rows[large] <- lapply(rows[large], function(indices) {
        indices[sample.int(length(indices), sample_n)]
      })
    }
    if (has_matrix) {
      # Bind only sampled rows, retaining native matrix class/dimname semantics.
      data <- do.call(rbind, lapply(rows, function(indices) data[indices, , drop = FALSE]))
    } else {
      selected <- if (length(rows) == 1L) rows[[1L]] else unlist(rows, use.names = FALSE)
      data <- data[selected, , drop = FALSE]
    }
    rownames(data) <- NULL
    data
  } else {
    data <- data[sample.int(nrow(data), min(sample_n, nrow(data))), , drop = FALSE]
    rownames(data) <- NULL
    data
  }
}

#' @noRd
.shape_convert <- function(x) {
  if (is.character(x) && length(x)) {
    shape_names <- c("square open" = 0, "circle open" = 1, "triangle open" = 2,
      "plus" = 3, "cross" = 4, "diamond open" = 5, "triangle down open" = 6,
      "square cross" = 7, "asterisk" = 8, "diamond plus" = 9, "circle plus" = 10,
      "star" = 11, "square plus" = 12, "circle cross" = 13, "square triangle" = 14,
      "triangle square" = 14, "square" = 15, "circle small" = 16, "triangle" = 17,
      "diamond" = 18, "circle" = 19, "bullet" = 20, "circle filled" = 21,
      "square filled" = 22, "diamond filled" = 23, "triangle filled" = 24,
      "triangle down filled" = 25)
    n <- length(x)
    if (n >= 1024L && !is.object(x) && is.null(dim(x))) {
      first_shape <- x[[1L]]
      if (!is.na(first_shape) && Encoding(first_shape) != "bytes" &&
          identical(first_shape, x[[n]]) &&
          isTRUE(all(x == first_shape))) {
        one <- .shape_convert(first_shape)
        return(if (identical(one, first_shape)) x else rep.int(one, n))
      }
    }
    complete <- !is.object(x) && !anyNA(x)
    missing <- if (complete) FALSE else is.na(x)
    first <- if (complete) 1L else match(FALSE, missing, nomatch = 0L)
    if (first && nchar(x[[first]]) > 1L) {
      sizes <- NULL
      keys <- if (n >= 1024L && !is.object(x) && is.null(dim(x)) &&
                  length(unique(x[seq.int(1L, n, length.out = 64L)])) < 32L) {
        adjacent <- seq.int(1L, n - 1L, length.out = 32L)
        if (sum(x[adjacent] == x[adjacent + 1L], na.rm = TRUE) >= 24L &&
            "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
          runs <- getExportedValue("vctrs", "vec_run_sizes")(x)
          if (length(runs) <= 64L) sizes <- runs
        }
        distinct <- if (is.null(sizes)) unique(x) else x[cumsum(sizes) - sizes + 1L]
        if (length(distinct) < n / 2L && !any(Encoding(distinct) == "bytes")) distinct
      }
      if (is.null(keys)) {
        matched <- charmatch(x, names(shape_names))
        if (all(missing | (!is.na(matched) & matched > 0L))) x <- unname(shape_names[matched])
      } else {
        matched <- charmatch(keys, names(shape_names))
        if (all(is.na(keys) | (!is.na(matched) & matched > 0L))) {
          map <- unname(shape_names[matched])
          x <- if (is.null(sizes)) map[match(x, keys)] else rep.int(map, sizes)
        }
      }
    }
  }
  numeric_shape <- !is.object(x) && (is.integer(x) || is.double(x))
  constant <- FALSE
  largest <- NULL
  if (numeric_shape && length(x)) {
    smallest <- min(Inf, x, na.rm = TRUE)
    if (smallest > 20L) return(x)
    if (length(x) > 32L) {
      largest <- max(x, na.rm = TRUE)
      if (largest < 0) return(x)
      unchanged_interval <- (smallest >= 3 && smallest < 5) || (smallest >= 7 && smallest < 15)
      # These intervals contain no fillable conversions (including when
      # mixed open symbols or missing shapes make the values non-uniform).
      if (unchanged_interval && ((smallest < 5 && largest < 5) ||
                                 (smallest >= 7 && largest < 15))) return(x)
      constant <- largest == smallest && !anyNA(x)
    }
  }
  dict <- c("0" = 22, "15" = 22,
            "1" = 21, "16" = 21, "19" = 21, "20" = 21,
            "2" = 24, "17" = 24,
            "5" = 23, "18" = 23, "6" = 25)
  if (constant) {
    mapped <- unname(dict[as.character(smallest)])
    return(if (is.na(mapped)) x else rep.int(mapped, length(x)))
  }
  if (numeric_shape && length(x) >= 1024L &&
      isTRUE(smallest >= 0L && largest <= 25L) &&
      (is.integer(x) || all(x == trunc(x), na.rm = TRUE))) {
    codes <- rep.int(NA_real_, 26L)
    codes[as.integer(names(dict)) + 1L] <- unname(dict)
    converted <- unname(codes[x + 1L])
    if (smallest >= 15L && largest <= 20L && is.null(names(x)) &&
        (is.integer(x) || !anyNA(x))) return(converted)
  } else {
    index <- if (numeric_shape) match(x, as.integer(names(dict))) else as.character(x)
    converted <- unname(dict[index])
  }
  mapped <- !is.na(converted)
  if (all(mapped)) return(converted)
  if (any(mapped)) x[mapped] <- converted[mapped]
  x
}

.fmt_point_draw_panel <- function(data, panel_params, coord, na.rm = FALSE) {
  base <- ggplot2::GeomPoint$draw_panel(data, panel_params, coord, na.rm = na.rm)
  shapes <- data$shape
  if (is.integer(shapes) && !is.object(shapes) && length(shapes) &&
      isTRUE(min(shapes) >= 21L && max(shapes) <= 25L)) return(base)
  if (is.double(shapes) && !is.object(shapes) && length(shapes) >= 1024L &&
      shapes[[1L]] %in% 21:25 && isTRUE(shapes[[1L]] == shapes[[length(shapes)]] &&
        min(shapes) == max(shapes))) return(base)
  draw_foreground <- !shapes %in% 21:25
  if (!any(draw_foreground)) return(base)
  foreground <- if (all(draw_foreground)) data else data[draw_foreground, , drop = FALSE]
  foreground$colour <- foreground$fill
  foreground$size <- foreground$size / 1.5
  grid::grobTree(base, ggplot2::GeomPoint$draw_panel(
    foreground, panel_params, coord, na.rm = na.rm))
}

.fmt_point_draw_key <- function(data, params, size) {
  base <- ggplot2::draw_key_point(data, params, size)
  if (data$shape %in% 21:25) return(base)
  data$colour <- data$fill
  data$size <- data$size / 1.5
  grid::grobTree(base, ggplot2::draw_key_point(data, params, size))
}

.fmt_point_jitterdodge_setup <- function(self, data) {
  if (!any(c("fill", "colour", "linetype", "shape", "size", "alpha") %in% names(data))) {
    group <- data$group
    data$fill <- if (is.integer(group) && !is.object(group) && length(group) >= 1024L) {
      .as_factor(group)
    } else factor(group)
  }
  ggplot2::ggproto_parent(ggplot2::PositionJitterdodge, self)$setup_params(data)
}

.fmt_point_position_setup <- function(self, data) {
  use_dodge <- self$explicit_group
  if (!use_dodge) {
    candidates <- intersect(c("fill", "colour", "linetype", "shape", "size", "alpha"), names(data))
    for (name in candidates) {
      value <- data[[name]]
      if (is.factor(value) || is.character(value) || is.logical(value)) {
        use_dodge <- TRUE
        break
      }
    }
  }
  position <- if (use_dodge) self$dodge else self$plain
  list(position = position, args = position$setup_params(data))
}

.fmt_point_position_layer <- function(data, params, layout) {
  params[["position"]]$compute_layer(data, params[["args"]], layout)
}

.fmt_point_stage_args <- function(mapping) {
  expr <- rlang::get_expr(mapping)
  name <- if (is.call(expr)) rlang::call_name(expr) else NULL
  if (identical(name, "stage")) {
    return(as.list(match.call(ggplot2::stage, expr))[-1L])
  }
  if (identical(name, "after_stat")) return(list(after_stat = expr[[2L]]))
  if (identical(name, "after_scale")) return(list(after_scale = expr[[2L]]))
  list(start = expr)
}
