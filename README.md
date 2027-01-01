# JTAG · jtag_vip

**Development preview · NOT_RUN · no approved gates**

Arbitrary length IR/DR scans, raw TMS/TDI paths, capture, Pause and Run-Test/Idle dwell. See [current limits](spec/responder.md).

[Draft contract](spec/jtag_vip_spec.md) · [Interface and transfer task](hdl/jtag_if.sv) · [Active example](examples/quickstart/jtag_quickstart.sv) · [Passive example](examples/passive/jtag_passive.sv)

Compile UVM first and expose its macro headers. From this root use sim/quickstart.f or sim/passive.f. From an external directory use `python /path/to/sim/run.py quickstart vlog -sv +incdir+/path/to/uvm/src` with UVM mapped. Instantiate jtag_if(clk,rst_n) in your top, connect the peer pins, create the example environment in your test and set its virtual interface using the vif key. The active example issues one default request. The passive environment relies on the enclosing test for phase duration.

The sample stream is agent.monitor.samples. The item test checks constructor defaults only. No simulation, interoperability, coverage closure or release claim.

[Checker](hdl/jtag_checker.sv) · [Preview configuration](spec/vip_config.json) · [Parent catalog](https://github.com/nguyenquanicd/VLSIT_OPEN_VIP_CORE)

The preview configuration documents the source interface. It has not been approved as a flow input. The self-test covers item construction only. The shared base snapshot comes from VLSIT_ASIC_VIP_DESIGN_AI_FLOW d27f1da35e6d.

## Extended transfers

[Block API, protocol options and limitations](spec/block_api.md) · Development source, verification deferred.


## Responder extension

16-state TAP responder, TRST, BYPASS, IDCODE, IR/DR shifting and IDCODE chain parsing. [Integration and limitations](spec/responder.md). Verification deferred.


Call reset_pin or discover_chain, then parse_chain on the responder. Run python tools/bsdl.py device.bsdl for common entity attributes, opcode patterns and boundary-register fields.

**Current limits** — Use trusted matching VHDL packages for elaboration. Digital strength resolution does not model continuous voltages.


## Extended profile

[VHDL-backed attribute evaluation and boundary cell pad bank](spec/extensions.md). The extended profile documents optional modes beyond the baseline above. Verification is deferred.


## BSDL-driven SystemVerilog boundary pad generation

See the [profile API and configuration](spec/profiles.md). Runtime qualification is deferred.


## Elaborated BSDL to boundary logic with reset and disable policy

See the [advanced mode API and configuration](spec/modes.md). Runtime qualification is deferred.


## BSDL pad generation with resolved board pulls

See the [combined mode API](spec/combinations.md). Runtime qualification is deferred.


## Variable-length boundary and custom data registers

See the [peer and monitor API](spec/peer_modes.md). Runtime qualification is deferred.


## TAP instruction and data scans

See the [decoded transfer API](spec/monitor.md). Clone any published transaction before retaining or modifying it. Runtime qualification is deferred.


## Constrained stimulus and functional coverage

See [sequence classes and monitor coverage](spec/stimulus.md). Runtime qualification remains deferred.


## Sequenced operations

See [multi-step UVM operations](spec/services.md) for command fields and an example.


## Mixed TAP chains

See [full-width instructions, BSDL input and per-TAP capture](spec/tap_chain.md).

## Paused and repeated scans

See [segmented scans and retained DR values](spec/segmented.md).

## Chain discovery

See [measured TAP inventory](spec/inventory.md) for IDCODE and BYPASS decoding, partial IR width hints and ambiguous boundaries.

## Mixed TAP profiles

See [IR profiles](spec/ir_profiles.md) for masked IDCODE matching, ambiguous chain layouts and persistent Capture-IR signatures.

## Base pin checks

See the [property inventory](spec/pin_checks.md) for strict_pins configuration, signal assumptions and runtime status.

## Integrated boundary register

See [TAP pad control](spec/tap_boundary.md) for SAMPLE/PRELOAD, EXTEST, HIGHZ and CLAMP with a shared update latch.

## Mixed TAP controller

See [boundary vectors](spec/boundary_vectors.md) for preloading, holding parked TAPs and capturing several vectors under one grant.

## Passive TAP paths

See [Track per-TAP data paths from observed JTAG instructions](spec/passive_paths.md). Runtime qualification remains NOT_RUN.

## Mapped boundary chains

See [Map JTAG boundary values and enables to explicit capture and shift cells](spec/mapped_boundary.md). Runtime qualification remains NOT_RUN.

## Pause schedules for boundary scans

See [Pause JTAG boundary scans at physical IR and DR offsets](spec/boundary_pause.md). Runtime qualification remains NOT_RUN.

## Per-vector scan pauses

See [Schedule JTAG active boundary scan pauses per vector](spec/vector_pauses.md). Runtime qualification remains NOT_RUN.

## Separate boundary input cells

See [Map separate JTAG boundary observation cells and enable polarities](spec/boundary_input_cells.md). Runtime qualification remains NOT_RUN.

## Fixed-direction boundary pads

See [Support fixed-direction pads in mapped boundary scan vectors](spec/fixed_pad_cells.md). Runtime qualification remains NOT_RUN.

## Auxiliary DR scans during boundary vectors

See [Auxiliary DR scans during JTAG boundary vectors](spec/boundary_aux_dr.md). Runtime qualification remains NOT_RUN.
