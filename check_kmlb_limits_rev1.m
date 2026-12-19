%CHECK_KMLB_LIMITS_REV1 End-to-end check of methods A, C and D on one site.
%   Runs emc_nexrad_limits_rev1 for the NEXRAD at Melbourne, Florida (NCEI
%   KMLB) on every thinned cell (method "full"), with pruning only ("A"),
%   and with pruning, lane spacing and refinement ("ACD"), for the ship I/N
%   cases -6 dB and 30 dB, and writes outputs/thinning/checks/ (limits,
%   info, and check_kmlb_rev1.log with "A = full" and "ACD = full").
%   Needs matlab_itm and mutual_antenna_gain on the path (itm_dir, mag_dir)
%   and terrain tiles (terrain_dir; empty uses matlab_itm's default).
if ~exist("itm_dir", "var"), itm_dir = fullfile("..", "matlab_itm"); end
if ~exist("mag_dir", "var"), mag_dir = fullfile("..", "mutual_antenna_gain"); end
if ~exist("terrain_dir", "var"), terrain_dir = ""; end
root = fileparts(mfilename("fullpath"));
addpath(root, itm_dir, mag_dir);
cdir = fullfile(root, "outputs", "thinning", "checks");
if ~isfolder(cdir), mkdir(cdir); end
S = read_nexrad_sites_rev1(fullfile(root, "data", "nexrad", "nexrad-stations_20261219.txt"));
K = readtable(fullfile(root, "outputs", "thinning", "thinned_cells_nexrad_700km_rev1.csv"), TextType="string");
K.cell_id = int64(K.cell_id);
fid = fopen(fullfile(cdir, "check_kmlb_rev1.log"), "w");
c_fid = onCleanup(@() fclose(fid));
site = S(S.site_id == "KMLB", ["site_id", "lat", "lon"]);
Ks = K(K.site_id == "KMLB", :);
for c = [-6 30]
    Lq = emc_lreq_fixed_ship_rev1((2800:3100)', 3050, ship_in_db=c);
    R = struct();
    for meth = ["full", "A", "ACD"]
        t0 = tic;
        [Lim, ~, I] = emc_nexrad_limits_rev1(site, Ks, lreq=Lq, method=meth, terrain_dir=terrain_dir);
        el = toc(t0);
        Lim.ship_in_db(:) = c; I.ship_in_db(:) = c;
        writetable(Lim, fullfile(cdir, "check_kmlb_limits_" + meth + "_in" + c + "_rev1.csv"));
        writetable(I, fullfile(cdir, "check_kmlb_info_" + meth + "_in" + c + "_rev1.csv"));
        R.(meth) = Lim;
        fprintf(fid, "ship I/N %g dB, %s: %d thinned, %d after A, %d coarse, %d computed, %.0f s, min L-FSL %.2f dB\n", ...
            c, meth, I.n_thinned, I.n_after_a, I.n_coarse, I.n_computed, el, I.min_loss_minus_fsl_db);
    end
    k = ["reliability_pct", "forbid_lo_mhz", "forbid_hi_mhz"];
    fprintf(fid, "ship I/N %g dB: A = full %d, ACD = full %d\n", c, ...
        isequal(sortrows(R.A(:, k)), sortrows(R.full(:, k))), isequal(sortrows(R.ACD(:, k)), sortrows(R.full(:, k))));
end
