test_that("palette viewer label switches reject dimensional logical storage", {
  for (flag in c(TRUE, FALSE)) {
    expect_error(pal_show(c("red", "blue"), label = matrix(flag), output = "gg"), "label")
    expect_error(pal_show("lancet", label = matrix(flag), output = "gg"), "label")
  }
  expect_s3_class(pal_show(c("red", "blue"), label = FALSE, output = "gg"), "ggplot")
})

test_that("pal_show_brewer displays selected Brewer palettes", {
  p <- pal_show_brewer(
    palette = c("Set1", "Blues"),
    n = 5,
    output = "gg"
  )

  expect_s3_class(p, "ggplot")
  expect_identical(
    as.character(p$data$palette),
    c(rep("Set1", 5), rep("Blues", 5))
  )
  expect_identical(
    p$data$color[seq_len(5)],
    RColorBrewer::brewer.pal(5, "Set1")
  )
})

test_that("pal_show_hcl displays selected HCL palettes", {
  p <- pal_show_hcl(
    palette = c("Dark 3", "Viridis"),
    n = 5,
    output = "gg"
  )

  expect_s3_class(p, "ggplot")
  expect_identical(
    as.character(p$data$palette),
    c(rep("Dark 3", 5), rep("Viridis", 5))
  )
  expect_identical(
    p$data$color[seq_len(5)],
    grDevices::hcl.colors(5, "Dark 3")
  )
})

test_that("pal_show_hcl displays all HCL palettes by default", {
  p <- pal_show_hcl(output = "gg")

  expect_s3_class(p, "ggplot")
  expect_setequal(
    unique(as.character(p$data$palette)),
    grDevices::hcl.pals()
  )
})

test_that("pal_show_viridis displays selected viridis palettes", {
  p <- pal_show_viridis(
    palette = c("viridis", "plasma"),
    n = 5,
    output = "gg"
  )

  expect_s3_class(p, "ggplot")
  expect_identical(
    as.character(p$data$palette),
    c(rep("viridis", 5), rep("plasma", 5))
  )
  expect_identical(
    p$data$color[seq_len(5)],
    scales::viridis_pal(option = "viridis")(5)
  )
})

test_that("pal_show_ggsci displays selected ggsci palettes", {
  skip_if_not_installed("ggsci")

  p <- pal_show_ggsci(
    palette = c("ggsci_npg_nrc", "ggsci_aaas_default"),
    n = 5,
    output = "gg"
  )

  expect_s3_class(p, "ggplot")
  expect_identical(
    as.character(p$data$palette),
    c(rep("ggsci_npg_nrc", 5), rep("ggsci_aaas_default", 5))
  )
  expect_identical(
    p$data$color[seq_len(5)],
    substr(ggsci::pal_npg("nrc")(5), 1, 7)
  )
})

test_that("pal_show sizes the Colours column from the longest palette", {
  skip_if_not_installed("gt")

  # Set1 has 9 colours, Paired has 12; 20px per swatch plus the gt cell padding.
  invisible(capture.output(one <- pal_show("Set1", output = "gt")))
  invisible(capture.output(two <- pal_show(c("Set1", "Paired"), output = "gt")))

  expect_match(gt::as_raw_html(one), '<col[^>]*width:\\s*190px;')
  expect_match(gt::as_raw_html(two), '<col[^>]*width:\\s*250px;')
})

test_that("pal_show sizes the Colours column from the drawn swatches", {
  skip_if_not_installed("gt")

  invisible(capture.output(
    tbl <- pal_show("Paired", max_colors = 6, output = "gt")))

  expect_match(gt::as_raw_html(tbl), '<col[^>]*width:\\s*130px;')
})

test_that("pal_show keeps a fixed Colours swatch width", {
  skip_if_not_installed("gt")

  invisible(capture.output(tbl <- pal_show("Set1", output = "gt")))
  html <- gt::as_raw_html(tbl)

  expect_match(html, "display:inline-block;width:20px;")
})

test_that("palette catalogue HTML respects changed and hidden column widths", {
  skip_if_not_installed("xml2")
  widths <- function(tbl) {
    doc <- xml2::read_html(gt::as_raw_html(tbl))
    styles <- xml2::xml_attr(xml2::xml_find_all(doc, "//colgroup/col"), "style")
    sub("^width:\\s*([^;]+);$", "\\1", styles)
  }
  tbl <- pal_show("Set1", max_colors = 3)
  expect_identical(widths(tbl), c("180px", "80px", "70px", "90px"))
  resized <- gt::cols_width(tbl, palette ~ gt::px(90))
  expect_identical(widths(resized), c("90px", "80px", "70px", "90px"))
  expect_identical(widths(gt::cols_width(tbl, palette ~ gt::pct(28)))[[1L]], "28%")
  hidden <- gt::cols_hide(tbl, columns = "preview")
  expect_identical(widths(hidden), c("180px", "80px", "70px"))
})

test_that("palette catalogue LaTeX wraps columns and repeats headers across pages", {
  name <- "R&D%_long-name"
  tbl <- pal_show(stats::setNames(list(c("#11223380", "#FFFFFF00")), name))
  latex <- as.character(gt::as_latex(tbl))
  expect_match(latex, "\\begin{longtable}", fixed = TRUE)
  expect_match(latex, "0.28\\linewidth", fixed = TRUE)
  expect_match(latex, "\\endhead", fixed = TRUE)
  expect_match(latex, "R\\&D\\%\\_\\allowbreak{}long-\\allowbreak{}name", fixed = TRUE)
  expect_match(latex, "\\#11223380 \\#FFFFFF00", fixed = TRUE)
  expect_identical(tbl[["_data"]][["palette"]], name)
  expect_match(gt::as_raw_html(tbl), "R&amp;D%_long-name", fixed = TRUE)
})

test_that("palette catalogue wraps large requested counts in HTML", {
  tbl <- pal_show(c("Set1", "viridis"), n = .Machine$integer.max)
  expect_identical(tbl[["_data"]][["n_colors"]], rep("20 / 2147483647", 2L))
  html <- gt::as_raw_html(tbl)
  cells <- regmatches(html, gregexpr(
    '<td[^>]*headers="n_colors"[^>]*>[^<]*</td>', html
  ))[[1L]]
  expect_length(cells, 2L)
  expect_identical(grepl("overflow-wrap:\\s*anywhere", cells), c(TRUE, TRUE))
  expect_identical(grepl("20 / 2147483647", cells, fixed = TRUE), c(TRUE, TRUE))
})

test_that("pal_show resamples each palette to n colours", {
  # truncation and interpolation both follow pal_get()'s rules
  p3 <- pal_show(c("Set1", "lancet"), n = 3, output = "gg")
  expect_identical(nrow(p3$data), 6L)
  expect_identical(p3$data$color[seq_len(3)], pal_get("Set1", n = 3))

  # Set1 only has 9 colours, so 12 is interpolated
  p12 <- pal_show("Set1", n = 12, output = "gg")
  expect_identical(nrow(p12$data), 12L)
  expect_identical(p12$data$color, pal_get("Set1", n = 12))
})

test_that("pal_show keeps max_colors as a display cap on top of n", {
  skip_if_not_installed("gt")

  invisible(capture.output(
    tbl <- pal_show("Set1", n = 30, max_colors = 6, output = "gt")))
  html <- gt::as_raw_html(tbl)

  # six swatches drawn out of the thirty the resampling produced
  expect_match(html, '<col[^>]*width:\\s*130px;')
  expect_match(html, ">6 / 30</td>")
  # resampling must not lose the registry's palette type
  expect_match(html, ">discrete</td>")
})

test_that("pal_show applies n in colour vector mode too", {
  p <- pal_show(pal_paraSC, n = 4, output = "gg")

  expect_identical(nrow(p$data), 4L)
  expect_identical(p$data$color, unname(pal_paraSC[seq_len(4)]))
  # truncation keeps the names that pal_get() drops, so labels stay meaningful
  expect_identical(p$data$label, names(pal_paraSC)[seq_len(4)])
})

test_that("pal_show displays palettes in the console", {
  output <- capture.output(
    pal_show("Set1", max_colors = 3, output = "console")
  )

  # a section rule per palette, no "===" banner
  rule <- strrep(cli::symbol$line, 2)
  expect_true(any(startsWith(output,
                             paste(rule, "Set1 (3 / 9 colours, discrete) "))))
  expect_false(any(grepl("===", output, fixed = TRUE)))
})

test_that("pal_show reports drawn and available colours when it truncates", {
  skip_if_not_installed("gt")

  # pals_polychrome36 holds 36 colours, max_colors draws 20 of them
  invisible(capture.output(cut <- pal_show(pattern = "polychrome", output = "gt")))
  invisible(capture.output(whole <- pal_show("Set1", output = "gt")))

  expect_match(gt::as_raw_html(cut), ">20 / 36</td>")
  # an untruncated palette keeps the plain count
  expect_match(gt::as_raw_html(whole), ">9</td>")
})

test_that("pal_show rejects an index that selects nothing", {
  expect_error(pal_show(pattern = "^Set", index = 50), "index")
  expect_error(pal_show(pattern = "^Set", index = 50, output = "gg"), "index")
  expect_error(pal_show(pattern = "^Set", index = 50, output = "console"), "index")
})

test_that("pal_show warns about palette names it does not know", {
  invisible(capture.output(
    expect_warning(pal_show(c("Set1", "Blus"), output = "gt"), "Blus")))
  # nothing usable left is still an error
  expect_error(pal_show("Blus"), "No matching palettes")
})

test_that("pal_show lays colour vectors out on one row unless told otherwise", {
  invisible(capture.output(
    auto <- pal_show(grDevices::rainbow(30), output = "gg")))
  invisible(capture.output(
    wrapped <- pal_show(grDevices::rainbow(30), ncol = 5, output = "gg")))

  expect_length(unique(auto$data$row_idx), 1L)
  expect_length(unique(wrapped$data$row_idx), 4L)
})

test_that("pal_show displays colour vectors in the console", {
  output <- capture.output(
    pal_show(c("#FF0000", "#00FF00"), output = "console")
  )

  expect_match(paste(output, collapse = "\n"), "#FF0000")
  expect_true(any(startsWith(output,
                             paste(strrep(cli::symbol$line, 2), "2 colours "))))
})

test_that("show_color follows the terminal's colour depth", {
  op <- options(cli.num_colors = 16777216)
  on.exit(options(op), add = TRUE)
  true_col <- capture.output(show_color("#2166AC"))

  options(cli.num_colors = 256)
  paletted <- capture.output(show_color("#2166AC"))

  # Older cli renderers retain indexed output even on true-colour terminals.
  expected <- if (getNamespaceVersion("cli") < "3.1.0") "48;5;" else "48;2;33;102;172"
  expect_match(paste(true_col, collapse = ""), expected, fixed = TRUE)
  # 256-colour terminals keep the indexed escape they always had
  expect_match(paste(paletted, collapse = ""), "48;5;", fixed = TRUE)
})

test_that("show_color prints an R expression for the displayed colours", {
  output <- capture.output(
    show_color(c("#FF0000", "#00FF00"))
  )

  expect_match(
    paste(output, collapse = "\n"),
    'c\\("#FF0000", "#00FF00"\\)'
  )
})

test_that("palette source wrappers support console output", {
  brewer_output <- capture.output(
    pal_show_brewer("Set1", n = 3, output = "console")
  )
  hcl_output <- capture.output(
    pal_show_hcl("Dark 3", n = 3, output = "console")
  )
  skip_if_not_installed("ggsci")
  ggsci_output <- capture.output(
    pal_show_ggsci("ggsci_npg_nrc", n = 3, output = "console")
  )
  viridis_output <- capture.output(
    pal_show_viridis("viridis", n = 3, output = "console")
  )

  rule <- strrep(cli::symbol$line, 2)
  expect_true(any(startsWith(brewer_output, paste(rule, "Set1 ("))))
  expect_true(any(startsWith(hcl_output, paste(rule, "Dark 3 ("))))
  expect_true(any(startsWith(ggsci_output, paste(rule, "ggsci_npg_nrc ("))))
  expect_true(any(startsWith(viridis_output, paste(rule, "viridis ("))))
})

test_that("pal_heat holds eleven five-colour diverging gradients", {
  expect_length(pal_heat, 11L)
  expect_true(all(vapply(pal_heat, length, integer(1)) == 5L))
  expect_true(all(grepl("^#[0-9a-fA-F]{6}$", unlist(pal_heat))))
  # every gradient turns over at white
  expect_true(all(vapply(pal_heat, function(p) p[3], character(1)) == "#ffffff"))

  # blue_red is RdBu at 7 classes, reversed, with white for its grey midpoint
  rdbu <- tolower(RColorBrewer::brewer.pal(7, "RdBu"))
  expect_identical(pal_heat$blue_red,
                   c(rdbu[7], rdbu[6], "#ffffff", rdbu[2], rdbu[1]))
})

