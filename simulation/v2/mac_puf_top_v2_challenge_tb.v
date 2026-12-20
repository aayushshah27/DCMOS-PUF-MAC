
`timescale 1ns/1ps

module mac_puf_top_v2_challenge_tb;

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

    reg signed [23:0] expected_acc;

    integer total_ops;
    integer main_checks;
    integer shadow_checks;
    integer error_checks;
    integer failures;

    integer i;
    integer sequence_index;

    // DUT
    mac_puf_top_v2 #(
        .WIDTH(24)
    ) dut (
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

    // Main clock: 125 MHz, 8 ns period
    initial begin
        clk = 1'b0;
        forever #4 clk = ~clk;
    end

    // Shadow clock: 1 ns phase delay
    initial begin
        shadow_clk = 1'b0;
        #1;
        forever #4 shadow_clk = ~shadow_clk;
    end

    // Apply one MAC operation and verify both samples.
    task automatic apply_mac;
        input integer av;
        input integer bv;
        input integer enable_value;
        input [8*24-1:0] tag;

        begin
            // Change inputs after the previous shadow edge.
            @(negedge shadow_clk);

            a = av;
            b = bv;
            en = enable_value;

            if (enable_value != 0)
                expected_acc = expected_acc + (av * bv);

            // Main sample
            @(posedge clk);
            #0.1;

            main_checks = main_checks + 1;

            if (acc !== expected_acc) begin
                failures = failures + 1;
                $display(
                    "MAIN ERROR [%0s]: expected=%0d actual=%0d",
                    tag, expected_acc, acc
                );
            end

            // Shadow sample
            @(posedge shadow_clk);
            #0.1;

            shadow_checks = shadow_checks + 1;

            if (shadow_acc !== expected_acc) begin
                failures = failures + 1;
                $display(
                    "SHADOW ERROR [%0s]: expected=%0d actual=%0d",
                    tag, expected_acc, shadow_acc
                );
            end

            error_checks = error_checks + 1;

            if ((error_vector !== 24'd0) ||
                (error_flag !== 1'b0)) begin

                failures = failures + 1;

                $display(
                    "ERROR FLAG [%0s]: vector=%h flag=%b",
                    tag, error_vector, error_flag
                );
            end

            total_ops = total_ops + 1;
        end
    endtask

    // Reset the DUT and reference model.
    task automatic reset_case;
        begin
            rst = 1'b1;
            en = 1'b0;
            a = 0;
            b = 0;

            #1;

            expected_acc = 24'sd0;

            rst = 1'b0;
        end
    endtask

    // Reach the maximum positive 24-bit accumulator value:
    // 520*(127*127) + (127*12) + (1*3)
    // = 8,388,607 = 0x7FFFFF
    task automatic preload_max;
        integer k;

        begin
            for (k = 0; k < 520; k = k + 1)
                apply_mac(127, 127, 1, "PRELOAD");

            apply_mac(127, 12, 1, "PRELOAD");
            apply_mac(1, 3, 1, "PRELOAD");

            if (expected_acc !== 24'sh7FFFFF) begin
                failures = failures + 1;
                $display(
                    "PRELOAD ERROR: expected 7FFFFF, got %h",
                    expected_acc
                );
            end
        end
    endtask

    // Main test sequence
    initial begin

        rst = 1'b1;
        en = 1'b0;
        a = 0;
        b = 0;

        expected_acc = 0;

        total_ops = 0;
        main_checks = 0;
        shadow_checks = 0;
        error_checks = 0;
        failures = 0;

        $dumpfile("simulation/v2/mac_puf_top_v2_challenge.vcd");
        $dumpvars(0, mac_puf_top_v2_challenge_tb);

        #2;
        rst = 1'b0;

        $display("");
        $display("========================================");
        $display(" V2 MAC-PUF CHALLENGE VERIFICATION");
        $display("========================================");

        // ====================================
        // MODE A: SINGLE-OPERATION CHALLENGES
        // ====================================

        $display("");
        $display("MODE A: SINGLE-OPERATION TESTS");

        // P1: Maximum positive accumulator, positive operands
        $display("Running P1...");
        reset_case;
        preload_max;
        apply_mac(127, 127, 1, "P1");

        // P2: Maximum positive accumulator, alternate operands
        $display("Running P2...");
        reset_case;
        preload_max;
        apply_mac(85, 85, 1, "P2");

        // P3: Negative operand boundary
        $display("Running P3...");
        reset_case;
        apply_mac(-128, 127, 1, "P3");

        // P4: Positive and negative operands
        $display("Running P4...");
        reset_case;
        apply_mac(127, -1, 1, "P4");

        // P5: Same operands with a different initial accumulator
        $display("Running P5...");
        reset_case;
        apply_mac(1, 15, 1, "PRELOAD_P5");
        apply_mac(127, -1, 1, "P5");

        // ====================================
        // MODE B: SEQUENTIAL WORKLOAD
        // ====================================

        $display("");
        $display("MODE B: SEQUENTIAL MAC WORKLOAD");

        reset_case;

        for (sequence_index = 0;
             sequence_index < 10;
             sequence_index = sequence_index + 1) begin

            apply_mac(127, 127, 1, "SEQ_P1");
            apply_mac(85, 85, 1, "SEQ_P2");
            apply_mac(-128, 127, 1, "SEQ_P3");
            apply_mac(127, -1, 1, "SEQ_P4");
            apply_mac(127, -1, 1, "SEQ_P5");

        end

        // ====================================
        // FINAL SUMMARY
        // ====================================

        $display("");
        $display("========================================");
        $display(" CHALLENGE TEST SUMMARY");
        $display("========================================");

        $display("Total MAC operations : %0d", total_ops);
        $display("Main checks          : %0d", main_checks);
        $display("Shadow checks        : %0d", shadow_checks);
        $display("Error-vector checks  : %0d", error_checks);
        $display("Total failures       : %0d", failures);

        if (failures == 0) begin
            $display("");
            $display("ALL CHALLENGE TESTS PASSED");
        end
        else begin
            $display("");
            $display("CHALLENGE TESTS FAILED");
        end

        $display("========================================");

        $finish;
    end

endmodule
