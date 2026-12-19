#' @name delete_rows
#' @rdname delete_rows
#'
#' @title Delete rows from a database table
#'
#' @description
#' Rows in a database table are deleted by matching the values of a key
#' column.
#' The key values can be provided either as a vector or as a column of a data
#' frame.
#' This function first constructs the SQL commands using [delete_rows_sql()].
#'
#' @param conn A database connection inheriting from
#'     [DBI::DBIConnection-class], for instance one created by [connect_db()].
#'     The database has to provide an `information_schema` (e.g. PostgreSQL).
#' @param df Either a data frame including the column set in `key`, or a
#'     vector with the values of the key column for the rows to be deleted.
#' @inheritParams add_columns_sql
#' @param key A character value with the name of the column used to identify
#'     the rows to be deleted. It has to be present in the database table and,
#'     if `df` is a data frame, also in `df`.
#'     Composite keys (more than one column) are not yet supported.
#' @param eval A logical value, whether the SQL commands should be executed.
#'     Set it to `FALSE` to get the commands only, for instance to write them
#'     to a script by [write_sql()].
#' @param ... Further arguments passed among methods.
#'
#' @return
#' An invisible [sql-class] object.
#' If `df` contains no rows (or no values), an empty [sql-class] object is
#' returned and nothing is executed.
#'
#' @seealso
#' [delete_rows_sql()]
#'
#' @author Miguel Alvarez
#'
#' @export
setGeneric(
  "delete_rows",
  function(conn, df, ...) {
    standardGeneric("delete_rows")
  }
)

#' @rdname delete_rows
#' @aliases delete_rows,DBIConnection,data.frame-method
#' @exportMethod delete_rows
setMethod(
  "delete_rows", signature(conn = "DBIConnection", df = "data.frame"),
  function(conn, df, name, key, eval = TRUE, ...) {
    # Check the key
    if (length(key) != 1) {
      stop("Composite keys are not yet supported. Provide a single column in 'key'.")
    }
    if (!key %in% names(df)) {
      stop(paste0("The key column '", key, "' is missing in 'df'."))
    }
    if (any(is.na(df[[key]]))) {
      stop(paste0("NA values are not allowed in key column '", key, "' at 'df'."))
    }
    # Test if the target table exists in database
    if (!db_table_exists(conn, name)) {
      stop("The target table does not exist in the database.")
    }
    # Test if the key exists in the database table
    db_col_names <- db_columns(conn, name)
    if (!key %in% db_col_names) {
      stop(paste0(
        "The key column '", key, "' does not exist in the database table."
      ))
    }
    # Nothing to delete
    values <- unique(df[[key]])
    if (!length(values)) {
      message("No rows to be deleted.")
      return(invisible(new_sql()))
    }
    # Write the query
    query <- delete_rows_sql(values, name, key)
    # Run query, if requested
    if (eval) {
      run_sql(conn, query)
      message("DONE!")
    }
    # Return sql invisible
    invisible(query)
  }
)

#' @rdname delete_rows
#' @aliases delete_rows,DBIConnection,ANY-method
setMethod(
  "delete_rows", signature(conn = "DBIConnection", df = "ANY"),
  function(conn, df, name, key, eval = TRUE, ...) {
    if (length(key) != 1) {
      stop("Composite keys are not yet supported. Provide a single column in 'key'.")
    }
    df <- data.frame(df, stringsAsFactors = FALSE)
    names(df) <- key
    delete_rows(conn = conn, df = df, name = name, key = key, eval = eval, ...)
  }
)
