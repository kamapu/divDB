get_precision(iris$Sepal.Length)

## Precision and scale taken from different values
get_precision(c(1.2345, 123.4))

## Use it to write the data type of a column
p <- get_precision(c(-0.25, 1500.5))
paste0("numeric(", p["precision"], ",", p["scale"], ")")
