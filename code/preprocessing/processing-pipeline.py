"""Historical text processing, using the public manifest and local OCR output."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def add_texts(data, txt_dir):
    import numpy as np
    txt_dir = Path(txt_dir)
    paths = [txt_dir / (str(i) + ".txt") for i in data.index]
    data["TextFile"] = [str(p) if p.is_file() else np.nan for p in paths]
    data["RawText"] = [p.read_text(encoding="utf-8").replace("\n", " ")
                       if p.is_file() else np.nan for p in paths]
    return data

def purge_covariates(data):

    # ncc with citation cap
    data.loc[:,"AVGCitationCount"] = [v if v<=20 else 20\
        for v in (data["CitationCount"].fillna(0)/(2021.75-data["Year"])).values]
    return data

def purge_characters(text):

    import re

    text = text.lower()
    text = re.sub(r"<.*?>|</.*?>","",text)
    text = re.sub(r"(s?)(f|ht)tp(s?)://\S+\b","",text)
    text = re.sub(r"^[a-z0-9]+[\._]?[a-z0-9]+[@]\w+[.]\w{2,3}$","", text) #email
    text = re.sub(r"\\-","", text)
    text = re.sub("[^a-z '.,?!:]"," ",text)
    text = re.sub(r"\b(\w+\s*)\1{1,}", " ",text) #dupli "\\1"
    return re.sub(r" +"," ",text)

def purge_tokens(data):

    import pandas as pd
    import numpy as np

    def get_upos(text, doc_id):
        import spacy
        import pandas as pd
        spacy.require_gpu()
        nlp = spacy.load("en_core_web_lg")
        parsed = nlp(text)
        ls = [(doc_id, t.text, t.lemma_, t.pos_, t.tag_, t.dep_,
            t.shape_, t.is_alpha, t.is_stop) for t in parsed]
        return pd.DataFrame(ls, columns=["doc_id","text", "lemma",
            "pos", "tag", "dep", "shape", "is_alpha", "is_stopword"])

    # Parse all available texts before the R year filter.
    upos_list = [get_upos(text=data.Text.loc[i], doc_id=i)for i in data.index]
    docs_upos = pd.concat(upos_list)
    # token type & len
    docs_upos = docs_upos.loc[[d in set(["NOUN", "ADJ", "VERB"])for d in docs_upos.pos],:] # heuristic
    docs_upos = docs_upos.loc[np.logical_not(docs_upos.is_stopword),:]
    docs_upos = docs_upos.loc[[len(d)>2 for d in docs_upos.lemma],:]
    # lemma stats, consider optimization
    lemma_stats = docs_upos.groupby("lemma", as_index=False).agg({"doc_id":["count", "nunique"]})
    pf = (lemma_stats[("doc_id","count")]>40)&(lemma_stats[("doc_id","nunique")]>30)

    stopword_set = set([
        "elsevier", "eswa", "j.ejor", "springer", "emerald", "ieee", "ijacsa", "j.asoc", "tailor",
        "francis", "doi.org", "dx.doi.org", "doi",
        "anal", "research", "publication", "publishing", "publisher",
        "pre", "print", "vol", "issn", "xii", "fig", "copyright", "retrieval",
        "available", "phd", "ing", "pdf",
        "manuscript", "journal", "article", "paper", "study", "page"])

    lemma_set = set(lemma_stats.loc[pf,"lemma"].values).difference(stopword_set)
    # filter & pushdown
    docs_upos = docs_upos.loc[docs_upos.lemma.isin(lemma_set),:]
    docs_upos = docs_upos.groupby("doc_id").apply(lambda x:" ".join(x["lemma"]))
    docs_upos = docs_upos.rename("ReconstructedText")
    return data.merge(docs_upos, how="inner", left_index=True, right_index=True)


if __name__ == "__main__":
    import argparse
    import pandas as pd

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manifest", type=Path, default=ROOT / "data/meta-data/article-manifest.csv")
    parser.add_argument("--txt-dir", type=Path, default=ROOT / "generated/txt-articles")
    parser.add_argument("--output", type=Path, default=ROOT / "generated/texts.csv")
    args = parser.parse_args()
    data = pd.read_csv(args.manifest, index_col="doc_id").rename(columns={
        "doi": "DOI", "title": "ArticleTitle", "journal": "JournalTitle",
        "year": "Year", "citation_count": "CitationCount"})
    data = add_texts(data, args.txt_dir)
    data = data.loc[data.RawText.notnull(), :]
    if data.empty:
        raise ValueError("No OCR texts match manifest IDs")
    data = purge_covariates(data)
    data["Text"] = data["RawText"].apply(purge_characters)
    data = purge_tokens(data)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    data.to_csv(args.output)
