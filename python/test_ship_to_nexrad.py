"""Python twin of test_ship_to_nexrad_rev1.m (same hand values)."""
import os
import sys

import numpy as np
import pandas as pd
import pytest

sys.path.insert(0, os.path.dirname(__file__))
from emc_fdr import emission, emission_bw  # noqa: E402
from emc_forbidden_ranges import forbidden_ranges, lreq_by_direction  # noqa: E402
from emc_limits_from_paths import limits_from_paths_rev2  # noqa: E402
from emc_lreq_fixed_ship import lreq_fixed_ship, lreq_fixed_ship_rev2  # noqa: E402
from emc_nexrad_limits import nexrad_limits_rev2  # noqa: E402
from thin_route_cells import GEOD  # noqa: E402
from test_emc_nexrad_limits import dg_const, fsl_plus, laydown  # noqa: E402

F = np.arange(3040, 3061)
DIRS = ["NEXRAD to ship", "ship to NEXRAD"]


def lreq_both():
    x = -2 * np.abs(F - 3050)
    return pd.DataFrame({"f_nexrad_mhz": np.tile(F, 4), "direction": [DIRS[0]] * (2 * F.size) + [DIRS[1]] * (2 * F.size),
                         "system": (["magnetron"] * F.size + ["solid_state"] * F.size) * 2,
                         "l_req_db": np.r_[230 + x, 230 + x, 220 + x, 240 + x]})


def rows(L, d):
    q = L[(L.direction == d) & (L.reliability_pct == 20)]
    return list(zip(q.forbid_lo_mhz, q.forbid_hi_mhz))


def test_both_directions_by_hand():
    # m(50 km) = 226.1132: forward 3049-3051, reverse 3044-3056 (solid state 240 - 2d), combined 3044-3056.
    S, K, _ = laydown()
    for meth in ["full", "A", "AD", "ACD"]:
        L, P = nexrad_limits_rev2(S, K, fsl_plus(50), dg_const(-40), lreq_both(), F, method=meth, probe_n=1, directions=DIRS)
        assert rows(L, DIRS[0]) == [(3049, 3051)], meth
        assert rows(L, DIRS[1]) == [(3044, 3056)], meth
        assert rows(L, "combined") == [(3044, 3056)], meth
        c = L[(L.direction == "combined") & (L.reliability_pct == 20)].iloc[0]
        assert c.binding_direction == DIRS[1] and c.binding_system == "solid_state"
        assert abs(c.m_min_db - 226.1132) < 1e-3
        L2 = limits_from_paths_rev2(P, lreq_both(), F, (50, 20, 10), directions=DIRS)
        a = L.sort_values(list(L.columns)).reset_index(drop=True)
        b = L2.sort_values(list(L.columns)).reset_index(drop=True)
        pd.testing.assert_frame_equal(a, b[a.columns], check_dtype=False)


def test_combined_keeps_separate_holes():
    X = np.zeros((F.size, 2, 2))
    X[(F >= 3049) & (F <= 3051), 0, 0] = 101
    X[(F >= 3056) & (F <= 3058), 1, 1] = 201
    St = pd.DataFrame({"site_id": ["s1"], "cell_id": [7], "distance_km": [12.5], "m_magnetron_1": [100.0], "m_solid_state_1": [200.0]})
    L = pd.DataFrame(forbidden_ranges("s1", St, X, ["magnetron", "solid_state"], DIRS, F, [20]))
    assert rows(L, "combined") == [(3049, 3051), (3056, 3058)]


def test_fm_pulse_rise_time_by_hand():
    # 1e-2 with no rise time; times (1/(pi*15*0.041))^2 = 0.267887 with 0.041 us
    assert np.isclose(emission(np.array([15.0]), 5, 0, 3.0)[0], 1e-2)
    assert np.isclose(emission(np.array([15.0]), 5, 0.041, 3.0)[0], 2.67887e-3, rtol=1e-5)


def test_lreq_rev2_reverse_gain():
    f = [2800, 3050, 3100]
    c = ["f_nexrad_mhz", "f_ship_mhz", "df_mhz", "direction", "system", "interferer", "victim", "nexrad_gain_dbi", "l_req_db"]
    A = pd.DataFrame(lreq_fixed_ship(f, 3050), columns=c)
    B = pd.DataFrame(lreq_fixed_ship_rev2(f, 3050), columns=c)
    fw = A.direction == DIRS[0]
    assert np.allclose(A.l_req_db[fw], B.l_req_db[fw], atol=1e-9)
    for fi, w in zip(f, [0.7428, 0, -0.1412]):
        k = ~fw & (A.f_nexrad_mhz == fi)
        assert np.allclose(B.l_req_db[k] - A.l_req_db[k], w, atol=1e-3)


CL = ["f_nexrad_mhz", "f_ship_mhz", "df_mhz", "direction", "system", "interferer", "victim", "nexrad_gain_dbi", "l_req_db"]


def test_emission_from_published_bandwidths():
    # 3 dB bandwidth 20 MHz, 20 dB bandwidth 22 MHz: 0 dB to 10 MHz, 10 dB at 10.5, 20 dB at 11,
    # then 30 dB per decade: 50 dB at 110 MHz.
    p = emission_bw(np.array([0, 10, 10.5, -11, 110.0]), 20, 22)
    assert np.allclose(-10 * np.log10(p), [0, 0, 10, 20, 50], atol=1e-9)
    with pytest.raises(ValueError):
        emission_bw(np.array([0.0]), 20, 20)


