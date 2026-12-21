with_size_objects <- function(objects, code) {
  object_names <- paste0(".check_size_test_", names(objects))
  stopifnot(!any(vapply(object_names, exists, logical(1),
                       envir = .GlobalEnv, inherits = FALSE)))
  list2env(stats::setNames(objects, object_names), envir = .GlobalEnv)
  on.exit(rm(list = object_names, envir = .GlobalEnv), add = TRUE)
  code(object_names)
}

test_that("size inspection rejects dimensional patterns before reading bindings", {
  envir <- new.env(parent = emptyenv())
  reads <- 0L
  makeActiveBinding("x", function() { reads <<- reads + 1L; raw(16) }, envir)
  expect_error(check_size(pattern = matrix("x"), envir = envir), "pattern")
  expect_identical(reads, 0L)
})

test_that("check_size renders lightweight bars without changing sizes", {
  with_size_objects(list(small = raw(16), large = raw(64)), function(nms) {
    result <- check_size(nms)
    data <- result[["_data"]]
    expect_identical(data[["Object"]], c("**TOTAL**", nms[[2]], nms[[1]]))
    sizes <- vapply(list(raw(64), raw(16)), function(x) {
      as.numeric(utils::object.size(x)) / 1024^2
    }, numeric(1))
    expect_equal(data[["Size"]], c(sum(sizes), sizes))
    html <- gt::as_raw_html(result)
    expect_match(html, "background-color:#4CAF50", fixed = TRUE)
    expect_false(grepl("<svg", html, fixed = TRUE))
  })
})

test_that("check_size renders zero-sized objects with finite bar widths", {
  with_size_objects(list(zero = NULL), function(nms) {
    result <- check_size(nms)
    expect_equal(result[["_data"]][["Size"]], c(0, 0))
    html <- gt::as_raw_html(result)
    expect_match(html, "width:0.0000%", fixed = TRUE)
    expect_false(grepl("NaN%|Inf%", html))
  })
})

test_that("check_size validates selectors before scanning objects", {
  with_size_objects(list(a = 1), function(nms) {
    for (bad in list(TRUE, list(nms), 0, -1, 1.9, NA_real_, Inf, 1e9,
                     NA_character_, "", matrix(1), structure(1, class = "index"))) {
      expect_error(check_size(bad), "Object names|indices")
    }
    for (bad in list(NA_character_, c("a", "b"), TRUE, character())) {
      expect_error(check_size(pattern = bad), "pattern")
    }
    expect_error(check_size(pattern = "["), "pattern")
  })
})

test_that("check_size does not expand unmatched or empty selections", {
  with_size_objects(list(a = 1), function(nms) {
    for (selected in list(character(), integer())) {
      invisible(capture.output(result <- check_size(selected)))
      data <- if (inherits(result, "gt_tbl")) result[["_data"]] else result
      expect_equal(nrow(data), 0L)
    }
    invisible(capture.output(result <- check_size(pattern = "^no_size_match$")))
    data <- if (inherits(result, "gt_tbl")) result[["_data"]] else result
    expect_equal(nrow(data), 0L)
  })
})

test_that("check_size deduplicates names and never inherits objects", {
  with_size_objects(list(a = raw(16)), function(nms) {
    index <- match(nms, ls(envir = .GlobalEnv, all.names = TRUE))
    result <- check_size(nms, index, nms)
    expect_identical(result[["_data"]][["Object"]], c("**TOTAL**", nms))
    expect_equal(result[["_data"]][["Size"]][[1]],
                 as.numeric(utils::object.size(raw(16))) / 1024^2)
    expect_warning(result <- check_size(nms, "mean"), "not found.*mean")
    expect_identical(result[["_data"]][["Object"]], c("**TOTAL**", nms))
  })
})

test_that("check_size returns a renderable empty gt table for no matches", {
  out <- capture.output(result <- check_size(pattern = "^no_size_match$"))
  expect_identical(cli::ansi_strip(out), "# No objects selected in `envir`.")
  expect_s3_class(result, "gt_tbl")
  expect_named(result[["_data"]], c("Object", "Class", "Size", "Size_fmt", "Size_bar"))
  expect_equal(nrow(result[["_data"]]), 0L)
  expect_match(result[["_heading"]][["subtitle"]], "Total objects: 0", fixed = TRUE)
  expect_no_error(gt::as_raw_html(result))
})

test_that("check_size reports read failures without losing readable objects", {
  with_size_objects(list(ok = raw(16), bad = 1), function(nms) {
    rm(list = nms[[2]], envir = .GlobalEnv)
    makeActiveBinding(nms[[2]], function(value) stop("unreadable fixture"), .GlobalEnv)
    expect_warning(result <- check_size(nms), "Could not inspect.*bad")
    expect_identical(result[["_data"]][["Object"]], c("**TOTAL**", nms[[1]]))
    invisible(capture.output(expect_warning(empty <- check_size(nms[[2]]),
                                           "Could not inspect.*bad")))
    expect_s3_class(empty, "gt_tbl")
    expect_equal(nrow(empty[["_data"]]), 0L)
    expect_match(empty[["_heading"]][["subtitle"]], "Total objects: 0", fixed = TRUE)
  })
})

test_that("check_size handles a truly empty global environment", {
  fn_file <- tempfile(fileext = ".rds")
  script <- tempfile(fileext = ".R")
  on.exit(unlink(c(fn_file, script)), add = TRUE)
  saveRDS(check_size, fn_file)
  package_path <- getNamespaceInfo("UtilsR", "path")
  writeLines(c("local({", "args <- commandArgs(trailingOnly = TRUE)",
               "if (file.exists(file.path(args[[2L]], 'R', 'check_size.R'))) {",
               "  pkgload::load_all(args[[2L]], quiet = TRUE, helpers = FALSE)",
               "} else { loadNamespace('UtilsR', lib.loc = dirname(args[[2L]])) }",
               "f <- readRDS(args[[1L]])",
               "stopifnot(length(ls(envir = .GlobalEnv, all.names = TRUE)) == 0L)",
               "out <- f()", "stopifnot(inherits(out, 'gt_tbl'))",
               "stopifnot(nrow(out[['_data']]) == 0L)",
               "invisible(gt::as_raw_html(out))", "})"), script)
  rscript <- file.path(R.home("bin"), if (.Platform[["OS.type"]] == "windows") "Rscript.exe" else "Rscript")
  output <- system2(rscript, c("--vanilla", shQuote(script), shQuote(fn_file), shQuote(package_path)),
                    stdout = TRUE, stderr = TRUE)
  expect_null(attr(output, "status"), info = paste(output, collapse = "\n"))
})

test_that("check_size reads an active binding once for both size and class", {
  with_size_objects(list(active = 1), function(nms) {
    rm(list = nms, envir = .GlobalEnv)
    reads <- 0L
    makeActiveBinding(nms, function(value) {
      reads <<- reads + 1L
      if (reads == 1L) rep(1, 100) else "changed"
    }, .GlobalEnv)
    result <- check_size(nms)[["_data"]]
    expect_identical(reads, 1L)
    expect_identical(result[["Class"]], c("Summary", "numeric"))
    expect_equal(result[["Size"]][[2]],
                 as.numeric(utils::object.size(rep(1, 100))) / 1024^2)
  })
})

