# =============================================================================
# color.R -- Colour palettes with console / ggplot swatch display
# =============================================================================
#
# Architecture (3 layers):
#
#   L0  palette data (plain objects, not functions)
#         palette_list  -- 278 named palettes, each with a "type" attribute
#         pal_lancet / pal_bar / pal_paraSC / pal_other / pal_heat
#
#   L1  lookup + extraction                         -- public API
#         pal_list(pattern, type)   browse palette_list
#               +-- L2  .pal_match_pattern() validate and match name filters
#               +-- L2  .pal_print_heading() retain full console palette names
#         pal_get(palette, n, x, reverse, alpha)    NULL | name | colours -> hex
#               +-- L2  .pal_apply()    recycle / interpolate / alpha
#               +-- L2  .pal_use_unique()    estimate useful numeric repetition
#
#   L1  visual catalogues                           -- public API
#         pal_show_brewer / pal_show_hcl / pal_show_ggsci / pal_show_viridis
#               +-- pal_show(palette, n, pattern)   shared display backend
#               +-- L2  .pal_validate_palette() validate input storage/colours
#               +-- L2  .pal_validate_show() validate counts, indices and layout
#               +-- L2  .is_color_vector()   colours vs palette names
#                     +-- L3  .pal_are_colors() validate literal colours in bulk
#               +-- L2  .pal_resize()       sample only the displayed colours
#               +-- L2  .pal_preview_indices() select native preview positions
#               +-- L2  .pal_hcl_preview()  evaluate native HCL parameters
#               +-- L2  .pal_viridis_preview() evaluate the native colour spline
#               +-- L2  .pal_show_gg()      render catalogue in a small frame
#               +-- L2  .pal_format_preview() pass generated HTML through gt
#               +-- L2  .pal_show_colors()   render swatches (ggplot | gt)
#               +-- L2  .pal_hex()           normalize R colours for display
# =============================================================================

#' Built-in Palette Collection
#'
#' A named list of 278 colour palettes from RColorBrewer, ggsci, viridis,
#' rcartocolor, nord, dichromat, pals, colorspace, and UtilsR built-in.
#' Each element is a character vector of hex colours with a \code{"type"}
#' attribute (\code{"discrete"} or \code{"continuous"}).
#'
#' @details The UtilsR built-in palettes include eighteen fixed 11-colour diverging
#'   palettes of type \code{"continuous"}. Each runs from its cool end to its
#'   warm end with a near-white sixth colour; RColorBrewer's diverging palettes
#'   start at the warm end instead. Their sources:
#'   \describe{
#'     \item{\code{Vik}, \code{Cork}, \code{Purple-Brown}, \code{Green-Brown}}{
#'       \code{colorspace::diverging_hcl(11, "<name>")}; \code{Vik} and
#'       \code{Cork} are HCL approximations of Crameri's scientific colour
#'       maps.}
#'     \item{\code{teal_pink}, \code{purple_gold}, \code{green_orange}}{
#'       \code{pal_get(pal_heat$<name>, n = 11)}, from the
#'       \code{\link{pal_heat}} gradients of the same names.}
#'     \item{\code{nejm_div}, \code{jama_div}, \code{npg_teal_div}}{two ggsci
#'       journal colours \code{a} and \code{b} spread over
#'       \code{grDevices::colorRampPalette(c(colorspace::darken(a, 0.45), a,
#'       "#F7F7F7", b, colorspace::darken(b, 0.45)), space = "Lab")(11)}:
#'       NEJM \code{"#0072B5"} and \code{"#BC3C29"}, JAMA \code{"#00A1D5"}
#'       and \code{"#DF8F44"}, NPG \code{"#00A087"} and \code{"#E64B35"}.}
#'     \item{\code{blue_amber}, \code{blue_burgundy}}{hand-picked single-hue
#'       ramps joined over \code{"#F7F7F7"}: the same blue side with an amber
#'       or a burgundy side.}
#'     \item{\code{blue_terracotta}, \code{indigo_coral}, \code{jade_indigo},
#'       \code{slate_gold}, \code{navy_ochre}, \code{blue_jade}}{two hues on
#'       one HCL lightness ladder (28, 42, 56, 78, 92) joined over
#'       \code{"#F7F7F7"}; colours 3 and 9 keep a contrast of at least 3 with
#'       white and stay apart under red-green colour blindness.}
#'   }
#'
#' @format A named list of 278 character vectors.
#' @examples
#' length(palette_list)
#' names(palette_list)[1:10]
#' pal_get("Vik")
#' pal_get("nejm_div", reverse = TRUE)
#' @name palette_list
NULL

# -- vctrs compatibility (ggplot2 uses vctrs internally) ----------------------
# Allow seamless conversion between palette and character so that
# scale_*_manual(values = pal_lancet) works without error.


#' Lancet Colour Palette
#'
#' A 15-colour palette inspired by \emph{The Lancet} journal style,
#' suitable for categorical data visualisation.
#'
#' @format A \code{palette} object (character vector of 15 hex colour codes).
#'   Printing in the console displays coloured swatches automatically.
#'
#' @examples
#' pal_lancet
#' pal_lancet[1:5]
#'
#' @export
#' @family colour palettes
pal_lancet <- c(
  "#00468BFF", "#ED0000FF", "#42B540FF", "#0099B4FF", "#925E9FFF",
  "#FDAF91FF", "#AD002AFF", "#ADB6B6FF", "#1B1919FF", "#79AF97FF",
  "#DF8F44FF", "#6A6599FF", "#FCCDE5FF", "#80B1D3FF", "#0000FFFF"
)

#' Bar Colour Palette
#'
#' A 10-colour palette for categorical bar and radial outer-layer
#' visualisations.
#'
#' @format A character vector of 10 hex colour codes.
#'
#' @examples
#' pal_bar
#' show_color(pal_bar)
#'
#' @export
#' @family colour palettes
pal_bar <- c(
  "#f76502", "#f41237", "#026026", "#2f0d06", "#0372e9",
  "#f00a0b", "#2e3426", "#dea34a", "#aa1f19", "#5728a0"
)

#' Parathyroid Single-Cell Colour Palette
#'
#' A 16-colour named palette for parathyroid single-cell atlas cell types,
#' including immune, stromal, and endothelial lineages.
#'
#' @format A named character vector of 16 hex colour codes.
#'
#' @examples
#' pal_paraSC
#' show_color(pal_paraSC)
#'
#' @export
#' @family colour palettes
pal_paraSC <- c(
  "Parathyroid cells"      = "#8B1A1A",
  "T cells"                = "#56B4E9FF",
  "Cycling T cells"        = "#8B5E3C",
  "NK cells"               = "#2E8B45",
  "B cells"                = "#1A7B7B",
  "Monocytes"              = "#7B68AA",
  "M1-like Macrophages"    = "#D4919A",
  "M2/M3-like Macrophages" = "#F0C8A0",
  "Neutrophils"            = "#C0C0C0",
  "cDC2s"                  = "#282828",
  "Mast cells"             = "#F0E442FF",
  "iTAFs"                  = "#9AB83C",
  "mTAFs"                  = "#E07B1A",
  "Pericytes"              = "#6B3FA0",
  "Capillary ECs"          = "#D4C8E8",
  "Venous ECs"             = "#8AAAC8"
)

#' Additional Built-in Colour Palettes
#'
#' A named list of 10 discrete colour palettes suitable for single-cell
#' cluster visualisation. Access individual palettes via
#' \code{pal_other$igv}, \code{pal_other$ditto}, etc.
#'
#' @format A named list of \code{palette} objects:
#' \describe{
#'   \item{igv}{48 colours, IGV genome browser}
#'   \item{ditto}{40 colours, dittoSeq (scRNA-seq)}
#'   \item{polychrome}{36 colours, max perceptual distinctness}
#'   \item{glasbey}{32 colours, Glasbey algorithm}
#'   \item{alphabet}{26 colours, Green-Armytage A-Z}
#'   \item{ucsc}{26 colours, UCSC genome browser}
#'   \item{kelly}{22 colours, Kelly max contrast}
#'   \item{d3}{20 colours, D3.js Category20}
#'   \item{simpsons}{16 colours, ggsci Simpsons}
#'   \item{trubetskoy}{20 colours, Trubetskoy distinct}
#' }
#'
#' @examples
#' names(pal_other)
#' pal_other$ditto
#' pal_other$igv[1:10]
#' show_color(pal_other$polychrome)
#'
#' @export
#' @family colour palettes
pal_other <- list(
  igv = c(
    "#5050FF", "#CE3D32", "#749B58", "#F0E685", "#466983", "#BA6338",
    "#5DB1DD", "#802268", "#6BD76B", "#D595A7", "#924822", "#837B8D",
    "#C75127", "#D58F5C", "#7A65A5", "#E4AF69", "#3B1B53", "#CDDEB7",
    "#612A79", "#AE1F63", "#E7C76F", "#5A655E", "#CC9900", "#99CC00",
    "#33CC00", "#00CC33", "#00CC99", "#0099CC", "#0A47FF", "#4775FF",
    "#FFC20A", "#FFD147", "#990033", "#991A00", "#996600", "#809900",
    "#339900", "#00991A", "#009966", "#008099", "#003399", "#1A0099",
    "#660099", "#990080", "#D60047", "#FF1463", "#00D68F", "#14FFB1"
  ),
  ditto = c(
    "#E69F00", "#56B4E9", "#009E73", "#F0E442", "#0072B2", "#D55E00",
    "#CC79A7", "#666666", "#AD7700", "#1C91D4", "#007756", "#D5C711",
    "#005685", "#A04700", "#B14380", "#4D4D4D", "#FFBE2D", "#80C7EF",
    "#00F6B3", "#F4EB71", "#06A5FF", "#FF8320", "#D99BBD", "#8C8C8C",
    "#FFCB57", "#9AD2F2", "#2CFFC6", "#F6EF8E", "#38B7FF", "#FF9B4D",
    "#E0AFCA", "#A3A3A3", "#8A5F00", "#1674A9", "#005F45", "#AA9F0D",
    "#00446B", "#803800", "#8D3666", "#3D3D3D"
  ),
  polychrome = c(
    "#5A5156", "#E4E1E3", "#F6222E", "#FE00FA", "#16FF32", "#3283FE",
    "#FEAF16", "#B00068", "#1CFFCE", "#90AD1C", "#2ED9FF", "#DEA0FD",
    "#AA0DFE", "#F8A19F", "#325A9B", "#C4451C", "#1C8356", "#85660D",
    "#B10DA1", "#FBE426", "#1CBE4F", "#FA0087", "#FC1CBF", "#F7E1A0",
    "#C075A6", "#782AB6", "#AAF400", "#BDCDFF", "#822E1C", "#B5EFB5",
    "#7ED7D1", "#1C7F93", "#D85FF7", "#683B79", "#66B0FF", "#3B00FB"
  ),
  glasbey = c(
    "#0000FF", "#FF0000", "#00FF00", "#000033", "#FF00B6", "#005300",
    "#FFD300", "#009FFF", "#9A4D42", "#00FFBE", "#783FC1", "#1F9698",
    "#FFACFD", "#B1CC71", "#F1085C", "#FE8F42", "#DD00FF", "#201A01",
    "#720055", "#766C95", "#02AD24", "#C8FF00", "#886C00", "#FFB79F",
    "#858567", "#A10300", "#14F9FF", "#00469E", "#DC5E93", "#93D4FF",
    "#004CFF", "#F2F318"
  ),
  alphabet = c(
    "#F0A0FF", "#0075DC", "#993F00", "#4C005C", "#191919", "#005C31",
    "#2BCE48", "#FFCC99", "#808080", "#94FFB5", "#8F7C00", "#9DCC00",
    "#C20088", "#003380", "#FFA405", "#FFA8BB", "#426600", "#FF0010",
    "#5EF1F2", "#00998F", "#E0FF66", "#740AFF", "#990000", "#FFFF80",
    "#FFE100", "#FF5005"
  ),
  ucsc = c(
    "#FF0000", "#FF9900", "#FFCC00", "#00FF00", "#6699FF", "#CC33FF",
    "#99991E", "#999999", "#FF00CC", "#CC0000", "#FFCCCC", "#FFFF00",
    "#CCFF00", "#358000", "#0000CC", "#99CCFF", "#00FFFF", "#CCFFFF",
    "#9900CC", "#CC99FF", "#996600", "#666600", "#666666", "#CCCCCC",
    "#79CC3D", "#CCCC99"
  ),
  kelly = c(
    "#F2F3F4", "#222222", "#F3C300", "#875092", "#F38400", "#A1CAF1",
    "#BE0032", "#C2B280", "#848482", "#008856", "#E68FAC", "#0067A5",
    "#F99379", "#604E97", "#F6A600", "#B3286E", "#DCD300", "#882D17",
    "#8DB600", "#654321", "#E25822", "#2B3D26"
  ),
  d3 = c(
    "#1F77B4", "#FF7F0E", "#2CA02C", "#D62728", "#9467BD", "#8C564B",
    "#E377C2", "#7F7F7F", "#BCBD22", "#17BECF", "#AEC7E8", "#FFBB78",
    "#98DF8A", "#FF9896", "#C5B0D5", "#C49C94", "#F7B6D2", "#C7C7C7",
    "#DBDB8D", "#9EDAE5"
  ),
  simpsons = c(
    "#FED439", "#709AE1", "#8A9197", "#D2AF81", "#FD7446", "#D5E4A2",
    "#197EC0", "#F05C3B", "#46732E", "#71D0F5", "#370335", "#075149",
    "#C80813", "#91331F", "#1A9993", "#FD8CC1"
  ),
  trubetskoy = c(
    "#E6194B", "#3CB44B", "#FFE119", "#4363D8", "#F58231", "#911EB4",
    "#42D4F4", "#F032E6", "#BFEF45", "#FABED4", "#469990", "#DCBEFF",
    "#9A6324", "#FFFAC8", "#800000", "#AAFFC3", "#808000", "#FFD8B1",
    "#000075", "#A9A9A9"
  )
)

