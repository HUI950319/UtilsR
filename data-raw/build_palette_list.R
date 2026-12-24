# Build palette_list.rda from all available palette sources
# Run this script to regenerate: Rscript data-raw/build_palette_list.R

package_name <- if (file.exists("DESCRIPTION")) {
  tryCatch(unname(read.dcf("DESCRIPTION", fields = "Package")[, 1L]),
           error = function(e) NA_character_)
} else NA_character_
if (!identical(package_name, "UtilsR")) {
  stop("Run this script from the UtilsR package root.", call. = FALSE)
}
output_file <- file.path(getwd(), "data", "palette_list.rda")

validate_palettes <- function(palettes, label) {
  if (!is.list(palettes) || !length(palettes) || is.null(names(palettes)) ||
      anyNA(names(palettes)) || any(!nzchar(names(palettes))) ||
      anyDuplicated(names(palettes))) {
    stop(label, " must have unique, non-empty names.", call. = FALSE)
  }
  valid <- vapply(palettes, function(cols) {
    is.character(cols) && !is.object(cols) && is.null(dim(cols)) &&
      length(cols) > 0L && !anyNA(cols) &&
      identical(length(attr(cols, "type")), 1L) &&
      attr(cols, "type") %in% c("discrete", "continuous") &&
      tryCatch({ grDevices::col2rgb(cols); TRUE }, error = function(e) FALSE)
  }, logical(1))
  if (!all(valid)) {
    stop("Invalid ", tolower(label), ": ",
         paste(names(palettes)[!valid], collapse = ", "), call. = FALSE)
  }
}

previous_names <- character()
if (file.exists(output_file)) {
  previous <- new.env(parent = emptyenv())
  if (!identical(load(output_file, envir = previous), "palette_list")) {
    stop("Existing palette data must contain only palette_list.", call. = FALSE)
  }
  validate_palettes(previous[["palette_list"]], "Existing palette data")
  previous_names <- names(previous[["palette_list"]])
}

source_packages <- c("RColorBrewer", "ggsci", "viridis", "rcartocolor", "nord",
                     "dichromat", "pals", "colorspace")
missing_sources <- source_packages[!vapply(source_packages, requireNamespace,
                                          logical(1), quietly = TRUE)]
if (length(missing_sources)) {
  stop("Missing palette source packages: ", paste(missing_sources, collapse = ", "),
       call. = FALSE)
}

palette_list <- list()
source_counts <- stats::setNames(integer(length(source_packages)), source_packages)

# --- 1. RColorBrewer ---
if (requireNamespace("RColorBrewer", quietly = TRUE)) {
  info <- RColorBrewer::brewer.pal.info
  for (nm in rownames(info)) {
    cols <- RColorBrewer::brewer.pal(info[nm, "maxcolors"], nm)
    tp <- if (info[nm, "category"] == "qual") "discrete" else "continuous"
    attr(cols, "type") <- tp
    palette_list[[nm]] <- cols
  }
  source_counts[["RColorBrewer"]] <- length(palette_list)
  message("RColorBrewer: ", sum(grepl("^", names(palette_list))), " palettes")
}

# --- 2. ggsci ---
if (requireNamespace("ggsci", quietly = TRUE)) {
  ggsci_db <- tryCatch(
    utils::getFromNamespace("ggsci_db", "ggsci"),
    error = function(e) NULL
  )
  if (!is.null(ggsci_db)) {
    n_before <- length(palette_list)
    if ("gephi" %in% names(ggsci_db)) {
      message("ggsci: excluding Gephi generators (not fixed colour palettes)")
    }
    for (pkg_name in setdiff(names(ggsci_db), "gephi")) {
      sub_pals <- ggsci_db[[pkg_name]]
      for (sub_name in names(sub_pals)) {
        full_name <- paste0("ggsci_", pkg_name, "_", sub_name)
        cols <- unname(sub_pals[[sub_name]])
        attr(cols, "type") <- if (pkg_name %in% c("gsea", "bs5", "material", "tw3")) {
          "continuous"
        } else "discrete"
        palette_list[[full_name]] <- cols
      }
    }
    source_counts[["ggsci"]] <- length(palette_list) - n_before
    message("ggsci: ", length(palette_list) - n_before, " palettes")
  }
}

