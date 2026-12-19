# Backup index: one YAML file per backup folder, listing every backup written
# by do_backup() in that folder.
#
# Structure of the file:
#
#   divdb_index: 1
#   backups:
#     my_db:
#     - version: '1.10.20'
#       filename: my_db_v1.10.20.backup
#       created: '2026-12-18T14:03:11+0100'
#       backend: postgres
#       server_version: '16.4'
#       md5: 9f2c4e...

# Name of the index file and format version of its content
.index_name <- "divdb-backups.yaml"
.index_format <- 1L

# Fields of an entry, in the order written to the file
.entry_fields <- c(
  "version", "filename", "created", "backend", "server_version",
  "md5"
)

# Pattern of a semantic version
.version_pattern <- "^[0-9]+\\.[0-9]+\\.[0-9]+$"

# Version assigned to the first backup of a database
.first_version <- "0.1.0"

# Path to the index file of a folder.
.index_path <- function(filepath) {
  file.path(filepath, .index_name)
}

# Check a database name, which is used as part of file names.
.check_dbname <- function(dbname) {
  if (!is.character(dbname) || length(dbname) != 1 || is.na(dbname) ||
    !grepl("^[A-Za-z0-9][A-Za-z0-9_.-]*$", dbname)) {
    stop(paste0(
      "Argument 'dbname' has to be a single name containing only ",
      "letters, digits, '_', '.' or '-'."
    ))
  }
  invisible(dbname)
}

# Read the index of a folder. A missing file is an empty index.
.read_index <- function(filepath) {
  path <- .index_path(filepath)
  if (!file.exists(path)) {
    return(list(divdb_index = .index_format, backups = list()))
  }
  index <- yaml::read_yaml(path)
  if (!is.list(index) || is.null(index$divdb_index)) {
    stop(paste0("File '", path, "' is not a divDB backup index."))
  }
  if (as.integer(index$divdb_index) > .index_format) {
    stop(paste0(
      "File '", path, "' was written by a newer version of divDB ",
      "(index format ", index$divdb_index, ")."
    ))
  }
  if (is.null(index$backups)) {
    index$backups <- list()
  }
  # Validate entries, since the file may have been edited by hand
  for (dbname in names(index$backups)) {
    for (entry in index$backups[[dbname]]) {
      version <- entry$version
      if (!is.character(version) || !grepl(.version_pattern, version)) {
        stop(paste0(
          "Invalid version '", format(version), "' for database '",
          dbname, "' in '", path, "'.\n  Versions have to be quoted ",
          "strings like '1.10.0'."
        ))
      }
    }
  }
  index
}

# Write the index of a folder. The content goes first to a temporary file,
# which then replaces the index, so an interruption does not leave a broken
# index behind.
.write_index <- function(index, filepath) {
  path <- .index_path(filepath)
  # Quote strings that could otherwise be read as numbers or dates
  quoted <- function(x) {
    if (is.null(x)) {
      return(x)
    }
    attr(x, "quoted") <- TRUE
    x
  }
  index$divdb_index <- .index_format
  for (dbname in names(index$backups)) {
    index$backups[[dbname]] <- lapply(index$backups[[dbname]], function(e) {
      e <- e[intersect(.entry_fields, names(e))]
      for (i in c("version", "created", "server_version")) {
        e[i] <- list(quoted(e[[i]]))
      }
      e
    })
  }
  if (length(index$backups) == 0) {
    index$backups <- structure(list(), names = character())
  }
  tmp <- tempfile(pattern = ".divdb-backups-", tmpdir = filepath)
  on.exit(unlink(tmp))
  yaml::write_yaml(index[c("divdb_index", "backups")], tmp)
  if (!file.rename(tmp, path)) {
    stop(paste0("The index file '", path, "' could not be written."))
  }
  invisible(path)
}

