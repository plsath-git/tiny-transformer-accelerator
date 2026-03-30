// File: transformer_tile_top.sv
// Top-level 16x16 INT8 systolic array tile for transformer acceleration
// Integrates: MAC array, SRAM controller, address generator, DMA, AXI-Lite
// Weight-stationary GEMM dataflow: C[m,n] += sum_k A[m,k] * B[k,n]

//`include "utils_pkg.v"  // if not imported globally

module transformer_tile_top #(
    // Systolic array size
    parameter int NUM_ROWS   = 16,
    parameter int NUM_COLS   = 16,

    // Data widths (INT8 systolic array)
    parameter int DATA_WIDTH = 8,
    parameter int WGT_WIDTH  = 8,
    parameter int ACC_WIDTH  = 32,

    // Scratchpad
    parameter int SRAM_ADDR_W = 14,  // 16K entries
    parameter int SRAM_DATA_W = 32,

    // AXI-Lite
    parameter int AXI_ADDR_W  = 8,
    parameter int NUM_REGS    = 8
)(
    input  logic                        clk,
    input  logic                        rst_n,

    // ------------------------------------------------------------------------
    // AXI4-Lite slave interface (host control/status)
    // ------------------------------------------------------------------------
    input  logic [AXI_ADDR_W-1:0]       s_axi_awaddr,
    input  logic                        s_axi_awvalid,
    output logic                        s_axi_awready,
    input  logic [SRAM_DATA_W-1:0]      s_axi_wdata,
    input  logic [3:0]                  s_axi_wstrb,
    input  logic                        s_axi_wvalid,
    output logic                        s_axi_wready,
    output logic [1:0]                  s_axi_bresp,
    output logic                        s_axi_bvalid,
    input  logic                        s_axi_bready,

    input  logic [AXI_ADDR_W-1:0]       s_axi_araddr,
    input  logic                        s_axi_arvalid,
    output logic                        s_axi_arready,
    output logic [SRAM_DATA_W-1:0]      s_axi_rdata,
    output logic [1:0]                  s_axi_rresp,
    output logic                        s_axi_rvalid,
    input  logic                        s_axi_rready,

    // ------------------------------------------------------------------------
    // AXI4-Stream interfaces (host data movement)
    // ------------------------------------------------------------------------
    input  logic [SRAM_DATA_W-1:0]      s_axis_tdata,
    input  logic                        s_axis_tvalid,
    output logic                        s_axis_tready,
    input  logic [7:0]                  s_axis_tid,

    output logic [SRAM_DATA_W-1:0]      m_axis_tdata,
    output logic                        m_axis_tvalid,
    input  logic                        m_axis_tready,
    output logic [7:0]                  m_axis_tid
);

    // Import utilities
    // import utils_pkg::*;

