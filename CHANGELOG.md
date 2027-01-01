# Unreleased

Added read-only USERCODE setup, BSDL emitter and chain scan support for the 32-bit signature, and passive TAP code extraction.

Initial unverified initiator and pin monitor preview.

## Unreleased block API

Arbitrary length IR/DR scans, raw TMS/TDI paths, capture, Pause and Run-Test/Idle dwell. Verification deferred.


## Responder extension

16-state TAP responder, TRST, BYPASS, IDCODE, IR/DR shifting and IDCODE chain parsing. [Integration and limitations](spec/responder.md). Verification deferred.


## Unreleased extended profile

VHDL-backed attribute evaluation and boundary cell pad bank. See [integration notes](spec/extensions.md).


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


## Pause and resume tracking

Each scan counts pause_entries, pause_clocks and resume_count across IR or DR pause loops. A pause ending in Update contributes no resume. Coverage distinguishes repeated interruptions and resumption by scan type.

Runtime qualification remains deferred.


## Instruction-specific capture

Key by the active opcode for a custom DR capture. BYPASS and IDCODE keep their built-in behavior. Custom IR capture continues to consume the ordinary queue.

See [response policy and reset behavior](spec/responder.md).


## Mixed TAP chains

See [full-width instructions, BSDL input and per-TAP capture](spec/tap_chain.md).

## Paused and repeated scans

See [segmented scans and retained DR values](spec/segmented.md).

## Chain discovery

See [measured TAP inventory](spec/inventory.md) for IDCODE and BYPASS decoding, partial IR width hints and ambiguous boundaries.

## Mixed TAP profiles

See [IR profiles](spec/ir_profiles.md) for masked IDCODE matching, ambiguous chain layouts and persistent Capture-IR signatures.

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

## BSDL-mapped TAP boundary scans

Added explicit responder cell layout, shared controls, digital disable results and separate SAMPLE and PRELOAD opcodes. The controller now validates and drives shared control cells in mapped vectors. [Integration](spec/bsdl_tap_map.md). Runtime qualification deferred.

## INTEST and RUNBIST

Added core-side INTEST data and single-step timing, RUNBIST execution and retained result scanning, per-scan controller dwell, and passive Run-Test/Idle counts. [Integration](spec/internal_test.md). Runtime qualification deferred.

## BSDL KEEPER disable mode

Preserve the last known resolved pad value with weak drive in TAP maps and generated board wrappers. See [KEEPER](spec/bsdl_keeper.md).

## BSDL compliance pins

Decode compliance patterns and qualify TAP and generated pad-bank participation from board pins. See [compliance patterns](spec/compliance_patterns.md).
