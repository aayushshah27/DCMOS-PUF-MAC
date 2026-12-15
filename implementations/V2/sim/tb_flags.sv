`timescale 1ns/1ps
module tb_flags;
    reg clk=0; always #4 clk=~clk;
    reg reset=1,start=0;
    wire d0,d1,d2;wire [0:0] v0,v1,v2,o0,o1,o2;
    puf_core #(.N(1),.W(16),.WINDOW_CYCLES(128)) ties
      (.clk(clk),.reset(reset),.start(start),.challenge(8'b0),.done(d0),.valid(v0),.overflow(o0));
    puf_core #(.N(1),.W(16),.WINDOW_CYCLES(128)) stalled
      (.clk(clk),.reset(reset),.start(start),.challenge(8'b0),.done(d1),.valid(v1),.overflow(o1));
    puf_core #(.N(1),.W(4),.WINDOW_CYCLES(128)) wraps
      (.clk(clk),.reset(reset),.start(start),.challenge(8'b0),.done(d2),.valid(v2),.overflow(o2));
    initial begin
        force ties.bit_cell[0].osc_b=ties.bit_cell[0].osc_a;
        force stalled.bit_cell[0].osc_a=1'b0;
        force stalled.bit_cell[0].osc_b=1'b0;
        repeat(4) @(negedge clk); reset=0;
        @(negedge clk);start=1;@(negedge clk);start=0;
        wait(d0 && d1 && d2);#1;
        if(v0!==0 || o0!==0) $fatal(1,"Tie not rejected");
        if(v1!==0 || o1!==0) $fatal(1,"Stall not rejected");
        if(v2!==0 || o2!==1) $fatal(1,"Wrap not rejected");
        $display("PASS: invalid flags for ties, stopped oscillators, overflow");$finish;
    end
    initial begin #100000; $fatal(1,"Flag test timeout");end
endmodule
