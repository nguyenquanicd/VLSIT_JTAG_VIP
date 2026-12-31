# JTAG · TAP instruction and data scans

## Usage

Track TMS and TRST_n, preserve pause and resume across a single scan, and publish at Update-IR or Update-DR. instruction selects IR, bits is the scan length. words and shifted_out hold TDI and TDO in low-first 32-bit chunks.

Connect agent.monitor.transfers to a subscriber of jtag_transfer. The existing samples port continues to publish jtag_sample on the reference clock. Set cfg.en_monitor_ap to zero to suppress decoded publication. cfg.en_cov controls pin coverage construction and cfg.trace_en enables transaction logging.

The monitor holds an objection while a transfer is open. Its outstanding_ap publishes the current count, and in_reset records sampled reset state. cfg.drain_time_ns adds phase drain time. cfg.decode_limit defaults to 200000 sample clocks and zero disables expiration. Expiration flushes partial records with malformed set. Sampled reset publishes unfinished records with aborted_by_reset set before clearing the decoder.

For serial links choose a reference rate that resolves every protocol transition. Only the fields visible at sampled edges can be reconstructed.

The base driver calls item_done at completion, including cancellation. The completion enum distinguishes OK, ERROR, ABORTED_BY_RESET and TIMEOUT. The existing status is the BFM return code. Subclasses can override pre_drive, post_drive and post_observe. Payload comparison excludes timing, completion and diagnostic metadata. All scalar and queue payload fields retain physical positions. For a list of fields consult do_compare in the item and monitor sources.

Each published object is a new observation. Call clone() before retaining or modifying a received transaction.

## Integration

Sample TCK fast enough to resolve both edges. Position zero corresponds to the first shifted bit.

Use sim/jtag_vip.f from the VIP root with the UVM library available. Instantiate optional interfaces explicitly. Assign one owner per driven signal and provide reset and a testbench timeout.

## Implementation

- [hdl/jtag_if.sv](../hdl/jtag_if.sv)
- [uvm/jtag_agent.svh](../uvm/jtag_agent.svh)
- [uvm/jtag_cfg.svh](../uvm/jtag_cfg.svh)
- [uvm/jtag_driver.svh](../uvm/jtag_driver.svh)
- [uvm/jtag_item.svh](../uvm/jtag_item.svh)
- [uvm/jtag_monitor.svh](../uvm/jtag_monitor.svh)

See [target behavior](peer_modes.md), [combined transfers](combinations.md), [advanced modes](modes.md), [profile API](profiles.md), [earlier extensions](extensions.md), [responder](responder.md) and [transfer tasks](block_api.md).

## Status

Design reference — IEEE 1149.1 and BSDL integration. Runtime qualification is NOT_RUN. Stimulus policies cannot serve as independent RTL DUTs.


## Pause and resume tracking

Each scan counts pause_entries, pause_clocks and resume_count across IR or DR pause loops. A pause ending in Update contributes no resume. Coverage distinguishes repeated interruptions and resumption by scan type.


## Mixed TAP chains

See [full-width instructions, BSDL input and per-TAP capture](tap_chain.md).

## Paused and repeated scans

See [segmented scans and retained DR values](segmented.md).

## Passive TAP paths

See [Track per-TAP data paths from observed JTAG instructions](passive_paths.md). Runtime qualification remains NOT_RUN.
