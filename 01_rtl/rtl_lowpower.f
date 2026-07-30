// rtl_lowpower.f - Low-power doorbell RTL variant, dependency order (Session 6)
// Included by testbench filelists via `-f ../01_rtl/rtl_lowpower.f`
// NOTE: clock_gate_icg.v is assumed to live in 06_low_power/ per the README's
// folder guide. If your repo places it in 01_rtl/ instead, drop the ../06_low_power/
// prefix below.
debouncer.v
edge_detector.v
bcd_counter.v
seg7_decoder.v
blink_pulse.v
sleep_fsm.v
../06_low_power/clock_gate_icg.v
doorbell_top_lowpower.v
