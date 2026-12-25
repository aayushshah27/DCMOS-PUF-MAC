`timescale 1ps/1ps
// Standalone bench, not a PYNQ board top. Reference also drives the PS interface.
module phase_lab(
    input wire ref100, reset, request, up,
    output wire locked, ready, busy, done, fault,
    output wire signed [11:0] steps,
    output wire main_clk, shadow_clk,
    output logic launch_q = 0, sample_q = 0
);
    wire fb_raw, fb, c0, c1, psen, psincdec, psdone;
    MMCME2_ADV #(
        .CLKIN1_PERIOD(10.000), .DIVCLK_DIVIDE(1), .CLKFBOUT_MULT_F(10.0),
        .CLKFBOUT_USE_FINE_PS("FALSE"),
        .CLKOUT0_DIVIDE_F(20.0), .CLKOUT0_PHASE(0.0), .CLKOUT0_USE_FINE_PS("FALSE"),
        .CLKOUT1_DIVIDE(20), .CLKOUT1_PHASE(180.0), .CLKOUT1_USE_FINE_PS("TRUE")
    ) mmcm (
        .CLKIN1(ref100), .CLKINSEL(1'b1), .CLKIN2(1'b0), .CLKFBIN(fb),
        .CLKFBOUT(fb_raw), .CLKOUT0(c0), .CLKOUT1(c1), .LOCKED(locked),
        .RST(reset), .PWRDWN(1'b0), .PSCLK(ref100), .PSEN(psen),
        .PSINCDEC(psincdec), .PSDONE(psdone),
        .DADDR(7'd0), .DI(16'd0), .DWE(1'b0), .DEN(1'b0), .DCLK(1'b0)
    );
    BUFG fb_buf(.I(fb_raw),.O(fb));
    BUFG main_buf(.I(c0),.O(main_clk));
    BUFG shadow_buf(.I(c1),.O(shadow_clk));
    phase_control controller(.psclk(ref100),.reset(reset),.locked(locked),.request(request),
        .up(up),.psdone(psdone),.psen(psen),.psincdec(psincdec),.ready(ready),
        .busy(busy),.fault(fault),.done(done),.steps(steps));

    // Toggle data each cycle. Ignore samples during lock acquisition and movement.
    wire [24:0] taps;
    always @(posedge main_clk) launch_q <= ~launch_q;
    assign taps[0] = launch_q;
    for(genvar i=0;i<24;i=i+1) begin : link
        wire lut_q;
        (* DONT_TOUCH = "TRUE" *) LUT1 #(.INIT(2'b10)) stage(.I0(taps[i]),.O(lut_q));
        // Illustrative RTL test delay only. Post-route timing must use its own SDF.
        assign
        // synthesis translate_off
        #400
        // synthesis translate_on
        taps[i+1] = lut_q;
    end
    always @(posedge shadow_clk) sample_q <= taps[24];
endmodule
