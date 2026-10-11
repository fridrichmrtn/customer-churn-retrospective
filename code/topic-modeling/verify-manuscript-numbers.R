# Read-only comparison of a generated model with supplied reference prevalence.
# Requires a successful refit-and-tables.R run; no model is distributed.
# Coherence is echoed from reference evidence, not recomputed by this script.
# Run from repository root: Rscript --vanilla code/topic-modeling/verify-manuscript-numbers.R

suppressMessages(library(stm))

ref_dir <- "data/stm-perspectives/047-topics"
topics_dir <- "generated/stm-perspectives/047-topics"
if (!file.exists(file.path(topics_dir, "model-K47.rds")))
  stop("Missing generated model; run refit-and-tables.R first")

# --- canonical topic labels (verbatim from docs/modeling-report.Rmd) ------------------
topic_labs <- c("survey studies","customer satisfaction and loyalty","data mining",
  "attitudes and behavior","statistical methods","economic performance","clustering techniques",
  "datasets","customer relationship management","employee engagement","classification performance",
  "structural equation modeling","comparing performance","social network analysis","sales forecasting",
  "rule-based learning","service quality","survival modeling","ensemble learning","decision modeling",
  "acquisition and retention value","probabilistic modeling","natural language processing","attributes",
  "gaming industry","tourism and hospitality","pricing strategy","e-commerce industry",
  "customer segmentation","image and brand","value creation","cloud infrastructure",
  "strategic orientation","feature selection","loyalty program","supply-chain","customer retention",
  "purchasing behavior","mobile services","support vector machines","neural networks","data and modeling",
  "telco industry","switching behavior","class imbalance","churn analysis and prediction","banking industry")

# --- load the saved model (handle either a bare stm object or a list wrapper) -------------
obj <- readRDS(file.path(topics_dir, "model-K47.rds"))
mod <- if (!is.null(obj$theta)) obj else if (!is.null(obj$model)) obj$model else obj
stopifnot(!is.null(mod$theta), !is.null(mod$vocab))

N <- nrow(mod$theta); K <- ncol(mod$theta); V <- length(mod$vocab)
stopifnot(N == 545L, K == 47L, V == 2440L, K == length(topic_labs))

cat("================ MODEL DIMENSIONS ================\n")
cat(sprintf("N documents : %d\n", N))
cat(sprintf("V vocabulary: %d\n", V))
cat(sprintf("K topics    : %d\n", K))

# --- mean exclusivity from the model (no documents needed) --------------------------------
excl <- tryCatch(mean(exclusivity(mod, M = 10, frexw = 0.7)), error = function(e) NA_real_)
stopifnot(is.finite(excl), abs(excl - 9.710748) < 1e-6)
cat(sprintf("mean exclusivity (M=10): %.6f\n", excl))

# --- coherence echoed from committed artifact (needs documents to recompute) --------------
sm <- tryCatch(readLines(file.path(ref_dir, "_summary.txt")), error = function(e) character(0))
cat("coherence (M=10): -26.7435 from _summary.txt / coherence-M-sweep.csv\n")
if (length(sm)) { cat("--- _summary.txt ---\n"); cat(sm, sep = "\n"); cat("\n") }

# --- prevalence = colMeans(theta) ---------------------------------------------------------
prev <- colMeans(mod$theta)
df <- data.frame(topic_index = seq_len(K), label = topic_labs,
                 prevalence = prev, pct = round(100 * prev, 2),
                 stringsAsFactors = FALSE)
df <- df[order(-df$prevalence), ]

cat("\n================ TOP-15 TOPIC PREVALENCE (colMeans theta) ================\n")
print(head(df, 15), row.names = FALSE)

focal <- c("customer retention", "data mining", "churn analysis and prediction")
cat("\n================ FOCAL TOPIC PREVALENCE ================\n")
for (lab in focal) {
  r <- df[df$label == lab, ]
  cat(sprintf("  %-32s topic %2d  =  %.2f%%\n", lab, r$topic_index, r$pct))
}
cat("  (manuscript states: customer retention 5.8%, data mining ~4.0%, churn analysis ~3.8%)\n")

# --- label<->index integrity: top words for the focal + citation topics -------------------
# NOTE: in stm 1.3.6 labelTopics() returns FULL K-row matrices; index by the ACTUAL topic
# number (lt$frex[ti, ]), not by position within a requested subset.
cat("\n================ LABEL <-> INDEX INTEGRITY (top FREX words) ================\n")
check_idx <- c(37, 3, 46, 6, 11, 19, 25, 39, 45, 47)  # retention, data mining, churn, econ, class, ensemble, gaming, mobile, imbalance, banking
lt <- labelTopics(mod, n = 8)
for (ti in check_idx) {
  cat(sprintf("  T%-2d %-32s : %s\n", ti, topic_labs[ti], paste(lt$frex[ti, ], collapse = ", ")))
}

# --- verify the existing machine-readable evidence without overwriting it ------------------
out <- file.path(ref_dir, "manuscript-number-check.csv")
saved <- read.csv(out, stringsAsFactors = FALSE)
actual <- df[order(df$topic_index), ]
stopifnot(identical(saved$topic_index, actual$topic_index),
          identical(saved$label, actual$label),
          isTRUE(all.equal(saved$prevalence, actual$prevalence, tolerance = 1e-12)),
          identical(saved$pct, actual$pct))
cat(sprintf("\nPASS: saved prevalence evidence matches %s; no files written\n", out))
cat("================ DONE ================\n")
