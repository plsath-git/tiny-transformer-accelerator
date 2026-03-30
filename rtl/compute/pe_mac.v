//==============================================================================
//  Module: pe_mac | File: pe_mac.v
//------------------------------------------------------------------------------
//  Description:
//      Processing Element (PE) Multiply-Accumulate (MAC) block used as the
//      fundamental compute unit in a systolic array for matrix multiplication,
//      such as those used in tiny transformer accelerators.
//
//      Each PE performs signed INT8 × INT8 multiplication and accumulates
//      results into a signed INT32 accumulator. The design follows an
//      output-stationary dataflow where partial sums remain local to each PE
//      while operands stream through the array.
//
//      Typical usage is within a 2D systolic array where:
//          (1) Activation data (A matrix elements) flow horizontally.
//          (2) Weight data (B matrix elements) flow vertically.
//          (3) Each PE accumulates one output element C[i,j] over K cycles.
//
//      After K accumulation cycles, the accumulator holds the final output
//      element for that PE. Results are then drained or written back to
//      memory.
//
//------------------------------------------------------------------------------
//  Operation Summary:
//      (1) a_in propagates to a_out every cycle (horizontal flow).
//      (2) b_in propagates to b_out every cycle (vertical flow).
//      (3) Each cycle with en_mac asserted:
//            acc_reg ? acc_reg + (a_reg × b_reg)
//      (4) clear_acc resets accumulator at tile start.
//      (5) Signed arithmetic is used throughout.
//
//------------------------------------------------------------------------------
//  Parameters:
//      DATA_W : Activation data width (default: 8 bits)
//      WGT_W  : Weight data width (default: 8 bits)
//      ACC_W  : Accumulator width (default: 32 bits)
//
//      Product width = DATA_W + WGT_W.
//      Product is sign-extended to ACC_W before accumulation.
//
//------------------------------------------------------------------------------
//  Ports:
//      clk         : System clock.
//      rst_n       : Active-low reset.
//
//      en_mac      : Enables MAC accumulation this cycle.
//      clear_acc   : Clears accumulator to zero.
//
//      load_weight : Optional control for staged weight loading.
//
//      a_in        : Activation input from left neighbor.
//      a_out       : Activation output to right neighbor.
//
//      b_in        : Weight input from top neighbor.
//      b_out       : Weight output to bottom neighbor.
//
//      acc_out     : Current accumulated result.
//
//------------------------------------------------------------------------------
//  Dataflow:
//      A values move left -> right across array rows.
//      B values move top -> bottom across array columns.
//      Partial sums remain local until computation completes.
//
//------------------------------------------------------------------------------
//  Typical Use:
//      Used in a 16×16 (or larger) systolic MAC array to compute matrix
//      multiplication tiles for transformer workloads such as attention,
//      projections, and feed-forward layers.
//
//------------------------------------------------------------------------------
//  Notes:
//      (1) ACC_W must be large enough to avoid overflow for chosen K tile size.
//      (2) Quantization or saturation is typically applied after accumulation.
//      (3) Pipeline latency equals array dimensions due to systolic wavefront.
//
//------------------------------------------------------------------------------
//  Author: Sathappan Palaniappan
//  Project: Tiny Transformer Accelerator
//  Created: FEB 10, 2026
//==============================================================================

module pe_mac
  #(
    parameter int DATA_W = 8,
    parameter int WGT_W = 8,
    parameter int ACC_W = 32
    )(
      output logic signed [DATA_W-1:0] a_out, // to right
      output logic signed [WGT_W-1:0]  b_out, // to bottom

      output logic signed [ACC_W-1:0]  acc_out,

      input logic signed [DATA_W-1:0]  a_in, // from left
      input logic signed [WGT_W-1:0]   b_in, // from top

      input logic 		       en_mac,
      input logic 		       load_weight, // optional for staged B load
      input logic 		       clear_acc,

      input logic 		       clk,
      input logic 		       rst_n
      );

   logic signed [DATA_W-1:0] 	       a_reg;
   logic signed [WGT_W-1:0] 	       b_reg;
   logic signed [ACC_W-1:0] 	       acc_reg;

   localparam int 		       PROD_W = DATA_W + WGT_W;
   logic signed [PROD_W-1:0] 	       prod;
   logic signed [ACC_W-1:0] 	       prod_ext;

   assign a_out   = a_reg;
   assign b_out   = b_reg;
   assign acc_out = acc_reg;

   always_comb begin
      prod     = a_reg * b_reg;
      //prod_ext = {{(ACC_W-PROD_W){prod[PROD_W-1]}}, prod};
   end

   always_ff @(posedge clk or negedge rst_n) begin
      if (!rst_n) begin
	 a_reg   <= {DATA_W{1'b0}};
         b_reg   <= {WGT_W{1'b0}};
         acc_reg <= {ACC_W{1'b0}};
      end else begin
         // forward operands through array
         a_reg <= a_in;

         // either always-forward B, or gate with load_weight
         if (load_weight) b_reg <= b_in;
         else             b_reg <= b_in; // simplest: always forward

         if      (clear_acc) acc_reg <= {ACC_W{1'b0}};
         else if (en_mac)    acc_reg <= acc_reg + prod_ext;
      end
   end

endmodule
