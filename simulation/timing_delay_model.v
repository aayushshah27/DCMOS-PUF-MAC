`timescale 1ps/1ps

module timing_delay_model #(
    parameter WIDTH = 24,
    parameter integer DELAY_PS = 1000
)(
    input wire [WIDTH-1:0] data_in,
    output wire [WIDTH-1:0] delayed_data
);

    // Inertial propagation delay.
    // Pulses shorter than the configured delay may be rejected.
    assign #(DELAY_PS) delayed_data = data_in;

endmodule
