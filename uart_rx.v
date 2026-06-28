`timescale 1ns / 1ps

module uart_rx #(
    parameter CLK_FREQ      = 75000000, 
    parameter BAUD_RATE     = 115200,   
    parameter OVERSAMPLE    = 21       // Changed to 2 to match your 1:1 simulation setup
)(
    input  wire       clk,        
    input  wire       rst_n,      
    input  wire       rx,         
    output wire       rx_busy,
    output reg  [7:0] rx_data,    
    output reg        rx_ready    
);
    
    // Calculate the clock divisor for oversampling tick generator
    localparam DIV_MAX = CLK_FREQ / (BAUD_RATE * OVERSAMPLE);
    
    // Dynamic thresholds based on the oversampling rate
    localparam [4:0] BIT_MIDDLE = OVERSAMPLE / 2;       // Center point of a bit
    localparam [4:0] BIT_END    = OVERSAMPLE - 1;       // Last tick index of a bit
    
    // FSM States
    localparam IDLE  = 2'b00;
    localparam START = 2'b01;
    localparam DATA  = 2'b10;
    localparam STOP  = 2'b11;

    // Internal Registers
    reg [1:0] state;
    reg [$clog2(DIV_MAX)-1:0] baud_div_reg; 
    reg [4:0] sample_tick_cnt;              
    reg [2:0] bit_cnt;                      
    reg [7:0] rx_shift_reg;                 
    
    // Synchronizer registers to eliminate metastability
    reg rx_sync_m;
    reg rx_sync;
    
    assign rx_busy = (state != IDLE);

    // 1. Double-flop Synchronizer for RX Input
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_sync_m <= 1'b1;
            rx_sync   <= 1'b1;
        end else begin
            rx_sync_m <= rx;
            rx_sync   <= rx_sync_m;
        end
    end

    // 2. Oversampling Tick Generator
    wire tick = (baud_div_reg == (DIV_MAX - 1));
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            baud_div_reg <= 0;
        end else begin
            if (state == IDLE && rx_sync == 1'b1) begin
                baud_div_reg <= 0; // Keep generator reset when idle
            end else begin
                if (tick)
                    baud_div_reg <= 0;
                else
                    baud_div_reg <= baud_div_reg + 1'b1;
            end
        end
    end

    // 3. Receiver Finite State Machine (FSM)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state           <= IDLE;
            sample_tick_cnt <= 0;
            bit_cnt         <= 0;
            rx_shift_reg    <= 8'h00;
            rx_data         <= 8'h00;
            rx_ready        <= 1'b0;
        end else begin
            rx_ready <= 1'b0; // Default assignment

            case (state)
                IDLE: begin
                    sample_tick_cnt <= 0;
                    bit_cnt         <= 0;
                    if (rx_sync == 1'b0) begin
                        state <= START;
                    end
                end

                START: begin
                    if (tick) begin
                        if (sample_tick_cnt == BIT_MIDDLE) begin
                            if (rx_sync == 1'b0) begin
                                sample_tick_cnt <= 0; // Reset for clean start of DATA bits
                                state           <= DATA;
                            end else begin
                                state <= IDLE; // False start bit (glitch)
                            end
                        end else begin
                            sample_tick_cnt <= sample_tick_cnt + 1'b1;
                        end
                    end
                end

                DATA: begin
                    if (tick) begin
                        if (sample_tick_cnt == BIT_MIDDLE) begin
                            // Sample exactly at the midpoint
                            rx_shift_reg <= {rx_sync, rx_shift_reg[7:1]}; 
                        end
                        
                        if (sample_tick_cnt == BIT_END) begin
                            sample_tick_cnt <= 0; // Reset ONLY at the complete end of the bit window
                            if (bit_cnt == 7) begin
                                state <= STOP;
                            end else begin
                                bit_cnt <= bit_cnt + 1'b1;
                            end
                        end else begin
                            sample_tick_cnt <= sample_tick_cnt + 1'b1;
                        end
                    end
                end

                STOP: begin
                    if (tick) begin
                        if (sample_tick_cnt == BIT_MIDDLE) begin
                            // Verify stop bit is valid (HIGH) at its midpoint
                            if (rx_sync == 1'b1) begin
                                rx_data  <= rx_shift_reg; 
                                rx_ready <= 1'b1;         // Fire pulse to FIFO
                            end
                        end
                        
                        if (sample_tick_cnt == BIT_END) begin
                            sample_tick_cnt <= 0;
                            state           <= IDLE;
                        end else begin
                            sample_tick_cnt <= sample_tick_cnt + 1'b1;
                        end
                    end
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule