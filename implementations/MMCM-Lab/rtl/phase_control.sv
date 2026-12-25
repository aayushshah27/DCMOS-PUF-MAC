`timescale 1ps/1ps
// All request signals are synchronous to PSCLK. A new request needs a fresh edge.
// Losing lock after startup invalidates the position until a full MMCM reset.
module phase_control(
    input wire psclk, reset, locked, request, up, psdone,
    output logic psen, psincdec, busy, fault, done,
    output wire ready,
    output logic signed [11:0] steps
);
    (* ASYNC_REG="TRUE" *) logic [1:0] lock_sync;
    logic seen_lock, prev;
    logic [5:0] age;
    assign ready = lock_sync[1] && !reset && !busy && !fault && !prev;
    always @(posedge psclk) begin
        if (reset) begin
            lock_sync <= 0;
            seen_lock <= 0;
            prev <= 0;
            psen <= 0;
            psincdec <= 0;
            busy <= 0;
            done <= 0;
            steps <= 0;
            age <= 0;
            fault <= 0;
        end else begin
            lock_sync <= {lock_sync[0],locked};
            seen_lock <= seen_lock | lock_sync[1];
            prev <= request;
            psen <= 0;
            done <= 0;
            if (fault || (seen_lock && !lock_sync[1])) begin
                fault <= 1;
                busy <= 0;
            end else if (busy) begin
                if (psdone) begin
                    busy <= 0;
                    done <= 1;
                    // Signed modulo 1120 at 1 GHz VCO and divide-by-20.
                    if (psincdec) steps <= (steps == 559) ? -560 : steps + 1;
                    else steps <= (steps == -560) ? 559 : steps - 1;
                end else if (&age) begin
                    fault <= 1;
                    busy <= 0;
                end else age <= age + 1'b1;
            end else if (ready && request) begin
                age <= 0;
                psincdec <= up;
                psen <= 1;
                busy <= 1;
            end
        end
    end
endmodule
