# STM SWEEP

evaluate_topics = function(k, doc, voc, meta, prevalence){
  require(stm, quietly=T)
  fit = stm(documents=doc, vocab=voc, data=meta, prevalence=prevalence,
    verbose=F, K=k, seed=k,  max.em.its=750, init.type="LDA")
  return(c(k,sc=mean(semanticCoherence(fit,doc)),frex=mean(exclusivity(fit))))}

get_stm_sweep = function(doc, voc, meta, formula, topic_range=10:20){
  require(parallel, quietly=T)
  print("Starting hyperparam sweep for number of topics...")
  st =  Sys.time()
  cl = makeCluster(7)
  df = parSapply(cl, topic_range, FUN=evaluate_topics, doc=doc, voc=voc,
    meta=meta, prevalence=formula)
  stopCluster(cl)
  print(paste0("The procedure finished in ", format(Sys.time()-st, digits=2),"."))
  colnames(df) = NULL; rownames(df) = c("k", "semcoh", "frex");
  as.data.frame(t(df))}

scale_linear = function(x){
  x_range = range(x)
  scale_linear = (x-x_range[1])/(x_range[2]-x_range[1])
  return(scale_linear)}

plot_stm_sweep = function(df){
  # scale metrics & distance from utopia
  require(tidyverse, quietly=T)
  require(viridis, quietly=T)
  df[,c("semcoh_scaled", "frex_scaled")] = apply(df[,c("semcoh","frex")],
    2, scale_linear)
  df$dist = ((1-df$frex_scaled)^2+(1-df$semcoh_scaled)^2)^(1/2)
  max_dist =  arrange(df, dist) %>% select(dist) %>% slice(10) %>% unlist()
  par(mar=c(4,4,2,1))
  plot(x=df$semcoh_scaled, y=df$frex_scaled, type="n",
    main="",xlab="semantic coherence",
    ylab="frex", cex.main=0.8, cex.axis=0.8, cex.lab=0.8)
  cols = viridis::viridis(2)
  for(r in 1:nrow(df)){
    text(x=df$semcoh_scaled[r], y=df$frex_scaled[r], label=df$k[r],
      cex=0.75, col = ifelse(df$dist[r]<=max_dist,cols[1],cols[2]))}}

# STM EXAMINATION

## REPRESENTATIVE WORDS
get_stm_words = function(model){
  require(tidyverse, quietly=T)
  require(stm, quietly=T)
  sink(tempfile())
  summary = summary(model)
  sink()
  df = data.frame(matrix(nrow=0, ncol=7))
  # for each metric type, get
  for (i in 1:length(summary[1:4])){
    temp_df = as.data.frame(summary[[i]], stringsAsFactors = F)
    temp_df = temp_df[,1:5]
    temp_df[,"topic_number"] = 1:nrow(temp_df)
    temp_df[,"metric"] = names(summary)[i]
    df = rbind(df,temp_df)}
  # just put it all together
  prevalence =  colMeans(model$theta)
  df = df %>%
    rename_at(vars(starts_with("V")), list(~str_replace(.,"V","token_"))) %>%
    mutate(metric = factor(df$metric, levels=c("prob", "frex", "lift", "score"), ordered=T),
      prevalence = prevalence[topic_number]) %>%
    arrange(topic_number, metric)
  df}

## REPRESENTATIVE DOCS
get_stm_docs = function(stm_model, meta, topics){
  require(stm, quietly=T)
  require(data.table, quietly=T)
  require(tidyverse, quietly=T)
  ft = findThoughts(stm_model, texts=meta$reconstructed_text,
                    topics=topics, n=3, meta=meta)
  df = lapply(names(ft$index),
    function(x) data.frame(topic = rep(x, length(ft$index[x])),
      index = ft$index[x][[1]])) %>%
      data.table::rbindlist() %>% as.data.frame()
  df[,1] = sapply(df[,1],
    function(x) as.integer(base::strsplit(x," ")[[1]][2]))
  colnames(df)[1] = "topic_number"
  df$prevalence = sapply(1:nrow(df),
    function(x) stm_model$theta[df[x,2], df[x,1]])
  cols = c("doc_id", "authors", "article_title", "year", "avg_citation_count",
    "doi", "article_abstract")
  cols = intersect(cols, names(meta))
  df[, cols] = meta[df$index, cols]
  df[,append(cols, c("topic_number", "prevalence"))]}

