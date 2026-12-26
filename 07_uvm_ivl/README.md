# 07_uvm_ivl: UVM testbench for the smart doorbell

Runs on a development build of Icarus Verilog with IVL_UVM
(https://github.com/AsFigo/ivl_uvm, expected in ~/ivl_uvm or $IVL_UVM_HOME).

    make directed          # count 0-9 and wrap, glitches, bounce, sleep and wake
    make random SEED=7     # random presses, glitches and idle gaps
    make lowpower          # same directed test on doorbell_top_lowpower

## Use cases

    make test T=wrap       # one use case
    make regress           # all, on doorbell_top
    make regress_lp        # all, on doorbell_top_lowpower

| T= | Checks |
|---|---|
| directed | basic count, glitch, bounce, sleep, wake |
| random | random presses, glitches, idle gaps |
| wrap | count past 9 three times (FR2, FR3) |
| bounce | heavy contact bounce counts once (FR1) |
| debounce_edge | 7 cycles is ignored, 8 is a press (FR1) |
| glitch_storm | noise never counts and never wakes the chip (FR1, FR5) |
| long_hold | a held button counts once, and the chip may sleep (FR1, FR5) |
| keep_awake | regular visitors stop the chip sleeping (FR5) |
| sleep_wake | repeated sleep and wake (FR5, FR6, FR7) |
| reset_count | reset in the middle of a count |
| reset_sleep | reset while asleep |

## Application scenarios

Timings are scaled down for simulation.

| T= | Scenario |
|---|---|
| delivery | courier rings twice, waits, rings twice again |
| impatient | visitor jabs the button six times quickly |
| kids | children hammering the button, messy presses |
| quiet_night | long silence, one late visitor, silence again |
| morning_rush | groups of visitors with quiet gaps |
| rainy_day | water makes the button noisy between real visitors |
| stuck_button | button jams for a long time, then works again |
| power_cut | power fails and returns, count restarts from 0 |

Waveforms: doorbell.vcd (open with gtkwave).

Files: db_if.sv (interface), db_pkg.sv (item, sequences, driver, monitor,
scoreboard, agent, env, tests), tb_top.sv (clock, reset, DUT).

## Known result: make lowpower fails
A press that arrives while the chip is asleep wakes it but is not counted and
does not blink the LED (spec FR1, FR4, FR6). tb_doorbell_top_lowpower.v
describes this as wake latency and does not fail on it.

One possible fix, in doorbell_top_lowpower.v:

    .enable  (~sleep_led | press_pulse),

With it, this testbench passes, and TEST 4b of tb_doorbell_top_lowpower.v
then needs to expect 3 instead of 2.
