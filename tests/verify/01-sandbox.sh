# Sandbox of the tests from part 20 on (#222): every part starts with "new_sandbox" (and, from part 25 on, with
# "helper_mocks"), so it gets its own $wt and its own dummies – a dummy one part changes or adds stays in that part,
# and each part runs on its own (tools/verify-local.sh --part NN).
#   $wt/sys  = only the system tools the scripts may use (sleep as a dummy), $wt/mock = the dummies below,
#   $wt/home = an empty home, $S = $wt/st, the results of one case.
# new_sandbox: dummies for nmcli, ip, rofi, notify-send, nm-connection-editor. NET chooses the network:
#   eth (cable connected) | eth-down (cable unplugged, connecting works) | eth-fail (connecting fails)
#   offline (no network hardware) | wifi (connected to "Home"; "Office" WPA2, "Cafe" open)
#   wifi-down (Wi-Fi present, not connected) | wifi-eth (online via cable, Wi-Fi free) | wifi-off | wifi-empty
# ROFI=broken (never starts) | grab (first start: keyboard cannot be grabbed). ROFI_AT="TEXT:grab|running|hang|broken|
# last": only the start whose arguments contain TEXT (grab, running – "Rofi is already running": once; hang: answers the
# first row after 30 s; last: answers its last row, the text – for rows PICKS can't name). PICKS = Rofi answers in
# order ("-" = Esc). Results in $S: calls (nmcli calls), notify, rofi.N (menu rows), out, editor
# Programs and loaders that several parts test
P=/usr/local/bin/simpleos-powermenu
USB=/usr/local/bin/simpleos-usb-notify
W=/usr/local/bin/simpleos-wifi
WIZ=/usr/local/bin/simpleos-welcome-wizard
WZ="$PYLOAD; w = load('w', '$WIZ')"
NL=/usr/local/bin/simpleos-nightlight
SNAP="--output Virtual-1 --mode 1920x1080 --rate 60.00 --pos 0x0 --primary"
CC=/usr/local/bin/simpleos-control-center
# its window (GTK), moved out of main() (#200): every module of simpleos/cc – a list of files, used unquoted
CCUI="$(echo /usr/local/lib/simpleos/python/simpleos/cc/*.py /usr/local/lib/simpleos/python/simpleos/cc/pages/*.py)"
SC=/usr/local/bin/simpleos-software-center
SCW=/usr/local/lib/simpleos/python/simpleos/sc_window.py   # its window (GTK, #217)
CCL="$PYLOAD; c = load('c', '$CC')"
SSU=/usr/local/sbin/simpleos-system-setup
XFPM=/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xfce4-power-manager.xml
DW=/usr/local/bin/simpleos-wallpaper-schedule
# A Control Center / Software Center function with the dummies (results in $S, errors in $S/err)
ccpy() { rm -rf "${S:?}"; mkdir -p "$S"; $ENV -i HOME="$wt/home" WT="$S" SIMPLEOS_BT_SYS="$wt/bt" PATH="$wt/mock:$wt/py:$wt/sys" "$@" 2>"$S/err"; }
ENV=$(command -v env)
new_sandbox() {
    wt=$(mktemp -d)
    S=$wt/st
    mkdir -p "$wt/sys" "$wt/mock" "$wt/home"
    for t in sh bash awk sed grep sort cut mktemp mv cat rm mkdir wc touch date head timeout hostname tr env; do
        p=$(command -v "$t") || continue
        [ "$t" = mktemp ] && p=$MKTEMP_BIN   # (in this hook mktemp is a function, 00-head.sh)
        ln -s "$p" "$wt/sys/$t"
    done
    printf '#!/bin/sh\nexit 0\n' > "$wt/sys/sleep"
    mkdir -p "$wt/py" && ln -s "$(command -v python3)" "$wt/py/python3"   # $wt/py: only python3, no real nmcli
    cat > "$wt/mock/nmcli" <<'MOCK'
#!/bin/sh
echo "nmcli $*" >> "$WT/calls"
echo "${LC_ALL:-unset}" >> "$WT/nmcli-locale"
# the password is read from stdin with --ask (never from the command line)
case "$*" in *--ask*) cat > "$WT/stdin-pw" ;; esac
case "$*" in
    "-t -f DEVICE,TYPE,STATE,CONNECTION device")
        case "$NET" in
            wifi) printf 'wlan0:wifi:connected:Home\neth0:ethernet:unavailable:\n' ;;
            wifi-eth) printf 'eth0:ethernet:connected:Wired connection 1\nwlan0:wifi:disconnected:\n' ;;
            wifi-*) printf 'wlan0:wifi:disconnected:\neth0:ethernet:unavailable:\n' ;;
            eth) echo "eth0:ethernet:connected:Wired connection 1" ;;
            eth-*) [ -e "$WT/eth-up" ] && echo "eth0:ethernet:connected:Wired connection 1" || echo "eth0:ethernet:unavailable:" ;;
        esac ;;
    "radio wifi") if [ "$NET" = wifi-off ] && [ ! -e "$WT/radio-on" ]; then echo disabled; else echo enabled; fi ;;
    "radio wifi on") touch "$WT/radio-on" ;;
    *"device wifi list"*)
        case "$NET" in
            wifi-empty) ;;
            wifi) printf '*:80:WPA2:Home\n :60:WPA2:Office\n :30::Cafe\n' ;;
            *) printf ' :80:WPA2:Home\n :60:WPA2:Office\n :30::Cafe\n' ;;
        esac ;;
    # saved profiles (#228): Home (Wi-Fi), a VPN that happens to be called "Office", "Cafe: Guest" (a ":" in the
    # name), and the profile a "device wifi connect … name X" just created
    "-t --escape no -f UUID,TYPE,NAME connection show")
        printf 'uuid-home:802-11-wireless:Home\nuuid-vpn:vpn:Office\nuuid-cafe:802-11-wireless:Cafe: Guest\n'
        [ -s "$WT/newprofile" ] && echo "uuid-new:802-11-wireless:$(cat "$WT/newprofile")" ;;
    *"connection modify"*) touch "$WT/modified" ;;
    *"connection up"*) [ "$UPFAIL" = 1 ] && [ ! -e "$WT/modified" ] && { echo "Error: Secrets were required" >&2; exit 4; } ;;
    *"device connect eth0"*) [ "$NET" = eth-fail ] && { echo "Error: no carrier" >&2; exit 4; }; touch "$WT/eth-up" ;;
    *"device wifi connect"*)
        case "$*" in *" name "*) echo "${*##* name }" > "$WT/newprofile" ;; esac
        [ "$BADPW" = 1 ] && { echo "Error: Secrets were required" >&2; exit 4; } ;;
