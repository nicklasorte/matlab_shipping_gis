"""Required loss after FDR against NEXRAD frequency with every ship mode on one
frequency; Python twin of emc_lreq_fixed_ship_rev1.m (same rows, to 0.01 dB).

Usage: python3 python/emc_lreq_fixed_ship.py <f_ship_mhz> <out_csv> [f_lo f_hi f_step]
(default NEXRAD frequencies 2800:1:3100 MHz).
"""
import copy
import csv
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import emc_fdr as fdr  # noqa: E402
import emc_link_budget as lb  # noqa: E402

SPAN = 600.0


def lreq_fixed_ship(f_nx, f_ship, nexrad_in="pulsed", ship_in=None):
    P, modes = lb.load()
    nx = P["nexrad"]
    for m in modes:
        lo, hi, st = float(m["f_lo_mhz"]), float(m["f_hi_mhz"]), float(m["f_step_mhz"])
        ok = lo - 1e-9 <= f_ship <= hi + 1e-9 and (st <= 0 or abs((f_ship - lo + 1e-9) % st) < 1e-6)
        if not ok:
            raise ValueError(f"ship mode {m['system']} {m['mode']} can't tune to {f_ship} MHz")
    bpf = [nx["bpf_f1_mhz"], nx["bpf_f2_mhz"], nx["bpf_f3_mhz"], nx["bpf_f4_mhz"]]
    f = np.arange(-SPAN, SPAN + fdr.STEP / 2, fdr.STEP)
    df = np.abs(np.asarray(f_nx, float) - f_ship)
    df_u = np.unique(df)
    ofr = []
    for tau in (nx["pulse_short_us"], nx["pulse_long_us"]):
        Hn = fdr.sel_nexrad(f, tau, bpf)
        Pn = fdr.emission(f, tau, nx["rise_us"])
        for m in modes:
            chirp = m["tx_bw_mhz"] if m["otr_k"] == 10 else 0.0
            rise = P["magnetron"]["rise_us"] if m["system"] == "magnetron" else 0.0
            Pm = fdr.emission(f, m["pulse_us"], rise, chirp)
            Hs = fdr.sel_ship(f, m["if_mhz"], P["ship"]["if_floor_db"], P["ship"]["if_poles"])
            ofr.append(fdr.ofr(df_u, Pm, Hn, f.size))
            ofr.append(fdr.ofr(df_u, Pn, Hs, f.size))
    rows = []
    for i, fn in enumerate(f_nx):
        Pi = copy.deepcopy(P)
        g = nx["gain_dbi"] + 20 * np.log10(fn / P["analysis"]["f_mhz"])
        Pi["nexrad"]["gain_dbi"] = g
        q = int(np.where(df_u == df[i])[0][0])
        for k, (d, s, it, v, lreq) in enumerate(lb.required_loss(Pi, modes, nexrad_in, ship_in)):
            rows.append([fn, f_ship, df[i], d, s, it, v, g, lreq - ofr[k][q]])
    return rows


def lreq_fixed_ship_rev2(f_nx, f_ship, nexrad_in="pulsed", ship_in=None, ship_params=None,
                         modes_csv="radar_modes_rev1.csv"):
    """Twin of emc_lreq_fixed_ship_rev2.m: ship to NEXRAD rows use the NEXRAD gain at the ship
    frequency; ship_params overrides P["ship"] values (if_poles, if_floor_db, solid_state_rise_us). modes_csv names
    the ship mode table; a mode with a tx_b20_mhz value uses its published bandwidths."""
    P, modes = lb.load(modes_csv)
    P = copy.deepcopy(P)
    P["ship"].update(ship_params or {})
    nx = P["nexrad"]
    ss_rise = P["ship"].get("solid_state_rise_us", 0.0)
    for m in modes:
        lo, hi, st = float(m["f_lo_mhz"]), float(m["f_hi_mhz"]), float(m["f_step_mhz"])
        if not (lo - 1e-9 <= f_ship <= hi + 1e-9 and (st <= 0 or abs((f_ship - lo + 1e-9) % st) < 1e-6)):
            raise ValueError(f"ship mode {m['system']} {m['mode']} can't tune to {f_ship} MHz")
    bpf = [nx["bpf_f1_mhz"], nx["bpf_f2_mhz"], nx["bpf_f3_mhz"], nx["bpf_f4_mhz"]]
    f = np.arange(-SPAN, SPAN + fdr.STEP / 2, fdr.STEP)
    df = np.abs(np.asarray(f_nx, float) - f_ship)
    df_u, q = np.unique(df, return_inverse=True)
    ofr = []
    for tau in (nx["pulse_short_us"], nx["pulse_long_us"]):
        Hn, Pn = fdr.sel_nexrad(f, tau, bpf), fdr.emission(f, tau, nx["rise_us"])
        for m in modes:
            chirp = m["tx_bw_mhz"] if m["otr_k"] == 10 else 0.0
            rise = P["magnetron"]["rise_us"] if m["system"] == "magnetron" else ss_rise
            Hs = fdr.sel_ship(f, m["if_mhz"], P["ship"]["if_floor_db"], P["ship"]["if_poles"])
            b20 = m.get("tx_b20_mhz") or ""
            Pm = fdr.emission_bw(f, m["tx_bw_mhz"], float(b20)) if b20 else fdr.emission(f, m["pulse_us"], rise, chirp)
            ofr.append(fdr.ofr(df_u, Pm, Hn, f.size))
            ofr.append(fdr.ofr(df_u, Pn, Hs, f.size))

    def at(freq):
        Pi = copy.deepcopy(P)
        Pi["nexrad"]["gain_dbi"] = g = nx["gain_dbi"] + 20 * np.log10(freq / P["analysis"]["f_mhz"])
        return g, lb.required_loss(Pi, modes, nexrad_in, ship_in)
    gs, Rs = at(f_ship)
    rows = []
    for i, fn in enumerate(f_nx):
        gf, Rf = at(fn)
        for k, fwd in enumerate(Rf):
            g, r = (gs, Rs[k]) if fwd[0] == "ship to NEXRAD" else (gf, fwd)
            rows.append([fn, f_ship, df[i], *r[:4], g, r[4] - ofr[k][q[i]]])
    return rows


def main():
    f_ship = float(sys.argv[1])
    f_nx = np.arange(2800, 3101, 1.0) if len(sys.argv) < 6 else np.arange(float(sys.argv[3]), float(sys.argv[4]) + 1e-9, float(sys.argv[5]))
    rows = lreq_fixed_ship(f_nx, f_ship)
    with open(sys.argv[2], "w", newline="") as fh:
        w = csv.writer(fh)
        w.writerow(["f_nexrad_mhz", "f_ship_mhz", "df_mhz", "direction", "system", "interferer", "victim",
                    "nexrad_gain_dbi", "l_req_db"])
        for r in rows:
            w.writerow([f"{r[0]:g}", f"{r[1]:g}", f"{r[2]:g}"] + r[3:7] + [f"{r[7]:.6f}", f"{r[8]:.6f}"])
    print(f"{len(rows)} rows -> {sys.argv[2]}")


if __name__ == "__main__":
    main()
