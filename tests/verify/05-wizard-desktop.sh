# Default applications: double click in the file manager / xdg-open opens the right GUI. Every default points to
# an existing launcher; the most important types via xdg-mime in a clean environment (without user defaults)
for f in /etc/xdg/mimeapps.list /usr/share/applications/defaults.list; do
    ids=$(sed -n 's/^[^#[][^=]*=//p' "$f" | tr ';' '\n' | sort -u)
    check "MIME: no launcher ids read from $f (#251: the loop below would check nothing)" "[ -n \"\$ids\" ]"
    for id in $ids; do
        check "MIME: launcher $id from $f missing" "[ -f /usr/share/applications/$id ] || [ -f /usr/local/share/applications/$id ]"
    done
done
mt=$(mktemp -d)
for mp in image/png=viewnior image/jpeg=viewnior image/gif=viewnior image/webp=feh application/pdf=atril \
          application/epub+zip=atril video/mp4=mpv video/x-matroska=mpv audio/mpeg=mpv audio/flac=mpv \
          application/zip=org.gnome.FileRoller application/x-7z-compressed=org.gnome.FileRoller \
          application/x-compressed-tar=org.gnome.FileRoller text/plain=org.xfce.mousepad inode/directory=thunar; do
    check "MIME: ${mp%%=*} does not open ${mp#*=}" \
          "[ \"\$(env -i HOME=$mt PATH=/usr/bin:/bin XDG_CONFIG_DIRS=/etc/xdg XDG_DATA_DIRS=/usr/local/share:/usr/share xdg-mime query default ${mp%%=*} 2>/dev/null)\" = '${mp#*=}.desktop' ]"
done
rm -rf "${mt:?}"
# Packages: input, VM agents, login manager, firmware, theme
for pkg in xserver-xorg-input-libinput spice-vdagent qemu-guest-agent lightdm lightdm-gtk-greeter \
           firmware-linux firmware-linux-nonfree firmware-realtek firmware-iwlwifi firmware-atheros \
           feh arc-theme papirus-icon-theme; do
    check "package $pkg not installed" "dpkg-query -W -f='\${Status}' $pkg 2>/dev/null | grep -q 'install ok installed'"
done
# Configuration: input, LightDM, theme, wallpaper
check "libinput profile missing" "grep -q 'AccelProfile\" \"flat' /etc/X11/xorg.conf.d/40-simpleos-input.conf"
check "LightDM: Openbox not the default session" "grep -qx 'user-session=openbox' /etc/lightdm/lightdm.conf.d/10_simpleos.conf"
check "LightDM: greeter not set" "grep -qx 'greeter-session=lightdm-gtk-greeter' /etc/lightdm/lightdm.conf.d/10_simpleos.conf"
check "greeter not in the dark theme" "grep -qx 'theme-name=Arc-Dark' /etc/lightdm/lightdm-gtk-greeter.conf"
check "Openbox session missing" "[ -f /usr/share/xsessions/openbox.desktop ]"
check "wallpaper missing" "[ -s /usr/share/backgrounds/simpleos/wallpaper.png ]"
check "Openbox theme SimpleOS missing" "[ -f /usr/share/themes/SimpleOS/openbox-3/themerc ]"
check "GTK theme Arc-Dark missing" "[ -d /usr/share/themes/Arc-Dark/gtk-3.0 ]"
check "GTK theme Arc-Lighter missing (light mode, #158)" "[ -s /usr/share/themes/Arc-Lighter/gtk-3.0/gtk.gresource ] && [ -d /usr/share/themes/Arc-Lighter/gtk-2.0 ]"
check "icon theme Papirus-Dark missing" "[ -d /usr/share/icons/Papirus-Dark ]"
for home in /etc/skel /home/simple; do
    check "Openbox theme not active in $home" "grep -q '<name>SimpleOS</name>' '$home/.config/openbox/rc.xml'"
    check "wallpaper start (feh) missing in $home" "grep -q '^feh .*wallpaper.png' '$home/.config/openbox/autostart'"
    for gtk in gtk-3.0 gtk-4.0; do
        check "$gtk not dark in $home" "grep -qx 'gtk-theme-name=Arc-Dark' '$home/.config/$gtk/settings.ini'"
    done
