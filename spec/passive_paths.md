# Passive multi-TAP path selection

Populate the live jtag_cfg before starting the monitor. Register devices in physical order starting at TDO. The passive decoder uses pin samples and the configured topology. It never reads the sequencer or responder state.

* add_tap(ir_width,reset_ir,reset_dr,fallback) appends a device. Use low-first 32-bit words with zero high padding. Empty reset_ir selects all-ones BYPASS with a one-bit DR. For IDCODE provide its opcode and a 32-bit reset DR. The optional fallback width defaults to zero, meaning unknown. Use a positive value only when every unmapped known opcode selects that length.
* map_dr(index,opcode,width) registers additional instructions, including EXTEST or SAMPLE/PRELOAD boundary lengths and one-bit CLAMP or HIGHZ paths. BYPASS and reset instructions are already mapped. Invalid widths, duplicate mappings and malformed opcode words return zero without modifying the map.
* Synchronize using TRST or five consecutive rising TCK edges with TMS high. An observed TAP reset restores each configured reset path. At Update-IR the decoder selects the new DR widths from the final TDI bits shifted into each device. Unknown bits or partially shifted instructions invalidate the affected selection until a known instruction or reset. Pause cycles consume no shift bits.
* Each transfer carries path_widths in chain order, path_known and path_bits. A zero width denotes an unresolved path. When any width is unresolved, path_bits is zero and device_slice refuses the scan. Raw samples remain available. Re-synchronize after decoder timeout or unknown clock or reset levels.
* device_slice(index,from_tdo,value) returns low-first bits. For scans longer than the physical path, TDO uses the initial capture and TDI uses the final update. For a short scan the requested device must fit entirely in the observed TDO prefix or final TDI suffix. Reset-aborted and malformed scans are rejected. The original tap_slice API still requires exact user-supplied lengths.

In the example the reset DR path is 33 bits. Selecting opcode 2 on TAP zero and the 37-bit opcode on TAP one gives a 97-bit path.

~~~systemverilog
  import jtag_vip_pkg::*;
  function automatic void configure_chain(jtag_cfg cfg);
    // TDO-nearest device resets to IDCODE. Second device resets to BYPASS.
    if(!cfg.add_tap(4,'{32'h1},32)) return;
    if(!cfg.add_tap(37,{},1)) return;
    if(!cfg.map_dr(0,'{32'h2},80)) return;
    if(!cfg.map_dr(1,'{32'h26,32'h10},17)) return;
  endfunction
  function automatic void observe(jtag_transfer scan);
    logic bits_q[$];
    if(!scan.instruction && scan.path_known && scan.path_bits==scan.bits)
      void'(scan.device_slice(1,1,bits_q));
  endfunction
~~~


Runtime qualification remains NOT_RUN.

## Generate paths from BSDL

Run `python tools/bsdl_chain.py board.json --passive-sv` to emit `configure_bsdl_paths(cfg)`. Include the function in the bench and call it on a fresh `jtag_cfg` before starting the agent. The manifest is ordered from the TAP nearest TDO towards TDI. Paths are relative to the manifest. The function uses the declared IR width, restores IDCODE or BYPASS on reset, and maps public standard and `REGISTER_ACCESS` instructions with known widths.

~~~json
[
  {
    "bsdl": "near_tdo.bsdl",
    "reset_opcode": "0001",
    "opcodes": {"USER_SCAN": ["0010", "0110"]}
  },
  {"bsdl": "near_tdi.bsdl"}
]
~~~

Use `reset_opcode` for an IDCODE declaration with multiple variants or don't-care bits. Use the optional `opcodes` object to provide the concrete variants of wildcard patterns used on the bus. Every concrete opcode explicitly listed by the BSDL remains mapped. Unmapped opcodes retain the monitor's unknown-width behavior. Instructions listed as private are omitted.

## Pause schedules for boundary scans

See [Pause JTAG boundary scans at physical IR and DR offsets](boundary_pause.md). Runtime qualification remains NOT_RUN.
