"""Ship radar I/N back-calculated for a NEXRAD on a given frequency, from saved
paths; Python twin of emc_in_at_frequency_rev1.m (same rows).

I/N_t = ref_in_db + x_t(f) - min over cells of m_t (see the MATLAB file).
in_at_frequency(paths, F, lreq, ref_in_db, reliability_pct) -> DataFrame.
"""
import numpy as np
import pandas as pd

TYPES = ("magnetron", "solid_state")


def in_at_frequency(paths, F, lreq, ref_in_db, reliability_pct):
    nrel = len(reliability_pct)
    need = ["site_id", "cell_id", "distance_km"] + [f"m_{t}_{k}" for t in TYPES for k in range(1, nrel + 1)]
    miss = [c for c in need if c not in paths.columns]
    if miss:
        raise ValueError("emc:limits: paths need columns " + ", ".join(miss))
    L = pd.DataFrame(lreq)
    L = L[L.direction == "NEXRAD to ship"]
    has_ll = "lat" in paths.columns and "lon" in paths.columns
    psid = paths.site_id.astype(str).str.strip()
    rows = []
    for _, rec in F.iterrows():
        f = float(rec.f_mhz)
        x = []
        for ty in TYPES:
            v = L[(L.system == ty) & np.isclose(L.f_nexrad_mhz.astype(float), f, atol=1e-9)].l_req_db
            if v.empty:
                raise ValueError(f"emc:limits: no required loss for {ty} at {f:g} MHz")
            x.append(v.max())
        St = paths[psid == str(rec.site_id).strip()]
        for k, rel in enumerate(reliability_pct, start=1):
            base = {"record_id": str(rec.record_id), "site_id": str(rec.site_id).strip(), "reliability_pct": rel, "f_mhz": f}
            if St.empty:
                rows.append({**base, "in_magnetron_db": np.nan, "in_solid_state_db": np.nan, "in_db": np.nan,
                             "worst_system": "", "binding_cell_id": 0, "binding_distance_km": np.nan,
                             "binding_lat": np.nan, "binding_lon": np.nan, "status": "no route cells"})
                continue
            v, idx = [], []
            for t, ty in enumerate(TYPES):
                col = St[f"m_{ty}_{k}"].to_numpy(float)
                i = int(np.argmin(col))
                idx.append(i)
                v.append(ref_in_db + x[t] - col[i])
            w = int(np.argmax(v))
            c = St.iloc[idx[w]]
            rows.append({**base, "in_magnetron_db": v[0], "in_solid_state_db": v[1], "in_db": v[w],
                         "worst_system": TYPES[w], "binding_cell_id": c.cell_id, "binding_distance_km": c.distance_km,
                         "binding_lat": c.lat if has_ll else np.nan, "binding_lon": c.lon if has_ll else np.nan,
                         "status": "evaluated"})
    return pd.DataFrame(rows)
