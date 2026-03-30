package pe_mac_pkg;

  // Match DUT defaults (override here if you want global TB overrides)
  localparam int DATA_W = 8;
  localparam int WGT_W  = 8;
  localparam int ACC_W  = 32;

  localparam int PROD_W = DATA_W + WGT_W;

  // Sign-extend PROD_W -> ACC_W
  function automatic logic signed [ACC_W-1:0] sext_prod(input logic signed [PROD_W-1:0] p);
    sext_prod = {{(ACC_W-PROD_W){p[PROD_W-1]}}, p};
  endfunction

  typedef struct packed {
    logic signed [DATA_W-1:0] a_in;
    logic signed [WGT_W-1:0]  b_in;
    logic                     en_mac;
    logic                     load_weight;
    logic                     clear_acc;
  } pe_mac_txn_t;

  typedef struct packed {
    logic signed [DATA_W-1:0] a_out;
    logic signed [WGT_W-1:0]  b_out;
    logic signed [ACC_W-1:0]  acc_out;
  } pe_mac_obs_t;

endpackage
