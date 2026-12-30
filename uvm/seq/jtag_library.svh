// SPDX-License-Identifier: Apache-2.0
class jtag_block_seq extends uvm_sequence #(jtag_item);
  `uvm_object_utils(jtag_block_seq)
  jtag_cfg cfg;
  jtag_item last_item;
  rand int unsigned count;
  rand bit [31:0] payload[];
  constraint shape { payload.size()==count; }
  bit prepared;

  rand bit ir,raw,reset_tap;
  rand int unsigned bits,pause_cycles,idle_cycles;
  rand bit [31:0] tms_words[];
  constraint legal {
    bits inside {[1:1024]}; count==(bits+31)/32; tms_words.size()==count;
    pause_cycles inside {[0:16]}; idle_cycles inside {[0:16]};
  }

  function new(string name="jtag_block_seq");
    super.new(name);
  endfunction
  function void post_randomize();
    prepared=1;
  endfunction
  virtual function void configure_item(jtag_item q);
    q.opt_ir=ir; q.opt_bit_count=bits; q.opt_pause_cycles=pause_cycles;
    q.opt_idle_cycles=idle_cycles; q.opt_raw_path=raw; q.opt_force_reset=reset_tap;
    if(raw) foreach(tms_words[k]) q.masks.push_back(tms_words[k]);
  endfunction
  virtual task body();
    jtag_item q;
    if(!uvm_config_db #(jtag_cfg)::get(get_sequencer(),"","cfg",cfg))
      `uvm_fatal("JTAG_SEQ","Missing sequencer configuration")
    if(!prepared) begin
      if(!this.randomize()) `uvm_fatal("JTAG_SEQ","Inconsistent constraints")
    end
    prepared=0;
    q=jtag_item::type_id::create("block");
    start_item(q);
    q.extended_mode=1;
    foreach(payload[k]) q.words.push_back(payload[k]);
    configure_item(q);
    finish_item(q);
    last_item=q;
  endtask
endclass

class jtag_ir_seq extends jtag_block_seq;
  `uvm_object_utils(jtag_ir_seq)
  constraint variant { ir==1; raw==0; }
  function new(string name="jtag_ir_seq");
    super.new(name);
  endfunction
endclass

class jtag_dr_seq extends jtag_block_seq;
  `uvm_object_utils(jtag_dr_seq)
  constraint variant { ir==0; raw==0; }
  function new(string name="jtag_dr_seq");
    super.new(name);
  endfunction
endclass

class jtag_raw_path_seq extends jtag_block_seq;
  `uvm_object_utils(jtag_raw_path_seq)
  constraint variant { raw==1; }
  function new(string name="jtag_raw_path_seq");
    super.new(name);
  endfunction
endclass

class jtag_pause_seq extends jtag_block_seq;
  `uvm_object_utils(jtag_pause_seq)
  constraint variant { raw==0; pause_cycles>0; }
  function new(string name="jtag_pause_seq");
    super.new(name);
  endfunction
endclass

class jtag_error_seq extends uvm_sequence #(jtag_item);
  `uvm_object_utils(jtag_error_seq)
  jtag_item last_item;
  function new(string name="jtag_error_seq");
    super.new(name);
  endfunction
  virtual task body();
    last_item=jtag_item::type_id::create("fault");
    start_item(last_item);
    last_item.inj=jtag_item::UNKNOWN_TMS;
    last_item.exp_chk_id=jtag_chk_pkg::CHECK_ID;
    finish_item(last_item);
  endtask
endclass
