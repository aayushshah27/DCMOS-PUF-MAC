import csv
import matplotlib

# Use a non-GUI backend. Avoids Tkinter/Pillow issues.
matplotlib.use("Agg")

import matplotlib.pyplot as plt
import numpy as np

csv_file = "simulation/phase_sweep_results.csv"
output_file = "simulation/phase_sweep_heatmap.png"

with open(csv_file, newline="") as f:
    rows = list(csv.DictReader(f))

delays = sorted({int(r["delay_ps"]) // 1000 for r in rows})
phases = sorted({int(r["shadow_phase_ps"]) // 1000 for r in rows})

matrix = np.zeros((len(delays), len(phases)))

for r in rows:
    d = int(r["delay_ps"]) // 1000
    p = int(r["shadow_phase_ps"]) // 1000
    matrix[delays.index(d), phases.index(p)] = int(r["mismatch"])

fig, ax = plt.subplots(figsize=(11, 6))

im = ax.imshow(
    matrix,
    cmap="RdYlGn_r",
    vmin=0,
    vmax=1,
    aspect="auto"
)

ax.set_xticks(range(len(phases)))
ax.set_xticklabels([f"{p} ns" for p in phases])

ax.set_yticks(range(len(delays)))
ax.set_yticklabels([f"{d} ns" for d in delays])

ax.set_xlabel("Shadow phase after main capture")
ax.set_ylabel("Data-path delay")
ax.set_title("Idealized MAC-PUF Timing Mismatch Window")

for i in range(len(delays)):
    for j in range(len(phases)):
        label = "MISMATCH" if matrix[i, j] else "MATCH"
        ax.text(j, i, label, ha="center", va="center", fontsize=7)

cbar = fig.colorbar(im, ax=ax, ticks=[0, 1])
cbar.ax.set_yticklabels(["Match", "Mismatch"])

plt.tight_layout()
plt.savefig(output_file, dpi=200, bbox_inches="tight")
plt.close(fig)

print(f"Heatmap successfully saved: {output_file}")
