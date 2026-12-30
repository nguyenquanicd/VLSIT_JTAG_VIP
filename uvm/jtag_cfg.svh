class jtag_cfg extends uvm_object;
  `uvm_object_utils(jtag_cfg)
  virtual jtag_if vif;
  uvm_active_passive_enum mode=UVM_PASSIVE;
  int unsigned max_cycles=200000;
  function new(string name="jtag_cfg"); super.new(name); endfunction
endclass
