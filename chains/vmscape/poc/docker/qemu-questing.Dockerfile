FROM ubuntu:questing

COPY vmscape/guest/qemu/qemu-system-common_10.0.2+ds-1ubuntu2_amd64.deb /tmp/
COPY vmscape/guest/qemu/qemu-system-x86_10.0.2+ds-1ubuntu2_amd64.deb /tmp/
COPY vmscape/guest/qemu/qemu-system-data_10.0.2+ds-1ubuntu2_all.deb /tmp/
COPY vmscape/guest/qemu/qemu-utils_10.0.2+ds-1ubuntu2_amd64.deb /tmp/

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        /tmp/qemu-system-common_10.0.2+ds-1ubuntu2_amd64.deb \
        /tmp/qemu-system-x86_10.0.2+ds-1ubuntu2_amd64.deb \
        /tmp/qemu-system-data_10.0.2+ds-1ubuntu2_all.deb \
        /tmp/qemu-utils_10.0.2+ds-1ubuntu2_amd64.deb \
    && rm -rf /var/lib/apt/lists/* /tmp/*.deb
