
## What is in this package

- `rtl/`: preserved 7-series LUT oscillator structures; selected-only RO banks;
  oscillator-clocked counters; latched transaction controller; 2-bit switch/LED
  demo; 8-bit JTAG/VIO measurement top.
- `constraints/`: PYNQ-Z2 pin assignments (`pynq_z2_demo.xdc`; not PYNQ-Z1 or ZU) and
  `puf_physical.tcl`, the PUF loop/clock/exception constraints (implementation only).
  It replaces the old `scripts/physical_constraints.tcl`.
- `scripts/build.tcl`: separate demo/lab and RO/CRO implementation flows (sources
  `constraints/puf_physical.tcl`).
- `scripts/create_project.tcl`: creates the Vivado project in `build/demo_cro/` from
  sources only (demo, CRO). `scripts/run_all.tcl`: batch flow with gates: create project,
  simulate, synthesize, route, verify, bitstream.
- `scripts/verify_puf_impl.tcl`: gates and reports on the routed design (clocks,
  check_timing, setup/hold, DRC loops, CDC) written to `build/demo_cro/verify/`.
  `scripts/sweep_roclk_period.tcl`: in-memory sweep of the oscillator clock period on
  the routed design.
- `scripts/collect.tcl`: full 256-challenge capture through Vivado Hardware Manager.
- `scripts/analyze.py`: raw reliability, matched-challenge inter-board uniqueness,
  uniformity, invalid coverage, missing reference and overflow reporting.
- `sim/`: independent functional oscillator model, artificial gate-delay model,
  control/counter tests, metric tests, elaboration-only primitive stubs.
- `results/`: logs and small explicitly simulated demonstration datasets, if present.

## 1. Verify software locally

Requires Python 3.10+ and Icarus Verilog (iverilog/vvp; tested with version 12).
From the extracted package directory:

```bash
bash scripts/test.sh
```

The functional `SIM_MODEL` has invented frequencies. It tests logic and timing
sequence, not physical randomness. `sim/primitive_stubs.v` is elaboration-only.
NEVER add it or `sim/delay_gate.v` to a Vivado synthesis project.

An optional artificial per-gate delay sweep:

```bash
python3 scripts/sweep.py --chips 4 --trials 2 --env 0 -2 2
python3 scripts/analyze.py results/SIMULATED_ONLY.csv --output results/simulation_metrics.json
```

Increase to 40 artificial chips only after the smoke run. Each chip retains the
same nominal gate-delay parameters across conditions; condition sensitivity and
small noise perturb them. This model is illustrative and uncalibrated for testing
the simulation and analysis pipeline.
The ENV values are dimensionless; never relabel them as measured temperatures.

## 2. First build the small board demo

Assumes PYNQ-Z2, xc7z020clg400-1, onboard 125 MHz clock, Vivado with Zynq-7000 support.
The demo CRO flow was run in Vivado 2026.1 using a project created in the GUI with these
sources and constraints. `create_project.tcl`, `run_all.tcl` and `build.tcl` have not
yet been run end to end in that version; if one errors, report the message.

Option A, whole flow in one command (stops at the first failed gate, never forces a
bitstream; everything generated goes in `build/`, which can be deleted):

```bash
vivado -mode batch -source scripts/run_all.tcl
```

Option B, Vivado GUI: Tools > Run Tcl Script > `scripts/create_project.tcl`, then Run
Simulation, Run Synthesis and Run Implementation. In the Tcl Console run
`source scripts/verify_puf_impl.tcl` and read the reports in `build/demo_cro/verify/`
before Generate Bitstream. A bitstream only means DRC passed; it does not check timing.

Option C, the original script flow:

```bash
vivado -mode batch -source scripts/build.tcl -tclargs demo cro
```

Before programming inspect:

1. `build/demo_cro/utilization_synth.rpt`: oscillator branches survive.
2. Synthesized schematic: each CRO has 3 stages, each with 2 distinct inverter
   LUTs and 1 mux LUT, plus one enable AND LUT. That is 10 primitive LUTs per
   CRO before counter/control. Two CROs per bit, two bits = 40 oscillator LUTs.
3. `timing.rpt`, `check_timing.rpt`, `cdc.rpt`, `drc.rpt` (or the files in
   `build/demo_cro/verify/`): investigate all issues. Asynchronous loops and
   stopped-bus transfers are intentional; unrelated warnings/errors are not
   automatically acceptable. Expected for the demo CRO: 4 x LUTLP-2 (loop allowed) and
   0 x LUTLP-1, 4 `roclk` clocks, no unclocked registers, and CDC entries only for the
   count transfer, the asynchronous `clear_ro` to the counter CLR pins (CDC-7 critical
   and CDC-15 warning are expected, safe by protocol) and the switch/button
   synchronizers.
