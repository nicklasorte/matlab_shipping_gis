function L = free_space_loss_db_rev1(d_km, f_mhz)
%FREE_SPACE_LOSS_DB_REV1 Free-space basic transmission loss (dB).
%   L = FREE_SPACE_LOSS_DB_REV1(d_km, f_mhz) = 32.4478 + 20 log10(d_km) +
%   20 log10(f_mhz) (Rec. ITU-R P.525). Inputs expand implicitly.
%   Built-ins considered: fspl (Phased Array System Toolbox) takes meters
%   and wavelength and returns 0 dB below one wavelength, so the formula is
%   written out.
arguments
    d_km double {mustBePositive}
    f_mhz double {mustBePositive}
end
L = 32.4478 + 20 * log10(d_km) + 20 * log10(f_mhz);
end
