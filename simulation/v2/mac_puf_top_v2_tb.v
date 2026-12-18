
`timescale 1ns/1ps

module mac_puf_top_v2_tb;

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

    integer test_count;
    integer errors;

    reg signed [23:0] expected_acc;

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

    initial begin

        test_count = 0;
        errors = 0;
        expected_acc = 0;

        rst = 1;
        en = 0;
        a = 0;
        b = 0;

        // Release reset away from clock edges
        #2;
        rst = 0;

        // --------------------------------
        // TEST 1: Positive multiplication
        // 5 x 10 = 50
        // --------------------------------

        @(negedge clk);
        a = 5;
        b = 10;
        en = 1;

        @(posedge clk);
        #0.1;
        expected_acc = 50;
        check_main("Test 1: Positive multiplication");

        @(posedge shadow_clk);
        #0.1;
        check_shadow("Test 1: Shadow comparison");


        // --------------------------------
        // TEST 2: Repeated accumulation
        // 50 + (3 x 4) = 62
        // --------------------------------

        @(negedge shadow_clk);
        a = 3;
        b = 4;

        @(posedge clk);
        #0.1;
        expected_acc = 62;
        check_main("Test 2: Repeated MAC");

        @(posedge shadow_clk);
        #0.1;
        check_shadow("Test 2: Shadow comparison");


        // --------------------------------
        // TEST 3: Signed multiplication
        // 62 + (-2 x 5) = 52
        // --------------------------------

        @(negedge shadow_clk);
        a = -2;
        b = 5;

        @(posedge clk);
        #0.1;
        expected_acc = 52;
        check_main("Test 3: Negative multiplication");

        @(posedge shadow_clk);
        #0.1;
        check_shadow("Test 3: Shadow comparison");


        // --------------------------------
        // TEST 4: Enable disabled
        // Accumulator must remain 52
        // --------------------------------

        @(negedge shadow_clk);
        a = 100;
        b = 100;
        en = 0;

        @(posedge clk);
        #0.1;
        check_main("Test 4: Enable disabled");

        @(posedge shadow_clk);
        #0.1;
        check_shadow("Test 4: Shadow comparison");


        // --------------------------------
        // TEST 5: Asynchronous reset
        // --------------------------------

        @(negedge shadow_clk);
        rst = 1;

        #0.2;
        expected_acc = 0;
        check_main("Test 5: Asynchronous reset");

        // Release reset with enable LOW.
        // This prevents the old 100 x 100 inputs
        // from being accumulated accidentally.
        rst = 0;
        en = 0;


        // --------------------------------
        // TEST 6: Operation after reset
        // 7 x 6 = 42
        // --------------------------------

        @(negedge clk);
        a = 7;
        b = 6;
        en = 1;

        @(posedge clk);
        #0.1;
        expected_acc = 42;
        check_main("Test 6: Operation after reset");

        @(posedge shadow_clk);
        #0.1;
        check_shadow("Test 6: Shadow comparison");


        // --------------------------------
        // TEST SUMMARY
        // --------------------------------

        #1;

        $display("");
        $display("================================");
        $display("       V2 TEST SUMMARY");
        $display("================================");
        $display("Tests executed : %0d", test_count);
        $display("Errors         : %0d", errors);

        if (errors == 0)
            $display("ALL V2 TESTS PASSED");
        else
            $display("V2 TESTS FAILED");

        $display("================================");

        $finish;
    end


    // Check main accumulator output
    task check_main;
        input [255:0] test_name;
        begin
            test_count = test_count + 1;

            if (acc !== expected_acc) begin
                errors = errors + 1;
                $display(
                    "FAIL: %0s | Expected=%0d Actual=%0d",
                    test_name, expected_acc, acc
                );
            end
            else begin
                $display(
                    "PASS: %0s | Accumulator=%0d",
                    test_name, acc
                );
            end
        end
    endtask


    // Check shadow accumulator and mismatch flag
    task check_shadow;
        input [255:0] test_name;
        begin
            test_count = test_count + 1;

            if (shadow_acc !== expected_acc) begin
                errors = errors + 1;
                $display(
                    "FAIL: %0s | Expected=%0d Shadow=%0d",
                    test_name, expected_acc, shadow_acc
                );
            end
            else if (error_flag !== 1'b0) begin
                errors = errors + 1;
                $display(
                    "FAIL: %0s | Error flag asserted | Error vector=%h",
                    test_name, error_vector
                );
            end
            else begin
                $display(
                    "PASS: %0s | Shadow=%0d | No mismatch",
                    test_name, shadow_acc
                );
            end
        end
    endtask


    // Waveform generation
    initial begin
        $dumpfile("simulation/v2/mac_puf_top_v2.vcd");
        $dumpvars(0, mac_puf_top_v2_tb);
    end

endmodule
