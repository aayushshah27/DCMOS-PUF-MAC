# V4 Interface and Timing Contract

## Module interface

### `mac_puf_top_v4`

| Port | Direction | Width | Meaning |
|---|---|---:|---|
| `clk` | input | 1 | Authoritative main capture clock |
| `shadow_clk` | input | 1 | Earlier observation clock for the same transaction |
| `rst` | input | 1 | Asynchronous active-high reset |
| `en` | input | 1 | Accumulate enable; zero holds accumulator |
| `a`, `b` | input | signed 8 each | Signed operands |
| `acc` | output | signed 24 | Authoritative registered accumulator |
| `shadow_acc` | output | signed 24 | Shadow-sampled result |
| `error_vector` | output | 24 | Bitwise XOR of main and shadow results |
| `error_flag` | output | 1 | Reduction OR of error vector |
| `shadow_valid` | output | 1 | At least one shadow sample has occurred since reset |
| `compare_valid` | output | 1 | Shadow and main registers have completed the paired transaction |

### `mac_puf_array_v4`

`NUM_MACS` defaults to 4 and is parameterizable. `a_bus` and `b_bus` use packed 8-bit lanes; lane `i` occupies `[i*8 +: 8]`. Accumulator and error buses use packed `WIDTH`-bit lanes. Enable and valid signals use one bit per lane.

## Transaction sequence

For a transaction `k`:

1. The preceding main edge has committed transaction `k-1` and updated `acc`.
2. Drive `a`, `b`, and `en` after that preceding main edge and before the shadow edge.
3. Hold inputs stable. The shared `next_acc` cone computes transaction `k` from the current `acc` and inputs.
4. `shadow_clk` rises and samples `next_acc` into `shadow_acc`.
5. Keep inputs stable until the paired `clk` rising edge.
6. `clk` rises and commits the same `next_acc` into `acc` exactly once.
7. After nonblocking updates settle, `compare_valid` becomes high and the error vector compares the two samples of transaction `k`.
8. Only after the paired main edge should the next transaction's inputs be driven.

The shadow edge is earlier than the paired main edge. It is not sufficient to state “shadow phase = 180°”; specify the actual generated-clock edge relationship and transaction pairing in constraints and timing reports.

## Verification checklist for Rohan

- [ ] Confirm one shared arithmetic cone per lane in the synthesized netlist; check whether synthesis duplicated arithmetic due to fanout/optimization.
- [ ] Confirm no DSP48 inference (`-max_dsp 0` or equivalent constraint) and inspect LUT/CARRY4 mapping.
- [ ] Confirm all main-to-main setup and hold paths meet timing at the selected control frequency.
- [ ] Confirm shadow rising edge is between the preceding main edge and the paired main commit edge.
- [ ] Confirm input/control stability constraints cover shadow and paired main capture.
- [ ] Inspect shadow register load and routing impact on the shared datapath.
- [ ] Run post-route SDF with ordinary sequential stimulus and transaction IDs/reference model.
- [ ] Verify main `acc` is correct for every transaction even when shadow timing violations occur.
- [ ] Check that `compare_valid` only qualifies paired transaction comparisons.
- [ ] Report setup and hold separately, including clock uncertainty and skew.
- [ ] Do not scale to 80–100 instances until 1/4-instance topology and timing are understood.

## Known design limitations

- The RTL model has no explicit metastability model or analog setup/hold aperture.
- `error_vector` is meaningful only when `compare_valid=1`.
- `shadow_valid` indicates initialization only; it does not mean a current comparison is valid.
- A shared RTL net is not proof of shared physical routing. Verify the post-synthesis and post-route netlist.
- The main result's correctness under shadow timing violations must be established by SDF and hardware, not inferred from ideal RTL simulation.
