# Querying Ordnance Survey APIs


## Pre-requisites:

To access data from Ordance Survey, you’ll need an API key. API keys are
tied to specific projects, allowing users to share them across the same
data product (leaflet map, analysis, etc.). Save the key as a .txt file
somewhere on `/conf/LIST_analytics/` and read it in to R (ideally from a
parent folder .git isn’t tracking) using `readLines()`.

## Querying the Places API

The OS Places API returns address and single coordinate/point data for
buildings, combining information from across local authority, Ordnance
Survey and Royal Mail address records, making it both highly accurate
and granular. Individual addresses and building data are tied together
using a UPRN code (Unique Property Reference Number) which allows you to
link to otherdata sets using the same reference data. This includes:

- Other OS Datasets​ (via TOIDs - see [here](#learn-more))
- Energy Performance Certificates
- GP List records
- Public transport stops​

## Querying the Features API

The OS Features API returns shapefiles for building and land boundaries,
road and transport networks, and more. Users can filter for specific
critiera, like specific building types or land use categories to target
specific features of a local area in an analysis. Data returned defaults
to the latest land/building use, but users can also filter across time
to see how areas have changed (but this can get quite complex).

PHS colleagues in the Geography team have used this dataset to measure
the amount of [greenspace across the NHS Scotland
estate](https://nss-phi.maps.arcgis.com/apps/dashboards/c9dce2bf73424dce9d48a92a2bc102ca#)
the CHES team have used this dataset to estimate the number of
households exposed to flooding using [SEPA’s flood
maps](https://map.sepa.org.uk/floodmaps).

## Anatomy of an OS API query

<img src="img/API%20Flowchart.jpg" style="width:80.0%"
alt="Flowchart of API querying process" />

**Step 1: Breaking large geographies into small chunks**

APIs need well-defined, manageable tasks, so when extracting data for an
area, it helps to simplify the geographic definition you’re working
with. One of the easiest ways to do this across OS APIs is with the
“bounding box” filter. You can create a bounding box using the following
`sf` package functions:

``` r
# Read in your shapefiles
shapefiles <- read_sf("/conf/linkage/output//lookups/Unicode/Geography/Shapefiles/Data Zone Boundaries 2022/SG_DataZone_Bdry_2022.shp") |> 
    head() # Pulling example area

# Then, use st_bbox() to take the min/max values of the 
# shapefile and use them as the boundary turning a squiggly 
# polygon into a simple square
bounding_box <- sf::st_bbox(shapefiles)

# Finally, use st_makle_grid to chunk the square up into 
# smaller cells, making a grid
bbox_grid <- sf::st_make_grid(bounding_box)
```

We can actually skip the intermediary step (converting straight from
shapefiles to grids, going from `read_sf() |> st_make_grid()`) but
`st_bbox()` bounding boxes can be used to filter shapefiles or other
reference data to save on processing time/burden, so having the object
in your R environment can be useful. This results in the following
boundaries being made from the same geogrpahic area:

![Same geography, different
boundaries](README_files/figure-commonmark/unnamed-chunk-2-1.png)

**Step 2: Understanding API meta data**

Ordnance Survey APIs return data in batches of 100 results at a time in
a process called pagination or offsetting. API providers often do this
to lower the processing burden while operating at scale. When querying,
we don’t necessarily know how much data will be returned for a set
geography. There could be a total of 99 results or as many as 1,001
results. In which case, we’d either have to query the same geogrpahic
area just once or as many as 11 times to get the full results. To see a
visual example of paginated results, check out OS’s web app
[here](https://labs.os.uk/public/osngd/os-ngd-api-features/examples/collections.html).

For our purposes, under the hood, the functions for the Places and
Features API use while loops to check on the completion of our queries.
However, the process for doing so changes across both APIs, as the JSON
structure is slightly different.

# Extracting residential buildings

``` r
# Iterate through our grid squares and pull data
# from the bld-fts-buildingpart-1 shapefile dataset
# filter for buildings considered Residential or 
# Temporary accommodation
buildings <- map(1:length(bbox_grid), 
                  ~extract_shapefiles_from_OS_features(.x, "bld-fts-buildingpart-1", 
                  key = OS_map_API_key,
                  filter_criteria = "oslandusetiera IN ('Residential Accommodation', 'Temporary Or Holiday Accommodation')")) |>
  # Flatten JSON into a tidier format 
  list_flatten() |> 
  list_flatten() |> 
  jsonlite::toJSON(auto_unbox = TRUE) |>
  # Read as a geospatial object 
  geojsonsf::geojson_sf() |> 
  # Set coordinates
  st_set_crs(27700)
```

``` r
 ggplot() +
    geom_sf(data = shapefiles, aes(fill = "blue")) +
    geom_sf(data = buildings, aes(fill = "lightblue")) +
    scale_fill_manual(labels = c("Original", "Boundary"), values = c("darkblue", "lightblue"))
```

![](README_files/figure-commonmark/unnamed-chunk-4-1.png)

``` r
buildings_filtered <- buildings |>
  st_filter(y = shapefiles, .predicate = st_intersects)#

ggplot() +
    geom_sf(data = shapefiles, aes(fill = "blue")) +
    geom_sf(data = buildings_filtered, aes(fill = "white")) +
    scale_fill_manual(labels = c("Area shapefile", "Buildings"), values = c("darkblue", "white")) 
```

![](README_files/figure-commonmark/unnamed-chunk-5-1.png)

## Learn more about Ordnance Survey APIs {learn-more}

Introduction to OS APIs [documentation
page](https://docs.os.uk/os-apis): home page for all API documentation;
overview of API capabilities and technical specifications/code examples.

<img
src="https://docs.os.uk/os-apis/~gitbook/image?url=https%3A%2F%2F4043944746-files.gitbook.io%2F%7E%2Ffiles%2Fv0%2Fb%2Fgitbook-x-prod.appspot.com%2Fo%2Fspaces%252FoEzqrBzRGoJw7nQyLj1W%252Fuploads%252Fgit-blob-617f7c5ec5176358e79b1f724bbb6d91a1e86b0e%252Fosmm-highways-speeds-network-southampton.jpg%3Falt%3Dmedia&amp;width=1024&amp;dpr=2&amp;quality=100&amp;sign=f2e254d6130331812b3dbd5795244141&amp;sv=3"
width="200" alt="Introduction to OS APIs" />

OS Linked Identifiers API [documentation
page](https://docs.os.uk/os-apis/accessing-os-apis/os-linked-identifiers-api):
Specific API help page to help you cross-reference sites across datasets
using Linked Ifentifiers.

<img
src="https://docs.os.uk/os-apis/~gitbook/image?url=https%3A%2F%2F4043944746-files.gitbook.io%2F%7E%2Ffiles%2Fv0%2Fb%2Fgitbook-x-prod.appspot.com%2Fo%2Fspaces%252FoEzqrBzRGoJw7nQyLj1W%252Fuploads%252Fgit-blob-343879c9e3fa10655d6a3c5a61f5f2e664b18e10%252FLIDSOverview.png%3Falt%3Dmedia&amp;width=400&amp;dpr=3&amp;quality=100&amp;sign=5680eafcfcde27ae0e23d8340b095775&amp;sv=3"
width="200" alt="OS Linked Identifiers API" />
