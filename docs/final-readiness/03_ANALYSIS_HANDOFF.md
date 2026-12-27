# Analysis Handoff for Het: Jan32 Acquisition Data

## 1. Frozen acquisition design

| Field | Value |
|---|---:|
| Physical target | Five PYNQ-Z2 boards |
| MAC lanes per board | 32 |
| Nominal phase positions | 71 (70 distinct settings plus return control) |
| Repeats per position | 20 |
| Rows per complete board run | 45,440 |
| Expected total across five complete board runs | 227,200 |
| Fixed operands | signed A=127, B=127 |
| Clock frequency | 50 MHz |
| Nominal single MMCM phase step | 17.857 ps |
| Nominal interval between adjacent measured settings | 2 steps = 35.714 ps |

The frozen schedule `0, -2, -4, ..., -138, 0` has 69 downward measurement intervals. Each uses two single-step commands. The 138 decrements and 138 return increments require [276 phase commands](verification/rtl_steps.csv). The CSV still contains 71 positions, including the final control. Use `phase_index` to distinguish the two zero positions. No intermediate return samples are collected.

## 2. Source separation

The CSV contains `source` values. The archived five-board rehearsal data must have `source=stub` and IDs beginning with `SIM_`. Physical acquisition must have `source=hardware` and the real board IDs `Z2-01` through `Z2-05`.

Never combine stub and hardware rows in the same analysis population. The stub's zero disagreement behavior is expected and is not a measured physical response.

## 3. CSV columns

The Jan32 `capture.csv` header is:

```text
board_id,bitstream_sha256,phase_deg,frequency_mhz,index,reset_before,lane,a,b,enable,expected_hex,main_hex,shadow_hex,xor_hex,valid,flag,pass,source,build_hash,instance_id,repeat,phase_index,requested_steps,acknowledged_steps,nominal_offset_ps,prior_hex,main_ok,readout_valid,error_vector_hex,phase_basis
```

| Column | Interpretation |
|---|---|
| `board_id` | Stable physical or simulated board ID. |
| `bitstream_sha256` | Frozen bitstream identity. |
| `phase_deg` | Nominal phase derived from acknowledged MMCM position. |
| `frequency_mhz` | Configured clock frequency (50 MHz). |
| `index` | Capture index within the run. |
| `reset_before` | Indicates reset was applied for the transaction. |
| `lane` / `instance_id` | MAC lane within that board, 0–31. |
| `a`, `b`, `enable` | Operand and enable values. |
| `expected_hex` | Expected 24-bit main accumulator result. |
| `main_hex` | Captured main accumulator value. |
| `shadow_hex` | Captured shadow/early observation word. |
| `xor_hex` | XOR of main and shadow words. |
| `valid` | Paired capture validity returned by the interface. |
| `flag` | 1 when XOR is non-zero. |
| `pass` | Original all-equal convention; a valid stress-phase disagreement can have pass=0. Do not filter those observations out. |
| `source` | `stub` or `hardware`; must be kept separate. |
| `build_hash` | Frozen build/bitstream identity. |
| `repeat` | Repetition index within a phase setting. |
| `phase_index` | Position in the acquisition schedule; distinguishes initial and return controls. |
| `requested_steps` | Requested nominal MMCM position. |
| `acknowledged_steps` | Acknowledged nominal MMCM position. |
| `nominal_offset_ps` | Calculated nominal offset, not a physical edge measurement. |
| `prior_hex` | Expected accumulator before final product. |
| `main_ok` | Main result equals expected result. |
| `readout_valid` | Held paired data is valid. |
| `error_vector_hex` | Same comparison vector as XOR, retained explicitly. |
| `phase_basis` | Phase provenance label; current release uses `acknowledged_nominal`. |

## 4. Mandatory ingestion checks

For every physical run:

1. `source` must equal `hardware`.
2. `board_id` must be one of the stable physical IDs and unique in the selected primary five-board set.
3. `bitstream_sha256` and `build_hash` must equal the frozen manifest hash.
4. The run must contain exactly 45,440 rows.
5. There must be 71 phase positions, 20 repeats per position, and 32 lanes per repeat.
6. Each position must have the expected acknowledged step count and phase index.
7. `main_ok=1`, `readout_valid=1`, and the main result must equal `expected_hex` on every retained row.
8. `xor_hex` and `error_vector_hex` must equal `main_hex XOR shadow_hex`.
9. Initial and return control positions must have zero disagreement. A failed control run must be quarantined.
10. Final phase position must return to zero.
11. CSV file hash must match the `complete.json` metadata.
12. Preserve failed runs separately; never silently drop malformed rows or convert them into passing observations.

Use the supplied validator, without editing it, as the first ingestion gate:

```bash
python3 check_csv.py hardware <RUN_DIR_1> <RUN_DIR_2> <RUN_DIR_3> <RUN_DIR_4> <RUN_DIR_5>
```

## 5. Statistical grouping and cautions

The hierarchy is:

- Device/board: 5 physical devices.
- Lane: 32 MAC instances nested within each board.
- Phase: 71 scheduled positions, including the return control.
- Repeat: 20 observations per phase and lane.

Do not describe 160 lanes as 160 independent devices. Do not treat 20 repeated captures as 20 independent devices. Report within-board lane behavior, within-lane repeatability, and between-board differences separately.

Suggested descriptive outputs, subject to a pre-agreed response derivation:

- Per-board and per-lane disagreement count/rate by nominal phase.
- Per-lane transition region or capture-boundary estimate, with uncertainty/resolution stated.
- Repeatability across the 20 repeats at each phase.
- Within-board distribution of lane responses.
- Between-board comparison across the five devices.
- Control-position failure rate and excluded/quarantined run count.

Before deriving a binary fingerprint or calculating uniqueness/reliability/entropy, document the response-generation rule: which phase(s) or threshold are used, how repeated observations are aggregated, how unstable bits are treated, and how the same rule is applied to all boards. Do not choose a threshold after inspecting which one produces the most favorable uniqueness.

Five boards provide preliminary cross-device evidence only. Any entropy estimate must state its sample limitations and conditioning assumptions. No strong population-level security claim should be made from five devices.

## 6. Stub baseline expectations

The five archived software-stub datasets each contain 45,440 rows, 71 positions, 20 repeats and 32 lanes. The total is 227,200 rows. They contain zero disagreements because the ideal GPIO stub returns equal main and shadow values by construction. This is an acquisition/CSV pipeline test, not a timing or PUF experiment.

## 7. Deliverables from analysis

- Validated per-board run inventory and exclusions.
- A machine-readable analysis summary retaining board, lane, phase and repeat hierarchy.
- Figures showing disagreement probability/rate versus nominal phase, with uncertainty or repeat counts.
- Within-board and between-board comparisons.
- Explicit statement of the five-device limitation.
- A short methods note describing response derivation and all preprocessing.
- Separate table for software-stub validation, never pooled with hardware results.