test_that("palette_list registers eleven-colour diverging palettes by name", {
  # Cool colours first, as their sources give them.
  expected <- list(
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
  for (nm in names(expected)) {
    expect_identical(attr(palette_list[[nm]], "type"), "continuous", info = nm)
    expect_identical(pal_get(nm), expected[[nm]], info = nm)
    expect_identical(pal_get(nm, reverse = TRUE), rev(expected[[nm]]), info = nm)
    capture.output(listed <- pal_list(pattern = paste0("^", nm, "$"), show = FALSE))
    expect_named(listed, nm)
  }
  # No two registered names differ only in case.
  expect_identical(anyDuplicated(tolower(names(palette_list))), 0L)
  # The pal_heat names resolve to their 11-colour ramps; pal_heat keeps 5.
  for (nm in c("teal_pink", "purple_gold", "green_orange")) {
    expect_identical(pal_get(nm), pal_get(pal_heat[[nm]], n = 11), info = nm)
    expect_length(pal_heat[[nm]], 5L)
  }
})

test_that("pal_get takes a colour vector as well as a registered name", {
  cols <- c("#2166ac", "#ffffff", "#b2182b")

  expect_identical(pal_get(cols), cols)
  expect_length(pal_get(cols, n = 7), 7L)
  # interpolation keeps the two ends (colorRampPalette upper-cases its hex)
  expect_identical(tolower(pal_get(cols, n = 7)[c(1, 7)]), cols[c(1, 3)])
  expect_identical(pal_get(cols, reverse = TRUE), rev(cols))
  # `x` maps level by level
  expect_identical(pal_get(cols, x = c("a", "b", "c")),
                   stats::setNames(cols, c("a", "b", "c")))

  # a single literal colour is taken as such, a typo still is not
  expect_identical(pal_get("red"), "red")
  expect_identical(pal_get("#FF0000"), "#FF0000")
  expect_error(pal_get("Blus"), "not found")
  # names that are not colours are rejected rather than passed to the ramp
  expect_error(pal_get(c("Paired", "Blues")), "colour")

  # the registry path is untouched
  expect_length(pal_get("Paired", n = 5), 5L)
})

test_that("pal_get maps over a list of palettes", {
  out <- pal_get(pal_heat, n = 3)

  expect_type(out, "list")
  expect_named(out, names(pal_heat))
  expect_true(all(vapply(out, length, integer(1)) == 3L))
  expect_identical(out$blue_red, pal_get(pal_heat$blue_red, n = 3))
  expect_identical(pal_get(pal_heat)$purple_teal, pal_heat$purple_teal)

  expect_error(pal_get(list(c("#000000", "#ffffff"))), "named")
  expect_error(pal_get(list(a = 1:3)), "character")
})

test_that("pal_get keeps transparency when it interpolates", {
  expect_identical(pal_get("#FF000080", n = 2), rep("#FF000080", 2))
  expect_identical(pal_get(c("#FF000080", "#0000FF80"), n = 3),
                   c("#FF000080", "#7F007F80", "#0000FF80"))
  expect_identical(unname(pal_get("#FF000080", x = c("a", "b", "c"))), rep("#FF000080", 3))

  # Opaque colours stay six digits, and `alpha` still overrides.
  expect_identical(pal_get("red", n = 2), rep("#FF0000", 2))
  expect_identical(nchar(pal_get("lancet", n = 20)), rep(7L, 20))
  expect_identical(pal_get("#FF000080", n = 2, alpha = 0.25), rep("#FF000040", 2))
})

test_that("pal_get takes NULL for the plot functions' default colours", {
  expect_identical(pal_get(NULL), as.character(pal_lancet))
  expect_identical(pal_get(NULL, n = 3), as.character(pal_lancet)[1:3])
  expect_identical(pal_get(NULL, n = 20), pal_get("lancet", n = 20))
  # Leaving the argument out keeps its own default.
  expect_identical(pal_get(n = 2), pal_get("Paired", n = 2))
})

test_that("pal_get accepts every colour R can draw", {
  expect_identical(pal_get("#F00"), "#F00")
  expect_identical(pal_get("transparent"), "transparent")
  expect_identical(pal_get("light blue", n = 2), rep("#ADD8E6", 2))
  expect_identical(pal_get(c("transparent", "#F00")), c("transparent", "#F00"))

  # Not a colour: a string of digits would be a position in palette().
  for (bad in c("2", "", "notacolor", NA_character_)) {
    expect_error(pal_get(bad), "not found")
  }
  expect_error(pal_get(c("red", "2")), "Not a colour")
})

test_that("pal_get explains an unknown name in one error", {
  expect_error(pal_get("lanct"), "Did you mean.*lancet")
  expect_error(pal_get("LANCET"), "Did you mean.*lancet")
  expect_error(pal_get("reds"), "Did you mean.*Reds")
  expect_error(pal_get("kelly"), "pal_other\\$kelly")
  expect_error(pal_get("blue_red"), "pal_heat\\$blue_red")

  # No separate message, and no regular expression behind the search.
  expect_no_message(tryCatch(pal_get("LANCET"), error = function(e) NULL))
  expect_no_warning(tryCatch(pal_get("("), error = function(e) NULL))
  expect_error(pal_get("("), "not found")

  # Nothing to suggest for these.
  for (bad in c("", NA_character_, "zzzzzzzzzz")) {
    msg <- tryCatch(pal_get(bad), error = conditionMessage)
    expect_match(msg, "not found")
    expect_no_match(msg, "Did you mean")
  }
})

test_that("pal_get checks n, reverse and alpha", {
  for (bad in list(2.5, -1, NA, c(1, 2), "2", Inf, TRUE)) {
    expect_error(pal_get("lancet", n = bad), "`n` must be")
  }
  for (bad in list(2, -1, NA, c(0.1, 0.2), "a")) {
    expect_error(pal_get("lancet", n = 2, alpha = bad), "`alpha` must be")
  }
  for (bad in list(NA, "yes", c(TRUE, FALSE))) {
    expect_error(pal_get("lancet", n = 2, reverse = bad), "`reverse` must be")
  }
  # The list form goes through the same checks.
  expect_error(pal_get(pal_heat, n = -1), "`n` must be")

  expect_identical(pal_get("lancet", n = 0), character())
  expect_identical(pal_get("lancet", n = 2L), as.character(pal_lancet)[1:2])
  expect_identical(pal_get("lancet", n = 1, alpha = 0), "#00468B00")
  expect_identical(pal_get("lancet", n = 1, alpha = 1), "#00468BFF")
})

test_that("pal_get names the colours it maps to a discrete x", {
  lancet <- as.character(pal_lancet)
  expect_identical(pal_get("lancet", x = c("A", "B", "C")),
                   stats::setNames(lancet[1:3], c("A", "B", "C")))

  # Order of appearance, factor levels with unused ones, no missing values.
  expect_named(pal_get("lancet", x = c("B", "A", "B")), c("B", "A"))
  expect_named(pal_get("lancet", x = c("A", NA, "B")), c("A", "B"))
  expect_named(pal_get("lancet", x = factor(c("b", NA), levels = c("b", "a", "c"))),
               c("b", "a", "c"))
  expect_named(pal_get("lancet", x = c(TRUE, FALSE)), c("TRUE", "FALSE"))
  expect_named(pal_get("lancet", x = paste0("L", 1:20)), paste0("L", 1:20))

  # Names survive `reverse` and `alpha`, and the list form.
  expect_identical(pal_get("lancet", x = c("A", "B"), reverse = TRUE),
                   stats::setNames(lancet[2:1], c("A", "B")))
  expect_named(pal_get("lancet", x = c("A", "B"), alpha = 0.5), c("A", "B"))
  expect_named(pal_get(pal_heat, x = c("A", "B"))$blue_red, c("A", "B"))

  # Without `x` the colours stay unnamed.
  expect_null(names(pal_get("paraSC", n = 2)))

  # The help page's use: each level gets the colour asked for.
  d <- data.frame(v = 1:2, g = factor(c("A", "B")))
  p <- ggplot2::ggplot(d, ggplot2::aes(v, v, colour = g)) +
    ggplot2::geom_point() +
    ggplot2::scale_colour_manual(values = pal_get(c("#111111", "#222222"), x = c("B", "A")))
  expect_identical(ggplot2::layer_data(p)$colour, c("#222222", "#111111"))
})

test_that("pal_get places a numeric x along the palette by value", {
  # Evenly along the palette; `n` alone takes the first colours of a long one.
  three <- grDevices::colorRampPalette(palette_list$viridis)(3)

  # Evenly spaced increasing values return what they did.
  expect_identical(pal_get("viridis", x = c(1, 2, 3)), three)
  expect_identical(pal_get("viridis", x = 1:3), three)

  # The values decide, not the positions.
  expect_identical(pal_get("viridis", x = c(3, 2, 1)), rev(three))
  skewed <- pal_get("viridis", x = c(1, 100, 2))
  expect_identical(skewed[[2L]], three[[3L]])
  expect_false(identical(skewed[[3L]], three[[2L]]))

  # No place, no colour; one value takes the middle.
  expect_identical(pal_get("viridis", x = c(1, NA, 3)), c(three[[1L]], NA, three[[3L]]))
  expect_identical(pal_get("viridis", x = c(1, Inf, 3)), c(three[[1L]], NA, three[[3L]]))
  expect_identical(pal_get("viridis", x = c(5, 5)), rep(three[[2L]], 2))
  expect_identical(pal_get("viridis", x = c(NA_real_, NA_real_)), rep(NA_character_, 2))
  expect_identical(pal_get("viridis", x = numeric(0)), character())

  # `reverse` flips the scale and leaves each element in its place.
  expect_identical(pal_get("viridis", x = c(1, NA, 3), reverse = TRUE),
                   c(three[[3L]], NA, three[[1L]]))
  expect_identical(pal_get("viridis", x = c(1, 2, 3), alpha = 0.5),
                   ggplot2::alpha(three, 0.5))
  expect_identical(pal_get(c("#FF000080", "#0000FF80"), x = c(1, 0)),
                   c("#0000FF80", "#FF000080"))
  expect_null(names(pal_get("viridis", x = c(a = 1, b = 2))))
})

test_that("pal_get interpolates every registered palette as colorRampPalette does", {
  for (nm in names(palette_list)) {
    cols <- palette_list[[nm]]
    k <- length(cols) + 3L
    expect_identical(pal_get(nm, n = k),
                     as.character(grDevices::colorRampPalette(cols)(k)), info = nm)
  }
})

test_that("pal_get rejects all numeric-string palette indices", {
  indices <- c("2", "02", "2.0", "2e0", "2.5", "1e+0")
  for (n in list(NULL, 0, 1, 3)) {
    for (s in indices) {
      expect_error(pal_get(s, n = n), "not found", info = s)
      expect_error(pal_get(c("red", s), n = n), "Not a colour", info = s)
      expect_error(pal_get(list(custom = c("red", s)), n = n),
                   "custom.*invalid colour", info = s)
    }
  }
  expect_identical(pal_get(c("#F00", "light blue", "transparent")),
                   c("#F00", "light blue", "transparent"))
})

test_that("pal_get maps extreme finite numeric ranges without overflow", {
  cols <- c("black", "white")
  expected <- c("#000000", "#7F7F7F", "#FFFFFF")
  for (limit in c(1e308, .Machine$double.xmax)) {
    x <- c(-limit, 0, limit)
    expect_identical(pal_get(cols, x = x), expected)
    expect_identical(pal_get(cols, x = x, reverse = TRUE), rev(expected))
    expect_identical(pal_get(cols, x = c(limit, NA, -limit, Inf)),
                     c("#FFFFFF", NA, "#000000", NA))
    expect_identical(pal_get(list(custom = cols), x = x, alpha = 0.5),
                     list(custom = c("#00000080", "#7F7F7F80", "#FFFFFF80")))
  }
  expect_identical(pal_get(cols, x = c(0, 5e-324, 1e-323)), expected)
})

test_that("pal_get preserves labelled numeric missing values", {
  skip_if_not_installed("haven")
  x <- haven::labelled_spss(c(1, 2, 90, 95, 99, NA),
                            na_values = 99, na_range = c(90, 95))
  expected <- c("#000000", "#FFFFFF", rep(NA_character_, 4))
  expect_identical(pal_get(c("black", "white"), x = x), expected)
  expect_identical(pal_get(list(custom = c("black", "white")), x = x),
                   list(custom = expected))
  tagged <- haven::labelled(c(1, haven::tagged_na("a"), 2),
                            labels = c(no = 1, yes = 2))
  expect_identical(pal_get(c("black", "white"), x = tagged),
                   c("#000000", NA, "#FFFFFF"))
  expect_identical(pal_get("red", x = haven::labelled_spss(c(99, NA), na_values = 99)),
                   c(NA_character_, NA_character_))
})

test_that("pal_get rejects integer64 mapping before double conversion", {
  # A stored object must be rejected even before bit64 registers its methods.
  stored <- structure(c(0, 0), class = "integer64")
  expect_error(pal_get("viridis", x = stored), "integer64")
  expect_error(pal_get(list(custom = c("black", "white")), x = stored), "integer64")
  skip_if_not_installed("bit64")
  x <- bit64::as.integer64(c("9007199254740992", "9007199254740993", NA))
  expect_error(pal_get("viridis", x = x), "integer64")
})

test_that("pal_get handles stored labelled and integer64 inputs in a fresh process", {
  skip_if_not_installed("haven")
  directory <- withr::local_tempdir()
  fixture <- file.path(directory, "fixture.rds")
  script <- file.path(directory, "cold.R")
  output <- file.path(directory, "result.rds")
  fn <- pal_get
  apply <- .pal_apply
  ramp <- .pal_ramp
  numeric_values <- .pal_numeric_values
  positions <- .pal_numeric_positions
  apply_positions <- .pal_apply_positions
  use_unique <- .pal_use_unique
  env <- new.env(parent = asNamespace("stats"))
  environment(fn) <- env
  environment(apply) <- env
  environment(ramp) <- env
  environment(numeric_values) <- env
  environment(positions) <- env
  environment(apply_positions) <- env
  environment(use_unique) <- env
  env$.pal_apply <- apply
  env$.pal_ramp <- ramp
  env$.pal_numeric_values <- numeric_values
  env$.pal_numeric_positions <- positions
  env$.pal_apply_positions <- apply_positions
  env$.pal_use_unique <- use_unique
  saveRDS(list(fn = fn, libs = .libPaths(),
               x = haven::labelled_spss(c(1, 2, 99, NA), na_values = 99),
               integer64 = structure(c(0, 0), class = "integer64")), fixture)
  writeLines(c(
    "args <- commandArgs(TRUE)",
    "fixture <- readRDS(args[[1]])",
    ".libPaths(fixture[['libs']])",
    "stopifnot(!'haven' %in% loadedNamespaces(), !'bit64' %in% loadedNamespaces())",
    "before <- fixture[['x']]",
    "out <- fixture[['fn']](c('black', 'white'), x = before)",
    "integer64 <- tryCatch(fixture[['fn']]('red', x = fixture[['integer64']]), error = conditionMessage)",
    "saveRDS(list(out = out, unchanged = identical(before, fixture[['x']]), integer64 = integer64), args[[2]])"
  ), script)
  status <- system2(file.path(R.home("bin"), "Rscript"),
    c("--vanilla", shQuote(script), shQuote(fixture), shQuote(output)),
    stdout = TRUE, stderr = TRUE)
  expect_null(attr(status, "status"), info = paste(status, collapse = "\n"))
  if (is.null(attr(status, "status"))) {
    out <- readRDS(output)
    expect_identical(out$out, c("#000000", "#FFFFFF", NA, NA))
    expect_true(out$unchanged)
    expect_match(out$integer64, "integer64")
  }
})

test_that("pal_get excludes explicit missing factor levels", {
  x <- factor(c("b", NA, "a"), levels = c("b", "a", "unused", NA), exclude = NULL)
  expected <- c(b = "#00468BFF", a = "#ED0000FF", unused = "#42B540FF")
  before <- x
  expect_identical(pal_get("lancet", x = x), expected)
  expect_identical(pal_get("lancet", x = x, reverse = TRUE),
                   stats::setNames(rev(unname(expected)), names(expected)))
  expect_identical(pal_get(list(custom = pal_lancet), x = x), list(custom = expected))
  only_missing <- factor(NA, levels = NA_character_, exclude = NULL)
  expect_length(pal_get("lancet", x = only_missing), 0L)
  expect_identical(x, before)
  literal_na <- factor(c("NA", NA), levels = c("NA", NA), exclude = NULL)
  expect_named(pal_get("lancet", x = literal_na), "NA")
})

test_that("pal_get validates long repeated colour vectors without changing diagnostics", {
  cols <- rep(c("ReD", "light blue", "#F00", "#00F8", "transparent"), 300L)
  expect_identical(pal_get(cols, n = 3), c("ReD", "light blue", "#F00"))
  expect_identical(pal_get(list(custom = cols), n = 3),
                   list(custom = c("ReD", "light blue", "#F00")))
  cols[c(2L, 1000L, length(cols))] <- c("badfirst", "badlast", "badfirst")
  for (palette in list(cols, list(custom = cols))) {
    error <- tryCatch(pal_get(palette, n = 1), error = identity)
    expect_s3_class(error, "error")
    bad <- regmatches(conditionMessage(error),
                      gregexpr("badfirst|badlast", conditionMessage(error)))[[1L]]
    expect_identical(bad, c("badfirst", "badlast", "badfirst"))
  }
})

test_that("pal_get reports invalid colours across blocks in original order", {
  cols <- sprintf("#%06X", seq_len(800L))
  cols[c(1L, 330L, length(cols))] <- c("badfirst", "badlast", "badfirst")
  for (palette in list(cols, list(custom = cols))) {
    error <- tryCatch(pal_get(palette, n = 1), error = identity)
    expect_s3_class(error, "error")
    bad <- regmatches(conditionMessage(error),
                      gregexpr("badfirst|badlast", conditionMessage(error)))[[1L]]
    expect_identical(bad, c("badfirst", "badlast", "badfirst"))
  }
})

test_that("pal_get accepts only plain scalar control values", {
  for (bad in list(matrix(2), array(2, c(1, 1, 1)), structure(2, class = "AsIs"),
                   structure(2, class = "integer64"), .Machine$integer.max + 1, 1e100)) {
    expect_error(pal_get("red", n = bad, x = "A"), "`n` must be")
  }
  for (bad in list(matrix(0.5), structure(0.5, class = "AsIs"),
                   structure(0.5, class = "integer64"))) {
    expect_error(pal_get("red", alpha = bad), "`alpha` must be")
  }
  for (bad in list(matrix(TRUE), structure(TRUE, class = "AsIs"))) {
    expect_error(pal_get(c("red", "blue"), reverse = bad), "`reverse` must be")
  }
  expect_identical(pal_get("red", n = c(count = 2)), c("#FF0000", "#FF0000"))
  expect_identical(pal_get("red", alpha = c(opacity = 0.5)), "#FF000080")
  expect_identical(pal_get(c("red", "blue"), reverse = c(flip = TRUE)), c("blue", "red"))
})

test_that("pal_get rejects stored scalar classes before their methods are loaded", {
  directory <- withr::local_tempdir()
  fixture <- file.path(directory, "fixture.rds")
  script <- file.path(directory, "cold.R")
  output <- file.path(directory, "result.rds")
  fn <- pal_get
  apply <- .pal_apply
  env <- new.env(parent = asNamespace("stats"))
  environment(fn) <- env
  environment(apply) <- env
  env$.pal_apply <- apply
  saveRDS(list(fn = fn, n = structure(2, class = "integer64"),
               alpha = structure(0.5, class = "integer64")), fixture)
  writeLines(c(
    "args <- commandArgs(TRUE)",
    "fixture <- readRDS(args[[1]])",
    "stopifnot(!'bit64' %in% loadedNamespaces())",
    "n <- tryCatch(fixture[['fn']]('red', n = fixture[['n']]), error = conditionMessage)",
    "alpha <- tryCatch(fixture[['fn']]('red', alpha = fixture[['alpha']]), error = conditionMessage)",
    "saveRDS(list(n = n, alpha = alpha), args[[2]])"
  ), script)
  status <- system2(file.path(R.home("bin"), "Rscript"),
    c("--vanilla", shQuote(script), shQuote(fixture), shQuote(output)), stdout = TRUE, stderr = TRUE)
  expect_null(attr(status, "status"), info = paste(status, collapse = "\n"))
  if (is.null(attr(status, "status"))) {
    out <- readRDS(output)
    expect_match(out$n, "`n` must be")
    expect_match(out$alpha, "`alpha` must be")
  }
})

test_that("pal_get rejects dimensional and list mapping containers", {
  bad_x <- list(matrix(1:4, 2), array(1:4, c(2, 1, 2)), data.frame(a = 1:3),
                 list("A", "B"), list(c("A", "B"), "C"))
  for (x in bad_x) {
    expect_error(pal_get("lancet", x = x), "`x` must be")
    expect_error(pal_get(pal_heat, x = x), "`x` must be")
  }
  for (palette in list(matrix(c("red", "blue"), 1), data.frame(a = c("red", "blue")),
                        array(list("red", "blue"), c(1, 2)))) {
    expect_error(pal_get(palette), "`palette` must be")
  }
  expect_error(pal_get(list(custom = matrix(c("red", "blue"), 1))), "without dimensions")
  expect_identical(pal_get(structure(c("red", "blue"), class = "AsIs")), c("red", "blue"))
})

test_that("pal_get retains existing date and duration mapping classes", {
  date <- as.Date(c("2020-01-01", "2020-01-02"))
  time <- as.POSIXlt(c("2020-01-01", "2020-01-02"), tz = "UTC")
  expected <- c("2020-01-01" = "red", "2020-01-02" = "blue")
  expect_identical(pal_get(c("red", "blue"), x = date), expected)
  expect_identical(pal_get(c("red", "blue"), x = time), expected)
  expect_identical(pal_get(c("red", "blue"), x = as.difftime(c(1, 2), units = "days")),
                   c("1" = "red", "2" = "blue"))
})

test_that("pal_get shares discrete list mappings without changing level order", {
  palettes <- list(warm = c("red", "blue"), cool = c("black", "white"))
  x <- rep(c("B", NA, "A", "B"), 2500L)
  before <- x
  expect_identical(pal_get(palettes, n = 0, x = x, reverse = TRUE, alpha = 0.5),
                   list(warm = c(B = "#0000FF80", A = "#FF000080"),
                        cool = c(B = "#FFFFFF80", A = "#00000080")))
  expect_identical(x, before)
  empty <- stats::setNames(character(), character())
  expect_identical(pal_get(palettes, x = character()), list(warm = empty, cool = empty))
  expect_identical(pal_get(palettes, x = c(NA, NA)), list(warm = empty, cool = empty))
  expect_identical(pal_get(palettes, x = c(FALSE, TRUE, FALSE, NA)),
                   list(warm = c("FALSE" = "red", "TRUE" = "blue"),
                        cool = c("FALSE" = "black", "TRUE" = "white")))
  factor_x <- factor("B", levels = c("A", "B", "unused", NA), exclude = NULL)
  expect_identical(pal_get(palettes, x = factor_x),
                   list(warm = c(A = "#FF0000", B = "#7F007F", unused = "#0000FF"),
                        cool = c(A = "#000000", B = "#7F7F7F", unused = "#FFFFFF")))
})

test_that("pal_get rejects distinct discrete values with colliding names", {
  xs <- list(
    structure(c(0.1, 0.2), class = "Date"),
    as.POSIXct("2020-01-01", tz = "UTC") + c(1, 1.00000025),
    as.difftime(c(1, 1 + .Machine$double.eps), units = "days")
  )
  for (x in xs) {
    for (palette in list(c("red", "blue"), list(custom = c("red", "blue")))) {
      expect_error(pal_get(palette, x = x), "same discrete colour name")
    }
  }
  date <- as.Date("2020-01-01")
  expect_identical(pal_get(c("red", "blue"), x = rep(date, 2)),
                   c("2020-01-01" = "red"))
})

test_that("pal_get retains numeric positions when repeated values share interpolation", {
  cols <- c("#FF000080", "#0000FF40")
  x <- c(2, 0, NA, 1, 2, Inf, 0)
  expected <- c("#0000FF40", "#FF000080", NA, "#7F007F60",
                "#0000FF40", NA, "#FF000080")
  expect_identical(pal_get(cols, x = x), expected)
  expect_identical(pal_get(list(custom = cols), x = x), list(custom = expected))
  expect_identical(pal_get(cols, x = x, reverse = TRUE),
                   c("#FF000080", "#0000FF40", NA, "#7F007F60",
                     "#FF000080", NA, "#0000FF40"))
  expect_identical(pal_get(cols, x = x, alpha = 0.5),
                   c("#0000FF80", "#FF000080", NA, "#7F007F80",
                     "#0000FF80", NA, "#FF000080"))
})

test_that("pal_get reports every invalid repeated colour in input order", {
  cols <- c("badfirst", "red", "badlast", "red", "badfirst")
  for (palette in list(cols, list(custom = cols), structure(cols, class = "AsIs"))) {
    error <- tryCatch(pal_get(palette), error = identity)
    expect_s3_class(error, "error")
    text <- conditionMessage(error)
    bad <- regmatches(text, gregexpr("badfirst|badlast", text))[[1L]]
    expect_identical(bad, c("badfirst", "badlast", "badfirst"))
  }
})

test_that("pal_get rejects non-mapping objects without preliminary warnings", {
  for (x in list(identity, new.env(parent = emptyenv()), expression(A, B),
                 quote(A + B), as.name("A"))) {
    for (palette in list(c("red", "blue"), list(custom = c("red", "blue")))) {
      expect_no_warning(expect_error(pal_get(palette, x = x), "`x` must be"))
    }
  }
  expect_identical(pal_get(c("red", "blue"), x = as.raw(c(1, 2, 1))),
                   c("01" = "red", "02" = "blue"))
  expect_identical(pal_get(c("red", "blue"), x = c(1 + 1i, 1 + 2i)),
                   c("1+1i" = "red", "1+2i" = "blue"))
})

test_that("pal_get treats the literal NA colour as transparent when alpha changes", {
  expect_identical(pal_get("NA", alpha = 0.5), "#FFFFFF80")
  expect_identical(pal_get("NA", n = 1, alpha = 0.5), "#FFFFFF80")
  expect_identical(pal_get("NA", n = 2, alpha = 0.5), rep("#FFFFFF80", 2))
  expect_identical(pal_get(c("NA", "red"), alpha = 0.5),
                   c("#FFFFFF80", "#FF000080"))
  expect_identical(pal_get("NA", x = c("A", "B"), alpha = 0.5),
                   c(A = "#FFFFFF80", B = "#FFFFFF80"))
  expect_identical(pal_get(list(custom = c("NA", "red")), n = 1, alpha = 0.5),
                   list(custom = "#FFFFFF80"))
  expect_identical(pal_get("NA", x = c(0, NA, 1), alpha = 0.5),
                   c("#FFFFFF80", NA, "#FFFFFF80"))
  expect_identical(pal_get("NA", alpha = 0), "#FFFFFF00")
  expect_identical(pal_get("NA", alpha = 1), "NA")
  expect_error(pal_get(NA_character_, alpha = 0.5), "not found")
})

test_that("pal_get retains numeric colours across uneven repetition patterns", {
  sparse <- c(0, 0, seq(0, 2, length.out = 4097))
  out <- pal_get(c("black", "white"), x = sparse)
  expect_identical(out[c(1, 2, 2051, length(out))],
                   c("#000000", "#000000", "#7F7F7F", "#FFFFFF"))

  prefix <- seq(0, 2, length.out = 2048)
  x <- c(prefix, rep(c(0, 2, 1, NA), 1024))
  expected <- rep(c("#000000", "#FFFFFF", "#7F7F7F", NA), 1024)
  out <- pal_get(c("black", "white"), x = x)
  expect_identical(out[c(1, length(prefix))], c("#000000", "#FFFFFF"))
  expect_identical(out[-seq_along(prefix)], expected)
  reversed <- pal_get(c("black", "white"), x = x, reverse = TRUE, alpha = 0.5)
  expect_identical(reversed[-seq_along(prefix)],
                   rep(c("#FFFFFF80", "#00000080", "#7F7F7F80", NA), 1024))
})

test_that("pal_get restores shared numeric list mappings in observation order", {
  palettes <- list(a = c("black", "white"), b = c("#FF000080", "#0000FF40"))
  x <- stats::setNames(rep(c(2, 0, NA, 1, 2, Inf, 0, NaN), 5), paste0("row", 1:40))
  before <- x
  expect_identical(pal_get(palettes, x = x), list(
    a = rep(c("#FFFFFF", "#000000", NA, "#7F7F7F", "#FFFFFF", NA, "#000000", NA), 5),
    b = rep(c("#0000FF40", "#FF000080", NA, "#7F007F60", "#0000FF40", NA, "#FF000080", NA), 5)
  ))
  expect_identical(pal_get(palettes, n = 0, x = x, reverse = TRUE, alpha = 0.5), list(
    a = rep(c("#00000080", "#FFFFFF80", NA, "#7F7F7F80", "#00000080", NA, "#FFFFFF80", NA), 5),
    b = rep(c("#FF000080", "#0000FF80", NA, "#7F007F80", "#FF000080", NA, "#0000FF80", NA), 5)
  ))
  expect_identical(x, before)
  missing <- rep(c(NA_real_, Inf, -Inf, NaN), 4)
  expect_identical(pal_get(palettes, x = missing),
                   list(a = rep(NA_character_, 16), b = rep(NA_character_, 16)))
})

test_that("pal_get adjusts interpolated alpha before restoring repeated observations", {
  cols <- c("#FF000080", "#0000FF40")
  x <- rep(c(0, 2, 1, NA, Inf, 0, 1, 2), 32)
  expect_identical(pal_get(cols, x = x, alpha = 0.5),
                   rep(c("#FF000080", "#0000FF80", "#7F007F80", NA, NA,
                         "#FF000080", "#7F007F80", "#0000FF80"), 32))
  expect_identical(pal_get(cols, x = x, reverse = TRUE, alpha = 0.25),
                   rep(c("#0000FF40", "#FF000040", "#7F007F40", NA, NA,
                         "#0000FF40", "#7F007F40", "#FF000040"), 32))
  expect_identical(pal_get(cols, x = x),
                   rep(c("#FF000080", "#0000FF40", "#7F007F60", NA, NA,
                         "#FF000080", "#7F007F60", "#0000FF40"), 32))
  expect_identical(pal_get("NA", x = rep(c(0, 1, NA), 32), alpha = 0.5),
                   rep(c("#FFFFFF80", "#FFFFFF80", NA), 32))
})

test_that("pal_get preserves near-opaque HEX formatting after expanding repeats", {
  cols <- c("black", "white")
  palettes <- list(gray = cols)
  for (x in list(2, c(2, 2), c(2, 2, 2), c(2, 2, 2, NA), c(2, NA))) {
    midpoint <- rep("#7F7F7F", length(x))
    midpoint[is.na(x)] <- NA_character_
    expected <- ggplot2::alpha(midpoint, 0.9999)
    expect_identical(pal_get(cols, x = x, alpha = 0.9999), expected)
    expect_identical(pal_get(palettes, x = x, alpha = 0.9999),
                     list(gray = expected))
  }
})

test_that("pal_get encodes interpolated alpha with existing rounding and spelling", {
  cols <- c("#FF000000", "#002AFFC0")
  x <- c(-1, NA, 0, 1, 0, 1)
  for (alpha in c(0, 0.5 / 255, 0.5, 254.5 / 255, 0.9999)) {
    expect_identical(pal_get(cols, n = 5, alpha = alpha),
                     ggplot2::alpha(pal_get(cols, n = 5), alpha))
    expect_identical(pal_get(cols, x = x, alpha = alpha, reverse = TRUE),
                     ggplot2::alpha(pal_get(cols, x = x, reverse = TRUE), alpha))
  }
})

test_that("pal_get shares numeric positions without changing per-palette mappings", {
  palettes <- list(opaque = c("black", "white"),
                   translucent = c("#FF000080", "#0000FF40"))
  ordinary <- seq(-1, 1, length.out = 4096L)
  cases <- list(ordinary, c(ordinary, ordinary[1L], NA, Inf),
                c(-1e308, ordinary, 1e308, NA, Inf), c(NA_real_, Inf, NaN))
  for (x in cases) {
    x <- stats::setNames(x, paste0("row", seq_along(x)))
    for (alpha in c(1, 0.5, 0.9999)) {
      expected <- lapply(palettes, pal_get, x = x, reverse = TRUE, alpha = alpha)
      expect_identical(pal_get(palettes, x = x, reverse = TRUE, alpha = alpha),
                       expected)
    }
  }
})

test_that("pal_get diagnoses malformed colour encodings without warnings", {
  bad <- rawToChar(as.raw(c(0xC3, 0x28)))
  Encoding(bad) <- "UTF-8"
  inputs <- list(bad, c("red", bad, "badlast", bad), list(custom = c("red", bad)))
  messages <- c("not found", "Not a colour", "contains invalid colour")
  for (i in seq_along(inputs)) {
    warnings <- character()
    error <- withCallingHandlers(
      tryCatch(pal_get(inputs[[i]]), error = identity),
      warning = function(w) {
        warnings <<- c(warnings, conditionMessage(w))
        invokeRestart("muffleWarning")
      }
    )
    expect_length(warnings, 0L)
    expect_s3_class(error, "rlang_error")
    expect_match(conditionMessage(error), messages[[i]], fixed = TRUE)
    expect_match(conditionMessage(error), "xc3(", fixed = TRUE)
    if (i == 2L) {
      bad_items <- regmatches(conditionMessage(error),
                              gregexpr("xc3|badlast", conditionMessage(error)))[[1L]]
      expect_identical(bad_items, c("xc3", "badlast", "xc3"))
    }
  }
})

test_that("pal_get keeps native spelling and alpha for one-colour ramps", {
  x <- c(1, NA, 0, 0.4, Inf, 0.7)
  for (colour in c("red", "NA", "transparent", "#FF000080")) {
    translucent <- grDevices::col2rgb(colour, alpha = TRUE)[4L, 1L] < 255
    native <- grDevices::colorRampPalette(colour, alpha = translucent)(1L)
    for (alpha in c(1, 0.5, 0.9999)) {
      expected_n <- rep(native, 257L)
      expected_x <- rep(native, length(x))
      expected_x[!is.finite(x)] <- NA_character_
      if (alpha < 1) {
        expected_n <- ggplot2::alpha(expected_n, alpha)
        expected_x <- ggplot2::alpha(expected_x, alpha)
      }
      expect_identical(pal_get(colour, n = 257L, alpha = alpha), expected_n)
      expect_identical(pal_get(colour, x = x, alpha = alpha, reverse = TRUE),
                       expected_x)
    }
  }
})

test_that("pal_get preserves direct alpha spelling and names for repeated colours", {
  cols <- rep(c("ReD", "NA", "#00F8", "transparent"), 400L)
  levels <- paste0("group", seq_along(cols))
  x <- factor(levels, levels = levels)
  rgba <- cols
  rgba[rgba == "NA"] <- "#FFFFFF00"
  one <- rep("red", length(cols))
  for (alpha in c(0, 0.5, 0.9999)) {
    expected <- ggplot2::alpha(rgba, alpha)
    expect_identical(pal_get(cols, alpha = alpha), expected)
    expect_identical(pal_get(list(custom = cols), x = x, reverse = TRUE, alpha = alpha),
                     list(custom = stats::setNames(rev(expected), levels)))
    expect_identical(pal_get(one, alpha = alpha), ggplot2::alpha(one, alpha))
  }
})

test_that("pal_get recycles the midpoint over constant finite values", {
  cols <- c("#FF000080", "#0000FF40")
  x <- rep(c(17, NA, Inf, 17, NaN), 400L)
  expected <- rep(NA_character_, length(x))
  expected[is.finite(x)] <- "#7F007F60"
  for (alpha in c(1, 0.5, 0.9999)) {
    colours <- if (alpha < 1) ggplot2::alpha(expected, alpha) else expected
    expect_identical(pal_get(cols, x = x, alpha = alpha), colours)
    expect_identical(pal_get(cols, x = I(x), reverse = TRUE, alpha = alpha), colours)
    expect_identical(pal_get(list(custom = cols), x = x, reverse = TRUE, alpha = alpha),
                     list(custom = colours))
  }
})

test_that("pal_get rejects digit-leading tokens before native colour decoding", {
  native <- grDevices::col2rgb
  seen <- character()
  testthat::local_mocked_bindings(col2rgb = function(col, ...) {
    digits <- !is.na(col) & grepl("^[0-9]", col, useBytes = TRUE)
    if (any(digits)) {
      seen <<- c(seen, col[digits])
      stop("Digit-leading token reached col2rgb()")
    }
    native(col, ...)
  }, .package = "grDevices")

  overflow <- "2147483647999.99988080000e-3"
  expect_error(pal_get(overflow), "not found")
  expect_error(pal_get(c("red", "2147483648", "0x2", overflow)), "Not a colour")
  expect_error(pal_get(list(custom = c("blue", "2", overflow))), "contains invalid")
  expect_error(pal_get(I(c("red", overflow))), "Not a colour")
  expect_identical(pal_get(c("red", "NA")), c("red", "NA"))
  expect_length(seen, 0L)
})

test_that("pal_get keeps labelled and non-finite gaps in one-colour maps", {
  skip_if_not_installed("haven")
  x <- haven::labelled_spss(c(1, 2, 9, NA_real_, Inf), na_values = 9)
  expected <- c("#FF000080", "#FF000080", NA, NA, NA)
  expect_identical(pal_get("#FF000080", x = x), expected)
  expect_identical(pal_get("#FF000080", x = x, reverse = TRUE, alpha = 0.9999),
                   ggplot2::alpha(expected, 0.9999))
  expect_identical(pal_get("#FF000080", x = x[c(3L, 4L, 5L)]),
                   rep(NA_character_, 3L))
  expect_identical(pal_get("#FF000080", x = x[FALSE]), character())
})

test_that("pal_get keeps medium-cardinality numeric mappings in observation order", {
  palettes <- list(opaque = c("black", "white"),
                   translucent = c("#FF000080", "#0000FF40"))
  grid <- seq(0, 1, length.out = 1000L)
  positions <- (seq_len(64000L) * 37L) %% length(grid) + 1L
  x <- stats::setNames(grid[positions], paste0("row", seq_along(positions)))
  missing <- c(7L, 32000L, 63999L)
  x[missing] <- c(NA_real_, Inf, NaN)
  positions[missing] <- NA_integer_
  before <- x

  for (settings in list(list(reverse = FALSE, alpha = 1),
                       list(reverse = TRUE, alpha = 0.5),
                       list(reverse = FALSE, alpha = 0))) {
    reference <- do.call(pal_get, c(list(palette = palettes, x = grid), settings))
    expected <- lapply(reference, function(cols) cols[positions])
    actual <- do.call(pal_get, c(list(palette = palettes, n = 0, x = x), settings))
    expect_identical(actual, expected)
    expect_identical(do.call(pal_get, c(list(palette = palettes[[1L]], x = x), settings)),
                     expected[[1L]])
    expect_identical(do.call(pal_get, c(list(palette = palettes[[2L]], x = x), settings)),
                     expected[[2L]])
  }
  expect_identical(x, before)
})

test_that("pal_show preserves transparency in colour-vector previews", {
  cols <- c("#FF000080", "transparent", "#00000010")
  invisible(capture.output(p <- pal_show(cols, output = "gg")))
  layers <- ggplot2::ggplot_build(p)$data
  expect_identical(as.character(layers[[1]]$fill),
                   c("#FF000080", "#FFFFFF00", "#00000010"))
  expect_identical(as.character(layers[[2]]$label),
                   c("#FF000080", "#FFFFFF00", "#00000010"))
  expect_identical(layers[[2]]$colour, rep("#000000", 3L))

  invisible(capture.output(tbl <- pal_show(cols, output = "gt")))
  html <- gt::as_raw_html(tbl)
  expect_match(html, "background:\\s*#FF000080;")
  expect_match(html, "background:\\s*#FFFFFF00;")
  expect_match(html, "background:\\s*#00000010;\\s*color:\\s*#000000;")
})

test_that("palette gt previews normalize R colours for CSS", {
  invisible(capture.output(tbl <- pal_show("GdRd", output = "gt")))
  previews <- tbl[["_data"]][["preview"]]
  expect_match(previews, "background:#FFD700;", fixed = TRUE)
  expect_match(previews, "background:#CD0000;", fixed = TRUE)

  invisible(capture.output(custom <- pal_show(
    list(custom = c("light blue", "#F00", "#00000080")), output = "gt")))
  preview <- custom[["_data"]][["preview"]]
  expect_match(preview, "background:#ADD8E6;", fixed = TRUE)
  expect_match(preview, "background:#FF0000;", fixed = TRUE)
  expect_match(preview, "background:#00000080;", fixed = TRUE)
})

test_that("pal_show returns visible graphics without printing internally", {
  for (output in c("gt", "gg")) {
    printed <- capture.output(value <- withVisible(pal_show("Set1", output = output)))
    expect_identical(printed, character())
    expect_true(value$visible)
    printed <- capture.output(value <- withVisible(pal_show(c("red", "blue"), output = output)))
    expect_identical(printed, character())
    expect_true(value$visible)
  }
  printed <- capture.output(value <- withVisible(pal_show("Set1", output = "console")))
  expect_gt(length(printed), 0L)
  expect_false(value$visible)
})

test_that("pal_show renders gt objects in knitted documents", {
  skip_if_not_installed("knitr")
  for (palette in c('"Set1"', 'c("red", "#00000080")')) {
    markdown <- knitr::knit(text = c(
      "```{r, echo=FALSE}",
      sprintf('UtilsR::pal_show(%s, output = "gt")', palette),
      "```"), quiet = TRUE, envir = new.env(parent = globalenv()))
    expect_no_match(markdown, "## <(div|style)")
    expect_match(markdown, "<table", fixed = TRUE)
  }
})

test_that("pal_get validates every colour in a palette list", {
  for (n in list(NULL, 0, 1, 3)) {
    expect_error(pal_get(list(bad = c("red", "notacolor")), n = n),
                 "bad.*notacolor")
    expect_error(pal_get(list(bad = c("red", "2")), n = n), "bad.*2")
    expect_error(pal_get(list(bad = c("red", NA_character_)), n = n), "bad.*NA")
  }
  expect_error(pal_get(stats::setNames(list("red"), NA_character_)), "named")
  expect_error(pal_get(list(a = "red", a = "blue")), "unique")
  expect_identical(pal_get(list(a = c("transparent", "#F00", "light blue"))),
                   list(a = c("transparent", "#F00", "light blue")))
})

test_that("pal_show checks colour counts and layout sizes", {
  for (arg in c("n", "max_colors", "ncol")) {
    bad_values <- list(0, -1, 1.5, NA_real_, TRUE, "2", c(1, 2), matrix(1))
    if (arg != "max_colors") bad_values <- c(bad_values, list(Inf))
    for (bad in bad_values) {
      args <- c(list(palette = c("red", "blue"), output = "console"),
                stats::setNames(list(bad), arg))
      expect_error(do.call(pal_show, args), paste0("`", arg, "`"))
    }
  }
  for (bad in list(NA, NULL, 1, "yes", c(TRUE, FALSE))) {
    expect_error(pal_show("Set1", label = bad, output = "console"), "`label`")
  }
  for (bad in list(0, -1, NA_real_, Inf, "3", TRUE, c(2, 3))) {
    expect_error(pal_show("Set1", label_size = bad, output = "console"), "`label_size`")
  }
  invisible(capture.output(all <- pal_show("Set1", max_colors = Inf, output = "console")))
  expect_length(all[[1]], 9L)
})

test_that("palette viewers reject invalid indices consistently", {
  viewers <- list(
    function(index) pal_show(c("Set1", "Set2"), index = index, output = "console"),
    function(index) pal_show_brewer("Set1", index = index, output = "console"),
    function(index) pal_show_hcl("Dark 3", index = index, output = "console"),
    function(index) pal_show_viridis("viridis", index = index, output = "console")
  )
  if (requireNamespace("ggsci", quietly = TRUE)) {
    viewers <- c(viewers, list(function(index) pal_show_ggsci("npg_nrc", index = index, output = "console")))
  }
  for (viewer in viewers) {
    for (bad in list(NA_real_, 1.5, c(1, 1), "1", TRUE, integer(), 0, -1, Inf)) {
      expect_error(viewer(bad), "`index`")
    }
  }
  invisible(capture.output(one <- pal_show(c("Set1", "Set2"), index = c(1L, 99L), output = "console")))
  expect_named(one, "Set1")
})

test_that("palette name filters reject missing or ambiguous patterns", {
  viewers <- list(
    function(pattern) pal_list(pattern = pattern, show = FALSE),
    function(pattern) pal_show(pattern = pattern, output = "console"),
    function(pattern) pal_show_brewer(pattern = pattern, output = "console"),
    function(pattern) pal_show_hcl(pattern = pattern, output = "console"),
    function(pattern) pal_show_viridis(pattern = pattern, output = "console")
  )
  if (requireNamespace("ggsci", quietly = TRUE)) {
    viewers <- c(viewers, list(function(pattern) {
      pal_show_ggsci(pattern = pattern, output = "console")
    }))
  }
  for (viewer in viewers) {
    for (bad in list(NA, NA_character_, character(), c("Blues", "Reds"),
                     2, list("Blues"), factor("Blues"), matrix("Blues"), "[")) {
      output <- capture.output(expect_error(viewer(bad), "`pattern`"))
      expect_identical(output, character())
    }
  }
})

test_that("pal_list preserves filtered palettes and invisible results", {
  output <- capture.output(result <- withVisible(
    pal_list(pattern = "^blues$", type = "continuous", show = FALSE)
  ))
  expect_identical(result$value, palette_list["Blues"])
  expect_false(result$visible)
  expect_match(paste(output, collapse = "\n"), "Blues")
  expect_message(empty <- withVisible(pal_list("^__none__$", show = FALSE)),
                 "No palettes matched")
  expect_identical(empty$value, list())
  expect_false(empty$visible)
})


test_that("pal_list combines name and type filters in catalogue order", {
  withr::local_options(list(cli.num_colors = 0, cli.width = 80, width = 80))
  selections <- list(all = c("Set1", "ggsci_bs5_blue", "viridis"),
                      continuous = c("ggsci_bs5_blue", "viridis"),
                      discrete = "Set1")
  for (type in names(selections)) {
    expected <- names(palette_list)[names(palette_list) %in% selections[[type]]]
    output <- capture.output(result <- withVisible(pal_list(
      pattern = "^(SET1|VIRIDIS|GGSCI_BS5_BLUE)$", type = type, show = FALSE
    )))
    expect_identical(result$value, palette_list[expected])
    expect_false(result$visible)
    for (key in expected) expect_match(paste(output, collapse = "\n"), key, fixed = TRUE)
  }
  output <- capture.output(expect_message(empty <- withVisible(
    pal_list(pattern = "^Set1$", type = "continuous", show = FALSE)
  ), "No palettes matched"))
  expect_identical(output, character())
  expect_identical(empty$value, list())
  expect_false(empty$visible)
})

test_that("pal_list validates show before matching or printing", {
  for (pattern in c("^Blues$", "^__none__$")) {
    for (bad in list(NA, NULL, logical(), c(TRUE, FALSE), 1, "TRUE",
                     factor("FALSE"), matrix(TRUE))) {
      output <- capture.output(expect_error(
        pal_list(pattern = pattern, show = bad), "`show`"
      ))
      expect_identical(output, character())
    }
  }
  output <- capture.output(result <- withVisible(pal_list("^Blues$", show = TRUE)))
  expect_identical(result$value, palette_list["Blues"])
  expect_false(result$visible)
  expect_match(paste(output, collapse = "\n"), "#F7FBFF", fixed = TRUE)
})

test_that("gradient palettes are discoverable through continuous filters", {
  wanted <- c("ggsci_gsea_default", paste0("ggsci_material_", c(
    "red", "pink", "purple", "deep-purple", "indigo", "blue", "light-blue",
    "cyan", "teal", "green", "light-green", "lime", "yellow", "amber",
    "orange", "deep-orange", "brown", "grey", "blue-grey"
  )))
  invisible(capture.output(pals <- pal_list(
    pattern = "^ggsci_(gsea|material)_", type = "continuous", show = FALSE
  )))
  expect_named(pals, wanted)
  expect_identical(unname(vapply(pals, attr, character(1), "type")),
                   rep("continuous", 20L))
  invisible(capture.output(shown <- pal_show(
    pattern = "^ggsci_(gsea|material)_", type = "continuous",
    output = "console", max_colors = 1
  )))
  expect_named(shown, wanted)
  if (requireNamespace("ggsci", quietly = TRUE)) {
    invisible(capture.output(source <- pal_show_ggsci(
      pattern = "^ggsci_(gsea|material)_", output = "console", max_colors = 1
    )))
    expect_true(all(vapply(source, function(p) identical(attr(p, "type"),
                                                       "continuous"), logical(1))))
  }
})

test_that("console swatches wrap without losing colours or copyable values", {
  cols <- stats::setNames(grDevices::rainbow(11), letters[1:11])
  attr(cols, "type") <- "discrete"
  withr::local_options(list(width = 40, cli.width = 40, cli.num_colors = 0))
  for (depth in c(0, 256, 16777216)) {
    options(cli.num_colors = depth)
    output <- capture.output(result <- withVisible(show_color(cols)))
    plain <- cli::ansi_strip(output)
    swatches <- grepl("^ #[0-9A-F]{6}", plain)
    expect_true(sum(swatches) > 1L)
    expect_true(all(nchar(plain[swatches], type = "width") <= 40L))
    displayed <- unlist(regmatches(plain[swatches],
                                   gregexpr("#[0-9A-F]{6}", plain[swatches])))
    expect_identical(unname(displayed), toupper(unname(as.character(cols))))
    expect_identical(eval(parse(text = plain[!swatches])), cols)
    expect_identical(result$value, cols)
    expect_false(result$visible)
  }
})

test_that("palette rebuilds stop before saving when source packages are absent", {
  script <- normalizePath(test_path("..", "..", "data-raw", "build_palette_list.R"),
                          mustWork = FALSE)
  skip_if_not(file.exists(script))
  work <- withr::local_tempdir()
  writeLines("Package: UtilsR", file.path(work, "DESCRIPTION"))
  withr::local_dir(work)
  isolated <- new.env(parent = globalenv())
  isolated$requireNamespace <- function(...) FALSE
  isolated$save <- function(...) stop("Unexpected attempt to replace palette data")
  expect_error(suppressMessages(sys.source(script, envir = isolated)),
               "Missing palette source packages")
})

test_that("palette rebuilds preserve existing data if registered names disappear", {
  script <- normalizePath(test_path("..", "..", "data-raw", "build_palette_list.R"),
                          mustWork = FALSE)
  skip_if_not(file.exists(script))
  packages <- c("RColorBrewer", "ggsci", "viridis", "rcartocolor", "nord",
                "dichromat", "pals", "colorspace")
  for (pkg in packages) skip_if_not_installed(pkg)
  work <- withr::local_tempdir()
  writeLines("Package: UtilsR", file.path(work, "DESCRIPTION"))
  dir.create(file.path(work, "data"))
  withr::local_dir(work)
  palette_list <- list(required_but_missing = structure(c("red", "blue"),
                                                        type = "discrete"))
  save(palette_list, file = "data/palette_list.rda")
  before <- readBin("data/palette_list.rda", "raw", file.info("data/palette_list.rda")$size)
  expect_error(suppressMessages(sys.source(script, envir = new.env())),
               "Rebuild would remove registered palettes")
  after <- readBin("data/palette_list.rda", "raw", file.info("data/palette_list.rda")$size)
  expect_identical(after, before)
})

test_that("palette rebuilds validate the package root before touching data", {
  script <- normalizePath(test_path("..", "..", "data-raw", "build_palette_list.R"),
                          mustWork = FALSE)
  skip_if_not(file.exists(script))
  work <- withr::local_tempdir()
  dir.create(file.path(work, "data"))
  withr::local_dir(work)
  foreign_payload <- "unrelated existing data"
  target <- "data/palette_list.rda"
  save(foreign_payload, file = target)
  before <- readBin(target, "raw", file.info(target)$size)
  for (description in list(NULL, "Package: AnotherPackage", "Title: No package name",
                            "malformed description")) {
    if (!is.null(description)) writeLines(description, "DESCRIPTION")
    isolated <- new.env(parent = globalenv())
    isolated$requireNamespace <- function(...) stop("Palette generation started")
    expect_error(suppressMessages(sys.source(script, envir = isolated)),
                 "Run this script from the UtilsR package root", fixed = TRUE)
    expect_identical(readBin(target, "raw", file.info(target)$size), before)
  }
})

test_that("palette rebuilds reject invalid existing data before generating palettes", {
  script <- normalizePath(test_path("..", "..", "data-raw", "build_palette_list.R"),
                          mustWork = FALSE)
  skip_if_not(file.exists(script))
  work <- withr::local_tempdir()
  writeLines("Package: UtilsR", file.path(work, "DESCRIPTION"))
  dir.create(file.path(work, "data"))
  withr::local_dir(work)
  target <- "data/palette_list.rda"
  malformed <- list(
    list(foreign_payload = "unrelated existing data"),
    list(foreign_payload = "unrelated existing data",
         palette_list = list(Set1 = structure("red", type = "discrete"))),
    list(palette_list = c("red", "blue")),
    list(palette_list = list()),
    list(palette_list = list(c("red", "blue"))),
    list(palette_list = setNames(list("red", "blue"), c("same", "same"))),
    list(palette_list = list(Set1 = c("red", "blue"))),
    list(palette_list = list(Set1 = structure(matrix(c("red", "blue"), nrow = 1L),
                                             type = "discrete"))),
    list(palette_list = list(Set1 = structure(array(c("red", "blue"), c(1L, 1L, 2L)),
                                             type = "discrete"))),
    list(palette_list = list(Set1 = structure(c("red", "blue"), class = "AsIs",
                                             type = "discrete"))),
    list(palette_list = list(Set1 = structure("invalid-colour", type = "discrete")))
  )
  for (objects in malformed) {
    save(list = names(objects), envir = list2env(objects, parent = emptyenv()),
         file = target)
    before <- readBin(target, "raw", file.info(target)$size)
    isolated <- new.env(parent = globalenv())
    isolated$requireNamespace <- function(...) stop("Palette generation started")
    expect_error(suppressMessages(sys.source(script, envir = isolated)),
                 "[Ee]xisting palette data")
    expect_identical(readBin(target, "raw", file.info(target)$size), before)
  }
})

test_that("palette rebuilds stop when an individual CARTO palette fails", {
  script <- normalizePath(test_path("..", "..", "data-raw", "build_palette_list.R"),
                          mustWork = FALSE)
  skip_if_not(file.exists(script))
  registry <- normalizePath(test_path("..", "..", "data", "palette_list.rda"))
  packages <- c("RColorBrewer", "ggsci", "viridis", "rcartocolor", "nord",
                "dichromat", "pals", "colorspace")
  for (pkg in packages) skip_if_not_installed(pkg)
  original <- rcartocolor::carto_pal
  testthat::local_mocked_bindings(carto_pal = function(n, name, ...) {
    if (name == "Bold") stop("simulated CARTO failure")
    original(n, name, ...)
  }, .package = "rcartocolor")
  for (existing in c(FALSE, TRUE)) {
    local({
      work <- withr::local_tempdir()
      writeLines("Package: UtilsR", file.path(work, "DESCRIPTION"))
      dir.create(file.path(work, "data"))
      withr::local_dir(work)
      target <- "data/palette_list.rda"
      if (existing) file.copy(registry, target)
      before <- if (existing) readBin(target, "raw", file.info(target)$size) else NULL
      expect_error(suppressMessages(sys.source(script, envir = new.env())),
                   "Failed to generate rcartocolor palette 'Bold': simulated CARTO failure")
      if (existing) {
        expect_identical(readBin(target, "raw", file.info(target)$size), before)
      } else {
        expect_false(file.exists(target))
      }
    })
  }
})

test_that("palette rebuilds preserve old data when writing or replacing fails", {
  script <- normalizePath(test_path("..", "..", "data-raw", "build_palette_list.R"),
                          mustWork = FALSE)
  skip_if_not(file.exists(script))
  packages <- c("RColorBrewer", "ggsci", "viridis", "rcartocolor", "nord",
                "dichromat", "pals", "colorspace")
  for (pkg in packages) skip_if_not_installed(pkg)
  for (failure in c("write", "objects", "values", "replace", "none")) {
    local({
      work <- withr::local_tempdir()
      writeLines("Package: UtilsR", file.path(work, "DESCRIPTION"))
      dir.create(file.path(work, "data"))
      withr::local_dir(work)
      target <- "data/palette_list.rda"
      palette_list <- list(Set1 = structure(c("red", "blue"), type = "discrete"))
      save(palette_list, file = target)
      before <- readBin(target, "raw", file.info(target)$size)
      isolated <- new.env(parent = globalenv())
      if (failure == "write") {
        isolated$save <- function(..., file, compress) {
          connection <- base::file(file, open = "wb")
          writeBin(charToRaw("incomplete palette data"), connection)
          close(connection)
          stop("simulated write failure")
        }
      } else if (failure == "objects") {
        isolated$save <- function(..., file, compress) {
          foreign_payload <- "unrelated data"
          base::save(foreign_payload, file = file, compress = compress)
        }
      } else if (failure == "values") {
        isolated$save <- function(..., file, compress) {
          palette_list <- list(wrong = structure("red", type = "discrete"))
          base::save(palette_list, file = file, compress = compress)
        }
      } else if (failure == "replace") {
        isolated$file.rename <- function(...) FALSE
      }
      if (failure == "none") {
        expect_no_error(suppressMessages(sys.source(script, envir = isolated)))
        rebuilt <- new.env(parent = emptyenv())
        expect_identical(load(target, envir = rebuilt), "palette_list")
        expect_identical(rebuilt$palette_list, isolated$palette_list)
        expect_false(identical(readBin(target, "raw", file.info(target)$size), before))
      } else {
        pattern <- switch(failure,
                          write = "simulated write failure",
                          objects = "Saved palette data do not match generated palettes",
                          values = "Saved palette data do not match generated palettes",
                          replace = "Failed to replace palette data")
        expect_error(suppressMessages(sys.source(script, envir = isolated)), pattern)
        expect_identical(readBin(target, "raw", file.info(target)$size), before)
      }
      expect_identical(list.files("data", all.files = TRUE, no.. = TRUE), "palette_list.rda")
    })
  }
})

test_that("palette rebuilds reject dimensional or classed source colours", {
  script <- normalizePath(test_path("..", "..", "data-raw", "build_palette_list.R"),
                          mustWork = FALSE)
  skip_if_not(file.exists(script))
  packages <- c("RColorBrewer", "ggsci", "viridis", "rcartocolor", "nord",
                "dichromat", "pals", "colorspace")
  for (pkg in packages) skip_if_not_installed(pkg)
  original <- utils::getFromNamespace
  native <- original("ggsci_db", "ggsci")[["npg"]][["nrc"]]
  malformed <- list(matrix(native, nrow = 1L), array(native, c(1L, 1L, length(native))),
                    structure(native, class = "AsIs"))
  for (cols in malformed) {
    for (existing in c(FALSE, TRUE)) {
      local({
        work <- withr::local_tempdir()
        writeLines("Package: UtilsR", file.path(work, "DESCRIPTION"))
        dir.create(file.path(work, "data"))
        withr::local_dir(work)
        target <- "data/palette_list.rda"
        if (existing) {
          palette_list <- list(Set1 = structure(c("red", "blue"), type = "discrete"))
          save(palette_list, file = target)
        }
        before <- if (existing) readBin(target, "raw", file.info(target)$size) else NULL
        database <- original("ggsci_db", "ggsci")
        database[["npg"]][["nrc"]] <- cols
        testthat::local_mocked_bindings(getFromNamespace = function(x, ns, ...) {
          if (x == "ggsci_db" && ns == "ggsci") return(database)
          original(x, ns, ...)
        }, .package = "utils")
        expect_error(suppressMessages(sys.source(script, envir = new.env())),
                     "Invalid generated palettes: ggsci_npg_nrc")
        if (existing) {
          expect_identical(readBin(target, "raw", file.info(target)$size), before)
        } else {
          expect_false(file.exists(target))
        }
        expect_identical(list.files("data", all.files = TRUE, no.. = TRUE),
                         if (existing) "palette_list.rda" else character())
      })
    }
  }
})

test_that("palette rebuilds stop on valid HCL generation errors", {
  script <- normalizePath(test_path("..", "..", "data-raw", "build_palette_list.R"),
                          mustWork = FALSE)
  skip_if_not(file.exists(script))
  packages <- c("RColorBrewer", "ggsci", "viridis", "rcartocolor", "nord",
                "dichromat", "pals", "colorspace")
  for (pkg in packages) skip_if_not_installed(pkg)
  for (family in c("sequential", "diverging")) {
    native <- getExportedValue("colorspace", paste0(family, "_hcl"))
    key <- if (family == "sequential") "Reds" else "Blue-Red"
    expect_length(native(100, palette = key), 100L)
    for (existing in c(FALSE, TRUE)) {
      local({
        work <- withr::local_tempdir()
        writeLines("Package: UtilsR", file.path(work, "DESCRIPTION"))
        dir.create(file.path(work, "data"))
        withr::local_dir(work)
        target <- "data/palette_list.rda"
        if (existing) {
          palette_list <- list(Set1 = structure(c("red", "blue"), type = "discrete"))
          save(palette_list, file = target)
        }
        before <- if (existing) readBin(target, "raw", file.info(target)$size) else NULL
        generate <- function(n, ..., palette = NULL) {
          if (identical(palette, key)) stop("simulated HCL failure")
          native(n, ..., palette = palette)
        }
        if (family == "sequential") {
          testthat::local_mocked_bindings(sequential_hcl = generate, .package = "colorspace")
        } else {
          testthat::local_mocked_bindings(diverging_hcl = generate, .package = "colorspace")
        }
        expect_error(suppressMessages(sys.source(script, envir = new.env())),
                     paste0("Failed to generate colorspace ", family, " palette '", key,
                            "': simulated HCL failure"))
        if (existing) {
          expect_identical(readBin(target, "raw", file.info(target)$size), before)
        } else {
          expect_false(file.exists(target))
        }
        expect_identical(list.files("data", all.files = TRUE, no.. = TRUE),
                         if (existing) "palette_list.rda" else character())
      })
    }
  }
})

test_that("palette rebuilds preserve native HCL matching and legacy omissions", {
  script <- normalizePath(test_path("..", "..", "data-raw", "build_palette_list.R"),
                          mustWork = FALSE)
  skip_if_not(file.exists(script))
  packages <- c("RColorBrewer", "ggsci", "viridis", "rcartocolor", "nord",
                "dichromat", "pals", "colorspace")
  for (pkg in packages) skip_if_not_installed(pkg)
  work <- withr::local_tempdir()
  writeLines("Package: UtilsR", file.path(work, "DESCRIPTION"))
  dir.create(file.path(work, "data"))
  withr::local_dir(work)
  suppressMessages(sys.source(script, envir = new.env()))
  rebuilt <- new.env(parent = emptyenv())
  load("data/palette_list.rda", envir = rebuilt)
  cases <- list(sequential = c(hcl_Reds = "Reds", hcl_Reds_3 = "Reds 3", hcl_YlOrRd = "YlOrRd"),
                diverging = c(hcl_Blue_Yellow = "Blue-Yellow", hcl_Tofino = "Tofino",
                               hcl_Cork = "Cork"))
  for (family in names(cases)) {
    native <- getExportedValue("colorspace", paste0(family, "_hcl"))
    for (key in names(cases[[family]])) {
      cols <- tryCatch(native(100, palette = cases[[family]][[key]]),
                       error = function(e) NULL)
      if (is.null(cols)) {
        expect_false(key %in% names(rebuilt$palette_list))
      } else {
        attr(cols, "type") <- "continuous"
        expect_identical(rebuilt$palette_list[[key]], cols)
      }
    }
  }
})

test_that("palette preview allocation is bounded by the display cap", {
  skip_if_not(capabilities("profmem"))
  invisible(pal_show("Set1", n = 20, output = "gg"))
  profile <- withr::local_tempfile()
  Rprofmem(profile)
  value <- tryCatch(pal_show("Set1", n = 200000, max_colors = 20, output = "gg"),
                    finally = Rprofmem(NULL))
  allocations <- suppressWarnings(as.numeric(sub(" .*", "", readLines(profile, warn = FALSE))))
  expect_lt(sum(allocations, na.rm = TRUE), 5 * 1024^2)
  expect_equal(nrow(value$data), 20L)
  for (cols in list(palette_list$Set1, c("#FF000080", "#0000FF80"))) {
    original <- grDevices::colorRampPalette(cols, alpha = any(grDevices::col2rgb(cols, alpha = TRUE)[4L, ] < 255))(1003)
    invisible(capture.output(actual <- pal_show(cols, n = 1003, max_colors = 6, output = "console")))
    expect_identical(as.character(actual), original[1:6])
  }
  continuous <- pal_show("viridis", n = 200000, max_colors = 6, output = "gg")
  expect_identical(grDevices::col2rgb(continuous$data$color[c(1, 6)]),
                   grDevices::col2rgb(palette_list$viridis[c(1, 256)]))
})

test_that("continuous palette previews cover the full range in every output", {
  full <- palette_list[["viridis"]]
  ends <- grDevices::col2rgb(full[c(1L, length(full))], alpha = TRUE)
  for (settings in list(list(n = NULL, cap = 20), list(n = 8, cap = 20),
                       list(n = 40, cap = 6))) {
    for (output in c("gg", "console")) {
      invisible(capture.output(value <- pal_show("viridis", n = settings$n,
                                                 max_colors = settings$cap, output = output)))
      cols <- if (output == "gg") value$data$color else value[[1L]]
      expect_identical(grDevices::col2rgb(cols[c(1L, length(cols))], alpha = TRUE), ends)
    }
    tbl <- pal_show("viridis", n = settings$n, max_colors = settings$cap)
    expect_match(tbl[["_data"]]$preview, "background:#440154;", fixed = TRUE)
    expect_match(tbl[["_data"]]$preview, "background:#FDE725;", fixed = TRUE)
  }
  p <- pal_show(full, max_colors = 6, output = "gg")
  expect_identical(grDevices::col2rgb(p$data$hex[c(1L, 6L)], alpha = TRUE), ends)
  one <- pal_show("viridis", n = 1, output = "gg")
  expect_identical(one$data$color, as.character(full[ceiling(length(full) / 2)]))
  brewer <- pal_show_brewer("Blues", max_colors = 3, output = "gg")
  expect_identical(brewer$data$color, RColorBrewer::brewer.pal(9, "Blues")[c(1, 5, 9)])
})

test_that("console palette previews preserve alpha labels and the original vector", {
  withr::local_options(cli.num_colors = 0)
  cols <- c("#FF000080", "transparent", "blue")
  out <- capture.output(value <- pal_show(cols, output = "console"))
  swatches <- out[grepl("^ #", out)]
  expect_match(swatches[[1]], "#FF000080", fixed = TRUE)
  expect_match(swatches[[1]], "#FFFFFF00", fixed = TRUE)
  expect_identical(value, cols)
  out <- capture.output(pal_list(pattern = "^Set1$", show = TRUE))
  expect_match(paste(out, collapse = "\n"), "#E41A1C", fixed = TRUE)
  withr::local_options(cli.num_colors = 16777216)
  out <- capture.output(show_color("#FF000080"))
  expected <- if (getNamespaceVersion("cli") < "3.1.0") "48;5;210" else "48;2;255;127;127"
  expect_match(out[[1]], expected, fixed = TRUE)
  expect_match(cli::ansi_strip(out[[1]]), "#FF000080", fixed = TRUE)
})

test_that("palette previews retain partial names and replace missing labels individually", {
  cols <- stats::setNames(c("red", "blue", "black"), c("A", "", NA_character_))
  expected <- c("A", "#0000FF", "#000000")
  p <- pal_show(cols, output = "gg")
  expect_identical(p$data$label, expected)
  expect_no_warning(ggplot2::ggplotGrob(p))
  expect_identical(pal_show(cols, output = "gt")[["_data"]]$name, expected)
  blank <- stats::setNames(c("red", "blue", "black"), c("A", "\t", "\u3000"))
  expect_identical(pal_show(blank, output = "gg")$data$label, expected)
  expect_equal(length(pal_show(cols, label = FALSE, output = "gg")$layers), 1L)
})

test_that("palette previews reject numeric colour indices in vectors and lists", {
  for (bad in c("2", "2.0", "2e0")) {
    for (output in c("gg", "gt", "console")) {
      expect_error(pal_show(c("red", bad), output = output))
      expect_error(pal_show(list(custom = c("red", bad)), output = output), "custom")
    }
  }
  for (output in c("gg", "gt", "console")) {
    expect_error(pal_show(list(custom = c("red", "notacolor")), output = output), "custom")
  }
  expect_equal(nrow(pal_show(c("transparent", "#F00", "light blue"), output = "gg")$data), 3L)
})

test_that("palette viewers deduplicate palette names without removing colour repeats", {
  viewers <- list(
    list(fun = pal_show, palette = "Set1"),
    list(fun = pal_show_brewer, palette = "Set1"),
    list(fun = pal_show_hcl, palette = "Viridis"),
    list(fun = pal_show_viridis, palette = "viridis")
  )
  if (requireNamespace("ggsci", quietly = TRUE)) {
    viewers <- c(viewers, list(list(fun = pal_show_ggsci, palette = "ggsci_npg_nrc")))
  }
  for (viewer in viewers) {
    for (output in c("gg", "gt", "console")) {
      invisible(capture.output(value <- viewer$fun(rep(viewer$palette, 2), output = output)))
      count <- if (output == "gg") length(unique(value$data$palette)) else if (output == "gt") {
        nrow(value[["_data"]])
      } else length(value)
      expect_equal(count, 1L)
    }
  }
  expect_equal(nrow(pal_show(c("red", "red", "blue"), output = "gg")$data), 3L)
})

test_that("palette viewers reject unsupported palette input types", {
  viewers <- list(pal_show, pal_show_brewer, pal_show_hcl, pal_show_viridis)
  if (requireNamespace("ggsci", quietly = TRUE)) viewers <- c(viewers, list(pal_show_ggsci))
  for (viewer in viewers) {
    for (bad in list(factor("viridis"), matrix("Set1"), data.frame(a = "red"),
                     as.Date("2026-11-02"), 1, character(), NA_character_)) {
      expect_error(viewer(palette = bad, output = "gg"), "`palette`")
    }
  }
  for (bad in list(list(a = character()), list(a = 1:2), list(a = matrix("red")))) {
    expect_error(pal_show(bad, output = "gg"), "`palette`")
  }
})

test_that("palette catalogue types match sequential and categorical sources", {
  wanted <- names(palette_list)[grepl("^ggsci_(bs5|tw3)_", names(palette_list))]
  expect_length(wanted, 33L)
  invisible(capture.output(found <- pal_list(
    pattern = "^ggsci_(bs5|tw3)_", type = "continuous", show = FALSE
  )))
  expect_named(found, wanted)
  expect_true(all(vapply(found, function(p) identical(attr(p, "type"),
                                                     "continuous"), logical(1))))
  invisible(capture.output(categorical <- pal_list(
    pattern = "^dichromat_Categorical[.]12$", type = "discrete", show = FALSE
  )))
  expect_named(categorical, "dichromat_Categorical.12")
  if (requireNamespace("ggsci", quietly = TRUE)) {
    invisible(capture.output(source <- pal_show_ggsci(
      pattern = "^ggsci_(bs5_blue|tw3_slate)$", output = "console"
    )))
    expect_named(source, c("ggsci_bs5_blue", "ggsci_tw3_slate"))
    expect_identical(unname(vapply(source, attr, character(1), "type")),
                     c("continuous", "continuous"))
  }
})

test_that("console palettes follow stdout when stderr is not coloured", {
  withr::local_options(cli.num_colors = NULL)
  testthat::local_mocked_bindings(num_ansi_colors = function(stream = "auto") {
    forced <- getOption("cli.num_colors")
    if (!is.null(forced)) return(as.integer(forced))
    if (identical(stream, stdout())) 16777216L else 1L
  }, .package = "cli")
  output <- capture.output(result <- withVisible(show_color("#2166AC")))
  expect_match(paste(output, collapse = ""), "48;2;33;102;172", fixed = TRUE)
  expect_identical(result$value, "#2166AC")
  expect_false(result$visible)
  expect_null(getOption("cli.num_colors"))
  testthat::local_mocked_bindings(make_ansi_style = function(...) {
    stop("style failure")
  }, .package = "cli")
  expect_error(show_color("#2166AC"), "style failure")
  expect_null(getOption("cli.num_colors"))
})

test_that("palette rebuilds reject unreadable or empty source collections", {
  script <- normalizePath(test_path("..", "..", "data-raw", "build_palette_list.R"),
                          mustWork = FALSE)
  skip_if_not(file.exists(script))
  packages <- c("RColorBrewer", "ggsci", "viridis", "rcartocolor", "nord",
                "dichromat", "pals", "colorspace")
  for (pkg in packages) skip_if_not_installed(pkg)
  work <- withr::local_tempdir()
  writeLines("Package: UtilsR", file.path(work, "DESCRIPTION"))
  withr::local_dir(work)
  original <- utils::getFromNamespace
  for (source in c("ggsci", "pals")) {
    for (database in list(NULL, list(), list(unrelated = character()))) {
      local({
        testthat::local_mocked_bindings(getFromNamespace = function(x, ns, ...) {
          if ((source == "ggsci" && ns == "ggsci" && x == "ggsci_db") ||
              (source == "pals" && ns == "pals" && x == "syspals")) return(database)
          original(x, ns, ...)
        }, .package = "utils")
        isolated <- new.env(parent = globalenv())
        isolated$save <- function(...) stop("Unexpected save of incomplete palettes")
        expect_error(suppressMessages(sys.source(script, envir = isolated)),
                     paste0("Missing palette source collections: ", source))
      })
    }
  }
  expect_false(file.exists("data/palette_list.rda"))
  dir.create("data")
  suppressMessages(sys.source(script, envir = new.env(parent = globalenv())))
  rebuilt <- new.env(parent = emptyenv())
  load("data/palette_list.rda", envir = rebuilt)
  keys <- c("viridis", "ggsci_bs5_blue", "ggsci_tw3_slate", "dichromat_Categorical.12",
             "carto_Bold")
  expect_true(all(keys %in% names(rebuilt$palette_list)))
  expect_identical(unname(vapply(rebuilt$palette_list[keys], attr, character(1), "type")),
                   c("continuous", "continuous", "continuous", "discrete", "discrete"))
})

test_that("palette console headings retain complete names in narrow terminals", {
  withr::local_options(list(cli.num_colors = 0, cli.width = 80, width = 80))
  keys <- c("ggsci_material_deep-purple", "ggsci_material_deep-orange",
            "ggsci_cosmic_signature_substitutions")
  pattern <- "^ggsci_(material_deep-(purple|orange)|cosmic_signature_substitutions)$"
  viewers <- list(
    function() pal_list(pattern = pattern, show = FALSE),
    function() pal_show(keys, output = "console", max_colors = 1)
  )
  for (width in c(20L, 40L)) {
    options(cli.width = width, width = width)
    for (viewer in viewers) {
      output <- capture.output(result <- withVisible(viewer()))
      for (key in keys) expect_true(any(grepl(key, output, fixed = TRUE)))
      expect_true(any(grepl("colours", output)))
      expect_true(any(grepl("continuous|discrete", output)))
      expect_setequal(names(result$value), keys)
      expect_false(result$visible)
    }
  }
  options(cli.width = 80, width = 80)
  output <- capture.output(result <- pal_list("^ggsci_material_deep-purple$", show = FALSE))
  expect_length(output[nzchar(output)], 1L)
  expect_match(paste(output, collapse = ""),
               "ggsci_material_deep-purple (10 colours, continuous)", fixed = TRUE)
  expect_identical(result, palette_list["ggsci_material_deep-purple"])
})

test_that("HCL viewers preserve divergingx categories and both colour ends", {
  choices <- grDevices::hcl.pals("divergingx")
  p <- pal_show_hcl(type = "divergingx", n = 3, output = "gg")
  expect_identical(unique(as.character(p$data$palette)), choices)
  native <- grDevices::hcl.colors(40, "RdBu")
  shown <- pal_show_hcl("RdBu", n = 40, max_colors = 3, output = "gg")
  expect_identical(shown$data$color, native[c(1L, 20L, 40L)])
  tbl <- pal_show_hcl("RdBu", output = "gt")
  expect_identical(tbl[["_data"]]$type, "divergingx")
  invisible(capture.output(console <- pal_show_hcl(
    "RdBu", n = 40, max_colors = 3, output = "console"
  )))
  expect_identical(as.character(console[[1L]]), native[c(1L, 20L, 40L)])
})

test_that("ggsci continuous previews sample the entire native colour range", {
  skip_if_not_installed("ggsci")
  db <- utils::getFromNamespace("ggsci_db", "ggsci")
  for (family in c("gsea", "material", "bs5", "tw3")) {
    sub <- names(db[[family]])[[1L]]
    name <- paste0(family, "_", sub)
    native <- unname(db[[family]][[sub]])
    expected <- native[round(seq.int(1, length(native), length.out = 3))]
    p <- pal_show_ggsci(name, n = 3, output = "gg")
    expect_identical(p$data$color, expected)
    invisible(capture.output(console <- pal_show_ggsci(name, n = 3, output = "console")))
    expect_identical(as.character(console[[1L]]), expected)
    tbl <- pal_show_ggsci(name, n = 3, output = "gt")
    for (colour in expected) {
      expect_match(tbl[["_data"]]$preview, toupper(colour), fixed = TRUE)
    }
    capped <- pal_show_ggsci(name, n = length(native), max_colors = 3, output = "gg")
    expect_identical(capped$data$color, expected)
    reversed <- pal_show_ggsci(name, n = 3, reverse = TRUE, output = "gg")
    expect_identical(reversed$data$color[c(1L, 3L)], rev(native)[c(1L, length(native))])
  }
  discrete <- unname(db$npg$nrc)
  expect_identical(pal_show_ggsci("npg_nrc", n = 3, output = "gg")$data$color,
                   discrete[1:3])
})

test_that("source palette controls reject classed and dimensional scalars", {
  viewers <- list(
    list(fun = pal_show_viridis, palette = "viridis", args = c("alpha", "begin", "end", "direction"))
  )
  if (requireNamespace("ggsci", quietly = TRUE)) {
    viewers <- c(viewers, list(list(fun = pal_show_ggsci, palette = "npg_nrc", args = "alpha")))
  }
  for (viewer in viewers) {
    for (arg in viewer$args) {
      value <- if (arg == "direction") 1 else 0.5
      for (bad in list(matrix(value), array(value, c(1, 1, 1)),
                       structure(value, class = "stored_numeric"),
                       structure(value, class = "integer64"))) {
        args <- list(palette = viewer$palette, output = "gg")
        args[arg] <- list(bad)
        expect_error(do.call(viewer$fun, args), paste0("`", arg, "`"))
      }
    }
  }
  if (requireNamespace("ggsci", quietly = TRUE)) {
    for (bad in list(matrix(TRUE), array(FALSE, c(1, 1, 1)), structure(TRUE, class = "flag"))) {
      expect_error(pal_show_ggsci("npg_nrc", reverse = bad, output = "gg"), "`reverse`")
    }
  }
  transparent <- pal_show_viridis("viridis", n = 3, alpha = 0, output = "gg")
  expect_identical(unname(grDevices::col2rgb(transparent$data$color, alpha = TRUE)[4, ]), rep(0L, 3))
})

test_that("source palette viewers report unknown names without losing valid selections", {
  viewers <- list(
    list(fun = pal_show_brewer, palette = "Set1"),
    list(fun = pal_show_hcl, palette = "Viridis"),
    list(fun = pal_show_viridis, palette = "viridis")
  )
  if (requireNamespace("ggsci", quietly = TRUE)) {
    viewers <- c(viewers, list(list(fun = pal_show_ggsci, palette = "npg_nrc")))
  }
  for (viewer in viewers) {
    for (output in c("gg", "gt", "console")) {
      args <- list(palette = c(viewer$palette, "__typo__", "__typo__"), output = output)
      invisible(capture.output(expect_warning(value <- do.call(viewer$fun, args), "__typo__")))
      count <- if (output == "gg") length(unique(value$data$palette)) else if (output == "gt") {
        nrow(value[["_data"]])
      } else length(value)
      expect_equal(count, 1L)
    }
    expect_error(viewer$fun("__typo__", output = "gg"), "No matching")
  }
})

test_that("source palette filters preserve explicit name precedence", {
  viewers <- list(
    list(fun = pal_show_brewer, palette = "Set1", type = "seq", name = "Set1"),
    list(fun = pal_show_hcl, palette = "Viridis", type = "qualitative", name = "Viridis"),
    list(fun = pal_show_viridis, palette = "viridis", name = "viridis")
  )
  if (requireNamespace("ggsci", quietly = TRUE)) {
    viewers <- c(viewers, list(list(fun = pal_show_ggsci, palette = "npg_nrc", name = "ggsci_npg_nrc")))
  }
  for (viewer in viewers) {
    for (pattern in c("__none__", "[")) {
      args <- list(palette = viewer$palette, pattern = pattern, output = "gg")
      if (!is.null(viewer$type)) args$type <- viewer$type
      p <- do.call(viewer$fun, args)
      expect_identical(unique(as.character(p$data$palette)), viewer$name)
    }
  }
})

test_that("source palette names follow native HCL matching", {
  requested <- c("viridis", "dark3", "Dark-3", "Dark 3")
  expected <- c("Viridis", "Dark 3")
  p <- pal_show_hcl(requested, n = 3, output = "gg")
  expect_identical(unique(as.character(p$data$palette)), expected)
  expect_identical(p$data$color[1:3], grDevices::hcl.colors(3, "viridis"))
  expect_identical(p$data$color[4:6], grDevices::hcl.colors(3, "Dark-3"))
  expect_no_warning(pal_show_hcl(requested, n = 3, output = "gt"))
  invisible(capture.output(value <- pal_show_hcl(requested, n = 3, output = "console")))
  expect_named(value, expected)
  expect_error(pal_show_hcl(c("Viridis", "Dark"), output = "gg"), "ambiguous.*Dark")
  expect_warning(known <- pal_show_hcl(c("viridis", "__typo__"), output = "gg"), "__typo__")
  expect_identical(unique(as.character(known$data$palette)), "Viridis")
})

test_that("Brewer previews report adjusted colour counts once per call", {
  messages <- character()
  p <- withCallingHandlers(pal_show_brewer(c("Set1", "Paired"), n = 30, output = "gg"),
    message = function(m) {
      messages <<- c(messages, conditionMessage(m))
      invokeRestart("muffleMessage")
    }
  )
  expect_length(messages, 1L)
  expect_match(paste(messages, collapse = "\n"), "Set1=9", fixed = TRUE)
  expect_match(paste(messages, collapse = "\n"), "Paired=12", fixed = TRUE)
  expect_identical(as.integer(table(as.character(p$data$palette))), c(12L, 9L))
  expect_message(small <- pal_show_brewer("Set1", n = 1, output = "gt"), "Set1=3")
  expect_identical(small[["_data"]]$n_colors, "3")
  messages <- character()
  for (n in list(NULL, 3, 8)) {
    withCallingHandlers(pal_show_brewer("Set1", n = n, output = "gg"),
      message = function(m) {
        messages <<- c(messages, conditionMessage(m))
        invokeRestart("muffleMessage")
      }
    )
  }
  expect_length(messages, 0L)
})

test_that("palette interpolation preserves exact endpoints in complete previews", {
  for (cols in list(palette_list[["Set1"]], c("#FF000080", "#0000FF40"))) {
    alpha <- any(grDevices::col2rgb(cols, alpha = TRUE)[4L, ] < 255)
    for (n in c(50L, 99L, 104L, 108L, 1003L)) {
      expected <- grDevices::colorRampPalette(cols, alpha = alpha)(n)
      invisible(capture.output(actual <- pal_show(
        cols, n = n, max_colors = Inf, output = "console"
      )))
      expect_identical(as.character(actual), expected)
      invisible(capture.output(prefix <- pal_show(
        cols, n = n, max_colors = 6, output = "console"
      )))
      expect_identical(as.character(prefix), expected[1:6])
    }
  }
  expected <- grDevices::colorRampPalette(palette_list[["Set1"]])(50)
  p <- pal_show("Set1", n = 50, max_colors = Inf, output = "gg")
  expect_identical(p$data$color, expected)
  tbl <- pal_show("Set1", n = 50, max_colors = Inf, output = "gt")
  expect_match(tbl[["_data"]]$preview, "background:#999999;", fixed = TRUE)
})

test_that("colour vector plot labels follow replaced data", {
  replace_data <- if (utils::packageVersion("ggplot2") < "4.0.0") {
    ggplot2::`%+%`
  } else function(p, data) p + data
  for (named in c(FALSE, TRUE)) {
    cols <- c("#000000", "#FFFFFF")
    if (named) names(cols) <- c("Dark", "")
    p <- pal_show(cols, output = "gg")
    replacement <- p$data[2:1, ]
    layers <- ggplot2::ggplot_build(replace_data(p, replacement))$data
    expect_identical(as.character(layers[[2L]]$colour), replacement$fg)
    expect_identical(layers[[2L]]$label, replacement$label)
    if (named) {
      expect_identical(layers[[2L]]$vjust, c(0.5, -0.3))
      expect_identical(layers[[3L]]$label, c("", "#000000"))
      expect_identical(as.character(layers[[3L]]$colour), replacement$fg)
    }
    selected <- p$data[1L, , drop = FALSE]
    layers <- ggplot2::ggplot_build(replace_data(p, selected))$data
    expect_identical(as.character(layers[[2L]]$colour), selected$fg)
    expect_identical(layers[[2L]]$label, selected$label)
    if (named) expect_identical(layers[[3L]]$label, "#000000")
  }
})

test_that("palette plot objects do not retain hidden input vectors", {
  make <- function(n, registry, label) {
    cols <- if (registry) rep("Set1", n) else sprintf("#%06X", seq_len(n))
    suppressMessages(UtilsR::pal_show(cols, output = "gg", label = label))
  }
  environment(make) <- globalenv()
  target <- withr::local_tempfile(fileext = ".rds")
  size <- function(p) {
    saveRDS(p, target, compress = FALSE)
    file.info(target)$size
  }
  for (registry in c(FALSE, TRUE)) {
    for (label in c(FALSE, TRUE)) {
      invisible(make(20L, registry, label))
      small <- make(20L, registry, label)
      large <- make(20000L, registry, label)
      expect_equal(nrow(large$data), if (registry) 9L else 20L)
      expect_lt(size(large) - size(small), 50000)
    }
  }
})

test_that("source palette generation is bounded by the preview cap", {
  for (n in c(40L, 41L)) {
    for (cap in c(1L, 3L)) {
      invisible(capture.output(shown <- pal_show_hcl(
        n = n, max_colors = cap, output = "console"
      )))
      for (nm in grDevices::hcl.pals()) {
        index <- if (nm %in% grDevices::hcl.pals("qualitative")) {
          seq_len(cap)
        } else if (cap == 1L) ceiling(n / 2) else c(1L, ceiling(n / 2), n)
        expect_identical(as.character(shown[[nm]]),
                         grDevices::hcl.colors(n, nm)[index], info = nm)
      }
    }
  }
  choices <- c("magma", "inferno", "plasma", "viridis",
               "cividis", "rocket", "mako", "turbo")
  settings <- list(list(), list(begin = 0.2, end = 0.9, direction = -1, alpha = 0.35),
                   list(begin = 0.9, end = 0.2, alpha = 0),
                   list(begin = 0.4, end = 0.4, direction = -1))
  for (args in settings) {
    for (cap in c(1L, 3L)) {
      invisible(capture.output(shown <- do.call(pal_show_viridis,
        c(list(n = 40, max_colors = cap, output = "console"), args)
      )))
      index <- if (cap == 1L) 20L else c(1L, 20L, 40L)
      for (nm in choices) {
        expected <- do.call(scales::viridis_pal, c(list(option = nm), args))(40)
        expect_identical(as.character(shown[[nm]]), expected[index], info = nm)
      }
    }
  }
  for (viewer in list(pal_show_hcl, pal_show_viridis)) {
    palette <- if (identical(viewer, pal_show_hcl)) "Viridis" else "viridis"
    tbl <- viewer(palette, n = 40, max_colors = 3, output = "gt")
    expect_identical(tbl[["_data"]]$n_colors, "3 / 40")
    invisible(viewer(palette, n = 20, output = "gg"))
    if (!capabilities("profmem")) next
    profile <- withr::local_tempfile()
    Rprofmem(profile)
    p <- tryCatch(viewer(palette, n = 200000, max_colors = 20, output = "gg"),
                  finally = Rprofmem(NULL))
    bytes <- suppressWarnings(as.numeric(sub(" .*", "", readLines(profile))))
    expect_lt(sum(bytes, na.rm = TRUE), 5 * 1024^2)
    expect_equal(nrow(p$data), 20L)
  }
})

expect_source_single_preview <- function(viewer, palette, args, expected, count) {
  for (output in c("gg", "gt", "console")) {
    invisible(capture.output(result <- suppressMessages(do.call(
      viewer, c(list(palette = palette, output = output), args)
    ))))
    colours <- switch(output,
      gg = result$data$color,
      gt = sub("background:", "", regmatches(result[["_data"]]$preview,
        gregexpr("background:#[A-Fa-f0-9]+", result[["_data"]]$preview))[[1L]]),
      console = as.character(result[[1L]])
    )
    expect_identical(unname(grDevices::col2rgb(colours, alpha = TRUE)),
                     unname(grDevices::col2rgb(expected, alpha = TRUE)),
                     info = paste(palette, output))
    if (output == "gt") expect_identical(result[["_data"]]$n_colors, count)
  }
}

test_that("Brewer single-colour previews retain native size adjustment", {
  skip_if_not_installed("RColorBrewer")
  for (name in c("Set1", "Blues", "RdBu")) {
    expect_source_single_preview(pal_show_brewer, name, list(n = 1),
      RColorBrewer::brewer.pal(3, name), "3")
    at <- if (RColorBrewer::brewer.pal.info[name, "category"] == "qual") 1L else 4L
    expect_source_single_preview(pal_show_brewer, name,
      list(n = 8, max_colors = 1), RColorBrewer::brewer.pal(8, name)[at], "1 / 8")
  }
})

test_that("HCL single-colour previews follow every native category", {
  for (type in c("qualitative", "sequential", "diverging", "divergingx")) {
    name <- grDevices::hcl.pals(type)[[1L]]
    expect_source_single_preview(pal_show_hcl, name, list(n = 1),
      grDevices::hcl.colors(1, name), "1")
    at <- if (type == "qualitative") 1L else 4L
    expect_source_single_preview(pal_show_hcl, name,
      list(n = 8, max_colors = 1), grDevices::hcl.colors(8, name)[at], "1 / 8")
  }
})

test_that("viridis single-colour previews distinguish generation and display capping", {
  for (range in list(c(0, 1), c(0.2, 0.8), c(0.8, 0.2))) {
    for (direction in c(1, -1)) {
      args <- list(begin = range[[1L]], end = range[[2L]], direction = direction)
      expected <- do.call(viridisLite::viridis, c(list(n = 1), args))
      expect_source_single_preview(pal_show_viridis, "viridis",
        c(list(n = 1), args), expected, "1")
      expected <- do.call(viridisLite::viridis, c(list(n = 8), args))[4L]
      expect_source_single_preview(pal_show_viridis, "viridis",
        c(list(n = 8, max_colors = 1), args), expected, "1 / 8")
    }
  }
})

test_that("ggsci single-colour previews select native colours before display capping", {
  skip_if_not_installed("ggsci")
  db <- utils::getFromNamespace("ggsci_db", "ggsci")
  for (family in c("npg", "gsea", "bs5", "material", "tw3")) {
    sub <- names(db[[family]])[[1L]]
    name <- paste0(family, "_", sub)
    native <- unname(db[[family]][[sub]])
    at <- if (family == "npg") 1L else ceiling(length(native) / 2)
    expect_source_single_preview(pal_show_ggsci, name, list(n = 1), native[at], "1")
    retained <- native[if (family == "npg") 1:4 else {
      round(seq.int(1, length(native), length.out = 4))
    }]
    at <- if (family == "npg") 1L else 2L
    expect_source_single_preview(pal_show_ggsci, name,
      list(n = 4, max_colors = 1), retained[at], "1 / 4")
  }
})

source_palette_border_cases <- function() {
  cases <- list(
    hcl = list(fun = pal_show_hcl, palette = "Grays", args = list(n = 3),
      expected = grDevices::hcl.colors(3, "Grays")),
    viridis = list(fun = pal_show_viridis, palette = "viridis",
      args = list(n = 3, alpha = 0, begin = 0.2, end = 0.8, direction = -1),
      expected = viridisLite::viridis(3, alpha = 0, begin = 0.2, end = 0.8, direction = -1))
  )
  if (requireNamespace("RColorBrewer", quietly = TRUE)) {
    cases$brewer <- list(fun = pal_show_brewer, palette = "Blues", args = list(n = 3),
      expected = RColorBrewer::brewer.pal(3, "Blues"))
  }
  if (requireNamespace("ggsci", quietly = TRUE)) {
    native <- unname(utils::getFromNamespace("ggsci_db", "ggsci")$gsea$default)
    at <- round(seq.int(1, length(native), length.out = 3))
    cases$ggsci <- list(fun = pal_show_ggsci, palette = "gsea_default",
      args = list(n = 3, alpha = 0),
      expected = grDevices::adjustcolor(native[at], alpha.f = 0))
  }
  cases
}

test_that("source palette plots outline swatches without changing fills or positions", {
  for (case in source_palette_border_cases()) {
    p <- do.call(case$fun, c(list(palette = case$palette, output = "gg"), case$args))
    layer <- ggplot2::ggplot_build(p)$data[[1L]]
    expect_identical(unname(grDevices::col2rgb(layer$fill, alpha = TRUE)),
                     unname(grDevices::col2rgb(case$expected, alpha = TRUE)))
    expect_identical(unname(grDevices::col2rgb(layer$colour, alpha = TRUE)),
                     unname(grDevices::col2rgb(rep("grey80", 3), alpha = TRUE)))
    expect_equal(layer$linewidth, rep(0.3, 3))
    expect_equal(as.numeric(layer$xmax - layer$xmin), rep(1, 3))
    expect_equal(as.numeric(layer$ymax - layer$ymin), rep(0.8, 3))
  }
})

test_that("source palette HTML outlines preserve swatch widths and HEX fallbacks", {
  skip_if_not_installed("xml2")
  for (case in source_palette_border_cases()) {
    table <- do.call(case$fun, c(list(palette = case$palette, output = "gt"), case$args))
    html <- xml2::read_html(gt::as_raw_html(table))
    swatches <- xml2::xml_find_all(html, "//span[@role='img']")
    expect_length(swatches, 3L)
    styles <- xml2::xml_attr(swatches, "style")
    for (style in styles) {
      expect_match(style, "width:20px;", fixed = TRUE)
      expect_match(style, "box-shadow:inset 0 0 0 1px #CCCCCC;", fixed = TRUE)
    }
    colours <- sub("background:", "", regmatches(styles,
      regexpr("background:#[A-Fa-f0-9]+", styles)))
    expect_identical(unname(grDevices::col2rgb(colours, alpha = TRUE)),
                     unname(grDevices::col2rgb(case$expected, alpha = TRUE)))
    expect_identical(xml2::xml_attr(swatches, "aria-label"), colours)
    expect_identical(xml2::xml_attr(swatches, "title"), colours)
    expect_identical(gt::extract_cells(table, columns = "preview", output = "plain"),
                     paste(colours, collapse = " "))
  }
})

test_that("ggsci reverses the final preview without changing selected colours", {
  skip_if_not_installed("ggsci")
  settings <- list(list(n = 3, max_colors = 20), list(max_colors = 3),
                   list(n = 8, max_colors = 3), list(n = 1, max_colors = 1))
  native_sizes <- c(npg_nrc = 10L, gsea_default = 12L, material_red = 10L)
  extract <- function(result, output) {
    cols <- switch(output, gg = result$data$color, console = as.character(result[[1L]]),
      gt = sub("background:", "", regmatches(result[["_data"]]$preview,
        gregexpr("background:#[A-Fa-f0-9]+", result[["_data"]]$preview))[[1L]]))
    grDevices::col2rgb(cols, alpha = TRUE)
  }
  for (name in names(native_sizes)) {
    for (args in settings) {
      total <- if (is.null(args$n)) native_sizes[[name]] else min(args$n, native_sizes[[name]])
      shown <- min(total, args$max_colors)
      count <- if (shown < total) sprintf("%d / %d", shown, total) else as.character(total)
      for (output in c("gg", "gt", "console")) {
        call <- c(list(palette = name, alpha = 0.5, output = output), args)
        invisible(capture.output(forward <- do.call(pal_show_ggsci, call)))
        invisible(capture.output(backward <- do.call(pal_show_ggsci, c(call, list(reverse = TRUE)))))
        expected <- extract(forward, output)
        expect_identical(extract(backward, output), expected[, rev(seq_len(ncol(expected))), drop = FALSE])
        if (output == "gt") {
          expect_identical(forward[["_data"]]$n_colors, count)
          expect_identical(backward[["_data"]]$n_colors, count)
        }
      }
    }
  }
})

test_that("source palette viewers identify an empty index selection", {
  viewers <- list(
    list(fun = pal_show_brewer, palettes = c("Set1", "Set2"), second = "Set2"),
    list(fun = pal_show_hcl, palettes = c("Viridis", "Dark 3"), second = "Dark 3"),
    list(fun = pal_show_viridis, palettes = c("viridis", "plasma"), second = "plasma")
  )
  if (requireNamespace("ggsci", quietly = TRUE)) {
    viewers <- c(viewers, list(list(fun = pal_show_ggsci,
      palettes = c("npg_nrc", "gsea_default"), second = "ggsci_gsea_default")))
  }
  for (viewer in viewers) {
    for (output in c("gg", "gt", "console")) {
      error <- tryCatch(viewer$fun(viewer$palettes[[1L]], index = 99, output = output),
                        error = identity)
      expect_s3_class(error, "error")
      expect_match(conditionMessage(error), "`index`")
      expect_match(conditionMessage(error), "Only 1 palette")
    }
    expect_error(viewer$fun(pattern = "^__none__$", index = 99, output = "gg"),
                 "^No .* palettes matched the filters")
    selected <- viewer$fun(viewer$palettes, index = c(2L, 99L), output = "gg")
    expect_identical(unique(as.character(selected$data$palette)), viewer$second)
  }
})

test_that("HTML palette previews bypass repeated Markdown conversion", {
  original <- utils::getFromNamespace("process_text", "gt")
  html_calls <- 0L
  testthat::local_mocked_bindings(process_text = function(text, context = "html") {
    if (context == "html" && inherits(text, "from_markdown") &&
        any(grepl("background:", text, fixed = TRUE))) {
      html_calls <<- html_calls + 1L
    }
    original(text, context)
  }, .package = "gt")
  for (palette in list("Set1", c(Dark = "#000000", Clear = "#FFFFFF00"))) {
    tbl <- pal_show(palette, output = "gt")
    html <- gt::as_raw_html(tbl, inline_css = FALSE)
    expect_equal(html_calls, 0L)
    for (preview in tbl[["_data"]]$preview) {
      expect_identical(grepl(preview, html, fixed = TRUE), TRUE)
    }
  }
})

test_that("ggsci transforms only selected source palettes", {
  skip_if_not_installed("ggsci")
  source_alpha <- scales::alpha
  calls <- 0L
  testthat::local_mocked_bindings(alpha = function(...) {
    calls <<- calls + 1L
    source_alpha(...)
  }, .package = "scales")
  choices <- list(list(palette = "npg_nrc"), list(pattern = "^ggsci_npg_nrc$"), list(index = 1L))
  for (args in choices) {
    calls <- 0L
    p <- do.call(pal_show_ggsci, c(args, list(n = 3, alpha = 0.5, output = "gg")))
    expect_identical(calls, 1L)
    expect_equal(nrow(p$data), 3L)
    expect_identical(unname(grDevices::col2rgb(p$data$color, alpha = TRUE)[4, ]), rep(128L, 3))
  }
  for (args in list(list(palette = "__typo__"), list(pattern = "["),
                    list(palette = "npg_nrc", index = 99))) {
    calls <- 0L
    expect_error(do.call(pal_show_ggsci, c(args, list(n = 3, alpha = 0.5, output = "gg"))))
    expect_identical(calls, 0L)
  }
  calls <- 0L
  p <- pal_show_ggsci(c("gsea_default", "npg_nrc"), n = 3, alpha = 0.5, output = "gg")
  expect_identical(calls, 2L)
  expect_equal(nrow(p$data), 6L)
})

test_that("ggsci viewers exclude Gephi generator presets", {
  skip_if_not_installed("ggsci")
  original <- utils::getFromNamespace
  native <- original("ggsci_db", "ggsci")
  fixed <- list(npg = native[["npg"]], gsea = native[["gsea"]])
  generators <- list(default = c(hmin = 0, hmax = 360, cmin = 0, cmax = 3,
                                lmin = 0, lmax = 1.5))
  database <- fixed
  testthat::local_mocked_bindings(getFromNamespace = function(x, ns, ...) {
    if (identical(x, "ggsci_db") && identical(ns, "ggsci")) return(database)
    original(x, ns, ...)
  }, .package = "utils")
  withr::local_seed(42)
  before_rng <- .Random.seed
  collect <- function(output) {
    printed <- capture.output(value <- pal_show_ggsci(
      n = 3, max_colors = 2, alpha = 0.5, reverse = TRUE, output = output
    ))
    list(data = switch(output, gg = value[["data"]], gt = value[["_data"]],
                       console = value), printed = printed)
  }
  for (output in c("gg", "gt", "console")) {
    database <- fixed
    expected <- collect(output)
    database <- list(npg = fixed[["npg"]], gephi = generators, gsea = fixed[["gsea"]])
    expect_no_warning(actual <- collect(output))
    expect_identical(actual, expected)
  }
  full <- pal_show_ggsci(output = "gg")
  expect_setequal(as.character(full[["data"]][["palette"]]),
                  c("ggsci_npg_nrc", "ggsci_gsea_default"))
  selected <- pal_show_ggsci(index = 2, n = 3, output = "gg")
  expect_identical(unique(as.character(selected[["data"]][["palette"]])),
                   "ggsci_gsea_default")
  filtered <- pal_show_ggsci(pattern = "^ggsci_(npg|gsea)_", n = 3, output = "gg")
  expect_setequal(as.character(filtered[["data"]][["palette"]]),
                  c("ggsci_npg_nrc", "ggsci_gsea_default"))
  for (name in c("gephi_default", "ggsci_gephi_default")) {
    expect_error(pal_show_ggsci(name, output = "gg"), "Gephi.*generator")
  }
  expect_warning(mixed <- pal_show_ggsci(c("npg_nrc", "gephi_default"), output = "gg"),
                 "Gephi.*generator")
  expect_identical(unique(as.character(mixed[["data"]][["palette"]])), "ggsci_npg_nrc")
  database[["npg"]][["nrc"]] <- "invalid-colour"
  expect_error(pal_show_ggsci("npg_nrc", output = "gg"), "invalid colours")
  database <- fixed
  expect_error(pal_show_ggsci("gephi_", output = "gg"), "No matching ggsci palettes")
  expect_identical(.Random.seed, before_rng)
})

test_that("palette rebuilds exclude Gephi generator presets", {
  script <- normalizePath(test_path("..", "..", "data-raw", "build_palette_list.R"),
                          mustWork = FALSE)
  skip_if_not(file.exists(script))
  packages <- c("RColorBrewer", "ggsci", "viridis", "rcartocolor", "nord",
                "dichromat", "pals", "colorspace")
  for (pkg in packages) skip_if_not_installed(pkg)
  original <- utils::getFromNamespace
  database <- original("ggsci_db", "ggsci")
  database[["gephi"]] <- list(default = c(hmin = 0, hmax = 360, cmin = 0,
                                         cmax = 3, lmin = 0, lmax = 1.5))
  testthat::local_mocked_bindings(getFromNamespace = function(x, ns, ...) {
    if (identical(x, "ggsci_db") && identical(ns, "ggsci")) return(database)
    original(x, ns, ...)
  }, .package = "utils")
  work <- withr::local_tempdir()
  writeLines("Package: UtilsR", file.path(work, "DESCRIPTION"))
  dir.create(file.path(work, "data"))
  withr::local_dir(work)
  palette_list <- list(ggsci_npg_nrc = structure(unname(database[["npg"]][["nrc"]]),
                                               type = "discrete"))
  save(palette_list, file = "data/palette_list.rda")
  messages <- capture.output(sys.source(script, envir = new.env()), type = "message")
  expect_true(any(grepl("Gephi.*generator", messages)))
  rebuilt <- new.env(parent = emptyenv())
  load("data/palette_list.rda", envir = rebuilt)
  expect_true(all(c("ggsci_npg_nrc", "ggsci_gsea_default") %in% names(rebuilt[["palette_list"]])))
  expect_false(any(grepl("^ggsci_gephi_", names(rebuilt[["palette_list"]]))))
  expect_identical(rebuilt[["palette_list"]][["ggsci_npg_nrc"]], palette_list[["ggsci_npg_nrc"]])
  before <- readBin("data/palette_list.rda", "raw", file.info("data/palette_list.rda")[["size"]])
  database[["npg"]][["nrc"]] <- "invalid-colour"
  expect_error(suppressMessages(sys.source(script, envir = new.env())),
               "Invalid generated palettes: ggsci_npg_nrc")
  expect_identical(readBin("data/palette_list.rda", "raw", file.info("data/palette_list.rda")[["size"]]), before)
})

test_that("palette catalogue names wrap without changing swatch widths", {
  keys <- c("ggsci_cosmic_signature_substitutions", "dichromat_BluetoDarkOrange.12")
  tbl <- pal_show(keys, max_colors = 3, output = "gt")
  expect_identical(tbl[["_data"]]$palette, keys)
  html <- gt::as_raw_html(tbl)
  cells <- regmatches(html, gregexpr(
    '(?s)<td\\b[^>]*headers="palette"[^>]*>.*?</td>', html, perl = TRUE
  ))[[1L]]
  expect_length(cells, 2L)
  expect_identical(grepl("overflow-wrap:\\s*anywhere", cells), c(TRUE, TRUE))
  expect_length(regmatches(html, gregexpr("width:\\s*20px", html))[[1L]], 6L)
  viewers <- list(
    function() pal_show_brewer("Set1", n = 3, output = "gt"),
    function() pal_show_hcl("Viridis", n = 3, output = "gt"),
    function() pal_show_viridis("viridis", n = 3, output = "gt")
  )
  if (requireNamespace("ggsci", quietly = TRUE)) {
    viewers <- c(viewers, list(function() pal_show_ggsci("npg_nrc", n = 3, output = "gt")))
  }
  for (viewer in viewers) {
    html <- gt::as_raw_html(viewer())
    cells <- regmatches(html, gregexpr(
      '(?s)<td\\b[^>]*headers="palette"[^>]*>.*?</td>', html, perl = TRUE
    ))[[1L]]
    expect_length(cells, 1L)
    expect_identical(grepl("overflow-wrap:\\s*anywhere", cells), TRUE)
  }
})

expect_palette_preview_no_warning <- function(code) {
  warnings <- character()
  value <- withCallingHandlers(force(code), warning = function(w) {
    warnings <<- c(warnings, conditionMessage(w))
    invokeRestart("muffleWarning")
  })
  expect_identical(warnings, character())
  value
}

test_that("palette HEX fallbacks retain source colours across document formats", {
  viewers <- list(
    list(fun = pal_show, args = list(palette = "Set1")),
    list(fun = pal_show_brewer, args = list(palette = "Set1")),
    list(fun = pal_show_hcl, args = list(palette = "Viridis")),
    list(fun = pal_show_viridis, args = list(palette = "viridis", alpha = 0.5))
  )
  if (requireNamespace("ggsci", quietly = TRUE)) {
    viewers <- c(viewers, list(list(fun = pal_show_ggsci,
      args = list(palette = "npg_nrc", alpha = 0.5, reverse = TRUE))))
  }
  for (viewer in viewers) {
    args <- c(viewer[["args"]], list(n = 3, max_colors = 2))
    plot <- do.call(viewer[["fun"]], c(args, list(output = "gg")))
    expected <- toupper(plot[["data"]][["color"]])
    opaque <- nchar(expected) == 9L & substr(expected, 8L, 9L) == "FF"
    expected[opaque] <- substr(expected[opaque], 1L, 7L)
    table <- do.call(viewer[["fun"]], c(args, list(output = "gt")))
    expect_identical(table[["_data"]][["n_colors"]], "2 / 3")
    html <- expect_palette_preview_no_warning(gt::as_raw_html(table))
    expect_true(all(vapply(table[["_data"]][["preview"]], grepl,
                           logical(1), x = html, fixed = TRUE)))
    for (output in c("latex", "rtf", "word", "plain", "grid")) {
      cells <- expect_palette_preview_no_warning(gt::extract_cells(table, columns = "preview", output = output))
      text <- paste(expected, collapse = " ")
      if (output == "latex") text <- gsub("#", "\\#", text, fixed = TRUE)
      expect_identical(unname(cells), text, info = output)
    }
    latex <- expect_palette_preview_no_warning(as.character(gt::as_latex(table)))
    expect_true(all(vapply(expected, function(x) grepl(paste0("\\", x), latex, fixed = TRUE), logical(1))))
    if ("as_word" %in% getNamespaceExports("gt")) {
      word <- expect_palette_preview_no_warning(as.character(gt::as_word(table)))
      xml <- paste0('<root xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">',
                    word, "</root>")
      expect_s3_class(xml2::read_xml(xml), "xml_document")
      expect_true(all(vapply(expected, grepl, logical(1), x = word, fixed = TRUE)))
    }
  }
})

test_that("colour vector HEX fallbacks retain alpha and row boundaries", {
  colours <- c(Clear = "#FFFFFF00", Half = "#11223380", Opaque = "#AABBCC")
  expected <- unname(colours)
  table <- pal_show(colours, output = "gt")
  for (output in c("latex", "rtf", "word", "plain", "grid")) {
    cells <- expect_palette_preview_no_warning(gt::extract_cells(table, columns = "preview", output = output))
    reference <- if (output == "latex") gsub("#", "\\#", expected, fixed = TRUE) else expected
    expect_identical(unname(cells), reference, info = output)
  }
  expect_identical(table[["_data"]][["hex"]], expected)
  expect_identical(table[["_data"]][["name"]], names(colours))
  html <- expect_palette_preview_no_warning(gt::as_raw_html(table))
  expect_true(all(vapply(table[["_data"]][["preview"]], grepl,
                         logical(1), x = html, fixed = TRUE)))
})

test_that("colour vector LaTeX tables give long names room to wrap", {
  name <- "Tumour-associated macrophages with high interferon response"
  tbl <- pal_show(stats::setNames(c("#11223380", "#CC6600"), c(name, "Dendritic cells")))
  latex <- as.character(gt::as_latex(tbl))
  expect_match(latex, "0.41\\linewidth", fixed = TRUE)
  expect_match(latex, "Tumour-\\allowbreak{}associated", fixed = TRUE)
  expect_match(latex, "\\#11223380", fixed = TRUE)
  expect_match(gt::as_raw_html(tbl), name, fixed = TRUE)
  plain <- as.character(gt::as_latex(pal_show(c("#11223380", "#CC6600"))))
  expect_match(plain, "0.45\\linewidth", fixed = TRUE)
})

test_that("colour vector LaTeX tables repeat headings and allow page breaks", {
  colours <- list(
    unname(grDevices::rainbow(60)),
    stats::setNames(grDevices::rainbow(20),
      paste("Tumour-associated macrophages with high interferon response", seq_len(20)))
  )
  for (cols in colours) {
    table <- pal_show(cols, max_colors = Inf)
    latex <- as.character(gt::as_latex(table))
    expect_match(latex, "\\begin{longtable}", fixed = TRUE)
    expect_match(latex, "\\endhead", fixed = TRUE)
    expect_match(latex, "\\end{longtable}", fixed = TRUE)
    expect_identical(unname(gt::extract_cells(table, columns = "preview", output = "latex")),
                     paste0("\\", unname(cols)))
  }

  short <- gt::tab_options(pal_show(c("#11223380", "#CC6600")),
    latex.use_longtable = FALSE, latex.header_repeat = FALSE)
  latex <- as.character(gt::as_latex(short))
  expect_match(latex, "\\begin{tabular*}", fixed = TRUE)
  expect_match(latex, "\\end{tabular*}", fixed = TRUE)
  expect_identical(grepl("\\endhead", latex, fixed = TRUE), FALSE)
})

test_that("palette preview formatters do not retain their source tables", {
  for (palette in list("Set1", c(Clear = "#FFFFFF00", Half = "#11223380"))) {
    table <- pal_show(palette, output = "gt")
    formats <- table[["_formats"]]
    preview <- Filter(function(x) identical(x[["cols"]], "preview"), formats)[[1L]]
    for (output in c("latex", "word", "rtf", "default")) {
      fn <- preview[["func"]][[output]]
      expect_false(exists("data", envir = environment(fn), inherits = FALSE))
    }
    restored <- unserialize(serialize(table, NULL))
    expect_identical(gt::extract_cells(restored, columns = "preview", output = "latex"),
                     gt::extract_cells(table, columns = "preview", output = "latex"))
  }
})

test_that("palette HEX fallbacks are used during document knitting", {
  table <- pal_show_viridis("viridis", n = 3, output = "gt")
  original <- knitr::opts_knit$get("rmarkdown.pandoc.to")
  withr::defer(knitr::opts_knit$set(rmarkdown.pandoc.to = original))
  for (format in c("latex", "docx", "rtf")) {
    knitr::opts_knit$set(rmarkdown.pandoc.to = format)
    printed <- capture.output(value <- expect_palette_preview_no_warning(knitr::knit_print(table)))
    document <- paste(c(as.character(value), printed), collapse = "\n")
    for (colour in c("#440154", "#21908C", "#FDE725")) {
      reference <- if (format == "latex") paste0("\\", colour) else colour
      expect_match(document, reference, fixed = TRUE)
    }
  }
})

test_that("palette validation reuses large repeated colour inputs", {
  native <- grDevices::col2rgb
  parsed <- integer()
  testthat::local_mocked_bindings(col2rgb = function(col, ...) {
    parsed <<- c(parsed, length(col))
    native(col, ...)
  }, .package = "grDevices")

  cols <- rep(c("royalblue4", "#0000FF80"), 10000L)
  before <- cols
  expect_true(.pal_are_colors(cols))
  expect_identical(parsed, 2L)
  parsed <- integer()
  expect_true(.pal_are_colors(c("red", "blue", "red")))
  expect_identical(parsed, 3L)
  parsed <- integer()
  distinct <- c("royalblue4", sprintf("#%06X", seq_len(1999L)))
  expect_true(.pal_are_colors(distinct))
  expect_identical(parsed, length(distinct))

  p <- suppressMessages(pal_show(cols, max_colors = 20, output = "gg"))
  expect_identical(p$data$hex, rep(c("#27408B", "#0000FF80"), 10L))
  tbl <- suppressMessages(pal_show(list(repeated = cols), max_colors = 20, output = "gt"))
  expect_identical(tbl[["_data"]]$n_colors, "20 / 20000")
  expect_length(regmatches(tbl[["_data"]]$preview, gregexpr("<span ", tbl[["_data"]]$preview))[[1L]], 20L)
  invisible(capture.output(console <- suppressMessages(pal_show(cols, max_colors = 20, output = "console"))))
  expect_identical(as.character(console), cols[seq_len(20L)])
  expect_true(.pal_are_colors(c(cols, "NA")))
  for (bad in c("not-a-colour", "1")) {
    invalid <- cols
    invalid[length(invalid)] <- bad
    expect_false(.pal_are_colors(invalid))
    expect_error(pal_show(invalid, max_colors = 2, output = "gg"), "No matching palettes")
    expect_error(pal_show(list(invalid = invalid), max_colors = 2, output = "gt"), "invalid colours")
  }
  missing <- cols
  missing[length(missing)] <- NA_character_
  expect_false(.pal_are_colors(missing))
  expect_identical(cols, before)
})

test_that("catalogue swatches expose their hexadecimal values", {
  check_swatches <- function(tbl, expected) {
    html <- gt::as_raw_html(tbl)
    spans <- regmatches(html, gregexpr(
      '<span\\b[^>]*style="display:inline-block;width:20px;[^>]*>', html, perl = TRUE
    ))[[1L]]
    expect_length(spans, length(expected))
    attribute <- function(name) {
      pattern <- paste0('.*\\b', name, '="([^"]*)".*')
      ifelse(grepl(pattern, spans), sub(pattern, "\\1", spans), NA_character_)
    }
    expect_identical(attribute("title"), expected)
    expect_identical(attribute("aria-label"), expected)
    expect_identical(attribute("role"), rep("img", length(expected)))
    for (i in seq_along(expected)) {
      expect_match(spans[[i]], paste0("background:", expected[[i]], ";"), fixed = TRUE)
    }
  }
  tbl <- pal_show("Set1", n = 3, output = "gt")
  expect_identical(tbl[["_data"]]$palette, "Set1")
  expect_identical(tbl[["_data"]]$n_colors, "3")
  check_swatches(tbl, c("#E41A1C", "#377EB8", "#4DAF4A"))
  cols <- c("red", "#0000FF80", "transparent", "red")
  tbl <- pal_show(list(custom = cols), output = "gt")
  check_swatches(tbl, c("#FF0000", "#0000FF80", "#FFFFFF00", "#FF0000"))
  viewers <- list(
    list(fun = pal_show_brewer, palette = "Set1"),
    list(fun = pal_show_hcl, palette = "Viridis"),
    list(fun = pal_show_viridis, palette = "viridis")
  )
  if (requireNamespace("ggsci", quietly = TRUE)) {
    viewers <- c(viewers, list(list(fun = pal_show_ggsci, palette = "npg_nrc")))
  }
  for (viewer in viewers) {
    tbl <- viewer$fun(viewer$palette, n = 3, output = "gt")
    p <- viewer$fun(viewer$palette, n = 3, output = "gg")
    check_swatches(tbl, .pal_hex(p$data$color))
  }
})

test_that("palette percentage widths keep equivalent user values", {
  skip_if_not_installed("xml2")
  for (case in source_palette_border_cases()) {
    tbl <- do.call(case$fun, c(list(palette = case$palette, output = "gt"), case$args))
    variants <- list(
      gt::cols_width(tbl, palette ~ "28%", type ~ "18%", n_colors ~ "18%", preview ~ "36%"),
      gt::cols_width(tbl, palette ~ "28.0%", type ~ "18.00%", n_colors ~ "18.000%", preview ~ "36.0000%")
    )
    for (changed in variants) {
      changed <- gt::tab_options(changed, table.width = "100.0%", container.width = gt::pct(100))
      for (inline in c(TRUE, FALSE)) {
        doc <- xml2::read_html(gt::as_raw_html(changed, inline_css = inline))
        styles <- xml2::xml_attr(xml2::xml_find_all(doc, "//colgroup/col"), "style")
        expect_identical(grepl("%", styles, fixed = TRUE), rep(TRUE, 4))
        expect_equal(as.numeric(gsub("[^0-9.]", "", styles)), c(28, 18, 18, 36))
        expect_match(xml2::xml_attr(xml2::xml_find_first(doc, "//table"), "style"),
                     "width:\\s*100(?:\\.0+)?%;")
      }
    }
  }
})

test_that("palette percentage widths remain usable in a browser", {
  skip_if_not_installed("xml2")
  chrome <- unname(Sys.which(c("google-chrome", "chromium", "chromium-browser", "chrome")))
  chrome <- chrome[nzchar(chrome)]
  if (.Platform$OS.type == "windows") {
    candidates <- c(file.path(Sys.getenv("PROGRAMFILES"), "Google/Chrome/Application/chrome.exe"),
      file.path(Sys.getenv("PROGRAMFILES(X86)"), "Microsoft/Edge/Application/msedge.exe"))
    chrome <- c(chrome, candidates[file.exists(candidates)])
  }
  skip_if(length(chrome) == 0L, "A Chromium browser is required for rendered width checks")
  path <- withr::local_tempdir()
  sections <- character()
  for (case in list(list(fun = pal_show, palette = "viridis", args = list(n = 20)))) {
    tbl <- do.call(case$fun, c(list(palette = case$palette, output = "gt"), case$args))
    plain <- gt::cols_width(tbl, palette ~ "28%", type ~ "18%", n_colors ~ "18%", preview ~ "36%")
    decimal <- gt::cols_width(tbl, palette ~ "28.0%", type ~ "18.00%", n_colors ~ "18.000%", preview ~ "36.0000%")
    variants <- list(default = tbl, narrow = tbl, columns_only = plain,
      pixels = gt::cols_width(tbl, palette ~ gt::px(90)),
      hidden = gt::cols_hide(tbl, preview),
      raw_plain = pal_show(c("#112233", "#445566")),
      raw_named = pal_show(c(A = "#112233", B = "#445566")),
      percent_plain = gt::tab_options(plain, table.width = "100%", container.width = gt::pct(100)),
      percent_decimal = gt::tab_options(decimal, table.width = "100%", container.width = gt::pct(100)),
      table_decimal = gt::tab_options(plain, table.width = "100.0%", container.width = gt::pct(100)))
    for (kind in names(variants)) for (inline in c(TRUE, FALSE)) {
      container_width <- if (kind == "narrow") 350 else 1000
      sections <- c(sections, paste0('<section data-kind="', kind, '" style="width:', container_width, 'px">',
        gt::as_raw_html(variants[[kind]], inline_css = inline), '</section>'))
    }
  }
  script <- paste0('<script>window.addEventListener("load",()=>{',
    'document.querySelectorAll("section").forEach(s=>{const t=s.querySelector("table"),',
    'r=t.tBodies[0].rows[0],sp=[...r.querySelectorAll("span[role=img]")];',
    's.dataset.actualWidth=t.getBoundingClientRect().width;',
    's.dataset.containerWidth=t.parentElement.clientWidth;s.dataset.scrollWidth=t.parentElement.scrollWidth;',
    's.dataset.columns=[...r.children].map(c=>c.getBoundingClientRect().width).join(",");',
    's.dataset.swatches=sp.map(x=>x.getBoundingClientRect().width).join(",");',
    's.dataset.lines=new Set(sp.map(x=>Math.round(x.getBoundingClientRect().top))).size;',
    '});});</script>')
  input <- file.path(path, "widths.html")
  output <- file.path(path, "widths-dom.html")
  writeLines(paste0('<!doctype html><html><head><meta charset="utf-8"></head><body>',
    paste(sections, collapse = "\n"), script, '</body></html>'), input, useBytes = TRUE)
  profile <- file.path(path, "profile")
  status <- system2(chrome[[1L]], c("--headless", "--disable-gpu", "--no-first-run",
    "--no-default-browser-check", "--virtual-time-budget=1000", "--dump-dom",
    shQuote(paste0("--user-data-dir=", profile)),
    shQuote(paste0("file:///", normalizePath(input, winslash = "/")))),
    stdout = output, stderr = file.path(path, "browser.log"), timeout = 25)
  expect_identical(status, 0L)
  doc <- xml2::read_html(output)
  nodes <- xml2::xml_find_all(doc, "//section[@data-kind]")
  expect_length(nodes, length(sections))
  for (node in nodes) {
    kind <- xml2::xml_attr(node, "data-kind")
    width <- as.numeric(xml2::xml_attr(node, "data-actual-width"))
    expect_gt(width, 1, label = paste("table width", kind))
    if (grepl("^raw_", kind)) {
      expect_lt(width, 500)
      next
    }
    columns <- as.numeric(strsplit(xml2::xml_attr(node, "data-columns"), ",", fixed = TRUE)[[1L]])
    if (kind == "pixels") expect_equal(columns, c(90, 80, 70, 410), tolerance = 0.1)
    if (kind == "hidden") expect_equal(columns, c(180, 80, 70), tolerance = 0.1)
    if (kind == "hidden") next
    spans <- as.numeric(strsplit(xml2::xml_attr(node, "data-swatches"), ",", fixed = TRUE)[[1L]])
    expect_equal(spans, rep(20, 20), tolerance = 0.1)
    if (kind %in% c("default", "narrow")) expect_identical(xml2::xml_attr(node, "data-lines"), "1")
    if (kind == "narrow") {
      expect_equal(columns, c(180, 80, 70, 410), tolerance = 0.1)
      expect_equal(width, 740, tolerance = 0.1)
      expect_equal(as.numeric(xml2::xml_attr(node, "data-container-width")), 350)
      expect_gte(as.numeric(xml2::xml_attr(node, "data-scroll-width")), 740)
    }
    if (kind %in% c("percent_plain", "percent_decimal", "table_decimal")) {
      expect_equal(width, 1000, tolerance = 0.1)
      columns <- as.numeric(strsplit(xml2::xml_attr(node, "data-columns"), ",", fixed = TRUE)[[1L]])
      expect_equal(columns, c(280, 180, 180, 360), tolerance = 0.1)
    }
  }
})

test_that("HCL palette viewers normalize backslash separators like base R", {
  aliases <- c("Dark\\3", "dA\\rK_-(3).", "Vi\\r")
  canonical <- c("Dark 3", "Dark 3", "Viridis")
  for (i in seq_along(aliases)) {
    expected <- grDevices::hcl.colors(3, aliases[[i]])
    expect_identical(expected, grDevices::hcl.colors(3, canonical[[i]]))
    expect_source_single_preview(pal_show_hcl, aliases[[i]], list(n = 3), expected, "3")
    tbl <- pal_show_hcl(aliases[[i]], n = 3, output = "gt")
    expect_identical(tbl[["_data"]]$palette, canonical[[i]])
  }
  tbl <- pal_show_hcl(c("Dark\\3", "Dark_3", "Dark 3"), n = 3, output = "gt")
  expect_identical(tbl[["_data"]]$palette, "Dark 3")
  expect_error(pal_show_hcl("D\\a", n = 3), "ambiguous HCL names")
})

test_that("palette previews avoid unused and duplicate contrast calculations", {
  withr::local_options(cli.num_colors = 1)
  fn <- .pal_show_colors
  e <- new.env(parent = environment(fn))
  conversions <- lookups <- 0L
  e$.pal_hex <- function(...) {
    conversions <<- conversions + 1L
    .pal_hex(...)
  }
  e$strtoi <- function(x, ...) {
    lookups <<- lookups + length(x)
    base::strtoi(x, ...)
  }
  environment(fn) <- e
  colors <- grDevices::rainbow(32, alpha = .5)
  invisible(utils::capture.output(result <- fn(colors, output = "console", max_colors = Inf)))
  expect_identical(result, colors)
  expect_identical(conversions, 0L)
  expect_identical(lookups, 0L)
  lookups <- 0L
  table <- fn(colors, output = "gt", max_colors = Inf)
  expect_lte(lookups, 4L * length(colors))
  expect_equal(nrow(table[["_data"]]), length(colors))
  expect_true(all(grepl("<span style=", table[["_data"]]$preview, fixed = TRUE)))
})

test_that("numeric palette placement skips plain missing masks", {
  numeric_values <- .pal_numeric_values
  calls <- 0L
  environment(numeric_values) <- list2env(list(is.na = function(x) {
    calls <<- calls + 1L
    base::is.na(x)
  }), parent = environment(numeric_values))
  x <- c(-1, 1, NA_real_, NaN, -Inf, Inf)
  expect_identical(is.finite(numeric_values(x)), c(TRUE, TRUE, rep(FALSE, 4L)))
  expect_identical(calls, 0L)
  expect_identical(pal_get(c("red", "blue"), x = x)[1:2],
                   pal_get(c("red", "blue"), x = x[1:2]))
  expect_true(all(is.na(pal_get(c("red", "blue"), x = x)[3:6])))
  if (requireNamespace("haven", quietly = TRUE)) {
    labelled <- haven::labelled_spss(c(1, 99), na_values = 99)
    expect_identical(numeric_values(labelled), c(1, NA_real_))
  }
})

test_that("single-colour ramps bypass interpolation and retain alpha bytes", {
  colors <- c("red", "transparent", "#12345680", "#ABCDEF00", "#112233FF")
  args <- expand.grid(colour = colors, alpha = c(0, 0.4, .9999, 1),
                      stringsAsFactors = FALSE)
  x <- c(1, 2, NA, 4)
  reference <- lapply(seq_len(nrow(args)), function(i) {
    pal_get(args$colour[i], x = x, alpha = args$alpha[i])
  })
  testthat::local_mocked_bindings(colorRamp = function(...) stop("constructed an interpolator"),
                                .package = "grDevices")
  for (i in seq_len(nrow(args))) {
    expect_identical(pal_get(args$colour[i], x = x, alpha = args$alpha[i]), reference[[i]])
  }
})

test_that("finite palette placement keeps its original coordinate storage", {
  skip_if_not_installed("lobstr")
  fn <- .pal_numeric_positions
  addresses <- character()
  observe <- function(extreme) function(x, ...) {
    addresses <<- c(addresses, lobstr::obj_addr(x))
    extreme(x, ...)
  }
  environment(fn) <- list2env(list(min = observe(base::min), max = observe(base::max)),
                             parent = environment(fn))
  values <- as.double(seq_len(400L))
  result <- fn(values, FALSE)
  expect_identical(addresses, rep(lobstr::obj_addr(values), 2L))
  expect_identical(result, .pal_numeric_positions(values, FALSE))
  expect_identical(fn(c(values, NA_real_), TRUE), .pal_numeric_positions(c(values, NA_real_), TRUE))
})

test_that("palette previews calculate contrast in bounded channel passes", {
  colors <- c(grDevices::rainbow(32L, alpha = .5), grDevices::grey(seq(0, 1, length.out = 32L)))
  expected <- .pal_show_colors(colors, max_colors = Inf)$data
  fn <- .pal_show_colors
  env <- new.env(parent = environment(fn))
  calls <- 0L
  env$strtoi <- function(...) {
    calls <<- calls + 1L
    if (calls > 4L) stop("too many scalar channel conversions")
    base::strtoi(...)
  }
  environment(fn) <- env
  result <- fn(colors, max_colors = Inf)$data
  expect_identical(result$fg, expected$fg)
  expect_identical(result$hex, expected$hex)
})

test_that("opaque palette swatches use RGB without trimming alpha", {
  fn <- .pal_hex
  env <- new.env(parent = environment(fn))
  env$substr <- function(x, ...) {
    if (length(x) > 16L) stop("trimmed a complete opaque palette")
    base::substr(x, ...)
  }
  environment(fn) <- env
  x <- rep(c("red", "#00ff00", "#0000FFFF", "white"), 50L)
  expect_identical(fn(x), rep(c("#FF0000", "#00FF00", "#0000FF", "#FFFFFF"), 50L))
  expect_identical(fn(c("red", "#11223380", "transparent", NA)),
    c("#FF0000", "#11223380", "#FFFFFF00", "#FFFFFF00"))
  expect_identical(fn(character()), character())
})

test_that("palette catalogue headings reuse the resolved console width", {
  fn <- pal_list
  env <- new.env(parent = environment(fn))
  calls <- 0L
  env$console_width <- function() {
    calls <<- calls + 1L
    if (calls > 1L) stop("queried console width for another heading")
    80L
  }
  original <- .pal_print_heading
  environment(original) <- env
  env$.pal_print_heading <- original
  environment(fn) <- env
  withr::local_options(cli.width = 80L)
  expected <- capture.output(pal_list("^(Set1|Set2|Set3)$", show = FALSE))
  expect_identical(capture.output(fn("^(Set1|Set2|Set3)$", show = FALSE)), expected)
  expect_identical(calls, 1L)
})

test_that("one-colour previews preserve alpha without constructing ramps", {
  x <- structure("#FF000080", type = "discrete")
  expected <- .pal_resize(x, 3L, 10000000L)
  local_mocked_bindings(colorRamp = function(...) stop("built a ramp for a one-colour preview"),
                        .package = "grDevices")
  expect_identical(.pal_resize(x, 3L, 10000000L), expected)
  expect_identical(as.character(expected), rep("#FF000080", 3L))
  expect_identical(as.character(.pal_resize("red", 2L, 4L)), rep("#FF0000", 2L))
})

test_that("palette lists reuse discrete mapping levels", {
  palettes <- list(a = c("red", "blue"), b = "#22334480", c = c("orange", "grey"))
  x <- factor(c("first", "", NA), levels = c("unused", "first", "", NA), exclude = NULL)
  expected <- pal_get(palettes, x = x, reverse = TRUE, alpha = .65)
  fn <- .pal_apply
  local_mocked_bindings(.pal_apply = function(cols, n, x, reverse, alpha, ...) {
    if (!"discrete_levels" %in% names(list(...))) stop("read discrete palette mapping levels repeatedly")
    fn(cols, n, x, reverse, alpha, ...)
  }, .package = "UtilsR")
  expect_identical(pal_get(palettes, x = x, reverse = TRUE, alpha = .65), expected)
  expect_identical(pal_get(palettes, x = character()), lapply(palettes, function(x) setNames(character(), character())))
})

test_that("palette colour detection handles malformed byte encodings quietly", {
  for (encoding in c("UTF-8", "bytes")) {
    bad <- rawToChar(as.raw(255L))
    Encoding(bad) <- encoding
    expect_no_warning(expect_false(.pal_are_colors(c("red", bad))))
    expect_no_warning(expect_error(pal_show(c("red", bad), output = "gg"), "No matching palettes"))
  }
  expect_false(.pal_are_colors(c("red", "1")))
  expect_true(.pal_are_colors(c("red", "#22334480")))
})

test_that("finite palette positions return their colours without a missing buffer", {
  fn <- .pal_apply_positions
  env <- new.env(parent = environment(fn))
  env$rep <- function(x, ...) {
    if (identical(x, NA_character_)) stop("allocated the missing-value colour buffer")
    base::rep(x, ...)
  }
  environment(fn) <- env
  cols <- c("#FF000080", "blue")
  for (x in list(seq(1, 5, length.out = 150L), rep(1:3, 100L), rep(2, 10L))) {
    map <- .pal_numeric_positions(x, reverse = TRUE)
    expect_identical(fn(cols, map, 1), .pal_apply_positions(cols, map, 1))
  }
  expect_identical(pal_get(cols, x = c(1, NA, 3))[2L], NA_character_)
})

test_that("console colour swatches decode a repeated palette once", {
  withr::local_options(cli.num_colors = 1L)
  colors <- stats::setNames(rep(c("red", "blue", "#CCDDFF80"), 350), paste0("c", 1:1050))
  fn <- show_color
  env <- new.env(parent = environment(fn))
  decoded <- integer()
  env$.pal_hex <- function(colors, rgba) {
    decoded <<- c(decoded, ncol(rgba))
    .pal_hex(colors, rgba)
  }
  environment(fn) <- env
  expected <- capture.output(value <- show_color(colors, rev = TRUE))
  actual <- capture.output(result <- fn(colors, rev = TRUE))
  expect_identical(decoded, 3L, info = "decoded every recurring swatch")
  expect_identical(actual, expected)
  expect_identical(result, value)
})

test_that("complete discrete palette keys avoid missingness slicing", {
  value <- rep(c("b", "a", "c"), 1000L)
  fn <- .pal_discrete_levels
  env <- new.env(parent = environment(fn))
  env$is.na <- function(x) {
    if (identical(substitute(x), quote(x)) && length(x) == length(value)) stop("allocated a complete category missingness mask")
    base::is.na(x)
  }
  environment(fn) <- env
  expect_identical(fn(value), .pal_discrete_levels(value))
  expect_identical(fn(c(value, NA_character_)), c("b", "a", "c"))
})

test_that("palette positions scale distinct repeated numeric keys", {
  x <- rep(c(-1e308, 0, 1e308, NA_real_), 600)
  expected <- .pal_numeric_positions(x, reverse = TRUE)
  fn <- .pal_numeric_positions
  environment(fn) <- list2env(list("-" = function(e1, e2) {
    if (length(e1) > 8L || (!missing(e2) && length(e2) > 8L))
      stop("repeated palette arithmetic")
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  }), parent = environment(fn))
  expect_identical(fn(x, TRUE), expected)
  expect_identical(fn(rep(5, 2400), FALSE), .pal_numeric_positions(rep(5, 2400), FALSE))
})

test_that("opaque palette previews skip empty alpha channel assignments", {
  colors <- c("red", "blue", "green")
  expected <- .pal_show_colors(colors, output = "gg", max_colors = 3)$data
  fn <- .pal_show_colors
  environment(fn) <- list2env(list("[<-" = function(x, i, ..., value) {
    if (is.numeric(x) && length(x) == 3L && is.logical(i) && !any(i))
      stop("empty preview compositing")
    base::"[<-"(x, i, ..., value = value)
  }), parent = environment(fn))
  expect_identical(fn(colors, output = "gg", max_colors = 3)$data, expected)
})

test_that("complete AsIs palette values skip redundant missingness restoration", {
  x <- I(as.double(1:40))
  fn <- .pal_numeric_values
  environment(fn) <- list2env(list(is.na = function(value) {
    if (identical(value, x)) stop("complete AsIs missingness rescan")
    base::is.na(value)
  }), parent = environment(fn))
  expect_identical(fn(x), as.numeric(x))
  expect_identical(fn(I(c(1, NaN, NA))), c(1, NA_real_, NA_real_))
})

test_that("palette lists avoid factoring ordinary discrete dictionary inputs", {
  palettes <- list(one = c("red", "blue", "gold"), two = "#22334480")
  fn <- pal_get
  environment(fn) <- list2env(list(factor = function(...) stop("palette categories refactored")),
    parent = environment(fn))
  for (x in list(c("B", "", NA, "A", "B"), c(TRUE, NA, FALSE, TRUE), character())) {
    expect_identical(fn(palettes, x = x, reverse = TRUE, alpha = .7),
      pal_get(palettes, x = x, reverse = TRUE, alpha = .7))
  }
})

test_that("palette preview contrast reuses decoded RGBA", {
  colors <- c("black", "#00000040", "#000000A0", "white", "#00000000", "#FF000088")
  expected <- .pal_show_colors(colors, max_colors = Inf)$data
  fn <- .pal_show_colors
  env <- new.env(parent = environment(fn))
  env$strtoi <- function(...) stop("parsed RGB hex again")
  environment(fn) <- env
  result <- fn(colors, max_colors = Inf)$data
  expect_identical(result[, c("hex", "fg")], expected[, c("hex", "fg")])
})

test_that("palette numeric positions verify repetition beyond the sample", {
  x <- as.double(seq_len(12000L))
  x[round(seq.int(1, length(x), length.out = 1024L))] <- 0
  expected <- 1 - (x - min(x)) / (max(x) - min(x))
  fn <- .pal_numeric_positions
  env <- new.env(parent = environment(fn))
  env$match <- function(x, table, ...) {
    if (length(table) > 6000L) stop("matched a mostly unique palette vector")
    base::match(x, table, ...)
  }
  environment(fn) <- env
  observed <- fn(x, reverse = TRUE)
  expect_identical(observed$at, expected)
  expect_null(observed$index)
})

test_that("palette lists skip lookups for mostly unique inputs", {
  x <- as.double(seq_len(10000L))
  x[round(seq.int(1, length(x), length.out = 1024L))] <- 0
  palettes <- list(a = c("red", "blue"), b = c("black", "yellow"))
  expected <- pal_get(palettes, x = x, reverse = TRUE)
  fn <- pal_get
  env <- new.env(parent = environment(fn))
  env$match <- function(x, table, ...) {
    if (is.numeric(table) && length(table) > 5000L) stop("allocated a high-cardinality palette list lookup")
    base::match(x, table, ...)
  }
  environment(fn) <- env
  expect_identical(fn(palettes, x = x, reverse = TRUE), expected)
})

test_that("palette catalogues reuse palette positions without repeating names", {
  palettes <- list(second = c("red", "white"), first = "blue", third = c("green", "grey"))
  fn <- .pal_show_gg
  env <- new.env(parent = environment(fn))
  env$rep <- function(x, ...) {
    if (identical(x, names(palettes))) stop("expanded every palette name into swatch text")
    base::rep(x, ...)
  }
  environment(fn) <- env
  expect_identical(fn(palettes)$data, .pal_show_gg(palettes)$data)
})

test_that("repeated palette keys keep their lookup when scaling stays distinct", {
  x <- rep(c(-1e308, 0, 1e308), 600L)
  fn <- .pal_numeric_positions
  env <- new.env(parent = environment(fn))
  env$match <- function(x, table, ...) {
    if (identical(x, c(1, .5, 0))) stop("matched normalized palette keys again")
    base::match(x, table, ...)
  }
  environment(fn) <- env
  expected <- list(n = length(x), placed = NULL, at = c(1, .5, 0),
    index = rep(1:3, 600L))
  expect_identical(fn(x, TRUE), expected)
  tied <- rep(c(1e-100, 2e-100, 1e100), 600L)
  map <- fn(tied, TRUE)
  expect_identical(map$at[map$index], rep(c(1, 1, 0), 600L))
})

test_that("viridis previews select RGB knots without copying map rows", {
  fn <- .pal_viridis_preview
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, i, ...) {
    if (is.data.frame(x)) stop("copied viridis map rows")
    base::"["(x, i, ...)
  }
  environment(fn) <- env
  index <- c(1L, 3L, 17L, 99L)
  for (pal in c("magma", "mako", "cividis", "turbo")) {
    actual <- fn(99L, pal, index, .6, .2, .9, -1)
    expect_identical(actual, .pal_viridis_preview(99L, pal, index, .6, .2, .9, -1))
  }
})

test_that("opacity skips reindexing a mostly distinct palette after probing", {
  n <- 2400L
  cols <- sprintf("#%06X", seq_len(n))
  cols[round(seq.int(1L, n, length.out = 1024L))] <- "red"
  fn <- .pal_apply
  env <- new.env(parent = environment(fn))
  env$match <- function(x, table, ...) {
    if (length(x) == n && length(table) > n / 2L) stop("reindexed mostly distinct opacity colours")
    base::match(x, table, ...)
  }
  environment(fn) <- env
  expect_identical(fn(cols, alpha = .7), as.character(ggplot2::alpha(cols, .7)))
})

test_that("all-translucent palette previews skip empty opaque replacement", {
  fn <- .pal_hex
  env <- new.env(parent = environment(fn))
  env$substr <- function(x, ...) {
    if (!length(x)) stop("trimmed an empty set of opaque colours")
    base::substr(x, ...)
  }
  environment(fn) <- env
  cols <- c("#AA22CC80", "#AACC3300", "#11111140")
  expect_identical(fn(cols), cols)
  expect_identical(fn(c(cols, "red")), c(cols, "#FF0000"))
})

test_that("portable catalogue previews extract hex colours without copying CSS prefixes", {
  x <- c("<span style='background:#00AAFF'> </span><i style='background:#11223355'></i>",
    "<span color='#12'>no swatch</span>", "background:#12EF", "")
  fn <- .pal_preview_formats$default
  env <- new.env(parent = environment(fn))
  env$sub <- function(...) stop("removed each redundant background prefix")
  environment(fn) <- env
  expect_identical(fn(x), c("#00AAFF #11223355", "", "#12EF", ""))
  expect_identical(fn(x), .pal_preview_formats$default(x))
})

