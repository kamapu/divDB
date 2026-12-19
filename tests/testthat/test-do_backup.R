# Tests for the backup index, do_backup(), do_restore() and backup_index().

local_folder <- function(env = parent.frame()) {
  folder <- withr::local_tempdir(.local_envir = env)
  folder
}

local_sqlite <- function(path = ":memory:", env = parent.frame()) {
  testthat::skip_if_not_installed("RSQLite")
  con <- DBI::dbConnect(RSQLite::SQLite(), path)
  withr::defer(DBI::dbDisconnect(con), envir = env)
  con
}

# Connection to a DuckDB file, closed by the caller.
duckdb_file <- function(path) {
  testthat::skip_if_not_installed("duckdb")
  drv <- if ("shared_home" %in% names(formals(duckdb::duckdb))) {
    duckdb::duckdb(dbdir = path, shared_home = FALSE)
  } else {
    duckdb::duckdb(dbdir = path)
  }
  DBI::dbConnect(drv)
}

test_that("versions are raised as requested", {
  expect_identical(.next_version(character()), "0.1.0")
  expect_identical(.next_version(character(), version = "2.0.0"), "2.0.0")
  v <- c("1.9.3", "1.10.2", "1.2.7")
  expect_identical(.next_version(v), "1.10.3")
  expect_identical(.next_version(v, bump = "minor"), "1.11.0")
  expect_identical(.next_version(v, bump = "major"), "2.0.0")
  expect_identical(.next_version(v, version = "1.10.10"), "1.10.10")
  expect_error(.next_version(v, version = "1.10.2"), "not newer")
  expect_error(.next_version(v, version = "1.10"), "semantic version")
})

test_that("an empty folder has an empty index", {
  folder <- local_folder()
  out <- backup_index(folder)
  expect_identical(nrow(out), 0L)
  expect_named(out, c(
    "dbname", "version", "filename", "created", "backend",
    "server_version", "md5", "status"
  ))
})

test_that("index is written with quoted versions and read back", {
  folder <- local_folder()
  index <- list(backups = list(db = list(list(
    version = "1.10.0", filename = "db_v1.10.0.sqlite",
    created = "2026-12-18T14:03:11+0100", backend = "sqlite",
    server_version = "3.5", md5 = NULL
  ))))
  .write_index(index, folder)
  text <- readLines(file.path(folder, "divdb-backups.yaml"))
  expect_true("divdb_index: 1" %in% text)
  expect_true(any(grepl("version: [\"']1\\.10\\.0[\"']", text)))
  expect_true(any(grepl("server_version: [\"']3\\.5[\"']", text)))
  expect_identical(.read_index(folder)$backups$db[[1]]$version, "1.10.0")
  # No temporary files are left
  expect_identical(
    list.files(folder, all.files = TRUE, no.. = TRUE),
    "divdb-backups.yaml"
  )
})

test_that("unquoted versions edited by hand are rejected", {
  folder <- local_folder()
  writeLines(c(
    "divdb_index: 1", "backups:", "  db:", "  - version: 1.10",
    "    filename: db_v1.10.sqlite"
  ), file.path(folder, "divdb-backups.yaml"))
  expect_error(backup_index(folder), "Invalid version")
})

test_that("invalid database names are rejected", {
  con <- local_sqlite()
  expect_error(
    do_backup(con, local_folder(), dbname = "../x"), "'dbname'"
  )
  expect_error(do_backup(con, local_folder()), "in-memory")
})

test_that("SQLite backups are versioned, listed and restored", {
  folder <- local_folder()
  con <- local_sqlite()
  DBI::dbWriteTable(con, "plots", data.frame(id = 1:2))
  expect_message(
    out <- do_backup(con, folder, dbname = "plots"),
    "version 0.1.0"
  )
  expect_identical(out$filename, "plots_v0.1.0.sqlite")
  expect_identical(out$backend, "sqlite")
  expect_identical(out$status, "ok")
  DBI::dbWriteTable(con, "plots", data.frame(id = 1:3), overwrite = TRUE)
  suppressMessages(do_backup(con, folder, dbname = "plots"))
  DBI::dbWriteTable(con, "other", data.frame(x = 1))
  suppressMessages(do_backup(con, folder, dbname = "plots", bump = "major"))
  idx <- backup_index(folder)
  expect_identical(idx$version, c("0.1.0", "0.1.1", "1.0.0"))
  expect_true(all(idx$status == "ok"))
  expect_match(idx$created, "^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}")

  # Restoring the latest version into a connection
  target <- local_sqlite()
  DBI::dbWriteTable(target, "junk", data.frame(y = 1))
  out <- suppressMessages(do_restore(target, folder, dbname = "plots"))
  expect_identical(out$version, "1.0.0")
  expect_setequal(DBI::dbListTables(target), c("other", "plots"))

  # Restoring a given version into a file
  file <- file.path(withr::local_tempdir(), "plots.sqlite")
  suppressMessages(do_restore(file, folder, version = "0.1.1"))
  con2 <- local_sqlite(file)
  expect_identical(nrow(DBI::dbReadTable(con2, "plots")), 3L)
  expect_error(do_restore(file, folder), "overwrite")
})

