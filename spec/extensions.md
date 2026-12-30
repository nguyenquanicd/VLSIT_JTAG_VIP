# JTAG · VHDL-backed attribute evaluation and boundary cell pad bank

## API

Use tools/bsdl.py for literals or tools/bsdl_ghdl.py device.bsd --work /external/new-directory --package support.vhd for computed attributes. Repeat --package in dependency order. Use --generic NAME=VALUE for static parameters. This optional path runs GHDL on trusted VHDL, requires compatible packages and must use a new external work directory. The jtag_boundary_bank module captures and shifts pad values with enable bits above data bits. Update-DR latches on the falling edge. EXTEST selects the boundary driver with tri-state and weak pull resolution.

## Integration limits

Use trusted matching VHDL packages for elaboration. Digital strength resolution does not model continuous voltages.

Use the updated sim/jtag_vip.f from the repository root with UVM compiled first. Additional standalone interfaces and modules require explicit instantiation. The default UVM agent does not automatically enable them. Run standalone tasks only while their pins have no other active driver. Provide external reset and timeout handling.

## Source map

- [hdl/jtag_advanced.sv](../hdl/jtag_advanced.sv)
- [hdl/jtag_responder_if.sv](../hdl/jtag_responder_if.sv)
- [hdl/jtag_if.sv](../hdl/jtag_if.sv)
- [hdl/jtag_block.svh](../hdl/jtag_block.svh)
- [tools/bsdl_ghdl.py](../tools/bsdl_ghdl.py)

## Reference and evidence

Design reference — IEEE 1149.1 and BSDL integration. Development source only. Simulation, conformance, coverage, mutation and independent RTL qualification are NOT_RUN. Never substitute these stimulus utilities for a separately sourced RTL DUT.


## BSDL-driven SystemVerilog boundary pad generation

See the [profile API and configuration](profiles.md). Runtime qualification is deferred.


## Elaborated BSDL to boundary logic with reset and disable policy

See the [advanced mode API and configuration](modes.md). Runtime qualification is deferred.


## BSDL pad generation with resolved board pulls

See the [combined mode API](combinations.md). Runtime qualification is deferred.


## Variable-length boundary and custom data registers

See the [peer and monitor API](peer_modes.md). Runtime qualification is deferred.
