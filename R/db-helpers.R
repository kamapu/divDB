#' @name run_sql
#' @rdname run_sql
#'
#' @title Execute SQL commands in a database
#'
#' @description
#' Executes each statement of a [sql-class] object (or of a character vector)
#' one after the other using [DBI::dbExecute()].
#' This works with any database connection inheriting from
#' [DBI::DBIConnection-class] and is used internally by functions such as
#' [add_columns()], [insert_rows()], [update_rows()], [delete_rows()] and
#' [update_data()].
#'
#' @param conn A database connection inheriting from
#'     [DBI::DBIConnection-class], for instance one created by [connect_db()].
#' @param sql A [sql-class] object or a character vector with SQL statements.
#' @param ... Further arguments passed to [DBI::dbExecute()].
#'
#' @return
#' An invisible numeric vector with the number of rows affected by each
#' statement. An empty vector if `sql` contains no statements.
#'
#' @seealso
#' [read_sql()]
#'
#' @export
run_sql <- function(conn, sql, ...) {
  sql <- as.character(sql)
  counts <- vapply(sql, function(statement) {
    as.numeric(DBI::dbExecute(conn, statement, ...))
  }, numeric(1), USE.NAMES = FALSE)
  invisible(counts)
}

# Internal helpers for database inspection ------------------------------------
#
# These functions query the 'information_schema', which is available in
# PostgreSQL and also in other databases (e.g. DuckDB).
# The argument 'name' is either c(schema, table) or a single table name. In the
# later case, the current schema (first schema in the search path) is used.

#' @keywords internal
#' @noRd
db_where_table <- function(conn, name) {
  if (!length(name) %in% c(1, 2)) {
    stop(paste0(
      "'name' must contain either the name of the table or the names ",
      "of the schema and the table."
    ))
  }
  schema <- if (length(name) == 2) {
    DBI::dbQuoteString(conn, name[1])
  } else {
    "current_schema()"
  }
  paste0(
    "where table_schema = ", schema,
    " and table_name = ", DBI::dbQuoteString(conn, name[length(name)])
  )
}

#' @keywords internal
#' @noRd
db_table_exists <- function(conn, name) {
  tables <- DBI::dbGetQuery(conn, paste(
    "select table_name from information_schema.tables",
    db_where_table(conn, name)
  ))
  nrow(tables) > 0
}

#' @keywords internal
#' @noRd
db_columns <- function(conn, name) {
  DBI::dbGetQuery(conn, paste(
    "select column_name from information_schema.columns",
    db_where_table(conn, name)
  ))$column_name
}

#' @keywords internal
#' @noRd
db_read_table <- function(conn, name) {
  DBI::dbGetQuery(conn, paste(
    "select * from",
    paste0(DBI::dbQuoteIdentifier(conn, name), collapse = ".")
  ))
}
