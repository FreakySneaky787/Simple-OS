# Sandbox of the tests from part 20 on (#222): every part starts with "new_sandbox" (and, from part 25 on, with
# "helper_mocks"), so it gets its own $wt and its own dummies – a dummy one part changes or adds stays in that part,
# and each part runs on its own (tools/verify-local.sh --part NN).
#   $wt/sys  = only the system tools the scripts may use (sleep as a dummy), $wt/mock = the dummies below,
#   $wt/home = an empty home, $S = $wt/st, the results of one case.
# new_sandbox: dummies for nmcli, ip, rofi, notify-send, nm-connection-editor. NET chooses the network:
#   eth (cable connected) | eth-down (cable unplugged, connecting works) | eth-fail (connecting fails)
#   offline (no network hardware) | wifi (connected to "Home"; "Office" WPA2, "Cafe" open)
#   wifi-down (Wi-Fi present, not connected) | wifi-eth (online via cable, Wi-Fi free) | wifi-off | wifi-empty
# ROFI=broken (never starts) | grab (first start: keyboard cannot be grabbed). PICKS = Rofi answers in
# order ("-" = Esc). Results in $S: calls (nmcli calls), notify, rofi.N (menu rows), out, editor
ENV=$(command -v env)
new_sandbox() {
    wt=$(mktemp -d)
    S=$wt/st
    mkdir -p "$wt/sys" "$wt/mock" "$wt/home"
    for t in sh bash awk sed grep sort cut mktemp cat rm mkdir wc touch date head timeout hostname tr env; do
        p=$(command -v "$t") || continue
        [ "$t" = mktemp ] && p=$MKTEMP_BIN   # (in this hook mktemp is a function, 00-head.sh)
        ln -s "$p" "$wt/sys/$t"
    done
    printf '#!/bin/sh\nexit 0\n' > "$wt/sys/sleep"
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
    "-t -f NAME connection show") echo "Home" ;;
    *"connection modify"*) touch "$WT/modified" ;;
    *"connection up"*) [ "$UPFAIL" = 1 ] && [ ! -e "$WT/modified" ] && { echo "Error: Secrets were required" >&2; exit 4; } ;;
    *"device connect eth0"*) [ "$NET" = eth-fail ] && { echo "Error: no carrier" >&2; exit 4; }; touch "$WT/eth-up" ;;
    *"device wifi connect"*) [ "$BADPW" = 1 ] && { echo "Error: Secrets were required" >&2; exit 4; } ;;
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
n=$(cat "$WT/n" 2>/dev/null || echo 0); echo $((n + 1)) > "$WT/n"
echo "$*" >> "$WT/rofi.args"
cat > "$WT/rofi.$n"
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
    printf '#!/bin/sh\necho "dm-tool $*" >> "$WT/power"\n' > "$wt/mock/dm-tool"
    printf '#!/bin/sh\necho "openbox $*" >> "$WT/power"\n' > "$wt/mock/openbox"
    printf '#!/bin/sh\necho "$*" >> "$WT/pkexec"\n[ -n "$PKEXEC_OUT" ] && echo "$PKEXEC_OUT" | tr _ " "\n[ -n "$PKEXEC_ERR" ] && echo "$PKEXEC_ERR" | tr _ " " >&2\nexit ${PKEXEC_RC:-0}\n' > "$wt/mock/pkexec"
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
[ "${UPDATES:-0}" -gt 0 ] && echo "Inst linux-image-6.12.57+deb12-amd64 (6.12.57 Debian Backports [amd64])"
[ "$NEWEDITION" = 1 ] && echo "Inst simpleos [1.0.7] (1.1+20261107120000 Simple OS:./ [all])"
if [ "$*" = "-s full-upgrade" ] && [ "$NEEDREMOVE" = 1 ]; then
    echo "Inst firmware-misc-nonfree [1] (2 Debian Backports [all])"; echo "Remv firmware-old [1]"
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
    $ENV -i HOME="$wt/home" WT="$S" PATH="$wt/run:$wt/sys${HPY:+:$wt/py}" $4 PICKS="$5" "$wt/sys/sh" $1 >"$S/out" 2>&1 || rc=$?
    check "${1%% *} [$2]: exit code $rc instead of 0" "[ $rc -eq 0 ]"
    check "${1%% *} [$2]" "$6"
}
# wait up to 2 s for file $1 (a dummy a script started in the background writes it)
waitfor() { for _ in 1 2 3 4 5 6 7 8 9 10; do [ -e "$1" ] && return 0; sleep 0.2; done; return 1; }
