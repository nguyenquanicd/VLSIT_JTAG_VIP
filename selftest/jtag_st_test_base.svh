class jtag_st_test_base;
  static function void check_defaults();
    jtag_item item=new();
    if (!jtag_counterpart::matches(item)) $fatal(1,"Default request changed");
  endfunction
endclass
