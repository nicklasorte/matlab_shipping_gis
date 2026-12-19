# Red team review: route-cell thinning code

- Date: 2026-12-19
- Target: matlab_shipping_gis@28af7d9 (branch `maritime-thinning`; commits 98f3ba0..28af7d9 on top of 849c933)
- Reviewer: independent agent
- Verdict: **ship with fixes**. The thinning, the route cell CSVs, the site list, and method C are correct. Every number checked recomputes. Fix the limits function before anyone uses its per-site output: RT-01 to RT-03.
- Prior review: none

## Summary

The route cells, the thinning rule, method C, and the committed outputs all hold up:

- Every claimed count recomputes from committed files.
- The Python twin regenerates all five route cell CSVs byte for byte.
- MATLAB regenerates the Hawaii, Puerto Rico and USVI, and Guam CSVs exactly.
- Python and MATLAB both reproduce the 317,555 and 148,551 thinned rows.
- A brute-force search over all 159 sites confirms that `n_cells` sums to the cells within 450 km. The bounding-box prefilter drops nothing, at 72N, at 89.5N, at the dateline, or at Guam.

The problems are in `emc_nexrad_limits_rev1`:

1. Method A isn't exact for more than one time percentage. It prunes against only the last `reliability_pct` column, so with the default `[50 20 10]` it can drop the cell that binds at 50 percent. Reproduced in MATLAB.
2. The fixed takeoff-angle grid (−1 to 5 deg) makes the function stop at elevated coastal sites (PHKM, TJUA, KMUX and others). ITM returns −5.2 deg (NEXRAD) and +5.1 deg (ship) on a 900 m coastal profile at 10 km.
3. The 450 km radius comes from the joint 10 percent statistic. The limits use a stricter criterion: ITM 10 percent loss with coupling exceeded 1 percent of the time. Under that criterion, co-channel interference reaches about 650 to 665 km on smooth earth. 27 sites have their nearest route cell 450 to 665 km away, and the function reports them as having no forbidden channels.

Tests: all 15 MATLAB tests and all 6 Python tests pass. 9 of 14 mutants are killed. The survivors include the RT-01 mutant.

## Findings

### RT-01: Method A pruning and the method D bin selection use only the last time percentage, so a cell that binds at another percentage can be dropped (major), CONFIRMED

- **Location:** `emc_nexrad_limits_rev1.m:135` (`thr = min(store.(mcol(types(t), nrel)))`), `:208` (`d_metric` uses `nrel`), `:156` (`Info.min_loss_minus_fsl_db` uses `rel_names(end)`).
- **Evidence:** ITM loss rises with reliability. On a synthetic profile, L − FSL is −0.002, −0.06 and −0.09 dB at 50, 20 and 10 percent. With the default `[50 20 10]`, the threshold is the 10 percent one, the smallest. A cell is pruned when lb ≥ thr_10, but it is safe to prune at 50 percent only when lb ≥ thr_50 ≥ thr_10. Cells with lb in [thr_10, thr_50) are dropped even though they can bind at 50 or 20 percent.
- **Reproduction:** `reviewer scratch (not committed): repro_rt01_reliability_order.m`, run on the Mac in R2025b Update 4. Setup: three cells, a 50 km probe, a cell at 200 km near free space at every percentage, and dg = 0.
  - `full`: 3 paths computed; at 50 percent, 3045 to 3055 MHz is forbidden, binding cell 3, m_min 148.15 dB.
  - `A`: 2 computed, no 50 percent rows.
  - `ACD`: 2 computed, no 50 percent rows.
  - The same case with `reliability_pct=[10 20 50]` computes all 3 cells and gets the 50 percent row back, so the result depends on the order of the inputs.
