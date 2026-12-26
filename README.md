# Chip Yatra — Code & Scripts Bundle

Companion code for the "Chip Yatra: From Idea to Silicon" 2-day program
(Silicon Setu Initiative). All RTL is plain Verilog-2001, testbenches are
self-checking plain Verilog. Simulation is supported three ways:
Icarus Verilog and Verilator (both free, no license needed) or Synopsys
VCS + Verdi (industry flow, license required) — pick whichever your lab
environment has available.

## Folder Guide

| Folder | Session | Contents |
|---|---|---|
| 01_rtl/ | 4, 6 | All Verilog source modules (debouncer, edge detector, BCD counter, 7-seg decoder, blink pulse, sleep FSM, top-level integrations) + `rtl_core.f` / `rtl_lowpower.f` VCS filelists |
| 02_testbenches/ | 5, 6 | Self-checking Verilog testbenches for every module + full integration, plus one `tb_<name>.f` VCS filelist per testbench and the `run_vcs*.sh` push-button runners |
| 03_synthesis_physical_design/ | 8 | OpenLane config for Sky130, trade-off worksheet |
| 04_fpga_cmoda7/ | 9 | FPGA wrapper, XDC constraints, Vivado batch-mode TCL scripts for the Digilent Cmod A7-35T |
| 05_dft/ | 7 | Scan chain notes + fault-injection exercise |
| 06_low_power/ | 6 | Clock gating deep-dive, ICG cell, wake-latency discussion, `run_vcs_lowpower.sh` |
| verdi/ | 5, 6 | `verdi_wave.do` (generic waveform bring-up) and `verdi_lowpower.do` (clock-gating signal grouping) |
| docs/ | 2 | Formal specification document (spec.md) |
## UVM testbench (07_uvm_ivl)

UVM verification of the doorbell using IVL_UVM on Icarus Verilog
(development build). See [07_uvm_ivl/README.md](07_uvm_ivl/README.md).

```bash
cd 07_uvm_ivl
make regress       # all tests on doorbell_top
make regress_lp    # low-power top; some failures are expected (wake-up press bug)
```


## Quick Start: Run Everything in Simulation (Session 5)

All three simulators are supported and verified PASS: 7/7.

### Option A: Verilator 5.x

Two flags are mandatory -- without them, clk never toggles and nothing runs:
- `--timing`  enables #delay and @(posedge clk) in initial blocks
- `--binary`  auto-generates main() so no sim_main.cpp is needed

```bash
cd 02_testbenches
chmod +x run_verilator.sh && ./run_verilator.sh   # all 7 TBs, PASSED: 7/7
```

Single testbench example:
```bash
verilator --binary --timing -Wall -Wno-WIDTHTRUNC -Wno-BLKSEQ \
  tb_bcd_counter.v ../01_rtl/bcd_counter.v
./obj_dir/Vtb_bcd_counter
```

### Option B: Icarus Verilog (iverilog) - EDA Cloud

```bash
cd 02_testbenches
iverilog -o tb_d.out tb_debouncer.v ../01_rtl/debouncer.v && vvp tb_d.out
iverilog -o tb_e.out tb_edge_detector.v ../01_rtl/edge_detector.v && vvp tb_e.out
iverilog -o tb_b.out tb_bcd_counter.v ../01_rtl/bcd_counter.v && vvp tb_b.out
iverilog -o tb_s.out tb_seg7_decoder.v ../01_rtl/seg7_decoder.v && vvp tb_s.out
iverilog -o tb_f.out tb_sleep_fsm.v ../01_rtl/sleep_fsm.v && vvp tb_f.out

iverilog -o tb_t.out tb_doorbell_top.v ../01_rtl/doorbell_top.v \
    ../01_rtl/debouncer.v ../01_rtl/edge_detector.v ../01_rtl/bcd_counter.v \
    ../01_rtl/seg7_decoder.v ../01_rtl/blink_pulse.v ../01_rtl/sleep_fsm.v
vvp tb_t.out

iverilog -o tb_lp.out tb_doorbell_top_lowpower.v ../01_rtl/doorbell_top_lowpower.v \
    ../01_rtl/debouncer.v ../01_rtl/edge_detector.v ../01_rtl/bcd_counter.v \
    ../01_rtl/seg7_decoder.v ../01_rtl/blink_pulse.v ../01_rtl/sleep_fsm.v
vvp tb_lp.out
```

Add `gtkwave tb_<name>.vcd` after any iverilog run to view waveforms.
For Verilator VCD output, add `--trace` to the compile flags.

### Option C: Synopsys VCS + Verdi (industry flow)

Every testbench already has a filelist (`tb_<name>.f`) sitting next to it,
so there's nothing to hand-assemble — each `.f` just points VCS at the
testbench plus the RTL it needs (the two integration testbenches pull the
whole module set in via a nested `-f ../01_rtl/rtl_core.f` /
`rtl_lowpower.f`). Waveforms use the **same VCD** the testbenches already
dump for gtkwave, so Verdi opens it with `-vcd`, no source changes needed.

