# JTAG · Variable-length boundary and custom data registers

## Usage

Set register_width[opcode] to override dr_bits. The TAP shifts a dynamic ring, so boundary data is no longer limited to 64 bits. Reply data is low-first in 32-bit chunks. BYPASS and IDCODE capture locally. Enable custom_capture for an IR capture pattern with the mandatory low bits. Falling-edge updates publish the prior instruction in side and its low 64 bits in address, the scan length in count and the register value in data.

## Integration

Use IR widths of at least two bits. Each combined scan must fit signed 32-bit queue indices. Prequeue capture contents before starting a scan when blocking replies are enabled.

Use sim/jtag_vip.f from the VIP root with the UVM library available. Instantiate optional interfaces explicitly. Assign one owner per driven signal and provide reset and a testbench timeout.

## Implementation

- [hdl/jtag_responder_if.sv](../hdl/jtag_responder_if.sv)

See [combined transfers](combinations.md), [advanced modes](modes.md), [profile API](profiles.md), [earlier extensions](extensions.md), [responder](responder.md) and [transfer tasks](block_api.md).

## Status

Design reference — IEEE 1149.1 and BSDL integration. Runtime qualification is NOT_RUN. Stimulus policies cannot serve as independent RTL DUTs.


## Mixed TAP chains

See [full-width instructions, BSDL input and per-TAP capture](tap_chain.md).

## Paused and repeated scans

See [segmented scans and retained DR values](segmented.md).

## Chain discovery

See [measured TAP inventory](inventory.md) for IDCODE and BYPASS decoding, partial IR width hints and ambiguous boundaries.

## Integrated boundary register

See [TAP pad control](tap_boundary.md) for SAMPLE/PRELOAD, EXTEST, HIGHZ and CLAMP with a shared update latch.
