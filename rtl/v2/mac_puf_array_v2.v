
`timescale 1ns/1ps

module mac_puf_array_v2 #(
    parameter NUM_MACS = 4,
    parameter WIDTH = 24
)(
    input wire clk,
    input wire shadow_clk,
    input wire rst,

    input wire [NUM_MACS-1:0] en,

    input wire [NUM_MACS*8-1:0] a_bus,
    input wire [NUM_MACS*8-1:0] b_bus,

    output wire [NUM_MACS*WIDTH-1:0] acc_bus,
    output wire [NUM_MACS*WIDTH-1:0] shadow_acc_bus,

    output wire [NUM_MACS*WIDTH-1:0] error_vector_bus,
    output wire [NUM_MACS-1:0] error_flag_bus
);

    genvar i;

    generate
        for (i = 0; i < NUM_MACS; i = i + 1) begin : MAC_INST

            wire signed [7:0] operand_a;
            wire signed [7:0] operand_b;

            assign operand_a = a_bus[i*8 +: 8];
            assign operand_b = b_bus[i*8 +: 8];

            mac_puf_top_v2 #(
                .WIDTH(WIDTH)
            ) mac_instance (
                .clk(clk),
                .shadow_clk(shadow_clk),
                .rst(rst),
                .en(en[i]),
                .a(operand_a),
                .b(operand_b),
                .acc(acc_bus[i*WIDTH +: WIDTH]),
                .shadow_acc(shadow_acc_bus[i*WIDTH +: WIDTH]),
                .error_vector(error_vector_bus[i*WIDTH +: WIDTH]),
                .error_flag(error_flag_bus[i])
            );

        end
    endgenerate

endmodule
