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
}

EFFECT_COLORS = ["#2e7d32", "#f9a825", "#c62828", "#8d9aa5"]
EFFECT_TEXT_COLORS = ["#ffffff", "#1a1a1a", "#ffffff", "#1a1a1a"]
EFFECT_SHORT = {
    EFFECT_BLOCKED: "blocked",
    EFFECT_PARTIAL: "partial",
    EFFECT_INEFFECTIVE: "ineffective",
    EFFECT_NOT_APPLICABLE: "n/a",
}
EFFECT_LEGEND = {
    EFFECT_BLOCKED: "blocked — defense stops the chain",
    EFFECT_PARTIAL: "partial-bypass-risk — constrains part of the chain; documented bypasses",
    EFFECT_INEFFECTIVE: "ineffective — defense does not stop this attack class",
    EFFECT_NOT_APPLICABLE: "not-applicable — defense has no surface in this chain",
}

FIGURE_WIDTH = 12.4
FIGURE_HEIGHT = 5.2
DPI = 200


def build_grid(rows: list[dict]) -> list[list[int]]:
    lookup = {(row["chain"], row["config"]): row["defense_effect"] for row in rows}
    return [
        [EFFECT_CODES[lookup[(chain.chain_id, defense.defense_id)]] for defense in DEFENSES]
        for chain in CHAINS
    ]


def render(matrix_path: Path, out_dir: Path) -> list[Path]:
    rows = read_matrix(matrix_path)
    grid = build_grid(rows)
    out_dir.mkdir(parents=True, exist_ok=True)

    fig, ax = plt.subplots(figsize=(FIGURE_WIDTH, FIGURE_HEIGHT))
    image = ax.imshow(grid, cmap=ListedColormap(EFFECT_COLORS), vmin=-0.5, vmax=3.5, aspect="auto")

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

    handles = [Patch(facecolor=color, edgecolor="none") for color in EFFECT_COLORS]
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
        "Evidence-grounded boundaries (literature/patch/host-verified) from docs/research/05 and chains/*/README.md; live reproduction runs pending.",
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
