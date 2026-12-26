# AXI and dry-run contract for review

One PS7 master drives AXI GPIO mac_io at 0x41200000 through a protocol converter. FCLK0 is 100 MHz. A top-level MMCME2_ADV with multiplier 10 and output dividers 20 drives a 50 MHz main clock for AXI, PSCLK and the MACs. Only CLKOUT1 uses fine phase shift. It starts 180° after CLKOUT0. The main clock drives the MMCM control port in this integration so the request and completion logic shares the bus clock. The earlier independent MMCM lab used a 100 MHz PSCLK.

## Command

Write an unsigned 32-bit command to byte offset 0, then poll byte offset 8. Toggle bit 31 exactly once per command. Bits 30 and 29 encode the operation. Hold the entire command unchanged until bits 31 through 29 of status equal the requested tag. Only one client can issue commands.

| Operation | Payload | Completion data |
| --- | --- | --- |
| 0 | bit 0 = 0 | 0x4A3220 for 32 lanes |
| 0 | bit 0 = 1 | signed 12-bit position in bits 11 through 0 |
| 1 | bit 0 = 1 for increment, 0 for decrement | position after PSDONE |
| 2 | bits 15 through 8 = B, 7 through 0 = A | position at capture |
| 3 | bits 4 through 0 = lane, bit 5 selects early (1) or main (0) | 24-bit held value |

Status bit 28 reports a controller fault. Bit 27 reports command or readout validity. Bits 26 through 24 are reserved. Bits 23 through 0 contain the data. Invalid reads are rejected by the acquisition client. The RTL blocks step requests outside the interval from −224 through 0, and software may select a narrower interval. Reading a lane after stepping requires a new capture. An accepted step invalidates the previous capture.

## Fixed transaction

The sequence is reset, 520 enabled operations, one gap with zero operands and enable low, then one more enabled operation. At the final launch the registered operands transition from zero to 127 and 127. The main register commits one cycle later. The shadow register samples between launch and commit. At the shadow edge after commit, the held early register saves the previous shadow sample and its validity. The main domain then stores the early word, valid bit and the main result. MMCM changes are allowed only while the MACs are reset and idle. The control and readout do not depend on the captured early data for feedback.

The accumulator before the final operation is 8,387,080 and the expected 24-bit result is 8,403,209 (−8,374,007 signed). The two values lie on opposite sides of the signed overflow boundary. Every transaction starts from the same reset state. The per-lane XOR is computed from both words in the Python client.

## Independent checks without a PYNQ board

Run from the root of the review bundle. The Python model works at the register interface. The Icarus test drives the same generated trace through the actual integrated RTL using a small MMCM handshake stub. The 327 responses include four captures in all 32 lanes and 56 single-step commands. No SDF is involved.

```text
python tests/check.py 32
iverilog -g2012 -DLANES=32 -s trace_tb -o tests/driver.vvp rtl/phase_control.sv rtl/acquire_core.sv rtl/mac_puf_top_v4.v rtl/mac_puf_array_v4.v tests/trace_tb.sv
vvp tests/driver.vvp
```

For Aayush's independent harness, implement read(8) and write(0, word), then pass that object to Device(io, 32, False) in package/acquire.py. A valid request may return the old status for any number of polls until completion within the one-second timeout. Validating the binary and the hardware requires separate review. This harness cannot test the real AXI link, device startup, physical phase or metastability.
