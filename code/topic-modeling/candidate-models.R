# Candidate comparison from the ten supplied historical summaries; base R only.
# Scaling here is across these candidates, not the full exploratory K=20:100 grid.
# Run from repository root: Rscript --vanilla code/topic-modeling/candidate-models.R

base_dir <- "data/stm-perspectives"
Ks  <- c(26,29,34,36,43,47,49,53,59,63)
pad <- function(k) sprintf("%03d-topics", k)

parse_summary <- function(k){
  f <- file.path(base_dir, pad(k), "_summary.txt")
  if(!file.exists(f)) return(c(coh=NA, exc=NA, N=NA, V=NA))
  txt <- paste(readLines(f, warn=FALSE), collapse=" ")
  grab <- function(pat){
    m <- regmatches(txt, regexpr(pat, txt))
    if(length(m)==0) return(NA_real_)
    as.numeric(regmatches(m, regexpr("-?[0-9]+\\.?[0-9]*", m)))
  }
  c(coh=grab("coherence is -?[0-9.]+"), exc=grab("exclusivity is -?[0-9.]+"),
    N=grab("[0-9]+ documents"), V=grab("[0-9]+ word"))
}

m  <- t(sapply(Ks, parse_summary))
df <- data.frame(K=Ks, mean_semantic_coherence=m[,"coh"], mean_exclusivity=m[,"exc"],
                 N_docs=m[,"N"], V_vocab=m[,"V"])

# multi-objective scaling identical to plot_stm_sweep(): min-max scale each
# metric across candidates; utopia = (1,1); distance = L2 to utopia.
sl <- function(x){ r <- range(x, na.rm=TRUE); (x-r[1])/(r[2]-r[1]) }
stopifnot(all(is.finite(as.matrix(df))))
df$coherence_scaled  <- sl(df$mean_semantic_coherence)   # higher (less neg) = better
df$exclusivity_scaled<- sl(df$mean_exclusivity)
df$dist_from_utopia  <- sqrt((1-df$exclusivity_scaled)^2 + (1-df$coherence_scaled)^2)

# Pareto non-dominated: no other candidate beats it on BOTH coherence & exclusivity
df$pareto_nondominated <- sapply(seq_len(nrow(df)), function(i)
  !any(df$mean_semantic_coherence > df$mean_semantic_coherence[i] &
       df$mean_exclusivity        > df$mean_exclusivity[i]))
df$selected <- df$K == 47
df <- df[order(df$dist_from_utopia), ]

out <- "generated/stm-perspectives/candidate-models.csv"
dir.create(dirname(out), recursive=TRUE, showWarnings=FALSE)
write.csv(df, out, row.names=FALSE)

cat("=== Candidate-model short-list (sorted by distance-from-utopia) ===\n")
print(df[, c("K","mean_semantic_coherence","mean_exclusivity",
             "dist_from_utopia","pareto_nondominated","selected")], row.names=FALSE)
cat("\nwritten:", out, "\n")
cat("K=47 rank (by utopia distance):", which(df$K==47), "of", nrow(df), "\n")
cat("K=47 Pareto-nondominated:", df$pareto_nondominated[df$K==47], "\n")
