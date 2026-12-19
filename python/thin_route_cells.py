"""Thin route cells around sites; Python twin of thin_route_cells_rev1.m,
prune_route_cells_rev1.m, free_space_loss_db_rev1.m and
refine_route_cells_rev1.m.

Usage (thinning only):
    python3 python/thin_route_cells.py <sites_csv> <out_csv> <cells_csv> [<cells_csv> ...]
        [--radius-km R] [--az-bin-deg A] [--ring-km K] [--lane-spacing-km S]
sites_csv needs site_id, lat, lon; cells_csv are route_cells_<region>_rev1.csv.
"""
import argparse

import numpy as np
import pandas as pd
from pyproj import Geod

GEOD = Geod(ellps="WGS84")


def thin_route_cells(sites, cells, radius_km=300.0, az_bin_deg=1.0, ring_km=5.0,
                     lane_spacing_km=0.0):
    radius = np.broadcast_to(np.asarray(radius_km, float), (len(sites),))
    n_bins = int(round(360.0 / az_bin_deg))
    if abs(360.0 / az_bin_deg - n_bins) > 1e-9:
        raise ValueError("az_bin_deg must divide 360")
    clat = cells["lat"].to_numpy(float)
    clon = cells["lon"].to_numpy(float)
    out = []
    for s, row in enumerate(sites.itertuples(index=False)):
        la0, lo0, r = float(row.lat), float(row.lon), float(radius[s])
        dlat = r / 110.5 + 0.02
        dlon = min(180.0, r / (110.5 * max(np.cos(np.radians(min(abs(la0) + dlat, 89.9))), 1e-3)) + 0.02)
        dl = (clon - lo0 + 180.0) % 360.0 - 180.0
        cand = np.nonzero((np.abs(clat - la0) <= dlat) & (np.abs(dl) <= dlon))[0]
        if cand.size == 0:
            continue
        az, _, d = GEOD.inv(np.full(cand.size, lo0), np.full(cand.size, la0), clon[cand], clat[cand])
        d = d / 1000.0
        keep = d <= r
        cand, d, az = cand[keep], d[keep], az[keep] % 360.0
        if cand.size == 0:
            continue
        az_bin = np.floor(az / az_bin_deg).astype(np.int64) % n_bins
        ring = np.floor(d / ring_km).astype(np.int64)
        key = az_bin * 1_000_000 + ring
        order = np.lexsort((cells["cell_id"].to_numpy()[cand], d, key))
        ks = key[order]
        first = np.r_[True, ks[1:] != ks[:-1]]
        grp = np.cumsum(first) - 1
        n = np.bincount(grp).astype(float)
        pick = order[first]
        kept = dict(idx=cand[pick], d=d[pick], az=az[pick], az_bin=az_bin[pick], ring=ring[pick], n=n)
        if lane_spacing_km > 0:
            kept = _lane_spacing(kept, clat, clon, lane_spacing_km)
        k = kept["idx"]
        out.append(pd.DataFrame({
            "site_id": row.site_id, "cell_id": cells["cell_id"].to_numpy()[k],
            "region": cells["region"].to_numpy()[k], "lat": clat[k], "lon": clon[k],
            "distance_km": kept["d"], "azimuth_deg": kept["az"], "az_bin": kept["az_bin"],
            "ring": kept["ring"], "n_cells": kept["n"]}))
    if not out:
        return pd.DataFrame(columns=["site_id", "cell_id", "region", "lat", "lon", "distance_km",
                                     "azimuth_deg", "az_bin", "ring", "n_cells"])
    return pd.concat(out, ignore_index=True)


def _lane_spacing(kept, clat, clon, spacing_km):
    m = kept["idx"].size
    keep = np.zeros(m, bool)
    n_new = kept["n"].copy()
    for b in np.unique(kept["az_bin"]):
        rows = np.nonzero(kept["az_bin"] == b)[0]
        rows = rows[np.argsort(kept["d"][rows], kind="stable")]
        last = rows[0]
        keep[last] = True
        for q in rows[1:]:
            i, j = kept["idx"][last], kept["idx"][q]
            _, _, dd = GEOD.inv(clon[i], clat[i], clon[j], clat[j])
            if dd / 1000.0 >= spacing_km:
                keep[q] = True
                last = q
            else:
                n_new[last] += n_new[q]
    kept = {k: v[keep] for k, v in kept.items() if k != "n"} | {"n": n_new[keep]}
    return kept


