new_sandbox
# ---- Everyday helpers: USB (udiskie), power menu, system update, keyboard shortcut overview
LIB=/usr/local/lib/simpleos/common.sh
check "$LIB missing" "[ -r $LIB ]"
for f in $LIB /usr/local/bin/simpleos-powermenu /usr/local/bin/simpleos-help /usr/local/bin/simpleos-update \
         /usr/local/bin/simpleos-usb-notify /usr/local/bin/simpleos-keybindings; do
    check "$f: syntax error (dash)" "sh -n $f"
    check "$f: syntax error (bash)" "bash -n $f"
    check "$f: set -e/-u (aborts silently)" "! grep -qE '^[[:space:]]*set -[a-z]*[eu]' $f"
done
check "package udiskie not installed" "dpkg-query -W -f='\${Status}' udiskie 2>/dev/null | grep -q 'install ok installed'"
check "package libblockdev-crypto3 not installed: encrypted USB drives cannot be opened" "dpkg-query -W -f='\${Status}' libblockdev-crypto3 2>/dev/null | grep -q 'install ok installed'"
check "udiskie: Python module cannot be loaded" "python3 -c 'import udiskie.cli' 2>/dev/null"
for home in /etc/skel /home/simple; do
    auto=$home/.config/openbox/autostart
    check "autostart: udiskie (automount + simpleos-usb-notify) missing in $home" \
          "grep -q '^udiskie --automount ' '$auto' && grep -q 'notify-command \"/usr/local/bin/simpleos-usb-notify {event} {mount_path}' '$auto'"
    check "autostart: update check missing in $home (every 12 hours: --watch)" "grep -qx '/usr/local/bin/simpleos-update --watch &' '$auto'"
    check "autostart: syntax error in $home" "sh -n '$auto'"
    check "pcmanfm: own USB dialog (autorun) not off in $home" \
          "grep -qx 'autorun=0' '$home/.config/pcmanfm/default/pcmanfm.conf' && grep -qx 'mount_removable=0' '$home/.config/pcmanfm/default/pcmanfm.conf'"
    check "rc.xml: Super+X does not start the power menu in $home" \
          "grep -A1 'keybind key=\"W-x\"' '$home/.config/openbox/rc.xml' | grep -q '<command>/usr/local/bin/simpleos-powermenu</command>'"
    check "rc.xml: Super+H does not start simpleos-help in $home" \
          "grep -A1 'keybind key=\"W-h\"' '$home/.config/openbox/rc.xml' | grep -q '<command>/usr/local/bin/simpleos-help</command>'"
done
check "dunst: a click on a notification does not trigger an action" "grep -q '^[[:space:]]*mouse_left_click = do_action, close_current\$' /etc/xdg/dunst/dunstrc"
check "dunst: action menu not via the scaled rofi (#115)" "grep -q '^[[:space:]]*dmenu = /usr/local/bin/rofi -dmenu' /etc/xdg/dunst/dunstrc"
check "dunst (skel): action menu not via the scaled rofi (#115)" "grep -q '^[[:space:]]*dmenu = /usr/local/bin/rofi -dmenu' /etc/skel/.config/dunst/dunstrc"
# #246: dunst renders the notification body as markup (markup = full) – names from outside (Wi-Fi, Bluetooth device,
# USB label, file names) go out escaped: sos_notify/sos_ask (common.sh), simpleos.notify (Python), and a tool that
# only sources i18n.sh (simpleos-admin-open). The mock writes the last argument, the body.
nt=$(mktemp -d)
mkdir -p "$nt/mock"
printf '#!/bin/sh\nfor a; do last=$a; done\nprintf "%%s\\n" "$last" >> "$NT/body"\n' > "$nt/mock/notify-send"
chmod +x "$nt/mock/notify-send"
NEXP='A&amp;B &lt;i&gt;x&lt;/i&gt;'
check "sos_notify: the text goes to dunst unescaped – '&' and '<' break or style it (#246)" \
      "rm -f $nt/body; env NT=$nt PATH=$nt/mock:\$PATH SOS_NAME=t SOS_TITLE=Test sh -c '. $LIB; sos_notify \"A&B <i>x</i>\"' 2>/dev/null &&
       [ \"\$(cat $nt/body)\" = '$NEXP' ]"
check "sos_ask: the text goes to dunst unescaped (#246)" \
      "rm -f $nt/body; env NT=$nt PATH=$nt/mock:\$PATH SOS_NAME=t SOS_TITLE=Test sh -c '. $LIB; sos_ask Title \"A&B <i>x</i>\" OK' 2>/dev/null;
       [ \"\$(cat $nt/body)\" = '$NEXP' ]"
check "simpleos.notify: notify()/ask() send the text unescaped (#246)" \
      "rm -f $nt/body; env NT=$nt PATH=$nt/mock:\$PATH PYTHONPATH=/usr/local/lib/simpleos/python python3 -c 'from simpleos.notify import notify, ask; notify(\"T\", \"A&B <i>x</i>\", \"a\", \"i\"); ask(\"T\", \"A&B <i>x</i>\", \"OK\", \"a\", \"i\")' &&
       [ \"\$(cat $nt/body)\" = \"\$(printf '%s\\n%s' '$NEXP' '$NEXP')\" ]"
check "simpleos-admin-open: a file name goes to dunst unescaped (#246, tools with only i18n.sh)" \
      "rm -f $nt/body; env NT=$nt PATH=$nt/mock:\$PATH LANG=C.UTF-8 /usr/local/bin/simpleos-admin-open '/nonexistent/A&B <i>' 2>/dev/null;
       grep -qF 'A&amp;B &lt;i&gt;' $nt/body"
# Only the wrapper itself may call /usr/bin/rofi: everything else goes through /usr/local/bin/rofi (display scale, #41)
check "a Simple OS file calls /usr/bin/rofi directly (skips the display scale, #115)" \
      "! grep -rlI '/usr/bin/rofi' /usr/local/bin /usr/local/sbin /usr/local/lib/simpleos /etc/skel /etc/xdg/dunst 2>/dev/null | grep -vx '/usr/local/bin/rofi' | grep -q ."

check "apt: package lists are not downloaded daily" "grep -q 'Update-Package-Lists \"1\"' /etc/apt/apt.conf.d/20simpleos-periodic"
check "apt: automatic installation active" "grep -q 'Unattended-Upgrade \"0\"' /etc/apt/apt.conf.d/20simpleos-periodic"
check "update launcher missing" "grep -qx 'Exec=/usr/local/bin/simpleos-update' /usr/share/applications/simpleos-update.desktop"
check "helper: --upgrade missing" "grep -q -- '--upgrade)' /usr/local/sbin/simpleos-system-setup"
check "helper: the update could remove packages (upgrade --with-new-pkgs, full-upgrade only with --no-remove)" \
      "grep -q 'aptget upgrade --with-new-pkgs' /usr/local/sbin/simpleos-system-setup && grep -q 'aptget --no-remove full-upgrade' /usr/local/sbin/simpleos-system-setup &&
       ! grep -qE 'aptget (full|dist)-upgrade' /usr/local/sbin/simpleos-system-setup"
# Choice of the apt command, held-back updates, restart marker and driver success: functions of the helper
# with an apt-get dummy (APTSIM: simulation with removal = "remove"; APTRC = exit code of the installation)
uw=$(mktemp -d)
cp "$SETUPLIB" "$uw/fn.sh"
cat > "$uw/apt-get" <<'MOCK'
#!/bin/sh
case "$*" in -s*) [ -n "${SIMLOG:-}" ] && echo "$*" >> "$SIMLOG"; [ "$APTSIM" = none ] && exit 0 ;; esac
# apt's summary before installing (APTSUM: freed = the new versions take less space, none = apt prints no summary)
case "$*" in *--assume-no*)
    [ "$APTSUM" = none ] && { echo "E: Could not get lock /var/lib/dpkg/lock-frontend"; exit 100; }
    echo "2 upgraded, 1 newly installed, 0 to remove and 0 not upgraded."
    echo "Need to get 0 B/51.2 MB of archives."
    if [ "$APTSUM" = freed ]; then echo "After this operation, 3072 kB disk space will be freed."
    else echo "After this operation, 1,120 MB of additional disk space will be used."; fi
    echo "Abort."; exit 1 ;;
esac
case "$*" in
    "-s full-upgrade")
        echo "Inst linux-image-amd64 [6.12.107-1] (6.12.122-1 Debian-Security:13/stable-security [amd64])"
        echo "Inst linux-image-6.12.122+deb13-amd64 (6.12.122-1 Debian-Security:13/stable-security [amd64])"
        [ "$APTSIM" = remove ] && { echo "Inst firmware-misc-nonfree [1] (2 Debian:13.8/stable [all])"; echo "Remv firmware-old [1]"; } ;;
    "-s upgrade --with-new-pkgs")
        echo "Inst linux-image-amd64 [6.12.107-1] (6.12.122-1 Debian-Security:13/stable-security [amd64])" ;;
    *) exit "${APTRC:-0}" ;;
