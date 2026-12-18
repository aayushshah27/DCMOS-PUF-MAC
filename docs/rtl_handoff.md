

# DCMOS-PUF-MAC: RTL Implementation and Handoff



## 1. Purpose



This document describes the current RTL implementation of the DCMOS-PUF-MAC project and provides the information required for FPGA integration and physical validation.



The design combines an 8-bit signed MAC datapath with shadow sampling and comparison logic. Multiple MAC instances can operate in parallel.



The intended research direction is to investigate whether timing-margin measurements from functional MAC computation can provide device-dependent characteristics.



**Current status:** Behavioral RTL implementation and simulation verification completed up to 100 MAC instances. Physical PUF characterization remains pending.



---



## 2. RTL Architecture



### Main modules



| File | Description |

|---|---|

| `rtl/mac_unit.v` | Standalone signed MAC unit |

| `rtl/shadow_sampler.v` | Parameterized main/shadow sampling and XOR comparison |

| `rtl/v2/mac_puf_top_v2.v` | V2 MAC-PUF behavioral top module |

| `rtl/v2/mac_puf_array_v2.v` | Parameterized parallel MAC-PUF array |



### V2 architecture



The V2 top contains:



1. Signed 8-bit input operands.

2. Signed multiplication producing a 16-bit product.

3. Sign extension to the accumulator width.

4. Accumulation using a 24-bit signed state.

5. Main-clock sampling.

6. Shadow-clock sampling.

7. XOR comparison of main and shadow outputs.

8. Error reduction flag.



The array wrapper instantiates multiple independent V2 MAC-PUF blocks.



---



## 3. MAC Datapath Specification



| Parameter | Value |

|---|---|

| Operand A | Signed 8-bit |

| Operand B | Signed 8-bit |

| Product | Signed 16-bit |

| Accumulator | Signed 24-bit |

| Reset | Asynchronous, active-high |

| Enable | Active-high |

| Output | Registered accumulator |

| Overflow | Wraparound at 24 bits |



The arithmetic operation is:



`ACC_next = ACC_current + (A x B)`



When enable is low, the accumulator retains its previous value.



The 24-bit accumulator wraps on overflow. Saturation is not implemented.



---



## 4. V2 Top Module Interface



File: `rtl/v2/mac_puf_top_v2.v`



| Port | Direction | Width | Description |

|---|---|---:|---|

| `clk` | Input | 1 | Main sampling clock |

| `shadow_clk` | Input | 1 | Phase-shifted shadow clock |

| `rst` | Input | 1 | Asynchronous active-high reset |

| `en` | Input | 1 | MAC enable |

| `a` | Input | 8 | Signed operand A |

| `b` | Input | 8 | Signed operand B |

| `acc` | Output | 24 | Main accumulator output |

| `shadow_acc` | Output | 24 | Shadow accumulator output |

| `error_vector` | Output | 24 | Bitwise XOR comparison |

| `error_flag` | Output | 1 | Reduction OR of error vector |



### Comparison logic



`error_vector = acc XOR shadow_acc`



`error_flag = OR(error_vector)`



The flag indicates whether at least one bit differs between the two sampled registers.



---



## 5. V2 Sampling Protocol



The current behavioral testbench uses:



- Main clock period: 8 ns.

- Main clock frequency: 125 MHz.

- Shadow clock phase offset: 1 ns.

- Shadow rising edge occurs 1 ns after the corresponding main rising edge.



The intended sequence is:



1. Inputs and enable are applied before the main sampling edge.

2. The main register captures the next MAC result.

3. The shadow register captures the corresponding result at the delayed edge.

4. The shadow-side accumulator state is updated at the shadow edge.

5. Inputs must remain stable through the shadow sampling edge.

6. The next input transaction is applied after the shadow edge.



The V2 implementation uses `acc_state` to prevent the combinational feedback from recalculating the next accumulation using an already-updated main accumulator.



**Important:** The behavioral model does not represent a complete physical Razor implementation. It does not model setup/hold violations, metastability, clock-tree skew, or actual silicon propagation delays.



The XOR flag can also show a transient difference between the main and shadow updates. A transient pulse in this model must not be interpreted as a measured physical timing violation.



---



## 6. Array Implementation



File: `rtl/v2/mac_puf_array_v2.v`



The array is parameterized using:



- `NUM_MACS`: Number of parallel MAC instances.

- `WIDTH`: Accumulator width.



Each instance has independent:



- Enable.

- Operand A.

- Operand B.

- Accumulator output.

- Shadow accumulator output.

- Error vector.

- Error flag.



The current array testbench coverage includes:



| Array size | Verification |

|---:|---|

| 4 | Passed |

