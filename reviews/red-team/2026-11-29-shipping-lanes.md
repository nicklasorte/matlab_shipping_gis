# Red team review: shipping-lanes routes and zones code and working paper

DRAFT//PRE-DECISIONAL

- **Date:** 2026-11-29
- **Target:** `nicklasorte/matlab_shipping_gis` at `57feaeb` (routes and zones code; the `emc_*` files and `emc_radar_in_sim/` are out of scope), and the working paper "2.7 GHz Study: Large-Ship Routes and Frequency-Dependent Zones", Claude Doc revision 680 (same text as `docs/2.7GHz_Routes_and_Zones_Sections_DRAFT.docx`).
- **Reviewer:** independent agents: numbers, code and tests, method and paper with an opposing filer, and a calibration reviewer on a seeded copy. The reviewers got the target, the sources, and the pass conditions, but not the drafting history or `docs/review/` and `docs/plans/`. Every finding below was re-checked by the lead before it went in. The reviewers are the same model family as the drafter, so a human or a different model should also review before anything leaves the organization.
- **Verdict:** ship with fixes (for internal circulation). The paper's numbers are sound, but the committed zone files and two tables don't match the paper, and Appendix B cites a superseded ITU Recommendation.
- **Prior review:** none in `reviews/red-team/`. Rounds 1 to 6 are in `docs/review/`; the status of their open items is under "Prior findings".

## Summary

The most serious problem is that the lower-48 zone files committed in `outputs/2024_2025/` are from the November 17 run, before the St. Lawrence cells were added. Their 100 km land area is 1,264,979 km², not the paper's 1,270,233 km², so anyone who uses the Table 7 files gets zones without the 5,254 km² of northern Maine the paper says are included. Separately, Table 3's total leaves out the same 12,403 St. Lawrence cells. Appendix B describes solid-state ship radars from the superseded ITU-R M.1460-1, while M.1460-2, in force, lists a solid-state IMO radar (No. 3B) at 170 kW, which contradicts the appendix and is the value the EMC paper uses.

Of 214 numbers checked against committed outputs, 186 matched, 3 were wrong, and 25 were untraceable within the reviewers' scope. All the untraceable numbers trace to files in `docs/review/` or are known open items (R5NUM2-6, R5NUM2-7).

## Prior findings

| ID | Finding | Status | Evidence |
|---|---|---|---|
| R5MET-3 | Log the git commit at the start of each run | Fixed | `shipping_zone_rev1.m` stamps the commit (`git_commit_stamp_rev1`); `test_route_rules_rev1/test_git_commit_stamp` passes |
| R5MET-4 | St. Lawrence below Montreal has no route cells | Fixed | 12,403 St. Lawrence cells in the base run (`outputs/rerun_logs_20261120/lower48.log`); `decision_variant='no_st_lawrence'` |
| R6NUM-3 | Stale grid comment in the Guam entry point | Fixed | Header of `init_shipping_zone_guam_rev1.m` no longer states a grid |
| R6MET-3 | No MATLAB twin of the Guam link script, no test | Fixed | `guam_cnmi_links_rev1.m`; `test_guam_links_rev1` passes (run 2026-11-29) |
| R5NUM2-1, R5MET-5 | Section 5.3 uses 318,210 (400-hexagon run) for the base | Open | Pending suggestion not accepted; rev 680 line 425 still says 318,210; base is 245,735 (`alaska_d2.log`) |
| R5NUM2-3 and related | "lost 12% of its land" against 10% in Table 8 | Open | Pending suggestion not accepted; rev 680 line 115 |
| R5NUM2-2 | GT check on duplicated matches | Open | `outputs/paper_values_rev1.json` still has 4,269 matches and 75 dropped (rows, not ships); `data/wikidata_imo_gt_len.csv` has 1,058 duplicate IMOs. "Half" survives deduplication (51.4%) |
| R5NUM2-6 | Stress outputs in `docs/review/`, not `outputs/`, and not rerun on current routes | Open | Section 1.5, 1.10, 1.4 and A.8 sensitivity numbers trace only to `docs/review/*.csv` |
| R5NUM2-7 | Per-region sites check (Lahaina, Port Allen, Vieques, Red Dog) | Open | No committed output holds these distances |
| R5MET-7 | Missing Python twins | Open | No Python twin of the contour, foreign-side clip, land intersection, or area (`field_to_zone_polyshape_rev1.m`, `polyshape_area_km2_rev1.m`), of `port_relax_cells_rev1.m`, or of the `underway` variant (`ais_cells_py_rev1.py:75` hardcodes `sog0`). The paper's land areas rest on MATLAB alone |
| R5MET-8 | Silent skips in the decision-table and other scripts | Open | `python/decision_table.py:56-61` writes the table with 16 of 17 logs missing and exits 0 (failing test below); `python/ship_viz_products.py:313-315` skips a site with no port-check row |
| R5MET-9 | Tests for the filters and variants | Open | See RT-04 |
| R5MET-10 | Drop SOG 102.3 ("not available") from the under-way filter | Open | `ais_large_ship_cells_rev1.m:81-82` keeps `sog>=min_sog_kn` with no 102.3 exclusion |
| R6NUM-4 | MarineCadastre "may be incomplete" quote for Guam | Open | Not found in the MarineCadastre 2024 metadata (InPort 73064) |
| R6MET-4 | 35 Guam link cells on land | Open | Unchanged |
| R6 opposing | Independent traffic source for Saipan and Tinian | Open | NOAA Vessel Transit Counts come from the same Coast Guard receiver network as the AIS points (InPort 75938), so Section 7.3's NOAA check can't rule out a receiver gap |
| R5OPP-1 (D7), R5MET-1, R5OPP-11 | Tug-barge layer in the base; Great Lakes layer by box; population measure | Open (your calls) | Reviewers raised all three again. The tug-barge layer has no carriage basis by the paper's own PSIX data; the Great Lakes layer holds a quarter of the zone land; the paper reports land only (population was removed from the decision table on November 20) |

