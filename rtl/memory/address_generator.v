// File: address_generator.sv
// Tiled GEMM address generator for scratchpad access
// Generates addresses for A, B, C matrices with proper tiling/striding
// Supports classic weight-stationary GEMM dataflow
//
// For GEMM C[m][n] += sum_k A[m][k] * B[k][n]
// - Tile A: block M_Tile x K_Tile
// - Tile B: block K_Tile x N_Tile
// - Tile C: block M_Tile x N_Tile
// - K dimension handled via multiple passes (accumulate into C)

module address_generator #(
    parameter int ADDR_WIDTH  = 14,    // scratchpad address width
    parameter int M_TILE      = 16,    // rows per A/C tile
    parameter int N_TILE      = 16,    // cols per B/C tile
    parameter int K_TILE      = 64,    // contraction dimension tile
    parameter int M_STRIDE    = 512,   // rows between A/C tiles (outer M)
    parameter int N_STRIDE    = 512,   // cols between B/C tiles (outer N)
    parameter int K_STRIDE    = 512    // stride for K dimension in A (and row stride in B, if packed that way)
)(
    input  logic                     clk,
    input  logic                     rst_n,

    // Configuration (loaded once per GEMM)
    input  logic                     cfg_valid,
    output logic                     cfg_ready,
    input  logic [ADDR_WIDTH-1:0]    cfg_base_a,
    input  logic [ADDR_WIDTH-1:0]    cfg_base_b,
    input  logic [ADDR_WIDTH-1:0]    cfg_base_c,

    // GEMM progress (from outer controller)
    input  logic [7:0]               tile_m,
    input  logic [7:0]               tile_n,
    input  logic [7:0]               tile_k,

    // Phase control
    input  logic [1:0]               phase,      // 00=load_A, 01=load_B, 10=load_C, 11=store_C

    // Address output to SRAM controller
    output logic                     addr_valid,
    input  logic                     addr_ready,
    output logic                     addr_write, // 1=write addr, 0=read addr
    output logic [ADDR_WIDTH-1:0]    addr_out,
    output logic [3:0]               bank_sel
);

    // ------------------------------------------------------------
    // Types / locals
    // ------------------------------------------------------------
    typedef enum logic [2:0] {
        ST_CONFIG  = 3'b000,
        ST_IDLE    = 3'b001,
        ST_LOAD_A  = 3'b010,
        ST_LOAD_B  = 3'b011,
        ST_LOAD_C  = 3'b100,
        ST_STORE_C = 3'b101
    } state_e;

    localparam int M_CNT_W = (M_TILE <= 1) ? 1 : $clog2(M_TILE);
    localparam int N_CNT_W = (N_TILE <= 1) ? 1 : $clog2(N_TILE);
    localparam int K_CNT_W = (K_TILE <= 1) ? 1 : $clog2(K_TILE);

    // Registered config
    logic [ADDR_WIDTH-1:0] base_a_reg, base_b_reg, base_c_reg;

    // State / counters (sequential ?truth?)
    state_e                state_q, state_d;
    logic [M_CNT_W-1:0]    cnt_m_q, cnt_m_d;
    logic [N_CNT_W-1:0]    cnt_n_q, cnt_n_d;
    logic [K_CNT_W-1:0]    cnt_k_q, cnt_k_d;

    // Handy ?last? flags
    logic last_m, last_n, last_k;

   logic  beat;

    assign last_m = (cnt_m_q == M_TILE-1);
    assign last_n = (cnt_n_q == N_TILE-1);
    assign last_k = (cnt_k_q == K_TILE-1);

    // Ready only in CONFIG state
    assign cfg_ready = (state_q == ST_CONFIG);

    // ------------------------------------------------------------
    // Config registers
    // ------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            base_a_reg <= '0;
            base_b_reg <= '0;
            base_c_reg <= '0;
        end else if (cfg_valid && cfg_ready) begin
            base_a_reg <= cfg_base_a;
            base_b_reg <= cfg_base_b;
            base_c_reg <= cfg_base_c;
        end
    end

    // ------------------------------------------------------------
    // Address helpers (pure combinational)
    // ------------------------------------------------------------
    function automatic logic [ADDR_WIDTH-1:0] addr_a(
        input logic [7:0] ti_m,
        input logic [7:0] ti_k,
        input logic [M_CNT_W-1:0] cm,
        input logic [K_CNT_W-1:0] ck
    );
        // A[ti_m*M_STRIDE + cm][ti_k*K_TILE + ck]
        addr_a = base_a_reg
               + ( (ti_m * M_STRIDE + cm) * K_STRIDE )
               + ( (ti_k * K_TILE)  + ck );
    endfunction

    function automatic logic [ADDR_WIDTH-1:0] addr_b(
        input logic [7:0] ti_k,
        input logic [7:0] ti_n,
        input logic [K_CNT_W-1:0] ck,
        input logic [N_CNT_W-1:0] cn
    );
        // B[ti_k*K_TILE + ck][ti_n*N_TILE + cn]
        addr_b = base_b_reg
               + ( (ti_k * K_TILE + ck) * N_STRIDE )
               + ( (ti_n * N_TILE) + cn );
    endfunction

    function automatic logic [ADDR_WIDTH-1:0] addr_c(
        input logic [7:0] ti_m,
        input logic [7:0] ti_n,
        input logic [M_CNT_W-1:0] cm,
        input logic [N_CNT_W-1:0] cn
    );
        // C[ti_m*M_STRIDE + cm][ti_n*N_TILE + cn]
        addr_c = base_c_reg
               + ( (ti_m * M_STRIDE + cm) * N_STRIDE )
               + ( (ti_n * N_TILE) + cn );
    endfunction

    // ------------------------------------------------------------
    // Default outputs and next-state logic
    // ------------------------------------------------------------
    always_comb begin
        // Defaults
        state_d    = state_q;
        cnt_m_d    = cnt_m_q;
        cnt_n_d    = cnt_n_q;
        cnt_k_d    = cnt_k_q;

        addr_valid = 1'b0;
        addr_write = 1'b0;
        addr_out   = '0;
        bank_sel   = '0;

        // Convenience: only advance counters on a successful ?beat?
        beat = addr_valid && addr_ready;

        unique case (state_q)

            ST_CONFIG: begin
                // Wait for cfg_valid handshake
                if (cfg_valid) begin
                    state_d = ST_IDLE;
                    cnt_m_d = '0;
                    cnt_n_d = '0;
                    cnt_k_d = '0;
                end
            end

            ST_IDLE: begin
                // Decide which phase to enter (don?t assume sequencing)
                cnt_m_d = '0;
                cnt_n_d = '0;
                cnt_k_d = '0;

                unique case (phase)
                    2'b00: state_d = ST_LOAD_A;
                    2'b01: state_d = ST_LOAD_B;
                    2'b10: state_d = ST_LOAD_C;
                    2'b11: state_d = ST_STORE_C;
                    default: state_d = ST_IDLE;
                endcase
            end

            // -------------------------
            // LOAD A: iterate (m,k)
            // -------------------------
            ST_LOAD_A: begin
                // If phase changed, follow it immediately
                if (phase != 2'b00) begin
                    state_d = (phase == 2'b01) ? ST_LOAD_B :
                              (phase == 2'b10) ? ST_LOAD_C :
                              (phase == 2'b11) ? ST_STORE_C : ST_IDLE;
                    cnt_m_d = '0; cnt_n_d = '0; cnt_k_d = '0;
                end else begin
                    addr_valid = 1'b1;
                    addr_write = 1'b0;
                    addr_out   = addr_a(tile_m, tile_k, cnt_m_q, cnt_k_q);
                    bank_sel   = cnt_m_q[3:0];

                    if (addr_ready) begin
                        if (last_k) begin
                            cnt_k_d = '0;
                            if (last_m) begin
                                cnt_m_d = '0;
                                state_d = ST_IDLE; // done with A phase; wait for controller to switch phase
                            end else begin
                                cnt_m_d = cnt_m_q + 1'b1;
                            end
                        end else begin
                            cnt_k_d = cnt_k_q + 1'b1;
                        end
                    end
                end
            end

            // -------------------------
            // LOAD B: iterate (k,n)
            // -------------------------
            ST_LOAD_B: begin
                if (phase != 2'b01) begin
                    state_d = (phase == 2'b00) ? ST_LOAD_A :
                              (phase == 2'b10) ? ST_LOAD_C :
                              (phase == 2'b11) ? ST_STORE_C : ST_IDLE;
                    cnt_m_d = '0; cnt_n_d = '0; cnt_k_d = '0;
                end else begin
                    addr_valid = 1'b1;
                    addr_write = 1'b0;
                    addr_out   = addr_b(tile_k, tile_n, cnt_k_q, cnt_n_q);
                    bank_sel   = cnt_n_q[3:0];

                    if (addr_ready) begin
                        if (last_n) begin
                            cnt_n_d = '0;
                            if (last_k) begin
                                cnt_k_d = '0;
                                state_d = ST_IDLE; // done with B phase
                            end else begin
                                cnt_k_d = cnt_k_q + 1'b1;
                            end
                        end else begin
                            cnt_n_d = cnt_n_q + 1'b1;
                        end
                    end
                end
            end

            // -------------------------
            // LOAD C: iterate (m,n)
            // -------------------------
            ST_LOAD_C: begin
                if (phase != 2'b10) begin
                    state_d = (phase == 2'b00) ? ST_LOAD_A :
                              (phase == 2'b01) ? ST_LOAD_B :
                              (phase == 2'b11) ? ST_STORE_C : ST_IDLE;
                    cnt_m_d = '0; cnt_n_d = '0; cnt_k_d = '0;
                end else begin
                    addr_valid = 1'b1;
                    addr_write = 1'b0;
                    addr_out   = addr_c(tile_m, tile_n, cnt_m_q, cnt_n_q);
                    //bank_sel = (cnt_m_q + cnt_n_q)[3:0];
		    bank_sel   = (cnt_m_q + cnt_n_q) & 4'hF;

                    if (addr_ready) begin
                        if (last_n) begin
                            cnt_n_d = '0;
                            if (last_m) begin
                                cnt_m_d = '0;
                                state_d = ST_IDLE; // done with C load phase
                            end else begin
                                cnt_m_d = cnt_m_q + 1'b1;
                            end
                        end else begin
                            cnt_n_d = cnt_n_q + 1'b1;
                        end
                    end
                end
            end

            // -------------------------
            // STORE C: iterate (m,n), write
            // -------------------------
            ST_STORE_C: begin
                if (phase != 2'b11) begin
                    state_d = (phase == 2'b00) ? ST_LOAD_A :
                              (phase == 2'b01) ? ST_LOAD_B :
                              (phase == 2'b10) ? ST_LOAD_C : ST_IDLE;
                    cnt_m_d = '0; cnt_n_d = '0; cnt_k_d = '0;
                end else begin
                    addr_valid = 1'b1;
                    addr_write = 1'b1;
                    addr_out   = addr_c(tile_m, tile_n, cnt_m_q, cnt_n_q);
                    //bank_sel   = (cnt_m_q + cnt_n_q)[3:0];
                    bank_sel   = (cnt_m_q + cnt_n_q)& 4'hF;

                    if (addr_ready) begin
                        if (last_n) begin
                            cnt_n_d = '0;
                            if (last_m) begin
                                cnt_m_d = '0;
                                state_d = ST_IDLE; // store done
                            end else begin
                                cnt_m_d = cnt_m_q + 1'b1;
                            end
                        end else begin
                            cnt_n_d = cnt_n_q + 1'b1;
                        end
                    end
                end
            end

            default: begin
                state_d = ST_IDLE;
            end
        endcase
    end

    // ------------------------------------------------------------
    // Sequential: state/counters update
    // ------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state_q <= ST_CONFIG;
            cnt_m_q <= '0;
            cnt_n_q <= '0;
            cnt_k_q <= '0;
        end else begin
            state_q <= state_d;
            cnt_m_q <= cnt_m_d;
            cnt_n_q <= cnt_n_d;
            cnt_k_q <= cnt_k_d;
        end
    end

endmodule