# --- 3. viridis ---
if (requireNamespace("viridis", quietly = TRUE)) {
  viridis_names <- c("magma", "inferno", "plasma", "viridis",
                     "cividis", "rocket", "mako", "turbo")
  for (vn in viridis_names) {
    cols <- viridis::viridis(256, option = vn)
    attr(cols, "type") <- "continuous"
    palette_list[[vn]] <- cols
  }
  source_counts[["viridis"]] <- length(viridis_names)
  message("viridis: 8 palettes")
}

# --- 4. rcartocolor ---
if (requireNamespace("rcartocolor", quietly = TRUE)) {
  n_before <- length(palette_list)
  meta <- rcartocolor::metacartocolors
  for (i in seq_len(nrow(meta))) {
    nm <- meta$Name[i]
    n_max <- meta$`Max_n`[i]
    if (is.na(n_max) || n_max < 2) next
    cols <- tryCatch(
      rcartocolor::carto_pal(n_max, nm),
      error = function(e) {
        stop("Failed to generate rcartocolor palette '", nm, "': ",
             conditionMessage(e), call. = FALSE)
      }
    )
    if (!is.null(cols)) {
      full_name <- paste0("carto_", nm)
      tp <- if (meta$Type[i] == "qualitative") "discrete" else "continuous"
      attr(cols, "type") <- tp
      palette_list[[full_name]] <- cols
    }
  }
  source_counts[["rcartocolor"]] <- length(palette_list) - n_before
  message("rcartocolor: ", length(palette_list) - n_before, " palettes")
}

# --- 5. nord ---
if (requireNamespace("nord", quietly = TRUE)) {
  n_before <- length(palette_list)
  for (nm in names(nord::nord_palettes)) {
    cols <- unname(nord::nord_palettes[[nm]])
    full_name <- paste0("nord_", nm)
    attr(cols, "type") <- "discrete"
    palette_list[[full_name]] <- cols
  }
  source_counts[["nord"]] <- length(palette_list) - n_before
  message("nord: ", length(palette_list) - n_before, " palettes")
}

# --- 6. dichromat ---
if (requireNamespace("dichromat", quietly = TRUE)) {
  n_before <- length(palette_list)
  for (nm in names(dichromat::colorschemes)) {
    cols <- dichromat::colorschemes[[nm]]
    full_name <- paste0("dichromat_", nm)
    attr(cols, "type") <- if (nm == "Categorical.12") "discrete" else "continuous"
    palette_list[[full_name]] <- cols
  }
  source_counts[["dichromat"]] <- length(palette_list) - n_before
  message("dichromat: ", length(palette_list) - n_before, " palettes")
}

# --- 7. pals (ocean) ---
if (requireNamespace("pals", quietly = TRUE)) {
  n_before <- length(palette_list)
  syspals <- tryCatch(
    utils::getFromNamespace("syspals", "pals"),
    error = function(e) NULL
  )
  if (!is.null(syspals)) {
    ocean_names <- names(syspals)[grep("ocean", names(syspals))]
    for (nm in ocean_names) {
      cols <- syspals[[nm]]
      full_name <- paste0("pals_", nm)
      attr(cols, "type") <- "continuous"
      palette_list[[full_name]] <- cols
    }
  }
  source_counts[["pals"]] <- length(palette_list) - n_before
  message("pals: ", length(palette_list) - n_before, " palettes")
}

