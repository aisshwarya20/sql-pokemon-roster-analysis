"""
Turn the saved query results (results/*.csv) into the README charts (images/).

Needs matplotlib (pip install -r requirements.txt). Run after run_queries.py.
Charts use data only: no official artwork, sprites or logos.
"""

import csv
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.colors import LinearSegmentedColormap, TwoSlopeNorm

ROOT = Path(__file__).resolve().parents[1]
RES, IMG = ROOT / "results", ROOT / "images"
IMG.mkdir(exist_ok=True)

TEXT, MUTED, GRID, BLUE, ORANGE = "#191919", "#666666", "#e6e6e6", "#257de0", "#f47230"
SOURCE = "Source: PokéAPI open data (pokeapi.co). Base stats of default forms."
plt.rcParams.update({
    "font.size": 10, "text.color": TEXT, "axes.labelcolor": MUTED,
    "xtick.color": MUTED, "ytick.color": MUTED, "axes.edgecolor": GRID,
    "axes.spines.top": False, "axes.spines.right": False, "figure.dpi": 150,
})


def read(name):
    with open(RES / f"{name}.csv", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def finish(fig, name, note=SOURCE):
    fig.text(0.01, 0.01, note, color=MUTED, fontsize=7.5)
    fig.tight_layout(rect=(0, 0.035, 1, 1))
    fig.savefig(IMG / name)
    plt.close(fig)


# 1. Type representation index by generation (diverging: orange = over, blue = under) -----
rows = read("02_type_mix_by_generation")
gens = [f"gen_{i}" for i in range(1, 10)]
grid = [[float(r[g]) for g in gens] for r in rows]
cmap = LinearSegmentedColormap.from_list("div", [BLUE, "#9cc3f2", "#efefef", "#f9b48f", ORANGE])
fig, ax = plt.subplots(figsize=(8, 6.4))
ax.imshow(grid, cmap=cmap, norm=TwoSlopeNorm(vmin=0, vcenter=100, vmax=200), aspect="auto")
for i, row in enumerate(grid):
    for j, v in enumerate(row):
        ax.text(j, i, f"{v:.0f}", ha="center", va="center", fontsize=8,
                color="white" if (v >= 175 or v <= 30) else TEXT)
ax.set_xticks(range(9), ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX"])
ax.set_yticks(range(len(rows)), [f"{r['type_name']}  ({float(r['overall_share_pct']):.1f}%)" for r in rows])
ax.set_xlabel("Generation")
ax.tick_params(length=0)
for s in ax.spines.values():
    s.set_visible(False)
ax.set_title("Type representation index by generation (100 = the type's usual share)",
             loc="left", fontsize=11, color=TEXT)
finish(fig, "type_mix_heatmap.png",
       SOURCE + " Orange = over-represented, blue = under-represented. Current typings.")

# 2. Stat total by generation: median with the middle 50% as a band -----------------------
rows = read("03_stat_total_distribution")
x = list(range(1, 10))
med = [float(r["median"]) for r in rows]
p25 = [float(r["p25"]) for r in rows]
p75 = [float(r["p75"]) for r in rows]
fig, ax = plt.subplots(figsize=(7.5, 3.8))
ax.fill_between(x, p25, p75, color=BLUE, alpha=0.15, linewidth=0)
ax.plot(x, med, color=BLUE, linewidth=2, marker="o", markersize=5)
for xi, m in zip(x, med):
    ax.text(xi, m + 6, f"{m:.0f}", ha="center", fontsize=8, color=TEXT)
ax.text(1.05, p75[0] + 3, "middle 50%", fontsize=8, color=MUTED)
ax.set_xticks(x, ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX"])
ax.set_xlabel("Generation")
ax.set_ylabel("Base stat total")
ax.set_ylim(400, 600)
ax.grid(axis="y", color=GRID, linewidth=0.8)
ax.set_axisbelow(True)
ax.set_title("Median stat total of fully evolved, non-legendary pokemon",
             loc="left", fontsize=11, color=TEXT)
finish(fig, "stat_total_by_generation.png")

# 3. Two-type offensive coverage, top 10 pairs ------------------------------------------
rows = read("08_offensive_coverage")[::-1]
fig, ax = plt.subplots(figsize=(7.5, 4))
vals = [float(r["super_effective_pct"]) for r in rows]
colors = [ORANGE if r["rank"] == "1" else BLUE for r in rows]
ax.barh([r["attacking_pair"] for r in rows], vals, color=colors, height=0.6)
for i, v in enumerate(vals):
    ax.text(v + 0.5, i, f"{v:.1f}%", va="center", fontsize=8, color=TEXT)
ax.set_xlim(0, 60)
ax.set_xlabel("Share of all 1,025 pokemon hit for super-effective damage")
ax.tick_params(axis="y", length=0)
ax.grid(axis="x", color=GRID, linewidth=0.8)
ax.set_axisbelow(True)
ax.set_title("Best pairs of attacking types, measured on the real roster",
             loc="left", fontsize=11, color=TEXT)
finish(fig, "offensive_coverage.png")

# 4. Legendary premium: average stat total by segment ----------------------------------
rows = read("10_legendary_premium")
labels = [r["segment"].split(". ", 1)[1] for r in rows]
vals = [float(r["avg_stat_total"]) for r in rows]
fig, ax = plt.subplots(figsize=(7.5, 3.6))
colors = [ORANGE if "570+" in l else BLUE for l in labels]
ax.barh(labels[::-1], vals[::-1], color=colors[::-1], height=0.6)
for i, (v, r) in enumerate(zip(vals[::-1], rows[::-1])):
    ax.text(v + 5, i, f"{v:.0f}  (n={int(r['pokemon'])})", va="center", fontsize=8, color=TEXT)
ax.set_xlim(0, 700)
ax.set_xlabel("Average base stat total")
ax.tick_params(axis="y", length=0)
ax.grid(axis="x", color=GRID, linewidth=0.8)
ax.set_axisbelow(True)
ax.set_title("Some 'regular' pokemon are as strong as legendaries",
             loc="left", fontsize=11, color=TEXT)
finish(fig, "legendary_premium.png")
print("charts written to images/")
