# DATA LOADING

get_data = function(data_dir){
  for (pkg in c("tm", "NLP")) {
    if (!requireNamespace(pkg, quietly=TRUE))
      stop("Missing text-processing package: ", pkg,
           "; install tm and NLP as described in docs/reproduction.md")
  }
  require(magrittr, quietly=T)
  require(data.table, quietly=T) %>% suppressPackageStartupMessages()
  require(janitor) %>% suppressPackageStartupMessages()
  require(stm, quietly=T)
  csv_to_load = file.path(data_dir, "texts.csv")
  if (!file.exists(csv_to_load)) stop("Missing reconstructed texts: ", csv_to_load)
  articles  = fread(csv_to_load, data.table=F)
  articles = articles %>% janitor::clean_names() %>% as.data.frame()
  names(articles)[1] = "doc_id"
  # Modeling window, applied after Python token-frequency filtering.
  articles =  articles %>% dplyr::filter(year>1999 & year<2022)
  processed = textProcessor(documents=articles$reconstructed_text, metadata=articles,
    lowercase=F, removestopwords=F, removenumbers=F, removepunctuation=F, stem=F)
  processed}

# EXPLORATORY DATA ANALYSIS

plot_covs = function(meta){
  hist(meta$year, main="no of docs over years", ylab="frequency", xlab="year",
    breaks=20, cex.main=0.8, cex.axis=0.8, cex.lab=0.8)
  hist(meta$avg_citation_count, main="annual citation count", ylab="frequency",
    xlab="avg citations per year", cex.main=0.8, cex.axis=0.8, cex.lab=0.8)}

plot_chars = function(meta){
  require(stringr, quietly=T)
  n_chars = nchar(meta$reconstructed_text)
  n_tokens = stringr::str_count(meta$reconstructed_text, "\\w+")
  hist(n_chars, main="no of characters per text", ylab="frequency",
    xlab="character count", cex.main=0.8, cex.axis=0.8, cex.lab=0.8)
  hist(n_tokens, main="no of tokens per text", ylab="frequency",
    xlab="token count", cex.main=0.8, cex.axis=0.8, cex.lab=0.8)}

plot_toks = function(doc, voc){
  require(data.table, quietly=T) %>% suppressPackageStartupMessages()
  require(tidyverse, quietly=T) %>% suppressPackageStartupMessages()
  freq_df = data.frame(doc) %>% data.table::transpose() %>%
    select(token=V1,count=V2) %>% group_by(token) %>%
    summarize(count=sum(count)) %>% arrange(count) %>%
    mutate(token=voc[token])
  hist(x=log10(freq_df$count), main="token frequency", ylab="frequency",
    xlab="log10 count", breaks=25, cex.lab=0.8, cex.main=0.8, cex.axis=0.8)
  with(tail(freq_df, 20),
    barplot(height=log10(count), names.arg=token, main="20 most frequent tokens",
      xlab="log10 count", horiz=T, las=2, cex.names=0.8, cex.lab=0.8,
      cex.main=0.8, cex.axis=0.8))}
