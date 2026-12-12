# ---- Sound flyout (simpleos-volume, Super+A): volume, mute, outputs (speakers/headphones/HDMI),
#      "Advanced Audio Settings" -> pavucontrol. pactl dummy: two devices (onboard with speakers +
#      headphones – only plugged in with PHONES=1 –, HDMI), two running playbacks; MUTED=1 = muted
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
        printf '\tActive Port: hdmi-output-0\n' ;;
    "list short sink-inputs") printf '12\tp\tq\n13\tp\tq\n' ;;
    "set-default-sink "*) echo "$2" > "$WT/default-sink" ;;
esac
exit 0
MOCK
printf '#!/bin/sh\ntouch "$WT/pavucontrol"\n' > "$wt/mock/pavucontrol"
chmod 0755 "$wt/mock/pactl" "$wt/mock/pavucontrol"
waitfor() { for _ in 1 2 3 4 5 6 7 8 9 10; do [ -e "$1" ] && return 0; sleep 0.2; done; return 1; }
VOL=/usr/local/bin/simpleos-volume
for f in $VOL /usr/local/bin/simpleos-display /usr/local/bin/simpleos-screenshot /usr/local/bin/simpleos-dunst; do
    check "$f: syntax error (dash)" "sh -n $f"
    check "$f: syntax error (bash)" "bash -n $f"
    check "$f: set -e/-u (aborts silently)" "! grep -qE '^[[:space:]]*set -[a-z]*[eu]' $f"
done
# 1.1.2: the flyout is ONE Rofi window in script mode – "simpleos-volume --rofi" answers every selection with new rows,
# the window stays open (before, every "Volume up" closed the menu and opened a new one)
hcase "$VOL" "opens Rofi in script mode" "" "" "-" \
    'grep -q -- "-show sound -modi sound:/usr/local/bin/simpleos-volume --rofi" $S/rofi.args && [ $(grep -c -- "-show sound" $S/rofi.args) -eq 1 ]'
# vcase TEXT ENV INFO TEST – one call of the script mode (INFO empty = start); rows in $S/rows: "text|info", markup removed
vcase() {
    rm -rf "${wt:?}/run" "${S:?}"; mkdir -p "$wt/run" "$S"
    for m in "$wt/mock/"*; do ln -s "$m" "$wt/run/"; done
    retv=1; [ -n "$3" ] || retv=0
    # shellcheck disable=SC2086
    $ENV -i HOME="$wt/home" WT="$S" PATH="$wt/run:$wt/sys" $2 ROFI_RETV=$retv ROFI_INFO="$3" "$wt/sys/sh" $VOL --rofi >"$S/out" 2>&1
    tr '\000\037' '|~' < "$S/out" | sed -e "s/<span font_desc='FontAwesome[^']*'>[^<]*<\\/span>//g" -e 's/<[^>]*>//g' -e 's/^ *//' -e 's/|info~/|/' > "$S/rows"
    check "simpleos-volume --rofi [$1]" "$4"
}
vr() { grep -v '^|' "$S/rows" | sed -n "${1}p"; }   # row N (from 1) as "text|info"
T=$(printf '\t')
vcase "start: rows" "" "" \
    '[ "$(vr 1)" = "Volume up  50%|up" ] && [ "$(vr 2)" = "Volume down|down" ] && [ "$(vr 3)" = "Set volume…|level" ] &&
     [ "$(vr 4)" = "Mute|mute" ] && [ "$(vr 5)" = "Built-in Audio  Active|noop" ] &&
     [ "$(vr 6)" = "HDMI Audio|output'"$T"'alsa_output.pci.hdmi-stereo'"$T"'hdmi-output-0" ] &&
     [ "$(vr 7)" = "Advanced Audio Settings|advanced" ] && [ $(grep -vc "^|" $S/rows) -eq 7 ] &&
     grep -q "^|message~Sound   Built-in Audio · 50%" $S/rows && grep -q "^|markup-rows~true" $S/rows && ! grep -q "set-" $S/pactl'
vcase "louder: rows come back (the window stays open)" "" "up" \
    'grep -qx "pactl set-sink-volume @DEFAULT_SINK@ 60%" $S/pactl && [ "$(vr 2)" = "Volume down|down" ]'
vcase "louder at 95 %: at most 100 %" "VOL=95" "up" 'grep -qx "pactl set-sink-volume @DEFAULT_SINK@ 100%" $S/pactl'
vcase "louder at 150 % (pavucontrol): not quieter" "VOL=150" "up" 'grep -qx "pactl set-sink-volume @DEFAULT_SINK@ 150%" $S/pactl'
vcase "quieter" "" "down" 'grep -qx "pactl set-sink-volume @DEFAULT_SINK@ 40%" $S/pactl && [ -n "$(vr 1)" ]'
vcase "quieter at 5 %: not below 0 %" "VOL=5" "down" 'grep -qx "pactl set-sink-volume @DEFAULT_SINK@ 0%" $S/pactl'
vcase "Set volume…: levels and Back" "" "level" \
    '[ "$(vr 1)" = "100%|set'"$T"'100" ] && [ "$(vr 10)" = "Back|back" ] && grep -q "^|message~Set volume   now 50%" $S/rows'
