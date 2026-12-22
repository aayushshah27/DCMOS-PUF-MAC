# DCMOS-PUF-MAC V3 transaction-aligned RTL package

## Architecture

The main accumulator (`acc`) is the only authoritative MAC feedback state. At each main-clock edge, it captures the normal MAC result while snapshot registers capture the pre-edge accumulator and the exact `a`, `b`, and `en` values for that transaction. The shadow datapath recomputes the transaction from those snapshots and captures its result on `shadow_clk`. `shadow_acc` never feeds the main arithmetic state.

This avoids the V1 problem where `next_acc` changed after the main accumulator updated, and avoids V2's shadow-clocked feedback state.

## Tradeoff and limitation

The shadow path is a separate arithmetic replica, including a second multiplier and adder. It therefore costs extra LUT/CARRY4 resources and may have different placement/routing. Vivado must quantify this cost. This is a transaction-aligned behavioral candidate, not proof of a physical Razor/PUF implementation. Post-route timing and SDF simulation are mandatory. Metastability, clock skew, setup/hold behavior, and silicon variation are not modeled by zero-delay RTL simulation.

`shadow_valid` becomes high after the first shadow edge following reset. Only interpret `error_vector`/`error_flag` after the corresponding shadow capture. Between a main edge and its shadow edge, `acc` and `shadow_acc` temporarily represent different transaction generations.

## Files

- `rtl/v3/mac_puf_top_v3.v`: single MAC instance.
- `rtl/v3/mac_puf_array_v3.v`: parameterized MAC array.
- `simulation/v3/mac_puf_top_v3_tb.v`: single-instance testbench.
- `simulation/v3/mac_puf_array_v3_tb.v`: parameterized array testbench.
- `simulation/v3/mac_puf_top_v3_challenge_tb.v`: P1-P5 and sequential workload testbench.
- `scripts/run_v3_regression.ps1`: regression runner for single instance, challenge, and 8/16/32/64/80/100-instance arrays.

## Run

From repository root in PowerShell:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\run_v3_regression.ps1
```

Run individual tests by following the compile/run commands in the script. Generated `.out` and `.vcd` files should remain untracked.

## Physical validation required

1. Confirm each shadow edge follows its matching main edge and precedes the next main edge over the supported phase range.
2. Verify snapshot-to-shadow arithmetic path and transaction identity in post-route SDF.
3. Check reset release and first valid transaction.
4. Inspect duplicated datapath resource usage, CARRY4 mapping, DSP inference, and routing.
5. Run P1-P5 with ordinary sequential stimulus, without force/release.
6. Begin physical phase sweeps only after SDF capture correctness is demonstrated.
