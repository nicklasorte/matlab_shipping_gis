function X = emc_lreq_by_direction_rev1(lreq, types, dirs, f_mhz)
%EMC_LREQ_BY_DIRECTION_REV1 Largest required loss per channel, ship radar type and direction.
%   X = EMC_LREQ_BY_DIRECTION_REV1(lreq, types, dirs, f_mhz) returns
%   numel(f_mhz) by numel(types) by numel(dirs) values: the largest
%   l_req_db over the type's modes and pulses (lreq columns f_nexrad_mhz,
%   direction, system, l_req_db; emc_lreq_fixed_ship_rev2).
%   Errors: emc:limits (a channel, type or direction with no row).
%   Built-ins: ismembertol (channel match), accumarray (largest per group).
arguments
    lreq table
    types (1, :) string
    dirs (1, :) string
    f_mhz (:, 1) double
end
[okf, i] = ismembertol(lreq.f_nexrad_mhz, f_mhz, 1e-9, DataScale=1);
[okt, t] = ismember(lreq.system, types);
[okd, d] = ismember(lreq.direction, dirs);
k = okf & okt & okd;
sz = [numel(f_mhz) numel(types) numel(dirs)];
X = accumarray([i(k) t(k) d(k)], lreq.l_req_db(k), sz, @max, NaN);
if any(isnan(X), "all")
    [a, b, c] = ind2sub(sz, find(isnan(X), 1));
    error("emc:limits", "No required loss for %s, %s at %g MHz.", types(b), dirs(c), f_mhz(a));
end
end
