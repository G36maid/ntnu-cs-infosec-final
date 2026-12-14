from __future__ import annotations

import ast
import tokenize
from pathlib import Path

from analysis.aggregate import aggregate, validate_matrix
from analysis.cli import build_parser
from analysis.visualize import render

REPO_ROOT = Path(__file__).resolve().parents[2]
MATRIX_CSV = REPO_ROOT / "results" / "matrix.csv"


def test_cli_subcommands() -> None:
    parser = build_parser()
    args = parser.parse_args(["plot"])
    assert args.cmd == "plot"


def test_aggregate_and_plot_end_to_end(tmp_path: Path) -> None:
    matrix_path = tmp_path / "matrix.csv"
    written = aggregate(matrix_path, audit_path=None)
    report = validate_matrix(written)
    assert report.valid is True
    assert report.rows == 35
    outputs = render(written, tmp_path / "figures")
    assert len(outputs) == 2
    assert all(path.is_file() and path.stat().st_size > 1024 for path in outputs)


def test_validate_matrix_on_committed_results() -> None:
    assert MATRIX_CSV.is_file()
    report = validate_matrix(MATRIX_CSV)
    assert report.valid is True
    assert report.rows == 35
    assert report.expected_cells == 35
    assert report.columns_ok is True
    assert report.missing_cells == []
    assert report.extra_cells == []
    assert report.invalid_effects == []
    assert report.invalid_basis == []
    assert report.invalid_status == []


def collect_python_files() -> list[Path]:
    targets = []
    for base in (REPO_ROOT / "analysis" / "src", REPO_ROOT / "analysis" / "tests"):
        targets.extend(sorted(base.rglob("*.py")))
    return [path for path in targets if "__pycache__" not in path.parts]


def test_no_comments_or_docstrings_in_analysis_python() -> None:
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
