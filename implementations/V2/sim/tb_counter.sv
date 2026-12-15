`timescale 1ns/1ps
module tb_counter;
    reg osc=0,clear=0; wire [3:0] count; wire overflow;
    puf_edge_counter #(.W(4)) dut(.osc(osc),.clear(clear),.count(count),.overflow(overflow));
    integer i;
    initial begin
        #1;clear=1;#1;clear=0;
        for(i=1;i<=19;i=i+1) begin
            #2;osc=1;#1;
            if(count!==(i%16)) $fatal(1,"Edge count mismatch");
            if(overflow !== (i>=16)) $fatal(1,"Overflow mismatch");
            #2;osc=0;
        end
        clear=1;#1;
        if(count!==0 || overflow!==0) $fatal(1,"Clear mismatch");
        $display("PASS: edge counter, wrap flag, reset");$finish;
    end
endmodule
