#' @name update_rows
#'
#' @title Update rows of a database table
#'
#' @description
#' Values in a database table are updated from a data frame, matching rows
#' by the values of the key columns.
#' This function first constructs the SQL commands using [update_rows_sql()],
#' one command per row.
#'
#' @param conn A database connection inheriting from
#'     [DBI::DBIConnection-class], for instance one created by [connect_db()].
#'     The database has to provide an `information_schema` (e.g. PostgreSQL).
#' @param df A data frame including identifiers and columns with values to be
#'     updated.
#' @inheritParams add_columns_sql
#' @param eval A logical value, whether the SQL commands should be executed.
#'     Set it to `FALSE` to get the commands only, for instance to write them
#'     to a script by [write_sql()].
#' @param key A character vector with the names of the columns in `df` used
#'     to match rows. Their values (or combinations of values, if several
#'     columns are used) have to be unique and not missing, otherwise an error
#'     is raised.
#' @param ... Further arguments passed among methods.
#'
#' @return
#' An invisible [sql-class] object.
#'
#' @seealso
#' [update_rows_sql()]
#'
#' @author Miguel Alvarez
#'
#' @export
setGeneric(
  "update_rows",
  function(conn, df, ...) {
    standardGeneric("update_rows")
  }
)

#' @rdname update_rows
#' @aliases update_rows,DBIConnection,data.frame-method
#' @exportMethod update_rows
setMethod(
  "update_rows", signature(conn = "DBIConnection", df = "data.frame"),
  function(conn, df, name, key, eval = TRUE, ...) {
    # Check for NAs in key columns
    for (i in key) {
      if (any(is.na(df[[i]]))) {
        stop(paste0(
          "NA values are not allowed in key column '", i,
          "' at 'df'"
        ))
      }
    }
    # Test if the key is unique
    if (any(duplicated(df[key]))) {
      stop("'df' contains duplicated entries for the key values.")
    }
    # Test if the target table exists in database
    if (!db_table_exists(conn, name)) {
      stop("The target table does not exist in the database.")
    }
    # compare with db columns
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
    # Write the queries
    query <- update_rows_sql(df[cols_in_db], name, key)
    # Run query, if requested
    if (eval) {
      run_sql(conn, query)
      message("DONE!")
    }
    # Return sql invisible
    invisible(query)
  }
)
