`timescale 1ns/1ps
// V4 shared-datapath MAC-PUF behavioral experiment.
// One combinational MAC result is sampled by an earlier shadow edge and
// subsequently committed by the authoritative main-clock register.
module mac_puf_top_v4 #(
    parameter integer WIDTH = 24
)(
    input  wire                    clk,
    input  wire                    shadow_clk,
    input  wire                    rst,
    input  wire                    en,
    input  wire signed [7:0]       a,
    input  wire signed [7:0]       b,
    output reg  signed [WIDTH-1:0] acc,
    output reg  signed [WIDTH-1:0] shadow_acc,
    output wire [WIDTH-1:0]        error_vector,
    output wire                    error_flag,
    output reg                     shadow_valid,
    output wire                    compare_valid
);
    // Experiment: preserve one combinational result at the hierarchy boundary.
    (* DONT_TOUCH = "yes" *) wire signed [WIDTH-1:0] next_acc;
    (* KEEP_HIERARCHY = "yes" *) shared_sum #(.WIDTH(WIDTH)) arithmetic (
        .a(a), .b(b), .en(en), .acc(acc), .next_acc(next_acc)
    );
    // Authoritative functional state: shadow path never feeds this register.
    always @(posedge clk or posedge rst) begin
        if (rst)
            acc <= {WIDTH{1'b0}};
        else
            acc <= next_acc;
    end

    // Observational early sample of the same combinational transaction.
    // shadow_clk must rise between the preceding main edge and the main edge
    // that commits this transaction. Inputs remain stable across both edges.
    always @(posedge shadow_clk or posedge rst) begin
        if (rst) begin
            shadow_acc <= {WIDTH{1'b0}};
            shadow_valid <= 1'b0;
        end else begin
            shadow_acc <= next_acc;
            shadow_valid <= 1'b1;
        end
    end

    // Track whether the main edge has committed the transaction most recently
    // sampled by the shadow register. This avoids multiple procedural drivers.
    reg shadow_epoch;
    reg main_epoch;
    always @(posedge shadow_clk or posedge rst) begin
        if (rst)
            shadow_epoch <= 1'b0;
        else
            shadow_epoch <= ~shadow_epoch;
    end
    always @(posedge clk or posedge rst) begin
        if (rst)
            main_epoch <= 1'b0;
        else
            main_epoch <= shadow_epoch;
    end

    assign compare_valid = shadow_valid & (main_epoch == shadow_epoch);
    assign error_vector = acc ^ shadow_acc;
    assign error_flag = |error_vector;
endmodule

module shared_sum #(parameter integer WIDTH=24) (
    input wire signed [7:0] a, b,
    input wire en,
    input wire signed [WIDTH-1:0] acc,
    output wire signed [WIDTH-1:0] next_acc
);
    wire signed [15:0] product = a * b;
    wire signed [WIDTH-1:0] product_ext = {{(WIDTH-16){product[15]}}, product};
    assign next_acc = en ? (acc + product_ext) : acc;
endmodule
