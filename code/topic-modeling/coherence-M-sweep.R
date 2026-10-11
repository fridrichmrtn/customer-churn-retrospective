# Coherence at several top-word counts M for a generated K=47 model.
# Run after refit-and-tables.R, from repository root:
# Rscript code/topic-modeling/coherence-M-sweep.R

suppressPackageStartupMessages(library(stm))
source("code/topic-modeling/loading.R")

model_path <- "generated/stm-perspectives/047-topics/model-K47.rds"
if (!file.exists(model_path)) stop("Run refit-and-tables.R first: ", model_path)
fit <- readRDS(model_path)
processed <- get_data("generated")
doc <- processed$documents

Ms <- c(5,10,15,20,25)
rows <- lapply(Ms, function(M){
  sc <- semanticCoherence(fit, doc, M=M)
  data.frame(M=M, mean_semantic_coherence=mean(sc),
             min=min(sc), max=max(sc), sd=sd(sc))
})
tab <- do.call(rbind, rows)
write.csv(tab, "generated/stm-perspectives/047-topics/coherence-M-sweep.csv", row.names=FALSE)

cat("=== Mean semantic coherence vs M (saved K=47 model) ===\n")
print(tab, row.names=FALSE, digits=6)
cat("__MSWEEP_DONE__\n")
