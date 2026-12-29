#!/usr/bin/env python3
"""Analyze and plot MAC-PUF V4.1 workload-reliability & duty-cycle captures."""
from __future__ import annotations

import argparse
import itertools
import json
from pathlib import Path
import statistics

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd

LANE_PAIRS = list(itertools.combinations(range(4), 2))
MOCK_BANNER = "[MOCK DATA - PIPELINE DRY RUN]"


def _parse_hex24(val: object) -> int:
    return int(str(val).strip(), 0) & 0xFFFFFF


def load_raw_csvs(input_dir: Path, csv_files: list[Path] | None = None) -> pd.DataFrame:
    """Load all raw capture CSVs without filtering out failing/invalid rows."""
    paths = sorted(csv_files) if csv_files else sorted(input_dir.glob("*raw_*.csv"))
    if not paths:
        raise FileNotFoundError(f"No *raw_*.csv files found in {input_dir}")

    frames = [pd.read_csv(p) for p in paths]
    df = pd.concat(frames, ignore_index=True)
    for col in ("expected_acc", "acc", "shadow_acc", "error_vector"):
        df[col + "_int"] = df[col].map(_parse_hex24)
    for col in ("duty_cycle_pct", "temp_c"):
        df[col] = pd.to_numeric(df[col], errors="coerce")
    for col in ("trial", "op_idx", "lane", "compare_valid", "error_flag", "acc_match"):
        df[col] = df[col].astype(int)
    return df


def find_baseline_condition(df: pd.DataFrame) -> str:
    """Identify the 0% idle baseline condition."""
    zero_conds = df.loc[df["duty_cycle_pct"] == 0, "condition"].unique().tolist()
    for preferred in ("idle_0pct", "duty_0pct", "nominal", "idle"):
        if preferred in zero_conds:
            return preferred
    if zero_conds:
        return zero_conds[0]
    raise ValueError("No 0% duty-cycle / idle baseline condition found in CSVs.")


