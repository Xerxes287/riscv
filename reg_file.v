`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 26.12.2025 23:50:28
// Design Name: 
// Module Name: reg_file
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


module reg_file(input clk,reset,reg_write,
    input [4:0] read_reg_1,read_reg_2,write_reg,
    input [31:0] write_data,
    output [31:0] read_data_1,read_data_2
    );
    reg[31:0] reg_mem[31:0];
    integer i;
    always@(posedge clk) begin
        if (reset)begin
            for(i=0;i<32;i=i+1)begin
                reg_mem[i]<=32'd0;
            end
        end
        else if(reg_write && write_reg != 5'd0)
            reg_mem[write_reg] <= write_data;
    end
    
    // Inside your reg_file module
    assign read_data_1 = (reg_write && (write_reg == read_reg_1) && (write_reg != 0))? write_data: reg_mem[read_reg_1];
    assign read_data_2 = (reg_write && (write_reg == read_reg_2) && (write_reg != 0)) 
                         ? write_data 
                         : reg_mem[read_reg_2];
endmodule
