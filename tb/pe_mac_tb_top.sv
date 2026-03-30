`timescale 1ns/1ps

import pe_mac_pkg::*;
import pe_mac_tb_pkg::*;
import pe_mac_tests_pkg::*;

module pe_mac_tb_top;

   string 	testname;

   initial begin
      if ($value$plusargs("TEST=%s", testname)) begin
	 $display("Running %0s test", testname);
      end
      else begin
	 testname = "";
      end

      $fsdbDumpfile({ "waves_", testname, ".fsdb" });
      $fsdbDumpvars("+all");
   end

  // Interface instance (widths from package)
  pe_mac_if #(.DATA_W(DATA_W), .WGT_W(WGT_W), .ACC_W(ACC_W)) vif();

  // DUT instance
  pe_mac #(
    .DATA_W(DATA_W),
    .WGT_W (WGT_W ),
    .ACC_W (ACC_W )
  ) dut (
    .a_out(vif.a_out),
    .b_out(vif.b_out),
    .acc_out(vif.acc_out),

    .a_in(vif.a_in),
    .b_in(vif.b_in),

    .en_mac(vif.en_mac),
    .load_weight(vif.load_weight),
    .clear_acc(vif.clear_acc),

    .clk(vif.clk),
    .rst_n(vif.rst_n)
  );

  // Assertions module (SVA)
  pe_mac_assertions a0(.vif(vif));

  // Clock gen
  initial vif.clk = 1'b0;
  always #5 vif.clk = ~vif.clk;

  // TB components
  mailbox #(pe_mac_obs_t) obs_mb = new();

  pe_mac_driver     drv;
  pe_mac_monitor    mon;
  pe_mac_scoreboard scb;

  // Run monitor + scoreboard
  initial begin
    drv = new(vif);
    mon = new(vif, obs_mb);
    scb = new(vif, obs_mb);

    fork
      mon.run();
      scb.run();
    join_none
  end

  // Main test selection
  initial begin
    string testname;
    int ncycles;

    // Defaults
    testname = "random";
    ncycles  = 1000;

    void'($value$plusargs("TEST=%s", testname));
    void'($value$plusargs("NCYCLES=%d", ncycles));

    // Init drives
    vif.cb_drv.a_in        <= '0;
    vif.cb_drv.b_in        <= '0;
    vif.cb_drv.en_mac      <= 1'b0;
    vif.cb_drv.load_weight <= 1'b0;
    vif.cb_drv.clear_acc   <= 1'b0;
    vif.cb_drv.rst_n       <= 1'b0;

    // Let sim settle
    repeat (1) @(posedge vif.clk);

    // Run selected test
    if (testname == "reset") begin
      run_test_reset(drv, vif);
    end else if (testname == "directed") begin
      // release reset first
      drv.set_reset(1);
      run_test_directed(drv, vif);
    end else begin
      // default random
      drv.set_reset(1);
      run_test_random(drv, vif, ncycles);
    end

    $display("ALL TESTS COMPLETED (TEST=%s)", testname);
    $finish;
  end

endmodule
