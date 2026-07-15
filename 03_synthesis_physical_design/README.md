# Chip Yatra — Session 8: Physical Design (OpenLane + Sky130)

This folder contains the configuration needed to run our
`doorbell_top` design through the **OpenLane** RTL-to-GDSII flow,
using the open-source **Sky130** PDK from SkyWater Foundry.

## Running on EDA Cloud

1. Open a new **OpenLane** workspace on EDA Cloud
   (`compcarta.com/products/edacloud`).
2. Upload this entire `code_bundle` folder (or just
   `01_rtl/` + `03_synthesis_physical_design/`).
3. From the OpenLane workspace root, run:

   ```bash
   flow.tcl -design doorbell_top -config_file 03_synthesis_physical_design/config.json
   ```

4. Outputs land in `runs/<timestamp>/results/final/`:
   - `gds/doorbell_top.gds`  — the GDSII layout (the "blueprint" for the fab)
   - `def/doorbell_top.def`  — placement & routing in text form
   - `reports/`              — area, timing, power reports

5. Open the `.gds` file in **KLayout** to visually inspect the layout.

## What to look at (map back to PPACT, Session 1)

| Report file | What it tells you | PPACT lens |
|---|---|---|
| `reports/synthesis/*.stat.rpt` | Cell count, gate count | Area |
| `reports/placement/*.rpt` | Core utilization % | Area, Cost |
| `reports/routing/*.rpt` | Wire length, congestion | Performance, Power |
| `reports/signoff/*.power.rpt` | Estimated leakage + dynamic power | Power, Thermal |
| `reports/signoff/*.sta.rpt` (timing) | Worst slack, max frequency | Performance |

## Trade-off Exercise (Session 8 hands-on)

Run the flow THREE times, changing only ONE setting each time, and
fill in the table in `tradeoff_worksheet.md`:

1. **Baseline**: `config.json` as provided (`FP_CORE_UTIL: 35`, `SYNTH_STRATEGY: "AREA 0"`)
2. **Tighter floorplan**: change `FP_CORE_UTIL` to `60` — observe area shrink,
   but placement/routing congestion and runtime increase.
3. **Speed-focused synthesis**: change `SYNTH_STRATEGY` to `"DELAY 0"` — observe
   gate count and area INCREASE (bigger/faster cells used), but timing slack improves.

This hands-on directly demonstrates the PPACT trade-off framework from
Session 1: squeezing AREA can hurt ROUTABILITY (a proxy for POWER/PERFORMANCE
due to longer wires), and optimizing for PERFORMANCE (DELAY) costs AREA
(and therefore COST, since area drives die cost).
