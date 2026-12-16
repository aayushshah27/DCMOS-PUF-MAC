
module mac_unit (
    input  wire               clk,
    input  wire               rst,
    input  wire               en,

    input  wire signed [7:0]  a,
    input  wire signed [7:0]  b,

    output reg  signed [23:0] acc
);

    // Signed multiplication: 8-bit x 8-bit = 16-bit
    wire signed [15:0] product;

    assign product = a * b;

    // Sign-extend product to 24 bits
    wire signed [23:0] product_extended;

    assign product_extended = {{8{product[15]}}, product};

    // Accumulate on every enabled clock edge
    always @(posedge clk or posedge rst) begin
        if (rst)
            acc <= 24'sd0;
        else if (en)
            acc <= acc + product_extended;
    end

endmodule
