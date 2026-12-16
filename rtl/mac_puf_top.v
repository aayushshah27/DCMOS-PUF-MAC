module mac_puf_top (
    input  wire               clk,
    input  wire               shadow_clk,
    input  wire               rst,
    input  wire               en,

    input  wire signed [7:0]  a,
    input  wire signed [7:0]  b,

    output reg  signed [23:0] acc,
    output reg  signed [23:0] shadow_acc,

    output wire [23:0]        error_vector,
    output wire               error_flag
);

    wire signed [15:0] product;
    wire signed [23:0] product_extended;
    wire signed [23:0] next_acc;

    assign product = a * b;

    assign product_extended = {
        {8{product[15]}}, product
    };

    // Combinational next-state calculation.
    assign next_acc = en ? (acc + product_extended) : acc;

    // Main MAC register.
    always @(posedge clk or posedge rst) begin
        if (rst)
            acc <= 24'sd0;
        else
            acc <= next_acc;
    end

    // Shadow register samples the same next-state data.
    always @(posedge shadow_clk or posedge rst) begin
        if (rst)
            shadow_acc <= 24'sd0;
        else
            shadow_acc <= next_acc;
    end

    // Compare the two captured results.
    assign error_vector = acc ^ shadow_acc;
    assign error_flag = |error_vector;

endmodule
