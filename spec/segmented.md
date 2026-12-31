# Segmented IR and DR scans

chain_program and jtag_chain_program_seq load one instruction vector followed by scans complete DR sweeps under the same sequencer grant. The [TAP order and automatic BYPASS convention](tap_chain.md) apply. The legacy scan_chain uses one sweep without intermediate stops.

## Example

Connect three TAPs with IR widths 5, 4 and 8 in order from TDO to TDI. Configure the middle TAP with ir_bits equal to four. Run setup before starting the two endpoint responders. The middle TAP is bypassed. Each sweep shifts 50 physical DR bits and returns 49 active bits. The three results occupy consecutive 49-bit slices. The first and second pauses surround the bypass bit.

~~~systemverilog
  import jtag_vip_pkg::*;
  task automatic setup(virtual jtag_responder_if near_tdo,near_tdi);
    near_tdo.ir_bits=5; near_tdi.ir_bits=8;
    if(!near_tdo.define_register('{32'h9},12,'{32'ha55},'{32'h0ff}))
      $fatal(1,"TDO-side policy");
    if(!near_tdi.define_register('{32'h22},37,'{32'h12345678,32'h12},'{}))
      $fatal(1,"TDI-side policy");
  endtask
  task automatic segmented(jtag_agent agent);
    jtag_chain_program_seq s=new();
    s.command.p_ir_widths='{5,4,8};
    s.command.p_dr_widths='{12,0,37};
    s.command.p_instructions='{1,0,0,1,0, 0,1,0,0,0,1,0,0};
    s.command.p_scans=3;
    for(int i=0;i<147;i++) s.command.p_payload.push_back(i%3==0);
    s.command.p_ir_stops='{5,9}; s.command.p_ir_holds='{2,1};
    s.command.p_dr_stops='{12,13,32}; s.command.p_dr_holds='{1,4,2};
    s.command.p_force_reset=1; s.command.p_idle_cycles=2;
    s.start(agent.sequencer);
    $display("status %0d captured %0d bits",s.command.status,s.command.p_dr_capture.size());
  endtask
~~~

## Scan timing

* ir_stops and dr_stops count physical bits already shifted, including automatic BYPASS fields. Supply strictly increasing offsets between one and the physical length minus one. Match each with a positive pause length in ir_holds or dr_holds. The DR plan repeats for each sweep.
* The last shifted bit before a pause enters Exit1. The controller traverses Pause and Exit2, then returns directly to Shift. No recapture or update occurs between sections. final_pause optionally inserts a final pause before Update. idle_cycles adds clocks in Run-Test/Idle after each scan.
* Set keep_ir to skip the IR scan only when the controller is already synchronized in Run-Test/Idle and the correct instruction is active. Supply empty instructions and IR pause queues, clear force_reset and specify the actual DR layout. The controller cannot infer an external instruction change.
* Status 1 rejects inconsistent dimensions or plans before issuing clocks. Status zero indicates scan completion. Size the watchdog for all shifted bits, transitions, pauses and idle cycles. The physical length per scan and the aggregate active payload must fit signed 32-bit queue indexing.
* The passive monitor records pause_offsets and pause_lengths in order, including final pauses. resume_count excludes exits to Update. Captures preserve four-state TDO samples.

## Responder state

define_register takes a low-word-first instruction, DR bit length, seed words and writable mask words. Supply one word per 32 bits, rounding up. An empty writable queue enables all valid bits. BYPASS and IDCODE remain reserved. Configure policies before traffic. Update-DR applies only enabled bits. The next Capture-DR returns that stored value. Reset restores the seed. The first example register preserves its top four bits.

A queued post_ir response overrides one capture. The stored register takes priority over legacy opcode and FIFO policies. The next update still applies the register mask. Update notices carry shifted data in data and applied masks in mask. These policies provide stimulus only. Independent RTL qualification remains pending.

## Chain discovery

See [measured TAP inventory](inventory.md) for IDCODE and BYPASS decoding, partial IR width hints and ambiguous boundaries.

## Passive TAP paths

See [Track per-TAP data paths from observed JTAG instructions](passive_paths.md). Runtime qualification remains NOT_RUN.
