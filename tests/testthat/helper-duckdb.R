# Helpers for tests running SQL commands in an in-memory DuckDB database.
# DuckDB runs inside the R session, thus no database server is required.

# Open a connection that is closed automatically at the end of the test.
local_duckdb <- function(env = parent.frame()) {
  testthat::skip_if_not_installed("duckdb")
  testthat::skip_if_not_installed("withr")
  drv <- if ("shared_home" %in% names(formals(duckdb::duckdb))) {
    duckdb::duckdb(shared_home = FALSE)
  } else {
    duckdb::duckdb()
  }
  con <- DBI::dbConnect(drv)
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE), envir = env)
  con
}

# Execute every statement of an 'sql' object.
exec_sql <- function(con, sql) {
  for (statement in as.character(sql)) {
    DBI::dbExecute(con, statement)
  }
  invisible(con)
}
