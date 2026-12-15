# Customer churn retrospective

Code and reference results accompanying **“Two Decades in Review: A Structural Topic Modeling Exploration of Customer Churn Prediction Research”**, by Martin Fridrich, Karel Doubravský and Petr Dostál. The paper has been accepted for publication in *Periodica Polytechnica Social and Management Sciences*. This repository is its research package.

The package provides the complete 47-topic prevalence regression, marginal-effect contrast tables, per-topic coherence values, and analysis code promised in the manuscript. It also supplies topic prevalences, representative words, ten candidate-model summaries, the recorded search queries, and an article manifest without abstracts.

## Quickstart: check the supplied results

From the repository root, with Python 3.8 or later:

```sh
python3 code/check-results.py
```

This uses only Python's standard library. It reads the supplied CSVs and checks topic coverage, labels, finite numerical values, intervals, focal-row agreement, candidate coverage and manifest counts. It does not fit a model. To check that downloaded files match this package:

```sh
sha256sum --check checksums.sha256
```

The reference results contain 141 coefficient rows, 141 contrast rows, 57 contrast rows in the historical focal subset, and coherence and prevalence values for all 47 topics. The historical focal subset is not an exact export of manuscript Table 2; all Table 2 topics are available in the full contrast table. See [the results dictionary](docs/results.md) for columns, units and interpretation.

## Reproduction

[The reproduction guide](docs/reproduction.md) explains prerequisites and the execution order. Reference inputs stay in `data/`; reconstructed texts, fitted objects and new tables go to the ignored `generated/` directory.

PDFs, abstracts, extracted full text, database exports and fitted model objects are not distributed. Readers supply their own PDFs using `data/meta-data/article-manifest.csv` to identify each article. Reconstructing the corpus and refitting can produce a different model. The compatibility gates stop output writes when their checks fail; passing them does not establish that a refit is identical to the original model. The frozen reference CSVs remain the manuscript evidence.

`renv.lock` records the historical R environment but omits the `tm` and `NLP` packages required by `stm::textProcessor`. Install these separately after restoration, following the reproduction guide; their original versions were not recorded. Python dependencies are only partly versioned; the original spaCy model is pinned to 3.1.0, and text processing requires a compatible CUDA GPU environment. Real OCR, GPU processing, model fitting and notebook rendering were not rerun for this package.

## Files

- `code/preprocessing/`: local PDF OCR, historical metadata helpers, and text/covariate processing.
- `code/topic-modeling/`: loading, exploratory modeling, guarded refitting, centered effects, candidate comparison, coherence sweep and model checks.
- `code/check-results.py` and `tests/test_package.py`: checks that run without the private corpus or fitted objects.
- `data/meta-data/`: recorded queries and the 602-row manifest, with 545 historically modeled documents flagged.
- `data/stm-perspectives/`: reference CSVs and the ten individually retained `_summary.txt` files for K = 26, 29, 34, 36, 43, 47, 49, 53, 59 and 63.
- `docs/modeling-report.Rmd`: cleaned historical exploratory notebook source, supplied without a rendered report or images.

## Citation and license

Use [CITATION.cff](CITATION.cff) to credit the three authors for this code/results package. To cite the paper itself, use the title, authors and journal given above; its DOI, volume and pages will be added here once it is published.

Original code, reference results and documentation are released under [MIT](LICENSE). The generated `renv/activate.R` bootstrap is redistributed unchanged under its own MIT license, copyright 2021 RStudio, PBC (now Posit); its notice is reproduced in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). External dependencies and reader-supplied article PDFs retain their own licenses.
