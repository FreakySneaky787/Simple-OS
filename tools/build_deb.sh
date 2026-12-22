#!/usr/bin/env bash
# Simple OS – build the edition package "simpleos" and the (unsigned) APT repository files.
# Runs in the build container in build/ at the end of tools/lb_config.sh, after the branding graphics exist.
#
# The package carries Simple OS itself – everything from config/includes.chroot that an installed system keeps
# (tools, settings, /etc/skel, look, os-release) – so a newer Simple OS reaches installed systems as an ordinary
# update: /etc/apt/sources.list.d/simpleos.sources -> GitHub release "latest" -> Software Updates (simpleos-update).
# What a package cannot do by itself, the edition tool (/usr/local/lib/simpleos/edition) does from the postinst and
# at sign-in; its data lands in /usr/share/simpleos/edition:
#   version, packages         Simple OS version (os-release VERSION_ID), the package lists (new entries are
#                             installed once by "simpleos-system-setup --upgrade")
#   skel.history              every version of every /etc/skel file -> unchanged copies in the homes are updated
#   system/                   files that belong to Debian packages (dpkg would refuse them in our package)
#   system.history            every version of every /etc file (conffiles + system/): an unchanged older copy is
#                             replaced – also when dpkg kept it as "changed" (systems from before the package)
#   hooks/                    build hooks marked "Re-run on Simple OS updates" (derived system settings)
#   migrations/{system,user}  from config/includes.chroot (one-time steps of an edition, see docs/DEVELOPING.md)
# Output: config/packages.chroot/simpleos_<version>_all.deb (installed into the image by live-build) and
# ../output/repo/ (debs + Packages + Release; tools/release.sh signs and publishes it).
set -euo pipefail
TOOLS=$(cd "$(dirname "$0")" && pwd)
PROJECT=$(dirname "$TOOLS")
. "$TOOLS/lib.sh"   # osr_value, valid_version, NO_INSTALLER_SED
INC=config/includes.chroot
REPO_OUT=../output/repo

OSRELEASE=$INC/usr/lib/os-release
VERSION=$(osr_value VERSION_ID "$OSRELEASE")
valid_version "$VERSION" || { echo "build_deb: VERSION_ID in usr/lib/os-release missing or invalid: '$VERSION'" >&2; exit 1; }
# Everything else that shows the version must show the same one: the installer's branding had "1.0" written in by
# hand and would have kept showing it after a new VERSION_ID. ./tools/release.sh version X.Y.Z sets them all.
BRANDING=$INC/etc/calamares/branding/simpleos/branding.desc
brand_value() { sed -n "s/^ *$1: *\"\(.*\)\"\$/\1/p" "$BRANDING"; }
bad=
[ "$(osr_value VERSION "$OSRELEASE")" = "$VERSION" ] || bad="$bad VERSION"
[ "$(osr_value PRETTY_NAME "$OSRELEASE")" = "Simple OS v$VERSION" ] || bad="$bad PRETTY_NAME"
for k in version shortVersion; do [ "$(brand_value $k)" = "$VERSION" ] || bad="$bad $k(branding.desc)"; done
for k in versionedName shortVersionedName; do [ "$(brand_value $k)" = "Simple OS $VERSION" ] || bad="$bad $k(branding.desc)"; done
if [ -n "$bad" ]; then
    echo "build_deb: version $VERSION (VERSION_ID) does not match:$bad – run ./tools/release.sh version $VERSION" >&2
    exit 1
fi
# The "What's new" window after an update (simpleos-whats-new) only appears if its notes are for this version –
# written by hand for every release, so not set by release.sh
if [ "$(head -n1 "$INC/usr/share/simpleos/whats-new" 2>/dev/null)" != "# Simple OS $VERSION" ]; then
    echo "build_deb: $INC/usr/share/simpleos/whats-new is not for $VERSION (first line must be '# Simple OS $VERSION')." >&2
    echo "  Write the highlights of $VERSION there – a few plain bullets, not the changelog." >&2
    exit 1
