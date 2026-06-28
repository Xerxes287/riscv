`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 06/11/2026 07:08:48 PM
// Design Name: 
// Module Name: uart_rx_tb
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


`timescale 1ns / 1ps

module tb_uart_only();

    // 1. Global Signals
    reg clk;
    reg rst_n;
    reg rx_pin;
    
    // Outputs to monitor
    wire rx_busy;
    wire [7:0] rx_data;
    wire rx_ready;
    wire [7:0] fifo_out_data;
    wire fifo_empty;
    wire fifo_full;
    reg fifo_rd_en;

    // 2. Clock Generator (100 MHz Master Clock -> 10ns period)
    always #5 clk = ~clk;

    // 3. Timing Constants for Normal 16x Oversampling
    // CLK = 100MHz, BAUD = 1.25Mbps. 
    // 1 Bit = 100,000,000 / 1,250,000 = 80 clock cycles.
    // 80 cycles * 10ns = 800ns per bit.
    localparam BIT_PERIOD = 800; 

    // 4. Instantiate JUST the Receiver Core
    uart_rx #(
        .CLK_FREQ(100000000), // 100 MHz
        .BAUD_RATE(1250000),  // 1.25 Mbps
        .OVERSAMPLE(16)       // Clean, standard 16x oversampling
    ) uut_rx (
        .clk(clk),
        .rst_n(rst_n),
        .rx(rx_pin),
        .rx_busy(rx_busy),
        .rx_data(rx_data),
        .rx_ready(rx_ready)
    );

    // 5. Connect the FIFO right to it
    uart_rx_fifo #(
        .DATA_WIDTH(8),
        .FIFO_DEPTH(4)
    ) uut_fifo (
        .clk(clk),
        .rst_n(rst_n),
        .wr_en(rx_ready),      // Push when data is ready
        .wr_data(rx_data),     // Push the captured byte
        .rd_en(fifo_rd_en),    // Controlled by our test stimulus below
        .rd_data(fifo_out_data),
        .full(fifo_full),
        .empty(fifo_empty)
    );

// Clock-Aligned UART Transmit Task (No more '#' delays!)
    task send_byte(input [7:0] data);
        integer i;
        begin
            $display("[%0t ns] Sending Byte: 0x%h", $time, data);
            
            // Start Bit (LOW)
            rx_pin = 1'b0;
            repeat (80) @(posedge clk); // Wait exactly 80 clock cycles per bit
            
            // 8 Data Bits (LSB First)
            for (i = 0; i < 8; i = i + 1) begin
                rx_pin = data[i];
                repeat (80) @(posedge clk);
            end
            
            // Stop Bit (HIGH)
            rx_pin = 1'b1;
            repeat (80) @(posedge clk);
            
            // Inter-character spacing
            repeat (80) @(posedge clk);
        end
    endtask

    // 7. Test Stimulus Timeline
    initial begin
        // Initialize
        clk = 0;
        rst_n = 0;
        rx_pin = 1'b1; // Idle high
        fifo_rd_en = 0;
        
        // Hold Reset for 100ns
        #100;
        @(posedge clk);
        rst_n = 1;
        $display("[%0t ns] Reset Released. Starting UART Test...", $time);
        #200;

// Send character 'A' (0x41)
        send_byte(8'h41);
        
// Wait for FIFO to have data
while (fifo_empty == 1'b1) @(posedge clk);

// Pop it
@(posedge clk);
fifo_rd_en = 1'b1;
@(posedge clk);
fifo_rd_en = 1'b0;

// NOW rd_data is valid - check it
@(negedge clk);
if (fifo_out_data == 8'h41)
    $display("SUCCESS: FIFO captured 0x41 correctly!");
else
    $display("ERROR: FIFO data mismatch! Found: 0x%h", fifo_out_data);
        
        #500;
        $display("Simulation Ended.");
        $finish;
    end

endmodule