test_that("named swatches build flags directly and retain fallback hex labels", {
  fn <- .pal_show_colors
  env <- new.env(parent = environment(fn))
  env$rep <- function(x, ...) {
    if (identical(x, FALSE)) stop("allocated default names flags for a named palette")
    base::rep(x, ...)
  }
  environment(fn) <- env
  colours <- setNames(c("red", "green", "#AD44AB80"), c("Red", " \t", NA_character_))
  out <- fn(colours, max_colors = 10L)$data
  expect_identical(out$label, c("Red", "#00FF00", "#AD44AB80"))
  expect_identical(out$has_name, c(TRUE, FALSE, FALSE))
})

test_that("complete discrete palette previews reuse the full vector", {
  cols <- structure(setNames(c("red", "green", "blue"), c("A", "B", "")),
    type = "discrete", metadata = "unused")
  fn <- .pal_resize
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, i, ...) {
    if (identical(substitute(x), quote(cols)) && length(i) == length(x))
      stop("sliced a complete discrete palette")
    base::"["(x, i, ...)
  }
  environment(fn) <- env
  expect_identical(fn(cols, 3L), .pal_resize(cols, 3L))
  expect_identical(fn(cols, 2L), .pal_resize(cols, 2L))
})

test_that("discrete palettes retain plain character labels from their keys", {
  fn <- .pal_discrete_levels
  env <- new.env(parent = environment(fn))
  env$as.character <- function(x, ...) {
    if (is.character(x) && !is.object(x)) stop("reconverted ordinary discrete colour levels")
    base::as.character(x, ...)
  }
  environment(fn) <- env
  expect_identical(fn(rep(c("b", "a", NA, ""), 500L)), c("b", "a", ""))
  expect_identical(fn(c(TRUE, FALSE, NA)), c("TRUE", "FALSE"))
  expect_identical(fn(ordered("o", levels = c("x", "o"))), c("x", "o"))
})

