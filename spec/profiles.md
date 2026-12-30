# JTAG · BSDL-driven SystemVerilog boundary pad generation

## Usage

Run python tools/bsdl.py device.bsdl --sv to emit bsdl_pad_bank to stdout. Indexed port names retain their indices. Local constant references are expanded. Connect parallel pins in first cell order using the emitted comments. Connect cap, shift and update to the selected boundary register. Preload safe data before EXTEST.

## Integration

Common CONTROL, CONTROLR, INTERNAL, INPUT, OBSERVE_ONLY, OUTPUT2/3 and BIDIR functions. X reset defaults to zero. Full VHDL elaboration requires an external compiler.

Use sim/jtag_vip.f from the VIP root with the UVM library available. Instantiate optional interfaces explicitly. Assign one owner per driven signal and provide reset and a testbench timeout.

## Implementation

- [tools/bsdl.py](../tools/bsdl.py)

See [earlier extensions](extensions.md), [responder](responder.md) and [transfer tasks](block_api.md).

## Status

Design reference — IEEE 1149.1 and BSDL integration. Runtime qualification is NOT_RUN. Stimulus policies cannot serve as independent RTL DUTs.