def test_modes_rev2_solid_state():
    # 170 kW -> 0.2 kW is -29.294 dB; on-tune rejection into the long-pulse NEXRAD receiver
    # grows by 10 log10(20/3) = 8.239 dB, so the co-channel loss of mode 3B 33 falls 37.533 dB.
    # NEXRAD to ship doesn't use either value and stays the same.
    A = pd.DataFrame(lreq_fixed_ship_rev2([2800, 3050], 3050), columns=CL)
    B = pd.DataFrame(lreq_fixed_ship_rev2([2800, 3050], 3050, modes_csv="radar_modes_rev2.csv"), columns=CL)
    fw = A.direction == DIRS[0]
    assert np.allclose(A.l_req_db[fw], B.l_req_db[fw], atol=1e-9)
    k = (A.interferer == "3B 33") & (A.victim == "NEXRAD long") & (A.f_nexrad_mhz == 3050)
    assert k.sum() == 1 and np.isclose((B.l_req_db - A.l_req_db)[k].iloc[0], -37.533, atol=1e-3)
    mg = ~fw & (A.system == "magnetron")
    assert np.allclose(A.l_req_db[mg], B.l_req_db[mg], atol=1e-9)


def test_overrides_reach_the_required_loss():
    # The rise time lowers only the solid-state reverse rows off tune; the receiver poles only the forward rows.
    A = pd.DataFrame(lreq_fixed_ship_rev2([2800], 3050), columns=CL)
    B = pd.DataFrame(lreq_fixed_ship_rev2([2800], 3050, ship_params={"solid_state_rise_us": 0.041}), columns=CL)
    C = pd.DataFrame(lreq_fixed_ship_rev2([2800], 3050, ship_params={"if_poles": 4, "if_floor_db": np.inf}), columns=CL)
    rs = (A.direction == DIRS[1]) & (A.system == "solid_state")
    assert (B.l_req_db[rs] < A.l_req_db[rs] - 5).all() and np.allclose(B.l_req_db[~rs], A.l_req_db[~rs])
    fw = A.direction == DIRS[0]
    assert (C.l_req_db[fw] < A.l_req_db[fw]).any() and np.allclose(C.l_req_db[~fw], A.l_req_db[~fw])


def test_largest_mode_of_each_type():
    # Two modes of one type at 200 and 210 dB: the required loss is 210.
    f = np.array([3050])
    L = pd.DataFrame({"f_nexrad_mhz": [3050, 3050], "direction": DIRS[0], "system": "magnetron", "l_req_db": [210.0, 200.0]})
    assert lreq_by_direction(L, ["magnetron"], [DIRS[0]], f)[0, 0, 0] == 210


def two_type_laydown():
    # One azimuth bin east (magnetron worst), one west (solid state worst), one north (50 dB more loss), lane cells every 5 km; the worst
    # solid-state cell (60 km west) is hidden between coarse cells and 2 dB below its neighbors.
    d = np.tile(np.arange(50, 126, 5.0), 3)
    az = np.repeat([90.0, 270.0, 0.0], 16)
    lon, lat, _ = GEOD.fwd([-80.0] * 48, [30.0] * 48, az, d * 1000)
    S = pd.DataFrame({"site_id": ["s1"], "lat": [30.0], "lon": [-80.0]})
    K = pd.DataFrame({"site_id": "s1", "cell_id": np.arange(1, 49), "lat": lat, "lon": lon, "distance_km": d,
                      "az_bin": az.astype(int), "n_cells": 1.0})
    west60 = 16 + 3

    def pl(s, T):
        L = np.repeat(np.where(T.az_bin == 0, 250.0, 200.0)[:, None], 3, 1)
        L[(T.cell_id == west60).to_numpy()] = 198
        return L, np.c_[(T.az_bin == 90).to_numpy(float), np.zeros(len(T))]
    return S, K, pl, lambda a, b: np.c_[np.where(a > 0, -10.0, -30.0), np.where(a > 0, -30.0, -10.0)], west60


def test_each_type_is_refined():
    S, K, pl, dg, west60 = two_type_laydown()
    _, full = nexrad_limits_rev2(S, K, pl, dg, lreq_both(), F, method="full", probe_n=1, directions=DIRS)
    _, acd = nexrad_limits_rev2(S, K, pl, dg, lreq_both(), F, method="ACD", probe_n=1, lane_spacing_km=20, directions=DIRS)
    assert len(acd) < len(full)
    for c in [c for c in full.columns if c.startswith("m_")]:
        assert acd[c].min() == full[c].min(), c
    assert full.m_solid_state_1.min() == 208  # 198 + 10


def test_pruning_uses_the_largest_threshold():
    # Probe cell (50 km): magnetron metric 136.11 + 10 = 146.1, solid state 136.11 + 80 = 216.1. The 200 km cell
    # has free-space loss 148.15 and solid-state metric 158.15: a threshold of 146.1 would drop it.
    S, K, _ = laydown()

    def pl(s, T):
        from thin_route_cells import free_space_loss_db
        return np.repeat(free_space_loss_db(T.distance_km.to_numpy(), 3050)[:, None], 3, 1), np.c_[(T.cell_id == 3).to_numpy(float), np.zeros(len(T))]
    dg = lambda a, b: np.c_[np.full(len(a), -10.0), np.where(a > 0, -10.0, -80.0)]  # noqa: E731
    _, P = nexrad_limits_rev2(S, K, pl, dg, lreq_both(), F, method="A", probe_n=1, var_margin_db=0.5, directions=DIRS)
    assert 3 in P.cell_id.to_list()
