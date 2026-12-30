test_that("sparklines diagnose selectors and ambiguous source names", {
  d <- data.frame(x = 1:3)
  for (bad in list(1, NA_character_, matrix("x")))
    expect_error(pr_spark(d, vars = bad), "vars")
  d <- data.frame(x = 1:3, x = 4:6, check.names = FALSE)
  expect_error(pr_spark(d, vars = "x"), "unique.*column names")
  d$y <- 7:9
  expect_length(utils::capture.output(pr_spark(d, vars = "y")), 1L)
})

test_that("class headers reject malformed labels before evaluating summaries", {
  for (bad in list(NULL, NA_character_, c("a", "b"), matrix("a"), 1))
    expect_error(pr_head(bad, stop("summary evaluated")), "class")
})

test_that("pr_head() prints a class chip and a grey summary line", {
  withr::local_options(cli.num_colors = 256)
  out <- utils::capture.output(
    line <- pr_head("sens_res", 'method = "cox"', NULL, NA, "", "n = 12")
  )
  expect_identical(cli::ansi_strip(out), ' sens_res  method = "cox" \u00b7 n = 12')
  expect_identical(out, as.character(line))
  expect_match(out, "\033[44m", fixed = TRUE)
  expect_match(out, "\033[90m", fixed = TRUE)

  expect_identical(cli::ansi_strip(utils::capture.output(pr_head("eff_res"))), " eff_res ")
  hex <- utils::capture.output(pr_head("x", bg = "#5F5FAF"))
  expect_match(hex, "\033[48;5;104m", fixed = TRUE)
})

test_that("pr_kv() aligns grey keys by display width and drops NULL values", {
  withr::local_options(cli.num_colors = 256)
  fit <- stats::lm(dist ~ speed, data = datasets::cars)
  x <- list(treat = "Surgery", time = NULL, conf_level = 0.95,
            levels = c("I", "II"), "\u5206\u7ec4" = "Stage", fit = fit)
  out <- utils::capture.output(lines <- pr_kv(x))

  expect_identical(cli::ansi_strip(out), c(
    "  treat       Surgery",
    "  conf_level  0.95",
    "  levels      I, II",
    paste0("  \u5206\u7ec4", strrep(" ", 8L), "Stage"),
    "  fit         <lm>"
  ))
  expect_identical(out, as.character(lines))
  expect_match(out[1], "\033[90m", fixed = TRUE)

  expect_error(pr_kv(list(1, a = 2)), "must be named")
  expect_identical(utils::capture.output(pr_kv(list(a = NULL))), character())
})

test_that("section titles reject non-scalar text before writing a rule", {
  for (bad in list(NULL, NA_character_, c("a", "b"), matrix("a"), 1))
    expect_error(pr_section(bad), "title")
  expect_length(utils::capture.output(pr_section("", width = 20)), 1L)
})

test_that("pr_section() prints a grey rule with a bold title", {
  withr::local_options(cli.num_colors = 256, cli.unicode = TRUE)
  out <- utils::capture.output(pr_section("Effect ranges", width = 40))
  plain <- cli::ansi_strip(out)
  expect_identical(cli::ansi_nchar(plain, type = "width"), 40L)
  expect_identical(gsub(cli::symbol$line, "-", plain, fixed = TRUE),
                   paste0("-- Effect ranges ", strrep("-", 23L)))
  expect_match(out, "\033[1m", fixed = TRUE)
  expect_match(out, "\033[90m", fixed = TRUE)

  withr::local_options(cli.width = 200)
  wide <- cli::ansi_strip(utils::capture.output(pr_section("x")))
  expect_identical(cli::ansi_nchar(wide, type = "width"), 80L)
})

test_that("pr_note() prints a grey note with cli markup and caller values", {
  withr::local_options(cli.num_colors = 256)
  k <- 3
  out <- utils::capture.output(pr_note("Next: {.code plt_sens(res)} for {k} panel{?s}"))
  expect_identical(cli::ansi_strip(out), "# Next: `plt_sens(res)` for 3 panels")
  expect_match(out, "\033[90m", fixed = TRUE)
  expect_match(out, "\033[3m", fixed = TRUE)

  withr::local_options(cli.hyperlink = TRUE, cli.hyperlink_run = TRUE)
  link <- utils::capture.output(pr_note("Run {.run RegR::plt_eff(res)}"))
  expect_match(link, "x-r-run:RegR::plt_eff(res)", fixed = TRUE)
})

test_that("badge inputs reject dimensions without changing vector recycling", {
  withr::local_options(cli.num_colors = 1)
  expect_error(pr_badge(matrix("key"), "value"), "key")
  expect_error(pr_badge("key", matrix("value")), "value")
  expect_identical(pr_badge("key", c("a", "b")), c("[key: a]", "[key: b]"))
})

test_that("pr_badge() returns two-part badges without printing", {
  withr::local_options(cli.num_colors = 256)
  expect_silent(b <- pr_badge(c("model", "n"), c("cox", "2,314")))
  expect_identical(cli::ansi_strip(b), c(" model  cox ", " n  2,314 "))
  expect_match(b[1], "\033[44m", fixed = TRUE)

  ph <- pr_badge("PH", "violated", bg = "red")
  expect_match(ph, "\033[41m", fixed = TRUE)
  expect_identical(cli::ansi_strip(pr_badge("events", 412)), " events  412 ")
  expect_error(pr_badge(c("a", "b", "c"), c("x", "y")), "same length")
})

test_that("table alignment is checked before converting cells", {
  testthat::with_mocked_bindings({
    for (bad in list("diagonal", matrix("left"), character(), NA_character_, 1))
      expect_error(pr_table(data.frame(x = 1:3), align = bad), "align")
  }, ._pr_restore = function(x) stop("cell conversion evaluated"), .package = "UtilsR")
  expect_type(utils::capture.output(pr_table(data.frame(x = 1:3), align = "r")), "character")
})

test_that("pr_table() aligns by display width and colours P values", {
  withr::local_options(cli.num_colors = 256, cli.unicode = TRUE)
  df <- data.frame(Variable = c("Age >= 55", "Male", "\u591a\u7076"),
                   HR = c(1.853, 1.25, NA), n = c(412, 87, 5),
                   P = c(0.0003, 0.012, 0.21))
  out <- utils::capture.output(lines <- pr_table(df, p_col = "P", highlight = 1))
  expect_identical(out, as.character(lines))
  expect_identical(cli::ansi_strip(out), c(
    "  Variable     HR    n       P",
    paste0("  ", strrep(cli::symbol$line, 28L)),
    "  Age >= 55  1.85  412  <0.001",
    "  Male       1.25   87   0.012",
    paste0("  \u591a\u7076", strrep(" ", 9L), "NA    5   0.210")
  ))
  expect_match(out[1], "\033[1m", fixed = TRUE)
  expect_match(out[3], "\033[48;5;229m", fixed = TRUE)
  expect_false(grepl("\033[31m", out[3], fixed = TRUE))
  expect_match(out[4], "\033[31m0.012", fixed = TRUE)
  expect_match(out[5], "\033[90m0.210", fixed = TRUE)
  expect_match(out[5], "\033[90mNA", fixed = TRUE)

  chr <- utils::capture.output(pr_table(data.frame(P = c("<0.001", "0.30")),
                                        p_col = "P"))
  expect_match(chr[3], "\033[1m", fixed = TRUE)
  expect_match(chr[3], "\033[31m", fixed = TRUE)
  expect_match(chr[4], "\033[90m", fixed = TRUE)

  logical_hl <- utils::capture.output(pr_table(df[1:2, ], highlight = c(FALSE, TRUE)))
  expect_match(logical_hl[4], "\033[48;5;229m", fixed = TRUE)
  expect_length(utils::capture.output(pr_table(df[0, ])), 2L)

  expect_error(pr_table(df, p_col = "p_value"), "p_value")
  expect_error(pr_table(as.list(df)), "data frame")
})

# pr_tree() pads sibling names into a column; most tests read one space
squish <- function(x) gsub("(?<=\\S) {2,}(?=\\S)", " ", x, perl = TRUE)

test_that("pr_tree() shows the structure of a nested result list", {
  withr::local_options(cli.num_colors = 256)
  res <- structure(
    list(
      Overall = list(table = data.frame(a = 1:3, b = 4:6),
                     plot = structure(list(), class = c("gg", "ggplot"))),
      method = "cox",
      p = c(0.1, 0.2)
    ),
    class = c("eff_res", "list"), analysis = list(n = 10)
  )
  out <- utils::capture.output(lines <- pr_tree(res))
  expect_identical(out, as.character(lines))
  # drop the tree glyphs below the root, which depend on Unicode support
  plain <- cli::ansi_strip(out)
  plain[-1] <- squish(sub("^[^A-Za-z]*", "", plain[-1]))
  expect_identical(plain, c(
    " eff_res  <list 3>",
    "Overall <list 2>",
    "table <data.frame 3 x 2> a, b",
    "plot <gg>",
    "method <chr> \"cox\"",
    "p <dbl 2> 0.1, 0.2",
    "attr analysis <list 1> n = 10"
  ))
  expect_match(out[1], "\033[44m", fixed = TRUE)
  expect_match(out[7], "\033[36mattr", fixed = TRUE)
  # values in the text colour and NA in red, types grey, branches bold
  coloured <- utils::capture.output(pr_tree(list(p = c(0.1, NA), sub = list(a = 1))))
  expect_match(coloured[2], "\033[90m<dbl 2>\033[39m 0.1", fixed = TRUE)
  expect_match(coloured[2], "\033[31mNA\033[39m", fixed = TRUE)
  expect_match(coloured[3], "\033[1msub\033[22m", fixed = TRUE)

  expect_length(utils::capture.output(pr_tree(res, attrs = FALSE)), 6L)
  deep <- list(a = list(b = list(c = list(d = 1))))
  deep_out <- cli::ansi_strip(utils::capture.output(pr_tree(deep, max_depth = 2)))
  expect_identical(sub("^[^A-Za-z]*", "", deep_out[-1]),
                   c("a <list 1>", "b <list 1> c"))
  expect_identical(deep_out[1], "<list 1>")
  # the class chip is for a classed list; other roots do not repeat the class
  expect_identical(cli::ansi_strip(utils::capture.output(pr_tree(1:3))), "<int 3> 1, 2, 3")
  many <- cli::ansi_strip(utils::capture.output(pr_tree(as.list(1:30), max_items = 5)))
  expect_length(many, 7L)
  expect_match(many[7], "25 more", fixed = TRUE)
  # named elements left out are named, as far as the line goes
  named <- cli::ansi_strip(utils::capture.output(
    pr_tree(stats::setNames(as.list(1:30), paste0("e", 1:30)), max_items = 5)))
  expect_match(named[7], paste(cli::symbol$ellipsis, "25 more: e6, e7, e8, "), fixed = TRUE)
  # sibling names are padded into a column, up to 18 characters
  withr::local_options(cli.num_colors = 1, cli.unicode = TRUE)
  aligned <- utils::capture.output(pr_tree(list(n = 1, outcome = "DSS")))
  expect_identical(aligned[2:3], c(paste0("\u251c\u2500n", strrep(" ", 7), "<dbl> 1"),
                                   "\u2514\u2500outcome <chr> \"DSS\""))
  capped <- utils::capture.output(pr_tree(list(n = 1, a_long_component_name_of_30_chr = 2)))
  expect_identical(capped[2], paste0("\u251c\u2500n", strrep(" ", 18), "<dbl> 1"))
})

test_that("boxed border labels diagnose non-scalar text and keep empty bodies lazy", {
  for (arg in c("header", "footer")) for (bad in list(c("a", "b"), matrix("a"), character(), 1)) {
    args <- list(x = "body")
    args[[arg]] <- bad
    expect_error(do.call("pr_box", args), arg)
  }
  expect_output(pr_box(list(), header = stop("unused")), NA)
  expect_output(pr_box("body", header = NA_character_), "NA")
})

test_that("pr_box() frames key-value lines under a header and footer", {
  withr::local_options(cli.num_colors = 256, cli.unicode = TRUE)
  x <- list(Outcome = "Surv(time, DSS)", N = "2,314", time = NULL)
  out <- utils::capture.output(lines <- pr_box(x, header = "Cox model", footer = "adjusted"))
  expect_identical(out, as.character(lines))
  plain <- cli::ansi_strip(out)
  expect_length(plain, 4L)
  expect_match(plain[1], "Cox model", fixed = TRUE)
  expect_false(grepl("  Cox model", plain[1], fixed = TRUE))
  expect_false(grepl("  adjusted", plain[4], fixed = TRUE))
  expect_match(plain[2], "Outcome  Surv(time, DSS)", fixed = TRUE)
  expect_match(plain[3], "N        2,314", fixed = TRUE)
  expect_match(plain[4], "adjusted", fixed = TRUE)
  expect_length(unique(cli::ansi_nchar(plain, type = "width")), 1L)
  expect_match(out[2], "\033[36m", fixed = TRUE)

  plain2 <- cli::ansi_strip(utils::capture.output(pr_box(c("line one", "line two"))))
  expect_length(plain2, 4L)
  expect_match(plain2[2], "line one", fixed = TRUE)
})

test_that("pr_box() prints nothing when there is nothing to frame", {
  expect_identical(utils::capture.output(pr_box(list())), character())
  expect_identical(utils::capture.output(pr_box(list(a = NULL), header = "Model")),
                   character())
  expect_identical(utils::capture.output(pr_box(character())), character())
})

test_that("pr_spark() prints one distribution line per column", {
  withr::local_options(cli.num_colors = 256, cli.unicode = TRUE)
  df <- data.frame(age = c(40, 50, 50, 60, 60, 60, 70, NA),
                   sex = factor(c("M", "F", "M", "M", "F", "M", "M", "F")))
  df$id <- I(as.list(1:8))
  out <- utils::capture.output(lines <- pr_spark(df, bins = 4))
  expect_identical(out, as.character(lines))
  plain <- cli::ansi_strip(out)
  expect_length(plain, 3L)
  n_bars <- function(x) lengths(regmatches(x, gregexpr("[\u2581-\u2588]", x)))

  expect_match(plain[1], "^  age ", perl = TRUE)
  expect_identical(n_bars(plain[1]), 4L)
  for (s in c("mean 55.7", "sd 9.76", "NA 12.5%")) expect_match(plain[1], s, fixed = TRUE)
  expect_match(out[1], "\033[36m", fixed = TRUE)

  expect_identical(n_bars(plain[2]), 2L)
  expect_match(plain[2], "2 levels \u00b7 top M (62.5%)", fixed = TRUE)
  expect_match(plain[2], "NA 0.0%", fixed = TRUE)
  expect_match(plain[3], "<AsIs>", fixed = TRUE)

  expect_length(utils::capture.output(pr_spark(df, vars = "sex")), 1L)
  even <- cli::ansi_strip(utils::capture.output(pr_spark(data.frame(x = c(2, 4, 6)))))
  expect_match(even, "mean 4.00  sd 2.00", fixed = TRUE)
  expect_error(pr_spark(df, vars = "stage"), "stage")
})

test_that("print helpers write no ANSI codes when stdout shows no colour", {
  # stdout redirected to a file while stderr, cli's default stream, is a
  # terminal: styles use colour, stdout itself does not
  testthat::local_mocked_bindings(
    num_ansi_colors = function(stream = "auto") if (identical(stream, "auto")) 256L else 1L,
    .package = "cli"
  )
  out <- utils::capture.output(lines <- pr_section("Effect ranges", width = 30))
  expect_false(any(grepl("\033[", out, fixed = TRUE)))
  expect_identical(out, as.character(lines))
  expect_false(any(grepl("\033[", utils::capture.output(pr_kv(list(a = 1))),
                         fixed = TRUE)))
})

test_that("pr_note() prints text cli cannot parse as written", {
  out <- cli::ansi_strip(utils::capture.output(pr_note("Groups: ", "levels {I, II}")))
  expect_identical(out, "# Groups: levels {I, II}")
})

test_that("print helpers stay readable without colour", {
  withr::local_options(cli.num_colors = 1)
  expect_identical(utils::capture.output(pr_head("eff_res", "2 effect tables")),
                   "<eff_res> 2 effect tables")
  expect_identical(pr_badge(c("model", "PH"), c("cox", "violated")),
                   c("[model: cox]", "[PH: violated]"))
  out <- utils::capture.output(pr_table(
    data.frame(term = c("a", "b", NA), P = c(0.0001, 0.004, 0.3)),
    p_col = "P", highlight = 1))
  expect_match(out[3], "^> a +<0\\.001\\*\\*\\*$")
  expect_match(out[4], "^  b +0\\.004\\*\\*$")
  expect_match(out[5], "^  <NA> +0\\.300$")
  expect_match(utils::capture.output(pr_tree(list(a = 1)))[1], "^<list 1>$")
})

test_that("pr_spark() counts an identifier column instead of tabulating it", {
  withr::local_options(cli.num_colors = 1)
  ids <- data.frame(id = c(sprintf("P%03d", 1:50), NA), grp = rep(c("a", "b"), length.out = 51))
  out <- utils::capture.output(pr_spark(ids))
  expect_match(out[1], "50 unique values", fixed = TRUE)
  expect_match(out[1], "NA 2.0%", fixed = TRUE)
  expect_false(grepl("levels", out[1]))
  # a few distinct values still show their levels
  few <- utils::capture.output(pr_spark(data.frame(x = c("a", "b", "c"))))
  expect_match(few, "3 levels", fixed = TRUE)
})

test_that("pr_spark() names an empty-string level", {
  out <- cli::ansi_strip(utils::capture.output(
    pr_spark(data.frame(site = c("", "", "head", "tail")))))
  expect_match(out, 'top "" (50.0%)', fixed = TRUE)
})

test_that("pr_table() fits the line width and caps the rows", {
  withr::local_options(cli.num_colors = 1)
  wide <- as.data.frame(matrix(1:30 + 0.5, 3))
  names(wide) <- paste0("column_", 1:10)
  wide$P <- c(0.01, 0.2, 0.5)
  out <- utils::capture.output(pr_table(wide, p_col = "P", width = 50))
  expect_true(all(cli::ansi_nchar(out, type = "width") <= 50))
  # the first and the P-value columns stay, the rest drop from the right
  expect_match(out[1], "^  column_1  column_2 .* +P$")
  expect_match(paste(out, collapse = " "), "more columns: column_[0-9]")

  rows <- utils::capture.output(pr_table(data.frame(i = 1:30), n = 5))
  expect_length(rows, 8L)
  expect_match(rows[8], "^  # .* 25 more rows$")
  expect_length(utils::capture.output(pr_table(data.frame(i = 1:30), n = NULL)), 32L)
})

test_that("pr_table() shows a P value just under a cut-off with the decimals it needs", {
  withr::local_options(cli.num_colors = 1)
  out <- utils::capture.output(pr_table(data.frame(
    P = c(0.0499, 0.05, 0.00999, 0.01, 0.04999, 0.21)), p_col = "P"))
  expect_identical(trimws(out[3:8]), c("0.0499*", "0.050", "0.00999**", "0.010*",
                                       "0.04999*", "0.210"))
})

test_that("pr_table(rownames = TRUE) shows the row names as the first column", {
  withr::local_options(cli.num_colors = 1)
  m <- matrix(c(1.85, 1.25, 0.0003, 0.012), 2,
              dimnames = list(c("Age >= 55", "Male"), c("HR", "P")))
  out <- sub(" +$", "", utils::capture.output(
    pr_table(as.data.frame(m), p_col = "P", rownames = TRUE)))
  expect_match(out[1], "^ +HR +P$")
  expect_match(out[3], "^  Age >= 55  1\\.85 +<0\\.001\\*\\*\\*$")
  expect_match(out[4], "^  Male +1\\.25 +0\\.012\\*$")
  # off by default: rbind() of a named list leaves row names such as "cox.1"
  expect_false(any(grepl("Age", utils::capture.output(pr_table(as.data.frame(m))))))
})

test_that("pr_table() cuts a first column too wide for the line", {
  withr::local_options(cli.num_colors = 1, cli.unicode = TRUE)
  long <- data.frame(Variable = strrep("Very long covariate label ", 3), HR = 1.2,
                     P = 0.03)
  out <- utils::capture.output(pr_table(long, p_col = "P", width = 40))
  expect_true(all(cli::ansi_nchar(out, type = "width") <= 40))
  expect_match(out[3], "\u2026  0\\.030\\*$")
  expect_match(out[length(out)], "1 more column: HR", fixed = TRUE)
})

test_that("pr_table() keeps a first column that fits whole without Unicode", {
  # cli::ansi_strtrim() returns its "..." cut to the width, even for a string
  # that fits, when the width is narrower than the ellipsis
  withr::local_options(cli.num_colors = 1, cli.unicode = FALSE)
  out <- utils::capture.output(pr_table(data.frame(g = c("A", "BC"), n = 1:2)))
  expect_identical(sub(" +$", "", out[3:4]), c("  A   1", "  BC  2"))
})

test_that("pr_spark() summarizes classed numbers as plain numbers", {
  skip_if_not_installed("bit64")
  withr::local_options(cli.num_colors = 1)
  data <- data.frame(id = 1:12)
  data$big <- bit64::as.integer64(seq(10, 120, by = 10))
  out <- utils::capture.output(pr_spark(data, "big"))
  expect_match(out, "mean 65.0  sd 36.1", fixed = TRUE)
  expect_lt(nchar(out), 60L)
})

test_that("pr_table() describes the cells of a list column", {
  withr::local_options(cli.num_colors = 1)
  df <- data.frame(term = c("a", "b"))
  df$ci <- list(c(1.1, 2.2), 3:5)
  out <- sub(" +$", "", utils::capture.output(pr_table(df)))
  expect_match(out[3], "^  a +<dbl 2> 1\\.1, 2\\.2$")
  expect_match(out[4], "^  b +<int 3> 3, 4, 5$")
})

test_that("pr_table() gives tiny values enough decimals", {
  withr::local_options(cli.num_colors = 1)
  out <- utils::capture.output(pr_table(data.frame(beta = c(0.0003, -1.234),
                                                   hr = c(1.5, 2.25))))
  expect_identical(trimws(out[3]), "0.00030  1.50")
  expect_identical(trimws(out[4]), "-1.23400  2.25")
})

test_that("pr_tree validates its attribute switch before inspecting objects", {
  for (bad in list(NULL, NA, 1, c(TRUE, FALSE), matrix(TRUE))) {
    expect_error(pr_tree(stop("object evaluated"), attrs = bad), "attrs")
  }
})

test_that("pr_table validates row-name and P-column controls before empty returns", {
  for (bad in list(NULL, NA, 1, c(TRUE, FALSE), matrix(TRUE))) {
    expect_error(pr_table(data.frame(), rownames = bad), "rownames")
  }
  for (bad in list(NA_character_, matrix("P"), list("P"), 1)) {
    expect_error(pr_table(data.frame(P = .05), p_col = bad), "p_col")
  }
})

test_that("pr_kv() and pr_box() wrap long values under the value column", {
  withr::local_options(cli.num_colors = 1, cli.width = 40)
  fml <- paste("y ~", paste0("x", 1:12, collapse = " + "))
  out <- utils::capture.output(pr_kv(list(formula = fml, note = "one\ntwo",
                                          lv = paste0("L", 1:25))))
  expect_true(all(cli::ansi_nchar(out, type = "width") <= 40))
  expect_match(out[1], "^  formula  y ~ x1 ")
  expect_match(out[2], "^           x[0-9]")
  expect_true(any(out == "  note     one"))
  expect_true(any(out == "           two"))
  expect_true(any(grepl("L20, ", out, fixed = TRUE)))
  expect_false(any(grepl("L21", out, fixed = TRUE)))
  expect_true(any(grepl("(25)", out, fixed = TRUE)))

  box <- utils::capture.output(pr_box(list(formula = fml), header = "Model"))
  expect_true(all(cli::ansi_nchar(box, type = "width") <= 40))
  expect_gt(length(box), 3L)
})

test_that("pr_note() starts a new line at each newline", {
  withr::local_options(cli.num_colors = 1)
  k <- 2
  expect_identical(utils::capture.output(pr_note("first {k}\nsecond")),
                   c("# first 2", "# second"))
  expect_identical(utils::capture.output(pr_note("a {I}\nb")), c("# a {I}", "# b"))
})

test_that("pr_note() wraps long notes with a # on every line", {
  withr::local_options(cli.num_colors = 1, cli.width = 40)
  note <- paste(rep("A long caveat about the estimand.", 4), collapse = " ")
  out <- utils::capture.output(pr_note(note))
  expect_gt(length(out), 1L)
  expect_true(all(cli::ansi_nchar(out, type = "width") <= 40))
  expect_true(all(startsWith(out, "# ")))
})

test_that("pr_head() and pr_section() trim long text with an ellipsis", {
  withr::local_options(cli.num_colors = 1, cli.width = 40, cli.unicode = TRUE)
  h <- utils::capture.output(pr_head("get_inter_abs", strrep("abc ", 20)))
  expect_lte(cli::ansi_nchar(h, type = "width"), 40L)
  expect_match(h, "\u2026$")
  s <- utils::capture.output(pr_section(strrep("long title ", 10), width = 40))
  expect_identical(cli::ansi_nchar(s, type = "width"), 40L)
  expect_match(s, "\u2026 \u2500+$")
})

test_that("pr_kv() describes object values by type and size", {
  withr::local_options(cli.num_colors = 1)
  out <- utils::capture.output(pr_kv(list(data = head(datasets::mtcars),
                                          grid = list(a = 1, b = 2))))
  expect_identical(out, c("  data  <data.frame 6 x 11>", "  grid  <list 2>"))
})

test_that("pr_kv() and pr_head() show numbers, factors and dates as print() does", {
  withr::local_options(cli.num_colors = 1, digits = 7)
  out <- utils::capture.output(pr_kv(list(alpha = 1/3, hr = exp(0.6), n = 2314L,
                                          conf = 0.95)))
  expect_identical(out, c("  alpha  0.3333333", "  hr     1.822119", "  n      2314",
                          "  conf   0.95"))
  head <- utils::capture.output(pr_head("x_res", 1/3, factor("cox"),
                                        as.Date("2026-10-25")))
  expect_identical(head, "<x_res> 0.3333333 \u00b7 cox \u00b7 2026-10-25")
})

test_that("pr_tree() previews vectors, marks collapsed nodes and caps lines", {
  withr::local_options(cli.num_colors = 1, cli.unicode = TRUE)
  x <- list(terms = c("Age", "Sex", "Stage"), p = c(0.1, 0.25),
            deep = list(a = list(b = 1)))
  out <- squish(utils::capture.output(pr_tree(x, max_depth = 1)))
  expect_true(any(grepl('terms <chr 3> "Age", "Sex", "Stage"$', out)))
  expect_true(any(grepl("p <dbl 2> 0.1, 0.25$", out)))
  expect_true(any(grepl("deep <list 1> a$", out)))
  # a closed list previews its names and single values; unnamed, an ellipsis
  closed <- squish(utils::capture.output(pr_tree(structure(
    list(inter = list(RERI = 0.42, S = NA, ci = c(1, 2)), u = list(1, 2)),
    analysis = list(n = 1000L, outcome = "DSS")), max_depth = 1)))
  expect_true(any(grepl("inter <list 3> RERI = 0.42, S = NA, ci$", closed)))
  expect_true(any(grepl("u <list 2> \u2026$", closed)))
  expect_true(any(grepl('attr analysis <list 2> n = 1000, outcome = "DSS"$', closed)))
  # a line that still overflows a narrow console ends in an ellipsis
  narrow <- withr::with_options(list(width = 30, cli.width = 30), utils::capture.output(
    pr_tree(list(tab = structure(data.frame(term = "Age", HR = 1.8), model_info = "Cox")))))
  expect_true(all(cli::ansi_nchar(narrow, type = "width") <= 30))
  expect_match(narrow[2], "\u2026$")
  # a cut vector ends in an ellipsis, also when its first values fit the line
  cut <- withr::with_options(list(width = 100, cli.width = 100),
                             utils::capture.output(pr_tree(list(ids = 1:100))))
  expect_match(cut[2], "ids <int 100> 1, 2, 3, .*\u2026$")
  # a closed node names the attributes it carries beyond its type's own
  tagged <- list(tab = structure(data.frame(a = 1), model_info = "x"),
                 sex = structure(factor("M"), label = "Sex"),
                 when = as.POSIXct("2026-10-25", tz = "UTC"))
  tags <- squish(utils::capture.output(pr_tree(tagged)))
  expect_true(any(grepl("tab <data.frame 1 x 1> a \\[attr: model_info\\]$", tags)))
  expect_true(any(grepl("sex <fct, 1 level> M \\[attr: label\\]$", tags)))
  expect_false(any(grepl("[attr:", tags[grepl("when", tags)], fixed = TRUE)))
  expect_false(any(grepl("[attr:", utils::capture.output(pr_tree(tagged, attrs = FALSE)),
                         fixed = TRUE)))
  # a matrix names its element type, a function its arguments
  kinds <- squish(utils::capture.output(pr_tree(list(
    m = matrix(1:6, 2), tab = table(c("a", "b")), f = function(data, formula, ...) NULL,
    g = function(a, b, c, d, e) NULL, s = sum))))
  expect_true(any(grepl("m <int matrix 2 x 3>$", kinds)))
  expect_true(any(grepl("tab <int table 2>$", kinds)))
  expect_true(any(endsWith(kinds, "f <fn(data, formula, ...)>")))
  expect_true(any(endsWith(kinds, "g <fn(a, b, c, d, \u2026)>")))
  expect_true(any(endsWith(kinds, "s <fn(..., na.rm)>")))
  # whole numbers as they are, decimals to three digits past the integer part
  nums <- squish(utils::capture.output(pr_tree(list(n = 123456L, x = 1234.5678,
                                                     small = 0.0000123))))
  expect_true(any(grepl("n <int> 123456$", nums)))
  expect_true(any(grepl("x <dbl> 1235$", nums)))
  expect_true(any(grepl("small <dbl> 1.23e-05$", nums)))
  # classed vectors are named as vctrs names them
  typed <- squish(utils::capture.output(pr_tree(list(
    gap = as.difftime(c(1, 2), units = "days"),
    sex = labelled::labelled(c(1, 2), c(Male = 1, Female = 2)),
    when = as.POSIXlt("2026-10-25 12:00:00", tz = "UTC"),
    grade = factor("high", levels = c("low", "high"), ordered = TRUE)))))
  expect_true(any(grepl("gap <drtn 2> 1 days, 2 days$", typed)))
  expect_true(any(grepl("sex <dbl\\+lbl 2> ", typed)))
  expect_true(any(grepl("when <dttm> 2026-10-25 12:00:00$", typed)))
  expect_true(any(grepl("grade <ord, 2 levels> ", typed)))
  # names, value labels and formulas in the preview; factor levels unquoted
  shown <- squish(utils::capture.output(pr_tree(list(
    n = c(train = 800L, test = 200L),
    sex = labelled::labelled(c(1, 2), c(Male = 1, Female = 2)),
    grade = factor(c("low", NA)),
    model = Surv(time, DSS) ~ Age + Sex, call = quote(f(x)), var = quote(Age)))))
  expect_true(any(grepl("n <int 2> train = 800, test = 200$", shown)))
  expect_true(any(grepl("sex <dbl\\+lbl 2> 1 \\[Male\\], 2 \\[Female\\]$", shown)))
  expect_true(any(grepl("grade <fct 2, 1 level> low, NA$", shown)))
  expect_true(any(grepl("model <formula> Surv\\(time, DSS\\) ~ Age \\+ Sex$", shown)))
  expect_true(any(grepl("call <call> f\\(x\\)$", shown)))
  expect_true(any(grepl("var <sym> Age$", shown)))
  # the preview fills the line up to the console width; sizes get a thousands mark
  wide <- withr::with_options(list(width = 50, cli.width = 50), utils::capture.output(
    pr_tree(list(words = paste("word", 1:30), big = 1:1e6,
                 df = data.frame(a = seq_len(12345))))))
  expect_true(all(cli::ansi_nchar(wide, type = "width") <= 50))
  expect_match(squish(wide[2]), 'words <chr 30> "word 1", .*\u2026$')
  expect_true(any(grepl("big <int 1,000,000> 1, 2, 3", squish(wide))))
  expect_true(any(grepl("df <data.frame 12,345 x 1>", squish(wide))))
  # a data frame left closed lists its columns; pr_kv() keeps to the size
  cols <- utils::capture.output(pr_tree(list(tab = data.frame(term = "Age", HR = 1.8, p = 0.01))))
  expect_true(any(grepl("tab <data.frame 1 x 3> term, HR, p$", cols)))
  big <- utils::capture.output(pr_tree(rep(list(as.list(1:20)), 20), max_lines = 30))
  expect_length(big, 31L)
  expect_match(big[31], "more lines")

  # the lines kept at max_lines are those of the full tree, branch glyphs
  # included: the last kept line still shows siblings below it
  x <- rep(list(as.list(1:5)), 4)
  full <- utils::capture.output(pr_tree(x))
  cut  <- utils::capture.output(pr_tree(x, max_lines = 9))
  expect_identical(cut[1:9], full[1:9])
  expect_identical(cut[10], "# … 16 more lines (max_lines = 9)")
})

