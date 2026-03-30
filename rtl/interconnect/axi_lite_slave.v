// File: axi_lite_slave.sv
// AXI4-Lite slave for tiny-transformer-accelerator control/status
// - 8 x 32-bit registers (256 bytes address space)
// - Standard AXI4-Lite protocol with skid buffering
// - Single clock domain

module axi_lite_slave #(
    parameter int ADDR_WIDTH = 8,     // log2(num_regs), supports 256 regs max
    parameter int NUM_REGS   = 8,     // actual registers used
    parameter int REG_WIDTH  = 32
)(
    input  logic                     clk,
    input  logic                     rst_n,

    // AXI4-Lite Write Address Channel
    input  logic [ADDR_WIDTH-1:0]    s_axi_awaddr,
    input  logic                     s_axi_awvalid,
    output logic                     s_axi_awready,

    // AXI4-Lite Write Data Channel
    input  logic [REG_WIDTH-1:0]     s_axi_wdata,
    input  logic [3:0]               s_axi_wstrb,
    input  logic                     s_axi_wvalid,
    output logic                     s_axi_wready,

    // AXI4-Lite Write Response Channel
    output logic [1:0]               s_axi_bresp,
    output logic                     s_axi_bvalid,
    input  logic                     s_axi_bready,

    // AXI4-Lite Read Address Channel
    input  logic [ADDR_WIDTH-1:0]    s_axi_araddr,
    input  logic                     s_axi_arvalid,
    output logic                     s_axi_arready,

    // AXI4-Lite Read Data Channel
    output logic [REG_WIDTH-1:0]     s_axi_rdata,
    output logic [1:0]               s_axi_rresp,
    output logic                     s_axi_rvalid,
    input  logic                     s_axi_rready,

    // Register interface to tile (wishbone-like)
    output logic [NUM_REGS*REG_WIDTH-1:0] reg_rdata,
    output logic [$clog2(NUM_REGS)-1:0]   reg_addr,
    output logic                          reg_read,
    output logic                          reg_write,
    input  logic [REG_WIDTH-1:0]          reg_wdata,
    output logic [3:0]                    reg_wstrb
);

    // Register file
    logic [REG_WIDTH-1:0] regs [0:NUM_REGS-1];

    // Write address skid buffer
    logic [ADDR_WIDTH-1:0] awaddr_q;
    logic                  awaddr_valid_q;
    logic                  awaddr_ready;

    // Write data skid buffer
    logic [REG_WIDTH-1:0]  wdata_q;
    logic [3:0]            wstrb_q;
    logic                  wdata_valid_q;
    logic                  wdata_ready;

    // Read address skid buffer
    logic [ADDR_WIDTH-1:0] araddr_q;
    logic                  araddr_valid_q;
    logic                  araddr_ready;

    // Response logic
    logic                  write_done;
    logic                  read_done;

   wire [$clog2(NUM_REGS)-1:0] reg_addr_wr;
   wire [$clog2(NUM_REGS)-1:0] reg_addr_rd;

    // Write address channel
    assign s_axi_awready = awaddr_ready;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            awaddr_q      <= '0;
            awaddr_valid_q <= 1'b0;
        end else begin
            if (s_axi_awvalid && s_axi_awready) begin
                awaddr_q      <= s_axi_awaddr;
                awaddr_valid_q <= 1'b1;
            end else if (awaddr_ready && !s_axi_awvalid) begin
                awaddr_valid_q <= 1'b0;
            end
        end
    end
    assign awaddr_ready = !awaddr_valid_q || (awaddr_valid_q && write_done);

    // Write data channel
    assign s_axi_wready = wdata_ready;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wdata_q     <= '0;
            wstrb_q     <= '0;
            wdata_valid_q <= 1'b0;
        end else begin
            if (s_axi_wvalid && s_axi_wready) begin
                wdata_q      <= s_axi_wdata;
                wstrb_q      <= s_axi_wstrb;
                wdata_valid_q <= 1'b1;
            end else if (wdata_ready && !s_axi_wvalid) begin
                wdata_valid_q <= 1'b0;
            end
        end
    end
    assign wdata_ready = !wdata_valid_q || (wdata_valid_q && write_done);

    // Write transaction complete
    assign write_done = awaddr_valid_q && wdata_valid_q &&
                       !s_axi_bvalid && !s_axi_bready;

    // Write register logic (when both AW and W channels complete)
    always_ff @(posedge clk) begin
        if (write_done) begin
            automatic logic [$clog2(NUM_REGS)-1:0] reg_idx = awaddr_q[$clog2(NUM_REGS)-1:0];
            if (reg_idx < NUM_REGS) begin
                for (int i = 0; i < 4; i++) begin
                    if (wstrb_q[i])
                        regs[reg_idx][(i+1)*8-1 -: 8] <= wdata_q[(i+1)*8-1 -: 8];
                end
            end
        end
    end

    // Write response channel (OKAY)
    assign s_axi_bresp = 2'b00;  // OKAY
    assign s_axi_bvalid = awaddr_valid_q && wdata_valid_q;
    // bvalid cleared when master accepts response

    // Read address channel
    assign s_axi_arready = araddr_ready;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            araddr_q      <= '0;
            araddr_valid_q <= 1'b0;
        end else begin
            if (s_axi_arvalid && s_axi_arready) begin
                araddr_q      <= s_axi_araddr;
                araddr_valid_q <= 1'b1;
            end else if (araddr_ready && !s_axi_arvalid) begin
                araddr_valid_q <= 1'b0;
            end
        end
    end
    assign araddr_ready = !araddr_valid_q || read_done;

    // Read data channel
    assign s_axi_rresp = 2'b00;  // OKAY
    assign read_done = araddr_valid_q && s_axi_rvalid && s_axi_rready;

    // Latch read data when AR channel completes
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s_axi_rvalid <= 1'b0;
        end else if (araddr_valid_q && !s_axi_rvalid) begin
            s_axi_rvalid <= 1'b1;
        end else if (s_axi_rvalid && s_axi_rready) begin
            s_axi_rvalid <= 1'b0;
        end
    end

    // Register file read mux
    always_ff @(posedge clk) begin
        if (araddr_valid_q && !s_axi_rvalid) begin
            automatic logic [$clog2(NUM_REGS)-1:0] reg_idx = araddr_q[$clog2(NUM_REGS)-1:0];
            if (reg_idx < NUM_REGS) begin
                s_axi_rdata <= regs[reg_idx];
            end else begin
                s_axi_rdata <= '0;
            end
        end
    end

    // Register interface to tile logic
    // Connect these to your tile controller's register map
    assign reg_rdata  = {regs[NUM_REGS-1], regs[NUM_REGS-2], /* ... */ regs[0]};

   assign reg_addr_wr = awaddr_q[$clog2(NUM_REGS)-1:0];
   assign reg_addr_rd = araddr_q[$clog2(NUM_REGS)-1:0];

   assign reg_addr = reg_write ? reg_addr_wr : reg_addr_rd;

    assign reg_read   = araddr_valid_q;
    assign reg_write  = write_done;
    assign reg_wdata  = wdata_q;
    assign reg_wstrb  = wstrb_q;

endmodule
