"""Forbidden NEXRAD channels per site; Python twin of emc_nexrad_limits_rev1.m.

Same algorithm as the MATLAB function, with the path loss and the antenna
coupling passed in as functions (the MATLAB function's default ITM and
mutual-antenna-gain engines are MATLAB code):
    pathloss_fn(site_row, cells_df) -> (loss N x n_rel, el N x 2)
    dg_fn(el_nexrad, el_ship)       -> N x 2 (magnetron, solid_state), dB <= 0
    lreq: DataFrame with f_nexrad_mhz, direction, system, l_req_db
Methods "full", "A", "AD", "ACD" as in MATLAB (A: per-percentage pruning by
the free-space lower bound; C: lane spacing; D: coarse then refine).
"""
import numpy as np
import pandas as pd

from emc_forbidden_ranges import forbidden_ranges, lreq_by_direction

from thin_route_cells import free_space_loss_db, lane_space_route_cells, refine_route_cells

TYPES = ["magnetron", "solid_state"]


def nexrad_limits(sites, K, pathloss_fn, dg_fn, lreq, f_nexrad_mhz, reliability_pct=(50, 20, 10),
                  method="ACD", probe_n=20, var_margin_db=10.0, lane_spacing_km=10.0, refine_margin_db=3.0,
                  itm_f_mhz=3050.0):
    f = np.asarray(f_nexrad_mhz, float)
    rel = list(reliability_pct)
    nrel = len(rel)
    q = lreq[lreq.direction == "NEXRAD to ship"]
    X = np.zeros((f.size, len(TYPES)))
    for t, ty in enumerate(TYPES):
        g = q[q.system == ty].groupby("f_nexrad_mhz").l_req_db.max()
        X[:, t] = g.reindex(f).to_numpy()
        if np.isnan(X[:, t]).any():
            raise ValueError(f"no required loss for {ty} at some frequency")
    xmax = X.max(axis=0)
    lim, info = [], []
    for _, site in sites.iterrows():
        Ks = K[K.site_id.astype(str) == str(site.site_id)].reset_index(drop=True)
        store = {}

        def compute(T):
            todo = T[~T.cell_id.isin(list(store))]
            if len(todo):
                L, el = pathloss_fn(site, todo)
                L = np.asarray(L, float)
                fsl = free_space_loss_db(todo.distance_km.to_numpy(), itm_f_mhz)
                if (L - fsl[:, None] < -var_margin_db).any():
                    raise ValueError(f"site {site.site_id}: ITM loss more than {var_margin_db} dB below free space")
                dg = np.asarray(dg_fn(el[:, 0], el[:, 1]), float)
                for i, c in enumerate(todo.cell_id):
                    store[c] = dict(distance_km=float(todo.distance_km.iloc[i]),
                                    loss=L[i].copy(), m=np.array([[L[i, r] - dg[i, t] for r in range(nrel)]
                                                                  for t in range(len(TYPES))]))
            return T

        def d_metric(T):
            compute(T)
            return np.array([min(store[c]["m"][t, r] - xmax[t] for t in range(len(TYPES)) for r in range(nrel))
                             for c in T.cell_id])

        n_after_a, n_coarse = len(Ks), np.nan
        if len(Ks):
            if method == "full":
                compute(Ks)
            else:
                probe = Ks.sort_values("distance_km", kind="stable").head(probe_n)
                compute(probe)
                lb = free_space_loss_db(Ks.distance_km.to_numpy(), itm_f_mhz) - var_margin_db
                keep = np.zeros(len(Ks), bool)
                for t in range(len(TYPES)):
                    for r in range(nrel):
                        thr = min(store[c]["m"][t, r] for c in probe.cell_id)
                        keep |= lb - 0.0 < thr
                KA = Ks[keep | Ks.cell_id.isin(probe.cell_id)].reset_index(drop=True)
                n_after_a = len(KA)
                if method == "A":
                    compute(KA)
                else:
                    coarse = lane_space_route_cells(KA, lane_spacing_km) if method == "ACD" else KA
                    n_coarse = len(coarse)
                    refine_route_cells(KA, coarse, d_metric, refine_margin_db)
        for r in range(nrel):
            if not store:
                break
            bad = np.zeros(f.size, bool)
            best, bsys, bcell, bdist, mmin = np.inf, "", None, np.nan, np.nan
            for t, ty in enumerate(TYPES):
                c0 = min(store, key=lambda c: store[c]["m"][t, r])
                mm = store[c0]["m"][t, r]
                bad |= X[:, t] > mm
                if mm - xmax[t] < best:
                    best, bsys, bcell, bdist, mmin = mm - xmax[t], ty, c0, store[c0]["distance_km"], mm
            if not bad.any():
                continue
            fb = f[bad]
            br = np.r_[True, np.diff(fb) > 1 + 1e-9]
            lo, hi = fb[br], fb[np.r_[br[1:], True]]
            for a, b in zip(lo, hi):
                lim.append(dict(site_id=site.site_id, reliability_pct=rel[r], forbid_lo_mhz=a, forbid_hi_mhz=b,
                                m_min_db=mmin, binding_system=bsys, binding_cell_id=bcell, binding_distance_km=bdist))
        info.append(dict(site_id=site.site_id, n_thinned=len(Ks), n_after_a=n_after_a, n_coarse=n_coarse,
                         n_computed=len(store),
                         status="evaluated" if store else "no route cells within the radius"))
    return pd.DataFrame(lim), pd.DataFrame(info)