test_that("pr_tree() opens the object it is given", {
  withr::local_options(cli.num_colors = 1, cli.unicode = TRUE)
  fit <- lm(mpg ~ wt, mtcars)
  out <- squish(utils::capture.output(pr_tree(fit, max_depth = 1)))
  expect_identical(out[1], "<lm> <list 12>")
  expect_true(any(grepl("coefficients <dbl 2> \\(Intercept\\) = 37.3, wt = -5.34$", out)))
  df <- utils::capture.output(pr_tree(data.frame(age = c(40L, 50L), sex = c("F", "M"))))
  expect_identical(df, c("<data.frame 2 x 2>", "\u251c\u2500age <int 2> 40, 50",
                         "\u2514\u2500sex <chr 2> \"F\", \"M\""))
  gen <- methods::setClass("PrTreeRes", representation(table = "data.frame", n = "numeric"),
                           where = new.env())
  s4 <- squish(utils::capture.output(pr_tree(gen(table = data.frame(a = 1:2), n = 10))))
  expect_identical(s4[1], "<PrTreeRes> <S4 2>")
  expect_true(any(grepl("@table <data.frame 2 x 1>", s4, fixed = TRUE)))
  expect_true(any(grepl("@n <dbl> 10$", s4)))
  # inside a list, a model fit stays closed
  inner <- utils::capture.output(pr_tree(list(fit = fit)))
  expect_identical(sub("^[^A-Za-z]*", "", inner[2]), "fit <lm>")
})

test_that("pr_tree() keeps rendered objects closed and names R6 objects", {
  withr::local_options(cli.num_colors = 1, cli.unicode = TRUE)
  # a gt table, a RegR page and an htmltools tag list are lists underneath
  gt <- structure(list(`_data` = data.frame(a = 1:2), `_boxhead` = list()),
                  class = c("gt_tbl", "list"))
  page <- structure(list(list(), NULL), class = c("fmt_page", "list"))
  tags <- structure(list(list()), class = c("shiny.tag.list", "list"))
  learner <- structure(new.env(), class = c("LearnerSurvRanger", "Learner", "R6"))
  out <- utils::capture.output(pr_tree(list(gt = gt, view = page, tags = tags,
                                           learner = learner, env = new.env())))
  out <- squish(sub("^[^A-Za-z]*", "", out[-1]))
  expect_identical(out, c("gt <gt_tbl>", "view <fmt_page>", "tags <shiny.tag.list>",
                          "learner <LearnerSurvRanger>", "env <env>"))
  expect_identical(utils::capture.output(pr_kv(list(learner = learner))),
                   "  learner  <LearnerSurvRanger>")
})

test_that("pr_spark() bars few whole numbers per value and spans dates", {
  withr::local_options(cli.num_colors = 1, cli.unicode = TRUE)
  n_bars <- function(x) lengths(regmatches(x, gregexpr("[\u2581-\u2588]", x)))
  stage <- utils::capture.output(pr_spark(data.frame(stage = c(1, 2, 2, 3, 3, 3, 4, 4, 10))))
  expect_identical(n_bars(stage), 5L)
  when <- utils::capture.output(pr_spark(data.frame(
    when = as.Date("2026-01-01") + c(0, 10, 20, 30, 200, NA))))
  expect_identical(n_bars(when), 5L)
  expect_match(when, "2026-01-01 to 2026-07-20", fixed = TRUE)
  expect_match(when, "NA 16.7%", fixed = TRUE)
})

test_that("pr_table() preserves integer64 values without converting their storage", {
  skip_if_not_installed("bit64")
  withr::local_options(cli.num_colors = 1)
  x <- data.frame(n = bit64::as.integer64(c("2314", "9007199254740993", NA)))
  out <- trimws(utils::capture.output(pr_table(x)))
  expect_identical(out[3:5], c("2314", "9007199254740993", "NA"))
})

test_that("pr_table() keeps the units and components of classed numbers", {
  skip_if_not_installed("lubridate")
  withr::local_options(cli.num_colors = 1)
  x <- data.frame(span = lubridate::days(c(1, 2, NA)))
  expect_identical(trimws(utils::capture.output(pr_table(x)))[3:5],
                   c("1d 0H 0M 0S", "2d 0H 0M 0S", "NA"))
  gap <- data.frame(span = as.difftime(c(1, 2), units = "days"))
  expect_identical(trimws(utils::capture.output(pr_table(gap)))[3:4], c("1 days", "2 days"))
})

test_that("pr_table() infers significance only when a text bound guarantees it", {
  withr::local_options(cli.num_colors = 1)
  p <- c(">0.001", ">=0.001", "<=0.05", "\u22640.05", "<0.05", "\u22640.01",
         "0.01", "-0.1", "Inf", "0.0001", "<0", ">1", "not available",
         "\u00a0<\u00a00.05\u00a0")
  out <- trimws(utils::capture.output(pr_table(data.frame(P = p), p_col = "P")))
  expect_identical(out[-c(1, 2)], c(">0.001", ">=0.001", "<=0.05", "\u22640.05", "<0.05*",
    "\u22640.01*", "0.01*", "-0.1", "Inf", "0.0001***", "<0", ">1", "not available", "<\u00a00.05*"))
  withr::local_options(cli.num_colors = 256)
  colour <- utils::capture.output(pr_table(data.frame(P = c(">0.001", "<0.05")), p_col = "P"))
  expect_false(grepl("\033[31m", colour[3], fixed = TRUE))
  expect_match(colour[4], "\033[31m", fixed = TRUE)
})

test_that("pr_table() does not round a significant P value onto its cut-off", {
  withr::local_options(cli.num_colors = 1)
  p <- c(0.049999999, 0.0099999999, 0.0009999999, 0.05, 0.01, 0.001)
  out <- trimws(utils::capture.output(pr_table(data.frame(P = p), p_col = "P")))
  expect_identical(out[-c(1, 2)], c("0.049999999*", "0.0099999999**", "<0.001***",
                                    "0.050", "0.010*", "0.001**"))
})

test_that("pr_table() reads repeated and empty column names by position", {
  withr::local_options(cli.num_colors = 1)
  x <- data.frame(a = "first", b = "second", check.names = FALSE)
  names(x) <- c("x", "x")
  expect_match(utils::capture.output(pr_table(x))[3], "^ +first +second$")
  names(x) <- c("", "")
  expect_match(utils::capture.output(pr_table(x))[3], "^ +first +second$")
})

test_that("pr_table() retains every component of matrix and array cells", {
  withr::local_options(cli.num_colors = 1)
  x <- data.frame(id = c("a", "b"))
  x$values <- matrix(1:4, nrow = 2)
  out <- utils::capture.output(pr_table(x))
  expect_match(out[3], "<int 2> 1, 3", fixed = TRUE)
  expect_match(out[4], "<int 2> 2, 4", fixed = TRUE)
  x$values <- array(1:8, dim = c(2, 2, 2))
  out <- utils::capture.output(pr_table(x))
  expect_match(out[3], "<int 4> 1, 3, 5, 7", fixed = TRUE)
  expect_match(out[4], "<int 4> 2, 4, 6, 8", fixed = TRUE)
  expect_length(utils::capture.output(pr_table(x[0, ])), 2L)
})

test_that("pr_spark() excludes SPSS user-missing values from numeric summaries", {
  skip_if_not_installed("haven")
  withr::local_options(cli.num_colors = 1)
  x <- data.frame(v = haven::labelled_spss(c(1, 99, NA), na_values = 99))
  out <- utils::capture.output(pr_spark(x))
  expect_match(out, "mean 1.00  sd NA", fixed = TRUE)
  expect_match(out, "NA 66.7%", fixed = TRUE)
  x <- data.frame(v = haven::labelled_spss(c(1, 8, 9, NA), na_range = c(8, 9)))
  out <- utils::capture.output(pr_spark(x))
  expect_match(out, "mean 1.00  sd NA", fixed = TRUE)
  expect_match(out, "NA 75.0%", fixed = TRUE)
})

test_that("pr_spark() distinguishes empty, missing and non-finite columns", {
  withr::local_options(cli.num_colors = 1)
  out <- utils::capture.output(pr_spark(data.frame(v = numeric())))
  expect_match(out, "empty", fixed = TRUE)
  expect_match(out, "NA n/a", fixed = TRUE)
  out <- utils::capture.output(pr_spark(data.frame(v = factor(c(NA, NA), levels = c("a", "b")))))
  expect_match(out, "all missing", fixed = TRUE)
  expect_match(out, "NA 100.0%", fixed = TRUE)
  expect_false(grepl("top|NaN", out))
  out <- utils::capture.output(pr_spark(data.frame(v = c(Inf, -Inf))))
  expect_match(out, "no finite values", fixed = TRUE)
  expect_match(out, "NA 0.0%", fixed = TRUE)
  out <- utils::capture.output(pr_spark(data.frame(v = factor(c(NA, NA, "a"), exclude = NULL))))
  expect_match(out, "top <NA> (66.7%)", fixed = TRUE)
})

test_that("pr_table() keeps tiny nonzero and oversized numbers legible", {
  withr::local_options(cli.num_colors = 1, cli.width = 80)
  out <- trimws(utils::capture.output(pr_table(data.frame(v = c(1e-10, -1e-10, 1e-7, 0.1)))))
  expect_identical(out[3:5], c("1.00e-10", "-1.00e-10", "1.00e-07"))
  expect_identical(out[6], "0.100000")
  out <- trimws(utils::capture.output(pr_table(data.frame(v = c(1e100, -1e100, 2)))))
  expect_identical(out[3:5], c("1.00e+100", "-1.00e+100", "2"))
  expect_true(all(cli::ansi_nchar(out, type = "width") <= 80))
})

test_that("single-line print fields escape embedded control characters", {
  withr::local_options(cli.num_colors = 1)
  x <- data.frame(term = c("a\nb", "c\td"), P = c(0.1, 0.2))
  names(x)[1] <- "te\rrm"
  out <- utils::capture.output(pr_table(x, p_col = "P"))
  expect_length(out, 4L)
  expect_match(out[1], "te\\rrm", fixed = TRUE)
  expect_match(out[3], "a\\nb", fixed = TRUE)
  expect_match(out[4], "c\\td", fixed = TRUE)
  out <- utils::capture.output(pr_head("x", "a\nb"))
  expect_identical(out, "<x> a\\nb")
  x <- setNames(list("value"), "a\nb")
  expect_length(utils::capture.output(pr_tree(x)), 2L)
  expect_match(utils::capture.output(pr_tree(x))[2], "a\\nb", fixed = TRUE)
  x <- setNames(data.frame(v = c("a\nb", "a\nb")), "v\tx")
  out <- utils::capture.output(pr_spark(x))
  expect_length(out, 1L)
  expect_match(out, "v\\tx", fixed = TRUE)
  expect_match(out, "top a\\nb", fixed = TRUE)
})

test_that("print helpers keep long fields inside narrow console widths", {
  withr::local_options(cli.num_colors = 1, cli.unicode = TRUE)
  for (w in c(20, 30, 40)) {
    withr::local_options(cli.width = w, width = w)
    kv <- utils::capture.output(pr_kv(list(a_long_setting_key = "some text some text")))
    box <- utils::capture.output(pr_box(list(a_long_setting_key = "some text"), header = "Model"))
    note <- utils::capture.output(pr_note(strrep("\u4e2d\u6587", 20)))
    table <- utils::capture.output(pr_table(data.frame(term = "first", P_value_one = 0.03,
      P_value_two = 0.03), p_col = c("P_value_one", "P_value_two"), width = w))
    spark <- utils::capture.output(pr_spark(data.frame(a_long_variable_name = rep("a very long category name", 2))))
    expect_true(all(cli::ansi_nchar(c(kv, box, note, table, spark), type = "width") <= w))
    expect_identical(paste0(sub("^# ", "", note), collapse = ""), strrep("\u4e2d\u6587", 20))
    expect_match(table[3], "0.030*", fixed = TRUE)
    expect_match(spark, "NA 0.0%$", perl = TRUE)
  }
})

test_that("print helpers validate integer controls before formatting", {
  withr::local_options(cli.num_colors = 1)
  x <- data.frame(v = c(1.2, 3.4, 5.6))
  for (bad in list(-1, NA_real_, 1.5, Inf, numeric(), c(1, 2), "2", TRUE)) {
    expect_error(pr_spark(x, bins = bad), "bins.*whole number")
    expect_error(pr_table(x, digits = bad), "digits.*whole number")
    expect_error(pr_kv(list(a = 1), indent = bad), "indent.*whole number")
  }
  for (bad in list(0, -1, NA_real_, 1.5, Inf)) {
    expect_error(pr_table(x, width = bad), "width.*whole number")
    expect_error(pr_section("x", width = bad), "width.*whole number")
  }
  for (bad in list(-1, NA_real_, 1.5)) {
    expect_error(pr_table(x, n = bad), "n.*whole number")
    expect_error(pr_tree(list(a = 1), max_depth = bad), "max_depth.*whole number")
    expect_error(pr_tree(list(a = 1), max_items = bad), "max_items.*whole number")
    expect_error(pr_tree(list(a = 1), max_lines = bad), "max_lines.*whole number")
  }
  expect_error(pr_spark(x, bins = 0), "bins.*whole number")
  expect_length(utils::capture.output(pr_table(x, n = Inf)), 5L)
  expect_length(utils::capture.output(pr_tree(list(a = 1), max_depth = Inf, max_items = Inf, max_lines = Inf)), 2L)
})

test_that("pr_badge() restores integer64 methods when it is the first print call", {
  skip_if_not_installed("bit64")
  value_file <- tempfile(fileext = ".rds")
  script <- tempfile(fileext = ".R")
  saveRDS(bit64::as.integer64("2314"), value_file)
  dump(c("pr_badge", "._pr_restore", "._pr_escape", "._pr_colour", "._chip"), file = script,
       envir = environment(pr_badge))
  cat('\noptions(cli.num_colors = 1)\ncat(pr_badge("n", readRDS(commandArgs(TRUE)[[1]])))\n',
      file = script, append = TRUE)
  out <- system2(file.path(R.home("bin"), "Rscript"),
    c("--vanilla", shQuote(script), shQuote(value_file)), stdout = TRUE, stderr = TRUE)
  expect_identical(out, "[n: 2314]")
})

test_that("pr_spark() inspects each default column despite repeated or missing names", {
  withr::local_options(cli.num_colors = 1)
  x <- data.frame(a = c(1, 2), b = c(10, 20))
  names(x) <- c("x", "x")
  out <- utils::capture.output(pr_spark(x))
  expect_match(out[1], "mean 1.50", fixed = TRUE)
  expect_match(out[2], "mean 15.0", fixed = TRUE)
  names(x) <- c(NA, "")
  out <- utils::capture.output(pr_spark(x))
  expect_match(out[1], "<NA>", fixed = TRUE)
  expect_match(out[1], "mean 1.50", fixed = TRUE)
  expect_match(out[2], '""', fixed = TRUE)
  expect_match(out[2], "mean 15.0", fixed = TRUE)
  expect_match(utils::capture.output(pr_spark(x, vars = "")), "mean 15.0", fixed = TRUE)
})

test_that("pr_table() displays missing column headings without losing their data", {
  withr::local_options(cli.num_colors = 1)
  x <- data.frame(a = 1, b = 10)
  names(x) <- c(NA, "")
  out <- utils::capture.output(pr_table(x))
  expect_match(out[1], "<NA>", fixed = TRUE)
  expect_match(out[3], "^ +1 +10$")
})

test_that("metadata print helpers preserve SPSS missingness during text conversion", {
  skip_if_not_installed("haven")
  withr::local_options(cli.num_colors = 1)
  v <- haven::labelled_spss(c(1, 99, NA), na_values = 99)
  expect_identical(utils::capture.output(pr_head("x", v)), "<x> 1")
  expect_identical(trimws(utils::capture.output(pr_kv(list(v = v)))), "v  1, NA, NA")
  expect_identical(pr_badge("v", v), c("[v: 1]", "[v: NA]", "[v: NA]"))
  expect_identical(as.numeric(v), c(1, 99, NA_real_))
})

test_that("pr_head() retains an explicit missing factor level as a category", {
  withr::local_options(cli.num_colors = 1)
  v <- factor(c("observed", NA), exclude = NULL)
  expect_identical(utils::capture.output(pr_head("x", v)), "<x> observed \u00b7 <NA>")
  expect_identical(trimws(utils::capture.output(pr_kv(list(v = v)))), "v  observed, <NA>")
})

test_that("pr_spark() summarizes POSIXlt columns as date-times", {
  withr::local_options(cli.num_colors = 1, cli.width = 100)
  v <- as.POSIXlt(c("2026-01-01", "2026-01-03", NA), tz = "UTC")
  x <- structure(list(time = v), class = "data.frame", row.names = 1:3)
  out <- utils::capture.output(pr_spark(x))
  expect_match(out, "2026-01-01 to 2026-01-03", fixed = TRUE)
  expect_match(out, "NA 33.3%", fixed = TRUE)
  expect_s3_class(x$time, "POSIXlt")
})

test_that("text P-value comparisons survive double underflow and rounded endpoints", {
  withr::local_options(cli.num_colors = 1, cli.width = 100)
  p <- c("-1e-999", "1e-999", "<1e-999", "<=1e-999",
    "0.049999999999999999999", "0.050000000000000000001",
    "0.009999999999999999999", "0.000999999999999999999",
    "1.000000000000000000001", "000.0000", "05e-2", "<5e-2", "<=5e-2", NA)
  out <- trimws(utils::capture.output(pr_table(data.frame(P = p), p_col = "P")))
  expect_identical(out[-c(1, 2)], c("-1e-999", "1e-999***", "<1e-999***", "<=1e-999***",
    "0.049999999999999999999*", "0.050000000000000000001",
    "0.009999999999999999999**", "0.000999999999999999999***",
    "1.000000000000000000001", "000.0000***", "05e-2", "<5e-2*", "<=5e-2", "NA"))
  withr::local_options(cli.num_colors = 256)
  out <- utils::capture.output(pr_table(data.frame(P = c("-1e-999", "<1e-999")), p_col = "P"))
  expect_false(grepl("\033[31m", out[3], fixed = TRUE))
  expect_match(out[4], "\033[31m", fixed = TRUE)
})

test_that("empty optional notes emit no line and missing boxed text stays printable", {
  withr::local_options(cli.num_colors = 1)
  expect_identical(utils::capture.output(pr_note()), character())
  expect_identical(utils::capture.output(pr_note(NULL)), character())
  expect_identical(utils::capture.output(pr_note(character())), character())
  expect_identical(utils::capture.output(pr_note("")), "# ")
  out <- utils::capture.output(pr_box(c("first", NA_character_, "last")))
  expect_length(out, 5L)
  expect_match(out[3], "NA", fixed = TRUE)
})

test_that("badges and box borders escape single-line layout controls", {
  withr::local_options(cli.num_colors = 1)
  expect_identical(pr_badge("a\nb", "v\tx"), "[a\\nb: v\\tx]")
  out <- utils::capture.output(pr_box("text", header = "a\nb", footer = "c\td"))
  expect_length(out, 3L)
  expect_match(out[1], "a\\nb", fixed = TRUE)
  expect_match(out[3], "c\\td", fixed = TRUE)
})

test_that("print helpers account for indentation markers borders and footers", {
  withr::local_options(cli.num_colors = 1, cli.unicode = TRUE, cli.width = 20)
  expect_error(pr_kv(list(a = "text"), indent = 20), "indent")
  expect_error(pr_spark(data.frame(v = 1:3), indent = 20), "indent")
  out <- utils::capture.output(pr_table(data.frame(v = strrep("a", 20)),
    width = 20, indent = 0, highlight = 1))
  expect_true(all(cli::ansi_nchar(out, type = "width") <= 20))
  expect_match(out[3], "^> ")
  for (w in c(5, 10, 20)) {
    withr::local_options(cli.width = w)
    out <- utils::capture.output(pr_box("some text"))
    expect_true(all(cli::ansi_nchar(out, type = "width") <= w))
    out <- utils::capture.output(pr_tree(as.list(1:30), max_lines = 2))
    expect_true(all(cli::ansi_nchar(out, type = "width") <= w))
    expect_match(paste(out[-c(1, 2)], collapse = " "), "20 more lines", fixed = TRUE)
  }
  withr::local_options(cli.width = 5)
  out <- utils::capture.output(pr_box("a", header = "Model", footer = "done"))
  expect_length(out, 3L)
  expect_true(all(cli::ansi_nchar(out, type = "width") <= 5))
})

test_that("pr_tree() keeps class and attribute names within their metadata lines", {
  withr::local_options(cli.num_colors = 1, cli.unicode = TRUE)
  x <- structure(list(a = 1), class = c("a\nb", "list"))
  out <- utils::capture.output(pr_tree(list(x = x)))
  expect_length(out, 3L)
  expect_match(out[2], "<a\\nb 1>", fixed = TRUE)
  x <- structure(list(a = 1), attr_value = 2)
  names(attributes(x))[names(attributes(x)) == "attr_value"] <- "a\nb"
  out <- utils::capture.output(pr_tree(x))
  expect_length(out, 3L)
  expect_match(out[3], "attr a\\nb", fixed = TRUE)
  out <- utils::capture.output(pr_tree(list(x = x), max_depth = 1))
  expect_length(out, 2L)
  expect_match(out[2], "[attr: a\\nb]", fixed = TRUE)
  out <- utils::capture.output(pr_tree(list(first = 1, second = 2), max_items = 0))
  expect_match(out[2], "2 more: first, second", fixed = TRUE)
})

test_that("pr_table() rejects precision beyond the formatter limit", {
  withr::local_options(cli.num_colors = 1)
  x <- data.frame(v = c(1.25, 2.5))
  for (d in c(325, 8191, 1e100)) {
    expect_error(pr_table(x, digits = d), "digits.*324")
  }
  expect_warning(utils::capture.output(pr_table(x, digits = 324)), NA)
})

test_that("large whole-number display limits do not warn during validation", {
  withr::local_options(cli.num_colors = 1)
  expect_warning(utils::capture.output(pr_table(data.frame(v = 1:3), n = 1e100)), NA)
  expect_warning(utils::capture.output(pr_tree(list(a = 1), max_lines = 1e100)), NA)
  for (limit in c(.Machine$integer.max - 49L, .Machine$integer.max)) {
    expect_silent(out <- utils::capture.output(pr_tree(list(a = 1), max_items = as.integer(limit))))
    expect_identical(out, utils::capture.output(pr_tree(list(a = 1), max_items = Inf)))
  }
})

test_that("pr_spark() retains finite spread and compact text at extreme scales", {
  withr::local_options(cli.num_colors = 1, cli.width = 100)
  out <- utils::capture.output(pr_spark(data.frame(v = c(1e155, 2e155))))
  expect_match(out, "mean 1.50e+155  sd 7.07e+154", fixed = TRUE)
  out <- utils::capture.output(pr_spark(data.frame(v = c(1e-200, 2e-200))))
  expect_match(out, "mean 1.50e-200  sd 7.07e-201", fixed = TRUE)
  out <- utils::capture.output(pr_spark(data.frame(v = c(1e308, -1e308))))
  expect_match(out, "mean 0  sd 1.41e+308", fixed = TRUE)
  expect_match(out, "NA 0.0%", fixed = TRUE)
})

test_that("pr_spark() retains adjacent integer64 values above double precision", {
  skip_if_not_installed("bit64")
  withr::local_options(cli.num_colors = 1, cli.unicode = TRUE)
  v <- bit64::as.integer64(c("9007199254740992", "9007199254740993"))
  out <- utils::capture.output(pr_spark(data.frame(v = v)))
  expect_match(out, "mean 9.01e+15  sd 0.707", fixed = TRUE)
  bars <- regmatches(out, gregexpr("[\u2581-\u2588]", out))[[1]]
  expect_length(bars, 2L)
})

test_that("pr_table() distinguishes an explicit NA factor level from missing storage", {
  withr::local_options(cli.num_colors = 1)
  f <- structure(c(1L, 2L, NA_integer_), levels = c("a", NA_character_), class = "factor")
  x <- data.frame(v = f)
  expect_identical(trimws(utils::capture.output(pr_table(x)))[3:5], c("a", "<NA>", "<NA>"))
  withr::local_options(cli.num_colors = 256)
  expect_identical(trimws(cli::ansi_strip(utils::capture.output(pr_table(x))))[3:5],
                   c("a", "<NA>", "NA"))
  expect_identical(x$v, f)
})

test_that("pr_table() describes packed data-frame columns one row at a time", {
  withr::local_options(cli.num_colors = 1, cli.width = 120)
  x <- data.frame(id = letters[1:3])
  x$packed <- data.frame(a = 1:3, b = c("first", "second", "third"))
  out <- utils::capture.output(pr_table(x))
  expect_match(out[3], 'a = 1, b = "first"', fixed = TRUE)
  expect_match(out[4], 'a = 2, b = "second"', fixed = TRUE)
  expect_match(out[5], 'a = 3, b = "third"', fixed = TRUE)
  expect_length(out, 5L)
  expect_length(utils::capture.output(pr_table(x[0, , drop = FALSE])), 2L)
})

test_that("tables and root trees treat POSIXlt as date-time vectors", {
  withr::local_options(cli.num_colors = 1)
  time <- as.POSIXlt(c("2026-01-01 01:02:03", "2026-01-03 04:05:06", NA), tz = "UTC")
  x <- structure(list(time = time), class = "data.frame", row.names = 1:3)
  y <- structure(list(time = as.POSIXct(time)), class = "data.frame", row.names = 1:3)
  expect_identical(utils::capture.output(pr_table(x)), utils::capture.output(pr_table(y)))
  expect_identical(utils::capture.output(pr_tree(time)), utils::capture.output(pr_tree(as.POSIXct(time))))
  expect_s3_class(x$time, "POSIXlt")
})

test_that("collapsed tree previews restore stored integer64 methods before formatting", {
  skip_if_not_installed("bit64")
  value_file <- tempfile(fileext = ".rds")
  script <- tempfile(fileext = ".R")
  saveRDS(list(summary = list(n = bit64::as.integer64("9007199254740993"))), value_file)
  dump(c("pr_tree", "._obj_desc", "._pr_restore", "._pr_escape", "._pr_trim", "._pr_wrap",
         "._pr_count", "._pr_colour", "._pr_out", "._pr_label", "._chip", "._tree_leaf", "console_width"),
       file = script, envir = environment(pr_tree))
  cat('\noptions(cli.num_colors = 1, cli.width = 100)\npr_tree(readRDS(commandArgs(TRUE)[[1]]), max_depth = 1)\n',
      file = script, append = TRUE)
  out <- system2(file.path(R.home("bin"), "Rscript"),
    c("--vanilla", shQuote(script), shQuote(value_file)), stdout = TRUE, stderr = TRUE)
  expect_match(paste(out, collapse = "\n"), "n = 9007199254740993", fixed = TRUE)
})

test_that("tree previews display SPSS user-missing values as missing", {
  skip_if_not_installed("haven")
  withr::local_options(cli.num_colors = 1)
  v <- haven::labelled_spss(c(1, 99, NA), labels = c(Yes = 1, Unknown = 99), na_values = 99)
  original <- v
  out <- utils::capture.output(pr_tree(list(v = v)))
  expect_match(out[2], "1 [Yes], NA, NA", fixed = TRUE)
  expect_identical(v, original)
})

test_that("function arguments and fallback spark classes stay on one physical line", {
  withr::local_options(cli.num_colors = 1)
  fn <- function(a) NULL
  names(formals(fn)) <- "a\nb"
  tree <- utils::capture.output(pr_tree(list(fn = fn)))
  expect_length(tree, 2L)
  expect_match(tree[2], "<fn(a\\nb)>", fixed = TRUE)
  v <- structure(as.raw(1:3), class = "a\nb")
  x <- structure(list(v = v), class = "data.frame", row.names = 1:3)
  spark <- utils::capture.output(pr_spark(x))
  expect_length(spark, 1L)
  expect_match(spark, "<a\\nb>", fixed = TRUE)
})

