// SPDX-License-Identifier: Apache-2.0
class jtag_responder extends uvm_component;
  `uvm_component_utils(jtag_responder)
  virtual jtag_responder_if vif;
  uvm_analysis_port #(jtag_responder_pkg::packet) observed;
  function new(string name,uvm_component parent);
    super.new(name,parent);
    observed=new("observed",this);
  endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if(!uvm_config_db #(virtual jtag_responder_if)::get(this,"","vif",vif))
      `uvm_fatal("VIF","Missing jtag_responder_if")
  endfunction
  task post(jtag_responder_pkg::packet response);
    jtag_responder_pkg::packet snapshot;
    if(response==null) `uvm_fatal("REPLY","Null policy packet")
    snapshot=new response;
    vif.replies.put(snapshot);
  endtask
  function void post_key(input bit [63:0] k,input jtag_responder_pkg::packet response);
    vif.post_key(k,response);
  endfunction
  function bit define_register(input logic [31:0] words[$],input int unsigned n,
                               input logic [31:0] seed[$],writable[$]);
    return vif.define_register(words,n,seed,writable);
  endfunction
  task run_phase(uvm_phase phase);
    jtag_responder_pkg::packet p;
    fork
      vif.serve();
      forever begin
        vif.requests.get(p);
        observed.write(p);
      end
    join
  endtask
endclass
