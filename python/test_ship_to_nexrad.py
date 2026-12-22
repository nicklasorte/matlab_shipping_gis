"""Python twin of test_ship_to_nexrad_rev1.m (same hand values)."""
import os
import sys

import numpy as np
import pandas as pd

sys.path.insert(0, os.path.dirname(__file__))
from emc_fdr import emission  # noqa: E402
from emc_forbidden_ranges import forbidden_ranges  # noqa: E402
from emc_limits_from_paths import limits_from_paths_rev2  # noqa: E402
from emc_lreq_fixed_ship import lreq_fixed_ship, lreq_fixed_ship_rev2  # noqa: E402
from emc_nexrad_limits import nexrad_limits_rev2  # noqa: E402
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
