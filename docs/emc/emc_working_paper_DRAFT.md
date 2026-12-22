# 2.7 GHz study: NEXRAD and shipborne S-band radar EMC analysis

Nov 22, 2026 · @Nick LaSorte

**DRAFT//PRE-DECISIONAL**

**Correction pending, December 22, 2026.** Every ship-to-NEXRAD distance for the solid-state radar in this paper uses inputs that are probably wrong. The paper uses a 170 kW peak power, as Table 1 of Rec. ITU-R M.1460-2 prints it for Radar No. 3B; page 20 of the same Recommendation describes that radar as 200 W peak, 170 W minimum. The paper also uses a 3 MHz transmit bandwidth, which belongs to Radar No. 3C; Table 1 gives No. 3B 15 MHz (short range) and 20 MHz (long range). Together they overstate the co-channel required loss of the longest pulse into NEXRAD by 37.5 dB. The corrected modes are in `data/emc/radar_modes_rev2.csv`; the distances here haven't been rerun. NEXRAD into the ship radar and the magnetron results don't use these values.

## 1. Purpose and scope

This paper finds how far a NEXRAD weather radar (WSR-88D) and a shipborne S-band radar must be apart before neither interferes with the other, on the same frequency and at frequency offsets. It is a companion to the large-ship routes and zones working paper, which shows where these ships operate.

The analysis runs both directions: NEXRAD into the ship radar, and the ship radar into NEXRAD. For each direction it computes the path loss each pair needs, then finds the distance at which ITM area mode gives that loss. It reports distances at several time percentiles, with the antenna coupling as a statistic of both radars' scanning, and for frequency offsets from 0 MHz (co-channel) up to the point where no separation is needed.

**Assumption: NEXRAD tunes 3020-3080 MHz.** NEXRAD's published tuning range is 2700-3000 MHz, and shipborne navigation radars in ITU-R M.1460 tune 3020-3080 MHz. This paper assumes NEXRAD can tune anywhere in 3020-3080 MHz, so the two radars can be co-channel. The analysis uses 3050 MHz as the base frequency and 3020 and 3080 MHz as the band edges. Only ITM area mode is used. All inputs are public; the analysis is done in MATLAB.

Section 6.4 drops this assumption and sweeps NEXRAD's frequency from 2800 to 3100 MHz, with each ship radar tuned as close to NEXRAD as its published range allows.

## 2. NEXRAD (WSR-88D) characteristics

NEXRAD is a 750 kW klystron radar with a 45.5 dBi pencil beam and a receiver about 636 kHz wide. The NOAA Radar Operations Center (ROC) publishes its specifications; Radar 1 in ITU-R M.1849-3 is the same system, and the two agree within 0.5 dB where both give a value. The analysis uses the ROC values and keeps the M.1849 values as a check.

| Parameter | ROC value | ITU-R M.1849-3, Radar 1 |
| --- | --- | --- |
| Tuning range | 2700-3000 MHz | 2700-3000 MHz |
| Peak power | 650-750 kW at the transmitter port | 500 kW into the antenna |
| Transmitter-to-antenna loss | 1.5-2.5 dB (10-35 m tower) | Not given |
| Pulse width | 1.52-1.62 µs (short); 4.61-4.81 µs (long) | 1.6 µs; 4.7 µs |
| Pulse repetition frequency | 318-1,304 Hz (short); 318-452 Hz (long) | Same |
| Emission bandwidth | 40 dBc at ±7.26 MHz; 80 dBc at ±62 MHz, or ±19.6 MHz with the spectral filter (short pulse) | 0.6 MHz at -3 dB; 4.6 MHz at -20 dB |
| Antenna | 8.53 m parabolic dish, dual polarization | Parabolic reflector, pencil beam |
| Main-beam gain | 45.5 dB at 2850 MHz, with radome loss | 45.0 dBi |
| Beamwidth | 0.925° | 0.92° |
| Sidelobes | 29 dBc beyond the main beam; 40 dBc beyond 10° | 20 dB |
| Antenna height | 10-35 m above ground | 2.5-30 m |
| Scan | 360° at 5-30 °/s; elevation 0.5-19.5° (0.2° at one coastal site) | 360°; 0.5-20° in fixed steps |
| Receiver bandwidth | 636 kHz matched filter (short pulse); 212 kHz (long pulse) | 0.714 MHz IF at -3 dB |
| Noise figure | 2.6 dB | 2.7 dB |
| Minimum discernible signal | Below -112 dBm (short pulse); below -116 dBm (long pulse) | -112 dBm |
| Front-end filter rejection | 0.5 dB at ±0.35 MHz; 3 dB at ±10 MHz; 30 dB at ±25 MHz; 60 dB at ±100 MHz | RF bandwidth 18 MHz at -3 dB |
| Protection criterion | Stricter than -6 dB (see note) | I/N = -10 dB, aggregate |

The noise power follows from kTBF: -174 dBm/Hz + 10 log10(636 kHz) + 2.6 dB = -113.4 dBm for the short pulse, and -118.1 dBm for the long pulse. The ROC sheet states an interference-to-noise ratio stricter than -6 dB; following this project's convention, the paper quotes values below -6 dB only from ITU-R documents, so it uses the M.1849-3 levels in Section 4.

The ROC gain is at 2850 MHz. For a dish of fixed size, gain rises with 20 log10(f), so at the assumed 3050 MHz it is 0.6 dB higher (46.1 dB); the analysis uses the scaled value and carries 45.5 dB as a check. The front-end filter matters for the ship-to-NEXRAD direction: it passes a ship radar 10 MHz away with 3 dB of loss, so most of the rejection must come from the 636 kHz matched filter and from the ship radar's own spectrum.

## 3. Shipborne S-band radar characteristics

The representative ship radar is the IMO-category magnetron radar in ITU-R M.1460-2, Table 4: 30-75 kW peak, a 26-28 dBi fan beam, and a receiver 2.5-28 MHz wide. Table 3 of the same Recommendation counts more than 300,000 IMO and fishing radars worldwide at 75 kW. The analysis also carries the solid-state Radar No. 3B from Table 1, which the Recommendation says meets the IMO requirements and IEC 62388, because solid-state radars transmit longer, compressed pulses with a narrower spectrum.

