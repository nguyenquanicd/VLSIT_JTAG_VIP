// SPDX-License-Identifier: Apache-2.0
package jtag_responder_pkg;
  timeunit 1ns; timeprecision 1ps;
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

interface jtag_responder_if  (
  input logic clk,rst_n,
  input logic tck,tms,tdi,trst_n,output logic tdo,tdo_oe
);
  timeunit 1ns; timeprecision 1ps;
  import jtag_responder_pkg::*;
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

  task automatic idle();
    tdo=0; tdo_oe=0; state=0; opcode=idcode_op;
  endtask

  int unsigned register_width[bit[63:0]];
  logic scan[];
  int head;
  bit custom_capture=0;
  // For scans wider than 64 bits retain every shifted bit in the ring.
  task automatic respond();
    packet q,r;
    @(posedge tck or negedge trst_n);
    if(!trst_n) begin idle(); return; end
    if(ir_bits<2 || ir_bits>64) $fatal(1,"JTAG IR width");
    case(state)
      0: opcode=idcode_op;
      3: begin
        bit bypass;
        bypass=opcode==(64'hffffffffffffffff>>(64-ir_bits));
        width=bypass?1:opcode==idcode_op?32:
          register_width.exists(opcode)?register_width[opcode]:dr_bits;
        if(width<=0) $fatal(1,"JTAG DR width");
        scan=new[width]; head=0;
        if(bypass) scan[0]=0;
        else if(opcode==idcode_op) foreach(scan[j]) scan[j]=idcode[j];
        else begin
          if(!take_key(opcode,r)) next_reply(r);
          foreach(scan[j]) scan[j]=r.word(j/32)>>(j%32);
        end
      end
      4,11: begin scan[head]=tdi; head=(head+1)%width; end
      10: begin
        width=ir_bits; scan=new[width]; head=0;
        if(custom_capture) next_reply(r);
        foreach(scan[j]) scan[j]=custom_capture?r.word(j/32)>>(j%32):0;
        scan[0]=1; scan[1]=0;
      end
    endcase
    state=tms?on_one[state]:on_zero[state];
    @(negedge tck or negedge trst_n);
    if(!trst_n) idle();
    else begin
      tdo_oe=state==4 || state==11;
      tdo=tdo_oe?scan[head]:0;
      if(state==8 || state==15) begin
        q=new(); q.meta=state==15; q.id=opcode; q.address=opcode; q.count=width;
        repeat((width+31)/32) q.data.push_back(0);
        for(int j=0;j<width;j++) q.data[j/32][j%32]=scan[(head+j)%width];
        sh={q.word(1),q.word(0)};
        if(state==15) opcode=sh;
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
        begin forever respond(); end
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
    by_key.delete();
    while(requests.try_get(old)) begin end
    while(replies.try_get(old)) begin end

  endfunction
endinterface
