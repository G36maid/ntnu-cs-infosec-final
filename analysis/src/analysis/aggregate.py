from __future__ import annotations

import csv
import json
from dataclasses import dataclass
from pathlib import Path

from harness.config import (
    AUDIT_JSON,
    BASIS_VALUES,
    CHAINS,
    DEFENSES,
    EFFECTS,
    MATRIX_CELLS,
    MATRIX_COLUMNS,
    MEASURED_FRAGMENTS_DIR,
    STATUS_VALUES,
    DEFENSES_BY_ID,
    CHAINS_BY_ID,
    glibc_label_for,
    qemu_commit_for,
)
from harness.audit import version_satisfies


@dataclass
class MeasuredCell:
    runs: int = 0
    escaped: int = 0
    blocked: int = 0
    crashed: int = 0
    error: int = 0
    mean_s: float = 0.0
    glibc: str = ""

    def as_dict(self) -> dict:
        return {
            "runs": str(self.runs),
            "escaped": str(self.escaped),
            "blocked": str(self.blocked),
            "crashed": str(self.crashed),
            "error": str(self.error),
            "mean_s": f"{self.mean_s:.1f}" if self.runs else "",
        }


def load_measured() -> dict[tuple[str, str], MeasuredCell]:
    stats: dict[tuple[str, str], MeasuredCell] = {}
    if not MEASURED_FRAGMENTS_DIR.is_dir():
        return stats
    for path in sorted(MEASURED_FRAGMENTS_DIR.glob("*.jsonl")):
        for line in path.read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if not line:
                continue
            try:
                rec = json.loads(line)
            except json.JSONDecodeError:
                continue
            chain = rec.get("chain")
            config = rec.get("config")
            outcome = rec.get("outcome")
            if not chain or not config or not outcome:
                continue
            if rec.get("matrix_stage") not in (None, "s1", 1, "stage1"):
                continue
            if rec.get("in_matrix_window") is False:
                continue
            key = (chain, config)
            cell = stats.setdefault(key, MeasuredCell())
            if outcome in ("escaped", "blocked", "crashed", "error"):
                setattr(cell, outcome, getattr(cell, outcome) + 1)
            cell.runs += 1
            if not cell.glibc:
                cell.glibc = rec.get("glibc", "")
            dur = rec.get("duration_s")
            if isinstance(dur, (int, float)):
                cell.mean_s += dur
    for cell in stats.values():
        if cell.runs:
            cell.mean_s /= cell.runs
    return stats


@dataclass
class MatrixRow:
    chain: str
    config: str
    qemu_commit: str
    glibc: str
    status: str
    defense_effect: str
    basis: str
    runs: str = ""
    escaped: str = ""
    blocked: str = ""
    crashed: str = ""
    error: str = ""
    mean_s: str = ""
    notes: str = ""

    def to_dict(self) -> dict:
        return {
            "chain": self.chain,
            "config": self.config,
            "qemu_commit": self.qemu_commit,
            "glibc": self.glibc,
            "status": self.status,
            "defense_effect": self.defense_effect,
            "basis": self.basis,
            "runs": self.runs,
            "escaped": self.escaped,
            "blocked": self.blocked,
            "crashed": self.crashed,
            "error": self.error,
            "mean_s": self.mean_s,
            "notes": self.notes,
        }


