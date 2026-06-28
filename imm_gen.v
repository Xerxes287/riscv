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


module imm_gen(
    input  [31:0] instr,
    output reg [31:0] imm
    );

    always @(*) begin
        case (instr[6:0]) // Look at the Opcode
            // I-type (addi, lw, etc.)
            7'b0010011, 7'b0000011: 
                imm = {{20{instr[31]}}, instr[31:20]};

            // S-type (sw - Store Word)
            7'b0100011: 
                imm = {{20{instr[31]}}, instr[31:25], instr[11:7]};

            // B-type (beq, bne - Branches)
            7'b1100011: 
                imm = {{20{instr[31]}},
       instr[7],
       instr[30:25],
       instr[11:8],
       1'b0};


            // U-type (lui)
            7'b0110111: 
                imm = {instr[31:12], 12'b0};
                
            7'b0010111: 
                imm = {instr[31:12], 12'b0};

            // J-type (jal - Jump)
            7'b1101111: 
                imm = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};

            default: imm = 32'b0;
        endcase
    end
endmodule