function p = emc_emission_bw_rev1(f_mhz, b3_mhz, b20_mhz, slope_db_dec)
%EMC_EMISSION_BW_REV1 Relative radar emission spectrum from published bandwidths (peak 1).
%   p = EMC_EMISSION_BW_REV1(f_mhz, b3_mhz, b20_mhz) for offsets f_mhz from
%   the carrier: 0 dB out to b3/2, linear in dB to 20 dB down at b20/2, then
%   slope_db_dec dB per decade (default 30, the out-of-band roll-off of Rec.
%   ITU-R SM.1541-6 Annex 8). No floor. Use it when a source lists both
%   bandwidths; emc_emission_rev1 builds the spectrum from pulse width and
%   rise time instead.
%   Python twin: emission_bw in python/emc_fdr.py.
%   Built-ins: interp1 between the two breakpoints.
arguments
    f_mhz double
    b3_mhz (1, 1) double {mustBePositive}
    b20_mhz (1, 1) double {mustBePositive}
    slope_db_dec (1, 1) double {mustBePositive} = 30
end
if b20_mhz <= b3_mhz
    error("emc:bandwidth", "The 20 dB bandwidth (%g MHz) must exceed the 3 dB bandwidth (%g MHz).", b20_mhz, b3_mhz);
end
af = abs(f_mhz);
q = interp1([0 b3_mhz/2 b20_mhz/2], [0 0 20], af, "linear", 20);
out = af > b20_mhz/2;
q(out) = 20 + slope_db_dec*log10(2*af(out)/b20_mhz);
p = 10.^(-q/10);
end
