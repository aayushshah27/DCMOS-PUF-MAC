`timescale 1ns/1ps
module mac_puf_array_v4 #(
    parameter integer NUM_MACS = 4,
    parameter integer WIDTH = 24
)(
    input  wire                         clk,
    input  wire                         shadow_clk,
    input  wire                         rst,
    input  wire [NUM_MACS-1:0]          en_bus,
    input  wire [NUM_MACS*8-1:0]        a_bus,
    input  wire [NUM_MACS*8-1:0]        b_bus,
    output wire [NUM_MACS*WIDTH-1:0]    acc_bus,
    output wire [NUM_MACS*WIDTH-1:0]    shadow_acc_bus,
    output wire [NUM_MACS*WIDTH-1:0]    error_vector_bus,
    output wire [NUM_MACS-1:0]          error_flag_bus,
    output wire [NUM_MACS-1:0]          shadow_valid_bus,
    output wire [NUM_MACS-1:0]          compare_valid_bus
);
    genvar i;
    generate
        for (i = 0; i < NUM_MACS; i = i + 1) begin : gen_mac
            wire signed [7:0] a_i;
            wire signed [7:0] b_i;
            assign a_i = a_bus[i*8 +: 8];
            assign b_i = b_bus[i*8 +: 8];

            mac_puf_top_v4 #(.WIDTH(WIDTH)) u_mac (
                .clk(clk),
                .shadow_clk(shadow_clk),
                .rst(rst),
                .en(en_bus[i]),
                .a(a_i),
                .b(b_i),
                .acc(acc_bus[i*WIDTH +: WIDTH]),
                .shadow_acc(shadow_acc_bus[i*WIDTH +: WIDTH]),
                .error_vector(error_vector_bus[i*WIDTH +: WIDTH]),
                .error_flag(error_flag_bus[i]),
                .shadow_valid(shadow_valid_bus[i]),
                .compare_valid(compare_valid_bus[i])
            );
        end
    endgenerate
endmodule
