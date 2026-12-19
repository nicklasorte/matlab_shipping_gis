function K = lane_space_route_cells_rev1(K, spacing_km)
%LANE_SPACE_ROUTE_CELLS_REV1 Spacing along the lane (method C) on thinned cells.
%   K = LANE_SPACE_ROUTE_CELLS_REV1(K, spacing_km) takes thinned cells
%   (thin_route_cells_rev1 output, or a subset such as the cells left after
%   pruning) and, per site and azimuth bin, walks the cells outward by
%   distance_km and keeps a cell only when it is at least spacing_km from
%   the last kept cell (geodesic, WGS84). A dropped cell's n_cells adds to
%   the last kept cell, so n_cells still sums to the cells represented.
%   Same rule as thin_route_cells_rev1's lane_spacing_km option.
%   Python twin: python/thin_route_cells.py (lane_space_route_cells).
%   Built-ins: distance (Mapping Toolbox), findgroups.
arguments
    K table
    spacing_km (1, 1) double {mustBeNonnegative}
end
if spacing_km == 0 || height(K) == 0, return; end
E = wgs84Ellipsoid("km");
keep = false(height(K), 1);
n_new = K.n_cells;
[g, ~] = findgroups(string(K.site_id), K.az_bin);
for b = 1:max(g)
    rows = find(g == b);
    [~, o] = sort(K.distance_km(rows));
    rows = rows(o);
    last = rows(1); keep(last) = true;
    for j = 2:numel(rows)
        q = rows(j);
        if distance(K.lat(last), K.lon(last), K.lat(q), K.lon(q), E) >= spacing_km
            keep(q) = true; last = q;
        else
            n_new(last) = n_new(last) + n_new(q);
        end
    end
end
K.n_cells = n_new;
K = K(keep, :);
end