test_that("two databases share one folder", {
  folder <- local_folder()
  a <- local_sqlite()
  b <- local_sqlite()
  DBI::dbWriteTable(a, "t", data.frame(x = 1))
  DBI::dbWriteTable(b, "t", data.frame(x = 2))
  suppressMessages({
    do_backup(a, folder, dbname = "a")
    do_backup(b, folder, dbname = "b", version = "3.0.0")
    do_backup(a, folder, dbname = "a")
  })
  idx <- backup_index(folder)
  expect_identical(idx$dbname, c("a", "a", "b"))
  expect_identical(idx$version, c("0.1.0", "0.1.1", "3.0.0"))
  expect_identical(nrow(backup_index(folder, "b")), 1L)
})

test_that("missing, unregistered and modified files are detected", {
  folder <- local_folder()
  con <- local_sqlite()
  DBI::dbWriteTable(con, "t", data.frame(x = 1))
  suppressMessages({
    do_backup(con, folder, dbname = "db")
    do_backup(con, folder, dbname = "db")
  })
  file.remove(file.path(folder, "db_v0.1.0.sqlite"))
  file.create(file.path(folder, "db_v0.0.9.sqlite"))
  idx <- backup_index(folder)
  expect_identical(idx$version, c("0.0.9", "0.1.0", "0.1.1"))
  expect_identical(idx$status, c("unregistered", "missing", "ok"))
  expect_error(
    do_restore(con, folder, dbname = "db", version = "0.1.0"), "missing"
  )
  # A file with the name of the next backup but not in the index
  file.create(file.path(folder, "db_v0.1.2.sqlite"))
  expect_error(do_backup(con, folder, dbname = "db"), "already exists")
  expect_identical(nrow(backup_index(folder, "db")), 4L)
  # Modified backup file
  cat("x", file = file.path(folder, "db_v0.1.1.sqlite"), append = TRUE)
  expect_error(do_restore(con, folder, dbname = "db"), "checksum")
})

test_that("backups are not restored into another kind of database", {
  skip_if_not_installed("duckdb")
  folder <- local_folder()
  con <- local_sqlite()
  DBI::dbWriteTable(con, "t", data.frame(x = 1))
  suppressMessages(do_backup(con, folder, dbname = "db"))
  expect_error(
    do_restore(local_duckdb(), folder, dbname = "db"),
    "sqlite database"
  )
  expect_error(do_restore(con, folder, dbname = "other"), "no backups")
  expect_error(
    do_restore(con, folder, dbname = "db", version = "9.9.9"),
    "no backup"
  )
})

test_that("DuckDB backups are written and restored", {
  folder <- local_folder()
  path <- file.path(withr::local_tempdir(), "veg.duckdb")
  con <- duckdb_file(path)
  DBI::dbWriteTable(con, "plots", data.frame(id = 1:3))
  DBI::dbExecute(con, "CREATE VIEW big AS SELECT * FROM plots WHERE id > 1")
  out <- suppressMessages(do_backup(con, folder))
  expect_identical(out$dbname, "veg")
  expect_identical(out$filename, "veg_v0.1.0.duckdb")
  expect_identical(out$backend, "duckdb")

  # Into an empty in-memory database
  mem <- local_duckdb()
  suppressMessages(do_restore(mem, folder, dbname = "veg"))
  expect_identical(nrow(DBI::dbReadTable(mem, "big")), 2L)
  expect_error(do_restore(mem, folder, dbname = "veg"), "not empty")

  # Into the database file
  DBI::dbExecute(con, "DROP VIEW big")
  DBI::dbExecute(con, "DROP TABLE plots")
  DBI::dbDisconnect(con, shutdown = TRUE)
  suppressMessages(do_restore(path, folder, overwrite = TRUE))
  con2 <- duckdb_file(path)
  expect_identical(nrow(DBI::dbReadTable(con2, "plots")), 3L)
  DBI::dbDisconnect(con2, shutdown = TRUE)
})

test_that("failed backups leave neither files nor index entries", {
  folder <- local_folder()
  con <- local_sqlite()
  DBI::dbWriteTable(con, "t", data.frame(x = 1))
  suppressMessages(do_backup(con, folder, dbname = "db"))
  local_mocked_bindings(
    .get_backend = function(conn) {
      b <- .backends$sqlite
      b$dump <- function(conn, file, ...) {
        writeLines("partial", file)
        stop("disk full")
      }
      b
    }
  )
  expect_error(do_backup(con, folder, dbname = "db"), "disk full")
  expect_identical(backup_index(folder)$version, "0.1.0")
  expect_false(file.exists(file.path(folder, "db_v0.1.1.sqlite")))
})

test_that("unsupported connections give an informative error", {
  expect_error(.get_backend(structure(list(), class = "foo")), "'foo'")
})

test_that("PostgreSQL backups are written and restored", {
  # Runs only against a test database named in DIVDB_TEST_PG, as
  # 'dbname:user', with the password set by credentials().
  spec <- Sys.getenv("DIVDB_TEST_PG")
  skip_if(spec == "", "DIVDB_TEST_PG not set")
  spec <- strsplit(spec, ":", fixed = TRUE)[[1]]
  con <- connect_db(spec[1], spec[2], pkg = "RPostgres")
  withr::defer(DBI::dbDisconnect(con))
  folder <- local_folder()
  out <- suppressMessages(do_backup(con, folder))
  expect_identical(out$backend, "postgres")
  expect_match(out$filename, "\\.backup$")
  out <- suppressMessages(do_restore(con, folder))
  expect_identical(out$version, "0.1.0")
})
