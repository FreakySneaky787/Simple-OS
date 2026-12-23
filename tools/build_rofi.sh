#!/usr/bin/env bash
# Simple OS – Debian's rofi with Simple OS's patches (tools/rofi/*.patch, #144).
# Runs in the build container in build/ from tools/lb_config.sh, as root.
#
# Why our own build: with hover-select (1.1.2, #137) Rofi made the row under a resting mouse pointer the selection as
# soon as a menu opened, and typing kept that row instead of the best match – "display settings" + Enter opened Control
# Center when the pointer happened to rest where its row appeared. Rofi has no option for either (also not 1.7.5 in
# Debian 13), so the small patches go into Debian's own source package:
#   0001  opening a menu does not select the row under the pointer (the first real motion still does)
#   0002  every change of the typed text selects the first row (the best match) again
#   0003  (#192) in the Apps launcher, Enter on text without a matching program opens the Simple OS search with it
#         instead of running it as a command ("Failed to execute"); rofi has no option for that in drun
# The package keeps Debian's version plus "+simpleosN" (1.7.5-0.1+simpleos1 > Debian's 1.7.5-0.1+b2), so apt prefers
# it: live-build installs it from config/packages.chroot, installed systems get it from the Simple OS repository
# (output/repo, tools/build_deb.sh) with the next update. A new patch -> raise SUFFIX.
# "+simpleosN" also sorts above Debian's security updates (1.7.5-0.1+deb13u1): nobody would ever get one. So the build
# stops as soon as Debian's source version is not DEBIAN_VERSION any more (#236) – also when ours is in the cache.
# Cached in build/downloads/rofi/<hash of this script + patches>: only a change rebuilds it (a few minutes).
# Output: config/packages.chroot/rofi_1.7.5-0.1-simpleos1_amd64.deb
set -euo pipefail
TOOLS=$(cd "$(dirname "$0")" && pwd)
DEBIAN_VERSION=1.7.5-0.1          # Debian's source package (apt-cache showsrc rofi)
SUFFIX=+simpleos1
VERSION=$DEBIAN_VERSION$SUFFIX
PATCHES=("$TOOLS"/rofi/*.patch)

hash=$(cat "$0" "${PATCHES[@]}" | sha256sum | cut -c1-16)
CACHE=downloads/rofi/$hash
# The file name without "+": GitHub renames release assets with a "+" (apt would not find the file) – the version in
# the package stays 1.7.5-0.1+simpleos1
DEB=$CACHE/rofi_${DEBIAN_VERSION}-${SUFFIX#+}_amd64.deb
mkdir -p config/packages.chroot
rm -f config/packages.chroot/rofi_*.deb

# Source packages of the container's own Debian, with its security updates: only for this build, the image's sources stay
# as they are (live-build configures those)
SRC=/etc/apt/sources.list.d/simpleos-build-src.sources
WORK=$(mktemp -d)
trap 'rm -rf "$WORK" "$SRC"' EXIT
sed 's/^Types: deb$/Types: deb-src/' /etc/apt/sources.list.d/debian.sources > "$SRC"
apt-get update -qq
newest=$(apt-cache showsrc rofi 2>/dev/null | sed -n 's/^Version: //p' | sort -V | tail -n 1)
if [ "$newest" != "$DEBIAN_VERSION" ]; then
    echo "build_rofi: Debian's rofi is ${newest:-not found (no network?)}, our patches are for $DEBIAN_VERSION." >&2
    echo "  Newer: set DEBIAN_VERSION in tools/build_rofi.sh, check the patches in tools/rofi/ and build again (#236)." >&2
    exit 1
fi
if [ -s "$DEB" ]; then
    cp "$DEB" config/packages.chroot/
    echo "rofi $VERSION: from the cache ($CACHE)"
    exit 0
fi

echo "rofi $VERSION: building Debian's rofi $DEBIAN_VERSION with ${#PATCHES[@]} Simple OS patches …"
export DEBIAN_FRONTEND=noninteractive
apt-get install -y -qq --no-install-recommends dpkg-dev fakeroot >/dev/null
apt-get build-dep -y -qq "rofi=$DEBIAN_VERSION" >/dev/null
(cd "$WORK" && apt-get source -qq --download-only "rofi=$DEBIAN_VERSION" && dpkg-source -x --no-check --skip-patches rofi_*.dsc src >/dev/null)

S=$WORK/src
mkdir -p "$S/debian/patches"
touch "$S/debian/patches/series"
for p in "${PATCHES[@]}"; do
    cp "$p" "$S/debian/patches/simpleos-${p##*/}"
    echo "simpleos-${p##*/}" >> "$S/debian/patches/series"
done
{
    printf 'rofi (%s) %s; urgency=medium\n\n' "$VERSION" "$(. /etc/os-release && echo "$VERSION_CODENAME")"
    printf '  * Simple OS: opening a menu does not select the row under the mouse pointer,\n'
    printf '    and typing selects the best match again (#144); text without a matching program\n'
    printf '    opens the Simple OS search (#192).\n\n'
    printf ' -- Simple OS <noreply@simpleos.invalid>  %s\n\n' "$(date -R -u -d @"${SOURCE_DATE_EPOCH:-$(date +%s)}")"
    cat "$S/debian/changelog"
} > "$WORK/changelog" && mv "$WORK/changelog" "$S/debian/changelog"

# nocheck: Rofi's own unit tests need a display for some parts; the behaviour is checked by the verify hook instead
(cd "$S" && DEB_BUILD_OPTIONS="nocheck noddebs" dpkg-buildpackage -b -uc -us >"$WORK/build.log" 2>&1) || {
    tail -n 40 "$WORK/build.log" >&2
    echo "build_rofi: the build failed (log above)" >&2
    exit 1
}
# Every patch must really be in the build: unpacked with --skip-patches, dpkg-buildpackage applies the whole series
# before building ("applying …" in its log) and takes it out again afterwards
for p in "${PATCHES[@]}"; do
    grep -q "info: applying simpleos-${p##*/}" "$WORK/build.log" || {
        echo "build_rofi: patch ${p##*/} was not applied" >&2
        exit 1
    }
done
rm -rf downloads/rofi
mkdir -p "$CACHE"
cp "$WORK/rofi_${VERSION}_amd64.deb" "$DEB"
cp "$DEB" config/packages.chroot/
echo "rofi $VERSION: built ($DEB)"
