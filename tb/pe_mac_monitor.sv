class pe_mac_monitor;
  virtual pe_mac_if.mon vif;
  mailbox #(pe_mac_obs_t) obs_mb;

  function new(virtual pe_mac_if.mon vif, mailbox #(pe_mac_obs_t) obs_mb);
    this.vif    = vif;
    this.obs_mb = obs_mb;
  endfunction

  task run();
    pe_mac_obs_t obs;
    forever begin
      @(vif.cb_mon);
      obs.a_out   = vif.cb_mon.a_out;
      obs.b_out   = vif.cb_mon.b_out;
      obs.acc_out = vif.cb_mon.acc_out;
      obs_mb.put(obs);
    end
  endtask

endclass
