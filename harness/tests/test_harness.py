from __future__ import annotations

import ast
import json
import tokenize
from pathlib import Path

from harness.audit import audit, audit_qemu, version_satisfies
from harness.cli import build_parser
from harness.config import CHAINS, DEFENSES, MATRIX_CELLS
from harness.runner import verify_all, write_verifications

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFENSES_JSON = REPO_ROOT / "env" / "configs" / "defenses.json"


def test_chains_and_defenses_complete() -> None:
    assert len(CHAINS) == 5
    assert len(DEFENSES) == 7
    assert len(MATRIX_CELLS) == len(CHAINS) * len(DEFENSES)


def test_version_satisfies() -> None:
    assert version_satisfies("11.1.0", "11.0.0") is True
    assert version_satisfies("10.2.1", "11.0.0") is False
    assert version_satisfies(None, "11.0.0") is None


def test_cli_subcommands_focused_on_harness() -> None:
    parser = build_parser()
    args = parser.parse_args(["audit", "--stdout"])
    assert args.cmd == "audit"
    assert args.stdout is True


def test_audit_local_host_and_qemu() -> None:
    report = audit()
    parsed = json.loads(report.to_json())
    assert parsed["host"]["kvm_dev_present"] is True
    assert parsed["host"]["vmscape_sysfs_present"] is True
    assert parsed["qemu"]["exists"] is True
    assert parsed["qemu"]["seccomp_linked"] is True
    assert parsed["qemu"]["sandbox_flags_accepted"] is True
    assert parsed["qemu"]["devices"]["edu"] is True
    assert parsed["qemu"]["devices"]["vhost-user-snd"] is True
    assert isinstance(parsed["qemu"]["devices"]["virtio-snd-pci"], bool)
    assert parsed["qemu"]["devices"]["nvme"] is True
    assert parsed["qemu"]["devices"]["virtio-gpu-pci"] is True
    assert parsed["qemu"]["devices"]["e1000"] is True


def test_verify_all_single_cell() -> None:
    records = verify_all(("virtio-gpu-vnc",), ("patched",))
    assert len(records) == 1
    assert records[0].chain == "virtio-gpu-vnc"
    assert records[0].config == "patched"
    assert all(check["passed"] is not False for check in records[0].checks)


def test_defenses_json_parses_and_chain_ids_match_config() -> None:
    assert DEFENSES_JSON.is_file()
    data = json.loads(DEFENSES_JSON.read_text(encoding="utf-8"))
    assert data["schema_version"] == 1
    json_chain_ids = set(data["chains"].keys())
    assert json_chain_ids == {chain.chain_id for chain in CHAINS}
    for chain in CHAINS:
        entry = data["chains"][chain.chain_id]
        assert entry["attack_class"]
        assert "patched_boundary" in entry
        assert set(entry["matrix"].keys()) == set(data["defenses"].keys())


def test_audit_qemu_missing_binary_is_graceful() -> None:
    result = audit_qemu("/nonexistent/qemu-binary")
    assert result.exists is False
    assert result.version is None
    assert result.version_raw is None
    assert result.sha256 is None
    assert result.seccomp_linked is False
    assert result.sandbox_supported is False
    assert result.sandbox_flags_accepted is False
    assert all(flag is False for flag in result.devices.values())


def test_write_verifications_produces_valid_jsonl(tmp_path: Path) -> None:
    records = verify_all(("edu-device",), ("baseline",))
    path = write_verifications(records, tmp_path)
    assert path.parent == tmp_path
    lines = path.read_text(encoding="utf-8").splitlines()
    assert len(lines) == len(records)
    parsed = [json.loads(line) for line in lines]
    assert parsed[0]["chain"] == "edu-device"
    assert parsed[0]["config"] == "baseline"
    assert isinstance(parsed[0]["checks"], list)
    assert "record_id" in parsed[0]
    assert "provenance" in parsed[0]


def collect_python_files() -> list[Path]:
    targets = []
    for base in (REPO_ROOT / "harness" / "src", REPO_ROOT / "harness" / "tests"):
        targets.extend(sorted(base.rglob("*.py")))
    return [path for path in targets if "__pycache__" not in path.parts]


def test_no_comments_or_docstrings_in_harness_python() -> None:
    for path in collect_python_files():
        source = path.read_text(encoding="utf-8")
        tokens = list(tokenize.generate_tokens(iter(source.splitlines(True)).__next__))
        comments = [token for token in tokens if token.type == tokenize.COMMENT]
        assert not comments, f"comment tokens in {path}: {comments}"
        tree = ast.parse(source)
        for node in ast.walk(tree):
            if isinstance(node, (ast.Module, ast.ClassDef, ast.FunctionDef, ast.AsyncFunctionDef)):
                body = node.body
                if body and isinstance(body[0], ast.Expr) and isinstance(body[0].value, ast.Constant):
                    if isinstance(body[0].value.value, str):
                        raise AssertionError(f"docstring in {path}")
