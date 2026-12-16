`timescale 1ps/1ps

module mac_operand_timing_tb;

    reg signed [7:0] a;
    reg signed [7:0] b;

    reg [23:0] accumulator;
    reg [15:0] product;
    reg [23:0] product_extended;
    reg [23:0] next_acc;

    reg [23:0] source_result;
    reg [23:0] delayed_result;

    reg [23:0] main_data;
    reg [23:0] shadow_data;

    integer vector_id;
    integer phase_step;
    integer phase_ps;
    integer carry_span;
    integer path_delay_ps;
    integer arrival_ps;
    integer mismatch;
    integer fd;

    // Estimate the longest carry propagation sequence.
    function integer calc_carry_span;
        input [23:0] x;
        input [23:0] y;

        integer i;
        integer run_length;
        integer max_length;

        reg carry_bit;
        reg propagate_bit;
        reg generate_bit;

        begin
            carry_bit = 0;
            run_length = 0;
            max_length = 0;

            for (i = 0; i < 24; i = i + 1) begin

                propagate_bit = x[i] ^ y[i];
                generate_bit = x[i] & y[i];

                if (generate_bit)
                    run_length = 1;
                else if (propagate_bit && carry_bit)
                    run_length = run_length + 1;
                else
                    run_length = 0;

                if (run_length > max_length)
                    max_length = run_length;

                carry_bit = generate_bit |
                            (propagate_bit & carry_bit);
            end

            calc_carry_span = max_length;
        end
    endfunction

    initial begin

        fd = $fopen(
            "simulation/mac_operand_timing_results.csv", "w"
        );

        if (fd == 0) begin
            $display("ERROR: Could not open CSV.");
            $finish;
        end

        $dumpfile("simulation/mac_operand_timing.vcd");
        $dumpvars(0, mac_operand_timing_tb);

        $fdisplay(fd,
            "vector_id,accumulator,carry_span,path_delay_ps,arrival_ps,shadow_phase_ps,main_data,shadow_data,mismatch"
        );

        $display("");
        $display("==========================================================");
        $display("       OPERAND-DEPENDENT MAC TIMING EXPERIMENT");
        $display("==========================================================");
        $display("Main clock period: 8000 ps (125 MHz)");
        $display("Shadow phase range: 500 ps to 3000 ps");
        $display("----------------------------------------------------------");

        a = 8'sd1;
        b = 8'sd1;

        for (vector_id = 0; vector_id < 6; vector_id = vector_id + 1) begin

            // Different accumulator patterns.
            case (vector_id)
                0: accumulator = 24'h00000F;
                1: accumulator = 24'h0000FF;
                2: accumulator = 24'h000FFF;
                3: accumulator = 24'h00FFFF;
                4: accumulator = 24'h0FFFFF;
                5: accumulator = 24'h7FFFFF;
            endcase

            // Actual signed MAC arithmetic.
            product = a * b;
            product_extended = {{8{product[15]}}, product};
            next_acc = accumulator + product_extended;

            // Arithmetic carry-chain proxy.
            carry_span = calc_carry_span(
                accumulator, product_extended
            );

            // Illustrative delay model, NOT measured FPGA delay.
            path_delay_ps = 4600 + (180 * carry_span);

            $display("");
            $display(
                "Vector %0d | Acc=%h | Carry span=%0d | Delay=%0d ps",
                vector_id, accumulator, carry_span, path_delay_ps
            );

            for (phase_step = 1; phase_step <= 6; phase_step = phase_step + 1) begin

                phase_ps = phase_step * 500;

                source_result = 0;
                delayed_result = 0;
                main_data = 0;
                shadow_data = 0;

                // Allow the previous trial to settle.
                #10000;

                fork
                    begin
                        // Input result transition at 500 ps.
                        #500;
                        source_result = next_acc;

                        // Operand-dependent propagation delay.
                        #(path_delay_ps);
                        delayed_result = source_result;
                    end

                    begin
                        // Main capture at 8 ns.
                        #8000;
                        main_data = delayed_result;
                    end

                    begin
                        // Shadow capture at 8 ns + phase.
                        #(8000 + phase_ps);
                        shadow_data = delayed_result;
                    end
                join

                arrival_ps = 500 + path_delay_ps;

                mismatch = (main_data != shadow_data);

                $display(
                    "Phase=%0d ps | Main=%h | Shadow=%h | Mismatch=%0d",
                    phase_ps, main_data, shadow_data, mismatch
                );

                $fdisplay(fd,
                    "%0d,%h,%0d,%0d,%0d,%0d,%h,%h,%0d",
                    vector_id,
                    accumulator,
                    carry_span,
                    path_delay_ps,
                    arrival_ps,
                    phase_ps,
                    main_data,
                    shadow_data,
                    mismatch
                );

            end
        end

        $fclose(fd);

        $display("");
        $display("==========================================================");
        $display("OPERAND-DEPENDENT EXPERIMENT COMPLETED");
        $display("36 combinations saved to CSV.");
        $display("==========================================================");

        $finish;

    end

endmodule
