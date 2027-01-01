# JTAG · Elaborated BSDL to boundary logic with reset and disable policy

## Usage

Pass --sv to either bsdl.py or bsdl_ghdl.py. Add --preserve-x to keep unknown reset bits. Unspecified control bits default to their disable polarity. Explicit disabled 0/1 values drive the pad. Use the generated board wrapper for [KEEPER](bsdl_keeper.md) behavior. BIDIR captures pad input and uses latched data in EXTEST. Only elaborate trusted VHDL in a dedicated work directory.

## Integration

Use trusted matching VHDL packages for elaboration. Digital strength resolution does not model continuous voltages.

Use sim/jtag_vip.f from the VIP root with the UVM library available. Instantiate optional interfaces explicitly. Assign one owner per driven signal and provide reset and a testbench timeout.

## Implementation

- [tools/bsdl.py](../tools/bsdl.py)
- [tools/bsdl_ghdl.py](../tools/bsdl_ghdl.py)

See [profile API](profiles.md), [earlier extensions](extensions.md), [responder](responder.md) and [transfer tasks](block_api.md).

## Status

Design reference — IEEE 1149.1 and BSDL integration. Runtime qualification is NOT_RUN. Stimulus policies cannot serve as independent RTL DUTs.


## BSDL pad generation with resolved board pulls

See the [combined mode API](combinations.md). Runtime qualification is deferred.


## Variable-length boundary and custom data registers

See the [peer and monitor API](peer_modes.md). Runtime qualification is deferred.
