
`timescale 1ns/1ps

module mac_unit_tb;

    // ==========================================
    // DUT INPUTS AND OUTPUTS
    // ==========================================

    reg clk;
    reg rst;
    reg en;

    reg signed [7:0] a;
    reg signed [7:0] b;

    wire signed [23:0] acc;

    // Reference model
    reg signed [23:0] expected;

    integer test_count;
    integer i;

    reg signed [23:0] model_acc;
    reg signed [15:0] model_product;

    reg signed [7:0] random_a;
    reg signed [7:0] random_b;

    // ==========================================
    // MAC UNIT INSTANTIATION
    // ==========================================

    mac_unit uut (
        .clk(clk),
        .rst(rst),
        .en(en),
        .a(a),
        .b(b),
        .acc(acc)
    );

    // ==========================================
    // CLOCK GENERATION: 10 ns PERIOD
    // ==========================================

    always #5 clk = ~clk;

    // ==========================================
    // RESULT CHECKING TASK
    // ==========================================

    task check_result;
        input signed [23:0] expected_value;

        begin
            #1;
            test_count = test_count + 1;

            if (acc !== expected_value) begin
                $display("FAIL: Test %0d | Expected=%0d | Actual=%0d",
                         test_count, expected_value, acc);
                $stop;
            end
            else begin
                $display("PASS: Test %0d | Accumulator=%0d",
                         test_count, acc);
            end
        end
    endtask

    // ==========================================
    // MAIN TEST SEQUENCE
    // ==========================================

    initial begin

        // Initialize signals
        clk = 0;
        rst = 0;
        en = 0;
        a = 0;
        b = 0;

        expected = 0;
        test_count = 0;

        // Waveform dump
        $dumpfile("simulation/mac_unit.vcd");
        $dumpvars(0, mac_unit_tb);

        // ======================================
        // TEST 1: ASYNCHRONOUS RESET
        // ======================================

        #2;
        rst = 1;
        expected = 0;
        check_result(expected);

        @(negedge clk);
        rst = 0;

        // ======================================
        // TEST 2: POSITIVE MULTIPLICATION
        // 10 x 5 = 50
        // ======================================

        @(negedge clk);
        en = 1;
        a = 10;
        b = 5;

        @(posedge clk);
        expected = expected + 50;
        check_result(expected);

        // ======================================
        // TEST 3: NEGATIVE MULTIPLICATION
        // -4 x 6 = -24
        // ======================================

        @(negedge clk);
        a = -4;
        b = 6;

        @(posedge clk);
        expected = expected - 24;
        check_result(expected);

        // ======================================
        // TEST 4: BOTH OPERANDS NEGATIVE
        // -8 x -3 = 24
        // ======================================

        @(negedge clk);
        a = -8;
        b = -3;

        @(posedge clk);
        expected = expected + 24;
        check_result(expected);

        // ======================================
        // TEST 5: ZERO MULTIPLICATION
        // ======================================

        @(negedge clk);
        a = 0;
        b = 100;

        @(posedge clk);
        check_result(expected);

        // ======================================
        // TEST 6: ENABLE DISABLED
        // ACCUMULATOR MUST HOLD
        // ======================================

        @(negedge clk);
        en = 0;
        a = 20;
        b = 10;

        @(posedge clk);
        check_result(expected);

        // ======================================
        // TEST 7: MAXIMUM POSITIVE OPERANDS
        // 127 x 127 = 16129
        // ======================================

        @(negedge clk);
        en = 1;
        a = 127;
        b = 127;

        @(posedge clk);
        expected = expected + 16129;
        check_result(expected);

        // ======================================
        // TEST 8: MINIMUM NEGATIVE OPERANDS
        // -128 x -128 = 16384
        // ======================================

        @(negedge clk);
        a = -128;
        b = -128;

        @(posedge clk);
        expected = expected + 16384;
        check_result(expected);

        // ======================================
        // TEST 9: POSITIVE x NEGATIVE
        // 127 x -128 = -16256
        // ======================================

        @(negedge clk);
        a = 127;
        b = -128;

        @(posedge clk);
        expected = expected - 16256;
        check_result(expected);

        // ======================================
        // TEST 10: RESET DURING OPERATION
        // ======================================

        @(negedge clk);
        rst = 1;
        en = 1;
        expected = 0;

        check_result(expected);

        @(negedge clk);
        rst = 0;

        // ======================================
        // TEST 11: 24-BIT ACCUMULATOR OVERFLOW
        // ======================================

        // Disable MAC and clear old operands
        @(negedge clk);
        en = 0;
        a = 0;
        b = 0;
        rst = 0;

        // Generate a fresh asynchronous reset
        @(negedge clk);
        rst = 1;
        #1;

        model_acc = 24'sd0;

        if (acc !== 24'sd0) begin
            $display("FAIL: Reset before overflow test");
            $display("Accumulator = %0d", acc);
            $stop;
        end

        // Release reset while MAC remains disabled
        @(negedge clk);
        rst = 0;
        en = 0;

        // 521 consecutive operations
        // 521 x (127 x 127) exceeds signed 24-bit maximum

        for (i = 0; i < 521; i = i + 1) begin

            @(negedge clk);

            a = 8'sd127;
            b = 8'sd127;
            en = 1;

            @(posedge clk);
            #1;

            model_product = 16'sd127 * 16'sd127;

            model_acc = model_acc +
                        {{8{model_product[15]}}, model_product};

            if (acc !== model_acc) begin

                $display("FAIL: Overflow test at iteration %0d", i);

                $display("Input A = %0d", a);
                $display("Input B = %0d", b);

                $display("DUT Product = %0d", uut.product);
                $display("Expected Product = %0d", model_product);

                $display("Expected Accumulator = %0d", model_acc);
                $display("Actual Accumulator = %0d", acc);

                $stop;
            end

        end

        test_count = test_count + 1;

        $display("PASS: Test %0d | Overflow handled correctly",
                 test_count);

        // ======================================
        // TEST 12: 100 RANDOMIZED MAC OPERATIONS
        // ======================================

        // Disable MAC and clear old operands
        @(negedge clk);
        en = 0;
        a = 0;
        b = 0;

        // Reset accumulator
        rst = 1;
        #1;

        model_acc = 24'sd0;

        if (acc !== 24'sd0) begin
            $display("FAIL: Reset before random test");
            $stop;
        end

        // Release reset while MAC remains disabled
        @(negedge clk);
        rst = 0;
        en = 0;

        // Perform 100 randomized operations
        for (i = 0; i < 100; i = i + 1) begin

            @(negedge clk);

            random_a = $random;
            random_b = $random;

            a = random_a;
            b = random_b;
            en = 1;

            @(posedge clk);
            #1;

            // Explicit signed multiplication
            model_product =
                $signed({{8{random_a[7]}}, random_a}) *
                $signed({{8{random_b[7]}}, random_b});

            model_acc = model_acc +
                        {{8{model_product[15]}}, model_product};

            if (acc !== model_acc) begin

                $display("FAIL: Random test at iteration %0d", i);

                $display("A = %0d, B = %0d",
                         random_a, random_b);

                $display("Expected Product = %0d", model_product);

                $display("Expected Accumulator = %0d", model_acc);
                $display("Actual Accumulator = %0d", acc);

                $stop;
            end

        end

        test_count = test_count + 1;

        $display("PASS: Test %0d | 100 randomized operations",
                 test_count);

        // ======================================
        // FINAL SUMMARY
        // ======================================

        $display("--------------------------------");
        $display("ALL %0d TESTS PASSED!", test_count);
        $display("--------------------------------");

        #10;
        $finish;

    end

endmodule
