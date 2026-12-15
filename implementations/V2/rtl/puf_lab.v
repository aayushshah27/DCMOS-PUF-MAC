`timescale 1ns/1ps
// No PYNQ Linux/AXI image needed. Vivado VIO gives full challenge + counts via JTAG.
module puf_lab #(parameter integer CRO=1, WINDOW_CYCLES=12500)
(input wire clk, output wire [3:0] led);
    wire reset, start, busy, done;
    wire [7:0] challenge, response, valid, overflow, active;
    wire [191:0] ca, cb;
    puf_core #(.CRO(CRO),.N(8),.W(24),.WINDOW_CYCLES(WINDOW_CYCLES)) core
        (.clk(clk),.reset(reset),.start(start),.challenge(challenge),
         .busy(busy),.done(done),.response(response),.valid(valid),
         .overflow(overflow),.counts_a(ca),.counts_b(cb),.active_challenge(active));
    puf_vio vio(.clk(clk),
        .probe_in0(response),.probe_in1(valid),.probe_in2(overflow),
        .probe_in3(busy),.probe_in4(done),.probe_in5(active),
        .probe_in6(ca),.probe_in7(cb),
        .probe_out0(reset),.probe_out1(start),.probe_out2(challenge));
    assign led={done && (&valid),busy,response[1:0]};
endmodule
