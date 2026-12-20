"""Tests for emc_limits_from_paths (made-up paths; values worked by hand)."""
import os
import sys

import numpy as np
import pandas as pd
import pytest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from emc_limits_from_paths import limits_from_paths  # noqa: E402

F = np.arange(3040, 3061, 1.0)


def lreq(shift=0.0):
    x = 230 - 2 * np.abs(F - 3050) + shift
    return pd.DataFrame([{"f_nexrad_mhz": f, "direction": "NEXRAD to ship", "system": t, "l_req_db": v}
                         for t in ("magnetron", "solid_state") for f, v in zip(F, x)])


def paths():
    # One site, cells 1 and 2. m = 226.1132 dB at cell 1 (the 50 km cell of the
    # MATLAB test: FSL 136.1132 + 50 + 40), 240 dB at cell 2, every type and
    # reliability.
    d = {"site_id": ["s1", "s1"], "cell_id": [1, 2], "distance_km": [50.0, 100.0]}
    for t in ("magnetron", "solid_state"):
        for k in (1, 2, 3):
            d[f"m_{t}_{k}"] = [226.1132, 240.0]
    return pd.DataFrame(d)


def test_by_hand():
    # x = 230 - 2|df| > 226.1132 for |df| < 1.9434: 3049-3051. With x 2 dB lower,
    # |df| < 0.9434: 3050 only.
    r = [row for row in limits_from_paths(paths(), lreq(), F, (50, 20, 10)) if row[1] == 20]
    assert [(row[2], row[3]) for row in r] == [(3049, 3051)]
    assert r[0][6] == 1 and r[0][4] == pytest.approx(226.1132)
    r = [row for row in limits_from_paths(paths(), lreq(-2), F, (50, 20, 10)) if row[1] == 20]
    assert [(row[2], row[3]) for row in r] == [(3050, 3050)]


def test_missing_column():
    p = paths().drop(columns="m_magnetron_3")
    with pytest.raises(ValueError, match="emc:limits"):
        limits_from_paths(p, lreq(), F, (50, 20, 10))
