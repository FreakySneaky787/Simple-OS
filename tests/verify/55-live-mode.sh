new_sandbox; helper_mocks   # this part's own $wt and dummies (01-sandbox.sh, #222)
# ---- Live mode: detection, desktop icon, menu, taskbar badge, Welcome banner, cleanup after the installation
LV=/usr/local/bin/simpleos-live
for f in $LV /usr/local/bin/simpleos-install; do
    check "$f: syntax error (dash)" "sh -n $f"
    check "$f: set -e/-u (aborts silently)" "! grep -qE '^[[:space:]]*set -[a-z]*[eu]' $f"
done
lt=$(mktemp -d)
echo "BOOT_IMAGE=/live/vmlinuz boot=live components quiet splash" > "$lt/live"
echo "BOOT_IMAGE=/boot/vmlinuz root=UUID=1234 ro quiet splash" > "$lt/installed"
check "simpleos-live: live kernel (boot=live) not detected" "SIMPLEOS_CMDLINE=$lt/live $LV --check"
if [ ! -d /run/live/medium ]; then
    check "simpleos-live: installed system detected as live" "! SIMPLEOS_CMDLINE=$lt/installed $LV --check"
fi
mkdir -p "$lt/home/Desktop" "$lt/home/.config/openbox"
cp /etc/skel/.config/openbox/menu.xml "$lt/home/.config/openbox/"
touch "$lt/home/Desktop/calamares-install-debian.desktop"
LS="env -u DISPLAY -u XDG_CONFIG_HOME HOME=$lt/home XDG_RUNTIME_DIR=$lt"
$LS SIMPLEOS_LIVE=1 $LV --setup
check "live: desktop icon 'Install Simple OS' missing or not executable" \
      "[ -x $lt/home/Desktop/simpleos-install.desktop ] && cmp -s /usr/share/applications/simpleos-install.desktop $lt/home/Desktop/simpleos-install.desktop"
check "live: Debian's 'Install Debian' icon still on the desktop" "[ ! -e $lt/home/Desktop/calamares-install-debian.desktop ]"
check "live: installer entry removed from the menu" "grep -q 'simpleos-installer-begin' $lt/home/.config/openbox/menu.xml"
$LS SIMPLEOS_LIVE=0 $LV --setup
check "installed: desktop icon 'Install Simple OS' still there" "[ ! -e $lt/home/Desktop/simpleos-install.desktop ]"
check "installed: installer entry still in the menu" \
      "! grep -q 'simpleos-install' $lt/home/.config/openbox/menu.xml && python3 -c 'import sys, xml.dom.minidom as m; m.parse(sys.argv[1])' $lt/home/.config/openbox/menu.xml"
check "installer: USB drives stay mounted / udiskie mounts them again during the install (#166)" \
      "grep -qF 'pkill -u \"\$(id -u)\" -x udiskie' /usr/local/bin/simpleos-install && grep -q 'run calamares-install-debian; udiskie_again' /usr/local/bin/simpleos-install"
# A 64-bit PC with 32-bit UEFI (some tablets and small laptops) starts the ISO, but the installer cannot make its disk
# start: it failed after the disk was erased. Now it says so before
printf '#!/bin/sh\necho "$*" >> "$WT/installer"\n' > "$wt/mock/calamares-install-debian"; chmod 0755 "$wt/mock/calamares-install-debian"
echo 32 > "$wt/fw"
hcase "/usr/local/bin/simpleos-install" "32-bit UEFI: stops before the disk is touched" "" "SIMPLEOS_CMDLINE=$lt/live SIMPLEOS_FW_SIZE=$wt/fw" "" \
    '[ ! -e $S/installer ] && grep -q "32-bit UEFI" $S/notify'
