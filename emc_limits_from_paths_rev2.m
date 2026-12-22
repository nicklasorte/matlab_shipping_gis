function Lim = emc_limits_from_paths_rev2(Paths, lreq, opts)
%EMC_LIMITS_FROM_PATHS_REV2 NEXRAD channel limits from saved paths, per direction and combined.
%   Lim = EMC_LIMITS_FROM_PATHS_REV2(Paths, lreq, f_nexrad_mhz=f,
%   reliability_pct=r, directions=d) recomputes each site's forbidden
%   channels from the paths an emc_nexrad_limits_rev2 run saved, for any
%   required loss (another ship I/N, receiver or emission model).
%   Supersedes emc_limits_from_paths_rev1 for runs with two directions.
%
%   Why this is exact for any required loss: the path metric m = path loss
%   - coupling doesn't depend on it, pruning doesn't use it, and rev2
%   refines around the smallest m of each ship radar type on its own, so
%   the run computes the same cells whatever the required loss is.
%
%   Paths: site_id, cell_id, distance_km, m_<type>_<k>. Lim: the columns of
%   emc_forbidden_ranges_rev1.
%   Name-value: f_nexrad_mhz (MHz), reliability_pct (the run's, in its
%   order), directions (default "NEXRAD to ship").
%   Errors: emc:limits.
%   Built-ins: findgroups, splitapply considered; a loop over sites, since
%   each site returns a table of any height.
arguments
    Paths table
    lreq table
    opts.f_nexrad_mhz (:, 1) double
    opts.reliability_pct (1, :) double
    opts.directions (1, :) string {mustBeMember(opts.directions, ["NEXRAD to ship", "ship to NEXRAD"])} = "NEXRAD to ship"
end
types = ["magnetron", "solid_state"];
need = ["site_id", "cell_id", "distance_km", reshape("m_" + types.' + "_" + (1:numel(opts.reliability_pct)), 1, [])];
miss = setdiff(need, string(Paths.Properties.VariableNames));
if ~isempty(miss)
    error("emc:limits", "Paths need columns %s.", strjoin(miss, ", "));
end
X = emc_lreq_by_direction_rev1(lreq, types, opts.directions, opts.f_nexrad_mhz);
sid = string(Paths.site_id);
ids = unique(sid, "stable");
parts = cell(numel(ids), 1);
for s = 1:numel(ids)
    parts{s} = emc_forbidden_ranges_rev1(ids(s), Paths(sid == ids(s), :), X, types, opts.directions, ...
        opts.f_nexrad_mhz, opts.reliability_pct);
end
Lim = vertcat(parts{:});
if isempty(parts)
    St = table(strings(0, 1), int64(zeros(0, 1)), zeros(0, 1), VariableNames=["site_id", "cell_id", "distance_km"]);
    Lim = emc_forbidden_ranges_rev1("", St, X, types, opts.directions, opts.f_nexrad_mhz, zeros(1, 0));
end
end
