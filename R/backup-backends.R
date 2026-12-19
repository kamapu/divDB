# Backends for do_backup() and do_restore().
#
# Each backend is a list with these elements:
#
#   name            Name written to the backup index ('backend').
#   fext            Extension of the backup files, with the leading dot.
#   file_based      TRUE if a backup is a complete database file, which can be
#                   restored by copying it to the path of a database.
#   matches(conn)   TRUE if 'conn' is a connection to this kind of database.
#   dbname(conn)    Default name of the database, used in file names and as
#                   key in the backup index.
#   server_version(conn)
#                   Version of the database engine.
#   dump(conn, file, ...)
#                   Write a backup of the database to 'file'.
#   restore(conn, file, ...)
#                   Restore the backup in 'file' into the connected database.
#
# To support a further kind of database, write such a list and add it to
# .backends below. Connection classes of packages in 'Suggests' are tested by
# name, so they need not be installed.

# Is 'conn' of a class named 'class_name'? FALSE if the class is not defined.
.is_class <- function(conn, class_name) {
  isTRUE(tryCatch(methods::is(conn, class_name), error = function(e) FALSE))
}

# PostgreSQL ------------------------------------------------------------------

# Connection details of a PostgreSQL connection (RPostgres or RPostgreSQL).
.pg_info <- function(conn) {
  info <- DBI::dbGetInfo(conn)
  list(
    dbname = info$dbname,
    host = if (is.null(info$host) || info$host == "") {
      "localhost"
    } else {
      info$host
    },
    port = as.character(if (is.null(info$port)) "5432" else info$port),
    user = if (is.null(info$username)) info$user else info$username
  )
}

# Password for PostgreSQL command-line tools.
.pg_password <- function(dbname, user, password = NULL) {
  if (!is.null(password)) {
    return(password)
  }
  tryCatch(keyring::key_get(service = dbname, username = user),
    error = function(e) {
      stop(paste0(
        "A password for database '", dbname, "' and user '", user,
        "' is not yet set\n  Use credentials() to set it."
      ))
    }
  )
}

# Path to a PostgreSQL command-line tool.
.pg_tool <- function(tool, path_psql = NULL) {
  path <- if (is.null(path_psql)) {
    Sys.which(tool)[[1]]
  } else {
    file.path(path_psql, tool)
  }
  if (path == "" || !file.exists(path)) {
    stop(paste0(
      "The program '", tool, "' was not found. Install the PostgreSQL ",
      "client tools or set 'path_psql'."
    ))
  }
  path
}

# Run a PostgreSQL tool. The password is passed in the environment variable
# PGPASSWORD, which unlike the command line is not visible to other users.
.pg_run <- function(tool, args, info, password = NULL, path_psql = NULL) {
  cmd <- .pg_tool(tool, path_psql)
  password <- .pg_password(info$dbname, info$user, password)
  old <- Sys.getenv("PGPASSWORD", unset = NA)
  on.exit(if (is.na(old)) {
    Sys.unsetenv("PGPASSWORD")
  } else {
    Sys.setenv(PGPASSWORD = old)
  })
  Sys.setenv(PGPASSWORD = password)
  args <- c(
    "--host", shQuote(info$host), "--port", shQuote(info$port),
    "--username", shQuote(info$user), args
  )
  status <- suppressWarnings(system2(cmd, args))
  if (!identical(as.integer(status), 0L)) {
    stop(paste0("'", tool, "' failed with exit status ", status, "."))
  }
  invisible(status)
}

.backend_postgres <- list(
  name = "postgres",
  fext = ".backup",
  file_based = FALSE,
  matches = function(conn) {
    .is_class(conn, "PqConnection") ||
      .is_class(conn, "PostgreSQLConnection")
  },
  dbname = function(conn) .pg_info(conn)$dbname,
  server_version = function(conn) {
    DBI::dbGetQuery(conn, "SHOW server_version")[[1]]
  },
  dump = function(conn, file, password = NULL, path_psql = NULL,
                  opts = character(), ...) {
    info <- .pg_info(conn)
    .pg_run("pg_dump", c(
      "--format=custom", paste0("--file=", shQuote(file)), opts,
      shQuote(info$dbname)
    ), info, password, path_psql)
  },
  restore = function(conn, file, password = NULL, path_psql = NULL,
                     opts = c("--clean", "--if-exists"), ...) {
    info <- .pg_info(conn)
    .pg_run("pg_restore", c(
      opts, "--dbname", shQuote(info$dbname), shQuote(file)
    ), info, password, path_psql)
  }
)