test_that("check_size inspects promised objects without reevaluating them", {
  with_size_objects(list(lazy = 1), function(nms) {
    counter <- new.env(parent = emptyenv())
    counter[["evaluations"]] <- 0L
    delayedAssign(nms, { counter[["evaluations"]] <- counter[["evaluations"]] + 1L; raw(16) },
                  eval.env = environment(), assign.env = .GlobalEnv)
    result <- check_size(nms)[["_data"]]
    expect_identical(counter[["evaluations"]], 1L)
    expect_identical(result[["Class"]], c("Summary", "raw"))
  })
})

test_that("check_size distinguishes bytes from zero and uses consistent units", {
  with_size_objects(list(zero = NULL, tiny = integer(), kilo = raw(2000),
                         mega = raw(1024^2)), function(nms) {
    result <- check_size(nms)
    data <- result[["_data"]]
    labels <- stats::setNames(data[["Size_fmt"]], data[["Object"]])
    expect_identical(labels[[nms[[1]]]], "0 B")
    expect_identical(labels[[nms[[2]]]],
                     sprintf("%.0f B", as.numeric(utils::object.size(integer()))))
    expect_match(labels[[nms[[3]]]], " KB$", fixed = FALSE)
    expect_match(labels[[nms[[4]]]], " MB$", fixed = FALSE)
    expect_match(result[["_heading"]][["subtitle"]], labels[["**TOTAL**"]], fixed = TRUE)
  })
})

test_that("check_size moves to the next unit when a label would round up to 1024", {
  bytes <- list(kb_edge = 1048570, mb_rounds = 1048571, gb_rounds = 1073737000)
  local_mocked_bindings(object.size = function(x) x, .package = "utils")
  with_size_objects(bytes, function(nms) {
    data <- check_size(nms)[["_data"]]
    labels <- stats::setNames(data[["Size_fmt"]], data[["Object"]])
    expect_identical(unname(labels[nms]), c("1023.99 KB", "1.00 MB", "1.00 GB"))
  })
})

test_that("check_size applies its numeric gradient to the visible size cells", {
  with_size_objects(list(small = raw(16), large = raw(2000)), function(nms) {
    html <- gt::as_raw_html(check_size(nms))
    cells <- grep('headers="Size_fmt"', strsplit(html, "\n", fixed = TRUE)[[1]], value = TRUE)
    expect_length(cells, 3L)
    expect_match(cells[[2]], "background-color: #FF0000", fixed = TRUE)
    expect_match(cells[[3]], "background-color: #FFFFFF", fixed = TRUE)
  })
})

test_that("check_size respects later gt formatting without parsing display text", {
  with_size_objects(list(small = raw(1024), large = raw(2048)), function(nms) {
    result <- check_size(nms)
    formatters <- list(
      function(x) gt::fmt_number(x, columns = "Size_bar", decimals = 2),
      function(x) gt::fmt_number(x, columns = "Size_bar", decimals = 4, locale = "de"),
      function(x) gt::fmt_scientific(x, columns = "Size_bar")
    )
    for (formatter in formatters) {
      formatted <- formatter(result)
      expect_no_warning(html <- gt::as_raw_html(formatted))
      expect_false(grepl("background-color:#4CAF50", html, fixed = TRUE))
      expect_identical(formatted[["_data"]], result[["_data"]])
    }
  })
})

test_that("check_size keeps HTML bars out of other output formats", {
  with_size_objects(list(kilo = raw(1024)), function(nms) {
    result <- check_size(nms)
    for (render in list(gt::as_latex, gt::as_rtf, gt::as_word)) {
      output <- as.character(render(result))
      expect_false(any(grepl("background-color:#4CAF50", output, fixed = TRUE)))
      expect_true(any(grepl(result[["_data"]][["Size_fmt"]][[2L]], output, fixed = TRUE)))
    }
  })
})

test_that("check_size distinguishes a TOTAL-named object from the summary", {
  with_size_objects(list(other = raw(1024)), function(nms) {
    reserved <- "**TOTAL**"
    stopifnot(!exists(reserved, envir = .GlobalEnv, inherits = FALSE))
    assign(reserved, raw(32), envir = .GlobalEnv)
    on.exit(rm(list = reserved, envir = .GlobalEnv), add = TRUE)
    result <- check_size(c(reserved, nms))
    expect_identical(result[["_data"]][["Object"]], c(reserved, nms, reserved))
    expect_match(result[["_heading"]][["subtitle"]], "Total objects: 2", fixed = TRUE)
    styles <- result[["_styles"]]
    object_rows <- styles[["rownum"]][styles[["colname"]] == "Object" &
                                       !is.na(styles[["rownum"]])]
    expect_identical(object_rows, 1L)
    html <- gt::as_raw_html(result)
    cells <- grep('headers="Size_fmt"', strsplit(html, "\n", fixed = TRUE)[[1]], value = TRUE)
    expect_length(cells, 3L)
    expect_match(cells[[3L]], "background-color: #FFFFFF", fixed = TRUE)
  })
})

test_that("check_size renders the summary label without literal asterisks", {
  with_size_objects(list(other = raw(1024)), function(nms) {
    reserved <- "**TOTAL**"
    stopifnot(!exists(reserved, envir = .GlobalEnv, inherits = FALSE))
    assign(reserved, raw(32), envir = .GlobalEnv)
    on.exit(rm(list = reserved, envir = .GlobalEnv), add = TRUE)
    result <- check_size(c(reserved, nms))
    expect_identical(result[["_data"]][["Object"]][[1L]], reserved)
    cells <- grep('headers="Object"', strsplit(gt::as_raw_html(result), "\n", fixed = TRUE)[[1]],
                  value = TRUE)
    expect_length(cells, 3L)
    expect_match(cells[[1L]], "<strong[^>]*>TOTAL</strong>")
    expect_false(grepl(reserved, cells[[1L]], fixed = TRUE))
    expect_match(cells[[3L]], reserved, fixed = TRUE)
  })
})

test_that("check_size lists equally sized objects alphabetically for every selector", {
  with_size_objects(list(z = raw(8), a = raw(8), big = raw(64)), function(nms) {
    expected <- c("**TOTAL**", nms[[3L]], nms[[2L]], nms[[1L]])
    expect_identical(check_size(nms)[["_data"]][["Object"]], expected)
    indices <- match(nms, ls(envir = .GlobalEnv, all.names = TRUE))
    expect_identical(check_size(indices)[["_data"]][["Object"]], expected)
    expect_identical(check_size(pattern = "^\\.check_size_test_(z|a|big)$")[["_data"]][["Object"]],
                     expected)
  })
})

test_that("check_size notes the limits of its size estimates", {
  with_size_objects(list(a = raw(16)), function(nms) {
    html <- gt::as_raw_html(check_size(nms))
    expect_match(html, "object.size() estimates", fixed = TRUE)
    expect_match(html, "shared storage", fixed = TRUE)
  })
})

