"""Tests for emc_in_at_frequency (same hand-worked laydown as the MATLAB test)."""
import os
import sys

import numpy as np
import pandas as pd
import pytest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from emc_in_at_frequency import in_at_frequency  # noqa: E402

F_GRID = np.arange(3030, 3071, 1.0)


def laydown():
    d = {"site_id": ["s1", "s1"], "cell_id": [1, 2], "distance_km": [50.0, 100.0], "lat": [30.1, 30.2], "lon": [-79.5, -79.0]}
    for k in (1, 2, 3):
        d[f"m_magnetron_{k}"] = [226.1132, 240.0]
        d[f"m_solid_state_{k}"] = [228.0, 240.0]
    x = 230 - 2 * np.abs(F_GRID - 3050)
    L = pd.DataFrame([{"f_nexrad_mhz": f, "direction": "NEXRAD to ship", "system": t, "l_req_db": v}
                      for t in ("magnetron", "solid_state") for f, v in zip(F_GRID, x)])
    return pd.DataFrame(d), L


def test_by_hand():
    # 3050 MHz: magnetron -6 + 230 - 226.1132 = -2.1132; solid -4. 3040 MHz: -22.1132.
    P, L = laydown()
    F = pd.DataFrame({"record_id": ["r1", "r2"], "site_id": ["s1", "s1"], "f_mhz": [3050, 3040]})
    T = in_at_frequency(P, F, L, -6, (50, 20, 10))
    r = T[T.reliability_pct == 20]
    assert r.in_db.tolist() == pytest.approx([-2.1132, -22.1132])
    assert r.in_solid_state_db.iloc[0] == pytest.approx(-4)
    assert r.worst_system.iloc[0] == "magnetron" and r.binding_cell_id.iloc[0] == 1


def test_no_route_cells():
    P, L = laydown()
    F = pd.DataFrame({"record_id": ["r9"], "site_id": ["s9"], "f_mhz": [3050]})
    T = in_at_frequency(P, F, L, -6, (50, 20, 10))
    assert T.in_db.isna().all() and set(T.status) == {"no route cells"}
