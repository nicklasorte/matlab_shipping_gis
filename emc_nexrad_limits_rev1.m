function [Lim, Paths, Info] = emc_nexrad_limits_rev1(sites, K, opts)
%EMC_NEXRAD_LIMITS_REV1 Forbidden NEXRAD channels that protect shipborne S-band radars.
%   [Lim, Paths, Info] = EMC_NEXRAD_LIMITS_REV1(sites, K) returns, for each
%   site, the NEXRAD channels that would interfere with a ship radar on any
%   route cell near it (NEXRAD to ship, single entry), at each ITM time
%   percentage.
%
%     sites  table: site_id, lat, lon, and optionally ant_height_m (NEXRAD
%            antenna height above ground; default opts.nexrad_height_m)
%     K      thinned route cells around the sites (thin_route_cells_rev1:
%            site_id, cell_id, lat, lon, distance_km, az_bin, n_cells)
%
%   Method, per site and ship radar type t (magnetron, solid state):
%     coupling loss  m_t = L_path - dg_t, with L_path the ITM
%                    point-to-point loss (terrain) at each time percentage
%                    and dg_t = MAG - (G_nexrad_peak + G_ship_peak), the
%                    mutual antenna gain exceeded (100 - mag_pct) percent of
%                    the time at the path's takeoff angles (NEXRAD scanning
%                    its VCPs, ship antenna rotating; mutual_antenna_gain,
%                    emc_antennas_rev1), below main beam to main beam
%     required loss  x_t(f) = the largest l_req_db over the type's modes at
%                    NEXRAD frequency f with the ship on opts.f_ship_mhz
%                    (emc_lreq_fixed_ship_rev1; ship I/N -6 dB, M.1460-2)
%     forbidden      f where x_t(f) > min over cells of m_t, for any t
%   Cell downsampling (Nick, December 19, 2026: methods A, C and D):
%     A  probe the opts.probe_n nearest cells, then drop every cell whose
%        lower bound FSL(d) - opts.var_margin_db (dg_t <= 0) is at or above
%        the smallest probed m_t for every type (exact while ITM loss stays
%        within var_margin_db of free space; checked on every path)
%     C  spacing along the lane (lane_space_route_cells_rev1)
%     D  compute C's cells, then refine every azimuth bin whose smallest
%        margin (m_t - max_f x_t) is within opts.refine_margin_db of the
%        site's smallest (refine_route_cells_rev1)
%   opts.method: "ACD" (default), "AD", "A", or "full" (every thinned
%   cell, for the checks).
%
%   Lim: one row per site, time percentage and forbidden range:
%     site_id, reliability_pct, forbid_lo_mhz, forbid_hi_mhz, m_min_db,
%     binding_system, binding_cell_id, binding_distance_km. The binding
%     cell and system are per site and time percentage (the cell with the
%     smallest margin to the worst channel), repeated on each range. A site
%     with no interference at any channel gets no row; Info.status tells a
%     site that was evaluated from one with no route cells in the radius.
%   Paths: every computed path (site_id, cell_id, distance_km, az_bin,
%     loss_db_<pct>, el_nexrad_deg, el_ship_deg, dg_<type>_db).
%   Info: one row per site: cell counts at each stage, smallest L - FSL
%     over the computed paths and every time percentage (dB), run time, and
%     status ("evaluated" or "no route cells within the radius").
%
%   Name-value options: f_nexrad_mhz (2800:3100), f_ship_mhz (3050),
%   reliability_pct ([50 20 10]), mag_pct (99), nexrad_height_m (30),
%   ship_height_m (30), itm_f_mhz (3050), terrain_dir (""), method,
%   probe_n (20), var_margin_db (10), lane_spacing_km (10),
%   refine_margin_db (3), el_grid_deg (-10:0.1:15, uniform; red team RT-02:
%   coastal sites on high ground see the sea well below -1 deg), pathloss_fn and dg_fn
%   (function handles that replace ITM and the antenna tables, for
%   tests), lreq (a precomputed emc_lreq_fixed_ship_rev1 table).
%
%   Takeoff angles outside el_grid_deg are clamped to the table edge (the
%   coupling there is never below the true coupling) and counted in
%   Info.n_clamped, except a NEXRAD takeoff angle above the table, which
%   errors, as does any angle beyond 45 deg.
%
%   Errors: emc:limits (a path whose ITM loss is more than var_margin_db
%   below free space, so pruning could drop a binding cell; a NEXRAD
%   takeoff angle above el_grid_deg; any angle beyond 45 deg).
%   Built-ins: itm_pathloss_rev1 (matlab_itm) for the path loss;
%   gain_dist_table_rev1 and mag_pair_cdf_rev1 (mutual_antenna_gain) for
%   the coupling; unique, groupsummary.
arguments
    sites table
    K table
    opts.f_nexrad_mhz (:, 1) double = (2800:3100)'
    opts.f_ship_mhz (1, 1) double = 3050
    opts.reliability_pct (1, :) double = [50 20 10]
    opts.mag_pct (1, 1) double = 99
    opts.nexrad_height_m (1, 1) double = 30
    opts.ship_height_m (1, 1) double = 30
    opts.itm_f_mhz (1, 1) double = 3050
    opts.terrain_dir (1, 1) string = ""
    opts.method (1, 1) string {mustBeMember(opts.method, ["ACD", "AD", "A", "full"])} = "ACD"
    opts.probe_n (1, 1) double {mustBeInteger, mustBePositive} = 20
    opts.var_margin_db (1, 1) double {mustBeNonnegative} = 10
    opts.lane_spacing_km (1, 1) double {mustBeNonnegative} = 10
    opts.refine_margin_db (1, 1) double {mustBeNonnegative} = 3
    opts.el_grid_deg (:, 1) double = (-10:0.1:15)'
    opts.pathloss_fn = []
    opts.dg_fn = []
    opts.lreq table = table()