# DuckDB ----------------------------------------------------------------------

# Objects created by the user in the connected DuckDB database.
.duckdb_n_objects <- function(conn) {
  DBI::dbGetQuery(conn, paste(
    "SELECT (SELECT count(*) FROM duckdb_tables()",
    "WHERE database_name = current_database() AND NOT internal) +",
    "(SELECT count(*) FROM duckdb_views()",
    "WHERE database_name = current_database() AND NOT internal) AS n"
  ))$n
}

.backend_duckdb <- list(
  name = "duckdb",
  fext = ".duckdb",
  file_based = TRUE,
  matches = function(conn) .is_class(conn, "duckdb_connection"),
  dbname = function(conn) {
    db <- DBI::dbGetQuery(conn, "SELECT current_database() AS db")$db
    if (db == "memory") NULL else db
  },
  server_version = function(conn) {
    sub("^v", "", DBI::dbGetQuery(conn, "SELECT version() AS v")$v)
  },
  # Copy all objects into a new database file
  dump = function(conn, file, ...) {
    db <- DBI::dbGetQuery(conn, "SELECT current_database() AS db")$db
    DBI::dbExecute(conn, paste(
      "ATTACH", DBI::dbQuoteString(conn, file), "AS divdb_backup"
    ))
    on.exit(DBI::dbExecute(conn, "DETACH divdb_backup"))
    DBI::dbExecute(conn, paste(
      "COPY FROM DATABASE", DBI::dbQuoteIdentifier(conn, db),
      "TO divdb_backup"
    ))
  },
  # Copy all objects of the backup into the connected database, which has to
  # be empty.
  restore = function(conn, file, ...) {
    if (.duckdb_n_objects(conn) > 0) {
      stop(paste0(
        "The connected DuckDB database is not empty.\n  Restore into an ",
        "empty database, or pass the path of the database file as 'conn' ",
        "to replace it."
      ))
    }
    db <- DBI::dbGetQuery(conn, "SELECT current_database() AS db")$db
    DBI::dbExecute(conn, paste(
      "ATTACH", DBI::dbQuoteString(conn, file),
      "AS divdb_backup (READ_ONLY)"
    ))
    on.exit(DBI::dbExecute(conn, "DETACH divdb_backup"))
    DBI::dbExecute(conn, paste(
      "COPY FROM DATABASE divdb_backup TO",
      DBI::dbQuoteIdentifier(conn, db)
    ))
  }
)

# SQLite ----------------------------------------------------------------------

.backend_sqlite <- list(
  name = "sqlite",
  fext = ".sqlite",
  file_based = TRUE,
  matches = function(conn) .is_class(conn, "SQLiteConnection"),
  dbname = function(conn) {
    path <- conn@dbname
    if (path %in% c("", ":memory:", "file::memory:")) {
      NULL
    } else {
      tools::file_path_sans_ext(basename(path))
    }
  },
  server_version = function(conn) {
    DBI::dbGetQuery(conn, "SELECT sqlite_version() AS v")$v
  },
  # A consistent copy, also while the database is in use
  dump = function(conn, file, ...) {
    DBI::dbExecute(conn, paste("VACUUM INTO", DBI::dbQuoteString(conn, file)))
  },
  # Replaces the whole content of the connected database
  restore = function(conn, file, ...) {
    backup <- DBI::dbConnect(RSQLite::SQLite(), file,
      flags = RSQLite::SQLITE_RO
    )
    on.exit(DBI::dbDisconnect(backup))
    RSQLite::sqliteCopyDatabase(backup, conn)
  }
)

# Registry --------------------------------------------------------------------

.backends <- list(
  postgres = .backend_postgres,
  duckdb = .backend_duckdb,
  sqlite = .backend_sqlite
)

# Backend for a connection, or an error for unsupported connections.
.get_backend <- function(conn) {
  for (backend in .backends) {
    if (backend$matches(conn)) {
      return(backend)
    }
  }
  stop(paste0(
    "Backups are not supported for connections of class '",
    class(conn)[1], "'.\n  Supported: ",
    paste0(names(.backends), collapse = ", "), "."
  ))
}