def read_audit(path: Path | None = None) -> dict | None:
    audit_path = path or AUDIT_JSON
    if not audit_path.is_file():
        return None
    try:
        data = json.loads(audit_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return None
    return data if data.get("host") and data.get("qemu") else None


def audit_glibc(audit: dict | None) -> str | None:
    if not audit:
        return None
    return audit["host"].get("glibc")


def audit_qemu_version(audit: dict | None) -> str | None:
    if not audit:
        return None
    return audit["qemu"].get("version")


def audit_vmscape(audit: dict | None) -> str | None:
    if not audit:
        return None
    return audit["host"].get("vmscape")


def resolve_status(chain_id: str, defense_id: str, audit: dict | None) -> str:
    if CHAINS_BY_ID[chain_id].chain_id not in DEFENSES_BY_ID[defense_id].applies_to:
        return "n/a"
    if defense_id == "patched":
        chain = CHAINS_BY_ID[chain_id]
        if chain.patched_version and version_satisfies(audit_qemu_version(audit), chain.patched_version):
            return "audit-verified"
    if defense_id == "vmscape-ibpb":
        vmscape = audit_vmscape(audit)
        if vmscape and "IBPB" in vmscape:
            return "audit-verified"
    return "pending"


def resolve_basis(defense_id: str, audit: dict | None) -> str:
    if defense_id == "vmscape-ibpb":
        vmscape = audit_vmscape(audit)
        if vmscape and "IBPB" in vmscape:
            return "host-verified"
    return "literature-verified"


def build_rows(audit: dict | None = None) -> list[MatrixRow]:
    cells = {(cell.chain_id, cell.defense_id): cell for cell in MATRIX_CELLS}
    host_glibc = audit_glibc(audit)
    measured = load_measured()
    rows: list[MatrixRow] = []
    for chain in CHAINS:
        for defense in DEFENSES:
            cell = cells[(chain.chain_id, defense.defense_id)]
            m = measured.get((chain.chain_id, defense.defense_id))
            status = resolve_status(chain.chain_id, defense.defense_id, audit)
            if m and m.runs:
                status = "measured"
            glibc = glibc_label_for(defense, host_glibc)
            if defense.defense_id == "glibc-pinned" and m and m.runs and m.glibc:
                # the pinned axis records the runtime (container) glibc, not the host's
                glibc = f"{m.glibc} (pinned container)"
            rows.append(
                MatrixRow(
                    chain=chain.chain_id,
                    config=defense.defense_id,
                    qemu_commit=qemu_commit_for(chain, defense),
                    glibc=glibc,
                    status=status,
                    defense_effect=cell.defense_effect,
                    basis=resolve_basis(defense.defense_id, audit),
                    **(m.as_dict() if m and m.runs else {}),
                    notes=cell.notes,
                )
            )
    return rows


def write_matrix(rows: list[MatrixRow], path: Path) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(MATRIX_COLUMNS))
        writer.writeheader()
        for row in rows:
            writer.writerow(row.to_dict())
    return path


def read_matrix(path: Path) -> list[dict]:
    with path.open(encoding="utf-8") as handle:
        return list(csv.DictReader(handle))


@dataclass
class ValidationReport:
    path: Path
    columns_ok: bool
    expected_cells: int
    rows: int
    missing_cells: list[str]
    extra_cells: list[str]
    invalid_effects: list[str]
    invalid_basis: list[str]
    invalid_status: list[str]
    valid: bool

    def summary(self) -> str:
        lines = [
            f"matrix: {self.path}",
            f"columns_ok: {self.columns_ok}",
            f"rows: {self.rows}/{self.expected_cells}",
        ]
        for label, items in (
            ("missing", self.missing_cells),
            ("extra", self.extra_cells),
            ("invalid_effect", self.invalid_effects),
            ("invalid_basis", self.invalid_basis),
            ("invalid_status", self.invalid_status),
        ):
            if items:
                lines.append(f"{label}: {', '.join(items)}")
        lines.append(f"valid: {self.valid}")
        return "\n".join(lines)


def validate_matrix(path: Path) -> ValidationReport:
    rows = read_matrix(path)
    columns = list(rows[0].keys()) if rows else []
    columns_ok = columns == list(MATRIX_COLUMNS)
    observed = {(row.get("chain", ""), row.get("config", "")) for row in rows}
    expected = {
        (chain.chain_id, defense.defense_id) for chain in CHAINS for defense in DEFENSES
    }
    missing = sorted(f"{chain}/{config}" for chain, config in expected - observed)
    extra = sorted(f"{chain}/{config}" for chain, config in observed - expected)
    invalid_effects = sorted(
        f"{row['chain']}/{row['config']}" for row in rows if row.get("defense_effect") not in EFFECTS
    )
    invalid_basis = sorted(
        f"{row['chain']}/{row['config']}" for row in rows if row.get("basis") not in BASIS_VALUES
    )
    invalid_status = sorted(
        f"{row['chain']}/{row['config']}" for row in rows if row.get("status") not in STATUS_VALUES
    )
    valid = (
        columns_ok
        and not missing
        and not extra
        and not invalid_effects
        and not invalid_basis
        and not invalid_status
    )
    return ValidationReport(
        path=path,
        columns_ok=columns_ok,
        expected_cells=len(expected),
        rows=len(rows),
        missing_cells=missing,
        extra_cells=extra,
        invalid_effects=invalid_effects,
        invalid_basis=invalid_basis,
        invalid_status=invalid_status,
        valid=valid,
    )


def aggregate(matrix_path: Path, audit_path: Path | None = None) -> Path:
    audit = read_audit(audit_path)
    rows = build_rows(audit)
    return write_matrix(rows, matrix_path)
