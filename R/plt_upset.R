# =============================================================================
# plt_upset.R -- UpSet and Venn diagrams for set intersections
# =============================================================================

#' UpSet and Venn Diagram for Set Intersections
#'
#' Visualise intersections using Venn diagrams and UpSet plots.
#' Accepts either a \strong{named list} of element vectors (e.g. gene names)
#' or a \strong{data.frame} with binary indicator columns.
#' For data frames, set \code{levels = NA} to visualise missing-value patterns
#' without modifying the input data.
#'
#' @param data Input data in one of two formats:
#'   \describe{
#'     \item{\strong{Named list}}{Each element is a character/numeric vector
#'       of set members (e.g. gene names). Names become set labels.
#'       Example: \code{list(TraceGene = c("A","B"), DE = c("B","C"))}.
#'       When a list is provided, \code{vars} and \code{levels} are ignored.}
#'     \item{\strong{Data frame}}{A data.frame with binary indicator columns
#'       specified by \code{vars}. Membership is determined by \code{levels}.}
#'   }
#'   Select 2 to 16 sets, with unique, non-missing, non-blank names.
#'   The 16-set limit bounds enumeration of all possible intersections;
#'   Venn-only output supports at most 7 sets.
#'   List members must be one-dimensional atomic vectors; factors are accepted,
#'   while other classed member IDs must first be converted to stable identifiers.
#'   In mixed factor/non-factor lists, factor labels are used as member IDs.
#'   Selected data-frame columns cannot be matrix or list columns.
#' @param vars Character vector of column names to intersect.
#'   Required when \code{data} is a data.frame; ignored when \code{data}
#'   is a list.
#' @param levels Vector of values indicating membership
#'   (e.g. \code{c("Yes", "yes", "1")}). Use \code{NA} to treat missing
#'   values as set members. Default \code{c("Yes", "yes")}.
#'   Missingness follows \code{is.na()} on the original columns, including
#'   SPSS user-missing values; methods for serialized classed columns are loaded.
#'   For exact time membership, supply \code{levels} of the same time class as
#'   the column. Date and time values retain fractional precision;
#'   \code{POSIXct} and \code{POSIXlt} can be mixed across time zones, and
#'   \code{difftime} units are normalized to seconds. Lubridate periods use
#'   calendar components, and intervals use their start and length.
#'   Character \code{levels} retain their usual matching behavior.
#'   Ignored when \code{data} is a list.
#' @param colors Character vector. For UpSet: 3 colours for
#'   \code{c(sets_bar, top_bar, matrix_dots)}.
#'   For Venn: colour(s) used in the fill gradient or as category colours
#'   (see \code{venn.fill}). Default uses \code{pal_lancet}.
#' @param output What to return:
#'   \describe{
#'     \item{\code{"venn"}}{Venn diagram only (ggplot).}
#'     \item{\code{"upset"}}{UpSet plot only (non-zero intersections).}
#'     \item{\code{"both"}}{(default) Combined Venn + UpSet side by side;
#'       returns only UpSet above seven sets.}
#'     \item{\code{"data"}}{Data frame with \code{intersect_group} column.}
#'     \item{\code{"all"}}{Named list with all plots and data;
#'       \code{venn} is \code{NULL} above seven sets.}
#'   }
#'   Plot outputs require at least one selected member. Empty selections
#'   remain valid for \code{"data"}, including zero-row inputs.
#' @param label What to show inside each region of the Venn diagram:
#'   \code{"both"} (count + percent, default), \code{"count"},
#'   \code{"percent"}, or \code{"none"}.
#' @param label_geom Geom for labels: \code{"label"} (with background box,
#'   default) or \code{"text"} (plain text).
#' @param label_color Color of the label text. Default \code{"black"}.
#' @param label_size Font size of the labels. Default \code{3.5}.
#' @param label_alpha Alpha of the label background (only for
#'   \code{label_geom = "label"}). Default \code{0.6}.
#' @param venn.fill How to fill the Venn regions. One of:
#'   \describe{
#'     \item{\code{"gradient"}}{(default) Continuous fill by count,
#'       gradient from grey90 to \code{colors[1]}.}
#'     \item{\code{"gradient_rev"}}{Reversed continuous fill by count,
#'       gradient from \code{colors[1]} to grey90 (large overlaps appear lighter).}
#'     \item{\code{"category"}}{Each set gets a distinct fill colour from
#'       \code{colors}; region alpha encodes overlap.}
#'     \item{\code{"none"}}{No fill (transparent).}
#'   }
#' @param venn.alpha Alpha for the set regions when
#'   \code{venn.fill = "category"}, between 0 and 1. Default \code{0.5}.
#' @param edge.color Color of the set boundary lines. Default \code{"grey30"}.
#' @param edge.size Line width of the set boundaries. Default \code{1}.
#' @param set.name.size Font size for set names around the Venn.
#'   Default \code{4}.
#' @param set.labels Named character vector to rename sets in the plot.
#'   Names = original set names, values = display labels.
#'   e.g. \code{c(TraceGene = "Trajectory", PropCor = "Proportion Cor")}.
#'   Unmatched names keep the original. Default \code{NULL} (no renaming).
#'   These labels also name returned intersection groups. Colliding group
#'   names receive numeric suffixes; repeated plot labels remain unchanged.
#'
#' @param save \code{NULL}, an empty list (default), or a named list forwarded
#'   to \code{RegR::save_plt()} for PDF output: \code{filename} and optionally
#'   \code{width} and \code{height}. A \code{width} or \code{height} left out
#'   defaults to the page the plot is laid out for -- 5 x 5 in for the Venn
#'   diagram, a 6 x 4.5 in panel for the UpSet plot, and 5 x 4.5 in per unit of
#'   their 0.4 : 1 widths side by side, beside the measured axis text -- which
#'   every call prints with the matching \code{save} line; \code{"all"} saves
#'   the combined plot and \code{"data"} draws none to save. Saving, and the
#'   size note, need the \pkg{RegR} package.
#'
#' @return Depends on \code{output}: a ggplot, a combined plot, a data frame,
#'   or a named list. List-input data retain member IDs in \code{.element},
#'   with a numeric suffix if that column name is already a set name.
#'   Existing input columns, including \code{.row_id}, are preserved.
#'   For \code{"data"} and \code{"all"}, an existing \code{intersect_group}
#'   column must be renamed first to avoid overwriting it.
#'   Intersection factors retain every possible combination level, including
#'   unobserved combinations and the \code{None} level.
#'   Plots carry their page size as
#'   \code{attr(p, "plot_size")}, the list of \code{"all"} on its
#'   \code{combined} element.
#'
#' @note Plot outputs require \pkg{ggVennDiagram}; UpSet and combined layouts use
#'   \pkg{aplot}. Install with \code{pak::pak(c("ggVennDiagram", "aplot"))}.
#'
#' @examples
#' # ---- List input (most convenient) ----
#' gene_sets <- list(
#'   TraceGene = c("TP53","MDM2","EGFR","BRCA1","MYC"),
#'   DE        = c("EGFR","BRCA1","KRAS","PIK3CA"),
#'   PropCor   = c("BRCA1","MYC","APC","PTEN")
#' )
#' plt_upset(gene_sets, output = "venn")
#' plt_upset(gene_sets, output = "venn",
#'           set.labels = c(TraceGene = "Trajectory", PropCor = "Prop. Cor"),
#'           label = "count", colors = "#E64B35")
#'
#' # ---- Data frame input ----
#' df <- data.frame(
#'   A = sample(c("Yes","No"), 100, TRUE, c(0.3, 0.7)),
#'   B = sample(c("Yes","No"), 100, TRUE, c(0.4, 0.6)),
#'   C = sample(c("Yes","No"), 100, TRUE, c(0.5, 0.5))
#' )
#' plt_upset(df, vars = c("A","B","C"), output = "venn",
#'           label = "count", label_geom = "text")
#'
#' # ---- Missing-value UpSet plot ----
#' bmi <- data.frame(
#'   BMI_1 = c(22.1, NA, 24.3, 25.4, NA, 27.6),
#'   BMI_2 = c(NA, 23.2, NA, 25.4, NA, 27.6),
#'   BMI_3 = c(22.1, 23.2, NA, NA, NA, 27.6)
#' )
#' p_missing <- plt_upset(
#'   bmi,
#'   vars = c("BMI_1", "BMI_2", "BMI_3"),
#'   levels = NA,
#'   output = "upset"
#' )
#' p_missing
#'
#' # ---- ToyData clinical cohort ----
#' if (requireNamespace("ToyData", quietly = TRUE) &&
#'     requireNamespace("ggVennDiagram", quietly = TRUE)) {
#'   oc0 <- ToyData::oc0
#'   plt_upset(
#'     oc0,
#'     vars = c("BMI_1", "BMI_2", "BMI_3"),
#'     levels = NA,
#'     output = "upset"
#'   )
#' }
#'
#' \dontrun{
#' ggplot2::ggsave("bmi-missing-upset.pdf", p_missing,
#'                 width = 6.5, height = 4.5)
#' }
#'
#' @export
#' @family plot
plt_upset <- function(data,
                      vars          = NULL,
                      levels        = c("Yes", "yes"),
                      colors        = NULL,
                      output        = c("both", "venn", "upset", "data", "all"),
                      label         = c("both", "count", "percent", "none"),
                      label_geom    = c("label", "text"),
                      label_color   = "black",
                      label_size    = 3.5,
                      label_alpha   = 0.6,
                      venn.fill     = c("gradient", "gradient_rev", "category", "none"),
                      venn.alpha    = 0.5,
                      edge.color    = "grey30",
                      edge.size     = 1,
                      set.name.size = 4,
                      set.labels    = NULL,
                      save          = list()) {

  output <- match.arg(output)
  if (output != "data" && !requireNamespace("ggVennDiagram", quietly = TRUE)) {
    cli::cli_abort("Package {.pkg ggVennDiagram} is required. Install with: {.code pak::pak('ggVennDiagram')}")
  }

  label      <- match.arg(label)
  label_geom <- match.arg(label_geom)
  venn.fill  <- match.arg(venn.fill)

  valid_names <- function(x) {
    !is.null(x) && !anyNA(x) && !anyDuplicated(x) &&
      all(grepl("[^\\s\\p{Z}]", x, perl = TRUE))
  }
  if (!is.null(set.labels) &&
      (!is.character(set.labels) || !is.null(dim(set.labels)) ||
       (length(set.labels) && (!valid_names(names(set.labels)) ||
        anyNA(set.labels) || any(!grepl("[^\\s\\p{Z}]", set.labels, perl = TRUE)))))) {
    cli::cli_abort("{.arg set.labels} must be a named character vector with unique, non-missing, non-empty keys and non-empty display labels.")
  }
  if (!is.numeric(venn.alpha) || is.object(venn.alpha) || !is.null(dim(venn.alpha)) || length(venn.alpha) != 1L ||
      !is.finite(venn.alpha) || venn.alpha < 0 || venn.alpha > 1) {
    cli::cli_abort("{.arg venn.alpha} must be one finite number between 0 and 1.")
  }

  check_set_count <- function(n) {
    if (n < 2L) cli::cli_abort("Select at least two sets.")
    if (n > 7L && output == "venn") {
      cli::cli_abort("Venn diagrams support 2 to 7 sets; use {.code output = 'upset'} for more sets.")
    }
    if (n > 16L) {
      cli::cli_abort("UpSet and intersection data support at most 16 sets to bound enumeration of all combinations.")
    }
  }

  # ── Dispatch: list vs data.frame ─────────────────────────────────────────
  is_list_input <- is.list(data) && !is.data.frame(data)
  plain_numeric <- function(x) is.numeric(x) && !is.object(x) && !is.complex(x)
  member_in <- function(values, query) {
    if (inherits(values, "haven_labelled")) values <- vctrs::vec_data(values)
    if (inherits(query, "haven_labelled")) query <- vctrs::vec_data(query)
    representable <- function(x) is.finite(x) & x == trunc(x) & x > -2^63 & x < 2^63
    if (inherits(values, "integer64") && plain_numeric(query)) {
      if (is.integer(query)) {
        if (anyNA(query)) query <- query[!is.na(query)]
      } else query <- query[representable(query)]
      query <- bit64::as.integer64(query)
    } else if (inherits(query, "integer64") && plain_numeric(values)) {
      if (is.integer(values) && !anyNA(values)) return(bit64::as.integer64(values) %in% query)
      usable <- if (is.integer(values)) !is.na(values) else representable(values)
      selected <- rep(FALSE, length(values))
      selected[usable] <- bit64::as.integer64(values[usable]) %in% query
      return(selected)
    }
    if (is.logical(values) && !is.object(values) && is.character(query) && !is.object(query)) {
      include <- c("FALSE", "TRUE", NA_character_) %in% query
      if (include[1L] == include[2L]) {
        if (include[1L]) return(if (include[3L]) rep(TRUE, length(values)) else !is.na(values))
        return(if (include[3L]) is.na(values) else rep(FALSE, length(values)))
      }
      selected <- if (include[2L]) unname(values) else !unname(values)
      if (anyNA(selected)) selected[is.na(selected)] <- include[3L]
      return(selected)
    }
    if (is.character(query) && !is.object(query) &&
        (identical(class(values), "factor") || identical(class(values), c("ordered", "factor")))) {
      codes <- as.integer(values)
      selected <- if (nlevels(values) > length(values)) {
        n <- length(codes)
        probe <- n >= 1024L
        ordered_codes <- if (probe && isTRUE(codes[[1L]] > codes[[n]])) -codes else codes
        ordered <- probe && isFALSE(is.unsorted(ordered_codes, strictly = TRUE))
        runs <- if (!ordered && probe && isFALSE(is.unsorted(ordered_codes)) &&
                    "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
          getExportedValue("vctrs", "vec_run_sizes")(codes)
        }
        observed <- if (ordered) codes else if (length(runs)) codes[cumsum(runs)] else unique(codes)
        members <- base::levels(values)[observed] %in% query
        return(if (ordered) members else if (length(runs)) rep.int(members, runs) else
          if (length(observed) == 1L) rep.int(members, length(codes)) else members[match(codes, observed)])
      } else {
        selected_levels <- base::levels(values) %in% query
        if (all(selected_levels)) {
          return(if (NA_character_ %in% query) rep.int(TRUE, length(codes)) else !is.na(codes))
        } else if (!any(selected_levels) && !(NA_character_ %in% query)) {
          return(logical(length(codes)))
        } else selected_levels[codes]
      }
      if (anyNA(selected)) selected[is.na(selected)] <- NA_character_ %in% query
      return(selected)
    }
    if (is.factor(values) && is.factor(query)) {
      if (identical(base::levels(values), base::levels(query))) {
        codes <- as.integer(values)
        wanted <- as.integer(query)
        n_levels <- nlevels(values)
        if (length(codes) >= 1024L && n_levels <= 4096L) {
          selected <- (tabulate(wanted, nbins = n_levels) > 0L)[codes]
          if (anyNA(selected)) selected[is.na(selected)] <- anyNA(wanted)
          return(selected)
        }
        return(codes %in% wanted)
      }
      query_codes <- match(base::levels(query), base::levels(values), nomatch = 0L)
      return(as.integer(values) %in% query_codes[as.integer(query)])
    }
    if (length(query) == 1L && plain_numeric(query) && !is.na(query) && plain_numeric(values)) {
      selected <- unname(values == query)
      if (anyNA(selected)) selected[is.na(selected)] <- FALSE
      return(selected)
    }
    values %in% query
  }

  if (is_list_input) {
    # --- List of element vectors (gene names, etc.) ---
    if (!valid_names(names(data))) {
      cli::cli_abort("When {.arg data} is a list, set names must be unique, non-missing and non-empty.")
    }
    check_set_count(length(data))
    supported <- vapply(data, function(x) {
      is.null(x) || (is.atomic(x) && is.null(dim(x)) && (!is.object(x) || is.factor(x)))
    }, logical(1))
    if (!all(supported)) {
      cli::cli_abort("List inputs require one-dimensional atomic member vectors; convert unsupported classed members to stable identifiers.")
    }
    if (output %in% c("data", "all") && "intersect_group" %in% names(data)) {
      cli::cli_abort("{.arg data} already contains {.field intersect_group}; rename it before requesting grouped data.")
    }
    factor_members <- vapply(data, is.factor, logical(1))
    if (any(factor_members) && !all(factor_members)) {
      if (all(factor_members | lengths(data) == 0L) &&
          any(vapply(data[factor_members], function(x) anyNA(base::levels(x)), logical(1)))) {
        empty_factor <- data[[which(factor_members)[1L]]][FALSE]
        data[!factor_members] <- rep(list(empty_factor), sum(!factor_members))
        factor_members[] <- TRUE
      } else {
        data[factor_members] <- lapply(data[factor_members], as.character)
      }
    }
    # Use row indices as shared member identities for both input formats.
    first_set <- data[[1L]]
    native_factor <- (identical(class(first_set), "factor") ||
      identical(class(first_set), c("ordered", "factor"))) &&
      all(names(attributes(first_set)) %in% c("names", "levels", "class"))
    native_members <- all(names(attributes(first_set)) %in% "names") || native_factor
    same_set <- length(first_set) >= 1024L && native_members &&
      all(vapply(data[-1L], rlang::is_reference, logical(1L), y = first_set))
    prototype <- if (same_set) unname(first_set) else unlist(data, use.names = FALSE)
    flattened_codes <- NULL
    if (same_set && native_factor) {
      all_elements <- structure(unique(as.integer(first_set)),
                                levels = base::levels(first_set), class = "factor")
    } else if (all(factor_members) && any(vapply(data, function(x) anyNA(base::levels(x)), logical(1)))) {
      prototype_levels <- base::levels(prototype)
      codes <- lapply(data, function(x) {
        current <- base::levels(x)
        rows <- as.integer(x)
        if (identical(current, prototype_levels)) rows else match(current, prototype_levels)[rows]
      })
      flattened_codes <- unlist(codes, use.names = FALSE)
      all_elements <- structure(unique(flattened_codes), levels = base::levels(prototype),
                                class = class(prototype))
    } else if (!is.null(prototype) && !is.object(prototype) &&
        ((is.numeric(prototype) && !is.complex(prototype) &&
          isFALSE(is.unsorted(prototype, strictly = TRUE))) || !anyDuplicated(prototype))) {
      all_elements <- unname(prototype)
    } else all_elements <- unique(prototype %||% character())
    real_members <- is.integer(prototype) || is.double(prototype)
    homogeneous <- !any(factor_members) && all(vapply(data, function(x) {
      !length(x) || identical(typeof(x), typeof(prototype)) ||
        (real_members && (is.integer(x) || is.double(x)))
    }, logical(1)))
    ordinary_factors <- all(factor_members) && all(vapply(data, function(x) {
      identical(class(x), "factor") || identical(class(x), c("ordered", "factor"))
    }, logical(1)))
    if (same_set) {
      set_list <- stats::setNames(rep(list(seq_along(all_elements)), length(data)), names(data))
    } else if (homogeneous || ordinary_factors) {
      indices <- if (length(all_elements) != length(prototype)) {
        if (ordinary_factors) {
          match(flattened_codes %||% as.integer(prototype), as.integer(all_elements))
        } else match(prototype, all_elements)
      }
      end <- cumsum(lengths(data))
      start <- c(0L, end[-length(end)])
      set_list <- Map(function(start, end) {
        if (start == end) return(integer())
        rows <- seq.int(start + 1, end)
        if (is.null(indices)) return(rows)
        rows <- indices[rows]
        if (is.unsorted(rows, strictly = TRUE)) sort(unique(rows)) else rows
      }, start, end)
      names(set_list) <- names(data)
    } else set_list <- lapply(data, function(x) which(member_in(all_elements, x)))
    if (output %in% c("data", "all")) {
      df_bin <- data.frame(.element = all_elements, stringsAsFactors = FALSE)
      names(df_bin) <- tail(make.unique(c(names(data), ".element")), 1L)
      n <- length(all_elements)
      sizes <- lengths(set_list)
      full_membership <- if (n && any(sizes == n)) rep.int("Yes", n)
      empty_membership <- if (n && any(sizes == 0L)) rep.int("No", n)
      for (nm in names(data)) {
        rows <- set_list[[nm]]
        if (!n) {
          membership <- logical()
        } else if (length(rows) == n) {
          membership <- full_membership
        } else if (!length(rows)) {
          membership <- empty_membership
        } else {
          membership <- rep.int("No", n)
          membership[rows] <- "Yes"
        }
        df_bin[[nm]] <- membership
      }
      data <- df_bin
    }

  } else if (is.data.frame(data)) {
    # --- Data frame with binary columns ---
    if ((!is.atomic(levels) && !inherits(levels, "POSIXlt")) || !is.null(dim(levels))) {
      cli::cli_abort("{.arg levels} must be a one-dimensional atomic or POSIXlt vector.")
    }
    if (is.null(vars)) {
      cli::cli_abort("{.arg vars} is required when {.arg data} is a data.frame.")
    }
    if (!valid_names(names(data))) {
      cli::cli_abort("{.arg data} must have unique, non-missing, non-empty column names.")
    }
    if (!is.character(vars) || !is.null(dim(vars)) || !valid_names(vars)) {
      cli::cli_abort("{.arg vars} must contain unique, non-missing, non-empty column names.")
    }
    check_set_count(length(vars))
    all_columns <- identical(vars, names(data))
    if (!all_columns) {
      present <- vars %in% names(data)
      if (!all(present)) {
        missing_vars <- vars[!present]
        cli::cli_abort("Variable{?s} not found: {.val {missing_vars}}")
      }
    }
    selected <- if (inherits(data, "data.table")) {
      stats::setNames(lapply(vars, function(v) data[[v]]), vars)
    } else if (identical(class(data), "data.frame") && all_columns) data else data[vars]
    supported <- vapply(selected, function(x) {
      is.null(dim(x)) && (!is.list(x) || inherits(x, "POSIXlt")) && !is.expression(x)
    }, logical(1))
    if (!all(supported)) {
      cli::cli_abort("Selected columns must be one-dimensional vectors; unsupported columns: {.val {vars[!supported]}}.")
    }
    if (output %in% c("data", "all") && "intersect_group" %in% names(data)) {
      cli::cli_abort("{.arg data} already contains {.field intersect_group}; rename it before requesting grouped data.")
    }
    for (values in c(list(levels), unname(selected))) {
      pkg <- if (inherits(values, "integer64")) "bit64" else
        if (inherits(values, "haven_labelled")) "haven" else
          if (inherits(values, c("Duration", "Period", "Interval"))) "lubridate" else NULL
      if (!is.null(pkg) && !requireNamespace(pkg, quietly = TRUE)) {
        cli::cli_abort("Inspecting {.cls {class(values)[1]}} columns requires package {.pkg {pkg}}.")
      }
    }
    missing_levels <- anyNA(levels)
    value_levels <- if (!is.object(levels) && !missing_levels) levels else levels[!is.na(levels)]
    time_level_keys <- NULL
    time_classes <- c("Date", "POSIXt", "difftime", "Duration", "Period", "Interval")
    time_classes <- if (is.object(value_levels)) {
      time_classes[vapply(time_classes, function(cls) inherits(value_levels, cls), logical(1))]
    } else character()
    logical_selector <- is.logical(value_levels) && !is.object(value_levels)
    if (logical_selector) {
      if (length(value_levels) == 1L) {
        has_true <- value_levels[[1L]]
        has_false <- !has_true
      } else {
        has_false <- FALSE %in% value_levels
        has_true <- TRUE %in% value_levels
      }
    }
    member_rows <- function(values) {
      if (!length(value_levels)) {
        if (!missing_levels || (!is.object(values) && is.atomic(values) && !anyNA(values))) {
          return(integer())
        }
        return(which(is.na(values)))
      }
      if (is.logical(values) && !is.object(values) && logical_selector) {
        if (has_false && has_true) {
          if (missing_levels || !anyNA(values)) return(seq_along(values))
          return(which(!is.na(values)))
        }
        selected <- if (has_true) values else !values
        return(which(if (missing_levels && anyNA(values)) selected | is.na(values) else selected))
      }
      if (!missing_levels && length(value_levels) == 1L &&
          plain_numeric(value_levels) && plain_numeric(values)) {
        return(which(values == value_levels))
      }
      selected <- if (inherits(values, time_classes)) {
        if (inherits(values, c("Period", "Interval"))) {
          if (is.null(time_level_keys)) time_level_keys <<- .cat_time_key(value_levels, units = "secs")
          .cat_time_key(values, units = "secs") %in% time_level_keys
        } else {
          time_numeric <- function(x) {
            if (inherits(x, "difftime")) as.numeric(x, units = "secs") else as.numeric(x)
          }
          if (is.null(time_level_keys)) time_level_keys <<- time_numeric(value_levels)
          hits <- time_numeric(values) %in% time_level_keys
          if (!missing_levels && !anyNA(time_level_keys) &&
              (identical(class(values), "Date") ||
               identical(class(values), c("POSIXct", "POSIXt")))) return(which(hits))
          hits
        }
      } else member_in(values, value_levels)
      if (!missing_levels && !is.object(value_levels) && !is.object(values) &&
          is.atomic(values) && typeof(values) == typeof(value_levels)) return(which(selected))
      native_time_na <- if (is.object(values)) .native_time_na(values)
      if (isFALSE(native_time_na) ||
          (is.atomic(values) && !is.object(values) && !anyNA(values))) return(which(selected))
      missing <- if (isTRUE(native_time_na)) is.na(unclass(values)) else is.na(values)
      if (missing_levels) which(selected | missing) else which(selected & !missing)
    }
    previous <- previous_rows <- NULL
    set_list <- lapply(selected, function(values) {
      native <- !is.object(values) && is.atomic(values) ||
        identical(class(values), "factor") || identical(class(values), c("ordered", "factor")) ||
        identical(class(values), "Date") || identical(class(values), c("POSIXct", "POSIXt")) ||
        identical(class(values), "difftime") || identical(class(values), c("hms", "difftime"))
      cacheable <- native
      if (cacheable && rlang::is_reference(values, previous)) return(previous_rows)
      rows <- member_rows(values)
      if (cacheable) {
        previous <<- values
        previous_rows <<- rows
      }
      rows
    })

  } else {
    cli::cli_abort("{.arg data} must be a named list or a data.frame.")
  }

  if (output != "data" && !any(lengths(set_list) > 0L)) {
    cli::cli_abort("No set members match the selection; use {.code output = 'data'} to return the groups.")
  }
  if (length(set_list) > 7L && output %in% c("both", "all")) {
    cli::cli_inform("Venn diagrams support 2 to 7 sets; returning the UpSet plot without a Venn panel.")
  }

  # Explicit colours are validated even when only the grouped data are requested.
  if (output != "data" || !is.null(colors)) {
    if (is.null(colors)) colors <- as.character(pal_lancet[5:7])
    if (!is.character(colors) || !is.null(dim(colors)) || !length(colors) || anyNA(colors) ||
        !tryCatch({ grDevices::col2rgb(colors, alpha = TRUE); TRUE }, error = function(e) FALSE)) {
      cli::cli_abort("{.arg colors} must be a non-empty character vector of valid colours.")
    }
    colors <- unname(colors)
  }

  # Keep unique internal set keys separate from labels used for display.
  display_names <- names(set_list)
  if (!is.null(set.labels) && identical(display_names, names(set.labels)) &&
      identical(names(attributes(set.labels)), "names")) {
    display_names <- unname(set.labels)
  } else if (!is.null(set.labels)) {
    replacements <- match(display_names, names(set.labels))
    if (!anyNA(replacements)) {
      display_names[] <- set.labels[replacements]
    } else {
      mapped <- which(!is.na(replacements))
      if (length(mapped)) display_names[mapped] <- set.labels[replacements[mapped]]
    }
  }
  grp_data <- row_codes <- NULL
  if (output %in% c("data", "all")) {
    if (output == "data" && length(save)) cli::cli_abort("{.code output = \"data\"} draws no plot to save.")

    # Preserve every combination label while counting only observed row patterns.
    n_sets <- length(set_list)
    bits <- bitwShiftL(1L, seq_len(n_sets) - 1L)
    combinations <- lapply(seq_len(n_sets), function(size) {
      if (size == 1L) return(list(codes = bits, labels = display_names))
      if (size == n_sets) return(list(codes = sum(bits), labels = paste(display_names, collapse = "/")))
      indices <- utils::combn(n_sets, size)
      if (size == 2L) {
        return(list(codes = bits[indices[1L, ]] + bits[indices[2L, ]],
                    labels = paste(display_names[indices[1L, ]], display_names[indices[2L, ]], sep = "/")))
      }
      labels <- lapply(seq_len(size), function(i) display_names[indices[i, ]])
      list(
        codes = as.integer(.colSums(bits[indices], size, ncol(indices))),
        labels = do.call(paste, c(labels, sep = "/"))
      )
    })
    codes <- unlist(lapply(combinations, `[[`, "codes"), use.names = FALSE)
    region_names <- unlist(lapply(combinations, `[[`, "labels"), use.names = FALSE)
    group_names <- make.unique(c(region_names, "None"))
    sizes <- lengths(set_list)
    if (output == "data") {
      n <- nrow(data)
      partial <- which(sizes > 0L & sizes < n)
      if (length(partial) <= 1L) {
        region <- sum(bits[sizes == n & sizes > 0L])
        observed <- if (region) region else integer()
        if (length(partial)) {
          added <- region + bits[[partial]]
          observed <- if (sizes[[partial]] <= n - sizes[[partial]]) {
            c(observed, added)
          } else c(added, observed)
        }
        if (length(observed)) {
          first <- if (!region) partial else match(observed, codes)
          group_names <- group_names[c(first, setdiff(seq_along(codes), first), length(group_names))]
        }
        group_code <- if (!region) length(group_names) else if (observed[[1L]] == region) 1L else 2L
        membership <- rep.int(group_code, n)
        if (length(partial)) membership[set_list[[partial]]] <- if (region) 3L - group_code else 1L
        data$intersect_group <- structure(membership, levels = group_names, class = "factor")
        return(data)
      }
    }
    row_codes <- .upset_row_codes(set_list, nrow(data), sizes)
    row_keys <- row_codes + 1L
    counts <- tabulate(row_keys, nbins = length(group_names))
    region_order <- order(counts[codes + 1L], decreasing = TRUE, method = "radix")
    ordered <- c(region_order, length(group_names))
    level_codes <- integer(length(group_names))
    level_codes[c(codes[region_order] + 1L, 1L)] <- seq_along(ordered)
    grp_data <- data
    grp_data$intersect_group <- structure(level_codes[row_keys],
                                          levels = group_names[ordered], class = "factor")
    if (output == "data") return(grp_data)
    nintersects <- sum(counts[-1L] > 0L)
  }

  set_keys <- sprintf("set%0*d", nchar(length(set_list)),
                      rank(display_names, ties.method = "first"))
  names(set_list) <- set_keys
  set_labels <- stats::setNames(display_names, set_keys)

  # ── Venn ─────────────────────────────────────────────────────────────────
  venn_label <- switch(label,
    both    = "both",
    count   = "count",
    percent = "percent",
    none    = "none"
  )

  p_venn <- NULL
  if (output %in% c("venn", "both", "all") && length(set_list) <= 7L) {
    for (arg in c("edge.size", "set.name.size", if (label != "none") "label_size",
                  if (label != "none" && label_geom == "label") "label_alpha")) {
      value <- get(arg)
      if (!is.numeric(value) || is.object(value) || !is.null(dim(value)) || length(value) != 1L ||
          !is.finite(value) || value < 0 || (arg == "label_alpha" && value > 1))
        cli::cli_abort("{.arg {arg}} must be a finite scalar in its allowed range.")
    }
    p_venn <- ggVennDiagram::ggVennDiagram(
      set_list,
      label           = venn_label,
      label_geom      = label_geom,
      label_color     = label_color,
      label_size      = label_size,
      label_alpha     = label_alpha,
      edge_size       = edge.size,
      set_size        = set.name.size
    )
    p_venn <- .plt_upset_labels(p_venn, set_labels)
    p_venn <- .plt_upset_venn_fill(p_venn, venn.fill, colors, venn.alpha, edge.color)
  }

  # ── UpSet ────────────────────────────────────────────────────────────────
  upset_colors <- rep_len(colors, 3)

  .safe_upset <- function(set_list, nintersects, cols) {
    tryCatch(
      {
        p <- ggVennDiagram::ggVennDiagram(
          set_list, force_upset = TRUE, nintersects = nintersects,
          relative_height = 2, relative_width = 0.3,
          sets.bar.show.numbers = TRUE,
          sets.bar.color = cols[1],
          top.bar.color = cols[2],
          intersection.matrix.color = cols[3]
        )
        .plt_upset_labels(p, set_labels)
      },
      error = function(e) {
        if (is.null(p_venn)) {
          cli::cli_abort("Cannot construct the requested UpSet plot.", parent = e)
        }
        cli::cli_warn("ggVennDiagram force_upset failed: {e$message}. Returning the Venn plot.")
        NULL
      }
    )
  }

  p_upset <- NULL
  if (output %in% c("upset", "both", "all")) {
    if (is.null(row_codes)) {
      nintersects <- .upset_observed_intersections(set_list)
    }
    p_upset <- .safe_upset(set_list, nintersects, upset_colors)
  }

  # ── Combined ─────────────────────────────────────────────────────────────
  p_combined <- NULL
  if (output %in% c("both", "all")) {
    if (!is.null(p_upset) && !is.null(p_venn)) {
      p_combined <- tryCatch({
        patchwork::wrap_plots(p_venn, aplot::as.patchwork(p_upset),
                              ncol = 2, widths = c(0.4, 1))
      }, error = function(e) {
        cli::cli_warn("Combined layout failed: {e$message}. Returning the UpSet plot.")
        p_upset
      })
    } else if (!is.null(p_upset)) {
      p_combined <- p_upset
    } else {
      p_combined <- p_venn
    }
  }

  # ── Return ───────────────────────────────────────────────────────────────
  finish <- function(p) {
    panel <- if (length(set_list) > 7L) c(6, 4.5) else
      switch(output, venn = c(5, 5), upset = c(6, 4.5), c(5, 4.5))
    .save_sized(p, save, panel, lead = "set plot laid out for",
                filename = "Figure X. Set overlaps.pdf")
  }
  switch(output,
    venn = finish(p_venn),
    upset = finish(p_upset),
    both = finish(p_combined),
    all = list(venn = p_venn, upset = p_upset,
               combined = finish(p_combined), data = grp_data)
  )
}

