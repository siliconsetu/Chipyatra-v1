// UVM testbench for the Chip Yatra smart doorbell (IVL_UVM on Icarus Verilog)
`timescale 1ns / 1ns
package db_pkg;
  import ivl_uvm_pkg::*;
  `include "uvm_macros.svh"

  // Must match the parameters in tb_top.sv
  localparam int DB_CYCLES    = 8;   // 2^DEBOUNCE_BITS
  localparam int BLINK_CYCLES = 8;   // 2^BLINK_BITS
  localparam int SETTLE       = 14;  // low time before outputs are checked
  localparam int LONG_IDLE    = 90;  // more than 2^IDLE_BITS
  localparam int IDLE_CYCLES  = 64;  // 2^IDLE_BITS
  localparam int MARGIN       = 6;   // for the level check; the exact time is checked too
  // cycles from the event the monitor sees to sleep_led rising (2^IDLE_BITS plus pipeline)
  localparam int TIMEOUT_AFTER_PRESS = IDLE_CYCLES + 3;
  localparam int TIMEOUT_AFTER_RESET = IDLE_CYCLES;

  typedef enum { PRESS, GLITCH, IDLE, RESET, DROPOUT, QUICK } db_kind_e;

  // Stimulus: what the driver does to the button
  class db_item extends uvm_sequence_item;
    db_kind_e kind;
    int bounces;  // bounces before the level settles (PRESS)
    int width;    // PRESS: hold cycles. GLITCH: pulse cycles. RESET: >0 holds the button
    int gap;      // PRESS: extra low cycles afterwards
    `uvm_object_utils(db_item)
    function new(string name = "db_item");
      super.new(name);
    endfunction : new
  endclass : db_item

  // Observation: what the monitor saw on the pins
  class db_obs extends uvm_sequence_item;
    int       presses;    // real (debounced) presses since the last observation
    int       blinks;     // led_blink pulses since the last observation
    int       blink_len;  // length of the last led_blink pulse
    bit       in_reset;    // sampled while rst_n is low
    int       since_press; // cycles since the last press or reset
    bit [6:0] seg;
    bit       sleep;
    int       rises;       // rising edges on the raw button
    int       high_len;    // longest time the raw button stayed high
    int       gap;         // cycles since the previous press (0 = first)
    bit       was_asleep;  // sleep_led just before the press or reset
    bit       held;        // button down during reset
    bit       was_blinking;// led_blink just before the reset
    int       dip;         // longest low run while the press was still held
    int       release_len; // low time between two presses in one observation
    bit       sleep_event; // sent at the moment sleep_led rises
    `uvm_object_utils(db_obs)
    function new(string name = "db_obs");
      super.new(name);
    endfunction : new
  endclass : db_obs

  class db_sequencer extends uvm_sequencer #(db_item);
    `uvm_component_utils(db_sequencer)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
  endclass : db_sequencer

  class db_driver extends uvm_driver #(db_item);
    virtual db_if vif;
    db_item item;
    `uvm_component_utils(db_driver)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Change the button on the falling edge, then wait n cycles
    task level(bit v, int n);
      vif.btn_in <= v;
      repeat (n) @(negedge vif.clk);
    endtask : level

    task run_phase(uvm_phase phase);
      int n;
      int w;
      db_kind_e k;
      db_item it;
      int g;
      vif.btn_in <= 1'b0;
      @(posedge vif.rst_n);
      @(negedge vif.clk);
      forever begin : drive
        this.seq_item_port.get_next_item(item);
        it = item;  // local handle: Icarus limit
        k = it.kind;
        n = it.bounces;
        w = it.width;
        g = it.gap;
        case (k)
          PRESS: begin
            repeat (n) begin
              this.level(1'b1, 2);
              this.level(1'b0, 1);
            end
            this.level(1'b1, w);
            repeat (n) begin
              this.level(1'b0, 2);
              this.level(1'b1, 1);
            end
            this.level(1'b0, SETTLE + 4 + g);
          end
          GLITCH: begin
            this.level(1'b1, w);
            this.level(1'b0, SETTLE + 4);
          end
          DROPOUT: begin  // contact opens for w cycles while held
            this.level(1'b1, 14);
            this.level(1'b0, w);
            this.level(1'b1, 14);
            this.level(1'b0, SETTLE + 4);
          end
          QUICK: begin    // two presses, w cycles of release between them
            this.level(1'b1, 12);
            this.level(1'b0, w);
            this.level(1'b1, 12);
            this.level(1'b0, SETTLE + 4);
          end
          RESET: if (w == 2) begin  // reset while the LED is blinking
            this.level(1'b1, 13);
            vif.rst_n <= 1'b0;
            this.level(1'b0, 4);
            vif.rst_n <= 1'b1;
            this.level(1'b0, SETTLE + 4);
          end else begin
            if (w > 0) this.level(1'b1, 4);
            vif.rst_n <= 1'b0;
            this.level(w > 0, 4);
            vif.rst_n <= 1'b1;
            if (w > 0) this.level(1'b1, 16);
            this.level(1'b0, SETTLE + 4);
          end
          default: this.level(1'b0, LONG_IDLE + 10);
        endcase
        this.seq_item_port.item_done();
      end : drive
    endtask : run_phase
  endclass : db_driver

  // Uses only the pins. It has its own model of "what counts as a press".
  class db_monitor extends uvm_monitor;
    virtual db_if vif;
    uvm_analysis_port #(db_obs) aport;
    `uvm_component_utils(db_monitor)
    function new(string name, uvm_component parent);
      super.new(name, parent);
      aport = new("aport", this);
    endfunction : new

    task run_phase(uvm_phase phase);
      db_obs o;
      bit clean, pending, led_prev;
      int diff, low, presses, blinks, len, last_len, since;
      int rises, high, high_max, gap;
      bit raw_prev, sleep_prev, was_asleep, seen_press;
      int low_run, dip, rel;
      clean = 0; pending = 0; led_prev = 0;
      diff = 0; low = 0; presses = 0; blinks = 0; len = 0; last_len = 0; since = 0;
      rises = 0; high = 0; high_max = 0; gap = 0;
      raw_prev = 0; sleep_prev = 0; was_asleep = 0; seen_press = 0;
      low_run = 0; dip = 0; rel = 0;
      @(posedge vif.rst_n);
      forever begin : sample
        @(negedge vif.clk);
        if (vif.rst_n !== 1'b1) begin
          // one observation per reset, taken while reset is active
          o = db_obs::type_id::create("o");
          o.in_reset = 1;
          o.was_blinking = led_prev;
          o.was_asleep = sleep_prev;
          o.held = (vif.btn_in === 1'b1);
          o.seg = vif.seg_out;
          o.sleep = vif.sleep_led;
          o.blinks = (vif.led_blink === 1'b1);
          aport.write(o);
          clean = 0; pending = 0; led_prev = 0;
          diff = 0; low = 0; presses = 0; blinks = 0; len = 0; since = 0;
          rises = 0; high = 0; high_max = 0; gap = 0;
          raw_prev = 0; sleep_prev = 0; was_asleep = 0; seen_press = 0;
          low_run = 0; dip = 0; rel = 0;
          @(posedge vif.rst_n);
          continue;
        end
        since = since + 1;
        if (vif.btn_in !== clean) begin
          diff = diff + 1;
          if (diff == DB_CYCLES) begin
            clean = vif.btn_in;
            diff = 0;
            if (clean) begin
              presses = presses + 1;
              gap = seen_press ? since : 0;
              was_asleep = (vif.sleep_led === 1'b1);
              seen_press = 1;
              since = 0;
            end
          end
        end else diff = 0;

        if (vif.led_blink === 1'b1) begin
          if (!led_prev) blinks = blinks + 1;
          len = len + 1;
        end else begin
          if (led_prev) last_len = len;
          len = 0;
        end
        led_prev = (vif.led_blink === 1'b1);

        if (vif.sleep_led === 1'b1 && !sleep_prev) begin
          o = db_obs::type_id::create("o");
          o.sleep_event = 1;
          o.since_press = since;
          o.gap = gap;  // non-zero while a press is still in the pipeline
          o.sleep = 1;
          o.presses = seen_press;  // any press since reset?
          aport.write(o);
        end
        if (vif.btn_in === 1'b1) begin
          if (!raw_prev && rises > 0) begin
            if (clean && low_run > dip) dip = low_run;
            if (!clean) rel = low_run;
          end
          low_run = 0;
        end else low_run = low_run + 1;
        sleep_prev = (vif.sleep_led === 1'b1);
        if (vif.btn_in === 1'b1) begin
          if (!raw_prev) rises = rises + 1;
          high = high + 1;
          if (high > high_max) high_max = high;
        end else high = 0;
        raw_prev = (vif.btn_in === 1'b1);

        if (vif.btn_in === 1'b1) begin
          low = 0;
          pending = 1;
        end else low = low + 1;

        if ((pending && low == SETTLE) || low == LONG_IDLE) begin
          o = db_obs::type_id::create("o");
          o.presses = presses;
          o.blinks = blinks;
          o.blink_len = last_len;
          o.since_press = since;
          o.seg = vif.seg_out;
          o.sleep = vif.sleep_led;
          o.rises = rises;
          o.high_len = high_max;
          o.gap = gap;
          o.was_asleep = was_asleep;
          o.dip = dip;
          o.release_len = rel;
          aport.write(o);
          dip = 0; rel = 0; low_run = 0;
          rises = 0; high_max = 0; gap = 0; was_asleep = 0;
          presses = 0;
          blinks = 0;
          pending = 0;
        end
      end : sample
    endtask : run_phase
  endclass : db_monitor

  class db_scoreboard extends uvm_scoreboard;
    uvm_analysis_imp #(db_obs, db_scoreboard) in_export;
    int count, checks, fails, total_presses, resets;
    `uvm_component_utils(db_scoreboard)
    function new(string name, uvm_component parent);
      super.new(name, parent);
      in_export = new("in_export", this);
    endfunction : new

    function bit [6:0] seg_of(int d);
      case (d)
        0: return 7'b0111111;
        1: return 7'b0000110;
        2: return 7'b1011011;
        3: return 7'b1001111;
        4: return 7'b1100110;
        5: return 7'b1101101;
        6: return 7'b1111101;
        7: return 7'b0000111;
        8: return 7'b1111111;
        default: return 7'b1101111;
      endcase
    endfunction : seg_of

    function void check(bit ok, string what);
      checks = checks + 1;
      if (!ok) begin
        fails = fails + 1;
        `uvm_error("SB", $sformatf("press #%0d: %s", total_presses, what))
      end
    endfunction : check

    function void write(db_obs t);
      int p, b, len, d, since;
      if (t.sleep_event) begin
        d = (t.presses > 0) ? TIMEOUT_AFTER_PRESS : TIMEOUT_AFTER_RESET;
        // a press the DUT has not seen yet: time from the press before it
        this.check(t.since_press == d ||
                   (t.since_press <= 3 && t.since_press + t.gap == TIMEOUT_AFTER_PRESS),
                   $sformatf("FR5 timeout: asleep after %0d cycles, expected %0d", t.since_press, d));
        return;
      end
      if (t.in_reset) begin
        resets = resets + 1;
        count = 0;
        this.check(t.seg === this.seg_of(0), "reset: display is not 0");
        this.check(t.blinks == 0, "reset: blink LED is on");
        this.check(t.sleep === 1'b0, "reset: sleep LED is on");
        return;
      end
      since = t.since_press;
      p = t.presses;
      b = t.blinks;
      len = t.blink_len;
      total_presses = total_presses + p;
      count = (count + p) % 10;
      this.check(t.seg === this.seg_of(count),
                 $sformatf("FR2/FR3 display: expected %0d (%b), got %b", count, this.seg_of(count), t.seg));
      this.check(b == p, $sformatf("FR4 blink: expected %0d pulse(s), got %0d", p, b));
      if (p == 1 && b == 1)
        this.check(len == BLINK_CYCLES, $sformatf("FR4 blink length: %0d cycles", len));
      if (since > IDLE_CYCLES + MARGIN)
        this.check(t.sleep === 1'b1, "FR5: not asleep after the idle timeout");
      else if (since < IDLE_CYCLES - MARGIN)
        this.check(t.sleep === 1'b0, "FR6: asleep although there was recent activity");
      // follow the DUT after a mismatch, so one bug is reported once
      for (d = 0; d < 10; d++)
        if (t.seg === this.seg_of(d)) count = d;
    endfunction : write

    function void report_phase(uvm_phase phase);
      `uvm_info("SB", $sformatf("DOORBELL: %s (%0d checks, %0d failed, %0d presses)",
                (fails == 0 && checks > 0) ? "PASS" : "FAIL",
                checks, fails, total_presses), UVM_NONE)
    endfunction : report_phase
  endclass : db_scoreboard

  localparam int NBINS = 137;
  int cov_hits [0:NBINS-1];  // package level: Icarus limit on arrays in classes

  // Functional coverage from docs/spec.md, sampled from the monitor
  class db_coverage extends uvm_subscriber #(db_obs);
    int last_d, wraps, presses_since_reset;
    bit after_reset;
    `uvm_component_utils(db_coverage)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    function int digit_of(bit [6:0] seg);
      case (seg)
        7'b0111111: return 0;
        7'b0000110: return 1;
        7'b1011011: return 2;
        7'b1001111: return 3;
        7'b1100110: return 4;
        7'b1101101: return 5;
        7'b1111101: return 6;
        7'b0000111: return 7;
        7'b1111111: return 8;
        7'b1101111: return 9;
        default: return -1;
      endcase
    endfunction : digit_of

    function void write(db_obs t);
      int p, d;
      p = t.presses;
      d = this.digit_of(t.seg);
      if (t.sleep_event) begin
        if (t.sleep_event && t.presses > 0) cov_hits[77]++;
        if (t.sleep_event && t.presses == 0) cov_hits[78]++;
        return;
      end
      if (p == 1 && last_d == 9 && d == 0) wraps = wraps + 1;
      if (p == 1 && t.rises == 1) cov_hits[0]++;  // FR1 press_clean
      if (p == 1 && t.rises >= 2 && t.rises <= 3) cov_hits[1]++;  // FR1 press_bounce_1_2
      if (p == 1 && t.rises >= 4 && t.rises <= 6) cov_hits[2]++;  // FR1 press_bounce_3_5
      if (p == 1 && t.rises >= 7) cov_hits[3]++;  // FR1 press_bounce_6_plus
      if ((p == 0 && t.rises > 0 && !t.in_reset) && t.high_len == 1) cov_hits[4]++;  // FR1 glitch_width_1
      if ((p == 0 && t.rises > 0 && !t.in_reset) && t.high_len == 2) cov_hits[5]++;  // FR1 glitch_width_2
      if ((p == 0 && t.rises > 0 && !t.in_reset) && t.high_len == 3) cov_hits[6]++;  // FR1 glitch_width_3
      if ((p == 0 && t.rises > 0 && !t.in_reset) && t.high_len == 4) cov_hits[7]++;  // FR1 glitch_width_4
      if ((p == 0 && t.rises > 0 && !t.in_reset) && t.high_len == 5) cov_hits[8]++;  // FR1 glitch_width_5
      if ((p == 0 && t.rises > 0 && !t.in_reset) && t.high_len == 6) cov_hits[9]++;  // FR1 glitch_width_6
      if ((p == 0 && t.rises > 0 && !t.in_reset) && t.high_len == 7) cov_hits[10]++;  // FR1 glitch_width_7
      if (p == 1 && t.high_len == 8) cov_hits[11]++;  // FR1 press_width_8_min
      if (p == 1 && t.high_len == 9) cov_hits[12]++;  // FR1 press_width_9
      if (p == 1 && t.high_len >= 10 && t.high_len <= 64) cov_hits[13]++;  // FR1 press_hold_10_to_64
      if (p == 1 && t.high_len > 64) cov_hits[14]++;  // FR1 press_hold_over_64
      if (d == 0) cov_hits[15]++;  // FR2_FR3 digit_0_shown
      if (d == 1) cov_hits[16]++;  // FR2_FR3 digit_1_shown
      if (d == 2) cov_hits[17]++;  // FR2_FR3 digit_2_shown
      if (d == 3) cov_hits[18]++;  // FR2_FR3 digit_3_shown
      if (d == 4) cov_hits[19]++;  // FR2_FR3 digit_4_shown
      if (d == 5) cov_hits[20]++;  // FR2_FR3 digit_5_shown
      if (d == 6) cov_hits[21]++;  // FR2_FR3 digit_6_shown
      if (d == 7) cov_hits[22]++;  // FR2_FR3 digit_7_shown
      if (d == 8) cov_hits[23]++;  // FR2_FR3 digit_8_shown
      if (d == 9) cov_hits[24]++;  // FR2_FR3 digit_9_shown
      if (p == 1 && last_d == 9 && d == 0) cov_hits[25]++;  // FR2_FR3 wrap_9_to_0
      if (p == 1 && last_d == 9 && d == 0 && wraps >= 2) cov_hits[26]++;  // FR2_FR3 second_wrap
      if (p == 1 && t.blinks == 1 && t.blink_len == BLINK_CYCLES) cov_hits[27]++;  // FR4 blink_full_length
      if ((p == 0 && t.rises > 0 && !t.in_reset) && t.blinks == 0) cov_hits[28]++;  // FR4 no_blink_on_glitch
      if (!t.in_reset && p == 0 && t.rises == 0 && t.sleep && presses_since_reset > 0) cov_hits[29]++;  // FR5 sleep_after_press
      if (!t.in_reset && t.sleep && presses_since_reset == 0) cov_hits[30]++;  // FR5 sleep_with_no_press_since_reset
      if (p == 1 && t.high_len > 80 && t.sleep) cov_hits[31]++;  // FR5 sleep_during_long_hold
      if (p == 1 && t.gap > 0 && t.gap < 32) cov_hits[32]++;  // FR5 gap_short_stays_awake
      if (p == 1 && t.gap >= 32 && t.gap < 48 && !t.was_asleep) cov_hits[33]++;  // FR5 gap_medium_stays_awake
      if (p == 1 && t.gap >= 48 && t.gap < 64 && !t.was_asleep) cov_hits[34]++;  // FR5 gap_near_timeout_awake
      if (p == 1 && t.gap >= 65 && t.gap < 80 && t.was_asleep) cov_hits[35]++;  // FR5 gap_just_past_timeout
      if (!t.in_reset && t.sleep && d == 0) cov_hits[36]++;  // FR5 sleep_holding_digit_0
      if (!t.in_reset && t.sleep && d == 1) cov_hits[37]++;  // FR5 sleep_holding_digit_1
      if (!t.in_reset && t.sleep && d == 2) cov_hits[38]++;  // FR5 sleep_holding_digit_2
      if (!t.in_reset && t.sleep && d == 3) cov_hits[39]++;  // FR5 sleep_holding_digit_3
      if (!t.in_reset && t.sleep && d == 4) cov_hits[40]++;  // FR5 sleep_holding_digit_4
      if (!t.in_reset && t.sleep && d == 5) cov_hits[41]++;  // FR5 sleep_holding_digit_5
      if (!t.in_reset && t.sleep && d == 6) cov_hits[42]++;  // FR5 sleep_holding_digit_6
      if (!t.in_reset && t.sleep && d == 7) cov_hits[43]++;  // FR5 sleep_holding_digit_7
      if (!t.in_reset && t.sleep && d == 8) cov_hits[44]++;  // FR5 sleep_holding_digit_8
      if (!t.in_reset && t.sleep && d == 9) cov_hits[45]++;  // FR5 sleep_holding_digit_9
      if (p == 1 && t.was_asleep && last_d == 0) cov_hits[46]++;  // FR6 wake_from_digit_0
      if (p == 1 && t.was_asleep && last_d == 1) cov_hits[47]++;  // FR6 wake_from_digit_1
      if (p == 1 && t.was_asleep && last_d == 2) cov_hits[48]++;  // FR6 wake_from_digit_2
      if (p == 1 && t.was_asleep && last_d == 3) cov_hits[49]++;  // FR6 wake_from_digit_3
      if (p == 1 && t.was_asleep && last_d == 4) cov_hits[50]++;  // FR6 wake_from_digit_4
      if (p == 1 && t.was_asleep && last_d == 5) cov_hits[51]++;  // FR6 wake_from_digit_5
      if (p == 1 && t.was_asleep && last_d == 6) cov_hits[52]++;  // FR6 wake_from_digit_6
      if (p == 1 && t.was_asleep && last_d == 7) cov_hits[53]++;  // FR6 wake_from_digit_7
      if (p == 1 && t.was_asleep && last_d == 8) cov_hits[54]++;  // FR6 wake_from_digit_8
      if (p == 1 && t.was_asleep && last_d == 9) cov_hits[55]++;  // FR6 wake_from_digit_9
      if (p == 1 && t.was_asleep && t.rises > 1) cov_hits[56]++;  // FR6 wake_by_bouncy_press
      if ((p == 0 && t.rises > 0 && !t.in_reset) && t.sleep) cov_hits[57]++;  // FR6 glitch_while_asleep
      if (!t.in_reset && t.sleep) cov_hits[58]++;  // FR7 sleep_led_on
      if (p == 1 && t.was_asleep && !t.sleep) cov_hits[59]++;  // FR7 sleep_led_off_after_wake
      if (t.in_reset && last_d == 0) cov_hits[60]++;  // RESET at_count_0
      if (t.in_reset && last_d != 0) cov_hits[61]++;  // RESET at_nonzero_count
      if (t.in_reset && t.was_asleep) cov_hits[62]++;  // RESET while_asleep
      if (t.in_reset && !t.was_asleep) cov_hits[63]++;  // RESET while_awake
      if (t.in_reset && t.held) cov_hits[64]++;  // RESET with_button_held
      if (p == 1 && after_reset) cov_hits[65]++;  // RESET press_after_reset
      if (p == 1 && t.dip == 1) cov_hits[66]++;  // FR1 dropout_1_while_held
      if (p == 1 && t.dip == 2) cov_hits[67]++;  // FR1 dropout_2_while_held
      if (p == 1 && t.dip == 3) cov_hits[68]++;  // FR1 dropout_3_while_held
      if (p == 1 && t.dip == 4) cov_hits[69]++;  // FR1 dropout_4_while_held
      if (p == 1 && t.dip == 5) cov_hits[70]++;  // FR1 dropout_5_while_held
      if (p == 1 && t.dip == 6) cov_hits[71]++;  // FR1 dropout_6_while_held
      if (p == 1 && t.dip == 7) cov_hits[72]++;  // FR1 dropout_7_while_held
      if (p == 2 && t.release_len == 8) cov_hits[73]++;  // FR1 two_presses_release_8
      if (p == 2 && t.release_len == 9) cov_hits[74]++;  // FR1 two_presses_release_9
      if (p == 1 && t.was_asleep && t.blinks == 1) cov_hits[75]++;  // FR4 blink_on_wake_press
      if (t.in_reset && t.was_blinking) cov_hits[76]++;  // RESET while_blinking
      if (p == 1 && last_d == 0 && t.rises == 1) cov_hits[79]++;  // X_DIGIT_PRESS from_0_clean
      if (p == 1 && last_d == 0 && t.rises > 1) cov_hits[80]++;  // X_DIGIT_PRESS from_0_bouncy
      if (p == 1 && last_d == 1 && t.rises == 1) cov_hits[81]++;  // X_DIGIT_PRESS from_1_clean
      if (p == 1 && last_d == 1 && t.rises > 1) cov_hits[82]++;  // X_DIGIT_PRESS from_1_bouncy
      if (p == 1 && last_d == 2 && t.rises == 1) cov_hits[83]++;  // X_DIGIT_PRESS from_2_clean
      if (p == 1 && last_d == 2 && t.rises > 1) cov_hits[84]++;  // X_DIGIT_PRESS from_2_bouncy
      if (p == 1 && last_d == 3 && t.rises == 1) cov_hits[85]++;  // X_DIGIT_PRESS from_3_clean
      if (p == 1 && last_d == 3 && t.rises > 1) cov_hits[86]++;  // X_DIGIT_PRESS from_3_bouncy
      if (p == 1 && last_d == 4 && t.rises == 1) cov_hits[87]++;  // X_DIGIT_PRESS from_4_clean
      if (p == 1 && last_d == 4 && t.rises > 1) cov_hits[88]++;  // X_DIGIT_PRESS from_4_bouncy
      if (p == 1 && last_d == 5 && t.rises == 1) cov_hits[89]++;  // X_DIGIT_PRESS from_5_clean
      if (p == 1 && last_d == 5 && t.rises > 1) cov_hits[90]++;  // X_DIGIT_PRESS from_5_bouncy
      if (p == 1 && last_d == 6 && t.rises == 1) cov_hits[91]++;  // X_DIGIT_PRESS from_6_clean
      if (p == 1 && last_d == 6 && t.rises > 1) cov_hits[92]++;  // X_DIGIT_PRESS from_6_bouncy
      if (p == 1 && last_d == 7 && t.rises == 1) cov_hits[93]++;  // X_DIGIT_PRESS from_7_clean
      if (p == 1 && last_d == 7 && t.rises > 1) cov_hits[94]++;  // X_DIGIT_PRESS from_7_bouncy
      if (p == 1 && last_d == 8 && t.rises == 1) cov_hits[95]++;  // X_DIGIT_PRESS from_8_clean
      if (p == 1 && last_d == 8 && t.rises > 1) cov_hits[96]++;  // X_DIGIT_PRESS from_8_bouncy
      if (p == 1 && last_d == 9 && t.rises == 1) cov_hits[97]++;  // X_DIGIT_PRESS from_9_clean
      if (p == 1 && last_d == 9 && t.rises > 1) cov_hits[98]++;  // X_DIGIT_PRESS from_9_bouncy
      if (p == 1 && last_d == 0 && !t.was_asleep) cov_hits[99]++;  // X_DIGIT_AWAKE awake_press_from_0
      if (p == 1 && last_d == 1 && !t.was_asleep) cov_hits[100]++;  // X_DIGIT_AWAKE awake_press_from_1
      if (p == 1 && last_d == 2 && !t.was_asleep) cov_hits[101]++;  // X_DIGIT_AWAKE awake_press_from_2
      if (p == 1 && last_d == 3 && !t.was_asleep) cov_hits[102]++;  // X_DIGIT_AWAKE awake_press_from_3
      if (p == 1 && last_d == 4 && !t.was_asleep) cov_hits[103]++;  // X_DIGIT_AWAKE awake_press_from_4
      if (p == 1 && last_d == 5 && !t.was_asleep) cov_hits[104]++;  // X_DIGIT_AWAKE awake_press_from_5
      if (p == 1 && last_d == 6 && !t.was_asleep) cov_hits[105]++;  // X_DIGIT_AWAKE awake_press_from_6
      if (p == 1 && last_d == 7 && !t.was_asleep) cov_hits[106]++;  // X_DIGIT_AWAKE awake_press_from_7
      if (p == 1 && last_d == 8 && !t.was_asleep) cov_hits[107]++;  // X_DIGIT_AWAKE awake_press_from_8
      if (p == 1 && last_d == 9 && !t.was_asleep) cov_hits[108]++;  // X_DIGIT_AWAKE awake_press_from_9
      if (t.in_reset && last_d == 0) cov_hits[109]++;  // X_DIGIT_RESET reset_at_0
      if (t.in_reset && last_d == 1) cov_hits[110]++;  // X_DIGIT_RESET reset_at_1
      if (t.in_reset && last_d == 2) cov_hits[111]++;  // X_DIGIT_RESET reset_at_2
      if (t.in_reset && last_d == 3) cov_hits[112]++;  // X_DIGIT_RESET reset_at_3
      if (t.in_reset && last_d == 4) cov_hits[113]++;  // X_DIGIT_RESET reset_at_4
      if (t.in_reset && last_d == 5) cov_hits[114]++;  // X_DIGIT_RESET reset_at_5
      if (t.in_reset && last_d == 6) cov_hits[115]++;  // X_DIGIT_RESET reset_at_6
      if (t.in_reset && last_d == 7) cov_hits[116]++;  // X_DIGIT_RESET reset_at_7
      if (t.in_reset && last_d == 8) cov_hits[117]++;  // X_DIGIT_RESET reset_at_8
      if (t.in_reset && last_d == 9) cov_hits[118]++;  // X_DIGIT_RESET reset_at_9
      if ((p == 0 && t.rises > 0 && !t.in_reset) && t.high_len == 1 && !t.sleep) cov_hits[119]++;  // X_GLITCH_STATE glitch_1_awake
      if ((p == 0 && t.rises > 0 && !t.in_reset) && t.high_len == 1 && t.sleep) cov_hits[120]++;  // X_GLITCH_STATE glitch_1_asleep
      if ((p == 0 && t.rises > 0 && !t.in_reset) && t.high_len == 2 && !t.sleep) cov_hits[121]++;  // X_GLITCH_STATE glitch_2_awake
      if ((p == 0 && t.rises > 0 && !t.in_reset) && t.high_len == 2 && t.sleep) cov_hits[122]++;  // X_GLITCH_STATE glitch_2_asleep
      if ((p == 0 && t.rises > 0 && !t.in_reset) && t.high_len == 3 && !t.sleep) cov_hits[123]++;  // X_GLITCH_STATE glitch_3_awake
      if ((p == 0 && t.rises > 0 && !t.in_reset) && t.high_len == 3 && t.sleep) cov_hits[124]++;  // X_GLITCH_STATE glitch_3_asleep
      if ((p == 0 && t.rises > 0 && !t.in_reset) && t.high_len == 4 && !t.sleep) cov_hits[125]++;  // X_GLITCH_STATE glitch_4_awake
      if ((p == 0 && t.rises > 0 && !t.in_reset) && t.high_len == 4 && t.sleep) cov_hits[126]++;  // X_GLITCH_STATE glitch_4_asleep
      if ((p == 0 && t.rises > 0 && !t.in_reset) && t.high_len == 5 && !t.sleep) cov_hits[127]++;  // X_GLITCH_STATE glitch_5_awake
      if ((p == 0 && t.rises > 0 && !t.in_reset) && t.high_len == 5 && t.sleep) cov_hits[128]++;  // X_GLITCH_STATE glitch_5_asleep
      if ((p == 0 && t.rises > 0 && !t.in_reset) && t.high_len == 6 && !t.sleep) cov_hits[129]++;  // X_GLITCH_STATE glitch_6_awake
      if ((p == 0 && t.rises > 0 && !t.in_reset) && t.high_len == 6 && t.sleep) cov_hits[130]++;  // X_GLITCH_STATE glitch_6_asleep
      if ((p == 0 && t.rises > 0 && !t.in_reset) && t.high_len == 7 && !t.sleep) cov_hits[131]++;  // X_GLITCH_STATE glitch_7_awake
      if ((p == 0 && t.rises > 0 && !t.in_reset) && t.high_len == 7 && t.sleep) cov_hits[132]++;  // X_GLITCH_STATE glitch_7_asleep
      if (p == 1 && t.rises == 1 && !t.was_asleep) cov_hits[133]++;  // X_PRESS_STATE clean_awake
      if (p == 1 && t.rises == 1 && t.was_asleep) cov_hits[134]++;  // X_PRESS_STATE clean_asleep
      if (p == 1 && t.rises > 1 && !t.was_asleep) cov_hits[135]++;  // X_PRESS_STATE bouncy_awake
      if (p == 1 && t.rises > 1 && t.was_asleep) cov_hits[136]++;  // X_PRESS_STATE bouncy_asleep
      if (t.in_reset) begin
        after_reset = 1;
        presses_since_reset = 0;
        wraps = 0;
      end else if (p > 0) begin
        after_reset = 0;
        presses_since_reset = presses_since_reset + p;
      end
      last_d = d;
    endfunction : write

    function void report_phase(uvm_phase phase);
      int fd, i, hit;
      string file;
      hit = 0;
      for (i = 0; i < NBINS; i++) if (cov_hits[i] > 0) hit++;
      `uvm_info("COV", $sformatf("this run hit %0d of %0d bins", hit, NBINS), UVM_NONE)
      if ($value$plusargs("COV=%s", file)) begin
        fd = $fopen(file, "w");
        for (i = 0; i < NBINS; i++) $fdisplay(fd, "%0d %0d", i, cov_hits[i]);
        $fclose(fd);
      end
    endfunction : report_phase
  endclass : db_coverage

  class db_agent extends uvm_agent;
    db_sequencer sqr;
    db_driver    drv;
    db_monitor   mon;
    virtual db_if vif;
    `uvm_component_utils(db_agent)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
    function void build_phase(uvm_phase phase);
      bit ok;
      super.build_phase(phase);
      ok = uvm_config_db #(virtual db_if)::get(this, "", "vif", vif);
      if (!ok) begin
        `uvm_fatal("NOVIF", "no virtual interface")
      end
      mon = db_monitor::type_id::create("mon", this);
      drv = db_driver::type_id::create("drv", this);
      sqr = db_sequencer::type_id::create("sqr", this);
    endfunction : build_phase
    function void connect_phase(uvm_phase phase);
      db_driver d;
      db_monitor m;
      db_sequencer s;
      uvm_seq_item_pull_port #(db_item, db_item) sip;
      d = drv;
      m = mon;
      s = sqr;
      d.vif = vif;
      m.vif = vif;
      sip = d.seq_item_port;
      sip.connect(s.seq_item_export);
    endfunction : connect_phase
  endclass : db_agent

  class db_env extends uvm_env;
    db_agent      agt;
    db_scoreboard sb;
    db_coverage   cov;
    `uvm_component_utils(db_env)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      agt = db_agent::type_id::create("agt", this);
      sb = db_scoreboard::type_id::create("sb", this);
      cov = db_coverage::type_id::create("cov", this);
    endfunction : build_phase
    function void connect_phase(uvm_phase phase);
      db_agent a;
      db_scoreboard s;
      db_monitor m;
      db_coverage c;
      uvm_analysis_port #(db_obs) ap;
      a = agt;
      s = sb;
      m = a.mon;
      ap = m.aport;
      ap.connect(s.in_export);
      c = cov;
      ap.connect(c.analysis_export);
    endfunction : connect_phase
  endclass : db_env

  // Directed: count 0-9 and wrap, glitches, bounce, sleep and wake
  class db_directed_seq extends uvm_sequence #(db_item);
    `uvm_object_utils(db_directed_seq)
    function new(string name = "db_directed_seq");
      super.new(name);
    endfunction : new
    task send(db_kind_e k, int bounces, int width);
      db_item it;
      it = db_item::type_id::create("it");
      this.start_item(it);
      it.kind = k;
      it.bounces = bounces;
      it.width = width;
      this.finish_item(it);
    endtask : send
    task body();
      repeat (11) this.send(PRESS, 0, 14);
      this.send(GLITCH, 0, 3);
      this.send(GLITCH, 0, 6);
      this.send(PRESS, 3, 14);
      this.send(IDLE, 0, 0);
      this.send(PRESS, 0, 14);  // the press that wakes the chip
      this.send(PRESS, 0, 14);
    endtask : body
  endclass : db_directed_seq

  class db_random_seq extends db_directed_seq;
    `uvm_object_utils(db_random_seq)
    function new(string name = "db_random_seq");
      super.new(name);
    endfunction : new
    task body();
      int r, seed, first;
      if (!$value$plusargs("SEED=%d", seed)) seed = 1;
      first = $urandom(seed);
      this.send(PRESS, 0, 14);
      repeat (40) begin
        r = $urandom_range(9, 0);
        if (r < 6) this.send(PRESS, $urandom_range(3, 0), $urandom_range(20, 12));
        else if (r < 9) this.send(GLITCH, 0, $urandom_range(6, 1));
        else this.send(IDLE, 0, 0);
      end
    endtask : body
  endclass : db_random_seq

  // count past 9 three times (FR2, FR3)
  class db_wrap_seq extends db_directed_seq;
    `uvm_object_utils(db_wrap_seq)
    function new(string name = "db_wrap_seq");
      super.new(name);
    endfunction : new
    task body();
      repeat (32) this.send(PRESS, 0, 14);
    endtask : body
  endclass : db_wrap_seq

  // heavy contact bounce counts once (FR1)
  class db_bounce_seq extends db_directed_seq;
    `uvm_object_utils(db_bounce_seq)
    function new(string name = "db_bounce_seq");
      super.new(name);
    endfunction : new
    task body();
      for (int n = 1; n <= 8; n++) this.send(PRESS, n, 14);
    endtask : body
  endclass : db_bounce_seq

  // 7 cycles is ignored, 8 is a press (FR1)
  class db_debounce_edge_seq extends db_directed_seq;
    `uvm_object_utils(db_debounce_edge_seq)
    function new(string name = "db_debounce_edge_seq");
      super.new(name);
    endfunction : new
    task body();
      this.send(GLITCH, 0, 1);
      this.send(GLITCH, 0, 7);
      this.send(PRESS, 0, 8);
      this.send(GLITCH, 0, 7);
      this.send(PRESS, 0, 9);
    endtask : body
  endclass : db_debounce_edge_seq

  // noise never counts and never wakes the chip (FR1, FR5)
  class db_glitch_storm_seq extends db_directed_seq;
    `uvm_object_utils(db_glitch_storm_seq)
    function new(string name = "db_glitch_storm_seq");
      super.new(name);
    endfunction : new
    task body();
      this.send(PRESS, 0, 14);
      repeat (20) this.send(GLITCH, 0, $urandom_range(7, 1));
      this.send(PRESS, 0, 14);
    endtask : body
  endclass : db_glitch_storm_seq

  // a held button counts once, and the chip may sleep (FR1, FR5)
  class db_long_hold_seq extends db_directed_seq;
    `uvm_object_utils(db_long_hold_seq)
    function new(string name = "db_long_hold_seq");
      super.new(name);
    endfunction : new
    task body();
      this.send(PRESS, 0, 200);
      this.send(PRESS, 0, 14);
      this.send(PRESS, 2, 300);
    endtask : body
  endclass : db_long_hold_seq

  // regular visitors stop the chip sleeping (FR5)
  class db_keep_awake_seq extends db_directed_seq;
    `uvm_object_utils(db_keep_awake_seq)
    function new(string name = "db_keep_awake_seq");
      super.new(name);
    endfunction : new
    task body();
      repeat (15) this.send(PRESS, 0, 14);
    endtask : body
  endclass : db_keep_awake_seq

  // repeated sleep and wake (FR5, FR6, FR7)
  class db_sleep_wake_seq extends db_directed_seq;
    `uvm_object_utils(db_sleep_wake_seq)
    function new(string name = "db_sleep_wake_seq");
      super.new(name);
    endfunction : new
    task body();
      repeat (4) begin
        this.send(IDLE, 0, 0);
        this.send(PRESS, 0, 14);
      end
    endtask : body
  endclass : db_sleep_wake_seq

  // reset in the middle of a count
  class db_reset_count_seq extends db_directed_seq;
    `uvm_object_utils(db_reset_count_seq)
    function new(string name = "db_reset_count_seq");
      super.new(name);
    endfunction : new
    task body();
      repeat (5) this.send(PRESS, 0, 14);
      this.send(RESET, 0, 0);
      repeat (3) this.send(PRESS, 0, 14);
    endtask : body
  endclass : db_reset_count_seq

  // reset while asleep
  class db_reset_sleep_seq extends db_directed_seq;
    `uvm_object_utils(db_reset_sleep_seq)
    function new(string name = "db_reset_sleep_seq");
      super.new(name);
    endfunction : new
    task body();
      this.send(PRESS, 0, 14);
      this.send(IDLE, 0, 0);
      this.send(RESET, 0, 0);
      this.send(PRESS, 0, 14);
    endtask : body
  endclass : db_reset_sleep_seq

  // Application: courier rings twice, waits, rings twice again
  class db_delivery_seq extends db_directed_seq;
    `uvm_object_utils(db_delivery_seq)
    function new(string name = "db_delivery_seq");
      super.new(name);
    endfunction : new
    task body();
      int seed, first;
      if (!$value$plusargs("SEED=%d", seed)) seed = 1;
      first = $urandom(seed);
      repeat (2) this.send(PRESS, 1, 12);
      this.send(IDLE, 0, 0);
      repeat (2) this.send(PRESS, 1, 12);
    endtask : body
  endclass : db_delivery_seq

  // Application: visitor jabs the button six times quickly
  class db_impatient_seq extends db_directed_seq;
    `uvm_object_utils(db_impatient_seq)
    function new(string name = "db_impatient_seq");
      super.new(name);
    endfunction : new
    task body();
      int seed, first;
      if (!$value$plusargs("SEED=%d", seed)) seed = 1;
      first = $urandom(seed);
      repeat (6) this.send(PRESS, 0, 9);
    endtask : body
  endclass : db_impatient_seq

  // Application: children hammering the button, messy presses
  class db_kids_seq extends db_directed_seq;
    `uvm_object_utils(db_kids_seq)
    function new(string name = "db_kids_seq");
      super.new(name);
    endfunction : new
    task body();
      int seed, first;
      if (!$value$plusargs("SEED=%d", seed)) seed = 1;
      first = $urandom(seed);
      repeat (25) this.send(PRESS, $urandom_range(3, 0), $urandom_range(12, 9));
    endtask : body
  endclass : db_kids_seq

  // Application: long silence, one late visitor, silence again
  class db_quiet_night_seq extends db_directed_seq;
    `uvm_object_utils(db_quiet_night_seq)
    function new(string name = "db_quiet_night_seq");
      super.new(name);
    endfunction : new
    task body();
      int seed, first;
      if (!$value$plusargs("SEED=%d", seed)) seed = 1;
      first = $urandom(seed);
      repeat (3) this.send(IDLE, 0, 0);
      this.send(PRESS, 2, 20);
      this.send(IDLE, 0, 0);
    endtask : body
  endclass : db_quiet_night_seq

  // Application: groups of visitors with quiet gaps
  class db_morning_rush_seq extends db_directed_seq;
    `uvm_object_utils(db_morning_rush_seq)
    function new(string name = "db_morning_rush_seq");
      super.new(name);
    endfunction : new
    task body();
      int seed, first;
      if (!$value$plusargs("SEED=%d", seed)) seed = 1;
      first = $urandom(seed);
      repeat (4) begin
        repeat ($urandom_range(5, 2)) this.send(PRESS, $urandom_range(2, 0), $urandom_range(20, 12));
        this.send(IDLE, 0, 0);
      end
    endtask : body
  endclass : db_morning_rush_seq

  // Application: water makes the button noisy between real visitors
  class db_rainy_day_seq extends db_directed_seq;
    `uvm_object_utils(db_rainy_day_seq)
    function new(string name = "db_rainy_day_seq");
      super.new(name);
    endfunction : new
    task body();
      int seed, first;
      if (!$value$plusargs("SEED=%d", seed)) seed = 1;
      first = $urandom(seed);
      repeat (6) begin
        repeat ($urandom_range(5, 2)) this.send(GLITCH, 0, $urandom_range(7, 1));
        this.send(PRESS, $urandom_range(6, 2), 14);
      end
    endtask : body
  endclass : db_rainy_day_seq

  // Application: button jams for a long time, then works again
  class db_stuck_button_seq extends db_directed_seq;
    `uvm_object_utils(db_stuck_button_seq)
    function new(string name = "db_stuck_button_seq");
      super.new(name);
    endfunction : new
    task body();
      int seed, first;
      if (!$value$plusargs("SEED=%d", seed)) seed = 1;
      first = $urandom(seed);
      this.send(PRESS, 0, 14);
      this.send(PRESS, 4, 1000);
      this.send(PRESS, 0, 14);
    endtask : body
  endclass : db_stuck_button_seq

  // Application: power fails and returns, count restarts from 0
  class db_power_cut_seq extends db_directed_seq;
    `uvm_object_utils(db_power_cut_seq)
    function new(string name = "db_power_cut_seq");
      super.new(name);
    endfunction : new
    task body();
      int seed, first;
      if (!$value$plusargs("SEED=%d", seed)) seed = 1;
      first = $urandom(seed);
      repeat (7) this.send(PRESS, 0, 14);
      this.send(RESET, 0, 0);
      this.send(IDLE, 0, 0);
      this.send(RESET, 0, 0);
      repeat (2) this.send(PRESS, 1, 14);
    endtask : body
  endclass : db_power_cut_seq

  // Coverage closure: sleep and wake at every digit, timeout gaps, widths, reset cases
  class db_closure_seq extends db_directed_seq;
    `uvm_object_utils(db_closure_seq)
    function new(string name = "db_closure_seq");
      super.new(name);
    endfunction : new
    task send_gap(int width, int gap);
      db_item it;
      it = db_item::type_id::create("it");
      this.start_item(it);
      it.kind = PRESS;
      it.bounces = 0;
      it.width = width;
      it.gap = gap;
      this.finish_item(it);
    endtask : send_gap
    task body();
      this.send(IDLE, 0, 0);            // asleep before any press
      this.send(RESET, 0, 0);           // reset while asleep, count 0
      for (int i = 0; i < 11; i++) begin
        this.send(PRESS, i % 3, 14);
        this.send(IDLE, 0, 0);
      end
      this.send(GLITCH, 0, 3);          // glitch while asleep
      for (int w = 1; w <= 7; w++) this.send(GLITCH, 0, w);
      this.send(PRESS, 0, 8);
      this.send(PRESS, 0, 9);
      this.send_gap(14, 0);
      this.send_gap(14, 8);             // then a medium gap
      this.send_gap(14, 20);            // then a gap near the timeout
      this.send_gap(14, 40);            // then a gap just past it
      this.send_gap(14, 0);
      this.send(RESET, 0, 1);           // reset with the button held
      this.send(PRESS, 0, 14);
      // every digit: awake clean and bouncy presses
      this.send(RESET, 0, 0);
      repeat (10) this.send(PRESS, 0, 14);
      repeat (10) this.send(PRESS, 2, 14);
      // reset at every digit
      for (int d = 0; d < 10; d++) begin
        this.send(RESET, 0, 0);
        repeat (d) this.send(PRESS, 0, 14);
        this.send(RESET, 0, 0);
      end
      // glitches of every width, awake then asleep
      for (int w = 1; w <= 7; w++) begin
        this.send(PRESS, 0, 14);
        this.send(GLITCH, 0, w);
      end
      this.send(IDLE, 0, 0);
      for (int w = 1; w <= 7; w++) this.send(GLITCH, 0, w);
      this.send(PRESS, 3, 14);          // bouncy wake
      for (int w = 1; w <= 7; w++) this.send(DROPOUT, 0, w);
      this.send(QUICK, 0, 8);
      this.send(QUICK, 0, 9);
      this.send(RESET, 0, 2);           // reset during the blink
      // walk the press time across the sleep timeout
      for (int g = 20; g <= 50; g++) this.send_gap(14, g);
    endtask : body
  endclass : db_closure_seq

  class db_base_test extends uvm_test;
    db_env env;
    `uvm_component_utils(db_base_test)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      env = db_env::type_id::create("env", this);
    endfunction : build_phase
    virtual function db_directed_seq make_seq();
      db_directed_seq s;
      s = db_directed_seq::type_id::create("s");
      return s;
    endfunction : make_seq
    task run_phase(uvm_phase phase);
      db_directed_seq seq;
      db_env e;
      db_agent a;
      db_sequencer s;
      phase.raise_objection(this);
      seq = this.make_seq();
      e = env;
      a = e.agt;
      s = a.sqr;
      seq.start(s);
      #200;
      phase.drop_objection(this);
    endtask : run_phase
  endclass : db_base_test

  class db_directed_test extends db_base_test;
    `uvm_component_utils(db_directed_test)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
  endclass : db_directed_test

  class db_random_test extends db_base_test;
    `uvm_component_utils(db_random_test)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
    function db_directed_seq make_seq();
      db_random_seq s;
      s = db_random_seq::type_id::create("s");
      return s;
    endfunction : make_seq
  endclass : db_random_test

  class db_wrap_test extends db_base_test;
    `uvm_component_utils(db_wrap_test)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
    function db_directed_seq make_seq();
      db_wrap_seq s;
      s = db_wrap_seq::type_id::create("s");
      return s;
    endfunction : make_seq
  endclass : db_wrap_test

  class db_bounce_test extends db_base_test;
    `uvm_component_utils(db_bounce_test)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
    function db_directed_seq make_seq();
      db_bounce_seq s;
      s = db_bounce_seq::type_id::create("s");
      return s;
    endfunction : make_seq
  endclass : db_bounce_test

  class db_debounce_edge_test extends db_base_test;
    `uvm_component_utils(db_debounce_edge_test)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
    function db_directed_seq make_seq();
      db_debounce_edge_seq s;
      s = db_debounce_edge_seq::type_id::create("s");
      return s;
    endfunction : make_seq
  endclass : db_debounce_edge_test

  class db_glitch_storm_test extends db_base_test;
    `uvm_component_utils(db_glitch_storm_test)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
    function db_directed_seq make_seq();
      db_glitch_storm_seq s;
      s = db_glitch_storm_seq::type_id::create("s");
      return s;
    endfunction : make_seq
  endclass : db_glitch_storm_test

  class db_long_hold_test extends db_base_test;
    `uvm_component_utils(db_long_hold_test)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
    function db_directed_seq make_seq();
      db_long_hold_seq s;
      s = db_long_hold_seq::type_id::create("s");
      return s;
    endfunction : make_seq
  endclass : db_long_hold_test

  class db_keep_awake_test extends db_base_test;
    `uvm_component_utils(db_keep_awake_test)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
    function db_directed_seq make_seq();
      db_keep_awake_seq s;
      s = db_keep_awake_seq::type_id::create("s");
      return s;
    endfunction : make_seq
  endclass : db_keep_awake_test

  class db_sleep_wake_test extends db_base_test;
    `uvm_component_utils(db_sleep_wake_test)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
    function db_directed_seq make_seq();
      db_sleep_wake_seq s;
      s = db_sleep_wake_seq::type_id::create("s");
      return s;
    endfunction : make_seq
  endclass : db_sleep_wake_test

  class db_reset_count_test extends db_base_test;
    `uvm_component_utils(db_reset_count_test)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
    function db_directed_seq make_seq();
      db_reset_count_seq s;
      s = db_reset_count_seq::type_id::create("s");
      return s;
    endfunction : make_seq
  endclass : db_reset_count_test

  class db_reset_sleep_test extends db_base_test;
    `uvm_component_utils(db_reset_sleep_test)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
    function db_directed_seq make_seq();
      db_reset_sleep_seq s;
      s = db_reset_sleep_seq::type_id::create("s");
      return s;
    endfunction : make_seq
  endclass : db_reset_sleep_test

  class db_delivery_test extends db_base_test;
    `uvm_component_utils(db_delivery_test)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
    function db_directed_seq make_seq();
      db_delivery_seq s;
      s = db_delivery_seq::type_id::create("s");
      return s;
    endfunction : make_seq
  endclass : db_delivery_test

  class db_impatient_test extends db_base_test;
    `uvm_component_utils(db_impatient_test)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
    function db_directed_seq make_seq();
      db_impatient_seq s;
      s = db_impatient_seq::type_id::create("s");
      return s;
    endfunction : make_seq
  endclass : db_impatient_test

  class db_kids_test extends db_base_test;
    `uvm_component_utils(db_kids_test)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
    function db_directed_seq make_seq();
      db_kids_seq s;
      s = db_kids_seq::type_id::create("s");
      return s;
    endfunction : make_seq
  endclass : db_kids_test

  class db_quiet_night_test extends db_base_test;
    `uvm_component_utils(db_quiet_night_test)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
    function db_directed_seq make_seq();
      db_quiet_night_seq s;
      s = db_quiet_night_seq::type_id::create("s");
      return s;
    endfunction : make_seq
  endclass : db_quiet_night_test

  class db_morning_rush_test extends db_base_test;
    `uvm_component_utils(db_morning_rush_test)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
    function db_directed_seq make_seq();
      db_morning_rush_seq s;
      s = db_morning_rush_seq::type_id::create("s");
      return s;
    endfunction : make_seq
  endclass : db_morning_rush_test

  class db_rainy_day_test extends db_base_test;
    `uvm_component_utils(db_rainy_day_test)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
    function db_directed_seq make_seq();
      db_rainy_day_seq s;
      s = db_rainy_day_seq::type_id::create("s");
      return s;
    endfunction : make_seq
  endclass : db_rainy_day_test

  class db_stuck_button_test extends db_base_test;
    `uvm_component_utils(db_stuck_button_test)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
    function db_directed_seq make_seq();
      db_stuck_button_seq s;
      s = db_stuck_button_seq::type_id::create("s");
      return s;
    endfunction : make_seq
  endclass : db_stuck_button_test

  class db_power_cut_test extends db_base_test;
    `uvm_component_utils(db_power_cut_test)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
    function db_directed_seq make_seq();
      db_power_cut_seq s;
      s = db_power_cut_seq::type_id::create("s");
      return s;
    endfunction : make_seq
  endclass : db_power_cut_test

  class db_closure_test extends db_base_test;
    `uvm_component_utils(db_closure_test)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
    function db_directed_seq make_seq();
      db_closure_seq s;
      s = db_closure_seq::type_id::create("s");
      return s;
    endfunction : make_seq
  endclass : db_closure_test
endpackage : db_pkg