## Findings

### RT-01: Committed lower-48 zone files are from the run without the St. Lawrence cells (major) — CONFIRMED

- **Location:** `outputs/2024_2025/shipping_zone_2024_2025_ships_{25,50,100}km_land.shp`, the `band_*` files, and the run log beside them; paper Table 7 (line 306), Section 3 (line 328), Table 8 base row.
- **Evidence:** Area of the committed land files in EPSG:6933 (geopandas): 301,168 / 638,688 / 1,264,979 km². These equal the no-St. Lawrence run (`rerun_logs_20261120/no_st_lawrence.log`); the base run (`lower48.log`, "Extra source cells: 12403") gives 301,161 / 638,713 / 1,270,233 km², the values in the paper and `CLAUDE.md`. The files and `shipping_zone_2024_2025_run.log` were last committed in `6832d1f` (2026-11-17); the St. Lawrence base run is from 2026-11-20. The decision-run land files are stale too: `underway` files 295,536 / 629,253 / 1,254,285 against the log's 295,525 / 629,288 / 1,259,563; `great_lakes_only` files 74,385 / 172,315 / 356,112 against 74,417 / 173,019 / 359,228.
- **Failure scenario:** Someone takes the Table 7 zone files for a coordination or auction study and gets zones that leave out the 5,254 km² of northern Maine within 100 km of the St. Lawrence that the paper says are included. A reviewer's spot check reported Estcourt Station, Maine, 50.5 km from the St. Lawrence cells, outside the committed 100 km file.
- **Suggested fix:** Commit the zone files and run log from the November 20 base run (and the current decision runs), then run the test below.
- **Failing test:** `test_zone_files_match_paper.py` (held in the review workspace, not committed). Output: `AssertionError: 100 km: file 1264979 km^2, paper 1270233 km^2` (25 and 50 km pass within 50 km² of noise).

### RT-02: Table 3's total leaves out the 12,403 St. Lawrence cells (major) — CONFIRMED

- **Location:** Paper Table 3, lines 105-113.
- **Evidence:** The rows (658,865 + 11,682 + 13,964 + 13) sum to the stated 684,524, but `lower48.log` also adds "Extra source cells: 12403 (12403 not already route cells)", and `shipping_zone_rev1.m:155-232` adds each source only where new. The zone source set is 696,927 cells; Figure 1, Section 3, and Table 8 all include the St. Lawrence cells.
- **Failure scenario:** Anyone reconciling Table 3 against the routes shapefile or the zone sources is 12,403 cells off.
- **Suggested fix:** Add the row "St. Lawrence cells (Canadian and World Bank density), 12,403" and make the total 696,927.