def lane_space_route_cells(k, spacing_km):
    """Method C on thinned cells (twin of lane_space_route_cells_rev1.m)."""
    if spacing_km <= 0 or len(k) == 0:
        return k.copy()
    k = k.reset_index(drop=True)
    keep = np.zeros(len(k), bool)
    n_new = k["n_cells"].to_numpy(float).copy()
    for _, rows in k.groupby([k["site_id"].astype(str), "az_bin"]).groups.items():
        rows = np.array(sorted(rows, key=lambda i: k.at[i, "distance_km"]))
        last = rows[0]
        keep[last] = True
        for q in rows[1:]:
            _, _, dd = GEOD.inv(k.at[last, "lon"], k.at[last, "lat"], k.at[q, "lon"], k.at[q, "lat"])
            if dd / 1000.0 >= spacing_km:
                keep[q] = True
                last = q
            else:
                n_new[last] += n_new[q]
    out = k.copy()
    out["n_cells"] = n_new
    return out.loc[keep].reset_index(drop=True)


def free_space_loss_db(d_km, f_mhz):
    return 32.4478 + 20.0 * np.log10(d_km) + 20.0 * np.log10(f_mhz)


def prune_route_cells(table, lower_bound_db, threshold_db):
    lb = np.asarray(lower_bound_db, float)
    th = np.asarray(threshold_db, float)
    if np.isnan(lb).any() or np.isnan(th).any():
        raise ValueError("NaN in the bound or the threshold")
    keep = lb < th
    return table.loc[keep].reset_index(drop=True), int((~keep).sum())


def refine_route_cells(full, coarse, metric_fn, margin_db):
    keys = ["site_id", "cell_id"] if "site_id" in full.columns else ["cell_id"]
    bkeys = ["site_id", "az_bin"] if "site_id" in full.columns else ["az_bin"]
    f = full.reset_index(drop=True).copy()
    c = coarse.copy()
    c["metric"] = np.asarray(metric_fn(c), float)
    f = f.merge(c[keys + ["metric"]], on=keys, how="left")
    bmin = c.groupby(bkeys)["metric"].min().reset_index()
    if "site_id" in full.columns:
        smin = c.groupby("site_id")["metric"].min().rename("smin").reset_index()
        bmin = bmin.merge(smin, on="site_id")
    else:
        bmin["smin"] = c["metric"].min()
    bins = bmin.loc[bmin["metric"] <= bmin["smin"] + margin_db, bkeys]
    want = f.merge(bins.assign(_w=True), on=bkeys, how="left")["_w"].fillna(False).to_numpy(bool)
    todo = want & f["metric"].isna().to_numpy()
    if todo.any():
        f.loc[todo, "metric"] = np.asarray(metric_fn(f.loc[todo]), float)
    return f.loc[f["metric"].notna()].reset_index(drop=True), bins.reset_index(drop=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("sites_csv")
    ap.add_argument("out_csv")
    ap.add_argument("cells_csv", nargs="+")
    ap.add_argument("--radius-km", type=float, default=300.0)
    ap.add_argument("--az-bin-deg", type=float, default=1.0)
    ap.add_argument("--ring-km", type=float, default=5.0)
    ap.add_argument("--lane-spacing-km", type=float, default=0.0)
    a = ap.parse_args()
    sites = pd.read_csv(a.sites_csv)
    cells = pd.concat([pd.read_csv(f) for f in a.cells_csv], ignore_index=True)
    k = thin_route_cells(sites, cells, a.radius_km, a.az_bin_deg, a.ring_km, a.lane_spacing_km)
    k.to_csv(a.out_csv, index=False)
    print(f"{len(sites)} sites, {len(cells)} cells -> {len(k)} kept rows in {a.out_csv}")


if __name__ == "__main__":
    main()
