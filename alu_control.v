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


module alu_control(
    input [1:0] alu_op,
    input [2:0] funct3,
    input [6:0] funct7,
    output reg [3:0] alu_control
    );

    always @(*) begin
        case(alu_op)
            2'b00: alu_control = 4'b0000; // Force ADD (for lw/sw)
            2'b01: alu_control = 4'b0001; // Force SUB (for beq)
            2'b10: begin                 // R-type: Look at funct bits
                case(funct3)
                    3'b000: begin
                        if (funct7[5]) alu_control = 4'b0001; // SUB
                        else           alu_control = 4'b0000; // ADD
                    end
                    3'b001: alu_control = 4'b0101;
                    3'b010: alu_control = 4'b1000;
                    3'b011: alu_control = 4'b1100;
                    3'b101: begin
                        if (funct7[5]) alu_control = 4'b0111; // SUB
                        else           alu_control = 4'b1010; // ADD
                    end
                    3'b100: alu_control = 4'b0100;
                    3'b111: alu_control = 4'b0010; // AND
                    3'b110: alu_control = 4'b0011; // OR
                    default: alu_control = 4'b1111; // Error/Unknown
                endcase
            end
            default: alu_control = 4'b0000;
        endcase
    end
endmodule