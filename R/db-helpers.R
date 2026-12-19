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
#' [update_table()].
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
#' @author Miguel Alvarez
#'
#' @export
run_sql <- function(conn, sql, ...) {
  sql <- as.character(sql)
  counts <- vapply(sql, function(statement) {
    as.numeric(DBI::dbExecute(conn, statement, ...))
  }, numeric(1), USE.NAMES = FALSE)
  invisible(counts)
}

# Internal helpers for names of database objects ------------------------------
#
# The argument 'name' is either a character vector c(table), c(schema, table)
# or c(catalog, schema, table), or an object created by DBI::Id().

#' @keywords internal
#' @noRd
db_id <- function(name) {
  if (inherits(name, "Id")) {
    parts <- name@name
    if (!"table" %in% names(parts) ||
      !all(names(parts) %in% c("catalog", "schema", "table"))) {
      stop(paste0(
        "An identifier in 'name' must contain the component 'table' and ",
        "optionally the components 'schema' and 'catalog'."
      ))
    }
    return(name)
  }
  if (!is.character(name) || !length(name) %in% 1:3 || anyNA(name) ||
    any(name == "")) {
    stop(paste0(
      "'name' must be either c(table), c(schema, table), ",
      "c(catalog, schema, table) or an identifier created by DBI::Id()."
    ))
  }
  parts <- as.list(name)
  names(parts) <- c("catalog", "schema", "table")[(4 - length(name)):3]
  do.call(DBI::Id, parts)
}

# Quoted (and escaped) name of a table, e.g. "schema"."table". ANSI quoting is
# used, so the result does not depend on the connection.
#' @keywords internal
#' @noRd
sql_ident <- function(name) {
  id <- db_id(name)
  as.character(DBI::dbQuoteIdentifier(DBI::ANSI(), id))
}

# Quoted (and escaped) names of columns, e.g. "column".
#' @keywords internal
#' @noRd
sql_cols <- function(x) {
  as.character(DBI::dbQuoteIdentifier(DBI::ANSI(), as.character(x)))
}

# Internal helpers for database inspection ------------------------------------
#
# These functions query the 'information_schema', which is available in
# PostgreSQL and also in other databases (e.g. DuckDB).
# Missing parts of 'name' are replaced by the current database
# (current_database()) and the current schema (current_schema(), in PostgreSQL
# the first schema in the search path).

#' @keywords internal
#' @noRd
db_where_table <- function(conn, name) {
  parts <- db_id(name)@name
  quote_part <- function(part, default) {
    if (part %in% names(parts)) {
      DBI::dbQuoteString(conn, parts[[part]])
    } else {
      default
    }
  }
  paste0(
    "WHERE table_catalog = ", quote_part("catalog", "current_database()"),
    " AND table_schema = ", quote_part("schema", "current_schema()"),
    " AND table_name = ", quote_part("table", NA)
  )
}

#' @keywords internal
#' @noRd
db_table_exists <- function(conn, name) {
  tables <- DBI::dbGetQuery(conn, paste(
    "SELECT table_name FROM information_schema.tables",
    db_where_table(conn, name)
  ))
  nrow(tables) > 0
}

#' @keywords internal
#' @noRd
db_columns <- function(conn, name) {
  DBI::dbGetQuery(conn, paste(
    "SELECT column_name FROM information_schema.columns",
    db_where_table(conn, name)
  ))$column_name
}

#' @keywords internal
#' @noRd
db_read_table <- function(conn, name) {
  DBI::dbGetQuery(conn, paste("SELECT * FROM", sql_ident(name)))
}
