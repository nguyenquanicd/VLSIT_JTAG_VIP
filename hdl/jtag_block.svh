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


// Measure shift latency with a run of zeroes followed by ones. The
// trailing ones also select BYPASS on Update-IR for an in-range chain.
task automatic measure_path(input bit ir_scan,input int unsigned bound,
    output logic initial_bits[$],output int unsigned length,status);
  initial_bits.delete(); length=0; status=0; tap_ready=0;
  pulse(1,0); if(ir_scan) pulse(1,0);
  pulse(0,0); pulse(0,0);
  repeat(bound) begin
    pulse(0,0);
    initial_bits.push_back(captured);
  end
  for(int i=0;i<=bound;i++) begin
    pulse(i==bound,1);
    if($isunknown(captured)) status=2;
    else if(!i && captured && !status) status=3;
    else if(captured && !length) length=i;
    else if(!captured && length && !status) status=3;
  end
  pulse(1,0); pulse(0,0); tap_ready=1;
  if(!length && !status) status=3;
  if(!status) while(initial_bits.size()>length) void'(initial_bits.pop_back());
endtask

// Adjacent known widths fix the relative positions of Capture-IR
// signatures. Unknown widths separate the groups by at least two bits.
// Place groups greedily from each end. Equal extrema imply uniqueness.
function automatic bit place_ir_groups(input logic bits_in[$],
    input int unsigned hints[$],input bit backwards,output int unsigned starts[$]);
  int first,last,limit,lo,hi;
  longint span,candidate,offset;
  starts.delete();
  repeat(hints.size()) starts.push_back(0);
  first=0; last=hints.size()-1; limit=backwards?bits_in.size():0;
  while(first>=0 && last<hints.size()) begin
    bit found;
    if(backwards) begin
      first=last;
      while(first>0 && hints[first-1]) first--;
    end else begin
      last=first;
      while(last+1<hints.size() && hints[last]) last++;
    end
    span=0;
    for(int k=first;k<=last;k++) span+=hints[k]?hints[k]:2;
    if(span>bits_in.size()) return 0;
    lo=backwards?0:limit;
    hi=(backwards?limit:bits_in.size())-span;
    if(!first) hi=0;
    if(last+1==hints.size() && hints[last]) lo=bits_in.size()-span;
    if(lo>hi || lo<0 || hi+span>bits_in.size() ||
       (backwards && hi+span>limit) || (!backwards && lo<limit)) return 0;
    found=0;
    for(candidate=backwards?hi:lo; candidate>=lo && candidate<=hi;
        candidate+=backwards?-1:1) begin
      offset=candidate; found=1;
      for(int k=first;k<=last;k++) begin
        // Unknown bits are possible boundaries, never proof of a match.
        if(bits_in[offset]===0 || bits_in[offset+1]===1) begin found=0; break; end
        starts[k]=offset;
        offset+=hints[k]?hints[k]:2;
      end
      if(found) break;
    end
    if(!found) return 0;
    if(backwards) begin limit=candidate; last=first-1; if(last<0) break; end
    else begin limit=candidate+span; first=last+1; if(first>=hints.size()) break; end
  end
  return 1;
endfunction

// Width hints use the same TDO-first order as scan_chain. A missing
// hint vector requests inference from Capture-IR boundaries.
task automatic inventory_chain(input int unsigned max_devices,max_ir_bits,
    input int unsigned expected_widths[$],
    output logic reset_capture[$],ir_capture[$],bypass_capture[$],
    output logic [31:0] devices[$],output int unsigned widths[$],
    output int unsigned reset_length,ir_length,bypass_length,status);
  longint unsigned total;
  int pos;
  logic [31:0] part;
  status=1;
  reset_length=0; ir_length=0; bypass_length=0;
  reset_capture.delete(); ir_capture.delete(); bypass_capture.delete();
  devices.delete(); widths.delete();
  if(!max_devices || max_devices>32'h03ffffff || max_ir_bits<2 ||
     max_ir_bits>=32'h7fffffff || expected_widths.size()>max_devices) return;
  total=0;
  foreach(expected_widths[i]) begin
    if(expected_widths[i]==1) return;
    total+=expected_widths[i]?expected_widths[i]:2;
  end
  if(total>max_ir_bits) return;
  tap_ready=0;
  repeat(5) pulse(1,0); pulse(0,0);
  measure_path(0,32*max_devices,reset_capture,reset_length,status);
  if(status) return;
  pos=0;
  while(pos<reset_length) begin
    if(devices.size()>=max_devices) begin status=3; return; end
    if($isunknown(reset_capture[pos])) begin status=2; return; end
    if(!reset_capture[pos]) begin devices.push_back(0); pos++; end
    else begin
      if(reset_length-pos<32) begin status=4; return; end
      for(int j=0;j<32;j++) begin part[j]=reset_capture[pos]; pos++; end
      if($isunknown(part)) begin status=2; return; end
      if(part=='1) begin status=4; return; end
      devices.push_back(part);
    end
  end
  measure_path(1,max_ir_bits,ir_capture,ir_length,status);
  if(!status) measure_path(0,max_devices,bypass_capture,bypass_length,status);
  // Restore reset-selected instructions, including on measurement errors.
  repeat(5) pulse(1,0); pulse(0,0); tap_ready=1;
  if(status) return;
  if(bypass_length!=devices.size()) begin status=5; return; end
  foreach(bypass_capture[i]) begin
    if($isunknown(bypass_capture[i])) begin status=2; return; end
    if(bypass_capture[i]) begin status=5; return; end
  end
  if(expected_widths.size() && expected_widths.size()!=devices.size()) begin
    status=6; return;
  end
  begin
    int unsigned hints[$],earliest[$],latest[$];
    hints=expected_widths;
    if(!hints.size()) repeat(devices.size()) hints.push_back(0);
    if(!place_ir_groups(ir_capture,hints,0,earliest) ||
       !place_ir_groups(ir_capture,hints,1,latest)) begin status=6; return; end
    if(earliest!=latest) begin status=7; return; end
    foreach(earliest[i]) begin
      pos=earliest[i];
      if($isunknown({ir_capture[pos],ir_capture[pos+1]})) begin status=2; return; end
    end
    foreach(earliest[i])
      widths.push_back((i+1==devices.size()?ir_length:earliest[i+1])-earliest[i]);
  end
endtask
