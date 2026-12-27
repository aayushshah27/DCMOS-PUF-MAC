# Draft Paper Contribution: MAC Architecture and FPGA Implementation

> **Editorial status:** Draft for team integration. The verification section links to the historical simulation log excerpts and full Jan32 controller replay. Physical PUF measurements remain pending.

## 3. MAC Architecture and Shared-Datapath Implementation

### 3.1 Multiply-Accumulate Architecture

The proposed architecture integrates a multiply-accumulate (MAC) datapath with a phase-controlled timing-observation mechanism. Each MAC instance accepts two signed 8-bit operands and maintains a signed 24-bit accumulator. The multiplication produces a signed 16-bit product, which is sign-extended to 24 bits before accumulation.

For transaction index \(n\), the arithmetic operation is

\[
P[n] = A[n]B[n],
\]

and the accumulator update is

\[
ACC[n+1] =
\begin{cases}
0, & \text{reset},\\
ACC[n] + \operatorname{SignExt}_{24}(P[n]), & \text{enable},\\
ACC[n], & \text{otherwise}.
\end{cases}
\]

The accumulator is implemented using 24-bit two's-complement arithmetic. Values outside the representable signed range therefore wrap modulo \(2^{24}\), consistent with the register width.

### 3.2 Shared Arithmetic Datapath

The main and shadow register banks use a shared arithmetic result. The next-accumulator value is computed once and distributed to the corresponding main and shadow register inputs, rather than duplicating the multiplier-accumulator arithmetic in two independent datapaths.

The main register bank is clocked by the main clock and remains the authoritative functional output. The shadow register bank samples the shared arithmetic result using the phase-adjustable shadow clock. The shadow observation is used for timing comparison and does not feed back into the main accumulator's arithmetic state.

For a valid paired observation, the comparison vector is

\[
E = ACC_{\mathrm{main}} \oplus ACC_{\mathrm{shadow}}.
\]

A non-zero vector indicates a disagreement between the sampled register values. It is an observation signal; it does not replace the main arithmetic result. Capture validity and transaction alignment must be checked before interpreting a disagreement.

### 3.3 Dynamic Shadow-Clock Phase Control

The integrated design uses an MMCME2_ADV primitive to generate 50 MHz main and shadow clocks. The initial nominal phase separation is 180 degrees. Dynamic fine phase shifting is enabled on the shadow output while the main clock remains at its configured phase.

For the configured nominal 1 GHz VCO, the 7-series MMCM fine phase increment is calculated as

\[
\Delta t = \frac{1}{56 f_{\mathrm{VCO}}}
= \frac{1}{56\times 10^9}
\approx 17.857\ \mathrm{ps}.
\]

The Jan32 schedule has 70 distinct nominal settings and a final return control. Each of 69 downward intervals spans two nominal 17.857 ps steps, so the downward measurement spacing is 35.714 ps. The controller issues 138 decrements to reach -138 and 138 increments to return to zero, for 276 phase commands per sweep.

The acquisition software records requested and acknowledged MMCM step positions. The derived phase and offset columns represent nominal settings calculated from those acknowledgements; they are not independent measurements of the physical clock edge, skew, or phase accuracy.

### 3.4 Fixed-Operand Acquisition Transaction

The frozen experiment uses signed operands \(A=B=127\). Each acquisition transaction resets the MAC state, performs 520 enabled operations, applies the documented gap, and performs the final enabled operation. The expected accumulator before the final operation is

\[
520\times127\times127 = 8,387,080 = \texttt{0x7FFA08}.
\]

The final 24-bit result is

\[
521\times127\times127 = 8,403,209 = \texttt{0x803909}.
\]

Interpreted as a signed 24-bit two's-complement value, `0x803909` is -8,374,007. This test crosses the positive signed 24-bit limit and checks the specified wraparound behavior. The main result is checked independently of the shadow observation.

### 3.5 FPGA Implementation

The integrated 32-MAC design targets the Xilinx PYNQ-Z2 board, using the XC7Z020-1CLG400 FPGA. The Jan32 implementation integrates the MAC array, dynamic MMCM phase control, AXI communication and the processing-system/programming-logic acquisition interface.

