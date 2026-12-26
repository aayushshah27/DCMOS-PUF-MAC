# Five-board PYNQ-Z2 capture

Use the exact same extracted folder on every TUL PYNQ-Z2 (XC7Z020-1CLG400). Use a working PYNQ Linux image and a Python environment with the PYNQ package. No JTAG session, laptop Vivado installation or external PL clock is required to run this overlay.

## Before collection

1. Label the boards Z2-01 through Z2-05. Record the physical board associated with each label, PYNQ image version, power source and date. Keep these labels stable.
2. Preserve the original ZIP and its SHA-256. Copy that same archive to each board and extract it into a writable directory. Do not regenerate the bitstream per board. The file names jan.bit and jan.hwh must match.
3. In a terminal in this directory, check the bundle using `sha256sum -c SHA256SUMS`. A mismatch means the folder must be restored from the original archive.
4. Optional offline rehearsal, including on a laptop with Python 3.8 or newer. This does not import PYNQ or program anything.

```sh
python3 acquire.py --dry-run --board-id TEST
```

## January 5 and 6

Stop other PL users. The following command replaces the programmable logic design and starts the complete sweep. Run it once for the first board. For the other boards change only the ID.

```sh
python3 acquire.py --program --board-id Z2-01
```

Wait for COMPLETE hardware. The script verifies the file hashes, checks the GPIO map and hardware signature, confirms the initial position and captures a 180° control before moving the clock. It returns to 180° and collects a final control. A new timestamped folder is created for each run. No existing run is overwritten.

**Keep the whole run folder** with run.json, capture.csv and complete.json. Only successful hardware runs under runs/hardware are eligible for analysis. The folder runs/stub is for rehearsal only. Copy results off the SD card before switching boards or shutting down. Use the normal operating system shutdown procedure.

To independently check the five selected run folders, pass their actual paths in place of DIR1 through DIR5.

```sh
python3 check_csv.py hardware DIR1 DIR2 DIR3 DIR4 DIR5
```

For testing ingestion with stub files, replace hardware with stub. The validator checks the source label, frozen build, file integrity, phase order, row count, unique board IDs, expected main result, readout validity and XOR. Select one complete run per board for the primary comparison. Preserve repetitions of whole runs separately.

## Stop conditions and recovery

- Missing PYNQ module or permissions. Use a PYNQ-enabled terminal on the board. Verify the board model and Linux image before retrying.
- Missing mac_io or unexpected address. Check jan.hwh and jan.bit are from the same archive. Do not guess GPIO addresses.
- Timeout, rejected command, phase mismatch or lock fault. Preserve FAILED.txt and capture.partial, stop other MMIO clients and rerun the same command. A retry reloads the image and returns the phase counter to zero. If it persists, save the console error and stop collection on that board.
- Main arithmetic error, invalid readout or disagreement at the initial/final control. Quarantine the run. Do not count it as a PUF response. A disagreement at an earlier phase is a measurement and is retained.
- If Python blocks in a hardware bus read, its software polling timeout cannot interrupt that read. Record the failure before restarting the board. A successful dry run cannot rule out bus or clock startup failures.
- Keep the fixed four-lane V4.1 image for separate diagnostics only. Never pool its measurements with this build.

## What a row means

The script resets the MACs, applies 520 identical signed 127 × 127 operations, clears the operand inputs for a gap and then issues the same product once. The expected main result is the 24-bit wraparound of 521 × 127 × 127. All lanes are sampled in parallel and read from held registers. The next request cannot overwrite an unread sample unless a second software client accesses the GPIO.

The first 17 fields retain the V4.1 driver order. Additional columns record source, build hash, instance, repeat, phase index, requested and acknowledged positions, nominal offset, prior accumulator, main correctness, readout validity and error vector. The instance ID is local to a board. Phase index distinguishes the opening and closing controls. Values for accumulator and XOR are six hexadecimal digits. Preserve leading zeros. Decode the accumulator as signed two's complement if needed.

- `pass` follows the original all-equal control convention. **Do not filter stress data on pass.** A valid disagreement has pass=0, flag=1, readout_valid=1 and main_ok=1.
- `flag` and `error_vector_hex` are computed from the two held words in software. The hardware provides the paired values and comparison validity.
- `phase_deg` and `nominal_offset_ps` are calculated from the acknowledged MMCM position. These are nominal settings, not independent measurements of the physical edge or skew.
- Every stub record has source=stub and an ID starting with SIM_. Stub rows do not represent manufacturing variation.
- Analyze lanes nested within each of five devices. Physical lane locations and repeated samples are not independent boards.