- **Failure scenario:** For any percentage other than the last one in the list, the limits can miss forbidden channels. This is non-conservative. Today it is unlikely in practice, because the bound uses dg ≤ 0 while dg at 99 percent is about −45 dB beyond the horizon (`outputs/emc/stat_mag_3050_rev1.csv`). That is why A pruned nothing at KMLB. It becomes live as soon as the bound is tightened. Method D has the same blind spot: it picks refine bins by the 10 percent margin only.
- **Suggested fix:** Keep a cell if lb < min over probes of m_t,r for any r. That is, compare against the largest per-percentage threshold. In `d_metric`, use the minimum margin over percentages. Compute `min_loss_minus_fsl_db` over all loss columns. Add a test whose path loss stub differs by percentage.
- **Failing test:** none in the repo. Mutant M08 (prune against column 1 instead of `nrel`) survives the suite.

### RT-02: Takeoff angles at elevated coastal sites fall outside the fixed −1 to 5 deg grid, so the limits stop at those sites (major), CONFIRMED (ITM mechanism); PLAUSIBLE (real terrain not run)

- **Location:** `emc_nexrad_limits_rev1.m:76` (`el_grid_deg = -1:0.05:5`), `:278–279` (error), `:268–273` (the four-corner lookup adds one step, so an angle of exactly 5 deg also errors).
- **Evidence:**
  - `itm_p2p_rev1` (matlab_itm on the Mac) on a profile with 900 m of ground for 3 km and then sea, both antennas 30 m, gives NEXRAD elevation −5.19, −2.65 and −1.82 deg at 10, 20 and 30 km. The ship elevation is +5.12 deg at 10 km.
  - A smooth-earth line-of-sight check (k = 4/3, ground elevation from `data/nexrad/nexrad_sites_rev1.csv` + 30 m, ship 30 m) over the committed thinned cells: 17 of the 104 sites have line-of-sight cells below −1 deg. Examples: PHKM −3.9 deg (599 cells), TJUA −2.5 deg (1,113), KMUX −1.5 deg (558), KVTX, KSOX, PHMO, KDLH, KMQT.
  - Real-terrain ITM wasn't run: the Mac has no 3DEP tiles for these areas, and download is off.
- **Failure scenario:** At these sites `emc:limits` stops the run. They include San Juan, Kohala, and San Francisco, which are among the sites that matter most for maritime limits. Terrain shadowing near a site may raise some of these angles, but not where the site overlooks open water.
- **Suggested fix:** Build the coupling tables over the angle range the paths need. For example, run ITM first, then set the grid from min and max of `el` plus one step. Or widen the default to about −6 to 8 deg. Keep the loud error for angles beyond what `mutual_antenna_gain` supports.
- **Failing test:** none (no terrain test).

### RT-03: The 450 km radius doesn't cover the limit function's own interference criterion, and sites beyond it are reported as having no forbidden channels (major), PLAUSIBLE

- **Location:** `init_thin_route_cells_rev1.m:12–15` (radius rationale), `docs/plans/route_cell_thinning_plan_rev1.md` ("The thinning radius, 450 km, …"), `emc_nexrad_limits_rev1.m:40` ("A site with no interference at any channel gets no row").
- **Evidence:**
  - The radius figure checks out: the largest `d_km_q10` in `outputs/emc/stat_envelope_sweep_rev1.csv` is 427.1 km (2950 MHz, solid state, ship −6 dB).
  - That number is a joint statistic: interference for 10 percent of the combined time and antenna distribution. The limits use a stricter, separate criterion: m = L_10% − dg_99%.
  - The committed area-mode ITM quantiles (`stat_itm_3050_rev1.csv`, column `q10`) and MAG (`stat_mag_3050_rev1.csv`; dg_99 = −44.9 to −45.7 dB) give L_10(d) < x + dg_99 out to:
    - 650 to 665 km at 3050 MHz (x = 282.6 dB)
    - 650 to 661 km at 2950 MHz
    - 386 to 395 km at 3000 MHz
  - These use the sweep's worst-case ship tuning. With the ship fixed on 3050 MHz, the co-channel row is the same.
  - 27 sites have their nearest route cell 450 to 665 km away. Examples: KLRX 473 km, KMRX 475 km, KHTX 480 km, KDMX 500 km, KTLX 638 km, KBIS 657 km. They get no rows. That reads as "no forbidden channels". It means "not evaluated".
