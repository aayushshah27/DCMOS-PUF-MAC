`timescale 1ns/1ps

module phase_sweep_tb;

    reg [23:0] data_in;
    wire [23:0] delayed_data;

    reg [23:0] main_data;
    reg [23:0] shadow_data;

    reg main_clk;
    reg shadow_clk;

    integer phase;
    integer delay_value;

    reg [23:0] captured_main;
    reg [23:0] captured_shadow;

    // Main reference clock: 10 ns period
    initial begin
        main_clk = 0;
        forever #5 main_clk = ~main_clk;
    end

    // Data delay model
    // Delay is selected through a parameter in each experiment.
    mac_timing_model #(
        .WIDTH(24),
        .DATA_DELAY(2)
    ) uut (
        .data_in(data_in),
        .delayed_data(delayed_data)
    );

    initial begin
        $dumpfile("simulation/phase_sweep.vcd");
        $dumpvars(0, phase_sweep_tb);

        $display("");
        $display("==============================================");
        $display("       SHADOW CAPTURE PHASE SWEEP");
        $display("==============================================");
        $display("Phase(ns) | Main Data | Shadow Data | Result");
        $display("----------------------------------------------");

        // Sweep shadow capture phase from 1 ns to 9 ns
        for (phase = 1; phase <= 9; phase = phase + 1) begin

            data_in = 24'h000000;
            main_data = 0;
            shadow_data = 0;

            // Apply new data at 4 ns
            #4;
            data_in = 24'h000055;

            // Main capture at 5 ns
            #1;
            main_data = delayed_data;

            // Shadow capture at selected phase
            if (phase > 5)
                #(phase - 5);
            else
                #0;

            shadow_data = delayed_data;

            #1;

            captured_main = main_data;
            captured_shadow = shadow_data;

            if (captured_main == captured_shadow)
                $display("    %0d      | %h | %h | MATCH",
                         phase, captured_main, captured_shadow);
            else
                $display("    %0d      | %h | %h | MISMATCH",
                         phase, captured_main, captured_shadow);

            // Allow the next experiment to start cleanly
            #10;
        end

        $display("----------------------------------------------");
        $display("PHASE SWEEP COMPLETED");
        $display("==============================================");

        $finish;
    end

endmodule