# --- 8. colorspace HCL sequential ---
if (requireNamespace("colorspace", quietly = TRUE)) {
  n_before <- length(palette_list)
  hcl_names <- c("Reds", "Reds 2", "Reds 3",
                  "Blues", "Blues 2", "Blues 3",
                  "Greens", "Greens 2", "Greens 3",
                  "Oranges", "Purples", "Purples 2", "Purples 3",
                  "Grays", "Light Grays",
                  "YlOrRd", "YlOrBr", "YlGnBu", "BuGn", "BuPu",
                  "PuRd", "RdPu", "OrRd", "GnBu", "PuBu", "PuBuGn")
  for (nm in hcl_names) {
    supported <- tryCatch(colorspace::hcl_palettes(type = "Sequential", palette = nm),
                          error = function(e) NULL)
    if (is.null(supported)) next
    cols <- tryCatch(
      colorspace::sequential_hcl(100, palette = nm),
      error = function(e) {
        stop("Failed to generate colorspace sequential palette '", nm, "': ",
             conditionMessage(e), call. = FALSE)
      }
    )
    if (!is.null(cols)) {
      full_name <- paste0("hcl_", gsub(" ", "_", nm))
      attr(cols, "type") <- "continuous"
      palette_list[[full_name]] <- cols
    }
  }
  # Diverging
  div_names <- c("Blue-Red", "Blue-Yellow", "Green-Brown", "Purple-Green",
                 "Tropic", "Tofino", "Berlin", "Lisbon", "Cork")
  for (nm in div_names) {
    supported <- tryCatch(colorspace::hcl_palettes(type = "Diverging", palette = nm),
                          error = function(e) NULL)
    if (is.null(supported)) next
    cols <- tryCatch(
      colorspace::diverging_hcl(100, palette = nm),
      error = function(e) {
        stop("Failed to generate colorspace diverging palette '", nm, "': ",
             conditionMessage(e), call. = FALSE)
      }
    )
    if (!is.null(cols)) {
      full_name <- paste0("hcl_", gsub("[- ]", "_", nm))
      attr(cols, "type") <- "continuous"
      palette_list[[full_name]] <- cols
    }
  }
  source_counts[["colorspace"]] <- length(palette_list) - n_before
  message("colorspace: ", length(palette_list) - n_before, " palettes")
}

# --- 9. Custom palettes ---
palette_list[["jet"]] <- tryCatch(
  oompaBase::jetColors(N = 100),
  error = function(e) {
    colorRampPalette(c("#00008F", "#0000FF", "#00FFFF", "#FFFF00",
                       "#FF0000", "#8F0000"))(100)
  }
)
attr(palette_list[["jet"]], "type") <- "continuous"

palette_list[["simspec"]] <- c(
  "#c22b86", "#f769a1", "#fcc5c1", "#253777", "#1d92c0", "#9ec9e1",
  "#015b33", "#42aa5e", "#d9f0a2", "#E66F00", "#f18c28", "#FFBB61"
)
attr(palette_list[["simspec"]], "type") <- "discrete"

palette_list[["GdRd"]] <- c("gold", "red3")
attr(palette_list[["GdRd"]], "type") <- "continuous"

