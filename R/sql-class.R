#' @name sql-class
#' @rdname sql-class
#' @title A class for lists of SQL commands
#'
#' @description
#' Objects of class `sql` are character vectors with one SQL command per
#' element, for instance read from a script by [read_sql()].
#'
#' `new_sql()` creates either an empty object or one from a character vector.
#' Alternatively, use `as(x, "sql")`.
#'
#' The `c()` method concatenates several `sql` objects.
#'
#' @param x,from A character vector to be converted to class `sql`.
#' @param to,strict Arguments of the [methods::coerce()] generic, set
#'     internally by [methods::as()]. They are not meant to be set by the user.
#'
#' @author Miguel Alvarez
#'
#' @example examples/sql-class.R
#'
#' @exportClass sql
setOldClass(c("sql", "character"))

#' @rdname sql-class
#' @aliases new_sql
#' @export
new_sql <- function(x) {
  y <- character(0)
  if (!missing(x)) y <- c(y, x)
  class(y) <- c("sql", "character")
  return(y)
}

#' @name coerce,character,sql-method
#' @rdname sql-class
setAs(from = "character", to = "sql", def = \(from) new_sql(from))

#' @rdname sql-class
#' @param ... Objects of class `sql` to be concatenated.
#' @param recursive A logical value, passed to [c()].
#'
#' @method c sql
#' @export
c.sql <- function(..., recursive = FALSE) {
  res <- NextMethod()
  class(res) <- c("sql", "character")
  res
}
