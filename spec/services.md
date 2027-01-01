# JTAG sequenced operations

p_stream is the raw reset-selected data path. Decode BYPASS and IDCODE with the actual chain description. Pin reset is active low.

## Example inside a UVM task

```systemverilog
jtag_discover_chain_seq s = new();
s.command.p_max_devices=8;
s.start(agent.sequencer);
```

[Service commands](../uvm/jtag_services.svh)

| Sequence | Inputs | In/out | Outputs |
|---|---|---|---|
| jtag_discover_chain_seq | p_max_devices | — | p_stream |
| jtag_reset_pin_seq | p_cycles | — | — |

## Dependent operations

Queue distinct jtag_item instances or the corresponding command classes (replace the final _seq with _cmd) in jtag_chain_seq.requests. The sequence locks the sequencer, clones each request and stores the completed copy in results. Override prepare_step to consume earlier results before sending the next request. first_error is zero based and defaults to −1. Set stop_on_error to zero to continue after a device error. Reset or watchdog abort always stops the chain.

Each service uses the existing active driver's hooks and watchdog. Configure all arguments explicitly. Use command.completion and command.status first. Output and in/out arguments may be stale after cancellation. Inspect protocol fields for device outcomes. Sequencer ownership does not imply a continuous chip select or a bus lock.


Runtime qualification remains deferred.


## Mixed TAP chains

See [full-width instructions, BSDL input and per-TAP capture](tap_chain.md).

## Paused and repeated scans

See [segmented scans and retained DR values](segmented.md).

## Chain discovery

See [measured TAP inventory](inventory.md) for IDCODE and BYPASS decoding, partial IR width hints and ambiguous boundaries.

## Mixed TAP profiles

See [IR profiles](ir_profiles.md) for masked IDCODE matching, ambiguous chain layouts and persistent Capture-IR signatures.

## Integrated boundary register

See [TAP pad control](tap_boundary.md) for SAMPLE/PRELOAD, EXTEST, HIGHZ and CLAMP with a shared update latch.

## Mixed TAP controller

See [boundary vectors](boundary_vectors.md) for preloading, holding parked TAPs and capturing several vectors under one grant.

## Passive TAP paths

See [Track per-TAP data paths from observed JTAG instructions](passive_paths.md). Runtime qualification remains NOT_RUN.

## Mapped boundary chains

See [Map JTAG boundary values and enables to explicit capture and shift cells](mapped_boundary.md). Runtime qualification remains NOT_RUN.

## Pause schedules for boundary scans

See [Pause JTAG boundary scans at physical IR and DR offsets](boundary_pause.md). Runtime qualification remains NOT_RUN.

## Per-vector scan pauses

See [Schedule JTAG active boundary scan pauses per vector](vector_pauses.md). Runtime qualification remains NOT_RUN.

## Separate boundary input cells

See [Map separate JTAG boundary observation cells and enable polarities](boundary_input_cells.md). Runtime qualification remains NOT_RUN.

## Fixed-direction boundary pads

See [Support fixed-direction pads in mapped boundary scan vectors](fixed_pad_cells.md). Runtime qualification remains NOT_RUN.

## Auxiliary DR scans during boundary vectors

See [Auxiliary DR scans during JTAG boundary vectors](boundary_aux_dr.md). Runtime qualification remains NOT_RUN.
