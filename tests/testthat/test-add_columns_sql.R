# Tests for the functions in R/add_columns_sql.R:
# add_columns_sql(), insert_rows_sql(), update_rows_sql() and delete_rows_sql()
#
# The first part of each section checks the generated SQL text (no database
# required). The second part executes the SQL in DuckDB to check that the
# commands are valid and do what they are supposed to do.

# Argument 'name' (shared by all functions) ------------------------------------

test_that("'name' accepts one to three parts and DBI::Id()", {
  expect_equal(
    as.character(delete_rows_sql(1, "t", "id")),
    "DELETE FROM \"t\" WHERE \"id\" IN (1)"
  )
  expect_equal(
    as.character(delete_rows_sql(1, c("s", "t"), "id")),
    "DELETE FROM \"s\".\"t\" WHERE \"id\" IN (1)"
  )
  expect_equal(
    as.character(delete_rows_sql(1, c("db", "s", "t"), "id")),
    "DELETE FROM \"db\".\"s\".\"t\" WHERE \"id\" IN (1)"
  )
  expect_equal(
    as.character(delete_rows_sql(1, DBI::Id(schema = "s", table = "t"), "id")),
    "DELETE FROM \"s\".\"t\" WHERE \"id\" IN (1)"
  )
})

test_that("names are quoted, keeping capitals and escaping quotes", {
  expect_equal(
    as.character(delete_rows_sql(1, c("My Schema", "Ta\"b"), "Key")),
    "DELETE FROM \"My Schema\".\"Ta\"\"b\" WHERE \"Key\" IN (1)"
  )
})

test_that("invalid 'name' values retrieve an error", {
  msg <- "'name' must be either"
  expect_error(delete_rows_sql(1, character(0), "id"), msg)
  expect_error(delete_rows_sql(1, c("a", "b", "c", "d"), "id"), msg)
  expect_error(delete_rows_sql(1, c("s", NA), "id"), msg)
  expect_error(delete_rows_sql(1, c("s", ""), "id"), msg)
  expect_error(delete_rows_sql(1, 1, "id"), msg)
  expect_error(
    delete_rows_sql(1, DBI::Id(foo = "x"), "id"),
    "must contain the component 'table'"
  )
})

# add_columns_sql() ------------------------------------------------------------

test_that("add_columns_sql() writes one 'alter table' for all columns", {
  query <- add_columns_sql(
    data.frame(name = c("a", "b"), type = c("text", "integer not null")),
    c("s", "t")
  )
  expect_s3_class(query, "sql")
  expect_equal(
    as.character(query),
    paste0(
      "ALTER TABLE \"s\".\"t\"\n",
      "ADD COLUMN \"a\" text,\n",
      "ADD COLUMN \"b\" integer not null"
    )
  )
})

test_that("add_columns_sql() adds escaped comments if provided", {
  query <- add_columns_sql(
    data.frame(name = c("a", "B c"), type = "text", comment = c("It's", "x")),
    c("s", "t")
  )
  expect_length(query, 3)
  expect_equal(
    as.character(query)[2:3],
    c(
      "COMMENT ON COLUMN \"s\".\"t\".\"a\" IS 'It''s'",
      "COMMENT ON COLUMN \"s\".\"t\".\"B c\" IS 'x'"
    )
  )
})

test_that("add_columns_sql() requires the columns 'name' and 'type'", {
  expect_error(
    add_columns_sql(data.frame(name = "a"), "t"),
    "mandatory columns are missing in 'df': 'type'"
  )
  expect_error(
    add_columns_sql(data.frame(comment = "a"), "t"),
    "'name', 'type'"
  )
})

test_that("add_columns_sql() results can be executed", {
  con <- local_duckdb()
  DBI::dbExecute(con, "create schema s")
  DBI::dbExecute(con, "create table s.t (id integer)")
  # DuckDB supports only one 'add column' per 'alter table' statement (unlike
  # PostgreSQL), thus columns are added in separate calls.
  exec_sql(con, add_columns_sql(
    data.frame(name = "label", type = "varchar", comment = "A label"),
    c("s", "t")
  ))
  exec_sql(con, add_columns_sql(
    data.frame(name = "New Col", type = "integer", comment = "Bob's column"),
    c("s", "t")
  ))
  cols <- DBI::dbGetQuery(con, paste(
    "select column_name, data_type, comment from duckdb_columns()",
    "where schema_name = 's' and table_name = 't' order by column_index"
  ))
  expect_equal(cols$column_name, c("id", "label", "New Col"))
  expect_equal(cols$data_type, c("INTEGER", "VARCHAR", "INTEGER"))
  expect_equal(cols$comment[2:3], c("A label", "Bob's column"))
})

