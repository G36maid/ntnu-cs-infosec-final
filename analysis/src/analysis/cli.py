from __future__ import annotations

import argparse
from pathlib import Path

from harness.config import AUDIT_JSON, FIGURES_DIR, MATRIX_CSV

from .aggregate import aggregate, validate_matrix
from .visualize import render


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="analysis")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_agg = sub.add_parser("aggregate", help="rebuild or validate results/matrix.csv")
    p_agg.add_argument("--matrix", type=Path, default=MATRIX_CSV)
    p_agg.add_argument("--audit", type=Path, default=AUDIT_JSON)
    p_agg.add_argument("--validate", action="store_true")

    p_plot = sub.add_parser("plot", help="render defense-boundary heatmap (png + pdf)")
    p_plot.add_argument("--matrix", type=Path, default=MATRIX_CSV)
    p_plot.add_argument("--out-dir", type=Path, default=FIGURES_DIR)

    return parser


def cmd_aggregate(args: argparse.Namespace) -> int:
    if args.validate:
        report = validate_matrix(args.matrix)
        print(report.summary())
        return 0 if report.valid else 1
    written = aggregate(args.matrix, args.audit)
    report = validate_matrix(written)
    print(f"written: {written}")
    print(report.summary())
    return 0 if report.valid else 1


def cmd_plot(args: argparse.Namespace) -> int:
    outputs = render(args.matrix, args.out_dir)
    for path in outputs:
        print(f"written: {path}")
    return 0


COMMANDS = {
    "aggregate": cmd_aggregate,
    "plot": cmd_plot,
}


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    return COMMANDS[args.cmd](args)


if __name__ == "__main__":
    raise SystemExit(main())
