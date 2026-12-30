// SPDX-License-Identifier: Apache-2.0


task automatic transfer_block(
  input int unsigned ir, bit_count, raw_path, pause_cycles, idle_cycles, force_reset,
  inout logic [31:0] words[$],
  input logic [31:0] masks[$],
  output logic [31:0] responses[$],
  output int unsigned status
);
  status=0; responses.delete();
  begin : execute_block
  logic [31:0] sample;
  if(!bit_count || bit_count>words.size()*32 || (raw_path && masks.size()!=words.size())) begin status=1; return; end
  if(force_reset || (!tap_ready && !raw_path)) begin repeat(5) pulse(1,0); pulse(0,0); tap_ready=1; end
  if(!raw_path) begin pulse(1,0); if(ir) pulse(1,0); pulse(0,0); pulse(0,0); end
  for(int j=0;j<bit_count;j++) begin
    if(j%32==0) sample=0;
    pulse(raw_path?masks[j/32][j%32]:j==bit_count-1,words[j/32][j%32]);
    sample[j%32]=captured;
    if(j%32==31 || j==bit_count-1) responses.push_back(sample);
  end
  if(raw_path) tap_ready=0;
  else begin
    if(pause_cycles) begin repeat(pause_cycles) pulse(0,0); pulse(1,0); end
    pulse(1,0); pulse(0,0); repeat(idle_cycles) pulse(0,0);
  end
  end
endtask


task automatic discover_chain(input int unsigned max_devices,output bit stream[$]);
  stream.delete(); tick();
  repeat(5) pulse(1,0); pulse(0,0);
  pulse(1,0); pulse(0,0); pulse(0,0);
  for(int i=0;i<32*(max_devices+1);i++) begin
    pulse(i==32*(max_devices+1)-1,1);
    stream.push_back(captured);
  end
  pulse(1,0); pulse(0,0); tap_ready=1;
endtask


task automatic reset_pin(input int unsigned cycles=2);
  tick(); trst_n=0; tap_ready=0; repeat(cycles) tick(); trst_n=1; tick();
endtask


// TAP zero is nearest TDO. Input and output queues omit bypassed TAPs.
task automatic scan_chain(input int unsigned ir_widths[$],dr_widths[$],
    input bit instructions[$],payload[$],input int unsigned pause_cycles,idle_cycles,
    input bit force_reset,output logic ir_capture[$],dr_capture[$],output int unsigned status);
  int unsigned no_breaks[$],no_holds[$];
  chain_program(ir_widths,dr_widths,instructions,payload,1,0,
                no_breaks,no_holds,no_breaks,no_holds,pause_cycles,idle_cycles,
                force_reset,ir_capture,dr_capture,status);
endtask

function automatic bit valid_stops(input int unsigned offsets[$],holds[$],
                                  input longint unsigned length);
  if(offsets.size()!=holds.size()) return 0;
  foreach(offsets[i]) begin
    if(!offsets[i] || offsets[i]>=length || !holds[i]) return 0;
    if(i && offsets[i]<=offsets[i-1]) return 0;
  end
  return 1;
endfunction

// Enter from Run-Test/Idle. Pause offsets count physical Shift edges.
task automatic shift_sections(input bit ir_scan,input bit vector_in[$],
    input int unsigned offsets[$],holds[$],input int unsigned final_pause,idles,
    output logic vector_out[$]);
  int stop_index;
  stop_index=0; vector_out.delete(); tap_ready=0;
  pulse(1,0); if(ir_scan) pulse(1,0);
  pulse(0,0); pulse(0,0);
  foreach(vector_in[i]) begin
    bit stop_here;
    stop_here=stop_index<offsets.size() && offsets[stop_index]==i+1;
    pulse(stop_here || i+1==vector_in.size(),vector_in[i]);
    vector_out.push_back(captured);
    if(stop_here) begin
      // Exit1 -> Pause -> Exit2 -> Shift. No Capture or Update here.
      repeat(holds[stop_index]) pulse(0,0);
      pulse(1,0); pulse(0,0); stop_index++;
    end
  end
  if(final_pause) begin repeat(final_pause) pulse(0,0); pulse(1,0); end
  pulse(1,0); pulse(0,0); repeat(idles) pulse(0,0);
  tap_ready=1;
endtask

task automatic chain_program(input int unsigned ir_widths[$],dr_widths[$],
    input bit instructions[$],payload[$],input int unsigned scans,input bit keep_ir,
    input int unsigned ir_stops[$],ir_holds[$],dr_stops[$],dr_holds[$],
    input int unsigned final_pause,idle_cycles,input bit force_reset,
    output logic ir_capture[$],dr_capture[$],output int unsigned status);
  longint unsigned ir_total,dr_total,ir_active,dr_active;
  int pos,src;
  bit serial[$];
  logic outgoing[$];
  status=1; ir_capture.delete(); dr_capture.delete();
  if(!ir_widths.size() || ir_widths.size()!=dr_widths.size() || !scans ||
     scans>32'h7fffffff) return;
  if(keep_ir && (force_reset || !tap_ready || instructions.size() ||
                 ir_stops.size() || ir_holds.size())) return;
  ir_total=0; dr_total=0; ir_active=0; dr_active=0;
  foreach(ir_widths[i]) begin
    if(ir_widths[i]<2) return;
    ir_total+=ir_widths[i]; dr_total+=dr_widths[i]?dr_widths[i]:1;
    if(dr_widths[i]) begin ir_active+=ir_widths[i]; dr_active+=dr_widths[i]; end
  end
  if(ir_total>32'h7fffffff || dr_total>32'h7fffffff ||
     (!keep_ir && ir_active!=instructions.size()) || dr_active*scans!=payload.size() ||
     !valid_stops(ir_stops,ir_holds,ir_total) || !valid_stops(dr_stops,dr_holds,dr_total)) return;
  if(!keep_ir) begin
    src=0;
    foreach(ir_widths[i]) begin
      bit all_ones;
      all_ones=1;
      for(int j=0;j<ir_widths[i];j++) begin
        bit v;
        v=1;
        if(dr_widths[i]) begin v=instructions[src]; src++; end
        serial.push_back(v); all_ones&=v;
      end
      if(all_ones && dr_widths[i]>1) return;
    end
    if(force_reset || !tap_ready) begin repeat(5) pulse(1,0); pulse(0,0); end
    shift_sections(1,serial,ir_stops,ir_holds,final_pause,idle_cycles,outgoing);
    pos=0;
    foreach(ir_widths[i]) begin
      if(dr_widths[i]) for(int j=0;j<ir_widths[i];j++) ir_capture.push_back(outgoing[pos+j]);
      pos+=ir_widths[i];
    end
  end
  src=0;
  repeat(scans) begin
    serial.delete();
    foreach(dr_widths[i]) begin
      if(!dr_widths[i]) serial.push_back(0);
      else repeat(dr_widths[i]) begin serial.push_back(payload[src]); src++; end
    end
    shift_sections(0,serial,dr_stops,dr_holds,final_pause,idle_cycles,outgoing);
    pos=0;
    foreach(dr_widths[i]) begin
      for(int j=0;j<dr_widths[i];j++) dr_capture.push_back(outgoing[pos+j]);
      pos+=dr_widths[i]?dr_widths[i]:1;
    end
  end
  status=0;
endtask