echo 64 > "$wt/fw"
hcase "/usr/local/bin/simpleos-install" "64-bit UEFI: the installer starts" "" "SIMPLEOS_CMDLINE=$lt/live SIMPLEOS_FW_SIZE=$wt/fw" "" '[ -e $S/installer ]'
rm -f "$wt/mock/calamares-install-debian" "$wt/fw"
check "installer launcher: wrong Exec" "grep -qx 'Exec=/usr/local/bin/simpleos-install' /usr/share/applications/simpleos-install.desktop"
check "installer launcher: icon missing" "[ -n \"\$(ls /usr/share/icons/Papirus-Dark/*/apps/system-os-installer.svg 2>/dev/null)\" ]"
check "simpleos-post-install does not remove the installer launcher" "grep -q '/usr/share/applications/simpleos-install.desktop' /usr/local/sbin/simpleos-post-install"
# The names come from Debian's package: it renamed both in Debian 13 (install-debian -> calamares-install-debian). Nobody
# noticed – the mocks here had the old name, the launcher fell back to a plain "pkexec calamares", the entry was not hidden
check "launcher: Debian's 'Install Debian' not hidden" \
      "[ -n \"\$(dpkg -L calamares-settings-debian | grep '^/usr/share/applications/.*\\.desktop\$')\" ] &&
       (for d in \$(dpkg -L calamares-settings-debian | grep '^/usr/share/applications/.*\\.desktop\$'); do
           grep -qx 'NoDisplay=true' /usr/local/share/applications/\${d##*/} || exit 1; done)"
check "installer launcher: Debian's wrapper (it puts the live fstab away) has another name than the one we call" \
      "w=\$(sed -n 's/^if command -v \\([a-z-]*install-debian\\) .*/\\1/p' /usr/local/bin/simpleos-install) && [ -n \"\$w\" ] &&
       dpkg -L calamares-settings-debian | grep -qx \"/usr/bin/\$w\""
# Calamares 3.3 reads the mount options from mount.conf; Debian's settings still have them in fstab.conf, nobody reads them
check "installer: the new system is mounted without noatime (mountOptions in mount.conf)" "python3 -c \"
import yaml
o = {m['filesystem']: m['options'] for m in yaml.safe_load(open('/etc/calamares/modules/mount.conf'))['mountOptions']}
assert 'noatime' in o['default'], o\""
# /boot outside the encrypted part (#277): GRUB asks for the disk password with a US keyboard, the started system with the
# layout from the installer. Two partitions instead of one: an MBR disk takes four primary ones, Calamares only looks for
# ONE free place and would stop after it has made Windows smaller – then no /boot of its own
IL=/usr/local/lib/simpleos/installer-layout
il=$(mktemp -d)
ildisk() {  # $1 table (none: a new disk) and size of the disk in GB, then numbers of partitions -> lsblk's answer, with the live stick
    tab=\"${1%%:*}\" gb=${1#*:}; [ "$gb" != "$1" ] || gb=500; [ "$tab" != '"none"' ] || tab=null; shift
    printf '{"blockdevices":[{"name":"sda","type":"disk","pttype":%s,"partn":null,"fstype":null,"size":%s000000000,"children":[' "$tab" "$gb"
    sep=; for n; do
        printf '%s{"name":"sda%s","type":"part","pttype":%s,"partn":%s,"fstype":"ntfs","size":2000000000}' "$sep" "$n" "$tab" "$n"; sep=,
    done
    printf ']},{"name":"sdb","type":"disk","pttype":"dos","partn":null,"fstype":"iso9660","size":32000000000,"children":['
    printf '{"name":"sdb1","type":"part","pttype":"dos","partn":1,"fstype":"iso9660","size":3000000000}]},'
    printf '{"name":"zram0","type":"disk","pttype":null,"partn":null,"fstype":"swap","size":8000000000}]}\n'
}
mkdir "$il/efi"
ilrun() { SIMPLEOS_EFI_DIR=$il/${1:-efi} SIMPLEOS_LSBLK_JSON=$il/disks SIMPLEOS_PARTITION_CONF=$il/partition.conf $IL > "$il/out" 2>&1; }
ilboot() { python3 -c "
import yaml
boot, root = yaml.safe_load(open('$il/partition.conf'))['partitionLayout']
assert boot['mountPoint'] == '/boot' and boot['noEncrypt'] is True and boot['filesystem'] == 'ext4' and boot['size'] == '1G', boot
assert root['mountPoint'] == '/' and root['size'] == '100%' and not root.get('noEncrypt') and root['filesystem'] == 'unknown', root"; }
check "installer: no /boot of its own on an empty or GPT disk" "ildisk none > $il/disks && ilrun && ilboot && ildisk gpt 1 2 3 4 5 > $il/disks && ilrun && ilboot"
check "installer: no /boot of its own on an MBR disk with two partitions" "ildisk dos 1 2 > $il/disks && ilrun && ilboot"
check "installer: logical partitions counted as primary ones" "ildisk dos 1 2 5 6 7 > $il/disks && ilrun && ilboot"
check "installer: MBR disk with three primary partitions: /boot would be the fifth" \
      "ildisk dos 1 2 3 > $il/disks && ilrun && [ ! -e $il/partition.conf ]"
check "installer: no /boot of its own because of a small MBR stick with three partitions" "ildisk dos:4 1 2 3 > $il/disks && ilrun && ilboot"
# A PC that starts the old way (BIOS) has the list "Bootloader location" on that page. "Replace a partition" changes it from a
# second thread and Calamares 3.3.14 crashes when it makes two partitions (8 of 10 times in a VM; with one partition never).
# It offers that for free space too, so on every disk with a partition table – there everything stays as before
check "installer: BIOS: no /boot of its own on a new disk" "ildisk none > $il/disks && ilrun bios && ilboot"
check "installer: BIOS: /boot of its own although \"replace a partition\" is offered (Calamares crashes)" \
      "ildisk dos 1 > $il/disks && ilrun bios && [ ! -e $il/partition.conf ] &&
       ildisk gpt > $il/disks && ilrun bios && [ ! -e $il/partition.conf ]"
check "installer: disks not readable: an old layout stays" \
      "ildisk gpt > $il/disks && ilrun && ilboot && echo nonsense > $il/disks && ilrun && [ ! -e $il/partition.conf ]"
check "installer: the layout is not readable for everybody" "ildisk gpt > $il/disks && (umask 077; ilrun) && [ \"\$(stat -c %a $il/partition.conf)\" = 644 ]"
rm -rf "${il:?}"
# Every installation with a /boot of its own shows this line in the summary; Calamares' German text has no space in it
check "installer: the German summary says 'Erstelleneue ext4 Partition' (tools/calamares-l10n.py)" \
      "python3 -c \"
d = open('/usr/share/calamares/lang/calamares_de.qm', 'rb').read()
good, bad = ('Erstelle%s<strong>neue</strong> %%2 Partition mit Einh\\u00e4ngepunkt <strong>%%1</strong>%%3' % s for s in (' ', ''))
assert good.encode('utf-16-be') in d and bad.encode('utf-16-be') not in d\""
# Taskbar: badge only live, between network and tray; power stays on the far right; without live exactly the default again
mkdir -p "$lt/tb/.config/tint2"
cp /etc/skel/.config/tint2/tint2rc "$lt/tb/.config/tint2/"
TL="env -u DISPLAY HOME=$lt/tb SIMPLEOS_POWER_SUPPLY=$lt/no-power-supply SIMPLEOS_DATE_FMT= /usr/local/bin/simpleos-taskbar-select --apply"
TRC=$lt/tb/.config/tint2/tint2rc
check "taskbar (live): badge missing" \
      "SIMPLEOS_LIVE=1 $TL >/dev/null 2>&1 && grep -qx 'panel_items = PTEEEPSCP' $TRC && [ \$(grep -cx 'button = new' $TRC) -eq 3 ] &&
       grep -qx 'button_lclick_command = /usr/local/bin/simpleos-install' $TRC && grep -qx 'button_background_id = 8' $TRC"
check "taskbar (live): the badge button is not between the app and power button" \
      "awk '/^button_lclick_command/{n++; c[n]=\$0} END{exit !(c[1] ~ /rofi/ && c[2] ~ /simpleos-install/ && c[3] ~ /powermenu/)}' $TRC"
check "taskbar (live): applied twice -> duplicate badge" "SIMPLEOS_LIVE=1 $TL >/dev/null 2>&1 && [ \$(grep -cx 'button = new' $TRC) -eq 3 ]"
check "taskbar: not the default again after the installation" "SIMPLEOS_LIVE=0 $TL >/dev/null 2>&1 && cmp -s /etc/skel/.config/tint2/tint2rc $TRC"
check "tint2: background 8 (badge, mauve) missing" \
      "awk '/^# 8: Live-Badge/{f=1} f && /^background_color = /{print; exit}' /etc/skel/.config/tint2/tint2rc | grep -qx 'background_color = #cba6f7 100'"
# Welcome: banner only live (probe without a screen), text and button in the viewer
WV=/usr/local/lib/simpleos/welcome-viewer
check "Welcome: live banner not active (live)" "env -u DISPLAY SIMPLEOS_LIVE=1 python3 $WV --probe 2>/dev/null | grep -qx 'live banner: on'"
check "Welcome: live banner outside the live session" "env -u DISPLAY SIMPLEOS_LIVE=0 python3 $WV --probe 2>/dev/null | grep -qx 'live banner: off'"
check "Welcome: banner text/button missing" \
      "grep -qF 'You are running Simple OS in Live Mode! Try out everything safely or install it to your system.' $WV && grep -qF 'Install Simple OS Now' $WV && grep -qF '/usr/local/bin/simpleos-install' $WV"
rm -rf "${lt:?}"
# End of the installer: "Restart now" asks to remove the USB stick first, then restarts – the normal way while the live
# medium is still readable, through the kernel (sysrq) when it is gone (a normal shutdown would load programs from it)
IR=/usr/local/sbin/simpleos-installer-restart
check "installer: finished.conf does not restart via $IR" \
      "grep -qx 'restartNowCommand: \"$IR\"' /etc/calamares/modules/finished.conf && grep -qx 'restartNowMode: user-checked' /etc/calamares/modules/finished.conf && ! grep -q '^restartNow\(Enabled\|Checked\)' /etc/calamares/modules/finished.conf"
check "$IR missing or broken" "[ -x $IR ] && python3 -c 'import ast,sys; ast.parse(open(sys.argv[1]).read())' $IR"
check "$IR: medium gone -> not through the kernel" \
      "[ \"\$(env -i SIMPLEOS_RESTART_DRYRUN=1 SIMPLEOS_MOUNTS=/dev/null SIMPLEOS_LIVE_MEDIUM_DEV=/dev/simpleos-gone python3 $IR --no-dialog 2>/dev/null)\" = 'restart: sysrq' ]"
check "$IR: medium readable -> not a normal restart" \
      "[ \"\$(env -i SIMPLEOS_RESTART_DRYRUN=1 SIMPLEOS_MOUNTS=/dev/null SIMPLEOS_LIVE_MEDIUM_DEV=/etc/os-release python3 $IR --no-dialog 2>/dev/null)\" = 'restart: systemctl' ]"
check "$IR: unknown medium -> not a normal restart" \
      "[ \"\$(env -i SIMPLEOS_RESTART_DRYRUN=1 SIMPLEOS_MOUNTS=/dev/null SIMPLEOS_LIVE_MEDIUM_DEV= python3 $IR --no-dialog 2>/dev/null)\" = 'restart: systemctl' ]"
# Calamares' umount step ignores errors: what is left of the new system is unmounted before the window (only the
# top mount, umount -R takes the rest); the live system's own mounts stay
irm=$(mktemp)
printf '%s\n' '/dev/sr0 /run/live/medium iso9660 ro 0 0' '/dev/sda1 /tmp/calamares-root-ab12 ext4 rw 0 0' \
    'udev /tmp/calamares-root-ab12/dev devtmpfs rw 0 0' '/dev/sda2 /tmp/calamares-root-ab12/boot/efi vfat rw 0 0' > "$irm"
check "$IR: does not unmount exactly the new system's root left by Calamares" \
      "[ \"\$(env -i SIMPLEOS_RESTART_DRYRUN=1 SIMPLEOS_MOUNTS=$irm SIMPLEOS_LIVE_MEDIUM_DEV= python3 $IR --no-dialog 2>/dev/null | tr '\n' ' ')\" = 'unmount: /tmp/calamares-root-ab12 restart: systemctl ' ]"
rm -f "$irm"
# #160: the window was English after a German installation (the live session is English) – the new system's language
irr=$(mktemp -d)
mkdir -p "$irr/tmp/calamares-root-x9/etc/default"
echo 'LANG=de_DE.UTF-8' > "$irr/tmp/calamares-root-x9/etc/default/locale"
printf '%s\n' "/dev/sda1 $irr/tmp/calamares-root-x9 ext4 rw 0 0" > "$irr/mounts"
sed "s#\"/tmp/calamares-root-\")\(.*\)target.count(\"/\") == 2#\"$irr/tmp/calamares-root-\")\1True#" $IR > "$irr/ir.py"
check "$IR: the restart window is not in the new system's language (#160)" \
      "env -i SIMPLEOS_RESTART_DRYRUN=1 SIMPLEOS_MOUNTS=$irr/mounts SIMPLEOS_LIVE_MEDIUM_DEV= python3 $irr/ir.py --no-dialog 2>&1 >/dev/null | grep -qx 'language: de_DE | Simple OS ist installiert' &&
       env -i SIMPLEOS_RESTART_DRYRUN=1 SIMPLEOS_MOUNTS=/dev/null SIMPLEOS_RESTART_LANG=fr_FR.UTF-8 SIMPLEOS_LIVE_MEDIUM_DEV= python3 $IR --no-dialog 2>&1 >/dev/null | grep -q '^language: fr_FR | Simple OS est install'"
# Calamares 3.3 has unmounted the new system by then: the installer keeps its language file outside
check "$IR: English after a German installation when the new system is unmounted already (Calamares 3.3)" \
      "env -i SIMPLEOS_RESTART_DRYRUN=1 SIMPLEOS_MOUNTS=/dev/null SIMPLEOS_RESTART_LOCALE_FILE=$irr/tmp/calamares-root-x9/etc/default/locale SIMPLEOS_LIVE_MEDIUM_DEV= python3 $IR --no-dialog 2>&1 >/dev/null | grep -qx 'language: de_DE | Simple OS ist installiert'"
check "installer: the new system's language file is not kept where $IR looks for it" \
      "grep -qF 'cp \"\$CHROOT/etc/default/locale\" /run/simpleos-installer-locale' /usr/share/calamares/helpers/calamares-bootloader-config && grep -qF '/run/simpleos-installer-locale' $IR"
rm -rf "$irr"
# Calamares 3.3 has an "About" button below the list of steps, black on our dark side bar
check "installer: the About button is black on dark" \
      "grep -q '#aboutButton.*color: *#CDD6F4' /etc/calamares/branding/simpleos/stylesheet.qss"
# #160: the slideshow stayed English in a German/French installation (no branding translations)
for l in de fr; do
    check "installer: slideshow translation $l missing (#160)" \
          "[ -s /etc/calamares/branding/simpleos/lang/calamares-simpleos_$l.qm ] && grep -q 'qsTr(\"Welcome to Simple OS.<br/>\"' /etc/calamares/branding/simpleos/show.qml"
done
# #160: Calamares started at America/New_York (Debian's built-in default) – Europe/Berlin, no GeoIP (privacy)
check "installer: time zone default New York / GeoIP request to an outside server (#160)" \
      "grep -qx 'region: \"Europe\"' /etc/calamares/modules/locale.conf && grep -qx 'zone: \"Berlin\"' /etc/calamares/modules/locale.conf && ! grep -q '^geoip' /etc/calamares/modules/locale.conf"
check "$IR: imports something only after the window (could not be loaded after the stick is pulled)" \
      "! sed -n '/^def restart/,/^def ask/p' $IR | grep -q 'import'"
check "simpleos-post-install does not remove $IR" "grep -qx 'rm -f $IR' /usr/local/sbin/simpleos-post-install"
# Installer launcher: only live, only once; calamares-install-debian (removes the live fstab), otherwise pkexec calamares
printf '#!/bin/sh\necho calamares-install-debian >> "$WT/installer"\n' > "$wt/mock/calamares-install-debian"
printf '#!/bin/sh\nexit ${PGREP_RC:-1}\n' > "$wt/mock/pgrep"
printf '#!/bin/sh\nexit 0\n' > "$wt/mock/calamares"
printf '#!/bin/sh\necho "$*" >> "$WT/sudo"\n' > "$wt/mock/sudo"
chmod 0755 "$wt/mock/calamares-install-debian" "$wt/mock/pgrep" "$wt/mock/calamares" "$wt/mock/sudo"
INS=/usr/local/bin/simpleos-install
hcase "$INS" "installed system -> hint" "" "SIMPLEOS_LIVE=0" "" 'grep -q "already installed" $S/notify && [ ! -e $S/installer ]'
hcase "$INS" "live -> calamares-install-debian" "" "SIMPLEOS_LIVE=1" "" 'grep -qx calamares-install-debian $S/installer && [ ! -s $S/notify ]'
hcase "$INS" "the layout of the partitions is not worked out before the installer starts (#277)" "" "SIMPLEOS_LIVE=1" "" \
    'grep -qx -- "-n /usr/local/lib/simpleos/installer-layout" $S/sudo && grep -qx calamares-install-debian $S/installer'
hcase "$INS" "installer already running -> hint" "" "SIMPLEOS_LIVE=1 PGREP_RC=0" "" 'grep -q "already open" $S/notify && [ ! -e $S/installer ]'
hcase "$INS" "without calamares-install-debian -> pkexec calamares" "calamares-install-debian" "SIMPLEOS_LIVE=1" "" 'grep -qx calamares $S/pkexec'
hcase "$INS" "no installer -> hint" "calamares-install-debian calamares" "SIMPLEOS_LIVE=1" "" 'grep -q "installer is missing" $S/notify'
# #62/#64: shutdown/sleep blocked while it runs; mounted partitions under /media unmounted first – internal drives
# and (#166) USB drives, the live medium stays; an internal one in use -> hint, no installer; a USB one in use is left
# alone; a second start while the first one is still starting (lock) -> hint
cat > "$wt/mock/systemd-inhibit" <<'MOCK'
#!/bin/sh
echo "$*" >> "$WT/inhibit"
while [ $# -gt 0 ]; do case "$1" in --*) shift ;; *) break ;; esac; done
[ "$1" = true ] && exit 0
exec "$@"
MOCK
printf '#!/bin/sh
printf "/dev/sda5 /media/simple/Data\n/dev/sdb1 /media/simple/STICK\n/dev/sr0 /run/live/medium\n/dev/sda2 /\n"
' > "$wt/mock/findmnt"
cat > "$wt/mock/lsblk" <<'MOCK'
#!/bin/sh
for a; do dev=$a; done
case "$*" in
    *HOTPLUG*) case "$dev" in /dev/sdb*) echo "      1" ;; *) echo "      0" ;; esac ;;
    *LABEL*) [ "$dev" = /dev/sda5 ] && echo Data ;;
