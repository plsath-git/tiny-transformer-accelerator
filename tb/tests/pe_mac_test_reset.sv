task automatic run_test_reset(pe_mac_driver drv, virtual pe_mac_if.mon vif);
  pe_mac_txn_t t;

  $display("== TEST: reset ==");

  // Hold reset low for 2 cycles
  drv.set_reset(0);
  t = '{a_in:'0, b_in:'0, en_mac:0, load_weight:0, clear_acc:0};
  drv.apply(t);
  @(posedge vif.clk);
  @(posedge vif.clk);

  // Release reset
  drv.set_reset(1);
  t = '{a_in:8'sd7, b_in:8'sd3, en_mac:0, load_weight:0, clear_acc:0};
  drv.apply(t);
  @(posedge vif.clk);

  // Clear has priority over MAC
  t = '{a_in:8'sd1, b_in:8'sd1, en_mac:1, load_weight:0, clear_acc:1};
  drv.apply(t);
  @(posedge vif.clk);

  $display("== TEST: reset DONE ==");
endtask
