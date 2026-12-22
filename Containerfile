# the full name: Podman without a short-name list asks or fails (#274)
# The Debian the image is built from – the same as VERSION_CODENAME in os-release (tools/lb_config.sh checks it)
FROM docker.io/library/debian:trixie

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        live-build debootstrap squashfs-tools systemd git curl sudo ca-certificates rsync apt-utils \
        python3-pil fonts-dejavu-core && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /build
