// Simple I2C master, 100 kHz @ 27 MHz system clock
// Command-based interface:
//   cmd = 3'd0 START
//   cmd = 3'd1 STOP
//   cmd = 3'd2 WRITE byte (data_in), sample slave ACK -> ack_out
//   cmd = 3'd3 READ byte, master sends ACK
//   cmd = 3'd4 READ byte, master sends NACK
// Strobe cmd_valid for 1 clock with cmd + data_in.
// Wait for cmd_done pulse. data_out valid on cmd_done for read ops.
// Open-drain: sda/scl are inout, driven low or tri-stated.
// External pull-up resistors required (MPU6050 module usually has 10k built-in).

module i2c_master #(
    parameter CLK_HZ  = 27_000_000,
    parameter I2C_HZ  = 100_000
)(
    input  wire       clk,
    input  wire       resetn,

    input  wire [2:0] cmd,
    input  wire [7:0] data_in,
    input  wire       cmd_valid,
    output reg        cmd_done,
    output reg  [7:0] data_out,
    output reg        ack_out,
    output reg        busy,

    inout  wire       sda,
    inout  wire       scl
);

    // Quarter-bit tick: I2C bit time / 4
    localparam integer DIV = CLK_HZ / (I2C_HZ * 4);
    localparam integer DIV_W = $clog2(DIV + 1);

    reg [DIV_W-1:0] tick_cnt;
    reg             tick;
    always @(posedge clk or negedge resetn) begin
        if (!resetn) begin
            tick_cnt <= 0;
            tick     <= 1'b0;
        end else if (tick_cnt == DIV - 1) begin
            tick_cnt <= 0;
            tick     <= 1'b1;
        end else begin
            tick_cnt <= tick_cnt + 1'b1;
            tick     <= 1'b0;
        end
    end

    // Open-drain drivers
    reg sda_oe;  // 1 = drive low, 0 = tri-state (release)
    reg scl_oe;
    assign sda = sda_oe ? 1'b0 : 1'bz;
    assign scl = scl_oe ? 1'b0 : 1'bz;

    // FSM
    localparam S_IDLE   = 4'd0;
    localparam S_START1 = 4'd1;
    localparam S_START2 = 4'd2;
    localparam S_STOP1  = 4'd3;
    localparam S_STOP2  = 4'd4;
    localparam S_STOP3  = 4'd5;
    localparam S_BIT0   = 4'd6;  // SCL low, set SDA
    localparam S_BIT1   = 4'd7;  // SCL rising
    localparam S_BIT2   = 4'd8;  // SCL high, sample
    localparam S_BIT3   = 4'd9;  // SCL falling
    localparam S_DONE   = 4'd10;

    reg [3:0] state;
    reg [3:0] bit_cnt;       // 0..8 (8 data + 1 ack)
    reg [7:0] shift;
    reg       is_read;
    reg       send_ack;      // for read ops, ACK=0 / NACK=1 to send

    always @(posedge clk or negedge resetn) begin
        if (!resetn) begin
            state    <= S_IDLE;
            sda_oe   <= 1'b0;
            scl_oe   <= 1'b0;
            cmd_done <= 1'b0;
            busy     <= 1'b0;
            ack_out  <= 1'b0;
            data_out <= 8'h00;
            bit_cnt  <= 0;
            shift    <= 8'h00;
            is_read  <= 1'b0;
            send_ack <= 1'b0;
        end else begin
            cmd_done <= 1'b0;
            case (state)
                S_IDLE: begin
                    busy <= 1'b0;
                    if (cmd_valid) begin
                        busy <= 1'b1;
                        case (cmd)
                            3'd0: state <= S_START1;
                            3'd1: state <= S_STOP1;
                            3'd2: begin
                                shift    <= data_in;
                                is_read  <= 1'b0;
                                bit_cnt  <= 0;
                                state    <= S_BIT0;
                            end
                            3'd3: begin
                                shift    <= 8'h00;
                                is_read  <= 1'b1;
                                send_ack <= 1'b0;   // ACK
                                bit_cnt  <= 0;
                                state    <= S_BIT0;
                            end
                            3'd4: begin
                                shift    <= 8'h00;
                                is_read  <= 1'b1;
                                send_ack <= 1'b1;   // NACK
                                bit_cnt  <= 0;
                                state    <= S_BIT0;
                            end
                            default: state <= S_DONE;
                        endcase
                    end
                end

                // START condition: SDA high->low while SCL high
                S_START1: if (tick) begin
                    sda_oe <= 1'b0;  // SDA release (high)
                    scl_oe <= 1'b0;  // SCL release (high)
                    state  <= S_START2;
                end
                S_START2: if (tick) begin
                    sda_oe <= 1'b1;  // SDA low while SCL high
                    state  <= S_DONE;
                end

                // STOP condition: SDA low->high while SCL high
                S_STOP1: if (tick) begin
                    scl_oe <= 1'b1;  // ensure SCL low first
                    sda_oe <= 1'b1;  // SDA low
                    state  <= S_STOP2;
                end
                S_STOP2: if (tick) begin
                    scl_oe <= 1'b0;  // SCL release (high)
                    state  <= S_STOP3;
                end
                S_STOP3: if (tick) begin
                    sda_oe <= 1'b0;  // SDA release while SCL high -> STOP
                    state  <= S_DONE;
                end

                // Bit transfer (9 bits: 8 data + 1 ack)
                S_BIT0: if (tick) begin
                    scl_oe <= 1'b1;  // SCL low
                    if (bit_cnt < 8) begin
                        // Drive bit (MSB first)
                        if (is_read)
                            sda_oe <= 1'b0;          // release for slave to drive
                        else
                            sda_oe <= ~shift[7];     // 0 -> pull low, 1 -> release
                    end else begin
                        // ACK/NACK bit
                        if (is_read)
                            sda_oe <= ~send_ack ? 1'b1 : 1'b0;  // ACK=drive low, NACK=release
                        else
                            sda_oe <= 1'b0;          // release for slave ACK
                    end
                    state <= S_BIT1;
                end
                S_BIT1: if (tick) begin
                    scl_oe <= 1'b0;  // SCL release (rises)
                    state  <= S_BIT2;
                end
                S_BIT2: if (tick) begin
                    // Sample SDA while SCL high
                    if (bit_cnt < 8) begin
                        if (is_read)
                            shift <= {shift[6:0], sda};
                        else
                            shift <= {shift[6:0], 1'b0};
                    end else begin
                        if (!is_read)
                            ack_out <= ~sda;  // slave ACK = SDA low
                    end
                    state <= S_BIT3;
                end
                S_BIT3: if (tick) begin
                    scl_oe <= 1'b1;  // SCL low
                    if (bit_cnt < 8) begin
                        bit_cnt <= bit_cnt + 1'b1;
                        state   <= S_BIT0;
                    end else begin
                        if (is_read) data_out <= shift;
                        state <= S_DONE;
                    end
                end

                S_DONE: begin
                    cmd_done <= 1'b1;
                    busy     <= 1'b0;
                    state    <= S_IDLE;
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