esac
exit 0
MOCK
    cat > "$wt/mock/ip" <<'MOCK'
#!/bin/sh
case "$*" in
    *"route show default"*)
        # ROUTES=multi: a simulated extra network + Wi-Fi + cable – the lowest metric (cable, 100) must win
        if [ "$ROUTES" = multi ]; then
            printf 'default via 10.0.3.1 dev virbr9 metric 700\ndefault via 192.168.0.1 dev wlan0 proto dhcp metric 600\ndefault via 10.0.2.2 dev eth0 proto dhcp metric 100\n'
            exit 0
        fi
        case "$NET" in eth|wifi-eth) echo "default via 10.0.2.2 dev eth0" ;; wifi) echo "default via 192.168.0.1 dev wlan0" ;; esac ;;
    *"addr show dev wlan0"*) [ "$NET" = wifi ] && echo "3: wlan0    inet 192.168.0.5/24 scope global wlan0" ;;
    *"addr show dev eth0"*)
        { [ "$NET" = eth ] || [ "$NET" = wifi-eth ] || [ -e "$WT/eth-up" ]; } && echo "2: eth0    inet 10.0.2.15/24 scope global eth0" ;;
esac
exit 0
MOCK
    cat > "$wt/mock/rofi" <<'MOCK'
#!/bin/sh
[ "$ROFI" = broken ] && { echo "Cannot open display" >&2; exit 1; }
if [ "$ROFI" = grab ] && [ ! -e "$WT/grabbed" ]; then
    touch "$WT/grabbed"; echo "Failed to grab keyboard, even after 25 attempts." >&2; exit 1
