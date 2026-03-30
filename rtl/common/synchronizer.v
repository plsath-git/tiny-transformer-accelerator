// File: synchronizer.sv
// 2-stage metastability-hardened synchronizer
// - Single-bit signal crossing between clock domains
// - Parameterizable stages (default: 2)
// - Optional edge detection pulses
// - Fully synthesizable (uses async preset/clear on FFs where available)

module synchronizer #(
    parameter int STAGES = 2,           // number of synchronizing FFs
    parameter int ENABLE_EVENTS = 1     // 1=generate rise/fall pulses
)(
    input  logic                     clk,           // destination clock domain
    input  logic                     rst_n,         // active-low async reset

    input  logic                     async_in,      // asynchronous input
    output logic                     sync_out,      // synchronized output

    output logic                     rise_edge_tick, // 1-cycle pulse on rising edge
    output logic                     fall_edge_tick  // 1-cycle pulse on falling edge
);

    // Synchronizer flip-flop chain
    logic [STAGES-1:0] sync_chain;

    // Shift register synchronizer (non-blocking for synthesis)
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sync_chain <= '0;
        end else begin
            sync_chain <= {sync_chain[STAGES-2:0], async_in};
        end
    end

    // Synchronized output (last stage)
    assign sync_out = sync_chain[STAGES-1];

    generate
        if (ENABLE_EVENTS == 1) begin : gen_edge_detect
            // Edge detection using previous stage vs output
            logic prev_sync;
            assign prev_sync = sync_chain[STAGES-2];

            assign rise_edge_tick = (sync_out != prev_sync) && (sync_out == 1'b1);
            assign fall_edge_tick = (sync_out != prev_sync) && (sync_out == 1'b0);
        end else begin : gen_no_events
            assign rise_edge_tick = 1'b0;
            assign fall_edge_tick = 1'b0;
        end
    endgenerate

endmodule
