
`timescale 1ns/1ps

module mac_puf_array_v3_tb;

    `ifndef MAC_COUNT
    `define MAC_COUNT 8
	`endif

    localparam integer NUM_MACS = `MAC_COUNT;
    localparam integer WIDTH = 24;

    reg clk = 0;
    reg shadow_clk = 0;
    reg rst = 1;

    reg [NUM_MACS-1:0] en_bus = 0;
    reg [NUM_MACS*8-1:0] a_bus = 0;
    reg [NUM_MACS*8-1:0] b_bus = 0;

    wire [NUM_MACS*WIDTH-1:0] acc_bus;
    wire [NUM_MACS*WIDTH-1:0] shadow_acc_bus;
    wire [NUM_MACS*WIDTH-1:0] error_vector_bus;
    wire [NUM_MACS-1:0] error_flag_bus;
    wire [NUM_MACS-1:0] shadow_valid_bus;

    reg signed [23:0] reference [0:NUM_MACS-1];

    reg signed [7:0] aa, bb;
    reg signed [15:0] product;
    reg signed [23:0] product_ext;
    reg signed [23:0] expected;

    integer i;
    integer errors = 0;
    integer checks = 0;

    // Main clock: rising edges at 4, 12, 20, ...
    always #4 clk = ~clk;

    // Shadow clock: rising edges at 5, 13, 21, ...
    initial begin
        #5;
        shadow_clk = 1;
        forever #4 shadow_clk = ~shadow_clk;
    end

    mac_puf_array_v3 #(
        .NUM_MACS(NUM_MACS),
        .WIDTH(WIDTH)
    ) dut (
        .clk(clk),
        .shadow_clk(shadow_clk),
        .rst(rst),
        .en_bus(en_bus),
        .a_bus(a_bus),
        .b_bus(b_bus),
        .acc_bus(acc_bus),
        .shadow_acc_bus(shadow_acc_bus),
        .error_vector_bus(error_vector_bus),
        .error_flag_bus(error_flag_bus),
        .shadow_valid_bus(shadow_valid_bus)
    );

    task automatic run_cycle;
        input integer pattern;

        reg signed [7:0] local_a [0:NUM_MACS-1];
        reg signed [7:0] local_b [0:NUM_MACS-1];
        reg local_en [0:NUM_MACS-1];

        begin
            // Change inputs after shadow capture, before next main edge.
            @(negedge shadow_clk);

            for (i = 0; i < NUM_MACS; i = i + 1) begin
                case (pattern)
                    0: begin
                        aa = i;
                        bb = 3;
                        en_bus[i] = 1;
                    end

                    1: begin
                        aa = -7;
                        bb = i - 4;
                        en_bus[i] = (i % 2);
                    end

                    2: begin
                        aa = (i * 13) - 64;
                        bb = 127 - i;
                        en_bus[i] = 1;
                    end

                    default: begin
                        aa = 0;
                        bb = 0;
                        en_bus[i] = 0;
                    end
                endcase

                a_bus[i*8 +: 8] = aa;
                b_bus[i*8 +: 8] = bb;

                local_a[i] = aa;
                local_b[i] = bb;
                local_en[i] = en_bus[i];
            end

            // Main edge updates authoritative accumulators.
            @(posedge clk);
            #0.1;

            for (i = 0; i < NUM_MACS; i = i + 1) begin
                product = local_a[i] * local_b[i];
                product_ext = {{8{product[15]}}, product};

                expected = local_en[i] ?
                    reference[i] + product_ext : reference[i];

                checks = checks + 1;

                if (acc_bus[i*WIDTH +: WIDTH] !== expected) begin
                    $display(
                        "FAIL MAIN pattern=%0d instance=%0d expected=%0d got=%0d",
                        pattern, i, expected,
                        $signed(acc_bus[i*WIDTH +: WIDTH])
                    );
                    errors = errors + 1;
                end

                reference[i] = expected;
            end

            // Shadow captures the same transaction snapshot.
            @(posedge shadow_clk);
            #0.1;

            for (i = 0; i < NUM_MACS; i = i + 1) begin
                checks = checks + 1;

                if (shadow_acc_bus[i*WIDTH +: WIDTH] !== reference[i]) begin
                    $display(
                        "FAIL SHADOW pattern=%0d instance=%0d expected=%0d got=%0d",
                        pattern, i, reference[i],
                        $signed(shadow_acc_bus[i*WIDTH +: WIDTH])
                    );
                    errors = errors + 1;
                end

                if (!shadow_valid_bus[i]) begin
                    $display("FAIL SHADOW VALID instance=%0d", i);
                    errors = errors + 1;
                end

                if (error_vector_bus[i*WIDTH +: WIDTH] !== {WIDTH{1'b0}} ||
                    error_flag_bus[i] !== 1'b0) begin
                    $display("FAIL ERROR COMPARISON instance=%0d", i);
                    errors = errors + 1;
                end
            end
        end
    endtask

    initial begin
        $dumpfile("simulation/v3/mac_puf_array_v3.vcd");
        $dumpvars(0, mac_puf_array_v3_tb);

        for (i = 0; i < NUM_MACS; i = i + 1)
            reference[i] = 0;

        // Keep reset active until a falling main-clock edge.
        repeat (2) @(posedge clk);
        @(negedge clk);
        rst = 0;

        run_cycle(0);
        run_cycle(1);
        run_cycle(2);
        run_cycle(3);

        $display("");
        $display("V3 ARRAY TEST SUMMARY");
        $display("Instances : %0d", NUM_MACS);
        $display("Checks    : %0d", checks);
        $display("Errors    : %0d", errors);

        if (errors == 0)
            $display("V3 ARRAY TEST PASSED");
        else
            $fatal(1, "V3 ARRAY TEST FAILED");

        $finish;
    end

endmodule
