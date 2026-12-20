function tests = test_in_at_frequency_rev1
%TEST_IN_AT_FREQUENCY_REV1 Back-calculated ship I/N for a NEXRAD on a given
%   frequency, from saved paths (emc_in_at_frequency_rev1). Made-up paths
%   and required loss; values worked by hand.
tests = functiontests(localfunctions);
end

function setupOnce(tc)
tc.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(mfilename("fullpath"))));
end

function [P, Lq, f] = laydown()
% Site s1, cell 1 at 50 km: m_magnetron = 226.1132 dB, m_solid_state = 228 dB;
% cell 2 at 100 km: 240 dB for both. Same at every reliability (50, 20, 10).
% Required loss at the -6 dB criterion: x(f) = 230 - 2|f - 3050| for both
% types, f = 3030:3070.
P = table(["s1"; "s1"], int64([1; 2]), [50; 100], [30.1; 30.2], [-79.5; -79.0], ...
    VariableNames=["site_id", "cell_id", "distance_km", "lat", "lon"]);
for k = 1:3
    P.("m_magnetron_" + k) = [226.1132; 240];
    P.("m_solid_state_" + k) = [228; 240];
end
f = (3030:3070)';
n = numel(f);
Lq = table([f; f], repmat("NEXRAD to ship", 2*n, 1), [repmat("magnetron", n, 1); repmat("solid_state", n, 1)], ...
    [230 - 2*abs(f - 3050); 230 - 2*abs(f - 3050)], VariableNames=["f_nexrad_mhz", "direction", "system", "l_req_db"]);
end

function testByHand(tc)
% s1 at 3050 MHz: magnetron I/N = -6 + 230 - 226.1132 = -2.1132 dB; solid
% state -6 + 230 - 228 = -4 dB; worst magnetron, cell 1 at 50 km.
% s1 at 3040 MHz (second row of F, a second record at the same site):
% x = 210, magnetron -6 + 210 - 226.1132 = -22.1132 dB.
[P, Lq] = laydown();
F = table(["r1"; "r2"], ["s1"; "s1"], [3050; 3040], VariableNames=["record_id", "site_id", "f_mhz"]);
T = emc_in_at_frequency_rev1(P, F, Lq, ref_in_db=-6, reliability_pct=[50 20 10]);
r = T(T.reliability_pct == 20, :);
tc.verifyEqual(r.record_id', ["r1" "r2"]);
tc.verifyEqual(r.in_magnetron_db', [-2.1132 -22.1132], AbsTol=1e-9);
tc.verifyEqual(r.in_solid_state_db(1), -4, AbsTol=1e-9);
tc.verifyEqual(r.in_db', [-2.1132 -22.1132], AbsTol=1e-9);
tc.verifyEqual(r.worst_system(1), "magnetron");
tc.verifyEqual(r.binding_cell_id(1), int64(1));
tc.verifyEqual([r.binding_distance_km(1) r.binding_lat(1) r.binding_lon(1)], [50 30.1 -79.5]);
tc.verifyEqual(height(T), 6);           % 2 records x 3 reliabilities
end

function testNoRouteCells(tc)
% A record whose site has no saved paths: I/N NaN, status "no route cells".
[P, Lq] = laydown();
F = table(["r1"; "r9"], ["s1"; "s9"], [3050; 3050], VariableNames=["record_id", "site_id", "f_mhz"]);
T = emc_in_at_frequency_rev1(P, F, Lq, ref_in_db=-6, reliability_pct=[50 20 10]);
r = T(T.record_id == "r9", :);
tc.verifyEqual(height(r), 3);
tc.verifyTrue(all(isnan(r.in_db)));
tc.verifyEqual(unique(r.status), "no route cells");
tc.verifyEqual(unique(T.status(T.record_id == "r1")), "evaluated");
end

function testAgreesWithLimits(tc)
% I/N above the -6 dB criterion exactly where emc_limits_from_paths_rev1
% forbids the channel (x > m_min is I/N > criterion).
[P, Lq, f] = laydown();
F = table(compose("r%d", (1:numel(f))'), repmat("s1", numel(f), 1), f, VariableNames=["record_id", "site_id", "f_mhz"]);
T = emc_in_at_frequency_rev1(P, F, Lq, ref_in_db=-6, reliability_pct=[50 20 10]);
L = emc_limits_from_paths_rev1(P, Lq, f_nexrad_mhz=f, reliability_pct=[50 20 10]);
r = T(T.reliability_pct == 20, :);
q = L(L.reliability_pct == 20, :);
forb = f >= q.forbid_lo_mhz' & f <= q.forbid_hi_mhz';
tc.verifyEqual(r.in_db > -6, any(forb, 2));
end

function testMissingFrequencyStops(tc)
% A frequency the required loss table doesn't cover stops.
[P, Lq] = laydown();
F = table("r1", "s1", 2900, VariableNames=["record_id", "site_id", "f_mhz"]);
tc.verifyError(@() emc_in_at_frequency_rev1(P, F, Lq, ref_in_db=-6, reliability_pct=[50 20 10]), "emc:limits");
end