test_that("check_size enumerates global names only when selection needs them", {
  with_size_objects(list(a = raw(16), b = raw(64)), function(nms) {
    enumerations <- 0L
    lookup <- new.env(parent = environment(check_size))
    lookup[["ls"]] <- function(...) {
      enumerations <<- enumerations + 1L
      base::ls(...)
    }
    inspect <- check_size
    environment(inspect) <- lookup
    result <- inspect(nms, nms[[1L]])
    expect_identical(enumerations, 0L)
    expect_identical(result[["_data"]][["Object"]], c("**TOTAL**", rev(nms)))
    indices <- match(nms, ls(envir = .GlobalEnv, all.names = TRUE))
    mixed <- inspect(nms, indices, indices)
    expect_identical(enumerations, 1L)
    expect_identical(mixed[["_data"]], result[["_data"]])
    expect_warning(patterned <- inspect(stop("pattern must take precedence"),
                                        pattern = "^\\.check_size_test_[ab]$"),
                   "`pattern` takes precedence")
    expect_identical(patterned[["_data"]], result[["_data"]])
  })
})

test_that("check_size scales object bars independently of the total", {
  with_size_objects(list(small = raw(1024), large = raw(2048)), function(nms) {
    result <- check_size(nms)
    sizes <- result[["_data"]][["Size"]]
    html <- gt::as_raw_html(result)
    tokens <- regmatches(html, gregexpr("background-color:#4CAF50;width:[0-9.]+%", html))[[1L]]
    widths <- as.numeric(sub(".*width:([0-9.]+)%", "\\1", tokens))
    expect_equal(widths, c(100, 100, 100 * sizes[[3L]] / sizes[[2L]]),
                 tolerance = 0.0001)
    expect_true(all(widths <= 100))
  })
})

test_that("check_size sorts pattern matches without sorting every global name", {
  values <- stats::setNames(rep(list(raw(16)), 5L), c("z", "a", "A", "\u00e9", "\u4e2d"))
  with_size_objects(values, function(nms) {
    sort_requests <- logical()
    lookup <- new.env(parent = environment(check_size))
    lookup[["ls"]] <- function(..., sorted = TRUE) {
      sort_requests <<- c(sort_requests, sorted)
      base::ls(..., sorted = sorted)
    }
    inspect <- check_size
    environment(inspect) <- lookup
    expected <- ls(envir = .GlobalEnv, all.names = TRUE)
    expected <- expected[expected %in% nms]
    result <- inspect(pattern = "^\\.check_size_test_")
    expect_identical(sort_requests, FALSE)
    expect_identical(result[["_data"]][["Object"]], c("**TOTAL**", expected))
  })
})

test_that("check_size uses neutral size colors when every estimate is zero", {
  with_size_objects(list(a = NULL, b = NULL), function(nms) {
    result <- check_size(nms)
    expect_identical(result[["_data"]][["Size"]], c(0, 0, 0))
    html <- gt::as_raw_html(result)
    cells <- grep('headers="Size_fmt"', strsplit(html, "\n", fixed = TRUE)[[1]], value = TRUE)
    expect_length(cells, 3L)
    expect_match(cells[[2L]], "background-color: #FFFFFF", fixed = TRUE)
    expect_match(cells[[3L]], "background-color: #FFFFFF", fixed = TRUE)
  })
})

test_that("check_size warns when a top-level numeric variable is used as indices", {
  with_size_objects(list(a = raw(16), idx = 1), function(nms) {
    # Index the fixture itself so the test never reads unrelated global objects.
    fixture_index <- match(nms[[1L]], ls(envir = .GlobalEnv, all.names = TRUE))
    assign(nms[[2L]], fixture_index, envir = .GlobalEnv)
    top_level <- as.call(list(check_size, as.symbol(nms[[2L]])))
    expect_warning(result <- eval(top_level, .GlobalEnv),
                   "used as object indices.*quote its name")
    expect_identical(result[["_data"]][["Object"]], c("**TOTAL**", nms[[1L]]))
    indices <- match(nms, ls(envir = .GlobalEnv, all.names = TRUE))
    expect_no_warning(check_size(indices))
    expect_no_warning(eval(as.call(list(check_size, fixture_index)), .GlobalEnv))
    expect_no_warning(eval(as.call(list(check_size, nms[[1L]])), .GlobalEnv))
  })
})

test_that("check_size inspects only the supplied environment", {
  env <- list2env(list(small = raw(16), large = raw(64)))
  object_column <- function(x) x[["_data"]][["Object"]]
  expect_identical(object_column(check_size(envir = env)), c("**TOTAL**", "large", "small"))
  expect_identical(object_column(check_size(2L, envir = env)), c("**TOTAL**", "small"))
  expect_identical(object_column(check_size(pattern = "^l", envir = env)),
                   c("**TOTAL**", "large"))
  expect_warning(result <- check_size("small", "mean", envir = env), "not found.*mean")
  expect_identical(object_column(result), c("**TOTAL**", "small"))
  expect_error(check_size(envir = list(small = 1)), "`envir` must be an environment")
  local({
    n <- 1
    expect_warning(check_size(n, envir = environment()), "`n` was used as object indices")
  })
})

test_that("check_size counts shared storage once with the lobstr method", {
  skip_if_not_installed("lobstr")
  x <- rnorm(1e4)
  # Enclose `f` outside the test frame so later test objects do not change its size.
  f <- function() big
  environment(f) <- list2env(list(big = x), parent = globalenv())
  env <- list2env(list(x = x, y = list(x, x), f = f, s = 1:1e6))
  result <- check_size(envir = env, method = "lobstr")
  data <- result[["_data"]]
  sizes <- vapply(data[["Object"]][-1L], function(nm) {
    as.numeric(lobstr::obj_size(get(nm, envir = env), env = env))
  }, numeric(1))
  expect_equal(data[["Size"]][-1L], unname(sizes) / 1024^2)
  combined <- as.numeric(lobstr::obj_size(env$x, env$y, env$f, env$s, env = env))
  expect_equal(data[["Size"]][[1L]], combined / 1024^2)
  expect_lt(data[["Size"]][[1L]], sum(data[["Size"]][-1L]))
  expect_identical(data[["Size_fmt"]][data[["Object"]] == "s"], "680 B")
  expect_match(gt::as_raw_html(result), "lobstr::obj_size() estimates", fixed = TRUE)
  expect_error(check_size(envir = env, method = "bad"), "should be one of")
})

test_that("check_size warns when pattern overrides selected names", {
  env <- list2env(list(a = raw(8), b = raw(8)))
  expect_warning(result <- check_size("a", pattern = "^b$", envir = env),
                 "`pattern` takes precedence")
  expect_identical(result[["_data"]][["Object"]], c("**TOTAL**", "b"))
  expect_no_warning(check_size(pattern = "^b$", envir = env))
})

