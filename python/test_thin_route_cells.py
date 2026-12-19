"""Tests for python/thin_route_cells.py (twin of test_thinning_rev1.m)."""
import os
import sys

import numpy as np
import pandas as pd

sys.path.insert(0, os.path.dirname(__file__))
from thin_route_cells import (GEOD, free_space_loss_db, lane_space_route_cells,  # noqa: E402
                              prune_route_cells, refine_route_cells, thin_route_cells)

SITE = pd.DataFrame({"site_id": ["s1"], "lat": [30.0], "lon": [-80.0]})


def bearing_cells(az, d_km):
    lon, lat, _ = GEOD.fwd(np.full(len(d_km), -80.0), np.full(len(d_km), 30.0),
                           np.full(len(d_km), az), np.asarray(d_km) * 1000.0)
    return pd.DataFrame({"cell_id": np.arange(1, len(d_km) + 1), "region": "test", "lat": lat, "lon": lon})


def test_known_answer_rings():
    # 10 and 12 km share ring 2; 30 km is ring 6 -> keep cells 1 (n=2) and 3 (n=1).
    k = thin_route_cells(SITE, bearing_cells(0.5, [11, 13, 31]), radius_km=100)
    assert sorted(k.cell_id) == [1, 3]
    assert k.set_index("cell_id").n_cells.to_dict() == {1: 2.0, 3: 1.0}


def test_lane_spacing():
    c = bearing_cells(0.5, [11, 13, 31])
    assert sorted(thin_route_cells(SITE, c, radius_km=100, lane_spacing_km=15).cell_id) == [1, 3]
    k = thin_route_cells(SITE, c, radius_km=100, lane_spacing_km=25)
    assert list(k.cell_id) == [1] and list(k.n_cells) == [3.0]


def test_wrap_at_360():
    lon, lat, _ = GEOD.fwd([-80.0] * 3, [30.0] * 3, [359.6, 0.4, 0.6], [11e3, 11e3, 11.5e3])
    c = pd.DataFrame({"cell_id": [1, 2, 3], "region": "t", "lat": lat, "lon": lon})
    k = thin_route_cells(SITE, c, radius_km=50)
    assert sorted(k.cell_id) == [1, 2] and sorted(k.az_bin) == [0, 359]


def test_free_space_and_prune():
    # 32.4478 + 40 + 69.6860 = 142.1338 dB
    assert abs(free_space_loss_db(100, 3050) - 142.1338) < 1e-3
    t = pd.DataFrame({"cell_id": [1, 2, 3], "lb": [150.0, 160.0, 170.0]})
    k, n = prune_route_cells(t, t.lb, 160.0)
    assert list(k.cell_id) == [1] and n == 2


def test_refine():
    full = pd.DataFrame({"cell_id": range(1, 7), "az_bin": [0, 0, 1, 1, 2, 2]})
    truth = dict(zip(range(1, 7), [150, 155, 152, 140, 170, 171]))
    r, bins = refine_route_cells(full, full.iloc[[0, 2, 4]], lambda t: t.cell_id.map(truth), 3)
    assert sorted(r.cell_id) == [1, 2, 3, 4, 5] and r.metric.min() == 140
    assert sorted(bins.az_bin) == [0, 1]


def test_lane_space_subset():
    # 11, 13, 31 km in one bin, 15 km spacing: keep 11 (n=2) and 31 (n=1).
    c = bearing_cells(0.5, [11, 13, 31])
    k = c.assign(site_id="s", distance_km=[11.0, 13.0, 31.0], az_bin=0, n_cells=1.0)
    k2 = lane_space_route_cells(k, 15)
    assert list(k2.cell_id) == [1, 3] and list(k2.n_cells) == [2.0, 1.0]
