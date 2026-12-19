#' @name add_columns
#' @rdname add_columns
#'
#' @title Add columns to an existing database table
#'
#' @description
#' New columns are defined in a data frame, including their types and
#' comments, and added to a database table.
#' This function first constructs the SQL commands using [add_columns_sql()].
#'
#' @param conn A database connection inheriting from
#'     [DBI::DBIConnection-class], for instance one created by [connect_db()].
#'     The database has to provide an `information_schema` (e.g. PostgreSQL).
#' @param df A data frame with definitions for new columns. The mandatory
#'     columns are **name**, **type** (the type of new columns, including
#'     constraints), and **comment** (comments added to the columns).
#' @inheritParams add_columns_sql
#' @param eval A logical value, whether the SQL commands should be executed.
#'     Set it to `FALSE` to get the commands only, for instance to write them
#'     to a script by [write_sql()].
#' @param ... Further arguments passed among methods.
#'
#' @return
#' An invisible [sql-class] object.
#'
#' @seealso
#' [add_columns_sql()]
#'
#' @author Miguel Alvarez
#'
#' @export
setGeneric(
  "add_columns",
  function(conn, df, ...) {
    standardGeneric("add_columns")
  }
)

#' @rdname add_columns
#' @aliases add_columns,DBIConnection,data.frame-method
#' @exportMethod add_columns
setMethod(
  "add_columns", signature(conn = "DBIConnection", df = "data.frame"),
  function(conn, df, name, eval = TRUE, ...) {
    # Check existence of tables
    if (!db_table_exists(conn, name)) {
      stop("The target relation does not exist in the database.")
    }
    # Check for column 'name'
    if (!"name" %in% names(df)) {
      stop("The column 'name' is mandatory in 'df'")
    }
    # Retieves column names
    col_names <- db_columns(conn, name)
    # Check for existing columns
    names_in_df <- df$name[df$name %in% col_names]
    if (length(names_in_df)) {
      stop(paste0(
        "Following columns already exists in database:\n\"",
        paste0(names_in_df, collapse = "\", \"."),
        "\""
      ))
    }
    # Write the query
    query <- add_columns_sql(df, name)
    if (eval) {
      run_sql(conn, query)
      message("DONE!")
    }
    # Return invisible sql
    invisible(query)
  }
)

# #' @rdname add_columns
# #' @aliases add_columns,missing-method
# #' @method add_columns missing
# #' @export
# add_columns.missing <- function(conn, df, name, eval = TRUE,
#                                 dbname, user, ...) {
#   conn <- connect_db(dbname = dbname, user = user, ...)
#   on.exit(disconnect_db(conn), add = TRUE)
#   add_columns(conn = conn, df = df, name = name, eval = eval, ...)
# }
