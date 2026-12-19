library(devtools)
library(styler)
library(lintr)
library(covr)
library(quarto)

# Clean session
rm(list = ls())

# Clean folder
unlink(file.path("build-pkg", list.files("build-pkg", ".tar.gz")))
unlink(file.path("build-pkg", list.files("build-pkg", ".pdf")))

# Write data
## source("data-raw/create-data.R")

# re-style scripts
style_pkg()

# write documentation
document()

# Build and check package
pkg_loc <- build(path = "build-pkg", args = "--resave-data")
check_built(path = pkg_loc)

# Additions

# lint
lint_dir(path = "R")

# coverage
report()

# Post-Test --------------------------------------------------------------------

# Render README
quarto_render("README.qmd")

# write manual
build_manual(path = "build-pkg")

# install
install()