# --- 10. UtilsR built-in palettes ---
builtin <- list(
  lancet = c("#00468BFF","#ED0000FF","#42B540FF","#0099B4FF","#925E9FFF",
             "#FDAF91FF","#AD002AFF","#ADB6B6FF","#1B1919FF","#79AF97FF",
             "#DF8F44FF","#6A6599FF","#FCCDE5FF","#80B1D3FF","#0000FFFF"),
  bar = c("#f76502", "#f41237", "#026026", "#2f0d06", "#0372e9",
          "#f00a0b", "#2e3426", "#dea34a", "#aa1f19", "#5728a0"),
  igv = c("#5050FF","#CE3D32","#749B58","#F0E685","#466983","#BA6338",
          "#5DB1DD","#802268","#6BD76B","#D595A7","#924822","#837B8D",
          "#C75127","#D58F5C","#7A65A5","#E4AF69","#3B1B53","#CDDEB7",
          "#612A79","#AE1F63","#E7C76F","#5A655E","#CC9900","#99CC00",
          "#33CC00","#00CC33","#00CC99","#0099CC","#0A47FF","#4775FF",
          "#FFC20A","#FFD147","#990033","#991A00","#996600","#809900",
          "#339900","#00991A","#009966","#008099","#003399","#1A0099",
          "#660099","#990080","#D60047","#FF1463","#00D68F","#14FFB1"),
  ditto = c("#E69F00","#56B4E9","#009E73","#F0E442","#0072B2","#D55E00",
            "#CC79A7","#666666","#AD7700","#1C91D4","#007756","#D5C711",
            "#005685","#A04700","#B14380","#4D4D4D","#FFBE2D","#80C7EF",
            "#00F6B3","#F4EB71","#06A5FF","#FF8320","#D99BBD","#8C8C8C",
            "#FFCB57","#9AD2F2","#2CFFC6","#F6EF8E","#38B7FF","#FF9B4D",
            "#E0AFCA","#A3A3A3","#8A5F00","#1674A9","#005F45","#AA9F0D",
            "#00446B","#803800","#8D3666","#3D3D3D"),
  polychrome = c("#5A5156","#E4E1E3","#F6222E","#FE00FA","#16FF32","#3283FE",
                 "#FEAF16","#B00068","#1CFFCE","#90AD1C","#2ED9FF","#DEA0FD",
                 "#AA0DFE","#F8A19F","#325A9B","#C4451C","#1C8356","#85660D",
                 "#B10DA1","#FBE426","#1CBE4F","#FA0087","#FC1CBF","#F7E1A0",
                 "#C075A6","#782AB6","#AAF400","#BDCDFF","#822E1C","#B5EFB5",
                 "#7ED7D1","#1C7F93","#D85FF7","#683B79","#66B0FF","#3B00FB"),
  glasbey = c("#0000FF","#FF0000","#00FF00","#000033","#FF00B6","#005300",
              "#FFD300","#009FFF","#9A4D42","#00FFBE","#783FC1","#1F9698",
              "#FFACFD","#B1CC71","#F1085C","#FE8F42","#DD00FF","#201A01",
              "#720055","#766C95","#02AD24","#C8FF00","#886C00","#FFB79F",
              "#858567","#A10300","#14F9FF","#00469E","#DC5E93","#93D4FF",
              "#004CFF","#F2F318"),
  d3 = c("#1F77B4","#FF7F0E","#2CA02C","#D62728","#9467BD","#8C564B",
         "#E377C2","#7F7F7F","#BCBD22","#17BECF","#AEC7E8","#FFBB78",
         "#98DF8A","#FF9896","#C5B0D5","#C49C94","#F7B6D2","#C7C7C7",
         "#DBDB8D","#9EDAE5"),
  paraSC = c("#8B1A1A","#56B4E9FF","#8B5E3C","#2E8B45","#1A7B7B",
             "#7B68AA","#D4919A","#F0C8A0","#C0C0C0","#282828",
             "#F0E442FF","#9AB83C","#E07B1A","#6B3FA0","#D4C8E8",
             "#8AAAC8")
)
for (nm in names(builtin)) {
  attr(builtin[[nm]], "type") <- "discrete"
  palette_list[[nm]] <- builtin[[nm]]
}