test_that("table highlights validate row selectors without integer coercion", {
  withr::local_options(cli.num_colors = 1)
  x <- data.frame(v = 1:3)
  for (bad in list(1.9, Inf, NaN, -1, "1", c(1, NA_real_), c(TRUE, NA), matrix(1))) {
    expect_error(pr_table(x, highlight = bad), "highlight")
  }
  expect_silent(out <- utils::capture.output(pr_table(x, highlight = 2^40)))
  expect_identical(out, utils::capture.output(pr_table(x)))
  expect_identical(utils::capture.output(pr_table(x, highlight = c(TRUE, FALSE, TRUE))),
                   utils::capture.output(pr_table(x, highlight = c(1, 3))))
})

test_that("expression fields print without missingness warnings or evaluation", {
  withr::local_options(cli.num_colors = 1, cli.width = 120)
  expr <- expression(a + b, NA, NULL, stop("must not evaluate"))
  expect_silent(header <- utils::capture.output(pr_head("expr", expr)))
  expect_identical(header, '<expr> a + b \u00b7 NULL \u00b7 stop("must not evaluate")')
  x <- structure(list(v = expr), class = "data.frame", row.names = 1:4)
  expect_silent(out <- utils::capture.output(pr_table(x)))
  expect_identical(trimws(out[3:6]), c("a + b", "<NA>", "NULL", 'stop("must not evaluate")'))
})

test_that("wrapped notes retain combining characters and multi-code-point emoji", {
  texts <- c(strrep("abc", 30), strrep("\u4e2d\u6587", 30), strrep("e\u0301", 60),
             strrep("\U0001f469\u200d\U0001f4bb", 30), strrep("\U0001f1e8\U0001f1f3", 30))
  for (colour in c(1, 256)) for (width in c(12, 19)) {
    withr::local_options(cli.num_colors = colour, cli.width = width)
    for (text in texts) {
      out <- cli::ansi_strip(utils::capture.output(pr_note(text)))
      expect_identical(paste(sub("^# ", "", out), collapse = ""), text)
      expect_lte(max(cli::ansi_nchar(out, type = "width")), width)
    }
  }
})

test_that("overwide graphemes do not add trailing blank continuation lines", {
  for (colour in c(1, 256)) {
    withr::local_options(cli.num_colors = colour, cli.width = 3, cli.unicode = TRUE)
    out <- utils::capture.output(pr_note("\u4e2d\u6587"))
    expect_identical(cli::ansi_strip(out), c("# \u2026", "# \u2026"))
    expect_length(utils::capture.output(pr_box("\u4e2d\u6587")), 4L)
    out <- utils::capture.output(pr_note("\u4e2d\n\n\u6587"))
    expect_identical(cli::ansi_strip(out), c("# \u2026", "# ", "# \u2026"))
    withr::local_options(cli.width = 4)
    expect_length(utils::capture.output(pr_kv(list(v = "\u4e2d\u6587"), indent = 0)), 2L)
  }
})

test_that("styled zero-width graphemes remain printable without wrapping errors", {
  withr::local_options(cli.num_colors = 256, cli.width = 12)
  text <- cli::col_red("\u0301")
  expect_silent(out <- utils::capture.output(pr_note(text)))
  expect_identical(cli::ansi_strip(out), "# \u0301")
  expect_silent(out <- utils::capture.output(pr_kv(list(v = text))))
  expect_identical(cli::ansi_strip(out), "  v  \u0301")
  expect_silent(out <- utils::capture.output(pr_box(text)))
  expect_length(out, 3L)
  expect_match(out[2], text, fixed = TRUE)
})

test_that("displayed row names cannot collide with a P-column name", {
  withr::local_options(cli.num_colors = 1)
  x <- data.frame(p = c(.01, .5), row.names = c("0.02", "term"))
  names(x) <- " "
  out <- trimws(utils::capture.output(pr_table(x, p_col = " ", rownames = TRUE)))
  expect_match(out[3], "^0[.]02 +0[.]010\\*$")
  expect_match(out[4], "^term +0[.]500$")
  expect_identical(row.names(x), c("0.02", "term"))
})

test_that("pr_spark() counts missing expression elements without evaluating them", {
  withr::local_options(cli.num_colors = 1)
  x <- structure(list(v = expression(stop("must not evaluate"), NA, NULL)),
    class = "data.frame", row.names = 1:3)
  expect_silent(out <- utils::capture.output(pr_spark(x)))
  expect_match(out, "<expression>  NA 33.3%", fixed = TRUE)
  x <- structure(list(v = expression(NA)), class = "data.frame", row.names = 1L)
  expect_silent(out <- utils::capture.output(pr_spark(x)))
  expect_match(out, "all missing  NA 100.0%", fixed = TRUE)
})

test_that("badges keep explicit missing factor levels as categories", {
  withr::local_options(cli.num_colors = 1)
  f <- structure(c(1L, 2L, NA_integer_), levels = c("a", NA_character_), class = "factor")
  expect_identical(pr_badge("v", f), c("[v: a]", "[v: <NA>]", "[v: NA]"))
  expect_identical(pr_badge(f, "v"), c("[a: v]", "[<NA>: v]", "[NA: v]"))
  expect_identical(pr_badge("v", 1/3), paste0("[v: ", as.character(1/3), "]"))
  withr::local_options(cli.num_colors = 256)
  expect_identical(trimws(cli::ansi_strip(pr_badge("v", f))), c("v  a", "v  <NA>", "v  NA"))
})

test_that("missing-share rounding distinguishes sparse and incomplete missingness", {
  withr::local_options(cli.num_colors = 1)
  low <- data.frame(v = c(NA_real_, rep(1, 4000)))
  high <- data.frame(v = c(1, rep(NA_real_, 4000)))
  expect_match(utils::capture.output(pr_spark(low)), "NA <0.1%", fixed = TRUE)
  expect_match(utils::capture.output(pr_spark(high)), "NA >99.9%", fixed = TRUE)
  expect_match(utils::capture.output(pr_spark(data.frame(v = 1:2))), "NA 0[.]0%$")
  expect_match(utils::capture.output(pr_spark(data.frame(v = c(NA_real_, NA_real_)))), "NA 100[.]0%$")
  withr::local_options(cli.width = 14)
  out <- utils::capture.output(pr_spark(high))
  expect_lte(max(cli::ansi_nchar(out, type = "width")), 14)
})

test_that("language summary pieces retain their coercion without warnings or evaluation", {
  withr::local_options(cli.num_colors = 1)
  expect_silent(out <- utils::capture.output(pr_head("model", y ~ x + z)))
  expect_identical(out, "<model> ~ \u00b7 y \u00b7 x + z")
  expect_silent(out <- utils::capture.output(pr_head("call", quote(f(NA)))))
  expect_identical(out, "<call> f \u00b7 NA")
  expect_silent(out <- utils::capture.output(pr_head("name", quote(x))))
  expect_identical(out, "<name> x")
})

test_that("bounded key-value previews retain long-vector totals", {
  skip_if(.Machine$sizeof.pointer < 8L, "Long vectors require a 64-bit build")
  withr::local_options(cli.num_colors = 1)
  x <- seq_len(2^31)
  expect_silent(out <- utils::capture.output(pr_kv(list(v = x))))
  expect_match(paste(out, collapse = " "), "(2147483648)", fixed = TRUE)
  expect_match(out[1], "1, 2, 3", fixed = TRUE)
})

test_that("named time-span vectors retain their components in key-value blocks", {
  skip_if_not_installed("lubridate")
  withr::local_options(cli.num_colors = 1)
  v <- stats::setNames(lubridate::days(1:2), c("one", "two"))
  expect_identical(utils::capture.output(pr_kv(v)), c("  one  1d 0H 0M 0S", "  two  2d 0H 0M 0S"))
  expect_match(paste(utils::capture.output(pr_box(v)), collapse = " "), "2d 0H 0M 0S", fixed = TRUE)
})

test_that("named integer64 inputs restore methods before being split into fields", {
  skip_if_not_installed("bit64")
  value_file <- tempfile(fileext = ".rds")
  script <- tempfile(fileext = ".R")
  saveRDS(stats::setNames(bit64::as.integer64(c("2314", "9007199254740993")), c("one", "two")), value_file)
  dump(c("pr_kv", "._kv_lines", "._pr_restore", "._as_text", "._pr_escape", "._pr_trim",
         "._pr_wrap", "._pr_count", "._pr_colour", "._pr_out", "console_width"),
       file = script, envir = environment(pr_kv))
  cat('\noptions(cli.num_colors = 1, cli.width = 100)\npr_kv(readRDS(commandArgs(TRUE)[[1]]))\n',
      file = script, append = TRUE)
  out <- system2(file.path(R.home("bin"), "Rscript"),
    c("--vanilla", shQuote(script), shQuote(value_file)), stdout = TRUE, stderr = TRUE)
  expect_identical(out, c("  one  2314", "  two  9007199254740993"))
})

test_that("row names remain printable when a data frame has no value columns", {
  withr::local_options(cli.num_colors = 1)
  x <- data.frame(row.names = c("alpha", "beta"))
  out <- utils::capture.output(pr_table(x, rownames = TRUE))
  expect_identical(trimws(out[3:4]), c("alpha", "beta"))
  expect_length(out, 4L)
  expect_identical(utils::capture.output(pr_table(x)), character())
  expect_length(utils::capture.output(pr_table(data.frame(), rownames = TRUE)), 2L)
})

test_that("plain boxed text keeps embedded newlines and their ANSI styles", {
  withr::local_options(cli.num_colors = 1)
  out <- utils::capture.output(pr_box("first\nsecond"))
  expect_length(out, 4L)
  expect_match(out[2], "first", fixed = TRUE)
  expect_match(out[3], "second", fixed = TRUE)
  expect_length(utils::capture.output(pr_box("first\n\nsecond\n")), 6L)
  expect_length(utils::capture.output(pr_box("")), 3L)
  withr::local_options(cli.num_colors = 256)
  out <- utils::capture.output(pr_box(cli::col_red("first\nsecond")))
  expect_match(out[2], "\033[31mfirst", fixed = TRUE)
  expect_match(out[3], "\033[31msecond", fixed = TRUE)
})

test_that("multiline key-value fields and notes retain ANSI styles", {
  withr::local_options(cli.num_colors = 256)
  text <- cli::col_red("first\n\nsecond")
  out <- utils::capture.output(pr_kv(list(value = text)))
  expect_length(out, 3L)
  expect_match(out[1], "\033[31mfirst", fixed = TRUE)
  expect_match(out[3], "\033[31msecond", fixed = TRUE)
  expect_match(utils::capture.output(pr_box(list(value = text)))[4],
               "\033[31msecond", fixed = TRUE)
  out <- utils::capture.output(pr_note(text))
  expect_length(out, 3L)
  expect_match(out[3], "\033[31msecond", fixed = TRUE)
  withr::local_options(cli.num_colors = 1)
  expect_identical(utils::capture.output(pr_kv(list(value = text))),
                   c("  value  first", "         ", "         second"))
  expect_identical(utils::capture.output(pr_note(text)), c("# first", "# ", "# second"))
})

test_that("root S4 trees retain inherited data slots", {
  withr::local_options(cli.num_colors = 1)
  gen <- methods::setClass("PrTreeNumber", contains = "numeric",
                          slots = c(label = "character"), where = new.env())
  out <- utils::capture.output(pr_tree(gen(c(3, 4), label = "time")))
  expect_match(out[1], "<S4 2>", fixed = TRUE)
  expect_match(paste(out, collapse = " "), "@.Data", fixed = TRUE)
  expect_match(paste(out, collapse = " "), "<dbl 2> 3, 4", fixed = TRUE)
  expect_match(paste(out, collapse = " "), "@label", fixed = TRUE)
  skip_if_not_installed("lubridate")
  out <- utils::capture.output(pr_tree(lubridate::seconds(c(15, 30))))
  expect_match(out[1], "<S4 6>", fixed = TRUE)
  expect_match(paste(out, collapse = " "), "<dbl 2> 15, 30", fixed = TRUE)
  out <- utils::capture.output(pr_tree(lubridate::dseconds(c(15, 30))))
  expect_match(out[1], "<S4 1>", fixed = TRUE)
  expect_match(paste(out, collapse = " "), "<dbl 2> 15, 30", fixed = TRUE)
})

test_that("stored S4 values restore methods without attaching their package", {
  skip_if_not_installed("lubridate")
  value_file <- tempfile(fileext = ".rds")
  script <- tempfile(fileext = ".R")
  saveRDS(stats::setNames(lubridate::seconds(c(15, 30)), c("one", "two")), value_file)
  dump(c("pr_kv", "._kv_lines", "._pr_restore", "._as_text", "._pr_escape", "._pr_trim",
         "._pr_wrap", "._pr_count", "._pr_colour", "._pr_out", "console_width"),
       file = script, envir = environment(pr_kv))
  cat('\noptions(device = function(...) grDevices::pdf(NULL, ...), cli.num_colors = 1, cli.width = 80)\n',
      'x <- readRDS(commandArgs(TRUE)[[1]])\nbefore <- search()\nmessages <- character()\n',
      'if (commandArgs(TRUE)[[2]] == "field") x <- list(span = x)\n',
      'withCallingHandlers(invisible(capture.output(pr_kv(x))), message = function(m) {\n',
      '  messages <<- c(messages, conditionMessage(m)); invokeRestart("muffleMessage")\n})\n',
      'cat(sprintf("messages=%d;attached=%s\\n", length(messages), paste(setdiff(search(), before), collapse = ",")))\n',
      file = script, append = TRUE, sep = "")
  for (input in c("vector", "field")) {
    out <- system2(file.path(R.home("bin"), "Rscript"),
      c("--vanilla", shQuote(script), shQuote(value_file), input), stdout = TRUE, stderr = TRUE)
    expect_identical(out, "messages=0;attached=")
  }
})

test_that("boxed and key value output retain trailing blank rows", {
  withr::local_options(cli.num_colors = 1L, width = 60L)
  plain <- utils::capture.output(pr_box("value"))
  for (n in 1:2) {
    text <- paste0("value", strrep("\n", n))
    box <- utils::capture.output(pr_box(text))
    key <- utils::capture.output(pr_kv(list(key = text)))
    expect_length(box, length(plain) + n)
    expect_length(key, 1L + n)
    expect_identical(trimws(tail(key, n)), rep("", n))
  }
})

test_that("sparklines preserve histograms across subnormal numeric ranges", {
  withr::local_options(cli.num_colors = 1L, cli.width = 160L, width = 160L)
  unit <- .Machine$double.xmin * .Machine$double.eps
  shape <- function(x) sub("mean .*", "", utils::capture.output(pr_spark(data.frame(v = x))))
  for (sign in c(1, -1))
    expect_identical(shape(sign * (1:20) * unit), shape(sign * (1:20)))
})

test_that("console table alignment scales with columns", {
  withr::local_options(cli.num_colors = 1, cli.width = 100, width = 100)
  original <- cli::ansi_align
  calls <- 0L
  local_mocked_bindings(ansi_align = function(...) {
    calls <<- calls + 1L
    original(...)
  }, .package = "cli")
  d <- data.frame(id = sprintf("patient_%04d", 1:1000),
    group = rep(c("Control", "Treatment"), 500),
    P = rep(c(.0499, .3, .0002, NA), 250))
  out <- utils::capture.output(pr_table(d, n = NULL, width = 100, highlight = 3))
  expect_lte(calls, 2L * ncol(d))
  expect_length(out, nrow(d) + 2L)
  expect_match(out[[3L]], "patient_0001", fixed = TRUE)
  expect_match(out[[5L]], "^>")
  expect_true(all(cli::ansi_nchar(out, type = "width") <= 100))
})

test_that("wide console trees retain only required hidden branch markers", {
  withr::local_options(cli.num_colors = 1, cli.width = 80, width = 80)
  original <- cli::tree
  retained <- 0L
  local_mocked_bindings(tree = function(data, ...) {
    retained <<- nrow(data)
    original(data, ...)
  }, .package = "cli")
  x <- stats::setNames(as.list(seq_len(3000)), paste0("entry_", seq_len(3000)))
  out <- utils::capture.output(pr_tree(x, max_items = Inf, max_lines = 200))
  expect_lte(retained, 202L)
  expect_length(out, 201L)
  expect_match(out[[200L]], "entry_199", fixed = TRUE)
  expect_match(out[[201L]], "2,801 more lines", fixed = TRUE)
})

test_that("ordinary console text avoids repeated escaping passes", {
  fn <- ._pr_escape
  e <- new.env(parent = environment(fn))
  scanned <- 0L
  e$gsub <- function(...) {
    scanned <<- scanned + 1L
    base::gsub(...)
  }
  environment(fn) <- e
  text <- stats::setNames(rep(c("normal", "\u4e2d\u6587", NA_character_), 1000), seq_len(3000))
  expect_identical(fn(text), text)
  expect_identical(scanned, 0L)
  matrix <- matrix(c("normal", NA_character_), nrow = 1, dimnames = list("row", c("a", "b")))
  expect_identical(fn(matrix), matrix)
  expect_identical(fn(c("a\nb\rc\td\be\ff\vg", NA_character_)),
                   c("a\\nb\\rc\\td\\be\\ff\\vg", NA_character_))
  expect_identical(fn(c(1, NA_real_)), c("1", NA_character_))
})

test_that("visible console tree records avoid quadratic vector copying", {
  skip_if_not(capabilities("profmem"))
  skip_if(.Machine$sizeof.pointer != 8L)
  withr::local_options(cli.num_colors = 1, cli.width = 100, width = 100)
  local_mocked_bindings(tree = function(data, ...) rep("node", nrow(data)), .package = "cli")
  n <- 2500L
  x <- stats::setNames(as.list(seq_len(n)), paste0("entry_", seq_len(n)))
  profile <- withr::local_tempfile()
  withr::defer(utils::Rprofmem(NULL))
  utils::Rprofmem(profile)
  output <- utils::capture.output(pr_tree(x, max_items = Inf, max_lines = Inf))
  utils::Rprofmem(NULL)
  allocated <- sum(suppressWarnings(as.numeric(sub(" .*", "", readLines(profile)))), na.rm = TRUE)
  expect_length(output, n + 1L)
  expect_lt(allocated, 2 * n^2 * .Machine$sizeof.pointer)
})

test_that("console P columns accept malformed long text without regex warnings", {
  withr::local_options(cli.num_colors = 1, width = 80, cli.width = 80)
  long <- paste0(strrep("9", 50000L), "x")
  expect_no_warning(out <- utils::capture.output(pr_table(data.frame(P = c(long, ".05", "<.05")), p_col = "P")))
  expect_true(any(grepl("999999", out, fixed = TRUE)))
  expect_identical(._p_cells(c("1.", "+.01", "1e-4", "<.05", long)), c("1.", "+.01*", "1e-4***", "<.05*", long))
})

test_that("console numeric checks understand the current decimal mark", {
  withr::local_options(OutDec = ",", cli.num_colors = 1, width = 100, cli.width = 100)
  out <- trimws(utils::capture.output(pr_table(data.frame(x = c(.3, 1e-10, -1e-10)))))
  expect_identical(out[3:5], c("0,300000", "1,00e-10", "-1,00e-10"))
  out <- trimws(utils::capture.output(pr_table(data.frame(P = c(.0499999, .00999999, .05, .01)), p_col = "P")))
  expect_identical(out[3:6], c("0,0499999*", "0,00999999**", "0.050", "0.010*"))
})

test_that("console P-value bounds keep significance across line breaks", {
  format_cells <- ._p_cells
  environment(format_cells) <- list2env(list(._pr_colour = function() FALSE),
                                       parent = environment(format_cells))
  result <- format_cells(c("<\n0.01", "\u2264\n0.004", ">\n0.004", "<=\n0.05"))
  expect_true(endsWith(result[1L], "0.01**"))
  expect_true(endsWith(result[2L], "0.004**"))
  expect_true(endsWith(result[3L], "0.004"))
  expect_true(endsWith(result[4L], "0.05"))
})

test_that("console P-value parsing skips invalid decimal strings", {
  fn <- ._p_cells
  environment(fn) <- list2env(list(sub = function(pattern, replacement, x, ...) {
    if (identical(pattern, "^0+") && any(nchar(x) > 1000L, na.rm = TRUE))
      stop("parsed invalid decimal text")
    base::sub(pattern, replacement, x, ...)
  }, ._pr_colour = function() FALSE), parent = environment(fn))
  malformed <- paste0("bad", strrep("0", 3000L), "text")
  result <- fn(c(malformed, NA, "<0.001", ">0.05", "0.049"))
  expect_true(identical(result, c(malformed, "NA", "<0.001***", ">0.05", "0.049*")))
})

test_that("short console labels bypass ANSI truncation", {
  trimmed <- integer()
  native <- cli::ansi_strtrim
  local_mocked_bindings(ansi_strtrim = function(x, ...) {
    trimmed <<- c(trimmed, length(x))
    native(x, ...)
  }, .package = "cli")
  expect_identical(._pr_trim(c("fits", "small"), 8L), c("fits", "small"))
  expect_identical(trimmed, integer())
  expect_identical(._pr_trim(c("fits", "shortened label"), 8L),
    c("fits", as.character(native("shortened label", 8L))))
  expect_identical(trimmed, 1L)
})

test_that("console tables reuse one width lookup", {
  fn <- pr_table
  env <- new.env(parent = environment(fn))
  lookups <- 0L
  env$console_width <- function() {
    lookups <<- lookups + 1L
    80L
  }
  environment(fn) <- env
  d <- data.frame(a = c(1e-19, 12.34), b = c(10000, 2.34), c = 1:2)
  observed <- utils::capture.output(fn(d, highlight = 2))
  expect_identical(lookups, 1L)
  expect_identical(observed, utils::capture.output(fn(d, width = 80L, highlight = 2)))
})

test_that("object trees share a single console width lookup", {
  fn <- pr_tree
  env <- new.env(parent = environment(fn))
  width_reads <- 0L
  env$console_width <- function() {
    width_reads <<- width_reads + 1L
    80L
  }
  environment(fn) <- env
  x <- list(numbers = 1:3, nested = list(a = "word", b = structure(3L, unit = "mm")), tail = "end")
  lines <- utils::capture.output(fn(x, max_lines = 7L))
  expect_identical(width_reads, 1L)
  expect_match(paste(lines, collapse = " "), "numbers", fixed = TRUE)
})

test_that("sparkline means retain cancellation across integer64 extrema", {
  skip_if_not_installed("bit64")
  withr::local_options(width = 120L)
  x <- bit64::as.integer64(c("9223372036854775807", "-9223372036854775806"))
  lines <- cli::ansi_strip(utils::capture.output(pr_spark(data.frame(score = x))))
  expect_match(paste(lines, collapse = " "), "mean 0.500", fixed = TRUE)
})

test_that("sparklines check console width once", {
  fn <- pr_spark
  env <- new.env(parent = environment(fn))
  width_reads <- 0L
  env$console_width <- function() {
    width_reads <<- width_reads + 1L
    30L
  }
  environment(fn) <- env
  x <- data.frame(long_column_name = c(1, NA, 3), another_long_column_name = c("long label", "b", NA))
  result <- cli::ansi_strip(utils::capture.output(fn(x)))
  expect_identical(width_reads, 1L)
  expect_true(all(nchar(result, type = "width") <= 30L))
  expect_true(all(grepl("NA 33.3%", result, fixed = TRUE)))
})

test_that("object trees extract root S4 slots once", {
  generator <- methods::setClass("PrTreeSlotProbe", contains = "numeric",
    slots = c(label = "character"), where = new.env())
  x <- generator(c(1, 2), label = "measure")
  extractions <- character()
  slot <- methods::slot
  local_mocked_bindings(slot = function(object, name) {
    if (identical(object, x)) extractions <<- c(extractions, name)
    slot(object, name)
  }, .package = "methods")
  lines <- utils::capture.output(pr_tree(x))
  expect_identical(sort(extractions), sort(methods::slotNames(x)))
  expect_match(lines[1L], "<S4 2>", fixed = TRUE)
})

test_that("single-line console values bypass ANSI line splitting", {
  withr::local_options(cli.num_colors = 0)
  x <- list(age = "44", settings = "first\nsecond", count = 5)
  reference <- ._kv_lines(x, width = 50)
  split <- cli::ansi_strsplit
  local_mocked_bindings(ansi_strsplit = function(x, pattern, ...) {
    if (identical(pattern, "\n") && length(x) == 1L && identical(x, "44\n")) {
      stop("split a single-line value")
    }
    split(x, pattern, ...)
  }, .package = "cli")
  expect_identical(._kv_lines(x, width = 50), reference)
})

test_that("numeric P cells only refine threshold candidates", {
  x <- c(rep(.28, 256L), .0499999, .009999999, .05, .01, .0002, NA_real_)
  withr::local_options(cli.num_colors = 0)
  expected <- ._p_cells(x)
  fn <- ._p_cells
  env <- new.env(parent = environment(fn))
  env$._pr_decimal_number <- function(text) {
    if (length(text) > 2L) stop("reparsed unrelated numeric P values")
    ._pr_decimal_number(text)
  }
  environment(fn) <- env
  expect_identical(fn(x), expected)
})

test_that("console tables copy only the visible rows of a data.table", {
  skip_if_not_installed("data.table")
  d <- data.frame(term = letters[1:12], value = 1:12)
  table <- data.table::as.data.table(d)
  fn <- pr_table
  env <- new.env(parent = environment(fn))
  env$as.data.frame <- function(x, ...) {
    if (inherits(x, "data.table") && nrow(x) > 3L) stop("copied hidden data.table rows")
    base::as.data.frame(x, ...)
  }
  environment(fn) <- env
  expect_identical(capture.output(fn(table, n = 3L, rownames = TRUE)),
                   capture.output(pr_table(d, n = 3L, rownames = TRUE)))
})

test_that("console table column selection uses one width prefix", {
  d <- as.data.frame(setNames(rep(list(c("a", "b")), 40L), paste0("v", 1:40)))
  fn <- pr_table
  env <- new.env(parent = environment(fn))
  env$sum <- function(x, ...) {
    if (identical(substitute(x), quote(col_w[c(keep, j)]))) stop("resummed selected column widths")
    base::sum(x, ...)
  }
  environment(fn) <- env
  for (width in c(34L, 200L)) {
    expect_identical(capture.output(fn(d, width = width)), capture.output(pr_table(d, width = width)))
  }
})

test_that("console escaping narrows replacements to affected fields", {
  fn <- ._pr_escape
  env <- new.env(parent = environment(fn))
  env$gsub <- function(pattern, replacement, x, ...) {
    if (length(x) > 3L) stop("reprocessed clean fields")
    base::gsub(pattern, replacement, x, ...)
  }
  environment(fn) <- env
  text <- stats::setNames(c("a\nb", "a\\nb", "a\tb", rep(c("plain", NA), 2048)), seq_len(4099L))
  expected <- text
  expected[c(1L, 3L)] <- c("a\\nb", "a\\tb")
  expect_identical(fn(text), expected)
  matrix <- matrix(c("a\nb", "x"), nrow = 1L)
  expect_identical(fn(matrix), gsub("\n", "\\n", matrix, fixed = TRUE))
})

test_that("console table reparses only potential rounded zeros", {
  fn <- pr_table
  env <- new.env(parent = environment(fn))
  env$._pr_decimal_number <- function(text) {
    if (length(text) > 3L) stop("reparsed regular table values")
    ._pr_decimal_number(text)
  }
  environment(fn) <- env
  d <- data.frame(v = c(1e-100, -1e-100, seq_len(2000L) / 3, NA, Inf))
  for (decimal in c(".", ",")) {
    withr::local_options(OutDec = decimal)
    output <- capture.output(fn(d, width = 80L, n = NULL))
    expect_identical(output, capture.output(pr_table(d, width = 80L, n = NULL)))
    expect_true(all(grepl("e-100", output[3:4], fixed = TRUE)))
  }
})

test_that("repeated console P value text is parsed once per distinct value", {
  keys <- c("<.05", ">0.8", "0.0099999999999999999", "N/A", NA, "  1e-4", "<1e-999")
  fn <- ._p_cells
  env <- new.env(parent = environment(fn))
  env$grepl <- function(pattern, x, ...) {
    if (length(x) > 1024L) stop("parsed each repeated p string")
    base::grepl(pattern, x, ...)
  }
  environment(fn) <- env
  for (colors in c(1L, 256L)) {
    withr::local_options(cli.num_colors = colors)
    expect_identical(fn(rep(keys, 400L)), rep(._p_cells(keys), 400L))
  }
})

test_that("numeric console P cells skip textual operator lookups", {
  fn <- ._p_cells
  env <- new.env(parent = environment(fn))
  env[["%in%"]] <- function(x, table) {
    if (length(x) > 128L && is.character(x)) stop("checked text operators for numeric p values")
    base::`%in%`(x, table)
  }
  environment(fn) <- env
  x <- rep(c(0, .001, .0499, .05, .25, NA, NaN, 1), 200L)
  for (colors in c(1L, 256L)) {
    withr::local_options(cli.num_colors = colors)
    expect_identical(fn(x), ._p_cells(x))
  }
})

test_that("console tables create a highlight style only for visible coloured rows", {
  original <- cli::make_ansi_style
  calls <- 0L
  testthat::local_mocked_bindings(make_ansi_style = function(...) {
    args <- list(...)
    if (length(args) && identical(args[[1L]], "#FFFF99")) calls <<- calls + 1L
    original(...)
  }, .package = "cli")
  d <- data.frame(x = 1:6)
  withr::local_options(cli.num_colors = 1L)
  invisible(capture.output(pr_table(d, highlight = 2L)))
  expect_identical(calls, 0L)
  withr::local_options(cli.num_colors = 256L)
  invisible(capture.output(pr_table(d, highlight = 6L, n = 3L)))
  expect_identical(calls, 0L)
  output <- capture.output(pr_table(d, highlight = 2L, n = 3L))
  expect_identical(calls, 1L)
  expect_match(output[4L], "\033", fixed = TRUE)
})

test_that("complete ordinary console values skip a full missing mask", {
  fn <- ._as_text
  env <- new.env(parent = environment(fn))
  env$is.na <- function(x) {
    if (length(x) > 100L) stop("allocated a missing mask")
    base::is.na(x)
  }
  environment(fn) <- env
  for (x in list(rep("plain", 512L), rep(c(TRUE, FALSE), 256L), (1:512) / 3)) {
    expect_identical(fn(x), ._as_text(x))
  }
  expect_identical(fn(c(1, NA, NaN)), c("1", NA, NA))
  expect_identical(fn(factor(c("a", NA), exclude = NULL)), c("a", "<NA>"))
})

test_that("console table computes visible highlight rows at most once", {
  fn <- pr_table
  env <- new.env(parent = environment(fn))
  rows <- 0L
  d <- data.frame(x = seq_len(200L))
  env[["%in%"]] <- function(x, table) {
    if (identical(x, seq_len(100L))) {
      rows <<- rows + 1L
      if (rows > 1L) stop("matched all visible highlights again")
    }
    base::`%in%`(x, table)
  }
  environment(fn) <- env
  withr::local_options(cli.num_colors = 1L)
  expect_identical(capture.output(fn(d, n = 100L, highlight = c(3L, 115L), indent = 0L)),
    capture.output(pr_table(d, n = 100L, highlight = c(3L, 115L), indent = 0L)))
  expect_lte(rows, 1L)
})

