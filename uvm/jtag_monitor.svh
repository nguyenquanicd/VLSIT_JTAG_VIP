class jtag_monitor extends uvm_monitor;
  `uvm_component_utils(jtag_monitor)
  jtag_cfg cfg;
  uvm_analysis_port #(jtag_sample) samples;
  function new(string name,uvm_component parent);
    super.new(name,parent); samples=new("samples",this);
  endfunction
  task run_phase(uvm_phase phase);
    jtag_sample pkt;
    forever begin
      @(cfg.vif.mon);
      if(cfg.vif.mon.rst_n!==1) continue;
      pkt=jtag_sample::type_id::create("pkt");
      pkt.stamp=$time;
      pkt.tck=cfg.vif.mon.tck;
      pkt.tms=cfg.vif.mon.tms;
      pkt.tdi=cfg.vif.mon.tdi;
      pkt.tdo=cfg.vif.mon.tdo;
      samples.write(pkt);
    end
  endtask
endclass