## TOPIC PREVALENCE
plot_stm_prevalance = function(stm_model, labs){
  topic_prevalence = colMeans(stm_model$theta)
  sorted_ind = sort.list(topic_prevalence, decreasing=F)
  par(mar=c(4,17.5,2,2))
  barplot(topic_prevalence[sorted_ind], names.arg=labs[sorted_ind],
    horiz=T, las=2, cex.names=0.8, cex.lab=0.8, cex.main=0.8,
    cex.axis=0.8, xlab="expected topical prevalence")}

## TOPIC TRENDS
plot_stm_covs = function(cov, ee, stm_model, labs, topics){
  row_len = 3
  dec_ind = sort.list(colMeans(stm_model$theta), decreasing=T)
  par(mfrow=c(ceiling(length(topics)/row_len),row_len), mar=c(2,4,4,2))
  for (i in topics){
    lp = ((i-1)%%row_len==0)
    ti = dec_ind[i]
    plot(ee, model=stm_model, topics=ti, covariate=cov, method="continuous",
      linecol=viridis::viridis(n=1), printlegend=F,  cex.axis=1.2, cex.lab=1.2,
      cex.main=1.2, main=labs[ti], ylim=c(-0.05,0.15),
      ylab=ifelse(lp,"expected topic proportions",""), add=F)
    abline(a=0,b=0, lty="dashed")}}

## JSD DISTANCE
get_jsd_mat = function(stm_model, labs){
  require(philentropy, quietly=T)
  jsd_mat = sqrt(philentropy::JSD(t(stm_model$theta), unit="log10"))
  colnames(jsd_mat) = labs
  rownames(jsd_mat) = colnames(jsd_mat)
  jsd_mat}

## JSD TREE
plot_jsd_tree = function(mat){
  require(dendextend, quietly=T)
  hclust = hclust(as.dist(mat), method="ward.D")
  par(mar=c(5,1,1,20))
  as.dendrogram(hclust) %>% dendextend::set("branches_k_color",
    value=viridis::viridis(n=5), k=5) %>%
    plot( xlab="tree height", cex.axis=.8, cex.lab=.8, horiz=T,
      nodePar=list(lab.cex=.8, pch=NA, cex=.8))}

## JSD NET
format_labels = function(labels){
  and_el_vec = grepl(" & " , labels)
  labels[and_el_vec] = gsub(" & "," &\n", labels[and_el_vec])
  labels[!and_el_vec] = gsub("[ ]+","\n", labels[!and_el_vec])
  labels = sapply(labels, toupper)
  labels}

plot_jsd_net = function(mat, stm_model){
  require(igraph, quietly=T)
  require(tidygraph, quietly=T)
  require(ggraph, quietly=T)
  require(viridis, quietly=T)
  # prep
  edges = which(mat>=0.00, arr.ind = T)
  edges_df = as.data.frame(edges)
  edges_df$value = round(1.01-percent_rank(mat[edges]),2)
  edges_df = edges_df[edges_df$row>edges_df$col,]
  nodes_df = data.frame(name=1:dim(mat)[1],label=rownames(mat),
    proportion=colMeans(stm_model$theta)) %>%
    filter(name %in% edges_df$row | name %in% edges_df$col)
  topic_net = graph_from_data_frame(edges_df, vertices=nodes_df, directed=F) %>%
    as_tbl_graph() %>%
    mutate(community=as.factor(group_fast_greedy(weights=edges_df$value)))
  # network graph
  ggraph(topic_net, "kk")+
    geom_edge_link(aes(width=value), edge_color="#D3D3D3", check_overlap=T)+
    scale_edge_width(range=c(0.0001, .1))+
    geom_node_point(aes(size=proportion, colour=community), alpha=.75)+ #
    scale_size(range = c(1, 10), breaks = 1:6/100)+
    scale_colour_manual(values=viridis::viridis(2))+
    geom_node_text(aes(label=format_labels(label)), size=2.5, repel=T)+
    guides(color="none")+
    theme_void()+
    theme(legend.position="none", panel.border=element_blank(),
      panel.grid.major=element_blank(), panel.grid.minor=element_blank(),
      axis.text=element_blank(), axis.ticks=element_blank(),
      axis.title=element_blank())}
