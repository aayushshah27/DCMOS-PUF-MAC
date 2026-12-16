
module shadow_sampler #(
    parameter WIDTH = 24
)(
    input wire main_clk,
    input wire shadow_clk,
    input wire rst,

    input wire [WIDTH-1:0] data_in,

    output reg [WIDTH-1:0] main_data,
    output reg [WIDTH-1:0] shadow_data,

    output wire [WIDTH-1:0] error_vector,
    output wire error_flag
);

    // Main sampling flip-flop
    always @(posedge main_clk or posedge rst) begin
        if (rst)
            main_data <= {WIDTH{1'b0}};
        else
            main_data <= data_in;
    end

    // Shadow sampling flip-flop
    always @(posedge shadow_clk or posedge rst) begin
        if (rst)
            shadow_data <= {WIDTH{1'b0}};
        else
            shadow_data <= data_in;
    end

    // XOR comparison
    assign error_vector = main_data ^ shadow_data;

    // Detect any disagreement
    assign error_flag = |error_vector;

endmodule