### RT-03: Appendix B relies on the superseded ITU-R M.1460-1; M.1460-2 lists a 170 kW solid-state IMO radar (major) — CONFIRMED

- **Location:** Paper lines 816, 825 ("ITU-R M.1460-1 (2006) describes magnetron radars only"), 823 ("Solid-state radars transmit at less than 1% of a magnetron's peak power"), 851.
- **Evidence:** M.1460-2 (02/2015) is in force. Its Table 1 lists Radar No. 3B, "a solid state output device radar that conforms to the design requirements of IMO minimum performance requirements and IEC 62388", with a maximum peak power of 170 kW, pulses of 0.1, 5 and 33 µs, and eight 20 MHz channels from 2920 to 3080 MHz (read from the ITU Word file). Every solid-state model in `data/ship_radar_models.csv` is 200-600 W (Kelvin Hughes SharpEye 200 W), consistent with the appendix. So either M.1460-2's 170 kW is a units slip or Radar No. 3B is unlike the commercial radars. This review can't tell which.
- **Failure scenario:** An opposing party points out that the appendix cites the wrong ITU version and that the version in force lists a solid-state ship radar at a much higher power. The EMC working paper uses the 170 kW value (`data/emc/radar_modes_rev1.csv`, `3B` rows), so the two papers contradict each other by about 29 dB on solid-state peak power.
- **Suggested fix:** Cite M.1460-2 and state the conflict between its Radar No. 3B and the data sheets; settle which power the EMC analysis should use. The method reviewer's other points on M.1460-2 (Annex 3: Radar B's detection probability fell "for I/N values above -12 dB for all of the unwanted signals that used a digital modulation"; Table 4: antenna height "typically 10-50 m") should be added next to the -6 dB criterion. Its claim that Radar No. 3B is 200 W was wrong (200 kW is Radar No. 3A) and is not carried here.

### RT-04: The Python tests miss most planted bugs (major) — CONFIRMED

- **Location:** `python/test_known_answer.py`, `python/test_route_rules.py`.
- **Evidence:** In a scratch copy, 12 of 16 mutations to the Python twin survived the 15 tests and the known-answer check: the length cutoff (`>=` to `>`, and 100 to 120 m, `ais_cells_py_rev1.py:155` and `:55`), the IMO rule (`:156`), the vessel types (`:54`), the 0-360 wrap (`:106`), the Alaska column shift (`python/alaska_grid_to_180.py:39`), the flag index and jump threshold (`python/flagged_pairs_day.py:47,50`), box edges (`python/ship_split.py:23`), the min-ships rule (`python/ship_route_rules.py:130`), chord-to-arc (`python/ship_viz_products.py:84`), and the prefilter (`ais_prefilter.py:24`). The lead reproduced the length-cutoff mutation: 15 passed, known-answer exact. The causes: the synthetic day has only 200 m and 90 m type-70 ships with IMO numbers; the Alaska check uses the direct -180 grid, not the production path; the jump check asserts only that at least one report is flagged.
- **Failure scenario:** A change that drops every ship reporting exactly 100 m passes CI.
- **Suggested fix:** Add the 11 gap tests in `test_redteam_r2.py` (held in the review workspace); they pass now and fail under each surviving mutation.

### RT-05: Section 7.3 counts Guam ports two ways (minor) — CONFIRMED

- **Location:** Paper line 480: "reaches 3 of 4 ports, with 22,156 cells".
- **Evidence:** `outputs/guam/guam_route_rules_rev1.json`, unique-ships threshold 1: `ports_within_2km` 3, `ports_connected_to_hub` 2. Table 10 and Section 7.1 count by connection.
- **Failure scenario:** The rule looks better than the NOAA counts ("no threshold reaches more than 2") when, counted the same way, it reaches the same 2 of 4.
- **Suggested fix:** Say "2 of 4 connected (3 within 2 km)", and fix "in either year, counted over both years together".

### RT-06: Table 8 shows the St. Lawrence change as 0% (minor) — CONFIRMED

- **Location:** Paper line 342: "1,264,979 (0%)".
- **Evidence:** `decision_table_rev1.csv` gives -0.4% (5,254 km², stated in the paragraph above the table).
- **Suggested fix:** Show -0.4%.

