# Centered topic-prevalence coefficients and full method-of-composition contrasts.
# Main effects are evaluated at the other covariate's sample mean. Intervals
# include both topic-estimation and within-draw regression uncertainty.
# Requires model-K47.rds and ee-K47.rds from refit-and-tables.R.
# Run from repository root: Rscript code/topic-modeling/effects-recompute.R

suppressPackageStartupMessages(library(stm))

ref_dir <- "data/stm-perspectives/047-topics"
out_dir <- "generated/stm-perspectives/047-topics"
for (name in c("model-K47.rds", "ee-K47.rds")) {
  if (!file.exists(file.path(out_dir, name)))
    stop("Missing generated fitted object; run refit-and-tables.R first: ", name)
}
NSIMS_GATE <- 500    # original uncentered effect simulation count
NSIMS_NEW  <- 2000   # finer intervals
SEED       <- 47

model <- readRDS(file.path(out_dir, "model-K47.rds"))
ee_old <- readRDS(file.path(out_dir, "ee-K47.rds"))
labs  <- read.csv(file.path(ref_dir, "coherence-by-topic.csv"), stringsAsFactors = FALSE)$label
K     <- length(ee_old$parameters)
meta  <- ee_old$data           # year, avg_citation_count for the 545 modelled docs

cat(sprintf("env: %s | stm %s\n", R.version.string, packageVersion("stm")))
cat(sprintf("model: K=%d N=%d V=%d seed=%d max.em.its=%d\n",
            model$settings$dim$K, model$settings$dim$N, model$settings$dim$V,
            model$settings$seed, model$settings$convergence$max.em.its))
cat(sprintf("meta: %d rows | year %g..%g (mean %.4f) | cit %.3f..%.3f (mean %.4f)\n\n",
            nrow(meta), min(meta$year), max(meta$year), mean(meta$year),
            min(meta$avg_citation_count), max(meta$avg_citation_count),
            mean(meta$avg_citation_count)))

# tidy coefficient table from summary(ee)$tables ------------------------------
coef_table <- function(ee, labs, terms) {
  s <- summary(ee)
  out <- do.call(rbind, lapply(seq_along(s$tables), function(k) {
    tb <- as.data.frame(s$tables[[k]]); tb$term <- rownames(tb); tb$topic_number <- k; tb
  }))
  names(out)[1:4] <- c("estimate", "se", "t", "p")
  out$label <- labs[out$topic_number]
  out <- out[out$term %in% terms, c("topic_number", "label", "term", "estimate", "se", "t", "p")]
  rownames(out) <- NULL
  out
}

# =============================================================================
# GATE -- is stm 1.3.8 behaviourally equivalent to the 1.3.6 run that produced
# ee-K47.rds?
#
# estimateEffect draws theta from the variational posterior, so its output is
# stochastic: a fixed tolerance would only test whether the RNG stream is
# bit-identical across stm versions, which is not what matters. Instead the gate
# CALIBRATES ITSELF -- it re-runs under a second seed to measure the estimator's
# own seed-to-seed spread, then requires the cross-version difference to sit
# inside that noise floor. Mismatch stops output writes.
# =============================================================================
terms_raw <- c("year", "avg_citation_count", "year:avg_citation_count")
run_raw <- function(seed) {
  set.seed(seed)
  coef_table(estimateEffect(1:K ~ year + avg_citation_count + year * avg_citation_count,
                            model, metadata = meta, uncertainty = "Global",
                            nsims = NSIMS_GATE), labs, terms_raw)
}

cat("== GATE: original uncentered estimateEffect, seed 47 vs saved, calibrated by seed 48 ==\n")
g_new <- run_raw(SEED)
g_alt <- run_raw(SEED + 1)
g_old <- coef_table(ee_old, labs, terms_raw)
stopifnot(identical(g_new[, c("topic_number", "term")], g_old[, c("topic_number", "term")]),
          identical(g_new[, c("topic_number", "term")], g_alt[, c("topic_number", "term")]))

noise   <- max(abs(g_new$estimate - g_alt$estimate))   # within-version, seed 47 vs 48
d_est   <- max(abs(g_new$estimate - g_old$estimate))   # across versions, 1.3.8 vs 1.3.6
d_se    <- max(abs(g_new$se       - g_old$se))
worst_t <- max(abs(g_new$estimate - g_old$estimate) / g_old$se)  # in units of the coef's own SE

