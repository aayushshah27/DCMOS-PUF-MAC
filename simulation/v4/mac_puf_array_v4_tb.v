
`timescale 1ns/1ps

module mac_puf_array_v4_tb;

    parameter integer NUM_MACS = 8;
    parameter integer WIDTH = 24;

    reg clk = 0;
    reg shadow_clk = 0;
    reg rst = 1;

    reg [NUM_MACS-1:0] en_bus = 0;
    reg [NUM_MACS*8-1:0] a_bus = 0;
    reg [NUM_MACS*8-1:0] b_bus = 0;

    wire [NUM_MACS*WIDTH-1:0] acc_bus;
    wire [NUM_MACS*WIDTH-1:0] shadow_acc_bus;
    wire [NUM_MACS*WIDTH-1:0] error_vector_bus;

    wire [NUM_MACS-1:0] error_flag_bus;
    wire [NUM_MACS-1:0] shadow_valid_bus;
    wire [NUM_MACS-1:0] compare_valid_bus;

    integer errors = 0;
    integer operation_count = 0;
    integer i;

    reg signed [23:0] model = 0;

    // Main clock rising edges: 10, 30, 50, 70...
    always #10 clk = ~clk;

    // Shadow clock rising edges: 20, 40, 60, 80...
    initial begin
        #10;
        forever #10 shadow_clk = ~shadow_clk;
    end

    // Device under test
    mac_puf_array_v4 #(
        .NUM_MACS(NUM_MACS),
        .WIDTH(WIDTH)
    ) dut (
        .clk(clk),
        .shadow_clk(shadow_clk),
        .rst(rst),
        .en_bus(en_bus),
        .a_bus(a_bus),
        .b_bus(b_bus),
        .acc_bus(acc_bus),
        .shadow_acc_bus(shadow_acc_bus),
        .error_vector_bus(error_vector_bus),
        .error_flag_bus(error_flag_bus),
        .shadow_valid_bus(shadow_valid_bus),
        .compare_valid_bus(compare_valid_bus)
    );

    // Apply the same transaction to every MAC instance.
    task automatic apply_transaction;
        input integer av;
        input integer bv;
        input integer enable_value;

        reg signed [15:0] product;
        reg signed [23:0] expected;
        integer j;

        begin
            // Drive inputs away from clock edges.
            #1;

            for (j = 0; j < NUM_MACS; j = j + 1) begin
                a_bus[j*8 +: 8] = av[7:0];
                b_bus[j*8 +: 8] = bv[7:0];
                en_bus[j] = enable_value ? 1'b1 : 1'b0;
            end

            // Calculate expected result.
            product = av * bv;

            if (enable_value)
                expected = model + {{8{product[15]}}, product};
            else
                expected = model;

            // Shadow sampling edge.
            @(posedge shadow_clk);
            #1;

            for (j = 0; j < NUM_MACS; j = j + 1) begin

                if (shadow_acc_bus[j*WIDTH +: WIDTH] !== expected[WIDTH-1:0]) begin
                    $display(
                        "FAIL SHADOW op=%0d MAC=%0d GOT=%h EXPECTED=%h",
                        operation_count,
                        j,
                        shadow_acc_bus[j*WIDTH +: WIDTH],
                        expected[WIDTH-1:0]
                    );
                    errors = errors + 1;
                end

                if (!shadow_valid_bus[j]) begin
                    $display(
                        "FAIL shadow_valid op=%0d MAC=%0d",
                        operation_count, j
                    );
                    errors = errors + 1;
                end
            end

            // Main commit edge.
            @(posedge clk);
            #1;

            model = expected;

            for (j = 0; j < NUM_MACS; j = j + 1) begin

                if (acc_bus[j*WIDTH +: WIDTH] !== expected[WIDTH-1:0]) begin
                    $display(
                        "FAIL MAIN op=%0d MAC=%0d GOT=%h EXPECTED=%h",
                        operation_count,
                        j,
                        acc_bus[j*WIDTH +: WIDTH],
                        expected[WIDTH-1:0]
                    );
                    errors = errors + 1;
                end

                if (error_vector_bus[j*WIDTH +: WIDTH] !== {WIDTH{1'b0}}) begin
                    $display(
                        "FAIL error_vector op=%0d MAC=%0d GOT=%h",
                        operation_count,
                        j,
                        error_vector_bus[j*WIDTH +: WIDTH]
                    );
                    errors = errors + 1;
                end

                if (error_flag_bus[j] !== 1'b0) begin
                    $display(
                        "FAIL error_flag op=%0d MAC=%0d",
                        operation_count, j
                    );
                    errors = errors + 1;
                end

                if (!compare_valid_bus[j]) begin
                    $display(
                        "FAIL compare_valid op=%0d MAC=%0d",
                        operation_count, j
                    );
                    errors = errors + 1;
                end

            end

            operation_count = operation_count + 1;

        end
    endtask

    // Main test sequence
    initial begin

        $display("--------------------------------------");
        $display("V4 ARRAY TEST START");
        $display("NUM_MACS = %0d", NUM_MACS);
        $display("WIDTH    = %0d", WIDTH);
        $display("--------------------------------------");

        // Reset
        #12;
        rst = 0;

        @(posedge clk);
        #1;

        // Directed transactions
        apply_transaction(5, 10, 1);
        apply_transaction(-7, 9, 1);
        apply_transaction(127, 127, 1);
        apply_transaction(-128, 127, 1);
        apply_transaction(0, 99, 0);
        apply_transaction(127, -1, 1);
        apply_transaction(0, 0, 1);
        apply_transaction(-128, -128, 1);

        $display("--------------------------------------");

        if (errors == 0) begin
            $display(
                "V4 ARRAY PASS: %0d MAC instances, %0d operations",
                NUM_MACS, operation_count
            );
        end
        else begin
            $display(
                "V4 ARRAY FAIL: %0d errors across %0d MAC instances and %0d operations",
                errors, NUM_MACS, operation_count
            );
        end

        $display("--------------------------------------");

        $finish;
    end

endmodule