vcase "volume 50 %" "" "set${T}50" 'grep -qx "pactl set-sink-volume @DEFAULT_SINK@ 50%" $S/pactl && [ "$(vr 3)" = "Set volume…|level" ]'
vcase "Back: the main rows again" "" "back" '[ "$(vr 1)" = "Volume up  50%|up" ] && ! grep -q "set-" $S/pactl'
vcase "mute" "" "mute" 'grep -qx "pactl set-sink-mute @DEFAULT_SINK@ toggle" $S/pactl'
vcase "muted -> Unmute + Muted" "MUTED=1" "" '[ "$(vr 4)" = "Unmute|mute" ] && [ "$(vr 1)" = "Volume up  Muted|up" ]'
vcase "switch to HDMI (playback moves along)" "" "output${T}alsa_output.pci.hdmi-stereo${T}hdmi-output-0" \
    'grep -qx "pactl set-default-sink alsa_output.pci.hdmi-stereo" $S/pactl &&
     grep -qx "pactl move-sink-input 12 alsa_output.pci.hdmi-stereo" $S/pactl &&
     grep -qx "pactl move-sink-input 13 alsa_output.pci.hdmi-stereo" $S/pactl &&
     grep -q "Sound now plays on HDMI Audio" $S/notify && [ "$(vr 6)" = "HDMI Audio  Active|noop" ]'
vcase "headphones plugged in: speakers/headphones selectable" "PHONES=1" "output${T}alsa_output.pci.analog-stereo${T}analog-output-headphones" \
    'grep -q "^Built-in Audio – Speakers  Active|" $S/rows && grep -q "^Built-in Audio – Headphones|" $S/rows && grep -q "^HDMI Audio|" $S/rows &&
     grep -qx "pactl set-sink-port alsa_output.pci.analog-stereo analog-output-headphones" $S/pactl'
vcase "headphones not plugged in: not in the list" "" "" '! grep -q "Headphones" $S/rows'
vcase "Advanced Audio Settings -> pavucontrol, no rows (Rofi closes)" "" "advanced" 'waitfor $S/pavucontrol && [ ! -s $S/rows ]'
hcase "$VOL" "rofi missing -> pavucontrol" "rofi" "" "" 'waitfor $S/pavucontrol && grep -q "could not open" $S/notify'
hcase "$VOL" "rofi grab error -> new attempt" "" "ROFI=grab" "-" 'grep -q -- "-show sound" $S/rofi.args && [ ! -s $S/notify ]'
hcase "$VOL" "pactl missing -> notification" "pactl" "" "" 'grep -q "pactl missing" $S/notify'

# ---- Display (simpleos-display, Super+P, Settings → Display): resolution, refresh rate,
#      duplicate/extend; every change with a confirmation, Esc/timeout = revert. xrandr dummy:
#      XR=dual -> second monitor (HDMI-1), XR=panel -> a laptop panel with 60.00/59.97/59.96 Hz (#78),
#      XRANDR_RC = exit code when applying
cat > "$wt/mock/xrandr" <<'MOCK'
#!/bin/sh
echo "xrandr $*" >> "$WT/xrandr"
[ "$*" = "--query" ] || exit "${XRANDR_RC:-0}"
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
DISP=/usr/local/bin/simpleos-display
SAVED_DISP=$wt/home/.config/simpleos/display
SNAP="--output Virtual-1 --mode 1920x1080 --rate 60.00 --pos 0x0 --primary"
hcase "$DISP" "one screen: menu" "" "" "-" \
    '[ "$(row 0 1)" = "Resolution  1920x1080" ] && [ "$(row 0 2)" = "Refresh rate  60 Hz" ] &&
     [ "$(row 0 3)" = "Advanced Display Settings" ] && [ $(grep -c . $S/rofi.0) -eq 3 ] &&
     grep -q "<b>Display</b>.*Screen 1 · 1920x1080" $S/rofi.args && ! grep -q "Virtual-1" $S/rofi.0'