test_that("numeric palette lists share coordinates for protected numeric vectors", {
  palettes <- list(a = c("navy", "white"), b = c("red", "gold"), c = "#AB112233")
  values <- I(c(5, 1, 2, NA_real_, 5, 3, Inf))
  expected <- lapply(palettes, pal_get, x = values, alpha = .4, reverse = TRUE)
  locate <- .pal_numeric_positions
  count <- 0L
  local_mocked_bindings(.pal_numeric_positions = function(...) {
    count <<- count + 1L
    if (count > 1L) stop("recomputed numeric coordinates for another palette")
    locate(...)
  })
  expect_identical(pal_get(palettes, x = values, alpha = .4, reverse = TRUE), expected)
  expect_equal(count, 1L)
})

test_that("discrete palette labels reuse a complete factor dictionary", {
  labels <- paste0("level", seq_len(2000L))
  fn <- .pal_discrete_levels
  environment(fn) <- list2env(list(is.na = function(x) {
    if (identical(x, labels)) stop("masked a complete factor dictionary")
    base::is.na(x)
  }), parent = environment(fn))
  expect_identical(fn(factor(character(), levels = labels)), labels)
  expect_identical(fn(factor(c("x", NA), levels = c("x", "y", NA), exclude = NULL)),
                   c("x", "y"))
})

test_that("palette contrast transforms only the appropriate channel values", {
  colors <- c("#000000", "#FFFFFF", "#EE000060", "#222222FA", "#121212", "#AADDBB")
  fn <- .pal_show_colors
  environment(fn) <- list2env(list(ifelse = function(test, yes, no) {
    if (identical(substitute(test), quote(v <= 0.03928)))
      stop("computed a contrast transform for both channel groups")
    base::ifelse(test, yes, no)
  }), parent = environment(fn))
  old_contrast <- function(x) {
    rgba <- grDevices::col2rgb(x, alpha = TRUE) / 255
    rgb <- rgba[1:3, , drop = FALSE] * rep(rgba[4, ], each = 3L) +
      1 - rep(rgba[4, ], each = 3L)
    linear <- ifelse(rgb <= 0.03928, rgb / 12.92, ((rgb + 0.055) / 1.055)^2.4)
    ifelse(drop(c(0.2126, 0.7152, 0.0722) %*% linear) > 0.179, "#000000", "#FFFFFF")
  }
  for (cols in list(colors, "#000000", "#FFFFFF", rep("#A0A0A0C0", 10L))) {
    expect_identical(fn(cols, max_colors = 50L)[["data"]][["fg"]], old_contrast(cols))
  }
})

test_that("valid palette lists skip selecting invalid colours", {
  pal <- list(first = rep("#AABBCC", 128L), second = c("blue", "#FF007F80"))
  fn <- pal_get
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(x, pal[["first"]]) && is.logical(i) && !any(i))
      stop("subset a fully valid list palette")
    base::"["(x, i, ...)
  }), parent = environment(fn))
  expect_identical(fn(palette = pal, x = c(1, 2, Inf)),
                   pal_get(palette = pal, x = c(1, 2, Inf)))
  expect_error(fn(palette = list(first = "bad-colour", second = "blue"), x = 1:2),
               "bad-colour")
})

test_that("full continuous swatch previews keep their existing indices", {
  x <- structure(c(lo = "#000000", mid = "#6699CC80", hi = "#FFFFFF"), type = "continuous")
  fn <- .pal_resize
  environment(fn) <- list2env(list(seq.int = function(...) {
    stop("rebuilt indices for a complete continuous palette")
  }), parent = environment(fn))
  expect_identical(fn(x, 3L), x)
  expect_identical(fn(x, 1L, total = 3L), x[2L] |> structure(type = "continuous"))
})

test_that("uncapped continuous source palettes skip rounded index construction", {
  fn <- .pal_preview_indices
  environment(fn) <- list2env(list(round = function(...) {
    stop("rounded indices of an uncapped source palette")
  }), parent = environment(fn))
  expect_identical(fn(201L, 240L, TRUE), seq_len(201L))
  expect_identical(fn(1L, 10L, TRUE), 1L)
  expect_equal(fn(201L, 1L, TRUE), 101L)
  expect_identical(letters[fn(8L, 9L, TRUE)], letters[1:8])
})

test_that("numeric palette lists check complete placement once for all colours", {
  pal <- list(first = c("black", "white"), second = c("#0011FF80", "red"))
  fn <- .pal_apply_positions
  environment(fn) <- list2env(list(all = function(...) stop("rescanned mapped positions for each numeric palette")),
    parent = environment(fn))
  values <- list(seq(-2, 2, length.out = 200L), c(-1, NA, 1, Inf), rep(2, 20L))
  expected <- lapply(values, function(x) pal_get(pal, x = x))
  local_mocked_bindings(.pal_apply_positions = fn, .package = "UtilsR")
  for (i in seq_along(values)) expect_identical(pal_get(pal, x = values[[i]]), expected[[i]])
})

test_that("numeric palette bounds use scalar extrema", {
  values <- c(-.Machine$double.xmax, -0, 0, .Machine$double.xmax, NA_real_, Inf)
  fn <- .pal_numeric_positions
  environment(fn) <- list2env(list(range = function(...) stop("dispatched range for finite palette coordinates")),
                             parent = environment(fn))
  for (reverse in c(FALSE, TRUE)) {
    expect_identical(fn(values, reverse), .pal_numeric_positions(values, reverse))
    expect_identical(fn(rep(4, 10), reverse), .pal_numeric_positions(rep(4, 10), reverse))
  }
})

test_that("full-size palette assignments reuse the original colour vector", {
  cols <- c(first = "red", alpha = "#00FF0080", last = "blue")
  f <- .pal_apply
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(x, cols) && identical(i, seq_along(x)))
      stop("sliced every palette stop for a full-size request")
    base::"["(x, i, ...)
  }), parent = environment(f))
  for (op in c(1, .5)) {
    expect_identical(f(cols, n = 3, reverse = TRUE, alpha = op),
                     .pal_apply(cols, n = 3, reverse = TRUE, alpha = op))
    expect_identical(f(cols, x = letters[1:3], alpha = op),
                     .pal_apply(cols, x = letters[1:3], alpha = op))
  }
})

test_that("plain character palette levels do not rehash their labels", {
  x <- c("b", "a", "b", "", NA_character_, "c")
  f <- .pal_discrete_levels
  environment(f) <- list2env(list(anyDuplicated = function(x, ...) {
    if (identical(substitute(x), quote(labels))) stop("rechecked uniqueness of deduplicated character labels")
    base::anyDuplicated(x, ...)
  }), parent = environment(f))
  expect_identical(f(x), c("b", "a", "", "c"))
  expect_identical(f(setNames(x, seq_along(x))), f(x))
  expect_identical(f(character()), character())
})

test_that("palette alpha skips an empty transparent substitution", {
  f <- .pal_apply
  environment(f) <- list2env(list("[<-" = function(x, i, ..., value) {
    if (is.character(x) && identical(value, "#FFFFFF00") && is.logical(i) && !any(i))
      stop("replaced an empty selection of transparent colour strings")
    base::"[<-"(x, i, ..., value = value)
  }), parent = environment(f))
  for (cols in list(c("red", "blue"), c("red", "NA", "transparent"), "blue")) {
    expect_identical(f(cols, alpha = .5), .pal_apply(cols, alpha = .5))
  }
})

test_that("fully named palette previews reuse their label vector", {
  cols <- c(warm = "#FF602080", cool = "#050A90", ink = "black")
  f <- .pal_show_colors
  environment(f) <- list2env(list("[<-" = function(x, i, ..., value) {
    if (identical(value, names(cols)) && is.logical(i) && all(i))
      stop("overwrote every label with a supplied palette name")
    base::"[<-"(x, i, ..., value = value)
  }), parent = environment(f))
  expect_identical(f(cols, max_colors = 10L)$data, .pal_show_colors(cols, max_colors = 10L)$data)
  names(cols)[2L] <- " "
  expect_identical(f(cols, max_colors = 10L)$data, .pal_show_colors(cols, max_colors = 10L)$data)
})

test_that("finite numeric palettes avoid allocating placement masks", {
  x <- seq(-2, 5, length.out = 2500L)
  fn <- .pal_numeric_positions
  environment(fn) <- list2env(list(is.finite = function(x) {
    if (identical(substitute(x), quote(values)) && length(x) == 2500L)
      stop("allocated a mask for complete palette input")
    base::is.finite(x)
  }), parent = environment(fn))
  cols <- c("#FF000080", "white", "blue")
  expect_identical(.pal_apply_positions(cols, fn(x, FALSE), 0.7),
    pal_get(cols, x = x, alpha = 0.7))
  for (values in list(c(Inf, NA, 6, 8), numeric(), rep(2, 100L))) {
    expect_identical(.pal_apply_positions(cols, fn(values, TRUE), 1),
      pal_get(cols, x = values, reverse = TRUE))
  }
})

test_that("nonrepeating pairs skip the palette uniqueness probe", {
  fn <- .pal_use_unique
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (length(x) <= 2L) stop("probed a two value palette coordinate set")
    base::unique(x, ...)
  }), parent = environment(fn))
  for (x in list(numeric(), 0, c(0, 0), c(0, 1), rep(1, 3L), c(1, 2, 1))) {
    expect_identical(fn(x), .pal_use_unique(x))
  }
})

