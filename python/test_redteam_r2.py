"""Red-team round 2 tests for the routes-and-zones Python code.

Run: python3 -m pytest -q python/test_redteam_r2.py (red team review 2026-11-29; BUG tests fail until RT-08, RT-09 and R5MET-8 are fixed)
Set RT_ROOT to point at another copy of the repo (the mutation harness does).

Tests marked "BUG" fail on commit 57feaeb because of a finding.
Tests marked "GAP" pass on 57feaeb and fail under a mutation the repo's own
tests let through.
"""
import io
import os
import subprocess
import sys
import tempfile

import numpy as np
import pytest
import scipy.io

ROOT = os.environ.get("RT_ROOT", os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
sys.path.insert(0, ROOT)
sys.path.insert(0, os.path.join(ROOT, "python"))
import ais_cells_py_rev1 as cells  # noqa: E402
import flagged_pairs_day as fp  # noqa: E402

HDR = ("mmsi,base_date_time,longitude,latitude,sog,cog,heading,vessel_name,imo,call_sign,"
       "vessel_type,status,length,width,draft,cargo,transceiver\n")


def row(mmsi, lat, lon, length=200, vt=70, imo="IMO9000001"):
    return f"{mmsi},2030-01-02T00:00:00,{lon},{lat},12,90,90,T,{imo},C,{vt},0,{length},30,10,70,A\n"


def pairs(text, grid=None, filt="main"):
    res = cells.process_stream(io.BytesIO((HDR + text).encode()), {filt: cells.FILTERS[filt]}, grids=(grid,))
    return res[(grid, filt)]


# ---------------------------------------------------------------- BUG tests

def _alaska_cell_via_shift(lat, lon):
    """Production path: 'alaska' (0-360) grid, then python/alaska_grid_to_180.py's column shift."""
    r, c, ok = cells.discrete(np.array([lat]), np.array([lon]), "alaska")
    nr = cells.grid_size("alaska")[0]
    if not ok[0] or c[0] <= 800:
        return None
    return int(r[0] + (c[0] - 800 - 1) * nr)


def _alaska_cell_direct(lat, lon):
    """Direct path: the 'alaska180' grid (what MATLAB's georefcells([51 72],[-180 -129]) bins on)."""
    r, c, ok = cells.discrete(np.array([lat]), np.array([lon]), "alaska180")
    return int(r[0] + (c[0] - 1) * cells.grid_size("alaska180")[0]) if ok[0] else None


@pytest.mark.parametrize("lon", [-160.81, -146.09, 180.0])
def test_bug_alaska_paths_agree_on_grid_lines(lon):
    # BUG (C2): both paths must put a report in the same alaska180 cell.
    # lat 60.005 is row 901 on both grids (row = floor((60.005-51)*100)+1 = 901).
    # lon -160.81: half-open column = floor((-160.81+180)*100)+1 = 1920 -> cell 901+1919*2100 = 4,030,801.
    #   Direct path gives 4,030,801; the shift path gives 4,028,701 (column 1919).
    # lon 180.0 (same meridian as -180): the shift path keeps it in column 1 (cell 901); the direct path drops it.
    assert _alaska_cell_via_shift(60.005, lon) == _alaska_cell_direct(60.005, lon)


def test_bug_report_counts_mean_the_same_on_every_grid():
    # BUG (C5b): MATLAB ais_large_ship_cells_rev1.m:86 counts every kept report (num_row_kept)
    # before binning, whatever the grid. Python counts all kept reports on the lower-48 grid
    # but only in-grid reports on other grids (ais_cells_py_rev1.py:167-168).
    # Two kept reports, one inside the Hawaii grid and one in the lower 48 -> MATLAB: 2 rows, 2 MMSI.
    text = row(366000001, 21.005, -157.905) + row(366000002, 30.005, -80.005)
    _, rows_kept, mmsi_kept = pairs(text, grid="hawaii")
    assert (rows_kept, mmsi_kept) == (2, 2)   # MATLAB semantics; Python gives (1, 1)


def test_bug_decision_table_fails_loudly_on_missing_log():
    # BUG (C5a): a run whose log is missing is dropped from outputs/decision_table_rev1.csv with
    # no error (python/decision_table.py:56-61). Expected: a nonzero exit naming the missing log.
    with tempfile.TemporaryDirectory() as work:
        root = os.path.join(work, "repo")
        os.makedirs(os.path.join(root, "python"))
        os.makedirs(os.path.join(root, "outputs"))
        src = open(os.path.join(ROOT, "python", "decision_table.py")).read()
        open(os.path.join(root, "python", "decision_table.py"), "w").write(src)
        logs = os.path.join(work, "logs")
        os.makedirs(logs)
        # only the base lower-48 log; the other 16 runs are missing
        open(os.path.join(logs, "lower48.log"), "w").write(
            "25 km: 1 regions, U.S. land in zone 1 km^2\n50 km: 1 regions, U.S. land in zone 2 km^2\n"
            "100 km: 1 regions, U.S. land in zone 3 km^2\n")
        r = subprocess.run([sys.executable, os.path.join(root, "python", "decision_table.py"), logs],
                           capture_output=True, text=True)
        assert r.returncode != 0, "decision table written with 16 of 17 runs missing and no error"


# ---------------------------------------------------------------- GAP tests

def test_gap_length_cutoff_is_inclusive_at_100_m():
    # A ship reporting exactly 100 m passes (>= 100); 99.9 m does not.
    # Cell for (30.005, -80.005): row floor(8.005*100)+1 = 801, col floor(49.995*100)+1 = 5000,
    # index 801 + 4999*2800 = 13,998,001.
    p, _, _ = pairs(row(366000001, 30.005, -80.005, length=100) + row(366000002, 30.005, -80.005, length=99.9))
    assert p.tolist() == [[13998001.0, 366000001.0]]


def test_gap_imo_rule():
    # No IMO: dropped for cargo (70), kept for military (35) and law enforcement (55).
    text = (row(366000001, 30.005, -80.005, vt=70, imo="") + row(366000002, 30.005, -80.005, vt=35, imo="")
            + row(366000003, 30.005, -80.005, vt=55, imo=""))
    p, _, _ = pairs(text)
    assert sorted(p[:, 1].astype(int).tolist()) == [366000002, 366000003]


def test_gap_vessel_type_list():
    # Kept: 0, 33, 35, 55, 60-99. Dropped: 30 (fishing), 31 (towing goes to the towing filter), 52, 59.
    keep = [0, 33, 35, 55, 60, 69, 70, 89, 90, 99]
    drop = [30, 31, 52, 59]
    text = "".join(row(366000000 + t, 30.005, -80.005, vt=t) for t in keep + drop)
    p, _, _ = pairs(text)
    assert sorted(p[:, 1].astype(int).tolist()) == sorted(366000000 + t for t in keep)


def test_gap_dateline_wrap_on_0_360_grid():
    # 'alaska' grid runs 172..231 in 0-360 longitude. -179.995 -> 180.005 -> column
    # floor((180.005-172)*100)+1 = 801; 179.995 -> column 800. Row for 60.005: 901. nr = 2100.
    p, _, _ = pairs(row(366000001, 60.005, -179.995) + row(366000002, 60.005, 179.995), grid="alaska")
    assert sorted(p.astype(int).tolist()) == [[901 + 799 * 2100, 366000002], [901 + 800 * 2100, 366000001]]


def test_gap_alaska_grid_to_180_shift(tmp_path, monkeypatch):
    # Column 801 of the 0-360 grid (180.00-180.01) must become column 1 of the -180 grid; column 800 is dropped.
    import importlib
    mod = importlib.import_module("alaska_grid_to_180")
    data = tmp_path / "data"
    data.mkdir()
    nr = 2100
    src = np.array([[5 + 800 * nr, 1], [5 + 799 * nr, 2]], float)   # row 5, columns 801 and 800
    f = data / "ais_cells_20180103_X_51_72_172_231_d0.01_rev1.mat"
    scipy.io.savemat(f, {"pairs": src, "num_row_kept": 2.0, "num_mmsi_kept": 2.0})
    monkeypatch.setattr(mod, "ROOT", str(tmp_path))
    mod.main()
    out = scipy.io.loadmat(str(f).replace("_51_72_172_231_", "_51_72_-180_-129_"))["pairs"]
    assert out.reshape(-1, 2).tolist() == [[5.0, 1.0]]   # row 5 + (1-1)*2100 = 5


def test_gap_flags_exact_reports():
    # One ship: A (0 h) -> B 100 km east 10 min later (jump and duplicate) -> C back at A 20 min after B
    # (100 km in 1/3 h = 162 kn > 50: jump; 20 min > 10 min: not a duplicate).
    # Ship 2 moves 5 km in 1 h (5.4 kn): never flagged. Expected flags: B and C only (the later report of each pair).
    d = {"mmsi": np.array(["1", "1", "1", "2", "2"]),
         "t": np.array(["2030-01-02T00:00", "2030-01-02T00:10", "2030-01-02T00:30",
                        "2030-01-02T00:00", "2030-01-02T01:00"], dtype="datetime64[s]"),
         "lat": np.array([30.0, 30.0, 30.0, 40.0, 40.045]),
         "lon": np.array([-80.0, -78.96, -80.0, -70.0, -70.0])}
    assert fp.flags(d).tolist() == [False, True, True, False, False]


def test_gap_flags_speed_threshold():
    # 30 km in 30 min = 60 km/h = 32.4 kn: not a jump. 30 km in 15 min = 64.8 kn > 50: a jump.
    d = {"mmsi": np.array(["1", "1", "2", "2"]),
         "t": np.array(["2030-01-02T00:00", "2030-01-02T00:30", "2030-01-02T00:00", "2030-01-02T00:15"],
                       dtype="datetime64[s]"),
         "lat": np.array([30.0, 30.0 + 30 / 111.195, 35.0, 35.0 + 30 / 111.195]),
         "lon": np.array([-80.0, -80.0, -80.0, -80.0])}
    assert fp.flags(d).tolist() == [False, False, False, True]


def test_gap_box_mask_edges_inclusive():
    import ship_split as ss
    # 10 cells per degree on 40..41 x -80..-79: centers at 40.05..40.95. A box whose edges sit on
    # centers 40.25 and 40.45 must include both edge rows: rows 3, 4, 5 -> 3 rows x 10 columns = 30 cells.
    m = ss.box_mask([40, 41], [-80, -79], 10, [[40.25, 40.45, -80, -79]])
    assert int(m.sum()) == 30


def test_gap_min_ships_inclusive():
    import ship_route_rules as rr
    yr = {2024: (np.array([1, 2, 3]), np.array([3, 4, 5])), 2025: (np.array([4]), np.array([4]))}
    assert rr.by_min_ships(yr, 4).tolist() == [2, 3, 4]


def test_gap_chord_to_arc():
    import ship_viz_products as vp
    # Quarter great circle: chord = R*sqrt(2), arc = R*pi/2 = 10,007.557 km for R = 6371.0088 km.
    assert abs(vp.chord_to_arc(np.array([6371.0088 * np.sqrt(2)]))[0] - 6371.0088 * np.pi / 2) < 1e-6


def test_gap_prefilter_inclusive():
    script = os.path.join(ROOT, "ais_prefilter.py")
    text = HDR + row(1, 30, -80, length=100) + row(2, 30, -80, length=99.9) + row(3, 30, -80, length="")
    r = subprocess.run([sys.executable, script, "100"], input=text, capture_output=True, text=True, check=True)
    kept = [ln.split(",")[0] for ln in r.stdout.strip().splitlines()[1:]]
    assert kept == ["1"]
