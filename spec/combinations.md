# JTAG · BSDL pad generation with resolved board pulls

## Usage

Both --sv generation paths emit bsdl_board beside bsdl_pad_bank. Connect pads to resolved tri nets. PULL_UP and PULL_DOWN are static board masks in generated pin order. Weak disable states from BSDL apply only when the selected EXTEST driver releases a pad. External strong drivers can override them.

## Integration

Use trusted matching VHDL packages for elaboration. Digital strength resolution does not model continuous voltages.

Use sim/jtag_vip.f from the VIP root with the UVM library available. Instantiate optional interfaces explicitly. Assign one owner per driven signal and provide reset and a testbench timeout.

## Implementation

- [tools/bsdl.py](../tools/bsdl.py)

See [advanced modes](modes.md), [profile API](profiles.md), [earlier extensions](extensions.md), [responder](responder.md) and [transfer tasks](block_api.md).

## Status

Design reference — IEEE 1149.1 and BSDL integration. Runtime qualification is NOT_RUN. Stimulus policies cannot serve as independent RTL DUTs.


## Variable-length boundary and custom data registers

See the [peer and monitor API](peer_modes.md). Runtime qualification is deferred.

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
