// SPDX-License-Identifier: Apache-2.0
package jtag_responder_pkg;
  timeunit 1ns; timeprecision 1ps;
  class packet;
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

  task automatic respond();
    packet q,r;
    @(posedge tck or negedge trst_n);
    if(!trst_n) begin idle(); return; end
    case(state)
      0: opcode=idcode_op;
      3: begin
        next_reply(r);
        width=opcode==((64'h1<<ir_bits)-1)?1:(opcode==idcode_op?32:dr_bits);
        sh=width==1?0:(opcode==idcode_op?idcode:{r.word(1),r.word(0)});
      end
      4,11: begin sh=sh>>1; sh[width-1]=tdi; end
      8,15: begin
        q=new(); q.meta=state==15; q.id=opcode; q.data.push_back(sh); q.data.push_back(sh>>32);
        requests.put(q); if(state==15) opcode=sh;
      end
      10: begin width=ir_bits; sh=1; end
    endcase
    state=tms?on_one[state]:on_zero[state];
    @(negedge tck or negedge trst_n);
    if(!trst_n) idle();
    else begin tdo_oe=state==4 || state==11; tdo=sh[0]; end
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
    end
  endtask
endinterface
