function tests = test_thinning_rev1
%TEST_THINNING_REV1 Tests for route_cells_rev1, thin_route_cells_rev1,
%   prune_route_cells_rev1 and refine_route_cells_rev1 (made-up sites and
%   cells only).
tests = functiontests(localfunctions);
end

function setupOnce(tc)
tc.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(mfilename("fullpath"))));
tc.TestData.E = wgs84Ellipsoid("km");
end

function C = cells_on_bearing(tc, la0, lo0, az, d_km)
[la, lo] = reckon(la0, lo0, d_km(:), az, tc.TestData.E);
C = table(int64(1:numel(d_km))', repmat("test", numel(d_km), 1), la, lo, ...
    VariableNames=["cell_id", "region", "lat", "lon"]);
end

function testKnownAnswerRings(tc)
% Cells due north at 11, 13 and 31 km (off the ring edges, so rounding
% can't move a cell), 5 km rings: 11 and 13 km share ring 2 (floor(11/5) =
% floor(13/5) = 2), 31 km is ring 6. Expected kept: the 11 km cell (stands
% for 2 cells) and the 31 km cell (1 cell).
C = cells_on_bearing(tc, 30, -80, 0.5, [11 13 31]);
S = table("s1", 30, -80, VariableNames=["site_id", "lat", "lon"]);
K = thin_route_cells_rev1(S, C, radius_km=100);
tc.verifyEqual(sort(K.cell_id), int64([1; 3]));
tc.verifyEqual(K.n_cells(K.cell_id == 1), 2);   % 11 and 13 km
tc.verifyEqual(K.n_cells(K.cell_id == 3), 1);
tc.verifyEqual(K.distance_km(K.cell_id == 1), 11, AbsTol=1e-6);
end

function testLaneSpacing(tc)
% Same cells, method C with 15 km: kept 11 km, then 31 km is 20 km away
% (>= 15), so both stay. With 25 km: 31 km is 20 km away (< 25), so it is
% dropped and the 11 km cell stands for all 3 cells.
C = cells_on_bearing(tc, 30, -80, 0.5, [11 13 31]);
S = table("s1", 30, -80, VariableNames=["site_id", "lat", "lon"]);
K15 = thin_route_cells_rev1(S, C, radius_km=100, lane_spacing_km=15);
tc.verifyEqual(sort(K15.cell_id), int64([1; 3]));
K25 = thin_route_cells_rev1(S, C, radius_km=100, lane_spacing_km=25);
tc.verifyEqual(K25.cell_id, int64(1));
tc.verifyEqual(K25.n_cells, 3);
end

function testRadiusAndEmpty(tc)
% Cells at 10 and 30 km with a 20 km radius: only the 10 km cell. A site
% 1,000 km away gets no rows and no error.
C = cells_on_bearing(tc, 30, -80, 90, [10 30]);
S = table(["s1"; "far"], [30; 40], [-80; -60], VariableNames=["site_id", "lat", "lon"]);
K = thin_route_cells_rev1(S, C, radius_km=20);
tc.verifyEqual(K.site_id, "s1");
tc.verifyEqual(K.cell_id, int64(1));
end

function testWrapAt360(tc)
% Azimuths 359.6 and 0.4 deg fall in bins 359 and 0 (1 deg bins), so both
% cells at 11 km stay; 0.4 and 0.6 deg (11.5 km, same ring 2) share bin 0,
% so one stays.
E = tc.TestData.E;
[la, lo] = reckon(30, -80, [11; 11; 11.5], [359.6; 0.4; 0.6], E);
C = table(int64([1; 2; 3]), repmat("t", 3, 1), la, lo, VariableNames=["cell_id", "region", "lat", "lon"]);
S = table("s1", 30, -80, VariableNames=["site_id", "lat", "lon"]);
K = thin_route_cells_rev1(S, C, radius_km=50);
tc.verifyEqual(sort(K.cell_id), int64([1; 2]));
tc.verifyEqual(sort(K.az_bin), [0; 359]);
end

