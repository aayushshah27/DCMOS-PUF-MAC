# DCMOS-PUF-MAC V4 Engineering Handoff

**Purpose:** Handoff of the V4 shared-datapath MAC-PUF behavioral prototype for Vivado implementation and physical timing evaluation.

**Repository:** `DCMOS-PUF-MAC`
**Baseline commit:** `2adf7bf` — `Add V4 shared datapath MAC-PUF prototype`
**Status:** Behavioral RTL regression passed. Physical timing behavior and PUF properties are not yet validated.

---

## 1. Executive summary

V4 explores a shared-datapath sampling architecture for a MAC-based timing fingerprint.

Each MAC lane computes one combinational result:

```verilog
next_acc = en ? (acc + sign_extended(a * b)) : acc;
```

The same `next_acc` net is sampled by:

1. The **shadow register**, on the earlier `posedge shadow_clk`.
2. The **authoritative main accumulator**, on the paired later `posedge clk`.

The shadow register is observational only. It does not feed the main accumulator's feedback state. After both edges have captured the transaction, the design compares the two registered values:

```verilog
error_vector = acc ^ shadow_acc;
error_flag   = |error_vector;
```

The intended future experiment is to vary the shadow sampling edge relative to the main commit edge and measure whether the shared arithmetic result has settled at each sampling point.

V4 is currently an **ideal RTL behavioral experiment**. It is not yet a physically validated Razor implementation, timing-margin sensor, or validated PUF.

## 2. V4 design objective

The project objective is to investigate whether timing behavior in a functional MAC datapath can provide a device-dependent response while preserving correct main arithmetic output.

The V4 prototype is intended to test the following architectural idea:

- Use one arithmetic cone rather than separate main and shadow arithmetic replicas.
- Sample the same combinational result at two different clock edges.
- Keep the main accumulator as the only authoritative feedback state.
- Qualify comparisons so that the two registers are compared only after they have captured the same transaction.
- Later evaluate phase-dependent disagreement using post-route simulation and hardware measurements.

A behavioral mismatch in RTL simulation is not evidence of manufacturing entropy. Physical timing, placement, routing, PVT, clock skew, setup/hold aperture, and repeatability must be evaluated independently.

## 3. RTL hierarchy and source files

### 3.1 Source hierarchy

```text
rtl/
└── v4/
    ├── mac_puf_top_v4.v
    └── mac_puf_array_v4.v

simulation/
└── v4/
    ├── mac_puf_top_v4_tb.v
    ├── mac_puf_array_v4_tb.v
    └── mac_puf_top_v4_challenge_tb.v

scripts/
└── run_v4_regression.ps1

README_V4.md
docs/
└── V4_INTERFACE_AND_TIMING.md
```

### 3.2 `mac_puf_top_v4`

One MAC-PUF lane.

| Port | Direction | Width | Description |
|---|---|---:|---|
| `clk` | Input | 1 | Authoritative main capture clock |
| `shadow_clk` | Input | 1 | Earlier observation clock |
| `rst` | Input | 1 | Asynchronous active-high reset |
| `en` | Input | 1 | Accumulate enable |
| `a` | Input | signed 8 | First operand |
| `b` | Input | signed 8 | Second operand |
| `acc` | Output | signed `WIDTH` | Authoritative registered accumulator |
| `shadow_acc` | Output | signed `WIDTH` | Shadow-sampled result |
| `error_vector` | Output | `WIDTH` | Bitwise XOR of main and shadow results |
| `error_flag` | Output | 1 | Reduction OR of `error_vector` |
| `shadow_valid` | Output | 1 | Indicates at least one shadow sample since reset |
| `compare_valid` | Output | 1 | Qualifies a comparison after paired capture |

Parameters:

- `WIDTH` defaults to 24.
- The current arithmetic assumes `WIDTH >= 16`, because the signed 16-bit product is sign-extended to `WIDTH`. Do not configure a smaller width without changing and verifying the extension logic.

Arithmetic:

- `a` and `b` are signed 8-bit values.
- Product is signed 16-bit.
- Product is sign-extended to accumulator width.
- Accumulator is signed 24-bit by default.
- Accumulation wraps naturally at the configured width.
- `en=0` holds the accumulator value.
- Reset is asynchronous and active high.

### 3.3 `mac_puf_array_v4`

Parameterized wrapper instantiating `NUM_MACS` independent lanes.

Parameters:

- `NUM_MACS` defaults to 4.
- `WIDTH` defaults to 24.

Packed input buses:

- `a_bus[i*8 +: 8]` is operand A for lane `i`.
- `b_bus[i*8 +: 8]` is operand B for lane `i`.
- `en_bus[i]` is the enable for lane `i`.

