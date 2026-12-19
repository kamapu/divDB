#' @name table_diff-class
#' @rdname table_diff-class
#'
#' @title Differences between a database table and a data frame
#'
#' @description
#' Objects of class `table_diff` are created by [compare_table()] and store
#' the differences between a database table (the old version) and a data frame
#' (the new version).
#' They contain all the information required to write the SQL commands
#' applying the changes (see [update_table_sql()]), thus they can be
#' inspected and even edited before writing or running those commands.
#'
#' Rows are matched by the values of the key columns. Values are compared by
#' their representation in SQL commands (see [do_character()]), thus a value is
#' only considered as modified if the respective SQL command would change it.
#'
#' @slot name The name of the database table, as described in
#'     [add_columns_sql()].
#' @slot key A character vector with the names of the key columns.
#' @slot added_cols A data frame with the columns **name** and **type**,
#'     listing the columns of the data frame missing in the database table and
#'     their respective types in the database.
#' @slot deleted_cols A character vector with the names of the columns in the
#'     database table that are missing in the data frame.
#' @slot added_rows A data frame with the rows of the data frame that are
#'     missing in the database table (all columns).
#' @slot deleted_rows A data frame with the key values of the rows in the
#'     database table that are missing in the data frame.
#' @slot updated_rows A data frame with the new values of the rows present in
#'     both versions with at least one modified value. It includes the key
#'     columns and the columns with at least one modified value. Values of
#'     added columns in existing rows count as modifications.
#' @slot old_values A data frame with the same structure as `updated_rows`
#'     containing the values stored in the database table (`NA` for added
#'     columns).
#' @slot updated_mask A logical matrix with one row per row in `updated_rows`
#'     and one column per non-key column in `updated_rows`, indicating which
#'     values were modified.
#'
#' @param object A `table_diff` object.
#'
#' @seealso [compare_table()], [update_table_sql()], [update_table()]
#'
#' @author Miguel Alvarez
#'
#' @exportClass table_diff
setClass("table_diff",
  slots = c(
    name = "ANY",
    key = "character",
    added_cols = "data.frame",
    deleted_cols = "character",
    added_rows = "data.frame",
    deleted_rows = "data.frame",
    updated_rows = "data.frame",
    old_values = "data.frame",
    updated_mask = "matrix"
  ),
  prototype = list(
    added_cols = data.frame(name = character(0), type = character(0)),
    deleted_cols = character(0),
    updated_mask = matrix(logical(0), 0, 0)
  ),
  validity = function(object) {
    if (!length(object@key)) {
      return("Slot 'key' must contain at least one column name.")
    }
    if (!all(c("name", "type") %in% names(object@added_cols))) {
      return("Slot 'added_cols' must contain the columns 'name' and 'type'.")
    }
    for (i in c("deleted_rows", "updated_rows", "old_values")) {
      if (!all(object@key %in% names(slot(object, i)))) {
        return(paste0("Slot '", i, "' must contain the key columns."))
      }
    }
    if (nrow(object@updated_mask) != nrow(object@updated_rows)) {
      return("Slots 'updated_mask' and 'updated_rows' must have equal rows.")
    }
    TRUE
  }
)

# Key values of rows as single labels, e.g. "1" or "1, 'x'".
key_labels <- function(df, key, sep = ", ") {
  if (!nrow(df)) {
    return(character(0))
  }
  do.call(paste, c(unname(as.list(do_character(df[key]))), sep = sep))
}

# Print at most 'n' items followed by the number of omitted items.
cat_items <- function(x, n = 20, prefix = "  ") {
  for (i in x[seq_len(min(n, length(x)))]) {
    cat(prefix, i, "\n", sep = "")
  }
  if (length(x) > n) {
    cat(prefix, "... and ", length(x) - n, " more\n", sep = "")
  }
}

#' @rdname table_diff-class
#' @aliases show,table_diff-method
#' @exportMethod show
setMethod("show", signature(object = "table_diff"), function(object) {
  cat("## Table ", sql_ident(object@name), " (key: ",
    paste0(sql_cols(object@key), collapse = ", "), ")\n",
    sep = ""
  )
  n_changes <- c(
    nrow(object@added_cols), length(object@deleted_cols),
    nrow(object@added_rows), nrow(object@deleted_rows),
    nrow(object@updated_rows)
  )
  if (!any(n_changes > 0)) {
    cat("## no changes detected\n")
    return(invisible(object))
  }
  if (n_changes[1]) {
    cat("## added columns (", n_changes[1], "):\n", sep = "")
    cat_items(paste(
      sql_cols(object@added_cols$name),
      object@added_cols$type
    ))
  }
  if (n_changes[2]) {
    cat("## deleted columns (", n_changes[2], "):\n", sep = "")
    cat_items(sql_cols(object@deleted_cols))
  }
  if (n_changes[3]) {
    cat("## added rows (", n_changes[3], "):\n", sep = "")
    cat_items(key_labels(object@added_rows, object@key))
  }
  if (n_changes[4]) {
    cat("## deleted rows (", n_changes[4], "):\n", sep = "")
    cat_items(key_labels(object@deleted_rows, object@key))
  }
  if (n_changes[5]) {
    cat("## updated rows (", n_changes[5], "):\n", sep = "")
    labels <- key_labels(object@updated_rows, object@key)
    new <- do_character(object@updated_rows)
    old <- do_character(object@old_values)
    lines <- character(0)
    for (i in seq_along(labels)) {
      cols <- colnames(object@updated_mask)[object@updated_mask[i, ]]
      lines <- c(lines, paste0(
        labels[i], ": ", sql_cols(cols), " ", unlist(old[i, cols]), " -> ",
        unlist(new[i, cols])
      ))
    }
    cat_items(lines)
  }
  invisible(object)
})
