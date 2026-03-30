// File: fifo.sv
// Synchronous single-clock FIFO with almost_full/empty flags
// - Parameterizable depth and data width
// - Uses Gray code pointer comparison for reliable full/empty detection
// - Fully synthesizable (inferred BRAM or register file)

module fifo #(
    parameter int DATA_WIDTH = 32,
    parameter int DEPTH      = 16,    // must be power of 2
    parameter int ALMOST_TH  = 4      // trigger almost_full when DEPTH-ALMOST_TH slots remain
)(
    input  logic                     clk,
    input  logic                     rst_n,

    // Write interface
    input  logic [DATA_WIDTH-1:0]    wr_data,
    input  logic                     wr_en,
    output logic                     full,
    output logic                     almost_full,

    // Read interface
    output logic [DATA_WIDTH-1:0]    rd_data,
    input  logic                     rd_en,
    output logic                     empty,
    output logic                     almost_empty
);

    localparam int ADDR_WIDTH = $clog2(DEPTH);
    localparam int DEPTH_M1   = DEPTH - 1;

    // Memory array (synthesizer infers BRAM/register file)
    logic [DATA_WIDTH-1:0] mem [0:DEPTH_M1];

    // Write/read pointers (binary)
    logic [ADDR_WIDTH:0]   wr_ptr_reg, wr_ptr_next;
    logic [ADDR_WIDTH:0]   rd_ptr_reg, rd_ptr_next;

    // Write/read pointers (Gray code for reliable comparison)
    logic [ADDR_WIDTH:0]   wr_ptr_gray_reg, wr_ptr_gray_next;
    logic [ADDR_WIDTH:0]   rd_ptr_gray_reg, rd_ptr_gray_next;

    // Status flags
    logic                  last_wr_op, last_rd_op;

    // Binary pointer increment
    assign wr_ptr_next = wr_ptr_reg + 1'b1;
    assign rd_ptr_next = rd_ptr_reg + 1'b1;

    // Binary to Gray code conversion
    function automatic logic [ADDR_WIDTH:0] bin2gray(input logic [ADDR_WIDTH:0] bin);
        bin2gray = bin ^ (bin >> 1);
    endfunction

    // Gray to binary conversion (for memory addressing)
    function automatic logic [ADDR_WIDTH:0] gray2bin(input logic [ADDR_WIDTH:0] gray);
        logic [ADDR_WIDTH:0] bin;
        bin[ADDR_WIDTH] = gray[ADDR_WIDTH];
        for (int i = ADDR_WIDTH-1; i >= 0; i--) begin
            bin[i] = bin[i+1] ^ gray[i];
        end
        gray2bin = bin;
    endfunction

    // Write logic
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr_reg      <= '0;
            wr_ptr_gray_reg <= '0;
            last_wr_op      <= 1'b1;  // initial state: treat as "last write"
        end else begin
            if (wr_en && !full) begin
                mem[gray2bin(wr_ptr_gray_reg)[ADDR_WIDTH-1:0]] <= wr_data;
                wr_ptr_reg      <= wr_ptr_next;
                wr_ptr_gray_reg <= bin2gray(wr_ptr_next);
                last_wr_op      <= 1'b1;
            end else if (rd_en && !empty) begin
                last_wr_op      <= 1'b0;
            end
        end
    end

    // Read logic
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rd_ptr_reg      <= '0;
            rd_ptr_gray_reg <= '0;
            last_rd_op      <= 1'b1;  // initial state: treat as "last read" (empty)
        end else begin
            if (rd_en && !empty) begin
                rd_ptr_reg      <= rd_ptr_next;
                rd_ptr_gray_reg <= bin2gray(rd_ptr_next);
                last_rd_op      <= 1'b1;
            end else if (wr_en && !full) begin
                last_rd_op      <= 1'b0;
            end
        end
    end

    // Read data output (async read from current read pointer)
    assign rd_data = mem[gray2bin(rd_ptr_gray_reg)[ADDR_WIDTH-1:0]];

    // Full/Empty detection using Gray code pointers
    assign full         = (wr_ptr_gray_reg == rd_ptr_gray_reg) &&  last_wr_op;
    assign empty        = (wr_ptr_gray_reg == rd_ptr_gray_reg) && !last_wr_op;
    assign almost_full  = (wr_ptr_gray_reg[ADDR_WIDTH-1:0] ==
                          rd_ptr_gray_reg[ADDR_WIDTH-1:0] + ALMOST_TH) && last_wr_op;
    assign almost_empty = (wr_ptr_gray_reg[ADDR_WIDTH-1:0] <=
                          rd_ptr_gray_reg[ADDR_WIDTH-1:0] + ALMOST_TH) && !last_wr_op;

endmodule
