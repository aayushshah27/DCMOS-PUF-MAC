`timescale 1ns/1ps
module tb_sweep;
    reg clk=0;always #4 clk=~clk;
    reg reset=1,start=0;reg [7:0] challenge=0;
    wire busy,done;wire [7:0] response,valid,overflow,active;
    wire [191:0] ca,cb;
`ifdef TEST_RO
    localparam CRO=0;
`else
    localparam CRO=1;
`endif
    puf_core #(.CRO(CRO),.WINDOW_CYCLES(256)) dut
        (.clk(clk),.reset(reset),.start(start),.challenge(challenge),.busy(busy),.done(done),
        .response(response),.valid(valid),.overflow(overflow),.counts_a(ca),.counts_b(cb),.active_challenge(active));
    integer c,chip,env,trial,dummy;
    initial begin
        chip=0;env=0;trial=0;
        dummy=$value$plusargs("CHIP=%d",chip);dummy=$value$plusargs("ENV=%d",env);
        dummy=$value$plusargs("TRIAL=%d",trial);
        repeat(5) @(negedge clk);reset=0;
        for(c=0;c<256;c=c+1) begin
            @(negedge clk);challenge=c;start=1;
            @(negedge clk);start=0;
            wait(done);#1;
            if((^response)===1'bx || (^ca)===1'bx || (^cb)===1'bx) $fatal(1,"Unknown simulation result");
            $display("DATA,%0d,%0d,%0d,%0d,%0d,%0d,%0d",chip,env,trial,c,response,valid,overflow);
        end
        $finish;
    end
    initial begin #10000000;$fatal(1,"Sweep timeout");end
endmodule