function testNearestMatchesBruteForce(tc)
% Random made-up cells around two sites: each kept cell is the nearest in
% its (az_bin, ring) group by a separate brute-force search, every nonempty
% group has one kept cell, and n_cells sums to the cells within the radius.
rs = RandStream("mrg32k3a", Seed=7);
E = tc.TestData.E;
la = 30 + 2 * rand(rs, 4000, 1) - 1; lo = -80 + 2 * rand(rs, 4000, 1) - 1;
C = table(int64(1:4000)', repmat("t", 4000, 1), la, lo, VariableNames=["cell_id", "region", "lat", "lon"]);
S = table(["a"; "b"], [30; 30.3], [-80; -79.6], VariableNames=["site_id", "lat", "lon"]);
K = thin_route_cells_rev1(S, C, radius_km=80, az_bin_deg=5, ring_km=10);
for s = 1:2
    d = distance(S.lat(s), S.lon(s), C.lat, C.lon, E);
    az = mod(azimuth(S.lat(s), S.lon(s), C.lat, C.lon, E), 360);
    in = d <= 80;
    key = floor(az(in) / 5) * 1e6 + floor(d(in) / 10);
    ids = C.cell_id(in); dd = d(in);
    groups = unique(key);
    Ks = K(K.site_id == S.site_id(s), :);
    tc.verifyEqual(height(Ks), numel(groups));
    tc.verifyEqual(sum(Ks.n_cells), nnz(in));
    for g = groups'
        m = key == g;
        [~, i] = min(dd(m)); idg = ids(m);
        tc.verifyTrue(ismember(idg(i), Ks.cell_id));
    end
end
end

function testRouteCellsFromMat(tc)
% A made-up zone .mat: 3 x 4 grid at 0.01 deg from lat 10, lon 20, with
% source cells at (row 1, col 1) and (row 3, col 4). Row 1 is the southern
% edge (georefcells default), so the centers are (10.005, 20.005) and
% (10.025, 20.035). Ids: row = floor(100.005 * 100) = 10000, col =
% floor(200.005 * 100) = 20000, id = 10000 * 36000 + 20000 = 360020000;
% second: 10002 * 36000 + 20003 = 360092003.
f = fullfile(tempdir, "route_cells_test_rev1.mat");
source_mask = zeros(3, 4, "uint8"); source_mask(1, 1) = 1; source_mask(3, 4) = 1;
params = struct("latlim", [10 10.03], "lonlim", [20 20.04], "cells_per_degree", 100);
save(f, "source_mask", "params");
c = onCleanup(@() delete(f));
T = route_cells_rev1("t", f);
tc.verifyEqual(T.cell_id, int64([360020000; 360092003]));
tc.verifyEqual(T.lat, [10.005; 10.025], AbsTol=1e-9);
tc.verifyEqual(T.lon, [20.005; 20.035], AbsTol=1e-9);
end

function testPruneByBound(tc)
% Lower bounds 150, 160, 170 dB against a threshold of 160 dB: a cell can
% be dropped only when its lower bound is at least the threshold, so the
% 160 and 170 dB cells go and the 150 dB cell stays.
T = table(int64([1; 2; 3]), [150; 160; 170], VariableNames=["cell_id", "lb"]);
[K, dropped] = prune_route_cells_rev1(T, T.lb, 160);
tc.verifyEqual(K.cell_id, int64(1));
tc.verifyEqual(dropped, 2);
end

function testFreeSpaceLoss(tc)
% Free-space loss at 100 km and 3050 MHz: 32.4478 + 20*log10(100) +
% 20*log10(3050) = 32.4478 + 40 + 69.6860 = 142.1338 dB.
tc.verifyEqual(free_space_loss_db_rev1(100, 3050), 142.1338, AbsTol=1e-3);
end

function testRefine(tc)
% Bins 0, 1, 2. Coarse metrics: bin 0 -> 150 dB, bin 1 -> 152 dB, bin 2 ->
% 170 dB; with a 3 dB margin, bins within 3 dB of the minimum (150) are 0
% and 1, so their full cells are computed too, and bin 2 is not. The full
% set holds a 140 dB cell in bin 1 that the coarse set missed, so the final
% minimum is 140 dB.
full = table(int64((1:6)'), [0; 0; 1; 1; 2; 2], VariableNames=["cell_id", "az_bin"]);
coarse = full([1 3 5], :);
truth = containers.Map(num2cell(int64(1:6)), num2cell([150 155 152 140 170 171]));
fn = @(T) cellfun(@(k) truth(k), num2cell(T.cell_id));
[R, info] = refine_route_cells_rev1(full, coarse, fn, 3);
tc.verifyEqual(sort(R.cell_id), int64([1; 2; 3; 4; 5]));
tc.verifyEqual(min(R.metric), 140);
tc.verifyEqual(info.refined_bins, [0; 1]);
end

function testNexradSites(tc)
% The committed NCEI list (December 19, 2026) has 163 NEXRAD and 47 TDWR
% rows; 4 NEXRAD are overseas (Azores, Japan, two in Korea), so 159 remain,
% and the Python twin's CSV has the same 159 sites and coordinates.
root = fileparts(mfilename("fullpath"));
T = read_nexrad_sites_rev1(fullfile(root, "data", "nexrad", "nexrad-stations_20261219.txt"));
tc.verifyEqual(height(T), 159);
P = readtable(fullfile(root, "data", "nexrad", "nexrad_sites_rev1.csv"), TextType="string");
tc.verifyEqual(T.site_id, P.site_id);
tc.verifyEqual(T.lat, P.lat, AbsTol=1e-9);
tc.verifyEqual(T.lon, P.lon, AbsTol=1e-9);
end

function testRadiusInclusive(tc)
% A cell exactly at the radius is inside (distance <= radius): set the
% radius to the cell's own WGS84 distance.
E = tc.TestData.E;
[la, lo] = reckon(30, -80, 37.3, 45, E);
d0 = distance(30, -80, la, lo, E);
C = table(int64(1), "t", la, lo, VariableNames=["cell_id", "region", "lat", "lon"]);
S = table("s1", 30, -80, VariableNames=["site_id", "lat", "lon"]);
K = thin_route_cells_rev1(S, C, radius_km=d0);
tc.verifyEqual(height(K), 1);
end
