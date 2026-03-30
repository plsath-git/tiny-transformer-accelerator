task automatic run_test_directed(pe_mac_driver drv, virtual pe_mac_if.mon vif);
  pe_mac_txn_t t;

  $display("== TEST: directed ==");

  t = '{a_in:'0, b_in:'0, en_mac:0, load_weight:0, clear_acc:1};
  drv.apply(t);
  @(posedge vif.clk);

  t = '{a_in: 8'sd2,  b_in: 8'sd3,  en_mac:1, load_weight:0, clear_acc:0};
  drv.apply(t); @(posedge vif.clk);

  t = '{a_in:-8'sd4,  b_in: 8'sd5,  en_mac:1, load_weight:0, clear_acc:0};
  drv.apply(t); @(posedge vif.clk);

  t = '{a_in: 8'sd7,  b_in:-8'sd6,  en_mac:1, load_weight:0, clear_acc:0};
  drv.apply(t); @(posedge vif.clk);

  t = '{a_in: 8'sd9,  b_in: 8'sd9,  en_mac:0, load_weight:0, clear_acc:0};
  drv.apply(t); @(posedge vif.clk);

  $display("== TEST: directed DONE ==");
endtask
