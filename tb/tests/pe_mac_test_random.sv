task automatic run_test_random(pe_mac_driver drv, virtual pe_mac_if.mon vif, int ncycles);
  pe_mac_txn_t t;
  int i;

  $display("== TEST: random (%0d cycles) ==", ncycles);

  // Clear first
  t = '{a_in:'0, b_in:'0, en_mac:0, load_weight:0, clear_acc:1};
  drv.apply(t);
  @(posedge vif.clk);

  for (i = 0; i < ncycles; i++) begin
    t.a_in        = $urandom_range(-128, 127);
    t.b_in        = $urandom_range(-128, 127);
    t.en_mac      = $urandom_range(0, 1);
    t.load_weight = $urandom_range(0, 1);
    t.clear_acc   = ($urandom_range(0, 31) == 0); // occasional clear

    drv.apply(t);
    @(posedge vif.clk);
  end

  $display("== TEST: random DONE ==");
endtask
