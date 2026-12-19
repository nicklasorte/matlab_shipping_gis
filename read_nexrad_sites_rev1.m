function T = read_nexrad_sites_rev1(stations_txt)
%READ_NEXRAD_SITES_REV1 NEXRAD sites from NOAA NCEI's public station list.
%   T = READ_NEXRAD_SITES_REV1(stations_txt) reads the fixed-width NCEI
%   list (https://www.ncei.noaa.gov/access/homr/file/nexrad-stations.txt;
%   copy in data/nexrad/) and returns the NEXRAD sites (not TDWR) in the
%   United States and its possessions: site_id (ICAO), name, st, country,
%   lat, lon, ground_elev_m.
%
%   Python twin: python/nexrad_sites.py (same rows).
%   Built-ins considered: readtable with FixedWidthImportOptions needs the
%   widths, which this reads from the header's dash line.
arguments
    stations_txt (1,1) string {mustBeFile}
end
L = splitlines(string(fileread(stations_txt)));
L = strip(L, "right", char(13));
dash = char(L(2));
[s, e] = regexp(dash, "-+");
names = ["ncdcid", "icao", "wban", "name", "country", "st", "county", "lat", "lon", "elev_ft", "utc", "stntype"];
if numel(s) ~= numel(names)
    error("shipzone:nexrad:format", "Expected %d columns in %s, found %d.", numel(names), stations_txt, numel(s));
end
L = L(3:end); L = L(strlength(strtrim(L)) > 0);
C = strings(numel(L), numel(names));
for k = 1:numel(names)
    for i = 1:numel(L)
        li = char(L(i));
        C(i, k) = strtrim(string(li(min(s(k), end+1):min(e(k), end))));
    end
end
keep = contains(C(:, 12), "NEXRAD") & ismember(C(:, 5), ["UNITED STATES", "GUAM", "PUERTO RICO"]);
C = C(keep, :);
T = table(C(:, 2), C(:, 4), C(:, 6), C(:, 5), str2double(C(:, 8)), str2double(C(:, 9)), ...
    round(str2double(C(:, 10)) * 0.3048, 1), ...
    VariableNames=["site_id", "name", "st", "country", "lat", "lon", "ground_elev_m"]);
if any(isnan(T.lat) | isnan(T.lon))
    error("shipzone:nexrad:coords", "Sites without coordinates: %s.", strjoin(T.site_id(isnan(T.lat) | isnan(T.lon)), ", "));
end
T = sortrows(T, "site_id");
end
