# DCMOS-PUF-MAC V4 — Shared-Datapath Sampling Experiment

## Status and intent

V4 is a **behavioral architecture experiment**, not a physically validated Razor implementation or a validated PUF. It tests whether one combinational MAC result can be sampled by an earlier shadow edge and then committed by the authoritative main-clock register.

V2 and V3 are retained as historical baselines. V4 must be developed and evaluated separately.

## Architecture

- Signed 8-bit operands `a` and `b`.
- Signed 16-bit product.
- Sign-extended product accumulated into a signed 24-bit accumulator.
- Asynchronous active-high reset and synchronous enable.
- One shared combinational arithmetic cone: `next_acc = en ? acc + sign_extended(a*b) : acc`.
- Main register captures `next_acc` on `posedge clk` and is the only authoritative feedback state.
- Shadow register captures the same `next_acc` on `posedge shadow_clk`.
- Shadow state never feeds the main accumulator.
- `error_vector = acc ^ shadow_acc`; `error_flag = |error_vector`.
- `compare_valid` is asserted only after the main edge has committed the transaction most recently sampled by the shadow edge. The comparison is intentionally invalid between the shadow edge and its paired main edge because the two registers then hold different transaction generations.

## Required transaction timing

For each transaction, inputs and the current accumulator state must remain stable from before the shadow sampling edge until the paired main capture edge. The shadow edge must occur **between the preceding main edge and the main edge that commits this transaction**. In the supplied testbench, main rising edges occur at 10, 30, 50, ... ns and shadow rising edges at 20, 40, 60, ... ns. Thus the shadow sample is 10 ns before its paired main commit edge.

The testbench changes inputs shortly after a main edge, before the intervening shadow edge, and holds them through the next main edge. This is a controlled two-edge transaction protocol. Do not change inputs at the shadow edge or between shadow and paired main capture.

A phase label such as `+180°` is ambiguous without specifying which clock edge is the reference and whether the shadow edge leads or lags the paired main capture. Vivado constraints and reports must document actual rising-edge times, not only a phase label.

## Files

- `rtl/v4/mac_puf_top_v4.v` — one shared-datapath MAC column.
- `rtl/v4/mac_puf_array_v4.v` — parameterized array wrapper with stable per-instance hierarchy.
- `simulation/v4/mac_puf_top_v4_tb.v` — directed single-column testbench.
- `simulation/v4/mac_puf_array_v4_tb.v` — parameterized array testbench.
- `simulation/v4/mac_puf_top_v4_challenge_tb.v` — arithmetic boundary and sequential workload testbench.
- `scripts/run_v4_regression.ps1` — 8-program Icarus Verilog regression.
- `docs/V4_INTERFACE_AND_TIMING.md` — interface and timing contract for integration.

## Run regression (Windows PowerShell)

Prerequisites: Icarus Verilog (`iverilog`) and `vvp` available on PATH.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\run_v4_regression.ps1
```

The script writes generated `.out` files under `simulation/v4/build/`. These are build artifacts and should not be committed.

## Important physical-design caveats

1. RTL simulation cannot model FPGA setup/hold aperture, metastability, clock-tree skew, route-dependent delay, or silicon PVT variation.
2. A shared RTL expression does not guarantee a single physically shared combinational cone after synthesis. Confirm netlist topology and fanout in Vivado.
3. The shadow register is an additional load on the shared datapath and can change routing/timing. Inspect post-route timing and physical connectivity.
4. A shadow sample that occurs too early may disagree. A sample that occurs after the result has settled may always agree. Sweep phase only after a timing-clean control is established.
5. Main-to-main setup and hold must be clean at the chosen operating frequency. Shadow timing violations must not corrupt the authoritative main output.
6. Do not interpret behavioral disagreement, artificial delay models, or a single FPGA build as PUF entropy.
7. `compare_valid` is transaction-alignment validity, not a claim that the sampled data is electrically reliable.

## Initial Vivado experiment requested

Start with 1 or 4 instances. Establish a timing-clean low-frequency control (Rohan proposed 50 MHz) and verify actual edge relationships. Confirm main-to-main setup/hold, shared datapath topology, main output correctness in post-route SDF simulation, and shadow/main transaction alignment. Only then perform fine phase sweeps and scale the array.

At 50 MHz the period is 20 ns and half-period is 10 ns. A half-cycle offset is not inherently “earlier” or “later”; document the shadow edge relative to the **paired main commit edge**. The provided simulation convention uses shadow at 20 ns and main commit at 30 ns for the same transaction.

## Scope of the supplied tests

The regression checks functional arithmetic and transaction alignment in ideal RTL simulation. Passing tests do not prove physical timing margin, a Razor mechanism, FPGA PUF entropy, uniqueness, repeatability, or suitability for key generation.