cat(sprintf("   within-version noise (seed 47 vs 48) : max |Δ est| = %.3e\n", noise))
cat(sprintf("   across-version (1.3.8 vs saved 1.3.6): max |Δ est| = %.3e  (ratio %.2f)\n",
            d_est, d_est / noise))
cat(sprintf("   max |Δ se| = %.3e | largest shift = %.4f of that coefficient's own SE\n",
            d_se, worst_t))

gate_ok <- (d_est <= noise) && (worst_t < 0.05)
cat("   GATE:", if (gate_ok)
      "PASS -- version difference is inside the estimator's own simulation noise" else
      "*** FAIL -- exceeds simulation noise, STOP and report ***", "\n\n")
if (!gate_ok) {
  stop("__EFFECTS_RECOMPUTE_ABORTED__ gate_ok=FALSE; no outputs written")
}

# =============================================================================
# CENTERED re-run.  Reparameterisation only: year_c = year - mean(year),
# cit_c = avg_citation_count - mean(avg_citation_count).  The centered main
# effect is now the effect at the sample mean of the other covariate, i.e. the
# quantity the marginal contrast already reported.
# =============================================================================
ybar <- mean(meta$year); cbar <- mean(meta$avg_citation_count)
meta_c <- data.frame(year_c = meta$year - ybar, cit_c = meta$avg_citation_count - cbar)

cat(sprintf("== CENTERED re-run (year-%.4f, cit-%.4f; seed=%d, nsims=%d) ==\n",
            ybar, cbar, SEED, NSIMS_NEW))
set.seed(SEED)
ee_c <- estimateEffect(1:K ~ year_c + cit_c + year_c * cit_c,
                       model, metadata = meta_c, uncertainty = "Global", nsims = NSIMS_NEW)

terms_c <- c("year_c", "cit_c", "year_c:cit_c")
eff_c <- coef_table(ee_c, labs, terms_c)
eff_c$term <- factor(eff_c$term, levels = terms_c,
                     labels = c("year (centered)", "avg_citation_count (centered)",
                                "year x avg_citation_count"))
# report each coefficient as an interval too -- the paper interprets intervals, and
# these are the pooled method-of-composition SEs summary.estimateEffect already returns
eff_c$ci_low  <- eff_c$estimate - 1.959964 * eff_c$se
eff_c$ci_high <- eff_c$estimate + 1.959964 * eff_c$se

# =============================================================================
# Marginal effects: change in expected topic proportion across a covariate
# contrast, holding the other covariate at its sample mean (= 0 on the centered
# scale).  NO p-values, NO stars -- the interval is the reported quantity.
#
# The interval is the FULL method of composition, exactly as stm's own
# plot.estimateEffect builds the bands in Figures 8-10: for every theta draw,
# sample coefficient vectors from that draw's normal approximation
# (rmvnorm(mu = est, Sigma = vcov)) and form the contrast. This carries BOTH the
# between-draw topic-estimation variance and the within-draw regression variance.
# The point estimate is still the mean of the per-draw est (unbiased and far
# lower variance than the mean of the sampled betas), and mcse is its Monte-Carlo
# standard error -- the draws only widen the interval, they do not move Delta.
# =============================================================================
q <- function(x, p) quantile(x, p, names = FALSE)
cit_q <- q(meta$avg_citation_count, c(.10, .25, .75, .90))
yr_lo <- min(meta$year); yr_hi <- max(meta$year)

NDRAW_PER <- 25   # coefficient draws per theta draw -> 25 * NSIMS_NEW total

# one coefficient sample per topic, reused for every contrast
set.seed(SEED)
betas <- lapply(1:K, function(k)
  do.call(rbind, lapply(ee_c$parameters[[k]],
                        function(p) stm:::rmvnorm(NDRAW_PER, mu = p$est, Sigma = p$vcov))))
ests  <- lapply(1:K, function(k) t(vapply(ee_c$parameters[[k]], function(p) p$est, numeric(4))))
term_i <- match(c("year_c", "cit_c"), colnames(ests[[1]]))

