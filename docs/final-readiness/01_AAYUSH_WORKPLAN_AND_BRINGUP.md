# Aayush: Final Pre-Hardware Workplan and Board Bring-Up Protocol

**Project:** DCMOS-PUF-MAC
**Implementation:** Jan32, 32-MAC integrated acquisition build
**Reference branch/commit supplied by team:** `experiment/jan32-acquisition` / `23bdd3d`
**Frozen bitstream SHA-256:** `733c877fdbbe3b8618a7ef36bd9fde1d54e1096133cb3ece4a5ac216575f292d`

## 1. Purpose and scope

This document prepares Aayush's verification and coordination work for physical board access. The 32-MAC implementation is frozen. This is a documentation and test-procedure handoff, not a request to redesign the RTL or regenerate the bitstream.

Aayush's responsibilities are:

- Review the frozen release identity and interface assumptions.
- Be ready to verify main MAC correctness and shadow/readout validity on the board.
- Preserve raw acquisition output and record any failed or quarantined run.
- Coordinate the CSV handoff with Het.
- Contribute the MAC architecture, implementation, verification and limitations sections to the paper.

## 2. Frozen experiment configuration

| Parameter | Frozen configuration |
|---|---:|
| FPGA | PYNQ-Z2, XC7Z020-1CLG400 |
| Vivado release | 2026.1 |
| MAC instances | 32 |
| Operand A | signed 127 |
| Operand B | signed 127 |
| MAC clock | 50 MHz |
| Initial shadow phase | nominal 180 degrees |
| Nominal fine phase resolution | 17.857 ps per MMCM step |
| Sweep positions | 70 distinct nominal settings plus return control = 71 |
| Repetitions per position | 20 |
| Warm-up operations | 520 |
| Expected rows per board | 32 x 71 x 20 = 45,440 |
| Five-board expected rows | 227,200 |

The frozen schedule `0, -2, -4, ..., -138, 0` has 70 distinct settings and a final return control. Each of the 69 downward intervals requires two one-step commands, for 138 decrements. Returning directly from -138 to zero requires 138 increments. That gives **276 phase commands per complete sweep**. One nominal step is 17.857 ps. Consecutive downward measurements are 35.714 ps apart.

The nominal phase/offset columns are calculated from acknowledged MMCM position. They are not independent measurements of the physical clock edge or skew.

## 3. Before board access

### 3.1 Release identity

- [ ] Preserve the original `Jan32-boards.zip` without modifying it.
- [ ] Verify its published SHA-256 against `Jan32-SHA256SUMS.txt`.
- [ ] Verify the bitstream SHA-256 against the freeze manifest.
- [ ] Verify the HWH and acquisition-script hashes against the freeze manifest.
- [ ] Keep the original four-MAC V4.1 image separate. Do not pool its data with Jan32.
- [ ] Record the physical board-to-ID mapping before running anything.

### 3.2 Software rehearsal

- [ ] Confirm the exact PYNQ image and Python environment expected by the runbook.
- [ ] Confirm the acquisition script and matching HWH/bitstream are from the same release archive.
- [ ] Rehearse the documented command on a stub or offline environment only.
- [ ] Confirm the full CSV schema is accepted by Het's pipeline.
- [ ] Agree who owns the board, who runs the command, and who independently checks the output.

Do not edit the frozen `acquire.py`, `check_csv.py`, `freeze.json`, RTL, or bitstream to work around an uninvestigated board issue. Preserve the failure and diagnose it first.

## 4. Physical bring-up procedure

Use one board first. Do not begin all five boards simultaneously.

### Stage A â€” board and release checks

1. Label the physical board with its stable ID (`Z2-01` through `Z2-05`). Record the PYNQ image version and date.
2. Copy and extract the exact same `Jan32-boards.zip` archive used for every board.
3. Verify the archive checksum before extraction and the included release checksums after extraction.
4. Confirm the board model is PYNQ-Z2 / XC7Z020-1CLG400.
5. Stop other processes that may access programmable logic or the same AXI GPIO interface.

**Pass:** correct board identified; release checksums match; no other PL/MMIO client is active.

**Stop:** board identity mismatch, checksum mismatch, missing files, or another process owns the interface.

### Stage B â€” program and initialize

Run the exact command documented in the Jan32 runbook:

```bash
python3 acquire.py --program --board-id Z2-01
```

The script is expected to program the frozen image, initialize the overlay, check the GPIO map/build signature, and verify that the phase position starts at zero (the nominal 180-degree starting phase).

**Pass:** overlay loads; expected build signature and 32-lane count are returned; controller reports no fault; initial phase position is zero.

**Stop:** PYNQ import failure, missing `mac_io`, unexpected address/signature, MMCM fault, command timeout, or phase readback mismatch. Save console output and the generated failure folder. Do not guess AXI addresses.

### Stage C â€” phase controller sanity

The Stage B command runs the entire acquisition. Check the following during that run. If the team separately performs a `0 -> -1 -> 0` test, record it separately in the run log and exclude those two commands from the sweep count.

- [ ] Initial position reports zero.
- [ ] The first measured move from 0 to -2 succeeds through two acknowledged decrements.
- [ ] The last downward measurement is at -138.
- [ ] The full excursion completes with 138 decrements and 138 increments (276 commands total).
- [ ] Every accepted command receives the matching acknowledgement tag.
- [ ] The controller reports no fault. Record any independent lock observation separately.
- [ ] Return-to-zero position readback succeeds.