esac
exit 0
MOCK
printf '#!/bin/sh
echo "udisksctl $*" >> "$WT/unmount"
case "$*" in *"${UNMOUNT_FAIL:-none}"*) exit 1 ;; esac
exit ${UNMOUNT_RC:-0}
' > "$wt/mock/udisksctl"
printf '#!/bin/sh
echo "umount $*" >> "$WT/unmount"
case "$*" in *"${UNMOUNT_FAIL:-none}"*) exit 1 ;; esac
exit ${UNMOUNT_RC:-0}
' > "$wt/mock/umount"
chmod 0755 "$wt/mock/systemd-inhibit" "$wt/mock/findmnt" "$wt/mock/lsblk" "$wt/mock/udisksctl" "$wt/mock/umount"
hcase "$INS" "installer runs with shutdown/sleep/lid blocked" "" "SIMPLEOS_LIVE=1" "" \
    'grep -qx calamares-install-debian $S/installer && grep -q -- "--what=shutdown:sleep:idle:handle-power-key:.*handle-lid-switch .*--mode=block calamares-install-debian" $S/inhibit'
hcase "$INS" "internal and USB partitions unmounted, live medium not (#166)" "" "SIMPLEOS_LIVE=1" "" \
    '[ "$(cat $S/unmount | tr "\n" " ")" = "udisksctl unmount -b /dev/sda5 --no-user-interaction udisksctl unmount -b /dev/sdb1 --no-user-interaction " ] && grep -qx calamares-install-debian $S/installer'
