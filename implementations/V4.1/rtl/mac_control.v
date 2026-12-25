`timescale 1ns/1ps
// Fixed 50 MHz control. GPIO command and status are synchronous to main_clk.
// A change of command[31] requests one transaction. Hold it through acknowledgement.
module mac_control(
    input wire main_clk, shadow_clk, resetn,
    input wire [31:0] command,
    output reg [31:0] status
);
    reg rst = 1'b1;
    always @(posedge main_clk) rst <= !resetn || command[30];
    reg accepted, ack;
    localparam IDLE=2'd0, COMMIT=2'd1, CAPTURE=2'd2;
    reg [1:0] state;
    reg [15:0] operands;
    reg [3:0] enables;
    always @(posedge main_clk) begin
        if (rst) begin
            accepted<=0;
            ack<=0;
            state<=IDLE;
            operands<=0;
            enables<=0;
        end else begin
            enables<=0;
            case (state)
                IDLE: if (command[31]!=accepted) begin
                    operands<=command[15:0];
                    enables<=command[19:16];
                    accepted<=command[31];
                    state<=COMMIT;
                end
                COMMIT: state<=CAPTURE;
                CAPTURE: begin ack<=accepted; state<=IDLE; end
                default: state<=IDLE;
            endcase
        end
    end
    wire [95:0] main_bus, shadow_bus;
    wire [3:0] flags, valid;
    mac_puf_array_v4 #(.NUM_MACS(4),.WIDTH(24)) lanes (
        .clk(main_clk),.shadow_clk(shadow_clk),.rst(rst),.en_bus(enables),
        .a_bus({4{operands[7:0]}}),.b_bus({4{operands[15:8]}}),
        .acc_bus(main_bus),.shadow_acc_bus(shadow_bus),
        .error_flag_bus(flags),.compare_valid_bus(valid),
        .shadow_valid_bus(),.error_vector_bus()
    );
    // The capture edge follows the main commit. It sees the previous early
    // sample before the next shadow Q update. Keep all lane records until
    // the next transaction so software has no cycle-level deadlines.
    (* KEEP = "TRUE" *) reg [95:0] held_main, held_shadow;
    (* KEEP = "TRUE" *) reg [3:0] held_flags, held_valid;
    always @(posedge shadow_clk) begin
        if (rst) begin
            held_main<=0; held_shadow<=0; held_flags<=0; held_valid<=0;
        end else if (state==CAPTURE) begin
            held_main<=main_bus; held_shadow<=shadow_bus;
            held_flags<=flags; held_valid<=valid;
        end
    end
    wire [1:0] lane=command[27:26], page=command[25:24];
    // Stage the cross-clock transfers before the software mux.
    reg [95:0] samples_m, samples_s;
    reg [3:0] samples_f, samples_v;
    reg ack_data;
    always @(posedge main_clk) begin
        samples_m<=held_main; samples_s<=held_shadow;
        samples_f<=held_flags; samples_v<=held_valid;
        ack_data<=ack;
    end
    wire [23:0] main_value=samples_m[lane*24+:24];
    wire [23:0] early_value=samples_s[lane*24+:24];
    wire [23:0] result = (page==0) ? main_value : (page==1) ? early_value :
                         (page==2) ? main_value ^ early_value : 24'h4104B4;
    always @(posedge main_clk)
        status<={ack_data,rst,samples_v[lane],samples_f[lane],lane,page,result};
endmodule
