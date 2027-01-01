# JTAG USERCODE

USERCODE selects a 32-bit read-only design signature. Configure the TAP's IR width and reset instruction policy first, then call `configure_usercode(opcode_words, value)` before `serve()`. The opcode is device specific and uses least significant word first. Capture-DR samples the configured value and Shift-DR emits bit zero first. Update-DR leaves the stored value intact. The TAP's existing queued response API can still inject a capture override for explicit stimulus.

Use the BSDL emitter for a concrete USERCODE opcode and a 32-bit `USERCODE_REGISTER` field.

~~~sh
python -B tools/bsdl.py device.bsd --usercode-sv
~~~

The emitter preserves unknown signature bits and emits configuration for each concrete alias. If an opcode pattern contains X, use the fixture's concrete encoding with the direct setup call. The GHDL extractor accepts the same flag for trusted VHDL-dependent attributes.

For mixed TAP chains, specify `"instruction": "USERCODE"` in the TDO-first input to `tools/bsdl_chain.py`. The tool selects a 32-bit DR and defaults the shift-in pattern to zero. A wildcard instruction pattern requires a concrete matching `opcode` override. USERCODE can be scanned alongside IDCODE or bypassed devices.

On the passive side, register the corresponding opcode and width with the existing `map_dr` chain configuration. For a DR observation known to select USERCODE on a TAP, call `captured_code32(tap_index, code)`. This extracts the first 32 captured TDO bits of that TAP's register and preserves X values. The accessor depends on the resolved chain path and applies equally to IDCODE.

[Altera IEEE 1149.1 boundary-scan handbook, USERCODE](https://docs.altera.com/api/khub/documents/9KxPT1ntPix4X26pKGpXbQ/content#page=14)

Runtime qualification remains NOT_RUN.
