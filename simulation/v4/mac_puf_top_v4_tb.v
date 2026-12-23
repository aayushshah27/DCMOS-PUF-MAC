
`timescale 1ns/1ps

module mac_puf_top_v4_tb;

    reg clk = 0;
    reg shadow_clk = 0;
    reg rst = 1;
    reg en = 0;

    reg signed [7:0] a = 0;
    reg signed [7:0] b = 0;

    wire signed [23:0] acc;
    wire signed [23:0] shadow_acc;
    wire [23:0] error_vector;
    wire error_flag;
    wire shadow_valid;
    wire compare_valid;

    integer errors = 0;
    integer operation_count = 0;

    reg signed [23:0] model = 0;

    // Main rising edges:   10, 30, 50, 70, 90 ... ns
    // Shadow rising edges: 20, 40, 60, 80, 100 ... ns
    //
    // Shadow samples the transaction halfway through the main-clock cycle.
    // Main commits that same transaction at the following rising edge.

    always #10 clk = ~clk;

    initial begin
        #10;
        forever #10 shadow_clk = ~shadow_clk;
    end

    // Device under test
    mac_puf_top_v4 dut (
        .clk(clk),
        .shadow_clk(shadow_clk),
        .rst(rst),
        .en(en),
        .a(a),
        .b(b),
        .acc(acc),
        .shadow_acc(shadow_acc),
        .error_vector(error_vector),
        .error_flag(error_flag),
        .shadow_valid(shadow_valid),
        .compare_valid(compare_valid)
    );

    // Apply one MAC transaction.
    //
    // The task is called just after a main rising edge.
    // Inputs are driven before the next shadow edge.
    // Shadow samples first, then main commits.

    task automatic apply_transaction;
        input integer av;
        input integer bv;
        input integer enable_value;

        reg signed [15:0] product;
        reg signed [23:0] expected;

        begin

            // Drive new transaction away from active clock edges.
            #1;

            a = av;
            b = bv;
            en = enable_value;

            // Calculate expected signed product.
            product = av * bv;

            // Calculate expected accumulator result.
            if (enable_value)
                expected = model + {{8{product[15]}}, product};
            else
                expected = model;

            // Wait for shadow sampling edge.
            // Inputs remain stable until after the main edge.
            @(posedge shadow_clk);
            #1;

            if (shadow_acc !== expected) begin
                $display(
                    "FAIL SHADOW op=%0d A=%0d B=%0d EN=%0d GOT=%h EXPECTED=%h",
                    operation_count, av, bv, enable_value,
                    shadow_acc, expected
                );
                errors = errors + 1;
            end

            // Wait for the following main commit edge.
            @(posedge clk);
            #1;

            model = expected;

            if (acc !== expected) begin
                $display(
                    "FAIL MAIN op=%0d A=%0d B=%0d EN=%0d GOT=%h EXPECTED=%h",
                    operation_count, av, bv, enable_value,
                    acc, expected
                );
                errors = errors + 1;
            end

            if (!shadow_valid) begin
                $display(
                    "FAIL shadow_valid op=%0d",
                    operation_count
                );
                errors = errors + 1;
            end

            if (!compare_valid) begin
                $display(
                    "FAIL compare_valid op=%0d",
                    operation_count
                );
                errors = errors + 1;
            end

            if (error_vector !== 24'd0) begin
                $display(
                    "FAIL error_vector op=%0d GOT=%h",
                    operation_count, error_vector
                );
                errors = errors + 1;
            end

            if (error_flag !== 1'b0) begin
                $display(
                    "FAIL error_flag op=%0d GOT=%b",
                    operation_count, error_flag
                );
                errors = errors + 1;
            end

            operation_count = operation_count + 1;

        end
    endtask

    // Main test sequence
    initial begin

        $display("--------------------------------------");
        $display("V4 SINGLE MAC TEST START");
        $display("--------------------------------------");

        // Hold reset through the first main rising edge.
        #12;
        rst = 0;

        // Wait for a clean main-clock edge after reset release.
        @(posedge clk);
        #1;

        // Test 1: Basic positive multiplication.
        apply_transaction(5, 10, 1);

        // Test 2: Negative operand.
        apply_transaction(-7, 9, 1);

        // Test 3: Large positive multiplication.
        apply_transaction(127, 127, 1);

        // Test 4: Minimum signed operand.
        apply_transaction(-128, 127, 1);

        // Test 5: Enable disabled, accumulator must hold.
        apply_transaction(0, 99, 0);

        // Test 6: Negative product.
        apply_transaction(127, -1, 1);

        // Test 7: Zero product.
        apply_transaction(0, 0, 1);

        // Test 8: Negative times negative.
        apply_transaction(-128, -128, 1);

        // Final result
        $display("--------------------------------------");

        if (errors == 0) begin
            $display(
                "V4 SINGLE MAC PASS: %0d operations completed",
                operation_count
            );
        end
        else begin
            $display(
                "V4 SINGLE MAC FAIL: %0d errors across %0d operations",
                errors, operation_count
            );
        end

        $display("--------------------------------------");

        $finish;
    end

endmodule
