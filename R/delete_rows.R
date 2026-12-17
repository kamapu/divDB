#' @name delete_rows
#' @rdname delete_rows
#'
#' @title Delete rows from database tables
#'
#' @description
#' Rows in a Postgres table are deleted by matching the values of a key
#' column.
#' The key values can be provided either as a vector or as a column of a data
#' frame.
#' This function first constructs the SQL commands for the deletion using
#' [delete_rows_sql()].
#'
#' @param x A [RPostgreSQL::PostgreSQLConnection-class] connecting to a
#'     database.
#' @param y Either a data frame including the column set in `key`, or a vector
#'     with the values of the key column for the rows to be deleted.
#' @param name A character vector with the name of the schema and table in the
#'     database. This function tests the existence of the table in the database
#'     and returns an error message if not present.
#' @param key A character value with the name of the column used to identify
#'     the rows to be deleted. It has to be present in the database table and,
#'     if `y` is a data frame, also in `y`.
#'     Composite keys (more than one column) are not yet supported.
#' @param eval A logical value, whether the resulting SQL commands should be
#'     executed or not. This may be useful if the target is retrieving SQL
#'     scripts for further execution.
#' @param ... Further arguments passed among methods. Not yet in use.
#'
#' @return
#' An invisible [sql-class] object.
#' If `y` contains no rows (or no values), an empty [sql-class] object is
#' returned and nothing is executed.
#'
#' @seealso
#' [delete_rows_sql()]
#'
#' @export
setGeneric(
  "delete_rows",
  function(x, y, ...) {
    standardGeneric("delete_rows")
  }
)

#' @rdname delete_rows
#' @aliases delete_rows,PostgreSQLConnection,data.frame-method
#' @exportMethod delete_rows
setMethod(
  "delete_rows", signature(x = "PostgreSQLConnection", y = "data.frame"),
  function(x, y, name, key, eval = TRUE, ...) {
    # Check the key
    if (length(key) != 1) {
      stop("Composite keys are not yet supported. Provide a single column in 'key'.")
    }
    if (!key %in% names(y)) {
      stop(paste0("The key column '", key, "' is missing in 'y'."))
    }
    if (any(is.na(y[[key]]))) {
      stop(paste0("NA values are not allowed in key column '", key, "' at 'y'."))
    }
    # Test if the target table exists in database
    if (!dbExistsTable(x, name)) {
      stop("The target table does not exist in the database.")
    }
    # Test if the key exists in the database table
    db_col_names <- unlist(dbGetQuery(x, paste(
      "select column_name",
      "from information_schema.columns",
      paste0("where table_schema = '", name[1], "'"),
      paste0("and table_name = '", name[2], "'")
    )))
    if (!key %in% db_col_names) {
      stop(paste0(
        "The key column '", key, "' does not exist in the database table."
      ))
    }
    # Nothing to delete
    values <- unique(y[[key]])
    if (!length(values)) {
      message("No rows to be deleted.")
      return(invisible(new_sql()))
    }
    # Write the query
    query <- delete_rows_sql(values, name, key)
    # Run query, if requested
    if (eval) {
      dbSendQuery(x, query)
      message("DONE!")
    }
    # Return sql invisible
    invisible(query)
  }
)

#' @rdname delete_rows
#' @aliases delete_rows,PostgreSQLConnection,ANY-method
setMethod(
  "delete_rows", signature(x = "PostgreSQLConnection", y = "ANY"),
  function(x, y, name, key, eval = TRUE, ...) {
    if (length(key) != 1) {
      stop("Composite keys are not yet supported. Provide a single column in 'key'.")
    }
    y <- data.frame(y, stringsAsFactors = FALSE)
    names(y) <- key
    delete_rows(x = x, y = y, name = name, key = key, eval = eval, ...)
  }
)
