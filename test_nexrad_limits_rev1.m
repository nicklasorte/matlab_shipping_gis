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
    tc.verifyEqual(r10.binding_cell_id, int64(1));
    tc.verifyGreaterThanOrEqual(height(P), 1);
    tc.verifyEqual(I.n_thinned, 3);
end
end

function testPruningDropsFarCells(tc)
% Loss = free space exactly, dg = 0, var margin 0, probe 1 cell (50 km):
% m(50 km) = 136.1132 dB is the threshold. Lower bounds FSL - 0: 100 km
% 142.1338 and 200 km 148.1544, both at or above 136.1132, so both are
% pruned and only the probe is computed.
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

function [L, el] = pl_by_cell(~, T, add)
% Loss = FSL + add(cell, :) (one column per time percentage).
L = free_space_loss_db_rev1(T.distance_km, 3050) + add(double(T.cell_id), :);
el = zeros(height(T), 2);
end

function testPruningPerPercentage(tc)
% Red team RT-01. Reliabilities [50 20 10]; loss above free space: cells 1
% and 2 +60, +30, 0 dB; cell 3 (200 km) 0 dB at every percentage; dg = 0;
% x(f) = 160 - 2|f - 3050|. Probe = cell 1 (50 km): m50 = 136.1132 + 60 =
% 196.1132, m10 = 136.1132. Cell 3: lower bound 148.1544 - 10 = 138.1544,
% below the 50 percent threshold 196.1132, so it must be kept; its m50 =
% 148.1544 gives the 50 percent hole 160 - 2|df| > 148.1544, |df| <=
% 5: 3045-3055 MHz, binding cell 3. Every method must find it.
[S, K] = laydown();
f = (3040:3060)'; n = numel(f);
Lq = table([f; f], repmat("NEXRAD to ship", 2*n, 1), [repmat("magnetron", n, 1); repmat("solid_state", n, 1)], ...
    [160 - 2*abs(f - 3050); 160 - 2*abs(f - 3050)], VariableNames=["f_nexrad_mhz", "direction", "system", "l_req_db"]);
add = [60 30 0; 60 30 0; 0 0 0];
for meth = ["full", "A", "AD", "ACD"]
    Lim = emc_nexrad_limits_rev1(S, K, f_nexrad_mhz=f, lreq=Lq, method=meth, reliability_pct=[50 20 10], ...
        pathloss_fn=@(s, T) pl_by_cell(s, T, add), dg_fn=@(a, b) zeros(numel(a), 2), probe_n=1);
    r50 = Lim(Lim.reliability_pct == 50, :);
    tc.verifyEqual([r50.forbid_lo_mhz r50.forbid_hi_mhz], [3045 3055], meth);
    tc.verifyEqual(r50.binding_cell_id, int64(3), meth);
end
end

function testStrictInequality(tc)
% Loss 186 dB on every path and percentage, dg = -40: m = 226 dB exactly.
% x(f) = 230 - 2|df| equals 226 at |df| = 2, which is not interference
% (strictly greater is), so the hole is 3049-3051, not 3048-3052.
[S, K, Lq] = laydown();
Lim = emc_nexrad_limits_rev1(S, K, f_nexrad_mhz=(3040:3060)', lreq=Lq, method="full", ...
    pathloss_fn=@(s, T) deal(186 * ones(height(T), 3), zeros(height(T), 2)), ...
    dg_fn=@(a, b) repmat([-40 -40], numel(a), 1), var_margin_db=100);
r10 = Lim(Lim.reliability_pct == 10, :);
tc.verifyEqual([r10.forbid_lo_mhz r10.forbid_hi_mhz], [3049 3051]);
end

function testRangesOneChannelApart(tc)
% x = 227 dB at 3049 and 3051, 220 at 3050, 200 elsewhere; m = 226 (as
% above): 3049 and 3051 are forbidden and 3050 isn't, so two ranges.
[S, K] = laydown();
f = (3040:3060)'; x = 200 * ones(size(f)); x(f == 3049 | f == 3051) = 227; x(f == 3050) = 220;
n = numel(f);
Lq = table([f; f], repmat("NEXRAD to ship", 2*n, 1), [repmat("magnetron", n, 1); repmat("solid_state", n, 1)], ...
    [x; x], VariableNames=["f_nexrad_mhz", "direction", "system", "l_req_db"]);
