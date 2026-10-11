"""OCR of reader-supplied PDFs; historical metadata helpers are retained below."""
import argparse
import csv
import os
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[2]

# get article meta
def get_meta(meta_dir):

    import pandas as pd

    cols = ["Authors", "ArticleTitle", "JournalTitle", "DOI", "CitationCount", "Year",\
        "ArticleAbstract", "SourceType"]
    # scopus
    scopus_data = pd.read_csv(Path(meta_dir) / "input" / "scopus.csv")\
        [["Authors", "Title", "Source title", "DOI", "Cited by", "Year", "Abstract"]]
    scopus_data["Authors"] = scopus_data.Authors.str.replace(r"[-.]","",regex=True).\
        str.replace(",",";",regex=True)
    scopus_data["Source title"] = scopus_data["Source title"].str.upper().str.strip()
    scopus_data["SourceType"] = "scopus"
    scopus_data.columns = cols
    # wos
    wos_data = pd.read_excel(Path(meta_dir) / "input" / "wos.xls", sheet_name=0)\
        [["Authors", "Article Title", "Source Title", "DOI", "Times Cited, All Databases",\
        "Publication Year", "Abstract"]]
    wos_data["Authors"]  = wos_data.Authors.str.replace(",","")
    wos_data["Source Title"] = wos_data["Source Title"].str.strip()
    wos_data["SourceType"] = "wos"
    wos_data.columns = cols
    wos_data = wos_data.loc[pd.notnull(wos_data.Year),:]
    # concat & naive duplicate elimination
    data = pd.concat([scopus_data, wos_data]).sort_values(["ArticleTitle","SourceType"])
        #.drop_duplicates(["ArticleTitle","DOI"]).
        # sort_values("ArticleTitle").reset_index(drop=True)
    return data.reset_index(drop=True)

# deduplicate
def deduplicate(data, threshold=.99, n_jobs=1):

    from itertools import product
    from joblib import Parallel, delayed
    import pandas as pd
    def get_similarity(r):
        import spacy
        #spacy.prefer_gpu()
        nlp = spacy.load("en_core_web_lg")
        ft = nlp(r["fat"])
        return ft.similarity(nlp(r["tat"]))

    # duplicate map
    imap = pd.DataFrame(list(product(data.index, data.index)), columns=["from","to"])
    concat_cols = ["ArticleTitle", "ArticleAbstract", "JournalTitle"]
    imap["fat"] = data.loc[imap["from"].values,concat_cols].\
        apply(lambda x:" ".join(x), axis=1).values
    imap["tat"] = data.loc[imap["to"].values,concat_cols].\
        apply(lambda x:" ".join(x), axis=1).values
    imap = imap[imap["from"]<imap["to"]]
    imap = imap[(data.Year[imap["from"]].values==data.Year[imap["to"]].values)] # same year
    imap["similarity"] = Parallel(n_jobs=n_jobs)(delayed(get_similarity)(imap.loc[i])\
        for i in imap.index)

    # putting it together
    imap = imap[imap.similarity>=threshold]
    d_set = set(list(imap["from"].values)+list(imap["to"].values))
    base_data = data.loc[[i not in d_set for i in data.index]]
    dupl_set = list(set(imap["from"].values))
    dupl_data = data.loc[dupl_set]
    return pd.concat([base_data, dupl_data])


def discover_pdfs(doc_ids, pdf_dir):
    """Use exact manifest IDs; report filenames that cannot be assigned safely."""
    pdf_dir = Path(pdf_dir)
    if not pdf_dir.is_dir():
        raise FileNotFoundError(pdf_dir)
    ids = {str(i) for i in doc_ids}
    found = {}
    unexpected = []
    for path in sorted(pdf_dir.iterdir()):
        if path.is_file() and path.suffix.lower() == ".pdf":
            if path.stem not in ids:
                unexpected.append(path.name)
            elif path.stem in found:
                raise ValueError(f"Duplicate PDF for doc_id {path.stem}")
            else:
                found[path.stem] = path
    return found, sorted(ids - found.keys(), key=int), unexpected


def pdf2txt(pdf_file, txt_dir, gs="gs", tessdata=None):
    """Run installed Ghostscript without a shell or runtime tool downloads."""
    pdf_file = Path(pdf_file).resolve()
    txt_dir = Path(txt_dir).resolve()
    language_dir = tessdata or os.environ.get("TESSDATA_PREFIX")
    if not language_dir:
        raise ValueError("Set --tessdata or TESSDATA_PREFIX to the eng.traineddata directory")
    language_dir = Path(language_dir).resolve()
    if not (language_dir / "eng.traineddata").is_file():
        raise FileNotFoundError(language_dir / "eng.traineddata")
    txt_dir.mkdir(parents=True, exist_ok=True)
    output = txt_dir / (pdf_file.stem + ".txt")
    # Write through a temporary file so a failed OCR never looks complete.
    pending = output.with_suffix(".txt.pending")
    env = os.environ.copy()
    env["TESSDATA_PREFIX"] = str(language_dir)
    try:
        subprocess.run([str(gs), "-sDEVICE=ocr", "-sOCRLanguage=eng", "-r300",
                        "-dQUIET", "-dBATCH", "-dNOPAUSE",
                        f"-sOutputFile={pending}", str(pdf_file)], check=True, env=env)
        pending.replace(output)
    finally:
        pending.unlink(missing_ok=True)
    return output


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manifest", type=Path, default=ROOT / "data/meta-data/article-manifest.csv")
    parser.add_argument("--pdf-dir", type=Path, required=True)
    parser.add_argument("--txt-dir", type=Path, default=ROOT / "generated/txt-articles")
    parser.add_argument("--gs", default="gs", help="Installed Ghostscript with the OCR device")
    parser.add_argument("--tessdata", type=Path, help="Directory containing eng.traineddata")
    args = parser.parse_args()
    with args.manifest.open(newline="", encoding="utf-8") as stream:
        records = list(csv.DictReader(stream))
    ids = [row["doc_id"] for row in records]
    if len(set(ids)) != len(ids) or any(not i.isdigit() or str(int(i)) != i for i in ids):
        raise ValueError("Manifest must have unique, canonical nonnegative integer doc_id values")
    found, missing, unexpected = discover_pdfs(ids, args.pdf_dir)
    print(f"PDFs matched: {len(found)}; missing manifest IDs: {len(missing)}")
    if missing:
        print("Missing IDs: " + ", ".join(missing))
    if unexpected:
        print("Unrecognized PDF filenames (skipped): " + ", ".join(unexpected))
    for row in records:  # retain manifest order
        path = found.get(row["doc_id"])
        output = args.txt_dir / (row["doc_id"] + ".txt")
        if path is not None and not output.is_file():
            pdf2txt(path, args.txt_dir, args.gs, args.tessdata)
    print(f"OCR completed; texts in {args.txt_dir}")


if __name__ == "__main__":
    main()
