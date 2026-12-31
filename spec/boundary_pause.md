# Pause during boundary scans

Use the optional stops and holds arrays on boundary_vectors or the corresponding p_ fields on jtag_boundary_vectors_seq. Configure ir_stops and ir_holds for instruction scans, preload_stops and preload_holds for the SAMPLE/PRELOAD data scan, and active_stops and active_holds for the active data scans. Each pair can be empty.

A stop is the number of physical Shift edges already clocked. Supply increasing offsets strictly between zero and the scan length and a positive Pause hold per offset. These offsets include BYPASS and parked cells where present in that scan. All schedules are validated before any TCK pulses. The optional final_pause still occurs before Update, after all Shift bits.

IR pauses apply to SAMPLE/PRELOAD, active instruction selection and optional final BYPASS. The preload DR uses the full mapped width of selected TAPs, including parked TAPs. In active DR each parked or omitted TAP contributes one bit. The active schedule repeats for every vector. Pause and resume preserve the shifted bits and do not introduce a new Capture or Update. Keep the watchdog large enough for all Pause clocks and transitions.

The example preloads six DR bits across two TAPs and uses a five-bit active DR after parking the second TAP. The active pause occurs after shifting the four bits of the first TAP.

~~~systemverilog
  import jtag_vip_pkg::*;
  task automatic example(jtag_agent agent);
    jtag_boundary_vectors_seq s=new();
    s.command.p_ir_widths='{4,5};
    s.command.p_pad_counts='{2,1};
    s.command.p_parked='{0,1};
    s.command.p_sample_ir='{0,1,0,0,0,1,0,0,0};
    s.command.p_active_ir='{0,0,0,0,0,0,1,0,0};
    s.command.p_drive='{1,0,1,0,1,1}; s.command.p_enables='{1,1,1,1,1,1};
    s.command.p_settle='{2,3}; s.command.p_release_chain=1;
    s.command.p_ir_stops='{4}; s.command.p_ir_holds='{2};
    s.command.p_preload_stops='{2,4}; s.command.p_preload_holds='{1,3};
    s.command.p_active_stops='{4}; s.command.p_active_holds='{2};
    s.start(agent.sequencer);
  endtask
~~~


Runtime qualification remains NOT_RUN.

## Per-vector scan pauses

See [Schedule JTAG active boundary scan pauses per vector](vector_pauses.md). Runtime qualification remains NOT_RUN.
