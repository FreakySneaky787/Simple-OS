new_sandbox; helper_mocks   # this part's own $wt and dummies (01-sandbox.sh, #222)
# ---- Design: fonts (Inter, Cantarell), Papirus-Dark, Rofi flyouts, picom, floating taskbar, dunst,
#      wallpaper, microcopy
for pkg in fonts-inter fonts-cantarell fonts-jetbrains-mono fonts-font-awesome papirus-icon-theme; do
    check "package $pkg not installed" "dpkg-query -W -f='\${Status}' $pkg 2>/dev/null | grep -q 'install ok installed'"
done
check "fontconfig: /etc/fonts/local.conf invalid" "python3 -c 'import sys, xml.dom.minidom as m; m.parse(sys.argv[1])' /etc/fonts/local.conf 2>/dev/null"
check "fontconfig: sans-serif is not Inter" "fc-match -f '%{family[0]}' sans-serif | grep -qx Inter"
check "fontconfig: system-ui is not Inter" "fc-match -f '%{family[0]}' system-ui | grep -qx Inter"
check "fontconfig: monospace is not JetBrains Mono" "fc-match -f '%{family[0]}' monospace | grep -qx 'JetBrains Mono'"
check "Papirus-Dark: SVG icons cannot be displayed (gdk-pixbuf SVG loader missing)" \
      "ls /usr/lib/*/gdk-pixbuf-2.0/2.10.0/loaders/libpixbufloader[-_]svg.so >/dev/null 2>&1"
