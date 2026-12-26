`timescale 1ns / 1ns
module tb_top;
  import ivl_uvm_pkg::*;
  import db_pkg::*;

  logic clk = 0;
  always #5 clk = ~clk;

  db_if vif (.clk(clk));

`ifdef LOWPOWER
  doorbell_top_lowpower
`else
  doorbell_top
`endif
  #(.DEBOUNCE_BITS(3), .BLINK_BITS(3), .IDLE_BITS(6)) dut (
      .clk(clk), .rst_n(vif.rst_n), .btn_in(vif.btn_in),
      .seg_out(vif.seg_out), .led_blink(vif.led_blink), .sleep_led(vif.sleep_led));

  initial begin
    vif.rst_n = 0;
    #12 vif.rst_n = 1;
  end

  initial begin
    $dumpfile("doorbell.vcd");
    $dumpvars(0, tb_top);
  end

  initial begin
    uvm_config_db #(virtual db_if)::set(null, "uvm_test_top.*", "vif", vif);
    run_test("db_directed_test");
    $finish;
  end
endmodule : tb_top
