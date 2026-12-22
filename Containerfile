# the full name: Podman without a short-name list asks or fails (#274)
FROM docker.io/library/debian:bookworm

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        live-build debootstrap squashfs-tools systemd git curl sudo ca-certificates rsync apt-utils \
        python3-pil fonts-dejavu-core && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /build