rm -f "$SAVED_DISP"
hcase "$DISP" "resolution, confirmation with Esc -> revert" "" "" "0 1 - -" \
    '[ "$(row 1 1)" = "1920x1080  Current" ] && [ "$(row 1 2)" = "1280x720" ] &&
     grep -qx "xrandr --output Virtual-1 --mode 1280x720" $S/xrandr && grep -qx "xrandr $SNAP" $S/xrandr &&
     grep -q "Keep these display settings" $S/rofi.args && grep -q "Display settings restored" $S/notify && [ ! -e $SAVED_DISP ]'
hcase "$DISP" "resolution, Keep changes -> saved" "" "" "0 1 0 -" \
    'grep -qx "xrandr --output Virtual-1 --mode 1280x720" $S/xrandr && ! grep -qx "xrandr $SNAP" $S/xrandr &&
     grep -qx -- "$SNAP" $SAVED_DISP && grep -q "Display settings saved" $S/notify'
hcase "$DISP --restore" "login: saved setting" "" "" "" 'grep -qx "xrandr $SNAP" $S/xrandr && [ ! -e $S/rofi.0 ]'
rm -f "$SAVED_DISP"
# without a saved setting only query (the highest rate is already running) – change nothing, no notification
hcase "$DISP --restore" "login without a saved setting: silent" "" "" "" '! grep -q -- "--output" $S/xrandr && [ ! -s $S/notify ]'
hcase "$DISP" "refresh rate 50 Hz" "" "" "1 1 0 -" \
    '[ "$(row 1 1)" = "60 Hz  Current" ] && [ "$(row 1 2)" = "50 Hz" ] &&
     grep -qx "xrandr --output Virtual-1 --mode 1920x1080 --rate 50.00" $S/xrandr'
hcase "$DISP" "laptop panel: 60 / 59.97 / 59.96 Hz not shown as one '60 Hz' (#78)" "" "XR=panel" "1 1 0 -" \
    '[ "$(row 0 2)" = "Refresh rate  60 Hz" ] && [ "$(row 1 1)" = "60 Hz  Current" ] && [ "$(row 1 2)" = "48 Hz" ] &&
     [ $(grep -c . $S/rofi.1) -eq 2 ] && grep -qx "xrandr --output eDP-1 --mode 1920x1080 --rate 48.00" $S/xrandr'
hcase "$DISP" "mode not supported -> notification, no confirmation" "" "XRANDR_RC=1" "0 1 -" \
    'grep -q "not supported" $S/notify && ! grep -q "Keep these" $S/rofi.args'
hcase "$DISP" "two screens: menu" "" "XR=dual" "-" \
    '[ "$(row 0 1)" = "Screen 1  1920x1080 · 60 Hz · Main" ] && [ "$(row 0 2)" = "HDMI 1  1280x1024 · 60 Hz" ] &&
     [ "$(row 0 3)" = "Duplicate" ] && [ "$(row 0 4)" = "Extend right" ] && [ "$(row 0 5)" = "Extend left" ] &&
     [ "$(row 0 6)" = "Only Screen 1" ] && [ "$(row 0 7)" = "Only HDMI 1" ] && [ "$(row 0 8)" = "Advanced Display Settings" ]'
hcase "$DISP" "duplicate (common resolution)" "" "XR=dual" "2 0 -" \
    'grep -qx "xrandr --output Virtual-1 --mode 1280x720 --primary --pos 0x0 --output HDMI-1 --mode 1280x720 --same-as Virtual-1" $S/xrandr'
hcase "$DISP" "extend right" "" "XR=dual" "3 0 -" 'grep -qx "xrandr --output Virtual-1 --primary --output HDMI-1 --auto --right-of Virtual-1" $S/xrandr'
hcase "$DISP" "extend left" "" "XR=dual" "4 0 -" 'grep -qx "xrandr --output Virtual-1 --primary --output HDMI-1 --auto --left-of Virtual-1" $S/xrandr'
hcase "$DISP" "HDMI only" "" "XR=dual" "6 0 -" 'grep -qx "xrandr --output HDMI-1 --primary --output Virtual-1 --off" $S/xrandr'
hcase "$DISP" "screen submenu: HDMI resolution" "" "XR=dual" "1 0 1 0 -" \
    '[ "$(row 1 1)" = "Resolution  1280x1024" ] && grep -qx "xrandr --output HDMI-1 --mode 1280x720" $S/xrandr'
rm -f "$SAVED_DISP"
# Hotplug: SIMPLEOS_DISPLAY_STATE holds the outputs of the last check
HPS=$wt/hotplug-state
rm -f "$HPS"
hcase "$DISP --hotplug" "hotplug: first call only remembers" "" "XR=dual SIMPLEOS_DISPLAY_STATE=$HPS" "" \
    '! grep -q -- "--output" $S/xrandr && [ ! -s $S/notify ] && grep -q "Virtual-1 HDMI-1" '"$HPS"
