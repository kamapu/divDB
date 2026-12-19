

<!-- README.md is generated from README.qmd. Please edit that file -->

<!-- Use snippet 'render_markdown' for it -->

# divDB

This package provides basic utilities to update tables (relations) in
relational databases. Most of the functions are used with
PostgreSQL/PostGIS databases, while the tests run on DuckDB, which
requires no database server.

An important concept behind this package is that SQL commands can be
written beforehand (write first, run later), so they can be reviewed,
saved as scripts and executed in other clients.

## Installation

Install the development version from GitHub with **pak**:

``` r
# install.packages("pak")
pak::pak("kamapu/divDB")
```
