module tile_controller (
    input  logic        clk, rst_n,
    input  logic [31:0] reg_wdata,
    input  logic [2:0]  reg_addr,
    input  logic        reg_write,
    output gemm_config_t gemm_cfg,
    output logic        tile_busy, tile_done,
    output logic        load_weight, clear_acc, en_mac,
    output logic [1:0]  phase,
    output logic [7:0]  tile_m, tile_n, tile_k
);
    // Simple FSM: IDLE ? LOAD_A ? LOAD_B ? COMPUTE ? STORE_C ? DONE
    // Parse registers 0x00-0x1C for GEMM config
    // Sequence phases and assert control signals
    // Arbitrate SRAM access between DMA and compute phases
endmodule