printf 'Virtual-1 ' > "$HPS"
hcase "$DISP --hotplug" "hotplug: monitor plugged in -> extend right, hint" "" "XR=dual SIMPLEOS_DISPLAY_STATE=$HPS" "" \
    'grep -qx "xrandr --output HDMI-1 --auto --right-of Virtual-1" $S/xrandr && grep -q "Display connected: HDMI 1" $S/notify &&
     grep -q "Virtual-1 HDMI-1" '"$HPS"
hcase "$DISP --hotplug" "hotplug: nothing changed -> nothing happens" "" "XR=dual SIMPLEOS_DISPLAY_STATE=$HPS" "" \
    '! grep -q -- "--output" $S/xrandr && [ ! -s $S/notify ]'
hcase "$DISP --hotplug" "hotplug: monitor unplugged -> released, silent" "" "SIMPLEOS_DISPLAY_STATE=$HPS" "" \
    'grep -qx "xrandr --output HDMI-1 --off" $S/xrandr && ! grep -q -- "--right-of" $S/xrandr && [ ! -s $S/notify ]'
printf 'HDMI-1 ' > "$HPS"
hcase "$DISP --hotplug" "hotplug: the only screen was replaced -> new one at 0x0" "" "SIMPLEOS_DISPLAY_STATE=$HPS" "" \
    'grep -qx "xrandr --output HDMI-1 --off --output Virtual-1 --auto --pos 0x0" $S/xrandr'
# a saved layout (Super+P, confirmed) knows the monitor: it comes back where it was; a monitor that drops its signal in
# standby (comes back = "new" again) gets no second hint
mkdir -p "${SAVED_DISP%/*}"
HPL="--output Virtual-1 --mode 1920x1080 --rate 60.00 --pos 0x0 --primary --output HDMI-1 --mode 1280x1024 --rate 60.02 --pos 1920x0"
echo "$HPL" > "$SAVED_DISP"
printf 'Virtual-1 \nVirtual-1 \n' > "$HPS"
hcase "$DISP --hotplug" "hotplug: saved layout is applied again, hint the first time" "" "XR=dual SIMPLEOS_DISPLAY_STATE=$HPS" "" \
    'grep -qx "xrandr $HPL" $S/xrandr && ! grep -q -- "--right-of" $S/xrandr && grep -q "Display connected: HDMI 1" $S/notify'
printf 'Virtual-1 \nVirtual-1 HDMI-1 \n' > "$HPS"
hcase "$DISP --hotplug" "hotplug: the same monitor comes back (standby) -> saved layout, no second hint" "" "XR=dual SIMPLEOS_DISPLAY_STATE=$HPS" "" \
    'grep -qx "xrandr $HPL" $S/xrandr && [ ! -s $S/notify ]'
rm -f "$HPS" "$SAVED_DISP"
hcase "$DISP" "advanced -> arandr" "" "" "2" 'waitfor $S/arandr'
hcase "$DISP" "rofi missing -> arandr" "rofi" "" "" 'waitfor $S/arandr && grep -q "could not open" $S/notify'
hcase "$DISP" "xrandr missing -> notification" "xrandr" "" "" 'grep -q "xrandr missing" $S/notify'

# ---- Mouse & touchpad (simpleos-input, Control Center → Mouse & Touchpad): libinput properties through xinput.
#      Dummy: device 11 = touchpad (tap, natural scrolling, speed), 12 = mouse, 13 = keyboard
IN=/usr/local/bin/simpleos-input
check "$IN: missing/syntax error" "[ -x $IN ] && sh -n $IN"
cat > "$wt/mock/xinput" <<'MOCK'
#!/bin/sh
echo "xinput $*" >> "$WT/xinput"
case "$1" in
    list) printf '11\n12\n13\n' ;;
    list-props)
        case "$2" in
            11) printf "Device 'Touchpad':\n\tDevice Enabled (170):\t1\n\tlibinput Tapping Enabled (329):\t1\n\tlibinput Natural Scrolling Enabled (333):\t1\n\tlibinput Accel Speed (343):\t0.000000\n" ;;
            12) printf "Device 'Mouse':\n\tDevice Enabled (170):\t1\n\tlibinput Natural Scrolling Enabled (333):\t0\n\tlibinput Accel Speed (343):\t-0.200000\n" ;;
            *)  printf "Device 'Keyboard':\n\tDevice Enabled (170):\t1\n" ;;
        esac ;;
esac
exit 0
MOCK
chmod 0755 "$wt/mock/xinput"
INC=$wt/home/.config/simpleos/input
rm -f "$INC"
hcase "$IN --status" "status: touchpad and mouse" "" "" "" \
    '[ "$(cat $S/out)" = "touchpad=yes
