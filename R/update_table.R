#' @name update_table
#' @rdname update_table
#'
#' @title Update a database table from a data frame
#'
#' @description
#' Apply the changes detected by [compare_table()] to the database table.
#' Only the actions selected in `actions` will be applied:
#'
#' - `"add_cols"`: add columns of the data frame missing in the table.
#' - `"add_rows"`: insert rows of the data frame missing in the table.
#' - `"update_rows"`: update modified values in existing rows, including
#'   values of added columns.
#' - `"delete_rows"`: delete rows of the table missing in the data frame.
#' - `"delete_cols"`: delete columns of the table missing in the data frame.
#'
#' Independent of their order in `actions`, the commands are written in the
#' order of the list above, i.e. columns are added before rows are inserted
#' or updated, and columns are deleted last.
#' If `"add_cols"` is not selected, values of added columns are neither
#' inserted nor updated.
#'
#' `update_table_sql()` writes the SQL commands from a [table_diff-class]
#' object without requiring a database connection, for instance to save them
#' in a script. `update_table()` compares the table with the data frame,
#' writes the SQL commands and runs them.
#'
#' @param x A [table_diff-class] object created by [compare_table()].
#' @param actions A character vector with the actions to be applied (see
#'     description). There is no default, thus actions have to be selected
#'     explicitly.
#' @param transaction A logical value, whether the commands should be
#'     executed in a single transaction, i.e. either all or none of them.
#'     The commands are then enclosed by `BEGIN;` and `COMMIT;`.
#' @inheritParams compare_table
#' @param eval A logical value, whether the SQL commands should be executed.
#'     Set it to `FALSE` to get the commands only, for instance to write them
#'     to a script by [write_sql()].
#'
#' @return
#' A [sql-class] object, invisible in the case of `update_table()`.
#' It is empty if there are no changes for the selected actions.
#'
#' @seealso [compare_table()], [table_diff-class]
#'
#' @author Miguel Alvarez
#'
#' @example examples/compare_table.R
#'
#' @export
update_table_sql <- function(x, actions, transaction = TRUE) {
  if (!is(x, "table_diff")) {
    stop("Argument 'x' has to be a 'table_diff' object.")
  }
  actions <- check_actions(actions)
  name <- x@name
  key <- x@key
  # Values of added columns only if they are added
  skip_cols <- character(0)
  if (!"add_cols" %in% actions) {
    skip_cols <- x@added_cols$name
  }
  query <- new_sql()
  if ("add_cols" %in% actions) {
    for (i in seq_len(nrow(x@added_cols))) {
      query <- c(query, add_columns_sql(x@added_cols[i, ], name))
    }
  }
  if ("add_rows" %in% actions && nrow(x@added_rows)) {
    query <- c(query, insert_rows_sql(
      x@added_rows[!names(x@added_rows) %in% skip_cols], name
    ))
  }
  if ("update_rows" %in% actions) {
    mask <- x@updated_mask[, !colnames(x@updated_mask) %in% skip_cols,
      drop = FALSE
    ]
    for (i in seq_len(nrow(mask))) {
      cols <- colnames(mask)[mask[i, ]]
      if (length(cols)) {
        query <- c(query, update_rows_sql(
          x@updated_rows[i, c(key, cols), drop = FALSE], name, key
        ))
      }
    }
  }
  if ("delete_rows" %in% actions && nrow(x@deleted_rows)) {
    query <- c(query, delete_rows_sql(x@deleted_rows, name, key))
  }
  if ("delete_cols" %in% actions && length(x@deleted_cols)) {
    query <- c(query, drop_columns_sql(x@deleted_cols, name))
  }
  if (transaction && length(query)) {
    query <- c(new_sql("BEGIN;"), query, new_sql("COMMIT;"))
  }
  query
}

# Validate the selection of actions.
check_actions <- function(actions) {
  choices <- c(
    "add_cols", "add_rows", "update_rows", "delete_rows",
    "delete_cols"
  )
  if (missing(actions) || !length(actions)) {
    stop(paste0(
      "Select at least one action in 'actions': '",
      paste0(choices, collapse = "', '"), "'."
    ))
  }
  if (!is.character(actions) || !all(actions %in% choices)) {
    stop(paste0(
      "Invalid values in 'actions'. Valid are: '",
      paste0(choices, collapse = "', '"), "'."
    ))
  }
  choices[choices %in% actions]
}

#' @rdname update_table
#' @export
setGeneric(
  "update_table",
  function(conn, df, ...) {
    standardGeneric("update_table")
  }
)

#' @rdname update_table
#' @aliases update_table,DBIConnection,data.frame-method
#' @exportMethod update_table
setMethod(
  "update_table", signature(conn = "DBIConnection", df = "data.frame"),
  function(conn, df, name, key, actions, types = NULL, transaction = TRUE,
           eval = TRUE, ...) {
    actions <- check_actions(actions)
    diff <- compare_table(conn, df, name = name, key = key, types = types)
    query <- update_table_sql(diff, actions, transaction = FALSE)
    if (!length(query)) {
      message("No changes to apply.")
      return(invisible(query))
    }
    if (eval) {
      if (transaction) {
        DBI::dbWithTransaction(conn, run_sql(conn, query))
      } else {
        run_sql(conn, query)
      }
      message("DONE!")
    }
    if (transaction) {
      query <- c(new_sql("BEGIN;"), query, new_sql("COMMIT;"))
    }
    invisible(query)
  }
)