def nexrad_limits_rev2(sites, K, pathloss_fn, dg_fn, lreq, f_nexrad_mhz, reliability_pct=(50, 20, 10), method="ACD",
                       probe_n=20, var_margin_db=10.0, lane_spacing_km=10.0, refine_margin_db=3.0, itm_f_mhz=3050.0,
                       directions=("NEXRAD to ship",)):
    """Twin of emc_nexrad_limits_rev2.m: limits per direction and combined, cells refined around the
    smallest metric of each type and percentage (so they don't depend on lreq). Returns (Lim, Paths)."""
    X = lreq_by_direction(lreq, TYPES, directions, f_nexrad_mhz)
    cols = [f"m_{t}_{r}" for t in TYPES for r in range(1, len(reliability_pct) + 1)]
    rows, paths = [], []
    for _, site in sites.iterrows():
        Ks = K[K.site_id.astype(str) == str(site.site_id)].reset_index(drop=True)
        if Ks.empty:
            continue
        store = {}

        def compute(T):
            todo = T[~T.cell_id.isin(list(store))]
            if len(todo):
                L, el = pathloss_fn(site, todo)
                L = np.asarray(L, float)
                if (L - free_space_loss_db(todo.distance_km.to_numpy(), itm_f_mhz)[:, None] < -var_margin_db).any():
                    raise ValueError(f"site {site.site_id}: ITM loss more than {var_margin_db} dB below free space")
                dg = np.asarray(dg_fn(el[:, 0], el[:, 1]), float)
                m = np.concatenate([L - dg[:, [t]] for t in range(len(TYPES))], axis=1)
                for c, d, v in zip(todo.cell_id, todo.distance_km, m):
                    store[c] = (d, *v)
            return pd.DataFrame([store[c] for c in T.cell_id], columns=["distance_km"] + cols)

        if method == "full":
            compute(Ks)
        else:
            probe = Ks.sort_values("distance_km", kind="stable").head(probe_n)
            thr = compute(probe)[cols].min().max()
            lb = free_space_loss_db(Ks.distance_km.to_numpy(), itm_f_mhz) - var_margin_db
            KA = Ks[(lb < thr) | Ks.cell_id.isin(probe.cell_id)].reset_index(drop=True)
            if method == "A":
                compute(KA)
            else:
                coarse = lane_space_route_cells(KA, lane_spacing_km) if method == "ACD" else KA
                for c in cols:
                    refine_route_cells(KA, coarse, lambda T, c=c: compute(T)[c].to_numpy(), refine_margin_db)
        St = pd.DataFrame([(site.site_id, k, *v) for k, v in store.items()], columns=["site_id", "cell_id", "distance_km"] + cols)
        paths.append(St)
        rows += forbidden_ranges(site.site_id, St, X, TYPES, directions, f_nexrad_mhz, reliability_pct)
    return pd.DataFrame(rows), (pd.concat(paths, ignore_index=True) if paths else pd.DataFrame())
