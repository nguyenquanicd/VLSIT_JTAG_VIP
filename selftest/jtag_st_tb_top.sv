module jtag_st_tb_top;
  timeunit 1ns; timeprecision 1ps;
  import jtag_st_pkg::*;
  initial jtag_st_test_base::check_defaults();
endmodule
