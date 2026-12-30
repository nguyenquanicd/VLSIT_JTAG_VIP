class jtag_item extends uvm_sequence_item;
  `uvm_object_utils(jtag_item)
  rand bit [31:0] data;
  rand bit ir;
  rand bit [4:0] len_m1;
  logic [31:0] result;
  bit aborted;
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
