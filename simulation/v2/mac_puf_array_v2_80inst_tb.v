
`timescale 1ns/1ps

module mac_puf_array_v2_80inst_tb;

    parameter NUM_MACS = 80;
    parameter WIDTH = 24;

    reg clk;
    reg shadow_clk;
    reg rst;

    reg [NUM_MACS-1:0] en;
    reg [NUM_MACS*8-1:0] a_bus;
    reg [NUM_MACS*8-1:0] b_bus;

    wire [NUM_MACS*WIDTH-1:0] acc_bus;
    wire [NUM_MACS*WIDTH-1:0] shadow_acc_bus;
    wire [NUM_MACS*WIDTH-1:0] error_vector_bus;
    wire [NUM_MACS-1:0] error_flag_bus;

    reg signed [WIDTH-1:0] reference_acc [0:NUM_MACS-1];

    integer i;
    integer j;
    integer cycle_count;
    integer errors;
    integer total_checks;

    reg [31:0] lfsr;
    reg [NUM_MACS-1:0] random_mask;

    reg signed [7:0] op_a;
    reg signed [7:0] op_b;
    reg signed [WIDTH-1:0] product_value;

    mac_puf_array_v2 #(
        .NUM_MACS(NUM_MACS),
        .WIDTH(WIDTH)
    ) dut (
        .clk(clk),
        .shadow_clk(shadow_clk),
        .rst(rst),
        .en(en),
        .a_bus(a_bus),
        .b_bus(b_bus),
        .acc_bus(acc_bus),
        .shadow_acc_bus(shadow_acc_bus),
        .error_vector_bus(error_vector_bus),
        .error_flag_bus(error_flag_bus)
    );

    // Main clock: 8 ns period
    initial begin
        clk = 0;
        forever #4 clk = ~clk;
    end

    // Shadow clock: 1 ns phase offset
    initial begin
        shadow_clk = 0;
        #1;
        forever #4 shadow_clk = ~shadow_clk;
    end

    // Deterministic 32-bit LFSR
    function [31:0] lfsr_next;
        input [31:0] current;
        begin
            lfsr_next = {
                current[30:0],
                current[31] ^ current[21] ^
                current[1] ^ current[0]
            };
        end
    endfunction

    function signed [7:0] operand_value;
        input [31:0] value;
        input integer index;
        input integer salt;
        reg [7:0] temp;
        begin
            temp = value[7:0] ^
                   (index * 8'h3D) ^
                   (salt * 8'h17);
            operand_value = temp;
        end
    endfunction

    task apply_reset;
        begin
            rst = 1;
            en = 0;
            a_bus = 0;
            b_bus = 0;

            for (i = 0; i < NUM_MACS; i = i + 1)
                reference_acc[i] = 0;

            #2;
            @(negedge clk);
            rst = 0;
        end
    endtask

    task check_main_outputs;
        begin
            for (j = 0; j < NUM_MACS; j = j + 1) begin
                total_checks = total_checks + 1;

                if ($signed(acc_bus[j*WIDTH +: WIDTH]) !== reference_acc[j]) begin
                    $display(
                        "MAIN ERROR: MAC %0d expected=%0d actual=%0d",
                        j,
                        reference_acc[j],
                        $signed(acc_bus[j*WIDTH +: WIDTH])
                    );
                    errors = errors + 1;
                end
            end
        end
    endtask

    task check_shadow_outputs;
        begin
            for (j = 0; j < NUM_MACS; j = j + 1) begin

                total_checks = total_checks + 1;

                if ($signed(shadow_acc_bus[j*WIDTH +: WIDTH]) !== reference_acc[j]) begin
                    $display(
                        "SHADOW ERROR: MAC %0d expected=%0d actual=%0d",
                        j,
                        reference_acc[j],
                        $signed(shadow_acc_bus[j*WIDTH +: WIDTH])
                    );
                    errors = errors + 1;
                end

                total_checks = total_checks + 1;

                if (error_flag_bus[j] !== 1'b0) begin
                    $display(
                        "ERROR FLAG: MAC %0d flag=%b vector=%h",
                        j,
                        error_flag_bus[j],
                        error_vector_bus[j*WIDTH +: WIDTH]
                    );
                    errors = errors + 1;
                end
            end
        end
    endtask

    // Run one complete array cycle
    task run_array_cycle;
        input [NUM_MACS-1:0] enable_mask;
        input integer pattern_id;

        begin
            @(negedge shadow_clk);

            en = enable_mask;

            for (i = 0; i < NUM_MACS; i = i + 1) begin

                case (pattern_id)

                    // Boundary and directed operand cases
                    0: begin
                        case (i % 10)
                            0: begin op_a = 127;  op_b = 127;  end
                            1: begin op_a = -128; op_b = 127;  end
                            2: begin op_a = -128; op_b = -128; end
                            3: begin op_a = 0;    op_b = 127;  end
                            4: begin op_a = 1;    op_b = -1;   end
                            5: begin op_a = -1;   op_b = -1;   end
                            6: begin op_a = 85;   op_b = -93;  end
                            7: begin op_a = -64;  op_b = 32;   end
                            8: begin op_a = 100;  op_b = 100;  end
                            default: begin op_a = -100; op_b = 50; end
                        endcase
                    end

                    // Deterministic pseudo-random operands
                    default: begin
                        lfsr = lfsr_next(lfsr);
                        op_a = operand_value(lfsr, i, pattern_id);

                        lfsr = lfsr_next(lfsr);
                        op_b = operand_value(lfsr, i, pattern_id + 3);
                    end

                endcase

                a_bus[i*8 +: 8] = op_a;
                b_bus[i*8 +: 8] = op_b;

                if (enable_mask[i]) begin
                    product_value = op_a * op_b;
                    reference_acc[i] =
                        reference_acc[i] + product_value;
                end
            end

            // Main sampling edge
            @(posedge clk);
            #0.1;
            check_main_outputs();

            // Shadow sampling edge
            @(posedge shadow_clk);
            #0.1;
            check_shadow_outputs();

            cycle_count = cycle_count + 1;

            $display(
                "Completed cycle %0d, enable mask = %h",
                cycle_count,
                enable_mask
            );
        end
    endtask

    initial begin
        $dumpfile("simulation/v2/mac_puf_array_v2_80inst.vcd");
        $dumpvars(0, mac_puf_array_v2_80inst_tb);

        errors = 0;
        total_checks = 0;
        cycle_count = 0;

        lfsr = 32'h80C0FFEE;

        rst = 0;
        en = 0;
        a_bus = 0;
        b_bus = 0;

        apply_reset();

        // Cycle 1: All 80 enabled, boundary operands
        run_array_cycle({NUM_MACS{1'b1}}, 0);

        // Cycle 2: Alternating enable mask
        run_array_cycle({40{2'b10}}, 1);

        // Cycle 3: Complementary alternating enable mask
        run_array_cycle({40{2'b01}}, 2);

        // Cycle 4: Deterministic pseudo-random enable mask
        lfsr = lfsr_next(lfsr);
        random_mask = {
            lfsr_next(lfsr), lfsr_next(lfsr), lfsr[15:0]
        };
        run_array_cycle(random_mask, 3);

        // Cycle 5: Second deterministic pseudo-random enable mask
        lfsr = lfsr_next(lfsr);
        random_mask = {
            lfsr_next(lfsr), lfsr_next(lfsr), lfsr[15:0]
        };
        run_array_cycle(random_mask, 4);

        // Cycle 6: All disabled, accumulator hold check
        run_array_cycle({NUM_MACS{1'b0}}, 5);

        $display("");
        $display("========================================");
        $display("       80-INSTANCE MAC ARRAY TEST");
        $display("========================================");
        $display("MAC instances : %0d", NUM_MACS);
        $display("Cycles        : %0d", cycle_count);
        $display("Total checks  : %0d", total_checks);
        $display("Errors        : %0d", errors);

        if (errors == 0)
            $display("ALL 80-INSTANCE ARRAY TESTS PASSED");
        else
            $display("80-INSTANCE ARRAY TEST FAILED");

        $display("========================================");

        $finish;
    end

endmodule
