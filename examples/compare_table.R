# Printing is explicit, since results are not printed inside 'if'
if (requireNamespace("duckdb", quietly = TRUE)) {
  # A table in an in-memory database
  con <- DBI::dbConnect(duckdb::duckdb())
  DBI::dbWriteTable(con, "species", data.frame(
    id = 1:3,
    name = c("Acacia nilotica", "Acacia tortilis", "Ficus sur"),
    status = c("native", "native", NA)
  ))

  # An edited version of the table
  df <- DBI::dbReadTable(con, "species")
  df$status[3] <- "native" # modified value
  df <- df[-2, ] # deleted row
  df[3, ] <- list(4L, "Ficus sycomorus", "native") # added row
  df$height <- c(12.5, 20, 15) # added column

  # Comparison
  comp <- compare_table(con, df, name = "species", key = "id")
  print(comp)

  # SQL commands for selected actions
  print(update_table_sql(comp, actions = c("add_rows", "update_rows")))

  # Apply all changes
  update_table(con, df,
    name = "species", key = "id",
    actions = c(
      "add_cols", "add_rows", "update_rows", "delete_rows",
      "delete_cols"
    )
  )
  print(DBI::dbReadTable(con, "species"))

  DBI::dbDisconnect(con, shutdown = TRUE)
}