# #144: Rofi with Simple OS's patches (tools/build_rofi.sh) – a resting pointer does not pick the row when a menu opens,
# typing selects the best match again; with Debian's own build "display settings" + Enter opened another entry
check "Rofi: Debian's build instead of Simple OS's (patches for #144)" "dpkg-query -W -f '\${Version}' rofi 2>/dev/null | grep -q '+simpleos'"
for home in /etc/skel /home/simple; do
    c=$home/.config
    for gtk in gtk-3.0 gtk-4.0; do
        check "$gtk: font not Inter in $home" "grep -qx 'gtk-font-name=Inter 10' '$c/$gtk/settings.ini'"
        check "$gtk: icons not Papirus-Dark in $home" "grep -qx 'gtk-icon-theme-name=Papirus-Dark' '$c/$gtk/settings.ini'"
    done
    check "GTK2: font/icons not Inter/Papirus-Dark in $home" \
          "grep -qx 'gtk-font-name=\"Inter 10\"' '$home/.gtkrc-2.0' && grep -qx 'gtk-icon-theme-name=\"Papirus-Dark\"' '$home/.gtkrc-2.0'"
    check "Openbox: fonts not Inter in $home" "[ \$(grep -c '<font place=.*<name>Inter</name>' '$c/openbox/rc.xml') -eq 6 ]"
    check "tint2: font not Inter/FontAwesome in $home" "! grep -E '^[a-z0-9_]*font = ' '$c/tint2/tint2rc' | grep -vqE '= (Inter|FontAwesome)'"
    check "Rofi: font/icons not Inter/Papirus-Dark in $home" \
          "grep -q 'font: *\"Inter 11\";' '$c/rofi/config.rasi' && grep -q 'icon-theme: *\"Papirus-Dark\";' '$c/rofi/config.rasi'"
    # Rofi: round card with a fine border, round entries, accent marker (simpleos-theme colors @accent)
    check "Rofi: window not round (16 px) in $home" \
          "grep -A8 '^window {' '$c/rofi/config.rasi' | grep -q 'border-radius: *16px;' && grep -A8 '^window {' '$c/rofi/config.rasi' | grep -q 'border: *1px;'"
    check "Rofi: entries not round in $home" "grep -A4 '^element {' '$c/rofi/config.rasi' | grep -q 'border-radius: *10px;'"
    check "Rofi: accent marker missing in $home" "grep -A5 '^element selected.normal' '$c/rofi/config.rasi' | grep -q 'border-color: *@accent;'"
    check "Rofi: typed search text has no own color in $home (Rofi 1.7.3 draws it dark teal)" "awk '/^entry \\{/,/^\\}/' '$c/rofi/config.rasi' | grep -qE '^ *text-color: *@fg;'"
    check "Rofi: accent color for simpleos-theme missing in $home" "grep -qE '^ *accent: *#[0-9a-fA-F]{6};' '$c/rofi/config.rasi'"
    # 1.1.2: the row under the mouse is selected (same highlight as the arrow keys), in the softened accent; best match first
    check "Rofi: hovered row not highlighted (hover-select) in $home" \
          "awk '/^configuration \\{/,/^\\}/' '$c/rofi/config.rasi' | grep -qx '    hover-select: true;'"
    check "Rofi: best match not first (sort, fzf) in $home" \
          "awk '/^configuration \\{/,/^\\}/' '$c/rofi/config.rasi' | grep -qx '    sort: true;' &&
           awk '/^configuration \\{/,/^\\}/' '$c/rofi/config.rasi' | grep -qx '    sorting-method: \"fzf\";'"
    check "Rofi: selected row not in the softened accent (@sel) in $home" \
          "grep -qE '^ *sel: *#[0-9a-fA-F]{8};' '$c/rofi/config.rasi' &&
           awk '/^element selected.normal/,/^\\}/' '$c/rofi/config.rasi' | grep -qE '^ *background-color: *@sel;'"
    # Start menu/search/flyouts: ONE click opens (in configuration { }, so it applies to all Rofi calls);
    # tapping Super (XF86Search) again closes; the desktop (pcmanfm) stays with a double click
    # "!MousePrimary" = accept on RELEASE: on press the app opened its own Rofi flyout, and releasing
    # outside closed it again right away (Wi-Fi, Sound, Appearance … "dead" when clicked in the start menu)
    check "Rofi: single click missing/on press instead of release (me-select-entry \"\" / me-accept-entry !MousePrimary) in $home" \
          "awk '/^configuration \\{/,/^\\}/' '$c/rofi/config.rasi' | grep -qx '    me-select-entry: \"\";' &&
           awk '/^configuration \\{/,/^\\}/' '$c/rofi/config.rasi' | grep -qx '    me-accept-entry: \"!MousePrimary\";'"
    check "Rofi: tapping Super does not close the menu (kb-cancel XF86Search) in $home" \
          "awk '/^configuration \\{/,/^\\}/' '$c/rofi/config.rasi' | grep -qE '^ *kb-cancel: *\"Escape,[^\"]*XF86Search\";'"
    check "pcmanfm: desktop no longer via double click in $home" "grep -qx 'single_click=0' '$c/libfm/libfm.conf'"
    # picom: soft shadows + rounded window corners; Rofi without picom shadow (picom 9.1 draws it square)
    for kv in 'shadow = true;' 'shadow-radius = 20;' 'corner-radius = 10;'; do
        check "picom: '$kv' missing in $home" "grep -qxF '$kv' '$c/picom/picom.conf'"
    done
    check "picom: Rofi not excluded from the shadow in $home" \
          "awk '/^shadow-exclude/,/\\];/' '$c/picom/picom.conf' | grep -qF \"class_g = 'Rofi'\""
    # Taskbar: floating (distance from the edge), round, fine border, two-line clock, battery section
    t=$c/tint2/tint2rc
    check "tint2: the bar does not float (panel_margin) in $home" "grep -qx 'panel_margin = 12 10' '$t'"
    check "tint2: bar not round/without a border in $home" \
          "awk '/^# 1: Panel/{f=1} f && /^rounded = /{print; exit}' '$t' | grep -qx 'rounded = 14' && awk '/^# 1: Panel/{f=1} f && /^border_width = /{print; exit}' '$t' | grep -qx 'border_width = 1'"
    check "tint2: height not 40 px in $home" "grep -qx 'panel_size = 100% 40' '$t'"
    check "tint2: clock not two lines in $home" "grep -qx 'time1_format = %H:%M' '$t' && grep -q '^time2_format = ' '$t'"
    check "tint2: battery section missing in $home" "grep -q '^bat1_format = ' '$t' && grep -qx 'battery_low_cmd = /usr/local/bin/simpleos-battery --low-alert' '$t'"
    check "autostart: taskbar is not applied before tint2 (without DISPLAY) in $home" \
          "awk '/env -u DISPLAY simpleos-taskbar-select --apply/{a=NR} /^tint2 &/{t=NR} END{exit !(a && t && a < t)}' '$c/openbox/autostart'"
    # dunst: Catppuccin, Inter, rounded corners, Papirus, click = action
    d=$c/dunst/dunstrc
    for kv in 'font = Inter 10' 'corner_radius = 12' 'icon_theme = Papirus-Dark' 'mouse_left_click = do_action, close_current' \
              'frame_color = "#313244"' 'origin = bottom-right'; do
        check "dunst: '$kv' missing in $home" "grep -qE '^[[:space:]]*$kv\$' '$d'"
    done
done
# Battery: icon and "Battery low" only with a real battery (BAT*, type Battery, present 1), notification only while
# discharging. Fixed dummies instead of /sys: chroot/build machine (maybe a laptop) must not influence the result.
#   ps/vm       empty (VM/PC without a battery)      ps/dummy    BAT0 with present 0 (battery dummy of some VMs)
#   ps/mouse    mouse battery, discharging          ps/charge   real battery, charging
#   ps/laptop   real battery, discharging (+ charger)   ps/ups      UPS on a desktop PC, discharging
# SIMPLEOS_VIRT=none: real hardware; =kvm: VM (there even a "real" battery does not count, e.g. passed through)
tb=$(mktemp -d)
mkdir -p "$tb/.config/tint2" "$tb/bin" "$tb/ps/vm" "$tb/ps/dummy/BAT0" "$tb/ps/mouse/hidpp_battery_0" \
         "$tb/ps/charge/BAT0" "$tb/ps/laptop/BAT0" "$tb/ps/laptop/AC" "$tb/ps/ups/ups0"
