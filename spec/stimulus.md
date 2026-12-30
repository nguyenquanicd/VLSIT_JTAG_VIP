# JTAG stimulus and coverage

The raw path uses tms_words alongside payload. Initialize the TAP state before a directed path.

The active agent supplies cfg to its sequencer. Use the block sequence for combinations or a named variant for a fixed constraint. The sequence randomizes at start if the caller has not randomized it. Each start consumes one configuration. Read last_item after completion. A window holds the sequencer until all slots complete or the watchdog aborts it. Set max_cycles for the entire request. Span counts decoded words.

The opt-in jtag_error_seq drives UNKNOWN_TMS for one sample and restores idle. Its exp_chk_id names jtag_chk_pkg::CHECK_ID. Use a four-state simulator for X injection. A peer can accept an invalid transfer or remain stalled. Isolate negative traffic and reset the peer before resuming normal operation. An expected ID does not suppress or confirm the assertion.

## Sequence classes

- jtag_block_seq
- jtag_ir_seq
- jtag_dr_seq
- jtag_raw_path_seq
- jtag_pause_seq
- jtag_error_seq

## Example inside a UVM task

```systemverilog
jtag_block_seq s = new();
if (!s.randomize() with { count == 1; }) $fatal;
s.start(agent.sequencer);
```

## Coverage

With en_cov enabled the monitor supplies the subscriber independently of external listeners. COV-JTAG-OUTCOME samples malformed and reset-aborted records. COV-JTAG-MODES excludes those records and crosses instruction with span and each remaining field individually.

Observed fields include instruction, bits. These are coverage definitions. No coverage percentage or compliance result is available.

## Source files

- [hdl/jtag_checker.sv](../hdl/jtag_checker.sv)
- [uvm/jtag_agent.svh](../uvm/jtag_agent.svh)
- [uvm/jtag_coverage.svh](../uvm/jtag_coverage.svh)
- [uvm/jtag_driver.svh](../uvm/jtag_driver.svh)
- [uvm/jtag_item.svh](../uvm/jtag_item.svh)
- [uvm/jtag_monitor.svh](../uvm/jtag_monitor.svh)
- [uvm/jtag_vip_pkg.sv](../uvm/jtag_vip_pkg.sv)
- [uvm/seq/jtag_library.svh](../uvm/seq/jtag_library.svh)


## Sequenced operations

See [multi-step UVM operations](services.md) for command fields and an example.