# --- 11. UtilsR eleven-colour diverging palettes ---
# Fixed 11-colour copies, cool colours first as their sources give them
# (RColorBrewer's diverging palettes start warm). Entry 6 is the near-white
# middle. Derivations (verified with colorspace 2.1.2):
# - Vik, Cork, Purple-Brown, Green-Brown: colorspace::diverging_hcl(11, "<name>");
#   Vik and Cork are HCL approximations of Crameri's scientific colour maps.
# - teal_pink, purple_gold, green_orange: UtilsR::pal_get(UtilsR::pal_heat$<name>, n = 11).
# - nejm_div, jama_div, npg_teal_div: two ggsci journal colours a and b in
#   grDevices::colorRampPalette(c(colorspace::darken(a, 0.45), a, "#F7F7F7", b,
#   colorspace::darken(b, 0.45)), space = "Lab")(11), with NEJM a = "#0072B5",
#   b = "#BC3C29"; JAMA "#00A1D5", "#DF8F44"; NPG "#00A087", "#E64B35".
# - blue_amber, blue_burgundy: hand-picked single-hue ramps (blue #184D8D-#D3ECFA,
#   amber #8D4103-#FCEAD1, burgundy #7B1539-#F9DCE6) joined over "#F7F7F7".
# - blue_terracotta, indigo_coral, jade_indigo, slate_gold, navy_ochre, blue_jade:
#   colorspace::hex(polarLUV(L = c(28, 42, 56, 78, 92), C = c * c(.75, 1, 1, .55, .2),
#   H = h), fixup = TRUE) per side, joined over "#F7F7F7", with (h, c) blue (245, 85),
#   terracotta (28, 95), indigo (275, 85), coral (14, 110), jade (160, 55),
#   slate (240, 28), gold (68, 80), navy (262, 70), ochre (50, 85).
diverging11 <- list(
  Vik = c("#002E60", "#005488", "#2D7CAD", "#7CA4C9", "#B8CCE3", "#F1F1F1",
          "#DBC7B1", "#BB9B70", "#966F1E", "#6C4500", "#3E2000"),
  Cork = c("#00294D", "#13507C", "#4879A9", "#87A2C5", "#BECBDF", "#F1F1F1",
           "#BBD0B9", "#82AA7E", "#46833E", "#1C580E", "#002F00"),
  `Purple-Brown` = c("#312A56", "#5B528F", "#867BCD", "#B1A9EA", "#D9D5FB",
                     "#F9F9F9", "#F6D2BE", "#DDA57E", "#B8773A", "#7F4F21",
                     "#492900"),
  `Green-Brown` = c("#004B40", "#007D6F", "#00AB9C", "#6CCFC3", "#BAEAE4",
                    "#F6F6F6", "#F3DEC6", "#DBB98C", "#B98E45", "#886204",
                    "#533600"),
  teal_pink = c("#0C4B61", "#247679", "#3CA191", "#6CC5B0", "#B5E2D7",
                "#FFFFFF", "#F5CFDA", "#EC9FB6", "#D97393", "#BB4B74",
                "#9D2454"),
  purple_gold = c("#381A4E", "#502E66", "#68417F", "#8F6FA3", "#C7B7D1",
                  "#FFFFFF", "#F1DDBC", "#E4BB7A", "#D09D4D", "#B68133",
                  "#9C661A"),
  green_orange = c("#174E33", "#2B794F", "#40A46B", "#6FC793", "#B7E3C9",
                   "#FFFFFF", "#F7D0AE", "#F0A15E", "#D67932", "#AB5729",
                   "#7F3621"),
  nejm_div = c("#023F66", "#025285", "#0167A4", "#558AC2", "#AABFDC",
               "#F7F7F7", "#E9AD9F", "#CE644E", "#AB3625", "#8A2A1D",
               "#6B1F15"),
  jama_div = c("#005773", "#007399", "#0091C0", "#5EB1DC", "#B1D3E9",
               "#F7F7F7", "#F4CCAD", "#E7A367", "#CA8037", "#A3641E",
               "#7E4801"),
  npg_teal_div = c("#005747", "#007360", "#009079", "#54B19C", "#A9D4C8",
                   "#F7F7F7", "#FBB5A5", "#F07159", "#D2422C", "#AB311D",
                   "#85200D"),
  blue_amber = c("#184D8D", "#3070B5", "#4891DA", "#91CEF4", "#D3ECFA",
                 "#F7F7F7", "#FCEAD1", "#F8CB8B", "#E0831C", "#B7620F",
                 "#8D4103"),
  blue_burgundy = c("#184D8D", "#3070B5", "#4891DA", "#91CEF4", "#D3ECFA",
                    "#F7F7F7", "#F9DCE6", "#F2A9BF", "#C94A6E", "#A33054",
                    "#7B1539"),
  blue_terracotta = c("#004888", "#006ABA", "#008DDC", "#9FC4F2", "#DDE9FB",
                      "#F7F7F7", "#FEE2DB", "#F4B19B", "#D1692C", "#A84500",
                      "#772A00"),
  indigo_coral = c("#4F2D8C", "#724CBF", "#9473E0", "#C7B9F4", "#EAE5FB",
                   "#F7F7F7", "#FFE0DF", "#FFAAA7", "#E35850", "#B92F23",
                   "#841507"),
  jade_indigo = c("#005135", "#007652", "#009A76", "#93CDB8", "#D9EDE5",
                  "#F7F7F7", "#EAE5FB", "#C7B9F4", "#9473E0", "#724CBF",
                  "#4F2D8C"),
  slate_gold = c("#2D4459", "#4A6680", "#6F89A3", "#B5C2D1", "#E4E9EE",
                 "#F7F7F7", "#F0E7D5", "#D4BF88", "#A48400", "#7F6100",
                 "#574000"),
  navy_ochre = c("#303D7F", "#4E5DAF", "#7480D1", "#B9BEEC", "#E5E7F8",
                 "#F7F7F7", "#F6E5D7", "#E3B98E", "#B97A00", "#925700",
                 "#663800"),
  blue_jade = c("#004888", "#006ABA", "#008DDC", "#9FC4F2", "#DDE9FB",
                "#F7F7F7", "#D9EDE5", "#93CDB8", "#009A76", "#007652",
                "#005135")
)
clash <- names(diverging11)[tolower(names(diverging11)) %in% tolower(names(palette_list))]
if (length(clash)) {
  stop("Diverging palette names already registered: ", paste(clash, collapse = ", "),
       call. = FALSE)
}
for (nm in names(diverging11)) {
  attr(diverging11[[nm]], "type") <- "continuous"
  palette_list[[nm]] <- diverging11[[nm]]
}

