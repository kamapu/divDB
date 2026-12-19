# divDB 0.3.0

### New features

- A new function `delete_rows()`.
- New set of helper functions.
- `do_backup()` and `do_restore()` rewritten as S4 methods for database
  connections, with semantically versioned backups listed in a YAML index
  per folder (`divdb-backups.yaml`), read by the new function
  `backup_index()`.
- Backups of DuckDB and SQLite databases, besides PostgreSQL.

### Improvements

- Package **taxlist** is no longer required.
- Arguments of `delete_rows()` renamed from `x` and `y` to `conn` and `df`,
  as in the other functions modifying tables.
- The `dbSendQuery()` method for `sql` objects is deprecated in favour of
  `run_sql()`.
- Documentation revised for language and consistency.
- S3 methods converted to S4.
- All connections set to **DBIConnection** class.
- Arguments for `name` in functions applying SQL is now handled as **DBI::Id()** class.

### Bug fixes

- The PostgreSQL password is no longer visible in the command line of
  `pg_dump` and `pg_restore`, and failures of these programs are reported.
- Wrong conversion of classes **Date** and **POSIXt** to character solved.
- Problems solved in function `get_precision()`.

# divDB 0.2.0

### New features

- Functions `do_backup()` and `do_restore()` have a new argument **password**
  to override keyring request.

### Improvements

- `credentials()` may not show a popup window when all parameters (dbname, user
  and password) are explicitly provided in the function's call.
- Function `add_columns()` will alternativelly use keyring or a connection.

# divDB 0.1.11

### Bug fixes

- `do_character()` now applies to **POSIX\*** classes.


# divDB 0.1.10

### Bug fixes

- f_stamp in `do_backup()` was passed to `Sys.Date()` instead of `Sys.time()`.

# divDB 0.1.9

### New features

- A `c()` method for class `c("sql", "character")`.

# divDB 0.1.8 

### New features

- New function `disconnect_db()` to disconnect database connections.
- New funciton `new_sql()` to create empty `sql` objects.
- Coercion of `character` vectors to `sql` using either `new_sql()` or 
  `as(x, "sql")`.
- A series of functions writing sql statements independent of a database
  connection.
- New function `delete_credentials()` to unset stored credentials.

### Improvements

- Function `credentials()` is using package **keyring**.
- Timestamps in backups written by `do_backup()` can be suppressed by setting
  `f_timestamp = FALSE`. 

### Bug fixes

- Function `write_sql()` is now using `writeLines()` instead of `writeBin()`.
- Some issues solved with `print.sql()`.

### Bug fixes

- Error in `update_data()` when using a character vector as key value.

# divDB 0.1.2

### Improvements

- Functions `add_columns()`, `insert_rows()`, `update_data()`, and
  `update_rows()` produce sql scripts and invisible objects.
- Documentation adapted to new check rules.

# divDB 0.1.0

### New features

- First release!
