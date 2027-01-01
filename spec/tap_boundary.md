# TAP-controlled digital boundary register

Use jtag_responder_if #(PADS) and connect the functional data, output enables and resolved pads. The example selects a compact 80-bit boundary register for 40 pads. Drive each functional output through the mux exactly once. External drivers and pull resistors can share the resolved pad net.

```systemverilog
  logic clk,rst_n,tck,tms,tdi,trst_n,tdo,tdo_oe;
  logic [39:0] functional_value,functional_oe;
  tri [39:0] pads;
  jtag_responder_if #(40) tap(clk,rst_n,tck,tms,tdi,trst_n,tdo,tdo_oe);
  assign tap.pad_sample=pads;
  assign tap.functional_value=functional_value;
  assign tap.functional_oe=functional_oe;
  for(genvar i=0;i<40;i++)
    assign pads[i]=tap.pad_oe[i]?tap.pad_value[i]:1'bz;
  initial begin
    tap.ir_bits=4;
    if(!tap.configure_boundary('{2},'{0},'{3},'{4}))
      $fatal(1,"Invalid boundary opcodes");
    tap.serve();
  end
```

## Instruction mapping

Set the IR width and IDCODE policy first. configure_boundary takes SAMPLE/PRELOAD, EXTEST and optional HIGHZ and CLAMP opcodes. Supply least-significant 32-bit words first. An empty optional opcode omits that function. Each instruction must fit the IR and be distinct from BYPASS, active IDCODE and other registered instructions. Configure before serve(). The default interface has one pad and no boundary instructions enabled.

| Instruction | Selected DR | Pad ownership |
| --- | --- | --- |
| SAMPLE/PRELOAD | 2 × PADS | Functional data and enables |
| EXTEST | 2 × PADS | Shared update latch |
| HIGHZ | One-bit bypass | All output enables off |
| CLAMP | One-bit bypass | Shared update latch |
| Other | Existing TAP policy | Functional data and enables |

Capture-DR samples resolved pad levels in the low half and effective output enables in the high half. Bit zero shifts first. Shift and Pause retain the previous output latch. Update-DR replaces the latch on the falling TCK edge for SAMPLE/PRELOAD or EXTEST. Use SAMPLE/PRELOAD to preload values before selecting EXTEST or CLAMP. A bypass scan under HIGHZ or CLAMP leaves the latch intact. TAP reset restores functional ownership and clears the latch. Existing packet data and side queues report shifted words and the active IR.

## UVM and scope

Use jtag_typed_responder #(40) with a matching virtual jtag_responder_if #(40) config_db entry for this example. The existing jtag_responder factory name retains the default specialization. Start either direct serve() or the UVM peer.

This example uses the compact two-bit-per-pad mapping. Use the [BSDL-mapped TAP responder](bsdl_tap_map.md) for explicit cell positions, control polarity and shared output controls. The standalone jtag_boundary_bank remains available for externally decoded TAP controls. Runtime qualification remains NOT_RUN.

## Mixed TAP controller

See [boundary vectors](boundary_vectors.md) for preloading, holding parked TAPs and capturing several vectors under one grant.

## Mapped boundary chains

See [Map JTAG boundary values and enables to explicit capture and shift cells](mapped_boundary.md). Runtime qualification remains NOT_RUN.

## Separate boundary input cells

See [Map separate JTAG boundary observation cells and enable polarities](boundary_input_cells.md). Runtime qualification remains NOT_RUN.
