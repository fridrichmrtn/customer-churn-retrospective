# Reproduction guide

Run commands from the repository root. The supplied CSVs are frozen manuscript evidence. No PDFs, abstracts, OCR texts, processed corpus or `.rds` fitted objects are included. Full reconstruction is an optional attempt to reproduce the analysis, and cannot guarantee the original model or exact tables.

## Check reference results without fitting

Python 3.8 or later is sufficient; no packages are required:

```sh
python3 code/check-results.py
sha256sum --check checksums.sha256
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -v
```

The CSV check covers dimensions, topic IDs, consistent labels, complete term/contrast coverage, numerical validity, exact inclusion of all focal rows in the full contrast table, prevalence totals, candidate coverage and manifest integrity. Checksums verify the distributed bytes. These checks establish internal consistency and integrity, not independent reproduction of estimates from articles.

With base R available, check the guards without executing numerical calculations:

```sh
Rscript --vanilla code/topic-modeling/check-write-gates.R
```

The check exercises the scripts' actual validation guards and output calls in source order: successful paths retain five writes for `refit-and-tables.R` and four for `effects-recompute.R`; failed checks reach no writes.

## External requirements

- **R:** `renv.lock` records R 4.1.2, `stm` 1.3.6 and `renv` 0.14.0 with the other R dependencies. Use a compatible historical R installation and restore with `R -e 'renv::restore()'`. The `.Rprofile` activates the supplied bootstrap. The historical lockfile omits `tm` and `NLP`, which `stm::textProcessor` needs even with stemming disabled. After restoring, install these separately in the project library with `R -e 'install.packages(c("tm", "NLP"), repos="https://cloud.r-project.org")'`, choosing releases compatible with your R installation. Their original versions are unknown, so these supplementary dependencies are not covered by the historical lockfile. `loading.R` reports missing packages before processing. Restoration downloads dependencies; it was not rerun for this package. Do not replace the lockfile with a new snapshot when comparing historical results.
- **Python:** `code/preprocessing/requirements.txt` retains the dependency list needed by the supplied processing and historical metadata helpers. Only the `en_core_web_lg` model is pinned (3.1.0); a complete original Python/package/CUDA version record is unavailable. Select a Python/spaCy/CUDA combination compatible with that model before installing with `python3 -m pip install -r code/preprocessing/requirements.txt`. Processing calls `spacy.require_gpu()` and fails without a compatible GPU; no CPU substitution is applied.
- **OCR:** install Ghostscript with the `ocr` device and English Tesseract language data separately. The original workflow used Ghostscript 9.54 and `tessdata_best` English data. The script no longer downloads executables or language data. Point `--tessdata` (or `TESSDATA_PREFIX`) at the directory containing `eng.traineddata`; Ghostscript searches this directory as described in its [OCR documentation](https://ghostscript.com/blog/ocr.html). Device availability depends on your Ghostscript build. No Ghostscript executable was available during package preparation: argument handling was checked using a stub, and real OCR remains untested.
- **Articles:** obtain your own PDFs. Identify articles using the manifest's `doc_id`, DOI, title, journal and year. Name files exactly `<doc_id>.pdf`, preserving the original IDs. Missing DOIs are intentional; use the remaining metadata. The manifest retains original order and historical citation counts. Do not update citations, deduplicate the manifest or renumber IDs when attempting reproduction.

The 602 manifest entries are the historical local inventory, not the manuscript's retrieval-funnel count. `modeled=true` identifies the 545 documents in the saved modeling input after the 2000–2021 filter. Other inventory entries include unavailable documents and processed documents outside that window. Python token-frequency filtering originally operated over all available processed texts before the R year filter, so the workflow does not discard `modeled=false` rows before processing. A changed PDF set or OCR output can change the vocabulary and fitted model. The modeled input retains IDs 643 and 644 with the same DOI and byte-identical source PDFs; 545 denotes document records, not distinct articles. Reproduction keeps both records and their differing historical citation counts. The historical deduplication helper compares title, abstract and journal text within a year; it does not match on DOI.

## Full reconstruction order

### 1. OCR reader-supplied PDFs

Use your actual directories, including when their names contain spaces:

```sh
python3 code/preprocessing/ingestion-pipeline.py \
  --pdf-dir "/path/to/article PDFs" \
  --tessdata "/path/to/tessdata"
```

Optional flags are `--manifest`, `--txt-dir` and `--gs`. The default text destination is `generated/txt-articles/`. Discovery reports missing IDs and skips unrecognized filenames; duplicate PDF IDs fail. Existing text files are skipped. Failed OCR exits with an error and does not leave a completed text file. Delete a generated text file to OCR that document again.

The historical `get_meta()` and `deduplicate()` helpers remain for methodological inspection. They require readers' own compatible Scopus CSV/WoS XLS exports, including abstracts; the public workflow consumes the fixed manifest instead and does not invoke deduplication.

### 2. Process texts and covariates

```sh
python3 code/preprocessing/processing-pipeline.py
```

This reads the manifest and local OCR texts and writes `generated/texts.csv`. It preserves the original IDs and input order, citation normalization `citation_count / (2021.75 - year)` with missing counts filled with zero and a cap of 20, token categories, stopword list and frequency thresholds. R subsequently restricts modeling to publication years 2000–2021. Generated texts include copyrighted article content and stay outside the distributed reference files.

### 3. Fit and check K=47

```sh
Rscript code/topic-modeling/refit-and-tables.R
```

The script preserves K=47, seed=47, `max.em.its=750`, `init.type="LDA"`, and prevalence formula `~year+avg_citation_count+year*avg_citation_count`. It checks N=545, V=2440, mean coherence/exclusivity and five probability-ranked words per topic against the reference evidence before saving outputs. `data/stm-perspectives/047-topics/1a-representative-words.csv` is the gate's 141-row prob/frex/lift input; the old 188-row notebook export is not distributed.

If checks fail, the script stops before writing model/table files. Do not loosen tolerances to claim successful reproduction. A pass checks selected properties, not full model identity. Successful outputs in `generated/stm-perspectives/047-topics/` include `model-K47.rds`, `ee-K47.rds`, uncentered intermediate regression tables and per-topic coherence. The uncentered citation coefficient refers to year zero; use the next step's centered tables for interpretation.

### 4. Effects, coherence sweep and verification

After a successful refit, run:

```sh
Rscript code/topic-modeling/effects-recompute.R
Rscript code/topic-modeling/coherence-M-sweep.R
Rscript code/topic-modeling/verify-manuscript-numbers.R
```

Effects read both generated fitted objects and reference labels from `data/`. They center covariates at their sample means, use 2,000 topic-posterior draws and 25 coefficient draws per posterior draw with seed 47, and write the centered effect object, coefficient table and two contrast tables only after all guards pass. Intervals carry both between-draw topic uncertainty and within-draw regression uncertainty. The Monte Carlo standard error describes simulation precision of the point estimate, not the interval's width.

The coherence sweep reads the generated model and reconstructed documents and writes coherence summaries for M = 5, 10, 15, 20 and 25. The verification script is read-only: it compares the generated model's dimensions, exclusivity and prevalence with public references and prints topic words. Neither script supplies a missing model. New outputs may differ from frozen tables, and reference-compatibility checks may fail.

## Optional historical exploration

`Rscript --vanilla code/topic-modeling/candidate-models.R` rebuilds the candidate table from the ten public summaries using base R, writing to `generated/stm-perspectives/`. Its scaling is over those ten candidates, not the original full K=20:100 grid.

`export-perspectives.R` and `docs/modeling-report.Rmd` retain expensive exploratory fits and plots. The export script also explores K=100; no K=100 results are distributed. To render the notebook, run `rmarkdown::render("docs/modeling-report.Rmd", output_dir="generated/notebook")` from R at the repository root after reconstruction. Figures, cache and notebook exports go under `generated/notebook/`. The notebook's historical effect simulation uses 250 draws and is not the canonical centered-effects pipeline. The notebook setup and figure/cache destinations are checked by a small fixture using `knitr`, without reading corpus texts or running analysis. With `knitr` and `stm` available, run `Rscript --vanilla tests/check-notebook-paths.R`. Full notebook rendering remains untested, and no stale rendered notebook or images are included.

## Verification performed for this package

Package preparation checked reference CSV consistency, copied-asset checksums, Python syntax, R script and notebook-chunk syntax, the write guards, and focused tests for malformed results, missing inputs, PDF filename handling and OCR invocation/failure cleanup with a stub. Candidate-table reconstruction was compared with the supplied table. The notebook setup was tested from `docs/` with a cached toy plot under knitr 1.36 (with locked xfun 0.26) and 1.52 on R 4.5.2; figures and cache stayed under the root `generated/notebook/`. Python checks were executed on Python 3.14; Python 3.8 compatibility was inspected but not tested with a 3.8 interpreter. No real OCR, GPU preprocessing, model fitting, effect simulation, dependency restoration or notebook rendering was performed.
