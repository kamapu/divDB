#' @name print-methods
#' @docType methods
#' @rdname print
#'
#' @title Print methods
#'
#' @description
#' Printing outputs in diverse object classes.
#'
#' @param x An object of class [sql-class].
#' @param ... Further arguments passed among methods.
#'
#' @aliases print,sql-method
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
