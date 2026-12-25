`timescale 1ns/1ps
// Controller unit tests independent of the MMCM simulation model.
module tb_faults;
    logic psclk=0, reset=1, locked=0, request=0, up=1, psdone=0;
    wire psen, psincdec, busy, fault, done, ready;
    wire signed [11:0] steps;
    integer pulses=0;
    phase_control dut(.*);
    always #5 psclk=~psclk;
    always @(posedge psclk) if(psen) pulses=pulses+1;
    task tick; @(negedge psclk); endtask
    initial begin
        tick(); reset=0; request=1; tick(); request=0; tick();
        if(psen || busy || ready || pulses!=0) $fatal(1,"Pre-lock request accepted");
        locked=1; repeat(4) tick(); request=1; tick();
        if(!busy || !psen || !psincdec) $fatal(1,"Request");
        up=0; repeat(3) tick(); request=0;tick();request=1;tick();
        if(!psincdec || psen || steps!=0 || pulses!=1) $fatal(1,"Busy rejection");
        psdone=1;tick();psdone=0;repeat(3) tick();
        if(pulses!=1 || steps!=1 || busy) $fatal(1,"Held-high retrigger");
        request=0;tick();request=1;tick();request=0;repeat(68) tick();
        if(!fault || busy || steps!=1 || pulses!=2) $fatal(1,"Timeout");
        reset=1;tick();reset=0;repeat(4) tick();
        if(!ready || steps!=0 || fault) $fatal(1,"Reset recovery");
        request=1;tick();request=0;locked=0;repeat(4) tick();
        if(!fault || ready || busy) $fatal(1,"Unlock");
        $display("PASS pre-lock, busy rejection, held request, timeout, reset recovery, lock loss");
        $finish;
    end
endmodule
