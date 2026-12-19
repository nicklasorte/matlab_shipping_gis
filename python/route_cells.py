"""Route cell centers per region, the Python twin of route_cells_rev1.m.

A route cell is a 0.01 degree grid cell whose center lies inside the region's
route polygons (the routes shapefile the zone runs write), or, for Guam and
the Northern Mariana Islands, a nonzero cell of source_mask in the zone .mat
(that run saves its grids and writes no routes shapefile).

Each cell gets a global id, so ids are unique across regions:
    row = floor((lat_center + 90) * 100), col = floor((lon_center + 180) * 100)
    cell_id = row * 36000 + col

Usage:
    python3 python/route_cells.py <region> <source> <out_csv>
      region   lower48 | hawaii | prusvi | alaska | guam
      source   routes .shp, or the Guam zone .mat
Writes a CSV with columns cell_id, region, lat, lon (6 decimals).
"""
import sys

import numpy as np

CELL_DEG = 0.01


def cell_ids(lat, lon):
    row = np.floor((lat + 90.0) / CELL_DEG + 1e-6).astype(np.int64)
    col = np.floor((lon + 180.0) / CELL_DEG + 1e-6).astype(np.int64)
    return row * 36000 + col


def cells_from_shapefile(shp):
    import geopandas as gpd
    import shapely

    g = gpd.read_file(shp)
    lats, lons = [], []
    for geom in g.geometry.values:
        if geom is None or geom.is_empty:
            continue
        minx, miny, maxx, maxy = geom.bounds
        c0 = int(np.floor(minx / CELL_DEG)) - 1
        c1 = int(np.ceil(maxx / CELL_DEG)) + 1
        r0 = int(np.floor(miny / CELL_DEG)) - 1
        r1 = int(np.ceil(maxy / CELL_DEG)) + 1
        lon_c = (np.arange(c0, c1) + 0.5) * CELL_DEG
        lat_c = (np.arange(r0, r1) + 0.5) * CELL_DEG
        lo, la = np.meshgrid(lon_c, lat_c)
        inside = shapely.contains_xy(geom, lo.ravel(), la.ravel())
        lats.append(la.ravel()[inside])
        lons.append(lo.ravel()[inside])
    lat = np.concatenate(lats)
    lon = np.concatenate(lons)
    ids, first = np.unique(cell_ids(lat, lon), return_index=True)
    return ids, lat[first], lon[first]


def cells_from_guam_mat(mat):
    import scipy.io as sio

    m = sio.loadmat(mat, squeeze_me=True, struct_as_record=False)
    p = m["params"]
    mask = m["source_mask"]
    mask = mask.toarray() if hasattr(mask, "toarray") else np.asarray(mask)
    step = 1.0 / float(p.cells_per_degree)
    # georefcells default: row 1 is the southern edge, column 1 the western edge.
    r, c = np.nonzero(mask)
    lat = p.latlim[0] + (r + 0.5) * step
    lon = p.lonlim[0] + (c + 0.5) * step
    ids, first = np.unique(cell_ids(lat, lon), return_index=True)
    return ids, lat[first], lon[first]


def main(region, source, out_csv):
    if source.lower().endswith(".mat"):
        ids, lat, lon = cells_from_guam_mat(source)
    else:
        ids, lat, lon = cells_from_shapefile(source)
    with open(out_csv, "w") as f:
        f.write("cell_id,region,lat,lon\n")
        for i, a, b in zip(ids, lat, lon):
            f.write(f"{i},{region},{a:.6f},{b:.6f}\n")
    print(f"{region}: {ids.size} route cells -> {out_csv}")


if __name__ == "__main__":
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    main(*sys.argv[1:])