mouse=yes
natural=on
tap=on
tspeed=0.000000
mnatural=off
mspeed=-0.200000" ]'
hcase "$IN --apply" "nothing saved -> the defaults stay untouched" "" "" "" '! grep -qs "set-prop" $S/xinput'
hcase "$IN --set natural off" "touchpad: natural scrolling off – only the touchpad, saved" "" "" "" \
    'grep -qx "xinput set-prop 11 libinput Natural Scrolling Enabled 0" $S/xinput && ! grep -qs "set-prop 12" $S/xinput &&
     grep -qx "natural=off" '"$INC"
hcase "$IN --set mspeed 0.5" "mouse speed: only the mouse; earlier values are applied again" "" "" "" \
    'grep -qx "xinput set-prop 12 libinput Accel Speed 0.5" $S/xinput && ! grep -qs "set-prop 12 libinput Natural" $S/xinput &&
     grep -qx "natural=off" '"$INC"' && grep -qx "mspeed=0.5" '"$INC"
hcase "$IN --set tap off" "tap to click off" "" "" "" 'grep -qx "xinput set-prop 11 libinput Tapping Enabled 0" $S/xinput'
hcase "$IN --set natural on" "a value is replaced, not duplicated" "" "" "" '[ "$(grep -c "^natural=" '"$INC"')" = 1 ] && grep -qx "natural=on" '"$INC"
hcase "$IN --apply" "login: all saved values" "" "" "" \
    'grep -qx "xinput set-prop 11 libinput Tapping Enabled 0" $S/xinput && grep -qx "xinput set-prop 12 libinput Accel Speed 0.5" $S/xinput'
for bad in "--set tspeed 2" "--set tspeed abc" "--set natural maybe" "--set foo on" "--bogus"; do
    # shellcheck disable=SC2086
    check "simpleos-input: '$bad' accepted" "$ENV -i HOME=$wt/home WT=$wt PATH=$wt/mock:$wt/sys $wt/sys/sh $IN $bad >/dev/null 2>&1; [ \$? -eq 2 ]"
done
check "simpleos-input: a value with a semicolon was accepted" \
      "$ENV -i HOME=$wt/home WT=$wt PATH=$wt/mock:$wt/sys $wt/sys/sh $IN --set mspeed '0;reboot' >/dev/null 2>&1; [ \$? -eq 2 ]"
check "simpleos-input: invalid values were saved" "! grep -qE 'foo|abc|maybe|reboot|tspeed=2' $INC"
hcase "$IN --status" "no xinput -> no device, no error" "xinput" "" "" '[ "$(cat $S/out)" = "touchpad=no
mouse=no" ]'
# #98: a keyboard plugged in later typed with the system layout (/etc/default/keyboard), not the account's
printf '#!/bin/sh\necho "UDEV  [12.3] remove   /devices/usb1/input/input19 (input)"\necho "UDEV  [12.4] add      /devices/usb1/input/input20 (input)"\n' > "$wt/mock/udevadm"
printf '#!/bin/sh\necho "simpleos-keyboard-setup $*" >> "$WT/kbd"\n' > "$wt/mock/simpleos-keyboard-setup"
chmod 0755 "$wt/mock/udevadm" "$wt/mock/simpleos-keyboard-setup"
hcase "$IN --watch" "a device plugged in later: settings and the account's keyboard layout again (#98)" "" "" "" \
    '[ "$(cat $S/kbd)" = "simpleos-keyboard-setup --apply" ] && [ "$(grep -c "set-prop 11 libinput Tapping Enabled" $S/xinput)" = 2 ]'
rm -f "$wt/mock/udevadm" "$wt/mock/simpleos-keyboard-setup"
rm -f "$INC" "$wt/mock/xinput"
for home in /etc/skel /home/simple; do
    check "autostart: simpleos-input --watch is missing in $home" "grep -qx 'simpleos-input --watch &' '$home/.config/openbox/autostart'"
done
check "package xinput not installed" "dpkg-query -W -f='\${Status}' xinput 2>/dev/null | grep -q 'install ok installed'"
check "Control Center: Mouse & Touchpad page missing" "grep -qF '(\"input\", _(\"Mouse & Touchpad\"), \"input-mouse\")' /usr/local/bin/simpleos-control-center"
check "Control Center: Wi-Fi band selector missing" "grep -qF '\"802-11-wireless.band\"' /usr/local/bin/simpleos-control-center && grep -qF 'self.set_band(state' /usr/local/bin/simpleos-control-center"
check "Control Center: Date & Time missing" "grep -qF 'cmd(\"timedatectl\", \"set-timezone\", zone, timeout=120)' /usr/local/bin/simpleos-control-center &&
      grep -qF 'cmd(\"timedatectl\", \"set-ntp\"' /usr/local/bin/simpleos-control-center"

