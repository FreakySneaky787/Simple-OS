new_sandbox; helper_mocks   # this part's own $wt and dummies (01-sandbox.sh, #222)
# ---- Software Store / PackageKit / Flatpak: installations failed in the live session "despite internet" –
#      cause: RAM overlay full (Bazaar + GNOME runtime ~2.3 GB, Flatpak keeps 500 MB in reserve), the message wrongly
#      talked about the internet. Checks: services/permissions/sources, live tuning, honest messages.
for pkg in packagekit gnome-software gnome-software-plugin-flatpak flatpak appstream rtkit; do
    check "package $pkg not installed" "dpkg-query -W -f='\${Status}' $pkg 2>/dev/null | grep -q 'install ok installed'"
done
check "PackageKit: D-Bus activation missing (service starts on demand)" \
      "grep -qs 'SystemdService=packagekit.service' /usr/share/dbus-1/system-services/org.freedesktop.PackageKit.service"
check "Polkit: Flatpak rule for the sudo group missing (installation without a password)" \
      "grep -qs 'org.freedesktop.Flatpak.app-install' /usr/share/polkit-1/rules.d/org.freedesktop.Flatpak.rules && grep -qs 'isInGroup(\"sudo\")' /usr/share/polkit-1/rules.d/org.freedesktop.Flatpak.rules"
check "APT: configuration/pinning broken (PackageKit would abort silently)" \
      "! apt-cache policy 2>&1 >/dev/null | grep -qE '^(E|W):' && apt-config dump >/dev/null 2>&1"
check "AppStream: appstreamcli missing" "command -v appstreamcli >/dev/null"
# Live tuning: overlay 85 % of RAM, Flatpak reserve 100 MB (live only; existing value replaced, not duplicated)
# #124: report for the automatic boot test (tools/qemu-test.sh) – only live + QEMU/KVM, never on real hardware or an
# installed system; it waits for the desktop and lists failed units on the serial port
BTR=/usr/local/lib/simpleos/boot-test-report BTS=/etc/systemd/system/simpleos-boot-test.service
check "Boot test: report script or service missing / not enabled" \
      "[ -x $BTR ] && sh -n $BTR && [ -L /etc/systemd/system/graphical.target.wants/simpleos-boot-test.service ] &&
       grep -qx 'ConditionKernelCommandLine=boot=live' $BTS && grep -qx 'ConditionVirtualization=|qemu' $BTS &&
       grep -qx 'ConditionVirtualization=|kvm' $BTS && grep -qx 'Type=simple' $BTS"
bt_out=$(mktemp)
check "Boot test: no desktop not reported as a timeout" \
      "env SIMPLEOS_BOOT_TEST_TTY=$bt_out SIMPLEOS_BOOT_TEST_WAIT=0 $BTR && grep -q '^SIMPLEOS-BOOT-TEST: timeout openbox tint2 pcmanfm' $bt_out"
# #229: a list of failed units that could not be read is no pass (failed=0 came out before)
bt_bin=$(mktemp -d)
printf '#!/bin/sh\nexit 0\n' > "$bt_bin/pgrep"
printf '#!/bin/sh\ncase "$*" in *is-system-running*) echo running ;; *list-units*) exit 1 ;; esac\n' > "$bt_bin/systemctl"
chmod 0755 "$bt_bin/pgrep" "$bt_bin/systemctl"; : > "$bt_out"
check "Boot test: a failed 'systemctl list-units' reported as failed=0 (#229)" \
      "env PATH=$bt_bin:\$PATH SIMPLEOS_BOOT_TEST_TTY=$bt_out SIMPLEOS_BOOT_TEST_SETTLE=0 SIMPLEOS_BOOT_TEST_USERCTL=true $BTR && grep -q '^SIMPLEOS-BOOT-TEST: state running' $bt_out &&
       grep -q '^SIMPLEOS-BOOT-TEST: done failed=1' $bt_out"
# #273: a session in which everything holds passes; a failed unit of the live user's session and a taskbar that
# crashes and is started again (another process id) do not
printf '#!/bin/sh\ncase "$*" in *is-system-running*) echo running ;; esac\n' > "$bt_bin/systemctl"
printf '#!/bin/sh\n[ -n "$USERFAIL" ] && echo "$USERFAIL loaded failed failed A test"\nexit 0\n' > "$bt_bin/userctl"
printf '#!/bin/sh\nfor p do :; done\n[ "$p" = "$CRASH" ] && echo x >> %s/n\necho "10$(cat %s/n 2>/dev/null | wc -l)"\n' "$bt_bin" "$bt_bin" > "$bt_bin/pgrep"
chmod 0755 "$bt_bin/userctl"
btrun() { : > "$bt_out"; rm -f "$bt_bin/n"; env PATH="$bt_bin:$PATH" SIMPLEOS_BOOT_TEST_TTY="$bt_out" SIMPLEOS_BOOT_TEST_SETTLE=0 SIMPLEOS_BOOT_TEST_USERCTL="$bt_bin/userctl" "$@" $BTR; }
check "Boot test: a good session is not failed=0" "btrun && grep -q '^SIMPLEOS-BOOT-TEST: done failed=0' $bt_out"
check "Boot test: a failed unit of the user's session passes (#273)" \
      "btrun USERFAIL=foo.service && grep -q '^SIMPLEOS-BOOT-TEST: failed user:foo.service' $bt_out && grep -q 'done failed=1' $bt_out"
check "Boot test: a taskbar that crashes and starts again passes (#273)" \
      "btrun CRASH=tint2 && grep -q '^SIMPLEOS-BOOT-TEST: failed tint2 restarted' $bt_out"
rm -rf "$bt_bin"
rm -f "$bt_out"; bt_out=/nonexistent/tty
check "Boot test: fails without a serial port" "env SIMPLEOS_BOOT_TEST_TTY=$bt_out $BTR"
LT=/usr/local/sbin/simpleos-live-tune
check "simpleos-live-tune: missing/syntax error or service not active (only boot=live)" \
      "[ -x $LT ] && sh -n $LT && grep -qx 'ConditionKernelCommandLine=boot=live' /etc/systemd/system/simpleos-live-tune.service &&
       [ -L /etc/systemd/system/multi-user.target.wants/simpleos-live-tune.service ]"
lt=$(mktemp -d)
printf '[core]\nrepo_version=1\nmin-free-space-size=500MB\n\n[remote "flathub"]\nurl=https://dl.flathub.org/repo/\n' > "$lt/config"
check "simpleos-live-tune: live overlay/Flatpak reserve not adjusted" \
      "out=\$(SIMPLEOS_LIVE=1 SIMPLEOS_TUNE_OVERLAY=/x SIMPLEOS_TUNE_FLATPAK=$lt/config SIMPLEOS_TUNE_DRYRUN=1 $LT) &&
       printf '%s\n' \"\$out\" | grep -qx 'mount -o remount,size=85% /x' && [ \$(grep -c '^min-free-space' $lt/config) -eq 1 ] &&
       grep -qx 'min-free-space-size=100MB' $lt/config && grep -q '^url=https://dl.flathub.org/repo/' $lt/config"
cp "$lt/config" "$lt/before"; printf 'min-free-space-size=500MB\n' >> "$lt/before"; cp "$lt/before" "$lt/config"
check "simpleos-live-tune: changes an INSTALLED system" \
      "SIMPLEOS_LIVE=0 SIMPLEOS_TUNE_OVERLAY=/x SIMPLEOS_TUNE_FLATPAK=$lt/config SIMPLEOS_TUNE_DRYRUN=1 $LT | grep -q 'not a live system' && cmp -s $lt/before $lt/config"
# Installer sfdisk wrapper (Install alongside in an extended partition, older BIOS/MBR PCs): only in the live overlay
SFW=/usr/local/lib/simpleos/sfdisk-installer
check "sfdisk: the image's /usr/sbin/sfdisk is not Debian's program (the wrapper belongs into the live overlay only)" \
      "[ -x $SFW ] && sh -n $SFW && [ ! -e /usr/sbin/sfdisk.simpleos-real ] && ! grep -q 'simpleos' /usr/sbin/sfdisk && /usr/sbin/sfdisk --version >/dev/null"
