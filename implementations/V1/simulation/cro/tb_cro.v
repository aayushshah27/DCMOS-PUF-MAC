`timescale 1ns/1ps
// Sweep all challenges for ONE chip (+seed) at one condition (+temp).
// Prints: RESP <seed> <temp> <challenge> <response_hex>
module tb_cro;
  integer sd, tp, nch, c, win;
  reg clk=0, rst=1, en=0;
  reg [7:0] challenge=0;
  wire [7:0] response;

  full_cro_puf dut(.challenge(challenge), .clk(clk), .enable(en), .rst(rst),
                   .response(response));
  always #5 clk = ~clk;

  initial begin
    if(!$value$plusargs("seed=%d", sd))  sd  = 1;
    if(!$value$plusargs("temp=%d", tp))  tp  = 0;
    if(!$value$plusargs("nch=%d",  nch)) nch = 256;
    if(!$value$plusargs("win=%d",  win)) win = 30000;
    en = 1;
    for (c=0; c<nch; c=c+1) begin
      challenge = c[7:0];
      rst = 1; #20; rst = 0;
      #(win);
      $display("RESP %0d %0d %0d %02h", sd, tp, c, response);
    end
    $finish;
  end
endmodule
