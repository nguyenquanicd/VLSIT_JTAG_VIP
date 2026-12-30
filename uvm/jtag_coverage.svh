class jtag_coverage extends uvm_subscriber #(jtag_sample);
  `uvm_component_utils(jtag_coverage)
  covergroup pin_cg with function sample(logic drive_bit, logic sense_bit);
    option.per_instance=1;
    drive_cp: coverpoint drive_bit;
    sense_cp: coverpoint sense_bit;
    pair: cross drive_cp,sense_cp;
  endgroup
  function new(string name,uvm_component parent);
    super.new(name,parent); pin_cg=new;
  endfunction
  function void write(jtag_sample t);
    pin_cg.sample(t.tck,t.tdo);
  endfunction
endclass

class jtag_transfer_coverage extends uvm_subscriber #(jtag_transfer);
  `uvm_component_utils(jtag_transfer_coverage)
  typedef jtag_transfer item_t;
  // COV-JTAG-OUTCOME
  covergroup outcomes with function sample(bit aborted,bit malformed);
    option.per_instance=1;
    reset_abort: coverpoint aborted;
    invalid_frame: coverpoint malformed;
  endgroup
  // COV-JTAG-MODES
  covergroup modes with function sample(item_t x,int unsigned n);
    option.per_instance=1;
    span: coverpoint n {
      bins zero={0}; bins single={1}; bins short_block={[2:4]};
      bins medium_block={[5:16]}; bins long_block={[17:$]};
    }
    cp_instruction: coverpoint x.instruction { option.auto_bin_max=16; }
    cp_bits: coverpoint x.bits { option.auto_bin_max=16; }
    interruptions: coverpoint x.pause_entries { bins uninterrupted={0}; bins once={1}; bins repeated={[2:$]}; }
    resumes: coverpoint x.resume_count { bins none_seen={0}; bins resumed={[1:$]}; }
    by_pause: cross cp_instruction,interruptions,resumes;
    by_length: cross cp_instruction,span;
    by_bits: cross cp_instruction,cp_bits;
  endgroup
  function new(string name,uvm_component parent);
    super.new(name,parent);
    outcomes=new();
    modes=new();
  endfunction
  virtual function void write(item_t t);
    outcomes.sample(t.aborted_by_reset,t.malformed);
    if(t.aborted_by_reset || t.malformed) return;
    modes.sample(t,t.words.size());
  endfunction
endclass