#' Diverging Heatmap Fill Palettes
#'
#' Eleven five-colour diverging gradients for correlation-style heatmaps,
#' each running from the most negative value through white to the most
#' positive. They are the fill combinations of a published correlation
#' heatmap figure; \code{blue_red} is ColorBrewer \code{RdBu} (7 classes,
#' reversed) with a pure white midpoint in place of its grey one, and the
#' others come from the Material Design, Tailwind and Flat UI colour systems.
#'
#' Unlike the categorical palettes here, these are meant to be interpolated:
#' pass one to \code{ggplot2::scale_fill_gradientn()} or
#' \code{grDevices::colorRampPalette()} rather than mapping the five colours
#' to five levels.
#'
#' The registry \code{\link{palette_list}} also holds 11-colour versions of
#' \code{teal_pink}, \code{purple_gold} and \code{green_orange} under the
#' same names, so \code{pal_get("teal_pink")} returns
#' \code{pal_get(pal_heat$teal_pink, n = 11)}. Pass the other gradients as
#' \code{pal_heat$<name>}.
#'
#' @format A named list of 11 character vectors, 5 hex colours each, named by
#'   the two hues each gradient runs between:
#'   \describe{
#'     \item{blue_red}{blue to red (ColorBrewer RdBu)}
#'     \item{teal_pink}{deep teal to magenta}
#'     \item{slate_red}{midnight slate to dark red (Flat UI)}
#'     \item{purple_gold}{deep purple to bronze}
#'     \item{steel_rose}{steel blue to wine}
#'     \item{navy_scarlet}{navy to scarlet}
#'     \item{green_orange}{forest green to burnt orange}
#'     \item{purple_teal}{purple to teal (Material Design)}
#'     \item{olive_violet}{olive to indigo}
#'     \item{slate_crimson}{slate to crimson (Tailwind)}
#'     \item{indigo_gold}{indigo to gold}
#'   }
#'
#' @examples
#' names(pal_heat)
#' pal_heat$blue_red
#' show_color(pal_heat$purple_teal)
#'
#' # interpolated over a continuous fill scale
#' ggplot2::scale_fill_gradientn(colours = pal_heat$slate_crimson,
#'                               limits = c(-1, 1))
#'
#' @export
#' @family colour palettes
pal_heat <- list(
  blue_red      = c("#2166ac", "#67a9cf", "#ffffff", "#ef8a62", "#b2182b"),
  teal_pink     = c("#0c4b61", "#48b79d", "#ffffff", "#e888a4", "#9d2454"),
  slate_red     = c("#2c3d50", "#808c8d", "#ffffff", "#e74d3d", "#762820"),
  purple_gold   = c("#381a4e", "#744c8c", "#ffffff", "#deab5a", "#9c661a"),
  steel_rose    = c("#204053", "#3e6b7a", "#ffffff", "#df6376", "#8c104e"),
  navy_scarlet  = c("#1c3044", "#4189c5", "#ffffff", "#d00102", "#66010e"),
  green_orange  = c("#174e33", "#4bba79", "#ffffff", "#ed8a37", "#7f3621"),
  purple_teal   = c("#4a148c", "#8e25aa", "#ffffff", "#27a69a", "#004c3f"),
  olive_violet  = c("#566b31", "#90bc90", "#ffffff", "#ba56d3", "#4a0082"),
  slate_crimson = c("#1e293b", "#65758b", "#ffffff", "#f4405f", "#881337"),
  indigo_gold   = c("#1a1464", "#4a4590", "#ffffff", "#fbc532", "#e0b02c")
)

#' List Registered Palettes
#'
#' Browse palettes from the built-in collection (278 palettes from
#' RColorBrewer, ggsci, viridis, rcartocolor, nord, dichromat, pals,
#' colorspace, and UtilsR built-in). Use \code{pattern} to filter.
#' Prints palette headings and optional swatches in the console. For a gt table
#' or ggplot preview, use \code{\link{pal_show}()}.
#'
#' @details Only palettes in \code{\link{palette_list}} are listed. Separate
#'   collections such as \code{\link{pal_heat}} and unregistered entries of
#'   \code{\link{pal_other}} are accessed directly rather than by registry name.
#'   The registry holds 11-colour versions of three \code{pal_heat} gradients
#'   under their own names: \code{teal_pink}, \code{purple_gold} and
#'   \code{green_orange}.
#'
#'   Palette names are kept in full on narrow consoles. Colour counts and types
#'   move to a separate line when they do not fit in a heading.
#'
#' @param pattern Single non-missing regex string to filter palette names,
#'   ignoring case. Default \code{NULL} shows all.
#' @param type Filter by type: \code{"all"} (default), \code{"discrete"},
#'   or \code{"continuous"}.
#' @param show Single non-missing logical; if \code{TRUE} (default) display
#'   colour swatches. \code{FALSE} prints palette headings only.
#' @return Invisibly returns a named list of matching palettes. If no palettes
#'   match, the function emits a message and returns an empty list invisibly.
#'
#' @examples
#' pal_list(pattern = "^Blues", show = FALSE)
#' pal_list(pattern = "^Blues")
#' pal_list(type = "discrete", pattern = "nord")
#'
#' @export
#' @family colour palettes
pal_list <- function(pattern = NULL, type = c("all", "discrete", "continuous"),
                     show = TRUE) {
  if ((!isTRUE(show) && !isFALSE(show)) || !is.null(dim(show))) {
    cli::cli_abort("{.arg show} must be a single non-missing logical value.")
  }
  type <- match.arg(type)
  # Explicit namespace lookup (LazyData not auto-loaded under `::`).
  pals <- getExportedValue("UtilsR", "palette_list")
  # Filter by pattern
  if (!is.null(pattern)) {
    pals <- pals[.pal_match_pattern(pattern, names(pals))]
  }
  # Filter by type
  if (type != "all") {
    pals <- pals[vapply(pals, function(x) identical(attr(x, "type"), type), logical(1))]
  }
  if (length(pals) == 0) {
    cli::cli_inform("No palettes matched.")
    return(invisible(list()))
  }
  width <- min(console_width(), 80L)
  for (nm in names(pals)) {
    tp <- attr(pals[[nm]], "type") %||% "?"
    cat("\n")
    .pal_print_heading(nm, length(pals[[nm]]), tp, width)
    if (show) show_color(pals[[nm]])
  }
  invisible(pals)
}

.pal_print_heading <- function(name, n, type, width) {
  title <- sprintf("%s (%s colours, %s)", name, n, type)
  if (nchar(._pr_escape(title), type = "width") <= width - 6L) {
    pr_section(title, width = width)
  } else {
    ._pr_out(._pr_escape(name))
    metadata <- sprintf("%s colours, %s", n, type)
    pr_note("{metadata}")
  }
}

.pal_match_pattern <- function(pattern, choices) {
  if (!is.character(pattern) || length(pattern) != 1L ||
      !is.null(dim(pattern)) || is.na(pattern)) {
    cli::cli_abort("{.arg pattern} must be a single non-missing regex string or {.code NULL}.")
  }
  tryCatch(
    suppressWarnings(grep(pattern, choices, ignore.case = TRUE)),
    error = function(err) {
      cli::cli_abort("{.arg pattern} must be a valid regular expression.", parent = err)
    }
  )
}

#' Get Colours from a Named Palette
#'
#' Retrieve colours from the built-in palette collection (278 palettes).
#' Supports discrete mapping (factor/character input) and continuous
#' interpolation (numeric input or \code{n} parameter).
#'
#' @param palette One of four things:
#'   \itemize{
#'     \item \code{NULL}: \code{pal_lancet}, the default colours of the plot
#'       functions;
#'     \item a palette name (e.g. \code{"Paired"}, \code{"viridis"},
#'       \code{"lancet"}); use \code{pal_list()} to see all available names;
#'     \item a colour vector, or a single literal colour (an R colour name
#'       or hex code such as \code{"transparent"} or \code{"#F00"}), used as the palette
#'       itself -- a registered name always wins over a same-named colour, and
#'       a string that is neither still raises the usual "not found" error;
#'     \item a fully named list of colour vectors with unique names, such as
#'       \code{pal_heat}, mapped over one palette at a time.
#'   }
#'   Matrices, arrays and data frames are not supported. Colour vectors must
#'   have no dimensions.
#'   The literal string \code{"NA"} denotes R's transparent colour; actual
#'   missing colour values are not supported.
#'   Numeric colour indices are not supported, including strings such as
#'   \code{"2"}.
#' @param n Number of colours to return, a plain integer or double scalar with
#'   a whole-number value from zero to \code{.Machine$integer.max}, with no class
#'   or dimensions. Colours
#'   are taken from the front when \code{n} is at most the palette length and
#'   interpolated when it is longer. Default \code{NULL} returns all colours in
#'   the palette. When \code{x} is supplied, it determines the output and
#'   \code{n} is ignored after validation.
#' @param x Optional vector to map colours to. If character, factor or logical,
#'   returns a colour vector named by level: factor levels in their order, other
#'   values in order of appearance, missing values left out. If numeric, returns
#'   one colour per element, placed along the palette by its value between the
#'   finite extremes; missing and infinite values get \code{NA}, and a single
#'   distinct value takes the middle colour.
#'   \code{Date}, \code{POSIXct}, \code{POSIXlt} and \code{difftime} inputs
#'   use discrete character labels. For continuous time mapping, convert time
#'   values to a plain numeric vector explicitly. Other atomic types, such as
#'   complex and raw vectors, also use discrete labels.
#'   Distinct discrete values must produce unique character names; otherwise,
#'   convert them to explicit unique labels before mapping.
#'   Labelled vectors require \pkg{haven} to retain their missing values.
#'   \code{integer64} input is rejected to avoid loss of precision; recode it
#'   explicitly before mapping.
#'   Matrices, arrays, data frames, expressions, functions, environments and
#'   list containers other than \code{POSIXlt} timestamps are rejected.
#' @param reverse A logical scalar without a class or dimensions, reverse colour
#'   order. Default \code{FALSE}.
#' @param alpha A plain numeric scalar from 0 to 1 without a class or dimensions.
#'   Values below 1 replace existing transparency. Default 1 leaves colours as
#'   they are, keeping any transparency of their own.
#'
#' @return A character vector of R colours (hex codes or colour names), or --
#'   when \code{palette} is a list of palettes -- a list of such vectors under
#'   the same names. Literal colours retain their original spelling when no
#'   interpolation or alpha adjustment is needed.
#'
#' @examples
#' # Get 5 colours from Paired palette
#' pal_get("Paired", n = 5)
#'
#' # Map factor levels to colours
#' pal_get("lancet", x = c("A", "B", "C"))
#'
#' # Continuous interpolation
#' pal_get("viridis", n = 20)
#' pal_get("viridis", x = c(1, 100, 2))
#'
#' # Dates are discrete unless converted to numeric values explicitly
#' dates <- as.Date(c("2020-01-01", "2020-01-02"))
#' pal_get("lancet", x = dates)
#' pal_get("viridis", x = as.numeric(dates))
#'
#' # Reverse and transparent
#' pal_get("Blues", n = 5, reverse = TRUE, alpha = 0.6)
#' pal_get("NA", alpha = 0.5)
#'
#' # Colours of your own, and a whole list of palettes at once
#' pal_get(c("#2166ac", "#ffffff", "#b2182b"), n = 7)
#' pal_get(pal_heat$purple_teal, n = 7)
#' str(pal_get(pal_heat, n = 3))
#'
#' # Use in ggplot
#' # ggplot(df, aes(x, y, color = group)) +
#' #   scale_color_manual(values = pal_get("lancet", x = levels(df$group)))
#'
#' @export
#' @family colour palettes
pal_get <- function(palette = "Paired", n = NULL, x = NULL,
                    reverse = FALSE, alpha = 1) {
  if (!is.null(n) && !(is.numeric(n) && !is.complex(n) && !is.object(n) &&
                       is.null(dim(n)) && length(n) == 1L && is.finite(n) &&
                       n >= 0 && n <= .Machine$integer.max && n == floor(n))) {
    cli::cli_abort("{.arg n} must be a plain non-negative whole number in the supported integer range, or {.code NULL}.")
  }
  if (is.object(reverse) || !is.null(dim(reverse)) ||
      (!isTRUE(reverse) && !isFALSE(reverse))) {
    cli::cli_abort("{.arg reverse} must be {.code TRUE} or {.code FALSE}.")
  }
  if (!(is.numeric(alpha) && !is.complex(alpha) && !is.object(alpha) &&
        is.null(dim(alpha)) && length(alpha) == 1L && is.finite(alpha) &&
        alpha >= 0 && alpha <= 1)) {
    cli::cli_abort("{.arg alpha} must be a single number between 0 and 1.")
  }
  if (!is.null(x) && (!is.null(dim(x)) || is.expression(x) ||
      (!is.atomic(x) && !inherits(x, "POSIXlt")))) {
    cli::cli_abort("{.arg x} must be an atomic vector without dimensions or {.cls POSIXlt} timestamps; expressions and other containers are not supported.")
  }
  if (!is.null(dim(palette))) {
    cli::cli_abort("{.arg palette} must be a colour vector or a named list of colour vectors without dimensions.")
  }
  if (inherits(x, "integer64")) {
    cli::cli_abort("{.arg x} cannot be {.cls integer64}; recode it explicitly before mapping to avoid loss of precision.")
  }
  if (inherits(x, "haven_labelled") && !requireNamespace("haven", quietly = TRUE)) {
    cli::cli_abort("Interpreting labelled {.arg x} requires package {.pkg haven}.")
  }
  if (is.null(palette)) palette <- pal_lancet

  # Escape malformed text before formatting it in colour diagnostics.
  show_bad <- function(v) {
    invalid <- !validEnc(v) | Encoding(v) == "bytes"
    if (any(invalid)) v[invalid] <- encodeString(v[invalid])
    v
  }

  can_draw <- function(v) {
    tryCatch({
      grDevices::col2rgb(v)
      TRUE
    }, error = function(e) FALSE)
  }
  is_colour <- function(v) {
    input <- v
    if (!is.object(v) && length(v) > 1024L &&
        identical(v[[1L]], v[[length(v)]]) && identical(v[[1L]], v[[length(v) %/% 2L]]) &&
        grepl("^[ -~]+$", v[[1L]], useBytes = TRUE) && isTRUE(all(v == v[[1L]]))) {
      v <- v[[1L]]
    } else if (!is.object(v) && length(v) > 1024L && .pal_use_unique(v)) {
      v <- unique(v)
    }
    if (!is.object(v) && length(v) > 1024L &&
        all(grepl("^#[0-9A-Fa-f]", v[c(1L, length(v))], useBytes = TRUE)) &&
        .pal_are_colors(v)) return(TRUE)
    # Exclude numeric indices before col2rgb() can parse them as integers.
    rejected <- grepl("^[0-9]", v, useBytes = TRUE)
    if (is.object(v) || anyNA(v)) rejected <- rejected | is.na(v)
    any_rejected <- any(rejected)
    if (any_rejected && all(rejected)) return(rep.int(FALSE, length(input)))
    draw <- if (any_rejected) replace(v, rejected, NA_character_) else v
    drawable <- if (can_draw(draw)) {
      if (!any_rejected) return(TRUE)
      TRUE
    } else {
      to_check <- if (is.object(draw)) draw else unique(draw)
      if (is.object(to_check) || length(to_check) <= 256L) {
        valid <- vapply(to_check, can_draw, logical(1L), USE.NAMES = FALSE)
      } else {
        # Check individual colours only in blocks that fail to parse.
        valid <- logical(length(to_check))
        for (start in seq.int(1, length(to_check), by = 256L)) {
          indices <- seq.int(start, min(start + 255, length(to_check)))
          block <- to_check[indices]
          valid[indices] <- if (can_draw(block)) TRUE else {
            vapply(block, can_draw, logical(1L), USE.NAMES = FALSE)
          }
        }
      }
      if (is.object(draw)) valid else valid[match(draw, to_check)]
    }
    valid <- drawable & !rejected
    if (length(v) == length(input)) return(valid)
    if (length(valid) == 1L) return(rep.int(valid, length(input)))
    if (all(valid)) return(rep(TRUE, length(input)))
    valid[match(input, v)]
  }

  # A list of palettes is mapped over, so `pal_heat` and friends get the same
  # n / x / reverse / alpha handling one palette at a time.
  if (is.list(palette)) {
    nms <- names(palette)
    if (length(palette) == 0L || is.null(nms) || anyNA(nms) ||
        any(!nzchar(nms)) || anyDuplicated(nms))
      cli::cli_abort(paste("A list of palettes must be non-empty and fully named,",
                           "with unique names."))
    if (!all(vapply(palette,
                    function(p) is.character(p) && is.null(dim(p)) && length(p) > 0L,
                    logical(1))))
      cli::cli_abort(paste("Every element of a palette list must be a",
                           "non-empty character vector of colours without dimensions."))
    previous <- NULL
    initial <- palette[[1L]]
    for (i in seq_along(palette)) {
      colours <- palette[[i]]
      if (!is.object(colours) && (rlang::is_reference(colours, previous) ||
          (i > 2L && rlang::is_reference(colours, initial)))) next
      valid <- is_colour(colours)
      if (!all(valid)) {
        bad <- show_bad(colours[!valid])
        label <- show_bad(nms[[i]])
        cli::cli_abort("Palette {.val {label}} contains invalid colour{?s}: {.val {bad}}.")
      }
      if (!is.object(colours)) previous <- colours
    }
    map_palettes <- function(fun, ...) {
      if (length(palette) == 1L) return(lapply(palette, fun, ...))
      previous <- result <- first_result <- NULL
      lapply(palette, function(cols) {
        reusable <- !is.object(cols)
        if (reusable && rlang::is_reference(cols, previous)) return(result)
        if (reusable && !is.null(first_result) && rlang::is_reference(cols, initial)) {
          return(first_result)
        }
        value <- fun(cols, ...)
        if (reusable) {
          if (is.null(previous) && rlang::is_reference(cols, initial)) first_result <<- value
          previous <<- cols
          result <<- value
        }
        value
      })
    }
    if (is.numeric(x) && all(lengths(palette) == 1L)) {
      mapping <- .pal_constant_positions(x)
      return(map_palettes(.pal_apply_positions, mapping = mapping, alpha = alpha))
    }
    if (length(palette) > 1L && !is.object(x) && is.numeric(x)) {
      if (.pal_use_unique(x)) {
        unique_x <- unique(x)
        if (length(unique_x) < length(x) / 2) {
          positions <- if (length(unique_x) > 1L) match(x, unique_x)
          mapping <- .pal_numeric_positions(unique_x, reverse)
          return(map_palettes(function(cols) {
            colours <- .pal_apply_positions(cols, mapping, alpha, size = length(x))
            if (is.null(positions)) rep.int(colours, length(x)) else colours[positions]
          }))
        }
      }
    }
    if (length(palette) > 1L && is.numeric(x)) {
      mapping <- .pal_numeric_positions(x, reverse)
      return(map_palettes(.pal_apply_positions, mapping = mapping, alpha = alpha))
    }
    levels <- if (!is.null(x) && !is.numeric(x)) .pal_discrete_levels(x) else NULL
    return(map_palettes(.pal_apply,
                        n = n, x = x, reverse = reverse, alpha = alpha, discrete_levels = levels))
  }
  if (!is.character(palette) || length(palette) == 0L)
    cli::cli_abort(paste("{.arg palette} must be a palette name, a colour",
                         "vector, or a named list of colour vectors."))

  # Explicit namespace lookup so the function works when called as
  # `UtilsR::pal_get(...)` from another package without `library(UtilsR)`.
  # `LazyData` promises are not auto-evaluated by `::`, so a bare
  # `palette_list` reference errors with "object not found" in that path.
  pals <- if (length(palette) == 1L) getExportedValue("UtilsR", "palette_list")

  position <- if (is.null(pals)) 0L else match(palette, names(pals), nomatch = 0L)
  if (position > 0L) {
    cols <- pals[[position]]
  } else if (all(valid_colours <- is_colour(palette))) {
    # Literal colours. The registry is checked first, so a palette name is
    # never shadowed by an R colour name that happens to match.
    cols <- palette
  } else if (length(palette) > 1L) {
    bad <- show_bad(palette[!valid_colours])
    cli::cli_abort(c(
      "{.arg palette} is neither a palette name nor a vector of colours.",
      "x" = "Not a colour: {.val {bad}}."
    ))
  } else {
    # The nearest names first: small edit distance, or containing the input.
    near <- character()
    if (!is.na(palette) && nzchar(palette) && validEnc(palette) &&
        Encoding(palette) != "bytes") {
      distance <- utils::adist(palette, names(pals), ignore.case = TRUE)[1L, ]
      contains <- grepl(tolower(palette), tolower(names(pals)), fixed = TRUE)
      keep <- which(distance <= 2L | contains)
      near <- utils::head(names(pals)[keep[order(distance[keep])]], 5L)
    }
    home <- if (palette %in% names(pal_other)) {
      paste0("pal_other$", palette)
    } else if (palette %in% names(pal_heat)) {
      paste0("pal_heat$", palette)
    }
    label <- show_bad(palette)
    cli::cli_abort(c(
      "Palette {.val {label}} not found.",
      "i" = if (!is.null(home)) "Pass {.code {home}}; that name is not in the registry.",
      "i" = if (length(near) > 0L) "Did you mean {.val {near}}?",
      "*" = "Use {.fn pal_list} to see available palettes."
    ))
  }

  .pal_apply(cols, n = n, x = x, reverse = reverse, alpha = alpha)
}