test_that("check_size shades sizes on a log scale", {
  env <- list2env(list(big = raw(1e7), m1 = raw(1e6), k100 = raw(1e5), k10 = raw(1e4)))
  result <- check_size(envir = env)
  expect_identical(result[["_data"]][["Object"]][-1L], c("big", "m1", "k100", "k10"))
  cells <- grep('headers="Size_fmt"', strsplit(gt::as_raw_html(result), "\n", fixed = TRUE)[[1]],
                value = TRUE)[-1L]
  colors <- sub('.*background-color: (#[0-9A-Fa-f]{6}).*', "\\1", cells)
  green <- strtoi(substr(colors, 4L, 5L), 16L)
  expect_identical(colors[c(1L, 4L)], c("#FF0000", "#FFFFFF"))
  expect_true(all(diff(green) > 0))
  # A linear scale leaves 1 MB and 100 KB almost white next to 10 MB.
  expect_lt(green[[2L]], 200)
  expect_lt(green[[3L]], 230)
})

test_that("check_size colors a single or equally sized object as the largest", {
  size_colors <- function(result) {
    html <- gt::as_raw_html(result)
    cells <- grep('headers="Size_fmt"', strsplit(html, "\n", fixed = TRUE)[[1]], value = TRUE)
    sub('.*background-color: (#[0-9A-Fa-f]{6}).*', "\\1", cells[-1L])
  }
  expect_identical(size_colors(check_size(envir = list2env(list(a = raw(100))))), "#FF0000")
  expect_identical(size_colors(check_size(envir = list2env(list(a = raw(100), b = raw(100))))),
                   c("#FF0000", "#FF0000"))
})

test_that("check_size reports each read failure cause without reading again", {
  with_size_objects(list(ok = raw(16), bad_a = 1, bad_b = 1), function(nms) {
    rm(list = nms[2:3], envir = .GlobalEnv)
    read_counts <- integer(2L)
    makeActiveBinding(nms[[2L]], function(value) {
      read_counts[[1L]] <<- read_counts[[1L]] + 1L
      stop("missing backing file")
    }, .GlobalEnv)
    makeActiveBinding(nms[[3L]], function(value) {
      read_counts[[2L]] <<- read_counts[[2L]] + 1L
      stop("access denied")
    }, .GlobalEnv)
    warnings <- character()
    result <- withCallingHandlers(check_size(nms), warning = function(w) {
      warnings <<- c(warnings, conditionMessage(w))
      invokeRestart("muffleWarning")
    })
    expect_length(warnings, 1L)
    expect_match(warnings[[1L]], "Could not inspect.*bad_a.*missing backing file.*bad_b.*access denied")
    expect_identical(read_counts, c(1L, 1L))
    expect_identical(result[["_data"]][["Object"]], c("**TOTAL**", nms[[1L]]))
    expect_warning(empty <- check_size(nms[[2L]]), "bad_a.*missing backing file")
    expect_equal(nrow(empty[["_data"]]), 0L)
  })
})

test_that("size selector collection avoids copying earlier arguments", {
  fn <- check_size
  e <- new.env(parent = environment(fn))
  copied <- 0L
  e$c <- function(...) {
    args <- list(...)
    if (length(args) && is.character(args[[1L]]) && all(args[[1L]] == "target"))
      copied <<- copied + length(args[[1L]])
    base::c(...)
  }
  environment(fn) <- e
  target_env <- list2env(list(target = 1:5))
  n <- 2000L
  args <- c(rep(list("target", 1L), n / 2L), list(envir = target_env))
  actual <- do.call(fn, args)
  expect_lt(copied, n)
  expect_identical(actual[["_data"]], check_size("target", envir = target_env)[["_data"]])
})

test_that("object size inspection reuses an enumerated binding inventory", {
  calls <- 0L
  measure <- check_size
  environment(measure) <- list2env(list(exists = function(...) {
    calls <<- calls + 1L
    base::exists(...)
  }), parent = environment(measure))
  bindings <- list2env(setNames(as.list(rep(1L, 30)), sprintf("sample_%02d", 1:30)))
  report <- measure(pattern = "^sample_", envir = bindings)
  expect_identical(calls, 0L)
  expect_identical(report[["_data"]]$Object[-1L], sprintf("sample_%02d", 1:30))
  expect_warning(explicit <- measure("sample_01", "unknown", envir = bindings), "not found")
  expect_identical(calls, 2L)
  expect_identical(explicit[["_data"]]$Object[-1L], "sample_01")
})

test_that("object sizes are formatted in only their chosen units", {
  local_mocked_bindings(object.size = function(x) x, .package = "utils")
  fn <- check_size
  env <- new.env(parent = environment(fn))
  env$sprintf <- function(fmt, ...) {
    if (identical(fmt, "%.2f GB")) stop("formatted sizes in an unused unit")
    base::sprintf(fmt, ...)
  }
  environment(fn) <- env
  data <- list2env(list(byte = 1, kilo = 2048, mega = 2 * 1024^2), parent = emptyenv())
  expected <- check_size(envir = data)[["_data"]]
  expect_identical(fn(envir = data)[["_data"]], expected)
})

test_that("object size reports filter and order measured objects in one slice", {
  data <- list2env(list(B = raw(128L), A = raw(128L), large = raw(512L)))
  filter <- dplyr::filter
  testthat::local_mocked_bindings(filter = function(.data, ...) {
    if (identical(names(.data), c("Object", "Class", "Size"))) stop("filtered a separate size table")
    filter(.data, ...)
  }, .package = "dplyr")
  result <- check_size(envir = data, method = "object.size")[["_data"]]
  expect_identical(result$Object, c("**TOTAL**", "large", "A", "B"))
})

test_that("single-object size reports do not measure the same value twice", {
  skip_if_not_installed("lobstr")
  e <- list2env(list(one = 1:1000), parent = emptyenv())
  measure <- lobstr::obj_size
  reads <- 0L
  local_mocked_bindings(obj_size = function(...) {
    reads <<- reads + 1L
    if (reads > 1L) stop("measured the only object twice")
    measure(...)
  }, .package = "lobstr")
  out <- check_size(envir = e, method = "lobstr")
  expect_identical(reads, 1L)
  expect_equal(out[["_data"]]$Size[1L], out[["_data"]]$Size[2L])
})

test_that("joint object sizes keep stored language inert", {
  skip_if_not_installed("lobstr")
  call <- quote(stop("stored call evaluated"))
  symbol <- quote(never_bound_symbol)
  x <- 1:10
  e <- list2env(list(call = call, symbol = symbol, x = x), parent = emptyenv())
  actual <- check_size(envir = e, method = "lobstr")[["_data"]]
  expect_identical(actual$Object[1L], "**TOTAL**")
  expect_setequal(actual$Object[-1L], c("call", "symbol", "x"))
  expect_equal(actual$Size[1L], as.numeric(lobstr::obj_size(call, symbol, x, env = e)) / 1024^2)
})

test_that("object size captions reuse the displayed total", {
  target <- list2env(list(a = 1:9, b = raw(20L)), parent = emptyenv())
  fn <- check_size
  env <- new.env(parent = environment(fn))
  sizes <- 0L
  env$sprintf <- function(fmt, ...) {
    if (length(fmt) && all(fmt == "%.0f B")) sizes <<- sizes + length(list(...)[[1L]])
    base::sprintf(fmt, ...)
  }
  environment(fn) <- env
  actual <- fn(envir = target, method = "object.size")
  expect_identical(sizes, 3L)
  expect_identical(actual[["_data"]], check_size(envir = target)[["_data"]])
})

