"""Generate the README charts for the Financial Fraud Analysis project.

Usage (from the repo root):
    pip install -r requirements.txt
    python scripts/generate_charts.py

Writes a light and a dark PNG for each chart into images/. The README uses
<picture> tags so GitHub shows the variant that matches the viewer's theme.
"""

from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import pandas as pd  # noqa: E402
from matplotlib.ticker import FuncFormatter, MultipleLocator  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "2.viewship_report" / "synthetic_fraud_dataset.csv"
OUT = ROOT / "images"
SOURCE_NOTE = "Source: synthetic_fraud_dataset.csv  |  n = 10,000 transactions"

# Palette validated for colour-blind separation and contrast in both modes.
THEMES = {
    "light": {
        "surface": "#fcfcfb", "ink": "#0b0b0b", "ink2": "#52514e", "muted": "#898781",
        "grid": "#e1e0d9", "axis": "#c3c2b7", "neutral": "#c9c8c1",
        "blue": "#2a78d6", "orange": "#eb6834",
    },
    "dark": {
        "surface": "#1a1a19", "ink": "#f0efec", "ink2": "#c3c2b7", "muted": "#898781",
        "grid": "#2c2c2a", "axis": "#383835", "neutral": "#4a4946",
        "blue": "#3987e5", "orange": "#d95926",
    },
}

pct = FuncFormatter(lambda v, _: f"{v:.0f}%")


# --------------------------------------------------------------------------- helpers
def base_fig(t, size, title, subtitle, ncols=1):
    plt.rcParams.update({
        "font.family": ["Segoe UI", "Arial", "DejaVu Sans"],
        "font.size": 10,
    })
    fig, axes = plt.subplots(1, ncols, figsize=size, facecolor=t["surface"])
    axes = axes if ncols > 1 else [axes]
    for ax in axes:
        ax.set_facecolor(t["surface"])
        for side in ("top", "right", "left"):
            ax.spines[side].set_visible(False)
        ax.spines["bottom"].set_color(t["axis"])
        ax.tick_params(colors=t["muted"], length=0, labelsize=9)
        ax.set_axisbelow(True)
    fig.text(0.015, 0.965, title, color=t["ink"], fontsize=14, fontweight="bold", va="top")
    fig.text(0.015, 0.895, subtitle, color=t["ink2"], fontsize=10.5, va="top")
    fig.text(0.015, 0.02, SOURCE_NOTE, color=t["muted"], fontsize=8, va="bottom")
    return fig, axes


def save(fig, name, mode):
    suffix = "" if mode == "light" else "_dark"
    fig.savefig(OUT / f"{name}{suffix}.png", dpi=150, facecolor=fig.get_facecolor())
    plt.close(fig)


def rate_table(df, col):
    g = df.groupby(col, observed=True)["is_fraud"].agg(transactions="size", fraud="sum")
    g["rate"] = 100 * g["fraud"] / g["transactions"]
    return g


# --------------------------------------------------------------------------- charts
def chart_hour(df, t, mode, overall):
    g = rate_table(df, "hour").reindex(range(24))
    night = g.index <= 5
    fig, (ax,) = base_fig(
        t, (10, 4.6),
        "Every transaction between 00:00 and 05:59 is fraud",
        f"Fraud rate by hour of day. Night hours: 193 of 193 fraudulent; daytime runs at 2-4%.",
    )
    fig.subplots_adjust(left=0.06, right=0.98, top=0.80, bottom=0.17)
    colors = [t["orange"] if n else t["neutral"] for n in night]
    ax.bar(g.index, g["rate"], width=0.72, color=colors, edgecolor=t["surface"], linewidth=1)
    ax.axhline(overall, color=t["ink2"], linewidth=1)
    ax.text(23.6, overall + 2.5, f"All hours {overall:.1f}%", color=t["ink2"], fontsize=9, ha="right")
    ax.text(2.5, 104, "Night: 100%", color=t["ink"], fontsize=10, fontweight="bold", ha="center")
    ax.set_ylim(0, 115)
    ax.yaxis.set_major_locator(MultipleLocator(25))
    ax.yaxis.set_major_formatter(pct)
    ax.grid(axis="y", color=t["grid"], linewidth=0.8)
    ax.set_xticks(range(24), [f"{h:02d}" for h in range(24)])
    ax.set_xlim(-0.7, 23.7)
    ax.set_xlabel("Hour of day", color=t["muted"], fontsize=9)
    save(fig, "01_fraud_by_hour", mode)