# Encode interpolated RGB and the final alpha channel in one pass.
#' @keywords internal
#' @noRd
.pal_ramp <- function(cols, at, alpha, size = length(at)) {
  if (length(cols) > 1L && (length(cols) >= 128L || length(at) >= 1024L) &&
      is.character(cols) && !is.object(cols) && length(at) &&
      identical(cols[[1L]], cols[[length(cols)]]) &&
      identical(cols[[1L]], cols[[length(cols) %/% 2L]]) &&
      grepl("^[ -~]+$", cols[[1L]], useBytes = TRUE) && isTRUE(all(cols == cols[[1L]])) &&
      isTRUE(min(at) >= 0 && max(at) <= 1)) {
    cols <- cols[[1L]]
  }
  if (length(cols) == 1L && length(at) > 1L) {
    colour <- .pal_ramp(cols, at[1L], alpha, size)
    return(rep.int(colour, length(at)))
  }
  # Keep the RGB spelling for opaque ramps and the source alpha when requested.
  if (length(cols) == 1L && length(at) == 1L && is.finite(at) && at >= 0 && at <= 1) {
    rgba <- t(grDevices::col2rgb(cols, alpha = TRUE))
    has_alpha <- alpha == 1 && rgba[1L, 4L] < 255
  } else {
    opaque_hex <- alpha == 1 && is.character(cols) && !is.object(cols) && length(cols) &&
      isTRUE(startsWith(cols[[1L]], "#") && startsWith(cols[[length(cols)]], "#")) &&
      nchar(cols[[1L]], type = "bytes") == 7L && nchar(cols[[length(cols)]], type = "bytes") == 7L &&
      (length(cols) == 2L || isTRUE(all(nchar(cols, type = "bytes") == 7L) && all(startsWith(cols, "#"))))
    has_alpha <- alpha == 1 && length(cols) && !opaque_hex &&
      min(grDevices::col2rgb(cols, alpha = TRUE)["alpha", ]) < 255L
    rgba <- grDevices::colorRamp(cols, alpha = has_alpha)(at)
  }
  opacity <- if (has_alpha) {
    rgba[, 4L]
  } else if (alpha < 1) {
    # The template keeps the existing byte rounding and scalar/vector spelling.
    code <- ggplot2::alpha(rep.int("#000000", min(size, 2L)), alpha)[[1L]]
    if (nchar(code) == 9L) strtoi(substr(code, 8L, 9L), base = 16L)
  }
  if (is.null(opacity)) {
    grDevices::rgb(rgba[, 1L], rgba[, 2L], rgba[, 3L], maxColorValue = 255)
  } else {
    grDevices::rgb(rgba[, 1L], rgba[, 2L], rgba[, 3L], opacity, maxColorValue = 255)
  }
}

# Preserve class-specific missing values before computing numeric positions.
#' @keywords internal
#' @noRd
.pal_numeric_values <- function(x) {
  values <- as.numeric(x)
  if (is.object(x) && (!identical(class(x), "AsIs") || anyNA(values))) values[is.na(x)] <- NA_real_
  values
}

# Flat colour ramps need only the finite positions, not the numeric range.
.pal_constant_positions <- function(x) {
  values <- if (is.numeric(x) && !is.object(x)) x else .pal_numeric_values(x)
  n <- length(values)
  complete <- n && if (n == 1L) {
    is.finite(values[[1L]])
  } else if (is.integer(values) && !is.object(values)) {
    !is.na(values[[1L]]) && !is.na(values[[n]]) && !anyNA(values)
  } else is.finite(values[[1L]]) && is.finite(values[[n]]) &&
    is.finite(min(values)) && is.finite(max(values))
  placed <- if (!complete) {
    mask <- is.finite(values)
    if (is.null(attributes(mask))) mask else unname(mask)
  }
  at <- if (complete || (n && (placed[[1L]] || placed[[n]] || any(placed)))) 0 else numeric()
  list(n = n, placed = placed, at = at, index = NULL)
}

# Prepare the finite positions and optional lookup once for every palette.
#' @keywords internal
#' @noRd
.pal_numeric_positions <- function(x, reverse) {
  values <- if (is.double(x) && is.null(attributes(x))) x else
    if (is.integer(x) && !is.object(x) && is.null(dim(x))) {
      if (is.null(names(x))) x else unname(x)
    } else .pal_numeric_values(x)
  n <- length(values)
  if (!n) return(list(n = n, placed = NULL, at = numeric(), index = NULL))
  if (n == 1L && is.null(attributes(values))) {
    if (!is.finite(values)) return(list(n = n, placed = FALSE, at = numeric(), index = NULL))
    return(list(n = n, placed = NULL, at = 0.5, index = NULL))
  }
  ends <- if (is.finite(values[[1L]]) && is.finite(values[[n]])) {
    if (n == 2L) {
      as.double(if (values[[1L]] <= values[[2L]]) values else values[2:1])
    } else {
      lo <- min(values)
      if (is.finite(lo)) as.double(c(lo, max(values)))
    }
  }
  placed <- NULL
  if (is.null(ends) || !is.finite(ends[[2L]])) {
    placed <- is.finite(values)
    if (!placed[[1L]] && !placed[[n]] && !any(placed)) {
      return(list(n = n, placed = placed, at = numeric(), index = NULL))
    }
    values <- values[placed]
    if (length(values) == 1L) return(list(n = n, placed = placed, at = 0.5, index = NULL))
    ends <- as.double(c(min(values), max(values)))
  }
  if (ends[[1L]] == ends[[2L]]) {
    # A single midpoint colour recycles across the finite positions.
    return(list(n = n, placed = placed, at = 0.5, index = NULL))
  }
  lookup <- repeat_sizes <- NULL
  long <- length(values) >= 1024L
  decreasing <- long && values[[1L]] > values[[length(values)]] &&
    isFALSE(is.unsorted(-values[seq.int(1L, length(values), length.out = 32L)]))
  ordered_keys <- if (decreasing) -values else values
  span <- ends[[2L]] - ends[[1L]]
  ordered <- long && values[[1L]] != values[[length(values)]] &&
    (!is.integer(values) || span >= length(values) - 1) &&
    isFALSE(is.unsorted(ordered_keys, strictly = TRUE))
  # At most 256 keys guarantee repetition in the 1024-value sample.
  compact <- long && is.integer(values) && span <= 255L
  if (!ordered && (compact || .pal_use_unique(values))) {
    runs <- if (long && values[[1L]] != values[[length(values)]] &&
                isFALSE(is.unsorted(ordered_keys)) &&
                "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
      getExportedValue("vctrs", "vec_run_sizes")(values)
    }
    if (length(runs)) {
      if (length(runs) < length(values) / 2) {
        at_run <- if (is.integer(values)) cumsum(runs) else
          c(1L, 1L + cumsum(runs[-length(runs)]))
        values <- values[at_run]
        repeat_sizes <- runs
      }
    } else if (compact && span == 1 && is.null(attributes(values))) {
      lower_first <- values[[1L]] == ends[[1L]]
      lookup <- if (lower_first) {
        origin <- as.integer(ends[[1L]])
        if (origin == 1L) values else if (origin > -.Machine$integer.max) {
          values - (origin - 1L)
        } else values - origin + 1L
      } else if (ends[[2L]] < .Machine$integer.max) {
        (as.integer(ends[[2L]]) + 1L) - values
      } else as.integer(ends[[2L]]) - values + 1L
      values <- as.integer(if (lower_first) ends else ends[2:1])
    } else if (compact) {
      slots <- as.integer(span) + 1L
      origin <- as.integer(ends[[1L]])
      bins <- if (origin == 1L) values else if (origin > -.Machine$integer.max) {
        values - (origin - 1L)
      } else values - origin + 1L
      first <- if (bins[[1L]] == 1L && bins[[slots]] == slots &&
                   identical(bins[seq_len(slots)], seq_len(slots))) {
        seq_len(slots)
      } else if (bins[[1L]] == slots && bins[[slots]] == 1L &&
                 identical(bins[seq_len(slots)], seq.int(slots, 1L))) {
        seq_len(slots)
      } else which(!duplicated(bins, nmax = slots + 1L))
      keys <- bins[first]
      lookup <- if (is.null(attributes(bins)) && identical(keys, seq_along(keys))) bins else {
        positions <- integer(slots)
        positions[keys] <- seq_along(keys)
        positions[bins]
      }
      values <- if (origin == 1L) keys else values[first]
    } else {
      ids <- vctrs::vec_group_id(values)
      n_keys <- attr(ids, "n")
      if (n_keys < length(values) / 2) {
        values <- if (ids[[n_keys]] == n_keys) values[seq_len(n_keys)] else
          if (n_keys == 2L) {
            second <- if (is.integer(values) && ids[[length(ids)]] == 2L) length(ids) else match(2L, ids)
            values[c(1L, second)]
          } else
            values[!duplicated(ids, nmax = n_keys)]
        lookup <- as.integer(ids)
      }
    }
  }
  unit_range <- ends[[1L]] == 0 && ends[[2L]] == 1
  at <- if (unit_range) {
    if (is.double(values) && is.null(attributes(values))) values else as.double(values)
  } else if (!is.finite(span)) {
    # Halving finite endpoints keeps their span representable.
    (values / 2 - ends[[1L]] / 2) / (ends[[2L]] / 2 - ends[[1L]] / 2)
  } else if (identical(ends[[1L]], 0, num.eq = FALSE)) {
    values / span
  } else if (span == 1) {
    values - ends[[1L]]
  } else {
    (values - ends[[1L]]) / span
  }
  if (reverse) at <- 1 - at
  index <- NULL
  unchanged <- unit_range && !reverse
  # Distinct integer keys stay distinct when scaled over the integer range.
  distinct_positions <- unchanged || is.integer(values) ||
    (ordered && decreasing == reverse && length(at) <= 16384L &&
       isFALSE(is.unsorted(at, strictly = TRUE)))
  if (length(repeat_sizes)) {
    if (length(at) == 2L || is.integer(values) || unchanged ||
        (decreasing == reverse && isFALSE(is.unsorted(at, strictly = TRUE))) ||
        !anyDuplicated(at)) {
      return(list(n = n, placed = placed, at = at, index = NULL, repeats = repeat_sizes))
    }
    unique_at <- unique(at)
    return(list(n = n, placed = placed, at = unique_at, index = match(at, unique_at),
                repeats = repeat_sizes))
  }
  if (!is.null(lookup) && (unchanged || is.integer(values) || length(at) == 2L || !anyDuplicated(at))) {
    index <- lookup
  } else if (!is.null(lookup) || (!distinct_positions && .pal_use_unique(at))) {
    unique_at <- unique(at)
    if (!is.null(lookup) || length(unique_at) < length(at) / 2) {
      index <- match(at, unique_at)
      if (!is.null(lookup)) index <- index[lookup]
      at <- unique_at
    }
  }
  list(n = n, placed = placed, at = at, index = index)
}