test_that("valid palette colors need no per entry success flags", {
  cols <- c("red", "navy", "#80808055")
  fn <- pal_get
  environment(fn) <- list2env(list(rep = function(x, ...) {
    if (identical(x, TRUE)) stop("allocated flags for fully validated palette colors")
    base::rep(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(cols), pal_get(cols))
  expect_identical(fn(list(one = cols, two = rev(cols))), pal_get(list(one = cols, two = rev(cols))))
  expect_error(fn(c("red", "not-a-colour", "blue")), "not-a-colour")
})

test_that("unnamed palette previews recycle an absent name flag", {
  x <- c("tomato", "#AAFFFF", "navy")
  fn <- .pal_show_colors
  environment(fn) <- list2env(list(rep.int = function(x, times) {
    if (identical(x, FALSE)) stop("allocated names flags for an unnamed palette preview")
    base::rep.int(x, times)
  }), parent = environment(fn))
  expect_identical(fn(x, max_colors = 12L)$data, .pal_show_colors(x, max_colors = 12L)$data)
})

test_that("uniform luminance branches skip per-swatch cutoff masks", {
  fn <- .pal_linear_channel
  environment(fn) <- list2env(list("<=" = function(e1, e2) {
    if (identical(substitute(e1), quote(v)) && length(e1) > 100L)
      stop("allocated a cutoff mask for homogeneous color channels")
    base::"<="(e1, e2)
  }), parent = environment(fn))
  for (x in list(rep(c(0, 0.03), 200L), seq(0.25, 0.8, length.out = 400L),
                 c(0, 0.8), numeric())) expect_identical(fn(x), .pal_linear_channel(x))
})

test_that("single stop palettes skip complete placement masks", {
  cols <- "#11779980"
  fn <- .pal_apply
  environment(fn) <- list2env(list(is.finite = function(x) {
    if (length(x) == 1500L) stop("created complete placement flags for a single color")
    base::is.finite(x)
  }), parent = environment(fn))
  x <- seq(-1, 1, length.out = 1500L)
  expect_identical(fn(cols, x = x, alpha = .9), pal_get(cols, x = x, alpha = .9))
  expect_identical(fn(cols, x = c(-1, 0, NA, Inf), reverse = TRUE),
    pal_get(cols, x = c(-1, 0, NA, Inf), reverse = TRUE))
})

test_that("distinct scaled palette positions keep their original lookup", {
  x <- rep(c(0, 1, 2, 10), 420L)
  fn <- .pal_numeric_positions
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(at)) && !anyDuplicated(x))
      stop("rebuilt the distinct normalized position vector")
    base::unique(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(x, FALSE), .pal_numeric_positions(x, FALSE))
  expect_identical(fn(x, TRUE), .pal_numeric_positions(x, TRUE))
  collapsed <- rep(c(0, 1e-310, 1e-309, 1e308), 420L)
  expect_identical(fn(collapsed, FALSE), .pal_numeric_positions(collapsed, FALSE))
})

test_that("integer palette preview positions skip vector rounding and finiteness tests", {
  fn <- .pal_validate_show
  environment(fn) <- list2env(list(is.finite = function(x) {
    if (length(x) > 1L) stop("allocated finiteness flags for palette preview positions")
    base::is.finite(x)
  }), parent = environment(fn))
  expect_null(fn(256, 256, seq_len(256L)))
  expect_null(fn(256, 256, as.double(c(3L, 1L))))
  for (bad in list(c(1L, NA_integer_), c(0L, 1L), c(1, 2.5), c(2L, 2L), c(1, Inf))) {
    expect_error(fn(256, 256, bad), "unique positive whole numbers")
  }
})

test_that("uniform palette alpha avoids an opacity flag vector", {
  fn <- .pal_hex
  environment(fn) <- list2env(list(`==` = function(e1, e2) {
    if (length(e1) > 2L && identical(e2, 255)) stop("allocated opacity flags for uniform palette alpha")
    base::`==`(e1, e2)
  }), parent = environment(fn))
  for (x in list(c("black", "orange", "red"), c("#12345680", "#FFFFFF00", "#00000010"),
                 character(), c("yellow", "#00000080"))) {
    expect_identical(fn(x), .pal_hex(x))
  }
})

test_that("zero-width viridis intervals call the spline once per colour", {
  before <- .pal_viridis_preview(80L, "mako", c(1L, 5L, 44L, 80L), .6, .4, .4, -1)
  original <- grDevices::colorRamp
  local_mocked_bindings(colorRamp = function(...) {
    fn <- original(...)
    function(x) {
      if (length(x) > 1L) stop("interpolated repeated identical viridis positions")
      fn(x)
    }
  }, .package = "grDevices")
  expect_identical(.pal_viridis_preview(80L, "mako", c(1L, 5L, 44L, 80L), .6, .4, .4, -1), before)
  expect_length(unique(before), 1L)
})

test_that("registered palette alpha skips full literal NA flags", {
  f <- .pal_apply
  environment(f) <- list2env(list("%in%" = function(x, table) {
    if (identical(table, "NA") && length(x) > 1L && !"NA" %in% x)
      stop("allocated absent literal colour flags")
    base::"%in%"(x, table)
  }), parent = environment(f))
  expect_identical(f(c("navy", "gold", "red"), alpha = .6),
                   ggplot2::alpha(c("navy", "gold", "red"), .6))
  expect_identical(f(c("NA", "navy"), alpha = .6), ggplot2::alpha(c("#FFFFFF00", "navy"), .6))
})

test_that("opaque palette previews skip alpha compositing masks", {
  f <- .pal_show_colors
  environment(f) <- list2env(list("!=" = function(e1, e2) {
    if (identical(e2, 255L) && length(e1) > 1L && all(e1 == 255L))
      stop("built an opaque swatch mask")
    base::"!="(e1, e2)
  }), parent = environment(f))
  reference <- .pal_show_colors(c("red", "black", "white"), max_colors = 5L)
  actual <- f(c("red", "black", "white"), max_colors = 5L)
  expect_identical(actual$data, reference$data)
  with_alpha <- c("#00000030", "black", "white")
  expect_identical(f(with_alpha, max_colors = 5L)$data,
                   .pal_show_colors(with_alpha, max_colors = 5L)$data)
})

test_that("palette ramps decide alpha preservation from source minima", {
  f <- .pal_ramp
  environment(f) <- list2env(list("<" = function(e1, e2) {
    if (length(e1) > 1L && e2 == 255) stop("built a transparency flag per ramp stop")
    base::"<"(e1, e2)
  }), parent = environment(f))
  at <- c(0, .25, 1)
  expected <- function(cols, alpha) {
    channels <- grDevices::colorRamp(cols, alpha = alpha)(at)
    args <- unname(as.list(as.data.frame(channels)))
    do.call(grDevices::rgb, c(args, maxColorValue = 255))
  }
  expect_identical(f(c("#FF0000", "#0000FF"), at, 1), expected(c("#FF0000", "#0000FF"), FALSE))
  expect_identical(f(c("#FF000066", "#0000FF"), at, 1), expected(c("#FF000066", "#0000FF"), TRUE))
})

test_that("complete opaque console palettes avoid compositing flags", {
  withr::local_options(cli.num_colors = 16777216L)
  fn <- show_color
  environment(fn) <- list2env(list("<" = function(e1, e2) {
    if (length(e1) > 1L && identical(e2, 255L) && all(e1 == 255L))
      stop("built opacity flags for opaque console swatches")
    base::"<"(e1, e2)
  }), parent = environment(fn))
  vals <- c("#FF0F15", "royalblue", "#FFFFFF")
  expect_identical(capture.output(fn(vals)), capture.output(show_color(vals)))
  mixed <- c(vals, "#CCCCCC60")
  expect_identical(capture.output(fn(mixed)), capture.output(show_color(mixed)))
})

test_that("missing palette values are discarded after establishing ordinary character keys", {
  x <- setNames(rep(c("east", NA_character_, "west", ""), 600L), seq_len(2400L))
  fn <- .pal_discrete_levels
  environment(fn) <- list2env(list(is.na = function(x) {
    if (length(x) > 2000L) stop("masked all character colour observations")
    base::is.na(x)
  }), parent = environment(fn))
  expect_identical(fn(x), c("east", "west", ""))
  expect_identical(fn(c(NA_character_, NA_character_)), character())
  expect_identical(fn(matrix(c("a", NA, "b", "a"), 2L)), c("a", "b"))
})

test_that("ordinary numeric palette ramps reuse the checked endpoint span", {
  fn <- .pal_numeric_positions
  endpoints <- 0L
  environment(fn) <- list2env(list("-" = function(e1, e2) {
    if (missing(e2)) return(base::"-"(e1))
    if (identical(substitute(e1), quote(ends[[2L]])) && identical(substitute(e2), quote(ends[[1L]])))
      endpoints <<- endpoints + 1L
    base::"-"(e1, e2)
  }), parent = environment(fn))
  expect_identical(fn(c(-2, 0, 4), FALSE)$at, c(0, 1/3, 1))
  expect_identical(endpoints, 1L)
  expect_identical(fn(c(-1.5e308, 0, 1.5e308), TRUE)$at, c(1, .5, 0))
})

test_that("scalar ordinary palettes do not reverse a single stop", {
  fn <- .pal_apply
  environment(fn) <- list2env(list("rev" = function(x) {
    if (length(x) == 1L && !is.object(x)) stop("unnecessary rev in .pal_apply")
    base::rev(x)
  }), parent = environment(fn))
  expect_identical(fn(c(a = "red"), reverse = TRUE), "red")
  expect_identical(fn(c(a = "red"), x = "name", reverse = TRUE), c(name = "red"))
  expect_identical(fn(c("red", "blue"), reverse = TRUE), c("blue", "red"))
  expect_identical(fn(c("red", "blue"), x = c("b", "a"), reverse = TRUE), c(b = "blue", a = "red"))
})

test_that("bare palette results keep their prepared character vector", {
  fn <- .pal_apply
  environment(fn) <- list2env(list("as.character" = function(x, ...) {
    if (identical(substitute(x), quote(out)) && is.null(attributes(x))) stop("unnecessary as.character in .pal_apply")
    base::as.character(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(c("red", "blue")), c("red", "blue"))
  expect_identical(fn(c("red", "blue"), x = c("a", "b")), c(a = "red", b = "blue"))
  expect_identical(fn(structure(c("red", "blue"), type = "seq")), c("red", "blue"))
})

test_that("complete palette previews reuse their existing display attributes", {
  fn <- .pal_resize
  environment(fn) <- list2env(list("as.character" = function(x, ...) {
    if (identical(substitute(x), quote(cols)) && !("extra" %in% names(attributes(x)))) stop("unnecessary as.character in .pal_resize")
    base::as.character(x, ...)
  }), parent = environment(fn))
  cols <- structure(c(one = "red", two = "blue"), type = "seq")
  expect_identical(fn(cols, 2L), cols)
  attr(cols, "extra") <- 1L
  expect_identical(fn(cols, 2L), .pal_resize(cols, 2L))
  expect_identical(fn(cols, 1L), .pal_resize(cols, 1L))
})

test_that("large repeated swatches choose one ANSI preview index", {
  fn <- show_color
  environment(fn) <- list2env(list("duplicated" = function(x, ...) {
    if (identical(substitute(x), quote(swatch_ids)) && identical(attr(x, "n"), 1L)) stop("unnecessary duplicated in show_color")
    base::duplicated(x, ...)
  }), parent = environment(fn))
  withr::local_options(cli.num_colors = 16777216L)
  x <- rep(c("blue", "#0000FF"), 125L)
  expect_identical(capture.output(fn(x)), capture.output(show_color(x)))
  expect_identical(capture.output(fn(x, rev = TRUE)), capture.output(show_color(x, rev = TRUE)))
})

test_that("a common foreground styles every ANSI preview directly", {
  fn <- show_color
  environment(fn) <- list2env(list("==" = function(e1, e2) {
    if (identical(substitute(e1), quote(foreground_cols)) && length(unique(e1)) == 1L) stop("unnecessary == in show_color")
    base::`==`(e1, e2)
  }), parent = environment(fn))
  withr::local_options(cli.num_colors = 16777216L)
  x <- c("#000000", "#030609", "#051313")
  expect_identical(capture.output(fn(x)), capture.output(show_color(x)))
  mixed <- c(x, "white")
  expect_identical(capture.output(fn(mixed)), capture.output(show_color(mixed)))
})

test_that("strictly ordered numeric palette categories reuse their values", {
  fn <- .pal_discrete_levels
  environment(fn) <- list2env(list("unique" = function(x, ...) {
    if (is.numeric(x) && length(x) > 100L && isFALSE(is.unsorted(x, strictly = TRUE))) stop("unexpected unique in .pal_discrete_levels")
    base::unique(x, ...)
  }), parent = environment(fn))
  x <- seq_len(500L)
  expect_identical(fn(x), as.character(x))
  expect_identical(fn(c(4L, 2L, NA_integer_, 2L)), c("4", "2"))
  expect_error(fn(c(1, 1 + .Machine$double.eps)), "same discrete colour name")
})

test_that("uniform palette alpha restores colors without a lookup vector", {
  fn <- .pal_apply
  environment(fn) <- list2env(list("match" = function(x, table, ...) {
    if (identical(substitute(x), quote(input)) && length(table) == 1L && length(x) > 1024L) stop("unexpected match in .pal_apply")
    base::match(x, table, ...)
  }), parent = environment(fn))
  x <- paste0("item", 1:1200)
  cols <- rep("#246890AA", 1200L)
  out <- fn(cols, x = x, alpha = .42)
  expect_identical(out, stats::setNames(ggplot2::alpha(cols, .42), x))
  cols[1L] <- "#119955"
  expect_identical(fn(cols, x = x, alpha = .42), .pal_apply(cols, x = x, alpha = .42))
})

test_that("multiple constant palettes share only the numeric finite mask", {
  resolve <- pal_get
  environment(resolve) <- list2env(list(".pal_numeric_positions" = function(...) {
    stop("normalized the numerical range for flat colours")
  }), parent = environment(resolve))
  colors <- list(red = "red", green = "#00800088", missing = "transparent")
  for (values in list(c(seq_len(3000), Inf, NA_real_, -Inf, NaN),
                      rep(c(Inf, NA, -7, 11), 1024), numeric(), c(Inf, NA))) {
    for (opacity in c(.6, 1)) {
      expected <- lapply(colors, pal_get, x = values, alpha = opacity, reverse = TRUE)
      expect_identical(resolve(colors, x = values, alpha = opacity, reverse = TRUE), expected)
    }
  }
})

test_that("Reuse an ordered unique character colour dictionary", {
  fn <- .pal_discrete_levels
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (is.character(x) && isFALSE(is.unsorted(x, strictly = TRUE))) stop("hashed sorted palette keys")
    base::unique(x, ...)
  }), parent = environment(fn))
  x <- setNames(sprintf("k%04d", 1:2500), rev(seq_len(2500L)))
  expect_identical(fn(x), unname(x))
  expect_identical(fn(c("b", NA, "a", "b", "")), c("b", "a", ""))
  expect_identical(.pal_discrete_levels(NA_character_), character())
})

test_that("Keep ordinary numeric storage for flat palette positions", {
  f <- .pal_constant_positions
  environment(f) <- list2env(list(as.vector = function(...) stop("copied integer flat positions"),
    .pal_numeric_values = function(...) stop("copied double flat positions")), parent = environment(f))
  inputs <- list(setNames(1:5, letters[1:5]), c(a = 1.5, b = Inf, c = NA_real_),
    setNames(c(NA_integer_, 2L, 3L), letters[1:3]))
  for (x in inputs) {
    reference <- .pal_constant_positions(x)
    actual <- f(x)
    expect_identical(actual$placed, reference$placed)
    expect_identical(actual$at, reference$at)
  }
})

test_that("Reuse numeric palette group codes for repeated values", {
  x <- rep(c(7, 3, 0, 5, -3, 8), 900L)
  f <- .pal_numeric_positions
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(values)) && length(x) == 5400L)
      stop("matched repeated palette positions a second time")
    base::match(x, table, ...)
  }), parent = environment(f))
  for (reverse in c(FALSE, TRUE)) {
    actual <- f(x, reverse)
    expect_identical(actual, .pal_numeric_positions(x, reverse))
    expected <- if (reverse) 1 - (x - min(x)) / diff(range(x)) else (x - min(x)) / diff(range(x))
    expect_identical(actual$at[actual$index], expected)
  }
})

test_that("Unit-range palette positions avoid renormalizing values", {
  locate <- .pal_numeric_positions
  length_in <- 3200L
  environment(locate) <- list2env(list("/" = function(a, b) {
    if (length(a) == length_in) stop("rescaled an already normalized palette range")
    base::`/`(a, b)
  }), parent = environment(locate))
  at <- seq(0, 1, length.out = length_in)
  colors <- c("#1122337F", "#EEDDCC")
  for (reverse in c(FALSE, TRUE)) {
    expected <- .pal_apply_positions(colors, .pal_numeric_positions(at, reverse), .6)
    expect_identical(.pal_apply_positions(colors, locate(at, reverse), .6), expected)
    expect_equal(locate(at, reverse)$at, if (reverse) 1 - at else at)
  }
})

test_that("Constant palette colours need no full alpha dictionary", {
  apply <- .pal_apply
  environment(apply) <- list2env(list(unique = function(x, ...) {
    if (length(x) > 1024L) stop("hashed every constant palette colour")
    base::unique(x, ...)
  }), parent = environment(apply))
  for (color in c("#12345678", "red", "NA")) {
    x <- factor(seq_len(2200L))
    cols <- rep.int(color, nlevels(x))
    expected <- .pal_apply(cols, x = x, reverse = TRUE, alpha = .5)
    expect_identical(apply(cols, x = x, reverse = TRUE, alpha = .5), expected)
  }
})

test_that("Native unit-interval palette positions need only their first uniqueness probe", {
  n <- 8192L
  values <- seq(0, 1, length.out = n)
  f <- .pal_numeric_positions
  probes <- 0L
  environment(f) <- list2env(list(.pal_use_unique = function(x) {
    probes <<- probes + 1L
    if (probes > 1L) stop("repeated a unit-interval palette probe")
    .pal_use_unique(x)
  }), parent = environment(f))
  expect_identical(f(values, FALSE), .pal_numeric_positions(values, FALSE))
  probes <- 0L
  d <- rep(c(0, 0.3, 0.7, 1), 1024L)
  expect_identical(f(d, FALSE), .pal_numeric_positions(d, FALSE))
})

test_that("Continuous preview positions flow directly to the existing interpolator", {
  f <- .pal_resize
  environment(f) <- list2env(list(.pal_apply = function(...) {
    stop("renormalized known normalized palette preview coordinates")
  }), parent = environment(f))
  for (cols in list(c("#FF000022", "#00FF00", "#0000FF"), "#33333366")) {
    attr(cols, "type") <- "sequential"
    for (n in c(1L, 800L)) {
      expect_identical(f(cols, n, total = 1000L), .pal_resize(cols, n, total = 1000L))
    }
  }
})

test_that("Opaque hex ramps use only the interpolator's colour decoding", {
  cols <- grDevices::hcl.colors(144L, "Viridis")
  at <- seq(0, 1, length.out = 700L)
  want <- .pal_ramp(cols, at, 1)
  decode <- grDevices::col2rgb
  calls <- 0L
  local_mocked_bindings(col2rgb = function(col, ...) {
    if (identical(col, cols)) {
      calls <<- calls + 1L
      if (calls > 1L) stop("decoded opaque stops to inspect an absent alpha channel")
    }
    decode(col, ...)
  }, .package = "grDevices")
  expect_identical(.pal_ramp(cols, at, 1), want)
  expect_identical(calls, 1L)
})

test_that("Uniform discrete palette labels need no full lookup", {
  x <- setNames(rep.int("", 2000L), paste0("row", 1:2000))
  f <- .pal_discrete_levels
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (length(x) >= 1024L) stop("hashed a uniform discrete palette label")
    base::unique(x, ...)
  }), parent = environment(f))
  expect_identical(f(x), .pal_discrete_levels(x))
  expect_identical(f(x), "")
  expect_identical(f(c(NA_character_, "")), "")
})

test_that("Uniform translucent previews retain the text contrast per tile", {
  colors <- rep(c("#000000CC", "#FFFFFFCC", "#6899C0CC"), 400L)
  fn <- .pal_show_colors
  environment(fn) <- list2env(list(.pal_linear_channel = function(x) {
    if (length(x) == length(colors)) stop("linearized the entire uniform-alpha preview channel")
    .pal_linear_channel(x)
  }), parent = environment(fn))
  run <- function(f) f(colors, output = "gg", ncol = 40L, max_colors = length(colors))$data
  expect_identical(run(fn), run(.pal_show_colors))
  expect_identical(head(run(fn)$fg, 3L), c("#FFFFFF", "#000000", "#000000"))
})

test_that("Registered diverging palette names are retrieved through one exact lookup", {
  keys <- c("Vik", "Cork", "Purple-Brown", "Green-Brown", "teal_pink", "purple_gold",
            "green_orange", "nejm_div", "jama_div", "npg_teal_div",
            "blue_amber", "blue_burgundy", "blue_terracotta", "indigo_coral",
            "jade_indigo", "slate_gold", "navy_ochre", "blue_jade")
  f <- pal_get
  environment(f) <- list2env(list("%in%" = function(x, table) {
    if (identical(substitute(table), quote(names(pals)))) stop("tested palette membership before lookup")
    base::"%in%"(x, table)
  }), parent = environment(f))
  expect_identical(lapply(keys, f, reverse = TRUE, alpha = .6),
                   lapply(keys, pal_get, reverse = TRUE, alpha = .6))
  expect_identical(f("red"), pal_get("red"))
})

test_that("Palette table swatches retain markup and alpha without per-colour calls", {
  p <- list(alpha = structure(c("#01020344", "red"), type = "discrete"),
            native = pal_get("Vik"))
  run <- function(f) f(p, output = "gt", max_colors = 5L)[["_data"]]
  expected <- run(pal_show)
  f <- pal_show
  environment(f) <- list2env(list(sprintf = function(fmt, ...) {
    if (grepl('role="img"', fmt, fixed = TRUE) && length(list(...)[[1L]]) == 1L)
      stop("formatted each palette swatch separately")
    base::sprintf(fmt, ...)
  }), parent = environment(f))
  expect_identical(run(f), expected)
  expect_match(expected$preview[[1L]], 'aria-label="#01020344"', fixed = TRUE)
})

test_that("Palette pattern and type filters preserve registry order", {
  pattern <- "^(Vik|Cork|Purple-Brown|Green-Brown|teal_pink|purple_gold|green_orange|nejm_div|jama_div|npg_teal_div|blue_amber|blue_burgundy|"
  pattern <- paste0(pattern, "blue_terracotta|indigo_coral|jade_indigo|slate_gold|navy_ochre|blue_jade|Paired)$")
  f <- pal_show
  environment(f) <- list2env(list(vapply = function(X, FUN, FUN.VALUE, ...) {
    if (identical(substitute(X), quote(pals)) && length(X) > 19L)
      stop("inspected palette types before filtering names")
    base::vapply(X, FUN, FUN.VALUE, ...)
  }), parent = environment(f))
  run <- function(fn) fn(pattern = pattern, type = "continuous", output = "gg")$data
  expect_identical(run(f), run(pal_show))
  expect_error(f(pattern = "[", type = "continuous"), "valid regular expression")
})

test_that("Explicit palette preview names keep their first occurrence and warning", {
  names <- c("Cork", "nejm_div", "Cork", "Vik")
  f <- pal_show
  environment(f) <- list2env(list(setdiff = function(x, y, ...) {
    if (identical(substitute(x), quote(palette)) && identical(x, names))
      stop("looked up known preview names twice")
    base::setdiff(x, y, ...)
  }), parent = environment(f))
  expect_identical(f(names, output = "gg")$data, pal_show(names, output = "gg")$data)
  expect_warning(f(c(names, "mystery"), output = "gg"), "mystery")
})

test_that("Repeated swatches preserve each displayed label and composited foreground", {
  colors <- stats::setNames(rep(c("#000000AA", "#FFFFFFAA", "blue", "red"), 384L),
                           paste0("label", seq_len(1536L)))
  run <- function() .pal_show_colors(colors, ncol = 30L, max_colors = length(colors))$data
  expected <- run()
  decode <- grDevices::col2rgb
  local_mocked_bindings(col2rgb = function(col, ...) {
    if (length(col) == length(colors)) stop("decoded every repeated preview color")
    decode(col, ...)
  }, .package = "grDevices")
  expect_identical(run(), expected)
  expect_identical(head(expected$label, 4L), names(colors)[1:4])
})

test_that("Multi-colour literal requests do not require the palette catalog", {
  f <- pal_get
  environment(f) <- list2env(list(getExportedValue = function(ns, name) {
    if (identical(ns, "UtilsR") && identical(name, "palette_list"))
      stop("loaded the palette registry for literal colours")
    base::getExportedValue(ns, name)
  }), parent = environment(f))
  input <- c("#00000044", "red", "greenyellow")
  expect_identical(f(input, n = 7L, alpha = .7), pal_get(input, n = 7L, alpha = .7))
  expect_identical(f(NULL, n = 3L), pal_get(NULL, n = 3L))
  expect_error(f(c("red", "letter")), "neither a palette name")
})

test_that("Repeated palette names keep visible labels or the original hexadecimal fallback", {
  f <- .pal_show_colors
  environment(f) <- list2env(list(grepl = function(pattern, x, ...) {
    if (identical(pattern, "[^\\h\\v]") && length(x) > 1024L)
      stop("classified each repeated swatch name")
    base::grepl(pattern, x, ...)
  }), parent = environment(f))
  for (name in c("cohort A", "  ")) {
    colours <- stats::setNames(rep(c("#9AC671AA", "red"), 560L), rep.int(name, 1120L))
    run <- function(fn) fn(colours, ncol = 32L, max_colors = length(colours))$data
    expect_identical(run(f), run(.pal_show_colors))
    expect_identical(run(f)$has_name, rep.int(name == "cohort A", length(colours)))
  }
})

test_that("One preview colour does not need a match for every swatch", {
  n <- 1140L
  x <- rep.int("#526174", n)
  f <- .pal_show_colors
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(colors)) && length(x) == n && length(table) == 1L)
      stop("matched every uniform palette swatch")
    base::match(x, table, ...)
  }), parent = environment(f))
  run <- function(fn) fn(x, ncol = 30L, max_colors = n)$data
  expect_identical(run(f), run(.pal_show_colors))
})

test_that("Increasing finite palette positions need no repeated-value probe", {
  .pal_positions <- .pal_numeric_positions
  f <- .pal_positions
  environment(f) <- list2env(list(.pal_use_unique = function(values) {
    if (identical(substitute(values), quote(values))) stop("probed strictly increasing colour positions")
    FALSE
  }), parent = environment(f))
  x <- seq(0, 1, length.out = 1200L)
  expect_identical(f(x, FALSE), .pal_positions(x, FALSE))
})

test_that("Distinct descending integer palette keys keep their original order", {
  x <- stats::setNames(seq.int(1300L, -190L), paste0("r", 1:1491))
  f <- .pal_discrete_levels
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (is.integer(x) && length(x) == 1491L) stop("deduplicated descending integer palette keys")
    base::unique(x, ...)
  }), parent = environment(f))
  expect_identical(f(x), .pal_discrete_levels(x))
  expect_identical(f(x)[1:3], c("1300", "1299", "1298"))
})

test_that("Long one-color palettes validate a representative token", {
  check <- .pal_are_colors
  environment(check) <- list2env(list(.pal_use_unique = function(x) {
    stop("sampled the same palette color many times")
  }), parent = environment(check))
  expect_true(check(rep.int("#0B328EA0", 1600L)))
  expect_false(check(rep.int("14", 1600L)))
  expect_false(check(rep.int("not_a_color", 1600L)))
  expect_false(.pal_are_colors(c(rep.int("red", 1599L), NA_character_)))
})

test_that("Strictly decreasing decimal color keys preserve the supplied order", {
  x <- seq(124, .25, length.out = 1500L)
  decode <- .pal_discrete_levels
  environment(decode) <- list2env(list(unique = function(x, ...) {
    if (length(x) >= 1024L) stop("hashed decreasing decimal palette keys")
    base::unique(x, ...)
  }), parent = environment(decode))
  expect_identical(decode(x), as.character(x))
  expect_identical(.pal_discrete_levels(c(x, x[100L])), as.character(x))
})

test_that("Integer palette coordinates keep precise spans across their full range", {
  x <- stats::setNames(c(-2147483647L, 0L, 2147483647L, NA_integer_), letters[1:4])
  positions <- .pal_numeric_positions
  environment(positions) <- list2env(list(.pal_numeric_values = function(x) {
    if (is.integer(x)) stop("converted an ordinary integer palette position")
    .pal_numeric_values(x)
  }), parent = environment(positions))
  for (v in list(x, c(0L, 1L, 0L))) {
    for (rev in c(FALSE, TRUE)) {
      expect_identical(positions(v, rev), .pal_numeric_positions(as.double(v), rev))
    }
  }
})

test_that("Uniform long ramps retain literal source alpha and generated opacity", {
  ramp <- grDevices::colorRamp
  local_mocked_bindings(colorRamp = function(colors, ...) {
    if (length(colors) > 128L) stop("interpolated every identical color stop")
    ramp(colors, ...)
  }, .package = "grDevices")
  positions <- seq(0, 1, length.out = 251L)
  for (color in c("#1B00FFA6", "red")) for (alpha in c(1, .62)) {
    observed <- .pal_ramp(rep.int(color, 1600L), positions, alpha)
    expect_identical(observed, .pal_ramp(color, positions, alpha))
  }
})

test_that("Sorted repeated palette inputs reuse their first normalized positions", {
  x <- c(rep(c(-0, 0), 700L), rep(.375, 401L), rep(1, 621L))
  expected <- lapply(c(FALSE, TRUE), function(reverse) .pal_numeric_positions(x, reverse))
  group <- vctrs::vec_group_id
  testthat::local_mocked_bindings(vec_group_id = function(x, ...) {
    if ("vec_run_sizes" %in% getNamespaceExports("vctrs") &&
        identical(substitute(x), quote(values)) && length(x) > 1024L)
      stop("hashed each repeated sorted palette position")
    group(x, ...)
  }, .package = "vctrs")
  actual <- lapply(c(FALSE, TRUE), function(reverse) .pal_numeric_positions(x, reverse))
  expect_true(identical(actual, expected, num.eq = FALSE))
})

test_that("Palette previews choose the original contrast labels directly", {
  f <- .pal_show_colors
  environment(f) <- list2env(list(ifelse = function(test, yes, no) {
    if (identical(substitute(test), quote(luminance > 0.179)))
      stop("built separate light and dark palette label positions")
    base::ifelse(test, yes, no)
  }), parent = environment(f))
  cols <- rep(c("#FF0000", "#0000FF70", "#260522", "#FFFFFF", "#9970223B"), 258L)
  show <- function(fn) fn(cols, output = "gg", ncol = 30, max_colors = length(cols))$data
  expect_identical(show(f), show(.pal_show_colors))
})

test_that("Palette grid positions reuse a single sequence", {
  n <- 1400L
  shades <- rep(c("white", "gray80", "black", "#FF000080"), n / 4L)
  f <- .pal_show_colors
  calls <- 0L
  environment(f) <- list2env(list(seq_len = function(length.out) {
    if (identical(substitute(length.out), quote(n)) && length.out == n) {
      calls <<- calls + 1L
      if (calls > 1L) stop("generated palette tile positions twice")
    }
    base::seq_len(length.out)
  }), parent = environment(f))
  shown <- function(fn) fn(shades, output = "gg", ncol = 15, max_colors = n)$data
  expect_identical(shown(f), shown(.pal_show_colors))
})

test_that("Identical neighboring palettes validate their colours once", {
  colours <- sprintf("#%06X", seq_len(1250L))
  f <- .pal_validate_palette
  calls <- 0L
  environment(f) <- list2env(list(.pal_are_colors = function(x) {
    if (identical(x, colours)) {
      calls <<- calls + 1L
      if (calls > 1L) stop("decoded identical adjacent palettes twice")
    }
    .pal_are_colors(x)
  }), parent = environment(f))
  expect_invisible(f(list(a = colours, b = colours, c = c("black", "white")), allow_list = TRUE))
  expect_identical(calls, 1L)
  expect_error(f(list(good = "black", bad = "unknown colour", repeated = "unknown colour"),
    allow_list = TRUE), "bad")
})

test_that("Descending palette position runs preserve ordinary and reversed colours", {
  x <- rep(seq(18, -9, length.out = 27L), each = 56L)
  make <- function(reverse) .pal_apply_positions(c("#221155", "#FFEEDD"),
                                                 .pal_numeric_positions(x, reverse), .65)
  expected <- lapply(c(FALSE, TRUE), make)
  id <- vctrs::vec_group_id
  testthat::local_mocked_bindings(vec_group_id = function(x, ...) {
    if (identical(substitute(x), quote(values)) && length(x) >= 1024L)
      stop("hashed descending repeated palette positions")
    id(x, ...)
  }, .package = "vctrs")
  expect_identical(lapply(c(FALSE, TRUE), make), expected)
})

test_that("Consecutive discrete colours retain observed label order and omit missing levels", {
  x <- rep(c("z", "", NA, "\u00e9", "z"), c(450L, 221L, 31L, 832L, 170L))
  fn <- .pal_discrete_levels
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (length(x) > 1024L) stop("hashed a full contiguous colour dictionary")
    base::unique(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(x), c("z", "", "\u00e9"))
})

test_that("Long literal hexadecimal palettes do not require a channel matrix", {
  x <- c(sprintf("#%06x", 1:1390), "#FF1122A7")
  actual <- grDevices::col2rgb
  local_mocked_bindings(col2rgb = function(col, ...) {
    if (length(col) == length(x) && identical(col, x)) stop("decoded all literal hexadecimal colours")
    actual(col, ...)
  }, .package = "grDevices")
  expect_true(.pal_are_colors(x))
  expect_false(.pal_are_colors(replace(x, 31L, "#q22233")))
  expect_false(.pal_are_colors(replace(x, 31L, "21")))
})

test_that("Palette alpha expands consecutive colour runs in place", {
  cols <- rep(c("red", "NA", "#18002650", "red", "navy"), c(320L, 670L, 514L, 330L, 220L))
  labels <- paste0("k", seq_along(cols))
  f <- .pal_apply
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(input)) && length(x) == length(cols))
      stop("matched every consecutive palette colour")
    base::match(x, table, ...)
  }), parent = environment(f))
  for (rev in c(FALSE, TRUE)) {
    want <- if (rev) rev(cols) else cols
    want[want == "NA"] <- "#FFFFFF00"
    want <- setNames(ggplot2::alpha(want, .37), labels)
    expect_identical(f(cols, x = labels, reverse = rev, alpha = .37, discrete_levels = labels), want)
  }
})

test_that("Palette validation checks consecutive literal colours on their run leaders", {
  n <- 1800L
  valid <- rep(c("navy", "#03045e7f", "red"), each = 600L)
  invalid <- valid
  invalid[1365L] <- "invalid-colour"
  f <- .pal_are_colors
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (length(x) == n) stop("deduplicated every literal palette value")
    base::unique(x, ...)
  }), parent = environment(f))
  expect_true(f(valid))
  expect_false(f(invalid))
})

test_that("Nonadjacent identical catalogue palettes only validate once each", {
  cols <- setNames(rep(list(c("red", "#ff004480"), c("white", "black", "transparent")), 10L),
                   paste0("palette", seq_len(20L)))
  f <- .pal_validate_palette
  checks <- 0L
  environment(f) <- list2env(list(.pal_are_colors = function(x) {
    checks <<- checks + 1L
    .pal_are_colors(x)
  }), parent = environment(f))
  expect_no_error(f(cols, allow_list = TRUE))
  expect_identical(checks, 2L)
  cols[[16L]] <- "not-a-colour"
  expect_error(f(cols, allow_list = TRUE), "palette16")
})

