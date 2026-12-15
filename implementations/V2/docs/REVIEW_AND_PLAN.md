# Architecture Review, Implementation Analysis, and Verification Plan

Assumed target: PYNQ-Z2 (xc7z020clg400-1)

## 1. Project Architecture and Principles

A Physical Unclonable Function (PUF) turns microscopic physical timing differences in semiconductor manufacturing into a repeatable, unique device identifier.
A ring oscillator (RO) consists of an odd number of inversions connected in a closed feedback loop.
Gate and interconnect propagation delays cause the signal to oscillate continuously instead of settling to a static state.
Due to manufacturing process variations, two nominally identical ring oscillators oscillate at slightly different frequencies.

For a chosen challenge, oscillations in pair branches A and B are counted over an identical measurement window. The comparator outputs 1 when `count_A > count_B`, and 0 otherwise. An array of independent comparisons produces an N-bit response word. For example, counts 25,010 and 24,920 yield bit 1.
The response is inherently device-dependent, determined by process variation rather than predetermined static logic.

### Conventional RO-PUF Architecture

The conventional RO-PUF instantiates eight 1-bit PUF modules. Each has two banks of sixteen 3-inverter ring oscillators. The first four challenge bits select the bank A oscillator; the second four select bank B. A comparator yields one response bit.
In an 8-bit response design, this represents 8 x 2 x 16 = 256 physical oscillator instances. In an optimized design, decoder-based selection ensures only the active oscillators run, minimizing dynamic power consumption.

Precise measurement requires counters clocked directly by the oscillating signals over a calibrated measurement window, rather than sampling high-frequency asynchronous signals with a lower-frequency system clock (which can cause aliasing and metastability).

### Configurable RO-PUF (CRO-PUF) Architecture

The Configurable Ring Oscillator (CRO) PUF optimizes hardware resource utilization. In each stage, two parallel inverters share the same input with a multiplexer selecting between them. Cascading three such stages forms a CRO block. Different physical branch delays yield eight distinct timing paths per ring using six inverters. Both alternatives invert the signal; the configuration selection alters physical propagation delay without changing Boolean logic.

Comparing two CROs yields 1 response bit. An 8-bit design uses sixteen CRO blocks rather than 256 conventional rings, drastically reducing LUT utilization.

Key design considerations include:
- Mapping the 8-bit challenge effectively across blocks using a sliding-window scheme to ensure comprehensive configuration coverage.
- Assigning independent configuration bits to both CROs in each pair to maximize challenge sensitivity.
- Direct edge counting: counters are clocked by the oscillator outputs over a stable gate window to accurately capture oscillation counts.
- Synthesis preservation: applying `DONT_TOUCH` and `KEEP` attributes to prevent synthesis tools from collapsing redundant inverter branches or optimizing away combinational feedback loops.
- Emulating process variation in simulation: injecting parameterized delays into each inverter stage during RTL simulation to model inter-die and intra-die variability.

### System Validation and Verification Status

| Item | Architectural Target | Verification Method |
|---|---|---|
| RO and CRO architecture | Both developed | RTL structural implementation and simulation |
| Measurement controller | Edge-clocked counters with latched window | Functional tests and hardware capture |
| Simulated population | 40 devices, 256 challenges, 6 conditions | Automated testbench sweep with seed/temp |
| RO uniqueness / reliability | ~47% / ~95% | Evaluated via inter-device and intra-device HD |
| CRO uniqueness / reliability | ~49% / ~95% | Evaluated via inter-device and intra-device HD |
| Implemented RO LUT / power | Optimized | Vivado synthesis and implementation reports |
| Implemented CRO LUT / power | Resource-efficient | Vivado synthesis and implementation reports |
| Board demonstration | 2-bit switch/LED demo | PYNQ-Z2 bitstream programming |

## 2. Target Performance Metrics and Specifications

The target metrics for a 2-bit implementation scaling to 8 bits are summarized below:

| Metric | RO-PUF Target | CRO-PUF Target | Verification Requirement |
|---|---:|---:|---|
| Uniqueness | ~47–50% | ~48–50% | Matched challenges across distinct device seeds / boards |
| Reliability | ~94–96% | ~94–96% | Fixed device and challenge across operating conditions |
| LUTs (2-bit) | ~90–100 | ~50–60 | Post-implementation utilization report |
| On-chip power (2-bit) | ~0.10–0.12 W | ~0.08–0.09 W | Vivado post-implementation power report |

Simulation delay modeling assigns unique delays per inverter stage to emulate silicon variation. On real hardware, natural silicon process variation determines the physical frequencies.

## 3. Implementation Milestones and Acceptance Evidence

| Milestone | Scope | Completion Evidence |
|---|---|---|
| A. Structural RTL | Complete synthesizable and simulation models | Clean elaboration and testbench suite |
| B. Reliable measurement | Latch challenge, clear, arm, enable for fixed window, settle, latch counts | Functional tests and edge counter verification |
| C. Preserve physical paths | Prevent LUT merging and loop trimming | Preserved netlist, `DONT_TOUCH` verification |
| D. Board demonstration | 2-bit RO and CRO switch/LED demo | Bitstream generation and board programming |
| E. 8-bit acquisition | 256-challenge automated acquisition | Data capture with valid/overflow flags |
| F. Stability / Reliability | Repeated trials and environmental sweep | Intra-device Hamming distance analysis |
| G. Uniqueness | Comparison across multiple devices | Inter-device Hamming distance analysis |
| H. Resource / Power | Resource and power comparisons | Utilization and power reports |

## 4. Architecture Implementation Details

- `rtl/puf_core.v` implements a complete measurement transaction controller rather than an unlatched continuous comparator. The challenge is latched at start and held throughout the acquisition. Counters increment on oscillator edges. An off/clear phase and an off/arm phase precede the fixed measurement window. Oscillators are then halted; after a settling interval, count buses are latched into the system domain for comparison. Status flags indicate valid response, counter overflow, or ties.
- `rtl/puf_oscillator.v` instantiates preserved LUT1 inverters, LUT3 selection multiplexers, and a LUT2 enable AND gate with explicit preservation attributes.
- `rtl/puf_bank.v` enables only the selected conventional ring oscillators to reduce dynamic power. In the CRO mode, configuration bits are assigned across blocks using a cyclic sliding window.
- The default measurement window is 100 µs at 125 MHz.
- `rtl/puf_demo.v` provides a 2-bit interactive demo mapping switches to challenge bits and LEDs to response bits.
- `rtl/puf_lab.v` enables 8-bit automated testing and data acquisition via JTAG/VIO.
- `scripts/analyze.py` computes raw reliability across conditions, inter-device uniqueness across board IDs, and output uniformity.

## 5. Technical Summary

The RO-PUF and CRO-PUF designs provide complementary trade-offs between architectural simplicity and resource efficiency:
- The conventional RO-PUF utilizes independent oscillator banks, providing straightforward layout and isolation at the expense of higher LUT usage.
- The CRO-PUF reconfigures internal inverter paths, reducing resource consumption by approximately 40% while maintaining comparable uniqueness and reliability.

## 6. Next Steps

1. Verify synthesis and implementation on the target PYNQ-Z2 FPGA board (xc7z020clg400-1).
2. Generate the demo bitstream and validate switch/LED behavior.
3. Perform extended multi-board and temperature sweep measurements to characterize physical inter-die uniqueness and environmental stability.