fi
case "$*" in *"${ROFI_AT%:*}"*)
    case "${ROFI_AT:+${ROFI_AT##*:}}" in
        broken) echo "$*" >> "$WT/rofi.args"; echo "Cannot open display" >&2; exit 1 ;;
        hang) echo "$*" >> "$WT/rofi.args"   # answers "row 0" only after 30 s: a time limit must have ended it
              for s in /usr/bin/sleep /bin/sleep; do [ -x $s ] && { $s 30; echo 0; exit 0; }; done ;;
        grab) [ -e "$WT/grabbed" ] || { touch "$WT/grabbed"; echo "Failed to grab keyboard, even after 25 attempts." >&2; exit 1; } ;;
        running) [ -e "$WT/grabbed" ] || { touch "$WT/grabbed"; echo "Rofi is already running (lock file)." >&2; exit 1; } ;;
    esac ;;
esac
n=$(cat "$WT/n" 2>/dev/null || echo 0); echo $((n + 1)) > "$WT/n"
echo "$*" >> "$WT/rofi.args"
cat > "$WT/rofi.$n"
case "${ROFI_AT##*:}:$*" in "last:"*"${ROFI_AT%:*}"*) sed -n '$p' "$WT/rofi.$n"; exit 0 ;; esac   # (no tail in the sandbox)
set -- $PICKS
shift "$n" 2>/dev/null || exit 1
[ $# -gt 0 ] && [ "$1" != "-" ] || exit 1
echo "$1"
MOCK
    printf '#!/bin/sh\necho "$*" >> "$WT/notify"\n' > "$wt/mock/notify-send"
    printf '#!/bin/sh\ntouch "$WT/editor"\n' > "$wt/mock/nm-connection-editor"
    chmod 0755 "$wt/sys/sleep" "$wt/mock/"*
}
# helper_mocks: + power (systemctl, loginctl, dm-tool, openbox), apt-get, pkexec, file manager, and a notify-send that
# answers. NOTIFY_ACTION = clicked button of a notification (empty = dismissed), UPDATES = number of updates,
# PKEXEC_RC / POWER_RC = exit code of pkexec or systemctl/loginctl. Results in $S: power, pkexec, opened
helper_mocks() {
    cat > "$wt/mock/notify-send" <<'MOCK'
#!/bin/sh
echo "$*" >> "$WT/notify"
case " $* " in *" -A "*)
    [ -d "/tmp/simpleos-update.$(id -u).lock" ] && echo "$*" >> "$WT/lockheld"
    [ -n "$NOTIFY_ACTION" ] && echo "$NOTIFY_ACTION" ;;
esac
exit 0
MOCK
    for m in systemctl loginctl; do
        # NOASK_RC: the answer without a password prompt (--no-ask-password, simpleos-power --restart, #167)
        printf '#!/bin/sh\necho "%s $*" >> "$WT/power"\ncase "$1" in --no-ask-password) exit ${NOASK_RC:-${POWER_RC:-0}} ;; esac\nexit ${POWER_RC:-0}\n' "$m" > "$wt/mock/$m"
    done
    printf '#!/bin/sh\necho "dm-tool $*" >> "$WT/power"\nexit ${DMTOOL_RC:-0}\n' > "$wt/mock/dm-tool"
    printf '#!/bin/sh\necho "openbox $*" >> "$WT/power"\n' > "$wt/mock/openbox"
    printf '#!/bin/sh\necho "$*" >> "$WT/pkexec"\n[ -n "$PKEXEC_OUT" ] && echo "$PKEXEC_OUT" | tr "_|" " \\n"\n[ -n "$PKEXEC_ERR" ] && echo "$PKEXEC_ERR" | tr _ " " >&2\nexit ${PKEXEC_RC:-0}\n' > "$wt/mock/pkexec"
    printf '#!/bin/sh\necho "thunar $*" > "$WT/opened"\n' > "$wt/mock/thunar"
    printf '#!/bin/sh\necho "xdg-open $*" > "$WT/opened"\n' > "$wt/mock/xdg-open"
    # apt-get -s: UPDATES packages with a new version (+ a new kernel package that does not count); NEEDREMOVE=1: one
    # more update would only work by removing a package -> does not count (the helper does not install it)
    cat > "$wt/mock/apt-get" <<'MOCK'
