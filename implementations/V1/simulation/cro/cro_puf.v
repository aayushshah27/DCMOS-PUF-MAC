`timescale 1ns/1ps
//==================================================================
// CRO-PUF (Configurable Ring Oscillator Physical Unclonable Function)
//
// Architecture:
//   - "block": two inverters off the same input; a config bit selects
//     which physical inverter (hence which delay) is in the path.
//   - CRO: 3 such blocks in a loop + enable  -> configurable oscillator.
//   - puf1bit: two identically-configured CROs -> counters -> comparator.
//   - full_cro_puf: 8 one-bit blocks, each fed a 3-bit sliding window of
//     the 8-bit challenge.
//
// Delay injection: every inverter gets a unique $random delay to emulate
// manufacturing variation. Because each block holds two inverters, the config
// bits choose a delay path, so one physical CRO yields many frequencies -> many CRPs.
//   one +seed = one chip ; +temp = perturbed (reliability) condition.
//==================================================================

// Configurable ring oscillator: 3 config-selected delay stages + enable.
// Half-period = sum of the three selected inverter delays (recomputed on cfg).
module cro #(parameter integer BASE = 0) (input en, input [2:0] cfg, output reg out);
  integer sd, tp, i, id, jit, ss, ts, dmy, half;
  integer da [0:2];   // delay if cfg bit = 0  (inverter A of the block)
  integer db [0:2];   // delay if cfg bit = 1  (inverter B of the block)
  integer va, vb;
  function integer mix(input integer a, input integer b);
    integer h;
    begin
      h = a*32'h9E3779B1; h = h + b*32'h85EBCA77;
      h = h ^ (h >>> 15); h = h * 32'hC2B2AE3D;
      h = h ^ (h >>> 13); mix = h;
    end
  endfunction
  initial begin
    out = 0;
    if (!$value$plusargs("seed=%d", sd)) sd = 1;
    if (!$value$plusargs("temp=%d", tp)) tp = 0;
    for (i=0; i<3; i=i+1) begin
      id = BASE + i;
      ss = mix(sd, id*2);     dmy=$random(ss); va = 5 + ({$random(ss)} % 45);
      ss = mix(sd, id*2 + 1); dmy=$random(ss); vb = 5 + ({$random(ss)} % 45);
      if (tp != 0) begin
        ts = mix(mix(sd,id*2),   tp*7919); dmy=$random(ts); jit = ({$random(ts)} % 7) - 3;
        va = va + jit; if (va < 5) va = 5;
        ts = mix(mix(sd,id*2+1), tp*7919); dmy=$random(ts); jit = ({$random(ts)} % 7) - 3;
        vb = vb + jit; if (vb < 5) vb = 5;
      end
      da[i] = va;  db[i] = vb;
    end
    half = (cfg[0]?db[0]:da[0]) + (cfg[1]?db[1]:da[1]) + (cfg[2]?db[2]:da[2]);
    if (half < 1) half = 1;
  end
  always @(cfg) begin
    half = (cfg[0]?db[0]:da[0]) + (cfg[1]?db[1]:da[1]) + (cfg[2]?db[2]:da[2]);
    if (half < 1) half = 1;
  end
  always begin
    if (en) begin #(half) out = ~out; end
    else    begin out = 0; @(en); end
  end
endmodule

// ---- Support modules ----
module Counter(input in, input clk, input rst, output reg [15:0] count);
  reg in_d; initial begin count=0; in_d=0; end
  always @(posedge clk or posedge rst)
    if (rst) begin count<=0; in_d<=0; end
    else begin in_d<=in; if (in==1'b1 && in_d==1'b0) count<=count+1; end
endmodule

module comparator(input [15:0] c1, input [15:0] c2, output result);
  assign result = (c1 > c2) ? 1'b1 : 1'b0;
endmodule

// one-bit CRO-PUF block: two identically-configured CROs
module puf1bit #(parameter integer BASE = 0)
  (input enable, input [2:0] challenge, input clk, input rst, output out);
  wire o1, o2; wire [15:0] c1, c2;
  cro #(.BASE(BASE+0))  cro1 (.en(enable), .cfg(challenge), .out(o1));
  cro #(.BASE(BASE+100)) cro2 (.en(enable), .cfg(challenge), .out(o2));
  Counter cnt1(.in(o1), .clk(clk), .rst(rst), .count(c1));
  Counter cnt2(.in(o2), .clk(clk), .rst(rst), .count(c2));
  comparator cmp(.c1(c1), .c2(c2), .result(out));
endmodule

// full 8-bit CRO-PUF: 8 blocks, 3-bit sliding-window challenge per block
module full_cro_puf(input [7:0] challenge, input clk, input enable, input rst,
                    output [7:0] response);
  puf1bit #(.BASE(10000)) b1(.clk(clk),.enable(enable),.rst(rst),.out(response[0]),.challenge({challenge[0],challenge[1],challenge[2]}));
  puf1bit #(.BASE(11000)) b2(.clk(clk),.enable(enable),.rst(rst),.out(response[1]),.challenge({challenge[1],challenge[2],challenge[3]}));
  puf1bit #(.BASE(12000)) b3(.clk(clk),.enable(enable),.rst(rst),.out(response[2]),.challenge({challenge[2],challenge[3],challenge[4]}));
  puf1bit #(.BASE(13000)) b4(.clk(clk),.enable(enable),.rst(rst),.out(response[3]),.challenge({challenge[3],challenge[4],challenge[5]}));
  puf1bit #(.BASE(14000)) b5(.clk(clk),.enable(enable),.rst(rst),.out(response[4]),.challenge({challenge[4],challenge[5],challenge[6]}));
  puf1bit #(.BASE(15000)) b6(.clk(clk),.enable(enable),.rst(rst),.out(response[5]),.challenge({challenge[5],challenge[6],challenge[7]}));
  puf1bit #(.BASE(16000)) b7(.clk(clk),.enable(enable),.rst(rst),.out(response[6]),.challenge({challenge[6],challenge[7],challenge[0]}));
  puf1bit #(.BASE(17000)) b8(.clk(clk),.enable(enable),.rst(rst),.out(response[7]),.challenge({challenge[7],challenge[0],challenge[1]}));
endmodule
