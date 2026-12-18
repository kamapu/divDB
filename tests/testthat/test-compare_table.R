# Tests for compare_table(), table_diff-class, update_table_sql() and
# update_table().

all_actions <- c(
  "add_cols", "add_rows", "update_rows", "delete_rows", "delete_cols"
)

# Old version of the table in the database
local_species <- function(env = parent.frame()) {
  con <- local_duckdb(env)
  exec_sql(con, c(
    paste(
      "CREATE TABLE species (id INTEGER, name VARCHAR, cover DOUBLE,",
      "seen DATE, note VARCHAR)"
    ),
    paste(
      "INSERT INTO species VALUES",
      "(1, 'Acacia', 1.5, '2020-01-01', 'a'),",
      "(2, 'Ficus', NULL, '2020-01-02', 'b'),",
      "(3, 'Ziziphus', 3, '2020-01-03', 'c')"
    )
  ))
  con
}

# New version: row 1 modified, row 2 unchanged, row 3 deleted, row 4 added,
# column 'note' deleted and column 'height' added.
new_species <- function() {
  data.frame(
    id = c(1L, 2L, 4L),
    name = c("Acacia nilotica", "Ficus", "Grewia"),
    cover = c(1.5, NA, 4),
    seen = as.Date(c("2020-01-01", "2020-01-02", "2020-01-04")),
    height = c(NA, 2.25, 10)
  )
}

# compare_table() --------------------------------------------------------------

test_that("compare_table() detects all kinds of changes", {
  con <- local_species()
  comp <- compare_table(con, new_species(), name = "species", key = "id")
  expect_s4_class(comp, "table_diff")
  expect_true(validObject(comp))
  expect_equal(comp@added_cols, data.frame(
    name = "height", type = "NUMERIC(4,2)"
  ))
  expect_equal(comp@deleted_cols, "note")
  expect_equal(comp@added_rows$id, 4L)
  expect_equal(comp@added_rows$name, "Grewia")
  expect_equal(comp@deleted_rows, data.frame(id = 3L))
  # Row 1 changes 'name', row 2 gets a value in the added column 'height'
  expect_equal(comp@updated_rows$id, 1:2)
  expect_equal(
    comp@updated_mask,
    matrix(c(TRUE, FALSE, FALSE, TRUE), 2,
      dimnames = list(NULL, c("name", "height"))
    )
  )
  expect_equal(comp@old_values$name, c("Acacia", "Ficus"))
  expect_equal(comp@old_values$height, c(NA, NA))
})

test_that("compare_table() finds no changes in identical tables", {
  con <- local_species()
  df <- DBI::dbReadTable(con, "species")
  comp <- compare_table(con, df, name = "species", key = "id")
  expect_equal(nrow(comp@added_cols), 0)
  expect_length(comp@deleted_cols, 0)
  expect_equal(nrow(comp@added_rows), 0)
  expect_equal(nrow(comp@deleted_rows), 0)
  expect_equal(nrow(comp@updated_rows), 0)
  expect_output(show(comp), "no changes detected")
  expect_length(update_table_sql(comp, all_actions), 0)
})

test_that("values are compared by their SQL representation", {
  con <- local_species()
  df <- DBI::dbReadTable(con, "species")
  # Other classes, same values in SQL
  df$id <- as.numeric(df$id)
  df$seen <- as.character(df$seen)
  df$name <- factor(df$name)
  comp <- compare_table(con, df, name = "species", key = "id")
  expect_equal(nrow(comp@updated_rows), 0)
  # Missing values are modified values
  df$note[1] <- NA
  df$cover[2] <- 0
  comp <- compare_table(con, df, name = "species", key = "id")
  expect_equal(comp@updated_rows$id, c(1, 2))
  expect_equal(colnames(comp@updated_mask), c("cover", "note"))
})