#!/bin/sh
case "$*" in "-s full-upgrade"|"-s upgrade --with-new-pkgs") ;; *) exit 0 ;; esac
[ "$APTFAIL" = 1 ] && { echo "E: Unmet dependencies. Try 'apt --fix-broken install'" >&2; exit 100; }
i=0
for p in firefox-esr libc6 openssl tzdata linux-image-amd64 curl; do
    [ "$i" -lt "${UPDATES:-0}" ] || break
    echo "Inst $p [1.0] (1.1 Debian-Security:12/stable-security [amd64])"
    i=$((i + 1))
done
[ "${UPDATES:-0}" -gt 0 ] && echo "Inst linux-image-6.12.122+deb13-amd64 (6.12.122-1 Debian-Security:13/stable-security [amd64])"
[ "$NEWEDITION" = 1 ] && echo "Inst simpleos [1.0.7] (1.1+20261107120000 Simple OS:./ [all])"
if [ "$*" = "-s full-upgrade" ] && [ "$NEEDREMOVE" = 1 ]; then
    echo "Inst firmware-misc-nonfree [1] (2 Debian:13.8/stable [all])"; echo "Remv firmware-old [1]"
fi
exit 0
MOCK
    chmod 0755 "$wt/mock/"*
    for t in id tr date; do [ -e "$wt/sys/$t" ] || ln -s "$(command -v $t)" "$wt/sys/$t"; done
}
# Menu row N (from 1) of Rofi call M without icons: row M N
# Remove icons (FontAwesome spans), reduce the other markup (<b>, quiet additions) to its text
row() { sed -n "${2}p" "$S/rofi.$1" | sed "s/<span font_desc=[^>]*>[^<]*<\/span>//g; s/<[^>]*>//g; s/^ *//; s/ *\$//"; }
# hcase "script arguments…" description "missing dummies" "variables" "PICKS" "condition (in $S)"
hcase() {
    rm -rf "${wt:?}/run" "${S:?}"
    mkdir -p "$wt/run" "$S"
    for m in "$wt/mock/"*; do
        case " $3 " in *" ${m##*/} "*) ;; *) ln -s "$m" "$wt/run/" ;; esac
    done
    rc=0
    # shellcheck disable=SC2086
    $ENV -i HOME="$wt/home" WT="$S" SIMPLEOS_BT_SYS="$wt/bt" PATH="$wt/run:$wt/sys${HPY:+:$wt/py}" $4 PICKS="$5" "$wt/sys/sh" $1 >"$S/out" 2>&1 || rc=$?
    check "${1%% *} [$2]: exit code $rc instead of 0" "[ $rc -eq 0 ]"
    check "${1%% *} [$2]" "$6"
}
# The keyboard shortcut overview as it shows (#259): help_rows LANG FILE [PROGRAM] writes its Rofi rows to FILE and
# the Rofi arguments to FILE.args – PROGRAM: simpleos-help (default) or its old name simpleos-keybindings
help_rows() {
    rm -rf "${S:?}"; mkdir -p "$S"
    $ENV -i HOME="$wt/home" WT="$S" PATH="$wt/mock:$wt/sys" LANG="$1" PICKS=- \
        "$wt/sys/sh" "${3:-/usr/local/bin/simpleos-help}" >/dev/null 2>&1
    cat "$S/rofi.0" > "$2" 2>/dev/null || :; cat "$S/rofi.args" > "$2.args" 2>/dev/null || :
}
# de_mock: a gettext that marks the texts that go through it ("de:Volume") – for cases with $DE as variable: a fixed
# English text shows up without the mark, whether or not the image has its translation. rm $wt/mock/gettext ends it
DE="LANG=de_DE.UTF-8"
de_mock() { printf '#!/bin/sh\nfor a; do t=$a; done\nprintf "de:%%s" "$t"\n' > "$wt/mock/gettext"; chmod 0755 "$wt/mock/gettext"; }
# wait up to 2 s for file $1 (a dummy a script started in the background writes it)
waitfor() { for _ in 1 2 3 4 5 6 7 8 9 10; do [ -e "$1" ] && return 0; sleep 0.2; done; return 1; }
clip_mocks() {
    # maim: writes the file (last argument); MAIM_RC/MAIM_ERR simulate errors or a cancelled selection
    cat > "$wt/mock/maim" <<'MOCK'
#!/bin/sh
echo "maim $*" >> "$WT/maim"
[ -n "$MAIM_ERR" ] && echo "$MAIM_ERR" >&2
[ "${MAIM_RC:-0}" -eq 0 ] || exit "$MAIM_RC"
for a; do f=$a; done
echo PNG > "$f"
MOCK
    # xclip: log the call, text from stdin (clipboard history) to xclip.in
    cat > "$wt/mock/xclip" <<'MOCK'
#!/bin/sh
echo "xclip $*" >> "$WT/xclip"
case " $* " in *" -i "*) ;; *) cat > "$WT/xclip.in" ;; esac
exit 0
MOCK
    chmod 0755 "$wt/mock/maim" "$wt/mock/xclip"
}
# Dynamic Wallpaper (parts 75, 80): nlstatus = simpleos-nightlight --status (NL_STATUS), setwp logs the picture in $S/wp
wallpaper_mocks() {
    printf '#!/bin/sh\necho "${NL_STATUS:-off}"\necho auto\necho 4000\n' > "$wt/mock/nlstatus"
    printf '#!/bin/sh\necho "$*" >> "$WT/wp"\n' > "$wt/mock/setwp"
    chmod 0755 "$wt/mock/nlstatus" "$wt/mock/setwp"
}
DAYWP=/usr/share/backgrounds/simpleos/wallpaper-day.png NIGHTWP=/usr/share/backgrounds/simpleos/wallpaper.png
# Sound, display and Bluetooth dummies (parts 30, 40; described where part 30 uses them)
sound_mocks() {
    cat > "$wt/mock/pactl" <<'MOCK'
#!/bin/sh
echo "pactl $*" >> "$WT/pactl"
def=$(cat "$WT/default-sink" 2>/dev/null || echo alsa_output.pci.analog-stereo)
case "$*" in
    "get-default-sink") echo "$def" ;;
    "get-sink-volume @DEFAULT_SINK@") echo "Volume: front-left: 32768 /  ${VOL:-50}% / -18.06 dB,   front-right: 32768 /  ${VOL:-50}% / -18.06 dB" ;;
    "get-sink-mute @DEFAULT_SINK@") if [ "$MUTED" = 1 ]; then echo "Mute: yes"; else echo "Mute: no"; fi ;;
    "list sinks")
        phones="not available"; [ "$PHONES" = 1 ] && phones="availability unknown"
        printf 'Sink #47\n\tState: RUNNING\n\tName: alsa_output.pci.analog-stereo\n\tDescription: Built-in Audio\n\tDriver: PipeWire\n'
        printf '\tPorts:\n\t\tanalog-output-speaker: Speakers (type: Speaker, priority: 10000, availability unknown)\n'
        printf '\t\tanalog-output-headphones: Headphones (type: Headphones, priority: 9900, %s)\n' "$phones"
        printf '\tActive Port: analog-output-speaker\n\tFormats:\n\t\tpcm\n'
        printf 'Sink #52\n\tState: SUSPENDED\n\tName: alsa_output.pci.hdmi-stereo\n\tDescription: HDMI Audio\n'
        printf '\tPorts:\n\t\thdmi-output-0: HDMI / DisplayPort (type: HDMI, priority: 5900, availability unknown)\n'
        printf '\tActive Port: hdmi-output-0\n'
        [ "$DUMMY" = 1 ] && printf 'Sink #60\n\tName: auto_null\n\tDescription: Dummy Output\n\tDriver: PipeWire\n'
        ;;
    "list short sink-inputs") printf '12\tp\tq\n13\tp\tq\n' ;;
    "set-default-sink "*) echo "$2" > "$WT/default-sink" ;;
