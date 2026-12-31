# Discovering mixed TAP chains

Use jtag_inventory_chain_seq on an exclusively owned chain before programming it. The direct interface task is inventory_chain. This operation resets all TAPs and changes their selected instructions. It also resets retained responder values. Run it only where those changes are acceptable. Provide trustworthy upper bounds on TAP count and total IR length. An undersized bound can select an unintended instruction or produce misleading results. No bound can prove the absence of more devices.

~~~systemverilog
  import jtag_vip_pkg::*;
  task automatic find_taps(jtag_agent agent);
    jtag_inventory_chain_seq s=new();
    s.command.p_max_devices=8;
    s.command.p_max_ir_bits=128;
    s.command.p_expected_widths='{5,0,8};
    s.start(agent.sequencer);
    if(s.command.completion==jtag_item::OK && s.command.p_status==0)
      foreach(s.command.p_devices[i])
        $display("TAP %0d ID %h IR %0d",i,s.command.p_devices[i],s.command.p_widths[i]);
  endtask
~~~

The example expects three devices. The first IR is five bits wide, the last eight. A measured 17-bit chain implies four bits in the middle. Pass an empty expected_widths queue to infer all widths. Otherwise provide one entry per TAP in TDO-first order. Zero leaves the corresponding width open. Use the BSDL instruction lengths to constrain ambiguous layouts.

## Operation

1. After TMS reset, measure the reset DR with a zero fill and a stream of ones. Decode each zero start as a single BYPASS bit and each one start as a 32-bit IDCODE. devices uses zero for BYPASS. The task does not validate manufacturer assignments.
2. Measure the instruction path the same way. The trailing ones select BYPASS. Measure the resulting DR and require one captured zero per device. Reset again and return to Run-Test/Idle.
3. Find Capture-IR signatures in serial order, one then zero. Known lengths constrain adjacent signatures. For unspecified lengths, place the groups as early and as late as possible. Only identical placements can return widths. Unknown bits can keep alternative placements open. A chosen signature needs two known bits.

Use p_widths directly as the IR layout of a later scan_chain command after success. The user supplies the instructions and selected DR widths. Inspect p_reset_capture, p_ir_capture and p_bypass_capture for four-state samples. Corresponding length fields give the measured bit counts. On errors these outputs can be partial. The initial reset path is bounded by 32 times max_devices. Each measured path uses twice its bound plus one shift clocks and additional TAP transitions. Size max_cycles for two reference cycles per TCK plus margin. A stalled clock needs an external timeout.

| p_status | Meaning |
| --- | --- |
| 0 | Unique layout |
| 1 | Invalid bounds or width hints |
| 2 | X/Z in a required measurement, ID or signature |
| 3 | Invalid latency, excessive device count or no marker within the bound |
| 4 | Truncated or all-ones IDCODE |
| 5 | BYPASS count or capture mismatch |
| 6 | No layout matches the measured chain and supplied hints |
| 7 | Ambiguous layout. Supply more width hints |

Check command completion before reading outputs. No simulation or independent RTL qualification was run.

## Mixed TAP profiles

See [IR profiles](ir_profiles.md) for masked IDCODE matching, ambiguous chain layouts and persistent Capture-IR signatures.
