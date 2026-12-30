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
  longint unsigned ir_total,dr_total,ir_active,dr_active;
  int pos,src;
  logic [31:0] bits_in[$],bits_out[$],empty[$];
  status=1; ir_capture.delete(); dr_capture.delete();
  if(!ir_widths.size() || ir_widths.size()!=dr_widths.size()) return;
  ir_total=0; dr_total=0; ir_active=0; dr_active=0;
  foreach(ir_widths[i]) begin
    if(ir_widths[i]<2) return;
    ir_total+=ir_widths[i]; dr_total+=dr_widths[i]?dr_widths[i]:1;
    if(dr_widths[i]) begin ir_active+=ir_widths[i]; dr_active+=dr_widths[i]; end
  end
  if(ir_total>32'h7fffffff || dr_total>32'h7fffffff ||
     ir_active!=instructions.size() || dr_active!=payload.size()) return;
  pos=0; src=0;
  foreach(ir_widths[i]) begin
    bit all_ones;
    all_ones=1;
    for(int j=0;j<ir_widths[i];j++) begin
      bit v;
      v=1;
      if(dr_widths[i]) begin v=instructions[src]; src++; end
      if(pos%32==0) bits_in.push_back(0);
      bits_in[pos/32][pos%32]=v; pos++; all_ones&=v;
    end
    if(all_ones && dr_widths[i]>1) return;
  end
  transfer_block(1,pos,0,pause_cycles,idle_cycles,force_reset,bits_in,empty,bits_out,status);
  if(status) return;
  pos=0;
  foreach(ir_widths[i]) begin
    if(dr_widths[i]) for(int j=0;j<ir_widths[i];j++)
      ir_capture.push_back(bits_out[(pos+j)/32][(pos+j)%32]);
    pos+=ir_widths[i];
  end
  bits_in.delete(); pos=0; src=0;
  foreach(dr_widths[i]) begin
    for(int j=0;j<(dr_widths[i]?dr_widths[i]:1);j++) begin
      if(pos%32==0) bits_in.push_back(0);
      if(dr_widths[i]) begin bits_in[pos/32][pos%32]=payload[src]; src++; end
      pos++;
    end
  end
  transfer_block(0,pos,0,pause_cycles,idle_cycles,0,bits_in,empty,bits_out,status);
  if(status) return;
  pos=0;
  foreach(dr_widths[i]) begin
    for(int j=0;j<dr_widths[i];j++)
      dr_capture.push_back(bits_out[(pos+j)/32][(pos+j)%32]);
    pos+=dr_widths[i]?dr_widths[i]:1;
  end
endtask
