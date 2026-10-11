# Fit K=47 from reconstructed texts and check compatibility with reference evidence.
# Numerical settings are preserved: seed=47, max.em.its=750, init.type="LDA".
# A refit is not guaranteed to reproduce the manuscript model.
# Run from repository root: Rscript code/topic-modeling/refit-and-tables.R

suppressPackageStartupMessages(library(stm))
source("code/topic-modeling/loading.R")
source("code/topic-modeling/modeling.R")

data_dir <- "generated"
ref_dir <- "data/stm-perspectives/047-topics"
out_dir <- "generated/stm-perspectives/047-topics"
formula  <- as.formula("~year+avg_citation_count+year*avg_citation_count")
K <- 47
M <- 10   # number of top words for semantic coherence

# Original topic labels; the gate checks reference topic numbering.
topic_labs <- c("survey studies","customer satisfaction and loyalty","data mining",
  "attitudes and behavior","statistical methods","economic performance",
  "clustering techniques","datasets","customer relationship management",
  "employee engagement","classification performance","structural equation modeling",
  "comparing performance","social network analysis","sales forecasting",
  "rule-based learning","service quality","survival modeling","ensemble learning",
  "decision modeling","acquisition and retention value","probabilistic modeling",
  "natural language processing","attributes","gaming industry","tourism and hospitality",
  "pricing strategy","e-commerce industry","customer segmentation","image and brand",
  "value creation","cloud infrastructure","strategic orientation","feature selection",
  "loyalty program","supply-chain","customer retention","purchasing behavior",
  "mobile services","support vector machines","neural networks","data and modeling",
  "telco industry","switching behavior","class imbalance","churn analysis and prediction",
  "banking industry")

cat("== [1] Loading data ==\n")
processed <- get_data(data_dir)
doc <- processed$documents; voc <- processed$vocab; meta <- processed$meta

cat("== [2] Fitting K=47 (seed=47, max.em.its=750, init.type=LDA) ==\n")
t0 <- Sys.time()
stm_model <- stm(documents=doc, vocab=voc, data=meta, prevalence=formula,
                 verbose=FALSE, K=K, seed=K, max.em.its=750, init.type="LDA")
cat("   fit time:", format(Sys.time()-t0, digits=2), "\n")

# ---------------------------------------------------------------------------
# [3] VERIFICATION GATE — does the re-fit reproduce the committed model?
# ---------------------------------------------------------------------------
sc <- semanticCoherence(stm_model, doc, M=M)   # explicit M=10
ex <- exclusivity(stm_model)
N  <- stm_model$settings$dim$N
V  <- stm_model$settings$dim$V
tgt <- list(N=545L, V=2440L, sc=-26.743503, ex=9.710748)  # [src: 047-topics/_summary.txt]

cat("\n=== GATE REPORT (re-fit vs committed _summary.txt) ===\n")
cat(sprintf("   N docs     : %d            (target %d)\n", N, tgt$N))
cat(sprintf("   V vocab    : %d           (target %d)\n", V, tgt$V))
cat(sprintf("   mean s.coh : %.6f   (target %.6f)  [M=%d]\n", mean(sc), tgt$sc, M))
cat(sprintf("   mean exclus: %.6f      (target %.6f)\n", mean(ex), tgt$ex))
gate_ok <- (N==tgt$N) && (V==tgt$V) &&
  isTRUE(all.equal(mean(sc), tgt$sc, tolerance=1e-4)) &&
  isTRUE(all.equal(mean(ex), tgt$ex, tolerance=1e-4))

