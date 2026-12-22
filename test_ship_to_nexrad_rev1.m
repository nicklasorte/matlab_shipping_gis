function tests = test_ship_to_nexrad_rev1
%TEST_SHIP_TO_NEXRAD_REV1 Both directions in the NEXRAD channel limits: the
%   victim-side required loss (emc_lreq_fixed_ship_rev2), the forbidden
%   ranges per direction and combined (emc_forbidden_ranges_rev1), the
%   limits run (emc_nexrad_limits_rev2) and the limits from saved paths
%   (emc_limits_from_paths_rev2). Made-up path loss, coupling and loss.
tests = functiontests(localfunctions);
end

function setupOnce(tc)
tc.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(mfilename("fullpath"))));
end

function [S, K, Lq] = laydown()
% As test_nexrad_limits_rev1: one site, cells due east at 50, 100, 200 km.
% Required loss (dB) at offset d = |f - 3050| MHz, f = 3040:3060:
%   NEXRAD to ship  both types 230 - 2d
%   ship to NEXRAD  magnetron 220 - 2d, solid_state 240 - 2d
E = wgs84Ellipsoid("km");
d = [50; 100; 200];
[la, lo] = reckon(30, -80, d, 90, E);
S = table("s1", 30, -80, VariableNames=["site_id", "lat", "lon"]);
K = table(repmat("s1", 3, 1), int64([1; 2; 3]), la, lo, d, [90; 90; 90], [10; 20; 40], [1; 1; 1], ...
    VariableNames=["site_id", "cell_id", "lat", "lon", "distance_km", "az_bin", "ring", "n_cells"]);
f = (3040:3060)'; n = numel(f); x = -2*abs(f - 3050);
Lq = table(repmat(f, 4, 1), [repmat("NEXRAD to ship", 2*n, 1); repmat("ship to NEXRAD", 2*n, 1)], ...
    repmat([repmat("magnetron", n, 1); repmat("solid_state", n, 1)], 2, 1), ...
    [230 + x; 230 + x; 220 + x; 240 + x], VariableNames=["f_nexrad_mhz", "direction", "system", "l_req_db"]);
end

function [L, el] = pl_fsl_plus(~, T, add_db)
L = repmat(free_space_loss_db_rev1(T.distance_km, 3050) + add_db, 1, 3);
el = zeros(height(T), 2);
end

function testBothDirectionsByHand(tc)
% Path loss = FSL + 50 dB, dg = -40 dB: at 50 km m = 226.1132 dB (as in
% test_nexrad_limits_rev1). NEXRAD to ship: 230 - 2d > 226.1132 for d <
% 1.9434 -> 3049-3051 MHz. Ship to NEXRAD: solid state 240 - 2d > 226.1132
% for d < 6.9434 -> 3044-3056 MHz; magnetron 220 never exceeds it.
% Combined: the union, 3044-3056 MHz, bound by the solid-state radar into
% NEXRAD (240 - 226.1132 = 13.8868 dB, the largest excess).
[S, K, Lq] = laydown();
pf = @(s, T) pl_fsl_plus(s, T, 50); dg = @(a, b) repmat([-40 -40], numel(a), 1);
for meth = ["full", "A", "AD", "ACD"]
    [Lim, P] = emc_nexrad_limits_rev2(S, K, f_nexrad_mhz=(3040:3060)', lreq=Lq, method=meth, ...
        directions=["NEXRAD to ship", "ship to NEXRAD"], pathloss_fn=pf, dg_fn=dg, probe_n=1);
    r = Lim(Lim.reliability_pct == 20, :);
    get = @(dd, c) r.(c)(r.direction == dd);
    tc.verifyEqual([get("NEXRAD to ship", "forbid_lo_mhz") get("NEXRAD to ship", "forbid_hi_mhz")], [3049 3051], meth);
    tc.verifyEqual([get("ship to NEXRAD", "forbid_lo_mhz") get("ship to NEXRAD", "forbid_hi_mhz")], [3044 3056], meth);
    tc.verifyEqual([get("combined", "forbid_lo_mhz") get("combined", "forbid_hi_mhz")], [3044 3056], meth);
    tc.verifyEqual(get("combined", "binding_direction"), "ship to NEXRAD");
    tc.verifyEqual(get("combined", "binding_system"), "solid_state");
    tc.verifyEqual(get("combined", "m_min_db"), 226.1132, AbsTol=1e-3);
    % from the saved paths: the same rows
    Lp = emc_limits_from_paths_rev2(P, Lq, f_nexrad_mhz=(3040:3060)', reliability_pct=[50 20 10], ...
        directions=["NEXRAD to ship", "ship to NEXRAD"]);
    tc.verifyEqual(sortrows(Lp), sortrows(Lim), meth);