test_that("large size selections share one binding inventory", {
  keys <- sprintf("object%04d", 1:1100)
  e <- list2env(stats::setNames(rep(list(1), length(keys)), keys), parent = emptyenv())
  fn <- check_size
  environment(fn) <- list2env(list(exists = function(...) stop("per name existence lookup")),
    parent = environment(fn))
  result <- fn(keys, envir = e)
  expect_identical(result[["_data"]][["Object"]], c("**TOTAL**", keys))
  expect_equal(result[["_data"]][["Size"]][1L], sum(result[["_data"]][["Size"]][-1L]))
})

test_that("size reports reuse names already selected from the environment listing", {
  e <- list2env(list(b = 1:4, alpha = 1:2, z = "value"), parent = emptyenv())
  fn <- check_size
  env <- new.env(parent = environment(fn))
  env[["%in%"]] <- function(x, table) {
    if (identical(substitute(table), quote(all_objects))) stop("revalidated another copy of the environment name list")
    base::"%in%"(x, table)
  }
  environment(fn) <- env
  draw <- function(f, ...) {
    tab <- NULL
    invisible(capture.output(tab <- f(..., envir = e)))
    tab[["_data"]]
  }
  expect_identical(draw(fn), draw(check_size))
  expect_identical(draw(fn, pattern = "^(alpha|z)$"), draw(check_size, pattern = "^(alpha|z)$"))
})

test_that("integer object positions use their integer bounds directly", {
  env <- list2env(list(B = 1:3, a = c(TRUE, FALSE), q = "value"), parent = emptyenv())
  fn <- check_size
  environment(fn) <- list2env(list(trunc = function(x, ...) {
    if (is.integer(x)) stop("rounded already integer object indices")
    base::trunc(x, ...)
  }), parent = environment(fn))
  result <- fn(c(1L, 3L), envir = env, method = "object.size")
  expect_identical(result[["_data"]], check_size(c(1L, 3L), envir = env, method = "object.size")[["_data"]])
  expect_error(fn(c(1L, NA_integer_), envir = env), "within the available names")
})

test_that("object size reports keep already ranked object rows", {
  e <- list2env(list(a = raw(16000L), b = raw(2000L), c = raw(10L)))
  f <- check_size
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(object_info)) && identical(substitute(i), quote(rows)) &&
        identical(i, seq_len(nrow(x)))) stop("reordered an object size frame in its existing order")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  expect_identical(f(envir = e)[["_data"]], check_size(envir = e)[["_data"]])
  e$c <- raw(50000L)
  expect_identical(f(envir = e)[["_data"]], check_size(envir = e)[["_data"]])
})

test_that("object size formatting selects labels in one vector operation", {
  e <- list2env(list(a = raw(900L), b = raw(15000L), c = raw(1.2e6)))
  f <- check_size
  environment(f) <- list2env(list(which = function(x, ...) {
    if (identical(substitute(x), quote(unit == i))) stop("selected object size display units in a loop")
    base::which(x, ...)
  }), parent = environment(f))
  expect_identical(f(envir = e)[["_data"]], check_size(envir = e)[["_data"]])
})

test_that("object size selectors check bounds without row sized masks", {
  e <- list2env(list(a = 1L, b = 1:5, c = 1:20), parent = emptyenv())
  fn <- check_size
  environment(fn) <- list2env(list("<" = function(e1, e2) {
    if (identical(substitute(e1), quote(obj))) stop("allocated a lower bound mask for size indices")
    base::"<"(e1, e2)
  }), parent = environment(fn))
  expect_identical(fn(c(2L, 1L, 3L), envir = e)[["_data"]],
    check_size(c(2L, 1L, 3L), envir = e)[["_data"]])
  expect_error(fn(c(1L, 4L), envir = e), "indices must be finite")
  expect_error(fn(c(0L, 3L), envir = e), "indices must be finite")
})

test_that("sorted unique explicit size selections skip duplicate collection", {
  e <- list2env(list(a = 1, b = 1:10, c = 1:200), parent = emptyenv())
  fn <- check_size
  environment(fn) <- list2env(list(unique = function(x, ...) {
    if (identical(substitute(x), quote(objects)) && !is.unsorted(x, strictly = TRUE))
      stop("deduplicated sorted distinct size selectors")
    base::unique(x, ...)
  }), parent = environment(fn))
  for (x in list(c("a", "b", "c"), c("c", "b", "a", "b"))) {
    expect_identical(fn(x, envir = e)[["_data"]], check_size(x, envir = e)[["_data"]])
  }
})

test_that("size inspection uses scalar bounds for large numeric selections", {
  e <- list2env(stats::setNames(as.list(seq_len(8L)), letters[1:8]), parent = emptyenv())
  fn <- check_size
  environment(fn) <- list2env(list(is.finite = function(x) {
    if (identical(substitute(x), quote(obj)) && length(x) > 1L)
      stop("allocated a finite flag for every size inspection index")
    base::is.finite(x)
  }), parent = environment(fn))
  draw <- function(f, positions) {
    invisible(utils::capture.output(x <- f(positions, envir = e)))
    x[["_data"]]
  }
  expect_identical(draw(fn, c(5, 3, 5, 1)), draw(check_size, c(5, 3, 5, 1)))
  for (bad in list(c(1, Inf), c(0L, 2L), c(1, NaN), c(1, 2.2))) {
    expect_error(draw(fn, bad), "finite integers within")
  }
})

test_that("external size selections skip reconstructing argument expressions", {
  env <- list2env(list(a = raw(13), b = raw(170)))
  f <- check_size
  environment(f) <- list2env(list(as.list = function(x, ...) {
    if (is.call(x) && identical(x[[1L]], as.name("list"))) stop("inspected unrelated size selector expressions")
    base::as.list(x, ...)
  }), parent = environment(f))
  act <- f(c("a", "b"), envir = env)
  expect_identical(act[["_data"]][["Object"]], c("**TOTAL**", "b", "a"))
})

test_that("size reports use one shared summary row position", {
  env <- list2env(list(a = raw(17), z = raw(700)))
  seen <- 0L
  f <- check_size
  environment(f) <- list2env(list(seq_len = function(length.out) {
    if (identical(substitute(length.out), quote(nrow(object_info)))) seen <<- seen + 1L
    base::seq_len(length.out)
  }), parent = environment(f))
  expect_identical(f("a", "z", envir = env)[["_data"]][["Object"]], c("**TOTAL**", "z", "a"))
  expect_identical(seen, 1L)
  expect_no_error(gt::as_raw_html(f(pattern = "^does_not_exist$", envir = env)))
})

test_that("complete size tables avoid a failure mask", {
  fn <- check_size
  environment(fn) <- list2env(list(is.na = function(x) {
    if (identical(substitute(x), quote(object_info$Size)) && !anyNA(x))
      stop("masked all readable object sizes")
    base::is.na(x)
  }), parent = environment(fn))
  data <- list2env(list(a = integer(10), b = "x"), parent = emptyenv())
  a <- fn(envir = data)
  b <- check_size(envir = data)
  expect_identical(a[["_data"]], b[["_data"]])
  expect_gt(nrow(a[["_data"]]), 0L)
})