def compute_summary(df: pd.DataFrame) -> tuple[list[dict], dict]:
    """Compute per-condition metrics and bit-position error matrix."""
    baseline_cond = find_baseline_condition(df)
    base_df = df[(df["condition"] == baseline_cond) & (df["trial"] == 0)]
    if base_df.empty:
        raise ValueError(f"Baseline condition {baseline_cond!r} is missing trial 0.")

    base_shadow = {
        (int(r.op_idx), int(r.lane)): int(r.shadow_acc_int)
        for r in base_df.itertuples(index=False)
    }
    base_flag = {
        (int(r.op_idx), int(r.lane)): int(r.error_flag)
        for r in base_df.itertuples(index=False)
    }
    base_valid = {
        (int(r.op_idx), int(r.lane)): int(r.compare_valid)
        for r in base_df.itertuples(index=False)
    }
    base_pair: dict[tuple[int, int, int], int] = {}
    for op_idx, grp in base_df.groupby("op_idx"):
        lane_map = {int(r.lane): (int(r.shadow_acc_int), int(r.compare_valid)) for r in grp.itertuples(index=False)}
        for i, j in LANE_PAIRS:
            if i in lane_map and j in lane_map and lane_map[i][1] == 1 and lane_map[j][1] == 1:
                base_pair[(int(op_idx), i, j)] = int(lane_map[i][0] > lane_map[j][0])

    cond_order = (
        df[["condition", "duty_cycle_pct"]]
        .drop_duplicates()
        .sort_values(["duty_cycle_pct", "condition"], kind="stable")
        .itertuples(index=False)
    )

    summaries: list[dict] = []
    bit_freq_by_cond: dict[str, list[float]] = {}

    for cond, dc_pct in cond_order:
        cdf = df[df["condition"] == cond]
        valid_df = cdf[cdf["compare_valid"] == 1]

        arith_pct = 100.0 * float(cdf["acc_match"].mean())
        valid_cov_pct = 100.0 * float(cdf["compare_valid"].mean())
        mismatch_pct = 100.0 * float(valid_df["error_flag"].mean()) if len(valid_df) else 0.0

        lane_arith = {}
        lane_mismatch = {}
        for lane in range(4):
            ldf = cdf[cdf["lane"] == lane]
            lvdf = ldf[ldf["compare_valid"] == 1]
            lane_arith[f"lane_{lane}"] = 100.0 * float(ldf["acc_match"].mean())
            lane_mismatch[f"lane_{lane}"] = (
                100.0 * float(lvdf["error_flag"].mean()) if len(lvdf) else 0.0
            )

        # Per-trial intra-device reliability (24-bit shadow signature, 1-bit flag, pairwise).
        trial_rel_24: list[float] = []
        trial_rel_flag: list[float] = []
        trial_rel_pair: list[float] = []
        lane_rel_24: dict[int, list[float]] = {k: [] for k in range(4)}

        for trial_id, tdf in cdf.groupby("trial"):
            d24_list: list[float] = []
            dflag_list: list[float] = []
            dpair_list: list[float] = []

            for r in tdf.itertuples(index=False):
                key = (int(r.op_idx), int(r.lane))
                if int(r.compare_valid) != 1 or base_valid.get(key, 0) != 1:
                    continue
                hd24 = ((int(r.shadow_acc_int) ^ base_shadow[key]) & 0xFFFFFF).bit_count() / 24.0
                d24_list.append(hd24)
                lane_rel_24[int(r.lane)].append(100.0 * (1.0 - hd24))
                dflag_list.append(float(int(r.error_flag) != base_flag[key]))

            for op_idx, grp in tdf.groupby("op_idx"):
                lane_map = {
                    int(r.lane): (int(r.shadow_acc_int), int(r.compare_valid))
                    for r in grp.itertuples(index=False)
                }
                for i, j in LANE_PAIRS:
                    pkey = (int(op_idx), i, j)
                    if (
                        pkey in base_pair
                        and i in lane_map
                        and j in lane_map
                        and lane_map[i][1] == 1
                        and lane_map[j][1] == 1
                    ):
                        bit_val = int(lane_map[i][0] > lane_map[j][0])
                        dpair_list.append(float(bit_val != base_pair[pkey]))

            if d24_list:
                trial_rel_24.append(100.0 * (1.0 - statistics.mean(d24_list)))
            if dflag_list:
                trial_rel_flag.append(100.0 * (1.0 - statistics.mean(dflag_list)))
            if dpair_list:
                trial_rel_pair.append(100.0 * (1.0 - statistics.mean(dpair_list)))

        # Bit-position error frequency across error_vector[23:0] for valid samples.
        err_vals = valid_df["error_vector_int"].to_numpy(dtype=np.uint32)
        if len(err_vals):
            bit_counts = [float(((err_vals >> b) & 1).mean() * 100.0) for b in range(24)]
        else:
            bit_counts = [0.0] * 24
        bit_freq_by_cond[cond] = bit_counts

        temps = cdf["temp_c"].dropna()
        mean_temp = float(temps.mean()) if len(temps) else None
        max_temp = float(temps.max()) if len(temps) else None

        summaries.append(
            {
                "condition": cond,
                "duty_cycle_pct": float(dc_pct),
                "rows": int(len(cdf)),
                "trials": int(cdf["trial"].nunique()),
                "arithmetic_integrity_pct": round(arith_pct, 4),
                "compare_valid_coverage_pct": round(valid_cov_pct, 4),
                "shadow_mismatch_rate_pct": round(mismatch_pct, 4),
                "per_lane_reliability_24bit_pct": round(
                    statistics.mean(trial_rel_24), 4
                ) if trial_rel_24 else None,
                "per_lane_reliability_24bit_std": round(
                    statistics.stdev(trial_rel_24), 4
                ) if len(trial_rel_24) > 1 else 0.0,
                "per_lane_flag_reliability_pct": round(
                    statistics.mean(trial_rel_flag), 4
                ) if trial_rel_flag else None,
                "pairwise_lane_reliability_pct": round(
                    statistics.mean(trial_rel_pair), 4
                ) if trial_rel_pair else None,
                "pairwise_lane_reliability_std": round(
                    statistics.stdev(trial_rel_pair), 4
                ) if len(trial_rel_pair) > 1 else 0.0,
                "mean_temp_c": round(mean_temp, 3) if mean_temp is not None else None,
                "max_temp_c": round(max_temp, 3) if max_temp is not None else None,
                "lane_arithmetic_integrity_pct": {k: round(v, 4) for k, v in lane_arith.items()},
                "lane_shadow_mismatch_rate_pct": {k: round(v, 4) for k, v in lane_mismatch.items()},
                "lane_reliability_24bit_pct": {
                    f"lane_{k}": round(statistics.mean(v), 4) if v else None
                    for k, v in lane_rel_24.items()
                },
            }
        )

    return summaries, bit_freq_by_cond


def _title(base: str, is_mock: bool) -> str:
    return f"{MOCK_BANNER} {base}" if is_mock else base


