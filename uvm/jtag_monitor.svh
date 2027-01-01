// SPDX-License-Identifier: Apache-2.0
// New object per observation. No dependency on the driver or sequence item.
class jtag_transfer extends uvm_sequence_item;
  time started,finished;
  bit aborted_by_reset,malformed;
  longint unsigned start_cycle;
  logic [31:0] words[$];
  bit instruction;
  int unsigned bits;
  logic [31:0] shifted_out[$];
  int unsigned pause_entries,pause_clocks,resume_count;
  longint unsigned idle_clocks,instruction_idle_clocks;
  bit idle_clocks_known;
  int unsigned pause_offsets[$],pause_lengths[$];
  string reason;
  int unsigned path_widths[$];
  longint unsigned path_bits;
  bit path_known;
  // A longer scan exposes the capture first and the final update last.
  function bit device_slice(input int unsigned index,input bit from_tdo,output logic value[$]);
    longint signed offset;
    value.delete();
    if(!path_known || aborted_by_reset || malformed || index>=path_widths.size() ||
       !bits || words.size()!=(bits-1)/32+1 ||
       shifted_out.size()!=words.size()) return 0;
    offset=from_tdo?0:longint'(bits)-longint'(path_bits);
    for(int i=0;i<index;i++) offset+=path_widths[i];
    if(offset<0 || offset+path_widths[index]>bits) return 0;
    for(int j=0;j<path_widths[index];j++) begin
      value.push_back(from_tdo?shifted_out[offset/32][offset%32]:words[offset/32][offset%32]);
      offset++;
    end
    return 1;
  endfunction
  // Call for a TAP whose currently selected instruction returns a 32-bit code.
  function bit captured_code32(input int unsigned tap_index,output logic [31:0] code);
    logic capture_bits[$];
    code='x;
    if(instruction || !device_slice(tap_index,1,capture_bits) || capture_bits.size()!=32)
      return 0;
    foreach(capture_bits[i]) code[i]=capture_bits[i];
    return 1;
  endfunction
  // Extract either direction of a physical scan using actual path lengths.
  function bit tap_slice(input int unsigned widths[$],input int unsigned tap_index,
                         input bit from_tdo,output logic value[$]);
    longint unsigned total,offset;
    value.delete(); total=0; offset=0;
    if(tap_index>=widths.size() || aborted_by_reset || malformed) return 0;
    foreach(widths[i]) begin
      if(!widths[i] || (instruction && widths[i]<2)) return 0;
      if(i==tap_index) offset=total;
      total+=widths[i];
    end
    if(total!=bits || !bits || words.size()!=(bits-1)/32+1 ||
       shifted_out.size()!=words.size()) return 0;
    for(int i=0;i<widths[tap_index];i++) begin
      if(from_tdo) value.push_back(shifted_out[offset/32][offset%32]);
      else value.push_back(words[offset/32][offset%32]);
      offset++;
    end
    return 1;
  endfunction
  `uvm_object_utils(jtag_transfer)
  virtual function void do_copy(uvm_object rhs);
    jtag_transfer source;
    if(!$cast(source,rhs) || source==null) begin
      `uvm_fatal("COPY","Unexpected transaction type")
      return;
    end
    super.do_copy(rhs);
    started=source.started;
    finished=source.finished;
    aborted_by_reset=source.aborted_by_reset;
    malformed=source.malformed;
    start_cycle=source.start_cycle;
    path_widths=source.path_widths; path_known=source.path_known; path_bits=source.path_bits;
    words=source.words;
    instruction=source.instruction;
    bits=source.bits;
    shifted_out=source.shifted_out;
    pause_offsets=source.pause_offsets; pause_lengths=source.pause_lengths;
    idle_clocks=source.idle_clocks;
    instruction_idle_clocks=source.instruction_idle_clocks;
    idle_clocks_known=source.idle_clocks_known;
    pause_entries=source.pause_entries;
    pause_clocks=source.pause_clocks;
    resume_count=source.resume_count;
    reason=source.reason;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    jtag_transfer other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(pause_offsets!=other.pause_offsets || pause_lengths!=other.pause_lengths) return 0;
    if(idle_clocks!=other.idle_clocks || instruction_idle_clocks!=other.instruction_idle_clocks ||
       idle_clocks_known!=other.idle_clocks_known) return 0;
    if(pause_entries!=other.pause_entries) return 0;
    if(pause_clocks!=other.pause_clocks) return 0;
    if(resume_count!=other.resume_count) return 0;
    if(path_widths!=other.path_widths || path_known!=other.path_known ||
       path_bits!=other.path_bits) return 0;
    if(words!==other.words) return 0;
    if(instruction!==other.instruction) return 0;
    if(bits!==other.bits) return 0;
    if(shifted_out!==other.shifted_out) return 0;
    return 1;
  endfunction
  virtual function string convert2string();
    string text; text="jtag_transfer";
    text={text,$sformatf(" started=%0h",started)};
    text={text,$sformatf(" finished=%0h",finished)};
    text={text,$sformatf(" aborted_by_reset=%0h",aborted_by_reset)};
    text={text,$sformatf(" malformed=%0h",malformed)};
    text={text,$sformatf(" start_cycle=%0h",start_cycle)};
    foreach(words[i]) text={text,$sformatf(" words[%0d]=%0h",i,words[i])};
    text={text,$sformatf(" instruction=%0h",instruction)};
    text={text,$sformatf(" bits=%0h",bits)};
    foreach(shifted_out[i]) text={text,$sformatf(" shifted_out[%0d]=%0h",i,shifted_out[i])};
    text={text," ",reason};
    text={text,$sformatf(" pause_entries=%0d offsets=%p holds=%p",
                         pause_entries,pause_offsets,pause_lengths)};
    text={text,$sformatf(" pause_clocks=%0d",pause_clocks)};
    text={text,$sformatf(" resume_count=%0d",resume_count)};
    if(idle_clocks_known)
      text={text,$sformatf(" idle_clocks=%0d instruction_idle_clocks=%0d",
                          idle_clocks,instruction_idle_clocks)};
    return text;
  endfunction
  virtual function void do_record(uvm_recorder recorder);
    super.do_record(recorder);
    recorder.record_field("started",started,$bits(started),UVM_HEX);
    recorder.record_field("finished",finished,$bits(finished),UVM_HEX);
    recorder.record_field("aborted_by_reset",aborted_by_reset,$bits(aborted_by_reset),UVM_HEX);
    recorder.record_field("malformed",malformed,$bits(malformed),UVM_HEX);
    recorder.record_field("start_cycle",start_cycle,$bits(start_cycle),UVM_HEX);
    foreach(words[i]) recorder.record_field($sformatf("words[%0d]",i),words[i],$bits(words[i]),UVM_HEX);
    recorder.record_field("instruction",instruction,$bits(instruction),UVM_HEX);
    recorder.record_field("bits",bits,$bits(bits),UVM_HEX);
    foreach(shifted_out[i]) recorder.record_field($sformatf("shifted_out[%0d]",i),shifted_out[i],$bits(shifted_out[i]),UVM_HEX);
    recorder.record_field("pause_entries",pause_entries,32,UVM_DEC);
    foreach(pause_offsets[i]) begin
      recorder.record_field($sformatf("pause_offsets[%0d]",i),pause_offsets[i],32,UVM_DEC);
      recorder.record_field($sformatf("pause_lengths[%0d]",i),pause_lengths[i],32,UVM_DEC);
    end
    recorder.record_field("pause_clocks",pause_clocks,32,UVM_DEC);
    recorder.record_field("resume_count",resume_count,32,UVM_DEC);
    recorder.record_field("idle_clocks_known",idle_clocks_known,1,UVM_BIN);
    recorder.record_field("idle_clocks",idle_clocks,64,UVM_DEC);
    recorder.record_field("instruction_idle_clocks",instruction_idle_clocks,64,UVM_DEC);
    recorder.record_string("reason",reason);
  endfunction
  function new(string name="jtag_transfer");
    super.new(name); started=$time;
  endfunction
