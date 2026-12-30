module jtag_item_test;
  timeunit 1ns; timeprecision 1ps;
  import jtag_vip_pkg::*;
  initial begin
    jtag_item item;
    item=new();
    if ({item.data, item.ir, item.len_m1} !== 38'd5447)
      $fatal(1,"Default request changed");
  end
endmodule
