new_sandbox; helper_mocks   # this part's own $wt and dummies (01-sandbox.sh, #222)
clip_mocks
# ---- Sound flyout (simpleos-volume, Super+A): volume, mute, outputs (speakers/headphones/HDMI),
#      "Advanced Audio Settings" -> pavucontrol. pactl dummy: two devices (onboard with speakers +
#      headphones – only plugged in with PHONES=1 –, HDMI), two running playbacks; MUTED=1 = muted
sound_mocks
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
vcase "an output without ports (Dummy Output) is a row called 1 (#265)" "DUMMY=1" "" \
    '[ "$(vr 7)" = "Dummy Output|output'"$T"'auto_null'"$T"'" ] && ! grep -q "^1|" $S/rows'
vcase "Advanced Audio Settings -> pavucontrol, no rows (Rofi closes)" "" "advanced" 'waitfor $S/pavucontrol && [ ! -s $S/rows ]'
hcase "$VOL" "rofi missing -> pavucontrol" "rofi" "" "" 'waitfor $S/pavucontrol && grep -q "could not open" $S/notify'
hcase "$VOL" "rofi grab error -> new attempt" "" "ROFI=grab" "-" 'grep -q -- "-show sound" $S/rofi.args && [ ! -s $S/notify ]'
hcase "$VOL" "pactl missing -> notification" "pactl" "" "" 'grep -q "pactl missing" $S/notify'

# ---- Display (simpleos-display, Super+P, Settings → Display): resolution, refresh rate,
#      duplicate/extend; every change with a confirmation, Esc/timeout = revert. xrandr dummy:
#      XR=dual -> second monitor (HDMI-1), XR=panel -> a laptop panel with 60.00/59.97/59.96 Hz (#78),
#      XRANDR_RC = exit code when applying
display_mocks
DISP=/usr/local/bin/simpleos-display
SAVED_DISP=$wt/home/.config/simpleos/display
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
rm -f "$SAVED_DISP"
# #211: the question goes through sos_rofi (common.sh) – a grab error right after the mode change asks again; it keeps
# its time limit (no answer = revert) and a Rofi that does not start reverts too, nothing else opens
hcase "$DISP" "confirmation: grab error -> asked again, Keep changes saved (#211)" "" "ROFI_AT=Keep:grab" "0 1 0 -" \
    '[ -e $S/grabbed ] && grep -qx -- "$SNAP" $SAVED_DISP && grep -q "Display settings saved" $S/notify'
rm -f "$SAVED_DISP"
hcase "$DISP" "confirmation not answered -> reverted after the time limit (#211)" "" \
    "ROFI_AT=Keep:hang SIMPLEOS_DISPLAY_TIMEOUT=1" "0 1 0 -" \
    'grep -q "Keep these" $S/rofi.args && grep -qx "xrandr $SNAP" $S/xrandr && grep -q "Display settings restored" $S/notify &&
     [ ! -e $SAVED_DISP ]'
rm -f "$SAVED_DISP"
hcase "$DISP" "confirmation: Rofi does not start -> reverted, no advanced settings (#211)" "" "ROFI_AT=Keep:broken" "0 1 0 -" \
    'grep -qx "xrandr $SNAP" $S/xrandr && grep -q "Display settings restored" $S/notify && [ ! -e $SAVED_DISP ] &&
     ! grep -q "could not open" $S/notify && [ ! -e $S/arandr ]'
hcase "$DISP" "resolution, Keep changes -> saved (again, for --restore)" "" "" "0 1 0 -" 'grep -qx -- "$SNAP" $SAVED_DISP'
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
# the wallpaper follows the screens (it repeated itself on a larger or new one, and a second one was black after signing in)
check "simpleos-display: the wallpaper is not drawn again after a change of the screens" \
      "[ \$(grep -c '^[^#]*[ ;]screens_changed' $DISP) -eq 4 ]"
check "simpleos-display --restore: no settings for a second screen before the desktop starts" \
      "sed -n '/^    --restore)/,/exit 0 ;;/p' $DISP | grep -qx '        /usr/local/bin/simpleos-wallpaper --screens >/dev/null 2>&1'"