def chart_amount(df, t, mode):
    bins = [0, 25, 50, 100, 200, 300, 1_000, 5_000, float("inf")]
    labels = ["0-25", "25-50", "50-100", "100-200", "200-300", "300-1k", "1k-5k", "5k+"]
    band = pd.cut(df["amount"], bins=bins, labels=labels)
    g = rate_table(df.assign(band=band), "band").reindex(labels)
    fig, (ax,) = base_fig(
        t, (10, 4.8),
        "Above 300, every transaction is fraud; micro-payments are the second hot spot",
        "Fraud rate by transaction amount. Legitimate spend never exceeds ~277; "
        "fraud splits into tiny 'card-testing' amounts and large cash-outs.",
    )
    fig.subplots_adjust(left=0.06, right=0.98, top=0.80, bottom=0.2)
    x = range(len(g))
    colors = [t["orange"] if r >= 10 else t["neutral"] for r in g["rate"]]
    ax.bar(x, g["rate"], width=0.66, color=colors, edgecolor=t["surface"], linewidth=1)
    for i, r in enumerate(g["rate"]):
        ax.text(i, r + 2.5, f"{r:.1f}%" if r < 100 else "100%", ha="center",
                color=t["ink"] if r >= 10 else t["ink2"], fontsize=9.5,
                fontweight="bold" if r >= 10 else "normal")
    ax.set_xticks(list(x), [f"{lab}\n{n:,} txns" for lab, n in zip(labels, g["transactions"])])
    ax.set_ylim(0, 112)
    ax.yaxis.set_major_locator(MultipleLocator(25))
    ax.yaxis.set_major_formatter(pct)
    ax.grid(axis="y", color=t["grid"], linewidth=0.8)
    ax.set_xlabel("Amount band (local currency)", color=t["muted"], fontsize=9)
    save(fig, "02_fraud_by_amount", mode)


def chart_country(df, t, mode, overall):
    g = rate_table(df, "country").sort_values("rate")
    fig, (ax,) = base_fig(
        t, (10, 4.2),
        "Nigeria (NG) is 100% fraud; every other market sits below average",
        "Fraud rate by country. NG has only 100 transactions, all fraudulent.",
    )
    fig.subplots_adjust(left=0.13, right=0.95, top=0.78, bottom=0.12)
    colors = [t["orange"] if c == "NG" else t["neutral"] for c in g.index]
    ax.barh(g.index, g["rate"], height=0.62, color=colors, edgecolor=t["surface"], linewidth=1)
    for y, (c, row) in enumerate(g.iterrows()):
        x = max(row["rate"], overall) + 1.2  # keep labels clear of the reference line
        ax.text(x, y, f"{row['rate']:.1f}%", va="center", fontsize=9.5,
                color=t["ink"] if c == "NG" else t["ink2"],
                fontweight="bold" if c == "NG" else "normal")
    ax.set_yticks(range(len(g)), [f"{c}  ({n:,})" for c, n in zip(g.index, g["transactions"])])
    ax.tick_params(axis="y", colors=t["ink2"], labelsize=9.5)
    ax.axvline(overall, color=t["ink2"], linewidth=1)
    ax.text(overall + 1, len(g) - 0.45, f"Overall {overall:.1f}%", color=t["ink2"], fontsize=9)
    ax.set_xlim(0, 110)
    ax.xaxis.set_major_locator(MultipleLocator(25))
    ax.xaxis.set_major_formatter(pct)
    ax.grid(axis="x", color=t["grid"], linewidth=0.8)
    ax.spines["bottom"].set_visible(False)
    save(fig, "03_fraud_by_country", mode)


