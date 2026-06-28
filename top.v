`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 26.12.2025 19:51:31
// Design Name: 
// Module Name: p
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


module top(
    input clk_board,
    input reset_invert,
    input [15:0] SW,
    input uart_rx,
    output reg [15:0] LED,
    output tx_pin
);
    reg reset_flush;
    always @(posedge clk) begin
        if (reset) reset_flush <= 1'b1;
        else       reset_flush <= 1'b0;
    end
    wire reset = ~reset_invert || cpu_reset_bl;
    wire [31:0] pc_next;
    wire [31:0] pc_out;
    wire [31:0] read_data_1, read_data_2, write_data;
    wire [31:0] imm_ext;
    wire [31:0] alu_out;
    wire [3:0] alu_control;
    wire [6:0] opcode, funct7;
    wire [2:0] funct3;
    wire [4:0] rs1, rs2, rd;
    wire [1:0] alu_op;
    wire zero, reg_write, alu_src,mem_to_reg,mem_write,lui_ctrl,branch,jump,jumplar,u_ctrl,stall,flush;
 wire clk;
    
    clk_wiz_0 clock(
        .clk_in1(clk_board),
        .clk_out1(clk)
    );
    pc p_counter (
        .clk(clk), .reset(reset), 
        .pc_next(pc_next),
        .stall(stall),
        .pc_out(pc_out)
    );
    // PC register resets to 0, so present address 0 to BRAM on the reset cycle
    
reg [31:0] fetch_pc_delayed;
always @(posedge clk) begin
    if(reset) begin
        fetch_pc_delayed <= 32'b0;
        end
    else if(!stall) begin
        fetch_pc_delayed <= pc_next_final;
        end
end

// Bootloader TX wires 
wire        bl_tx_valid,bl_own_bus,fifo_rd_en_bl,mem_reset;
wire        cpu_reset_bl;
wire        imem_we; 
wire [7:0]  bl_tx_data;
wire [9:0]  imem_addr_bl; 
wire [31:0] imem_data_bl; // FIXED: Single declaration, correct 32-bit width
 
bootloader bl ( 
    .clk      (clk), 
    .rx_ready (rx_ready), 
    .rx_data  (rx_data), 
    .rst_n    (reset_invert), 
    .cpu_reset(cpu_reset_bl), 
    .imem_we  (imem_we), 
    .imem_addr(imem_addr_bl), 
    .imem_data(imem_data_bl), 
    .tx_valid (bl_tx_valid), 
    .tx_data  (bl_tx_data), 
    .tx_busy  (tx_busy),
    .bl_own_bus(bl_own_bus),
    .fifo_rd_en_bl(fifo_rd_en_bl),
    .mem_reset(mem_reset)
); 
 
// Mux TX between CPU and bootloader 
// Bootloader takes priority when cpu_reset_bl is high 
wire final_tx_valid = bl_own_bus ? bl_tx_valid : ex_mem_tx_valid; 
wire [7:0] final_tx_data = bl_own_bus ? bl_tx_data : uart_data; 
 
// ============================================================================ 
// 1. MEMORY WIRES & PIPELINE COUPLING 
// ============================================================================ 
wire [31:0] bram_raw_dout;   // Receives raw instructions out of the BRAM

// ============================================================================ 
// 2. HARDWARE INSTANTIATION WITH UPDATEMEM
// ============================================================================ 
inst_mem instruction_memory_core ( 
    .rsta(mem_reset),
    .clka (clk),
    .ena  (cpu_reset_bl ? 1'b1 : ~stall),
    .wea  (imem_we),
    .addra(cpu_reset_bl ? imem_addr_bl : pc_next_final[11:2]),
    .dina (imem_data_bl),
    .douta(bram_raw_dout)        
);

    reg [31:0] if_id_instr ;     
    reg [31:0] if_id_pc_out;                              
    always@(posedge clk) begin 
        if (reset) begin 
            if_id_instr  <= 32'h00000013; 
            if_id_pc_out <= 32'b0; 
        end 
        else if (stall) begin 
        end 
        else if (flush) begin 
            if_id_instr  <= 32'h00000013; // inject NOP 
            if_id_pc_out <= 32'b0; 
        end 
        else begin 
            if_id_instr  <= bram_raw_dout; 
            if_id_pc_out <= fetch_pc_delayed; 
        end 
    end                       
    
    
    inst_decoder dec (
        .instr(if_id_instr),
        .opcode(opcode), .rd(rd), .funct3(funct3),
        .rs1(rs1), .rs2(rs2), .funct7(funct7)
    );

    control cu (
        .opcode(opcode),
        .reg_write(reg_write),
        .alu_src(alu_src), 
        .mem_to_reg(mem_to_reg),
        .mem_write(mem_write),
        .alu_op(alu_op),
        .branch(branch),
        .lui_ctrl(lui_ctrl),
        .jump(jump),
        .jumplar(jumplar),
        .u_ctrl(u_ctrl)
    );

    imm_gen ig (
        .instr(if_id_instr),
        .imm(imm_ext)
    );
    
    reg_file rf (
    .clk(clk), .reset(reset), .reg_write(mem_wb_reg_write),
    .read_reg_1(rs1), .read_reg_2(rs2), .write_reg(mem_wb_rd),
    .write_data(write_data_input),
    .read_data_1(read_data_1), .read_data_2(read_data_2)
    );
    
    // Simple Decode Stage Hazard Detection & Forwarding
    reg [31:0] decode_forward_a_mux_out;
    
    
    reg [31:0] decode_forward_b_mux_out;
    
// Decode Forwarding Mux for RS1
always @(*) begin
    // 1. Hazard with the instruction currently in MEM stage
  if (ex_mem_reg_write && (ex_mem_rd != 0) && (ex_mem_rd == rs1)) begin
        decode_forward_a_mux_out = ex_mem_alu_out; // Forward from EX/MEM boundary
    end
    // 3. Hazard with the instruction currently in WB stage
    else if (mem_wb_reg_write && (mem_wb_rd != 0) && (mem_wb_rd == rs1)) begin
        decode_forward_a_mux_out = write_data_input; // Forward from WB boundary
    end
    else begin
        decode_forward_a_mux_out = read_data_1; // Normal Reg File Read
    end
end

// Decode Forwarding Mux for RS2
always @(*) begin
  if (ex_mem_reg_write && (ex_mem_rd != 0) && (ex_mem_rd == rs2)) begin
        decode_forward_b_mux_out = ex_mem_alu_out;
    end
    // 3. Hazard with the instruction currently in WB stage
    else if (mem_wb_reg_write && (mem_wb_rd != 0) && (mem_wb_rd == rs2)) begin
        decode_forward_b_mux_out = write_data_input;
    end
    else begin
        decode_forward_b_mux_out = read_data_2;
    end
end
    wire [31:0] id_branch_target = if_id_pc_out + imm_ext;
    wire [31:0] raw_jalr_target  = decode_forward_a_mux_out + imm_ext;

// 3. Clear the LSB for JALR to comply with the RISC-V ISA spec
    wire [31:0] id_jalr_target   = {raw_jalr_target[31:1], 1'b0};
// 1. Grab your Decode-Stage Forwarded Wires 

// 2. Perform the single 33-bit subtraction upfront in DECODE
    wire [32:0] id_sub_res_signed   = {decode_forward_a_mux_out[31], decode_forward_a_mux_out} - {decode_forward_b_mux_out[31], decode_forward_b_mux_out};
    wire [32:0] id_sub_res_unsigned = {1'b0, decode_forward_a_mux_out} - {1'b0, decode_forward_b_mux_out};
    
    // 3. Extract the single-bit boolean flags
    wire id_equal             = (decode_forward_a_mux_out == decode_forward_b_mux_out);
    wire id_less_than_signed   = id_sub_res_signed[32];   
    wire id_less_than_unsigned = id_sub_res_unsigned[32]; 
    

    reg id_ex_is_equal,id_ex_less_than_signed,id_ex_less_than_unsigned;
    reg [31:0] id_ex_instr,id_ex_branch_target,id_ex_jalr_target;
    reg [31:0] id_ex_pc_out;
    reg [31:0] id_ex_rs1_data;
    reg [31:0] id_ex_rs2_data;
    reg [31:0] id_ex_imm_ext;
    reg [4:0] id_ex_rd,id_ex_rs1,id_ex_rs2;
    reg id_ex_reg_write,id_ex_mem_write,id_ex_alu_src,id_ex_mem_to_reg,id_ex_lui_ctrl,id_ex_branch,id_ex_jump,id_ex_jumplar,id_ex_u_ctrl; 
    reg [1:0] id_ex_alu_op;
    reg [2:0] id_ex_funct3;
    reg [6:0] id_ex_funct7;
    
    always @(posedge clk) begin
        if (reset || flush) begin
        id_ex_is_equal <=1'b0;
        id_ex_less_than_signed<=1'b0;
        id_ex_less_than_unsigned<=1'b0;
        id_ex_jalr_target <=32'b0;
        id_ex_branch_target <=32'd0;
            id_ex_instr      <= 32'h00000013;
            id_ex_pc_out     <= 32'b0;
            id_ex_rs1_data   <= 32'b0;  
            id_ex_rs2_data   <= 32'b0;
            id_ex_rs1        <= 5'b0;  
            id_ex_rs2        <= 5'b0;
            id_ex_imm_ext    <= 32'b0;
            id_ex_rd         <= 5'b0;    
            id_ex_u_ctrl     <= 1'b0;
            id_ex_lui_ctrl   <= 1'b0;
            id_ex_branch     <= 1'b0;
            id_ex_jump       <= 1'b0;
            id_ex_jumplar    <= 1'b0;
            id_ex_reg_write  <= 1'b0;
            id_ex_alu_src    <= 1'b0; 
            id_ex_mem_to_reg <= 1'b0;
            id_ex_mem_write  <= 1'b0;
            id_ex_alu_op     <= 2'b00;
            id_ex_funct3     <= 3'b000;
            id_ex_funct7     <= 7'd0;
            
        end

        else if (~uart_tx_stall)begin
            // --- DATA PATH HANDOVER ---
            id_ex_is_equal <=id_equal;
            id_ex_less_than_signed<=id_less_than_signed;
            id_ex_less_than_unsigned<=id_less_than_unsigned;
            id_ex_jalr_target <= id_jalr_target;
            id_ex_branch_target <= id_branch_target;
            id_ex_instr      <= if_id_instr;
            id_ex_pc_out     <= if_id_pc_out;
            id_ex_rs1_data   <= decode_forward_a_mux_out; ; 
            id_ex_rs2_data   <= decode_forward_b_mux_out;
            id_ex_rs1   <= rs1; 
            id_ex_rs2   <= rs2; 
            id_ex_imm_ext    <= imm_ext;     
            id_ex_rd         <= rd;          

            // --- CONTROL SIGNAL HANDOVER ---
            id_ex_u_ctrl     <= u_ctrl;
            id_ex_branch     <= branch;
            id_ex_jump       <= jump;
            id_ex_jumplar    <= jumplar;
            id_ex_reg_write  <= reg_write;
            id_ex_alu_src    <= alu_src;
            id_ex_mem_to_reg <= mem_to_reg;
            id_ex_mem_write  <= mem_write;
            id_ex_alu_op     <= alu_op;
            id_ex_funct3     <= funct3;
            id_ex_funct7     <= funct7;
        end   
    end

reg ex_branch_taken; 
always @(*) begin 
    if (id_ex_branch) begin 
        case (id_ex_funct3) 
            3'b000: ex_branch_taken = id_ex_is_equal;              // BEQ 
            3'b001: ex_branch_taken = !id_ex_is_equal;             // BNE 
            3'b100: ex_branch_taken = id_ex_less_than_signed;   // BLT 
            3'b101: ex_branch_taken = !id_ex_less_than_signed;  // BGE 
            3'b110: ex_branch_taken = id_ex_less_than_unsigned; // BLTU 
            3'b111: ex_branch_taken = !id_ex_less_than_unsigned;// BGEU 
            default: ex_branch_taken = 1'b0; 
        endcase 
    end else begin 
        ex_branch_taken = 1'b0; 
    end 
end 

// Final control decision based on EX registers
wire pc_take_target = id_ex_jump || ex_branch_taken || id_ex_jumplar; 
 
// Select pre-calculated target address
wire [31:0] ex_target_address = (id_ex_jump || ex_branch_taken) ? id_ex_branch_target : 
                                (id_ex_jumplar)                ? id_ex_jalr_target   : 
                                                              32'b0; 
 
// Top-level feedback loops to Fetch and Hazard Units
assign pc_next = (pc_take_target) ? ex_target_address : (pc_out + 4); 
assign flush   = (stall) ? 1'b0 : (pc_take_target || reset_flush);

    
    
    // --- THE HAZARD CONDITIONS ---
    
    // Normal Load-Use: Load in EX, dependent ALU instruction in ID
    wire reg_use =(id_ex_rd == rs1) || (id_ex_rd == rs2);
    wire normal_load_use = id_ex_mem_to_reg && 
                           reg_use;
    
    // New Branch Load-Use: Load in EX or MEM, and a dependent Branch in ID
    wire branch_load_use = branch && (ex_mem_mem_to_reg && ((ex_mem_rd == rs1) || (ex_mem_rd == rs2)));
    
    // Detect if an ALU instruction in the EX stage is generating data needed by a branch in ID
    wire branch_alu_hazard = branch && id_ex_reg_write && (id_ex_rd != 0) && 
                             (reg_use);
    
wire is_uart_led = (id_ex_mem_write || id_ex_mem_to_reg) && (alu_out[31:28] == 4'h8) ;
//// Check if the instruction currently trapped in MEM is a UART write
wire is_uart_tx = is_uart_led && (alu_out[3:0] == 4'hC);
wire is_uart_rx = is_uart_led && (alu_out[3:0] == 4'hF);
// Hold the pipeline registers only while the UART transaction is pending in MEM
wire uart_tx_stall = (is_uart_tx && tx_busy) || (is_uart_rx && empty);
//// Update your master stall assignment:
assign stall = normal_load_use || branch_load_use || branch_alu_hazard || uart_tx_stall;
                  

        // --- WRITE-BACK MUX ---
    wire [31:0] wb_mem_data = mem_wb_read_data;
    reg [31:0] write_data_input;
    always @(*) begin
    if (mem_wb_mem_to_reg)   
            write_data_input = wb_mem_data;    // Use pipelined memory data
        else if (mem_wb_jump | mem_wb_jumplar) 
            write_data_input = mem_wb_pc_outplus4;
        else                       
            write_data_input = mem_wb_alu_out; 
    end

reg [31:0] forward_input_a;
reg [31:0] forward_input_b;

always @(*) begin
    forward_input_a = id_ex_rs1_data;

    if(ex_mem_rd != 0 &&
       ex_mem_reg_write &&
       ex_mem_rd == id_ex_rs1)
        forward_input_a = ex_mem_alu_out;

    else if(mem_wb_rd != 0 &&
            mem_wb_reg_write &&
            mem_wb_rd == id_ex_rs1)
        forward_input_a = write_data_input;
end

always @(*) begin
    forward_input_b = id_ex_rs2_data;

    if(ex_mem_rd != 0 &&
       ex_mem_reg_write &&
       ex_mem_rd == id_ex_rs2)
        forward_input_b = ex_mem_alu_out;

    else if(mem_wb_rd != 0 &&
            mem_wb_reg_write &&
            mem_wb_rd == id_ex_rs2)
        forward_input_b = write_data_input;
end
                             


    wire [31:0] alu_input_2 = (id_ex_alu_src) ? id_ex_imm_ext : forward_input_b;

    alu_control acu (
        .alu_op(id_ex_alu_op),
        .funct3(id_ex_funct3), .funct7(id_ex_funct7),
        .alu_control(alu_control)
    );
    wire [31:0] alu_input_1 = id_ex_u_ctrl ? (id_ex_pc_out) : forward_input_a;
    alu main_alu (
        .src_a(alu_input_1),
        .src_b(alu_input_2),
        .alu_control(alu_control),
        .alu_out(alu_out),
        .zero(zero)
    );
    reg uart_rx_read_done;
wire fifo_rd_en = ex_mem_is_uart_rx && !uart_rx_read_done;

always @(posedge clk) begin
    if (reset) uart_rx_read_done <= 0;
    else if (ex_mem_is_uart_rx && !uart_rx_read_done) uart_rx_read_done <= 1;
    else if (!ex_mem_is_uart_rx) uart_rx_read_done <= 0;
end
    reg isled;
    reg [7:0] uart_data;
    reg ex_mem_is_uart_tx,ex_mem_is_uart_rx;
    reg [31:0] pc_next_final;
    reg [31:0] ex_mem_alu_out,ex_mem_pc_outplus4;
    reg [31:0] ex_mem_instr;
    reg ex_mem_mem_write;
    reg ex_mem_reg_write,ex_mem_mem_to_reg,ex_mem_jump,ex_mem_jumplar;
    reg [4:0] ex_mem_rd,ex_mem_rs2;
    reg [31:0] ex_mem_rs2_data;
    reg ex_mem_tx_valid;
    
    always@(posedge clk)begin

        if(reset) begin
        ex_mem_tx_valid <= 1'b0;
                uart_data <= 8'b0;;
        isled<=0;
        ex_mem_is_uart_rx <= 1'b0;
        ex_mem_is_uart_tx <= 1'b0;
        pc_next_final <=32'b0;
            ex_mem_rs2 <= 5'b0;
            ex_mem_jump <= 1'b0;
            ex_mem_jumplar <= 1'b0;
            ex_mem_pc_outplus4 <= 32'd0;
            ex_mem_instr <=32'h00000013;
            ex_mem_rd <= 5'd0;
            ex_mem_alu_out <= 32'b0;
           ex_mem_mem_write <= 1'b0;
            ex_mem_reg_write <= 1'b0;
            ex_mem_mem_to_reg <= 1'b0;
            ex_mem_rs2_data <= 32'b0;
        end
        else if(uart_tx_stall) begin
        ex_mem_tx_valid <= 1'b0;
        end
        else  if (!uart_tx_stall)begin
            ex_mem_tx_valid<= bl_own_bus ? bl_tx_valid :is_uart_tx;
                uart_data <= bl_own_bus ? bl_tx_data :((is_uart_tx && fifo_rd_en) ? rd_data : forward_input_b[7:0]); 
        ex_mem_is_uart_tx <= is_uart_tx && !tx_busy;
        ex_mem_is_uart_rx <= is_uart_rx;
        isled <= is_uart_led && (alu_out[3:0] == 4'h4);
            pc_next_final <= pc_next;
            ex_mem_rs2 <= id_ex_rs2;
            ex_mem_jump <= id_ex_jump;
            ex_mem_jumplar <= id_ex_jumplar;
            ex_mem_pc_outplus4 <= id_ex_pc_out+4;
            ex_mem_instr <= id_ex_instr;
            ex_mem_rd <= id_ex_rd;
            ex_mem_alu_out <= alu_out;
            ex_mem_mem_write <= id_ex_mem_write;
            ex_mem_reg_write <= id_ex_reg_write;
            ex_mem_mem_to_reg <= id_ex_mem_to_reg;
            ex_mem_rs2_data <= forward_input_b;
           
        end

    end
    
 wire [31:0] mem_read_data;
    // MEM-to-MEM Forwarding Logic:
    // If the instruction in Write-Back is writing to a register (reg_write),
    // and it's not x0, and its destination matches our Store's source register...
    wire mem_to_mem_forward = (mem_wb_rd != 0) && mem_wb_reg_write && (mem_wb_rd == ex_mem_rs2);
    
    // Choose the forwarded data from the WB stage if there's a match; otherwise use normal data
    wire [31:0] final_dmem_write_data = (mem_to_mem_forward) ? write_data_input : ex_mem_rs2_data;
    
    // Your Data Memory Core Instantiation
    data_mem data_memory_core (  
        .rsta(mem_reset),
        .clka(clk),  
        .ena(ex_mem_mem_to_reg || ex_mem_mem_write),  
        .wea(ex_mem_mem_write),  
        .addra(ex_mem_alu_out[11:2]),   
         
        .dina(final_dmem_write_data), // FIX: Feeds the dynamically forwarded data!
        .douta(mem_read_data)  
);

    wire tx_busy;

    uart_tx #(
        .CLK_FREQ(75000000),  // Adjust to your pipeline clock frequency
        .BAUD_RATE(115200)
    ) transmitter (
        .clk(clk),
        .reset(reset),
        .tx_data(uart_data), // The data the CPU wants to store
        .tx_valid(ex_mem_tx_valid),
        .tx_busy(tx_busy),
        .tx_pin(tx_pin)                 // Connects to your top-level output port
    );
    wire rx_busy;
    wire rx_read;
    wire [7:0] rx_data,rd_data;
    uart_rx#(
        .CLK_FREQ(75000000),  // Adjust to your pipeline clock frequency
        .BAUD_RATE(115200),
        .OVERSAMPLE(21)
    ) receiver(
    .clk(clk),
    .rst_n(reset_invert),
    .rx(uart_rx),
    .rx_busy(rx_busy),
    .rx_data(rx_data),
    .rx_ready(rx_ready)
    );
    
    uart_rx_fifo #(
    .DATA_WIDTH(8),       // 8 bits for UART data
    .FIFO_DEPTH(4)       // Depth of 16 bytes is perfect for cushioning 
)rx_fifoS(
    .clk(clk),        // System clock
    .rst_n(reset_invert),      // Active-low asynchronous reset
    
    // Write Interface (Connect to UART RX)
    .wr_en(rx_ready),      // Connect to uart_rx "rx_ready"
    .wr_data(rx_data),    // Connect to uart_rx "rx_data"
    
    // Read Interface (Connect to CPU / Memory Map)
    .rd_en(fifo_rd_en),      // High when CPU reads from 0x80000010
    .rd_data(rd_data),    // Data sent back to CPU bus
    
    // Status Flags
    .full(full),       // FIFO is full (ignore incoming data)
    .empty(empty)       // FIFO is empty (CPU must stall if reading)
);

    // --- STAGE 5: MEM/WB PIPELINE REGISTERS ---
    reg [31:0] mem_wb_alu_out, mem_wb_pc_outplus4,mem_wb_rs2_data,mem_wb_read_data;
    reg [4:0]  mem_wb_rd;
    reg        mem_wb_isled,mem_wb_is_switch,mem_wb_reg_write, mem_wb_mem_to_reg, mem_wb_jump, mem_wb_jumplar;

always @(posedge clk) begin
    if (reset) begin
        mem_wb_read_data  <= 32'b0;
        mem_wb_isled      <= 1'b0;
        mem_wb_rs2_data   <= 32'b0;
        mem_wb_alu_out    <= 32'b0;
        mem_wb_pc_outplus4 <= 32'b0;
        mem_wb_rd         <= 5'b0;
        mem_wb_reg_write  <= 1'b0;
        mem_wb_mem_to_reg <= 1'b0;
        mem_wb_jump       <= 1'b0;
        mem_wb_jumplar    <= 1'b0;
    end
    else if (uart_tx_stall) begin
        mem_wb_reg_write  <= 1'b0;  // prevent repeated WB
        mem_wb_mem_to_reg <= 1'b0;  // prevent repeated WB
        mem_wb_jump       <= 1'b0;
        mem_wb_jumplar    <= 1'b0;
        // mem_wb_read_data and mem_wb_rd held for forwarding
    end
    else begin
        mem_wb_read_data  <= ex_mem_is_uart_rx ? rd_data : mem_read_data;
        mem_wb_isled      <= isled;
        mem_wb_rs2_data   <= final_dmem_write_data;
        mem_wb_alu_out    <= ex_mem_alu_out;
        mem_wb_pc_outplus4 <= ex_mem_pc_outplus4;
        mem_wb_rd         <= ex_mem_rd;
        mem_wb_reg_write  <= ex_mem_reg_write;
        mem_wb_mem_to_reg <= ex_mem_mem_to_reg;
        mem_wb_jump       <= ex_mem_jump;
        mem_wb_jumplar    <= ex_mem_jumplar;
    end
end
always @(posedge clk) begin
    if (reset)
        LED <= 16'b0;
    else if (mem_wb_isled)
        LED <= mem_wb_rs2_data[15:0];
end
endmodule