mkdir -p "$lt/sbin"; printf '#!/bin/sh\necho real\n' > "$lt/sbin/sfdisk"; chmod 0755 "$lt/sbin/sfdisk"
check "simpleos-live-tune: sfdisk wrapper not put in front of sfdisk (live) or twice" \
      "SIMPLEOS_LIVE=1 SIMPLEOS_TUNE_OVERLAY=/x SIMPLEOS_TUNE_FLATPAK=$lt/none SIMPLEOS_TUNE_DRYRUN=1 SIMPLEOS_TUNE_SBIN=$lt/sbin $LT >/dev/null &&
       cmp -s $SFW $lt/sbin/sfdisk && [ \"\$($lt/sbin/sfdisk.simpleos-real)\" = real ] &&
       SIMPLEOS_LIVE=1 SIMPLEOS_TUNE_OVERLAY=/x SIMPLEOS_TUNE_FLATPAK=$lt/none SIMPLEOS_TUNE_DRYRUN=1 SIMPLEOS_TUNE_SBIN=$lt/sbin $LT >/dev/null &&
       [ \"\$($lt/sbin/sfdisk.simpleos-real)\" = real ]"
# Real sfdisk on a disk image: logical sda5 shrunk by Calamares (odd size), sda6 behind it; kpmcore asks for the new
# partition 2 sectors after sda5 – sfdisk refuses that (EBR + 1 MiB alignment), the wrapper moves the start
truncate -s 4G "$lt/disk"
printf 'label: dos\nunit: sectors\nstart=2048, size=2097152, type=7, bootable\nstart=2099200, type=5\nstart=2101248, size=1048577, type=83\nstart=6293504, type=82\n' |
    /usr/sbin/sfdisk -q "$lt/disk" >/dev/null 2>&1
sfw() { SIMPLEOS_SFDISK_REAL=/usr/sbin/sfdisk sh $SFW "$@" >/dev/null 2>&1; }
p7() { /usr/sbin/sfdisk -d "$lt/disk" 2>/dev/null | sed -n "s|^$lt/disk7 : start= *\([0-9]*\), size= *\([0-9]*\).*|\1 \2|p"; }
check "sfdisk wrapper: Install alongside in an extended partition fails (new logical partition not created)" \
      "printf 'start=3149826 size=3141630\nwrite\n' | sfw --force --append $lt/disk &&
       sh -c '[ \"\${1:-0}\" -gt 3149826 ] && [ \$((\$1 + \$2 - 1)) -eq 6291455 ]' p7 \$(p7)"
check "sfdisk wrapper: boot flag on the logical partition takes it away from the active primary partition" \
      "sfw --activate $lt/disk 7 && /usr/sbin/sfdisk -d $lt/disk | grep -q '^$lt/disk1 :.*bootable' && /usr/sbin/sfdisk -d $lt/disk | grep -q '^$lt/disk7 :.*bootable'"
check "sfdisk wrapper: no active primary partition -> the extended partition not marked active" \
      "/usr/sbin/sfdisk -q --activate $lt/disk - >/dev/null 2>&1 && sfw --activate $lt/disk 7 &&
       /usr/sbin/sfdisk -d $lt/disk | grep -q '^$lt/disk2 :.*bootable' && ! /usr/sbin/sfdisk -d $lt/disk | grep -q '^$lt/disk1 :.*bootable'"
check "sfdisk wrapper: changes a normal call (primary partition, --json)" \
      "sfw --activate $lt/disk 1 && [ \"\$(/usr/sbin/sfdisk -d $lt/disk | grep -c bootable)\" -eq 1 ] &&
       SIMPLEOS_SFDISK_REAL=/usr/sbin/sfdisk sh $SFW --json $lt/disk | grep -q '\"label\": \"dos\"'"
rm -rf "${lt:?}"
# simpleos-software with a Flatpak dummy: FP_INSTALLED=1 (already there), FP_RUNTIME=1 (GNOME runtime there),
# FP_MODE=ok|space|net|other (result of flatpak install)
for t in tee df setsid mv; do [ -e "$wt/sys/$t" ] || ln -s "$(command -v $t)" "$wt/sys/$t"; done
cat > "$wt/mock/flatpak" <<'MOCK'
#!/bin/sh
echo "flatpak $*" >> "$WT/flatpak"
case "$1" in
    info) [ "${FP_INSTALLED:-0}" = 1 ] || [ -e "$WT/fp-done" ] ;;
    remotes) echo flathub ;;
    list) [ "${FP_RUNTIME:-0}" = 1 ] && echo org.gnome.Platform; exit 0 ;;
    install)
        echo "Installing runtime/org.gnome.Platform/x86_64/50"
        case "${FP_MODE:-ok}" in
            ok)    printf 'Installing 1/1… 50%%\rInstallation complete.\n'; touch "$WT/fp-done"; exit 0 ;;
            space) echo "error: Writing content object: min-free-space-size 500MB would be exceeded, at least 14.8 MB requested"; exit 1 ;;
            net)   echo "error: Could not resolve hostname dl.flathub.org"; exit 1 ;;
            *)     echo "error: Something else went wrong"; exit 1 ;;
        esac ;;
    run) exit 0 ;;
esac
MOCK
chmod 0755 "$wt/mock/flatpak"
SWS=/usr/local/bin/simpleos-software
hcase "$SWS" "already installed -> starts right away" "" "FP_INSTALLED=1" "" \
    'grep -q "flatpak run io.github.kolunmi.Bazaar" $S/flatpak && ! grep -q "flatpak install" $S/flatpak && [ ! -s $S/notify ]'
hcase "$SWS" "live, not enough space -> honest message, no installation" "" "SIMPLEOS_LIVE=1 SIMPLEOS_FLATHUB_FREE_MB=1900 SIMPLEOS_FLATHUB_NET=1" "" \
    'grep -q "In Live mode, apps are kept in memory – only 1900 MB are free" $S/notify && ! grep -q "flatpak install" $S/flatpak && ! grep -qi "internet" $S/notify'
hcase "$SWS" "installed, not enough space -> disk message" "" "SIMPLEOS_LIVE=0 SIMPLEOS_FLATHUB_FREE_MB=500 SIMPLEOS_FLATHUB_NET=1" "" \
    'grep -q "Not enough free disk space for the Software Store: 500 MB free" $S/notify && ! grep -q "flatpak install" $S/flatpak'
hcase "$SWS" "runtime already there -> little space is enough" "" "SIMPLEOS_LIVE=1 FP_RUNTIME=1 SIMPLEOS_FLATHUB_FREE_MB=600 SIMPLEOS_FLATHUB_NET=1" "" \
    'grep -q "flatpak install --system -y flathub io.github.kolunmi.Bazaar" $S/flatpak'
hcase "$SWS" "Flathub not reachable -> internet message" "" "SIMPLEOS_LIVE=0 SIMPLEOS_FLATHUB_FREE_MB=9000 SIMPLEOS_FLATHUB_NET=0" "" \
    'grep -q "Flathub can.t be reached" $S/notify && ! grep -q "flatpak install" $S/flatpak'
hcase "$SWS" "installation ok -> Store starts, no error message" "" "SIMPLEOS_LIVE=0 SIMPLEOS_FLATHUB_FREE_MB=9000 SIMPLEOS_FLATHUB_NET=1 FP_MODE=ok" "" \
    'grep -q "flatpak install --system" $S/flatpak && ! grep -q -- "-u critical" $S/notify && grep -q "Installation complete." '"$wt"'/home/.cache/simpleos-software.log'
rm -f "$S/fp-done"
hcase "$SWS" "space runs out during the installation -> space message instead of internet" "" "SIMPLEOS_LIVE=1 SIMPLEOS_FLATHUB_FREE_MB=9000 SIMPLEOS_FLATHUB_NET=1 FP_MODE=space" "" \
    'grep -q "Not enough free space to install the Software Store" $S/notify && ! grep -qi "internet" $S/notify'
hcase "$SWS" "other error -> log hint" "" "SIMPLEOS_LIVE=0 SIMPLEOS_FLATHUB_FREE_MB=9000 SIMPLEOS_FLATHUB_NET=1 FP_MODE=other" "" \
    'grep -q "could not be installed. Details: ~/.cache/simpleos-software.log" $S/notify'
FI=/usr/local/lib/simpleos/flathub-install
check "flathub-install: Flatpak installation without progress (--noninteractive, or no PROGRESS lines)" \
      "! grep -E '^[^#]*flatpak install[^|]*--noninteractive' $FI && rm -f $wt/fp-done &&
       env -i HOME=$wt/home WT=$wt PATH=$wt/mock:$wt/sys $FI --run io.github.kolunmi.Bazaar --no-window 2>/dev/null | grep -q '^PROGRESS: '"
