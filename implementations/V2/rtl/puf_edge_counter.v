
`timescale 1ns/1ps

module puf_edge_counter #(
    parameter integer W = 24
)(
    input wire osc,
    input wire clear,
    output reg [W-1:0] count = 0,
    output reg overflow = 0
);

    localparam integer SEG = 8;
    localparam integer NUM_SEG = (W + SEG - 1) / SEG;

    genvar g;

    generate
        for (g = 0; g < NUM_SEG; g = g + 1) begin : segments

            localparam integer BASE = g * SEG;
            localparam integer SW =
                (W - BASE >= SEG) ? SEG : (W - BASE);

            if (g == 0) begin : low_segment

                always @(posedge osc or posedge clear) begin
                    if (clear)
                        count[BASE +: SW] <= 0;
                    else
                        count[BASE +: SW] <=
                            count[BASE +: SW] + 1'b1;
                end

            end else begin : upper_segment

                always @(posedge osc or posedge clear) begin
                    if (clear)
                        count[BASE +: SW] <= 0;
                    else if (&count[BASE-1:0])
                        count[BASE +: SW] <=
                            count[BASE +: SW] + 1'b1;
                end

            end
        end
    endgenerate

    always @(posedge osc or posedge clear) begin
        if (clear)
            overflow <= 0;
        else if (&count)
            overflow <= 1'b1;
    end

endmodule
