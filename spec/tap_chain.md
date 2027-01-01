# Mixed TAP chains

Wire each TAP's TDO to the next TDI. Share TCK, TMS and TRST. List TAPs from the controller's TDO input back towards its TDI output. Set ir_bits on each peer before starting serve.

## Controller and monitor

Call scan_chain or use jtag_scan_chain_seq. Supply one IR and DR width per TAP. A zero DR width requests automatic BYPASS. The controller inserts an all-ones instruction and a single zero DR bit. Other TAPs consume exactly their IR and DR widths from instructions and payload in TAP order, low bit first. Captures follow the same order with automatic bypass fields removed. The TAP ends in Run-Test/Idle. Pause and idle counts apply to each scan. Set force_reset to reset before shifting the IR.

Status 1 rejects invalid lengths, nonmatching queue sizes and an explicit all-ones instruction paired with a multi-bit DR. Status 0 reports completion of both scans. Captures retain X/Z. The driver uses the supplied lengths and cannot infer the physical topology or TDO validity. Budget the UVM watchdog for both scans and all pauses.

For passive decoding call tap_slice(widths,tap_index,from_tdo,value) on a completed jtag_transfer. Include all physical lengths, using one for each bypassed DR. Pass the actual IR widths for an instruction scan. The function rejects partial or inconsistent lengths.

## Responder

Use define_dr(words,n) and post_ir(words,packet) for custom register length and queued capture data. Supply ceil(ir_bits / 32) low-first words with zero padding. Full-width matches take priority. The older register_width and post_key maps apply through 64 bits. If no match exists the target uses dr_bits and its ordinary capture FIFO. BYPASS and IDCODE retain local capture. Set has_idcode to zero for reset to BYPASS or provide idcode_ir for a wide reset instruction. The default idcode_op is zero extended.

At Update-IR and Update-DR, packet.side contains the entire previously active instruction. address holds its low 64 bits. data contains the new IR or DR value, with count valid bits. Prepare all capture replies before scan clocks when blocking_reply is enabled.

### Configure custom DR paths from BSDL

Run `python tools/bsdl_chain.py part.json --responder-sv` with a one-TAP manifest in the [passive configuration format](passive_paths.md#generate-paths-from-bsdl). Insert the emitted statement block in the bench before `tap.serve()`, with the responder interface named `tap`. Configure its IR width, IDCODE policy, and any standard boundary and test operations first. The emitted block checks the width and reset opcode and calls `define_dr` for the public custom instructions with a declared DR width.

This configures the scan length. Use `post_ir` to queue capture values, `define_register` for persistent data, or the part-specific boundary and test APIs for functional effects. Standard instruction handlers and their capture values remain under the bench's control. A custom alias of a standard register uses the declared scan length and the usual custom reply path unless the bench configures its behavior separately.

## Example

The first TAP bypasses. The middle TAP selects a custom 65-bit register with bit 72 set in its opcode. The last TAP selects IDCODE. Configure the physical TAP widths as 4, 73 and 5 before starting the responders.

~~~systemverilog
task automatic select_two(virtual jtag_if bus,virtual jtag_responder_if middle);
  int unsigned ir[$]='{4,73,5},dr[$]='{0,65,32};
  logic [31:0] opcode[$]='{32'h1,32'h0,32'h100};
  bit tx_ir[$],tx_dr[$];
  logic rx_ir[$],rx_dr[$];
  int unsigned status;
  jtag_responder_pkg::packet reply;
  middle.ir_bits=73;
  reply=new(); reply.data='{32'h1234,32'h5678,32'h1};
  if(!middle.define_dr(opcode,65) || !middle.post_ir(opcode,reply))
    $fatal(1,"Invalid TAP configuration");
  for(int i=0;i<73;i++) tx_ir.push_back(opcode[i/32][i%32]);
  for(int i=0;i<5;i++) tx_ir.push_back(i==0);
  repeat(97) tx_dr.push_back(0);
  bus.scan_chain(ir,dr,tx_ir,tx_dr,2,1,1,rx_ir,rx_dr,status);
endtask
~~~

## BSDL input

Run python tools/bsdl_chain.py board.json to emit the four input queues. Add --sv to emit a scan_bsdl task that resets the chain and executes the scan. BSDL paths are relative to the manifest. This example assumes the second entity declares IDCODE.

~~~json
[
  {"bsdl":"near_tdo.bsdl","instruction":"BYPASS"},
  {"bsdl":"near_tdi.bsdl","instruction":"IDCODE"}
]
~~~

The manifest uses MSB-first binary strings. Set opcode when a declaration has wildcards or multiple patterns. IDCODE, USERCODE, CLAMP, HIGHZ and aliases mapped to DEVICE_ID or BYPASS default to zero shift-in data. Supply data for other selected instructions. Use the instruction name BYPASS for automatic all-ones selection. CLAMP, HIGHZ and custom one-bit aliases retain their actual instruction encoding and occupy one DR bit. EXTEST, INTEST, SAMPLE, PRELOAD and SAMPLE_PRELOAD derive scan length from BOUNDARY_LENGTH. The tool uses the repository's common BSDL attribute parser. Resolve package-dependent descriptions before use. Runtime qualification remains pending.

### BSDL register associations

The planner reads `REGISTER_ACCESS` to resolve the DR width of additional instructions, including when RUNBIST selects a device-specific result register. It accepts associations to `BOUNDARY`, `BYPASS`, `DEVICE_ID`, and user registers with explicit lengths such as `RESULT[3] (RUNBIST)`. Later associations may reuse a previously declared user register and width. The planner checks any declared CAPTURES pattern length and derives no expected results from the pattern. When both the manifest and the BSDL supply a width, they must agree. Keep supplying `dr_bits` for an additional instruction whose BSDL has no association.

The following manifest entry supplies three shift-in bits and derives the width from the BSDL. Use the part's Run-Test/Idle timing with `chain_program` for instructions that require a dwell before result capture.

~~~json
{"bsdl":"device.bsdl","instruction":"RUNBIST","data":"000"}
~~~

[IEEE 1149.1-2001, BSDL register access description](https://fiona.dmcs.pl/~cmaj/JTAG/JTAG_IEEE-Std-1149.1-2001.pdf#page=164)

## Paused and repeated scans

See [segmented scans and retained DR values](segmented.md).

## Chain discovery

See [measured TAP inventory](inventory.md) for IDCODE and BYPASS decoding, partial IR width hints and ambiguous boundaries.

## Passive TAP paths

See [Track per-TAP data paths from observed JTAG instructions](passive_paths.md). Runtime qualification remains NOT_RUN.