mkbat() { printf 'Battery\n' > "$1/type"; printf '%s\n' "$2" > "$1/present"; printf '%s\n' "$3" > "$1/status"; }
mkbat "$tb/ps/dummy/BAT0" 0 Discharging
mkbat "$tb/ps/mouse/hidpp_battery_0" 1 Discharging
mkbat "$tb/ps/charge/BAT0" 1 Charging
mkbat "$tb/ps/laptop/BAT0" 1 Discharging
printf 'Mains\n' > "$tb/ps/laptop/AC/type"
mkbat "$tb/ps/ups/ups0" 1 Discharging; printf 'UPS\n' > "$tb/ps/ups/ups0/type"
printf '#!/bin/sh\necho "$*" >> "%s/notify"\n' "$tb" > "$tb/bin/notify-send"
chmod 0755 "$tb/bin/notify-send"
BAT="env -u DISPLAY HOME=$tb PATH=$tb/bin:/usr/local/bin:/usr/bin:/bin SIMPLEOS_VIRT=none SIMPLEOS_DATE_FMT="
for ps in vm dummy mouse ups; do
    rm -f "$tb/notify"
    check "battery: dummy '$ps' counts as a battery (icon in a VM/PC without a battery)" "! $BAT SIMPLEOS_POWER_SUPPLY=$tb/ps/$ps /usr/local/bin/simpleos-battery --present"
    check "battery: false alarm 'Battery low' without a real battery ('$ps')" \
          "$BAT SIMPLEOS_POWER_SUPPLY=$tb/ps/$ps /usr/local/bin/simpleos-battery --low-alert && [ ! -e $tb/notify ]"
    cp /etc/skel/.config/tint2/tint2rc "$tb/.config/tint2/"
    check "designer: battery in the bar without a real battery ('$ps', false alarm 'Battery low')" \
          "$BAT SIMPLEOS_POWER_SUPPLY=$tb/ps/$ps /usr/local/bin/simpleos-taskbar-select --apply >/dev/null 2>&1 && grep -qx 'panel_items = PTEEESCP' $tb/.config/tint2/tint2rc && cmp -s /etc/skel/.config/tint2/tint2rc $tb/.config/tint2/tint2rc"
done
rm -f "$tb/notify"
check "battery: charging -> 'Battery low' anyway" \
      "$BAT SIMPLEOS_POWER_SUPPLY=$tb/ps/charge /usr/local/bin/simpleos-battery --low-alert && [ ! -e $tb/notify ]"
check "battery: real battery not detected" "$BAT SIMPLEOS_POWER_SUPPLY=$tb/ps/charge /usr/local/bin/simpleos-battery --present"
check "battery: discharging -> no 'Battery low' notification" \
      "$BAT SIMPLEOS_POWER_SUPPLY=$tb/ps/laptop /usr/local/bin/simpleos-battery --low-alert && grep -q 'Battery low' $tb/notify"
check "designer: battery not in the bar despite a battery" \
      "$BAT SIMPLEOS_POWER_SUPPLY=$tb/ps/laptop /usr/local/bin/simpleos-taskbar-select --apply >/dev/null 2>&1 && grep -qx 'panel_items = PTEEESBCP' $tb/.config/tint2/tint2rc"
rm -f "$tb/notify"
VM="env -u DISPLAY HOME=$tb PATH=$tb/bin:/usr/local/bin:/usr/bin:/bin SIMPLEOS_VIRT=kvm SIMPLEOS_POWER_SUPPLY=$tb/ps/laptop"
check "battery: VM with a passed-through battery shows a battery icon" "! $VM /usr/local/bin/simpleos-battery --present"
check "battery: false alarm 'Battery low' in a VM" "$VM /usr/local/bin/simpleos-battery --low-alert && [ ! -e $tb/notify ]"
check "designer: battery in the bar in a VM" \
      "$VM /usr/local/bin/simpleos-taskbar-select --apply >/dev/null 2>&1 && grep -qx 'panel_items = PTEEESCP' $tb/.config/tint2/tint2rc"