hcase "$DISP --hotplug" "hotplug: first call only remembers" "" "XR=dual SIMPLEOS_DISPLAY_STATE=$HPS" "" \
    '! grep -q -- "--output" $S/xrandr && [ ! -s $S/notify ] && grep -q "Virtual-1 HDMI-1" '"$HPS"
printf 'Virtual-1 ' > "$HPS"
hcase "$DISP --hotplug" "hotplug: monitor plugged in -> extend right, hint" "" "XR=dual SIMPLEOS_DISPLAY_STATE=$HPS" "" \
    'grep -qx "xrandr --output HDMI-1 --auto --right-of Virtual-1" $S/xrandr && grep -q "Display connected: HDMI 1" $S/notify &&
     grep -q "Virtual-1 HDMI-1" '"$HPS"
hcase "$DISP --hotplug" "hotplug: nothing changed -> nothing happens" "" "XR=dual SIMPLEOS_DISPLAY_STATE=$HPS" "" \
    '! grep -q -- "--output" $S/xrandr && [ ! -s $S/notify ] && ! grep -qx "xrandr --current" $S/xrandr'
# the same outputs with another resolution (resized VM window, another monitor on the same port): no xrandr change,
# no hint, but the scale is refreshed (simpleos-scale reads xrandr --current) and the new geometry remembered (#235)
printf 'Virtual-1 HDMI-1 \nVirtual-1 HDMI-1 \nVirtual-1:1280x720+0+0 HDMI-1:1280x1024+1280+0 \n' > "$HPS"
hcase "$DISP --hotplug" "hotplug: only the resolution changed -> scale refreshed (#235)" "" "XR=dual SIMPLEOS_DISPLAY_STATE=$HPS" "" \
    '! grep -q -- "--output" $S/xrandr && [ ! -s $S/notify ] && grep -qx "xrandr --current" $S/xrandr &&
     [ "$(sed -n 3p '"$HPS"')" = "Virtual-1:1920x1080+0+0:0mmx0mm HDMI-1:1280x1024+1920+0:376mmx301mm " ]'
# the same resolution on a monitor of another size (a 4K TV instead of the 4K monitor on the dock): the scale is
# counted from pixels and millimetres, so it is refreshed too (review 2026-12-18)
printf 'Virtual-1 HDMI-1 \nVirtual-1 HDMI-1 \nVirtual-1:1920x1080+0+0:0mmx0mm HDMI-1:1280x1024+1920+0:597mmx336mm \n' > "$HPS"
hcase "$DISP --hotplug" "hotplug: only the monitor's size changed -> scale refreshed" "" "XR=dual SIMPLEOS_DISPLAY_STATE=$HPS" "" \
    '! grep -q -- "--output" $S/xrandr && [ ! -s $S/notify ] && grep -qx "xrandr --current" $S/xrandr &&
     sed -n 3p '"$HPS"' | grep -q "HDMI-1:1280x1024+1920+0:376mmx301mm "'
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
# #274: the layout also names a monitor that is not there now (dock with two): xrandr refused the whole line and the one
# that was plugged in stayed dark
printf 'Virtual-1 \nVirtual-1 HDMI-1 \n' > "$HPS"
echo "$HPL --output DP-9 --mode 1280x1024 --rate 60.02 --pos 3200x0" > "$SAVED_DISP"
hcase "$DISP --hotplug" "hotplug: one of the saved monitors is missing -> the layout without it (#274)" "" "XR=dual SIMPLEOS_DISPLAY_STATE=$HPS" "" \
    'grep -qx "xrandr $HPL" $S/xrandr && ! grep -q "DP-9" $S/xrandr'
printf 'Virtual-1 \nVirtual-1 HDMI-1 \n' > "$HPS"
hcase "$DISP --hotplug" "hotplug: xrandr refuses the saved layout -> the monitor next to the others (#274)" "" \
    "XR=dual XRANDR_RC=1 SIMPLEOS_DISPLAY_STATE=$HPS" "" 'grep -qx "xrandr --output HDMI-1 --auto --right-of Virtual-1" $S/xrandr'
