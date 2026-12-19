function K = thin_route_cells_rev1(sites, cells, opts)
%THIN_ROUTE_CELLS_REV1 Keep a few representative route cells around each site.
%   K = THIN_ROUTE_CELLS_REV1(sites, cells) returns, for each site, the route
%   cell nearest the site in each azimuth bin and range ring within the
%   screen radius.
%
%     sites  table with site_id, lat, lon (degrees); site_id any type
%     cells  table with cell_id, region, lat, lon (route_cells_rev1)
%
%   Name-value options:
%     radius_km        screen radius (km), scalar or one per site (300)
%     az_bin_deg       azimuth bin width (1 deg)
%     ring_km          range ring width (5 km)
%     lane_spacing_km  downsampling along the lane (method C): within each
%                      azimuth bin, walk the kept cells outward and keep a
%                      cell only when it is at least this far from the last
%                      kept cell (0 = off)
%
%   K has one row per kept cell and site: site_id, cell_id, region, lat,
%   lon, distance_km, azimuth_deg, az_bin, ring, n_cells. n_cells is the
%   number of route cells within the radius that the kept cell stands for;
%   n_cells sums, per site, to the cells within the radius.
%
%   Distances and azimuths are on the WGS84 ellipsoid (distance, azimuth).
%   A site with no cells within its radius adds no rows.
%
%   Python twin: python/thin_route_cells.py.
%   Built-ins: distance and azimuth (Mapping Toolbox) for the geometry;
%   unique and accumarray for the groups.
arguments
    sites table
    cells table
    opts.radius_km double {mustBePositive} = 300
    opts.az_bin_deg (1,1) double {mustBePositive} = 1
    opts.ring_km (1,1) double {mustBePositive} = 5
    opts.lane_spacing_km (1,1) double {mustBeNonnegative} = 0
end
need_s = ["site_id", "lat", "lon"];
need_c = ["cell_id", "region", "lat", "lon"];
if ~all(ismember(need_s, string(sites.Properties.VariableNames)))
    error("shipzone:thin:sites", "sites needs columns %s.", strjoin(need_s, ", "));
end
if ~all(ismember(need_c, string(cells.Properties.VariableNames)))
    error("shipzone:thin:cells", "cells needs columns %s.", strjoin(need_c, ", "));
end
n_site = height(sites);
radius = opts.radius_km(:);
if isscalar(radius), radius = repmat(radius, n_site, 1); end
if numel(radius) ~= n_site
    error("shipzone:thin:radius", "radius_km must be scalar or one per site (%d).", n_site);
end
if 360 / opts.az_bin_deg ~= round(360 / opts.az_bin_deg)
    error("shipzone:thin:azBin", "az_bin_deg must divide 360.");
end
E = wgs84Ellipsoid("km");
n_bins = round(360 / opts.az_bin_deg);
parts = cell(n_site, 1);
for s = 1:n_site
    la0 = sites.lat(s); lo0 = sites.lon(s); r = radius(s);
    % Prefilter by a box that holds the radius (km per degree of latitude
    % is at least 110.5 on WGS84).
    dlat = r / 110.5 + 0.02;
    dlon = min(180, r / (110.5 * max(cosd(min(abs(la0) + dlat, 89.9)), 1e-3)) + 0.02);
    dl = mod(cells.lon - lo0 + 180, 360) - 180;
    cand = find(abs(cells.lat - la0) <= dlat & abs(dl) <= dlon);
    if isempty(cand), continue; end
    d = distance(la0, lo0, cells.lat(cand), cells.lon(cand), E);
    in = d <= r;
    cand = cand(in); d = d(in);
    if isempty(cand), continue; end
    az = mod(azimuth(la0, lo0, cells.lat(cand), cells.lon(cand), E), 360);
    az_bin = mod(floor(az / opts.az_bin_deg), n_bins);
    ring = floor(d / opts.ring_km);
    key = az_bin * 1e6 + ring;
    [~, order] = sortrows([key, d, double(cells.cell_id(cand))]);
    [~, first, grp] = unique(key(order), "stable");
    n_in = accumarray(grp, 1);
    pick = order(first);
    kept = struct("idx", cand(pick), "d", d(pick), "az", az(pick), ...
        "az_bin", az_bin(pick), "ring", ring(pick), "n", n_in);
    if opts.lane_spacing_km > 0
        kept = lane_spacing(kept, cells, opts.lane_spacing_km, E);
    end
    m = numel(kept.idx);
    sid = sites.site_id(s);
    parts{s} = table(repmat(sid, m, 1), cells.cell_id(kept.idx), cells.region(kept.idx), ...
        cells.lat(kept.idx), cells.lon(kept.idx), kept.d, kept.az, kept.az_bin, kept.ring, kept.n, ...
        VariableNames=["site_id", "cell_id", "region", "lat", "lon", "distance_km", ...
        "azimuth_deg", "az_bin", "ring", "n_cells"]);
end
K = vertcat(parts{:});
if isempty(K)
    K = table(sites.site_id([]), cells.cell_id([]), cells.region([]), zeros(0, 1), zeros(0, 1), ...
        zeros(0, 1), zeros(0, 1), zeros(0, 1), zeros(0, 1), zeros(0, 1), ...
        VariableNames=["site_id", "cell_id", "region", "lat", "lon", "distance_km", ...
        "azimuth_deg", "az_bin", "ring", "n_cells"]);
end
end

function kept = lane_spacing(kept, cells, spacing_km, E)
% Method C: within each azimuth bin, walk the kept cells outward (by
% distance from the site) and keep a cell only when it is at least
% spacing_km from the last kept cell; a dropped cell's n adds to the last
% kept cell. Built-ins considered: none groups and walks in one call, so a
% short loop over bins is used.
keep = false(numel(kept.idx), 1);
n_new = kept.n;
[bins, ~, g] = unique(kept.az_bin);
for b = 1:numel(bins)
    rows = find(g == b);
    [~, o] = sort(kept.d(rows));
    rows = rows(o);
    last = rows(1); keep(last) = true;
    for j = 2:numel(rows)
        q = rows(j);
        dd = distance(cells.lat(kept.idx(last)), cells.lon(kept.idx(last)), ...
            cells.lat(kept.idx(q)), cells.lon(kept.idx(q)), E);
        if dd >= spacing_km
            keep(q) = true; last = q;
        else
            n_new(last) = n_new(last) + n_new(q);
        end
    end
end
f = fieldnames(kept);
kept.n = n_new;
for k = 1:numel(f)
    kept.(f{k}) = kept.(f{k})(keep);
end
end
