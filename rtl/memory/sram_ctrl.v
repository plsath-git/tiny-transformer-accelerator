// File: sram_ctrl.sv
// Simple SRAM controller for tiny-transformer-accelerator scratchpad
// - Wraps a single sram_bank
// - Exposes a request/response interface to higher-level logic
// - Handles 1-cycle read latency, simple ready/valid handshakes
//
// This is intentionally small and ?pedagogical?; you can extend it for:
//   * multiple banks
//   * burst access
//   * address generation & tiling

module sram_ctrl #(
    parameter int ADDR_WIDTH = 10,   // depth = 2**ADDR_WIDTH
    parameter int DATA_WIDTH = 32
)(
    input  logic                     clk,
    input  logic                     rst_n,

    // ------------------------------------------------------------------------
    // High-level request interface (from tile controller / DMA)
    // ------------------------------------------------------------------------
    // Command:
    //   cmd_valid: request is valid
    //   cmd_ready: controller can accept a new command
    //   cmd_write: 1 = write, 0 = read
    //   cmd_addr : word address into SRAM
    //   cmd_wdata: write data (when cmd_write=1)
    //
    input  logic                     cmd_valid,
    output logic                     cmd_ready,
    input  logic                     cmd_write,
    input  logic [ADDR_WIDTH-1:0]    cmd_addr,
    input  logic [DATA_WIDTH-1:0]    cmd_wdata,

    // Read data response:
    //   rsp_valid: read data is valid
    //   rsp_rdata: read data
    //
    output logic                     rsp_valid,
    output logic [DATA_WIDTH-1:0]    rsp_rdata,

    // ------------------------------------------------------------------------
    // Connection to SRAM bank
    // ------------------------------------------------------------------------
    output logic                     sram_en,
    output logic                     sram_we,
    output logic [ADDR_WIDTH-1:0]    sram_addr,
    output logic [DATA_WIDTH-1:0]    sram_wdata,
    input  logic [DATA_WIDTH-1:0]    sram_rdata,
    input  logic                     sram_rvalid
);

    // Simple state machine:
    //   IDLE      : accept command
    //   ISSUE_RD  : issue read and wait for rvalid
    //   ISSUE_WR  : issue write (1 cycle), then back to IDLE
    typedef enum logic [1:0] {
        ST_IDLE     = 2'b00,
        ST_ISSUE_RD = 2'b01,
        ST_ISSUE_WR = 2'b10
    } state_e;

    state_e state, state_n;

    // Latched command fields (for read)
    logic [ADDR_WIDTH-1:0] addr_q;
    logic [DATA_WIDTH-1:0] wdata_q;
    logic                  write_q;

    // Response regs
    logic                  rsp_valid_q;
    logic [DATA_WIDTH-1:0] rsp_rdata_q;

    // Default assignments
    always_comb begin
        // Defaults
        cmd_ready   = 1'b0;
        sram_en     = 1'b0;
        sram_we     = 1'b0;
        sram_addr   = '0;
        sram_wdata  = '0;

        rsp_valid   = rsp_valid_q;
        rsp_rdata   = rsp_rdata_q;

        state_n     = state;

        // Clear rsp_valid by default once consumed (no explicit ready here;
        // you can add rsp_ready if you want backpressure on responses).
        if (rsp_valid_q) begin
            // In a more complex design, you might gate this with rsp_ready.
            rsp_valid = rsp_valid_q;
        end

        unique case (state)
            ST_IDLE: begin
                cmd_ready = 1'b1;
                if (cmd_valid) begin
                    // Latch command on transition (in seq block)
                    if (cmd_write) begin
                        // Write command
                        // Drive SRAM this cycle
                        sram_en    = 1'b1;
                        sram_we    = 1'b1;
                        sram_addr  = cmd_addr;
                        sram_wdata = cmd_wdata;
                        state_n    = ST_ISSUE_WR;
                    end else begin
                        // Read command
                        sram_en   = 1'b1;
                        sram_we   = 1'b0;
                        sram_addr = cmd_addr;
                        // Data will be returned 1+ cycles later via sram_rvalid
                        state_n   = ST_ISSUE_RD;
                    end
                end
            end

            ST_ISSUE_WR: begin
                // Single-cycle write; after this, go back to IDLE
                // If underlying SRAM needs more cycles, you can extend this state.
                state_n = ST_IDLE;
            end

            ST_ISSUE_RD: begin
                // Wait for sram_rvalid
                if (sram_rvalid) begin
                    // Capture data in seq block; produce rsp_valid
                    state_n = ST_IDLE;
                end
            end

            default: begin
                state_n = ST_IDLE;
            end
        endcase
    end

    // Sequential logic: state, command latching, response
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state       <= ST_IDLE;
            addr_q      <= '0;
            wdata_q     <= '0;
            write_q     <= 1'b0;
            rsp_valid_q <= 1'b0;
            rsp_rdata_q <= '0;
        end else begin
            state <= state_n;

            // Latch command on acceptance (IDLE & cmd_valid & cmd_ready)
            if (state == ST_IDLE && cmd_valid && cmd_ready) begin
                addr_q  <= cmd_addr;
                wdata_q <= cmd_wdata;
                write_q <= cmd_write;
            end

            // Capture read data when it arrives
            if (state == ST_ISSUE_RD && sram_rvalid) begin
                rsp_rdata_q <= sram_rdata;
                rsp_valid_q <= 1'b1;
            end else begin
                // Clear rsp_valid after one cycle (no backpressure modeled)
                rsp_valid_q <= 1'b0;
            end
        end
    end

endmodule
