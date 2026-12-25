`timescale 1ps/1ps
module tb_phase;
    logic ref100=0, reset=1, request=0, up=0;
    always #5000 ref100=~ref100;
    wire main_clk, shadow_clk, locked, ready, busy, fault, done, launch_q, sample_q;
    wire signed [11:0] steps;
    phase_lab dut(.*);
    integer fd, count=0, ack=0, sent=0, obs=0, mismatches=0, failures=0;
    integer last_main=0, initial_main=0, measured_ps, target_ps;
    logic active=0, in_flight=0, last_ps=0, check_sample=0, disagree=0;
    always @(posedge main_clk) if(active) begin
        if (last_main!=0 && ($time-last_main)!=20000) $fatal(1,"Main clock moved");
        last_main=$time;
    end
    always @(posedge ref100) if(active) begin
        if (!locked || fault) $fatal(1,"Unexpected unlock or controller fault");
        if(dut.psen) begin
            if(last_ps || in_flight || dut.psincdec!==up) $fatal(1,"Bad request");
            sent=sent+1;
            in_flight=1;
        end
        if(dut.psdone) begin
            if(!in_flight) $fatal(1,"Unexpected PSDONE");
            in_flight=0;
            ack=ack+1;
        end
        last_ps=dut.psen;
    end
    task automatic step(input logic direction);
        begin
            wait(ready);
            @(negedge ref100); up=direction; request=1;
            @(negedge ref100); request=0;
            if(!busy) $fatal(1,"Command lost");
            wait(done);
            count=count+(direction?1:-1);
            #1;
            if(steps!==count || ack!=sent || busy) $fatal(1,"Bad completion");
        end
    endtask
    task automatic measure;
        integer t0,t1,idx,err;
        logic expected;
        begin
            repeat(5) @(posedge main_clk);
            for(idx=0;idx<4;idx=idx+1) begin
                @(posedge main_clk); t0=$time;
                #100; expected=launch_q;
                @(posedge shadow_clk); t1=$time;
                #100;
                measured_ps=t1-t0;
                target_ps=10000+$rtoi(count*1000.0/56.0);
                err=measured_ps-target_ps;
                disagree=(sample_q!==expected);
                check_sample=1;
                if ((sample_q!==0 && sample_q!==1) || (expected!==0 && expected!==1))
                    $fatal(1,"Unknown data");
                if(err>5 || err< -5 || (t0%20000)!=initial_main ||
                   disagree!=(measured_ps<9600)) failures=failures+1;
                mismatches=mismatches+disagree;
                obs=obs+1;
                $fdisplay(fd,"%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0.4f,%0d,%0d,%0d,%0d",
                    obs,ack,count,t0,t1,target_ps,measured_ps,measured_ps*0.018,
                    expected,sample_q,disagree,locked);
                if(idx==0) $display("EDGE steps=%0d expected_ps=%0d observed_ps=%0d disagree=%0d",count,target_ps,measured_ps,disagree);
                #500;check_sample=0;
            end
        end
    endtask
    initial begin
        fd=$fopen("phase.csv","w");
        if(!fd) $fatal(1,"CSV failed");
        $fdisplay(fd,"sample,acknowledged,steps,main_ps,shadow_ps,target_ps,measured_ps,measured_deg,launched,sampled,disagree,locked");
        #200000;reset=0;
        wait(ready);repeat(12) @(posedge main_clk);
        initial_main=$time%20000;
        @(negedge ref100);active=1;
        measure();
        step(0);measure();
        repeat(27) step(0);measure();
        repeat(28) step(0);measure();
        repeat(28) step(1);measure();
        repeat(28) step(1);measure();
        repeat(28) step(1);measure();
        repeat(28) step(1);measure();
        repeat(56) step(0);measure();
        $fclose(fd);
        if(failures || ack!=224 || sent!=224 || count!=0 || obs!=36 || mismatches!=12)
            $fatal(1,"LAB_FAIL failures=%0d ack=%0d disagreements=%0d",failures,ack,mismatches);
        $display("PHASE_LAB_PASS requests=%0d acknowledgements=%0d samples=%0d synthetic_mismatches=%0d",sent,ack,obs,mismatches);
        $finish;
    end
    initial #150000000 $fatal(1,"Timeout");
endmodule
