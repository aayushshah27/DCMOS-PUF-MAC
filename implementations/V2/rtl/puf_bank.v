`timescale 1ns/1ps
(* KEEP_HIERARCHY = "yes" *)
module puf_bank #(
    parameter integer CRO = 1, parameter integer ID = 0
)(input wire enable, input wire [3:0] select_ro,
  input wire [2:0] cfg, output wire osc);
    generate if (CRO) begin: cro_bank
        puf_oscillator #(.CONFIGURABLE(1),.INSTANCE_ID(ID)) ro
            (.enable(enable),.cfg(cfg),.osc(osc));
    end else begin: ro_bank
        (* KEEP = "true" *) wire [15:0] bank_output;
        genvar j;
        for (j=0;j<16;j=j+1) begin: bank
            // Only selected oscillator operates.
            puf_oscillator #(.CONFIGURABLE(0),.INSTANCE_ID(16*ID+j)) ro
                (.enable(enable && (select_ro==j)),.cfg(3'b0),.osc(bank_output[j]));
        end
        // Selection latched by controller while ALL oscillators disabled.
        assign osc = bank_output[select_ro];
    end endgenerate
endmodule