end
types = ["magnetron", "solid_state"];
nrel = numel(opts.reliability_pct);
% Required loss x_t(f): largest over the type's modes, NEXRAD to ship.
Lq = opts.lreq;
if height(Lq) == 0
    Lq = emc_lreq_fixed_ship_rev1(opts.f_nexrad_mhz, opts.f_ship_mhz);
end
Lq = Lq(Lq.direction == "NEXRAD to ship", :);
X = zeros(numel(opts.f_nexrad_mhz), numel(types));
for t = 1:numel(types)
    for i = 1:numel(opts.f_nexrad_mhz)
        sel = Lq.system == types(t) & abs(Lq.f_nexrad_mhz - opts.f_nexrad_mhz(i)) < 1e-9;
        if ~any(sel)
            error("emc:limits", "No required loss for %s at %g MHz.", types(t), opts.f_nexrad_mhz(i));
        end
        X(i, t) = max(Lq.l_req_db(sel));
    end
end
xmax = max(X, [], 1);
% Antenna coupling dg_t(el_n, el_s).
dg_fn = opts.dg_fn;
use_table = isempty(dg_fn);
if use_table
    dg_fn = make_dg_fn(opts.mag_pct, opts.el_grid_deg, types);
end
g_lo = opts.el_grid_deg(1); g_hi = opts.el_grid_deg(end) - median(diff(opts.el_grid_deg));
n_clamped = 0;
% MAG never exceeds the two peak gains, so dg <= 0 bounds every path
% (exact, if loose, for method A).
dg_max = zeros(1, numel(types));
pl_fn = opts.pathloss_fn;
if isempty(pl_fn)
    pl_fn = @(site, T) itm_paths(site, T, opts);
end
if ~ismember("ant_height_m", string(sites.Properties.VariableNames))
    sites.ant_height_m = repmat(opts.nexrad_height_m, height(sites), 1);
end
rel_names = "loss_db_" + compose("%g", opts.reliability_pct);
lim_parts = {}; path_parts = {}; info_parts = cell(height(sites), 1);
for s = 1:height(sites)
    t0 = tic;
    site = sites(s, :);
    Ks = K(string(K.site_id) == string(site.site_id), :);
    store = table();
    n_after_a = height(Ks); n_coarse = NaN; n_clamped = 0;
    if height(Ks) > 0
        compute = @(T) compute_paths(T);
        switch opts.method
            case "full"
                compute(Ks);
            otherwise
                [~, o] = sort(Ks.distance_km);
                probe = Ks(o(1:min(opts.probe_n, height(Ks))), :);
                compute(probe);
                lb = free_space_loss_db_rev1(Ks.distance_km, opts.itm_f_mhz) - opts.var_margin_db;
                % Keep a cell that could set the limit at any time percentage
                % for any type (red team 2026-12-19 RT-01: the threshold is
                % per percentage, not the last one only).
                keep = false(height(Ks), 1);
                for t = 1:numel(types)
                    for r = 1:nrel
                        thr = min(store.(mcol(types(t), r)));
                        keep = keep | (lb - dg_max(t) < thr);
                    end
                end
                KA = Ks(keep | ismember(Ks.cell_id, probe.cell_id), :);
                n_after_a = height(KA);
                if opts.method == "A"
                    compute(KA);
                else
                    coarse = KA;
                    if opts.method == "ACD"
                        coarse = lane_space_route_cells_rev1(KA, opts.lane_spacing_km);
                    end
                    n_coarse = height(coarse);
                    refine_route_cells_rev1(KA, coarse, @(T) d_metric(compute(T)), opts.refine_margin_db);
                end
        end
        lim_parts{end + 1} = limits_of(site, store); %#ok<AGROW>
        path_parts{end + 1} = store; %#ok<AGROW>
    end
    min_l_fsl = NaN;
    if height(store) > 0
        min_l_fsl = min(store{:, rel_names} - free_space_loss_db_rev1(store.distance_km, opts.itm_f_mhz), [], "all");
    end
    status = "no route cells within the radius";
    if height(store) > 0
        status = "evaluated";
    end
    info_parts{s} = table(string(site.site_id), height(Ks), n_after_a, n_coarse, height(store), min_l_fsl, n_clamped, toc(t0), status, ...
        VariableNames=["site_id", "n_thinned", "n_after_a", "n_coarse", "n_computed", "min_loss_minus_fsl_db", "n_clamped", "seconds", "status"]);
