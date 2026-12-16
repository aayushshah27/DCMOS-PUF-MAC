`timescale 1ns/1ps

module phase_sweep_2d_tb;

    reg [23:0] data_in;
    reg [23:0] delayed_data;

    reg [23:0] main_data;
    reg [23:0] shadow_data;

    integer delay_value;
    integer d;
    integer p;

    // Simulation-only configurable propagation delay.
    always @(data_in) begin
        #(delay_value);
        delayed_data = data_in;
    end

    initial begin
        data_in = 0;
        delayed_data = 0;
        main_data = 0;
        shadow_data = 0;
        delay_value = 1;

        $dumpfile("simulation/phase_sweep_2d.vcd");
        $dumpvars(0, phase_sweep_2d_tb);

        $display("");
        $display("======================================================");
        $display("             TWO-DIMENSIONAL PHASE SWEEP");
        $display("======================================================");
        $display("Delay | Phase | Main Data | Shadow Data | Result");
        $display("------------------------------------------------------");

        // Sweep data-path delay from 1 ns to 8 ns.
        for (d = 1; d <= 8; d = d + 1) begin

            // Sweep shadow phase from 1 ns to 9 ns.
            for (p = 1; p <= 9; p = p + 1) begin

                data_in = 0;
                main_data = 0;
                shadow_data = 0;

                // Allow the previous data value to settle.
                #10;

                delay_value = d;

                // Data transition at 0.5 ns.
                #0.5;
                data_in = 24'h000055;

                // Main capture at 5 ns after transition.
                #4.5;
                main_data = delayed_data;

                // Shadow capture at 5 + phase ns.
                #(p);
                shadow_data = delayed_data;

                #0.1;

                if (main_data == shadow_data)
                    $display("  %0d   |   %0d   |  %h  |    %h    | MATCH",
                             d, p, main_data, shadow_data);
                else
                    $display("  %0d   |   %0d   |  %h  |    %h    | MISMATCH",
                             d, p, main_data, shadow_data);

            end
        end

        $display("------------------------------------------------------");
        $display("TWO-DIMENSIONAL SWEEP COMPLETED");
        $display("======================================================");

        $finish;
    end

endmodule
