`timescale 1ns/1ps

// Transaction-aligned MAC-PUF architecture.
// Main accumulator is the only authoritative feedback state.
// At each main edge, the pre-edge accumulator and operands are snapshotted.
// The shadow replica recomputes that same transaction and captures on shadow_clk.
// This is a behavioral architecture candidate, not physical Razor validation.
module mac_puf_top_v3 #(
    parameter integer WIDTH = 24
)(
    input  wire                       clk,
    input  wire                       shadow_clk,
    input  wire                       rst,
    input  wire                       en,
    input  wire signed [7:0]          a,
    input  wire signed [7:0]          b,
    output reg signed [WIDTH-1:0]     acc,
    output reg signed [WIDTH-1:0]     shadow_acc,
    output wire [WIDTH-1:0]           error_vector,
    output wire                       error_flag,
    output reg                        shadow_valid
);
    wire signed [15:0] main_product;
    wire signed [WIDTH-1:0] main_product_ext;
    wire signed [WIDTH-1:0] main_next_acc;

    assign main_product = a * b;
    assign main_product_ext = {{(WIDTH-16){main_product[15]}}, main_product};
    assign main_next_acc = en ? (acc + main_product_ext) : acc;

    // Snapshot the PRE-edge state and the operands for this exact transaction.
    reg signed [WIDTH-1:0] acc_snapshot;
    reg signed [7:0] a_snapshot;
    reg signed [7:0] b_snapshot;
    reg en_snapshot;

    // Independent shadow arithmetic replica. No feedback to acc.
    wire signed [15:0] shadow_product;
    wire signed [WIDTH-1:0] shadow_product_ext;
    wire signed [WIDTH-1:0] shadow_next_acc;

    assign shadow_product = a_snapshot * b_snapshot;
    assign shadow_product_ext = {{(WIDTH-16){shadow_product[15]}}, shadow_product};
    assign shadow_next_acc = en_snapshot ?
                             (acc_snapshot + shadow_product_ext) : acc_snapshot;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            acc          <= {WIDTH{1'b0}};
            acc_snapshot <= {WIDTH{1'b0}};
            a_snapshot   <= 8'sd0;
            b_snapshot   <= 8'sd0;
            en_snapshot  <= 1'b0;
        end else begin
            acc          <= main_next_acc;
            acc_snapshot <= acc;
            a_snapshot   <= a;
            b_snapshot   <= b;
            en_snapshot  <= en;
        end
    end

    always @(posedge shadow_clk or posedge rst) begin
        if (rst) begin
            shadow_acc  <= {WIDTH{1'b0}};
            shadow_valid <= 1'b0;
        end else begin
            shadow_acc  <= shadow_next_acc;
            shadow_valid <= 1'b1;
        end
    end

    assign error_vector = acc ^ shadow_acc;
    assign error_flag = |error_vector;
endmodule
