#!/usr/bin/env bash
# Simple OS – rebuild the corrected installer translations (tools/calamares-l10n.py, #193) for the Calamares version
# of Debian 13. Run it again when Debian ships another Calamares (the version is checked by the verify hook) or when a
# fix in calamares-l10n.py changes; commit the .qm files it writes.
# Needs podman (or docker) and the internet: the source package of Calamares and Qt's lrelease come from Debian.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=config/includes.chroot/usr/share/calamares/lang
CONTAINER_CMD=${CONTAINER_CMD:-$(command -v podman || command -v docker)}
mkdir -p "$OUT"
# The image by its full name (a short name may resolve to another registry's "debian", #265 like #256) and the project
# read-only: only the output folder is writable for what runs in it
"$CONTAINER_CMD" run --rm -v "$PWD":/project:ro,z -v "$PWD/$OUT":"/project/$OUT":z -w /tmp \
    docker.io/library/debian:trixie bash -euc '
    sed -i "s/^Types: deb$/Types: deb deb-src/" /etc/apt/sources.list.d/debian.sources
    apt-get update -qq
    apt-get install -y -qq --no-install-recommends qt6-l10n-tools python3 dpkg-dev >/dev/null
    apt-get source -qq --download-only calamares >/dev/null 2>&1
    v=$(ls calamares_*.orig.tar.gz | sed "s/^calamares_//; s/\.orig\.tar\.gz$//")
    tar xzf "calamares_$v.orig.tar.gz"
    PATH=/usr/lib/qt6/bin:$PATH python3 /project/tools/calamares-l10n.py "calamares-$v/lang" /project/'"$OUT"'
    echo "$v" > /project/'"$OUT"'/CALAMARES_VERSION
    chown -R "$(stat -c %u:%g /project)" /project/'"$OUT"'
'
ls -l "$OUT"
