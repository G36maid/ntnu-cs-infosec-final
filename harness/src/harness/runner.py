"""Runner: boot guest -> run PoC -> record outcome, n times.

Outcome taxonomy: escaped | blocked | crashed | error
(definitions in harness/README.md). Raw per-run logs go to results/raw/
(gitignored); summaries go to results/matrix.csv.
"""

from __future__ import annotations

import dataclasses
import time
import uuid
from pathlib import Path


@dataclasses.dataclass
class RunRecord:
    run_id: str
    chain: str
    config: str
    qemu_commit: str
    glibc: str
    guest_image_hash: str
    started_at: float
    duration_s: float
    outcome: str  # escaped | blocked | crashed | error
    evidence_path: str | None

    def to_jsonl(self) -> str:
        import json

        return json.dumps(dataclasses.asdict(self), ensure_ascii=False)


def run_once(chain: str, config: str, qemu_commit: str) -> RunRecord:
    """Execute one reproduction attempt. TODO(10-chan): implement per-chain plugin."""
    started = time.time()
    # 1. boot guest under defense `config` (qemu-system-x86_64 ...)
    # 2. run the chain's PoC inside the guest
    # 3. classify outcome: escaped / blocked / crashed / error
    outcome = "error"  # scaffold: no plugins yet
    return RunRecord(
        run_id=uuid.uuid4().hex[:12],
        chain=chain,
        config=config,
        qemu_commit=qemu_commit,
        glibc="unknown",
        guest_image_hash="unknown",
        started_at=started,
        duration_s=round(time.time() - started, 3),
        outcome=outcome,
        evidence_path=None,
    )


def run(chain: str, config: str, runs: int = 10, qemu_commit: str = "unknown") -> list[RunRecord]:
    return [run_once(chain, config, qemu_commit) for _ in range(runs)]