4. `puf_physical.tcl` defines one clock per oscillator (`roclk_0` to `roclk_3`) at the
   LUT output that drives each counter, with a provisional period of 4.0 ns (250 MHz).
   This is an estimated upper bound on the ring frequency, not a measurement. Verify
   the actual oscillator rates (lab build, count / 100 us) and compare them with the
   counter limit from `sweep_roclk_period.tcl`. Do not simply waive failing clock
   paths. Defining clocks on the register clock pins instead would hide the fabric
   skew and make hold results meaningless.
5. `power_UNCALIBRATED.rpt` is an estimate without measured ring activity.

The build script refuses to write a bitstream when timed paths have negative
slack. That check does not certify the asynchronous oscillator implementation.
Synthesis hierarchy naming can vary by Vivado version: if a scoped constraint
fails, inspect the matching objects; do not substitute global timing/DRC waivers.

Program via Hardware Manager (JTAG) or:

```bash
vivado -mode batch -source scripts/program.tcl -tclargs build/demo_cro/puf.bit
```

Use SW1:SW0 for four challenges. Hold BTN0 for about half a second (the inputs are
debounced for about 4 ms); one press is one measurement and the result stays on the LEDs. Press/release BTN0 to take a measurement;
BTN1 resets. LED0/1 show response bits; LED2 is busy; LED3 means done AND both
bits valid. A zero response is legitimate; LED3 off after acquisition signals
that counts need inspection. Switch changes alone do not launch measurements.
Challenge is `{6'b0, sw[1:0]}`. The demo therefore covers only four of the full
256 challenges. The CRO challenge mapping is described below.

RO baseline demo build: replace `demo cro` with `demo ro`.

## Results so far (demo CRO, Vivado 2026.1, one PYNQ-Z2)

Routed design (`verify_puf_impl.tcl` and its reports):

| Check | Result |
|---|---|
| Clocks | `refclk` plus 4 `roclk` clocks for 4 counters |
| Unclocked registers / unconstrained endpoints | 0 / 0 |
| Worst setup / hold slack | +0.617 ns / +0.119 ns |
| Worst hold slack on oscillator paths | +0.150 ns (0.459 to 0.583 ns clock latency, 0.125 ns skew) |
| DRC loops | 4 x LUTLP-2 allowed, 0 x LUTLP-1 |
| Ignored timing exceptions | none |
| Bitstream | generated |

Board test, 10 presses per challenge, LEDs read as LD3 LD2 LD1 LD0 (LD3 on = both bits
valid, LD2 flickers = busy):

| SW1:SW0 | LEDs | Response (LD1 LD0) | Repeatability |
|---|---|---|---|
| 00 | 1 0 1 1 | 11 | identical over 10 presses |
| 01 | 1 0 1 1 | 11 | identical over 10 presses |
| 10 | 1 0 1 0 | 10 | identical over 10 presses |
| 11 | 1 0 1 0 | 10 | identical over 10 presses |

One board, room temperature, responses only (no counts). LD1 is 1 for every challenge
and SW0 had no visible effect, so only two distinct responses appeared; the 2-bit demo
challenge maps onto few configuration inputs. These results do not show uniqueness,
environmental reliability or oscillator frequencies.

## 3. Build the eight-bit measurement version

```bash
vivado -mode batch -source scripts/build.tcl -tclargs lab cro
```

Program `build/lab_cro/puf.bit` and associate `build/lab_cro/puf.ltx` in Hardware
Manager. VIO is generated by the build. Outputs: probe_out0=reset,
probe_out1=start, probe_out2=challenge. Inputs: probe_in0=response, 1=valid mask,
2=overflow mask, 3=busy, 4=done, 5=latched challenge, 6/7=packed A/B counts.
`done` remains high until a new request or reset; results remain stable.

In the Vivado Tcl Console, from the extracted package directory:

```tcl
source scripts/collect.tcl
collect_puf boardA_cro_nominal.csv BOARD_A CRO REPLACE_WITH_BITSTREAM_SHA256 100 nominal
```

Use alphanumeric/underscore labels without CSV punctuation. SHA256 is a real
bitstream checksum you calculate on your computer, not a project name. The script
writes a new CSV, so use a new filename for each capture. Each run covers 256
challenges, 100 repetitions each. Begin with 2 repetitions as a smoke test.

