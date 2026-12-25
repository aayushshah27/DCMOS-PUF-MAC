# V4.1 four-MAC PYNQ-Z2 baseline

This directory preserves the fixed **50 MHz, 180°** control implementation built with Vivado 2026.1 for the TUL PYNQ-Z2 (`xc7z020clg400-1`). It is based on [V4 at 9430d95](https://github.com/aayushshah27/DCMOS-PUF-MAC/tree/9430d952ada28e48dadcd776a1596f0487d4b9e8). The original [V4 RTL](../../rtl/v4) remains separate. Use only one version of the modules in a fileset.

**Board testing is pending.** The routed design met timing and passed bitstream DRC. The GPIO boundary was simulated. PS software, live AXI transfers, board reliability and PUF entropy remain unverified. This design uses a fixed phase. Dynamic phase control and larger arrays are follow-up experiments.

## What to use

- [Overlay ZIP](overlay/mac_v41.zip) contains the original `mac_v41.bit`, its matching hardware handoff and the [Python driver](mac_v41.py). [SHA-256 checksums](overlay/SHA256SUMS.txt) apply to the extracted files. Use this same image across boards for device comparisons. The release and GUI bitstreams have identical configuration payloads. A rebuild can change timestamps, placement or routing.
- [Board protocol and test procedure](BOARD.md) describe the AXI GPIO interface at `0x41200000`. Programming replaces the current PL design. This is a PYNQ overlay, not a boot image.
- [MAC top](rtl/mac_puf_top_v4.v) keeps the `shared_sum` hierarchy and applies `DONT_TOUCH` to `next_acc`. Only the main register feeds back. The [array](rtl/mac_puf_array_v4.v) retains the V4 interface and logic. [mac_control.v](rtl/mac_control.v) holds samples and [pynq_mac.sv](rtl/pynq_mac.sv) connects the block design.
- [platform.tcl](platform.tcl) builds the PS, clock wizard, reset, AXI converter and GPIO. PS FCLK0 at 100 MHz supplies the MMCM. [Generated clock waveforms](evidence/clocks.rpt) have 20 ns periods with rising edges 10 ns apart. Shadow samples at +10 ns, main commits at +20 ns and registered readout captures the pair at +30 ns. PS and IP constraints apply. There is no additional board XDC.

## Reproduce from a fresh checkout

Use a short writable path on Windows. Run from `implementations/V4.1`. Python 3.13 and Icarus Verilog with `iverilog` and `vvp` on PATH are sufficient for the offline checks.

```sh
python test_offline.py
```

Expected results are 833 operations, 3,332 four-lane checks in total, 13,328 register reads and 10,002 matching driver response words. The tests use temporary files and never program hardware.

For a fresh build, install Vivado 2026.1 with Zynq-7000 support. Run the following from a Vivado command prompt.

```sh
python board_setup.py
vivado -mode gui -source gui.tcl
```

[Board setup](board_setup.py) downloads the [pinned PYNQ-Z2 XML inputs](https://github.com/xupsh/pynq-supported-board-file/tree/e02d6a3866b5465218f777168cdc51344ac94e07/pynq-z2/A.0), applies [PYNQ v3.0.1 DDR trace values](https://github.com/Xilinx/PYNQ/blob/v3.0.1/boards/Pynq-Z2/base/base.tcl), allows GP0 frequency propagation and verifies all three resulting hashes. It does not modify the Vivado installation.

For batch use, run `vivado -mode batch -source all.tcl` in a fresh directory after board setup. Choose one build flow per directory. Both use hierarchy preservation and `MAX_DSP 0`. [Export](export.tcl) checks timing, phase, DSPs and sharing before writing into `release/`. Look for `BITSTREAM_READY` and check the reports. Direct Tcl export can leave the project status at implementation complete. In the GUI, Generate Bitstream also creates `design/control.runs/impl_1/pynq_mac.bit`. Keep the exported `.bit`, `.hwh` and driver together when deploying. Build outputs stay separate from the archived overlay.

## Routed evidence

| Scope | Slice LUTs | FFs | DSPs |
| --- | ---: | ---: | ---: |
| Four shared arithmetic instances alone | 372 | 0 | 0 |
| Four complete MAC lanes, including arithmetic | 392 | 204 | 0 |
| MAC lanes plus controller and capture registers | 473 | 663 | 0 |
| Complete PS–PL design | 935 | 1,517 | 0 |

These are nested scopes from [hierarchical utilization](evidence/hierarchy.rpt). The [complete design](evidence/utilization.rpt) uses 90 CARRY4s, one PS7 and one MMCM. [All 96 pairs](evidence/shared.csv) have identical routed nets at the two D pins. The export script walks each of the 24 bits of each lane and checks both register inputs.

| Check | Result | Evidence |
| --- | --- | --- |
| Setup WNS / TNS | +0.736 / 0.000 ns | [Main operand to lane 3 shadow bit 23](evidence/main_shadow_max.rpt) |
| Hold WHS / THS | +0.053 / 0.000 ns | [AXI GPIO read data to converter FIFO](evidence/main_min.rpt) |
| Registered flags, worst setup | +4.825 ns | [Readout](evidence/held_flags_reg_max.rpt) |
| Routing | 2,565 of 2,565 routed | [Route status](evidence/route.rpt) |
| Bitstream | 0 DRC errors, write succeeded | [DRC](evidence/bitstream_drc.rpt) and [write log excerpt](evidence/bitgen.txt) |

Track the 53 ps hold margin on every new route. The limiting path is inside AXI readback. Review both the global minimum and the MAC clock crossings on each build. [Timing summary](evidence/timing_summary.rpt) contains the summary portion of the routed report. [Clock interaction](evidence/interaction.rpt) covers both derived clocks. Host and working directory were removed from report headers. Full reports are regenerated by the export script.

## Separate timing probe

[probe/](probe/) preserves the earlier standalone probe and its [bench-only XDC](probe/control.xdc). Its **125 MHz reference** is multiplied by 8 and divided by 20 for **50 MHz MAC clocks**. Do not use that XDC on the PS–PL design. Neither result establishes operation of this board design at 125 MHz. For a separate four-lane probe route, run `vivado -mode batch -source probe/build.tcl -tclargs 4 180`. The probe uses the same RTL and does not generate a board bitstream.

Keep later sweep results separate from the fixed control. Record the build ID, actual clock period and achieved phase, transaction and lane, expected and observed main data, shadow data, XOR, registered validity and mismatch flag. Check main correctness and readout timing before interpreting a disagreement.
