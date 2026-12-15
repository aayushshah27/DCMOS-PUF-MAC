`timescale 1ns/1ps
module puf_demo #(parameter integer CRO=1, WINDOW_CYCLES=12500)
(input wire clk, input wire [1:0] sw, input wire [1:0] btn,
 output wire [3:0] led);
    (* ASYNC_REG="TRUE" *) reg [3:0] meta=0, sync=0;
    reg [3:0] previous=0, stable=0;
    reg [18:0] debounce=0;
    always @(posedge clk) begin
        meta<={btn,sw}; sync<=meta; previous<=sync;
        if(sync!=previous) debounce<=0;
        else if(!(&debounce)) debounce<=debounce+1'b1;
        else stable<=sync;
    end
    wire busy, done;
    wire [1:0] response, valid, overflow;
    wire [47:0] ca, cb;
    wire [7:0] active;
    puf_core #(.CRO(CRO),.N(2),.WINDOW_CYCLES(WINDOW_CYCLES)) core
        (.clk(clk),.reset(stable[3]),.start(stable[2]),
         .challenge({6'b0,stable[1:0]}),.busy(busy),.done(done),
         .response(response),.valid(valid),.overflow(overflow),
         .counts_a(ca),.counts_b(cb),.active_challenge(active));
    assign led={done && (&valid),busy,response};
endmodule
