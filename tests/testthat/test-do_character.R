# Tests for do_character() (R/do_character.R)

test_that("character values are quoted and escaped", {
  expect_equal(
    do_character(c("a", "It's", NA)),
    c("'a'", "'It''s'", "NULL")
  )
})

test_that("numeric and integer values are not quoted", {
  expect_equal(do_character(c(1.5, NA, -2)), c("1.5", "NULL", "-2"))
  expect_equal(do_character(c(1L, NA)), c("1", "NULL"))
})

test_that("factors are converted as character values", {
  expect_equal(do_character(factor(c("a", NA))), c("'a'", "NULL"))
})

test_that("logical values are written as SQL keywords", {
  expect_equal(do_character(c(TRUE, FALSE, NA)), c("TRUE", "FALSE", "NULL"))
})

test_that("dates use ISO format by default", {
  expect_equal(
    do_character(as.Date(c("2020-01-31", NA))),
    c("'2020-01-31'", "NULL")
  )
})

test_that("dates respect the argument 'format'", {
  expect_equal(
    do_character(as.Date("2020-01-31"), format = "%d.%m.%Y"),
    "'31.01.2020'"
  )
})

test_that("infinite dates are written as 'infinity'", {
  expect_equal(
    do_character(as.Date(c(Inf, -Inf, NA, 0))),
    c("'infinity'", "'-infinity'", "NULL", "'1970-01-01'")
  )
})

test_that("date-times respect the argument 'format'", {
  x <- as.POSIXct("2020-01-31 12:30:15", tz = "UTC")
  expect_equal(do_character(x), "'2020-01-31 12:30:15'")
  expect_equal(do_character(x, format = "%Y-%m-%d"), "'2020-01-31'")
  expect_equal(do_character(as.POSIXlt(x)), "'2020-01-31 12:30:15'")
})

test_that("all columns of a data frame are converted", {
  df <- do_character(data.frame(
    id = 1:2, label = c("a", NA), day = as.Date(c("2020-01-31", NA))
  ))
  expect_s3_class(df, "data.frame")
  expect_equal(df$id, c("1", "2"))
  expect_equal(df$label, c("'a'", "NULL"))
  expect_equal(df$day, c("'2020-01-31'", "NULL"))
})

test_that("converted dates are accepted by the database", {
  con <- local_duckdb()
  DBI::dbExecute(con, "create table t (id integer, day date)")
  values <- do_character(as.Date(c("2020-01-31", Inf, -Inf, NA)))
  DBI::dbExecute(con, paste0(
    "insert into t values ",
    paste0("(", 1:4, ", ", values, ")", collapse = ", ")
  ))
  stored <- DBI::dbGetQuery(
    con, "select cast(day as varchar) as day from t order by id"
  )
  expect_equal(stored$day, c("2020-01-31", "infinity", "-infinity", NA))
})
