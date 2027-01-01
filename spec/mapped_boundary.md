# Explicit boundary cell mapping

Set cell_widths, value_cells and enable_cells in boundary_vectors, or populate the corresponding p_ fields in jtag_boundary_vectors_seq. Leave these queues empty for the compact layout. Each width describes the SAMPLE/PRELOAD data register of that TAP, in TDO-first order. A full-width active instruction must select a register with the same layout. An omitted TAP has width one. A parked TAP uses the supplied width during preload and one bit during active scans.

Value and enable arrays contain one local, zero-based scan position per pad in the same logical order as each drive vector. Position zero is the first bit shifted out of that device. Value positions must be distinct and cannot overlap enable positions within a device. Enable positions can be shared when every affected pad requests the same physical bit after polarity conversion. By default, driving and observing use the same position and each pad uses an active-high enable cell.

Optional fill_cells contains the full preload register bits, in TDO-first order with a one-bit placeholder for each omitted TAP. Mapped cells overwrite their fill bits. Unmapped cells receive the same fill bits on every full-width scan. With an empty fill list they receive zero. Choose safe values for auxiliary cells before using EXTEST.

Functional and active results still use the logical pad order. The example places two pad pairs at noncontiguous positions in a six-bit register and supplies values for the remaining cells. The second TAP remains in BYPASS.

~~~systemverilog
  import jtag_vip_pkg::*;
  task automatic example(jtag_agent agent);
    jtag_boundary_vectors_seq s=new();
    s.command.p_ir_widths='{4,5};
    s.command.p_pad_counts='{2,0};
    s.command.p_parked='{0,0};
    s.command.p_sample_ir='{0,1,0,0};
    s.command.p_active_ir='{0,0,0,0};
    s.command.p_drive='{1,0,0,1}; s.command.p_enables='{1,1,1,1};
    s.command.p_settle='{2,3};
    s.command.p_cell_widths='{6,1};
    s.command.p_value_cells='{4,1}; s.command.p_enable_cells='{2,5};
    s.command.p_fill_cells='{1,0,0,1,0,0,0};
    s.start(agent.sequencer);
  endtask
~~~


Runtime qualification remains NOT_RUN.

## Pause schedules for boundary scans

See [Pause JTAG boundary scans at physical IR and DR offsets](boundary_pause.md). Runtime qualification remains NOT_RUN.

## Per-vector scan pauses

See [Schedule JTAG active boundary scan pauses per vector](vector_pauses.md). Runtime qualification remains NOT_RUN.

## Separate boundary input cells

See [Map separate JTAG boundary observation cells and enable polarities](boundary_input_cells.md). Runtime qualification remains NOT_RUN.

## Fixed-direction boundary pads

See [Support fixed-direction pads in mapped boundary scan vectors](fixed_pad_cells.md). Runtime qualification remains NOT_RUN.
