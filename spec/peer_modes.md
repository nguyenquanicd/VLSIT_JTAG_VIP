# JTAG · Variable-length boundary and custom data registers

## Usage

Set register_width[opcode] to override dr_bits. The TAP shifts a dynamic ring, so boundary data is no longer limited to 64 bits. Reply data is low-first in 32-bit chunks. BYPASS and IDCODE capture locally. Enable custom_capture for an IR capture pattern with the mandatory low bits. Falling-edge updates publish the full instruction in address, the scan length in count and the register value in data.

## Integration

Instruction width is 2–64 bits. Prequeue capture contents before starting a scan when blocking replies are enabled.

Use sim/jtag_vip.f from the VIP root with the UVM library available. Instantiate optional interfaces explicitly. Assign one owner per driven signal and provide reset and a testbench timeout.

## Implementation

- [hdl/jtag_responder_if.sv](../hdl/jtag_responder_if.sv)

See [combined transfers](combinations.md), [advanced modes](modes.md), [profile API](profiles.md), [earlier extensions](extensions.md), [responder](responder.md) and [transfer tasks](block_api.md).

## Status

Design reference — IEEE 1149.1 and BSDL integration. Runtime qualification is NOT_RUN. Stimulus policies cannot serve as independent RTL DUTs.
