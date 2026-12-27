# Jan32 full controller replay and bring-up notes

Frozen build [23bdd3d](https://github.com/aayushshah27/DCMOS-PUF-MAC/tree/23bdd3d/implementations/Jan32). The full functional replay passed with 276 requests, 276 modeled acknowledgements, a final signed position of zero and no controller fault.

## Correction to the phase-command count

The driver calls Device.move once for each of 71 scheduled entries. The starting 0 needs no movement. The next 69 targets decrease by two single steps each, which requires 138 decrement requests. The last target jumps from −138 to 0, which requires 138 individual increment requests. The controller receives **276 single-step commands**. Only the endpoints of each two-step downward interval are recorded, plus the initial and final controls. One nominal step is 17.857 ps. The nominal downward measurement spacing is 35.714 ps. The return is a single scheduled jump covering about 2.464 ns.

The original 56-command replay remains a separate, shorter test. The full schedule has 71 measurement positions and 45,440 lane checks.

## How to check the additional evidence

- Read [the simulator verdict](rtl_result.txt) and [per-command log](rtl_steps.csv). Direction -1 means decrement and +1 means increment. Commands 138 and 276 mark the turnaround and final return. The locked_stub column is a testbench input.
- verify.py verifies the frozen file hashes, calls the unmodified driver with a GPIO stub and checks the resulting reference trace. It then runs the same transactions against the frozen 32-lane RTL in Icarus Verilog using an expanded testbench derived from tests/trace_tb.sv. It compares all status words, counts PSEN and modeled PSDONE pulses, checks the controller fault, and checks all main, shadow and valid values at each capture.
- To reproduce, copy this verification folder to a scratch directory to preserve the archived evidence. Extract the Jan32 review ZIP to a separate directory. From the scratch copy run `python -B verify.py <path-to-extracted-Jan32-review-root>` with Python, iverilog and vvp on PATH. Supply the directory containing package/, tests/ and rtl/, including the frozen jan.bit and jan.hwh under package/.
- The expected full run has 94,070 GPIO transactions, 1,420 simultaneous 32-lane captures and 45,440 lane checks. The driver log and reference trace are synthetic. No physical board, real AXI bus, vendor MMCM timing model, bitstream execution or SDF is involved.

## E12 historical evidence for the paper

The [per-run breakdown](E12-checks.csv) and [log excerpts](E12-log-excerpts.txt) cover 20 earlier V4.1 timing simulations. Each excerpt carries the relative path and SHA-256 of the original local replay.log. All eight summary fields were checked against analysis/timing_and_simulation.csv. No SDF run was launched for this audit.

| Historical group | Simulations | Lanes | Operations per lane per simulation | Lane checks |
| --- | ---: | ---: | ---: | ---: |
| Default reference | 4 | 1 | 577 | 2,308 |
| Default reference | 4 | 4 | 577 | 9,232 |
| Unanchored repeat | 4 | 4 | 577 | 9,232 |
| Seed 41 | 4 | 4 | 577 | 9,232 |
| Seed 42 | 4 | 4 | 577 | 9,232 |
| Total | 20 | | | 39,236 |

The four settings per group were 180°, 144°, 126° and 108°. Across 39,236 lane-transactions there were zero main arithmetic, pairing, unknown or registered readout errors. The runs included 1,753 main/shadow disagreements and 20,137 raw flag errors. Review.md explains that the combinational flag was sampled 4.5 ns after commit when it could still be settling. The zero-error claim applies to the main accumulator and the specified checks only. These runs cannot establish device-dependent behavior.

## First board

Use the identical Jan32 board ZIP. Record the hardware label, image version, environment, UTC times and checksums. The standard --program command immediately runs the whole sweep. It passes through −1 on the way to −2 but does not run a separate 0 → −1 → 0 test. Record the optional isolated check separately if performed. Never count it in the 276 commands.

The hardware CSV stores requested and acknowledged positions at measurement points. The driver checks intermediate acknowledgements and flags controller faults but does not export a continuous LOCKED waveform or individual command log. Record observed behavior and distinguish indirect evidence of lock from a direct measurement.

The worst reported static hold path at 180° is lane 11, bit 19, shadow_acc_reg[19] to early_reg[283], +0.025 ns. Flag anomalous values, especially at either control point. Software cannot measure that slack or uniquely diagnose hold failures. Preserve valid earlier-phase disagreements. Quarantine any main arithmetic error, invalid readout, control disagreement, phase mismatch or incomplete run. Save the console transcript and validator output alongside the original run folder.