The [functional replay](verification/README.md) records [all 276 modeled acknowledgements](verification/rtl_steps.csv). On hardware, the driver checks every acknowledgement but saves requested and acknowledged positions only at measurement points. The CSV does not directly measure MMCM lock or physical phase. [Download the verification evidence](Jan32-readiness-evidence.zip).

**Pass:** full sweep reaches -138 and returns to zero, with acknowledgements and no fault.

**Stop:** a missing or unexpected acknowledgement, position mismatch, lock fault, or failure to return to zero. Preserve the failed run and do not interpret it as PUF data.

### Stage D â€” arithmetic and capture sanity

The acquisition transaction resets the MACs, performs 520 enabled operations with signed operands 127 x 127, inserts the documented gap, and performs the final operation. The expected pre-final accumulator and final result are:

- Prior accumulator: `0x7FFA08` = 8,387,080.
- Product: 127 x 127 = 16,129.
- Final 24-bit result: `0x803909` = 8,403,209 unsigned, or -8,374,007 signed after 24-bit two's-complement interpretation.

For every lane:

- [ ] `main_hex` equals `expected_hex`.
- [ ] `main_ok` is 1.
- [ ] `valid` and `readout_valid` are 1.
- [ ] Main and shadow held words are present.
- [ ] `xor_hex` equals `main_hex XOR shadow_hex` as calculated by the acquisition client.
- [ ] The initial and return-to-zero control positions have zero disagreement. If not, quarantine the run.

A valid disagreement at an earlier phase is an experimental observation and should be retained. Do not discard it merely because the `pass` field is zero. The runbook explicitly defines `pass` using the all-equal control convention; a valid stress-phase disagreement can have `pass=0`, `flag=1`, `readout_valid=1`, and `main_ok=1`.

### Stage E â€” complete acquisition and CSV check

Validate the run started in Stage B. Do not run multiple clients against the same AXI GPIO.

Expected per-board result:

- 71 phase positions.
- 20 repetitions per position.
- 32 lane records per repetition.
- 45,440 CSV rows.
- A `run.json`, `capture.csv`, and `complete.json` in a new timestamped hardware run folder.
- Final acknowledged phase position zero.

Then validate the exact run folder with the supplied validator in hardware mode:

```bash
python3 check_csv.py hardware <RUN_FOLDER>
```

**Pass:** validator reports PASS, exactly 45,440 rows, correct board/build identity, valid phase order, main arithmetic and readout validity, and final phase zero.

**Stop/quarantine:** missing rows, extra rows, hash mismatch, duplicate board ID, wrong source, failed control point, invalid readout, arithmetic mismatch, phase mismatch, or incomplete run. Preserve `FAILED.txt`, `capture.partial`, console logs and all metadata. Never relabel a stub run as hardware.

## 5. Five-board collection order

1. Complete the first-board bring-up and one valid full acquisition.
2. Copy the complete run folder off the SD card and verify it.
3. Use the same release archive on the next board; change only the board ID.
4. Keep the board-ID mapping stable across all runs.
5. Do not rebuild or regenerate the bitstream between boards.
6. Keep each board's raw run folder and checksum. Do not overwrite prior runs.
7. Select one complete run per board for the primary cross-board comparison. Preserve additional whole-run repeats separately.

## 6. Failure handling

| Failure | Action |
|---|---|
| Checksum mismatch | Stop; restore from the preserved original archive. |
| PYNQ or permission issue | Record exact error and environment; do not edit the release. |
| Missing GPIO or wrong signature | Check bitstream/HWH pair and archive identity; do not guess addresses. |
| Timeout / MMCM fault / phase mismatch | Preserve failed folder and console output; stop that board's run. |
| Main arithmetic mismatch | Quarantine run; do not count as PUF response. |
| Invalid readout | Quarantine run; preserve raw partial data. |
| Disagreement at initial or return control | Quarantine run; do not treat as a valid PUF response. |
| Disagreement at a stress phase with valid readout and correct main result | Retain as a candidate timing observation. |
| Python blocks in an MMIO read | Software polling timeout may not interrupt a blocked bus read; record failure and restart only using the agreed recovery procedure. |

## 7. Evidence to preserve for each board

- Physical board ID and board-to-label mapping.
- PYNQ image/software environment.
- Release archive name and SHA-256.
- Bitstream/HWH SHA-256.
- Acquisition command and UTC start/end time.
- Console log.
- `run.json`, `capture.csv`, `complete.json`.
- Validator output.
- Any `FAILED.txt` or `capture.partial` from failed attempts.
- Notes on reset, MMCM lock, phase acknowledgements, and any observed anomaly.

Use `templates/05_BOARD_RUN_LOG_TEMPLATE.csv` to record each physical run.

## 8. Interpretation guardrails

- Five boards means five physical devices. The 32 MAC lanes are nested observations within each device, not 32 additional independent devices.
- Repetitions are repeated measurements, not independent devices.
- The five software-stub runs validate software/data handling only. Their zero disagreements are expected from the ideal stub.
- Static timing closure is reported at the initial 180-degree configuration. It does not establish timing closure or analog behavior at every dynamically shifted phase.
- The +0.025 ns worst hold slack is positive but narrow; monitor the initial build and do not make implementation changes casually.
- Nominal phase values are derived from acknowledged MMCM step counts. Do not describe them as independently measured physical offsets.
- Do not claim PUF entropy, uniqueness, or reliability until real hardware data and a defensible statistical method support those claims.

## 9. Paper handoff

The paper can describe architecture, shared-datapath implementation, simulation/RTL verification and Vivado implementation using their respective evidence. Hardware results must be inserted only after validated physical runs. If hardware collection fails, report the limitation honestly and keep the paper's claims within the verified evidence.
