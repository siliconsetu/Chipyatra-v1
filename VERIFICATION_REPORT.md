# Verifying a smart doorbell chip with open-source tools

Date: 26 December 2026

## Summary

A UVM testbench built with open-source tools found that the low-power doorbell loses the button press that wakes it. The visitor is not counted and the LED does not blink.

On the normal design all 20 tests and 51 applicable assertions pass, and every defined coverage point is hit. These results apply to shortened simulation timer settings and are not a formal proof.

## Design and tool flow

The design under test is the smart doorbell counter in this repository, from the Silicon Setu Initiative. It debounces a button, counts visitors 0-9 on a 7-segment display, blinks an LED and sleeps when idle. It has two tops: normal and clock-gated low-power.

1. [Icarus Verilog](https://github.com/steveicarus/iverilog) (development build) runs the UVM testbench using [IVL_UVM](https://github.com/AsFigo/ivl_uvm).
2. The testbench records the pin values on every clock cycle.
3. [Verilator](https://github.com/verilator/verilator) replays them on the same RTL, checks the outputs match, and measures code coverage and SystemVerilog assertions (SVA).

Simulation settings were an 8-cycle debounce, an 8-cycle blink and a 64-cycle idle timeout.

## Work completed

| Task | What was delivered |
| --- | --- |
| Tool setup | Icarus Verilog and IVL_UVM built and run on Ubuntu |
| UVM testbench | Interface, driver, monitor, scoreboard, agent, environment and tests |
| Use cases | Count wrap, bounce, debounce boundary, noise, long hold, sleep and wake, reset |
| Application scenarios | Delivery, impatient visitor, children, quiet night, morning rush, rain, stuck button, power cut |
| Coverage closure | One added test that targets the remaining coverage holes |
| Functional coverage | 137 points from the specification, including cross coverage |
| Code coverage | Line, branch, toggle, condition and state machine measurement |
| Assertions | 53 SVA properties and a written [assertion plan](ASSERTION_PLAN.md) |
| Documentation | Folder README, assertion plan and a section in the main README |

## Results

Figures are from a fresh copy of the repository (commit 1222923) on 26 December 2026, using Verilator 5.050.

| Measure | Normal | Low-power |
| --- | --- | --- |
| UVM tests passing | 20 of 20 | 8 of 20 |
| Assertions passing | 51 of 51 | 48 of 53 |
| Functional coverage | 137 of 137 | 134 of 137 |
| Line coverage | 29 of 29 | 30 of 30 |
| Branch coverage | 18 of 18 | 20 of 20 |
| Condition coverage | 15 of 15 | 20 of 20 |
| Toggle coverage | 138 of 138 | 148 of 148 |
| State machine cover points | 8 of 8 | 8 of 8 |

Two of the 53 assertions check clock gating, so they apply only to the low-power design.

One line, the display decoder's default case, cannot be reached from the button. A small direct test of all 16 decoder inputs covers it.

10 bugs were planted in copies of the RTL. The tests caught all 10, and so did the assertions.

## What each simulator verified

Icarus Verilog checked behaviour through UVM. Verilator measured how much of the RTL was exercised and checked the assertions, using the same recorded pin values.

| Check | Icarus Verilog with IVL_UVM | Verilator |
| --- | --- | --- |
| 20 UVM tests with scoreboard | Yes | No |
| Functional coverage (137 points) | Yes | No |
| Replayed outputs match Icarus | No | Yes |
| Line, branch, toggle and condition coverage | No | Yes |
| State machine cover points | No | Yes |
| 53 SVA assertions | No | Yes |
| Direct test of 16 decoder inputs | No | Yes |
| 10 planted bugs caught | Yes, by tests | Yes, by assertions |

## The wake-up press bug

The low-power design wakes on a press but drops that press. The counter and blink timer run on a gated clock, which restarts too late to see the one-cycle press pulse.

The specification asks for every press to be counted (FR1) and to blink the LED (FR4). The original low-power testbench describes this as wake latency and accepts it.

A one-line change in `doorbell_top_lowpower.v` fixes it:

```verilog
.enable  (~sleep_led | press_pulse),
```

On a scratch copy with this change, all 20 tests and all 53 assertions pass. The RTL in this repository has not been changed. If the change is adopted, TEST 4b in the original testbench must expect a count of 3 instead of 2.

## Limitations and tool notes

**Not verified**

- Production timer widths of 16, 20 and 24 bits.
- A button changing at arbitrary times relative to the clock.
- Area, frequency, scan test and heat requirements (NFR2-NFR5). The RTL has no scan chain, although NFR4 asks for one.
- The expected sleep timing includes the design's pipeline delay, which the specification does not give.

**Tool limits met**

- Icarus Verilog has no `covergroup`, so functional coverage is counted by a UVM component.
- Icarus accepts immediate assertions but not `assert property`, so SVA runs in Verilator.
- Verilator's automatic state machine coverage did not detect the sleep state machine; explicit cover points are used.
- Condition coverage needs Verilator 5.034 or later.

## Next steps

1. Apply the wake-up fix, update TEST 4b and rerun both designs.
2. Correct `01_rtl/rtl_lowpower.f`, which lists a missing file, `06_low_power/clock_gate_icg.v`.
3. Run the tests with the production timer widths.
4. Test a button that changes at arbitrary times relative to the clock.
5. Add the scan chain that NFR4 asks for, or change the requirement.
6. Run the checks automatically on every commit with GitHub Actions.
7. Try formal proof of the main assertions.
8. Simulate the synthesized gate-level netlist.

## Reproducing the results

With Icarus Verilog, IVL_UVM and Verilator installed:

```bash
export IVL_UVM_HOME=$HOME/ivl_uvm
git clone https://github.com/siliconsetu/Chipyatra-v1.git
cd Chipyatra-v1/07_uvm_ivl
make regress     # UVM tests
make coverage    # functional coverage
make codecov     # code coverage
make sva         # assertions
```

For the low-power design use `regress_lp`, `coverage_lp`, `codecov_lp` and `sva_lp`.

Versions used: Icarus Verilog commit 9baff0554, IVL_UVM commit 4a09f0c, Verilator 5.050.

**Credits:** design and original testbenches by the Silicon Setu Initiative; IVL_UVM by AsFigo.
