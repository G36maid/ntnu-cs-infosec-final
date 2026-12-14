#!/usr/bin/env bash
# Build a pinned QEMU from source and smoke-test it.
# Usage: ./scripts/build_qemu.sh [QEMU_REF] [OUT_DIR]
#   QEMU_REF: tag/branch/commit (default v11.1.0). Chain pins land in
#   chains/<name>/README.md once each writeup is matched.
# Output: OUT_DIR/{rootfs,build-info.txt}; build-info.txt is the provenance
# record required by AGENTS.md (QEMU_REF, commit, date, tool versions).
set -euo pipefail

QEMU_REF="${1:-v11.1.0}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${2:-$ROOT/build/qemu-${QEMU_REF}}"
SRC="$OUT/src"
JOBS="$(nproc)"
CCACHE_DIR_DEFAULT="$OUT/ccache"

mkdir -p "$OUT"

# --- provenance record ---
BUILD_INFO="$OUT/build-info.txt"
record() { echo "$*" >> "$BUILD_INFO"; }
: > "$BUILD_INFO"
record "qemu_ref=${QEMU_REF}"
record "date=$(date -Iseconds)"
record "host=$(uname -mr)"
record "gcc=$(gcc -dumpversion)"

# --- ccache (optional but recommended for repeated pinned builds) ---
if command -v ccache >/dev/null 2>&1; then
  export CCACHE_DIR="${CCACHE_DIR:-$CCACHE_DIR_DEFAULT}"
  export PATH="/usr/lib/ccache/bin:$PATH"
  record "ccache_dir=${CCACHE_DIR}"
fi

# --- fetch pinned source ---
if [[ ! -d "$SRC/.git" ]]; then
  git clone --depth 1 --branch "$QEMU_REF" https://gitlab.com/qemu-project/qemu.git "$SRC"
else
  git -C "$SRC" fetch --depth 1 origin "$QEMU_REF" && git -C "$SRC" checkout -q FETCH_HEAD
fi
git -C "$SRC" submodule update --init --depth 1 roms/seabios roms/ipxe
QEMU_COMMIT="$(git -C "$SRC" rev-parse HEAD)"
record "qemu_commit=${QEMU_COMMIT}"
echo "[build_qemu] ref=${QEMU_REF} commit=${QEMU_COMMIT} out=${OUT}"

# --- configure: lean, headless, kvm + tcg, our target devices ---
CONF_ARGS=(
  --target-list=x86_64-softmmu
  --enable-kvm
  --disable-docs --disable-werror
  --disable-gtk --disable-sdl --disable-spice
  --enable-slirp
  --prefix="$OUT/rootfs/usr/local"
)
echo "[build_qemu] configure ${CONF_ARGS[*]}"
(cd "$SRC" && ./configure "${CONF_ARGS[@]}")

# --- build + install ---
make -C "$SRC" -j"$JOBS"
make -C "$SRC" install
QEMU_BIN="$OUT/rootfs/usr/local/bin/qemu-system-x86_64"
[[ -x "$QEMU_BIN" ]] || { echo "[build_qemu] ERROR: binary missing"; exit 1; }

# --- smoke test ---
echo "[build_qemu] smoke test"
"$QEMU_BIN" --version | tee -a "$BUILD_INFO"
"$QEMU_BIN" -accel help | sed 's/^/accel: /' | tee -a "$BUILD_INFO"
for DEV in edu virtio-snd-pci virtio-gpu-pci nvme e1000; do
  "$QEMU_BIN" -device "$DEV,help" >/dev/null 2>&1 && record "device_${DEV}=ok" || record "device_${DEV}=MISSING"
done
grep -q 'device_edu=ok' "$BUILD_INFO" || { echo "[build_qemu] ERROR: edu device missing"; exit 1; }

echo "[build_qemu] done ✅  binary: $QEMU_BIN"
echo "[build_qemu] provenance: $BUILD_INFO (commit into env/ when a matrix run uses it)"