test_that("compare_table() supports composite keys", {
  con <- local_duckdb()
  exec_sql(con, c(
    "CREATE TABLE t (a INTEGER, b VARCHAR, v INTEGER)",
    "INSERT INTO t VALUES (1, 'x', 1), (1, 'y', 2), (2, 'x', 3)"
  ))
  df <- data.frame(a = c(1L, 2L, 2L), b = c("x", "x", "y"), v = c(1L, 30L, 4L))
  comp <- compare_table(con, df, name = "t", key = c("a", "b"))
  expect_equal(comp@added_rows, data.frame(a = 2L, b = "y", v = 4L))
  expect_equal(comp@deleted_rows, data.frame(a = 1L, b = "y"))
  expect_equal(comp@updated_rows, data.frame(a = 2L, b = "x", v = 30L))
  # Apply and compare again
  exec_sql(con, update_table_sql(comp, all_actions))
  expect_equal(
    nrow(compare_table(con, df, name = "t", key = c("a", "b"))@updated_rows),
    0
  )
  expect_equal(nrow(DBI::dbReadTable(con, "t")), 3)
})

test_that("types of added columns can be set", {
  con <- local_species()
  comp <- compare_table(con, new_species(),
    name = "species", key = "id",
    types = c(height = "DOUBLE PRECISION")
  )
  expect_equal(comp@added_cols$type, "DOUBLE PRECISION")
  expect_error(
    compare_table(con, new_species(),
      name = "species", key = "id",
      types = c(nope = "TEXT")
    ),
    "added columns"
  )
})

test_that("default types depend on the class in R", {
  expect_equal(sql_type(c("a", NA)), "TEXT")
  expect_equal(sql_type(factor("a")), "TEXT")
  expect_equal(sql_type(TRUE), "BOOLEAN")
  expect_equal(sql_type(Sys.Date()), "DATE")
  expect_equal(sql_type(Sys.time()), "TIMESTAMP")
  expect_equal(sql_type(1L), "INTEGER")
  expect_equal(sql_type(c(-1.25, 100)), "NUMERIC(5,2)")
  expect_equal(sql_type(NA_real_), "NUMERIC")
  expect_error(sql_type(list(1)), "types")
})

test_that("compare_table() checks keys and the table", {
  con <- local_species()
  df <- new_species()
  expect_error(
    compare_table(con, df, name = "nope", key = "id"),
    "does not exist"
  )
  expect_error(
    compare_table(con, df, name = "species", key = "height"),
    "missing in the database table"
  )
  expect_error(
    compare_table(con, df[-1], name = "species", key = "id"),
    "missing in 'df'"
  )
  df$id[2] <- NA
  expect_error(
    compare_table(con, df, name = "species", key = "id"),
    "Missing values"
  )
  df$id[2] <- 1L
  expect_error(
    compare_table(con, df, name = "species", key = "id"),
    "Duplicated"
  )
})

test_that("table_diff objects are printed", {
  con <- local_species()
  comp <- compare_table(con, new_species(), name = "species", key = "id")
  out <- capture.output(show(comp))
  expect_equal(out[1], "## Table \"species\" (key: \"id\")")
  expect_true("  \"height\" NUMERIC(4,2)" %in% out)
  expect_true("  1: \"name\" 'Acacia' -> 'Acacia nilotica'" %in% out)
  expect_true("  2: \"height\" NULL -> 2.25" %in% out)
  expect_true("## deleted rows (1):" %in% out)
})

# update_table_sql() -----------------------------------------------------------

test_that("update_table_sql() writes commands in a fixed order", {
  con <- local_species()
  comp <- compare_table(con, new_species(), name = "species", key = "id")
  query <- update_table_sql(comp, rev(all_actions))
  expect_s3_class(query, "sql")
  expect_equal(as.character(query), c(
    "BEGIN;",
    "ALTER TABLE \"species\"\nADD COLUMN \"height\" NUMERIC(4,2)",
    paste0(
      "INSERT INTO \"species\" (\"id\",\"name\",\"cover\",\"seen\",",
      "\"height\")\nVALUES\n(4,'Grewia',4,'2020-01-04',10);"
    ),
    "UPDATE \"species\"\nSET \"name\" = 'Acacia nilotica'\nWHERE \"id\" = 1;",
    "UPDATE \"species\"\nSET \"height\" = 2.25\nWHERE \"id\" = 2;",
    "DELETE FROM \"species\" WHERE \"id\" IN (3)",
    "ALTER TABLE \"species\"\nDROP COLUMN \"note\"",
    "COMMIT;"
  ))
})

