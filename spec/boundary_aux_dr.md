# Auxiliary DR scans during JTAG boundary vectors

Use jtag_boundary_vectors_seq with p_aux_widths, or the boundary_vectors_aux interface task. Provide one width per TAP in TDO-first order. Use a positive auxiliary width for a TAP with zero logical boundary pads and width zero for every other TAP. Auxiliary TAPs select BYPASS for SAMPLE/PRELOAD and select the supplied opcode for the active scans. The boundary TAPs keep their existing SAMPLE, EXTEST and parked paths.

Provide p_aux_ir as low-first opcode bits for each auxiliary TAP. Supply p_aux_drive for the bits to shift in under the selected instruction, in vector order and then TDO-first TAP order. An empty drive queue shifts zeros. p_aux_captured returns each active scan's auxiliary capture bits in the same order, retaining X and Z. Preload capture and boundary observation packing are unchanged. Active pause locations count physical bits across the expanded scan.

```systemverilog
import jtag_vip_pkg::*;

task automatic capture_boundary_and_id(jtag_agent agent);
  jtag_boundary_vectors_seq seq=new();
  seq.command.p_ir_widths='{4,5};
  seq.command.p_pad_counts='{1,0};
  seq.command.p_parked='{0,0};
  seq.command.p_sample_ir='{0,1,0,0};
  seq.command.p_active_ir='{0,0,0,0};
  seq.command.p_aux_widths='{0,32};
  seq.command.p_aux_ir='{1,0,0,0,0};
  seq.command.p_drive='{0,1};
  seq.command.p_enables='{1,1};
  seq.command.p_settle='{2,2};
  seq.command.p_force_reset=1;
  seq.start(agent.sequencer);
endtask
```

Use the actual board opcode and register width. In the example, the second TAP returns one 32-bit IDCODE per active scan. For a custom DR, choose its documented shift-in values with its Update-DR behavior in mind. Optional release selects BYPASS across the entire chain. See [TI MSP432E4 JTAG data registers](https://www.ti.com/lit/ug/slau723a/slau723a.pdf#page=192) for an example covering IDCODE and BYPASS widths.

Runtime qualification remains NOT_RUN.