echo "--output DP-9 --mode 1280x1024 --rate 60.02 --pos 0x0 --primary --output Virtual-1 --mode 1920x1080 --rate 60.00 --pos 1280x0" > "$SAVED_DISP"
hcase "$DISP --restore" "login: the saved main screen is missing -> another one is it (#274)" "" "" "" \
    'grep -qx "xrandr --output Virtual-1 --mode 1920x1080 --rate 60.00 --pos 1280x0 --primary" $S/xrandr'
echo "--output Virtual-1 --off --output DP-9 --mode 1280x1024 --rate 60.02 --pos 0x0 --primary" > "$SAVED_DISP"
hcase "$DISP --restore" "login: only the monitor that was switched off is there -> it is not switched off (#274)" "" "" "" \
    '! grep -q -- "--off" $S/xrandr'
# "Duplicate" saved the lower resolution both screens have: without the projector the own one goes back to its own (as in 1.2.3)
echo "--output Virtual-1 --mode 1280x720 --rate 60.00 --pos 0x0 --primary --output DP-9 --mode 1280x720 --rate 60.00 --pos 0x0" > "$SAVED_DISP"
hcase "$DISP --restore" "login: a duplicated screen is missing -> the other one is not left at the low resolution" "" "" "" \
    '! grep -q "1280x720" $S/xrandr'
# Plugged in or out while the screen is locked: the lock screen's X server has the screens then – a layout set from the
# hidden one is lost, the desktop stayed black after unlocking (VM 2026-12-22; a new mouse kept its default speed). The
# watchers wait until this session is in front again. Model: the third sleep is the unlock, $S/locked = what ran before it
cat > "$wt/mock/udevadm" <<'MOCK'
#!/bin/sh
[ -z "${SIMPLEOS_DISPLAY_STATE:-}" ] || printf 'Virtual-1 \nVirtual-1 \n' > "$SIMPLEOS_DISPLAY_STATE"
case "$*" in
    *=drm*) echo "UDEV  [71.5] change   /devices/pci0000:00/0000:00:02.0/drm/card0 (drm)" ;;
    *=input*) echo "UDEV  [71.5] add      /devices/pci0000:00/usb1/1-1/input/input23 (input)" ;;
esac
MOCK
cat > "$wt/mock/sleep" <<'MOCK'
#!/bin/sh
echo "$1" >> "$WT/sleeps"
[ "$(wc -l < "$WT/sleeps")" -eq 3 ] || exit 0
cat "$WT/xrandr" "$WT/kbd" > "$WT/locked" 2>/dev/null
echo tty7 > "$SIMPLEOS_TTY_ACTIVE"
MOCK
chmod 0755 "$wt/mock/udevadm" "$wt/mock/sleep"
FRONT="XDG_VTNR=7 SIMPLEOS_TTY_ACTIVE=$wt/vt"
rm -f "$SAVED_DISP"; echo tty8 > "$wt/vt"
hcase "$DISP --watch" "a monitor plugged in while the screen is locked: switched on after unlocking, not before" "" \
    "XR=dual SIMPLEOS_DISPLAY_STATE=$HPS $FRONT" "" \
    '[ -e $S/locked ] && ! grep -q "HDMI-1 --auto" $S/locked && grep -qx "xrandr --output HDMI-1 --auto --right-of Virtual-1" $S/xrandr'
echo tty7 > "$wt/vt"
hcase "$DISP --watch" "a monitor plugged in on the desktop: no waiting" "" "XR=dual SIMPLEOS_DISPLAY_STATE=$HPS $FRONT" "" \
    '[ "$(cat $S/sleeps)" = 1 ] && grep -q "HDMI-1 --auto" $S/xrandr'
