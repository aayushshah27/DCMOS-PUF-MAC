`timescale 1ns/1ps
// Uncalibrated delay injection. NOT FPGA physics or measurements.
module puf_delay_gate #(parameter integer ID=0, IS_AND=0)
(input wire a,b,output wire y);
    integer chip,env,trial,dummy;
    reg [31:0] h,j;
    real delay_ns,process_scale,condition_scale,noise_scale;
    function [31:0] mix(input [31:0] x);
        reg [31:0] t;
        begin
            t=x ^ (x>>16);t=t*32'h7feb352d;
            t=t^(t>>15);t=t*32'h846ca68b;mix=t^(t>>16);
        end
    endfunction
    initial begin
        chip=0;env=0;trial=0;
        dummy=$value$plusargs("CHIP=%d",chip);
        dummy=$value$plusargs("ENV=%d",env);
        dummy=$value$plusargs("TRIAL=%d",trial);
        h=mix(ID+32'h9e3779b9*chip);
        j=mix(h+trial*32'h85ebca6b+env*32'hc2b2ae35);
        process_scale=0.85+0.30*(h & 65535)/65535.0;
        condition_scale=1.0+0.015*env*(0.5+((h>>16)&255)/255.0);
        noise_scale=1.0+0.004*((j&65535)/65535.0-0.5);
        delay_ns=process_scale*condition_scale*noise_scale;
    end
    assign #(delay_ns) y=IS_AND ? (a & b) : ~a;
endmodule
