// Expected constructor values only. No DUT behavior.
class jtag_counterpart;
  static function bit matches(input jtag_item item);
    return {item.data, item.ir, item.len_m1} === 38'd5447;
  endfunction
endclass
