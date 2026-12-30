class jtag_item extends uvm_sequence_item;
  `uvm_object_utils(jtag_item)
  rand bit [31:0] data;
  rand bit ir;
  rand bit [4:0] len_m1;
  logic [31:0] result;
  bit aborted;
  bit extended_mode;
  logic [31:0] words[$], masks[$], responses[$];
  int unsigned status;
  int unsigned opt_ir = 0;
  int unsigned opt_bit_count = 32;
  int unsigned opt_raw_path = 0;
  int unsigned opt_pause_cycles = 0;
  int unsigned opt_idle_cycles = 0;
  int unsigned opt_force_reset = 0;
  function new(string name="jtag_item");
    super.new(name);
    len_m1=7; data=85;
  endfunction
endclass

class jtag_sample extends uvm_sequence_item;
  `uvm_object_utils(jtag_sample)
  logic tck;
  logic tms;
  logic tdi;
  logic tdo;
  time stamp;
  function new(string name="jtag_sample"); super.new(name); endfunction
endclass
