# Run `set_wd()` in a sandbox and return its printed output with ANSI styling
# removed, restoring the working directory before returning. The notice wraps
# at the console width, so its lines are joined with single spaces.
capture_set_wd <- function(...) {
  old <- getwd()
  on.exit(setwd(old), add = TRUE)
  out <- cli::ansi_strip(paste(cli::cli_fmt(set_wd(...)), collapse = " "))
  gsub("\\s+", " ", out)
}

test_that("working-directory flags fail before creating or entering a directory", {
  old <- getwd()
  on.exit(setwd(old), add = TRUE)
  bad <- list(NULL, logical(), NA, c(TRUE, FALSE), matrix(TRUE), 1, "TRUE", list(TRUE))
  for (arg in c("create", "verbose")) for (value in bad) {
    path <- tempfile("invalid_set_wd_")
    args <- list(path = path)
    args[arg] <- list(value)
    error <- tryCatch(do.call(set_wd, args), error = identity)
    expect_s3_class(error, "error")
    if (inherits(error, "error")) expect_match(conditionMessage(error), arg)
    expect_identical(getwd(), old)
    expect_false(dir.exists(path))
    setwd(old)
    unlink(path, recursive = TRUE)
  }
})

test_that("set_wd reports a freshly created directory as empty", {
  target <- tempfile("set_wd_new_")
  on.exit(unlink(target, recursive = TRUE), add = TRUE)

  out <- capture_set_wd(target)

  expect_match(out, "[empty, new directory]", fixed = TRUE)
  expect_false(grepl("existing directory", out, fixed = TRUE))
})

test_that("set_wd reports file count and total size for an existing directory", {
  target <- tempfile("set_wd_old_")
  dir.create(file.path(target, "sub"), recursive = TRUE)
  on.exit(unlink(target, recursive = TRUE), add = TRUE)
  writeBin(raw(2048), file.path(target, "a.txt"))
  writeBin(raw(2048), file.path(target, "sub", "b.txt"))

  out <- capture_set_wd(target)

  expect_match(out, "[2 files, 4.00 KB, existing directory]", fixed = TRUE)
})

test_that("set_wd counts a single file without pluralising", {
  target <- tempfile("set_wd_one_")
  dir.create(target)
  on.exit(unlink(target, recursive = TRUE), add = TRUE)
  writeBin(raw(512), file.path(target, "a.txt"))

  out <- capture_set_wd(target)

  expect_match(out, "[1 file, 512 B, existing directory]", fixed = TRUE)
})

test_that("set_wd reports an existing but empty directory as empty", {
  target <- tempfile("set_wd_bare_")
  dir.create(target)
  on.exit(unlink(target, recursive = TRUE), add = TRUE)

  out <- capture_set_wd(target)

  expect_match(out, "[empty, existing directory]", fixed = TRUE)
})

test_that("set_wd rejects dimensional paths without creating directories", {
  target <- tempfile("set_wd_matrix_")
  old <- getwd()
  on.exit({ setwd(old); unlink(target, recursive = TRUE) }, add = TRUE)
  expect_error(set_wd(matrix(target), verbose = FALSE), "path")
  expect_identical(getwd(), old)
  expect_false(dir.exists(target))
})

test_that("set_wd stays silent and returns the previous directory", {
  target <- tempfile("set_wd_quiet_")
  old <- getwd()
  on.exit({
    setwd(old)
    unlink(target, recursive = TRUE)
  }, add = TRUE)

  expect_silent(previous <- set_wd(target, verbose = FALSE))
  expect_identical(previous, old)
})

test_that("directory creation races report actual existing contents", {
  root <- withr::local_tempdir()
  withr::local_dir(root)
  fn <- set_wd
  env <- new.env(parent = environment(fn))
  env$dir.create <- function(path, ...) {
    base::dir.create(path, ...)
    writeBin(as.raw(1:4), file.path(path, "earlier.bin"))
    FALSE
  }
  note <- NULL
  env$.cat_message <- function(message, ...) note <<- cli::ansi_strip(message)
  environment(fn) <- env
  previous <- fn("results")
  expect_identical(previous, normalizePath(root, winslash = "/"))
  expect_true(file.exists("earlier.bin"))
  expect_match(note, "1 file, 4 B, existing directory", fixed = TRUE)
})

test_that("directory scans return paths ready for size lookup", {
  root <- withr::local_tempdir()
  withr::local_dir(root)
  dir.create("results")
  writeBin(raw(64L), file.path("results", ".hidden"))
  fn <- set_wd
  env <- new.env(parent = environment(fn))
  env$file.path <- function(...) stop("rebuilt file paths")
  output <- NULL
  env$.cat_message <- function(message, ...) output <<- cli::ansi_strip(message)
  environment(fn) <- env
  previous <- fn("results")
  expect_identical(previous, normalizePath(root, winslash = "/"))
  expect_match(output, "[1 file, 64 B, existing directory]", fixed = TRUE)
})

test_that("Directory summaries distinguish unreadable and empty contents", {

  path <- withr::local_tempdir()
  withr::local_dir(getwd())
  f <- set_wd
  environment(f) <- list2env(list(list.files = function(...) character(),
                                 file.access = function(...) -1L), parent = environment(f))
  msg <- cli::ansi_strip(cli::cli_fmt(f(path)))
  expect_match(gsub("[[:space:]]+", " ", paste(msg, collapse = "\n")), "contents unavailable", fixed = TRUE)
})

test_that("Unreadable file sizes retain the directory entry count", {

  target <- withr::local_tempdir()
  withr::local_dir(getwd())
  f <- set_wd
  environment(f) <- list2env(list(list.files = function(...) "disappeared",
                                 file.size = function(...) NA_real_), parent = environment(f))
  msg <- cli::ansi_strip(cli::cli_fmt(f(target)))
  expect_match(gsub("[[:space:]]+", " ", paste(msg, collapse = "\n")),
               "1 file, size unavailable", fixed = TRUE)
  file.create(file.path(target, "empty"))
  ordinary <- cli::ansi_strip(cli::cli_fmt(set_wd(target)))
  expect_match(gsub("[[:space:]]+", " ", paste(ordinary, collapse = "\n")), "1 file, 0 B", fixed = TRUE)
})
