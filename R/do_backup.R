#' @name do_backup
#' @rdname do_backup
#'
#' @title Create and restore versioned backups of a database
#'
#' @description
#' `do_backup()` writes a backup of the connected database into a folder and
#' records it in the backup index of that folder (see [backup_index()]).
#' `do_restore()` restores a backup listed in that index, by default the
#' latest one.
#'
#' @details
#' Backups carry a semantic version (`MAJOR.MINOR.PATCH`).
#' The first backup of a database gets version `0.1.0`.
#' Each further backup raises the latest version as set by `bump`, or takes
#' the version given in `version`, which has to be newer than the latest one.
#' A suggested meaning of the three parts is: **major** for schema changes
#' that break existing queries (tables or columns dropped or renamed),
#' **minor** for additions to the schema and **patch** for changes of data
#' only.
#'
#' Backup files are named `<dbname>_v<version><extension>`.
#' Every backup adds an entry to the file `divdb-backups.yaml` in the folder,
#' with the version, file name, time of creation, kind of database, version
#' of the database engine and the MD5 checksum of the file.
#' `do_restore()` selects backups by this index and verifies the checksum
#' before restoring.
#' Thus one folder can hold backups of several databases.
#'
#' The supported kinds of database are:
#'
#' - **PostgreSQL** (connections by **RPostgres** or **RPostgreSQL**):
#'   backups are written by the program **pg_dump** in its custom format and
#'   restored by **pg_restore**.
#'   The password is taken from `password` or else from [keyring::key_get()]
#'   (see [credentials()]), and passed to these programs in the environment
#'   variable `PGPASSWORD`.
#' - **DuckDB**: a backup is a new database file with a copy of all objects
#'   (`COPY FROM DATABASE`).
#'   A backup can be restored into an empty database, or into a database
#'   file by passing its path as `conn`.
#' - **SQLite** (connections by **RSQLite**): a backup is a copy of the
#'   database file (`VACUUM INTO`).
#'   Restoring into a connection replaces the whole content of the database.
#'   It can also be restored into a database file by passing its path as
#'   `conn`.
#'
#' To restore into a database file, close all connections to it first.
#'
#' @param conn A database connection inheriting from
#'     [DBI::DBIConnection-class]. In `do_restore()`, alternatively a
#'     character value with the path of a DuckDB or SQLite database file,
#'     which will be replaced by a copy of the backup.
#' @param filepath A character value, the path to the folder holding the
#'     backups and their index.
#' @param dbname A character value, the name of the database used for the
#'     names of the backup files and in the index. By default the name of
#'     the connected database, or the name of the database file without
#'     extension. It is required for in-memory databases.
#' @param version A character value with a semantic version like `"1.2.0"`.
#'     In `do_backup()`, the version of the new backup (by default derived
#'     from `bump`). In `do_restore()`, the version to be restored (by
#'     default the latest one).
#' @param bump A character value, the part of the latest version raised for
#'     the new backup, either `"patch"`, `"minor"` or `"major"`.
#' @param check A logical value, whether the MD5 checksum of the backup file
#'     should be verified before restoring it.
#' @param overwrite A logical value, whether an existing database file should
#'     be replaced.
#' @param ... Further arguments for PostgreSQL connections:
#'     `password` (a character value, see details), `path_psql` (a character
#'     value, the folder holding **pg_dump** and **pg_restore**, if not found
#'     in the system path) and `opts` (a character vector with further options
#'     for **pg_dump** or **pg_restore**; for the latter `c("--clean",
#'     "--if-exists")` by default).
#'
#' @return
#' Invisibly, a data frame with one row describing the written or restored
#' backup, as returned by [backup_index()].
#'
#' @seealso [backup_index()]
#'
#' @author Miguel Alvarez
#'
#' @example examples/do_backup.R
#'
#' @export
setGeneric(
  "do_backup",
  function(conn, ...) {
    standardGeneric("do_backup")
  }
)

