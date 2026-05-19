// Reads MPU6050 WHO_AM_I register (0x75) over I2C.
// MPU6050 7-bit addr = 0x68 (AD0=GND).
// Sequence:
//   START | WR(0xD0) | WR(0x75) | START | WR(0xD1) | RD_NACK | STOP
// Expected response: 0x68.
//
// Outputs:
//   who_am_i    - latched register value (valid after done=1)
//   done        - 1 after first successful read, stays 1
//   match       - 1 if who_am_i == 0x68
//   slave_nack  - 1 if any write byte was NACKed (wiring/addr problem)

module mpu6050_whoami (
    input  wire       clk,
    input  wire       resetn,

    output reg  [7:0] who_am_i,
    output reg        done,
    output reg        match,
    output reg        slave_nack,

    inout  wire       sda,
    inout  wire       scl
);

    // I2C master signals
    reg  [2:0] cmd;
    reg  [7:0] data_in;
    reg        cmd_valid;
    wire       cmd_done;
    wire [7:0] data_out;
    wire       ack_out;
    wire       busy;

    i2c_master i2c (
        .clk      (clk),
        .resetn   (resetn),
        .cmd      (cmd),
        .data_in  (data_in),
        .cmd_valid(cmd_valid),
        .cmd_done (cmd_done),
        .data_out (data_out),
        .ack_out  (ack_out),
        .busy     (busy),
        .sda      (sda),
        .scl      (scl)
    );

    localparam CMD_START      = 3'd0;
    localparam CMD_STOP       = 3'd1;
    localparam CMD_WRITE      = 3'd2;
    localparam CMD_READ_NACK  = 3'd4;

    // FSM
    localparam S_INIT     = 4'd0;
    localparam S_START1   = 4'd1;
    localparam S_WR_ADDRW = 4'd2;   // 0xD0
    localparam S_WR_REG   = 4'd3;   // 0x75
    localparam S_START2   = 4'd4;
    localparam S_WR_ADDRR = 4'd5;   // 0xD1
    localparam S_RD_BYTE  = 4'd6;
    localparam S_STOP     = 4'd7;
    localparam S_WAIT     = 4'd8;
    localparam S_DONE     = 4'd9;

    reg [3:0] state;
    reg [3:0] next_state;
    reg [23:0] startup_cnt;
    reg        startup_ok;

    // Startup delay (~50 ms @ 27 MHz) - let MPU6050 wake up
    always @(posedge clk or negedge resetn) begin
        if (!resetn) begin
            startup_cnt <= 0;
            startup_ok  <= 1'b0;
        end else if (!startup_ok) begin
            startup_cnt <= startup_cnt + 1'b1;
            if (startup_cnt == 24'd1_350_000) startup_ok <= 1'b1;
        end
    end

    always @(posedge clk or negedge resetn) begin
        if (!resetn) begin
            state      <= S_INIT;
            next_state <= S_INIT;
            cmd        <= 3'd0;
            data_in    <= 8'h00;
            cmd_valid  <= 1'b0;
            who_am_i   <= 8'h00;
            done       <= 1'b0;
            match      <= 1'b0;
            slave_nack <= 1'b0;
        end else begin
            cmd_valid <= 1'b0;
            case (state)
                S_INIT: if (startup_ok) state <= S_START1;

                S_START1: begin
                    cmd <= CMD_START; cmd_valid <= 1'b1;
                    next_state <= S_WR_ADDRW;
                    state <= S_WAIT;
                end
                S_WR_ADDRW: begin
                    cmd <= CMD_WRITE; data_in <= 8'hD0; cmd_valid <= 1'b1;
                    next_state <= S_WR_REG;
                    state <= S_WAIT;
                end
                S_WR_REG: begin
                    if (!ack_out) slave_nack <= 1'b1;
                    cmd <= CMD_WRITE; data_in <= 8'h75; cmd_valid <= 1'b1;
                    next_state <= S_START2;
                    state <= S_WAIT;
                end
                S_START2: begin
                    if (!ack_out) slave_nack <= 1'b1;
                    cmd <= CMD_START; cmd_valid <= 1'b1;
                    next_state <= S_WR_ADDRR;
                    state <= S_WAIT;
                end
                S_WR_ADDRR: begin
                    cmd <= CMD_WRITE; data_in <= 8'hD1; cmd_valid <= 1'b1;
                    next_state <= S_RD_BYTE;
                    state <= S_WAIT;
                end
                S_RD_BYTE: begin
                    if (!ack_out) slave_nack <= 1'b1;
                    cmd <= CMD_READ_NACK; cmd_valid <= 1'b1;
                    next_state <= S_STOP;
                    state <= S_WAIT;
                end
                S_STOP: begin
                    who_am_i <= data_out;
                    match    <= (data_out == 8'h68);
                    cmd <= CMD_STOP; cmd_valid <= 1'b1;
                    next_state <= S_DONE;
                    state <= S_WAIT;
                end

                S_WAIT: if (cmd_done) state <= next_state;

                S_DONE: begin
                    done <= 1'b1;
                    // stay here; could re-trigger periodically if desired
                end

                default: state <= S_INIT;
            endcase
        end
    end

endmodule