rm -f "$HPS" "$SAVED_DISP" "$wt/mock/udevadm" "$wt/vt"; mv "$wt/mock/sleep" "$wt/unlock-sleep"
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
# #215: the device's own nodes (event, mouse) do not run it again
printf 'echo "UDEV  [12.5] add      /devices/usb1/input/input20/event7 (input)"\necho "UDEV  [12.5] add      /devices/usb1/input/input20/mouse2 (input)"\n' >> "$wt/mock/udevadm"
printf '#!/bin/sh\necho "simpleos-keyboard-setup $*" >> "$WT/kbd"\n' > "$wt/mock/simpleos-keyboard-setup"
chmod 0755 "$wt/mock/udevadm" "$wt/mock/simpleos-keyboard-setup"
hcase "$IN --watch" "a device plugged in later: settings and the account's keyboard layout again (#98)" "" "" "" \
    '[ "$(cat $S/kbd)" = "simpleos-keyboard-setup --apply" ] && [ "$(grep -c "set-prop 11 libinput Tapping Enabled" $S/xinput)" = 2 ]'
cp "$wt/unlock-sleep" "$wt/mock/sleep"
echo tty8 > "$wt/vt"
hcase "/usr/local/bin/simpleos-input --watch" "a mouse or keyboard plugged in while the screen is locked: set up after unlocking, not before" "" \
    "$FRONT" "" '[ -e $S/locked ] && ! grep -q keyboard $S/locked && grep -qx "simpleos-keyboard-setup --apply" $S/kbd'
rm -f "$wt/mock/sleep" "$wt/vt"
rm -f "$wt/mock/udevadm" "$wt/mock/simpleos-keyboard-setup"
rm -f "$INC" "$wt/mock/xinput"
for home in /etc/skel /home/simple; do
    check "autostart: simpleos-input --watch is missing in $home" "grep -qx 'simpleos-input --watch &' '$home/.config/openbox/autostart'"
done
check "package xinput not installed" "dpkg-query -W -f='\${Status}' xinput 2>/dev/null | grep -q 'install ok installed'"
check "Control Center: Mouse & Touchpad page missing" "python3 -c \"$CCL; assert ('input', 'Mouse & Touchpad', 'input-mouse') in c.PAGES, c.PAGES\""

# ---- Clipboard history (simpleos-clipboard, Super+V): Python, Rofi via rofi-retry, xclip dummy
mkdir -p "$wt/home/.cache/simpleos"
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
# #234: the daemon and the Super+V window save at the same moment – the other one's save lands between writing the
# temp file and renaming it (simulated: os.replace saves once more first). One shared ".tmp" name: FileNotFoundError
cat > "$wt/clip-race.py" <<'CRACE'
import os, runpy, sys
m = runpy.run_path(sys.argv[1], run_name="clip")
real, done = os.replace, []
def replace(a, b):
    if not done:
        done.append(1)
        m["save"](["other process"])
    real(a, b)
m["os"].replace = replace
m["save"](["this process"])
d = os.path.dirname(m["HISTORY"])
assert not [f for f in os.listdir(d) if f != os.path.basename(m["HISTORY"])], os.listdir(d)
print("ok")
CRACE
check "simpleos-clipboard: two saves at the same time fail (shared temp file, #234)" \
      "rm -rf $wt/clip-race && mkdir $wt/clip-race && SIMPLEOS_CLIPBOARD_FILE=$wt/clip-race/h.json python3 $wt/clip-race.py $CLIP 2>/dev/null | grep -qx ok"
rm -rf "$wt/clip-race" "$wt/clip-race.py"
echo "{kaputt" > "$CLIPF"
ccase "broken history file -> empty instead of a crash" "" "" "" 'grep -q "Nothing copied yet" $S/notify'
# #217: the daemon parsed the whole history (up to ~5 MB) on every copy – now only when another process changed the file
cat > "$wt/clip-cache.py" <<'PYCL'
import importlib.machinery as m, importlib.util as u, json, os, sys, tempfile
d = tempfile.mkdtemp()
os.environ["SIMPLEOS_CLIPBOARD_FILE"] = d + "/h.json"
ld = m.SourceFileLoader("cl", "/usr/local/bin/simpleos-clipboard")
cl = u.module_from_spec(u.spec_from_loader("cl", ld)); ld.exec_module(cl)
reads = []
real = cl.json.load
cl.json.load = lambda f: (reads.append(1), real(f))[1]
assert cl.add("one") and cl.add("two") and cl.add("three")
assert cl.load() == ["three", "two", "one"] and len(reads) == 0, reads     # no file at first, then only its own writes: never parsed
# another process writes (the picker, --clear): read again
with open(d + "/h.json.x", "w") as f:
    json.dump(["other"], f)
