new_sandbox; helper_mocks   # this part's own $wt and dummies (01-sandbox.sh, #222)
# ---- Dual boot with Windows (#46): clock in local time like Windows, fast-startup hint
printf "menuentry 'Windows Boot Manager (on /dev/sda1)' --class windows --class os \$menuentry_id_option 'osprober-efi' {\n}\n" > "$wt/grub-win.cfg"
printf "menuentry 'Debian GNU/Linux' --class debian --class gnu-linux --class os {\n}\n" > "$wt/grub-lin.cfg"
# GRUB's menu is 0600 on installed systems (Calamares): also UEFI boot entries and NTFS on an internal disk count
mkdir -p "$wt/efivars-win" "$wt/efivars-lin"
printf '\007\000\000\000\001\000\000\000\074\000' > "$wt/efivars-win/Boot0000-8be4df61-93ca-11d2-aa0d-00e098032b8c"
python3 -c "import sys; open(sys.argv[1], 'ab').write('Windows Boot Manager'.encode('utf-16-le') + b'\0\0')" "$wt/efivars-win/Boot0000-8be4df61-93ca-11d2-aa0d-00e098032b8c"
python3 -c "import sys; open(sys.argv[1], 'wb').write(b'\7\0\0\0' + 'Simple OS'.encode('utf-16-le'))" "$wt/efivars-lin/Boot0001-8be4df61-93ca-11d2-aa0d-00e098032b8c"
lsblk_mock() {  # internal NTFS (Windows on a BIOS PC) | usb NTFS (a USB drive) | none
    case "$1" in
        internal) j='{"blockdevices":[{"name":"sda","fstype":null,"rm":false,"tran":"sata","type":"disk","children":[{"name":"sda1","fstype":"ntfs","rm":false,"tran":null,"type":"part"},{"name":"sda2","fstype":"ext4","rm":false,"tran":null,"type":"part"}]}]}' ;;
        usb) j='{"blockdevices":[{"name":"sda","fstype":null,"rm":false,"tran":"sata","type":"disk","children":[{"name":"sda1","fstype":"ext4","rm":false,"tran":null,"type":"part"}]},{"name":"sdb","fstype":null,"rm":true,"tran":"usb","type":"disk","children":[{"name":"sdb1","fstype":"ntfs","rm":true,"tran":null,"type":"part"}]}]}' ;;
        *) j='{"blockdevices":[]}' ;;
    esac
    printf '#!/bin/sh\necho %s\n' "'$j'" > "$wt/mock/lsblk"; chmod 0755 "$wt/mock/lsblk"
}
wp() {  # GRUB_CFG EFIVARS LSBLK -> True/False
    lsblk_mock "$3"
    ccpy SIMPLEOS_GRUB_CFG="$1" SIMPLEOS_EFIVARS="$2" python3 -c "$CCL; print(c.windows_present())"
}
check "Control Center: Windows not recognized (dual-boot clock) – boot menu, UEFI entry or internal NTFS" \
      "[ \"\$(wp $wt/grub-win.cfg /nonexistent none)\" = True ] && [ \"\$(wp /nonexistent $wt/efivars-win none)\" = True ] &&
       [ \"\$(wp /nonexistent /nonexistent internal)\" = True ]"
check "Control Center: Windows found where there is none (Linux only, NTFS USB drive)" \
      "[ \"\$(wp $wt/grub-lin.cfg $wt/efivars-lin none)\" = False ] && [ \"\$(wp /nonexistent /nonexistent usb)\" = False ]"
rm -rf "$wt/efivars-win" "$wt/efivars-lin" "$wt/mock/lsblk"
check "post-install: no local-time clock with Windows on the disk" \
      "grep -qF -- \"grep -qs -- '--class windows' /boot/grub/grub.cfg\" /usr/local/sbin/simpleos-post-install &&
       grep -qF 'hwclock --systohc --localtime' /usr/local/sbin/simpleos-post-install"
# Debian 13 has it in a package of its own (util-linux-extra); without it the clock next to Windows was only noted as local
# time, not set
check "post-install: hwclock is missing (util-linux-extra)" "command -v hwclock >/dev/null"
# Installed offline, the live session's time is Windows' local time read as UTC: hwclock must not write it back
check "post-install: writes the hardware clock without knowing the time is right (offline dual-boot install)" \
      "grep -q 'clock_synced && hwclock --systohc --localtime' /usr/local/sbin/simpleos-post-install"
# the sync test itself runs: 0 = synchronized, 1 = not – never a Python error
cs=$(sed -n "s/^    \(python3 -c '.*adjtimex.*'\) 2>.*/\1/p" /usr/local/sbin/simpleos-post-install)
check "post-install: clock sync test (adjtimex) broken" "[ -n \"\$cs\" ] && { sh -c \"\$cs\"; [ \$? -le 1 ]; }"
rm -f "$wt/grub-win.cfg" "$wt/grub-lin.cfg"

# ---- Calendar of the taskbar clock (#45)
CAL=/usr/local/bin/simpleos-calendar
check "calendar: Python syntax error" "python3 -c 'import ast, sys; ast.parse(open(sys.argv[1]).read())' $CAL"
check "calendar: popup outside the work area (taskbar bottom/top, screen edges)" "python3 -c \"
$PYLOAD; k = load('k', '$CAL')
assert k.place(1900, 1060, 300, 320, (0, 0, 1920, 1030)) == (1612, 702), k.place(1900, 1060, 300, 320, (0, 0, 1920, 1030))
assert k.place(1900, 10, 300, 320, (0, 40, 1920, 1040)) == (1612, 48)
assert k.place(5, 1060, 300, 320, (0, 0, 1366, 728)) == (8, 400)
assert k.place(2500, 1060, 300, 320, (1920, 0, 1280, 1000))[0] == 2350\""
# #81: dates in the order of the language (calendar header, clock tooltip, second line of the clock) – before, every
# language got the US order with translated names ("Oktober 20, 2026")
DF=/usr/local/lib/simpleos/date-formats
check "date formats: missing/syntax error" "[ -x $DF ] && sh -n $DF"
dfm() {   # LANG date_fmt d_fmt -> "short=…|long=…|full=…|"
    env -i LANG="$1" SIMPLEOS_DATE_FMT="$2" SIMPLEOS_D_FMT="$3" PATH=/usr/bin:/bin sh $DF | tr '\n' '|'
}
check "date formats: US English changed" \
      '[ "$(dfm en_US.UTF-8 "%a %b %e %r %Z %Y" "%m/%d/%Y")" = "short=%a, %b %-d|long=%B %-d, %Y|full=%A, %B %-d, %Y|" ]'
check "date formats: C/unknown language not the US forms of before" '[ "$(dfm "" "" "")" = "short=%a, %b %-d|long=%B %-d, %Y|full=%A, %B %-d, %Y|" ]'
check "date formats: German not '20. Oktober 2026'" \
      '[ "$(dfm de_DE.UTF-8 "%a %-d. %b %H:%M:%S %Z %Y" "%d.%m.%Y")" = "short=%a, %-d. %b|long=%-d. %B %Y|full=%A, %-d. %B %Y|" ]'
check "date formats: Swiss German without the dot after the day (glibc's de_CH date_fmt lacks it)" \
      '[ "$(dfm de_CH.UTF-8 "%a %d %b %Y %T %Z" "%d.%m.%Y")" = "short=%a, %-d. %b|long=%-d. %B %Y|full=%A, %-d. %B %Y|" ]'
check "date formats: British/French not day first" \
      '[ "$(dfm en_GB.UTF-8 "%a %e %b %H:%M:%S %Z %Y" "%d/%m/%y")" = "short=%a, %-d %b|long=%-d %B %Y|full=%A, %-d %B %Y|" ] &&
       [ "$(dfm fr_FR.UTF-8 "%a %d %b %Y %T %Z" "%d/%m/%Y")" = "short=%a, %-d %b|long=%-d %B %Y|full=%A, %-d %B %Y|" ]'
check "date formats: Japanese without 年月日" \
      '[ "$(dfm ja_JP.UTF-8 "%Y年 %b %e日 %A %H:%M:%S %Z" "%Y年%m月%d日")" = "short=%-m月%-d日 (%a)|long=%Y年%-m月%-d日|full=%Y年%-m月%-d日 %A|" ]'
check "date formats: Hungarian not year first" \
      '[ "$(dfm hu_HU.UTF-8 "%Y. %b. %-e., %A, %H:%M:%S %Z" "%Y-%m-%d")" = "short=%a, %b %-d.|long=%Y. %B %-d.|full=%Y. %B %-d., %A|" ]'
printf '#!/bin/sh\necho short=x\necho "long=%%-d. %%B %%Y"\n' > "$wt/date-formats"; chmod 0755 "$wt/date-formats"
check "calendar: header not in the order of the language (#81)" \
      "SIMPLEOS_DATE_FORMATS=$wt/date-formats python3 -c \"
$PYLOAD; k = load('k', '$CAL')
assert k.long_date_format() == '%-d. %B %Y', k.long_date_format()\""
check "calendar: without the helper no US fallback" \
      "SIMPLEOS_DATE_FORMATS=$wt/missing python3 -c \"
$PYLOAD; k = load('k', '$CAL')
assert k.long_date_format() == '%B %-d, %Y', k.long_date_format()\""
rm -f "$wt/date-formats"
for home in /etc/skel /home/simple; do
    check "tint2: a click on the clock does not open the calendar in $home" \
          "grep -qx 'clock_lclick_command = /usr/local/bin/simpleos-calendar' '$home/.config/tint2/tint2rc'"
done

# ---- "What's new" window after an update (simpleos-whats-new, 1.0.5)
WN=/usr/local/bin/simpleos-whats-new
VID=$(sed -n 's/^VERSION_ID="\{0,1\}\([^"]*\)"\{0,1\}$/\1/p' /usr/lib/os-release)
check "whats-new: notes are not for this version ($VID)" "[ \"\$(head -n1 /usr/share/simpleos/whats-new)\" = '# Simple OS $VID' ]"
check "whats-new: notes without bullets" "[ \"\$($WN --print | grep -c '^- ')\" -ge 2 ]"
check "whats-new: not started at sign-in" "grep -qx '(sleep 8; simpleos-whats-new --login) &' /etc/skel/.config/openbox/autostart"
check "whats-new: missing in Menu → Help" "grep -A1 'label=\"What&apos;s New\"' /etc/skel/.config/openbox/menu.xml | grep -qF '<command>$WN</command>'"
wn() {  # expected (show|skip) – the account's config folder in $wt/wn
    r=$($ENV -i HOME="$wt/home" XDG_CONFIG_HOME="$wt/wn" PATH="$wt/mock:/usr/bin:/bin" SIMPLEOS_OS_RELEASE="$wt/wn-osr" \
        SIMPLEOS_WHATS_NEW="$wt/wn-notes" SIMPLEOS_WHATS_NEW_DRY=1 python3 $WN --login 2>&1)
    [ "$r" = "$1" ]
}
printf '# Simple OS 2.0.1\n- **New** thing\n' > "$wt/wn-notes"
printf 'VERSION_ID="2.0.1"\n' > "$wt/wn-osr"
printf '#!/bin/sh\nexit 1\n' > "$wt/mock/simpleos-live"; chmod 0755 "$wt/mock/simpleos-live"
rm -rf "$wt/wn"
check "whats-new: shown on a fresh account" "wn skip && wn skip"
rm -rf "$wt/wn"; mkdir -p "$wt/wn/simpleos"; touch "$wt/wn/simpleos/wizard-done"
check "whats-new: not shown once after the update (or shown twice)" "wn show && wn skip"
printf 'VERSION_ID="2.0.2"\n' > "$wt/wn-osr"
check "whats-new: shown without notes for the version" "wn skip"
printf '# Simple OS 2.0.2\n- x\n' > "$wt/wn-notes"
printf 'seen=2.0.1\nshow=no\n' > "$wt/wn/simpleos/whats-new"
check "whats-new: shown although switched off" "wn skip && grep -qx 'seen=2.0.2' $wt/wn/simpleos/whats-new"
# #79: an account from before 1.0.5 with the Setup Wizard closed by its X (no wizard-done, no state) – the user
# migration (runs only for accounts that existed before the edition) makes it show "What's new" once
MIG7=/usr/share/simpleos/edition/migrations/user/070-whats-new-existing-account
rm -rf "$wt/wn"
check "migration 070-whats-new-existing-account: account from before 1.0.5 never gets 'What's new' (#79)" \
      "[ -x $MIG7 ] && $ENV -i HOME=$wt/home XDG_CONFIG_HOME=$wt/wn PATH=/usr/bin:/bin sh $MIG7 && wn show && wn skip"
mkdir -p "$wt/wn/simpleos"; printf 'seen=2.0.2\nshow=no\n' > "$wt/wn/simpleos/whats-new"
check "migration 070-whats-new-existing-account: changes an existing What's new state" \
      "$ENV -i HOME=$wt/home XDG_CONFIG_HOME=$wt/wn PATH=/usr/bin:/bin sh $MIG7 && grep -qx 'seen=2.0.2' $wt/wn/simpleos/whats-new &&
       grep -qx 'show=no' $wt/wn/simpleos/whats-new && [ \$(wc -l < $wt/wn/simpleos/whats-new) -eq 2 ]"
rm -rf "$wt/wn" "$wt/wn-notes" "$wt/wn-osr" "$wt/mock/simpleos-live"
# 2.0 "Rigi": every account from 1.x moves to the peach accent – taskbar, Rofi, Openbox copy and state together
# (before: peach window borders, blue taskbar, and a color change later never reached the taskbar)
MIG20=/usr/share/simpleos/edition/migrations/user/200-rigi-peach-accent
rp=$wt/rigi; rm -rf "$rp"; mkdir -p "$rp/cfg/tint2" "$rp/cfg/rofi" "$rp/cfg/simpleos" "$rp/home/.themes/SimpleOS/openbox-3"
sed 's/#fab387/#cba6f7/gI' /etc/skel/.config/tint2/tint2rc > "$rp/cfg/tint2/tint2rc"
sed -e 's/#fab387;/#cba6f7;/I' -e 's/^\( *sel: *\)#[0-9a-f]*;/\1#cba6f759;/' /etc/skel/.config/rofi/config.rasi > "$rp/cfg/rofi/config.rasi"
printf 'mode=dark\naccent=mauve\n' > "$rp/cfg/simpleos/theme"
check "migration 200-rigi-peach-accent: a mauve 1.x account is not peach afterwards" \
      "[ -x $MIG20 ] && $ENV -i HOME=$rp/home XDG_CONFIG_HOME=$rp/cfg PATH=/usr/bin:/bin sh $MIG20 &&
       cmp -s /etc/skel/.config/tint2/tint2rc $rp/cfg/tint2/tint2rc && cmp -s /etc/skel/.config/rofi/config.rasi $rp/cfg/rofi/config.rasi &&
       [ ! -e $rp/home/.themes/SimpleOS ] && [ \"\$(cat $rp/cfg/simpleos/theme)\" = \"\$(printf 'mode=dark\naccent=peach')\" ]"
# light mode, blue, no theme state at all, the taskbar badge (mauve/pink in its own block) and the other lines untouched
sed 's/#fab387/#89B4FA/gI' /etc/skel/.config/tint2/tint2rc > "$rp/cfg/tint2/tint2rc"
sed -e 's/#fab387;/#1e66f5;/I' -e 's/^\( *sel: *\)#[0-9a-f]*;/\1#1e66f540;/' /etc/skel/.config/rofi/config.rasi > "$rp/cfg/rofi/config.rasi"
printf 'mode=light\naccent=blue\n' > "$rp/cfg/simpleos/theme"
check "migration 200-rigi-peach-accent: light mode – taskbar or Rofi not peach (Latte), or the mode lost" \
      "$ENV -i HOME=$rp/home XDG_CONFIG_HOME=$rp/cfg PATH=/usr/bin:/bin sh $MIG20 &&
       cmp -s /etc/skel/.config/tint2/tint2rc $rp/cfg/tint2/tint2rc && grep -qE '^ *accent: *#fe640b;' $rp/cfg/rofi/config.rasi && grep -qE '^ *sel: *#fe640b40;' $rp/cfg/rofi/config.rasi &&
       grep -qx 'mode=light' $rp/cfg/simpleos/theme && grep -qx 'accent=peach' $rp/cfg/simpleos/theme"
rm -rf "$rp/cfg/simpleos" "$rp/cfg/rofi" "$rp/home/.themes"
check "migration 200-rigi-peach-accent: an account without theme state, Rofi or Openbox copy fails" \
      "$ENV -i HOME=$rp/home XDG_CONFIG_HOME=$rp/cfg PATH=/usr/bin:/bin sh $MIG20 && grep -qx 'mode=dark' $rp/cfg/simpleos/theme"
rm -rf "$rp"

# ---- Background loops after signing out and in again (KillUserProcesses=no keeps the old session's loop alive):
#      the new session's loop must take over, a second one in the same session must quit
cat > "$wt/single.sh" <<'SINGLE'
SOS_NAME=single-test; . /usr/local/lib/simpleos/common.sh
sos_single_instance "$1" || exit 3
sleep 30
SINGLE
check "common.sh: a loop of a signed-out session blocks the new session (night light, wallpaper, update check)" \
      "rm -f $wt/single.pid; XDG_SESSION_ID=3 dash $wt/single.sh $wt/single.pid & a=\$!; sleep 0.5
       XDG_SESSION_ID=3 dash $wt/single.sh $wt/single.pid; r=\$?
       XDG_SESSION_ID=7 dash $wt/single.sh $wt/single.pid & b=\$!; sleep 0.5
       ok=0; [ \$r -eq 3 ] && ! kill -0 \$a 2>/dev/null && kill -0 \$b 2>/dev/null && [ \"\$(cat $wt/single.pid)\" = \"\$b 7\" ] && ok=1
       kill \$a \$b 2>/dev/null; [ \$ok -eq 1 ]"
for t in simpleos-nightlight simpleos-update; do   # simpleos-wallpaper-schedule: no loop of its own since #215
    check "$t: background loop without the session check (keeps running after signing out)" \
          "grep -q 'sos_single_instance ' /usr/local/bin/$t && grep -q 'sos_session_alive || exit 0' /usr/local/bin/$t"
done
rm -f "$wt/single.sh" "$wt/single.pid"

# ---- edition: merging the menu into an installed account (no installer block) whose base/new still have it. diff3
#      lined up that same deletion differently on both sides -> conflict -> the account kept its old menu (1.0.5)
mm=$wt/menumerge; mkdir -p "$mm"
sed -n '/^merge_file()/,/^}/p' /usr/local/lib/simpleos/edition > "$mm/f.sh"
# new = the installed /etc/skel (block removed); base = an older edition that still had the block and the 1.0.4 order
# (Terminal right after Search) – the exact case that conflicted
sed '/simpleos-installer-begin/,/simpleos-installer-end/d' /etc/skel/.config/openbox/menu.xml > "$mm/new"
python3 - "$mm" <<'PY'
import re, sys
s = open('/etc/skel/.config/openbox/menu.xml').read()
term = re.search(r'    <item label="Terminal".*?</item>\n', s, re.S).group(0)
s = s.replace(term, '')
i = s.index('    <item label="Files"')
open(sys.argv[1] + '/base', 'w').write(s[:i] + term + s[i:])
PY
sed '/simpleos-installer-begin/,/simpleos-installer-end/d' "$mm/base" > "$mm/user"
SIMPLEOS_OFFICE_APPS="writer calc" sh /usr/local/lib/simpleos/office-menu "$mm/user"
check "edition: the menu does not merge into an installed account (installer block removed, office entries)" \
      "(. $mm/f.sh; merge_file $mm/user $mm/base $mm/new) &&
       [ \$(grep -n 'label=\"Terminal\"' $mm/user | cut -d: -f1) -gt \$(grep -n 'label=\"Files\"' $mm/user | cut -d: -f1) ] &&
       grep -q 'LibreOffice Calc' $mm/user && ! grep -q 'simpleos-installer-begin' $mm/user &&
       python3 -c 'import sys, xml.dom.minidom as m; m.parse(sys.argv[1])' $mm/user"
rm -rf "$mm"

# ---- Bluetooth: battery level of headphones needs BlueZ's experimental interfaces (#37)
check "bluetoothd without --experimental (no headphone battery level)" \
      "systemctl cat bluetooth.service 2>/dev/null | grep -qx 'ExecStart=/usr/libexec/bluetooth/bluetoothd --experimental' ||
       grep -qx 'ExecStart=/usr/libexec/bluetooth/bluetoothd --experimental' /etc/systemd/system/bluetooth.service.d/10-simpleos-experimental.conf"
check "bluetoothd binary moved (drop-in starts nothing)" "[ -x /usr/libexec/bluetooth/bluetoothd ]"
# The drop-in only works after bluetoothd starts again: an update to 1.0.5 must ask for a restart (migration 060)
MIG6=/usr/share/simpleos/edition/migrations/system/060-bluetooth-restart
br=$(mktemp -d)
check "migration 060-bluetooth-restart: no restart asked for while bluetoothd runs without --experimental" \
      "[ -x $MIG6 ] && SIMPLEOS_BLUETOOTHD_CMDLINE='/usr/libexec/bluetooth/bluetoothd' SIMPLEOS_REBOOT_FLAG=$br/flag sh $MIG6 >/dev/null &&
       [ -e $br/flag ] && grep -qx simpleos $br/flag.pkgs"
check "migration 060-bluetooth-restart: asks for a restart although bluetoothd already has --experimental (or is not running)" \
      "rm -f $br/flag && SIMPLEOS_BLUETOOTHD_CMDLINE='/usr/libexec/bluetooth/bluetoothd --experimental' SIMPLEOS_REBOOT_FLAG=$br/flag sh $MIG6 &&
       SIMPLEOS_BLUETOOTHD_CMDLINE= SIMPLEOS_REBOOT_FLAG=$br/flag sh $MIG6 && [ ! -e $br/flag ]"
# Ctrl+Alt+F7 at the lock screen went back to the unlocked desktop (the lock is LightDM's greeter on its own VT)
check "Xorg: VT switching on – Ctrl+Alt+F7 leaves the lock screen to the unlocked desktop" \
      "grep -qE '^ *Option +\"DontVTSwitch\" +\"true\"' /etc/X11/xorg.conf.d/50-simpleos-no-vt-switch.conf && grep -q '^Section \"ServerFlags\"' /etc/X11/xorg.conf.d/50-simpleos-no-vt-switch.conf"
MIG13=/usr/share/simpleos/edition/migrations/system/130-lock-vt-restart
check "migration 130-lock-vt-restart: no restart asked for while an X server runs without the VT switch lock" \
      "[ -x $MIG13 ] && SIMPLEOS_XORG_RUNNING=1 SIMPLEOS_REBOOT_FLAG=$br/flag sh $MIG13 >/dev/null && [ -e $br/flag ] && grep -qx simpleos $br/flag.pkgs"
check "migration 130-lock-vt-restart: asks for a restart without an X server" \
      "rm -f $br/flag && SIMPLEOS_XORG_RUNNING=0 SIMPLEOS_REBOOT_FLAG=$br/flag sh $MIG13 && [ ! -e $br/flag ]"
# GHSA-h8vj-xf6h-2h2j: Alt+SysRq+R took the keyboard from the X server, then the kernel switched to the unlocked desktop
# with Alt+F7 (DontVTSwitch does not cover it); a second account brought up the locked session with "loginctl activate"
SQ=/etc/sysctl.d/90-simpleos-sysrq.conf
check "SysRq: keyboard control on (bit 4) – Alt+SysRq+R, Alt+F7 leaves the lock screen (GHSA-h8vj)" \
      "v=\$(sed -n 's/^kernel\.sysrq *= *\([0-9]*\) *\$/\\1/p' $SQ) && [ -n \"\$v\" ] && [ \$((v & 4)) -eq 0 ] && [ \$((v & 1)) -eq 0 ]"
# systemd-sysctl reads all sysctl.d folders sorted by file name, the last value wins (Debian's 50-default.conf: 438)
check "SysRq: a sysctl.d file after 90-simpleos-sysrq.conf sets kernel.sysrq again" \
      "! for f in /etc/sysctl.d/*.conf /usr/lib/sysctl.d/*.conf /usr/local/lib/sysctl.d/*.conf; do
           case \"\${f##*/}\" in 90-simpleos-sysrq.conf) continue ;; esac
           [ \"\${f##*/}\" \\> 90-simpleos-sysrq.conf ] && grep -qE '^[[:space:]]*kernel\.sysrq' \"\$f\" && echo \"\$f\"
       done | grep -q ."
check "SysRq: /etc/sysctl.conf sets kernel.sysrq (read through 99-sysctl.conf, after Simple OS)" \
      "! grep -qE '^[[:space:]]*kernel\.sysrq' /etc/sysctl.conf 2>/dev/null"
MIG14=/usr/share/simpleos/edition/migrations/system/140-lock-sysrq
printf '#!/bin/sh\necho "$*" > %s/sysctl.args\n' "$br" > "$br/sysctl"; chmod 0755 "$br/sysctl"
check "migration 140-lock-sysrq: the SysRq setting is not applied to the running system" \
      "[ -x $MIG14 ] && SIMPLEOS_SYSCTL=$br/sysctl sh $MIG14 >/dev/null && grep -qx -- '-q -p $SQ' $br/sysctl.args"
check "migration 140-lock-sysrq: fails when sysctl fails" "SIMPLEOS_SYSCTL=false sh $MIG14 >/dev/null"
PS=/etc/polkit-1/rules.d/50-simpleos-no-session-switch.rules
check "Polkit: an account may switch to another (locked) session – loginctl activate (GHSA-h8vj)" \
      "grep -q 'action.id == \"org.freedesktop.login1.chvt\"' $PS && grep -q 'polkit.Result.NO' $PS &&
       [ \"\$(stat -c %a $PS)\" = 644 ] && [ \"\$(stat -c '%a %G' /etc/polkit-1/rules.d)\" = '750 polkitd' ]"
rm -rf "${br:?}"
SCL="$PYLOAD; s = load('s', '$SC')"
printf '#!/bin/sh\n[ "$1 $2" = "list --app" ] && printf "com.discordapp.Discord\\tsystem\\nus.zoom.Zoom\\tuser\\n"\nexit 0\n' > "$wt/mock/flatpak"
printf '#!/bin/sh\ncase "$*" in *libreoffice-writer*) echo "install ok installed" ;; esac\n' > "$wt/mock/dpkg-query"
chmod 0755 "$wt/mock/flatpak" "$wt/mock/dpkg-query"
check "Software Center: status/commands wrong" "ccpy python3 -c \"$SCL
by = {a[0]: a for a in s.CATALOG}
for k in ('steam', 'libreoffice', 'discord', 'spotify', 'vlc'):
    assert k in by, k
assert s.status(by['discord']) == 'installed' and s.status(by['spotify']) == 'available'
assert s.status(by['libreoffice']) == 'installed' and s.status(by['steam']) == 'available'
assert s.install_cmd(by['steam']) == ['pkexec', '/usr/local/sbin/simpleos-system-setup', '--gaming']
assert s.install_cmd(by['devtools']) == ['pkexec', '/usr/local/sbin/simpleos-system-setup', '--devtools']
assert by['steam'][1] == 'Gaming Support' and by['bottles'][1] == 'SOS Bridge' and by['devtools'][1] == 'Developer Tools'
assert s.install_cmd(by['libreoffice']) == ['pkexec', '/usr/local/sbin/simpleos-system-setup', '--office', 'libreoffice']
assert s.install_cmd(by['spotify']) == ['/usr/local/lib/simpleos/flathub-install', '--run', 'com.spotify.Client', '--no-window']
assert s.remove_cmd(by['discord'])[:2] == ['flatpak', 'uninstall'] and s.remove_cmd(by['steam']) is None
fl = s.flatpak_installed()
assert fl == {'com.discordapp.Discord': 'system', 'us.zoom.Zoom': 'user'}, fl
assert s.status(by['zoom'], fl) == 'installed'
assert s.remove_cmd(by['discord'], fl['com.discordapp.Discord'])[2] == '--system'
assert s.remove_cmd(by['zoom'], fl['us.zoom.Zoom'])[2] == '--user'
assert s.matches(by['discord'], 'chat', 'All') and not s.matches(by['discord'], '', 'Games')
assert 'password' in s.explain(126, '') and 'internet' in s.explain(1, 'Could not resolve host')
perm = 'org.onlyoffice.desktopeditors permissions:\\n    ipc  network  pulseaudio\\nerror: something else'
assert 'internet' not in s.explain(1, perm), s.explain(1, perm)
assert 'space' in s.explain(1, 'error: min-free-space-size 500MB would be exceeded')
assert 'space' in s.explain(127, '[Errno 28] No space left on device') and 'missing' in s.explain(127, 'No such file or directory')
assert s.remaining(1, 0) == '' and 'min left' in s.remaining(10, __import__('time').monotonic() - 120)
assert len({a[0] for a in s.CATALOG}) == len(s.CATALOG)\""
# #207: one rule for "installed" – the wizard and the Software Center agree: packages and Flatpak apps, not files (a gcc
# from elsewhere, a Steam launcher left behind); Developer Tools only with VSCodium too
m207=$wt/m207; mkdir -p "$m207"
printf '#!/bin/sh\n[ "$1 $2" = "list --app" ] && printf "com.usebottles.bottles\\tuser\\n$FP207"\nexit 0\n' > "$m207/flatpak"
printf '#!/bin/sh\ncase " $DEB207 " in *" $3 "*) echo "install ok installed" ;; esac\n' > "$m207/dpkg-query"
printf '#!/bin/sh\nexit 0\n' > "$m207/gcc"
chmod 0755 "$m207/flatpak" "$m207/dpkg-query" "$m207/gcc"
check "Setup Wizard and Software Center disagree whether a component is installed (#207)" \
      "env PATH=$m207:\$PATH SIMPLEOS_WIZARD_DRYRUN=1 DEB207='build-essential' FP207='' python3 -c \"$WZ
s = load('s', '$SC'); by = {a[0]: a for a in s.CATALOG}
want = {'gaming': False, 'devtools': False, 'bridge': True}
for key, row in (('gaming', 'steam'), ('devtools', 'devtools'), ('bridge', 'bottles')):
    assert w.component_installed(key) == want[key] == (s.status(by[row]) == 'installed'), key
from simpleos import components; assert components.state() == want, components.state()\" &&
       env PATH=$m207:\$PATH SIMPLEOS_WIZARD_DRYRUN=1 DEB207='steam-installer build-essential' FP207='com.vscodium.codium\tsystem\n' python3 -c \"$WZ
s = load('s', '$SC'); by = {a[0]: a for a in s.CATALOG}
assert w.component_installed('gaming') and w.component_installed('devtools') and s.status(by['devtools']) == 'installed'\""
rm -rf "$m207"
# The helper must know every system action (otherwise it rejects it)
sc_actions=$(python3 -c "$PYLOAD; s = load('s', '$SC'); print(' '.join(a[6].split('|')[0].split()[0] for a in s.CATALOG if a[5] == 'system'))")
check "Software Center: its system actions could not be read (#251: the loop below would check nothing)" "[ -n \"\$sc_actions\" ]"
for a in $sc_actions; do
    check "Software Center: the helper does not know $a" "grep -q -- '        $a)' /usr/local/sbin/simpleos-system-setup"
done
rm -f "$wt/mock/flatpak" "$wt/mock/dpkg-query"
if command -v broadwayd >/dev/null && command -v dbus-run-session >/dev/null; then
    # the real one by its path: $wt/mock has a dbus-run-session dummy (Thunar actions above) that comes first in PATH –
    # up to 1.0.5 it answered every self-test below with exit 0 and no window was ever built (#76 went through that way)
    DRS=$(command -v dbus-run-session)
    # A Broadway server for one program (one for all did not work: it does not outlive a client, #222). Server and
    # program share XDG_RUNTIME_DIR, which names the socket (display :17 -> an abstract socket
    # "@$XDG_RUNTIME_DIR/broadway18.socket", no file – it ends with the server); ready when it is listed in
    # /proc/net/unix – at most 5 s (before: a fixed second per program)
    bw_start() {
        mkdir -p "$wt/bw"; chmod 0700 "$wt/bw"
        # its web server only on 127.0.0.1 (#252: GTK's default is every interface – a Control Center running as
        # root in the chroot, reachable without a password from the build host's network)
        env XDG_RUNTIME_DIR="$wt/bw" HOME="$wt/home" broadwayd --address 127.0.0.1 :17 >/dev/null 2>&1 &
        bwpid=$!
        for _ in $(seq 50); do grep -qF "@$wt/bw/broadway18.socket" /proc/net/unix && break; sleep 0.1; done
    }
    # NET=…: the Control Center once more with a Wi-Fi device (nmcli dummy), online and offline – the build has no
    # Wi-Fi, so the plain run never fills the Wi-Fi page's list (#76 slipped through that way)
    # HW=1: the Control Center once more on a "laptop" ($wt/cchw first in PATH): battery, backlight, power profiles,
    # a screen, a recommended driver – rows that only show with that hardware (#259: checked on the page below)
    mkdir -p "$wt/cchw" "$wt/cchw/ps/BAT0"
    echo 80 > "$wt/cchw/ps/BAT0/capacity"; echo "Not charging" > "$wt/cchw/ps/BAT0/status"
    cat > "$wt/cchw/simpleos-power" <<'MOCK'
#!/bin/sh
case "$1" in
    --get) printf 'screen_off=600\nlock=on\ncharge_limit=off\n' ;;
    --profile) [ -n "$2" ] || printf 'current=balanced\navailable=power-saver balanced performance\n' ;;
esac
exit 0
MOCK
    printf '#!/bin/sh\n[ "$1 $2" = "brightness get" ] && echo 70\nexit 0\n' > "$wt/cchw/simpleos-osd"
    printf '#!/bin/sh\nexit 0\n' > "$wt/cchw/simpleos-battery"
    cat > "$wt/cchw/simpleos-drivers" <<'MOCK'
#!/bin/sh
[ "$1" = --json ] && echo '{"gpu": [{"name": "Intel UHD", "status": "ok"}], "wifi": [], "cpu": {"name": "Core i5", "status": "ok"}, "recommended": ["firmware-misc-nonfree"]}'
exit 0
MOCK
    cat > "$wt/cchw/xrandr" <<'MOCK'
#!/bin/sh
cat <<XR
Screen 0: minimum 8 x 8, current 1920 x 1080, maximum 32767 x 32767
eDP-1 connected primary 1920x1080+0+0 (normal left inverted right x axis y axis) 344mm x 194mm
   1920x1080     60.00*+  48.00
   1280x720      60.00
HDMI-1 disconnected (normal left inverted right x axis y axis)
XR
MOCK
    # SIMPLEOS_CC_SELFTEST_ACT: after writing the pages down, every switch is flipped once, another sound output is
    # chosen and Connect/Disconnect are clicked – these dummies write down
    # what that runs ($wt/cchw/calls); Windows in GRUB's menu (the clock row), two office suites and no choice yet
    printf '#!/bin/sh\necho "pkexec $*" >> %s/calls\n' "$wt/cchw" > "$wt/cchw/pkexec"
    printf '#!/bin/sh\necho "timedatectl $*" >> %s/calls\n[ "$1" = show ] && printf "Timezone=Europe/Zurich\\nNTP=yes\\nCanNTP=yes\\nNTPSynchronized=yes\\nLocalRTC=no\\n"\nexit 0\n' "$wt/cchw" > "$wt/cchw/timedatectl"
    printf '#!/bin/sh\necho "simpleos-dnd $*" >> %s/calls\n[ "$1" = --status ] && echo on\nexit 0\n' "$wt/cchw" > "$wt/cchw/simpleos-dnd"
    # two sound outputs and two paired headphones, one connected (#268: the Output chooser and Connect/Disconnect)
    cat > "$wt/cchw/pactl" <<MOCK
#!/bin/sh
case "\$*" in
    get-default-sink) echo speakers ;;
    "list sinks") printf 'Sink #1\n\tName: speakers\n\tDescription: Speakers\nSink #2\n\tName: hdmi\n\tDescription: TV\n' ;;
    get-*-volume*) echo "Volume: front-left: 26214 /  40% / -23.88 dB" ;;
    get-*-mute*) echo "Mute: no" ;;
    set-*) echo "pactl \$*" >> $wt/cchw/calls ;;
