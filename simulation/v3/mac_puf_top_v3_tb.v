`timescale 1ns/1ps
module mac_puf_top_v3_tb;
    reg clk=0, shadow_clk=0, rst=1, en=0;
    reg signed [7:0] a=0, b=0;
    wire signed [23:0] acc, shadow_acc;
    wire [23:0] error_vector;
    wire error_flag, shadow_valid;
    integer errors=0, checks=0;
    reg signed [23:0] reference_acc=0, expected;
    reg signed [15:0] product;
    reg signed [23:0] product_ext;

    always #4 clk=~clk;
    initial begin #5; shadow_clk=1'b1; forever #4 shadow_clk=~shadow_clk; end

    mac_puf_top_v3 dut (
        .clk(clk), .shadow_clk(shadow_clk), .rst(rst), .en(en), .a(a), .b(b),
        .acc(acc), .shadow_acc(shadow_acc), .error_vector(error_vector),
        .error_flag(error_flag), .shadow_valid(shadow_valid)
    );

    task automatic apply_op(input signed [7:0] aa, input signed [7:0] bb, input enable);
        begin
            @(negedge shadow_clk);
            a=aa; b=bb; en=enable;
            product=aa*bb;
            product_ext={{8{product[15]}},product};
            expected=enable ? reference_acc+product_ext : reference_acc;
            @(posedge clk); #0.1;
            checks=checks+1;
            if (acc !== expected) begin
                $display("FAIL main a=%0d b=%0d expected=%0d got=%0d",aa,bb,expected,acc);
                errors=errors+1;
            end
            reference_acc=expected;
            @(posedge shadow_clk); #0.1;
            checks=checks+1;
            if (shadow_acc !== expected || !shadow_valid) begin
                $display("FAIL shadow expected=%0d got=%0d valid=%b",expected,shadow_acc,shadow_valid);
                errors=errors+1;
            end
            if (error_vector !== 24'd0 || error_flag !== 1'b0) begin
                $display("FAIL ideal comparison vector=%h flag=%b",error_vector,error_flag);
                errors=errors+1;
            end
        end
    endtask

    initial begin
        $dumpfile("simulation/v3/mac_puf_top_v3.vcd");
        $dumpvars(0,mac_puf_top_v3_tb);
        repeat(2) @(posedge clk);
        #0.2 rst=0;
        apply_op(5,10,1);
        apply_op(3,4,1);
        apply_op(-2,5,1);
        apply_op(127,127,1);
        apply_op(-128,127,1);
        apply_op(0,99,1);
        apply_op(17,-9,0);
        apply_op(-128,-128,1);
        @(negedge shadow_clk); rst=1; #0.2;
        reference_acc=0;
        if (acc !== 0 || shadow_acc !== 0) begin
            $display("FAIL asynchronous reset"); errors=errors+1;
        end
        // Release reset on the main clock's falling edge.
	// This gives the testbench time to update operands before
	// the next main rising edge.
	@(negedge clk);
	rst = 0;

	apply_op(7,6,1);
        $display("V3 SINGLE INSTANCE: checks=%0d errors=%0d",checks,errors);
        if(errors==0) begin $display("ALL V3 SINGLE-INSTANCE TESTS PASSED"); $finish; end
        else $fatal(1,"V3 SINGLE-INSTANCE TESTS FAILED");
    end
endmodule
