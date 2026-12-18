`timescale 1ns/1ps

module mac_puf_top_v2 #(
    parameter WIDTH = 24
)(
    input  wire               clk,
    input  wire               shadow_clk,
    input  wire               rst,
    input  wire               en,

    input  wire signed [7:0]  a,
    input  wire signed [7:0]  b,

    output reg  signed [WIDTH-1:0] acc,
    output reg  signed [WIDTH-1:0] shadow_acc,

    output wire [WIDTH-1:0] error_vector,
    output wire error_flag
);

    // Stable feedback state.
    // It is updated only after shadow sampling.
    reg signed [WIDTH-1:0] acc_state;

    wire signed [15:0] product;
    wire signed [WIDTH-1:0] product_extended;
    wire signed [WIDTH-1:0] next_acc;

    // Signed multiplication
    assign product = a * b;

    // Sign extension to accumulator width
    assign product_extended =
        {{(WIDTH-16){product[15]}}, product};

    // Combinational MAC result based on stable feedback state
    assign next_acc = en
                    ? (acc_state + product_extended)
                    : acc_state;

    // Main register captures the MAC result
    always @(posedge clk or posedge rst) begin
        if (rst)
            acc <= {WIDTH{1'b0}};
        else
            acc <= next_acc;
    end

    // Shadow register captures the same intended result
    always @(posedge shadow_clk or posedge rst) begin
        if (rst) begin
            shadow_acc <= {WIDTH{1'b0}};
            acc_state  <= {WIDTH{1'b0}};
        end
        else begin
            shadow_acc <= next_acc;
            acc_state  <= next_acc;
        end
    end

    // Compare main and shadow results
    assign error_vector = acc ^ shadow_acc;
    assign error_flag   = |error_vector;

endmodule