test_that("console tables use the missing mask from formatted ordinary text", {
  fn <- pr_table
  env <- new.env(parent = environment(fn))
  d <- data.frame(text = c("ok", NA, "NA", "end"),
    f = factor(c("ok", NA, "NA", "end"), exclude = NULL))
  env$is.na <- function(x) {
    call <- sys.call()
    if (identical(x, d$text) && identical(call[[2L]], quote(v))) {
      stop("rescanned the source text column")
    }
    base::is.na(x)
  }
  environment(fn) <- env
  for (colors in c(1L, 256L)) {
    withr::local_options(cli.num_colors = colors)
    expect_identical(capture.output(fn(d)), capture.output(pr_table(d)))
  }
})

test_that("sparklines summarize ordinary factors from codes", {
  withr::local_options(width = 120L)
  x <- factor(c("z", "", NA, "z", "a", NA),
              levels = c("z", "unused", "", NA, "a"), exclude = NULL,
              ordered = TRUE)
  is.na(x)[6L] <- TRUE
  d <- data.frame(x = x)
  fn <- pr_spark
  env <- new.env(parent = environment(fn))
  env$table <- function(...) stop("built a full factor frequency table")
  environment(fn) <- env
  out <- cli::ansi_strip(utils::capture.output(fn(d, bins = 3)))
  expect_match(out, "5 levels \u00b7 top z (40.0%)", fixed = TRUE)
  expect_match(out, "NA 16.7%", fixed = TRUE)
  class(d$x) <- c("custom_ordered", class(d$x))
  expect_identical(out, cli::ansi_strip(utils::capture.output(pr_spark(d, bins = 3))))

  unique <- data.frame(x = factor(letters[1:6], levels = rev(letters[1:6])))
  expect_match(utils::capture.output(fn(unique, bins = 3)), "6 unique values", fixed = TRUE)
})

test_that("printed boxes retain CRLF text and empty lines", {
  withr::local_options(width = 80L, cli.num_colors = 8L)
  show <- function(text) capture.output(pr_box(cli::col_red(text), header = "Input"))
  expect_identical(show("first\r\n\r\nsecond\r\n"), show("first\n\nsecond\n"))
  out <- cli::ansi_strip(show("first\r\nsecond"))
  expect_true(any(grepl("first", out, fixed = TRUE)))
  expect_true(any(grepl("second", out, fixed = TRUE)))
})

test_that("tree counts respect their grouping with a comma decimal mark", {
  x <- list(table = data.frame(x = rep(1L, 1001L)), nested = as.list(seq_len(1002L)))
  show <- function(...) cli::ansi_strip(capture.output(pr_tree(x, ...)))
  expected <- show(max_depth = 2L, max_items = 2L)
  truncated <- show(max_depth = 2L, max_items = 2L, max_lines = 2L)
  withr::local_options(OutDec = ",")
  expect_silent(actual <- show(max_depth = 2L, max_items = 2L))
  expect_identical(actual, expected)
  expect_identical(show(max_depth = 2L, max_items = 2L, max_lines = 2L), truncated)
  expect_true(any(grepl("1,001", actual, fixed = TRUE)))
})

test_that("nested sparkline columns measure missing cells rather than columns", {
  nested <- tibble::tibble(a = c(1, NA, 3), b = 1:3)
  d <- tibble::tibble(values = nested, matrix = matrix(c(1, NA, 3, NA, 5, 6), ncol = 2L))
  out <- cli::ansi_strip(capture.output(pr_spark(d)))
  expect_match(out[1L], "NA 16.7%", fixed = TRUE)
  expect_match(out[2L], "NA 33.3%", fixed = TRUE)
})

test_that("tree matrix type abbreviations avoid flattening cells", {
  values <- list(matrix(1:100, 10L), matrix(c(TRUE, NA), 1L),
    structure(matrix(1:100, 10L), class = "Date"),
    structure(matrix(rep(c(1L, 2L), 50L), 10L), levels = c("x", "y"), class = "factor"))
  expected <- lapply(values, ._obj_desc)
  fn <- ._obj_desc
  env <- new.env(parent = environment(fn))
  env$as.vector <- function(x, ...) {
    if (!is.null(dim(x))) stop("flattened the tree matrix")
    base::as.vector(x, ...)
  }
  environment(fn) <- env
  expect_identical(lapply(values, fn), expected)
  expect_match(expected[[1L]], "int matrix", fixed = TRUE)
})

test_that("hidden tree branches do not format their child names", {
  x <- list(hidden = as.list(stats::setNames(seq_len(1001L), paste0("column", seq_len(1001L)))))
  expected <- capture.output(pr_tree(x, max_lines = 1L, max_items = 1000L))
  fn <- pr_tree
  env <- new.env(parent = environment(fn))
  env$._pr_escape <- function(text) {
    if (length(text) > 10L) stop("formatted names in a hidden tree branch")
    ._pr_escape(text)
  }
  environment(fn) <- env
  expect_identical(capture.output(fn(x, max_lines = 1L, max_items = 1000L)), expected)
  expect_match(tail(expected, 1L), "1,002 more lines", fixed = TRUE)
})

test_that("notes share one console width across wrapped lines", {
  withr::local_options(cli.width = 34L, cli.num_colors = 8L)
  number <- 12L
  msg <- c("first line {number}", "", "a second line with some longer text", cli::col_red("styled"))
  expected <- capture.output(pr_note(msg, .envir = environment()))
  fn <- pr_note
  env <- new.env(parent = environment(fn))
  reads <- 0L
  env$console_width <- function() {
    reads <<- reads + 1L
    if (reads > 1L) stop("read console width more than once for a note")
    console_width()
  }
  environment(fn) <- env
  expect_identical(capture.output(fn(msg, .envir = environment())), expected)
  expect_identical(reads, 1L)
})

test_that("notes and key values preserve CRLF text and existing blank lines", {
  withr::local_options(cli.width = 70L, cli.num_colors = 8L)
  n <- 12L
  draws <- list(
    function(x) capture.output(pr_note(x, .envir = environment())),
    function(x) capture.output(pr_kv(list(value = x))),
    function(x) capture.output(pr_box(list(value = x)))
  )
  for (draw in draws) {
    crlf <- draw(cli::col_red("first\r\n\r\nsecond\r\n"))
    lf <- draw(cli::col_red("first\n\nsecond\n"))
    expect_identical(crlf, lf)
    expect_true(any(grepl("first", crlf, fixed = TRUE)))
    expect_true(any(grepl("second", crlf, fixed = TRUE)))
  }
  expect_match(cli::ansi_strip(capture.output(pr_note("n = {n}"))), "# n = 12", fixed = TRUE)
})

test_that("numeric sparklines avoid collecting unique values above the bin count", {
  values <- list(seq_len(4000L), rep(1:4, 1000L), c(rep(1L, 3990L), 2:11))
  expected <- lapply(values, function(x) capture.output(pr_spark(data.frame(x))))
  fn <- pr_spark
  env <- new.env(parent = environment(fn))
  env$unique <- function(x, ...) {
    if (is.numeric(x) && length(x) == 4000L && x[2L] == 2L && x[4000L] == 4000L)
      stop("collected all unique values for a binned sparkline")
    base::unique(x, ...)
  }
  environment(fn) <- env
  expect_identical(lapply(values, function(x) capture.output(fn(data.frame(x)))), expected)
})

test_that("logical sparklines count true and false values directly", {
  d <- data.frame(mixed = rep(c(TRUE, FALSE, NA), 40L),
    yes = rep(c(TRUE, NA, TRUE), 40L), no = rep(FALSE, 120L))
  expected <- capture.output(pr_spark(d))
  fn <- pr_spark
  env <- new.env(parent = environment(fn))
  env$table <- function(x, ...) {
    if (is.logical(x)) stop("built a frequency table for ordinary logical values")
    base::table(x, ...)
  }
  environment(fn) <- env
  expect_identical(capture.output(fn(d)), expected)
  expect_match(expected[1L], "top FALSE (50.0%)", fixed = TRUE)
  expect_match(expected[2L], "1 level", fixed = TRUE)
})

test_that("notes avoid ANSI splitting for separate single lines", {
  x <- c("first", "", "last")
  expected <- capture.output(pr_note(x))
  ansi_strsplit <- cli::ansi_strsplit
  local_mocked_bindings(ansi_strsplit = function(x, split, ...) {
    if (identical(x, c("first", "", "last")) && identical(split, "\n"))
      stop("split already separated console note lines")
    ansi_strsplit(x, split, ...)
  }, .package = "cli")
  expect_identical(capture.output(pr_note(x)), expected)
  expect_identical(capture.output(pr_note("first\n\nlast")), expected)
})

test_that("zero-cell nested columns have no missingness denominator", {
  d <- tibble::tibble(values = data.frame(a = numeric(), b = integer()))
  expect_match(capture.output(pr_spark(d)), "empty.*NA n/a")
  d <- tibble::tibble(values = matrix(numeric(), nrow = 3L, ncol = 0L))
  expect_match(capture.output(pr_spark(d)), "empty.*NA n/a")
})

test_that("impossible console widths fail before formatting cells", {
  d <- data.frame(id = c("a", "b"), p = c(.025, .125))
  fn <- pr_table
  env <- new.env(parent = environment(fn))
  env$._p_cells <- function(...) stop("formatted p-values before rejecting the width")
  environment(fn) <- env
  expect_error(fn(d, p_col = "p", width = 3L), "one character per required column")
  expect_length(capture.output(fn(d["id"], width = 3L)), 4L)
})

test_that("narrow console tables reuse measured P-value cell widths", {
  withr::local_options(cli.num_colors = 1L)
  d <- data.frame(id = c("aaa", "bbb"), very_long_p_value_heading = c(.025, .125))
  draw <- function() capture.output(pr_table(d, p_col = "very_long_p_value_heading", width = 15))
  expected <- draw()
  ansi_nchar <- cli::ansi_nchar
  seen <- list()
  local_mocked_bindings(ansi_nchar = function(x, type = "chars") {
    if (type == "width" && any(grepl("0.025", cli::ansi_strip(x), fixed = TRUE)))
      seen[[length(seen) + 1L]] <<- cli::ansi_strip(x)
    ansi_nchar(x, type = type)
  }, .package = "cli")
  expect_identical(draw(), expected)
  expect_length(seen, 3L)
})

test_that("plain console notes skip the CLI markup parser", {
  withr::local_options(cli.num_colors = 8L)
  n <- 2L
  text <- c("plain", "", cli::col_red("styled"), "count {n}", "{{literal}}")
  expected <- capture.output(pr_note(text))
  format_inline <- cli::format_inline
  calls <- character()
  local_mocked_bindings(format_inline = function(text, ...) {
    calls <<- c(calls, cli::ansi_strip(text))
    format_inline(text, ...)
  }, .package = "cli")
  expect_identical(capture.output(pr_note(text)), expected)
  expect_identical(calls, c("count {n}", "{{literal}}"))
})

test_that("zero visible tree lines bypass root formatting", {
  objects <- list(1:5, list(a = list(x = 1, y = 2), b = 3))
  draw <- function(fn, value) capture.output(fn(value, max_lines = 0L))
  expected <- lapply(objects, function(x) draw(pr_tree, x))
  fn <- pr_tree
  env <- new.env(parent = environment(fn))
  env$._obj_desc <- function(...) stop("formatted a wholly hidden tree root")
  environment(fn) <- env
  local_mocked_bindings(tree = function(...) stop("built a tree without visible lines"),
                         .package = "cli")
  expect_identical(lapply(objects, function(x) draw(fn, x)), expected)
})

test_that("spark histogram selection does not round clearly continuous columns", {
  d <- data.frame(fraction = seq_len(600L) / 16, many = seq_len(600L))
  expected <- capture.output(pr_spark(d))
  fn <- pr_spark
  env <- new.env(parent = environment(fn))
  env$round <- function(x, ...) {
    if (length(x) == nrow(d)) stop("rounded an entire sparkline column")
    base::round(x, ...)
  }
  environment(fn) <- env
  expect_identical(capture.output(fn(d)), expected)
})

test_that("sparse factor sparklines keep unused levels without a full table", {
  withr::local_options(width = 120L)
  value <- factor(c("z", "z", "", NA, "a", NA), levels =
    c("a", "z", "", NA, paste0("unused", seq_len(20000L))), exclude = NULL)
  is.na(value)[6L] <- TRUE
  d <- data.frame(v = value)
  fallback <- d
  class(fallback$v) <- c("custom_factor", "factor")
  fn <- pr_spark
  env <- new.env(parent = environment(fn))
  env$table <- function(...) stop("allocated a table of unused sparkline levels")
  environment(fn) <- env
  for (bins in c(3L, 8L)) {
    expected <- cli::ansi_strip(capture.output(pr_spark(fallback, bins = bins)))
    actual <- cli::ansi_strip(capture.output(fn(d, bins = bins)))
    expect_identical(actual, expected)
    expect_match(actual, "20004 levels")
  }
})

test_that("tree descriptions skip filtering absent attribute names", {
  input <- list(1, "two", TRUE, list(3L, 4))
  expected <- capture.output(pr_tree(input, max_lines = 10L))
  fn <- pr_tree
  env <- new.env(parent = environment(fn))
  env$setdiff <- function(x, y) {
    if (is.null(x)) stop("filtered an absent attribute list")
    base::setdiff(x, y)
  }
  environment(fn) <- env
  expect_identical(capture.output(fn(input, max_lines = 10L)), expected)
})

test_that("table printing converts only the displayed tibble rows", {
  d <- tibble::tibble(a = 1:2000, b = rep("entry", 2000L))
  expected <- capture.output(pr_table(d, n = 3L))
  fn <- pr_table
  env <- new.env(parent = environment(fn))
  env$as.data.frame <- function(x, ...) {
    if (inherits(x, "tbl_df") && nrow(x) > 3L) stop("converted undisplayed tibble rows")
    base::as.data.frame(x, ...)
  }
  environment(fn) <- env
  expect_identical(capture.output(fn(d, n = 3L)), expected)
})

test_that("complete sparkline columns do not allocate a missingness mask", {
  d <- data.frame(x = seq(.1, 2, length.out = 400), y = rep(c("A", "B"), 200))
  fn <- pr_spark
  env <- new.env(parent = environment(fn))
  env$is.na <- function(x) {
    if (length(x) == nrow(d)) stop("allocated complete sparkline missingness flags")
    base::is.na(x)
  }
  environment(fn) <- env
  expect_identical(capture.output(fn(d)), capture.output(pr_spark(d)))
})

test_that("complete table numeric cells skip the final missingness mask", {
  d <- data.frame(x = as.double(1:50) / 7)
  fn <- pr_table
  env <- new.env(parent = environment(fn))
  env$is.na <- function(x) {
    if (identical(x, d$x)) stop("allocated another complete numeric missingness mask")
    base::is.na(x)
  }
  environment(fn) <- env
  expect_identical(capture.output(fn(d, n = NULL)), capture.output(pr_table(d, n = NULL)))
})

test_that("ordinary print inputs skip optional class restoration checks", {
  fn <- ._pr_restore
  env <- new.env(parent = environment(fn))
  env$inherits <- function(...) stop("checked optional classes on ordinary values")
  environment(fn) <- env
  for (x in list(1:1000, letters, list(a = 1), c(a = 2), NULL))
    expect_identical(fn(x), x)
})

test_that("console escaping processes distinct repeated ASCII control labels", {
  text <- rep(c("first\nsecond", "tab\tvalue", "plain"), 800)
  names(text) <- paste0("r", seq_along(text))
  expected <- ._pr_escape(text)
  fn <- ._pr_escape
  environment(fn) <- list2env(list(gsub = function(pattern, replacement, x, ...) {
    if (length(x) > 4L) stop("repeated control escaping")
    base::gsub(pattern, replacement, x, ...)
  }), parent = environment(fn))
  expect_identical(fn(text), expected)
})

test_that("console trimming measures distinct repeated ASCII labels", {
  text <- stats::setNames(rep(c("a very long repeated label", "short", NA_character_), 500),
    paste0("r", 1:1500))
  expected <- ._pr_trim(text, 12)
  original <- cli::ansi_nchar
  local_mocked_bindings(ansi_nchar = function(x, ...) {
    if (length(x) > 4L) stop("repeated console width measurement")
    original(x, ...)
  }, .package = "cli")
  expect_identical(._pr_trim(text, 12), expected)
})

test_that("console table reuses widths of columns that fit", {
  withr::local_options(cli.num_colors = 256L)
  d <- data.frame(group = c("\u5de6", "B", NA), estimate = c(1, 2, 3))
  expected <- capture.output(pr_table(d, width = 60L))
  fn <- pr_table
  env <- new.env(parent = environment(fn))
  env$._pr_trim <- function(...) stop("measured an already fitting column")
  environment(fn) <- env
  expect_identical(capture.output(fn(d, width = 60L)), expected)
})

test_that("console table formats repeated doubles by distinct value", {
  withr::local_options(cli.num_colors = 1L, OutDec = ",")
  d <- data.frame(score = rep(c(2.125, -4.25, NA_real_, Inf, NaN), 300L))
  expected <- capture.output(pr_table(d, n = NULL, width = 23L))
  fn <- pr_table
  env <- new.env(parent = environment(fn))
  env$formatC <- function(x, ...) {
    if (length(x) > 20L) stop("formatted repeated doubles in bulk")
    base::formatC(x, ...)
  }
  environment(fn) <- env
  expect_identical(capture.output(fn(d, n = NULL, width = 23L)), expected)
})

test_that("badge styles scalar fields before recycling", {
  withr::local_options(cli.num_colors = 256L)
  key <- "group"
  value <- c("A", "B", "C")
  expected <- pr_badge(rep(key, length(value)), value)
  fn <- pr_badge
  env <- new.env(parent = environment(fn))
  chip_lengths <- integer()
  env$._chip <- function(x, ...) {
    chip_lengths <<- c(chip_lengths, length(x))
    ._chip(x, ...)
  }
  environment(fn) <- env
  expect_identical(fn(key, value), expected)
  expect_identical(chip_lengths, c(1L, 3L))
})

test_that("console tree counts hidden depth-limit siblings without reading them", {
  withr::local_options(cli.num_colors = 1L)
  x <- as.list(seq_len(1000L))
  args <- list(x = x, max_depth = 1L, max_items = 900L, max_lines = 3L)
  expected <- capture.output(do.call(pr_tree, args))
  fn <- pr_tree
  env <- new.env(parent = environment(fn))
  env[["[["]] <- function(value, i, ...) {
    if (identical(value, x) && i > 2L) stop("read hidden siblings")
    base::"[["(value, i, ...)
  }
  environment(fn) <- env
  expect_identical(capture.output(do.call(fn, args)), expected)
})

test_that("console table highlights use supplied row positions", {
  withr::local_options(cli.num_colors = 1L)
  d <- data.frame(value = seq_len(11L))
  args <- list(data = d, n = NULL, highlight = c(100, 10, 2, 2, 0), width = 30L)
  expected <- capture.output(do.call(pr_table, args))
  fn <- pr_table
  env <- new.env(parent = environment(fn))
  env$seq_len <- function(n) {
    if (identical(n, 11L)) stop("scanned displayed rows")
    base::seq_len(n)
  }
  environment(fn) <- env
  expect_identical(capture.output(do.call(fn, args)), expected)
})

test_that("empty badge vectors stay empty with and without color", {
  for (depth in c(1L, 16L, 256L)) {
    withr::local_options(cli.num_colors = depth)
    expect_identical(pr_badge(character(), integer()), character())
  }
})

test_that("console integral precision reuses complete finite values", {
  d <- data.frame(x = as.double(seq_len(100L) - 50L))
  fn <- pr_table
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, i, ...) {
    if (identical(x, d$x) && !missing(i) && is.logical(i) && all(i))
      stop("copied a complete finite console column")
    base::"["(x, i, ...)
  }
  environment(fn) <- env
  withr::local_options(cli.num_colors = 1L)
  expect_identical(capture.output(fn(d, n = NULL, width = 38)),
    capture.output(pr_table(d, n = NULL, width = 38)))
})

test_that("numeric sparklines reuse complete finite score vectors", {
  fn <- pr_spark
  env <- new.env(parent = environment(fn))
  env[["["]] <- function(x, i, ...) {
    if (identical(substitute(x), quote(num)) && is.logical(i) && all(i))
      stop("copied every finite sparkline score")
    base::"["(x, i, ...)
  }
  environment(fn) <- env
  d <- data.frame(x = seq(-2.5, 7.5, length.out = 1001L))
  expect_identical(capture.output(fn(d)), capture.output(pr_spark(d)))
  d$x[c(1, 4)] <- c(NA, Inf)
  expect_identical(capture.output(fn(d)), capture.output(pr_spark(d)))
})

test_that("nonnumeric console P-value cells skip decimal parsing", {
  fn <- ._p_cells
  env <- new.env(parent = environment(fn))
  env$gsub <- function(pattern, replacement, x, ...) {
    if (identical(substitute(x), quote(mantissa))) stop("parsed absent decimal tokens")
    base::gsub(pattern, replacement, x, ...)
  }
  environment(fn) <- env
  x <- c(" unknown ", "test omitted", NA_character_, "invalid p", "\t")
  expect_identical(fn(x), ._p_cells(x))
})

test_that("short wrapped console lines skip per-line expansion", {
  fn <- ._pr_wrap
  env <- new.env(parent = environment(fn))
  env$lapply <- function(X, FUN, ...) {
    if (identical(substitute(X), quote(lines))) stop("expanded already fitting console lines individually")
    base::lapply(X, FUN, ...)
  }
  environment(fn) <- env
  for (value in list(c("x y z", "b c", "null text"), c("abc", strrep("a", 17L)),
                     c("simple", strrep("\u4e2d", 17L)), character())) {
    expect_identical(fn(value, 8), ._pr_wrap(value, 8))
  }
})

test_that("plain P-value text does not parse absent bound operators", {
  fn <- ._p_cells
  env <- new.env(parent = environment(fn))
  env$sub <- function(pattern, replacement, x, ...) {
    if (identical(substitute(pattern), quote(paste0("^", bound, "[\\h\\v]*"))) &&
        identical(substitute(x), quote(parsed))) stop("removed P-value operator prefixes from plain numbers")
    base::sub(pattern, replacement, x, ...)
  }
  environment(fn) <- env
  for (x in list(c("1", ".02", "unknown", "3e-4", NA), c(".051", "<.05", ">=0", "<.001"))) {
    expect_identical(fn(x), ._p_cells(x))
  }
})

test_that("console key labels use one display alignment batch", {
  keys <- c("group", "\u5206\u7ec4", "long coefficient name")
  x <- stats::setNames(list("A\nB", 1.2, c(2L, 3L)), keys)
  expected <- ._kv_lines(x, width = 18)
  original <- cli::ansi_align
  local_mocked_bindings(ansi_align = function(x, width, ...) {
    if (length(x) == 1L) stop("aligned each console key separately")
    original(x, width, ...)
  }, .package = "cli")
  expect_identical(._kv_lines(x, width = 18), expected)
})

test_that("complete classed console text skips empty missing replacements", {
  fn <- ._as_text
  env <- new.env(parent = environment(fn))
  env[["[<-"]] <- function(x, i, ..., value) {
    if (identical(substitute(i), quote(missing)) && !any(i))
      stop("replaced an empty set of missing console labels")
    base::"[<-"(x, i, ..., value = value)
  }
  environment(fn) <- env
  for (x in list(as.Date("2020-01-01") + 0:5, factor(c("A", NA), exclude = NULL),
                 factor(c("B", NA)), as.Date(c(NA, 0), origin = "1970-01-01"))) {
    expect_identical(fn(x), ._as_text(x))
  }
})

test_that("console sparklines use a single maximum per bin count vector", {
  d <- data.frame(x = seq_len(50))
  fn <- pr_spark
  env <- new.env(parent = environment(fn))
  calls <- 0L
  env$max <- function(..., na.rm = FALSE) {
    if (identical(substitute(list(...))[[2L]], quote(counts))) {
      calls <<- calls + 1L
      if (calls > 1L) stop("searched the same sparkline bins twice")
    }
    base::max(..., na.rm = na.rm)
  }
  environment(fn) <- env
  expect_identical(capture.output(fn(d)), capture.output(pr_spark(d)))
  expect_identical(calls, 1L)
})

test_that("decimal console p values skip irrelevant scientific text substitutions", {
  withr::local_options(cli.num_colors = 1L)
  fn <- ._p_cells
  environment(fn) <- list2env(list(sub = function(pattern, replacement, x, ...) {
    if (pattern %in% c("^.*[eE]", "[eE].*$") && any(!grepl("[eE]", x)))
      stop("parsed every console p value as scientific notation")
    base::sub(pattern, replacement, x, ...)
  }), parent = environment(fn))
  values <- c(".049", "0.05", "< 1e-3", ">=2E-3", "missing", "<0.001", NA, "0e20000")
  expect_identical(fn(values), ._p_cells(values))
  expect_identical(fn(values[1:2]), c(".049*", "0.05"))
})

test_that("zero-decimal console display skips probing whole-number equality", {
  withr::local_options(cli.num_colors = 1L)
  d <- data.frame(name = letters[1:5], estimate = c(-.00002, 0, 2.5, NA, 15.75))
  fn <- pr_table
  environment(fn) <- list2env(list(round = function(x, ...) {
    if (identical(substitute(x), quote(fin)))
      stop("rounded every number to infer explicitly zero decimals")
    base::round(x, ...)
  }), parent = environment(fn))
  expect_identical(capture.output(fn(d, digits = 0L)), capture.output(pr_table(d, digits = 0L)))
})

test_that("integer console table highlights need no floating-point validation", {
  withr::local_options(cli.num_colors = 1L)
  d <- data.frame(label = letters[1:6], score = c(3, 4, 2, 1, NA, 8))
  fn <- pr_table
  environment(fn) <- list2env(list(trunc = function(x, ...) {
    if (is.integer(x) && identical(substitute(x), quote(highlight)))
      stop("rounded integer console highlight positions")
    base::trunc(x, ...)
  }), parent = environment(fn))
  at <- c(0L, 3L, 6L, 100L, 3L)
  expect_identical(capture.output(fn(d, highlight = at)), capture.output(pr_table(d, highlight = at)))
  expect_error(fn(d, highlight = -1L), "non-negative whole row")
  expect_error(fn(d, highlight = 1.25), "non-negative whole row")
})

test_that("complete numeric sparkline values skip full finite masks", {
  d <- data.frame(value = seq(-2.3, 6.7, length.out = 120L))
  fn <- pr_spark
  environment(fn) <- list2env(list(is.finite = function(x) {
    if (identical(substitute(x), quote(num)) && identical(x, d$value) &&
        !anyNA(x) && all(base::is.finite(x))) stop("allocated a finite mask for complete sparkline values")
    base::is.finite(x)
  }), parent = environment(fn))
  draw <- function(f) capture.output(f(d))
  expect_identical(draw(fn), draw(pr_spark))
  d$value[1:3] <- c(NA_real_, -Inf, Inf)
  expect_identical(draw(fn), draw(pr_spark))
})

test_that("complete console table columns skip finite row masks", {
  d <- data.frame(value = c(-1.01, 3.15, 0, 4.2, 2.001))
  fn <- pr_table
  environment(fn) <- list2env(list(is.finite = function(x) {
    if (identical(x, d$value) && identical(substitute(x), quote(v)) && !anyNA(x) && all(base::is.finite(x)))
      stop("allocated a finite mask for a complete console table column")
    base::is.finite(x)
  }), parent = environment(fn))
  draw <- function(f) capture.output(f(d, n = NULL, width = 60))
  expect_identical(draw(fn), draw(pr_table))
  d$value[2L] <- Inf
  expect_identical(draw(fn), draw(pr_table))
})

test_that("mixed tree siblings only format missing names", {
  value <- setNames(as.list(seq_len(30L)), paste0("col", seq_len(30L)))
  names(value)[c(2L, 8L)] <- c("", NA_character_)
  fn <- pr_tree
  environment(fn) <- list2env(list(sprintf = function(fmt, ...) {
    items <- list(...)
    if (identical(fmt, "[[%d]]") && length(items[[1L]]) > 2L)
      stop("formatted positions for already named siblings")
    base::sprintf(fmt, ...)
  }), parent = environment(fn))
  expect_identical(capture.output(fn(value, max_items = 24L)),
    capture.output(pr_tree(value, max_items = 24L)))
})

test_that("atomic tree previews skip formatting absent names", {
  names <- c("label", "", NA_character_, "x[1]")
  d <- list(elements = setNames(seq_along(names), names))
  fn <- ._obj_desc
  mock <- ._pr_escape
  environment(fn) <- list2env(list(._pr_escape = function(x, ...) {
    if (identical(x, names)) stop("formatted absent atomic preview names")
    mock(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(d$elements), ._obj_desc(d$elements))
})

test_that("constant numeric sparklines avoid rematching one bin", {
  d <- data.frame(x = rep(8, 6000L))
  fn <- pr_spark
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (length(x) == 6000L && identical(table, 8)) stop("rematched every value of a constant sparkline")
    base::match(x, table, ...)
  }), parent = environment(fn))
  expect_identical(capture.output(fn(d)), capture.output(pr_spark(d)))
})

test_that("complete factor sparkline bins reuse existing counts", {
  d <- data.frame(x = ordered(rep(c("c", "a", "b"), 80L), levels = c("a", "b", "c")))
  fn <- pr_spark
  environment(fn) <- list2env(list(integer = function(length = 0L) {
    if (identical(substitute(length), quote(k))) stop("allocated a second vector of sparkline factor counts")
    base::integer(length)
  }), parent = environment(fn))
  expect_identical(capture.output(fn(d)), capture.output(pr_spark(d)))
})

test_that("console numeric probability formatting reuses valid value flags", {
  x <- c(0, .0004, .04999, .8, NA_real_)
  fn <- ._p_cells
  n <- 0L
  environment(fn) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(v)) || identical(substitute(x), quote(num))) {
      n <<- n + 1L
      if (n > 1L) stop("rescanned numeric probability missingness")
    }
    base::is.na(x)
  }), parent = environment(fn))
  expect_identical(fn(x), ._p_cells(x))
})

test_that("constant sparkline spreads skip per-measurement inequality flags", {
  d <- data.frame(x = rep(8.125, 500L))
  fn <- pr_spark
  environment(fn) <- list2env(list("!=" = function(e1, e2) {
    if (identical(substitute(e1), quote(shape)))
      stop("scanned every measurement for constant sparkline spread")
    base::"!="(e1, e2)
  }), parent = environment(fn))
  expect_identical(capture.output(fn(d)), capture.output(pr_spark(d)))
})

