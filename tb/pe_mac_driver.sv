class pe_mac_driver;
  virtual pe_mac_if.drv vif;

  function new(virtual pe_mac_if.drv vif);
    this.vif = vif;
  endfunction

  task automatic apply(pe_mac_txn_t t);
    // drive through clocking block to avoid races
    vif.cb_drv.a_in        <= t.a_in;
    vif.cb_drv.b_in        <= t.b_in;
    vif.cb_drv.en_mac      <= t.en_mac;
    vif.cb_drv.load_weight <= t.load_weight;
    vif.cb_drv.clear_acc   <= t.clear_acc;
  endtask

  task automatic set_reset(bit rst_n_val);
    vif.cb_drv.rst_n <= rst_n_val;
  endtask

endclass
