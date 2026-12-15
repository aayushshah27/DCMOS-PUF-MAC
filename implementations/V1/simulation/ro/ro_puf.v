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

// ------------------- ring oscillator (delay-injected) -------------------
// Delay injection: each of the 3 inverters is assigned a unique
// $random delay to emulate manufacturing variation. The RO's oscillation
// half-period equals the sum of its inverter delays, so its frequency is a
// device-specific function of those delays. One +seed = one chip; +temp adds
// a small per-inverter jitter to emulate temperature/voltage drift.
module ring_oscillator #(parameter integer BASE = 0) (input en, output reg out);
  localparam integer NINV = 3;
  integer sd, tp, i, id, base, jit, ss, ts, dmy, half;
  // avalanche mix so (seed,id) map to well-separated PRNG seeds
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
    half = 0;
    for (i=0; i<NINV; i=i+1) begin
      id   = BASE + i;
      ss   = mix(sd, id); dmy = $random(ss);      // discard first draw
      base = 5 + ({$random(ss)} % 45);            // nominal inverter delay 5..49
      if (tp != 0) begin                          // perturbed condition
        ts  = mix(mix(sd, id), tp*7919); dmy = $random(ts);
        jit = ({$random(ts)} % 7) - 3;            // +/-3 units of drift
        base = base + jit; if (base < 5) base = 5;
      end
      half = half + base;                         // half-period = sum of inverter delays
    end
    if (half < 1) half = 1;
  end
  // free-running while enabled; forced low and idle (no polling) while disabled
  always begin
    if (en) begin #(half) out = ~out; end
    else    begin out = 0; @(en); end
  end
endmodule

// ---- Support modules ----
module decoder4to16(input [3:0] inp, output reg [15:0] out);
  always @(*) begin out = 16'b0; out[inp] = 1'b1; end
endmodule

module mux16to1(input [15:0] in, input [3:0] sel, output reg out);
  always @(*) out = in[sel];
endmodule

module counter(input in, input clk, input rst, output reg [15:0] count);
  reg in_d;
  initial begin count = 0; in_d = 0; end
  always @(posedge clk or posedge rst)
    if (rst) begin count <= 0; in_d <= 0; end
    else begin in_d <= in; if (in==1'b1 && in_d==1'b0) count <= count + 1; end
endmodule

module comparator(input [15:0] c1, input [15:0] c2, output result);
  assign result = (c1 > c2) ? 1'b1 : 1'b0;
endmodule

// -------- one-bit RO-PUF block --------
// BASE gives every inverter in this block a globally-unique ID.
module one_bit_PUF #(parameter integer BASE = 0)
  (input [7:0] challenge, input clk, input reset, input en, output out);

  wire [3:0] sel1 = challenge[7:4];   // MSB half selects RO in array 1
  wire [3:0] sel2 = challenge[3:0];   // LSB half selects RO in array 2
  wire [15:0] en1, en2;               // decoder one-hot enables
  wire [15:0] ro1, ro2;               // RO outputs
  wire muxo1, muxo2;
  wire [15:0] cnt1, cnt2;

  decoder4to16 d1(.inp(sel1), .out(en1));
  decoder4to16 d2(.inp(sel2), .out(en2));

  genvar i;
  generate
    for (i=0;i<16;i=i+1) begin: arr1
      ring_oscillator #(.BASE(BASE + 0 + i*10)) ro (.en(en & en1[i]), .out(ro1[i]));
    end
    for (i=0;i<16;i=i+1) begin: arr2
      ring_oscillator #(.BASE(BASE + 500 + i*10)) ro (.en(en & en2[i]), .out(ro2[i]));
    end
  endgenerate

  mux16to1 m1(.in(ro1), .sel(sel1), .out(muxo1));
  mux16to1 m2(.in(ro2), .sel(sel2), .out(muxo2));
  counter  c1(.in(muxo1), .clk(clk), .rst(reset), .count(cnt1));
  counter  c2(.in(muxo2), .clk(clk), .rst(reset), .count(cnt2));
  comparator cmp(.c1(cnt1), .c2(cnt2), .result(out));
endmodule

// -------- full 8-bit RO-PUF: all blocks share challenge --------
module full_PUF(input [7:0] challenge, input clk, input reset, input en,
                output [7:0] response);
  genvar b;
  generate
    for (b=0;b<8;b=b+1) begin: blk
      one_bit_PUF #(.BASE(100000 + b*10000))
        u (.challenge(challenge), .clk(clk), .reset(reset), .en(en), .out(response[b]));
    end
  endgenerate
endmodule
