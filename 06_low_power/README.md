# Chip Yatra — Session 6: Low Power Design

## Files in this session

- 01_rtl/sleep_fsm.v — the sleep/wake FSM (always-on)
- 01_rtl/doorbell_top_lowpower.v — top module with clock-gated counter/display
- 01_rtl/doorbell_top_lowpower.v also contains clock_gate_icg — a
  glitch-free Integrated Clock Gate (ICG) modeled in RTL
- 02_testbenches/tb_sleep_fsm.v — tests the FSM in isolation
- 02_testbenches/tb_doorbell_top_lowpower.v — full low-power integration test

## Concept Recap

Dynamic power follows: P = C * V^2 * f * alpha
(C = capacitance, V = voltage, f = clock frequency, alpha = switching
activity factor)

Clock gating directly attacks f (and therefore alpha) for blocks that
don't need to be active. If the counter's clock never toggles while
asleep, its dynamic power contribution drops to (close to) zero during
that time.

## Why NOT just gated_clk = clk & sleep_led_inverted?

A naive AND-gate clock gate can produce a GLITCH: if enable changes while
clk is HIGH, the AND gate's output can briefly pulse low-high-low in an
unintended way - effectively injecting an EXTRA clock edge that the
downstream flip-flops were not expecting. This can corrupt counter state
or cause metastability.

The clock_gate_icg module in doorbell_top_lowpower.v fixes this with a
LATCH: enable is only allowed to update while clk_in = 0. By the time
clk_in rises again, en_latched is already stable, so clk_out = clk_in AND
en_latched cannot glitch.

## Hands-on Exercise

1. Run tb_doorbell_top_lowpower.v (see header comment for the iverilog
   command). Confirm all tests pass.

2. Break it on purpose: replace the clock_gate_icg instance with a
   naive gate:

       assign gated_clk = clk & ~sleep_led;   // NAIVE - try this!

   Re-run the simulation. Does it still pass? (At this simple design's
   clock rate in simulation, you may NOT see a glitch - this is a good
   discussion point: glitches are often TIMING-DEPENDENT and may only
   appear at certain frequencies, voltages, or after silicon aging. This
   is why real flows use PRE-VERIFIED, characterized ICG STANDARD CELLS
   from the PDK library rather than ad-hoc RTL gating.)

## The "Wake Latency" Discovery (important!)

When running tb_doorbell_top_lowpower.v, you'll notice: the press that
WAKES the chip from sleep does NOT always get counted by the gated
counter - only the NEXT press is counted. This is because the ICG's
enable signal updates one cycle late relative to sleep_led.

This is a REAL, well-known issue in low-power design called "wake
latency" or "clock domain re-synchronization delay." In production
designs, this is handled by:
- Adding a small delay/synchronization buffer before gating resumes
- Ensuring the wake-triggering event itself is captured on the ungated
  domain (as sleep_fsm does here) before being acted upon

## PPACT Trade-off: Low Power

| Lens | Without clock gating | With clock gating |
|---|---|---|
| Performance | No impact when awake | Negligible - ICG adds less than one gate delay |
| Power | Counter/display toggle even when idle - wasted dynamic power | Near-zero dynamic power for gated logic during sleep |
| Area | Smaller (no ICG cells) | Slightly larger (one ICG cell per gated clock domain) |
| Cost | Lower design effort | Higher design/verification effort - clock gating adds complexity to verification (must check for glitches, wake latency) |
| Thermal | Continuous switching = continuous heat generation | Reduced average heat during idle periods - important for battery-powered/handheld devices that sit against skin |

## Real-World Scale-Up

Our doorbell gates ONE clock domain. A modern smartphone SoC has dozens
of independently gateable power domains (CPU cores, GPU, modem, camera
ISP, etc.), each individually clock-gated AND power-gated (entirely
removing voltage, not just the clock) - managed by a dedicated Power
Management Unit (PMU/PMIC) that itself runs sophisticated firmware. The
core CONCEPT - "don't toggle or power what you don't need" - is identical
to what we just built.
