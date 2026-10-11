# Check the actual notebook setup with a tiny cached plot; no corpus or fitting.
# Requires knitr and stm. Run from repository root with Rscript --vanilla.
stopifnot(requireNamespace("knitr", quietly=TRUE), requireNamespace("stm", quietly=TRUE))
lines <- readLines("docs/modeling-report.Rmd")
start <- which(grepl("^```\\{r setup,", lines))
stopifnot(length(start) == 1L)
end <- start + which(lines[(start + 1L):length(lines)] == "```")[1L]
setup <- lines[start:end]

scratch <- tempfile("notebook-paths-")
dir.create(file.path(scratch, "docs"), recursive=TRUE)
dir.create(file.path(scratch, "code/topic-modeling"), recursive=TRUE)
for (name in c("loading.R", "modeling.R")) {
  stopifnot(file.copy(file.path("code/topic-modeling", name),
                     file.path(scratch, "code/topic-modeling", name)))
}
dir.create(file.path(scratch, "generated/notebook"), recursive=TRUE)
input <- file.path(scratch, "docs/path-check.Rmd")
writeLines(c(setup, "", "```{r path-check, cache=TRUE}",
             "stopifnot(identical(normalizePath(getwd()), repo_root),",
             "          exists('get_data'), exists('get_stm_sweep'))",
             "plot(1:3, 1:3)", "```"), input)
knitr::knit(input, output=file.path(scratch, "generated/notebook/path-check.md"),
            envir=new.env(parent=globalenv()), quiet=TRUE)
figures <- list.files(file.path(scratch, "generated/notebook/figures"), recursive=TRUE)
cache <- list.files(file.path(scratch, "generated/notebook/cache"), recursive=TRUE)
stopifnot(length(figures) > 0L, length(cache) > 0L,
          !dir.exists(file.path(scratch, "docs/generated")))
unlink(scratch, recursive=TRUE)
cat("PASS: notebook setup loads sources from docs/; figure and cache paths stay under generated/\n")
