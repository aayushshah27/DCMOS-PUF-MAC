`timescale 1ns/1ps
module puf_core #(
    parameter integer CRO=1, N=8, W=24,
    parameter integer WINDOW_CYCLES=12500, SETTLE_CYCLES=16,
    // 0: six config bits per Fig. 5; 1: same A/B cfg within each pair.
    parameter integer SHARED_CFG=0
)(input wire clk, input wire reset, input wire start,
  input wire [7:0] challenge,
  output reg busy=0, output reg done=0,
  output reg [N-1:0] response=0, valid=0, overflow=0,
  output reg [N*W-1:0] counts_a=0, counts_b=0,
  output wire [7:0] active_challenge);
    localparam IDLE=0, CLEAR=1, ARM=2, RUN=3, STOP=4, CAPTURE=5;
    reg [2:0] state=IDLE;
    reg [31:0] timer=0;
    reg start_d=0;
    reg [7:0] ch=0;
    reg run_ro=0, clear_ro=1;
    assign active_challenge=ch;
    wire [N*W-1:0] raw_a, raw_b;
    wire [N-1:0] ov_a, ov_b;
    (* ASYNC_REG="TRUE" *) reg [N*W-1:0] a_meta=0, a_sync=0, b_meta=0, b_sync=0;
    (* ASYNC_REG="TRUE" *) reg [N-1:0] oa_meta=0, oa_sync=0, ob_meta=0, ob_sync=0;
    // Bundled stopped-bus transfer: not coherent DURING oscillation.
    // Only use sync outputs AFTER STOP waits SETTLE_CYCLES clocks.
    always @(posedge clk) begin
        a_meta<=raw_a; a_sync<=a_meta; b_meta<=raw_b; b_sync<=b_meta;
        oa_meta<=ov_a; oa_sync<=oa_meta; ob_meta<=ov_b; ob_sync<=ob_meta;
    end
    genvar k;
    generate for(k=0;k<N;k=k+1) begin: bit_cell
        wire [2:0] cfg_a={ch[(k+2)%8],ch[(k+1)%8],ch[k%8]};
        wire [2:0] cfg_b=SHARED_CFG ? cfg_a :
            {ch[(k+5)%8],ch[(k+4)%8],ch[(k+3)%8]};
        (* KEEP="TRUE", CLOCK_BUFFER_TYPE="NONE" *) wire osc_a, osc_b;
        puf_bank #(.CRO(CRO),.ID(2*k)) bank_a
            (.enable(run_ro),.select_ro(ch[7:4]),.cfg(cfg_a),.osc(osc_a));
        puf_bank #(.CRO(CRO),.ID(2*k+1)) bank_b
            (.enable(run_ro),.select_ro(ch[3:0]),.cfg(cfg_b),.osc(osc_b));
        puf_edge_counter #(.W(W)) counter_a(.osc(osc_a),.clear(clear_ro),
            .count(raw_a[k*W+:W]),.overflow(ov_a[k]));
        puf_edge_counter #(.W(W)) counter_b(.osc(osc_b),.clear(clear_ro),
            .count(raw_b[k*W+:W]),.overflow(ov_b[k]));
    end endgenerate
    integer i;
    always @(posedge clk) begin
        start_d<=start;
        if (reset) begin
            state<=IDLE; busy<=0; done<=0; run_ro<=0; clear_ro<=1;
            timer<=0; ch<=0; response<=0; valid<=0; overflow<=0;
            counts_a<=0; counts_b<=0; start_d<=0;
        end else begin
            case(state)
            IDLE: if(start && !start_d) begin
                ch<=challenge; busy<=1; done<=0; valid<=0; overflow<=0;
                clear_ro<=1; run_ro<=0; timer<=0; state<=CLEAR;
            end
            CLEAR: if(timer==SETTLE_CYCLES-1) begin
                clear_ro<=0; timer<=0; state<=ARM;
            end else timer<=timer+1;
            ARM: if(timer==SETTLE_CYCLES-1) begin
                run_ro<=1; timer<=0; state<=RUN;
            end else timer<=timer+1;
            RUN: if(timer==WINDOW_CYCLES-1) begin
                run_ro<=0; timer<=0; state<=STOP;
            end else timer<=timer+1;
            STOP: if(timer==SETTLE_CYCLES-1) begin
                state<=CAPTURE;
            end else timer<=timer+1;
            CAPTURE: begin
                counts_a<=a_sync; counts_b<=b_sync;
                for(i=0;i<N;i=i+1) begin
                    response[i]<=a_sync[i*W+:W]>b_sync[i*W+:W];
                    overflow[i]<=oa_sync[i] | ob_sync[i];
                    // A tie remains response=0, but is marked invalid.
                    valid[i]<=(a_sync[i*W+:W]!=0) && (b_sync[i*W+:W]!=0)
                        && (a_sync[i*W+:W]!=b_sync[i*W+:W])
                        && !oa_sync[i] && !ob_sync[i];
                end
                busy<=0; done<=1; state<=IDLE;
            end
            default: begin state<=IDLE; busy<=0; run_ro<=0; clear_ro<=1; end
            endcase
        end
    end
endmodule
