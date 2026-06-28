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


module control(
    input [6:0] opcode,
    output reg [1:0] pc_control,
    output reg reg_write,mem_write,
    output reg alu_src,    // 0 = use Register, 1 = use Immediate
    output reg mem_to_reg,lui_ctrl,branch,jump,jumplar,u_ctrl, // 0 = ALU result, 1 = Memory result
    output reg [1:0] alu_op
    );

    always @(*) begin
        case(opcode)
            7'b0110011: begin // R-type (add, sub, etc.)
                u_ctrl = 0;
                lui_ctrl = 0;
                branch = 0;
                jump = 0 ;
                jumplar = 0; 
                reg_write  = 1;
                alu_src    = 0; // Use rs2
                mem_to_reg = 0;
                mem_write  = 0;
                alu_op     = 2'b10; 
            end
            7'b0010011: begin // I-type (addi, etc.)
                u_ctrl = 0;
                lui_ctrl = 0;
                branch = 0;
                jump = 0 ;
                jumplar = 0; 
                reg_write  = 1;
                alu_src    = 1; // Use Immediate
                mem_to_reg = 0;
                mem_write  = 0;
                alu_op     = 2'b00;
            end
            7'b0000011: begin // Load (lw)
                u_ctrl = 0;
                lui_ctrl = 0;
                branch = 0;
                jump = 0 ;
                jumplar = 0; 
                reg_write  = 1;
                alu_src    = 1; // Use Immediate for address offset
                mem_to_reg = 1; // Take data from Memory
                mem_write  = 0;
                alu_op     = 2'b00;
            end
            7'b0100011: begin // store 
                u_ctrl = 0;
                lui_ctrl = 0;
                branch = 0;
                jump = 0 ;
                jumplar = 0; 
                reg_write  = 0;
                alu_src    = 1; // Use Immediate for address offset
                mem_to_reg = 0; 
                mem_write  = 1;
                alu_op     = 2'b00;
            end
            7'b1100011: begin // branch
                u_ctrl = 0;
                lui_ctrl = 0;
                branch = 1;
                jump = 0 ;
                jumplar = 0; 
                reg_write  = 0;
                alu_src    = 0; // Use Immediate for address offset
                mem_to_reg = 0; 
                mem_write  = 0;
                alu_op     = 2'b01;
            end

            7'b1101111: begin // jal
                u_ctrl = 0;
                lui_ctrl = 0;
                branch = 0;
                jump = 1 ;
                jumplar = 0; 
                reg_write  = 1;
                alu_src    = 0; // Use Immediate for address offset
                mem_to_reg = 0; 
                mem_write  = 0;
                alu_op     = 2'b00;
            end
            7'b1100111: begin // jalr
                u_ctrl = 0;
                lui_ctrl = 0;
                branch = 0;
                jump = 0 ;
                jumplar = 1; 
                reg_write  = 1;
                alu_src    = 1; // Use Immediate for address offset
                mem_to_reg = 0; 
                mem_write  = 0;
                alu_op     = 2'b00;
            end
            
            7'b0110111: begin // lui
                u_ctrl = 0;
                lui_ctrl = 1;
                branch = 0;
                jump = 0 ;
                jumplar = 0; 
                reg_write  = 1;
                alu_src    = 1; // Use Immediate for address offset
                mem_to_reg = 0; 
                mem_write  = 0;
                alu_op     = 2'b00;
            end

            7'b0010111: begin // U
                u_ctrl = 1;
                lui_ctrl = 0;
                branch = 0;
                jump = 0 ;
                jumplar = 0; 
                reg_write  = 1;
                alu_src    = 1; // Use Immediate for address offset
                mem_to_reg = 0; 
                mem_write  = 0;
                alu_op     = 2'b00;
            end
                
            default: begin
                lui_ctrl = 0;
                branch = 0;
                reg_write  = 0;
                alu_src    = 0;
                mem_to_reg = 0;
                mem_write  = 0;
                alu_op     = 2'b00;
            end
        endcase
    end
endmodule