# insert_rows_sql() ------------------------------------------------------------

test_that("insert_rows_sql() writes a single multi-row statement", {
  query <- insert_rows_sql(
    data.frame(id = 1:2, label = c("a", NA)),
    c("s", "t")
  )
  expect_s3_class(query, "sql")
  expect_equal(
    as.character(query),
    paste0(
      "INSERT INTO \"s\".\"t\" (\"id\",\"label\")\n",
      "VALUES\n",
      "(1,'a'),\n",
      "(2,NULL);"
    )
  )
})

test_that("insert_rows_sql() converts values of different classes", {
  df <- data.frame(
    num = 1.5, int = 2L, chr = "It's", lgl = TRUE, fct = factor("f"),
    date = as.Date("2020-01-31"),
    time = as.POSIXct("2020-01-31 12:30:00", tz = "UTC")
  )
  expect_equal(
    as.character(insert_rows_sql(df, "t")),
    paste0(
      "INSERT INTO \"t\" (\"num\",\"int\",\"chr\",\"lgl\",\"fct\",",
      "\"date\",\"time\")\n",
      "VALUES\n",
      "(1.5,2,'It''s',TRUE,'f','2020-01-31','2020-01-31 12:30:00');"
    )
  )
})

test_that("insert_rows_sql() writes NA as NULL for all classes", {
  df <- data.frame(
    num = NA_real_, chr = NA_character_, lgl = NA,
    date = as.Date(NA)
  )
  expect_match(
    as.character(insert_rows_sql(df, "t")),
    "(NULL,NULL,NULL,NULL);",
    fixed = TRUE
  )
})

test_that("insert_rows_sql() quotes column names", {
  df <- data.frame(`My Col` = 1, check.names = FALSE)
  expect_match(
    as.character(insert_rows_sql(df, "t")),
    "INSERT INTO \"t\" (\"My Col\")",
    fixed = TRUE
  )
})

test_that("insert_rows_sql() results can be executed", {
  con <- local_duckdb()
  DBI::dbExecute(con, paste(
    "create table t (id integer, label varchar, flag boolean, day date,",
    "\"My Col\" double)"
  ))
  df <- data.frame(
    id = 1:3, label = c("a", "It's", NA), flag = c(TRUE, FALSE, NA),
    day = as.Date(c("2020-01-01", NA, "2021-12-31")), `My Col` = c(0.5, NA, 2),
    check.names = FALSE
  )
  exec_sql(con, insert_rows_sql(df, "t"))
  expect_equal(DBI::dbGetQuery(con, "select * from t order by id"), df)
})

# update_rows_sql() ------------------------------------------------------------

test_that("update_rows_sql() writes one statement per row", {
  query <- update_rows_sql(
    data.frame(id = 1:2, label = c("a", NA), n = c(10, 20)),
    c("s", "t"),
    key = "id"
  )
  expect_s3_class(query, "sql")
  expect_equal(
    as.character(query),
    c(
      "UPDATE \"s\".\"t\"\nSET \"label\" = 'a', \"n\" = 10\nWHERE \"id\" = 1;",
      "UPDATE \"s\".\"t\"\nSET \"label\" = NULL, \"n\" = 20\nWHERE \"id\" = 2;"
    )
  )
})

test_that("update_rows_sql() supports composite keys", {
  query <- update_rows_sql(
    data.frame(a = 1L, b = "x", value = TRUE),
    "t",
    key = c("a", "b")
  )
  expect_equal(
    as.character(query),
    "UPDATE \"t\"\nSET \"value\" = TRUE\nWHERE \"a\" = 1 AND \"b\" = 'x';"
  )
})

test_that("update_rows_sql() results can be executed", {
  con <- local_duckdb()
  DBI::dbExecute(con, "create table t (a integer, b varchar, label varchar)")
  DBI::dbExecute(
    con,
    "insert into t values (1, 'x', 'old'), (1, 'y', 'old'), (2, 'x', 'old')"
  )
  exec_sql(con, update_rows_sql(
    data.frame(a = c(1L, 2L), b = c("y", "x"), label = c("new", NA)),
    "t",
    key = c("a", "b")
  ))
  expect_equal(
    DBI::dbGetQuery(con, "select * from t order by a, b")$label,
    c("old", "new", NA)
  )
})

