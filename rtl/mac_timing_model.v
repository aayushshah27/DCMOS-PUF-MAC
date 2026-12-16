`timescale 1ns/1ps

module mac_timing_model #(
    parameter WIDTH = 24,
    parameter integer DATA_DELAY = 1
)(
    input wire [WIDTH-1:0] data_in,
    output wire [WIDTH-1:0] delayed_data
);

    // Simulation-only propagation delay.
    assign #(DATA_DELAY) delayed_data = data_in;

endmodule
