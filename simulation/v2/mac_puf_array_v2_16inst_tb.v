
`timescale 1ns/1ps

module mac_puf_array_v2_16inst_tb;

    parameter NUM_MACS = 16;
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

    integer errors;
    integer i;
    integer av;
    integer bv;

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

    // Main clock
    initial begin
        clk = 0;
        forever #4 clk = ~clk;
    end

    // Phase-shifted shadow clock (behavioral model)
    initial begin
        shadow_clk = 0;
        #1;
        forever #4 shadow_clk = ~shadow_clk;
    end

    task set_operands;
        input integer idx;
        input integer aval;
        input integer bval;
        begin
            a_bus[idx*8 +: 8] = aval;
            b_bus[idx*8 +: 8] = bval;
        end
    endtask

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
                        "FAIL: Cycle %0d MAC%0d ERROR FLAG",
                        cycle_num, k
                    );
                    errors = errors + 1;
                end
            end
        end
    endtask

    initial begin

        $dumpfile("simulation/v2/mac_puf_array_v2_16inst.vcd");
        $dumpvars(0, mac_puf_array_v2_16inst_tb);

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
        // CYCLE 1: All 16 MACs enabled
        // ==========================================

        @(negedge shadow_clk);

        en = 16'hFFFF;

        for (i = 0; i < NUM_MACS; i = i + 1) begin

            case (i)
                0: begin av = 127;  bv = 127;  end
                1: begin av = -128; bv = -128; end
                2: begin av = -128; bv = 127;  end
                3: begin av = 0;    bv = -128; end
                default: begin
                    av = ((i*13) % 181) - 90;
                    bv = ((i*7) % 15) - 7;
                end
            endcase

            set_operands(i, av, bv);
            expected[i] = av * bv;
        end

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

        en = 16'hFFFF;

        for (i = 0; i < NUM_MACS; i = i + 1) begin

            av = ((i*9) % 31) - 15;
            bv = ((i*5) % 17) - 8;

            set_operands(i, av, bv);
            expected[i] = expected[i] + (av * bv);
        end

        @(posedge clk);
        #0.1;
        check_main(2);

        @(posedge shadow_clk);
        #0.1;
        check_shadow(2);

        // ==========================================
        // CYCLE 3: Selective enable
        // MACs 0,2,4,...,14 enabled
        // ==========================================

        @(negedge shadow_clk);

        en = 16'h5555;

        for (i = 0; i < NUM_MACS; i = i + 1) begin

            av = (i * 7) - 50;
            bv = (i % 9) - 4;

            set_operands(i, av, bv);

            if (en[i])
                expected[i] = expected[i] + (av * bv);
        end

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
        $display("   16-INSTANCE MAC ARRAY TEST");
        $display("================================");
        $display("MAC instances : %0d", NUM_MACS);
        $display("Cycles        : 3");
        $display("Errors        : %0d", errors);

        if (errors == 0)
            $display("ALL 16-INSTANCE ARRAY TESTS PASSED");
        else
            $display("16-INSTANCE ARRAY TESTS FAILED");

        $display("================================");

        #2;
        $finish;
    end

endmodule
