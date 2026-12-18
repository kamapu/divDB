#' @name get_precision
#'
#' @title Get precision and scale for numeric variables
#'
#' @description
#' Get the precision and scale needed to store the values of a numeric vector
#' in a database column of type `NUMERIC(precision, scale)`.
#'
#' The **precision** is the total number of significant digits and the
#' **scale** is the number of digits after the decimal point, as defined by
#' SQL. For instance, `123.45` requires `NUMERIC(5, 2)`.
#'
#' Missing and non-finite values (`NA`, `NaN`, `Inf`, `-Inf`) are ignored, as
#' well as signs. Decimals are read from up to 15 significant digits, the limit
#' for an exact decimal representation of double values, so that floating
#' point artifacts such as `0.1 + 0.2` are counted as `0.3`.
#'
#' @param x A numeric vector.
#'
#' @return
#' A named integer vector with the elements `precision` and `scale`.
#'
#' @author Miguel Alvarez \email{kamapu78@@gmail.com}
#'
#' @examples
#' data(iris)
#' get_precision(iris$Sepal.Length)
#'
#' ## Precision and scale taken from different values
#' get_precision(c(1.2345, 123.4))
#'
#' ## Use it to write the data type of a column
#' p <- get_precision(c(-0.25, 1500.5))
#' paste0("numeric(", p["precision"], ",", p["scale"], ")")
#' @export
get_precision <- function(x) {
  if (!is.numeric(x)) {
    stop("Argument 'x' has to be a numeric vector.")
  }
  x <- abs(x[is.finite(x)])
  if (!length(x)) {
    stop("Argument 'x' does not contain any finite value.")
  }
  # Digits after the decimal point
  decimals <- vapply(x, function(i) {
    i <- format(i,
      digits = 15, scientific = FALSE, trim = TRUE,
      drop0trailing = TRUE
    )
    nchar(sub("^[^.]*\\.?", "", i))
  }, integer(1))
  # Digits before the decimal point (zero for values below 1)
  integers <- vapply(trunc(x), function(i) {
    if (i == 0) {
      0L
    } else {
      nchar(format(i, scientific = FALSE, trim = TRUE))
    }
  }, integer(1))
  scale <- max(decimals)
  precision <- max(max(integers) + scale, 1L)
  c(precision = as.integer(precision), scale = as.integer(scale))
}
