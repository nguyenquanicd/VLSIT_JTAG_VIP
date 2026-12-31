# Separate boundary input cells

Populate `p_observe_cells` in the mapped boundary-vector command when a pad has distinct drive and observation cells. Entries use the same logical pad order as `p_value_cells`. Each position is local to its TAP, zero-based and ordered by Shift position. The drive positions still receive the requested preload and active values. Functional and active captures take their pad value from the observation positions. An empty observation queue uses the drive positions.

Populate `p_enable_active_low` with one bit per logical pad when its enable cell has inverted polarity. A set bit writes the complement of the logical enable and converts the captured enable back to logical polarity. The command validates mapping lengths and positions before pulsing TCK. Fill values retain their physical encoding, including those of observation-only cells.

The new options work with parked devices, repeated active scans, per-vector pauses and optional BYPASS release. Direct `boundary_vectors` calls accept the optional queues after `vector_pause_counts`. Mapped pads with fixed directions can mark inapplicable cells as absent. Supply the physical layout expected by the selected SAMPLE/PRELOAD and active instruction.

The example maps two pads to separate drive, observation and enable cells. The first pad uses an active-low enable. The second TAP is omitted from the active data layout and contributes one BYPASS bit.


~~~systemverilog

  import jtag_vip_pkg::*;
  task automatic example(jtag_agent agent);
    jtag_boundary_vectors_seq seq=new();
    seq.command.p_ir_widths='{4,5};
    seq.command.p_pad_counts='{2,0};
    seq.command.p_parked='{0,0};
    seq.command.p_sample_ir='{0,1,0,0};
    seq.command.p_active_ir='{0,0,0,0};
    seq.command.p_drive='{1,0,0,1};
    seq.command.p_enables='{1,1,0,1};
    seq.command.p_settle='{2,3};
    seq.command.p_cell_widths='{7,1};
    seq.command.p_value_cells='{0,3};
    seq.command.p_enable_cells='{1,4};
    seq.command.p_observe_cells='{2,5};
    seq.command.p_enable_active_low='{1,0};
    seq.command.p_fill_cells='{0,0,0,0,0,0,1,0};
    seq.command.p_active_stops='{3};
    seq.command.p_active_holds='{2};
    seq.command.p_vector_pause_counts='{0,1};
    seq.start(agent.sequencer);
  endtask

~~~


Runtime qualification remains NOT_RUN.

## Fixed-direction boundary pads

See [Support fixed-direction pads in mapped boundary scan vectors](fixed_pad_cells.md). Runtime qualification remains NOT_RUN.