# #211: --apply with nothing to change leaves the running taskbar alone (a reload restarts all its helpers – at a
# scale above 100 % on every resume, lid or dock event); after a change it reloads it
mkdir -p "$tb/bin"
printf '#!/bin/sh\necho "pkill $*" >> %s/tint2-signals\n' "$tb" > "$tb/bin/pkill"
printf '#!/bin/sh\nexit 0\n' > "$tb/bin/pgrep"
chmod 0755 "$tb/bin/pkill" "$tb/bin/pgrep"
TBD="env DISPLAY=:9 HOME=$tb PATH=$tb/bin:/usr/local/bin:/usr/bin:/bin SIMPLEOS_VIRT=kvm SIMPLEOS_POWER_SUPPLY=$tb/ps/laptop"
check "designer: the taskbar reloads although nothing changed, or not after a change (#211)" \
      "rm -f $tb/tint2-signals; $TBD /usr/local/bin/simpleos-taskbar-select --apply >/dev/null 2>&1 && [ ! -e $tb/tint2-signals ] &&
       sed -i 's/^panel_items = .*/panel_items = T/' $tb/.config/tint2/tint2rc && $TBD /usr/local/bin/simpleos-taskbar-select --apply >/dev/null 2>&1 &&
       grep -qx \"pkill -USR1 -u \$(id -u) -x tint2\" $tb/tint2-signals && grep -qx 'panel_items = PTEEESCP' $tb/.config/tint2/tint2rc"
rm -rf "${tb:?}"
# xfce4-power-manager / UPower: no own battery notifications, power manager only with a real battery, UPower not
# in VMs (phantom power device with 0 % -> otherwise "low power" or CriticalPowerAction)
check "xfce4-power-manager: Xfconf default missing or not valid XML" \
      "python3 -c 'import sys, xml.dom.minidom as m; m.parse(sys.argv[1])' $XFPM 2>/dev/null"
for prop in show-tray-icon general-notification; do
    check "xfce4-power-manager: $prop not off" \
          "python3 -c 'import sys, xml.etree.ElementTree as E; r = E.parse(sys.argv[1]).getroot(); p = r.find(\"./property[@name=\x27xfce4-power-manager\x27]/property[@name=\x27$prop\x27]\"); assert r.get(\"name\") == \"xfce4-power-manager\" and p is not None and p.get(\"type\") == \"bool\" and p.get(\"value\") == \"false\"' $XFPM 2>/dev/null"
done
check "xfce4-power-manager does not know the Xfconf keys (version changed?)" \
      "grep -qa 'general-notification' /usr/bin/xfce4-power-manager && grep -qa 'show-tray-icon' /usr/bin/xfce4-power-manager"
UPD=/etc/systemd/system/upower.service.d/10-simpleos-no-vm.conf
check "UPower: runs in VMs (drop-in missing)" "[ -f /lib/systemd/system/upower.service ] && grep -qx 'ConditionVirtualization=!vm' $UPD"
for home in /etc/skel /home/simple; do
    auto=$home/.config/openbox/autostart
    check "autostart: xfce4-power-manager starts without a battery check in $home" \
          "grep -qx 'simpleos-battery --present && xfce4-power-manager &' '$auto' && ! grep -v '^[[:space:]]*#' '$auto' | grep 'xfce4-power-manager' | grep -qv '^simpleos-battery --present && xfce4-power-manager &\$'"
    check "autostart: dunst starts after the applets in $home" \
          "awk '/^simpleos-dunst &/{d=NR} /^(nm-applet|blueman-applet|lxpolkit|volumeicon) &/{if(!a)a=NR} /simpleos-battery --present && xfce4-power-manager/{if(!a)a=NR} END{exit !(d && a && d < a)}' '$auto'"
    # Programs from the Openbox autostart must not also run via XDG autostart (openbox-xdg-autostart,
    # as soon as python3-xdg is installed) – the power manager would then also run without a battery
    for app in xfce4-power-manager nm-applet blueman spice-vdagent xdg-user-dirs calamares-desktop-icon; do
        check "XDG autostart: $app not blocked in $home" "grep -qx 'Hidden=true' '$home/.config/autostart/$app.desktop'"
    done
done

# ---- Battery false alarm, last line of defense: dunst starts on all paths (autostart, D-Bus, systemd)
#      via simpleos-dunst; in VMs / without a real battery it appends the filter, which discards every foreign
#      notification with Battery/Akku/Power (title, text, icon, sender). dunst itself needs X -> the rules
#      are recomputed with the same logic as dunst 1.9 (sections in order, shell globs,
#      all conditions of a section must match, format = "" -> "Skipping notification").
# #161: Thunar's eject showed gvfs' "Device can be removed." next to Simple OS's own "“STICK” can now be removed safely."
for home in /etc/skel /home/simple; do
    check "dunst: gvfs' second eject notification not dropped in $home (#161)" \
          "grep -q '^\[simpleos-drop-gvfs-unplugged\]' $home/.config/dunst/dunstrc && grep -qF 'body = \"*Das Gerät kann ausgesteckt werden.*\"' $home/.config/dunst/dunstrc"
