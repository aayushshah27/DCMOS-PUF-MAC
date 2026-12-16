`timescale 1ns/1ps

module mac_timing_model_tb;

    reg [23:0] data_in;
    wire [23:0] delayed_data;

    reg [23:0] main_data;
    reg [23:0] shadow_data;

    reg main_clk;
    reg shadow_clk;

    parameter DATA_DELAY = 2;

    mac_timing_model #(
        .WIDTH(24),
        .DATA_DELAY(DATA_DELAY)
    ) uut (
        .data_in(data_in),
        .delayed_data(delayed_data)
    );

    // Main clock
    initial begin
        main_clk = 0;
        forever #5 main_clk = ~main_clk;
    end

    // Shadow clock: 2 ns after main clock
    initial begin
        shadow_clk = 0;
        #2;
        forever #5 shadow_clk = ~shadow_clk;
    end

    // Main register
    always @(posedge main_clk)
        main_data <= delayed_data;

    // Shadow register
    always @(posedge shadow_clk)
        shadow_data <= delayed_data;

    initial begin
        $dumpfile("simulation/mac_timing_model.vcd");
        $dumpvars(0, mac_timing_model_tb);

        data_in = 0;
        main_data = 0;
        shadow_data = 0;

        // Allow initial clocks to start
        #1;

        // Change data before the main sampling edge
        #2;
        data_in = 24'h000055;

        #10;

        $display("Main data   = %h", main_data);
        $display("Shadow data = %h", shadow_data);

        if (main_data == shadow_data)
            $display("PASS: Main and shadow captured matching data");
        else
            $display("INFO: Main and shadow captured different data");

        #10;
        $finish;
    end

endmodule
