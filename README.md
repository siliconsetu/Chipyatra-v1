# Chip Yatra — Code & Scripts Bundle

Companion code for the "Chip Yatra: From Idea to Silicon" 2-day program
(Silicon Setu Initiative). All RTL is plain Verilog-2001, testbenches are
self-checking plain Verilog (compatible with Icarus Verilog on EDA Cloud
- no cocotb required).

## Folder Guide

| Folder | Session | Contents |
|---|---|---|
| 01_rtl/ | 4, 6 | All Verilog source modules (debouncer, edge detector, BCD counter, 7-seg decoder, blink pulse, sleep FSM, top-level integrations) |
| 02_testbenches/ | 5, 6 | Self-checking Verilog testbenches for every module + full integration |
| 03_synthesis_physical_design/ | 8 | OpenLane config for Sky130, trade-off worksheet |
| 04_fpga_yowasp/ | 9 | FPGA wrapper, pin constraints, browser-based YoWASP build setup |
| 05_dft/ | 7 | Scan chain notes + fault-injection exercise |
| 06_low_power/ | 6 | Clock gating deep-dive, ICG cell, wake-latency discussion |
| docs/ | 2 | Formal specification document (spec.md) |

## Quick Start: Run Everything in Simulation (Session 5)

```
cd 02_testbenches

# Individual module tests
iverilog -o tb_d.out tb_debouncer.v ../01_rtl/debouncer.v && vvp tb_d.out
iverilog -o tb_e.out tb_edge_detector.v ../01_rtl/edge_detector.v && vvp tb_e.out
iverilog -o tb_b.out tb_bcd_counter.v ../01_rtl/bcd_counter.v && vvp tb_b.out
iverilog -o tb_s.out tb_seg7_decoder.v ../01_rtl/seg7_decoder.v && vvp tb_s.out
iverilog -o tb_f.out tb_sleep_fsm.v ../01_rtl/sleep_fsm.v && vvp tb_f.out

# Full integration test
iverilog -o tb_t.out tb_doorbell_top.v \
    ../01_rtl/doorbell_top.v ../01_rtl/debouncer.v \
    ../01_rtl/edge_detector.v ../01_rtl/bcd_counter.v \
    ../01_rtl/seg7_decoder.v ../01_rtl/blink_pulse.v \
    ../01_rtl/sleep_fsm.v
vvp tb_t.out

# Low-power integration test (Session 6)
iverilog -o tb_lp.out tb_doorbell_top_lowpower.v \
    ../01_rtl/doorbell_top_lowpower.v ../01_rtl/debouncer.v \
    ../01_rtl/edge_detector.v ../01_rtl/bcd_counter.v \
    ../01_rtl/seg7_decoder.v ../01_rtl/blink_pulse.v \
    ../01_rtl/sleep_fsm.v
vvp tb_lp.out
```

All of the above are verified to compile and PASS with Icarus Verilog
(iverilog/vvp), which is available on EDA Cloud.

Add `gtkwave tb_<name>.vcd` after any run to view waveforms.

## Design Module Map

```
doorbell_top
 |- debouncer        (filters button noise)
 |- edge_detector    (turns level -> single pulse)
 |- bcd_counter      (0-9 visitor count, with memory)
 |- seg7_decoder     (BCD -> 7-segment, pure combinational)
 |- blink_pulse      (one-shot LED pulse)
 \- sleep_fsm        (idle timeout -> sleep, activity -> wake)

doorbell_top_lowpower  (Session 6 variant)
 |- ...same blocks...
 \- clock_gate_icg   (glitch-free clock gate for counter/display)
```

## Session-by-Session Usage

- Session 2 (Spec & Architecture): read docs/spec.md
- Session 4 (RTL Design): walk through 01_rtl/*.v in dependency order
  (debouncer -> edge_detector -> bcd_counter -> seg7_decoder -> blink_pulse
  -> sleep_fsm -> doorbell_top)
- Session 5 (Verification): run 02_testbenches/*.v per Quick Start above
- Session 6 (Low Power): 06_low_power/README.md + doorbell_top_lowpower.v
- Session 7 (DFT): 05_dft/README.md
- Session 8 (Physical Design): 03_synthesis_physical_design/ (OpenLane + Sky130)
- Session 9 (FPGA Emulation): 04_fpga_yowasp/ (browser-based YoWASP)
- Session 10 (Post-Silicon Validation): use the same testbenches as a
  "bring-up checklist" - re-run each test against the physical chip's
  observed behavior and compare
