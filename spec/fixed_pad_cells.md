# Fixed-direction boundary pads

Use the absent cell marker `32'hffff_ffff` in the explicit cell mapping to describe pads without programmable drive, enable or observation cells. Use actual zero-based cell positions for the cells that exist.

An input-only pad has absent value and enable cells and a valid observation cell. Supply zero drive and enable values for it in every vector. The sequence captures its input value and reports logical output enable zero. A fixed-enabled output has a value cell and an absent enable cell. Supply enable one in every vector and leave its active-low enable option clear. The sequence reports logical output enable one. An output with no observable data cell can mark its observation absent to return X for that value.

Present drive and enable positions must remain distinct. Present observation positions must be unique within each TAP. The controller checks all mapped positions and per-vector direction constraints before any TCK activity. Unused or observation-only locations keep their fill bits while shifting. The existing logical pad ordering and physical scan widths remain intact.

The example maps an input-only pad, a fixed output without an observation cell and a bidirectional pad with an active-low enable cell in one TAP.


~~~systemverilog

  import jtag_vip_pkg::*;
  task automatic example(jtag_agent agent);
    jtag_boundary_vectors_seq seq=new();
    seq.command.p_ir_widths='{4};
    seq.command.p_pad_counts='{3};
    seq.command.p_parked='{0};
    seq.command.p_sample_ir='{0,1,0,0};
    seq.command.p_active_ir='{0,0,0,0};
    seq.command.p_drive='{0,1,0,0,0,1};
    seq.command.p_enables='{0,1,1,0,1,0};
    seq.command.p_settle='{2,3};
    seq.command.p_cell_widths='{6};
    seq.command.p_value_cells='{32'hffff_ffff,1,3};
    seq.command.p_enable_cells='{32'hffff_ffff,32'hffff_ffff,4};
    seq.command.p_observe_cells='{0,32'hffff_ffff,5};
    seq.command.p_enable_active_low='{0,0,1};
    seq.command.p_fill_cells='{0,0,1,0,0,0};
    seq.start(agent.sequencer);
  endtask

~~~


Runtime qualification remains NOT_RUN.
