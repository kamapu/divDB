#' @name print-methods
#' @rdname print
#'
#' @title Print SQL commands
#'
#' @description
#' Print the commands of a [sql-class] object, each one ended by a semicolon
#' and separated by an empty line, as written by [write_sql()].
#'
#' @param x An object of class [sql-class].
#' @param ... Further arguments passed among methods.
#'
#' @method print sql
#' @export
print.sql <- function(x, ...) {
  suffix <- c("\n\n", ";\n\n")[match(
    grepl(";$", x),
    c(TRUE, FALSE)
  )]
  for (i in seq_along(x)) {
    cat(paste0(x[i], suffix[i]))
  }
}
