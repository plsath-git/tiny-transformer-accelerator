// File: sram_bank.sv
// Simple synchronous single-port SRAM bank
// - Parameterizable depth and data width
// - Registered read (1-cycle latency)
// - Write-through behavior on write (optional; see comments)
//
// This is a *behavioral RTL model* for on-chip scratchpad, not a hard macro.
// In a real flow you?d replace this with a memory compiler instance.

module sram_bank #(
    parameter int ADDR_WIDTH = 10,   // depth = 2**ADDR_WIDTH
    parameter int DATA_WIDTH = 32
)(
    input  logic                     clk,
    input  logic                     rst_n,

    // Control
    input  logic                     en,        // bank enable (chip select)
    input  logic                     we,        // write enable (1: write, 0: read)
    input  logic [ADDR_WIDTH-1:0]    addr,
    input  logic [DATA_WIDTH-1:0]    wdata,

    // Read data (registered)
    output logic [DATA_WIDTH-1:0]    rdata,
    output logic                     rvalid
);

    // ------------------------------------------------------------------------
    // Memory array
    // ------------------------------------------------------------------------
    localparam int DEPTH = (1 << ADDR_WIDTH);

    // Simple 2D array; synthesizer will infer SRAM / flops depending on tech
    logic [DATA_WIDTH-1:0] mem [0:DEPTH-1];

    // Registered read data and valid
    logic [DATA_WIDTH-1:0] rdata_reg;
    logic                  rvalid_reg;

    // ------------------------------------------------------------------------
    // Sequential read/write behavior
    // ------------------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rdata_reg  <= '0;
            rvalid_reg <= 1'b0;
        end else begin
            if (en) begin
                // Write on this cycle if we==1
                if (we) begin
                    mem[addr] <= wdata;

                    // Optional write-through: present wdata on rdata when writing
                    rdata_reg  <= wdata;
                    rvalid_reg <= 1'b1;
                end else begin
                    // Read: capture data from memory
                    rdata_reg  <= mem[addr];
                    rvalid_reg <= 1'b1;
                end
            end else begin
                // When not enabled, deassert valid; data is ?don't care?
                rvalid_reg <= 1'b0;
            end
        end
    end

    // Outputs
    assign rdata  = rdata_reg;
    assign rvalid = rvalid_reg;

endmodule