# standard output a file that is appended to (the Browser Selector's feed for its progress window): "tee /dev/fd/4"
# opened it again, emptied it and wrote from the start – over what the window had read (review 2026-12-18)
check "flathub-install: empties the file its output is appended to (progress feed of the Browser Selector)" \
      "rm -f $wt/fp-done && echo 'STEP: first' > $wt/feed &&
       { env -i HOME=$wt/home WT=$wt PATH=$wt/mock:$wt/sys $FI --run io.github.kolunmi.Bazaar --no-window >> $wt/feed 2>/dev/null; :; } &&
       [ \"\$(head -n 1 $wt/feed)\" = 'STEP: first' ] && grep -q '^PROGRESS: ' $wt/feed"
# flathub-install (#204): one size table, one check before installing, one reason line – for the Software Store,
# SOS Bridge, the Software Center and the Setup Wizard's helper (FP_RUNTIME=1: GNOME runtime there; FP_INSTALLED=1:
# "flatpak info" finds everything, also ONLYOFFICE's runtime)
fi_env="env -i HOME=$wt/home WT=$wt PATH=$wt/mock:$wt/sys"
check "flathub-install --need: the size table (less with the runtime there, 1200 MB for other apps)" \
      "rm -f $wt/fp-done; [ \"\$($fi_env $FI --need io.github.kolunmi.Bazaar)\" = 2600 ] && [ \"\$($fi_env FP_RUNTIME=1 $FI --need io.github.kolunmi.Bazaar)\" = 300 ] &&
       [ \"\$($fi_env $FI --need com.usebottles.bottles)\" = 2000 ] && [ \"\$($fi_env FP_RUNTIME=1 $FI --need com.usebottles.bottles)\" = 600 ] &&
       [ \"\$($fi_env $FI --need org.onlyoffice.desktopeditors)\" = 2900 ] && [ \"\$($fi_env FP_INSTALLED=1 $FI --need org.onlyoffice.desktopeditors)\" = 1600 ] &&
       [ \"\$($fi_env $FI --need org.example.Other)\" = 1200 ]"
check "flathub-install --check: space, then network; --no-net skips the network (the Setup Wizard's helper)" \
      "[ \"\$($fi_env SIMPLEOS_FLATHUB_FREE_MB=500 SIMPLEOS_FLATHUB_NET=1 $FI --check io.github.kolunmi.Bazaar)\" = 'REASON: space 500 2600' ] &&
       [ \"\$($fi_env SIMPLEOS_FLATHUB_FREE_MB=9000 SIMPLEOS_FLATHUB_NET=0 $FI --check io.github.kolunmi.Bazaar)\" = 'REASON: network' ] &&
       $fi_env SIMPLEOS_FLATHUB_FREE_MB=9000 SIMPLEOS_FLATHUB_NET=0 $FI --check io.github.kolunmi.Bazaar --no-net >/dev/null &&
       ! $fi_env SIMPLEOS_FLATHUB_FREE_MB=500 SIMPLEOS_FLATHUB_NET=1 $FI --check io.github.kolunmi.Bazaar >/dev/null &&
       [ -z \"\$($fi_env SIMPLEOS_FLATHUB_FREE_MB=9000 SIMPLEOS_FLATHUB_NET=1 $FI --check io.github.kolunmi.Bazaar)\" ]"
# the network test's own error (DNS, TLS, proxy) goes to stderr = the log, stdout carries only the reason line (#235)
fpy=$(mktemp -d); printf '#!/bin/sh\necho "urlopen error: name resolution" >&2\nexit 1\n' > "$fpy/python3"; chmod 0755 "$fpy/python3"
check "flathub-install --check: the network test's error lands in the result instead of the log (#235)" \
      "out=\$(env -i HOME=$wt/home WT=$wt PATH=$fpy:$wt/mock:$wt/sys SIMPLEOS_FLATHUB_FREE_MB=9000 $FI --check io.github.kolunmi.Bazaar 2>$fpy/err);
       [ \"\$out\" = 'REASON: network' ] && grep -q 'name resolution' $fpy/err"
check "flathub-install --run: a failure ends with its reason line, not with --no-reason; Flatpak's exit code" \
      "out=\$($fi_env FP_MODE=net $FI --run x --no-window 2>/dev/null); [ \$? -eq 1 ] && [ \"\$(printf '%s\n' \"\$out\" | tail -n 1)\" = 'REASON: network' ] &&
       ! $fi_env FP_MODE=net $FI --run x --no-window --no-reason 2>/dev/null | grep -q '^REASON:'"
# #117: Bazaar's own launcher hidden in the user's folder (Flatpak's exports come before /usr/local/share), with the
# Software Store's icon; its actions and Exec untouched, written again at every start (not twice)
mkdir -p "$wt/fpexp"
printf '[Desktop Entry]\nName=Bazaar\nExec=/usr/bin/flatpak run --branch=stable --arch=x86_64 --command=bazaar io.github.kolunmi.Bazaar\nIcon=io.github.kolunmi.Bazaar\nType=Application\n\n[Desktop Action search]\nName=Search\nIcon=keep-me\n' \
    > "$wt/fpexp/io.github.kolunmi.Bazaar.desktop"
BZ="$wt/home/.local/share/applications/io.github.kolunmi.Bazaar.desktop"
rm -f "$BZ"
bz_ok='grep -qx NoDisplay=true '"$BZ"' && [ "$(grep -c "^Icon=io.elementary.appcenter$" '"$BZ"')" = 1 ] && [ "$(grep -c "^NoDisplay=" '"$BZ"')" = 1 ] &&
       grep -qx Icon=keep-me '"$BZ"' && grep -q "^Exec=/usr/bin/flatpak run .*io.github.kolunmi.Bazaar" '"$BZ"' && ! grep -q "^Icon=io.github" '"$BZ"
hcase "$SWS" "installed -> Bazaar's own launcher hidden, with the Software Store's icon (#117)" "" "FP_INSTALLED=1 SIMPLEOS_SW_EXPORTS=$wt/fpexp" "" "$bz_ok"
hcase "$SWS" "started again -> the copy is written again, not doubled (#117)" "" "FP_INSTALLED=1 SIMPLEOS_SW_EXPORTS=$wt/fpexp" "" "$bz_ok"
rm -f "$BZ"
hcase "$SWS --hide-launcher" "migration 120: only the copy, Bazaar does not start (#117)" "" "SIMPLEOS_SW_EXPORTS=$wt/fpexp" "" \
    "$bz_ok"' && ! grep -q "flatpak run" $S/flatpak 2>/dev/null'
rm -f "$BZ"
hcase "$SWS --hide-launcher" "Bazaar not installed -> no copy (#117)" "" "SIMPLEOS_SW_EXPORTS=$wt/nothing" "" "[ ! -e '$BZ' ]"
rm -rf "$wt/fpexp" "$BZ"
check "user migration 120 (Bazaar's launcher, #117) missing or does not call simpleos-software --hide-launcher" \
      "[ -x /usr/share/simpleos/edition/migrations/user/120-store-launcher ] &&
       grep -q 'simpleos-software --hide-launcher' /usr/share/simpleos/edition/migrations/user/120-store-launcher"
check "Software Center, Software Store and GNOME Software: not three different icons, or one missing in Papirus (#117)" \
      "i1=\$(sed -n 's/^Icon=//p' /usr/share/applications/simpleos-software-center.desktop) &&
       i2=\$(sed -n 's/^Icon=//p' /usr/share/applications/simpleos-software.desktop) &&
       i3=\$(sed -n 's/^Icon=//p' /usr/share/applications/org.gnome.Software.desktop | head -n 1) &&
       [ -n \"\$i1\" ] && [ -n \"\$i2\" ] && [ -n \"\$i3\" ] && [ \"\$i1\" != \"\$i2\" ] && [ \"\$i1\" != \"\$i3\" ] && [ \"\$i2\" != \"\$i3\" ] &&
       grep -q \"SOS_ICON=\$i2\$\" /usr/local/bin/simpleos-software && iok=1 &&
       for i in \$i1 \$i2 \$i3; do [ -n \"\$(find /usr/share/icons/Papirus/64x64 -name \"\$i.svg\")\" ] || iok=0; done; [ \$iok = 1 ]"
rm -f "$wt/mock/flatpak"

# ---- Progress (progress-filter): flatpak/apt/timeshift -> PROGRESS/STAGE, RIGHT AWAY (awk/mawk buffered pipes,
#      the bar only came at the end) – wizard, Software Center, Software Store, updates, drivers, backups
PF=/usr/local/lib/simpleos/progress-filter
check "progress-filter: missing/syntax error" "[ -x $PF ] && $PYSYNTAX $PF && [ -x /usr/local/lib/simpleos/flatpak-progress ]"
check "progress-filter flatpak: overall progress not weighted by size" \
      "out=\$(printf ' 1.\t\tA\t1\ti\tflathub\t< 100.0 MB\n 2.\t\tB\t1\ti\tflathub\t< 300.0 MB\nInstalling 1/2… ███ 50%%  2 MB/s\rInstalling 2/2… ██ 10%%\rerror: broken\nInstallation complete.\n' | $PF flatpak) &&
       [ \"\$(printf '%s\n' \"\$out\" | grep '^PROGRESS' | tr '\n' ' ')\" = 'PROGRESS: 12 PROGRESS: 32 PROGRESS: 100 ' ] &&
       printf '%s\n' \"\$out\" | grep -qx 'STAGE: Downloading part 2 of 2' && printf '%s\n' \"\$out\" | grep -qx 'error: broken'"
# Speed in the stage (only with Flatpak's own estimate = settled), NO extrapolated remaining time (the speed
# only applies to the current part: "2 h left" for minutes), "(partial)" weighted with only 5 %
check "progress-filter flatpak: speed/remaining time or weight for (partial) wrong" \
      "out=\$(printf ' 1.\t\tA.Locale\t1\ti\tflathub\t< 100.0 MB (partial)\n 2.\t\tB\t1\ti\tflathub\t< 95.0 MB\nInstalling 2/2… 10%%  1.7 kB/s\rInstalling 2/2… 50%%  81.6 kB/s  07:55\n' | $PF flatpak) &&
       [ \"\$(printf '%s\n' \"\$out\" | grep '^PROGRESS' | tr '\n' '|')\" = 'PROGRESS: 14|PROGRESS: 52|' ] &&
       printf '%s\n' \"\$out\" | grep -qx 'STAGE: Downloading part 2 of 2 · 82 kB/s' && ! printf '%s\n' \"\$out\" | grep -q '1.7 kB/s'"
check "progress-filter apt: download/installation mapped wrong" \
      "[ \"\$(printf 'dlstatus:1:50:x\npmstatus:sl:50:y\nE: Failure\n' | $PF apt | tr '\n' '|')\" = 'STAGE: Downloading|PROGRESS: 20|STAGE: Installing|PROGRESS: 70|E: Failure|' ] &&
       [ \"\$(printf 'dlstatus:1:100:x\n' | $PF apt --dl 5 40 | grep PROGRESS)\" = 'PROGRESS: 40' ]"
# #120: Software Updates in plain words – counted, no package names/versions, the bar never goes back, triggers = Finishing up
check "progress-filter apt --updates: no plain 'Downloading/Installing updates (n of m)' or 'Finishing up'" \
      "[ \"\$(printf 'dlstatus:3:70:Retrieving file 3 of 4\ndlstatus:4:100:Retrieving file 4 of 4\ndlstatus:4:89:Retrieving file 4 of 4\npmstatus:dpkg-exec:0:Running dpkg\npmstatus:apt:10:Unpacking apt (amd64)\npmstatus:libc6:60:Configuring libc6 (amd64)\npmstatus:man-db:97:Running post-installation trigger man-db\nE: Failure\n' |
         $PF apt --updates 4 | tr '\n' '|')\" = 'STAGE: Downloading 3 of 4|PROGRESS: 28|STAGE: Downloading 4 of 4|PROGRESS: 40|STAGE: Update 1 of 4|PROGRESS: 46|STAGE: Update 3 of 4|PROGRESS: 76|STAGE: Finishing up|PROGRESS: 98|E: Failure|' ]"
# #129: a trigger in the middle does not switch to "Finishing up" (it flickered back to "Update n of m"); once reached it stays
check "progress-filter apt --updates: 'Finishing up' in the middle or not staying" \
      "[ \"\$(printf 'pmstatus:a:10:Installing a\npmstatus:man-db:30:Running post-installation trigger man-db\npmstatus:b:60:Installing b\npmstatus:c:92:Running post-installation trigger initramfs-tools\npmstatus:c:96:Installed c\n' |
         $PF apt --updates 3 | grep '^STAGE' | tr '\n' '|')\" = 'STAGE: Update 1 of 3|STAGE: Update 2 of 3|STAGE: Finishing up|' ]"
# #131: apt's pmerror:/pmconffile: lines and flatpak's table header / end-of-life notices never become the description
check "progress-filter apt: pmerror/pmconffile lines passed through" \
      "[ -z \"\$(printf 'pmerror:/var/cache/apt/archives/x.deb:40:trying to overwrite /usr/bin/foo\npmconffile:/etc/x:50:new\n' | $PF apt)\" ]"
check "progress-filter flatpak: table header or end-of-life notice passed through" \
      "out=\$(printf 'Looking for updates\nInfo: runtime org.gnome.Platform branch 45 is end-of-life, with reason:\n   The GNOME 45 runtime is no longer supported.\nInfo: applications using this runtime:\n   org.example.App\n\n        ID          Branch     Op     Remote      Download\n 1.\t\torg.gnome.Platform\t46\tu\tflathub\t< 100.0 MB\n 2.\t\torg.example.App\tstable\tu\tflathub\t< 100.0 MB\nUpdating 1/2… 50%%\n' | $PF flatpak) &&
       [ \"\$(printf '%s\n' \"\$out\" | tr '\n' '|')\" = 'STAGE: Checking for app updates|STAGE: Downloading part 1 of 2|PROGRESS: 25|' ]"
check "Software Updates: the helper does not hand the number of updates to the apt filter (#120)" \
      "grep -q 'APT_FILTER_ARGS=\"--updates ' $SSU && grep -q 'progress-filter apt \$APT_FILTER_ARGS' $SSU && grep -q 'dpkg .*--configure -a >&2' $SSU"
check "progress-filter timeshift: percent/remaining/stage wrong" \
      "[ \"\$(printf 'Estimating system size...\n 12.50%% complete (14m 2s remaining)\r 12.50%% complete (14m 2s remaining)\rTagged snapshot\n' | $PF timeshift | tr '\n' '|')\" = 'STAGE: Measuring the system|PROGRESS: 12.50 14m 2s|STAGE: Finishing up|' ]"
# #119: the first restore point sits at "0.00% complete (??? remaining)" for many minutes – no PROGRESS 0, no "???",
# the files rsync handled (its --log-file) as the stage, a hint that explains the wait, the hint back once it measures
mkdir -p "$wt/tslog/1"; printf 'a\nb\nc\n' > "$wt/tslog/1/rsync-log"
check "progress-filter timeshift: frozen 0 %/'???' passed on, or no file count/hint while Timeshift measures nothing (#119)" \
      "out=\$(printf 'Creating new snapshot...\n 0.00%% complete (??? remaining)\r 0.00%% complete (??? remaining)\r 47.30%% complete (7m 40s remaining)\rTagged snapshot\n' |
         SIMPLEOS_RSYNC_LOGS='$wt/tslog/*/rsync-log' $PF timeshift) &&
       printf '%s\n' \"\$out\" | grep -qx 'STAGE: Copying system files · 3 files' && printf '%s\n' \"\$out\" | grep -q '^HINT: This can take 10' &&
       printf '%s\n' \"\$out\" | grep -qx 'HINT:' && printf '%s\n' \"\$out\" | grep -qx 'PROGRESS: 47.30 7m 40s' &&
       ! printf '%s\n' \"\$out\" | grep -q -e '???' -e '^PROGRESS: 0'"
rm -rf "$wt/tslog"
# Timing test: the first PROGRESS line must be there BEFORE the source has finished (otherwise the filter buffers)
check "progress-filter does not stream (progress would only come at the end)" \
      "rm -f $wt/pf.first; { printf 'Installing 1/1… 30%%\r'; /bin/sleep 2; printf 'Installing 1/1… 60%%\rInstallation complete.\n'; } |
       $PF flatpak | while read -r l; do [ -e $wt/pf.first ] || date +%s%N > $wt/pf.first; done; t1=\$(date +%s%N);
       [ \$(( (t1 - \$(cat $wt/pf.first)) / 1000000 )) -ge 1500 ]"
rm -f "$wt/pf.first"
check "simpleos-system-setup: Flatpak without progress (--noninteractive) or without a space check/filter" \
      "! grep -E '^[^#]*flatpak (install|update)[^|]*--noninteractive' $SSU && grep -q 'flatpak_install org.onlyoffice.desktopeditors ||' $SSU &&
       grep -qF '\"\$FLATHUB\" --check \"\$1\" --no-net' $SSU && grep -qF '\"\$FLATHUB\" --run \"\$1\" --no-window --no-reason' $SSU &&
       grep -q 'progress-filter apt' $SSU && grep -q 'FP_PROGRESS' $SSU"
check "Wizard: progress bar/error message by reason missing" "python3 -c \"$WZ
import time
assert 'not enough free space' in w.failure_text(['STEP: Not enough free space: 900 MB free, about 2900 MB needed'])
assert 'not enough free space' in w.failure_text(['error: min-free-space-size 500MB would be exceeded'])
assert 'no internet' in w.failure_text(['E: Failed to fetch http://deb.debian.org/x'])
assert 'internet' not in w.failure_text(['org.onlyoffice.desktopeditors permissions:', '    ipc network pulseaudio', 'error: x'])
assert w.remaining_text(2, time.monotonic()) == '' and 'min left' in w.remaining_text(20, time.monotonic() - 240)
\" 2>/dev/null"
# #202: one reader of the helpers' lines for the progress window, the wizard and the Software Center
check "Wizard/Software Center: PROGRESS with remaining text not readable (the bar would stand still)" \
      "python3 -B -c \"import sys; sys.path.insert(0, '/usr/local/lib/simpleos/python'); from simpleos.progress_protocol import State
st = State('Installing'); assert st.feed('PROGRESS: 42 3m 10s') == 'progress' and st.pct == 42 and st.remaining == '3m 10s', vars(st)
assert st.feed('PROGRESS: 150') == 'progress' and st.pct == 100 and st.feed('PROGRESS: abc') is None and st.pct == 100
assert st.feed('STEP: Installing Steam') == 'step' and st.title == 'Installing Steam' and st.pct is None
assert st.feed('STAGE: Downloading') == 'stage' and st.message == 'Downloading' and st.feed('FREE: 500') is None\""
# #217: the windows are modules of their own (simpleos/*_window.py), imported only when a window opens – loading a
# program and its text modes (the Software Center's --list) need no GTK
check "Software Center --list / loading a GTK tool imports GTK (#217)" \
      "env -i PATH=/usr/bin:/bin HOME=$wt/home python3 -c \"$PYLOAD; import io, contextlib
for name, path in (('s', '$SC'), ('t', '/usr/local/bin/simpleos-taskmanager'), ('c', '/usr/local/bin/simpleos-camera'),
                   ('p', '/usr/local/bin/simpleos-progress'), ('cc', '/usr/local/bin/simpleos-control-center')):
    load(name, path)
with contextlib.redirect_stdout(io.StringIO()) as out:
    assert sys.modules['s'].main(['simpleos-software-center', '--list']) == 0
assert 'steam' in out.getvalue() and 'gi' not in sys.modules and 'gi.repository.Gtk' not in sys.modules, sorted(m for m in sys.modules if m.startswith('gi'))\""
check "simpleos.progress: PROGRESS line or time-left text read wrong (#202)" \
      "python3 -B -c \"import sys, time; sys.path.insert(0, '/usr/local/lib/simpleos/python'); from simpleos import progress as p
assert p.time_left(50, time.monotonic(), '3m 10s') == ' · about 3m 10s left' and p.time_left(100, 0, '1m') == ''
assert 'min left' in p.time_left(20, time.monotonic() - 240) and p.remaining(2, 0) == ''\""

# ---- simpleos.progress (#203): the one way the Python tools start, feed and end the progress window. A dummy window
#      notes its arguments and, once "EXIT:" arrives, the whole feed
mkdir -p "$wt/prog"
cat > "$wt/prog/win" <<'MOCK'
#!/bin/sh
printf '%s\n' "$@" > "$OUT/args"
f=$2
i=0; while [ $i -lt 100 ] && ! grep -q '^EXIT:' "$f" 2>/dev/null; do sleep 0.05; i=$((i + 1)); done
cp "$f" "$OUT/feed"
MOCK
chmod 0755 "$wt/prog/win"
PROGPY="import os, sys, subprocess; sys.path.insert(0, '/usr/local/lib/simpleos/python'); from simpleos import progress; progress.PROGRESS = '$wt/prog/win'"
check "simpleos.progress.run: the command's lines and EXIT reach the window, its exit code comes back, the file is gone" \
      "rm -rf $wt/prog/o; mkdir -p $wt/prog/o; OUT=$wt/prog/o python3 -c \"$PROGPY
rc = progress.run(['sh', '-c', 'echo STEP: Working; exit 3'], 'T', 'D', hint='H', app='A', icon='I', prefix='sos-test.')
assert rc == 3, rc
feed = open('$wt/prog/o/feed').read().splitlines()
assert feed == ['STEP: Working', 'EXIT: 3'], feed
args = open('$wt/prog/o/args').read().splitlines()
assert args[0] == '--follow' and os.path.basename(args[1]).startswith('sos-test.') and not os.path.exists(args[1]), args
assert args[2:12] == ['--title', 'T', '--done', 'D', '--hint', 'H', '--app', 'A', '--icon-name', 'I'] and args[12:] == ['--pid', str(os.getpid())], args\""
check "simpleos.progress.Feed: an error on the way ends the window as failed and removes the file" \
      "rm -rf $wt/prog/o; mkdir -p $wt/prog/o; OUT=$wt/prog/o python3 -c \"$PROGPY
try:
    with progress.Feed('T', 'D') as feed:
        feed.write('MESSAGE: one')
        path = feed.path
        raise OSError('pkexec missing')
except OSError:
    pass
assert open('$wt/prog/o/feed').read().splitlines() == ['MESSAGE: one', 'EXIT: 1'] and not os.path.exists(path)\""
check "simpleos.progress: without the progress tool no window, the command runs all the same" \
      "python3 -c \"$PROGPY; progress.PROGRESS = '$wt/none/win'
with progress.Feed('T', 'D') as feed:
    rc = subprocess.call(['sh', '-c', 'echo hi'], stdout=feed.file)
    assert not feed.shown and open(feed.path).read() == 'hi\n'
    feed.exit(rc)
assert rc == 0\""

# sos_progress_run (common.sh, #203): the same for the shell tools (Backups, Software Store, Software Updates) – a shell
# function as the command, empty title = no --title, stderr into the log, the window gets "EXIT: rc"
cat > "$wt/prog/sp.sh" <<'SPT'
. /usr/local/lib/simpleos/common.sh
SOS_PROGRESS_BIN=$WIN SOS_TITLE=App SOS_ICON=ic SOS_LOG=$OUT/log
f() { echo "STEP: Working"; echo oops >&2; seen=1; return 3; }
sos_progress_run "" D H f; rc=$?
[ "$rc" = 3 ] && [ "$SOS_OUT" = "STEP: Working" ] && [ "$SOS_SHOWN" = 1 ] && [ "$seen" = 1 ] || exit 1
[ "$(cat "$OUT/feed")" = "$(printf 'STEP: Working\nEXIT: 3')" ] && grep -qx oops "$OUT/log" || exit 1
[ "$(sed -n '1p;3,$p' "$OUT/args" | tr '\n' ' ')" = "--follow --done D --hint H --app App --icon-name ic --pid $$ " ] || exit 1
[ ! -e "$(sed -n 2p "$OUT/args")" ] || exit 1
SOS_PROGRESS_BIN=$OUT/none
sos_progress_run T D H sh -c 'echo hi; exit 0' && [ "$SOS_OUT" = hi ] && [ "$SOS_SHOWN" = 0 ] && ! sos_progress_ok
SPT
check "sos_progress_run: runs a shell function into the window, its exit code, output and stderr (log) come back" \
      "rm -rf $wt/prog/o; mkdir -p $wt/prog/o; OUT=$wt/prog/o WIN=$wt/prog/win sh $wt/prog/sp.sh"

# simpleos.failure (#204): the one list "why did the installation fail" of Software Store, Software Center, SOS Bridge,
# Software Updates and the Setup Wizard – every phrase the five old lists knew, case ignored, space before network,
# and Flatpak's permission list ("network") is no failure
check "simpleos.failure.reason: a phrase of the old lists is not recognized (or the permission list counts)" "python3 -B -c \"import sys; sys.path.insert(0, '/usr/local/lib/simpleos/python'); from simpleos.failure import reason
cases = {'error: min-free-space': 'space', 'No space left on device': 'space', 'Not enough space': 'space',
         'E: You don\\\\'t have enough free space in /var/cache/apt/archives/.': 'space', 'not enough disk space': 'space',
         'Could not resolve host: dl.flathub.org': 'network', 'Temporary failure resolving deb.debian.org': 'network',
         'E: Failed to fetch http://deb.debian.org/x': 'network', 'Unable to connect to x': 'network',
         'Failed to connect to y': 'network', 'Couldn\\\\'t resolve host name': 'network',
         'Error resolving dl.flathub.org: Temporary failure in name resolution': 'network', 'Timeout was reached': 'network', 'Network is unreachable': 'network',
         'Error executing command as another user: Request dismissed': 'auth', 'Not authorized': 'auth',
         'E: Could not get lock /var/lib/dpkg/lock-frontend': 'lock', 'error: No remote refs found for flathub': 'flathub',
         'Permissions: ipc, network, wayland\nerror: something else': None, '': None}
bad = {t: (reason(t), w) for t, w in cases.items() if reason(t) != w}
assert not bad, bad
assert reason('Permissions: network\nerror: No space left on device') == 'space'\""
check "progress-filter --reason: the shell tools get the same answer" \
      "[ \"\$(printf 'E: Failed to fetch x\n' | /usr/local/lib/simpleos/progress-filter --reason)\" = network ] &&
       [ -z \"\$(printf 'all fine\n' | /usr/local/lib/simpleos/progress-filter --reason)\" ]"

# ---- Refresh rate: without an own setting, at login the highest rate of the current resolution (otherwise Xorg
#      takes the preferred mode, 60 Hz on many 120/144/165 Hz monitors); an own setting takes precedence
DSP=/usr/local/bin/simpleos-display
cat > "$wt/mock/xrandr" <<'MOCK'
#!/bin/sh
echo "xrandr $*" >> "$WT/xrandr"
[ "$1" = --query ] && printf '%s\n' 'Screen 0: minimum 320 x 200, current 4480 x 1440, maximum 16384 x 16384' \
  'DP-1 connected primary 2560x1440+0+0 (normal left inverted right x axis y axis) 597mm x 336mm' \
  '   2560x1440     59.95*+ 143.97   120.00   99.95' '   1920x1080     60.00    144.00' \
  'eDP-1 connected 1920x1080+2560+0 (normal left inverted right x axis y axis) 344mm x 194mm' \
  '   1920x1080    165.00*+  60.00' 'HDMI-1 disconnected (normal left inverted right x axis y axis)'
case "$*" in *GONE-1*) echo "warning: output GONE-1 not found; ignoring" >&2; exit 1 ;; esac
exit 0
MOCK
chmod 0755 "$wt/mock/xrandr"
rm -f "$wt/home/.config/simpleos/display"
hcase "$DSP --restore" "without a setting: highest rate (144 Hz instead of 60), already at maximum stays" "" "" "" \
    'grep -qx "xrandr --output DP-1 --mode 2560x1440 --rate 143.97" $S/xrandr && ! grep -q -- "--output eDP-1" $S/xrandr'
mkdir -p "$wt/home/.config/simpleos"; echo "--output DP-1 --mode 1920x1080 --rate 60.00" > "$wt/home/.config/simpleos/display"
hcase "$DSP --restore" "own setting takes precedence over the automatic" "" "" "" \
    'grep -qx "xrandr --output DP-1 --mode 1920x1080 --rate 60.00" $S/xrandr && ! grep -q "143.97" $S/xrandr'
echo "--output GONE-1 --mode 1920x1080 --rate 60.00" > "$wt/home/.config/simpleos/display"
hcase "$DSP --restore" "saved monitor unplugged: no highest rate as a replacement" "" "" "" \
    '! grep -q "GONE-1" $S/xrandr && grep -qx "xrandr --output DP-1 --mode 2560x1440 --rate 143.97" $S/xrandr'
rm -f "$wt/home/.config/simpleos/display"
hcase "$DSP --best" "--best without rofi (autostart)" "rofi" "" "" 'grep -q -- "--rate 143.97" $S/xrandr && [ ! -s $S/notify ]'
rm -f "$wt/mock/xrandr"

# ---- Keyboard layout (simpleos-keyboard-setup): right away (setxkbmap), for the account, system-wide (root helper
#      --keyboard -> /etc/default/keyboard, part 25: Debian 13 forbids localectl to set it); only layouts/variants XKB knows
KB=/usr/local/bin/simpleos-keyboard-setup
check "$KB: missing/syntax error" "[ -x $KB ] && sh -n $KB"
printf '#!/bin/sh\necho "setxkbmap $*" >> "$WT/setxkbmap"\n[ "$1" = -query ] && printf "rules:      evdev\\nlayout:     us\\n"\nexit 0\n' > "$wt/mock/setxkbmap"
printf '#!/bin/sh\n[ "$*" = "list --id-only Virtual core XTEST keyboard" ] && echo 5\nexit 0\n' > "$wt/mock/xinput"
# -xkb: xkb.sh asks the real one what a layout can type
printf '#!/bin/sh\n[ "$1" = -xkb ] && exec /usr/bin/xkbcomp "$@"\necho "xkbcomp $*" >> "$WT/xkbcomp"\ncat >/dev/null\nexit 0\n' > "$wt/mock/xkbcomp"
chmod 0755 "$wt/mock/setxkbmap" "$wt/mock/xinput" "$wt/mock/xkbcomp"
KBC=$wt/home/.config/simpleos/keyboard
rm -f "$KBC"
# The virtual XTEST keyboard (xcape's Super tap opens search/app menu through it) kept the US layout: y/z swapped in Rofi
hcase "$KB --apply" "login without an own layout: the XTEST keyboard gets the real keyboard's layout" "" "DISPLAY=:0" "" \
    '[ ! -e $S/setxkbmap ] && grep -qx "xkbcomp -w 0 -i 5 - :0" $S/xkbcomp'
check "simpleos-keyboard-setup: XKB list missing (xkb-data)" "[ -r /usr/share/X11/xkb/rules/base.lst ]"
hcase "$KB --set ch:fr" "Swiss French: right away, account, system-wide" "" "DISPLAY=:0" "" \
    'grep -qx "setxkbmap -layout ch -variant fr" $S/setxkbmap && grep -qx "/usr/local/sbin/simpleos-system-setup --keyboard ch:fr" $S/pkexec &&
     grep -qx "layout=ch" '"$KBC"' && grep -qx "variant=fr" '"$KBC"' && grep -q "Keyboard layout: Swiss French" $S/notify &&
     grep -qx "xkbcomp -w 0 -i 5 - :0" $S/xkbcomp'
hcase "$KB --set ch:fr" "encrypted disk: not said that its password is typed with the new layout too" "" "DISPLAY=:0 PKEXEC_OUT=disk-password" "" \
    'grep -q "Keyboard layout: Swiss French" $S/notify && grep -q "encrypted disk" $S/notify'
hcase "$KB --set ch:fr" "no encrypted disk: speaks of one" "" "DISPLAY=:0" "" '! grep -q "encrypted disk" $S/notify'
hcase "$KB --status" "status" "" "" "" '[ "$(cat $S/out)" = "$(printf "ch\tfr")" ]'
hcase "$KB --apply" "login: apply the saved layout" "" "DISPLAY=:0" "" 'grep -qx "setxkbmap -layout ch -variant fr" $S/setxkbmap && [ ! -s $S/notify ]'
hcase "$KB --set de" "password cancelled -> only for the account, reported honestly" "" "DISPLAY=:0 PKEXEC_RC=126" "" \
    'grep -qx "layout=de" '"$KBC"' && grep -q "for your account (the login screen keeps its layout)" $S/notify'
# "-" and capital letters are in XKB's names too; the exact check is the one against its list
for k in us:dvorak-intl de:T3; do
    hcase "$KB --set $k" "layout with - or a capital letter refused" "" "DISPLAY=:0" "" \
        "grep -qx 'setxkbmap -layout ${k%%:*} -variant ${k#*:}' \$S/setxkbmap && grep -qx '/usr/local/sbin/simpleos-system-setup --keyboard $k' \$S/pkexec"
done
hcase "$KB --set de" "back to German" "" "DISPLAY=:0" "" 'grep -qx "layout=de" '"$KBC"
hcase "$KB --set xx:yy" "unknown layout -> hint, nothing changed" "" "DISPLAY=:0" "" \
    'grep -q "not available" $S/notify && [ ! -e $S/setxkbmap ] && [ ! -e $S/pkexec ] && grep -qx "layout=de" '"$KBC"
# Russian alone cannot type a password with Latin letters: not in the password window, not on the lock screen, not for the
# encrypted disk – locked out. US English comes first then, as the installer does it, and Alt+Shift switches
hcase "$KB --set ru" "Russian alone, without US English in front of it (locked out), or no hint how to switch" "" "DISPLAY=:0" "" \
    'grep -qx "setxkbmap -layout us,ru -variant , -option grp:alt_shift_toggle" $S/setxkbmap && grep -qx "layout=ru" '"$KBC"' &&
     grep -qx "/usr/local/sbin/simpleos-system-setup --keyboard ru:" $S/pkexec && grep -q "Keyboard layout: Russian" $S/notify && grep -q "Alt+Shift" $S/notify'
hcase "$KB --apply" "login of an account that chose Russian: not with US English" "" "DISPLAY=:0" "" \
    'grep -qx "setxkbmap -layout us,ru -variant , -option grp:alt_shift_toggle" $S/setxkbmap'
hcase "$KB --status" "Russian chosen, something else shown" "" "" "" '[ "$(cat $S/out)" = "$(printf "ru\t")" ]'
hcase "$KB --set rs:latin" "Serbian in Latin letters: US English put in front, or the hint shown" "" "DISPLAY=:0" "" \
    'grep -qx "setxkbmap -layout rs -variant latin" $S/setxkbmap && ! grep -q "Alt+Shift" $S/notify'
rm -f "$KBC"
printf '#!/bin/sh\necho "setxkbmap $*" >> "$WT/setxkbmap"\n[ "$1" = -query ] && printf "layout:     us,ua\nvariant:    ,\noptions:    grp:caps_toggle\n"\nexit 0\n' > "$wt/mock/setxkbmap"
hcase "$KB --status" "installed in Ukrainian (us,ua): shown as English (US)" "" "DISPLAY=:0" "" '[ "$(cat $S/out)" = "$(printf "ua\t")" ]'
hcase "$KB --set gr" "another way to switch layouts is chosen already: a second one added" "" "DISPLAY=:0" "" \
    'grep -qx "setxkbmap -layout us,gr -variant ," $S/setxkbmap'
hcase "$KB --set de" "back to German" "" "DISPLAY=:0" "" 'grep -qx "layout=de" '"$KBC"' && grep -qx "setxkbmap -layout de -variant " $S/setxkbmap'
check "simpleos-keyboard-setup: special characters accepted" "HOME=$wt/home $KB --set 'de;id' >/dev/null 2>&1; [ \$? -eq 2 ]"
check "simpleos-keyboard-setup: an option instead of a layout accepted" "HOME=$wt/home $KB --set '-option' >/dev/null 2>&1; [ \$? -eq 2 ]"
check "simpleos-keyboard-setup: common layouts missing (de, ch, ch:fr, us, us:intl …)" \
      "out=\$(HOME=$wt/home $KB --list) && miss=0 && for k in us: us:intl de: de:nodeadkeys ch: ch:fr at: fr: gb:; do
       printf '%s\n' \"\$out\" | cut -f1 | grep -qx \"\$k\" || miss=1; done; [ \$miss -eq 0 ]"
# every offered combination must be known to XKB (otherwise setxkbmap would fail)
unknown=$(HOME=$wt/home $KB --list | cut -f1 | while IFS=: read -r l v; do
    awk -v l="$l" -v v="$v" '/^! /{s=$2;next} s=="layout"&&$1==l{a=1} s=="variant"&&$1==v&&$2==l":"{b=1} END{exit !(a&&(v==""||b))}' \
        /usr/share/X11/xkb/rules/base.lst || echo "$l:$v"; done)
check "simpleos-keyboard-setup: layout list contains entries XKB does not know: $unknown" "[ -z \"$unknown\" ]"
rm -f "$KBC" "$wt/mock/setxkbmap" "$wt/mock/xinput" "$wt/mock/xkbcomp"
for home in /etc/skel /home/simple; do
    check "autostart: keyboard layout is not applied at login in $home" "grep -qx 'simpleos-keyboard-setup --apply' '$home/.config/openbox/autostart'"
    check "menu.xml: Keyboard missing in $home" "grep -qF '<command>/usr/local/bin/simpleos-control-center keyboard</command>' '$home/.config/openbox/menu.xml'"
done
check "Keyboard layout: launcher missing" "grep -qx 'Exec=/usr/local/bin/simpleos-keyboard-setup' /usr/share/applications/simpleos-keyboard.desktop"

# ---- Fonts: Inter (interface), JetBrains Mono (terminal/code), Noto Color Emoji, Liberation 2 (documents);
#      Fontconfig: antialiasing, RGB subpixel, slight hinting
for pkg in fonts-inter fonts-jetbrains-mono fonts-noto-color-emoji fonts-liberation2; do
    check "package $pkg not installed" "dpkg-query -W -f='\${Status}' $pkg 2>/dev/null | grep -q 'install ok installed'"
done
check "Fontconfig: font mapping wrong (sans/mono/serif/emoji)" \
      "fc-match sans-serif | grep -q '\"Inter\"' && fc-match monospace | grep -q '\"JetBrains Mono\"' &&
       fc-match serif | grep -q '\"Liberation Serif\"' && fc-match emoji | grep -q '\"Noto Color Emoji\"' &&
       fc-match -s sans-serif | head -n 8 | grep -q 'Noto Color Emoji'"
check "Fontconfig: rendering not RGB subpixel/slight hinting/antialiased" \
      "v=\$(fc-match -v Inter) && printf '%s\n' \"\$v\" | grep -q 'rgba: 1' && printf '%s\n' \"\$v\" | grep -q 'hintstyle: 1' &&
       printf '%s\n' \"\$v\" | grep -q 'antialias: True' && printf '%s\n' \"\$v\" | grep -q 'lcdfilter: 1'"
# ---- picom: short fades only for windows (menus/Rofi/tooltips/taskbar instantly), unredirect on real hardware
for home in /etc/skel /home/simple; do
    pc=$home/.config/picom/picom.conf
    check "picom: fades too long or menus/Rofi not excluded in $home" \
          "grep -qx 'fade-delta = 5;' '$pc' && awk '/^fade-exclude/,/\\];/' '$pc' | grep -q \"class_g = 'Rofi'\" &&
           awk '/^fade-exclude/,/\\];/' '$pc' | grep -q \"window_type = 'popup_menu'\" && awk '/^fade-exclude/,/\\];/' '$pc' | grep -q \"window_type = 'tooltip'\""
done
# simpleos-picom --start with dummies: GPU renderer from glxinfo, VM or not (systemd-detect-virt), picom notes its
# arguments – full-screen games/videos bypass the compositor on real hardware only (in VMs it flickered)
pm=$wt/picom; rm -rf "$pm"; mkdir -p "$pm" "$pm.out"
printf '#!/bin/sh
exit 1
' > "$pm/pgrep"
printf '#!/bin/sh
echo "OpenGL renderer string: $RENDERER"
' > "$pm/glxinfo"
printf '#!/bin/sh
[ "$VM" = 1 ]
' > "$pm/systemd-detect-virt"
printf '#!/bin/sh
echo "$*" >> "$WT/picom"
' > "$pm/picom"
chmod 0755 "$pm/"*
picom_start() { rm -f "$pm.out/picom"; $ENV -i WT="$pm.out" PATH="$pm:$wt/sys" "$@" sh /usr/local/bin/simpleos-picom --start; cat "$pm.out/picom" 2>/dev/null; }
check "simpleos-picom: fullscreen unredirect missing on real hardware (or on in VMs)" \
      "[ \"\$(picom_start RENDERER='Mesa Intel(R) UHD Graphics 620' VM=0)\" = '-b --unredir-if-possible' ] &&
       [ \"\$(picom_start RENDERER='SVGA3D; build: RELEASE' VM=1)\" = '-b' ] &&
       [ \"\$(picom_start RENDERER='llvmpipe (LLVM 15.0.6, 256 bits)' VM=1)\" = '-b --config /usr/share/simpleos/picom-software.conf' ]"
# Software rendering (llvmpipe): picom without shadows/fades/rounded corners, otherwise ~55 % CPU
SWC=/usr/share/simpleos/picom-software.conf
for kv in 'backend = "xrender";' 'use-damage = true;' 'shadow = false;' 'fading = false;' 'corner-radius = 0;'; do
    check "picom-software.conf: '$kv' missing" "grep -qxF '$kv' $SWC"
done

# ---- Fn keys with OSD (simpleos-osd): volume at most 100 %, mute, brightness via logind, bar in dunst
OSD=/usr/local/bin/simpleos-osd
check "$OSD: missing/syntax error" "[ -x $OSD ] && sh -n $OSD"
# save the existing pactl dummy (sound flyout tests), restore it at the end
[ -e "$wt/mock/pactl" ] && cp "$wt/mock/pactl" "$wt/pactl.keep"
cat > "$wt/mock/pactl" <<'MOCK'
#!/bin/sh
echo "pactl $*" >> "$WT/pactl"
v=$(cat "$WT/vol" 2>/dev/null || echo 50); m=$(cat "$WT/mute" 2>/dev/null || echo no)
case "$1" in
    get-sink-volume) echo "Volume: front-left: 0 / $v% / 0.00 dB,   front-right: 0 / $v% / 0.00 dB" ;;
    get-sink-mute) echo "Mute: $m" ;;
    set-sink-volume) echo "${3%\%}" > "$WT/vol" ;;
    set-sink-mute) case "$3" in toggle) [ "$m" = yes ] && echo no > "$WT/mute" || echo yes > "$WT/mute" ;; 0) echo no > "$WT/mute" ;; esac ;;
esac
MOCK
printf '#!/bin/sh\necho "busctl $*" >> "$WT/busctl"\nexit ${BUS_RC:-0}\n' > "$wt/mock/busctl"
chmod 0755 "$wt/mock/pactl" "$wt/mock/busctl"
hcase "$OSD volume up" "volume +5 % with a bar" "" "" "" \
    '[ "$(cat $S/vol)" = 55 ] && grep -q "x-dunst-stack-tag:simpleos-osd" $S/notify && grep -q "int:value:55 Volume 55%" $S/notify && grep -q -- "-c x-simpleos-osd" $S/notify'
check "simpleos-osd: a volume key press asks pactl more often than needed (#212: shows the value it set)" \
      "[ \$(grep -c . $S/pactl) -eq 3 ] && grep -qx 'pactl get-sink-volume @DEFAULT_SINK@' $S/pactl && ! grep -q 'get-sink-mute' $S/pactl"
check "simpleos-osd: volume above 100 %" \
      "rm -rf $S; mkdir -p $S; echo 98 > $S/vol; $ENV -i HOME=$wt/home WT=$S PATH=$wt/mock:$wt/sys $wt/sys/sh $OSD volume up >/dev/null 2>&1; [ \"\$(cat $S/vol)\" = 100 ]"
check "simpleos-osd: 'louder' lowers a volume above 100 % to 100 %" \
      "rm -rf $S; mkdir -p $S; echo 120 > $S/vol; $ENV -i HOME=$wt/home WT=$S PATH=$wt/mock:$wt/sys $wt/sys/sh $OSD volume up >/dev/null 2>&1; [ \"\$(cat $S/vol)\" = 120 ]"
check "simpleos-osd: mute shows no 'Muted' hint" \
      "rm -rf $S; mkdir -p $S; $ENV -i HOME=$wt/home WT=$S PATH=$wt/mock:$wt/sys $wt/sys/sh $OSD volume mute >/dev/null 2>&1; grep -q 'Volume Muted' $S/notify && grep -q 'notification-audio-volume-muted' $S/notify"
de_mock
hcase "$OSD volume up" "volume in the system language (#274)" "" "$DE" "" 'grep -q "de:Volume 55%" $S/notify'
hcase "$OSD volume mute" "mute in the system language (#274)" "" "$DE" "" 'grep -q "de:Volume de:Muted" $S/notify'
hcase "$OSD brightness up" "no backlight: the hint in the system language (#274)" "" "$DE SIMPLEOS_BACKLIGHT=$wt/none" "" \
    'grep -q "de:Brightness de:This screen" $S/notify'
rm -f "$wt/mock/gettext"
bl=$wt/backlight; mkdir -p "$bl/acpi_video0" "$bl/intel_backlight"
echo firmware > "$bl/acpi_video0/type"; echo 10 > "$bl/acpi_video0/max_brightness"; echo 5 > "$bl/acpi_video0/brightness"
echo raw > "$bl/intel_backlight/type"; echo 1000 > "$bl/intel_backlight/max_brightness"; echo 500 > "$bl/intel_backlight/brightness"
hcase "$OSD brightness up" "brightness +5 % via logind (intel_backlight before acpi_video)" "" "SIMPLEOS_BACKLIGHT=$bl" "" \
    'grep -q "SetBrightness ssu backlight intel_backlight 550" $S/busctl && grep -q "Brightness 55%" $S/notify'
echo 40 > "$bl/intel_backlight/brightness"
hcase "$OSD brightness down" "brightness never below 5 % (never black)" "" "SIMPLEOS_BACKLIGHT=$bl" "" \
    'grep -q "SetBrightness ssu backlight intel_backlight 50\$" $S/busctl'
hcase "$OSD brightness up" "without a backlight -> hint" "" "SIMPLEOS_BACKLIGHT=$wt/none" "" \
    'grep -q "brightness can.t be changed here" $S/notify && [ ! -e $S/busctl ]'
echo 500 > "$bl/intel_backlight/brightness"
hcase "$OSD brightness get" "slider: current value in %" "" "SIMPLEOS_BACKLIGHT=$bl" "" '[ "$(cat $S/out)" = 50 ]'
hcase "$OSD brightness get" "slider: no backlight -> unsupported" "" "SIMPLEOS_BACKLIGHT=$wt/none" "" '[ "$(cat $S/out)" = unsupported ]'
hcase "$OSD brightness set 80" "slider: 80 % via logind, no on-screen display" "" "SIMPLEOS_BACKLIGHT=$bl" "" \
    'grep -q "SetBrightness ssu backlight intel_backlight 800\$" $S/busctl && [ ! -e $S/notify ]'
hcase "$OSD brightness set 0" "slider: never black (5 %)" "" "SIMPLEOS_BACKLIGHT=$bl" "" \
    'grep -q "SetBrightness ssu backlight intel_backlight 50\$" $S/busctl'
check "simpleos-osd: 'set' without a number accepted" "! env -i HOME=$wt/home PATH=$wt/mock:$wt/sys SIMPLEOS_BACKLIGHT=$bl $wt/sys/sh $OSD brightness set abc >/dev/null 2>&1"
rm -rf "${bl:?}" "$wt/mock/pactl" "$wt/mock/busctl"
[ -e "$wt/pactl.keep" ] && mv "$wt/pactl.keep" "$wt/mock/pactl"
for home in /etc/skel /home/simple; do
    rc=$home/.config/openbox/rc.xml
    for kc in 'XF86AudioRaiseVolume|/usr/local/bin/simpleos-osd volume up' 'XF86AudioLowerVolume|/usr/local/bin/simpleos-osd volume down' \
              'XF86AudioMute|/usr/local/bin/simpleos-osd volume mute' 'XF86MonBrightnessUp|/usr/local/bin/simpleos-osd brightness up' \
              'XF86MonBrightnessDown|/usr/local/bin/simpleos-osd brightness down'; do
        check "rc.xml: ${kc%%|*} does not start '${kc#*|}' in $home" \
              "grep -A1 'keybind key=\"${kc%%|*}\"' '$rc' | grep -qF '<command>${kc#*|}</command>'"
    done
    dr=$home/.config/dunst/dunstrc
    check "dunst: OSD rule/bar missing in $home" \
          "awk '/^\[simpleos-osd\]/,0' '$dr' | grep -q 'category = x-simpleos-osd' && awk '/^\[simpleos-osd\]/,0' '$dr' | grep -q 'history_ignore = yes' &&
           grep -q '^    progress_bar = true' '$dr' && grep -q '^    highlight = \"#89b4fa\"' '$dr' && ! grep -q 'progress_bar_corner_radius' '$dr'"
done
check "xfce4-power-manager handles the brightness keys itself (twice with simpleos-osd)" \
      "python3 -c 'import sys, xml.etree.ElementTree as E; r = E.parse(sys.argv[1]).getroot()
for k in (\"handle-brightness-keys\", \"show-brightness-popup\"):
    p = r.find(\"./property[@name=\x27xfce4-power-manager\x27]/property[@name=\x27%s\x27]\" % k); assert p is not None and p.get(\"value\") == \"false\", k' $XFPM"
# ---- Audio: use newly connected devices (Bluetooth, HDMI, USB) automatically; real-time priority (rtkit)
check "PipeWire: automatic switching to new devices missing (module-switch-on-connect)" \
      "grep -q 'load-module.*module-switch-on-connect' /etc/pipewire/pipewire-pulse.conf.d/90-simpleos-switch-on-connect.conf"
check "PipeWire: module-switch-on-connect missing in pipewire-pulse" "grep -qa 'module-switch-on-connect' \$(ls /usr/lib/x86_64-linux-gnu/pipewire-0.3/libpipewire-module-protocol-pulse.so 2>/dev/null || echo /nonexistent)"

# ---- 6. Dynamic Wallpaper: light during the day, dark in the evening/night mode, coupled to simpleos-nightlight
wallpaper_mocks
mkdir -p "$wt/home/.config/pcmanfm/default" "$wt/files"; : > "$wt/files/photo & sun.png"   # the user's own wallpaper
DWC=$wt/home/.config/simpleos/wallpaper-schedule
DV="SIMPLEOS_NIGHTLIGHT=nlstatus SIMPLEOS_WALLPAPER=setwp"
rm -f "$DWC" "$wt/home/.cache/simpleos-wallpaper-schedule.state"
# the user's own wallpaper (remembered when turning on, restored when turning off)
printf '[*]\nwallpaper_mode=crop\nwallpaper=%s\n' "$wt/files/photo & sun.png" > "$wt/home/.config/pcmanfm/default/desktop-items-0.conf"
hcase "$DW --apply" "off: nothing" "" "$DV SIMPLEOS_HOUR=22" "" '[ ! -e $S/wp ]'
hcase "$DW --on" "noon: light wallpaper, the previous one remembered" "" "$DV SIMPLEOS_HOUR=12" "" \
    'grep -qx "'"$DAYWP"'" $S/wp && grep -qF "previous=\"'"$wt"'/files/photo & sun.png\"" '"$DWC"
hcase "$DW --apply" "evening: dark wallpaper" "" "$DV SIMPLEOS_HOUR=22" "" 'grep -qx "'"$NIGHTWP"'" $S/wp'
hcase "$DW --apply" "unchanged: not set again" "" "$DV SIMPLEOS_HOUR=23" "" '[ ! -e $S/wp ]'
hcase "$DW --apply" "night mode on at noon: dark" "" "$DV SIMPLEOS_HOUR=12 NL_STATUS=on" "" '[ ! -e $S/wp ]'
hcase "$DW --apply" "morning, night mode off: light" "" "$DV SIMPLEOS_HOUR=07" "" 'grep -qx "'"$DAYWP"'" $S/wp'
hcase "$DW --apply" "night mode turned on: dark right away" "" "$DV SIMPLEOS_HOUR=12 NL_STATUS=on" "" 'grep -qx "'"$NIGHTWP"'" $S/wp'
hcase "$DW --status" "status" "" "$DV SIMPLEOS_HOUR=12" "" '[ "$(cat $S/out)" = "on
day
theme=off" ]'
hcase "$DW --off" "off: previous picture back" "" "$DV" "" 'grep -qxF "'"$wt"'/files/photo & sun.png" $S/wp && grep -qx "mode=off" '"$DWC"
printf '#!/bin/sh\necho "schedule $*" >> "$WT/schedule"\n' > "$wt/mock/simpleos-wallpaper-schedule"
chmod 0755 "$wt/mock/simpleos-wallpaper-schedule"
rm -f "$wt/home/.config/simpleos/nightlight"
hcase "$NL --on" "night mode on takes the wallpaper along right away" "" "" "" 'grep -qx "schedule --apply" $S/schedule'
hcase "$NL --off" "night mode off takes the wallpaper along right away" "" "" "" 'grep -qx "schedule --apply" $S/schedule'
rm -f "$wt/mock/simpleos-wallpaper-schedule" "$wt/home/.config/simpleos/nightlight" "$DWC"
for f in "$DAYWP" "$NIGHTWP"; do
    check "wallpaper $f not 2560x1440" "python3 -c 'import struct,sys; d=open(sys.argv[1],\"rb\").read(24); assert d[:8]==b\"\\x89PNG\\r\\n\\x1a\\n\" and struct.unpack(\">II\", d[16:24])==(2560,1440)' $f 2>/dev/null"
done
check "day and night wallpaper identical" "! cmp -s $DAYWP $NIGHTWP"

