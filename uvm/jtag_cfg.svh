class jtag_cfg extends uvm_object;
  `uvm_object_utils(jtag_cfg)
  virtual jtag_if vif;
  uvm_active_passive_enum mode=UVM_PASSIVE;
  int unsigned max_cycles=200000;
  int unsigned drain_time_ns=0,decode_limit=200000;
  bit trace_en=0,en_monitor_ap=1,en_cov=1;
  virtual function void validate();
    if(vif==null || !max_cycles || !(mode inside {UVM_ACTIVE,UVM_PASSIVE}))
      `uvm_fatal("JTAG_VIP_CFG","Invalid interface, mode, watchdog or decoder format")
  endfunction
  function new(string name="jtag_cfg"); super.new(name); endfunction
endclass