done
FLT=/etc/xdg/dunst/simpleos-battery-filter.conf
SD=/usr/local/bin/simpleos-dunst
check "dunst battery filter $FLT missing" "[ -s $FLT ]"
check "dunst no longer discards empty notifications (version changed? format = \"\" has no effect)" "grep -qa 'Skipping notification' /usr/bin/dunst"
check "dunst: D-Bus activation bypasses simpleos-dunst" \
      "grep -qx 'Exec=$SD' /usr/local/share/dbus-1/services/org.knopwob.dunst.service && grep -qx 'SystemdService=dunst.service' /usr/local/share/dbus-1/services/org.knopwob.dunst.service"
check "dunst: systemd user service bypasses simpleos-dunst" \
      "grep -qx 'ExecStart=' /etc/systemd/user/dunst.service.d/10-simpleos.conf && grep -qx 'ExecStart=$SD' /etc/systemd/user/dunst.service.d/10-simpleos.conf"
for home in /etc/skel /home/simple; do
    auto=$home/.config/openbox/autostart
    check "autostart: dunst without simpleos-dunst in $home" "grep -qx 'simpleos-dunst &' '$auto' && ! grep -qE '^[[:space:]]*(/usr/bin/)?dunst([[:space:]]|&|\$)' '$auto'"
done
check "own notifications without the category x-simpleos (the filter would discard e.g. 'Power')" \
      "[ \$(grep -c -- '-c x-simpleos' /usr/local/lib/simpleos/common.sh) -eq 2 ]"
