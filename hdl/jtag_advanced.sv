// SPDX-License-Identifier: Apache-2.0

// Parallel boundary cell bank. Bit 0 shifts out first.
module jtag_boundary_bank #(parameter integer N=8, parameter realtime DRIVE_NS=0.5)(
  input logic tck,trst_n,capture_dr,shift_dr,update_dr,extest,tdi,
  input logic [N-1:0] functional_value,functional_oe,pull_up,pull_down,
  inout wire [N-1:0] pads, output wire tdo,output wire [N-1:0] sensed);
  timeunit 1ns; timeprecision 1ps;
  logic [2*N-1:0] scan,latch;
  assign sensed=pads;
  assign tdo=scan[0];
  for(genvar i=0;i<N;i++) begin : cell_bank
    wire enabled=extest?latch[N+i]:functional_oe[i];
    wire value=extest?latch[i]:functional_value[i];
    assign (strong1,strong0) #(DRIVE_NS) pads[i]=enabled?value:1'bz;
    assign (weak1,weak0) pads[i]=pull_up[i]?1'b1:1'bz;
    assign (weak1,weak0) pads[i]=pull_down[i]?1'b0:1'bz;
  end
  always @(posedge tck or negedge trst_n)
    if(!trst_n) scan<=0;
    else if(capture_dr) scan<={extest?latch[2*N-1:N]:functional_oe,pads};
    else if(shift_dr) scan<={tdi,scan[2*N-1:1]};
  always @(negedge tck or negedge trst_n)
    if(!trst_n) latch<=0; else if(update_dr) latch<=scan;
endmodule
