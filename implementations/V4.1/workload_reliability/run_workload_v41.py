#!/usr/bin/env python3
"""Workload-reliability and duty-cycle capture harness for MAC-PUF V4.1.

Runs on PYNQ-Z2 Linux (driving the frozen V4.1 overlay via mac_v41.py while
stressing the Zynq ARM cores with configurable PWM duty cycles) or offline on
any PC with --mock to validate the capture, logging, and plotting pipeline.
"""
from __future__ import annotations

import argparse
import csv
import datetime as dt
import glob
import hashlib
import json
import math
import multiprocessing as mp
import os
from pathlib import Path
import random
import sys
import threading
import time

SCRIPT_DIR = Path(__file__).resolve().parent
V41_DIR = SCRIPT_DIR.parent
for candidate in (SCRIPT_DIR, V41_DIR):
    if str(candidate) not in sys.path:
        sys.path.insert(0, str(candidate))

import mac_v41  # noqa: E402

CSV_FIELDS = [
    "source",
    "bitstream_sha256",
    "condition",
    "duty_cycle_pct",
    "trial",
    "timestamp_utc",
    "temp_c",
    "op_idx",
    "lane",
    "a",
    "b",
    "expected_acc",
    "acc",
    "shadow_acc",
    "compare_valid",
    "error_vector",
    "error_flag",
    "acc_match",
]


def find_bitstream(explicit_path: Path | None = None) -> Path:
    """Locate mac_v41.bit without modifying any frozen hardware artifacts."""
    candidates = []
    if explicit_path is not None:
        candidates.append(explicit_path)
    candidates.extend([
        V41_DIR / "release" / "mac_v41.bit",
        V41_DIR / "mac_v41.bit",
        SCRIPT_DIR / "mac_v41.bit",
    ])
    for path in candidates:
        if path.is_file():
            return path
    raise FileNotFoundError(
        "Could not locate mac_v41.bit. Checked: "
        + ", ".join(str(p) for p in candidates)
    )


def sha256_file(path: Path) -> str:
    """Compute SHA-256 hex digest of a file."""
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def read_xadc_temp_c() -> float:
    """Read Zynq-7020 XADC die temperature from Linux IIO sysfs, or NaN."""
    for raw_path in sorted(glob.glob("/sys/bus/iio/devices/iio:device*/in_temp0_raw")):
        dev_dir = Path(raw_path).parent
        try:
            raw = float(Path(raw_path).read_text().strip())
            offset_file = dev_dir / "in_temp0_offset"
            scale_file = dev_dir / "in_temp0_scale"
            offset = float(offset_file.read_text().strip()) if offset_file.exists() else -2219.0
            scale = float(scale_file.read_text().strip()) if scale_file.exists() else 123.040771484
            return (raw + offset) * scale / 1000.0
        except (OSError, ValueError):
            continue
    return float("nan")


def generate_challenges(num_ops: int = 256, seed: int = 41) -> list[tuple[bool, int, int, int]]:
    """Return a deterministic sequence of (reset_before, a, b, mask=15) ops."""
    rng = random.Random(seed)
    boundary_pairs = [
        (127, 127),
        (-128, 127),
        (-128, -128),
        (85, 85),
        (-86, 85),
        (127, -1),
        (64, 63),
        (1, 3),
    ]
    ops: list[tuple[bool, int, int, int]] = []
    for idx in range(num_ops):
        if idx < len(boundary_pairs):
            a, b = boundary_pairs[idx]
        else:
            a = rng.randrange(-128, 128)
            b = rng.randrange(-128, 128)
        ops.append((idx == 0, a, b, 0xF))
    return ops


def _cpu_worker(active_ev: mp.Event, stop_ev: mp.Event) -> None:
    """Tight integer/float compute kernel toggled by a PWM duty-cycle event."""
    x = 1.000123
    acc = 0x12345678
    while not stop_ev.is_set():
        if active_ev.is_set():
            for i in range(4096):
                x = math.sqrt(x * 1.000003 + 0.123456)
                if x > 1e6:
                    x = 1.000123
                acc = (acc * 1664525 + 1013904223 + i) & 0xFFFFFFFF
        else:
            active_ev.wait(timeout=0.02)


