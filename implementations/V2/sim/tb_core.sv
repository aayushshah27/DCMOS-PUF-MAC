`timescale 1ns/1ps
module tb_core;
    reg clk=0; always #4 clk=~clk;
    reg reset=1,start=0; reg [7:0] challenge=0;
    wire busy,done;wire [7:0] response,valid,overflow,active;
    wire [127:0] ca,cb;
`ifdef TEST_RO
    localparam CRO=0;
`else
    localparam CRO=1;
`endif
    puf_core #(.CRO(CRO),.N(8),.W(16),.WINDOW_CYCLES(128)) dut
        (.clk(clk),.reset(reset),.start(start),.challenge(challenge),
         .busy(busy),.done(done),.response(response),.valid(valid),
         .overflow(overflow),.counts_a(ca),.counts_b(cb),.active_challenge(active));
    integer c,k,hp,cfg,expected; reg [7:0] old_response; reg [127:0] old_ca;
    task measure(input [7:0] ch);
        begin
            @(negedge clk);challenge=ch;start=1;
            @(negedge clk);start=0;
            wait(busy);
            // Input changes must NOT change a running transaction.
            challenge=~ch;
            wait(done); #1;
            if(active!==ch) $fatal(1,"Challenge was not latched");
            for(k=0;k<8;k=k+1) begin
                if((^ca[k*16+:16]===1'bx) || (^cb[k*16+:16]===1'bx) || ca[k*16+:16]==0 || cb[k*16+:16]==0) $fatal(1,"No oscillator count");
                if(response[k] !== (ca[k*16+:16]>cb[k*16+:16])) $fatal(1,"Compare mismatch");
                if(valid[k] !== (ca[k*16+:16]!=cb[k*16+:16])) $fatal(1,"Tie flag mismatch");
            end
            for(k=0;k<8;k=k+1) begin
                cfg=0;
                if(CRO) begin
                    cfg=(((ch>>(k%8))&1)) | (((ch>>((k+1)%8))&1)<<1) | (((ch>>((k+2)%8))&1)<<2);
                    hp=2+((2*k)%7)+cfg;
                end else hp=2+((32*k+ch[7:4])%7);
                expected=1024/(2*hp);
                if(ca[k*16+:16] < expected-2 || ca[k*16+:16] > expected+2)
                    $fatal(1,"Count outside independent period/window bound");
            end
            if(overflow!==0) $fatal(1,"Unexpected overflow");
            old_response=response;old_ca=ca;
            repeat(20) @(negedge clk);
            if(response!==old_response || ca!==old_ca || !done || busy) $fatal(1,"Results not held");
        end
    endtask
    time rise_time;
    always @(posedge dut.run_ro) rise_time=$time;
    always @(negedge dut.run_ro) if(!reset && rise_time>0)
        if(($time-rise_time)!=1024) $fatal(1,"Wrong measurement window");
    initial begin
        repeat(4) @(negedge clk);reset=0;
        for(c=0;c<256;c=c+1) measure(c[7:0]);
        // start held high must not retrigger repeatedly.
        @(negedge clk); start=1;
        wait(busy);wait(done);
        repeat(400) @(negedge clk);
        if(busy || !done) $fatal(1,"Held start retriggered");
        @(negedge clk);start=0;
        // Reset aborts a transaction.
        repeat(2) @(negedge clk);start=1;
        @(negedge clk);start=0;
        wait(busy);@(negedge clk);reset=1;
        @(negedge clk);reset=0;
        if(busy || done || response!==0) $fatal(1,"Reset failed");
        $display("PASS: CRO=%0d, 256 challenges, latch, freeze, compare, masks, held start, reset",CRO);
        $finish;
    end
    initial begin #10000000; $fatal(1,"Timeout"); end
endmodule