end
end

function testCombinedKeepsSeparateHoles(tc)
% Forward hole 3049-3051 and a reverse hole forced to 3056-3058 (made-up
% loss): combined has both ranges, not one 3049-3058 range.
f = (3040:3060)';
St = table("s1", int64(7), 12.5, 100, 200, VariableNames=["site_id", "cell_id", "distance_km", "m_magnetron_1", "m_solid_state_1"]);
X = zeros(numel(f), 2, 2);
X(f >= 3049 & f <= 3051, 1, 1) = 101;        % NEXRAD to ship, magnetron
X(f >= 3056 & f <= 3058, 2, 2) = 201;        % ship to NEXRAD, solid state
T = emc_forbidden_ranges_rev1("s1", St, X, ["magnetron", "solid_state"], ["NEXRAD to ship", "ship to NEXRAD"], f, 20);
c = T(T.direction == "combined", :);
tc.verifyEqual([c.forbid_lo_mhz c.forbid_hi_mhz], [3049 3051; 3056 3058]);
end

function testOneDirectionEqualsRev1(tc)
% Default direction: the same limits as rev1 (new columns aside).
[S, K, Lq] = laydown();
opt = {"f_nexrad_mhz", (3040:3060)', "pathloss_fn", @(s, T) pl_fsl_plus(s, T, 50), "dg_fn", @(a, b) repmat([-40 -40], numel(a), 1), "probe_n", 1};
L1 = emc_nexrad_limits_rev1(S, K, opt{:}, lreq=Lq);
L2 = emc_nexrad_limits_rev2(S, K, opt{:}, lreq=Lq);
tc.verifyEqual(sortrows(L2(:, L1.Properties.VariableNames)), sortrows(L1));
tc.verifyEqual(unique(L2.direction), "NEXRAD to ship");
end

function testCellSetDoesNotDependOnRequiredLoss(tc)
% Per-type refinement: a site with two azimuth bins, coupling different by
% type (magnetron worst to the east, solid state to the west). Raising one
% type's required loss by 50 dB must not change the computed cells.
E = wgs84Ellipsoid("km");
d = repmat((50:10:200)', 2, 1); az = [repmat(90, 16, 1); repmat(270, 16, 1)];
[la, lo] = reckon(30, -80, d, az, E);
K = table(repmat("s1", 32, 1), int64((1:32)'), la, lo, d, az, round(d/5), ones(32, 1), ...
    VariableNames=["site_id", "cell_id", "lat", "lon", "distance_km", "az_bin", "ring", "n_cells"]);
S = table("s1", 30, -80, VariableNames=["site_id", "lat", "lon"]);
[~, ~, Lq] = laydown();
Lb = Lq; k = Lb.system == "solid_state"; Lb.l_req_db(k) = Lb.l_req_db(k) + 50;
pf = @(s, T) deal(repmat(free_space_loss_db_rev1(T.distance_km, 3050) + 30, 1, 3), [double(T.az_bin == 90) zeros(height(T), 1)]);
dg = @(a, b) [-40 + 5*a(:), -45 + 5*(a(:) == 0)];
common = {"f_nexrad_mhz", (3040:3060)', "pathloss_fn", pf, "dg_fn", dg, "probe_n", 2, "lane_spacing_km", 30, "refine_margin_db", 1};
[~, Pa] = emc_nexrad_limits_rev2(S, K, common{:}, lreq=Lq, directions=["NEXRAD to ship", "ship to NEXRAD"]);
[~, Pb] = emc_nexrad_limits_rev2(S, K, common{:}, lreq=Lb, directions=["NEXRAD to ship", "ship to NEXRAD"]);
tc.verifyEqual(sort(Pa.cell_id), sort(Pb.cell_id));
end

function testFmPulseRiseTimeByHand(tc)
% FM pulse, chirp 3 MHz, at 15 MHz (10 times half the chirp): 1e-2 with no
% rise time (rev1). With a 0.041 us rise, the edges add (1/(pi*15*0.041))^2
% = (1/1.93208)^2 = 0.267887: 2.67887e-3. Flat inside the chirp and below
% the corner 1/(pi*0.041) = 7.76 MHz.
c = 3;
tc.verifyEqual(emc_emission_rev1(15, 5, 0, c), 1e-2, RelTol=1e-12);
tc.verifyEqual(emc_emission_rev1(15, 5, 0.041, c), 2.67887e-3, RelTol=1e-5);
tc.verifyEqual(emc_emission_rev1([0 1 1.5], 5, 0.041, c), [1 1 1], AbsTol=1e-12);
end

function testSolidStateRiseTime(tc)
% A rise time for the solid-state radar lowers only its ship to NEXRAD
% rows off tune, and by the same rule for its FM and unmodulated pulses.
[P, modes] = emc_params_rev1(); Q = P; Q.ship.solid_state_rise_us = 0.041;
A = emc_lreq_fixed_ship_rev2([2800; 3050], 3050, params={P, modes});
B = emc_lreq_fixed_ship_rev2([2800; 3050], 3050, params={Q, modes});
hit = A.direction == "ship to NEXRAD" & A.system == "solid_state" & A.f_nexrad_mhz == 2800;
tc.verifyLessThan(B.l_req_db(hit), A.l_req_db(hit) - 20);
tc.verifyEqual(B.l_req_db(~hit), A.l_req_db(~hit), AbsTol=1e-9);
end

function testLreqRev2ReverseGain(tc)
% NEXRAD to ship rows equal rev1's. Ship to NEXRAD rows use the NEXRAD
% gain at the ship frequency 3050 MHz, where rev1 scaled it to f: the
% difference is -20*log10(f/3050): +0.7428 dB at 2800, 0 at 3050,
% -0.1412 dB at 3100 MHz.
f = [2800; 3050; 3100];
A = emc_lreq_fixed_ship_rev1(f, 3050); B = emc_lreq_fixed_ship_rev2(f, 3050);
tc.verifyEqual(height(A), height(B));
fw = A.direction == "NEXRAD to ship";
tc.verifyEqual(B.l_req_db(fw), A.l_req_db(fw), AbsTol=1e-12);
want = [0.7428; 0; -0.1412];
for i = 1:3
    k = ~fw & A.f_nexrad_mhz == f(i);
    tc.verifyEqual(B.l_req_db(k) - A.l_req_db(k), repmat(want(i), nnz(k), 1), AbsTol=1e-3);
end
% ship I/N moves only the NEXRAD to ship rows (red team RT-09)
C = emc_lreq_fixed_ship_rev2(f, 3050, ship_in_db=20);
tc.verifyEqual(C.l_req_db(~fw), B.l_req_db(~fw), AbsTol=1e-12);
tc.verifyEqual(C.l_req_db(fw), B.l_req_db(fw) - 26, AbsTol=1e-9);
end

function testEmissionFromPublishedBandwidths(tc)
% 3 dB bandwidth 20 MHz, 20 dB bandwidth 22 MHz: 0 dB to 10 MHz, 10 dB at
% 10.5, 20 dB at 11, then 30 dB per decade: 50 dB at 110 MHz.
p = emc_emission_bw_rev1([0 10 10.5 -11 110], 20, 22);
tc.verifyEqual(-10*log10(p), [0 0 10 20 50], AbsTol=1e-9);
tc.verifyError(@() emc_emission_bw_rev1(0, 20, 20), "emc:bandwidth");
end

function testModesRev2SolidState(tc)
% 170 kW -> 0.2 kW is -29.294 dB; on-tune rejection into the long-pulse
% NEXRAD receiver grows by 10 log10(20/3) = 8.239 dB, so the co-channel
% loss of mode 3B 33 falls 37.533 dB. NEXRAD to ship and the magnetrons
% don't use either value and stay the same.
d = fullfile(fileparts(mfilename("fullpath")), "data", "emc");
[P, m2] = emc_params_rev1(fullfile(d, "radar_params_rev1.csv"), fullfile(d, "radar_modes_rev2.csv"));
A = emc_lreq_fixed_ship_rev2([2800; 3050], 3050);
B = emc_lreq_fixed_ship_rev2([2800; 3050], 3050, params={P, m2});
s = A.direction == "NEXRAD to ship" | A.system == "magnetron";
tc.verifyEqual(B.l_req_db(s), A.l_req_db(s), AbsTol=1e-9);
k = A.interferer == "3B 33" & A.victim == "NEXRAD long" & A.f_nexrad_mhz == 3050;
tc.verifyEqual(nnz(k), 1);
tc.verifyEqual(B.l_req_db(k) - A.l_req_db(k), -37.533, AbsTol=1e-3);
end
