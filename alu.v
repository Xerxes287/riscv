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


module alu(
    input  [31:0] src_a,       // data_1
    input  [31:0] src_b,       // data_2
    input  [3:0]  alu_control, // 4 bits is usually enough for RV32I
    output reg [31:0] alu_out,
    output        zero
    );

    assign zero = (alu_out == 32'b0);

    always @(*) begin
        case(alu_control)
            4'b0000: alu_out = src_a + src_b;       // ADD
            4'b0001: alu_out = src_a - src_b;       // SUB
            4'b0010: alu_out = src_a & src_b;       // AND
            4'b0011: alu_out = src_a | src_b;       // OR
            4'b0100: alu_out = src_a ^ src_b;       // XOR
            4'b0101: alu_out = src_a << src_b[4:0]; // SLL (Shift Left Logical)
            4'b0101: alu_out = src_a >> src_b[4:0];
            4'b0111: alu_out = src_a >>> src_b[4:0];
            4'b1000: alu_out = ($signed(src_a) < $signed(src_b)) ? 32'b1 : 32'b0;
            4'b1100: alu_out = (src_a) < (src_b) ? 32'b1 : 32'b0;
            default: alu_out = 32'b0;
        endcase
    end
endmodule