#' @rdname do_backup
#' @aliases do_backup,DBIConnection-method
#' @exportMethod do_backup
setMethod(
  "do_backup", signature(conn = "DBIConnection"),
  function(conn, filepath = ".", dbname, version = NULL,
           bump = c("patch", "minor", "major"), ...) {
    backend <- .get_backend(conn)
    if (missing(dbname)) {
      dbname <- backend$dbname(conn)
      if (is.null(dbname)) {
        stop("Argument 'dbname' is required for in-memory databases.")
      }
    }
    .check_dbname(dbname)
    if (!dir.exists(filepath)) {
      stop(paste0("The folder '", filepath, "' does not exist."))
    }
    index <- .read_index(filepath)
    versions <- vapply(
      index$backups[[dbname]], function(e) e$version,
      character(1)
    )
    version <- .next_version(versions, version, bump)
    filename <- .backup_filename(dbname, version, backend$fext)
    file <- file.path(filepath, filename)
    if (file.exists(file)) {
      stop(paste0(
        "The file '", file, "' already exists but is not listed in ",
        "the backup index."
      ))
    }
    created <- format(Sys.time(), "%Y-%m-%dT%H:%M:%S%z")
    # Remove incomplete files if the backup fails
    done <- FALSE
    on.exit(if (!done) unlink(file))
    backend$dump(conn, normalizePath(file, mustWork = FALSE), ...)
    if (!file.exists(file)) {
      stop(paste0("The backup file '", file, "' was not written."))
    }
    entry <- list(
      version = version,
      filename = filename,
      created = created,
      backend = backend$name,
      server_version = backend$server_version(conn),
      md5 = unname(tools::md5sum(file))
    )
    index$backups[[dbname]] <- c(index$backups[[dbname]], list(entry))
    .write_index(index, filepath)
    done <- TRUE
    message(paste0(
      "Database '", dbname, "' backed up in '", file, "' (version ",
      version, ")."
    ))
    out <- backup_index(filepath, dbname)
    invisible(out[out$version == version, , drop = FALSE])
  }
)

# Backup file of an index entry, verified before restoring.
.verified_file <- function(entry, filepath, check) {
  file <- file.path(filepath, entry$filename)
  if (!file.exists(file)) {
    stop(paste0("The backup file '", file, "' is missing."))
  }
  if (check && !is.null(entry$md5) &&
    unname(tools::md5sum(file)) != entry$md5) {
    stop(paste0(
      "The MD5 checksum of '", file, "' does not match the backup ",
      "index.\n  The file was modified or is corrupt. Use 'check = FALSE' ",
      "to restore it anyway."
    ))
  }
  normalizePath(file)
}

# Row of backup_index() for an entry.
.index_row <- function(filepath, dbname, version) {
  out <- backup_index(filepath, dbname)
  out[out$version == version & out$status != "unregistered", , drop = FALSE]
}

#' @rdname do_backup
#' @aliases do_restore
#' @export
setGeneric(
  "do_restore",
  function(conn, ...) {
    standardGeneric("do_restore")
  }
)

#' @rdname do_backup
#' @aliases do_restore,DBIConnection-method
#' @exportMethod do_restore
setMethod(
  "do_restore", signature(conn = "DBIConnection"),
  function(conn, filepath = ".", dbname, version = NULL, check = TRUE,
           ...) {
    backend <- .get_backend(conn)
    if (missing(dbname)) {
      dbname <- backend$dbname(conn)
      if (is.null(dbname)) {
        stop("Argument 'dbname' is required for in-memory databases.")
      }
    }
    entry <- .select_entry(.read_index(filepath), dbname, version, filepath)
    if (entry$backend != backend$name) {
      stop(paste0(
        "Version ", entry$version, " of '", dbname, "' is a backup of a ",
        entry$backend, " database and cannot be restored into a ",
        backend$name, " database."
      ))
    }
    file <- .verified_file(entry, filepath, check)
    backend$restore(conn, file, ...)
    message(paste0(
      "Database '", dbname, "' restored from '", entry$filename, "'."
    ))
    invisible(.index_row(filepath, dbname, entry$version))
  }
)

#' @rdname do_backup
#' @aliases do_restore,character-method
#' @exportMethod do_restore
setMethod(
  "do_restore", signature(conn = "character"),
  function(conn, filepath = ".", dbname, version = NULL, check = TRUE,
           overwrite = FALSE, ...) {
    if (missing(dbname)) {
      dbname <- tools::file_path_sans_ext(basename(conn))
    }
    entry <- .select_entry(.read_index(filepath), dbname, version, filepath)
    backend <- .backends[[entry$backend]]
    if (is.null(backend) || !backend$file_based) {
      stop(paste0(
        "Version ", entry$version, " of '", dbname, "' is a backup of a ",
        entry$backend, " database, which can only be restored into a ",
        "connection."
      ))
    }
    if (file.exists(conn) && !overwrite) {
      stop(paste0(
        "The file '", conn, "' already exists. Use 'overwrite = TRUE' ",
        "to replace it."
      ))
    }
    file <- .verified_file(entry, filepath, check)
    # Write next to the target first, so a failed copy keeps the old file
    tmp <- tempfile(pattern = ".divdb-restore-", tmpdir = dirname(conn))
    on.exit(unlink(tmp))
    if (!file.copy(file, tmp) || !file.rename(tmp, conn)) {
      stop(paste0("The file '", conn, "' could not be written."))
    }
    # Journal files of the replaced database would corrupt the restored one
    unlink(paste0(conn, c(".wal", "-wal", "-shm", "-journal")))
    message(paste0(
      "Database file '", conn, "' restored from '", entry$filename, "'."
    ))
    invisible(.index_row(filepath, dbname, entry$version))
  }
)