Build RO with `lab ro` and collect using architecture `RO` and its actual hash.
Use the SAME RO bitstream across all RO boards; likewise for CRO. Rerouting the
same FPGA creates a placement experiment, not another physical device.

```bash
python3 scripts/analyze.py boardA_cro_nominal.csv boardA_cro_warm.csv --output metrics.json
```

To evaluate a condition, collect it with the same board/build and a different
condition label (e.g. `warm_recorded_40C` only if actually measured). Keep baseline
trial 0 under `nominal`. Same-condition repeats evaluate repeatability; actual
measured changes in temperature/voltage are needed for environmental reliability.
For inter-device uniqueness include nominal CSVs from at least two physical
boards with the identical bitstream. With one board the result is null.

Raw metrics include ties/invalid bits; valid masks and overflow coverage must be
reported alongside them. A separate robustness mask is an optional enhancement;
if used, enroll it on training runs, freeze it, and test on held-out runs.
Do not discard failing bits after looking at the test set.

## Design choices and limits

- `puf_core`: default N=8, W=24, 12,500 reference clocks = 100 us measurement
  window, 16-clock clear/arm/settle phases. Approximate frequency is count / 100 us.
  Startup/stop gating can add edge uncertainty; these are finite-window counts,
  not a precision frequency instrument. Measure startup settling on hardware.
- At each accepted start: latch challenge -> clear with oscillators off -> release
  clear while off -> enable for fixed window -> stop -> wait for counts to settle
  -> capture and compare. Starts received while busy are ignored. Hold start high
  for one transaction; drop it before requesting another.
- Binary buses pass through two sampling registers, but coherence relies on the
  STOP interval and disabled rings. Two flops alone do not make a running binary
  count safe. Confirm the worst-case physical stop/settling time is below the
  wait. An accidental still-running ring invalidates this transfer assumption.
- Counter init values are specified for Xilinx FPGA startup and functional simulation.
- RO: separate two 16-oscillator banks per response bit; high nibble selects A,
  low nibble B. Only the two selected oscillators operate using decoder-based selection.
- CRO: per response bit k, cfg_A[s]=challenge[(k+s) mod 8],
  cfg_B[s]=challenge[(k+s+3) mod 8], s=0,1,2. This implements six configurable
  controls with a cyclic eight-bit mapping across blocks.
  `SHARED_CFG=1` ties A/B configurations within a block for comparison experiments.
- No target response word should be hardcoded; response bits depend on physical device variation.
- Constraints (`constraints/puf_physical.tcl`, read as an unmanaged constraints Tcl in
  implementation only, after the pin XDC): `ALLOW_COMBINATORIAL_LOOPS` only on the ring
  nets (DRC is not disabled globally); one clock per oscillator at the LUT driving its
  counter; scoped false paths for the control registers into the ring LUTs, `clear_ro`
  into the counter CLR pins, and the first synchronizer stage of the count transfer.
  The clear is safe because the rings are stopped while it changes and run starts at
  least 16 reference cycles after release; the count buses are read only after the rings
  have been stopped for 16 cycles. `PLHOLDVIO-2`, `PDRC-153` and `Place 30-568`
  warnings (LUT output driving counter clock pins) remain visible by design.
- DONT_TOUCH keeps logical branches separate; it cannot remove systematic
  placement/routing bias. Inspect/record routed paths and consider symmetric
  LOC/BEL placement refinements. Use identical placement on different chips.
- Explicit LUT structure, valid flags and robust measurement add overhead. Eight-bit lab VIO
  totals differ from minimal two-bit implementations.
- No PYNQ Linux/AXI overlay is required for this PL/JTAG implementation. An SD-card
  Python notebook is an optional UI extension.
- No authenticated product, cryptographic key extraction, or machine-learning
  resistance claim follows from these four metrics alone.

## Primary implementation references

- AMD UG953 LUT1: https://docs.amd.com/r/2024.1-English/ug953-vivado-7series-libraries/LUT1
- AMD UG953 LUT3: https://docs.amd.com/r/2024.1-English/ug953-vivado-7series-libraries/LUT3
- AMD UG908 VIO commands: https://docs.amd.com/r/2022.1-English/ug908-vivado-programming-debugging/Description-of-hw_vio-Tcl-Commands
- Official Xilinx FPGA lab (PYNQ-Z2 H16/D19/D20 pin examples): https://xilinx.github.io/xup_fpga_vivado_flow/lab5.html
- Verify all pins against your TUL PYNQ-Z2 master XDC before first build.
