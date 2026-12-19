# Printing is explicit, since results are not printed inside 'if'
if (requireNamespace("duckdb", quietly = TRUE)) {
  # A database file and a folder for its backups
  work <- tempfile("divdb")
  folder <- file.path(work, "backups")
  dir.create(folder, recursive = TRUE)
  db_file <- file.path(work, "plots.duckdb")
  con <- DBI::dbConnect(duckdb::duckdb(), db_file)
  DBI::dbWriteTable(con, "plots", data.frame(id = 1:3, area = c(4, 4, 9)))

  # First backup (version 0.1.0)
  do_backup(con, filepath = folder)

  # Data changed: new patch version (0.1.1)
  DBI::dbExecute(con, "INSERT INTO plots VALUES (4, 16)")
  do_backup(con, filepath = folder)

  # Schema changed: new minor version (0.2.0)
  DBI::dbExecute(con, "ALTER TABLE plots ADD COLUMN slope DOUBLE")
  do_backup(con, filepath = folder, bump = "minor")

  # All backups in the folder
  print(backup_index(folder))

  # Replace the database file by version 0.1.1
  DBI::dbDisconnect(con, shutdown = TRUE)
  do_restore(db_file, filepath = folder, version = "0.1.1", overwrite = TRUE)
  con <- DBI::dbConnect(duckdb::duckdb(), db_file)
  print(DBI::dbReadTable(con, "plots"))
  DBI::dbDisconnect(con, shutdown = TRUE)
}
