class jtag_seq extends uvm_sequence #(jtag_item);
  `uvm_object_utils(jtag_seq)
  jtag_item transaction;
  function new(string name="jtag_seq"); super.new(name); endfunction
  task body();
    if(transaction==null) transaction=jtag_item::type_id::create("transaction");
    start_item(transaction); finish_item(transaction);
  endtask
endclass