def plot_idle_vs_sustained(
    summaries: list[dict], out_dir: Path, is_mock: bool
) -> Path:
    """01_idle_vs_sustained.png: Idle (0%) vs. Sustained (100%) comparison."""
    idle = next((s for s in summaries if s["duty_cycle_pct"] == 0), summaries[0])
    sustained = next(
        (s for s in reversed(summaries) if s["condition"] == "sustained_100pct"),
        summaries[-1],
    )
    pair = [idle, sustained]
    labels = [f"{s['condition']}\n({s['duty_cycle_pct']:.0f}%)" for s in pair]

    fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(12, 5))

    x = np.arange(len(pair))
    width = 0.25
    rel24 = [s["per_lane_reliability_24bit_pct"] or 0.0 for s in pair]
    rel_pair = [s["pairwise_lane_reliability_pct"] or 0.0 for s in pair]
    arith = [s["arithmetic_integrity_pct"] for s in pair]

    b1 = ax1.bar(x - width, rel24, width, label="Per-Lane 24b Reliability (%)")
    b2 = ax1.bar(x, rel_pair, width, label="Pairwise Lane Reliability (%)")
    b3 = ax1.bar(x + width, arith, width, label="Arithmetic Integrity (%)")
    for bars in (b1, b2, b3):
        for bar in bars:
            h = bar.get_height()
            ax1.text(bar.get_x() + bar.get_width() / 2, h + 0.4, f"{h:.2f}", ha="center", va="bottom", fontsize=8)
    ax1.set_xticks(x)
    ax1.set_xticklabels(labels)
    ax1.set_ylim(0, 108)
    ax1.set_ylabel("Percentage (%)")
    ax1.set_title("Reliability & Arithmetic Integrity")
    ax1.grid(axis="y", linestyle="--", alpha=0.4)
    ax1.legend(loc="lower right", fontsize=8)

    lanes = [f"Lane {k}" for k in range(4)]
    lx = np.arange(4)
    w2 = 0.35
    idle_mm = [idle["lane_shadow_mismatch_rate_pct"][f"lane_{k}"] for k in range(4)]
    sust_mm = [sustained["lane_shadow_mismatch_rate_pct"][f"lane_{k}"] for k in range(4)]
    r1 = ax2.bar(lx - w2 / 2, idle_mm, w2, label=idle["condition"])
    r2 = ax2.bar(lx + w2 / 2, sust_mm, w2, label=sustained["condition"])
    for bars in (r1, r2):
        for bar in bars:
            h = bar.get_height()
            ax2.text(bar.get_x() + bar.get_width() / 2, h + 0.2, f"{h:.1f}%", ha="center", va="bottom", fontsize=8)
    ax2.set_xticks(lx)
    ax2.set_xticklabels(lanes)
    ax2.set_ylabel("Shadow Mismatch Rate (%)")
    ax2.set_title("Per-Lane Shadow Mismatch Rate")
    ax2.grid(axis="y", linestyle="--", alpha=0.4)
    ax2.legend(fontsize=8)

    fig.suptitle(_title("MAC-PUF V4.1: Idle vs. Sustained Compute Load", is_mock), fontsize=12, fontweight="bold")
    fig.tight_layout()
    out_path = out_dir / "01_idle_vs_sustained.png"
    fig.savefig(out_path, dpi=200, bbox_inches="tight")
    plt.close(fig)
    return out_path


