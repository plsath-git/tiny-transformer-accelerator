// File: activation_unit.sv
// Simple activation unit for tiny-transformer-accelerator
// - Supports: identity, ReLU
// - Parameterizable input/output width
// - Can be instantiated per element (e.g., per output neuron / MAC cell)
//
// Typical usage:
//   - Place after accumulation and (optionally) scaling/quantization
//   - Drive `mode` from a control register or tie-off in simple designs

module activation_unit #(
    parameter int DATA_WIDTH = 32  // width of input/output data
)(
    input  logic                      clk,
    input  logic                      rst_n,

    // Control: 2-bit mode for now
    //  2'b00 : identity (no activation)
//  2'b01 : ReLU (y = max(0, x))
//  others: reserved (currently treated as identity)
    input  logic [1:0]                mode,

    // Data interface
    input  logic signed [DATA_WIDTH-1:0] data_in,
    input  logic                        data_in_valid,
    output logic                        data_in_ready,

    output logic signed [DATA_WIDTH-1:0] data_out,
    output logic                        data_out_valid,
    input  logic                        data_out_ready
);

    // Simple valid/ready handshake: one-stage pipeline
    // Backpressure: if downstream not ready, we deassert ready upstream
    assign data_in_ready = (!data_out_valid) || data_out_ready;

    // Registered output
    logic signed [DATA_WIDTH-1:0] data_act_next;
    logic signed [DATA_WIDTH-1:0] data_act_reg;
    logic                         valid_next;
    logic                         valid_reg;

    // Combinational activation
    always_comb begin
        // Default: identity
        data_act_next = data_in;

        unique case (mode)
            2'b00: begin
                // Identity
                data_act_next = data_in;
            end
            2'b01: begin
                // ReLU: y = max(0, x)
                if (data_in < '0)
                    data_act_next = '0;
                else
                    data_act_next = data_in;
            end
            default: begin
                // Reserved modes: treat as identity for now
                data_act_next = data_in;
            end
        endcase

        // Valid propagation
        valid_next = data_in_valid && data_in_ready;
    end

    // Sequential pipeline register
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            data_act_reg  <= '0;
            valid_reg     <= 1'b0;
        end else begin
            if (data_in_ready) begin
                data_act_reg <= data_act_next;
                valid_reg    <= valid_next;
            end else begin
                // Hold output when stalled
                valid_reg <= valid_reg;
            end
        end
    end

    // Outputs
    assign data_out       = data_act_reg;
    assign data_out_valid = valid_reg;

endmodule
