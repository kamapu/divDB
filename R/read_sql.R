#' @name read_sql
#' @rdname read_sql
#'
#' @title Read and write SQL scripts
#'
#' @description
#' `read_sql()` reads a SQL script and splits it into statements, ending
#' each at a semicolon. Empty lines and comment lines (starting with `--`)
#' are removed.
#'
#' `write_sql()` writes the statements of a [sql-class] object to a script.
#'
#' @param file A character value, the path to the SQL script. In
#'     `write_sql()`, the extension is always set to `.sql`.
#' @param sql A [sql-class] object with SQL commands.
#' @param ... Further arguments passed to [readLines()] or [writeLines()].
#'
#' @return `read_sql()` returns a [sql-class] object with one element per
#' statement. `write_sql()` is called for its side effect.
#'
#' @author Miguel Alvarez
#'
#' @export
read_sql <- function(file, ...) {
  query <- readLines(file, ...)
  query <- query[!(nchar(query) == 0 | grepl("^--", query))]
  query <- trimws(query, "both")
  # Index for commands
  idx <- grepl(";$", query)
  idx <- c(0, cumsum(idx[-length(idx)])) + 1
  # Split by queries
  query <- split(query, idx)
  query <- sapply(query, function(x) paste0(x, collapse = "\n"))
  # Return object
  return(as(query, "sql"))
}

#' @rdname read_sql
#' @aliases write_sql
#' @export
write_sql <- function(sql, ...) {
  UseMethod("write_sql", sql)
}

#' @rdname read_sql
#' @method write_sql sql
#' @export
write_sql.sql <- function(sql, file, ...) {
  file <- paste0(file_path_sans_ext(file), ".sql")
  sql <- paste0(capture.output(print(sql)), collapse = "\n")
  writeLines(sql, file, ...)
}
