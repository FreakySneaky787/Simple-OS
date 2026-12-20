# Menu: slim, all settings under "Settings"; raw/duplicate tools hidden in the launcher
for home in /etc/skel /home/simple; do
    menu=$home/.config/openbox/menu.xml
    check "menu.xml: XML invalid in $home" "python3 -c 'import sys, xml.dom.minidom as m; m.parse(sys.argv[1])' '$menu' 2>/dev/null"
    check "menu.xml: Settings category missing in $home" "grep -q '<menu id=\"simpleos-settings\" label=\"Settings\"' '$menu'"
    # 1.0.5: every Settings entry opens its Control Center page (one window to learn instead of a mix of flyouts)
    for cmd in '/usr/local/bin/simpleos-control-center display' '/usr/local/bin/simpleos-control-center sound' \
               '/usr/local/bin/simpleos-control-center wifi' '/usr/local/bin/simpleos-control-center appearance' \
               '/usr/local/bin/simpleos-control-center printers' '/usr/local/bin/simpleos-control-center apps' \
               simpleos-netinfo simpleos-welcome-wizard /usr/local/bin/simpleos-whats-new \
               /usr/local/bin/simpleos-powermenu /usr/local/bin/simpleos-help /usr/local/bin/simpleos-update \
               /usr/local/bin/simpleos-camera; do
        check "menu.xml: '$cmd' missing in $home" "grep -qF '<command>$cmd</command>' '$menu'"
    done
    for cmd in obconf lxappearance arandr gnome-software nm-connection-editor; do
        check "menu.xml: '$cmd' still in the menu in $home" "! grep -qF '<command>$cmd</command>' '$menu'"
    done
    check "menu.xml: Reconfigure still in the menu in $home" "! grep -q 'name=\"Reconfigure\"' '$menu'"
    check "menu.xml: installer marker missing in $home" "grep -q 'simpleos-installer-begin' '$menu' && grep -q 'simpleos-installer-end' '$menu'"
done
for id in arandr lxappearance obconf tint2conf pcmanfm org.gnome.Software; do
    [ -f /usr/share/applications/$id.desktop ] || continue
    check "launcher: $id not hidden" "grep -qx 'NoDisplay=true' /usr/local/share/applications/$id.desktop"
done

# Taskbar: power button on the far right, tooltips, taskbar designer, keyboard shortcut overview
for home in /etc/skel /home/simple; do
    tint2rc=$home/.config/tint2/tint2rc
    check "tint2: panel_items does not end with the power button in $home" "grep -qE '^panel_items = P[A-Z]*P\$' '$tint2rc'"
    check "tint2: not exactly two buttons in $home" "[ \"\$(grep -cx 'button = new' '$tint2rc')\" -eq 2 ]"
    check "tint2: the power button does not start simpleos-powermenu in $home" "grep -qx 'button_lclick_command = /usr/local/bin/simpleos-powermenu' '$tint2rc'"
    check "tint2: power tooltip missing in $home" "grep -qx 'button_tooltip = Shut down / Restart (Super+X)' '$tint2rc'"
    check "tint2: app button tooltip missing in $home" "grep -qx 'button_tooltip = Apps (Super)' '$tint2rc'"
done
check "taskbar launcher missing" "grep -qx 'Exec=simpleos-taskbar-select' /usr/share/applications/simpleos-taskbar.desktop"
check "simpleos-taskbar-select: shell syntax error" "sh -n /usr/local/bin/simpleos-taskbar-select"
check "simpleos-theme does not pull the taskbar along (Match theme)" "grep -q 'simpleos-taskbar-select --apply' /usr/local/bin/simpleos-theme"
# Since 1.0.5 there is no "System" menu or Control Center page (Tools, System & Updates, Storage & Backups …)
check "help/docs: old paths 'Menu → System' / 'Control Center → System →' / 'Settings → Software Updates' (#80)" \
      "! grep -rqsE 'Menu → System|Control Center → System( →|\\)|,)|Settings → Software Updates|Tools → Updates ' /usr/local/bin /usr/local/sbin /usr/local/lib/simpleos"
# Designer on a copy of the skel configuration: changes end up in tint2rc, the defaults restore the
# original exactly, invalid values are rejected
tb=$(mktemp -d)
mkdir -p "$tb/.config/tint2"
cp /etc/skel/.config/tint2/tint2rc "$tb/.config/tint2/"
# a fixed, empty battery folder: the build machine (laptop) must not influence the result
# SIMPLEOS_DATE_FMT empty = the US date order of /etc/skel's tint2rc, whatever language the build runs in (#81)
TB="env -u DISPLAY HOME=$tb SIMPLEOS_POWER_SUPPLY=$tb/no-power-supply SIMPLEOS_DATE_FMT= /usr/local/bin/simpleos-taskbar-select"
check "designer: --set fails" "$TB --set position=top --set size=compact --set tasks=icons --set clock=off --set network=off >/dev/null 2>&1"
check "designer: position top not set" "grep -qx 'panel_position = top center horizontal' '$tb/.config/tint2/tint2rc'"
check "designer: clock/network not hidden" "grep -qx 'panel_items = PTEESP' '$tb/.config/tint2/tint2rc'"
check "designer: icons only not set" "grep -qx 'task_text = 0' '$tb/.config/tint2/tint2rc'"
check "designer: invalid value not rejected" "! $TB --set style=evil >/dev/null 2>&1"
check "designer: reset does not restore the default" "$TB --set position=bottom --set size=full --set tasks=text --set style=dark --set network=on --set clock=on >/dev/null 2>&1 && cmp -s /etc/skel/.config/tint2/tint2rc '$tb/.config/tint2/tint2rc'"
check "designer: German clock date still in US order ('Di, Okt 20', #81)" \
      "env -u DISPLAY HOME=$tb SIMPLEOS_POWER_SUPPLY=$tb/no-power-supply LANG=de_DE.UTF-8 SIMPLEOS_DATE_FMT='%a %-d. %b %H:%M:%S %Z %Y' SIMPLEOS_D_FMT=%d.%m.%Y \
           /usr/local/bin/simpleos-taskbar-select --apply >/dev/null 2>&1 &&
       grep -qx 'time2_format = %a, %-d. %b' '$tb/.config/tint2/tint2rc' && grep -qx 'clock_tooltip = %A, %-d. %B %Y' '$tb/.config/tint2/tint2rc' &&
       grep -qx 'time1_format = %H:%M' '$tb/.config/tint2/tint2rc'"
