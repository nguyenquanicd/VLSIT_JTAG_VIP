# Mixed TAP boundary vectors

Call boundary_vectors on jtag_if or start jtag_boundary_vectors_seq. This service uses the [compact boundary layout](tap_boundary.md) with one value and one enable per pad. It holds the driver grant through preload, active scans and optional release. Supply the board's actual instruction encodings. A chain with another cell ordering needs an explicit mapping or the general chain_program service.

## Three TAP example

The TDO-nearest TAP uses four IR bits and two pads. A five-bit TAP stays in BYPASS. A four-bit TAP preloads one output and selects CLAMP. The example assumes SAMPLE/PRELOAD opcode 2, EXTEST opcode 0 and CLAMP opcode 4. Two active captures observe the first TAP while the last holds high.

```systemverilog
  import jtag_vip_pkg::*;
  task automatic drive_chain(jtag_agent agent);
    jtag_boundary_vectors_seq seq;
    seq=new();
    seq.command.p_ir_widths='{4,5,4};
    seq.command.p_pad_counts='{2,0,1};
    seq.command.p_parked='{0,0,1};
    seq.command.p_sample_ir='{0,1,0,0, 0,1,0,0};
    seq.command.p_active_ir='{0,0,0,0, 0,0,1,0};
    seq.command.p_drive='{1,0,1, 0,1,1};
    seq.command.p_enables='{1,1,1, 1,1,1};
    seq.command.p_settle='{2,3};
    seq.command.p_force_reset=1;
    seq.command.p_release_chain=1;
    seq.start(agent.sequencer);
  endtask
```

## Preparing the scan

- List ir_widths, pad_counts and parked in TDO-first order. Use zero pads for an omitted TAP. Its instruction becomes all ones and it contributes one bypass bit to each DR scan.
- Concatenate sample_ir and active_ir in the same order, omitting zero-pad devices. Each instruction starts with its least significant bit. Set parked for an active one-bit DR such as HIGHZ or CLAMP. Leave it clear for EXTEST or SAMPLE with a full boundary register.
- Supply one settle count per vector. Append drive and enables in vector order, then TAP order and increasing pin index. Include parked pins in every vector and keep their values and enables constant. Invalid lengths, BYPASS on a selected TAP and attempts to change parked values return status 1 before clocking.
- force_reset requests five TMS-high clocks before entering idle. An unknown controller TAP state also triggers reset. final_pause inserts Pause cycles before each update. Budget the watchdog for the entire chain including pauses, settling and release.

## Capture timing

The controller scans SAMPLE/PRELOAD, captures functional_pads and functional_oe and preloads the first vector. Both output queues include parked devices. It then scans active_ir and waits settle[i] idle clocks before each vector capture. Each DR scan captures the current state while shifting the next vector. The final scan reloads the final vector. sensed and observed_oe contain four-state samples in vector order for full-width active devices only. completed counts finished active scans. Status 0 indicates scan completion. Inspect the sensed values separately.

release_chain selects all-ones BYPASS after the final vector. The UVM field p_release_chain defaults to one. Clearing it leaves the active instructions selected. A watchdog abort may interrupt the scan before release. Check the UVM completion and reset the TAP before relying on its output state after interruption.

Runtime qualification remains NOT_RUN.

## Mapped boundary chains

See [Map JTAG boundary values and enables to explicit capture and shift cells](mapped_boundary.md). Runtime qualification remains NOT_RUN.

## Pause schedules for boundary scans

See [Pause JTAG boundary scans at physical IR and DR offsets](boundary_pause.md). Runtime qualification remains NOT_RUN.

## Per-vector scan pauses

See [Schedule JTAG active boundary scan pauses per vector](vector_pauses.md). Runtime qualification remains NOT_RUN.

## Separate boundary input cells

See [Map separate JTAG boundary observation cells and enable polarities](boundary_input_cells.md). Runtime qualification remains NOT_RUN.

## Fixed-direction boundary pads

See [Support fixed-direction pads in mapped boundary scan vectors](fixed_pad_cells.md). Runtime qualification remains NOT_RUN.

## Auxiliary DR scans during boundary vectors

See [Auxiliary DR scans during JTAG boundary vectors](boundary_aux_dr.md). Runtime qualification remains NOT_RUN.
