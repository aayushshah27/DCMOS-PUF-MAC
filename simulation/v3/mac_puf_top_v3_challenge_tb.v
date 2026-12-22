
`timescale 1ns/1ps

module mac_puf_top_v3_challenge_tb;

    reg clk=0, shadow_clk=0, rst=1, en=0;
    reg signed [7:0] a=0, b=0;

    wire signed [23:0] acc, shadow_acc;
    wire [23:0] error_vector;
    wire error_flag, shadow_valid;

    reg signed [23:0] reference_acc=0;
    reg signed [23:0] expected, product_ext;
    reg signed [15:0] product;

    integer errors=0;
    integer operations=0;
    integer main_checks=0;
    integer shadow_checks=0;
    integer vector_checks=0;
    integer i,j;

    // Main rising edges: 4, 12, 20, ...
    always #4 clk=~clk;

    // Shadow rising edges: 5, 13, 21, ...
    initial begin
        #5;
        shadow_clk=1'b1;
        forever #4 shadow_clk=~shadow_clk;
    end

    mac_puf_top_v3 dut (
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
        .shadow_valid(shadow_valid)
    );

    // Reset safely and suppress stale transactions.
    task automatic reset_case;
        begin
            @(negedge shadow_clk);

            rst=1;
            en=0;
            a=0;
            b=0;

            #0.2;
            reference_acc=0;

            if (acc !== 0 || shadow_acc !== 0) begin
                $display("FAIL reset");
                errors=errors+1;
            end

            // Release reset at main-clock falling edge.
            // Next step updates operands at shadow falling edge,
            // before the following main rising edge.
            @(negedge clk);
            rst=0;
        end
    endtask

    task automatic step(
        input signed [7:0] aa,
        input signed [7:0] bb,
        input enable
    );
        begin
            @(negedge shadow_clk);

            a=aa;
            b=bb;
            en=enable;

            product=aa*bb;
            product_ext={{8{product[15]}},product};

            expected=enable ?
                reference_acc+product_ext : reference_acc;

            @(posedge clk);
            #0.1;

            main_checks=main_checks+1;

            if (acc !== expected) begin
                $display(
                    "FAIL main op=%0d expected=%0d got=%0d",
                    operations,expected,acc
                );
                errors=errors+1;
            end

            reference_acc=expected;

            @(posedge shadow_clk);
            #0.1;

            shadow_checks=shadow_checks+1;
            vector_checks=vector_checks+1;

            if (shadow_acc !== expected || !shadow_valid) begin
                $display(
                    "FAIL shadow op=%0d expected=%0d got=%0d",
                    operations,expected,shadow_acc
                );
                errors=errors+1;
            end

            if (error_vector !== 0 || error_flag !== 0) begin
                $display(
                    "FAIL vector op=%0d vector=%h flag=%b",
                    operations,error_vector,error_flag
                );
                errors=errors+1;
            end

            operations=operations+1;
        end
    endtask

    task automatic preload_max;
        begin
            reset_case();

            for (j=0;j<520;j=j+1)
                step(127,127,1);

            step(127,12,1);
            step(1,3,1);

            if (reference_acc !== 24'sh7fffff) begin
                $display(
                    "FAIL preload got=%h",
                    reference_acc
                );
                errors=errors+1;
            end
        end
    endtask

    initial begin
        $dumpfile("simulation/v3/mac_puf_top_v3_challenge.vcd");
        $dumpvars(0,mac_puf_top_v3_challenge_tb);

        repeat(2) @(posedge clk);
        @(negedge clk);
        rst=0;

        $display("MODE A: SINGLE-OPERATION CHALLENGES");

        preload_max();
        step(127,127,1);                 // P1

        preload_max();
        step(85,85,1);                   // P2

        reset_case();
        step(-128,127,1);                // P3

        reset_case();
        step(127,-1,1);                  // P4

        reset_case();
        step(1,15,1);
        step(127,-1,1);                  // P5

        $display("MODE B: SEQUENTIAL MAC WORKLOAD");

        reset_case();

        for(i=0;i<10;i=i+1) begin
            step(127,127,1);
            step(-128,127,1);
            step(85,85,1);
            step(127,-1,1);
            step(0,0,1);
        end

        $display("");
        $display("V3 CHALLENGE SUMMARY");
        $display("Operations     : %0d",operations);
        $display("Main checks    : %0d",main_checks);
        $display("Shadow checks  : %0d",shadow_checks);
        $display("Vector checks  : %0d",vector_checks);
        $display("Errors         : %0d",errors);

        if(errors==0) begin
            $display("ALL V3 CHALLENGE TESTS PASSED");
            $finish;
        end
        else begin
            $fatal(1,"V3 CHALLENGE TESTS FAILED");
        end
    end

endmodule
