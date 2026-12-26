`timescale 1ps/1ps
// Functional GPIO replay. No SDF or FPGA model. Shadow clock moves in the
// stub after PSEN and PSDONE is returned after a bounded wait.
module trace_tb;
    localparam N=`LANES;
    reg main_clk=0,shadow_clk=0,resetn=0,ps_resetn=0,locked=0,psdone=0;
    reg [31:0] command=0;
    wire [31:0] status;
    wire psen,psincdec;
    acquire_core #(.N(N)) dut(.*);
    always #10000 main_clk=~main_clk;
    integer off=0;
    always begin
        @(posedge main_clk);
        #(10000+off*1000/56) shadow_clk=1;
        #2500 shadow_clk=0;
    end
    integer countdown=0, np=0;
    reg direction;
    always @(posedge main_clk) begin
        psdone<=0;
        if (psen) begin
            if (countdown!=0) $fatal(1,"Overlapping PSEN");
            countdown=12; direction=psincdec; np=np+1;
        end else if (countdown!=0) begin
            if (psincdec!==direction) $fatal(1,"Direction changed");
            countdown=countdown-1;
            if (countdown==0) begin
                psdone<=1;
                off=direction ? off+1 : off-1;
            end
        end
    end
    integer f,n,i,waits,words=0,caps=0;
    reg [31:0] req,expected;
    initial begin
        f=$fopen("tests/driver.trace","r");
        if(!f) $fatal(1,"Missing trace");
        repeat(6) @(negedge main_clk);ps_resetn=1;locked=1;
        repeat(12) @(negedge main_clk);resetn=1;
        repeat(5) @(negedge main_clk);
        while(!$feof(f)) begin
            n=$fscanf(f,"%h %h\n",req,expected);
            if(n==2) begin
                command=req;
                waits=0;
                while(status[31]!==req[31] && waits<700) begin
                    @(negedge main_clk);
                    waits=waits+1;
                end
                if(status!==expected) $fatal(1,"word %0d request %h got %h expected %h",words,req,status,expected);
                if(req[30:29]==2) begin
                    caps=caps+1;
                    for(i=0;i<N;i=i+1) begin
                        if(dut.main_hold[24*i+:24]!==24'd8403209 || dut.shadow_hold[24*i+:24]!==24'd8403209 ||
                           dut.valid_hold[i]!==1'b1) $fatal(1,"Lane %0d capture mismatch",i);
                    end
                end
                words=words+1;
                repeat(2) @(negedge main_clk);
                if(status!==expected) $fatal(1,"Status not held");
            end
        end
        if (np!=56 || caps!=4 || off!=0 || dut.steps!==0) $fatal(1,"Trace incomplete");
        $display("PASS GPIO replay lanes=%0d captures=%0d phase_commands=%0d words=%0d",N,caps,np,words);
        $finish;
    end
    initial #500000000 $fatal(1,"Timeout");
endmodule
