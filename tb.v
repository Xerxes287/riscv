`timescale 1ns / 1ps

module tb();
    reg clk;
    reg reset;

    // Instantiate the Top module
    top uut (
        .clk(clk),
        .reset(reset)
    );

    // Clock generation (10ns period = 100MHz)
    always #5 clk = ~clk;

    initial begin
        // Initialize
        clk = 0;
        reset = 1;

        // Apply Reset
        $display("Applying Reset...");
        #22; // Offset slightly from clock edge for cleaner waves
        reset = 0;
        $display("Reset Released. Starting Execution...");

        // Increase simulation time to see the pipeline fill up
        // 5 stages * 10ns = 50ns just to get the first instruction to WB
        #1000; 

        $display("Simulation Finished.");
        $finish;
    end

    // --- PIPELINE MONITOR ---
    // Tailored specifically for Synchronous BRAM IP architectures
    always @(posedge clk) begin
        if (!reset) begin
            $display("--------------------------------------------------------------------------------------");
            $display("Time: %0t ns | Stall: %b | Flush: %b", $time, uut.stall, uut.flush);
            
            // WATCH OUT: Fetch shows what BRAM is reading; Deco shows the current latched instruction
            $display("  [FETCH] PC: %h | Raw BRAM Out: %h", uut.pc_out, uut.instr);
            $display("  [DECO]  PC: %h | Active Instr: %h", uut.if_id_pc_out, uut.if_id_instr);
            
            $display("  [EXEC]  PC: %h | ALU_Out: %h", uut.id_ex_pc_out, uut.alu_out);
            $display("  [MEM]   PC: %h | MemWrite: %b | Address/ALU: %h", uut.ex_mem_pc_out, uut.ex_mem_mem_write, uut.ex_mem_alu_out);
            $display("  [WB]    PC: %h | RegWrite: %b | W_Data: %h | Dest: x%0d", 
                      uut.mem_wb_pc_out, uut.mem_wb_reg_write, uut.write_data_input, uut.mem_wb_rd);
        end
    end
    
endmodule