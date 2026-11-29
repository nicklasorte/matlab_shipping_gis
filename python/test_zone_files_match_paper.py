"""Red team RT-01: the committed lower-48 zone files must hold the land areas the paper and CLAUDE.md report.

Expected values (worked by hand from outputs/rerun_logs_20261120/lower48.log, the base run with the St. Lawrence
cells): 301,161 / 638,713 / 1,270,233 km^2 at 25 / 50 / 100 km. Tolerance 50 km^2 (polygon simplification noise is
under 30 km^2 between runs: 301,161 vs 301,168 at 25 km).
"""
import os
import geopandas as gpd
import pytest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
EXPECTED = {25: 301161, 50: 638713, 100: 1270233}   # lower48.log lines "U.S. land in zone"


@pytest.mark.parametrize("d_km", [25, 50, 100])
def test_lower48_zone_land_matches_paper(d_km):
    f = os.path.join(ROOT, "outputs", "2024_2025", f"shipping_zone_2024_2025_ships_{d_km}km_land.shp")
    area = gpd.read_file(f).to_crs(6933).area.sum() / 1e6
    assert abs(area - EXPECTED[d_km]) <= 50, f"{d_km} km: file {area:.0f} km^2, paper {EXPECTED[d_km]} km^2"