test_that("Joint size read failures preserve individually measured rows", {
  skip_if_not_installed("lobstr")
  e <- list2env(list(a = raw(5L), b = letters), parent = emptyenv())
  size <- lobstr::obj_size
  testthat::local_mocked_bindings(obj_size = function(..., env) {
    if (...length() > 1L) stop("joint traversal unavailable")
    size(..., env = env)
  }, .package = "lobstr")
  expect_warning(tbl <- check_size("a", "b", envir = e, method = "lobstr"),
                 "Could not measure the shared total")
  expect_identical(tbl[["_data"]]$Size[1L], NA_real_)
  expect_setequal(tbl[["_data"]]$Object[-1L], c("a", "b"))
  expect_match(tbl[["_heading"]]$subtitle, "Total size: unavailable", fixed = TRUE)
})

test_that("Object size indices reuse the available-name validation", {
  e <- list2env(setNames(rep(list(1L), 128L), sprintf("item%03d", 1:128)))
  indices <- c(9:128, 2L, 17L)
  f <- check_size
  environment(f) <- list2env(list("%in%" = function(x, table) {
    if (identical(substitute(table), quote(all_objects)) && length(x) > 100L)
      stop("matched object names already checked by index")
    base::"%in%"(x, table)
  }), parent = environment(f))
  a <- f(indices, envir = e)
  b <- check_size(indices, envir = e)
  expect_identical(a[["_data"]], b[["_data"]])
  expect_warning(f(2L, "absent", envir = e), "Objects not found")
})

test_that("Equal object sizes get the same color without remapping every row", {
  n <- 64L
  e <- list2env(stats::setNames(rep(list(raw(128L)), n), paste0("entry", seq_len(n))))
  expected <- check_size(envir = e)[["_styles"]]
  palette <- scales::col_numeric
  local_mocked_bindings(col_numeric = function(...) {
    f <- palette(...)
    function(x) {
      if (length(x) == n && min(x) == max(x)) stop("shaded each equal object size")
      f(x)
    }
  }, .package = "scales")
  expect_identical(check_size(envir = e)[["_styles"]], expected)
})

test_that("Descending object sizes keep alphabetical ties without sorting twice", {
  values <- lapply(rep(seq.int(16L, 1L), each = 2L), function(size) raw(512L * size))
  target <- list2env(stats::setNames(values, sprintf("value%03d", seq_along(values))))
  f <- check_size
  environment(f) <- list2env(list(order = function(...) {
    if (identical(substitute(list(...))[[2L]], quote(sizes)))
      stop("sorted a descending size inventory")
    base::order(...)
  }), parent = environment(f))
  expect_identical(f(envir = target)[["_data"]], check_size(envir = target)[["_data"]])
  expect_identical(f(envir = target)[["_data"]]$Object[-1L], sort(ls(target)))
})

test_that("Object size inventories concatenate only compound class names", {
  e <- list2env(list(chr = "a", integer = 21L, dt = Sys.Date(), ord = ordered("b")))
  expected <- check_size(envir = e, method = "object.size")[["_data"]]
  f <- check_size
  environment(f) <- list2env(list(paste = function(..., collapse = NULL) {
    args <- list(...)
    if (identical(collapse, ", ") && length(args) == 1L && length(args[[1L]]) == 1L &&
        args[[1L]] %in% c("character", "integer", "Date")) stop("pasted a scalar object class")
    base::paste(..., collapse = collapse)
  }), parent = environment(f))
  expect_identical(f(envir = e, method = "object.size")[["_data"]], expected)
})

test_that("Equal-size inventory objects reuse their formatted size labels", {
  entries <- setNames(rep(list(raw(1200L), raw(280L)), each = 90L), paste0("item", 1:180))
  envir <- list2env(entries, parent = emptyenv())
  f <- check_size
  environment(f) <- list2env(list(sprintf = function(fmt, ...) {
    args <- as.list(substitute(list(...)))[-1L]
    if (length(fmt) %in% c(1L, 181L) && length(args) &&
        identical(args[[1L]], quote(size_mb * multiplier)) && length(list(...)[[1L]]) == 181L)
      stop("formatted each repeated inventory size")
    base::sprintf(fmt, ...)
  }), parent = environment(f))
  run <- function(fn) fn(envir = envir)[["_data"]]
  expect_identical(run(f), run(check_size))
})

test_that("Shared object aliases reuse the first measured lobstr total", {
  skip_if_not_installed("lobstr")
  value <- list(payload = rep(1.2, 10000L))
  names <- paste0("alias", seq_len(48L))
  env <- list2env(setNames(rep(list(value), 48L), names), parent = emptyenv())
  expected <- check_size(envir = env, method = "lobstr")
  native <- lobstr::obj_size
  local_mocked_bindings(obj_size = function(..., env) {
    if (...length() > 1L) stop("measured the same shared object again")
    native(..., env = env)
  }, .package = "lobstr")
  actual <- check_size(envir = env, method = "lobstr")
  expect_identical(actual[["_data"]], expected[["_data"]])
})

test_that("Object-size inventories measure identical long text vectors once", {
  v <- sprintf("object%06d", 1:1600)
  env <- list2env(list(first = v, second = v), parent = emptyenv())
  expected <- check_size(envir = env)[["_data"]]
  native <- utils::object.size
  calls <- 0L
  local_mocked_bindings(object.size = function(x) {
    if (is.character(x) && length(x) == length(v)) calls <<- calls + 1L
    native(x)
  }, .package = "utils")
  expect_identical(check_size(envir = env)[["_data"]], expected)
  expect_identical(calls, 1L)
})

test_that("Aliased list columns reuse their recursive object size traversal", {
  shared <- as.list(seq_len(1300L))
  env <- list2env(list(a = shared, b = shared), parent = emptyenv())
  original <- utils::object.size
  reads <- 0L
  local_mocked_bindings(object.size = function(x) {
    if (rlang::is_reference(x, shared)) {
      reads <<- reads + 1L
      if (reads > 1L) stop("counted the same list elements again")
    }
    original(x)
  }, .package = "utils")
  result <- check_size(envir = env)
  expect_identical(reads, 1L)
  expect_equal(result[["_data"]][["Size"]][2:3], rep(as.double(original(shared)) / 1024^2, 2L))
})

test_that("Repeated named list inventories reuse object size including the element names", {
  value <- stats::setNames(as.list(seq_len(1300L)), sprintf("member%06d", seq_len(1300L)))
  local <- list2env(list(one = value, two = value), parent = emptyenv())
  native <- utils::object.size
  visits <- 0L
  local_mocked_bindings(object.size = function(x) {
    if (rlang::is_reference(x, value)) visits <<- visits + 1L
    native(x)
  }, .package = "utils")
  result <- check_size(envir = local)[["_data"]]
  expect_identical(visits, 1L)
  expect_identical(result[["Size"]][2:3], rep(as.double(native(value)) / 1024^2, 2L))
})