esac
exit 0
MOCK
chmod 0755 "$uw/apt-get"
urun() { env APTSIM="$1" APTRC="${2:-0}" UPD="${3:-0}" ${URUN_ENV:-} sh -c ". $uw/fn.sh; REBOOT_FLAG=$uw/reboot APT_GET=$uw/apt-get dry=0
    apt_wait() { :; }; apt_get_update() { [ \"\$UPD\" = 0 ]; }; installed() { return 0; }; $4" > "$uw/out" 2>&1; }
check "helper: updates with new dependencies were left behind (full-upgrade if nothing is removed)" \
      "urun '' 0 0 'sos_apt_sim; echo \$SOS_SIM_MODE' && [ \"\$(cat $uw/out)\" = full ]"
check "helper: full-upgrade although it would remove packages" "urun remove 0 0 'sos_apt_sim; echo \$SOS_SIM_MODE' && [ \"\$(cat $uw/out)\" = safe ]"
# #205: one apt simulation per check (two only when full-upgrade would remove something) – it was up to six
check "helper: apt simulated more often than needed (#205)" \
      "rm -f $uw/sims; (URUN_ENV=SIMLOG=$uw/sims; urun '' 0 0 sos_apt_sim) && [ \$(grep -c . $uw/sims) = 1 ] &&
       rm -f $uw/sims; (URUN_ENV=SIMLOG=$uw/sims; urun remove 0 0 sos_apt_sim) && [ \$(grep -c . $uw/sims) = 2 ]"
check "helper: held-back updates not reported (HELD:)" \
      "urun remove 0 0 'sos_apt_sim; report_held' && grep -qx 'HELD: 1' $uw/out && grep -q 'removed): firmware-misc-nonfree\$' $uw/out &&
       urun none 0 0 'sos_apt_sim; report_held' && ! grep -q HELD $uw/out"
check "helper: kernel update without a restart marker (/run/reboot-required)" \
      "rm -f $uw/reboot*; urun '' 0 0 'sos_apt_sim; printf \"%s\\n\" \"\$SOS_SIM\" | sim_pkgs | mark_reboot' && [ -e $uw/reboot ] && grep -qx 'linux-image-6.12.122+deb13-amd64' $uw/reboot.pkgs &&
       { rm -f $uw/reboot*; urun '' 0 0 'printf \"tzdata\\ncurl\\n\" | mark_reboot' && [ ! -e $uw/reboot ]; }"   # { }: #251
check "drivers: a failed apt-get reports success (linux-image-amd64 is always installed)" \
      "! urun '' 100 0 'install_drivers linux-image-amd64' && ! grep -q 'STEP: Done' $uw/out && grep -q 'apt-get failed' $uw/out"
check "drivers: package lists not downloaded, success anyway" "! urun '' 0 1 'install_drivers linux-image-amd64' && ! grep -q 'STEP: Done' $uw/out"
check "drivers: success not detected or without a restart marker" \
      "rm -f $uw/reboot*; urun '' 0 0 'install_drivers linux-image-amd64' && grep -qx 'STEP: Done' $uw/out && [ -e $uw/reboot ]"
# #91: free space checked before the update (download 0 B: already in the cache; +1120 MB installed, +300 MB reserve)
URUN_ENV="SIMPLEOS_SETUP_FREE_ROOT_MB=1500"
check "helper: enough space for the update taken for too little (#91)" \
      "urun '' 0 0 'space_ok full linux-image-amd64 && echo ok' && grep -qx ok $uw/out && ! grep -q NOSPACE $uw/out"
URUN_ENV="SIMPLEOS_SETUP_FREE_ROOT_MB=1400"
check "helper: too little space for the update not noticed before installing (#91)" \
      "! urun '' 0 0 'space_ok full tzdata' && grep -qx 'NOSPACE: / 1420 1400' $uw/out"
URUN_ENV="SIMPLEOS_SETUP_FREE_ROOT_MB=310 APTSUM=freed"
check "helper: updates that free space counted as needing it" "urun '' 0 0 'space_ok safe tzdata' && ! grep -q NOSPACE $uw/out"
URUN_ENV="SIMPLEOS_SETUP_FREE_ROOT_MB=10 APTSUM=none"
check "helper: no summary from apt (lock, error) stops the update instead of leaving it to apt" "urun '' 0 0 'space_ok full tzdata' && ! grep -q NOSPACE $uw/out"
URUN_ENV="SIMPLEOS_SETUP_FREE_ROOT_MB=5000 SIMPLEOS_SETUP_BOOT=1 SIMPLEOS_SETUP_FREE_BOOT_MB=100"
check "helper: a new kernel with a full /boot partition not noticed" \
      "! urun '' 0 0 'space_ok full \"tzdata
linux-image-6.12.122+deb13-amd64\"' && grep -qx 'NOSPACE: /boot 150 100' $uw/out &&
       urun '' 0 0 'space_ok full tzdata' && ! grep -q NOSPACE $uw/out"
URUN_ENV="SIMPLEOS_SETUP_FREE_ROOT_MB=1400"
check "helper: space after the restore point not checked again" \
      "! urun '' 0 0 'SPACE_NEED=1420; space_still_ok' && grep -qx 'NOSPACE: / 1420 1400' $uw/out"
URUN_ENV=
so=/usr/local/sbin/simpleos-system-setup
la=$(grep -n '^ *if ! space_ok ' $so | head -n 1 | cut -d: -f1); lb=$(grep -n 'backup-helper --before-update ||' $so | head -n 1 | cut -d: -f1)
lc=$(grep -n '^ *if ! space_still_ok' $so | head -n 1 | cut -d: -f1); ld=$(grep -n 'aptget --no-remove full-upgrade' $so | head -n 1 | cut -d: -f1)
check "helper: the space check is not before the restore point and the installation" \
      '[ -n "$la" ] && [ -n "$lb" ] && [ -n "$lc" ] && [ -n "$ld" ] && [ "$la" -lt "$lb" ] && [ "$lb" -lt "$lc" ] && [ "$lc" -lt "$ld" ]'
RR=/etc/polkit-1/rules.d/50-simpleos-update-refresh.rules
# Wi-Fi: power saving off (drops to a few kB/s) – NetworkManager must really take over the file, and every
# driver option must exist in the image's kernel (otherwise the kernel silently ignores it)
check "Wi-Fi: power saving not off (NetworkManager does not take over 30-simpleos-wifi-powersave.conf)" \
      "NetworkManager --intern-config=$wt/nm-intern.conf --print-config 2>/dev/null | grep -A3 '^\\[connection-simpleos-wifi-powersave\\]' | grep -q '^wifi.powersave=2'"
check "Wi-Fi: driver options not effective (modprobe.d)" \
      "modprobe -c 2>/dev/null | grep -qx 'options rtw89_core disable_ps_mode=y' && modprobe -c 2>/dev/null | grep -qx 'options mt7921e disable_aspm=y'"
KV=$(ls /lib/modules | sort -V | tail -n 1)
while read -r kw mod params; do
    [ "$kw" = options ] || continue
    for kv in $params; do
        check "Wi-Fi: driver $mod ($KV) does not know the option ${kv%%=*}" \
              "modinfo -k $KV -F parm $mod 2>/dev/null | cut -d: -f1 | grep -qx '${kv%%=*}'"
    done
done < /etc/modprobe.d/simpleos-wifi.conf
check "Wi-Fi: iw missing (Report a Problem shows no Wi-Fi rate/power saving mode)" "command -v iw >/dev/null"
check "polkit: checking for updates needs a password (rule missing)" \
      "grep -q 'action.lookup(\"command_line\") == \"/usr/local/sbin/simpleos-system-setup --refresh\"' $RR &&
       grep -q 'subject.active && subject.local' $RR && [ \"\$(stat -c %a $RR)\" = 644 ]"
check "polkit: a standard user is asked for an administrator's password when Software Updates checks" \
      "! grep -q 'isInGroup' $RR"
check "polkit: the update rule allows more than --refresh" "! grep -qE 'upgrade|drivers|indexOf|startsWith' $RR"
# (simpleos-update checks with exactly the command line the rule allows: its runs below, pkexec dummy, "--refresh")
check "helper: restart marker also after a failed update" \
      "awk '/planned.*mark_reboot/ { ok = (prev ~ /-eq 0 \\]; then/) } { prev = \$0 } END { exit !ok }' /usr/local/sbin/simpleos-system-setup"
check "helper: --refresh missing or can be mixed" \
      "grep -q -- '--refresh)' /usr/local/sbin/simpleos-system-setup && { env SIMPLEOS_SETUP_ARGCHECK=1 SIMPLEOS_SETUP_DRYRUN=1 /usr/local/sbin/simpleos-system-setup --refresh --gaming >/dev/null 2>&1; [ \$? -eq 2 ]; }"
rm -rf "${uw:?}"
SSU0=/usr/local/sbin/simpleos-system-setup
check "helper: dpkg --configure -a does not wait for a background apt run" \
      "grep -B2 '^ *dpkg .*--configure -a >&2' $SSU0 | grep -q '^ *apt_wait\$'"
check "helper: a failing Flatpak update makes the whole update fail (no restart offer)" \
      "grep -q 'echo \"APPS: failed\"' $SSU0 && ! grep -q 'fail \"\$(_t .Flatpak apps could not be updated.)\"' $SSU0"
check "helper: a failing apt simulation counts as 'Already up to date' (no repair)" \
      "grep -q 'aptget --no-remove -f install' $SSU0 && grep -q 'if \[ \"\$SOS_SIM_RC\" -ne 0 \]; then' $SSU0"
check "simpleos-update: firmware offered in a VM (the helper never installs it there)" \
      "sed -n '/^firmware() {/,/^}/p' /usr/local/bin/simpleos-update | grep -q 'systemd-detect-virt -q --vm'"
check "helper: --upgrade runs completely with a progress bar even without pending updates" \
      "grep -q 'flatpak remote-ls --updates --system' /usr/local/sbin/simpleos-system-setup && grep -qF 'echo \"DONE: \$(_t '\\''Already up to date'\\'')\"' /usr/local/sbin/simpleos-system-setup"
check "simpleos-progress: a new STEP keeps the old description (#129)" \
      "python3 -c \"$PYLOAD; m = load('p', '/usr/local/bin/simpleos-progress'); st = m.State('x'); [st.feed(l) for l in ('STEP: Creating a restore point', 'STAGE: Finishing up', 'STEP: Installing updates')]; assert st.message == '' and st.title == 'Installing updates'\" 2>/dev/null"
check "simpleos-progress: the helper's final text DONE: is not taken over" \
      "python3 -c \"$PYLOAD; m = load('p', '/usr/local/bin/simpleos-progress'); st = m.State('x'); [st.feed(l) for l in ('STEP: Checking for updates', 'UPTODATE: 1', 'DONE: Already up to date')]; assert st.done_text == 'Already up to date' and st.title == 'Checking for updates'\" 2>/dev/null"
# apt-get update waits for running background updates (apt-daily holds the lists lock after the first boot)
# and tries once more; gaming does not go on installing with outdated lists (":i386" unknown)
aw=$(mktemp -d)
mkdir -p "$aw/bin"
cp "$SETUPLIB" "$aw/fn.sh"
printf '#!/bin/sh\nn=$(cat $T/sc 2>/dev/null || echo 0); echo $((n+1)) > $T/sc; [ "$n" -lt "${BUSY:-0}" ]\n' > "$aw/bin/systemctl"
printf '#!/bin/sh\nexit 1\n' > "$aw/bin/systemd-detect-virt"   # an installed system, not the installer's chroot
printf '#!/bin/sh\nexit 1\n' > "$aw/bin/pgrep"
printf '#!/bin/sh\nexit 0\n' > "$aw/bin/sleep"
printf '#!/bin/sh\nn=$(cat $T/ag 2>/dev/null || echo 0); echo $((n+1)) > $T/ag; [ "$n" -ge "${FAIL:-0}" ]\n' > "$aw/bin/apt-get"
chmod 0755 "$aw/bin/"*
awrun() { mkdir -p "$aw/$1"; env T="$aw/$1" PATH="$aw/bin:/usr/bin:/bin" $2 sh -c ". $aw/fn.sh; apt_get_update" > "$aw/$1/out"; }
check "helper: apt-get update does not wait for a running apt-daily" \
      "awrun busy BUSY=3 && [ \$(cat $aw/busy/ag) -eq 1 ] && grep -q '^STAGE: Waiting for a background update' $aw/busy/out"
check "helper: apt-get update without a second attempt" "awrun retry FAIL=1 && [ \$(cat $aw/retry/ag) -eq 2 ]"
check "helper: apt-get update does not report a permanent error" "! awrun fail FAIL=2"
mkdir -p "$aw/st"
check "helper: no time stamp after a successful apt-get update (simpleos-update would check again every time)" \
      "env T=$aw/st PATH=$aw/bin:/usr/bin:/bin sh -c '. $aw/fn.sh; APT_STAMP=$aw/st/stamp; apt_get_update' >/dev/null && [ -e $aw/st/stamp ]"
check "helper: time stamp despite a failed apt-get update" \
      "rm -f $aw/st/stamp $aw/st/ag; ! env T=$aw/st FAIL=2 PATH=$aw/bin:/usr/bin:/bin sh -c '. $aw/fn.sh; APT_STAMP=$aw/st/stamp; apt_get_update' >/dev/null && [ ! -e $aw/st/stamp ]"
check "helper: gaming installs despite failed package lists" \
      "grep -q 'if ! apt_update; then' /usr/local/sbin/simpleos-system-setup && ! grep -q 'apt-get -o DPkg::Lock::Timeout=300 update ||' /usr/local/sbin/simpleos-system-setup"
rm -rf "${aw:?}"
check "helper: the repair of an interrupted installation stops at a changed settings file (dpkg asks, nobody can answer)" \
      "grep -q '^    dpkg --force-confdef --force-confold --configure -a >&2 ||' $SSU"
# BIOS: grub-pc learns which disk holds GRUB (otherwise the next GRUB update fails without a dialog). Model: disk file
# $gp/disk (first sector with or without GRUB), /dev/disk/by-id in $gp/byid, debconf answers via ANSWER / $gp/set
gp=$(mktemp -d)
mkdir -p "$gp/bin" "$gp/grub/i386-pc" "$gp/byid"
printf '#!/bin/sh\n[ "$NOGRUBPC" = 1 ] && exit 1\necho "install ok installed"\n' > "$gp/bin/dpkg-query"
printf '#!/bin/sh\necho "$GP/disk"\n' > "$gp/bin/grub-probe"
printf '#!/bin/sh\ncat > /dev/null\n[ -n "$ANSWER" ] && echo "0 $ANSWER" || echo 0\n' > "$gp/bin/debconf-communicate"
printf '#!/bin/sh\ncat >> "$GP/set"\n' > "$gp/bin/debconf-set-selections"
chmod 0755 "$gp/bin/"*
GPH=/usr/local/lib/simpleos/grub-pc-devices
gprun() {   # grub|other (first sector of the disk), then variables
    rm -f "$gp/set"
    if [ "$1" = grub ]; then head -c 384 /dev/zero > "$gp/disk"; printf 'GRUB \0Geom' >> "$gp/disk"; else head -c 512 /dev/zero > "$gp/disk"; fi
    shift
    env -i GP="$gp" PATH="$gp/bin:/usr/bin:/bin" SIMPLEOS_GRUB_DIR="$gp/grub" SIMPLEOS_DISK_BY_ID="$gp/byid" "$@" sh $GPH 2>/dev/null
}
touch "$gp/grub/i386-pc/core.img"
check "grub-pc-devices: without a by-id name the device itself is not used" \
      "gprun grub && grep -qx 'grub-pc grub-pc/install_devices multiselect $gp/disk' $gp/set"
ln -s "$gp/disk" "$gp/byid/wwn-0x50014ee2"
ln -s "$gp/disk" "$gp/byid/ata-WDC_WD5000AAKX_WCC2E"
ln -s /dev/null "$gp/byid/ata-WDC_WD5000AAKX_WCC2E-part1"
check "grub-pc-devices: the GRUB disk is not set by its by-id name (ata- before wwn-, no partition)" \
      "gprun grub && grep -qx 'grub-pc grub-pc/install_devices multiselect $gp/byid/ata-WDC_WD5000AAKX_WCC2E' $gp/set"
rm -f "$gp/byid/ata-WDC_WD5000AAKX_WCC2E"
check "grub-pc-devices: only a wwn- name -> not used" \
      "gprun grub && grep -qx 'grub-pc grub-pc/install_devices multiselect $gp/byid/wwn-0x50014ee2' $gp/set"
check "grub-pc-devices: another boot loader in the first sector -> not 'no device, confirmed'" \
      "gprun other && grep -qx 'grub-pc grub-pc/install_devices_empty boolean true' $gp/set && ! grep -q 'multiselect /' $gp/set"
check "grub-pc-devices: an existing answer is changed" "gprun grub ANSWER=$gp/disk && [ ! -e $gp/set ]"
# the disk was replaced (the system cloned to an SSD): the old by-id name is gone, and grub-pc's postinst fails for good
check "grub-pc-devices: the stored disk does not exist any more -> GRUB updates fail for good" \
      "gprun grub ANSWER=$gp/byid/ata-OLD_DISK && grep -qx 'grub-pc grub-pc/install_devices multiselect $gp/byid/wwn-0x50014ee2' $gp/set"
check "grub-pc-devices: changes something without grub-pc (UEFI)" "gprun grub NOGRUBPC=1 && [ ! -e $gp/set ]"
rm -f "$gp/grub/i386-pc/core.img"
check "grub-pc-devices: changes something without core.img (GRUB never installed for BIOS)" "gprun grub && [ ! -e $gp/set ]"
rm -rf "${gp:?}"
check "grub-pc-devices not run by simpleos-post-install, --upgrade or a migration" \
      "grep -q '^/usr/local/lib/simpleos/grub-pc-devices ||' /usr/local/sbin/simpleos-post-install &&
       grep -q '^    /usr/local/lib/simpleos/grub-pc-devices ||' /usr/local/sbin/simpleos-system-setup &&
       [ -x /usr/share/simpleos/edition/migrations/system/030-grub-pc-devices ] && [ -x $GPH ]"
# Small initramfs for installed systems (MODULES=dep, #47): tried in a copy of /etc/initramfs-tools first, only then
# conf.d/simpleos-modules.conf; the live system keeps MODULES=most. Model: mkinitramfs writes the image when the copy has
# MODULES=dep (MKFAIL=1: fails, MKEMPTY=1: empty image), update-initramfs logs to $id/upd (UPDFAIL=1: fails)
id=$(mktemp -d)
mkdir -p "$id/bin" "$id/etc/conf.d" "$id/etc/hooks" "$id/boot"
printf '#!/bin/sh\nwhile [ $# -gt 1 ]; do case "$1" in -d) d=$2; shift ;; -o) o=$2; shift ;; esac; shift; done\necho "mkinitramfs $1" >> "$ID/mk"\n[ "$MKFAIL" = 1 ] && { echo "mkinitramfs: failed to determine device for /" >&2; exit 1; }\ngrep -qx MODULES=dep "$d/conf.d/simpleos-modules.conf" || exit 1\n[ "$MKEMPTY" = 1 ] && : > "$o" || echo initrd > "$o"\n' > "$id/bin/mkinitramfs"
printf '#!/bin/sh\necho "update-initramfs $*" >> "$ID/upd"\n[ "$UPDFAIL" != 1 ]\n' > "$id/bin/update-initramfs"
printf '#!/bin/sh\n[ "$CHROOT" = 1 ]\n' > "$id/bin/systemd-detect-virt"
chmod 0755 "$id/bin/"*
IDH=/usr/local/lib/simpleos/initramfs-dep
idrun() {   # --try|--apply, then variables
    rm -f "$id/mk" "$id/upd" "$id/etc/conf.d/simpleos-modules.conf"
    touch "$id/boot/vmlinuz-6.1.0-9-amd64" "$id/boot/vmlinuz-6.12.9+bpo-amd64"
    m=$1; shift
    env -i ID="$id" PATH="$id/bin:/usr/bin:/bin" SIMPLEOS_INITRAMFS_DIR="$id/etc" SIMPLEOS_BOOT_DIR="$id/boot" "$@" sh $IDH "$m" 2>/dev/null
}
IDC=$id/etc/conf.d/simpleos-modules.conf
check "initramfs-dep --try: test build works -> MODULES=dep not set, or set without a test of the newest kernel" \
      "idrun --try && grep -qx MODULES=dep $IDC && grep -qx 'mkinitramfs 6.12.9+bpo-amd64' $id/mk && [ ! -e $id/upd ]"
check "initramfs-dep --try: MODULES=dep set although the test build failed" "idrun --try MKFAIL=1 && [ ! -e $IDC ]"
check "initramfs-dep --try: MODULES=dep set although the test build was empty" "idrun --try MKEMPTY=1 && [ ! -e $IDC ]"
check "initramfs-dep --apply: not set, or the initramfs not rebuilt" \
      "idrun --apply && grep -qx MODULES=dep $IDC && grep -qx 'update-initramfs -u -k all' $id/upd"
check "initramfs-dep --apply: update-initramfs failed, MODULES=dep stays (the next kernel update would use it)" \
      "idrun --apply UPDFAIL=1 && [ ! -e $IDC ]"
check "initramfs-dep --apply: changes the image build (chroot)" "idrun --apply CHROOT=1 && [ ! -e $IDC ] && [ ! -e $id/mk ]"
check "initramfs-dep --try: runs in the installer's chroot (the new system) – must not skip it" "idrun --try CHROOT=1 && [ -e $IDC ]"
check "initramfs-dep: changes something when MODULES=dep is set already" \
      "idrun --try && rm -f $id/mk && env -i ID=$id PATH=$id/bin:/usr/bin:/bin SIMPLEOS_INITRAMFS_DIR=$id/etc SIMPLEOS_BOOT_DIR=$id/boot sh $IDH --apply 2>/dev/null && [ ! -e $id/mk ] && [ ! -e $id/upd ]"
rm -f "$id/boot/"* "$id/mk" "$IDC"
check "initramfs-dep: changes something without a kernel in /boot" \
      "env -i ID=$id PATH=$id/bin:/usr/bin:/bin SIMPLEOS_INITRAMFS_DIR=$id/etc SIMPLEOS_BOOT_DIR=$id/boot sh $IDH --try 2>/dev/null && [ ! -e $IDC ] && [ ! -e $id/mk ]"
check "initramfs-dep: wrong usage accepted" "! sh $IDH 2>/dev/null"
rm -rf "${id:?}"
check "initramfs: the live system (image) does not keep MODULES=most, or carries the MODULES=dep setting" \
      "grep -qx 'MODULES=most' /etc/initramfs-tools/initramfs.conf && [ ! -e /etc/initramfs-tools/conf.d/simpleos-modules.conf ]"
check "initramfs: MODULES=dep not tried at the installation, by a migration, or the extra drivers hook missing" \
      "grep -q '^in_target /usr/local/lib/simpleos/initramfs-dep --try || true' /usr/share/calamares/helpers/calamares-bootloader-config &&
       [ -x /usr/share/simpleos/edition/migrations/system/100-initramfs-dep ] && [ -x $IDH ] && sh -n $IDH &&
       [ -x /etc/initramfs-tools/hooks/simpleos-modules ] && sh -n /etc/initramfs-tools/hooks/simpleos-modules &&
       grep -q 'manual_add_modules ahci .* nvme vmd' /etc/initramfs-tools/hooks/simpleos-modules"
# The question for the disk password: Debian's text is "Caching passphrase for luks-<36 characters>". Only the text in the copies
# inside the initramfs changes – what unlocks the disk stays Debian's, and so does the text if Debian changes those lines
PT=/usr/local/lib/simpleos/disk-password-text; pt=$(mktemp -d)
ptnew() { rm -rf "$pt/i"; mkdir -p "$pt/i/lib/cryptsetup/scripts" "$pt/i/scripts/local-top"; cp /lib/cryptsetup/functions "$pt/i/lib/cryptsetup/"
    cp /lib/cryptsetup/scripts/decrypt_keyctl "$pt/i/lib/cryptsetup/scripts/"
    printf 'a() {\n        if [ $rv -ne 0 ]; then\n            cryptsetup_message "ERROR: $CRYPTTAB_NAME: cryptsetup failed, bad password or options?"\n        fi\n        cryptsetup_message "$CRYPTTAB_NAME: set up successfully"\n}\n' > "$pt/i/scripts/local-top/cryptroot"
    rm -rf "$pt/o"; cp -a "$pt/i" "$pt/o"; }
ptnew; ptrc=0; LANG=C $PT "$pt/i" >/dev/null 2>&1 || ptrc=$?
check "disk password: Debian's text stays (\"Caching passphrase for luks-…\")" \
      "[ $ptrc = 0 ] && grep -qx 'PROMPT_=\"Password for the encrypted disk: \"' $pt/i/lib/cryptsetup/scripts/decrypt_keyctl &&
       grep -q 'keyscriptarg=\"Password for the encrypted disk: \"' $pt/i/lib/cryptsetup/functions && grep -q -- '--text=\"\$\*\"' $pt/i/lib/cryptsetup/functions &&
       grep -q 'cryptsetup_message \"Wrong password. Please try again.\"' $pt/i/scripts/local-top/cryptroot && grep -q 'cryptsetup_message \"The disk is unlocked.\"' $pt/i/scripts/local-top/cryptroot"
check "disk password: more than the texts changed, or a file is no longer a valid script" \
      "[ \"\$(diff -r $pt/o $pt/i | grep -c '^>')\" = 5 ] && [ \"\$(diff -r $pt/o $pt/i | grep -c '^<')\" = 5 ] && for f in lib/cryptsetup/functions lib/cryptsetup/scripts/decrypt_keyctl scripts/local-top/cryptroot; do
       sh -n $pt/i/\$f && [ \"\$(stat -c %a $pt/i/\$f)\" = \"\$(stat -c %a $pt/o/\$f)\" ] || exit 1; done"
# (the image has only the English locale, so gettext is played)
mkdir "$pt/bin"; printf '#!/bin/sh\n[ "$LC_ALL|$1|$2" = "de_DE.UTF-8|--|Password for the encrypted disk" ] && printf "Passwort für die verschlüsselte Festplatte" || printf %%s "$2"\n' > "$pt/bin/gettext"; chmod 0755 "$pt/bin/gettext"
# The language of the system that is being installed: the installer runs with LANG=en_US.UTF-8, so a German installation asked in English
ptnew; echo 'LANG=de_DE.UTF-8' > "$pt/locale"
env LANGUAGE=en LANG=en_US.UTF-8 SIMPLEOS_LOCALE_FILE="$pt/locale" PATH="$pt/bin:$PATH" $PT "$pt/i" >/dev/null 2>&1 || true
check "disk password: not in German on a German system when the installer runs in English" "grep -qx 'PROMPT_=\"Passwort für die verschlüsselte Festplatte: \"' $pt/i/lib/cryptsetup/scripts/decrypt_keyctl"
ptnew; printf '#!/bin/sh\necho other\n' | tee "$pt/i/lib/cryptsetup/functions" "$pt/i/scripts/local-top/cryptroot" "$pt/o/lib/cryptsetup/functions" > "$pt/o/scripts/local-top/cryptroot"; rm "$pt"/?/lib/cryptsetup/scripts/decrypt_keyctl
check "disk password: Debian has other lines or no such file – the initramfs cannot be built, or something else changes" \
      "$PT $pt/i >/dev/null 2>&1 && diff -r $pt/o $pt/i && $PT $pt/none >/dev/null 2>&1"
rm -rf "${pt:?}"
check "disk password: the hook of the initramfs is missing, runs before cryptsetup's, or can stop the build" \
      "h=/etc/initramfs-tools/hooks/simpleos-password-text; [ -x \$h ] && sh -n \$h && \$h prereqs && grep -qF '$PT \"\$DESTDIR\" || true' \$h"
check "initramfs: zstd missing (COMPRESS=zstd falls back to gzip)" \
      "command -v zstd >/dev/null && grep -qx 'COMPRESS=zstd' /etc/initramfs-tools/initramfs.conf"
check "helper: --upgrade can be mixed with other actions" \
      "env SIMPLEOS_SETUP_ARGCHECK=1 SIMPLEOS_SETUP_DRYRUN=1 /usr/local/sbin/simpleos-system-setup --upgrade --gaming >/dev/null 2>&1; [ \$? -eq 2 ]"
# Every call a tool really makes must be accepted (simpleos-update --upgrade/--refresh,
# wizard/Software Center, browser selection, Control Center firewall, drivers, simpleos-post-install --repos) – a
# wrong combination check once rejected EVERY update as an invalid call (exit 2)
for a in "--upgrade" "--refresh" "--repos" "--firewall on" "--firewall off" "--drivers intel-microcode nvidia-driver" \
         "--browser chromium --purge-firefox" "--browser mullvad --office onlyoffice --gaming" "--office libreoffice" "--gaming" \
         "--bridge" "--devtools" "--gaming --bridge --devtools" \
         "--locale de_CH.UTF-8" "--locale en_US.UTF-8 --formats de_DE.UTF-8" "--locale sr_RS@latin" \
         "--keyboard ch:fr" "--keyboard de" "--keyboard us:" "--keyboard us:dvorak-intl" "--keyboard de:T3"; do
    check "helper: valid call '$a' rejected" \
          "SIMPLEOS_SETUP_ARGCHECK=1 /usr/local/sbin/simpleos-system-setup $a 2>/dev/null | grep -qx 'ARGS: ok'"
done
for a in "--upgrade --refresh" "--repos --upgrade" "--refresh --browser mullvad" "--upgrade --office libreoffice" "--drivers" \
         "--locale" "--locale de_DE" "--locale xx_XX.UTF-8" "--locale ../de_DE.UTF-8" "--formats de_DE.UTF-8" \
         "--locale de_CH.UTF-8 --upgrade" "--locale de_CH.UTF-8 --formats de_DE" "--locale de_CH.UTF-8 --gaming" \
         "--upgrade --bridge" "--devtools --firewall on" "--refresh --devtools" \
         "--keyboard" "--keyboard xx" "--keyboard ch:nope" "--keyboard de:fr" "--keyboard :fr" "--keyboard ../de" "--keyboard -de" \
         "--keyboard de --upgrade" "--keyboard de --gaming" "--keyboard de --locale de_CH.UTF-8"; do
    check "helper: invalid call '$a' accepted" "! SIMPLEOS_SETUP_ARGCHECK=1 /usr/local/sbin/simpleos-system-setup $a >/dev/null 2>&1"
done
# (simpleos-update installs with "--upgrade": its runs below, pkexec dummy)
# Control Center → Language & Region (#42): --locale switches the locales on (locale-enable dummy), writes /etc/default/locale
# without the old LANGUAGE/LC_ALL lines, ALWAYS with the LC_* lines (= the formats, or the language): LightDM's environment
# keeps the boot's LC_* values, a file with only LANG left the old formats in the session; locale-enable failing -> nothing written
LR=$(mktemp -d)
printf 'de_CH.UTF-8 UTF-8\nde_DE ISO-8859-1\nde_DE.UTF-8 UTF-8\nen_US.UTF-8 UTF-8\n' > "$LR/supported"
printf '#!/bin/sh\necho "$*" >> "%s/enabled"\necho "Generating locales (this might take a while)..."\n[ "$LR_FAIL" != 1 ]\n' "$LR" > "$LR/enable"; chmod 0755 "$LR/enable"
lrun() { printf 'LANG=en_US.UTF-8\nLANGUAGE=en_US:en\nLC_ALL=C\nLC_TIME=en_GB.UTF-8\n' > "$LR/locale"; rm -f "$LR/enabled"
         SIMPLEOS_SETUP_DRYRUN=1 SIMPLEOS_SUPPORTED=$LR/supported SIMPLEOS_LOCALE_FILE=$LR/locale SIMPLEOS_LOCALE_ENABLE=$LR/enable \
             /usr/local/sbin/simpleos-system-setup "$@" > "$LR/out" 2>&1; }
check "helper --locale: language not set, old LANGUAGE/LC_ALL/LC_TIME lines kept, formats missing or locale not switched on" \
      "lrun --locale de_CH.UTF-8 && [ \"\$(head -n 1 $LR/locale)\" = 'LANG=de_CH.UTF-8' ] && grep -qx 'de_CH.UTF-8' $LR/enabled &&
       [ \"\$(grep -c '^LC_[A-Z]*=de_CH.UTF-8\$' $LR/locale)\" -eq 9 ] && [ \"\$(wc -l < $LR/locale)\" -eq 10 ] &&
       grep -qx 'STEP: Setting the language' $LR/out && [ \"\$(stat -c %a $LR/locale)\" = 644 ]"
check "helper --locale --formats: the formats are not written as LC_* lines (the installer's set)" \
      "lrun --locale de_CH.UTF-8 --formats de_DE.UTF-8 && grep -qx 'de_CH.UTF-8 de_DE.UTF-8' $LR/enabled &&
       [ \"\$(head -n 1 $LR/locale)\" = 'LANG=de_CH.UTF-8' ] && [ \"\$(grep -c '^LC_[A-Z]*=de_DE.UTF-8\$' $LR/locale)\" -eq 9 ] &&
       grep -qx 'LC_TIME=de_DE.UTF-8' $LR/locale && ! grep -q 'LC_ALL\|LANGUAGE\|LC_MESSAGES' $LR/locale"
check "helper --locale --formats: formats equal to the language written wrong" \
      "lrun --locale de_CH.UTF-8 --formats de_CH.UTF-8 && [ \"\$(grep -c '=de_CH.UTF-8\$' $LR/locale)\" -eq 10 ]"
# locale-gen's English lines stood in the progress window ("Generating locales (this might take a while)...")
check "helper --locale: locale-gen's own lines reach the progress window" \
      "lrun --locale de_CH.UTF-8 && [ -s $LR/enabled ] && ! SIMPLEOS_SETUP_DRYRUN=1 SIMPLEOS_SUPPORTED=$LR/supported SIMPLEOS_LOCALE_FILE=$LR/locale SIMPLEOS_LOCALE_ENABLE=$LR/enable /usr/local/sbin/simpleos-system-setup --locale de_CH.UTF-8 2>/dev/null | grep -q Generating"
check "helper --locale: /etc/default/locale changed although the locales could not be generated" \
      "! LR_FAIL=1 lrun --locale de_CH.UTF-8 && grep -qx 'LANGUAGE=en_US:en' $LR/locale && ! ls $LR/locale.?* >/dev/null 2>&1"
rm -rf "${LR:?}"
# Keyboard layout (simpleos-keyboard-setup): --keyboard writes /etc/default/keyboard. systemd of Debian 13 only reads that
# file ("localectl set-x11-keymap": access denied), so the login screen kept the installer's layout. Only layout and
# variant change – the model, the options (the installer's key for switching between two layouts) and comments stay
KR=$(mktemp -d)
krun() { SIMPLEOS_SETUP_DRYRUN=1 SIMPLEOS_KEYBOARD_FILE=$KR/keyboard /usr/local/sbin/simpleos-system-setup --keyboard "$1" > "$KR/out" 2>&1; }
kfile() { printf '# KEYBOARD CONFIGURATION FILE\nXKBMODEL="pc104"\nXKBLAYOUT="us,ru"\nXKBVARIANT=","\nXKBOPTIONS="grp:alt_shift_toggle"\nBACKSPACE="guess"\n' > "$KR/keyboard"; }
check "helper --keyboard: layout or variant not written, or the file's other lines changed" \
      "kfile && krun ch:fr && [ \"\$(cat $KR/keyboard)\" = \"\$(printf '# KEYBOARD CONFIGURATION FILE\nXKBMODEL=\"pc104\"\nXKBLAYOUT=\"ch\"\nXKBVARIANT=\"fr\"\nXKBOPTIONS=\"grp:alt_shift_toggle\"\nBACKSPACE=\"guess\"')\" ] &&
       [ \"\$(stat -c %a $KR/keyboard)\" = 644 ] && ! ls $KR/keyboard.?* >/dev/null 2>&1"
check "helper --keyboard: the old variant stays when the new layout has none" \
      "krun de && grep -qx 'XKBLAYOUT=\"de\"' $KR/keyboard && grep -qx 'XKBVARIANT=\"\"' $KR/keyboard"
check "helper --keyboard: no /etc/default/keyboard – none is made" \
      "rm -f $KR/keyboard && krun ch && grep -qx 'XKBMODEL=\"pc105\"' $KR/keyboard && grep -qx 'XKBLAYOUT=\"ch\"' $KR/keyboard && grep -qx 'XKBVARIANT=\"\"' $KR/keyboard"
kopt() { printf 'XKBLAYOUT="de"\nXKBVARIANT="T3"\n%s\n' "$1" > "$KR/keyboard"; krun "$2" && . "$KR/keyboard"; }
check "helper --keyboard: Russian alone – the login screen and the disk password cannot take Latin letters (locked out)" \
      "(kopt 'XKBOPTIONS=\"\"' ru && [ \"\$XKBLAYOUT|\$XKBVARIANT|\$XKBOPTIONS\" = 'us,ru|,|grp:alt_shift_toggle' ]) &&
       (kopt '' ru:phonetic && [ \"\$XKBLAYOUT|\$XKBVARIANT|\$XKBOPTIONS\" = 'us,ru|,phonetic|grp:alt_shift_toggle' ])"
check "helper --keyboard: own options lost, or a second way to switch added" \
      "(kopt 'XKBOPTIONS=compose:menu' gr && [ \"\$XKBOPTIONS\" = 'compose:menu,grp:alt_shift_toggle' ]) &&
       (kopt 'XKBOPTIONS=\"grp:caps_toggle\"' gr && [ \"\$XKBOPTIONS\" = grp:caps_toggle ])"
check "helper --keyboard: a layout with Latin letters gets US English in front" \
      "(kopt 'XKBOPTIONS=\"\"' rs:latin && [ \"\$XKBLAYOUT|\$XKBVARIANT|\$XKBOPTIONS\" = 'rs|latin|' ])"
check "helper --keyboard: an unknown layout changes the file" \
      "kfile && ! krun xx && grep -qx 'XKBLAYOUT=\"us,ru\"' $KR/keyboard"
check "helper --keyboard: says done although the file could not be written" \
      "! SIMPLEOS_SETUP_DRYRUN=1 SIMPLEOS_KEYBOARD_FILE=$KR/missing/keyboard /usr/local/sbin/simpleos-system-setup --keyboard de >/dev/null 2>&1"
# With an encrypted disk (/boot outside, #277) the start asks for its password with the layout that is in the initramfs. It
# kept the old layout until the next kernel update made a new initramfs, and changed only then: the right password
# was refused at every start. crypttab "none" = the start asks; a key file = GRUB asked, with its US keyboard
printf '#!/bin/sh\necho "$* $(sed -n s/^XKBLAYOUT=//p %s/keyboard)" >> %s/ui\necho "update-initramfs: Generating"\nexit ${UI_RC:-0}\n' "$KR" "$KR" > "$KR/update-initramfs"
printf '#!/bin/sh\necho "$*" >> %s/inhibit\nwhile case "$1" in --*) true ;; *) false ;; esac; do shift; done\nexec "$@"\n' "$KR" > "$KR/inhibit-mock"
chmod 0755 "$KR/update-initramfs" "$KR/inhibit-mock"
kdisk() { printf '# crypttab\n%s\n' "$1" > "$KR/crypttab"; rm -f "$KR/ui" "$KR/inhibit"; kfile
    SIMPLEOS_SETUP_DRYRUN=1 SIMPLEOS_KEYBOARD_FILE=$KR/keyboard SIMPLEOS_CRYPTTAB=$KR/crypttab SIMPLEOS_UPDATE_INITRAMFS=$KR/update-initramfs \
        SIMPLEOS_TEST_INHIBIT=$KR/inhibit-mock /usr/local/sbin/simpleos-system-setup --keyboard de > "$KR/out" 2>/dev/null; }
check "helper --keyboard: encrypted disk – the start asks for the password with the old layout until a kernel update" \
      "kdisk 'luks-1 UUID=1 none luks,discard,tries=0' && [ \"\$(cat $KR/ui)\" = '-u -k all \"de\"' ] && [ \"\$(cat $KR/out)\" = disk-password ]"
check "helper --keyboard: encrypted disk – the computer can be switched off while the initramfs is made" \
      "kdisk 'luks-1 UUID=1 none luks,discard,tries=0' && grep -q -- '--what=shutdown:sleep' $KR/inhibit"
check "helper --keyboard: a new initramfs without an encrypted disk, or where GRUB asks for the password" \
      "kdisk '' && kdisk 'luks-1 UUID=1 /crypto_keyfile.bin luks,discard,keyscript=/bin/cat' && [ ! -e $KR/ui ] && [ ! -e $KR/inhibit ] && [ ! -s $KR/out ]"
check "helper --keyboard: the initramfs could not be made – login screen and disk password have different layouts, or says done" \
      "! UI_RC=1 kdisk 'luks-1 UUID=1 none luks,discard,tries=0' && [ -s $KR/ui ] && grep -qx 'XKBLAYOUT=\"us,ru\"' $KR/keyboard && [ ! -s $KR/out ] && ! ls $KR/keyboard.?* >/dev/null 2>&1"
rm -rf "${KR:?}"

# Click paths with the same dummies as above + power, apt, pkexec, file manager (helper_mocks, 01-sandbox.sh); every
# case: exit 0
helper_mocks
hcase "$P" "menu" "" "" "-" \
    '[ "$(row 0 1)" = "Lock" ] && [ "$(row 0 2)" = "Sleep" ] && [ "$(row 0 3)" = "Restart" ] &&
     [ "$(row 0 4)" = "Shut down" ] && [ "$(row 0 5)" = "Sign out" ] && [ $(grep -c . $S/rofi.0) -eq 5 ] && [ ! -s $S/power ]'
hcase "$P" "Lock" "" "SIMPLEOS_LIVE=0" "0" 'grep -qx "dm-tool lock" $S/power'
hcase "$P" "Lock in the live session: hint instead (password unknown)" "" "SIMPLEOS_LIVE=1" "0" '[ ! -s $S/power ] && grep -q "not locked in Live Mode" $S/notify'
hcase "$P --lock" "Super+L in the live session: hint instead" "" "SIMPLEOS_LIVE=1" "" '[ ! -s $S/power ] && grep -q "not locked in Live Mode" $S/notify'
# (without XDG_VTNR/XDG_SESSION_ID, as here, --lock-now asks logind for the session first – #134; not a power action)
hcase "$P" "Sleep locks first" "" "SIMPLEOS_LIVE=0" "1" '[ "$(grep -v "^loginctl show-" $S/power)" = "dm-tool lock
systemctl -i suspend" ]'
hcase "$P" "Sleep in the live session does not lock (password unknown)" "" "SIMPLEOS_LIVE=1" "1" '[ "$(cat $S/power)" = "systemctl -i suspend" ]'
hcase "$P" "Restart" "" "" "2" 'grep -qx "systemctl -i reboot" $S/power'
hcase "$P" "Shut down" "" "" "3" 'grep -qx "systemctl -i poweroff" $S/power'
hcase "$P" "Sign out" "" "" "4" 'grep -qx "openbox --exit" $S/power'
# #68: "Switch user" only when another person has an account here, never in the live session
hcase "$P" "Switch user with a second account" "" "SIMPLEOS_OTHER_USERS=1 SIMPLEOS_LIVE=0" "4" \
    '[ "$(row 0 5)" = "Switch user" ] && [ "$(row 0 6)" = "Sign out" ] && grep -qx "dm-tool switch-to-greeter" $S/power'
hcase "$P" "Switch user in the live session" "" "SIMPLEOS_OTHER_USERS=1 SIMPLEOS_LIVE=1" "-" '! grep -q "Switch user" $S/rofi.0'
hcase "$P" "Restart fails -> notification" "" "POWER_RC=1" "2" 'grep -q "could not restart" $S/notify'
# --run ACTION (#220): the same action without the menu, with the same checks (search, Control Center, Software Updates)
hcase "$P --run restart" "--run: no menu" "" "" "" 'grep -qx "systemctl -i reboot" $S/power && [ ! -e $S/rofi.0 ]'
# through simpleos-power: with a screen (DISPLAY, xset) it goes dark first and systemctl may not ask (#167)
printf '#!/bin/sh\necho "xset $*" >> "$WT/power"\n' > "$wt/mock/xset"; chmod 0755 "$wt/mock/xset"
hcase "$P --run restart" "the screen does not go dark before the restart (#167)" "" "DISPLAY=:9" "" \
    '[ "$(grep -v "^loginctl" $S/power)" = "xset dpms force off
systemctl --no-ask-password reboot" ]'
rm -f "$wt/mock/xset"
hcase "$P --run lock" "--run lock in the live session: hint instead" "" "SIMPLEOS_LIVE=1" "" \
    '[ ! -s $S/power ] && grep -q "not locked in Live Mode" $S/notify && [ ! -e $S/rofi.0 ]'
hcase "$P --run switch" "--run switch in the live session: hint instead" "" "SIMPLEOS_LIVE=1" "" \
    '[ ! -s $S/power ] && grep -q "not available in Live Mode" $S/notify'
hcase "$P --run shutdown" "--run asks when someone else is signed in" "" "SIMPLEOS_SIGNED_IN=Max" "0" \
    '[ "$(row 0 1)" = "Cancel" ] && grep -q "Also signed in: Max" $S/rofi.args && [ ! -s $S/power ]'
hcase "$P --run shutdown" "--run: shut down anyway" "" "SIMPLEOS_SIGNED_IN=Max" "1" 'grep -qx "systemctl -i poweroff" $S/power'
# #249: while Simple OS installs (its helpers' block inhibitor "Simple OS" on shutdown) Shut down/Restart/Sleep ask first;
# the power button service's own "Simple OS" inhibitor (handle-power-key only) does not count
cat > "$wt/mock/systemd-inhibit" <<'MOCK'
#!/bin/sh
[ "$*" = "--list --no-legend --no-pager" ] || exit 1
echo 'Simple OS      0    root  812  systemd-inhibit handle-power-key                   Power button: sleep on the lock screen block'
[ "$INHIBITS" = upd ] && echo 'Simple OS      0    root  4242 systemd-inhibit shutdown:sleep:handle-lid-switch   Installing software                    block'
[ "$INHIBITS" = inst ] && echo 'Simple OS installer 1000 simple 900 systemd-inhibit shutdown:sleep:idle:handle-power-key Installing Simple OS – switching off now can leave the disk unable to start block'
exit 0
MOCK
chmod 0755 "$wt/mock/systemd-inhibit"
hcase "$P --run shutdown" "--run asks while Simple OS installs (#249)" "" "INHIBITS=upd" "0" \
    '[ "$(row 0 1)" = "Keep working" ] && grep -q "Simple OS is installing updates or software" $S/rofi.args && [ ! -s $S/power ]'
hcase "$P --run restart" "--run: restart anyway while Simple OS installs (#249)" "" "INHIBITS=upd" "1" 'grep -qx "systemctl -i reboot" $S/power'
hcase "$P" "Sleep while Simple OS installs: Keep working does nothing (#249)" "" "INHIBITS=upd SIMPLEOS_LIVE=1" "1 0" '[ ! -s $S/power ]'
hcase "$P --run shutdown" "the power button service's own inhibitor counts as installing (#249)" "" "INHIBITS=pk" "" \
    'grep -qx "systemctl -i poweroff" $S/power && [ ! -e $S/rofi.0 ]'
hcase "$P --run shutdown" "the installer's inhibitor counts as an update – a second question after its own (#271)" "" "INHIBITS=inst" "" \
    'grep -qx "systemctl -i poweroff" $S/power && [ ! -e $S/rofi.0 ]'
hcase "$P --run sleep" "Sleep anyway: locked before the password window of the suspend call could be answered (#271)" "" \
    "INHIBITS=upd SIMPLEOS_LIVE=0" "1" '[ "$(cat $S/power)" = "systemctl -i suspend" ]'
hcase "$P --run sleep" "Sleep no longer locks first when nothing is being installed (#271)" "" "INHIBITS=pk SIMPLEOS_LIVE=0" "" \
    'grep -q "^dm-tool lock" $S/power && [ "$(tail -n 1 $S/power)" = "systemctl -i suspend" ]'
hcase "$P --run sleep" "a refused Sleep asks for the password a second time (loginctl after systemctl, #271)" "" \
    "INHIBITS=upd SIMPLEOS_LIVE=0 POWER_RC=1" "1" '[ "$(cat $S/power)" = "systemctl -i suspend" ] && grep -q "Sleep is not available" $S/notify'
rm -f "$wt/mock/systemd-inhibit"
check "simpleos-powermenu --run: an unknown action is not refused" \
      "env -i HOME=$wt/home PATH=/usr/bin:/bin $P --run reboot-now >/dev/null 2>&1; [ \$? = 2 ]"
# #234: no "loginctl lock-session" after a failed lock – it returns 0 without locking anything
hcase "$P" "Lock without dm-tool: no message, or loginctl's exit 0 counted as locked" "dm-tool" "SIMPLEOS_LIVE=0" "0" \
    '! grep -q "lock-session" $S/power && grep -q "could not be locked" $S/notify'
hcase "$P" "Lock fails (dm-tool): no message" "" "SIMPLEOS_LIVE=0 DMTOOL_RC=1" "0" \
    'grep -qx "dm-tool lock" $S/power && ! grep -q "lock-session" $S/power && grep -q "could not be locked" $S/notify'
hcase "$P" "rofi missing -> notification" "rofi" "" "" 'grep -q "Right-click the desktop" $S/notify'
hcase "$P" "rofi grab error -> new attempt" "" "ROFI=grab" "-" '[ -s $S/rofi.0 ] && [ ! -s $S/notify ]'
HELP=/usr/local/bin/simpleos-help
hcase "$HELP" "overview" "" "" "-" \
    'ok=1; for k in "Super+Enter" "Super+B" "Super+E" "Super+X" "Super+N"; do grep -q "^$k " $S/rofi.0 || ok=0; done
     [ $ok = 1 ] && grep -q "^Super+H / Super+Shift+?" $S/rofi.0'
hcase "$HELP" "rofi missing -> notification with shortcuts" "rofi" "" "" 'grep -q "Super+X: power menu" $S/notify'
U=/usr/local/bin/simpleos-update
hcase "$U --check" "check without updates: silent" "" "UPDATES=0" "" '[ ! -s $S/notify ] && [ ! -e $S/rofi.0 ]'
hcase "$U --check" "check with updates, notification dismissed" "" "UPDATES=3" "" \
    'grep -q "3 updates are ready to install" $S/notify && [ ! -e $S/rofi.0 ] && [ ! -e $S/pkexec ]'
hcase "$U --check" "notification clicked -> window -> installation" "" "UPDATES=3 NOTIFY_ACTION=yes" "0" \
    '[ "$(row 0 1)" = "Install now" ] && grep -q "<b>3 updates available</b>" $S/rofi.args && grep -q "^firefox-esr, libc6, openssl" $S/rofi.args &&
     grep -qx "/usr/local/sbin/simpleos-system-setup --upgrade" $S/pkexec && grep -q "Your system is up to date" $S/notify'
hcase "$U" "window: Not now" "" "UPDATES=2" "1" '! grep -q -- "--upgrade" $S/pkexec && [ "$(row 0 2)" = "Not now" ]'
hcase "$U" "window: many updates shortened" "" "UPDATES=6" "-" 'grep -q "6 updates available" $S/rofi.args && grep -q "tzdata, …" $S/rofi.args'
# Opening the window = checking by itself (lists older than 30 minutes), then the result right away – no second call
hcase "$U" "opening checks by itself; without updates only a notification" "" "UPDATES=0" "" \
    'grep -qx "/usr/local/sbin/simpleos-system-setup --refresh" $S/pkexec && ! grep -q -- "--upgrade" $S/pkexec &&
     [ ! -e $S/rofi.0 ] && grep -q "Your system is up to date" $S/notify'
hcase "$U" "opening: checked, updates there -> Install now right away" "" "UPDATES=2" "0" \
    'grep -qx "/usr/local/sbin/simpleos-system-setup --refresh" $S/pkexec && [ "$(row 0 1)" = "Install now" ] &&
     [ "$(sed -n 2p $S/pkexec)" = "/usr/local/sbin/simpleos-system-setup --upgrade" ]'
touch "$wt/apt-stamp"
hcase "$U" "lists just downloaded -> do not check again" "" "UPDATES=1 SIMPLEOS_APT_STAMPS=$wt/apt-stamp" "1" '[ ! -e $S/pkexec ]'
rm -f "$wt/apt-stamp"
hcase "$U" "checking fails, updates known -> window with a hint" "" "UPDATES=1 PKEXEC_RC=1" "1" \
    'grep -q "could not check online" $S/rofi.args && [ "$(row 0 1)" = "Install now" ]'
printf '#!/bin/sh\necho "simpleos-cleaner $*" > "$WT/opened"\n' > "$wt/mock/simpleos-cleaner"; chmod 0755 "$wt/mock/simpleos-cleaner"
hcase "$U" "not enough space (#91): a clear message before anything changed, Storage Cleaner offered" "" \
    "UPDATES=1 PKEXEC_RC=1 PKEXEC_OUT=NOSPACE:_/_1420_800 NOTIFY_ACTION=yes" "0" \
    'grep -q "about 1420 MB are needed, 800 MB are free. Nothing was changed" $S/notify &&
     for _ in 1 2 3 4 5 6 7 8 9 10; do [ -e $S/opened ] && break; sleep 0.2; done; grep -qx "simpleos-cleaner " $S/opened'
rm -f "$wt/mock/simpleos-cleaner"
hcase "$U" "checking fails, nothing known -> notification instead of 'up to date'" "" "UPDATES=0 PKEXEC_RC=1" "" \
    'grep -q "could not be checked right now" $S/notify && ! grep -qs "up to date" $S/notify'
hcase "$U" "an update that would only work by removing does not count" "" "UPDATES=2 NEEDREMOVE=1" "-" \
    'grep -q "<b>2 updates available</b>" $S/rofi.args && ! grep -q "firmware-misc-nonfree\|linux-image-6" $S/rofi.args'
hcase "$U" "held-back updates -> an honest notification instead of 'up to date'" "" "UPDATES=1 PKEXEC_OUT=HELD:_2" "0" \
    'grep -q "2 updates could not be installed automatically" $S/notify && ! grep -qs "up to date" $S/notify'
hcase "$U" "only held-back updates: the window says so instead of 'up to date'" "" "UPDATES=0 NEEDREMOVE=1" "" \
    'grep -q "1 update could not be installed automatically" $S/notify && ! grep -qs "up to date" $S/notify && [ ! -e $S/rofi.0 ]'
hcase "$U" "apt cannot simulate (broken dependencies): repair offered instead of 'up to date'" "" "APTFAIL=1" "-" \
    'grep -q "<b>1 update available</b>" $S/rofi.args && grep -q "Repair the software installation" $S/rofi.args && ! grep -qs "up to date" $S/notify'
# a power cut or a failed installation leaves packages half installed: apt's simulation says nothing about them
printf '#!/bin/sh\n[ -n "${HALF:-}" ] || exec /usr/bin/dpkg-query "$@"\nprintf "installed\\n%%s\\ninstalled\\nconfig-files\\n" $HALF\n' > "$wt/mock/dpkg-query"; chmod 0755 "$wt/mock/dpkg-query"
hcase "$U" "a package is only unpacked (power cut): repair offered instead of 'up to date'" "" "UPDATES=0 HALF=unpacked" "-" \
    'grep -q "<b>1 update available</b>" $S/rofi.args && grep -q "Repair the software installation" $S/rofi.args && ! grep -qs "up to date" $S/notify'
hcase "$U" "a removed package's settings are nothing to repair" "" "UPDATES=0 HALF=config-files" "" 'grep -q "up to date" $S/notify'
rm -f "$wt/mock/dpkg-query"
touch "$wt/reboot-required"
hcase "$U" "apps fail: system updates installed, restart still offered" "" \
    "UPDATES=1 PKEXEC_OUT=APPS:_failed SIMPLEOS_REBOOT_FLAG=$wt/reboot-required" "0" \
    'grep -q "Some apps from the Software Store could not be updated" $S/notify && grep -q "Restart…" $S/notify'
rm -f "$wt/reboot-required"
hcase "$U" "apps fail, nothing else: no 'up to date'" "" "UPDATES=1 PKEXEC_OUT=APPS:_failed" "0" \
    'grep -q "Some apps from the Software Store could not be updated" $S/notify && ! grep -qs "up to date" $S/notify'
# Restart: never directly from the notification, only after asking ("Restart now" / "Later")
touch "$wt/reboot-required"
hcase "$U" "restart: notification clicked, then Later -> no restart" "" \
    "UPDATES=1 NOTIFY_ACTION=default SIMPLEOS_REBOOT_FLAG=$wt/reboot-required" "0 1" \
    '[ "$(row 1 1)" = "Restart now" ] && [ "$(row 1 2)" = "Later" ] && grep -q "Save your work first" $S/rofi.args && [ ! -s $S/power ]'
hcase "$U" "restart: only after 'Restart now'" "" "UPDATES=1 NOTIFY_ACTION=default SIMPLEOS_REBOOT_FLAG=$wt/reboot-required" "0 0" \
    'grep -qx "systemctl -i reboot" $S/power'
hcase "$U" "restart notification open: lock released (Software Updates opens again)" "" \
    "UPDATES=1 SIMPLEOS_REBOOT_FLAG=$wt/reboot-required" "0" 'grep -q "Restart…" $S/notify && ! grep -q "Restart…" $S/lockheld 2>/dev/null'
hcase "$U" "restart: notification dismissed -> nothing" "" "UPDATES=1 SIMPLEOS_REBOOT_FLAG=$wt/reboot-required" "0" \
    '[ ! -e $S/rofi.1 ] && [ ! -s $S/power ] && grep -q "needs a restart" $S/notify'
rm -f "$wt/reboot-required"
# New Simple OS edition (package simpleos): by name at the top, afterwards the hint to sign in again
hcase "$U" "new Simple OS edition first, by name" "" "UPDATES=2 NEWEDITION=1" "-" \
    'grep -q "<b>3 updates available</b>" $S/rofi.args && grep -q "^Simple OS 1.1, firefox-esr, libc6" $S/rofi.args && ! grep -q "simpleos" $S/rofi.args'
hcase "$U" "new edition installed -> sign-in hint instead of 'up to date'" "" "UPDATES=1 NEWEDITION=1" "0" \
    'grep -q "Simple OS 1.1 is installed. Sign out and back in" $S/notify && ! grep -qs "up to date" $S/notify'
hcase "$U" "nothing to do -> its own notification" "" "UPDATES=1 PKEXEC_OUT=UPTODATE:_1" "0" 'grep -q "there was nothing to install" $S/notify'
# #265: nothing pending, but a source was not reached – no "up to date", the check was not complete
hcase "$U" "a source not reached -> 'up to date' anyway (#265)" "" "UPDATES=1 PKEXEC_OUT=STALE:_1|UPTODATE:_1" "0" \
      '! grep -q "up to date" $S/notify && grep -q "could not be checked right now" $S/notify'
hcase "$U" "updates installed, but a source not reached -> 'up to date' anyway (#265)" "" "UPDATES=1 PKEXEC_OUT=STALE:_1" "0" \
      '! grep -q "up to date" $S/notify && grep -q "are installed, but not every update source could be reached" $S/notify'
check "helper: --upgrade does not say that a source was not reached after it installed something (#265)" \
      "awk '/^    fi\$/ { next } /\"STALE: 1\"\$/ { s = NR } /^    .*step .*Done/ && s == NR - 1 { ok = 1 } END { exit !ok }' /usr/local/sbin/simpleos-system-setup"
check "helper: --upgrade says 'up to date' with a source not reached (#265)" \
      "awk '/STALE: 1/ { s = NR } /echo \"UPTODATE: 1\"/ && s && NR == s + 1 { ok = 1 } END { exit !ok }' /usr/local/sbin/simpleos-system-setup"
hcase "$U" "password cancelled" "" "UPDATES=1 PKEXEC_RC=126" "0" 'grep -q "No password entered" $S/notify'
hcase "$U" "installation fails" "" "UPDATES=1 PKEXEC_RC=1" "0" 'grep -q "could not be installed. Details: ~/.cache/simpleos-update.log" $S/notify'
hcase "$U" "installation fails: the apt error is in the notification" "" \
    "UPDATES=1 PKEXEC_RC=1 PKEXEC_OUT=E:_Sub-process_/usr/bin/dpkg_returned_an_error_code_(1)" "0" \
    'grep -q "could not be installed: Sub-process /usr/bin/dpkg returned an error code (1). Details" $S/notify'
touch "$wt/reboot-required"
hcase "$U" "installation fails, restart pending -> hint" "" \
    "UPDATES=1 PKEXEC_RC=1 SIMPLEOS_REBOOT_FLAG=$wt/reboot-required" "0" 'grep -q "Restart your computer first, then try again" $S/notify'
rm -f "$wt/reboot-required"
# #120: apt writes its errors to stderr – that no longer goes into the progress window, but still into the notification
hcase "$U" "installation fails: the apt error on stderr is in the notification" "" \
    "UPDATES=1 PKEXEC_RC=1 PKEXEC_ERR=E:_Sub-process_/usr/bin/dpkg_returned_an_error_code_(1)" "0" \
    'grep -q "could not be installed: Sub-process /usr/bin/dpkg returned an error code (1). Details" $S/notify'
check "simpleos-update: apt/dpkg's stderr goes into the progress window (#120)" \
      "grep -qF 'upgrade() { pkexec \"\$HELPER\" --upgrade 2>\"\$err\"; }' $U && grep -qF 'sos_progress_run \"\" ' $U &&
       grep -qF 'log=\$(printf '\''%s\\n'\'' \"\$SOS_OUT\"; cat \"\$err\"' $U"
hcase "$U" "installation fails: error line with <, & escaped" "" \
    "UPDATES=1 PKEXEC_RC=1 PKEXEC_OUT=E:_a<b&c" "0" 'grep -q "could not be installed: a&lt;b&amp;c" $S/notify'
# a mktemp that works MKTEMP_OK times (the update window's two) and then fails – only the install's own one fails
printf '#!/bin/sh\nn=$(($(cat "$WT/mk" 2>/dev/null || echo 0) + 1)); echo $n > "$WT/mk"\n[ $n -le ${MKTEMP_OK:-0} ] || exit 1\nexec /usr/bin/mktemp "$@"\n' > "$wt/mock/mktemp"
chmod 0755 "$wt/mock/mktemp"
hcase "$U" "no temp file: installs anyway and loses apt's error lines (#262)" "" "UPDATES=1 MKTEMP_OK=2" "0" \
    'grep -q "temporary folder is full" $S/notify && ! grep -q -- "--upgrade" $S/pkexec && [ "$(cat $S/mk)" = 3 ]'
rm -f "$wt/mock/mktemp"
hcase "$U" "installation fails: another installation running" "" \
    "UPDATES=1 PKEXEC_RC=1 PKEXEC_OUT=E:_Could_not_get_lock_/var/lib/dpkg/lock-frontend" "0" 'grep -q "another installation was still running" $S/notify'
hcase "$U" "installation fails: no network -> internet notification" "" "UPDATES=1 PKEXEC_RC=1 PKEXEC_OUT=E:_Failed_to_fetch_http://deb.debian.org/x" "0" \
    'grep -q "could not be installed: no internet connection" $S/notify'
hcase "$U" "installation fails: disk full -> space notification instead of internet" "" "UPDATES=1 PKEXEC_RC=1 PKEXEC_OUT=No_space_left_on_device" "0" \
    'grep -q "not enough free disk space" $S/notify && ! grep -qi "internet" $S/notify'
hcase "$U" "pkexec missing" "pkexec" "UPDATES=1" "0" 'grep -q "cannot be installed" $S/notify'
hcase "$U" "apt missing" "apt-get" "" "" 'grep -q "apt missing" $S/notify'
hcase "$U" "rofi missing" "rofi" "UPDATES=1" "" 'grep -q "could not open" $S/notify && ! grep -q -- "--upgrade" $S/pkexec'
# Firmware (fwupd): FIRMWARE=1 -> BIOS and dbx update in the JSON output (device name before "Releases", after it
# release names that must not count as devices); otherwise an empty list with exit 2 like fwupdmgr without updates
cat > "$wt/mock/fwupdmgr" <<'MOCK'
#!/bin/sh
echo "fwupdmgr $*" >> "$WT/fwupd"
[ "$FIRMWARE" = 1 ] || { printf '{\n  "Devices" : [ ]\n}\n'; exit 2; }
printf '{\n  "Devices" : [\n    {\n      "Name" : "System Firmware",\n      "Releases" : [\n        {\n          "Name" : "ThinkBook System Update"\n        }\n      ]\n    },\n'
printf '    {\n      "Name" : "UEFI dbx",\n      "Releases" : [\n        {\n          "Name" : "dbx Update"\n        }\n      ]\n    }\n  ]\n}\n'
MOCK
chmod 0755 "$wt/mock/fwupdmgr"
hcase "$U --check" "only firmware updates -> notification" "" "UPDATES=0 FIRMWARE=1" "" \
    'grep -q "2 updates are ready to install" $S/notify && grep -q -- "--no-authenticate" $S/fwupd && ! grep -q "^fwupdmgr update" $S/fwupd'
hcase "$U" "window: firmware first, release names not as devices" "" "UPDATES=1 FIRMWARE=1" "-" \
    'grep -q "<b>3 updates available</b>" $S/rofi.args && grep -q "^System Firmware (firmware), UEFI dbx (firmware), firefox-esr" $S/rofi.args &&
     ! grep -q "ThinkBook System Update" $S/rofi.args'
hcase "$U" "firmware needs the charger -> hint instead of 'up to date'" "" "UPDATES=0 FIRMWARE=1 PKEXEC_OUT=FIRMWARE:_needs-power" "0" \
    'grep -q "plug in the charger" $S/notify && ! grep -qs "up to date" $S/notify'
hcase "$U" "firmware update fails -> its own notification" "" "UPDATES=0 FIRMWARE=1 PKEXEC_OUT=FIRMWARE:_failed" "0" \
    'grep -q "firmware update could not be installed" $S/notify && ! grep -qs "up to date" $S/notify'
hcase "$U" "fwupdmgr missing -> packages only" "fwupdmgr" "UPDATES=1" "-" 'grep -q "<b>1 update available</b>" $S/rofi.args'
# BIOS update installed, still pending after the restart -> report it honestly once, marker gone
mkdir -p "$wt/home/.cache/simpleos"
echo "System Firmware" > "$wt/home/.cache/simpleos/firmware-installed"
hcase "$U --check" "BIOS update not applied during the restart -> notification" "" "UPDATES=0 FIRMWARE=1 SIMPLEOS_REBOOT_FLAG=$wt/none" "" \
    'grep -q "System Firmware) was not applied during the restart" $S/notify && [ ! -e '"$wt"'/home/.cache/simpleos/firmware-installed ]'
echo "System Firmware" > "$wt/home/.cache/simpleos/firmware-installed"
hcase "$U --check" "BIOS update applied -> no error notification" "" "UPDATES=0 FIRMWARE=0 SIMPLEOS_REBOOT_FLAG=$wt/none" "" \
    '! grep -qs "was not applied" $S/notify && [ ! -e '"$wt"'/home/.cache/simpleos/firmware-installed ]'
hcase "$U" "firmware installed -> marker for the check after the restart" "" \
    "UPDATES=0 FIRMWARE=1 PKEXEC_OUT=FIRMWARE:_installed SIMPLEOS_REBOOT_FLAG=$wt/none" "0" \
    'grep -qx "System Firmware" '"$wt"'/home/.cache/simpleos/firmware-installed'
rm -f "$wt/home/.cache/simpleos/firmware-installed"
# Apps from the Software Store (Flatpak): count like packages – before, updates of only e.g. the Mullvad Browser were
# never offered. APPS = names with an update (comma-separated, _ = space)
cat > "$wt/mock/flatpak" <<'MOCK'
#!/bin/sh
case "$*" in
    "remotes --system") echo flathub ;;
    "remote-ls --updates --system --columns=name") [ -n "$APPS" ] && printf '%s\n' "$APPS" | tr ',_' '\n ' ;;
esac
exit 0
MOCK
chmod 0755 "$wt/mock/flatpak"
hcase "$U --check" "only app updates -> notification" "" "UPDATES=0 APPS=Mullvad_Browser" "" \
    'grep -q "1 update is ready to install" $S/notify'
hcase "$U" "window: apps after the packages, by name" "" "UPDATES=1 APPS=Mullvad_Browser,Mesa,Mesa" "-" \
    'grep -q "<b>3 updates available</b>" $S/rofi.args && grep -q "^firefox-esr, Mesa (app), Mullvad Browser (app)" $S/rofi.args'
hcase "$U" "only app updates -> Install now runs the helper" "" "UPDATES=0 APPS=Mullvad_Browser" "0" \
    'grep -qx "/usr/local/sbin/simpleos-system-setup --upgrade" $S/pkexec'
# --watch (autostart): checks after sign-in and then again (every 12 hours); only one per session. sleep is a dummy here.
hcase "$U --watch" "watch: first check after sign-in" "" "UPDATES=2 SIMPLEOS_UPDATE_FIRST=0 SIMPLEOS_UPDATE_ROUNDS=1" "" \
    'grep -q "2 updates are ready to install" $S/notify'
hcase "$U --watch" "watch: does not check again later" "" "UPDATES=1 SIMPLEOS_UPDATE_FIRST=0 SIMPLEOS_UPDATE_EVERY=0 SIMPLEOS_UPDATE_ROUNDS=2" "" \
    '[ "$(grep -c "1 update is ready to install" $S/notify)" -eq 2 ]'
# #215: it sleeps up to 5 minutes between looks at the clock, but never past the due check (here: 2 s)
printf '#!/bin/sh\necho "$1" >> "$WT/sleeps"\nexec /bin/sleep "$1"\n' > "$wt/mock/sleep"; chmod 0755 "$wt/mock/sleep"
hcase "$U --watch" "watch: sleeps past the first check, or wakes every minute (#215)" "" "UPDATES=2 SIMPLEOS_UPDATE_FIRST=2 SIMPLEOS_UPDATE_ROUNDS=1" "" \
    '[ "$(cat $S/sleeps)" = 2 ] && grep -q "2 updates are ready to install" $S/notify'
rm -f "$wt/mock/sleep"
check "update watch: looks at the clock more often than every 5 minutes (#215)" "grep -q 'nap=\${SIMPLEOS_UPDATE_NAP:-300}' $U"
echo $$ > "$wt/home/.cache/simpleos-update-watch.pid"
hcase "$U --watch" "watch: a second one runs next to the first" "" "UPDATES=1 SIMPLEOS_UPDATE_FIRST=0 SIMPLEOS_UPDATE_ROUNDS=1" "" '[ ! -s $S/notify ]'
rm -f "$wt/home/.cache/simpleos-update-watch.pid" "$wt/mock/flatpak"
hcase "$USB device_mounted /media/simple/STICK STICK Kingston" "stick plugged in, Open clicked" "" "NOTIFY_ACTION=yes USER=simple" "" \
    'grep -q "“STICK” is ready" $S/notify && grep -q "yes=Open" $S/notify && grep -qx "thunar /media/simple/STICK" $S/opened'
hcase "$USB device_mounted /media/simple/AB A&B<i> Kingston" "a name with & and < in the title (dunst escapes titles itself)" "" "USER=simple" "" \
    'grep -qF "“A&B<i>” is ready" $S/notify'
hcase "$USB device_unmounted None A&B<i> Kingston" "a name with & and < is not shown as plain text (#246)" "" "USER=simple" "" \
    'grep -q "“A&amp;B&lt;i&gt;” can now be removed safely" $S/notify'
hcase "$USB device_mounted /media/simple/STICK STICK Kingston" "click on the notification itself" "" "NOTIFY_ACTION=default USER=simple" "" \
    'grep -qx "thunar /media/simple/STICK" $S/opened'
hcase "$USB device_mounted /media/simple/STICK STICK Kingston" "notification dismissed" "" "USER=simple" "" '[ ! -e $S/opened ]'
hcase "$USB device_mounted /media/simple/X None None" "without a name" "" "USER=simple" "" 'grep -q "“USB drive” is ready" $S/notify'
hcase "$USB device_mounted /media/simple/STICK STICK Kingston" "without thunar -> xdg-open" "thunar" "NOTIFY_ACTION=yes USER=simple" "" \
    'grep -qx "xdg-open /media/simple/STICK" $S/opened'
hcase "$USB device_mounted /media/simple/STICK STICK Kingston" "without a file manager -> notification" "thunar xdg-open" "NOTIFY_ACTION=yes USER=simple" "" \
    'grep -q "Your files are in /media/simple/STICK" $S/notify'
hcase "$USB device_unmounted None STICK Kingston" "safely remove" "" "" "" 'grep -q "“STICK” can now be removed safely" $S/notify'
# #159: "is ready" vanished after 8 s (a late click did nothing) – it stays now, and "can be removed safely" replaces it
hcase "$USB device_mounted /media/simple/URLAUB URLAUB Kingston" "ready notification expires / no stack tag (#159)" "" "USER=simple" "" \
    'grep -q -- "-t 0 -h string:x-dunst-stack-tag:simpleos-usb-URLAUB .*“URLAUB” is ready" $S/notify'
hcase "$USB device_unmounted None URLAUB Kingston" "removed notification does not replace the ready one (#159)" "" "" "" \
    'grep -q -- "-h string:x-dunst-stack-tag:simpleos-usb-URLAUB .*“URLAUB” can now be removed safely" $S/notify'
# #234: a label that starts with "-" went to grep as an option (-V: version text instead of the list of drives)
rm -f "$wt/home/.cache/simpleos-usb-notify.mounted"
hcase "$USB device_mounted /media/simple/-V -V Kingston" "label starting with '-': list of announced drives wrong (#234)" "" "USER=simple" "" \
    'grep -q "“-V” is ready" $S/notify && grep -qx -e "-V" $wt/home/.cache/simpleos-usb-notify.mounted && ! grep -qi "grep\|GNU" $wt/home/.cache/simpleos-usb-notify.mounted'
hcase "$USB device_unmounted None -V Kingston" "label starting with '-': not removed from the list on unmount (#234)" "" "" "" \
    'grep -q "“-V” can now be removed safely" $S/notify && ! grep -q . $wt/home/.cache/simpleos-usb-notify.mounted'
# The password window: an update's progress window stays in front of all others and covered it ("Sleep anyway", Users …)
check "Openbox: the password window (lxpolkit) is not in front of an update's progress window" \
      "python3 -c 'import sys, xml.etree.ElementTree as E; n = \"{http://openbox.org/3.4/rc}\"
r = [a.findtext(n + \"layer\") for a in E.parse(sys.argv[1]).iter(n + \"application\") if a.get(\"class\") == \"Lxpolkit\"]; sys.exit(r != [\"above\"])' /etc/skel/.config/openbox/rc.xml"
# Pulled out without "Safely remove": "is ready" stayed, with buttons for a drive that is gone. udiskie sends two events:
# the volume (label, no drive name), then the whole drive (only its name – that is all a drive without a label has)
hcase "$USB device_mounted /media/simple/WEG WEG Kingston" "pulled stick: first plugged in" "" "USER=simple" "" 'grep -q "“WEG” is ready" $S/notify'
hcase "$USB device_removed /media/simple/WEG WEG None" "pulled stick: the ready notification stays" "" "" "" \
    'grep -q -- "-h string:x-dunst-stack-tag:simpleos-usb-WEG .*“WEG” was unplugged" $S/notify && ! grep -qx WEG $wt/home/.cache/simpleos-usb-notify.mounted'
hcase "$USB device_mounted /media/simple/1A2B None Kingston" "pulled stick without a label: first plugged in" "" "USER=simple" "" 'grep -q "“Kingston” is ready" $S/notify'
hcase "$USB device_removed /media/simple/1A2B None None" "pulled stick without a label: named wrong by the first event" "" "" "" '[ ! -s $S/notify ]'
hcase "$USB device_removed None None Kingston" "pulled stick without a label: the ready notification stays" "" "" "" 'grep -q "“Kingston” was unplugged" $S/notify'
hcase "$USB device_mounted /media/simple/GUT GUT Kingston" "safely removed stick: first plugged in" "" "USER=simple" "" 'grep -q "“GUT” is ready" $S/notify'
hcase "$USB device_unmounted None GUT Kingston" "safely removed stick: said so" "" "" "" 'grep -q "“GUT” can now be removed safely" $S/notify'
hcase "$USB device_removed None GUT None" "safely removed stick: told off when it is unplugged" "" "" "" '[ ! -s $S/notify ]'
hcase "$USB job_failed None STICK Kingston" "error" "" "" "" 'grep -q "could not be opened" $S/notify'
hcase "$USB device_added None STICK Kingston" "other events silent" "" "" "" '[ ! -s $S/notify ]'
# The installer's own mounts (Calamares: /tmp/calamares-root-…) are no USB drive – no "ready"/"Safely remove" during the
# installation, and its unmounting no "can be removed safely"
hcase "$USB device_mounted /tmp/calamares-root-x1/boot/efi SYSTEM None" "installer mount announced as a drive" "" "NOTIFY_ACTION=eject USER=simple" "" \
    '[ ! -s $S/notify ] && [ ! -s $S/umount ]'
hcase "$USB device_unmounted None SYSTEM None" "unmounting of a drive never announced" "" "" "" '[ ! -s $S/notify ]'
hcase "$USB" "without arguments" "" "" "" '[ ! -s $S/notify ]'
hcase "$USB device_mounted /media/simple/STICK STICK Kingston" "notify-send missing" "notify-send" "USER=simple" "" '[ ! -e $S/opened ]'
# #100: fwupd (root) mounts the EFI partition of a second internal disk at /media/root/… – no "ready" with "Safely remove"
# (powers off the internal disk); likewise a partition of an internal disk the user opened (HOTPLUG 0)
hcase "$USB device_mounted /media/root/A391-8FED None None" "root's mount (fwupd) announced as a drive" "" "USER=simple NOTIFY_ACTION=eject" "" \
    '[ ! -s $S/notify ] && [ ! -s $S/umount ]'
hcase "$USB device_mounted /media/other/STICK STICK Kingston" "another user's mount announced" "" "USER=simple" "" '[ ! -s $S/notify ]'
hcase "$USB device_mounted /run/media/simple/STICK STICK Kingston" "stick below /run/media/<user>" "" "USER=simple" "" \
    'grep -q "“STICK” is ready" $S/notify'
printf '#!/bin/sh
case "$*" in *" /media/simple/Data") echo /dev/sda5 ;; *" /media/simple/STICK") echo /dev/sdb1 ;; esac
' > "$wt/mock/findmnt"
printf '#!/bin/sh
for a; do dev=$a; done
case "$dev" in /dev/sdb*) echo "      1" ;; *) echo "      0" ;; esac
' > "$wt/mock/lsblk"
chmod 0755 "$wt/mock/findmnt" "$wt/mock/lsblk"
hcase "$USB device_mounted /media/simple/Data Data None" "partition of an internal disk announced as a drive" "" "USER=simple NOTIFY_ACTION=eject" "" \
    '[ ! -s $S/notify ] && [ ! -s $S/umount ]'
hcase "$USB device_mounted /media/simple/STICK STICK Kingston" "USB stick (HOTPLUG 1)" "" "USER=simple NOTIFY_ACTION=yes" "" \
    'grep -q "“STICK” is ready" $S/notify && grep -qx "thunar /media/simple/STICK" $S/opened'
# #274: udiskie 2.4.2 calls the notify command of a failed mount with two values more than it takes – a traceback
# instead of "could not be opened". Our launcher (before /usr/bin in PATH) passes a failed mount or unlock on
check "udiskie: a stick that cannot be opened shows no notification (job_failed, #274)" \
      "[ \"\$(command -v udiskie)\" = /usr/local/bin/udiskie ] && cd / && python3 -c \"$PYLOAD
import udiskie.prompt as p, types
u = load('u', '/usr/local/bin/udiskie')
ran = []
async def fake(argv, capture): ran.append(argv)
p.exec_subprocess = fake
p.DeviceCommand.__call__ = u.call
def event(name, dev, *failure):
    try: p.DeviceCommand('notify {event} {id_label}', event=name)(types.SimpleNamespace(id_label='STICK', device_presentation=dev), *failure).send(None)
    except StopIteration: pass
event('device_mounted', '/dev/sdb1'); event('job_failed', '/dev/sdb1', 'mount', 'wrong fs type'); event('job_failed', '/dev/sdb1', 'unmount', 'busy')
event('job_failed', '/dev/fd0', 'mount', 'no medium'); event('job_failed', '/dev/sdb1', 'unlock', 'wrong passphrase'); event('device_mounted', '/dev/sdb1')
assert ran == [['notify', 'device_mounted', 'STICK'], ['notify', 'job_failed', 'STICK'], ['notify', 'unlock_failed', 'STICK'], ['notify', 'device_mounted', 'STICK']], ran\""
hcase "$USB unlock_failed None None Kingston" "wrong password of an encrypted stick: not called damaged" "" "USER=simple" "" \
    'grep -q "“Kingston” could not be unlocked" $S/notify && ! grep -q "damaged" $S/notify'
hcase "$USB job_failed None STICK Kingston" "a stick that cannot be opened" "" "USER=simple" "" \
    'grep -q "“STICK” could not be opened" $S/notify'
rm -f "$wt/mock/findmnt" "$wt/mock/lsblk"

# Rofi errors and missing tools: never end silently. Grab error -> new attempt, rofi missing/does not start
# -> notification (network info: the info itself as a notification). rofi-retry for the set -e scripts.
clip_mocks
N=/usr/local/bin/simpleos-netinfo
hcase "$N" "rofi missing -> info as a notification" "rofi" "NET=eth DISPLAY=:0" "" 'grep -q "LAN IP  *10.0.2.15" $S/notify'
hcase "$N" "rofi does not start -> info as a notification" "" "NET=eth DISPLAY=:0 ROFI=broken" "" 'grep -q "LAN IP  *10.0.2.15" $S/notify'
mv "$wt/mock/nmcli" "$wt/nmcli-plain"
printf '#!/bin/sh\ncase "$*" in *GENERAL.CONNECTION*) echo "AT&T <1>" ;; *) exec "%s" "$@" ;; esac\n' "$wt/nmcli-plain" > "$wt/mock/nmcli"
chmod 0755 "$wt/mock/nmcli"
hcase "$N" "a connection name with & or < in the notification (Pango markup, #274)" "rofi" "NET=eth DISPLAY=:0" "" \
    'grep -q "AT&amp;T &lt;1&gt;" $S/notify && ! grep -q "AT&T" $S/notify'
mv "$wt/nmcli-plain" "$wt/mock/nmcli"
hcase /usr/local/bin/simpleos-taskbar-select "the heading 'Network & clock' in Rofi's message (Pango markup, #274)" "" "DISPLAY=" "3 - -" \
    'grep -q "<b>Network &amp; clock (select to switch on/off)</b>" $S/rofi.args'
de_mock
hcase "/usr/local/bin/simpleos-theme --pick" "the current look translated (#274)" "" "$DE" "-" \
    'grep -q "de:Current: de:Dark mode · de:Accent: peach" $S/rofi.args'
rm -f "$wt/mock/gettext"
hcase "$N" "rofi grab error -> new attempt" "" "NET=eth DISPLAY=:0 ROFI=grab" "-" \
    'grep -q "^LAN IP  *10.0.2.15" $S/rofi.0 && grep -q "^Public IP  *not reachable" $S/rofi.0 && [ ! -s $S/notify ]'
hcase "$N" "'Wi-Fi & network settings' -> the Wi-Fi menu" "" "NET=wifi DISPLAY=:0 ROFI_AT=information</b>:last" "-" \
    '[ "$(tail -n 1 $S/rofi.0)" = "Wi-Fi & network settings" ] && grep -q "Home" $S/rofi.1 && grep -q "Office" $S/rofi.1'
for cmd in "/usr/local/bin/simpleos-theme --pick" /usr/local/bin/simpleos-taskbar-select /usr/local/bin/simpleos-browser-select; do
    hcase "$cmd" "rofi missing -> notification" "rofi" "" "" 'grep -q "could not open" $S/notify'
    hcase "$cmd" "rofi does not start -> notification" "" "ROFI=broken" "" 'grep -q "could not open" $S/notify'
    hcase "$cmd" "rofi grab error -> new attempt" "" "ROFI=grab" "-" '[ -s $S/rofi.0 ] && [ ! -s $S/notify ]'
done
SHOT=/usr/local/bin/simpleos-screenshot
# Print: whole screen to ~/Pictures/Screenshots + clipboard (PNG) + "Screenshot saved & copied"
hcase "$SHOT" "Print: saved + copied" "" "" "" \
    'grep -q "^maim --hidecursor $wt/home/Pictures/Screenshots/Screenshot_[0-9-]*_[0-9-]*.png\$" $S/maim &&
     ls $wt/home/Pictures/Screenshots/Screenshot_*.png >/dev/null 2>&1 &&
     grep -q "^xclip -selection clipboard -t image/png -i $wt/home/Pictures/Screenshots/Screenshot_" $S/xclip &&
     grep -q "Screenshot saved & copied" $S/notify'
hcase "$SHOT --area" "Shift+Print: area" "" "" "" \
    'grep -q "^maim --select --hidecursor $wt/home/Pictures/Screenshots/" $S/maim && grep -q "Screenshot saved & copied" $S/notify'
hcase "$SHOT --area" "Shift+Print: selection cancelled -> silent" "" \
    "MAIM_RC=1 MAIM_ERR=Selection_was_cancelled_by_keystroke" "" '[ ! -s $S/notify ] && [ ! -s $S/xclip ]'
hcase "$SHOT" "xclip missing -> saved, not copied" "xclip" "" "" \
    'grep -q "Screenshot saved" $S/notify && ! grep -qs "copied" $S/notify'
hcase "$SHOT" "maim fails -> notification" "" "MAIM_RC=1" "" 'grep -q "could not be saved" $S/notify && [ ! -s $S/xclip ]'
hcase "$SHOT" "maim missing -> notification" "maim" "" "" 'grep -q "maim is missing" $S/notify'
rm -rf "${wt:?}/home/Pictures"
hcase /usr/local/bin/simpleos-software "flatpak missing -> notification" "" "" "" 'grep -q "Flatpak is missing" $S/notify'


# #194: LibreOffice 25.2 picks the icons that fit the look by itself (through the desktop portal) and changes them while it
# runs. 1.2.4 had a starter for LibreOffice 7.4 that wrote the icon set into the account's settings: a written set stays
# as it is when the look changes, dark icons on dark. The starter is gone, migration 210 takes out what it wrote
check "LibreOffice: a starter of our own fixes the icon set, a change of the look leaves dark icons on dark (#194)" \
      "[ ! -e /usr/local/bin/libreoffice ]"
MIG21=/usr/share/simpleos/edition/migrations/user/210-libreoffice-icons
lo=$(mktemp -d)
loreg=$lo/.config/libreoffice/4/user/registrymodifications.xcu lostate=$lo/.local/state/simpleos/libreoffice-icons
loacc() {  # the account's icon set, the one the starter wrote last
    mkdir -p "${loreg%/*}" "${lostate%/*}"; echo "$2" > "$lostate"
    printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>' \
        '<oor:items xmlns:oor="http://openoffice.org/2001/registry" xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">' \
        '<item oor:path="/x"><prop oor:name="Keep" oor:op="fuse"><value>1</value></prop></item>' \
        "<item oor:path=\"/org.openoffice.Office.Common/Misc\"><prop oor:name=\"SymbolStyle\" oor:op=\"fuse\"><value>$1</value></prop></item>" \
        '</oor:items>' > "$loreg"; chmod 600 "$loreg"
}
lomig() { $ENV -i HOME="$lo" PATH=/usr/bin:/bin sh $MIG21; }
check "migration 210-libreoffice-icons: the icon set of the 1.x starter stays, or other settings are lost (#194)" \
      "[ -x $MIG21 ] && loacc colibre_dark colibre_dark && lomig && ! grep -q SymbolStyle $loreg && grep -q Keep $loreg && [ ! -e $lostate ] &&
       python3 -c \"import sys, xml.dom.minidom as m; m.parse(sys.argv[1])\" $loreg && [ \"\$(stat -c %a $loreg)\" = 600 ]"
check "migration 210-libreoffice-icons: takes out an icon set the person chose (#194)" \
      "loacc breeze colibre_dark && lomig && grep -q '<value>breeze</value>' $loreg && [ ! -e $lostate ]"
check "migration 210-libreoffice-icons: fails or makes files in an account without LibreOffice (#194)" \
      "rm -rf $lo/.config $lo/.local && lomig && [ -z \"\$(ls -A $lo)\" ]"
rm -rf "${lo:?}"
