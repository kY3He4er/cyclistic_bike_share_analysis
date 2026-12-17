"""Generate the two README charts from the exported query results.

Run with: ./.venv/bin/python scripts/make_charts.py
Reads results/daily_shares.csv and results/bike_type_duration.csv,
writes PNGs to charts/.
"""

import pathlib

import matplotlib.pyplot as plt
import pandas as pd

ROOT = pathlib.Path(__file__).resolve().parent.parent
RESULTS_DIR = ROOT / "results"
OUT_DIR = ROOT / "charts"
OUT_DIR.mkdir(exist_ok=True)

# Palette: fixed categorical slots 1 (blue) and 2 (orange), light surface.
COLOR_MEMBER = "#257de0"
COLOR_CASUAL = "#f47230"
INK_PRIMARY = "#191919"
INK_SECONDARY = "#666666"
GRIDLINE = "#e7e7e7"
BASELINE = "#c2c2c2"

plt.rcParams.update(
    {
        "font.family": "sans-serif",
        "text.color": INK_PRIMARY,
        "axes.edgecolor": BASELINE,
        "axes.labelcolor": INK_SECONDARY,
        "xtick.color": INK_SECONDARY,
        "ytick.color": INK_SECONDARY,
        "figure.facecolor": "white",
        "axes.facecolor": "white",
    }
)


def style_axes(ax):
    ax.spines["top"].set_visible(False)
    ax.spines["right"].set_visible(False)
    ax.spines["left"].set_visible(False)
    ax.spines["bottom"].set_color(BASELINE)
    ax.yaxis.grid(True, color=GRIDLINE, linewidth=1, zorder=0)
    ax.set_axisbelow(True)
    ax.tick_params(axis="both", length=0)


def chart_weekday_pattern():
    df = pd.read_csv(RESULTS_DIR / "daily_shares.csv")

    day_names = {1: "Mon", 2: "Tue", 3: "Wed", 4: "Thu", 5: "Fri", 6: "Sat", 7: "Sun"}
    df["day_label"] = df["day_of_week"].map(day_names)

    casual = df[df["member_casual"] == "casual"].set_index("day_of_week").loc[1:7, "pct_of_group"]
    member = df[df["member_casual"] == "member"].set_index("day_of_week").loc[1:7, "pct_of_group"]
    labels = [day_names[d] for d in range(1, 8)]

    x = range(7)
    width = 0.38

    fig, ax = plt.subplots(figsize=(7.5, 4.5), dpi=200)
    bars_m = ax.bar(
        [i - width / 2 for i in x], member.values, width, label="Member", color=COLOR_MEMBER, zorder=2
    )
    bars_c = ax.bar(
        [i + width / 2 for i in x], casual.values, width, label="Casual", color=COLOR_CASUAL, zorder=2
    )

    for bars in (bars_m, bars_c):
        for b in bars:
            ax.annotate(
                f"{b.get_height():.1f}%",
                (b.get_x() + b.get_width() / 2, b.get_height()),
                ha="center",
                va="bottom",
                fontsize=8,
                color=INK_SECONDARY,
                xytext=(0, 2),
                textcoords="offset points",
            )

    ax.set_xticks(list(x))
    ax.set_xticklabels(labels)
    ax.set_ylabel("Share of each group's trips (%)")
    ax.set_title("Casual riders peak on weekends, members ride on weekdays", color=INK_PRIMARY, fontsize=12, loc="left", pad=14)
    ax.set_ylim(0, max(member.max(), casual.max()) * 1.25)
    style_axes(ax)
    ax.legend(frameon=False, loc="upper right")

    fig.tight_layout()
    fig.savefig(OUT_DIR / "weekday_pattern.png", bbox_inches="tight")
    plt.close(fig)


def chart_duration_by_biketype():
    df = pd.read_csv(RESULTS_DIR / "bike_type_duration.csv")

    bike_labels = {"classic_bike": "Classic bike", "electric_bike": "Electric bike"}
    types = ["classic_bike", "electric_bike"]

    member = df[df["member_casual"] == "member"].set_index("rideable_type").loc[types, "median_duration_minutes"]
    casual = df[df["member_casual"] == "casual"].set_index("rideable_type").loc[types, "median_duration_minutes"]
    labels = [bike_labels[t] for t in types]

    x = range(len(types))
    width = 0.32

    fig, ax = plt.subplots(figsize=(6.5, 4.5), dpi=200)
    bars_m = ax.bar(
        [i - width / 2 for i in x], member.values, width, label="Member", color=COLOR_MEMBER, zorder=2
    )
    bars_c = ax.bar(
        [i + width / 2 for i in x], casual.values, width, label="Casual", color=COLOR_CASUAL, zorder=2
    )

    for bars in (bars_m, bars_c):
        for b in bars:
            minutes = b.get_height()
            m, s = divmod(round(float(minutes) * 60), 60)
            ax.annotate(
                f"{m}m {s:02d}s",
                (b.get_x() + b.get_width() / 2, minutes),
                ha="center",
                va="bottom",
                fontsize=9,
                color=INK_SECONDARY,
                xytext=(0, 2),
                textcoords="offset points",
            )

    ax.set_xticks(list(x))
    ax.set_xticklabels(labels)
    ax.set_ylabel("Median trip duration (minutes)")
    ax.set_title(
        "Casual riders on classic bikes ride far longer than everyone else",
        color=INK_PRIMARY,
        fontsize=12,
        loc="left",
        pad=14,
    )
    ax.set_ylim(0, max(member.max(), casual.max()) * 1.3)
    style_axes(ax)
    ax.legend(frameon=False, loc="upper center")

    fig.tight_layout()
    fig.savefig(OUT_DIR / "duration_by_biketype.png", bbox_inches="tight")
    plt.close(fig)


if __name__ == "__main__":
    chart_weekday_pattern()
    chart_duration_by_biketype()
    print(f"Charts written to {OUT_DIR}")
