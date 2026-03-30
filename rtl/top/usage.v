import utils_pkg::*;

module mac_array_top (...);
    gemm_config_t cfg_reg;
    tile_config_t tile_size;

    // Use utility functions
    localparam int ADDR_W = clog2c(SCRATCHPAD_DEPTH);

    // Quantization
    always_ff @(posedge clk) begin
        quantized_a <= quantize_int8(fp_input, scale_reg, zero_point_reg);
    end

    // Priority arbiter
    next_grant = rr_arbiter(req_mask, prev_grant);

    // Assertions
    `ASSERT(!reset_n |-> (state != INVALID_STATE))
endmodule