os.replace(d + "/h.json.x", d + "/h.json")
assert cl.load() == ["other"] and len(reads) == 1, reads
assert cl.add("four") and cl.load() == ["four", "other"] and len(reads) == 1
os.unlink(d + "/h.json")
assert cl.load() == []
# a caller changing the returned list does not change the cache
x = cl.load(); x.append("z"); assert cl.load() == []
PYCL
check "simpleos-clipboard: the history is read again on every copy, or a change by the picker/--clear is missed (#217)" \
      "python3 -B $wt/clip-cache.py"
check "simpleos-clipboard --daemon hangs without a screen" "env -u DISPLAY HOME=$wt/home timeout 20 python3 $CLIP --daemon >/dev/null 2>&1"
rm -rf "${wt:?}/home/.cache/simpleos"
for home in /etc/skel /home/simple; do
    check "autostart: clipboard service missing in $home" "grep -qx 'simpleos-clipboard --daemon &' '$home/.config/openbox/autostart'"
    check "autostart: saved display setting is not applied in $home" "grep -q '^ *simpleos-display --restore$' '$home/.config/openbox/autostart'"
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
help_rows en_US.UTF-8 "$wt/help"
for k in "Super+V" "Super+A" "Super+P" "Print" "Shift+Print"; do
    check "keyboard shortcut overview: $k missing" "grep -q '^$k ' $wt/help"
done
for id in simpleos-display simpleos-volume simpleos-clipboard simpleos-screenshot; do
    check "launcher $id.desktop missing" "grep -q '^Exec=/usr/local/bin/$id' /usr/share/applications/$id.desktop"
done

# ---- Night light (simpleos-nightlight, gammastep): on/off/automatic (20–7 o'clock), warmth, errors in VMs.
#      the gammastep dummy logs, GAMMA_RC = exit code; SIMPLEOS_HOUR = time of day
printf '#!/bin/sh\necho "gammastep $*" >> "$WT/gamma"\n[ -n "$GAMMA_OUT" ] && echo "$GAMMA_OUT"\nexit ${GAMMA_RC:-0}\n' > "$wt/mock/gammastep"
chmod 0755 "$wt/mock/gammastep"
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
de_mock
hcase "$NL --auto" "feedback automatic: 'on now' translated (#274)" "" "SIMPLEOS_HOUR=21 $DE" "" 'grep -q "(de:on now)" $S/notify'
rm -f "$wt/mock/gettext"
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
bt_mocks
B=/usr/local/bin/simpleos-bluetooth
hcase "$B" "menu" "" "" "-" \
    '[ "$(row 0 1)" = "Turn off Bluetooth" ] && [ "$(row 0 2)" = "WH-1000XM4  Headphones · Connected · Battery 80 %" ] &&
     [ "$(row 0 3)" = "MX Master  Mouse" ] && [ "$(row 0 4)" = "Add device…" ] && [ "$(row 0 5)" = "More Bluetooth settings" ] &&
     ! grep -q "AA:00" $S/rofi.0'
hcase "$B" "menu with more than one bluetoothctl info per device (#212: 2 devices -> 2)" "" "" "-" \
    '[ $(grep -c "^bluetoothctl info " $S/bt) -eq 2 ]'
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
# for the Control Center (#212): the same list as columns, search and pairing without a menu
check "$B --devices: paired devices as columns (MAC, name, connected, type, paired, battery)" \
      "rm -rf $S; mkdir -p $S; [ \"\$(env -i HOME=$wt/home WT=$S SIMPLEOS_BT_SYS=$wt/bt PATH=$wt/mock:$wt/sys $B --devices 2>/dev/null)\" = \"\$(printf 'AA:00:00:00:00:01\tWH-1000XM4\t1\tHeadphones\t1\t80\nAA:00:00:00:00:02\tMX Master\t0\tMouse\t1\t')\" ] && [ ! -e $S/rofi.0 ]"
