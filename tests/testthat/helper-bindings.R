# Override selected calls on a copy, leaving the package namespace untouched.
with_test_bindings <- function(.fn, ...) {
  environment(.fn) <- list2env(list(...), parent = environment(.fn))
  .fn
}