# Next version for a backup, given the versions already in the index.
.next_version <- function(versions, version = NULL,
                          bump = c("patch", "minor", "major")) {
  bump <- match.arg(bump)
  latest <- if (length(versions)) {
    max(numeric_version(versions))
  } else {
    NULL
  }
  if (!is.null(version)) {
    version <- as.character(version)
    if (length(version) != 1 || !grepl(.version_pattern, version)) {
      stop(paste0(
        "Argument 'version' has to be a semantic version like ",
        "'1.2.0'."
      ))
    }
    if (!is.null(latest) && numeric_version(version) <= latest) {
      stop(paste0(
        "Version '", version, "' is not newer than the latest backup (",
        "version '", latest, "')."
      ))
    }
    return(version)
  }
  if (is.null(latest)) {
    return(.first_version)
  }
  v <- unlist(latest)
  v <- switch(bump,
    major = c(v[1] + 1, 0, 0),
    minor = c(v[1], v[2] + 1, 0),
    patch = c(v[1], v[2], v[3] + 1)
  )
  paste(v, collapse = ".")
}

# File name of a backup.
.backup_filename <- function(dbname, version, fext) {
  paste0(dbname, "_v", version, fext)
}

# Select an entry of the index: the given version or else the latest one.
.select_entry <- function(index, dbname, version = NULL, filepath = ".") {
  entries <- index$backups[[dbname]]
  if (!length(entries)) {
    stop(paste0(
      "There are no backups of database '", dbname, "' in '",
      filepath, "'."
    ))
  }
  versions <- vapply(entries, function(e) e$version, character(1))
  if (is.null(version)) {
    return(entries[[which.max(numeric_version(versions))]])
  }
  i <- match(as.character(version), versions)
  if (is.na(i)) {
    stop(paste0(
      "There is no backup of database '", dbname, "' with version '",
      version, "' in '", filepath, "'."
    ))
  }
  entries[[i]]
}

#' @name backup_index
#'
#' @title List the backups of a folder
#'
#' @description
#' Backups written by [do_backup()] are listed in the file
#' `divdb-backups.yaml` of the folder holding them.
#' This function reads that file and compares it with the files present in
#' the folder.
#'
#' @param filepath A character value, the path to the folder with backups.
#' @param dbname A character value, the name of a database. If provided, only
#'     backups of this database are listed.
#'
#' @return
#' A data frame with one row per backup and the columns `dbname`, `version`,
#' `filename`, `created`, `backend`, `server_version`, `md5` and `status`.
#' The column `status` is `"ok"` for listed backups whose file is present,
#' `"missing"` for listed backups whose file was deleted or moved, and
#' `"unregistered"` for files named like backups but absent from the index.
#' Rows are sorted by database name and version.
#'
#' @seealso [do_backup()]
#'
#' @author Miguel Alvarez
#'
#' @example examples/do_backup.R
#'
#' @export
backup_index <- function(filepath = ".", dbname = NULL) {
  index <- .read_index(filepath)
  cols <- c("dbname", .entry_fields, "status")
  rows <- list()
  for (db in names(index$backups)) {
    for (e in index$backups[[db]]) {
      row <- lapply(.entry_fields, function(i) {
        if (is.null(e[[i]])) NA_character_ else as.character(e[[i]])
      })
      names(row) <- .entry_fields
      row$dbname <- db
      row$status <- if (file.exists(file.path(filepath, e$filename))) {
        "ok"
      } else {
        "missing"
      }
      rows[[length(rows) + 1]] <- as.data.frame(row[cols])
    }
  }
  # Files named like backups but missing in the index
  pattern <- "^([A-Za-z0-9][A-Za-z0-9_.-]*)_v([0-9]+\\.[0-9]+\\.[0-9]+)(\\..*)?$"
  files <- list.files(filepath, pattern = pattern)
  listed <- vapply(rows, function(r) r$filename, character(1))
  for (f in setdiff(files, listed)) {
    row <- as.list(rep(NA_character_, length(cols)))
    names(row) <- cols
    row$dbname <- sub(pattern, "\\1", f)
    row$version <- sub(pattern, "\\2", f)
    row$filename <- f
    row$status <- "unregistered"
    rows[[length(rows) + 1]] <- as.data.frame(row)
  }
  if (length(rows)) {
    out <- do.call(rbind, rows)
  } else {
    out <- as.data.frame(
      matrix(character(), ncol = length(cols), dimnames = list(NULL, cols))
    )
  }
  if (!is.null(dbname)) {
    out <- out[out$dbname %in% dbname, , drop = FALSE]
  }
  if (nrow(out)) {
    out <- out[order(out$dbname, numeric_version(out$version)), ,
      drop = FALSE
    ]
  }
  rownames(out) <- NULL
  out
}
