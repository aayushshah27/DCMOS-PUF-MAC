# Reconfigurable PUF Project — Complete Package

This project contains the simulation/evaluation workflow and the PYNQ-Z2 Vivado implementation for Ring-Oscillator PUF (RO-PUF) and Configurable Ring-Oscillator PUF (CRO-PUF).

## Project structure

```text
puf_project_complete/
├── README.md
├── rtl/                         # Synthesizable FPGA designs
│   ├── ro_puf_hw.v              # RO-PUF hardware RTL
│   ├── cro_puf_hw.v             # CRO-PUF hardware RTL
│   └── cro_demo.v               # 2-bit switch/LED board demonstration
├── constraints/                 # PYNQ-Z2 pin and implementation constraints
├── scripts/                     # Vivado Tcl build/report scripts
├── bitstream/                   # Existing CRO demo bitstream
├── reports/                     # Existing Vivado utilization and power reports
├── logs/                        # Existing Vivado logs and journals
└── simulation/
    ├── ro/                      # Delay-injected RO simulation model and testbench
    ├── cro/                     # Delay-injected CRO simulation model and testbench
    ├── data/                    # Previously generated response dumps
    ├── analyze.py               # Uniqueness/reliability calculations
    └── run_all.sh               # Re-run simulation sweeps and analysis
```

## Start here

- For the FPGA implementation, read `rtl/ro_puf_hw.v`, `rtl/cro_puf_hw.v`, and `rtl/cro_demo.v`.
- For the simulation methodology, read `simulation/ro/ro_puf.v` and `simulation/cro/cro_puf.v`.
- For the metric calculations, read `simulation/analyze.py`.
- Existing response dumps are in `simulation/data/`.

## Reproduce simulation results

Requirements: Icarus Verilog (`iverilog` and `vvp`) and Python 3.

From this directory run:

```bash
bash simulation/run_all.sh
```

The script compiles both simulation models, runs nominal sweeps for 40 independent seeds and perturbed-condition sweeps for 20 seeds across six conditions, then calculates uniqueness and reliability. It overwrites the response dumps in `simulation/data/`.

To calculate metrics from the existing dumps without rerunning the sweeps:

```bash
python3 simulation/analyze.py simulation/data/ro_data.txt "RO-PUF"
python3 simulation/analyze.py simulation/data/cro_data.txt "CRO-PUF"
```

## Vivado workflow

Run Vivado Tcl commands from the project root:

```tcl
source scripts/build_reports.tcl
source scripts/power_impl.tcl
source scripts/gen_bitstream.tcl
```

The target device is the PYNQ-Z2 FPGA (`xc7z020clg400-1`). The existing `bitstream/cro_demo.bit` is the previously generated board-demo bitstream. The XDC files are in `constraints/`.

## Interpretation and scope

- Uniqueness and reliability in this package are derived from delay-injected RTL simulation, where independent seeds model distinct simulated devices and perturbed conditions model environmental variation. They are not measurements across 40 physical FPGA boards.
- LUT utilization and power values are from the included Vivado reports. Power is an implementation estimate, not a direct board power measurement.
- The board demo uses two physical switches as a 2-bit challenge and two LEDs as a 2-bit response. This is distinct from the 8-bit simulation evaluation.
- The simulation models and synthesizable FPGA RTL are separate implementations serving different purposes. Review their equivalence before claiming that simulation metrics directly characterize the programmed hardware.

## Notes

The synthesizable RTL, constraints, Tcl scripts, reports, logs and bitstream from the supplied V1 implementation are preserved. Simulation-only models, testbenches, analysis code and response datasets are organized under `simulation/` so they do not get confused with FPGA-synthesizable RTL.
