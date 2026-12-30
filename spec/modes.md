# JTAG · Elaborated BSDL to boundary logic with reset and disable policy

## Usage

Pass --sv to either bsdl.py or bsdl_ghdl.py. Add --preserve-x to keep unknown reset bits. Unspecified control bits default to their disable polarity. Explicit disabled 0/1 values drive the pad. BIDIR captures pad input and uses latched data in EXTEST. Only elaborate trusted VHDL in a dedicated work directory.

## Integration

Use GHDL with matching packages for computed VHDL attributes. Wire external weak pulls and analog pads in the board harness.

Use sim/jtag_vip.f from the VIP root with the UVM library available. Instantiate optional interfaces explicitly. Assign one owner per driven signal and provide reset and a testbench timeout.

## Implementation

- [tools/bsdl.py](../tools/bsdl.py)
- [tools/bsdl_ghdl.py](../tools/bsdl_ghdl.py)

See [profile API](profiles.md), [earlier extensions](extensions.md), [responder](responder.md) and [transfer tasks](block_api.md).

## Status

Design reference — IEEE 1149.1 and BSDL integration. Runtime qualification is NOT_RUN. Stimulus policies cannot serve as independent RTL DUTs.