fi
# … and so are its translations (#43: whats-new.de …), or a German system would show the notes of an older version
for notes in "$INC"/usr/share/simpleos/whats-new.*; do
    [ -f "$notes" ] || continue
    if [ "$(head -n1 "$notes")" != "# Simple OS $VERSION" ]; then
        echo "build_deb: $notes is not for $VERSION (first line must be '# Simple OS $VERSION')." >&2
        exit 1
    fi
done
KEYRING=$INC/usr/share/keyrings/simpleos-archive-keyring.asc
if ! grep -q 'BEGIN PGP PUBLIC KEY BLOCK' "$KEYRING" 2>/dev/null; then
    echo "build_deb: release key missing ($KEYRING)." >&2
    echo "  Installed systems could not check updates without it. Create it once: ./tools/release.sh key" >&2
    exit 1
fi

# Not in the package (relative to includes.chroot; a trailing / = the whole folder):
#   installer and live session only – removed by simpleos-post-install anyway
#   first defaults that the installer (Calamares) and the user own afterwards
EXCLUDE=(
    etc/calamares/
    usr/share/calamares/
    usr/sbin/bootloader-config
    usr/local/sbin/simpleos-post-install
    usr/local/sbin/simpleos-installer-restart
    usr/local/lib/simpleos/open-as-user
    usr/share/applications/simpleos-install.desktop
    etc/skel/.config/autostart/calamares-desktop-icon.desktop
    etc/lightdm/lightdm.conf.d/01_autologin.conf
    etc/sudoers.d/simple-nopasswd
    etc/default/grub
    etc/default/keyboard
    etc/default/locale
    etc/locale.gen
)
# Files of Debian packages (dpkg refuses to overwrite them) or created by their scripts (/etc/motd: base-files'
# postinst – as a conffile, dpkg would ask about it during the build): a copy in /usr/share/simpleos/edition/system,
# the edition tool replaces the real file if nobody changed it. /usr/lib/os-release (base-files) is diverted instead.
DEBIAN_OWNED=(
    etc/issue
    etc/motd
    etc/default/zramswap
    etc/lightdm/lightdm-gtk-greeter.conf
    etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xfce4-power-manager.xml
)
MENU=etc/skel/.config/openbox/menu.xml
# Build hooks that derive system settings and may run again on every update (idempotent)
HOOK_MARK='Re-run on Simple OS updates'
# Package lists of the installer/bootloader stay out of the edition (Calamares is purged after the installation)
LIST_EXCLUDE='50-installer|55-bootloader'

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
ROOT=$STAGE/simpleos

rsync_ex=()
for p in "${EXCLUDE[@]}" "${DEBIAN_OWNED[@]}"; do rsync_ex+=(--exclude "/$p"); done
rsync -a --exclude __pycache__ --exclude '*.pyc' "${rsync_ex[@]}" "$INC/" "$ROOT/"
# Folders left empty by the exclusions (e.g. /etc/sudoers.d: the package would take it over with other permissions)
find "$ROOT" -mindepth 1 -type d -empty -delete
mkdir -p "$ROOT/DEBIAN"
# The installed system has no "Install Simple OS" entry (simpleos-post-install removes it from the image's copy);
# the live image gets the full menu from includes.chroot, which live-build copies over the package's files.
sed -i -f "$INC/$NO_INSTALLER_SED" "$ROOT/$MENU"

ED=$ROOT/usr/share/simpleos/edition
mkdir -p "$ED/system" "$ED/hooks"
echo "$VERSION" > "$ED/version"
for p in "${DEBIAN_OWNED[@]}"; do
    [ -f "$INC/$p" ] || { echo "build_deb: $INC/$p missing" >&2; exit 1; }
    install -D -m 0644 "$INC/$p" "$ED/system/$p"
done
for f in config/package-lists/*.list.chroot; do
    [[ ${f##*/} =~ ^($LIST_EXCLUDE) ]] && continue
    sed -e 's/#.*//' -e 's/[[:space:]]//g' "$f"
