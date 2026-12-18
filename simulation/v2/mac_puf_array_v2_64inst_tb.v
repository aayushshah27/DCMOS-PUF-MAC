
`timescale 1ns/1ps

module mac_puf_array_v2_64inst_tb;

    parameter NUM_MACS = 64;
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
    integer cycle_count;
    integer errors;
    integer j;

    reg [31:0] lfsr;
    reg [NUM_MACS-1:0] random_mask;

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

    // Convert deterministic LFSR output into a signed 8-bit operand
    function signed [7:0] operand_value;
        input [31:0] value;
        input integer index;
        input integer salt;
        reg [7:0] temp;
        begin
            temp = value[7:0] ^ (index * 8'h3D) ^ (salt * 8'h17);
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
                if ($signed(shadow_acc_bus[j*WIDTH +: WIDTH]) !== reference_acc[j]) begin
                    $display(
                        "SHADOW ERROR: MAC %0d expected=%0d actual=%0d",
                        j,
                        reference_acc[j],
                        $signed(shadow_acc_bus[j*WIDTH +: WIDTH])
                    );
                    errors = errors + 1;
                end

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

    // Apply one full array cycle and verify every instance
    task run_array_cycle;
        input [NUM_MACS-1:0] enable_mask;
        input integer pattern_id;

        reg signed [7:0] op_a;
        reg signed [7:0] op_b;
        reg signed [WIDTH-1:0] product_value;

        begin
            @(negedge shadow_clk);

            en = enable_mask;

            for (i = 0; i < NUM_MACS; i = i + 1) begin
                case (pattern_id)
                    0: begin
                        case (i % 8)
                            0: begin op_a = 127; op_b = 127; end
                            1: begin op_a = -128; op_b = 127; end
                            2: begin op_a = -128; op_b = -128; end
                            3: begin op_a = 0; op_b = 127; end
                            4: begin op_a = 1; op_b = -1; end
                            5: begin op_a = -1; op_b = -1; end
                            6: begin op_a = 85; op_b = -93; end
                            default: begin op_a = -64; op_b = 32; end
                        endcase
                    end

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
        $dumpfile("simulation/v2/mac_puf_array_v2_64inst.vcd");
        $dumpvars(0, mac_puf_array_v2_64inst_tb);

        errors = 0;
        cycle_count = 0;
        lfsr = 32'h64C0FFEE;

        rst = 0;
        en = 0;
        a_bus = 0;
        b_bus = 0;

        apply_reset();

        // Cycle 1: All 64 MACs enabled, boundary operands
        run_array_cycle({NUM_MACS{1'b1}}, 0);

        // Cycle 2: Alternating enable mask
        run_array_cycle(64'hAAAAAAAAAAAAAAAA, 1);

        // Cycle 3: Complementary alternating enable mask
        run_array_cycle(64'h5555555555555555, 2);

        // Cycle 4: Deterministic pseudo-random enable mask
        lfsr = lfsr_next(lfsr);
        random_mask = {
            lfsr_next(lfsr), lfsr
        };
        run_array_cycle(random_mask, 3);

        // Cycle 5: Another deterministic pseudo-random mask
        lfsr = lfsr_next(lfsr);
        random_mask = {
            lfsr_next(lfsr), lfsr
        };
        run_array_cycle(random_mask, 4);

        // Cycle 6: All MACs disabled, accumulator hold check
        run_array_cycle(64'h0000000000000000, 5);

        $display("");
        $display("========================================");
        $display("       64-INSTANCE MAC ARRAY TEST");
        $display("========================================");
        $display("MAC instances : %0d", NUM_MACS);
        $display("Cycles        : %0d", cycle_count);
        $display("Errors        : %0d", errors);

        if (errors == 0)
            $display("ALL 64-INSTANCE ARRAY TESTS PASSED");
        else
            $display("64-INSTANCE ARRAY TEST FAILED");

        $display("========================================");

        $finish;
    end

endmodule
