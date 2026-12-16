
`timescale 1ns/1ps

module shadow_sampler_tb;

    parameter WIDTH = 8;

    reg main_clk;
    reg shadow_clk;
    reg rst;
    reg [WIDTH-1:0] data_in;

    wire [WIDTH-1:0] main_data;
    wire [WIDTH-1:0] shadow_data;
    wire [WIDTH-1:0] error_vector;
    wire error_flag;

    shadow_sampler #(
        .WIDTH(WIDTH)
    ) uut (
        .main_clk(main_clk),
        .shadow_clk(shadow_clk),
        .rst(rst),
        .data_in(data_in),
        .main_data(main_data),
        .shadow_data(shadow_data),
        .error_vector(error_vector),
        .error_flag(error_flag)
    );

    // Main clock: 10 ns period
    always #5 main_clk = ~main_clk;

    // Shadow clock: 2 ns delayed
    always @(main_clk) begin
        #2 shadow_clk = main_clk;
    end

    initial begin

        main_clk = 0;
        shadow_clk = 0;
        rst = 0;
        data_in = 0;

        $dumpfile("simulation/shadow_sampler.vcd");
        $dumpvars(0, shadow_sampler_tb);

        // Test 1: Reset
        #1;
        rst = 1;
        #2;
        rst = 0;

        // Test 2: Stable data
        @(negedge main_clk);
        data_in = 8'h55;

        @(posedge shadow_clk);
        #1;

        if (error_flag == 0)
            $display("PASS: Test 1 | Stable data comparison");
        else begin
            $display("FAIL: Stable data comparison");
            $stop;
        end

        // Test 3: Data changes after main sampling
        @(negedge main_clk);
        data_in = 8'hAA;

        @(posedge main_clk);
        #1;

        data_in = 8'h33;

        @(posedge shadow_clk);
        #1;

        if (error_flag == 1)
            $display("PASS: Test 2 | Shadow disagreement detected");
        else begin
            $display("FAIL: Shadow disagreement not detected");
            $stop;
        end

        $display("--------------------------------");
        $display("SHADOW SAMPLER TESTS COMPLETED");
        $display("--------------------------------");

        #10;
        $finish;

    end

endmodule