check "$B --devices, --scan: wait 15 s for bluetoothctl without an adapter (Control Center → Bluetooth stays empty, #274)" \
      "rm -rf $S; mkdir -p $S; [ -z \"\$(for a in --devices '--scan 1'; do env -i HOME=$wt/home WT=$S SIMPLEOS_BT_SYS=$wt/none PATH=$wt/mock:$wt/sys $B \$a 2>/dev/null; done)\" ] && [ ! -e $S/bt ]"
check "$B --scan: only found devices with a name that are not paired" \
      "rm -rf $S; mkdir -p $S; [ \"\$(env -i HOME=$wt/home WT=$S SIMPLEOS_BT_SYS=$wt/bt PATH=$wt/mock:$wt/sys $B --scan 1 2>/dev/null | cut -f1,2,4)\" = \"\$(printf 'AA:00:00:00:00:03\tXbox Controller\tGamepad')\" ] && grep -qx 'bluetoothctl scan on' $S/bt &&
       [ \$(grep -c '^bluetoothctl info' $S/bt) -eq 1 ]"   # #265: info only for the one new device with a name
check "$B --pair: pairs, trusts, connects, exit 0 – and exit 1 when connecting fails" \
      "rm -rf $S; mkdir -p $S; env -i HOME=$wt/home WT=$S SIMPLEOS_BT_SYS=$wt/bt PATH=$wt/mock:$wt/sys $B --pair AA:00:00:00:00:03 2>/dev/null &&
       grep -qx 'bluetoothctl pair AA:00:00:00:00:03' $S/bt && grep -qx 'bluetoothctl trust AA:00:00:00:00:03' $S/bt && [ ! -e $S/notify ] &&
       ! env -i HOME=$wt/home WT=$S SIMPLEOS_BT_SYS=$wt/bt BT_FAIL=1 PATH=$wt/mock:$wt/sys $B --pair AA:00:00:00:00:03 2>/dev/null"
hcase "$B" "switch off" "" "" "0 -" 'grep -qx "bluetoothctl power off" $S/bt'
hcase "$B" "off -> switch on" "" "BT_OFF=1" "0 -" \
    '[ "$(row 0 1)" = "Turn on Bluetooth" ] && [ $(grep -c . $S/rofi.0) -eq 2 ] && grep -qx "bluetoothctl power on" $S/bt &&
     [ "$(row 1 1)" = "Turn off Bluetooth" ]'
hcase "$B" "blocked by rfkill -> unblocked (rfkill from /usr/sbin), then on" "" "BT_OFF=1 BT_BLOCKED=1 SIMPLEOS_SBIN=$wt/sbin" "0 -" \
    'grep -qx "rfkill unblock bluetooth" $S/rfkill && [ "$(row 1 1)" = "Turn off Bluetooth" ] && ! grep -qs "could not be turned on" $S/notify'
hcase "$B" "no adapter (VM) -> notification" "" "BT=none" "" 'grep -q "No Bluetooth adapter found" $S/notify && [ ! -e $S/rofi.0 ]'
# #274: without an adapter bluetoothd does not run, and bluetoothctl waited 15 s for it
hcase "$B" "no adapter: says so without asking bluetoothctl (#274)" "" "SIMPLEOS_BT_SYS=$wt/none" "" \
    'grep -q "No Bluetooth adapter found" $S/notify && [ ! -e $S/bt ]'
hcase "$B" "More Bluetooth settings -> blueman" "" "" "4" 'waitfor $S/blueman'
hcase "$B" "rofi missing -> blueman" "rofi" "" "" 'waitfor $S/blueman'
hcase "$B" "bluetoothctl missing -> notification" "bluetoothctl" "" "" 'grep -q "bluez missing" $S/notify'