def plot_duty_cycle(summaries: list[dict], out_dir: Path, is_mock: bool) -> Path:
    """02_duty_cycle_reliability.png: Reliability & mismatch vs. duty cycle."""
    dcs = [s["duty_cycle_pct"] for s in summaries]
    rel24 = [s["per_lane_reliability_24bit_pct"] or 0.0 for s in summaries]
    rel24_std = [s["per_lane_reliability_24bit_std"] for s in summaries]
    rel_pair = [s["pairwise_lane_reliability_pct"] or 0.0 for s in summaries]
    rel_pair_std = [s["pairwise_lane_reliability_std"] for s in summaries]
    arith = [s["arithmetic_integrity_pct"] for s in summaries]

    fig, (ax1, ax2) = plt.subplots(2, 1, figsize=(10, 8), sharex=True)

    ax1.errorbar(dcs, rel24, yerr=rel24_std, marker="o", capsize=4, linewidth=2, label="Per-Lane 24-bit Reliability (%)")
    ax1.errorbar(dcs, rel_pair, yerr=rel_pair_std, marker="s", capsize=4, linewidth=2, label="Pairwise Lane Reliability (%)")
    ax1.plot(dcs, arith, marker="^", linestyle="--", linewidth=1.8, color="green", label="Main Arithmetic Integrity (%)")
    ax1.set_ylabel("Percentage (%)")
    ax1.set_ylim(min(60.0, min(rel_pair + rel24) - 5.0), 103.0)
    ax1.set_title("Intra-Device Reliability & Arithmetic Integrity vs. Duty Cycle")
    ax1.grid(True, linestyle="--", alpha=0.4)
    ax1.legend(loc="lower left", fontsize=9)

    for lane in range(4):
        mm = [s["lane_shadow_mismatch_rate_pct"][f"lane_{lane}"] for s in summaries]
        ax2.plot(dcs, mm, marker="o", linewidth=1.8, label=f"Lane {lane} Shadow Mismatch (%)")
    ax2.set_xlabel("Compute-Load Duty Cycle (%)")
    ax2.set_ylabel("Shadow Mismatch Rate (%)")
    ax2.set_xticks(sorted(set(dcs)))
    ax2.set_title("Per-Lane Shadow Mismatch Rate vs. Duty Cycle")
    ax2.grid(True, linestyle="--", alpha=0.4)
    ax2.legend(loc="upper left", ncol=2, fontsize=9)

    fig.suptitle(_title("MAC-PUF V4.1: Duty-Cycle Reliability Sweep", is_mock), fontsize=12, fontweight="bold")
    fig.tight_layout()
    out_path = out_dir / "02_duty_cycle_reliability.png"
    fig.savefig(out_path, dpi=200, bbox_inches="tight")
    plt.close(fig)
    return out_path


def plot_bit_position_errors(
    summaries: list[dict], bit_freq: dict[str, list[float]], out_dir: Path, is_mock: bool
) -> Path:
    """03_bit_position_errors.png: error_vector[23:0] bit-flip heatmap."""
    conds = [s["condition"] for s in summaries]
    matrix = np.array([bit_freq[c] for c in conds], dtype=float)

    fig, ax = plt.subplots(figsize=(12, max(4.2, 0.9 * len(conds) + 1.8)))
    im = ax.imshow(matrix, aspect="auto", cmap="YlOrRd", vmin=0.0, vmax=max(1.0, float(matrix.max())))
    ax.set_xticks(range(24))
    ax.set_xticklabels([str(b) for b in range(24)])
    ax.set_yticks(range(len(conds)))
    ax.set_yticklabels([f"{s['condition']} ({s['duty_cycle_pct']:.0f}%)" for s in summaries])
    ax.set_xlabel("error_vector Bit Position (LSB 0 → MSB 23)")
    ax.set_ylabel("Workload Condition")
    ax.set_title(_title("MAC-PUF V4.1: error_vector[23:0] Bit-Flip Frequency (%)", is_mock))
    cbar = fig.colorbar(im, ax=ax)
    cbar.set_label("Bit-Flip Frequency (%)")

    fig.tight_layout()
    out_path = out_dir / "03_bit_position_errors.png"
    fig.savefig(out_path, dpi=200, bbox_inches="tight")
    plt.close(fig)
    return out_path


def plot_temp_vs_reliability(
    summaries: list[dict], out_dir: Path, is_mock: bool
) -> Path | None:
    """04_temp_vs_reliability.png: Generated only when non-NaN temp_c exists."""
    valid_rows = [s for s in summaries if s["mean_temp_c"] is not None]
    if not valid_rows:
        return None

    dcs = [s["duty_cycle_pct"] for s in valid_rows]
    temps = [s["mean_temp_c"] for s in valid_rows]
    rel24 = [s["per_lane_reliability_24bit_pct"] or 0.0 for s in valid_rows]

    fig, ax1 = plt.subplots(figsize=(9, 5))
    l1 = ax1.plot(dcs, temps, marker="o", color="tab:red", linewidth=2, label="Mean Die Temp (°C)")
    ax1.set_xlabel("Compute-Load Duty Cycle (%)")
    ax1.set_ylabel("Zynq XADC Temperature (°C)", color="tab:red")
    ax1.tick_params(axis="y", labelcolor="tab:red")
    ax1.grid(True, linestyle="--", alpha=0.4)

    ax2 = ax1.twinx()
    l2 = ax2.plot(dcs, rel24, marker="s", color="tab:blue", linewidth=2, label="Per-Lane 24b Reliability (%)")
    ax2.set_ylabel("Per-Lane Reliability (%)", color="tab:blue")
    ax2.tick_params(axis="y", labelcolor="tab:blue")

    lines = l1 + l2
    labels = [line.get_label() for line in lines]
    ax1.legend(lines, labels, loc="center right")
    ax1.set_title(_title("MAC-PUF V4.1: Die Temperature vs. Reliability", is_mock))

    fig.tight_layout()
    out_path = out_dir / "04_temp_vs_reliability.png"
    fig.savefig(out_path, dpi=200, bbox_inches="tight")
    plt.close(fig)
    return out_path


