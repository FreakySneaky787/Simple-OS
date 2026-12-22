#!/usr/bin/env bash
# Simple OS – configure live-build.
# Runs in the build container in the working directory build/, into which build_iso.sh has copied the
# source configuration (../config) beforehand. Only adds what is not stored as a file in the repo:
# the lb config basics, the branding graphics, the fastfetch package, our rofi build (tools/build_rofi.sh) and the
# verify hook joined from tests/verify/.
set -euo pipefail
TOOLS=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=tools/lib.sh
. "$TOOLS/lib.sh"
# The code name of the Debian underneath stands in os-release only. The build container must be the same Debian: its
# live-build, and the libraries our own packages are built against (tools/build_rofi.sh)
SUITE=$(osr_value VERSION_CODENAME config/includes.chroot/usr/lib/os-release)
if [ -z "$SUITE" ] || [ "$SUITE" != "$(osr_value VERSION_CODENAME /etc/os-release)" ]; then
    echo "lb_config: os-release says '$SUITE', the build container is '$(osr_value VERSION_CODENAME /etc/os-release)' (Containerfile)" >&2
    exit 1
fi

# contrib, non-free and non-free-firmware stay enabled (image + sources of the live system): the Setup Wizard
# installs steam-installer ("Ultimate Gaming", contrib) or NVIDIA libraries (non-free) from them at runtime.
# On the installed system Calamares (sources-final) overwrites the sources with "main non-free-firmware";
# simpleos-post-install adds them back afterwards (simpleos-system-setup --repos).
# Only amd64 in the image – the wizard enables i386 only when needed (dpkg --add-architecture), so apt
# does not download 32-bit package lists otherwise.
# Firmware: a fixed list in config/package-lists/40-hardware.list.chroot instead of the automatic selection (--firmware-chroot),
# which took every package with /lib/firmware files (Raspberry Pi boot firmware, astronomy cameras …) and packages
# that conflict with each other (firmware-realtek-rtl8723cs-bt). --firmware-binary only puts firmware into the ISO for the Debian installer – Simple OS installs with Calamares from the live system.
# --apt-options: never ask during the build. A conffile that already exists in the image (created by another package's
# scripts) would otherwise stop the build at dpkg's question; the edition tool takes the Simple OS version on the
# first installation of the package simpleos.
# squashfs with zstd level 19 instead of xz (#19): unpacks about twice as fast (live session, installation), the ISO
# grows by about 6 % (1.0.7: 1432 -> 1514 MB for the squashfs; GitHub's limit is 2 GiB per file).
# No backports: kernel 6.12 and the firmware for current laptops are in Debian 13 itself (1.x took them from backports).
BOOT="boot=live components"
LIVE="locales=en_US.UTF-8 keyboard-layouts=us"
NAMES="hostname=simple-os username=simple"
# --zsync false: the .zsync file was never published and took 8 s
lb config \
    --distribution "$SUITE" \
    --architectures amd64 \
    --archive-areas "main contrib non-free non-free-firmware" \
    --backports false \
    --apt-recommends false \
    --firmware-chroot false \
    --firmware-binary false \
    --chroot-squashfs-compression-type zstd \
    --chroot-squashfs-compression-level 19 \
    --zsync false \
    --apt-options "--yes -o Acquire::Retries=5 -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold" \
    --bootappend-live "$BOOT $LIVE quiet splash $NAMES" \
    --bootappend-live-failsafe "$BOOT memtest noapic noapm nodma nomce nolapic nosmp nosplash vga=788 $LIVE $NAMES"

# The window buttons in the image are the ones tools/gen-openbox-buttons.py draws (never checked before, #223)
(cd "$TOOLS/.." && python3 tools/gen-openbox-buttons.py --check)

# Generate the branding graphics (Calamares, wallpaper, wizard logo, Plymouth, ISO boot menu) in the Catppuccin look
python3 "$TOOLS/gen_branding.py" config/includes.chroot config/bootloaders/isolinux

# Translations of Simple OS's own tools (#43): po/<lang>.po -> usr/share/locale/<lang>/LC_MESSAGES/simpleos.mo (in the
# image and, through includes.chroot, in the edition package). Untranslated texts simply stay English.
python3 "$TOOLS/i18n.py" build config/includes.chroot

# fastfetch: not in bookworm/-backports -> the official upstream .deb (version + SHA256 fixed).
# Cached in build/downloads so not every build downloads it again.
FASTFETCH_VERSION=2.69.0
FASTFETCH_SHA256=cd91bc80ba416e2089e4dd40ea087e9e02028aeeb65988f92e17ede8da1c1bda
FASTFETCH_DEB=downloads/fastfetch_${FASTFETCH_VERSION}_amd64.deb
mkdir -p downloads config/packages.chroot
if ! echo "$FASTFETCH_SHA256  $FASTFETCH_DEB" | sha256sum -c --quiet >/dev/null 2>&1; then
    curl -fsSL -o "$FASTFETCH_DEB" \
        "https://github.com/fastfetch-cli/fastfetch/releases/download/${FASTFETCH_VERSION}/fastfetch-linux-amd64.deb"
    echo "$FASTFETCH_SHA256  $FASTFETCH_DEB" | sha256sum -c --quiet
fi
cp "$FASTFETCH_DEB" config/packages.chroot/

# rofi: Debian's package with Simple OS's patches (#144: no selection under a resting pointer, best match after typing)
"$TOOLS/build_rofi.sh"

# The verify hook (99) is kept in parts, tests/verify/NN-topic.sh (#222): live-build runs every hook file on its own, so
# the parts are joined here into the one hook it runs last, in name order. Not in includes.chroot: no test ships.
join_verify_hook "$TOOLS/../tests/verify" config/hooks/live/99_verify_simpleos.hook.chroot

# Edition package "simpleos" (installed into the image, updates installed systems) + repository files in output/repo
"$TOOLS/build_deb.sh"
