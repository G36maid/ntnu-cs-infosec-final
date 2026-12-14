from __future__ import annotations

import argparse
from pathlib import Path

from .audit import audit, resolve_qemu
from .config import AUDIT_JSON, CHAINS, DEFENSES
from .runner import run, verify_all, write_jsonl, write_verifications


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="harness")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_audit = sub.add_parser("audit", help="probe host and local QEMU binary")
    p_audit.add_argument("--out", type=Path, default=AUDIT_JSON)
    p_audit.add_argument("--qemu", default=None)
    p_audit.add_argument("--stdout", action="store_true")

    p_verify = sub.add_parser("verify", help="validate QEMU defense flags, devices, and patch boundaries")
    p_verify.add_argument("--chain", choices=[chain.chain_id for chain in CHAINS], default=None)
    p_verify.add_argument("--config", choices=[defense.defense_id for defense in DEFENSES], default=None)
    p_verify.add_argument("--qemu", default=None)
    p_verify.add_argument("--out-dir", type=Path, default=None)

    p_run = sub.add_parser("run", help="record structured run provenance")
    p_run.add_argument("--chain", required=True, choices=[chain.chain_id for chain in CHAINS])
    p_run.add_argument("--config", required=True, choices=[defense.defense_id for defense in DEFENSES])
    p_run.add_argument("--runs", type=int, default=10)
    p_run.add_argument("--qemu-commit", default="unknown")
    p_run.add_argument("--out", type=Path, default=None)

    return parser


def cmd_audit(args: argparse.Namespace) -> int:
    report = audit(args.qemu)
    payload = report.to_json()
    if args.out is not None:
        args.out.parent.mkdir(parents=True, exist_ok=True)
        args.out.write_text(payload + "\n", encoding="utf-8")
    if args.stdout:
        print(payload)
        return 0
    qemu = report.qemu
    host = report.host
    print(f"host: kernel={host.kernel} glibc={host.glibc} kvm={host.kvm_dev_present}")
    print(f"host: vmscape={'present' if host.vmscape_sysfs_present else 'absent'} ({host.vmscape})")
    print(f"qemu: {qemu.binary}")
    print(f"qemu: version={qemu.version} seccomp_linked={qemu.seccomp_linked} sandbox_ok={qemu.sandbox_flags_accepted}")
    present = [name for name, ok in qemu.devices.items() if ok]
    absent = [name for name, ok in qemu.devices.items() if not ok]
    print(f"qemu: devices present={present or '[]'}")
    print(f"qemu: devices absent={absent or '[]'}")
    if args.out is not None:
        print(f"written: {args.out}")
    return 0


def cmd_verify(args: argparse.Namespace) -> int:
    chains = (args.chain,) if args.chain else tuple(chain.chain_id for chain in CHAINS)
    configs = (args.config,) if args.config else tuple(defense.defense_id for defense in DEFENSES)
    records = verify_all(chains, configs, args.qemu)
    for record in records:
        marks = " ".join(
            _mark(check["passed"], f"{check['name']}={check['detail']}") for check in record.checks
        )
        print(f"{record.chain:16s} {record.config:16s} {marks}")
    if args.out_dir is not None:
        written = write_verifications(records, args.out_dir)
        print(f"written: {written}")
    print(f"qemu: {resolve_qemu(args.qemu)}")
    return 0


def _mark(passed: bool | None, text: str) -> str:
    if passed is None:
        return f"[na  ] {text}"
    if passed:
        return f"[pass] {text}"
    return f"[FAIL] {text}"


def cmd_run(args: argparse.Namespace) -> int:
    records = run(args.chain, args.config, args.runs, args.qemu_commit)
    for record in records:
        print(record.to_jsonl())
    if args.out is not None:
        written = write_jsonl(records, args.out)
        print(f"written: {written}")
    return 0


COMMANDS = {
    "audit": cmd_audit,
    "verify": cmd_verify,
    "run": cmd_run,
}


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    return COMMANDS[args.cmd](args)


if __name__ == "__main__":
    raise SystemExit(main())
