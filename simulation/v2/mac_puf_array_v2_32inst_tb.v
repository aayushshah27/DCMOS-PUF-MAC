
`timescale 1ns/1ps

module mac_puf_array_v2_32inst_tb;

    parameter NUM_MACS = 32;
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

    reg signed [WIDTH-1:0] expected [0:NUM_MACS-1];

    reg [31:0] rng;
    reg [31:0] mask3;
    reg [31:0] mask4;

    integer errors;
    integer i;

    // ==========================================
    // DUT: 32-instance MAC array
    // ==========================================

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

    // Main clock: 125 MHz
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

    // ==========================================
    // Deterministic pseudo-random LFSR
    // ==========================================

    function [31:0] lfsr_next;
        input [31:0] state;
        begin
            lfsr_next = {
                state[30:0],
                state[31] ^ state[21] ^ state[1] ^ state[0]
            };
        end
    endfunction

    // ==========================================
    // Assign operands to an individual MAC
    // ==========================================

    task set_operands;
        input integer idx;
        input integer aval;
        input integer bval;
        begin
            a_bus[idx*8 +: 8] = aval;
            b_bus[idx*8 +: 8] = bval;
        end
    endtask

    // ==========================================
    // Check all main outputs
    // ==========================================

    task check_main;
        input integer cycle_num;
        integer k;
        begin
            for (k = 0; k < NUM_MACS; k = k + 1) begin
                if ($signed(acc_bus[k*WIDTH +: WIDTH]) !== expected[k]) begin
                    $display(
                        "FAIL: Cycle %0d MAC%0d MAIN expected=%0d got=%0d",
                        cycle_num, k, expected[k],
                        $signed(acc_bus[k*WIDTH +: WIDTH])
                    );
                    errors = errors + 1;
                end
            end
        end
    endtask

    // ==========================================
    // Check all shadow outputs and error flags
    // ==========================================

    task check_shadow;
        input integer cycle_num;
        integer k;
        begin
            for (k = 0; k < NUM_MACS; k = k + 1) begin

                if ($signed(shadow_acc_bus[k*WIDTH +: WIDTH]) !== expected[k]) begin
                    $display(
                        "FAIL: Cycle %0d MAC%0d SHADOW expected=%0d got=%0d",
                        cycle_num, k, expected[k],
                        $signed(shadow_acc_bus[k*WIDTH +: WIDTH])
                    );
                    errors = errors + 1;
                end

                if (error_flag_bus[k] !== 1'b0) begin
                    $display(
                        "FAIL: Cycle %0d MAC%0d unexpected error flag",
                        cycle_num, k
                    );
                    errors = errors + 1;
                end
            end
        end
    endtask

    // ==========================================
    // Run one complete parallel MAC cycle
    // ==========================================

    task run_cycle;
        input integer cycle_num;
        input [31:0] enable_mask;
        input integer offset;

        integer k;
        integer av;
        integer bv;

        begin
            // Update inputs away from active clock edges
            @(negedge shadow_clk);

            en = enable_mask;

            for (k = 0; k < NUM_MACS; k = k + 1) begin

                // Generate signed 8-bit operands: -128 to +127
                av = ((k*17 + cycle_num*23 + offset*11) % 256) - 128;
                bv = ((k*29 + cycle_num*7 + offset*13) % 256) - 128;

                set_operands(k, av, bv);

                // Independent reference accumulator
                if (enable_mask[k])
                    expected[k] = expected[k] + (av * bv);
            end

            // Main MAC capture
            @(posedge clk);
            #0.1;
            check_main(cycle_num);

            // Shadow capture
            @(posedge shadow_clk);
            #0.1;
            check_shadow(cycle_num);

            $display("Completed cycle %0d, enable mask = %h",
                     cycle_num, enable_mask);
        end
    endtask

    // ==========================================
    // MAIN TEST SEQUENCE
    // ==========================================

    initial begin

        $dumpfile("simulation/v2/mac_puf_array_v2_32inst.vcd");
        $dumpvars(0, mac_puf_array_v2_32inst_tb);

        errors = 0;
        rst = 1;
        en = 0;
        a_bus = 0;
        b_bus = 0;

        rng = 32'hC0FFEE12;
        mask3 = 0;
        mask4 = 0;

        for (i = 0; i < NUM_MACS; i = i + 1)
            expected[i] = 0;

        // Reset
        #12;
        rst = 0;

        // Cycle 1: All 32 MACs enabled
        run_cycle(1, 32'hFFFFFFFF, 1);

        // Cycle 2: Alternating MACs enabled
        run_cycle(2, 32'hAAAAAAAA, 2);

        // Cycle 3: First deterministic pseudo-random mask
        rng = lfsr_next(rng);
        mask3 = rng;

        run_cycle(3, mask3, 3);

        // Cycle 4: Second pseudo-random mask
        rng = lfsr_next(rng);
        mask4 = rng;

        run_cycle(4, mask4, 4);

        // Cycle 5: All MACs disabled, verify accumulator hold
        run_cycle(5, 32'h00000000, 5);

        // ==========================================
        // FINAL SUMMARY
        // ==========================================

        $display("");
        $display("========================================");
        $display("      32-INSTANCE MAC ARRAY TEST");
        $display("========================================");
        $display("MAC instances : %0d", NUM_MACS);
        $display("Cycles        : 5");
        $display("Errors        : %0d", errors);

        if (errors == 0)
            $display("ALL 32-INSTANCE ARRAY TESTS PASSED");
        else
            $display("32-INSTANCE ARRAY TESTS FAILED");

        $display("========================================");

        #2;
        $finish;
    end

endmodule

