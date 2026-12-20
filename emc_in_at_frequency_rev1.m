function T = emc_in_at_frequency_rev1(Paths, F, lreq, opts)
%EMC_IN_AT_FREQUENCY_REV1 Ship radar I/N from a NEXRAD on a given frequency, from saved paths.
%   T = EMC_IN_AT_FREQUENCY_REV1(Paths, F, lreq, ref_in_db=c,
%   reliability_pct=r) back-calculates, for each NEXRAD record in F on its
%   frequency F.f_mhz, the I/N at the worst-placed shipborne S-band radar
%   among the saved paths of its site (an emc_nexrad_limits_rev1 run's
%   second output). Single entry.
%
%   For ship type t at reliability k, with path metric m = path loss -
%   coupling (the run's m_<t>_<k>: ITM loss minus the mutual antenna gain
%   exceeded (100 - mag_pct) percent of the time, relative to the peak
%   gains) and the required loss x_t(f) (lreq, largest over the type's
%   modes, NEXRAD to ship) computed at the ship I/N criterion ref_in_db:
%       I/N_t = ref_in_db + x_t(f) - min over cells of m
%   because the required loss falls 1 dB for each 1 dB of allowed I/N
%   (emc_required_loss_rev1: l_req = EIRP + G - L - OTR - (N + I/N)). The
%   I/N is of the same kind as the criterion: NEXRAD peak power, the
%   worst ship mode, coupling exceeded (100 - mag_pct) percent of the time.
%   I/N above a criterion is exactly where emc_limits_from_paths_rev1
%   forbids the channel at that criterion.
%
%   Paths: site_id, cell_id, distance_km, m_<type>_<k>, and optionally lat
%          and lon (the cell's).
%   F:     record_id, site_id, f_mhz (several records may share a site).
%   lreq:  rows f_nexrad_mhz, direction, system, l_req_db covering every
%          F.f_mhz (emc_lreq_fixed_ship_rev1 at ship_in_db = ref_in_db).
%
%   T: one row per record and reliability: record_id, site_id,
%   reliability_pct, f_mhz, in_magnetron_db, in_solid_state_db, in_db (the
%   larger), worst_system, binding_cell_id, binding_distance_km,
%   binding_lat, binding_lon, status ("evaluated", or "no route cells"
%   with NaN I/N when the site has no saved paths).
%
%   Errors: emc:limits (a missing column, a frequency lreq doesn't cover).
%   Built-ins: min with its index for the binding cell; a loop over records
%   (groupsummary gives no argmin).
arguments
    Paths table
    F table
    lreq table
    opts.ref_in_db (1, 1) double
    opts.reliability_pct (1, :) double
end
types = ["magnetron", "solid_state"];
nrel = numel(opts.reliability_pct);
need = ["site_id", "cell_id", "distance_km"];
for t = types
    need = [need, "m_" + t + "_" + (1:nrel)]; %#ok<AGROW>
end
miss = setdiff(need, string(Paths.Properties.VariableNames));
if ~isempty(miss)
    error("emc:limits", "Paths need columns %s.", strjoin(miss, ", "));
end
if ~all(ismember(["record_id", "site_id", "f_mhz"], string(F.Properties.VariableNames)))
    error("emc:limits", "F needs record_id, site_id, f_mhz.");
end
has_ll = all(ismember(["lat", "lon"], string(Paths.Properties.VariableNames)));
Lq = lreq(lreq.direction == "NEXRAD to ship", :);
fr = double(F.f_mhz);
X = zeros(numel(fr), numel(types));
for t = 1:numel(types)
    for i = 1:numel(fr)
        sel = Lq.system == types(t) & abs(Lq.f_nexrad_mhz - fr(i)) < 1e-9;
        if ~any(sel)
            error("emc:limits", "No required loss for %s at %g MHz.", types(t), fr(i));
        end
        X(i, t) = max(Lq.l_req_db(sel));
    end
end
psid = strtrim(string(Paths.site_id));
fsid = strtrim(string(F.site_id));
n = height(F) * nrel;
[rid, sid, stat, wsys] = deal(strings(n, 1));
[rel, ff, inm, ins, inw, bdist, blat, blon] = deal(NaN(n, 1));
bcell = zeros(n, 1, "int64");
row = 0;
for i = 1:height(F)
    St = Paths(psid == fsid(i), :);
    for k = 1:nrel
        row = row + 1;
        rid(row) = string(F.record_id(i)); sid(row) = fsid(i); rel(row) = opts.reliability_pct(k); ff(row) = fr(i);
        if height(St) == 0
            stat(row) = "no route cells";
            continue
        end
        stat(row) = "evaluated";
        v = NaN(1, numel(types)); idx = zeros(1, numel(types));
        for t = 1:numel(types)
            [mm, idx(t)] = min(St.("m_" + types(t) + "_" + k));
            v(t) = opts.ref_in_db + X(i, t) - mm;
        end
        inm(row) = v(1); ins(row) = v(2);
        [inw(row), w] = max(v);            % first maximum on a tie: magnetron
        wsys(row) = types(w);
        bcell(row) = St.cell_id(idx(w)); bdist(row) = St.distance_km(idx(w));
        if has_ll
            blat(row) = St.lat(idx(w)); blon(row) = St.lon(idx(w));
        end
    end
end
T = table(rid, sid, rel, ff, inm, ins, inw, wsys, bcell, bdist, blat, blon, stat, ...
    VariableNames=["record_id", "site_id", "reliability_pct", "f_mhz", "in_magnetron_db", "in_solid_state_db", ...
    "in_db", "worst_system", "binding_cell_id", "binding_distance_km", "binding_lat", "binding_lon", "status"]);
end
