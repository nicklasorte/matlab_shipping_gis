function T = emc_forbidden_ranges_rev1(site_id, St, X, types, dirs, f_mhz, reliability_pct)
%EMC_FORBIDDEN_RANGES_REV1 Forbidden channel ranges of one site, per direction and combined.
%   T = EMC_FORBIDDEN_RANGES_REV1(site_id, St, X, types, dirs, f_mhz, reliability_pct)
%     St     computed paths of the site: cell_id, distance_km and
%            m_<type>_<k> (path loss minus coupling, dB) for each type and
%            each k = 1..numel(reliability_pct)
%     X      required loss (dB), numel(f_mhz) by numel(types) by numel(dirs)
%     dirs   interference directions, in X's page order
%   A channel is forbidden in a direction when X exceeds the smallest m of
%   any type. With more than one direction, rows with direction "combined"
%   hold the union of the directions' forbidden channels.
%
%   T: site_id, reliability_pct, direction, forbid_lo_mhz, forbid_hi_mhz
%   (one row per run of adjacent channels), m_min_db, binding_system,
%   binding_direction, binding_cell_id, binding_distance_km (the type,
%   direction and cell with the smallest margin to that direction's largest
%   required loss, repeated on each range).
%   The path metric m is the same in both directions: ITM loss is
%   reciprocal, and each antenna has one pattern for transmit and receive.
%
%   Errors: emc:limits (a NaN in X or in m).
%   Built-ins: min, any, diff, find (runs of channels).
arguments
    site_id (1, 1) string
    St table
    X double
    types (1, :) string
    dirs (1, :) string
    f_mhz (:, 1) double
    reliability_pct (1, :) double
end
nt = numel(types); nd = numel(dirs);
if ~isequal(size(X, 1:3), [numel(f_mhz) nt nd])
    error("emc:limits", "X must be channels by types by directions (%d by %d by %d).", numel(f_mhz), nt, nd);
end
xmax = reshape(max(X, [], 1), nt, nd);
names = dirs;
if nd > 1, names = [dirs, "combined"]; end
parts = {};
for r = 1:numel(reliability_pct)
    M = St{:, "m_" + types + "_" + r};            % cells by types
    [mm, ii] = min(M, [], 1, "includenan");
    if any(isnan(mm)) || any(isnan(X), "all")
        error("emc:limits", "Site %s: NaN in the path metric or the required loss.", site_id);
    end
    bad = reshape(any(X > mm, 2), numel(f_mhz), nd);      % channels by directions
    margin = mm.' - xmax;                         % types by directions
    for k = 1:numel(names)
        if k <= nd, use = k; else, use = 1:nd; end
        b = any(bad(:, use), 2);
        if ~any(b), continue; end
        [~, q] = min(margin(:, use), [], "all");
        [t, d] = ind2sub([nt numel(use)], q);
        f = f_mhz(b);
        br = [true; diff(f) > 1 + 1e-9];          % runs of adjacent 1 MHz channels
        lo = f(br); hi = f([br(2:end); true]); n = numel(lo);
        parts{end + 1} = table(repmat(site_id, n, 1), repmat(reliability_pct(r), n, 1), repmat(names(k), n, 1), lo, hi, ...
            repmat(mm(t), n, 1), repmat(types(t), n, 1), repmat(dirs(use(d)), n, 1), repmat(St.cell_id(ii(t)), n, 1), ...
            repmat(St.distance_km(ii(t)), n, 1), VariableNames=["site_id", "reliability_pct", "direction", "forbid_lo_mhz", ...
            "forbid_hi_mhz", "m_min_db", "binding_system", "binding_direction", "binding_cell_id", "binding_distance_km"]); %#ok<AGROW>
    end
end
if isempty(parts)
    T = table(strings(0, 1), zeros(0, 1), strings(0, 1), zeros(0, 1), zeros(0, 1), zeros(0, 1), strings(0, 1), strings(0, 1), ...
        zeros(0, 1, "like", St.cell_id), zeros(0, 1), VariableNames=["site_id", "reliability_pct", "direction", "forbid_lo_mhz", ...
        "forbid_hi_mhz", "m_min_db", "binding_system", "binding_direction", "binding_cell_id", "binding_distance_km"]);
else
    T = vertcat(parts{:});
end
end
