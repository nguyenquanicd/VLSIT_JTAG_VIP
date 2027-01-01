// SPDX-License-Identifier: Apache-2.0
package jtag_responder_pkg;
  timeunit 1ns; timeprecision 1ps;
  typedef enum {CAP_ZERO,CAP_ONE,CAP_UNKNOWN,CAP_UPDATE,
                CAP_PIN,CAP_CORE,CAP_ENABLE} boundary_capture_t;
  typedef struct packed {
    boundary_capture_t source;
    int pad;
    bit invert;
  } boundary_cell_t;
  typedef enum {DISABLE_Z,DISABLE_ZERO,DISABLE_ONE,
                DISABLE_WEAK_ZERO,DISABLE_WEAK_ONE,DISABLE_KEEPER} boundary_disable_t;
  typedef struct packed {
    int value_cell,control_cell;
    bit disable_value;
    boundary_disable_t disabled;
  } boundary_pad_t;

  class packet;
    longint unsigned ticket;
    int unsigned epoch;
    bit needs_reply;
    bit [63:0] address;
    bit [31:0] id,meta,code;
    bit write;
    int unsigned delay_cycles,count;
    logic [31:0] data[$],mask[$],side[$];
    function logic [31:0] word(int unsigned i);
      return i<data.size()?data[i]:0;
    endfunction
    function logic [31:0] strobe(int unsigned i);
      return i<mask.size()?mask[i]:'1;
    endfunction
    function logic [31:0] aux(int unsigned i);
      return i<side.size()?side[i]:0;
    endfunction
  endclass
endpackage

