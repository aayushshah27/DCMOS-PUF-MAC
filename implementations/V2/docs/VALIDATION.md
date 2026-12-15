# Validation performed in this workspace

- Icarus Verilog 12.0: counter edge/wrap/reset test passed.
- Both architectures: all 256 challenges passed transaction tests including
  latching, fixed window, independent frequency/count bounds, stable capture,
  comparator and valid-mask behavior, held start, and reset abort.
- Forced tie, stalled oscillator, and counter wrap tests passed.
- Four physical-primitive top variants elaborated (demo/lab x RO/CRO) using
  local LUT/VIO port stubs. This is not AMD synthesis or physical verification.
- Seven Python metric tests passed, including exact hand-checkable HD values,
  matching challenges/builds, missing baseline, one-board and duplicate cases.
- Artificial per-gate delay smoke sweep completed for 2 artificial devices x
  256 challenges x 2 synthetic conditions x 1 trial x 2 architectures = 2048 rows.
  Both artificial devices retained fixed gate variations across conditions.
  Small-sample output is included to demonstrate the simulation pipeline.
- Python scripts compile. Baseline RTL is retained.

See results/verification.log and the explicitly SIMULATED_ONLY results.

Not run: Vivado IP generation/Tcl execution, synthesis, place-and-route, DRC/CDC
analysis, bitstream generation, JTAG capture, or physical FPGA experiments.
The build/collector scripts are implementation candidates requiring the user's
installed Vivado and board. No hardware reliability, uniqueness, LUT count or
power result was produced in this workspace.
