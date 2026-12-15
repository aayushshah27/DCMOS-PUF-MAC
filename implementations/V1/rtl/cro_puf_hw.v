`timescale 1ns/1ps
//==================================================================
// SYNTHESIZABLE CRO-PUF for Vivado 2022.2 / PYNQ-Z2 (xc7z020clg400-1)
// Same rules as ro_puf_hw.v: DONT_TOUCH/KEEP on the loop, and in the XDC:
//   set_property ALLOW_COMBINATORIAL_LOOPS TRUE [get_nets -hier *cro_loop*]
// NBLK=2 for the paper's 2-bit Table I numbers; NBLK=8 for full.
//==================================================================

// configurable delay block: two inverters, config bit selects the path
(* DONT_TOUCH = "yes" *)
module cfg_block(input in, input sel, output out);
  (* DONT_TOUCH = "yes", KEEP = "true" *) wire w1, w2;
  assign w1 = ~in;
  assign w2 = ~in;
  assign out = sel ? w2 : w1;
endmodule

(* DONT_TOUCH = "yes" *)
module cro_cell(input en, input [2:0] cfg, output out);
  (* DONT_TOUCH = "yes", KEEP = "true" *) wire [3:0] cro_loop;
  assign cro_loop[0] = en & cro_loop[3];
  cfg_block b0(.in(cro_loop[0]), .sel(cfg[0]), .out(cro_loop[1]));
  cfg_block b1(.in(cro_loop[1]), .sel(cfg[1]), .out(cro_loop[2]));
  cfg_block b2(.in(cro_loop[2]), .sel(cfg[2]), .out(cro_loop[3]));
  assign out = cro_loop[3];
endmodule

module counter(input in, input clk, input rst, output reg [15:0] count);
  reg in_d;
  always @(posedge clk or posedge rst)
    if (rst) begin count<=0; in_d<=0; end
    else begin in_d<=in; if (in && !in_d) count<=count+1; end
endmodule

module comparator(input [15:0] c1, input [15:0] c2, output result);
  assign result = (c1 > c2) ? 1'b1 : 1'b0;
endmodule

module puf1bit(input enable, input [2:0] challenge, input clk, input rst, output out);
  wire o1, o2; wire [15:0] c1, c2;
  cro_cell cro1(.en(enable), .cfg(challenge), .out(o1));
  cro_cell cro2(.en(enable), .cfg(challenge), .out(o2));
  counter cn1(.in(o1), .clk(clk), .rst(rst), .count(c1));
  counter cn2(.in(o2), .clk(clk), .rst(rst), .count(c2));
  comparator cmp(.c1(c1), .c2(c2), .result(out));
endmodule

module cro_puf_top #(parameter integer NBLK = 2)
  (input clk, input rst, input enable, input [7:0] challenge, output [NBLK-1:0] response);
  // 3-bit sliding window of the 8-bit challenge, wrapping
  wire [2:0] cw [0:7];
  assign cw[0]={challenge[0],challenge[1],challenge[2]};
  assign cw[1]={challenge[1],challenge[2],challenge[3]};
  assign cw[2]={challenge[2],challenge[3],challenge[4]};
  assign cw[3]={challenge[3],challenge[4],challenge[5]};
  assign cw[4]={challenge[4],challenge[5],challenge[6]};
  assign cw[5]={challenge[5],challenge[6],challenge[7]};
  assign cw[6]={challenge[6],challenge[7],challenge[0]};
  assign cw[7]={challenge[7],challenge[0],challenge[1]};
  genvar b;
  generate
    for (b=0;b<NBLK;b=b+1) begin: blk
      puf1bit u(.enable(enable), .challenge(cw[b]), .clk(clk), .rst(rst), .out(response[b]));
    end
  endgenerate
endmodule
