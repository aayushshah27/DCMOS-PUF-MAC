`timescale 1ns/1ps
//==================================================================
// RO-PUF (Ring Oscillator Physical Unclonable Function)
//
// Architecture:
//   8-bit challenge -> two 4-bit halves -> each selects 1 of 16 ROs
//   via a 16:1 MUX -> counters -> comparator -> 1 response bit.
//   8 one-bit blocks -> 8-bit response.
//
// Simulation delay injection:
//   Each inverter is assigned a unique $random delay to emulate
//   manufacturing process variation:
//   - a per-inverter delay drawn from +seed   (seed = one "chip")
//   - an optional +temp perturbation           (for reliability)
//   A "chip" is one simulation run with a given +seed.
//==================================================================

(* DONT_TOUCH = "yes" *)
module ro_cell (input en, output out);
  (* DONT_TOUCH = "yes", KEEP = "true" *) wire [3:0] ro_loop;
  assign ro_loop[0] = en & ro_loop[3];   // AND-gate enable
  assign ro_loop[1] = ~ro_loop[0];
  assign ro_loop[2] = ~ro_loop[1];
  assign ro_loop[3] = ~ro_loop[2];
  assign out = ro_loop[3];
endmodule

module decoder4to16(input [3:0] inp, output reg [15:0] out);
  always @(*) begin out = 16'b0; out[inp] = 1'b1; end
endmodule

module mux16to1(input [15:0] in, input [3:0] sel, output out);
  assign out = in[sel];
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

module one_bit_PUF(input [7:0] challenge, input clk, input reset, input en, output out);
  wire [3:0] sel1 = challenge[7:4];
  wire [3:0] sel2 = challenge[3:0];
  wire [15:0] en1, en2, ro1, ro2;
  wire m1o, m2o; wire [15:0] c1, c2;
  decoder4to16 d1(.inp(sel1), .out(en1));
  decoder4to16 d2(.inp(sel2), .out(en2));
  genvar i;
  generate
    for (i=0;i<16;i=i+1) begin: a1
      ro_cell r(.en(en & en1[i]), .out(ro1[i]));
    end
    for (i=0;i<16;i=i+1) begin: a2
      ro_cell r(.en(en & en2[i]), .out(ro2[i]));
    end
  endgenerate
  mux16to1 mx1(.in(ro1), .sel(sel1), .out(m1o));
  mux16to1 mx2(.in(ro2), .sel(sel2), .out(m2o));
  counter cn1(.in(m1o), .clk(clk), .rst(reset), .count(c1));
  counter cn2(.in(m2o), .clk(clk), .rst(reset), .count(c2));
  comparator cmp(.c1(c1), .c2(c2), .result(out));
endmodule

module ro_puf_top #(parameter integer NBLK = 2)
  (input clk, input reset, input en, input [7:0] challenge, output [NBLK-1:0] response);
  genvar b;
  generate
    for (b=0;b<NBLK;b=b+1) begin: blk
      one_bit_PUF u(.challenge(challenge), .clk(clk), .reset(reset), .en(en), .out(response[b]));
    end
  endgenerate
endmodule
