// File: utils_pkg.sv
// Utility package for tiny-transformer-accelerator RTL
// Common types, functions, and constants

package utils_pkg;

    // ------------------------------------------------------------------------
    // Common typedefs
    // ------------------------------------------------------------------------

    typedef logic [7:0]   uint8_t;
    typedef logic [15:0]  uint16_t;
    typedef logic [31:0]  uint32_t;
    typedef logic [63:0]  uint64_t;

    typedef logic signed [7:0]  int8_t;
    typedef logic signed [15:0] int16_t;
    typedef logic signed [31:0] int32_t;
    typedef logic signed [63:0] int64_t;

    // INT8 systolic array types (matches your mac_cell.sv)
    typedef int8_t  activation_t;
    typedef int8_t  weight_t;
    typedef int32_t accum_t;

    // Matrix tile dimensions
    typedef struct packed {
        logic [7:0] m_rows;
        logic [7:0] n_cols;
        logic [9:0] k_depth;
    } tile_config_t;

    // GEMM configuration register
    typedef struct packed {
        logic [13:0] base_a;    // scratchpad base addr A
        logic [13:0] base_b;    // scratchpad base addr B
        logic [13:0] base_c;    // scratchpad base addr C
        tile_config_t tile_size;
        logic [7:0]   tile_m_idx;
        logic [7:0]   tile_n_idx;
        logic [7:0]   tile_k_idx;
    } gemm_config_t;

    // ------------------------------------------------------------------------
    // Math functions
    // ------------------------------------------------------------------------

    // Ceiling log2 (for address widths, FIFO depths)
    function automatic int clog2(input int value);
        return value == 0 ? 0 : $clog2(value);
    endfunction

    // Ceiling log2 ceiling (handles non-power-of-2)
    function automatic int clog2c(input int value);
        return value <= 1 ? 0 : $clog2(value - 1) + 1;
    endfunction

    // Power of 2 check
    function automatic logic is_pow2(input int value);
        return (value > 0) && ((value & (value - 1)) == 0);
    endfunction

    // Next power of 2
    function automatic int next_pow2(input int value);
        int log_val;
        if (value <= 1) return 1;
        log_val = $clog2(value - 1);
        return 1 << log_val;
    endfunction

    // Min/max
    function automatic int min(input int a, input int b);
        return a < b ? a : b;
    endfunction

    function automatic int max(input int a, input int b);
        return a > b ? a : b;
    endfunction

    // ------------------------------------------------------------------------
    // Bit manipulation
    // ------------------------------------------------------------------------

    // Count leading zeros
    function automatic int clz(input logic [31:0] value);
        for (int i = 31; i >= 0; i--) begin
            if (value[i]) return i;
        end
        return 32;
    endfunction

    // Count trailing zeros
    function automatic int ctz(input logic [31:0] value);
        for (int i = 0; i < 32; i++) begin
            if (value[i]) return i;
        end
        return 32;
    endfunction

    // Population count (hamming weight)
    function automatic int popcount(input logic [31:0] value);
        int count;
        for (int i = 0; i < 32; i++) begin
            count += value[i];
        end
        return count;
    endfunction

    // Reverse bits
    function automatic logic [31:0] bit_reverse(input logic [31:0] value);
        for (int i = 0; i < 32; i++) begin
            bit_reverse[i] = value[31-i];
        end
    endfunction

    // ------------------------------------------------------------------------
    // Fixed-point quantization helpers
    // ------------------------------------------------------------------------

    // INT8 quantization (FP32 -> INT8 with scale)
    function automatic int8_t quantize_int8(input logic signed [31:0] fp_value,
                                           input logic [7:0] scale,
                                           input logic [7:0] zero_point);
        int32_t scaled = (fp_value * 127) / scale + zero_point;
        return (scaled > 127)  ? int8_t'(127)  :
               (scaled < -128) ? int8_t'(-128) : int8_t'(scaled);
    endfunction

    // Dequantize INT8 -> FP32
    function automatic int32_t dequantize_int8(input int8_t quantized,
                                              input logic [7:0] scale,
                                              input logic [7:0] zero_point);
        return ((int32_t'(quantized) - zero_point) * scale) / 127;
    endfunction

    // ------------------------------------------------------------------------
    // AXI/Stream utilities
    // ------------------------------------------------------------------------

    // AXI4-Lite response encoding
    typedef enum logic [1:0] {
        AXI_RESP_OKAY    = 2'b00,
        AXI_RESP_EXOKAY  = 2'b01,
        AXI_RESP_SLVERR  = 2'b10,
        AXI_RESP_DECERR  = 2'b11
    } axi_resp_t;

    // Valid/ready handshake utilities
    function automatic logic handshake(input logic src_valid, input logic dst_ready);
        return src_valid && dst_ready;
    endfunction

    // ------------------------------------------------------------------------
    // State machine utilities
    // ------------------------------------------------------------------------

    // One-hot check
    function automatic logic is_onehot(input logic [31:0] value);
        return (popcount(value) == 1);
    endfunction

    // Priority encoder (highest bit set)
    function automatic logic [$clog2(32)-1:0] prio_enc_msb(input logic [31:0] value);
        prio_enc_msb = 31 - clz(value);
    endfunction

    // Round-robin arbiter selector
    function automatic logic [$clog2(8)-1:0] rr_arbiter(input logic [7:0] req_mask,
                                                        input logic [$clog2(8)-1:0] last_grant);
        logic [7:0] prio_mask;
        prio_mask = req_mask >> last_grant;
        if (|prio_mask == 0) prio_mask = req_mask;
        return prio_enc_msb(prio_mask);
    endfunction

    // ------------------------------------------------------------------------
    // Constants
    // ------------------------------------------------------------------------

    localparam logic [31:0] ALL_ZEROES  = 32'h00000000;
    localparam logic [31:0] ALL_ONES    = 32'hFFFFFFFF;
    localparam logic [31:0] WORD_ALIGN  = 32'hFFFFFFF0;

    // Default tile config for 16x16 systolic array
    localparam tile_config_t DEFAULT_TILE_CFG = '{
        m_rows: 8'd16,
        n_cols: 8'd16,
        k_depth: 10'd64
    };

    // ------------------------------------------------------------------------
    // Assertions (for simulation)
    // ------------------------------------------------------------------------

    `ifdef SIMULATION
    `define ASSERT(expr) \
        assert property (@(posedge clk) disable iff (!rst_n) expr) else \
        $error("ASSERT failed: %s at %s:%0d", `"expr`", `"__FILE__", `"__LINE__`)
    `else
    `define ASSERT(expr)
    `endif

endpackage : utils_pkg
