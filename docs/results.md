# Reference results dictionary

All paths below are relative to the repository root. `data/` contains frozen inputs and reference results. Regeneration writes to `generated/` and does not overwrite them. Topic numbering is 1–47, and authored labels are unchanged across the labeled tables and notebook.

| File | Rows | Contents |
| --- | ---: | --- |
| `data/stm-perspectives/047-topics/prevalence-regression-centered-full.csv` | 141 | Three centered prevalence coefficients for each topic |
| `data/stm-perspectives/047-topics/marginal-effects-centered-full.csv` | 141 | Three contrasts for each topic |
| `data/stm-perspectives/047-topics/marginal-effects-centered-focal.csv` | 57 | Historical 19-topic subset, exact rows from the full table; differs from Table 2 |
| `data/stm-perspectives/047-topics/coherence-by-topic.csv` | 47 | Per-topic semantic coherence at M=10 and exclusivity |
| `data/stm-perspectives/047-topics/coherence-M-sweep.csv` | 5 | Coherence summaries at M = 5, 10, 15, 20, 25 |
| `data/stm-perspectives/047-topics/manuscript-number-check.csv` | 47 | Mean document-topic proportions and percentage equivalents |
| `data/stm-perspectives/047-topics/1a-representative-words.csv` | 141 | Five representative tokens per topic for prob, frex and lift |
| `data/stm-perspectives/candidate-models.csv` | 10 | Candidate metrics and comparisons from retained historical summaries |
| `data/meta-data/article-manifest.csv` | 602 | Article identification and historical modeling membership, without abstracts |

## Coefficients

`topic_number` and `label` identify a topic. `term` is `year (centered)`, `avg_citation_count (centered)` or `year x avg_citation_count`. Centering subtracts the mean of each covariate in the 545-document model input; a main effect therefore describes the slope at the other covariate's mean. The interaction is the change in a slope per unit of the other covariate.

`estimate` is in topic-proportion units per covariate unit (per year, per normalized citation unit, or their product). `se`, `t` and `p` are returned by the pooled `summary.estimateEffect` calculation. `ci_low` and `ci_high` use `estimate ± 1.959964 × se`. These are modeled associations, with uncertainty propagated from topic estimation; they are not causal effects.

## Contrasts

`covariate` is `year` or `citation`. `lo` and `hi` are endpoints in the original covariate units. `contrast` is `min->max` for year, `p10->p90` for citation, or the robustness contrast `p25->p75` for citation. The other covariate is held at its model-input mean.

`delta_expected_proportion` is the change in expected topic proportion from `lo` to `hi`; multiply by 100 to express percentage points. It is not a relative percentage change. `ci_low` and `ci_high` are the 2.5th and 97.5th percentiles of full method-of-composition draws, including within-draw regression variance. `mcse` is the Monte Carlo standard error of the point estimate, not its confidence-interval standard error. No simulation p-values or significance stars are reported in these contrast files.

The historical `marginal-effects-centered-focal.csv` contains 19 topics and does not correspond exactly to the 18 distinct topics in manuscript Table 2. It additionally contains customer satisfaction and loyalty, clustering techniques and neural networks, and omits natural language processing and purchasing behavior. Use `marginal-effects-centered-full.csv` for contrasts involving any Table 2 topic. The historical subset is retained unchanged.

## Topic quality, prevalence and words

`semantic_coherence` uses the top M=10 words and the original modeling documents. `exclusivity` uses the STM exclusivity calculation. The sweep contains `mean_semantic_coherence`, `min`, `max` and `sd` across the 47 topics at each `M`; values at different M are on different scales.

In `manuscript-number-check.csv`, `topic_index` is the same numbering as `topic_number`. `prevalence` is `colMeans(theta)` across modeled documents and sums to one; `pct` is `round(100 * prevalence, 2)`. In the words file, `token_1`–`token_5` are ranked tokens, and `metric` is `prob`, `frex` or `lift`. That file has no prevalence or score column.

## Candidates and manifest

Candidate rows use `K`, `N_docs`, `V_vocab`, `mean_semantic_coherence` and `mean_exclusivity`. Min-max scaled quality metrics and `dist_from_utopia` are calculated across the ten retained candidates. `pareto_nondominated` follows the historical script's strict definition: no other candidate has strictly higher values on both metrics. `selected` marks K=47. The table does not contain the full K=20:100 sweep and does not establish a unique optimal K. Each retained K directory contains only its explicitly selected `_summary.txt`, except K=47, which also contains the listed reference CSVs.

The manifest columns are `doc_id` (original nonnegative integer identifier), `doi` (possibly missing), `title`, `journal`, `year`, `citation_count` (historical raw count, possibly missing), and `modeled` (`true` or `false`). The flag records membership in the historical processed input after the R 2000–2021 filter; it is not a general eligibility judgment for every inventory article. The historical modeled input retains both document IDs 643 and 644, which share DOI `10.1016/j.ejor.2018.11.072` and had byte-identical PDFs in the source inventory. Thus the 545 modeled document records are not 545 distinct articles. Their recorded citation counts also differ; neither record has been removed or reconciled in this package. Supply PDFs as `<doc_id>.pdf`. Historical citation normalization fills missing counts with zero, divides by `2021.75 - year`, and caps at 20. Neither article abstracts nor full text appear in this manifest.

The two files under `data/meta-data/input/` record the historical main and e-commerce database query strings. Database exports are not included.
