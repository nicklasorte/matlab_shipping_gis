function T = route_cells_rev1(region, source)
%ROUTE_CELLS_REV1 Route cell centers of one region as a table.
%   T = ROUTE_CELLS_REV1(region, source) returns one row per 0.01 degree
%   route cell: cell_id, region, lat, lon (cell center, degrees).
%
%     region  text label written to every row, for example "lower48"
%     source  the region's routes shapefile (one polygon per 1 degree tile,
%             written by the zone runs), or a zone .mat saved with grids
%             (save_grids = true; Guam), whose source_mask is read instead
%
%   A cell is a route cell when its center lies inside the route polygons,
%   or, for a .mat source, when source_mask is nonzero. Route polygons
%   follow cell edges, so centers never sit on a boundary.
%
%   cell_id is global, so ids are unique across regions:
%     row = floor((lat + 90) * 100), col = floor((lon + 180) * 100),
%     cell_id = row * 36000 + col.
%
%   Python twin: python/route_cells.py (same cells and ids).
%   Built-ins considered: readgeotable gives geopolyshape objects, which
%   have no point-in-polygon test, so shaperead with polyshape and
%   isinterior is used.
arguments
    region (1,1) string
    source (1,1) string {mustBeFile}
end
cell_deg = 0.01;
[~, ~, ext] = fileparts(source);
if strcmpi(ext, ".mat")
    m = load(source, "source_mask", "params");
    if ~isfield(m, "source_mask")
        error("shipzone:routeCells:noMask", "%s has no source_mask (run with save_grids = true).", source);
    end
    step = 1 / m.params.cells_per_degree;
    if abs(step - cell_deg) > 1e-12
        error("shipzone:routeCells:grid", "%s uses a %.4g deg grid, not 0.01 deg.", source, step);
    end
    % georefcells default: row 1 at the southern edge, column 1 at the western edge.
    [r, c] = find(m.source_mask);
    lat = m.params.latlim(1) + (r - 0.5) * step;
    lon = m.params.lonlim(1) + (c - 0.5) * step;
else
    S = shaperead(source, "UseGeoCoords", true);
    lat_parts = cell(numel(S), 1);
    lon_parts = cell(numel(S), 1);
    for k = 1:numel(S)
        la = S(k).Lat(:); lo = S(k).Lon(:);
        if all(isnan(la)), continue; end
        warning("off", "MATLAB:polyshape:repairedBySimplify");
        ps = polyshape(lo, la);
        warning("on", "MATLAB:polyshape:repairedBySimplify");
        c0 = floor(min(lo, [], "omitnan") / cell_deg) - 1;
        c1 = ceil(max(lo, [], "omitnan") / cell_deg) + 1;
        r0 = floor(min(la, [], "omitnan") / cell_deg) - 1;
        r1 = ceil(max(la, [], "omitnan") / cell_deg) + 1;
        [LO, LA] = meshgrid(((c0:c1-1) + 0.5) * cell_deg, ((r0:r1-1) + 0.5) * cell_deg);
        in = isinterior(ps, LO(:), LA(:));
        lat_parts{k} = LA(in);
        lon_parts{k} = LO(in);
    end
    lat = vertcat(lat_parts{:});
    lon = vertcat(lon_parts{:});
end
row = int64(floor((lat + 90) / cell_deg + 1e-6));
col = int64(floor((lon + 180) / cell_deg + 1e-6));
id = row * 36000 + col;
[id, first] = unique(id);
T = table(id, repmat(region, numel(id), 1), lat(first), lon(first), ...
    VariableNames=["cell_id", "region", "lat", "lon"]);
end