# --- Summary ---
missing_collections <- names(source_counts)[source_counts == 0L]
if (length(missing_collections)) {
  stop("Missing palette source collections: ",
       paste(missing_collections, collapse = ", "), call. = FALSE)
}
message("\nTotal palettes: ", length(palette_list))
message("Discrete: ", sum(sapply(palette_list, function(x) attr(x, "type") == "discrete")))
message("Continuous: ", sum(sapply(palette_list, function(x) attr(x, "type") == "continuous")))

# --- Save ---
validate_palettes(palette_list, "Generated palettes")
missing_names <- setdiff(previous_names, names(palette_list))
if (length(missing_names)) {
  stop("Rebuild would remove registered palettes: ",
       paste(missing_names, collapse = ", "), call. = FALSE)
}
(function() {
  temporary <- tempfile(pattern = "palette_list-", tmpdir = dirname(output_file),
                        fileext = ".rda")
  on.exit(unlink(temporary), add = TRUE)
  save(palette_list, file = temporary, compress = "xz")
  saved <- new.env(parent = emptyenv())
  if (!identical(load(temporary, envir = saved), "palette_list") ||
      !identical(saved[["palette_list"]], palette_list)) {
    stop("Saved palette data do not match generated palettes.", call. = FALSE)
  }
  if (!file.rename(temporary, output_file)) {
    stop("Failed to replace palette data: ", output_file, call. = FALSE)
  }
})()
message("Saved to ", output_file)
