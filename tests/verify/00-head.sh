#!/bin/sh
set -e
fail=0
# A check runs the program – with the dummies of 01-sandbox, a self-test, under Broadway – and looks at what it shows
# or calls, not at lines of its code: those break when the code moves while nothing changes for the person (#259).
# Text checks stay on purpose for: the root helpers and installer scripts (simpleos-system-setup, -post-install, …:
# they write /etc and run apt, not in this image), configuration files (.desktop, rc.xml, tint2rc, units, polkit) and
# "must never contain" rules (nmtui, sudo, fixed colors).
# (the name kept in _cn: a check that runs "set -- …" replaces $1, and its failure was reported as "0")
check() { _cn=$1; if ! eval "$2"; then echo "SIMPLEOS VERIFY FAILED: $_cn" >&2; fail=1; fi; }
# Load a Python tool as a module (#197): python3 -c "$PYLOAD; c = load('c', '/usr/local/bin/simpleos-control-center')".
# Same as the old SourceFileLoader(...).load_module() (also in sys.modules), which is deprecated and gone in Python 3.15.
PYLOAD="import sys, importlib.util as _u, importlib.machinery as _m; load = lambda n, p: [s := _u.spec_from_loader(n, _m.SourceFileLoader(n, p)), mod := _u.module_from_spec(s), sys.modules.__setitem__(n, mod), s.loader.exec_module(mod), mod][-1]"
# The functions of simpleos-system-setup for tests (#197): ". $SETUPLIB" sources the script with SIMPLEOS_SETUP_LIB=1
# (functions only, no action) instead of cutting line ranges out of it. Keeps the caller's PATH (mocks) and "set +u",
# English texts; the files it would write on this system stay untouched – a test sets its own.
# Every temporary file and folder of the hook lies under one folder, removed at the end (#222: before, ~55 were
# left behind in /tmp)
VERIFY_TMP=$(mktemp -d /tmp/simpleos-verify.XXXXXX)
# … also the ones of Python's tempfile, and what a program started here writes into its home folder (#272: logs, caches
# and pictures were in every ISO, /comp-words in its root folder). 99-end.sh compares the two lists
leftovers() { { find / -xdev -mindepth 1 -maxdepth 1; find /tmp /root /run /dev/shm /var/lib/NetworkManager -xdev -mindepth 1 ! -path "$VERIFY_TMP*"; } 2>/dev/null | LC_ALL=C sort; }
leftovers > "$VERIFY_TMP/before"
mkdir "$VERIFY_TMP/home"
export TMPDIR="$VERIFY_TMP" HOME="$VERIFY_TMP/home"
# Python syntax of one file, without writing bytecode next to it (py_compile left __pycache__ in /usr/local, #99, #251)
PYSYNTAX="python3 -c 'import ast, sys; ast.parse(open(sys.argv[1]).read())'"
MKTEMP_BIN=$(command -v mktemp)   # the program: "command -v mktemp" names the function below from here on
mktemp() { "$MKTEMP_BIN" -p "$VERIFY_TMP" "$@"; }
SETUPLIB=$(mktemp)
cat > "$SETUPLIB" <<'SLIB'
_sl_path=$PATH
SIMPLEOS_SETUP_LIB=1
. /usr/local/sbin/simpleos-system-setup
PATH=$_sl_path; set +u; unset SIMPLEOS_SETUP_LIB _sl_path
APT_STAMP= REBOOT_FLAG=
_t() { printf '%s' "$1"; }
# the real ones from i18n.sh (sourced in a subshell: as root without LANG it would export SIMPLEOS_LANG into the hook)
sos_locale_var() { (. /usr/local/lib/simpleos/i18n.sh && sos_locale_var "$@"); }
eval "$(sed -n 's/^\(c_run() {.*}\)$/\1/p' /usr/local/lib/simpleos/i18n.sh)"
SLIB
# set -e ends the hook at any failing command outside check() – without a word in build.log (1.2.2: twice). Say so.
verify_done=0
trap 'rc=$?; [ "$verify_done" = 1 ] || echo "SIMPLEOS VERIFY FAILED: the hook stopped early (exit $rc) – a command outside check() failed; run it with sh -x to find it" >&2; rm -rf "$VERIFY_TMP"' EXIT

