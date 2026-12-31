# Per-vector scan pauses

Set `p_vector_pause_counts` to one count per active vector on `jtag_boundary_vectors_seq`. Concatenate each vector's stop positions in `p_active_stops` and its corresponding hold counts in `p_active_holds`. A zero count skips intermediate Pause for that vector. A direct `boundary_vectors` call can pass the counts after the active hold queue. An empty counts queue retains the original shared schedule.

The controller validates every slice and the two flattened queues before any TCK pulses. Within each slice, stop positions are strictly increasing physical Shift offsets. They restart at the beginning of the vector's scan and include BYPASS and parked-device bits where present. Holds count positive Pause clocks. The sequence retains the current shifted bits and returns to Shift without another Capture or Update.

Mapped cells and compact pad layouts use the same schedule. IR and SAMPLE/PRELOAD pauses remain separately configurable. The optional final pause still applies before Update. The example skips intermediate Pause during its first active scan and pauses twice during its second.


~~~systemverilog

  import jtag_vip_pkg::*;
  task automatic example(jtag_agent agent);
    jtag_boundary_vectors_seq seq=new();
    seq.command.p_ir_widths='{4,5};
    seq.command.p_pad_counts='{2,1};
    seq.command.p_parked='{0,1};
    seq.command.p_sample_ir='{0,1,0,0,0,1,0,0,0};
    seq.command.p_active_ir='{0,0,0,0,0,0,1,0,0};
    seq.command.p_drive='{1,0,1,0,1,1}; seq.command.p_enables='{1,1,1,1,1,1};
    seq.command.p_settle='{2,3}; seq.command.p_release_chain=1;
    seq.command.p_ir_stops='{4}; seq.command.p_ir_holds='{2};
    seq.command.p_preload_stops='{2,4}; seq.command.p_preload_holds='{1,3};
    seq.command.p_active_stops='{1,4}; seq.command.p_active_holds='{2,3};
    seq.command.p_vector_pause_counts='{0,2};
    seq.start(agent.sequencer);
  endtask

~~~


Runtime qualification remains NOT_RUN.

## Separate boundary input cells

See [Map separate JTAG boundary observation cells and enable polarities](boundary_input_cells.md). Runtime qualification remains NOT_RUN.

## Fixed-direction boundary pads

See [Support fixed-direction pads in mapped boundary scan vectors](fixed_pad_cells.md). Runtime qualification remains NOT_RUN.
