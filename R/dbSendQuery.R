#' @name dbSendQuery,PostgreSQLConnection,sql-method
#' @rdname dbSendQuery
#'
#' @title Send multiple SQL commands to a database (deprecated)
#'
#' @description
#' This method is deprecated: use [run_sql()] instead, which works with any
#' connection inheriting from [DBI::DBIConnection-class].
#'
#' A wrapper of [DBI::dbSendQuery()] sending the SQL commands of a
#' [sql-class] object, for instance read by [read_sql()], to a
#' [RPostgreSQL::PostgreSQLConnection-class].
#' The statements are executed one after the other.
#'
#' @param conn A [RPostgreSQL::PostgreSQLConnection-class] object.
#' @param statement A [sql-class] object.
#' @param ... Further arguments passed among methods.
#'
#' @author Miguel Alvarez
#'
#' @exportMethod dbSendQuery
setMethod(
  "dbSendQuery", signature(
    conn = "PostgreSQLConnection",
    statement = "sql"
  ),
  function(conn, statement, ...) {
    .Deprecated("run_sql", package = "divDB", msg = paste(
      "dbSendQuery() for 'sql' objects is deprecated.",
      "Use run_sql() instead."
    ))
    for (i in seq_along(statement)) {
      x <- dbSendQuery(conn, statement[i])
    }
    return(x)
  }
)