test_that("factor sparklines sort only their displayed largest counts", {
  codes <- rep(seq_len(200L), times = rep(1:9, length.out = 200L))
  d <- data.frame(group = factor(codes, levels = seq_len(260L)))
  fn <- pr_spark
  environment(fn) <- list2env(list(sort = function(x, ...) {
    if (identical(substitute(x), quote(counts)) && length(x) == 200L)
      stop("fully sorted the counts of a wide sparkline factor")
    base::sort(x, ...)
  }), parent = environment(fn))
  render <- function(f) cli::ansi_strip(utils::capture.output(f(d, bins = 4)))
  expect_identical(render(fn), render(pr_spark))
  expect_match(paste(render(fn), collapse = " "), "260 levels.*top 9")
})

test_that("finite numeric sparkline data reuse checked histogram endpoints", {
  x <- seq(0.031, 10.031, length.out = 1000L)
  d <- data.frame(series = x)
  reads <- 0L
  fn <- pr_spark
  environment(fn) <- list2env(list(min = function(value, ...) {
    if (identical(value, x)) {
      reads <<- reads + 1L
      if (reads > 1L) stop("recomputed the bounds of a complete numeric sparkline")
    }
    base::min(value, ...)
  }), parent = environment(fn))
  expect_identical(utils::capture.output(fn(d)), utils::capture.output(pr_spark(d)))
  expect_identical(reads, 1L)
})

test_that("logical table highlights do not need sorting and deduplication", {
  d <- data.frame(id = letters[1:6], score = 1:6)
  fn <- pr_table
  environment(fn) <- list2env(list(sort = function(x, ...) {
    if (identical(x, c(2L, 4L))) stop("resorted logical table highlight positions")
    base::sort(x, ...)
  }), parent = environment(fn))
  flags <- c(FALSE, TRUE, FALSE, TRUE, FALSE, TRUE)
  draw <- function(f) utils::capture.output(f(d, highlight = flags, n = 4L))
  expect_identical(draw(fn), draw(pr_table))
})

test_that("complete console wrapping skips replacement of missing text", {
  fn <- ._pr_wrap
  environment(fn) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(text)) && !anyNA(x))
      stop("allocated a missing mask before wrapping complete text")
    base::is.na(x)
  }), parent = environment(fn))
  x <- c("alpha beta gamma", "two words")
  expect_identical(fn(x, width = 8), ._pr_wrap(x, width = 8))
  expect_identical(fn(c(x, NA), width = 8), ._pr_wrap(c(x, NA), width = 8))
})

test_that("complete console labels skip missing replacements", {
  fn <- pr_table
  environment(fn) <- list2env(list(ifelse = function(test, yes, no) {
    if (identical(substitute(test), quote(is.na(txt))) && !any(test))
      stop("rebuilt complete text cells")
    base::ifelse(test, yes, no)
  }), parent = environment(fn))
  d <- data.frame(field = c("a", "b", ""), value = c(1L, 2L, 3L))
  expect_identical(capture.output(fn(d, width = 60)), capture.output(pr_table(d, width = 60)))
  d$field[2L] <- NA_character_
  expect_identical(capture.output(fn(d, width = 60)), capture.output(pr_table(d, width = 60)))
})

test_that("same-sign console numbers use scalar smallest magnitudes", {
  fn <- pr_table
  environment(fn) <- list2env(list(abs = function(x) {
    if (identical(substitute(x), quote(fin[fin != 0]))) stop("sliced a same-sign console column")
    base::abs(x)
  }), parent = environment(fn))
  d <- data.frame(x = c(.5, 1e-7, .25), y = c(-.5, -1e-7, -.25))
  expect_identical(capture.output(fn(d, n = NULL, width = 75)), capture.output(pr_table(d, n = NULL, width = 75)))
})

test_that("complete character sparklines retain their value vector", {
  fn <- pr_spark
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(v)) && identical(substitute(i), quote(!missing)) &&
        length(i) == 1L && isTRUE(i) && is.character(x)) stop("copied complete sparkline categories")
    base::"["(x, i, ...)
  }), parent = environment(fn))
  d <- data.frame(cat = rep(c("low", "mid", "high"), 40L))
  expect_identical(capture.output(fn(d)), capture.output(pr_spark(d)))
  d$cat[1L] <- NA_character_
  expect_identical(capture.output(fn(d)), capture.output(pr_spark(d)))
})

test_that("integer sparkline bins skip whole-number rescreening", {
  fn <- pr_spark
  environment(fn) <- list2env(list(round = function(x, ...) {
    if (identical(substitute(x), quote(x)) || identical(substitute(x), quote(probe)))
      stop("rounded integer sparkline observations")
    base::round(x, ...)
  }), parent = environment(fn))
  d <- data.frame(x = rep(c(1L, 3L, 9L, NA_integer_), 40L))
  expect_identical(capture.output(fn(d)), capture.output(pr_spark(d)))
})

test_that("date sparklines reuse endpoints for bins and captions", {
  fn <- pr_spark
  environment(fn) <- list2env(list(min = function(x, ...) {
    if (identical(substitute(x), quote(x)) && is.double(x) && length(x) > 1L)
      stop("scanned date bounds again during binning")
    base::min(x, ...)
  }), parent = environment(fn))
  d <- data.frame(day = as.Date("2024-10-01") + c(0, 2, 3, 6, NA))
  d$time <- as.POSIXct("2024-10-01 07:00:00", tz = "Asia/Shanghai") + c(0, 9, 12, 55, NA)
  expect_identical(capture.output(fn(d)), capture.output(pr_spark(d)))
})

test_that("factor identifier sparklines use the maximum count", {
  fn <- pr_spark
  environment(fn) <- list2env(list(">" = function(e1, e2) {
    if (identical(substitute(e1), quote(counts))) stop("dense flags for factor sparkle counts")
    base::">"(e1, e2)
  }), parent = environment(fn))
  d <- data.frame(id = factor(rep(letters[1L:26L], 1L)))
  expect_identical(capture.output(fn(d, bins = 5L)), capture.output(pr_spark(d, bins = 5L)))
  expect_match(paste(capture.output(fn(d, bins = 5L)), collapse = " "), "26 unique values")
})

test_that("console tree reuses the standard attribute exclusion list", {
  fn <- pr_tree
  environment(fn) <- list2env(list(attr = function(x, which, ...) {
    if (identical(which, "S7_class") && is.atomic(x) && !is.object(x))
      stop("looked up an absent S7 descriptor for a tree leaf")
    base::attr(x, which, ...)
  }), parent = environment(fn))
  d <- list(first = structure(2L, note = "alpha"), second = structure(c(1, 2), note = "beta"))
  expect_identical(capture.output(fn(d)), capture.output(pr_tree(d)))
})

test_that("wide tree children avoid growing the shown child vector", {
  f <- pr_tree
  environment(f) <- list2env(list(c = function(...) {
    if (identical(as.list(substitute(list(...)))[-1L], alist(kids, kid)))
      stop("grew the console tree child vector one at a time")
    base::c(...)
  }), parent = environment(f))
  d <- stats::setNames(as.list(1:200), paste0("child", seq_len(200L)))
  for (cap in c(0L, 6L, 30L, Inf)) {
    ref <- capture.output(pr_tree(d, max_items = 150L, max_lines = cap))
    expect_identical(capture.output(f(d, max_items = 150L, max_lines = cap)), ref)
  }
})

test_that("large P-value columns bypass near-cutoff rounding flags", {
  f <- ._p_cells
  environment(f) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(v < 0.001)) && !any(x))
      stop("looked for tiny values in a large P-value column")
    base::which(x, ...)
  }), parent = environment(f))
  v <- c(.15, .35, .45, .98)
  expect_identical(f(v), ._p_cells(v))
  expect_identical(f(c(.0002, .0099, .0499)), ._p_cells(c(.0002, .0099, .0499)))
})

test_that("repeated labels without width overflow keep their original vector", {
  f <- ._pr_trim
  environment(f) <- list2env(list("[<-" = function(x, i, ..., value) {
    if (length(x) == 1400L && is.character(x) && all(nchar(x) < 20L))
      stop("expanded complete repeat labels after a width check")
    if (missing(i)) base::"[<-"(x, , ..., value = value) else base::"[<-"(x, i, ..., value = value)
  }), parent = environment(f))
  x <- stats::setNames(rep(c("first", "second"), 700L), seq_len(1400L))
  expect_identical(f(x, width = 20L), x)
  x2 <- rep(c("a", strrep("b", 25L)), 700L)
  expect_identical(f(x2, width = 12L), ._pr_trim(x2, width = 12L))
})

test_that("fitting repeated console labels defer reverse lookup", {
  fn <- ._pr_trim
  environment(fn) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(text)) && max(nchar(x)) <= 10L)
      stop("matched repeated text needing no trimming")
    base::match(x, table, ...)
  }), parent = environment(fn))
  x <- setNames(rep(c("plain", "small"), 1000L), paste0("k", 1:2000))
  expect_identical(fn(x, 10L), x)
  y <- setNames(rep(c("small", strrep("z", 25)), 1000L), names(x))
  expect_identical(fn(y, 10L), ._pr_trim(y, 10L))
})

test_that("ordinary bare text retains its existing missing strings", {
  fn <- ._as_text
  environment(fn) <- list2env(list("as.character" = function(x, ...) {
    if (is.character(x) && is.null(attributes(x))) stop("unnecessary as.character in ._as_text")
    base::as.character(x, ...)
  }), parent = environment(fn))
  x <- rep(c("NA", NA_character_, "plain", "论文"), 200L)
  expect_identical(fn(x), x)
  expect_identical(fn(setNames(x, seq_along(x))), unname(x))
  expect_identical(fn(factor(c("a", NA), exclude = NULL)), c("a", "<NA>"))
})

test_that("complete factor console labels bypass a second missing mask", {
  fn <- ._as_text
  environment(fn) <- list2env(list("is.na" = function(x) {
    if (identical(substitute(x), quote(text)) && !anyNA(x)) stop("unnecessary is.na in ._as_text")
    base::is.na(x)
  }), parent = environment(fn))
  expect_identical(fn(factor(c("z", "a", "z"))), c("z", "a", "z"))
  f <- structure(c(1L, 2L, NA_integer_), levels = c("z", NA_character_), class = "factor")
  expect_identical(fn(f), c("z", "<NA>", NA_character_))
})

test_that("complete key-value fields are not sliced after validation", {
  fn <- ._kv_lines
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (is.logical(i) && all(i) && identical(substitute(i), quote(keep))) stop("unnecessary [ in ._kv_lines")
    base::"["(x, i, ...)
  }), parent = environment(fn))
  withr::local_options(cli.num_colors = 1L)
  expect_identical(fn(list(a = "one", longer = 10L), width = 65L),
                   ._kv_lines(list(a = "one", longer = 10L), width = 65L))
  expect_identical(fn(list(a = "one", gone = NULL, longer = 10L), width = 65L),
                   fn(list(a = "one", longer = 10L), width = 65L))
})

test_that("a complete headline keeps all converted parts without slicing", {
  fn <- pr_head
  environment(fn) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(parts)) && is.logical(i) && all(i)) stop("unnecessary [ in pr_head")
    base::"["(x, i, ...)
  }), parent = environment(fn))
  withr::local_options(cli.num_colors = 1L)
  expect_identical(capture.output(fn("sample", "first", 8L)), capture.output(pr_head("sample", "first", 8L)))
  expect_identical(capture.output(fn("sample", "", "first", NA_character_, 8L)),
                   capture.output(pr_head("sample", "first", 8L)))
})

test_that("short ordinary lines bypass full ANSI word wrapping", {
  original <- cli::ansi_strwrap
  local_mocked_bindings(ansi_strwrap = function(x, ...) {
    if (identical(x, "alpha beta")) stop("wrapped a short ordinary line")
    original(x, ...)
  }, .package = "cli")
  expect_identical(._pr_wrap("alpha beta", 12L, exdent = 2L), "alpha beta")
  expect_identical(._pr_wrap("alpha  beta", 18L), as.character(original("alpha  beta", width = 18L)))
  expect_equal(paste0(._pr_wrap(strrep("论", 4L), 4L), collapse = ""), strrep("论", 4L))
})

test_that("plain console P-value stars use one output vector", {
  fn <- ._p_cells
  environment(fn) <- list2env(list("ifelse" = function(test, yes, no) {
    if (identical(substitute(test), quote(strong))) stop("unnecessary ifelse in ._p_cells")
    base::ifelse(test, yes, no)
  }), parent = environment(fn))
  withr::local_options(cli.num_colors = 1L)
  x <- c(.0001, .002, .04, .5, NA)
  expect_identical(fn(x), c("<0.001***", "0.002**", "0.040*", "0.500", "NA"))
  expect_identical(fn(c("0.0499", "<0.001", ">0.05")), c("0.0499*", "<0.001***", ">0.05"))
})

test_that("console factor descriptions reuse their computed missing flags", {
  fn <- ._obj_desc
  environment(fn) <- list2env(list("ifelse" = function(test, yes, no) {
    if (identical(substitute(test), quote(is.na(first)))) stop("unnecessary ifelse in ._obj_desc")
    base::ifelse(test, yes, no)
  }), parent = environment(fn))
  x <- structure(c(1L, 2L, NA_integer_), levels = c("x", NA_character_), class = "factor")
  expect_identical(fn(x), ._obj_desc(x))
  expect_match(fn(x), "x")
  expect_match(fn(x), "NA")
})

test_that("console descriptions only interpolate labels for matched codes", {
  fn <- ._obj_desc
  environment(fn) <- list2env(list("sprintf" = function(fmt, ...) {
    if (identical(fmt, "%s [%s]") && length(list(...)[[1L]]) > 1L) stop("unnecessary sprintf in ._obj_desc")
    base::sprintf(fmt, ...)
  }), parent = environment(fn))
  x <- haven::labelled(c(1, 4, 5, NA), c(y = 1))
  expect_identical(fn(x), ._obj_desc(x))
  expect_match(fn(x), "1 \\[y\\]")
  x <- haven::labelled(c(2, 3, 4, NA), c(y = 1))
  expect_identical(fn(x), ._obj_desc(x))
})

test_that("nonsignificant console P-values bypass colour replacement", {
  withr::local_options(cli.num_colors = 256L)
  original <- cli::col_red
  local_mocked_bindings(col_red = function(x) {
    if (!length(x)) stop("coloured a zero-length P-value subset")
    original(x)
  }, .package = "cli")
  expect_identical(cli::ansi_strip(._p_cells(c(.2, .6, NA))), c("0.200", "0.600", "NA"))
  expect_identical(cli::ansi_strip(._p_cells(c(.001, .06, .0002))), c("0.001", "0.060", "<0.001"))
})

test_that("nonsignificant ordinary p-value columns require no row classifications", {
  fn <- ._p_cells
  environment(fn) <- list2env(list("is.na" = function(x) {
    if (identical(substitute(x), quote(num)) && length(x) > 100L) stop("unexpected is.na in ._p_cells")
    base::is.na(x)
  }), parent = environment(fn))
  x <- stats::setNames(rep(c(.05, .3, .89), 180L), paste0("g", 1:540))
  for (colors in c(1L, 256L)) {
    withr::local_options(cli.num_colors = colors)
    expect_identical(fn(x), ._p_cells(x))
  }
  expect_identical(fn(c(.04, .05, NA)), ._p_cells(c(.04, .05, NA)))
})

test_that("invalid complete text cells do not classify each value as missing", {
  fn <- ._p_cells
  environment(fn) <- list2env(list("ifelse" = function(test, yes, no) {
    if (identical(substitute(test), quote(is.na(txt))) && length(test) == 160L && !any(test)) stop("unexpected ifelse in ._p_cells")
    base::ifelse(test, yes, no)
  }), parent = environment(fn))
  x <- rep(c("not estimated", "n/a", "<oops", "  text "), 40L)
  expect_identical(fn(x), ._p_cells(x))
  x[2L] <- NA_character_
  expect_identical(fn(x), ._p_cells(x))
  expect_identical(cli::ansi_strip(fn(x))[2L], "NA")
})

test_that("console decimal cells collect bound positions directly", {
  fn <- ._p_cells
  environment(fn) <- list2env(list("which" = function(x, ...) {
    if (identical(substitute(x), quote(grepl(paste0("^", bound), parsed, perl = TRUE)))) stop("unexpected which in ._p_cells")
    base::which(x, ...)
  }), parent = environment(fn))
  x <- c("<0.05", "<=0.001", "9.99E-3", "1e-4", ">0.01", "1", NA_character_, "text")
  expect_identical(fn(x), ._p_cells(x))
  expect_identical(fn(rep(x, 210L)), ._p_cells(rep(x, 210L)))
})

test_that("constant complete sparkline columns have exactly zero spread", {
  d <- data.frame(x = rep(3.25, 900L), y = rep(c(1, 2, 3), 300L))
  want <- capture.output(pr_spark(d))
  sd <- stats::sd
  local_mocked_bindings(sd = function(x, ...) {
    if (length(x) == 900L && all(x == 3.25)) stop("computed standard deviation for a constant sparkline")
    sd(x, ...)
  }, .package = "stats")
  expect_identical(capture.output(pr_spark(d)), want)
  expect_match(paste(capture.output(pr_spark(d[1L, ])), collapse = "\n"), "sd NA")
})

test_that("numeric table columns skip tiny-value scans beyond the rounding boundary", {
  fn <- pr_table
  environment(fn) <- list2env(list("abs" = function(x) {
    if (identical(substitute(x), quote(v)) && length(x) >= 300L && min(x) > 0.1) stop("unexpected abs in pr_table")
    base::abs(x)
  }), parent = environment(fn))
  d <- data.frame(x = seq(1, 2, length.out = 300L), y = -seq(2, 3, length.out = 300L))
  run <- function(f, d) cli::ansi_strip(capture.output(f(d, n = 300L)))
  expect_identical(run(fn, d), run(pr_table, d))
  d$x[3L] <- 1e-12
  expect_identical(run(fn, d), run(pr_table, d))
})

test_that("Avoid rounding every console value when an endpoint is fractional", {
  d <- data.frame(value = seq(1.25, 20.75, length.out = 101L))
  fn <- pr_table
  environment(fn) <- list2env(list(round = function(x, ...) {
    if (identical(substitute(x), quote(fin))) stop("rounded a column with known fractional endpoints")
    base::round(x, ...)
  }), parent = environment(fn))
  run <- function(f, x) capture.output(f(x, n = NULL, digits = 3L, width = 24L))
  expect_identical(run(fn, d), run(pr_table, d))
  e <- data.frame(value = c(1, 4.125, 9, NA, Inf))
  expect_identical(run(fn, e), run(pr_table, e))
})

test_that("Format complete constant console columns once", {
  d <- data.frame(value = rep.int(20.125, 1200L))
  fn <- pr_table
  original <- .pal_use_unique
  environment(fn) <- list2env(list(.pal_use_unique = function(x) {
    if (is.double(x) && length(x) == 1200L) stop("probed an already constant console column")
    original(x)
  }), parent = environment(fn))
  run <- function(f) capture.output(f(d, n = NULL, digits = 3L, width = 24L))
  expect_identical(run(fn), run(pr_table))
})

test_that("Reuse the mean of an already constant console sparkline", {
  d <- data.frame(value = rep.int(3.125, 1800L), zero = rep.int(-0, 1800L))
  f <- pr_spark
  environment(f) <- list2env(list(mean = function(x, ...) {
    if (identical(substitute(x), quote(fin)) && length(x) == 1800L)
      stop("computed a sample mean for a constant sparkline")
    base::mean(x, ...)
  }), parent = environment(f))
  draw <- function(fun) capture.output(fun(d))
  expect_identical(draw(f), draw(pr_spark))
})

test_that("Use finite Date and POSIXct columns directly in sparklines", {
  d <- data.frame(day = as.Date("2020-01-01") + seq_len(128L),
    time = as.POSIXct("2020-01-01", tz = "UTC") + seq_len(128L) * 60)
  f <- pr_spark
  environment(f) <- list2env(list(is.na = function(x) {
    if (inherits(x, c("Date", "POSIXct")) && length(x) == 128L)
      stop("scanned missing flags for a complete date-time column")
    base::is.na(x)
  }), parent = environment(f))
  draw <- function(fun) capture.output(fun(d))
  expect_identical(draw(f), draw(pr_spark))
})

test_that("Constant text sparklines reuse their single observed category", {
  print_spark <- pr_spark
  environment(print_spark) <- list2env(list(table = function(x, ...) {
    if (is.character(x) && length(x) > 1024L) stop("built a table for repeated text")
    base::table(x, ...)
  }), parent = environment(print_spark))
  d <- data.frame(a = rep(c("site", "site", "site", NA_character_), 1500L),
                  b = rep("", 6000L))
  small <- d[seq_len(4L), , drop = FALSE]
  expect_identical(capture.output(print_spark(d)), capture.output(pr_spark(small)))
  varying <- data.frame(a = rep(c("site", "other", NA_character_, "site"), 1500L))
  expect_identical(capture.output(pr_spark(varying)),
                   capture.output(pr_spark(varying[seq_len(4L), , drop = FALSE])))
})

test_that("Console tables skip formatting columns beyond their width budget", {
  withr::local_options(cli.num_colors = 1L)
  d <- data.frame(key = c("left", "right"), p = c(.001, .1), short = c("yes", "no"),
                  this_optional_column_is_too_wide = c("not formatted", "hidden"),
                  behind = c("also hidden", "hidden"))
  expected <- capture.output(pr_table(d, p_col = "p", width = 31L))
  fn <- pr_table
  restore <- ._pr_restore
  environment(fn) <- list2env(list(._pr_restore = function(x) {
    if (is.character(x) && any(grepl("hidden", x))) stop("formatted an undisplayed column")
    restore(x)
  }), parent = environment(fn))
  expect_identical(capture.output(fn(d, p_col = "p", width = 31L)), expected)
})

test_that("Hidden tree descendants do not get display keys", {
  generated <- 0L
  f <- pr_tree
  environment(f) <- list2env(list(paste0 = function(..., collapse = NULL, recycle0 = FALSE) {
    args <- list(...)
    if (length(args) == 3L && identical(args[[2L]], "/")) generated <<- generated + 1L
    base::paste0(..., collapse = collapse, recycle0 = recycle0)
  }), parent = environment(f))
  child <- as.list(seq_len(8L))
  x <- rep(list(rep(list(child), 8L)), 8L)
  expect_identical(capture.output(f(x, max_lines = 4L, max_depth = 5L)),
                   capture.output(pr_tree(x, max_lines = 4L, max_depth = 5L)))
  expect_lt(generated, 12L)
})

test_that("Whole constant console columns need no truncation vector", {
  d <- data.frame(value = rep.int(12, 1250L))
  f <- pr_table
  environment(f) <- list2env(list(trunc = function(x, ...) {
    if (length(x) > 1024L) stop("truncated each identical console value")
    base::trunc(x, ...)
  }), parent = environment(f))
  expect_identical(capture.output(f(d, n = NULL, width = 30L)),
                   capture.output(pr_table(d, n = NULL, width = 30L)))
})

test_that("Numeric sparkline bins detect wide cardinality beyond the leading run", {
  d <- data.frame(value = rep(1:80, each = 100L), few = rep(c(0L, 100L), 4000L))
  f <- pr_spark
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(x)) && length(x) > 1024L && max(x) == 80L)
      stop("deduplicated a high-cardinality sparkline column")
    base::unique(x, ...)
  }), parent = environment(f))
  expect_identical(capture.output(f(d, bins = 10L)),
                   capture.output(pr_spark(d, bins = 10L)))
})

test_that("Uniform escaped console text needs no full dictionary", {
  text <- setNames(rep.int("first\tsecond\nthird", 2048L), rep("name", 2048L))
  f <- ._pr_escape
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(values)) && length(x) > 1024L)
      stop("deduplicated uniform escaped text")
    base::unique(x, ...)
  }), parent = environment(f))
  expect_identical(f(text), ._pr_escape(text))
  expect_identical(unname(f(text)[1L]), "first\\tsecond\\nthird")
})

test_that("Uniform long console cells keep their names and ANSI widths", {
  s <- setNames(rep.int("very wide label", 2600L), rep("key", 2600L))
  f <- ._pr_trim
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(text))) stop("deduplicated a uniform trim vector")
    base::unique(x, ...)
  }), parent = environment(f))
  expect_identical(f(s, 9L), ._pr_trim(s, 9L))
  expect_identical(names(f(s, 9L)), names(s))
})

test_that("Repeated near-cutoff probabilities are refined once per distinct value", {
  p <- rep(c(0.0499, 0.04999999, 0.0099999, 0.4, NA_real_), 512L)
  f <- ._p_cells
  environment(f) <- list2env(list(formatC = function(x, ...) {
    if (length(x) >= 1024L) stop("refined every repeated p-value cell")
    base::formatC(x, ...)
  }), parent = environment(f))
  expect_identical(f(p), ._p_cells(p))
  expect_identical(f(p[1:5]), ._p_cells(p[1:5]))
})

test_that("Repeated p-value text can follow unique leading rows", {
  x <- c(sprintf("0.%06d", 1:128), rep(c("<.0009", ">.05", NA_character_), 768L))
  want <- ._p_cells(x)
  f <- .pvalue_decimal_parts
  local_mocked_bindings(.pvalue_decimal_parts = function(x, ...) {
    if (length(x) > 1024L) stop("parsed all repeated p-value rows")
    f(x, ...)
  }, .package = "UtilsR")
  expect_identical(._p_cells(x), want)
})

test_that("Repeated UTF-8 console labels retain clipping and escapes", {
  x <- enc2utf8(rep(c("\u6e56\u5357\u957f\u6c99", "\u4e2d\u5357\u5927\u5b66"), 768L))
  names(x) <- as.character(seq_along(x))
  original <- ._pr_trim
  want <- original(x, 5L)
  environment(original) <- list2env(list(
    unique = function(x, ...) {
      if (length(x) == 128L) counts$sampled <- TRUE
      base::unique(x, ...)
    }
  ), parent = environment(original))
  counts <- new.env(parent = emptyenv())
  counts$sampled <- FALSE
  expect_identical(original(x, 5L), want)
  expect_true(counts$sampled, info = "repeated UTF-8 labels were processed separately")
  with_controls <- paste0(x, "\t")
  expect_identical(._pr_escape(with_controls), paste0(x, "\\t"))
})

test_that("Named atomic key-value rows retain decimal precision and missing display", {
  original <- ._as_text
  fn <- ._kv_lines
  inputs <- lapply(list(c(NA, Inf, 1.123456789, -0), c("value", NA, "range", "一"),
      c(TRUE, FALSE, NA), c(NA_complex_, 2 + 3i, -2i)), function(v) {
    stats::setNames(rep(v, length.out = 72L), paste0("k", 1:72))
  })
  expected <- lapply(inputs, ._kv_lines, width = 38L)
  environment(fn) <- list2env(list(._as_text = function(x) {
    if (length(x) == 1L) stop("converted a scalar key-value row independently")
    original(x)
  }), parent = environment(fn))
  expect_identical(lapply(inputs, fn, width = 38L), expected)
})

test_that("Wide character glimpses sort only ranked displayed counts", {
  x <- c(rep(sprintf("id%05d", 1:1800), each = 2L), rep("id00012", 13L), NA_character_)
  d <- data.frame(x = x)
  f <- pr_spark
  environment(f) <- list2env(list(sort = function(x, ...) {
    if (identical(substitute(x), quote(tab)) && length(x) > 1024L)
      stop("sorted every long glimpse tally")
    base::sort(x, ...)
  }), parent = environment(f))
  expect_identical(capture.output(f(d, bins = 8L)), capture.output(pr_spark(d, bins = 8L)))
  expect_true(any(grepl("id00012", capture.output(f(d, bins = 8L)), fixed = TRUE)))
})

test_that("Sorted table highlight indices keep the same marked rows", {
  d <- data.frame(id = seq_len(22L), label = rep(c("a", "b"), 11L))
  rows <- stats::setNames(seq(2L, 20L, 2L), letters[1:10])
  f <- pr_table
  environment(f) <- list2env(list(sort = function(x, ...) {
    if (identical(unname(x), unname(rows))) stop("sorted already ordered table highlights")
    base::sort(x, ...)
  }), parent = environment(f))
  draw <- function(f, rows) capture.output(f(d, highlight = rows, n = NULL, width = 48L))
  expect_identical(draw(f, rows), draw(pr_table, rows))
  expect_identical(draw(f, c(30L, 2L, 2L)), draw(pr_table, 2L))
})

test_that("Repeated key-value text keeps the continuation indent and distinct keys", {
  n <- 180L
  x <- stats::setNames(rep(c("first line\r\nsecond line with words",
      "other text for repeated outputs"), length.out = n), paste0("row", seq_len(n)))
  expected <- ._kv_lines(x, width = 26L)
  f <- ._kv_lines
  wrap_count <- 0L
  environment(f) <- list2env(list(._pr_wrap = function(...) {
    wrap_count <<- wrap_count + 1L
    if (wrap_count > 6L) stop("rewrapped the same key-value text")
    ._pr_wrap(...)
  }), parent = environment(f))
  expect_identical(f(x, width = 26L), expected)
})

test_that("Logical previews keep TRUE FALSE and missing names", {
  x <- stats::setNames(c(TRUE, FALSE, NA, FALSE, TRUE), c("first", "", "third", "", "fifth"))
  f <- ._obj_desc
  environment(f) <- list2env(list(format = function(x, ...) {
    if (is.logical(x)) stop("formatted a logical preview cell separately")
    base::format(x, ...)
  }), parent = environment(f))
  expect_identical(f(x), ._obj_desc(x))
  expect_match(f(x), "third = NA", fixed = TRUE)
})

test_that("Wholly missing numeric table columns render identical styled labels", {
  d <- data.frame(a = rep(c(NA_real_, NaN), 80L), id = seq_len(160L))
  f <- pr_table
  environment(f) <- list2env(list(formatC = function(x, ...) {
    if (length(x) && is.double(x) && all(is.na(x)))
      stop("formatted a wholly missing numeric column")
    base::formatC(x, ...)
  }), parent = environment(f))
  for (colours in c(1L, 256L)) {
    withr::local_options(cli.num_colors = colours)
    expect_identical(capture.output(f(d, n = NULL, width = 40)),
                     capture.output(pr_table(d, n = NULL, width = 40)))
  }
  d$a[1L] <- Inf
  expect_identical(capture.output(f(d, n = NULL, width = 40)),
                   capture.output(pr_table(d, n = NULL, width = 40)))
})