hcase "$INS" "USB partition in use -> installer starts anyway, no hint (#166)" "" "SIMPLEOS_LIVE=1 UNMOUNT_FAIL=sdb1" "" \
    'grep -qx calamares-install-debian $S/installer && [ ! -s $S/notify ]'
hcase "$INS" "internal partition in use -> hint, no installer" "" "SIMPLEOS_LIVE=1 UNMOUNT_RC=1" "" \
    'grep -q "still in use: Data\." $S/notify && [ ! -e $S/installer ]'
ln -s "$(command -v flock)" "$wt/sys/flock"
mkdir -p "$wt/rundir"
# The first start holds the lock for 3 s (no kill: wait would return 143 and end this hook with set -e)
flock "$wt/rundir/simpleos-install.lock" sleep 3 & lockpid=$!
sleep 1
hcase "$INS" "second start while the first one is starting -> hint" "" "SIMPLEOS_LIVE=1 XDG_RUNTIME_DIR=$wt/rundir" "" \
    'grep -q "already open" $S/notify && [ ! -e $S/installer ]'
wait $lockpid || true
hcase "$INS" "lock free -> installer starts" "" "SIMPLEOS_LIVE=1 XDG_RUNTIME_DIR=$wt/rundir" "" 'grep -qx calamares-install-debian $S/installer'
rm -f "$wt/sys/flock" "$wt/mock/systemd-inhibit" "$wt/mock/findmnt" "$wt/mock/lsblk" "$wt/mock/udisksctl" "$wt/mock/umount"
# Power menu while the installer runs: asks once more, "Keep installing"/Esc does nothing
hcase "$P" "installer running: shut down -> warning" "" "PGREP_RC=0" "3 -" \
    '[ "$(row 1 1)" = "Keep installing" ] && [ "$(row 1 2)" = "Shut down anyway" ] && [ ! -s $S/power ]'
hcase "$P" "installer running: Keep installing" "" "PGREP_RC=0" "3 0" '[ ! -s $S/power ]'
hcase "$P" "installer running: shut down anyway" "" "PGREP_RC=0" "3 1" 'grep -qx "systemctl -i poweroff" $S/power'
hcase "$P" "installer running: restart anyway" "" "PGREP_RC=0" "2 1" 'grep -qx "systemctl -i reboot" $S/power'
hcase "$P" "installer running: Lock does not ask" "" "PGREP_RC=0 SIMPLEOS_LIVE=0" "0" 'grep -qx "dm-tool lock" $S/power && [ ! -e $S/rofi.1 ]'
hcase "$P" "installer not running: shut down at once" "" "PGREP_RC=1" "3" 'grep -qx "systemctl -i poweroff" $S/power && [ ! -e $S/rofi.1 ]'
rm -f "$wt/mock/pgrep"