### RT-07: Area noise isn't stated, and one change has the impossible sign (minor) — CONFIRMED

- **Location:** Paper line 330 ("less than 0.01%"), line 324 ("no land in a D km zone lies more than D km from a route").
- **Evidence:** Adding the St. Lawrence source cells shrinks 25 km land from 301,168 to 301,161 km² (`no_st_lawrence.log`, `lower48.log`); adding sources can't shrink a distance zone, so this is polygon simplification noise (0.005 degree, `shipping_zone_rev1.m:288,331`).
- **Suggested fix:** State a noise floor of a few tens of km² and soften "no land".

### RT-08: Alaska binning disagrees between the two code paths on grid lines (minor) — CONFIRMED

- **Location:** `ais_cells_py_rev1.py:105-107` against `python/alaska_grid_to_180.py:37-40`.
- **Evidence:** For longitudes exactly on a grid line, the production path (0-360 grid, then shift) and the direct -180 grid put a report in adjacent cells (4,988 of 200,000 two-decimal longitudes); a report at +180.0 is kept by one path and dropped by the other.
- **Failure scenario:** A MATLAB-built Alaska cache would differ from the committed Python caches by one column for about 2.5 × 10⁻⁵ of reports. No paper number moves.
- **Suggested fix:** Bin Alaska directly on the -180 grid, or document the tie rule.
- **Failing test:** `test_bug_alaska_paths_agree_on_grid_lines` fails for -160.81, -146.09, and 180.0.

### RT-09: Day-log report counts mean different things in the two languages off the lower-48 grid (minor) — CONFIRMED

- **Location:** `ais_cells_py_rev1.py:167-168` against `ais_large_ship_cells_rev1.m:86`.
- **Evidence:** Python counts kept reports and ships inside the grid only; MATLAB counts every kept report.
- **Suggested fix:** Use one definition and name it in both.
- **Failing test:** `test_bug_report_counts_mean_the_same_on_every_grid` fails.

### RT-10: Hawaii "all of the main islands" at 100 km (minor) — CONFIRMED

- **Location:** Paper line 382.
- **Evidence:** 16,717 of 16,725 km² of grid land (`hawaii.log`); 8 km² short.
- **Suggested fix:** "nearly all (99.95%)".

### RT-11: Decision table labels the Guam no-links run as the base (minor) — CONFIRMED

- **Location:** `outputs/decision_table_rev1.csv`, Guam row: "Base: Guam and the Northern Mariana Islands", 531 / 647 / 647 from `guam.log`.
- **Evidence:** The paper's base is 872 km² with `cnmi_links=true` (`rerun_logs_20261121/guam_cnmi_links.log`; `CLAUDE.md`).
- **Suggested fix:** Label the row "without links" and add the links run.

### RT-12: Unsourced receiver passband sets the zone's frequency reach (minor) — CONFIRMED

- **Location:** Paper line 302: "ship radar receivers pass roughly 2700-3200 MHz before their filters".
- **Evidence:** No citation; the sentence decides whether zones extend below 2900 MHz.
- **Suggested fix:** Cite a data sheet or measurement, or mark it as an assumption.

### RT-13: Reproducibility gaps (minor) — CONFIRMED