**Push-button, all 7 TBs:**
```bash
cd 02_testbenches
chmod +x run_vcs.sh && ./run_vcs.sh          # all 7 TBs, PASSED: 7/7
./run_vcs.sh -w                              # same, but opens Verdi on any FAIL
```
Logs and waveforms land in `02_testbenches/vcs_work/`.

**Push-button, one module (e.g. for a live walkthrough):**
```bash
cd 02_testbenches
chmod +x run_vcs_session.sh
./run_vcs_session.sh bcd_counter             # compile + run only
./run_vcs_session.sh bcd_counter -w          # + open Verdi with waveform loaded
```

**Manual VCS + Verdi, single testbench:**
```bash
cd 02_testbenches
vcs -full64 -sverilog -timescale=1ns/1ps -debug_access+all -kdb -lca \
    -f tb_bcd_counter.f -o simv_bcd_counter
./simv_bcd_counter
verdi -vcd tb_bcd_counter.vcd -do ../verdi/verdi_wave.do &
```

**Flags explained:**
- `-full64` — 64-bit VCS build (matches most modern license setups)
- `-sverilog` — enables SystemVerilog constructs if any TB uses them; harmless for plain Verilog-2001
- `-debug_access+all -kdb -lca` — full debug database so Verdi can browse the design, not just the dumped VCD
- `-f <file>.f` — the filelist; VCS resolves relative paths inside a `.f` file relative to that file's own location, so these work no matter where you invoke `vcs` from
- `verdi -do <file>.do` — runs a Verdi Tcl automation script on launch (see below)

## Push-Button Scripts & Filelists — What's Included

| File | Purpose |
|---|---|
| `01_rtl/rtl_core.f` | VCS filelist: the 7 core modules in dependency order (debouncer → … → doorbell_top) |
| `01_rtl/rtl_lowpower.f` | VCS filelist: same core blocks + `clock_gate_icg.v` + `doorbell_top_lowpower.v` |
| `02_testbenches/tb_<name>.f` | One filelist per testbench (7 total) — TB + the RTL it needs |
| `02_testbenches/run_vcs.sh` | Compiles + runs all 7 TBs with VCS, tallies `PASSED: X/7` (mirrors `run_verilator.sh`) |
| `02_testbenches/run_vcs_session.sh <name> [-w]` | Compiles + runs one TB by name; `-w` opens Verdi after |
| `06_low_power/run_vcs_lowpower.sh [-nowave]` | Session 6 one-shot: run the low-power TB, auto-open Verdi with clock-gating signals grouped |
| `verdi/verdi_wave.do` | Generic Verdi Tcl script: opens nWave, loads every dumped signal, zooms to fit |
| `verdi/verdi_lowpower.do` | Verdi Tcl script grouping button / sleep_fsm / clock_gate_icg / clk signals for the low-power story |

**Note on the `.do` files:** they use Verdi's standard `wv*` Tcl API
(`wvCreateWindow`, `wvGetSignalListByPattern`, `wvAddSignal`, `wvZoomAll`)
and are written as a working starting template. If your actual signal or
instance names differ from the README's design map, tweak the `-pattern`
strings in `verdi_lowpower.do` — everything else works unchanged.

**Note on this bundle:** the RTL and testbench `.v` sources referenced
above (per the existing Folder Guide) aren't part of this update — only
the new `.f` filelists, `run_vcs*.sh` scripts, and `.do` files, which are
written to match the filenames and paths already documented here. Drop
them into the existing repo tree at the paths shown and they'll resolve
correctly against your existing `.v` files.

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
  -> sleep_fsm -> doorbell_top). To sanity-compile the whole set with VCS
  without running a testbench: `vcs -full64 -sverilog -lint=all -f 01_rtl/rtl_core.f`
- Session 5 (Verification): run 02_testbenches/*.v per Quick Start above —
  Icarus/Verilator/VCS all give the same `PASSED: 7/7`
- Session 6 (Low Power): 06_low_power/README.md + doorbell_top_lowpower.v;
  for the VCS/Verdi flow, `06_low_power/run_vcs_lowpower.sh` is the
  one-command version of "run the low-power TB, then look at the
  clock-gating waveform"
- Session 7 (DFT): 05_dft/README.md
- Session 8 (Physical Design): 03_synthesis_physical_design/ (OpenLane + Sky130)
- Session 9 (FPGA Emulation): 04_fpga_cmoda7/ (Xilinx Vivado WebPACK, Cmod A7-35T)
- Session 10 (Post-Silicon Validation): use the same testbenches as a
  "bring-up checklist" - re-run each test against the physical chip's
  observed behavior and compare

  
