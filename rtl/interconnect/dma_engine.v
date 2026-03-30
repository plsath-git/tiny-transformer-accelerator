module dma_engine #(
    parameter int ADDR_WIDTH  = 14,  // scratchpad address bits
    parameter int DATA_WIDTH  = 32,  // data width
    parameter int STREAM_ID_W = 8,   // AXI-Stream TID width
    parameter int MAX_XFERS   = 16   // (reserved for future scatter-gather)
)(
    input  logic                     clk,
    input  logic                     rst_n,

    // ------------------------------------------------------------------------
    // Configuration via AXI-Lite (shares reg interface with main tile)
    // ------------------------------------------------------------------------
    input  logic [DATA_WIDTH-1:0]    reg_wdata,
    input  logic [$clog2(8)-1:0]     reg_addr,
    input  logic                     reg_write,
    input  logic [3:0]               reg_wstrb,
    output logic [DATA_WIDTH-1:0]    reg_rdata,

    // ------------------------------------------------------------------------
    // Host memory interface (AXI4-Stream)
    // ------------------------------------------------------------------------
    // Host -> Local (write into scratchpad)
    input  logic [DATA_WIDTH-1:0]    s_axis_tdata,
    input  logic                     s_axis_tvalid,
    output logic                     s_axis_tready,
    input  logic [STREAM_ID_W-1:0]   s_axis_tid,

    // Local -> Host (read from scratchpad)
    output logic [DATA_WIDTH-1:0]    m_axis_tdata,
    output logic                     m_axis_tvalid,
    input  logic                     m_axis_tready,
    output logic [STREAM_ID_W-1:0]   m_axis_tid,

    // ------------------------------------------------------------------------
    // Local scratchpad interface (to sram_ctrl)
    // ------------------------------------------------------------------------
    output logic                     sram_cmd_valid,
    input  logic                     sram_cmd_ready,
    output logic                     sram_cmd_write,
    output logic [ADDR_WIDTH-1:0]    sram_cmd_addr,
    output logic [DATA_WIDTH-1:0]    sram_cmd_wdata,
    input  logic [DATA_WIDTH-1:0]    sram_rsp_rdata,
    input  logic                     sram_rsp_valid
);

    // ------------------------------------------------------------------------
    // Register map (reg_addr 3'h0..3'h5)
    // ------------------------------------------------------------------------
    // CTRL:   [0]=start, [1]=dir (0=H2L, 1=L2H)
    // STATUS: [0]=busy,  [1]=done, [2]=error (sticky, optional)
    // LEN:    transfer length in words (NOT bytes) for simplicity
    // SRAM:   start scratchpad word address
    // TID:    stream id/tag to emit on m_axis
    // STRIDE: word stride between beats (0/1 typical; reserved for SG)
    localparam int REG_CTRL_I      = 0;
    localparam int REG_STATUS_I    = 1;
    localparam int REG_LEN_I       = 2;
    localparam int REG_SRAM_I      = 3;
    localparam int REG_TID_I       = 4;
    localparam int REG_STRIDE_I    = 5;

    // ------------------------------------------------------------------------
    // State machine
    // ------------------------------------------------------------------------
    typedef enum logic [2:0] {
        ST_IDLE        = 3'b000,
        ST_SETUP       = 3'b001,
        ST_HOST2LOCAL  = 3'b010,
        ST_LOCAL2HOST  = 3'b011,
        ST_DONE        = 3'b100
    } state_e;

    state_e state_q, state_d;

    // ------------------------------------------------------------------------
    // Config registers (single-writer: sequential always_ff only)
    // ------------------------------------------------------------------------
    logic [DATA_WIDTH-1:0]    ctrl_q,   ctrl_d;
    logic [DATA_WIDTH-1:0]    status_q, status_d;
    logic [DATA_WIDTH-1:0]    len_q,    len_d;
    logic [ADDR_WIDTH-1:0]    sram_base_q, sram_base_d;
    logic [STREAM_ID_W-1:0]   tid_q,    tid_d;
    logic [DATA_WIDTH-1:0]    stride_q, stride_d;

    // ------------------------------------------------------------------------
    // Transfer registers
    // ------------------------------------------------------------------------
    logic [DATA_WIDTH-1:0]    remaining_q, remaining_d;
    logic [ADDR_WIDTH-1:0]    addr_q,      addr_d;

    // ------------------------------------------------------------------------
    // Stream / SRAM handshake helpers
    // ------------------------------------------------------------------------
    // For H2L: one beat consumed when both stream valid and SRAM cmd accepted
    logic h2l_fire;

    // For L2H: we accept an SRAM response when stream consumes it
    logic l2h_pop;

    // For L2H: issue read command when we still have remaining words
    // and we are allowed to accept a new response soon.
    // Simplest version: only keep 1-word "in flight" using sram_rsp_valid as the "buffer full" indicator.
    logic l2h_issue_ok;
    logic l2h_issue;

    // ------------------------------------------------------------------------
    // Outputs (single-driver: combinational defaults + assignments)
    // ------------------------------------------------------------------------
    always_comb begin
        // Defaults
        s_axis_tready  = 1'b0;

        m_axis_tdata   = sram_rsp_rdata;
        m_axis_tvalid  = 1'b0;
        m_axis_tid     = tid_q;

        sram_cmd_valid = 1'b0;
        sram_cmd_write = 1'b0;
        sram_cmd_addr  = '0;
        sram_cmd_wdata = '0;
    end

    // ------------------------------------------------------------------------
    // Read mux for register interface (pure combinational)
    // ------------------------------------------------------------------------
    always_comb begin
        unique case (reg_addr)
            REG_CTRL_I[2:0]   : reg_rdata = ctrl_q;
            REG_STATUS_I[2:0] : reg_rdata = status_q;
            REG_LEN_I[2:0]    : reg_rdata = len_q;
            REG_SRAM_I[2:0]   : reg_rdata = {{(DATA_WIDTH-ADDR_WIDTH){1'b0}}, sram_base_q};
            REG_TID_I[2:0]    : reg_rdata = {{(DATA_WIDTH-STREAM_ID_W){1'b0}}, tid_q};
            REG_STRIDE_I[2:0] : reg_rdata = stride_q;
            default           : reg_rdata = '0;
        endcase
    end

    // ------------------------------------------------------------------------
    // Next-state / next-data logic (NO register writes here)
    // Avoid multiple drivers by writing *_d only in this block and committing in always_ff.
    // ------------------------------------------------------------------------
    always_comb begin
        // Hold by default
        state_d      = state_q;

        ctrl_d       = ctrl_q;
        status_d     = status_q;
        len_d        = len_q;
        sram_base_d  = sram_base_q;
        tid_d        = tid_q;
        stride_d     = stride_q;

        remaining_d  = remaining_q;
        addr_d       = addr_q;

        // STATUS bits (convention)
        // status_q[0]=busy, status_q[1]=done, status_q[2]=error
        // Keep 'done' sticky until a new start or explicit SW clear (here: new start clears)
        // busy is set/cleared by FSM

        // Apply AXI-Lite writes (sequentially in terms of next values)
        if (reg_write) begin
            unique case (reg_addr)
                REG_CTRL_I[2:0]: begin
                    if (reg_wstrb[0]) ctrl_d = reg_wdata;
                end
                REG_STATUS_I[2:0]: begin
                    // Optional: allow SW to clear done/error by writing 1s
                    if (reg_wstrb[0]) begin
                        status_d[1] = status_q[1] & ~reg_wdata[1]; // write-1-to-clear done
                        status_d[2] = status_q[2] & ~reg_wdata[2]; // write-1-to-clear error
                    end
                end
                REG_LEN_I[2:0]: begin
                    if (reg_wstrb[0]) len_d = reg_wdata;
                end
                REG_SRAM_I[2:0]: begin
                    if (reg_wstrb[0]) sram_base_d = reg_wdata[ADDR_WIDTH-1:0];
                end
                REG_TID_I[2:0]: begin
                    if (reg_wstrb[0]) tid_d = reg_wdata[STREAM_ID_W-1:0];
                end
                REG_STRIDE_I[2:0]: begin
                    if (reg_wstrb[0]) stride_d = reg_wdata;
                end
                default: begin end
            endcase
        end

        // FSM behavior
        unique case (state_q)

            ST_IDLE: begin
                status_d[0] = 1'b0; // busy
                // done/error retain until cleared, but new start clears done
                if (ctrl_q[0]) begin
                    status_d[1] = 1'b0; // clear done on new start
                    status_d[0] = 1'b1; // busy
                    state_d     = ST_SETUP;
                end
            end

            ST_SETUP: begin
                status_d[0]   = 1'b1;   // busy
                remaining_d   = len_q;  // length in words
                addr_d        = sram_base_q;
                state_d       = ctrl_q[1] ? ST_LOCAL2HOST : ST_HOST2LOCAL; // dir
            end

            ST_HOST2LOCAL: begin
                status_d[0] = 1'b1; // busy

                // Drive outputs for this state
                // ready when we can accept and issue SRAM write this cycle
                // (simple: tie ready to sram_cmd_ready; valid only when tvalid)
                // Use registered outputs from always_comb "outputs" block? We'll assign here:
                // (We?re still in always_comb, okay to assign outputs here directly)
                s_axis_tready  = sram_cmd_ready;
                sram_cmd_valid = s_axis_tvalid;
                sram_cmd_write = 1'b1;
                sram_cmd_addr  = addr_q;
                sram_cmd_wdata = s_axis_tdata;

                // fire when SRAM accepted a write AND stream beat is valid
                h2l_fire = s_axis_tvalid && sram_cmd_ready;

                if (h2l_fire) begin
                    // advance address by stride (default 1 word)
                    addr_d      = addr_q + (stride_q == '0 ? 1 : stride_q[ADDR_WIDTH-1:0]);
                    // remaining_d decrements when a beat commits
                    if (remaining_q != 0) remaining_d = remaining_q - 1;

                    // if that was the last word, finish
                    if (remaining_q == 1) begin
                        state_d = ST_DONE;
                    end
                end
            end

            ST_LOCAL2HOST: begin
                status_d[0] = 1'b1; // busy

                // Stream output is valid when SRAM response is valid
                m_axis_tvalid = sram_rsp_valid;

                // Pop when downstream accepts
                l2h_pop = sram_rsp_valid && m_axis_tready;

                // Issue a read when:
                // - we still have remaining words
                // - and we don't already have a pending response sitting there (sram_rsp_valid)
                // - and SRAM can accept a command
                l2h_issue_ok = (remaining_q != 0) && !sram_rsp_valid;
                l2h_issue    = l2h_issue_ok && sram_cmd_ready;

                sram_cmd_valid = l2h_issue_ok; // request until accepted
                sram_cmd_write = 1'b0;
                sram_cmd_addr  = addr_q;

                if (l2h_issue) begin
                    // advance address when we successfully launch a read
                    addr_d = addr_q + (stride_q == '0 ? 1 : stride_q[ADDR_WIDTH-1:0]);
                end

                if (l2h_pop) begin
                    if (remaining_q != 0) remaining_d = remaining_q - 1;
                    if (remaining_q == 1) begin
                        state_d = ST_DONE;
                    end
                end
            end

            ST_DONE: begin
                status_d[0] = 1'b0; // not busy
                status_d[1] = 1'b1; // done
                ctrl_d[0]   = 1'b0; // clear start
                state_d     = ST_IDLE;
            end

            default: begin
                state_d = ST_IDLE;
            end
        endcase
    end

    // ------------------------------------------------------------------------
    // Sequential: commit all registers (single driver)
    // ------------------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state_q      <= ST_IDLE;

            ctrl_q       <= '0;
            status_q     <= '0;
            len_q        <= '0;
            sram_base_q  <= '0;
            tid_q        <= '0;
            stride_q     <= '0;

            remaining_q  <= '0;
            addr_q       <= '0;
        end else begin
            state_q      <= state_d;

            ctrl_q       <= ctrl_d;
            status_q     <= status_d;
            len_q        <= len_d;
            sram_base_q  <= sram_base_d;
            tid_q        <= tid_d;
            stride_q     <= stride_d;

            remaining_q  <= remaining_d;
            addr_q       <= addr_d;
        end
    end

endmodule