- **Failure scenario:** Inland sites near the edge of the radius are cleared without a check. Terrain over 450 to 650 km of land may give enough loss to clear them, which is why this is PLAUSIBLE, but the code doesn't show it.
- **Suggested fix:**
  - Derive the radius from the criterion the limits actually use (L_10 − dg_99 against the largest x), with margin. That is about 700 km on smooth earth. Or set the radius per site from a smooth-earth screen.
  - Give each site an explicit status in `Info` (cells in radius, evaluated, no interference) so that no cells isn't shown as no interference.
  - Fix the stated rationale.
- **Failing test:** none.

### RT-04: The only end-to-end check of A, C and D (KMLB) has no committed output or log (minor), CONFIRMED

- **Location:** `docs/plans/route_cell_thinning_plan_rev1.md`, "Built" (4,416 of 8,973 cells, same limits as every cell).
- **Evidence:** `grep -rn "KMLB|Melbourne|4,416|8,973"` over the repo's `.md`, `.log`, `.csv`, `.m` and `.py` files finds nothing besides the doc text and unrelated thinned-cell rows. The repo rule says numbers must trace to a committed output file or log.
- **Failure scenario:** Nobody can confirm that method D matched every cell, or at which percentages. Method D is a heuristic: its own help says it is checked by comparing on sample sites. One site where A pruned nothing doesn't test A at all.
- **Suggested fix:** Commit the KMLB `Lim`, `Paths` and `Info` for both `full` and `ACD`, plus the run log with commits for this repo, matlab_itm and mutual_antenna_gain. Check several more sites, including one with terrain and one elevated site, before using D for limits.
- **Failing test:** none.

### RT-05: Tests miss the time-percentage logic, range splitting, and the binding fields (minor), CONFIRMED

- **Location:** `test_nexrad_limits_rev1.m` (every path loss stub returns the same loss at every percentage; one contiguous forbidden range; the binding cell is also the first stored row).
- **Evidence:** Mutation run, 14 mutants. Each text replacement was checked to match exactly once in the intended file. Harness: `reviewer scratch (not committed): mutate_rev1.m`. 9 killed, 5 survived:
  - M08: prune against column 1 instead of `nrel`. This is the RT-01 class.
  - M06: `diff(f) > 2` merges ranges separated by one channel.
  - M11: `bcell = St.cell_id(1)`.
  - M02: `d < r`.
  - M07: `X >= mm`.

  M02 and M07 are boundary mutants with little practical effect.
- **Suggested fix:** Add tests with:
  - a percentage-dependent stub (RT-01)
  - two disjoint forbidden ranges
  - a binding cell that isn't the first computed
  - a cell exactly on the radius
- **Failing test:** none.

### RT-06: The binding fields are per time percentage, not per forbidden range (minor), CONFIRMED (code read; M11 survives)

- **Location:** `emc_nexrad_limits_rev1.m:216–233`.
- **Evidence:** `binding_system`, `binding_cell_id` and `m_min_db` come from the ship type with the smallest m − max_f x. The forbidden channels are the union over both types. Every range row for a percentage repeats one binding cell, even when the other type caused that range.
- **Suggested fix:** Record the binding type and cell per range, or per channel, or document the column as "tightest type at this percentage".

### RT-07: The limits function has no Python twin (minor), CONFIRMED

- **Location:** `emc_nexrad_limits_rev1.m`. The `python/` folder has twins for thinning, A, D and the required loss, but not for the limits.
- **Evidence:** The repo rule (CLAUDE.md) says "Python and MATLAB versions of everything". `python/test_thin_route_cells.py` has no limits test.
- **Suggested fix:** Add a Python twin with injectable loss and coupling functions, and compare on the made-up laydown.

### RT-08: The docs overstate or contradict what was built (minor), CONFIRMED

