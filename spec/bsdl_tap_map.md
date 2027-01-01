# BSDL-mapped TAP responder

Use the BSDL register length and cell numbering directly in the TAP responder. The same TAP handles IR selection, Capture-DR, Shift-DR and Update-DR. The compact two-cells-per-pad mapping is the default when no cell map is configured.

Generate a SystemVerilog configuration call from a BSDL with literal or supported concatenated attributes.

~~~sh
python -B tools/bsdl.py device.bsd --tap-map
~~~

For a trusted BSDL requiring VHDL evaluation, use `tools/bsdl_ghdl.py` with the same flag and its existing `--work` option. The output lists the logical pad order and calls `configure_boundary_map`. Use that order when connecting the pads. Import `jtag_responder_pkg::*`, instantiate `jtag_responder_if` with the matching pad count, and insert the call before `serve()`. Set the part's IR length and IDCODE policy, then call `configure_boundary` with its SAMPLE, EXTEST and optional HIGHZ and CLAMP opcodes. Supply the optional fifth opcode when PRELOAD and SAMPLE have distinct encodings.

| Map entry | Behavior |
| --- | --- |
| Input and observation | Sample resolved input at the specified cell position |
| Output data | Capture functional output intent, or sample the resolved pad for a combined BIDIR cell |
| Output without control | Drive the latched value during EXTEST and CLAMP |
| Output with control | Apply the cell's disable polarity and its Z, 0, 1, weak 0, weak 1 or [KEEPER](bsdl_keeper.md) disable result |
| Shared control | Apply one stored control bit to the associated outputs |
| Internal cell | Capture its update latch |

Bit zero shifts out first. SAMPLE and PRELOAD maintain functional pad ownership and update the same latch. EXTEST and CLAMP apply that latch. HIGHZ releases the responder's strong and weak outputs. Connect `pad_value` and `pad_oe` to the resolved pad's normal driver and use a second assignment for the optional weak drive.

~~~systemverilog
assign pads[p]=tap.pad_oe[p]?tap.pad_value[p]:1'bz;
assign (weak1,weak0) pads[p]=tap.pad_weak[p];
~~~

During a functional capture, compare the associated functional enable signals after accounting for each pad's polarity. Disagreement on a shared control captures X. EXTEST captures the currently latched control bit. The emitter uses BSDL safe values to seed the responder's digital reset state. An unspecified shared control uses its common disable bit when available. Other unspecified values default to zero, or X with `--preserve-x`. Hand-authored maps can choose a different capture source per cell and an explicit reset image. Unsupported BSDL functions or disable results require a custom map or board model.

In a controller boundary-vector command, reuse a local enable-cell index for pads sharing a control. All logical enables in a vector must encode the same physical bit after polarity conversion. The controller rejects conflicts before pulsing TCK. Each pad's returned enable is decoded with its own polarity. Value cells remain unique and cannot overlap a control cell.

See [compliance pins](compliance_patterns.md) for BSDL parts that require pin qualification.

See [BSDL USERCODE](usercode.md) for optional read-only signature setup and multi-device scans.

See [INTEST and RUNBIST](internal_test.md) for core-side test modes. Runtime qualification is deferred.

[Texas Instruments Testability Primer, boundary-register description](https://www.ti.com/lit/an/ssya002d/ssya002d.pdf#page=58)
