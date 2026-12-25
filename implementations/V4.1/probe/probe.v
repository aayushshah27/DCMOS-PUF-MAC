`timescale 1ns/1ps
module probe #(parameter N=1, parameter real PHASE=180.0) (
    input clk125, rst_in, input [16:0] word, output reg mismatch
);
    wire fb, feedback, m, s, main_clk, shadow_clk, locked;
    MMCME2_BASE #(
        .CLKIN1_PERIOD(8.0), .DIVCLK_DIVIDE(1), .CLKFBOUT_MULT_F(8.0),
        .CLKOUT0_DIVIDE_F(20.0), .CLKOUT1_DIVIDE(20), .CLKOUT1_PHASE(PHASE)
    ) mmcm (
        .CLKIN1(clk125), .CLKFBIN(feedback), .CLKFBOUT(fb),
        .CLKOUT0(m), .CLKOUT1(s), .LOCKED(locked),
        .RST(1'b0), .PWRDWN(1'b0)
    );
    BUFG feedback_buf (.I(fb), .O(feedback));
    BUFG main_buf (.I(m), .O(main_clk));
    BUFG shadow_buf (.I(s), .O(shadow_clk));

    // Bench holds rst_in through lock. Launch reset and operands in the same domain.
    reg rst=1'b1;
    (* shreg_extract="no" *) reg [17*N-1:0] stream;
    always @(posedge main_clk) begin
        rst <= rst_in;
        if (rst_in) stream <= 0;
        else stream <= (stream << 17) | word;
    end
    wire [N-1:0] en, flags, ready;
    wire [8*N-1:0] a,b;
    genvar i;
    generate for(i=0;i<N;i=i+1) begin: lane
        assign {en[i],b[8*i+:8],a[8*i+:8]} = stream[17*i+:17];
    end endgenerate
    mac_puf_array_v4 #(.NUM_MACS(N), .WIDTH(24)) dut (
        .clk(main_clk), .shadow_clk(shadow_clk), .rst(rst),
        .a_bus(a), .b_bus(b), .en_bus(en), .error_flag_bus(flags),
        .compare_valid_bus(ready)
    );
    // At the next observation edge read the completed pair before Q changes.
    (* keep="true" *) reg [N-1:0] observed;
    always @(posedge shadow_clk) begin
        observed <= flags & ready;
        mismatch <= |observed;
    end
endmodule