rm -rf "${tb:?}"

# Sound icon (1.1.1, #104): --panel prints one line of markup (no sound server in the build: the dimmed "off" icon);
# an older tint2rc without the block gets exactly one, also after several --apply; migration 110 for changed files
check "simpleos-volume --panel: no taskbar line" \
      "SIMPLEOS_VOLUME_ONCE=1 /usr/local/bin/simpleos-volume --panel 2>/dev/null | grep -q \"^<span font_desc='FontAwesome 12'\""
tb=$(mktemp -d)
mkdir -p "$tb/.config/tint2"
awk '/^#---- Sound \(/ { s = 1 } s { if (/^#---- Sound End/) { s = 0; e = 1 } next } e { e = 0; if ($0 == "") next } { print }' \
    /etc/skel/.config/tint2/tint2rc | sed 's/^panel_items = .*/panel_items = PTEESCP/' > "$tb/.config/tint2/tint2rc"
check "taskbar: the sound block is not added to an older tint2rc (exactly once, after two --apply)" \
      "! grep -q 'simpleos-volume --panel' '$tb/.config/tint2/tint2rc' &&
       env -u DISPLAY HOME=$tb SIMPLEOS_POWER_SUPPLY=$tb/no-power-supply SIMPLEOS_DATE_FMT= /usr/local/bin/simpleos-taskbar-select --apply >/dev/null 2>&1 &&
       env -u DISPLAY HOME=$tb SIMPLEOS_POWER_SUPPLY=$tb/no-power-supply SIMPLEOS_DATE_FMT= /usr/local/bin/simpleos-taskbar-select --apply >/dev/null 2>&1 &&
       [ \$(grep -cx 'execp_command = /usr/local/bin/simpleos-volume --panel' '$tb/.config/tint2/tint2rc') -eq 1 ] &&
       grep -qx 'panel_items = PTEEESCP' '$tb/.config/tint2/tint2rc' && cmp -s /etc/skel/.config/tint2/tint2rc '$tb/.config/tint2/tint2rc'"
# #262: the blocks come from /usr/share/simpleos/tint2 – without them --apply stops before it touches the file (it
# would drop the Do Not Disturb and sound icons)
sed -i 's/^panel_size = .*/panel_size = 100% 33/' "$tb/.config/tint2/tint2rc"; cp "$tb/.config/tint2/tint2rc" "$tb/before"
check "taskbar: --apply without its block files changes the tint2rc anyway (#262)" \
      "[ -s /usr/share/simpleos/tint2/dnd.block ] && [ -s /usr/share/simpleos/tint2/sound.block ] && [ -s /usr/share/simpleos/tint2/live-badge.block ] &&
       ! env -u DISPLAY HOME=$tb SIMPLEOS_TINT2_BLOCKS=$tb/none SIMPLEOS_POWER_SUPPLY=$tb/no-power-supply SIMPLEOS_DATE_FMT= /usr/local/bin/simpleos-taskbar-select --apply >/dev/null 2>&1 &&
       cmp -s '$tb/before' '$tb/.config/tint2/tint2rc'"
rm -rf "${tb:?}"
MIG11=/usr/share/simpleos/edition/migrations/user/110-menus-and-sound-icon
mt=$(mktemp -d)
mkdir -p "$mt/c/openbox"
sed 's|<hideDelay>1500</hideDelay>|<hideDelay>200</hideDelay>|' /etc/skel/.config/openbox/rc.xml > "$mt/c/openbox/rc.xml"
{ cat /etc/skel/.config/openbox/autostart; echo 'volumeicon &'; echo '# own line'; } > "$mt/c/openbox/autostart"
check "migration 110: old hideDelay/volumeicon not changed, or own lines lost (#104)" \
      "[ -x $MIG11 ] && env -i HOME=$mt XDG_CONFIG_HOME=$mt/c PATH=/usr/bin:/bin sh $MIG11 &&
       grep -q '<hideDelay>1500</hideDelay>' $mt/c/openbox/rc.xml && ! grep -qx 'volumeicon &' $mt/c/openbox/autostart &&
       grep -qx '# own line' $mt/c/openbox/autostart && cmp -s /etc/skel/.config/openbox/rc.xml $mt/c/openbox/rc.xml"
