`timescale 1ps/1ps

module phase_sweep_robust_tb;

    reg [23:0] data_in;
    wire [23:0] delayed_bus [0:7];

    reg [23:0] main_data;
    reg [23:0] shadow_data;

    integer d;
    integer p;
    integer fd;
    integer mismatch;
    integer arrival_ps;
    integer main_capture_ps;
    integer shadow_capture_ps;

    genvar g;

    generate
        for (g = 0; g < 8; g = g + 1) begin : DELAY_BANK

            timing_delay_model #(
                .WIDTH(24),
                .DELAY_PS((g + 1) * 1000)
            ) delay_instance (
                .data_in(data_in),
                .delayed_data(delayed_bus[g])
            );

        end
    endgenerate

    initial begin

        data_in = 0;
        main_data = 0;
        shadow_data = 0;

        main_capture_ps = 5000;

        fd = $fopen("simulation/phase_sweep_results.csv", "w");

        if (fd == 0) begin
            $display("ERROR: Could not open CSV output file.");
            $finish;
        end

        $dumpfile("simulation/phase_sweep_robust.vcd");
        $dumpvars(0, phase_sweep_robust_tb);

        $fdisplay(fd,
            "delay_ps,shadow_phase_ps,arrival_ps,main_capture_ps,shadow_capture_ps,main_data,shadow_data,mismatch"
        );

        $display("");
        $display("======================================================");
        $display("           CORRECTED TWO-DIMENSIONAL SWEEP");
        $display("======================================================");
        $display("Delay | Phase | Arrival | Main | Shadow | Mismatch");
        $display("------------------------------------------------------");

        for (d = 0; d < 8; d = d + 1) begin

            for (p = 1; p <= 9; p = p + 1) begin

                data_in = 0;
                main_data = 0;
                shadow_data = 0;

                // Allow previous transitions to settle.
                #10000;

                // Three events scheduled from the same trial start:
                // Input transition:       500 ps
                // Main capture:           5000 ps
                // Shadow capture:         5000 + phase

                fork
                    begin
                        #500;
                        data_in = 24'h000055;
                    end

                    begin
                        #5000;
                        main_data = delayed_bus[d];
                    end

                    begin
                        #(5000 + (p * 1000));
                        shadow_data = delayed_bus[d];
                    end
                join

                arrival_ps = 500 + ((d + 1) * 1000);

                shadow_capture_ps = main_capture_ps + (p * 1000);

                mismatch = (main_data != shadow_data);

                $display(
                    " %0d ns | %0d ns | %0d ps | %h | %h | %0d",
                    d + 1, p, arrival_ps,
                    main_data, shadow_data, mismatch
                );

                $fdisplay(fd,
                    "%0d,%0d,%0d,%0d,%0d,%h,%h,%0d",
                    (d + 1) * 1000,
                    p * 1000,
                    arrival_ps,
                    main_capture_ps,
                    shadow_capture_ps,
                    main_data,
                    shadow_data,
                    mismatch
                );

            end
        end

        $fclose(fd);

        $display("------------------------------------------------------");
        $display("SWEEP COMPLETED");
        $display("72 combinations written to CSV.");
        $display("======================================================");

        $finish;

    end

endmodule
