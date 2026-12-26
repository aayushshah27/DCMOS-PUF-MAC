`timescale 1ns/1ps
// Only the dedicated Zynq pins reach the package boundary.
module pynq_mac(
    inout wire [14:0] DDR_addr, inout wire [2:0] DDR_ba,
    inout wire DDR_cas_n, DDR_ck_n, DDR_ck_p, DDR_cke, DDR_cs_n,
    inout wire [3:0] DDR_dm, inout wire [31:0] DDR_dq,
    inout wire [3:0] DDR_dqs_n, DDR_dqs_p,
    inout wire DDR_odt, DDR_ras_n, DDR_reset_n, DDR_we_n,
    inout wire FIXED_IO_ddr_vrn, FIXED_IO_ddr_vrp,
    inout wire [53:0] FIXED_IO_mio,
    inout wire FIXED_IO_ps_clk, FIXED_IO_ps_porb, FIXED_IO_ps_srstb
);
    wire [31:0] command,status;
    wire main_clk,shadow_clk,resetn,ps_resetn,locked,ref100;
    wire fb_raw, fb, c0, c1, psen, psincdec, psdone;
    MMCME2_ADV #(
        .CLKIN1_PERIOD(10.000), .DIVCLK_DIVIDE(1), .CLKFBOUT_MULT_F(10.0),
        .CLKFBOUT_USE_FINE_PS("FALSE"),
        .CLKOUT0_DIVIDE_F(20.0), .CLKOUT0_PHASE(0.0), .CLKOUT0_USE_FINE_PS("FALSE"),
        .CLKOUT1_DIVIDE(20), .CLKOUT1_PHASE(180.0), .CLKOUT1_USE_FINE_PS("TRUE")
    ) mmcm (
        .CLKIN1(ref100), .CLKINSEL(1'b1), .CLKIN2(1'b0), .CLKFBIN(fb),
        .CLKFBOUT(fb_raw), .CLKOUT0(c0), .CLKOUT1(c1), .LOCKED(locked),
        .RST(~ps_resetn), .PWRDWN(1'b0), .PSCLK(main_clk), .PSEN(psen),
        .PSINCDEC(psincdec), .PSDONE(psdone),
        .DADDR(7'd0), .DI(16'd0), .DWE(1'b0), .DEN(1'b0), .DCLK(1'b0)
    );
    BUFG fb_buf(.I(fb_raw),.O(fb));
    BUFG main_buf(.I(c0),.O(main_clk));
    BUFG shadow_buf(.I(c1),.O(shadow_clk));
    system system_i (.*);
    acquire_core #(.N(32)) core (.*);
endmodule
