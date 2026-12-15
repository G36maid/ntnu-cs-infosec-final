# glibc-pinned defense axis runtime + build image (debian:11, glibc 2.31)
# Pre-safe-linking (2.32) / pre-hook-removal (2.34) side of the heap-hardening axis.
# debian:11 chosen over ubuntu:20.04: QEMU 10.2+/11.x needs glib >=2.66 (focal ships 2.64);
# bullseye ships glibc 2.31 + glib 2.66 + gcc 10 + python 3.9.
# Build:  docker build -t qemu-glibc231 -f env/docker/glibc-pinned.Dockerfile env/docker
FROM debian:11

ENV DEBIAN_FRONTEND=noninteractive
ENV TZ=Asia/Taipei

# bullseye is past LTS: deb.debian.org still serves the main pool but the
# security mirror dropped bullseye packages (404s), so pin everything to
# archive.debian.org unconditionally
RUN echo 'deb http://archive.debian.org/debian bullseye main' > /etc/apt/sources.list \
    && echo 'deb http://archive.debian.org/debian-security bullseye-security main' >> /etc/apt/sources.list \
    && apt-get -o Acquire::Check-Valid-Until=false update

RUN apt-get -o Acquire::Check-Valid-Until=false install -y --no-install-recommends \
        build-essential binutils gdb git ca-certificates ninja-build pkg-config \
        libglib2.0-dev libpixman-1-dev libslirp-dev libasound2-dev \
        libfdt-dev device-tree-compiler \
        python3 python3-venv tzdata \
    && rm -rf /var/lib/apt/lists/*

# QEMU v11.1.0's meson requires GCC >=10.4 (bullseye ships 10.2); clang >=10.0 is
# the accepted alternative — bullseye clang-11 satisfies it. configure uses CC.
RUN apt-get -o Acquire::Check-Valid-Until=false update \
    && apt-get -o Acquire::Check-Valid-Until=false install -y --no-install-recommends clang-11 \
    && rm -rf /var/lib/apt/lists/*
ENV CC=clang-11

# QEMU's mkvenv needs tomli on Python <3.11; bullseye has no python3-tomli package,
# so bootstrap it via a throwaway venv into the py3.9 dist-packages
RUN /usr/bin/python3 -m venv /opt/bootv \
    && /opt/bootv/bin/pip install -q --no-cache-dir tomli \
    && mkdir -p /usr/local/lib/python3.9/dist-packages \
    && cp -r /opt/bootv/lib/python3.9/site-packages/tomli /opt/bootv/lib/python3.9/site-packages/tomli-*.dist-info \
        /usr/local/lib/python3.9/dist-packages/ \
    && rm -rf /opt/bootv

# bullseye's libfdt-dev ships no fdt.pc; QEMU's meson (10.2+) needs it to detect
# host libfdt (otherwise it fetches the dtc subproject from the network). Ship one.
RUN printf 'Name: fdt\nDescription: Flat Device Tree manipulation library\nVersion: 1.6.0\nLibs: -lfdt\nCflags: -I/usr/include\n' \
    > /usr/lib/x86_64-linux-gnu/pkgconfig/fdt.pc

# runtime sanity record (build-info provenance lives next to each qemu build)
RUN ldd --version | head -1 > /etc/glibc231-runtime.txt && cat /etc/glibc231-runtime.txt
