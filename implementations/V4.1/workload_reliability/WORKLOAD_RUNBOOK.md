# MAC-PUF V4.1 Workload-Reliability Board Runbook (PYNQ-Z2)

This runbook covers hardware execution of the **MAC-PUF V4.1 Workload-Reliability & Duty-Cycle Track** once a **TUL PYNQ-Z2 (`xc7z020clg400-1`)** board is available.

> **Important:** Always keep the frozen hardware artifacts (`mac_v41.bit`, `mac_v41.hwh`, `mac_v41.py`) unchanged across every capture so cross-condition and cross-board comparisons remain valid. Never mix `MOCK_ONLY` dry-run files with hardware CSVs.

---

## 1. Files to Copy to the PYNQ-Z2

Create a clean directory on the PYNQ-Z2 (for example `/home/xilinx/v41_workload/`) and copy these exact files into it:

1. From `implementations/V4.1/release/` (or `overlay/mac_v41.zip` for cross-board frozen baseline):
   - `mac_v41.bit`
   - `mac_v41.hwh`
2. From `implementations/V4.1/`:
   - `mac_v41.py`
3. From `implementations/V4.1/workload_reliability/`:
   - `run_workload_v41.py`

Verify that `mac_v41.bit`, `mac_v41.hwh`, `mac_v41.py`, and `run_workload_v41.py` sit together in `/home/xilinx/v41_workload/`, and stop any other running PL workloads before programming.

---

## 2. Step-by-Step Board Commands (Run on PYNQ-Z2)

Open a terminal on the PYNQ-Z2 (SSH or Jupyter terminal) inside `/home/xilinx/v41_workload/`:

### A. Smoke Test (2 Trials, Duty-Cycle Sweep)
Verify AXI GPIO communication, XADC temperature readout, and CSV generation first:

```bash
sudo -E python3 run_workload_v41.py \
  --mode duty-cycle \
  --duty-cycles 0,50,100 \
  --pwm-period 4.0 \
  --soak-sec 5 \
  --cooldown-sec 3 \
  --trials 2 \
  --num-ops 256 \
  --board-id Z2-01 \
  --output-dir ./hw_smoke_Z2-01
```

### B. Full Idle vs. Sustained Compute-Load Capture
Capture the cool idle baseline (`0%`) and sustained multi-core ARM compute-load (`100%`) datasets:

```bash
sudo -E python3 run_workload_v41.py \
  --mode idle \
  --soak-sec 10 \
  --trials 20 \
  --num-ops 256 \
  --board-id Z2-01 \
  --output-dir ./hw_run_Z2-01

sudo -E python3 run_workload_v41.py \
  --mode sustained \
  --soak-sec 60 \
  --trials 20 \
  --num-ops 256 \
  --board-id Z2-01 \
  --output-dir ./hw_run_Z2-01
```

### C. Full Duty-Cycle Sweep (`0%, 25%, 50%, 75%, 100%`)
Let the board cool back to ambient first, then run the full 5-step sweep in a dedicated output folder:

```bash
sudo -E python3 run_workload_v41.py \
  --mode duty-cycle \
  --duty-cycles 0,25,50,75,100 \
  --pwm-period 10.0 \
  --soak-sec 30 \
  --cooldown-sec 15 \
  --trials 20 \
  --num-ops 256 \
  --board-id Z2-01 \
  --output-dir ./hw_sweep_Z2-01
```

*(Note: `run_workload_v41.py` automatically computes and logs the SHA-256 of `mac_v41.bit`, preserves all failing/invalid rows, and reads Zynq-7020 XADC die temperature from `/sys/bus/iio/devices/iio:device*/in_temp0_raw` when available.)*

---

## 3. Generate Summary & Reliability Plots (On PC or PYNQ-Z2)

Copy the raw hardware output folder (e.g., `hw_sweep_Z2-01/`) back to your PC under `implementations/V4.1/workload_reliability/` and run:

```bash
python plot_reliability_v41.py --input-dir ./hw_sweep_Z2-01
```

This generates:
- `reliability_summary.json` and `reliability_summary.csv` (arithmetic integrity, `compare_valid` coverage, shadow mismatch rates, per-lane & pairwise intra-device reliability, and die temperatures)
- `01_idle_vs_sustained.png`
- `02_duty_cycle_reliability.png`
- `03_bit_position_errors.png`
- `04_temp_vs_reliability.png` (generated automatically whenever XADC `temp_c` readings are present)