#' @keywords internal
#' @noRd
.pal_apply_positions <- function(cols, mapping, alpha, size = mapping$n) {
  n <- mapping$n
  if (!length(mapping$at)) return(rep(NA_character_, n))
  if (length(cols) == 1L) {
    colours <- .pal_ramp(cols, if (length(mapping$at) == 1L) mapping$at else mapping$at[1L], alpha, size)
  } else {
    colours <- .pal_ramp(cols, mapping$at, alpha, size)
    if (!is.null(mapping$index)) colours <- colours[mapping$index]
    if (!is.null(mapping$repeats)) colours <- rep.int(colours, mapping$repeats)
  }
  if (is.null(mapping$placed)) return(if (length(colours) == n) colours else rep_len(colours, n))
  out <- rep(NA_character_, n)
  out[mapping$placed] <- colours
  out
}

# The n / x / reverse / alpha handling of `pal_get()`, split out so a list of
# palettes can be mapped over one element at a time.
#' @keywords internal
#' @noRd
.pal_apply <- function(cols, n = NULL, x = NULL, reverse = FALSE, alpha = 1,
                       discrete_levels = NULL) {
  if (!is.null(x) && is.numeric(x)) {
    if (length(cols) == 1L) {
      return(.pal_apply_positions(cols, .pal_constant_positions(x), alpha))
    }
    return(.pal_apply_positions(cols, .pal_numeric_positions(x, reverse), alpha))
  }
  ramp <- function(k) {
    if (length(cols) == 1L) {
      return(rep.int(.pal_ramp(cols, 0, alpha, size = k), k))
    }
    .pal_ramp(cols, seq.int(0, 1, length.out = k), alpha)
  }

  # --- Map to x (discrete) ---
  if (!is.null(x)) {
    lvs <- discrete_levels %||% .pal_discrete_levels(x)
    n_lvs <- length(lvs)
    if (n_lvs <= length(cols)) {
      stops <- if (n_lvs == length(cols) && !is.object(cols)) cols else cols[seq_len(n_lvs)]
      out <- stats::setNames(stops, lvs)
    } else {
      out <- stats::setNames(ramp(n_lvs), lvs)
      alpha <- 1
    }
  } else if (!is.null(n)) {
    # --- Return n colours ---
    if (n <= length(cols)) {
      out <- if (n == length(cols) && !is.object(cols)) cols else cols[seq_len(n)]
    } else {
      out <- ramp(n)
      alpha <- 1
    }
  } else {
    out <- cols
  }

  if (reverse && (is.object(out) || length(out) > 1L)) {
    if (!is.null(names(out)) && (!is.null(x) || is.object(out) || alpha < 1)) {
      out <- stats::setNames(rev(out), names(out))
    } else {
      out <- rev(out)
    }
  }
  nms <- if (!is.null(x)) names(out)

  # Alpha
  if (alpha < 1) {
    input <- keys <- sizes <- NULL
    if (is.character(out) && !is.object(out) && is.null(dim(out)) && length(out) > 1024L &&
        identical(out[[1L]], out[[length(out)]]) && identical(out[[1L]], out[[length(out) %/% 2L]]) &&
        grepl("^[ -~]+$", out[[1L]], useBytes = TRUE) && isTRUE(all(out == out[[1L]]))) {
      input <- out
      out <- keys <- out[[1L]]
    } else if (is.character(out) && !is.object(out) && is.null(dim(out)) && length(out) > 1024L) {
      probe <- seq.int(1L, length(out) - 1L, length.out = 32L)
      if (sum(out[probe] == out[probe + 1L], na.rm = TRUE) >= 24L &&
          "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
        runs <- getExportedValue("vctrs", "vec_run_sizes")(out)
        if (length(runs) < length(out) / 4L) {
          stops <- if (length(runs) == 1L) out[1L] else out[cumsum(runs) - runs + 1L]
          if (!any(Encoding(stops) == "bytes")) {
            sizes <- runs
            input <- stops
            keys <- if (length(stops) <= 2L) unname(stops) else unique(stops)
            out <- keys
          }
        }
      }
    }
    if (is.null(keys) && !is.object(out) && length(out) > 1024L && .pal_use_unique(out)) {
      first <- out[[1L]]
      distinct <- if (is.character(out) && !is.na(first) && Encoding(first) != "bytes" &&
                      identical(first, out[[length(out)]]) && identical(first, out[[length(out) %/% 2L]]) &&
                      isTRUE(all(out == first))) {
        first
      } else unique(out)
      if (length(distinct) < length(out) / 2) {
        input <- out
        keys <- distinct
        out <- keys
      }
    }
    # Unlike col2rgb(), farver interprets the literal "NA" as a missing value.
    if ("NA" %in% out) {
      if (is.character(out) && !is.object(out)) out[out == "NA"] <- "#FFFFFF00" else
        out[out %in% "NA"] <- "#FFFFFF00"
    }
    # Use vector-sized encoding when deduplication leaves a single colour.
    if (!is.null(keys) && length(keys) == 1L) out <- rep.int(out, 2L)
    out <- ggplot2::alpha(out, alpha)
    if (!is.null(keys)) {
      out <- if (!is.null(sizes)) {
        ordered <- length(keys) == length(input)
        mapped <- if (!ordered) out[match(input, keys)] else
          if (length(keys) == 1L) out[[1L]] else out
        rep.int(mapped, sizes)
      } else if (length(keys) == 1L) {
        rep.int(out[[1L]], length(input))
      } else out[match(input, keys)]
    }
  }

  if (is.character(out) && all(names(attributes(out)) %in% "names")) {
    if (!identical(names(out), nms)) names(out) <- nms
    return(out)
  }
  stats::setNames(as.character(out), nms)
}

.pal_discrete_levels <- function(x) {
  ordinary_text <- is.character(x) && !is.object(x)
  if (is.logical(x) && !is.object(x) && is.null(dim(x)) && length(x)) {
    first <- x[[1L]]
    if (is.na(first)) {
      if (length(x) == 1L) return(character())
      first <- if (!is.na(x[[2L]])) x[[2L]] else x[[which.min(is.na(x))]]
      if (is.na(first)) return(character())
    }
    opposite <- isTRUE(first != x[[length(x)]]) || (length(x) > 1L && isTRUE(first != x[[2L]])) ||
      (length(x) >= 1024L && isTRUE(first != x[[length(x) %/% 2L]])) ||
      if (first) !all(x, na.rm = TRUE) else any(x, na.rm = TRUE)
    return(as.character(if (opposite) c(first, !first) else first))
  }
  values <- if (is.factor(x)) levels(x) else if (ordinary_text && is.null(dim(x))) {
    n <- length(x)
    if (n <= 1L) return(if (!n || is.na(x[[1L]])) character() else x[[1L]])
    first <- x[[1L]]
    if (n == 2L && is.null(dim(x)) && !is.na(first) && !is.na(x[[2L]]) && !identical(first, x[[2L]])) {
      return(as.character(x))
    }
    if (!is.na(first) && !is.na(x[[n]]) && !identical(first, x[[n]]) &&
        isFALSE(is.unsorted(x, strictly = TRUE))) {
      return(if (is.null(names(x))) x else unname(x))
    }
    if (n >= 1024L) {
      if (!is.na(first) && Encoding(first) != "bytes" && identical(first, x[[n]]) &&
          identical(first, x[[n %/% 2L]]) && isTRUE(all(x == first))) return(first)
      if (is.na(first) && is.na(x[[n]]) && is.na(x[[n %/% 2L]]) && all(is.na(x))) return(character())
      at <- seq.int(1L, n - 1L, length.out = 32L)
      if (sum(x[at] == x[at + 1L], na.rm = TRUE) >= 24L &&
          "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
        sizes <- getExportedValue("vctrs", "vec_run_sizes")(x)
        if (length(sizes) < n / 4L) {
          keys <- x[c(1L, 1L + cumsum(sizes[-length(sizes)]))]
          if (!any(Encoding(keys) == "bytes")) {
            if (anyNA(keys)) keys <- keys[!is.na(keys)]
            if (length(keys) <= 1L || length(sizes) == 2L ||
                isFALSE(is.unsorted(keys, strictly = TRUE))) return(as.character(keys))
            return(unique(keys))
          }
        }
      }
    }
    unique(x)
  } else if (!is.object(x) && is.numeric(x) && !is.complex(x) && is.null(dim(x)) &&
             ((length(x) < 2L || isTRUE(x[[1L]] < x[[length(x)]])) &&
                isFALSE(is.unsorted(x, strictly = TRUE)) ||
              (length(x) >= 1024L && isTRUE(x[[1L]] > x[[length(x)]]) &&
               isFALSE(is.unsorted(-x[seq.int(1L, length(x), length.out = 32L)], strictly = TRUE)) &&
               isFALSE(is.unsorted(-x, strictly = TRUE))))) {
    x
  } else {
    n <- length(x)
    sizes <- if (n >= 1024L && !is.object(x) && is.numeric(x) &&
                 !is.complex(x) && is.null(dim(x))) {
      if (isTRUE(x[[1L]] == x[[n]]) && isTRUE(x[[1L]] == x[[n %/% 2L]]) &&
          isTRUE(min(x) == max(x))) return(as.character(x[[1L]]))
      at <- seq.int(1L, n - 1L, length.out = 32L)
      if (sum(x[at] == x[at + 1L], na.rm = TRUE) >= 24L && isFALSE(is.unsorted(x)) &&
          "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
        getExportedValue("vctrs", "vec_run_sizes")(x)
      }
    }
    if (length(sizes)) x[if (is.integer(x)) cumsum(sizes) else cumsum(sizes) - sizes + 1L] else
      unique(if (!is.object(x) && !anyNA(x)) x else x[!is.na(x)])
  }
  if (is.object(values) || anyNA(values)) values <- values[!is.na(values)]
  if (ordinary_text) return(if (is.null(names(values)) && is.null(dimnames(values))) values else unname(values))
  labels <- if (is.character(values) && !is.object(values)) unname(values) else as.character(values)
  if (length(labels) > 1L && !(is.integer(values) && !is.object(values)) &&
      (if (length(labels) == 2L) identical(labels[[1L]], labels[[2L]]) else anyDuplicated(labels))) {
    cli::cli_abort(c(
      "Distinct values of {.arg x} produce the same discrete colour name.",
      "i" = "Convert {.arg x} to explicit unique labels before mapping."
    ))
  }
  labels
}

# Bounded, spread-out probes avoid a full hash pass for sparse repetitions.
#' @keywords internal
#' @noRd
.pal_use_unique <- function(values) {
  n <- length(values)
  if (n <= 2L) return(FALSE)
  if (n > 6L && is.logical(values) && !is.object(values) && is.null(dim(values))) return(TRUE)
  probe <- if (n <= 1024L) values else {
    values[round(seq.int(1, n, length.out = 1024L))]
  }
  if ((is.integer(probe) || is.double(probe)) && !is.object(probe) && is.null(dim(probe)) &&
      isTRUE(probe[[1L]] < probe[[length(probe)]]) &&
      isFALSE(is.unsorted(probe, strictly = TRUE))) return(FALSE)
  if (is.integer(probe) && !is.object(probe) && is.null(dim(probe)) &&
      isTRUE(probe[[1L]] > probe[[length(probe)]]) &&
      isFALSE(is.unsorted(-probe, strictly = TRUE))) return(FALSE)
  if (length(probe) >= 128L && is.integer(probe) && !is.object(probe) && is.null(dim(probe)) &&
      isTRUE((as.double(max(probe)) - min(probe) + 1) * 2 < length(probe))) return(TRUE)
  unique_probe <- unique(probe)
  if (length(unique_probe) * 2L < length(probe)) return(TRUE)
  if (n <= 1024L || length(probe) - length(unique_probe) < 8L) return(FALSE)

  # A few common values alone do not justify a larger probe.
  repeated <- tabulate(match(probe, unique_probe), nbins = length(unique_probe)) > 1L
  if (sum(repeated) < 8L) return(FALSE)
  probe <- if (n <= 16384L) values else {
    values[round(seq.int(1, n, length.out = 16384L))]
  }
  if (is.integer(probe) && !is.object(probe) && is.null(dim(probe))) {
    width <- as.double(max(probe)) - min(probe) + 1
    if (isTRUE(width * 2 < length(probe))) return(TRUE)
  }
  length(unique(probe)) * 2L < length(probe)
}

# `.pal_apply()` keeps names only for a discrete `x` and drops attributes, both
# of which a display function still needs: the names label a vector such as `pal_paraSC`,
# and the "type" attribute fills the Type column.
#' @keywords internal
#' @noRd
.pal_resize <- function(cols, n, total = n) {
  if (n == length(cols) && total == n && is.character(cols) && !is.object(cols) &&
      (is.null(attributes(cols)) || all(names(attributes(cols)) %in% c("names", "type")))) return(cols)
  continuous <- isTRUE(attr(cols, "type") %in%
    c("continuous", "seq", "div", "sequential", "diverging", "divergingx"))
  if (n > 1L && length(cols) == 1L && total > 1L) {
    out <- rep.int(.pal_ramp(cols, 0, alpha = 1, size = n), n)
  } else if (continuous && total > length(cols)) {
    at <- if (n == 1L) 0.5 else seq.int(0, 1, length.out = n)
    out <- .pal_ramp(cols, at, alpha = 1)
  } else if (n == length(cols) && total == n && !is.object(cols)) {
    out <- stats::setNames(as.character(cols), names(cols))
  } else if (total <= length(cols)) {
    indices <- if (continuous) {
      if (n == 1L) ceiling(length(cols) / 2) else round(seq.int(1, length(cols), length.out = n))
    } else seq_len(n)
    selected <- cols[indices]
    if (is.character(selected) && !is.object(selected) && all(names(attributes(selected)) %in% "names") &&
        !is.object(cols)) {
      out <- selected
    } else {
      out <- as.character(selected)
      if (is.object(cols) || !is.null(names(cols))) names(out) <- names(cols)[indices]
    }
  } else {
    # Evaluate only the displayed prefix of the originally requested ramp.
    at <- (if (n > 0L) seq.int(0L, n - 1L) else integer()) * (1 / (total - 1))
    if (n == total) at[n] <- 1
    out <- .pal_ramp(cols, at, alpha = 1)
  }
  attr(out, "type") <- attr(cols, "type")
  out
}

.pal_preview_indices <- function(n, max_colors, continuous) {
  shown <- min(n, max_colors)
  if (!continuous || shown == n) return(seq_len(shown))
  if (shown == 1L) ceiling(n / 2) else round(seq.int(1, n, length.out = shown))
}