| 8 | Passed |

| 16 | Passed |

| 32 | Passed |

| 64 | Passed |

| 80 | Passed |

| 100 | Passed |



The 100-instance implementation uses 100 independent 8-bit MAC datapaths with 24-bit accumulators.



---



## 7. Simulation and Verification



### Toolchain



- Icarus Verilog 12.0

- GTKWave 3.3.100

- PowerShell



### Consolidated regression



Run from the repository root:



```powershell

powershell -ExecutionPolicy Bypass -File scripts\\run_rtl_regression.ps1

```



The regression script independently compiles and runs ten testbenches.



### Regression results



| Test | Result |

|---|---|

| MAC unit functional test | PASS |

| Shadow sampler test | PASS |

| V2 MAC-PUF functional test | PASS |

| V2 MAC-PUF stress test | PASS |

| 8-instance array test | PASS |

| 16-instance array test | PASS |

| 32-instance array test | PASS |

| 64-instance array test | PASS |

| 80-instance array test | PASS |

| 100-instance array test | PASS |



**Overall result: 10 passed, 0 failed.**



### Additional verification coverage



- Signed positive and negative multiplication.

- Enable behavior.

- Asynchronous reset.

- Reset recovery.

- Accumulator overflow and wraparound.

- Randomized MAC operations.

- Independent array instance operation.

- Selective enable masks.

- Main and shadow output comparison.



The 100-instance test performs 527 cycles and 158,103 checks, with zero reported errors.



These results establish behavioral simulation correctness for the tested conditions. They do not establish physical timing closure or PUF performance.



---



## 8. Vivado Integration Checklist



The following work is required before making physical implementation claims.



### Synthesis



- [ ] Integrate the V2 top and array wrapper.

- [ ] Confirm intended MAC arithmetic maps to LUT and CARRY4 resources.

- [ ] Check that DSP48 inference is avoided if fabric-based timing observation is required.

- [ ] Confirm all expected MAC instances survive synthesis.

- [ ] Check for unintended logic optimization or resource sharing.



### Clocking



- [ ] Define and verify the main and shadow clock relationship.

- [ ] Review MMCM phase-shift implementation.

- [ ] Confirm generated-clock constraints.

- [ ] Inspect clock uncertainty and clock skew.

- [ ] Verify the actual phase-step resolution.



### Physical implementation



- [ ] Place and route the array.

- [ ] Review critical paths and timing reports.

- [ ] Apply placement constraints where appropriate.

- [ ] Compare placement repeatability across builds.

- [ ] Check resource utilization and routing congestion.



### Measurement



- [ ] Implement the phase-sweep capture mechanism.

- [ ] Capture main/shadow disagreement data.

- [ ] Record operand patterns and operating conditions.

- [ ] Export raw measurements to CSV.

- [ ] Repeat measurements for reliability analysis.



---



## 9. Known Limitations



1. Behavioral simulation does not reproduce transistor-level timing.

2. The current V2 model does not simulate metastability.

3. The shadow sampling protocol requires physical clocking review.

4. The XOR output is a comparison signal, not yet a validated entropy source.

5. Operand-dependent path sensitization may influence observed timing measurements.

6. Device uniqueness and reliability have not yet been established.

7. The 100-instance simulation does not imply 100 independent physical devices.



Physical implementation and measurement results must be reported separately from RTL simulation results.



---



## 10. Handoff Files



### Primary RTL



- `rtl/v2/mac_puf_top_v2.v`

- `rtl/v2/mac_puf_array_v2.v`



### Verification



- `simulation/v2/mac_puf_top_v2_tb.v`

- `simulation/v2/mac_puf_top_v2_stress_tb.v`

- `simulation/v2/mac_puf_array_v2_tb.v`

- `simulation/v2/mac_puf_array_v2_16inst_tb.v`

- `simulation/v2/mac_puf_array_v2_32inst_tb.v`

- `simulation/v2/mac_puf_array_v2_64inst_tb.v`

- `simulation/v2/mac_puf_array_v2_80inst_tb.v`

- `simulation/v2/mac_puf_array_v2_100inst_tb.v`

- `scripts/run_rtl_regression.ps1`



### Repository



`https://github.com/aayushshah27/DCMOS-PUF-MAC`



Latest verified regression-suite commit:



`83dee5c Add consolidated RTL regression suite`



---



## 11. Current Status



**RTL development:** Complete for the current behavioral prototype.



**Functional verification:** Ten consolidated regression tests passed.



**Array scale:** Verified through 100 MAC instances in simulation.



**Physical FPGA validation:** Pending Vivado integration and hardware measurements.



**PUF characterization:** Pending measurement collection and statistical analysis.







