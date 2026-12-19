# Plan: thin route cells around a site

DRAFT//PRE-DECISIONAL

Date: December 19, 2026. Status: built (branch `maritime-thinning`, merged
to `main`). See "Built" at the end.

## Finding

A site-by-site interference study, such as a weather radar against
shipborne S-band radars, needs a path loss calculation from the site to the
ship positions near it. The lower 48 alone has 684,524 route cells, so a
terrain path to every cell within a few hundred kilometers of every site is
too slow. This step keeps a small, representative set of route cells around
each site: the nearest route cell in each azimuth bin and each range ring.
Nick approved the thinning on December 19, 2026 ("Dm3 yes to thinning. Add
that as a step to the gis repo").

## What the step does

Input:

- A table of sites: `site_id`, `lat`, `lon` (any source; this repo's tests
  use made-up sites).
- The route cells of one or more regions (0.01° grid cell centers), from
  this repo's outputs.
- Settings: screen radius in km (one value, or one per site), azimuth bin
  width (1° default), range ring width (5 km default).

Output, one row per kept cell and site: `site_id`, `cell_id`, `region`,
`lat`, `lon`, `distance_km`, `azimuth_deg`, `az_bin`, `ring`, and
`n_cells_in_bin` (route cells the kept cell stands for).

Rule: for each site, take the route cells within the screen radius; group
them by azimuth bin and range ring; keep the cell nearest the site in each
nonempty group. Distances and azimuths are on the WGS84 ellipsoid
(`distance` and `azimuth` with `wgs84Ellipsoid`, Mapping Toolbox).

## Step 2: downsample the thinned cells

Nick, December 19, 2026: "Let's figure out how to downsample the shipping
line after we have thinned it out." Nick chose spacing along the lane
(December 19, 2026: "Let's do C and D"; D, coarse then refine, needs a link
budget and belongs to the study). It is an option of
`thin_route_cells_rev1`:

- **Spacing along the lane** (`lane_spacing_km`): within each azimuth bin,
  keep one cell per set length of route, so a long lane on one bearing isn't
  sampled cell by cell.

The option reports the cells kept per site, so a study can compare it
with the plain thinned set. A study that has a link budget can prune
further (for example, drop cells whose free-space loss already meets the
need); that pruning belongs to the study, not this repo.

Checks: the known-answer site gives the expected cells with the option on;
the cells kept with the option on are a subset of the plain thinned set;
MATLAB and Python agree.

## Files

| File | What |
| --- | --- |
| `route_cells_rev1.m` | Route cell centers for a region as a table: `cell_id`, `region`, `lat`, `lon`, `source` (AIS, port approach, fairway, racon), and ship density (distinct large ships per year). The lower-48 `.mat` was saved without grids (`save_grids = false`), so the cells come from a rerun with `save_grids = true` or from the Python cell files (`outputs/2024_2025/viz/viz_cells.npz`, `stability/lower48_routes_2024_2025.npz`); the Guam `.mat` holds its grids. Rasterizing the route polygons is not used, because it may not reproduce the counts. |
| `outputs/<period>/route_cells_<region>_rev1.csv` | The cell list per region, committed, so another study reads small CSV files at a pinned commit without cloning the whole repo (the repo's `.git` is about 1 GB) |
| `thin_route_cells_rev1.m` | The thinning step above |
| `init_thin_route_cells_rev1.m` | Driver: reads a sites CSV and settings, writes the kept cells CSV and a run log with this repo's commit |
| `python/thin_route_cells.py` | Python twin |
| `test_thin_route_cells_rev1.m`, `python/test_thin_route_cells.py` | Tests below |
| `plot_thinned_cells_rev1.m` | Map of one site, all cells and kept cells (`geoscatter`, `geobasemap`) |

## Checks

- **Counts:** `route_cells_rev1` returns the route cell totals in the README
  for each region (684,524 lower 48; 7,310 Hawaii; the Puerto Rico and USVI,
  Alaska, and Guam totals in their outputs).
- **Nearest per group:** for made-up sites and a made-up cell grid, the
  kept cell matches a separate brute-force search (a second implementation,
  not the step itself) in every group.
- **Coverage:** every nonempty azimuth bin and range ring has exactly one
  kept cell; the sum of `n_cells_in_bin` equals the cells within the radius.
- **Known answer:** a site with cells on one bearing at 10, 12, and 30 km
  and a 5 km ring keeps the 10 km and 30 km cells and drops the 12 km cell.
- **Edges:** a site with no cells within the radius returns an empty table,
  not an error; a bin that straddles 0° and 360° is one bin; sites near
  180° longitude (Alaska, Guam) give correct azimuths.
- **Twins:** MATLAB and Python keep the same cells for the same inputs, and
  distances agree within 1 m.
- `checkcode` clean; tests pass.

## Limits

- The rule keeps the nearest cell in each group. Terrain can make a farther
  cell in the same group worse (a near cell behind a headland, a far cell in
  open water). The user of this step checks that case with path loss on all
  cells of a sample of groups before relying on the thinned set.
- Ship density is carried as `n_cells_in_bin` only; aggregate studies that
  need traffic weights read them from the day caches.

## Built

| Piece | Files | Check result |
| --- | --- | --- |
| Route cell CSVs | `route_cells_rev1.m`, `python/route_cells.py`; `outputs/route_cells/route_cells_<region>_rev1.csv` | MATLAB and Python identical (counts, ids, coordinates). Counts match the run logs exactly for Hawaii (7,310), Puerto Rico and USVI (42,801), Alaska (289,468) and Guam (1,697); the lower 48 has 696,936 against 696,927 in its log (684,524 plus 12,403 St. Lawrence cells), 9 cells (0.001 percent) more |
| NEXRAD sites | `read_nexrad_sites_rev1.m`, `python/nexrad_sites.py`; `data/nexrad/` (NOAA NCEI list, December 19, 2026) | 159 NEXRAD sites in the United States and its possessions; twins identical |
| Thinning and method C | `thin_route_cells_rev1.m` (option `lane_spacing_km`), `lane_space_route_cells_rev1.m`, `python/thin_route_cells.py`; `init_thin_route_cells_rev1.m` | Known-answer, wrap-at-360, radius, and brute-force tests pass in both languages |
| Methods A and D | `prune_route_cells_rev1.m`, `free_space_loss_db_rev1.m`, `refine_route_cells_rev1.m` (Python twins in `python/thin_route_cells.py`) | Hand-worked tests pass |
| Thinned cells around the NOAA sites | `outputs/thinning/thinned_cells_nexrad_450km_rev1.csv` (317,555 rows), `..._lane10km_rev1.csv` (148,551 rows), `thinning_summary_nexrad_450km_rev1.csv`, `thinning_run_rev1.log` | 104 of 159 sites have route cells within 450 km; MATLAB and Python give the same rows |
| Limits per site | `emc_nexrad_limits_rev1.m` (A, C, D, forbidden channels per time percentage), `emc_lreq_fixed_ship_rev1.m` with `python/emc_lreq_fixed_ship.py` | Required loss: MATLAB and Python agree to 6e-7 dB over 19,264 rows, and equal the committed sweep where the ship tunings coincide (112 rows). Limits: hand-worked tests pass |

The thinning radius, 450 km, is the largest NEXRAD-to-ship separation
exceeded 10 percent of the time over every case in
`outputs/emc/stat_envelope_sweep_rev1.csv` (427 km), plus about 5 percent.

Method A (free-space pruning) is exact but weak: beyond the radio horizon
the ITM loss is far above free space, so a free-space lower bound rarely
reaches the smallest computed loss. On the first site run (Melbourne,
Florida) it dropped none of 8,973 cells; C and D cut the computed paths to
4,416 and gave the same limits as every cell.
