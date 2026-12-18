# DCMOS-PUF-MAC

**Investigating device-dependent timing fingerprints in a functionally active MAC datapath.**

Target Platform: AMD/Xilinx Zynq-7020 (PYNQ-Z2)
HDL: Verilog
Simulation: Icarus Verilog and GTKWave
FPGA Implementation: Xilinx Vivado

> **Research status:** Behavioral RTL development and verification are completed up to 100 MAC instances. Physical timing characterization and PUF performance validation are pending FPGA implementation.

---

## 1. Project Overview

DCMOS-PUF-MAC is a hardware security research project exploring the use of timing characteristics in a digital Multiply-Accumulate (MAC) datapath as a potential source of device-dependent hardware fingerprints.

The proposed architecture performs normal MAC computation while observing differences between a primary sampling path and a phase-shifted shadow sampling path.

The primary MAC output is intended to remain functionally correct. Shadow-path disagreement is treated as an observation for timing characterization rather than an accepted arithmetic result.

The research investigates whether manufacturing-dependent timing variations can be characterized and converted into repeatable fingerprint information.

## 2. Research Objectives

- Develop a MAC-based architecture for investigating physical timing variation.
- Implement main and shadow sampling paths.
- Characterize phase-dependent response across multiple MAC instances.
- Investigate operand-dependent timing sensitivity.
- Develop repeatable fingerprint extraction techniques.
- Evaluate uniqueness, reliability, uniformity, bit-aliasing and entropy.
- Compare the proposed architecture against a conventional RO-PUF plus MAC baseline.

## 3. Architecture

The current RTL architecture contains four main building blocks:

| Module | Description |
|---|---|
| `mac_unit.v` | Standalone signed MAC unit |
| `shadow_sampler.v` | Behavioral main/shadow sampling comparison |
| `mac_puf_top_v2.v` | V2 MAC-PUF behavioral top |
| `mac_puf_array_v2.v` | Parameterized MAC array |

### MAC datapath specification

| Parameter | Configuration |
|---|---|
| Operand A | Signed 8-bit |
| Operand B | Signed 8-bit |
| Product | Signed 16-bit |
| Accumulator | Signed 24-bit |
| Reset | Asynchronous, active-high |
| Enable | Supported |
| Overflow | 24-bit wraparound |

### Shadow sampling concept

The architecture compares the main and shadow sampled values using an XOR error vector:

`error_vector = main_data XOR shadow_data`

An aggregate disagreement flag indicates whether any bit differs.

The intended physical experiment sweeps the shadow-clock phase and observes the response of individual MAC instances.

**Important limitation:** The current V2 implementation is a behavioral prototype. It does not model physical metastability, analog setup/hold behavior or actual silicon clock skew. Vivado implementation and FPGA measurements are required before making physical PUF claims.

## 4. Repository Structure

```text
DCMOS-PUF-MAC/
│
├── constraints/
│
├── docs/
│   └── rtl_handoff.md
│
├── rtl/
│   ├── mac_unit.v
│   ├── shadow_sampler.v
│   └── v2/
│       ├── mac_puf_top_v2.v
│       └── mac_puf_array_v2.v
│
├── simulation/
│   └── v2/
│       └── Verification testbenches
│
├── scripts/
│   └── run_rtl_regression.ps1
│
└── README.md
```

## 5. Tools Required

- Icarus Verilog
- GTKWave (optional, for waveform inspection)
- Xilinx Vivado (FPGA implementation)
- PYNQ-Z2 development board (hardware validation)

## 6. Running the RTL Regression

Open PowerShell in the repository root and execute:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\run_rtl_regression.ps1
```

The script compiles and executes the current collection of independent RTL testbenches.

### Individual simulation example

```powershell
iverilog -g2012 -s mac_puf_top_v2_tb -o simulation\v2\mac_puf_top_v2_sim.out rtl\v2\mac_puf_top_v2.v simulation\v2\mac_puf_top_v2_tb.v

