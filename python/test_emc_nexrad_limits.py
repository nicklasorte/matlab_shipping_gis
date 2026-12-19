"""Tests for python/emc_nexrad_limits.py (the hand cases of test_nexrad_limits_rev1.m)."""
import os
import sys

import numpy as np
import pandas as pd

sys.path.insert(0, os.path.dirname(__file__))
from emc_nexrad_limits import nexrad_limits  # noqa: E402
from thin_route_cells import GEOD, free_space_loss_db  # noqa: E402

F = np.arange(3040, 3061)


def laydown(x=None):
    d = np.array([50.0, 100.0, 200.0])
    lon, lat, _ = GEOD.fwd([-80.0] * 3, [30.0] * 3, [90.0] * 3, d * 1000)
    S = pd.DataFrame({"site_id": ["s1"], "lat": [30.0], "lon": [-80.0]})
    K = pd.DataFrame({"site_id": "s1", "cell_id": [1, 2, 3], "lat": lat, "lon": lon, "distance_km": d,
                      "az_bin": 90, "n_cells": 1.0})
    x = 230 - 2 * np.abs(F - 3050) if x is None else x
    Lq = pd.DataFrame({"f_nexrad_mhz": np.r_[F, F], "direction": "NEXRAD to ship",
                       "system": ["magnetron"] * F.size + ["solid_state"] * F.size, "l_req_db": np.r_[x, x]})
    return S, K, Lq


def fsl_plus(add):
    return lambda s, T: (np.repeat(free_space_loss_db(T.distance_km.to_numpy(), 3050)[:, None], 3, 1) + add,
                         np.zeros((len(T), 2)))


def dg_const(v):
    return lambda a, b: np.full((len(a), 2), v)


def test_hole_by_hand():
    # m(50 km) = 136.1132 + 50 + 40 = 226.1132 -> 3049-3051 MHz, binding cell 1, every method.
    S, K, Lq = laydown()
    for meth in ["full", "A", "AD", "ACD"]:
        lim, info = nexrad_limits(S, K, fsl_plus(50), dg_const(-40), Lq, F, method=meth, probe_n=1)
        r10 = lim[lim.reliability_pct == 10]
        assert (r10.forbid_lo_mhz.tolist(), r10.forbid_hi_mhz.tolist()) == ([3049], [3051]), meth
        assert abs(r10.m_min_db.iloc[0] - 226.1132) < 1e-3 and r10.binding_cell_id.iloc[0] == 1


def test_pruning_per_percentage():
    # RT-01 case: cell 3 binds at 50 percent (3045-3055 MHz) and must survive pruning.
    S, K, _ = laydown()
    _, _, Lq = laydown(160 - 2 * np.abs(F - 3050))
    add = {1: [60, 30, 0], 2: [60, 30, 0], 3: [0, 0, 0]}
    pl = lambda s, T: (free_space_loss_db(T.distance_km.to_numpy(), 3050)[:, None]  # noqa: E731
                       + np.array([add[c] for c in T.cell_id]), np.zeros((len(T), 2)))
    for meth in ["full", "A", "AD", "ACD"]:
        lim, _ = nexrad_limits(S, K, pl, dg_const(0.0), Lq, F, method=meth, probe_n=1)
        r50 = lim[lim.reliability_pct == 50]
        assert (r50.forbid_lo_mhz.tolist(), r50.forbid_hi_mhz.tolist(), r50.binding_cell_id.tolist()) == \
            ([3045], [3055], [3]), meth


def test_strict_and_two_ranges():
    S, K, Lq = laydown()
    const = lambda s, T: (np.full((len(T), 3), 186.0), np.zeros((len(T), 2)))  # noqa: E731
    lim, _ = nexrad_limits(S, K, const, dg_const(-40), Lq, F, method="full", var_margin_db=100)
    r10 = lim[lim.reliability_pct == 10]
    assert (r10.forbid_lo_mhz.tolist(), r10.forbid_hi_mhz.tolist()) == ([3049], [3051])
    x = np.full(F.size, 200.0); x[(F == 3049) | (F == 3051)] = 227; x[F == 3050] = 220
    _, _, Lq2 = laydown(x)
    lim, _ = nexrad_limits(S, K, const, dg_const(-40), Lq2, F, method="full", var_margin_db=100)
    r10 = lim[lim.reliability_pct == 10]
    assert (r10.forbid_lo_mhz.tolist(), r10.forbid_hi_mhz.tolist()) == ([3049, 3051], [3049, 3051])


def test_status():
    S, K, Lq = laydown()
    S = pd.concat([S, pd.DataFrame({"site_id": ["far"], "lat": [40.0], "lon": [-60.0]})], ignore_index=True)
    _, info = nexrad_limits(S, K, fsl_plus(50), dg_const(0.0), Lq, F, method="full")
    assert info.status.tolist() == ["evaluated", "no route cells within the radius"]