# Evaluate the same HCL trajectories as grDevices::hcl.colors() at selected rows.
.pal_hcl_preview <- function(n, palette, index, parameters) {
  type <- as.character(parameters[palette, "type"])
  p <- unlist(parameters[palette, -1L, drop = TRUE])
  if (type == "qualitative" || type == "sequential") {
    i <- 1 + (index - 1) * (-1 / (n - 1))
    i[index == n] <- 0
  }
  if (type == "qualitative") {
    last <- p[["h2"]]
    if (is.na(last)) last <- p[["h1"]] + 360 * (n - 1L) / n
    return(grDevices::hcl(h = last - (last - p[["h1"]]) * i,
                          c = p[["c1"]], l = p[["l1"]], alpha = NULL))
  }
  if (is.na(p[["p2"]])) p[["p2"]] <- p[["p1"]]
  if (is.na(p[["p4"]])) p[["p4"]] <- p[["p2"]]
  if (type == "sequential") {
    h1 <- p[["h1"]]
    h2 <- if (is.na(p[["h2"]])) h1 else p[["h2"]]
    c1 <- p[["c1"]]
    c2 <- if (is.na(p[["c2"]])) 0 else p[["c2"]]
    l1 <- p[["l1"]]
    power_c <- p[["p1"]]
    power_l <- p[["p2"]]
    peak <- p[["cmax1"]]
  } else {
    right <- index > n %/% 2
    i <- 1 + ifelse(right, n - index, index - 1) * (-2 / (n - 1))
    extended <- type == "divergingx"
    h1 <- ifelse(right, p[[if (extended) "h3" else "h2"]], p[["h1"]])
    h2 <- if (extended && !is.na(p[["h2"]])) p[["h2"]] else h1
    c1 <- if (extended) ifelse(right, p[["c3"]], p[["c1"]]) else p[["c1"]]
    c2 <- if (extended) p[["c2"]] else 0
    l1 <- if (extended) ifelse(right, p[["l3"]], p[["l1"]]) else p[["l1"]]
    power_c <- if (extended) ifelse(right, p[["p3"]], p[["p1"]]) else p[["p1"]]
    power_l <- if (extended) ifelse(right, p[["p4"]], p[["p2"]]) else p[["p2"]]
    peak <- if (extended) ifelse(right, p[["cmax2"]], p[["cmax1"]]) else p[["cmax1"]]
  }
  fraction <- i^power_c
  cross <- rep_len(1 / (1 + abs(peak - c1) / abs(peak - c2)), length(i))
  chroma <- ifelse(is.na(cross) | cross <= 0 | cross >= 1,
    c2 - (c2 - c1) * fraction,
    ifelse(fraction <= cross, c2 - (c2 - peak) * fraction / cross,
           peak - (peak - c1) * abs((fraction - cross) / (1 - cross))))
  lightness_fraction <- if (identical(power_l, power_c)) fraction else i^power_l
  grDevices::hcl(h = h2 - (h2 - h1) * i, c = chroma,
                 l = p[["l2"]] - (p[["l2"]] - l1) * lightness_fraction, alpha = NULL)
}

.pal_viridis_preview <- function(n, palette, index, alpha, begin, end, direction) {
  option_codes <- c(magma = "A", inferno = "B", plasma = "C", viridis = "D",
               cividis = "E", rocket = "F", mako = "G", turbo = "H")
  map <- viridisLite::viridis.map
  rows <- which(map$opt == option_codes[[palette]])
  knots <- grDevices::rgb(map$R[rows], map$G[rows], map$B[rows])
  ramp <- grDevices::colorRamp(knots, space = "Lab", interpolate = "spline")
  from <- if (direction == 1) begin else end
  to <- if (direction == 1) end else begin
  constant <- from == to
  at <- if (constant) from else {
    positions <- from + (index - 1) * ((to - from) / (n - 1))
    positions[index == 1] <- from
    positions[index == n] <- to
    positions
  }
  rgb <- ramp(at) / 255
  colours <- grDevices::rgb(rgb[, 1L], rgb[, 2L], rgb[, 3L], alpha = alpha)
  if (constant) rep.int(colours, length(index)) else colours
}

# Keep returned plot environments separate from the original palette input.
.pal_show_gg <- function(pals) {
  force(pals)
  counts <- lengths(pals)
  plot_data <- data.frame(
    palette = structure(rep.int(if (length(pals)) seq.int(length(pals), 1L) else integer(), counts),
                        levels = rev(names(pals)), class = "factor"),
    color = as.character(unlist(pals, use.names = FALSE)),
    x = sequence(counts),
    stringsAsFactors = FALSE
  )

  ggplot2::ggplot(plot_data, ggplot2::aes(
    x = .data[["x"]], y = .data[["palette"]], fill = I(.data[["color"]]))) +
    ggplot2::geom_tile(width = 1, height = 0.8, colour = "grey80", linewidth = 0.3) +
    ggplot2::scale_x_continuous(expand = ggplot2::expansion(mult = 0)) +
    ggplot2::labs(x = NULL, y = NULL, title = sprintf("%d palettes", length(pals))) +
    ggplot2::theme_minimal(base_size = 10) +
    ggplot2::theme(
      axis.text.x = ggplot2::element_blank(),
      axis.ticks = ggplot2::element_blank(),
      panel.grid = ggplot2::element_blank(),
      plot.title = ggplot2::element_text(hjust = 0.5, size = 12)
    )
}

# Keep the callbacks outside the table's environment for serialization.
.pal_preview_formats <- local({
  hex <- function(x) {
    colours <- regmatches(x, gregexpr("(?<=background:)#[A-Fa-f0-9]+", x, perl = TRUE))
    vapply(colours, paste, character(1), collapse = " ", USE.NAMES = FALSE)
  }
  list(html = identity,
       latex = function(x) gsub("#", "\\#", hex(x), fixed = TRUE),
       rtf = hex, word = hex, default = hex)
}, envir = new.env(parent = baseenv()))

.pal_format_preview <- function(data) {
  gt::fmt(data, columns = "preview", fns = .pal_preview_formats)
}

# Let LaTeX break compound names while gt handles escaping in other formats.
.pal_name_formats <- local(list(
  latex = function(x) {
    parts <- strsplit(x, "(?<=[_.-])|(?<=[a-z])(?=[A-Z])", perl = TRUE)
    sizes <- lengths(parts)
    result <- character(length(parts))
    single <- which(sizes == 1L)
    if (length(single)) {
      escaped <- gt::escape_latex(unlist(parts[single], use.names = FALSE))
      if (anyNA(escaped)) escaped[is.na(escaped)] <- "NA"
      result[single] <- escaped
    }
    multiple <- which(sizes > 1L)
    result[multiple] <- vapply(parts[multiple], function(word) {
      paste(gt::escape_latex(word), collapse = "\\allowbreak{}")
    }, character(1), USE.NAMES = FALSE)
    result
  },
  default = function(x) rep(NA_character_, length(x))
), envir = new.env(parent = baseenv()))

# Keep internal format markers beyond the precision emitted by gt::pct().
.pal_gt_widths <- function(tbl, latex_widths, html_widths = NULL) {
  suffix <- paste0(".", strrep("0", 30), seq_along(latex_widths), "%")
  widths <- paste0(latex_widths, suffix)
  table_marker <- paste0("100", suffix[[1L]])
  rules <- Map(function(column, width) {
    stats::as.formula(bquote(.(as.name(column)) ~ .(width)))
  }, names(latex_widths), widths)
  tbl <- gt::tab_options(tbl, table.width = table_marker)
  tbl <- gt::cols_width(tbl, .list = rules)
  table_width <- if (is.null(html_widths)) "auto" else "max-content"
  column_widths <- if (is.null(html_widths)) "auto" else paste0(html_widths, "px")
  # gt supplies a fresh table ID when it compiles the extra HTML styles.
  gt::opt_css(tbl, css = c(
    sprintf('##{$element_id} .gt_table[style*="width:%s;"] {width:%s !important;}', table_marker, table_width),
    sprintf('##{$element_id} col[style="width:%s;"] {width:%s !important;}', widths, column_widths)
  ))
}

# Numeric strings refer to the mutable base palette rather than literal colours.
.pal_are_colors <- function(x) {
  hex <- "\\A#[[:xdigit:]]{6}(?:[[:xdigit:]]{2})?\\z"
  checked_hex <- FALSE
  if (length(x) > 1024L) {
    n <- length(x)
    first <- x[[1L]]
    if (is.character(x) && !is.object(x) && is.null(dim(x)) &&
        all(grepl(hex, x[c(1L, n)], perl = TRUE, useBytes = TRUE))) {
      checked_hex <- TRUE
      repeated <- identical(first, x[[n]]) && identical(first, x[[n %/% 2L]]) &&
        isTRUE(all(x == first))
      if ((repeated || all(grepl(hex, x, perl = TRUE, useBytes = TRUE))) &&
          !any(Encoding(x) == "bytes")) return(TRUE)
    }
    if (is.character(x) && !is.object(x) && identical(first, x[[n]]) &&
        grepl("^[ -~]+$", first, useBytes = TRUE) && isTRUE(all(x == first))) {
      x <- first
    } else if (.pal_use_unique(x)) {
      sizes <- if (is.character(x) && !is.object(x) && is.null(dim(x))) {
        probe <- seq.int(1L, n - 1L, length.out = 32L)
        if (sum(x[probe] == x[probe + 1L], na.rm = TRUE) >= 24L &&
            "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
          getExportedValue("vctrs", "vec_run_sizes")(x)
        }
      }
      if (length(sizes) && length(sizes) < n / 4L) {
        x <- x[cumsum(sizes) - sizes + 1L]
        if (length(sizes) > 2L) x <- unique(x)
      } else x <- unique(x)
    }
  }
  if (anyNA(x) || !all(validEnc(x)) || any(Encoding(x) == "bytes") ||
      any(grepl("^[0-9]", x, useBytes = TRUE))) return(FALSE)
  if (!checked_hex && length(x) > 1024L && is.character(x) && !is.object(x) &&
      all(grepl(hex, x, perl = TRUE, useBytes = TRUE))) {
    return(TRUE)
  }
  tryCatch({
    grDevices::col2rgb(x)
    TRUE
  }, error = function(e) FALSE)
}

# Validate palette storage before list indexing can interpret factors as integers.
.pal_validate_palette <- function(palette, allow_list = FALSE) {
  if (is.null(palette)) return(invisible(NULL))
  plain_vector <- function(x) {
    is.character(x) && !is.object(x) && is.null(dim(x)) &&
      length(x) > 0L && !anyNA(x)
  }
  if (allow_list && is.list(palette) && !is.object(palette) && is.null(dim(palette))) {
    nms <- names(palette)
    previous_vector <- NULL
    valid_vector <- function(x) {
      if (!is.null(previous_vector) && rlang::is_reference(x, previous_vector)) return(TRUE)
      valid <- plain_vector(x)
      if (valid) previous_vector <<- x
      valid
    }
    if (!length(palette) || is.null(nms) || anyNA(nms) ||
        any(!nzchar(nms)) || anyDuplicated(nms) ||
        !(if (length(palette) == 1L) plain_vector(palette[[1L]]) else
          all(vapply(palette, valid_vector, logical(1))))) {
      cli::cli_abort("{.arg palette} lists must be non-empty, uniquely named lists of non-missing character vectors.")
    }
    previous <- NULL
    seen <- list()
    remember <- length(palette) >= 3L
    for (i in seq_along(palette)) {
      entries <- palette[[i]]
      if (!is.null(names(entries))) entries <- unname(entries)
      if (identical(entries, previous) ||
          (length(seen) > 1L && any(vapply(seen, identical, logical(1L), y = entries)))) next
      if (!.pal_are_colors(entries)) {
        cli::cli_abort("Palette {.val {nms[[i]]}} in {.arg palette} contains invalid colours.")
      }
      if (remember && length(seen) < 8L) seen[[length(seen) + 1L]] <- entries
      previous <- entries
    }
  } else if (!plain_vector(palette)) {
    cli::cli_abort("{.arg palette} must be a non-empty, non-missing character vector without a class or dimensions.")
  }
  invisible(NULL)
}

# Validate viewers before source palettes are generated or any output is drawn.
.pal_validate_show <- function(n, max_colors, index, label = TRUE,
                               label_size = 3, ncol = NULL, n_required = FALSE) {
  size_ok <- function(x, nullable = FALSE, unlimited = FALSE) {
    if (is.null(x)) return(nullable)
    is.numeric(x) && !is.complex(x) && !is.object(x) &&
      length(x) == 1L && is.null(dim(x)) && !is.na(x) &&
      ((unlimited && x == Inf) ||
       (is.finite(x) && x >= 1 && x <= .Machine$integer.max && x == floor(x)))
  }
  if (!size_ok(n, nullable = !n_required)) {
    cli::cli_abort("{.arg n} must be a positive whole number in the supported integer range.")
  }
  if (!size_ok(max_colors, unlimited = TRUE)) {
    cli::cli_abort("{.arg max_colors} must be a positive whole number or {.code Inf}.")
  }
  if (!size_ok(ncol, nullable = TRUE)) {
    cli::cli_abort("{.arg ncol} must be a positive whole number or {.code NULL}.")
  }
  if ((!isTRUE(label) && !isFALSE(label)) || !is.null(dim(label))) {
    cli::cli_abort("{.arg label} must be {.code TRUE} or {.code FALSE}.")
  }
  if (!(is.numeric(label_size) && !is.complex(label_size) &&
        !is.object(label_size) && length(label_size) == 1L &&
        is.null(dim(label_size)) && is.finite(label_size) && label_size > 0)) {
    cli::cli_abort("{.arg label_size} must be a single positive finite number.")
  }
  if (!is.null(index) &&
      !(is.numeric(index) && !is.complex(index) && !is.object(index) &&
        is.null(dim(index)) && length(index) > 0L &&
        isTRUE(min(index) >= 1 && max(index) <= .Machine$integer.max) &&
        (is.integer(index) || all(index == floor(index))) &&
        !anyDuplicated(index))) {
    cli::cli_abort("{.arg index} must contain unique positive whole numbers without missing values.")
  }
  invisible(NULL)
}

