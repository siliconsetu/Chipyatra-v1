# 07_uvm_ivl: UVM testbench for the smart doorbell

Runs on a development build of Icarus Verilog with IVL_UVM
(https://github.com/AsFigo/ivl_uvm, expected in ~/ivl_uvm or $IVL_UVM_HOME).

    make directed          # count 0-9 and wrap, glitches, bounce, sleep and wake
    make random SEED=7     # random presses, glitches and idle gaps
    make lowpower          # same directed test on doorbell_top_lowpower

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
