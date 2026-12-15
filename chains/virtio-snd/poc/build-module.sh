#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
KD="$ROOT/env/build/alpine-kernel-6.12.121"
KDVER=6.12.121-0-virt
POCDIR="$(cd "$(dirname "$0")" && pwd)"
MIRROR="https://dl-cdn.alpinelinux.org/alpine/v3.22/main/x86_64"

mkdir -p "$KD"
cd "$KD"
for f in linux-virt-6.12.121-r0.apk linux-virt-dev-6.12.121-r0.apk busybox-static-1.37.0-r21.apk; do
    if [[ ! -f "$f" ]]; then
        curl -sfLO "$MIRROR/$f"
    fi
    d="x-${f%.apk}"
    if [[ ! -d "$d" ]]; then
        mkdir -p "$d"
        tar -xzf "$f" -C "$d"
    fi
done

HSRC="$KD/x-linux-virt-dev-6.12.121-r0/usr/src/linux-headers-$KDVER"
if [[ ! -f "$HSRC/.config" ]]; then
    cp "$KD/x-linux-virt-6.12.121-r0/boot/config-$KDVER" "$HSRC/.config"
    sed -i \
        -e 's/^CONFIG_GCC_PLUGINS=y/# CONFIG_GCC_PLUGINS is not set/' \
        -e '/^CONFIG_STACKLEAK/d' \
        -e '/^CONFIG_LATENT_ENTROPY/d' \
        -e '/^CONFIG_GCC_PLUGIN/d' \
        "$HSRC/.config"
    if [[ -f "$HSRC/include/config/auto.conf" ]]; then
        sed -i \
            -e 's/^CONFIG_GCC_PLUGINS=y/# CONFIG_GCC_PLUGINS is not set/' \
            -e 's/^CONFIG_OBJTOOL=y/# CONFIG_OBJTOOL is not set/' \
            -e 's/^CONFIG_HAVE_OBJTOOL=y/# CONFIG_HAVE_OBJTOOL is not set/' \
            -e 's/^CONFIG_UNWINDER_ORC=y/# CONFIG_UNWINDER_ORC is not set/' \
            -e '/^CONFIG_GCC_PLUGIN/d' \
            "$HSRC/include/config/auto.conf"
    fi
    sed -i \
        -e 's/^CONFIG_OBJTOOL=y/# CONFIG_OBJTOOL is not set/' \
        -e 's/^CONFIG_HAVE_OBJTOOL=y/# CONFIG_HAVE_OBJTOOL is not set/' \
        -e 's/^CONFIG_UNWINDER_ORC=y/# CONFIG_UNWINDER_ORC is not set/' \
        "$HSRC/.config"
fi

if [[ ! -f "$KD/vmlinuz-virt" ]]; then
    cp "$KD/x-linux-virt-6.12.121-r0/boot/vmlinuz-virt" "$KD/vmlinuz-virt"
fi

make -C "$HSRC" M="$POCDIR" modules
test -f "$POCDIR/poc.ko"
echo "[build-module] ok: $POCDIR/poc.ko (kernel $KDVER)"
