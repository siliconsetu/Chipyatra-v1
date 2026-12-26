# Assertion plan: smart doorbell

Source: docs/spec.md and the RTL in 01_rtl. 53 assertions in db_sva.sv, bound
to the design. Simulation parameters: debounce 8 cycles, blink 8, idle 64.

## Run

    make sva       # doorbell_top
    make sva_lp    # doorbell_top_lowpower

Results are in sva_report.txt: for each assertion, how often its condition
occurred and how often it failed. A condition that never occurred proves
nothing and is reported as VACUOUS.

Icarus supports simple immediate assert statements but not assert property, so
these run in Verilator on the pins recorded from every UVM test.

## Assertions

| Assertion | Spec | What it checks | When | Must hold |
|---|---|---|---|---|
| a_rst_display | Reset | display shows 0 in reset | `!rst_n` | `\|-> seg_out == 7'h3F` |
| a_rst_count | Reset | count is 0 in reset | `!rst_n` | `\|-> count == 0` |
| a_rst_blink | Reset | blink LED off in reset | `!rst_n` | `\|-> !led_blink` |
| a_rst_sleep | Reset | sleep LED off in reset | `!rst_n` | `\|-> !sleep_led && !state` |
| a_rst_debounce | Reset | debouncer cleared in reset | `!rst_n` | `\|-> !clean && !sync0 && !sync1 && stable_cnt == 0` |
| a_rst_timers | Reset | blink and idle timers cleared | `!rst_n` | `\|-> blink_cnt == 0 && !running && idle_cnt == 0` |
| a_sync_2ff | FR1 | button passes two synchroniser flops | `since_rst >= 2` | `\|-> sync1 == $past(btn_in, 2)` |
| a_clean_needs_8 | FR1 | debounced level changes only after 8 stable cycles | `$changed(clean)` | `\|-> $past(differ) == DB - 1` |
| a_8_is_accepted | FR1 | boundary: the 8th differing cycle is accepted | `differ == DB - 1 && sync1 != clean` | `\|=> $changed(clean)` |
| a_under_8_ignored | FR1 | boundary: fewer than 8 cycles changes nothing | `differ < DB - 1` | `\|=> $stable(clean)` |
| a_bounce_restarts | FR1 | stability count restarts when the input returns | `sync1 == clean` | `\|=> stable_cnt == 0` |
| a_stable_counts | FR1 | stability count advances while input differs | `sync1 != clean && stable_cnt != DB - 1` | `\|=> stable_cnt == $past(stable_cnt) + 1'b1` |
| a_press_on_rise | FR1 | a debounced rising edge gives a press pulse | `$rose(clean)` | `\|-> press` |
| a_press_only_on_rise | FR1 | no press pulse without a rising edge | `press` | `\|-> $rose(clean)` |
| a_press_one_cycle | FR1 | press pulse lasts one cycle | `press` | `\|=> !press` |
| a_no_press_on_release | FR1 | releasing the button is not a press | `$fell(clean)` | `\|-> !press` |
| a_press_spacing | FR1 | boundary: presses at least 16 cycles apart | `press && seen_press` | `\|-> since_press >= 2 * DB - 1` |
| a_count_range | FR2 | count stays within 0..9 | `1'b1` | `\|-> count <= 9` |
| a_count_up | FR2 | press adds one | `press && count < 9` | `\|=> count == $past(count) + 4'd1` |
| a_count_wrap | FR2 | boundary: 9 wraps to 0 | `press && count == 9` | `\|=> count == 0` |
| a_count_hold | FR2 | no press, no count change | `!press` | `\|=> $stable(count)` |
| a_seg_digit_0 | FR3 | segments for digit 0 | `count == 0` | `\|-> seg_out == 7'h3F` |
| a_seg_digit_1 | FR3 | segments for digit 1 | `count == 1` | `\|-> seg_out == 7'h06` |
| a_seg_digit_2 | FR3 | segments for digit 2 | `count == 2` | `\|-> seg_out == 7'h5B` |
| a_seg_digit_3 | FR3 | segments for digit 3 | `count == 3` | `\|-> seg_out == 7'h4F` |
| a_seg_digit_4 | FR3 | segments for digit 4 | `count == 4` | `\|-> seg_out == 7'h66` |
| a_seg_digit_5 | FR3 | segments for digit 5 | `count == 5` | `\|-> seg_out == 7'h6D` |
| a_seg_digit_6 | FR3 | segments for digit 6 | `count == 6` | `\|-> seg_out == 7'h7D` |
| a_seg_digit_7 | FR3 | segments for digit 7 | `count == 7` | `\|-> seg_out == 7'h07` |
| a_seg_digit_8 | FR3 | segments for digit 8 | `count == 8` | `\|-> seg_out == 7'h7F` |
| a_seg_digit_9 | FR3 | segments for digit 9 | `count == 9` | `\|-> seg_out == 7'h6F` |
| a_seg_never_blank | FR3 | display is never blank | `1'b1` | `\|-> seg_out != 0` |
| a_seg_follows_count | FR3 | display changes only with the count | `$stable(count)` | `\|-> $stable(seg_out)` |
| a_blink_start | FR4 | press lights the LED next cycle | `press` | `\|=> led_blink` |
| a_blink_only_press | FR4 | LED lights only because of a press | `$rose(led_blink)` | `\|-> $past(press)` |
| a_blink_exact_len | FR4 | boundary: LED stays on exactly 8 cycles | `$fell(led_blink)` | `\|-> blink_len == BL` |
| a_blink_max_len | FR4 | LED never longer than 8 cycles | `led_blink` | `\|-> blink_len < BL` |
| a_blink_running | FR4 | LED matches the blink timer state | `1'b1` | `\|-> led_blink == running` |
| a_no_early_sleep | FR5 | boundary: awake while idle time is under 64 | `quiet < IDLE` | `\|-> !sleep_led` |
| a_sleeps_on_time | FR5 | boundary: asleep once idle time reaches 64 | `quiet >= IDLE` | `\|-> sleep_led` |
| a_sleep_rise_exact | FR5 | sleep LED rises exactly at the timeout | `$rose(sleep_led)` | `\|-> quiet == IDLE` |
| a_press_clears_idle | FR5 | press restarts the idle timer | `press` | `\|=> idle_cnt == 0` |
| a_idle_timer_counts | FR5 | idle timer advances when awake and quiet | `!press && !state && idle_cnt != IDLE - 1` | `\|=> idle_cnt == $past(idle_cnt) + 1'b1` |
| a_idle_timer_no_wrap | FR5 | boundary: idle timer does not wrap | `!press && idle_cnt == IDLE - 1` | `\|=> $stable(idle_cnt)` |
| a_stays_asleep | FR5 | only a press can end sleep | `sleep_led && !press` | `\|=> sleep_led` |
| a_wake_on_press | FR6 | press wakes the chip | `sleep_led && press` | `\|=> !sleep_led` |
| a_wake_press_counted | FR6 | the waking press is counted | `sleep_led && press` | `\|=> count == $past(next_count)` |
| a_wake_press_blinks | FR6 | the waking press blinks the LED | `sleep_led && press` | `\|=> led_blink` |
| a_no_wake_alone | FR6 | sleep ends only after a press | `$fell(sleep_led)` | `\|-> $past(press)` |
| a_sleep_led_state | FR7 | sleep LED matches the FSM state | `1'b1` | `\|-> sleep_led == state` |
| a_frozen_in_sleep | FR7 | display unchanged while asleep | `sleep_led && !press` | `\|=> $stable(seg_out)` |
| a_gate_closed | NFR1 | clock gate closed while asleep (low-power) | `LOWPOWER && sleep_led && !press` | `\|-> !gate_en` |
| a_gate_open | NFR1 | clock gate open while awake (low-power) | `LOWPOWER && !sleep_led` | `\|-> gate_en` |

## Not covered by assertions

- NFR2 area and NFR3 frequency: synthesis and timing analysis.
- NFR4 scan: the RTL has no scan ports.
- NFR5 heat: not a simulation item.
- Metastability and a button changing off the clock edge.
- Production widths (16, 20, 24 bits).
- No formal proof: assertions are only checked on the simulated stimulus.
