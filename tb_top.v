`timescale 1ns / 1ps

module tb_top();

    // ========================================================================
    // 1. SIGNAL DECLARATIONS
    // ========================================================================
    reg clk_board;
    reg reset_invert;
    reg [15:0] SW;
    wire [15:0] LED;
    wire tx_pin;
    reg rx_pin;          // ADDED: Controls the input stream into the UART RX

    // Track cycle count for debugging logs
    integer cycle_count;

    // SIMULATION UART SETTINGS (1.25 Mbps Baud Rate)
    // 1 Bit = 800 ns = 80 clock cycles
    localparam BIT_PERIOD = 80; 

    // ========================================================================
    // 2. DEVICE UNDER TEST (DUT) INSTANTIATION
    // ========================================================================
    top DUT (
        .clk_board(clk_board),
        .reset_invert(reset_invert),
        .SW(SW),
        .LED(LED),
        .tx_pin(tx_pin),
        .uart_rx(rx_pin)  // ADDED: Pass the RX pin into your top module
    );

    // ========================================================================
    // 3. CLOCK GENERATION (100 MHz Master Clock -> 10ns period)
    // ========================================================================
    always begin
        #5 clk_board = ~clk_board;
    end

    // ========================================================================
    // 4. UART TRANSMITTER TASK (Simulates external device sending a byte)
    // ========================================================================
    task send_uart_char(input [7:0] data);
        integer i;
        begin
            $display("[%0t ns] [UART TB] Starting transmission of Hex: 0x%2h", $time, data);
            
            // 1. START BIT (Drive line LOW)
            rx_pin = 1'b0;
            #(BIT_PERIOD);
            
            // 2. 8 DATA BITS (LSB First)
            for (i = 0; i < 8; i = i + 1) begin
                rx_pin = data[i];
                #(BIT_PERIOD);
            end
            
            // 3. STOP BIT (Drive line HIGH)
            rx_pin = 1'b1;
            #(BIT_PERIOD);
            
            // Extra idle time cushion between characters
            #(BIT_PERIOD * 2); 
        end
    endtask

    // ========================================================================
    // 5. TEST STIMULUS TIMELINE
    // ========================================================================
    initial begin
        // Initialize Inputs
        clk_board = 0;
        cycle_count = 0;
        SW = 16'h0000;
        rx_pin = 1'b1;     // UART lines line must be IDLE (HIGH) at startup
        
        // Assert System Reset 
        $display("[%0t ns] SYSTEM RESET ACTIVATED", $time);
        reset_invert = 1'b0; 
        #40; // Hold reset for 4 full cycles
        
        // Release Reset and Let Pipeline Start Fetching
        @(posedge clk_board);
        #1; // Small skew past clock edge
        reset_invert = 1'b1;
        $display("[%0t ns] SYSTEM RESET DE-ASSERTED - BOOTING PIPELINE", $time);

        // Wait exactly 10 execution cycles before injecting UART input
        repeat (10) begin
            @(posedge clk_board);
        end

        // Inject Character 'A' (Hex 0x41) over the RX line
        send_uart_char(8'h41);
        send_uart_char(8'h42);
        send_uart_char(8'h43);


        // Finish out the remainder of your 10,000 cycle simulation
        repeat (9000) begin
            @(posedge clk_board);
        end

        // Inject a switch value to test Memory-Mapped I/O read transitions
        $display("[%0t ns] FLIPPING HARDWARE SWITCHES FOR MMIO TEST", $time);
        SW = 16'hCAFE; 
        
        // Run for another 20 cycles to observe processing
        repeat (20) begin
            @(posedge clk_board);
        end

        $display("[%0t ns] SIMULATION COMPLETE.", $time);
        $finish;
    end

    // ========================================================================
    // 6. AUTOMATED PIPELINE VISUALIZER (CONSOLE MONITOR)
    // ========================================================================
    always @(posedge clk_board) begin
        if (~reset_invert) begin
            cycle_count <= 0;
        end else begin
            cycle_count <= cycle_count + 1;
            
            $display("-------------------------------------------------------------------------------------------------------");
            $display("Cycle: %0d | Stall: %b | Flush: %b | RX_Line: %b", cycle_count, DUT.stall, DUT.flush, rx_pin);
            $display("  [STAGE 0: prefetch  ] PC: 0x%8h PC: 0x%8h", 
                     DUT.pc_next_final, DUT.fetch_pc_delayed);            
            $display("  [STAGE 1: IF ] PC: 0x%8h | Raw Fetch Out: 0x%8h", 
                     DUT.pc_out, DUT.bram_raw_dout);
                     
            $display("  [STAGE 2: ID ] PC: 0x%8h | Instruction:   0x%8h", 
                     DUT.if_id_pc_out, DUT.if_id_instr);
                     
            $display("  [STAGE 3: EX ] PC: 0x%8h | Instruction:   0x%8h | ALU Out: 0x%8h", 
                     DUT.id_ex_pc_out, DUT.id_ex_instr, DUT.alu_out);
                     
            $display("  [STAGE 4: MEM] PC: 0x%8h | Instruction:   0x%8h | MemData: 0x%8h", 
                     (DUT.ex_mem_pc_outplus4 - 4), DUT.ex_mem_instr, DUT.mem_read_data);
                     
            $display("  [STAGE 5: WB ] PC: 0x%8h | Instruction:   0x%8h | RegWriteData: 0x%8h | LED Out: 16'h%4h", 
                     (DUT.mem_wb_pc_outplus4 - 4), DUT.mem_wb_instr, DUT.write_data_input, LED);
        end
    end

endmodule