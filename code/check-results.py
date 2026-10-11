"""Validate the supplied reference CSVs with Python's standard library only."""
import argparse
import csv
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TOPICS = set(range(1, 48))
TERMS = {"year (centered)", "avg_citation_count (centered)", "year x avg_citation_count"}
CONTRASTS = {("year", "min->max"), ("citation", "p10->p90"), ("citation", "p25->p75")}
KS = {26, 29, 34, 36, 43, 47, 49, 53, 59, 63}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def read_csv(path, columns, count):
    with path.open(newline="", encoding="utf-8") as stream:
        reader = csv.DictReader(stream)
        require(reader.fieldnames == columns.split(), f"Unexpected columns: {path.name}")
        rows = list(reader)
    require(len(rows) == count, f"Expected {count} rows: {path.name}")
    require(all(None not in row and None not in row.values() for row in rows),
            f"Malformed CSV row: {path.name}")
    return rows


def finite(row, *columns):
    values = [float(row[c]) for c in columns]
    require(all(math.isfinite(v) for v in values), f"Non-finite values in {columns}")
    return values


def check_results(root=ROOT):
    root = Path(root)
    base = root / "data/stm-perspectives"
    topics = base / "047-topics"
    coherence = read_csv(topics / "coherence-by-topic.csv",
                         "topic_number label semantic_coherence exclusivity", 47)
    labels = {int(r["topic_number"]): r["label"] for r in coherence}
    require(set(labels) == TOPICS and len(set(labels.values())) == 47 and all(labels.values()),
            "Coherence topic IDs or labels are incomplete")
    for row in coherence:
        finite(row, "semantic_coherence", "exclusivity")

    def coverage(rows, dimensions):
        keys = [(int(r["topic_number"]), *(r[c] for c in dimensions)) for r in rows]
        options = {(t,) for t in TOPICS}
        if dimensions == ("term",):
            options = {(t, term) for t in TOPICS for term in TERMS}
        elif dimensions == ("covariate", "contrast"):
            options = {(t, *contrast) for t in TOPICS for contrast in CONTRASTS}
        elif dimensions == ("metric",):
            options = {(t, metric) for t in TOPICS for metric in ("prob", "frex", "lift")}
        require(len(keys) == len(set(keys)) and set(keys) == options,
                f"Incomplete or duplicate topic coverage: {dimensions}")
        if rows and "label" in rows[0]:
            require(all(r["label"] == labels[int(r["topic_number"])] for r in rows),
                    "Topic labels disagree across tables")

    coefficients = read_csv(topics / "prevalence-regression-centered-full.csv",
                            "topic_number label term estimate se t p ci_low ci_high", 141)
    coverage(coefficients, ("term",))
    for row in coefficients:
        est, se, _, p, low, high = finite(row, "estimate", "se", "t", "p", "ci_low", "ci_high")
        require(se >= 0 and 0 <= p <= 1 and low <= est <= high,
                "Invalid coefficient uncertainty or p-value")

    contrast_columns = "topic_number label covariate lo hi delta_expected_proportion ci_low ci_high mcse contrast"
    contrasts = read_csv(topics / "marginal-effects-centered-full.csv", contrast_columns, 141)
    coverage(contrasts, ("covariate", "contrast"))
    for row in contrasts:
        lo, hi, est, low, high, mcse = finite(row, "lo", "hi", "delta_expected_proportion",
                                           "ci_low", "ci_high", "mcse")
        require(lo <= hi and low <= est <= high and mcse >= 0, "Invalid contrast uncertainty")
    focal = read_csv(topics / "marginal-effects-centered-focal.csv", contrast_columns, 57)
    full_rows = {tuple(r.items()) for r in contrasts}
    require(len({tuple(r.items()) for r in focal}) == 57 and
            all(tuple(r.items()) in full_rows for r in focal), "Focal rows do not exactly match full table")
    focal_ids = {int(r["topic_number"]) for r in focal}
    require(len(focal_ids) == 19 and all(
        {(r["covariate"], r["contrast"]) for r in focal if int(r["topic_number"]) == t} == CONTRASTS
        for t in focal_ids), "Focal topics must each have all three contrasts")

    prevalence = read_csv(topics / "manuscript-number-check.csv",
                          "topic_index label prevalence pct", 47)
    require({int(r["topic_index"]) for r in prevalence} == TOPICS, "Prevalence topic coverage")
    total = 0
    for row in prevalence:
        prev, pct = finite(row, "prevalence", "pct")
        require(row["label"] == labels[int(row["topic_index"])] and 0 <= prev <= 1 and
                abs(pct - round(100 * prev, 2)) < 1e-9, "Invalid prevalence or label")
        total += prev
    require(abs(total - 1) < 1e-12, "Prevalence does not sum to one")

    words = read_csv(topics / "1a-representative-words.csv",
                     "token_1 token_2 token_3 token_4 token_5 topic_number metric", 141)
    coverage(words, ("metric",))
    require(all(r[f"token_{i}"].strip() for r in words for i in range(1, 6)), "Empty representative word")
    sweep = read_csv(topics / "coherence-M-sweep.csv", "M mean_semantic_coherence min max sd", 5)
    require({int(r["M"]) for r in sweep} == {5, 10, 15, 20, 25}, "Coherence M coverage")
    for row in sweep:
        mean, low, high, sd = finite(row, "mean_semantic_coherence", "min", "max", "sd")
        require(low <= mean <= high and sd >= 0, "Invalid coherence summary")
    mean_coherence = sum(float(r["semantic_coherence"]) for r in coherence) / 47
    require(abs(mean_coherence - float(next(r for r in sweep if r["M"] == "10")["mean_semantic_coherence"]))
            < 1e-10, "M=10 coherence disagrees across files")

    candidates = read_csv(base / "candidate-models.csv",
                          "K mean_semantic_coherence mean_exclusivity N_docs V_vocab coherence_scaled exclusivity_scaled dist_from_utopia pareto_nondominated selected", 10)
    require({int(r["K"]) for r in candidates} == KS, "Candidate K coverage")
    for row in candidates:
        finite(row, "mean_semantic_coherence", "mean_exclusivity", "coherence_scaled",
               "exclusivity_scaled", "dist_from_utopia")
        require(row["N_docs"] == "545" and row["V_vocab"] == "2440" and
                row["selected"] == ("TRUE" if row["K"] == "47" else "FALSE") and
                row["pareto_nondominated"] in {"TRUE", "FALSE"}, "Invalid candidate metadata")
        require((base / f'{int(row["K"]):03d}-topics/_summary.txt').is_file(), "Missing candidate summary")

    manifest = read_csv(root / "data/meta-data/article-manifest.csv",
                        "doc_id doi title journal year citation_count modeled", 602)
    ids = [r["doc_id"] for r in manifest]
    require(len(set(ids)) == 602 and all(i.isdigit() and str(int(i)) == i for i in ids), "Manifest IDs")
    require(sum(r["modeled"] == "true" for r in manifest) == 545, "Modeled document count")
    for row in manifest:
        year = int(row["year"])
        require(row["modeled"] in {"true", "false"} and row["title"] and row["journal"] and
                (row["modeled"] != "true" or 2000 <= year <= 2021), "Invalid manifest metadata")
        if row["citation_count"]:
            require(finite(row, "citation_count")[0] >= 0, "Negative citation count")
    return "PASS: 47 topics; 141 coefficients; 141 contrasts; 57 focal rows; 10 candidates; 602 manifest IDs (545 modeled)"


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=ROOT)
    args = parser.parse_args()
    try:
        print(check_results(args.root))
    except (OSError, ValueError, KeyError, StopIteration) as error:
        parser.exit(1, f"FAIL: {error}\n")
