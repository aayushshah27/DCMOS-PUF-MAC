
`timescale 1ns/1ps

// CRO-PUF demo, challenge-sensitive: the two CROs in each pair get opposite

// configs derived from the switches, so changing SW changes their relative

// frequency -> response flips. Counters clocked by the oscillators.

module cro_demo (

    input  wire       CLK,

    input  wire [1:0] SW,

    input  wire       BTN,

    output reg  [1:0] LED

);

    localparam integer WINBITS = 20;

    reg [WINBITS-1:0] tmr  = 0;

    reg               gate = 1'b0;

    reg               grst = 1'b1;



    // opposite config mappings per pair -> strong challenge sensitivity

    wire [2:0] cfgA0 = {SW[1], SW[0], SW[1]};

    wire [2:0] cfgB0 = ~cfgA0;

    wire [2:0] cfgA1 = {SW[0], SW[1], SW[0]};

    wire [2:0] cfgB1 = ~cfgA1;



    wire o0a, o0b, o1a, o1b;

    (* DONT_TOUCH="yes" *) cro_cell p0a (.en(gate), .cfg(cfgA0), .out(o0a));

    (* DONT_TOUCH="yes" *) cro_cell p0b (.en(gate), .cfg(cfgB0), .out(o0b));

    (* DONT_TOUCH="yes" *) cro_cell p1a (.en(gate), .cfg(cfgA1), .out(o1a));

    (* DONT_TOUCH="yes" *) cro_cell p1b (.en(gate), .cfg(cfgB1), .out(o1b));



    reg [27:0] c0a=0, c0b=0, c1a=0, c1b=0;

    always @(posedge o0a or posedge grst) if (grst) c0a<=0; else c0a<=c0a+1;

    always @(posedge o0b or posedge grst) if (grst) c0b<=0; else c0b<=c0b+1;

    always @(posedge o1a or posedge grst) if (grst) c1a<=0; else c1a<=c1a+1;

    always @(posedge o1b or posedge grst) if (grst) c1b<=0; else c1b<=c1b+1;



    always @(posedge CLK) begin

        tmr <= tmr + 1'b1;

        if (BTN) begin

            tmr<=0; gate<=1'b0; grst<=1'b1; LED<=2'b00;

        end else begin

            if (tmr == 0)      begin grst<=1'b1; gate<=1'b0; end

            else if (tmr == 4) begin grst<=1'b0; gate<=1'b1; end

            else if (&tmr) begin

                gate <= 1'b0;

                LED[0] <= (c0a > c0b);

                LED[1] <= (c1a > c1b);

            end

        end

    end

endmodule

