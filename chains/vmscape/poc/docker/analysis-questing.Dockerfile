FROM ubuntu:questing

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        build-essential bc bison flex libelf-dev libssl-dev pkg-config git python3 file rsync kmod \
    && rm -rf /var/lib/apt/lists/*
