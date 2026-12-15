from __future__ import annotations

from pathlib import Path

import matplotlib

matplotlib.use("Agg")

import matplotlib.pyplot as plt
from matplotlib.colors import ListedColormap
from matplotlib.patches import Patch

from .aggregate import read_matrix
from harness.config import (
    CHAINS,
    DEFENSES,
    EFFECT_BLOCKED,
    EFFECT_INEFFECTIVE,
    EFFECT_NOT_APPLICABLE,
    EFFECT_PARTIAL,
)

EFFECT_CODES = {
    EFFECT_BLOCKED: 0,
    EFFECT_PARTIAL: 1,
    EFFECT_INEFFECTIVE: 2,
    EFFECT_NOT_APPLICABLE: 3,
    "pending": 4,
}

EFFECT_COLORS = ["#2e7d32", "#f9a825", "#c62828", "#8d9aa5", "#ffffff"]
EFFECT_TEXT_COLORS = ["#ffffff", "#1a1a1a", "#ffffff", "#1a1a1a", "#8d9aa5"]
EFFECT_SHORT = {
    EFFECT_BLOCKED: "blocked",
    EFFECT_PARTIAL: "partial",
    EFFECT_INEFFECTIVE: "ineffective",
    EFFECT_NOT_APPLICABLE: "n/a",
    "pending": "○",
}
EFFECT_LEGEND = {
    EFFECT_BLOCKED: "blocked — defense stops the chain",
    EFFECT_PARTIAL: "partial-bypass-risk — constrains part of the chain; documented bypasses",
    EFFECT_INEFFECTIVE: "ineffective — defense does not stop this attack class",
    EFFECT_NOT_APPLICABLE: "not-applicable — defense has no surface in this chain",
    "pending": "pending — planned cell, unmeasured (glibc axis)",
}

FIGURE_WIDTH = 12.4
FIGURE_HEIGHT = 5.2
DPI = 200


def build_grid(rows: list[dict]) -> list[list[int]]:
    lookup = {(row["chain"], row["config"]): row for row in rows}
    grid = []
    for chain in CHAINS:
        row_codes = []
        for defense in DEFENSES:
            row = lookup[(chain.chain_id, defense.defense_id)]
            if row["status"] == "pending":
                row_codes.append(EFFECT_CODES["pending"])
            else:
                row_codes.append(EFFECT_CODES[row["defense_effect"]])
        grid.append(row_codes)
    return grid


def render(matrix_path: Path, out_dir: Path) -> list[Path]:
    rows = read_matrix(matrix_path)
    grid = build_grid(rows)
    out_dir.mkdir(parents=True, exist_ok=True)

    fig, ax = plt.subplots(figsize=(FIGURE_WIDTH, FIGURE_HEIGHT))
    image = ax.imshow(grid, cmap=ListedColormap(EFFECT_COLORS), vmin=-0.5, vmax=4.5, aspect="auto")

    ax.set_xticks(range(len(DEFENSES)))
    ax.set_xticklabels([defense.defense_id for defense in DEFENSES], fontsize=10)
    ax.set_yticks(range(len(CHAINS)))
    ax.set_yticklabels([chain.chain_id for chain in CHAINS], fontsize=10)
    ax.xaxis.set_ticks_position("top")
    ax.xaxis.set_label_position("top")
    ax.tick_params(length=0)
    for spine in ax.spines.values():
        spine.set_visible(False)

    for i in range(len(CHAINS)):
        for j in range(len(DEFENSES)):
            effect = list(EFFECT_CODES)[grid[i][j]]
            ax.text(
                j,
                i,
                EFFECT_SHORT[effect],
                ha="center",
                va="center",
                fontsize=9.5,
                color=EFFECT_TEXT_COLORS[grid[i][j]],
            )

    ax.set_title(
        "QEMU escape chains × defense layers — defense-boundary matrix",
        fontsize=13,
        fontweight="bold",
        pad=38,
    )

    handles = [Patch(facecolor=color, edgecolor="#555555", linewidth=0.8) for color in EFFECT_COLORS]
    ax.legend(
        handles,
        [EFFECT_LEGEND[effect] for effect in EFFECT_CODES],
        loc="upper center",
        bbox_to_anchor=(0.5, -0.06),
        ncol=2,
        frameon=False,
        fontsize=9.5,
        handlelength=1.4,
        handleheight=1.0,
        columnspacing=2.0,
    )

    fig.text(
        0.005,
        0.005,
        "Defense effects combine measured outcomes (18 cells, 2026-12-15, n=10 runs each) with literature-evidence cells; see the report's measured-results section.",
        fontsize=7.5,
        color="#555555",
        ha="left",
    )

    fig.tight_layout(rect=(0, 0.02, 1, 1))
    outputs = []
    for suffix in (".png", ".pdf"):
        path = out_dir / f"defense_matrix{suffix}"
        fig.savefig(path, dpi=DPI, bbox_inches="tight")
        outputs.append(path)
    plt.close(fig)
    return outputs
