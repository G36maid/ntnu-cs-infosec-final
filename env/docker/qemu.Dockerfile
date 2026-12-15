# 釘版 QEMU 建置（Docker）
# 用法: docker build -t qemu-pinned -f docker/qemu.Dockerfile --build-arg QEMU_REF=<commit> .
# TODO(shiraga): 對齊 writeup 使用的 QEMU 版本後鎖定 QEMU_REF 預設值

ARG QEMU_REF=v10.2.0
FROM ubuntu:24.04 AS build

ARG QEMU_REF

RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential git ca-certificates python3 python3-pip ninja-build \
        pkg-config libglib2.0-dev libpixman-1-dev libslirp-dev \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /src
RUN git clone --depth 1 --branch "${QEMU_REF}" https://gitlab.com/qemu-project/qemu.git .

RUN ./configure --target-list=x86_64-softmmu \
        --enable-kvm --enable-slirp \
        --disable-docs --disable-werror \
    && make -j"$(nproc)" && make install

FROM ubuntu:24.04
COPY --from=build /usr/local/bin/qemu-system-x86_64 /usr/local/bin/
# guest images 與 PoC 一律以 volume 掛載，不進 image
ENTRYPOINT ["qemu-system-x86_64"]

# NOTE: this image (ubuntu:24.04, glibc 2.39) is NOT the glibc-pinned defense-axis
# runtime — it cannot test the 2.32/2.34 boundary. The measured glibc-pinned cells
# use env/docker/glibc-pinned.Dockerfile (debian:11, glibc 2.31) + bin/qemu-glibc231;
# see env/configs/defenses.json "glibc-pinned".implementation.