for f in /usr/local/bin/simpleos-powermenu /usr/local/bin/simpleos-screenshot /usr/local/bin/simpleos-keybindings \
         /usr/local/bin/simpleos-help /usr/local/bin/simpleos-update /usr/local/bin/simpleos-usb-notify \
         /usr/local/bin/simpleos-welcome /usr/local/bin/simpleos-software /usr/local/bin/simpleos-browser \
         /usr/local/bin/simpleos-browser-select /usr/local/bin/simpleos-theme \
         /usr/local/bin/simpleos-welcome-wizard /usr/local/bin/simpleos-netinfo /usr/local/bin/simpleos-taskbar-select /usr/local/bin/simpleos-wifi \
         /usr/local/bin/simpleos-battery /usr/local/lib/simpleos/rofi-retry /usr/local/lib/simpleos/office-menu \
         /usr/local/bin/simpleos-dunst /usr/local/bin/simpleos-volume /usr/local/bin/simpleos-display \
         /usr/local/bin/simpleos-clipboard /usr/local/bin/simpleos-control-center /usr/local/bin/simpleos-software-center \
         /usr/local/bin/simpleos-bluetooth /usr/local/bin/simpleos-nightlight /usr/local/bin/simpleos-power \
         /usr/local/bin/simpleos-wallpaper /usr/local/bin/simpleos-admin-open /usr/local/bin/simpleos-copy-file \
         /usr/local/bin/simpleos-live /usr/local/bin/simpleos-install /usr/local/bin/simpleos-screensaver \
         /usr/local/lib/simpleos/greeter-screen /usr/local/sbin/simpleos-regdom \
         /usr/local/bin/simpleos-snap /usr/local/bin/simpleos-search /usr/local/bin/simpleos-dnd \
         /usr/local/bin/simpleos-picom /usr/local/bin/simpleos-backup /usr/local/bin/simpleos-cleaner \
         /usr/local/bin/simpleos-wallpaper-schedule /usr/local/bin/simpleos-progress /usr/local/bin/simpleos-taskmanager \
         /usr/local/sbin/simpleos-backup-helper /usr/local/sbin/simpleos-cleaner-helper /usr/local/sbin/simpleos-taskmanager-helper \
         /usr/local/bin/simpleos-drivers /usr/local/bin/simpleos-osd /usr/local/sbin/simpleos-live-tune /usr/local/bin/simpleos-keyboard-setup \
         /usr/local/bin/simpleos-setup /usr/local/bin/simpleos-camera /usr/local/lib/simpleos/locale-enable \
         /usr/local/bin/simpleos-scale /usr/local/bin/rofi /usr/local/lib/simpleos/greeter-wrapper /usr/local/lib/simpleos/session-wrapper \
         /usr/local/sbin/simpleos-post-install /usr/local/sbin/simpleos-efi-refresh \
         /usr/local/sbin/simpleos-system-setup; do
    check "$f missing or not executable" "[ -x '$f' ]"
done
# Every program is executable and every library without "#!" is not (#222: the list above did "chmod 0755" right
# before "[ -x ]", so it could never fail)
check "a program in /usr/local/bin, /usr/local/sbin or /usr/local/lib/simpleos is not executable (or a library is)" \
      "! find /usr/local/bin /usr/local/sbin /usr/local/lib/simpleos -type f | while read -r f; do
           if head -c 2 \"\$f\" | grep -q '#!'; then [ -x \"\$f\" ] || echo \"\$f\"; elif [ -x \"\$f\" ] && [ \"\${f#/usr/local/lib/}\" != \"\$f\" ]; then echo \"\$f\"; fi
       done | grep ."
check "/usr/local/bin or /usr/local/sbin holds something that is no program (a pyflakes wheel was in the ISO, #272)" \
      "! find /usr/local/bin /usr/local/sbin -type f | while read -r f; do head -c 2 \"\$f\" | grep -q '#!' || echo \"\$f\"; done | grep ."
for c in maim pactl rofi dm-tool notify-send flatpak gnome-software xdg-mime fastfetch pcmanfm kitty \
         pkexec lxpolkit debconf-set-selections ip nmcli nm-connection-editor lxrandr pavucontrol python3 \
         pkill setsid udiskie thunar systemctl loginctl apt xclip xrandr arandr timeout systemd-detect-virt dunst \
         viewnior atril mpv file-roller mousepad lspci lsusb lscpu gammastep rfkill file bluetoothctl blueman-manager xset \
         dbus-run-session findmnt udiskie-umount broadwayd xdotool wmctrl xprop xwininfo timeshift dunstctl \
         gtk-launch journalctl glxinfo ufw earlyoom powerprofilesctl fwupdmgr gnome-disks lpstat lpadmin system-config-printer simple-scan scanimage ipp-usb xdg-user-dirs-update git xss-lock systemd-inhibit; do
    check "program $c missing" "command -v $c >/dev/null"
done
for rc in /etc/skel/.config/openbox/rc.xml /home/simple/.config/openbox/rc.xml; do
    for key in W-x Print S-Print W-v W-a W-p W-i C-S-Escape XF86AudioRaiseVolume XF86AudioLowerVolume XF86AudioMute W-h W-S-question W-b W-n W-l XF86AudioPlay XF86AudioPause XF86AudioNext XF86AudioPrev XF86PowerOff; do
        check "keybinding $key missing in $rc" "grep -q 'keybind key=\"$key\"' '$rc'"
    done
done
check "Flathub remote missing" "flatpak remotes --system --columns=name | grep -qx flathub"
for f in /etc/xdg/mimeapps.list /usr/share/applications/defaults.list; do
    check "browser default missing in $f" "grep -q 'x-scheme-handler/https=firefox-esr.desktop' '$f'"
done
