module uart_tx #(
    parameter CLK_FREQ = 75000000,   // Match your actual clk frequency
    parameter BAUD_RATE = 115200     // Standard speed
)(
    input clk,
    input reset,
    input [7:0] tx_data,             // Data byte from CPU
    input tx_valid,                  // High for 1 cycle when CPU writes
    output tx_busy,                  // High when transmitting
    output reg tx_pin                // Physical FPGA pin out
);

    localparam CLK_PER_BIT = CLK_FREQ / BAUD_RATE;

    reg [1:0]  state;
    localparam IDLE  = 2'b00;
    localparam START = 2'b01;
    localparam DATA  = 2'b10;
    localparam STOP  = 2'b11;

    reg [9:0] clk_cnt;
    reg [2:0]  bit_idx;
    reg [7:0]  tx_shift_reg;

    assign tx_busy = (state != IDLE);

    always @(posedge clk) begin
        if (reset) begin
            state        <= IDLE;
            clk_cnt      <= 0;
            tx_pin       <= 1'b1; // UART idle state is high
            bit_idx      <= 0;
            tx_shift_reg <= 0;
        end else begin
            case (state)
                IDLE: begin
                    tx_pin <= 1'b1;
                    if (tx_valid) begin
                        tx_shift_reg <= tx_data;
                        state        <= START;
                        clk_cnt      <= 0;
                    end
                end

                START: begin
                    tx_pin <= 1'b0; // Start bit is always low
                    if (clk_cnt == CLK_PER_BIT - 1) begin
                        state   <= DATA;
                        clk_cnt <= 0;
                        bit_idx <= 0;
                    end else begin
                        clk_cnt <= clk_cnt + 1;
                    end
                end

                DATA: begin
                    tx_pin <= tx_shift_reg[bit_idx]; // LSB first
                    if (clk_cnt == CLK_PER_BIT - 1) begin
                        clk_cnt <= 0;
                        if (bit_idx == 7) begin
                            state <= STOP;
                        end else begin
                            bit_idx <= bit_idx + 1;
                        end
                    end else begin
                        clk_cnt <= clk_cnt + 1;
                    end
                end

                STOP: begin
                    tx_pin <= 1'b1; // Stop bit is always high
                    if (clk_cnt == CLK_PER_BIT - 1) begin
                        state <= IDLE;
                    end else begin
                        clk_cnt <= clk_cnt + 1;
                    end
                end
            endcase
        end
    end
endmodule