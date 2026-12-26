`timescale 1ns/1ps
// AXI GPIO single-outstanding request channel. Hold command until status[31] echoes it.
// [30:29] = info / single phase step / deterministic capture / read a held lane.
module acquire_core #(parameter integer N=32)(
    input wire main_clk,shadow_clk,resetn,ps_resetn,locked,psdone,
    output wire psen,psincdec,
    input wire [31:0] command, output reg [31:0] status
);
    localparam [3:0] IDLE=0, DISPATCH=1, PHASE=2, CLEAR=3, PRIME=4, GAP=5,
                     LAUNCH=6, COMMIT=7, HOLD=8, SETTLE=9, RESP=10, READ=11;
    localparam [7:0] LANES=N;
    reg [3:0] state;
    reg [31:0] cmd;
    reg [9:0] left;
    reg [23:0] result;
    reg is_valid, have_record, req, save_pair, mac_rst;
    wire ready, busy, fault, done;
    wire signed [11:0] steps;
    // Start only when main_clk has run. A later loss of lock invalidates the
    // position until a full reset or reprogram. A MAC reset never zeroes phase.
    reg [3:0] boot=0;
    always @(posedge main_clk) boot <= ps_resetn ? {boot[2:0],1'b1} : 0;
    phase_control phase(.psclk(main_clk),.reset(!boot[3]),.locked(locked),
        .request(req),.up(cmd[0]),.psdone(psdone),.psen(psen),.psincdec(psincdec),
        .busy(busy),.fault(fault),.done(done),.ready(ready),.steps(steps));

    (* DONT_TOUCH="TRUE" *) reg [N*8-1:0] a_lanes, b_lanes;
    (* DONT_TOUCH="TRUE" *) reg [N-1:0] en;
    wire [N*24-1:0] m,s;
    wire [N-1:0] valid;
    mac_puf_array_v4 #(.NUM_MACS(N),.WIDTH(24)) lanes(
        .clk(main_clk),.shadow_clk(shadow_clk),.rst(mac_rst),
        .a_bus(a_lanes),.b_bus(b_lanes),.en_bus(en),.acc_bus(m),.shadow_acc_bus(s),
        .compare_valid_bus(valid),.error_vector_bus(),.error_flag_bus(),.shadow_valid_bus());
    // At the first shadow edge after commit the prior shadow Q still holds
    // the early sample. Its contents stay frozen while software pages through.
    (* KEEP="TRUE" *) reg [N*24-1:0] early;
    (* KEEP="TRUE" *) reg [N-1:0] early_valid;
    always @(posedge shadow_clk) if(save_pair) begin
        early <= s;
        early_valid <= valid;
    end
    (* KEEP="TRUE" *) reg [N*24-1:0] main_hold, shadow_hold;
    (* KEEP="TRUE" *) reg [N-1:0] valid_hold;
    wire [4:0] lane_id=cmd[4:0];
    wire [23:0] main_word=main_hold[24*lane_id+:24];
    wire [23:0] shadow_word=shadow_hold[24*lane_id+:24];

    always @(posedge main_clk) begin
        req<=0; save_pair<=0; en<=0; a_lanes<=0; b_lanes<=0;
        if (!resetn) begin
            status<=0; cmd<=0; state<=IDLE; mac_rst<=1;
            have_record<=0; is_valid<=0; left<=0; result<=0;
        end else if (fault) begin
            status<={command[31:29],1'b1,28'd0};
            state<=IDLE; mac_rst<=1; have_record<=0;
        end else case (state)
          IDLE: if(ready && command[31]!=status[31]) begin
              cmd<=command; state<=DISPATCH; is_valid<=0;
          end
          DISPATCH: case(cmd[30:29])
            0: begin
                result<=cmd[0] ? {12'd0,steps} : {16'h4A32,LANES};
                is_valid<=1; state<=RESP;
            end
            1: begin
                have_record<=0;
                if((cmd[0] && steps>=0) || (!cmd[0] && steps<= -224)) begin
                    result<=0; state<=RESP;
                end else begin req<=1;state<=PHASE; end
            end
            2: begin
                mac_rst<=1; have_record<=0; state<=CLEAR;
            end
            3: state<=READ;
          endcase
          PHASE: if(done) begin
              result<={12'd0,steps}; is_valid<=1; state<=RESP;
          end
          CLEAR: begin mac_rst<=0; left<=520; state<=PRIME; end
          PRIME: begin
              en<={N{1'b1}}; a_lanes<={N{cmd[7:0]}}; b_lanes<={N{cmd[15:8]}};
              left<=left-1'b1;
              if(left==1) state<=GAP;
          end
          GAP: state<=LAUNCH;
          LAUNCH: begin
              en<={N{1'b1}}; a_lanes<={N{cmd[7:0]}}; b_lanes<={N{cmd[15:8]}};
              state<=COMMIT;
          end
          COMMIT: begin save_pair<=1; state<=HOLD; end
          HOLD: begin
              main_hold<=m; shadow_hold<=early; valid_hold<=early_valid;
              mac_rst<=1; state<=SETTLE;
          end
          SETTLE: begin
              have_record<=1; is_valid<=1; result<={12'd0,steps}; state<=RESP;
          end
          READ: begin
              is_valid<=have_record && (lane_id<N) && valid_hold[lane_id];
              result<=cmd[5] ? shadow_word : main_word;
              state<=RESP;
          end
          RESP: begin status<={cmd[31:29],1'b0,is_valid,3'd0,result}; state<=IDLE; end
          default: begin state<=IDLE; mac_rst<=1; have_record<=0; end
        endcase
    end
endmodule
