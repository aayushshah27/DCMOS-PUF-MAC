`timescale 1ns/1ps
// SIM_MODEL is for functional verification only. Never define it in Vivado.
// Physical LUTs are deliberately redundant; DONT_TOUCH prevents branch merging.
(* KEEP_HIERARCHY = "yes" *)
module puf_oscillator #(
    parameter integer CONFIGURABLE = 1,
    parameter integer INSTANCE_ID = 0
)(input wire enable, input wire [2:0] cfg, output wire osc);
`ifdef PUF_DELAY_MODEL
    // Per-gate artificial process delays. Fixed chip identity across conditions.
    // Requires sim/delay_gate.v. Never synthesize this branch.
    wire [3:0] node;
    puf_delay_gate #(.ID(32*INSTANCE_ID),.IS_AND(1)) enable_gate
        (.a(osc),.b(enable),.y(node[0]));
    genvar d;
    generate for(d=0;d<3;d=d+1) begin: delayed_stage
        wire p0,p1;
        puf_delay_gate #(.ID(32*INSTANCE_ID+2*d+1)) inv0
            (.a(node[d]),.b(1'b0),.y(p0));
        if(CONFIGURABLE) begin: alternate
            puf_delay_gate #(.ID(32*INSTANCE_ID+2*d+2)) inv1
                (.a(node[d]),.b(1'b0),.y(p1));
            assign node[d+1]=cfg[d] ? p1 : p0;
        end else assign node[d+1]=p0;
    end endgenerate
    assign osc=node[3];
`elsif SIM_MODEL
    // Deterministic, artificial frequencies: NOT silicon/PUF metric evidence.
    reg q = 1'b1;
    integer half_period;
    initial forever begin
        half_period = 2 + (INSTANCE_ID % 7);
        if (CONFIGURABLE) half_period = half_period + cfg;
        #(half_period);
        if (enable) q = ~q; else q = 1'b1;
    end
    assign osc = q;
`else
    (* KEEP = "true" *) wire [3:0] ring_node;
    (* DONT_TOUCH = "yes" *) LUT2 #(.INIT(4'h8)) gate_enable
        (.I0(osc), .I1(enable), .O(ring_node[0]));
    genvar s;
    generate for (s=0;s<3;s=s+1) begin: stage
        if (CONFIGURABLE) begin: configurable
            (* KEEP = "true" *) wire path0, path1;
            (* DONT_TOUCH = "yes" *) LUT1 #(.INIT(2'b01)) inv0
                (.I0(ring_node[s]), .O(path0));
            (* DONT_TOUCH = "yes" *) LUT1 #(.INIT(2'b01)) inv1
                (.I0(ring_node[s]), .O(path1));
            (* DONT_TOUCH = "yes" *) LUT3 #(.INIT(8'hCA)) choose_path
                (.I0(path0), .I1(path1), .I2(cfg[s]), .O(ring_node[s+1]));
        end else begin: fixed_path
            (* DONT_TOUCH = "yes" *) LUT1 #(.INIT(2'b01)) inv0
                (.I0(ring_node[s]), .O(ring_node[s+1]));
        end
    end endgenerate
    assign osc = ring_node[3];
`endif
endmodule