| Parameter | IMO category (M.1460-2, Table 4), minimum-maximum | Solid-state Radar No. 3B (M.1460-2, Table 1) |
| --- | --- | --- |
| Frequency | 3020-3080 MHz | 2900-3100 MHz overall; 8 channels of 20 MHz from 2920 to 3080 MHz |
| Output device | Magnetron | Solid state |
| Peak power | 30-75 kW | 170 kW; can be reduced to 0.033 kW |
| Pulse width | 0.05-1.2 µs | 0.1, 5, and 33 µs |
| Pulse repetition frequency | 375-4,000 Hz | Not given as a frequency |
| Maximum duty cycle | 7.5 × 10^-4 | Not given |
| Rise and fall time | 0.015 and 0.067 µs | Not given |
| Emission bandwidth | 8 MHz at -3 dB and 43 MHz at -20 dB (shortest pulse) | 15 or 3 MHz at -3 dB; 18-22 MHz at -20 dB |
| Pulse compression | None | Up to 400 |
| Antenna | Slotted waveguide array, fan beam, horizontal polarization | Not given |
| Gain | 26-28 dBi | 27.5 dBi |
| Beamwidth | 1.0-4.0° horizontal; 24-30° vertical | 2° azimuth; 26.5° elevation |
| Sidelobes | 23-28 dB within ±10°; 31-32 dB outside | At least 28 dB |
| Rotation | 20-60 rpm | 5 or 2.5 s per scan |
| Antenna height | 10-50 m above the sea | Not given |
| IF bandwidth | 6-28 MHz (short pulse); 2.5-6 MHz (medium and long pulse) | 15, 0.3, and 0.045 MHz |
| Noise figure | 3-8.5 dB | Not given |
| Minimum discernible signal | -126 dBm | Not given |
| Protection criterion | I/N = -6 dB | I/N = -6 dB |

M.1460-2 recommends I/N = -6 dB for these radars, even with several interferers. Its Annex 3 adds that tested ship radars withstood low-duty-cycle pulsed interference at high I/N, because their scan-to-scan and pulse-to-pulse correlators remove asynchronous pulses (ITU-R M.1372). NEXRAD's pulses are low duty cycle (0.21% at most), so the analysis also reports the distance at the pulsed tolerance the trials measured, as a sensitivity case.

The Recommendation's trials didn't include pleasure-craft radars, which lack that processing; this analysis doesn't model them.

## 4. Protection levels for pulsed interference

Both radars send short pulses with low duty cycles, so each tolerates the other's pulses better than noise-like interference. By the method in ITU-R M.1849-3, NEXRAD tolerates a magnetron ship radar's pulses at a peak I/N of +7 to +20 dB, and a solid-state ship radar's longer pulses at -6 to 0 dB. Ship radars tested for ITU-R M.1460-2 showed no effect from 1-2 µs pulses at 0.1% and 1% duty cycle up to +30 to +40 dB peak I/N. Every I/N in this section is the peak interference power in the victim's receiver bandwidth over its noise power, for one interferer.

### 4.1 NEXRAD as the victim

M.1849-3 (Section 8.4.2) sets the pulsed-interference level so that it degrades the radar's averaged estimates as much as constant interference at -10 dB does:

```latex
I/N_{pulse} = I/N_{constant} - 10\log_{10}(f_c), \qquad f_c = PRF_i\,(\tau_i + \tau_g)
```

