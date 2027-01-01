// SPDX-License-Identifier: Apache-2.0
interface jtag_if(input logic clk, rst_n);
  timeunit 1ns; timeprecision 1ps;
  // Only the active agent calls idle and transfer. Wire inputs to external pins.
  logic tck;
  logic tms;
  logic tdi;
  wire tdo;
  logic trst_drive=1;
  tri trst_n;
  assign trst_n=trst_drive;
  tri [31:0] svf_pins;
  logic svf_sck=0;
  bit [31:0] svf_pio_enable,svf_pio_high;
  for(genvar pin=0;pin<32;pin++) begin : gen_svf_pio
    assign svf_pins[pin]=svf_pio_enable[pin]?svf_pio_high[pin]:1'bz;
  end
  modport peer(input trst_n, tck, tms, tdi, output tdo);
  task automatic tick(); @(negedge clk); endtask
  task automatic sample_edge(); @(posedge clk); endtask
  bit tap_ready;
  logic captured;
  task automatic pulse(input bit m,d);
    tms=m; tdi=d; tick(); captured=tdo; tck=1; tick(); tck=0;
  endtask
  task automatic idle();
    trst_drive=1; tck='0; tms=1; tdi='0; tap_ready=0;
    svf_pio_enable=0; svf_pio_high=0; svf_sck=0;
  endtask
  task automatic transfer(
    input bit [31:0] data,
    input bit ir,
    input bit [4:0] len_m1,
    output logic [31:0] result);
    result='0;
    if(!tap_ready) begin repeat(5) pulse(1,0); pulse(0,0); tap_ready=1; end
    pulse(1,0); if(ir) pulse(1,0);
    pulse(0,0); pulse(0,0);
    for(int i=0;i<=len_m1;i++) begin
      pulse(i==len_m1,data[i]); result[i]=captured;
    end
    pulse(1,0); pulse(0,0);
  endtask
  clocking mon @(posedge clk);
    default input #1step;
    input rst_n, tck, tms, tdi, tdo;
    input trst_n;
  endclocking
  jtag_checker u_checker (.*);
  `include "jtag_block.svh"
endinterface
