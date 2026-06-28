`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 06/10/2026 01:14:18 PM
// Design Name: 
// Module Name: uart_rx_fifo
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module uart_rx_fifo #(
    parameter DATA_WIDTH = 8,       // 8 bits for UART data
    parameter FIFO_DEPTH = 4       // Depth of 16 bytes is perfect for cushioning 
)(
    input  wire                   clk,        // System clock
    input  wire                   rst_n,      // Active-low asynchronous reset
    
    // Write Interface (Connect to UART RX)
    input  wire                   wr_en,      // Connect to uart_rx "rx_ready"
    input  wire [DATA_WIDTH-1:0]  wr_data,    // Connect to uart_rx "rx_data"
    
    // Read Interface (Connect to CPU / Memory Map)
    input  wire                   rd_en,      // High when CPU reads from 0x80000010
    output wire  [DATA_WIDTH-1:0]  rd_data,    // Data sent back to CPU bus
    
    // Status Flags
    output wire                   full,       // FIFO is full (ignore incoming data)
    output wire                   empty       // FIFO is empty (CPU must stall if reading)
);

    assign rd_data = fifo_mem[rd_ptr];
    // Internal Memory Array (Circular Buffer)
    reg [DATA_WIDTH-1:0] fifo_mem [0:FIFO_DEPTH-1];
    
    // Pointers and Counters
    reg [$clog2(FIFO_DEPTH)-1:0] wr_ptr;
    reg [$clog2(FIFO_DEPTH)-1:0] rd_ptr;
    reg [$clog2(FIFO_DEPTH):0]   data_cnt; // Note: 1 bit wider to handle "full" count

    // Assignments for status flags
    assign empty = (data_cnt == 0);
    assign full  = (data_cnt == FIFO_DEPTH);

    // 1. Data Counter Logic (Tracks how many items are currently in the FIFO)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            data_cnt <= 0;
        end else begin
            case ({wr_en && !full, rd_en && !empty})
                2'b10: data_cnt <= data_cnt + 1'b1;     // Write only
                2'b01: data_cnt <= data_cnt - 1'b1;     // Read only
                default: data_cnt <= data_cnt;          // Both or Neither (no change)
            endcase
        end
    end

    // 2. Write Operation & Pointer Management
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr <= 0;
        end else if (wr_en && !full) begin
            fifo_mem[wr_ptr] <= wr_data;
            wr_ptr           <= wr_ptr + 1'b1; // Automatically wraps around due to bit-width
        end
    end

    // 3. Read Operation & Pointer Management
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rd_ptr  <= 0;
        end else if (rd_en && !empty) begin
            rd_ptr  <= rd_ptr + 1'b1; // Automatically wraps around due to bit-width
        end
    end

endmodule