#' Visualise Palettes or Colour Vectors
#'
#' Display palettes as horizontal colour bars (ggplot) or a
#' gt table with colour swatches. Use \code{output = "gg"} for the Plots
#' pane or \code{output = "gt"} for the Viewer pane.
#'
#' When \code{palette} is a character vector of valid colour specifications
#' (hex codes like \code{"#FF0000"} or named R colours like \code{"red"})
#' rather than palette names, the function automatically switches to
#' \strong{colour vector mode}: it displays the colours directly as tiles
#' (ggplot), a table, or console swatches.
#'
#' @details Catalogue swatches use thin grey outlines in ggplot and HTML output.
#'   The outlines remain visible for fully transparent fills.
#'
#'   In gt catalogue output, long palette names wrap within the name column.
#'   Each swatch exposes its hexadecimal colour value as a hover title and an
#'   accessible label.
#'   LaTeX tables use the available text width and repeat column
#'   headings when the table spans pages in a single-column document. For a
#'   short table in a two-column LaTeX document, turn off both
#'   \code{latex.use_longtable} and \code{latex.header_repeat} on the returned
#'   table with \code{gt::tab_options()}. Adjust the column proportions to
#'   fit the document's column width.
#'
#'   For readable ggplot labels on a small figure, use \code{ncol} to place
#'   a colour vector in several rows. Use \code{pattern} or \code{index} to
#'   limit how many palettes appear in a catalogue plot.
#'
#'   Explicit palette names take precedence over \code{pattern} and
#'   \code{type}. These filters apply when browsing with \code{palette = NULL}.
#'   In colour vector mode, \code{pattern}, \code{type} and \code{index} do
#'   not select colours. Subset the colour vector before calling the function
#'   to select individual colours.
#'
#' @param palette Character vector of palette names (e.g. \code{"lancet"}),
#'   a colour vector (hex codes or named colours), or \code{NULL} to show
#'   all palettes matching \code{pattern}/\code{type}. Named colour vectors
#'   (e.g. \code{pal_paraSC}) use valid names as labels and hex codes for missing
#'   or whitespace-only names when selecting existing colours. When \code{n}
#'   exceeds the vector length, the generated preview uses HEX labels.
#'   Repeated palette names are displayed once, in
#'   first-occurrence order; repeated literal colours are preserved. Factors,
#'   classed vectors, matrices and data frames are not supported.
#' @param n Positive whole number of colours to preview from each palette.
#'   Continuous palettes are sampled evenly across their full range; a single
#'   colour uses the middle of the palette. Discrete palettes and untyped colour
#'   vectors take colours from the front and interpolate when more are requested
#'   than are available. \code{max_colors} caps how many are drawn.
#'   Default \code{NULL} uses the native colour count before the display cap.
#' @param pattern Single non-missing regex string to filter catalogue names
#'   (e.g. \code{"^nord"}). Default \code{NULL} does not filter by name.
#' @param type Catalogue type filter: \code{"all"}, \code{"discrete"}, or
#'   \code{"continuous"}.
#' @param max_colors Positive whole number limiting displayed colours per palette,
#'   or \code{Inf} for no display cap. Default 20.
#' @param index Non-empty vector of unique positive whole-number catalogue
#'   indices after name selection or filtering. Out-of-range indices are
#'   ignored. An empty catalogue selection is an error.
#' @param output Output format: \code{"gt"} (default) for a gt table,
#'   \code{"gg"} for a ggplot, or \code{"console"} for terminal output.
#'   gt colour swatches use HTML. LaTeX, Word, RTF and other non-HTML
#'   tables show HEX text instead. Use \code{output = "gg"} for coloured
#'   figures in PDF or Word documents.
#' @param label Logical. For \code{output = "gg"} in colour vector mode,
#'   whether to show hex/name labels on tiles. Default \code{TRUE}. Does not
#'   change gt tables or console output.
#'   Label contrast is calculated on white. Use a white plot panel when
#'   showing translucent swatches on a dark page.
#' @param label_size Positive finite number. Tile-label text size for
#'   \code{output = "gg"} in colour vector mode. Default 3.
#' @param ncol Positive whole number of columns for \code{output = "gg"} in
#'   colour vector mode. Default \code{NULL} puts every displayed colour on a
#'   single row.
#'
#' @return A ggplot or gt object returned visibly for automatic display.
#'   Console output prints and invisibly returns the displayed data.
#'
#' @examples
#' # Show specific palettes (gt table, default)
#' pal_show(c("lancet", "Paired", "viridis"))
#'
#' # A short table for a two-column LaTeX document
#' tbl <- gt::tab_options(pal_show("Set1", max_colors = 3),
#'                        latex.use_longtable = FALSE, latex.header_repeat = FALSE)
#' gt::cols_width(tbl, palette ~ gt::pct(24), type ~ gt::pct(25),
#'                n_colors ~ gt::pct(16), preview ~ gt::pct(35))
#'
#' # Filter by pattern
#' pal_show(pattern = "^nord")
#' pal_show(pattern = "ggsci")
#' pal_show(pattern = "hcl")
#'
#' # Filter by type
#' pal_show(type = "discrete", index = 1:10)
#' pal_show(type = "continuous", index = 1:10)
#'
#' # Combine filters
#' pal_show(pattern = "Blues", type = "continuous")
#' pal_show(pattern = "^carto", type = "discrete")
#'
#' # Take a fixed number of colours from each palette
#' pal_show(c("Set1", "lancet"), n = 3)
#' pal_show("Set1", n = 12)  # only 9 colours, so interpolated
#'
#' # ggplot output (colour bars in Plots pane)
#' pal_show(c("lancet", "ditto", "polychrome", "igv"), output = "gg")
#' pal_show(pattern = "^viridis|^magma|^plasma", output = "gg")
#' pal_show(type = "continuous", index = 1:10, output = "gg")
#'
#' # --- Colour vector mode ---
#' # Show a named colour vector (e.g. pal_paraSC)
#' pal_show(pal_paraSC)
#' pal_show(pal_paraSC, n = 6)
#' pal_show(pal_paraSC, ncol = 3, output = "gg")
#'
#' # Show any colour vector
#' pal_show(c("#FF0000", "#00FF00", "#0000FF"))
#' pal_show(rainbow(12), ncol = 4, output = "gg")
#'
#' # Give translucent swatches a white panel on a dark page
#' pal_show(c(Clear = "transparent", Half = "#33669980"), output = "gg") +
#'   ggplot2::theme(panel.background = ggplot2::element_rect(
#'     fill = "white", colour = NA))
#'
#' # Without labels
#' pal_show(pal_lancet, label = FALSE, output = "gg")
#'
#' # Browse all palettes from a source
#' pal_show(pattern = "^dichromat")
#' pal_show(pattern = "^pals")
#'
#' @export
#' @family colour palettes
pal_show <- function(palette = NULL, n = NULL, pattern = NULL,
                     type = c("all", "discrete", "continuous"),
                     max_colors = 20, index = NULL,
                     output = c("gt", "gg", "console"),
                     label = TRUE, label_size = 3, ncol = NULL) {
  type <- match.arg(type)
  output <- match.arg(output)
  .pal_validate_show(n, max_colors, index, label, label_size, ncol)
  .pal_validate_palette(palette, allow_list = TRUE)

  # --- Detect colour vector mode ---
  # If palette is a character vector and looks like colours (not palette
  # names), switch to colour vector display mode.
  if (!is.null(palette) && is.character(palette) && length(palette) > 0) {
    is_color_vec <- .is_color_vector(palette)
    if (is_color_vec) {
      return(.pal_show_colors(palette, label = label,
                              label_size = label_size, ncol = ncol,
                              output = output, max_colors = max_colors, n = n))
    }
  }

  # A named list is accepted internally by the source-specific wrappers below.
  if (!is.null(palette) && is.list(palette)) {
    pals <- palette
    palette <- NULL
  } else {
    # Explicit namespace lookup (LazyData not auto-loaded under `::`).
    pals <- getExportedValue("UtilsR", "palette_list")
  }

  # --- Filter palettes ---
  if (!is.null(palette)) {
    positions <- match(palette, names(pals), nomatch = 0L)
    valid <- unique(positions[positions > 0L])
    if (length(valid) == 0) cli::cli_abort("No matching palettes found.")
    if (any(positions == 0L)) {
      unknown <- setdiff(palette, names(pals))
      cli::cli_warn("Skipping palette{?s} not in the registry: {.val {unknown}}.")
    }
    pals <- pals[valid]
  } else {
    if (!is.null(pattern)) {
      pals <- pals[.pal_match_pattern(pattern, names(pals))]
    }
    if (type != "all") {
      pals <- pals[vapply(pals, function(x) identical(attr(x, "type"), type), logical(1))]
    }
  }
  if (length(pals) == 0) cli::cli_abort("No palettes matched the filters.")

  # Apply index
  if (!is.null(index)) {
    keep <- index[index >= 1 & index <= length(pals)]
    if (length(keep) == 0) {
      cli::cli_abort(c(
        "{.arg index} selected no palettes.",
        "i" = "Only {length(pals)} palette{?s} matched the filters."
      ))
    }
    pals <- pals[keep]
  }

  # Generate only the drawn colours, retaining the requested total for labels.
  requested_total <- attr(pals, "n_total", exact = TRUE)
  n_total <- lengths(pals)
  if (!is.null(n)) n_total[] <- n
  pals <- Map(.pal_resize, pals, pmin(n_total, max_colors), n_total)
  if (is.null(n) && !is.null(requested_total)) n_total[] <- requested_total
  n_shown <- lengths(pals)
  n_label <- stats::setNames(as.character(n_total), names(n_shown))
  truncated <- which(n_shown < n_total)
  if (length(truncated)) {
    n_label[truncated] <- sprintf("%d / %d", n_shown[truncated], n_total[truncated])
  }

  # --- Console output ---
  if (output == "console") {
    width <- min(console_width(), 80L)
    for (nm in names(pals)) {
      tp <- attr(pals[[nm]], "type") %||% "?"
      cat("\n")
      .pal_print_heading(nm, n_label[[nm]], tp, width)
      show_color(pals[[nm]])
    }
    return(invisible(pals))
  }

  # --- ggplot output ---
  if (output == "gg") {
    return(.pal_show_gg(pals))
  }

  # --- gt table output ---
  # Each swatch is a fixed 20px block, so the Colours column only has to be as
  # wide as the longest palette actually drawn (plus the 2 x 5px gt cell
  # padding), floored so the column label still fits.
  swatch_px <- 20
  preview_px <- max(swatch_px * max(n_shown) + 10, 90)
  html_widths <- c(palette = 180, type = 80, n_colors = 70, preview = preview_px)
  swatch <- paste0('<span role="img" title="%s" aria-label="%s" ',
                  'style="display:inline-block;width:%dpx;',
                  'background:%s;color:%s;box-shadow:inset 0 0 0 1px #CCCCCC;">&nbsp;</span>')

  tbl_data <- data.frame(
    palette = names(pals),
    type = vapply(pals, function(x) attr(x, "type") %||% "?", character(1)),
    n_colors = n_label,
    preview = vapply(pals, function(cols) {
      hex <- .pal_hex(cols)
      paste(sprintf(swatch, hex, hex, swatch_px, hex, hex), collapse = "")
    }, character(1)),
    stringsAsFactors = FALSE
  )

  tbl <- gt::gt(tbl_data) %>%
    gt::cols_label(
      palette = "Palette",
      type = "Type",
      n_colors = "N",
      preview = "Colours"
    ) %>%
    .pal_format_preview() %>%
    gt::fmt(columns = "palette", fns = .pal_name_formats) %>%
    gt::tab_header(
      title = gt::md(sprintf("**%d Palettes**", length(pals)))
    ) %>%
    gt::tab_style(
      style = gt::cell_text(weight = "bold"),
      locations = gt::cells_column_labels()
    ) %>%
    gt::tab_style(
      style = gt::cell_fill(color = "#E8F4FD"),
      locations = gt::cells_column_labels()
    ) %>%
    gt::tab_style(
      style = gt::css("overflow-wrap" = "anywhere"),
      locations = gt::cells_body(columns = c("palette", "n_colors"))
    ) %>%
    gt::tab_options(
      table.font.size = gt::px(13),
      data_row.padding = gt::px(4),
      column_labels.padding = gt::px(6),
      latex.use_longtable = TRUE,
      latex.header_repeat = TRUE
    )

  .pal_gt_widths(tbl, c(palette = 28, type = 18, n_colors = 18, preview = 36),
                 html_widths)
}

#' Visualise RColorBrewer Palettes
#'
#' Display palettes generated by \code{RColorBrewer::brewer.pal()} using the
#' same ggplot or gt layout as \code{\link{pal_show}()}.
#'
#' @details Explicit \code{palette} names take precedence over \code{pattern}
#'   and \code{type} (where available). These filters are applied only when
#'   \code{palette = NULL}. Unknown names are reported and skipped when at
#'   least one valid palette remains.
#'
#' @param palette Character vector of RColorBrewer palette names. \code{NULL}
#'   shows all palettes matching \code{type} and \code{pattern}.
#' @param n Number of colours to generate for each palette. \code{NULL} uses
#'   each palette's maximum supported size; other values are clamped to the
#'   supported range, with a minimum of 3. Thus \code{n = 1} still generates
#'   3 colours. A single message reports adjusted sizes.
#' @param type Brewer palette category: \code{"all"}, \code{"qual"},
#'   \code{"seq"}, or \code{"div"}.
#' @param pattern Single non-missing regex string used to filter palette names.
#' @param index Non-empty vector of unique positive whole-number indices after
#'   filtering. Out-of-range values are ignored. An empty selection reports
#'   the argument and matched count before any palettes are drawn.
#' @param max_colors Positive whole number limiting displayed colours per palette,
#'   or \code{Inf} for no display cap. Default 20. Applied after native size
#'   adjustment. With \code{max_colors = 1}, \code{"qual"} palettes show
#'   their first colour; \code{"seq"} and \code{"div"} palettes show the
#'   middle colour of the adjusted native sequence (the lower middle for an
#'   even sequence size).
#' @param output Output format: \code{"gt"} (default) for a gt table,
#'   \code{"gg"} for a ggplot, or \code{"console"} for terminal output.
#'   gt colour swatches use HTML. LaTeX, Word, RTF and other non-HTML
#'   tables show HEX text instead. Use \code{output = "gg"} for coloured
#'   figures in PDF or Word documents.
#'
#' @return A ggplot or gt object returned visibly for automatic display.
#'   Console output prints and invisibly returns the displayed palette list.
#'
#' @examples
#' pal_show_brewer(c("Set1", "Blues"), n = 8, output = "gg")
#' pal_show_brewer(type = "qual", output = "gg")
#'
#' # First qualitative colour versus the lower middle of eight sequential colours
#' pal_show_brewer("Set1", n = 8, max_colors = 1, output = "gg")
#' pal_show_brewer("Blues", n = 8, max_colors = 1, output = "gg")
#'
#' @export
#' @family colour palettes
pal_show_brewer <- function(palette = NULL, n = NULL,
                            type = c("all", "qual", "seq", "div"),
                            pattern = NULL, index = NULL, max_colors = 20,
                            output = c("gt", "gg", "console")) {
  if (!requireNamespace("RColorBrewer", quietly = TRUE)) {
    cli::cli_abort("Package {.pkg RColorBrewer} is required for {.fn pal_show_brewer}.")
  }

  type <- match.arg(type)
  output <- match.arg(output)
  .pal_validate_show(n, max_colors, index)
  .pal_validate_palette(palette)

  info <- RColorBrewer::brewer.pal.info
  pal_names <- rownames(info)
  if (!is.null(palette)) {
    valid <- unique(palette[palette %in% pal_names])
    if (length(valid) == 0L) {
      cli::cli_abort("No matching RColorBrewer palettes found.")
    }
    unknown <- setdiff(palette, pal_names)
    if (length(unknown)) {
      cli::cli_warn("Skipping unknown RColorBrewer palette{?s}: {.val {unknown}}.")
    }
    pal_names <- valid
  } else {
    if (type != "all") {
      pal_names <- pal_names[info[pal_names, "category"] == type]
    }
    if (!is.null(pattern)) {
      pal_names <- pal_names[.pal_match_pattern(pattern, pal_names)]
    }
  }
  if (length(pal_names) == 0L) {
    cli::cli_abort("No RColorBrewer palettes matched the filters.")
  }
  if (!is.null(index)) {
    keep <- index[index <= length(pal_names) & index >= 1]
    if (!length(keep)) {
      cli::cli_abort(c(
        "{.arg index} selected no palettes.",
        "i" = "Only {length(pal_names)} palette{?s} matched the filters."
      ))
    }
    pal_names <- pal_names[keep]
  }

  max_n <- info[pal_names, "maxcolors"]
  n_use <- stats::setNames(
    if (is.null(n)) max_n else pmin(pmax(3L, as.integer(n)), max_n),
    pal_names
  )
  adjusted <- if (is.null(n)) character() else pal_names[n_use != n]
  if (length(adjusted)) {
    sizes <- paste0(adjusted, "=", n_use[adjusted])
    cli::cli_inform("Adjusting {.arg n} = {n} to supported palette sizes: {.val {sizes}}.")
  }
  pals <- lapply(pal_names, function(nm) {
    cols <- RColorBrewer::brewer.pal(n_use[[nm]], nm)
    attr(cols, "type") <- info[nm, "category"]
    cols
  })
  names(pals) <- pal_names

  pal_show(pals, max_colors = max_colors, output = output)
}

#' Visualise Base R HCL Palettes
#'
#' Display palettes generated by \code{grDevices::hcl.colors()} for the
#' palettes listed by \code{grDevices::hcl.pals()}, using the same ggplot or
#' gt layout as \code{\link{pal_show}()}.
#'
#' @details Explicit \code{palette} names take precedence over \code{pattern}
#'   and \code{type} (where available). These filters are applied only when
#'   \code{palette = NULL}. Unknown names are reported and skipped when at
#'   least one valid palette remains.
#'
#' @param palette Character vector of HCL palette names. \code{NULL} shows all
#'   palettes matching \code{type} and \code{pattern}. Matching follows native HCL
#'   rules: case and separators are ignored, unique abbreviations are accepted,
#'   and ambiguous names are rejected. Returned names use canonical spelling.
#' @param n Number of colours in each requested palette. Default 8. With
#'   \code{n = 1}, native HCL rules use the starting colour for qualitative
#'   and sequential palettes, and the central colour for diverging and
#'   divergingx palettes. Capped previews evaluate only the displayed positions
#'   and retain the requested total in the colour-count label.
#' @param type HCL palette category: \code{"all"}, \code{"qualitative"},
#'   \code{"sequential"}, \code{"diverging"}, or \code{"divergingx"}.
#' @param pattern Single non-missing regex string used to filter palette names.
#' @param index Non-empty vector of unique positive whole-number indices after
#'   filtering. Out-of-range values are ignored. An empty selection reports
#'   the argument and matched count before any palettes are drawn.
#' @param max_colors Positive whole number limiting displayed colours per palette,
#'   or \code{Inf} for no display cap. Default 20. With \code{max_colors = 1},
#'   qualitative palettes show the first colour; continuous HCL palettes show
#'   the middle of the \code{n} generated colours (the lower middle for even
#'   \code{n}). This can differ from native \code{n = 1} generation.
#' @param output Output format: \code{"gt"} (default) for a gt table,
#'   \code{"gg"} for a ggplot, or \code{"console"} for terminal output.
#'   gt colour swatches use HTML. LaTeX, Word, RTF and other non-HTML
#'   tables show HEX text instead. Use \code{output = "gg"} for coloured
#'   figures in PDF or Word documents.
#'
#' @return A ggplot or gt object returned visibly for automatic display.
#'   Console output prints and invisibly returns the displayed palette list.
#'
#' @examples
#' pal_show_hcl(c("Dark 3", "Viridis"), n = 8, output = "gg")
#' pal_show_hcl(type = "qualitative", output = "gg")
#'
#' # Native single-colour generation versus a capped preview
#' pal_show_hcl("Viridis", n = 1, output = "gg")
#' pal_show_hcl("Viridis", n = 8, max_colors = 1, output = "gg")
#'
#' @export
#' @family colour palettes
pal_show_hcl <- function(palette = NULL, n = 8,
                         type = c("all", "qualitative", "sequential", "diverging", "divergingx"),
                         pattern = NULL, index = NULL, max_colors = 20,
                         output = c("gt", "gg", "console")) {
  type <- match.arg(type)
  output <- match.arg(output)
  .pal_validate_show(n, max_colors, index, n_required = TRUE)
  .pal_validate_palette(palette)

  hcl_types <- c("qualitative", "sequential", "diverging", "divergingx")
  all_names <- grDevices::hcl.pals()
  type_names <- stats::setNames(
    lapply(hcl_types, grDevices::hcl.pals),
    hcl_types
  )
  type_lookup <- stats::setNames(
    rep(names(type_names), lengths(type_names)),
    unlist(type_names, use.names = FALSE)
  )
  other_names <- setdiff(all_names, names(type_lookup))
  if (length(other_names) > 0L) {
    type_lookup[other_names] <- "other"
  }

  pal_names <- all_names
  if (!is.null(palette)) {
    normalise <- function(x) tolower(gsub("[-_,(). \\\\]", "", x))
    matched <- charmatch(normalise(palette), normalise(pal_names))
    if (any(matched == 0L, na.rm = TRUE)) {
      ambiguous <- unique(palette[which(matched == 0L)])
      cli::cli_abort("{.arg palette} contains ambiguous HCL names: {.val {ambiguous}}.")
    }
    valid <- unique(pal_names[matched[!is.na(matched)]])
    if (length(valid) == 0L) {
      cli::cli_abort("No matching HCL palettes found.")
    }
    unknown <- unique(palette[is.na(matched)])
    if (length(unknown)) {
      cli::cli_warn("Skipping unknown HCL palette{?s}: {.val {unknown}}.")
    }
    pal_names <- valid
  } else {
    if (type != "all") {
      pal_names <- type_names[[type]]
    }
    if (!is.null(pattern)) {
      pal_names <- pal_names[.pal_match_pattern(pattern, pal_names)]
    }
  }
  if (length(pal_names) == 0L) {
    cli::cli_abort("No HCL palettes matched the filters.")
  }
  if (!is.null(index)) {
    keep <- index[index <= length(pal_names) & index >= 1]
    if (!length(keep)) {
      cli::cli_abort(c(
        "{.arg index} selected no palettes.",
        "i" = "Only {length(pal_names)} palette{?s} matched the filters."
      ))
    }
    pal_names <- pal_names[keep]
  }

  parameters <- if (n > max_colors) {
    utils::getFromNamespace(".hcl_colors_parameters", "grDevices")
  }
  pals <- lapply(pal_names, function(nm) {
    cols <- if (n > max_colors) {
      index <- .pal_preview_indices(n, max_colors, type_lookup[[nm]] != "qualitative")
      .pal_hcl_preview(n, nm, index, parameters)
    } else grDevices::hcl.colors(as.integer(n), palette = nm)
    attr(cols, "type") <- unname(type_lookup[[nm]])
    cols
  })
  names(pals) <- pal_names
  attr(pals, "n_total") <- n

  pal_show(pals, max_colors = max_colors, output = output)
}

#' Visualise ggsci Palettes
#'
#' Display the fixed colour palettes in the standard \code{ggsci} catalogue
#' using the same ggplot or gt layout as \code{\link{pal_show}()}.
#'
#' @details Explicit \code{palette} names take precedence over \code{pattern}
#'   and \code{type} (where available). These filters are applied only when
#'   \code{palette = NULL}. Unknown names are reported and skipped when at
#'   least one valid palette remains.
#'
#'   This catalogue excludes iTerm terminal themes and Gephi generative
#'   palettes. Use \code{ggsci::iterm_palettes()} and \code{ggsci::pal_iterm()}
#'   for iTerm themes, or \code{ggsci::pal_gephi()} for Gephi generators, in
#'   versions of \code{ggsci} that provide these interfaces.
#'
#'   Gephi presets in newer \code{ggsci} databases are excluded before
#'   indexing and colour processing. Explicitly selecting only Gephi presets
#'   is an error; mixed selections warn and retain the fixed palettes.
#'   Generators are never evaluated, so previews do not change the random
#'   number state.
#'
#' @param palette Character vector of fixed palette names. Names use the form
#'   \code{"ggsci_npg_nrc"}; the \code{ggsci_} prefix may be omitted.
#'   \code{NULL} shows all fixed palettes matching \code{pattern}.
#' @param n Number of colours to retain, capped at each palette's native size.
#'   Continuous GSEA, Bootstrap 5, Material and Tailwind 3 palettes are sampled
#'   evenly across their full range; \code{n = 1} uses the native middle colour
#'   (the lower middle for an even native size). Discrete palettes retain their
#'   first colours. \code{NULL} uses each palette's native number of colours.
#' @param alpha Opacity of the colours, a plain numeric scalar between 0 and 1
#'   without a class or dimensions.
#' @param reverse Logical scalar without a class or dimensions; if \code{TRUE},
#'   reverse the final preview colours after applying \code{n} and
#'   \code{max_colors}, preserving the selected colour set.
#' @param pattern Single non-missing regex string used to filter palette names.
#' @param index Non-empty vector of unique positive whole-number indices after
#'   filtering. Out-of-range values are ignored. An empty selection reports
#'   the argument and matched count before any palettes are drawn.
#' @param max_colors Positive whole number limiting displayed colours per palette,
#'   or \code{Inf} for no display cap. Default 20. Applied after \code{n}
#'   selection. With \code{max_colors = 1}, continuous palettes show the middle
#'   of the retained colours (the lower middle for an even retained size),
#'   and discrete palettes show the first retained colour.
#' @param output Output format: \code{"gt"} (default) for a gt table,
#'   \code{"gg"} for a ggplot, or \code{"console"} for terminal output.
#'   gt colour swatches use HTML. LaTeX, Word, RTF and other non-HTML
#'   tables show HEX text instead. Use \code{output = "gg"} for coloured
#'   figures in PDF or Word documents.
#'
#' @return A ggplot or gt object returned visibly for automatic display.
#'   Console output prints and invisibly returns the displayed palette list.
#'
#' @examples
#' if (requireNamespace("ggsci", quietly = TRUE)) {
#'   pal_show_ggsci(c("ggsci_npg_nrc", "ggsci_aaas_default"),
#'                  n = 5, output = "gg")
#'
#'   # The display cap follows native colour selection
#'   pal_show_ggsci("gsea_default", n = 1, output = "gg")
#'   pal_show_ggsci("gsea_default", n = 4, max_colors = 1, output = "gg")
#' }
#'
#' @export
#' @family colour palettes
pal_show_ggsci <- function(palette = NULL, n = NULL, alpha = 1,
                           reverse = FALSE, pattern = NULL, index = NULL,
                           max_colors = 20,
                           output = c("gt", "gg", "console")) {
  if (!requireNamespace("ggsci", quietly = TRUE)) {
    cli::cli_abort("Package {.pkg ggsci} is required for {.fn pal_show_ggsci}.")
  }

  output <- match.arg(output)
  .pal_validate_show(n, max_colors, index)
  .pal_validate_palette(palette)
  if (!is.numeric(alpha) || is.complex(alpha) || is.object(alpha) ||
      !is.null(dim(alpha)) || length(alpha) != 1L || !is.finite(alpha) ||
      alpha < 0 || alpha > 1) {
    cli::cli_abort("Argument {.arg alpha} must be a number between 0 and 1.")
  }
  if (!is.logical(reverse) || is.object(reverse) || !is.null(dim(reverse)) ||
      length(reverse) != 1L || is.na(reverse)) {
    cli::cli_abort("Argument {.arg reverse} must be a single TRUE or FALSE.")
  }

  ggsci_db <- tryCatch(
    utils::getFromNamespace("ggsci_db", "ggsci"),
    error = function(e) NULL
  )
  if (is.null(ggsci_db) || !is.list(ggsci_db)) {
    cli::cli_abort("Could not read the palette database from {.pkg ggsci}.")
  }

  generator_names <- names(ggsci_db[["gephi"]])
  if (length(generator_names)) generator_names <- paste0("ggsci_gephi_", generator_names)
  pals <- list()
  for (pkg_name in setdiff(names(ggsci_db), "gephi")) {
    sub_pals <- ggsci_db[[pkg_name]]
    for (sub_name in names(sub_pals)) {
      full_name <- paste0("ggsci_", pkg_name, "_", sub_name)
      cols <- unname(sub_pals[[sub_name]])
      attr(cols, "type") <- if (pkg_name %in% c("gsea", "bs5", "material", "tw3")) {
        "continuous"
      } else "discrete"
      pals[[full_name]] <- cols
    }
  }

  if (!is.null(palette)) {
    requested <- ifelse(
      palette %in% c(names(pals), generator_names), palette, paste0("ggsci_", palette)
    )
    valid <- unique(requested[requested %in% names(pals)])
    generators <- unique(palette[requested %in% generator_names])
    if (length(valid) == 0L) {
      if (length(generators)) {
        cli::cli_abort("Gephi generator{?s} {.val {generators}} cannot be previewed as fixed colours. Use {.fn ggsci::pal_gephi} to generate them.")
      }
      cli::cli_abort("No matching ggsci palettes found.")
    }
    if (length(generators)) {
      cli::cli_warn("Skipping Gephi generator{?s}: {.val {generators}}. Use {.fn ggsci::pal_gephi} to generate them.")
    }
    unknown <- unique(palette[!requested %in% c(names(pals), generator_names)])
    if (length(unknown)) {
      cli::cli_warn("Skipping unknown ggsci palette{?s}: {.val {unknown}}.")
    }
    pals <- pals[valid]
  } else if (!is.null(pattern)) {
    pals <- pals[.pal_match_pattern(pattern, names(pals))]
  }
  if (length(pals) == 0L) {
    cli::cli_abort("No ggsci palettes matched the filters.")
  }
  if (!is.null(index)) {
    keep <- index[index <= length(pals) & index >= 1]
    if (!length(keep)) {
      cli::cli_abort(c(
        "{.arg index} selected no palettes.",
        "i" = "Only {length(pals)} palette{?s} matched the filters."
      ))
    }
    pals <- pals[keep]
  }

  preview_total <- lengths(pals)
  if (!is.null(n)) preview_total <- pmin(preview_total, as.integer(n))
  pals <- lapply(pals, function(cols) {
    type <- attr(cols, "type")
    if (!is.null(n)) cols <- .pal_resize(cols, min(n, length(cols)))
    cols <- .pal_resize(cols, min(length(cols), max_colors))
    if (isTRUE(reverse)) cols <- rev(cols)
    if (alpha < 1) cols <- scales::alpha(cols, alpha)
    attr(cols, "type") <- type
    cols
  })
  attr(pals, "n_total") <- preview_total[names(pals)]
  pal_show(pals, max_colors = max_colors, output = output)
}

#' Visualise Viridis Palettes
#'
#' Display the eight viridis colour maps using the same ggplot or gt layout as
#' \code{\link{pal_show}()}.
#'
#' @details Explicit \code{palette} names take precedence over \code{pattern}
#'   and \code{type} (where available). These filters are applied only when
#'   \code{palette = NULL}. Unknown names are reported and skipped when at
#'   least one valid palette remains.
#'
#' @param palette Character vector of palette names: \code{"magma"},
#'   \code{"inferno"}, \code{"plasma"}, \code{"viridis"},
#'   \code{"cividis"}, \code{"rocket"}, \code{"mako"}, or \code{"turbo"}.
#'   \code{NULL} shows all palettes.
#' @param n Number of colours in each requested palette. Default 8. With
#'   \code{n = 1}, the native generator uses \code{begin} when
#'   \code{direction = 1}, or \code{end} when \code{direction = -1}.
#'   Capped previews evaluate only the displayed positions and retain the
#'   requested total in the colour-count label.
#' @param begin,end Plain numeric scalars between 0 and 1, without classes or
#'   dimensions, defining the portion of each colour map to use.
#' @param direction Direction of the colour map, a plain numeric scalar equal
#'   to 1 or -1, without a class or dimensions.
#' @param alpha Opacity of the colours, a plain numeric scalar between 0 and 1
#'   without a class or dimensions.
#' @param pattern Single non-missing regex string used to filter palette names.
#' @param index Non-empty vector of unique positive whole-number indices after
#'   filtering. Out-of-range values are ignored. An empty selection reports
#'   the argument and matched count before any palettes are drawn.
#' @param max_colors Positive whole number limiting displayed colours per palette,
#'   or \code{Inf} for no display cap. Default 20. With \code{max_colors = 1},
#'   the middle of the \code{n} generated colours is shown (the lower middle
#'   for even \code{n}). This can differ from native \code{n = 1} generation.
#' @param output Output format: \code{"gt"} (default) for a gt table,
#'   \code{"gg"} for a ggplot, or \code{"console"} for terminal output.
#'   gt colour swatches use HTML. LaTeX, Word, RTF and other non-HTML
#'   tables show HEX text instead. Use \code{output = "gg"} for coloured
#'   figures in PDF or Word documents.
#'
#' @return A ggplot or gt object returned visibly for automatic display.
#'   Console output prints and invisibly returns the displayed palette list.
#'
#' @examples
#' pal_show_viridis(c("viridis", "plasma"), n = 8, output = "gg")
#' pal_show_viridis(direction = -1, output = "gg")
#'
#' # Native single-colour generation versus a capped preview
#' pal_show_viridis("viridis", n = 1, output = "gg")
#' pal_show_viridis("viridis", n = 8, max_colors = 1, output = "gg")
#'
#' @export
#' @family colour palettes
pal_show_viridis <- function(palette = NULL, n = 8, begin = 0, end = 1,
                             direction = 1, alpha = 1, pattern = NULL,
                             index = NULL, max_colors = 20,
                             output = c("gt", "gg", "console")) {
  output <- match.arg(output)
  .pal_validate_show(n, max_colors, index, n_required = TRUE)
  .pal_validate_palette(palette)
  if (!is.numeric(begin) || is.complex(begin) || is.object(begin) ||
      !is.null(dim(begin)) || length(begin) != 1L || !is.finite(begin) ||
      begin < 0 || begin > 1) {
    cli::cli_abort("Argument {.arg begin} must be a number between 0 and 1.")
  }
  if (!is.numeric(end) || is.complex(end) || is.object(end) ||
      !is.null(dim(end)) || length(end) != 1L || !is.finite(end) ||
      end < 0 || end > 1) {
    cli::cli_abort("Argument {.arg end} must be a number between 0 and 1.")
  }
  if (!is.numeric(direction) || is.complex(direction) || is.object(direction) ||
      !is.null(dim(direction)) || length(direction) != 1L ||
      !is.finite(direction) || !direction %in% c(-1, 1)) {
    cli::cli_abort("Argument {.arg direction} must be either 1 or -1.")
  }
  if (!is.numeric(alpha) || is.complex(alpha) || is.object(alpha) ||
      !is.null(dim(alpha)) || length(alpha) != 1L || !is.finite(alpha) ||
      alpha < 0 || alpha > 1) {
    cli::cli_abort("Argument {.arg alpha} must be a number between 0 and 1.")
  }

  viridis_names <- c(
    "magma", "inferno", "plasma", "viridis",
    "cividis", "rocket", "mako", "turbo"
  )
  pal_names <- viridis_names
  if (!is.null(palette)) {
    valid <- unique(palette[palette %in% pal_names])
    if (length(valid) == 0L) {
      cli::cli_abort("No matching viridis palettes found.")
    }
    unknown <- setdiff(palette, pal_names)
    if (length(unknown)) {
      cli::cli_warn("Skipping unknown viridis palette{?s}: {.val {unknown}}.")
    }
    pal_names <- valid
  } else if (!is.null(pattern)) {
    pal_names <- pal_names[.pal_match_pattern(pattern, pal_names)]
  }
  if (length(pal_names) == 0L) {
    cli::cli_abort("No viridis palettes matched the filters.")
  }
  if (!is.null(index)) {
    keep <- index[index <= length(pal_names) & index >= 1]
    if (!length(keep)) {
      cli::cli_abort(c(
        "{.arg index} selected no palettes.",
        "i" = "Only {length(pal_names)} palette{?s} matched the filters."
      ))
    }
    pal_names <- pal_names[keep]
  }

  pals <- lapply(pal_names, function(nm) {
    cols <- if (n > max_colors) {
      index <- .pal_preview_indices(n, max_colors, TRUE)
      .pal_viridis_preview(n, nm, index, alpha, begin, end, direction)
    } else scales::viridis_pal(
      alpha = alpha,
      begin = begin,
      end = end,
      direction = direction,
      option = nm
    )(n)
    attr(cols, "type") <- "continuous"
    cols
  })
  names(pals) <- pal_names
  attr(pals, "n_total") <- n

  pal_show(pals, max_colors = max_colors, output = output)
}

