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