endclass

class jtag_monitor extends uvm_monitor;
  `uvm_component_utils(jtag_monitor)
  jtag_cfg cfg;
  uvm_analysis_port #(jtag_sample) samples;
  typedef jtag_transfer transfer_t;
  uvm_analysis_port #(transfer_t) transfers,internal_ap;
  uvm_analysis_port #(int unsigned) outstanding_ap;
  bit in_reset=1;
  int unsigned outstanding;
  longint unsigned cycle_count;
  protected transfer_t active_items[$];
  protected uvm_phase current_phase;
  function transfer_t begin_transfer(string label);
    transfer_t item;
    item=transfer_t::type_id::create(label);
    item.start_cycle=cycle_count;
    if(!outstanding) current_phase.raise_objection(this,"receiving");
    active_items.push_back(item);
    outstanding=active_items.size(); outstanding_ap.write(outstanding);
    return item;
  endfunction
  virtual function void post_observe(transfer_t item);
  endfunction
  function void publish(transfer_t item);
    int index;
    index=-1;
    foreach(active_items[j]) if(active_items[j]==item) begin index=j; break; end
    if(index<0) return;
    active_items.delete(index);
    item.finished=$time; outstanding=active_items.size();
    if(item.aborted_by_reset) item.reason="reset";
    else if(item.malformed && !item.reason.len()) item.reason="framing";
    internal_ap.write(item);
    post_observe(item);
    if(cfg.trace_en) `uvm_info("OBSERVED",item.convert2string(),UVM_MEDIUM)
    if(cfg.en_monitor_ap) transfers.write(item);
    outstanding_ap.write(outstanding);
    if(!outstanding) current_phase.drop_objection(this,"received");
  endfunction
  function void terminate_partial(bit reset,string reason="framing");
    while(active_items.size()) begin
      transfer_t partial;
      partial=active_items[0]; partial.aborted_by_reset=reset; partial.malformed=!reset; partial.reason=reason;
      publish(partial);
    end
    flush_decoder();
  endfunction
  function new(string name,uvm_component parent);
    super.new(name,parent); transfers=new("transfers",this);
    internal_ap=new("internal_ap",this);
    outstanding_ap=new("outstanding_ap",this); samples=new("samples",this);
  endfunction
  task run_phase(uvm_phase phase);
    jtag_sample pkt;
    current_phase=phase;
    if(cfg.drain_time_ns) phase.phase_done.set_drain_time(this,cfg.drain_time_ns*1ns);
    flush_decoder();
    forever begin
      @(cfg.vif.mon);
      cycle_count++;
      if(cfg.vif.mon.rst_n!==1) begin
        if(!in_reset) terminate_partial(1);
        in_reset=1; continue;
      end
      in_reset=0;
      if(cfg.decode_limit && active_items.size() &&
         cycle_count-active_items[0].start_cycle>=cfg.decode_limit)
        terminate_partial(0,"timeout");
      pkt=jtag_sample::type_id::create("pkt");
      pkt.stamp=$time;
      pkt.trst_n=cfg.vif.mon.trst_n;
      pkt.tck=cfg.vif.mon.tck;
      pkt.tms=cfg.vif.mon.tms;
      pkt.tdi=cfg.vif.mon.tdi;
      pkt.tdo=cfg.vif.mon.tdo;
      decode_step(pkt);
      samples.write(pkt);
    end
  endtask

  int tap;
  bit last_tck;
  transfer_t scan;
  int next0[16]='{1,1,3,4,4,6,6,4,1,10,11,11,13,13,11,1};
  int next1[16]='{0,2,9,5,5,8,7,8,2,0,12,12,15,14,15,2};
  int unsigned selected_widths[$];
  int unsigned reset_ones;
  bit synchronized_tap;
  longint unsigned idle_since_update,idle_since_instruction;
  function void reset_paths(bit known);
    idle_since_update=0; idle_since_instruction=0;
    selected_widths.delete();
    foreach(cfg.chain[i]) selected_widths.push_back(known?cfg.chain[i].reset_width:0);
  endfunction
  function void snapshot_path();
    int unsigned width;
    scan.path_known=cfg.chain.size()!=0;
    foreach(cfg.chain[i]) begin
      width=scan.instruction?cfg.chain[i].ir_width:selected_widths[i];
      scan.path_widths.push_back(width); scan.path_bits+=width;
      if(!width) scan.path_known=0;
    end
    if(!scan.path_known) scan.path_bits=0;
  endfunction
  function void update_paths();
    longint signed start_bit;
    if(!scan.instruction || !scan.path_known || !synchronized_tap) return;
    start_bit=longint'(scan.bits)-longint'(scan.path_bits);
    foreach(cfg.chain[i]) begin
      logic [31:0] opcode[$];
      string key;
      int unsigned n;
      n=cfg.chain[i].ir_width;
      selected_widths[i]=0;
      if(start_bit>=0) begin
        repeat((n-1)/32+1) opcode.push_back(0);
        for(int j=0;j<n;j++)
          opcode[j/32][j%32]=scan.words[(start_bit+j)/32][(start_bit+j)%32];
        key=cfg.opcode_key(n,opcode);
        if(key.len()) begin
          if(cfg.chain[i].lengths.exists(key)) selected_widths[i]=cfg.chain[i].lengths[key];
          else selected_widths[i]=cfg.chain[i].fallback;
        end
      end
      start_bit+=n;
    end
  endfunction
  function void flush_decoder();
    tap=0; last_tck=0; scan=null; reset_ones=0; synchronized_tap=0; reset_paths(0);
  endfunction

  function void decode_step(jtag_sample p);

    bit rising,falling;
    rising=!last_tck && p.tck===1; falling=last_tck && p.tck===0; last_tck=p.tck;
    if(p.trst_n===0) begin
      terminate_partial(1); reset_paths(1); synchronized_tap=1;
      last_tck=p.tck===1;
      return;
    end
    if($isunknown({p.trst_n,p.tck})) begin terminate_partial(0); return; end
    if(falling && (tap inside {8,15}) && scan!=null) begin
      if(scan.instruction) idle_since_instruction=0;
      idle_since_update=0;
      update_paths(); publish(scan); scan=null;
    end
    if(!rising) return;
    if($isunknown(p.tms)) begin terminate_partial(0); return; end
    if(synchronized_tap && tap==1 && p.tms===0) begin
      idle_since_update++; idle_since_instruction++;
    end
    if(tap inside {3,10}) begin
      scan=begin_transfer("scan"); scan.instruction=tap==10; snapshot_path();
      if(!scan.instruction && synchronized_tap) begin
        scan.idle_clocks_known=1;
        scan.idle_clocks=idle_since_update;
        scan.instruction_idle_clocks=idle_since_instruction;
      end
    end
    if(scan!=null) begin
      if((tap inside {5,12}) && !p.tms) begin
        scan.pause_entries++;
        scan.pause_offsets.push_back(scan.bits); scan.pause_lengths.push_back(0);
      end
      if(tap inside {6,13}) begin
        scan.pause_clocks++;
        if(scan.pause_lengths.size()) scan.pause_lengths[$]++;
      end
      if((tap inside {7,14}) && !p.tms) scan.resume_count++;
    end
    if((tap inside {4,11}) && scan!=null) begin
      if(scan.bits%32==0) begin scan.words.push_back(0); scan.shifted_out.push_back(0); end
      scan.words[scan.bits/32][scan.bits%32]=p.tdi;
      scan.shifted_out[scan.bits/32][scan.bits%32]=p.tdo;
      scan.bits++;
    end
    if(p.tms) begin
      if(reset_ones<5) reset_ones++;
    end else reset_ones=0;
    if(reset_ones==5 || (synchronized_tap && tap==9 && p.tms)) begin
      reset_paths(1); synchronized_tap=1;
    end
    tap=p.tms?next1[tap]:next0[tap];
  endfunction
endclass
