
`timescale 1ps/1ps

module mac_multiplier_operand_timing_tb;

    reg signed [7:0] a, b;
    reg signed [23:0] accumulator;

    wire signed [15:0] product;
    wire signed [23:0] result;

    assign product = a * b;
    assign result = accumulator + {{8{product[15]}}, product};

    integer i;
    integer partial_product_activity;

    reg [7:0] a_bits, b_bits;

    function integer count_partial_products;
        input [7:0] x;
        input [7:0] y;
        integer row, col;
        begin
            count_partial_products = 0;

            for (row = 0; row < 8; row = row + 1)
                for (col = 0; col < 8; col = col + 1)
                    count_partial_products =
                        count_partial_products +
                        (x[row] & y[col]);
        end
    endfunction

    initial begin

        $dumpfile("simulation/mac_multiplier_operand_timing.vcd");
        $dumpvars(0, mac_multiplier_operand_timing_tb);

        $display("A,B,Product,Result,Partial_Product_Activity");

        accumulator = 24'sd0;

        // Test 1
        a = 1; b = 1;
        #10;

        // Test all operand combinations below
        for (i = 0; i < 8; i = i + 1) begin

            case (i)
                0: begin a = 1;    b = 1;    end
                1: begin a = 127;  b = 127;  end
                2: begin a = 64;   b = 2;    end
                3: begin a = 85;   b = 85;   end
                4: begin a = -128; b = 127;  end
                5: begin a = -128; b = -128; end
                6: begin a = 127;  b = -1;   end
                7: begin a = 0;    b = 127;  end
            endcase

            #10;

            a_bits = a;
            b_bits = b;

            partial_product_activity =
                count_partial_products(a_bits, b_bits);

            $display(
                "%0d,%0d,%0d,%0d,%0d",
                a, b, product, result,
                partial_product_activity
            );

        end

        $display("MULTIPLIER OPERAND EXPERIMENT COMPLETED");

        $finish;
    end

endmodule