class DutyCycleStress:
    """Multi-core CPU PWM stress generator with clean start/stop lifecycle."""

    def __init__(self, duty_cycle_pct: float, pwm_period_sec: float, workers: int) -> None:
        self.duty_cycle_pct = float(duty_cycle_pct)
        self.pwm_period_sec = float(pwm_period_sec)
        self.workers = max(1, int(workers))
        self._active_ev = mp.Event()
        self._stop_ev = mp.Event()
        self._procs: list[mp.Process] = []
        self._pwm_thread: threading.Thread | None = None

    def _pwm_loop(self) -> None:
        on_sec = (self.duty_cycle_pct / 100.0) * self.pwm_period_sec
        off_sec = max(0.0, self.pwm_period_sec - on_sec)
        while not self._stop_ev.is_set():
            if on_sec > 0.0:
                self._active_ev.set()
                if self._stop_ev.wait(on_sec):
                    break
            if off_sec > 0.0:
                self._active_ev.clear()
                if self._stop_ev.wait(off_sec):
                    break

    def __enter__(self) -> "DutyCycleStress":
        if self.duty_cycle_pct <= 0.0:
            return self
        for idx in range(self.workers):
            p = mp.Process(
                target=_cpu_worker,
                args=(self._active_ev, self._stop_ev),
                name=f"v41_stress_{idx}",
                daemon=True,
            )
            p.start()
            self._procs.append(p)
        if self.duty_cycle_pct >= 100.0:
            self._active_ev.set()
        else:
            self._pwm_thread = threading.Thread(target=self._pwm_loop, daemon=True)
            self._pwm_thread.start()
        return self

    def __exit__(self, exc_type, exc, tb) -> None:
        self._stop_ev.set()
        self._active_ev.clear()
        if self._pwm_thread is not None:
            self._pwm_thread.join(timeout=2.0)
        for p in self._procs:
            p.join(timeout=2.0)
            if p.is_alive():
                p.terminate()
                p.join(timeout=1.0)


class MockV41IO:
    """Offline V4.1 AXI-GPIO register stub plugged into mac_v41.Mac.

    Preserves 100% exact 24-bit main accumulator arithmetic while injecting
    workload-dependent upper carry-chain shadow mismatches for dry-run testing.
    """

    LANE_SENSITIVITY = (0.85, 1.00, 1.25, 1.45)

    def __init__(self, duty_cycle_pct: float, trial: int, seed: int = 2026) -> None:
        self.duty_cycle_pct = float(duty_cycle_pct)
        self.trial = int(trial)
        self.rng = random.Random((seed * 1000) + int(round(duty_cycle_pct * 10)) + trial)
        self.acc = [0] * 4
        self.shadow = [0] * 4
        self.diff = [0] * 4
        self.seq = 0
        self.valid = 0
        self.last_cmd = 0
        self.op_count = 0

    def _inject_shadow_error(self, lane: int, a: int, b: int) -> int:
        if self.duty_cycle_pct <= 0.0:
            base_prob = 0.002
        else:
            base_prob = 0.015 + 0.22 * ((self.duty_cycle_pct / 100.0) ** 1.35)
        carry_weight = 0.5 + 0.5 * (abs(a * b) / (128.0 * 128.0))
        prob = min(0.75, base_prob * self.LANE_SENSITIVITY[lane] * carry_weight)
        if self.rng.random() >= prob:
            return 0
        # Bias timing faults toward upper carry-chain bits (bits 14..23).
        bit = self.rng.choices(
            population=list(range(24)),
            weights=[1] * 8 + [3] * 6 + [9] * 10,
            k=1,
        )[0]
        err = 1 << bit
        if bit >= 16 and self.rng.random() < 0.35:
            err |= 1 << (bit - 1)
        return err

    def write(self, offset: int, word: int) -> None:
        assert offset == 0
        self.last_cmd = int(word)
        seq = (word >> 31) & 1
        if (word >> 30) & 1:
            self.acc = [0] * 4
            self.shadow = [0] * 4
            self.diff = [0] * 4
            self.valid = 0
            self.seq = 0
            self.op_count = 0
        elif seq != self.seq:
            self.seq = seq
            self.valid = 1
            a = int.from_bytes(bytes([word & 0xFF]), "little", signed=True)
            b = int.from_bytes(bytes([(word >> 8) & 0xFF]), "little", signed=True)
            for k in range(4):
                if (word >> (16 + k)) & 1:
                    self.acc[k] = (self.acc[k] + a * b) & 0xFFFFFF
                    err = self._inject_shadow_error(k, a, b)
                    self.shadow[k] = self.acc[k] ^ err
                    self.diff[k] = err
                else:
                    self.shadow[k] = self.acc[k]
                    self.diff[k] = 0
            self.op_count += 1

    def read(self, offset: int) -> int:
        assert offset == 8
        lane = (self.last_cmd >> 26) & 3
        page = (self.last_cmd >> 24) & 3
        data = [
            self.acc[lane],
            self.shadow[lane],
            self.diff[lane],
            mac_v41.SIGNATURE,
        ][page]
        flag = int(self.diff[lane] != 0)
        return (
            (self.last_cmd & 0xCF000000)
            | (self.valid << 29)
            | (flag << 28)
            | (data & 0xFFFFFF)
        )


