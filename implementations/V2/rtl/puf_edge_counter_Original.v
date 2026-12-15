`timescale 1ns/1ps
// Clock is oscillator itself, not a sampled asynchronous level.
module puf_edge_counter #(parameter integer W=24)
(input wire osc, input wire clear, output reg [W-1:0] count=0,
 output reg overflow=0);
    always @(posedge osc or posedge clear) begin
        if (clear) begin count <= 0; overflow <= 0; end
        else begin
            count <= count + 1'b1;
            if (&count) overflow <= 1;
        end
    end
endmodule