tb=$(mktemp -d)
mkdir -p "$tb/.config/dunst" "$tb/run" "$tb/ps/vm" "$tb/ps/dummy/BAT0" "$tb/ps/laptop/BAT0"
mkbat "$tb/ps/dummy/BAT0" 0 Discharging
mkbat "$tb/ps/laptop/BAT0" 1 Discharging
cp /etc/skel/.config/dunst/dunstrc "$tb/.config/dunst/dunstrc"
cat /etc/skel/.config/dunst/dunstrc "$FLT" > "$tb/expected"
DS="env -u DISPLAY -u XDG_CONFIG_HOME HOME=$tb XDG_RUNTIME_DIR=$tb/run PATH=/usr/local/bin:/usr/bin:/bin"
# Case: name "environment" "expected configuration" (filter = base + filter, base = ~/.config/dunst/dunstrc)
for c in "VM (KVM), host battery passed through|SIMPLEOS_VIRT=kvm SIMPLEOS_POWER_SUPPLY=$tb/ps/laptop|filter" \
         "VM without a battery|SIMPLEOS_VIRT=kvm SIMPLEOS_POWER_SUPPLY=$tb/ps/vm|filter" \
         "PC without a battery|SIMPLEOS_VIRT=none SIMPLEOS_POWER_SUPPLY=$tb/ps/vm|filter" \
         "PC with a battery dummy (present 0)|SIMPLEOS_VIRT=none SIMPLEOS_POWER_SUPPLY=$tb/ps/dummy|filter" \
         "laptop with a real battery|SIMPLEOS_VIRT=none SIMPLEOS_POWER_SUPPLY=$tb/ps/laptop|base"; do
    name=${c%%|*} rest=${c#*|}; envs=${rest%|*} want=${rest##*|}
    rm -f "$tb/run/simpleos-dunstrc"
    # shellcheck disable=SC2086
    got=$($DS $envs $SD --print-config 2>/dev/null)
    if [ "$want" = filter ]; then
        check "simpleos-dunst [$name]: battery filter not active" "[ '$got' = '$tb/run/simpleos-dunstrc' ] && cmp -s '$got' $tb/expected"
    else
        check "simpleos-dunst [$name]: battery notifications filtered although there is a real battery" "[ '$got' = '$tb/.config/dunst/dunstrc' ]"
    fi
done
# dunst dummy: logs the arguments -> simpleos-dunst passes -config or starts unchanged
printf '#!/bin/sh\necho "$*" > "%s/dunst-args"\n' "$tb" > "$tb/dunst"; chmod 0755 "$tb/dunst"
$DS SIMPLEOS_DUNST=$tb/dunst SIMPLEOS_VIRT=kvm $SD -verbosity crit >/dev/null 2>&1
check "simpleos-dunst [VM]: does not start dunst with the filter" "[ \"\$(cat $tb/dunst-args)\" = '-config $tb/run/simpleos-dunstrc -verbosity crit' ]"
$DS SIMPLEOS_DUNST=$tb/dunst SIMPLEOS_VIRT=none SIMPLEOS_POWER_SUPPLY=$tb/ps/laptop $SD >/dev/null 2>&1
check "simpleos-dunst [laptop]: dunst not started unchanged" "[ -e $tb/dunst-args ] && [ -z \"\$(cat $tb/dunst-args)\" ]"
rm -f "$tb/dunst-args"
touch "$tb/file"   # a directory below a file: cannot be created even by root
$DS SIMPLEOS_DUNST=$tb/dunst SIMPLEOS_VIRT=kvm XDG_RUNTIME_DIR=$tb/file/x HOME=$tb/file/y $SD >/dev/null 2>&1
check "simpleos-dunst: without a writable directory dunst does not start at all" "[ -e $tb/dunst-args ]"
cat > "$tb/dunsim.py" <<'PY'
# dunsim.py CONFIG show|drop SUMMARY BODY APPNAME ICON CATEGORY – rule evaluation like dunst 1.9
import fnmatch, re, sys
cfg, want, summary, body, appname, icon, category = sys.argv[1:8]
n = {"summary": summary, "body": body, "appname": appname, "icon": icon, "category": category}
secs, cur = [], None
for line in open(cfg, encoding="utf-8"):
    t = line.strip()
    if not t or t[0] in "#;":
        continue
    m = re.match(r"^\[(.+)\]$", t)
    if m:
        cur = (m.group(1), {}); secs.append(cur); continue
    m = re.match(r"^(\w+)\s*=\s*(.*)$", t)
    if m and cur:
        v = m.group(2).strip()
        if len(v) >= 2 and v[0] == v[-1] == '"':
            v = v[1:-1]
        cur[1][m.group(1)] = v
fmt = dict(secs)["global"].get("format", "%s\n%b")
for name, kv in secs:
    if name in ("global", "experimental") or name.startswith("urgency_"):
        continue
    keys = [k for k in n if k in kv]
    if keys and all(fnmatch.fnmatchcase(n[k], kv[k]) for k in keys) and "format" in kv:
        fmt = kv["format"]
sys.exit(0 if (fmt != "") == (want == "show") else 1)
PY
FCFG=$tb/expected
# dcase expected title text sender icon category (configuration with the filter); "Akku …" = a German notification
dcase() { check "dunst filter: '$2' / '$3' (sender '$4') not ${1}" "python3 $tb/dunsim.py $FCFG $1 '$2' '$3' '$4' '$5' '$6'"; }
dcase drop "Battery low" "Plug in your charger soon." "notify-send" "battery-caution" ""
dcase drop "Power Manager" "System is running on low power" "xfce4-power-manager" "" ""
dcase drop "Low battery" "" "upower" "" ""
dcase drop "Warning" "Your BATTERY is critically low (3%)" "notify-send" "" ""
dcase drop "Akku schwach" "Bitte Netzteil anschließen" "notify-send" "" ""
dcase drop "Warning" "Low" "cbatticon" "" ""
dcase drop "Warning" "Running low" "notify-send" "battery-empty" ""
dcase drop "Headset" "Connected 5%" "blueman" "battery" ""
dcase drop "Low power" "Shutting down soon" "PowerDevil" "" ""
# Desktop PCs: chat messages, mails and downloads that merely mention battery/power must not disappear
dcase show "Alice" "my phone battery is almost empty" "Signal" "" ""
dcase show "Power bill October" "Your invoice is ready" "Thunderbird" "" ""
dcase show "Download finished" "PowerPoint-Vortrag.pptx" "Firefox" "" ""
dcase show "Bob" "see you tomorrow" "Signal" "" ""
dcase show "Power" "The computer could not restart." "Power" "system-shutdown" "x-simpleos"
dcase show "Screenshot saved & copied" "/home/simple/Pictures/Screenshots/Screenshot_1.png" "notify-send" "/home/simple/Pictures/Screenshots/Screenshot_1.png" "x-simpleos"
dcase show "Network" "Connected to Home" "Network" "network-wireless" "x-simpleos"
dcase show "Wi-Fi" "Connection established" "NetworkManager" "nm-signal-100" ""
dcase show "Software Updates" "3 updates are ready to install" "Software Updates" "system-software-update" "x-simpleos"
check "dunst filter: the laptop configuration discards 'Battery low'" "python3 $tb/dunsim.py $tb/.config/dunst/dunstrc show 'Battery low' 'Plug in your charger soon.' notify-send battery-caution ''"
check "dunst filter: the exception x-simpleos is not at the end" "[ \"\$(grep '^\\[' $FLT | tail -n 1)\" = '[simpleos-keep-own]' ]"
dcase show "Volume" "55%" "simpleos-osd" "notification-audio-volume-high" "x-simpleos-osd"
check "dunst filter: the exception x-simpleos overrides the OSD rule (two lines, in the history)" \
      "awk '/^\\[simpleos-keep-own\\]/,0' $FLT | grep -qx '    category = \"x-simpleos\"'"

# Causes: no start path may start a battery program without a battery check
#   XDG autostart  Hidden=true or Exec via "simpleos-battery --run" (hook 10_battery_guard)
#   systemd        upower/acpid with ConditionVirtualization=!vm; no other battery services enabled
#   D-Bus, cron, udev   no battery programs
BATT_RE='xfce4-power-manager|cbatticon|mate-power-manager|gnome-power-manager|gsd-power|powerdevil|batterymon|fdpowermon|batti|statnot|acpid'
for f in /etc/xdg/autostart/*.desktop; do
    [ -f "$f" ] || continue
    { echo "${f##*/}"; sed -n 's/^Exec=//p' "$f"; } | grep -qE "$BATT_RE" || continue
    check "XDG autostart: ${f##*/} starts a battery program without a battery check" \
          "grep -qx 'Hidden=true' '$f' || grep -q '^Exec=/usr/local/bin/simpleos-battery --run ' '$f'"