esac
exit 0
MOCK
    cat > "$wt/cchw/bluetoothctl" <<MOCK
#!/bin/sh
case "\$*" in
    list) echo "Controller 00:00:00:00:00:01 laptop [default]" ;;
    show) echo "	Powered: yes" ;;
    devices*) printf 'Device 11:22:33:44:55:66 Headset\nDevice 66:55:44:33:22:11 Speaker\n' ;;
    "info 11:"*) printf '\tPaired: yes\n\tConnected: no\n\tIcon: audio-headset\n' ;;
    "info 66:"*) printf '\tPaired: yes\n\tConnected: yes\n\tIcon: audio-card\n' ;;
    *) echo "bluetoothctl \$*" >> $wt/cchw/calls ;;
esac
exit 0
MOCK
    printf 'menuentry "Windows Boot Manager" --class windows --class os {\n}\n' > "$wt/cchw/grub.cfg"
    mkdir -p "$wt/cchw/data/applications"
    for o in lowriter:LibreOffice oowriter:ONLYOFFICE; do
        printf '[Desktop Entry]\nType=Application\nName=%s\nExec=%s %%f\nMimeType=application/vnd.openxmlformats-officedocument.wordprocessingml.document;\n' \
            "${o#*:}" "${o%%:*}" > "$wt/cchw/data/applications/${o%%:*}.desktop"
    done
    chmod 0755 "$wt/cchw/"simpleos-* "$wt/cchw/xrandr" "$wt/cchw/pkexec" "$wt/cchw/timedatectl" "$wt/cchw/pactl" "$wt/cchw/bluetoothctl"
    for app in "$CC|SIMPLEOS_CC_SELFTEST" "$CC|SIMPLEOS_CC_SELFTEST|NET=wifi" "$CC|SIMPLEOS_CC_SELFTEST|NET=wifi-down" \
               "$CC|SIMPLEOS_CC_SELFTEST|HW=1" "$CC|SIMPLEOS_CC_SELFTEST|SIMPLEOS_LIVE=1" \
               "$SC|SIMPLEOS_SC_SELFTEST" "/usr/local/bin/simpleos-taskmanager|SIMPLEOS_TM_SELFTEST" \
               "/usr/local/bin/simpleos-calendar|SIMPLEOS_CALENDAR_SELFTEST" "/usr/local/bin/simpleos-whats-new|SIMPLEOS_WHATS_NEW_SELFTEST" \
               "/usr/local/bin/simpleos-camera|SIMPLEOS_CAMERA_SELFTEST" \
               "/usr/local/bin/simpleos-camera|SIMPLEOS_CAMERA_SELFTEST|SIMPLEOS_CAMERA_TEST_SOURCE=videotestsrc is-live=true"; do
        prog=${app%%|*}; rest=${app#*|}; var=${rest%%|*}; net=; [ "$rest" = "$var" ] || net=${rest#*|}
        bw_start
        rc=0
        hw=; hwenv=; [ "$net" = HW=1 ] && hw="$wt/cchw:" &&
            hwenv="SIMPLEOS_CC_SELFTEST_ACT=1 SIMPLEOS_GRUB_CFG=$wt/cchw/grub.cfg XDG_DATA_HOME=$wt/cchw/data"
        # shellcheck disable=SC2086  # hwenv: several NAME=value words
        $ENV -i HOME="$wt/home" WT="$S" XDG_RUNTIME_DIR="$wt/bw" PATH="$hw$wt/mock:$wt/py:$wt/sys:/usr/bin:/bin" \
            SIMPLEOS_POWER_SUPPLY="$wt/cchw/ps" $hwenv \
            GDK_BACKEND=broadway BROADWAY_DISPLAY=:17 DISPLAY=:17 "$var=1" ${net:+"$net"} \
            SIMPLEOS_CC_SELFTEST_DUMP="$wt/ccpages${net:+-$net}.tsv" \
            timeout 90 "$DRS" -- python3 "$prog" >"$S/gui" 2>&1 || rc=$?
        kill "$bwpid" 2>/dev/null || true
        wait "$bwpid" 2>/dev/null || true
        check "$prog${net:+ ($net)}: GUI self-test (Broadway) exit $rc – $(grep -m1 -E 'Error|error' "$S/gui" 2>/dev/null)" "[ $rc -eq 0 ]"
    done
    # #259: what the Control Center's pages show (the self-test above writes it down: PAGE, KIND, TEXT) – instead of
    # lines of its code, which break the check when the code moves (#200 splits it) while nothing changes on screen
    ccshows() {  # PAGE KIND TEXT [CONTROL] [FILE]: the page shows it; CONTROL (switch, slider, choice; switch:on /
                 # switch:off with its state): its control, within its row – the next 2 lines (a subtitle may come first)
        awk -F'\t' -v p="$1" -v k="$2" -v t="$3" -v ctl="$4" '
            $1 != p { next }
            f { if (++n > 2) exit; if ($2 == ctl || $2 ":" $3 == ctl) { ok = 1; exit } next }
            $2 == k && $3 == t { if (ctl == "") { ok = 1; exit } f = 1 }
            END { exit !ok }' "${5:-$wt/ccpages.tsv}"
    }
    ccstarts() {  # PAGE COMMAND [FILE]: a button on the page starts exactly that program (spawn_button)
        awk -F'\t' -v p="$1" -v c="$2" '$1 == p && $2 == "button" && $4 == c { ok = 1 } END { exit !ok }' "${3:-$wt/ccpages.tsv}"
    }
    cchas() {  # PAGE TEXT [FILE]: a text on the page contains TEXT
        awk -F'\t' -v p="$1" -v t="$2" '$1 == p && $2 == "text" && index($3, t) { ok = 1 } END { exit !ok }' "${3:-$wt/ccpages.tsv}"
    }
    CCHW="$wt/ccpages-HW=1.tsv"
    CCLIVE="$wt/ccpages-SIMPLEOS_LIVE=1.tsv"
    check "Control Center: the self-test wrote down no pages (#259: every check below would fail for nothing)" \
          "[ \$(cut -f1 $wt/ccpages.tsv | sort -u | wc -l) -ge 15 ] && ! ccshows power text 'Lock' switch"
    check "Control Center: lock switch missing" "ccshows power text 'Lock when the screen turns off' switch"
    check "Control Center: keyboard layout selection missing" "ccshows keyboard text 'Keyboard layout'"
    check "Control Center: Report a problem missing" "ccshows system text 'Report a problem'"
    check "Control Center: Date & Time missing" "ccshows datetime text 'Set the time automatically' switch && ccshows datetime text 'Time zone'"
    check "DND: Control Center switch missing" "ccshows notifications text 'Do Not Disturb' switch"
    check "Control Center: 'Do Not Disturb' missing" "ccshows notifications text 'Pause notifications until you turn it off'"
    check "Control Center: 'Dynamic wallpaper (day/night)' missing" "ccshows appearance text 'Dynamic wallpaper (day/night)' switch"
    for s in simpleos-backup simpleos-cleaner; do
        check "Control Center: '$s' missing" "ccstarts storage $s"
    done
    check "Control Center → Appearance: Taskbar button missing" "ccshows appearance text Taskbar && ccstarts appearance simpleos-taskbar-select"
    check "Control Center: disks missing" "ccshows storage text 'Disks & USB sticks' && ccstarts storage gnome-disks"
    check "Control Center: printers & scanners missing" "ccstarts printers system-config-printer && ccstarts printers simple-scan"
    check "Control Center: Report a problem does not start simpleos-report (#259)" "ccstarts system simpleos-report"
    check "Control Center: battery protection switch missing" "ccshows power text 'Battery protection' switch '$CCHW' && ! ccshows power text 'Battery protection'"
    check "Control Center: power profile missing" "ccshows power text 'Power mode' choice '$CCHW' && ccshows power choice Balanced '' '$CCHW'"
    check "Control Center: brightness slider missing" "ccshows display text 'Screen brightness' slider '$CCHW'"
    check "Control Center: refresh rate selection missing" "ccshows display text 'Refresh rate' choice '$CCHW' && ccshows display choice '60 Hz' '' '$CCHW'"
    check "Control Center: tile 'Hardware & Drivers' / button missing" \
          "ccshows system text 'Hardware & Drivers' && ccshows system text '1 package recommended' '' '$CCHW' && ccstarts system 'simpleos-drivers --install' '$CCHW'"
    # what flipping the switches ran (SIMPLEOS_CC_SELFTEST_ACT, $wt/cchw/calls)
    check "Control Center: the firewall switch does not use the helper" \
          "grep -qE '^pkexec /usr/local/sbin/simpleos-system-setup --firewall (on|off)\$' $wt/cchw/calls"
    check "Control Center → Sound: choosing another output does not switch to it (#268)" \
          "ccshows sound choice TV '' '$CCHW' && grep -qx 'pactl set-default-sink hdmi' $wt/cchw/calls"
    check "Control Center → Bluetooth: Connect / Disconnect of a paired device do nothing (#268)" \
          "grep -qx 'bluetoothctl connect 11:22:33:44:55:66' $wt/cchw/calls && grep -qx 'bluetoothctl disconnect 66:55:44:33:22:11' $wt/cchw/calls"
    check "Control Center: dual-boot clock switch / fast-startup hint missing" \
          "ccshows datetime text 'Keep the clock like Windows does' switch:off '$CCHW' && cchas datetime 'Turn on fast startup' '$CCHW' &&
           ! cchas datetime 'Turn on fast startup' && grep -qx 'timedatectl set-local-rtc true' $wt/cchw/calls"
    check "DND: the Control Center does not read the state from simpleos-dnd" \
          "ccshows notifications text 'Do Not Disturb' switch:on '$CCHW' && grep -qx 'simpleos-dnd --off' $wt/cchw/calls"
    check "Control Center → Apps: empty choice field with two office suites (#75)" "ccshows apps choice 'Choose an app…' '' '$CCHW'"
    check "Password & Security: password still changed in a terminal" \
          "! awk -F'\t' '\$2 == \"button\" && \$4 ~ /^kitty/' $wt/ccpages*.tsv | grep -q ."
    check "Control Center: live hint for backups not consistent" \
          "ccshows storage text 'Backups can only be created on an installed system.' '' '$CCLIVE' &&
           ! ccshows storage text 'Backups can only be created on an installed system.' && ! ccstarts storage simpleos-backup '$CCLIVE'"
    check "Control Center: Wi-Fi band selector missing" "ccshows wifi choice '2.4 GHz only' '' '$wt/ccpages-NET=wifi.tsv' && ccshows wifi choice '5 GHz only' '' '$wt/ccpages-NET=wifi.tsv'"
    check "Control Center → Wi-Fi: connected to Home, the other networks are not shown (the Setup Wizard's view, #76)" \
          "awk -F'\t' '\$1 == \"wifi\" && index(\$3, \"Home\") { h = 1 } \$1 == \"wifi\" && index(\$3, \"Office\") { o = 1 }
                      \$1 == \"wifi\" && index(\$3, \"Cafe\") { c = 1 } END { exit !(h && o && c) }' '$wt/ccpages-NET=wifi.tsv'"
    # #83: Software Center installs Steam, the window is closed at once -> the installation runs to its end (up to
    # 1.0.5 the helper died at its next output line: SIGPIPE), a notification, then the program ends by itself
    rm -rf "${S:?}" "$wt/scmock"; mkdir -p "$S" "$wt/scmock"
    printf '#!/bin/sh\necho "$*" >> "$WT/pkexec"\no=file; [ -p /dev/stdout ] && o=pipe; echo $o > "$WT/sc-stdout"\necho "STEP: Enabling 32-bit support"\n/bin/sleep 2\necho "STEP: Installing Steam"\ntouch "$WT/sc-finished"\n' > "$wt/scmock/pkexec"
    printf '#!/bin/sh\necho "$*" >> "$WT/office-menu"\n' > "$wt/scmock/office-menu"
    chmod 0755 "$wt/scmock/pkexec" "$wt/scmock/office-menu"
    bw_start
    rc=0
    $ENV -i HOME="$wt/home" WT="$S" XDG_RUNTIME_DIR="$wt/bw" PATH="$wt/scmock:$wt/mock:$wt/py:$wt/sys:/usr/bin:/bin" \
        GDK_BACKEND=broadway BROADWAY_DISPLAY=:17 DISPLAY=:17 SIMPLEOS_SC_SELFTEST=close SIMPLEOS_OFFICE_MENU="$wt/scmock/office-menu" \
        timeout 60 "$DRS" -- python3 "$SC" >"$S/gui" 2>&1 || rc=$?
    kill "$bwpid" 2>/dev/null || true
    wait "$bwpid" 2>/dev/null || true
    check "Software Center: closed during an installation -> installation stopped halfway or program never ends (#83, exit $rc)" \
          "[ $rc -eq 0 ] && [ -e $S/sc-finished ] && grep -q -- '--gaming' $S/pkexec &&
           grep -q 'Installing Gaming Support continues in the background' $S/notify && grep -q 'Gaming Support is installed' $S/notify"
    sc_stdout=$(cat "$S/sc-stdout" 2>/dev/null); sc_office=$(cat "$S/office-menu" 2>/dev/null)
    # #175: "--search X" of a second start reaches the open window (HANDLES_COMMAND_LINE + do_command_line)
    bw_start
    sc_search=$($ENV -i HOME="$wt/home" WT="$S" XDG_RUNTIME_DIR="$wt/bw" PATH="$wt/mock:$wt/py:$wt/sys:/usr/bin:/bin" \
        GDK_BACKEND=broadway BROADWAY_DISPLAY=:17 DISPLAY=:17 PYTHONPATH=/usr/local/lib/simpleos/python timeout 30 python3 -c "
$PYLOAD
from gi.repository import Gio
s = load('s', '$SC')
from simpleos import sc_window as w
vars(w).update({n: getattr(s, n) for n in w.PROGRAM_NAMES})
app = w.App()
app.register(None)
class Line:
    def get_arguments(self):
        return ['simpleos-software-center', '--search', 'gimp']
remote = bool(app.get_flags() & Gio.ApplicationFlags.HANDLES_COMMAND_LINE)
app.do_command_line(Line())
print(remote, app.win.search.get_text())" 2>"$wt/scsearch.err") || sc_search="$sc_search $(tail -2 "$wt/scsearch.err")"
    kill "$bwpid" 2>/dev/null || true
    wait "$bwpid" 2>/dev/null || true
    check "Software Center: the root helper's output through a pipe – it dies with the window (#250: $sc_stdout)" \
          "[ '$sc_stdout' = file ]"
    check "Software Center: an installation does not update the office menu ($sc_office)" "[ '$sc_office' = '--reconfigure' ]"
    # Gaming Support asks first and names the Steam license (#250): Cancel installs nothing. Removing a Flatpak app reads
    # Flatpak's lines in English (#260), pkexec simpleos-system-setup keeps the language
    bw_start
    sc_ask=$($ENV -i HOME="$wt/home" WT="$S" XDG_RUNTIME_DIR="$wt/bw" PATH="$wt/mock:$wt/py:$wt/sys:/usr/bin:/bin" LANGUAGE=de \
        GDK_BACKEND=broadway BROADWAY_DISPLAY=:17 DISPLAY=:17 PYTHONPATH=/usr/local/lib/simpleos/python timeout 30 python3 -c "
$PYLOAD
import time
from gi.repository import Gtk
from simpleos import gtkui
s = load('s', '$SC')
from simpleos import sc_window as w
vars(w).update({n: getattr(s, n) for n in w.PROGRAM_NAMES})
w.free_mb = lambda: None
app = w.App()
app.register(None)
app.activate()
seen, ran, envs = [], [], []
answer = Gtk.ResponseType.CANCEL
Gtk.Dialog.run = lambda d: (seen.append(' '.join(t for k, t, _c in gtkui.widget_texts(d) if t)), answer)[1]
do, app.win.do = app.win.do, lambda a, cmd, verb: ran.append(cmd)
steam = next(a for a in s.CATALOG if a[0] == 'steam')
app.win.install(steam)
cancelled = len(ran)
answer = Gtk.ResponseType.OK
app.win.install(steam)
w.follow = lambda cmd, line, env=None: (envs.append((cmd[0], (env or {'LANGUAGE': 'same'}).get('LANGUAGE'))), 0)[1]
for cmd in (['flatpak', 'uninstall', 'x'], ['pkexec', 'x']):
    do(steam, cmd, 'Removing')
    time.sleep(0.3)
print(cancelled, len(ran), '--gaming' in ran[0], 'steampowered.com' in seen[0], envs)" 2>"$wt/scask.err") || sc_ask="$sc_ask $(tail -2 "$wt/scask.err")"
    kill "$bwpid" 2>/dev/null || true
    wait "$bwpid" 2>/dev/null || true
    printf '%s\n' "$sc_ask" > "$wt/scask.out"
    check "Software Center: Gaming Support without the Steam license question, or installed after Cancel (#250: $(head -c 300 "$wt/scask.out"))" \
          "grep -q '^0 1 True True ' $wt/scask.out"
    check "Software Center: Flatpak's lines in the system language, or the root helper's not (#260: $(head -c 300 "$wt/scask.out"))" \
          "grep -qF \"[('flatpak', None), ('pkexec', 'same')]\" $wt/scask.out"
    check "Software Center: '--search' of a second start does not reach the open window (#175: $sc_search)" \
          "[ '$sc_search' = 'True gimp' ]"
    rm -rf "$wt/scmock"
    # The Setup Wizard's self-test (#202, #259): every page, Next on the welcome page (online by cable: the Internet
    # step is skipped), Gaming Support on, Finish – pkexec is a dummy that notes its arguments and whether its output
    # goes into a pipe (#250: it must be a file), sends progress and fails the optional part (exit 3) – then Close
    rm -rf "${S:?}" "$wt/wzmock"; mkdir -p "$S" "$wt/wzmock"
    cat > "$wt/wzmock/pkexec" <<'MOCK'
#!/bin/sh
echo "$*" > "$WT/wz-pkexec"
o=file; [ -p /dev/stdout ] && o=pipe; echo $o > "$WT/wz-stdout"   # tested before redirecting: inside "> FILE" it is FILE
printf 'STEP: Installing Gaming Support\nSTAGE: Downloading\nPROGRESS: 40 1m 10s\nOPTIONAL-FAILED: Gaming Support\n'
exit 3
MOCK
    chmod 0755 "$wt/wzmock/pkexec"
    bw_start
    rc=0
    $ENV -i HOME="$wt/home" WT="$S" NET=eth XDG_RUNTIME_DIR="$wt/bw" PATH="$wt/wzmock:$wt/mock:$wt/py:$wt/sys:/usr/bin:/bin" \
        GDK_BACKEND=broadway BROADWAY_DISPLAY=:17 DISPLAY=:17 SIMPLEOS_WIZARD_SELFTEST=1 SIMPLEOS_WIZARD_SELFTEST_DUMP="$wt/wizard.tsv" \
        timeout 90 "$DRS" -- python3 "$WIZ" >"$S/gui" 2>&1 || rc=$?
    kill "$bwpid" 2>/dev/null || true
    wait "$bwpid" 2>/dev/null || true
    check "$WIZ: GUI self-test (Broadway) exit $rc – $(grep -m1 -E 'Error|error' "$S/gui" 2>/dev/null)" "[ $rc -eq 0 ]"
    wzhas() { awk -F'\t' -v p="$1" -v k="$2" -v t="$3" '$1 == p && $2 == k && index($3, t) == 1 { ok = 1 } END { exit !ok }' "$wt/wizard.tsv"; }
    check "wizard: step Internet missing" "wzhas header text '2  Internet'"
    check "wizard: 'You're all set' without a list" "grep -q '^Apps' $wt/wizard.tsv && ! grep -q \"You're all set\" $wt/wizard.tsv"
    check "wizard: Internet step not skipped when already online (#63)" "wzhas next page 2"
    check "wizard: a component is preselected" \
          "[ \"\$(awk -F'\t' '\$1 == \"Extras\" && \$2 == \"switch\"' $wt/wizard.tsv | sort -u)\" = \"\$(printf 'Extras\tswitch\toff')\" ] &&
           grep -q '^untouched' $wt/wizard.tsv && ! grep -qE '^untouched.*--(bridge|gaming|devtools)' $wt/wizard.tsv"
    check "wizard does not use the helper via pkexec" "[ \"\$(cat $S/wz-pkexec 2>/dev/null)\" = '/usr/local/sbin/simpleos-system-setup --gaming' ]"
    check "wizard: a failed optional component ends in the error screen (helper exit 3)" \
          "wzhas done status 'Everything is set up – except Gaming Support'"
    check "Setup Wizard: the root helper's output through a pipe – it dies with the window (#250)" \
          "[ \"\$(cat $S/wz-stdout 2>/dev/null)\" = file ]"
    check "office menu: the Setup Wizard does not update the menu" "wzhas run cmd /usr/local/lib/simpleos/office-menu"
    rm -rf "$wt/wzmock"
    # simpleos.gtkui (#200): a slider dragged over three values applies once, the last value; bg() hands an
    # exception of the work to done() instead of losing it (the Software Center's windows hung on one before)
    bw_start
    out=$($ENV -i HOME="$wt/home" XDG_RUNTIME_DIR="$wt/bw" PATH="$wt/py:$wt/sys:/usr/bin:/bin" \
        GDK_BACKEND=broadway BROADWAY_DISPLAY=:17 DISPLAY=:17 PYTHONPATH=/usr/local/lib/simpleos/python timeout 30 python3 -c "
from simpleos import gtkui
from gi.repository import GLib, Gtk
got = []
sc = gtkui.debounce(Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 100, 1), 100, lambda s: got.append(s.get_value()))
for v in (10, 20, 30):
    sc.set_value(v)
gtkui.bg(lambda: 1 / 0, lambda r: got.append(type(r).__name__))
GLib.timeout_add(600, Gtk.main_quit)
Gtk.main()
print(sorted(map(str, got)))" 2>"$wt/gtkui.err") || out="$out $(tail -3 "$wt/gtkui.err")"
    kill "$bwpid" 2>/dev/null || true
    wait "$bwpid" 2>/dev/null || true
    check "gtkui: a slider applies more than once / not the last value, or bg() loses an error (#200: $out)" \
          "[ \"\$out\" = \"['30.0', 'ZeroDivisionError']\" ]"
    # SOS Bridge's windows (#261: one windows_dialog): "has its own version" opens the Software Center at its key,
    # "made for Windows itself" only closes; both show their title and text
    bw_start
    out=$($ENV -i HOME="$wt/home" XDG_RUNTIME_DIR="$wt/bw" PATH="$wt/py:$wt/sys:/usr/bin:/bin" SIMPLEOS_WA_DRYRUN=1 \
        GDK_BACKEND=broadway BROADWAY_DISPLAY=:17 DISPLAY=:17 PYTHONPATH=/usr/local/lib/simpleos/python timeout 30 python3 -c "
$PYLOAD
from simpleos import gtkui
from gi.repository import Gtk
a = load('a', '/usr/local/bin/simpleos-windows-app')
seen = []
def run(dialog):
    seen.append(' | '.join(t for k, t, _c in gtkui.widget_texts(dialog) if t))
    return Gtk.ResponseType.OK if len(seen) == 1 else Gtk.ResponseType.CLOSE
Gtk.Dialog.run = run
print(a.native_window('/x/gimp-2.10-setup.exe', 'native gimp'), a.native_window('/x/MediaCreationTool.exe', 'windows-only'))
print(*seen, sep='\n')" 2>"$wt/wadlg.err") || out="$out $(tail -3 "$wt/wadlg.err")"
    kill "$bwpid" 2>/dev/null || true
    wait "$bwpid" 2>/dev/null || true
    printf '%s\n' "$out" > "$wt/wadlg.out"
    check "SOS Bridge: the 'own version for Simple OS' / 'made for Windows itself' window does not show its text or open the Software Center (#261: $(head -c 300 "$wt/wadlg.out"))" \
          "grep -qx 'DRYRUN: software center gimp' $wt/wadlg.out && grep -qx '0 0' $wt/wadlg.out &&
           grep -q '^GIMP has its own version for Simple OS | gimp-2.10-setup.exe is the Windows installer of GIMP' $wt/wadlg.out &&
           grep -q '^MediaCreationTool.exe is made for Windows itself | Windows installation media' $wt/wadlg.out"
    # simpleos-progress (#217): the window's own 30 fps timer, not GTK's frame clock – that stops when no frames come
    # (a hidden window, a compositor that delivers none) and the bar stood still; the timer keeps going while hidden
    printf 'STEP: Downloading\n' > "$wt/pgfollow"
    bw_start
    out=$($ENV -i HOME="$wt/home" XDG_RUNTIME_DIR="$wt/bw" PATH="$wt/py:$wt/sys:/usr/bin:/bin" \
        GDK_BACKEND=broadway BROADWAY_DISPLAY=:17 DISPLAY=:17 PYTHONPATH=/usr/local/lib/simpleos/python timeout 30 python3 -c "
$PYLOAD
import sys
from gi.repository import Gtk
sp = load('sp', '/usr/local/bin/simpleos-progress')
from simpleos import progress_window as pw
seen = {True: 0, False: 0}
tick = pw.Win.tick
def counted(self):
    seen[self.get_visible()] += 1
    if seen[True] == 5 and self.get_visible():
        self.on_hide()
    if seen[False] >= 5:
        Gtk.main_quit()
    return tick(self)
pw.Win.tick = counted
clock = []
Gtk.Widget.add_tick_callback = lambda self, *a: clock.append(a)   # GTK's frame clock: not used
sys.argv = ['simpleos-progress', '--follow', '$wt/pgfollow']
sp.main()
print(seen[True], seen[False], len(clock))" 2>"$wt/pgwin.err") || out="$out $(tail -3 "$wt/pgwin.err")"
    kill "$bwpid" 2>/dev/null || true
    wait "$bwpid" 2>/dev/null || true
    check "simpleos-progress: the window's animation stops when it is hidden / not tied to its own timer (#217: $out)" \
          "[ \"\$out\" = '5 5 0' ]"
    # what the windows above leave outside $wt: Broadway's picture buffers (3 MB each, 47 MB in the ISO) and Samba's
    # cache (the File Sharing page) – the last check (99-end.sh) sees anything else
    rm -rf /dev/shm/bdw-* /run/samba
else
    check "broadwayd/dbus-run-session missing (libgtk-3-bin) – GUI self-test not possible" "false"
fi
for home in /etc/skel /home/simple; do
    rc=$home/.config/openbox/rc.xml
    for kc in 'W-i|/usr/local/bin/simpleos-control-center' 'C-S-Escape|/usr/local/bin/simpleos-taskmanager'; do
        check "rc.xml: ${kc%%|*} does not start ${kc#*|} in $home" \
              "grep -A1 'keybind key=\"${kc%%|*}\"' '$rc' | grep -qF '<command>${kc#*|}</command>'"
    done
    menu=$home/.config/openbox/menu.xml
    for cmd in /usr/local/bin/simpleos-control-center '/usr/local/bin/simpleos-control-center bluetooth' /usr/local/bin/simpleos-nightlight \
               /usr/local/bin/simpleos-software-center /usr/local/bin/simpleos-taskmanager; do
        check "menu.xml: '$cmd' missing in $home" "grep -qF '<command>$cmd</command>' '$menu'"
    done
    auto=$home/.config/openbox/autostart
    check "autostart: night light missing in $home" "grep -qx 'simpleos-nightlight --daemon &' '$auto'"
    check "autostart: power setting missing in $home" "grep -qx 'simpleos-power --apply' '$auto'"
done
help_rows en_US.UTF-8 "$wt/help"
for k in "Super+I" "Ctrl+Shift+Esc"; do
    check "keyboard shortcut overview: $k missing" "grep -q '^$k ' $wt/help"
done
for id in simpleos-control-center simpleos-software-center simpleos-bluetooth simpleos-nightlight; do
    check "launcher $id.desktop missing" "grep -q '^Exec=/usr/local/bin/$id' /usr/share/applications/$id.desktop"
done

