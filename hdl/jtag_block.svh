// SPDX-License-Identifier: Apache-2.0

// Counts outside the clock budget distinguish TRST, parallel I/O and SCK.
task automatic replay_svf_plan_full(input string path,input int unsigned max_tck,
    output int unsigned executed,mismatches,first_mismatch_tck,
    output int unsigned pio_vectors,output longint unsigned pio_mismatches,
    output int unsigned first_mismatch_vector,sck_pulses,status);
  localparam int unsigned PIO_RECORD=32'hffffffff;
  localparam int unsigned SCK_RECORD=32'hfffffffe;
  typedef struct packed {
    int unsigned cycles;
    bit [31:0] drive,high,detection,unknown_bits;
  } record_t;
  record_t records[$];
  int file_handle,fields;
  int unsigned trst_records,pio_records;
  string signature;
  longint unsigned cycles,drive,high,expected,total,sck_dwell_periods;
  bit invalid,completed,has_sck_records,has_pio_records,has_trst_records,trst_asserted;
  executed=0; mismatches=0; first_mismatch_tck=0; status=1;
  pio_vectors=0; pio_mismatches=0; first_mismatch_vector=0;
  sck_pulses=0;
  if(!max_tck || max_tck>32'h7fffffff) return;
  file_handle=$fopen(path,"r");
  if(!file_handle) return;
  invalid=$fscanf(file_handle,"%s",signature)!=1;
  has_sck_records=signature=="JTAG_CLOCK_PLAN_4";
  has_pio_records=has_sck_records || signature=="JTAG_CLOCK_PLAN_3";
  has_trst_records=has_pio_records || signature=="JTAG_CLOCK_PLAN_2";
  invalid|=!has_trst_records && signature!="JTAG_CLOCK_PLAN_1";
  total=0;
  sck_dwell_periods=0;
  trst_records=0;
  pio_records=0;
  trst_asserted=0;
  while(!invalid && !$feof(file_handle)) begin
    fields=$fscanf(file_handle,"%d %d %d %d",cycles,drive,high,expected);
    if(fields==-1 && $feof(file_handle)) break;
    if(fields!=4 || $isunknown({cycles,drive,high,expected})) begin
      invalid=1;
      break;
    end
    if(cycles==SCK_RECORD) begin
      if(!has_sck_records || !drive || !high || expected ||
         drive>max_tck || high>max_tck || drive*high>max_tck-sck_dwell_periods) begin
        invalid=1;
        break;
      end
      sck_dwell_periods+=drive*high;
    end else if(cycles==PIO_RECORD) begin
      if(!has_pio_records || drive[63:32]!=0 || high[63:32]!=0 ||
         (drive[31:0] & expected[31:0])!=0 ||
         (expected[63:32] & ~expected[31:0])!=0 ||
         (high[31:0] & ~(drive[31:0] | expected[31:0]))!=0 ||
         (high[31:0] & expected[63:32])!=0 || pio_records>=max_tck) begin
        invalid=1;
        break;
      end
      pio_records++;
    end else if(cycles==0) begin
      if(!has_trst_records || drive>2 || high || expected ||
         trst_records>=max_tck) begin
        invalid=1;
        break;
      end
      trst_records++;
      trst_asserted=drive==0;
    end else begin
      if(cycles>max_tck-total || drive>1 || high>1 || expected>2 ||
         (trst_asserted && (drive!=1 || high!=0 || expected!=2))) begin
        invalid=1;
        break;
      end
      total+=cycles;
    end
    records.push_back('{cycles[31:0],drive[31:0],high[31:0],expected[31:0],expected[63:32]});
  end
  $fclose(file_handle);
  if(invalid || !records.size()) return;
  if(rst_n!==1'b1) begin status=4; return; end

  tap_ready=0;
  completed=0;
  fork
    begin
      fork
        begin
          foreach(records[i]) begin
            if(records[i].cycles==SCK_RECORD) begin
              tick();
              repeat(records[i].drive) begin
                repeat(records[i].high) tick();
                svf_sck=1;
                repeat(records[i].high) tick();
                svf_sck=0;
                sck_pulses++;
              end
              continue;
            end
            if(records[i].cycles==PIO_RECORD) begin
              tick();
              svf_pio_enable=records[i].drive;
              svf_pio_high=records[i].high;
              sample_edge();
              pio_vectors++;
              for(int pin=0;pin<32;pin++) begin
                logic required_level;
                required_level=records[i].unknown_bits[pin]?1'bx:records[i].high[pin];
                if(records[i].detection[pin] && svf_pins[pin]!==required_level) begin
                  pio_mismatches++;
                  if(!first_mismatch_vector) first_mismatch_vector=pio_vectors;
                end
              end
              continue;
            end
            if(records[i].cycles==0) begin
              tick();
              case(records[i].drive)
                0: trst_drive=1'b0;
                1: trst_drive=1'b1;
                2: trst_drive=1'bz;
              endcase
              continue;
            end
            repeat(records[i].cycles) begin
              pulse(records[i].drive[0],records[i].high[0]);
              executed++;
              if(records[i].detection!=2 && captured!==records[i].detection[0]) begin
                mismatches++;
                if(!first_mismatch_tck) first_mismatch_tck=executed;
              end
            end
          end
          completed=1;
        end
        wait(rst_n!==1'b1);
      join_any
      disable fork;
    end
  join
  if(!completed || rst_n!==1'b1) begin
    idle();
    status=4;
  end else status=mismatches?2:pio_mismatches?3:0;
endtask

task automatic replay_svf_plan_with_pio(input string path,input int unsigned max_tck,
    output int unsigned executed,mismatches,first_mismatch_tck,
    output int unsigned pio_vectors,output longint unsigned pio_mismatches,
    output int unsigned first_mismatch_vector,status);
  int unsigned sck_pulses;
  replay_svf_plan_full(path,max_tck,executed,mismatches,first_mismatch_tck,
                       pio_vectors,pio_mismatches,first_mismatch_vector,sck_pulses,status);
endtask

task automatic replay_svf_plan(input string path,input int unsigned max_tck,
    output int unsigned executed,mismatches,first_mismatch_tck,output int unsigned status);
  int unsigned pio_vectors,first_mismatch_vector;
  longint unsigned pio_mismatches;
  replay_svf_plan_with_pio(path,max_tck,executed,mismatches,first_mismatch_tck,
                           pio_vectors,pio_mismatches,first_mismatch_vector,status);
endtask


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
  tick(); trst_drive=0; tap_ready=0; repeat(cycles) tick(); trst_drive=1; tick();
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
    if($isunknown({offsets[i],holds[i]}) || !offsets[i] || offsets[i]>=length || !holds[i]) return 0;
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
    output logic ir_capture[$],dr_capture[$],output int unsigned status,
    input int unsigned scan_idle_cycles[$]={});
  longint unsigned ir_total,dr_total,ir_active,dr_active;
  int pos,src;
  bit serial[$];
  logic outgoing[$];
  status=1; ir_capture.delete(); dr_capture.delete();
  if(!ir_widths.size() || ir_widths.size()!=dr_widths.size() || !scans ||
     scans>32'h7fffffff || (scan_idle_cycles.size() && scan_idle_cycles.size()!=scans)) return;
  if($isunknown(idle_cycles)) return;
  foreach(scan_idle_cycles[i]) if($isunknown(scan_idle_cycles[i])) return;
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
  for(int f=0;f<scans;f++) begin
    int unsigned dwell;
    dwell=scan_idle_cycles.size()?scan_idle_cycles[f]:idle_cycles;
    serial.delete();
    foreach(dr_widths[i]) begin
      if(!dr_widths[i]) serial.push_back(0);
      else repeat(dr_widths[i]) begin serial.push_back(payload[src]); src++; end
    end
    shift_sections(0,serial,dr_stops,dr_holds,final_pause,dwell,outgoing);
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


// Offline resolution of a complete TDO-first capture. Each catalog row
// supplies one possible IR width and a serial pattern with X wildcards.
task automatic resolve_ir_profiles(input logic [31:0] devices[$],input logic ir_capture[$],
    input int unsigned hints[$],input logic [31:0] id_value[$],id_mask[$],
    input int unsigned lengths[$],input logic patterns[$],
    output int unsigned widths[$],candidate_taps[$],candidate_rows[$],status);
  typedef struct {int pos,row_id; bit certain;} edge_t;
  typedef edge_t edge_list_t[$];
  edge_list_t paths[];
  bit reach[int],prior[int],rows_here[int];
  int base[],n,span,solutions[];
  bit ambiguous,uncertain;
  longint unsigned total;
  status=1;
  widths.delete(); candidate_taps.delete(); candidate_rows.delete();
  n=devices.size(); span=ir_capture.size();
  if(!n || n>span/2 || !lengths.size() || id_value.size()!=lengths.size() ||
     id_mask.size()!=lengths.size() || (hints.size() && hints.size()!=n)) return;
  foreach(hints[i]) if(hints[i]==1) return;
  foreach(devices[i]) begin
    if($isunknown(devices[i])) begin status=2; return; end
    if((devices[i]!=0 && !devices[i][0]) || devices[i]=='1) return;
  end
  total=0;
  base=new[lengths.size()];
  foreach(lengths[r]) begin
    if(lengths[r]<2 || $isunknown({id_value[r],id_mask[r]}) ||
       !id_mask[r][0] || (!id_value[r][0] && id_value[r]!=0)) return;
    base[r]=total;
    total+=lengths[r];
    if(total>patterns.size()) return;
    if(patterns[base[r]]!==1 || patterns[base[r]+1]!==0) return;
  end
  if(total!=patterns.size()) return;
  foreach(patterns[k]) if(patterns[k]===1'bz) return;

  // Keep only edges reachable from the start. Unknown samples may
  // sustain an alternative but cannot establish a required signature.
  paths=new[n]; solutions=new[n];
  reach[0]=1;
  foreach(devices[i]) begin
    prior=reach; reach.delete();
    foreach(prior[pos]) begin
      foreach(lengths[r]) begin
        edge_t e;
        bit matches_row;
        if(hints.size() && hints[i] && hints[i]!=lengths[r]) continue;
        if(((devices[i]^id_value[r])&id_mask[r])!=0) continue;
        if(lengths[r]>span-pos-2*(n-i-1)) continue;
        e.pos=pos; e.row_id=r; e.certain=1; matches_row=1;
        for(int k=0;k<lengths[r];k++) begin
          if(patterns[base[r]+k]===1'bx) continue;
          if($isunknown(ir_capture[pos+k])) e.certain=0;
          else if(ir_capture[pos+k]!==patterns[base[r]+k]) begin
            matches_row=0; break;
          end
        end
        if(!matches_row) continue;
        paths[i].push_back(e);
        reach[pos+lengths[r]]=1;
      end
    end
    if(!reach.num()) begin status=6; return; end
  end
  if(!reach.exists(span)) begin status=6; return; end

  // Walk back from the exact measured end. Equivalent catalog aliases
  // describe one layout even when several rows match the same TAP.
  reach.delete(); reach[span]=1;
  ambiguous=0; uncertain=0;
  for(int i=n-1;i>=0;i--) begin
    bit definite;
    definite=0; solutions[i]=0;
    prior=reach; reach.delete(); rows_here.delete();
    for(int j=0;j<paths[i].size();j++) begin
      edge_t e;
      int w;
      e=paths[i][j]; w=lengths[e.row_id];
      if(!prior.exists(e.pos+w)) continue;
      reach[e.pos]=1; rows_here[e.row_id]=1;
      if(solutions[i] && solutions[i]!=w) ambiguous=1;
      solutions[i]=w;
      definite|=e.certain;
    end
    if(!definite) uncertain=1;
    foreach(rows_here[r]) begin
      candidate_taps.push_back(i);
      candidate_rows.push_back(r);
    end
  end
  if(ambiguous) begin status=7; return; end
  if(uncertain) begin status=2; return; end
  foreach(solutions[i]) widths.push_back(solutions[i]);
  status=0;
endtask

// TDO-first compact boundary banks. Preload vector zero under SAMPLE,
// then capture vector i while loading i+1. A parked TAP retains its preload
// and contributes one bypass bit during every active data scan.
task automatic boundary_vectors(input int unsigned ir_widths[$],pad_counts[$],
    input bit parked[$],sample_ir[$],active_ir[$],drive[$],enables[$],
    input int unsigned settle[$],input int unsigned final_pause,
    input bit force_reset,release_chain,
    output logic functional_pads[$],functional_oe[$],sensed[$],observed_oe[$],
    output int unsigned completed,status,
    input int unsigned cell_widths[$]={},value_cells[$]={},enable_cells[$]={},
    input bit fill_cells[$]={},
    input int unsigned ir_stops[$]={},ir_holds[$]={},
    input int unsigned preload_stops[$]={},preload_holds[$]={},
    input int unsigned active_stops[$]={},active_holds[$]={},
    input int unsigned vector_pause_counts[$]={},observe_cells[$]={},
    input bit enable_active_low[$]={});
  int unsigned aux_widths[$];
  bit aux_ir[$],aux_drive[$];
  logic aux_captured[$];
  boundary_vectors_aux(ir_widths,pad_counts,parked,sample_ir,active_ir,drive,enables,settle,
                       final_pause,force_reset,release_chain,functional_pads,functional_oe,sensed,
                       observed_oe,completed,status,cell_widths,value_cells,enable_cells,fill_cells,
                       ir_stops,ir_holds,preload_stops,preload_holds,active_stops,active_holds,
                       vector_pause_counts,observe_cells,enable_active_low,aux_widths,aux_ir,
                       aux_drive,aux_captured);
endtask

task automatic boundary_vectors_aux(input int unsigned ir_widths[$],pad_counts[$],
    input bit parked[$],sample_ir[$],active_ir[$],drive[$],enables[$],
    input int unsigned settle[$],input int unsigned final_pause,
    input bit force_reset,release_chain,
    output logic functional_pads[$],functional_oe[$],sensed[$],observed_oe[$],
    output int unsigned completed,status,
    input int unsigned cell_widths[$],value_cells[$],enable_cells[$],
    input bit fill_cells[$],
    input int unsigned ir_stops[$],ir_holds[$],
    input int unsigned preload_stops[$],preload_holds[$],
    input int unsigned active_stops[$],active_holds[$],
    input int unsigned vector_pause_counts[$],observe_cells[$],
    input bit enable_active_low[$],
    input int unsigned aux_widths[$],input bit aux_ir[$],aux_drive[$],
    output logic aux_captured[$]);
  localparam int unsigned NO_CELL=32'hffff_ffff;
  typedef struct { int unsigned stops[$],holds[$]; } pause_plan_t;
  pause_plan_t vector_pauses[];
  longint unsigned total_ir,selected_ir,total_pads,physical_dr,active_dr,aux_bits,aux_ir_bits;
  int unsigned cursor,base,n,cell_base,aux_cursor;
  int unsigned widths[$],active_widths[$],values[$],controls[$],observations[$],shared_with[$];
  bit active_low[$];
  bit mapped;
  bit preload[$],active[$],serial[$];
  logic captured_bits[$];
  status=1; completed=0;
  functional_pads.delete(); functional_oe.delete();
  sensed.delete(); observed_oe.delete(); aux_captured.delete();
  if(!ir_widths.size() || !settle.size() || ir_widths.size()!=pad_counts.size() ||
     parked.size()!=pad_counts.size() || (aux_widths.size() && aux_widths.size()!=pad_counts.size())) return;
  mapped=cell_widths.size()!=0;
  if(mapped ? cell_widths.size()!=pad_counts.size() :
              (value_cells.size() || enable_cells.size() || fill_cells.size() ||
               observe_cells.size() || enable_active_low.size())) return;
  total_ir=0; selected_ir=0; total_pads=0; physical_dr=0; active_dr=0; aux_bits=0; aux_ir_bits=0;
  foreach(ir_widths[i]) begin
    int unsigned width,aux_width;
    if($isunknown({ir_widths[i],pad_counts[i]}) || ir_widths[i]<2 ||
       pad_counts[i]>32'h3fffffff || (!pad_counts[i] && parked[i])) return;
    width=mapped?cell_widths[i]:(pad_counts[i]?2*pad_counts[i]:1);
    if($isunknown(width) || !width || (!pad_counts[i] && width!=1)) return;
    widths.push_back(width);
    total_ir+=ir_widths[i];
    if(pad_counts[i]) selected_ir+=ir_widths[i];
    total_pads+=pad_counts[i];
    physical_dr+=width;
    aux_width=aux_widths.size()?aux_widths[i]:0;
    if($isunknown(aux_width) || (aux_width && pad_counts[i])) return;
    if(aux_width) begin aux_bits+=aux_width; aux_ir_bits+=ir_widths[i]; end
    active_widths.push_back(aux_width?aux_width:(parked[i]?1:width));
    active_dr+=active_widths[i];
  end
  if(!total_pads || total_ir>32'h7fffffff || physical_dr>32'h7fffffff ||
     active_dr>32'h7fffffff || aux_ir_bits!=aux_ir.size() ||
     aux_bits*settle.size()>32'h7fffffff || (aux_drive.size() && aux_drive.size()!=aux_bits*settle.size()) ||
     selected_ir!=sample_ir.size() || selected_ir!=active_ir.size() ||
     total_pads*settle.size()!=drive.size() || drive.size()!=enables.size()) return;
  if(!valid_stops(ir_stops,ir_holds,total_ir) ||
     !valid_stops(preload_stops,preload_holds,physical_dr)) return;
  if(vector_pause_counts.size()) begin
    int unsigned first;
    if(vector_pause_counts.size()!=settle.size() || active_stops.size()!=active_holds.size()) return;
    vector_pauses=new[settle.size()];
    first=0;
    foreach(vector_pause_counts[f]) begin
      int unsigned count;
      count=vector_pause_counts[f];
      if($isunknown(count) || count>active_stops.size()-first) return;
      if(count) begin
        vector_pauses[f].stops=active_stops[first:first+count-1];
        vector_pauses[f].holds=active_holds[first:first+count-1];
        if(!valid_stops(vector_pauses[f].stops,vector_pauses[f].holds,active_dr)) return;
      end
      first+=count;
    end
    if(first!=active_stops.size()) return;
  end else if(!valid_stops(active_stops,active_holds,active_dr)) return;
  if(mapped && (value_cells.size()!=total_pads || enable_cells.size()!=total_pads ||
     (fill_cells.size() && fill_cells.size()!=physical_dr) ||
     (observe_cells.size() && observe_cells.size()!=total_pads) ||
     (enable_active_low.size() && enable_active_low.size()!=total_pads))) return;
  base=0;
  foreach(pad_counts[i]) begin
    bit drives[int unsigned],observed[int unsigned];
    int unsigned control_owner[int unsigned];
    for(int j=0;j<pad_counts[i];j++) begin
      int unsigned v,e,sense_cell,anchor;
      anchor=NO_CELL;
      v=mapped?value_cells[base+j]:j;
      e=mapped?enable_cells[base+j]:j+pad_counts[i];
      sense_cell=observe_cells.size()?observe_cells[base+j]:v;
      if($isunknown({v,e,sense_cell}) ||
         (v==NO_CELL && (e!=NO_CELL || sense_cell==NO_CELL))) return;
      if(v!=NO_CELL) begin
        if(v>=widths[i] || drives.exists(v) || control_owner.exists(v)) return;
        drives[v]=1;
      end
      if(e!=NO_CELL) begin
        if(e>=widths[i] || drives.exists(e)) return;
        if(control_owner.exists(e)) anchor=control_owner[e];
        else control_owner[e]=base+j;
      end else if(enable_active_low.size() && enable_active_low[base+j]) return;
      if(sense_cell!=NO_CELL) begin
        if(sense_cell>=widths[i] || observed.exists(sense_cell)) return;
        observed[sense_cell]=1;
      end
      values.push_back(v); controls.push_back(e); observations.push_back(sense_cell);
      shared_with.push_back(anchor);
      active_low.push_back(enable_active_low.size()?enable_active_low[base+j]:0);
    end
    base+=pad_counts[i];
  end
  // Preflight every instruction and invariant before changing the TAP state.
  foreach(values[i]) if(controls[i]==NO_CELL) begin
    for(int f=0;f<settle.size();f++) begin
      int unsigned at;
      at=f*total_pads+i;
      if(enables[at]!=(values[i]!=NO_CELL) || (values[i]==NO_CELL && drive[at])) return;
    end
  end
  foreach(shared_with[i]) if(shared_with[i]!=NO_CELL) begin
    int unsigned anchor;
    anchor=shared_with[i];
    for(int f=0;f<settle.size();f++) begin
      int unsigned offset;
      offset=f*total_pads;
      if((enables[offset+i] ^ active_low[i]) !=
         (enables[offset+anchor] ^ active_low[anchor])) return;
    end
  end
  cursor=0; base=0; aux_cursor=0;
  foreach(ir_widths[i]) begin
    bit sample_bypass,active_bypass;
    sample_bypass=1; active_bypass=1;
    for(int j=0;j<ir_widths[i];j++) begin
      if(!pad_counts[i]) begin
        preload.push_back(1);
        if(aux_widths.size() && aux_widths[i]) begin
          active_bypass&=aux_ir[aux_cursor];
          active.push_back(aux_ir[aux_cursor++]);
        end else active.push_back(1);
      end
      else begin
        preload.push_back(sample_ir[cursor]); active.push_back(active_ir[cursor]);
        sample_bypass&=sample_ir[cursor]; active_bypass&=active_ir[cursor];
        cursor++;
      end
    end
    if(pad_counts[i] && (sample_bypass || active_bypass)) return;
    if(aux_widths.size() && aux_widths[i]>1 && active_bypass) return;
    if(parked[i]) for(int f=1;f<settle.size();f++) begin
      for(int j=0;j<pad_counts[i];j++) begin
        int unsigned at;
        at=f*total_pads+base+j;
        if(drive[at]!=drive[base+j] || enables[at]!=enables[base+j]) return;
      end
    end
    base+=pad_counts[i];
  end
  if(force_reset || !tap_ready) begin repeat(5) pulse(1,0); pulse(0,0); end
  shift_sections(1,preload,ir_stops,ir_holds,final_pause,0,captured_bits);
  base=0; cell_base=0;
  foreach(pad_counts[i]) begin
    int start;
    start=serial.size();
    for(int j=0;j<widths[i];j++)
      serial.push_back(pad_counts[i] && fill_cells.size()?fill_cells[cell_base+j]:0);
    for(int j=0;j<pad_counts[i];j++) begin
      if(values[base+j]!=NO_CELL) serial[start+values[base+j]]=drive[base+j];
      if(controls[base+j]!=NO_CELL)
        serial[start+controls[base+j]]=enables[base+j] ^ active_low[base+j];
    end
    base+=pad_counts[i]; cell_base+=widths[i];
  end
  shift_sections(0,serial,preload_stops,preload_holds,final_pause,0,captured_bits);
  cursor=0; base=0;
  foreach(pad_counts[i]) begin
    for(int j=0;j<pad_counts[i];j++) begin
      functional_pads.push_back(observations[base+j]==NO_CELL ?
                                1'bx : captured_bits[cursor+observations[base+j]]);
      functional_oe.push_back(controls[base+j]==NO_CELL ? values[base+j]!=NO_CELL :
                              captured_bits[cursor+controls[base+j]] ^ active_low[base+j]);
    end
    cursor+=widths[i]; base+=pad_counts[i];
  end
  shift_sections(1,active,ir_stops,ir_holds,final_pause,0,captured_bits);
  foreach(settle[f]) begin
    repeat(settle[f]) pulse(0,0);
    // Re-load the last vector on its own capture so the pins never shift
    // to an unintended output value before optional BYPASS release.
    base=(f+1<settle.size()?f+1:f)*total_pads;
    serial.delete();
    n=0; cell_base=0; aux_cursor=f*aux_bits;
    foreach(pad_counts[i]) begin
      if(aux_widths.size() && aux_widths[i]) begin
        for(int j=0;j<active_widths[i];j++) begin
          serial.push_back(aux_drive.size()?aux_drive[aux_cursor]:0);
          aux_cursor++;
        end
      end else if(!pad_counts[i] || parked[i]) serial.push_back(0);
      else begin
        int start;
        start=serial.size();
        for(int j=0;j<widths[i];j++)
          serial.push_back(fill_cells.size()?fill_cells[cell_base+j]:0);
        for(int j=0;j<pad_counts[i];j++) begin
          if(values[n+j]!=NO_CELL) serial[start+values[n+j]]=drive[base+n+j];
          if(controls[n+j]!=NO_CELL)
            serial[start+controls[n+j]]=enables[base+n+j] ^ active_low[n+j];
        end
      end
      n+=pad_counts[i]; cell_base+=widths[i];
    end
    if(vector_pauses.size())
      shift_sections(0,serial,vector_pauses[f].stops,vector_pauses[f].holds,
                     final_pause,0,captured_bits);
    else shift_sections(0,serial,active_stops,active_holds,final_pause,0,captured_bits);
    cursor=0; base=0;
    foreach(pad_counts[i]) begin
      if(aux_widths.size() && aux_widths[i]) begin
        for(int j=0;j<active_widths[i];j++) aux_captured.push_back(captured_bits[cursor+j]);
        cursor+=active_widths[i];
      end else if(!pad_counts[i] || parked[i]) cursor++;
      else begin
        for(int j=0;j<pad_counts[i];j++) begin
          sensed.push_back(observations[base+j]==NO_CELL ?
                           1'bx : captured_bits[cursor+observations[base+j]]);
          observed_oe.push_back(controls[base+j]==NO_CELL ? values[base+j]!=NO_CELL :
                                captured_bits[cursor+controls[base+j]] ^ active_low[base+j]);
        end
        cursor+=widths[i];
      end
      base+=pad_counts[i];
    end
    completed++;
  end
  if(release_chain) begin
    serial.delete();
    repeat(total_ir) serial.push_back(1);
    shift_sections(1,serial,ir_stops,ir_holds,final_pause,0,captured_bits);
  end
  status=0;
endtask