def chart_risk(df, t, mode):
    legit, fraud = df[df.is_fraud == 0], df[df.is_fraud == 1]
    fig, (ax,) = base_fig(
        t, (10, 6.2),
        "Risk scores split the classes perfectly: a target-leakage warning",
        "Device vs IP risk score. All legitimate rows score < 0.30, all fraud >= 0.70; nothing in between.",
    )
    fig.subplots_adjust(left=0.08, right=0.97, top=0.85, bottom=0.12)
    ax.text(0.5, 0.5, "No transaction scores\nbetween 0.30 and 0.70\non either axis", ha="center",
            va="center", color=t["ink2"], fontsize=10.5, linespacing=1.5)
    ax.scatter(legit.device_risk_score, legit.ip_risk_score, s=9, color=t["blue"], alpha=0.45,
               linewidths=0, label=f"Legitimate ({len(legit):,})")
    ax.scatter(fraud.device_risk_score, fraud.ip_risk_score, s=14, color=t["orange"], alpha=0.75,
               edgecolors=t["surface"], linewidths=0.4, label=f"Fraud ({len(fraud):,})")
    ax.set_xlim(0, 1)
    ax.set_ylim(0, 1)
    ax.set_xlabel("Device risk score", color=t["muted"], fontsize=9)
    ax.set_ylabel("IP risk score", color=t["muted"], fontsize=9)
    ax.spines["left"].set_visible(True)
    ax.spines["left"].set_color(t["axis"])
    ax.grid(color=t["grid"], linewidth=0.8)
    leg = ax.legend(loc="upper left", frameon=False, fontsize=9.5, markerscale=2.2)
    for txt in leg.get_texts():
        txt.set_color(t["ink2"])
    for handle in leg.legend_handles:
        handle.set_alpha(1)
    save(fig, "04_risk_score_separation", mode)


def chart_segments(df, t, mode, overall):
    fig, axes = base_fig(
        t, (10, 4.2),
        "Transaction type and merchant category barely move the needle",
        f"Fraud rate by segment. Every segment is within 0.6 pts of the {overall:.1f}% average: weak predictors.",
        ncols=2,
    )
    fig.subplots_adjust(left=0.1, right=0.97, top=0.74, bottom=0.12, wspace=0.45)
    for ax, col, name in zip(axes, ["transaction_type", "merchant_category"],
                             ["Transaction type", "Merchant category"]):
        g = rate_table(df, col).sort_values("rate")
        ax.barh(g.index, g["rate"], height=0.6, color=t["blue"], edgecolor=t["surface"], linewidth=1)
        for y, r in enumerate(g["rate"]):
            ax.text(max(r, overall) + 0.15, y, f"{r:.1f}%", va="center", fontsize=9, color=t["ink2"])
        ax.axvline(overall, color=t["ink2"], linewidth=1)
        ax.text(overall + 0.1, len(g) - 0.45, f"Avg {overall:.1f}%", color=t["ink2"], fontsize=8.5)
        ax.set_xlim(0, 7)
        ax.xaxis.set_major_locator(MultipleLocator(2))
        ax.xaxis.set_major_formatter(pct)
        ax.grid(axis="x", color=t["grid"], linewidth=0.8)
        ax.spines["bottom"].set_visible(False)
        ax.tick_params(axis="y", colors=t["ink2"], labelsize=9.5)
        ax.set_title(name, loc="left", color=t["ink"], fontsize=10.5, fontweight="bold", pad=8)
    save(fig, "05_fraud_by_segment", mode)


def main():
    OUT.mkdir(exist_ok=True)
    df = pd.read_csv(DATA)
    overall = 100 * df.is_fraud.mean()
    for mode, t in THEMES.items():
        chart_hour(df, t, mode, overall)
        chart_amount(df, t, mode)
        chart_country(df, t, mode, overall)
        chart_risk(df, t, mode)
        chart_segments(df, t, mode, overall)
    print(f"Charts written to {OUT}")


if __name__ == "__main__":
    main()
