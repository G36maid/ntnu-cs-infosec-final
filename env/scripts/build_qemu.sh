#!/usr/bin/env bash
# 建置釘版 QEMU（本機或 Docker 內執行皆可）
# 用法: ./scripts/build_qemu.sh [QEMU_REF] [OUTPUT_DIR]
# 負責: shiraga
set -euo pipefail

QEMU_REF="${1:-v10.2.0}"
OUT="${2:-$(pwd)/../build/qemu-${QEMU_REF}}"

echo "[build_qemu] ref=${QEMU_REF} out=${OUT}"
mkdir -p "${OUT}"

# TODO(shiraga):
#  1. git clone --depth 1 --branch "${QEMU_REF}" https://gitlab.com/qemu-project/qemu.git
#  2. 記錄 commit hash 到 ${OUT}/build-info.txt（QEMU_REF、commit、日期、gcc 版本）
#  3. ./configure --target-list=x86_64-softmmu --enable-kvm --disable-docs --disable-werror
#  4. make -j"$(nproc)" && make install DESTDIR="${OUT}/rootfs"
#  5. 驗證: ${OUT}/rootfs/usr/local/bin/qemu-system-x86_64 --version

echo "[build_qemu] TODO: implement steps above (see AGENTS.md 紀錄要求)"
exit 1
