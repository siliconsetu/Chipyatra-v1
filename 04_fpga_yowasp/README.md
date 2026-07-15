# Chip Yatra — Session 9: FPGA Emulation (100% Browser-Based)

EDA Cloud's FPGA flow is not yet enabled, so for this session we use
**YoWASP** — a project that compiles the entire open-source FPGA
toolchain (Yosys + nextpnr + IceStorm) to WebAssembly. It runs **entirely
inside your browser** via the YoWASP extension for VS Code (works on
`vscode.dev`, the free browser-based VS Code — no install, no account
needed beyond a browser).

Target board: **iCEBreaker** (Lattice iCE40UP5K). The same flow works on
UPDuino, TinyFPGA-BX, and other Lattice iCE40 boards with a different
`.pcf` pin file.

## Step-by-step (Session 9 hands-on)

1. Go to **https://vscode.dev** in any modern browser (Chrome recommended
   for USB programming support).
2. Open this `04_fpga_yowasp` folder (File > Open Folder, or drag-and-drop
   if using local files; vscode.dev also supports opening a GitHub repo
   directly).
3. Install the **YoWASP Toolchain** extension when prompted (or search
   for it in the Extensions panel).
4. Create a `.vscode/settings.json` file in your workspace and paste the
   contents of `vscode_settings.json` (provided in this folder).
5. Open the Command Palette (Ctrl+Shift+P / Cmd+Shift+P) and run:
   "YoWASP Toolchain: Build..."
6. The integrated terminal will show Yosys synthesis, then nextpnr
   placement & routing, then icepack bitstream generation. The FIRST
   run downloads about 100MB of WASM tool data (cached afterwards).
7. Output: `doorbell_fpga_top.bin` — this is the bitstream.

## Programming the board

- Plug in your iCEBreaker via USB.
- If your browser supports WebUSB (Chrome/Edge), the YoWASP extension can
  prompt to connect directly to the board and load the bitstream.
- Alternatively, download `doorbell_fpga_top.bin` and flash it locally
  with `iceprog doorbell_fpga_top.bin` (requires `iceprog` from the
  IceStorm tools - a tiny one-time install, only needed for the USB
  programming step itself).

## What you should see

- Press the button -> the connected 7-segment display increments
  (0,1,2,...,9,0,...).
- The green LED (LED_BLINK) flashes briefly on each press.
- After about 1.4 seconds of no presses, the red LED (LED_SLEEP) turns
  ON, showing the chip entered its low-power sleep state (Session 6
  concept, now visible on REAL hardware!).
- Press again -> red LED turns off (woke up), and (per the Session 6
  clock-gating wake-latency lesson) the FIRST press after wake may not
  increment the counter, but the SECOND press will.

## PPACT Connection (Session 1 callback)

| Observation on the FPGA | PPACT Lens |
|---|---|
| Design fits easily in the iCE40UP5K (5280 LUTs) - check the nextpnr utilization report | Area |
| Max frequency reported by nextpnr (timing report) vs our 12MHz clock | Performance |
| FPGA draws constant power regardless of our design's sleep state (this is a KEY DIFFERENCE from real silicon - mention to students!) | Power, Thermal |
| FPGA boards (about $30-60) vs a real chip tapeout (over $10,000 even for a shared shuttle run) | Cost |

Teaching point: FPGA emulation proves FUNCTIONAL correctness on real
hardware cheaply, but does NOT validate the power/area/cost numbers of an
ASIC - those only become real after Physical Design (Session 8) and
fabrication (Session 10). This is exactly why both stages exist.