done
check "XDG autostart: xfce4-power-manager not blocked system-wide" \
      "[ ! -f /etc/xdg/autostart/xfce4-power-manager.desktop ] || grep -qx 'Hidden=true' /etc/xdg/autostart/xfce4-power-manager.desktop"
for u in upower.service acpid.service acpid.socket acpid.path; do
    check "systemd: $u not blocked for VMs" "grep -qx 'ConditionVirtualization=!vm' /etc/systemd/system/$u.d/10-simpleos-no-vm.conf"
done
for w in /etc/systemd/system/*.wants/* /etc/systemd/user/*.wants/*; do
    [ -e "$w" ] || [ -L "$w" ] || continue
    u=${w##*/}
    printf '%s\n' "$u" | grep -qE "$BATT_RE|battery" || continue
    check "systemd: battery service $u enabled without a VM block" "grep -qsx 'ConditionVirtualization=!vm' /etc/systemd/system/$u.d/*.conf"
done
check "D-Bus: battery program can be started via the session bus" \
      "! grep -qsE '^Exec=.*($BATT_RE)' /usr/share/dbus-1/services/*.service /usr/local/share/dbus-1/services/*.service"
# (anacron & co. may check the mains power – only notifications/battery programs count)
check "cron: battery notification/battery program found" \
      "! grep -rhsiE 'battery|acpi|upower|power_supply' /etc/crontab /etc/cron.d /etc/cron.hourly /etc/cron.daily /var/spool/cron | grep -qiE 'notify-send|$BATT_RE'"
# Only the started command counts: conditions like ATTR{type}=="Battery" (charge limit, 60-simpleos-charge-limit) are allowed
check "udev: a rule starts a battery program" "! grep -ohsE 'RUN\\+?=\"[^\"]*\"' /etc/udev/rules.d/*.rules /lib/udev/rules.d/*.rules | grep -qiE 'notify-send|battery|cbatticon|acpi_listen'"
for p in acpid cbatticon statnot gnome-settings-daemon mate-power-manager powerdevil; do
    if dpkg-query -W -f='${Status}' $p 2>/dev/null | grep -q 'install ok installed'; then
        echo "SIMPLEOS VERIFY INFO: $p installed – start paths checked above" >&2
    fi
done
# simpleos-battery --run: starts only with a real battery, never in VMs
BR="env -u DISPLAY HOME=$tb PATH=/usr/local/bin:/usr/bin:/bin"
$BR SIMPLEOS_VIRT=kvm SIMPLEOS_POWER_SUPPLY=$tb/ps/laptop /usr/local/bin/simpleos-battery --run touch "$tb/ran-vm"
check "simpleos-battery --run starts a battery program in a VM" "[ ! -e $tb/ran-vm ]"
$BR SIMPLEOS_VIRT=none SIMPLEOS_POWER_SUPPLY=$tb/ps/dummy /usr/local/bin/simpleos-battery --run touch "$tb/ran-dummy"
check "simpleos-battery --run starts a battery program without a real battery" "[ ! -e $tb/ran-dummy ]"
$BR SIMPLEOS_VIRT=none SIMPLEOS_POWER_SUPPLY=$tb/ps/laptop /usr/local/bin/simpleos-battery --run touch "$tb/ran-laptop"
check "simpleos-battery --run does not start with a real battery" "[ -e $tb/ran-laptop ]"
rm -rf "${tb:?}"

# ---- Openbox menu: Catppuccin Mocha (Base #1e1e2e, text #cdd6f4, selection Surface0 #313244 + Mauve #cba6f7,
#      separators #45475a), Inter 11, padding via a border in the background color, rounded corners + shadows via
#      picom, monochrome icons from /usr/share/simpleos/menu-icons (hook 11_menu_icons)
TH=/usr/share/themes/SimpleOS/openbox-3/themerc
for kv in 'menu.items.bg.color: #1e1e2e' 'menu.items.text.color: #cdd6f4' 'menu.items.active.bg.color: #313244' \
          'menu.items.active.text.color: #cba6f7' 'menu.separator.color: #45475a' 'menu.border.color: #1e1e2e' \
          'menu.border.width: 6' 'menu.title.bg.color: #1e1e2e' 'menu.title.text.color: #cba6f7' \
          'menu.bullet.selected.image.color: #cba6f7' 'menu.items.bg: flat solid' 'menu.items.active.bg: flat solid'; do
    check "Openbox theme: '$kv' missing" "grep -qxF '$kv' $TH"
