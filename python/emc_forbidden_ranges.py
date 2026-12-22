"""Forbidden channel ranges of one site, per direction and combined; Python twin of
emc_forbidden_ranges_rev1.m and emc_lreq_by_direction_rev1.m (same rows)."""
import numpy as np
import pandas as pd


def lreq_by_direction(lreq, types, dirs, f_mhz):
    """Largest l_req_db: channels by types by directions."""
    L = pd.DataFrame(lreq)
    f = np.asarray(f_mhz, float)
    X = np.full((f.size, len(types), len(dirs)), np.nan)
    for d, dd in enumerate(dirs):
        for t, ty in enumerate(types):
            g = L[(L.direction == dd) & (L.system == ty)].groupby("f_nexrad_mhz").l_req_db.max()
            X[:, t, d] = g.reindex(f).to_numpy()
    if np.isnan(X).any():
        raise ValueError("emc:limits: a channel, type or direction has no required loss")
    return X


def forbidden_ranges(site_id, St, X, types, dirs, f_mhz, reliability_pct):
    f = np.asarray(f_mhz)
    xmax = X.max(axis=0)                        # types by directions
    names = list(dirs) + (["combined"] if len(dirs) > 1 else [])
    rows = []
    for r, pct in enumerate(reliability_pct, 1):
        M = St[[f"m_{t}_{r}" for t in types]].to_numpy(float)
        if np.isnan(M).any() or np.isnan(X).any():
            raise ValueError(f"emc:limits: site {site_id}: NaN in the path metric or the required loss")
        ii, mm = M.argmin(axis=0), M.min(axis=0)
        bad = (X > mm[None, :, None]).any(axis=1)
        margin = mm[:, None] - xmax
        for k, name in enumerate(names):
            use = [k] if k < len(dirs) else list(range(len(dirs)))
            b = np.flatnonzero(bad[:, use].any(axis=1))
            if not b.size:
                continue
            c = margin[:, use]
            d, t = np.unravel_index(np.argmin(c.T), c.T.shape)     # MATLAB's column order on ties
            for run in np.split(f[b], np.flatnonzero(np.diff(f[b]) > 1 + 1e-9) + 1):
                rows.append(dict(site_id=site_id, reliability_pct=pct, direction=name, forbid_lo_mhz=run[0], forbid_hi_mhz=run[-1],
                                 m_min_db=mm[t], binding_system=types[t], binding_direction=dirs[use[d]],
                                 binding_cell_id=St.cell_id.iloc[ii[t]], binding_distance_km=St.distance_km.iloc[ii[t]]))
    return rows
