"""NEXRAD (WSR-88D) sites from NOAA NCEI's public station list.

Source: https://www.ncei.noaa.gov/access/homr/file/nexrad-stations.txt
(downloaded December 19, 2026 to data/nexrad/nexrad-stations_20261219.txt).
Keeps STNTYPE NEXRAD (not TDWR) in the United States and its possessions.
Twin: read_nexrad_sites_rev1.m.

Usage: python3 python/nexrad_sites.py <stations_txt> <out_csv>
"""
import re
import sys

import pandas as pd

US_AND_P = {"UNITED STATES", "GUAM", "PUERTO RICO"}
NAMES = ["ncdcid", "icao", "wban", "name", "country", "st", "county", "lat", "lon",
         "elev_ft", "utc", "stntype"]


def read_sites(path):
    lines = open(path, encoding="latin-1").read().replace("\r", "").splitlines()
    spans = [m.span() for m in re.finditer(r"-+", lines[1])]
    rows = [{k: line[a:b].strip() for k, (a, b) in zip(NAMES, spans)} for line in lines[2:] if line.strip()]
    t = pd.DataFrame(rows)
    t = t[t.stntype.str.contains("NEXRAD") & t.country.isin(US_AND_P)].copy()
    t["lat"] = t.lat.astype(float)
    t["lon"] = t.lon.astype(float)
    t["ground_elev_m"] = (t.elev_ft.astype(float) * 0.3048).round(1)
    t = t.rename(columns={"icao": "site_id"})
    return t[["site_id", "name", "st", "country", "lat", "lon", "ground_elev_m"]].sort_values("site_id")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    s = read_sites(sys.argv[1])
    s.to_csv(sys.argv[2], index=False)
    print(f"{len(s)} NEXRAD sites -> {sys.argv[2]}")