vvp simulation\v2\mac_puf_top_v2_sim.out
```

To inspect a generated waveform:

```powershell
gtkwave simulation\v2\mac_puf_top_v2.vcd
```

## 7. Verification Results

The latest recorded consolidated regression run achieved:

| Verification | Result |
|---|---:|
| Independent testbenches | 10 passed |
| Failed testbenches | 0 |
| Array configurations | 8, 16, 32, 64, 80, 100 |
| Largest tested array | 100 MAC instances |
| 100-instance test checks | 158,103 |
| 100-instance test errors | 0 |

Verification covers:

- Signed multiplication and accumulation.
- Enable functionality.
- Asynchronous reset and recovery.
- Accumulator overflow and wraparound.
- Randomized operations.
- Main/shadow behavioral comparison.
- Multi-instance MAC array operation.

These results establish behavioral RTL functionality, not physical FPGA timing or PUF performance.

## 8. Current Project Status

### Completed

- [x] Standalone signed MAC RTL.
- [x] Behavioral shadow sampler.
- [x] V2 MAC-PUF top.
- [x] Parameterized MAC array.
- [x] Behavioral verification up to 100 instances.
- [x] Functional and stress testbenches.
- [x] Consolidated RTL regression script.
- [x] RTL handoff documentation.

### Pending

- [ ] Vivado integration of V2 RTL.
- [ ] LUT and CARRY4 mapping verification.
- [ ] DSP48 inference checks.
- [ ] Main/shadow clock relationship validation.
- [ ] MMCM phase-shift implementation.
- [ ] Placement and routing.
- [ ] Critical-path timing analysis.
- [ ] FPGA-based phase-response measurements.
- [ ] Fingerprint extraction.
- [ ] Statistical PUF evaluation.

## 9. Proposed Experimental Methodology

The selected measurement approach retains the **complete phase-response curve** as the primary raw measurement.

Initial proposed configuration:

| Parameter | Initial plan |
|---|---|
| MAC instances | 100 |
| Main clock target | 125 MHz |
| Accumulator width | 24 bits |
| Initial phase points | 32 |
| Repetitions | 100 per phase and condition |
| Initial workload conditions | 3 |
| Operand assignment | Identical controlled inputs across instances |

The three workload conditions will represent:

1. Low-switching operations.
2. Representative signed arithmetic.
3. Higher-switching and carry-intensive operations.

The methodology will:

1. Sweep the shadow-clock phase.
2. Capture main and shadow outputs.
3. Record full error vectors and disagreement flags.
4. Repeat measurements at each phase.
5. Generate phase-response curves.
6. Separate device-dependent variation from workload and environmental effects.
7. Extract candidate fingerprint features.
8. Evaluate PUF characteristics.

Actual phase range, resolution and capture settings depend on physical MMCM validation.

## 10. Statistical Evaluation

The planned evaluation includes:

- **Uniqueness:** Separation between responses from different devices.
- **Reliability:** Repeatability of responses under equivalent conditions.
- **Uniformity:** Proportion of ones in the extracted fingerprint.
- **Bit-aliasing:** Bias of individual response positions across devices.
- **Min-entropy:** Conservative estimate of fingerprint unpredictability.
- **Workload sensitivity:** Effect of different operand conditions.
- **Environmental sensitivity:** Effects of temperature and supply variation.

A 100-instance array on one FPGA represents 100 within-device observations, not 100 independent devices. Cross-device conclusions must account for the limited number of available FPGA boards.

Correlated error-vector bits must not be treated as independent entropy sources.

## 11. Team Collaboration

This repository is intended for collaborative development.

| Workstream | Responsibility |
|---|---|
| RTL development | MAC architecture, shadow sampling and behavioral verification |
| FPGA implementation | Vivado integration, constraints, synthesis and timing analysis |
| Statistical analysis | Fingerprint extraction, reliability and entropy evaluation |
| Experimental characterization | Phase sweeps, workload testing and measurement collection |
| Research documentation | Literature review, methodology, results and paper preparation |

Contributors should update relevant documentation whenever an implementation or experimental milestone is completed.

## 12. Contribution Guidelines

1. Pull the latest changes before starting work.
2. Work in the appropriate project directory.
3. Avoid modifying another contributor's baseline without coordination.
4. Run relevant simulations or validation tests before committing.
5. Document new modules, interfaces and experiments.
6. Do not commit unnecessary generated files or temporary Vivado outputs.
7. Stage only files related to your changes.
8. Review staged changes before committing.
9. Use descriptive commit messages.

Suggested commit messages:

```text
Add <module or feature>
Fix <issue>
Update <documentation>
Add <experiment or verification>
```

## 13. Documentation

Current documentation:

- `docs/rtl_handoff.md` - RTL architecture, interfaces, verification results, limitations and Vivado integration checklist.

Additional documentation will be added for FPGA implementation, timing reports, phase-sweep experiments, statistical analysis and research results.

All reported results should identify whether they come from behavioral simulation or physical FPGA measurements.

## 14. Repository

GitHub: https://github.com/aayushshah27/DCMOS-PUF-MAC

---

**Project principle:** Preserve correct primary MAC computation while investigating device-dependent timing characteristics as a potential source of hardware identity.
