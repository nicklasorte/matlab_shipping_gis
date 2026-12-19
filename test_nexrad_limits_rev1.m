function tests = test_nexrad_limits_rev1
%TEST_NEXRAD_LIMITS_REV1 Tests for emc_nexrad_limits_rev1 and
%   lane_space_route_cells_rev1 with made-up path loss, coupling and
%   required loss (no terrain, no antenna tables).
tests = functiontests(localfunctions);
end

function setupOnce(tc)
tc.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(mfilename("fullpath"))));
end

function [S, K, Lq] = laydown()
% One site; cells due east at 50, 100 and 200 km (one azimuth bin, rings
% 10, 20, 40). Required loss x(f) = 230 - 2|f - 3050| dB for both types,
% f = 3040:3060.
E = wgs84Ellipsoid("km");
d = [50; 100; 200];
[la, lo] = reckon(30, -80, d, 90, E);
S = table("s1", 30, -80, VariableNames=["site_id", "lat", "lon"]);
K = table(repmat("s1", 3, 1), int64([1; 2; 3]), la, lo, d, [90; 90; 90], [10; 20; 40], [1; 1; 1], ...
    VariableNames=["site_id", "cell_id", "lat", "lon", "distance_km", "az_bin", "ring", "n_cells"]);
f = (3040:3060)';
n = numel(f);
Lq = table([f; f], repmat("NEXRAD to ship", 2*n, 1), [repmat("magnetron", n, 1); repmat("solid_state", n, 1)], ...
    [230 - 2*abs(f - 3050); 230 - 2*abs(f - 3050)], VariableNames=["f_nexrad_mhz", "direction", "system", "l_req_db"]);
end

function [L, el] = pl_fsl_plus(~, T, add_db)
L = repmat(free_space_loss_db_rev1(T.distance_km, 3050) + add_db, 1, 3);
el = zeros(height(T), 2);
end

function testHoleByHand(tc)
% Path loss = FSL + 50 dB at every time percentage, dg = -40 dB for both
% types. 50 km: FSL = 32.4478 + 33.9794 + 69.6860 = 136.1132 dB, so m =
% 136.1132 + 50 + 40 = 226.1132 dB. Forbidden where 230 - 2|df| >
% 226.1132, |df| < 1.9434: 3049 to 3051 MHz. The 100 and 200 km cells have
% larger m and don't widen it. Same result with every method.
[S, K, Lq] = laydown();
for meth = ["full", "A", "AD", "ACD"]
    [Lim, P, I] = emc_nexrad_limits_rev1(S, K, f_nexrad_mhz=(3040:3060)', lreq=Lq, method=meth, ...
        pathloss_fn=@(s, T) pl_fsl_plus(s, T, 50), dg_fn=@(a, b) repmat([-40 -40], numel(a), 1), probe_n=1);
    tc.verifyEqual(unique(Lim.reliability_pct)', [10 20 50], meth);
    r10 = Lim(Lim.reliability_pct == 10, :);
    tc.verifyEqual([r10.forbid_lo_mhz r10.forbid_hi_mhz], [3049 3051], meth);
    tc.verifyEqual(r10.m_min_db, 226.1132, AbsTol=1e-3);
    tc.verifyEqual(r10.binding_cell_id, 1);
    tc.verifyGreaterThanOrEqual(height(P), 1);
    tc.verifyEqual(I.n_thinned, 3);
end
end

function testPruningDropsFarCells(tc)
% Probe 1 cell (50 km, m = 226.1132). Lower bounds FSL - 10: 100 km 132.13,
% 200 km 138.15, both below 226.11, so nothing is pruned with these
% numbers; with path loss = FSL + 150 dB and a 1 dB margin, m(50 km) =
% 136.11 + 150 + 40 = 326.11 and the bounds stay below it too. Use a far
% cell instead: lower bound must reach the threshold. With dg = 0 and
% loss = FSL exactly (var margin 0): m(50) = 136.1132; 100 km bound
% 142.1338 >= 136.1132 -> pruned; 200 km bound 148.1544 -> pruned.
[S, K, Lq] = laydown();
Lq.l_req_db = Lq.l_req_db - 100;     % x(f) = 130 - 2|df|: 50 km m = 136.11, no hole
[~, P, I] = emc_nexrad_limits_rev1(S, K, f_nexrad_mhz=(3040:3060)', lreq=Lq, method="A", ...
    pathloss_fn=@(s, T) pl_fsl_plus(s, T, 0), dg_fn=@(a, b) zeros(numel(a), 2), probe_n=1, var_margin_db=0);
tc.verifyEqual(I.n_after_a, 1);
tc.verifyEqual(P.cell_id, int64(1));
end

function testUnsafeMarginStops(tc)
% Loss 20 dB below free space with a 10 dB margin: stop.
[S, K, Lq] = laydown();
tc.verifyError(@() emc_nexrad_limits_rev1(S, K, f_nexrad_mhz=(3040:3060)', lreq=Lq, ...
    pathloss_fn=@(s, T) pl_fsl_plus(s, T, -20), dg_fn=@(a, b) zeros(numel(a), 2)), "emc:limits");
end

function testNoCellsNoRows(tc)
% A site with no thinned cells: no limit rows, one info row with 0 cells.
[S, K, Lq] = laydown();
S.site_id = "far";
[Lim, ~, I] = emc_nexrad_limits_rev1(S, K, f_nexrad_mhz=(3040:3060)', lreq=Lq, ...
    pathloss_fn=@(s, T) pl_fsl_plus(s, T, 50), dg_fn=@(a, b) zeros(numel(a), 2));
tc.verifyEqual(height(Lim), 0);
tc.verifyEqual(I.n_thinned, 0);
end

function testLaneSpace(tc)
% Cells on one bearing at 11, 13 and 31 km (one bin), spacing 15 km: keep
% 11 and 31 (20 km apart); the 13 km cell's n_cells adds to the 11 km cell.
E = wgs84Ellipsoid("km");
[la, lo] = reckon(30, -80, [11; 13; 31], 0.5, E);
K = table(repmat("s", 3, 1), int64([1; 2; 3]), la, lo, [11; 13; 31], [0; 0; 0], [1; 1; 1], ...
    VariableNames=["site_id", "cell_id", "lat", "lon", "distance_km", "az_bin", "n_cells"]);
K2 = lane_space_route_cells_rev1(K, 15);
tc.verifyEqual(K2.cell_id, int64([1; 3]));
tc.verifyEqual(K2.n_cells, [2; 1]);
end