ME <- function(k, cov, lo, hi) {
  d  <- hi - lo
  j  <- if (cov == "citation") term_i[2] else term_i[1]   # other covariate held at its mean -> interaction drops out
  pt   <- d * ests[[k]][, j]        # per-theta-draw point estimates
  vals <- d * betas[[k]][, j]       # full method-of-composition draws
  data.frame(topic_number = k, label = labs[k], covariate = cov, lo = lo, hi = hi,
             delta_expected_proportion = mean(pt),
             ci_low = q(vals, .025), ci_high = q(vals, .975),
             mcse = sd(pt) / sqrt(length(pt)),   # simulation precision of the mean
             stringsAsFactors = FALSE)
}

marg <- rbind(
  do.call(rbind, lapply(1:K, ME, cov = "citation", lo = cit_q[1], hi = cit_q[4])),  # 10->90
  do.call(rbind, lapply(1:K, ME, cov = "year",     lo = yr_lo,    hi = yr_hi)))
marg$contrast <- ifelse(marg$covariate == "citation", "p10->p90", "min->max")

# robustness: the same citation contrast at the 25th->75th percentile
rob <- do.call(rbind, lapply(1:K, ME, cov = "citation", lo = cit_q[2], hi = cit_q[3]))
rob$contrast <- "p25->p75"
marg <- rbind(marg, rob)
marg <- marg[order(marg$covariate, marg$contrast, -marg$delta_expected_proportion), ]


focal <- c("classification performance", "economic performance", "mobile services",
           "ensemble learning", "class imbalance", "banking industry", "gaming industry",
           "tourism and hospitality", "feature selection", "rule-based learning",
           "survival modeling", "data mining", "customer segmentation",
           "clustering techniques", "customer retention", "neural networks",
           "customer relationship management", "data and modeling",
           "customer satisfaction and loyalty")

# =============================================================================
# GATE 2 -- centering must NOT move the point estimates.  Like GATE 1 this is
# calibrated, not a magic constant: the reference values came from 500 draws and
# these from 2000, so the two means differ by simulation error alone. The
# combined Monte-Carlo SE of that difference is mcse_new * sqrt(1 + 2000/500);
# require the observed shift to sit inside 3 of them.
# =============================================================================
chk <- function(lbl) {
  r <- marg[marg$label == lbl & marg$covariate == "citation" & marg$contrast == "p10->p90", ]
  c(delta = r$delta_expected_proportion, lo = r$ci_low, hi = r$ci_high, mcse = r$mcse)
}
gate2 <- function(lbl, reference) {
  x <- chk(lbl)
  comb <- unname(x["mcse"]) * sqrt(1 + NSIMS_NEW / NSIMS_GATE)
  z <- abs(unname(x["delta"]) - reference) / comb
  cat(sprintf("   %-26s Δ %+.4f [%.4f, %.4f]  reference %+.4f  shift %.2f x MC-SE\n",
              lbl, x["delta"], x["lo"], x["hi"], reference, z))
  z < 3
}
cat(sprintf("\n=== GATE 2 (centering must not move Δ; %d vs %d draws) ===\n", NSIMS_NEW, NSIMS_GATE))
g2 <- gate2("economic performance",       0.0343434101979958) &&
      gate2("classification performance", 0.0217197219902005)
cat("   GATE 2:", if (g2) "PASS -- Δ reproduces within simulation error" else
                          "*** FAIL -- Δ moved beyond simulation error ***", "\n")
if (!isTRUE(g2)) stop("Centering check failed; no outputs written")

# the centered coefficient IS the marginal effect per unit -- show the identity
id6 <- eff_c[eff_c$topic_number == 6 & eff_c$term == "avg_citation_count (centered)", ]
cat(sprintf("\n   identity check: centered β_cit(topic 6) = %.6f  x  range %.4f  =  %+.4f\n",
            id6$estimate, cit_q[4] - cit_q[1], id6$estimate * (cit_q[4] - cit_q[1])))

