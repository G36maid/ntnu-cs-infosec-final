"""CLI entry point: `uv run harness run --chain X --config Y --runs 10`."""

from __future__ import annotations

import argparse
import sys

from .runner import run


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(prog="harness")
    sub = p.add_subparsers(dest="cmd", required=True)
    r = sub.add_parser("run", help="boot guest -> run PoC -> record outcome")
    r.add_argument("--chain", required=True,
                   choices=["edu-device", "virtio-snd", "nvme-dif", "vmscape"])
    r.add_argument("--config", required=True, help="defense config id (see env/configs/matrix.md)")
    r.add_argument("--runs", type=int, default=10)
    r.add_argument("--qemu-commit", default="unknown")
    r.add_argument("--out", default="results/raw", help="raw log dir (gitignored)")
    args = p.parse_args(argv)

    if args.cmd == "run":
        records = run(args.chain, args.config, args.runs, args.qemu_commit)
        out = sys.stdout
        for rec in records:
            print(rec.to_jsonl(), file=out)
        return 0
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