done

# Setup Wizard: GTK3 bindings, logo, autostart, menu; desktop polish
check "wizard: python3-gi/GTK3 cannot be imported" "python3 -c 'import gi; gi.require_version(\"Gtk\", \"3.0\"); from gi.repository import Gtk' 2>/dev/null"
check "simpleos-progress: python3-gi-cairo missing (GTK cannot draw the progress window)" "python3 -c 'import cairo, gi; gi.require_version(\"Gtk\", \"3.0\"); from gi.repository import Gtk' 2>/dev/null"
check "wizard: Python syntax error" "python3 -c 'import ast, sys; ast.parse(open(sys.argv[1]).read())' /usr/local/bin/simpleos-welcome-wizard 2>/dev/null"
for f in /usr/local/lib/simpleos/python/simpleos/wizard/*.py /usr/local/lib/simpleos/python/simpleos/progress_protocol.py; do
    check "$f: Python syntax error" "$PYSYNTAX $f"
done
check "wizard logo missing" "[ -s /usr/share/simpleos/logo.png ]"
check "wizard launcher missing" "[ -f /usr/share/applications/simpleos-welcome-wizard.desktop ]"
for home in /etc/skel /home/simple; do
    check "wizard autostart missing in $home" "grep -q '^simpleos-welcome-wizard --first-run' '$home/.config/openbox/autostart'"
    check "wizard missing in the menu in $home" "grep -q '<command>simpleos-welcome-wizard</command>' '$home/.config/openbox/menu.xml'"
    check "libfm quick_exec missing in $home (desktop icons ask)" "grep -qx 'quick_exec=1' '$home/.config/libfm/libfm.conf'"
    check "kitty start size missing in $home" "grep -q '^initial_window_width' '$home/.config/kitty/kitty.conf'"
done

# Performance: gamemode, sysctl tuning (no preload: unmaintained, little use on SSDs)
# Debian puts gamemoderun into /usr/games (in the PATH of normal users, not in the PATH of the build hook)
check "gamemoderun missing (/usr/games)" "[ -x /usr/games/gamemoderun ]"
for pkg in gamemode pkexec; do
    check "package $pkg not installed" "dpkg-query -W -f='\${Status}' $pkg 2>/dev/null | grep -q 'install ok installed'"
done
check "preload must not be installed (unmaintained, costs RAM)" "! dpkg-query -W -f='\${Status}' preload 2>/dev/null | grep -q 'install ok installed'"
# Packages that Debian only Recommends (the image is built without Recommends) but the desktop needs:
# time sync, XDG autostart (openbox-xdg-autostart needs PyXDG), keyring unlock at login, thumbnails, FUSE for gvfs,
# VA-API video decoding, tab completion
for pkg in systemd-timesyncd python3-xdg libpam-gnome-keyring tumbler gvfs-fuse bash-completion playerctl mesa-va-drivers intel-media-va-driver; do
    check "package $pkg not installed (a Recommends the desktop needs)" "dpkg-query -W -f='\${Status}' $pkg 2>/dev/null | grep -q 'install ok installed'"
done
check "openbox-xdg-autostart cannot import PyXDG" "python3 -c 'from xdg import BaseDirectory; from xdg.DesktopEntry import DesktopEntry'"
check "keyring: /etc/xdg/autostart/simpleos-keyring.desktop missing – the login keyring quits 2 minutes after sign-in (#148)" \
      "grep -qx 'Exec=gnome-keyring-daemon --start --components=pkcs11,secrets' /etc/xdg/autostart/simpleos-keyring.desktop"
check "systemd-timesyncd not enabled" "systemctl is-enabled systemd-timesyncd >/dev/null 2>&1"
# What every beginner's tutorial assumes (curl/wget/unzip/ssh), audio profiles of current laptops (libasound2-data only
# Recommends alsa-ucm-conf), fonts for all writing systems, OpenVPN in the network menu
for pkg in curl wget unzip zip openssh-client alsa-ucm-conf alsa-utils fonts-noto-core fonts-wqy-microhei network-manager-openvpn-gnome; do
    check "package $pkg not installed (the image is built without Recommends)" "dpkg-query -W -f='\${Status}' $pkg 2>/dev/null | grep -q 'install ok installed'"
done
for lang in ar he th hi bn ta ka hy zh-cn ja ko; do
    check "no font for ':lang=$lang' – web pages would show empty boxes" "fc-list ':lang=$lang' family | grep -q ."
done
check "journald is not limited (/etc/systemd/journald.conf.d/10-simpleos.conf)" "grep -qx 'SystemMaxUse=200M' /etc/systemd/journald.conf.d/10-simpleos.conf"
check "Firefox policies.json: invalid JSON" "python3 -c 'import json,sys; json.load(open(sys.argv[1]))' /usr/share/firefox-esr/distribution/policies.json"
check "Firefox policies.json forces en-US (RequestedLocales) – a language pack would never be used" "! grep -q RequestedLocales /usr/share/firefox-esr/distribution/policies.json"
# Language packs (simpleos-system-setup --language): which packages belong to which system language. apt-cache mock = list of
# known packages; the functions come from $SETUPLIB
LT=$(mktemp -d)
mkdir -p "$LT/bin"
printf '#!/bin/sh\ngrep -qx "$2" "$LT/known"\n' > "$LT/bin/apt-cache"
chmod 0755 "$LT/bin/apt-cache"
printf '%s\n' hunspell-de-de firefox-esr-l10n-de libreoffice-l10n-de hunspell-fr firefox-esr-l10n-fr libreoffice-l10n-fr \
    hunspell-pt-br firefox-esr-l10n-pt-br libreoffice-l10n-pt-br libreoffice-l10n-pt hunspell-en-us hunspell-en-gb firefox-esr-l10n-en-gb \
    libreoffice-l10n-en-gb libreoffice-l10n-en-us firefox-esr-l10n-zh-cn libreoffice-l10n-zh-cn chromium-l10n > "$LT/known"
cp "$SETUPLIB" "$LT/lang.sh"
cat > "$LT/run.sh" <<'LSH'
. "$LT/lang.sh"
step() { :; }
installed() { case "$1" in firefox-esr|libreoffice-common|chromium) return 0 ;; esac; return 1; }
echo "LANG=$1" > "$LT/locale"
SIMPLEOS_LOCALE_FILE=$LT/locale lang_pkgs | tr '\n' ' '
LSH
for t in 'de_DE.UTF-8|hunspell-de-de firefox-esr-l10n-de libreoffice-l10n-de chromium-l10n ' 'fr_CA.UTF-8|hunspell-fr firefox-esr-l10n-fr libreoffice-l10n-fr chromium-l10n ' \
         'pt_BR.UTF-8|hunspell-pt-br firefox-esr-l10n-pt-br libreoffice-l10n-pt-br chromium-l10n ' 'pt_PT.UTF-8|libreoffice-l10n-pt chromium-l10n ' \
         'en_US.UTF-8|hunspell-en-us ' 'en_GB.UTF-8|hunspell-en-gb firefox-esr-l10n-en-gb libreoffice-l10n-en-gb chromium-l10n ' 'en_IE.UTF-8|hunspell-en-us chromium-l10n ' \
         'zh_CN.UTF-8|firefox-esr-l10n-zh-cn libreoffice-l10n-zh-cn chromium-l10n fonts-noto-cjk ' 'ja_JP.UTF-8|chromium-l10n fonts-noto-cjk ' 'C.UTF-8|' ; do
    lt_loc=${t%%|*} lt_want=${t#*|}
    lt_got=$(LT=$LT PATH="$LT/bin:$PATH" sh "$LT/run.sh" "$lt_loc" 2>&1)
    check "language packs for $lt_loc: got [$lt_got] instead of [$lt_want]" "[ '$lt_got' = '$lt_want' ]"
done
# #235: without i18n.sh / apt-sim.sh (cannot happen – same package) the helper still reads the system language for the
# language packs and keeps the never-removing update rule; before, "." on the missing file ended dash for every action
# and --language installed nothing. The copy stops before the actions.
printf '#!/bin/sh\necho "Inst foo [1] (2 x)"\n' > "$LT/bin/aptsim"; chmod 0755 "$LT/bin/aptsim"
sed -n -e 's#/usr/local/lib/simpleos/i18n.sh#/nonexistent/i18n.sh#g' -e 's#/usr/local/lib/simpleos/apt-sim.sh#/nonexistent/apt-sim.sh#g' \
    -e '/^\[ "\$(id -u)" -eq 0 \]/q' -e p /usr/local/sbin/simpleos-system-setup > "$LT/nolib.sh"
echo 'LANG="de_DE.UTF-8"' > "$LT/locale2"
check "simpleos-system-setup without i18n.sh/apt-sim.sh: ends at once or forgets the system language (#235)" \
      "[ \$(grep -c /nonexistent/ $LT/nolib.sh) -ge 2 ] &&
       [ \"\$(LT=$LT sh -c '. \$LT/nolib.sh; SIMPLEOS_LOCALE_FILE=\$LT/locale2 sys_locale; APT_GET=\$LT/bin/aptsim sos_apt_sim; echo \$SOS_SIM_MODE; sos_apt_held | wc -l' 2>/dev/null | tr '\n' ' ')\" = 'de_DE safe 0 ' ]"
# During the installation (chroot) systemctl says "active" to everything: apt_wait must not wait for apt-daily there
cp "$SETUPLIB" "$LT/busy.sh"
printf '#!/bin/sh\nexit 0\n' > "$LT/bin/systemctl"; printf '#!/bin/sh\nexit 1\n' > "$LT/bin/pgrep"
printf '#!/bin/sh\n[ "$LT_CHROOT" = 1 ]\n' > "$LT/bin/systemd-detect-virt"; chmod 0755 "$LT/bin/"*
check "simpleos-system-setup: apt_wait waits for apt-daily inside a chroot (language packs never installed)" \
      "! LT_CHROOT=1 PATH=\"$LT/bin:\$PATH\" sh -c '. $LT/busy.sh; apt_busy'"
check "simpleos-system-setup: apt_wait no longer waits for a running apt-daily" \
      "LT_CHROOT=0 PATH=\"$LT/bin:\$PATH\" sh -c '. $LT/busy.sh; apt_busy'"
# #274: only root's apt counts – "apt list | less" in a terminal held up every installation for 10 minutes
printf '#!/bin/sh\nexit 1\n' > "$LT/bin/systemctl"; rm -f "$LT/bin/pgrep"; cp "$(command -v sleep)" "$LT/apt"; chmod 0755 "$LT" "$LT/apt"
check "simpleos-system-setup: another user's 'apt' counts as a running installation, or root's does not (#274)" \
      "setpriv --reuid 65534 --clear-groups $LT/apt 20 & p=\$!; sleep 0.5; kill -0 \$p && ! LT_CHROOT=1 PATH=\"$LT/bin:\$PATH\" sh -c '. $LT/busy.sh; apt_busy'; a=\$?; kill \$p
       $LT/apt 20 & p=\$!; sleep 0.5; LT_CHROOT=1 PATH=\"$LT/bin:\$PATH\" sh -c '. $LT/busy.sh; apt_busy'; b=\$?; kill \$p; [ \$a -eq 0 ] && [ \$b -eq 0 ]"
rm -rf "$LT"
# Locales: the installer (Calamares localecfg) can only switch on a locale listed in /etc/locale.gen – up to 1.0.3 it held
# only en_US, every other language stayed "# Missing" and was never generated. Migration 040 repairs those systems.
check "/etc/locale.gen does not list every locale (commented) with only en_US.UTF-8 generated (hook 04)" \
      "grep -qx '# de_DE.UTF-8 UTF-8' /etc/locale.gen && grep -qx '# pt_BR.UTF-8 UTF-8' /etc/locale.gen &&
       [ \"\$(grep -c '^[^#]' /etc/locale.gen)\" -eq 1 ] && grep -qx 'en_US.UTF-8 UTF-8' /etc/locale.gen && locale -a | grep -qx en_US.utf8"
MIG4=/usr/share/simpleos/edition/migrations/system/040-locale-gen
lg=$(mktemp -d)
printf 'LANG=de_DE.UTF-8\nLC_TIME="de_CH.UTF-8"\nLC_PAPER=xx_XX.UTF-8\nLC_NUMERIC=C.UTF-8\n' > "$lg/default"
printf 'en_US.UTF-8 UTF-8\n\n###\n#\n# Locales enabled by Calamares\n# Missing: de_DE.UTF-8\n' > "$lg/gen"
printf 'de_CH.UTF-8 UTF-8\nde_DE ISO-8859-1\nde_DE.UTF-8 UTF-8\nen_US.UTF-8 UTF-8\n' > "$lg/supported"
printf '#!/bin/sh\necho run >> "%s/gen.log"\n' "$lg" > "$lg/locale-gen"; chmod 0755 "$lg/locale-gen"
printf 'C\nC.utf8\nen_US.utf8\nPOSIX\n' > "$lg/have"
mig4() { SIMPLEOS_LOCALE_FILE=$lg/default SIMPLEOS_LOCALE_GEN=$lg/gen SIMPLEOS_SUPPORTED=$lg/supported \
         SIMPLEOS_LOCALE_GEN_CMD=$lg/locale-gen SIMPLEOS_LOCALE_A_CMD="cat $lg/have" sh "$MIG4" >/dev/null 2>&1; }
check "migration 040-locale-gen: missing system language (de_DE, de_CH) not switched on and generated" \
      "[ -x $MIG4 ] && mig4 && grep -qx 'de_DE.UTF-8 UTF-8' $lg/gen && grep -qx 'de_CH.UTF-8 UTF-8' $lg/gen &&
       ! grep -q 'xx_XX\|^C' $lg/gen && [ \"\$(grep -c . $lg/gen.log)\" -eq 1 ]"
printf 'de_CH.utf8\nde_DE.utf8\n' >> "$lg/have"; cp "$lg/gen" "$lg/gen.before"
check "migration 040-locale-gen: runs locale-gen or changes /etc/locale.gen when nothing is missing" \
      "mig4 && cmp -s $lg/gen $lg/gen.before && [ \"\$(grep -c . $lg/gen.log)\" -eq 1 ]"
# The same logic for Control Center → Language & Region (#42): /usr/local/lib/simpleos/locale-enable LOCALE…
LE=/usr/local/lib/simpleos/locale-enable
printf 'fr_FR.UTF-8 UTF-8\nsr_RS@latin UTF-8\n' >> "$lg/supported"
lenable() { SIMPLEOS_LOCALE_GEN=$lg/gen SIMPLEOS_SUPPORTED=$lg/supported SIMPLEOS_LOCALE_GEN_CMD=${LE_GEN:-$lg/locale-gen} \
            SIMPLEOS_LOCALE_A_CMD="cat $lg/have" "$LE" "$@" >/dev/null 2>&1; }
check "locale-enable: new language (fr_FR, sr_RS@latin) not switched on, or locale-gen not run once" \
      "[ -x $LE ] && lenable fr_FR.UTF-8 sr_RS@latin xx_XX.UTF-8 C.UTF-8 && grep -qx 'fr_FR.UTF-8 UTF-8' $lg/gen &&
       grep -qx 'sr_RS@latin UTF-8' $lg/gen && ! grep -q 'xx_XX\|^C' $lg/gen && [ \"\$(grep -c . $lg/gen.log)\" -eq 2 ]"
check "locale-enable: a failing locale-gen counts as success" "! LE_GEN=false lenable fr_FR.UTF-8"
rm -rf "${lg:?}"
# Login keyring (#32): pam_gnome_keyring must start the daemon itself – with the systemd socket the login keyring created
# at the first login was not usable in that session (hook 17)
check "Keyring: gnome-keyring socket not masked or service masked (first login: programs ask for a new keyring)" \
      "[ \"\$(readlink /etc/systemd/user/gnome-keyring-daemon.socket)\" = /dev/null ] &&
       [ ! -e /etc/systemd/user/gnome-keyring-daemon.service ] &&
       grep -qE '^-?session[[:space:]]+optional[[:space:]]+pam_gnome_keyring.so auto_start' /etc/pam.d/lightdm &&
       grep -qE '^-?auth[[:space:]]+optional[[:space:]]+pam_gnome_keyring.so' /etc/pam.d/lightdm"