- **Evidence:**
  - The plan says the branch is "merged to `main`" (line 5–6). `git merge-base --is-ancestor 28af7d9 origin/main` returns not merged; `origin/main` is at 849c933.
  - `docs/plans/next_steps_rev2.md` (Status, December 19) adds "Built…" but keeps the "New step planned… Not built" bullet under it. The status doesn't name the latest commit, which the handoff rule requires.
  - The plan's file table (line 64) describes `route_cells_rev1` with a `source` column and ship density. It also says rasterizing the route polygons "is not used". The built function does point-in-polygon on the route polygons and has neither column.
  - The function help says the ITM-versus-free-space check runs "on every path". It runs on computed paths only. Pruned paths are never checked, so the bound is assumed for them.
  - The docs call the 159 sites "NOAA" sites. The NCEI list includes WSR-88Ds that DoD and FAA run. "NEXRAD (WSR-88D) sites from NOAA NCEI's list" is accurate.
- **Suggested fix:** Correct the four statements, and remove the stale bullet.

## Checks run

| Check | Command or method | Result |
| --- | --- | --- |
| Python tests | `python3 -m pytest -q python/test_thin_route_cells.py` | 6 passed |
| MATLAB tests | `runtests(["test_thinning_rev1.m","test_nexrad_limits_rev1.m"])` in R2025b Update 4 on the Mac, on files fetched at 28af7d9 | 15 of 15 passed |
| Lint | `checkcode` on the 12 changed `.m` files | 0 messages |
| Route cell CSVs (Python) | `python/route_cells.py` for all 5 regions from the committed shapefiles and Guam `.mat`, then `cmp` | All 5 byte-identical (7,310 / 42,801 / 289,468 / 696,936 / 1,697) |
| Route cell CSVs (MATLAB) | `route_cells_rev1` for Hawaii, Puerto Rico and USVI, and Guam | Identical ids and counts (lat difference ≤ 4e-15). Lower 48 and Alaska not run in MATLAB |
| Counts against the run logs | `rerun_logs_20261120/21` source-cell lines | Alaska 26,983 + 16,750 + 245,735 = 289,468. Guam 1,468 + 229 = 1,697. Puerto Rico and USVI 41,237 + 1,564 = 42,801. Hawaii 7,310. Lower 48 684,524 (README) + 12,403 = 696,927, against 696,936 in the CSV (9 more, as disclosed) |
| Global cell ids | Union of the 5 CSVs | 1,038,212 unique. Longitudes −179.975 to 145.735, so no id overflow at ±180 |
| NEXRAD sites | `python/nexrad_sites.py`, then `cmp`, plus a raw-list tally | Identical. 163 NEXRAD = 158 US + 1 Guam + 4 overseas (Azores, Japan, 2 Korea), so 159 |
| Thinned outputs (Python) | `thin_route_cells.py` at 450 km, with and without 10 km lane spacing | 317,555 and 148,551 rows. Same (site, cell) sets. Distance difference ≤ 5e-8 km. `n_cells`, `az_bin` and `ring` equal |
| Thinned outputs (MATLAB) | `thin_route_cells_rev1` on the Hawaii, Puerto Rico and USVI, and Guam cells, all sites | 13,292 rows, identical to the committed rows for those regions |
| Summary | `thinning_summary_nexrad_450km_rev1.csv` | 104 sites with cells. Sums 317,555 and 148,551. `route_cells_in_radius` equals the summed `n_cells` |
| Prefilter safety | Haversine-loose brute force, then exact WGS84 distances for all 159 sites | 0 mismatches in cells within 450 km |
| Edge cases | Synthetic rings of 3,600 cells at 0.5, 100 and 449.9 km around (72, −160), (80, 0), (89.5, 10), (64.5, ±179.9), Guam, (−14, −170), (0, 180) | No cell dropped. 360 azimuth bins each time |
| Method C | `lane_space_route_cells` on the 450 km rows against the committed lane-spaced file. Per-site `n_cells` sums | Identical. Conserved (maximum difference 0) |
| Required loss | `python/emc_lreq_fixed_ship.py 3050`, compared with `nexrad_sweep_lreq_rev1.csv` where the ship lands on 3050 MHz | 19,264 rows. 112 matching rows, maximum difference 5.0e-7 dB. MATLAB against Python 6e-7 not rerun |
| Radius basis | Maximum `d_km_q10` in `stat_envelope_sweep_rev1.csv` | 427.1 km (claim holds). See RT-03 for the criterion mismatch |
| RT-01 repro | `reviewer scratch (not committed): repro_rt01_reliability_order.m` in MATLAB | The binding cell at 50 percent is dropped by A and ACD |
| ITM angles and loss | `itm_p2p_rev1` on a synthetic 900 m coastal profile | NEXRAD elevation −5.19 deg and ship +5.12 deg at 10 km. L − FSL ≥ −0.48 dB at 10 percent |
| Mutation | `reviewer scratch (not committed): mutate_rev1.m`, 14 mutants, each replacement matched exactly once | 9 killed, 5 survived (RT-05) |
| Hygiene | grep of added lines and commit messages for private repo names, GMF, `/Users/`, keys | Clean. Only public NCEI data and public dependencies are named |
| Nested functions | Code read of `compute_paths`, `d_metric`, `limits_of` against the parent's variables | No shared loop variables after ef9f9a3 |