test_that("Strict normalized palette coordinates need no second uniqueness sample", {
  values <- seq(-7, 9, length.out = 2000L)
  f <- .pal_numeric_positions
  environment(f) <- list2env(list(.pal_use_unique = function(values) {
    if (identical(substitute(values), quote(at))) stop("sampled already distinct palette positions")
    .pal_use_unique(values)
  }), parent = environment(f))
  for (flip in c(FALSE, TRUE)) {
    x <- if (flip) rev(values) else values
    expect_identical(f(x, flip), .pal_numeric_positions(x, flip))
  }
  collapsed <- .pal_numeric_positions(c(-1e308, values, 1e308), FALSE)
  expect_identical(collapsed$at, c(0, 0.5, 1))
  expect_identical(collapsed$index, c(1L, rep(2L, length(values)), 3L))
})

test_that("Constant palette previews allocate the colours without index codes", {
  n <- 1600L
  x <- stats::setNames(rep("#2157A680", n), paste0("colour", seq_len(n)))
  view <- function(draw) draw(x, max_colors = n, label = TRUE, ncol = 32L)$data
  expected <- view(.pal_show_colors)
  f <- .pal_show_colors
  environment(f) <- list2env(list(rep.int = function(x, times) {
    if (identical(x, 1L) && identical(as.integer(times), n)) stop("allocated a constant palette index")
    base::rep.int(x, times)
  }), parent = environment(f))
  expect_identical(view(f), expected)
})

test_that("Renamed repeats retain their labels and reuse palette validation", {
  colors <- c("#112233", "navy", "grey80")
  x <- stats::setNames(lapply(seq_len(14L), function(i) {
    stats::setNames(colors, paste0("p", i, "-", seq_along(colors)))
  }), paste0("palette", seq_len(14L)))
  calls <- 0L
  f <- .pal_validate_palette
  environment(f) <- list2env(list(.pal_are_colors = function(y) {
    calls <<- calls + 1L
    .pal_are_colors(y)
  }), parent = environment(f))
  expect_invisible(f(x, allow_list = TRUE))
  expect_identical(calls, 1L)
  expect_identical(names(x[[8L]]), c("p8-1", "p8-2", "p8-3"))
})

test_that("Equal native HCL powers are evaluated once per preview", {
  p <- utils::getFromNamespace(".hcl_colors_parameters", "grDevices")
  names <- intersect(grDevices::hcl.pals("sequential"), rownames(p))
  candidates <- p[names, , drop = FALSE]
  name <- names[which(is.na(candidates$p2) | candidates$p2 == candidates$p1)][[1L]]
  n <- 4096L
  at <- seq.int(1L, n, by = 4L)
  expected <- grDevices::hcl.colors(n, name)[at]
  calls <- 0L
  f <- .pal_hcl_preview
  environment(f) <- list2env(list("^" = function(x, y) {
    calls <<- calls + 1L
    .Primitive("^")(x, y)
  }), parent = environment(f))
  expect_identical(f(n, name, at, p), expected)
  expect_identical(calls, 1L)
})

test_that("Repeated colour preview runs avoid a full colour dictionary", {
  skip_if_not("vec_run_sizes" %in% getNamespaceExports("vctrs"))
  x <- rep(c("#2157A680", "#ffffff", "navy", "#2157A680"), each = 450L)
  n <- length(x)
  draw <- function(f) f(x, ncol = 36L, max_colors = n)$data
  expected <- draw(.pal_show_colors)
  f <- .pal_show_colors
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (length(x) == n && is.character(x)) stop("hashed every repeated colour preview row")
    base::unique(x, ...)
  }), parent = environment(f))
  expect_identical(draw(f), expected)
})

test_that("Distinct literal hexadecimal palettes do not need a repetition sample", {
  x <- sprintf("#%06x", seq_len(2500L))
  f <- .pal_are_colors
  environment(f) <- list2env(list(.pal_use_unique = function(...) stop("sampled literal hexadecimal colours")),
                              parent = environment(f))
  expect_true(f(x))
  x[[74L]] <- "#XYZXYZ"
  expect_false(.pal_are_colors(x))
  x[[74L]] <- "navy"
  expect_true(.pal_are_colors(x))
})

test_that("Sparse alpha conversion preserves CSS strings without encoding opaque alpha", {
  colors <- c(rep(c("red", "blue", "#E8C100"), 600L), "#FF000000", "#B22222B0")
  expected <- c(rep(c("#FF0000", "#0000FF", "#E8C100"), 600L), "#FF000000", "#B22222B0")
  native <- grDevices::rgb
  local_mocked_bindings(rgb = function(red, green, blue, alpha, ...) {
    if (!missing(alpha) && length(alpha) > 2L) stop("encoded opaque alpha values")
    if (missing(alpha)) native(red, green, blue, ...) else native(red, green, blue, alpha, ...)
  }, .package = "grDevices")
  expect_identical(.pal_hex(colors), expected)
})

test_that("Mixed opacity preview reuses contrast conversion with identical labels", {
  i <- seq_len(4800L)
  colors <- grDevices::rgb(i %% 256L, i %/% 256L, (3L * i) %% 256L,
                            rep(c(127L, 180L, 255L), length.out = length(i)), maxColorValue = 255)
  native <- .pal_linear_channel
  values <- grDevices::col2rgb(colors, alpha = TRUE) / 255
  contrast <- function(channel) {
    native(ifelse(values[4L, ] == 1, values[channel, ],
                  values[channel, ] * values[4L, ] + 1 - values[4L, ]))
  }
  expected <- c("#FFFFFF", "#000000")[1L + (0.2126 * contrast(1L) +
      0.7152 * contrast(2L) + 0.0722 * contrast(3L) > 0.179)]
  local_mocked_bindings(.pal_linear_channel = function(v) {
    if (length(v) > 256L) stop("linearized each individual palette colour")
    native(v)
  }, .package = "UtilsR")
  p <- .pal_show_colors(colors, label = FALSE, max_colors = Inf)
  expect_identical(p$data$fg, expected)
})

test_that("Distinct consecutive palette runs reuse their original decoded order", {
  cols <- rep(c("white", "#009933", "#904080", "#e1ba11"), each = 700L)
  f <- .pal_apply
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(input)) && length(x) == 4L)
      stop("matched distinct ordered run colors")
    base::match(x, table, ...)
  }), parent = environment(f))
  expect_identical(f(cols, alpha = 0.4), .pal_apply(cols, alpha = 0.4))
  expect_identical(f(rep("white", 2800L), alpha = 0.4),
                   .pal_apply(rep("white", 2800L), alpha = 0.4))
})

test_that("Numeric palettes reuse bounded sparse integer codes and preserve positions", {
  x <- rep(c(1005L, 1002L, NA_integer_, 1017L, 1005L, 1000L), 2400L)
  wanted <- lapply(c(TRUE, FALSE), function(reverse) .pal_numeric_positions(x, reverse))
  group <- vctrs::vec_group_id
  local_mocked_bindings(vec_group_id = function(x, ...) {
    if (is.integer(x) && length(x) >= 10000L) stop("hashed every bounded integer palette position")
    group(x, ...)
  }, .package = "vctrs")
  for (i in 1:2) expect_identical(.pal_numeric_positions(x, i == 1L), wanted[[i]])
})

test_that("Short transparent flat palettes reuse one colour without changing its encoding", {
  x <- seq(0, 1, length.out = 1700L)
  cols <- c("#22335588", "#22335588", "#22335588")
  expected <- lapply(c(0, .31, 1), function(a) .pal_ramp(cols, x, a))
  f <- grDevices::colorRamp
  local_mocked_bindings(colorRamp = function(colors, ...) {
    if (identical(colors, cols)) stop("interpolated every point of a short flat ramp")
    f(colors, ...)
  }, .package = "grDevices")
  expect_identical(lapply(c(0, .31, 1), function(a) .pal_ramp(cols, x, a)), expected)
})

test_that("Ordered numeric colours expand the short palette result directly", {
  palette <- c("#114455", "#AA5500", "#77CCDD")
  distinct <- c(-100, 0, .5, 40)
  sizes <- c(220L, 700L, 1300L, 150L)
  x <- c(NA, rep.int(distinct, sizes), Inf)
  f <- .pal_numeric_positions
  environment(f) <- list2env(list(rep.int = function(x, times) {
    if (identical(x, seq_along(sizes)) && identical(times, sizes))
      stop("allocated a full index for ordered numeric colours")
    base::rep.int(x, times)
  }), parent = environment(f))
  for (reversed in c(FALSE, TRUE)) {
    expected <- .pal_apply_positions(palette, .pal_numeric_positions(distinct, reversed), .7)
    observed <- .pal_apply_positions(palette, f(x, reversed), .7)
    expect_identical(observed, c(NA_character_, rep.int(expected, sizes), NA_character_))
  }
})

test_that("Ordered discrete numeric palettes read repeated input values only once", {
  skip_if_not("vec_run_sizes" %in% getNamespaceExports("vctrs"))
  x <- rep(c(-3, 0, 2.5, 11), each = 420L)
  f <- .pal_discrete_levels
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (length(x) > 100L) stop("hashed all repeated discrete palette values")
    base::unique(x, ...)
  }), parent = environment(f))
  expect_identical(f(x), c("-3", "0", "2.5", "11"))
  expect_identical(f(x), .pal_discrete_levels(x))
  expect_identical(.pal_discrete_levels(c(NA, rev(x))), rev(f(x)))
})

test_that("Rounded palette positions retain compact run indexes", {
  skip_if_not("vec_run_sizes" %in% getNamespaceExports("vctrs"))
  keys <- c(0, .Machine$double.xmin, 1, 1e308)
  sizes <- c(360L, 500L, 460L, 600L)
  x <- rep.int(keys, sizes)
  palette <- c("black", "green", "white")
  for (reverse in c(TRUE, FALSE)) {
    mapping <- .pal_numeric_positions(x, reverse)
    expect_identical(mapping$repeats, sizes)
    expect_lte(length(mapping$index), length(keys))
    expected <- rep.int(.pal_apply_positions(palette, .pal_numeric_positions(keys, reverse), .6), sizes)
    expect_identical(.pal_apply_positions(palette, mapping, .6), expected)
  }
})

test_that("Simple palette names use one LaTex escaping pass", {
  x <- c(letters, "greenBlue", "green-blue", "", NA_character_, "&white")
  expected <- .pal_name_formats$latex(x)
  native <- gt::escape_latex
  calls <- 0L
  local_mocked_bindings(escape_latex = function(x, ...) {
    calls <<- calls + 1L
    native(x, ...)
  }, .package = "gt")
  expect_identical(.pal_name_formats$latex(x), expected)
  expect_identical(calls, 3L)
  expect_identical(.pal_name_formats$latex(character()), character())
})

test_that("Flat palettes inspect missingness without ranging integer positions", {
  x <- seq_len(1400L)
  f <- .pal_constant_positions
  environment(f) <- list2env(list(min = function(x, ...) {
    if (is.integer(x)) stop("ranged integer values for a flat palette")
    base::min(x, ...)
  }), parent = environment(f))
  expect_identical(f(x), list(n = length(x), placed = NULL, at = 0, index = NULL))
  x[c(3L, 918L)] <- NA_integer_
  expect_identical(f(x), list(n = length(x), placed = !is.na(x), at = 0, index = NULL))
  expect_identical(f(c(Inf, NA_real_)), list(n = 2L, placed = c(FALSE, FALSE), at = numeric(), index = NULL))
})

test_that("Small opaque hexadecimal ramps decode their colours only once", {
  cols <- c("#202830", "#a8b2cc", "#4d658c")
  at <- c(0, 0.32, 0.73, 1)
  opaque <- .pal_ramp(cols, at, 1)
  translucent <- c(cols[1L], "#a8b2cc44", cols[3L])
  expected <- .pal_ramp(translucent, at, 1)
  native <- grDevices::col2rgb
  local_mocked_bindings(col2rgb = function(col, alpha = FALSE) {
    if (identical(col, cols) && alpha) stop("decoded short opaque hexadecimal ramp before interpolation")
    native(col, alpha = alpha)
  }, .package = "grDevices")
  expect_identical(.pal_ramp(cols, at, 1), opaque)
  expect_identical(.pal_ramp(translucent, at, 1), expected)
})

test_that("Aliased palette lists validate each shared colour vector once", {
  colours <- c("steelblue", "seagreen")
  palettes <- list(one = colours, two = colours, three = c("red", "blue"))
  native <- grDevices::col2rgb
  calls <- 0L
  local_mocked_bindings(col2rgb = function(col, ...) {
    if (identical(col, colours)) calls <<- calls + 1L
    native(col, ...)
  }, .package = "grDevices")
  expect_identical(pal_get(palettes), palettes)
  expect_identical(calls, 1L)
  expect_error(pal_get(c(palettes, list(invalid = "no-such-colour"))), "invalid.*invalid colour")
})

test_that("Logical palette endpoints establish both first-seen colour names", {
  x <- c(TRUE, rep(c(NA, FALSE, TRUE), 800L), FALSE)
  fn <- .pal_discrete_levels
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (is.logical(x) && length(x) >= 1024L) stop("looked up known logical palette levels")
    base::unique(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(x), c("TRUE", "FALSE"))
  expect_identical(fn(rev(x)), c("FALSE", "TRUE"))
  expect_identical(pal_get(c("skyblue", "darkgreen"), x = x), c("TRUE" = "skyblue", "FALSE" = "darkgreen"))
})

test_that("Aliased palettes share interpolation across a named list", {
  cols <- c("steelblue", "white", "darkgreen")
  p <- list(first = cols, second = cols, third = c("red", "navy"))
  x <- seq(0, 1, length.out = 2000L)
  expected <- pal_get(p, x = x, alpha = 0.71)
  fn <- pal_get
  calls <- 0L
  apply_positions <- .pal_apply_positions
  environment(fn) <- list2env(list(.pal_apply_positions = function(cols, ...) {
    calls <<- calls + 1L
    apply_positions(cols, ...)
  }), parent = environment(fn))
  expect_identical(fn(p, x = x, alpha = 0.71), expected)
  expect_identical(calls, 2L)
  expect_identical(fn(p, x = c("a", "b"), reverse = TRUE), pal_get(p, x = c("a", "b"), reverse = TRUE))
})

test_that("Flat palette previews use one colour without creating interpolation positions", {
  cols <- structure("#457BA47F", type = "continuous")
  fn <- .pal_resize
  environment(fn) <- list2env(list(seq.int = function(..., length.out) {
    if (identical(length.out, 1800L)) stop("generated interpolation positions for a flat preview")
    base::seq.int(..., length.out = length.out)
  }), parent = environment(fn))
  expect_identical(fn(cols, 1800L), .pal_resize(cols, 1800L))
  expect_identical(fn(cols, 0L, 3L), .pal_resize(cols, 0L, 3L))
  expect_identical(fn(cols, 1L, 3L), .pal_resize(cols, 1L, 3L))
})

test_that("Mixed large palettes reuse their initial hex scan", {
  colors <- sprintf("#%06X", seq_len(1536L))
  colors[[723L]] <- "red"
  validate <- .pal_are_colors
  scans <- 0L
  environment(validate) <- list2env(list(grepl = function(pattern, x, ...) {
    if (length(x) >= 1024L && startsWith(pattern, "\\A#")) scans <<- scans + 1L
    base::grepl(pattern, x, ...)
  }), parent = environment(validate))
  expect_true(validate(colors))
  expect_identical(scans, 1L)
  colors[[723L]] <- "21"
  expect_false(validate(colors))
})

test_that("Repeated palette references share their nonmissing storage check", {
  cols <- rep(c("#137D8C", "white", "black", "#336699"), 330L)
  palettes <- list(morning = cols, evening = cols, night = cols)
  f <- .pal_validate_palette
  checks <- 0L
  environment(f) <- list2env(list(anyNA = function(x, ...) {
    if (identical(x, cols)) checks <<- checks + 1L
    base::anyNA(x, ...)
  }), parent = environment(f))
  expect_null(f(palettes, allow_list = TRUE))
  expect_identical(checks, 1L)
  broken <- c(palettes, list(bad = NA_character_))
  expect_error(f(broken, allow_list = TRUE), "non-missing character vectors")
})

test_that("Complete inline palette colours skip building a missing entry mask", {
  cols <- c("dodgerblue3", "gray75", "#AB4120", "transparent")
  f <- pal_get
  environment(f) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(v)) && identical(x, cols))
      stop("built a missing-entry mask for a complete inline palette")
    base::is.na(x)
  }), parent = environment(f))
  expect_identical(f(list(custom = cols)), pal_get(list(custom = cols)))
  expect_error(f(list(custom = c(cols, NA_character_))), "invalid colour")
  expect_error(f(list(custom = c(cols, "2"))), "invalid colour")
})

test_that("Palette diagnostics short circuit fully rejected colour vectors", {

  colours <- as.character(seq_len(1300L))
  f <- pal_get
  environment(f) <- list2env(list(replace = function(x, list, values) {
    if (length(x) == length(colours)) stop("built a colour conversion input for fully rejected entries")
    base::replace(x, list, values)
  }), parent = environment(f))
  failure <- function(fn) conditionMessage(tryCatch(fn(colours), error = identity))
  expect_identical(failure(f), failure(pal_get))

})

test_that("Palette hexadecimal output measures maximum opacity once", {
  rgb <- c(rep("#55221180", 1229L), rep("#112233", 12L), "#55221180")
  f <- .pal_hex
  scans <- 0L
  environment(f) <- list2env(list(max = function(x, ...) {
    if (identical(substitute(x), quote(alpha))) {
      scans <<- scans + 1L
      if (scans > 1L) stop("performed redundant work")
    }
    base::max(x, ...)
  }), parent = environment(f))
  expect_identical(f(rgb), .pal_hex(rgb))
  expect_identical(scans, 1L)
})

test_that("Mixed scalar and ramp palettes only encode the scalar at one position", {
  x <- rep(c(-3, -2, NA_real_, NaN, Inf, 7, 11), 200L)
  d <- list(one = "#55667788", two = c("#334455", "#abcdef"))
  f <- .pal_apply_positions
  ramp <- .pal_ramp
  environment(f) <- list2env(list(.pal_ramp = function(cols, at, ...) {
    if (length(cols) == 1L && length(at) > 1L) stop("performed redundant work")
    ramp(cols, at, ...)
  }), parent = environment(f))
  mapping <- .pal_numeric_positions(x, reverse = TRUE)
  for (alpha in c(1, .999, .65)) {
    expect_identical(f(d$one, mapping, alpha), .pal_apply_positions(d$one, mapping, alpha))
    expect_identical(f(d$two, mapping, alpha), .pal_apply_positions(d$two, mapping, alpha))
  }
})

test_that("Long valid hexadecimal palette lists need no validation channel matrix", {
  values <- sprintf("#%06x", seq_len(1120L))
  palettes <- list(a = values)
  expected <- pal_get(palettes)
  matrix_calls <- 0L
  decode <- grDevices::col2rgb
  local_mocked_bindings(col2rgb = function(col, ...) {
    if (length(col) == length(values)) matrix_calls <<- matrix_calls + 1L
    decode(col, ...)
  }, .package = "grDevices")
  expect_identical(pal_get(palettes), expected)
  expect_identical(matrix_calls, 0L)
})

test_that("Repeated GT palette swatches format each distinct preview once", {
  colors <- stats::setNames(rep(c("#334a75", "#99665588"), 530L), paste0("swatch", seq_len(1060L)))
  f <- .pal_show_colors
  environment(f) <- list2env(list(sprintf = function(fmt, ...) {
    if (startsWith(fmt, "<span style=") && length(list(...)[[1L]]) > 2L) stop("performed redundant work")
    base::sprintf(fmt, ...)
  }), parent = environment(f))
  run <- function(fn) fn(colors, output = "gt", max_colors = length(colors))[["_data"]]
  expect_identical(run(f), run(.pal_show_colors))
})

test_that("Zero-origin palette rescaling keeps bytes without subtracting zero", {
  x <- c(0, 0.5, 1.5, 2, 3.75)
  f <- .pal_numeric_positions
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(values)) && identical(x, c(0, 0.5, 1.5, 2, 3.75))) stop("performed redundant work")
    base::"-"(x, ...)
  }), parent = environment(f))
  out <- f(x, FALSE)
  expected <- .pal_numeric_positions(x, FALSE)
  expect_true(identical(out$at, expected$at, num.eq = FALSE))
  expect_identical(.pal_apply_positions(c("red", "blue"), out, 0.65),
                   .pal_apply_positions(c("red", "blue"), expected, 0.65))
  y <- c(-0, x[-1L], 0)
  expect_true(identical(f(y, TRUE)$at, .pal_numeric_positions(y, TRUE)$at, num.eq = FALSE))
})

test_that("Light preview channels need only their minimum to select the contrast transform", {
  x <- seq(0.25, 1, length.out = 2000L)
  f <- .pal_linear_channel
  environment(f) <- list2env(list("max" = function(x, ...) {
    if (length(x) == 2000L) stop("performed redundant work")
    base::"max"(x, ...)
  }), parent = environment(f))
  expect_identical(f(x), .pal_linear_channel(x))
  mixed <- c(0.25, 0, 0.19)
  expect_identical(f(mixed), .pal_linear_channel(mixed))
})

test_that("Mixed palette opacity endpoints avoid a redundant uniformity scan", {
  colors <- sprintf("#%06X", seq_len(1200L) * 9577L)
  colors[[1L]] <- paste0(colors[[1L]], "70")
  f <- .pal_show_colors
  environment(f) <- list2env(list("max" = function(x, ...) {
    if (identical(substitute(x), quote(alpha_bytes)) && length(x) == length(colors)) stop("performed redundant work")
    base::"max"(x, ...)
  }), parent = environment(f))
  got <- f(colors, max_colors = length(colors), ncol = 50)
  expected <- .pal_show_colors(colors, max_colors = length(colors), ncol = 50)
  expect_identical(got$data, expected$data)
})

test_that("Preview hex formatting reuses opacity already shown at the endpoints", {
  colors <- c("#12345670", rep(c("grey70", "white"), 630L))
  f <- .pal_hex
  environment(f) <- list2env(list(
    min = function(x, ...) {
      if (identical(substitute(x), quote(alpha))) stop("performed redundant work")
      base::min(x, ...)
    },
    max = function(x, ...) {
      if (identical(substitute(x), quote(alpha))) stop("performed redundant work")
      base::max(x, ...)
    }
  ), parent = environment(f))
  expect_identical(f(colors), .pal_hex(colors))
  expect_identical(f(character()), character())
})

test_that("Constant named swatch previews skip the repetition dictionary", {
  colors <- setNames(rep.int("#0B556380", 1500L), paste0("c", seq_len(1500L)))
  f <- .pal_show_colors
  environment(f) <- list2env(list(.pal_use_unique = function(x) {
    if (identical(unname(x), unname(colors))) stop("performed redundant work")
    .pal_use_unique(x)
  }), parent = environment(f))
  args <- list(colors = colors, max_colors = 1500L, ncol = 30L)
  expect_identical(do.call(f, args)$data, do.call(.pal_show_colors, args)$data)
})

test_that("Logical palette categories preserve first appearance with missing endpoints", {
  v <- rep(c(TRUE, NA, TRUE, FALSE), 360L)
  v[[length(v)]] <- NA
  f <- .pal_discrete_levels
  environment(f) <- list2env(list("unique" = function(x, ...) {
    if (is.logical(x) && length(x) > 1024L) stop("performed redundant work")
    base::"unique"(x, ...)
  }), parent = environment(f))
  expect_identical(f(v), c("TRUE", "FALSE"))
  expect_identical(f(!v), c("FALSE", "TRUE"))
  w <- rep(c(FALSE, NA), 720L)
  expect_identical(f(w), "FALSE")
})

test_that("Unclassed double colour inputs retain plain numeric storage", {
  x <- seq(20.25, 99.25, length.out = 1500L)
  f <- .pal_numeric_positions
  environment(f) <- list2env(list(.pal_numeric_values = function(value) {
    if (identical(value, x)) stop("performed redundant work")
    .pal_numeric_values(value)
  }), parent = environment(f))
  cols <- c("red", "navy")
  expect_identical(.pal_apply_positions(cols, f(x, FALSE), 1), pal_get(cols, x = x))
  expect_identical(f(structure(x, class = "AsIs"), TRUE), .pal_numeric_positions(x, TRUE))
})

test_that("One-based compact integer colour positions reuse their bins", {
  x <- rep(c(5L, 1L, 7L, 1L, 3L, 5L), 500L)
  f <- .pal_numeric_positions
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(values)) && is.integer(x) && length(x) == 3000L && min(x) == 1L) stop("performed redundant work")
    base::"-"(x, ...)
  }), parent = environment(f))
  expect_identical(f(x, TRUE), .pal_numeric_positions(x, TRUE))
  expect_identical(f(x + 5L, TRUE), .pal_numeric_positions(x + 5L, TRUE))
})

test_that("Check ramp stop endpoints before scanning interpolation coordinates", {
  f <- .pal_ramp
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(at))) stop("performed redundant work")
    base::"min"(x, ...)
  }), parent = environment(f))
  at <- seq(0, 1, length.out = 2050L)
  cols <- c("#B31F2A40", "#317891")
  expect_identical(f(cols, at, 1), .pal_ramp(cols, at, 1))
})

test_that("Rule out sparse palette repetition from the sampled duplicate count", {
  f <- .pal_use_unique
  environment(f) <- list2env(list("tabulate" = function(x, ...) {
    if (TRUE) stop("performed redundant work")
    base::"tabulate"(x, ...)
  }), parent = environment(f))
  x <- seq_len(4096L)
  x[1] <- x[4096]
  expect_false(f(x))
  expect_true(f(rep(1:5, 800L)))
})

test_that("Avoid slicing an entirely nonfinite numeric colour vector", {
  f <- .pal_numeric_positions
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(values)) && identical(substitute(i), quote(placed))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  v <- rep(c(NA_real_, Inf, -Inf, NaN), 400L)
  expect_identical(f(v, TRUE), list(n = length(v), placed = rep(FALSE, length(v)),
                                   at = numeric(), index = NULL))
})

test_that("Shift compact integer palette bins with one subtraction", {
  f <- .pal_numeric_positions
  environment(f) <- list2env(list("+" = function(x, ...) {
    if (identical(substitute(x), quote(values - as.integer(ends[[1L]])))) stop("performed redundant work")
    base::"+"(x, ...)
  }), parent = environment(f))
  x <- rep(c(14L, 17L, 12L), 600L)
  expect_identical(f(x, TRUE), .pal_numeric_positions(x, TRUE))
  low <- x - 12L - .Machine$integer.max
  expect_identical(f(low, TRUE), .pal_numeric_positions(low, TRUE))
})

test_that("Confirm distinct ascending ramp runs without hashing scaled values", {
  f <- .pal_numeric_positions
  environment(f) <- list2env(list("anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(at))) stop("performed redundant work")
    base::"anyDuplicated"(x, ...)
  }), parent = environment(f))
  skip_if_not("vec_run_sizes" %in% getNamespaceExports("vctrs"))
  x <- rep(1:30, each = 110L)
  expect_identical(f(x, FALSE), .pal_numeric_positions(x, FALSE))
  expect_identical(f(rev(x), TRUE), .pal_numeric_positions(rev(x), TRUE))
})

test_that("Keep complete discrete palette runs intact during deduplication", {
  f <- .pal_discrete_levels
  environment(f) <- list2env(list("is.na" = function(x, ...) {
    if (identical(substitute(x), quote(keys))) stop("performed redundant work")
    base::"is.na"(x, ...)
  }), parent = environment(f))
  skip_if_not("vec_run_sizes" %in% getNamespaceExports("vctrs"))
  x <- rep(c("AA", "BB", "AA"), each = 560L)
  expect_identical(f(x), c("AA", "BB"))
})

test_that("Sample decreasing discrete palette inputs before negating the full vector", {
  f <- .pal_discrete_levels
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("performed redundant work")
    base::"-"(x, ...)
  }), parent = environment(f))
  x <- c(2000, seq_len(1498L), 0)
  expect_identical(f(x), as.character(x))
})

test_that("Use mixed luminance endpoints to rule out a single contrast branch", {
  f <- .pal_linear_channel
  environment(f) <- list2env(list("max" = function(x, ...) {
    if (identical(substitute(x), quote(v))) stop("performed redundant work")
    base::"max"(x, ...)
  }), parent = environment(f))
  x <- seq(0, 1, length.out = 1600L)
  expect_identical(f(x), .pal_linear_channel(x))
  expect_identical(f(rev(x)), .pal_linear_channel(rev(x)))
})

test_that("Compute only the selected HCL trajectory for diverging palettes", {
  f <- .pal_hcl_preview
  environment(f) <- list2env(list("==" = function(x, ...) {
    if (identical(substitute(x), quote(index))) stop("performed redundant work")
    base::"=="(x, ...)
  }), parent = environment(f))
  p <- utils::getFromNamespace(".hcl_colors_parameters", "grDevices")
  key <- intersect(grDevices::hcl.pals("diverging"), rownames(p))[[1L]]
  at <- c(1L, 51L, 101L)
  expect_identical(f(101L, key, at, p), grDevices::hcl.colors(101L, key)[at])
})

test_that("Index distinct swatch runs directly in palette previews", {
  f <- .pal_show_colors
  environment(f) <- list2env(list("match" = function(x, ...) {
    if (identical(substitute(x), quote(heads))) stop("performed redundant work")
    base::"match"(x, ...)
  }), parent = environment(f))
  skip_if_not("vec_run_sizes" %in% getNamespaceExports("vctrs"))
  x <- rep(c("red", "gray", "#FFFF003A"), each = 500L)
  run <- function(fn) fn(x, max_colors = 1500L, ncol = 25L)$data
  expect_identical(run(f), run(.pal_show_colors))
})

test_that("Classify opaque hex ramps without merging two colour masks", {
  f <- .pal_ramp
  environment(f) <- list2env(list("&" = function(e1, e2) {
    if (identical(substitute(e1), quote(nchar(cols, type = "bytes") == 7L))) stop("performed redundant work")
    base::"&"(e1, e2)
  }), parent = environment(f))
  for (cols in list(c("#000000", "#ffffff"), c("red", "#cccccc80"))) {
    at <- seq(0, 1, length.out = 21L)
    expect_identical(f(cols, at, 1), .pal_ramp(cols, at, 1))
  }
})

test_that("Gather compact integer palette keys by first occurrence positions", {
  f <- .pal_numeric_positions
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(bins)) && identical(substitute(i), quote(first)) && is.logical(i)) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  x <- rep(c(1005L, 1002L, NA_integer_, 1017L, 1000L), 900L)
  for (rev in c(FALSE, TRUE)) {
    expect_identical(f(x, rev), .pal_numeric_positions(x, rev))
  }
})

test_that("Keep integer palette lookups after linear normalization", {
  f <- .pal_numeric_positions
  environment(f) <- list2env(list("anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(at))) stop("performed redundant work")
    base::"anyDuplicated"(x, ...)
  }), parent = environment(f))
  x <- rep(c(1005L, 1002L, NA_integer_, 1017L, 1000L), 900L)
  for (rev in c(FALSE, TRUE)) {
    expect_identical(f(x, rev), .pal_numeric_positions(x, rev))
  }
})

test_that("Reuse distinct ordered character runs as discrete colour labels", {
  f <- .pal_discrete_levels
  environment(f) <- list2env(list("unique" = function(x, ...) {
    if (identical(substitute(x), quote(keys))) stop("performed redundant work")
    base::"unique"(x, ...)
  }), parent = environment(f))
  x <- rep(c("a", "b", NA_character_, "d"), each = 600L)
  expect_identical(f(x), c("a", "b", "d"))
})

test_that("Bypass string collision hashing for plain integer palette levels", {
  f <- .pal_discrete_levels
  environment(f) <- list2env(list("anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(labels))) stop("performed redundant work")
    base::"anyDuplicated"(x, ...)
  }), parent = environment(f))
  x <- c(200L, 3L, NA_integer_, 200L, -.Machine$integer.max)
  expect_identical(f(x), as.character(unique(x[!is.na(x)])))
})

test_that("Check palette encodings without allocating an extra invalidity mask", {
  f <- .pal_are_colors
  environment(f) <- list2env(list("|" = function(e1, e2) {
    if (identical(substitute(e1), quote(!validEnc(x)))) stop("performed redundant work")
    base::"|"(e1, e2)
  }), parent = environment(f))
  expect_true(f(c("red", "blue")))
  bad <- rawToChar(as.raw(255L))
  Encoding(bad) <- "bytes"
  expect_false(f(c("green", bad)))
})

test_that("Reuse the upper luminance branch across mixed preview channels", {
  f <- .pal_linear_channel
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(v)) && identical(substitute(i), quote(!low))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  x <- c(0, .03928, .03929, .5, 1)
  expect_identical(f(x), .pal_linear_channel(x))
})

test_that("Composite fully translucent preview channels without gathering every swatch", {
  f <- .pal_show_colors
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(alpha_bytes)) && identical(substitute(i), quote(translucent))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  x <- c("#FFFFFF01", "#EEDDCC4F", "#000000FE")
  expect_identical(f(x, max_colors = 3L)$data, .pal_show_colors(x, max_colors = 3L)$data)
})

test_that("Avoid name slices for unnamed palette previews", {
  f <- .pal_resize
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(names(cols))) && identical(substitute(i), quote(indices)) && is.null(x)) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  x <- structure(c("#111111", "#EEEEEE", "red"), type = "continuous")
  expect_identical(f(x, 2L), .pal_resize(x, 2L))
  names(x) <- letters[1:3]
  expect_identical(f(x, 1L), .pal_resize(x, 1L))
})

test_that("Retain compact colour bins when observed keys already follow their integer codes", {
  f <- .pal_numeric_positions
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(positions)) && identical(substitute(i), quote(bins))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  for (x in list(rep(1:6, 300L), rep(-3:1, 360L))) {
    expect_identical(f(x, FALSE), .pal_numeric_positions(x, FALSE))
    expect_identical(f(x, TRUE), .pal_numeric_positions(x, TRUE))
  }
})