# ---- Clipboard history (simpleos-clipboard, Super+V): Python, Rofi via rofi-retry, xclip dummy
CLIP=/usr/local/bin/simpleos-clipboard
check "simpleos-clipboard: Python syntax error" "python3 -c 'import ast, sys; ast.parse(open(sys.argv[1]).read())' $CLIP"
CLIPF=$wt/home/.cache/simpleos/clipboard.json
# ccase description "missing dummies" "variables" "PICKS" "condition" [arguments]
ccase() {
    rm -rf "${wt:?}/run" "${S:?}"
    mkdir -p "$wt/run" "$S"
    for m in "$wt/mock/"*; do
        case " $2 " in *" ${m##*/} "*) ;; *) ln -s "$m" "$wt/run/" ;; esac
    done
    # shellcheck disable=SC2086
    rc=0
    $ENV -i HOME="$wt/home" WT="$S" PATH="$wt/run:$wt/sys:$wt/py" $3 PICKS="$4" python3 $CLIP $6 >"$S/out" 2>&1 || rc=$?
    check "simpleos-clipboard [$1]: exit code $rc instead of 0" "[ $rc -eq 0 ]"
    check "simpleos-clipboard [$1]" "$5"
}
rm -f "$CLIPF"
ccase "empty history -> notification" "" "" "" 'grep -q "Nothing copied yet" $S/notify && [ ! -e $S/rofi.0 ]'
ccase "remember an entry" "" "" "" '[ -s $CLIPF ]' "--add first"
ccase "second entry" "" "" "" '[ "$(stat -c %a $CLIPF)" = 600 ]' "--add second"
ccase "list: newest at the top, one entry per line" "" "" "-" \
    '[ "$(sed -n 1p $S/rofi.0)" = "second" ] && [ "$(sed -n 2p $S/rofi.0)" = "first" ] &&
     [ "$(sed -n 3p $S/rofi.0)" = "Clear history" ] && grep -q "Clipboard history" $S/rofi.args && [ ! -e $S/xclip ]'
ccase "selection -> clipboard, moves to the top" "" "" "1" \
    'grep -qx "xclip -selection clipboard -in" $S/xclip && [ "$(cat $S/xclip.in)" = "first" ] &&
     python3 -c "import json,sys; assert json.load(open(sys.argv[1])) == [\"first\", \"second\"]" $CLIPF'
python3 -c "import json,sys; d=json.load(open(sys.argv[1])); json.dump(['line one\nline two']+d, open(sys.argv[1],'w'))" "$CLIPF"
ccase "multi-line text as one line" "" "" "-" 'grep -qx "line one ⏎ line two" $S/rofi.0'
ccase "Clear history" "" "" "3" 'grep -q "history cleared" $S/notify && [ "$(cat $CLIPF)" = "[]" ]'
python3 -c "import json,sys; json.dump(['x'], open(sys.argv[1],'w'))" "$CLIPF"
ccase "xclip missing -> notification" "xclip" "" "0" 'grep -q "could not be copied" $S/notify'
ccase "rofi missing -> notification" "rofi" "" "" 'grep -q "could not open" $S/notify'
echo "{kaputt" > "$CLIPF"
ccase "broken history file -> empty instead of a crash" "" "" "" 'grep -q "Nothing copied yet" $S/notify'
check "simpleos-clipboard --daemon hangs without a screen" "env -u DISPLAY HOME=$wt/home timeout 20 python3 $CLIP --daemon >/dev/null 2>&1"
rm -rf "${wt:?}/home/.cache/simpleos"
for home in /etc/skel /home/simple; do
    check "autostart: clipboard service missing in $home" "grep -qx 'simpleos-clipboard --daemon &' '$home/.config/openbox/autostart'"
    check "autostart: saved display setting is not applied in $home" "grep -qx 'simpleos-display --restore' '$home/.config/openbox/autostart'"
    check "autostart: display hotplug (simpleos-display --watch) is missing in $home" "grep -qx 'simpleos-display --watch &' '$home/.config/openbox/autostart'"
    rc=$home/.config/openbox/rc.xml
    for kc in 'W-v|/usr/local/bin/simpleos-clipboard' 'W-a|/usr/local/bin/simpleos-volume' 'W-p|/usr/local/bin/simpleos-display' \
              'Print|/usr/local/bin/simpleos-screenshot' 'S-Print|/usr/local/bin/simpleos-screenshot --area'; do
        check "rc.xml: ${kc%%|*} does not start ${kc#*|} in $home" \
              "grep -A1 'keybind key=\"${kc%%|*}\"' '$rc' | grep -qF '<command>${kc#*|}</command>'"
    done
    check "menu.xml: Settings → Display does not open the Control Center's Display page in $home" \
          "grep -A1 '<item label=\"Display\"' '$home/.config/openbox/menu.xml' | grep -qF '<command>/usr/local/bin/simpleos-control-center display</command>'"
