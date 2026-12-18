#' @name do_character
#' @rdname do_character
#'
#' @title Convert vectors to characters for building queries
#'
#' @description
#' To make it easier to build queries, variables and data frames are converted
#' to character values.
#'
#' @param x A vector or data frame to be converted.
#' @param format,date_format,time_format A character value indicating the format used to transform time
#'     classes (see [strptime()]). Infinite dates are converted to
#'     `'infinity'` and `'-infinity'`, respectively.
#' @param ... Further arguments passed among methods.
#'
#' @example examples/do_character.R
#'
#' @export
do_character <- function(x, ...) {
  UseMethod("do_character", x)
}


#' @rdname do_character
#' @aliases do_character,character-method
#' @method do_character character
#' @export
do_character.character <- function(x, ...) {
  idx <- is.na(x)
  x <- gsub("'", "''", x, fixed = TRUE)
  x <- paste0("\'", x, "\'")
  x[idx] <- "NULL"
  x
}


#' @rdname do_character
#' @aliases do_character,numeric-method
#' @method do_character numeric
#' @export
do_character.numeric <- function(x, ...) {
  x <- as.character(x)
  x[is.na(x)] <- "NULL"
  x
}


#' @rdname do_character
#' @aliases do_character,integer64-method
#' @method do_character integer64
#' @export
do_character.integer64 <- function(x, ...) {
  y <- as.character(x)
  y[is.na(x)] <- "NULL"
  y
}


#' @rdname do_character
#' @aliases do_character,factor-method
#' @method do_character factor
#' @export
do_character.factor <- function(x, ...) {
  do_character(as.character(x))
}


#' @rdname do_character
#' @aliases do_character,logical-method
#' @method do_character logical
#' @export
do_character.logical <- function(x, ...) {
  x <- as.character(x)
  x[is.na(x)] <- "NULL"
  x
}


#' @rdname do_character
#' @aliases do_character,Date-method
#' @method do_character Date
#' @export
do_character.Date <- function(x, format = "%Y-%m-%d", ...) {
  inf <- is.infinite(x)
  y <- format(x, format = format)
  y[inf] <- ifelse(unclass(x)[inf] > 0, "infinity", "-infinity")
  do_character(y)
}


#' @rdname do_character
#' @aliases do_character,POSIXct-method
#' @method do_character POSIXct
#' @export
do_character.POSIXct <- function(x, format = "%Y-%m-%d %H:%M:%S", ...) {
  x <- format(x, format = format)
  do_character(x)
}


#' @rdname do_character
#' @aliases do_character,POSIXlt-method
#' @method do_character POSIXlt
#' @export
do_character.POSIXlt <- function(x, format = "%Y-%m-%d %H:%M:%S", ...) {
  x <- format(x, format = format)
  do_character(x)
}


# TODO: Further classes (e.g. geometries)

# For all variables in a data frame --------------------------------------------

#' @rdname do_character
#' @aliases do_character,data.frame-method
#' @method do_character data.frame
#' @export
do_character.data.frame <- function(x, date_format = "%Y-%m-%d", time_format = "%Y-%m-%d %H:%M:%S", ...) {
  for (i in names(x)) {
    if (is(x[[i]], "Date")) {
      x[[i]] <- do_character(x[[i]], format = date_format, ...)
    } else {
      if (is(x[[i]], "POSIXt")) {
        x[[i]] <- do_character(x[[i]], format = time_format, ...)
      } else {
        x[[i]] <- do_character(x[[i]])
      }
    }
  }
  x
}
