function [K, n_dropped] = prune_route_cells_rev1(T, lower_bound_db, threshold_db)
%PRUNE_ROUTE_CELLS_REV1 Drop cells that can't set the limit (method A).
%   [K, n_dropped] = PRUNE_ROUTE_CELLS_REV1(T, lower_bound_db, threshold_db)
%   keeps the rows of T whose lower bound on the coupling loss is below the
%   threshold, and drops the rest.
%
%     T               table of cells (any columns), one row per cell
%     lower_bound_db  a lower bound on each cell's coupling loss (dB), for
%                     example free-space loss minus the largest time
%                     variability and the largest antenna coupling gain
%     threshold_db    scalar, or one per row: a coupling loss that some
%                     cell is known to reach or go below (for example the
%                     smallest computed loss among a few probe cells)
%
%   A cell whose lower bound is at or above the threshold can't have a
%   smaller coupling loss than the cell that reached the threshold, so it
%   can't widen the limit. The pruning is exact when the lower bound holds.
%
%   Python twin: python/thin_route_cells.py (prune_route_cells).
arguments
    T table
    lower_bound_db (:,1) double
    threshold_db (:,1) double
end
if numel(lower_bound_db) ~= height(T)
    error("shipzone:prune:size", "lower_bound_db needs one value per row (%d).", height(T));
end
if ~(isscalar(threshold_db) || numel(threshold_db) == height(T))
    error("shipzone:prune:size", "threshold_db must be scalar or one per row.");
end
if any(isnan(lower_bound_db)) || any(isnan(threshold_db))
    error("shipzone:prune:nan", "NaN in the bound or the threshold.");
end
keep = lower_bound_db < threshold_db;
K = T(keep, :);
n_dropped = nnz(~keep);
end
