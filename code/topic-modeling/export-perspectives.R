# export perspectives of models based on different number of topics
source("code//topic-modeling/loading.R")
source("code//topic-modeling/modeling.R")


data_dir = "generated/"
processed = get_data(data_dir)
doc = processed$documents
voc = processed$vocab
meta = processed$meta

formula = as.formula("~year+avg_citation_count+year*avg_citation_count")

search_topics = c(26,29,34,36,43,47,49,53,59,63,100)
for (n_topics in search_topics){

  # housekeepin
  require(stm, quietly=T)

  # init dir
  export_dir = paste0(data_dir,"stm-perspectives//",
    stringi::stri_pad_left(n_topics, width=nchar(max(search_topics)), pad="0"), "-topics//")
  dir.create(export_dir, recursive=T, showWarnings = F)

  # fit model
  stm_model = stm(documents=doc, vocab=voc, data=meta, prevalence=formula,
    verbose=F, K=n_topics, seed=n_topics, max.em.its=750, init.type="LDA")
  ee_formula = as.formula(paste0(c("1:n_topics",formula), collapse=""))
  ee = estimateEffect(ee_formula, stm_model, meta=meta, documents=doc,
    uncertainty="Global", nsims=250)

  # model summary
  toprint = sprintf("We fit a topic model with %i topics, %i documents and a
    %i word dictionary. \n In addition, the model's semantic coherence is %f
    and its exclusivity is %f. \n",
    n_topics, stm_model$settings$dim$N, stm_model$settings$dim$V,
    mean(semanticCoherence(stm_model, doc)), mean(exclusivity(stm_model)))
  sink(paste0(export_dir,"_summary.txt"))
  cat(toprint)
  sink()

  # representative words
  imp_word_df = get_stm_words(stm_model)
  imp_word_df %>%
    write.csv(file=paste0(export_dir,"1a-representative-words.csv"), row.names=F)

  png(filename=paste0(export_dir,"1b-representative-words.png"),
      width = 28, height = n_topics, units="in", res=96)
  par(mfrow=c(1,4), mar=c(1,1,1,1))
  plot(stm_model, type="labels", labeltype = "prob", main="proba",
       cex.main=1.3, text.cex=1.3, n=15)
  plot(stm_model, type="labels", labeltype = "frex", main="frex",
       cex.main=1.3, text.cex=1.3, n=15)
  plot(stm_model, type="labels", labeltype = "lift", main="lift",
       cex.main=1.3, text.cex=1.3, n=15)
  plot(stm_model, type="labels", labeltype = "score", main="score",
       cex.main=1.3, text.cex=1.3, n=15)
  dev.off()

  # representative documents
  imp_doc_df = get_stm_docs(stm_model, meta, 1:n_topics)
  imp_doc_df %>%
    write.csv(file=paste0(export_dir,"2-representative-docs.csv"), row.names=F)

  # topic labs
  topic_labs = sapply(1:n_topics,
    function(x) paste0("T",stringi::stri_pad_left(x, width=nchar(n_topics), pad="0")))

  # topical prevalence
  png(filename=paste0(export_dir,"3-topical-prevalence.png"),
    width = 8, height = ceiling(n_topics/2)+0.5, units="in", res=96)
  par(mar=c(4,1,2,1))
  plot_stm_prevalance(stm_model, topic_labs)
  dev.off()

  # year cov
  png(filename=paste0(export_dir,"4-year-trends.png"),
    width = 15, height = 5*ceiling(n_topics/5), units="in", res=96)
  plot_stm_covs("year", ee, stm_model, topic_labs, 1:n_topics)
  dev.off()

  # citation cov
  png(filename=paste0(export_dir,"5-citation-prevalence.png"),
    width = 15, height = 3*ceiling(n_topics/5), units="in", res=96)
  plot_stm_covs("avg_citation_count", ee, stm_model, topic_labs, 1:n_topics)
  dev.off()

  # similarity
  jsd_mat = get_jsd_mat(stm_model, topic_labs)
  png(filename=paste0(export_dir,"6-jsd-tree.png"),
      width = 10, height = n_topics*0.25, units="in", res=96)
  plot_jsd_tree(jsd_mat)
  dev.off()

  png(filename=paste0(export_dir,"7-jsd-network.png"),
    width = 10, height = 10, units="in", res=96)
  plot_jsd_net(jsd_mat, stm_model)
  dev.off()}
