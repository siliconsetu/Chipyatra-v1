`timescale 1ns / 1ns
interface db_if (input logic clk);
  logic       rst_n;
  logic       btn_in;
  logic [6:0] seg_out;
  logic       led_blink;
  logic       sleep_led;
endinterface : db_if