sed -i 's|<hideDelay>1500</hideDelay>|<hideDelay>700</hideDelay>|' "$mt/c/openbox/rc.xml"
check "migration 110: a hideDelay chosen by the user is overwritten" \
      "env -i HOME=$mt XDG_CONFIG_HOME=$mt/c PATH=/usr/bin:/bin sh $MIG11 && grep -q '<hideDelay>700</hideDelay>' $mt/c/openbox/rc.xml"
rm -rf "${mt:?}"
# #116: no empty photo file; Language & Region hands the helper Debian's own spelling of LANG
# (#116: an empty picture is no photo – the camera's GUI self-test in part 45 tries one, with videotestsrc)
check "Language & Region: LANG not mapped to its SUPPORTED name before the helper (#116)" "python3 -c \"$CCL
names = ['de_DE.UTF-8', 'en_US.UTF-8', 'fr_FR.UTF-8']
assert c.locale_args('de_DE.utf8', 'de_DE.utf8', names) == ['--locale', 'de_DE.UTF-8'], c.locale_args('de_DE.utf8', 'de_DE.utf8', names)
assert c.locale_args('de_DE.utf8', 'C.UTF-8', names) == ['--locale', 'de_DE.UTF-8', '--formats', 'en_US.UTF-8']
assert c.locale_args('fr_FR.UTF-8', 'de_DE.UTF-8', names) == ['--locale', 'fr_FR.UTF-8', '--formats', 'de_DE.UTF-8']\""

# Network: nm-applet in the tray (left click = Wi-Fi list), Rofi menu (status, Wi-Fi networks, details), password via Rofi,
# nmcli; no terminals/TUI (nmtui)
check "package network-manager-gnome (nm-applet) not installed" "dpkg-query -W -f='\${Status}' network-manager-gnome 2>/dev/null | grep -q 'install ok installed'"
for home in /etc/skel /home/simple; do
    check "autostart: nm-applet missing in $home" "grep -qx 'nm-applet &' '$home/.config/openbox/autostart'"
done
check "simpleos-wifi: syntax error (dash)" "sh -n $W"
check "simpleos-wifi: syntax error (bash)" "bash -n $W"
check "simpleos-wifi: set -e/-u (aborts silently)" "! grep -qE '^[[:space:]]*set -[a-z]*[eu]' $W"
check "simpleos-wifi: does not use nmcli wifi list" "grep -q 'device wifi list' $W"
check "simpleos-wifi: no password prompt" "grep -q 'rofi -dmenu -password' $W"
check "simpleos-wifi: does not check rofi/nmcli" "grep -q 'command -v rofi' $W && grep -q 'command -v nmcli' $W"
check "simpleos-wifi: nm-connection-editor without a check" "grep -q 'command -v nm-connection-editor' $W"
check "simpleos-wifi: starts a terminal (only Rofi/GUI allowed)" "! grep -qE 'kitty|x-terminal-emulator|xterm' $W"
# nmtui (terminal forms) no longer exists anywhere: own scripts, Welcome page, menus, taskbar,
# autostart, launchers
check "nmtui call in own scripts" "! grep -q nmtui /usr/local/bin/simpleos-* /usr/local/sbin/simpleos-*"
check "nmtui on the Welcome page" "! grep -q nmtui /usr/share/simpleos/welcome.html"
for home in /etc/skel /home/simple; do
    check "nmtui call in $home/.config (menu, taskbar, shortcuts)" "! grep -rqs nmtui '$home/.config'"
done
check "nmtui launcher in the app launcher" "! grep -lqs '^Exec=.*nmtui' /usr/share/applications/*.desktop /usr/local/share/applications/*.desktop"

# Simulate all click paths of simpleos-wifi – each must end with exit 0, and menus/notifications must not show
# interface names (wlan0, eth0, enp…). The sandbox and its dummies (NET, ROFI, PICKS): 01-sandbox.sh
new_sandbox
# The keyboard shortcut overview as it shows (#259: its rows, not its source)
for hl in en_US de_DE fr_FR; do help_rows $hl.UTF-8 "$wt/help-$hl"; done
check "keyboard shortcut overview without groups (headings as markup)" \
      "grep -q '^<b>── Apps ' $wt/help-en_US && grep -q -- '-markup-rows' $wt/help-en_US.args"
