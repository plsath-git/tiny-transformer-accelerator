class pe_mac_scoreboard;
  virtual pe_mac_if.mon vif;
  mailbox #(pe_mac_obs_t) obs_mb;

  // Reference state mirrors DUT regs
  logic signed [DATA_W-1:0] ref_a_reg;
  logic signed [WGT_W-1:0]  ref_b_reg;
  logic signed [ACC_W-1:0]  ref_acc_reg;

  function new(virtual pe_mac_if.mon vif, mailbox #(pe_mac_obs_t) obs_mb);
    this.vif    = vif;
    this.obs_mb = obs_mb;
    ref_a_reg   = '0;
    ref_b_reg   = '0;
    ref_acc_reg = '0;
  endfunction

  task automatic ref_step();
    logic signed [PROD_W-1:0] p;
    logic signed [ACC_W-1:0]  pext;

    // DUT uses prod = a_reg * b_reg (previous cycle regs)
    p    = ref_a_reg * ref_b_reg;
    pext = sext_prod(p);

    if (!vif.cb_mon.rst_n) begin
      ref_a_reg   = '0;
      ref_b_reg   = '0;
      ref_acc_reg = '0;
    end else begin
      // forward regs
      ref_a_reg = vif.cb_mon.a_in;

      // DUT currently always forwards b_in (even if load_weight=0)
      ref_b_reg = vif.cb_mon.b_in;

      // accumulator
      if (vif.cb_mon.clear_acc) begin
        ref_acc_reg = '0;
      end else if (vif.cb_mon.en_mac) begin
        ref_acc_reg = ref_acc_reg + pext;
      end
    end
  endtask

  task automatic check_one(pe_mac_obs_t got, string tag="");
    if (got.a_out !== ref_a_reg) begin
      $error("[%0t] %s a_out mismatch got=%0d exp=%0d", $time, tag, got.a_out, ref_a_reg);
      $fatal(1);
    end
    if (got.b_out !== ref_b_reg) begin
      $error("[%0t] %s b_out mismatch got=%0d exp=%0d", $time, tag, got.b_out, ref_b_reg);
      $fatal(1);
    end
    if (got.acc_out !== ref_acc_reg) begin
      $error("[%0t] %s acc_out mismatch got=%0d exp=%0d", $time, tag, got.acc_out, ref_acc_reg);
      $fatal(1);
    end
  endtask

  task run();
    pe_mac_obs_t obs;
    string tag;
    int cyc = 0;

    forever begin
      obs_mb.get(obs);

      // advance ref model once per observed cycle
      ref_step();

      // small tag for debug
      tag = $sformatf("cyc_%0d", cyc);
      cyc++;

      check_one(obs, tag);
    end
  endtask

endclass