done
for k in "Super+V" "Super+A" "Super+P" "Print" "Shift+Print"; do
    check "keyboard shortcut overview: $k missing" "grep -q '^$k ' /usr/local/bin/simpleos-help"
done
for id in simpleos-display simpleos-volume simpleos-clipboard simpleos-screenshot; do
    check "launcher $id.desktop missing" "grep -q '^Exec=/usr/local/bin/$id' /usr/share/applications/$id.desktop"
done

# ---- Night light (simpleos-nightlight, gammastep): on/off/automatic (20–7 o'clock), warmth, errors in VMs.
#      the gammastep dummy logs, GAMMA_RC = exit code; SIMPLEOS_HOUR = time of day
printf '#!/bin/sh\necho "gammastep $*" >> "$WT/gamma"\n[ -n "$GAMMA_OUT" ] && echo "$GAMMA_OUT"\nexit ${GAMMA_RC:-0}\n' > "$wt/mock/gammastep"
chmod 0755 "$wt/mock/gammastep"
NL=/usr/local/bin/simpleos-nightlight
NLC=$wt/home/.config/simpleos/nightlight
for f in $NL /usr/local/bin/simpleos-bluetooth /usr/local/bin/simpleos-power /usr/local/bin/simpleos-wallpaper \
         /usr/local/bin/simpleos-admin-open /usr/local/bin/simpleos-copy-file /usr/local/bin/simpleos-usb-notify; do
    check "$f: syntax error (dash)" "sh -n $f"
    check "$f: syntax error (bash)" "bash -n $f"
    check "$f: set -e/-u (aborts silently)" "! grep -qE '^[[:space:]]*set -[a-z]*[eu]' $f"
done
rm -f "$NLC"
hcase "$NL --on" "on" "" "" "" 'grep -qx "gammastep -m randr -P -O 4000" $S/gamma && grep -qx "mode=on" $NLC'
hcase "$NL --temp 3500" "warmer" "" "" "" 'grep -qx "gammastep -m randr -P -O 3500" $S/gamma && grep -qx "temp=3500" $NLC'
hcase "$NL --off" "off" "" "" "" 'grep -qx "gammastep -m randr -x" $S/gamma && grep -qx "mode=off" $NLC && grep -qx "temp=3500" $NLC'
rm -f "$NLC"
hcase "$NL --auto" "automatic, evening" "" "SIMPLEOS_HOUR=22" "" 'grep -qx "gammastep -m randr -P -O 4000" $S/gamma'
hcase "$NL --auto" "automatic, night" "" "SIMPLEOS_HOUR=03" "" 'grep -qx "gammastep -m randr -P -O 4000" $S/gamma'
hcase "$NL --auto" "automatic, daytime" "" "SIMPLEOS_HOUR=12" "" 'grep -qx "gammastep -m randr -x" $S/gamma'
hcase "$NL --status" "status" "" "SIMPLEOS_HOUR=12" "" '[ "$(cat $S/out)" = "off
auto
4000" ]'
rm -f "$NLC"
hcase "$NL --on" "VM without color tables -> notification, back to off" "" "GAMMA_RC=1" "" \
    'grep -q "not supported by this display" $S/notify && grep -qx "mode=off" $NLC'
# gammastep 2.0.9 reports "Could not connect to wayland display" with exit code 0 – an "Error:" line counts as failure
hcase "$NL --on" "error text but exit code 0 -> notification, back to off" "" "GAMMA_OUT=Error:_Could_not_connect" "" \
    'grep -q "not supported by this display" $S/notify && grep -qx "mode=off" $NLC'
hcase "$NL --on" "gammastep missing -> notification" "gammastep" "" "" 'grep -q "gammastep missing" $S/notify'
# Feedback after switching (only on success; daemon/--apply silent)
hcase "$NL --on" "feedback on" "" "" "" 'grep -qE "Night light is on – warmer colors \([0-9]+ K\)" $S/notify'
hcase "$NL --off" "feedback off" "" "" "" 'grep -q "Night light is off." $S/notify'
hcase "$NL --auto" "feedback automatic (on in the evening)" "" "SIMPLEOS_HOUR=21" "" 'grep -q "Night light is automatic – warmer colors from 20:00 to 07:00 (on now)" $S/notify'
hcase "$NL --on" "error -> no success notification" "" "GAMMA_RC=1" "" '! grep -qs "Night light is on" $S/notify'
hcase "$NL --apply" "--apply stays silent" "" "" "" '[ ! -s $S/notify ]'
rm -f "$NLC"
hcase "$NL" "menu + switch on" "" "" "0 -" \
    '[ "$(row 0 1)" = "Turn on" ] && [ "$(row 0 2)" = "Turn off  Current" ] && [ "$(row 0 3)" = "Automatic (20:00–07:00)" ] &&
     [ "$(row 0 5)" = "Warm (4000 K)  Current" ] && [ $(grep -c . $S/rofi.0) -eq 7 ] && grep -qx "gammastep -m randr -P -O 4000" $S/gamma &&
     [ "$(row 1 1)" = "Turn on  Current" ]'
