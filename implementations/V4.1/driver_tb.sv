`timescale 1ns/1ps
// Drive software-generated bus transactions at the GPIO boundary.
module driver_tb;
    reg clk=0, resetn=0;
    always #10 clk=~clk;
    reg [31:0] cmd=0, req, expected;
    wire [31:0] status;
    mac_control dut(.main_clk(clk),.shadow_clk(~clk),.resetn(resetn),.command(cmd),.status(status));
    integer fd,n,reads=0;
    initial begin
        fd=$fopen("driver.trace","r");
        if(!fd) $fatal(1,"Missing driver trace");
        repeat(6) @(negedge clk);
        resetn=1;
        repeat(6) @(negedge clk);
        while(!$feof(fd)) begin
            n=$fscanf(fd,"%h %h\n",req,expected);
            if(n==2) begin
                cmd=req;
                repeat(10) @(negedge clk);
                if (status!==expected) $fatal(1,"Read %d cmd=%h got=%h expected=%h",reads,req,status,expected);
                reads=reads+1;
            end
        end
        if(reads!=10002) $fatal(1,"Incomplete trace");
        $display("PASS driver status words=%d",reads);
        $finish;
    end
endmodule
