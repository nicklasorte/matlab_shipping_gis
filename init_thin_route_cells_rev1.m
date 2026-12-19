%INIT_THIN_ROUTE_CELLS_REV1 Route cell CSVs and thinned cells around the NEXRAD sites.
%   Writes outputs/route_cells/route_cells_<region>_rev1.csv (route cell
%   centers per region) and, around each NEXRAD site in NOAA's public list
%   (data/nexrad), outputs/thinning/thinned_cells_nexrad_<R>km_rev1.csv
%   (nearest route cell per 1 deg azimuth bin and 5 km ring within R km)
%   and ..._lane<S>km_rev1.csv (the same after spacing along the lane,
%   method C), with a per-site summary and a run log.
%   Python twin: python/route_cells.py, python/nexrad_sites.py,
%   python/thin_route_cells.py (same rows).
%
%   Settings: R = 700 km, past the farthest cell that can interfere under
%   the limit rule emc_nexrad_limits_rev1 uses (ITM loss exceeded 90
%   percent of the time, that is the 10 percent reliability, minus the
%   coupling exceeded 1 percent of the time, against the largest required
%   loss): 655 km co-channel for the solid-state radar on a sea path
%   (outputs/emc/stat_itm_3050_rev1.csv q10, stat_mag_3050_rev1.csv), plus
%   about 7 percent. The earlier 450 km came from the joint 10 percent
%   statistic, which the limits don't use (red team 2026-12-19 RT-03).
root = fileparts(mfilename("fullpath"));
addpath(root);
radius_km = 700; az_bin_deg = 1; ring_km = 5; lane_spacing_km = 10;
make_route_cells = false;   % true rebuilds the route cell CSVs (minutes)
src = struct( ...
    "lower48", fullfile(root, "outputs", "2024_2025", "shipping_zone_2024_2025_routes.shp"), ...
    "alaska", fullfile(root, "outputs", "2018_2019", "alaska", "shipping_zone_alaska_2018_2019_routes.shp"), ...
    "hawaii", fullfile(root, "outputs", "2024_2025", "hawaii", "shipping_zone_hawaii_2024_2025_routes.shp"), ...
    "prusvi", fullfile(root, "outputs", "2024_2025", "prusvi", "shipping_zone_prusvi_2024_2025_routes.shp"), ...
    "guam", fullfile(root, "outputs", "guam", "shipping_zone_guam_cnmi_links_2024_2025_ships_rev1.mat"));
rc_dir = fullfile(root, "outputs", "route_cells");
th_dir = fullfile(root, "outputs", "thinning");
if ~isfolder(rc_dir), mkdir(rc_dir); end
if ~isfolder(th_dir), mkdir(th_dir); end
log_file = fullfile(th_dir, "thinning_run_rev1.log");
fid = fopen(log_file, "w"); c = onCleanup(@() fclose(fid));
logf = @(varargin) fprintf(fid, "%s  %s\n", string(datetime("now", Format="yyyy-MM-dd HH:mm:ss")), sprintf(varargin{:}));

logf("radius %g km, az bin %g deg, ring %g km, lane spacing %g km", radius_km, az_bin_deg, ring_km, lane_spacing_km);
regions = string(fieldnames(src))';
parts = cell(numel(regions), 1);
for k = 1:numel(regions)
    f = fullfile(rc_dir, "route_cells_" + regions(k) + "_rev1.csv");
    if make_route_cells || ~isfile(f)
        T = route_cells_rev1(regions(k), src.(regions(k)));
        writetable(T, f);
    else
        T = readtable(f, TextType="string");
        T.cell_id = int64(T.cell_id);
    end
    logf("%s: %d route cells", regions(k), height(T));
    parts{k} = T;
end
cells = vertcat(parts{:});
sites = read_nexrad_sites_rev1(fullfile(root, "data", "nexrad", "nexrad-stations_20261219.txt"));
logf("%d NEXRAD sites (NOAA NCEI list, US and possessions)", height(sites));
K = thin_route_cells_rev1(sites(:, ["site_id", "lat", "lon"]), cells, radius_km=radius_km, ...
    az_bin_deg=az_bin_deg, ring_km=ring_km);
writetable(K, fullfile(th_dir, sprintf("thinned_cells_nexrad_%gkm_rev1.csv", radius_km)));
KC = thin_route_cells_rev1(sites(:, ["site_id", "lat", "lon"]), cells, radius_km=radius_km, ...
    az_bin_deg=az_bin_deg, ring_km=ring_km, lane_spacing_km=lane_spacing_km);
writetable(KC, fullfile(th_dir, sprintf("thinned_cells_nexrad_%gkm_lane%gkm_rev1.csv", radius_km, lane_spacing_km)));
S = groupsummary(K, "site_id", "sum", "n_cells");
S = renamevars(S, ["GroupCount", "sum_n_cells"], ["thinned", "route_cells_in_radius"]);
SC = groupsummary(KC, "site_id");
[~, j] = ismember(S.site_id, SC.site_id);
S.lane_spacing = SC.GroupCount(j);
S = outerjoin(sites(:, ["site_id", "name", "st"]), S, Keys="site_id", MergeKeys=true);
S.route_cells_in_radius(isnan(S.route_cells_in_radius)) = 0;
S.thinned(isnan(S.thinned)) = 0;
S.lane_spacing(isnan(S.lane_spacing)) = 0;
writetable(S, fullfile(th_dir, sprintf("thinning_summary_nexrad_%gkm_rev1.csv", radius_km)));
logf("thinned rows %d, after lane spacing %d, sites with route cells %d of %d", ...
    height(K), height(KC), nnz(S.thinned > 0), height(S));
