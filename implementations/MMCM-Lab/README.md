# Standalone MMCM phase experiment

This lab is isolated from the frozen [V4.1 hardware baseline](https://github.com/aayushshah27/DCMOS-PUF-MAC/tree/4dd94688a192ecb863986a4af68e6cbb6ded5f84/implementations/V4.1). It contains one toggle source and one dummy capture path. It contains no MACs, GPIO driver or board interface. Do not program this design onto a board.

## What the simulation checked

Vivado 2026.1 XSim used the AMD MMCME2_ADV model. The 100 MHz reference is also PSCLK. The feedback multiplier is 10 and the output dividers are 20, giving a 1 GHz VCO and 50 MHz main and shadow clocks. Only CLKOUT1 uses dynamic fine phase shift. The starting shadow offset is 180° (10 ns). The nominal step is 1/56 of the VCO period, about 17.857 ps or 0.3214° at the output. See [AMD UG472, Dynamic Phase Shift Interface](https://docs.amd.com/api/khub/documents/1kFbRqzm2fhwGy~cLQG2yA/content#page=76).

The controller pulses PSEN for one PSCLK cycle, holds direction until PSDONE, and changes its position counter only on completion. It counts signed positions modulo 1,120. A fresh rising request is required. The host must wait for ready before requesting a step. A timeout or loss of lock latches fault and requires a controller and MMCM reset. In integration, synchronize external requests into the PSCLK domain and gate measurements until the phase has settled.

The testbench checks individual commands, counts completions, monitors every main period after acquisition and timestamps nine settled checkpoints. Four alternating data samples are taken at each checkpoint. The nominal target in the CSV is truncated to whole picoseconds. The measured columns come from edge timestamps at 1 ps simulator resolution.

| Cumulative acknowledgements | Position in steps | Shadow offset (ns) | Disagreements |
| ---: | ---: | ---: | ---: |
| 0 | 0 | 10.000 | 0/4 |
| 1 | −1 | 9.982 | 0/4 |
| 28 | −28 | 9.500 | 4/4 |
| 56 | −56 | 9.000 | 4/4 |
| 84 | −28 | 9.500 | 4/4 |
| 112 | 0 | 10.000 | 0/4 |
| 140 | 28 | 10.500 | 0/4 |
| 168 | 56 | 11.000 | 0/4 |
| 224 | 0 | 10.000 | 0/4 |

Each of 24 LUT1 buffers has a **simulation-only** 400 ps delay. Early samples capture the previous toggle before the modeled 9.6 ns transition. These 12 disagreements are deterministic. They give no evidence of device variation or PUF entropy. The test does not model analog setup/hold violations, jitter or metastability.

[Edge data](evidence/phase.csv) · [Simulation summary](evidence/xsim.txt) · [Controller fault tests](evidence/faults.txt)

Open [the interactive viewer](evidence/phase.html) locally after cloning or downloading the branch. It displays the same 36 observations as the CSV and works offline. GitHub displays the HTML source in its file viewer.

## Routed implementation at the starting phase

Vivado routed all 110 nets that required routing on the XC7Z020-1CLG400. The [MMCM settings](evidence/route/mmcm.rpt) enable fine phase control only on CLKOUT1. The [clock report](evidence/route/clocks.rpt) shows a 20 ns period on both outputs and a 10 ns separation between rising edges.

| Check | Result |
| --- | --- |
| [Setup WNS / TNS](evidence/route/summary.rpt) | +0.206 ns / 0.000 ns |
| [Hold WHS / THS](evidence/route/summary.rpt) | +0.122 ns / 0.000 ns |
| [Maximum chain path](evidence/route/chain_max.rpt) | 24 LUT1 stages, 9.269 ns including 3.432 ns logic and 5.837 ns routing |
| [Minimum chain path](evidence/route/chain_min.rpt) | 3.197 ns data delay, +12.588 ns hold slack |
| [Routed utilization](evidence/route/resources.rpt) | 73 slice LUTs, 29 registers, 6 CARRY4s and one MMCM |
| [Routing errors](evidence/route/routing.rpt) | 0 |

The tightest hold path is between the two lock synchronizer registers. The tightest setup path runs from the launch register to the shadow sample register. These margins apply to internal timing at **180° only**. Three inputs and 18 outputs lack external delay constraints. No bitstream was generated for this experiment.

The 9.269 ns value is a static timing estimate for this route. The behavioral sweep above uses the 9.6 ns artificial delay. Post-route SDF simulation and physical board measurements are pending. The test cannot establish the physical phase at which a capture fails.

The archived [reports](evidence/route/) omit the local host name and working directory. Rebuilding writes new reports and a checkpoint into `route/`, leaving the archived evidence intact.

## Repeat the experiment

Use Vivado 2026.1 with xc7z020clg400-1 support. In a fresh extracted folder run the following from a Vivado command prompt. This creates the project and starts XSim in the visible GUI.

```text
vivado -mode gui -source start.tcl -tclargs -live
```

Keep the READY marker in the folder for automatic launch. The simulation writes `project/phase_lab.sim/sim_1/behav/xsim/phase.csv`. The previously recorded evidence is kept separately. Check the Tcl console for PHASE_LAB_PASS. If opening the saved project, select Run Behavioral Simulation followed by Run All. Zoom Fit shows the complete run.

In a second, fresh Vivado session, run `vivado -mode gui -source route.tcl` to synthesize and route the standalone design, save a checkpoint and report the initial clock relationship and internal timing. No board pin assignments or external I/O budgets are provided. Treat the result as an internal path study. Static timing at the initial setting cannot sign off a dynamic sweep.

For independent controller fault tests, use Icarus Verilog.

```text
iverilog -g2012 -s tb_faults -o faults.vvp rtl/phase_control.sv tb/tb_faults.sv
vvp faults.vvp
```

Run `./verify.ps1` in PowerShell to check the archived CSV against the phase commands, observed edges and toggle states. For the next experiment, use the routed data path and actual clock arrival times to choose a smaller sweep around the capture boundary. Repeat the checks with annotated delays before integrating with a copy of the four-MAC system.