esac
exit 0
MOCK
    printf '#!/bin/sh\ntouch "$WT/pavucontrol"\n' > "$wt/mock/pavucontrol"
    chmod 0755 "$wt/mock/pactl" "$wt/mock/pavucontrol"
}
display_mocks() {
    cat > "$wt/mock/xrandr" <<'MOCK'
#!/bin/sh
echo "xrandr $*" >> "$WT/xrandr"
case "$*" in --query|--current) ;; *) exit "${XRANDR_RC:-0}" ;; esac
echo "Screen 0: minimum 320 x 200, current 1920 x 1080, maximum 8192 x 8192"
if [ "$XR" = panel ]; then
    echo "eDP-1 connected primary 1920x1080+0+0 (normal left inverted right x axis y axis) 344mm x 194mm"
    printf '   1920x1080     60.00*+  59.97    59.96    48.00  \n   1280x720      60.00  \n'
    exit 0
fi
echo "Virtual-1 connected primary 1920x1080+0+0 (normal left inverted right x axis y axis) 0mm x 0mm"
printf '   1920x1080     60.00*+  50.00  \n   1280x720      60.00    50.00  \n'
if [ "$XR" = dual ]; then
    echo "HDMI-1 connected 1280x1024+1920+0 (normal left inverted right x axis y axis) 376mm x 301mm"
    printf '   1280x1024     60.02*+  75.02  \n   1280x720      60.00  \n'