test_that("Plain BMP Han wrapping preserves display columns at odd and even widths", {
  text <- strrep("\u4e2d\u6587\u7edf\u8ba1", 32L)
  widths <- c(2:15, 31L, 128L, 256L, 401L)
  want <- lapply(widths, function(w) ._pr_wrap(text, w))
  expect_identical(want[[1L]], strsplit(text, "", fixed = TRUE)[[1L]])
  wrap <- cli::ansi_strwrap
  local_mocked_bindings(ansi_strwrap = function(x, width, ...) {
    if (identical(x, text) && width < nchar(text) * 2L)
      stop("wrapped plain Han text through ANSI machinery")
    wrap(x, width = width, ...)
  }, .package = "cli")
  expect_identical(lapply(widths, function(w) ._pr_wrap(text, w)), want)
  expect_identical(paste0(._pr_wrap(paste0("A", text), 11), collapse = ""), paste0("A", text))
})

test_that("An identical key-value body is reused with its newline and indent", {
  x <- stats::setNames(rep.int("alpha\r\nbeta gamma delta", 180L), paste0("key", seq_len(180L)))
  f <- ._kv_lines
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(vals)) && length(table) == 1L)
      stop("matched every copy of the same key-value body")
    base::match(x, table, ...)
  }), parent = environment(f))
  expect_identical(f(x, width = 27L), ._kv_lines(x, width = 27L))
})

test_that("Long sorted integer sparkline columns avoid a row-level category lookup", {
  d <- data.frame(x = rep(c(1L, 60L, 250L), c(350L, 780L, 549L)))
  expected <- capture.output(pr_spark(d, bins = 8L))
  f <- pr_spark
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (length(x) == nrow(d)) stop("deduplicated every ordered sparkline observation")
    base::unique(x, ...)
  }), parent = environment(f))
  expect_identical(capture.output(f(d, bins = 8L)), expected)
})

test_that("Uniform logical table highlighting uses positions in the displayed prefix", {
  d <- data.frame(a = rep("x", 96L), b = rep("y", 96L))
  selected <- rep(TRUE, 110L)
  f <- pr_table
  environment(f) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(highlight)) && all(x)) stop("indexed a fully highlighted table")
    base::which(x, ...)
  }), parent = environment(f))
  run <- function(fn) capture.output(fn(d, highlight = selected, n = 40L, width = 42L))
  expect_identical(run(f), run(pr_table))
})

test_that("Control escaping can process the original complete character vector", {
  x <- stats::setNames(c("line\none", "part\ttwo", "end\r"), c("a", "b", "c"))
  f <- ._pr_escape
  environment(f) <- list2env(stats::setNames(list(function(x, ...) {
    expr <- as.list(substitute(list(...)))[-1L]
    if (identical(substitute(x), quote(text)) && identical(expr, list(quote(affected))) && length(list(...)[[1L]]) == length(x))
      stop("gathered every control-bearing row")
    base::`[`(x, ...)
  }), "["), parent = environment(f))
  expect_identical(f(x), ._pr_escape(x))
  expect_identical(f(c(x, d = "ordinary")), ._pr_escape(c(x, d = "ordinary")))
})

test_that("Equal factor frequencies can supply all sparkline bars directly", {
  d <- data.frame(v = factor(rep.int(1:250, 4L), levels = seq_len(300L)))
  f <- pr_spark
  environment(f) <- list2env(list(sort.int = function(x, ...) {
    if (identical(substitute(x), quote(counts)) && length(x) == 250L)
      stop("sorted equal factor sparkline heights")
    base::sort.int(x, ...)
  }), parent = environment(f))
  expect_identical(capture.output(f(d)), capture.output(pr_spark(d)))
})

test_that("Sorted character identifiers do not need duplicate tracking in sparkline output", {
  d <- data.frame(id = sprintf("patient-%06d", 1:1300))
  f <- pr_spark
  environment(f) <- list2env(list(anyDuplicated = function(x, ...) {
    if (identical(substitute(x), quote(ok)) && length(x) == nrow(d))
      stop("checked duplicate sorted sparkline identifiers")
    base::anyDuplicated(x, ...)
  }), parent = environment(f))
  expect_identical(capture.output(f(d)), capture.output(pr_spark(d)))
})

test_that("Standard tree attributes need no separate attribute dictionary", {
  d <- list(a = ordered("b"), b = list(extra = structure(1, quality = "good")), at = Sys.Date())
  f <- pr_tree
  environment(f) <- list2env(list(setdiff = function(x, y, ...) {
    if (identical(substitute(x), quote(attrs)) &&
        any(grepl("standard", deparse(substitute(y)), fixed = TRUE)) && all(x %in% y))
      stop("used a set difference for standard tree attributes")
    base::setdiff(x, y, ...)
  }), parent = environment(f))
  expect_identical(capture.output(f(d, attrs = TRUE)), capture.output(pr_tree(d, attrs = TRUE)))
})

test_that("Console cells reuse the numeric probability formatter below its smallest step", {
  withr::local_options(cli.num_colors = 1L)
  x <- c(0, 0.00099, 0.001, 0.0499, 0.05, NA_real_)
  f <- ._p_cells
  environment(f) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(v < 0.001))) stop("indexed sub-step P-value cells again")
    base::which(x, ...)
  }), parent = environment(f))
  expect_identical(f(x), ._p_cells(x))
  expect_identical(f(x)[1:3], c("<0.001***", "<0.001***", "0.001**"))
})

test_that("Native console values carry missing entries through direct character conversion", {
  f <- ._as_text
  environment(f) <- list2env(list(is.na = function(x) {
    if (!is.object(x) && !is.double(x) && length(x) > 1L) stop("masked native console missing entries")
    base::is.na(x)
  }), parent = environment(f))
  for (x in list(c(1L, NA_integer_, 3L), c(NA, TRUE, FALSE), c(a = "x", b = NA_character_),
                 c(1, NaN, NA_real_))) {
    expect_identical(f(x), ._as_text(x))
  }
})

test_that("Long named dates format together with the original missing display", {
  dates <- structure(rep(c(-300, -0.75, 0, 1.25, 20980, NA, NaN, Inf, -Inf), 112L),
                     class = "Date")
  names(dates) <- paste0("day_", seq_along(dates))
  as_text <- ._as_text
  render <- ._kv_lines
  per_date <- lapply(seq_along(dates), function(i) dates[i])
  names(per_date) <- names(dates)
  expected <- render(per_date, width = 32L)
  environment(render) <- list2env(list(._as_text = function(x) {
    if (inherits(x, "Date") && length(x) == 1L) stop("converted dates individually")
    as_text(x)
  }), parent = environment(render))
  expect_identical(render(dates, width = 32L), expected)
})

test_that("Uniform near-threshold probabilities use one corrected label", {
  render <- ._p_cells
  environment(render) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(values)) && length(x) >= 1024L)
      stop("hashed every repeated near-threshold probability")
    base::unique(x, ...)
  }), parent = environment(render))
  for (p in c(.04999, .00999)) {
    x <- c(rep.int(p, 1500L), .5, NA_real_)
    expect_identical(render(x), c(rep.int(._p_cells(p), 1500L), ._p_cells(c(.5, NA))))
  }
})

test_that("Unnamed tree siblings keep their padding within a short line budget", {
  x <- as.list(seq_len(17000L))
  f <- pr_tree
  environment(f) <- list2env(list(sprintf = function(fmt, ...) {
    if (identical(fmt, "[[%d]]") && length(list(...)[[1L]]) > 20L)
      stop("formatted labels for hidden tree siblings")
    base::sprintf(fmt, ...)
  }), parent = environment(f))
  draw <- function(fn) capture.output(fn(x, max_depth = 1L, max_items = Inf, max_lines = 6L))
  expect_identical(draw(f), draw(pr_tree))
  expect_match(draw(f)[2L], "[[1]]", fixed = TRUE)
})

test_that("Integer console sparklines retain counts and summaries without conversion", {
  d <- data.frame(count = rep(c(-3L, 0L, 3L, NA_integer_), 350L))
  render <- pr_spark
  environment(render) <- list2env(list(as.numeric = function(x, ...) {
    if (is.integer(x) && length(x) == nrow(d)) stop("converted the full integer sparkline column")
    base::as.numeric(x, ...)
  }), parent = environment(render))
  expect_identical(capture.output(render(d)), capture.output(pr_spark(d)))
})

test_that("Tied textual sparkline counts need no top-count sort", {
  d <- data.frame(key = rep(sprintf("g%04d", seq_len(600L)), each = 4L))
  f <- pr_spark
  environment(f) <- list2env(list(sort.int = function(x, ...) {
    if (identical(substitute(x), quote(as.vector(tab)))) stop("sorted equal textual sparkline tallies")
    base::sort.int(x, ...)
  }), parent = environment(f))
  draw <- function(fn) capture.output(fn(d, bins = 11L))
  expect_identical(draw(f), draw(pr_spark))
  expect_true(any(grepl("600 levels", draw(f), fixed = TRUE)))
})

test_that("Compact key-value lines join directly while wrapped text retains its rows", {
  x <- stats::setNames(paste0("item ", seq_len(1600L)), paste0("key", seq_len(1600L)))
  f <- ._kv_lines
  environment(f) <- list2env(list(._pr_wrap = function(...) stop("wrapped every short key-value entry")),
                             parent = environment(f))
  expect_identical(f(x, width = 40L), ._kv_lines(x, width = 40L))
  expect_true(all(endsWith(f(x, width = 40L), unname(x))))
  x[[1L]] <- "two  spaces\nand a second line"
  wrapped <- ._kv_lines(x, width = 40L)
  expect_match(wrapped[1L], "two spaces$")
  expect_match(wrapped[2L], "^ +and a second line$")
})

test_that("Sparkline counts do not overflow for sorted extreme integers", {
  x <- rep(c(-2147483647L, 2147483647L), c(1380L, 1200L))
  draw <- function(x) capture.output(pr_spark(data.frame(value = x), bins = 8L))
  expect_identical(draw(x), draw(as.double(x)))
})

test_that("Named ordered factor key-values preserve explicit NA levels in bulk", {
  x <- structure(rep(c(1L, 2L, 3L, NA_integer_), 330L),
                 levels = c("TRUE", NA_character_, "NA"),
                 class = c("ordered", "factor"))
  names(x) <- paste0("k", seq_along(x))
  expected <- ._kv_lines(stats::setNames(lapply(seq_along(x), function(i) x[i]), names(x)))
  f <- ._kv_lines
  environment(f) <- list2env(list(._as_text = function(x) {
    if (is.factor(x) && length(x) == 1L) stop("formatted named factors one level at a time")
    ._as_text(x)
  }), parent = environment(f))
  expect_identical(f(x), expected)
  expect_true(endsWith(f(x)[2L], "<NA>"))
  expect_true(endsWith(f(x)[4L], "  NA"))
})

test_that("Wide constant numeric table cells reuse scientific text", {
  n <- 1440L
  d <- data.frame(value = rep.int(1.23456789012345e36, n))
  f <- pr_table
  environment(f) <- list2env(list(formatC = function(x, ..., format = NULL) {
    if (identical(format, "e") && length(x) == n)
      stop("formatted every identical scientific table value")
    base::formatC(x, ..., format = format)
  }), parent = environment(f))
  draw <- function(fn) capture.output(fn(d, n = NULL, width = 20L))
  expect_identical(draw(f), draw(pr_table))
})

test_that("Mixed UTF-8 console labels only replace observed controls", {
  x <- sprintf("日%04d		月", seq_len(1600L))
  f <- ._pr_escape
  environment(f) <- list2env(list(gsub = function(pattern, replacement, x, ...) {
    if (length(x) == 1600L && pattern != "	") stop("replaced an absent console control character")
    base::gsub(pattern, replacement, x, ...)
  }), parent = environment(f))
  expect_identical(f(x), ._pr_escape(x))
  expect_identical(f(x[2L]), paste0("日0002", "\\t\\t", "月"))
})

test_that("Plain ASCII console trimming keeps the same text without an ANSI length pass", {
  x <- sprintf("text%05d label", seq_len(1700L))
  expected <- ._pr_trim(x, 11L)
  ansi <- cli::ansi_nchar
  local_mocked_bindings(ansi_nchar = function(x, ...) {
    if (identical(substitute(x), quote(working)) && length(x) == 1700L) stop("scanned ANSI widths for printable ASCII")
    ansi(x, ...)
  }, .package = "cli")
  expect_identical(._pr_trim(x, 11L), expected)
  expect_identical(._pr_trim(c("日月", "label"), 3L), cli::ansi_strtrim(c("日月", "label"), 3L))
})

test_that("Repeated multiline key-value entries share their wrapped body", {
  n <- 1450L
  x <- setNames(rep.int("repeated\nsecond line", n), paste0("k", seq_len(n)))
  f <- ._kv_lines
  environment(f) <- list2env(list(rep.int = function(x, times) {
    if (is.list(x) && length(x) == 1L && times == n) stop("copied the shared wrapped list")
    base::rep.int(x, times)
  }), parent = environment(f))
  expect_identical(f(x, width = 29L), ._kv_lines(x, width = 29L))
  expect_length(f(x, width = 29L), 2L * n)
})

test_that("Distinct ascending console table values need no duplicate probe", {
  n <- 1460L
  d <- data.frame(value = seq(.125, 30, length.out = n))
  f <- pr_table
  environment(f) <- list2env(list(.pal_use_unique = function(x) {
    if (is.numeric(x) && length(x) == n) stop("probed a distinct ordered console table column")
    .pal_use_unique(x)
  }), parent = environment(f))
  draw <- function(fn) capture.output(fn(d, n = NULL, width = 25L))
  expect_identical(draw(f), draw(pr_table))
})

test_that("Repeated textual probability cells retain their bound spelling", {
  n <- 1600L
  f <- ._p_cells
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(txt)) && length(x) == n)
      stop("hashed one repeated probability text cell")
    base::unique(x, ...)
  }), parent = environment(f))
  for (text in c("  <0.001", "0.0499999", "")) {
    expect_identical(f(rep.int(text, n)), rep.int(._p_cells(text), n))
  }
})

test_that("Sorted sparse sparkline values reuse their run counts", {
  x <- rep(c(-2147483647L, 0L, 14000L, 2147483647L), times = c(301L, 500L, 650L, 320L))
  render <- function(fn, x) capture.output(fn(data.frame(v = x), bins = 8L))
  expected <- render(pr_spark, as.double(x))
  legacy <- current <- pr_spark
  environment(legacy) <- list2env(list(getNamespaceExports = function(ns) {
    setdiff(base::getNamespaceExports(ns), "vec_run_sizes")
  }), parent = environment(legacy))
  expect_identical(render(legacy, x), expected)
  if (!"vec_run_sizes" %in% getNamespaceExports("vctrs")) return(invisible(NULL))
  environment(current) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(x[-1L] != x[-n]))) stop("compared all neighboring sparkline rows")
    base::which(x, ...)
  }), parent = environment(current))
  expect_identical(render(current, x), expected)
})

test_that("Decreasing whole-number sparklines retain left-to-right levels", {
  x <- rep(c(2147483647L, 17000L, 0L, -2147483647L), c(330L, 460L, 520L, 710L))
  render <- function(fn, x) capture.output(fn(data.frame(value = x), bins = 8L))
  f <- pr_spark
  environment(f) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(x)) && length(x) == 2020L)
      stop("collected a dictionary for decreasing sparkline runs")
    base::unique(x, ...)
  }), parent = environment(f))
  expect_identical(render(f, x), render(pr_spark, rev(x)))
})

test_that("Long ASCII key-value listings use native key widths", {
  keys <- sprintf("%s%03d", rep(c("id", "column", "measure"), 100L), seq_len(300L))
  values <- stats::setNames(seq_len(300L), keys)
  expected <- ._kv_lines(values, width = 40)
  width <- cli::ansi_nchar
  testthat::local_mocked_bindings(ansi_nchar = function(x, ...) {
    if (identical(substitute(x), quote(keys)) && length(x) == length(values))
      stop("measured printable keys with an ANSI width scan")
    width(x, ...)
  }, .package = "cli")
  expect_identical(._kv_lines(values, width = 40), expected)
})

test_that("Long printable console table columns retain the same text widths", {
  d <- data.frame(Feature = sprintf("measure-%04d", seq_len(160L)),
                  Category = rep(c("longer record", "short"), 80L), Value = seq_len(160L))
  draw <- function() capture.output(pr_table(d, n = NULL, width = 65L))
  expected <- draw()
  measure <- cli::ansi_nchar
  testthat::local_mocked_bindings(ansi_nchar = function(x, ...) {
    if (identical(substitute(x), quote(column)) && length(x) >= 128L)
      stop("measured ASCII table cells through ANSI width")
    measure(x, ...)
  }, .package = "cli")
  expect_identical(draw(), expected)
})

test_that("Sorted text sparklines retain ordering and shared top counts", {
  d <- data.frame(group = rep(c("", "Alpha", "Beta", "Zeta"), c(700L, 800L, 800L, 450L)))
  f <- pr_spark
  environment(f) <- list2env(list(table = function(...) {
    args <- list(...)
    if (identical(args[[1L]], d$group)) stop("built a frequency table for sorted text runs")
    base::table(...)
  }), parent = environment(f))
  draw <- function(fn) capture.output(fn(d, bins = 4L))
  expect_identical(draw(f), draw(pr_spark))
  expect_true(any(grepl("top Alpha", draw(f), fixed = TRUE)))
})

test_that("Named integer64 values format in one pass", {
  x <- setNames(rep(bit64::as.integer64(c("9007199254740993", "-9223372036854775807", NA)), 64L),
                rep(c("a", "b", "missing"), 64L))
  parsed <- setNames(lapply(seq_along(x), function(i) x[i]), names(x))
  fn <- ._kv_lines
  environment(fn) <- list2env(list(lapply = function(X, FUN, ...) {
    if (identical(substitute(X), quote(seq_along(x))))
      stop("split named integer64 values into scalars")
    base::lapply(X, FUN, ...)
  }), parent = environment(fn))
  expect_identical(fn(x), ._kv_lines(parsed))
  expect_identical(fn(x, width = 14L), ._kv_lines(parsed, width = 14L))
})

test_that("Integer64 console text needs no separate missing mask", {
  x <- rep(bit64::as.integer64(c("-9223372036854775807", NA, "9007199254740993")), 320L)
  fn <- ._as_text
  environment(fn) <- list2env(list(is.na = function(x) {
    if (identical(class(x), "integer64")) stop("built an integer64 console missing mask")
    base::is.na(x)
  }), parent = environment(fn))
  expect_identical(fn(x), rep(c("-9223372036854775807", NA_character_, "9007199254740993"), 320L))
  expect_identical(fn(x[FALSE]), character())
})

test_that("Native time spark bins use the underlying observations", {
  d <- data.frame(day = as.Date(rep(c(-150L, -2L, 150L, NA_integer_), 360L), origin = "1970-01-01"),
                  time = as.POSIXct(rep(c(-150.5, -2, 150.5, NA), 360L),
                                    origin = "1970-01-01", tz = "Pacific/Auckland"))
  fn <- pr_spark
  environment(fn) <- list2env(list(as.numeric = function(x, ...) {
    if (length(x) > 2L && inherits(x, c("Date", "POSIXct")))
      stop("coerced all native spark calendar observations")
    base::as.numeric(x, ...)
  }), parent = environment(fn))
  draw <- function(f) capture.output(f(d))
  expect_identical(draw(fn), draw(pr_spark))
})

test_that("Native calendar console text needs no separate missing mask", {
  d <- as.Date(c(1L, NA_integer_, 7L), origin = "1970-01-01")
  t <- as.POSIXct(c(1, NA_real_, 86000), origin = "1970-01-01", tz = "America/New_York")
  fn <- ._as_text
  environment(fn) <- list2env(list(is.na = function(x) {
    if (inherits(x, c("Date", "POSIXct"))) stop("built separate calendar text missing mask")
    base::is.na(x)
  }), parent = environment(fn))
  expect_identical(fn(d), as.character(d))
  expect_identical(fn(t), as.character(t))
})

test_that("Integer64 table digits and missing labels need no padded formatter", {
  d <- data.frame(id = bit64::as.integer64(c("9007199254740993", NA, "-9223372036854775807")),
                  note = c("x", "y", "z"))
  fn <- pr_table
  environment(fn) <- list2env(list(format = function(x, ...) {
    if (inherits(x, "integer64")) stop("used padded integer64 table formatting")
    base::format(x, ...)
  }), parent = environment(fn))
  draw <- function(f) capture.output(f(d, width = 60L))
  expect_identical(draw(fn), draw(pr_table))
  expect_true(any(grepl("9007199254740993", draw(fn), fixed = TRUE)))
})

test_that("Tree counts hidden atomic siblings without descending into each one", {
  x <- as.list(seq_len(1000L))
  f <- pr_tree
  environment(f) <- list2env(list(is.list = function(x) {
    if (identical(substitute(x), quote(v)) && is.integer(x) && length(x) == 1L && x > 10L)
      stop("inspected each hidden atomic tree sibling")
    base::is.list(x)
  }), parent = environment(f))
  draw <- function(fn) capture.output(fn(x, max_depth = 5L, max_items = 1000L, max_lines = 7L))
  expect_identical(draw(f), draw(pr_tree))
})

test_that("Long ASCII tree sibling labels retain their aligned console layout", {
  x <- setNames(as.list(seq_len(170L)), paste0("child-", seq_len(170L)))
  draw <- function() capture.output(pr_tree(x, max_items = 140L, max_lines = 30L))
  want <- draw()
  nchar <- cli::ansi_nchar
  local_mocked_bindings(ansi_nchar = function(x, ...) {
    if (length(x) >= 128L && all(startsWith(x, "child-"))) stop("parsed ANSI codes in plain tree names")
    nchar(x, ...)
  }, .package = "cli")
  expect_identical(draw(), want)
})

test_that("Modern timestamps in console values preserve their per-entry formatting", {
  skip_if(getRversion() < "4.4.0")
  times <- structure(rep(c(1636263000.125, 1636266600, 1636257600, NA_real_, NaN, Inf), 34L),
                     class = c("POSIXct", "POSIXt"), tzone = "America/New_York")
  names(times) <- sprintf("key%03d", seq_along(times))
  fn <- ._kv_lines
  environment(fn) <- list2env(list(lapply = function(X, FUN, ...) {
    if (identical(substitute(X), quote(seq_along(x)))) stop("formatted each timestamp individually")
    base::lapply(X, FUN, ...)
  }), parent = environment(fn))
  withr::local_options(list(digits.secs = 3L))
  expected <- lapply(c(17L, 42L, 120L), function(width) ._kv_lines(times, width = width))
  expect_identical(lapply(c(17L, 42L, 120L), function(width) fn(times, width = width)), expected)
})

test_that("P-value cell runs retain exact bounded labels without rematching rows", {
  x <- rep(c("<0.001", ">0.85", "0.050", NA_character_, "<0.001"), c(350L, 480L, 500L, 290L, 110L))
  f <- ._p_cells
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(txt)) && length(x) > 1024L)
      stop("rematched every repeated p-value cell")
    base::match(x, table, ...)
  }), parent = environment(f))
  expect_identical(f(x), ._p_cells(x))
})

test_that("Consecutive numeric table cells format without matching displayed rows", {
  d <- data.frame(values = rep(c(.0021, -1.75, .32, 44.3, .32), c(300L, 260L, 180L, 325L, 300L)))
  f <- pr_table
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(v)) && length(x) == nrow(d))
      stop("matched every consecutive numeric console cell")
    base::match(x, table, ...)
  }), parent = environment(f))
  run <- function(fn) capture.output(fn(d, n = NULL, width = 46L))
  expect_identical(run(f), run(pr_table))
})

test_that("Numerical console columns only parse potential printed zeros", {
  d <- data.frame(v = c(seq_len(1200L) / 4 + 2, 1e12))
  f <- pr_table
  environment(f) <- list2env(list(._pr_decimal_number = function(x) {
    if (!length(x)) stop("parsed an empty set of possible printed zeros")
    ._pr_decimal_number(x)
  }), parent = environment(f))
  draw <- function(fn) capture.output(fn(d, n = NULL, width = 20L))
  expect_identical(draw(f), draw(pr_table))
})

test_that("Ordinary console factors decode their missing codes only once", {
  x <- ordered(rep(c("late", NA_character_, "early"), 440L), levels = c("late", "early", "unused"))
  f <- ._as_text
  environment(f) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(v)) && is.factor(x)) stop("recomputed a factor missing mask")
    base::is.na(x)
  }), parent = environment(f))
  expect_identical(f(x), as.character(x))
  coded <- factor(c("a", NA), exclude = NULL)
  expect_identical(._as_text(coded), c("a", "<NA>"))
})

test_that("Small numeric probabilities need no rounding edge search", {
  v <- rep(c(NA_real_, 0.0004, 0.004, 0.0091), 512L)
  expected <- ._p_cells(v)
  display <- ._p_cells
  environment(display) <- list2env(list(which = function(x, ...) {
    if (length(x) == length(v) && !any(x, na.rm = TRUE)) stop("searched an absent probability rounding edge")
    base::which(x, ...)
  }), parent = environment(display))
  expect_identical(display(v), expected)
  v[[90L]] <- .0499
  expect_identical(display(v), ._p_cells(v))
})

test_that("Constant numeric table labels share one width measurement", {
  d <- data.frame(value = rep(3.14159, 1200L))
  print_table <- pr_table
  environment(print_table) <- list2env(list(nchar = function(x, ...) {
    if (identical(substitute(x), quote(txt)) && length(x) == nrow(d))
      stop("measured every constant numeric table label")
    base::nchar(x, ...)
  }), parent = environment(print_table))
  capture <- function(fn, data) capture.output(fn(data, n = nrow(data), width = 45, digits = 4L))
  expect_identical(capture(print_table, d), capture(pr_table, d))
  d$value <- rep(1e60, nrow(d))
  expect_identical(capture(print_table, d), capture(pr_table, d))
})

test_that("Whole-valued compact double sparklines share direct bin counts", {
  withr::local_options(cli.num_colors = 1L, cli.width = 90L)
  d <- data.frame(v = rep(c(-1, 0, 0, 2, 3), 300L))
  expect <- utils::capture.output(pr_spark(d))
  f <- pr_spark
  environment(f) <- list2env(list(match = function(x, table, ...) {
    if (identical(substitute(x), quote(x)) && length(x) == nrow(d) && length(table) == 4L)
      stop("matched each compact numeric sparkline value")
    base::match(x, table, ...)
  }), parent = environment(f))
  expect_identical(utils::capture.output(f(d)), expect)
  d$v[[1L]] <- 0.5
  expect_identical(utils::capture.output(f(d)), utils::capture.output(pr_spark(d)))
})

test_that("Wide ASCII console columns retain the CLI ellipsis without ANSI parsing", {
  labels <- sprintf("row_%05d additional text", seq_len(568L))
  expected <- ._pr_trim(labels, 12L)
  native <- cli::ansi_strtrim
  local_mocked_bindings(ansi_strtrim = function(x, ...) {
    if (length(x) > 128L && all(grepl("^[ -~]*$", x, useBytes = TRUE)))
      stop("parsed ANSI while trimming a printable ASCII column")
    native(x, ...)
  }, .package = "cli")
  expect_identical(._pr_trim(labels, 12L), expected)
  expect_identical(._pr_trim(c("abc", "long label"), 1L), as.character(native(c("abc", "long label"), 1L)))
})

test_that("Repeated console probability cells keep Latin-1 and UTF-8 labels", {
  withr::local_options(cli.num_colors = 1L)
  word <- paste0("p", intToUtf8(233L))
  latin <- iconv(word, "UTF-8", "latin1")
  skip_if(is.na(latin), "Latin-1 conversion unavailable")
  Encoding(latin) <- "latin1"
  small <- ._p_cells(c(word, latin))
  expect_identical(Encoding(small), c("UTF-8", "latin1"))
  actual <- ._p_cells(rep(c(word, latin), 900L))
  expect_identical(actual, rep(small, 900L))
  expect_identical(Encoding(actual), rep(Encoding(small), 900L))
})

test_that("Accented single-word console wrapping keeps every complete character", {
  text <- strrep(paste0(intToUtf8(233), "clair"), 100L)
  expected <- ._pr_wrap(text, 11L)
  native <- cli::ansi_strwrap
  local_mocked_bindings(ansi_strwrap = function(x, ...) {
    if (identical(x, text)) stop("used ANSI wrapping for an unstyled accented word")
    native(x, ...)
  }, .package = "cli")
  ascii <- "long words wrapped at an ordinary space"
  expect_no_warning(wrapped <- ._pr_wrap(ascii, 11L))
  expect_identical(paste(wrapped, collapse = " "), ascii)
  actual <- ._pr_wrap(text, 11L)
  expect_identical(actual, expected)
  expect_identical(paste0(actual, collapse = ""), text)
  expect_true(all(cli::ansi_nchar(actual, type = "width") <= 11L))
})

test_that("Long empty numeric console columns repeat their missing cell", {
  d <- data.frame(a = rep(c(NA_real_, NaN), 1200L))
  f <- pr_table
  environment(f) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(v)) && length(x) == nrow(d))
      stop("allocated an empty console column mask")
    base::is.na(x)
  }), parent = environment(f))
  print <- function(fn) utils::capture.output(fn(d, n = NULL, width = 60))
  expect_identical(print(f), print(pr_table))
})

test_that("A wholly missing sparkline variable keeps its summary without allocating a mask", {
  d <- data.frame(a = rep(c(NA_real_, NaN), 1100L), b = rep(NA, 2200L))
  f <- pr_spark
  environment(f) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(v)) && length(x) == nrow(d))
      stop("allocated an empty sparkline mask")
    base::is.na(x)
  }), parent = environment(f))
  render <- function(fn) utils::capture.output(fn(d))
  expect_identical(render(f), render(pr_spark))
  expect_true(any(grepl("all missing", render(f), fixed = TRUE)))
})

test_that("Key value output formats only the heads of repeated integer runs", {
  x <- setNames(rep(c(5L, 13L, NA_integer_, -3L), each = 600L),
                paste0("v", seq_len(2400L)))
  helper <- ._as_text
  local_mocked_bindings(._as_text = function(v) {
    if (is.integer(v) && length(v) == length(x)) stop("formatted every repeated key value")
    helper(v)
  }, .package = "UtilsR")
  expect_identical(._kv_lines(x), ._kv_lines(as.list(x)))
})

test_that("Console escaping checks the shared encoding once for a long text vector", {
  x <- sprintf("line%04d\tvalue", 1:1800)
  ref <- ._pr_escape(x)
  fn <- ._pr_escape
  checks <- 0L
  environment(fn) <- list2env(list(._pr_shared_encoding = function(x) {
    checks <<- checks + 1L
    ._pr_shared_encoding(x)
  }), parent = environment(fn))
  expect_identical(fn(x), ref)
  expect_identical(checks, 1L)
})