.upset_observed_intersections <- function(sets) {
  sizes <- lengths(sets)
  observed <- which(sizes > 0L)
  nonempty <- length(observed)
  if (nonempty <= 1L) return(nonempty)
  if (nonempty == 2L) {
    left <- sets[[observed[1L]]]
    right <- sets[[observed[2L]]]
    # Membership sets are ascending row indices.
    lo <- max(left[[1L]], right[[1L]])
    hi <- min(left[[length(left)]], right[[length(right)]])
    if (hi < lo) return(nonempty)
    if (left[[length(left)]] == right[[1L]] || right[[length(right)]] == left[[1L]]) {
      return(1L + (length(left) > 1L) + (length(right) > 1L))
    }
    contiguous_left <- length(left) == left[[length(left)]] - left[[1L]] + 1L
    contiguous_right <- length(right) == right[[length(right)]] - right[[1L]] + 1L
    n_common <- if (contiguous_left && contiguous_right) {
      hi - lo + 1L
    } else if (contiguous_left || contiguous_right) {
      sparse <- if (contiguous_left) right else left
      if (lo == sparse[[1L]]) {
        if (hi == sparse[[length(sparse)]]) length(sparse) else findInterval(hi, sparse)
      } else if (hi == sparse[[length(sparse)]]) {
        length(sparse) - findInterval(as.double(lo) - 1, sparse)
      } else diff(findInterval(c(as.double(lo) - 1, hi), sparse))
    } else if (length(left) == 2L && length(right) == 2L) {
      as.integer(left[[1L]] == right[[1L]]) + as.integer(left[[2L]] == right[[2L]])
    } else if ((length(left) == 2L || length(right) == 2L) &&
               left[[1L]] == right[[1L]] && left[[length(left)]] == right[[length(right)]]) {
      2L
    } else if (length(left) == length(right) &&
               left[[length(left)]] == right[[length(right)]] && identical(left, right)) {
      length(left)
    } else {
      small_first <- length(left) <= length(right)
      small <- if (small_first) left else right
      large <- if (small_first) right else left
      n_small <- length(small)
      n_large <- length(large)
      offset <- if (small[[1L]] == large[[1L]]) 0L else
        if (small[[n_small]] == large[[n_large]]) n_large - n_small else
          if (n_small >= 1024L && small[[1L]] > large[[1L]] && small[[n_small]] < large[[n_large]]) {
            findInterval(small[[1L]], large) - 1L
          }
      if (!is.null(offset) && offset >= 0L &&
          offset + n_small <= n_large && small[[n_small]] == large[[offset + n_small]] &&
          identical(small, large[seq.int(offset + 1L, length.out = n_small)])) {
        length(small)
      } else if (n_large >= 1024L) {
        at <- findInterval(small, large)
        if (at[[1L]] > 0L) {
          sum(large[at] == small)
        } else {
          first <- findInterval(0L, at) + 1L
          if (first > n_small) 0L else sum(large[at] == small[seq.int(first, n_small)])
        }
      } else {
        sum(small %in% large)
      }
    }
    return(as.integer(n_common > 0L) + (length(left) > n_common) + (length(right) > n_common))
  }
  complete <- nonempty == length(sets)
  active <- if (complete) sets else sets[observed]
  if (max(sizes) == 1L) return(length(unique(unlist(active, use.names = FALSE))))
  starts <- vapply(active, function(rows) rows[[1L]], numeric(1L))
  ends <- vapply(active, function(rows) rows[[length(rows)]], numeric(1L))
  observed_sizes <- if (complete) sizes else sizes[observed]
  common_start <- all(starts == starts[[1L]])
  if (common_start && all(observed_sizes == ends - starts[[1L]] + 1)) {
    return(length(unique(ends)))
  }
  if (common_start && all(ends == ends[[1L]]) &&
      all(observed_sizes == observed_sizes[[1L]])) {
    reference <- active[[1L]]
    if (all(vapply(active[-1L], identical, logical(1), y = reference))) return(1L)
  }
  if (!common_start && all(ends == ends[[1L]]) &&
      all(observed_sizes == ends[[1L]] - starts + 1)) return(length(unique(starts)))
  if (common_start) {
    gaps <- integer()
  } else {
    in_order <- isFALSE(is.unsorted(starts))
    if (in_order && all(ends[-nonempty] < starts[-1L])) return(nonempty)
    by_start <- if (in_order) seq_along(starts) else if (isFALSE(is.unsorted(-starts))) {
      if (all(ends[-1L] < starts[-nonempty])) return(nonempty)
      seq.int(nonempty, 1L)
    } else order(starts)
    right <- if (in_order) ends else ends[by_start]
    gaps <- which(cummax(right)[-nonempty] < (if (in_order) starts[-1L] else starts[by_start[-1L]]))
  }
  if (length(gaps) == nonempty - 1L) return(nonempty)
  if (length(gaps)) {
    next_block <- c(gaps, nonempty)
    counts <- vapply(seq_along(next_block), function(i) {
      lower <- if (i == 1L) 1L else gaps[[i - 1L]] + 1L
      if (lower == next_block[[i]]) return(1L)
      .upset_observed_intersections(active[by_start[lower:next_block[[i]]]])
    }, integer(1L))
    return(sum(counts))
  }
  dense <- observed_sizes == ends - starts + 1L
  sparse <- which(!dense)
  n_rows <- if (length(sparse)) max(ends)
  one_sparse <- length(sparse) == 1L && observed_sizes[[sparse]] <= n_rows / 16
  if (!length(sparse) || one_sparse) {
    # Membership in a dense set changes at its start and just beyond its end.
    begin_at <- if (one_sparse) starts[dense] else starts
    end_at <- (if (one_sparse) ends[dense] else ends) + 1
    boundaries <- if (one_sparse) sort(unique(c(1, begin_at, end_at, n_rows + 1))) else
      sort(unique(c(begin_at, end_at)))
    bits <- bitwShiftL(1L, observed - 1L)
    delta <- integer(length(boundaries))
    begin <- match(begin_at, boundaries)
    end <- match(end_at, boundaries)
    dense_bits <- if (one_sparse) bits[dense] else bits
    for (i in seq_along(begin)) {
      delta[begin[[i]]] <- delta[begin[[i]]] + dense_bits[[i]]
      delta[end[[i]]] <- delta[end[[i]]] - dense_bits[[i]]
    }
    codes <- cumsum(delta[-length(delta)])
    if (one_sparse) {
      marked <- tabulate(findInterval(sets[[observed[sparse]]], boundaries), nbins = length(codes))
      codes <- c(codes[marked < diff(boundaries)], codes[marked > 0L] + bits[sparse])
    }
    distinct <- unique(codes)
    if (!one_sparse) return(length(distinct))
    return(length(distinct) - as.integer(0L %in% distinct))
  }
  # UpSet needs only observed, nonempty patterns. Compact very sparse row
  # addresses before assigning codes, rather than allocating up to max(last).
  full <- sizes == n_rows
  if (any(full) && sum(sizes[!full]) < n_rows) {
    return(1L + .upset_observed_intersections(sets[!full]))
  }
  if (n_rows > 8 * sum(sizes)) {
    members <- unlist(active, use.names = FALSE)
    ids <- vctrs::vec_group_id(members)
    n_rows <- attr(ids, "n")
    if (n_rows == length(members)) return(nonempty)
    sizes <- observed_sizes
    ends <- cumsum(sizes)
    sets <- lapply(seq_along(sizes), function(i) {
      ids[seq.int(ends[i] - sizes[i] + 1L, ends[i])]
    })
  }
  codes <- .upset_row_codes(sets, n = n_rows, sizes = sizes)
  slots <- max(0L, codes)
  if (slots && length(codes) > slots) {
    sum(tabulate(codes, nbins = slots) > 0L)
  } else {
    patterns <- unique(codes)
    length(patterns) - as.integer(0L %in% patterns)
  }
}