test_that("update_table_sql() applies only the selected actions", {
  con <- local_species()
  comp <- compare_table(con, new_species(), name = "species", key = "id")
  # Without 'add_cols' values of added columns are skipped
  query <- update_table_sql(comp, c("add_rows", "update_rows"),
    transaction = FALSE
  )
  expect_equal(as.character(query), c(
    paste0(
      "INSERT INTO \"species\" (\"id\",\"name\",\"cover\",\"seen\")\n",
      "VALUES\n(4,'Grewia',4,'2020-01-04');"
    ),
    "UPDATE \"species\"\nSET \"name\" = 'Acacia nilotica'\nWHERE \"id\" = 1;"
  ))
  expect_equal(
    as.character(update_table_sql(comp, "delete_rows", transaction = FALSE)),
    "DELETE FROM \"species\" WHERE \"id\" IN (3)"
  )
})

test_that("update_table_sql() requires valid actions", {
  con <- local_species()
  comp <- compare_table(con, new_species(), name = "species", key = "id")
  expect_error(update_table_sql(comp), "Select at least one action")
  expect_error(update_table_sql(comp, character(0)), "Select at least one")
  expect_error(update_table_sql(comp, "add"), "Invalid values")
  expect_error(update_table_sql(data.frame(), "add_rows"), "table_diff")
})

test_that("edited table_diff objects write only the remaining changes", {
  con <- local_species()
  comp <- compare_table(con, new_species(), name = "species", key = "id")
  comp@deleted_rows <- comp@deleted_rows[0, , drop = FALSE]
  expect_true(validObject(comp))
  expect_length(update_table_sql(comp, "delete_rows"), 0)
})

# update_table() ---------------------------------------------------------------

test_that("update_table() applies all changes", {
  con <- local_species()
  df <- new_species()
  expect_message(
    query <- update_table(con, df,
      name = "species", key = "id",
      actions = all_actions
    ),
    "DONE"
  )
  expect_s3_class(query, "sql")
  expect_equal(query[[1]], "BEGIN;")
  db <- DBI::dbGetQuery(con, "SELECT * FROM species ORDER BY id")
  expect_equal(names(db), names(df))
  expect_equal(db$id, df$id)
  expect_equal(db$name, df$name)
  expect_equal(db$seen, df$seen)
  expect_equal(as.numeric(db$height), df$height)
  # Nothing left to do
  expect_message(
    query <- update_table(con, df,
      name = "species", key = "id",
      actions = all_actions
    ),
    "No changes"
  )
  expect_length(query, 0)
})

test_that("update_table() only writes SQL if eval = FALSE", {
  con <- local_species()
  before <- DBI::dbReadTable(con, "species")
  query <- update_table(con, new_species(),
    name = "species", key = "id", actions = all_actions, eval = FALSE
  )
  expect_length(query, 8)
  expect_equal(DBI::dbReadTable(con, "species"), before)
})

test_that("update_table() rolls back all changes if a command fails", {
  con <- local_species()
  before <- DBI::dbReadTable(con, "species")
  # Adding the column works but inserting 10 into NUMERIC(2,1) fails
  expect_error(update_table(con, new_species(),
    name = "species", key = "id", actions = all_actions,
    types = c(height = "NUMERIC(2,1)")
  ))
  expect_equal(DBI::dbReadTable(con, "species"), before)
})

test_that("update_table() requires actions", {
  con <- local_species()
  expect_error(
    update_table(con, new_species(), name = "species", key = "id"),
    "Select at least one action"
  )
})