test_that("Console probabilities assign significance to copied scientific text", {
  withr::local_options(list(cli.num_colors = 1L))
  x <- c("2e\u22124", "<1E\u20133", "2e\u20142", "0.8")
  expected <- paste0(x, c("***", "***", "*", ""))
  expect_identical(._p_cells(x), expected)
  expect_identical(._p_cells(rep(x, 450L)), rep(expected, 450L))
})

test_that("Uniformly strong complete probabilities use one significance style", {
  x <- seq(.0001, .0009, length.out = 1600L)
  f <- ._p_cells
  environment(f) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(num)) && length(x) == 1600L)
      stop("created significance flags for an entirely strong column")
    base::is.na(x)
  }), parent = environment(f))
  for (cols in c(1L, 16777216L)) {
    withr::with_options(list(cli.num_colors = cols), {
      expect_identical(f(x), ._p_cells(x))
    })
  }
})

test_that("Sparklines keep different names for aliased native columns", {
  values <- rep(c(2, 3, 5, 7, 11, 17), 250L)
  d <- vctrs::new_data_frame(list(first = values, second = values))
  f <- pr_spark
  scanned <- 0L
  restore <- ._pr_restore
  environment(f) <- list2env(list(._pr_restore = function(v) {
    if (rlang::is_reference(v, values)) {
      scanned <<- scanned + 1L
      if (scanned > 1L) stop("summarized the same sparkline column twice")
    }
    restore(v)
  }), parent = environment(f))
  expect_identical(capture.output(f(d)), capture.output(pr_spark(d)))
  expect_identical(scanned, 1L)
})

test_that("Console tables format aliased numeric columns once per display type", {
  values <- rep(c(.0001, .123, .25, NA_real_), 280L)
  d <- vctrs::new_data_frame(list(left = values, right = values))
  f <- pr_table
  restore <- ._pr_restore
  seen <- 0L
  environment(f) <- list2env(list(._pr_restore = function(x) {
    if (rlang::is_reference(x, values)) seen <<- seen + 1L
    restore(x)
  }), parent = environment(f))
  draw <- function(fn) capture.output(fn(d, n = NULL, width = 80))
  expect_identical(draw(f), draw(pr_table))
  expect_identical(seen, 1L)
})

test_that("ASCII console trimming handles missing labels without ANSI parsing", {
  labels <- c(sprintf("row_%05d additional text", seq_len(568L)), NA_character_)
  expected <- c(as.character(cli::ansi_strtrim(labels[-length(labels)], 12L)), NA_character_)
  native <- cli::ansi_nchar
  local_mocked_bindings(ansi_nchar = function(x, ...) {
    if (identical(x, labels)) stop("measured ASCII labels with ANSI handling")
    native(x, ...)
  }, .package = "cli")
  expect_identical(._pr_trim(labels, 12L), expected)
  accented <- c(labels, "\u00E9tiquettes")
  expect_identical(._pr_trim(accented, 12L), c(expected, "\u00E9tiquettes"))
})

test_that("Escape mappings are built only for text with layout controls", {
  fn <- ._pr_escape
  environment(fn) <- list2env(list(c = function(...) {
    if (length(list(...)) == 6L && identical(list(...)[[1L]], "\n"))
      stop("allocated control mappings for plain console labels")
    base::c(...)
  }), parent = environment(fn))
  labels <- c(a = "plain", b = "literal\\tab", c = NA_character_)
  expect_identical(fn(labels), labels)
  expect_identical(._pr_escape(c("a\tb", "c\n")), c("a\\tb", "c\\n"))
  expect_identical(as.vector(._pr_escape(matrix("a\tb", 1L))), "a\\tb")
})

test_that("Probability cell precision stops cleanly when all candidates are resolved", {
  x <- c(.049991, .009991, .037, NA_real_)
  expected <- ._p_cells(x)
  fn <- ._p_cells
  environment(fn) <- list2env(list(formatC = function(x, ...) {
    if (!length(x)) stop("formatted an empty set of probability cells")
    base::formatC(x, ...)
  }), parent = environment(fn))
  expect_identical(fn(x), expected)
  expect_identical(fn(c(.0495, .0012)), ._p_cells(c(.0495, .0012)))
})

test_that("Uniform ASCII console keys already have the requested alignment", {
  names_at <- sprintf("label_%04d", seq_len(250L))
  x <- stats::setNames(seq_along(names_at), names_at)
  expected <- ._kv_lines(x, width = 60L)
  small <- ._kv_lines(c(a = 1L, long = 2L), width = 60L)
  native <- cli::ansi_align
  local_mocked_bindings(ansi_align = function(x, ...) {
    if (identical(x, names_at)) stop("aligned already uniform console keys")
    native(x, ...)
  }, .package = "cli")
  expect_identical(._kv_lines(x, width = 60L), expected)
  expect_identical(._kv_lines(c(a = 1L, long = 2L), width = 60L),
                   small)
})

test_that("Complete console previews need no missing-value mask", {
  fn <- ._obj_desc
  environment(fn) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(first)) && !is.object(x) && length(x) && !anyNA(x))
      stop("masked a complete console preview")
    base::is.na(x)
  }), parent = environment(fn))
  expect_identical(fn(c(a = 5, b = 7)), ._obj_desc(c(a = 5, b = 7)))
  expect_identical(fn(c("a", NA, "b")), ._obj_desc(c("a", NA, "b")))
  expect_identical(fn(factor(c("a", NA))), ._obj_desc(factor(c("a", NA))))
})

test_that("Console tables measure the same formatted column only once", {
  withr::local_options(list(width = 100, cli.num_colors = 1L))
  text <- rep(c("\u6570\u636e", "wide", NA_character_), 512L)
  d <- vctrs::new_data_frame(list(one = text, two = text, three = text, four = text))
  expected <- capture.output(pr_table(d, n = NULL, indent = 0))
  native <- cli::ansi_nchar
  visits <- 0L
  local_mocked_bindings(ansi_nchar = function(x, ...) {
    if (length(x) == nrow(d)) visits <<- visits + 1L
    native(x, ...)
  }, .package = "cli")
  expect_identical(capture.output(pr_table(d, n = NULL, indent = 0)), expected)
  expect_identical(visits, 1L)
})

test_that("Hidden console columns skip alignment type inference", {
  d <- vctrs::new_data_frame(c(list(label = "Alpha", value = 12L),
    stats::setNames(rep(list("very long field"), 320L), paste0("wide_heading_", seq_len(320L)))))
  f <- pr_table
  environment(f) <- list2env(list(vapply = function(X, FUN, FUN.VALUE, ...) {
    if (identical(FUN, is.numeric) && is.data.frame(X) && ncol(X) > 300L)
      stop("inferred alignment for all hidden console columns")
    base::vapply(X, FUN, FUN.VALUE, ...)
  }), parent = environment(f))
  for (align in list(NULL, c("center", "left"))) {
    run <- function(fn) capture.output(fn(d, width = 18L, align = align, indent = 0L))
    expect_identical(run(f), run(pr_table))
  }
})

test_that("Long styled console words count their remaining graphemes once", {
  text <- paste0("\033[31m", paste(rep("A\u4e2de\u0301", 26L), collapse = ""), "\033[39m")
  original <- cli::ansi_nchar
  expected <- lapply(c(1L, 3L), function(w) ._pr_wrap(text, w))
  reads <- 0L
  local_mocked_bindings(ansi_nchar = function(x, type = "chars") {
    if (identical(type, "chars") && identical(substitute(x), quote(s))) reads <<- reads + 1L
    original(x, type = type)
  }, .package = "cli")
  actual <- lapply(c(1L, 3L), function(w) ._pr_wrap(text, w))
  expect_identical(actual, expected)
  expect_identical(reads, 2L)
})

test_that("Console boxes pass short ordinary lines directly to the layout", {

  lines <- rep(c("single", "two words", "one more entry"), length.out = 600L)
  withr::local_options(list(width = 55L, cli.num_colors = 1L))
  f <- pr_box
  environment(f) <- list2env(list(._pr_wrap = function(...) stop("wrapped a short printable box line individually")),
                             parent = environment(f))
  expect_identical(capture.output(f(lines, header = "Test")), capture.output(pr_box(lines, header = "Test")))

})

test_that("Complete extreme sparkline statistics scale from known interval endpoints", {

  d <- data.frame(value = rep(c(-1e308, 1e308), 650L))
  f <- pr_spark
  environment(f) <- list2env(list(abs = function(x) {
    if (identical(substitute(x), quote(shifted)) && length(x) == nrow(d))
      stop("allocated an absolute copy of complete sparkline coordinates")
    base::abs(x)
  }), parent = environment(f))
  draw <- function(fn) capture.output(fn(d))
  expect_identical(draw(f), draw(pr_spark))

})

test_that("Complete integer64 sparkline storage is reused when centering", {

  n <- 1350L
  values <- bit64::as.integer64("9007199254740993") + bit64::as.integer64(seq_len(n))
  d <- vctrs::new_data_frame(list(value = values))
  f <- pr_spark
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(v)) && identical(substitute(i), quote(!missing)) &&
        identical(class(x), "integer64") && length(x) == n)
      stop("copied the complete integer64 sparkline input")
    base::`[`(x, i, ...)
  }), parent = environment(f))
  expect_identical(capture.output(f(d)), capture.output(pr_spark(d)))

})

test_that("Repeated tree labels reuse whether a displayed child can expand", {

  child <- list(1L, 2L)
  x <- list(example = child)
  visits <- 0L
  f <- pr_tree
  environment(f) <- list2env(list(is.list = function(x) {
    if (identical(substitute(x), quote(v)) && rlang::is_reference(x, child) &&
        any(vapply(sys.calls(), function(cl) identical(cl[[1L]], quote(descend)), logical(1L))))
      visits <<- visits + 1L
    base::is.list(x)
  }), parent = environment(f))
  expect_identical(capture.output(f(x, max_depth = 1L)), capture.output(pr_tree(x, max_depth = 1L)))
  expect_identical(visits, 1L)

})

test_that("Long styled console wraps append pieces without repeated concatenation", {

  x <- paste0("\033[31m", strrep("\u03b1", 1500L), "\033[39m")
  f <- ._pr_wrap
  environment(f) <- list2env(list(c = function(...) {
    if (identical(substitute(list(...))[[2L]], quote(out))) stop("concatenated all wrapped pieces again")
    base::c(...)
  }), parent = environment(f))
  expect_identical(f(x, 12L), ._pr_wrap(x, 12L))
  expect_identical(paste0(cli::ansi_strip(f(x, 12L)), collapse = ""), cli::ansi_strip(x))

})

test_that("Sparkline factor identifiers use the occupied level count", {
  n <- 1600L
  x <- factor(c(seq_len(n), NA_integer_), levels = seq_len(n + 10L))
  f <- pr_spark
  environment(f) <- list2env(list(max = function(x, ...) {
    if (identical(substitute(x), quote(counts)) && length(x) == n)
      stop("scanned unique factor sparkline counts")
    base::max(x, ...)
  }), parent = environment(f))
  out <- capture.output(f(data.frame(id = x)))
  expect_match(out, "1600 unique values", fixed = TRUE)
  expect_match(out, "NA 0.1%", fixed = TRUE)
  x[2L] <- x[1L]
  out <- capture.output(f(data.frame(id = x)))
  expect_match(out, "1610 levels", fixed = TRUE)
  expect_match(out, "top 1", fixed = TRUE)
})

test_that("Wide printable table headings use their native byte widths", {
  d <- stats::setNames(as.data.frame(as.list(seq_len(200L))), sprintf("heading%03d", seq_len(200L)))
  draw <- function() capture.output(pr_table(d, width = 56L))
  expected <- draw()
  original <- cli::ansi_nchar
  local_mocked_bindings(ansi_nchar = function(x, ...) {
    if (identical(substitute(x), quote(headers)) && length(x) >= 128L) stop("performed redundant work")
    original(x, ...)
  }, .package = "cli")
  expect_identical(draw(), expected)
})

test_that("Numeric small probability cells reuse the computed upper bound", {
  v <- rep(c(0.00001, 0.0005), 600L)
  f <- ._p_cells
  environment(f) <- list2env(list(max = function(...) {
    if (identical(substitute(list(...))[[2L]], quote(v))) stop("performed redundant work")
    base::max(...)
  }), parent = environment(f))
  expect_identical(f(v), ._p_cells(v))
  v[10L] <- NA_real_
  expect_identical(f(v), ._p_cells(v))
})

test_that("Unclipped long ASCII console columns avoid ANSI alignment", {
  d <- data.frame(key = rep(c("odd", "even", "wide"), length.out = 135L))
  draw <- function(align) capture.output(pr_table(d, n = NULL, width = 40L, align = align))
  sides <- c("left", "right", "center")
  expected <- lapply(sides, draw)
  original <- cli::ansi_align
  local_mocked_bindings(ansi_align = function(text, ...) {
    if (length(text) == 136L) stop("performed redundant work")
    original(text, ...)
  }, .package = "cli")
  expect_identical(lapply(sides, draw), expected)
})

test_that("Balanced factor sparklines reuse the highest count and observed total", {
  d <- data.frame(g = factor(rep(seq_len(64L), 30L)))
  f <- pr_spark
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(counts)) && length(x) == 64L) stop("performed redundant work")
    base::"min"(x, ...)
  }), parent = environment(f))
  expect_identical(capture.output(f(d)), capture.output(pr_spark(d)))
})

test_that("Wide console tree names keep their measured sibling widths", {
  values <- stats::setNames(as.list(seq_len(150L)), sprintf("col%03d", seq_len(150L)))
  f <- pr_tree
  environment(f) <- list2env(list("[" = function(x, ...) {
    if (identical(substitute(x), quote(wid)) &&
        identical(substitute(list(...))[[2L]], quote(seq_len(sibling_count)))) stop("performed redundant work")
    base::"["(x, ...)
  }), parent = environment(f))
  run <- function(fn) capture.output(fn(values, max_items = 150L, max_lines = 8L))
  expect_identical(run(f), run(pr_tree))
})

test_that("Many wrapped ASCII lines use their byte lengths", {
  text <- paste(rep("first second third fourth", 260L), collapse = " ")
  expected <- ._pr_wrap(text, width = 18L)
  measure <- cli::ansi_nchar
  local_mocked_bindings(ansi_nchar = function(x, ...) {
    if (identical(substitute(x), quote(lines)) && length(x) >= 128L) stop("performed redundant work")
    measure(x, ...)
  }, .package = "cli")
  expect_identical(._pr_wrap(text, width = 18L), expected)
})

test_that("Distinct P-value edge endpoints exclude a uniform display key", {
  f <- ._p_cells
  environment(f) <- list2env(list("min" = function(x, ...) {
    if (identical(substitute(x), quote(values)) && length(x) >= 1024L) stop("performed redundant work")
    base::"min"(x, ...)
  }), parent = environment(f))
  values <- c(rep.int(0.00999, 600L), rep.int(0.04999, 600L))
  expect_identical(f(values), ._p_cells(values))
})

test_that("Positive table values need no search for signed zeros", {
  f <- pr_table
  equality <- function(e1, e2) {
    if (identical(substitute(e1), quote(fin)) && identical(substitute(e2), 0))
      stop("performed redundant work")
    base::"=="(e1, e2)
  }
  environment(f) <- list2env(list("==" = equality), parent = environment(f))
  d <- data.frame(score = rep(c(0.25, 0.75), 600L))
  output <- function(fn) capture.output(fn(d, n = NULL, width = 40L))
  expect_identical(output(f), output(pr_table))
})

test_that("Compact sparklines tabulate one-based samples without shifting them", {
  d <- data.frame(score = rep(c(3L, 1L, 2L, 1L), 370L))
  f <- pr_spark
  environment(f) <- list2env(list("-" = function(x, ...) {
    if (identical(substitute(x), quote(x)) && is.integer(x) && length(x) == nrow(d)) stop("performed redundant work")
    base::"-"(x, ...)
  }), parent = environment(f))
  expect_identical(capture.output(f(d)), capture.output(pr_spark(d)))
})

test_that("Detect mixed console encodings at the endpoints", {
  f <- ._pr_shared_encoding
  environment(f) <- list2env(list("all" = function(x, ...) {
    if (identical(substitute(x), quote(encoding == first))) stop("performed redundant work")
    base::"all"(x, ...)
  }), parent = environment(f))
  labels <- c(rep.int("ascii", 1200L), enc2utf8("\u4e2d"))
  expect_false(f(labels))
  expect_true(._pr_shared_encoding(rep.int("text", 128L)))
})

test_that("Return complete escaped console fields without a second scatter", {
  f <- ._pr_escape
  environment(f) <- list2env(list("[<-" = function(x, i, value) {
    if (identical(substitute(i), quote(affected)) && length(i) == length(x)) stop("performed redundant work")
    base::"[<-"(x, i, value = value)
  }), parent = environment(f))
  expect_identical(f(rep.int("A\tB", 1400L)), rep.int("A\\tB", 1400L))
  expect_identical(f(c("A\n", "\tB")), c("A\\n", "\\tB"))
  expect_identical(f(c("a", "b\n")), c("a", "b\\n"))
})

test_that("Clip full columns of long console labels without gathering them", {
  f <- ._pr_trim
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(working)) && identical(substitute(i), quote(over))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  labels <- sprintf("Measurement-%04d", 1:500)
  expect_identical(f(labels, 8L), ._pr_trim(labels, 8L))
  expect_identical(f("short", 8L), "short")
})

test_that("Reuse full numeric P columns when every row needs threshold checks", {
  f <- ._p_cells
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(v)) && identical(substitute(i), quote(candidates)) && length(i) == length(x)) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  values <- rep(c(0.04999, 0.00999), 640L)
  expect_identical(f(values), rep(._p_cells(values[1:2]), 640L))
})

test_that("Expand distinct runs of P labels without rematching them", {
  f <- ._p_cells
  environment(f) <- list2env(list("match" = function(x, ...) {
    if (identical(substitute(x), quote(heads))) stop("performed redundant work")
    base::"match"(x, ...)
  }), parent = environment(f))
  skip_if_not("vec_run_sizes" %in% getNamespaceExports("vctrs"))
  keys <- c("0.1", "<0.001", "0.05")
  expect_identical(f(rep(keys, each = 480L)), rep(._p_cells(keys), each = 480L))
})

test_that("Parse valid P text directly without replacing empty sets of invalid rows", {
  f <- ._p_cells
  environment(f) <- list2env(list("replace" = function(x, ...) {
    if (identical(substitute(x), quote(normalized))) stop("performed redundant work")
    base::"replace"(x, ...)
  }), parent = environment(f))
  x <- sprintf("%.5f", (1:800) / 1000)
  expect_identical(f(x), ._p_cells(x))
})

test_that("Parse entirely bounded P columns without a second row index", {
  f <- ._p_cells
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(parsed)) && identical(substitute(i), quote(bounded))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  x <- rep(c(">0.5", "<=0.01", "<0.05", "< 0.001"), 128L)
  expect_identical(f(x), ._p_cells(x))
})

test_that("Count decimal places directly for all-dotted P text", {
  f <- ._p_cells
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(mantissa)) && identical(substitute(i), quote(dotted))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  x <- rep(c(".001", "0.050", "<.01", "1.2e-4"), 128L)
  expect_identical(f(x), ._p_cells(x))
})

test_that("Classify directional P bounds once for all significance levels", {
  f <- ._p_cells
  environment(f) <- list2env(list("%in%" = function(x, table) {
    if (identical(substitute(x), quote(op)) && identical(x, "")) stop("performed redundant work")
    base::"%in%"(x, table)
  }), parent = environment(f))
  x <- rep(c("0.0009", "0.01", "0.05"), 260L)
  expect_identical(f(x), ._p_cells(x))
  expect_identical(f(c("<0.01", ">0.1")), ._p_cells(c("<0.01", ">0.1")))
})

test_that("Mark missing P labels only when the formatted cells contain gaps", {
  f <- ._p_cells
  environment(f) <- list2env(list("ifelse" = function(x, ...) {
    if (identical(substitute(x), quote(is.na(txt)))) stop("performed redundant work")
    base::"ifelse"(x, ...)
  }), parent = environment(f))
  withr::local_options(cli.num_colors = 1L)
  x <- rep(c("0.3", "<0.001", "0.01"), 300L)
  expect_identical(f(x), rep(c("0.3", "<0.001***", "0.01*"), 300L))
  expect_identical(f(c(NA, "0.1")), c("NA", "0.1"))
})

test_that("Exclude constant zero columns from dictionary and small-value scans", {
  f <- pr_table
  environment(f) <- list2env(list("abs" = function(x, ...) {
    if (identical(substitute(x), quote(v))) stop("performed redundant work")
    base::"abs"(x, ...)
  }), parent = environment(f))
  d <- data.frame(score = rep(c(-0, 0), 620L))
  draw <- function(fn) capture.output(fn(d, n = NULL, width = 38L))
  expect_identical(draw(f), draw(pr_table))
})

test_that("Skip the missing-name subset for fully resolved sparkline selectors", {
  f <- pr_spark
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(vars)) && identical(substitute(i), quote(is.na(columns)))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  d <- as.data.frame(matrix(1:36, nrow = 3))
  draw <- function(fn) capture.output(fn(d, vars = rev(names(d))))
  expect_identical(draw(f), draw(pr_spark))
  expect_error(pr_spark(d, vars = "absent"), "absent")
})

test_that("Shift compact sparkline integer bins in a single vector operation", {
  f <- pr_spark
  environment(f) <- list2env(list("+" = function(e1, e2) {
    if (identical(substitute(e1), quote(x - rng[1L]))) stop("performed redundant work")
    base::"+"(e1, e2)
  }), parent = environment(f))
  d <- data.frame(score = rep(-4:-1, 390L), low = rep(-.Machine$integer.max + 0:3, 390L))
  expect_identical(capture.output(f(d)), capture.output(pr_spark(d)))
})

test_that("Keep populated compact sparkline counts in place", {
  f <- pr_spark
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(counts)) && identical(substitute(i), quote(counts > 0L)) &&
        all(x > 0L)) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(score = rep(1:3, 470L))
  expect_identical(capture.output(f(d)), capture.output(pr_spark(d)))
  expect_identical(capture.output(f(data.frame(x = c(1L, 3L)))),
                   capture.output(pr_spark(data.frame(x = c(1L, 3L)))))
})

test_that("Reuse the integer missing mask when filtering sparkline measurements", {
  f <- pr_spark
  environment(f) <- list2env(list("is.finite" = function(x, ...) {
    if (identical(substitute(x), quote(num))) stop("performed redundant work")
    base::"is.finite"(x, ...)
  }), parent = environment(f))
  d <- data.frame(score = rep(c(2L, NA_integer_, -3L), 550L))
  expect_identical(capture.output(f(d)), capture.output(pr_spark(d)))
})

test_that("Pad sparse factor bars only when fewer counts than bins are available", {
  f <- pr_spark
  environment(f) <- list2env(list("is.na" = function(x, ...) {
    if (identical(substitute(x), quote(tab))) stop("performed redundant work")
    base::"is.na"(x, ...)
  }), parent = environment(f))
  d <- data.frame(key = factor(rep(1:60, times = 1:60)))
  expect_identical(capture.output(f(d)), capture.output(pr_spark(d)))
  d <- data.frame(key = factor(rep(c(2, 5), 600), levels = 1:50))
  expect_identical(capture.output(f(d)), capture.output(pr_spark(d)))
})

test_that("Use already ordered text runs for sparkline frequency ties", {
  f <- pr_spark
  environment(f) <- list2env(list("order" = function(x, ...) {
    if (identical(substitute(x), quote(labels))) stop("performed redundant work")
    base::"order"(x, ...)
  }), parent = environment(f))
  skip_if_not("vec_run_sizes" %in% getNamespaceExports("vctrs"))
  d <- data.frame(key = rep(sprintf("key%03d", 1:100), each = 18L))
  expect_identical(capture.output(f(d)), capture.output(pr_spark(d)))
  expect_true(any(grepl("top key001", capture.output(f(d)), fixed = TRUE)))
})

test_that("Derive sparkline presence totals from the missing count", {
  f <- pr_spark
  environment(f) <- list2env(list("sum" = function(x, ...) {
    if (identical(substitute(x), quote(!missing))) stop("performed redundant work")
    base::"sum"(x, ...)
  }), parent = environment(f))
  d <- data.frame(x = rep(c(1, 2, NA), 420L), y = rep(c(TRUE, NA, FALSE), 420L))
  expect_identical(capture.output(f(d)), capture.output(pr_spark(d)))
})

test_that("Use the first refined cell directly for uniform rounding candidates", {
  f <- ._p_cells
  environment(f) <- list2env(list("[<-" = function(x, i, value) {
    if (identical(substitute(i), quote(repeated$rows))) stop("performed redundant work")
    base::"[<-"(x, i, value = value)
  }), parent = environment(f))
  x <- rep(.049999, 1700L)
  expect_identical(f(x), rep(._p_cells(x[[1L]]), length(x)))
})

test_that("Build decimal place storage only for partially dotted probability text", {
  f <- ._p_cells
  environment(f) <- list2env(list("integer" = function(x, ...) {
    if (identical(substitute(x), quote(length(mantissa)))) stop("performed redundant work")
    base::"integer"(x, ...)
  }), parent = environment(f))
  withr::local_options(cli.num_colors = 1L)
  x <- rep(c(".05", "0.01", "0.009", "0.001", "0.05"), 140L)
  expect_identical(f(x), ._p_cells(x))
})

test_that("Check impossible inequality endpoints only on bounded console text", {
  f <- ._p_cells
  environment(f) <- list2env(list("==" = function(e1, e2) {
    if (identical(substitute(e1), quote(op)) && identical(e2, ">")) stop("performed redundant work")
    base::"=="(e1, e2)
  }), parent = environment(f))
  withr::local_options(cli.num_colors = 1L)
  x <- rep(c(".05", "0.01", "0.009", "0.001", "0.05"), 140L)
  expect_identical(f(x), ._p_cells(x))
})

test_that("Skip a second star threshold in plain tables without moderate significance", {
  f <- ._p_cells
  environment(f) <- list2env(list("&" = function(e1, e2) {
    if (identical(substitute(e1), quote(sig))) stop("performed redundant work")
    base::"&"(e1, e2)
  }), parent = environment(f))
  withr::local_options(cli.num_colors = 1L)
  x <- c("0.3", "0.0005", "<.001", "0.05", "missing", NA_character_)
  expect_identical(f(x), c("0.3", "0.0005***", "<.001***", "0.05", "missing", "NA"))
})

test_that("Validate long integer row highlights with a scalar minimum", {
  f <- pr_table
  environment(f) <- list2env(list("<" = function(e1, e2) {
    if (identical(substitute(e1), quote(highlight))) stop("performed redundant work")
    base::"<"(e1, e2)
  }), parent = environment(f))
  withr::local_options(cli.num_colors = 1L)
  d <- data.frame(x = 1:12)
  expect_identical(capture.output(f(d, highlight = 1:4096, width = 80)),
                   capture.output(pr_table(d, highlight = 1:4096, width = 80)))
  expect_error(f(d, highlight = c(1L, -1L)), "non-negative")
})

test_that("Omit the empty highlight sorting pass in console tables", {
  f <- pr_table
  environment(f) <- list2env(list("sort" = function(x, ...) {
    if (identical(substitute(x), quote(unique(highlight[highlight >= 1L & highlight <= nrow(data)])))) stop("performed redundant work")
    base::"sort"(x, ...)
  }), parent = environment(f))
  withr::local_options(cli.num_colors = 1L)
  d <- data.frame(x = 1:4, y = letters[1:4])
  expect_identical(capture.output(f(d, width = 80, n = 12L)),
                   capture.output(pr_table(d, width = 80, n = 12L)))
})

test_that("Skip probability column matching for ordinary console tables", {
  f <- pr_table
  environment(f) <- list2env(list("setdiff" = function(x, ...) {
    if (identical(substitute(x), quote(p_col))) stop("performed redundant work")
    base::"setdiff"(x, ...)
  }), parent = environment(f))
  withr::local_options(cli.num_colors = 1L)
  d <- data.frame(x = 1:4, y = letters[1:4])
  expect_identical(capture.output(f(d, width = 80, n = 12L)),
                   capture.output(pr_table(d, width = 80, n = 12L)))
})

test_that("Use complete finite row widths directly for scientific notation checks", {
  f <- pr_table
  environment(f) <- list2env(list("&" = function(e1, e2) {
    if (identical(substitute(e1), quote(finite)) && identical(substitute(e2), quote(nchar(txt) > limit))) stop("performed redundant work")
    base::"&"(e1, e2)
  }), parent = environment(f))
  withr::local_options(cli.num_colors = 1L)
  d <- data.frame(x = c(0.03, 1.25, 1e80, 2.3))
  expect_identical(capture.output(f(d, width = 38)),
                   capture.output(pr_table(d, width = 38)))
})

test_that("Avoid rewriting complete console column names", {
  f <- pr_table
  environment(f) <- list2env(list("is.na" = function(x, ...) {
    if (identical(substitute(x), quote(headers))) stop("performed redundant work")
    base::"is.na"(x, ...)
  }), parent = environment(f))
  withr::local_options(cli.num_colors = 1L)
  d <- data.frame(a = 1:5, b = letters[1:5])
  expect_identical(capture.output(f(d, width = 80, n = 12L)),
                   capture.output(pr_table(d, width = 80, n = 12L)))
})

test_that("Classify complete numeric probability cells without a validity mask", {
  f <- ._p_cells
  environment(f) <- list2env(list("is.na" = function(x, ...) {
    if (identical(substitute(x), quote(num)) && !anyNA(x)) stop("performed redundant work")
    base::"is.na"(x, ...)
  }), parent = environment(f))
  x <- rep(c(.0499, .0099, .0004, .75), 420L)
  expect_identical(f(x), ._p_cells(x))
  expect_identical(f(c(NA, x[1:4])), ._p_cells(c(NA, x[1:4])))
})

test_that("Keep required console columns in their original order without deduplication", {
  f <- pr_table
  environment(f) <- list2env(list("unique" = function(x, ...) {
    if (identical(substitute(x), quote(c(1L, which(is_p))))) stop("performed redundant work")
    base::"unique"(x, ...)
  }), parent = environment(f))
  withr::local_options(cli.num_colors = 1L)
  d <- data.frame(p = c(.01, .9), measure = 1:2, other = c("alpha", "beta"), q = c(.04, .06))
  expect_identical(capture.output(f(d, p_col = c("p", "q"), width = 48)),
                   capture.output(pr_table(d, p_col = c("p", "q"), width = 48)))
})