done | grep . | sort -u > "$ED/packages"
for h in config/hooks/live/*.hook.chroot; do
    grep -q "$HOOK_MARK" "$h" && install -m 0755 "$h" "$ED/hooks/${h##*/}"
done

skel_ex=()
for p in "${EXCLUDE[@]}"; do [[ $p == etc/skel/* ]] && skel_ex+=(--exclude "${p#etc/skel/}"); done
python3 "$TOOLS/managed_history.py" --repo "$PROJECT" --tree "$INC" --base etc/skel "${skel_ex[@]}" \
    --strip-installer "${MENU#etc/skel/}" > "$ED/skel.history"
# Changed /etc/skel files must merge into the accounts' own copies, or the update never reaches them
"$TOOLS/check_skel_merge.sh" "$PROJECT" "$INC" || exit 1
sys_paths=()
for p in "${DEBIAN_OWNED[@]}"; do sys_paths+=(--path "$p"); done
while IFS= read -r p; do sys_paths+=(--path "$p"); done < <(cd "$ROOT" && find etc -type f | sort)
python3 "$TOOLS/managed_history.py" --repo "$PROJECT" --tree "$INC" --base . "${sys_paths[@]}" \
    --strip-installer "$MENU" > "$ED/system.history"

# Package scripts. os-release belongs to base-files: divert Debian's copy to os-release.debian (images up to
# 1.0 did this in hook 13 as a "local" diversion – taken over by the package).
cat > "$ROOT/DEBIAN/preinst" <<'SH'
#!/bin/sh
set -e
OSR=/usr/lib/os-release
case "$1" in
    install|upgrade)
        [ "$(dpkg-divert --listpackage "$OSR")" = LOCAL ] && dpkg-divert --local --no-rename --remove "$OSR" >/dev/null
        # Without --rename: base-files is Essential, the file must never be missing (our version is unpacked over
        # it; Debian's next version goes to os-release.debian)
        [ "$(dpkg-divert --listpackage "$OSR")" = simpleos ] ||
            dpkg-divert --package simpleos --no-rename --divert "$OSR.debian" --add "$OSR" >/dev/null ;;
esac
exit 0
SH
cat > "$ROOT/DEBIAN/postinst" <<'SH'
#!/bin/sh
set -e
if [ "$1" = configure ]; then
    ln -sfn ../usr/lib/os-release /etc/os-release
    [ -d /run/systemd/system ] && systemctl daemon-reload >/dev/null 2>&1 || true
    # Debian-owned files, derived settings, migrations – never makes the installation fail (log: /var/log/simpleos-edition.log)
    # $2 empty = first installation of the package (in the image, or a system from before the package existed)
    if [ -z "$2" ]; then first=--first-install; else first=; fi
    /usr/local/lib/simpleos/edition --system $first || true
fi
# Shim and signed GRUB on the EFI partition (EFI/Simple_OS): Debian's own postinst never refreshes them there. Also when
# shim-signed / grub-efi-amd64-signed were updated (trigger below). Does nothing without UEFI/EFI/Simple_OS.
# $2 of "triggered": the trigger names that fired, separated by spaces
case "$1" in
    configure) /usr/local/sbin/simpleos-efi-refresh || true ;;
    triggered)
        case " $2 " in *" /usr/lib/shim "*|*" /usr/lib/grub/x86_64-efi-signed "*) /usr/local/sbin/simpleos-efi-refresh || true ;; esac
        # another package changed a launcher, an autostart entry or Papirus: the re-run hooks again (#224 – before, a
        # Debian update undid them until the next Simple OS update: a hidden launcher came back, …)
        case " $2 " in *" /usr/share/applications "*|*" /etc/xdg/autostart "*|*" /usr/share/icons/Papirus-Dark "*|\
            *" /usr/share/plymouth/themes/spinner "*)
            /usr/local/lib/simpleos/edition --hooks "$2" || true ;;
        esac ;;
esac
exit 0
SH
cat > "$ROOT/DEBIAN/postrm" <<'SH'
#!/bin/sh
set -e
case "$1" in
    remove|abort-install|disappear)
        OSR=/usr/lib/os-release
        if [ -e "$OSR.debian" ]; then rename=--rename; else rename=--no-rename; fi
        dpkg-divert --package simpleos $rename --divert "$OSR.debian" --remove "$OSR" >/dev/null ;;
esac
exit 0
SH
# dpkg triggers: the signed boot chain changed -> postinst "triggered" refreshes the EFI partition (simpleos-efi-refresh);
# the folders the re-run hooks work on (03 boot splash, 07 launchers, 10/17 autostart, 11 Papirus) -> edition --hooks (#224)
cat > "$ROOT/DEBIAN/triggers" <<'TRG'
interest-noawait /usr/lib/shim
interest-noawait /usr/lib/grub/x86_64-efi-signed
interest-noawait /usr/share/applications
interest-noawait /etc/xdg/autostart
interest-noawait /usr/share/icons/Papirus-Dark
interest-noawait /usr/share/plymouth/themes/spinner
TRG
chmod 0755 "$ROOT/DEBIAN/preinst" "$ROOT/DEBIAN/postinst" "$ROOT/DEBIAN/postrm"

# Permissions as in the image: no group/world write bits (the build copy may have them from the umask)
find "$ROOT" -path "$ROOT/DEBIAN" -prune -o ! -type l -exec chmod go-w {} +
# Every regular file under /etc is a conffile: changed by the user/admin -> kept on updates (helper: --force-confold)
(cd "$ROOT" && find etc -type f | sed 's|^|/|' | sort) > "$ROOT/DEBIAN/conffiles"
HOME_URL=$(osr_value HOME_URL "$OSRELEASE")
# Package version = edition + build time (#102). The test builds before a release carry the release's version too: with
# plain "X.Y.Z", a system installed from such a build has "X.Y.Z" already and is never offered the published package
# (the fixes made after that build never arrive). The published build is always the newest one, so it is always the
# highest "X.Y.Z+<time>". Everything shown to people (os-release, installer, What's new, edition tool) stays "X.Y.Z".
PKG_VERSION=$VERSION+$(date -u +%Y%m%d%H%M%S)
cat > "$ROOT/DEBIAN/control" <<CTRL
Package: simpleos
Version: $PKG_VERSION
Architecture: all
Maintainer: Simple OS <simpleos@users.noreply.github.com>
Installed-Size: $(du -sk --exclude=DEBIAN "$ROOT" | cut -f1)
Section: misc
Priority: optional
Homepage: $HOME_URL
Description: Simple OS – desktop, tools and settings
 Everything that makes a Debian system Simple OS: the Openbox desktop settings, the Simple OS tools
 (Control Center, Software Updates, Setup Wizard …), the look and the system settings.
 Updates of this package bring installed systems to the newest Simple OS edition.
CTRL

# The file name without the build time: GitHub renames release assets with a "+" (apt would not find the file)
DEB=simpleos_${VERSION}_all.deb
mkdir -p config/packages.chroot
rm -f config/packages.chroot/simpleos_*.deb
dpkg-deb --root-owner-group -Zxz --build "$ROOT" "config/packages.chroot/$DEB" >/dev/null

# APT repository (flat): the edition package and the other own packages (fastfetch, not in Debian; rofi with our
# patches, tools/build_rofi.sh – installed systems get it as an ordinary update)
rm -rf "$REPO_OUT"
mkdir -p "$REPO_OUT"
cp config/packages.chroot/*.deb "$REPO_OUT/"
(
    cd "$REPO_OUT"
    apt-ftparchive packages . > Packages
    gzip -9nk Packages
    apt-ftparchive -o APT::FTPArchive::Release::Origin="Simple OS" -o APT::FTPArchive::Release::Label="Simple OS" \
        -o APT::FTPArchive::Release::Description="Simple OS $VERSION" release . > "$STAGE/Release"
    mv "$STAGE/Release" Release
)
echo "Edition package: config/packages.chroot/$DEB (version $PKG_VERSION, $(du -h "config/packages.chroot/$DEB" | cut -f1)), repository: output/repo (unsigned)"
