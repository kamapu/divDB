#' @name connect_db
#' @rdname connect_db
#'
#' @title Connect to a PostgreSQL database
#'
#' @description
#' `connect_db()` opens a connection to a PostgreSQL database, using the
#' password stored by [credentials()] if none is provided.
#' `disconnect_db()` closes the connection.
#'
#' @param dbname,user Character values indicating the names of the database and
#'     user.
#' @param password A character value, the password. If not provided, it is
#'     retrieved by [keyring::key_get()]. In this case, the password has to be
#'     set before by [credentials()].
#' @param host,port Character values passed to [DBI::dbConnect()].
#' @param pkg A character value indicating the package used to establish the
#'     connection, either **RPostgreSQL** (default) or **RPostgres**.
#' @param conn A database connection inheriting from
#'     [DBI::DBIConnection-class].
#' @param ... Further arguments passed to [DBI::dbConnect()].
#'
#' @return
#' A connection as [RPostgreSQL::PostgreSQLConnection-class] or
#' [RPostgres::PqConnection-class], depending on the selected package.
#'
#' @author Miguel Alvarez
#'
#' @export
connect_db <- function(dbname, user, password, host = "localhost", port = "5432",
                       pkg = "RPostgreSQL", ...) {
  # Get credentials or retrieve an error (only if password is not provided)
  if (missing(password)) {
    password <- tryCatch(keyring::key_get(service = dbname, username = user),
      error = function(e) {
        stop(paste0(
          "A password for database '", dbname, "' and user '", user,
          "' is not yet set\n  Use credentials() to set it."
        ))
      }
    )
  }
  # Connection
  pkg_opts <- c("RPostgreSQL", "RPostgres")
  pkg <- pmatch(pkg, pkg_opts)
  if (is.na(pkg)) {
    stop(paste0(
      "Wrong argument in parameter 'pkg'. ",
      "Try one of these alternatives:\n  '",
      paste0(pkg_opts, collapse = "', '"), "'"
    ))
  }
  if (pkg == 1) {
    return(DBI::dbConnect(
      drv = "PostgreSQL", dbname = dbname, host = host,
      port = port, user = user, password = password,
      ...
    ))
  }
  if (pkg == 2) {
    return(DBI::dbConnect(
      drv = Postgres(), dbname = dbname, host = host,
      port = port, user = user, password = password,
      ...
    ))
  }
}

#' @rdname connect_db
#' @aliases disconnect_db
#' @export
setGeneric(
  "disconnect_db",
  function(conn, ...) {
    standardGeneric("disconnect_db")
  }
)

#' @rdname connect_db
#' @aliases disconnect_db,DBIConnection-method
#' @exportMethod disconnect_db
setMethod(
  "disconnect_db", signature(conn = "DBIConnection"),
  function(conn, ...) {
    DBI::dbDisconnect(conn, ...)
  }
)
