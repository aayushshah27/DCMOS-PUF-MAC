`timescale 1ns/1ps

module mac_puf_top_tb;

    reg clk, shadow_clk, rst, en;
    reg signed [7:0] a, b;

    wire signed [23:0] acc, shadow_acc;
    wire [23:0] error_vector;
    wire error_flag;

    mac_puf_top uut (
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

    always #5 clk = ~clk;

    always @(clk) begin
        #2 shadow_clk = clk;
    end

    initial begin
        clk = 0;
        shadow_clk = 0;
        rst = 0;
        en = 0;
        a = 0;
        b = 0;

        $dumpfile("simulation/mac_puf_top.vcd");
        $dumpvars(0, mac_puf_top_tb);

        #1 rst = 1;
        #2 rst = 0;

        // Test 1: MAC operation
        @(negedge clk);
        en = 1;
        a = 10;
        b = 5;

        @(posedge clk);
        #1;

        if (acc == 50)
            $display("PASS: Test 1 | MAC result = %0d", acc);
        else
            $fatal(1, "FAIL: Expected 50, got %0d", acc);

        // Disable further accumulation.
        // This keeps next_acc equal to the registered accumulator.
        en = 0;

        @(posedge shadow_clk);
        #1;

        if (shadow_acc == 50 && error_flag == 0)
            $display("PASS: Test 2 | Main and shadow agree");
        else
            $fatal(1, "FAIL: Main=%0d Shadow=%0d",
                   acc, shadow_acc);

        // Test 3: Hold operation
        @(negedge clk);
        a = 20;
        b = 10;

        @(posedge clk);
        #1;

        if (acc == 50)
            $display("PASS: Test 3 | Accumulator holds");
        else
            $fatal(1, "FAIL: Accumulator changed");

        $display("--------------------------------");
        $display("MAC + SHADOW TESTS COMPLETED");
        $display("--------------------------------");

        #10;
        $finish;
    end

endmodule
