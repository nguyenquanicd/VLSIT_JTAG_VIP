interface jtag_checker(
  input logic clk,
  input logic rst_n,
  input logic tck,
  input logic tms,
  input logic tdi,
  input logic tdo
);
  timeunit 1ns; timeprecision 1ps;
  a_jtag_001: assert property (@(posedge clk) disable iff (rst_n!==1'b1)
    $rose(tck) |-> !$isunknown({tms,tdi})) else $error(jtag_chk_pkg::CHECK_ID);
  c_jtag_activity: cover property (@(posedge clk) disable iff (rst_n!==1'b1)
    $rose(tck));
  c_jtag_fault_condition: cover property (@(posedge clk) disable iff (rst_n!==1'b1)
     ($rose(tck)));
 endinterface
