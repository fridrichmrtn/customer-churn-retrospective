# Exercise the actual guards and output calls in source order. Numerical
# calculations are not run; failed validation must never reach a file write.
# Run: Rscript --vanilla code/topic-modeling/check-write-gates.R

check_path <- function(script, states, expected_writes) {
  env <- list2env(states, parent = baseenv())
  env$out_dir <- tempdir()
  writes <- character()
  record <- function(object, file, ...) writes <<- c(writes, file)
  env$saveRDS <- record
  env$write.csv <- record
  gates <- c("gate_ok", "wcmp", "g2", "g3_ok")
  err <- tryCatch({
    for (expr in parse(script)) {
      if (!is.call(expr)) next
      name <- as.character(expr[[1]])[1]
      if (name %in% c("saveRDS", "write.csv") ||
          (name == "if" && any(all.vars(expr[[2]]) %in% gates))) {
        eval(expr, env)
      }
    }
    NULL
  }, error = identity)
  if (expected_writes == 0L) {
    stopifnot(inherits(err, "error"), length(writes) == 0L)
  } else {
    if (!is.null(err)) stop(err)
    stopifnot(length(writes) == expected_writes)
  }
}

refit <- "code/topic-modeling/refit-and-tables.R"
effects <- "code/topic-modeling/effects-recompute.R"
check_path(refit, list(gate_ok = TRUE, wcmp = 1), 5L)
for (state in list(list(gate_ok = FALSE, wcmp = 1),
                   list(gate_ok = TRUE, wcmp = 0),
                   list(gate_ok = TRUE, wcmp = NA_real_))) {
  check_path(refit, state, 0L)
}
ok <- list(gate_ok = TRUE, g2 = TRUE, g3_ok = TRUE)
check_path(effects, ok, 4L)
for (gate in names(ok)) {
  for (value in list(FALSE, NA)) {
    state <- ok
    state[gate] <- list(value)
    check_path(effects, state, 0L)
  }
}
cat("PASS: validation failures prevent writes; successful paths retain all outputs\n")