Packed output buses:

- `acc_bus[i*WIDTH +: WIDTH]`
- `shadow_acc_bus[i*WIDTH +: WIDTH]`
- `error_vector_bus[i*WIDTH +: WIDTH]`
- `error_flag_bus[i]`
- `shadow_valid_bus[i]`
- `compare_valid_bus[i]`

The generate block names each instance `gen_mac[i].u_mac`, providing a stable hierarchy candidate for inspection and later placement constraints. Confirm the synthesized hierarchy before writing XDC constraints; synthesis may flatten or rename logic.

## 4. V4 architecture and transaction behavior

### 4.1 Shared arithmetic cone

The top module computes:

```verilog
product     = a * b;
product_ext = sign_extend(product);
next_acc    = en ? (acc + product_ext) : acc;
```

Both sampling registers observe `next_acc`.

```text
                a, b, en
                   |
                   v
             +-------------+
             | Multiplier  |
             +-------------+
                   |
                   v
             +-------------+
             | Sign extend |
             +-------------+
                   |
                   v
       acc ---> +-------------+
                | Accumulate  |
                | / hold mux  |
                +-------------+
                       |
                       v
                    next_acc
                       |
                 +-----+-----+
                 |           |
                 v           v
          Shadow register  Main register
          shadow_clk       main clk
                 |           |
                 +-----+-----+
                       |
                       v
                XOR comparison
                       |
              error_vector/flag
```

This is a conceptual RTL diagram. It does not establish that Vivado will preserve one physically shared arithmetic cone. Netlist inspection is mandatory.

### 4.2 Transaction sequence

For transaction `k`:

1. The preceding main rising edge has committed transaction `k-1` and updated `acc`.
2. Drive `a`, `b`, and `en` after that preceding main edge.
3. Hold `a`, `b`, and `en` stable through the shadow edge and the paired main edge.
4. The shared combinational cone computes transaction `k` from the current `acc` and inputs.
5. `shadow_clk` rises and samples `next_acc` into `shadow_acc`.
6. Inputs remain unchanged.
7. The paired `clk` rising edge captures the same `next_acc` into `acc`.
8. After nonblocking assignments settle, `compare_valid` qualifies the comparison.
9. Only after the paired main edge should the next transaction's inputs be driven.

The shadow edge must be **between the preceding main edge and the main edge that commits the transaction**.

### 4.3 Supplied testbench clock convention

The supplied V4 testbench uses:

- Main rising edges at 10, 30, 50, 70, ... ns.
- Shadow rising edges at 20, 40, 60, 80, ... ns.

Thus, the shadow edge occurs 10 ns before its paired main commit edge in the testbench.

This is a testbench convention, not a recommended physical phase setting. A statement such as “180-degree phase shift” is insufficient on its own. The Vivado clock definition and timing reports must identify the actual rising-edge relationship and transaction pairing.

### 4.4 Validity signals

- `shadow_valid` becomes high after the first shadow sample following reset.
- `compare_valid` is intended to become high after the main edge paired with the most recent shadow sample.
- `error_vector` and `error_flag` should be interpreted only when `compare_valid=1`.

The epoch logic toggles `shadow_epoch` at each shadow edge and copies it into `main_epoch` at each main edge. `compare_valid` is asserted when `shadow_valid` is high and the epoch values match.

The epoch scheme is a digital transaction-alignment mechanism. It is not a clock-domain-crossing synchronizer or a metastability solution. Its physical implementation and timing must be reviewed.

## 5. Behavioral verification evidence

The V4 regression was run by the project owner using Icarus Verilog.