# ------------- Internal helpers for pal_show colour vector mode ---------------

#' Check if a character vector looks like colours (not palette names)
#' @keywords internal
#' @noRd
.is_color_vector <- function(x) {
  if (length(x) == 0) return(FALSE)
  # Registered names take priority over literal colours.
  pl <- getExportedValue("UtilsR", "palette_list")
  !any(x %in% names(pl)) && .pal_are_colors(x)
}

# R colour names need conversion before use in CSS; keep non-opaque alpha.
.pal_hex <- function(colors, rgba = grDevices::col2rgb(colors, alpha = TRUE)) {
  alpha <- rgba[4L, ]
  n <- length(alpha)
  if (!n || (alpha[[1L]] == 255L && alpha[[n]] == 255L && (n == 1L || min(alpha) == 255L))) {
    return(grDevices::rgb(rgba[1L, ], rgba[2L, ], rgba[3L, ], maxColorValue = 255))
  }
  has_opaque <- alpha[[1L]] == 255L || alpha[[n]] == 255L || (n > 1L && max(alpha) == 255L)
  if (has_opaque && length(alpha) >= 1024L) {
    opaque <- alpha == 255L
    n_opaque <- sum(opaque)
    if (n_opaque > 3 * n / 4L) {
      translucent <- which(!opaque)
      out <- grDevices::rgb(rgba[1L, ], rgba[2L, ], rgba[3L, ], maxColorValue = 255)
      out[translucent] <- grDevices::rgb(rgba[1L, translucent], rgba[2L, translucent],
                                        rgba[3L, translucent], alpha[translucent],
                                        maxColorValue = 255)
      return(out)
    }
  }
  out <- grDevices::rgb(rgba[1L, ], rgba[2L, ], rgba[3L, ], alpha, maxColorValue = 255)
  if (has_opaque) {
    if (n < 1024L) opaque <- alpha == 255L else if (n_opaque < n / 4L) opaque <- which(opaque)
    out[opaque] <- substr(out[opaque], 1L, 7L)
  }
  out
}

.pal_linear_channel <- function(v) {
  if (!length(v)) return(v / 12.92)
  if (v[[1L]] <= 0.03928) {
    if (v[[length(v)]] <= 0.03928 && max(v) <= 0.03928) return(v / 12.92)
  } else if (v[[length(v)]] > 0.03928 && (minimum <- min(v)) > 0.03928) {
    if (length(v) >= 1024L && is.null(attributes(v)) &&
        v[[1L]] == v[[length(v)]] && v[[1L]] == v[[length(v) %/% 2L]] &&
        minimum == v[[1L]] && max(v) == minimum) {
      return(rep.int(((v[[1L]] + 0.055) / 1.055)^2.4, length(v)))
    }
    return(((v + 0.055) / 1.055)^2.4)
  }
  low <- v <= 0.03928
  v[low] <- v[low] / 12.92
  high <- !low
  v[high] <- ((v[high] + 0.055) / 1.055)^2.4
  v
}

#' Display a colour vector as ggplot or gt (internal)
#' @keywords internal
#' @noRd
.pal_show_colors <- function(colors, label = TRUE, label_size = 3,
                             ncol = NULL, output = "gg",
                             max_colors, n = NULL) {
  force(colors)
  force(label)
  force(label_size)
  force(ncol)
  force(output)
  force(max_colors)
  force(n)
  n_total <- if (is.null(n)) length(colors) else n
  n <- min(n_total, max_colors)
  if (n < n_total) {
    cli::cli_inform("Showing {n} of {n_total} colours.")
  }
  colors <- .pal_resize(colors, n, total = n_total)

  # --- Console output ---
  if (output == "console") {
    cat("\n")
    pr_section(sprintf("%d colours", n))
    show_color(colors)
    return(invisible(colors))
  }

  # Get labels: use names if available, otherwise hex codes
  color_names <- names(colors)
  keys <- colors
  color_index <- NULL
  uniform <- !is.object(colors) && n >= 1024L &&
    identical(colors[[1L]], colors[[n]]) &&
    grepl("^[ -~]+$", colors[[1L]], useBytes = TRUE) && isTRUE(all(colors == colors[[1L]]))
  if (uniform) {
    keys <- colors[[1L]]
  } else if (!is.object(colors) && n >= 1024L && .pal_use_unique(colors)) {
    heads <- NULL
    probe <- seq.int(1L, n - 1L, length.out = 32L)
    if (sum(colors[probe] == colors[probe + 1L], na.rm = TRUE) >= 24L &&
        "vec_run_sizes" %in% getNamespaceExports("vctrs")) {
      sizes <- getExportedValue("vctrs", "vec_run_sizes")(colors)
      if (length(sizes) < n / 4L) heads <- colors[cumsum(sizes) - sizes + 1L]
    }
    distinct <- unique(heads %||% colors)
    if (length(distinct) < n / 2L) {
      if (length(distinct) > 1L) {
        color_index <- if (!length(heads)) match(colors, distinct) else {
          ids <- if (length(heads) == length(distinct)) seq_along(heads) else match(heads, distinct)
          rep.int(ids, sizes)
        }
      }
      keys <- distinct
    }
  }
  rgba <- unname(grDevices::col2rgb(keys, alpha = TRUE))
  key_hex <- .pal_hex(keys, rgba)
  hex <- key_hex
  if (length(keys) == 1L && n > 1L) hex <- rep.int(hex, n)
  if (!is.null(color_index)) hex <- hex[color_index]

  name_probe <- color_names
  if (length(color_names) >= 1024L) {
    first_name <- color_names[[1L]]
    if (!is.na(first_name) && identical(first_name, color_names[[length(color_names)]]) &&
        grepl("^[ -~]*$", first_name, useBytes = TRUE) && isTRUE(all(color_names == first_name))) {
      name_probe <- first_name
    }
  }
  has_name <- if (is.null(name_probe)) FALSE else grepl("[^\\h\\v]", name_probe, perl = TRUE)
  any_name <- any(has_name)
  named <- any_name && all(has_name)
  labels <- if (named) color_names else hex
  if (!named && any_name) labels[has_name] <- color_names[has_name]

  # Compute luminance for text contrast
  alpha_bytes <- rgba[4L, ]
  low_alpha <- if (length(alpha_bytes)) min(alpha_bytes)
  opacity_levels <- if (length(alpha_bytes) >= 1024L &&
      (low_alpha == 255L || (alpha_bytes[[1L]] == alpha_bytes[[length(alpha_bytes)]] &&
       low_alpha == max(alpha_bytes)))) {
    low_alpha
  } else if (length(alpha_bytes) >= 4096L) {
    observed <- which(tabulate(alpha_bytes + 1L, nbins = 256L) > 0L) - 1L
    if (length(observed) <= 4L) observed
  }
  linear_bytes <- if (length(opacity_levels)) {
    bytes <- (0:255) / 255
    linear <- function(level) {
      opacity <- level / 255
      .pal_linear_channel(if (level == 255L) bytes else bytes * opacity + 1 - opacity)
    }
    if (length(opacity_levels) == 1L) linear(opacity_levels) else
      unlist(lapply(opacity_levels, linear), use.names = FALSE)
  }
  offsets <- if (length(opacity_levels) > 1L) {
    256L * (match(alpha_bytes, opacity_levels) - 1L) + 1L
  } else 1L
  translucent <- if (is.null(linear_bytes) && length(low_alpha) && low_alpha < 255L) alpha_bytes != 255L
  all_translucent <- length(translucent) && all(translucent)
  alpha <- if (all_translucent) alpha_bytes / 255 else
    if (length(translucent)) alpha_bytes[translucent] / 255
  channel <- function(i) {
    if (!is.null(linear_bytes)) return(linear_bytes[rgba[i, ] + offsets])
    v <- rgba[i, ] / 255
    # Preview tiles are drawn on white; contrast uses the composited colour.
    if (all_translucent) {
      v <- v * alpha + 1 - alpha
    } else if (length(alpha)) v[translucent] <- v[translucent] * alpha + 1 - alpha
    .pal_linear_channel(v)
  }
  luminance <- 0.2126 * channel(1L) + 0.7152 * channel(2L) + 0.0722 * channel(3L)
  key_fg <- c("#FFFFFF", "#000000")[1L + (luminance > 0.179)]
  # Only ggplot needs foreground colours expanded to the swatch rows.
  if (output == "gg") {
    fg_colors <- key_fg
    if (length(keys) == 1L && n > 1L) fg_colors <- rep.int(fg_colors, n)
    if (!is.null(color_index)) fg_colors <- fg_colors[color_index]
    # Determine grid layout
    if (is.null(ncol)) ncol <- n
    offset <- if (ncol < n) seq_len(n) - 1

    plot_data <- data.frame(
      color = if (is.character(colors) && is.null(attributes(colors))) colors else as.character(colors),
      hex = hex,
      label = labels,
      fg = fg_colors,
      has_name = has_name,
      col_idx = if (ncol >= n) as.double(seq_len(n)) else (offset %% ncol) + 1,
      row_idx = if (ncol >= n) rep.int(-0, n) else -(offset %/% ncol),
      stringsAsFactors = FALSE
    )

    p <- ggplot2::ggplot(plot_data, ggplot2::aes(
      x = .data[["col_idx"]], y = .data[["row_idx"]])) +
      ggplot2::geom_tile(ggplot2::aes(fill = I(.data[["hex"]])),
                         width = 0.95, height = 0.85,
                         color = "grey80", linewidth = 0.3) +
      ggplot2::scale_x_continuous(
        expand = ggplot2::expansion(mult = 0.02)) +
      ggplot2::scale_y_continuous(
        expand = ggplot2::expansion(mult = 0.05)) +
      ggplot2::labs(x = NULL, y = NULL,
                    title = sprintf("%d colours", n)) +
      ggplot2::theme_void(base_size = 10) +
      ggplot2::theme(
        plot.title = ggplot2::element_text(hjust = 0.5, size = 12,
                                           margin = ggplot2::margin(b = 8)),
        plot.margin = ggplot2::margin(10, 10, 10, 10)
      )

    if (label) {
      p <- p + ggplot2::scale_colour_identity()
      # Show name/hex on top, hex on bottom (if named)
      if (any_name) {
        p <- p +
          ggplot2::geom_text(ggplot2::aes(label = .data[["label"]],
                             color = .data[["fg"]],
                             vjust = ifelse(.data[["has_name"]], -0.3, 0.5)),
                             size = label_size, fontface = "bold") +
          ggplot2::geom_text(ggplot2::aes(
                             label = ifelse(.data[["has_name"]], .data[["hex"]], ""),
                             color = .data[["fg"]]), size = label_size * 0.75,
                             vjust = 1.2)
      } else {
        p <- p +
          ggplot2::geom_text(ggplot2::aes(label = .data[["label"]],
                             color = .data[["fg"]]), size = label_size,
                             fontface = "bold")
      }
    }

    return(p)
  }

  # --- gt table output ---
  preview <- sprintf('<span style="background:%s;color:%s;padding:2px 10px;border-radius:3px;font-weight:bold;">%s</span>',
                     key_hex, key_fg, key_hex)
  if (length(keys) == 1L && n > 1L) preview <- rep.int(preview, n)
  if (!is.null(color_index)) preview <- preview[color_index]
  tbl_data <- data.frame(
    index = seq_len(n),
    name = labels,
    hex = hex,
    preview = preview,
    stringsAsFactors = FALSE
  )

  # If no names, drop the name column
  if (!any_name) {
    tbl_data$name <- NULL
    latex_widths <- c(index = 10, hex = 45, preview = 45)
    tbl <- gt::gt(tbl_data) %>%
      gt::cols_label(index = "#", hex = "Hex", preview = "Preview")
  } else {
    latex_widths <- c(index = 9, name = 41, hex = 25, preview = 25)
    tbl <- gt::gt(tbl_data) %>%
      gt::cols_label(index = "#", name = "Name", hex = "Hex", preview = "Preview") %>%
      gt::fmt(columns = "name", fns = .pal_name_formats)
  }

  tbl <- tbl %>%
    .pal_format_preview() %>%
    gt::tab_header(title = gt::md(sprintf("**%d Colours**", n))) %>%
    gt::tab_style(
      style = gt::cell_text(weight = "bold"),
      locations = gt::cells_column_labels()
    ) %>%
    gt::tab_style(
      style = gt::cell_fill(color = "#E8F4FD"),
      locations = gt::cells_column_labels()
    ) %>%
    gt::tab_options(
      table.font.size = gt::px(13),
      data_row.padding = gt::px(3),
      column_labels.padding = gt::px(6),
      latex.use_longtable = TRUE,
      latex.header_repeat = TRUE
    )

  .pal_gt_widths(tbl, latex_widths)
}