# Top-word agreement vs committed 1a-representative-words.csv (prob rows)
wcmp <- tryCatch({
  neww <- get_stm_words(stm_model)
  neww <- neww[neww$metric=="prob", c("topic_number","token_1","token_2","token_3","token_4","token_5")]
  oldw <- read.csv(file.path(ref_dir,"1a-representative-words.csv"), stringsAsFactors=FALSE)
  oldw <- oldw[oldw$metric=="prob", c("topic_number","token_1","token_2","token_3","token_4","token_5")]
  m <- merge(neww, oldw, by="topic_number", suffixes=c(".new",".old"))
  same <- mean(mapply(function(a,b) identical(a,b),
            m[,paste0("token_",1:5,".new")], m[,paste0("token_",1:5,".old")]))
  cat(sprintf("   top-word match (prob, tokens 1-5): %.1f%% of word-rank columns identical across all topics\n", 100*same))
  same
}, error=function(e){ cat("   top-word compare skipped:", conditionMessage(e), "\n"); NA })

cat("   GATE:", if (gate_ok) "PASS — matches reference dimensions and mean quality metrics" else
                              "*** CHECK MANUALLY — values differ ***", "\n")
if (!isTRUE(gate_ok) || !isTRUE(wcmp == 1)) {
  stop("Reference model or top-word check failed; no outputs written")
}

# ---------------------------------------------------------------------------
# [4] Fitted objects are saved after table construction at the end of this script.
# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# [5] estimateEffect — seeded + nsims=500 so SEs/p-values are reproducible
#     (original code did not seed this). Point estimates are stable regardless.
# ---------------------------------------------------------------------------
cat("== [5] estimateEffect (uncertainty=Global, nsims=500) ==\n")
set.seed(47)
ee <- estimateEffect(1:K ~ year+avg_citation_count+year*avg_citation_count,
                     stm_model, meta=meta, documents=doc,
                     uncertainty="Global", nsims=500)

# tidy per-topic coefficient table from summary(ee)$tables  ----------------
get_effect_table <- function(ee, labs=NULL){
  s <- summary(ee)
  keep <- c("year","avg_citation_count","year:avg_citation_count")
  out <- do.call(rbind, lapply(seq_along(s$tables), function(k){
    tb <- as.data.frame(s$tables[[k]]); tb$term <- rownames(tb); tb$topic_number <- k; tb
  }))
  names(out)[1:4] <- c("estimate","se","t","p")
  if(!is.null(labs)) out$label <- labs[out$topic_number]
  out$sig <- cut(out$p, c(-Inf,.001,.01,.05,.1,Inf),
                 labels=c("***","**","*",".","ns"), right=TRUE)
  out <- out[out$term %in% keep,
             c("topic_number","label","term","estimate","se","t","p","sig")]
  rownames(out) <- NULL; out
}
eff <- get_effect_table(ee, topic_labs)

focal <- c("classification performance","economic performance","mobile services",
           "ensemble learning","class imbalance","banking industry","gaming industry")

# These uncentered coefficients are intermediate results. In particular, the
# citation coefficient is evaluated at year zero. Use effects-recompute.R for
# centered coefficients and full method-of-composition contrast intervals.
dir.create(out_dir, recursive=TRUE, showWarnings=FALSE)
cat("\n=== FOCAL REGRESSION (key terms) ===\n")
print(eff[eff$label %in% focal,], row.names=FALSE)
saveRDS(stm_model, file.path(out_dir,"model-K47.rds"))
saveRDS(ee, file.path(out_dir,"ee-K47.rds"))
write.csv(eff, file.path(out_dir,"prevalence-regression-full.csv"), row.names=FALSE)
write.csv(eff[eff$label %in% focal,], file.path(out_dir,"prevalence-regression-focal.csv"),
          row.names=FALSE)
write.csv(data.frame(topic_number=1:K, label=topic_labs,
                     semantic_coherence=sc, exclusivity=ex),
          file.path(out_dir,"coherence-by-topic.csv"), row.names=FALSE)
cat("\n=== files written to", out_dir, "===\n")
print(c("model-K47.rds","ee-K47.rds","prevalence-regression-full.csv",
        "prevalence-regression-focal.csv","coherence-by-topic.csv"))
cat("\n__REFIT_TABLES_DONE__ gate_ok=", gate_ok, "\n")