Lim = emc_nexrad_limits_rev1(S, K, f_nexrad_mhz=f, lreq=Lq, method="full", ...
    pathloss_fn=@(s, T) deal(186 * ones(height(T), 3), zeros(height(T), 2)), ...
    dg_fn=@(a, b) repmat([-40 -40], numel(a), 1), var_margin_db=100);
r10 = Lim(Lim.reliability_pct == 10, :);
tc.verifyEqual([r10.forbid_lo_mhz r10.forbid_hi_mhz], [3049 3049; 3051 3051]);
end

function testBindingCell(tc)
% Cell 1 (50 km) +60 dB, cell 2 (100 km) +0 dB, cell 3 (200 km) +60 dB,
% dg = -40: m1 = 136.1132 + 100 = 236.11, m2 = 142.1338 + 40 = 182.13,
% m3 = 148.1544 + 100 = 248.15. The binding cell is 2, at 100 km.
[S, K, Lq] = laydown();
add = [60 60 60; 0 0 0; 60 60 60];
Lim = emc_nexrad_limits_rev1(S, K, f_nexrad_mhz=(3040:3060)', lreq=Lq, method="full", ...
    pathloss_fn=@(s, T) pl_by_cell(s, T, add), dg_fn=@(a, b) repmat([-40 -40], numel(a), 1));
r10 = Lim(Lim.reliability_pct == 10, :);
tc.verifyEqual(unique(r10.binding_cell_id), int64(2));
tc.verifyEqual(unique(r10.binding_distance_km), 100, AbsTol=1e-9);
end

function testInfoStatus(tc)
% A site with cells is "evaluated"; one without is "no route cells within
% the radius", so an empty limit isn't read as "no interference".
[S, K, Lq] = laydown();
S = [S; table("far", 40, -60, VariableNames=["site_id", "lat", "lon"])];
[~, ~, I] = emc_nexrad_limits_rev1(S, K, f_nexrad_mhz=(3040:3060)', lreq=Lq, method="full", ...
    pathloss_fn=@(s, T) pl_fsl_plus(s, T, 50), dg_fn=@(a, b) zeros(numel(a), 2));
tc.verifyEqual(I.status, ["evaluated"; "no route cells within the radius"]);
end

function testTakeoffAnglesOutsideTableAreClampedAndCounted(tc)
% Real antenna tables on a coarse 1 deg grid (-10:1:15). Two cells: cell 1
% has NEXRAD angle -12 (below the table) and ship angle 5; cell 2 has NEXRAD
% angle -3 and ship angle 61.65 (above the table, as seen at one NEXRAD). Both are clamped, so
% n_clamped = 2 and the run finishes. By hand: cell 1 clamps once, cell 2
% clamps once.
[S, K, Lq] = laydown();
K = K(1:2, :);
grid = (-10:1:15)';
pl = @(~, T) deal(repmat(free_space_loss_db_rev1(T.distance_km, 3050) + 50, 1, 3), [-12 5; -3 61.65]);
[~, ~, I] = emc_nexrad_limits_rev1(S, K, f_nexrad_mhz=(3040:3060)', lreq=Lq, method="full", ...
    pathloss_fn=pl, el_grid_deg=grid);
tc.verifyEqual(I.n_clamped, 2);
end

function testNexradAngleAboveTableErrors(tc)
% A NEXRAD takeoff angle of 16 deg is above the table top (15), where a raised
% beam could be nearer than the table edge: error, not a clamp.
[S, K, Lq] = laydown();
K = K(1, :);
pl = @(~, T) deal(repmat(free_space_loss_db_rev1(T.distance_km, 3050) + 50, 1, 3), [16 0]);
tc.verifyError(@() emc_nexrad_limits_rev1(S, K, f_nexrad_mhz=(3040:3060)', lreq=Lq, method="full", ...
    pathloss_fn=pl, el_grid_deg=(-10:1:15)'), "emc:limits");
end
