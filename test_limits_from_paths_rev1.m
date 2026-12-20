function tests = test_limits_from_paths_rev1
%TEST_LIMITS_FROM_PATHS_REV1 Limits for another ship I/N from saved paths
%   (emc_limits_from_paths_rev1). Path loss minus coupling per cell doesn't
%   depend on the ship I/N, so the limits from the saved paths must equal a
%   fresh emc_nexrad_limits_rev1 run. Made-up path loss, coupling and
%   required loss (the laydown of test_nexrad_limits_rev1).
tests = functiontests(localfunctions);
end

function setupOnce(tc)
tc.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(mfilename("fullpath"))));
end

function [S, K, Lq] = laydown()
% One site; cells due east at 50, 100 and 200 km. Required loss
% x(f) = 230 - 2|f - 3050| dB for both types, f = 3040:3060.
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

function testShiftedCriterionByHand(tc)
% Loss = FSL + 50 dB, dg = -40 dB: m(50 km) = 136.1132 + 90 = 226.1132 dB.
% A ship I/N 2 dB higher lowers the required loss by 2 dB: x = 228 - 2|df|,
% forbidden where 228 - 2|df| > 226.1132, |df| < 0.9434: 3050 only.
[S, K, Lq] = laydown();
[~, P] = emc_nexrad_limits_rev1(S, K, f_nexrad_mhz=(3040:3060)', lreq=Lq, method="full", ...
    pathloss_fn=@(s, T) pl_fsl_plus(s, T, 50), dg_fn=@(a, b) repmat([-40 -40], numel(a), 1));
Lq2 = Lq; Lq2.l_req_db = Lq2.l_req_db - 2;
L = emc_limits_from_paths_rev1(P, Lq2, f_nexrad_mhz=(3040:3060)', reliability_pct=[50 20 10]);
r = L(L.reliability_pct == 20, :);
tc.verifyEqual([r.forbid_lo_mhz r.forbid_hi_mhz], [3050 3050]);
tc.verifyEqual(r.m_min_db, 226.1132, AbsTol=1e-3);
tc.verifyEqual(r.binding_cell_id, int64(1));
end

function testEqualsFreshRun(tc)
% For the original criterion and a shifted one, the limits from the saved
% paths equal a fresh run, row for row and column for column.
[S, K, Lq] = laydown();
args = {"f_nexrad_mhz", (3040:3060)', "method", "full", "pathloss_fn", @(s, T) pl_fsl_plus(s, T, 50), ...
    "dg_fn", @(a, b) repmat([-40 -41], numel(a), 1)};
[L0, P] = emc_nexrad_limits_rev1(S, K, args{:}, lreq=Lq);
for shift = [0 -1 3]
    Lq2 = Lq; Lq2.l_req_db = Lq2.l_req_db + shift;
    Lf = emc_nexrad_limits_rev1(S, K, args{:}, lreq=Lq2);
    Lp = emc_limits_from_paths_rev1(P, Lq2, f_nexrad_mhz=(3040:3060)', reliability_pct=[50 20 10]);
    tc.verifyEqual(Lp, Lf, sprintf("shift %g dB", shift));
end
tc.verifyEqual(height(L0), 3);    % one range at each of the three reliabilities
end

function testNoPathsNoRows(tc)
% No saved paths: an empty limits table with the usual columns.
[S, K, Lq] = laydown();
[~, P] = emc_nexrad_limits_rev1(S, K, f_nexrad_mhz=(3040:3060)', lreq=Lq, method="full", ...
    pathloss_fn=@(s, T) pl_fsl_plus(s, T, 50), dg_fn=@(a, b) repmat([-40 -40], numel(a), 1));
L = emc_limits_from_paths_rev1(P([], :), Lq, f_nexrad_mhz=(3040:3060)', reliability_pct=[50 20 10]);
tc.verifyEqual(height(L), 0);
tc.verifyTrue(all(ismember(["site_id", "forbid_lo_mhz", "binding_cell_id"], string(L.Properties.VariableNames))));
end

function testMissingColumnStops(tc)
% Paths without the m_<type>_<r> columns for every reliability stop.
[S, K, Lq] = laydown();
[~, P] = emc_nexrad_limits_rev1(S, K, f_nexrad_mhz=(3040:3060)', lreq=Lq, method="full", ...
    pathloss_fn=@(s, T) pl_fsl_plus(s, T, 50), dg_fn=@(a, b) repmat([-40 -40], numel(a), 1));
P.m_magnetron_3 = [];
tc.verifyError(@() emc_limits_from_paths_rev1(P, Lq, f_nexrad_mhz=(3040:3060)', reliability_pct=[50 20 10]), "emc:limits");
end
