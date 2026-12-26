// SVA for the smart doorbell. Generated table: see ASSERTION_PLAN.md.
// Runs in Verilator on the replayed UVM stimulus (make sva). Icarus does not
// support concurrent assertions.
`timescale 1ns / 1ns
module db_sva #(parameter DB = 8, BL = 8, IDLE = 64, parameter bit LOWPOWER = 0) (
  input logic clk, rst_n, btn_in, led_blink, sleep_led, sync0, sync1, clean, press,
  input logic running, state, gate_en,
  input logic [6:0] seg_out,
  input logic [3:0] count,
  input logic [2:0] stable_cnt, blink_cnt,
  input logic [5:0] idle_cnt
);
  // reference timers, independent of the design's own counters
  int differ, quiet, blink_len, since_rst, since_press;
  wire [3:0] next_count = (count == 4'd9) ? 4'd0 : count + 4'd1;
  bit seen_press;
  always @(posedge clk or negedge rst_n)
    if (!rst_n) begin
      differ <= 0; quiet <= 0; blink_len <= 0; since_rst <= 0;
      since_press <= 0; seen_press <= 0;
    end else begin
      differ    <= (sync1 != clean && differ != DB - 1) ? differ + 1 : 0;
      quiet     <= press ? 0 : (quiet < 1000 ? quiet + 1 : quiet);
      blink_len <= led_blink ? blink_len + 1 : 0;
      since_rst <= since_rst < 1000 ? since_rst + 1 : since_rst;
      since_press <= press ? 0 : (since_press < 1000 ? since_press + 1 : since_press);
      if (press) seen_press <= 1;
    end

  int hits [0:52];

  // Reset: display shows 0 in reset
  a_rst_display: assert property (@(posedge clk) !rst_n |-> seg_out == 7'h3F)
    else $display("SVAFAIL rst_display");
  always @(posedge clk) if (!rst_n) hits[0]++;
  // Reset: count is 0 in reset
  a_rst_count: assert property (@(posedge clk) !rst_n |-> count == 0)
    else $display("SVAFAIL rst_count");
  always @(posedge clk) if (!rst_n) hits[1]++;
  // Reset: blink LED off in reset
  a_rst_blink: assert property (@(posedge clk) !rst_n |-> !led_blink)
    else $display("SVAFAIL rst_blink");
  always @(posedge clk) if (!rst_n) hits[2]++;
  // Reset: sleep LED off in reset
  a_rst_sleep: assert property (@(posedge clk) !rst_n |-> !sleep_led && !state)
    else $display("SVAFAIL rst_sleep");
  always @(posedge clk) if (!rst_n) hits[3]++;
  // Reset: debouncer cleared in reset
  a_rst_debounce: assert property (@(posedge clk) !rst_n |-> !clean && !sync0 && !sync1 && stable_cnt == 0)
    else $display("SVAFAIL rst_debounce");
  always @(posedge clk) if (!rst_n) hits[4]++;
  // Reset: blink and idle timers cleared
  a_rst_timers: assert property (@(posedge clk) !rst_n |-> blink_cnt == 0 && !running && idle_cnt == 0)
    else $display("SVAFAIL rst_timers");
  always @(posedge clk) if (!rst_n) hits[5]++;
  // FR1: button passes two synchroniser flops
  a_sync_2ff: assert property (@(posedge clk) disable iff (!rst_n) since_rst >= 2 |-> sync1 == $past(btn_in, 2))
    else $display("SVAFAIL sync_2ff");
  always @(posedge clk) if (rst_n && (since_rst >= 2)) hits[6]++;
  // FR1: debounced level changes only after 8 stable cycles
  a_clean_needs_8: assert property (@(posedge clk) disable iff (!rst_n) $changed(clean) |-> $past(differ) == DB - 1)
    else $display("SVAFAIL clean_needs_8");
  always @(posedge clk) if (rst_n && ($changed(clean))) hits[7]++;
  // FR1: boundary: the 8th differing cycle is accepted
  a_8_is_accepted: assert property (@(posedge clk) disable iff (!rst_n) differ == DB - 1 && sync1 != clean |=> $changed(clean))
    else $display("SVAFAIL 8_is_accepted");
  always @(posedge clk) if (rst_n && (differ == DB - 1 && sync1 != clean)) hits[8]++;
  // FR1: boundary: fewer than 8 cycles changes nothing
  a_under_8_ignored: assert property (@(posedge clk) disable iff (!rst_n) differ < DB - 1 |=> $stable(clean))
    else $display("SVAFAIL under_8_ignored");
  always @(posedge clk) if (rst_n && (differ < DB - 1)) hits[9]++;
  // FR1: stability count restarts when the input returns
  a_bounce_restarts: assert property (@(posedge clk) disable iff (!rst_n) sync1 == clean |=> stable_cnt == 0)
    else $display("SVAFAIL bounce_restarts");
  always @(posedge clk) if (rst_n && (sync1 == clean)) hits[10]++;
  // FR1: stability count advances while input differs
  a_stable_counts: assert property (@(posedge clk) disable iff (!rst_n) sync1 != clean && stable_cnt != DB - 1 |=> stable_cnt == $past(stable_cnt) + 1'b1)
    else $display("SVAFAIL stable_counts");
  always @(posedge clk) if (rst_n && (sync1 != clean && stable_cnt != DB - 1)) hits[11]++;
  // FR1: a debounced rising edge gives a press pulse
  a_press_on_rise: assert property (@(posedge clk) disable iff (!rst_n) $rose(clean) |-> press)
    else $display("SVAFAIL press_on_rise");
  always @(posedge clk) if (rst_n && ($rose(clean))) hits[12]++;
  // FR1: no press pulse without a rising edge
  a_press_only_on_rise: assert property (@(posedge clk) disable iff (!rst_n) press |-> $rose(clean))
    else $display("SVAFAIL press_only_on_rise");
  always @(posedge clk) if (rst_n && (press)) hits[13]++;
  // FR1: press pulse lasts one cycle
  a_press_one_cycle: assert property (@(posedge clk) disable iff (!rst_n) press |=> !press)
    else $display("SVAFAIL press_one_cycle");
  always @(posedge clk) if (rst_n && (press)) hits[14]++;
  // FR1: releasing the button is not a press
  a_no_press_on_release: assert property (@(posedge clk) disable iff (!rst_n) $fell(clean) |-> !press)
    else $display("SVAFAIL no_press_on_release");
  always @(posedge clk) if (rst_n && ($fell(clean))) hits[15]++;
  // FR1: boundary: presses at least 16 cycles apart
  a_press_spacing: assert property (@(posedge clk) disable iff (!rst_n) press && seen_press |-> since_press >= 2 * DB - 1)
    else $display("SVAFAIL press_spacing");
  always @(posedge clk) if (rst_n && (press && seen_press)) hits[16]++;
  // FR2: count stays within 0..9
  a_count_range: assert property (@(posedge clk) disable iff (!rst_n) 1'b1 |-> count <= 9)
    else $display("SVAFAIL count_range");
  always @(posedge clk) if (rst_n && (1'b1)) hits[17]++;
  // FR2: press adds one
  a_count_up: assert property (@(posedge clk) disable iff (!rst_n) press && count < 9 |=> count == $past(count) + 4'd1)
    else $display("SVAFAIL count_up");
  always @(posedge clk) if (rst_n && (press && count < 9)) hits[18]++;
  // FR2: boundary: 9 wraps to 0
  a_count_wrap: assert property (@(posedge clk) disable iff (!rst_n) press && count == 9 |=> count == 0)
    else $display("SVAFAIL count_wrap");
  always @(posedge clk) if (rst_n && (press && count == 9)) hits[19]++;
  // FR2: no press, no count change
  a_count_hold: assert property (@(posedge clk) disable iff (!rst_n) !press |=> $stable(count))
    else $display("SVAFAIL count_hold");
  always @(posedge clk) if (rst_n && (!press)) hits[20]++;
  // FR3: segments for digit 0
  a_seg_digit_0: assert property (@(posedge clk) disable iff (!rst_n) count == 0 |-> seg_out == 7'h3F)
    else $display("SVAFAIL seg_digit_0");
  always @(posedge clk) if (rst_n && (count == 0)) hits[21]++;
  // FR3: segments for digit 1
  a_seg_digit_1: assert property (@(posedge clk) disable iff (!rst_n) count == 1 |-> seg_out == 7'h06)
    else $display("SVAFAIL seg_digit_1");
  always @(posedge clk) if (rst_n && (count == 1)) hits[22]++;
  // FR3: segments for digit 2
  a_seg_digit_2: assert property (@(posedge clk) disable iff (!rst_n) count == 2 |-> seg_out == 7'h5B)
    else $display("SVAFAIL seg_digit_2");
  always @(posedge clk) if (rst_n && (count == 2)) hits[23]++;
  // FR3: segments for digit 3
  a_seg_digit_3: assert property (@(posedge clk) disable iff (!rst_n) count == 3 |-> seg_out == 7'h4F)
    else $display("SVAFAIL seg_digit_3");
  always @(posedge clk) if (rst_n && (count == 3)) hits[24]++;
  // FR3: segments for digit 4
  a_seg_digit_4: assert property (@(posedge clk) disable iff (!rst_n) count == 4 |-> seg_out == 7'h66)
    else $display("SVAFAIL seg_digit_4");
  always @(posedge clk) if (rst_n && (count == 4)) hits[25]++;
  // FR3: segments for digit 5
  a_seg_digit_5: assert property (@(posedge clk) disable iff (!rst_n) count == 5 |-> seg_out == 7'h6D)
    else $display("SVAFAIL seg_digit_5");
  always @(posedge clk) if (rst_n && (count == 5)) hits[26]++;
  // FR3: segments for digit 6
  a_seg_digit_6: assert property (@(posedge clk) disable iff (!rst_n) count == 6 |-> seg_out == 7'h7D)
    else $display("SVAFAIL seg_digit_6");
  always @(posedge clk) if (rst_n && (count == 6)) hits[27]++;
  // FR3: segments for digit 7
  a_seg_digit_7: assert property (@(posedge clk) disable iff (!rst_n) count == 7 |-> seg_out == 7'h07)
    else $display("SVAFAIL seg_digit_7");
  always @(posedge clk) if (rst_n && (count == 7)) hits[28]++;
  // FR3: segments for digit 8
  a_seg_digit_8: assert property (@(posedge clk) disable iff (!rst_n) count == 8 |-> seg_out == 7'h7F)
    else $display("SVAFAIL seg_digit_8");
  always @(posedge clk) if (rst_n && (count == 8)) hits[29]++;
  // FR3: segments for digit 9
  a_seg_digit_9: assert property (@(posedge clk) disable iff (!rst_n) count == 9 |-> seg_out == 7'h6F)
    else $display("SVAFAIL seg_digit_9");
  always @(posedge clk) if (rst_n && (count == 9)) hits[30]++;
  // FR3: display is never blank
  a_seg_never_blank: assert property (@(posedge clk) disable iff (!rst_n) 1'b1 |-> seg_out != 0)
    else $display("SVAFAIL seg_never_blank");
  always @(posedge clk) if (rst_n && (1'b1)) hits[31]++;
  // FR3: display changes only with the count
  a_seg_follows_count: assert property (@(posedge clk) disable iff (!rst_n) $stable(count) |-> $stable(seg_out))
    else $display("SVAFAIL seg_follows_count");
  always @(posedge clk) if (rst_n && ($stable(count))) hits[32]++;
  // FR4: press lights the LED next cycle
  a_blink_start: assert property (@(posedge clk) disable iff (!rst_n) press |=> led_blink)
    else $display("SVAFAIL blink_start");
  always @(posedge clk) if (rst_n && (press)) hits[33]++;
  // FR4: LED lights only because of a press
  a_blink_only_press: assert property (@(posedge clk) disable iff (!rst_n) $rose(led_blink) |-> $past(press))
    else $display("SVAFAIL blink_only_press");
  always @(posedge clk) if (rst_n && ($rose(led_blink))) hits[34]++;
  // FR4: boundary: LED stays on exactly 8 cycles
  a_blink_exact_len: assert property (@(posedge clk) disable iff (!rst_n) $fell(led_blink) |-> blink_len == BL)
    else $display("SVAFAIL blink_exact_len");
  always @(posedge clk) if (rst_n && ($fell(led_blink))) hits[35]++;
  // FR4: LED never longer than 8 cycles
  a_blink_max_len: assert property (@(posedge clk) disable iff (!rst_n) led_blink |-> blink_len < BL)
    else $display("SVAFAIL blink_max_len");
  always @(posedge clk) if (rst_n && (led_blink)) hits[36]++;
  // FR4: LED matches the blink timer state
  a_blink_running: assert property (@(posedge clk) disable iff (!rst_n) 1'b1 |-> led_blink == running)
    else $display("SVAFAIL blink_running");
  always @(posedge clk) if (rst_n && (1'b1)) hits[37]++;
  // FR5: boundary: awake while idle time is under 64
  a_no_early_sleep: assert property (@(posedge clk) disable iff (!rst_n) quiet < IDLE |-> !sleep_led)
    else $display("SVAFAIL no_early_sleep");
  always @(posedge clk) if (rst_n && (quiet < IDLE)) hits[38]++;
  // FR5: boundary: asleep once idle time reaches 64
  a_sleeps_on_time: assert property (@(posedge clk) disable iff (!rst_n) quiet >= IDLE |-> sleep_led)
    else $display("SVAFAIL sleeps_on_time");
  always @(posedge clk) if (rst_n && (quiet >= IDLE)) hits[39]++;
  // FR5: sleep LED rises exactly at the timeout
  a_sleep_rise_exact: assert property (@(posedge clk) disable iff (!rst_n) $rose(sleep_led) |-> quiet == IDLE)
    else $display("SVAFAIL sleep_rise_exact");
  always @(posedge clk) if (rst_n && ($rose(sleep_led))) hits[40]++;
  // FR5: press restarts the idle timer
  a_press_clears_idle: assert property (@(posedge clk) disable iff (!rst_n) press |=> idle_cnt == 0)
    else $display("SVAFAIL press_clears_idle");
  always @(posedge clk) if (rst_n && (press)) hits[41]++;
  // FR5: idle timer advances when awake and quiet
  a_idle_timer_counts: assert property (@(posedge clk) disable iff (!rst_n) !press && !state && idle_cnt != IDLE - 1 |=> idle_cnt == $past(idle_cnt) + 1'b1)
    else $display("SVAFAIL idle_timer_counts");
  always @(posedge clk) if (rst_n && (!press && !state && idle_cnt != IDLE - 1)) hits[42]++;
  // FR5: boundary: idle timer does not wrap
  a_idle_timer_no_wrap: assert property (@(posedge clk) disable iff (!rst_n) !press && idle_cnt == IDLE - 1 |=> $stable(idle_cnt))
    else $display("SVAFAIL idle_timer_no_wrap");
  always @(posedge clk) if (rst_n && (!press && idle_cnt == IDLE - 1)) hits[43]++;
  // FR5: only a press can end sleep
  a_stays_asleep: assert property (@(posedge clk) disable iff (!rst_n) sleep_led && !press |=> sleep_led)
    else $display("SVAFAIL stays_asleep");
  always @(posedge clk) if (rst_n && (sleep_led && !press)) hits[44]++;
  // FR6: press wakes the chip
  a_wake_on_press: assert property (@(posedge clk) disable iff (!rst_n) sleep_led && press |=> !sleep_led)
    else $display("SVAFAIL wake_on_press");
  always @(posedge clk) if (rst_n && (sleep_led && press)) hits[45]++;
  // FR6: the waking press is counted
  a_wake_press_counted: assert property (@(posedge clk) disable iff (!rst_n) sleep_led && press |=> count == $past(next_count))
    else $display("SVAFAIL wake_press_counted");
  always @(posedge clk) if (rst_n && (sleep_led && press)) hits[46]++;
  // FR6: the waking press blinks the LED
  a_wake_press_blinks: assert property (@(posedge clk) disable iff (!rst_n) sleep_led && press |=> led_blink)
    else $display("SVAFAIL wake_press_blinks");
  always @(posedge clk) if (rst_n && (sleep_led && press)) hits[47]++;
  // FR6: sleep ends only after a press
  a_no_wake_alone: assert property (@(posedge clk) disable iff (!rst_n) $fell(sleep_led) |-> $past(press))
    else $display("SVAFAIL no_wake_alone");
  always @(posedge clk) if (rst_n && ($fell(sleep_led))) hits[48]++;
  // FR7: sleep LED matches the FSM state
  a_sleep_led_state: assert property (@(posedge clk) disable iff (!rst_n) 1'b1 |-> sleep_led == state)
    else $display("SVAFAIL sleep_led_state");
  always @(posedge clk) if (rst_n && (1'b1)) hits[49]++;
  // FR7: display unchanged while asleep
  a_frozen_in_sleep: assert property (@(posedge clk) disable iff (!rst_n) sleep_led && !press |=> $stable(seg_out))
    else $display("SVAFAIL frozen_in_sleep");
  always @(posedge clk) if (rst_n && (sleep_led && !press)) hits[50]++;
  // NFR1: clock gate closed while asleep (low-power)
  a_gate_closed: assert property (@(posedge clk) disable iff (!rst_n) LOWPOWER && sleep_led && !press |-> !gate_en)
    else $display("SVAFAIL gate_closed");
  always @(posedge clk) if (rst_n && (LOWPOWER && sleep_led && !press)) hits[51]++;
  // NFR1: clock gate open while awake (low-power)
  a_gate_open: assert property (@(posedge clk) disable iff (!rst_n) LOWPOWER && !sleep_led |-> gate_en)
    else $display("SVAFAIL gate_open");
  always @(posedge clk) if (rst_n && (LOWPOWER && !sleep_led)) hits[52]++;

  final begin
    $display("SVAHIT rst_display %0d", hits[0]);
    $display("SVAHIT rst_count %0d", hits[1]);
    $display("SVAHIT rst_blink %0d", hits[2]);
    $display("SVAHIT rst_sleep %0d", hits[3]);
    $display("SVAHIT rst_debounce %0d", hits[4]);
    $display("SVAHIT rst_timers %0d", hits[5]);
    $display("SVAHIT sync_2ff %0d", hits[6]);
    $display("SVAHIT clean_needs_8 %0d", hits[7]);
    $display("SVAHIT 8_is_accepted %0d", hits[8]);
    $display("SVAHIT under_8_ignored %0d", hits[9]);
    $display("SVAHIT bounce_restarts %0d", hits[10]);
    $display("SVAHIT stable_counts %0d", hits[11]);
    $display("SVAHIT press_on_rise %0d", hits[12]);
    $display("SVAHIT press_only_on_rise %0d", hits[13]);
    $display("SVAHIT press_one_cycle %0d", hits[14]);
    $display("SVAHIT no_press_on_release %0d", hits[15]);
    $display("SVAHIT press_spacing %0d", hits[16]);
    $display("SVAHIT count_range %0d", hits[17]);
    $display("SVAHIT count_up %0d", hits[18]);
    $display("SVAHIT count_wrap %0d", hits[19]);
    $display("SVAHIT count_hold %0d", hits[20]);
    $display("SVAHIT seg_digit_0 %0d", hits[21]);
    $display("SVAHIT seg_digit_1 %0d", hits[22]);
    $display("SVAHIT seg_digit_2 %0d", hits[23]);
    $display("SVAHIT seg_digit_3 %0d", hits[24]);
    $display("SVAHIT seg_digit_4 %0d", hits[25]);
    $display("SVAHIT seg_digit_5 %0d", hits[26]);
    $display("SVAHIT seg_digit_6 %0d", hits[27]);
    $display("SVAHIT seg_digit_7 %0d", hits[28]);
    $display("SVAHIT seg_digit_8 %0d", hits[29]);
    $display("SVAHIT seg_digit_9 %0d", hits[30]);
    $display("SVAHIT seg_never_blank %0d", hits[31]);
    $display("SVAHIT seg_follows_count %0d", hits[32]);
    $display("SVAHIT blink_start %0d", hits[33]);
    $display("SVAHIT blink_only_press %0d", hits[34]);
    $display("SVAHIT blink_exact_len %0d", hits[35]);
    $display("SVAHIT blink_max_len %0d", hits[36]);
    $display("SVAHIT blink_running %0d", hits[37]);
    $display("SVAHIT no_early_sleep %0d", hits[38]);
    $display("SVAHIT sleeps_on_time %0d", hits[39]);
    $display("SVAHIT sleep_rise_exact %0d", hits[40]);
    $display("SVAHIT press_clears_idle %0d", hits[41]);
    $display("SVAHIT idle_timer_counts %0d", hits[42]);
    $display("SVAHIT idle_timer_no_wrap %0d", hits[43]);
    $display("SVAHIT stays_asleep %0d", hits[44]);
    $display("SVAHIT wake_on_press %0d", hits[45]);
    $display("SVAHIT wake_press_counted %0d", hits[46]);
    $display("SVAHIT wake_press_blinks %0d", hits[47]);
    $display("SVAHIT no_wake_alone %0d", hits[48]);
    $display("SVAHIT sleep_led_state %0d", hits[49]);
    $display("SVAHIT frozen_in_sleep %0d", hits[50]);
    $display("SVAHIT gate_closed %0d", hits[51]);
    $display("SVAHIT gate_open %0d", hits[52]);
  end
endmodule : db_sva

`ifdef LOWPOWER
bind doorbell_top_lowpower db_sva #(.LOWPOWER(1)) u_sva (
    .gate_en(u_icg.en_latched),
`else
bind doorbell_top db_sva u_sva (
    .gate_en(1'b1),
`endif
    .clk, .rst_n, .btn_in, .seg_out, .led_blink, .sleep_led,
    .sync0(u_debounce.btn_sync_0), .sync1(u_debounce.btn_sync_1),
    .clean(btn_clean), .press(press_pulse), .stable_cnt(u_debounce.stable_cnt),
    .count(count_val), .blink_cnt(u_blink.cnt), .running(u_blink.running),
    .idle_cnt(u_sleep.idle_cnt), .state(u_sleep.state));
