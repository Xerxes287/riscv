`timescale 1ns / 1ps

module bootloader_tb;

    reg        clk;
    reg        rst_n;
    reg        rx_ready;
    reg  [7:0] rx_data;
    reg        tx_busy;

    wire        cpu_reset;
    wire        imem_we;
    wire [9:0]  imem_addr;
    wire [31:0] imem_data;
    wire        tx_valid;
    wire [7:0]  tx_data;
    wire        bl_own_bus;
    wire        fifo_rd_en_bl;

    // Shadow memory to capture writes
    reg [31:0] tb_imem [0:1023];
    always @(posedge clk)
        if (imem_we) tb_imem[imem_addr] <= imem_data;

    bootloader dut (
        .clk         (clk),
        .rst_n       (rst_n),
        .rx_ready    (rx_ready),
        .rx_data     (rx_data),
        .cpu_reset   (cpu_reset),
        .imem_we     (imem_we),
        .imem_addr   (imem_addr),
        .imem_data   (imem_data),
        .tx_valid    (tx_valid),
        .tx_data     (tx_data),
        .bl_own_bus  (bl_own_bus),
        .tx_busy     (tx_busy),
        .fifo_rd_en_bl(fifo_rd_en_bl)
    );

    always #5 clk = ~clk;

    // Send one byte and wait for FSM to sample it
    task send_byte;
        input [7:0] data;
        begin
            @(negedge clk);       // drive between edges
            rx_data  = data;
            rx_ready = 1'b1;
            @(negedge clk);       // hold for one full cycle
            rx_ready = 1'b0;
            rx_data  = 8'h00;
            @(posedge clk);       // let FSM settle
            #1;
        end
    endtask

    // Simulate TX completing (busy goes high then low)
    task finish_tx;
        begin
            @(posedge clk);
            tx_busy = 1'b1;
            repeat(3) @(posedge clk);
            tx_busy = 1'b0;
            @(posedge clk);
        end
    endtask

    // Send full program: magic + count + words
    task send_program;
        input [15:0] num_words;
        input [31:0] w0, w1, w2, w3;  // up to 4 words for test purposes
        integer j;
        begin
            send_byte(8'hAA);
            send_byte(num_words[7:0]);
            send_byte(num_words[15:8]);
            if (num_words >= 1) begin
                send_byte(w0[7:0]);
                send_byte(w0[15:8]);
                send_byte(w0[23:16]);
                send_byte(w0[31:24]);
            end
            if (num_words >= 2) begin
                send_byte(w1[7:0]);
                send_byte(w1[15:8]);
                send_byte(w1[23:16]);
                send_byte(w1[31:24]);
            end
            if (num_words >= 3) begin
                send_byte(w2[7:0]);
                send_byte(w2[15:8]);
                send_byte(w2[23:16]);
                send_byte(w2[31:24]);
            end
            if (num_words >= 4) begin
                send_byte(w3[7:0]);
                send_byte(w3[15:8]);
                send_byte(w3[23:16]);
                send_byte(w3[31:24]);
            end
        end
    endtask

    integer fail_count;

    task check;
        input [255:0] label;
        input         got;
        input         expected;
        begin
            if (got !== expected) begin
                $display("FAIL [%0s]: got %0b expected %0b at t=%0t", label, got, expected, $time);
                fail_count = fail_count + 1;
            end else
                $display("PASS [%0s]", label);
        end
    endtask

    task check32;
        input [255:0] label;
        input [31:0]  got;
        input [31:0]  expected;
        begin
            if (got !== expected) begin
                $display("FAIL [%0s]: got 0x%08h expected 0x%08h at t=%0t", label, got, expected, $time);
                fail_count = fail_count + 1;
            end else
                $display("PASS [%0s]", label);
        end
    endtask

    initial begin
        clk       = 0;
        rst_n     = 0;
        rx_ready  = 0;
        rx_data   = 0;
        tx_busy   = 0;
        fail_count = 0;

        #20; rst_n = 1; #10;

        // -------------------------------------------------------
        // TEST 1: Non-magic byte in IDLE is ignored
        // -------------------------------------------------------
        $display("\n--- TEST 1: Non-magic byte ignored ---");
        send_byte(8'h55);
        send_byte(8'h00);
        check("T1 cpu_reset stays low", cpu_reset, 1'b0);
        check("T1 bl_own_bus stays low", bl_own_bus, 1'b0);

        // -------------------------------------------------------
        // TEST 2: Single word load - verify word assembly
        // -------------------------------------------------------
        $display("\n--- TEST 2: Single word 0xDEADBEEF ---");
        send_program(16'd1, 32'hDEADBEEF, 0, 0, 0);

        // cpu_reset should be high during load
        // (sampled while still in LOAD/WRITE_MEM/ACK)
        finish_tx;
        repeat(2) @(posedge clk);

        check("T2 cpu_reset released",   cpu_reset, 1'b0);
        check("T2 bl_own_bus cleared",   bl_own_bus, 1'b0);
        check32("T2 word at addr 0", tb_imem[0], 32'hDEADBEEF);

        // -------------------------------------------------------
        // TEST 3: Multi-word load - verify addresses
        // -------------------------------------------------------
        $display("\n--- TEST 3: Four words, check addresses ---");
        send_program(16'd4,
            32'h00000013,   // NOP (addi x0,x0,0)
            32'h12345678,
            32'h90ABCDEF,
            32'hCAFEBABE
        );
        finish_tx;
        repeat(2) @(posedge clk);

        check32("T3 imem[0]", tb_imem[0], 32'h00000013);
        check32("T3 imem[1]", tb_imem[1], 32'h12345678);
        check32("T3 imem[2]", tb_imem[2], 32'h90ABCDEF);
        check32("T3 imem[3]", tb_imem[3], 32'hCAFEBABE);

        // -------------------------------------------------------
        // TEST 4: ACK byte value is 0xFF
        // -------------------------------------------------------
        $display("\n--- TEST 4: ACK byte is 0xFF ---");
        send_program(16'd1, 32'hAABBCCDD, 0, 0, 0);
        // wait until tx_valid pulses
        @(posedge tx_valid);
        check32("T4 tx_data is 0xFF", {24'b0, tx_data}, 32'h000000FF);
        finish_tx;
        repeat(2) @(posedge clk);

        // -------------------------------------------------------
        // TEST 5: 0xAA mid-execution resets and restarts
        // -------------------------------------------------------
        $display("\n--- TEST 5: 0xAA interrupt mid-load ---");
        // start a 4-word load but interrupt after 2 bytes of word 0
        send_byte(8'hAA);
        send_byte(8'h04);   // word count LSB
        send_byte(8'h00);   // word count MSB
        send_byte(8'hBB);   // byte 0 of word 0
        send_byte(8'hCC);   // byte 1 of word 0
        // now inject new 0xAA - should restart
        send_byte(8'hAA);
        // send a clean 1-word program
        send_byte(8'h01);
        send_byte(8'h00);
        send_byte(8'h11);
        send_byte(8'h22);
        send_byte(8'h33);
        send_byte(8'h44);
        finish_tx;
        repeat(2) @(posedge clk);

        check32("T5 clean word at addr 0", tb_imem[0], 32'h44332211);
        check("T5 cpu_reset released", cpu_reset, 1'b0);

        // -------------------------------------------------------
        // TEST 6: Hardware reset mid-load returns to IDLE
        // -------------------------------------------------------
        $display("\n--- TEST 6: Hardware reset during load ---");
        send_byte(8'hAA);
        send_byte(8'h02);
        send_byte(8'h00);
        send_byte(8'hDE);   // partial word
        // assert reset
        rst_n = 0;
        #20;
        rst_n = 1;
        #10;
        check("T6 cpu_reset cleared after rst_n", cpu_reset, 1'b0);
        check("T6 bl_own_bus cleared after rst_n", bl_own_bus, 1'b0);

        // -------------------------------------------------------
        // SUMMARY
        // -------------------------------------------------------
        $display("\n=== %0d failure(s) ===", fail_count);
        $finish;
    end

endmodule