- **Location:** `python/st_lawrence_map.py:3-4` (hardcoded session scratch path and `/home/claude/...`); `/opt/homebrew/bin/zstd` defaults in the download code; no Python requirements file; `data/ref/ais-transit-count-2024.tif` not committed (`python/ship_route_rules.py:42` needs it, so the Hawaii K and T calibration can't be rerun from a clone).
- **Suggested fix:** Take paths as arguments, add `requirements.txt`, and commit the transit-count raster or a script that fetches it.

### RT-14: Section openers state example-distance land shares as results (minor) — PLAUSIBLE

- **Location:** Section 4 opener (line 350: "a 50 km zone would cover 84% of the state's land"), Sections 5, 6, 7 openers, Figure 4 alt text.
- **Evidence:** The warning that 25/50/100 km are examples, not EMC results, appears only in Sections 2 and 3 (lines 296, 300-302).
- **Failure scenario:** "84% of Hawaii" or "16% of the lower 48" is quoted as the protection footprint.
- **Suggested fix:** Add "example distance" to each opener and zone caption (a suggestion for you, since it rewords text).

### RT-15: SOLAS carriage stated without the construction-date clause (minor) — PLAUSIBLE

- **Location:** Paper line 21.
- **Evidence:** SOLAS Regulation V/19.1.2 lets ships built before 1 July 2002 keep equipment meeting the earlier regulations (method reviewer, from the UK copy of SOLAS V; the lead didn't reread it). Whether the earlier rules required a 3 GHz radar by tonnage wasn't verified.
- **Suggested fix:** Check the pre-2002 requirement and, if it differs, estimate the share of kept ships built before 2002.

### RT-16: Route sources stop at the 66° W grid edge (minor) — PLAUSIBLE

- **Location:** Paper lines 13 and 291 (route "to Cabot Strait").
- **Evidence:** The lower-48 grid ends at 66° W (`outputs/2024_2025/census_land_in_grid_rev1.json` note; `init_shipping_zone_rev1.m:17`), so St. Lawrence cells east of it and any Bay of Fundy traffic east of 66° W can't be zone sources. Figure 1 draws the route to Cabot Strait; the zones can't use that part. The effect on Maine wasn't tested.
- **Suggested fix:** Say that zone sources stop at 66° W.

## Opposing filer and hardest questions

**Opposing filer (commercial wireless), from public sources:** ship radars sit almost entirely in 3020-3080 MHz (M.1460-2: carrier frequencies "concentrated almost completely in the region between 3 020 and 3 080 MHz"; Appendix B agrees), so 2900-3020 MHz needs emission and filter rules, not zones. The zones mark any cell a large ship crossed (344,850 of 658,867 AIS cells saw fewer than 10 ships) and could be replaced by dynamic protection like the CBRS Dynamic Protection Areas (47 CFR Part 96; cited from general knowledge, not fetched). The tug-barge layer falls on the paper's own PSIX data; the Great Lakes layer has no carriage rule (SOLAS V/1 excludes Great Lakes-only ships; 33 CFR 164.35 requires "a marine radar system" with no band); pre-2002 ships may need no S-band radar; land area without terrain overstates inland reach.

**Opposing filer (maritime):** the 100 m cutoff drops S-band ships of 80-100 m (land +12-13% at 80 m); fishing and Navy radars aren't modeled; M.1460-2 trials found detection loss for digitally modulated interference above about -12 dB I/N.

**What survives:** the route network, the data sources and filter funnel, the Wikidata proxy test (98.1% recall, 99.6% precision for cargo, tanker and passenger ships), the port-reach checks, the sensitivity tables, MATLAB-Python agreement on route cells, and the paper's candor about its limits. **What doesn't, as written:** land area as the only impact measure, example distances read as results, the base-case layers without a carriage basis, and the Appendix B radar parameters.

| # | Hardest question | Answered? | Where |
|---|---|---|---|
| 1 | What interference result justifies 25/50/100 km, and what decision do the zones feed? | No | Section 2 is a placeholder (line 296) |
| 2 | How many people and which license areas are inside each zone? | No | Not in the paper (R5OPP-11) |
| 3 | What share of these ships carry S-band radar, including lakers and tugs? | Partly (stated as unknown) | Lines 21, 102, 286 |
| 4 | Why protect 2900-3020 MHz if ship radars sit at 3020-3080 MHz? | Partly | Appendix B.2 (line 855); line 302 defers to the EMC analysis |
| 5 | Why static zones instead of position-based protection? | No | Not in the paper |

## Checks run

| Check | Result |
|---|---|
| Python tests from a fresh clone (`pytest -q python/`) | 15 passed |
| Known-answer reference case (`python/test_known_answer.py`) | Exact (37 and 2 pairs; jump flagged) |
| MATLAB tests on the Mac (`test_shipping_zone_rev1`, `test_route_rules_rev1`, `test_water_clip_rev1`, `test_guam_links_rev1`) | 30 passed, 0 failed, 2 filtered (parallel tests, no pool); run on the Mac clone at `57feaeb`, not a fresh clone |
| Paper numbers against committed outputs | 214 checked: 186 match, 3 wrong (RT-02, R5NUM2-1, R5NUM2-3), 25 untraceable outside `docs/review/` |
| Land areas in `CLAUDE.md` against logs and decision table | Match |
| Committed zone files against the paper | Fail at 100 km (RT-01) |
| MATLAB-Python twin agreement on real data | Lower-48 route cells within 2 (658,865 / 658,867); Hawaii 7,310 both; distance fields identical for Hawaii, PR-USVI, Alaska; Alaska caches equal the column shift in all 104 files |
| Mutation check (Python) | 4 of 16 caught (RT-04); lead reproduced one |
| Failing tests for confirmed code findings | 6 fail as expected: RT-01 (1), RT-08 (3), RT-09 (1), R5MET-8 (1) |
| Calibration: seeded copy with 3 planted number errors | 3 of 3 caught |
| Sourced claims spot-checked | 9 checked; 7 hold, M.1460-1 superseded (RT-03), SOLAS clause incomplete (RT-15) |
| Secrets and uncleared data | None found |

## Not run

- **MATLAB tests from a fresh clone:** the Mac clone holds about 1,000 untracked files, so a test that depends on an uncommitted file wouldn't show up. A fresh clone on the Mac (1.5 GB) would show that.
- **Parallel and multi-session MATLAB tests:** filtered with no pool. Starting `parpool('Processes',2)` first would run them.
- **MATLAB static analysis (`checkcode`) of the routes code:** not run in this review.
- **Rerunning the pipelines from AIS:** the AIS day files aren't in the clone; every check recomputed from committed outputs instead.
- **Land area of the `no_tug`, `both_years`, and `no_great_lakes` decision runs from shapefiles:** no land files are committed for them.
- **Pre-2002 SOLAS radar rule, 47 CFR 2.106 NEXRAD footnotes, DFO and World Bank dataset pages:** not reached.

## Refuted

Five candidate findings were dropped: "the paper never mentions population" stated as a defect (it's a known open call, R5OPP-11, listed under prior findings); "Radar No. 3B is 200 W" (Table 1 says 170 kW); the stale `census_land_in_grid_rev1.json` share (a review artifact; the paper's 16% is right); the stale Alaska sensitivity CSV label (not cited by the paper); and `test_known_answer.py` rewriting committed files (output identical, `git status` clean).

## Outside scope: for the EMC paper

RT-03's conflict reaches the EMC working paper: its solid-state cases use Radar No. 3B at 170 kW (M.1460-2 Table 1), about 29 dB above every commercial solid-state S-band data sheet in this repo (200-600 W). If the data sheets are right, the EMC paper's solid-state distances are too long.

## Fix status, November 30, 2026

Fixed on `main` (code commits `1b6a166` and `4598b36`; paper at doc revision 693):

- **RT-01:** November 20 zone files committed (`b8454bc`).
- **RT-02:** Table 3 St. Lawrence row (doc revision 681).
- **RT-03 (paper part):** Appendix B now cites ITU-R M.1460-2, states Radar No. 3B (solid-state, 170 kW, eight 20 MHz channels in 2920-3080 MHz) against the 200-600 W data sheets, adds the Annex 3 quote and the 10-50 m antenna height, and scopes "less than 1% of a magnetron's peak power" to the data sheets. **Open for Nick:** which peak power the EMC paper uses.
- **RT-04, RT-08, RT-09, RT-11, R5MET-8:** code fixes; tests pass (34 Python tests, known-answer case exact, mutation harness 16 of 16).
- **RT-05:** Guam rule now reads "connects 2 of the 4 ports (3 are within 2 km of a route cell)".
- **RT-06:** Table 8 "(0%)" now "(−0.4%)".
- **RT-07:** noise-floor sentence added; "no land … more than D km" softened as a suggestion for Nick (`sg_rbypi0e05f`).
- **RT-10:** Hawaii 100 km zone now "nearly all (99.95%) of the main islands' land".
- **RT-13:** no hardcoded session paths; `requirements.txt`; NOAA raster read over HTTP when no local copy (`zstd` settings left as parameters).
- **RT-15:** SOLAS second-9 GHz option added where the paper says which ships "must carry a 3 GHz radar"; Regulation 19.1.2 (ships built before July 1, 2002) noted.
- **RT-16:** St. Lawrence text says the zone runs use only cells west of 66° W.

Not done:

- **RT-12:** the passband wording already has an open suggestion (`sg_0z7ud855px`); left for Nick.
- **RT-14:** "example distance" in the section openers; not yet laid as suggestions.