Here f\_c is the fraction of NEXRAD range gates an interfering pulse lands in (ITU-R RS.1280, Section 3.2, for pulse rates that aren't integer multiples), PRF\_i and τ\_i are the interferer's pulse rate and width, and τ\_g is NEXRAD's gate width, taken as its pulse width. When the interfering pulse is much longer than the gate, f\_c is close to the interferer's duty cycle.

| Interferer (M.1460-2) | Pulse width | Pulse rate | Duty cycle | Peak I/N, NEXRAD short pulse (1.57 µs gate) | Peak I/N, NEXRAD long pulse (4.71 µs gate) |
| --- | --- | --- | --- | --- | --- |
| Magnetron, shortest pulse (Table 4) | 0.05 µs | 4,000 Hz | 0.02% | +11.9 dB | +7.2 dB |
| Magnetron, longest pulse (Table 4) | 1.2 µs | 375 Hz | 0.045% | +19.8 dB | +16.5 dB |
| Solid-state No. 3B, short (Table 1) | 0.1 µs | 83,333 Hz | 0.83% | -1.4 dB | -6.0 dB |
| Solid-state No. 3B, medium (Table 1) | 5 µs | 15,625 Hz | 7.8% | -0.1 dB | -1.8 dB |
| Solid-state No. 3B, long (Table 1) | 33 µs | 2,740 Hz | 9.0% | +0.2 dB | -0.1 dB |

The solid-state rows treat its pulses as unmodulated. They are frequency-modulated over 3-15 MHz, so each pulse spends only part of its length in NEXRAD's 636 kHz filter, and the true f\_c is smaller and the tolerable I/N higher. The rows here are the stricter case. Data: `outputs/emc/pulsed_in_criteria_rev1.csv` (Python and MATLAB agree to 0.05 dB).

Tests support the method's direction but not its exact values. In Report ITU-R M.2136, Annex 2, a C-band weather radar with -113.8 dBm noise first showed 0.6-1 µs pulses at 200 Hz to 3 kHz at -92.8 to -93.8 dBm, an I/N of about +20 dB, and 20 µs pulses at -103.8 to -107 dBm, about +7 to +10 dB. The report notes these differ from the formula, likely because that radar's pulse rate varies. Annex 1 of the same report tested a 750 kW, 630 kHz S-band radar of the NEXRAD class with noise-like signals only, which supports -10 dB for that kind of interference. M.1849-3 itself calls the formula not fully validated.

The formula ignores antenna scanning: a ship's fan beam sweeps past NEXRAD for a few milliseconds each rotation. This analysis treats the scanning of both antennas as a statistic instead (Section 6.3).

### 4.2 The ship radar as the victim

NEXRAD's duty cycle is 0.05-0.21% (1.57 µs pulses at 318-1,304 Hz; 4.71 µs at 318-452 Hz), and its pulses are longer than a ship receiver's 2.5-28 MHz filter needs, so they arrive unstretched. That sits inside the range M.1460-2 Annex 3 tested: 1 and 2 µs pulses at 0.1% and 1% duty cycle had no effect on Radar B up to +40 dB and on Radar C up to +30 dB (Table 10; the text gives 40 dB for Radar C). Those were the highest levels tested, so the true tolerance may be higher.

The tolerance comes from the scan-to-scan and pulse-to-pulse correlators in ITU-R M.1372, which drop pulses that don't repeat in step with the radar's own. M.1460-2 still recommends -6 dB as the protection level, and says radars without that processing, such as pleasure-craft radars, may need more protection. Report ITU-R M.2414 found the same pattern in an air traffic control radar: interference at 0.2-0.3% duty cycle had no effect up to +40 dB (from the radar\_in candidate criterion).

### 4.3 Proposed levels for this analysis

These are proposals for Nick's decision:

| Victim | Base case | Sensitivity cases |
| --- | --- | --- |
| NEXRAD | M.1849-3 pulsed level for each interferer mode: +7.2 dB for a magnetron, -6.0 dB for a solid-state radar (the lowest row of each type) | -10 dB (constant-interference level); the highest row of each type (+19.8 dB; +0.2 dB) |
| Ship radar | -6 dB (M.1460-2 recommends 3) | +30 dB (lowest no-effect level measured for pulsed interference) |

No level used is stricter than -6 dB except -10 dB, which comes from ITU-R M.1849-3.

### 4.4 Simulation check

A Monte Carlo simulation of each radar's processing supports the NEXRAD levels and finds no loss of detection in the ship radars. The simulation is `radar_to_radar_sim_rev2` from the radar\_in repository (code at commit 6694e30, results at 509f7a4). It sends asynchronous pulses through the victim's IF and matched filters, then scores NEXRAD's reflectivity and velocity estimates (16 pulses each) or a ship radar's detections, with median-of-3 pulse rejection standing in for the ship's correlators. Coupling is main beam to main beam for the whole dwell. Each case runs 50 trials at peak I/N from -20 to +70 dB in 5 dB steps.

**Reference checks.** Before the new cases, the simulation and the formula were run against published measurements:

- **Weather radar.** Against the five unmodulated pulse trains measured in M.2136 Annex 2, the M.1849-3 formula is off by -10.5 to +3.6 dB (RMS error 5.8 dB). The simulation, scored as 1% of range cells with a reflectivity error over 1 dB, is 3 to 18 dB below the measurements in every case (RMS error 11.4 dB), so it is a conservative bound. Scored at 10% of cells, it doesn't reach the criterion in two of the five cases.
- **Ship radar.** For M.1460-2 Radars B and C hit by 1 and 2 µs pulses at 0.1% and 1% duty cycle, the simulation shows no drop in detection up to +70 dB, which agrees with the trials' no-effect result to +30 and +40 dB. At 1% duty cycle it shows false alarms rising tenfold from +9 to +33 dB, an effect the trials didn't score.

**Ship radars into NEXRAD.** Peak I/N at which NEXRAD's estimates degrade, over all modes of each interferer type:

| Interferer | NEXRAD pulse | M.1849-3 formula | Simulation, 10% of cells | Simulation, 1% of cells |
| --- | --- | --- | --- | --- |
| Magnetron, 13 modes (Tables 4-7) | Short | +11.8 to +19.9 dB | +13.7 dB to above +70 dB | +1.8 to +13.3 dB |
| Magnetron, 13 modes (Tables 4-7) | Long | +7.2 to +16.6 dB | +7.5 to +51.0 dB | +0.4 to +8.1 dB |
| Solid-state No. 3B, unmodulated | Short | -1.5 to +0.2 dB | -1.4 to +0.5 dB | ≤ -6 dB |
| Solid-state No. 3B, unmodulated | Long | -6.0 to -0.1 dB | -4.7 to +1.2 dB | ≤ -6 to -4.9 dB |
| Solid-state No. 3B, 15 MHz FM | Short | -0.1 to +0.2 dB | +5.9 to +16.6 dB | -3.8 to +2.6 dB |
| Solid-state No. 3B, 15 MHz FM | Long | -1.8 to -0.1 dB | +1.9 to +9.5 dB | -4.6 to +1.0 dB |

Simulated values below -6 dB are shown as "≤ -6 dB", following this project's convention for values not from ITU-R documents.

- At the degradation level M.1849-3 assumes (10% of cells), the simulation is never stricter than the formula for magnetrons: it is 0.3 to 34 dB higher, with a median of 8.9 dB. In the case that sets the base level, the shortest magnetron pulse into NEXRAD's long pulse, the two agree: +7.5 dB simulated against +7.2 dB.
- Scored at 1% of cells, the simulation sits 6.6 to 10.3 dB below the formula in every magnetron case. Given the reference check, the paper treats that as a lower bound, not an estimate.
- For the solid-state radar, the simulation is within 1.5 dB of the formula when the pulses are unmodulated. A 15 MHz frequency sweep raises the tolerable level by 2 to 16 dB, so the unmodulated rows are the strict case.

**NEXRAD into ship radars.** Across the 11 ship radar modes of M.1460-2 Tables 5-7 and NEXRAD's short and long pulses, the simulation shows no loss of detection up to +70 dB. False alarms rose tenfold in only one case: Radar A's 1.2 µs mode, with 7 pulses per dwell, at +13.7 dB.

The simulation supports the base levels in Section 4.3. Data: `results/nexrad_ship_*_rev1.csv` in radar\_in, copied to `outputs/emc/radar_in_sim/` in matlab\_shipping\_gis.

## 5. Method

The separation distance is the distance at which the ITM area-mode loss equals the loss the pair needs. For each direction, frequency offset, and coupling case, the needed loss is:

```latex
L_{req}(\Delta f) = P_t - L_t + G_t + G_r - L_r - FDR(\Delta f) - \left(N + I/N\right)
```

Here P\_t is peak transmitter power (dBm), L\_t and L\_r are transmit and receive line losses (dB), G\_t and G\_r are the antenna gains toward each other (dBi), FDR is the frequency-dependent rejection (dB), N is the victim's noise power (dBm), and I/N is its protection criterion (dB). The analysis solves ITM area loss L(d, p) = L\_req for the distance d at time percentage p.

1. **Frequency-dependent rejection.** FDR follows ITU-R SM.337: the interferer's emission spectrum, weighted by the victim's selectivity, integrated over frequency. Emission spectra come from pulse width and rise time (the NTIA Manual radar emission envelope), checked against the published -3, -20, and -40 dB points. Selectivity comes from the published IF bandwidths and NEXRAD's filter points. FDR at 0 MHz includes on-tune rejection, which is large when a wide magnetron pulse meets NEXRAD's 636 kHz filter.
2. **Antenna coupling.** A statistic, not main beam to main beam (November 23). G\_t + G\_r is the mutual antenna gain of the two scanning antennas at their takeoff angles: NEXRAD's ROC pattern specification scanning its 216 VCP modes, and the ship's fan beam rotating (Rec. ITU-R M.2069-0, Annex 1). Its distribution is combined with ITM's time variability, so each distance is the separation beyond which interference occurs no more than a given share of the time (Section 6.3). The peak gains (NEXRAD 46.1 dB at 3050 MHz; the ship radar 26-28 dBi, 27.5 dBi for No. 3B) set the required loss before the statistic.
3. **Propagation.** ITM v1.4 area mode from `matlab_itm` (`itm_area_rev1`), which matches the NTIA C++ code to within 4 × 10^-13 dB. Base settings: 3050 MHz (3020 and 3080 MHz as checks); NEXRAD 10-35 m and ship 10-50 m antenna heights; terrain irregularity 0 m (sea path); sea-water ground; maritime temperate over sea climate; horizontal polarization; 50% confidence. ITM's time variability from 0.001% to 99.999% of the time enters the combined statistic, because short-term ducting over water sets the long distances.
4. **Distance.** The largest distance at which interference occurs more than 10%, 1%, or 0.1% of the time, on a 1-2,000 km grid, ITM's valid range. Above 2,000 km, the paper reports "beyond 2,000 km".
5. **Frequency sweep.** Repeat from 0 MHz to the offset at which the needed separation falls to the 1 km minimum, for both directions.

Sensitivity cases vary one input at a time: the protection levels in Section 4.3; the parameter ranges in Sections 2 and 3; and coastal land paths with terrain irregularity of 30 and 90 m.

## 6. Results

With both radars scanning and ITM's time variability combined, co-channel interference stays at or below 1% of the time beyond 224 to 608 km, depending on the direction and the ship radar, at each victim's base protection level (Section 6.1). NEXRAD interfering with the ship radar sets the longest distances: 480 km for a magnetron radar and 608 km for the solid-state radar, or 641 km and 772 km for 0.1% of the time. Frequency offset inside 3020-3080 MHz shortens the distances but doesn't remove them (Section 6.2), and the solid-state radar can be co-channel with NEXRAD even below 3000 MHz (Section 6.4). These distances replace main beam to main beam, which assumed both beams aimed at each other all the time and gave 606-1,125 km for 50% of the time.

### 6.1 Co-channel separation

The analysis computes the required loss for every ship radar mode (13 magnetron modes from M.1460-2 Tables 4-7 and the 3 solid-state No. 3B modes) against NEXRAD's short and long pulses, in both directions: 64 pairs. On-tune rejection follows ITU-R SM.337-6, equation 6. The NEXRAD protection levels are the pulsed levels in Section 4.1; the ship radar level is -6 dB. ITM area mode uses the base settings in Section 5 at 3050 MHz, with 30 m antennas on both radars.

Each distance is the separation beyond which the victim's protection level is exceeded no more than 10%, 1%, or 0.1% of the time, with both radars scanning and ITM's time variability combined (Section 6.3). Each row is the largest distance over the mode pairs:

| Direction | Ship radar | Victim protection level | 10% of time | 1% of time | 0.1% of time |
| --- | --- | --- | --- | --- | --- |
| Ship into NEXRAD | Magnetron | Pulsed level (M.1849-3) | 72 km | 224 km | 325 km |
| Ship into NEXRAD | Magnetron | -10 dB | 312 km | 480 km | 641 km |
| Ship into NEXRAD | Solid state | Pulsed level (M.1849-3) | 258 km | 404 km | 545 km |
| Ship into NEXRAD | Solid state | -10 dB | 326 km | 490 km | 643 km |
| NEXRAD into ship | Magnetron | -6 dB | 312 km | 480 km | 641 km |
| NEXRAD into ship | Magnetron | +30 dB | 67 km | 183 km | 279 km |
| NEXRAD into ship | Solid state | -6 dB | 425 km | 608 km | 772 km |
| NEXRAD into ship | Solid state | +30 dB | 76 km | 256 km | 361 km |

At the base levels, the pairs with the largest required loss (both peak gains, before the antenna statistic) set the distances: a 1.2 µs, 375 Hz magnetron pulse into NEXRAD's short pulse (244.0 dB); the No. 3B 5 µs FM pulse into NEXRAD's long pulse (264.3 dB); NEXRAD's short pulse into the IMO radar's 2.5 MHz receiver (273.9 dB); and NEXRAD's long pulse into No. 3B's 0.3 MHz receiver (282.6 dB). Over all modes, the 1% distance is 69-224 km for magnetrons into NEXRAD, 257-404 km for the solid-state radar into NEXRAD, 359-480 km for NEXRAD into magnetron radars, and 416-608 km for NEXRAD into the solid-state radar.

Data: `outputs/emc/stat_separation_sweep_rev1.csv` (rows at 3050 MHz) and `stat_envelope_sweep_rev1.csv`; run log `outputs/rerun_logs_20261123/emc_statistics.log` (code at ba0d518). Required losses: `cochannel_required_loss_rev1.csv`.

The solid-state radar needs more separation than a magnetron in both directions. Into NEXRAD, its 170 kW peak power and 8-9% duty cycle leave NEXRAD only -2 to 0 dB of pulsed tolerance, against +7 to +20 dB for a magnetron. As a victim, its 0.3 MHz receiver has low noise and passes all of NEXRAD's long pulse.

### 6.2 Separation against frequency offset

Frequency separation inside 3020-3080 MHz shortens the distances but doesn't remove them. At 60 MHz, the widest offset in the band, interference stays at or below 1% of the time beyond 45 km for a magnetron into NEXRAD and 157 km for the solid-state radar into NEXRAD, at NEXRAD's pulsed protection level. NEXRAD into a ship radar needs 74-185 km at the ship's -6 dB level, or 44-49 km at +30 dB.

The frequency-dependent rejection follows ITU-R SM.337-6 (equations 3 to 6): FDR = OTR + OFR. The on-tune part is the one in Section 6.1; the off-frequency part is the integral of the interferer's emission spectrum against the victim's selectivity at each offset. Each curve is the largest distance over every mode pair of that radar type.

&#91;image: Two line charts of separation distance for interference no more than 1% of the time against frequency offset from 0 to 150 MHz, with both radars scanning. Left, ship radar into NEXRAD: at NEXRAD's pulsed level, magnetron radars need 224 km co-channel, dropping to 70 km by 10 MHz and 45 km at 60 MHz; the solid-state radar falls from 404 km to 157 km at 60 MHz, then steps down to about 75 km near 70 MHz. Dashed lines for NEXRAD's -10 dB level start at 480 and 490 km. Right, NEXRAD into ship radar at -6 dB: from 480 km (magnetron) and 608 km (solid state) co-channel to 185 km and 74 km at 60 MHz, both levelling off near 70 km at large offsets; at +30 dB, from 183 and 256 km to below 50 km. A dotted line marks 60 MHz, the widest offset inside 3020-3080 MHz.\]

**Figure 1. Separation for interference no more than 1% of the time against frequency offset, both radars scanning, ITM area mode.** Solid lines use each victim's base protection level (NEXRAD's M.1849-3 pulsed level; the ship radar's -6 dB); dashed lines use the other level (NEXRAD -10 dB; the ship radar +30 dB). Source: `outputs/emc/stat_envelope_offset_rev1.csv` (column `d_km_q1`); figure code `plot_emc_offset_rev1.m` (`level="q1"`).

| Direction | Ship radar | Victim protection level | 0 MHz | 10 MHz | 30 MHz | 60 MHz | 60 MHz, 0.1% of time |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Ship into NEXRAD | Magnetron | Pulsed level (M.1849-3) | 224 km | 70 km | 53 km | 45 km | 54 km |
| Ship into NEXRAD | Magnetron | -10 dB | 480 km | 252 km | 72 km | 62 km | 74 km |
| Ship into NEXRAD | Solid state | Pulsed level (M.1849-3) | 404 km | 266 km | 204 km | 157 km | 256 km |
| Ship into NEXRAD | Solid state | -10 dB | 490 km | 332 km | 257 km | 219 km | 312 km |
| NEXRAD into ship | Magnetron | -6 dB | 480 km | 363 km | 264 km | 185 km | 281 km |
| NEXRAD into ship | Magnetron | +30 dB | 183 km | 70 km | 59 km | 49 km | 60 km |
| NEXRAD into ship | Solid state | -6 dB | 608 km | 358 km | 224 km | 74 km | 239 km |
| NEXRAD into ship | Solid state | +30 dB | 256 km | 69 km | 53 km | 44 km | 54 km |

**Table. Separation for interference no more than 1% of the time by frequency offset** (last column: 0.1% of the time). Largest distance over the mode pairs.

Three things shape the curves at large offsets:

- **Solid-state emission skirts.** M.1460-2 gives no rise time for Radar No. 3B, so its frequency-modulated spectrum falls only 20 dB per decade outside its 3 MHz sweep. That keeps the solid-state curves into NEXRAD high; a measured spectrum would likely lower them.
- **Ship receiver floor.** Each ship receiver's selectivity stops at 60 dB, the spurious response rejection in M.1460-2 Table 5. That caps the off-frequency rejection, so beyond about 80 MHz NEXRAD into the ship radar levels off at 66-72 km at the -6 dB level.
- **Radio horizon.** With 30 m antennas, ITM's loss rises steeply near the 45 km horizon. Once the 1% level can no longer be met beyond the horizon, the distance drops to just past it, which makes the steps in Figure 1 (for example, the solid-state radar into NEXRAD near 70 MHz).

Data: `outputs/emc/offset_ofr_rev1.csv` (off-frequency rejection), `offset_separation_rev1.csv` (required loss for every pair and offset), `stat_separation_offset_rev1.csv`, and `stat_envelope_offset_rev1.csv`; run logs `outputs/rerun_logs_20261122/emc_offset.log` (FDR, code at 8109a4e) and `outputs/rerun_logs_20261123/emc_statistics.log` (code at ba0d518).

### 6.3 Antenna coupling as a statistic

Neither radar points its beam at the other for long, so the analysis treats the antenna coupling as a statistic instead of main beam to main beam. The coupling at any instant is the mutual antenna gain, the sum of each antenna's gain toward the other. Its distribution comes from the mutual antenna gain model in nicklasorte/mutual\_antenna\_gain (commit 091b6b0), which follows Rec. ITU-R M.2069-0, Annex 1, in its random mode, where the two antennas point independently:

- **NEXRAD:** the ROC pattern specification (Gaussian main beam, 0.925° beamwidth at 2850 MHz scaled with frequency, sidelobes 29 dB down to 10° and 40 dB down beyond), scanning each of its 216 VCP modes. At each gain the worst mode is taken.
- **Ship radars:** M.1851-2 rectangular-aperture fan beams with the beamwidths and sidelobes of M.1460-2 Table 4 (magnetron: 1.9° by 24°, sidelobes 23 dB down within 10° and 31 dB beyond) and Table 1 (Radar No. 3B: 2° by 26.5°, sidelobes 28 dB down), rotating.
- **Takeoff angles:** on a sea path beyond the radio horizon (45 km for two 30 m antennas), energy leaves each antenna along its horizon ray, 0.15° below horizontal; inside the horizon, along the direct ray. NEXRAD's lowest cut is 0.5°, so even aimed along the path, its gain toward the ship is 6.8 dB below peak at 3050 MHz.

**What mutual antenna gain is.** Each radar's antenna gain toward the other radar changes from moment to moment as the beams scan. The mutual antenna gain (MAG) is the sum of the two gains in dB at the same instant, each taken at its antenna's takeoff angle:

```latex
MAG(t) = G_N(t) + G_S(t)
```

Here G\_N(t) is NEXRAD's gain toward the ship and G\_S(t) is the ship antenna's gain toward NEXRAD, both in dBi. MAG takes the place of G\_t + G\_r in the link budget of Section 5, so the interference reaching the victim rises and falls with it. Main beam to main beam is the special case in which both gains sit at their peaks at the same moment, all the time: 46.1 + 28 = 74.1 dBi for NEXRAD and the IMO magnetron radar.

**One antenna's gain over time.** A mechanically rotating antenna points uniformly in azimuth over each revolution, so the share of time its gain toward the other radar exceeds a value follows from its pattern alone: it is the share of the revolution during which the other radar sits in the part of the pattern above that value. NEXRAD also steps through elevation cuts, so each cut is weighted by how long the VCP dwells there, and at each gain the worst of the 216 modes is kept. Figure 2 (left) shows the result at 3050 MHz beyond the radio horizon:

- **NEXRAD** sits at its far-sidelobe floor (6.1 dBi, 40 dB below peak) most of the time. Its gain toward the ship exceeds 17.1 dBi 1% of the time and 37.4 dBi 0.1% of the time. Its largest value along the horizon ray is 39.3 dBi, 6.8 dB below its 46.1 dBi peak, because its lowest cut points 0.65° above the ray.
- **The magnetron fan beam** sits at its floor (-3.0 dBi, 31 dB below peak) most of the time. Its gain toward NEXRAD exceeds 14.8 dBi 1% of the time and 27.9 dBi 0.1% of the time; its 1.9° beam faces NEXRAD for about 0.5% of each revolution. The solid-state fan beam behaves almost the same (16.0 dBi and 27.5 dBi).

**Combining the two antennas.** In the random mode of Rec. ITU-R M.2069-0, Annex 1, the two antennas point independently of each other. The share of time MAG exceeds a value is then the convolution of the two single-antenna distributions: every pairing of a NEXRAD gain g with a ship gain above m - g, weighted by how often that NEXRAD gain occurs:

```latex
P(MAG > m) = \sum_{g} p_N(g) \, P(G_S > m - g)
```

Here p\_N(g) is the share of time NEXRAD's gain equals g. The mutual\_antenna\_gain code (`gain_dist_table_rev1`, `mag_pair_cdf_rev1`) computes this exactly on a 0.05 dB grid, without Monte Carlo sampling, and rounds every gain up to the next grid point, so each percentile is conservative by at most 0.1 dB. The repository checks the result against a random-mode Monte Carlo run (`validate_mag_lookup_rev1`).

**What the pair sees.** Figure 2 (right) gives the result. The NEXRAD-magnetron coupling exceeds 27.4 dBi 1% of the time, 35.9 dBi 0.1% of the time, and 45.0 dBi 0.01% of the time; its largest value is 67.3 dBi, with both beams aimed along the path. Main beam to main beam assumes 74.1 dBi all the time, 47 dB more than the level exceeded 1% of the time. For NEXRAD and the solid-state radar, the values are 28.0 dBi, 38.3 dBi, and 44.5 dBi, and 66.8 dBi at most. Because the coupling sets how often each level of interference occurs, rather than a fixed level, it can't enter the link budget as a single number of dB; the analysis combines its distribution with ITM's time variability instead.

&#91;image: Two step charts on a logarithmic time axis at 3050 MHz, beyond the radio horizon. Left: the share of time each antenna's gain toward the other radar exceeds a value. NEXRAD stays at its 6.1 dBi floor most of the time, exceeds 17.1 dBi 1% of the time, and reaches at most 39.3 dBi; the magnetron and solid-state fan beams stay at their floors near -3 and -0.5 dBi and exceed about 15-16 dBi 1% of the time, up to their 28 and 27.5 dBi peaks. Right: the mutual antenna gain of each pair, the sum of the two gains, stays near its 3-6 dBi floor most of the time, exceeds about 27-28 dBi 1% of the time and 36-38 dBi 0.1% of the time, and reaches about 61 dBi at 0.001% of the time, far below the 74.1 dBi main beam to main beam sum marked by a dashed line.\]

**Figure 2. Share of time each antenna's gain toward the other radar, and each pair's mutual antenna gain, exceeds a value, at 3050 MHz beyond the radio horizon.** Both antennas at their horizon-ray takeoff angles (-0.15°); NEXRAD the worst of its 216 VCP modes at each gain; ship antennas rotating. Ship gains include the antenna's peak gain (28 dBi magnetron, 27.5 dBi solid state). The dashed line is the main beam to main beam sum. Source: `outputs/emc/mag_components_3050_rev1.csv` (run log `outputs/rerun_logs_20261123/emc_mag_components.log`); code `emc_mag_components_rev1.m` and `plot_emc_mag_rev1.m`.

The mutual antenna gain and the path loss vary independently, so the analysis combines them. At each distance, the share of time with interference is the sum, over the mutual antenna gain distribution, of the share of time that ITM's loss falls below the required loss with that gain (`emc_joint_rev1.m`, with ITM time percentages from 0.001% to 99.999%). Each separation is the largest distance at which that share exceeds 10%, 1%, or 0.1%.

The strongest coupling, both beams aimed along the path in azimuth with NEXRAD at its lowest cut, would need 909 km for 50% of the time for NEXRAD into the magnetron radar (`coupling_envelope_rev1.csv`). It occurs too rarely to set the distance: the coupling comes within 38 dB of that peak only 0.1% of the time, because a 0.9° NEXRAD beam and a 1.9° ship beam seldom point at each other. NEXRAD's lowest cut matters most among the antenna inputs: at a site that scans down to 0.0°, its gain along the horizon ray is only 0.4 dB below peak instead of 6.8 dB (`coupling_sensitivity_rev1.csv`).

Data: `outputs/emc/coupling_levels_rev1.csv` and `coupling_sensitivity_rev1.csv` (coupling at the takeoff angles), `stat_mag_3050_rev1.csv` (mutual antenna gain exceedance curves at 3050 MHz), and `stat_itm_3050_rev1.csv` (ITM time variability at 3050 MHz); code `init_emc_statistics_rev1.m` with `emc_joint_rev1.m`, `emc_antennas_rev1.m`, and `emc_takeoff_angle_rev1.m`; run logs `outputs/rerun_logs_20261123/emc_coupling.log` and `emc_statistics.log`.

### 6.4 Separation against NEXRAD frequency

Below 3000 MHz, the top of NEXRAD's published range, the magnetron ship radars drop out quickly, but the solid-state radar doesn't, because its channels reach down to 2920 MHz. For interference no more than 1% of the time, NEXRAD at 3000 MHz needs 59 km from a magnetron radar interfering with it and 312 km to protect the magnetron radar from it; at 2900 MHz those fall to 38 km and 70 km. The solid-state radar needs 267 km and 359 km at 3000 MHz, and at 2930-2990 MHz, where NEXRAD sits on one of the radar's channel centers, it is co-channel again: 406-407 km into NEXRAD and 611-612 km into the ship radar.

NEXRAD's tuned frequency is swept from 2800 to 3100 MHz in 5 MHz steps. Each ship radar mode sits at the tuning in its published range closest to NEXRAD, so each point is the worst case over ship tuning: the IMO magnetron and Radar A anywhere in 3020-3080 MHz, Radars B and C in 3040-3060 MHz, and the solid-state Radar No. 3B on the nearest of its eight 20 MHz channels from 2920 to 3080 MHz (M.1460-2 Table 1). The frequency offset sets the FDR as in Section 6.2, NEXRAD's gain scales as 20 log10(f), ITM runs at NEXRAD's frequency, and the antenna coupling is the scanning statistic of Section 6.3.

&#91;image: Two line charts of separation distance for interference no more than 1% of the time against NEXRAD tuned frequency from 2800 to 3100 MHz, with both radars scanning and each ship radar at its closest tuning. Left, ship radar into NEXRAD at NEXRAD's pulsed level: magnetron radars need 224 km inside 3020-3080 MHz, 59 km at 3000 MHz, and less than 45 km below 2950 MHz; the solid-state radar forms a sawtooth between about 270 and 406 km from 2930 to 3070 MHz and falls to about 72 km below 2860 MHz. Right, NEXRAD into ship radar at -6 dB: 480 km (magnetron) inside the band, falling to 312 km at 3000 MHz and about 61-70 km below 2900 MHz; the solid-state sawtooth peaks at 608-612 km at each channel center and falls to about 71 km. Dashed lines show the other protection level. A shaded band marks 3020-3080 MHz and a dotted line marks 3000 MHz, the top of NEXRAD's published range.\]

**Figure 3. Separation for interference no more than 1% of the time against NEXRAD tuned frequency, both radars scanning, ITM area mode.** Solid lines use each victim's base protection level; dashed lines use the other level. The shaded band is the magnetron tuning range. Source: `outputs/emc/stat_envelope_sweep_rev1.csv` (column `d_km_q1`); figure code `plot_emc_nexrad_sweep_rev1.m` (`coupling="q1"`).

| NEXRAD frequency | Magnetron into NEXRAD (pulsed level) | Solid state into NEXRAD (pulsed level) | NEXRAD into magnetron (-6 dB) | NEXRAD into solid state (-6 dB) |
| --- | --- | --- | --- | --- |
| 2800 MHz | 18 km | 72 km | 61 km | 71 km |
| 2900 MHz | 38 km | 206 km | 70 km | 226 km |
| 2950 MHz (Radar No. 3B channel) | 43 km | 406 km | 165 km | 611 km |
| 3000 MHz | 59 km | 267 km | 312 km | 359 km |
| 3050 MHz (co-channel) | 224 km | 404 km | 480 km | 608 km |

**Table. Separation for interference no more than 1% of the time by NEXRAD frequency.** Largest distance over the mode pairs.

The solid-state curves form a sawtooth: distance peaks at each 20 MHz channel center and falls 5-10 MHz away. Below about 2860 MHz, the solid-state radar needs only about 70-75 km in both directions, just beyond the radio horizon, and magnetron radars into NEXRAD need less than the 45 km horizon. Data: `outputs/emc/nexrad_sweep_separation_rev1.csv` (required loss at every frequency; run log `outputs/rerun_logs_20261123/emc_nexrad_sweep.log`, code at effd331), `stat_separation_sweep_rev1.csv`, and `stat_envelope_sweep_rev1.csv`.

### 6.5 Sensitivity

For the four co-channel pairs in the Section 6.1 table, one input changed at a time:

| Change | Effect on the 50% distance |
| --- | --- |
| Ship radar protection +30 dB (pulsed tolerance) instead of -6 dB | NEXRAD into ship: 1,003 to 531 km (magnetron); 1,125 to 638 km (solid state) |
| NEXRAD protection -10 dB (constant interference) instead of the pulsed level | Magnetron into NEXRAD: 606 to 1,003 km; solid state: 872 to 984 km |
| Continental temperate climate instead of maritime over sea | 46-50 km shorter at 50% of time; 293-314 km shorter at 0.1% |
| Surface refractivity 350 instead of 301 N-units | 44-60 km longer |
| Antennas 10 m and 10 m, or 35 m and 50 m | Within 9 km |
| 3020 or 3080 MHz instead of 3050 MHz | Within 2 km |
| Coastal path, terrain irregularity 30 or 90 m | Within 3 km |
| NEXRAD 650 kW, 2.5 dB line loss, 45.5 dB gain | 8-24 km shorter |
| Ship line losses of 2 dB each way (assumed) | 25-28 km shorter |

The protection levels move the distances far more than any propagation or equipment input does. The +30 dB ship tolerance comes from trials that found no effect at the highest level tested (Section 4.2); if accepted as the base, it roughly halves the distance in the direction that sets it.

These sensitivity runs predate the antenna statistic: they use main beam to main beam at 50% of the time. They still rank the inputs, and each dB an input moves shifts the required loss by the same amount in the time-share results of Sections 6.1 to 6.4.

### 6.6 Checks

- MATLAB and Python required losses agree to 0.01 dB for all 64 pairs (`test_emc_cochannel_rev1.m`), and a hand calculation of one pair (NEXRAD short pulse into the IMO radar's 2.5 MHz receiver, 273.87 dB) matches. MATLAB and Python off-frequency rejection agree to 0.01 dB for all 64 pairs at all 136 offsets (`test_emc_offset_rev1.m`). The emission envelopes meet NEXRAD's published points (-20 dB at 2.3 MHz, -40 dB at 7.26 MHz, -80 dB at 62 MHz) and the magnetron's -20 dB point within 3 dB.
- ITM area-mode loss falls below free-space loss by at most 0.4 dB at 50% of time and 3.2 dB at 0.1%, near 36 km, where the path passes from line of sight to diffraction. All separation distances are beyond 380 km, so this doesn't affect them.
- matlab\_itm matches the NTIA C++ ITM to within 4 × 10^-13 dB (its own test suite); run at commit a59880a.
- MATLAB and Python required losses after FDR agree to 0.01 dB for all 7,808 rows of the frequency sweep (`test_emc_nexrad_sweep_rev1.m`), and the peak coupling change agrees to 0.01 dB at all 61 frequencies (`test_emc_coupling_rev1.m`). All 18 EMC tests pass (logs in `outputs/rerun_logs_20261123/`).
- With the antenna statistic, MATLAB (FFT correlation) and Python (direct sum, `python/emc_statistics.py`) co-channel separations agree to within 0.6 km for all 128 rows at 3050 MHz, and every 0.1% distance stays at or below the bound set by the strongest coupling (`test_emc_statistics_rev1.m`). All 21 EMC tests pass (`outputs/rerun_logs_20261123/emc_tests_stat.log`).

Data: `outputs/emc/cochannel_required_loss_rev1.csv`, `cochannel_separation_rev1.csv`, `cochannel_sensitivity_rev1.csv`, and `cochannel_itm_check_rev1.csv` in matlab\_shipping\_gis; run log `outputs/rerun_logs_20261122/emc_cochannel.log` (code at 736171e). Parameters: `data/emc/radar_params_rev1.csv` and `radar_modes_rev1.csv`, each value with its source.

## 7. Limits and open questions

- **Area mode, not real paths.** Area mode uses no terrain profile, so the distances apply to a generic sea or coastal path, not to a particular NEXRAD site. Point-to-point paths are out of scope for this paper.
- **Representative, not measured, characteristics.** Ship radar emission spectra and selectivity curves come from ITU-R tables, not measurements. A measured spectrum for a common S-band magnetron radar would tighten the FDR.
- **Protection criteria for pulsed interference.** The M.1849-3 pulsed formula isn't fully validated, and the ship radar trials stopped at +30 to +40 dB without finding a limit (Section 4). Measurements of NEXRAD with magnetron pulses would settle the NEXRAD side.
- **One interferer.** The analysis treats one ship and one NEXRAD; several ships near a coastal NEXRAD would add.
- **Navy and other radiolocation radars** in 2900-3100 MHz are outside this paper.
- **Open:** a published reference case to reproduce before the first new run.
- **Antenna statistic.** The coupling statistic assumes smooth-earth takeoff angles, independent beam pointing (the M.2069-0 random mode), and coupling that varies independently of the propagation. A site with a lower first cut, real coastal terrain, or scan rates that lock together would change the time shares.

## Sources

- NOAA Radar Operations Center, [NEXRAD Technical Information](https://roc.noaa.gov/public-documents/wsr88d/NEXRAD-Technical-Information.pdf).
- [Recommendation ITU-R M.1849-3](https://www.itu.int/dms_pubrec/itu-r/rec/m/R-REC-M.1849-3-202302-I!!PDF-E.pdf) (02/2023), Technical and operational aspects of ground-based meteorological radars.
- [Recommendation ITU-R M.1460-2](https://www.itu.int/dms_pubrec/itu-r/rec/m/R-REC-M.1460-2-201502-I!!PDF-E.pdf) (02/2015), Technical and operational characteristics and protection criteria of radiodetermination radars in the frequency band 2900-3100 MHz.
- [Report ITU-R M.2136](https://www.itu.int/dms_pub/itu-r/opb/rep/R-REP-M.2136-2009-PDF-E.pdf) (2009 edition), Theoretical analyses and testing results pertaining to the determination of relevant interference protection criteria of ground-based meteorological radars.
- Recommendation ITU-R RS.1280 (fraction of coinciding pulses, Section 3.2), as cited in M.1849-3.
- Report ITU-R M.2414, Table 4, as summarized in the radar\_in candidate criterion (`docs/candidate_criterion_rev0.md`).
- [matlab\_itm](https://github.com/nicklasorte/matlab_itm), MATLAB port of NTIA ITM v1.4 (area mode: `itm_area_rev1.m`).
- Recommendations ITU-R SM.337 (frequency-dependent rejection), M.1851 (radar antenna patterns), and M.1372 (radar-to-radar interference suppression), cited for method; values to be taken from them during the analysis.
- nicklasorte/mutual\_antenna\_gain (mutual antenna gain model, Rec. ITU-R M.2069-0 Annex 1 method): https://github.com/nicklasorte/mutual\_antenna\_gain