test_that("Skip sorting the visible column positions when no optional field fits", {
  f <- pr_table
  environment(f) <- list2env(list("sort" = function(x, ...) {
    if (identical(substitute(x), quote(c(keep, optional[seq_len(fitted)])))) stop("performed redundant work")
    base::"sort"(x, ...)
  }), parent = environment(f))
  withr::local_options(cli.num_colors = 1L)
  d <- data.frame(p = c(.01, .9), measure = 1:2, other = c("alpha", "beta"), q = c(.04, .06))
  expect_identical(capture.output(f(d, p_col = c("p", "q"), width = 14)),
                   capture.output(pr_table(d, p_col = c("p", "q"), width = 14)))
})

test_that("Build omitted console headers from the remaining optional positions", {
  f <- pr_table
  environment(f) <- list2env(list("setdiff" = function(x, ...) {
    if (identical(substitute(x), quote(seq_along(cells))) && exists("fitted", parent.frame(), inherits = FALSE)) stop("performed redundant work")
    base::"setdiff"(x, ...)
  }), parent = environment(f))
  withr::local_options(cli.num_colors = 1L)
  d <- data.frame(p = c(.01, .9), measure = 1:2, other = c("alpha", "beta"), q = c(.04, .06))
  expect_identical(capture.output(f(d, p_col = c("p", "q"), width = 27)),
                   capture.output(pr_table(d, p_col = c("p", "q"), width = 27)))
  expect_identical(capture.output(f(d, p_col = c("p", "q"), width = 16)),
                   capture.output(pr_table(d, p_col = c("p", "q"), width = 16)))
})

test_that("Limit exact console threshold comparisons to strict upper bounds", {
  f <- ._p_cells
  environment(f) <- list2env(list("==" = function(e1, e2) {
    if (identical(substitute(e1), quote(significant)) && identical(substitute(e2), quote(as.character(cut_digit))) &&
        !length(get("bounded", envir = parent.frame()))) stop("performed redundant work")
    base::"=="(e1, e2)
  }), parent = environment(f))
  withr::local_options(cli.num_colors = 1L)
  x <- rep(c(".05", "0.01", "0.009", "0.001", "0.05"), 140L)
  expect_identical(f(x), ._p_cells(x))
  bounds <- c("<0.05", "<=0.05", ">0.1", "<.001")
  expect_identical(f(bounds), ._p_cells(bounds))
})

test_that("Validate sparkline selectors without filtering unique headers", {
  f <- pr_spark
  environment(f) <- list2env(list("%in%" = function(x, ...) {
    if (identical(substitute(x), quote(names(data)))) stop("performed redundant work")
    base::"%in%"(x, ...)
  }), parent = environment(f))
  d <- data.frame(x = 1:6, z = 6:1)
  render <- function(fn) capture.output(fn(d, vars = c("z", "x", "z")))
  expect_identical(render(f), render(pr_spark))
})

test_that("Use the original headers when summarizing every sparkline column", {
  f <- pr_spark
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(names(data))) && identical(substitute(i), quote(columns))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(one = 1:12, two = letters[1:12])
  render <- function(fn) capture.output(fn(d))
  expect_identical(render(f), render(pr_spark))
})

test_that("Use the full sample directly for small sparkline bin probes", {
  f <- pr_spark
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(x)) && identical(substitute(i), quote(seq_len(min(length(x), bins + 1))))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(score = c(3L, 77L, 91L, -12L), ratio = c(1.1, 2, 1.3, 100))
  render <- function(fn) capture.output(fn(d))
  expect_identical(render(f), render(pr_spark))
})

test_that("Reuse sorted distinct sparkline values before counting sparse bins", {
  f <- pr_spark
  environment(f) <- list2env(list("sort" = function(x, ...) {
    if (identical(substitute(x), quote(u))) stop("performed redundant work")
    base::"sort"(x, ...)
  }), parent = environment(f))
  d <- data.frame(score = rep(c(1L, 90L, 170L), each = 20L))
  render <- function(fn) capture.output(fn(d))
  expect_identical(render(f), render(pr_spark))
})

test_that("Normalize sparkline counts without a separate double vector", {
  f <- pr_spark
  environment(f) <- list2env(list("as.numeric" = function(x, ...) {
    if (identical(substitute(x), quote(counts)) && is.null(attributes(x))) stop("performed redundant work")
    base::"as.numeric"(x, ...)
  }), parent = environment(f))
  d <- data.frame(score = rep(2:9, 10L), kind = rep(c("a", "b"), 40L), flag = rep(c(TRUE, FALSE), 40L))
  render <- function(fn) capture.output(fn(d))
  expect_identical(render(f), render(pr_spark))
})

test_that("Omit the missing predicate for complete nonfinite sparkline inputs", {
  f <- pr_spark
  environment(f) <- list2env(list("&" = function(e1, e2) {
    if (identical(substitute(e1), quote(!missing)) && identical(substitute(e2), quote(is.finite(num)))) stop("performed redundant work")
    base::"&"(e1, e2)
  }), parent = environment(f))
  d <- data.frame(score = c(-Inf, 0, 1, Inf, 9, 7))
  render <- function(fn) capture.output(fn(d))
  expect_identical(render(f), render(pr_spark))
})

test_that("Use occupied factor bars directly when all fit the sparkline", {
  f <- pr_spark
  environment(f) <- list2env(list("head" = function(x, ...) {
    if (identical(substitute(x), quote(sort(counts, decreasing = TRUE)))) stop("performed redundant work")
    utils::"head"(x, ...)
  }), parent = environment(f))
  d <- data.frame(group = factor(c(1L, 3L, 3L, 6L, NA), levels = 1:90))
  render <- function(fn) capture.output(fn(d, bins = 5L))
  expect_identical(render(f), render(pr_spark))
})

test_that("Keep both logical sparkline bars in place when populated", {
  f <- pr_spark
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(tab)) && identical(substitute(i), quote(tab > 0L))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  d <- data.frame(flag = c(TRUE, FALSE, TRUE, NA))
  render <- function(fn) capture.output(fn(d))
  expect_identical(render(f), render(pr_spark))
})

test_that("Compare tied character sparkline frequencies with the known peak", {
  f <- pr_spark
  environment(f) <- list2env(list("max" = function(x, ...) {
    if (identical(substitute(x), quote(tab))) stop("performed redundant work")
    base::"max"(x, ...)
  }), parent = environment(f))
  d <- data.frame(kind = rep(sprintf("label%03d", 1:70), 5L))
  render <- function(fn) capture.output(fn(d))
  expect_identical(render(f), render(pr_spark))
})

test_that("Check text ordering before requesting sparkline run helpers", {
  f <- pr_spark
  environment(f) <- list2env(list("getNamespaceExports" = function(x, ...) {
    if (identical(substitute(x), quote("vctrs"))) stop("performed redundant work")
    base::"getNamespaceExports"(x, ...)
  }), parent = environment(f))
  d <- data.frame(word = rep(c("zinc", "iron", "gold"), 400L))
  render <- function(fn) capture.output(fn(d))
  expect_identical(render(f), render(pr_spark))
})

test_that("Reserve sparkline alias type checks for long inputs", {
  f <- pr_spark
  environment(f) <- list2env(list("class" = function(x, ...) {
    if (identical(substitute(x), quote(value))) stop("performed redundant work")
    base::"class"(x, ...)
  }), parent = environment(f))
  d <- data.frame(kind = factor(letters[1:9]), date = as.Date('2026-01-01') + 1:9)
  render <- function(fn) capture.output(fn(d))
  expect_identical(render(f), render(pr_spark))
})

test_that("Reuse sparkline indentation on narrow consoles", {
  f <- pr_spark
  environment(f) <- list2env(list("strrep" = function(x, times) {
    if (identical(substitute(times), quote(indent)) && { calls <<- calls + 1L; calls > 1L }) stop("performed redundant work")
    base::"strrep"(x, times)
  }), parent = environment(f))
  calls <- 0L
  withr::local_options(width = 32L, cli.width = 32L)
  d <- data.frame(a_long_variable_heading = 1:12, another_long_variable_heading = 21:32)
  render <- function(fn) capture.output(fn(d))
  expect_identical(render(f), render(pr_spark))
})

test_that("Invert key value exclusions only when null entries occur", {
  f <- ._kv_lines
  environment(f) <- list2env(list("!" = function(x, ...) {
    if (identical(substitute(x), quote(vapply(x, is.null, logical(1))))) stop("performed redundant work")
    base::"!"(x, ...)
  }), parent = environment(f))
  x <- list(item = "abc", count = 2L, sample = 1:3)
  expect_identical(f(x, width = 55L), ._kv_lines(x, width = 55L))
  expect_identical(f(list(a = NULL, b = "keep")), f(list(b = "keep")))
})

test_that("Defer integer key value run discovery until the probe repeats", {
  f <- ._kv_lines
  environment(f) <- list2env(list("getNamespaceExports" = function(x, ...) {
    if (identical(substitute(x), quote("vctrs"))) stop("performed redundant work")
    base::"getNamespaceExports"(x, ...)
  }), parent = environment(f))
  x <- stats::setNames(1:1300, sprintf("k%04d", 1:1300))
  expect_identical(f(x, width = 55L), ._kv_lines(x, width = 55L))
})

test_that("Render scalar key value fields without joining a singleton", {
  f <- ._kv_lines
  environment(f) <- list2env(list("paste" = function(x, ...) {
    if (identical(substitute(x), quote(v)) && length(x) == 1L && !is.na(x)) stop("performed redundant work")
    base::"paste"(x, ...)
  }), parent = environment(f))
  x <- list(a = "text", b = 3L, c = NA_real_, d = 1:3)
  expect_identical(f(x, width = 55L), ._kv_lines(x, width = 55L))
})

test_that("Wrap single key value segments without list flattening", {
  f <- ._kv_lines
  environment(f) <- list2env(list("unlist" = function(x, ...) {
    if (is.call(substitute(x)) && identical(substitute(x)[[1L]], quote(lapply)) &&
        identical(substitute(x)[[2L]][[1L]], quote(`if`))) stop("performed redundant work")
    base::"unlist"(x, ...)
  }), parent = environment(f))
  x <- list(abc = "one two three four", def = "two", g = "")
  expect_identical(f(x, width = 13L), ._kv_lines(x, width = 13L))
})

test_that("Validate double row highlights with endpoint bounds", {
  f <- pr_table
  environment(f) <- list2env(list("is.finite" = function(x, ...) {
    if (identical(substitute(x), quote(highlight))) stop("performed redundant work")
    base::"is.finite"(x, ...)
  }), parent = environment(f))
  d <- data.frame(item = letters, score = 1:26)
  render <- function(fn) capture.output(fn(d, highlight = as.double(1:2000), width = 70L))
  expect_identical(render(f), render(pr_table))
  for (bad in list(-1, Inf, 2.2)) expect_error(f(d, highlight = bad), "non-negative")
})

test_that("Render ordinary console frames without coercing them again", {
  f <- pr_table
  environment(f) <- list2env(list("as.data.frame" = function(x, ...) {
    if (identical(substitute(x), quote(data))) stop("performed redundant work")
    base::"as.data.frame"(x, ...)
  }), parent = environment(f))
  d <- data.frame(item = letters[1:4], score = 11:14, p = c(0.001, 0.5, 0.02, 0.86))
  render <- function(fn) capture.output(fn(d, width = 62L, n = 2L, rownames = TRUE))
  expect_identical(render(f), render(pr_table))
})

test_that("Keep required probability positions for narrow console heading layout", {
  f <- pr_table
  environment(f) <- list2env(list("setdiff" = function(x, ...) {
    if (identical(substitute(x), quote(keep))) stop("performed redundant work")
    base::"setdiff"(x, ...)
  }), parent = environment(f))
  d <- data.frame(description = letters[1:4], probability = c(0, 1, 0.03, 0.8))
  render <- function(fn) capture.output(fn(d, width = 14L, p_col = "probability"))
  expect_identical(render(f), render(pr_table))
})

test_that("Skip optional position matching for fully required console tables", {
  f <- pr_table
  environment(f) <- list2env(list("setdiff" = function(x, ...) {
    if (identical(substitute(x), quote(seq_along(cells)))) stop("performed redundant work")
    base::"setdiff"(x, ...)
  }), parent = environment(f))
  d <- data.frame(description = letters[1:4], p = c(0, 1, 0.03, 0.8))
  render <- function(fn) capture.output(fn(d, width = 30L, p_col = "p"))
  expect_identical(render(f), render(pr_table))
})

test_that("Reuse sequential column order when every console field fits", {
  f <- pr_table
  environment(f) <- list2env(list("sort" = function(x, ...) {
    if (identical(substitute(x), quote(c(keep, optional[seq_len(fitted)])))) stop("performed redundant work")
    base::"sort"(x, ...)
  }), parent = environment(f))
  d <- data.frame(item = letters[1:4], score = 11:14, p = c(0.001, 0.5, 0.02, 0.86))
  render <- function(fn) capture.output(fn(d, width = 100L, p_col = "p"))
  expect_identical(render(f), render(pr_table))
})

test_that("Return fully aligned ASCII table cells without padding", {
  f <- pr_table
  environment(f) <- list2env(list("strrep" = function(x, times) {
    if (identical(substitute(times), quote(gap))) stop("performed redundant work")
    base::"strrep"(x, times)
  }), parent = environment(f))
  d <- data.frame(key = sprintf("%03d", 1:180))
  render <- function(fn) capture.output(fn(d, n = Inf, width = 40L, align = 'left'))
  expect_identical(render(f), render(pr_table))
})

test_that("Return repeated clipped labels without scattering into a plain vector", {
  f <- ._pr_trim
  environment(f) <- list2env(list("[<-" = function(x, i, value) {
    if (missing(i) && length(x) > 1024L) stop("performed redundant work")
    base::"[<-"(x, i, value = value)
  }), parent = environment(f))
  values <- rep(c("long heading", "short heading"), 700L)
  expect_identical(f(values, 5L), ._pr_trim(values, 5L))
  expect_identical(f(rep.int("heading", 1100L), 4L), ._pr_trim(rep.int("heading", 1100L), 4L))
})

test_that("Check the last console probability before scanning for a low upper bound", {
  f <- ._p_cells
  environment(f) <- list2env(list("max" = function(x, ...) {
    if (identical(substitute(x), quote(-Inf))) stop("performed redundant work")
    base::"max"(x, ...)
  }), parent = environment(f))
  x <- seq(.0001, .8, length.out = 2000L)
  for (cols in c(1L, 16777216L)) {
    withr::with_options(list(cli.num_colors = cols), expect_identical(f(x), ._p_cells(x)))
  }
})

test_that("Reuse complete console labels when checking rounded probabilities", {
  f <- ._p_cells
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(txt)) && !missing(i) && identical(substitute(i), quote(candidates)) && length(i) == length(x)) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  x <- seq(.04951, .04999, length.out = 240L)
  for (cols in c(1L, 16777216L)) {
    withr::with_options(list(cli.num_colors = cols), expect_identical(f(x), ._p_cells(x)))
  }
})

test_that("Avoid reselecting complete threshold rows during decimal refinement", {
  f <- ._p_cells
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(candidates)) && is.logical(i) && isTRUE(all(i))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  x <- c(.049999999, .009999999, NA_real_, .5)
  for (cols in c(1L, 16777216L)) {
    withr::with_options(list(cli.num_colors = cols), expect_identical(f(x), ._p_cells(x)))
  }
})

test_that("Preserve plain character probability text before trimming", {
  f <- ._p_cells
  environment(f) <- list2env(list("as.character" = function(x, ...) {
    if (identical(substitute(x), quote(v))) stop("performed redundant work")
    base::"as.character"(x, ...)
  }), parent = environment(f))
  x <- c(" 0.050 ", "0.009", "<0.001", NA_character_, "n/a")
  for (cols in c(1L, 16777216L)) {
    withr::with_options(list(cli.num_colors = cols), expect_identical(f(x), ._p_cells(x)))
  }
})

test_that("Render uniform textual probability columns before testing run boundaries", {
  f <- ._p_cells
  environment(f) <- list2env(list("getNamespaceExports" = function(x, ...) {
    if (identical(substitute(x), quote("vctrs"))) stop("performed redundant work")
    base::"getNamespaceExports"(x, ...)
  }), parent = environment(f))
  x <- rep("<0.0005", 2100L)
  for (cols in c(1L, 16777216L)) {
    withr::with_options(list(cli.num_colors = cols), expect_identical(f(x), ._p_cells(x)))
  }
  expect_identical(f(rep(NA_character_, 1300L)), ._p_cells(rep(NA_character_, 1300L)))
})

test_that("Remove leading signs only when console probability text contains them", {
  f <- ._p_cells
  environment(f) <- list2env(list("sub" = function(x, ...) {
    if (identical(x, "^[+-]")) stop("performed redundant work")
    base::"sub"(x, ...)
  }), parent = environment(f))
  x <- c("0.050", ".1", "1e-4", NA_character_, "<0.005")
  for (cols in c(1L, 16777216L)) {
    withr::with_options(list(cli.num_colors = cols), expect_identical(f(x), ._p_cells(x)))
  }
})

test_that("Keep dotless probability coefficients intact in console cells", {
  f <- ._p_cells
  environment(f) <- list2env(list("gsub" = function(x, ...) {
    if (identical(x, ".")) stop("performed redundant work")
    base::"gsub"(x, ...)
  }), parent = environment(f))
  x <- c("1", "0", "2e-3", "<1e-2", "5e-2", NA_character_)
  for (cols in c(1L, 16777216L)) {
    withr::with_options(list(cli.num_colors = cols), expect_identical(f(x), ._p_cells(x)))
  }
})

test_that("Validate unsupported probability directions with the existing operator set", {
  f <- ._p_cells
  environment(f) <- list2env(list("==" = function(e1, e2) {
    if (identical(substitute(e1), quote(op)) && identical(e2, ">")) stop("performed redundant work")
    base::"=="(e1, e2)
  }), parent = environment(f))
  x <- c(">1", ">=1", "<0", "<.05", "<=.01", "3e-4")
  for (cols in c(1L, 16777216L)) {
    withr::with_options(list(cli.num_colors = cols), expect_identical(f(x), ._p_cells(x)))
  }
})

test_that("Skip colour selection for complete object summaries", {
  f <- ._obj_desc
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(vals)) && !missing(i) && identical(substitute(i), quote(missing))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  x <- c(a = 11, b = 23)
  expect_identical(f(x), ._obj_desc(x))
  expect_identical(f(x, colour = TRUE), ._obj_desc(x, colour = TRUE))
})

test_that("Label all matching preview values without gathering each vector", {
  f <- ._obj_desc
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(hit)) && !missing(i) && identical(substitute(i), quote(labelled))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  x <- structure(c(1L, 2L, 1L), labels = c(one = 1L, two = 2L))
  expect_identical(f(x), ._obj_desc(x))
  expect_identical(f(x, colour = TRUE), ._obj_desc(x, colour = TRUE))
})

test_that("Render fully named atomic previews without two name lookups", {
  f <- ._obj_desc
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(nm)) && !missing(i) && identical(substitute(i), quote(named))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  x <- c(first = 5, second = 8, third = NA_real_)
  expect_identical(f(x), ._obj_desc(x))
  expect_identical(f(x, colour = TRUE), ._obj_desc(x, colour = TRUE))
})

test_that("Take a bounded sequence directly for named list summaries", {
  f <- ._obj_desc
  environment(f) <- list2env(list("seq_along" = function(x, ...) {
    if (identical(substitute(x), quote(v))) stop("performed redundant work")
    base::"seq_along"(x, ...)
  }), parent = environment(f))
  x <- setNames(as.list(1:1000), paste0("item", 1:1000))
  expect_identical(f(x, inside = TRUE), ._obj_desc(x, inside = TRUE))
})

test_that("Capture probability operators and decimal starts in one pass", {
  f <- ._p_cells
  environment(f) <- list2env(list("sub" = function(pattern, replacement, x, ...) {
    if (identical(substitute(x), quote(parsed))) stop("performed redundant work")
    base::"sub"(pattern, replacement, x, ...)
  }), parent = environment(f))
  x <- c("< 0.05", "<=0.001", "> 0.5", "\u2264\t0.01", "<\n0.01", "\u2265 0.8")
  expect_identical(f(x), ._p_cells(x))
  x <- c(x, NA_character_, "0.03", "bad")
  expect_identical(f(x), ._p_cells(x))
})

test_that("Strip explicit probability signs by position", {
  f <- ._p_cells
  environment(f) <- list2env(list("sub" = function(pattern, replacement, x, ...) {
    if (identical(pattern, "^[+-]")) stop("performed redundant work")
    base::"sub"(pattern, replacement, x, ...)
  }), parent = environment(f))
  x <- c("0", "+0.001", "-1", "< -0", "+1e-5", "-0.05", NA_character_)
  expect_identical(f(x), ._p_cells(x))
})

test_that("Count probability decimal places from the dot offset", {
  f <- ._p_cells
  environment(f) <- list2env(list("sub" = function(pattern, replacement, x, ...) {
    if (identical(substitute(x), quote(mantissa))) stop("performed redundant work")
    base::"sub"(pattern, replacement, x, ...)
  }), parent = environment(f))
  x <- c(".04", "0.5", "+0.0010", "001.25e-2", "1.", ".0")
  expect_identical(f(x), ._p_cells(x))
  x <- c(x, "1", NA_character_)
  expect_identical(f(x), ._p_cells(x))
})

test_that("Keep nonzero precision tails without stripping absent zeroes", {
  f <- ._p_cells
  environment(f) <- list2env(list("sub" = function(pattern, replacement, x, ...) {
    if (identical(pattern, "0+$")) stop("performed redundant work")
    base::"sub"(pattern, replacement, x, ...)
  }), parent = environment(f))
  x <- c("0", "1", NA_character_, "1e-4", "< 0.05", "0.03")
  expect_identical(f(x), ._p_cells(x))
})

test_that("Bypass the sign validity mask for unsigned probability text", {
  f <- ._p_cells
  environment(f) <- list2env(list("|" = function(e1, e2) {
    if (identical(substitute(e1), quote(!negative))) stop("performed redundant work")
    base::"|"(e1, e2)
  }), parent = environment(f))
  x <- c("0.00001", "0", "1", "2", NA_character_, "< 0.1")
  expect_identical(f(x), ._p_cells(x))
})

test_that("Omit strict zero checks for positive probability limits", {
  f <- ._p_cells
  environment(f) <- list2env(list("&" = function(e1, e2) {
    if (identical(substitute(e1), quote(strict)) && identical(substitute(e2), quote(zero))) stop("performed redundant work")
    base::"&"(e1, e2)
  }), parent = environment(f))
  x <- c("< 0.05", "< 0.01", "0.1", NA_character_)
  expect_identical(f(x), ._p_cells(x))
})

test_that("Reuse the minimum when screening strong numeric probability cells", {
  f <- ._p_cells
  environment(f) <- list2env(list("<" = function(e1, e2) {
    if (identical(substitute(e1), quote(num)) && identical(e2, 0.001)) stop("performed redundant work")
    base::"<"(e1, e2)
  }), parent = environment(f))
  x <- c(0.001, 0.004, 0.0497, NA_real_)
  expect_identical(f(x), ._p_cells(x))
})

test_that("Stop decimal refinement before selecting empty probability subsets", {
  f <- ._p_cells
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(candidates)) && !missing(i) && identical(substitute(i), quote(refine)) && !any(i)) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  x <- c(0.04999, 0.00999, 0.6)
  expect_identical(f(x), ._p_cells(x))
})

test_that("Keep unsuffixed probability columns out of star concatenation", {
  f <- ._p_cells
  environment(f) <- list2env(list("paste0" = function(x, ...) {
    if (identical(substitute(x), quote(txt))) stop("performed redundant work")
    base::"paste0"(x, ...)
  }), parent = environment(f))
  x <- c("0.5", "0.1", "> 0.7", "NA", "1.0")
  expect_identical(f(x), ._p_cells(x))
})

test_that("Reuse all sparkline column positions for an exact header selection", {
  f <- pr_spark
  environment(f) <- list2env(list("match" = function(x, ...) {
    if (identical(substitute(x), quote(vars))) stop("performed redundant work")
    base::"match"(x, ...)
  }), parent = environment(f))
  d <- data.frame(x = 1:4, y = letters[1:4])
  expect_identical(capture.output(f(d, vars = names(d))), capture.output(pr_spark(d, vars = names(d))))
})

test_that("Avoid a second extrema scan for entirely missing integer sparklines", {
  f <- pr_spark
  environment(f) <- list2env(list("max" = function(x, ...) {
    if (identical(substitute(x), quote(-Inf))) stop("performed redundant work")
    base::"max"(x, ...)
  }), parent = environment(f))
  d <- data.frame(x = rep(NA_integer_, 1800), y = rep(NA, 1800))
  expect_identical(capture.output(f(d)), capture.output(pr_spark(d)))
})

test_that("Assign unit frequencies directly to distinct sparse sparkline values", {
  f <- pr_spark
  environment(f) <- list2env(list("match" = function(x, ...) {
    if (identical(substitute(x), quote(x))) stop("performed redundant work")
    base::"match"(x, ...)
  }), parent = environment(f))
  d <- data.frame(x = c(300L, 1L, 20L, 4L))
  expect_identical(capture.output(f(d)), capture.output(pr_spark(d)))
})

test_that("Keep single occupied factor bars out of frequency sorting", {
  f <- pr_spark
  environment(f) <- list2env(list("sort" = function(x, ...) {
    if (identical(substitute(x), quote(counts))) stop("performed redundant work")
    base::"sort"(x, ...)
  }), parent = environment(f))
  d <- data.frame(g = factor(rep(c(17L, NA_integer_), 25), levels = 1:60))
  expect_identical(capture.output(f(d)), capture.output(pr_spark(d)))
})

test_that("Check mixed endpoint encodings before inspecting a full console column", {
  x <- c(rep("a", 1100L), enc2utf8("\u4e2d"))
  expect_false(._pr_shared_encoding(x))
})

test_that("Return empty console character input before running the control pattern", {
  x <- structure(character(), names = character())
  expect_identical(._pr_escape(x), x)
  expect_identical(._pr_escape(character()), character())
})

test_that("Escape repeated identical control labels without a uniqueness sample", {
  x <- rep("x\ty\n", 1512L)
  expect_identical(._pr_escape(x), rep("x\\ty\\n", length(x)))
})

test_that("Use a direct control lookup for one-character console fields", {
  expect_identical(._pr_escape(c(a = "raw", b = "\t")), c(a = "raw", b = "\\t"))
  expect_identical(._pr_escape(rep("\n", 1600L)), rep("\\n", 1600L))
})

test_that("Retain a single complete escaped field without scalar recycling", {
  expect_identical(._pr_escape("one\ttwo\r"), "one\\ttwo\\r")
})

test_that("Avoid sampling uniform console labels before measuring their width", {
  x <- rep("hello world", 1300L)
  expect_identical(._pr_trim(x, 30L), x)
  expect_identical(._pr_trim(x, 6L), rep(as.character(cli::ansi_strtrim(x[1], 6L)), length(x)))
})

test_that("Check short printable labels against the byte budget before measuring ANSI width", {
  x <- c(a = "short", b = NA, c = "cell")
  expect_identical(._pr_trim(x, 6L), x)
  expect_identical(._pr_trim("ok", 2L), "ok")
})

test_that("Return completely clipped plain columns without a second indexed write", {
  x <- sprintf("column-%05d", seq_len(1200L))
  expect_identical(._pr_trim(x, 7L), as.character(cli::ansi_strtrim(x, 7L)))
})

test_that("Use the byte width of printable ASCII wrap results even for short notes", {
  expect_identical(._pr_wrap("one two three", 7L),
                   as.character(cli::ansi_strwrap("one two three", width = 7L, exdent = 0L)))
})

test_that("Validate plain integer console limits without double truncation", {
  expect_identical(._pr_count(3L, "limit", lower = 2L), 3L)
  expect_invisible(._pr_count(0L, "limit"))
})

test_that("Skip the lower rounding interval for probabilities starting at one percent", {
  withr::local_options(cli.num_colors = 1L)
  x <- c(0.01, 0.0499, 0.05, NA_real_)
  expect_identical(._p_cells(x), c("0.010*", "0.0499*", "0.050", "NA"))
})

test_that("Reuse the column minimum when every probability needs refinement", {
  withr::local_options(cli.num_colors = 1L)
  x <- rep(0.0099, 1200L)
  expect_identical(._p_cells(x), rep("0.0099**", length(x)))
})

test_that("Avoid a second significance mask for numeric cells bounded below by one percent", {
  withr::local_options(cli.num_colors = 1L)
  x <- c(0.01, 0.025, 0.05, 0.20)
  expect_identical(._p_cells(x), c("0.010*", "0.025*", "0.050", "0.200"))
})

test_that("Check the middle probability before scanning for a small upper bound", {
  withr::local_options(cli.num_colors = 1L)
  v <- rep(0.003, 1400L)
  v[700L] <- 0.07
  out <- ._p_cells(v)
  expect_identical(out[c(1L, 700L, 1400L)], c("0.003**", "0.070", "0.003**"))
})

test_that("Use the known upper bound for complete two-star numeric columns", {
  withr::local_options(cli.num_colors = 1L)
  v <- rep(c(0.001, 0.0094), 700L)
  expect_identical(._p_cells(v), rep(c("0.001**", "0.009**"), 700L))
})

test_that("Rule out constant P text with a central comparison before scanning all cells", {
  withr::local_options(cli.num_colors = 1L)
  x <- rep("0.2", 1600L)
  x[800L] <- "0.04"
  expect_identical(._p_cells(x)[c(1L, 800L, 1600L)], c("0.2", "0.04*", "0.2"))
})

test_that("Read two consecutive probability text runs without hashing their labels", {
  withr::local_options(cli.num_colors = 1L)
  skip_if_not("vec_run_sizes" %in% getNamespaceExports("vctrs"))
  x <- rep(c("<0.001", "0.03"), each = 750L)
  expect_identical(._p_cells(x), rep(c("<0.001***", "0.03*"), each = 750L))
})

test_that("Remove signs directly when every probability coefficient is signed", {
  withr::local_options(cli.num_colors = 1L)
  x <- c("+0.04", "-0", "-0.7", "+1e-4")
  expect_identical(._p_cells(x), c("+0.04*", "-0***", "-0.7", "+1e-4***"))
})

test_that("Bypass operator matching when all console P bounds are strict upper limits", {
  withr::local_options(cli.num_colors = 1L)
  x <- c("<0.05", "<0.01", "<0.001", "<0")
  expect_identical(._p_cells(x), c("<0.05*", "<0.01**", "<0.001***", "<0"))
})

test_that("Restrict the exact one check to probability columns containing unit powers", {
  withr::local_options(cli.num_colors = 1L)
  x <- c("0.4", "0.04", "5e-4", "0.01", NA_character_)
  expect_identical(._p_cells(x), c("0.4", "0.04*", "5e-4***", "0.01*", "NA"))
})