hcase "$NL" "menu: very warm" "" "" "3 -" 'grep -qx "temp=3500" $NLC'
hcase "$NL" "rofi missing -> notification" "rofi" "" "" 'grep -q "could not open" $S/notify'
rm -f "$NLC"
check "simpleos-nightlight: invalid temperature accepted" "! env HOME=$wt/home $NL --temp 99999 >/dev/null 2>&1"

# ---- Bluetooth (simpleos-bluetooth): bluetoothctl dummy with headphones (connected) + mouse (paired),
#      the search finds a gamepad + a nameless device. BT=none = no adapter, BT_OFF=1 = switched off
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
B=/usr/local/bin/simpleos-bluetooth
hcase "$B" "menu" "" "" "-" \
    '[ "$(row 0 1)" = "Turn off Bluetooth" ] && [ "$(row 0 2)" = "WH-1000XM4  Headphones · Connected · Battery 80 %" ] &&
     [ "$(row 0 3)" = "MX Master  Mouse" ] && [ "$(row 0 4)" = "Add device…" ] && [ "$(row 0 5)" = "More Bluetooth settings" ] &&
     ! grep -q "AA:00" $S/rofi.0'
hcase "$B" "disconnect headphones" "" "" "1 0 -" \
    '[ "$(row 1 1)" = "Disconnect" ] && grep -qx "bluetoothctl disconnect AA:00:00:00:00:01" $S/bt && grep -q "Disconnected from WH-1000XM4" $S/notify'
hcase "$B" "connect mouse" "" "" "2 0 -" \
    '[ "$(row 1 1)" = "Connect" ] && grep -qx "bluetoothctl connect AA:00:00:00:00:02" $S/bt && grep -q "Connected to MX Master" $S/notify'
hcase "$B" "connecting fails -> hint" "" "BT_FAIL=1" "2 0 -" 'grep -q "Make sure it is turned on" $S/notify'
hcase "$B" "remove device" "" "" "2 1 -" 'grep -qx "bluetoothctl remove AA:00:00:00:00:02" $S/bt && grep -q "MX Master was removed" $S/notify'
hcase "$B" "add device: search, pair, trust, connect" "" "SIMPLEOS_BT_SCAN=1" "3 0 -" \
    'grep -qx "bluetoothctl scan on" $S/bt && [ "$(row 1 1)" = "Xbox Controller  Gamepad" ] && [ "$(row 1 2)" = "Back" ] &&
     grep -qx "bluetoothctl pair AA:00:00:00:00:03" $S/bt && grep -qx "bluetoothctl trust AA:00:00:00:00:03" $S/bt &&
     grep -qx "bluetoothctl connect AA:00:00:00:00:03" $S/bt && grep -q "Connected to Xbox Controller" $S/notify'
hcase "$B" "switch off" "" "" "0 -" 'grep -qx "bluetoothctl power off" $S/bt'
hcase "$B" "off -> switch on" "" "BT_OFF=1" "0 -" \
    '[ "$(row 0 1)" = "Turn on Bluetooth" ] && [ $(grep -c . $S/rofi.0) -eq 2 ] && grep -qx "bluetoothctl power on" $S/bt &&
     [ "$(row 1 1)" = "Turn off Bluetooth" ]'
hcase "$B" "blocked by rfkill -> unblocked (rfkill from /usr/sbin), then on" "" "BT_OFF=1 BT_BLOCKED=1 SIMPLEOS_SBIN=$wt/sbin" "0 -" \
    'grep -qx "rfkill unblock bluetooth" $S/rfkill && [ "$(row 1 1)" = "Turn off Bluetooth" ] && ! grep -qs "could not be turned on" $S/notify'
hcase "$B" "no adapter (VM) -> notification" "" "BT=none" "" 'grep -q "No Bluetooth adapter found" $S/notify && [ ! -e $S/rofi.0 ]'
hcase "$B" "More Bluetooth settings -> blueman" "" "" "4" 'waitfor $S/blueman'
hcase "$B" "rofi missing -> blueman" "rofi" "" "" 'waitfor $S/blueman'
hcase "$B" "bluetoothctl missing -> notification" "bluetoothctl" "" "" 'grep -q "bluez missing" $S/notify'