done
check "Openbox theme: menu key duplicated" "[ -z \"\$(grep -oE '^menu\\.[a-z.]+:' $TH | sort | uniq -d)\" ]"
# Every color of the menu rows comes from Catppuccin Mocha
MOCHA='#1e1e2e|#181825|#11111b|#313244|#45475a|#585b70|#6c7086|#7f849c|#9399b2|#a6adc8|#bac2de|#cdd6f4|#cba6f7|#89b4fa|#b4befe|#f38ba8'
check "Openbox theme: menu color outside Catppuccin Mocha" \
      "! grep -E '^menu\\..*#[0-9a-fA-F]{6}' $TH | grep -oE '#[0-9a-fA-F]{6}' | grep -vqiE '^($MOCHA)\$'"
check "Openbox theme: line without 'key: value' (Openbox discards the theme)" \
      "! grep -vE '^[[:space:]]*(#|\$)' $TH | grep -vqE '^[a-z][a-z0-9.]*: [^[:space:]].*\$'"
for home in /etc/skel /home/simple; do
    rc=$home/.config/openbox/rc.xml
    check "rc.xml: menu font not Inter 11 in $home" \
          "grep -qF '<font place=\"MenuItem\"><name>Inter</name><size>11</size>' '$rc' && grep -qF '<font place=\"MenuHeader\"><name>Inter</name><size>11</size>' '$rc'"
    check "picom: menus not rounded in $home" \
          "! awk '/^rounded-corners-exclude/,/\\];/' '$home/.config/picom/picom.conf' | grep -q 'menu'"
    check "picom: menus without shadows in $home" "! awk '/^shadow-exclude/,/\\];/' '$home/.config/picom/picom.conf' | grep -q 'menu'"
    menu=$home/.config/openbox/menu.xml
    check "menu.xml: entry without an icon in $home" \
          "! grep -E '<(item|menu id=\"[a-z-]+\") label=' '$menu' | grep -v 'id=\"root-menu\"' | grep -vq 'icon=\"/usr/share/simpleos/menu-icons/'"
    for icon in $(grep -oE 'icon="[^"]+"' "$menu" | sed 's/icon="//; s/"$//' | sort -u); do
        check "menu.xml: icon $icon missing (hook 11_menu_icons) in $home" "[ -s '$icon' ] && grep -qiE '#(bac2de|cba6f7)' '$icon'"
    done
    # "Install Simple OS" at the very top, between the markers that simpleos-post-install/simpleos-live remove
    check "menu.xml: 'Install Simple OS' is not the first entry in $home" \
          "awk '/<menu id=\"root-menu\"/{r=1} r && /<item label=/{print; exit}' '$menu' | grep -q 'label=\"Install Simple OS\"'"
    check "menu.xml: installer entry outside the markers in $home" \
          "awk '/simpleos-installer-begin/{b=1} /simpleos-installer-end/{b=0} /Install Simple OS/{exit !b}' '$menu'"
    tm=$(mktemp)
    sed '/simpleos-installer-begin/,/simpleos-installer-end/d' "$menu" > "$tm"
    check "menu.xml: invalid without the installer block or installer still there ($home)" \
          "python3 -c 'import sys, xml.dom.minidom as m; m.parse(sys.argv[1])' $tm 2>/dev/null && ! grep -q 'simpleos-install' $tm"
    rm -f "$tm"
    check "XDG autostart: Debian's 'Install Debian' icon not blocked in $home" \
          "grep -qx 'Hidden=true' '$home/.config/autostart/calamares-desktop-icon.desktop'"
    check "autostart: simpleos-live --setup missing in $home" "grep -qx 'simpleos-live --setup' '$home/.config/openbox/autostart'"
done
check "menu icons: fewer than 20 in /usr/share/simpleos/menu-icons" "[ \$(ls /usr/share/simpleos/menu-icons/*.svg 2>/dev/null | wc -l) -ge 20 ]"
check "menu icon 'install' not mauve" "grep -qi '#cba6f7' /usr/share/simpleos/menu-icons/install.svg"
# Papirus of Debian 13 colors by a style sheet (currentColor, #444444): almost invisible on the dark menu
check "menu icon not recolored: $(grep -L 'fill[:=]"\{0,1\}#\(bac2de\|cba6f7\)' /usr/share/simpleos/menu-icons/*.svg 2>/dev/null | tr '\n' ' ')" \
      "ls /usr/share/simpleos/menu-icons/*.svg >/dev/null && ! grep -L 'fill[:=]\"\{0,1\}#\(bac2de\|cba6f7\)' /usr/share/simpleos/menu-icons/*.svg | grep -q . &&
       ! grep -l 'currentColor' /usr/share/simpleos/menu-icons/*.svg | grep -q ."