Command:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\run_v4_regression.ps1
```

Reported result:

| Test | Reported result |
|---|---|
| Single MAC | PASS, 8 operations |
| Array, 8 lanes | PASS |
| Array, 16 lanes | PASS |
| Array, 32 lanes | PASS |
| Array, 64 lanes | PASS |
| Array, 80 lanes | PASS |
| Array, 100 lanes | PASS |
| Challenge test | PASS, 577 operations, 0 errors |
| **Total** | **8 passed, 0 failed** |

These tests establish behavioral arithmetic and transaction alignment under the testbench's ideal digital clocking and stimulus protocol.

They do **not** establish:

- Physical setup/hold behavior.
- Metastability behavior or aperture.
- Clock-tree skew or route-dependent timing.
- Whether the synthesized arithmetic cone is physically shared.
- Main-output correctness under real shadow timing violations.
- PUF uniqueness, reliability, uniformity, entropy, or key-generation suitability.
- FPGA resource feasibility for 80–100 lanes.

The 100-lane test is an RTL simulation scalability check only.

## 6. Vivado implementation plan

### Stage 0 — Preserve the baseline

- Use the committed V4 source as the baseline.
- Do not overwrite V2 or V3.
- Record the Vivado version, board part, target device, constraints, and source commit.
- Keep implementation experiments in a separate branch or clearly named project directory.

### Stage 1 — One-lane synthesis and topology inspection

Start with `NUM_MACS=1`.

Tasks:

1. Create a Vivado project targeting the actual PYNQ-Z2 device.
2. Add `mac_puf_top_v4.v` and the required top-level wrapper.
3. Set `mac_puf_top_v4` as top for the first synthesis inspection, or use a one-lane array wrapper.
4. Synthesize and inspect the schematic and synthesized netlist.
5. Confirm whether the multiplier and accumulator map to LUTs and CARRY4 resources.
6. Check whether any DSP48 blocks are inferred. The intended initial experiment is fabric-based; report actual mapping rather than assuming it.
7. Confirm that `next_acc` is one shared arithmetic result feeding both sampling registers.
8. Check whether synthesis duplicated arithmetic or inserted buffering because of fanout.
9. Record LUT, FF, CARRY4, DSP, clock-buffer, and MMCM counts where applicable.

Do not assume that one RTL wire guarantees one physical arithmetic cone.

### Stage 2 — Clock constraints and timing-clean control

Before phase experiments:

1. Define the main and shadow clocks using the actual clock-generation structure.
2. Define generated clocks and their relationship correctly.
3. Confirm that the shadow edge is between the preceding main edge and paired main commit edge.
4. Constrain input arrival times and input stability for the transaction protocol.
5. Report setup and hold separately.
6. Establish a timing-clean main-clock control at a conservative frequency. A 50 MHz control has been proposed for initial bring-up, but the actual clocking and constraints must be checked.
7. Verify main-to-main setup and hold.
8. Check main-to-shadow and shadow-to-main paths according to the real clock relationship.
9. Review clock uncertainty, insertion delay, skew, and routing contributions.

Do not suppress timing violations simply to obtain a clean summary. If a path is intentionally used as a timing sensor, document that path and retain the complete reports.

### Stage 3 — Post-route simulation

Run post-route timing simulation with SDF annotation where supported.

Use sequential stimulus and a transaction reference model. Avoid relying only on forced internal values.

Verify:

- Main accumulator correctness for every transaction.
- Shadow/main transaction pairing.
- `compare_valid` behavior.
- Error-vector behavior around the sampling boundary.
- Whether shadow timing violations can affect the main output.
- Whether simulation warnings indicate timing violations, unknown values, or testbench issues.

Retain SDF, logs, timing reports, and the exact stimulus configuration.

### Stage 4 — Small array

Scale from one lane to four lanes only after the one-lane topology and timing are understood.

For four lanes:

- Check whether each lane retains its intended arithmetic structure.
- Inspect shared clock loads and clock-tree behavior.
- Check cross-lane routing and congestion.
- Check whether identical input patterns produce lane-dependent timing responses.
- Record resource and timing changes relative to one lane.

### Stage 5 — Placement and larger array

Only after the small array is understood:

- Increase the array size progressively.
- Evaluate 8, 16, 32, and then larger configurations.
- Treat 80–100 lanes as a target, not a guaranteed feasible size.
- Use Pblocks or LOC constraints only after confirming stable synthesized cell and hierarchy names.
- Record placement and routing seeds, constraints, and tool versions.
- Repeat implementation with different placement seeds or controlled placement changes to separate device effects from implementation artifacts.

Do not interpret 100 lanes on one FPGA as 100 independent devices.

## 7. Timing and phase-sweep experiment

The intended experiment is to vary the shadow sampling edge relative to the paired main commit edge.

For each phase point:

1. Confirm the actual generated-clock edge relationship in the timing report.
2. Apply a fixed, documented transaction sequence.
3. Capture main accumulator outputs, shadow outputs, error vectors, error flags, and validity signals.
4. Retain raw results for every lane and repetition.
5. Record phase setting, actual phase step if known, clock frequency, voltage, temperature, bitstream identifier, placement seed, and workload identifier.
6. Repeat each condition enough times to estimate repeatability.
7. Analyze response curves before extracting any stable fingerprint representation.

A phase sweep must not be interpreted as a PUF experiment until the measurement repeatability and device-to-device behavior have been established.

### Workload conditions to evaluate

Use controlled, repeatable operand sequences:

- **Low switching:** low-activity operations, including zero operands.
- **Representative arithmetic:** a documented mix of signed operands.
- **High switching / carry intensive:** documented patterns selected to exercise multiplier and accumulator logic.

Use identical controlled input sequences across lanes when comparing lane responses. Preserve the exact sequence and its hash or version identifier with the measurement data.

## 8. Hardware integration plan

Target board: PYNQ-Z2, subject to confirmation of the exact board revision and Vivado part selection.

Planned integration:

- Main and shadow clocks generated from a supported clocking resource, likely an MMCM.
- AXI-controlled phase adjustment where supported by the selected clocking IP and device.
- PYNQ Python capture harness to configure phase, apply workload, and collect results.
- CSV export with raw measurements and metadata.

Before relying on a nominal MMCM phase increment, verify the actual supported phase-shift mode, step size, range, and behavior for the target Zynq-7020. Do not claim a specific picosecond resolution without device-specific evidence and measurement.

## 9. Required reports and deliverables from Rohan

### Synthesis and implementation

- Vivado project or reproducible Tcl scripts.
- Exact target part and Vivado version.
- XDC constraints.
- Synthesis and implementation logs.
- Utilization reports.
- Post-synthesis and post-route netlist or schematic evidence for the shared arithmetic cone.
- Clock utilization and clock-tree reports.
- Placement and routing reports.
- Timing summary and detailed critical-path reports.

### Timing evidence

For each configuration and clock condition, report:

- Main-clock WNS and TNS.
- Main-clock hold slack and THS.
- Main-to-shadow setup and hold results.
- Shadow-to-main setup and hold results where applicable.
- Critical path startpoint and endpoint.
- Cell delay and routing delay.
- Clock uncertainty, skew, and insertion delay.
- Whether the path is fully constrained.

### Functional and physical evidence

- Post-route SDF simulation logs.
- Main-output correctness results.
- Transaction-alignment results.
- Shadow disagreement results across phase settings.
- Resource utilization for each array size.
- Placement/seed repeatability results.
- Bitstream and implementation configuration identifiers.

### Hardware evidence, when available

- PYNQ capture script and version.
- Raw CSV files.
- Board identifier represented by a non-sensitive experiment label.
- Temperature and voltage conditions, where measured.
- Phase setting and actual clock configuration.
- Workload and repetition metadata.

## 10. Known limitations and risks

1. **Behavioral only:** Passing Icarus regression does not validate physical timing.
2. **Shared-net assumption:** Vivado may duplicate or restructure logic. Verify the netlist.
3. **Shadow load:** The additional shadow-register load can alter the datapath's routing and delay.
4. **Clock relationship:** Incorrect generated-clock constraints can invalidate timing conclusions.
5. **Input stability:** Inputs must remain stable from before the shadow edge through the paired main edge.
6. **Metastability:** RTL does not model metastability or analog setup/hold aperture.
7. **Main-output isolation:** The RTL separates shadow state from main feedback, but physical and post-route evidence is still required to demonstrate that shadow violations do not corrupt the main output.
8. **Validity logic:** `compare_valid` is a digital transaction-alignment flag, not an electrical reliability indicator.
9. **Array scaling:** Simulation of 100 lanes does not establish that 100 lanes fit or route successfully on the FPGA.
10. **PUF claims:** No uniqueness, reliability, uniformity, entropy, or unclonability claim is supported yet.
11. **Parameter width:** The sign-extension expression assumes `WIDTH >= 16`.
12. **Clock-domain handling:** The epoch comparison is not a general CDC synchronizer. Its use depends on the specified related-clock timing relationship.

## 11. Acceptance criteria for the first Vivado checkpoint

The first checkpoint should be considered complete only when Rohan can provide:

- [ ] One-lane synthesis and implementation results.
- [ ] Confirmed target part and tool version.
- [ ] Evidence showing whether the arithmetic cone is shared or duplicated.
- [ ] Actual LUT, FF, CARRY4, and DSP counts.
- [ ] Correctly constrained main and shadow clock relationship.
- [ ] Main-to-main setup and hold results at the control frequency.
- [ ] Main/shadow transaction alignment evidence.
- [ ] Post-route simulation showing correct main arithmetic under the tested conditions.
- [ ] A list of remaining timing violations and unconstrained paths.
- [ ] A reproducible project or Tcl flow.

Do not proceed directly to 80–100 lanes before this checkpoint.

## 12. Handoff summary

**Rohan owns:** Vivado project, synthesis, mapping inspection, clock constraints, implementation, placement, timing reports, SDF simulation, MMCM/AXI integration, PYNQ hardware capture, and raw physical measurement data.

**Aayush owns:** MAC RTL maintenance, behavioral simulation, reference-model verification, interface changes, and support for RTL debugging.

**Key instruction:** Treat V4 as a fixed behavioral baseline. First establish what Vivado actually builds from it. Do not infer physical sharing, timing sensitivity, or PUF properties from RTL simulation alone.

---

**End of V4 Engineering Handoff**