end
Lim = vertcat(lim_parts{:});
if isempty(Lim)
    Lim = table(strings(0, 1), zeros(0, 1), zeros(0, 1), zeros(0, 1), zeros(0, 1), strings(0, 1), zeros(0, 1), zeros(0, 1), ...
        VariableNames=["site_id", "reliability_pct", "forbid_lo_mhz", "forbid_hi_mhz", "m_min_db", ...
        "binding_system", "binding_cell_id", "binding_distance_km"]);
end
Paths = vertcat(path_parts{:});
Info = vertcat(info_parts{:});

    function R = compute_paths(T)
        % ITM and coupling for rows of T not yet computed; returns T's rows
        % from the store (in T's order).
        if height(store) > 0
            todo = ~ismember(T.cell_id, store.cell_id);
        else
            todo = true(height(T), 1);
        end
        if any(todo)
            Tn = T(todo, :);
            [Lp, el] = pl_fn(site, Tn);
            fsl = free_space_loss_db_rev1(Tn.distance_km, opts.itm_f_mhz);
            short = Lp - fsl < -opts.var_margin_db;
            if any(short(:))
                error("emc:limits", "Site %s: %d paths have ITM loss more than %g dB below free space; pruning isn't safe.", ...
                    string(site.site_id), nnz(any(short, 2)), opts.var_margin_db);
            end
            New = Tn(:, intersect(["site_id", "cell_id", "lat", "lon", "distance_km", "az_bin", "n_cells"], ...
                string(Tn.Properties.VariableNames), "stable"));
            for rr = 1:nrel, New.(rel_names(rr)) = Lp(:, rr); end
            New.el_nexrad_deg = el(:, 1); New.el_ship_deg = el(:, 2);
            el_n = el(:, 1); el_s = el(:, 2);
            if use_table
                % Takeoff angles beyond the table: the coupling at the table edge
                % is never lower than the true coupling, so clamp and count them.
                % Ship (tilt 0, azimuth scan) and NEXRAD below the table: gain falls
                % monotonically away from the beams. NEXRAD above the table can sit
                % near a raised beam (up to 19.5 deg), so that is an error.
                if any(abs(el(:)) > 45) || any(el_n > g_hi)
                    [~, bad] = max(max(abs(el), [], 2, "omitnan") .* (any(abs(el) > 45, 2) | el_n > g_hi));
                    error("emc:limits", "Site %s: takeoff angles outside the supported range (NEXRAD above %g deg or beyond 45 deg): cell %d at %.1f km, NEXRAD %.2f deg, ship %.2f deg.", ...
                        string(site.site_id), g_hi, Tn.cell_id(bad), Tn.distance_km(bad), el_n(bad), el_s(bad));
                end
                n_clamped = n_clamped + nnz(el_n < g_lo | el_s < g_lo | el_s > g_hi);
                el_n = max(el_n, g_lo); el_s = min(max(el_s, g_lo), g_hi);
            end
            dg = dg_fn(el_n, el_s);
            for tt = 1:numel(types)
                New.("dg_" + types(tt) + "_db") = dg(:, tt);
                for rr = 1:nrel
                    New.(mcol(types(tt), rr)) = Lp(:, rr) - dg(:, tt);
                end
            end
            store = [store; New];
        end
        [~, k] = ismember(T.cell_id, store.cell_id);
        R = store(k, :);
    end

    function m = d_metric(R)
        % smallest margin to the worst channel over types and time
        % percentages (red team RT-01: not the last percentage only)
        m = inf(height(R), 1);
        for tt = 1:numel(types)
            for rr = 1:nrel
                m = min(m, R.(mcol(types(tt), rr)) - xmax(tt));
            end
        end
    end

    function T = limits_of(site, St)
        T = table();
        for rr = 1:nrel
            bad = false(numel(opts.f_nexrad_mhz), 1);
            best = inf; bsys = ""; bcell = NaN; bdist = NaN;
            for tt = 1:numel(types)
                [mm, ii] = min(St.(mcol(types(tt), rr)));
                bad = bad | X(:, tt) > mm;
                if mm - xmax(tt) < best
                    best = mm - xmax(tt); bsys = types(tt); bcell = St.cell_id(ii); bdist = St.distance_km(ii);
                    mmin = mm;
                end
            end
            if ~any(bad), continue; end
            f = opts.f_nexrad_mhz(bad);
            br = [true; diff(f) > 1 + 1e-9];      % contiguous runs of 1 MHz channels
            lo = f(br); hi = f([br(2:end); true]);
            n = numel(lo);
            T = [T; table(repmat(string(site.site_id), n, 1), repmat(opts.reliability_pct(rr), n, 1), lo, hi, ...
                repmat(mmin, n, 1), repmat(bsys, n, 1), repmat(bcell, n, 1), repmat(bdist, n, 1), ...
                VariableNames=["site_id", "reliability_pct", "forbid_lo_mhz", "forbid_hi_mhz", "m_min_db", ...
                "binding_system", "binding_cell_id", "binding_distance_km"])]; %#ok<AGROW>
        end
    end
end

function c = mcol(t, r)
c = "m_" + t + "_" + r;
end

function [Lp, el] = itm_paths(site, T, opts)
% ITM point-to-point loss and takeoff angles from the site to each cell.
args = {"validity", "off"};
if opts.terrain_dir ~= "", args = [args, {"terrain_dir", opts.terrain_dir}]; end
[Lp, ~, el] = itm_pathloss_rev1([site.lat site.lon site.ant_height_m], ...
    [T.lat T.lon repmat(opts.ship_height_m, height(T), 1)], opts.itm_f_mhz, opts.reliability_pct, args{:});
end

function fn = make_dg_fn(pct, el_grid, types)
% dg_t = MAG_pct - (G_nexrad_peak + G_ship_peak) at the takeoff angles, from
% mutual_antenna_gain tables (emc_antennas_rev1). Each takeoff angle lies
% between two grid angles; dg is the largest over the four grid corners
% around the pair (conservative), each computed once and cached.
[P, ~] = emc_params_rev1();
A = emc_antennas_rev1(P, P.analysis.f_mhz);
[scans, names] = nexrad_mode_scans_rev1("all");
Tn = gain_dist_table_rev1(A.nexrad, scans, struct("name", "WSR-88D", "mode_names", names, "el_grid_deg", el_grid, "bin_dB", 0.05));
Ts = cell(1, numel(types));
for k = 1:numel(types)
    Ts{k} = gain_dist_table_rev1(A.(types(k)), A.ship_scan.(types(k)), struct("name", types(k), "el_grid_deg", el_grid, "bin_dB", 0.05));
end
g_nx = A.nexrad.g_max_dBi;
cache = containers.Map("KeyType", "char", "ValueType", "any");
step = median(diff(el_grid));
fn = @dg;
    function out = dg(el_n, el_s)
        lo_n = floor(el_n(:) / step + 1e-9) * step; lo_s = floor(el_s(:) / step + 1e-9) * step;
        out = -inf(numel(lo_n), numel(types));
        for cn = 0:1
            for cs = 0:1
                out = max(out, dg_grid(lo_n + cn * step, lo_s + cs * step));
            end
        end
    end
    function out = dg_grid(en, es)
        en = round(en / step) * step; es = round(es / step) * step;
        if any(en < el_grid(1) - 1e-9 | en > el_grid(end) + 1e-9 | es < el_grid(1) - 1e-9 | es > el_grid(end) + 1e-9)
            error("emc:limits", "Takeoff angles outside the table grid (%g to %g deg).", el_grid(1), el_grid(end));
        end
        key = compose("%.4f|%.4f", en, es);
        [uk, ~, j] = unique(key);
        vals = zeros(numel(uk), numel(types));
        need = ~isKey(cache, cellstr(uk));
        if any(need)
            qi = find(need);
            [~, first] = ismember(uk(qi), key);
            for k2 = 1:numel(types)
                R = mag_pair_cdf_rev1(Tn, Ts{k2}, en(first), es(first), struct("pct", pct));
                v = R.pct{:, 3} - g_nx;      % first percentile column; the ship table is relative to its peak
                for q = 1:numel(qi)
                    if k2 == 1, cache(char(uk(qi(q)))) = zeros(1, numel(types)); end
                    x = cache(char(uk(qi(q)))); x(k2) = v(q); cache(char(uk(qi(q)))) = x;
                end
            end
        end
        for q = 1:numel(uk), vals(q, :) = cache(char(uk(q))); end
        out = vals(j, :);
    end
end
