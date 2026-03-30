import pe_mac_pkg::*;

module pe_mac_assertions(pe_mac_if vif);

  // a_out should equal previous cycle a_in when not in reset
  property p_a_forward;
    @(posedge vif.clk) disable iff (!vif.rst_n)
      vif.a_out == $past(vif.a_in);
  endproperty
  a_a_forward: assert property(p_a_forward)
    else $fatal(1, "a_out != $past(a_in)");

  // b_out should equal previous cycle b_in when not in reset
  property p_b_forward;
    @(posedge vif.clk) disable iff (!vif.rst_n)
      vif.b_out == $past(vif.b_in);
  endproperty
  a_b_forward: assert property(p_b_forward)
    else $fatal(1, "b_out != $past(b_in)");

  // clear_acc has priority over en_mac
  // If clear_acc is 1, acc_out must become 0 at that clock edge (after update).
  property p_clear_priority;
    @(posedge vif.clk) disable iff (!vif.rst_n)
      vif.clear_acc |-> (vif.acc_out == 0);
  endproperty
  a_clear_priority: assert property(p_clear_priority)
    else $fatal(1, "clear_acc asserted but acc_out not zero");

endmodule
