// Replays the pins recorded from a UVM test (Verilator, for code coverage),
// and checks that the outputs match the Icarus run cycle by cycle.
`timescale 1ns / 1ns
module cc_replay;
  logic clk = 0;
  always #5 clk = ~clk;

  logic       rst_n = 0, btn_in = 0;
  wire  [6:0] seg_out;
  wire        led_blink, sleep_led;

`ifdef LOWPOWER
  doorbell_top_lowpower
`else
  doorbell_top
`endif
  #(.DEBOUNCE_BITS(3), .BLINK_BITS(3), .IDLE_BITS(6)) dut (.*);

  // FSM coverage of sleep_fsm (state 0 = AWAKE, 1 = SLEEP), written as cover
  // points because Verilator's FSM detector does not pick this FSM up
  wire  st = dut.u_sleep.state;
  logic prev = 0;  // state at the previous clock edge
  always @(posedge clk) prev <= st;

  always @(posedge clk) if (rst_n && !st) begin fsm_state_awake: cover (1'b1); end
  always @(posedge clk) if (rst_n && st) begin fsm_state_sleep: cover (1'b1); end
  always @(posedge clk) if (rst_n && !prev && !st) begin fsm_awake_to_awake: cover (1'b1); end
  always @(posedge clk) if (rst_n && !prev && st) begin fsm_awake_to_sleep: cover (1'b1); end
  always @(posedge clk) if (rst_n && prev && st) begin fsm_sleep_to_sleep: cover (1'b1); end
  always @(posedge clk) if (rst_n && prev && !st) begin fsm_sleep_to_awake: cover (1'b1); end
  always @(posedge clk) if (!rst_n && !prev) begin fsm_reset_from_awake: cover (1'b1); end
  always @(posedge clk) if (!rst_n && prev) begin fsm_reset_from_sleep: cover (1'b1); end

  // Extra test (+DECODER): all 16 decoder inputs. The counter never exceeds 9,
  // so the blank "default" case cannot be reached from the pins.
  logic [3:0] bcd = 0;
  wire  [6:0] bcd_seg;
  seg7_decoder u_dec_unit (.bcd_in(bcd), .seg_out(bcd_seg));

  logic [6:0] table10 [0:9] = '{7'h3F, 7'h06, 7'h5B, 7'h4F, 7'h66,
                                7'h6D, 7'h7D, 7'h07, 7'h7F, 7'h6F};

  // module level: Verilator 5.020 loses initial-block locals across @(...)
  int fd, n, cycles, bad;
  logic r, b, led, slp;
  logic [6:0] seg;

  initial begin
    string file;
    if ($test$plusargs("DECODER")) begin
      bad = 0;
      for (int i = 0; i < 16; i++) begin
        bcd = i[3:0];
        #1;
        if (bcd_seg !== ((i < 10) ? table10[i] : 7'h00)) bad++;
      end
      $display("DECODER inputs=16 errors=%0d", bad);
      $finish;  // simulation continues to the end of this block, hence the else
    end else begin
    if (!$value$plusargs("STIM=%s", file)) $fatal(1, "no +STIM=<file>");
    fd = $fopen(file, "r");
    if (fd == 0) $fatal(1, "cannot open stimulus file");
    cycles = 0;
    bad = 0;
    n = $fscanf(fd, "%b %b %b %b %b", r, b, seg, led, slp);
    while (n == 5) begin
      rst_n  = r;
      btn_in = b;
      @(posedge clk);
      cycles++;
      if (seg_out !== seg || led_blink !== led || sleep_led !== slp) bad++;
      @(negedge clk);
      n = $fscanf(fd, "%b %b %b %b %b", r, b, seg, led, slp);
    end
    $display("REPLAY cycles=%0d mismatches=%0d", cycles, bad);
    $finish;
    end
  end
endmodule
