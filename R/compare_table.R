#' @name compare_table
#' @rdname compare_table
#'
#' @title Compare a database table with a data frame
#'
#' @description
#' A database table (the old version) is compared with a data frame (the new
#' version), for instance a table exported from the database and edited in R.
#' The comparison detects added and deleted columns (by their names), added
#' and deleted rows (by the values in the key columns) and modified values in
#' rows present in both versions.
#'
#' Values are compared by their representation in SQL commands (see
#' [do_character()]). For instance, an integer column in the database and a
#' numeric column in the data frame are equal if their values are equal, as
#' well as a date column and a character column with dates written as
#' `"%Y-%m-%d"`.
#'
#' The result can be printed, inspected or edited and finally used by
#' [update_table_sql()] to write the SQL commands applying the changes.
#'
#' @param conn A database connection inheriting from
#'     [DBI::DBIConnection-class], for instance one created by [connect_db()].
#'     The database has to provide an `information_schema` (e.g. PostgreSQL).
#' @param df A data frame with the new version of the table.
#' @inheritParams add_columns_sql
#' @param key A character vector with the names of the columns identifying the
#'     rows (usually the primary key). They have to be present in both
#'     versions, without missing or duplicated values.
#' @param types A named character vector with the types in the database of
#'     added columns, for instance `c(height = "NUMERIC(5,2)")`. Added columns
#'     not included get a type according to their class in R (see details).
#' @param ... Further arguments passed among methods. Not yet in use.
#'
#' @details
#' The default types for added columns are `TEXT` for character and factor,
#' `INTEGER` for integer, `NUMERIC(precision, scale)` for numeric (using
#' [get_precision()]), `BOOLEAN` for logical, `DATE` for Date and `TIMESTAMP`
#' for POSIXct and POSIXlt vectors.
#' Note that `NUMERIC(precision, scale)` fits exactly the current values;
#' set a wider type in `types` to allow larger values in the future.
#'
#' @return A [table_diff-class] object.
#'
#' @seealso [update_table_sql()], [update_table()]
#'
#' @author Miguel Alvarez
#'
#' @example examples/compare_table.R
#'
#' @export
setGeneric(
  "compare_table",
  function(conn, df, ...) {
    standardGeneric("compare_table")
  }
)

#' @rdname compare_table
#' @aliases compare_table,DBIConnection,data.frame-method
#' @exportMethod compare_table
setMethod(
  "compare_table", signature(conn = "DBIConnection", df = "data.frame"),
  function(conn, df, name, key, types = NULL, ...) {
    if (!db_table_exists(conn, name)) {
      stop("The reference table does not exist in the database.")
    }
    diff_tables(db_read_table(conn, name), df, name, key, types)
  }
)

# Type in the database for a vector in R.
sql_type <- function(x) {
  if (is.character(x) || is.factor(x)) {
    "TEXT"
  } else if (is.logical(x)) {
    "BOOLEAN"
  } else if (inherits(x, "Date")) {
    "DATE"
  } else if (inherits(x, "POSIXt")) {
    "TIMESTAMP"
  } else if (is.integer(x)) {
    "INTEGER"
  } else if (is.numeric(x) && any(is.finite(x))) {
    p <- get_precision(x)
    paste0("NUMERIC(", p["precision"], ",", p["scale"], ")")
  } else if (is.numeric(x)) {
    "NUMERIC"
  } else {
    stop(paste0(
      "No default type for objects of class '", class(x)[1],
      "'. Set it in argument 'types'."
    ))
  }
}

# Check key columns in a data frame.
check_key <- function(x, key, label) {
  if (!all(key %in% names(x))) {
    stop(paste0(
      "Following key columns are missing in ", label, ": '",
      paste0(key[!key %in% names(x)], collapse = "', '"), "'."
    ))
  }
  if (anyNA(x[key])) {
    stop(paste0("Missing values in key columns of ", label, "."))
  }
}

# Compare two data frames (old version in database and new version).
diff_tables <- function(old, new, name, key, types = NULL) {
  if (!is.character(key) || !length(key) || anyNA(key)) {
    stop("Argument 'key' has to be a character vector with column names.")
  }
  check_key(old, key, "the database table")
  check_key(new, key, "'df'")
  k_old <- key_labels(old, key, sep = "\r")
  k_new <- key_labels(new, key, sep = "\r")
  if (anyDuplicated(k_old)) {
    stop("Duplicated values in key columns of the database table.")
  }
  if (anyDuplicated(k_new)) {
    stop("Duplicated values in key columns of 'df'.")
  }
  # Columns
  added <- names(new)[!names(new) %in% names(old)]
  types_all <- vapply(new[added], sql_type, character(1))
  if (length(types)) {
    if (is.null(names(types)) || !all(names(types) %in% added)) {
      stop("Names in 'types' have to match names of added columns.")
    }
    types_all[names(types)] <- types
  }
  added_cols <- data.frame(name = added, type = unname(types_all))
  deleted_cols <- names(old)[!names(old) %in% names(new)]
  # Rows
  added_rows <- new[!k_new %in% k_old, , drop = FALSE]
  deleted_rows <- old[!k_old %in% k_new, key, drop = FALSE]
  idx_new <- which(k_new %in% k_old)
  idx_old <- match(k_new[idx_new], k_old)
  # Modified values
  cols <- names(new)[!names(new) %in% key]
  mask <- matrix(FALSE, length(idx_new), length(cols),
    dimnames = list(NULL, cols)
  )
  for (j in cols) {
    new_j <- do_character(new[[j]][idx_new])
    if (j %in% names(old)) {
      old_j <- do_character(old[[j]][idx_old])
    } else {
      old_j <- rep("NULL", length(idx_new))
    }
    mask[, j] <- new_j != old_j
  }
  rows <- rowSums(mask) > 0
  cols <- cols[colSums(mask) > 0]
  updated_rows <- new[idx_new[rows], c(key, cols), drop = FALSE]
  old_values <- updated_rows
  for (j in cols) {
    if (j %in% names(old)) {
      old_values[[j]] <- old[[j]][idx_old[rows]]
    } else {
      old_values[[j]] <- rep(NA, sum(rows))
    }
  }
  rownames(added_rows) <- rownames(deleted_rows) <- NULL
  rownames(updated_rows) <- rownames(old_values) <- NULL
  methods::new("table_diff",
    name = name, key = key, added_cols = added_cols,
    deleted_cols = deleted_cols, added_rows = added_rows,
    deleted_rows = deleted_rows, updated_rows = updated_rows,
    old_values = old_values,
    updated_mask = mask[rows, cols, drop = FALSE]
  )
}
