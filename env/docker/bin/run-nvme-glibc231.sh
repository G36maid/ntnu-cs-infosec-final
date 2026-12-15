#!/usr/bin/env bash
# glibc-pinned axis, nvme-dif chain: the oracle (drive_run.py) reads /proc/<qemu-pid>/mem,
# so the ENTIRE runner must execute inside the container pidns alongside the
# containerized glibc-2.31 QEMU. Repo mounted rw at /work; --network none (the nvme
# chain is loopback-only: unix socket serial + guest without netdev usage).
# usage: env/docker/bin/run-nvme-glibc231.sh [stage=a] [N=10]
set -euo pipefail
STAGE="${1:-a}"
N="${N:-10}"
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
AUDIO_GID="$(getent group audio | cut -d: -f3)"
exec docker run --rm -i --network none \
  --device /dev/kvm \
  --user "$(id -u):$(id -g)" --group-add "$AUDIO_GID" \
  -v "$ROOT:/work" \
  -e HOME=/tmp -e N="$N" -w /work \
  qemu-glibc231 \
  bash -c '
    export VQEMU_PINNED=/work/env/build/qemu-v11.1.0-glibc231/rootfs/usr/local/bin/qemu-system-x86_64
    cd /work
    exec chains/nvme-dif/poc/run.sh '"$STAGE"'
  '
