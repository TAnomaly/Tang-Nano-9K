// Phase 1 top: read MPU6050 WHO_AM_I, show result on LEDs.
// LED0 (active low): ON if match (WHO_AM_I == 0x68)
// LED1: ON if slave_nack (wiring / addr problem)
// LED2: ON if done (sequence finished)
// LED3-4: low 2 bits of WHO_AM_I value (debug)

module drone_top (
    input  wire clk,
    output wire led0,
    output wire led1,
    output wire led2,
    output wire led3,
    output wire led4,
    inout  wire sda,
    inout  wire scl
);

    // Power-on reset (~10 ms @ 27 MHz)
    reg [19:0] por_cnt = 0;
    reg        resetn  = 0;
    always @(posedge clk) begin
        if (por_cnt != 20'hFFFFF) begin
            por_cnt <= por_cnt + 1'b1;
            resetn  <= 1'b0;
        end else begin
            resetn  <= 1'b1;
        end
    end

    wire [7:0] who_am_i;
    wire       done;
    wire       match;
    wire       slave_nack;

    mpu6050_whoami u_mpu (
        .clk       (clk),
        .resetn    (resetn),
        .who_am_i  (who_am_i),
        .done      (done),
        .match     (match),
        .slave_nack(slave_nack),
        .sda       (sda),
        .scl       (scl)
    );

    // LEDs active low
    assign led0 = ~match;
    assign led1 = ~slave_nack;
    assign led2 = ~done;
    assign led3 = ~who_am_i[1];
    assign led4 = ~who_am_i[0];

endmodule
