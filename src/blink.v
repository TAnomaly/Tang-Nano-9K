// Tang Nano 9K - very slow visible blink + LED chase
// LED0: 2s ON / 2s OFF
// LED1-4: chase pattern (sequential)

module blink (
    input  wire clk,
    output wire led0,
    output wire led1,
    output wire led2,
    output wire led3,
    output wire led4
);

    // 27 MHz: 2 seconds = 54_000_000 ticks
    // 26-bit counter: 2^26 = 67M, perfect range
    reg [26:0] cnt = 27'd0;
    always @(posedge clk) cnt <= cnt + 1'b1;

    // 2s on/off:
    //   cnt[26] = toggle every 2^26 ticks = ~2.49 s
    assign led0 = ~cnt[26];

    // Chase pattern - rotate which LED is lit based on top bits
    wire [1:0] phase = cnt[25:24];   // 4 phases, each ~0.62 s
    assign led1 = (phase == 2'b00) ? 1'b0 : 1'b1;
    assign led2 = (phase == 2'b01) ? 1'b0 : 1'b1;
    assign led3 = (phase == 2'b10) ? 1'b0 : 1'b1;
    assign led4 = (phase == 2'b11) ? 1'b0 : 1'b1;

endmodule