# delete_rows_sql() ------------------------------------------------------------

test_that("delete_rows_sql() writes a single statement with all values", {
  query <- delete_rows_sql(c(3, 1), c("s", "t"), "id")
  expect_s3_class(query, "sql")
  expect_equal(
    as.character(query),
    "DELETE FROM \"s\".\"t\" WHERE \"id\" IN (3,1)"
  )
})

test_that("delete_rows_sql() converts and escapes values", {
  expect_equal(
    as.character(delete_rows_sql(c("a", "It's"), "t", "label")),
    "DELETE FROM \"t\" WHERE \"label\" IN ('a','It''s')"
  )
  expect_equal(
    as.character(delete_rows_sql(as.Date("2020-01-31"), "t", "day")),
    "DELETE FROM \"t\" WHERE \"day\" IN ('2020-01-31')"
  )
})

test_that("delete_rows_sql() results can be executed", {
  con <- local_duckdb()
  DBI::dbExecute(con, "create table t (label varchar)")
  DBI::dbExecute(con, "insert into t values ('a'), ('It''s'), ('c')")
  exec_sql(con, delete_rows_sql(c("a", "It's"), "t", "label"))
  expect_equal(DBI::dbGetQuery(con, "select * from t")$label, "c")
})

test_that("delete_rows_sql() accepts data frames and composite keys", {
  expect_equal(
    as.character(delete_rows_sql(data.frame(id = 1:2, x = 0), "t", "id")),
    "DELETE FROM \"t\" WHERE \"id\" IN (1,2)"
  )
  keys <- data.frame(a = c(1, 2), b = c("x", "y"))
  expect_equal(
    as.character(delete_rows_sql(keys, "t", c("a", "b"))),
    "DELETE FROM \"t\" WHERE (\"a\",\"b\") IN ((1,'x'),(2,'y'))"
  )
  expect_error(delete_rows_sql(1:2, "t", c("a", "b")), "data frame")
  expect_error(delete_rows_sql(keys, "t", c("a", "c")), "'key'")
})

test_that("composite keys in delete_rows_sql() can be executed", {
  con <- local_duckdb()
  DBI::dbExecute(con, "create table t (a integer, b varchar)")
  DBI::dbExecute(con, "insert into t values (1, 'x'), (1, 'y'), (2, 'x')")
  keys <- data.frame(a = c(1, 2), b = c("x", "x"))
  exec_sql(con, delete_rows_sql(keys, "t", c("a", "b")))
  expect_equal(
    DBI::dbGetQuery(con, "select * from t"),
    data.frame(a = 1L, b = "y")
  )
})

# drop_columns_sql() -----------------------------------------------------------

test_that("drop_columns_sql() writes one statement per column", {
  query <- drop_columns_sql(c("a", "B c"), c("s", "t"))
  expect_s3_class(query, "sql")
  expect_equal(
    as.character(query),
    c(
      "ALTER TABLE \"s\".\"t\"\nDROP COLUMN \"a\"",
      "ALTER TABLE \"s\".\"t\"\nDROP COLUMN \"B c\""
    )
  )
})

test_that("drop_columns_sql() results can be executed", {
  con <- local_duckdb()
  DBI::dbExecute(con, "create table t (id integer, a varchar, b varchar)")
  exec_sql(con, drop_columns_sql(c("a", "b"), "t"))
  expect_equal(names(DBI::dbGetQuery(con, "select * from t")), "id")
})

# Known issues (see .brainstorming/code-review-2026-12-16.md, section 3.7) -----
# These tests describe the expected behaviour and are skipped until the
# respective issues are solved.

test_that("empty input does not produce invalid SQL", {
  skip("Known issue: empty input produces invalid SQL (review 3.7)")
  expect_length(insert_rows_sql(data.frame(id = integer(0)), "t"), 0)
  expect_length(delete_rows_sql(integer(0), "t", "id"), 0)
  expect_error(update_rows_sql(data.frame(id = 1L), "t", key = "id"))
})

test_that("missing comments in add_columns_sql() are not written as 'NA'", {
  skip("Known issue: NA comments are written as 'NA'")
  query <- add_columns_sql(
    data.frame(name = c("a", "b"), type = "text", comment = c("x", NA)),
    "t"
  )
  expect_false(any(grepl("'NA'", query, fixed = TRUE)))
})
