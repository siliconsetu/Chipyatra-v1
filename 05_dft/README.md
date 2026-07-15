# Chip Yatra — Session 7: Design for Test (DFT)

## Concept Recap

Once our chip is manufactured, how do we know each individual chip (out
of thousands on a wafer) actually works correctly? We can't run our full
functional testbench on every chip - it would take too long. Instead, we
add extra circuitry whose ONLY job is to make testing fast: this is
Design for Test (DFT).

The most common DFT technique is scan chain insertion: every
flip-flop (register) in the design is given an extra "test mode" where
all flip-flops are chained together into one giant shift register. In
test mode, we can:
1. Shift in any pattern of 0s/1s directly into every flip-flop
   (bypassing normal logic).
2. Run one clock cycle in normal mode (capture).
3. Shift out the results and compare against expected values.

This lets an automated tester check for "stuck-at faults" (a wire stuck
permanently at 0 or 1, often due to a manufacturing defect) across
millions of internal nodes in seconds.

## Mapping to Our Doorbell

Our doorbell_top design has these flip-flops (scan-chain candidates):

| Module | Flip-flops | Bit width |
|---|---|---|
| debouncer | btn_sync_0, btn_sync_1, btn_out, stable_cnt | 1+1+1+16 = 19 |
| edge_detector | sig_prev | 1 |
| bcd_counter | count | 4 |
| blink_pulse | cnt, running, pulse | 20+1+1 = 22 |
| sleep_fsm | state, idle_cnt, sleep_out | 1+24+1 = 26 |
| TOTAL | | 73 flip-flops |

In a real flow, a DFT tool (e.g., the open-source Yosys with scan
insertion passes, or commercial tools like Tessent/DFTMAX) would
automatically:
1. Replace each flip-flop with a "scan flip-flop" (adds a scan-in SI
   pin and a scan-enable-controlled mux before the D input).
2. Chain all 73 scan flip-flops together: scan_out of FF1 -> scan_in
   of FF2 -> ... -> FF73.
3. Generate test patterns (ATPG - Automatic Test Pattern Generation) that
   target each possible stuck-at fault.

## Exercise: Manual Fault Injection (Conceptual)

Without running a full ATPG tool, simulate the IDEA of a stuck-at fault
using the testbenches from Session 5:

1. Open 02_testbenches/tb_bcd_counter.v.
2. In bcd_counter.v, temporarily force count[1] to always read as 0
   (simulate a "stuck-at-0" fault) by changing the increment line, e.g.:

       count <= {count[3], count[2], 1'b0, count[0]} + 1'b1; // bit 1 stuck at 0

   (This is a crude simulation - real stuck-at faults are modeled at the
   gate/net level by EDA tools, not by editing RTL. This exercise is
   purely to build intuition.)

3. Re-run tb_bcd_counter.v. Which TEST(s) now FAIL? At what count value
   does the failure first appear?

4. Discuss: if this fault existed in a REAL manufactured chip, would the
   chip "mostly work" or be completely broken? What does this tell you
   about why ATPG aims for HIGH fault coverage (often above 99%), not
   just "does the chip turn on"?

## PPACT Trade-off: DFT

| Lens | Impact of adding scan chains |
|---|---|
| Area | +5-15% typically (extra mux per flip-flop + scan routing) |
| Performance | Small impact - scan mux adds a little delay to the D-input path (timing closure must account for this) |
| Power | Slightly higher (extra mux switching, plus test mode itself consumes power - "test power" is its own design concern) |
| Cost | DFT REDUCES overall cost: catching defective chips at the wafer/package test stage (cents per test) is far cheaper than a defective chip failing in a customer's product (potential recalls, warranty costs) |
| Thermal | Test mode can run at higher switching activity than normal operation - "test thermal" is sometimes the WORST CASE thermal scenario for a chip! |

Key insight for students: DFT is a rare case where adding extra
hardware (cost in area/power) RETROACTIVELY REDUCES overall product cost
by catching defects early. This is the inverse of the "more area = more
cost" intuition from Session 1 - context matters!
