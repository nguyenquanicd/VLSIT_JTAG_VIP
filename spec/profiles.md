# JTAG · BSDL-driven SystemVerilog boundary pad generation

## Usage

Run python tools/bsdl.py device.bsdl --sv to emit bsdl_pad_bank to stdout. Indexed port names retain their indices. Local constant references are expanded. Connect parallel pins in first cell order using the emitted comments. Connect cap, shift and update to the selected boundary register. Preload safe data before EXTEST.

## Integration

Use trusted matching VHDL packages for elaboration. Digital strength resolution does not model continuous voltages.

Use sim/jtag_vip.f from the VIP root with the UVM library available. Instantiate optional interfaces explicitly. Assign one owner per driven signal and provide reset and a testbench timeout.

## Implementation

- [tools/bsdl.py](../tools/bsdl.py)

See [earlier extensions](extensions.md), [responder](responder.md) and [transfer tasks](block_api.md).

## Status

Design reference — IEEE 1149.1 and BSDL integration. Runtime qualification is NOT_RUN. Stimulus policies cannot serve as independent RTL DUTs.


## Elaborated BSDL to boundary logic with reset and disable policy

See the [advanced mode API and configuration](modes.md). Runtime qualification is deferred.


## BSDL pad generation with resolved board pulls

See the [combined mode API](combinations.md). Runtime qualification is deferred.


## Variable-length boundary and custom data registers

See the [peer and monitor API](peer_modes.md). Runtime qualification is deferred.
