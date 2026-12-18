#' @name insert_rows
#' @rdname insert_rows
#'
#' @title Insert new rows in database tables.
#'
#' @description
#' New rows can be inserted from data frames into a database table.
#' This function will first construct the sql commands to do the insert.
#'
#' @param conn A database connection inheriting from
#'     [DBI::DBIConnection-class], for instance one created by [connect_db()].
#'     The database has to provide an `information_schema` (e.g. PostgreSQL).
#' @param df A data frame containing the rows to be inserted. Its column names
#'     have to match the names of the columns in the database table. Columns
#'     that are not in the table are ignored with a message.
#' @inheritParams add_columns_sql
#' @param eval A logical value, whether the resulting SQL commands should be
#'     executed or not. This may be usefull if the target is retrieving SQL
#'     scripts for further execution.
#' @param ... Further arguments passed among methods. No yet in use.
#'
#' @return
#' An invisible [sql-class] object.
#'
#' @seealso
#' [insert_rows_sql()]
#'
#' @aliases insert_rows,DBIConnection,data.frame-method
#' @exportMethod insert_rows
setGeneric(
  "insert_rows",
  function(conn, df, ...) {
    standardGeneric("insert_rows")
  }
)

#' @rdname insert_rows
#' @aliases insert_rows,DBIConnection,data.frame-method
setMethod(
  "insert_rows", signature(
    conn = "DBIConnection", df = "data.frame"
  ),
  function(conn, df, name, eval = TRUE, ...) {
    if (!db_table_exists(conn, name)) {
      stop("The target table does not exist in the database.")
    }
    # Check for columns in database
    db_col_names <- db_columns(conn, name)
    not_in_db <- names(df)[!names(df) %in% db_col_names]
    if (length(not_in_db)) {
      message(paste0(
        "Following columns in 'df' are not in database ",
        "and will be ignored:\n    ",
        paste0(not_in_db, collapse = ", ")
      ))
    }
    cols_in_db <- names(df)[names(df) %in% db_col_names]
    query <- insert_rows_sql(df[cols_in_db], name)
    # Run query if required
    if (eval) {
      run_sql(conn, query)
      message("DONE!")
    }
    # Return sql invisible
    invisible(query)
  }
)
