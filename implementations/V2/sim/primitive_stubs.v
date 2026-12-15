`timescale 1ns/1ps
// ELABORATION ONLY. Never use these substitutes in Vivado hardware builds.
module LUT1 #(parameter [1:0] INIT=0)(input I0,output O);
assign O=INIT[I0]; endmodule
module LUT2 #(parameter [3:0] INIT=0)(input I0,I1,output O);
assign O=INIT[{I1,I0}]; endmodule
module LUT3 #(parameter [7:0] INIT=0)(input I0,I1,I2,output O);
assign O=INIT[{I2,I1,I0}]; endmodule
module puf_vio(input clk,input [7:0] probe_in0,probe_in1,probe_in2,
input probe_in3,probe_in4,input [7:0] probe_in5,
input [191:0] probe_in6,probe_in7,
output probe_out0,probe_out1,output [7:0] probe_out2);
assign probe_out0=1; assign probe_out1=0; assign probe_out2=0;
endmodule
