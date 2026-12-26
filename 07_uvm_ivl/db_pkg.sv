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
  localparam int MARGIN       = 6;   // sleep is not checked this close to the timeout

  typedef enum { PRESS, GLITCH, IDLE, RESET } db_kind_e;

  // Stimulus: what the driver does to the button
  class db_item extends uvm_sequence_item;
    db_kind_e kind;
    int bounces;  // bounces before the level settles (PRESS)
    int width;    // PRESS: hold cycles. GLITCH: pulse cycles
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
      vif.btn_in <= 1'b0;
      @(posedge vif.rst_n);
      @(negedge vif.clk);
      forever begin : drive
        this.seq_item_port.get_next_item(item);
        it = item;  // local handle: Icarus limit
        k = it.kind;
        n = it.bounces;
        w = it.width;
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
            this.level(1'b0, SETTLE + 4);
          end
          GLITCH: begin
            this.level(1'b1, w);
            this.level(1'b0, SETTLE + 4);
          end
          RESET: begin
            vif.rst_n <= 1'b0;
            this.level(1'b0, 4);
            vif.rst_n <= 1'b1;
            this.level(1'b0, 4);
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
      clean = 0; pending = 0; led_prev = 0;
      diff = 0; low = 0; presses = 0; blinks = 0; len = 0; last_len = 0; since = 0;
      @(posedge vif.rst_n);
      forever begin : sample
        @(negedge vif.clk);
        if (vif.rst_n !== 1'b1) begin
          // one observation per reset, taken while reset is active
          o = db_obs::type_id::create("o");
          o.in_reset = 1;
          o.seg = vif.seg_out;
          o.sleep = vif.sleep_led;
          o.blinks = (vif.led_blink === 1'b1);
          aport.write(o);
          clean = 0; pending = 0; led_prev = 0;
          diff = 0; low = 0; presses = 0; blinks = 0; len = 0; since = 0;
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
          aport.write(o);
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
    `uvm_component_utils(db_env)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      agt = db_agent::type_id::create("agt", this);
      sb = db_scoreboard::type_id::create("sb", this);
    endfunction : build_phase
    function void connect_phase(uvm_phase phase);
      db_agent a;
      db_scoreboard s;
      db_monitor m;
      uvm_analysis_port #(db_obs) ap;
      a = agt;
      s = sb;
      m = a.mon;
      ap = m.aport;
      ap.connect(s.in_export);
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
endpackage : db_pkg
