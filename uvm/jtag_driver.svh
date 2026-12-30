// item_done releases the completed, reset-aborted or timed-out request.
class jtag_driver extends uvm_driver #(jtag_item);
  `uvm_component_utils(jtag_driver)
  jtag_cfg cfg;
  function new(string name,uvm_component parent); super.new(name,parent); endfunction
  virtual function void pre_drive(jtag_item item);
  endfunction
  virtual function void post_drive(jtag_item item);
  endfunction
  task run_phase(uvm_phase phase);
    jtag_service_item service;
    bit done,reset_seen;
    cfg.vif.idle();
    forever begin
      seq_item_port.get_next_item(req);
      done=0; reset_seen=0; req.started=$time; req.aborted=0;
      req.result='0;
      req.status=0;
      req.responses.delete();
      pre_drive(req);
      fork
        begin
          do cfg.vif.tick(); while(cfg.vif.rst_n!==1);
          fork
            begin
              if(req.inj!=jtag_item::NO_FAULT) begin
                cfg.vif.idle();
                req.exp_chk_id=jtag_chk_pkg::CHECK_ID;
                cfg.vif.tck=0; cfg.vif.tick(); cfg.vif.tms='x; cfg.vif.tck=1;
                cfg.vif.tick();
                cfg.vif.idle();
              end else if($cast(service,req)) service.execute(cfg.vif);
              else if(req.extended_mode)
                cfg.vif.transfer_block(req.opt_ir, req.opt_bit_count, req.opt_raw_path, req.opt_pause_cycles, req.opt_idle_cycles, req.opt_force_reset,
                                       req.words,req.masks,req.responses,req.status);
              else cfg.vif.transfer(req.data, req.ir, req.len_m1, req.result);
              done=1;
            end
            begin wait(cfg.vif.rst_n!==1); reset_seen=1; end
          join_any
          disable fork;
        end
        repeat(cfg.max_cycles) cfg.vif.sample_edge();
      join_any
      disable fork;
      req.finished=$time;
      req.aborted=!done;
      if(!done) req.completion=reset_seen?jtag_item::ABORTED_BY_RESET:jtag_item::TIMEOUT;
      else req.completion=req.status?jtag_item::ERROR:jtag_item::OK;
      if(!done) begin
        req.status=4;
        cfg.vif.idle();
        if(!reset_seen) `uvm_error("TIMEOUT","Transaction watchdog expired")
      end
      post_drive(req);
      seq_item_port.item_done();
    end
  endtask
endclass
