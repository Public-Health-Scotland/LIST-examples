# Ordnance Survey API Querying -------------------------------------------

# The API returns data in batches called offsets. See here for an example:
# Hitting "Next" will adjust the offset value and let see new data
# https://labs.os.uk/public/osngd/os-ngd-api-features/examples/collections.html
#
# Since we don't know how much data is being returned for a 
# given bbox cell, we need to iterate through the offsets until its done. 
#
# Available data is always recorded in the "next" page. When there's no 
# more nexts for us to query/scroll through, the query for that bbox cell
# is done. This function pulls the meta data for a given bbox cell query retults
# and lets us know whether there's a next.
# 
# In that metadata is the url with all our query settings retained from the initial 
# ask (i.e., API key, what area we're querying, etc.) The only thing
# that changes is the offset or the index of the **next** starting page we can pull data for
# 
# This means we can just load that URL as the next httr2 request. Altnernatively, 
# when we use it within a while loop, when there's no more "next" page available and therefore
# no URL, the URL string available is empty, and we know we're done, and can move
# on to the next bbox cell.   
get_index_for_next_offset <- function(data){
  
  link_length <- length(data$link) # How long is the metadata (either 2 or 3)
  page_type <- data$link[[link_length]]$title # Next data is always last
  
  # If the last entry is next, pull the URL it provides
  if(str_detect(page_type, regex("next", ignore_case = TRUE))){
    url_to_use <- data$links[[link_length]]$href
  } else{
    url_to_use <- "" # Otherwise, set it to blank, so we can move on.
  }
  
  return(url_to_use)
}

# Wrapper for some httr2 functions. Pulls in API query together for the features 
# we're interested in (buildings and land/garden foot prints)
build_query <- function(bbox_text, collection_id, key, filter_criteria = NULL){
  # Parent URL for featuers OS API
  collection_to_query <- str_glue("https://api.os.uk/features/ngd/ofa/v1/collections/{collection_id}/items?")
  
  # Initial query
  req <- request(collection_to_query) |>
    req_url_query(
      key = key,
      crs = "http://www.opengis.net/def/crs/EPSG/0/27700",
      bbox = bbox_text,
      `bbox-crs` = "http://www.opengis.net/def/crs/EPSG/0/27700")

  if(!is.null(filter_criteria)){
    req <- req |> 
      req_url_query(filter = filter_criteria)
  }
  return(req)
}

# This is the main function for querying shapefile data from Ordnance Survey
# 
# For a feature type (buildings or land) and a given bbox cell, it flexibly combines 
# the build_query function so we can swap between the two data sources,
# extract the first page of results, then iterate through any additional pages
# via get_index_for_next_offset() which inherits all the presets for the 
# first API query and just shifts the offset index or "page" until it's given
# us all the data we need.

# Data maxi is the parent data frame returned for all bbox cell areas,
# Data mini appends any additional shapefiles held in each page 
extract_shapefiles_from_OS_features <- function(x, collection_id, key, ...){
  
  # Empty list which we'll append to
  data_main <- list()
  
  # Make our bbox_grid cell into a boundary box
  bbox_text <- bbox_grid[[x]] |> 
    st_bbox() |> 
    unname() |> 
    str_flatten_comma()
  # For some reason, we need to separate these stringr functions
  bbox_text <- str_replace_all(bbox_text, " ", "")
  
  # Build first query for a cell area
  req <- build_query(bbox_text, collection_id, key, ...) 
  
  # First query, no offset
  data_mini <- req |> 
    req_perform() |> 
    resp_body_json()
  
  # Add query to main data frame
  data_main <- append(data_main, list(data_mini$features))
  

  # While the metadata shows there's still a "next page", do:
  # Check for URL length. If empty, move on.
  while(nchar(get_index_for_next_offset(data_mini)) > 0){
    
    # See if there's any additional data left
    # First query passes to second, second to third, etc.
    offset_to_query <- get_index_for_next_offset(data_mini)
    
    # Extract URL to use for next page
    offset_index <- str_extract(offset_to_query, "offset=([0-9]+)")
    
    data_mini <- request(offset_to_query) |> # Build query 
      req_perform() |> # Execute query
      resp_body_json() 
    
    data_main <- append(data_main, list(data_mini$features))
    
  }
  
  return(data_main)
}

extract_UPRNs_from_OS_places <- function(x){

  data_main <- list()
  count <- 0
  
  # Make our bbox_grid cell into a boundary box
  bbox_text <- bbox_grid[[x]] |> 
    st_bbox() |> 
    unname() |> 
    str_flatten_comma()
  # For some reason, we need to separate these stringr functions
  bbox_text <- str_replace_all(bbox_text, " ", "")
  
  # Use the httr2 package to query the OS API
  # Build first query for a cell area
  req <- request(
    "https://api.os.uk/search/places/v1/bbox"
  ) |>
    req_url_query(
      bbox = bbox_text,
      key = OS_map_API_Key
    ) |>
    req_perform() 
  
  data_mini <- resp_body_json(req)
  
  data_mini_meta <- data_mini$header

  data_mini <- bind_rows(lapply(data_mini$results, \(x) as.data.frame(x$DPA)))

  # Add query to main data frame
  data_main <- append(data_main, list(data_mini))

  totalresults <-  data_mini_meta$totalresults

  count <- count + data_mini_meta$maxresults

  while(count < totalresults){

    offset_to_query <- count
      
    # Use the httr2 package to query the OS API
  # Build first query for a cell area
  req <- request(
    "https://api.os.uk/search/places/v1/bbox"
  ) |>
    req_url_query(
      bbox = bbox_text,
      key = OS_map_API_Key,
      offset = count) |>
    req_perform() 
  
  data_mini <- resp_body_json(req)
  
  data_mini_meta <- data_mini$header

  data_mini <- bind_rows(lapply(data_mini$results, \(x) as.data.frame(x$DPA)))

  # Add query to main data frame
  data_main <- append(data_main, list(data_mini))

    count <- count + data_mini_meta$maxresults
  }
  return(data_main)
}
