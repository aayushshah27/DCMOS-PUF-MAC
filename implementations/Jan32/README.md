# Jan32 Â· 32-MAC PYNQ-Z2 acquisition

This branch adds dynamic shadow phase control and an AXI acquisition system to the [four-lane V4.1 baseline](../V4.1) using the [MMCM experiment](../MMCM-Lab). It preserves both earlier versions. **All five datasets are software rehearsals. Physical board measurements are pending.**

## Downloads

| File | Contents |
| --- | --- |
| [Jan32-boards.zip](downloads/Jan32-boards.zip) | Identical image for all five PYNQ-Z2 boards, matching HWH, acquisition and validation programs, manifest and runbook |
| [Jan32-STUB-only.zip](downloads/Jan32-STUB-only.zip) | Five simulated run folders with capture.csv, run.json and complete.json, plus validator and manifest |
| [Jan32-review.zip](downloads/Jan32-review.zip) | Public Vivado 2026.1 review package with RTL, board definitions, Tcl, tests, placement evidence and sanitized reports |
| [SHA-256 checksums](downloads/Jan32-SHA256SUMS.txt) | Checksums for the three published ZIP files |

Verify the ZIPs from `downloads/` using `sha256sum -c Jan32-SHA256SUMS.txt`. The bitstream SHA-256 is `733c877fdbbe3b8618a7ef36bd9fde1d54e1096133cb3ece4a5ac216575f292d`. See the [freeze manifest](package/freeze.json) for the checkpoint, HWH, software, RTL and schedule.

## Dry-run results

| Simulated board | Rows | Disagreements | CSV validation |
| --- | ---: | ---: | --- |
| SIM_Z2-01 | 45,440 | 0 | Passed |
| SIM_Z2-02 | 45,440 | 0 | Passed |
| SIM_Z2-03 | 45,440 | 0 | Passed |
| SIM_Z2-04 | 45,440 | 0 | Passed |
| SIM_Z2-05 | 45,440 | 0 | Passed |
| **Total** | **227,200** | **0** | **5/5 passed** |

The ideal GPIO stub returns matching main and shadow values. These counts test the acquisition workflow and cannot establish physical timing, uniqueness, reliability or entropy. The [per-run summary](reports/dry_run_summary.csv) records the source, folder and file hashes. See [ingestion results](reports/ingestion.txt), [fault tests](reports/protocol.txt) and [RTL replay](reports/replay.txt).

Every run uses 32 lanes, fixed 127 Ã— 127 operands, 520 warm-up operations and 20 repeats per position. The schedule has 70 distinct nominal phase settings from 180Â° down to 135.643Â° plus a return to 180Â° for a total of 71 measurements per repeat. The controller steps by two nominal 17.857 ps increments between adjacent measurements on the downward sweep. Acknowledged steps are nominal settings. Actual phase and skew require hardware validation.

To verify all five archived runs offline in a POSIX shell, start in this directory and extract into a fresh folder.

```sh
unzip downloads/Jan32-STUB-only.zip
cd Jan32-STUB
python3 check_csv.py stub stub/SIM_Z2-*
```

Keep simulated records out of hardware analysis. The validator rejects these folders in hardware mode. For a new rehearsal or a real board, extract **Jan32-boards.zip** and follow the [runbook](package/RUNBOOK.md). The scripts under package/ are review copies. The board ZIP includes the required jan.bit and jan.hwh beside them.

## Implementation evidence

| Full PSâ€“PL system | Result |
| --- | --- |
| Part | XC7Z020-1CLG400 |
| Clock and initial shadow phase | 50 MHz, 180Â° |
| WNS / WHS | +0.184 ns / +0.025 ns |
| TNS / THS | 0 ns / 0 ns |
| LUTs / registers / CARRY4 / DSP | 5,318 / 5,546 / 602 / 0 |
| Shared main and shadow D-net pairs | 768 / 768 |
| Routable nets locked and fully routed | 9,909 / 9,909 |

Static timing covers the starting phase. Monitor the 25 ps hold margin. Earlier shadow sampling intentionally stresses the data path. Physical MMCM behavior, overlay startup and AXI operation still need testing on the boards.

[Timing summary](reports/timing.rpt) Â· [Worst hold path](reports/hold.rpt) Â· [Shadow timing](reports/forward_max.rpt) Â· [Readout](reports/readout_max.rpt) Â· [Utilization](reports/utilization.rpt) Â· [Paired D nets](reports/pairs.csv) Â· [Route lock](reports/locked_route.rpt) Â· [Bitstream generation](reports/bitgen.txt)

## Reproduction and review

Use [the protocol and offline checks](PROTOCOL.md) for the driver and RTL. The original locked.dcp is retained offline because it embeds machine-specific build paths. Its SHA-256 is recorded in the freeze manifest. Use the [placement table](reports/placed_cells.csv) and [routing evidence](reports/locked_route.rpt) for public review. The public review ZIP omits the checkpoint and removes machine details from reports. Its checksum differs from the local review archive. The board and simulated data archives are byte-for-byte unchanged.

For a separate comparison build from a clean checkout, run `python board_setup.py` and then `vivado -mode batch -source rebuild.tcl` in this directory. The board setup script retrieves pinned PYNQ-Z2 definitions and checks their hashes. The rebuild helper stops at routing and has not been run again after freezing. Use the original image across all boards, since a new implementation may have different placement or routing.

The original review, image, freeze and bundle scripts record the build workflow. They depend on the live project, generated files, logs and rehearsal folders. They are unnecessary for deployment or CSV validation.
