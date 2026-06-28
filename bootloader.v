`timescale 1ns / 1ps

module bootloader (
    input  wire        clk,
    input  wire        rst_n,       
    input  wire        rx_ready,     
    input  wire [7:0]  rx_data,      
    output reg         cpu_reset,
    output reg         imem_we,      // Will be driven cleanly
    output reg  [9:0]  imem_addr,
    output reg  [31:0] imem_data,
    output reg         tx_valid,
    output reg         fifo_rd_en_bl, 
    output reg  [7:0]  tx_data,
    output wire        bl_own_bus,
    output reg        mem_reset,
    input  wire        tx_busy
);

    localparam [2:0] IDLE     = 3'd0;
    localparam [2:0] HEADER   = 3'd1;
    localparam [2:0] LOAD     = 3'd2;
    localparam [2:0] WRITE_MEM = 3'd3; // NEW: Dedicated cycle to guarantee BRAM write timing
    localparam [2:0] ACK      = 3'd4;
    localparam [2:0] WAIT_ACK = 3'd5;

    reg [2:0]  state;
    reg [15:0] word_count;
    reg [15:0] words_received;
    reg [1:0]  byte_idx;
    reg [31:0] word_buf;        
    reg [1:0]  header_idx;
    
    assign bl_own_bus = (state != IDLE);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mem_reset <= 1'b0;
            fifo_rd_en_bl  <= 1'b0;
            state          <= IDLE;
            cpu_reset      <= 1'b0;
            imem_we        <= 1'b0;
            imem_addr      <= 0;
            imem_data      <= 0;
            tx_valid       <= 1'b0;
            tx_data        <= 8'h0;
            word_count     <= 0;
            words_received <= 0;
            byte_idx       <= 0;
            word_buf       <= 0;
            header_idx     <= 0;
            end else if (rx_ready && rx_data == 8'hAA && state != IDLE) begin
        // restart
        state          <= HEADER;
        cpu_reset      <= 1'b1;
        words_received <= 0;
        byte_idx       <= 0;
        header_idx     <= 0;
        word_count     <= 0;
        imem_addr      <= 0;
    end 
         else begin
            // Clear strobes safely every cycle
            imem_we        <= 1'b0;
            tx_valid       <= 1'b0;
            fifo_rd_en_bl  <= 1'b0; 

            case (state)

                IDLE: begin
                    cpu_reset      <= 1'b0;
                    words_received <= 0;
                    byte_idx       <= 0;
                    header_idx     <= 0;
                    word_count     <= 0;
                    imem_addr      <= 0;
                    
                    if (rx_ready && rx_data == 8'hAA) begin
                        cpu_reset     <= 1'b1;  
                        fifo_rd_en_bl <= 1'b1;  
                        state         <= HEADER;
                    end
                end

                HEADER: begin
                    cpu_reset <= 1'b1;
                    mem_reset <= 1'b1;
                    if (rx_ready) begin
                        mem_reset <= 1'b0;
                        fifo_rd_en_bl <= 1'b1;  
                        if (header_idx == 2'd0) begin
                            word_count[7:0] <= rx_data;
                            header_idx      <= header_idx + 1'b1;
                        end else begin
                            word_count[15:8] <= rx_data;
                            header_idx       <= 0;          
                            state            <= LOAD;       
                        end
                    end
                end 
    
                LOAD: begin
                    cpu_reset <= 1'b1;
                    if (rx_ready) begin
                        fifo_rd_en_bl             <= 1'b1;  
                        word_buf[byte_idx*8 +: 8] <= rx_data;
                        
                        if (byte_idx == 2'd3) begin
                            word_buf[31:24] <= rx_data;
                            byte_idx <= 0;
                            state    <= WRITE_MEM; // Move to safe write cycle
                        end else begin
                            byte_idx <= byte_idx + 2'd1;
                        end
                    end
                end

                WRITE_MEM: begin
                    imem_we   <= 1'b1; // Assert write enable clearly for exactly 1 full clock
                    imem_data <= word_buf; // Safe registered read
                    
                    words_received <= words_received + 1'b1;
                    
                    // Safe look-ahead exit condition logic check
                    if (words_received + 1'b1 >= word_count) begin
                        state <= ACK;
                    end else begin
                        imem_addr <= imem_addr + 1'b1;
                        state <= LOAD; // Go back and collect next 4 bytes
                    end
                end

                ACK: begin
                    cpu_reset <= 1'b1;
                    if (!tx_busy) begin
                        tx_data  <= 8'hFF;
                        tx_valid <= 1'b1;
                        state    <= WAIT_ACK;
                    end
                end
            
                WAIT_ACK: begin
                    cpu_reset <= 1'b1;
                    tx_valid <= 1'b0;
                    if (!tx_valid && !tx_busy) begin      
                        cpu_reset <= 1'b0; // Release processor
                        state     <= IDLE;
                    end
                end 
        
                default: state <= IDLE;
            endcase
        end
    end

endmodule