def build_condition_plan(
    mode: str, duty_cycles: list[int]
) -> list[tuple[str, float, str]]:
    """Return list of (condition_label, duty_cycle_pct, filename_stem)."""
    if mode == "idle":
        return [("idle_0pct", 0.0, "raw_idle_0pct")]
    if mode == "sustained":
        return [("sustained_100pct", 100.0, "raw_sustained_100pct")]
    if mode == "duty-cycle":
        plan = []
        for dc in duty_cycles:
            if dc == 0:
                plan.append(("idle_0pct", 0.0, "raw_idle_0pct"))
            elif dc == 100:
                plan.append(("sustained_100pct", 100.0, "raw_sustained_100pct"))
            else:
                plan.append((f"duty_{dc}pct", float(dc), f"raw_duty_{dc}pct"))
        return plan
    raise ValueError(f"Unsupported mode: {mode}")


def capture_condition(
    mac_factory,
    source_label: str,
    bit_hash: str,
    condition: str,
    duty_cycle_pct: float,
    csv_path: Path,
    ops: list[tuple[bool, int, int, int]],
    trials: int,
    pwm_period_sec: float,
    workers: int,
    soak_sec: float,
    is_mock: bool,
) -> int:
    """Run CPU stress + capture all trials for one condition into csv_path."""
    rows_written = 0
    stress_pct = 0.0 if is_mock else duty_cycle_pct
    with DutyCycleStress(stress_pct, pwm_period_sec, workers):
        if soak_sec > 0.0:
            print(f"[{condition}] Soaking for {soak_sec:.1f}s at {duty_cycle_pct:.0f}% duty cycle...")
            time.sleep(soak_sec)

        with csv_path.open("w", newline="", encoding="utf-8") as fp:
            writer = csv.DictWriter(fp, fieldnames=CSV_FIELDS)
            writer.writeheader()
            for trial in range(trials):
                temp_before = float("nan") if is_mock else read_xadc_temp_c()
                mac = mac_factory(duty_cycle_pct, trial)
                expected = [0, 0, 0, 0]
                for op_idx, (reset_before, a, b, mask) in enumerate(ops):
                    if reset_before:
                        mac.reset()
                        expected = [0, 0, 0, 0]
                    lane_results = mac.step(a, b, mask)
                    ts = dt.datetime.now(dt.timezone.utc).isoformat()
                    temp_now = temp_before if is_mock else read_xadc_temp_c()
                    for lane, (main_acc, shadow_acc, diff, valid, flag) in enumerate(lane_results):
                        en = (mask >> lane) & 1
                        expected[lane] = (expected[lane] + a * b * en) & 0xFFFFFF
                        acc_match = int(main_acc == expected[lane])
                        writer.writerow(
                            {
                                "source": source_label,
                                "bitstream_sha256": bit_hash,
                                "condition": condition,
                                "duty_cycle_pct": f"{duty_cycle_pct:.0f}",
                                "trial": trial,
                                "timestamp_utc": ts,
                                "temp_c": "NaN" if math.isnan(temp_now) else f"{temp_now:.3f}",
                                "op_idx": op_idx,
                                "lane": lane,
                                "a": a,
                                "b": b,
                                "expected_acc": f"0x{expected[lane]:06X}",
                                "acc": f"0x{main_acc:06X}",
                                "shadow_acc": f"0x{shadow_acc:06X}",
                                "compare_valid": int(valid),
                                "error_vector": f"0x{diff:06X}",
                                "error_flag": int(flag),
                                "acc_match": acc_match,
                            }
                        )
                        rows_written += 1
                fp.flush()
    print(f"[{condition}] Saved {rows_written} rows -> {csv_path.name}")
    return rows_written


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Capture MAC-PUF V4.1 workload-reliability & duty-cycle datasets."
    )
    parser.add_argument(
        "--mode",
        choices=("idle", "sustained", "duty-cycle"),
        default="duty-cycle",
        help="Experiment mode to run.",
    )
    parser.add_argument(
        "--duty-cycles",
        default="0,25,50,75,100",
        help="Comma-separated duty cycles (%%) used in --mode duty-cycle.",
    )
    parser.add_argument(
        "--pwm-period",
        type=float,
        default=10.0,
        help="PWM period in seconds for duty-cycle stress.",
    )
    parser.add_argument(
        "--workers",
        type=int,
        default=os.cpu_count() or 2,
        help="Number of CPU stress worker processes.",
    )
    parser.add_argument(
        "--soak-sec",
        type=float,
        default=None,
        help="Warm-up soak seconds before capture (default: 30 on hardware, 0 in --mock).",
    )
    parser.add_argument(
        "--cooldown-sec",
        type=float,
        default=None,
        help="Cooldown seconds between conditions (default: 10 on hardware, 0 in --mock).",
    )
    parser.add_argument("--trials", type=int, default=5, help="Repetitions per condition.")
    parser.add_argument("--num-ops", type=int, default=256, help="Challenge ops per trial.")
    parser.add_argument("--seed", type=int, default=41, help="Deterministic challenge seed.")
    parser.add_argument("--board-id", default="Z2-01", help="Physical board identifier.")
    parser.add_argument(
        "--bitstream",
        type=Path,
        default=None,
        help="Optional explicit path to mac_v41.bit for SHA-256 provenance.",
    )
    parser.add_argument(
        "--output-dir",
        type=Path,
        default=None,
        help="Directory for raw CSVs and run_metadata.json.",
    )
    parser.add_argument(
        "--mock",
        action="store_true",
        help="Run offline PC dry-run using MockV41IO (prefixes files with MOCK_ONLY_).",
    )
    parser.add_argument(
        "--overwrite",
        action="store_true",
        help="Allow overwriting existing CSVs in output-dir.",
    )
    return parser.parse_args()


