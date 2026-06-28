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


module data_mem(input clk,
    input [9:0]addr,
    input [31:0] write_data,
    input mem_write,
    input [2:0]funct3,
    output reg [31:0] read_data

    );
    reg [31:0] data[0:1023];
    initial begin
        $readmemh("data.hex", data);
    end
    always@(*)begin
        case(funct3)
        3'b000: read_data = {{24{data[addr][7]}},data[addr][7:0]};
        3'b001: read_data = {{16{data[addr][15]}},data[addr][15:0]};
        3'b010: read_data = data[addr];
        3'b100: read_data = {{24{1'b0}},data[addr][7:0]};
        3'b101: read_data = {{16{1'b0}},data[addr][15:0]};
        endcase
    end
    always@(posedge clk) begin
        if(mem_write)begin
            case(funct3)
                3'b010: data[addr] <= write_data;
                3'b000: data[addr][7:0] <= write_data[7:0];
                3'b001: data[addr][15:0] <= write_data[15:0];
            endcase
        end
    end
endmodule