else
    echo "HDMI-1 disconnected (normal left inverted right x axis y axis)"
fi
echo "Virtual-2 disconnected (normal left inverted right x axis y axis)"
MOCK
    printf '#!/bin/sh\ntouch "$WT/arandr"\n' > "$wt/mock/arandr"
    chmod 0755 "$wt/mock/xrandr" "$wt/mock/arandr"
}
bt_mocks() {
    mkdir -p "$wt/bt/hci0"   # /sys/class/bluetooth (SIMPLEOS_BT_SYS, set by hcase and ccpy)
    cat > "$wt/mock/bluetoothctl" <<'MOCK'
#!/bin/sh
[ "$1" = --timeout ] && shift 2
echo "bluetoothctl $*" >> "$WT/bt"
case "$*" in
    list) [ "$BT" = none ] || echo "Controller 00:11:22:33:44:55 simple [default]" ;;
    show) if [ "$BT_OFF" = 1 ] && [ ! -e "$WT/bt-on" ]; then echo "	Powered: no"; else echo "	Powered: yes"; fi ;;
    "power on") if [ "$BT_BLOCKED" = 1 ] && [ ! -e "$WT/unblocked" ]; then echo "Failed to set power on: org.bluez.Error.Blocked"; exit 1; fi
                touch "$WT/bt-on"; echo "Changing power on succeeded" ;;
    "power off") echo "Changing power off succeeded" ;;
    "devices Paired") printf 'Device AA:00:00:00:00:01 WH-1000XM4\nDevice AA:00:00:00:00:02 MX Master\n' ;;
    devices) printf 'Device AA:00:00:00:00:01 WH-1000XM4\nDevice AA:00:00:00:00:02 MX Master\nDevice AA:00:00:00:00:03 Xbox Controller\nDevice AA:00:00:00:00:04 AA-00-00-00-00-04\n' ;;
    "info AA:00:00:00:00:01") printf '\tIcon: audio-headset\n\tPaired: yes\n\tConnected: yes\n\tBattery Percentage: 0x50 (80)\n' ;;
    "info AA:00:00:00:00:02") printf '\tIcon: input-mouse\n\tPaired: yes\n\tConnected: no\n' ;;
    "info AA:00:00:00:00:03") printf '\tIcon: input-gaming\n\tPaired: no\n\tConnected: no\n' ;;
    "info "*) printf '\tPaired: no\n\tConnected: no\n' ;;
    "connect "*) [ "$BT_FAIL" = 1 ] && { echo "Failed to connect: org.bluez.Error.Failed"; exit 1; }; echo "Connection successful" ;;
    "disconnect "*) echo "Successful disconnected" ;;
    "remove "*) echo "Device has been removed" ;;
    "pair "*) echo "Pairing successful" ;;
    "trust "*) echo "Changing trust succeeded" ;;
esac
exit 0
MOCK
    printf '#!/bin/sh\ntouch "$WT/blueman"\n' > "$wt/mock/blueman-manager"
    # rfkill lives in /usr/sbin, which a normal user's PATH lacks: the tools must find it anyway (the mock sits in /usr/sbin's place)
    mkdir -p "$wt/sbin"
    printf '#!/bin/sh\necho "rfkill $*" >> "$WT/rfkill"\ntouch "$WT/unblocked"\n' > "$wt/sbin/rfkill"
    chmod 0755 "$wt/mock/bluetoothctl" "$wt/mock/blueman-manager" "$wt/sbin/rfkill"
}