def main() -> None:
    args = parse_args()
    duty_cycles = [int(x.strip()) for x in args.duty_cycles.split(",") if x.strip()]
    for dc in duty_cycles:
        if not 0 <= dc <= 100:
            raise ValueError(f"Duty cycle out of range [0, 100]: {dc}")

    bit_path = find_bitstream(args.bitstream)
    bit_hash = sha256_file(bit_path)
    soak_sec = (0.0 if args.mock else 30.0) if args.soak_sec is None else args.soak_sec
    cooldown_sec = (0.0 if args.mock else 10.0) if args.cooldown_sec is None else args.cooldown_sec

    out_dir = args.output_dir
    if out_dir is None:
        out_dir = SCRIPT_DIR / ("mock_dry_run" if args.mock else f"hardware_run_{args.board_id}")
    out_dir.mkdir(parents=True, exist_ok=True)

    source_label = "MOCK_ONLY" if args.mock else "hardware"
    prefix = "MOCK_ONLY_" if args.mock else ""
    ops = generate_challenges(num_ops=args.num_ops, seed=args.seed)
    plan = build_condition_plan(args.mode, duty_cycles)

    if args.mock:
        def mac_factory(dc: float, trial: int) -> mac_v41.Mac:
            return mac_v41.Mac(MockV41IO(duty_cycle_pct=dc, trial=trial, seed=args.seed))
    else:
        overlay, hw_mac = mac_v41.load()
        _ = overlay  # Keep overlay reference alive for the session.

        def mac_factory(dc: float, trial: int) -> mac_v41.Mac:
            return hw_mac

    meta = {
        "source": source_label,
        "board_id": "MOCK_BOARD" if args.mock else args.board_id,
        "bitstream_path": str(bit_path),
        "bitstream_sha256": bit_hash,
        "mode": args.mode,
        "duty_cycles": duty_cycles if args.mode == "duty-cycle" else None,
        "pwm_period_sec": args.pwm_period,
        "workers": args.workers,
        "soak_sec": soak_sec,
        "cooldown_sec": cooldown_sec,
        "trials": args.trials,
        "num_ops": args.num_ops,
        "seed": args.seed,
        "started_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "conditions": [],
    }

    for idx, (condition, dc_pct, stem) in enumerate(plan):
        csv_path = out_dir / f"{prefix}{stem}.csv"
        if csv_path.exists() and not args.overwrite:
            raise FileExistsError(
                f"Refusing to overwrite existing capture {csv_path}. Pass --overwrite or use a new --output-dir."
            )
        rows = capture_condition(
            mac_factory=mac_factory,
            source_label=source_label,
            bit_hash=bit_hash,
            condition=condition,
            duty_cycle_pct=dc_pct,
            csv_path=csv_path,
            ops=ops,
            trials=args.trials,
            pwm_period_sec=args.pwm_period,
            workers=args.workers,
            soak_sec=soak_sec,
            is_mock=args.mock,
        )
        meta["conditions"].append(
            {
                "condition": condition,
                "duty_cycle_pct": dc_pct,
                "csv_file": csv_path.name,
                "rows": rows,
            }
        )
        if cooldown_sec > 0.0 and idx < len(plan) - 1:
            print(f"Cooling down for {cooldown_sec:.1f}s before next condition...")
            time.sleep(cooldown_sec)

    meta["finished_utc"] = dt.datetime.now(dt.timezone.utc).isoformat()
    meta_path = out_dir / f"{prefix}run_metadata.json"
    meta_path.write_text(json.dumps(meta, indent=2) + "\n", encoding="utf-8")
    print(f"Metadata saved -> {meta_path}")


if __name__ == "__main__":
    main()
