
`timescale 1ns/1ps

module mac_puf_array_v2_tb;

    parameter NUM_MACS = 8;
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

    integer errors;
    integer i;

    reg signed [WIDTH-1:0] expected [0:NUM_MACS-1];

    // DUT: 8-instance MAC array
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

    // Shadow clock: 1 ns phase shift
    initial begin
        shadow_clk = 0;
        #1;
        forever #4 shadow_clk = ~shadow_clk;
    end

    // Assign signed operands to an individual MAC
    task set_operands;
        input integer idx;
        input integer aval;
        input integer bval;
        begin
            a_bus[idx*8 +: 8] = aval;
            b_bus[idx*8 +: 8] = bval;
        end
    endtask

    // Check all main accumulator outputs
    task check_main;
        input integer cycle_num;
        begin
            for (i = 0; i < NUM_MACS; i = i + 1) begin
                if ($signed(acc_bus[i*WIDTH +: WIDTH]) !== expected[i]) begin
                    $display(
                        "FAIL: Cycle %0d MAC%0d main expected=%0d got=%0d",
                        cycle_num,
                        i,
                        expected[i],
                        $signed(acc_bus[i*WIDTH +: WIDTH])
                    );
                    errors = errors + 1;
                end
            end
        end
    endtask

    // Check shadow outputs and disagreement flags
    task check_shadow;
        input integer cycle_num;
        begin
            for (i = 0; i < NUM_MACS; i = i + 1) begin

                if ($signed(shadow_acc_bus[i*WIDTH +: WIDTH]) !== expected[i]) begin
                    $display(
                        "FAIL: Cycle %0d MAC%0d shadow expected=%0d got=%0d",
                        cycle_num,
                        i,
                        expected[i],
                        $signed(shadow_acc_bus[i*WIDTH +: WIDTH])
                    );
                    errors = errors + 1;
                end

                if (error_flag_bus[i] !== 1'b0) begin
                    $display(
                        "FAIL: Cycle %0d MAC%0d unexpected error flag",
                        cycle_num,
                        i
                    );
                    errors = errors + 1;
                end
            end
        end
    endtask

    initial begin

        $dumpfile("simulation/v2/mac_puf_array_v2_8inst.vcd");
        $dumpvars(0, mac_puf_array_v2_tb);

        errors = 0;
        rst = 1;
        en = 0;
        a_bus = 0;
        b_bus = 0;

        for (i = 0; i < NUM_MACS; i = i + 1)
            expected[i] = 0;

        // Reset
        #12;
        rst = 0;

        // ==========================================
        // CYCLE 1: Eight independent MAC operations
        // ==========================================

        @(negedge shadow_clk);

        en = 8'b11111111;

        set_operands(0,    5,   10);
        set_operands(1,   -2,    5);
        set_operands(2,  127,  127);
        set_operands(3, -128, -128);
        set_operands(4,    8,   -7);
        set_operands(5,   -9,   -9);
        set_operands(6,   12,    3);
        set_operands(7,  -15,    4);

        expected[0] = 50;
        expected[1] = -10;
        expected[2] = 16129;
        expected[3] = 16384;
        expected[4] = -56;
        expected[5] = 81;
        expected[6] = 36;
        expected[7] = -60;

        @(posedge clk);
        #0.1;
        check_main(1);

        @(posedge shadow_clk);
        #0.1;
        check_shadow(1);

        // ==========================================
        // CYCLE 2: Independent accumulation
        // ==========================================

        @(negedge shadow_clk);

        set_operands(0,   3,  4);
        set_operands(1,   4,  5);
        set_operands(2,   1,  1);
        set_operands(3,   2,  2);
        set_operands(4,  -3,  2);
        set_operands(5,   5,  5);
        set_operands(6,  -4,  3);
        set_operands(7,   7,  2);

        expected[0] = 62;
        expected[1] = 10;
        expected[2] = 16130;
        expected[3] = 16388;
        expected[4] = -62;
        expected[5] = 106;
        expected[6] = 24;
        expected[7] = -46;

        @(posedge clk);
        #0.1;
        check_main(2);

        @(posedge shadow_clk);
        #0.1;
        check_shadow(2);

        // ==========================================
        // CYCLE 3: Selective enable
        // MACs 0, 2, 4 and 6 enabled
        // ==========================================

        @(negedge shadow_clk);

        en = 8'b01010101;

        set_operands(0,   2,  2);
        set_operands(1,   9,  9);
        set_operands(2,  -2,  5);
        set_operands(3,   3,  3);
        set_operands(4,   4,  4);
        set_operands(5,   8,  8);
        set_operands(6,   2, -5);
        set_operands(7,   6,  6);

        expected[0] = 66;
        expected[1] = 10;
        expected[2] = 16120;
        expected[3] = 16388;
        expected[4] = -46;
        expected[5] = 106;
        expected[6] = 14;
        expected[7] = -46;

        @(posedge clk);
        #0.1;
        check_main(3);

        @(posedge shadow_clk);
        #0.1;
        check_shadow(3);

        // ==========================================
        // TEST SUMMARY
        // ==========================================

        $display("");
        $display("================================");
        $display("    8-INSTANCE MAC ARRAY TEST");
        $display("================================");
        $display("MAC instances : %0d", NUM_MACS);
        $display("Cycles        : 3");
        $display("Errors        : %0d", errors);

        if (errors == 0)
            $display("ALL 8-INSTANCE ARRAY TESTS PASSED");
        else
            $display("ARRAY TESTS FAILED");

        $display("================================");

        #2;
        $finish;
    end

endmodule
