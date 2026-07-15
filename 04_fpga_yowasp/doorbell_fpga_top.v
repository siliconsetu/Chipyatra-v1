// =============================================================
// Chip Yatra - doorbell_fpga_top
// Session 9 (FPGA Emulation): Board-level wrapper
//
// Target board: iCEBreaker (Lattice iCE40UP5K)
// (Also works on UPDuino v3.x with pin remapping - see .pcf file)
//
// This wraps doorbell_top with:
//  - The board's 12 MHz onboard oscillator as clk
//  - A physical push-button (with PCF pull-up) as btn_in
//  - 7 LEDs as a single-digit 7-segment "virtual display"
//    (since the iCEBreaker has no built-in 7-seg display, we
//     map seg_out[6:0] directly to 7 LEDs on the PMOD header -
//     connect a real 7-segment display module for the full effect)
//  - 1 LED for led_blink, 1 LED for sleep_led
// =============================================================

module doorbell_fpga_top (
    input  wire CLK12MHZ,     // onboard 12 MHz oscillator
    input  wire BTN_N,        // active-low button (pulled up)

    output wire [6:0] PMOD_SEG,  // 7-seg pins on PMOD header
    output wire LED_BLINK,
    output wire LED_SLEEP
);

    wire rst_n = 1'b1;        // power-on reset is sufficient for this demo
    wire btn_in = ~BTN_N;     // convert active-low button to active-high

    // NOTE: at 12MHz, use LARGER parameter widths than simulation
    // so debounce/blink/sleep timings feel right to a human:
    //   DEBOUNCE_BITS=16 -> ~5.5ms debounce window
    //   BLINK_BITS=20    -> ~87ms LED blink
    //   IDLE_BITS=24     -> ~1.4s idle->sleep timeout
    // (Feel free to increase IDLE_BITS further for a longer demo.)
    doorbell_top #(
        .DEBOUNCE_BITS (16),
        .BLINK_BITS    (20),
        .IDLE_BITS     (24)
    ) u_doorbell (
        .clk       (CLK12MHZ),
        .rst_n     (rst_n),
        .btn_in    (btn_in),
        .seg_out   (PMOD_SEG),
        .led_blink (LED_BLINK),
        .sleep_led (LED_SLEEP)
    );

endmodule
