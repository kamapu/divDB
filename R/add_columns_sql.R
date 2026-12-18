#' @name add_columns_sql
#' @rdname add_columns_sql
#'
#' @title Write plain SQL commands
#'
#' @description
#' A set of functions writing plain queries without requiring a database
#' connection.
#'
#' @param df In `add_columns_sql()`, a data frame including at least the columns
#'     **name** and **type**, with the columns' names and respective types in
#'     the database.
#'     An optional column **comment** may be included to comment the respective
#'     columns.
#'     In `insert_rows_sql()` and `update_rows_sql()` is the data frame
#'     including the values to be inserted in the database table.
#' @param name The name of the target table. Either a character vector with
#'     one to three elements, `c(table)`, `c(schema, table)` or
#'     `c(catalog, schema, table)`, or an identifier created by [DBI::Id()]
#'     with the components `table` and optionally `schema` and `catalog`.
#'     The catalog is the database (in DuckDB also the alias of an attached
#'     database). If omitted, the schema and the catalog will be the current
#'     ones, i.e. `current_schema()` and `current_database()`.
#'     All parts are quoted in the SQL commands, thus names are case sensitive
#'     and have to be written exactly as stored in the database (unquoted
#'     names are stored in lower case in PostgreSQL).
#'     Functions using a database connection check the existence of the table
#'     and retrieve an error message if it is not found. Note that tables
#'     without schema in `name` are only searched in the current schema (in
#'     PostgreSQL the first schema of the search path).
#' @param key A character value indicating the name of the column used to match
#'     updated rows.
#' @param x A vector of values used as indices to delete rows by
#'     `delete_rows_sql()`. These values have to match those of the column 'key'
#'     in the database.
#'
#' @return A [sql-class] object including the respective query commands.
#'
#' @export
add_columns_sql <- function(df, name) {
  # Check for mandatory column names
  name_cols <- c("name", "type")
  name_cols <- name_cols[!name_cols %in% names(df)]
  if (length(name_cols)) {
    stop(paste0(
      "Following mandatory columns are missing in 'df': '",
      paste0(name_cols, collapse = "', '"), "'."
    ))
  }
  table <- sql_ident(name)
  columns <- sql_cols(df$name)
  # Add columns in query
  query <- paste0(
    "ALTER TABLE ", table, "\n",
    paste0("ADD COLUMN ", columns, " ", df$type, collapse = ",\n")
  )
  # Add comments (optional)
  if ("comment" %in% names(df)) {
    df$comment <- gsub("'", "''", df$comment, fixed = TRUE)
    query <- c(
      query,
      paste0(
        "COMMENT ON COLUMN ", table, ".", columns, " IS '", df$comment, "'"
      )
    )
  }
  as(query, "sql")
}

#' @rdname add_columns_sql
#' @aliases insert_rows_sql
#' @export
insert_rows_sql <- function(df, name) {
  # prepare input
  df <- do_character(df)
  query_values <- paste0(
    "(",
    apply(df, 1, paste, collapse = ","), ")"
  )
  query <- paste0(
    "INSERT INTO ", sql_ident(name), " (",
    paste0(sql_cols(names(df)), collapse = ","), ")\nVALUES\n",
    paste0(query_values, collapse = ",\n"), ";"
  )
  as(query, "sql")
}

#' @rdname  add_columns_sql
#' @aliases update_rows_sql
#' @export
update_rows_sql <- function(df, name, key) {
  df <- do_character(df)
  # set values
  for (i in names(df)) {
    df[[i]] <- paste0(sql_cols(i), " = ", df[[i]])
  }
  # Write query
  query <- paste0(
    "UPDATE ", sql_ident(name), "\n",
    paste0("SET ", apply(df[!names(df) %in% key], 1, paste0,
      collapse = ", "
    ), "\n"),
    paste0("WHERE ", apply(df[key], 1, paste, collapse = " AND ")), ";"
  )
  # Return query
  return(as(query, "sql"))
}

#' @rdname add_columns_sql
#' @aliases delete_rows_sql
#' @export
delete_rows_sql <- function(x, name, key) {
  x <- do_character(x)
  query <- paste(
    paste0("DELETE FROM ", sql_ident(name)),
    paste0("WHERE ", sql_cols(key), " IN (", paste0(x,
      collapse = ","
    ), ")")
  )
  as(query, "sql")
}