interface jtag_responder_if #(parameter int PADS=1, COMPLIANCE_PINS=1) (
  input logic clk,rst_n,
  input logic tck,tms,tdi,trst_n,output logic tdo,tdo_oe
);
  timeunit 1ns; timeprecision 1ps;
  import jtag_responder_pkg::*;
  // Compliance pins are separate from pads named in the boundary register.
  typedef logic [COMPLIANCE_PINS-1:0] compliance_pattern_t;
  wire [COMPLIANCE_PINS-1:0] compliance_sample;
  compliance_pattern_t compliance_patterns[$];
  bit compliance_active;
  logic scan_tdo_oe;

  function automatic bit configure_compliance(input compliance_pattern_t patterns[$]);
    if(running || COMPLIANCE_PINS<1) return 0;
    foreach(patterns[i])
      for(int pin=0;pin<COMPLIANCE_PINS;pin++)
        if(patterns[i][pin]===1'bz) return 0;
    compliance_patterns=patterns;
    return 1;
  endfunction

  function automatic bit matches_compliance(input compliance_pattern_t sample);
    if(!compliance_patterns.size()) return 1;
    foreach(compliance_patterns[i]) begin
      bit match;
      match=1;
      for(int pin=0;pin<COMPLIANCE_PINS;pin++)
        if(compliance_patterns[i][pin]!==1'bx &&
           compliance_patterns[i][pin]!==sample[pin]) match=0;
      if(match) return 1;
    end
    return 0;
  endfunction

  always_comb compliance_active=matches_compliance(compliance_sample);
  assign tdo_oe=compliance_active && scan_tdo_oe;

  mailbox #(packet) requests=new();
  mailbox #(packet) replies=new();
  bit blocking_reply=0;
  bit running=0;
  typedef bit [63:0] policy_key_t;
  packet by_key[policy_key_t][$];
  function automatic void post_key(input policy_key_t k,input packet response);
    packet snapshot;
    if(response==null) $fatal(1,"Null response policy");
    snapshot=new response;
    by_key[k].push_back(snapshot);
  endfunction
  function automatic bit take_key(input policy_key_t k,output packet response);
    if(!by_key.exists(k)) return 0;
    response=by_key[k].pop_front();
    if(!by_key[k].size()) by_key.delete(k);
    return 1;
  endfunction
  bit flush_on_reset=0;
  int unsigned reset_epoch=0;
  task automatic next_reply(output packet p);
    if(blocking_reply) replies.get(p);
    else if(!replies.try_get(p)) p=new();
  endtask

  int state,width,ir_bits=4,dr_bits=32;
  bit [63:0] sh,opcode,idcode_op=1;
  bit [31:0] idcode=32'h00000001;
  int on_zero[16]='{1,1,3,4,4,6,6,4,1,10,11,11,13,13,11,1};
  int on_one[16]='{0,2,9,5,5,8,7,8,2,0,12,12,15,14,15,2};
  task automatic parse_chain(input bit stream[$],output bit[31:0] devices[$]);
    bit [31:0] part;
    int i;
    i=0; devices.delete();
    while(i<stream.size()) begin
      if(!stream[i]) begin devices.push_back(0); i++; end
      else begin
        if(i+32>stream.size()) return;
        for(int j=0;j<32;j++) part[j]=stream[i++];
        if(part=='1) return;
        devices.push_back(part);
      end
    end
  endtask

  // IR words are stored least significant first. Keep the 64-bit fields
  // as a compatibility view for previously configured policies.
  typedef logic [31:0] ir_words_t[$];
  ir_words_t current_ir,idcode_ir;
  bit has_idcode=1,selected_idcode,selected_bypass;
  string active_key;
  int unsigned widths_by_ir[string];
  packet replies_by_ir[string][$];
  packet reset_values[string],registers[string];
  function automatic void restore_registers();
    foreach(reset_values[key]) begin
      packet value;
      value=new reset_values[key];
      registers[key]=value;
    end
  endfunction

  function automatic string ir_key(input ir_words_t words);
    string key;
    key=$sformatf("%0d",ir_bits);
    foreach(words[i]) key={key,$sformatf("_%08h",words[i])};
    return key;
  endfunction
  function automatic ir_words_t all_ones_ir();
    ir_words_t result;
    repeat((ir_bits-1)/32+1) result.push_back('1);
    if(ir_bits%32) result[$]>>=32-ir_bits%32;
    return result;
  endfunction
  function automatic bit valid_ir(input ir_words_t words);
    if(ir_bits<2 || words.size()!=(ir_bits-1)/32+1) return 0;
    foreach(words[i]) if($isunknown(words[i])) return 0;
    if(ir_bits%32 && (words[$]>>(ir_bits%32))) return 0;
    return 1;
  endfunction
  function automatic ir_words_t reset_ir();
    ir_words_t words;
    if(!has_idcode) return all_ones_ir();
    if(idcode_ir.size()) begin
      if(!valid_ir(idcode_ir)) $fatal(1,"Invalid IDCODE instruction");
      return idcode_ir;
    end
    repeat((ir_bits-1)/32+1) words.push_back(0);
    words[0]=idcode_op[31:0];
    if(ir_bits>32) words[1]=idcode_op[63:32];
    if(!valid_ir(words) || (ir_bits<64 && (idcode_op>>ir_bits)!=0))
      $fatal(1,"IDCODE opcode does not fit IR");
    return words;
  endfunction
  // Optional digital pad mux. Connect resolved pins and functional drivers
  // separately so the test instruction replaces the functional output.
  wire [PADS-1:0] pad_sample,functional_value,functional_oe;
  logic [2*PADS-1:0] boundary_latch='0;
  typedef enum {FUNCTIONAL,SAMPLE_PRELOAD,EXTEST,HIGHZ,CLAMP,INTEST,RUNBIST} boundary_mode_t;
  boundary_mode_t boundary_ops[string],boundary_mode=FUNCTIONAL;
  string intest_key,bist_key;
  int intest_inputs[$];
  boundary_cell_t intest_capture[$];
  int unsigned intest_ticks,intest_remaining,bist_ticks,bist_elapsed,bist_width;
  bit intest_hold_outputs,bist_hold_outputs,bist_boundary_result;
  bit intest_step,bist_start,bist_step,bist_done;
  wire intest_active=compliance_active && boundary_mode==INTEST;
  wire bist_active=compliance_active && boundary_mode==RUNBIST;
  logic [PADS-1:0] bist_fixed_inputs;
  logic [PADS-1:0] core_input_value;
  ir_words_t bist_pending,bist_default,bist_work,bist_result;
  wire test_drive=compliance_active && (boundary_mode==EXTEST || boundary_mode==CLAMP ||
                   (intest_active && intest_hold_outputs) || (bist_active && bist_hold_outputs));
  boundary_cell_t mapped_cells[$];
  boundary_pad_t mapped_pads[$];
  logic mapped_reset[$],mapped_update[$];
  logic [PADS-1:0] pad_value,pad_oe,pad_weak;
  logic [PADS-1:0] keeper_last='z;

  for(genvar p=0;p<PADS;p++) begin : gen_keeper
    always @(pad_sample[p] or rst_n or trst_n) begin
      if(rst_n!==1'b1 || trst_n!==1'b1) keeper_last[p]<=1'bz;
      else if(pad_sample[p]===1'b0 || pad_sample[p]===1'b1)
        keeper_last[p]<=pad_sample[p];
    end
  end

  always_comb begin
    pad_value=functional_value;
    pad_oe=functional_oe;
    pad_weak='z;
    if(compliance_active && (boundary_mode==HIGHZ ||
       ((intest_active || bist_active) && !test_drive)))
      pad_oe='0;
    else if(test_drive) begin
      if(!mapped_cells.size()) begin
        pad_value=boundary_latch[PADS-1:0];
        pad_oe=boundary_latch[2*PADS-1:PADS];
      end else for(int p=0;p<PADS;p++) begin
        boundary_pad_t pin_map;
        logic enabled;
        pin_map=mapped_pads[p];
        if(pin_map.value_cell>=0) begin
          enabled=1;
          if(pin_map.control_cell>=0)
            enabled=mapped_update[pin_map.control_cell]!=pin_map.disable_value;
          pad_value[p]=mapped_update[pin_map.value_cell];
          case(pin_map.disabled)
            DISABLE_ZERO,DISABLE_ONE: begin
              pad_value[p]=enabled?pad_value[p]:(pin_map.disabled==DISABLE_ONE);
              pad_oe[p]=1;
            end
            DISABLE_WEAK_ZERO,DISABLE_WEAK_ONE: begin
              pad_weak[p]=enabled?1'bz:(pin_map.disabled==DISABLE_WEAK_ONE);
              pad_oe[p]=enabled;
            end
            DISABLE_KEEPER: begin
              if(rst_n===1'b1 && trst_n===1'b1)
                pad_weak[p]=enabled?1'bz:keeper_last[p];
              pad_oe[p]=enabled;
            end
            default: pad_oe[p]=enabled;
          endcase
        end
      end
    end
  end

  always_comb begin
    core_input_value=pad_sample;
    if(bist_active) core_input_value=bist_fixed_inputs;
    else if(intest_active) begin
      core_input_value='0;
      foreach(intest_inputs[p])
        if(intest_inputs[p]>=0) core_input_value[p]=mapped_update[intest_inputs[p]];
    end
  end

  function automatic bit valid_cell_source(input boundary_cell_t cell_map);
    case(cell_map.source)
      CAP_PIN,CAP_CORE,CAP_ENABLE:
        return cell_map.pad>=0 && cell_map.pad<PADS;
      CAP_ZERO,CAP_ONE,CAP_UNKNOWN,CAP_UPDATE: return 1;
      default: return 0;
    endcase
  endfunction

  function automatic bit configure_boundary_map(input boundary_cell_t cells[$],
      input boundary_pad_t pads[$],input logic reset_bits[$]);
    bit drive_used[int],control_used[int];
    if(running || intest_key!="" || bist_boundary_result || !cells.size() ||
       cells.size()!=reset_bits.size() || pads.size()!=PADS) return 0;
    foreach(cells[i])
      if(!valid_cell_source(cells[i]) || reset_bits[i]===1'bz) return 0;
    foreach(pads[i]) begin
      int drive,control;
      drive=pads[i].value_cell; control=pads[i].control_cell;
      if(drive<-1 || drive>=cells.size() || control<-1 || control>=cells.size() ||
         !(pads[i].disabled inside {DISABLE_Z,DISABLE_ZERO,DISABLE_ONE,
                                     DISABLE_WEAK_ZERO,DISABLE_WEAK_ONE,DISABLE_KEEPER})) return 0;
      if(drive<0 && control>=0) return 0;
      if(pads[i].disabled==DISABLE_KEEPER && control<0) return 0;
      if(drive>=0) begin
        if(drive_used.exists(drive)) return 0;
        drive_used[drive]=1;
      end
      if(control>=0) control_used[control]=1;
    end
    foreach(drive_used[i]) if(control_used.exists(i)) return 0;
    mapped_cells=cells; mapped_pads=pads; mapped_reset=reset_bits; mapped_update=reset_bits;
    return 1;
  endfunction

  function automatic logic capture_boundary_cell(input int index);
    boundary_cell_t cell_map;
    logic value;
    cell_map=mapped_cells[index];
    if(intest_active) begin
      if(intest_capture.size()) cell_map=intest_capture[index];
      else if(cell_map.source==CAP_PIN) cell_map.source=CAP_UPDATE;
    end
    case(cell_map.source)
      CAP_ZERO: value=0;
      CAP_ONE: value=1;
      CAP_UPDATE: value=mapped_update[index];
      CAP_PIN: value=pad_sample[cell_map.pad];
      CAP_CORE: value=functional_value[cell_map.pad];
      CAP_ENABLE: begin
        logic encoded;
        if(boundary_mode inside {EXTEST,CLAMP} && mapped_pads[cell_map.pad].control_cell==index)
          return mapped_update[index];
        value=functional_oe[cell_map.pad];
        encoded=value ^ cell_map.invert;
        foreach(mapped_pads[p])
          if(mapped_pads[p].control_cell==index &&
             (functional_oe[p] ^ mapped_pads[p].disable_value)!==encoded) return 1'bx;
      end
      default: value=1'bx;
    endcase
    return cell_map.invert?~value:value;
  endfunction

  function automatic void reset_boundary();
    boundary_mode=FUNCTIONAL;
    boundary_latch='0;
    mapped_update=mapped_reset;
    intest_remaining=0; intest_step=0;
    bist_elapsed=0; bist_start=0; bist_step=0; bist_done=0;
    bist_work=bist_default; bist_result=bist_pending;
  endfunction
  initial if(PADS<1 || PADS>1073741823) $fatal(1,"Invalid JTAG boundary size");

  function automatic bit configure_boundary(input ir_words_t sample_ir,extest_ir,
      input ir_words_t highz_ir='{},clamp_ir='{},preload_ir='{});
    boundary_mode_t proposed[string];
    ir_words_t ops[5];
    boundary_mode_t modes[5];
    if(running) return 0;
    ops[0]=sample_ir; ops[1]=extest_ir; ops[2]=highz_ir; ops[3]=clamp_ir; ops[4]=preload_ir;
    modes='{SAMPLE_PRELOAD,EXTEST,HIGHZ,CLAMP,SAMPLE_PRELOAD};
    foreach(ops[i]) begin
      string key;
      if(i>=2 && !ops[i].size()) continue;
      if(!valid_ir(ops[i]) || ops[i]===all_ones_ir() ||
         (has_idcode && ops[i]===reset_ir())) return 0;
      key=ir_key(ops[i]);
      if(proposed.exists(key) || widths_by_ir.exists(key) || replies_by_ir.exists(key) ||
         key==intest_key || key==bist_key) return 0;
      proposed[key]=modes[i];
    end
    boundary_ops=proposed;
    return 1;
  endfunction

  function automatic bit special_ir_available(input ir_words_t words,input string replace_key);
    string key;
    if(running || !valid_ir(words) || words===all_ones_ir() ||
       (has_idcode && words===reset_ir())) return 0;
    key=ir_key(words);
    return !boundary_ops.exists(key) && !widths_by_ir.exists(key) &&
           !replies_by_ir.exists(key) &&
           (key==replace_key || (key!=intest_key && key!=bist_key));
  endfunction

  function automatic bit configure_intest(input ir_words_t words,input int input_cells[$],
      input int unsigned step_ticks=1,input bit hold_outputs=0,
      input boundary_cell_t capture_cells[$]={});
    if(!special_ir_available(words,intest_key) || !mapped_cells.size() ||
       input_cells.size()!=PADS || $isunknown(step_ticks) || !step_ticks ||
       (capture_cells.size() && capture_cells.size()!=mapped_cells.size())) return 0;
    foreach(input_cells[p])
      if($isunknown(input_cells[p]) || input_cells[p]<-1 || input_cells[p]>=mapped_cells.size()) return 0;
    foreach(capture_cells[i])
      if(!valid_cell_source(capture_cells[i]) || capture_cells[i].source==CAP_PIN) return 0;
    intest_key=ir_key(words); intest_inputs=input_cells;
    intest_ticks=step_ticks; intest_hold_outputs=hold_outputs; intest_capture=capture_cells;
    return 1;
  endfunction

  function automatic bit valid_bist_words(input ir_words_t words,input int unsigned bits);
    if(!bits || words.size()!=(bits-1)/32+1) return 0;
    foreach(words[i]) if($isunknown(words[i])) return 0;
    if(bits%32 && (words[$]>>(bits%32))) return 0;
    return 1;
  endfunction

  function automatic bit configure_runbist(input ir_words_t words,input int unsigned duration,
      input int unsigned result_bits,input ir_words_t pending,complete,
      input bit hold_outputs=0,input bit boundary_result=0,
      input logic [PADS-1:0] fixed_inputs='0);
    if(!special_ir_available(words,bist_key) || $isunknown({duration,result_bits}) ||
       !duration || result_bits>32'h7fffffff ||
       !valid_bist_words(pending,result_bits) || !valid_bist_words(complete,result_bits) ||
       $isunknown(fixed_inputs)) return 0;
    if(boundary_result && result_bits!=(mapped_cells.size()?mapped_cells.size():2*PADS)) return 0;
    bist_key=ir_key(words); bist_ticks=duration; bist_width=result_bits;
    bist_pending=pending; bist_default=complete;
    bist_hold_outputs=hold_outputs; bist_boundary_result=boundary_result;
    bist_fixed_inputs=fixed_inputs;
    return 1;
  endfunction

  function automatic bit submit_bist_result(input ir_words_t words);
    if(!bist_active || !bist_elapsed || bist_done || !valid_bist_words(words,bist_width)) return 0;
    bist_work=words;
    return 1;
  endfunction

  function automatic void select_ir(input ir_words_t words);
    current_ir=words;
    active_key=ir_key(words);
    boundary_mode=boundary_ops.exists(active_key)?boundary_ops[active_key]:FUNCTIONAL;
    if(active_key==intest_key) begin
      boundary_mode=INTEST;
      intest_remaining=intest_ticks;
    end else if(active_key==bist_key) begin
      boundary_mode=RUNBIST;
      bist_elapsed=0; bist_done=0;
      bist_work=bist_default; bist_result=bist_pending;
    end
    selected_bypass=words===all_ones_ir();
    selected_idcode=has_idcode && !selected_bypass && words===reset_ir();
    opcode=words[0];
    if(ir_bits>32) opcode[63:32]=words[1];
  endfunction
  function automatic bit define_dr(input ir_words_t words,input int unsigned n);
    if(!valid_ir(words) || !n || n>32'h7fffffff ||
       words===all_ones_ir() || (has_idcode && words===reset_ir())) return 0;
    if(boundary_ops.exists(ir_key(words)) || ir_key(words)==intest_key ||
       ir_key(words)==bist_key) return 0;
    if(registers.exists(ir_key(words)) && registers[ir_key(words)].count!=n) return 0;
    widths_by_ir[ir_key(words)]=n;
    return 1;
  endfunction
  function automatic bit define_register(input ir_words_t words,input int unsigned n,
      input ir_words_t seed,writable);
    packet value,copy;
    string key;
    if(!n || n>32'h7fffffff || seed.size()!=(n-1)/32+1 ||
       (writable.size() && writable.size()!=seed.size())) return 0;
    foreach(writable[i]) if($isunknown(writable[i])) return 0;
    if(!define_dr(words,n)) return 0;
    key=ir_key(words);
    value=new(); value.count=n; value.data=seed; value.mask=writable;
    if(n%32) value.data[$]&=32'hffffffff>>(32-n%32);
    reset_values[key]=value; copy=new value; registers[key]=copy;
    return 1;
  endfunction
  function automatic bit configure_usercode(input ir_words_t words,input logic [31:0] value);
    string key;
    if(running || !valid_ir(words)) return 0;
    key=ir_key(words);
    if(widths_by_ir.exists(key) || replies_by_ir.exists(key)) return 0;
    return define_register(words,32,'{value},'{32'b0});
  endfunction

  function automatic bit post_ir(input ir_words_t words,input packet response);
    packet snapshot;
    if(response==null || !valid_ir(words) || words===all_ones_ir() ||
       (has_idcode && words===reset_ir())) return 0;
    if(boundary_ops.exists(ir_key(words)) || ir_key(words)==intest_key ||
       ir_key(words)==bist_key) return 0;
    snapshot=new response;
    replies_by_ir[ir_key(words)].push_back(snapshot);
    return 1;
  endfunction
  task automatic idle();
    tdo=0; scan_tdo_oe=0; state=0;
    reset_boundary();
    if(ir_bits<2) $fatal(1,"JTAG IR width");
    restore_registers(); select_ir(reset_ir());
  endtask

  int unsigned register_width[bit[63:0]];
  logic scan[];
  int head;
  bit custom_capture=0;
  logic ir_signature[$];
  function automatic bit set_ir_signature(input logic signature_bits[$]);
    if(signature_bits.size() && (signature_bits.size()!=ir_bits || ir_bits<2 ||
       signature_bits[0]!==1 || signature_bits[1]!==0)) return 0;
    ir_signature=signature_bits;
    return 1;
  endfunction
  // For scans wider than 64 bits retain every shifted bit in the ring.
  task automatic respond();
    packet q,r;
    @(posedge tck or negedge trst_n);
    if(!trst_n) begin idle(); return; end
    if(ir_bits<2) $fatal(1,"JTAG IR width");
    case(state)
      0: begin restore_registers(); select_ir(reset_ir()); end
      1: if(tms===0) begin
        if(intest_active && intest_remaining) begin
          intest_remaining--;
          intest_step=intest_remaining==0;
        end
        if(bist_active && bist_elapsed<bist_ticks) begin
          bist_start=bist_elapsed==0;
          bist_elapsed++;
          bist_step=1;
        end
      end
      3: begin
        if(boundary_mode inside {SAMPLE_PRELOAD,EXTEST,INTEST})
          width=mapped_cells.size()?mapped_cells.size():2*PADS;
        else if(selected_bypass || boundary_mode inside {HIGHZ,CLAMP}) width=1;
        else if(bist_active) width=bist_width;
        else if(selected_idcode) width=32;
        else if(widths_by_ir.exists(active_key)) width=widths_by_ir[active_key];
        else if(ir_bits<=64 && register_width.exists(opcode)) width=register_width[opcode];
        else width=dr_bits;
        if(width<=0) $fatal(1,"JTAG DR width");
        scan=new[width]; head=0;
        if(boundary_mode inside {SAMPLE_PRELOAD,EXTEST,INTEST}) begin
          if(mapped_cells.size())
            foreach(scan[j]) scan[j]=capture_boundary_cell(j);
          else for(int j=0;j<PADS;j++) begin
            scan[j]=pad_sample[j]; scan[PADS+j]=pad_oe[j];
          end
        end else if(selected_bypass || boundary_mode inside {HIGHZ,CLAMP}) scan[0]=0;
        else if(bist_active) foreach(scan[j]) scan[j]=bist_result[j/32][j%32];
        else if(selected_idcode) foreach(scan[j]) scan[j]=idcode[j];
        else begin
          if(replies_by_ir.exists(active_key)) begin
            r=replies_by_ir[active_key].pop_front();
            if(!replies_by_ir[active_key].size()) replies_by_ir.delete(active_key);
          end else if(registers.exists(active_key)) r=registers[active_key];
          else if(ir_bits>64) next_reply(r);
          else if(!take_key(opcode,r)) next_reply(r);
          foreach(scan[j]) scan[j]=r.word(j/32)>>(j%32);
        end
      end
      4,11: begin scan[head]=tdi; head=(head+1)%width; end
      10: begin
        width=ir_bits; scan=new[width]; head=0;
        if(custom_capture) next_reply(r);
        if(!custom_capture && ir_signature.size() && ir_signature.size()!=width)
          $fatal(1,"Capture-IR signature no longer matches ir_bits");
        foreach(scan[j]) begin
          if(custom_capture) scan[j]=r.word(j/32)>>(j%32);
          else if(ir_signature.size()) scan[j]=ir_signature[j];
          else scan[j]=0;
        end
        scan[0]=1; scan[1]=0;
      end
    endcase
    state=tms?on_one[state]:on_zero[state];
    @(negedge tck or negedge trst_n);
    if(!trst_n) idle();
    else begin
      if(bist_step && bist_elapsed==bist_ticks) begin
        bist_result=bist_work;
        bist_done=1;
      end
      intest_step=0; bist_start=0; bist_step=0;
      scan_tdo_oe=state==4 || state==11;
      tdo=scan_tdo_oe?scan[head]:0;
      if(state==0) begin
        reset_boundary();
        select_ir(reset_ir());
      end
      if(state==8 || state==15) begin
        q=new(); q.meta=state==15; q.id=opcode; q.address=opcode; q.count=width;
        repeat((width-1)/32+1) q.data.push_back(0);
        for(int j=0;j<width;j++) q.data[j/32][j%32]=scan[(64'(head)+j)%width];
        sh={q.word(1),q.word(0)};
        q.side=current_ir;
        if(state==15) select_ir(q.data);
        else if(boundary_mode inside {SAMPLE_PRELOAD,EXTEST,INTEST}) begin
          if(intest_active) intest_remaining=intest_ticks;
          if(mapped_cells.size())
            foreach(mapped_update[i]) mapped_update[i]=q.data[i/32][i%32];
          else begin
            logic [2*PADS-1:0] next_latch;
            foreach(next_latch[i]) next_latch[i]=q.data[i/32][i%32];
            boundary_latch=next_latch;
          end
        end
        else if(registers.exists(active_key)) begin
          packet value;
          value=registers[active_key];
          foreach(q.data[i]) begin
            logic [31:0] mask;
            mask=value.strobe(i);
            if(i==q.data.size()-1 && width%32) mask&=32'hffffffff>>(32-width%32);
            value.data[i]=(value.data[i]&~mask)|(q.data[i]&mask);
            q.mask.push_back(mask);
          end
        end
        notify_request(q);
      end
    end
  endtask
  task automatic serve();
    if(running) $fatal(1,"Responder already active");
    running=1;
    idle();
    forever begin
      wait(rst_n===1);
      fork
        begin
          forever begin
            wait(compliance_active);
            fork
              begin forever respond(); end
              wait(!compliance_active);
            join_any
            disable fork;
            idle();
          end
        end
        wait(rst_n!==1);
      join_any
      disable fork;
      idle();
      reset_epoch++;
      if(flush_on_reset) discard_queued();
    end
  endtask

  longint unsigned last_ticket=0;
  task automatic notify_request(input packet q,input bit reactive=0);
    packet snapshot;
    last_ticket++;
    q.ticket=last_ticket; q.epoch=reset_epoch;
    q.needs_reply=reactive;
    snapshot=new q;

    requests.put(snapshot);
  endtask
  function automatic void discard_queued();
    packet old;
    by_key.delete(); replies_by_ir.delete();
    while(requests.try_get(old)) begin end
    while(replies.try_get(old)) begin end

  endfunction
endinterface
