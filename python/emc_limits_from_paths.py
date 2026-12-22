"""NEXRAD channel limits for another required loss, from saved paths; Python
twin of emc_limits_from_paths_rev1.m (same rows; see that file for why it is
exact for a new ship I/N).

limits_from_paths(paths, lreq, f_nexrad_mhz, reliability_pct) -> list of rows
(site_id, reliability_pct, forbid_lo_mhz, forbid_hi_mhz, m_min_db,
binding_system, binding_cell_id, binding_distance_km).
paths: pandas DataFrame with site_id, cell_id, distance_km, m_<type>_<k>.
lreq: rows (f_nexrad_mhz, direction, system, l_req_db) as dicts or a DataFrame.
"""
import numpy as np
import pandas as pd

from emc_forbidden_ranges import forbidden_ranges, lreq_by_direction

TYPES = ("magnetron", "solid_state")


def limits_from_paths(paths, lreq, f_nexrad_mhz, reliability_pct):
    f = np.asarray(f_nexrad_mhz, float)
    nrel = len(reliability_pct)
    need = ["site_id", "cell_id", "distance_km"] + [f"m_{t}_{k}" for t in TYPES for k in range(1, nrel + 1)]
    miss = [c for c in need if c not in paths.columns]
    if miss:
        raise ValueError("emc:limits: paths need columns " + ", ".join(miss))
    L = pd.DataFrame(lreq)
    L = L[L.direction == "NEXRAD to ship"]
    X = np.zeros((f.size, len(TYPES)))
    for t, ty in enumerate(TYPES):
        g = L[L.system == ty].groupby("f_nexrad_mhz").l_req_db.max()
        for i, fi in enumerate(f):
            m = g[np.isclose(g.index.to_numpy(float), fi, atol=1e-9)]
            if m.empty:
                raise ValueError(f"emc:limits: no required loss for {ty} at {fi:g} MHz")
            X[i, t] = m.max()
    xmax = X.max(axis=0)
    rows = []
    for sid in pd.unique(paths.site_id.astype(str)):
        St = paths[paths.site_id.astype(str) == sid]
        for rr in range(1, nrel + 1):
            bad = np.zeros(f.size, bool)
            best, bsys, bcell, bdist, mmin = np.inf, "", None, None, None
            for t, ty in enumerate(TYPES):
                col = St[f"m_{ty}_{rr}"].to_numpy(float)
                ii = int(np.argmin(col))
                mm = col[ii]
                bad |= X[:, t] > mm
                if mm - xmax[t] < best:
                    best, bsys = mm - xmax[t], ty
                    bcell, bdist, mmin = St.cell_id.iloc[ii], St.distance_km.iloc[ii], mm
            if not bad.any():
                continue
            fb = f[bad]
            br = np.r_[True, np.diff(fb) > 1 + 1e-9]
            lo = fb[br]
            hi = fb[np.r_[br[1:], True]]
            for a, b in zip(lo, hi):
                rows.append((sid, reliability_pct[rr - 1], a, b, mmin, bsys, bcell, bdist))
    return rows


def limits_from_paths_rev2(paths, lreq, f_nexrad_mhz, reliability_pct, directions=("NEXRAD to ship",)):
    """Twin of emc_limits_from_paths_rev2.m: per direction and combined, as a DataFrame."""
    X = lreq_by_direction(lreq, TYPES, directions, f_nexrad_mhz)
    rows = []
    for sid, St in paths.groupby("site_id", sort=False):
        rows += forbidden_ranges(sid, St, X, TYPES, directions, f_nexrad_mhz, reliability_pct)
    return pd.DataFrame(rows)
