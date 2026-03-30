// File: mac_array.sv
// 16x16 systolic INT8 MAC array for matrix multiplication
// - Weight-stationary: weights preloaded from top, then reused
// - Activations stream in from the left edge
// - Each cell produces its own accumulated partial sum (C tile)
//
// NOTE: This assumes a mac_cell.sv with the interface discussed previously.

module mac_array #(
    parameter int NUM_ROWS   = 16,
    parameter int NUM_COLS   = 16,
    parameter int DATA_WIDTH = 8,
    parameter int WGT_WIDTH  = 8,
    parameter int ACC_WIDTH  = 32
)(
    input  logic                               clk,
    input  logic                               rst_n,

    // Global control for now (you can refine later)
    input  logic                               load_weight,  // assert during weight load phase
    input  logic                               clear_acc,    // clear all accumulators
    input  logic                               en_mac,       // enable MAC operations

    // Left-edge activations: one lane per row
    // act_in_bus[row] = act_in_bus[(row+1)*DATA_WIDTH-1 -: DATA_WIDTH]
    input  logic signed [NUM_ROWS*DATA_WIDTH-1:0] act_in_bus,

    // Top-edge weights: one lane per column
    // wgt_in_bus[col] = wgt_in_bus[(col+1)*WGT_WIDTH-1 -: WGT_WIDTH]
    input  logic signed [NUM_COLS*WGT_WIDTH-1:0]  wgt_in_bus,

    // Per-cell accumulator outputs, flattened ROW-major:
    // acc_out_bus[(row*NUM_COLS+col+1)*ACC_WIDTH-1 -: ACC_WIDTH]
    output logic signed [NUM_ROWS*NUM_COLS*ACC_WIDTH-1:0] acc_out_bus
);

    // ------------------------------------------------------------------------
    // Internal wiring: data, weight, accumulator
    // ------------------------------------------------------------------------

    // data_wire[row][col] is input to cell(row,col) from left
    logic signed [DATA_WIDTH-1:0] data_wire   [0:NUM_ROWS-1][0:NUM_COLS];

    // weight_wire[row][col] is input to cell(row,col) from top
    logic signed [WGT_WIDTH-1:0]  weight_wire [0:NUM_ROWS][0:NUM_COLS-1];

    // Each cell has its own accumulator; we keep a registered copy in acc_reg
    logic signed [ACC_WIDTH-1:0]  acc_reg     [0:NUM_ROWS-1][0:NUM_COLS-1];

    // ------------------------------------------------------------------------
    // Boundary assignments
    // ------------------------------------------------------------------------

    genvar r, c;

    // Left boundary: activations into column 0
    generate
        for (r = 0; r < NUM_ROWS; r++) begin : GEN_ACT_IN
            assign data_wire[r][0] =
                act_in_bus[(r+1)*DATA_WIDTH-1 -: DATA_WIDTH];
        end
    endgenerate

    // Top boundary: weights into row 0
    generate
        for (c = 0; c < NUM_COLS; c++) begin : GEN_WGT_IN
            assign weight_wire[0][c] =
                wgt_in_bus[(c+1)*WGT_WIDTH-1 -: WGT_WIDTH];
        end
    endgenerate

    // ------------------------------------------------------------------------
    // Instantiate 16x16 MAC cells
    // ------------------------------------------------------------------------

    generate
        for (r = 0; r < NUM_ROWS; r++) begin : GEN_ROWS
            for (c = 0; c < NUM_COLS; c++) begin : GEN_COLS

                logic signed [DATA_WIDTH-1:0] data_out_cell;
                logic signed [WGT_WIDTH-1:0]  weight_out_cell;
                logic signed [ACC_WIDTH-1:0]  acc_out_cell;

                mac_cell #(
                    .DATA_WIDTH (DATA_WIDTH),
                    .WGT_WIDTH  (WGT_WIDTH),
                    .ACC_WIDTH  (ACC_WIDTH)
                ) u_mac_cell (
                    .clk         (clk),
                    .rst_n       (rst_n),

                    .load_weight (load_weight),
                    .clear_acc   (clear_acc),
                    .en_mac      (en_mac),

                    .data_in     (data_wire[r][c]),
                    .weight_in   (weight_wire[r][c]),
                    .acc_in      (acc_reg[r][c]),   // feed back previous value

                    .data_out    (data_out_cell),
                    .weight_out  (weight_out_cell),
                    .acc_out     (acc_out_cell)
                );

                // Systolic propagation
                assign data_wire[r][c+1]   = data_out_cell;   // to the right
                assign weight_wire[r+1][c] = weight_out_cell; // downward

                // Register the accumulator for this cell
                always_ff @(posedge clk or negedge rst_n) begin
                    if (!rst_n) begin
                        acc_reg[r][c] <= '0;
                    end else if (clear_acc) begin
                        acc_reg[r][c] <= '0;
                    end else begin
                        acc_reg[r][c] <= acc_out_cell;
                    end
                end

                // Flattened output bus (ROW-major)
                localparam int ACC_IDX = (r*NUM_COLS + c);
                always_comb begin
                    acc_out_bus[(ACC_IDX+1)*ACC_WIDTH-1 -: ACC_WIDTH] = acc_out_cell;
                end

            end
        end
    endgenerate

endmodule