| Implementation metric | Reported result |
|---|---:|
| MAC instances | 32 |
| Slice LUTs | 5,318 |
| Slice registers | 5,546 |
| CARRY4 | 602 |
| DSP48 | 0 |
| Shared main/shadow D-net pairs | 768/768 |
| WNS at initial phase | +0.184 ns |
| WHS at initial phase | +0.025 ns |
| TNS / THS | 0 / 0 |
| Routable nets fixed and fully routed | 9,909/9,909 |

The reported zero DSP48 utilization indicates that the implementation does not use dedicated DSP48 blocks for the MAC datapath. The shared-net evidence reports all 768 expected main/shadow D-net pairs as shared, consistent with 32 instances and 24 accumulator bits per instance.

The reported worst setup and hold slacks apply to the initial static 180-degree clock configuration. The worst reported hold slack is +0.025 ns, with the reported path from a shadow accumulator register to an early-capture register. This is positive but narrow. Dynamic phase-shift behavior and physical board operation require separate validation; the initial static timing report must not be presented as proof of timing closure at every sweep setting.

### 3.6 Verification and Evidence Classification

The design has been evaluated using RTL-level verification, software-stub acquisition rehearsals, and Vivado implementation reports. These evidence classes establish different properties and should be reported separately.

- **RTL and simulation evidence** supports functional behavior under the tested stimulus and models.
- **Vivado implementation evidence** supports resource utilization, netlist connectivity, routing status and static timing at the specified initial clock configuration.
- **Software-stub evidence** supports the acquisition command sequence, file generation, data schema and validation path. The five archived stub datasets contain 227,200 rows in total, with zero disagreements because the stub returns matching main and shadow values by construction.
- **Physical board evidence** is required to characterize actual device-dependent timing observations, repeatability and between-board differences.

The [Jan32 functional RTL replay](verification/rtl_result.txt) exercised 94,070 GPIO transactions and 1,420 captures across 32 lanes. All [276 phase commands](verification/rtl_steps.csv) received modeled acknowledgements. The testbench supplied the MMCM handshake and lock signal. Physical clock behavior remains unverified.

The [historical V4.1 breakdown](verification/E12-checks.csv) and [log excerpts](verification/E12-log-excerpts.txt) document 39,236 lane-transaction comparisons across 20 earlier simulations. The main accumulator had zero errors. The simulations also recorded 1,753 main/shadow disagreements and 20,137 raw flag errors, with zero registered readout errors. The historical total excludes the Jan32 replay.

### 3.7 Experimental Limitations

The initial physical experiment is restricted to 32 MAC instances per board, fixed signed operands of 127 x 127, a nominal phase sweep, and repeated captures. The same placement-locked bitstream is intended for use across five PYNQ-Z2 devices to avoid introducing separate implementation builds as a confounding variable.

The 32 lanes on a board are within-device observations. They do not constitute 32 independent devices. Likewise, repeated captures are repeated observations, not additional independent devices. Statistical analysis must therefore distinguish within-board lane variation, repeated-measurement reliability, and between-board variation across the five physical devices.

Placement and routing can affect path delay and must be treated as implementation-related factors. The present implementation and stub evidence do not establish manufacturing-dependent entropy, uniqueness, or reliability. Those claims require validated physical data and a clearly specified response-generation and statistical-analysis procedure.

## Claims checklist before paper submission

- [x] Attach the [detailed sources for the 39,236 lane checks](verification/README.md#e12-historical-evidence-for-the-paper).
- [ ] Cite the exact Vivado reports for utilization, shared nets, setup and hold timing, and route-lock evidence.
- [ ] Keep the 227,200 stub rows explicitly labelled as simulated/software-stub data.
- [ ] Add physical board results only after successful hardware runs and CSV validation.
- [ ] Describe nominal phase resolution separately from measurement-grid spacing and measured physical offset.
- [ ] Treat five boards as five devices; lanes and repeats are nested observations.
- [ ] Do not claim PUF entropy, uniqueness, or reliability without supporting physical measurements and analysis.
