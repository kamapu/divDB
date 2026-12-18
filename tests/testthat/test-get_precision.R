test_that("precision and scale are returned as a named integer vector", {
  out <- get_precision(c(1.5, 22.75))
  expect_type(out, "integer")
  expect_named(out, c("precision", "scale"))
  expect_equal(out, c(precision = 4L, scale = 2L))
})

test_that("precision and scale combine widths of different values", {
  expect_equal(
    get_precision(c(1.2345, 123.4)),
    c(precision = 7L, scale = 4L)
  )
})

test_that("integers have scale zero", {
  expect_equal(get_precision(c(1L, 250L)), c(precision = 3L, scale = 0L))
  expect_equal(get_precision(c(3, 1e6)), c(precision = 7L, scale = 0L))
})

test_that("signs, NA and non-finite values are ignored", {
  expect_equal(
    get_precision(c(-1.5, NA, Inf, -Inf, NaN)),
    c(precision = 2L, scale = 1L)
  )
})

test_that("values below one have no integer digits", {
  expect_equal(get_precision(0.25), c(precision = 2L, scale = 2L))
  expect_equal(get_precision(1e-8), c(precision = 8L, scale = 8L))
  expect_equal(get_precision(0), c(precision = 1L, scale = 0L))
})

test_that("scientific notation and floating point artifacts are handled", {
  expect_equal(get_precision(c(2.5, 1e6)), c(precision = 8L, scale = 1L))
  expect_equal(get_precision(0.1 + 0.2), c(precision = 1L, scale = 1L))
  expect_equal(get_precision(123.4), c(precision = 4L, scale = 1L))
})

test_that("invalid input is rejected", {
  expect_error(get_precision("1.5"), "numeric vector")
  expect_error(get_precision(c(NA_real_, Inf)), "finite value")
  expect_error(get_precision(numeric(0)), "finite value")
})

test_that("the result fits into a numeric column", {
  con <- local_duckdb()
  x <- c(-0.25, 1500.5, 12.125)
  p <- get_precision(x)
  exec_sql(con, paste0(
    "create table t (v numeric(", p["precision"], ",", p["scale"], "))"
  ))
  exec_sql(con, paste0(
    "insert into t values ", paste0("(", x, ")", collapse = ", ")
  ))
  expect_equal(DBI::dbGetQuery(con, "select v from t")$v, x)
})