test_that("Equal and zero size bars reuse their formatted HTML", {
  bindings <- list2env(stats::setNames(rep(list(1:5), 34L), paste0("size", seq_len(34L))))
  html <- NULL
  fmt <- gt::fmt
  local_mocked_bindings(fmt = function(data, ..., fns) {
    if (is.list(fns) && is.function(fns[["html"]]) &&
        any(grepl("width:110px", deparse(body(fns[["html"]])), fixed = TRUE))) {
      html <<- fns[["html"]]
    }
    fmt(data, ..., fns = fns)
  }, .package = "gt")
  invisible(check_size(envir = bindings))
  widths <- c(34, rep.int(1, 34L))
  expected <- html(widths)
  zero_widths <- c(0, NA_real_, rep.int(0, 33L))
  expected_zero <- html(zero_widths)
  expect_match(expected[[1L]], "width:100.0000%", fixed = TRUE)
  expect_match(expected_zero[[1L]], "width:0.0000%", fixed = TRUE)
  environment(html) <- list2env(list(sprintf = function(fmt, x) {
    if (length(x) > 1L) stop("formatted each equal HTML size bar")
    base::sprintf(fmt, x)
  }, rep = function(x, ...) {
    if (identical(x, 0)) stop("allocated an intermediate vector for zero HTML bars")
    base::rep(x, ...)
  }), parent = environment(html))
  expect_identical(html(widths), expected)
  expect_identical(html(zero_widths), expected_zero)
  expect_identical(html(numeric()), character())
})

test_that("Empty object selections do not start a progress traversal", {
  binding <- list2env(list(kept = 1:4))
  native <- pbapply::pblapply
  local_mocked_bindings(pblapply = function(x, ...) {
    if (!length(x)) stop("started a progress traversal for an empty object selection")
    native(x, ...)
  }, .package = "pbapply")
  result <- suppressMessages(check_size(pattern = "^absent$", envir = binding))
  expect_s3_class(result, "gt_tbl")
  expect_equal(nrow(result[["_data"]]), 0L)
})

test_that("Object sizes with distinct endpoints need no equality range scan", {
  values <- lapply(seq_len(38L), rep.int, x = 0)
  env <- list2env(stats::setNames(values, sprintf("slot%03d", seq_along(values))), parent = emptyenv())
  f <- check_size
  environment(f) <- list2env(list(min = function(..., na.rm = FALSE) {
    if (identical(substitute(list(...))[[2L]], quote(sizes)))
      stop("scanned all object sizes after identifying different endpoints")
    base::min(..., na.rm = na.rm)
  }), parent = environment(f))
  expect_identical(f(envir = env)[["_data"]], check_size(envir = env)[["_data"]])
})

test_that("Aliased plain character objects share lobstr row measurements", {

  x <- rep(c("one", "two", "another"), 420L)
  bindings <- list2env(list(a = x, b = x), parent = emptyenv())
  visits <- 0L
  native <- lobstr::obj_size
  expected <- check_size(envir = bindings, method = "lobstr")[["_data"]]
  local_mocked_bindings(obj_size = function(..., env = parent.frame()) {
    args <- list(...)
    if (length(args) == 1L && rlang::is_reference(args[[1L]], x)) visits <<- visits + 1L
    native(..., env = env)
  }, .package = "lobstr")
  expect_identical(check_size(envir = bindings, method = "lobstr")[["_data"]], expected)
  expect_identical(visits, 1L)

})

test_that("Two aliases reuse the measured shared object size", {
  skip_if_not_installed("lobstr")
  item <- list(value = rep(2, 200L))
  env <- list2env(list(x = item, y = item), parent = emptyenv())
  reference <- check_size(envir = env, method = "lobstr")[["_data"]]
  original <- lobstr::obj_size
  local_mocked_bindings(obj_size = function(..., env) {
    if (...length() > 1L) stop("performed redundant work")
    original(..., env = env)
  }, .package = "lobstr")
  expect_identical(check_size(envir = env, method = "lobstr")[["_data"]], reference)
})

test_that("Increasing object sizes bypass a descending sort probe", {
  f <- check_size
  environment(f) <- list2env(list("-" = function(e1, e2) {
    if (missing(e2) && identical(substitute(e1), quote(sizes)) && length(e1) >= 32L)
      stop("performed redundant work")
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  }), parent = environment(f))
  sizes <- lapply(seq_len(40L), function(n) numeric(n * 20L))
  env <- list2env(setNames(sizes, sprintf("t%02d", seq_along(sizes))), parent = emptyenv())
  expect_identical(f(envir = env)[["_data"]], check_size(envir = env)[["_data"]])
})

test_that("Full-width size bars reuse a single formatted result", {
  env <- list2env(stats::setNames(rep(list(1:5), 36L), sprintf("obj%02d", 1:36)))
  bar <- NULL
  format <- gt::fmt
  local_mocked_bindings(fmt = function(data, ..., fns) {
    if (is.list(fns) && is.function(fns[["html"]]) &&
        any(grepl("width:110px", deparse(body(fns[["html"]])), fixed = TRUE))) bar <<- fns[["html"]]
    format(data, ..., fns = fns)
  }, .package = "gt")
  invisible(check_size(envir = env))
  sizes <- c(36, rep.int(1, 36L))
  expected <- bar(sizes)
  environment(bar) <- list2env(list(pmin = function(...) stop("performed redundant work")),
                              parent = environment(bar))
  expect_identical(bar(sizes), expected)
})

test_that("Aliased active bindings report the final shared object size", {

  skip_if_not_installed("lobstr")
  payload <- new.env(parent = emptyenv())
  payload$data <- numeric(20000L)
  env <- new.env(parent = emptyenv())
  for (i in seq_len(31L)) makeActiveBinding(sprintf("many%02d", i), function() payload, env)
  makeActiveBinding("mutating", function() {
    payload$data <- numeric()
    payload
  }, env)
  info <- check_size(envir = env, method = "lobstr")[["_data"]]
  expect_identical(info$Size[[1L]], as.numeric(lobstr::obj_size(payload, env = env)) / 1024^2)
  expect_gt(info$Size[[2L]], info$Size[[1L]])
})

test_that("Select object names directly with validated numeric indices", {
  f <- check_size
  environment(f) <- list2env(list("as.integer" = function(x, ...) {
    if (identical(substitute(x), quote(obj))) stop("performed redundant work")
    base::"as.integer"(x, ...)
  }), parent = environment(f))
  env <- list2env(list(a = 1:3, b = "hi", c = pi), parent = emptyenv())
  expect_identical(f(c(3, 1, 3), envir = env)[["_data"]], check_size(c(3, 1, 3), envir = env)[["_data"]])
  expect_identical(f(1:2, envir = env)[["_data"]]$Object, check_size(c("a", "b"), envir = env)[["_data"]]$Object)
})

