#' @name update_rows
#'
#' @title Row-wise update of database tables.
#'
#' @description
#' Updating database tables from data frames using a column as key value.
#' A SQL script will be created running row-wise updates.
#'
#' @param conn A [RPostgreSQL::PostgreSQLConnection-class] connecting to a
#'     database.
#' @param df A data frame including identifiers and columns with values to be
#'     updated.
#' @param name A character vector with the name of the schema and table in the
#'     database. This function tests the existence of the table in the database
#'     and returns an error message if not present.
#' @param eval A logical value, whether the resulting SQL commands should be
#'     executed or not. This may be usefull if the target is retrieving SQL
#'     scripts for further execution.
#' @param key A character vector with the columns of 'df' used as identifiers.
#'     The occurrence of values or their combinations (if more then one
#'     column set as key) will be tested for uniqueness and will retrieve an
#'     error message if it fails.
#' @param ... Addicional arguments passed among methods.
#'
#' @return
#' An invisible [sql-class] object.
#'
#' @seealso
#' [update_rows_sql()]
#'
#' @exportMethod update_rows
setGeneric(
  "update_rows",
  function(conn, df, ...) {
    standardGeneric("update_rows")
  }
)

#' @rdname update_rows
#' @aliases update_rows,PostgreSQLConnection,data.frame-method
setMethod(
  "update_rows", signature(conn = "PostgreSQLConnection", df = "data.frame"),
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
    if (!dbExistsTable(conn, name)) {
      stop("The target table does not exist in the database.")
    }
    # compare with db columns
    db_col_names <- unlist(dbGetQuery(conn, paste(
      "select column_name",
      "from information_schema.columns",
      paste0("where table_schema = '", name[1], "'"),
      paste0("and table_name = '", name[2], "'")
    )))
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
      dbSendQuery(conn, query)
      message("DONE!")
    }
    # Return sql invisible
    invisible(query)
  }
)
