#!/usr/bin/env bash
# Build QEMU pinned-builds against glibc 2.31 (ubuntu:20.04 container) for the
# glibc-pinned defense axis. One output dir per ref, mirroring env/scripts/build_qemu.sh
# layout (rootfs/usr/local + build-info.txt) so the existing runners' commit
# provenance lookup keeps working.
#
# usage: env/docker/build_glibc231_qemu.sh [ref ...]
#   refs default to the four unpatched chain pins.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
IMAGE="${IMAGE:-qemu-glibc231}"
JOBS="${QEMU_BUILD_JOBS:-4}"
OUTBASE="$ROOT/env/build"

REFS=("$@")
if (( ${#REFS[@]} == 0 )); then
  # unpatched sides of the four device chains (ref: local build-dir name)
  REFS=(1a02d1d0 ece40881 v10.2.0)
fi

echo "[glibc231] building image $IMAGE"
# host bridge networking is unavailable on this kernel: build with --network host.
# The QEMU *compile* container also uses --network host: QEMU's mkvenv needs PyPI
# (qemu.qmp, wheel) at configure time. Measurement runs never use the network
# (loopback-only discipline; they run directly on the host, outside docker).
docker build --network host -t "$IMAGE" -f "$ROOT/env/docker/glibc-pinned.Dockerfile" "$ROOT/env/docker" || exit 1
CONTAINER_GLIBC="$(docker run --rm --network none "$IMAGE" ldd --version | head -1 | awk '{print $NF}')"
CONTAINER_GCC="$(docker run --rm --network none "$IMAGE" gcc -dumpversion)"
echo "[glibc231] container glibc=$CONTAINER_GLIBC gcc=$CONTAINER_GCC"

build_one() {
  local ref="$1"
  local out="$OUTBASE/qemu-${ref}-glibc231"
  local srchost="$OUTBASE/qemu-${ref}/src"
  if [[ ! -d "$srchost" ]]; then
    echo "[glibc231] missing host src: $srchost" >&2
    return 1
  fi
  local commit
  commit="$(git -C "$srchost" rev-parse HEAD 2>/dev/null || echo "$ref")"
  mkdir -p "$out"
  if ! docker run --rm --network host --user "$(id -u):$(id -g)" \
      -v "$srchost:/qemu-src:ro" \
      -v "$out:/out" \
      -e JOBS="$JOBS" \
      "$IMAGE" bash -exc '
      glibc=$(ldd --version | head -1 | awk "{print \$NF}")
      echo "[glibc231] container glibc: $glibc"
      cp -a /qemu-src /out/src
      cd /out/src
      # host tree carries in-tree build artifacts (build/, pyvenv/) from the
      # host-configure pass; clean them. 1a02d1d0-era trees TRACK pyvenv/meson.build
      # (meson subdirs it), so restore it from git instead of deleting.
      rm -rf build .meson-submodule-direction-stamp
      if git ls-files --error-unmatch pyvenv/meson.build >/dev/null 2>&1; then
        git checkout -f -- pyvenv
      else
        rm -rf pyvenv
      fi
      make distclean >/dev/null 2>&1 || true
      ./configure --python=/usr/bin/python3 --target-list=x86_64-softmmu \
        --enable-kvm \
        --disable-docs --disable-werror \
        --disable-gtk --disable-sdl --disable-spice \
        --enable-slirp \
        --prefix=/out/rootfs/usr/local
      make -j"$JOBS"
      make install
      /out/rootfs/usr/local/bin/qemu-system-x86_64 --version
      for dev in edu virtio-snd-pci virtio-gpu-pci nvme e1000 virtio-9p-pci; do
        /out/rootfs/usr/local/bin/qemu-system-x86_64 -device "${dev},help" >/dev/null 2>&1 \
          && echo "device_${dev}=ok" || echo "device_${dev}=MISSING"
      done
      ' > "$out/build-glibc231.log" 2>&1; then
    echo "[glibc231] FAIL ref=$ref (log: $out/build-glibc231.log)"
    tail -20 "$out/build-glibc231.log"
    return 1
  fi
  {
    echo "qemu_ref=${ref}"
    echo "date=$(date -Iseconds)"
    echo "host=$(uname -mr) (docker runtime: ubuntu:20.04, glibc ${CONTAINER_GLIBC})"
    echo "gcc=${CONTAINER_GCC} (docker runtime: ubuntu:20.04)"
    echo "container_image=${IMAGE}"
    echo "glibc_pinned=${CONTAINER_GLIBC}"
    echo "qemu_commit=${commit}"
  } > "$out/build-info.txt"
  echo "[glibc231] OK  ref=$ref commit=$commit"
  return 0
}

pids=()
for ref in "${REFS[@]}"; do
  build_one "$ref" &
  pids+=($!)
done

fail=0
for p in "${pids[@]}"; do
  wait "$p" || fail=1
done
if [[ $fail -eq 0 ]]; then
  echo "[glibc231] all builds done ✅"
else
  echo "[glibc231] some builds FAILED"
fi
exit $fail