# Monospace list: every description starts in column 29 (#80: "Software Updates" / "Files: right-click" were off)
check "keyboard shortcut overview: a row is out of line" "python3 -c 'import sys
for f in sys.argv[1:]:
    rows = [l for l in open(f).read().split(\"\\n\") if l and not l.startswith(\"<b>\")]
    bad = [l for l in rows if not (len(l) > 28 and l[27] == \" \" and l[28] != \" \")]
    print(f, bad) if bad else None
    assert not bad and len(rows) >= 20, (f, len(rows))' $wt/help-en_US $wt/help-de_DE $wt/help-fr_FR"
check "keyboard shortcut overview: Super+N missing" "grep -q '^Super+N ' $wt/help-en_US"
help_rows en_US.UTF-8 "$wt/help-old" /usr/local/bin/simpleos-keybindings
check "simpleos-keybindings (old name) does not show the overview" "cmp -s $wt/help-old $wt/help-en_US && [ -s $wt/help-old ]"
check "keyboard shortcut overview: not in German / French" \
      "grep -q '^Super+B  *Webbrowser\$' $wt/help-de_DE && grep -q '^Super+B  *Navigateur web\$' $wt/help-fr_FR"
# wcase description "missing dummies" "variables" "PICKS" "condition (in $S)"
wcase() {
    rm -rf "${wt:?}/run" "${S:?}"
    mkdir -p "$wt/run" "$S"
    for m in "$wt/mock/"*; do
        case " $2 " in *" ${m##*/} "*) ;; *) ln -s "$m" "$wt/run/" ;; esac
    done
    rc=0
    # shellcheck disable=SC2086
    $ENV -i HOME="$wt/home" WT="$S" PATH="$wt/run:$wt/sys" $3 PICKS="$4" "$wt/sys/sh" "$W" >"$S/out" 2>&1 || rc=$?
    check "simpleos-wifi [$1]: exit code $rc instead of 0" "[ $rc -eq 0 ]"
    check "simpleos-wifi [$1]: interface name in the menu/in notifications" \
          "! cat $S/rofi.[0-9]* $S/rofi.args $S/notify 2>/dev/null | grep -qE 'wlan[0-9]|eth[0-9]|enp[0-9]|wlp[0-9]'"
    check "simpleos-wifi [$1]" "$5"
}
# Wi-Fi (connected to Home): first row the active network, then sorted by signal without the active one, then actions
wcase "Wi-Fi: flyout layout" "" "NET=wifi" "-" \
    '[ "$(row 0 1)" = "Connected: Home" ] && row 0 2 | grep -q "^Office  Good" && row 0 3 | grep -q "^Cafe  Weak" &&
     [ "$(row 0 4)" = "Search again" ] && [ "$(row 0 5)" = "Turn off Wi-Fi" ] && [ "$(row 0 6)" = "Network Details" ] &&
     [ $(grep -c . $S/rofi.0) -eq 6 ] &&
     grep -q "<b>Select network</b>" $S/rofi.args && ! grep -q "Wi-Fi Hardware" $S/rofi.0'
wcase "Wi-Fi: nmcli always runs with English messages (a German system prints verbunden/aktiviert)" "" "NET=wifi LANG=de_DE.UTF-8" "-" \
    '[ -s $S/nmcli-locale ] && ! grep -qv "^C.UTF-8$" $S/nmcli-locale'
tn=$(mktemp -d); printf '#!/bin/sh\necho "$LC_ALL ${LANGUAGE-unset}"\n' > "$tn/nmcli"; chmod 0755 "$tn/nmcli"
check "simpleos-netinfo / Setup Wizard + Control Center (simpleos.network): nmcli without English messages (c_run, #260)" \
      "! grep -n 'nmcli' /usr/local/bin/simpleos-netinfo | grep -v 'c_run nmcli' | grep -v '^[0-9]*:#' | grep -q 'nmcli -t' &&
       env PATH=$tn:/usr/bin:/bin LC_ALL=de_DE.UTF-8 LANGUAGE=de python3 -B -c \"import sys; sys.path.insert(0, '/usr/local/lib/simpleos/python')
from simpleos.network import nmcli; r = nmcli('device'); assert r.stdout.strip() == 'C.UTF-8 unset', r\""
rm -rf "$tn"
wcase "Wi-Fi: active network -> Disconnect" "" "NET=wifi" "0 0" \
    '[ "$(row 1 1)" = "Disconnect" ] && [ "$(row 1 2)" = "Network Details" ] && [ "$(row 1 3)" = "Back" ] &&
     grep -q "device disconnect wlan0" $S/calls && grep -q "Disconnected from Home" $S/notify'
wcase "Wi-Fi: active network -> Details" "" "NET=wifi" "0 1" 'grep -q "^LAN IP  *192.168.0.5" $S/out'
wcase "Wi-Fi: active network -> Back" "" "NET=wifi" "0 2 -" '[ -s $S/rofi.2 ] && ! grep -q "disconnect" $S/calls'
wcase "Wi-Fi: switch (password via Rofi)" "" "NET=wifi" "1 secret" \
    'grep -q "\-password" $S/rofi.args && grep -q "nmcli --ask --wait 30 device wifi connect Office ifname wlan0 name Office (new [0-9]*)$" $S/calls &&
     ! grep -q "secret" $S/calls && grep -qx "secret" $S/stdin-pw && grep -q "Connected to Office" $S/notify'
# a failed attempt removes only its own profile – never the VPN that happens to be called "Office" (#228)
wcase "Wi-Fi: wrong password" "" "NET=wifi BADPW=1" "1 wrong" \
    'grep -q "password may be wrong" $S/notify && grep -qx "nmcli connection delete uuid uuid-new" $S/calls && ! grep -q "uuid-vpn" $S/calls'
wcase "Wi-Fi: password cancelled" "" "NET=wifi" "1 -" '! grep -q "device wifi connect" $S/calls'
# #228: the saved profile is replaced only AFTER the new password worked (before: deleted first, lost on a typo)
wcase "Wi-Fi: saved network, wrong password -> new profile, the old one replaced only afterwards (stdin)" "" "NET=wifi-down UPFAIL=1" "1 new" \
    'grep -qx "nmcli --wait 20 connection up uuid uuid-home" $S/calls &&
     grep -q "nmcli --ask --wait 30 device wifi connect Home ifname wlan0 name Home (new [0-9]*)$" $S/calls &&
     [ "$(grep -n "delete uuid uuid-home" $S/calls | cut -d: -f1)" -gt "$(grep -n "device wifi connect" $S/calls | cut -d: -f1)" ] &&
     grep -qx "nmcli connection modify uuid uuid-new connection.id Home" $S/calls &&
     ! grep -q "wifi-sec.psk" $S/calls && ! grep -q " new$" $S/calls && grep -qx "new" $S/stdin-pw && grep -q "Connected to Home" $S/notify'
wcase "Wi-Fi: saved network, the new password fails too -> the saved profile stays (#228)" "" "NET=wifi-down UPFAIL=1 BADPW=1" "1 typo" \
    '! grep -q "delete uuid uuid-home" $S/calls && grep -qx "nmcli connection delete uuid uuid-new" $S/calls &&
     ! grep -q "connection.id" $S/calls && grep -q "password may be wrong" $S/notify'
wcase "Wi-Fi: open network without a password" "" "NET=wifi" "2" \
    '! grep -q "\-password" $S/rofi.args && grep -q "device wifi connect Cafe ifname wlan0 name Cafe (new [0-9]*)$" $S/calls'
# connected and other networks listed: "Search again" scans for real (before, no row did – review 2026-12-18)
wcase "Wi-Fi: connected, Search again" "" "NET=wifi" "3 -" \
    'grep -q "device wifi list ifname wlan0 --rescan yes$" $S/calls && [ "$(row 1 1)" = "Connected: Home" ]'
wcase "Wi-Fi: Turn Off Wi-Fi" "" "NET=wifi" "4" 'grep -q "radio wifi off" $S/calls && grep -q "Wi-Fi is off" $S/notify'
wcase "Wi-Fi: Network Details" "" "NET=wifi" "5" 'grep -q "^LAN IP  *192.168.0.5" $S/out'
wcase "Wi-Fi not connected: all networks" "" "NET=wifi-down" "-" \
    '[ "$(row 0 1)" = "Not connected" ] && row 0 2 | grep -q "^Home  Strong" &&
     row 0 3 | grep -q "^Office" && row 0 4 | grep -q "^Cafe" && [ "$(row 0 5)" = "Turn off Wi-Fi" ]'
# a network name with "\": awk -v read it as an escape, so its saved profile was never found (review 2026-12-18)
mkdir -p "$wt/bs"
cat > "$wt/bs/nmcli" <<'MOCK'
#!/bin/sh
printf '%s\n' 'uuid-b:802-11-wireless:My\Net' 'uuid-o:802-11-wireless:MyNet'
MOCK
chmod 0755 "$wt/bs/nmcli"
cat > "$wt/bs/t.sh" <<'T'
. "$1"
[ "$(wifi_profiles 'My\Net')" = uuid-b ] && [ "$(wifi_profiles MyNet)" = uuid-o ]
T
sed -n '/^wifi_profiles() {/,/^}/p' "$W" > "$wt/bs/fn"
check "simpleos-wifi: the saved profile of a network with a backslash in its name is not found" \
      "PATH=$wt/bs:\$PATH sh $wt/bs/t.sh $wt/bs/fn"
wcase "cable + Wi-Fi free: the list stays" "" "NET=wifi-eth" "-" \
    '[ "$(row 0 1)" = "Connected: Ethernet" ] && row 0 2 | grep -q "^Home" && [ "$(row 0 5)" = "Search again" ] && [ $(grep -c . $S/rofi.0) -eq 7 ] &&
     ! grep -q "Wi-Fi Hardware" $S/rofi.0'
wcase "Wi-Fi off: switch on" "" "NET=wifi-off" "1 -" \
    '[ "$(row 0 2)" = "Turn on Wi-Fi" ] && grep -q "radio wifi on" $S/calls && grep -q "Turn off Wi-Fi" $S/rofi.1 &&
     head -n 1 $S/rofi.args | grep -q "<b>Select network</b>.*Wi-Fi is off"'
wcase "Wi-Fi: nothing found, search again" "" "NET=wifi-empty" "1 -" \
    '[ "$(row 0 2)" = "Search again" ] && grep -m 1 "device wifi list" $S/calls | grep -q "ifname wlan0 --rescan no$" &&
     grep -q "device wifi list ifname wlan0 --rescan yes$" $S/calls && ! grep -q "device wifi rescan" $S/calls'
wcase "Wi-Fi: invalid Rofi output" "" "NET=wifi" "abc" '! grep -qE "connect|disconnect|radio wifi o" $S/calls'
# #216: the row helpers without extra processes give exactly what the old ones gave (sed / printf subshell / cut)
cat > "$wt/rowh.sh" <<'ROWH'
. /usr/local/lib/simpleos/common.sh
old_esc() { printf '%s' "$1" | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g'; }
for t in 'Plain' 'A & B <c>' 'x>y' '' 'Café 100%'; do
    [ "$(sos_esc "$t")" = "$(old_esc "$t")" ] || exit 1
    [ "$(sos_dim "$t")" = "$(printf "<span alpha='55%%'>%s</span>" "$(old_esc "$t")")" ] || exit 2
done
[ "$(sos_fa '\357\207\253')" = "$(printf "<span font_desc='FontAwesome 11'>%s</span>" "$(printf '\357\207\253')")" ] || exit 3
sos_rofi() { echo "$PICK"; }
for acts in 'connect	Home	WPA2' 'rescan' 'switch		port' 'a	b' 'x	y	z	w'; do
    sos_add row "$acts"; PICK=0 sos_pick m
    l=$acts; [ "$action|$arg1|$arg2" = "$(printf '%s' "$l" | cut -f1)|$(printf '%s' "$l" | cut -f2)|$(printf '%s' "$l" | cut -f3)" ] || exit 4
done
ROWH
check "Rofi rows: escaping, icons or the picked row's fields differ from before (#216)" "dash $wt/rowh.sh"
rm -f "$wt/rowh.sh"
# Cable / offline (without a Wi-Fi device, e.g. VM): hint row "Wi-Fi Hardware: Not found / Disabled"
wcase "cable: menu" "" "NET=eth" "-" \
    '[ "$(row 0 1)" = "Connected: Ethernet" ] && [ "$(row 0 2)" = "Wi-Fi Hardware: Not found / Disabled" ] &&
     [ "$(row 0 3)" = "Network Details" ] && [ $(grep -c . $S/rofi.0) -eq 3 ] && grep -q "<b>Select network</b>" $S/rofi.args'
wcase "cable: the Wi-Fi hint opens the menu again" "" "NET=eth" "1 -" \
    '[ -s $S/rofi.1 ] && ! grep -qE "connect|radio wifi" $S/calls'
wcase "cable: active network -> Disconnect" "" "NET=eth" "0 0" 'grep -q "device disconnect eth0" $S/calls && grep -q "Disconnected from Ethernet" $S/notify'
wcase "cable: Network Details" "" "NET=eth" "2" 'grep -q "^LAN IP  *10.0.2.15" $S/out'
wcase "cable unplugged: a click connects" "" "NET=eth-down" "0" \
    '[ "$(row 0 1)" = "Ethernet  Cable unplugged" ] && grep -q "device connect eth0" $S/calls && grep -q "online (Ethernet)" $S/notify'
wcase "cable unplugged: connecting fails" "" "NET=eth-fail" "0" 'grep -q "Check that the network cable" $S/notify'
wcase "offline: menu + click" "" "NET=offline" "0" \
    '[ "$(row 0 1)" = "No network adapter" ] && [ "$(row 0 2)" = "Wi-Fi Hardware: Not found / Disabled" ] &&
     [ "$(row 0 3)" = "Network Details" ] && ! grep -q "connect" $S/calls'
wcase "offline: Network Details" "" "NET=offline" "2" 'grep -q "^LAN IP  *not connected" $S/out'
# Missing or broken GUI tools
wcase "rofi missing -> nm-connection-editor" "rofi" "NET=wifi" "" '[ -e $S/editor ]'
wcase "rofi + nm-connection-editor missing -> notification" "rofi nm-connection-editor" "NET=eth" "" 'grep -q "could not open" $S/notify'
wcase "rofi does not start -> nm-connection-editor" "" "NET=wifi ROFI=broken" "" '[ -e $S/editor ]'
wcase "rofi grab error -> new attempt" "" "NET=wifi ROFI=grab" "-" '[ -s $S/rofi.0 ] && [ ! -e $S/editor ]'
wcase "notify-send missing" "notify-send" "NET=eth-fail" "0" 'grep -q "device connect eth0" $S/calls'
wcase "nmcli missing" "nmcli" "NET=wifi" "" 'grep -q "NetworkManager missing" $S/notify'
wcase "log writable" "" "NET=wifi BADPW=1" "1 wrong" 'grep -q "connect failed" $wt/home/.cache/simpleos-wifi.log'

for home in /etc/skel /home/simple; do
    check "Rofi theme shows no hint line (-mesg) in $home" \
          "grep -qE '^ *children: \\[ inputbar, message, listview \\];' '$home/.config/rofi/config.rasi'"
done

# Setup Wizard, step "Internet" (#63): skipped when the PC is online at the start; online on the page = only
# "You're online" + Next, the Wi-Fi list only after "Use a different network"; offline = list with numbered steps,
# no "Disconnect" in the wizard. The same dummies, call the functions without a screen.
wiz() { rm -rf "${S:?}"; mkdir -p "$S"; $ENV -i HOME="$wt/home" WT="$S" PATH="$wt/mock:$wt/py:$wt/sys" "$@" 2>/dev/null; }
check "wizard: Wi-Fi list read incorrectly" "[ \"\$(wiz NET=wifi python3 -c \"$WZ; print(w.wifi_networks('wlan0'))\")\" = \"[('Home', 80, True, True), ('Office', 60, True, False), ('Cafe', 30, False, False)]\" ]"
check "wizard: online via Wi-Fi -> list shown or no 'Use a different network'" "wiz NET=wifi python3 -c \"$WZ
s = w.network_state(); n = w.wifi_networks(s['wifi']); v = w.network_view(s, n)
assert 'Connected to Home'.lower() in v['status'].lower() and v['online'] and not v['show_list'], v
assert v['action'] == 'Use a different network' and 'Next' in v['hint'], v
v = w.network_view(s, n, True)
assert v['show_list'] and [r[0] for r in v['rows']] == ['Home', 'Office', 'Cafe'] and v['rows'][0][1] == 'Connected', v
assert not any(x in str(v) for x in ('wlan0', 'eth0', 'Disconnect')), v\""
check "wizard: offline -> no list with numbered steps" "wiz NET=wifi-down python3 -c \"$WZ
s = w.network_state(); v = w.network_view(s, [('Home', 80, True, False)])
assert not v['online'] and v['show_list'] and v['hint'].startswith('1.') and 'needs password' in v['rows'][0][1], v\""
check "wizard: online via cable -> wrong status" "wiz NET=wifi-eth python3 -c \"$WZ
s = w.network_state(); v = w.network_view(s, w.wifi_networks(s['wifi']))
assert 'network cable' in v['status'] and v['online'] and not v['show_list'], v\""
check "wizard: Next with a typed Wi-Fi password does not connect first" \
      "env SIMPLEOS_WIZARD_DRYRUN=1 python3 -c \"$WZ; from types import SimpleNamespace as N
went = []
s = N(net_busy=True, net_then_next=True, page=w.NETWORK_PAGE, go_to=went.append, refresh_network=lambda **k: went.append('refresh'))
w.Wizard.network_connected(s, True, 'Connected.')
assert went == [w.NETWORK_PAGE + 1] and not s.net_then_next, went
s = N(net_busy=True, net_then_next=False, page=w.NETWORK_PAGE, go_to=went.append, refresh_network=lambda **k: went.append('refresh'))
went.clear(); w.Wizard.network_connected(s, True, 'Connected.'); assert went == ['refresh'], went\" 2>/dev/null"
check "wizard: Wi-Fi off -> no 'Turn on Wi-Fi'" "wiz NET=wifi-off python3 -c \"$WZ
s = w.network_state(); v = w.network_view(s, [])
assert v['action'] == 'Turn on Wi-Fi' and not v['show_list'], v\""
check "wizard: wrong status without Wi-Fi hardware" "wiz NET=eth python3 -c \"$WZ
s = w.network_state(); v = w.network_view(s, [])
assert s['wifi'] is None and s['kind'] == 'ethernet' and v['online'] and v['action'] is None, v\""
check "wizard: switching networks (connected to Home -> Office) does not work" "wiz NET=wifi python3 -c \"$WZ; ok, msg = w.connect_wifi('wlan0', 'Office', 'secret'); assert ok and 'Office' in msg, msg\" && grep -q 'nmcli --ask --wait 30 device wifi connect Office ifname wlan0 name Office (new [0-9]*)$' $S/calls && ! grep -q 'secret' $S/calls && grep -qx 'secret' $S/stdin-pw"
check "wizard: wrong password without a clear message" "wiz NET=wifi BADPW=1 python3 -c \"$WZ; ok, msg = w.connect_wifi('wlan0', 'Office', 'x'); assert not ok and 'password may be wrong' in msg, msg\" && grep -qx 'nmcli connection delete uuid uuid-new' $S/calls && ! grep -q uuid-vpn $S/calls"
check "wizard: saved network, the new password does not replace the profile (stdin, not the command line)" "wiz NET=wifi-down UPFAIL=1 python3 -c \"$WZ; ok, msg = w.connect_wifi('wlan0', 'Home', 'new', True); assert ok, msg\" && grep -q 'nmcli --ask --wait 30 device wifi connect Home ifname wlan0 name Home (new [0-9]*)$' $S/calls && [ \$(grep -n 'delete uuid uuid-home' $S/calls | cut -d: -f1) -gt \$(grep -n 'device wifi connect' $S/calls | cut -d: -f1) ] && grep -qx 'nmcli connection modify uuid uuid-new connection.id Home' $S/calls && ! grep -q ' new\$' $S/calls && grep -qx 'new' $S/stdin-pw"
check "wizard: saved network, the new password fails too -> the saved profile is gone (#228)" "wiz NET=wifi-down UPFAIL=1 BADPW=1 python3 -c \"$WZ; ok, msg = w.connect_wifi('wlan0', 'Home', 'typo', True); assert not ok and 'password may be wrong' in msg, msg\" && ! grep -q 'delete uuid uuid-home' $S/calls && grep -qx 'nmcli connection delete uuid uuid-new' $S/calls"
check "wizard: a saved network with ':' in its name not found, or a VPN of the same name counted (#228)" "wiz NET=wifi python3 -c \"$WZ; import simpleos.network as n; assert n.wifi_profiles('Cafe: Guest') == [('uuid-cafe', 'Cafe: Guest')] and n.wifi_profiles('Office') == [] and n.saved_networks() == ['Home', 'Cafe: Guest'], n.saved_networks()\""
check "wizard: saved password wrong -> misleading message" "wiz NET=wifi-down UPFAIL=1 BADPW=1 python3 -c \"$WZ; ok, msg = w.connect_wifi('wlan0', 'Home', '', True); assert not ok and 'saved password may be wrong' in msg, msg\""
check "wizard: a network without a password that does not connect -> an exception instead of 'Move closer' (NameError saved)" "wiz NET=wifi BADPW=1 python3 -c \"$WZ; ok, msg = w.connect_wifi('wlan0', 'Office', ''); assert not ok and 'Move closer' in msg, msg\" && wiz NET=wifi-down UPFAIL=1 BADPW=1 python3 -c \"$WZ; ok, msg = w.connect_wifi('wlan0', 'Home', '', False); assert not ok and 'Move closer' in msg, msg\" && ! grep -q 'delete uuid uuid-home' $S/calls"
check "wizard: crash without nmcli instead of 'not connected'" "$ENV -i HOME=$wt/home PATH=$wt/py:$wt/sys python3 -c \"$WZ; s = w.network_state(); assert s['kind'] is None and s['wifi'] is None, s\" 2>/dev/null"

# Browser Selector installs a missing browser with the progress window (#83: in a kitty terminal, closing it stopped
# apt/dpkg halfway); a cancelled password is said plainly. pkexec dummy: "installs" Chromium into XDG_DATA_HOME
bs=$wt/bsel
rm -rf "$bs"; mkdir -p "$bs/mock" "$bs/data/applications" "$bs/home"
cat > "$bs/mock/pkexec" <<'MOCK'
#!/bin/sh
echo "$*" >> "$WT/pkexec"
[ -n "$PKEXEC_RC" ] && exit "$PKEXEC_RC"
echo "STEP: Installing Chromium"
printf '[Desktop Entry]\nType=Application\nName=Chromium\nExec=chromium %%U\nMimeType=text/html;application/xhtml+xml;x-scheme-handler/https\n' > "$XDG_DATA_HOME/applications/chromium.desktop"
MOCK
printf '#!/bin/sh\necho "xdg-mime $*" >> "$WT/xdgmime"\n' > "$bs/mock/xdg-mime"
chmod 0755 "$bs/mock/pkexec" "$bs/mock/xdg-mime"
bsel() { rm -rf "${S:?}"; mkdir -p "$S"; $ENV -i HOME="$bs/home" WT="$S" XDG_DATA_HOME="$bs/data" XDG_DATA_DIRS="$bs/none" \
         PATH="$bs/mock:$wt/mock:/usr/bin:/bin" "$@" sh /usr/local/bin/simpleos-browser-select --set chromium.desktop >/dev/null 2>&1; }
brc=0; bsel PKEXEC_RC=126 || brc=$?
check "Browser Selector: cancelled password without a plain message or still set as default (#83)" \
      "[ $brc -eq 1 ] && grep -q 'No password entered – Chromium was not installed' $S/notify && [ ! -e $bs/home/.config/mimeapps.list ]"
brc=0; bsel PKEXEC_RC=127 || brc=$?
check "Browser Selector: password refused (pkexec 127) reported as a failed installation (#214)" \
      "[ $brc -eq 1 ] && grep -q 'No password entered – Chromium was not installed' $S/notify && ! grep -q 'could not be installed' $S/notify"
brc=0; bsel || brc=$?
check "Browser Selector: missing browser not installed through pkexec with the progress window (#83)" \
      "[ $brc -eq 0 ] && grep -qx '/usr/local/sbin/simpleos-system-setup --browser chromium' $S/pkexec &&
       grep -q 'stack-tag:simpleos-progress' $S/notify && grep -q 'Chromium is now your default browser' $S/notify &&
       grep -qx 'x-scheme-handler/https=chromium.desktop;' $bs/home/.config/mimeapps.list &&
       grep -qx 'x-scheme-handler/https=chromium.desktop' $bs/data/applications/defaults.list"
# #250: the entries go into [Default Applications], not after whatever group comes last
printf '[Default Applications]\ntext/plain=mousepad.desktop\nx-scheme-handler/http=firefox-esr.desktop\n\n[Added Associations]\nimage/png=ristretto.desktop\n' > "$bs/data/applications/defaults.list"
bsel
check "Browser Selector: defaults.list entries land in another group than [Default Applications] (#250)" \
      "[ \"\$(awk '/^\\[/ { g = \$0 } /^x-scheme-handler\\/https?=|^text\\/html=/ { print g \"|\" \$0 }' $bs/data/applications/defaults.list)\" = \"\$(printf '%s\\n' '[Default Applications]|x-scheme-handler/http=chromium.desktop' '[Default Applications]|x-scheme-handler/https=chromium.desktop' '[Default Applications]|text/html=chromium.desktop')\" ] &&
       grep -qx 'image/png=ristretto.desktop' $bs/data/applications/defaults.list && grep -qx 'text/plain=mousepad.desktop' $bs/data/applications/defaults.list"
# #207: one writer – the Browser Selector writes exactly what the Control Center's Default Apps page writes
printf '[Default Applications]\ntext/plain=mousepad.desktop;\n' > "$bs/home/.config/mimeapps.list"
cp "$bs/home/.config/mimeapps.list" "$bs/cc-mimeapps.list"; cp "$bs/data/applications/defaults.list" "$bs/cc-defaults.list"
bsel
check "Browser Selector and Control Center write default apps differently, XHTML included (#207)" \
      "$ENV -i HOME=$bs/cchome XDG_CONFIG_HOME=$bs/cc XDG_DATA_HOME=$bs/ccdata python3 -c \"import sys
sys.path.insert(0, '/usr/local/lib/simpleos/python'); from simpleos import defaults; import shutil, os
os.makedirs('$bs/cc', exist_ok=True); os.makedirs('$bs/ccdata/applications', exist_ok=True)
shutil.copy('$bs/cc-mimeapps.list', '$bs/cc/mimeapps.list'); shutil.copy('$bs/cc-defaults.list', '$bs/ccdata/applications/defaults.list')
assert defaults.set_default('chromium.desktop', ['x-scheme-handler/http', 'x-scheme-handler/https', 'text/html', 'application/xhtml+xml'])\" &&
       cmp -s $bs/cc/mimeapps.list $bs/home/.config/mimeapps.list && cmp -s $bs/ccdata/applications/defaults.list $bs/data/applications/defaults.list &&
       grep -qx 'text/plain=mousepad.desktop;' $bs/home/.config/mimeapps.list && grep -qx 'application/xhtml+xml=chromium.desktop;' $bs/home/.config/mimeapps.list &&
       ! /usr/local/lib/simpleos/set-default chromium.desktop 2>/dev/null && ! /usr/local/lib/simpleos/set-default 'x=y.desktop' text/html 2>/dev/null"
rm -rf "$bs"

