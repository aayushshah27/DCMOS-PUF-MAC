
`timescale 1ps/1ps

module mac_combined_sensitivity_tb;

    reg signed [7:0] a, b;
    reg signed [23:0] accumulator;

    wire signed [15:0] product;
    wire signed [23:0] product_extended;
    wire signed [23:0] result;

    integer i, j;
    integer partial_product_activity;
    integer carry_span;

    reg [7:0] a_bits, b_bits;

    assign product = a * b;
    assign product_extended =
        {{8{product[15]}}, product};

    assign result = accumulator + product_extended;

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

    
    function integer calculate_carry_span;
        input [23:0] x;
        input [23:0] y;

        integer bit_index;
        integer current_span;
        integer maximum_span;

        reg carry;
        reg propagate_bit;
        reg generate_bit;

        begin
            carry = 1'b0;
            current_span = 0;
            maximum_span = 0;

            for (bit_index = 0; bit_index < 24; bit_index = bit_index + 1) begin

                propagate_bit = x[bit_index] ^ y[bit_index];
                generate_bit  = x[bit_index] & y[bit_index];

                if (generate_bit || (propagate_bit && carry)) begin
                    carry = 1'b1;
                    current_span = current_span + 1;

                    if (current_span > maximum_span)
                        maximum_span = current_span;
                end
                else begin
                    carry = 1'b0;
                    current_span = 0;
                end

            end

            calculate_carry_span = maximum_span;
        end
    endfunction

    initial begin

        $dumpfile("simulation/mac_combined_sensitivity.vcd");
        $dumpvars(0, mac_combined_sensitivity_tb);

        $display(
            "A,B,ACC,PRODUCT,RESULT,PP_ACTIVITY,CARRY_SPAN"
        );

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

            for (j = 0; j < 6; j = j + 1) begin

                case (j)
                    0: accumulator = 24'h000000;
                    1: accumulator = 24'h00000F;
                    2: accumulator = 24'h0000FF;
                    3: accumulator = 24'h000FFF;
                    4: accumulator = 24'h0FFFFF;
                    5: accumulator = 24'h7FFFFF;
                endcase

                #10;

                a_bits = a;
                b_bits = b;

                partial_product_activity =
                    count_partial_products(a_bits, b_bits);

                carry_span = calculate_carry_span(
                    accumulator,
                    product_extended
                );

                $display(
                    "%0d,%0d,%0d,%0d,%0d,%0d,%0d",
                    a, b, accumulator, product,
                    result, partial_product_activity,
                    carry_span
                );

            end
        end

        $display("COMBINED MAC SENSITIVITY EXPERIMENT COMPLETED");

        $finish;
    end

endmodule