test_that("Pass normalized plain doubles directly to the colour ramp", {
  f <- .pal_numeric_positions
  environment(f) <- list2env(list("as.double" = function(x, ...) {
    if (identical(substitute(x), quote(values))) stop("performed redundant work")
    base::"as.double"(x, ...)
  }), parent = environment(f))
  x <- seq(0, 1, length.out = 1600L)
  expect_identical(f(x, FALSE)$at, x)
  expect_identical(f(x, TRUE)$at, 1 - x)
})

test_that("Check discrete numeric repetition before looking up run support", {
  f <- .pal_discrete_levels
  environment(f) <- list2env(list("getNamespaceExports" = function(x, ...) {
    if (identical(substitute(x), quote("vctrs"))) stop("performed redundant work")
    base::"getNamespaceExports"(x, ...)
  }), parent = environment(f))
  x <- rep(c(3L, 5L, 1L), 600L)
  expect_identical(f(x), c("3", "5", "1"))
})

test_that("Defer palette validation run lookup for alternating colours", {
  f <- .pal_are_colors
  environment(f) <- list2env(list("getNamespaceExports" = function(x, ...) {
    if (identical(substitute(x), quote("vctrs"))) stop("performed redundant work")
    base::"getNamespaceExports"(x, ...)
  }), parent = environment(f))
  expect_true(f(rep(c("navy", "tomato", "skyblue"), 600L)))
  expect_false(f(rep(c("navy", "bad-colour"), 800L)))
})

test_that("Index repeated integer colour coordinates by their cumulative lengths", {
  f <- .pal_numeric_positions
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(cumsum(runs))) && !missing(i) && identical(substitute(i), quote(-length(runs)))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  skip_if_not("vec_run_sizes" %in% getNamespaceExports("vctrs"))
  x <- rep(100:1, each = 40L)
  expect_identical(f(x, FALSE), .pal_numeric_positions(x, FALSE))
  expect_identical(f(x, TRUE), .pal_numeric_positions(x, TRUE))
})

test_that("Retain the distinct positions of reversed integer colour runs", {
  f <- .pal_numeric_positions
  environment(f) <- list2env(list("anyDuplicated" = function(x, ...) {
    if (identical(substitute(x), quote(at))) stop("performed redundant work")
    base::"anyDuplicated"(x, ...)
  }), parent = environment(f))
  skip_if_not("vec_run_sizes" %in% getNamespaceExports("vctrs"))
  x <- rep(50:1, each = 60L)
  expect_identical(f(x, FALSE), .pal_numeric_positions(x, FALSE))
  expect_identical(f(x, TRUE), .pal_numeric_positions(x, TRUE))
})

test_that("Compute compact colour slot counts from existing endpoints", {
  f <- .pal_numeric_positions
  environment(f) <- list2env(list("diff" = function(x, ...) {
    if (identical(substitute(x), quote(ends))) stop("performed redundant work")
    base::"diff"(x, ...)
  }), parent = environment(f))
  x <- rep(c(5L, 1L, 3L), 600L)
  expect_identical(f(x, FALSE), .pal_numeric_positions(x, FALSE))
  expect_identical(f(x, TRUE), .pal_numeric_positions(x, TRUE))
})

test_that("Reuse compact colour keys when integer values start at one", {
  f <- .pal_numeric_positions
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(values)) && !missing(i) && identical(substitute(i), quote(first))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  x <- rep(c(1L, 3L, 5L, 2L), 600L)
  expect_identical(f(x, FALSE), .pal_numeric_positions(x, FALSE))
  expect_identical(f(x, TRUE), .pal_numeric_positions(x, TRUE))
})

test_that("Resolve the first observed logical palette level after leading missing entries", {
  f <- .pal_discrete_levels
  environment(f) <- list2env(list("unique" = function(x, ...) {
    if (TRUE) stop("performed redundant work")
    base::"unique"(x, ...)
  }), parent = environment(f))
  x <- c(NA, NA, rep(c(TRUE, NA, FALSE), 600L))
  expect_identical(f(x), c("TRUE", "FALSE"))
  expect_identical(f(rep(NA, 1200L)), character())
})

test_that("Use run ends for repeated integer category labels", {
  f <- .pal_discrete_levels
  environment(f) <- list2env(list("-" = function(e1, e2) {
    if (identical(substitute(e1), quote(cumsum(sizes)))) stop("performed redundant work")
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  }), parent = environment(f))
  skip_if_not("vec_run_sizes" %in% getNamespaceExports("vctrs"))
  x <- rep(1:70, each = 32L)
  expect_identical(f(x), as.character(1:70))
})

test_that("Inspect numeric level direction before validating increasing order", {
  f <- .pal_discrete_levels
  environment(f) <- list2env(list("is.unsorted" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("performed redundant work")
    base::"is.unsorted"(x, ...)
  }), parent = environment(f))
  x <- 3000:1
  expect_identical(f(x), as.character(x))
})

test_that("Bypass colour deduplication for a single opacity run", {
  f <- .pal_apply
  environment(f) <- list2env(list("unique" = function(x, ...) {
    if (identical(substitute(x), quote(stops))) stop("performed redundant work")
    base::"unique"(x, ...)
  }), parent = environment(f))
  skip_if_not("vec_run_sizes" %in% getNamespaceExports("vctrs"))
  x <- rep("#123456", 1800L)
  expect_identical(f(x, alpha = .6), .pal_apply(x, alpha = .6))
})

test_that("Exclude nonhexadecimal ramp endpoints before testing all stop widths", {
  f <- .pal_ramp
  environment(f) <- list2env(list("nchar" = function(x, ...) {
    if (identical(substitute(x), quote(cols))) stop("performed redundant work")
    base::"nchar"(x, ...)
  }), parent = environment(f))
  x <- c("navy", "#CC3456", "white")
  at <- seq(0, 1, length.out = 200L)
  expect_identical(f(x, at, 1), .pal_ramp(x, at, 1))
})

test_that("Verify repeated palette stops before scanning long interpolation vectors", {
  f <- .pal_ramp
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(at))) stop("performed redundant work")
    base::"min"(x, ...)
  }), parent = environment(f))
  x <- c("red", "white", "red")
  at <- seq(0, 1, length.out = 1800L)
  expect_identical(f(x, at, 1), .pal_ramp(x, at, 1))
})

test_that("Check neighbouring swatches before querying preview run support", {
  f <- .pal_show_colors
  environment(f) <- list2env(list("getNamespaceExports" = function(x, ...) {
    if (identical(substitute(x), quote("vctrs"))) stop("performed redundant work")
    base::"getNamespaceExports"(x, ...)
  }), parent = environment(f))
  x <- rep(c("tomato", "navy", "red"), 500L)
  expect_identical(f(x, max_colors = length(x))$data, .pal_show_colors(x, max_colors = length(x))$data)
})

test_that("Reuse the lower opacity limit for fully opaque previews", {
  f <- .pal_show_colors
  environment(f) <- list2env(list("max" = function(x, ...) {
    if (identical(substitute(x), quote(alpha_bytes))) stop("performed redundant work")
    base::"max"(x, ...)
  }), parent = environment(f))
  x <- sprintf("#%06X", 1:1200)
  expect_identical(f(x, max_colors = length(x))$data, .pal_show_colors(x, max_colors = length(x))$data)
})

test_that("Keep unadorned swatch colours in the plotting data", {
  f <- .pal_show_colors
  environment(f) <- list2env(list("as.character" = function(x, ...) {
    if (identical(substitute(x), quote(colors))) stop("performed redundant work")
    base::"as.character"(x, ...)
  }), parent = environment(f))
  x <- c("red", "#123456", "transparent")
  expect_identical(f(x, max_colors = length(x))$data, .pal_show_colors(x, max_colors = length(x))$data)
})

test_that("Reuse the mixed opacity mask when trimming hexadecimal colour labels", {
  f <- .pal_hex
  environment(f) <- list2env(list("which" = function(x, ...) {
    if (length(x) >= 1024L) stop("performed redundant work")
    base::"which"(x, ...)
  }), parent = environment(f))
  x <- rep(c("#112233", "#FF00FF80"), 1024L)
  expect_identical(f(x), .pal_hex(x))
})

test_that("Defer foreground expansion until a ggplot palette needs it", {
  f <- .pal_show_colors
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(fg_colors)) && !missing(i) && identical(substitute(i), quote(color_index))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  x <- rep(c("red", "#114488AA", "green"), 380)
  preview <- function(fn) fn(x, output = "gt", max_colors = length(x))[["_data"]]
  expect_identical(preview(f), preview(.pal_show_colors))
})

test_that("Cache name presence for palette label and layout decisions", {
  f <- .pal_show_colors
  environment(f) <- list2env(list("any" = function(x, ...) {
    if (identical(substitute(x), quote(has_name)) && { checks <<- checks + 1L; checks > 1L }) stop("performed redundant work")
    base::"any"(x, ...)
  }), parent = environment(f))
  checks <- 0L
  x <- c(warm = "red", "#114488AA", cool = "blue")
  expect_identical(f(x, max_colors = length(x))$data, .pal_show_colors(x, max_colors = length(x))$data)
})

test_that("Build the single opacity contrast table without list assembly", {
  f <- .pal_show_colors
  environment(f) <- list2env(list("lapply" = function(x, FUN, ...) {
    if (identical(substitute(x), quote(opacity_levels))) stop("performed redundant work")
    base::"lapply"(x, FUN, ...)
  }), parent = environment(f))
  x <- sprintf("#%06X80", 1:1200)
  expect_identical(f(x, max_colors = length(x))$data, .pal_show_colors(x, max_colors = length(x))$data)
})

test_that("Use direct swatch rows for a single line palette", {
  f <- .pal_show_colors
  environment(f) <- list2env(list("%/%" = function(e1, e2) {
    if (identical(substitute(e1), quote(offset))) stop("performed redundant work")
    base::"%/%"(e1, e2)
  }), parent = environment(f))
  x <- c("red", "#114488AA", "green")
  expect_identical(f(x, max_colors = length(x))$data, .pal_show_colors(x, max_colors = length(x))$data)
})

test_that("Construct reverse palette ids without duplicating the input order", {
  f <- .pal_show_gg
  environment(f) <- list2env(list("rev" = function(x, ...) {
    if (identical(substitute(x), quote(seq_along(pals)))) stop("performed redundant work")
    base::"rev"(x, ...)
  }), parent = environment(f))
  pals <- list(a = c("red", "blue"), b = "orange")
  expect_identical(f(pals)$data, .pal_show_gg(pals)$data)
})

test_that("Reuse plain truncated colour vectors in preview resizing", {
  f <- .pal_resize
  environment(f) <- list2env(list("as.character" = function(x, ...) {
    if (identical(substitute(x), quote(cols[indices]))) stop("performed redundant work")
    base::"as.character"(x, ...)
  }), parent = environment(f))
  x <- c("red", "blue", "orange", "black")
  expect_identical(f(x, 2L), x[1:2])
})

test_that("Generate zero based palette interpolation positions directly", {
  f <- .pal_resize
  environment(f) <- list2env(list("-" = function(e1, e2) {
    if (identical(substitute(e1), quote(seq_len(n)))) stop("performed redundant work")
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  }), parent = environment(f))
  x <- c("red", "blue")
  expect_identical(f(x, 10L, 15L), .pal_resize(x, 10L, 15L))
})

test_that("Skip repeat probes after rescaling strictly ordered integers", {
  f <- .pal_numeric_positions
  environment(f) <- list2env(list(".pal_use_unique" = function(x, ...) {
    if (identical(substitute(x), quote(at))) stop("performed redundant work")
    .pal_use_unique(x, ...)
  }), parent = environment(f))
  x <- seq.int(3L, 2003L)
  expect_identical(f(x, TRUE), .pal_numeric_positions(x, TRUE))
})

test_that("Keep plain sorted discrete colour names intact", {
  f <- .pal_discrete_levels
  environment(f) <- list2env(list("unname" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("performed redundant work")
    base::"unname"(x, ...)
  }), parent = environment(f))
  x <- sprintf("level%05d", 1:2000)
  expect_identical(f(x), x)
})

test_that("Use direct cumulative positions for uniform alpha stop blocks", {
  f <- .pal_apply
  environment(f) <- list2env(list("-" = function(e1, e2) {
    if (identical(substitute(e1), quote(cumsum(runs)))) stop("performed redundant work")
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  }), parent = environment(f))
  x <- rep("#4C6789", 1600)
  expect_identical(f(x, alpha = 0.5), .pal_apply(x, alpha = 0.5))
})

test_that("Check a single flat palette value without taking two extrema", {
  expect_identical(.pal_constant_positions(7),
                   list(n = 1L, placed = NULL, at = 0, index = NULL))
  expect_identical(.pal_constant_positions(NA_real_)$placed, FALSE)
})

test_that("Inspect incomplete flat palette endpoints before ranging doubles", {
  x <- c(seq(2, 4, length.out = 1200L), Inf)
  p <- .pal_constant_positions(x)
  expect_identical(p$placed, is.finite(x))
  expect_identical(p$at, 0)
})

test_that("Return midpoint or missing placement for scalar numeric colours", {
  expect_identical(.pal_numeric_positions(4L, TRUE),
                   list(n = 1L, placed = NULL, at = 0.5, index = NULL))
  expect_identical(.pal_numeric_positions(NaN, FALSE),
                   list(n = 1L, placed = FALSE, at = numeric(), index = NULL))
})

test_that("Avoid the first numeric range scan when either palette endpoint is nonfinite", {
  x <- c(-Inf, 3, 4, 5, NA_real_)
  p <- .pal_numeric_positions(x, TRUE)
  expect_identical(p$placed, is.finite(x))
  expect_identical(p$at, c(1, 0.5, 0))
})

test_that("Stop the initial palette range scan at a nonfinite minimum", {
  x <- c(-1, NaN, 2, NA, 0)
  p <- .pal_numeric_positions(x, FALSE)
  expect_identical(p$placed, is.finite(x))
  expect_identical(p$at, c(0, 1, 1 / 3))
})

test_that("Use the midpoint directly for a single surviving colour value", {
  x <- c(NA, -Inf, 17, NaN, Inf)
  expect_identical(.pal_numeric_positions(x, TRUE),
                   list(n = 5L, placed = is.finite(x), at = 0.5, index = NULL))
})

test_that("Rule out strict ordering for integer palettes narrower than the sample", {
  x <- rep(c(4L, 6L, 5L), 400L)
  p <- .pal_numeric_positions(x, FALSE)
  expect_identical(p$at, c(0, 1, 0.5))
  expect_identical(p$index, rep(1:3, 400L))
})

test_that("Skip checking runs when a varying palette returns to its first value", {
  x <- rep(c(12, 15, 12), 480L)
  p <- .pal_numeric_positions(x, FALSE)
  expect_identical(p$at, c(0, 1))
  expect_identical(p$index, rep(c(1L, 2L, 1L), 480L))
})

test_that("Bypass duplicate sampling for compact integer palette ranges", {
  x <- rep(c(-80L, 175L, 1L), 400L)
  p <- .pal_numeric_positions(x, TRUE)
  expect_identical(p$at, 1 - c(0, 1, 81 / 255))
  expect_identical(p$index, rep(1:3, 400L))
})

test_that("Assign binary integer palette positions from the first observed key", {
  for (keys in list(c(0L, 1L), c(4L, 3L), c(-2147483646L, -2147483647L))) {
    p <- .pal_numeric_positions(rep(keys, 777L), FALSE)
    expect_identical(p$at, if (keys[1] < keys[2]) c(0, 1) else c(1, 0))
    expect_identical(p$index, rep(1:2, 777L))
  }
})

test_that("Avoid resampling normalized integer keys with unchanged equality groups", {
  x <- c(21L, 18L, 20L, 21L, 19L)
  p <- .pal_numeric_positions(x, TRUE)
  expect_identical(p$at, 1 - (x - 18) / 3)
  expect_null(p$index)
})

test_that("Normalize unit-width numeric colour spans without a division", {
  x <- c(-3, -2.25, -2, -2.5)
  expect_identical(.pal_numeric_positions(x, FALSE)$at, c(0, 0.75, 1, 0.5))
  expect_identical(.pal_numeric_positions(x, TRUE)$at, c(1, 0.25, 0, 0.5))
})

test_that("Read first-seen logical palette keys directly for short vectors", {
  expect_identical(.pal_discrete_levels(c(a = NA, b = FALSE, c = TRUE, d = FALSE)),
                   c("FALSE", "TRUE"))
  expect_identical(.pal_discrete_levels(c(NA, NA)), character())
})

test_that("Use a valid second logical key without a full missingness mask", {
  x <- c(NA, TRUE, rep(c(FALSE, NA, TRUE), 540L))
  expect_identical(.pal_discrete_levels(x), c("TRUE", "FALSE"))
})

test_that("Recognize adjacent opposing logical palette keys before scanning for a change", {
  x <- c(FALSE, TRUE, rep(NA, 1600L), FALSE)
  expect_identical(.pal_discrete_levels(x), c("FALSE", "TRUE"))
})

test_that("Resolve empty and scalar discrete text labels without hashing", {
  expect_identical(.pal_discrete_levels(c(k = "left")), "left")
  expect_identical(.pal_discrete_levels(NA_character_), character())
  expect_identical(.pal_discrete_levels(character()), character())
})

test_that("Skip character order checks for identical palette endpoints", {
  x <- rep(c("c", "a", "b", "c"), 310L)
  expect_identical(.pal_discrete_levels(x), c("c", "a", "b"))
})

test_that("Detect all-missing text levels before probing consecutive palette runs", {
  expect_identical(.pal_discrete_levels(rep(NA_character_, 1500L)), character())
  x <- c(NA_character_, "x", rep(NA_character_, 1100L))
  expect_identical(.pal_discrete_levels(x), "x")
})

test_that("Avoid comparing every text key when a central palette value differs", {
  x <- rep("A", 3000L)
  x[1500L] <- "B"
  expect_identical(.pal_discrete_levels(x), c("A", "B"))
})

test_that("Read a repeated numeric category from its equal extrema", {
  expect_identical(.pal_discrete_levels(rep(4L, 1400L)), "4")
  expect_identical(.pal_discrete_levels(rep(-Inf, 1400L)), "-Inf")
})

test_that("Answer the palette repetition probe directly for long logical vectors", {
  expect_true(.pal_use_unique(rep(c(TRUE, NA, FALSE), 480L)))
  expect_false(.pal_use_unique(rep(c(TRUE, NA, FALSE), 2L)))
})

test_that("Use strict integer order to avoid constructing a unique sample", {
  expect_false(.pal_use_unique(1:8000))
  expect_false(.pal_use_unique(c(2L, 4L, 7L, 8L)))
})

test_that("Use the duplicate threshold to bound the second palette sample", {
  x <- rep(1:700, length.out = 6000L)
  x[round(seq.int(1, length(x), length.out = 1024L))] <- rep(1:640, length.out = 1024L)
  expect_true(.pal_use_unique(x))
})

test_that("Validate constant native colour vectors from their single printable stop", {
  x <- rep("steelblue", 1200L)
  expect_identical(pal_get(x), x)
  expect_identical(pal_get(x, n = 2L), c("steelblue", "steelblue"))
})

test_that("Reuse the first validated palette when references alternate in a list", {
  v <- c("red", "blue")
  out <- pal_get(list(first = v, middle = "white", last = v))
  expect_identical(out, list(first = v, middle = "white", last = v))
})

test_that("Map a single palette directly without initializing an alias lookup", {
  p <- list(scale = c("red", "blue"))
  expect_identical(pal_get(p, x = c(0, 1)), list(scale = c("#FF0000", "#0000FF")))
  expect_identical(pal_get(p, x = c("b", "a")), list(scale = c(b = "red", a = "blue")))
})

test_that("Map a single numeric palette without repeating its uniqueness probe", {
  p <- list(scale = c("#130051", "white", "#CC2233"))
  x <- rep(c(5, 9, NA, -1, Inf), 300L)
  expect_identical(pal_get(p, x = x, alpha = 0.7, reverse = TRUE),
                   list(scale = pal_get(p[[1L]], x = x, alpha = 0.7, reverse = TRUE)))
})

test_that("Reuse the first mapped palette for nonadjacent aliases", {
  p <- c("red", "blue")
  x <- c(1, 2, NA, 0)
  out <- pal_get(list(a = p, b = "black", c = p), x = x, reverse = TRUE)
  expect_identical(out$a, out$c)
  expect_identical(out$a, pal_get(p, x = x, reverse = TRUE))
  expect_identical(out$b, c("#000000", "#000000", NA, "#000000"))
})

test_that("Share storage validation for short aliased palette entries", {
  v <- c(a = "blue", b = "red")
  expect_invisible(.pal_validate_palette(list(A = v, B = v), TRUE))
})

test_that("Avoid stripping names from unnamed palette lists", {
  p <- list(A = c("blue", "#aabbcc"), B = "black")
  expect_invisible(.pal_validate_palette(p, TRUE))
})

test_that("Reuse validated colour vectors across short nonadjacent preview requests", {
  p <- list(A = c(a = "blue", b = "red"), B = "black", C = c(x = "blue", y = "red"))
  expect_invisible(.pal_validate_palette(p, TRUE))
})

test_that("Return an exact preview vector before resolving palette interpolation type", {
  x <- structure(c(low = "red", high = "blue"), type = "seq")
  expect_identical(.pal_resize(x, 2L), x)
})

test_that("Reuse names already present on selected preview colours", {
  x <- c(a = "red", b = "blue", c = "black", d = "white")
  expect_identical(.pal_resize(x, 3L), x[1:3])
  attr(x, "type") <- "seq"
  expect_identical(.pal_resize(x, 2L), structure(c(a = "red", d = "white"), type = "seq"))
})

test_that("Handle a single alpha byte without opacity reductions", {
  expect_identical(.pal_hex("#5588CCAB"), "#5588CCAB")
  expect_identical(.pal_hex("blue"), "#0000FF")
})

test_that("Use a single contrast transform for constant light channels", {
  x <- rep(128 / 255, 2048L)
  expect_identical(.pal_linear_channel(x), ((x + 0.055) / 1.055)^2.4)
})

test_that("Check the central colour before comparing a full ramp to its first stop", {
  cols <- rep("#000000", 256L)
  cols[128L] <- "#FFFFFF"
  at <- c(0, 127 / 255, 1)
  expected <- grDevices::colorRamp(cols)(at)
  expect_identical(.pal_ramp(cols, at, 1),
    grDevices::rgb(expected[, 1L], expected[, 2L], expected[, 3L], maxColorValue = 255))
})

test_that("Reject translucent hexadecimal endpoints before measuring every ramp stop", {
  cols <- c("#00000080", "#00FF00", "#FFFFFF")
  expect_identical(.pal_ramp(cols, c(0, 1), 1), c("#00000080", "#FFFFFFFF"))
})

test_that("Apply opacity to a constant printable colour without constructing runs", {
  x <- rep("#AA3322", 1900L)
  expect_identical(.pal_apply(x, alpha = 0.7), ggplot2::alpha(x, 0.7))
  expect_identical(.pal_apply(x, alpha = 0.9999), ggplot2::alpha(x, 0.9999))
})

test_that("Map two consecutive opacity blocks directly from their distinct stops", {
  skip_if_not("vec_run_sizes" %in% getNamespaceExports("vctrs"))
  x <- rep(c("#112233", "#12345678"), c(1250L, 1500L))
  expect_identical(.pal_apply(x, alpha = 0.45), ggplot2::alpha(x, 0.45))
})

test_that("Skip a full equality scan for nonuniform opacity keys with matching endpoints", {
  x <- rep(c("navy", "red", "gold"), 420L)
  x[length(x)] <- x[1L]
  expect_identical(.pal_apply(x, alpha = 0.22), ggplot2::alpha(x, 0.22))
})

test_that("Build binary palette lookups with one safe integer offset", {
  for (pair in list(c(-2L, -1L), c(0L, -1L), .Machine$integer.max - 0:1)) {
    p <- .pal_numeric_positions(rep(pair, 600L), FALSE)
    expect_identical(p$index, rep(1:2, 600L))
  }
})

test_that("Use an initial complete palette cycle as the integer lookup dictionary", {
  p <- .pal_numeric_positions(rep(-2:2, 300L), FALSE)
  expect_identical(p$index, rep(1:5, 300L))
  expect_identical(p$at, (0:4) / 4)
})

test_that("Look up the second distinct numeric color without a duplicate mask", {
  x <- rep(c(900, -3, 900), 512L)
  p <- .pal_numeric_positions(x, FALSE)
  expect_identical(p$at, c(1, 0))
  expect_identical(p$index, rep(c(1L, 2L, 1L), 512L))
})

test_that("Read the start of each floating point color run without trimming a cumulative vector", {
  p <- .pal_numeric_positions(rep(c(.25, .5, .75), c(500L, 750L, 400L)), TRUE)
  expect_identical(p$at, c(1, .5, 0))
  expect_identical(p$repeats, c(500L, 750L, 400L))
})

test_that("Bypass color position deduplication for two distinct endpoints", {
  p <- .pal_numeric_positions(rep(c(-1e308, 1e308), 700L), TRUE)
  expect_identical(p$at[p$index], rep(c(1, 0), 700L))
})

test_that("Use the first logical color after leading gaps without a negated missing mask", {
  x <- c(rep(NA, 4096L), FALSE, TRUE, NA)
  expect_identical(.pal_discrete_levels(x), c("FALSE", "TRUE"))
})

test_that("Skip monotonicity probes for palette labels with a missing endpoint", {
  x <- c(NA_character_, "green", "amber", "green")
  expect_identical(.pal_discrete_levels(x), c("green", "amber"))
})

test_that("Reuse two distinct text runs directly as discrete color levels", {
  x <- rep(c("second", "first"), each = 700L)
  expect_identical(.pal_discrete_levels(x), c("second", "first"))
})

test_that("Replace literal NA palette entries without a second membership lookup", {
  out <- .pal_apply(c("red", "NA", "blue"), alpha = .5)
  expect_identical(out, ggplot2::alpha(c("red", "#FFFFFF00", "blue"), .5))
})

test_that("Validate a uniform hex palette without repeating the full pattern match", {
  x <- rep("#F0FAFF90", 1500L)
  expect_true(.pal_are_colors(x))
  x[[15L]] <- "#zzzzzz"
  expect_false(.pal_are_colors(x))
})

test_that("Use missing integer endpoints to avoid scanning an incomplete constant palette", {
  x <- c(1:1500, NA_integer_)
  p <- .pal_constant_positions(x)
  expect_identical(p$placed, !is.na(x))
  expect_identical(p$at, 0)
})

test_that("Avoid restoring stop names before returning an unnamed reversed palette", {
  cols <- c(a = "red", b = "blue")
  expect_identical(.pal_apply(cols, reverse = TRUE), c("blue", "red"))
  expect_identical(.pal_apply(cols, x = c("A", "B"), reverse = TRUE), c(A = "blue", B = "red"))
})

test_that("Validate a two-color run palette without hashing its distinct stops", {
  x <- rep(c("blue", "seagreen"), each = 800L)
  expect_true(.pal_are_colors(x))
  expect_false(.pal_are_colors(rep(c("blue", "4"), each = 800L)))
})

test_that("Use sparse opaque indices for mixed-alpha hex string updates", {
  x <- rep("#4080CC80", 1500L)
  x[c(1L, 750L)] <- "#4080CC"
  expect_identical(.pal_hex(x), x)
})

test_that("Reuse the channel minimum to detect uniform high-intensity samples", {
  x <- rep(.8, 2048L)
  expect_identical(.pal_linear_channel(x), ((x + .055) / 1.055)^2.4)
  x[45L] <- .9
  expect_identical(.pal_linear_channel(x), ((x + .055) / 1.055)^2.4)
})

test_that("Reuse bare integer vectors when computing palette positions", {
  expect_identical(.pal_numeric_positions(1:3, FALSE)$at, c(0, .5, 1))
})

test_that("Treat a missing first integer as incomplete in constant palette placement", {
  x <- c(NA_integer_, 1:5)
  expect_identical(.pal_constant_positions(x)$placed, is.finite(x))
})

test_that("Reuse an unnamed finite mask in constant palette placement", {
  x <- c(NA, 2, Inf, 4)
  expect_identical(.pal_constant_positions(x), list(n = 4L, placed = c(FALSE, TRUE, FALSE, TRUE), at = 0, index = NULL))
})

test_that("Avoid a finite mask scan when either end can be placed", {
  expect_identical(.pal_constant_positions(c(1, NA, Inf))$at, 0)
  expect_identical(.pal_constant_positions(numeric())$at, numeric())
})

test_that("Avoid min and max scans for a finite two-point numeric palette", {
  expect_identical(.pal_numeric_positions(c(6L, -1L), TRUE)$at, c(0, 1))
  expect_identical(.pal_numeric_positions(c(2, 2), TRUE)$at, .5)
})

test_that("Use a finite boundary to prove that numeric placement is nonempty", {
  x <- c(NA, -Inf, 5, 8)
  expect_identical(.pal_numeric_positions(x, FALSE)$at, c(0, 1))
})

test_that("Skip strict palette ordering checks when both numeric endpoints coincide", {
  x <- rep(c(.1, .9, .1), 500L)
  p <- .pal_numeric_positions(x, FALSE)
  expect_identical(p$index, rep(c(1L, 2L, 1L), 500L))
})

test_that("Extract repeated decimal palette keys at cumulative run starts", {
  x <- rep(c(5.5, 2.5, -.5), c(700L, 600L, 500L))
  p <- .pal_numeric_positions(x, FALSE)
  expect_identical(p$at, c(1, .5, 0))
  expect_identical(p$repeats, c(700L, 600L, 500L))
})

test_that("Build a reversed binary palette pair directly from the known endpoints", {
  x <- rep(c(0L, -1L), 700L)
  expect_identical(.pal_numeric_positions(x, FALSE)$at, c(1, 0))
})

test_that("Recognize descending initial palette cycles without hashing every row", {
  x <- rep(5:1, 500L)
  p <- .pal_numeric_positions(x, FALSE)
  expect_identical(p$index, rep(1:5, 500L))
  expect_identical(p$at, (4:0) / 4)
})

test_that("Use lookup ids to gather the initial palette keys in one slice", {
  x <- rep(c(4.5, .5, 2.5), 500L)
  p <- .pal_numeric_positions(x, TRUE)
  expect_identical(p$at, c(0, 1, .5))
  expect_identical(p$index, rep(1:3, 500L))
})

test_that("Read a repeated numeric pair without searching for the second id at a known endpoint", {
  x <- rep(c(1L, 1L, 1000L), 400L)
  expect_identical(.pal_numeric_positions(x, FALSE)$at, c(0, 1))
})

test_that("Avoid deduplication for two distinct normalized color runs", {
  x <- rep(c(.25, .75), each = 600L)
  p <- .pal_numeric_positions(x, TRUE)
  expect_identical(p$at, c(1, 0))
  expect_null(p$index)
})

test_that("Use the finite constant position directly for one-color ramps", {
  x <- c(1, NA, 3)
  expect_identical(.pal_apply_positions("red", .pal_constant_positions(x), 1), c("#FF0000", NA, "#FF0000"))
})

test_that("Avoid rescanning a two-stop opaque hex ramp after both stops are validated", {
  x <- c("#010203", "#112233")
  expect_identical(.pal_ramp(x, c(0, 1), 1), x)
})

test_that("Locate the first present logical color without computing a missing mask for a scalar", {
  expect_identical(.pal_discrete_levels(NA), character())
})

test_that("Use the midpoint to confirm a second logical palette level", {
  x <- replace(rep(FALSE, 3000L), 1500L, TRUE)
  expect_identical(.pal_discrete_levels(x), c("FALSE", "TRUE"))
})

test_that("Read a complete pair of discrete color labels without sorting", {
  x <- c(a = "m", b = "e")
  expect_identical(.pal_discrete_levels(x), c("m", "e"))
})

test_that("Avoid creating a missing text mask if the middle color label is present", {
  x <- c(NA, rep("B", 1600L), NA)
  expect_identical(.pal_discrete_levels(x), "B")
})

test_that("Read grouped text keys from the first index of each palette run", {
  x <- rep(c("b", "a", "b"), c(550L, 610L, 500L))
  expect_identical(.pal_discrete_levels(x), c("b", "a"))
})

test_that("Avoid unname for a duplicate-free run dictionary returned by unique", {
  x <- setNames(rep(c("z", "a", "z"), each = 410L), seq_len(1230L))
  expect_identical(.pal_discrete_levels(x), c("z", "a"))
})

test_that("Reuse plain text discrete keys when no names are attached", {
  x <- c("Y", "A", "A", "Z", "Y")
  expect_identical(.pal_discrete_levels(x), c("Y", "A", "Z"))
})

test_that("Skip duplicate label detection for a singleton numeric color level", {
  expect_identical(.pal_discrete_levels(c(2.5, 2.5, NA)), "2.5")
})

test_that("Compare a pair of numeric color labels directly before reporting collisions", {
  expect_identical(.pal_discrete_levels(c(.2, .1, .1)), c("0.2", "0.1"))
  expect_error(.pal_discrete_levels(c(1, 1 + .Machine$double.eps)), "same discrete colour")
})

test_that("Reject descending integer palette probes without hashing distinct values", {
  expect_false(.pal_use_unique(10000:1))
})

test_that("Use compact integer spans to bound distinct colors before deduplication", {
  expect_true(.pal_use_unique(rep(21:30, 120L)))
})

test_that("Exclude strictly increasing double palette samples before building a dictionary", {
  expect_false(.pal_use_unique((1:5000) / 5000))
})

test_that("Return a plain resized character palette without scanning empty attributes", {
  x <- c("navy", "#00FF00")
  expect_identical(.pal_resize(x, 2L), x)
})

test_that("Validate a single named palette without a vectorized list traversal", {
  expect_invisible(.pal_validate_palette(list(group = c("red", "blue")), TRUE))
  expect_error(.pal_validate_palette(list(group = NA_character_), TRUE), "non-missing")
})

test_that("Avoid checking a previously validated palette twice in short lists", {
  x <- list(one = c("blue", "red"), two = "white", three = "white")
  expect_invisible(.pal_validate_palette(x, TRUE))
})
