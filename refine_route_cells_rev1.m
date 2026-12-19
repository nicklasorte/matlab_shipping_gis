function [R, info] = refine_route_cells_rev1(full, coarse, metric_fn, margin_db)
%REFINE_ROUTE_CELLS_REV1 Coarse then refine (method D).
%   [R, info] = REFINE_ROUTE_CELLS_REV1(full, coarse, metric_fn, margin_db)
%   computes the metric on the coarse cells, then on the full cells of
%   every azimuth bin whose coarse minimum is within margin_db of the
%   site's coarse minimum, and returns every computed cell.
%
%     full       table of the thinned cells: cell_id, az_bin, and site_id
%                when there is more than one site
%     coarse     a subset of full (same columns), for example the cells
%                method C kept
%     metric_fn  function handle: metric = metric_fn(T) returns one value
%                per row of T, smaller is worse (for example coupling loss
%                in dB: path loss minus antenna coupling gain)
%     margin_db  refine bins whose coarse minimum is within this of the
%                site's coarse minimum
%
%   R holds the computed rows of full with a metric column. info has
%   refined_bins (site_id and az_bin of each refined bin, or az_bin alone
%   for one site), n_coarse and n_refined (rows computed in each pass).
%
%   The limit is set by the cells with the smallest metric, so only bins
%   that could hold such a cell are refined. Whether the coarse set
%   represents the other bins well enough is checked by comparing the
%   limits with the full set on sample sites.
%
%   Python twin: python/thin_route_cells.py (refine_route_cells).
%   Built-ins: groupsummary for the bin minimums, ismember for the sets.
arguments
    full table
    coarse table
    metric_fn (1,1) function_handle
    margin_db (1,1) double {mustBeNonnegative}
end
has_site = ismember("site_id", string(full.Properties.VariableNames));
if has_site
    kf = [string(full.site_id), string(full.cell_id)];
    kc = [string(coarse.site_id), string(coarse.cell_id)];
    [in_full, loc] = ismember(kc, kf, "rows");
else
    [in_full, loc] = ismember(coarse.cell_id, full.cell_id);
end
if ~all(in_full)
    error("shipzone:refine:subset", "coarse holds %d cells that are not in full.", nnz(~in_full));
end
m_coarse = metric_fn(coarse);
if numel(m_coarse) ~= height(coarse) || any(isnan(m_coarse))
    error("shipzone:refine:metric", "metric_fn must return one non-NaN value per row.");
end
metric = NaN(height(full), 1);
metric(loc) = m_coarse(:);
% Bins to refine: coarse bin minimum within margin_db of the site minimum.
C = coarse; C.metric = m_coarse(:);
if has_site
    G = groupsummary(C, ["site_id", "az_bin"], "min", "metric");
    site_min = groupsummary(C, "site_id", "min", "metric");
    [~, j] = ismember(string(G.site_id), string(site_min.site_id));
    pick = G.min_metric <= site_min.min_metric(j) + margin_db;
    bins = G(pick, ["site_id", "az_bin"]);
    want = ismember([string(full.site_id), string(full.az_bin)], ...
        [string(bins.site_id), string(bins.az_bin)], "rows");
else
    G = groupsummary(C, "az_bin", "min", "metric");
    pick = G.min_metric <= min(C.metric) + margin_db;
    bins = G.az_bin(pick);
    want = ismember(full.az_bin, bins);
end
todo = want & isnan(metric);
if any(todo)
    m_new = metric_fn(full(todo, :));
    if numel(m_new) ~= nnz(todo) || any(isnan(m_new))
        error("shipzone:refine:metric", "metric_fn must return one non-NaN value per row.");
    end
    metric(todo) = m_new(:);
end
R = full(~isnan(metric), :);
R.metric = metric(~isnan(metric));
info = struct("refined_bins", bins, "n_coarse", height(coarse), "n_refined", nnz(todo));
end