# =============================================================================
# GATE 3 -- analytic cross-check of the simulated intervals.
#
# With the other covariate held at its centred mean the interaction term drops
# out, so the marginal effect is exactly d * beta and its interval is exactly
# d * (beta +- 1.96 SE) using the pooled method-of-composition SE that
# summary.estimateEffect already returns. The simulated interval is the quantile
# of the same normal mixture, so the two must agree up to mixture skew and Monte
# Carlo error. This is what would have caught the est-only bug immediately: the
# old intervals were ~1.45x narrower than d * (beta +- 1.96 SE).
# =============================================================================
cat("\n=== GATE 3 (simulated interval vs analytic d * (beta +- 1.96 SE)) ===\n")
g3_terms <- c(citation = "avg_citation_count (centered)", year = "year (centered)")
g3 <- do.call(rbind, lapply(c("citation", "year"), function(cv) {
  ct <- if (cv == "citation") "p10->p90" else "min->max"
  mm <- marg[marg$covariate == cv & marg$contrast == ct, ]
  bb <- eff_c[eff_c$term == g3_terms[[cv]], ]
  bb <- bb[match(mm$topic_number, bb$topic_number), ]
  d  <- mm$hi - mm$lo
  data.frame(w_sim = mm$ci_high - mm$ci_low,
             w_ana = d * 2 * 1.959964 * bb$se,
             excl_sim = (mm$ci_low > 0 & mm$ci_high > 0) | (mm$ci_low < 0 & mm$ci_high < 0),
             excl_ana = bb$p < 0.05)
}))
w_ratio <- g3$w_sim / g3$w_ana
agree   <- sum(g3$excl_sim == g3$excl_ana)
cat(sprintf("   interval width ratio sim/analytic: median %.3f  range [%.3f, %.3f]\n",
            median(w_ratio), min(w_ratio), max(w_ratio)))
cat(sprintf("   excludes-zero agrees with coefficient p<0.05 in %d/%d cells\n", agree, nrow(g3)))
g3_ok <- all(abs(w_ratio - 1) < 0.15) && agree >= nrow(g3) - 2
cat("   GATE 3:", if (g3_ok)
      "PASS -- simulated intervals reproduce the analytic ones" else
      "*** FAIL -- intervals disagree with the coefficient SEs, STOP ***", "\n")
if (!isTRUE(g3_ok)) stop("Interval check failed; no outputs written")

# how much of the interval the old est-only construction was throwing away
cat("\n=== interval width: est-only (old, WRONG) vs full method of composition ===\n")
for (k in c(6, 11, 39)) {
  d  <- cit_q[4] - cit_q[1]
  w1 <- diff(q(d * ests[[k]][, term_i[2]],  c(.025, .975)))
  w2 <- diff(q(d * betas[[k]][, term_i[2]], c(.025, .975)))
  cat(sprintf("   %-28s est-only %.4f  full %.4f  (x%.2f)\n", labs[k], w1, w2, w2 / w1))
}

excl <- function(x) (x$ci_low > 0 & x$ci_high > 0) | (x$ci_low < 0 & x$ci_high < 0)
for (cv in c("citation", "year")) {
  ct <- if (cv == "citation") "p10->p90" else "min->max"
  x  <- marg[marg$covariate == cv & marg$contrast == ct, ]
  x$excludes_zero <- ifelse(excl(x), "*", "")
  cat(sprintf("\n=== %s effects, all %d topics ranked (%s) ===\n", toupper(cv), K, ct))
  print(format(x[, c("label", "delta_expected_proportion", "ci_low", "ci_high", "excludes_zero")],
               digits = 3), row.names = FALSE)
}

# Save only after every required validation has passed.
saveRDS(ee_c, file.path(out_dir, "ee-K47-centered.rds"))
write.csv(eff_c, file.path(out_dir, "prevalence-regression-centered-full.csv"), row.names = FALSE)
write.csv(marg, file.path(out_dir, "marginal-effects-centered-full.csv"), row.names = FALSE)
write.csv(marg[marg$label %in% focal, ],
          file.path(out_dir, "marginal-effects-centered-focal.csv"), row.names = FALSE)
cat("\n=== files written ===\n")
print(c("ee-K47-centered.rds", "prevalence-regression-centered-full.csv",
        "marginal-effects-centered-full.csv", "marginal-effects-centered-focal.csv"))
cat(sprintf("\n__EFFECTS_RECOMPUTE_DONE__ gate_ok=%s gate2_ok=%s gate3_ok=%s\n", gate_ok, g2, g3_ok))
