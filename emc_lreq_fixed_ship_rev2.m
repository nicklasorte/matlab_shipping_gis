function T = emc_lreq_fixed_ship_rev2(f_nexrad_mhz, f_ship_mhz, opts)
%EMC_LREQ_FIXED_SHIP_REV2 Required loss against NEXRAD frequency, ship radar on one frequency.
%   T = EMC_LREQ_FIXED_SHIP_REV2(f_nexrad_mhz, f_ship_mhz) returns one row per
%   NEXRAD frequency and interferer-victim pair (emc_required_loss_rev1 row
%   order) with the required path loss after FDR, main beam to main beam:
%     l_req_db = L_req(co-channel, NEXRAD gain at f) - OFR(|f - f_ship|)
%   NEXRAD gain G(f) = G(3050 MHz) + 20 log10(f/3050) (fixed aperture), as
%   in init_emc_nexrad_sweep_rev1, at the frequency of the signal: the
%   NEXRAD channel for NEXRAD to ship, the ship frequency for ship to
%   NEXRAD (rev1 used the channel for both). An optional field
%   P.ship.solid_state_rise_us gives the solid-state radar's pulses a rise
%   time (us; none is published, so 0 when the field is absent, which is
%   the strict case: 20 dB per decade at every offset). A mode with a
%   tx_b20_mhz value (radar_modes_rev2.csv) takes its spectrum from its
%   published 3 dB and 20 dB bandwidths instead (emc_emission_bw_rev1). OFR per Rec. ITU-R SM.337-6 (emc_ofr_rev1,
%   600 MHz span). Every ship mode sits on f_ship_mhz, which must be inside
%   each mode's published tuning range (and on a channel center for a
%   stepped mode), or the call stops.
%
%   Name-value options:
%     ship_in_db  ship I/N criterion (default P.ship.in_db, -6 dB, Rec.
%                 ITU-R M.1460-2)
%     nexrad_in   "pulsed" (default) or "constant" (M.1849-3), for the
%                 ship-to-NEXRAD rows
%     params      [P, modes] from emc_params_rev1 (default: read them)
%
%   T columns: f_nexrad_mhz, f_ship_mhz, df_mhz, direction, system,
%   interferer, victim, nexrad_gain_dbi, l_req_db.
%   Python twin: python/emc_lreq_fixed_ship.py (agrees to 0.01 dB).
%   Built-ins considered: none computes SM.337 FDR; the emc_* functions do.
arguments
    f_nexrad_mhz (:, 1) double {mustBePositive}
    f_ship_mhz (1, 1) double {mustBePositive}
    opts.ship_in_db (1, 1) double = NaN
    opts.nexrad_in (1, 1) string {mustBeMember(opts.nexrad_in, ["pulsed", "constant"])} = "pulsed"
    opts.params cell = {}
end
if isempty(opts.params)
    [P, modes] = emc_params_rev1();
else
    [P, modes] = opts.params{:};
end
nx = P.nexrad;
nm = height(modes);
for m = 1:nm
    lo = modes.f_lo_mhz(m); hi = modes.f_hi_mhz(m); st = modes.f_step_mhz(m);
    on = f_ship_mhz >= lo - 1e-9 && f_ship_mhz <= hi + 1e-9;
    if on && st > 0
        on = abs(mod(f_ship_mhz - lo + 1e-9, st)) < 1e-6;
    end
    if ~on
        error("emc:shipTuning", "Ship mode %s %s can't tune to %g MHz (%g-%g MHz, step %g).", ...
            modes.system(m), modes.mode(m), f_ship_mhz, lo, hi, st);
    end
end
df = abs(f_nexrad_mhz - f_ship_mhz);
df_u = unique(df).';
if any(df_u > 300)
    error("emc:offset", "Offsets above 300 MHz are outside the 600 MHz OFR span.");
end
bpf = [nx.bpf_f1_mhz nx.bpf_f2_mhz nx.bpf_f3_mhz nx.bpf_f4_mhz];
T0 = emc_required_loss_rev1(P, modes);
ss_rise = 0;
if isfield(P.ship, "solid_state_rise_us"), ss_rise = P.ship.solid_state_rise_us; end
n = height(T0);
ofr = zeros(n, numel(df_u));
nx_tau = [nx.pulse_short_us, nx.pulse_long_us];
r = 0;
for j = 1:2
    h_nx = @(f) emc_selectivity_rev1(f, "nexrad", tau_us=nx_tau(j), bpf=bpf);
    p_nx = @(f) emc_emission_rev1(f, nx_tau(j), nx.rise_us);
    for m = 1:nm
        chirp = modes.tx_bw_mhz(m) * (modes.otr_k(m) == 10);
        rise = P.magnetron.rise_us;
        if modes.system(m) == "solid_state", rise = ss_rise; end
        p_m = @(f) emc_emission_rev1(f, modes.pulse_us(m), rise, chirp);
        if any(modes.Properties.VariableNames == "tx_b20_mhz") && isfinite(modes.tx_b20_mhz(m))
            p_m = @(f) emc_emission_bw_rev1(f, modes.tx_bw_mhz(m), modes.tx_b20_mhz(m));
        end
        h_m = @(f) emc_selectivity_rev1(f, "ship", if_mhz=modes.if_mhz(m), floor_db=P.ship.if_floor_db, poles=P.ship.if_poles);
        r = r + 1; ofr(r, :) = emc_ofr_rev1(df_u, p_m, h_nx, span_mhz=600);
        r = r + 1; ofr(r, :) = emc_ofr_rev1(df_u, p_nx, h_m, span_mhz=600);
    end
end
% Ship to NEXRAD: the signal is on the ship frequency.
Ps = P;
Ps.nexrad.gain_dbi = nx.gain_dbi + 20*log10(f_ship_mhz/P.analysis.f_mhz);
Ts = emc_required_loss_rev1(Ps, modes, nexrad_in=opts.nexrad_in, ship_in_db=opts.ship_in_db);
rv = Ts.direction == "ship to NEXRAD";
nf = numel(f_nexrad_mhz);
parts = cell(nf, 1);
for i = 1:nf
    Pi = P;
    Pi.nexrad.gain_dbi = nx.gain_dbi + 20*log10(f_nexrad_mhz(i)/P.analysis.f_mhz);
    Tc = emc_required_loss_rev1(Pi, modes, nexrad_in=opts.nexrad_in, ship_in_db=opts.ship_in_db);
    Tc.l_req_db(rv) = Ts.l_req_db(rv);
    g = repmat(Pi.nexrad.gain_dbi, n, 1); g(rv) = Ps.nexrad.gain_dbi;
    q = find(df_u == df(i), 1);
    parts{i} = table(repmat(f_nexrad_mhz(i), n, 1), repmat(f_ship_mhz, n, 1), repmat(df(i), n, 1), ...
        Tc.direction, Tc.system, Tc.interferer, Tc.victim, g, Tc.l_req_db - ofr(:, q), ...
        VariableNames=["f_nexrad_mhz", "f_ship_mhz", "df_mhz", "direction", "system", "interferer", "victim", ...
        "nexrad_gain_dbi", "l_req_db"]);
end
T = vertcat(parts{:});
end
