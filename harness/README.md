# harness/ — Testing and defense audit framework (`uv` project)

Focused on host/QEMU defense auditing, config verification, and experiment
records (result aggregation and figure plotting live separately in
[`../analysis/`](../analysis/README.md)).

## Commands

```bash
cd harness
uv sync
uv run harness audit
uv run harness verify --chain virtio-gpu-vnc --config patched
uv run pytest -v
```

## Module responsibilities

| File | Responsibility |
| --- | --- |
| `src/harness/config.py` | Structure definitions for the 5 chains, 7 defense axes, and patch boundaries |
| `src/harness/audit.py` | Probes host KVM / glibc / sysfs `vmscape` and the QEMU binary (version, `libseccomp`, runtime `Seccomp: 2` + `NoNewPrivs: 1`, device support) |
| `src/harness/runner.py` | Non-destructive defense config verification and JSONL provenance records (written to `results/raw/`) |
| `src/harness/cli.py` | `audit` / `verify` / `run` subcommand entry points |
| `tests/test_harness.py` | Unit and local integration verification (`uv run pytest`) |
