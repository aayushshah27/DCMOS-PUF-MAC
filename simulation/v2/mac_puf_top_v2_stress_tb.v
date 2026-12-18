
`timescale 1ns/1ps

module mac_puf_top_v2_stress_tb;

    reg clk;
    reg shadow_clk;
    reg rst;
    reg en;

    reg signed [7:0] a;
    reg signed [7:0] b;

    wire signed [23:0] acc;
    wire signed [23:0] shadow_acc;

    wire [23:0] error_vector;
    wire error_flag;

    reg signed [23:0] ref_acc;
    reg signed [31:0] expected_wide;

    integer errors;
    integer cycles;
    integer i;

    integer seed;

    // DUT
    mac_puf_top_v2 dut (
        .clk(clk),
        .shadow_clk(shadow_clk),
        .rst(rst),
        .en(en),
        .a(a),
        .b(b),
        .acc(acc),
        .shadow_acc(shadow_acc),
        .error_vector(error_vector),
        .error_flag(error_flag)
    );

    // Main clock: 8 ns period
    initial begin
        clk = 0;
        forever #4 clk = ~clk;
    end

    // Shadow clock: 8 ns period, delayed by 1 ns
    initial begin
        shadow_clk = 0;
        #1;
        forever #4 shadow_clk = ~shadow_clk;
    end

    // ----------------------------------------
    // Main test sequence
    // ----------------------------------------

    initial begin

        errors = 0;
        cycles = 0;
        ref_acc = 0;
        expected_wide = 0;
        seed = 12345;

        rst = 1;
        en = 0;
        a = 0;
        b = 0;

        // Release reset
        #2;
        rst = 0;

        // ------------------------------------
        // TEST 1: Boundary operand combinations
        // ------------------------------------

        $display("");
        $display("TEST 1: Boundary operand testing");

        run_cycle( 127,  127, 1);
        run_cycle(-128,  127, 1);
        run_cycle(-128, -128, 1);
        run_cycle( 127,   -1, 1);
        run_cycle(   0,  127, 1);
        run_cycle(   1,    1, 1);
        run_cycle(  -1,   -1, 1);
        run_cycle(  64,    2, 1);

        // ------------------------------------
        // TEST 2: Enable disabled
        // ------------------------------------

        $display("");
        $display("TEST 2: Enable testing");

        run_cycle(100, 100, 0);
        run_cycle(-128, -128, 0);
        run_cycle(127, 127, 0);

        // ------------------------------------
        // TEST 3: Accumulator overflow
        // 521 * (127 * 127)
        // ------------------------------------

        $display("");
        $display("TEST 3: Accumulator overflow testing");

        reset_dut();

        for (i = 0; i < 521; i = i + 1)
            run_cycle(127, 127, 1);

        $display(
            "Overflow test completed | Reference accumulator=%0d",
            ref_acc
        );

        // ------------------------------------
        // TEST 4: Reset recovery
        // ------------------------------------

        $display("");
        $display("TEST 4: Reset recovery");

        reset_dut();

        run_cycle(7, 6, 1);
        run_cycle(-2, 5, 1);

        // ------------------------------------
        // TEST 5: 100 randomized operations
        // ------------------------------------

        $display("");
        $display("TEST 5: 100 randomized MAC operations");

        reset_dut();

        for (i = 0; i < 100; i = i + 1) begin

            a = $random(seed);
            b = $random(seed);

            // Approximately 80% enabled operations
            if ((i % 5) == 0)
                en = 0;
            else
                en = 1;

            run_cycle(a, b, en);

        end

        // ------------------------------------
        // FINAL SUMMARY
        // ------------------------------------

        $display("");
        $display("========================================");
        $display("       V2 STRESS TEST SUMMARY");
        $display("========================================");

        $display("Total MAC cycles : %0d", cycles);
        $display("Total errors     : %0d", errors);

        if (errors == 0)
            $display("ALL V2 STRESS TESTS PASSED");
        else
            $display("V2 STRESS TESTS FAILED");

        $display("========================================");

        $finish;
    end

    // ----------------------------------------
    // One MAC cycle and two output checks
    // ----------------------------------------

    task run_cycle;
        input signed [7:0] operand_a;
        input signed [7:0] operand_b;
        input enable_value;

        begin

            // Change inputs after previous shadow capture
            @(negedge shadow_clk);

            a = operand_a;
            b = operand_b;
            en = enable_value;

            // Independent reference model
            if (enable_value) begin
                expected_wide =
                    ref_acc + (operand_a * operand_b);

                // Keep only 24 accumulator bits
                ref_acc = expected_wide[23:0];
            end

            // Main register capture
            @(posedge clk);
            #0.1;

            cycles = cycles + 1;

            if (acc !== ref_acc) begin
                errors = errors + 1;

                $display(
                    "MAIN FAIL | Cycle=%0d A=%0d B=%0d EN=%b Expected=%0d Actual=%0d",
                    cycles, operand_a, operand_b,
                    enable_value, ref_acc, acc
                );
            end

            // Shadow register capture
            @(posedge shadow_clk);
            #0.1;

            if (shadow_acc !== ref_acc) begin
                errors = errors + 1;

                $display(
                    "SHADOW FAIL | Cycle=%0d Expected=%0d Actual=%0d",
                    cycles, ref_acc, shadow_acc
                );
            end

            if (error_flag !== 1'b0) begin
                errors = errors + 1;

                $display(
                    "ERROR FLAG FAIL | Cycle=%0d Error vector=%h",
                    cycles, error_vector
                );
            end

        end
    endtask

    // ----------------------------------------
    // Asynchronous reset task
    // ----------------------------------------

    task reset_dut;
        begin

            // Disable before resetting
            @(negedge shadow_clk);

            en = 0;
            rst = 1;

            #0.2;

            ref_acc = 0;
            expected_wide = 0;

            if ((acc !== 24'sd0) ||
                (shadow_acc !== 24'sd0)) begin

                errors = errors + 1;

                $display("RESET FAIL | Registers did not clear");

            end
            else begin

                $display("PASS | Asynchronous reset");

            end

            // Release reset with MAC disabled
            rst = 0;
            en = 0;

        end
    endtask

    // ----------------------------------------
    // Waveform generation
    // ----------------------------------------

    initial begin
        $dumpfile("simulation/v2/mac_puf_top_v2_stress.vcd");
        $dumpvars(0, mac_puf_top_v2_stress_tb);
    end

endmodule
