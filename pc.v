`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 26.12.2025 19:51:31
// Design Name: 
// Module Name: pc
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


module pc(
    input clk, reset,
    input [31:0] pc_next,
    input stall,
    output reg [31:0] pc_out
    );

    always @(posedge clk) begin
        if (reset)
            pc_out <= 32'h0000_0000; // Start at the beginning of memory
        else if(!stall)
            pc_out <= pc_next;
    end
endmodule