.upset_row_codes <- function(sets, n = NULL, sizes = lengths(sets)) {
  if (is.null(n)) {
    if (length(sets) == 1L) {
      rows <- sets[[1L]]
      n <- if (length(rows)) rows[[length(rows)]] else 0L
    } else {
      last <- vapply(sets, function(rows) if (length(rows)) rows[[length(rows)]] else 0, numeric(1L))
      n <- max(0, last)
    }
  }
  if (n == 0L) return(integer())
  if (!any(sizes)) return(integer(n))
  bits <- bitwShiftL(1L, seq_along(sets) - 1L)
  # Each membership contains distinct row IDs, including after compaction.
  full <- sizes == n
  if (all(full)) return(rep.int(sum(bits), n))
  full_code <- if (any(full)) sum(bits[full]) else 0L
  codes <- if (full_code) rep.int(full_code, n) else integer(n)
  partial <- if (full_code) which(!full & sizes > 0L) else which(sizes > 0L)
  if (length(partial) <= 1L) {
    if (length(partial)) codes[sets[[partial]]] <- full_code + bits[[partial]]
    return(codes)
  }
  pair <- length(partial) == 2L
  large_pair <- pair && sum(sizes[partial]) >= 4096L
  if (large_pair) {
    left <- sets[[partial[[1L]]]]
    right <- sets[[partial[[2L]]]]
    if (length(left) == length(right) && left[[length(left)]] == right[[length(right)]] &&
        identical(left, right)) {
      codes[left] <- full_code + sum(bits[partial])
      return(codes)
    }
    left_start <- left[[1L]]
    right_start <- right[[1L]]
    left_end <- left[[length(left)]]
    right_end <- right[[length(right)]]
    lo <- max(left_start, right_start)
    hi <- min(left_end, right_end)
    if (hi < lo && isFALSE(is.unsorted(left)) && isFALSE(is.unsorted(right))) {
      codes[left] <- full_code + bits[[partial[[1L]]]]
      codes[right] <- full_code + bits[[partial[[2L]]]]
      return(codes)
    }
    if (lo <= hi && left_end - left_start + 1 == length(left) &&
        right_end - right_start + 1 == length(right) &&
        isFALSE(is.unsorted(left, strictly = TRUE)) &&
        isFALSE(is.unsorted(right, strictly = TRUE))) {
      if (left_start < lo || left_end > hi) codes[left] <- full_code + bits[[partial[[1L]]]]
      if (right_start < lo || right_end > hi) codes[right] <- full_code + bits[[partial[[2L]]]]
      overlap <- if (left_start == lo && left_end == hi) left else
        if (right_start == lo && right_end == hi) right else seq.int(lo, hi)
      codes[overlap] <- full_code + sum(bits[partial])
      return(codes)
    }
  }
  if (!large_pair && all(sizes[partial] == sizes[partial[[1L]]]) &&
      (if (pair) identical(sets[[partial[[1L]]]], sets[[partial[[2L]]]]) else
        all(vapply(sets[partial[-1L]], identical, logical(1), y = sets[[partial[[1L]]]])))) {
    added <- if (length(partial) == length(bits)) sum(bits) else sum(bits[partial])
    codes[sets[[partial[1L]]]] <- full_code + added
    return(codes)
  }
  if (length(partial) >= 3L) {
    large <- partial[sizes[partial] >= 1024L]
  } else large <- integer()
  if (length(large) >= 2L) {
    matching_sizes <- sizes[large]
    candidates_at <- if (length(large) == 2L) {
      if (matching_sizes[[1L]] == matching_sizes[[2L]]) large[[1L]] else integer()
    } else large[duplicated(matching_sizes, fromLast = TRUE)]
    for (i in candidates_at) {
      if (bits[[i]] == 0L) next
      candidates <- large[large > i & bits[large] != 0L & matching_sizes == sizes[[i]]]
      if (!length(candidates)) next
      equal <- if (length(candidates) == 1L) identical(sets[[candidates]], sets[[i]]) else
        vapply(sets[candidates], identical, logical(1L), y = sets[[i]])
      if (!any(equal)) next
      same <- if (all(equal)) candidates else candidates[equal]
      bits[[i]] <- bits[[i]] + sum(bits[same])
      bits[same] <- 0L
    }
    if (length(candidates_at) && any(bits == 0L)) partial <- partial[bits[partial] != 0L]
  }
  if (!pair && length(partial) > 1L && sum(sizes[partial]) >= 4096L) {
    entries <- if (length(partial) == length(sets)) sets else sets[partial]
    first <- vapply(entries, function(rows) rows[[1L]], numeric(1L))
    disjoint <- FALSE
    if (!anyDuplicated(first)) {
      last <- vapply(entries, function(rows) rows[[length(rows)]], numeric(1L))
      if (isFALSE(is.unsorted(first))) {
        disjoint <- all(first[-1L] > last[-length(last)])
      } else {
        by_start <- order(first)
        disjoint <- all(first[by_start[-1L]] > last[by_start[-length(last)]])
      }
    }
    if (disjoint &&
        !any(vapply(entries, is.unsorted, logical(1L)))) {
      for (i in partial) codes[sets[[i]]] <- full_code + bits[[i]]
      return(codes)
    }
  }
  codes[sets[[partial[[1L]]]]] <- full_code + bits[[partial[[1L]]]]
  for (i in partial[-1L]) {
    rows <- sets[[i]]
    codes[rows] <- bitwOr(codes[rows], bits[i])
  }
  codes
}

# Adapt upstream plot labels without retaining the caller's input data.
.plt_upset_labels <- function(p, set_labels) {
  force(p)
  force(set_labels)
  if (inherits(p, "aplot")) {
    for (i in c(1L, 3L)) {
      p$plotlist[[i]] <- suppressMessages(p$plotlist[[i]] +
        ggplot2::scale_y_discrete(labels = set_labels,
                                 position = if (i == 3L) "right" else "left"))
    }
  } else {
    p$layers[[3]]$data$name <- unname(set_labels[
      as.character(p$layers[[3]]$data$name)])
  }
  p
}

# Build Venn fill layers in a frame containing only the plot and style values.
.plt_upset_venn_fill <- function(p, fill, colors, alpha, edge_color) {
  force(p)
  force(fill)
  force(colors)
  force(alpha)
  force(edge_color)
  edge_layer <- p$layers[[2]]
  p$layers[[2]] <- ggplot2::ggproto(NULL, edge_layer)
  p$layers[[2]]$mapping$colour <- NULL
  p$layers[[2]]$aes_params$colour <- edge_color
  if (fill == "gradient") {
    p <- p + ggplot2::scale_fill_gradient(low = "grey90", high = colors[1])
  } else if (fill == "gradient_rev") {
    p <- p + ggplot2::scale_fill_gradient(low = colors[1], high = "grey90")
  } else if (fill == "category") {
    outline <- p$layers[[2]]$data
    ids <- outline$id
    set_ids <- if (is.factor(ids) && identical(class(ids), "factor")) {
      unique(as.character(unique(ids)))
    } else unique(as.character(ids))
    p$layers[[1]] <- ggplot2::geom_polygon(
      data = outline,
      ggplot2::aes(x = .data[["X"]], y = .data[["Y"]],
                   group = .data[["id"]], fill = .data[["id"]]),
      alpha = alpha, colour = NA, inherit.aes = FALSE
    )
    p <- p + ggplot2::scale_fill_manual(
      values = stats::setNames(rep_len(colors, length(set_ids)), set_ids), guide = "none"
    )
  } else {
    p <- p + ggplot2::scale_fill_gradient(low = "transparent", high = "transparent", guide = "none")
  }
  p
}
