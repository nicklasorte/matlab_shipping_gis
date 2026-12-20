function Lim = emc_limits_from_paths_rev1(Paths, lreq, opts)
%EMC_LIMITS_FROM_PATHS_REV1 NEXRAD channel limits for another required loss, from saved paths.
%   Lim = EMC_LIMITS_FROM_PATHS_REV1(Paths, lreq, f_nexrad_mhz=f,
%   reliability_pct=r) recomputes the per-site forbidden channels from the
%   paths an emc_nexrad_limits_rev1 run saved (its second output), with a
%   new required loss lreq (emc_lreq_fixed_ship_rev1, for example at
%   another ship I/N). Lim has the columns of emc_nexrad_limits_rev1.
%
%   Why this is exact for a new ship I/N: each path's metric
%   m_t = path loss - coupling doesn't depend on the required loss, and a
%   new ship I/N shifts the required loss of both ship radar types by the
%   same dB. The run's pruning (free-space bound against the probed minimum
%   m) doesn't use the required loss, and its refinement compares margins
%   m - max_f x that all shift by that same dB, so the run would compute
%   the same cells. The same cells give the same limits. For a required
%   loss that changes shape (another ship frequency, another set of modes)
%   that isn't guaranteed; run emc_nexrad_limits_rev1 instead.
%
%   Paths: site_id, cell_id, distance_km, and m_<type>_<k> for each ship
%   type (magnetron, solid_state) and each reliability index k = 1..n in
%   the order of reliability_pct. Rows of one site may repeat (one copy per
%   case of a combined file); the minimum is the same.
%
%   Name-value options:
%     f_nexrad_mhz     NEXRAD channels (MHz), the run's
%     reliability_pct  ITM reliabilities, the run's, in its order
%
%   Errors: emc:limits (a missing m_ column; a channel with no required
%   loss).
%   Built-ins: groupsummary considered for the per-site minimum, but the
%   binding cell (the argmin) is needed too, so a loop over sites with min.
arguments
    Paths table
    lreq table
    opts.f_nexrad_mhz (:, 1) double
    opts.reliability_pct (1, :) double
end
types = ["magnetron", "solid_state"];
f = opts.f_nexrad_mhz;
nrel = numel(opts.reliability_pct);
need = ["site_id", "cell_id", "distance_km"];
for t = types
    need = [need, "m_" + t + "_" + (1:nrel)]; %#ok<AGROW>
end
miss = setdiff(need, string(Paths.Properties.VariableNames));
if ~isempty(miss)
    error("emc:limits", "Paths need columns %s.", strjoin(miss, ", "));
end
Lq = lreq(lreq.direction == "NEXRAD to ship", :);
X = zeros(numel(f), numel(types));
for t = 1:numel(types)
    for i = 1:numel(f)
        sel = Lq.system == types(t) & abs(Lq.f_nexrad_mhz - f(i)) < 1e-9;
        if ~any(sel)
            error("emc:limits", "No required loss for %s at %g MHz.", types(t), f(i));
        end
        X(i, t) = max(Lq.l_req_db(sel));
    end
end
xmax = max(X, [], 1);
Lim = table(strings(0, 1), zeros(0, 1), zeros(0, 1), zeros(0, 1), zeros(0, 1), strings(0, 1), zeros(0, 1, "int64"), zeros(0, 1), ...
    VariableNames=["site_id", "reliability_pct", "forbid_lo_mhz", "forbid_hi_mhz", "m_min_db", ...
    "binding_system", "binding_cell_id", "binding_distance_km"]);
if height(Paths) == 0
    return
end
sid = string(Paths.site_id);
ids = unique(sid, "stable");          % sites in the paths' order, as emc_nexrad_limits_rev1 lists them
parts = cell(numel(ids), 1);
for s = 1:numel(ids)
    St = Paths(sid == ids(s), :);
    T = Lim([], :);
    for rr = 1:nrel
        bad = false(numel(f), 1);
        best = inf; bsys = ""; bcell = NaN; bdist = NaN; mmin = NaN;
        for tt = 1:numel(types)
            [mm, ii] = min(St.("m_" + types(tt) + "_" + rr));
            bad = bad | X(:, tt) > mm;
            if mm - xmax(tt) < best
                best = mm - xmax(tt); bsys = types(tt); bcell = St.cell_id(ii); bdist = St.distance_km(ii);
                mmin = mm;
            end
        end
        if ~any(bad), continue; end
        fb = f(bad);
        br = [true; diff(fb) > 1 + 1e-9];      % contiguous runs of 1 MHz channels
        lo = fb(br); hi = fb([br(2:end); true]);
        n = numel(lo);
        T = [T; table(repmat(ids(s), n, 1), repmat(opts.reliability_pct(rr), n, 1), lo, hi, ...
            repmat(mmin, n, 1), repmat(bsys, n, 1), repmat(bcell, n, 1), repmat(bdist, n, 1), ...
            VariableNames=Lim.Properties.VariableNames)]; %#ok<AGROW>
    end
    parts{s} = T;
end
Lim = vertcat(Lim, parts{:});
end