## Not run

- `emc_nexrad_limits_rev1` with real ITM terrain and the `mutual_antenna_gain` tables: the Mac has no 3DEP tiles for the elevated sites, and downloads are slow.
- The KMLB A, C, D against full comparison: its outputs aren't committed (RT-04).
- MATLAB `route_cells_rev1` for the lower 48 and Alaska, and the full MATLAB thinning run. Python matches the committed files, and MATLAB matches on three regions.
- The MATLAB side of the 6e-7 dB `emc_lreq_fixed_ship` agreement.

## Refuted (5)

1. The bounding-box prefilter could drop cells at high latitude or at the dateline. Refuted by the all-site brute force and the synthetic rings.
2. Cell ids could collide across ±180 deg. Refuted: no committed cell lies outside −180 to 180, and every id is unique.
3. The nested functions share the parent's loop variables. Refuted after ef9f9a3.
4. Off-by-one in the forbidden-range run detection. Refuted by code read; mutant M13 is killed.
5. ITM could fall more than 10 dB below free space on short line-of-sight sea paths at 10 percent. Refuted on the synthetic profile (−0.48 dB at worst). Either way, the code stops loudly on computed paths.


## Fix status (December 19, 2026)

| ID | Status | Fix |
| --- | --- | --- |
| RT-01 | Fixed | Method A keeps a cell that could bind at any time percentage for either type; D's metric is the smallest margin over percentages and types; `min_loss_minus_fsl_db` over every percentage. Test `testPruningPerPercentage` (fails on 28af7d9, passes now; Python twin too) |
| RT-02 | Fixed | Takeoff-angle grid -10 to 15 deg in 0.1 deg steps; coupling is the largest at the four grid corners |
| RT-03 | Fixed | Radius 700 km from the limit rule's own reach (655 km co-channel, solid state, sea path); `Info.status` tells evaluated sites from those with no route cells in the radius |
| RT-04 | Fixed | `check_kmlb_limits_rev1.m` and `outputs/thinning/checks/` (A = full and ACD = full for both ship I/N cases, 700 km) |
| RT-05 | Fixed | Tests for the surviving mutants: per-percentage pruning (M08), ranges one channel apart (M06), binding cell (M11), radius inclusive (M02), strict inequality (M07) |
| RT-06 | Fixed | Help text states the binding fields are per site and time percentage, repeated on each range |
| RT-07 | Fixed | `python/emc_nexrad_limits.py` with `python/test_emc_nexrad_limits.py` (the hand cases) |
| RT-08 | Fixed | Plan and status rewritten: merge state, built `route_cells_rev1` description, "computed paths", NCEI sites (NOAA, DoD and FAA radars) |
