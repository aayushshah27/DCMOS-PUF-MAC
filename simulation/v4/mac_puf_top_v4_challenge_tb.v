
`timescale 1ns/1ps

module mac_puf_top_v4_challenge_tb;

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
    integer operations = 0;
    integer i;
    integer seq;

    reg signed [23:0] model = 0;
    reg signed [15:0] product;
    reg signed [23:0] expected;

    // Main rising edges: 10, 30, 50, 70...
    always #10 clk = ~clk;

    // Shadow rising edges: 20, 40, 60, 80...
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

    // Reset DUT and reference model.
    task automatic reset_model;
        begin
            @(negedge clk);
            #1;

            rst = 1;
            en = 0;
            a = 0;
            b = 0;
            model = 0;

            // Hold reset through another clock edge.
            @(negedge clk);
            #1;

            rst = 0;

            // Synchronize before the next transaction.
            @(posedge clk);
            #1;

            $display("RESET COMPLETE at time %0t", $time);
        end
    endtask

    // Apply one transaction.
    // Shadow samples first, main commits afterwards.
    task automatic step;
        input integer av;
        input integer bv;
        input integer enable_value;

        begin
            // Drive inputs away from active clock edges.
            #1;

            a = av;
            b = bv;
            en = enable_value;

            // Calculate signed multiplication.
            product = av * bv;

            // Calculate expected accumulator value.
            // Assignment to 24 bits naturally models wraparound.
            if (enable_value)
                expected = model + {{8{product[15]}}, product};
            else
                expected = model;

            // Wait for shadow sampling edge.
            @(posedge shadow_clk);
            #1;

            if (shadow_acc !== expected) begin
                $display(
                    "FAIL SHADOW op=%0d A=%0d B=%0d EN=%0d GOT=%h EXPECTED=%h",
                    operations, av, bv, enable_value,
                    shadow_acc, expected
                );
                errors = errors + 1;
            end

            if (!shadow_valid) begin
                $display(
                    "FAIL shadow_valid op=%0d",
                    operations
                );
                errors = errors + 1;
            end

            // Wait for main commit edge.
            @(posedge clk);
            #1;

            model = expected;

            if (acc !== model) begin
                $display(
                    "FAIL MAIN op=%0d A=%0d B=%0d EN=%0d GOT=%h EXPECTED=%h",
                    operations, av, bv, enable_value,
                    acc, model
                );
                errors = errors + 1;
            end

            // Check main/shadow comparison.
            if (!compare_valid) begin
                $display(
                    "FAIL compare_valid op=%0d",
                    operations
                );
                errors = errors + 1;
            end

            if (error_vector !== 24'd0) begin
                $display(
                    "FAIL error_vector op=%0d GOT=%h",
                    operations, error_vector
                );
                errors = errors + 1;
            end

            if (error_flag !== 1'b0) begin
                $display(
                    "FAIL error_flag op=%0d GOT=%b",
                    operations, error_flag
                );
                errors = errors + 1;
            end

            operations = operations + 1;

        end
    endtask

    // Main challenge sequence
    initial begin

        $display("======================================");
        $display("V4 CHALLENGE TEST START");
        $display("======================================");

        // Initial reset
        #12;
        rst = 0;

        @(posedge clk);
        #1;

        // Reset before overflow experiment.
        reset_model();

        $display("");
        $display("TEST 1: ACCUMULATION AND OVERFLOW");
        $display("--------------------------------------");

        // 520 accumulations of 127*127.
        for (i = 0; i < 520; i = i + 1)
            step(127, 127, 1);

        // Reach signed 24-bit maximum.
        step(127, 12, 1);
        step(1, 3, 1);

        // Next operation should wrap around.
        step(127, 127, 1);

        $display("Overflow experiment completed.");

        // New independent experiment.
        reset_model();

        $display("");
        $display("TEST 2: MIXED SIGNED OPERATIONS");
        $display("--------------------------------------");

        step(-128, 127, 1);
        step(127, -1, 1);
        step(85, 85, 1);
        step(0, 0, 0);

        $display("");
        $display("TEST 3: CONSECUTIVE WORKLOAD SEQUENCES");
        $display("--------------------------------------");

        // Ten uninterrupted sequences of five operations.
        for (seq = 0; seq < 10; seq = seq + 1) begin

            $display("Starting sequence %0d", seq + 1);

            step(127, 127, 1);
            step(-128, 127, 1);
            step(85, 85, 1);
            step(127, -1, 1);
            step(0, 0, 0);

        end

        $display("");
        $display("======================================");

        if (errors == 0) begin
            $display(
                "V4 CHALLENGE PASS: operations=%0d, errors=0",
                operations
            );
        end
        else begin
            $display(
                "V4 CHALLENGE FAIL: operations=%0d, errors=%0d",
                operations, errors
            );
        end

        $display("======================================");

        $finish;

    end

endmodule
