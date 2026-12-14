# analysis/ — Matrix aggregation and visualization package (`uv` project)

Reuses the structure definitions from [`../harness/`](../harness/README.md);
aggregates defense audits and experiment records into `results/matrix.csv`
and renders the defense-boundary heatmap used in the paper and slides.

## Commands

```bash
cd analysis
uv sync
uv run analysis aggregate
uv run analysis plot
uv run pytest -v
```

## Module responsibilities

| File | Responsibility |
| --- | --- |
| `src/analysis/aggregate.py` | Generates and validates the 5×7 (35-row) `results/matrix.csv` |
| `src/analysis/visualize.py` | Plots `results/figures/defense_matrix.{png,pdf}` with `matplotlib` |
| `src/analysis/cli.py` | `aggregate` / `plot` subcommand entry points |
| `tests/test_analysis.py` | End-to-end aggregation and figure output verification (`uv run pytest`) |
