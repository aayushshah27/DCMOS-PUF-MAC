# PYNQ-Z2 · V4.1 four-MAC control

Use this on a **TUL PYNQ-Z2 with XC7Z020-1CLG400** running a compatible PYNQ Linux image. This overlay is for initial board checks at 50 MHz and a fixed 180° phase. It does not implement dynamic phase shifting, continuous workload playback, or a complete PUF acquisition system. No hardware measurements are included.

## Board test

Copy the contents of the overlay ZIP into one directory on the board. Keep mac_v41.bit and mac_v41.hwh together. Use a terminal in that directory with the board's PYNQ Python environment. Stop any running PL workloads first. The following explicit command replaces the currently loaded programmable logic design and writes a new CSV.

```sh
python3 mac_v41.py --program --board-id Z2-01 --csv Z2-01-control-01.csv
```

Choose a different file name for each run. A successful control test prints `Control checks=3332 errors=0`. Check each lane's signed multiply-accumulate result, early shadow sample, XOR, validity and registered flag in the CSV. The first 577 transactions use the V4.1 operand sequence. Another 256 test individual lane selection. The software issues transactions separately, so spacing differs from the original pipelined simulations. All hexadecimal accumulator samples are 24-bit two's complement.

To exercise one operation interactively, in a notebook in the same folder, run the following only when ready to reconfigure the board.

```python
from mac_v41 import load
overlay, mac = load()
mac.reset()
print(mac.step(3, 4, mask=15))
```

Each of the four lanes should return (12, 12, 0, 1, 0) for main, early sample, XOR, valid and mismatch respectively. The next enabled operation accumulates on top of 12. Call mac.reset() to clear all lanes.

## Interface

The PS7 FCLK0 runs at 100 MHz. A clock wizard produces 50 MHz main and shadow clocks, with a 10 ns edge separation. The PS7 general-purpose AXI master drives an AXI3 to AXI4-Lite converter and dual-channel GPIO. Processor reset and MMCM lock feed the reset controller. An internal reset is sampled by the main clock. There is no PL header wiring, board LED output or external test-clock requirement. The earlier bench XDC is intentionally absent. The PS IP and clock wizard supply the clock constraints.

| Offset | Purpose |
| --- | --- |
| 0x41200000 + 0x00 | Command word, software writes |
| 0x41200000 + 0x08 | Status word, software reads |

| Bits | Command | Status |
| --- | --- | --- |
| 31 | Toggle to issue exactly one operation | Acknowledged toggle |
| 30 | Active-high reset, keep bit 31 low | Reset active |
| 29, 28 | Reserved | Valid and mismatch respectively |
| 27..26 | Lane index 0 through 3 | Echo lane |
| 25..24 | Page index 0 through 3 | Echo page |
| 23..20 | Reserved | Part of 24-bit data |
| 19..16 | Independent lane enable mask | Part of 24-bit data |
| 15..8, 7..0 | Signed B, signed A | Part of 24-bit data |

Pages 0, 1, 2 and 3 hold the main result, early result, XOR and identifier 0x4104B4. All enabled lanes receive the same operand pair. The shadow edge follows launch by 10 ns, main commits at 20 ns and the next shadow edge records the pair at 30 ns. Software waits for the acknowledge toggle before reading held samples. Keep the toggle unchanged while selecting lanes or pages. Use one software client.
