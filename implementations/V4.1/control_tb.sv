`timescale 1ns/1ps
module control_tb;
    reg clk=0;
    wire shadow=~clk;
    always #10 clk=~clk;
    reg resetn=0;
    reg [31:0] cmd=0;
    wire [31:0] status;
    mac_control dut(.main_clk(clk),.shadow_clk(shadow),.resetn(resetn),.command(cmd),.status(status));
    reg [23:0] model [0:3];
    reg seq;
    integer ops=0,reads=0,j;
    task automatic reset_mac;
        integer l;
        begin
            @(negedge clk); #2 cmd=32'h40000000;
            repeat(8) @(posedge clk);
            #1;
            if(status[30]!==1'b1 || status[31]!==1'b0 || status[29]!==1'b0) $fatal(1,"No reset");
            @(negedge clk); #2 cmd=0;
            repeat(8) @(posedge clk);
            #1;
            if(status[31:28]!==0) $fatal(1,"Startup");
            seq=0;
            for(l=0;l<4;l=l+1) model[l]=0;
        end
    endtask
    task automatic send(input signed [7:0] a,b,input [3:0] mask);
        integer l,p,waits;
        reg signed [15:0] product;
        reg [23:0] expect_data;
        begin
            product=a*b;
            seq=~seq;
            @(negedge clk); #2 cmd={seq,11'b0,mask,b,a};
            waits=0;
            while(status[31]!==seq && waits<16) begin
                @(posedge clk); #1 waits=waits+1;
            end
            if (waits>=16) $fatal(1,"Ack timeout");
            for(l=0;l<4;l=l+1) begin
                if(mask[l]) model[l]=model[l]+{{8{product[15]}},product};
                for(p=0;p<4;p=p+1) begin
                    @(negedge clk); #2 cmd[27:24]={l[1:0],p[1:0]};
                    repeat(2) @(posedge clk);
                    #1;
                    expect_data=p==3?24'h4104B4:(p==2?0:model[l]);
                    if(status!=={seq,3'b010,l[1:0],p[1:0],expect_data})
                       $fatal(1,"Transaction %0d lane %0d page %0d data %h expected %h",ops,l,p,status,expect_data);
                    reads=reads+1;
                end
            end
            ops=ops+1;
        end
    endtask
    initial begin
        repeat(5) @(posedge clk);
        resetn=1;
        reset_mac();
        repeat(520) send(127,127,15);
        send(127,12,15); send(1,3,15); send(127,127,15);
        reset_mac();
        send(-128,127,15); send(127,-1,15); send(85,85,15); send(0,0,0);
        repeat(10) begin
            send(127,127,15); send(-128,127,15); send(85,85,15);
            send(127,-1,15); send(0,0,0);
        end
        reset_mac();
        for(j=0;j<256;j=j+1)send($random,$random,j[3:0]);
        $display("PASS operations=%0d lanes=4 lane_checks=%0d register_reads=%0d",ops,ops*4,reads);
        $finish;
    end
    initial #5000000 $fatal(1,"Watchdog");
endmodule