test_that("Reuse a single vector of requested object names", {
  f <- check_size
  environment(f) <- list2env(list("unlist" = function(x, ...) {
    if (identical(substitute(x), quote(selections)) && is.null(attributes(x[[1L]]))) stop("performed redundant work")
    base::"unlist"(x, ...)
  }), parent = environment(f))
  env <- list2env(list(a = 1:3, b = "hi", c = pi), parent = emptyenv())
  expect_identical(f(c("b", "a"), envir = env)[["_data"]], check_size(c("b", "a"), envir = env)[["_data"]])
  expect_identical(f(c(named = "a"), envir = env)[["_data"]], check_size("a", envir = env)[["_data"]])
})

test_that("Bypass sorting of singleton size inventories", {
  f <- check_size
  environment(f) <- list2env(list("sort" = function(x, ...) {
    if (identical(substitute(x), quote(objects))) stop("performed redundant work")
    base::"sort"(x, ...)
  }), parent = environment(f))
  env <- list2env(list(a = 1:3, b = "hi", c = pi), parent = emptyenv())
  expect_identical(f(pattern = "^c$", envir = env)[["_data"]], check_size(pattern = "^c$", envir = env)[["_data"]])
})

test_that("Validate selected size bindings without inverting the full match vector", {
  f <- check_size
  environment(f) <- list2env(list("!" = function(x, ...) {
    if (identical(substitute(x), quote(found))) stop("performed redundant work")
    base::"!"(x, ...)
  }), parent = environment(f))
  env <- list2env(list(a = 1:3, b = "hi", c = pi), parent = emptyenv())
  expect_identical(f(c("a", "b", "c"), envir = env)[["_data"]], check_size(c("a", "b", "c"), envir = env)[["_data"]])
})

test_that("Recognize plain object size aliases without an attribute name search", {
  f <- check_size
  environment(f) <- list2env(list("%in%" = function(x, ...) {
    if (identical(substitute(x), quote(names(attributes(obj))))) stop("performed redundant work")
    base::"%in%"(x, ...)
  }), parent = environment(f))
  x <- rep.int("long", 2048L)
  env <- list2env(list(a = x, b = x), parent = emptyenv())
  expect_identical(f(envir = env)[["_data"]], check_size(envir = env)[["_data"]])
})

test_that("Compute only the requested shared object total", {
  f <- check_size
  environment(f) <- list2env(list("sum" = function(x, ...) {
    if (identical(substitute(x), quote(object_info$Size))) stop("performed redundant work")
    base::"sum"(x, ...)
  }), parent = environment(f))
  skip_if_not_installed("lobstr")
  env <- list2env(list(a = 1:3, b = "hi", c = pi), parent = emptyenv())
  expect_identical(f(method = "lobstr", envir = env)[["_data"]], check_size(method = "lobstr", envir = env)[["_data"]])
})

test_that("Inspect shared object aliases without copying the middle list", {
  f <- check_size
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(values)) && identical(substitute(i), quote(seq.int(2L, last - 1L)))) stop("performed redundant work")
    base::"["(x, i, ...)
  }), parent = environment(f))
  skip_if_not_installed("lobstr")
  x <- numeric(100L)
  env <- list2env(list(a = x, b = x, c = x, d = x), parent = emptyenv())
  expect_identical(f(method = "lobstr", envir = env)[["_data"]], check_size(method = "lobstr", envir = env)[["_data"]])
})

test_that("Probe repeated object sizes before looking up run support", {
  f <- check_size
  environment(f) <- list2env(list("getNamespaceExports" = function(x, ...) {
    if (identical(substitute(x), quote("vctrs"))) stop("performed redundant work")
    base::"getNamespaceExports"(x, ...)
  }), parent = environment(f))
  entries <- lapply(seq_len(135L), function(i) numeric(20L * i))
  env <- list2env(stats::setNames(entries, sprintf("a%03d", seq_along(entries))))
  expect_identical(f(envir = env)[["_data"]], check_size(envir = env)[["_data"]])
})

test_that("Check object selection names without inverting a character mask", {
  f <- check_size
  environment(f) <- list2env(list("!" = function(x) {
    if (identical(substitute(x), quote(nzchar(obj)))) stop("performed redundant work")
    base::"!"(x)
  }), parent = environment(f))
  env <- list2env(list(a = 1:3, b = "hi", c = pi), parent = emptyenv())
  expect_identical(f(c("a", "b", "c"), envir = env)[["_data"]], check_size(c("a", "b", "c"), envir = env)[["_data"]])
})

test_that("Retain the complete environment inventory for consecutive indices", {
  f <- check_size
  environment(f) <- list2env(list("[" = function(x, i, ...) {
    if (identical(substitute(x), quote(all_objects)) && !missing(i) && identical(substitute(i), quote(obj))) stop("performed redundant work")
    if (missing(i)) base::"["(x, , ...) else base::"["(x, i, ...)
  }), parent = environment(f))
  env <- list2env(list(a = 1:3, b = "hi", c = pi), parent = emptyenv())
  expect_identical(f(1:3, envir = env)[["_data"]], check_size(1:3, envir = env)[["_data"]])
})

test_that("Avoid sorting already ordered distinct size selections", {
  f <- check_size
  environment(f) <- list2env(list("sort" = function(x, ...) {
    if (identical(substitute(x), quote(unique(objects))) || identical(substitute(x), quote(objects))) stop("performed redundant work")
    base::"sort"(x, ...)
  }), parent = environment(f))
  env <- list2env(list(a = 1:3, b = "hi", c = pi), parent = emptyenv())
  expect_identical(f(c("a", "a", "b", "c"), envir = env)[["_data"]], check_size(c("a", "a", "b", "c"), envir = env)[["_data"]])
})

test_that("Read repeated size labels at cumulative run boundaries", {
  f <- check_size
  environment(f) <- list2env(list("-" = function(e1, e2) {
    if (identical(substitute(e1), quote(cumsum(sizes)))) stop("performed redundant work")
    if (missing(e2)) base::"-"(e1) else base::"-"(e1, e2)
  }), parent = environment(f))
  entries <- stats::setNames(rep(list(1:5), 140), sprintf("obj%03d", 1:140))
  env <- list2env(entries, parent = emptyenv())
  expect_identical(f(envir = env)[["_data"]], check_size(envir = env)[["_data"]])
})

test_that("Keep unnamed shared size inputs out of name removal", {
  f <- check_size
  environment(f) <- list2env(list("unname" = function(x, ...) {
    if (identical(substitute(x), quote(lapply(readable, `[[`, "value")))) stop("performed redundant work")
    base::"unname"(x, ...)
  }), parent = environment(f))
  skip_if_not_installed("lobstr")
  env <- list2env(list(a = 1:3, b = "hi", c = pi), parent = emptyenv())
  expect_identical(f(method = "lobstr", envir = env)[["_data"]], check_size(method = "lobstr", envir = env)[["_data"]])
})

test_that("Use the existing order for two descending object sizes", {
  f <- check_size
  environment(f) <- list2env(list("order" = function(x, ...) {
    if (identical(substitute(x), quote(sizes))) stop("performed redundant work")
    base::"order"(x, ...)
  }), parent = environment(f))
  env <- list2env(list(a = numeric(250), b = 1L), parent = emptyenv())
  expect_identical(f(envir = env)[["_data"]], check_size(envir = env)[["_data"]])
})