//typedef struct packed {
//    logic [15:0] m;   // total M (or tile dims, your choice)
//    logic [15:0] n;   // total N
//    logic [15:0] k;   // total K
//    logic [7:0]  m_tile;
//    logic [7:0]  n_tile;
//    logic [7:0]  k_tile;
//} tile_config_t;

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
    // Internal signals
    // ------------------------------------------------------------------------

    // Register interface (from AXI-Lite to all consumers)
    logic [NUM_REGS*SRAM_DATA_W-1:0] reg_rdata;
    logic [$clog2(NUM_REGS)-1:0]    reg_addr;
    logic                           reg_read;
    logic                           reg_write;
    logic [SRAM_DATA_W-1:0]         reg_wdata;
    logic [3:0]                     reg_wstrb;

    // SRAM controller interface
    logic                           sram_cmd_valid;
    logic                           sram_cmd_ready;
    logic                           sram_cmd_write;
    logic [SRAM_ADDR_W-1:0]         sram_cmd_addr;
    logic [SRAM_DATA_W-1:0]         sram_cmd_wdata;
    logic [SRAM_DATA_W-1:0]         sram_rsp_rdata;
    logic                           sram_rsp_valid;

    // MAC array interface
    logic                           load_weight;
    logic                           clear_acc;
    logic                           en_mac;
    logic signed [NUM_ROWS*DATA_WIDTH-1:0] act_in_bus;
    logic signed [NUM_COLS*WGT_WIDTH-1:0]  wgt_in_bus;
    logic signed [NUM_ROWS*NUM_COLS*ACC_WIDTH-1:0] acc_out_bus;

    // Tile controller signals
    gemm_config_t                   gemm_cfg;
    logic [7:0]                     tile_m, tile_n, tile_k;
    logic [1:0]                     phase;  // 00=LD_A, 01=LD_B, 10=LD_C, 11=ST_C
    logic                           tile_busy;
    logic                           tile_done;

    // ------------------------------------------------------------------------
    // AXI-Lite slave (control/status registers)
    // ------------------------------------------------------------------------
    axi_lite_slave #(
        .ADDR_WIDTH(AXI_ADDR_W),
        .NUM_REGS(NUM_REGS),
        .REG_WIDTH(SRAM_DATA_W)
    ) u_axi_lite (
        .clk(clk),
        .rst_n(rst_n),
        .s_axi_awaddr(s_axi_awaddr),
        .s_axi_awvalid(s_axi_awvalid),
        .s_axi_awready(s_axi_awready),
        .s_axi_wdata(s_axi_wdata),
        .s_axi_wstrb(s_axi_wstrb),
        .s_axi_wvalid(s_axi_wvalid),
        .s_axi_wready(s_axi_wready),
        .s_axi_bresp(s_axi_bresp),
        .s_axi_bvalid(s_axi_bvalid),
        .s_axi_bready(s_axi_bready),
        .s_axi_araddr(s_axi_araddr),
        .s_axi_arvalid(s_axi_arvalid),
        .s_axi_arready(s_axi_arready),
        .s_axi_rdata(s_axi_rdata),
        .s_axi_rresp(s_axi_rresp),
        .s_axi_rvalid(s_axi_rvalid),
        .s_axi_rready(s_axi_rready),

        .reg_rdata(reg_rdata),
        .reg_addr(reg_addr),
        .reg_read(reg_read),
        .reg_write(reg_write),
        .reg_wdata(reg_wdata),
        .reg_wstrb(reg_wstrb)
    );

    // ------------------------------------------------------------------------
    // SRAM controller + bank
    // ------------------------------------------------------------------------
    sram_ctrl #(
        .ADDR_WIDTH(SRAM_ADDR_W),
        .DATA_WIDTH(SRAM_DATA_W)
    ) u_sram_ctrl (
        .clk(clk),
        .rst_n(rst_n),
        .cmd_valid(sram_cmd_valid),
        .cmd_ready(sram_cmd_ready),
        .cmd_write(sram_cmd_write),
        .cmd_addr(sram_cmd_addr),
        .cmd_wdata(sram_cmd_wdata),
        .rsp_valid(sram_rsp_valid),
        .rsp_rdata(sram_rsp_rdata)
    );

    sram_bank #(
        .ADDR_WIDTH(SRAM_ADDR_W),
        .DATA_WIDTH(SRAM_DATA_W)
    ) u_sram_bank (
        .clk(clk),
        .rst_n(rst_n),
        .en(sram_cmd_valid && sram_cmd_ready),
        .we(sram_cmd_write),
        .addr(sram_cmd_addr),
        .wdata(sram_cmd_wdata),
        .rdata(sram_rsp_rdata),
        .rvalid(sram_rsp_valid)
    );

    // ------------------------------------------------------------------------
    // DMA engine (host ? scratchpad)
    // ------------------------------------------------------------------------
    dma_engine #(
        .ADDR_WIDTH(SRAM_ADDR_W),
        .DATA_WIDTH(SRAM_DATA_W)
    ) u_dma (
        .clk(clk),
        .rst_n(rst_n),
        .reg_wdata(reg_wdata),
        .reg_addr(reg_addr[2:0]),  // DMA registers at 0x20+
        .reg_write(reg_write),
        .reg_wstrb(reg_wstrb),
        .reg_rdata(/* connect to reg_rdata slice */),
        .s_axis_tdata(s_axis_tdata),
        .s_axis_tvalid(s_axis_tvalid),
        .s_axis_tready(s_axis_tready),
        .s_axis_tid(s_axis_tid),
        .m_axis_tdata(m_axis_tdata),
        .m_axis_tvalid(m_axis_tvalid),
        .m_axis_tready(m_axis_tready),
        .m_axis_tid(m_axis_tid),
        .sram_cmd_valid(dma_sram_cmd_valid),
        .sram_cmd_ready(dma_sram_cmd_ready),
        .sram_cmd_write(dma_sram_cmd_write),
        .sram_cmd_addr(dma_sram_cmd_addr),
        .sram_cmd_wdata(dma_sram_cmd_wdata),
        .sram_rsp_rdata(sram_rsp_rdata),
        .sram_rsp_valid(sram_rsp_valid)
    );

    // ------------------------------------------------------------------------
    // 16x16 systolic MAC array
    // ------------------------------------------------------------------------
    mac_array #(
        .NUM_ROWS(NUM_ROWS),
        .NUM_COLS(NUM_COLS),
        .DATA_WIDTH(DATA_WIDTH),
        .WGT_WIDTH(WGT_WIDTH),
        .ACC_WIDTH(ACC_WIDTH)
    ) u_mac_array (
        .clk(clk),
        .rst_n(rst_n),
        .load_weight(load_weight),
        .clear_acc(clear_acc),
        .en_mac(en_mac),
        .act_in_bus(act_in_bus),
        .wgt_in_bus(wgt_in_bus),
        .acc_out_bus(acc_out_bus)
    );

    // ------------------------------------------------------------------------
    // Address generator for tiled GEMM
    // ------------------------------------------------------------------------
    address_generator #(
        .ADDR_WIDTH(SRAM_ADDR_W)
    ) u_addr_gen (
        .clk(clk),
        .rst_n(rst_n),
        .cfg_valid(/* from tile FSM */),
        .cfg_ready(/* to tile FSM */),
        .cfg_base_a(gemm_cfg.base_a),
        .cfg_base_b(gemm_cfg.base_b),
        .cfg_base_c(gemm_cfg.base_c),
        .tile_m(tile_m),
        .tile_n(tile_n),
        .tile_k(tile_k),
        .phase(phase),
        .addr_valid(sram_cmd_valid),
        .addr_ready(sram_cmd_ready),
        .addr_write(sram_cmd_write),
        .addr_out(sram_cmd_addr),
        .bank_sel(/* to multi-bank selector */)
    );

    // ------------------------------------------------------------------------
    // Tile controller FSM (connects everything)
    // ------------------------------------------------------------------------
    tile_controller u_tile_ctrl (
        .clk(clk),
        .rst_n(rst_n),
        .reg_wdata(reg_wdata),
        .reg_addr(reg_addr),
        .reg_write(reg_write),
        .gemm_cfg(gemm_cfg),
        .tile_busy(tile_busy),
        .tile_done(tile_done),
        .load_weight(load_weight),
        .clear_acc(clear_acc),
        .en_mac(en_mac),
        .phase(phase),
        .tile_m(tile_m),
        .tile_n(tile_n),
        .tile_k(tile_k),
        // SRAM/DMA arbitration
        .dma_cmd_valid(dma_sram_cmd_valid),
        .dma_cmd_ready(dma_sram_cmd_ready),
        .compute_cmd_valid(/* from addr_gen */),
        .compute_cmd_ready(/* to addr_gen */)
    );

endmodule
