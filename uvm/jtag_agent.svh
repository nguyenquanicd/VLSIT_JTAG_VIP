class jtag_agent extends uvm_agent;
  `uvm_component_utils(jtag_agent)
  jtag_cfg cfg;
  jtag_monitor monitor;
  jtag_coverage cov;
  jtag_transfer_coverage transfer_cov;
  jtag_driver driver;
  uvm_sequencer #(jtag_item) sequencer;
  function new(string name,uvm_component parent); super.new(name,parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if(!uvm_config_db #(jtag_cfg)::get(this,"","cfg",cfg))
      `uvm_fatal("JTAG_VIP_CFG","Missing configuration")
    if(cfg==null || cfg.vif==null) `uvm_fatal("JTAG_VIP_CFG","Missing interface")
    cfg.validate();
    is_active=cfg.mode;
    monitor=jtag_monitor::type_id::create("monitor",this); monitor.cfg=cfg;
    if(cfg.en_cov) transfer_cov=jtag_transfer_coverage::type_id::create("transfer_cov",this);
    if(cfg.en_cov) cov=jtag_coverage::type_id::create("cov",this);
    if(is_active==UVM_ACTIVE) begin
      driver=jtag_driver::type_id::create("driver",this); driver.cfg=cfg;
      uvm_config_db #(jtag_cfg)::set(this,"sequencer","cfg",cfg);
      sequencer=uvm_sequencer #(jtag_item)::type_id::create("sequencer",this);
    end
  endfunction
  function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);
    if(transfer_cov!=null) monitor.internal_ap.connect(transfer_cov.analysis_export);
    if(cov!=null) monitor.samples.connect(cov.analysis_export);
    if(is_active==UVM_ACTIVE) driver.seq_item_port.connect(sequencer.seq_item_export);
  endfunction
endclass
