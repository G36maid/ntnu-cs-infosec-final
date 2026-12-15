#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
QEMU_REF="${1:-v11.1.0}"
OUT="${2:-$ROOT/build/qemu-${QEMU_REF}}"
SRC="$OUT/src"
JOBS="${QEMU_BUILD_JOBS:-$(nproc)}"
BUILD_INFO="$OUT/build-info.txt"
CONF_ARGS=(
  --target-list=x86_64-softmmu
  --enable-kvm
  --disable-docs --disable-werror
  --disable-gtk --disable-sdl --disable-spice
  --enable-slirp
  --prefix="$OUT/rootfs/usr/local"
)
QEMU_BIN="$OUT/rootfs/usr/local/bin/qemu-system-x86_64"
SMOKE_DEVICES=(edu virtio-snd-pci virtio-gpu-pci nvme e1000)

usage() {
  echo "usage: $0 [QEMU_REF=v11.1.0] [OUT_DIR=$ROOT/build/qemu-<ref>]" >&2
  exit "${1:-0}"
}

record() { echo "$*" >> "$BUILD_INFO"; }

init_provenance() {
  : > "$BUILD_INFO"
  record "qemu_ref=${QEMU_REF}"
  record "date=$(date -Iseconds)"
  record "host=$(uname -mr)"
  record "gcc=$(gcc -dumpversion)"
}

setup_ccache() {
  if command -v ccache >/dev/null 2>&1; then
    export CCACHE_DIR="${CCACHE_DIR:-$OUT/ccache}"
    export PATH="/usr/lib/ccache/bin:$PATH"
    record "ccache_dir=${CCACHE_DIR}"
  fi
}

fetch_source() {
  if [[ ! -d "$SRC/.git" ]]; then
    if ! git clone --depth 1 --branch "$QEMU_REF" https://gitlab.com/qemu-project/qemu.git "$SRC" 2>/dev/null; then
      echo "[build_qemu] ref is not a tag/branch, fetching as raw ref (use QEMU_FETCH_ARGS for --shallow-since etc.)"
      git init -q "$SRC"
      git -C "$SRC" remote add origin https://gitlab.com/qemu-project/qemu.git
      git -C "$SRC" fetch -q ${QEMU_FETCH_ARGS:-} --depth 1 origin "$QEMU_REF"
      git -C "$SRC" checkout -q FETCH_HEAD
    fi
  else
    git -C "$SRC" fetch --depth 1 origin "$QEMU_REF" || \
      git -C "$SRC" fetch -q ${QEMU_FETCH_ARGS:-} --depth 1 origin "$QEMU_REF"
    git -C "$SRC" checkout -q FETCH_HEAD
  fi
  git -C "$SRC" submodule update --init --depth 1 roms/seabios roms/ipxe
  local commit
  commit="$(git -C "$SRC" rev-parse HEAD)"
  record "qemu_commit=${commit}"
  echo "[build_qemu] ref=${QEMU_REF} commit=${commit} out=${OUT}"
}

configure() {
  echo "[build_qemu] configure ${CONF_ARGS[*]}"
  (cd "$SRC" && ./configure "${CONF_ARGS[@]}")
}

build_install() {
  make -C "$SRC" -j"$JOBS"
  make -C "$SRC" install
  [[ -x "$QEMU_BIN" ]] || { echo "[build_qemu] ERROR: binary missing: $QEMU_BIN"; exit 1; }
}

smoke_test() {
  echo "[build_qemu] smoke test"
  "$QEMU_BIN" --version | tee -a "$BUILD_INFO"
  "$QEMU_BIN" -accel help | sed 's/^/accel: /' | tee -a "$BUILD_INFO"
  local dev ok_any=false
  for dev in "${SMOKE_DEVICES[@]}"; do
    if "$QEMU_BIN" -device "${dev},help" >/dev/null 2>&1; then
      record "device_${dev}=ok"
      if [[ "$dev" == edu ]]; then ok_any=true; fi
    else
      record "device_${dev}=MISSING"
    fi
  done
  if [[ "$ok_any" != true ]]; then
    echo "[build_qemu] ERROR: edu device missing"
    exit 1
  fi
}

main() {
  if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    usage 0
  fi
  mkdir -p "$OUT"
  init_provenance
  setup_ccache
  fetch_source
  configure
  build_install
  smoke_test
  echo "[build_qemu] done ✅  binary: $QEMU_BIN"
  echo "[build_qemu] provenance: $BUILD_INFO (commit into env/ when a matrix run uses it)"
}

main "$@"