def write_summary_files(summaries: list[dict], source: str, out_dir: Path) -> tuple[Path, Path]:
    """Write reliability_summary.json and flattened reliability_summary.csv."""
    json_path = out_dir / "reliability_summary.json"
    csv_path = out_dir / "reliability_summary.csv"

    payload = {
        "source": source,
        "conditions": summaries,
    }
    json_path.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")

    flat_rows = []
    for s in summaries:
        row = {
            "source": source,
            "condition": s["condition"],
            "duty_cycle_pct": s["duty_cycle_pct"],
            "rows": s["rows"],
            "trials": s["trials"],
            "arithmetic_integrity_pct": s["arithmetic_integrity_pct"],
            "compare_valid_coverage_pct": s["compare_valid_coverage_pct"],
            "shadow_mismatch_rate_pct": s["shadow_mismatch_rate_pct"],
            "per_lane_reliability_24bit_pct": s["per_lane_reliability_24bit_pct"],
            "per_lane_reliability_24bit_std": s["per_lane_reliability_24bit_std"],
            "per_lane_flag_reliability_pct": s["per_lane_flag_reliability_pct"],
            "pairwise_lane_reliability_pct": s["pairwise_lane_reliability_pct"],
            "pairwise_lane_reliability_std": s["pairwise_lane_reliability_std"],
            "mean_temp_c": s["mean_temp_c"],
            "max_temp_c": s["max_temp_c"],
        }
        for k in range(4):
            row[f"lane_{k}_arith_pct"] = s["lane_arithmetic_integrity_pct"][f"lane_{k}"]
            row[f"lane_{k}_mismatch_pct"] = s["lane_shadow_mismatch_rate_pct"][f"lane_{k}"]
            row[f"lane_{k}_rel24_pct"] = s["lane_reliability_24bit_pct"][f"lane_{k}"]
        flat_rows.append(row)

    pd.DataFrame(flat_rows).to_csv(csv_path, index=False)
    return json_path, csv_path


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Summarize and plot MAC-PUF V4.1 workload-reliability CSVs."
    )
    parser.add_argument(
        "--input-dir",
        type=Path,
        default=Path(__file__).resolve().parent / "mock_dry_run",
        help="Directory containing *raw_*.csv captures.",
    )
    parser.add_argument(
        "--output-dir",
        type=Path,
        default=None,
        help="Directory for summary JSON/CSV and PNG plots (defaults to --input-dir).",
    )
    parser.add_argument(
        "--csv",
        type=Path,
        nargs="+",
        default=None,
        help="Optional explicit list of raw CSV files instead of globbing --input-dir.",
    )
    return parser.parse_args()


def main() -> None:
    args = parse_args()
    out_dir = args.output_dir or args.input_dir
    out_dir.mkdir(parents=True, exist_ok=True)

    df = load_raw_csvs(args.input_dir, args.csv)
    sources = sorted(df["source"].astype(str).unique().tolist())
    if len(sources) != 1:
        raise ValueError(f"Refusing to mix data sources in one analysis: {sources}")
    source = sources[0]
    is_mock = source == "MOCK_ONLY"

    summaries, bit_freq = compute_summary(df)
    json_path, csv_path = write_summary_files(summaries, source, out_dir)

    generated = [
        plot_idle_vs_sustained(summaries, out_dir, is_mock),
        plot_duty_cycle(summaries, out_dir, is_mock),
        plot_bit_position_errors(summaries, bit_freq, out_dir, is_mock),
    ]
    temp_plot = plot_temp_vs_reliability(summaries, out_dir, is_mock)
    if temp_plot is not None:
        generated.append(temp_plot)

    print(f"Summary JSON: {json_path}")
    print(f"Summary CSV:  {csv_path}")
    for p in generated:
        print(f"Plot saved:   {p}")


if __name__ == "__main__":
    main()
